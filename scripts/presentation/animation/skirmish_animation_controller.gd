class_name SkirmishAnimationController
extends Node
## Presentation-only animation controller for all skirmish units and buildings.
##
## Attaches one [ProceduralAnimator] per selectable combat entity through
## [ProceduralAnimationBinder] and drives every animator deterministically from
## [method advance] (or `_process` when auto-process is enabled). Tracked
## animators always have their own auto-process disabled so the controller is the
## single clock; `advance(delta)` is the only place poses are written.
##
## The controller only reads gameplay state (`get_worker_task`, `is_moving`,
## `get_attack_cooldown`, `get_health`, `is_alive`, task target id) and never
## mutates entity transforms, health, orders or any world state.

signal entity_attached(entity_id: int, animator: ProceduralAnimator)
signal entity_detached(entity_id: int)

const KIND_UNIT: StringName = &"unit"
const KIND_BUILDING: StringName = &"building"
const KIND_ANIMAL: StringName = &"animal"
const SHEEP_WALK_SPEED_RATIO: float = 0.55
const COOLDOWN_JUMP_EPSILON: float = 0.0001
const HEALTH_DROP_EPSILON: float = 0.0001
const RECONCILE_INTERVAL: float = 0.2


class TrackedEntity:
	extends RefCounted
	var entity: Node3D = null
	var entity_id: int = 0
	var animator: ProceduralAnimator = null
	var kind: StringName = &""
	var last_health: float = -1.0
	var last_task: StringName = &""
	var last_cooldown: float = 0.0
	var has_health: bool = false
	var has_cooldown: bool = false
	var dead: bool = false
	var seen_hit_count: int = 0
	var has_tool_kind: bool = false
	var last_tool_kind: StringName = &""
	var has_work_state: bool = false
	var last_work_state: int = WorkerWorkAnimator.State.NONE
	var last_work_target_id: int = -1
	var work_strike_pending: bool = false


## One live/dead sheep resource node tracked for [SheepAnimator]. Kept apart
## from [member _tracked] so unit/building animator queries stay unchanged.
class AnimalRecord:
	extends RefCounted
	var entity: Node3D = null
	var entity_id: int = 0
	var animator: SheepAnimator = null
	var visual_root: Node3D = null
	var bound_root: Node3D = null
	var rebuild_callback: Callable = Callable()
	var rebuild_connected: bool = false


var _world: Node3D = null
var _tracked: Dictionary = {}        # int entity_id -> TrackedEntity
var _animals: Dictionary = {}        # int entity_id -> AnimalRecord
var _wild_tracker: WildAnimalTracker = null
var _fish_tracker: FishShoalTracker = null
var _world_connections: Array = []   # [Signal, Callable]
var _auto_process: bool = true
var _visibility_provider: Callable = Callable()
var _ambient_animator: BuildingAmbientAnimator = null
var _reconcile_elapsed: float = RECONCILE_INTERVAL
var _candidate_scratch: Array = []
var _seen_scratch: Dictionary = {}


func _ready() -> void:
	set_process(_auto_process)


func _process(delta: float) -> void:
	advance(delta)


func _exit_tree() -> void:
	detach_all()


## Enables or disables frame-driven playback. Manual [method advance] still works.
func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	set_process(enabled)


func is_auto_processing() -> bool:
	return _auto_process


## Optional presentation hook: `Callable(world_position: Vector3, radius: float) -> bool`.
## While set, tracked entities whose position is reported invisible keep their
## record but skip animator.advance and pulse handling (no accumulated delta, so
## they resume from their current pose without a catch-up jump). Default unset
## keeps the original behavior. Pass an empty Callable to clear.
func set_visibility_provider(provider: Callable) -> void:
	_visibility_provider = provider
	if _wild_tracker != null:
		_wild_tracker.set_visibility_provider(provider)
	if _fish_tracker != null:
		_fish_tracker.set_visibility_provider(provider)


func clear_visibility_provider() -> void:
	_visibility_provider = Callable()
	if _wild_tracker != null:
		_wild_tracker.clear_visibility_provider()
	if _fish_tracker != null:
		_fish_tracker.clear_visibility_provider()


func has_visibility_provider() -> bool:
	return _visibility_provider.is_valid()


func _is_entity_visible(entity: Node3D, kind: StringName) -> bool:
	var center: Vector3 = entity.global_position + Vector3(0.0, 1.4, 0.0)
	var radius: float = 2.0 if kind == KIND_UNIT else 4.0
	var value: Variant = _visibility_provider.call(center, radius)
	if value is bool:
		return bool(value)
	return true


## Keeps gameplay-state baselines current while culled so no stale hit recoil
## or attack pulse fires when the entity becomes visible again.
func _sync_hidden_baseline(record: TrackedEntity, entity: Node3D) -> void:
	if record.has_health:
		record.last_health = _read_float(entity, &"get_health", record.last_health)
	record.last_task = _read_task(entity)
	if record.has_cooldown:
		record.last_cooldown = _read_float(entity, &"get_attack_cooldown", record.last_cooldown)
	if record.animator != null and is_instance_valid(record.animator):
		record.seen_hit_count = record.animator.get_hit_pulse_count()


## Binds the controller to a skirmish world: hooks entity_spawned/entity_removed
## (and unit_trained as a harmless fallback) and attaches animators to every
## selectable already present. Calling configure again detaches first.
func configure(world: Node3D) -> void:
	detach_all()
	if world == null or not is_instance_valid(world):
		return
	_world = world
	_connect_world_signal(&"entity_spawned", _on_entity_spawned)
	_connect_world_signal(&"entity_removed", _on_entity_removed)
	_connect_world_signal(&"unit_trained", _on_entity_spawned)
	_connect_world_signal(&"harvest_strike", _on_harvest_strike)
	refresh_from_world()


## Detaches every animator (restoring base VisualRoot/limb transforms),
## disconnects world signals and forgets the world.
func detach_all() -> void:
	for entity_id: int in _tracked.keys():
		var record: TrackedEntity = _tracked[entity_id] as TrackedEntity
		if record != null and record.entity != null and is_instance_valid(record.entity):
			ProceduralAnimationBinder.detach(record.entity)
		entity_detached.emit(entity_id)
	_tracked.clear()
	if _ambient_animator != null:
		_ambient_animator.unregister_all()
		_ambient_animator.reset()
	_detach_all_animals()
	for entry: Variant in _world_connections:
		if entry is Array and (entry as Array).size() == 2:
			var sig: Signal = (entry as Array)[0] as Signal
			var callback: Callable = (entry as Array)[1] as Callable
			var target: Object = sig.get_object()
			if target != null and is_instance_valid(target) and sig.is_connected(callback):
				sig.disconnect(callback)
	_world_connections.clear()
	_world = null
	_reconcile_elapsed = RECONCILE_INTERVAL
	_candidate_scratch.clear()


func _connect_world_signal(signal_name: StringName, callback: Callable) -> void:
	if _world == null or not is_instance_valid(_world) or not _world.has_signal(signal_name):
		return
	var sig: Signal = Signal(_world, signal_name)
	if not sig.is_connected(callback):
		sig.connect(callback)
		_world_connections.append([sig, callback])


func _on_entity_spawned(entity: Variant) -> void:
	if entity is Node3D and is_instance_valid(entity as Node3D):
		_ensure_tracked(entity as Node3D)


func _on_entity_removed(entity_id: int) -> void:
	_retire_animal(entity_id)
	if _wild_tracker != null:
		_wild_tracker.retire(entity_id)
	if _fish_tracker != null:
		_fish_tracker.retire(entity_id)
	_ambient_unregister(entity_id)
	var record: TrackedEntity = _tracked.get(entity_id) as TrackedEntity
	if record == null:
		return
	_tracked.erase(entity_id)
	# The world queue_frees removed entities right after emitting. Trigger the
	# death topple now and hand the animator back to its own clock so the corpse
	# settles safely whether the node lingers or is freed this frame.
	if record.animator != null and is_instance_valid(record.animator):
		if record.entity != null and is_instance_valid(record.entity):
			ProceduralAnimationBinder.notify_death(record.entity)
		record.animator.set_auto_process(true)
	entity_detached.emit(entity_id)


# --- Public queries -----------------------------------------------------------

func get_animator_for(entity_id: int) -> ProceduralAnimator:
	var record: TrackedEntity = _tracked.get(entity_id) as TrackedEntity
	if record == null or record.animator == null or not is_instance_valid(record.animator):
		return null
	if record.entity == null or not is_instance_valid(record.entity):
		return null
	return record.animator


func get_tracked_count() -> int:
	var count: int = 0
	for entity_id: int in _tracked.keys():
		var record: TrackedEntity = _tracked[entity_id] as TrackedEntity
		if record != null and record.entity != null and is_instance_valid(record.entity) \
				and record.animator != null and is_instance_valid(record.animator):
			count += 1
	return count


func get_tracked_ids() -> Array[int]:
	var ids: Array[int] = []
	for entity_id: int in _tracked.keys():
		var record: TrackedEntity = _tracked[entity_id] as TrackedEntity
		if record != null and record.entity != null and is_instance_valid(record.entity):
			ids.append(entity_id)
	ids.sort()
	return ids


## Sheep animator bound to a tracked live/carcass sheep node (null if the node
## is not tracked or its model has no animation pivots, e.g. a carcass).
func get_sheep_animator_for(entity_id: int) -> SheepAnimator:
	var record: AnimalRecord = _animals.get(entity_id) as AnimalRecord
	if record == null or record.animator == null or not is_instance_valid(record.animator):
		return null
	if record.entity == null or not is_instance_valid(record.entity):
		return null
	return record.animator


## Number of valid sheep nodes currently tracked (alive, carried or carcass).
func get_tracked_animal_count() -> int:
	var count: int = 0
	for entity_id: int in _animals.keys():
		var record: AnimalRecord = _animals[entity_id] as AnimalRecord
		if record != null and record.entity != null and is_instance_valid(record.entity):
			count += 1
	return count


## Deer/boar animator bound to a tracked wild node (null when untracked; a
## carcass swap can leave a valid but unbound animator, so check is_bound()).
func get_wild_animal_animator_for(entity_id: int) -> WildAnimalAnimator:
	return _get_wild_tracker().get_animator_for(entity_id)


## Number of valid deer/boar nodes currently tracked (alive or carcass). Kept
## apart from get_tracked_animal_count(), which counts sheep only.
func get_tracked_wild_animal_count() -> int:
	return _get_wild_tracker().get_tracked_count()


func _get_wild_tracker() -> WildAnimalTracker:
	if _wild_tracker == null:
		_wild_tracker = WildAnimalTracker.new()
		if _visibility_provider.is_valid():
			_wild_tracker.set_visibility_provider(_visibility_provider)
	return _wild_tracker


## Fish shoal animator bound to a tracked fish resource node (null when
## untracked or its model has no shoal pivots).
func get_fish_shoal_animator_for(entity_id: int) -> FishShoalAnimator:
	return _get_fish_tracker().get_animator_for(entity_id)


## Number of valid fish shoal nodes currently tracked. Kept apart from sheep
## and wild animal counts.
func get_tracked_fish_count() -> int:
	return _get_fish_tracker().get_tracked_count()


func _get_fish_tracker() -> FishShoalTracker:
	if _fish_tracker == null:
		_fish_tracker = FishShoalTracker.new()
		if _visibility_provider.is_valid():
			_fish_tracker.set_visibility_provider(_visibility_provider)
	return _fish_tracker


func get_world() -> Node3D:
	if _world != null and is_instance_valid(_world):
		return _world
	return null


## Ambient animator driving the constructed-building motions (mill sails, banners,
## torches, smoke...). Created lazily; owned by this controller.
func get_ambient_animator() -> BuildingAmbientAnimator:
	if _ambient_animator == null:
		_ambient_animator = BuildingAmbientAnimator.new()
	return _ambient_animator


func _ambient_unregister(entity_id: int) -> void:
	if _ambient_animator != null:
		_ambient_animator.unregister(entity_id)


## Registers (or re-registers after a visual rebuild) the building's primary
## model with the ambient animator. Presentation only; cheap per-tick check.
func _ambient_sync_model(entity: Node3D, entity_id: int) -> void:
	var ambient: BuildingAmbientAnimator = get_ambient_animator()
	var model_root: Node3D = _read_building_model_root(entity)
	if model_root == null:
		return
	if ambient.has_entity(entity_id) and ambient.get_model_root(entity_id) == model_root:
		return
	var building_id: StringName = _read_building_id(entity)
	var model_key: StringName = _read_unit_model_key(entity)
	if ambient.has_entity(entity_id):
		ambient.unregister(entity_id)
	ambient.register(model_root, entity_id, building_id, model_key)
	# Collapse the ~140 static primitive parts into one merged mesh per
	# material after decoration/tagging; ambient motion nodes stay intact.
	StaticModelBatcher.merge_model(
		model_root, "building|%s|%s" % [String(building_id), String(model_key)]
	)
	# Sites and hidden/invalid buildings register inactive so they sit at rest.
	if not _read_bool(entity, &"is_constructed", true) or not entity.is_visible_in_tree():
		ambient.set_entity_active(entity_id, false)


## Reconciles tracked entries with the world's current selectables: attaches
## animators to new units/buildings (ignoring resource nodes) and retires
## entries that vanished from the world without a signal. Safe when the world
## was freed (drops everything).
func refresh_from_world() -> void:
	if _world == null or not is_instance_valid(_world):
		if _world != null:
			_world = null
			_drop_all_records()
		return
	if not _world.has_method("get_selectables"):
		return
	var selectables: Variant = _world.call("get_selectables")
	if not (selectables is Array):
		return
	var seen: Dictionary = _seen_scratch
	seen.clear()
	for candidate: Variant in selectables as Array:
		if not (candidate is Node3D) or not is_instance_valid(candidate as Node3D):
			continue
		var entity: Node3D = candidate as Node3D
		var entity_id: int = _read_entity_id(entity)
		if entity_id == 0:
			continue
		seen[entity_id] = true
		_ensure_tracked(entity)
	for entity_id: int in _tracked.keys():
		if not seen.has(entity_id):
			_retire(entity_id)
	var nodes_list: Array = []
	if _world.has_method("get_resource_nodes"):
		var nodes_value: Variant = _world.call("get_resource_nodes")
		if nodes_value is Array:
			nodes_list = nodes_value as Array
			_get_fish_tracker().refresh(nodes_list)
	_candidate_scratch.assign(selectables as Array)
	_candidate_scratch.append_array(nodes_list)
	_refresh_animals(_candidate_scratch)
	_get_wild_tracker().refresh(_candidate_scratch)


func _drop_all_records() -> void:
	for entity_id: int in _tracked.keys():
		var record: TrackedEntity = _tracked[entity_id] as TrackedEntity
		if record != null and record.animator != null and is_instance_valid(record.animator):
			record.animator.set_auto_process(true)
		entity_detached.emit(entity_id)
	_tracked.clear()
	if _ambient_animator != null:
		_ambient_animator.unregister_all()
	_detach_all_animals()


## Retires a tracked entity that left the world without entity_removed.
func _retire(entity_id: int) -> void:
	_ambient_unregister(entity_id)
	var record: TrackedEntity = _tracked.get(entity_id) as TrackedEntity
	if record == null:
		return
	_tracked.erase(entity_id)
	if record.animator != null and is_instance_valid(record.animator):
		if record.entity != null and is_instance_valid(record.entity):
			ProceduralAnimationBinder.notify_death(record.entity)
		record.animator.set_auto_process(true)
	entity_detached.emit(entity_id)


func _ensure_tracked(entity: Node3D) -> void:
	if entity == null or not is_instance_valid(entity):
		return
	var entity_id: int = _read_entity_id(entity)
	if entity_id == 0:
		return
	var existing: TrackedEntity = _tracked.get(entity_id) as TrackedEntity
	if existing != null:
		if existing.entity == entity and existing.animator != null and is_instance_valid(existing.animator):
			if existing.kind == KIND_BUILDING:
				_ambient_sync_model(entity, entity_id)
			return
		# Entity id reused by a different node (e.g. a fresh world): retire old.
		_retire(entity_id)
	var kind: StringName = _classify_entity(entity)
	if kind == &"":
		return
	var variation: Dictionary = {}
	var animator: ProceduralAnimator = null
	if kind == KIND_BUILDING:
		animator = ProceduralAnimationBinder.attach_to_building(entity, false)
	else:
		# Subtle deterministic per-unit visual variation (presentation only).
		var unit_visual_root: Node3D = _read_unit_visual_root(entity)
		if unit_visual_root != null:
			variation = UnitVariation.apply_to_visual_root(
				unit_visual_root, entity_id, _read_unit_model_key(entity)
			)
		animator = ProceduralAnimationBinder.attach_to_unit(entity, false)
		# Keep weapon/offhand/tool kinds in sync with the unit's model profile,
		# including after controller re-attach with an existing animator.
		ProceduralAnimationBinder.sync_equipment_kinds(animator, entity)
	if animator == null or not is_instance_valid(animator):
		return
	if kind == KIND_UNIT and not variation.is_empty():
		animator.set_phase_offset(float(variation.get("phase", 0.0)))
	# Single clock: the controller advances tracked animators in advance().
	animator.set_auto_process(false)
	var record: TrackedEntity = TrackedEntity.new()
	record.entity = entity
	record.entity_id = entity_id
	record.animator = animator
	record.kind = kind
	record.last_task = _read_task(entity)
	record.has_health = entity.has_method("get_health")
	if record.has_health:
		record.last_health = _read_float(entity, &"get_health", 0.0)
	record.has_cooldown = kind == KIND_UNIT and entity.has_method("get_attack_cooldown")
	if record.has_cooldown:
		record.last_cooldown = _read_float(entity, &"get_attack_cooldown", 0.0)
	record.dead = not _is_alive(entity)
	record.seen_hit_count = animator.get_hit_pulse_count()
	_update_worker_tool(record)
	_tracked[entity_id] = record
	if kind == KIND_BUILDING:
		_ambient_sync_model(entity, entity_id)
	entity_attached.emit(entity_id, animator)


# --- Deterministic tick -------------------------------------------------------

## Advances every tracked animator by [param delta]. World reconciliation is
## throttled to RECONCILE_INTERVAL (immediate first pass); order per tick:
## validity/death -> mode mapping -> health-drop hit recoil (units only) ->
## attack cooldown-jump pulse -> animator.advance(delta).
func advance(delta: float) -> void:
	var step: float = maxf(delta, 0.0)
	_reconcile_elapsed += step
	if _reconcile_elapsed >= RECONCILE_INTERVAL:
		_reconcile_elapsed = 0.0
		refresh_from_world()
	for entity_id: int in _tracked.keys():
		var record: TrackedEntity = _tracked.get(entity_id) as TrackedEntity
		if record == null:
			continue
		if record.entity == null or not is_instance_valid(record.entity) \
				or record.animator == null or not is_instance_valid(record.animator):
			if record != null:
				_ambient_unregister(entity_id)
				_tracked.erase(entity_id)
				entity_detached.emit(entity_id)
			continue
		if _visibility_provider.is_valid() and not _is_entity_visible(record.entity, record.kind):
			if record.kind == KIND_BUILDING:
				get_ambient_animator().set_entity_active(entity_id, false)
			_sync_hidden_baseline(record, record.entity)
			continue
		_update_record(record, step)
	_prune_dead_records()
	get_ambient_animator().advance(step)
	_advance_animals(step)


func _update_record(record: TrackedEntity, step: float) -> void:
	var entity: Node3D = record.entity
	var animator: ProceduralAnimator = record.animator
	if record.kind == KIND_BUILDING:
		_ambient_sync_model(entity, record.entity_id)
	if not _is_alive(entity):
		# Death topple comes from UnitState.died via the binder; this
		# explicit notify covers states that died without emitting the signal.
		if record.kind == KIND_BUILDING:
			get_ambient_animator().set_entity_active(record.entity_id, false)
		ProceduralAnimationBinder.notify_death(entity)
		record.dead = true
		animator.advance(step)
		return

	# 1. Mode mapping (units only; buildings are fully handled by their binder).
	if record.kind == KIND_UNIT:
		_update_worker_tool(record)
		_update_worker_work_state(record)
		var desired: int = _desired_unit_mode(entity)
		if animator.get_mode() != desired:
			animator.set_mode(desired)

	# 2. Hit recoil: tracked units whose health dropped while still alive.
	#    The binder's state health_changed listener usually pulses recoil first
	#    during the world tick; only emit the fallback pulse if none was seen.
	#    Buildings are excluded: damage never rocks a building (damage stages,
	#    burning and rubble are owned by BuildingDamageVisual), but their health
	#    baseline still updates so no stale pulse accumulates.
	if record.has_health:
		var health_now: float = _read_float(entity, &"get_health", record.last_health)
		if record.kind != KIND_BUILDING \
				and health_now < record.last_health - HEALTH_DROP_EPSILON and health_now > 0.0:
			if animator.get_hit_pulse_count() == record.seen_hit_count:
				ProceduralAnimationBinder.notify_hit(entity)
		record.last_health = health_now
		record.seen_hit_count = animator.get_hit_pulse_count()

	# 3. Attack pulse: a new swing starts when the attack cooldown jumps upward
	#    (world calls start_attack_cooldown right before applying damage).
	if record.has_cooldown:
		var cooldown_now: float = _read_float(entity, &"get_attack_cooldown", record.last_cooldown)
		var task: StringName = _read_task(entity)
		if task == &"attack" and cooldown_now > record.last_cooldown + COOLDOWN_JUMP_EPSILON:
			ProceduralAnimationBinder.notify_attack(entity)
		record.last_cooldown = cooldown_now
		record.last_task = task

	if record.kind == KIND_BUILDING:
		# Ambient motion only runs on finished, visible buildings (sites and
		# hidden buildings stay at rest).
		var constructed: bool = _read_bool(entity, &"is_constructed", true)
		var rendered: bool = entity.is_visible_in_tree()
		get_ambient_animator().set_entity_active(record.entity_id, constructed and rendered)

	animator.advance(step)


## Job-aware worker tool sync (presentation only): reads the worker's live
## task/target/carried/specialization via [WorkerToolRig] and calls
## animator.set_tool_kind only when the resolved kind changed. Non-workers get
## set_tool_kind(&"") once. Without a world the authored tool is left as-is.
func _update_worker_tool(record: TrackedEntity) -> void:
	if _world == null or not is_instance_valid(_world):
		return
	if record.kind != KIND_UNIT or record.animator == null or not is_instance_valid(record.animator):
		return
	var entity: Node3D = record.entity
	if entity == null or not is_instance_valid(entity):
		return
	var kind: StringName = &""
	if entity.has_method("is_worker") and bool(entity.call("is_worker")):
		kind = WorkerToolRig.resolve_for_unit(entity, _world)
		if kind == &"":
			kind = WorkerToolRules.DEFAULT_TOOL
	if record.has_tool_kind and record.last_tool_kind == kind:
		return
	record.has_tool_kind = true
	record.last_tool_kind = kind
	record.animator.set_tool_kind(kind)


## Forwards world harvest strikes to the matching worker's strike-synced cycle
## (tree chop, animal slaughter). Purely presentation timing.
func _on_harvest_strike(node_id: int, _kind: StringName, _strike_kind: StringName, _hits_done: int, _hits_total: int, _ground_pos: Vector3) -> void:
	_get_wild_tracker().notify_struck(node_id)
	for entity_id: int in _tracked.keys():
		var record: TrackedEntity = _tracked.get(entity_id) as TrackedEntity
		if record == null or record.kind != KIND_UNIT or record.entity == null or not is_instance_valid(record.entity):
			continue
		if not record.has_work_state:
			continue
		var target_id: int = _read_int(record.entity, &"get_task_target_id", -1)
		if target_id == node_id:
			record.work_strike_pending = true


## Live worker work sub-state sync (presentation only): resolves the worker's
## current activity from read-only getters and pushes it to the animator so
## travel, chop, mine, forage, farm, slaughter, build and carry poses differ
## while GATHER / BUILD modes stay unchanged.
func _update_worker_work_state(record: TrackedEntity) -> void:
	if _world == null or not is_instance_valid(_world):
		return
	if record.animator == null or not is_instance_valid(record.animator):
		return
	var entity: Node3D = record.entity
	var is_worker: bool = entity != null and is_instance_valid(entity) and entity.has_method("is_worker") and bool(entity.call("is_worker"))
	if not is_worker:
		if record.last_work_state != WorkerWorkAnimator.State.NONE:
			record.has_work_state = true
			record.last_work_state = WorkerWorkAnimator.State.NONE
			record.last_work_target_id = -1
			record.work_strike_pending = false
			record.animator.set_worker_work_state(WorkerWorkAnimator.State.NONE)
			record.animator.clear_work_facing_target()
		return
	var state: int = WorkerWorkAnimator.resolve_state(entity, _world)
	var target_id: int = _read_int(entity, &"get_task_target_id", 0)
	var state_changed: bool = state != record.last_work_state or (state != WorkerWorkAnimator.State.NONE and target_id != record.last_work_target_id)
	if state_changed:
		if state == record.last_work_state:
			record.animator.restart_worker_work_cycle()
		else:
			record.animator.set_worker_work_state(state)
		record.last_work_state = state
		record.last_work_target_id = target_id
		record.work_strike_pending = false
	record.has_work_state = true
	var facing: Dictionary = WorkerWorkAnimator.resolve_work_facing(entity, _world, state)
	if bool(facing.get("has_target", false)):
		record.animator.set_work_facing_target(float(facing.get("yaw", 0.0)))
	else:
		record.animator.clear_work_facing_target()
	if record.work_strike_pending:
		record.work_strike_pending = false
		if WorkerWorkAnimator.is_strike_synced(state):
			record.animator.notify_worker_strike()


func _prune_dead_records() -> void:
	for entity_id: int in _tracked.keys():
		var record: TrackedEntity = _tracked.get(entity_id) as TrackedEntity
		if record == null:
			_tracked.erase(entity_id)
			continue
		if record.entity == null or not is_instance_valid(record.entity) \
				or record.animator == null or not is_instance_valid(record.animator):
			_ambient_unregister(entity_id)
			_tracked.erase(entity_id)
			entity_detached.emit(entity_id)


## Presentation-only mode heuristic for skirmish units:
## gather/deliver/harvest -> GATHER, build/repair -> BUILD, attack -> ATTACK
## only inside weapon reach (otherwise MOVE while approaching the target),
## moving -> MOVE, otherwise IDLE.
func _desired_unit_mode(entity: Node3D) -> int:
	var task: StringName = _read_task(entity)
	if task == &"gather" or task == &"deliver" or task == &"harvest":
		return ProceduralAnimator.Mode.GATHER
	if task == &"build" or task == &"repair":
		return ProceduralAnimator.Mode.BUILD
	if task == &"attack":
		if _is_attack_target_in_reach(entity):
			return ProceduralAnimator.Mode.ATTACK
		return ProceduralAnimator.Mode.MOVE
	if task == &"move" or _read_bool(entity, &"is_moving", false):
		return ProceduralAnimator.Mode.MOVE
	return ProceduralAnimator.Mode.IDLE


## True when the entity's current attack-task target lies within weapon reach
## (same planar reach rule the world uses: attack range + target body radius).
## Missing world/target info falls back to true so the strike pose still plays.
func _is_attack_target_in_reach(entity: Node3D) -> bool:
	if _world == null or not is_instance_valid(_world):
		return true
	if not entity.has_method("get_task_target_id") or not entity.has_method("get_attack_range"):
		return true
	var target_id: int = _read_int(entity, &"get_task_target_id", 0)
	if target_id == 0 or not _world.has_method("get_entity_by_id"):
		return true
	var target_value: Variant = _world.call("get_entity_by_id", target_id)
	if not (target_value is Node3D) or not is_instance_valid(target_value as Node3D):
		return true
	var target: Node3D = target_value as Node3D
	var reach: float = _read_float(entity, &"get_attack_range", 0.0) + _read_target_body_radius(target)
	var dx: float = entity.global_position.x - target.global_position.x
	var dz: float = entity.global_position.z - target.global_position.z
	return dx * dx + dz * dz <= reach * reach


static func _read_target_body_radius(target: Node3D) -> float:
	if target.has_method("get_footprint_radius"):
		return _read_float(target, &"get_footprint_radius", 0.35)
	if target.has_method("get_resource_kind"):
		return _read_float(target, &"get_selection_radius", 0.7) * 0.5
	return 0.35


# --- Duck-typed readers -------------------------------------------------------

static func _classify_entity(entity: Node3D) -> StringName:
	if entity.has_method("get_entity_kind"):
		var kind: StringName = StringName(entity.call("get_entity_kind"))
		if kind == KIND_UNIT or kind == KIND_BUILDING:
			return kind
		return &""
	if entity.has_method("get_worker_task") or entity.has_method("is_moving"):
		return KIND_UNIT
	if entity.has_method("is_constructed") or entity.has_method("get_construction_progress"):
		return KIND_BUILDING
	return &""


static func _read_unit_visual_root(entity: Node) -> Node3D:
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


static func _read_unit_model_key(entity: Node) -> StringName:
	if entity == null or not is_instance_valid(entity):
		return &"unit"
	if entity.has_method("get_model_key"):
		var value: Variant = entity.call("get_model_key")
		if value != null and not String(str(value)).is_empty():
			return StringName(str(value))
	var definition: Variant = entity.get("definition")
	if definition is Object and is_instance_valid(definition as Object):
		var model_key: Variant = (definition as Object).get("model_key")
		if model_key != null and not String(str(model_key)).is_empty():
			return StringName(str(model_key))
	return &"unit"


## Finished model root of a building (primary factory model under VisualRoot).
static func _read_building_model_root(entity: Node) -> Node3D:
	if entity == null or not is_instance_valid(entity):
		return null
	if entity.has_method("get_primary_model"):
		var value: Variant = entity.call("get_primary_model")
		if value is Node3D and is_instance_valid(value as Node3D):
			return value as Node3D
	var visual_root: Node3D = _read_unit_visual_root(entity)
	if visual_root == null:
		return null
	for child: Node in visual_root.get_children():
		if child is Node3D and is_instance_valid(child as Node3D) and String(child.name) != "Foundation":
			return child as Node3D
	return null


## Data id of a building entity's definition (empty for non-buildings).
static func _read_building_id(entity: Node) -> StringName:
	if entity == null or not is_instance_valid(entity):
		return &""
	var definition: Variant = entity.get("definition")
	if definition is Object and is_instance_valid(definition as Object):
		var id_value: Variant = (definition as Object).get("building_id")
		if id_value != null and not String(str(id_value)).is_empty():
			return StringName(str(id_value))
	return &""


static func _read_entity_id(entity: Node) -> int:
	if entity.has_method("get_entity_id"):
		var value: Variant = entity.call("get_entity_id")
		if value is int or value is float:
			return int(value)
	var property: Variant = entity.get("entity_id")
	if property is int or property is float:
		return int(property)
	return 0


static func _read_task(entity: Node) -> StringName:
	var value: Variant = null
	if entity.has_method("get_worker_task"):
		value = entity.call("get_worker_task")
	elif entity.has_method("get_task"):
		value = entity.call("get_task")
	if value is StringName:
		return value as StringName
	if value is String:
		return StringName(value)
	return &""


static func _is_alive(entity: Node) -> bool:
	if entity.has_method("is_alive"):
		return bool(entity.call("is_alive"))
	if entity.has_method("get_state"):
		var state: Variant = entity.call("get_state")
		if state is Object and is_instance_valid(state as Object) and (state as Object).has_method("is_alive"):
			return bool((state as Object).call("is_alive"))
	return true


static func _read_float(source: Object, method: StringName, fallback: float) -> float:
	if source == null or not is_instance_valid(source) or not source.has_method(method):
		return fallback
	var value: Variant = source.call(method)
	if value is float or value is int:
		return float(value)
	return fallback


static func _read_int(source: Object, method: StringName, fallback: int) -> int:
	if source == null or not is_instance_valid(source) or not source.has_method(method):
		return fallback
	var value: Variant = source.call(method)
	if value is int or value is float:
		return int(value)
	return fallback


static func _read_bool(source: Object, method: StringName, fallback: bool) -> bool:
	if source == null or not is_instance_valid(source) or not source.has_method(method):
		return fallback
	var value: Variant = source.call(method)
	return bool(value) if value is bool else fallback


# --- Sheep / livestock animal records ----------------------------------------

## Reconciles animal records with [param candidates] (selectable nodes, plus
## optional resource-node lists). Records stay alive while their node is valid
## even when absent from the lists (carried sheep are not selectable); they are
## retired only when freed, invalid or no longer a sheep resource node.
func _refresh_animals(candidates: Array) -> void:
	_discover_animals(candidates)
	for entity_id: int in _animals.keys():
		var record: AnimalRecord = _animals[entity_id] as AnimalRecord
		if record == null or record.entity == null or not is_instance_valid(record.entity) \
				or not _is_sheep_node(record.entity):
			_retire_animal(entity_id)
			continue
		var current_root: Node3D = _read_unit_visual_root(record.entity)
		if current_root != null and current_root != record.bound_root:
			_rebind_animal(record, record.entity)


func _discover_animals(candidates: Array) -> void:
	for candidate: Variant in candidates:
		if candidate is Node3D and is_instance_valid(candidate as Node3D):
			var entity: Node3D = candidate as Node3D
			if _is_sheep_node(entity):
				_ensure_animal_tracked(entity)


static func _is_sheep_node(entity: Node) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	if not entity.has_method("get_entity_kind") or not entity.has_method("get_resource_kind"):
		return false
	var kind: Variant = entity.call("get_entity_kind")
	if StringName(kind) != &"resource_node":
		return false
	var resource_kind: Variant = entity.call("get_resource_kind")
	return StringName(resource_kind) == &"sheep"


func _ensure_animal_tracked(entity: Node3D) -> void:
	if entity == null or not is_instance_valid(entity):
		return
	var entity_id: int = _read_entity_id(entity)
	if entity_id == 0:
		return
	var existing: AnimalRecord = _animals.get(entity_id) as AnimalRecord
	if existing != null:
		if existing.entity == entity and existing.animator != null and is_instance_valid(existing.animator):
			var existing_root: Node3D = _read_unit_visual_root(entity)
			if existing_root != null and existing_root != existing.bound_root:
				_rebind_animal(existing, entity)
			return
		_retire_animal(entity_id)
	var record: AnimalRecord = AnimalRecord.new()
	record.entity = entity
	record.entity_id = entity_id
	record.animator = SheepAnimator.new()
	_animals[entity_id] = record
	if entity.has_signal("visual_rebuilt"):
		var callback: Callable = Callable(self, "_on_animal_visual_rebuilt").bind(entity_id)
		var sig: Signal = Signal(entity, &"visual_rebuilt")
		if not sig.is_connected(callback):
			sig.connect(callback)
			record.rebuild_callback = callback
			record.rebuild_connected = true
	_rebind_animal(record, entity)


func _rebind_animal(record: AnimalRecord, entity: Node3D) -> void:
	if record == null or record.animator == null or not is_instance_valid(record.animator):
		return
	if entity == null or not is_instance_valid(entity):
		return
	record.entity = entity
	var root: Node3D = _read_unit_visual_root(entity)
	record.visual_root = root
	record.bound_root = null
	if root == null or not is_instance_valid(root):
		record.animator.unbind()
		return
	if record.animator.bind(root, record.entity_id):
		record.bound_root = root


func _on_animal_visual_rebuilt(_node: Variant, entity_id: int) -> void:
	var record: AnimalRecord = _animals.get(entity_id) as AnimalRecord
	if record == null:
		return
	if record.entity == null or not is_instance_valid(record.entity):
		_retire_animal(entity_id)
		return
	# Carcass swaps replace the pivoted model; bind then fails -> static pose.
	_rebind_animal(record, record.entity)


func _advance_animals(step: float) -> void:
	for entity_id: int in _animals.keys():
		var record: AnimalRecord = _animals[entity_id] as AnimalRecord
		if record == null or record.entity == null or not is_instance_valid(record.entity) \
				or record.animator == null or not is_instance_valid(record.animator):
			_retire_animal(entity_id)
			continue
		if _visibility_provider.is_valid() and not _is_entity_visible(record.entity, KIND_ANIMAL):
			continue
		if not record.animator.is_bound():
			continue
		var mode_value: Variant = &"graze"
		if record.entity.has_method("get_behavior_mode"):
			mode_value = record.entity.call("get_behavior_mode")
		var mode: StringName = StringName(mode_value)
		var moving: bool = mode == &"walk"
		var ratio: float = 0.0
		if moving:
			ratio = SHEEP_WALK_SPEED_RATIO
			if record.entity.has_method("get_behavior_speed_ratio"):
				ratio = float(record.entity.call("get_behavior_speed_ratio"))
		record.animator.advance(step, mode, moving, ratio)
	_get_wild_tracker().advance(step)
	_get_fish_tracker().advance(step)


func _retire_animal(entity_id: int) -> void:
	var record: AnimalRecord = _animals.get(entity_id) as AnimalRecord
	if record == null:
		return
	_animals.erase(entity_id)
	_disconnect_animal(record)


func _disconnect_animal(record: AnimalRecord) -> void:
	if record == null:
		return
	if record.rebuild_connected and record.rebuild_callback.is_valid() \
			and record.entity != null and is_instance_valid(record.entity):
		var sig: Signal = Signal(record.entity, &"visual_rebuilt")
		if sig.is_connected(record.rebuild_callback):
			sig.disconnect(record.rebuild_callback)
	record.rebuild_connected = false
	record.rebuild_callback = Callable()
	if record.animator != null and is_instance_valid(record.animator):
		record.animator.unbind()
	record.visual_root = null
	record.bound_root = null


func _detach_all_animals() -> void:
	for entity_id: int in _animals.keys():
		var record: AnimalRecord = _animals[entity_id] as AnimalRecord
		_disconnect_animal(record)
	_animals.clear()
	if _wild_tracker != null:
		_wild_tracker.detach_all()
	if _fish_tracker != null:
		_fish_tracker.detach_all()
