extends "res://tests/framework/test_case.gd"
## Forest zone and choppable-tree layout tests across generated seeds plus the
## decorative TestValleyMap Forests container contract.

const SEEDS: Array[int] = [
	1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16,
	17, 18, 19, 20, 21, 22, 23, 24, 317, 9001,
]
const MAP_PATH: String = "res://data/maps/test_valley.tres"
const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"


func test_forest_zones_and_choppable_trees_across_seeds() -> void:
	assert_true(SEEDS.size() >= 24)
	for seed_value: int in SEEDS:
		var definition: MapDefinition = MapGenerator.create_definition(seed_value)
		assert_true(definition.validate().is_empty(), "seed %d validates: %s" % [seed_value, str(definition.validate())])
		var profile: Dictionary = MapBiomeProfile.tree_profile(definition.biome, definition.map_type_id)
		var expected_zones: int = MapBiomeProfile.zones_per_player(profile) * definition.get_spawn_count()
		var zones: Array[Dictionary] = MapGenerator.get_forest_zones(definition)
		assert_eq(zones.size(), expected_zones, "seed %d biome %s has %d forest zones" % [seed_value, String(definition.biome), expected_zones])
		var bounds: Rect2 = definition.playable_bounds
		for index: int in range(zones.size()):
			var zone: Dictionary = zones[index]
			assert_true(zone.has("center") and zone.has("radius"), "zone dict has center/radius")
			var center: Vector2 = zone["center"] as Vector2
			var radius: float = float(zone["radius"])
			assert_true(bounds.has_point(center), "seed %d zone %d center in bounds" % [seed_value, index])
			assert_true(radius >= 5.0 and radius <= 7.8, "seed %d zone radius %.2f valid for expanded compact open-field forests" % [seed_value, radius])
			for other_index: int in range(index + 1, zones.size()):
				var other: Dictionary = zones[other_index]
				var other_center: Vector2 = other["center"] as Vector2
				var other_radius: float = float(other["radius"])
				assert_greater(
					center.distance_to(other_center), maxf(7.8, radius + other_radius) - 0.05,
					"seed %d zones %d/%d non-overlapping" % [seed_value, index, other_index]
				)
		var layout: Array[Dictionary] = MapGenerator.build_resource_layout(definition)
		var expected_counts: Dictionary = MapBiomeProfile.expected_counts(definition)
		assert_eq(layout.size(), MapResourceLayout.expected_total(expected_counts), "seed %d matches expected total" % seed_value)
		var counts: Dictionary = {}
		var trees_by_zone: Array = []
		for _zone_index: int in range(expected_zones):
			trees_by_zone.append([])
		var species_map: Dictionary = {}
		var positions: Array[Vector2] = []
		var tree_positions: Array[Vector2] = []
		var wood_positions: Array[Vector2] = []
		for entry: Dictionary in layout:
			var kind: StringName = entry["kind"] as StringName
			counts[kind] = int(counts.get(kind, 0)) + 1
			var pos: Vector2 = entry["pos"] as Vector2
			positions.append(pos)
			if kind == &"tree":
				var variant: StringName = entry.get("variant", &"") as StringName
				assert_true(MapGenerator.SPECIES_ORDER.has(variant), "seed %d tree species %s" % [seed_value, String(variant)])
				species_map[variant] = true
				var amount_range: Vector2i = MapGenerator.SPECIES_AMOUNTS[variant] as Vector2i
				var amount: int = int(entry.get("amount", 0))
				assert_true(amount >= amount_range.x and amount <= amount_range.y, "seed %d %s amount range" % [seed_value, String(variant)])
				assert_true(bounds.has_point(pos), "seed %d tree in bounds" % seed_value)
				assert_false(TerrainShape.is_water(definition, pos.x, pos.y, 0.0), "seed %d tree dry" % seed_value)
				tree_positions.append(pos)
				var best_zone: int = -1
				var best_distance: float = INF
				for zone_index: int in range(zones.size()):
					var zc: Vector2 = zones[zone_index]["center"] as Vector2
					var zr: float = float(zones[zone_index]["radius"])
					var distance: float = pos.distance_to(zc)
					if distance <= zr + 0.001 and distance < best_distance:
						best_distance = distance
						best_zone = zone_index
				if best_zone >= 0:
					(trees_by_zone[best_zone] as Array).append(variant)
					# The whole 1.1 x 1.1 m footprint cell sits inside its forest zone.
					var zone_center: Vector2 = zones[best_zone]["center"] as Vector2
					var zone_radius: float = float(zones[best_zone]["radius"])
					for corner: Vector2 in MapTreeLayout.tree_cell_corners(pos):
						assert_less_equal(corner.distance_to(zone_center), zone_radius + 0.001, "seed %d zone %d tree footprint cell inside zone disc" % [seed_value, best_zone])
			elif kind == &"wood":
				wood_positions.append(pos)
				assert_false(TerrainShape.is_water(definition, pos.x, pos.y, 0.0), "seed %d wood dry" % seed_value)
		for expected_kind: StringName in expected_counts.keys():
			assert_eq(int(counts.get(expected_kind, 0)), int(expected_counts[expected_kind]), "seed %d count %s" % [seed_value, String(expected_kind)])
		assert_true(species_map.size() >= 2, "seed %d uses >= 2 species map-wide" % seed_value)
		var zone_tree_total: int = 0
		for zone_index: int in range(trees_by_zone.size()):
			var zone_variants: Array = trees_by_zone[zone_index] as Array
			zone_tree_total += zone_variants.size()
			var per_zone_budget: int = int(profile.get("trees_per_zone", MapGenerator.TREES_PER_ZONE))
			assert_eq(zone_variants.size(), per_zone_budget, "seed %d %s zone %d has %d choppable trees" % [seed_value, String(definition.biome), zone_index, per_zone_budget])
			var distinct: Dictionary = {}
			for variant: Variant in zone_variants:
				distinct[variant] = true
			assert_true(distinct.size() >= 2, "seed %d zone %d has >= 2 species" % [seed_value, zone_index])
		var per_player_outside: int = int(profile["stragglers"])
		for clump_size: Variant in (profile["extra_clumps"] as Array):
			per_player_outside += int(clump_size)
		assert_eq(int(counts.get(&"tree", 0)) - zone_tree_total, per_player_outside * definition.get_spawn_count(), "seed %d stragglers + scattered clumps match biome profile" % seed_value)
		# Every tree owns one unique 1x1 tile cell (MapBiomeProfile.TILE_SIZE
		# 1.1 m): adjacent trees sit one tile apart; non-tree node pairs and
		# tree/non-tree pairs keep 2.0 m spacing.
		var tree_flags: Array[bool] = []
		for entry: Dictionary in layout:
			tree_flags.append((entry["kind"] as StringName) == &"tree" or (entry["kind"] as StringName) == &"wood")
		var minimum_spacing: float = INF
		var minimum_tree_spacing: float = INF
		for i: int in range(positions.size()):
			for j: int in range(i + 1, positions.size()):
				var spacing: float = positions[i].distance_to(positions[j])
				if tree_flags[i] and tree_flags[j]:
					minimum_tree_spacing = minf(minimum_tree_spacing, spacing)
				else:
					minimum_spacing = minf(minimum_spacing, spacing)
		assert_greater(minimum_spacing, 1.98, "seed %d non-tree node spacing >= 2.0" % seed_value)
		assert_greater(minimum_tree_spacing, MapBiomeProfile.TILE_SIZE - 0.02, "seed %d tree spacing >= one 1x1 tile (1.1 m)" % seed_value)
		var tree_cells: Dictionary = {}
		for tree_pos: Vector2 in tree_positions + wood_positions:
			var cell: Vector2i = MapBiomeProfile.tile_cell(tree_pos)
			assert_true(tree_pos.distance_to(MapBiomeProfile.tile_center(cell)) <= 0.001, "seed %d tree sits on a 1x1 tile cell centre" % seed_value)
			assert_false(tree_cells.has(cell), "seed %d tree tile cell %s is unique (no shared 1x1 footprint)" % [seed_value, str(cell)])
			tree_cells[cell] = true
			for corner: Vector2 in MapTreeLayout.tree_cell_corners(tree_pos):
				assert_true(bounds.grow(-0.9).has_point(corner), "seed %d tree footprint cell stays inside playable bounds" % seed_value)
				assert_false(TerrainShape.is_water(definition, corner.x, corner.y, 0.0), "seed %d tree footprint cell dry" % seed_value)
		var layout_again: Array[Dictionary] = MapGenerator.build_resource_layout(definition)
		assert_eq(layout_again.size(), layout.size(), "seed %d deterministic layout size" % seed_value)
		for index: int in range(layout.size()):
			assert_eq(layout_again[index]["kind"], layout[index]["kind"], "seed %d deterministic kind" % seed_value)
			assert_almost_eq((layout_again[index]["pos"] as Vector2).x, (layout[index]["pos"] as Vector2).x, 0.0001)
			assert_almost_eq((layout_again[index]["pos"] as Vector2).y, (layout[index]["pos"] as Vector2).y, 0.0001)
			assert_eq(layout_again[index]["amount"], layout[index]["amount"], "seed %d deterministic amount" % seed_value)


func test_test_valley_forests_container_decorates_without_collisions() -> void:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	assert_not_null(scene)
	if scene == null:
		return
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	assert_not_null(map)
	if map == null:
		return
	add_root_node(map)
	await get_scene_tree().process_frame
	var definition: MapDefinition = map.get_definition()
	assert_not_null(definition)
	if definition == null:
		return
	assert_eq(definition.biome, &"meadow", "authored map keeps meadow biome")
	var expected_zones: int = MapBiomeProfile.zones_per_player(MapBiomeProfile.tree_profile(definition.biome, definition.map_type_id)) * definition.get_spawn_count()
	var forests: Node3D = map.get_node_or_null("Forests") as Node3D
	assert_not_null(forests, "Forests container exists")
	if forests == null:
		return
	assert_true(bool(forests.get_meta("presentation_only", false)), "Forests is presentation-only")
	assert_eq(int(forests.get_meta("zone_count", 0)), expected_zones, "all decorated forest zones present")
	var choppables: Array[Vector2] = []
	for entry: Dictionary in MapGenerator.build_resource_layout(definition):
		if (entry["kind"] as StringName) == &"tree":
			choppables.append(entry["pos"] as Vector2)
	var zone_metas: Array[Dictionary] = _zones_of(forests)
	assert_eq(zone_metas.size(), expected_zones, "one Forest_* zone node per zone")
	var total_deco: int = 0
	for zone_data: Dictionary in zone_metas:
		var zone_root: Node3D = zone_data["node"] as Node3D
		var zone_center: Vector2 = zone_data["center"] as Vector2
		var decorative: int = int(zone_root.get_meta("decorative_tree_count", 0))
		assert_true(decorative >= 0 and zone_root.get_child_count() > 0, "zone %s is decorated (got %d decorative trees)" % [String(zone_root.name), decorative])
		total_deco += decorative
		assert_false(zone_center == Vector2.INF, "zone center meta present")
		for child: Node in zone_root.get_children():
			assert_false(child is CollisionObject3D, "decorative forest child has no collision")
		for node: Node in zone_root.find_children("DecoTree_*", "Node3D", true, false):
			var world_xz: Variant = node.get_meta("world_xz", null)
			if world_xz is Vector2:
				for choppable: Vector2 in choppables:
					assert_greater((world_xz as Vector2).distance_to(choppable), 1.4, "decorative tree clears choppables")
	assert_true(int(forests.get_meta("tree_count", 0)) >= total_deco, "container aggregates decorative tree count")
	var nav_region: NavigationRegion3D = map.get_navigation_region()
	assert_not_null(nav_region)
	if nav_region != null:
		var nav_sources: int = 0
		for child: Node in forests.find_children("*", "NavigationSource3D", true, false):
			nav_sources += 1
		assert_eq(nav_sources, 0, "Forests adds no navigation sources")
	map.rebuild_for_definition(definition)
	await get_scene_tree().process_frame
	var forests_after: Array[Node] = []
	for child: Node in map.get_children():
		if child.name.begins_with("Forests"):
			forests_after.append(child)
	assert_eq(forests_after.size(), 1, "rebuild does not duplicate Forests container")


func _zones_of(forests: Node3D) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var index: int = 0
	while true:
		var zone: Node3D = forests.get_node_or_null("Forest_%d" % index) as Node3D
		if zone == null:
			break
		result.append({
			"node": zone,
			"center": zone.get_meta("center", Vector2.INF),
		})
		index += 1
	return result
