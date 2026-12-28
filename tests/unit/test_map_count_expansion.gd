extends "res://tests/framework/test_case.gd"
## Map count expansion acceptance: all 10 config-driven archetypes work across
## the 5 expanded sizes, honour open-space / terrain / resource / fish / island
## contracts, stay deterministic and keep the authored Test Valley intact.

const TYPES: Array[StringName] = [
	&"mainland", &"ponds", &"island", &"sea", &"oasis",
	&"highlands", &"riverlands", &"twin_lakes", &"badlands", &"marshlands",
]
const SIZES: Array[StringName] = [&"duel", &"four", &"six", &"eight", &"huge"]
const SEED: int = 317
const ALT_SEED: int = 4243

static var _cache: Dictionary = {}


func _map(type_id: StringName, size_id: StringName, seed_value: int, players: int) -> MapDefinition:
	var key: String = "%s|%s|%d|%d" % [String(type_id), String(size_id), seed_value, players]
	if not _cache.has(key):
		_cache[key] = MapGenerator.generate_for_match(seed_value, size_id, players, null, type_id)
	return _cache[key] as MapDefinition


func _center(definition: MapDefinition) -> Vector2:
	return definition.playable_bounds.position + definition.playable_bounds.size * 0.5


func _assert_terrain_clearances(definition: MapDefinition, label: String) -> void:
	assert_true(definition.has_mountains() and definition.has_hills(), "%s carries mountains and hills" % label)
	assert_eq(definition.mountain_centers.size(), definition.mountain_radii.size(), "%s mountain radii parallel" % label)
	assert_eq(definition.mountain_centers.size(), definition.mountain_heights.size(), "%s mountain heights parallel" % label)
	assert_eq(definition.hill_centers.size(), definition.hill_radii.size(), "%s hill radii parallel" % label)
	assert_eq(definition.hill_centers.size(), definition.hill_heights.size(), "%s hill heights parallel" % label)
	for slot: int in range(definition.get_spawn_count()):
		var spawn: Vector2 = definition.get_spawn_xz(slot)
		assert_true(not TerrainShape.is_water(definition, spawn.x, spawn.y, 0.0), "%s spawn %d dry" % [label, slot])
		assert_true(not TerrainShape.is_ford(definition, spawn.x, spawn.y), "%s spawn %d not ford" % [label, slot])
		assert_true(not TerrainShape.is_terrain_blocked(definition, spawn.x, spawn.y, 0.0), "%s spawn %d outside mountain cores" % [label, slot])
		assert_true(TerrainShape.hill_distance(definition, spawn.x, spawn.y) > 0.0, "%s spawn %d outside hill footprint" % [label, slot])
	for index: int in range(definition.mountain_centers.size()):
		var peak: Vector2 = definition.mountain_centers[index]
		var radius: float = definition.mountain_radii[index]
		var height: float = definition.mountain_heights[index]
		var core: float = radius * MapDefinition.MOUNTAIN_CORE_FRACTION
		assert_true(radius >= MapDefinition.MIN_MOUNTAIN_RADIUS and radius <= MapDefinition.MAX_MOUNTAIN_RADIUS, "%s peak %d radius sane" % [label, index])
		assert_true(height >= MapDefinition.MIN_MOUNTAIN_HEIGHT and height <= MapDefinition.MAX_MOUNTAIN_HEIGHT, "%s peak %d height sane" % [label, index])
		assert_true(definition.playable_bounds.grow(-core).has_point(peak), "%s peak %d core inside bounds" % [label, index])
		assert_true(TerrainShape.is_terrain_blocked(definition, peak.x, peak.y), "%s peak %d impassable" % [label, index])
		assert_false(TerrainShape.is_water(definition, peak.x, peak.y, 0.0), "%s peak %d dry" % [label, index])
		assert_false(TerrainShape.is_ford(definition, peak.x, peak.y), "%s peak %d not on ford" % [label, index])
		if definition.has_ocean():
			assert_true(TerrainShape.is_land(definition, peak.x, peak.y, 0.2), "%s peak %d on island land" % [label, index])
		for slot: int in range(definition.get_spawn_count()):
			var spawn: Vector2 = definition.get_spawn_xz(slot)
			assert_true(peak.distance_to(spawn) >= core + 6.0, "%s peak %d clears spawn %d" % [label, index, slot])
		for ridge: Vector2 in definition.ridge_centers:
			assert_true(peak.distance_to(ridge) >= definition.ridge_radius + core + 0.3, "%s peak %d clears ridge" % [label, index])
	for index: int in range(definition.hill_centers.size()):
		var hill: Vector2 = definition.hill_centers[index]
		var h_radius: float = definition.hill_radii[index]
		var h_height: float = definition.hill_heights[index]
		assert_true(h_radius >= MapDefinition.MIN_HILL_RADIUS and h_radius <= MapDefinition.MAX_HILL_RADIUS, "%s hill %d radius sane" % [label, index])
		assert_true(h_height >= MapDefinition.MIN_HILL_HEIGHT and h_height <= MapDefinition.MAX_HILL_HEIGHT, "%s hill %d height sane" % [label, index])
		assert_true(h_height / h_radius <= 0.2201, "%s hill %d gentle slope ratio" % [label, index])
		assert_true(definition.playable_bounds.grow(-h_radius).has_point(hill), "%s hill %d inside bounds" % [label, index])
		assert_false(TerrainShape.is_water(definition, hill.x, hill.y, 0.0), "%s hill %d centre dry" % [label, index])
		assert_false(MapOpenness.is_hard_blocked(definition, hill), "%s hill %d walkable" % [label, index])
		assert_true(TerrainShape.get_slope_degrees(definition, hill.x, hill.y) <= 22.0, "%s hill %d centre slope buildable" % [label, index])
	for index: int in range(definition.hill_centers.size()):
		for other: int in range(index + 1, definition.hill_centers.size()):
			assert_true(definition.hill_centers[index].distance_to(definition.hill_centers[other]) > 0.01, "%s hills distinct" % label)
	if not definition.ridge_centers.is_empty():
		assert_true(definition.ridge_centers.size() % 2 == 0, "%s ridges paired" % label)
		assert_eq(definition.pass_points.size(), definition.ridge_centers.size() / 2, "%s one pass per ridge pair" % label)
		for ridge: Vector2 in definition.ridge_centers:
			assert_true(ridge.distance_to(_center(definition)) > MapOpenness.central_plain_radius(definition) + definition.ridge_radius * 0.9, "%s ridge outside central plain" % label)


func _assert_resources_and_coverage(definition: MapDefinition, layout: Array[Dictionary], label: String) -> void:
	var expected: Dictionary = MapBiomeProfile.expected_counts(definition)
	assert_eq(layout.size(), MapResourceLayout.expected_total(expected), "%s layout total matches expected_counts" % label)
	assert_eq(definition.forest_centers.size(), MapBiomeProfile.expected_forest_zone_count(definition), "%s forest zone count follows profile" % label)
	var counts: Dictionary = {}
	var fish_positions: Array[Vector2] = []
	var outside_fifteen: int = 0
	var land_nodes: int = 0
	for entry: Dictionary in layout:
		var kind: StringName = entry["kind"] as StringName
		var pos: Vector2 = entry["pos"] as Vector2
		counts[kind] = int(counts.get(kind, 0)) + 1
		assert_true(definition.playable_bounds.has_point(pos), "%s %s node inside playable bounds" % [label, String(kind)])
		if kind == &"fish":
			fish_positions.append(pos)
			assert_true(TerrainShape.is_naval_water(definition, pos.x, pos.y, 0.0), "%s fish in navigable still water" % label)
			assert_false(TerrainShape.is_river(definition, pos.x, pos.y), "%s fish never in river" % label)
			assert_false(TerrainShape.is_terrain_blocked(definition, pos.x, pos.y, 0.0), "%s fish clear of mountains" % label)
		else:
			land_nodes += 1
			assert_false(TerrainShape.is_water(definition, pos.x, pos.y, 0.0), "%s land node dry" % label)
			assert_false(TerrainShape.is_ford(definition, pos.x, pos.y), "%s land node not on ford" % label)
			assert_true(TerrainShape.mountain_distance(definition, pos.x, pos.y) >= 0.25, "%s land node outside mountain footprint" % label)
		var nearest: float = INF
		for slot: int in range(definition.get_spawn_count()):
			nearest = minf(nearest, pos.distance_to(definition.get_spawn_xz(slot)))
		if nearest > 15.0:
			outside_fifteen += 1
	for kind: StringName in expected.keys():
		assert_eq(int(counts.get(kind, 0)), int(expected[kind]), "%s %s count matches expected" % [label, String(kind)])
	assert_true(land_nodes > 0, "%s has land resources" % label)
	var fish_count: int = int(expected.get(&"fish", 0))
	assert_true(fish_count >= MapBiomeProfile.FISH_MIN_TOTAL, "%s fish budget respects minimum" % label)
	assert_eq(int(counts.get(&"fish", 0)), fish_count, "%s fish count equals budget" % label)
	var ocean: bool = definition.has_ocean()
	if not ocean:
		if definition.water_radius > 0.0:
			var lake_fish: int = 0
			for pos: Vector2 in fish_positions:
				if TerrainShape.is_lake(definition, pos.x, pos.y, 0.0):
					lake_fish += 1
			assert_eq(lake_fish, fish_positions.size(), "%s lake map fish all sit in the lake" % label)
			assert_true(lake_fish >= 1, "%s lake holds fish shoals" % label)
		else:
			assert_true(definition.has_ponds(), "%s land map has authored ponds" % label)
			var per_body: Array[int] = []
			for _index: int in range(definition.extra_water_centers.size()):
				per_body.append(0)
			for pos: Vector2 in fish_positions:
				assert_true(TerrainShape.is_pond(definition, pos.x, pos.y, 0.0), "%s non-ocean fish sits in a pond" % label)
				var best: int = 0
				var best_norm: float = INF
				for index: int in range(definition.extra_water_centers.size()):
					var norm: float = pos.distance_to(definition.extra_water_centers[index]) / maxf(definition.extra_water_radii[index], 0.1)
					if norm < best_norm:
						best_norm = norm
						best = index
				per_body[best] += 1
			for index: int in range(per_body.size()):
				assert_true(per_body[index] >= 1, "%s pond %d holds at least one fish shoal" % [label, index])
	else:
		assert_true((definition.map_type_id == &"island" or definition.map_type_id == &"sea"), "%s ocean only island/sea" % label)
		var out_ratio: float = float(outside_fifteen) / float(maxi(layout.size(), 1))
		assert_true(out_ratio >= 0.015, "%s sea-ish spread beyond 15m (%.3f)" % [label, out_ratio])
		return
	assert_true(float(outside_fifteen) / float(maxi(layout.size(), 1)) >= 0.04, "%s nodes distributed beyond spawn rings" % label)
	assert_true(MultiplayerMapBuilder._spawns_connected(definition), "%s land spawns connected" % label)


func test_ten_archetypes_across_five_presets_satisfy_full_contract() -> void:
	for type_id: StringName in TYPES:
		var config: MapArchetypeConfig = MapArchetypeRegistry.get_config(type_id)
		assert_not_null(config, "%s config exists" % String(type_id))
		for size_id: StringName in SIZES:
			var capacity: int = MapSizePreset.get_capacity(size_id)
			var definition: MapDefinition = _map(type_id, size_id, SEED, capacity)
			var label: String = "%s/%s/p%d" % [String(type_id), String(size_id), capacity]
			assert_eq(definition.validate(), PackedStringArray(), "%s definition validates" % label)
			assert_eq(definition.map_type_id, type_id, "%s map_type_id" % label)
			assert_eq(definition.map_size_id, size_id, "%s map_size_id" % label)
			assert_eq(definition.player_capacity, capacity, "%s player_capacity" % label)
			assert_eq(definition.get_spawn_count(), capacity, "%s spawn count" % label)
			assert_eq(definition.terrain_seed, SEED, "%s terrain seed" % label)
			var preset: Dictionary = MapSizePreset.get_preset(size_id)
			assert_eq(definition.ground_size, preset["ground_size"] as Vector2, "%s full ground size" % label)
			assert_eq(definition.playable_bounds, Rect2(-definition.ground_size * 0.5, definition.ground_size), "%s full-ground playable bounds" % label)
			if config != null and not config.biome_id.is_empty():
				assert_eq(definition.biome, config.biome_id, "%s forced biome" % label)
			else:
				assert_eq(definition.biome, MapBiomeProfile.biome_for_seed(SEED), "%s seed-driven biome" % label)
			_assert_terrain_clearances(definition, label)
			if type_id == &"island" or type_id == &"sea":
				assert_true(definition.has_ocean(), "%s ocean present" % label)
				assert_eq(definition.river_points.size(), 0, "%s ocean has no river" % label)
				assert_eq(definition.water_radius, 0.0, "%s ocean has no main lake" % label)
				if type_id == &"island":
					assert_eq(definition.land_centers.size(), int(preset["island_count"]), "%s island count size-driven" % label)
					assert_true(MultiplayerMapBuilder._spawns_connected(definition), "%s shared island spawns connected" % label)
				else:
					assert_eq(definition.land_centers.size(), int(preset["sea_island_count"]), "%s sea island count size-driven" % label)
					assert_false(MultiplayerMapBuilder._spawns_connected(definition), "%s sea crossings are naval-only" % label)
			else:
				assert_false(definition.has_ocean(), "%s land map has no ocean" % label)
				if type_id == &"mainland":
					assert_true(definition.water_radius > 0.0, "%s mainland keeps its main lake" % label)
					assert_true(definition.has_river(), "%s mainland keeps its river" % label)
					assert_eq(definition.ford_points.size(), MapGenerator.ford_count_for_preset(size_id), "%s mainland ford count" % label)
				else:
					assert_eq(definition.water_radius, 0.0, "%s config land map uses ponds/river" % label)
					assert_true(definition.extra_water_centers.size() == config.pond_count_for(size_id), "%s pond count matches config (%d)" % [label, config.pond_count_for(size_id)])
					assert_eq(definition.extra_water_centers.size(), definition.extra_water_radii.size(), "%s pond radii parallel" % label)
					for pond_radius: float in definition.extra_water_radii:
						assert_true(pond_radius >= config.pond_radius_min - 0.001 and pond_radius <= config.pond_radius_max + 0.001, "%s pond radius in config range" % label)
					if config.river_required:
						assert_true(definition.has_river(), "%s required river present" % label)
					if definition.has_river():
						assert_true(definition.ford_points.size() >= 2 and definition.ford_points.size() <= 4, "%s river has 2..4 fords" % label)
			var layout: Array[Dictionary] = MapGenerator.build_resource_layout(definition)
			_assert_resources_and_coverage(definition, layout, label)
			assert_eq(MapOpenness.validate_open_space(definition, layout), PackedStringArray(), "%s open-space validator accepts" % label)
			if not definition.has_ocean() and size_id == &"duel":
				var metrics: Dictionary = MapOpenness.metrics(definition)
				assert_true(float(metrics["central_plain_open_fraction"]) >= 0.995, "%s central plain stays open" % label)
				assert_true(float(metrics["min_spawn_lane_width"]) >= float(MapOpenness.thresholds()["min_spawn_lane_width_min"]), "%s spawn lanes open" % label)


func test_config_archetypes_are_deterministic_and_seed_sensitive() -> void:
	for type_id: StringName in TYPES:
		var size_id: StringName = &"duel"
		var first: MapDefinition = _map(type_id, size_id, SEED, 2)
		var repeat: MapDefinition = MapGenerator.generate_for_match(SEED, size_id, 2, null, type_id)
		var label: String = "%s/%s" % [String(type_id), String(size_id)]
		for field: StringName in [&"spawn_points", &"extra_water_centers", &"extra_water_radii", &"river_points", &"ford_points", &"land_centers", &"land_radii", &"ridge_centers", &"forest_centers", &"mountain_centers", &"hill_centers", &"biome", &"map_type_id"]:
			assert_eq(first.get(field), repeat.get(field), "%s deterministic %s" % [label, String(field)])
		assert_eq(MapGenerator.build_resource_layout(first), MapGenerator.build_resource_layout(repeat), "%s deterministic layout" % label)
		var other: MapDefinition = _map(type_id, size_id, ALT_SEED, 2)
		var differing: int = 0
		for field: StringName in [&"spawn_points", &"extra_water_centers", &"river_points", &"land_centers", &"ridge_centers", &"forest_centers", &"mountain_centers", &"hill_centers"]:
			if first.get(field) != other.get(field):
				differing += 1
		assert_true(differing >= 2, "%s alternate seed changes layout fields (%d)" % [label, differing])
		# Player counts 2..capacity all resolve valid maps with size-specific topology.
		if type_id == &"highlands" or type_id == &"riverlands" or type_id == &"twin_lakes" or type_id == &"badlands" or type_id == &"marshlands":
			var mid: MapDefinition = _map(type_id, &"four", SEED, 3)
			assert_eq(mid.validate(), PackedStringArray(), "%s four/3p validates" % String(type_id))
			assert_eq(mid.get_spawn_count(), 3, "%s four/3p spawn count" % String(type_id))
			assert_eq(mid.player_capacity, 4, "%s four/3p capacity stays preset" % String(type_id))


func test_authored_test_valley_remains_intact() -> void:
	var authored: MapDefinition = load("res://data/maps/test_valley.tres") as MapDefinition
	assert_not_null(authored, "authored Test Valley loads")
	if authored == null:
		return
	assert_eq(authored.map_type_id, &"mainland")
	assert_eq(authored.validate(), PackedStringArray(), "authored Test Valley validates")
	assert_eq(authored.ground_size, Vector2(144.0, 132.0), "authored Test Valley stays 144x132")
	assert_eq(authored.playable_bounds, Rect2(-72.0, -66.0, 144.0, 132.0), "authored full-ground bounds")
	assert_eq(authored.mountain_centers.size(), 2, "authored Test Valley has 2 peaks")
	assert_eq(authored.hill_centers.size(), 2, "authored Test Valley has 2 hills")
	assert_eq(authored.forest_centers.size(), MapBiomeProfile.expected_forest_zone_count(authored), "authored Test Valley has base woodline zones + wild zones")
	var layout: Array[Dictionary] = MapGenerator.build_resource_layout(authored)
	assert_eq(layout.size(), MapResourceLayout.expected_total(MapBiomeProfile.expected_counts(authored)), "authored layout matches resource contract")
	assert_eq(MapOpenness.validate_open_space(authored, layout), PackedStringArray(), "authored Test Valley meets open-space thresholds")
	assert_eq(MapArchetypeRegistry.get_config(&"mainland").base_strategy, &"mainland", "mainland remains the legacy default strategy")
	assert_eq(MapGenerator.generate_for_match(55, &"four", 4, null, &"atlantis").map_type_id, &"mainland", "unknown map id still falls back to mainland")
