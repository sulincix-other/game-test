extends "res://tests/framework/test_case.gd"
## Tests for the ai_runtime/default.tres Inspector config, the lightweight AI
## spatial hash grid and camera-distance animation LOD thresholds.

func test_default_runtime_config_loads_and_validates() -> void:
	var config: AiRuntimeConfig = AiRuntimeConfig.load_default()
	assert_not_null(config, "default runtime config resource loads")
	assert_eq(config.max_ai_stages_per_tick, 3, "8p decision stage action cap")
	assert_eq(config.max_ai_stage_cost_per_tick, 4, "8p weighted stage cost budget")
	assert_eq(config.max_ai_route_lanes, 1, "one route batch lane default")
	assert_eq(config.max_group_chunk, 4, "group move chunk default")
	assert_eq(config.max_ai_units_per_frame, 128, "100-150 unit slice budget")
	assert_eq(config.route_plan_cost_units, 3, "legacy route cost field kept stable")
	assert_eq(config.attack_army_threshold, 0, "0 uses profile/progression threshold")
	assert_eq(config.target_workers, 0, "0 uses selected profile workers")
	assert_true(config.validate().is_empty(), "default config is valid")


func test_runtime_config_sanitizes_out_of_range_values() -> void:
	var config := AiRuntimeConfig.new()
	config.max_ai_stages_per_tick = 999
	config.max_ai_stage_cost_per_tick = 999
	config.max_ai_route_lanes = 0
	config.route_budget_per_tick = -3
	config.max_group_chunk = 99
	config.max_ai_units_per_frame = 1
	config.decision_interval_seconds = NAN
	config.attack_interval_seconds = 0.0
	config.attack_army_threshold = 500
	config.target_workers = -5
	assert_false(config.validate().is_empty(), "invalid values reported")
	var clean: AiRuntimeConfig = config.sanitized_copy()
	assert_eq(clean.max_ai_stages_per_tick, 16)
	assert_eq(clean.max_ai_stage_cost_per_tick, 24)
	assert_eq(clean.max_ai_route_lanes, 1)
	assert_eq(clean.route_budget_per_tick, 1)
	assert_eq(clean.max_group_chunk, 8)
	assert_eq(clean.max_ai_units_per_frame, 32)
	assert_almost_eq(clean.decision_interval_seconds, 1.0, 0.0001)
	assert_almost_eq(clean.attack_interval_seconds, 1.0, 0.0001)
	assert_eq(clean.attack_army_threshold, 200)
	assert_eq(clean.target_workers, 0)
	assert_true(clean.validate().is_empty(), "sanitized copy is valid")


func test_ai_spatial_grid_upsert_move_erase_and_queries() -> void:
	var grid := AiSpatialGrid.new(10.0)
	grid.upsert(1, Vector3(1.0, 0.0, 1.0))
	grid.upsert(2, Vector3(11.0, 0.0, 1.0))
	grid.upsert(3, Vector3(30.0, 0.0, 30.0))
	assert_eq(grid.get_entity_count(), 3)
	var out: Array[int] = []
	grid.query_radius(Vector3(1.0, 0.0, 1.0), 12.0, out)
	out.sort()
	assert_eq(out, [1, 2] as Array[int], "radius query uses planar squared distance")
	out.clear()
	grid.query_radius(Vector3(1.0, 0.0, 1.0), 5.0, out)
	assert_eq(out, [1] as Array[int], "far same/neighbor cell excluded by exact radius")
	assert_true(grid.has_within(Vector3(5.0, 0.0, 1.0), 7.0), "has_within finds neighbor")
	assert_false(grid.has_within(Vector3(5.0, 0.0, 1.0), 3.0), "has_within respects radius")
	# Moving across cells updates only that entity's bucket (no stale entry).
	grid.upsert(1, Vector3(60.0, 0.0, 60.0))
	assert_true(grid.has_entity(1))
	out.clear()
	grid.query_radius(Vector3(1.0, 0.0, 1.0), 12.0, out)
	assert_eq(out, [2] as Array[int], "old cell entry removed after move")
	out.clear()
	grid.query_radius(Vector3(60.0, 0.0, 60.0), 1.0, out)
	assert_eq(out, [1] as Array[int], "new cell contains moved entity")
	grid.erase(1)
	assert_false(grid.has_entity(1), "erase removes entity")
	out.clear()
	grid.query_radius(Vector3(60.0, 0.0, 60.0), 1.0, out)
	assert_true(out.is_empty(), "erased entity absent from queries")
	grid.clear()
	assert_eq(grid.get_entity_count(), 0, "clear drops all cells")


func test_animation_distance_lod_tiers_and_thresholds() -> void:
	assert_eq(SkirmishAnimationLod.divisor_for_distance_sq(0.0), 1, "near unit full rate")
	assert_eq(SkirmishAnimationLod.divisor_for_distance_sq(28.0 * 28.0), 1, "boundary full rate")
	assert_eq(SkirmishAnimationLod.divisor_for_distance_sq(28.1 * 28.1), 2, "far tier 2")
	assert_eq(SkirmishAnimationLod.divisor_for_distance_sq(44.1 * 44.1), 3, "far tier 3")
	assert_eq(SkirmishAnimationLod.divisor_for_distance_sq(56.1 * 56.1), 4, "far tier 4")
	# Full 3D models/limbs stay enabled: LOD only changes cadence, never disables.
	assert_true(UnitMultiMeshBatch.enabled, "MultiMesh batching stays enabled")
	assert_true(UnitMultiMeshBatch.LOD_PHASES >= 2, "idle/far cadence remains bounded")
