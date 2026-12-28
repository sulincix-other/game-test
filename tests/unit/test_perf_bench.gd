extends "res://tests/framework/test_case.gd"
## Pure aggregation/config/budget math for tools/bench_lib.gd (P2-06).
## No scene is booted here; the full benchmark is run via
## tools/run_perf_benchmarks.gd and recorded in docs/PERFORMANCE_BASELINE.md.

const BenchLib: GDScript = preload("res://tools/bench_lib.gd")


func test_percentile_handles_single_pair_and_bounds() -> void:
	assert_almost_eq(BenchLib.percentile([], 0.95), 0.0, 0.0001, "empty percentile is 0")
	assert_almost_eq(BenchLib.percentile([7.5], 0.95), 7.5, 0.0001, "single sample returns itself")
	var samples: Array[float] = [40.0, 10.0, 30.0, 20.0]
	assert_almost_eq(BenchLib.percentile(samples, 0.5), 25.0, 0.0001, "median interpolates between 20 and 30")
	assert_almost_eq(BenchLib.percentile(samples, 0.0), 10.0, 0.0001, "p0 is min")
	assert_almost_eq(BenchLib.percentile(samples, 1.0), 40.0, 0.0001, "p100 is max")
	assert_almost_eq(BenchLib.percentile(samples, 0.95), 38.5, 0.0001, "p95 interpolates near max")
	assert_eq(samples[0], 40.0, "percentile does not mutate caller array")


func test_summarize_fields_and_order_independence() -> void:
	var first: Array[float] = [5.0, 1.0, 3.0, 2.0, 4.0]
	var second: Array[float] = [4.0, 2.0, 5.0, 1.0, 3.0]
	var a: Dictionary = BenchLib.summarize(first)
	var b: Dictionary = BenchLib.summarize(second)
	assert_eq(int(a["count"]), 5, "count")
	assert_almost_eq(float(a["avg_ms"]), 3.0, 0.0001, "avg")
	assert_almost_eq(float(a["min_ms"]), 1.0, 0.0001, "min")
	assert_almost_eq(float(a["p50_ms"]), 3.0, 0.0001, "p50")
	assert_almost_eq(float(a["p95_ms"]), 4.8, 0.0001, "p95")
	assert_almost_eq(float(a["max_ms"]), 5.0, 0.0001, "max")
	assert_almost_eq(float(a["total_ms"]), 15.0, 0.0001, "total")
	assert_almost_eq(float(a["avg_ms"]), float(b["avg_ms"]), 0.0001, "avg order independent")
	assert_almost_eq(float(a["p95_ms"]), float(b["p95_ms"]), 0.0001, "p95 order independent")
	var empty: Dictionary = BenchLib.summarize([])
	assert_eq(int(empty["count"]), 0, "empty summary count")
	assert_almost_eq(float(empty["avg_ms"]), 0.0, 0.0001, "empty summary avg")


func test_budget_evaluation_pass_fail_unknown() -> void:
	var within: Dictionary = BenchLib.summarize([10.0, 12.0, 14.0])
	assert_eq(BenchLib.evaluate_budget(within, 33.3), "pass", "avg and p95 under budget")
	var avg_over: Dictionary = BenchLib.summarize([10.0, 50.0, 60.0])
	assert_eq(BenchLib.evaluate_budget(avg_over, 33.3), "fail", "avg and p95 over budget")
	var spike: Dictionary = BenchLib.summarize([5.0, 5.0, 5.0, 5.0, 5.0, 5.0, 5.0, 5.0, 5.0, 5.0, 90.0])
	assert_less_equal(float(spike["avg_ms"]), 33.3, "spike avg stays under budget")
	assert_eq(BenchLib.evaluate_budget(spike, 33.3), "fail", "p95 spike fails even when avg is under budget")
	assert_eq(BenchLib.evaluate_budget({"count": 3, "avg_ms": NAN, "p95_ms": 1.0}, 33.3), "unknown", "non-finite summary is unknown")
	assert_eq(BenchLib.evaluate_budget(BenchLib.summarize([]), 33.3), "unknown", "empty sample is unknown")
	assert_eq(BenchLib.evaluate_budget(within, 0.0), "unknown", "non-positive budget is unknown")
	assert_eq(BenchLib.evaluate_budget(within, NAN), "unknown", "NaN budget is unknown")


func test_value_budget_handles_invalid_numbers() -> void:
	assert_eq(BenchLib.evaluate_value_budget(8000.0, 16384.0), "pass", "under value budget")
	assert_eq(BenchLib.evaluate_value_budget(16384.0, 16384.0), "pass", "equal to budget passes")
	assert_eq(BenchLib.evaluate_value_budget(26560.0, 16384.0), "fail", "over value budget")
	assert_eq(BenchLib.evaluate_value_budget(-1.0, 16384.0), "unknown", "negative value unknown")
	assert_eq(BenchLib.evaluate_value_budget(INF, 16384.0), "unknown", "infinite value unknown")
	assert_eq(BenchLib.evaluate_value_budget(10.0, 0.0), "unknown", "zero budget unknown")


func test_round_metric_and_markdown_table() -> void:
	assert_almost_eq(BenchLib.round_metric(12.34567, 3), 12.346, 0.0001, "rounds to 3 decimals")
	assert_almost_eq(BenchLib.round_metric(12.34567, 2), 12.35, 0.0001, "rounds to 2 decimals")
	assert_almost_eq(BenchLib.round_metric(NAN, 3), 0.0, 0.0001, "non-finite rounds to 0")
	var rows: Array = [
		{"scenario": "world_2p", "status": "ok", "samples": 10, "avg_ms": 12.5, "p50_ms": 12.0,
			"p95_ms": 15.0, "max_ms": 20.0, "budget_ms": 33.3, "verdict": "pass"},
		{"scenario": "world_8p", "status": "ok", "samples": 5, "avg_ms": 150.0, "p50_ms": 149.0,
			"p95_ms": 160.0, "max_ms": 170.0, "budget_ms": 33.3, "verdict": "fail"},
		{"scenario": "missing", "status": "unavailable", "verdict": "unknown"},
	]
	var table: String = BenchLib.build_markdown_table(rows)
	var lines: PackedStringArray = table.split("\n")
	assert_eq(lines.size(), 5, "header + separator + 3 rows")
	assert_true(lines[0].contains("| Scenario | Status |"), "header present")
	assert_true(lines[2].contains("| world_2p | ok | 10 | 12.500 | 12.000 | 15.000 | 20.000 | 33.300 | pass |"), "pass row formatted: %s" % lines[2])
	assert_true(lines[3].contains("| world_8p | ok | 5 | 150.000 | 149.000 | 160.000 | 170.000 | 33.300 | fail |"), "fail row formatted: %s" % lines[3])
	assert_true(lines[4].contains("| missing | unavailable | 0 | 0.000 |"), "missing row keeps unknown verdict: %s" % lines[4])
	assert_true(lines[4].ends_with("| unknown |"), "missing verdict is unknown")


func test_build_scenarios_applies_scale_and_skips() -> void:
	var defaults: Array[Dictionary] = BenchLib.build_scenarios()
	assert_true(defaults.size() >= 4, "default matrix includes 2/4/8 player and scene scenarios")
	var ids: Array[String] = []
	for scenario: Dictionary in defaults:
		ids.append(String(scenario["id"]))
	assert_true(ids.has("world_2p") and ids.has("world_4p") and ids.has("world_8p"), "2/4/8 player matrix present: %s" % str(ids))
	assert_true(ids.has("match_scene_2p"), "scene scenario present")
	var half: Array[Dictionary] = BenchLib.build_scenarios(0.5, false)
	for index: int in range(defaults.size()):
		var original: Dictionary = defaults[index]
		var scaled: Dictionary = half[index]
		if original.has("ticks"):
			assert_eq(int(scaled["ticks"]), int(round(float(original["ticks"]) * 0.5)), "ticks scaled")
			assert_true(int(scaled["warmup_ticks"]) >= 1, "warmup never drops below 1 tick")
		if original.has("frames"):
			assert_eq(int(scaled["frames"]), int(round(float(original["frames"]) * 0.5)), "frames scaled")
	var tiny: Array[Dictionary] = BenchLib.build_scenarios(0.0001, false)
	var floor_scale: Array[Dictionary] = BenchLib.build_scenarios(0.05, false)
	for index: int in range(tiny.size()):
		var tiny_scenario: Dictionary = tiny[index]
		var floor_scenario: Dictionary = floor_scale[index]
		if tiny_scenario.has("ticks"):
			assert_eq(int(tiny_scenario["ticks"]), int(floor_scenario["ticks"]), "tiny scale clamps to the 0.05 floor")
			assert_true(int(tiny_scenario["ticks"]) >= 1, "ticks never drop below 1")
		if tiny_scenario.has("frames"):
			assert_eq(int(tiny_scenario["frames"]), int(floor_scenario["frames"]), "tiny scale clamps frames to the 0.05 floor")
			assert_true(int(tiny_scenario["frames"]) >= 1, "frames never drop below 1")
	var no_scene: Array[Dictionary] = BenchLib.build_scenarios(1.0, true)
	for scenario: Dictionary in no_scene:
		assert_false(String(scenario.get("kind", "")) == "scene", "skip_scene drops scene scenario")
	assert_true(no_scene.size() == defaults.size() - 1, "only the scene scenario is dropped")
	assert_eq(int((BenchLib.build_scenarios(1.0, false)[0] as Dictionary)["ticks"]), int((BenchLib.SCENARIOS[0] as Dictionary)["ticks"]), "defaults are not mutated")


func test_benchmark_constants_match_server_budget() -> void:
	assert_almost_eq(BenchLib.SERVER_TICK_HZ, 30.0, 0.0001, "30 Hz server target")
	assert_almost_eq(BenchLib.SERVER_TICK_BUDGET_MS, 1000.0 / BenchLib.SERVER_TICK_HZ, 0.05, "budget derives from tick rate")
	assert_almost_eq(BenchLib.TICK_DELTA, 1.0 / 30.0, 0.00001, "tick delta matches 30 Hz")
	assert_almost_eq(BenchLib.CLIENT_FRAME_BUDGET_MS, 1000.0 / 60.0, 0.05, "client budget derives from 60 FPS")
	assert_true((BenchLib.BUDGETS as Dictionary).has("server_tick_avg_ms"), "server avg budget configured")
	assert_true((BenchLib.BUDGETS as Dictionary).has("server_tick_p95_ms"), "server p95 budget configured")
	assert_true((BenchLib.BUDGETS as Dictionary).has("snapshot_bytes"), "snapshot byte budget configured")
	assert_true((BenchLib.BUDGETS as Dictionary).has("compact_frame_bytes"), "compact frame budget configured")
	assert_true((BenchLib.BUDGETS as Dictionary).has("route_query_p95_ms"), "route query budget configured")
	assert_almost_eq(BenchLib.COMPACT_FRAME_BUDGET_BYTES, 1064.0, 0.001, "compact envelope budget matches wire header+chunk")
	assert_true(BenchLib.UNIT_CYCLE.size() >= 4, "unit cycle covers multiple unit types")
	assert_true(BenchLib.BUILDING_CYCLE.size() >= 4, "building cycle covers multiple building types")


func test_fast_mode_scenarios_keep_core_and_shorten_route() -> void:
	var full: Array[Dictionary] = BenchLib.build_scenarios(1.0, false, false)
	var fast: Array[Dictionary] = BenchLib.build_scenarios(1.0, false, true)
	var full_ids: Array[String] = []
	for scenario: Dictionary in full:
		full_ids.append(String(scenario["id"]))
	assert_true(full_ids.has("route_planner"), "full matrix includes route scenario")
	assert_true(full_ids.has("map_prewarm_4p"), "full matrix includes map prewarm scenario")
	var fast_ids: Array[String] = []
	for scenario: Dictionary in fast:
		fast_ids.append(String(scenario["id"]))
	assert_false(fast_ids.has("map_prewarm_4p"), "fast mode skips heavy map prewarm scenario")
	assert_true(fast_ids.has("route_planner"), "fast mode keeps route scenario")
	for scenario: Dictionary in fast:
		if String(scenario["id"]) == "route_planner":
			assert_true(int(scenario["queries"]) < BenchLib.ROUTE_QUERIES, "fast mode shortens route queries")
			assert_true(int(scenario["queries"]) >= 1, "fast route queries stay positive")
		if String(scenario["id"]) == "world_8p":
			assert_true(bool(scenario.get("net_sync", false)), "net sync flag preserved")


func test_map_scenarios_cover_2_4_8_and_new_archetype() -> void:
	var scenarios: Array[Dictionary] = BenchLib.build_map_scenarios()
	assert_eq(scenarios.size(), 2, "map-only mode runs prewarm + matrix")
	assert_eq(String(scenarios[0]["kind"]), "map_prewarm", "prewarm scenario first")
	assert_eq(String(scenarios[0]["id"]), "map_prewarm_4p", "4p prewarm scenario kept")
	assert_eq(String(scenarios[1]["kind"]), "map_matrix", "matrix scenario second")
	var ids: Array[String] = []
	var types: Array[String] = []
	for raw_case: Variant in scenarios[1]["cases"] as Array:
		var map_case: Dictionary = raw_case as Dictionary
		ids.append(String(map_case["id"]))
		types.append(String(map_case["map_type"]))
	assert_true(ids.has("map_2p_mainland") and ids.has("map_4p_mainland") and ids.has("map_8p_mainland"), "2/4/8p mainland rows present: %s" % str(ids))
	assert_true(types.has("highlands"), "new archetype row present: %s" % str(types))
	assert_eq(BenchLib.MAP_MATRIX_CASES.size(), 4, "four matrix cases")


func test_regression_gate_reports_pass_fail_and_known_warnings() -> void:
	var good: Dictionary = {
		"results": [
			{
				"id": "world_2p", "status": "ok", "verdict": "pass",
				"timing": {"count": 90, "avg_ms": 24.0, "p50_ms": 23.0, "p95_ms": 26.0},
			},
			{
				"id": "world_8p", "status": "ok", "verdict": "fail",
				"timing": {"count": 30, "avg_ms": 150.0, "p50_ms": 150.0, "p95_ms": 160.0},
				"net_sync": {
					"max_frame_bytes": 900, "max_envelope_bytes": 1000,
					"keyframe_ms": {"avg_ms": 29.0}, "delta_ms": {"avg_ms": 31.0},
					"frame_build_ms": {"count": 6, "avg_ms": 30.0, "p95_ms": 31.0},
				},
				"snapshot": {"verdict": "fail"},
			},
			{
				"id": "route_planner", "status": "ok", "verdict": "pass",
				"timing": {"count": 100, "avg_ms": 10.0, "p50_ms": 9.0, "p95_ms": 20.0},
			},
			{
				"id": "match_scene_2p", "status": "ok", "verdict": "pass",
				"timing": {"count": 300, "avg_ms": 5.0, "p95_ms": 9.0},
			},
			{"id": "map_prewarm_4p", "status": "ok", "cold_ms": 4000.0, "warm_ms": 3000.0},
		],
	}
	var passed: Dictionary = BenchLib.evaluate_regression(good)
	assert_true(bool(passed["passed"]), "low-noise gates pass on good synthetic report")
	assert_eq((passed["warnings"] as Array).size(), 3, "known world-bound misses and prewarm are warnings")
	var bad: Dictionary = {
		"results": [
			{
				"id": "world_2p", "status": "ok", "verdict": "fail",
				"timing": {"count": 90, "avg_ms": 40.0, "p50_ms": 39.0, "p95_ms": 60.0},
			},
			{
				"id": "world_8p", "status": "ok", "verdict": "fail",
				"timing": {"count": 30, "avg_ms": 150.0, "p50_ms": 150.0, "p95_ms": 160.0},
				"net_sync": {
					"max_frame_bytes": 1500,
					"frame_build_ms": {"count": 6, "avg_ms": 60.0, "p95_ms": 61.0},
				},
			},
			{
				"id": "route_planner", "status": "ok", "verdict": "fail",
				"timing": {"count": 100, "avg_ms": 200.0, "p50_ms": 190.0, "p95_ms": 500.0},
			},
			{
				"id": "match_scene_2p", "status": "ok", "verdict": "fail",
				"timing": {"count": 300, "avg_ms": 25.0, "p95_ms": 40.0},
			},
		],
	}
	var failed: Dictionary = BenchLib.evaluate_regression(bad)
	assert_false(bool(failed["passed"]), "regression gate fails on bad synthetic report")
	var failed_gate_count: int = 0
	for gate: Dictionary in failed["gates"] as Array:
		if not bool(gate.get("passed", false)):
			failed_gate_count += 1
	assert_eq(failed_gate_count, 5, "all five gated metrics fail")


func test_regression_gate_gates_match_scene_and_8p_net_frame_build() -> void:
	var base: Dictionary = {
		"results": [
			{
				"id": "route_planner", "status": "ok", "verdict": "pass",
				"timing": {"count": 100, "avg_ms": 10.0, "p50_ms": 9.0, "p95_ms": 20.0},
			},
			{
				"id": "world_2p", "status": "ok", "verdict": "pass",
				"timing": {"count": 90, "avg_ms": 6.0, "p50_ms": 5.0, "p95_ms": 6.0},
			},
			{
				"id": "world_8p", "status": "ok", "verdict": "pass",
				"timing": {"count": 30, "avg_ms": 27.0, "p95_ms": 29.0},
				"net_sync": {
					"max_frame_bytes": 900,
					"keyframe_ms": {"avg_ms": 19.0}, "delta_ms": {"avg_ms": 22.0},
				},
			},
			{
				"id": "match_scene_2p", "status": "ok", "verdict": "pass",
				"timing": {"count": 300, "avg_ms": 5.0, "p95_ms": 9.0},
			},
		],
	}
	# Fallback path: combined keyframe+delta avg (41 ms) passes when frame_build_ms absent.
	var fallback: Dictionary = BenchLib.evaluate_regression(base)
	assert_true(bool(fallback["passed"]), "fallback keyframe+delta combined avg passes under 50 ms")
	var gate_by_name: Dictionary = {}
	for gate: Dictionary in fallback["gates"] as Array:
		gate_by_name[String(gate["name"])] = gate
	assert_true(bool((gate_by_name["world_8p_net_frame_build"] as Dictionary)["passed"]), "net frame build gate present and passing")
	assert_true(bool((gate_by_name["match_scene_2p_frame_avg_p95"] as Dictionary)["passed"]), "match scene gate present and passing")
	# Match scene avg over 16.667 fails even when P95 is low.
	var scene_avg_bad: Dictionary = base.duplicate(true)
	((scene_avg_bad["results"] as Array)[3] as Dictionary)["timing"] = {"count": 300, "avg_ms": 17.0, "p95_ms": 20.0}
	var scene_fail: Dictionary = BenchLib.evaluate_regression(scene_avg_bad)
	var scene_gate_pass: bool = true
	for gate: Dictionary in scene_fail["gates"] as Array:
		if String(gate["name"]) == "match_scene_2p_frame_avg_p95":
			scene_gate_pass = bool(gate["passed"])
	assert_false(scene_gate_pass, "match scene avg above 16.667 ms fails gate")
	assert_false(bool(scene_fail["passed"]), "report fails when match scene frame avg regresses")
	# Match scene P95 over 33.3 fails even with low avg.
	var scene_p95_bad: Dictionary = base.duplicate(true)
	((scene_p95_bad["results"] as Array)[3] as Dictionary)["timing"] = {"count": 300, "avg_ms": 10.0, "p95_ms": 34.0}
	var p95_fail: Dictionary = BenchLib.evaluate_regression(scene_p95_bad)
	assert_false(bool(p95_fail["passed"]), "match scene P95 above 33.3 ms fails gate")
	# Net frame build combined over 50 ms fails.
	var net_bad: Dictionary = base.duplicate(true)
	((((net_bad["results"] as Array)[2] as Dictionary)["net_sync"]) as Dictionary)["delta_ms"] = {"avg_ms": 32.0}
	var net_fail: Dictionary = BenchLib.evaluate_regression(net_bad)
	assert_false(bool(net_fail["passed"]), "8p net combined keyframe+delta build over 50 ms fails gate")
	# Missing match scene row fails closed.
	var missing: Dictionary = base.duplicate(true)
	(missing["results"] as Array).remove_at(3)
	var missing_fail: Dictionary = BenchLib.evaluate_regression(missing)
	assert_false(bool(missing_fail["passed"]), "missing match_scene_2p row fails gate closed")
