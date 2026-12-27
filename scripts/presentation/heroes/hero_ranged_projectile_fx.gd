class_name HeroRangedProjectileFx
extends Node3D
## Client-side presentation for aimed hero ranged shots.
##
## Listens to the world's authoritative [HeroRangedAttackService]
## (`world.get_hero_ranged_service()`) and animates pooled primitive
## projectiles (arrow / bolt / dagger / javelin) with additive trails and
## pooled impact flashes from `shot_fired` to `shot_resolved`. Flight is a pure
## function of elapsed time and the shot's `from` / `to` / `travel_time`, so it
## is deterministic and safe to drive from tests via [method advance]. The node
## never owns gameplay state, never creates physics bodies and allocates
## nothing per frame.

const POOL_PER_KIND: int = 4
const IMPACT_POOL_SIZE: int = 8
const IMPACT_DURATION: float = 0.28
const TRAIL_ALPHA_START: float = 0.42
const TRAIL_ALPHA_END: float = 0.16
const IMPACT_SCALE_START: float = 0.55
const IMPACT_SCALE_END: float = 1.9

var _world: Node = null
var _service: HeroRangedAttackService = null
var _auto_process: bool = true
var _pools_built: bool = false
## kind -> Array[Dictionary] pooled projectile slots.
var _pools: Dictionary = {}
## Slots currently flying, in fire order.
var _active: Array[Dictionary] = []
## shot_id -> true for shots whose visual is still flying.
var _flying_ids: Dictionary = {}
## shot_id -> hit flag reported by shot_resolved before the visual landed.
var _resolved_hits: Dictionary = {}
var _impact_slots: Array[Dictionary] = []
var _last_impact_position: Vector3 = Vector3.ZERO
var _last_impact_hit: bool = false


func _ready() -> void:
	_ensure_pools()
	set_process(_auto_process)


func _process(delta: float) -> void:
	if _auto_process:
		advance(delta)


## Binds the FX to [param world]; resolves its ranged service (may be null
## until the world creates one). Safe to call before or after [method _ready].
func configure(world: Node) -> void:
	_ensure_pools()
	_disconnect_service()
	_world = world
	_service = null
	reset_fx()
	_refresh_service()


## Enables/disables automatic _process ticking (tests drive [method advance]).
func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	set_process(enabled)


## True while a valid ranged service is bound.
func is_bound_to_service() -> bool:
	return _service != null and is_instance_valid(_service)


## Number of projectiles currently flying.
func get_active_projectile_count() -> int:
	return _active.size()


## Number of pooled projectile visuals built for [param kind] (0 if unknown).
func get_pool_size(kind: StringName) -> int:
	if not _pools.has(kind):
		return 0
	return (_pools[kind] as Array).size()

func get_active_visual_position(shot_id: int) -> Vector3:
	for slot: Dictionary in _active:
		if int(slot["shot_id"]) == shot_id:
			return (slot["visual"] as Node3D).global_position
	return Vector3.ZERO
func get_active_visual_forward(shot_id: int) -> Vector3:
	for slot: Dictionary in _active:
		if int(slot["shot_id"]) == shot_id:
			return -(slot["visual"] as Node3D).global_transform.basis.z
	return Vector3.ZERO
func get_last_impact_position() -> Vector3:
	return _last_impact_position

func get_last_impact_hit() -> bool:
	return _last_impact_hit

func has_active_impact() -> bool:
	for impact: Dictionary in _impact_slots:
		if bool(impact.get("active", false)):
			return true
	return false


## Hides every projectile/impact and clears flight bookkeeping (keeps pools).
func reset_fx() -> void:
	for slot: Dictionary in _active:
		_hide_slot(slot)
	_active.clear()
	_flying_ids.clear()
	_resolved_hits.clear()
	for raw_kind: Variant in _pools.keys():
		for slot: Dictionary in (_pools[raw_kind] as Array):
			_hide_slot(slot)
	for impact: Dictionary in _impact_slots:
		_hide_impact(impact)


## Advances in-flight projectiles and impact flashes by [param delta] seconds.
func advance(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	_refresh_service()
	_advance_projectiles(delta)
	_advance_impacts(delta)


# --- Service binding --------------------------------------------------------

func _refresh_service() -> void:
	if _world == null or not is_instance_valid(_world):
		if _service != null:
			_disconnect_service()
			reset_fx()
		return
	if _service != null and is_instance_valid(_service):
		return
	_service = null
	if not _world.has_method("get_hero_ranged_service"):
		return
	var resolved: Variant = _world.call("get_hero_ranged_service")
	if not (resolved is HeroRangedAttackService):
		return
	_service = resolved as HeroRangedAttackService
	if not _service.shot_fired.is_connected(_on_shot_fired):
		_service.shot_fired.connect(_on_shot_fired)
	if not _service.shot_resolved.is_connected(_on_shot_resolved):
		_service.shot_resolved.connect(_on_shot_resolved)


func _disconnect_service() -> void:
	if _service != null and is_instance_valid(_service):
		if _service.shot_fired.is_connected(_on_shot_fired):
			_service.shot_fired.disconnect(_on_shot_fired)
		if _service.shot_resolved.is_connected(_on_shot_resolved):
			_service.shot_resolved.disconnect(_on_shot_resolved)
	_service = null


# --- Pool construction ------------------------------------------------------

func _ensure_pools() -> void:
	if _pools_built:
		return
	_pools_built = true
	for kind: StringName in SkirmishHeroRangedRules.VALID_PROJECTILE_KINDS:
		var slots: Array[Dictionary] = []
		for index: int in range(POOL_PER_KIND):
			var visual: Node3D = HeroRangedFxFactory.build_projectile_visual(kind)
			visual.name = "%s_%d" % [String(kind), index]
			visual.visible = false
			var trail: MeshInstance3D = HeroRangedFxFactory.build_trail_mesh(kind)
			var trail_material: StandardMaterial3D = trail.mesh.material as StandardMaterial3D
			var trail_length: float = HeroRangedFxFactory.get_trail_length(kind)
			trail.scale = Vector3(1.0, 1.0, trail_length)
			trail.position = Vector3(0.0, 0.0, trail_length * 0.5)
			visual.add_child(trail)
			add_child(visual)
			slots.append({
				"visual": visual,
				"trail": trail,
				"trail_material": trail_material,
				"in_use": false,
				"shot_id": 0,
				"kind": kind,
				"from": Vector3.ZERO,
				"to": Vector3.ZERO,
				"elapsed": 0.0,
				"travel_time": 0.0,
				"arc_height": 0.0,
				"launch_velocity": Vector3.ZERO,
				"gravity": 0.0,
				"ballistic": false,
				"prev_position": Vector3.ZERO,
				"hit": false,
				"resolved": false,
			})
		_pools[kind] = slots
	for _index: int in range(IMPACT_POOL_SIZE):
		var mesh: MeshInstance3D = HeroRangedFxFactory.build_impact_mesh()
		var material: StandardMaterial3D = mesh.mesh.material as StandardMaterial3D
		add_child(mesh)
		_impact_slots.append({
			"mesh": mesh,
			"material": material,
			"active": false,
			"elapsed": 0.0,
			"duration": IMPACT_DURATION,
			"hit": true,
		})


# --- Signal handlers --------------------------------------------------------

func _on_shot_fired(shot: Dictionary) -> void:
	_ensure_pools()
	var kind: StringName = _resolve_kind(shot)
	var shot_id: int = int(shot.get("shot_id", 0))
	var from: Vector3 = shot.get("from", Vector3.ZERO) as Vector3
	var to: Vector3 = shot.get("to", from) as Vector3
	var travel_time: float = maxf(float(shot.get("travel_time", 0.0)), 0.0)
	var slot: Dictionary = _acquire_slot(kind)
	slot["in_use"] = true
	slot["shot_id"] = shot_id
	slot["kind"] = kind
	slot["from"] = from
	slot["to"] = to
	slot["elapsed"] = 0.0
	slot["travel_time"] = travel_time
	slot["arc_height"] = SkirmishHeroRangedRules.get_arc_height(kind, from, to)
	var launch_velocity: Vector3 = shot.get("launch_velocity", Vector3.ZERO) as Vector3
	var gravity: float = float(shot.get("gravity", 0.0))
	var ballistic: bool = launch_velocity.length_squared() > 0.000001 and gravity > 0.0
	slot["launch_velocity"] = launch_velocity
	slot["gravity"] = gravity
	slot["ballistic"] = ballistic
	slot["prev_position"] = from
	slot["hit"] = bool(shot.get("hit", int(shot.get("target_entity_id", 0)) > 0))
	slot["resolved"] = false
	_flying_ids[shot_id] = true
	var visual: Node3D = slot["visual"] as Node3D
	var trail_material: StandardMaterial3D = slot["trail_material"] as StandardMaterial3D
	visual.visible = true
	visual.global_position = from
	trail_material.albedo_color.a = TRAIL_ALPHA_START
	if ballistic:
		_face_direction(visual, launch_velocity)
	else:
		_face_toward(visual, from, to)
	_active.append(slot)


func _on_shot_resolved(shot: Dictionary) -> void:
	var shot_id: int = int(shot.get("shot_id", 0))
	var hit: bool = bool(shot.get("hit", false))
	var to: Vector3 = shot.get("to", Vector3.ZERO) as Vector3
	if _flying_ids.has(shot_id):
		_resolved_hits[shot_id] = hit
		return
	_spawn_impact(to, hit)


# --- Flight simulation ------------------------------------------------------

func _advance_projectiles(delta: float) -> void:
	var index: int = _active.size() - 1
	while index >= 0:
		var slot: Dictionary = _active[index]
		var elapsed: float = float(slot["elapsed"]) + delta
		slot["elapsed"] = elapsed
		var travel_time: float = float(slot["travel_time"])
		var to: Vector3 = slot["to"] as Vector3
		if SkirmishHeroRangedRules.has_shot_arrived(elapsed, travel_time):
			var shot_id: int = int(slot["shot_id"])
			var hit: bool = bool(slot["hit"])
			if _resolved_hits.has(shot_id):
				hit = bool(_resolved_hits[shot_id])
				_resolved_hits.erase(shot_id)
			_flying_ids.erase(shot_id)
			_hide_slot(slot)
			_active.remove_at(index)
			_spawn_impact(to, hit)
		else:
			var from: Vector3 = slot["from"] as Vector3
			var visual: Node3D = slot["visual"] as Node3D
			var position: Vector3 = Vector3.ZERO
			if bool(slot["ballistic"]):
				var launch: Vector3 = slot["launch_velocity"] as Vector3
				var gravity: float = float(slot["gravity"])
				position = SkirmishHeroRangedRules.compute_ballistic_position(from, launch, gravity, elapsed)
				visual.global_position = position
				_face_direction(visual, SkirmishHeroRangedRules.compute_ballistic_velocity(launch, gravity, elapsed))
			else:
				var arc: float = float(slot["arc_height"])
				position = SkirmishHeroRangedRules.compute_flight_position(from, to, elapsed, travel_time, arc)
				_place_visual(visual, slot["prev_position"] as Vector3, position)
			slot["prev_position"] = position
			var progress: float = clampf(elapsed / travel_time, 0.0, 1.0) if travel_time > 0.0 else 1.0
			var trail_material: StandardMaterial3D = slot["trail_material"] as StandardMaterial3D
			trail_material.albedo_color.a = lerpf(TRAIL_ALPHA_START, TRAIL_ALPHA_END, progress)
		index -= 1


func _place_visual(visual: Node3D, previous: Vector3, current: Vector3) -> void:
	visual.global_position = current
	var direction: Vector3 = current - previous
	if direction.length_squared() <= 0.000001:
		return
	_face_toward(visual, current, current + direction)


func _face_direction(visual: Node3D, direction: Vector3) -> void:
	if direction.length_squared() <= 0.000001:
		return
	if absf(direction.normalized().y) > 0.995:
		return
	visual.look_at(visual.global_position + direction, Vector3.UP)


## Orients [param visual] so its -Z nose points from [param origin] toward
## [param target]; near-vertical directions are skipped (look_at degeneracy).
func _face_toward(visual: Node3D, origin: Vector3, target: Vector3) -> void:
	var direction: Vector3 = target - origin
	if direction.length_squared() <= 0.000001:
		return
	if absf(direction.normalized().y) > 0.995:
		return
	visual.look_at(target, Vector3.UP)


func _advance_impacts(delta: float) -> void:
	for impact: Dictionary in _impact_slots:
		if not bool(impact["active"]):
			continue
		var elapsed: float = float(impact["elapsed"]) + delta
		var duration: float = float(impact["duration"])
		if elapsed >= duration:
			_hide_impact(impact)
			continue
		impact["elapsed"] = elapsed
		var progress: float = clampf(elapsed / duration, 0.0, 1.0)
		var mesh: MeshInstance3D = impact["mesh"] as MeshInstance3D
		var material: StandardMaterial3D = impact["material"] as StandardMaterial3D
		var push: float = lerpf(IMPACT_SCALE_START, IMPACT_SCALE_END, progress)
		mesh.scale = Vector3(push, push, push)
		material.albedo_color.a = (1.0 - progress) * 0.8


# --- Slot / impact helpers --------------------------------------------------

func _resolve_kind(shot: Dictionary) -> StringName:
	var raw_kind: StringName = shot.get("projectile_kind", shot.get("kind", &"arrow")) as StringName
	if _pools.has(raw_kind):
		return raw_kind
	return SkirmishHeroRangedRules.DEFAULT_PROJECTILE_KIND


func _acquire_slot(kind: StringName) -> Dictionary:
	var slots: Array = _pools.get(kind, []) as Array
	if slots.is_empty():
		_ensure_pools()
		slots = _pools.get(kind, []) as Array
	for slot: Dictionary in slots:
		if not bool(slot["in_use"]):
			return slot
	# Pool exhausted: steal the oldest active slot of this kind.
	var oldest: Dictionary = slots[0] as Dictionary
	_active.erase(oldest)
	_flying_ids.erase(int(oldest["shot_id"]))
	_resolved_hits.erase(int(oldest["shot_id"]))
	_hide_slot(oldest)
	return oldest


func _hide_slot(slot: Dictionary) -> void:
	slot["in_use"] = false
	slot["resolved"] = true
	var visual: Node3D = slot["visual"] as Node3D
	if visual != null and is_instance_valid(visual):
		visual.visible = false


func _spawn_impact(position: Vector3, hit: bool) -> void:
	var chosen: Dictionary = {}
	for impact: Dictionary in _impact_slots:
		if not bool(impact["active"]):
			chosen = impact
			break
	if chosen.is_empty():
		chosen = _impact_slots[0]
	chosen["active"] = true
	chosen["elapsed"] = 0.0
	chosen["hit"] = hit
	_last_impact_position = position
	_last_impact_hit = hit
	var mesh: MeshInstance3D = chosen["mesh"] as MeshInstance3D
	var material: StandardMaterial3D = chosen["material"] as StandardMaterial3D
	var color: Color = (
		HeroRangedFxFactory.IMPACT_COLOR_HIT if hit else HeroRangedFxFactory.IMPACT_COLOR_MISS
	)
	material.albedo_color = color
	material.emission = Color(color.r, color.g, color.b)
	material.emission_energy_multiplier = 0.9 if hit else 0.25
	mesh.global_position = position
	mesh.scale = Vector3.ONE * IMPACT_SCALE_START
	mesh.visible = true


func _hide_impact(impact: Dictionary) -> void:
	impact["active"] = false
	var mesh: MeshInstance3D = impact["mesh"] as MeshInstance3D
	if mesh != null and is_instance_valid(mesh):
		mesh.visible = false
