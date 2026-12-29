class_name SkirmishUnitSpacing
extends RefCounted
## Per-tick unit spacing separation runtime for [SkirmishWorld].
##
## Deterministic pairwise separation for living land units and ships. Uses a
## spatial hash so cost scales with nearby neighbours, pushes symmetric halves
## apart on XZ, and respects blockers/bounds so units never clip or tunnel.
## Buffers and grid buckets are reused across ticks to avoid per-tick churn.

const GRID_KEY_STRIDE: int = 2097152
const GRID_KEY_OFFSET: int = 1048576
## Ground re-snap threshold while spacing pushes accumulate (0.3 m squared).
const GROUND_SNAP_DRIFT_SQ: float = 0.09

var _world: SkirmishWorld = null
var _land_units: Array[SkirmishUnitEntity] = []
var _naval_units: Array[SkirmishUnitEntity] = []
var _positions: PackedVector2Array = PackedVector2Array()
var _radii: PackedFloat32Array = PackedFloat32Array()
var _deltas: PackedVector2Array = PackedVector2Array()
var _ids: PackedInt32Array = PackedInt32Array()
var _cell_keys: PackedInt64Array = PackedInt64Array()
var _grid: Dictionary = {}
var _grid_touched: Array[int] = []
var _dirty_indices: Array[int] = []
## unit entity_id -> cached body radius (definition/hero state is immutable per match).
var _body_radius_cache: Dictionary = {}
## Cached bounds clamp range for the current spacing domain.
var _clamp_active: bool = false
var _clamp_min_x: float = 0.0
var _clamp_max_x: float = 0.0
var _clamp_min_z: float = 0.0
var _clamp_max_z: float = 0.0


func configure(world: SkirmishWorld) -> void:
	_world = world


## Clears reusable buffers at match/configure boundaries.
func reset() -> void:
	_grid.clear()
	_grid_touched.clear()
	_dirty_indices.clear()
	_land_units.clear()
	_naval_units.clear()
	_body_radius_cache.clear()


## Splits living units by movement domain and resolves each domain in order.
func resolve_unit_spacing(units: Array[SkirmishUnitEntity]) -> void:
	if _world == null:
		return
	_land_units.clear()
	_naval_units.clear()
	var conversion_service: ConversionService = _world._conversion_service
	var has_channels: bool = (
		conversion_service != null and not conversion_service._channels.is_empty()
	)
	for unit: SkirmishUnitEntity in units:
		if unit == null or not is_instance_valid(unit) or not unit.is_alive():
			continue
		if has_channels and conversion_service.is_channeling(unit.entity_id):
			continue
		if unit.is_naval():
			_naval_units.append(unit)
		else:
			_land_units.append(unit)
	if _land_units.size() >= 2:
		_resolve_spacing_domain(&"land", _land_units)
	if _naval_units.size() >= 2:
		_resolve_spacing_domain(&"naval", _naval_units)


func _resolve_spacing_domain(domain: StringName, list: Array[SkirmishUnitEntity]) -> void:
	var count: int = list.size()
	var positions: PackedVector2Array = _positions
	var radii: PackedFloat32Array = _radii
	var deltas: PackedVector2Array = _deltas
	var ids: PackedInt32Array = _ids
	var cell_keys: PackedInt64Array = _cell_keys
	positions.resize(count)
	radii.resize(count)
	deltas.resize(count)
	ids.resize(count)
	cell_keys.resize(count)
	var grid: Dictionary = _grid
	var touched: Array[int] = _grid_touched
	touched.clear()
	var bounds: Rect2 = _world.get_bounds()
	_clamp_active = bounds.size.x > 0.0 and bounds.size.y > 0.0
	if _clamp_active:
		var inset: float = clampf(
			SkirmishWorld.MOVE_BOUNDS_INSET, 0.0, minf(bounds.size.x, bounds.size.y) * 0.45
		)
		_clamp_min_x = bounds.position.x + inset
		_clamp_max_x = bounds.end.x - inset
		_clamp_min_z = bounds.position.y + inset
		_clamp_max_z = bounds.end.y - inset
	var cell_size: float = (
		UnitSpacingRules.LAND_GRID_CELL_SIZE if domain != &"naval"
		else UnitSpacingRules.NAVAL_GRID_CELL_SIZE
	)
	var ids_ascending: bool = true
	var previous_id: int = -2147483648
	var radius_cache: Dictionary = _body_radius_cache
	for index: int in range(count):
		var unit: SkirmishUnitEntity = list[index]
		var position: Vector3 = unit.global_position
		var packed_position := Vector2(position.x, position.z)
		positions[index] = packed_position
		var unit_id: int = unit.entity_id
		var cached_radius: Variant = radius_cache.get(unit_id)
		if cached_radius == null:
			var computed_radius: float = UnitSpacingRules.body_radius(
				unit.definition, unit.has_meta(&"is_hero")
			)
			radius_cache[unit_id] = computed_radius
			radii[index] = computed_radius
		else:
			radii[index] = float(cached_radius)
		deltas[index] = Vector2.ZERO
		ids[index] = unit_id
		if unit_id < previous_id:
			ids_ascending = false
		previous_id = unit_id
		var cell_x: int = floori(packed_position.x / cell_size)
		var cell_z: int = floori(packed_position.y / cell_size)
		var key: int = (
			(cell_x + GRID_KEY_OFFSET) * GRID_KEY_STRIDE
			+ (cell_z + GRID_KEY_OFFSET)
		)
		cell_keys[index] = key
		var bucket_variant: Variant = grid.get(key)
		var bucket: Array[int]
		if bucket_variant is Array:
			bucket = bucket_variant as Array[int]
		else:
			bucket = [] as Array[int]
			grid[key] = bucket
		if bucket.is_empty():
			touched.append(key)
		bucket.append(index)
	var gap: float = UnitSpacingRules.SEPARATION_GAP
	for index: int in range(count):
		var unit_id: int = ids[index]
		var packed_position: Vector2 = positions[index]
		var radius: float = radii[index]
		var base_key: int = cell_keys[index]
		var delta_accum: Vector2 = deltas[index]
		for dz: int in range(-1, 2):
			var row_key: int = base_key + dz
			for dx: int in range(-1, 2):
				var other_bucket_variant: Variant = grid.get(
					row_key + dx * GRID_KEY_STRIDE
				)
				if not (other_bucket_variant is Array):
					continue
				var other_bucket: Array[int] = other_bucket_variant as Array[int]
				for other_index: int in other_bucket:
					var other_id: int = ids[other_index]
					if other_id <= unit_id:
						continue
					var other_position: Vector2 = positions[other_index]
					var delta_x: float = other_position.x - packed_position.x
					var delta_z: float = other_position.y - packed_position.y
					var distance_sq: float = delta_x * delta_x + delta_z * delta_z
					var min_dist: float = radius + radii[other_index] + gap
					if distance_sq >= min_dist * min_dist:
						continue
					var distance: float = sqrt(distance_sq)
					var direction: Vector2
					if distance <= 0.0001:
						direction = UnitSpacingRules.fallback_direction(unit_id, other_id)
						distance = 0.0
					else:
						direction = Vector2(delta_x / distance, delta_z / distance)
					var overlap: float = min_dist - distance
					var push: Vector2 = direction * (overlap * 0.5)
					delta_accum = delta_accum - push
					deltas[other_index] = deltas[other_index] + push
		deltas[index] = delta_accum
	var dirty_indices: Array[int] = _dirty_indices
	dirty_indices.clear()
	for index: int in range(count):
		if deltas[index].length_squared() > 0.0000001:
			dirty_indices.append(index)
	if not dirty_indices.is_empty():
		if not ids_ascending:
			# Defensive fallback: maintained lists are already entity-id ordered.
			for sort_index: int in range(1, dirty_indices.size()):
				var current_index: int = dirty_indices[sort_index]
				var current_id: int = ids[current_index]
				var cursor: int = sort_index - 1
				while cursor >= 0 and ids[dirty_indices[cursor]] > current_id:
					dirty_indices[cursor + 1] = dirty_indices[cursor]
					cursor -= 1
				dirty_indices[cursor + 1] = current_index
		for index: int in dirty_indices:
			var unit: SkirmishUnitEntity = list[index]
			if not is_instance_valid(unit) or not unit.is_alive():
				continue
			_apply_spacing_push(unit, deltas[index], domain)
	for key: int in touched:
		(grid[key] as Array[int]).clear()
	touched.clear()


func _apply_spacing_push(unit: SkirmishUnitEntity, delta: Vector2, domain: StringName) -> void:
	var base := Vector2(unit.global_position.x, unit.global_position.z)
	var full_candidate: Vector2 = base + delta
	for candidate_index: int in range(3):
		var raw: Vector2 = Vector2.ZERO
		if candidate_index == 0:
			raw = full_candidate
		elif candidate_index == 1:
			raw = base + Vector2(delta.x, 0.0)
		else:
			raw = base + Vector2(0.0, delta.y)
		var candidate: Vector2 = raw
		if _clamp_active:
			candidate = Vector2(
				clampf(raw.x, _clamp_min_x, _clamp_max_x),
				clampf(raw.y, _clamp_min_z, _clamp_max_z)
			)
		if candidate.distance_squared_to(base) <= 0.0000001:
			continue
		if _world._navigation.is_position_blocked_for_unit(
			candidate.x, candidate.y, SkirmishWorld.UNIT_BODY_RADIUS, domain
		):
			continue
		unit.global_position = Vector3(candidate.x, unit.global_position.y, candidate.y)
		# Spacing nudges dozens of packed soldiers every tick. Re-sampling
		# terrain height only after 0.3 m of drift keeps grounding accurate
		# while avoiding a per-push terrain formula evaluation.
		if unit.ground_anchor_drift_sq(candidate.x, candidate.y) >= GROUND_SNAP_DRIFT_SQ:
			_world.snap_unit_to_ground(unit)
		return
