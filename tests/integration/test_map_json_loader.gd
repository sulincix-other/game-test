extends "res://tests/framework/test_case.gd"

const FROM_JSON = preload("res://scripts/domain/maps/map_definition_from_json.gd")
const TO_JSON = preload("res://scripts/domain/maps/map_definition_to_json.gd")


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
	assert_true(definition.has_river(), "Should have river")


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
