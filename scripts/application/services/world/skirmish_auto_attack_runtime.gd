class_name SkirmishAutoAttackRuntime
extends RefCounted
## Idle auto-attack acquisition and leash/visibility validation for [SkirmishWorld].

class Record:
	extends RefCounted
	var source: SkirmishUnitEntity = null
	var source_id: int = 0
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
const SPATIAL_CELL_SIZE: float = 2.0
## Idle auto-attack acquisition runs on alternating simulation ticks (running
## target validation still runs every tick); bounds the acquisition delay to
## one tick while halving idle scan/spatial-query cost in large battles.
const IDLE_ACQUIRE_INTERVAL_TICKS: int = 2
## Massive battles spread idle target acquisition to every 8th tick (~3.75 Hz
## at 30 Hz simulation); small/medium games keep the 2-tick cadence (tests intact).
const MASS_IDLE_ACQUIRE_INTERVAL_TICKS: int = 8
const MASS_UNIT_ACQUIRE_THRESHOLD: int = 256
const SPATIAL_CELL_MASK: int = 0xffff
const SPATIAL_OWNER_SHIFT: int = 32
var _spatial_buckets: Dictionary = {}
var _spatial_touched_keys: Array[int] = []
var _owner_cell_rects: Dictionary = {}
var _grid_units: Array[SkirmishUnitEntity] = []
var _grid_x: PackedFloat32Array = PackedFloat32Array()
var _grid_z: PackedFloat32Array = PackedFloat32Array()
var _grid_ids: PackedInt32Array = PackedInt32Array()
var _grid_cache: Dictionary = {}
## Flat per-owner cell grid (dense PackedInt32Array buckets, no Dictionary
## lookups in the hot build/query paths). Reused across acquisition ticks.
var _flat_heads: PackedInt32Array = PackedInt32Array()
var _flat_tails: PackedInt32Array = PackedInt32Array()
## Flat cell indices touched by the last acquisition build; only these need
## resetting next time instead of filling the whole owner*map-cell grid.
var _flat_touched: PackedInt32Array = PackedInt32Array()
var _flat_touched_count: int = 0
var _flat_next: PackedInt32Array = PackedInt32Array()
## Per-tick cache of AI owners whose idle auto-acquisition is suppressed.
var _ai_auto_acquire_suppressed: Dictionary = {}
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
## Per-owner world-space cell-aligned bounds (4 floats per owner slot).
var _owner_world: PackedFloat32Array = PackedFloat32Array()


func configure(world: SkirmishWorld) -> void:
	_world = world


## Clears fog-grid lookup caches after a roster/AI-takeover viewer change.
func invalidate_visibility_caches() -> void:
	_visibility_caches.clear()
	_grid_cache.clear()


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
	_grid_x.clear()
	_grid_z.clear()
	_grid_ids.clear()
	_grid_cache.clear()
	_flat_touched = PackedInt32Array()
	_flat_touched_count = 0
	_owner_world = PackedFloat32Array()
	_ai_auto_acquire_suppressed.clear()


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
	_ai_auto_acquire_suppressed.clear()
	var fog_enabled: bool = _world.is_fog_enabled()
	var conversion_service: ConversionService = _world._conversion_service
	var has_conversion: bool = (
		conversion_service != null and not conversion_service._channels.is_empty()
	)
	_visibility_tick += 1
	var acquire_interval: int = (
		MASS_IDLE_ACQUIRE_INTERVAL_TICKS
		if units.size() >= MASS_UNIT_ACQUIRE_THRESHOLD else IDLE_ACQUIRE_INTERVAL_TICKS
	)
	var acquire_idle: bool = (_visibility_tick % acquire_interval) == 0
	if not acquire_idle:
		_validate_running_only(
			fog_enabled, has_conversion, conversion_service
		)
		return
	if not _has_idle_candidates(units, has_conversion, conversion_service):
		_validate_running_only(fog_enabled, has_conversion, conversion_service)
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
	var flat_touched_arr: PackedInt32Array = _flat_touched
	if flat_touched_arr.size() < units.size():
		flat_touched_arr.resize(units.size())
	var flat_touched_count: int = 0
	var flat_min_cx: PackedInt32Array = _flat_owner_min_cx
	var flat_max_cx: PackedInt32Array = _flat_owner_max_cx
	var flat_min_cz: PackedInt32Array = _flat_owner_min_cz
	var flat_max_cz: PackedInt32Array = _flat_owner_max_cz
	var grid_x: PackedFloat32Array = _grid_x
	var grid_z: PackedFloat32Array = _grid_z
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
			_flat_touched_count = 0
		else:
			var touched: PackedInt32Array = _flat_touched
			for touched_i: int in range(_flat_touched_count):
				var cell_slot: int = touched[touched_i]
				flat_heads[cell_slot] = -1
				flat_tails[cell_slot] = -1
			_flat_touched_count = 0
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
		if grid_x.size() != unit_count:
			grid_x.resize(unit_count)
			grid_z.resize(unit_count)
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
	# Owner cell bounds are kept in locals while units stay grouped by owner.
	var cols_clamp: int = flat_cols - 2
	var rows_clamp: int = flat_rows - 2
	var cur_owner: int = -1
	var cur_min_cx: int = 0
	var cur_max_cx: int = 0
	var cur_min_cz: int = 0
	var cur_max_cz: int = 0
	for unit_index: int in range(unit_count):
		var unit: SkirmishUnitEntity = units[unit_index]
		if not is_instance_valid(unit):
			continue
		var unit_state: UnitState = unit._state
		if unit_state == null or not unit_state._is_alive:
			continue
		var snap_owner: int = unit.owner_player_id
		var snap_id: int = unit.entity_id
		var snap_pos: Vector3 = unit.position
		if (
			acquire_idle and snap_owner > 0 and snap_owner < flat_owner_slots
			and snap_id > 0 and is_finite(snap_pos.x) and is_finite(snap_pos.z)
		):
			grid_x[unit_index] = snap_pos.x
			grid_z[unit_index] = snap_pos.z
			grid_ids[unit_index] = snap_id
			var cell_x: int = int(floor((snap_pos.x - flat_origin_x) * inv_cell))
			var cell_z: int = int(floor((snap_pos.z - flat_origin_z) * inv_cell))
			if cell_x < 1:
				cell_x = 1
			elif cell_x > cols_clamp:
				cell_x = cols_clamp
			if cell_z < 1:
				cell_z = 1
			elif cell_z > rows_clamp:
				cell_z = rows_clamp
			var flat_index: int = snap_owner * flat_stride + cell_x + cell_z * flat_cols
			var tail: int = flat_tails[flat_index]
			if tail < 0:
				flat_heads[flat_index] = unit_index
				flat_touched_arr[flat_touched_count] = flat_index
				flat_touched_count += 1
			else:
				flat_next[tail] = unit_index
			flat_tails[flat_index] = unit_index
			flat_next[unit_index] = -1
			if snap_owner != cur_owner:
				if cur_owner >= 0:
					flat_min_cx[cur_owner] = cur_min_cx
					flat_max_cx[cur_owner] = cur_max_cx
					flat_min_cz[cur_owner] = cur_min_cz
					flat_max_cz[cur_owner] = cur_max_cz
				cur_owner = snap_owner
				cur_min_cx = cell_x
				cur_max_cx = cell_x
				cur_min_cz = cell_z
				cur_max_cz = cell_z
			else:
				if cell_x < cur_min_cx:
					cur_min_cx = cell_x
				elif cell_x > cur_max_cx:
					cur_max_cx = cell_x
				if cell_z < cur_min_cz:
					cur_min_cz = cell_z
				elif cell_z > cur_max_cz:
					cur_max_cz = cell_z
		if unit._task != SkirmishUnitEntity.TASK_IDLE:
			continue
		if unit._is_worker_cached:
			continue
		if _is_ai_auto_acquire_suppressed(snap_owner):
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
	if cur_owner >= 0:
		flat_min_cx[cur_owner] = cur_min_cx
		flat_max_cx[cur_owner] = cur_max_cx
		flat_min_cz[cur_owner] = cur_min_cz
		flat_max_cz[cur_owner] = cur_max_cz
	if acquire_idle:
		if flat_min_cx.size() != flat_owner_slots:
			flat_min_cx.resize(flat_owner_slots)
		var owner_world: PackedFloat32Array = _owner_world
		if owner_world.size() != flat_owner_slots * 4:
			owner_world.resize(flat_owner_slots * 4)
		for owner_scan: int in range(flat_owner_slots):
			var base4: int = owner_scan * 4
			if flat_max_cx[owner_scan] < 0:
				owner_world[base4] = 0.0
				owner_world[base4 + 1] = -1.0
				owner_world[base4 + 2] = 0.0
				owner_world[base4 + 3] = -1.0
				continue
			owner_world[base4] = flat_origin_x + float(flat_min_cx[owner_scan]) * SPATIAL_CELL_SIZE
			owner_world[base4 + 1] = flat_origin_x + float(flat_max_cx[owner_scan] + 1) * SPATIAL_CELL_SIZE
			owner_world[base4 + 2] = flat_origin_z + float(flat_min_cz[owner_scan]) * SPATIAL_CELL_SIZE
			owner_world[base4 + 3] = flat_origin_z + float(flat_max_cz[owner_scan] + 1) * SPATIAL_CELL_SIZE
		_owner_world = owner_world
	_grid_x = grid_x
	_grid_z = grid_z
	_grid_ids = grid_ids
	_flat_heads = flat_heads
	_flat_tails = flat_tails
	_flat_next = flat_next
	_flat_touched = flat_touched_arr
	_flat_touched_count = flat_touched_count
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
	var owner_world: PackedFloat32Array = _owner_world
	inv_cell = 1.0 / SPATIAL_CELL_SIZE
	var cell_size: float = SPATIAL_CELL_SIZE
	var prev_owner: int = -1
	var prev_hostiles: Array[int] = []
	var prev_cache: Dictionary = {}
	var prev_cache_valid: bool = false
	for unit: SkirmishUnitEntity in idle_units:
		var vision: float = unit._vision_range_cached
		if not is_finite(vision) or vision <= 0.0:
			continue
		var owner_id: int = unit.owner_player_id
		if owner_id != prev_owner:
			prev_owner = owner_id
			prev_hostiles = _hostile_ids_for(owner_id, hostile_cache)
			prev_cache_valid = false
		var hostile_ids: Array[int] = prev_hostiles
		if hostile_ids.is_empty():
			continue
		var unit_pos: Vector3 = unit.position
		var max_distance: float = vision + AutoAttackRules.DISTANCE_EPSILON
		var max_distance_sq: float = max_distance * max_distance + 0.000001
		var owner_cache: Dictionary = prev_cache
		if fog_enabled:
			if not prev_cache_valid:
				prev_cache = _owner_visibility_cache(owner_id)
				prev_cache_valid = true
			owner_cache = prev_cache
		var best_index: int = -1
		var best_id: int = 0
		var best_distance: float = INF
		var best_replace_sq: float = 0.0
		var best_tie_sq: float = max_distance_sq
		var min_cx: int = 0
		var max_cx: int = 0
		var min_cz: int = 0
		var max_cz: int = 0
		var unit_cx: int = 1
		var unit_cz: int = 1
		var can_ring_exit: bool = true
		var cells_ready: bool = false
		for hostile_owner: int in hostile_ids:
			if hostile_owner <= 0 or hostile_owner >= owner_slots:
				continue
			var base4: int = hostile_owner * 4
			var owner_wx1: float = owner_world[base4 + 1]
			if owner_wx1 < owner_world[base4]:
				continue
			var box_dx: float = 0.0
			var unit_x: float = unit_pos.x
			var unit_z: float = unit_pos.z
			if unit_x < owner_world[base4]:
				box_dx = owner_world[base4] - unit_x
			elif unit_x > owner_wx1:
				box_dx = unit_x - owner_wx1
			if box_dx > max_distance:
				continue
			var owner_wz1: float = owner_world[base4 + 3]
			var box_dz: float = 0.0
			if unit_z < owner_world[base4 + 2]:
				box_dz = owner_world[base4 + 2] - unit_z
			elif unit_z > owner_wz1:
				box_dz = unit_z - owner_wz1
			if box_dx * box_dx + box_dz * box_dz > max_distance_sq:
				continue
			if not cells_ready:
				cells_ready = true
				min_cx = int(floor((unit_x - max_distance - origin_x) * inv_cell))
				max_cx = int(floor((unit_x + max_distance - origin_x) * inv_cell))
				min_cz = int(floor((unit_z - max_distance - origin_z) * inv_cell))
				max_cz = int(floor((unit_z + max_distance - origin_z) * inv_cell))
				if min_cx < 0:
					min_cx = 0
				if min_cz < 0:
					min_cz = 0
				if max_cx >= cols:
					max_cx = cols - 1
				if max_cz >= rows:
					max_cz = rows - 1
				var raw_cx: int = int(floor((unit_x - origin_x) * inv_cell))
				var raw_cz: int = int(floor((unit_z - origin_z) * inv_cell))
				unit_cx = raw_cx
				unit_cz = raw_cz
				if unit_cx < 1:
					unit_cx = 1
				elif unit_cx > cols - 2:
					unit_cx = cols - 2
				if unit_cz < 1:
					unit_cz = 1
				elif unit_cz > rows - 2:
					unit_cz = rows - 2
				can_ring_exit = unit_cx == raw_cx and unit_cz == raw_cz
			var owner_min_cx: int = flat_min_cx[hostile_owner]
			var owner_max_cx: int = flat_max_cx[hostile_owner]
			var owner_min_cz: int = flat_min_cz[hostile_owner]
			var owner_max_cz: int = flat_max_cz[hostile_owner]
			var start_cx: int = maxi(min_cx, owner_min_cx)
			var end_cx: int = mini(max_cx, owner_max_cx)
			var start_cz: int = maxi(min_cz, owner_min_cz)
			var end_cz: int = mini(max_cz, owner_max_cz)
			if start_cx > end_cx or start_cz > end_cz:
				continue
			var owner_offset: int = hostile_owner * stride
			var max_ring: int = maxi(
				maxi(absi(unit_cx - start_cx), absi(unit_cx - end_cx)),
				maxi(absi(unit_cz - start_cz), absi(unit_cz - end_cz))
			)
			var ring: int = 0
			while ring <= max_ring:
				if can_ring_exit and best_index >= 0 and ring >= 2:
					var ring_gap: float = float(ring - 1) * cell_size
					if ring_gap * ring_gap > best_tie_sq:
						break
				var row_z0: int = unit_cz - ring
				if row_z0 < start_cz:
					row_z0 = start_cz
				var row_z1: int = unit_cz + ring
				if row_z1 > end_cz:
					row_z1 = end_cz
				var cz: int = row_z0
				while cz <= row_z1:
					var edge_row: bool = cz == unit_cz - ring or cz == unit_cz + ring
					var cx: int = unit_cx - ring
					if not edge_row and cx < start_cx:
						cx = unit_cx + ring
					var cx_limit: int = unit_cx + ring
					if cx_limit > end_cx:
						cx_limit = end_cx
					var remaining_right: bool = (
						not edge_row and cx == unit_cx - ring and unit_cx + ring != unit_cx - ring
					)
					while cx <= cx_limit:
						var skip_cell: bool = false
						if best_index >= 0:
							var cell_min_x: float = origin_x + float(cx) * cell_size
							var cell_max_x: float = cell_min_x + cell_size
							var dx_rect: float = 0.0
							if unit_pos.x < cell_min_x:
								dx_rect = cell_min_x - unit_pos.x
							elif unit_pos.x > cell_max_x:
								dx_rect = unit_pos.x - cell_max_x
							var cell_min_z: float = origin_z + float(cz) * cell_size
							var cell_max_z: float = cell_min_z + cell_size
							var dz_rect: float = 0.0
							if unit_pos.z < cell_min_z:
								dz_rect = cell_min_z - unit_pos.z
							elif unit_pos.z > cell_max_z:
								dz_rect = unit_pos.z - cell_max_z
							if dx_rect * dx_rect + dz_rect * dz_rect > best_tie_sq:
								skip_cell = true
						if not skip_cell:
							var candidate_index: int = grid_heads[owner_offset + cz * cols + cx]
							while candidate_index >= 0:
								var other_x: float = grid_x[candidate_index]
								var other_z: float = grid_z[candidate_index]
								var dx: float = unit_pos.x - other_x
								var dz: float = unit_pos.z - other_z
								var distance_sq: float = dx * dx + dz * dz
								if distance_sq <= max_distance_sq:
									if best_index < 0 or distance_sq <= best_tie_sq:
										var distance: float = sqrt(distance_sq)
										if distance <= max_distance:
											var other_id: int = grid_ids[candidate_index]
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
													owner_id, other_id, other_x, other_z, owner_cache
												):
													best_index = candidate_index
													best_id = other_id
													best_distance = distance
													var replace_bound: float = best_distance - AutoAttackRules.DISTANCE_EPSILON
													best_replace_sq = replace_bound * replace_bound if replace_bound > 0.0 else 0.0
													var tie_bound: float = best_distance + AutoAttackRules.DISTANCE_EPSILON
													best_tie_sq = tie_bound * tie_bound
								candidate_index = grid_next[candidate_index]
						if edge_row:
							cx += 1
						elif remaining_right:
							cx = unit_cx + ring
							remaining_right = false
							if cx > cx_limit:
								break
						else:
							break
					cz += 1
				ring += 1
		if best_index < 0:
			continue
		var acquired_unit: SkirmishUnitEntity = units[best_index]
		var acquired_id: int = _grid_ids[best_index]
		var record := Record.new()
		record.source = unit
		record.source_id = unit.entity_id
		record.target_id = acquired_id
		record.target = acquired_unit
		record.anchor = unit_pos
		record.vision_range = vision
		_state[unit.entity_id] = record
		unit.order_attack(acquired_id)


## Shared-island opening (island8) packs bases close enough that ordinary idle
## auto-acquire snipes neighbouring workers before the AI can assemble its
## Turn 4 amphibious task force. AI seats on a contested shared island do not
## auto-acquire during Outpost/Feudal (explicit AI defend/attack orders still
## work); Castle age resumes normal rule behavior. Human players are unaffected.
func _is_ai_auto_acquire_suppressed(player_id: int) -> bool:
	if _ai_auto_acquire_suppressed.has(player_id):
		return bool(_ai_auto_acquire_suppressed[player_id])
	var suppressed: bool = false
	if (
		_world != null and player_id > 0
		and _world.has_method("is_ai_player")
		and bool(_world.call("is_ai_player", player_id))
		and _world.has_method("get_map_definition")
		and _world.has_method("get_ai_controller")
	):
		var definition: MapDefinition = _world.call("get_map_definition") as MapDefinition
		if definition != null and definition.has_ocean() and definition.land_centers.size() >= 2:
			var controller: SkirmishAiController = _world.call("get_ai_controller", player_id) as SkirmishAiController
			if controller != null and controller._own_age_order() <= 2:
				var crossing: AiNavalCrossing = controller._naval_crossing
				suppressed = crossing._hostile_islands().has(crossing.home_island())
	_ai_auto_acquire_suppressed[player_id] = suppressed
	return suppressed


## Cheap pre-pass: skips the per-owner spatial grid build when no unit can
## acquire a target this tick (the common case once a melee is engaged).
func _has_idle_candidates(
	units: Array[SkirmishUnitEntity], has_conversion: bool,
	conversion_service: ConversionService
) -> bool:
	for unit: SkirmishUnitEntity in units:
		if unit == null or not is_instance_valid(unit):
			continue
		var unit_state: UnitState = unit._state
		if unit_state == null or not unit_state._is_alive:
			continue
		if unit._task != SkirmishUnitEntity.TASK_IDLE or unit._is_worker_cached:
			continue
		if _is_ai_auto_acquire_suppressed(unit.owner_player_id):
			continue
		if has_conversion and conversion_service.is_channeling(unit.entity_id):
			continue
		var attack_damage: float = unit._base_attack_damage + unit._hero_level_attack_damage_bonus
		if is_finite(attack_damage) and attack_damage > 0.0 and unit._vision_range_cached > 0.0:
			return true
	return false


## Non-acquisition tick: validate only running auto-attack records.
func _validate_running_only(
	fog_enabled: bool, has_conversion: bool, conversion_service: ConversionService
) -> void:
	var last_owner_id: int = -1
	var last_owner_cache: Dictionary = {}
	var last_owner_revision: int = -1
	# Iterate a values copy so removing an invalid record is safe and avoids a
	# second dictionary lookup per entry (hot at ~300 running auto-attacks).
	var records: Array = _state.values()
	for raw_record: Variant in records:
		var record: Record = raw_record as Record
		if record == null:
			continue
		var unit_id: int = record.source_id
		var unit: SkirmishUnitEntity = record.source
		if unit == null or not is_instance_valid(unit):
			_state.erase(unit_id)
			continue
		if unit._state == null or not unit._state._is_alive:
			_state.erase(unit_id)
			continue
		if has_conversion and conversion_service.is_channeling(unit_id):
			continue
		var target_id: int = record.target_id
		var target: SkirmishUnitEntity = record.target
		if target == null or not is_instance_valid(target):
			_state.erase(unit_id)
			if AutoAttackRules.should_return_to_anchor(record.anchor, unit.position):
				_world.request_move(unit.owner_player_id, [unit_id] as Array[int], record.anchor, &"", false, 224)
			else:
				unit.order_stop()
			continue
		var owner_id: int = unit.owner_player_id
		var target_state: UnitState = target._state
		var target_owner: int = target.owner_player_id
		var still_valid: bool = (
			target_state != null and target_state._is_alive
			and target.entity_id == target_id
			and target_owner > 0 and target_owner != owner_id
			and _world.is_hostile(owner_id, target_owner)
			and unit._task == SkirmishUnitEntity.TASK_ATTACK
			and unit._task_target_id == target_id
			and _within_leash(record.anchor, target.position, record.vision_range)
		)
		if still_valid and fog_enabled:
			if owner_id != last_owner_id:
				last_owner_id = owner_id
				last_owner_cache = _owner_visibility_cache(owner_id)
				last_owner_revision = _visibility_revision_for(owner_id)
			var cached_visible: Variant = last_owner_cache.get(target_id)
			if cached_visible != null and (int(cached_visible) >> 1) == last_owner_revision:
				still_valid = (int(cached_visible) & 1) != 0
			else:
				var target_pos: Vector3 = target.position
				var visible: bool = _is_position_visible_fast(owner_id, target_pos.x, target_pos.z)
				last_owner_cache[target_id] = (last_owner_revision << 1) | (1 if visible else 0)
				still_valid = visible
		if still_valid:
			continue
		_state.erase(unit_id)
		if AutoAttackRules.should_return_to_anchor(record.anchor, unit.position):
			_world.request_move(owner_id, [unit_id] as Array[int], record.anchor, &"", false, 224)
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
		var position: Vector3 = Vector3(_grid_x[index], 0.0, _grid_z[index])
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
		var other_position: Vector3 = other.position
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
	var revision: int = _visibility_revision_for(owner_id)
	var cached: Variant = owner_cache.get(target_id)
	if cached != null and (int(cached) >> 1) == revision:
		return (int(cached) & 1) != 0
	var visible: bool = _is_position_visible_fast(owner_id, x, z)
	owner_cache[target_id] = (revision << 1) | (1 if visible else 0)
	return visible


## Fog grid for [param owner_id] (cached; null when fog/service is disabled).
func _fog_grid_for(owner_id: int) -> FogGrid:
	var runtime: SkirmishVisibilityRuntime = _world._visibility
	var service: VisibilityService = runtime._service
	if not service.is_enabled():
		return null
	if _grid_cache.has(owner_id):
		return _grid_cache.get(owner_id) as FogGrid
	var grid: FogGrid = service._grids.get(owner_id) as FogGrid
	_grid_cache[owner_id] = grid
	return grid


## Visibility cache key: grid revision changes only on 5 Hz fog commits, so
## running auto-attack validation reuses its last visibility result between
## fog updates instead of re-querying the grid every tick.
func _visibility_revision_for(owner_id: int) -> int:
	var grid: FogGrid = _fog_grid_for(owner_id)
	return grid._revision if grid != null else -1


## Direct FogGrid visible-cell query (same semantics as
## [method SkirmishWorld.is_position_visible_to]) avoiding the service/world
## facade chain and Vector2i allocations in hot acquisition/validation loops.
func _is_position_visible_fast(owner_id: int, x: float, z: float) -> bool:
	var grid: FogGrid = _fog_grid_for(owner_id)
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
	var limit: float = radius + AutoAttackRules.DISTANCE_EPSILON
	var dx: float = anchor.x - target_pos.x
	var dz: float = anchor.z - target_pos.z
	return dx * dx + dz * dz <= limit * limit


## Per-tick hostile-owner lookup cache for auto-attack candidate filtering.
func _is_hostile(owner_id: int, other_owner: int, hostile_cache: Dictionary) -> bool:
	if hostile_cache.has(owner_id):
		return (hostile_cache[owner_id] as Dictionary).has(other_owner)
	var hostile_set: Dictionary = {}
	for hostile_id: int in _world.get_hostile_player_ids(owner_id):
		hostile_set[hostile_id] = true
	hostile_cache[owner_id] = hostile_set
	return hostile_set.has(other_owner)
