extends "res://tests/framework/test_case.gd"
## Unit tests for generated mountains & hills (MAP-FINISH Part 3):
## every archetype/size populates peaks and gentle hills, keeps the
## terrain-features clearances, stays fair, leaves buildable/open ground and
## every land spawn can still walk to the centre, resources and other bases.

const ARCHETYPES: Array[StringName] = [&"mainland", &"ponds", &"island", &"sea", &"oasis"]
const LAND_ARCHETYPES: Array[StringName] = [&"mainland", &"ponds", &"island", &"oasis"]
const SIZES: Array[StringName] = [&"duel", &"four", &"six", &"eight", &"huge"]
const VALLEY_PATH: String = "res://data/maps/test_valley.tres"
## Mirrored mountain counts per archetype/size: [min, max].
const MOUNTAIN_RANGE: Dictionary = {
	&"mainland": {&"duel": [2, 4], &"four": [4, 6], &"six": [6, 8], &"eight": [8, 10], &"huge": [10, 12]},
	&"ponds": {&"duel": [2, 4], &"four": [4, 6], &"six": [6, 8], &"eight": [8, 10], &"huge": [10, 12]},
	&"island": {&"duel": [2, 4], &"four": [2, 6], &"six": [2, 8], &"eight": [4, 10], &"huge": [8, 12]},
	&"oasis": {&"duel": [2, 2], &"four": [2, 4], &"six": [4, 6], &"eight": [6, 8], &"huge": [8, 10]},
}


static var _generate_cache: Dictionary = {}


func _generate(type_id: StringName, size_id: StringName, seed_value: int, players: int = 0) -> MapDefinition:
	var count: int = MapSizePreset.get_capacity(size_id) if players <= 0 else players
	var key: String = "%s|%s|%d|%d" % [String(type_id), String(size_id), seed_value, count]
	if not _generate_cache.has(key):
		_generate_cache[key] = MapGenerator.generate_for_match(seed_value, size_id, count, null, type_id)
	return _generate_cache[key] as MapDefinition


func _map_center(definition: MapDefinition) -> Vector2:
	return definition.playable_bounds.position + definition.playable_bounds.size * 0.5


func _min_feature_rise(definition: MapDefinition) -> Vector2:
	var copy: MapDefinition = definition.duplicate(true)
	MapMountainLayout.clear(copy)
	var peak_min: float = INF
	var hill_min: float = INF
	for index: int in range(TerrainShape.mountain_count(definition)):
		var c: Vector2 = definition.mountain_centers[index]
		var rise: float = (TerrainShape.height_at(definition, c.x, c.y) - TerrainShape.height_at(copy, c.x, c.y)) / definition.mountain_heights[index]
		peak_min = minf(peak_min, rise)
	for index: int in range(TerrainShape.hill_count(definition)):
		var c: Vector2 = definition.hill_centers[index]
		var rise: float = (TerrainShape.height_at(definition, c.x, c.y) - TerrainShape.height_at(copy, c.x, c.y)) / definition.hill_heights[index]
		hill_min = minf(hill_min, rise)
	return Vector2(peak_min, hill_min)


func test_archetype_size_matrix_populates_valid_mountains_and_hills() -> void:
	for type_id: StringName in ARCHETYPES:
		for size_id: StringName in SIZES:
			var definition: MapDefinition = _generate(type_id, size_id, 317)
			var label: String = "%s/%s" % [String(type_id), String(size_id)]
			assert_eq(MapGenerator.validate_multiplayer_definition(definition), PackedStringArray(), "%s validates" % label)
			var m_count: int = TerrainShape.mountain_count(definition)
			var h_count: int = TerrainShape.hill_count(definition)
			assert_true(m_count > 0 and h_count > 0, "%s has mountains (%d) and hills (%d)" % [label, m_count, h_count])
			assert_eq(definition.mountain_centers.size(), m_count, "%s mountain arrays parallel" % label)
			assert_eq(definition.mountain_radii.size(), m_count, "%s mountain radii parallel" % label)
			assert_eq(definition.mountain_heights.size(), m_count, "%s mountain heights parallel" % label)
			assert_eq(definition.hill_centers.size(), h_count, "%s hill arrays parallel" % label)
			assert_eq(definition.hill_radii.size(), h_count, "%s hill radii parallel" % label)
			assert_eq(definition.hill_heights.size(), h_count, "%s hill heights parallel" % label)
			var players: int = definition.get_spawn_count()
			if type_id == &"sea":
				assert_true(m_count == players or m_count == players + 1, "%s sea peaks = spawn islands (+ central) got %d" % [label, m_count])
				assert_eq(h_count, players, "%s sea hills = one per spawn island" % label)
			else:
				var bounds: Array = (MOUNTAIN_RANGE[type_id] as Dictionary)[size_id] as Array
				assert_true(m_count >= int(bounds[0]) and m_count <= int(bounds[1]), "%s mountains %d within %s" % [label, m_count, str(bounds)])
				assert_true(m_count % 2 == 0, "%s mountains are mirrored pairs" % label)
				assert_true(h_count >= 1 and h_count <= 8, "%s hills 1..8 got %d" % [label, h_count])
			var max_height: float = 0.0
			for index: int in range(m_count):
				var center: Vector2 = definition.mountain_centers[index]
				var radius: float = definition.mountain_radii[index]
				var height: float = definition.mountain_heights[index]
				max_height = maxf(max_height, height)
				assert_true(radius >= MapDefinition.MIN_MOUNTAIN_RADIUS and radius <= MapDefinition.MAX_MOUNTAIN_RADIUS, "%s peak %d radius %.2f" % [label, index, radius])
				assert_true(height >= MapDefinition.MIN_MOUNTAIN_HEIGHT and height <= MapDefinition.MAX_MOUNTAIN_HEIGHT, "%s peak %d height %.2f" % [label, index, height])
				assert_true(definition.playable_bounds.grow(-TerrainShape.mountain_core_radius(definition, index)).has_point(center), "%s peak %d core inside bounds" % [label, index])
				assert_false(TerrainShape.is_water(definition, center.x, center.y, 0.0), "%s peak %d centre dry" % [label, index])
				assert_false(TerrainShape.is_ford(definition, center.x, center.y), "%s peak %d not on ford" % [label, index])
				assert_true(TerrainShape.is_terrain_blocked(definition, center.x, center.y), "%s peak %d centre impassable" % [label, index])
				var ratio: float = height / radius
				if type_id == &"sea":
					assert_true(ratio <= 2.45, "%s sea crag %d ratio %.2f <= 2.45" % [label, index, ratio])
				else:
					assert_true(ratio >= 0.75 and ratio <= 1.30, "%s peak %d h/r %.2f within 0.75..1.30" % [label, index, ratio])
			if type_id == &"sea":
				assert_true(max_height <= 5.9 and max_height >= 3.5, "%s sea crags below snow line got %.2f" % [label, max_height])
			else:
				assert_true(max_height >= 6.0, "%s tallest peak has a snow cap (h >= 6) got %.2f" % [label, max_height])
			for first: int in range(m_count):
				for second: int in range(first + 1, m_count):
					var need: float = TerrainShape.mountain_core_radius(definition, first) + TerrainShape.mountain_core_radius(definition, second) + 0.5
					assert_true(definition.mountain_centers[first].distance_to(definition.mountain_centers[second]) >= need, "%s peaks %d/%d cores do not overlap" % [label, first, second])
			for index: int in range(h_count):
				var center: Vector2 = definition.hill_centers[index]
				var radius: float = definition.hill_radii[index]
				var height: float = definition.hill_heights[index]
				assert_true(height / radius <= 0.22 + 0.0001, "%s hill %d h/r %.3f <= 0.22" % [label, index, height / radius])
				if type_id == &"sea":
					assert_true(radius >= 2.5 and radius <= 5.0 and height >= 0.25 and height <= 1.0, "%s sea hill %d compact" % [label, index])
				else:
					assert_true(radius >= 3.0 and radius <= 10.0, "%s hill %d radius %.2f within 3..10" % [label, index, radius])
					assert_true(height >= 0.8 - 0.0001 and height <= 1.8 + 0.0001, "%s hill %d height %.2f within 0.8..1.8" % [label, index, height])
				assert_false(TerrainShape.is_water(definition, center.x, center.y, 0.0), "%s hill %d centre dry" % [label, index])
				assert_false(MapOpenness.is_hard_blocked(definition, center), "%s hill %d ground walkable" % [label, index])
			for first: int in range(h_count):
				for second: int in range(first + 1, h_count):
					var gap: float = definition.hill_centers[first].distance_to(definition.hill_centers[second]) - definition.hill_radii[first] - definition.hill_radii[second]
					assert_true(gap >= 1.0, "%s hills %d/%d separated (gap %.2f)" % [label, first, second, gap])
			var rises: Vector2 = _min_feature_rise(definition)
			var peak_floor: float = 0.14 if type_id == &"sea" else (0.30 if type_id == &"island" else 0.50)
			var hill_floor: float = 0.0 if type_id == &"sea" else (0.25 if type_id == &"island" else 0.75)
			assert_true(rises.x >= peak_floor, "%s peak rise ratio %.2f >= %.2f" % [label, rises.x, peak_floor])
			assert_true(rises.y >= hill_floor, "%s hill rise ratio %.2f >= %.2f" % [label, rises.y, hill_floor])


func test_clearances_against_spawns_water_forests_ridges_passes_and_bounds() -> void:
	for type_id: StringName in ARCHETYPES:
		for size_id: StringName in [&"duel", &"four"]:
			for seed_value: int in [317]:
				var definition: MapDefinition = _generate(type_id, size_id, seed_value)
				var label: String = "%s/%s/s%d" % [String(type_id), String(size_id), seed_value]
				var bounds: Rect2 = definition.playable_bounds
				var m_count: int = TerrainShape.mountain_count(definition)
				for index: int in range(m_count):
					var center: Vector2 = definition.mountain_centers[index]
					var radius: float = definition.mountain_radii[index]
					var core: float = TerrainShape.mountain_core_radius(definition, index)
					var footprint: float = radius * 1.11
					for spawn_index: int in range(definition.get_spawn_count()):
						var spawn: Vector2 = definition.get_spawn_xz(spawn_index)
						var spawn_min: float = core + 9.8 if spawn_index == 0 else core + 7.0
						if type_id == &"sea":
							spawn_min = core + 6.2
						assert_true(center.distance_to(spawn) >= spawn_min - 0.01, "%s peak %d clears spawn %d (%.1f >= %.1f)" % [label, index, spawn_index, center.distance_to(spawn), spawn_min])
					if definition.water_radius > 0.0:
						assert_true(center.distance_to(definition.water_center) >= definition.water_radius * 1.12 + footprint + 4.5, "%s peak %d clears lake bank/shoulder" % [label, index])
					for pond_index: int in range(definition.extra_water_centers.size()):
						assert_true(center.distance_to(definition.extra_water_centers[pond_index]) >= definition.extra_water_radii[pond_index] * 1.12 + footprint + 2.5, "%s peak %d clears pond %d" % [label, index, pond_index])
					if definition.river_points.size() >= 2:
						assert_true(TerrainShape.river_distance(definition, center.x, center.y) >= definition.river_width * 0.5 + footprint + 4.5, "%s peak %d clears river bank" % [label, index])
					assert_false(TerrainShape.is_river(definition, center.x, center.y, footprint + 0.5), "%s peak %d footprint dry of river" % [label, index])
					if type_id == &"sea":
						assert_true(TerrainShape.is_land(definition, center.x, center.y, 0.5), "%s peak %d sits on island land" % [label, index])
						assert_true(MapMountainLayout._best_inland_depth(definition, center) >= radius * 1.11 + 0.15, "%s peak %d footprint inside safe island circle" % [label, index])
					elif definition.has_ocean():
						assert_true(TerrainShape.is_land(definition, center.x, center.y, 0.5), "%s peak %d sits on shared island land" % [label, index])
					else:
						assert_false(TerrainShape.is_water(definition, center.x, center.y, -(footprint + 0.5)), "%s peak %d footprint clear of still water" % [label, index])
					for ford: Vector2 in definition.ford_points:
						assert_true(center.distance_to(ford) >= definition.ford_radius + footprint + 3.0, "%s peak %d clears ford" % [label, index])
					for forest_index: int in range(definition.forest_centers.size()):
						assert_true(center.distance_to(definition.forest_centers[forest_index]) >= footprint + 0.5, "%s peak %d outside forest %d canopy" % [label, index, forest_index])
					for ridge: Vector2 in definition.ridge_centers:
						assert_true(center.distance_to(ridge) >= definition.ridge_radius + core + 0.5, "%s peak %d clears ridge" % [label, index])
					for pass_index: int in range(definition.pass_points.size()):
						assert_true(center.distance_to(definition.pass_points[pass_index]) >= footprint + 3.0, "%s peak %d keeps ridge pass %d open" % [label, index, pass_index])
				var h_count: int = TerrainShape.hill_count(definition)
				for index: int in range(h_count):
					var center: Vector2 = definition.hill_centers[index]
					var radius: float = definition.hill_radii[index]
					assert_true(bounds.grow(-(radius + 0.5)).has_point(center), "%s hill %d footprint inside bounds" % [label, index])
					assert_false(TerrainShape.is_ford(definition, center.x, center.y), "%s hill %d not on ford" % [label, index])
					if not definition.has_ocean():
						assert_false(TerrainShape.is_water(definition, center.x, center.y, -(radius + 0.5)), "%s hill %d footprint dry of water" % [label, index])
					for spawn_index: int in range(definition.get_spawn_count()):
						var spawn: Vector2 = definition.get_spawn_xz(spawn_index)
						var clearing: float = MapOpenness.spawn_clearing_radius(definition, spawn)
						assert_true(center.distance_to(spawn) >= clearing + radius * 0.6 + 0.5, "%s hill %d clears spawn %d clearing" % [label, index, spawn_index])
					for mountain_index: int in range(m_count):
						assert_true(center.distance_to(definition.mountain_centers[mountain_index]) >= TerrainShape.mountain_core_radius(definition, mountain_index) + 0.5, "%s hill %d stays off peak %d" % [label, index, mountain_index])
					assert_true(TerrainShape.mountain_distance(definition, center.x, center.y) >= 0.4, "%s hill %d centre outside mountain footprint" % [label, index])
					for forest_index: int in range(definition.forest_centers.size()):
						assert_true(center.distance_to(definition.forest_centers[forest_index]) >= 3.0, "%s hill %d keeps clear of forest %d centre" % [label, index, forest_index])
					for ridge: Vector2 in definition.ridge_centers:
						assert_true(center.distance_to(ridge) >= definition.ridge_radius + 0.4, "%s hill %d clears ridge" % [label, index])


func test_mirror_fairness_non_sea_and_sea_island_local_symmetry() -> void:
	for type_id: StringName in LAND_ARCHETYPES:
		for size_id: StringName in [&"duel", &"four", &"eight"]:
			var definition: MapDefinition = _generate(type_id, size_id, 317)
			var label: String = "%s/%s" % [String(type_id), String(size_id)]
			var center: Vector2 = _map_center(definition)
			for index: int in range(TerrainShape.mountain_count(definition)):
				var c: Vector2 = definition.mountain_centers[index]
				var mirror: Vector2 = center * 2.0 - c
				var matched: bool = false
				for other: int in range(TerrainShape.mountain_count(definition)):
					if definition.mountain_centers[other].distance_to(mirror) <= 0.01 and is_equal_approx(definition.mountain_radii[other], definition.mountain_radii[index]) and is_equal_approx(definition.mountain_heights[other], definition.mountain_heights[index]):
						matched = true
						break
				assert_true(matched, "%s peak %d has an equal mirrored twin" % [label, index])
			for index: int in range(TerrainShape.hill_count(definition)):
				var c: Vector2 = definition.hill_centers[index]
				var mirror: Vector2 = center * 2.0 - c
				var matched: bool = c.distance_to(center) <= 0.01
				for other: int in range(TerrainShape.hill_count(definition)):
					if definition.hill_centers[other].distance_to(mirror) <= 0.01 and is_equal_approx(definition.hill_radii[other], definition.hill_radii[index]) and is_equal_approx(definition.hill_heights[other], definition.hill_heights[index]):
						matched = true
						break
				assert_true(matched, "%s hill %d is mirrored or self-mirrored at centre" % [label, index])
	# Partial player counts still mirror peaks (three camps on a four-player map).
	var partial: MapDefinition = _generate(&"mainland", &"four", 317, 3)
	var partial_center: Vector2 = _map_center(partial)
	for index: int in range(TerrainShape.mountain_count(partial)):
		assert_true(partial.mountain_centers[index].distance_to(partial_center) > 0.1, "partial count peaks stay off-centre")
		var found: bool = false
		for other: int in range(TerrainShape.mountain_count(partial)):
			if partial.mountain_centers[other].distance_to(partial_center * 2.0 - partial.mountain_centers[index]) <= 0.01:
				found = true
				break
		assert_true(found, "partial count peak %d mirrored" % index)
	# Sea: every spawn island carries the same local layout (mirror-fair pairs).
	for size_id: StringName in SIZES:
		var sea: MapDefinition = _generate(&"sea", size_id, 317)
		var label: String = "sea/%s" % String(size_id)
		var spawn_count: int = sea.get_spawn_count()
		var first_peak_distance: float = -1.0
		var first_peak_radius: float = -1.0
		var first_hill_distance: float = -1.0
		var first_hill_radius: float = -1.0
		for spawn_index: int in range(spawn_count):
			var spawn: Vector2 = sea.spawn_points[spawn_index]
			var peak_index: int = _nearest_feature(sea.mountain_centers, spawn)
			var hill_index: int = _nearest_feature(sea.hill_centers, spawn)
			assert_true(peak_index >= 0, "%s spawn %d has a coastal crag" % [label, spawn_index])
			assert_true(hill_index >= 0, "%s spawn %d has an island hill" % [label, spawn_index])
			if peak_index < 0 or hill_index < 0:
				continue
			var peak_distance: float = sea.mountain_centers[peak_index].distance_to(spawn)
			var hill_distance: float = sea.hill_centers[hill_index].distance_to(spawn)
			assert_true(peak_distance <= sea.land_radii[spawn_index] * 0.9, "%s spawn %d crag on its island (%.1f <= %.1f)" % [label, spawn_index, peak_distance, sea.land_radii[spawn_index] * 0.9])
			if first_peak_distance < 0.0:
				first_peak_distance = peak_distance
				first_peak_radius = sea.mountain_radii[peak_index]
				first_hill_distance = hill_distance
				first_hill_radius = sea.hill_radii[hill_index]
			assert_almost_eq(peak_distance, first_peak_distance, 0.05, "%s spawn %d crag distance fair" % [label, spawn_index])
			assert_almost_eq(sea.mountain_radii[peak_index], first_peak_radius, 0.001, "%s spawn %d crag radius fair" % [label, spawn_index])
			assert_almost_eq(hill_distance, first_hill_distance, 0.05, "%s spawn %d hill distance fair" % [label, spawn_index])
			assert_almost_eq(sea.hill_radii[hill_index], first_hill_radius, 0.001, "%s spawn %d hill radius fair" % [label, spawn_index])


func _nearest_feature(centers: PackedVector2Array, point: Vector2) -> int:
	var best: int = -1
	var best_distance: float = INF
	for index: int in range(centers.size()):
		var distance: float = centers[index].distance_to(point)
		if distance < best_distance:
			best_distance = distance
			best = index
	return best


func test_sea_features_stay_on_land_and_central_island_keeps_center_open() -> void:
	for size_id: StringName in [&"duel", &"four", &"eight"]:
		for seed_value: int in [1, 317]:
			var sea: MapDefinition = _generate(&"sea", size_id, seed_value)
			var label: String = "sea/%s/s%d" % [String(size_id), seed_value]
			assert_eq(MapGenerator.validate_multiplayer_definition(sea), PackedStringArray(), "%s validates" % label)
			for index: int in range(TerrainShape.mountain_count(sea)):
				var c: Vector2 = sea.mountain_centers[index]
				var radius: float = sea.mountain_radii[index]
				assert_true(TerrainShape.is_land(sea, c.x, c.y, 0.0), "%s peak %d sits on land" % [label, index])
				assert_true(MapMountainLayout._best_inland_depth(sea, c) >= radius * 1.11 + 0.15, "%s peak %d footprint inside safe island circle" % [label, index])
			for index: int in range(TerrainShape.hill_count(sea)):
				var c: Vector2 = sea.hill_centers[index]
				var radius: float = sea.hill_radii[index]
				assert_true(TerrainShape.is_land(sea, c.x, c.y, 0.0), "%s hill %d sits on land" % [label, index])
				assert_true(MapMountainLayout._best_inland_depth(sea, c) >= radius + 0.5, "%s hill %d footprint inside safe island circle" % [label, index])
			# Central (spawn-less) island features keep the middle open for contested nodes.
			for land_index: int in range(mini(sea.land_centers.size(), sea.land_radii.size())):
				var island_center: Vector2 = sea.land_centers[land_index]
				var is_spawn_island: bool = false
				for spawn: Vector2 in sea.spawn_points:
					if spawn.distance_to(island_center) < 0.5:
						is_spawn_island = true
						break
				if is_spawn_island:
					continue
				for index: int in range(TerrainShape.mountain_count(sea)):
					var c: Vector2 = sea.mountain_centers[index]
					if c.distance_to(island_center) <= sea.land_radii[land_index]:
						assert_true(c.distance_to(island_center) >= sea.mountain_radii[index] * 1.11 + 0.6, "%s central island peak %d leaves the middle open" % [label, index])


func test_map_openness_excludes_mountain_cores_counts_skirts_as_cover_and_keeps_hills_open() -> void:
	var samples: Array[MapDefinition] = [
		_generate(&"mainland", &"four", 317),
		_generate(&"oasis", &"duel", 317),
		load(VALLEY_PATH) as MapDefinition,
	]
	for definition: MapDefinition in samples:
		var label: String = "%s/%s" % [String(definition.map_type_id), String(definition.map_size_id)]
		var without: MapDefinition = definition.duplicate(true)
		MapMountainLayout.clear(without)
		var hills_only: MapDefinition = definition.duplicate(true)
		hills_only.mountain_centers = PackedVector2Array()
		hills_only.mountain_radii = PackedFloat32Array()
		hills_only.mountain_heights = PackedFloat32Array()
		var metrics_with: Dictionary = MapOpenness.metrics(definition)
		var metrics_without: Dictionary = MapOpenness.metrics(without)
		var metrics_hills: Dictionary = MapOpenness.metrics(hills_only)
		assert_true(float(metrics_with["open_area_fraction"]) < float(metrics_without["open_area_fraction"]), "%s mountains reduce open ground" % label)
		assert_true(float(metrics_with["blocked_fraction"]) > float(metrics_without["blocked_fraction"]), "%s mountain cores add blocked ground" % label)
		assert_true(float(metrics_with["cover_fraction"]) > float(metrics_without["cover_fraction"]), "%s mountain skirts count as cover" % label)
		assert_almost_eq(float(metrics_hills["open_area_fraction"]), float(metrics_without["open_area_fraction"]), 0.000001, "%s hills alone keep open ground unchanged" % label)
		assert_almost_eq(float(metrics_hills["cover_fraction"]), float(metrics_without["cover_fraction"]), 0.000001, "%s hills alone add no cover" % label)
		assert_almost_eq(float(metrics_hills["blocked_fraction"]), float(metrics_without["blocked_fraction"]), 0.000001, "%s hills alone add no blocked cells" % label)
		if definition.map_type_id != &"sea":
			assert_greater(float(metrics_with["central_plain_open_fraction"]), 0.995, "%s central plain stays open" % label)
		var layout: Array[Dictionary] = MapGenerator.build_resource_layout(definition)
		for index: int in range(TerrainShape.mountain_count(definition)):
			var c: Vector2 = definition.mountain_centers[index]
			var r: float = definition.mountain_radii[index]
			assert_true(MapOpenness.is_hard_blocked(definition, c), "%s peak %d core hard-blocked" % [label, index])
			assert_true(MapOpenness.is_under_cover(definition, c), "%s peak %d counts as cover too" % [label, index])
			assert_true(MapOpenness.obstacle_clearance(definition, c) < 0.0, "%s peak %d obstacle clearance negative" % [label, index])
			assert_false(MapOpenness.is_site_buildable(definition, layout, c, MapOpenness.BUILDABLE_FOOTPRINT_HALF), "%s peak %d core not buildable" % [label, index])
			var skirt_angle: float = 0.7
			var skirt_radius: float = (TerrainShape.mountain_core_radius(definition, index) + TerrainShape.mountain_edge_radius(definition, index, skirt_angle)) * 0.5
			var skirt: Vector2 = c + Vector2(cos(skirt_angle), sin(skirt_angle)) * skirt_radius
			assert_false(MapOpenness.is_hard_blocked(definition, skirt), "%s peak %d skirt outside blocked core" % [label, index])
			assert_true(MapOpenness.is_under_cover(definition, skirt), "%s peak %d skirt is cover" % [label, index])
			assert_false(MapOpenness.is_site_buildable(definition, layout, skirt, MapOpenness.BUILDABLE_FOOTPRINT_HALF), "%s peak %d skirt not buildable" % [label, index])
			assert_true(MapOpenness.obstacle_clearance(definition, skirt) < 0.0, "%s peak %d skirt clearance negative" % [label, index])
		for index: int in range(TerrainShape.hill_count(definition)):
			var c: Vector2 = definition.hill_centers[index]
			var r: float = definition.hill_radii[index]
			assert_false(MapOpenness.is_hard_blocked(definition, c), "%s hill %d walkable (not hard-blocked)" % [label, index])
			assert_false(MapOpenness.is_under_cover(definition, c), "%s hill %d stays open ground (no cover)" % [label, index])
			assert_true(TerrainShape.get_slope_degrees(definition, c.x, c.y) <= 22.0, "%s hill %d centre slope buildable" % [label, index])
			for sample_index: int in range(8):
				var angle: float = TAU * float(sample_index) / 8.0
				var point: Vector2 = c + Vector2(cos(angle), sin(angle)) * r * 0.5
				assert_true(TerrainShape.get_slope_degrees(definition, point.x, point.y) <= 22.0 + 0.01, "%s hill %d mid-slope buildable at sample %d" % [label, index, sample_index])


func test_preview_catalog_features_and_draw_model_show_mountains_and_hills() -> void:
	for type_id: StringName in ARCHETYPES:
		var catalog_features: PackedStringArray = MapTypeCatalog.get_features(type_id)
		var registry_features: PackedStringArray = MapArchetypeRegistry.get_features(type_id)
		assert_true(catalog_features.has("Mountains"), "%s catalog features list Mountains" % String(type_id))
		assert_true(catalog_features.has("Hills"), "%s catalog features list Hills" % String(type_id))
		assert_true(registry_features.has("Mountains") and registry_features.has("Hills"), "%s registry features list Mountains/Hills" % String(type_id))
		var definition: MapDefinition = _generate(type_id, &"four", 317)
		var preview: Dictionary = MapPreviewModel.preview_from_definition(definition)
		assert_true(preview.has("mountain_centers") and preview.has("mountain_radii") and preview.has("mountain_heights"), "%s definition preview carries mountain arrays" % String(type_id))
		assert_true(preview.has("hill_centers") and preview.has("hill_radii") and preview.has("hill_heights"), "%s definition preview carries hill arrays" % String(type_id))
		var draw: Dictionary = MapPreviewModel.build_draw_model(preview)
		assert_eq((draw["mountains"] as Array).size(), TerrainShape.mountain_count(definition), "%s draw model shows every mountain" % String(type_id))
		assert_eq((draw["hills"] as Array).size(), TerrainShape.hill_count(definition), "%s draw model shows every hill" % String(type_id))
		for entry: Dictionary in (draw["mountains"] as Array):
			var radius: float = float(entry["radius"])
			var core: float = float(entry["core_radius"])
			assert_almost_eq(core, radius * 0.78, 0.001, "%s draw mountain core fraction" % String(type_id))
			assert_true(radius > 0.0, "%s draw mountain radius positive" % String(type_id))
			assert_eq(bool(entry["has_snow"]), float(entry["height"]) >= 6.0, "%s snow cap follows 6 m threshold" % String(type_id))
	var valley: MapDefinition = load(VALLEY_PATH) as MapDefinition
	var valley_draw: Dictionary = MapPreviewModel.build_draw_model(MapPreviewModel.preview_from_definition(valley))
	assert_eq((valley_draw["mountains"] as Array).size(), 2, "authored valley preview shows 2 peaks")
	assert_eq((valley_draw["hills"] as Array).size(), 2, "authored valley preview shows 2 hills")
	var snow_caps: int = 0
	for entry: Dictionary in (valley_draw["mountains"] as Array):
		if bool(entry["has_snow"]):
			snow_caps += 1
	assert_true(snow_caps >= 1, "authored valley preview shows snow-capped peak")
	var static_draw: Dictionary = MapPreviewModel.build_draw_model(MapTypeCatalog.get_preview(&"mainland"))
	assert_true((static_draw["features"] as Array).size() >= 5, "static archetype preview build_draw_model still valid")


func test_spawns_reach_center_resources_and_other_spawns_around_mountains() -> void:
	for type_id: StringName in LAND_ARCHETYPES:
		for size_id: StringName in [&"duel", &"four", &"eight"]:
			var definition: MapDefinition = _generate(type_id, size_id, 317)
			var label: String = "%s/%s" % [String(type_id), String(size_id)]
			assert_true(MultiplayerMapBuilder._spawns_connected(definition), "%s spawns land-connected with mountains" % label)
			var component: Dictionary = _land_component(definition, definition.get_spawn_xz(0))
			var center: Vector2 = _map_center(definition)
			assert_true(_component_reaches(component, center, 3), "%s spawn 0 reaches map centre on foot" % label)
			for spawn_index: int in range(definition.get_spawn_count()):
				assert_true(_component_reaches(component, definition.get_spawn_xz(spawn_index), 4), "%s spawn 0 reaches spawn %d on foot" % [label, spawn_index])
			var layout: Array[Dictionary] = MapGenerator.build_resource_layout(definition)
			assert_true(layout.size() > 0, "%s layout built" % label)
			for entry: Dictionary in layout:
				if (entry["kind"] as StringName) == &"fish":
					continue
				var pos: Vector2 = entry["pos"] as Vector2
				if type_id == &"island" and definition.has_ocean():
					# Neutral satellite islands are naval-only by design; only main-island nodes must be walk-reachable.
					if pos.distance_to(definition.land_centers[0]) > definition.land_radii[0] * 0.97:
						continue
				assert_true(_component_reaches(component, pos, 2), "%s %s node at %s reachable around mountains" % [label, String(entry["kind"]), str(pos)])
	var valley: MapDefinition = load(VALLEY_PATH) as MapDefinition
	var valley_component: Dictionary = _land_component(valley, valley.get_spawn_xz(0))
	assert_true(_component_reaches(valley_component, valley.get_spawn_xz(1), 4), "authored valley spawns connected on foot")
	assert_true(_component_reaches(valley_component, _map_center(valley), 3), "authored valley spawn reaches centre")
	for entry: Dictionary in MapGenerator.build_resource_layout(valley):
		if (entry["kind"] as StringName) != &"fish":
			assert_true(_component_reaches(valley_component, entry["pos"] as Vector2, 2), "authored valley %s node reachable around peaks" % String(entry["kind"]))
	for size_id: StringName in [&"duel", &"four", &"eight"]:
		var sea: MapDefinition = _generate(&"sea", size_id, 317)
		var layout: Array[Dictionary] = MapGenerator.build_resource_layout(sea)
		for spawn_index: int in range(sea.get_spawn_count()):
			var spawn: Vector2 = sea.spawn_points[spawn_index]
			var component: Dictionary = _land_component(sea, spawn)
			var limit: float = MapBiomeProfile.spawn_home_limit(sea, spawn) + 0.5
			var reached_home: int = 0
			for entry: Dictionary in layout:
				var kind: StringName = entry["kind"] as StringName
				if kind == &"fish":
					continue
				var pos: Vector2 = entry["pos"] as Vector2
				if pos.distance_to(spawn) > limit:
					continue
				assert_true(_component_reaches(component, pos, 2), "sea/%s spawn %d reaches home %s node" % [String(size_id), spawn_index, String(kind)])
				reached_home += 1
			assert_true(reached_home >= 5, "sea/%s spawn %d has reachable home nodes" % [String(size_id), spawn_index])


func _land_component(definition: MapDefinition, start: Vector2) -> Dictionary:
	var usable: Rect2 = definition.playable_bounds.grow(-1.0)
	var step: float = 1.0
	var cols: int = int(floor(usable.size.x / step)) + 1
	var rows: int = int(floor(usable.size.y / step)) + 1
	var blocked := PackedByteArray()
	blocked.resize(cols * rows)
	for row: int in range(rows):
		var z: float = usable.position.y + float(row) * step
		for col: int in range(cols):
			var x: float = usable.position.x + float(col) * step
			blocked[row * cols + col] = 1 if _land_blocked(definition, x, z) else 0
	var start_cell: int = _open_cell_near(blocked, cols, rows, usable, start, step, 4)
	var visited := PackedByteArray()
	visited.resize(cols * rows)
	if start_cell >= 0:
		var queue := PackedInt32Array()
		visited[start_cell] = 1
		queue.append(start_cell)
		var head: int = 0
		while head < queue.size():
			var idx: int = queue[head]
			head += 1
			var row: int = idx / cols
			var col: int = idx % cols
			for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nc: int = col + offset.x
				var nr: int = row + offset.y
				if nc < 0 or nr < 0 or nc >= cols or nr >= rows:
					continue
				var nidx: int = nr * cols + nc
				if visited[nidx] == 0 and blocked[nidx] == 0:
					visited[nidx] = 1
					queue.append(nidx)
	return {"visited": visited, "cols": cols, "rows": rows, "usable": usable, "step": step}


func _land_blocked(definition: MapDefinition, x: float, z: float) -> bool:
	if TerrainShape.is_ford(definition, x, z):
		return false
	if TerrainShape.is_water(definition, x, z, 0.0):
		return true
	if TerrainShape.is_terrain_blocked(definition, x, z, 0.0):
		return true
	var point := Vector2(x, z)
	for ridge: Vector2 in definition.ridge_centers:
		if point.distance_to(ridge) < definition.ridge_radius * 0.5:
			return true
	return false


func _open_cell_near(blocked: PackedByteArray, cols: int, rows: int, usable: Rect2, point: Vector2, step: float, max_rings: int) -> int:
	var base_col: int = clampi(int(round((point.x - usable.position.x) / step)), 0, cols - 1)
	var base_row: int = clampi(int(round((point.y - usable.position.y) / step)), 0, rows - 1)
	var best: int = -1
	var best_distance: float = INF
	for radius: int in range(0, max_rings + 1):
		for row: int in range(maxi(base_row - radius, 0), mini(base_row + radius + 1, rows)):
			for col: int in range(maxi(base_col - radius, 0), mini(base_col + radius + 1, cols)):
				var idx: int = row * cols + col
				if blocked[idx] != 0:
					continue
				var cell_point := Vector2(usable.position.x + float(col) * step, usable.position.y + float(row) * step)
				var distance: float = cell_point.distance_to(point)
				if distance < best_distance:
					best_distance = distance
					best = idx
		if best >= 0:
			return best
	return best


func _component_reaches(component: Dictionary, point: Vector2, max_rings: int) -> bool:
	var visited: PackedByteArray = component["visited"] as PackedByteArray
	var cols: int = int(component["cols"])
	var rows: int = int(component["rows"])
	var usable: Rect2 = component["usable"] as Rect2
	var step: float = float(component["step"])
	var base_col: int = clampi(int(round((point.x - usable.position.x) / step)), 0, cols - 1)
	var base_row: int = clampi(int(round((point.y - usable.position.y) / step)), 0, rows - 1)
	for radius: int in range(0, max_rings + 1):
		for row: int in range(maxi(base_row - radius, 0), mini(base_row + radius + 1, rows)):
			for col: int in range(maxi(base_col - radius, 0), mini(base_col + radius + 1, cols)):
				if visited[row * cols + col] != 0:
					return true
	return false


func test_determinism_seed_sensitivity_authored_valley_and_populate_cost() -> void:
	for type_id: StringName in [&"mainland", &"ponds", &"island", &"sea", &"oasis"]:
		var first: MapDefinition = _generate(type_id, &"four", 4242)
		var second: MapDefinition = _generate(type_id, &"four", 4242)
		var other: MapDefinition = _generate(type_id, &"four", 4243)
		assert_eq(first.mountain_centers, second.mountain_centers, "%s mountain centres deterministic" % String(type_id))
		assert_eq(first.mountain_radii, second.mountain_radii, "%s mountain radii deterministic" % String(type_id))
		assert_eq(first.mountain_heights, second.mountain_heights, "%s mountain heights deterministic" % String(type_id))
		assert_eq(first.hill_centers, second.hill_centers, "%s hill centres deterministic" % String(type_id))
		assert_eq(first.hill_radii, second.hill_radii, "%s hill radii deterministic" % String(type_id))
		assert_eq(first.hill_heights, second.hill_heights, "%s hill heights deterministic" % String(type_id))
		var differs: bool = first.mountain_centers != other.mountain_centers or first.hill_centers != other.hill_centers or first.mountain_radii != other.mountain_radii or first.hill_radii != other.hill_radii
		assert_true(differs, "%s different seeds vary mountains/hills" % String(type_id))
	var valley: MapDefinition = load(VALLEY_PATH) as MapDefinition
	assert_not_null(valley, "authored test_valley loads")
	if valley != null:
		assert_eq(valley.validate(), PackedStringArray(), "authored valley validates: %s" % str(valley.validate()))
		assert_eq(TerrainShape.mountain_count(valley), 2, "authored valley has a mirrored peak pair")
		assert_eq(TerrainShape.hill_count(valley), 2, "authored valley has a mirrored hill pair")
		var center: Vector2 = _map_center(valley)
		var plain_radius: float = MapOpenness.central_plain_radius(valley)
		for index: int in range(TerrainShape.mountain_count(valley)):
			assert_true(valley.mountain_centers[index].distance_to(center) >= plain_radius + valley.mountain_radii[index] * 0.78, "authored peak %d outside central plain" % index)
			for spawn_index: int in range(valley.get_spawn_count()):
				assert_true(valley.mountain_centers[index].distance_to(valley.get_spawn_xz(spawn_index)) >= TerrainShape.mountain_core_radius(valley, index) + 9.8, "authored peak %d clears spawn %d by recommended margin" % [index, spawn_index])
		for entry: Dictionary in MapGenerator.build_resource_layout(valley):
			var kind: StringName = entry["kind"] as StringName
			var pos: Vector2 = entry["pos"] as Vector2
			if kind == &"fish":
				assert_true(TerrainShape.is_lake(valley, pos.x, pos.y), "authored fish stays in lake")
			elif kind == &"tree" or kind == &"wood":
				for corner: Vector2 in MapTreeLayout.tree_cell_corners(pos):
					assert_true(TerrainShape.mountain_distance(valley, corner.x, corner.y) >= 0.25, "authored %s cell stays off mountain footprint" % String(kind))
			else:
				assert_true(TerrainShape.mountain_distance(valley, pos.x, pos.y) >= 0.9, "authored %s node stays off mountain footprint" % String(kind))
	# Populate cost stays well within a sensible budget on a mid-size map.
	var sample: MapDefinition = _generate(&"mainland", &"four", 317)
	var start_ms: int = Time.get_ticks_msec()
	for attempt: int in range(5):
		var copy: MapDefinition = sample.duplicate(true)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("bannerfall.mountains.cost.%d" % attempt)
		assert_true(MapMountainLayout.populate(copy, &"mainland", rng), "populate succeeds on populated base")
	var elapsed_ms: int = Time.get_ticks_msec() - start_ms
	assert_true(elapsed_ms < 6000, "5x populate on four-player map takes %d ms (< 6000)" % elapsed_ms)
