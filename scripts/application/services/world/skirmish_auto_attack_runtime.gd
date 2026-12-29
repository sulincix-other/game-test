class_name SkirmishAutoAttackRuntime
extends RefCounted
## Idle auto-attack acquisition and leash/visibility validation for [SkirmishWorld].

class Record:
	extends RefCounted
	var source: SkirmishUnitEntity = null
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
## Reused spatial hash of living units per owner for idle acquisition. A 4 m
## cell keeps candidate scans local while owner bounding-cell pruning skips
## distant armies in O(1).
const SPATIAL_CELL_SIZE: float = 4.0
## Idle auto-attack acquisition runs on alternating simulation ticks (running
## target validation still runs every tick); bounds the acquisition delay to
## one tick while halving idle scan/spatial-query cost in large battles.
const IDLE_ACQUIRE_INTERVAL_TICKS: int = 2
const SPATIAL_CELL_MASK: int = 0xffff
const SPATIAL_OWNER_SHIFT: int = 32
var _spatial_buckets: Dictionary = {}
var _spatial_touched_keys: Array[int] = []
var _owner_cell_rects: Dictionary = {}
var _grid_units: Array[SkirmishUnitEntity] = []
var _grid_positions: PackedVector3Array = PackedVector3Array()
var _grid_ids: PackedInt32Array = PackedInt32Array()
var _grid_cache: Dictionary = {}


func configure(world: SkirmishWorld) -> void:
	_world = world


## Clears all tracked auto-attacks and per-tick caches at match start.
func reset() -> void:
	_state.clear()
	_visibility_caches.clear()
	_visibility_tick = 0
	_idle_buffer.clear()
	_living_units_buffer.clear()
	_spatial_buckets.clear()
	_spatial_touched_keys.clear()
	_owner_cell_rects.clear()
	_grid_units.clear()
	_grid_positions.clear()
	_grid_ids.clear()
	_grid_cache.clear()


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
	var acquire_idle: bool = (_visibility_tick % IDLE_ACQUIRE_INTERVAL_TICKS) == 0
	if not acquire_idle:
		_validate_running_only(
			fog_enabled, has_conversion, conversion_service
		)
		return
	var idle_units: Array[SkirmishUnitEntity] = _idle_buffer
	idle_units.clear()
	_grid_units.clear()
	_grid_positions.clear()
	_grid_ids.clear()
	_grid_cache.clear()
	var last_owner_id: int = -1
	var last_owner_cache: Dictionary = {}
	# Validate running auto-attacks every tick; collect idle candidates and
	# snapshot living target entries only on acquisition ticks.
	for unit: SkirmishUnitEntity in units:
		if not is_instance_valid(unit):
			continue
		if not unit.is_alive():
			clear_auto_attack(unit.entity_id)
			continue
		var snap_owner: int = unit.owner_player_id
		var snap_id: int = unit.entity_id
		var snap_pos: Vector3 = unit.global_position
		if acquire_idle and snap_owner > 0 and snap_id > 0 and snap_pos.is_finite():
			_grid_units.append(unit)
			_grid_positions.append(snap_pos)
			_grid_ids.append(snap_id)
		var record: Record = _state.get(snap_id, null) as Record
		if record != null:
			if has_conversion and conversion_service.is_channeling(snap_id):
				continue
			var target_id: int = record.target_id
			var target: SkirmishUnitEntity = record.target
			var owner_id: int = snap_owner
			var still_valid: bool = (
				target != null and is_instance_valid(target)
				and _world._entities.get(target_id) == target
				and target.is_alive()
				and target.owner_player_id > 0 and target.owner_player_id != owner_id
				and _world.is_hostile(owner_id, target.owner_player_id)
				and unit._task == SkirmishUnitEntity.TASK_ATTACK
				and unit._task_target_id == target_id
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
					var target_pos: Vector3 = target.global_position
					var visible: bool = _is_position_visible_fast(
						owner_id, target_pos.x, target_pos.z
					)
					last_owner_cache[target_id] = (_visibility_tick << 1) | (1 if visible else 0)
					still_valid = visible
			if still_valid:
				continue
			clear_auto_attack(snap_id)
			if AutoAttackRules.should_return_to_anchor(record.anchor, unit.global_position):
				_world.request_move(owner_id, [snap_id] as Array[int], record.anchor)
			else:
				unit.order_stop()
		if not acquire_idle or unit._task != SkirmishUnitEntity.TASK_IDLE:
			continue
		var channeling: bool = has_conversion and conversion_service.is_channeling(snap_id)
		if unit.is_worker() or channeling:
			continue
		var attack_damage: float = unit.get_attack_damage()
		if not is_finite(attack_damage) or attack_damage <= 0.0:
			continue
		var vision: float = unit.get_vision_range()
		if vision <= 0.0:
			continue
		idle_units.append(unit)
	if idle_units.is_empty():
		return
	_build_spatial_grid()
	var hostile_cache: Dictionary = {}
	for unit: SkirmishUnitEntity in idle_units:
		var vision: float = unit.get_vision_range()
		if not is_finite(vision) or vision <= 0.0:
			continue
		var owner_id: int = unit.owner_player_id
		var hostile_ids: Array[int] = _hostile_ids_for(owner_id, hostile_cache)
		if hostile_ids.is_empty():
			continue
		var unit_pos: Vector3 = unit.global_position
		var max_distance: float = vision + AutoAttackRules.DISTANCE_EPSILON
		var max_distance_sq: float = max_distance * max_distance + 0.000001
		var min_cx: int = floori((unit_pos.x - max_distance) / SPATIAL_CELL_SIZE)
		var max_cx: int = floori((unit_pos.x + max_distance) / SPATIAL_CELL_SIZE)
		var min_cz: int = floori((unit_pos.z - max_distance) / SPATIAL_CELL_SIZE)
		var max_cz: int = floori((unit_pos.z + max_distance) / SPATIAL_CELL_SIZE)
		var owner_cache: Dictionary = _owner_visibility_cache(owner_id) if fog_enabled else {}
		var best_index: int = -1
		var best_id: int = 0
		var best_distance: float = INF
		var best_replace_sq: float = 0.0
		var best_tie_sq: float = max_distance_sq
		for hostile_owner: int in hostile_ids:
			var bounds_variant: Variant = _owner_cell_rects.get(hostile_owner)
			if not (bounds_variant is Rect2i):
				continue
			var owner_rect: Rect2i = bounds_variant as Rect2i
			var rect_max_cx: int = owner_rect.end.x - 1
			var rect_max_cz: int = owner_rect.end.y - 1
			if (
				max_cx < owner_rect.position.x or min_cx > rect_max_cx
				or max_cz < owner_rect.position.y or min_cz > rect_max_cz
			):
				continue
			var start_cx: int = maxi(min_cx, owner_rect.position.x)
			var end_cx: int = mini(max_cx, rect_max_cx)
			var start_cz: int = maxi(min_cz, owner_rect.position.y)
			var end_cz: int = mini(max_cz, rect_max_cz)
			var owner_key_prefix: int = hostile_owner << SPATIAL_OWNER_SHIFT
			for cz: int in range(start_cz, end_cz + 1):
				var z_bits: int = cz & SPATIAL_CELL_MASK
				for cx: int in range(start_cx, end_cx + 1):
					var key: int = owner_key_prefix | ((cx & SPATIAL_CELL_MASK) << 16) | z_bits
					var bucket_variant: Variant = _spatial_buckets.get(key)
					if not (bucket_variant is Array):
						continue
					for candidate_index: int in (bucket_variant as Array[int]):
						var other_pos: Vector3 = _grid_positions[candidate_index]
						var dx: float = unit_pos.x - other_pos.x
						var dz: float = unit_pos.z - other_pos.z
						var distance_sq: float = dx * dx + dz * dz
						if distance_sq > max_distance_sq:
							continue
						var other_id: int = _grid_ids[candidate_index]
						if best_index >= 0 and distance_sq > best_tie_sq:
							continue
						var distance: float = sqrt(distance_sq)
						if distance > max_distance:
							continue
						if best_index >= 0:
							if distance_sq < best_replace_sq:
								pass
							elif (
								absf(distance - best_distance) <= AutoAttackRules.DISTANCE_EPSILON
								and other_id < best_id
							):
								pass
							else:
								continue
						if fog_enabled:
							if not _visibility_cached(
								owner_id, other_id, other_pos.x, other_pos.z, owner_cache
							):
								continue
						best_index = candidate_index
						best_id = other_id
						best_distance = distance
						var replace_bound: float = best_distance - AutoAttackRules.DISTANCE_EPSILON
						best_replace_sq = replace_bound * replace_bound if replace_bound > 0.0 else 0.0
						var tie_bound: float = best_distance + AutoAttackRules.DISTANCE_EPSILON
						best_tie_sq = tie_bound * tie_bound
		if best_index < 0:
			continue
		var acquired_unit: SkirmishUnitEntity = _grid_units[best_index]
		var acquired_id: int = _grid_ids[best_index]
		var record := Record.new()
		record.source = unit
		record.target_id = acquired_id
		record.target = acquired_unit
		record.anchor = unit_pos
		record.vision_range = vision
		_state[unit.entity_id] = record
		unit.order_attack(acquired_id)

## Non-acquisition tick: validate only running auto-attack records.
func _validate_running_only(
	fog_enabled: bool, has_conversion: bool, conversion_service: ConversionService
) -> void:
	var last_owner_id: int = -1
	var last_owner_cache: Dictionary = {}
	for raw_id: Variant in _state:
		var unit_id: int = int(raw_id)
		var record: Record = _state[raw_id] as Record
		var unit: SkirmishUnitEntity = record.source
		if unit == null or not is_instance_valid(unit) or not unit.is_alive():
			clear_auto_attack(unit_id)
			continue
		if has_conversion and conversion_service.is_channeling(unit_id):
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
			and unit._task == SkirmishUnitEntity.TASK_ATTACK
			and unit._task_target_id == target_id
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
				var target_pos: Vector3 = target.global_position
				var visible: bool = _is_position_visible_fast(owner_id, target_pos.x, target_pos.z)
				last_owner_cache[target_id] = (_visibility_tick << 1) | (1 if visible else 0)
				still_valid = visible
		if still_valid:
			continue
		clear_auto_attack(unit_id)
		if AutoAttackRules.should_return_to_anchor(record.anchor, unit.global_position):
			_world.request_move(owner_id, [unit_id] as Array[int], record.anchor)
		else:
			unit.order_stop()


## Rebuilds the reused per-owner spatial cell buckets from the compact living
## unit snapshot collected during the validation pass.
func _build_spatial_grid() -> void:
	for key: int in _spatial_touched_keys:
		(_spatial_buckets[key] as Array[int]).clear()
	_spatial_touched_keys.clear()
	_owner_cell_rects.clear()
	var cell_size: float = SPATIAL_CELL_SIZE
	var count: int = _grid_ids.size()
	for index: int in range(count):
		var position: Vector3 = _grid_positions[index]
		var owner_id: int = _grid_units[index].owner_player_id
		var cell_x: int = floori(position.x / cell_size)
		var cell_z: int = floori(position.z / cell_size)
		var key: int = (
			(owner_id << SPATIAL_OWNER_SHIFT)
			| ((cell_x & SPATIAL_CELL_MASK) << 16)
			| (cell_z & SPATIAL_CELL_MASK)
		)
		var bucket_variant: Variant = _spatial_buckets.get(key)
		var bucket: Array[int]
		if bucket_variant is Array:
			bucket = bucket_variant as Array[int]
			if bucket.is_empty():
				_spatial_touched_keys.append(key)
		else:
			bucket = [] as Array[int]
			_spatial_buckets[key] = bucket
			_spatial_touched_keys.append(key)
		bucket.append(index)
		var rect_variant: Variant = _owner_cell_rects.get(owner_id)
		if rect_variant is Rect2i:
			var rect: Rect2i = rect_variant as Rect2i
			var min_x: int = mini(rect.position.x, cell_x)
			var min_z: int = mini(rect.position.y, cell_z)
			var max_x: int = maxi(rect.end.x - 1, cell_x)
			var max_z: int = maxi(rect.end.y - 1, cell_z)
			_owner_cell_rects[owner_id] = Rect2i(min_x, min_z, max_x - min_x + 1, max_z - min_z + 1)
		else:
			_owner_cell_rects[owner_id] = Rect2i(cell_x, cell_z, 1, 1)


func _hostile_ids_for(owner_id: int, cache: Dictionary) -> Array[int]:
	var cached: Variant = cache.get(owner_id)
	if cached is Array:
		return cached as Array[int]
	var hostile_ids: Array[int] = _world.get_hostile_player_ids(owner_id)
	cache[owner_id] = hostile_ids
	return hostile_ids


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
	owner_id: int, target_id: int, x: float, z: float, owner_cache: Dictionary
) -> bool:
	var cached: Variant = owner_cache.get(target_id)
	if cached != null and (int(cached) >> 1) == _visibility_tick:
		return (int(cached) & 1) != 0
	var visible: bool = _is_position_visible_fast(owner_id, x, z)
	owner_cache[target_id] = (_visibility_tick << 1) | (1 if visible else 0)
	return visible


## Direct FogGrid visible-cell query (same semantics as
## [method SkirmishWorld.is_position_visible_to]) avoiding the service/world
## facade chain and Vector2i allocations in hot acquisition/validation loops.
func _is_position_visible_fast(owner_id: int, x: float, z: float) -> bool:
	var runtime: SkirmishVisibilityRuntime = _world._visibility
	var service: VisibilityService = runtime._service
	if not service.is_enabled():
		return true
	var grid: FogGrid = null
	if _grid_cache.has(owner_id):
		grid = _grid_cache.get(owner_id) as FogGrid
	else:
		grid = service._grids.get(owner_id) as FogGrid
		_grid_cache[owner_id] = grid
	if grid == null:
		return true
	if not is_finite(x) or not is_finite(z):
		return false
	var cols: int = grid._cols
	var rows: int = grid._rows
	if cols <= 0 or rows <= 0:
		return false
	var bounds: Rect2 = grid._bounds
	var cell: float = grid._cell_size
	var cx: int = int(floor((x - bounds.position.x) / cell))
	var cz: int = int(floor((z - bounds.position.y) / cell))
	if cx < 0 or cz < 0 or cx >= cols or cz >= rows:
		return false
	return grid._states[cx + cz * cols] == FogGrid.STATE_VISIBLE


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
