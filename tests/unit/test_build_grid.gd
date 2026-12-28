extends "res://tests/framework/test_case.gd"
## Unit tests for the AoE2-style placement tile grid: 1.1 m tiles (half the
## House footprint), whole-tile footprint requirements for every building
## including 1x1 wall/gate tile cells, lattice snapping and tile queries.

const TILE: float = 1.1


func test_tile_size_is_half_the_house_footprint() -> void:
	assert_almost_eq(BuildGrid.TILE_SIZE, TILE, 0.0001, "one placement tile is 1.1 m")
	var house: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.house")
	assert_not_null(house)
	if house == null:
		return
	assert_true(BuildGrid.is_normalized_footprint(house.footprint), "House footprint is a whole tile multiple")
	assert_eq(BuildGrid.get_footprint_tiles(house.footprint), Vector2i(2, 2), "House occupies 2x2 tiles")
	assert_almost_eq(BuildGrid.get_definition_tiles(house).x, 2.0, 0.001)
	assert_almost_eq(BuildGrid.get_definition_tiles(house).y, 2.0, 0.001)


func test_every_building_has_whole_tile_footprint_including_walls_and_gates() -> void:
	var checked: int = 0
	for raw_id: Variant in SkirmishContentRegistry.get_building_ids():
		var building_id: StringName = StringName(raw_id)
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
		if definition == null:
			continue
		checked += 1
		assert_false(BuildGrid.is_exempt(definition), "%s is no longer tile-exempt" % String(building_id))
		assert_true(
			BuildGrid.is_normalized_footprint(definition.footprint),
			"%s footprint %s must be a whole tile multiple" % [String(building_id), str(definition.footprint)]
		)
		var tiles: Vector2i = BuildGrid.get_footprint_tiles(definition.footprint)
		assert_almost_eq(definition.footprint.x, float(tiles.x) * TILE, 0.01, "%s width" % String(building_id))
		assert_almost_eq(definition.footprint.y, float(tiles.y) * TILE, 0.01, "%s depth" % String(building_id))
	assert_greater(float(checked), 20.0, "every building follows the tile grid")


func test_walls_and_gates_are_1x1_tile_cells_snapped_to_tile_centers() -> void:
	var raw := Vector3(1.73, 4.0, -2.41)
	var expected_cell := BuildGrid.get_tile_at(raw)
	var expected_center: Vector2 = BuildGrid.get_tile_center(expected_cell)
	for wall_id: StringName in [
		&"building.wooden_wall", &"building.stone_wall", &"building.reinforced_wall", &"building.great_wall",
		&"building.wooden_gate", &"building.stone_gate", &"building.reinforced_gate", &"building.great_gate",
	]:
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(wall_id)
		assert_not_null(definition, "%s loads" % String(wall_id))
		if definition == null:
			continue
		assert_false(BuildGrid.is_exempt(definition), "%s is a regular tile building" % String(wall_id))
		assert_true(definition.blocks_movement, "%s still blocks movement" % String(wall_id))
		assert_almost_eq(definition.footprint.x, TILE, 0.001, "%s is one tile wide" % String(wall_id))
		assert_almost_eq(definition.footprint.y, TILE, 0.001, "%s is one tile deep" % String(wall_id))
		assert_eq(BuildGrid.get_definition_tiles(definition), Vector2i(1, 1), "%s covers exactly 1x1 tiles" % String(wall_id))
		assert_true(BuildGrid.is_normalized_footprint(definition.footprint))
		var snapped: Vector3 = BuildGrid.snap_for_definition(definition, raw)
		assert_almost_eq(snapped.x, expected_center.x, 0.0001, "%s snaps to tile center x" % String(wall_id))
		assert_almost_eq(snapped.z, expected_center.y, 0.0001, "%s snaps to tile center z" % String(wall_id))
		assert_almost_eq(snapped.y, raw.y, 0.0001, "y preserved")
		assert_eq(BuildGrid.get_occupied_tiles(snapped, definition.footprint), [expected_cell] as Array[Vector2i], "%s claims exactly one cell" % String(wall_id))
		assert_true(BuildGrid.snap_for_definition(definition, snapped).is_equal_approx(snapped), "wall snap is idempotent")


func test_tile_multiple_and_normalization_helpers() -> void:
	assert_true(BuildGrid.is_tile_multiple(2.2), "2.2 m = 2 tiles")
	assert_true(BuildGrid.is_tile_multiple(3.3), "3.3 m = 3 tiles")
	assert_true(BuildGrid.is_tile_multiple(4.4), "4.4 m = 4 tiles")
	assert_false(BuildGrid.is_tile_multiple(2.4), "2.4 m is not a tile multiple")
	assert_false(BuildGrid.is_tile_multiple(0.0), "zero is invalid")
	assert_false(BuildGrid.is_tile_multiple(-1.1), "negative is invalid")
	assert_false(BuildGrid.is_tile_multiple(NAN), "NaN is invalid")
	assert_eq(BuildGrid.normalize_footprint(Vector2(2.4, 2.6)), Vector2(2.2, 2.2), "rounds to nearest 2x2 tiles")
	assert_eq(BuildGrid.normalize_footprint(Vector2(2.6, 4.3)), Vector2(2.2, 4.4), "independent axis rounding")
	assert_eq(BuildGrid.normalize_footprint(Vector2(0.1, 0.1)), Vector2(1.1, 1.1), "minimum snaps to 1x1 tile")
	assert_eq(BuildGrid.get_footprint_tiles(Vector2(4.4, 2.2)), Vector2i(4, 2))
	assert_eq(BuildGrid.get_footprint_tiles(Vector2(0.0, 0.0)), Vector2i(1, 1), "clamped to minimum 1x1")


func test_snap_position_aligns_whole_tiles_to_the_lattice() -> void:
	var footprint := Vector2(2.2, 2.2)
	var snapped: Vector3 = BuildGrid.snap_position(Vector3(0.3, 5.0, 0.7), footprint)
	assert_almost_eq(snapped.x, 0.0, 0.001, "House x snaps so its left edge is on tile 0")
	assert_almost_eq(snapped.z, 1.1, 0.001, "House z snaps so its left edge is on tile 1")
	assert_almost_eq(snapped.y, 5.0, 0.001, "y is preserved")
	var rect: Rect2i = BuildGrid.get_tile_rect(snapped, footprint)
	assert_eq(rect, Rect2i(-1, 0, 2, 2), "occupied tiles cover whole cells")
	# Every covered tile's bounds sit on the 1.1 m lattice and tile the footprint.
	var occupied: Array[Vector2i] = BuildGrid.get_occupied_tiles(snapped, footprint)
	assert_eq(occupied.size(), 4, "2x2 House claims 4 tiles")
	for tile: Vector2i in occupied:
		var bounds: Rect2 = BuildGrid.get_tile_bounds(tile)
		assert_almost_eq(bounds.position.x, roundf(bounds.position.x / TILE) * TILE, 0.0001)
		assert_almost_eq(bounds.position.y, roundf(bounds.position.y / TILE) * TILE, 0.0001)
		assert_almost_eq(bounds.size.x, TILE, 0.0001)
		assert_almost_eq(bounds.size.y, TILE, 0.0001)
		var center: Vector2 = BuildGrid.get_tile_center(tile)
		assert_almost_eq(center.x, bounds.position.x + TILE * 0.5, 0.0001)


func test_snap_for_larger_footprints_and_exempt_definitions() -> void:
	var foundry: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.siege_foundry")
	var town_center: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.town_center")
	assert_not_null(foundry)
	assert_not_null(town_center)
	if foundry == null or town_center == null:
		return
	var raw := Vector3(1.4, 0.0, -2.7)
	var snapped_foundry: Vector3 = BuildGrid.snap_for_definition(foundry, raw)
	var rect_foundry: Rect2i = BuildGrid.get_tile_rect(snapped_foundry, foundry.footprint)
	assert_eq(rect_foundry.size, Vector2i(3, 3), "Siege Foundry claims 3x3 tiles")
	assert_almost_eq(snapped_foundry.x - foundry.footprint.x * 0.5, float(rect_foundry.position.x) * TILE, 0.001)
	assert_almost_eq(snapped_foundry.z - foundry.footprint.y * 0.5, float(rect_foundry.position.y) * TILE, 0.001)
	var snapped_tc: Vector3 = BuildGrid.snap_for_definition(town_center, raw)
	assert_eq(BuildGrid.get_tile_rect(snapped_tc, town_center.footprint).size, Vector2i(4, 4), "Town Center claims 4x4 tiles")
	assert_almost_eq(town_center.footprint.x, 4.4, 0.001, "Town Center is 4 tiles wide")
	# Snapping is idempotent.
	assert_true(BuildGrid.snap_for_definition(foundry, snapped_foundry).is_equal_approx(snapped_foundry))
	var wall: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.wooden_wall")
	assert_not_null(wall)
	if wall != null:
		var snapped_wall: Vector3 = BuildGrid.snap_for_definition(wall, raw)
		var wall_center: Vector2 = BuildGrid.get_tile_center(BuildGrid.get_tile_at(raw))
		assert_almost_eq(snapped_wall.x, wall_center.x, 0.0001, "tile walls snap like every other building")
		assert_almost_eq(snapped_wall.z, wall_center.y, 0.0001)
		assert_eq(BuildGrid.get_tile_rect(snapped_wall, wall.footprint), Rect2i(BuildGrid.get_tile_at(raw), Vector2i(1, 1)), "snapped wall covers one tile cell")


func test_tile_at_center_and_bounds_roundtrip_including_negative_cells() -> void:
	for cell: Vector2i in [Vector2i(0, 0), Vector2i(3, -2), Vector2i(-4, 5), Vector2i(-1, -1)]:
		var center2: Vector2 = BuildGrid.get_tile_center(cell)
		var bounds: Rect2 = BuildGrid.get_tile_bounds(cell)
		assert_almost_eq(center2.x, bounds.position.x + TILE * 0.5, 0.0001)
		assert_almost_eq(center2.y, bounds.position.y + TILE * 0.5, 0.0001)
		assert_eq(BuildGrid.get_tile_at(Vector3(center2.x, 0.0, center2.y)), cell, "tile center maps back to its cell")
		var near_corner := Vector3(bounds.position.x + 0.02, 0.0, bounds.position.y + 0.02)
		assert_eq(BuildGrid.get_tile_at(near_corner), cell, "cell interior maps to its cell")
		var rect: Rect2i = BuildGrid.get_tile_rect(Vector3(center2.x, 0.0, center2.y), Vector2(TILE, TILE))
		assert_eq(rect, Rect2i(cell, Vector2i(1, 1)), "1x1 footprint occupies its own cell")
