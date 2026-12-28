extends "res://tests/framework/test_case.gd"
## Focused pure-rule tests for unlimited matches (no time limit): elapsed time
## is tracked for duration only; territory score/captures never decide victory
## (combat-only elimination); legacy time-limit values are coerced to the 0.0
## sentinel.

const EPS: float = 0.0001


func test_defaults_and_sanitizers_are_unlimited() -> void:
	assert_almost_eq(TerritoryVictoryRules.UNLIMITED_TIME_LIMIT, 0.0, EPS)
	assert_almost_eq(TerritoryVictoryRules.DEFAULT_TIME_LIMIT_SECONDS, 0.0, EPS)
	for legacy: Variant in [900, 900.0, 0, 0.0, 5.0, 7200.0, -10.0, NAN, INF, "fast", null]:
		assert_almost_eq(TerritoryVictoryRules.sanitize_time_limit(legacy), 0.0, EPS,
			"legacy time limit %s coerced to unlimited" % str(legacy))
	var state: Dictionary = TerritoryVictoryRules.make_state(900.0, 600.0)
	assert_almost_eq(float(state.get("time_limit_seconds", -1.0)), 0.0, EPS)
	assert_almost_eq(TerritoryVictoryRules.time_remaining(state), 0.0, EPS, "unlimited sentinel")
	assert_true(TerritoryVictoryRules.REASONS.has(TerritoryVictoryRules.REASON_TIME_LIMIT),
		"legacy reason stays parseable")


func test_elapsed_tracks_indefinitely_without_warning_or_finish() -> void:
	var state: Dictionary = TerritoryVictoryRules.make_state(5.0, 1000.0)
	var scores: Dictionary = {1: 10.0, 2: 4.0}
	var total: float = 0.0
	# Ten simulated hours in 60 s ticks: still live, no warning, no sudden death.
	for index: int in range(600):
		state = TerritoryVictoryRules.step(state, scores, [1, 2] as Array[int], [] as Array[int], 60.0)
		total += 60.0
		if index % 100 == 0:
			assert_false(bool(state.get("finished", false)), "still live at %.0f s" % total)
		assert_false(bool(state.get("time_warning", true)), "no timer warning ever")
		assert_almost_eq(float(state.get("time_warning_seconds", -1.0)), 0.0, EPS)
		assert_false(bool(state.get("sudden_death", false)), "score lead below target is not sudden death")
	assert_false(bool(state["finished"]), "elapsed time never ends the match")
	assert_almost_eq(float(state["elapsed_seconds"]), total, 0.01, "elapsed tracked across ticks")
	assert_almost_eq(float(state["time_limit_seconds"]), 0.0, EPS)
	assert_eq(state["reason"], &"")
	assert_almost_eq(TerritoryVictoryRules.time_remaining(state), 0.0, EPS)


func test_territory_score_and_captures_never_finish_match() -> void:
	var state: Dictionary = TerritoryVictoryRules.make_state(60.0, 100.0)
	var below: Dictionary = TerritoryVictoryRules.step(state, {1: 99.0, 2: 99.0}, [1, 2] as Array[int], [] as Array[int], 1000.0)
	assert_false(bool(below["finished"]), "tie below target stays live even after old limit")
	assert_false(bool(below["sudden_death"]), "no timer tiebreak")
	var over: Dictionary = TerritoryVictoryRules.step(below, {1: 500.0, 2: 20.0}, [1, 2] as Array[int], [] as Array[int], 1.0)
	assert_false(bool(over["finished"]), "reaching score target never ends a match")
	assert_eq(int(over["winner_team_id"]), 0)
	assert_eq(over["reason"], &"")
	assert_false(bool(over["sudden_death"]))
	var tie: Dictionary = TerritoryVictoryRules.step(state, {1: 100.0, 2: 100.0}, [1, 2] as Array[int], [] as Array[int], 1.0)
	assert_false(bool(tie["finished"]), "tied target stays live")
	assert_false(bool(tie["sudden_death"]), "no sudden death tiebreak")
	var capture: Dictionary = TerritoryVictoryRules.step(tie, {1: 100.0, 2: 100.0}, [1, 2] as Array[int], [2] as Array[int], 7200.0)
	assert_false(bool(capture["finished"]), "captures and long elapsed time never finish")
	assert_eq(int(capture["winner_team_id"]), 0)
	assert_eq(capture["reason"], &"")
	assert_false(capture["reason"] == TerritoryVictoryRules.REASON_TIME_LIMIT, "no live time_limit reason")


func test_empty_state_and_invalid_delta_compat_keys() -> void:
	var from_empty: Dictionary = TerritoryVictoryRules.step({}, {1: 50.0}, [1] as Array[int], [] as Array[int], 10.0)
	assert_false(bool(from_empty["finished"]))
	assert_almost_eq(float(from_empty["elapsed_seconds"]), 10.0, EPS)
	assert_almost_eq(float(from_empty["time_limit_seconds"]), 0.0, EPS)
	assert_false(bool(from_empty.get("time_warning", true)))
	assert_almost_eq(float(from_empty.get("time_warning_seconds", -1.0)), 0.0, EPS)
	var bad_delta: Dictionary = TerritoryVictoryRules.step(from_empty, {1: 999.0}, [1] as Array[int], [] as Array[int], NAN)
	assert_false(bool(bad_delta["finished"]))
	assert_almost_eq(float(bad_delta["elapsed_seconds"]), 10.0, EPS, "invalid delta does not advance clock")
