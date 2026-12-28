extends "res://tests/framework/test_case.gd"
## Unit tests for deterministic MapGenerator layouts, biome assignment and water
## terrain math.

const SEED_SWEEP: Array[int] = [
	1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16,
	17, 18, 19, 20, 21, 22, 23, 24, 317, 9001,
]
const MAP_PATH: String = "res://data/maps/test_valley.tres"
const LAYOUT_FIELDS: Array[StringName] = [
	&"spawn_position", &"opposing_spawn", &"water_center", &"water_radius",
	&"river_points", &"river_width", &"ford_points", &"ridge_centers",
	&"ridge_radius", &"ridge_height", &"pass_points", &"forest_centers",
	&"forest_radii", &"forest_themes", &"terrain_seed", &"biome",
	&"mountain_centers", &"mountain_radii", &"mountain_heights",
	&"hill_centers", &"hill_radii", &"hill_heights",
]


func test_create_definition_is_deterministic_and_seed_sensitive() -> void:
	var first: MapDefinition = MapGenerator.create_definition(4242)
	var second: MapDefinition = MapGenerator.create_definition(4242)
	assert_not_null(first)
	assert_not_null(second)
	if first == null or second == null:
		return
	assert_eq(first.validate(), PackedStringArray(), "generated map valid")
	for field: StringName in LAYOUT_FIELDS:
		assert_eq(first.get(field), second.get(field), "deterministic field %s" % String(field))
	var layout_first: Array[Dictionary] = MapGenerator.build_resource_layout(first)
	var layout_second: Array[Dictionary] = MapGenerator.build_resource_layout(second)
	assert_eq(layout_first.size(), layout_second.size())
	for index: int in range(layout_first.size()):
		assert_eq(layout_first[index], layout_second[index], "deterministic layout entry %d" % index)
	var different_a: MapDefinition = MapGenerator.create_definition(1)
	var different_b: MapDefinition = MapGenerator.create_definition(2)
	var differing_aspects: int = 0
	for field: StringName in [&"water_center", &"river_points", &"ridge_centers", &"spawn_position", &"opposing_spawn"]:
		if different_a.get(field) != different_b.get(field):
			differing_aspects += 1
	assert_true(differing_aspects >= 2, "seeds 1 and 2 differ in >= 2 layout aspects")
	# Layout returns fresh mutable copies.
	layout_first[0]["amount"] = -99
	layout_first.clear()
	var layout_again: Array[Dictionary] = MapGenerator.build_resource_layout(first)
	assert_eq(layout_again.size(), MapResourceLayout.expected_total(MapBiomeProfile.expected_counts(first)), "mutating layout does not leak into generator")


func test_biome_field_validation_and_deterministic_assignment() -> void:
	var definition: MapDefinition = MapGenerator.create_definition(11)
	assert_true(MapDefinition.BIOME_IDS.has(definition.biome), "generated biome id valid")
	var base := MapDefinition.new()
	base.map_id = &"map.test"
	base.display_name = "Test"
	assert_eq(base.biome, &"meadow", "default biome is meadow")
	assert_true(base.validate().is_empty())
	base.biome = &"lava"
	assert_false(base.validate().is_empty(), "unknown biome rejected")
	assert_true(_has_error_containing(base.validate(), "biome"))
	for biome_id: StringName in [&"meadow", &"forest", &"desert", &"swamp"]:
		base.biome = biome_id
		assert_true(base.validate().is_empty(), "biome %s accepted" % String(biome_id))
	var seen: Dictionary = {}
	for seed_value: int in range(1, 13):
		var generated: MapDefinition = MapGenerator.create_definition(seed_value)
		seen[generated.biome] = true
		assert_eq(generated.biome, MapGenerator.create_definition(seed_value).biome, "biome deterministic for %d" % seed_value)
		assert_true(generated.validate().is_empty(), "generated biome validates for seed %d" % seed_value)
	for biome_id: StringName in [&"meadow", &"forest", &"desert", &"swamp"]:
		assert_true(seen.has(biome_id), "all four biomes reachable across seeds (missing %s)" % String(biome_id))
	var authored: MapDefinition = load(MAP_PATH) as MapDefinition
	assert_not_null(authored)
	if authored != null:
		assert_eq(authored.biome, &"meadow", "authored test valley stays meadow")


func test_generated_map_validity_sweep_including_water_ridges_and_layout() -> void:
	for seed_value: int in SEED_SWEEP:
		var definition: MapDefinition = MapGenerator.create_definition(seed_value)
		assert_true(definition.validate().is_empty(), "seed %d validate: %s" % [seed_value, str(definition.validate())])
		assert_true(definition.water_radius >= 8.4 and definition.water_radius <= 10.4, "seed %d lake radius" % seed_value)
		assert_true(definition.river_points.size() >= 3, "seed %d river points" % seed_value)
		var river_start: Vector2 = definition.river_points[0]
		var river_end: Vector2 = definition.river_points[definition.river_points.size() - 1]
		assert_less_equal(_edge_distance(definition.playable_bounds, river_start), MapGenerator.RIVER_EDGE_INSET + 0.05, "seed %d river starts near map edge (inset endpoint inside full ground)" % seed_value)
		assert_true(Rect2(-definition.ground_size * 0.5, definition.ground_size).has_point(river_start), "seed %d river start strictly inside full ground" % seed_value)
		assert_less_equal(_edge_distance(definition.playable_bounds, river_end), MapGenerator.RIVER_EDGE_INSET + 0.05, "seed %d river ends near map edge (inset endpoint inside full ground)" % seed_value)
		assert_true(Rect2(-definition.ground_size * 0.5, definition.ground_size).has_point(river_end), "seed %d river end strictly inside full ground" % seed_value)
		assert_greater(river_start.distance_to(river_end), 40.0, "seed %d river spans map" % seed_value)
		assert_true(definition.ford_points.size() >= 1 and definition.ford_points.size() <= 2, "seed %d 1-2 fords" % seed_value)
		for ford: Vector2 in definition.ford_points:
			assert_less_equal(TerrainShape.river_distance(definition, ford.x, ford.y), 0.05, "seed %d ford on river centerline" % seed_value)
			assert_true(TerrainShape.is_ford(definition, ford.x, ford.y), "seed %d ford flag set" % seed_value)
			assert_false(TerrainShape.is_water(definition, ford.x, ford.y), "seed %d ford is walkable" % seed_value)
		var river_mid: Vector2 = definition.river_points[designated_mid_index(definition)]
		assert_true(TerrainShape.is_water(definition, river_mid.x, river_mid.y) or _near_ford(definition, river_mid), "seed %d river channel water" % seed_value)
		assert_false(TerrainShape.is_naval_water(definition, river_mid.x, river_mid.y), "seed %d river not naval water" % seed_value)
		assert_true(TerrainShape.is_naval_water(definition, definition.water_center.x, definition.water_center.y), "seed %d lake is naval water" % seed_value)
		assert_true(TerrainShape.is_water(definition, definition.water_center.x, definition.water_center.y), "seed %d lake is water" % seed_value)
		assert_true(definition.ridge_centers.size() >= 2, "seed %d ridges" % seed_value)
		assert_true(definition.pass_points.size() >= 1, "seed %d passes" % seed_value)
		for pass_point: Vector2 in definition.pass_points:
			assert_false(TerrainShape.is_water(definition, pass_point.x, pass_point.y), "seed %d pass dry" % seed_value)
			var nearest_ridge: float = INF
			for ridge: Vector2 in definition.ridge_centers:
				nearest_ridge = minf(nearest_ridge, pass_point.distance_to(ridge))
			assert_true(nearest_ridge > definition.ridge_radius, "seed %d pass outside ridge core" % seed_value)
		for pair_index: int in range(0, definition.ridge_centers.size() - 1, 2):
			var gap: float = definition.ridge_centers[pair_index].distance_to(definition.ridge_centers[pair_index + 1]) - definition.ridge_radius * 2.0
			assert_true(gap >= 2.6, "seed %d ridge pair gap %.2f >= 2.6" % [seed_value, gap])
		var spawn := Vector2(definition.spawn_position.x, definition.spawn_position.z)
		var opposing := Vector2(definition.opposing_spawn.x, definition.opposing_spawn.z)
		var spawn_points: Array[Vector2] = [spawn, opposing]
		assert_true(definition.opposing_spawn != Vector3.ZERO, "seed %d explicit opposing spawn" % seed_value)
		assert_true(spawn.distance_to(opposing) >= 14.0, "seed %d spawns separated" % seed_value)
		assert_true(definition.playable_bounds.grow(-1.0).has_point(spawn) and definition.playable_bounds.grow(-1.0).has_point(opposing), "seed %d spawns in bounds" % seed_value)
		for spawn_point: Vector2 in [spawn, opposing]:
			assert_false(TerrainShape.is_water(definition, spawn_point.x, spawn_point.y), "seed %d spawn dry" % seed_value)
			assert_greater(TerrainShape.water_distance(definition, spawn_point.x, spawn_point.y), 2.4, "seed %d spawn clear of lake" % seed_value)
		var layout: Array[Dictionary] = MapGenerator.build_resource_layout(definition)
		var expected_counts: Dictionary = MapBiomeProfile.expected_counts(definition)
		assert_eq(layout.size(), MapResourceLayout.expected_total(expected_counts), "seed %d node total" % seed_value)
		var counts: Dictionary = {}
		var wood_near_spawn: Array[int] = [0, 0]
		var sheep_near_spawn: Array[int] = [0, 0]
		var positions: Array[Vector2] = []
		var tree_flags: Array[bool] = []
		var tree_positions: Array[Vector2] = []
		var tile_positions: Array[Vector2] = []
		var gold_total: int = 0
		var stone_total: int = 0
		for entry: Dictionary in layout:
			var kind: StringName = entry["kind"] as StringName
			counts[kind] = int(counts.get(kind, 0)) + 1
			var pos: Vector2 = entry["pos"] as Vector2
			positions.append(pos)
			tree_flags.append(kind == &"tree" or kind == &"wood")
			assert_true(definition.playable_bounds.grow(0.01).has_point(pos), "seed %d node %s in bounds" % [seed_value, String(kind)])
			if kind == &"fish":
				assert_true(TerrainShape.is_lake(definition, pos.x, pos.y), "seed %d fish in lake" % seed_value)
			else:
				assert_false(TerrainShape.is_water(definition, pos.x, pos.y), "seed %d %s dry" % [seed_value, String(kind)])
			if kind == &"tree":
				tree_positions.append(pos)
				tile_positions.append(pos)
			elif kind == &"wood":
				tile_positions.append(pos)
				for spawn_index: int in range(2):
					if pos.distance_to(spawn_points[spawn_index]) <= _home_limit(definition, spawn_points[spawn_index]) + 0.5:
						wood_near_spawn[spawn_index] += 1
			elif kind == &"sheep":
				for spawn_index: int in range(2):
					if pos.distance_to(spawn_points[spawn_index]) <= _home_limit(definition, spawn_points[spawn_index]) + 0.5:
						sheep_near_spawn[spawn_index] += 1
			elif kind == &"gold":
				gold_total += int(entry["amount"])
			elif kind == &"stone":
				stone_total += int(entry["amount"])
		for expected_kind: StringName in expected_counts.keys():
			assert_eq(int(counts.get(expected_kind, 0)), int(expected_counts[expected_kind]), "seed %d count %s" % [seed_value, String(expected_kind)])
		assert_true(wood_near_spawn[0] >= MapBiomeProfile.WOOD_STACKS_PER_PLAYER and wood_near_spawn[1] >= MapBiomeProfile.WOOD_STACKS_PER_PLAYER, "seed %d >= 2 wood stacks near each spawn" % seed_value)
		assert_true(sheep_near_spawn[0] >= MapBiomeProfile.SHEEP_PER_PLAYER and sheep_near_spawn[1] >= MapBiomeProfile.SHEEP_PER_PLAYER, "seed %d 8 sheep near each spawn" % seed_value)
		var gold_bounds: Vector2i = MapBiomeProfile.gold_stock_bounds(definition)
		var stone_bounds: Vector2i = MapBiomeProfile.stone_stock_bounds(definition)
		assert_true(gold_total >= gold_bounds.x and gold_total <= gold_bounds.y, "seed %d finite gold stock" % seed_value)
		assert_true(stone_total >= stone_bounds.x and stone_total <= stone_bounds.y, "seed %d finite stone stock" % seed_value)
		assert_true(stone_total < gold_total, "seed %d stone scarcer than gold" % seed_value)
		# Trees occupy 1x1 tiles (adjacent cells are one 1.1 m tile apart); every
		# other node pair (and every tree/non-tree pair) keeps 2.0 m spacing.
		var minimum_spacing: float = INF
		var minimum_tree_spacing: float = INF
		for i: int in range(positions.size()):
			for j: int in range(i + 1, positions.size()):
				var spacing: float = positions[i].distance_to(positions[j])
				if tree_flags[i] and tree_flags[j]:
					minimum_tree_spacing = minf(minimum_tree_spacing, spacing)
				else:
					minimum_spacing = minf(minimum_spacing, spacing)
		assert_greater(minimum_spacing, MapResourceLayout.NODE_SPACING - 0.02, "seed %d non-tree node spacing" % seed_value)
		assert_greater(minimum_tree_spacing, MapResourceLayout.TREE_SPACING - 0.02, "seed %d tree cell spacing >= 1.1 m" % seed_value)
		assert_eq(tree_positions.size(), int(expected_counts.get(&"tree", 0)), "seed %d tree count matches budget" % seed_value)
		var tree_cells: Dictionary = {}
		for tree_pos: Vector2 in tile_positions:
			var cell: Vector2i = MapBiomeProfile.tile_cell(tree_pos)
			assert_true(tree_pos.distance_to(MapBiomeProfile.tile_center(cell)) <= 0.001, "seed %d tree sits on a 1x1 tile cell centre" % seed_value)
			assert_false(tree_cells.has(cell), "seed %d tree tile cell %s is unique" % [seed_value, str(cell)])
			tree_cells[cell] = true


func test_authored_test_valley_matches_seed_317_and_terrain_depths() -> void:
	var authored: MapDefinition = load(MAP_PATH) as MapDefinition
	assert_not_null(authored)
	if authored == null:
		return
	var generated: MapDefinition = MapGenerator.create_definition(317)
	assert_eq(authored.validate(), PackedStringArray())
	for field: StringName in [
		&"spawn_position", &"opposing_spawn", &"water_center", &"water_radius",
		&"river_points", &"river_width", &"ford_points", &"ridge_centers",
		&"ridge_radius", &"ridge_height", &"pass_points", &"forest_centers",
		&"forest_radii", &"forest_themes", &"terrain_seed", &"biome",
		&"mountain_centers", &"mountain_radii", &"mountain_heights",
		&"hill_centers", &"hill_radii", &"hill_heights",
	]:
		if field in [&"water_radius", &"river_width", &"ridge_radius", &"ridge_height"]:
			assert_almost_eq(float(authored.get(field)), float(generated.get(field)), 0.001, "authored matches seed 317 %s" % String(field))
		elif field in [&"mountain_radii", &"mountain_heights", &"hill_radii", &"hill_heights"]:
			var authored_values: PackedFloat32Array = authored.get(field) as PackedFloat32Array
			var generated_values: PackedFloat32Array = generated.get(field) as PackedFloat32Array
			assert_eq(authored_values.size(), generated_values.size(), "authored matches seed 317 %s count" % String(field))
			for value_index: int in range(mini(authored_values.size(), generated_values.size())):
				assert_almost_eq(authored_values[value_index], generated_values[value_index], 0.0005, "authored matches seed 317 %s[%d]" % [String(field), value_index])
		elif field in [&"mountain_centers", &"hill_centers"]:
			var authored_centers: PackedVector2Array = authored.get(field) as PackedVector2Array
			var generated_centers: PackedVector2Array = generated.get(field) as PackedVector2Array
			assert_eq(authored_centers.size(), generated_centers.size(), "authored matches seed 317 %s count" % String(field))
			for center_index: int in range(mini(authored_centers.size(), generated_centers.size())):
				assert_almost_eq(authored_centers[center_index].x, generated_centers[center_index].x, 0.0005, "authored matches seed 317 %s[%d].x" % [String(field), center_index])
				assert_almost_eq(authored_centers[center_index].y, generated_centers[center_index].y, 0.0005, "authored matches seed 317 %s[%d].y" % [String(field), center_index])
		else:
			assert_eq(authored.get(field), generated.get(field), "authored matches seed 317 %s" % String(field))
	var authored_layout: Array[Dictionary] = MapGenerator.build_resource_layout(authored)
	var generated_layout: Array[Dictionary] = MapGenerator.build_resource_layout(generated)
	assert_eq(authored_layout.size(), generated_layout.size())
	for index: int in range(authored_layout.size()):
		assert_eq(authored_layout[index]["kind"], generated_layout[index]["kind"], "layout kind %d" % index)
		assert_almost_eq((authored_layout[index]["pos"] as Vector2).x, (generated_layout[index]["pos"] as Vector2).x, 0.001)
		assert_almost_eq((authored_layout[index]["pos"] as Vector2).y, (generated_layout[index]["pos"] as Vector2).y, 0.001)
	var center: Vector2 = authored.water_center
	var lake_bed: float = TerrainShape.height_at(authored, center.x, center.y)
	assert_less_equal(lake_bed, authored.water_level - authored.water_depth + 0.01, "lake center reaches basin depth")
	assert_less_equal(lake_bed, authored.water_level - 0.5, "lake center clearly below water surface")
	var ford: Vector2 = authored.ford_points[0]
	var ford_height: float = TerrainShape.height_at(authored, ford.x, ford.y)
	assert_almost_eq(ford_height, authored.water_level - 0.10, 0.06, "ford bed sits at shallow level")
	var deepest_river: float = INF
	for index: int in range(authored.river_points.size() - 1):
		var a: Vector2 = authored.river_points[index]
		var b: Vector2 = authored.river_points[index + 1]
		for step: int in range(1, 20):
			var point: Vector2 = a.lerp(b, float(step) / 20.0)
			if _near_ford(authored, point):
				continue
			deepest_river = minf(deepest_river, TerrainShape.height_at(authored, point.x, point.y))
	assert_less_equal(deepest_river, authored.water_level - authored.river_depth + 0.15, "river channel reaches river bed")
	assert_true(ford_height > deepest_river + 0.15, "ford bed stays above deep river bed")


func _home_limit(definition: MapDefinition, spawn: Vector2) -> float:
	return MapBiomeProfile.spawn_home_limit(definition, spawn)


func designated_mid_index(definition: MapDefinition) -> int:
	return maxi(definition.river_points.size() / 2 - 1, 0)


func _edge_distance(rect: Rect2, point: Vector2) -> float:
	return minf(
		minf(absf(point.x - rect.position.x), absf(point.x - rect.end.x)),
		minf(absf(point.y - rect.position.y), absf(point.y - rect.end.y))
	)


func _near_ford(definition: MapDefinition, point: Vector2) -> bool:
	for ford: Vector2 in definition.ford_points:
		if point.distance_to(ford) <= definition.ford_radius + 0.6:
			return true
	return false


func _has_error_containing(errors: PackedStringArray, fragment: String) -> bool:
	for message: String in errors:
		if message.to_lower().contains(fragment.to_lower()):
			return true
	return false
