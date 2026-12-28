extends "res://tests/framework/test_case.gd"
## Expansion acceptance tests: 4x map areas, fixed size-driven island counts
## (independent of player count), large habitable islands, neutral-island
## resources/fish, fair spawns, determinism and the authored Test Valley.

const SIZES: Array[StringName] = [&"duel", &"four", &"six", &"eight", &"huge"]
const OLD_SIZES: Dictionary = {
	&"duel": Vector2(72.0, 66.0), &"four": Vector2(90.0, 82.0),
	&"six": Vector2(110.0, 100.0), &"eight": Vector2(136.0, 124.0),
	&"huge": Vector2(176.0, 162.0),
}
const NEW_SIZES: Dictionary = {
	&"duel": Vector2(144.0, 132.0), &"four": Vector2(180.0, 164.0),
	&"six": Vector2(220.0, 200.0), &"eight": Vector2(272.0, 248.0),
	&"huge": Vector2(352.0, 324.0),
}
const SEA_TOTAL: Dictionary = {&"duel": 2, &"four": 4, &"six": 6, &"eight": 8, &"huge": 9}
const SEA_PRIMARY: Dictionary = {&"duel": 2, &"four": 4, &"six": 6, &"eight": 8, &"huge": 8}
const ISLAND_TOTAL: Dictionary = {&"duel": 1, &"four": 2, &"six": 3, &"eight": 4, &"huge": 5}

static var _cache: Dictionary = {}


func _map(type_id: StringName, size_id: StringName, seed_value: int, players: int) -> MapDefinition:
	var key: String = "%s|%s|%d|%d" % [String(type_id), String(size_id), seed_value, players]
	if not _cache.has(key):
		_cache[key] = MapGenerator.generate_for_match(seed_value, size_id, players, null, type_id)
	return _cache[key] as MapDefinition


func _layout(definition: MapDefinition) -> Array[Dictionary]:
	return MapGenerator.build_resource_layout(definition)


func test_presets_are_exact_double_linear_and_4x_area() -> void:
	var expected_ring: Dictionary = {&"duel": 37.0, &"four": 52.0, &"six": 67.0, &"eight": 85.0, &"huge": 112.0}
	var expected_subdiv: Dictionary = {&"duel": 40, &"four": 48, &"six": 60, &"eight": 72, &"huge": 84}
	for size_id: StringName in SIZES:
		var preset: Dictionary = MapSizePreset.get_preset(size_id)
		var ground: Vector2 = preset["ground_size"] as Vector2
		var playable: Vector2 = preset["playable_size"] as Vector2
		assert_eq(ground, NEW_SIZES[size_id] as Vector2, "%s exact expanded ground size" % String(size_id))
		assert_eq(playable, ground, "%s playable equals ground" % String(size_id))
		var old: Vector2 = OLD_SIZES[size_id] as Vector2
		assert_almost_eq(ground.x, old.x * 2.0, 0.0001, "%s 2x width" % String(size_id))
		assert_almost_eq(ground.y, old.y * 2.0, 0.0001, "%s 2x depth" % String(size_id))
		assert_almost_eq(ground.x * ground.y, old.x * old.y * 4.0, 0.001, "%s 4x area" % String(size_id))
		assert_almost_eq(float(preset["ring_radius"]), float(expected_ring[size_id]), 0.0001, "%s ring radius" % String(size_id))
		assert_eq(int(preset["subdivisions"]), int(expected_subdiv[size_id]), "%s subdivisions" % String(size_id))
		assert_eq(int(preset["sea_island_count"]), int(SEA_TOTAL[size_id]), "%s fixed sea island count" % String(size_id))
		assert_eq(int(preset["sea_spawn_island_count"]), int(SEA_PRIMARY[size_id]), "%s fixed sea primary count" % String(size_id))
		assert_eq(int(preset["island_count"]), int(ISLAND_TOTAL[size_id]), "%s fixed island archetype count" % String(size_id))
		assert_true(float(preset["sea_spawn_island_radius"]) >= 30.0, "%s large sea spawn island radius" % String(size_id))
		assert_true(float(preset["island_main_radius"]) >= 45.0, "%s large shared main island radius" % String(size_id))
		if int(preset["island_count"]) > 1:
			assert_true(float(preset["island_satellite_radius"]) >= 26.0, "%s large satellite island radius" % String(size_id))


func test_island_counts_are_size_driven_and_player_count_independent() -> void:
	for type_id: StringName in [&"island", &"sea"]:
		for size_id: StringName in SIZES:
			var capacity: int = MapSizePreset.get_capacity(size_id)
			var counts: Array[int] = []
			counts.append(2)
			if capacity != 2:
				counts.append(capacity)
			var reference: MapDefinition = null
			for players: int in counts:
				var definition: MapDefinition = _map(type_id, size_id, 317, players)
				var label: String = "%s/%s/p%d" % [String(type_id), String(size_id), players]
				assert_true(definition.has_ocean(), "%s has ocean" % label)
				if reference == null:
					reference = definition
				else:
					assert_eq(definition.land_centers, reference.land_centers, "%s island centers identical across player counts" % label)
					assert_eq(definition.land_radii, reference.land_radii, "%s island radii identical across player counts" % label)
				var expected_total: int = int(SEA_TOTAL[size_id]) if type_id == &"sea" else int(ISLAND_TOTAL[size_id])
				assert_eq(definition.land_centers.size(), expected_total, "%s fixed total island count (size preset)" % label)
				assert_eq(definition.land_radii.size(), expected_total, "%s radii parallel" % label)
				if type_id == &"sea":
					var primary_count: int = int(SEA_PRIMARY[size_id])
					var central_radius: float = float(MapSizePreset.get_preset(size_id)["sea_central_island_radius"])
					if expected_total > primary_count:
						assert_almost_eq(definition.land_radii[expected_total - 1], central_radius, 0.05, "%s central contested island radius" % label)
					else:
						assert_almost_eq(central_radius, 0.0, 0.001, "%s no central island preset radius" % label)
					assert_eq(definition.spawn_points.size(), players, "%s spawn count" % label)
				else:
					var satellites: int = expected_total - 1
					assert_almost_eq(definition.land_centers[0].distance_to(Vector2.ZERO), 0.0, 0.001, "%s main island centered" % label)
					for island_index: int in range(expected_total):
						if island_index > 0:
							assert_almost_eq(definition.land_radii[island_index], float(MapSizePreset.get_preset(size_id)["island_satellite_radius"]), 0.05, "%s satellite radius" % label)
					for spawn: Vector2 in definition.spawn_points:
						assert_true(spawn.distance_to(definition.land_centers[0]) <= definition.land_radii[0] * 0.95, "%s spawn on shared main island" % label)
					assert_true(MultiplayerMapBuilder._spawns_connected(definition), "%s spawns land-connected on main island" % label)
					assert_true(satellites >= 0, "%s satellite count" % label)


func test_every_habitable_island_has_large_open_buildable_space() -> void:
	var thresholds: Dictionary = MapOpenness.thresholds()
	for type_id: StringName in [&"island", &"sea"]:
		for size_id: StringName in SIZES:
			var capacity: int = MapSizePreset.get_capacity(size_id)
			var definition: MapDefinition = _map(type_id, size_id, 317, capacity)
			var layout: Array[Dictionary] = _layout(definition)
			var label: String = "%s/%s" % [String(type_id), String(size_id)]
			assert_eq(MapGenerator.validate_multiplayer_definition(definition), PackedStringArray(), "%s validates" % label)
			var islands: Array[Dictionary] = MapOpenness.island_metrics(definition, layout)
			assert_eq(islands.size(), definition.land_centers.size(), "%s every island measured" % label)
			for island: Dictionary in islands:
				var tag: String = "%s island %d" % [label, int(island["index"]) + 1]
				assert_true(float(island["radius"]) >= float(thresholds["island_min_radius_min"]), "%s radius %.1f large enough" % [tag, float(island["radius"])])
				assert_true(float(island["open_fraction"]) >= float(thresholds["island_open_fraction_min"]), "%s open fraction %.2f >= %.2f" % [tag, float(island["open_fraction"]), float(thresholds["island_open_fraction_min"])])
				assert_true(float(island["buildable_fraction"]) >= float(thresholds["island_buildable_fraction_min"]), "%s buildable fraction %.2f >= %.2f" % [tag, float(island["buildable_fraction"]), float(thresholds["island_buildable_fraction_min"])])
				assert_true(float(island["blocked_fraction"]) <= float(thresholds["island_blocked_fraction_max"]), "%s blocked fraction bounded" % tag)
				var diameter_key: String = "spawn_island_open_combat_diameter_min" if bool(island["is_spawn"]) else "island_open_combat_diameter_min"
				assert_true(float(island["open_combat_diameter"]) >= float(thresholds[diameter_key]), "%s open combat diameter %.1f >= %.1f" % [tag, float(island["open_combat_diameter"]), float(thresholds[diameter_key])])
			var build: Dictionary = MapOpenness.buildable_space(definition, layout)
			assert_true(float(build["min_clearing_open_fraction"]) >= float(thresholds["spawn_clearing_open_fraction_min"]), "%s spawn clearings open" % label)
			assert_true(int(build["min_clearing_build_slots"]) >= int(thresholds["spawn_clearing_build_slots_min"]), "%s spawn settlements fit" % label)
			assert_eq(MapOpenness.validate_open_space(definition, layout), PackedStringArray(), "%s open-space accepted" % label)


func _fish_near_island(definition: MapDefinition, layout: Array[Dictionary], island_index: int) -> int:
	var center: Vector2 = definition.land_centers[island_index]
	var radius: float = definition.land_radii[island_index]
	var count: int = 0
	for entry: Dictionary in layout:
		if (entry["kind"] as StringName) != &"fish":
			continue
		var pos: Vector2 = entry["pos"] as Vector2
		if MapArchetypeBuilder._nearest_land_index(definition, pos) != island_index:
			continue
		if pos.distance_to(center) <= radius * 1.2 + 8.0:
			count += 1
	return count


func test_extra_neutral_islands_have_resources_valid_positions_and_fish() -> void:
	var cases: Array = [
		[&"sea", &"four", 2], [&"sea", &"huge", 2], [&"island", &"four", 2], [&"island", &"huge", 2],
	]
	for case_data: Array in cases:
		var type_id: StringName = case_data[0] as StringName
		var size_id: StringName = case_data[1] as StringName
		var players: int = int(case_data[2])
		var definition: MapDefinition = _map(type_id, size_id, 317, players)
		var layout: Array[Dictionary] = _layout(definition)
		var label: String = "%s/%s/p%d" % [String(type_id), String(size_id), players]
		var neutral: Array[int] = MapBiomeProfile.neutral_island_indices(definition)
		assert_true(neutral.size() >= 1, "%s has extra neutral islands (%d)" % [label, neutral.size()])
		for island_index: int in neutral:
			var tag: String = "%s neutral island %d" % [label, island_index]
			var center: Vector2 = definition.land_centers[island_index]
			var radius: float = definition.land_radii[island_index]
			var tree_count: int = 0
			var buildable_spot: bool = false
			for entry: Dictionary in layout:
				if (entry["kind"] as StringName) == &"fish":
					continue
				var pos: Vector2 = entry["pos"] as Vector2
				if pos.distance_to(center) <= radius * 0.98:
					if (entry["kind"] as StringName) == &"tree":
						tree_count += 1
					elif MapOpenness.is_site_buildable(definition, layout, pos, MapOpenness.BUILDABLE_FOOTPRINT_HALF):
						buildable_spot = true
			assert_true(tree_count >= 8, "%s holds a neutral woodline (%d trees)" % [tag, tree_count])
			var zone_on_island: bool = false
			for zone_index: int in range(definition.forest_centers.size()):
				var zone_center: Vector2 = definition.forest_centers[zone_index]
				if zone_center.distance_to(center) <= radius * 0.95:
					zone_on_island = true
					break
			assert_true(zone_on_island, "%s carries a neutral forest zone" % tag)
			assert_true(_fish_near_island(definition, layout, island_index) >= 1, "%s has a fish shoal off its coast" % tag)
			# A valid buildable/landing position exists on the neutral island.
			for ring: float in [0.0, 0.35, 0.6]:
				for step: int in range(8):
					var offset := Vector2(cos(float(step) * TAU / 8.0), sin(float(step) * TAU / 8.0)) * radius * ring
					if MapOpenness.is_site_buildable(definition, layout, center + offset, MapOpenness.BUILDABLE_FOOTPRINT_HALF):
						buildable_spot = true
						break
				if buildable_spot:
					break
			assert_true(buildable_spot, "%s has valid buildable positions" % tag)


func test_sea_spawns_are_fair_team_paired_and_ships_have_channels() -> void:
	for size_id: StringName in SIZES:
		var capacity: int = MapSizePreset.get_capacity(size_id)
		var definition: MapDefinition = _map(&"sea", size_id, 317, capacity)
		var label: String = "sea/%s" % String(size_id)
		var primary_count: int = int(SEA_PRIMARY[size_id])
		var slots: Array[int] = MapArchetypeBuilder.select_sea_spawn_island_slots(primary_count, capacity)
		assert_eq(slots.size(), capacity, "%s one spawn slot per player" % label)
		var used: Dictionary = {}
		for slot: int in slots:
			assert_false(used.has(slot), "%s distinct spawn island slots" % label)
			used[slot] = true
		if capacity % 2 == 0:
			for index: int in range(capacity / 2):
				var island_a: int = slots[index]
				var island_b: int = slots[index + capacity / 2]
				var center: Vector2 = definition.playable_bounds.position + definition.playable_bounds.size * 0.5
				var dir_a: Vector2 = (definition.land_centers[island_a] - center).normalized()
				var dir_b: Vector2 = (definition.land_centers[island_b] - center).normalized()
				assert_true(dir_a.dot(dir_b) <= -0.9, "%s paired team slots face opposite islands" % label)
		for spawn_index: int in range(definition.spawn_points.size()):
			var spawn: Vector2 = definition.spawn_points[spawn_index]
			assert_true(TerrainShape.is_land(definition, spawn.x, spawn.y), "%s spawn on dry island" % label)
			for other: int in range(spawn_index + 1, definition.spawn_points.size()):
				assert_true(spawn.distance_to(definition.spawn_points[other]) > definition.land_radii[0] * 1.5, "%s spawns on separate large islands" % label)
		# Every pair of adjacent islands is separated by a real ocean channel.
		for island_index: int in range(primary_count):
			var next_index: int = (island_index + 1) % primary_count
			var a: Vector2 = definition.land_centers[island_index]
			var b: Vector2 = definition.land_centers[next_index]
			var radius: float = definition.land_radii[island_index]
			assert_greater(a.distance_to(b), (radius + definition.land_radii[next_index]) * 1.06, "%s islands %d/%d separated by ocean channel" % [label, island_index, next_index])
			var midpoint: Vector2 = a.lerp(b, 0.5)
			if midpoint.distance_to(a) > radius * 1.1:
				assert_true(TerrainShape.is_ocean(definition, midpoint.x, midpoint.y), "%s channel midpoint is navigable ocean" % label)
		assert_false(MultiplayerMapBuilder._spawns_connected(definition), "%s sea crossings are naval-only" % label)
	# Island satellites stay separated from the shared main island by ocean.
	for size_id: StringName in SIZES:
		var definition: MapDefinition = _map(&"island", size_id, 317, MapSizePreset.get_capacity(size_id))
		for island_index: int in range(1, definition.land_centers.size()):
			var main_center: Vector2 = definition.land_centers[0]
			var sat_center: Vector2 = definition.land_centers[island_index]
			var gap: float = sat_center.distance_to(main_center) - definition.land_radii[0] - definition.land_radii[island_index]
			assert_true(gap >= 5.0, "island/%s satellite %d ship channel gap %.1f >= 5" % [String(size_id), island_index, gap])


func test_island_and_sea_generation_is_deterministic_and_seed_sensitive() -> void:
	for type_id: StringName in [&"island", &"sea"]:
		var first: MapDefinition = _map(type_id, &"four", 317, 4)
		var repeat: MapDefinition = MapGenerator.generate_for_match(317, &"four", 4, null, type_id)
		for field: StringName in [&"land_centers", &"land_radii", &"spawn_points", &"forest_centers", &"forest_radii", &"mountain_centers", &"hill_centers"]:
			assert_eq(first.get(field), repeat.get(field), "%s deterministic %s" % [String(type_id), String(field)])
		assert_eq(_layout(first), _layout(repeat), "%s deterministic layout" % String(type_id))
		var other: MapDefinition = MapGenerator.generate_for_match(4243, &"four", 4, null, type_id)
		assert_eq(other.land_centers.size(), first.land_centers.size(), "%s same fixed island count across seeds" % String(type_id))
		assert_true(other.forest_centers != first.forest_centers, "%s seed changes woodlines" % String(type_id))
		assert_true(other.spawn_points != first.spawn_points or other.land_centers != first.land_centers, "%s seed changes island/spawn placement" % String(type_id))


func test_authored_test_valley_is_expanded_and_valid() -> void:
	var authored: MapDefinition = load("res://data/maps/test_valley.tres") as MapDefinition
	assert_not_null(authored)
	if authored == null:
		return
	assert_eq(authored.ground_size, Vector2(144.0, 132.0), "authored Test Valley 144x132")
	assert_eq(authored.playable_bounds, Rect2(-72.0, -66.0, 144.0, 132.0), "authored playable bounds full ground")
	assert_eq(authored.terrain_subdivisions, 40, "authored terrain subdivisions")
	assert_eq(authored.mountain_centers.size(), 2, "authored Test Valley has 2 peaks")
	assert_eq(authored.hill_centers.size(), 2, "authored Test Valley has 2 hills")
	assert_eq(authored.forest_centers.size(), MapBiomeProfile.expected_forest_zone_count(authored), "authored canonical woodline zones + wild zones")
	for index: int in range(authored.mountain_centers.size()):
		assert_true(TerrainShape.is_terrain_blocked(authored, authored.mountain_centers[index].x, authored.mountain_centers[index].y), "peak %d impassable" % index)
		assert_true(authored.mountain_heights[index] >= 6.0 and authored.mountain_heights[index] <= 12.0, "peak %d snow-cap height" % index)
	for index: int in range(authored.hill_centers.size()):
		assert_true(authored.hill_heights[index] / authored.hill_radii[index] <= 0.22, "hill %d gentle" % index)
	var generated: MapDefinition = MapGenerator.create_definition(317)
	assert_eq(authored.spawn_position, generated.spawn_position, "authored canonical spawn")
	assert_eq(authored.opposing_spawn, generated.opposing_spawn, "authored canonical opposing spawn")
	assert_eq(authored.forest_centers, generated.forest_centers, "authored canonical forests")
	assert_eq(_layout(authored), _layout(generated), "authored canonical resource layout")
	assert_eq(MapOpenness.validate_open_space(authored), PackedStringArray(), "authored valley meets open-space thresholds")
