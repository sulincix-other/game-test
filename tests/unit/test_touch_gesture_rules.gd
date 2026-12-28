extends "res://tests/framework/test_case.gd"
## Pure deterministic tests for TouchGestureRules (no scene tree needed).


func _press(rules: TouchGestureRules, index: int, pos: Vector2, time: float) -> Dictionary:
	return rules.press(index, pos, time)


func _drag(rules: TouchGestureRules, index: int, pos: Vector2, time: float = 0.0) -> Dictionary:
	return rules.drag(index, pos, time)


func _release(rules: TouchGestureRules, index: int, pos: Vector2, time: float) -> Dictionary:
	return rules.release(index, pos, time)


func test_one_finger_tap_and_drag_produce_no_gesture_action() -> void:
	var rules: TouchGestureRules = TouchGestureRules.new()
	assert_true(_press(rules, 0, Vector2(100, 100), 0.0).is_empty(), "primary press waits")
	assert_eq(rules.get_state(), TouchGestureRules.State.ONE_FINGER)
	assert_false(rules.requires_mouse_suppression(), "one finger keeps emulated mouse")
	assert_true(_drag(rules, 0, Vector2(160, 130), 0.05).is_empty(), "one-finger drag passes through")
	assert_true(_release(rules, 0, Vector2(160, 130), 0.1).is_empty(), "one-finger tap/release no action")
	assert_true(rules.is_idle(), "released one-finger gesture returns to idle")
	# Quick stationary tap also produces nothing.
	assert_true(_press(rules, 0, Vector2(10, 10), 1.0).is_empty())
	assert_true(_release(rules, 0, Vector2(12, 11), 1.08).is_empty())
	assert_true(rules.is_idle())


func test_long_press_fires_once_and_waits_for_all_fingers() -> void:
	var rules: TouchGestureRules = TouchGestureRules.new()
	_press(rules, 0, Vector2(300, 220), 0.0)
	assert_true(rules.tick(0.2).is_empty(), "before threshold nothing fires")
	var action: Dictionary = rules.tick(0.45)
	assert_eq(action.get("type", &""), &"long_press", "long-press fires at threshold")
	assert_eq(action.get("position", Vector2.ZERO), Vector2(300, 220), "at the held position")
	assert_true(rules.requires_mouse_suppression(), "fired long-press suppresses emulated mouse")
	assert_true(rules.tick(0.6).is_empty(), "long-press never repeats while held")
	assert_true(rules.tick(2.0).is_empty(), "still no repeat")
	# A finger touching down after the command is swallowed until every finger lifts.
	assert_true(_press(rules, 1, Vector2(500, 400), 0.7).is_empty())
	assert_true(_release(rules, 0, Vector2(300, 220), 0.8).is_empty(), "extra finger still down")
	assert_true(rules.requires_mouse_suppression())
	var ended: Dictionary = _release(rules, 1, Vector2(500, 400), 0.9)
	assert_eq(ended.get("type", &""), &"gesture_ended")
	assert_true(rules.is_idle())
	assert_false(rules.requires_mouse_suppression())


func test_long_press_cancelled_by_movement_or_second_finger() -> void:
	var rules: TouchGestureRules = TouchGestureRules.new()
	_press(rules, 0, Vector2(100, 100), 0.0)
	_drag(rules, 0, Vector2(100, 119), 0.1)  # 19 px > 18 px long-press slop
	assert_true(rules.tick(0.5).is_empty(), "moving finger never fires long-press")
	assert_true(_release(rules, 0, Vector2(100, 119), 0.55).is_empty())
	var rules_two: TouchGestureRules = TouchGestureRules.new()
	_press(rules_two, 0, Vector2(100, 100), 0.0)
	_press(rules_two, 1, Vector2(200, 100), 0.1)
	assert_true(rules_two.tick(0.9).is_empty(), "second finger cancels long-press")
	assert_eq(rules_two.get_state(), TouchGestureRules.State.MULTI)


func test_two_finger_tap_emits_centroid_after_both_lift() -> void:
	var rules: TouchGestureRules = TouchGestureRules.new()
	_press(rules, 0, Vector2(100, 100), 0.0)
	var start: Dictionary = _press(rules, 1, Vector2(200, 140), 0.05)
	assert_eq(start.get("type", &""), &"multi_started")
	assert_eq(start.get("centroid", Vector2.ZERO), Vector2(150, 120))
	assert_true(rules.requires_mouse_suppression(), "multi-touch suppresses emulated mouse")
	_drag(rules, 0, Vector2(106, 104), 0.08)
	_drag(rules, 1, Vector2(204, 142), 0.10)
	assert_true(_release(rules, 0, Vector2(106, 104), 0.15).is_empty(), "one finger left")
	assert_true(rules.requires_mouse_suppression(), "still suppressing until both lift")
	var action: Dictionary = _release(rules, 1, Vector2(204, 142), 0.22)
	assert_eq(action.get("type", &""), &"two_finger_tap", "quick still two-finger tap fires")
	assert_eq(action.get("position", Vector2.ZERO), Vector2(155, 123), "centroid of final positions")
	assert_true(rules.is_idle())
	assert_false(rules.requires_mouse_suppression())


func test_two_finger_tap_rejected_when_slow_or_moved_past_slop() -> void:
	var slow: TouchGestureRules = TouchGestureRules.new()
	_press(slow, 0, Vector2(100, 100), 0.0)
	_press(slow, 1, Vector2(200, 100), 0.05)
	_release(slow, 1, Vector2(200, 100), 0.2)
	var slow_result: Dictionary = _release(slow, 0, Vector2(100, 100), 0.40)
	assert_true(slow_result.is_empty(), "held longer than 0.35 s is not a two-finger tap")
	assert_true(slow.is_idle())
	var moved: TouchGestureRules = TouchGestureRules.new()
	_press(moved, 0, Vector2(100, 100), 0.0)
	_press(moved, 1, Vector2(200, 100), 0.02)
	_drag(moved, 0, Vector2(130, 100), 0.05)  # 30 px > 24 px tap slop
	_release(moved, 1, Vector2(200, 100), 0.08)
	var moved_result: Dictionary = _release(moved, 0, Vector2(130, 100), 0.12)
	assert_true(moved_result.is_empty(), "movement past slop already drove the camera, no tap")
	assert_true(moved.is_idle())
	# A primary finger that box-dragged before the second finger arrived can
	# still pan/pinch but never turns into a two-finger tap.
	var late: TouchGestureRules = TouchGestureRules.new()
	_press(late, 0, Vector2(100, 100), 0.0)
	_drag(late, 0, Vector2(130, 100), 0.05)
	_press(late, 1, Vector2(200, 100), 0.06)
	_drag(late, 0, Vector2(140, 100), 0.08)
	_release(late, 1, Vector2(200, 100), 0.10)
	assert_true(_release(late, 0, Vector2(140, 100), 0.12).is_empty(), "no tap after box drag")


func test_pinch_ratio_and_zoom_steps_in_and_out() -> void:
	var rules: TouchGestureRules = TouchGestureRules.new()
	_press(rules, 0, Vector2(100, 100), 0.0)
	_press(rules, 1, Vector2(200, 100), 0.0)
	assert_true(_drag(rules, 1, Vector2(210, 100), 0.01).is_empty(), "inside slop: no zoom yet")
	var apart: Dictionary = _drag(rules, 1, Vector2(250, 100), 0.02)
	assert_eq(apart.get("type", &""), &"multi_drag")
	assert_almost_eq(float(apart.get("pinch_ratio", 0.0)), 1.5, 0.001, "fingers apart ratio > 1")
	assert_greater(float(apart.get("zoom_steps", 0.0)), 0.0, "apart zooms in")
	assert_almost_eq(float(apart.get("pan_delta", Vector2.ZERO).x), 25.0, 0.001, "centroid catch-up")
	assert_true(rules.is_multi_activated())
	var together: Dictionary = _drag(rules, 1, Vector2(210, 100), 0.03)
	assert_less_equal(float(together.get("pinch_ratio", 9.0)), 1.0, "fingers together ratio < 1")
	assert_less_equal(float(together.get("zoom_steps", 9.0)), 0.0, "together zooms out")
	assert_almost_eq(float(together.get("pinch_ratio", 0.0)), 110.0 / 150.0, 0.001, "incremental ratio")
	assert_true(absf(float(together.get("zoom_steps", 0.0))) <= TouchGestureRules.MAX_ZOOM_STEPS_PER_EVENT)
	# Pure helper sign conventions and edge cases.
	assert_greater(TouchGestureRules.pinch_ratio_to_zoom_steps(2.0), 0.0)
	assert_less_equal(TouchGestureRules.pinch_ratio_to_zoom_steps(0.5), 0.0)
	assert_almost_eq(TouchGestureRules.pinch_ratio_to_zoom_steps(1.0), 0.0)
	assert_almost_eq(TouchGestureRules.pinch_ratio_to_zoom_steps(0.0), 0.0, 0.0001, "invalid ratio is zero")


func test_two_finger_pan_delta_matches_centroid_movement() -> void:
	var rules: TouchGestureRules = TouchGestureRules.new()
	_press(rules, 0, Vector2(100, 100), 0.0)
	_press(rules, 1, Vector2(200, 100), 0.0)
	assert_true(_drag(rules, 0, Vector2(120, 110), 0.01).is_empty(), "22 px move stays inside slop")
	var first: Dictionary = _drag(rules, 0, Vector2(150, 120), 0.02)
	assert_eq(first.get("type", &""), &"multi_drag")
	assert_almost_eq(float(first.get("pan_delta", Vector2.ZERO).x), 25.0, 0.001, "centroid +25 x")
	assert_almost_eq(float(first.get("pan_delta", Vector2.ZERO).y), 10.0, 0.001, "centroid +10 y")
	var second: Dictionary = _drag(rules, 1, Vector2(250, 120), 0.03)
	assert_almost_eq(float(second.get("pan_delta", Vector2.ZERO).x), 25.0, 0.001, "second finger +25 x")
	assert_almost_eq(float(second.get("pan_delta", Vector2.ZERO).y), 10.0, 0.001, "second finger +10 y")
	# Both fingers translated by (+50,+20): the pan deltas sum to the centroid
	# shift and the intermediate pinch in/out cancels exactly.
	var net_pan: Vector2 = (
		(first.get("pan_delta", Vector2.ZERO) as Vector2)
		+ (second.get("pan_delta", Vector2.ZERO) as Vector2)
	)
	assert_almost_eq(net_pan.x, 50.0, 0.001, "net pan x = centroid shift 50")
	assert_almost_eq(net_pan.y, 20.0, 0.001, "net pan y = centroid shift 20")
	assert_almost_eq(
		float(first.get("zoom_steps", 0.0)) + float(second.get("zoom_steps", 0.0)),
		0.0,
		0.001,
		"parallel translation has zero net zoom"
	)
	# Combined pinch + pan in one drag event.
	var combined: Dictionary = _drag(rules, 1, Vector2(300, 150), 0.04)
	assert_greater(float(combined.get("zoom_steps", 0.0)), 0.0, "still pinching apart")
	assert_greater(float(combined.get("pan_delta", Vector2.ZERO).length()), 0.0, "and panning together")


func test_third_finger_is_ignored_and_tap_disqualified() -> void:
	var rules: TouchGestureRules = TouchGestureRules.new()
	_press(rules, 0, Vector2(100, 100), 0.0)
	_press(rules, 1, Vector2(200, 100), 0.0)
	assert_true(_press(rules, 2, Vector2(900, 700), 0.01).is_empty(), "third press ignored")
	assert_eq(rules.get_centroid(), Vector2(150, 100), "centroid unchanged by third finger")
	assert_almost_eq(rules.get_pinch_distance(), 100.0, 0.001, "distance unchanged by third finger")
	assert_true(_drag(rules, 2, Vector2(950, 50), 0.02).is_empty(), "third finger drag ignored")
	assert_eq(rules.get_centroid(), Vector2(150, 100), "centroid still ignores third finger")
	var moved: Dictionary = _drag(rules, 0, Vector2(60, 100), 0.03)
	assert_eq(moved.get("type", &""), &"multi_drag", "tracked pair still pinches/pans")
	assert_almost_eq(float(moved.get("pinch_ratio", 0.0)), 1.4, 0.001, "ratio uses only tracked pair")
	assert_true(_release(rules, 2, Vector2(950, 50), 0.05).is_empty(), "third release ignored")
	var last: Dictionary = _release(rules, 1, Vector2(200, 100), 0.08)
	assert_true(last.is_empty(), "three-finger gesture never becomes a two-finger tap")
	# Tracked pair lifted while the third finger is still down: stay suppressed
	# until it lifts, then finish cleanly.
	var rules_hold: TouchGestureRules = TouchGestureRules.new()
	_press(rules_hold, 0, Vector2(100, 100), 0.0)
	_press(rules_hold, 1, Vector2(200, 100), 0.0)
	_press(rules_hold, 2, Vector2(300, 100), 0.01)
	_release(rules_hold, 0, Vector2(100, 100), 0.05)
	_release(rules_hold, 1, Vector2(200, 100), 0.06)
	assert_true(rules_hold.requires_mouse_suppression(), "held third finger keeps suppression")
	assert_true(_drag(rules_hold, 2, Vector2(320, 100), 0.07).is_empty(), "leftover finger ignored")
	var ended: Dictionary = _release(rules_hold, 2, Vector2(320, 100), 0.10)
	assert_eq(ended.get("type", &""), &"gesture_ended")
	assert_true(rules_hold.is_idle())


func test_reset_and_unknown_releases_cleanup() -> void:
	var rules: TouchGestureRules = TouchGestureRules.new()
	assert_true(_release(rules, 4, Vector2(1, 1), 0.0).is_empty(), "release while idle is ignored")
	_press(rules, 0, Vector2(100, 100), 0.0)
	_press(rules, 1, Vector2(200, 100), 0.0)
	_drag(rules, 0, Vector2(60, 100), 0.02)
	assert_true(rules.requires_mouse_suppression())
	assert_true(_drag(rules, 9, Vector2(0, 0), 0.03).is_empty(), "unknown finger drag ignored")
	rules.reset()
	assert_true(rules.is_idle())
	assert_false(rules.requires_mouse_suppression())
	assert_true(rules.tick(10.0).is_empty())
	_press(rules, 3, Vector2(50, 50), 11.0)
	assert_eq(rules.get_state(), TouchGestureRules.State.ONE_FINGER, "rules reusable after reset")
	assert_eq(rules.get_primary_index(), 3)
