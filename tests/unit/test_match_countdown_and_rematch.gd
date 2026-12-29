extends "res://tests/framework/test_case.gd"
## Test countdown state and rematch flow logic.


# --- Countdown state tests ----------------------------------------------------

func test_countdown_state_initialization() -> void:
	var state: Dictionary = MatchCountdownState.make_state(3.0)
	assert_eq(StringName(state.get("phase")), &"waiting")
	assert_eq(float(state.get("elapsed_seconds")), 0.0)
	assert_eq(float(state.get("countdown_seconds")), 3.0)
	assert_false(bool(state.get("finished")))


func test_countdown_duration_sanitization() -> void:
	var valid_3 = MatchCountdownState.sanitize_duration(3.0)
	assert_eq(valid_3, 3.0)
	
	var clamped_min = MatchCountdownState.sanitize_duration(0.5)
	assert_almost_eq(clamped_min, 1.0)
	
	var clamped_max = MatchCountdownState.sanitize_duration(15.0)
	assert_almost_eq(clamped_max, 10.0)
	
	var invalid = MatchCountdownState.sanitize_duration("bad")
	assert_almost_eq(invalid, 3.0)


func test_countdown_remaining_seconds() -> void:
	var state: Dictionary = MatchCountdownState.make_state(3.0)
	var remaining_before = MatchCountdownState.remaining_seconds(state)
	assert_eq(remaining_before, 0.0)
	
	# Transition to counting_down with all_players_ready=true (need delta > 0)
	# After stepping 0.1s, elapsed becomes 0.1s, remaining is 3.0 - 0.1 = 2.9
	state = MatchCountdownState.step(state, 0.1, true)
	var is_counting = MatchCountdownState.is_counting_down(state)
	assert_true(is_counting, "should be counting down after step with all_players_ready=true")
	
	var remaining_after = MatchCountdownState.remaining_seconds(state)
	assert_almost_eq(remaining_after, 2.9)


func test_countdown_step_waiting_to_countdown() -> void:
	var state: Dictionary = MatchCountdownState.make_state(3.0)
	var is_counting_before = MatchCountdownState.is_counting_down(state)
	assert_false(is_counting_before)
	
	# Transition to counting_down (need delta > 0)
	state = MatchCountdownState.step(state, 0.1, true)
	var is_counting_after = MatchCountdownState.is_counting_down(state)
	assert_true(is_counting_after)


func test_countdown_step_advances_time() -> void:
	var state: Dictionary = MatchCountdownState.make_state(3.0)
	state = MatchCountdownState.step(state, 0.1, true)  # Start counting
	
	state = MatchCountdownState.step(state, 1.0, true)
	var elapsed_1s = float(state.get("elapsed_seconds"))
	assert_almost_eq(elapsed_1s, 1.1)  # 0.1 + 1.0
	
	state = MatchCountdownState.step(state, 1.5, true)
	var elapsed_2_5s = float(state.get("elapsed_seconds"))
	assert_almost_eq(elapsed_2_5s, 2.6)  # 1.1 + 1.5


func test_countdown_completes() -> void:
	var state: Dictionary = MatchCountdownState.make_state(2.0)
	state = MatchCountdownState.step(state, 0.1, true)  # Start counting
	state = MatchCountdownState.step(state, 2.5, true)  # Overshoot by 0.5s
	
	var is_finished = MatchCountdownState.is_finished(state)
	assert_true(is_finished)
	
	var phase_finished = StringName(state.get("phase")) == &"finished"
	assert_true(phase_finished)
	
	var elapsed_clamped = float(state.get("elapsed_seconds"))
	assert_almost_eq(elapsed_clamped, 2.0)


func test_countdown_reset_on_unready() -> void:
	var state: Dictionary = MatchCountdownState.make_state(3.0)
	state = MatchCountdownState.step(state, 0.1, true)  # Start
	state = MatchCountdownState.step(state, 1.0, true)  # Tick 1s
	
	state = MatchCountdownState.reset_on_player_unready(state)
	var phase_reset = StringName(state.get("phase")) == &"waiting"
	assert_true(phase_reset)
	
	var elapsed_reset = float(state.get("elapsed_seconds"))
	assert_eq(elapsed_reset, 0.0)


# --- Rematch flow tests (duck-typed match stub) -----

func test_rematch_flow_initialization() -> void:
	var flow = NetworkMatchRematch.new()
	var stub_match = _make_stub_match()
	flow.setup(stub_match)
	
	assert_false(flow.is_rematch_requested())
	assert_false(flow.is_countdown_active())
	assert_eq(flow.get_rematch_countdown_seconds(), 0.0)


func test_rematch_request() -> void:
	var flow = NetworkMatchRematch.new()
	var stub_match = _make_stub_match()
	flow.setup(stub_match)
	
	# Test internal state without calling through stub methods
	flow._rematch_requested = true
	assert_true(flow.is_rematch_requested())


func test_rematch_countdown_starts() -> void:
	var flow = NetworkMatchRematch.new()
	var stub_match = _make_stub_match()
	flow.setup(stub_match)
	
	# Simulate all players ready
	flow._all_players_ready = true
	flow._countdown_state = MatchCountdownState.make_state(3.0)
	flow._countdown_state = MatchCountdownState.step(flow._countdown_state, 0.1, true)
	
	assert_true(flow.is_countdown_active())
	var secs = flow.get_rematch_countdown_seconds()
	assert_greater(secs, 2.8)
	assert_less_equal(secs, 3.0)


func test_rematch_countdown_advances() -> void:
	var flow = NetworkMatchRematch.new()
	var stub_match = _make_stub_match()
	flow.setup(stub_match)
	
	# Setup initial countdown state
	flow._all_players_ready = true
	flow._countdown_state = MatchCountdownState.make_state(3.0)
	flow._countdown_state = MatchCountdownState.step(flow._countdown_state, 0.1, true)
	
	var initial = flow.get_rematch_countdown_seconds()
	
	flow.update_rematch_countdown(1.0)
	var after_1s = flow.get_rematch_countdown_seconds()
	assert_true(after_1s < initial)
	assert_greater(after_1s, 1.75)  # 2.9 - 1.0 = 1.9
	assert_less_equal(after_1s, 2.0)


func test_rematch_countdown_unready_resets() -> void:
	var flow = NetworkMatchRematch.new()
	var stub_match = _make_stub_match()
	flow.setup(stub_match)
	
	flow.on_all_players_ready_for_rematch()
	flow.update_rematch_countdown(1.0)  # Tick 1s
	
	var before_reset = flow.get_rematch_countdown_seconds()
	flow.on_player_unready_for_rematch()
	var after_reset = flow.get_rematch_countdown_seconds()
	
	assert_false(flow.is_countdown_active())
	assert_eq(after_reset, 0.0)


# --- Helper ---------------------------------------------------------------

func _make_stub_match() -> Node:
	var stub = Node.new()
	stub.name = "StubMatch"
	stub.set_meta("is_match", true)
	return stub



