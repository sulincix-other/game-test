class_name SkirmishAutoAttackRuntime
extends RefCounted
## Idle auto-attack acquisition and leash/visibility validation for [SkirmishWorld].

class Record:
	extends RefCounted
	var target_id: int = 0
	var target: SkirmishUnitEntity = null
	var anchor: Vector3 = Vector3.ZERO
	var vision_range: float = 0.0

class CandidateBucket:
	extends RefCounted
	var units_list: Array[SkirmishUnitEntity] = []
	var ids: PackedInt32Array = PackedInt32Array()
	var positions: PackedVector3Array = PackedVector3Array()

var _world: SkirmishWorld = null
## unit entity_id -> Record
var _state: Dictionary = {}
## owner player_id -> {target entity_id -> visible bool}
var _visibility_caches: Dictionary = {}
var _visibility_tick: int = 0
var _idle_buffer: Array[SkirmishUnitEntity] = []
var _living_units_buffer: Array[SkirmishUnitEntity] = []


func configure(world: SkirmishWorld) -> void:
	_world = world


## Clears all tracked auto-attacks and per-tick caches at match start.
func reset() -> void:
	_state.clear()
	_visibility_caches.clear()
	_visibility_tick = 0
	_idle_buffer.clear()
	_living_units_buffer.clear()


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
	var has_conversion: bool = (
		conversion_service != null and not conversion_service._channels.is_empty()
	)
	_visibility_tick += 1
	var idle_units: Array[SkirmishUnitEntity] = _idle_buffer
	idle_units.clear()
	## owner_id -> Vector4(min_x, max_x, min_z, max_z) idle unit position bounds.
	var acquisition_bounds: Dictionary = {}
	var acquisition_max_vision: Dictionary = {}
	var last_owner_id: int = -1
	var last_owner_cache: Dictionary = {}
	# Validate running auto-attacks and collect idle candidates in one pass, in
	# the same entity order as the previous two-pass form.
	for unit: SkirmishUnitEntity in units:
		if not is_instance_valid(unit):
			continue
		if not unit.is_alive():
			clear_auto_attack(unit.entity_id)
			continue
		var record: Record = _state.get(unit.entity_id, null) as Record
		if record != null:
			if has_conversion and conversion_service.is_channeling(unit.entity_id):
				continue
			var target_id: int = record.target_id
			var target: SkirmishUnitEntity = record.target
			var owner_id: int = unit.owner_player_id
			var still_valid: bool = (
				target != null and is_instance_valid(target)
				and _world._entities.get(target_id) == target
				and target.is_alive()
				and target.owner_player_id > 0 and target.owner_player_id != owner_id
				and _world.is_hostile(owner_id, target.owner_player_id)
				and unit.get_task() == SkirmishUnitEntity.TASK_ATTACK
				and unit.get_task_target_id() == target_id
				and _within_leash(record.anchor, target.global_position, record.vision_range)
			)
			if still_valid and fog_enabled:
				if owner_id != last_owner_id:
					last_owner_id = owner_id
					last_owner_cache = _owner_visibility_cache(owner_id)
				var cached_visible: Variant = last_owner_cache.get(target_id)
				if cached_visible != null and (int(cached_visible) >> 1) == _visibility_tick:
					still_valid = (int(cached_visible) & 1) != 0
				else:
					var visible: bool = _world.is_position_visible_to(owner_id, target.global_position)
					last_owner_cache[target_id] = (_visibility_tick << 1) | (1 if visible else 0)
					still_valid = visible
			if still_valid:
				continue
			clear_auto_attack(unit.entity_id)
			if AutoAttackRules.should_return_to_anchor(record.anchor, unit.global_position):
				_world.request_move(unit.owner_player_id, [unit.entity_id] as Array[int], record.anchor)
			else:
				unit.order_stop()
		if unit.get_task() != SkirmishUnitEntity.TASK_IDLE:
			continue
		var channeling: bool = has_conversion and conversion_service.is_channeling(unit.entity_id)
		if unit.is_worker() or channeling:
			continue
		var attack_damage: float = unit.get_attack_damage()
		if not is_finite(attack_damage) or attack_damage <= 0.0:
			continue
		var vision: float = unit.get_vision_range()
		if vision <= 0.0:
			continue
		idle_units.append(unit)
		var owner_id: int = unit.owner_player_id
		var unit_pos: Vector3 = unit.global_position
		var raw_bounds: Variant = acquisition_bounds.get(owner_id)
		if raw_bounds is Vector4:
			var bounds: Vector4 = raw_bounds as Vector4
			if unit_pos.x < bounds.x:
				bounds.x = unit_pos.x
			if unit_pos.x > bounds.y:
				bounds.y = unit_pos.x
			if unit_pos.z < bounds.z:
				bounds.z = unit_pos.z
			if unit_pos.z > bounds.w:
				bounds.w = unit_pos.z
			acquisition_bounds[owner_id] = bounds
		else:
			acquisition_bounds[owner_id] = Vector4(unit_pos.x, unit_pos.x, unit_pos.z, unit_pos.z)
		acquisition_max_vision[owner_id] = maxf(
			float(acquisition_max_vision.get(owner_id, 0.0)), vision
		)
	if idle_units.is_empty():
		return
	var hostile_cache: Dictionary = {}
	# Per-owner candidate entities avoid allocating one Dictionary per target
	# per owner per tick; selection mirrors AutoAttackRules.select_target.
	# Candidate prefilter uses the idle-position bounding box expanded by the
	# owner's max vision (a superset of every idle unit's vision disc); extra
	# candidates are rejected by _select_target's per-unit vision check.
	var candidates_by_owner: Dictionary = {}
	for unit: SkirmishUnitEntity in idle_units:
		var vision: float = unit.get_vision_range()
		var owner_id: int = unit.owner_player_id
		var bucket: CandidateBucket
		if candidates_by_owner.has(owner_id):
			bucket = candidates_by_owner[owner_id] as CandidateBucket
		else:
			bucket = CandidateBucket.new()
			var owner_cache: Dictionary = _owner_visibility_cache(owner_id)
			var reach: float = float(acquisition_max_vision.get(owner_id, vision)) + 0.0001
			var idle_bounds: Vector4 = acquisition_bounds[owner_id] as Vector4
			var min_x: float = idle_bounds.x - reach
			var max_x: float = idle_bounds.y + reach
			var min_z: float = idle_bounds.z - reach
			var max_z: float = idle_bounds.w + reach
			for other: SkirmishUnitEntity in units:
				if not is_instance_valid(other) or not other.is_alive():
					continue
				var other_owner: int = other.owner_player_id
				if other_owner == 0 or other_owner == owner_id:
					continue
				var other_id: int = other.entity_id
				if other_id <= 0:
					continue
				var other_pos: Vector3 = other.global_position
				if not other_pos.is_finite():
					continue
				if other_pos.x < min_x or other_pos.x > max_x or other_pos.z < min_z or other_pos.z > max_z:
					continue
				if not _is_hostile(owner_id, other_owner, hostile_cache):
					continue
				if fog_enabled and not _visibility_cached(owner_id, other, owner_cache):
					continue
				bucket.units_list.append(other)
				bucket.ids.append(other_id)
				bucket.positions.append(other_pos)
			candidates_by_owner[owner_id] = bucket
		var acquired_index: int = _select_target_bucket(bucket, unit.global_position, vision)
		if acquired_index < 0:
			continue
		var acquired_unit: SkirmishUnitEntity = bucket.units_list[acquired_index]
		var acquired_id: int = bucket.ids[acquired_index]
		var record := Record.new()
		record.target_id = acquired_id
		record.target = acquired_unit
		record.anchor = unit.global_position
		record.vision_range = vision
		_state[unit.entity_id] = record
		unit.order_attack(acquired_id)


func _owner_visibility_cache(owner_id: int) -> Dictionary:
	var cache: Dictionary = _visibility_caches.get(owner_id, {}) as Dictionary
	if not _visibility_caches.has(owner_id):
		_visibility_caches[owner_id] = cache
	return cache


## Equivalent to _select_target over the precomputed candidate bucket arrays
## (same distance epsilon/tie rules), avoiding per-candidate node/method calls.
func _select_target_bucket(
	bucket: CandidateBucket, from: Vector3, vision_range: float
) -> int:
	if not from.is_finite() or not is_finite(vision_range) or vision_range <= 0.0:
		return -1
	var best_index: int = -1
	var best_id: int = 0
	var best_distance: float = INF
	var max_distance: float = vision_range + AutoAttackRules.DISTANCE_EPSILON
	var max_distance_sq: float = max_distance * max_distance + 0.000001
	var positions: PackedVector3Array = bucket.positions
	var ids: PackedInt32Array = bucket.ids
	var count: int = ids.size()
	var index: int = 0
	while index < count:
		var other_position: Vector3 = positions[index]
		var dx: float = from.x - other_position.x
		var dz: float = from.z - other_position.z
		var distance_sq: float = dx * dx + dz * dz
		if distance_sq <= max_distance_sq:
			var distance: float = sqrt(distance_sq)
			if distance <= max_distance:
				var entity_id: int = ids[index]
				if best_index < 0 or distance < best_distance - AutoAttackRules.DISTANCE_EPSILON:
					best_index = index
					best_id = entity_id
					best_distance = distance
				elif (
					absf(distance - best_distance) <= AutoAttackRules.DISTANCE_EPSILON
					and entity_id < best_id
				):
					best_index = index
					best_id = entity_id
		index += 1
	return best_index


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


## Cached per-(owner, target) visibility check for idle auto-attack acquisition.
## Targets here are always hostile units, so position visibility is exactly
## equivalent to is_entity_visible_to (own/allied shortcuts never apply).
func _visibility_cached(
	owner_id: int, target: SkirmishUnitEntity, owner_cache: Dictionary
) -> bool:
	var target_id: int = target.entity_id
	var cached: Variant = owner_cache.get(target_id)
	if cached != null and (int(cached) >> 1) == _visibility_tick:
		return (int(cached) & 1) != 0
	var visible: bool = _world.is_position_visible_to(owner_id, target.global_position)
	owner_cache[target_id] = (_visibility_tick << 1) | (1 if visible else 0)
	return visible


## Allocation-free equivalent of AutoAttackRules.is_within_leash (same finite
## checks, radius multiplier and distance epsilon).
func _within_leash(anchor: Vector3, target_pos: Vector3, vision_range: float) -> bool:
	if not is_finite(vision_range) or vision_range <= 0.0:
		return false
	if not anchor.is_finite() or not target_pos.is_finite():
		return false
	var radius: float = vision_range * AutoAttackRules.LEASH_MULTIPLIER
	if radius <= 0.0:
		return false
	var dx: float = anchor.x - target_pos.x
	var dz: float = anchor.z - target_pos.z
	return sqrt(dx * dx + dz * dz) <= radius + AutoAttackRules.DISTANCE_EPSILON


## Per-tick hostile-owner lookup cache for auto-attack candidate filtering.
func _is_hostile(owner_id: int, other_owner: int, hostile_cache: Dictionary) -> bool:
	if hostile_cache.has(owner_id):
		return (hostile_cache[owner_id] as Dictionary).has(other_owner)
	var hostile_set: Dictionary = {}
	for hostile_id: int in _world.get_hostile_player_ids(owner_id):
		hostile_set[hostile_id] = true
	hostile_cache[owner_id] = hostile_set
	return hostile_set.has(other_owner)
