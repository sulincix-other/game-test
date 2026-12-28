extends "res://tests/framework/test_case.gd"
## Unit tests for the AoE2-style placement tile grid: 1.1 m tiles (half the
## House footprint), whole-tile footprint requirements for normal buildings,
## wall/gate exemption, lattice snapping and occupied-tile queries.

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


func test_every_non_wall_gate_building_has_whole_tile_footprint() -> void:
	var checked: int = 0
	for raw_id: Variant in SkirmishContentRegistry.get_building_ids():
		var building_id: StringName = StringName(raw_id)
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
		if definition == null:
			continue
		if BuildGrid.is_exempt(definition):
			assert_true(definition.blocks_movement, "exempt building %s is wall/gate" % String(building_id))
			assert_eq(BuildGrid.get_definition_tiles(definition), Vector2i.ZERO, "walls/gates have no tile footprint")
			continue
		checked += 1
		assert_true(
			BuildGrid.is_normalized_footprint(definition.footprint),
			"%s footprint %s must be a whole tile multiple" % [String(building_id), str(definition.footprint)]
		)
		var tiles: Vector2i = BuildGrid.get_footprint_tiles(definition.footprint)
		assert_almost_eq(definition.footprint.x, float(tiles.x) * TILE, 0.01, "%s width" % String(building_id))
		assert_almost_eq(definition.footprint.y, float(tiles.y) * TILE, 0.01, "%s depth" % String(building_id))
	assert_greater(float(checked), 20.0, "most buildings still follow the grid")


func test_walls_and_gates_are_exempt_and_keep_square_footprints() -> void:
	for wall_id: StringName in [
		&"building.wooden_wall", &"building.stone_wall", &"building.reinforced_wall", &"building.great_wall",
		&"building.wooden_gate", &"building.stone_gate", &"building.reinforced_gate", &"building.great_gate",
	]:
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(wall_id)
		assert_not_null(definition, "%s loads" % String(wall_id))
		if definition == null:
			continue
		assert_true(BuildGrid.is_exempt(definition), "%s is tile-exempt" % String(wall_id))
		assert_almost_eq(definition.footprint.x, 2.0, 0.001, "%s stays 2 m wide" % String(wall_id))
		assert_almost_eq(definition.footprint.y, 2.0, 0.001, "%s stays 2 m deep" % String(wall_id))
		assert_false(BuildGrid.is_normalized_footprint(definition.footprint), "2.0 m is intentionally off-grid")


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
		assert_true(BuildGrid.snap_for_definition(wall, raw).is_equal_approx(raw), "walls keep exact free placement")
