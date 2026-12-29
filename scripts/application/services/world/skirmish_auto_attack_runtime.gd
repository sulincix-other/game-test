class_name SkirmishAutoAttackRuntime
extends RefCounted
## Idle auto-attack acquisition and leash/visibility validation for [SkirmishWorld].

class Record:
	extends RefCounted
	var target_id: int = 0
	var anchor: Vector3 = Vector3.ZERO
	var vision_range: float = 0.0

var _world: SkirmishWorld = null
## unit entity_id -> Record
var _state: Dictionary = {}
## owner player_id -> {target entity_id -> visible bool}
var _visibility_caches: Dictionary = {}
var _idle_buffer: Array[SkirmishUnitEntity] = []


func configure(world: SkirmishWorld) -> void:
	_world = world


## Clears all tracked auto-attacks and per-tick caches at match start.
func reset() -> void:
	_state.clear()
	_visibility_caches.clear()
	_idle_buffer.clear()


func get_target_id(unit_entity_id: int) -> int:
	var record: Record = _state.get(unit_entity_id, null) as Record
	return record.target_id if record != null else 0


func is_auto_attacking(unit_entity_id: int) -> bool:
	return _state.has(unit_entity_id)


func clear_auto_attack(unit_entity_id: int) -> void:
	_state.erase(unit_entity_id)


## Validates running auto-attacks (drop + return when the target died, became
## hidden or left the leash), then lets idle combat units acquire the nearest
## visible hostile unit inside their own vision range.
func tick(units: Array[SkirmishUnitEntity]) -> void:
	var fog_enabled: bool = _world.is_fog_enabled()
	var conversion_service: ConversionService = _world._conversion_service
	var has_conversion: bool = conversion_service != null
	for raw_cache: Variant in _visibility_caches.values():
		(raw_cache as Dictionary).clear()
	# Validate running auto-attacks (drop + return when target died, hid or
	# left the leash) using typed state records instead of per-tick dictionaries.
	for unit: SkirmishUnitEntity in units:
		if not is_instance_valid(unit):
			continue
		if not unit.is_alive():
			clear_auto_attack(unit.entity_id)
			continue
		var record: Record = _state.get(unit.entity_id, null) as Record
		if record == null:
			continue
		if has_conversion and conversion_service.is_channeling(unit.entity_id):
			continue
		var target_id: int = record.target_id
		var target: SkirmishUnitEntity = _world.get_unit_by_id(target_id)
		var still_valid: bool = (
			target != null and target.is_alive()
			and _world._is_enemy_attack_target(target, unit.owner_player_id)
			and unit.get_task() == SkirmishUnitEntity.TASK_ATTACK
			and unit.get_task_target_id() == target_id
			and AutoAttackRules.is_within_leash(record.anchor, target.global_position, record.vision_range)
		)
		if still_valid and fog_enabled:
			var owner_id: int = unit.owner_player_id
			var owner_cache: Dictionary = _owner_visibility_cache(owner_id)
			still_valid = _visibility_cached(owner_id, target, owner_cache)
		if still_valid:
			continue
		clear_auto_attack(unit.entity_id)
		if AutoAttackRules.should_return_to_anchor(record.anchor, unit.global_position):
			_world.request_move(unit.owner_player_id, [unit.entity_id] as Array[int], record.anchor)
		else:
			unit.order_stop()
	# Collect eligible idle units once; most combat ticks have none and skip
	# the owner-level candidate build entirely.
	var idle_units: Array[SkirmishUnitEntity] = _idle_buffer
	idle_units.clear()
	var acquisition_positions: Dictionary = {}
	var acquisition_max_vision: Dictionary = {}
	for unit: SkirmishUnitEntity in units:
		if not is_instance_valid(unit) or not unit.is_alive():
			continue
		if _state.has(unit.entity_id):
			continue
		if unit.get_task() != SkirmishUnitEntity.TASK_IDLE:
			continue
		var channeling: bool = has_conversion and conversion_service.is_channeling(unit.entity_id)
		if not AutoAttackRules.can_auto_attack(unit, unit.is_worker(), channeling):
			continue
		var vision: float = unit.get_vision_range()
		if vision <= 0.0:
			continue
		idle_units.append(unit)
		var owner_id: int = unit.owner_player_id
		var positions: Array[Vector2]
		if acquisition_positions.has(owner_id):
			positions = acquisition_positions[owner_id] as Array[Vector2]
		else:
			positions = [] as Array[Vector2]
			acquisition_positions[owner_id] = positions
		positions.append(Vector2(unit.global_position.x, unit.global_position.z))
		acquisition_max_vision[owner_id] = maxf(
			float(acquisition_max_vision.get(owner_id, 0.0)), vision
		)
	if idle_units.is_empty():
		return
	var hostile_cache: Dictionary = {}
	# Per-owner candidate entities avoid allocating one Dictionary per target
	# per owner per tick; selection mirrors AutoAttackRules.select_target.
	var candidates_by_owner: Dictionary = {}
	for unit: SkirmishUnitEntity in idle_units:
		var vision: float = unit.get_vision_range()
		var owner_id: int = unit.owner_player_id
		var candidates: Array[SkirmishUnitEntity]
		if candidates_by_owner.has(owner_id):
			candidates = candidates_by_owner[owner_id] as Array[SkirmishUnitEntity]
		else:
			candidates = [] as Array[SkirmishUnitEntity]
			var owner_cache: Dictionary = _owner_visibility_cache(owner_id)
			var reach: float = float(acquisition_max_vision.get(owner_id, vision)) + 0.0001
			var reach_sq: float = reach * reach
			var owner_positions: Array[Vector2] = [] as Array[Vector2]
			var raw_owner_positions: Variant = acquisition_positions.get(owner_id)
			if raw_owner_positions is Array:
				owner_positions = raw_owner_positions as Array[Vector2]
			for other: SkirmishUnitEntity in units:
				if not is_instance_valid(other) or not other.is_alive():
					continue
				var other_owner: int = other.owner_player_id
				if other_owner == 0 or other_owner == owner_id:
					continue
				if not _is_hostile(owner_id, other_owner, hostile_cache):
					continue
				var other_pos: Vector3 = other.global_position
				var near: bool = false
				for position: Vector2 in owner_positions:
					var dx: float = other_pos.x - position.x
					var dz: float = other_pos.z - position.y
					if dx * dx + dz * dz <= reach_sq:
						near = true
						break
				if not near:
					continue
				if fog_enabled and not _visibility_cached(owner_id, other, owner_cache):
					continue
				candidates.append(other)
			candidates_by_owner[owner_id] = candidates
		var acquired_id: int = _select_target(candidates, unit.global_position, vision)
		if acquired_id <= 0:
			continue
		var record := Record.new()
		record.target_id = acquired_id
		record.anchor = unit.global_position
		record.vision_range = vision
		_state[unit.entity_id] = record
		unit.order_attack(acquired_id)


func _owner_visibility_cache(owner_id: int) -> Dictionary:
	var cache: Dictionary = _visibility_caches.get(owner_id, {}) as Dictionary
	if not _visibility_caches.has(owner_id):
		_visibility_caches[owner_id] = cache
	return cache


## Allocation-free equivalent of AutoAttackRules.select_target over the
## prefiltered, visible hostile unit list (same distance epsilon/tie rules).
func _select_target(
	candidate_units: Array[SkirmishUnitEntity], from: Vector3, vision_range: float
) -> int:
	if not from.is_finite() or not is_finite(vision_range) or vision_range <= 0.0:
		return 0
	var best_id: int = 0
	var best_distance: float = INF
	var max_distance: float = vision_range + AutoAttackRules.DISTANCE_EPSILON
	var max_distance_sq: float = max_distance * max_distance + 0.000001
	for other: SkirmishUnitEntity in candidate_units:
		if not is_instance_valid(other) or not other.is_alive():
			continue
		var entity_id: int = other.entity_id
		if entity_id <= 0:
			continue
		var other_position: Vector3 = other.global_position
		if not other_position.is_finite():
			continue
		var dx: float = from.x - other_position.x
		var dz: float = from.z - other_position.z
		var distance_sq: float = dx * dx + dz * dz
		if distance_sq > max_distance_sq:
			continue
		var distance: float = sqrt(distance_sq)
		if distance > max_distance:
			continue
		if best_id == 0 or distance < best_distance - AutoAttackRules.DISTANCE_EPSILON:
			best_id = entity_id
			best_distance = distance
		elif (
			absf(distance - best_distance) <= AutoAttackRules.DISTANCE_EPSILON
			and entity_id < best_id
		):
			best_id = entity_id
	return best_id


## Cached per-(owner, target) visibility check for one auto-attack tick.
## Targets here are always hostile units, so position visibility is exactly
## equivalent to is_entity_visible_to (own/allied shortcuts never apply).
func _visibility_cached(
	owner_id: int, target: SkirmishUnitEntity, owner_cache: Dictionary
) -> bool:
	var target_id: int = target.entity_id
	if owner_cache.has(target_id):
		return bool(owner_cache[target_id])
	var visible: bool = _world.is_position_visible_to(owner_id, target.global_position)
	owner_cache[target_id] = visible
	return visible


## Per-tick hostile-owner lookup cache for auto-attack candidate filtering.
func _is_hostile(owner_id: int, other_owner: int, hostile_cache: Dictionary) -> bool:
	if hostile_cache.has(owner_id):
		return (hostile_cache[owner_id] as Dictionary).has(other_owner)
	var hostile_set: Dictionary = {}
	for hostile_id: int in _world.get_hostile_player_ids(owner_id):
		hostile_set[hostile_id] = true
	hostile_cache[owner_id] = hostile_set
	return hostile_set.has(other_owner)
