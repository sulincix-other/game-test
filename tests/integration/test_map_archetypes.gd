extends "res://tests/framework/test_case.gd"
## Modular map archetype integration tests: registry contract, dispatch,
## generation validity across presets, land/water rules and ocean/pond queries.

const PRESETS: Array[StringName] = [&"duel", &"four", &"six", &"eight", &"huge"]
const SHAPE_SIZES: Array[StringName] = [&"duel", &"four", &"eight"]

static var _cache: Dictionary = {}


func _cached(type_id: StringName, size_id: StringName, seed_value: int, count: int) -> MapDefinition:
	var key: String = "%s|%s|%d|%d" % [String(type_id), String(size_id), seed_value, count]
	if not _cache.has(key):
		_cache[key] = MapGenerator.generate_for_match(seed_value, size_id, count, null, type_id)
	return _cache[key] as MapDefinition
const ARCHETYPES: Array[StringName] = [
	&"mainland", &"ponds", &"island", &"sea", &"oasis",
	&"highlands", &"riverlands", &"twin_lakes", &"badlands", &"marshlands",
]
const LAYOUT_FIELDS: Array[StringName] = [
	&"spawn_points", &"spawn_position", &"opposing_spawn", &"water_center",
	&"water_radius", &"river_points", &"river_width", &"ford_points",
	&"extra_water_centers", &"extra_water_radii", &"land_centers", &"land_radii",
	&"ridge_centers", &"ridge_radius", &"ridge_height", &"pass_points",
	&"forest_centers", &"forest_radii", &"forest_themes", &"terrain_seed",
	&"biome", &"map_size_id", &"map_type_id", &"player_capacity",
	&"ground_size", &"playable_bounds",
	&"mountain_centers", &"mountain_radii", &"mountain_heights",
	&"hill_centers", &"hill_radii", &"hill_heights",
]


func test_registry_ids_order_and_normalization() -> void:
	assert_eq(MapArchetypeRegistry.DEFAULT_ID, &"mainland")
	assert_eq(MapArchetypeRegistry.get_ids(), ARCHETYPES)
	assert_eq(MapArchetypeRegistry.normalize(&""), &"mainland")
	assert_eq(MapArchetypeRegistry.normalize(&"unknown_type"), &"mainland")
	for type_id: StringName in ARCHETYPES:
		assert_eq(MapArchetypeRegistry.normalize(type_id), type_id)
		var archetype: MapArchetype = MapArchetypeRegistry.get_archetype(type_id)
		assert_not_null(archetype, "archetype %s exists" % String(type_id))
		assert_eq(archetype.get_id(), type_id)
		assert_true(not archetype.get_display_name().is_empty(), "label %s" % String(type_id))
		assert_true(not archetype.get_description().is_empty(), "description %s" % String(type_id))
		assert_true(archetype.get_tags().size() > 0, "tags %s" % String(type_id))
		assert_eq(MapArchetypeRegistry.get_label(type_id), archetype.get_display_name())
		assert_eq(MapArchetypeRegistry.get_description(type_id), archetype.get_description())
		assert_eq(MapArchetypeRegistry.get_tags(type_id), archetype.get_tags())
		_assert_preview_contract(type_id, MapArchetypeRegistry.get_preview(type_id))


func _assert_preview_contract(type_id: StringName, preview: Dictionary) -> void:
	for key: String in ["kind", "land", "water", "river", "accent"]:
		assert_true(preview.has(key), "%s preview has %s" % [String(type_id), key])
	assert_eq(preview.get("kind") as StringName, type_id)
	assert_true(preview.get("accent") is Color, "%s accent is Color" % String(type_id))
	assert_true(preview.get("river") is PackedVector2Array, "%s river is PackedVector2Array" % String(type_id))
	for list_key: String in ["land", "water"]:
		var entries: Array = preview.get(list_key) as Array
		for entry: Dictionary in entries:
			var center: Vector2 = entry.get("center", Vector2.ZERO) as Vector2
			var radius: float = float(entry.get("radius", 0.0))
			assert_true(absf(center.x) <= 1.0 and absf(center.y) <= 1.0, "%s preview center in [-1,1]" % String(type_id))
			assert_true(radius > 0.0 and radius <= 1.2, "%s preview radius positive" % String(type_id))
	if type_id == &"island" or type_id == &"sea":
		assert_true((preview.get("land") as Array).size() >= 1, "%s preview shows land" % String(type_id))
	# AoE2-referenced preview metadata (optional, backwards compatible).
	var biome_value: Variant = preview.get("biome")
	assert_true(biome_value is StringName and MapBiomeProfile.TREE_PROFILES.has(biome_value as StringName), "%s preview biome valid" % String(type_id))
	assert_true(preview.get("biome_label") is String and not String(preview.get("biome_label")).is_empty(), "%s preview biome_label" % String(type_id))
	assert_true(preview.get("land_color") is Color, "%s preview land_color is Color" % String(type_id))
	assert_true(preview.get("water_color") is Color, "%s preview water_color is Color" % String(type_id))
	var features_value: Variant = preview.get("features")
	assert_true(features_value is Array and not (features_value as Array).is_empty(), "%s preview features non-empty" % String(type_id))
	for feature: Variant in (features_value as Array):
		assert_true(feature is String and not String(feature).is_empty(), "%s preview feature is String" % String(type_id))
	assert_true(preview.get("recommended_players") is String and not String(preview.get("recommended_players")).is_empty(), "%s preview recommended_players" % String(type_id))
	assert_eq(MapArchetypeRegistry.get_biome(type_id), biome_value as StringName, "%s registry biome accessor" % String(type_id))
	assert_eq(MapArchetypeRegistry.get_biome_label(type_id), String(preview.get("biome_label")), "%s registry biome label accessor" % String(type_id))
	assert_eq(MapArchetypeRegistry.get_land_color(type_id), preview.get("land_color") as Color, "%s registry land color accessor" % String(type_id))
	assert_eq(MapArchetypeRegistry.get_water_color(type_id), preview.get("water_color") as Color, "%s registry water color accessor" % String(type_id))
	assert_eq(MapArchetypeRegistry.get_recommended_players(type_id), String(preview.get("recommended_players")), "%s registry recommended players accessor" % String(type_id))
	assert_eq(MapArchetypeRegistry.get_features(type_id).size(), (features_value as Array).size(), "%s registry features accessor" % String(type_id))
	assert_eq(MapTypeCatalog.get_biome(type_id), biome_value as StringName, "%s catalog biome accessor" % String(type_id))
	assert_eq(MapTypeCatalog.get_biome_label(type_id), String(preview.get("biome_label")), "%s catalog biome label accessor" % String(type_id))
	assert_eq(MapTypeCatalog.get_land_color(type_id), preview.get("land_color") as Color, "%s catalog land color accessor" % String(type_id))
	assert_eq(MapTypeCatalog.get_water_color(type_id), preview.get("water_color") as Color, "%s catalog water color accessor" % String(type_id))
	assert_eq(MapTypeCatalog.get_recommended_players(type_id), String(preview.get("recommended_players")), "%s catalog recommended players accessor" % String(type_id))
	assert_eq(MapTypeCatalog.get_features(type_id).size(), (features_value as Array).size(), "%s catalog features accessor" % String(type_id))


func test_generate_dispatch_defaults_to_mainland() -> void:
	for size_id: StringName in [&"duel", &"four", &"six"]:
		var count: int = MapSizePreset.get_capacity(size_id)
		var default_map: MapDefinition = _cached(&"mainland", size_id, 317, count)
		var explicit_map: MapDefinition = _cached(&"mainland", size_id, 317, count)
		var unknown_map: MapDefinition = _cached(&"atlantis", size_id, 317, count)
		for label: String in ["explicit", "unknown"]:
			var other: MapDefinition = explicit_map if label == "explicit" else unknown_map
			assert_eq(other.map_type_id, &"mainland", "%s %s type id" % [String(size_id), label])
			for field: StringName in LAYOUT_FIELDS:
				assert_eq(other.get(field), default_map.get(field), "%s %s %s" % [String(size_id), label, String(field)])
			assert_eq(MapGenerator.build_resource_layout(other), MapGenerator.build_resource_layout(default_map), "%s %s layout" % [String(size_id), label])
		assert_eq(default_map.map_type_id, &"mainland")
		assert_false(default_map.has_ocean(), "mainland has no ocean")
		assert_false(default_map.has_ponds(), "mainland has no extra ponds")


func test_all_archetypes_generate_valid_maps_for_every_preset() -> void:
	for type_id: StringName in ARCHETYPES:
		for size_id: StringName in PRESETS:
			var capacity: int = MapSizePreset.get_capacity(size_id)
			var definition: MapDefinition = _cached(type_id, size_id, 317, capacity)
			var errors: PackedStringArray = MapGenerator.validate_multiplayer_definition(definition)
			assert_eq(errors, PackedStringArray(), "%s %s validates" % [String(type_id), String(size_id)])
			assert_eq(definition.map_type_id, type_id, "%s %s type id" % [String(type_id), String(size_id)])
			assert_eq(definition.map_size_id, size_id)
			assert_eq(definition.player_capacity, capacity)
			assert_eq(definition.spawn_points.size(), capacity, "%s %s spawn count" % [String(type_id), String(size_id)])
			assert_eq(definition.spawn_position, Vector3(definition.spawn_points[0].x, 0.0, definition.spawn_points[0].y))
			assert_eq(definition.opposing_spawn, Vector3(definition.spawn_points[1].x, 0.0, definition.spawn_points[1].y))
			assert_true(definition.has_mountains(), "%s %s carries mountains" % [String(type_id), String(size_id)])
			assert_true(definition.has_hills(), "%s %s carries hills" % [String(type_id), String(size_id)])
			for mountain_index: int in range(definition.mountain_centers.size()):
				var peak: Vector2 = definition.mountain_centers[mountain_index]
				assert_true(TerrainShape.is_terrain_blocked(definition, peak.x, peak.y), "%s %s peak %d centre is impassable" % [String(type_id), String(size_id), mountain_index])


func test_all_archetypes_are_deterministic_and_seed_sensitive() -> void:
	for type_id: StringName in ARCHETYPES:
		var first: MapDefinition = _cached(type_id, &"four", 317, 4)
		var second: MapDefinition = MapGenerator.generate_for_match(317, &"four", 4, null, type_id)
		for field: StringName in LAYOUT_FIELDS:
			assert_eq(first.get(field), second.get(field), "%s deterministic %s" % [String(type_id), String(field)])
		assert_eq(MapGenerator.build_resource_layout(first), MapGenerator.build_resource_layout(second), "%s deterministic layout" % String(type_id))
		var other: MapDefinition = MapGenerator.generate_for_match(4243, &"four", 4, null, type_id)
		var differing: int = 0
		for field: StringName in [&"spawn_points", &"water_center", &"extra_water_centers", &"river_points", &"land_radii", &"ridge_centers", &"forest_centers"]:
			if first.get(field) != other.get(field):
				differing += 1
		assert_true(differing >= 2, "%s different seeds differ in >= 2 aspects" % String(type_id))


func test_spawns_and_resources_respect_land_and_water() -> void:
	for type_id: StringName in ARCHETYPES:
		for size_id: StringName in [&"duel", &"four"]:
			var count: int = MapSizePreset.get_capacity(size_id)
			var definition: MapDefinition = _cached(type_id, size_id, 317, count)
			for spawn: Vector2 in definition.spawn_points:
				assert_true(not TerrainShape.is_water(definition, spawn.x, spawn.y, 0.0), "%s spawn dry" % String(type_id))
				assert_true(not TerrainShape.is_ford(definition, spawn.x, spawn.y), "%s spawn not ford" % String(type_id))
			var layout: Array[Dictionary] = MapGenerator.build_resource_layout(definition)
			var expected_total: int = MapResourceLayout.expected_total(MapBiomeProfile.expected_counts(definition))
			assert_eq(layout.size(), expected_total, "%s %s layout total" % [String(type_id), String(size_id)])
			assert_false(MapGenerator.validate_multiplayer_definition(definition).size() > 0, "%s %s validates with layout contract" % [String(type_id), String(size_id)])
			var fish: int = 0
			var land: int = 0
			for entry: Dictionary in layout:
				var kind: StringName = entry["kind"] as StringName
				var pos: Vector2 = entry["pos"] as Vector2
				if kind == &"fish":
					fish += 1
					assert_true(TerrainShape.is_naval_water(definition, pos.x, pos.y, 0.5), "%s fish in naval water" % String(type_id))
					assert_false(TerrainShape.is_river(definition, pos.x, pos.y), "%s fish not in river" % String(type_id))
				else:
					land += 1
					assert_true(not TerrainShape.is_water(definition, pos.x, pos.y, 0.0), "%s %s node on dry land" % [String(type_id), String(kind)])
					assert_true(definition.playable_bounds.grow(-1.2).has_point(pos), "%s %s node inside bounds" % [String(type_id), String(kind)])
			assert_true(fish >= 3 and land > 0, "%s has both land and fish nodes" % String(type_id))


func test_ponds_and_oasis_water_shapes() -> void:
	for type_id: StringName in [&"ponds", &"oasis"]:
		for size_id: StringName in SHAPE_SIZES:
			var count: int = MapSizePreset.get_capacity(size_id)
			var definition: MapDefinition = _cached(type_id, size_id, 317, count)
			assert_eq(definition.water_radius, 0.0, "%s %s has no main lake" % [String(type_id), String(size_id)])
			assert_true(definition.has_ponds(), "%s %s has ponds" % [String(type_id), String(size_id)])
			assert_false(definition.has_ocean(), "%s %s has no ocean" % [String(type_id), String(size_id)])
			var pond_count: int = definition.extra_water_centers.size()
			assert_true(pond_count >= 2 and pond_count <= 4, "%s %s pond count 2..4" % [String(type_id), String(size_id)])
			assert_eq(pond_count, MapArchetypeBuilder.pond_count_for(size_id, type_id == &"oasis"))
			var bodies: Array[Dictionary] = definition.get_water_bodies()
			assert_eq(bodies.size(), pond_count, "water bodies list all ponds")
			for body: Dictionary in bodies:
				assert_eq(body["kind"] as StringName, &"pond")
			for spawn: Vector2 in definition.spawn_points:
				assert_true(not TerrainShape.is_pond(definition, spawn.x, spawn.y), "%s spawn not in pond" % String(type_id))
				assert_true(TerrainShape.pond_distance(definition, spawn.x, spawn.y) >= 4.5, "%s spawn clear of ponds" % String(type_id))
			for index: int in range(pond_count):
				var center: Vector2 = definition.extra_water_centers[index]
				assert_true(TerrainShape.is_pond(definition, center.x, center.y), "%s pond center is water" % String(type_id))
				assert_true(TerrainShape.is_naval_water(definition, center.x, center.y), "%s pond is naval water" % String(type_id))
				var reservoir: float = definition.extra_water_radii[index]
				assert_true(TerrainShape.is_pond(definition, center.x, center.y, maxf(reservoir - 1.4, 0.5)), "pond has interior")
			if type_id == &"oasis":
				assert_eq(definition.biome, &"desert", "oasis biome is desert")
			_assert_shore_queries(definition)


func test_island_water_shapes_and_land_connectivity() -> void:
	for size_id: StringName in SHAPE_SIZES:
		var count: int = MapSizePreset.get_capacity(size_id)
		var definition: MapDefinition = _cached(&"island", size_id, 317, count)
		assert_true(definition.has_ocean(), "island %s has ocean" % String(size_id))
		var preset: Dictionary = MapSizePreset.get_preset(size_id)
		assert_eq(definition.land_centers.size(), int(preset["island_count"]), "island %s fixed size-driven island count" % String(size_id))
		assert_almost_eq(definition.land_radii[0], float(preset["island_main_radius"]), 0.05, "island %s main island radius preset" % String(size_id))
		if definition.land_centers.size() > 1:
			assert_almost_eq(definition.land_radii[1], float(preset["island_satellite_radius"]), 0.05, "island %s satellite radius preset" % String(size_id))
		for spawn: Vector2 in definition.spawn_points:
			assert_true(spawn.distance_to(definition.land_centers[0]) <= definition.land_radii[0] * 0.95, "island %s spawn on shared main island" % String(size_id))
		assert_eq(definition.water_radius, 0.0)
		assert_eq(definition.river_points.size(), 0)
		var center: Vector2 = definition.playable_bounds.position + definition.playable_bounds.size * 0.5
		assert_true(TerrainShape.is_land(definition, center.x, center.y), "island center is land")
		assert_false(TerrainShape.is_ocean(definition, center.x, center.y), "island center not ocean")
		for spawn: Vector2 in definition.spawn_points:
			assert_true(TerrainShape.is_land(definition, spawn.x, spawn.y), "island spawn on land")
			assert_true(TerrainShape.ocean_distance(definition, spawn.x, spawn.y) <= -4.0, "island spawn well inland")
		for corner: Vector2 in MultiplayerMapValidator._corner_samples(definition.playable_bounds):
			assert_true(TerrainShape.is_ocean(definition, corner.x, corner.y), "island corner is ocean")
			assert_true(TerrainShape.is_naval_water(definition, corner.x, corner.y), "island ocean is naval water")
		assert_true(MultiplayerMapBuilder._spawns_connected(definition), "island %s land-connected" % String(size_id))
		var bodies: Array[Dictionary] = definition.get_water_bodies()
		assert_eq(bodies.size(), 1)
		assert_eq(bodies[0]["kind"] as StringName, &"ocean")
		assert_eq(int(bodies[0]["islands"]), int(preset["island_count"]), "island %s ocean body advertises all islands" % String(size_id))
		assert_eq(definition.get_land_bodies().size(), int(preset["island_count"]), "island %s land bodies include satellites" % String(size_id))
		_assert_shore_queries(definition)


func test_sea_island_archipelago_requires_naval_crossing() -> void:
	for size_id: StringName in SHAPE_SIZES:
		var count: int = MapSizePreset.get_capacity(size_id)
		var definition: MapDefinition = _cached(&"sea", size_id, 317, count)
		assert_true(definition.has_ocean(), "sea %s has ocean" % String(size_id))
		var sea_preset: Dictionary = MapSizePreset.get_preset(size_id)
		assert_eq(definition.land_centers.size(), int(sea_preset["sea_island_count"]), "sea %s fixed size-driven island count" % String(size_id))
		assert_true(definition.land_centers.size() >= count, "sea %s at least one island per spawn" % String(size_id))
		for land_index: int in range(definition.land_centers.size()):
			assert_true(definition.land_radii[land_index] >= 24.0, "sea %s island %d is large" % [String(size_id), land_index])
		var spawn_to_island: Array[int] = []
		for spawn: Vector2 in definition.spawn_points:
			assert_true(TerrainShape.is_land(definition, spawn.x, spawn.y), "sea spawn on land")
			var nearest: int = -1
			var best: float = INF
			for index: int in range(definition.land_centers.size()):
				var d: float = spawn.distance_to(definition.land_centers[index])
				if d < best:
					best = d
					nearest = index
			assert_true(nearest >= 0 and best <= definition.land_radii[nearest] * 0.3, "sea spawn belongs to an island")
			assert_false(spawn_to_island.has(nearest), "sea spawns use distinct islands")
			spawn_to_island.append(nearest)
		assert_false(MultiplayerMapBuilder._spawns_connected(definition), "sea %s needs boats to cross" % String(size_id))
		var center: Vector2 = definition.playable_bounds.position + definition.playable_bounds.size * 0.5
		var first_island: Vector2 = definition.land_centers[spawn_to_island[0]]
		var toward: Vector2 = first_island - center
		var channel: Vector2 = first_island - toward.normalized() * (definition.land_radii[spawn_to_island[0]] * 1.12 + 1.4)
		assert_true(TerrainShape.is_ocean(definition, channel.x, channel.y, 0.0), "sea %s has an ocean channel toward spawn island" % String(size_id))
		var corners_ocean: int = 0
		for corner: Vector2 in MultiplayerMapValidator._corner_samples(definition.playable_bounds):
			if TerrainShape.is_ocean(definition, corner.x, corner.y):
				corners_ocean += 1
		assert_eq(corners_ocean, 4, "sea corners are ocean")
		_assert_shore_queries(definition)


func _assert_shore_queries(definition: MapDefinition) -> void:
	assert_true(definition.has_water(), "map has water")
	assert_true(is_equal_approx(TerrainShape.water_surface_y(definition), definition.water_level), "water surface at water_level")
	var spawn: Vector2 = definition.spawn_points[0]
	var shore: Vector2 = TerrainShape.nearest_water_point(definition, spawn)
	assert_true(is_finite(shore.x) and is_finite(shore.y), "nearest water point finite")
	assert_true(not TerrainShape.is_water(definition, spawn.x, spawn.y, 0.0), "spawn not water")
	assert_true(TerrainShape.is_water(definition, shore.x, shore.y, -0.9), "nearest water point sits on shoreline")


func test_terrain_shape_ocean_and_pond_heights() -> void:
	var island: MapDefinition = _cached(&"island", &"four", 317, 4)
	var center: Vector2 = island.playable_bounds.position + island.playable_bounds.size * 0.5
	var plateau: float = TerrainShape.height_at(island, center.x, center.y)
	assert_true(plateau > island.water_level and plateau < island.water_level + island.land_elevation + 1.6, "island interior sits above sea level")
	var deep_corners: int = 0
	for corner: Vector2 in MultiplayerMapValidator._corner_samples(island.playable_bounds):
		assert_true(TerrainShape.is_ocean(island, corner.x, corner.y), "island map corners open into the ocean")
		var depth: float = TerrainShape.height_at(island, corner.x, corner.y)
		assert_true(depth <= island.water_level + 0.02, "island ocean corner is flooded water")
		if depth <= island.water_level - island.water_depth + 0.02:
			deep_corners += 1
	assert_true(deep_corners >= 1, "island map keeps deep seabed corners away from satellites (deep=%d)" % deep_corners)
	var primary_spawn: Vector2 = island.spawn_points[0]
	assert_almost_eq(TerrainShape.height_at(island, primary_spawn.x, primary_spawn.y), 0.0, 0.03, "island spawn pad flat at 0")
	for spawn: Vector2 in island.spawn_points:
		assert_true(TerrainShape.height_at(island, spawn.x, spawn.y) > island.water_level + 0.05, "island spawn sits above sea level")
	var ponds: MapDefinition = _cached(&"ponds", &"four", 317, 4)
	for index: int in range(ponds.extra_water_centers.size()):
		var pond_center: Vector2 = ponds.extra_water_centers[index]
		var bed: float = TerrainShape.height_at(ponds, pond_center.x, pond_center.y)
		assert_true(bed <= ponds.water_level - ponds.water_depth + 0.02, "pond bed below water")
		assert_true(TerrainShape.is_pond(ponds, pond_center.x, pond_center.y), "pond query inside")
		assert_true(not TerrainShape.is_ocean(ponds, pond_center.x, pond_center.y), "pond map has no ocean")
	var dry_spawn: Vector2 = ponds.spawn_points[0]
	assert_false(TerrainShape.is_pond(ponds, dry_spawn.x, dry_spawn.y), "spawn not in pond")
	assert_true(TerrainShape.height_at(ponds, dry_spawn.x, dry_spawn.y) < 0.05, "pond spawn pad flat")


func test_ponds_and_oasis_and_island_stay_open_field() -> void:
	for type_id: StringName in [&"ponds", &"oasis", &"island"]:
		for size_id: StringName in SHAPE_SIZES:
			var count: int = MapSizePreset.get_capacity(size_id)
			var definition: MapDefinition = _cached(type_id, size_id, 317, count)
			var metrics: Dictionary = MapOpenness.metrics(definition)
			assert_true(float(metrics["central_plain_open_fraction"]) > 0.995, "%s %s central plain open" % [String(type_id), String(size_id)])
			var expected_zones: int = MapBiomeProfile.expected_forest_zone_count(definition)
			assert_eq(int(metrics["forest_zone_count"]), expected_zones, "%s %s woodline zones follow size/neutral contract" % [String(type_id), String(size_id)])
			if type_id == &"island":
				assert_true(float(metrics["blocked_fraction"]) > 0.15, "island %s ocean blocks outer ring" % String(size_id))
				var island_open: Array[Dictionary] = MapOpenness.island_metrics(definition)
				assert_eq(island_open.size(), int(MapSizePreset.get_preset(size_id)["island_count"]), "island %s every island measured" % String(size_id))
				for island: Dictionary in island_open:
					assert_true(float(island["open_fraction"]) > 0.55, "island %s island %d interior open" % [String(size_id), int(island["index"])])
					assert_true(float(island["buildable_fraction"]) > 0.22, "island %s island %d buildable" % [String(size_id), int(island["index"])])
			else:
				assert_true(float(metrics["open_area_fraction"]) > 0.80, "%s %s mostly open" % [String(type_id), String(size_id)])
				assert_true(float(metrics["min_spawn_lane_width"]) > 10.0, "%s %s wide spawn lane" % [String(type_id), String(size_id)])
				assert_true(float(metrics["blocked_fraction"]) > 0.0, "%s %s has water obstacles" % [String(type_id), String(size_id)])


func test_map_definition_validates_archetype_fields() -> void:
	var base: MapDefinition = MapGenerator._default_template()
	assert_true(base.validate().is_empty(), "default template valid")
	base.map_type_id = &"atlantis"
	assert_true(not base.validate().is_empty(), "unknown map_type_id rejected")
	var ponds: MapDefinition = _cached(&"ponds", &"four", 317, 4)
	var broken_ponds: MapDefinition = ponds.duplicate(true)
	broken_ponds.extra_water_radii = PackedFloat32Array([3.0])
	assert_true(not broken_ponds.validate().is_empty(), "mismatched extra_water_radii rejected")
	var ocean: MapDefinition = _cached(&"island", &"four", 317, 4)
	var broken_ocean: MapDefinition = ocean.duplicate(true)
	broken_ocean.land_radii = PackedFloat32Array()
	assert_true(not broken_ocean.validate().is_empty(), "mismatched land_radii rejected")
	var moved_island: MapDefinition = ocean.duplicate(true)
	moved_island.land_centers = PackedVector2Array([Vector2(999.0, 0.0)])
	assert_true(not moved_island.validate().is_empty(), "land center outside playable bounds rejected")
	var valley: MapDefinition = load("res://data/maps/test_valley.tres") as MapDefinition
	assert_not_null(valley, "authored Test Valley loads")
	assert_true(valley.validate().is_empty(), "authored Test Valley validates")
	assert_eq(valley.map_type_id, &"mainland")
	assert_false(valley.has_ocean())
	assert_false(valley.has_ponds())
	assert_eq(valley.get_water_bodies().size(), 1)
	assert_eq(valley.get_water_bodies()[0]["kind"] as StringName, &"lake")
