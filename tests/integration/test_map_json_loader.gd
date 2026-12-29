extends "res://tests/framework/test_case.gd"

const FROM_JSON = preload("res://scripts/domain/maps/map_definition_from_json.gd")
const TO_JSON = preload("res://scripts/domain/maps/map_definition_to_json.gd")
const GEN = preload("res://scripts/domain/maps/map_generator.gd")


func test_load_maps_library() -> void:
	var library = FROM_JSON.load_maps_library()
	assert_not_null(library, "Library should load")
	assert_true(library.has("maps"), "Library should have maps key")
	var maps = library.get("maps", [])
	assert_true(maps.size() > 0, "Library should have at least one map")


func test_get_all_map_ids() -> void:
	var ids = FROM_JSON.get_all_map_ids()
	assert_true(ids.size() > 0, "Should have map IDs")
	assert_true(ids.has("mainland"), "Should have mainland")
	assert_true(ids.has("ponds"), "Should have ponds")


func test_get_map_by_id() -> void:
	var map_data = FROM_JSON.get_map_by_id("mainland")
	assert_not_null(map_data, "Map should be found")
	assert_eq(map_data.get("display_name"), MapArchetypeRegistry.get_label(&"mainland"), "Display name should match registry")
	assert_eq(map_data.get("player_capacity"), 2, "Player capacity should be 2")


func test_create_map_definition_mainland() -> void:
	var definition = FROM_JSON.create_map_definition("mainland")
	assert_not_null(definition, "Definition should be created")
	assert_eq(definition.map_id, &"mainland", "Map ID should match")
	assert_eq(definition.display_name, MapArchetypeRegistry.get_label(&"mainland"), "Display name should match registry")
	assert_eq(definition.player_capacity, 2, "Player capacity should match")
	assert_eq(definition.biome, &"meadow", "Biome should be meadow")


func test_definition_has_water() -> void:
	var definition = FROM_JSON.create_map_definition("mainland")
	assert_true(definition.has_water(), "Map should have water")
	assert_greater(definition.water_radius, 0.0, "Lake should have radius")
	assert_true(definition.has_river(), "Map should have river")


func test_definition_has_forests() -> void:
	var definition = FROM_JSON.create_map_definition("mainland")
	assert_true(definition.forest_centers.size() > 0, "Should have forests")
	assert_eq(definition.forest_centers.size(), definition.forest_radii.size(), "Forest radii should match centers")
	assert_eq(definition.forest_centers.size(), definition.forest_types.size(), "Forest types should match centers")
	assert_eq(definition.forest_centers.size(), definition.forest_densities.size(), "Forest densities should match centers")


func test_definition_has_strategic_resource_clusters() -> void:
	var definition = FROM_JSON.create_map_definition("mainland")
	assert_true(definition.gold_cluster_centers.size() > 0, "Should have gold clusters")
	assert_eq(definition.gold_cluster_centers.size(), definition.gold_cluster_counts.size(), "Gold counts match centers")
	assert_true(definition.stone_cluster_centers.size() > 0, "Should have stone clusters")
	assert_eq(definition.stone_cluster_centers.size(), definition.stone_cluster_counts.size(), "Stone counts match centers")
	for center: Vector2 in definition.gold_cluster_centers:
		assert_true(definition.playable_bounds.has_point(center), "Gold cluster in bounds")
	for center: Vector2 in definition.stone_cluster_centers:
		assert_true(definition.playable_bounds.has_point(center), "Stone cluster in bounds")


func test_definition_has_spawn_points() -> void:
	var definition = FROM_JSON.create_map_definition("mainland")
	assert_true(definition.spawn_points.size() > 0, "Should have spawn points")
	assert_true(definition.spawn_points.size() >= definition.player_capacity, "Should have enough spawns")


func test_map_definition_validation() -> void:
	var definition = FROM_JSON.create_map_definition("mainland")
	var errors = definition.validate()
	assert_eq(errors.size(), 0, "Map should validate without errors: %s" % errors)


func test_ponds_map_archetype() -> void:
	var definition = FROM_JSON.create_map_definition("ponds")
	assert_eq(definition.map_id, &"ponds", "Map ID should match")
	assert_eq(definition.player_capacity, 4, "Should be 4-player map")
	assert_eq(definition.water_radius, 0.0, "Should not have primary lake")
	assert_true(definition.extra_water_centers.size() > 0, "Should have ponds")


func test_island_map_archetype() -> void:
	var definition = FROM_JSON.create_map_definition("island")
	assert_eq(definition.player_capacity, 4, "Should be 4-player map")
	assert_true(definition.has_ocean(), "Should have ocean islands")
	assert_true(definition.land_centers.size() > 0, "Should have islands")


func test_desert_map_archetype() -> void:
	var definition = FROM_JSON.create_map_definition("oasis")
	assert_eq(definition.biome, &"desert", "Should be desert biome")
	assert_eq(definition.player_capacity, 2, "Should be 2-player map")
	assert_true(definition.extra_water_centers.size() > 0, "Should have oasis ponds")


func test_highlands_map_archetype() -> void:
	var definition = FROM_JSON.create_map_definition("highlands")
	assert_true(definition.has_terrain_features(), "Should have terrain features")
	assert_true(definition.has_mountains(), "Should have mountains")
	assert_false(definition.has_river(), "Highlands uses a diagonal ridge chain without a full river")
	assert_eq(definition.ridge_centers.size(), 4, "Highlands places two ridge pairs")
	assert_eq(definition.pass_points.size(), 2, "Highlands exposes two pass chokepoints")
	assert_true(definition.extra_water_centers.size() == 2, "Highlands keeps two headwater tarns")


func test_definition_to_dict() -> void:
	var definition = FROM_JSON.create_map_definition("mainland")
	var map_dict = TO_JSON.definition_to_dict(definition)
	assert_not_null(map_dict, "Dict should be created")
	assert_eq(map_dict.get("map_id"), "mainland", "Map ID should match")
	assert_eq(map_dict.get("display_name"), MapArchetypeRegistry.get_label(&"mainland"), "Display name should match registry")


func test_round_trip_definition() -> void:
	var original = FROM_JSON.create_map_definition("mainland")
	var dict = TO_JSON.definition_to_dict(original)
	var parsed: Variant = JSON.parse_string(JSON.stringify(dict))
	assert_true(parsed is Dictionary, "Serialized definition must parse back as a dictionary")
	var roundtrip = FROM_JSON.create_from_dict(parsed as Dictionary)
	assert_not_null(roundtrip, "Serialized layout dictionary must load")
	var errors: PackedStringArray = roundtrip.validate()
	assert_eq(errors.size(), 0, "Round-tripped definition should validate: %s" % errors)
	assert_eq(roundtrip.map_id, original.map_id, "Map ID should match after round trip")
	assert_eq(roundtrip.display_name, original.display_name, "Display name should match")
	assert_eq(roundtrip.player_capacity, original.player_capacity, "Player capacity should match")
	assert_eq(roundtrip.map_type_id, original.map_type_id, "Archetype should match")
	assert_almost_eq(roundtrip.water_radius, original.water_radius, 0.1, "Water radius should match")
	assert_eq(roundtrip.forest_centers.size(), original.forest_centers.size(), "Forest count should match")
	assert_eq(roundtrip.mountain_centers.size(), original.mountain_centers.size(), "Mountain count should match")


func test_every_library_map_definition_validates() -> void:
	for map_id: String in FROM_JSON.get_all_map_ids():
		var definition: MapDefinition = FROM_JSON.create_map_definition(map_id)
		assert_not_null(definition, "Library map %s should create a definition" % map_id)
		if definition == null:
			continue
		var errors: PackedStringArray = definition.validate()
		assert_eq(errors.size(), 0, "Library map %s should validate: %s" % [map_id, errors])
		assert_true(MapArchetypeRegistry.is_valid_id(definition.map_type_id), "Library map %s archetype should be registered" % map_id)


func test_load_test_valley_from_assets() -> void:
	var definition = FROM_JSON.create_map_definition("map.test_valley")
	assert_not_null(definition, "Test Valley should load")
	assert_eq(definition.map_id, &"map.test_valley", "Map ID should match")
	assert_eq(definition.display_name, "Test Valley", "Display name should match")
	assert_true(definition.has_water(), "Should have water")
	assert_true(definition.has_river(), "Should have river")
	assert_true(definition.forest_centers.size() > 0, "Should have forests")


func test_assets_maps_library_has_test_valley() -> void:
	var ids = FROM_JSON.get_all_map_ids()
	assert_true(ids.has("map.test_valley"), "Library should include test_valley")

func test_invalid_forest_and_cluster_descriptors_are_rejected() -> void:
	var definition = FROM_JSON.create_map_definition("mainland")
	var bad_types: PackedStringArray = definition.forest_types.duplicate()
	bad_types[0] = "bogus"
	definition.forest_types = bad_types
	var bad_densities: PackedFloat32Array = definition.forest_densities.duplicate()
	bad_densities[0] = 2.0
	definition.forest_densities = bad_densities
	definition.stone_cluster_counts = PackedInt32Array()
	var errors: PackedStringArray = definition.validate()
	assert_true(errors.size() >= 3, "invalid forest type, density and cluster counts rejected")


func test_mode_json_entries_generate_concrete_valid_definitions() -> void:
	var library: Dictionary = FROM_JSON.load_maps_library()
	var ids: PackedStringArray = FROM_JSON.get_all_map_ids()
	for mode_id: String in ["unknown", "random"]:
		assert_true(ids.has(mode_id), "library includes %s mode entry" % mode_id)
		var raw: Dictionary = FROM_JSON.get_map_by_id(mode_id)
		assert_eq(String(raw.get("mode", "")), mode_id, "%s JSON declares mode" % mode_id)
		assert_true(int(raw.get("seed", 0)) != 0, "%s JSON has explicit seed" % mode_id)
		var first: MapDefinition = FROM_JSON.create_map_definition(mode_id)
		var second: MapDefinition = FROM_JSON.create_map_definition(mode_id)
		assert_not_null(first, "%s mode loads a definition" % mode_id)
		assert_not_null(second, "%s mode second load" % mode_id)
		if first == null or second == null:
			continue
		assert_eq(first.map_id, StringName(mode_id), "%s keeps mode map_id" % mode_id)
		assert_true(MapArchetypeRegistry.get_concrete_ids().has(first.map_type_id), "%s resolves concrete map_type_id" % mode_id)
		assert_false(MapArchetypeRegistry.is_mode_id(first.map_type_id), "%s map_type_id is not a mode" % mode_id)
		assert_false(first.display_name.strip_edges().is_empty(), "%s resolves a concrete display name" % mode_id)
		if mode_id == "unknown":
			assert_true(first.display_name.begins_with("Unknown "), "unknown display name marks Unknown base")
		else:
			assert_eq(first.display_name, MapArchetypeRegistry.get_label(first.map_type_id), "random display name is concrete label")
		assert_eq(first.map_size_id, MapSizePreset.normalize(StringName(String(raw.get("map_size_id", "duel")))), "%s size matches JSON" % mode_id)
		assert_eq(first.validate().size(), 0, "%s definition validates: %s" % [mode_id, first.validate()])
		assert_eq(MultiplayerMapValidator.validate(first).size(), 0, "%s multiplayer layout validates" % mode_id)
		assert_eq(_layout_signature(first), _layout_signature(second), "%s mode is deterministic" % mode_id)
	var authored_ids: PackedStringArray = FROM_JSON.get_all_map_ids()
	assert_eq(authored_ids.size(), 16, "library has 13 concrete + Test Valley + 2 modes")


func test_concrete_json_matches_generator_output() -> void:
	for map_type_id: StringName in MapArchetypeRegistry.get_concrete_ids():
		var map_id: String = String(map_type_id)
		var raw: Dictionary = FROM_JSON.get_map_by_id(map_id)
		assert_false(raw.is_empty(), "JSON entry exists for %s" % map_id)
		if raw.is_empty():
			continue
		var json_def: MapDefinition = FROM_JSON.create_map_definition(map_id)
		var generated: MapDefinition = GEN.generate_for_match(
			int(raw.get("seed", 0)),
			StringName(String(raw.get("map_size_id", "duel"))),
			int(raw.get("player_capacity", 0)),
			null,
			map_type_id
		)
		assert_not_null(json_def, "JSON definition for %s" % map_id)
		assert_not_null(generated, "generated definition for %s" % map_id)
		if json_def == null or generated == null:
			continue
		assert_eq(json_def.biome, generated.biome, "%s biome matches generator" % map_id)
		assert_eq(json_def.map_size_id, generated.map_size_id, "%s size matches generator" % map_id)
		assert_eq(json_def.player_capacity, generated.player_capacity, "%s capacity matches generator" % map_id)
		assert_true(_vec2_close(json_def.ground_size, generated.ground_size), "%s ground_size matches generator" % map_id)
		_assert_layout_matches(json_def, generated, map_id)


func test_test_valley_json_matches_authored_resource() -> void:
	var authored: MapDefinition = load("res://data/maps/test_valley.tres") as MapDefinition
	var loaded: MapDefinition = FROM_JSON.create_map_definition("map.test_valley")
	assert_not_null(authored, "authored Test Valley resource loads")
	assert_not_null(loaded, "Test Valley JSON loads")
	if authored == null or loaded == null:
		return
	assert_eq(loaded.map_id, authored.map_id, "Test Valley map_id matches authored")
	assert_eq(loaded.display_name, authored.display_name, "Test Valley display_name matches authored")
	assert_eq(loaded.biome, authored.biome, "Test Valley biome matches authored")
	assert_eq(loaded.map_type_id, authored.map_type_id, "Test Valley archetype matches authored")
	assert_eq(loaded.terrain_seed, authored.terrain_seed, "Test Valley seed matches authored")
	assert_eq(loaded.terrain_subdivisions, authored.terrain_subdivisions, "Test Valley subdivisions match authored")
	assert_true(_vec2_close(loaded.ground_size, authored.ground_size), "Test Valley ground_size matches authored")
	assert_true(_rect_close(loaded.playable_bounds, authored.playable_bounds), "Test Valley bounds match authored")
	assert_true(_vec3_close(loaded.spawn_position, authored.spawn_position), "Test Valley spawn matches authored")
	assert_true(_vec3_close(loaded.opposing_spawn, authored.opposing_spawn), "Test Valley opposing spawn matches authored")
	assert_true(_vec2_close(loaded.water_center, authored.water_center), "Test Valley lake center matches authored")
	assert_almost_eq(loaded.water_radius, authored.water_radius, 0.001, "Test Valley lake radius matches authored")
	assert_true(_points_close(loaded.river_points, authored.river_points), "Test Valley river matches authored")
	assert_almost_eq(loaded.river_width, authored.river_width, 0.001, "Test Valley river width matches authored")
	assert_true(_points_close(loaded.ford_points, authored.ford_points), "Test Valley fords match authored")
	assert_almost_eq(loaded.ford_radius, authored.ford_radius, 0.001, "Test Valley ford radius matches authored")
	assert_true(_points_close(loaded.forest_centers, authored.forest_centers), "Test Valley forest centers match authored")
	assert_true(_floats_close(loaded.forest_radii, authored.forest_radii), "Test Valley forest radii match authored")
	assert_eq(loaded.forest_themes, authored.forest_themes, "Test Valley forest themes match authored")
	assert_true(_points_close(loaded.mountain_centers, authored.mountain_centers), "Test Valley mountains match authored")
	assert_true(_points_close(loaded.hill_centers, authored.hill_centers), "Test Valley hills match authored")
	assert_true(_points_close(loaded.ridge_centers, authored.ridge_centers), "Test Valley ridges match authored")
	assert_true(_points_close(loaded.pass_points, authored.pass_points), "Test Valley passes match authored")
	assert_true(loaded.gold_cluster_centers.size() > 0, "Test Valley JSON carries explicit gold clusters")
	assert_true(loaded.stone_cluster_centers.size() > 0, "Test Valley JSON carries explicit stone clusters")


func test_round_trip_preserves_clusters_and_layout_fields() -> void:
	var original: MapDefinition = FROM_JSON.create_map_definition("riverlands")
	var dict: Dictionary = TO_JSON.definition_to_dict(original)
	var parsed: Variant = JSON.parse_string(JSON.stringify(dict))
	assert_true(parsed is Dictionary, "serialized layout parses")
	var roundtrip: MapDefinition = FROM_JSON.create_from_dict(parsed as Dictionary)
	assert_not_null(roundtrip, "round-trip definition loads")
	if roundtrip == null:
		return
	assert_eq(roundtrip.validate().size(), 0, "round-trip validates: %s" % roundtrip.validate())
	assert_eq(roundtrip.map_size_id, original.map_size_id, "round-trip keeps map_size_id")
	assert_eq(roundtrip.biome, original.biome, "round-trip keeps biome")
	assert_eq(roundtrip.terrain_seed, original.terrain_seed, "round-trip keeps terrain seed")
	assert_eq(roundtrip.spawn_points, original.spawn_points, "round-trip keeps spawn points")
	assert_true(_points_close(roundtrip.pass_points, original.pass_points), "round-trip keeps ridge passes")
	assert_eq(roundtrip.gold_cluster_counts, original.gold_cluster_counts, "round-trip keeps gold cluster counts")
	assert_eq(roundtrip.stone_cluster_counts, original.stone_cluster_counts, "round-trip keeps stone cluster counts")
	assert_eq(roundtrip.gold_cluster_centers.size(), original.gold_cluster_centers.size(), "round-trip keeps gold cluster centers count")
	assert_eq(roundtrip.stone_cluster_centers.size(), original.stone_cluster_centers.size(), "round-trip keeps stone cluster centers count")
	for index: int in range(mini(roundtrip.gold_cluster_centers.size(), original.gold_cluster_centers.size())):
		assert_true(_vec2_close(roundtrip.gold_cluster_centers[index], original.gold_cluster_centers[index]), "gold cluster %d center round-trips" % index)
	for index: int in range(mini(roundtrip.stone_cluster_centers.size(), original.stone_cluster_centers.size())):
		assert_true(_vec2_close(roundtrip.stone_cluster_centers[index], original.stone_cluster_centers[index]), "stone cluster %d center round-trips" % index)


func _assert_layout_matches(first: MapDefinition, second: MapDefinition, label: String) -> void:
	assert_true(_rect_close(first.playable_bounds, second.playable_bounds), "%s bounds match generator" % label)
	assert_true(_points_close(first.spawn_points, second.spawn_points), "%s spawns match generator" % label)
	assert_true(_vec2_close(first.water_center, second.water_center), "%s lake center matches generator" % label)
	assert_almost_eq(first.water_radius, second.water_radius, 0.001, "%s lake radius matches generator" % label)
	assert_true(_points_close(first.river_points, second.river_points), "%s river matches generator" % label)
	assert_almost_eq(first.river_width, second.river_width, 0.001, "%s river width matches generator" % label)
	assert_true(_points_close(first.ford_points, second.ford_points), "%s fords match generator" % label)
	assert_almost_eq(first.ford_radius, second.ford_radius, 0.001, "%s ford radius matches generator" % label)
	assert_true(_points_close(first.extra_water_centers, second.extra_water_centers), "%s ponds match generator" % label)
	assert_true(_floats_close(first.extra_water_radii, second.extra_water_radii), "%s pond radii match generator" % label)
	assert_true(_points_close(first.land_centers, second.land_centers), "%s islands match generator" % label)
	assert_true(_floats_close(first.land_radii, second.land_radii), "%s island radii match generator" % label)
	assert_true(_points_close(first.forest_centers, second.forest_centers), "%s forests match generator" % label)
	assert_true(_floats_close(first.forest_radii, second.forest_radii), "%s forest radii match generator" % label)
	assert_true(_floats_close(first.forest_densities, second.forest_densities), "%s forest densities match generator" % label)
	assert_eq(first.forest_types, second.forest_types, "%s forest types match generator" % label)
	assert_true(_points_close(first.mountain_centers, second.mountain_centers), "%s mountains match generator" % label)
	assert_true(_points_close(first.hill_centers, second.hill_centers), "%s hills match generator" % label)
	assert_true(_points_close(first.ridge_centers, second.ridge_centers), "%s ridges match generator" % label)
	assert_true(_points_close(first.pass_points, second.pass_points), "%s ridge passes match generator" % label)
	assert_almost_eq(first.ridge_radius, second.ridge_radius, 0.001, "%s ridge radius matches generator" % label)
	assert_almost_eq(first.ridge_height, second.ridge_height, 0.001, "%s ridge height matches generator" % label)


func _layout_signature(definition: MapDefinition) -> String:
	if definition == null:
		return ""
	return "%s|%s|%s|%d|%s|%s|%d|%d|%s" % [
		String(definition.map_type_id), String(definition.biome), definition.map_size_id,
		definition.terrain_seed, str(definition.spawn_points), str(definition.river_points),
		definition.forest_centers.size(), definition.extra_water_centers.size(), definition.display_name,
	]


func _vec2_close(a: Vector2, b: Vector2, tolerance: float = 0.001) -> bool:
	return a.distance_to(b) <= tolerance


func _vec3_close(a: Vector3, b: Vector3, tolerance: float = 0.001) -> bool:
	return a.distance_to(b) <= tolerance


func _rect_close(a: Rect2, b: Rect2, tolerance: float = 0.001) -> bool:
	return a.position.distance_to(b.position) <= tolerance and a.size.distance_to(b.size) <= tolerance


func _points_close(a: PackedVector2Array, b: PackedVector2Array, tolerance: float = 0.001) -> bool:
	if a.size() != b.size():
		return false
	for index: int in range(a.size()):
		if a[index].distance_to(b[index]) > tolerance:
			return false
	return true


func _floats_close(a: PackedFloat32Array, b: PackedFloat32Array, tolerance: float = 0.001) -> bool:
	if a.size() != b.size():
		return false
	for index: int in range(a.size()):
		if absf(a[index] - b[index]) > tolerance:
			return false
	return true
