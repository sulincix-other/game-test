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
		var zones: Array[Dictionary] = MapGenerator.get_forest_zones(definition)
		assert_eq(zones.size(), 3, "seed %d has 3 forest zones" % seed_value)
		var bounds: Rect2 = definition.playable_bounds
		for index: int in range(zones.size()):
			var zone: Dictionary = zones[index]
			assert_true(zone.has("center") and zone.has("radius"), "zone dict has center/radius")
			var center: Vector2 = zone["center"] as Vector2
			var radius: float = float(zone["radius"])
			assert_true(bounds.has_point(center), "seed %d zone %d center in bounds" % [seed_value, index])
			assert_true(radius >= 3.5 and radius <= 5.5, "seed %d zone radius %.2f valid for compact open-field forests" % [seed_value, radius])
			for other_index: int in range(index + 1, zones.size()):
				var other: Dictionary = zones[other_index]
				var other_center: Vector2 = other["center"] as Vector2
				var other_radius: float = float(other["radius"])
				assert_greater(
					center.distance_to(other_center), maxf(9.0, radius + other_radius) - 0.05,
					"seed %d zones %d/%d non-overlapping" % [seed_value, index, other_index]
				)
		var layout: Array[Dictionary] = MapGenerator.build_resource_layout(definition)
		assert_eq(layout.size(), MapGenerator.NODE_TOTAL, "seed %d has 55 nodes" % seed_value)
		var counts: Dictionary = {}
		var trees_by_zone: Array = [[], [], []]
		var species_map: Dictionary = {}
		var positions: Array[Vector2] = []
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
				var best_zone: int = -1
				var best_distance: float = INF
				for zone_index: int in range(zones.size()):
					var zc: Vector2 = zones[zone_index]["center"] as Vector2
					var zr: float = float(zones[zone_index]["radius"])
					var distance: float = pos.distance_to(zc)
					if distance <= zr + 0.001 and distance < best_distance:
						best_distance = distance
						best_zone = zone_index
				assert_true(best_zone >= 0, "seed %d tree inside a zone radius" % seed_value)
				if best_zone >= 0:
					(trees_by_zone[best_zone] as Array).append(variant)
			elif kind == &"wood":
				wood_positions.append(pos)
				assert_false(TerrainShape.is_water(definition, pos.x, pos.y, 0.0), "seed %d wood dry" % seed_value)
		var expected_counts: Dictionary = {
			&"tree": 24, &"wood": 4, &"stone": 4, &"gold": 4, &"berry": 4,
			&"sheep": 6, &"deer": 4, &"boar": 2, &"fish": 3,
		}
		for expected_kind: StringName in expected_counts.keys():
			assert_eq(int(counts.get(expected_kind, 0)), int(expected_counts[expected_kind]), "seed %d count %s" % [seed_value, String(expected_kind)])
		assert_true(species_map.size() >= 3, "seed %d uses >= 3 species map-wide" % seed_value)
		for zone_index: int in range(trees_by_zone.size()):
			var zone_variants: Array = trees_by_zone[zone_index] as Array
			assert_eq(zone_variants.size(), MapGenerator.TREES_PER_ZONE, "seed %d zone %d has 8 choppable trees" % [seed_value, zone_index])
			var distinct: Dictionary = {}
			for variant: Variant in zone_variants:
				distinct[variant] = true
			assert_true(distinct.size() >= 2, "seed %d zone %d has >= 2 species" % [seed_value, zone_index])
		var minimum_spacing: float = INF
		for i: int in range(positions.size()):
			for j: int in range(i + 1, positions.size()):
				minimum_spacing = minf(minimum_spacing, positions[i].distance_to(positions[j]))
		assert_greater(minimum_spacing, 2.15, "seed %d node spacing >= 2.2" % seed_value)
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
	var forests: Node3D = map.get_node_or_null("Forests") as Node3D
	assert_not_null(forests, "Forests container exists")
	if forests == null:
		return
	assert_true(bool(forests.get_meta("presentation_only", false)), "Forests is presentation-only")
	assert_eq(int(forests.get_meta("zone_count", 0)), 3, "three decorated forest zones")
	var choppables: Array[Vector2] = []
	for entry: Dictionary in MapGenerator.build_resource_layout(definition):
		if (entry["kind"] as StringName) == &"tree":
			choppables.append(entry["pos"] as Vector2)
	var zone_metas: Array[Dictionary] = _zones_of(forests)
	assert_eq(zone_metas.size(), 3, "three Forest_* zone nodes")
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
