extends "res://tests/framework/test_case.gd"
## Balance-loop guardrails: AoE-style escalating age costs, pacing targets and
## deterministic helpers in tools/balance_match_simulator.gd.

const MatchSimulatorScript: GDScript = preload("res://tools/balance_match_simulator.gd")


func _simulator() -> RefCounted:
	return MatchSimulatorScript.new()


func _ages_by_order() -> Array[AgeDefinition]:
	var ages: Array[AgeDefinition] = []
	for raw_age: Variant in SkirmishContentRegistry.get_age_definitions().values():
		if raw_age is AgeDefinition:
			ages.append(raw_age as AgeDefinition)
	ages.sort_custom(func(a: AgeDefinition, b: AgeDefinition) -> bool: return a.order < b.order)
	return ages


func _age_cost(age: AgeDefinition) -> Dictionary:
	var cost: Dictionary = age.get_advance_cost()
	return {
		"wood": int(cost.get("wood", 0)),
		"stone": int(cost.get("stone", 0)),
		"gold": int(cost.get("gold", 0)),
		"food": int(cost.get("food", 0)),
	}


func _ideal_aggregate() -> Dictionary:
	return {
		"scenarios": 2,
		"finished": 2,
		"median_duration": 720.0,
		"mean_duration": 720.0,
		"feudal": {"reached": 4, "total": 4, "median_seconds": 200.0},
		"castle": {"reached": 4, "total": 4, "median_seconds": 450.0, "within_target": 4},
		"imperial": {"reached": 2, "total": 4, "median_seconds": 700.0},
		"first_feudal": 180.0,
		"first_imperial": 700.0,
	}


func test_authored_age_costs_escalate_from_free_first_age() -> void:
	var ages: Array[AgeDefinition] = _ages_by_order()
	assert_eq(ages.size(), 4, "four authored ages")
	var expected_ids: Array[StringName] = [&"age.outpost", &"age.feudal", &"age.castle", &"age.imperial"]
	for index: int in range(ages.size()):
		var age: AgeDefinition = ages[index]
		assert_eq(age.age_id, expected_ids[index])
		assert_eq(age.order, index + 1)
		assert_eq(age.validate(), PackedStringArray(), "%s valid" % String(age.age_id))
		assert_false(age.description.strip_edges().is_empty(), "%s has description" % String(age.age_id))
		assert_true(is_finite(age.advance_time_seconds) and age.advance_time_seconds > 0.0)
	assert_eq(_age_cost(ages[0]), {"wood": 0, "stone": 0, "gold": 0, "food": 0}, "first age is free")
	var previous_weighted: float = 0.0
	for index: int in range(1, ages.size()):
		var age: AgeDefinition = ages[index]
		var cost: Dictionary = _age_cost(age)
		assert_true(int(cost["wood"]) >= 0 and int(cost["stone"]) >= 0 and int(cost["gold"]) >= 0 and int(cost["food"]) >= 0)
		var total_units: int = int(cost["wood"]) + int(cost["stone"]) + int(cost["gold"]) + int(cost["food"])
		assert_greater(float(total_units), 0.0, "%s has a non-zero advance cost" % String(age.age_id))
		var weighted: float = float(MatchSimulatorScript.weighted_cost(cost))
		assert_greater(weighted, previous_weighted, "%s weighted cost escalates" % String(age.age_id))
		previous_weighted = weighted
		assert_true(age.advance_time_seconds >= 25.0 and age.advance_time_seconds <= 90.0, "research time in 25-90 s band")
	# Current target table (food-priced Feudal/Castle/Imperial): weighted
	# 250 food = 312.5 -> 70 gold + 150 food = 327.5 -> 75 gold + 185 food = 381.25.
	assert_almost_eq(float(MatchSimulatorScript.weighted_cost(_age_cost(ages[1]))), 312.5, 0.001)
	assert_almost_eq(float(MatchSimulatorScript.weighted_cost(_age_cost(ages[2]))), 327.5, 0.001)
	assert_almost_eq(float(MatchSimulatorScript.weighted_cost(_age_cost(ages[3]))), 381.25, 0.001)


func test_age_costs_guard_early_economy_and_escalate_by_resource() -> void:
	var ages: Array[AgeDefinition] = _ages_by_order()
	var feudal: Dictionary = _age_cost(ages[1])
	var castle: Dictionary = _age_cost(ages[2])
	var imperial: Dictionary = _age_cost(ages[3])
	# Feudal is paid with food only (no gold, stone or wood gate) so early
	# sheep/berries/Farms can fund it without starving the first army.
	assert_eq(int(feudal["gold"]), 0, "Feudal paid without gold")
	assert_eq(int(feudal["stone"]), 0, "Feudal paid without stone")
	assert_eq(int(feudal["wood"]), 0, "Feudal paid without wood")
	assert_true(int(feudal["food"]) > 0, "Feudal is a food investment")
	# Castle and Imperial introduce gold and escalate in both gold and food.
	assert_greater(int(castle["gold"]), 0)
	assert_greater(int(castle["food"]), 0)
	assert_greater(int(imperial["gold"]), int(castle["gold"]))
	assert_greater(int(imperial["food"]), int(castle["food"]))
	assert_greater(float(MatchSimulatorScript.weighted_cost(imperial)), float(MatchSimulatorScript.weighted_cost(castle)))
	assert_greater(float(MatchSimulatorScript.weighted_cost(castle)), float(MatchSimulatorScript.weighted_cost(feudal)))


func test_weighted_cost_and_format_helpers() -> void:
	var simulator: RefCounted = _simulator()
	assert_almost_eq(float(simulator.call("weighted_cost", {"wood": 100, "stone": 40, "gold": 20})), 190.0, 0.001)
	assert_almost_eq(float(simulator.call("weighted_cost", {"food": 4, "gold": 3})), 11.0, 0.001)
	assert_almost_eq(float(simulator.call("weighted_cost", {})), 0.0, 0.001)
	assert_eq(String(simulator.call("format_time", -1.0)), "—")
	assert_eq(String(simulator.call("format_time", 0.0)), "0:00")
	assert_eq(String(simulator.call("format_time", 194.8)), "3:15")
	assert_eq(String(simulator.call("format_time", 600.0)), "10:00")
	assert_eq(String(simulator.call("format_time", 1080.0)), "18:00")
	assert_eq(String(simulator.call("format_age_time", -1.0)), "—")
	assert_eq(String(simulator.call("format_age_time", 194.8)), "3:15 (195s)")


func test_default_and_quick_scenarios_cover_pacing_batch() -> void:
	var simulator: RefCounted = _simulator()
	var scenarios: Array = simulator.call("default_scenarios") as Array
	var quick: Array = simulator.call("quick_scenarios") as Array
	assert_eq(scenarios.size(), 5)
	assert_eq(quick.size(), 2)
	var names: Array[String] = []
	for raw_scenario: Variant in scenarios:
		var scenario: Dictionary = raw_scenario as Dictionary
		var name: String = String(scenario.get("name", ""))
		assert_false(name.is_empty())
		assert_false(names.has(name), "unique scenario name %s" % name)
		names.append(name)
		var players: int = int(scenario.get("players", 0))
		assert_true(players == 2 or players == 4)
		var size_id: StringName = StringName(String(scenario.get("size_id", "")))
		assert_true(MapSizePreset.is_valid_size_id(size_id), "known size preset %s" % String(size_id))
		assert_true(MapSizePreset.is_valid_player_count(size_id, players), "size/player count valid %s" % name)
		var map_type_id: StringName = StringName(String(scenario.get("map_type_id", "")))
		assert_true(MapArchetypeRegistry.is_valid_id(map_type_id), "known map archetype %s" % String(map_type_id))
		var nations: Array = scenario.get("nations", []) as Array
		assert_eq(nations.size(), players)
		for raw_nation: Variant in nations:
			assert_true(MatchSimulatorScript.ALL_NATIONS.has(String(raw_nation)), "known nation %s" % String(raw_nation))
		if bool(scenario.get("authored_map", false)):
			assert_eq(int(scenario.get("seed", -1)), 0)
		else:
			assert_greater(int(scenario.get("seed", 0)), 0)
	for raw_quick: Variant in quick:
		var quick_name: String = String((raw_quick as Dictionary).get("name", ""))
		assert_true(names.has(quick_name), "quick scenario %s is in the default batch" % quick_name)
	# Repeated calls are deterministic and scenario order stays fixed.
	assert_eq(JSON.stringify(simulator.call("default_scenarios")), JSON.stringify(scenarios))
	var by_name: Dictionary = {}
	for raw_scenario: Variant in scenarios:
		var scenario: Dictionary = raw_scenario as Dictionary
		by_name[String(scenario["name"])] = scenario
	assert_eq(String((by_name["four_seed7_ffa"] as Dictionary)["team_mode"]), "ffa")
	assert_eq(String((by_name["four_seed11_2v2"] as Dictionary)["team_mode"]), "two_teams")


func test_aggregate_results_computes_pacing_medians_and_flows() -> void:
	var results: Array[Dictionary] = [
		{
			"duration": 600.0, "match_over": true,
			"players": [
				{"feudal": 180.0, "castle": 420.0, "imperial": -1.0,
					"gained": {"wood": 100, "stone": 20, "gold": 30, "food": 10},
					"spent": {"wood": 80, "stone": 10, "gold": 20, "food": 0},
					"units_trained_by_id": {"unit.worker": 3, "unit.militia": 2}},
				{"feudal": 220.0, "castle": -1.0, "imperial": -1.0,
					"gained": {"wood": 50, "stone": 0, "gold": 10, "food": 0},
					"spent": {"wood": 40, "stone": 0, "gold": 0, "food": 0},
					"units_trained_by_id": {"unit.worker": 1}},
			],
		},
		{
			"duration": 900.0, "match_over": true,
			"players": [
				{"feudal": 240.0, "castle": 480.0, "imperial": 720.0,
					"gained": {"wood": 0, "stone": 0, "gold": 0, "food": 0},
					"spent": {"wood": 0, "stone": 0, "gold": 0, "food": 0},
					"units_trained_by_id": {}},
				{"feudal": -1.0, "castle": -1.0, "imperial": -1.0,
					"gained": {"wood": 0, "stone": 0, "gold": 0, "food": 0},
					"spent": {"wood": 0, "stone": 0, "gold": 0, "food": 0},
					"units_trained_by_id": {}},
			],
		},
		{
			"duration": 1080.0, "match_over": false,
			"players": [
				{"feudal": -1.0, "castle": -1.0, "imperial": -1.0,
					"gained": {"wood": 0, "stone": 0, "gold": 0, "food": 0},
					"spent": {"wood": 0, "stone": 0, "gold": 0, "food": 0},
					"units_trained_by_id": {}},
				{"feudal": -1.0, "castle": -1.0, "imperial": -1.0,
					"gained": {"wood": 0, "stone": 0, "gold": 0, "food": 0},
					"spent": {"wood": 0, "stone": 0, "gold": 0, "food": 0},
					"units_trained_by_id": {}},
			],
		},
	]
	var aggregate: Dictionary = MatchSimulatorScript.aggregate_results(results)
	assert_eq(int(aggregate["scenarios"]), 3)
	assert_eq(int(aggregate["finished"]), 2)
	assert_eq(int(aggregate["player_runs"]), 6)
	assert_almost_eq(float(aggregate["median_duration"]), 750.0, 0.001)
	assert_almost_eq(float(aggregate["mean_duration"]), 750.0, 0.001)
	assert_almost_eq(float(aggregate["mean_all_duration"]), 860.0, 0.001)
	var feudal: Dictionary = aggregate["feudal"] as Dictionary
	assert_eq(int(feudal["reached"]), 3)
	assert_eq(int(feudal["total"]), 6)
	assert_almost_eq(float(feudal["median_seconds"]), 220.0, 0.001)
	assert_almost_eq(float(feudal["min_seconds"]), 180.0, 0.001)
	assert_almost_eq(float(feudal["max_seconds"]), 240.0, 0.001)
	var castle: Dictionary = aggregate["castle"] as Dictionary
	assert_eq(int(castle["reached"]), 2)
	assert_almost_eq(float(castle["median_seconds"]), 450.0, 0.001)
	var imperial: Dictionary = aggregate["imperial"] as Dictionary
	assert_eq(int(imperial["reached"]), 1)
	assert_almost_eq(float(imperial["median_seconds"]), 720.0, 0.001)
	assert_almost_eq(float(aggregate["first_feudal"]), 180.0, 0.001)
	assert_almost_eq(float(aggregate["first_imperial"]), 720.0, 0.001)
	var avg_gained: Dictionary = aggregate["avg_gained"] as Dictionary
	assert_almost_eq(float(avg_gained["wood"]), 25.0, 0.001)
	assert_almost_eq(float(avg_gained["gold"]), 40.0 / 6.0, 0.001)
	var avg_spent: Dictionary = aggregate["avg_spent"] as Dictionary
	assert_almost_eq(float(avg_spent["wood"]), 20.0, 0.001)
	var trained: Dictionary = aggregate["units_trained_by_id"] as Dictionary
	assert_eq(int(trained["unit.worker"]), 4)
	assert_eq(int(trained["unit.militia"]), 2)


func test_evaluate_targets_classifies_pass_fail_and_snowball() -> void:
	var ideal: Dictionary = {"aggregate": _ideal_aggregate()}
	var passed: Dictionary = MatchSimulatorScript.evaluate_targets(ideal)
	assert_true(bool(passed["all_ok"]), "ideal batch passes every target")
	var checks: Dictionary = passed["checks"] as Dictionary
	for key: String in ["feudal", "castle", "imperial", "match_end"]:
		assert_true(bool((checks[key] as Dictionary)["ok"]), "%s passes" % key)
	var snowball: Dictionary = passed["snowball"] as Dictionary
	assert_true(bool(snowball["ok"]))
	assert_true(bool(snowball["costs_escalating"]), "current age costs escalate")

	var stalled: Dictionary = {"aggregate": _ideal_aggregate()}
	(stalled["aggregate"] as Dictionary)["finished"] = 1
	(stalled["aggregate"] as Dictionary)["median_duration"] = 500.0
	(stalled["aggregate"] as Dictionary)["castle"] = {"reached": 1, "total": 4, "median_seconds": 528.0, "within_target": 1}
	(stalled["aggregate"] as Dictionary)["imperial"] = {"reached": 0, "total": 4, "median_seconds": 0.0}
	var failed: Dictionary = MatchSimulatorScript.evaluate_targets(stalled)
	assert_false(bool(failed["all_ok"]))
	var failed_checks: Dictionary = failed["checks"] as Dictionary
	assert_true(bool((failed_checks["feudal"] as Dictionary)["ok"]), "Feudal still passes")
	assert_false(bool((failed_checks["castle"] as Dictionary)["ok"]), "only 1/4 by 8:00 fails Castle target")
	assert_false(bool((failed_checks["imperial"] as Dictionary)["ok"]), "unreached Imperial fails")
	assert_false(bool((failed_checks["match_end"] as Dictionary)["ok"]), "unfinished scenarios and 8:20 finish fail match target")

	var early: Dictionary = {"aggregate": _ideal_aggregate()}
	(early["aggregate"] as Dictionary)["first_feudal"] = 90.0
	var runaway: Dictionary = MatchSimulatorScript.evaluate_targets(early)
	assert_false(bool(runaway["all_ok"]))
	assert_false(bool((runaway["snowball"] as Dictionary)["ok"]), "Feudal before 2:00 fails snowball guard")
	assert_true(bool((runaway["checks"] as Dictionary)["feudal"]["ok"]), "median still in window")


func test_wall_cap_defaults_keep_full_batch_honest_and_quick_bounded() -> void:
	assert_almost_eq(float(MatchSimulatorScript.DEFAULT_WALL_CAP_SECONDS), 0.0, 0.001, "full batch has no wall-clock abort guard")
	assert_greater(float(MatchSimulatorScript.QUICK_WALL_CAP_SECONDS), 0.0, "quick CI mode keeps a bounded guard")
	var simulator: RefCounted = _simulator()
	var full: Array = simulator.call("default_scenarios") as Array
	for raw_scenario: Variant in full:
		var scenario: Dictionary = raw_scenario as Dictionary
		assert_false(scenario.has("wall_cap_seconds"), "full scenario %s uses unbounded measurement" % String(scenario.get("name", "")))
	var quick: Array = simulator.call("quick_scenarios") as Array
	assert_eq(quick.size(), 2)
	for raw_quick: Variant in quick:
		var quick_scenario: Dictionary = raw_quick as Dictionary
		assert_almost_eq(
			float(quick_scenario.get("wall_cap_seconds", -1.0)),
			float(MatchSimulatorScript.QUICK_WALL_CAP_SECONDS), 0.001,
			"quick scenario %s is wall-bounded" % String(quick_scenario.get("name", ""))
		)


func test_ai_research_priority_covers_every_technology_and_core_gates() -> void:
	var definitions: Dictionary = SkirmishContentRegistry.get_technology_definitions()
	assert_eq(definitions.size(), 22)
	assert_eq(SkirmishAiController.RESEARCH_PRIORITY.size(), definitions.size(), "priority list covers every authored tech once")
	for raw_tech_id: Variant in definitions.keys():
		var tech_id: StringName = StringName(String(raw_tech_id))
		assert_true(SkirmishAiController.RESEARCH_PRIORITY.has(tech_id), "AI research priority includes %s" % String(tech_id))
	for required_id: StringName in [
		&"building.resource_camp", &"building.barracks", &"building.blacksmith",
		&"building.workshop", &"building.farm", &"building.field",
	]:
		assert_true(SkirmishAiController.CORE_ECONOMY_GATE_IDS.has(required_id), "core economy gate includes %s" % String(required_id))
	assert_true(SkirmishAiController.AGE_START_SECONDS > 0.0)
	assert_greater(float(SkirmishAiController.ARMY_GOAL_DURING_SAVE), 0.0)
	assert_true(SkirmishAiController.STONE_STOCK_GOAL > 0)
	assert_true(MatchSimulatorScript.DEFAULT_WALL_CAP_SECONDS <= 0.0)
	assert_true(SkirmishAiController.CONCESSION_MIN_SECONDS >= 480.0)


func test_build_markdown_renders_target_check_section() -> void:
	var report: Dictionary = {
		"count": 2,
		"wall_time_seconds": 12.5,
		"aggregate": _ideal_aggregate(),
		"scenarios": [] as Array[Dictionary],
	}
	var markdown: String = MatchSimulatorScript.build_markdown(report)
	assert_true(markdown.contains("# Wars of Zurna — AI Match Balance Simulation"))
	assert_true(markdown.contains("## Target check"))
	assert_true(markdown.contains("| Feudal | 2:00–5:00 | 3:20 (4/4 reached) | PASS |"))
	assert_true(markdown.contains("| Castle | ≤ 8:00 (most runs) | 7:30 (4/4 reached, 4/4 by 8:00) | PASS |"))
	assert_true(markdown.contains("| Imperial | reachable | 11:40 (2/4 reached) | PASS |"))
	assert_true(markdown.contains("| Match end | 8:00–12:00 | 12:00 (2/2 finished) | PASS |"))
	assert_true(markdown.contains("- Overall target check: PASS"))


func test_build_markdown_renders_map_size_archetype_and_wall_metadata() -> void:
	var report: Dictionary = {
		"count": 1,
		"wall_time_seconds": 42.0,
		"aggregate": _ideal_aggregate(),
		"scenarios": [{
			"scenario": "fixture_map", "team_mode": "ffa", "duration": 600.0,
			"match_over": true, "aborted_wall_cap": false, "wall_time_seconds": 12.3,
			"winner_player_id": 1, "winner_team": 1, "winner_nation": "nation.aurelith",
			"winner_age": "age.castle", "players": [],
			"map": {
				"authored": true, "size_id": "duel", "seed": 0,
				"map_type_id": "mainland", "ground_size": [144.0, 132.0],
			},
		}],
	}
	var markdown: String = MatchSimulatorScript.build_markdown(report)
	assert_true(markdown.contains("| fixture_map | authored/mainland 144×132 | ffa | 10:00 | 12.3s | yes |"), "map metadata row")
	var capped: Dictionary = report.duplicate(true)
	((capped["scenarios"] as Array)[0] as Dictionary)["aborted_wall_cap"] = true
	((capped["scenarios"] as Array)[0] as Dictionary)["match_over"] = false
	assert_true(MatchSimulatorScript.build_markdown(capped).contains("| wall cap |"), "wall-cap abort is visible")
