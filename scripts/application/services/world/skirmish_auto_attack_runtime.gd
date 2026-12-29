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
## Flat per-owner cell grid (dense PackedInt32Array buckets, no Dictionary
## lookups in the hot build/query paths). Reused across acquisition ticks.
var _flat_heads: PackedInt32Array = PackedInt32Array()
var _flat_tails: PackedInt32Array = PackedInt32Array()
var _flat_next: PackedInt32Array = PackedInt32Array()
var _flat_owner_min_cx: PackedInt32Array = PackedInt32Array()
var _flat_owner_max_cx: PackedInt32Array = PackedInt32Array()
var _flat_owner_min_cz: PackedInt32Array = PackedInt32Array()
var _flat_owner_max_cz: PackedInt32Array = PackedInt32Array()
var _flat_origin_x: float = 0.0
var _flat_origin_z: float = 0.0
var _flat_cols: int = 0
var _flat_rows: int = 0
var _flat_stride: int = 0
var _flat_owner_slots: int = 0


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
	_grid_cache.clear()
	var flat_origin_x: float = 0.0
	var flat_origin_z: float = 0.0
	var flat_cols: int = 0
	var flat_rows: int = 0
	var flat_stride: int = 0
	var flat_owner_slots: int = 0
	var flat_heads: PackedInt32Array = _flat_heads
	var flat_tails: PackedInt32Array = _flat_tails
	var flat_next: PackedInt32Array = _flat_next
	var flat_min_cx: PackedInt32Array = _flat_owner_min_cx
	var flat_max_cx: PackedInt32Array = _flat_owner_max_cx
	var flat_min_cz: PackedInt32Array = _flat_owner_min_cz
	var flat_max_cz: PackedInt32Array = _flat_owner_max_cz
	var grid_positions: PackedVector3Array = _grid_positions
	var grid_ids: PackedInt32Array = _grid_ids
	var unit_count: int = units.size()
	if acquire_idle:
		var max_owner: int = 0
		for active_id: int in _world._active_player_ids:
			if active_id > max_owner:
				max_owner = active_id
		if max_owner > 64:
			max_owner = 64
		flat_owner_slots = max_owner + 1
		var bounds: Rect2 = _world.get_bounds()
		if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
			bounds = Rect2(-128.0, -128.0, 256.0, 256.0)
		flat_origin_x = bounds.position.x - 8.0
		flat_origin_z = bounds.position.y - 8.0
		flat_cols = int(ceil(bounds.size.x / SPATIAL_CELL_SIZE)) + 5
		flat_rows = int(ceil(bounds.size.y / SPATIAL_CELL_SIZE)) + 5
		flat_stride = flat_cols * flat_rows
		var flat_total: int = flat_owner_slots * flat_stride
		if flat_heads.size() != flat_total:
			flat_heads.resize(flat_total)
			flat_tails.resize(flat_total)
		flat_heads.fill(-1)
		flat_tails.fill(-1)
		if flat_min_cx.size() != flat_owner_slots:
			flat_min_cx.resize(flat_owner_slots)
			flat_max_cx.resize(flat_owner_slots)
			flat_min_cz.resize(flat_owner_slots)
			flat_max_cz.resize(flat_owner_slots)
		flat_min_cx.fill(2147483647)
		flat_max_cx.fill(-1)
		flat_min_cz.fill(2147483647)
		flat_max_cz.fill(-1)
		flat_max_cx.fill(-1)
		if grid_positions.size() != unit_count:
			grid_positions.resize(unit_count)
			grid_ids.resize(unit_count)
			flat_next.resize(unit_count)
		_flat_origin_x = flat_origin_x
		_flat_origin_z = flat_origin_z
		_flat_cols = flat_cols
		_flat_rows = flat_rows
		_flat_stride = flat_stride
		_flat_owner_slots = flat_owner_slots
	_validate_running_only(fog_enabled, has_conversion, conversion_service)
	var inv_cell: float = 1.0 / SPATIAL_CELL_SIZE
	# Validate running auto-attacks once above, then collect idle candidates and
	# insert living units into the flat per-owner cell grid on acquisition ticks.
	for unit_index: int in range(unit_count):
		var unit: SkirmishUnitEntity = units[unit_index]
		if not is_instance_valid(unit):
			continue
		if unit._state == null or not unit._state._is_alive:
			continue
		var snap_owner: int = unit.owner_player_id
		var snap_id: int = unit.entity_id
		var snap_pos: Vector3 = unit.global_position
		if (
			acquire_idle and snap_owner > 0 and snap_owner < flat_owner_slots
			and snap_id > 0 and snap_pos.is_finite()
		):
			grid_positions[unit_index] = snap_pos
			grid_ids[unit_index] = snap_id
			var cell_x: int = int(floor((snap_pos.x - flat_origin_x) * inv_cell))
			var cell_z: int = int(floor((snap_pos.z - flat_origin_z) * inv_cell))
			if cell_x < 1:
				cell_x = 1
			elif cell_x > flat_cols - 2:
				cell_x = flat_cols - 2
			if cell_z < 1:
				cell_z = 1
			elif cell_z > flat_rows - 2:
				cell_z = flat_rows - 2
			var flat_index: int = snap_owner * flat_stride + cell_x + cell_z * flat_cols
			var tail: int = flat_tails[flat_index]
			if tail < 0:
				flat_heads[flat_index] = unit_index
			else:
				flat_next[tail] = unit_index
			flat_tails[flat_index] = unit_index
			flat_next[unit_index] = -1
			if cell_x < flat_min_cx[snap_owner]:
				flat_min_cx[snap_owner] = cell_x
			if cell_x > flat_max_cx[snap_owner]:
				flat_max_cx[snap_owner] = cell_x
			if cell_z < flat_min_cz[snap_owner]:
				flat_min_cz[snap_owner] = cell_z
			if cell_z > flat_max_cz[snap_owner]:
				flat_max_cz[snap_owner] = cell_z
		if unit._task != SkirmishUnitEntity.TASK_IDLE:
			continue
		if unit._is_worker_cached:
			continue
		if has_conversion and conversion_service.is_channeling(snap_id):
			continue
		var attack_damage: float = unit._base_attack_damage + unit._hero_level_attack_damage_bonus
		if not is_finite(attack_damage) or attack_damage <= 0.0:
			continue
		var vision_check: float = unit._vision_range_cached
		if vision_check <= 0.0:
			continue
		idle_units.append(unit)
	_grid_positions = grid_positions
	_grid_ids = grid_ids
	_flat_heads = flat_heads
	_flat_tails = flat_tails
	_flat_next = flat_next
	_flat_owner_min_cx = flat_min_cx
	_flat_owner_max_cx = flat_max_cx
	_flat_owner_min_cz = flat_min_cz
	_flat_owner_max_cz = flat_max_cz
	if idle_units.is_empty():
		return
	var hostile_cache: Dictionary = {}
	var grid_heads: PackedInt32Array = _flat_heads
	var grid_next: PackedInt32Array = _flat_next
	var origin_x: float = _flat_origin_x
	var origin_z: float = _flat_origin_z
	var cols: int = _flat_cols
	var rows: int = _flat_rows
	var stride: int = _flat_stride
	var owner_slots: int = _flat_owner_slots
	inv_cell = 1.0 / SPATIAL_CELL_SIZE
	for unit: SkirmishUnitEntity in idle_units:
		var vision: float = unit._vision_range_cached
		if not is_finite(vision) or vision <= 0.0:
			continue
		var owner_id: int = unit.owner_player_id
		var hostile_ids: Array[int] = _hostile_ids_for(owner_id, hostile_cache)
		if hostile_ids.is_empty():
			continue
		var unit_pos: Vector3 = unit.global_position
		var max_distance: float = vision + AutoAttackRules.DISTANCE_EPSILON
		var max_distance_sq: float = max_distance * max_distance + 0.000001
		var min_cx: int = int(floor((unit_pos.x - max_distance - origin_x) * inv_cell))
		var max_cx: int = int(floor((unit_pos.x + max_distance - origin_x) * inv_cell))
		var min_cz: int = int(floor((unit_pos.z - max_distance - origin_z) * inv_cell))
		var max_cz: int = int(floor((unit_pos.z + max_distance - origin_z) * inv_cell))
		if min_cx < 0:
			min_cx = 0
		if min_cz < 0:
			min_cz = 0
		if max_cx >= cols:
			max_cx = cols - 1
		if max_cz >= rows:
			max_cz = rows - 1
		var owner_cache: Dictionary = _owner_visibility_cache(owner_id) if fog_enabled else {}
		var best_index: int = -1
		var best_id: int = 0
		var best_distance: float = INF
		var best_replace_sq: float = 0.0
		var best_tie_sq: float = max_distance_sq
		for hostile_owner: int in hostile_ids:
			if hostile_owner <= 0 or hostile_owner >= owner_slots:
				continue
			var owner_max_cx: int = flat_max_cx[hostile_owner]
			if owner_max_cx < 0:
				continue
			var owner_min_cx: int = flat_min_cx[hostile_owner]
			var owner_min_cz: int = flat_min_cz[hostile_owner]
			var owner_max_cz: int = flat_max_cz[hostile_owner]
			if (
				max_cx < owner_min_cx or min_cx > owner_max_cx
				or max_cz < owner_min_cz or min_cz > owner_max_cz
			):
				continue
			var start_cx: int = maxi(min_cx, owner_min_cx)
			var end_cx: int = mini(max_cx, owner_max_cx)
			var start_cz: int = maxi(min_cz, owner_min_cz)
			var end_cz: int = mini(max_cz, owner_max_cz)
			var owner_offset: int = hostile_owner * stride
			for cz: int in range(start_cz, end_cz + 1):
				var row_base: int = owner_offset + cz * cols
				var cell_min_z: float = origin_z + float(cz) * SPATIAL_CELL_SIZE
				var cell_max_z: float = cell_min_z + SPATIAL_CELL_SIZE
				var dz_rect: float = 0.0
				if unit_pos.z < cell_min_z:
					dz_rect = cell_min_z - unit_pos.z
				elif unit_pos.z > cell_max_z:
					dz_rect = unit_pos.z - cell_max_z
				var dz_rect_sq: float = dz_rect * dz_rect
				for cx: int in range(start_cx, end_cx + 1):
					if best_index >= 0:
						var cell_min_x: float = origin_x + float(cx) * SPATIAL_CELL_SIZE
						var cell_max_x: float = cell_min_x + SPATIAL_CELL_SIZE
						var dx_rect: float = 0.0
						if unit_pos.x < cell_min_x:
							dx_rect = cell_min_x - unit_pos.x
						elif unit_pos.x > cell_max_x:
							dx_rect = unit_pos.x - cell_max_x
						if dx_rect * dx_rect + dz_rect_sq > best_tie_sq:
							continue
					var candidate_index: int = grid_heads[row_base + cx]
					while candidate_index >= 0:
						var other_pos: Vector3 = grid_positions[candidate_index]
						var dx: float = unit_pos.x - other_pos.x
						var dz: float = unit_pos.z - other_pos.z
						var distance_sq: float = dx * dx + dz * dz
						if distance_sq <= max_distance_sq:
							var other_id: int = grid_ids[candidate_index]
							if best_index < 0 or distance_sq <= best_tie_sq:
								var distance: float = sqrt(distance_sq)
								if distance <= max_distance:
									var accept: bool = best_index < 0
									if not accept:
										if distance_sq < best_replace_sq:
											accept = true
										elif (
											absf(distance - best_distance) <= AutoAttackRules.DISTANCE_EPSILON
											and other_id < best_id
										):
											accept = true
									if accept:
										if not fog_enabled or _visibility_cached(
											owner_id, other_id, other_pos.x, other_pos.z, owner_cache
										):
											best_index = candidate_index
											best_id = other_id
											best_distance = distance
											var replace_bound: float = best_distance - AutoAttackRules.DISTANCE_EPSILON
											best_replace_sq = replace_bound * replace_bound if replace_bound > 0.0 else 0.0
											var tie_bound: float = best_distance + AutoAttackRules.DISTANCE_EPSILON
											best_tie_sq = tie_bound * tie_bound
						candidate_index = grid_next[candidate_index]
		if best_index < 0:
			continue
		var acquired_unit: SkirmishUnitEntity = units[best_index]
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
		if unit == null or not is_instance_valid(unit):
			clear_auto_attack(unit_id)
			continue
		if unit._state == null or not unit._state._is_alive:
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
