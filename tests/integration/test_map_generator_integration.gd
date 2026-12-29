extends "res://tests/framework/test_case.gd"

const LOADER = preload("res://scripts/domain/maps/map_definition_loader.gd")
const LAYOUT = preload("res://scripts/domain/maps/map_gen_strategic_layout.gd")


func test_loader_loads_config() -> void:
	var config = LOADER.load_generator_config()
	assert_not_null(config, "Config should not be null")
	assert_true(config.has("archetype_generation"), "Config should have archetype_generation")


func test_loader_validates_config() -> void:
	var errors = LOADER.validate_config()
	assert_eq(errors.size(), 0, "Config should validate without errors")


func test_get_archetype_definition() -> void:
	var arch = LOADER.get_archetype_definition(&"mainland_valley")
	assert_not_null(arch, "Archetype should load")
	assert_true(arch.has("rules"), "Should have rules")


func test_apply_strategy_mainland_valley() -> void:
	var template = MapDefinition.new()
	template.map_id = &"test_mv"
	template.display_name = "Test Mainland Valley"
	template.ground_size = Vector2(80, 72)
	template.playable_bounds = Rect2(-40, -36, 80, 72)
	template.spawn_position = Vector3(-8, 0, -6)
	
	var rng = RandomNumberGenerator.new()
	rng.seed = 12345
	
	var result = LAYOUT.apply_archetype_strategy(template, &"mainland_valley", rng)
	
	assert_true(result, "Strategy application should succeed")
	assert_greater(template.water_radius, 0.0, "Should generate water")
	assert_true(template.river_points.size() >= 2, "Should generate river")
	assert_true(template.forest_centers.size() > 0, "Should generate forests")


func test_mainland_valley_generates_coherent_map() -> void:
	var template = MapDefinition.new()
	template.map_id = &"test"
	template.display_name = "Test"
	template.ground_size = Vector2(80, 72)
	template.playable_bounds = Rect2(-40, -36, 80, 72)
	template.spawn_position = Vector3(-8, 0, -6)
	template.opposing_spawn = Vector3(8, 0, 6)
	
	var rng = RandomNumberGenerator.new()
	rng.seed = 42
	
	LAYOUT.apply_archetype_strategy(template, &"mainland_valley", rng)
	
	assert_greater(template.water_radius, 4.0, "Lake should have reasonable size")
	assert_less_equal(template.water_radius, 8.0, "Lake radius should be in configured range")
	
	for idx: int in range(template.forest_centers.size()):
		var center = template.forest_centers[idx]
		assert_true(template.playable_bounds.has_point(center), "Forest center should be in bounds")


func test_ponds_plain_archetype() -> void:
	var template = MapDefinition.new()
	template.map_id = &"test_pp"
	template.display_name = "Test Ponds Plain"
	template.ground_size = Vector2(96, 80)
	template.playable_bounds = Rect2(-48, -40, 96, 80)
	template.spawn_position = Vector3(-12, 0, -8)
	
	var rng = RandomNumberGenerator.new()
	rng.seed = 555
	
	LAYOUT.apply_archetype_strategy(template, &"ponds_plain", rng)
	
	assert_eq(template.water_radius, 0.0, "Ponds plain should not have primary lake")
	assert_true(template.extra_water_centers.size() > 0, "Should have ponds")


func test_no_forest_overlaps_constraints() -> void:
	var template = MapDefinition.new()
	template.map_id = &"test_forest"
	template.display_name = "Test Forest Constraints"
	template.ground_size = Vector2(80, 72)
	template.playable_bounds = Rect2(-40, -36, 80, 72)
	template.spawn_position = Vector3(-8, 0, -6)
	
	var rng = RandomNumberGenerator.new()
	rng.seed = 777
	
	LAYOUT.apply_archetype_strategy(template, &"mainland_valley", rng)
	
	var forest_strategy = LOADER.get_forest_strategy()
	var separation = forest_strategy.get("separation_rules", {})
	var min_dist_between = separation.get("minimum_distance_between_zone_centers", 8.0)
	
	for first_idx: int in range(template.forest_centers.size()):
		for second_idx: int in range(first_idx + 1, template.forest_centers.size()):
			var dist = template.forest_centers[first_idx].distance_to(template.forest_centers[second_idx])
			assert_greater(dist, min_dist_between - 0.1, "Forests should maintain separation")


func test_river_valid_path() -> void:
	var template = MapDefinition.new()
	template.map_id = &"test_river"
	template.display_name = "Test River"
	template.ground_size = Vector2(80, 72)
	template.playable_bounds = Rect2(-40, -36, 80, 72)
	template.spawn_position = Vector3(-8, 0, -6)
	
	var rng = RandomNumberGenerator.new()
	rng.seed = 1234
	
	LAYOUT.apply_archetype_strategy(template, &"mainland_valley", rng)
	
	if template.river_points.size() >= 2:
		for idx: int in range(template.river_points.size()):
			var point = template.river_points[idx]
			assert_true(template.playable_bounds.has_point(point), "River point %d should be in bounds" % idx)
