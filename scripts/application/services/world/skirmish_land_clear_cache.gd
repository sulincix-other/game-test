class_name SkirmishLandClearCache
extends RefCounted
## Conservative per-cell "clear for default land body" certificate for
## [SkirmishWorldNavigation].
##
## Movement blocker checks run several times per moving unit per tick. Cells
## whose whole 2 m extent is guaranteed free of water/mountains, natural
## obstacles and nearby building/bridge/ditch OBBs can cache a clear flag and
## return false immediately. Results are invalidated whenever the navigation
## route-blocker version or terrain class grid changes.

var _clear_cells: PackedByteArray = PackedByteArray()
var _clear_version: int = -1


func reset() -> void:
	_clear_cells = PackedByteArray()
	_clear_version = -1


## True when the entire terrain-class cell containing [param x], [param z] is
## guaranteed passable for a default-radius land unit. Caches positive results.
func is_guaranteed_clear(
	navigation: SkirmishWorldNavigation, definition: MapDefinition, x: float, z: float
) -> bool:
	if not is_finite(x) or not is_finite(z):
		return false
	if navigation._terrain_class_definition != definition:
		navigation._build_terrain_class_grid(definition)
	var cols: int = navigation._terrain_class_cols
	var rows: int = navigation._terrain_class_rows
	if cols <= 0 or rows <= 0:
		return false
	var cell_size: float = SkirmishWorldNavigation.TERRAIN_CLASS_CELL_SIZE
	var origin: Vector2 = navigation._terrain_class_origin
	var local_x: float = (x - origin.x) / cell_size
	var local_z: float = (z - origin.y) / cell_size
	if local_x < 0.0 or local_z < 0.0:
		return false
	var cell_x: int = int(local_x)
	var cell_z: int = int(local_z)
	if cell_x >= cols or cell_z >= rows:
		return false
	var total: int = cols * rows
	var version: int = navigation._route_blocker_version
	if _clear_version != version or _clear_cells.size() != total:
		_clear_cells.resize(total)
		_clear_cells.fill(0)
		_clear_version = version
	elif _clear_cells[cell_x + cell_z * cols] != 0:
		return true
	var cell_min_x: float = origin.x + float(cell_x) * cell_size
	var cell_min_z: float = origin.y + float(cell_z) * cell_size
	var cell_max_x: float = cell_min_x + cell_size
	var cell_max_z: float = cell_min_z + cell_size
	var state: int = navigation._classify_terrain_cell(
		definition,
		cell_min_x + cell_size * 0.5,
		cell_min_z + cell_size * 0.5,
		SkirmishWorld.UNIT_BODY_RADIUS
	)
	if (state & 3) != SkirmishWorldNavigation.TERRAIN_WATER_FREE:
		return false
	if ((state >> 2) & 3) != SkirmishWorldNavigation.TERRAIN_MOUNTAIN_FREE:
		return false
	var body_radius: float = SkirmishWorld.UNIT_BODY_RADIUS
	if navigation._obstacle_cell_flat_version != version:
		navigation._ensure_obstacle_cell_flat()
	if navigation._obstacle_present_cols > 0 and navigation._obstacle_present_rows > 0:
		var reach: float = body_radius + NaturalObstacleRules.MAX_BLOCKING_RADIUS
		var obstacle_cell: float = NaturalObstacleRules.GRID_CELL_SIZE
		var min_cell_x: int = (
			floori((cell_min_x - reach) / obstacle_cell) - navigation._obstacle_present_origin_cx
		)
		var max_cell_x: int = (
			floori((cell_max_x + reach) / obstacle_cell) - navigation._obstacle_present_origin_cx
		)
		var min_cell_z: int = (
			floori((cell_min_z - reach) / obstacle_cell) - navigation._obstacle_present_origin_cz
		)
		var max_cell_z: int = (
			floori((cell_max_z + reach) / obstacle_cell) - navigation._obstacle_present_origin_cz
		)
		if (
			min_cell_x < 0 or min_cell_z < 0
			or max_cell_x >= navigation._obstacle_present_cols
			or max_cell_z >= navigation._obstacle_present_rows
		):
			return false
		var present_cols: int = navigation._obstacle_present_cols
		var present: PackedByteArray = navigation._obstacle_present
		for check_z: int in range(min_cell_z, max_cell_z + 1):
			var row_base: int = check_z * present_cols
			for check_x: int in range(min_cell_x, max_cell_x + 1):
				if present[row_base + check_x] != 0:
					return false
	var hard_obbs: PackedFloat32Array = navigation._hard_land_blocker_obbs
	if hard_obbs.size() > 0 and _flat_obbs_near_rect(
		hard_obbs, cell_min_x, cell_max_x, cell_min_z, cell_max_z, body_radius
	):
		return false
	var bridge_deck_obbs: PackedFloat32Array = navigation._bridge_deck_obbs
	if bridge_deck_obbs.size() > 0 and _flat_obbs_near_rect(
		bridge_deck_obbs, cell_min_x, cell_max_x, cell_min_z, cell_max_z, body_radius
	):
		return false
	var bridge_obbs: PackedFloat32Array = navigation._bridge_obbs
	if bridge_obbs.size() > 0 and _flat_obbs_near_rect(
		bridge_obbs, cell_min_x, cell_max_x, cell_min_z, cell_max_z, body_radius
	):
		return false
	var ditch_obbs: PackedFloat32Array = navigation._ditch.blocker_obbs()
	if ditch_obbs.size() > 0 and _flat_obbs_near_rect(
		ditch_obbs, cell_min_x, cell_max_x, cell_min_z, cell_max_z, body_radius
	):
		return false
	_clear_cells[cell_x + cell_z * cols] = 1
	return true


## True when any flattened OBB AABB (expanded by [param radius]) intersects the
## query rectangle.
func _flat_obbs_near_rect(
	flat: PackedFloat32Array, min_x: float, max_x: float,
	min_z: float, max_z: float, radius: float
) -> bool:
	var total: int = flat.size()
	var index: int = 0
	while index + 8 <= total:
		var center_x: float = flat[index]
		var center_z: float = flat[index + 1]
		var extent_x: float = flat[index + 6] + radius
		var extent_z: float = flat[index + 7] + radius
		if (
			center_x + extent_x >= min_x and center_x - extent_x <= max_x
			and center_z + extent_z >= min_z and center_z - extent_z <= max_z
		):
			return true
		index += 8
	return false
