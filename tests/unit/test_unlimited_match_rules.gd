extends "res://tests/framework/test_case.gd"
## Focused pure-rule tests for unlimited matches (no time limit): elapsed time
## is tracked for duration only; score target + sudden death decide territory
## victory; legacy time-limit values are coerced to the 0.0 sentinel.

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


func test_score_target_win_tie_and_sudden_death_only() -> void:
	var state: Dictionary = TerritoryVictoryRules.make_state(60.0, 100.0)
	var below: Dictionary = TerritoryVictoryRules.step(state, {1: 99.0, 2: 99.0}, [1, 2] as Array[int], [] as Array[int], 1000.0)
	assert_false(bool(below["finished"]), "tie below target stays live even after old limit")
	assert_false(bool(below["sudden_death"]), "no timer tiebreak")
	var win: Dictionary = TerritoryVictoryRules.step(below, {1: 100.0, 2: 20.0}, [1, 2] as Array[int], [] as Array[int], 1.0)
	assert_true(bool(win["finished"]))
	assert_eq(int(win["winner_team_id"]), 1)
	assert_eq(win["reason"], TerritoryVictoryRules.REASON_SCORE_TARGET)
	var tie: Dictionary = TerritoryVictoryRules.step(state, {1: 100.0, 2: 100.0}, [1, 2] as Array[int], [] as Array[int], 1.0)
	assert_false(bool(tie["finished"]), "tied target does not finish")
	assert_true(bool(tie["sudden_death"]), "tie at score target enters sudden death")
	var idle: Dictionary = TerritoryVictoryRules.step(tie, {1: 100.0, 2: 100.0}, [1, 2] as Array[int], [] as Array[int], 7200.0)
	assert_false(bool(idle["finished"]), "sudden death tie never ends on elapsed time")
	assert_true(bool(idle["sudden_death"]))
	var capture: Dictionary = TerritoryVictoryRules.step(idle, {1: 100.0, 2: 100.0}, [1, 2] as Array[int], [2] as Array[int], 0.1)
	assert_true(bool(capture["finished"]))
	assert_eq(int(capture["winner_team_id"]), 2)
	assert_eq(capture["reason"], TerritoryVictoryRules.REASON_SUDDEN_DEATH)
	var lead: Dictionary = TerritoryVictoryRules.step(idle, {1: 100.0, 2: 101.0}, [1, 2] as Array[int], [] as Array[int], 0.1)
	assert_true(bool(lead["finished"]), "strict lead wins in sudden death")
	assert_eq(int(lead["winner_team_id"]), 2)
	assert_eq(lead["reason"], TerritoryVictoryRules.REASON_SUDDEN_DEATH)
	var frozen: Dictionary = TerritoryVictoryRules.step(lead, {1: 999.0, 2: 0.0}, [1, 2] as Array[int], [1] as Array[int], 10.0)
	assert_eq(int(frozen["winner_team_id"]), 2, "finished state never re-resolves")
	assert_eq(frozen["reason"], TerritoryVictoryRules.REASON_SUDDEN_DEATH)
	assert_false(frozen["reason"] == TerritoryVictoryRules.REASON_TIME_LIMIT, "no live time_limit reason")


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
