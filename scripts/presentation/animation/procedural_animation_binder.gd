class_name ProceduralAnimationBinder
extends RefCounted
## Idempotent static helpers that attach a [ProceduralAnimator] under an entity.
##
## The binder only reads gameplay-facing state through duck-typed method calls
## (`has_method` / `call`) and listens to existing presentation-safe signals
## (`health_changed`, `died`). It never mutates gameplay state, never moves the
## host entity, and never requires class coupling to hero/unit/building types.

const ANIMATOR_NAME: String = "ProceduralAnimator"
const META_ANIMATOR: StringName = &"procedural_animator"
const META_ROLE: StringName = &"procedural_animation_role"
const META_CONNECTIONS: StringName = &"procedural_animation_connections"
const META_LAST_HEALTH: StringName = &"procedural_animation_last_health"
const META_CONSTRUCTED: StringName = &"procedural_animation_constructed"
const META_LAST_POSITION: StringName = &"procedural_animation_last_position"
const META_MODEL_KEY: StringName = &"procedural_animation_model_key"
## Kept at 1.0 for API compatibility: construction no longer scales buildings.
const MIN_CONSTRUCTION_SCALE: float = 1.0
## Horizontal displacement per sync tick above which a displacement-driven hero
## counts as moving (used on network guests where `is_moving()` is never set).
const MOVE_DISPLACEMENT_THRESHOLD: float = 0.02

const ROLE_HERO: StringName = &"hero"
const ROLE_UNIT: StringName = &"unit"
const ROLE_BUILDING: StringName = &"building"


## Returns the animator attached to [param entity], or null. Safe for null/freed nodes.
static func get_animator(entity: Node) -> ProceduralAnimator:
	if entity == null or not is_instance_valid(entity):
		return null
	if not entity.has_meta(META_ANIMATOR):
		return null
	var animator: ProceduralAnimator = entity.get_meta(META_ANIMATOR) as ProceduralAnimator
	if animator == null or not is_instance_valid(animator) or animator.is_queued_for_deletion():
		return null
	return animator


## Attaches (or returns the existing) animator for a hero entity.
## When [param derive_move_from_displacement] is true, MOVE is derived from the
## hero's per-tick world displacement instead of `is_moving()`. Network guests
## never simulate hero bodies, so their facing/movement comes from replicated
## snapshots; this presentation-only fallback makes them walk while travelling.
static func attach_to_hero(hero: Node, auto_process: bool = true, derive_move_from_displacement: bool = false) -> ProceduralAnimator:
	if hero == null or not is_instance_valid(hero):
		return null
	var existing: ProceduralAnimator = get_animator(hero)
	if existing != null:
		return existing
	# Presentation-only subtle per-hero variation (idempotent via UnitVariation).
	var hero_visual_root: Node3D = _read_visual_root(hero)
	if hero_visual_root != null:
		UnitVariation.apply_to_visual_root(
			hero_visual_root,
			_hero_variation_seed(hero),
			_hero_variation_model_key(hero)
		)
	var animator: ProceduralAnimator = _create_animator(hero, auto_process)
	animator.set_meta(META_ROLE, ROLE_HERO)
	animator.set_idle_bob_enabled(true)
	animator.set_displacement_gait_enabled(true)
	sync_equipment_kinds(animator, hero)
	_connect_state_signals(animator, hero, &"get_hero_state")
	animator.set_sync_hook(func() -> void: _sync_hero(hero, animator, derive_move_from_displacement))
	_sync_hero(hero, animator, derive_move_from_displacement)
	return animator


## Attaches (or returns the existing) animator for a skirmish unit entity.
## Uses get_worker_task()/is_moving()/get_state() when present.
static func attach_to_unit(unit: Node, auto_process: bool = true) -> ProceduralAnimator:
	if unit == null or not is_instance_valid(unit):
		return null
	var existing: ProceduralAnimator = get_animator(unit)
	if existing != null:
		return existing
	var naval_unit: bool = _is_naval_unit(unit)
	var animator: ProceduralAnimator = _create_animator(
		unit, auto_process, Vector3.ZERO, naval_unit
	)
	animator.set_meta(META_ROLE, ROLE_UNIT)
	animator.set_idle_bob_enabled(not naval_unit)
	animator.set_displacement_gait_enabled(not naval_unit)
	sync_equipment_kinds(animator, unit)
	_connect_state_signals(animator, unit, &"get_state")
	animator.set_sync_hook(func() -> void: _sync_unit(unit, animator))
	_sync_unit(unit, animator)
	return animator


## Attaches (or returns the existing) animator for a building entity. Buildings
## never scale-grow, hit-recoil or spawn-pop: construction progress is shown by
## [BuildingConstructionVisual] and completion simply swaps to the finished model.
static func attach_to_building(building: Node, auto_process: bool = true) -> ProceduralAnimator:
	if building == null or not is_instance_valid(building):
		return null
	var existing: ProceduralAnimator = get_animator(building)
	if existing != null:
		return existing
	# The root may already be squashed by construction progress when the
	# animator attaches (new site spawned at 0.35). Pass the entity's finished
	# base scale so the squash is applied once and a site built from 0% finishes
	# at full height instead of staying at 0.35.
	var animator: ProceduralAnimator = _create_animator(
		building, auto_process, _entity_base_scale(building), false, false
	)
	animator.set_meta(META_ROLE, ROLE_BUILDING)
	animator.set_idle_bob_enabled(false)
	animator.set_build_root_motion_enabled(false)
	# Buildings never play the hit recoil pose when damaged; damage states,
	# burning, rubble and death topple remain presentation feedback.
	animator.set_hit_recoil_enabled(false)
	# Completion swaps straight to the finished model: no scale-up spawn pop.
	animator.set_spawn_pop_enabled(false)
	_connect_state_signals(animator, building, &"get_state")
	animator.set_meta(META_CONSTRUCTED, _read_bool(building, &"is_constructed", true))
	animator.set_sync_hook(func() -> void: _sync_building(building, animator))
	_sync_building(building, animator)
	return animator


## Detaches and frees the animator, disconnects all tracked signals and writes
## base transforms back to the VisualRoot/limbs.
static func detach(entity: Node) -> void:
	if entity == null or not is_instance_valid(entity):
		return
	var animator: ProceduralAnimator = get_animator(entity)
	if entity.has_meta(META_ANIMATOR):
		entity.remove_meta(META_ANIMATOR)
	if animator == null:
		return
	var connections: Array = animator.get_meta(META_CONNECTIONS, [])
	for entry: Variant in connections:
		if entry is Array and (entry as Array).size() == 2:
			var sig: Signal = (entry as Array)[0] as Signal
			var callback: Callable = (entry as Array)[1] as Callable
			var target: Object = sig.get_object()
			if target != null and is_instance_valid(target) and sig.is_connected(callback):
				sig.disconnect(callback)
	animator.clear_sync_hook()
	animator.restore_base_pose()
	_restore_entity_rest_scale(entity)
	if animator.get_parent() == entity:
		entity.remove_child(animator)
	animator.queue_free()


## Presentation pulse helpers for combat feedback/integration listeners.
static func notify_attack(entity: Node, apply_pose: bool = true) -> bool:
	var animator: ProceduralAnimator = get_animator(entity)
	if animator == null or animator.get_mode() == ProceduralAnimator.Mode.DEAD:
		return false
	animator.trigger_attack(apply_pose)
	return true


## Returns true when the entity accepted a hit recoil pulse. Buildings (and any
## animator with hit recoil disabled) return false and stay perfectly still.
static func notify_hit(entity: Node, apply_pose: bool = true) -> bool:
	var animator: ProceduralAnimator = get_animator(entity)
	if animator == null or animator.get_mode() == ProceduralAnimator.Mode.DEAD:
		return false
	if not animator.is_hit_recoil_enabled():
		return false
	animator.trigger_hit(apply_pose)
	return true


static func notify_death(entity: Node) -> bool:
	var animator: ProceduralAnimator = get_animator(entity)
	if animator == null or animator.get_mode() == ProceduralAnimator.Mode.DEAD:
		return false
	animator.trigger_death()
	return true


## Resolves the entity's model key / applied hand rig to an [EquipmentProfiles]
## profile and pushes weapon, offhand and default tool kinds into [param animator].
## Legacy dummy entities without a known key keep the generic legacy poses.
## Returns true when a profile (or applied rig) was found and applied.
static func sync_equipment_kinds(animator: ProceduralAnimator, entity: Node) -> bool:
	if animator == null or not is_instance_valid(animator):
		return false
	var visual_root: Node3D = animator.get_visual_root()
	if visual_root == null:
		visual_root = _read_visual_root(entity)
	var key: StringName = _resolve_equipment_model_key(entity, visual_root)
	var rig_model: Node3D = _find_rig_model(visual_root)
	var profile: Dictionary = EquipmentProfiles.get_profile(key)
	var weapon_kind: StringName = &""
	var offhand_kind: StringName = &"none"
	var tool_kind: StringName = &""
	var tool_bearer: bool = false
	if not profile.is_empty():
		weapon_kind = profile["weapon_kind"] as StringName
		offhand_kind = profile["offhand_kind"] as StringName
		tool_bearer = bool(profile["tool_bearer"])
		if tool_bearer:
			tool_kind = weapon_kind if EquipmentProfiles.is_tool_kind(weapon_kind) else &"axe"
	elif rig_model != null:
		var info: Dictionary = HandAttachmentRig.get_rig_info(rig_model)
		weapon_kind = info.get("profile_weapon_kind", info.get("weapon_kind", &"")) as StringName
		offhand_kind = info.get("offhand_kind", &"none") as StringName
		tool_bearer = bool(info.get("tool_bearer", false))
		if tool_bearer:
			var recorded_tool: StringName = info.get("tool_kind", &"") as StringName
			tool_kind = recorded_tool if EquipmentProfiles.is_tool_kind(recorded_tool) else &"axe"
	if weapon_kind.is_empty():
		return false
	animator.set_meta(META_MODEL_KEY, key)
	animator.invalidate_attack_pose_key()
	animator.set_weapon_kind(weapon_kind)
	animator.set_offhand_kind(offhand_kind)
	if tool_bearer and EquipmentProfiles.is_tool_kind(tool_kind):
		animator.set_tool_kind(tool_kind)
	return true


static func _is_naval_unit(unit: Node) -> bool:
	if unit == null or not is_instance_valid(unit):
		return false
	if unit.has_method("is_naval"):
		return bool(unit.call("is_naval"))
	if unit.has_method("get_definition"):
		var via_method: Variant = unit.call("get_definition")
		if via_method is UnitDefinition:
			return (via_method as UnitDefinition).is_naval()
	var raw: Variant = unit.get("definition")
	if raw is UnitDefinition:
		return (raw as UnitDefinition).is_naval()
	return false


static func _resolve_equipment_model_key(entity: Node, visual_root: Node3D) -> StringName:
	if entity != null and is_instance_valid(entity):
		if entity.has_method("get_model_key"):
			var value: Variant = entity.call("get_model_key")
			var text: String = str(value).strip_edges() if value != null else ""
			if not text.is_empty() and text != "unit":
				return StringName(text)
		var definition: Variant = entity.get("definition")
		if definition is Object and is_instance_valid(definition as Object):
			for field: String in ["model_key", "hero_id"]:
				var raw: Variant = (definition as Object).get(field)
				var field_text: String = str(raw).strip_edges() if raw != null else ""
				if not field_text.is_empty():
					return StringName(field_text)
	if visual_root != null and is_instance_valid(visual_root):
		if visual_root.has_meta(&"model_key"):
			var meta_key: String = str(visual_root.get_meta(&"model_key")).strip_edges()
			if not meta_key.is_empty():
				return StringName(meta_key)
		var rig_model: Node3D = _find_rig_model(visual_root)
		if rig_model != null:
			var info: Dictionary = HandAttachmentRig.get_rig_info(rig_model)
			var info_key: String = str(info.get("model_key", &"")).strip_edges()
			if not info_key.is_empty():
				return StringName(info_key)
	return &""


static func _find_rig_model(visual_root: Node3D) -> Node3D:
	if visual_root == null or not is_instance_valid(visual_root):
		return null
	if HandAttachmentRig.is_applied(visual_root):
		return visual_root
	for child: Node in visual_root.get_children():
		if child is Node3D and is_instance_valid(child) and HandAttachmentRig.is_applied(child as Node3D):
			return child as Node3D
	return null


# --- Internal wiring ----------------------------------------------------------

static func _create_animator(
	entity: Node,
	auto_process: bool,
	base_scale_override: Vector3 = Vector3.ZERO,
	ship_mode: bool = false,
	discover_limbs: bool = true
) -> ProceduralAnimator:
	var animator: ProceduralAnimator = ProceduralAnimator.new()
	animator.name = ANIMATOR_NAME
	if ship_mode:
		animator.set_ship_mode(true)
	animator.configure(entity, null, base_scale_override, discover_limbs)
	animator.set_auto_process(false)
	entity.add_child(animator)
	entity.set_meta(META_ANIMATOR, animator)
	animator.set_auto_process(auto_process)
	return animator


static func _connect_tracked(animator: ProceduralAnimator, source: Object, signal_name: StringName, callback: Callable) -> void:
	if source == null or not is_instance_valid(source) or not source.has_signal(signal_name):
		return
	var sig: Signal = Signal(source, signal_name)
	if sig.is_connected(callback):
		return
	sig.connect(callback)
	var list: Array = animator.get_meta(META_CONNECTIONS, [])
	list.append([sig, callback])
	animator.set_meta(META_CONNECTIONS, list)


static func _connect_state_signals(animator: ProceduralAnimator, entity: Node, state_method: StringName) -> void:
	var state_value: Variant = _read_value(entity, state_method)
	if not (state_value is Object) or not is_instance_valid(state_value as Object):
		return
	var state: Object = state_value as Object
	var initial_health: float = _read_float(state, &"get_current_health", _read_float(state, &"get_health", 0.0))
	animator.set_meta(META_LAST_HEALTH, initial_health)
	var on_health := func(current: float, _maximum: float) -> void:
		if not is_instance_valid(animator):
			return
		var last: float = float(animator.get_meta(META_LAST_HEALTH, current))
		animator.set_meta(META_LAST_HEALTH, current)
		# Buildings still track last health for bookkeeping, but never recoil.
		if not animator.is_hit_recoil_enabled():
			return
		if current < last and animator.get_mode() != ProceduralAnimator.Mode.DEAD:
			animator.trigger_hit()
	var on_died := func() -> void:
		if not is_instance_valid(animator):
			return
		animator.set_meta(META_LAST_HEALTH, 0.0)
		if animator.get_mode() != ProceduralAnimator.Mode.DEAD:
			animator.trigger_death()
	_connect_tracked(animator, state, &"health_changed", on_health)
	_connect_tracked(animator, state, &"died", on_died)


static func _sync_hero(hero: Node, animator: ProceduralAnimator, derive_move_from_displacement: bool = false) -> void:
	if hero == null or not is_instance_valid(hero) or not is_instance_valid(animator):
		return
	if _is_dead(hero, &"get_hero_state"):
		animator.trigger_death()
		return
	if animator.get_mode() == ProceduralAnimator.Mode.DEAD:
		animator.set_mode(ProceduralAnimator.Mode.IDLE)
	if animator.get_mode() == ProceduralAnimator.Mode.ATTACK:
		return
	var moving: bool = _read_bool(hero, &"is_moving", false)
	if derive_move_from_displacement:
		moving = _track_displacement(hero, animator)
	var desired: int = ProceduralAnimator.Mode.MOVE if moving else ProceduralAnimator.Mode.IDLE
	if animator.get_mode() != desired:
		animator.set_mode(desired)


## Returns true when the hero moved horizontally since the previous sync tick.
## Read-only: only samples the host's replicated transform, never writes it.
static func _track_displacement(hero: Node, animator: ProceduralAnimator) -> bool:
	if not (hero is Node3D):
		return false
	var position_now: Vector3 = (hero as Node3D).global_position
	if not animator.has_meta(META_LAST_POSITION):
		animator.set_meta(META_LAST_POSITION, position_now)
		return false
	var previous: Vector3 = animator.get_meta(META_LAST_POSITION) as Vector3
	animator.set_meta(META_LAST_POSITION, position_now)
	var dx: float = position_now.x - previous.x
	var dz: float = position_now.z - previous.z
	return dx * dx + dz * dz > MOVE_DISPLACEMENT_THRESHOLD * MOVE_DISPLACEMENT_THRESHOLD


static func _sync_unit(unit: Node, animator: ProceduralAnimator) -> void:
	if unit == null or not is_instance_valid(unit) or not is_instance_valid(animator):
		return
	if _is_dead(unit, &"get_state"):
		animator.trigger_death()
		return
	if animator.get_mode() == ProceduralAnimator.Mode.DEAD:
		animator.set_mode(ProceduralAnimator.Mode.IDLE)
	if animator.get_mode() == ProceduralAnimator.Mode.ATTACK:
		return
	var task: StringName = &""
	if unit.has_method("get_worker_task"):
		var raw: Variant = unit.call("get_worker_task")
		if raw is StringName or raw is String:
			task = StringName(raw)
	if task == &"attack":
		# The controller owns attack-task mode selection (MOVE while approaching
		# out of reach, ATTACK in reach); never downgrade it to IDLE here.
		return
	var desired: int = ProceduralAnimator.Mode.IDLE
	if task == &"gather" or task == &"deliver" or task == &"harvest":
		desired = ProceduralAnimator.Mode.GATHER
	elif task == &"build" or task == &"repair":
		desired = ProceduralAnimator.Mode.BUILD
	elif _read_bool(unit, &"is_moving", false):
		desired = ProceduralAnimator.Mode.MOVE
	if animator.get_mode() != desired:
		animator.set_mode(desired)


static func _sync_building(building: Node, animator: ProceduralAnimator) -> void:
	if building == null or not is_instance_valid(building) or not is_instance_valid(animator):
		return
	if _is_dead(building, &"get_state"):
		animator.trigger_death()
		return
	# Construction never scales VisualRoot and completion never pops; keep the
	# animator scale neutral even if something else changed it.
	if not is_equal_approx(animator.get_scale_factor(), 1.0):
		animator.set_scale_factor(1.0)
	var constructed: bool = _read_bool(building, &"is_constructed", true)
	animator.set_meta(META_CONSTRUCTED, constructed)
	if constructed:
		if animator.get_mode() != ProceduralAnimator.Mode.IDLE:
			animator.set_mode(ProceduralAnimator.Mode.IDLE)
		return
	if animator.get_mode() != ProceduralAnimator.Mode.BUILD:
		animator.set_mode(ProceduralAnimator.Mode.BUILD)


## Finished base scale reported by the entity (e.g. BuildingEntity's
## [code]get_visual_base_scale[/code]), or zero to keep the captured root scale.
static func _entity_base_scale(entity: Node) -> Vector3:
	if entity == null or not is_instance_valid(entity) or not entity.has_method("get_visual_base_scale"):
		return Vector3.ZERO
	var value: Variant = entity.call("get_visual_base_scale")
	if value is Vector3:
		var base_scale: Vector3 = value as Vector3
		if is_finite(base_scale.x) and is_finite(base_scale.y) and is_finite(base_scale.z) \
				and base_scale.x > 0.0 and base_scale.y > 0.0 and base_scale.z > 0.0:
			return base_scale
	return Vector3.ZERO


## After restoring the animator's base pose, lets an entity reassert the scale
## it currently wants (BuildingEntity now always reports Vector3.ONE).
static func _restore_entity_rest_scale(entity: Node) -> void:
	if entity == null or not is_instance_valid(entity) or not entity.has_method("get_visual_rest_scale"):
		return
	var value: Variant = entity.call("get_visual_rest_scale")
	var root: Node3D = _read_visual_root(entity)
	if value is Vector3 and root != null and is_instance_valid(root):
		root.scale = value as Vector3


static func _read_visual_root(entity: Node) -> Node3D:
	if entity == null or not is_instance_valid(entity):
		return null
	if entity.has_method("get_visual_root"):
		var value: Variant = entity.call("get_visual_root")
		if value is Node3D and is_instance_valid(value as Node3D):
			return value as Node3D
	var child: Node = entity.get_node_or_null("VisualRoot")
	if child is Node3D and is_instance_valid(child):
		return child as Node3D
	return null


static func _hero_variation_seed(hero: Node) -> int:
	if hero == null or not is_instance_valid(hero):
		return 1
	if hero.has_method("get_entity_id"):
		var value: Variant = hero.call("get_entity_id")
		if (value is int or value is float) and int(value) != 0:
			return int(value)
	for property_name: String in ["entity_id", "owner_peer_id"]:
		var property: Variant = hero.get(property_name)
		if (property is int or property is float) and int(property) != 0:
			return int(property)
	return 1


static func _hero_variation_model_key(hero: Node) -> StringName:
	if hero == null or not is_instance_valid(hero):
		return &"hero"
	var definition: Variant = hero.get("definition")
	if definition is Object and is_instance_valid(definition as Object):
		var model_key: Variant = (definition as Object).get("model_key")
		if model_key != null and not String(str(model_key)).is_empty():
			return StringName(str(model_key))
		var hero_id: Variant = (definition as Object).get("hero_id")
		if hero_id != null and not String(str(hero_id)).is_empty():
			return StringName(str(hero_id))
	return &"hero"


# --- Duck-typed state readers ------------------------------------------------

static func _read_value(source: Object, method: StringName) -> Variant:
	if source == null or not is_instance_valid(source) or not source.has_method(method):
		return null
	return source.call(method)


static func _read_bool(source: Object, method: StringName, fallback: bool) -> bool:
	var value: Variant = _read_value(source, method)
	if value is bool:
		return value as bool
	return fallback


static func _read_float(source: Object, method: StringName, fallback: float) -> float:
	var value: Variant = _read_value(source, method)
	if value is float or value is int:
		return float(value)
	return fallback


static func _is_dead(entity: Node, state_method: StringName) -> bool:
	var state_value: Variant = _read_value(entity, state_method)
	if state_value is Object and is_instance_valid(state_value as Object):
		var state: Object = state_value as Object
		if state.has_method("is_alive"):
			return not bool(state.call("is_alive"))
	if entity.has_method("is_alive"):
		return not bool(entity.call("is_alive"))
	return false
