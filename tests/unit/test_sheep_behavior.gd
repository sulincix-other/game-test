extends "res://tests/framework/test_case.gd"
## Unit tests for the pure deterministic SheepBehavior state machine.

const HOME: Vector3 = Vector3(2.0, 0.0, -1.0)


func _walkable(_x: float, _z: float) -> bool:
	return true


func _make(seed_value: int = 7, home: Vector3 = HOME, initial: bool = true) -> SheepBehavior:
	var behavior := SheepBehavior.new(seed_value)
	behavior.reset_home(home, initial)
	return behavior


func _step(
	behavior: SheepBehavior,
	state: Dictionary,
	dt: float,
	walkable: Callable = Callable(),
	ground: Callable = Callable()
) -> Dictionary:
	var pos: Vector3 = state["pos"] as Vector3
	var yaw: float = float(state["yaw"])
	var callable: Callable = walkable if walkable.is_valid() else Callable(self, "_walkable")
	var result: Dictionary = behavior.advance(dt, pos, yaw, callable, ground)
	state["pos"] = result["position"] as Vector3
	state["yaw"] = float(result["yaw"])
	return result


func _planar(pos: Vector3, center: Vector3) -> float:
	return Vector2(pos.x - center.x, pos.z - center.z).length()


func test_same_seed_is_deterministic_and_different_seed_varies() -> void:
	var a: SheepBehavior = _make(17)
	var b: SheepBehavior = _make(17)
	var c: SheepBehavior = _make(18)
	var sa: Dictionary = {"pos": HOME, "yaw": 0.0}
	var sb: Dictionary = {"pos": HOME, "yaw": 0.0}
	var sc: Dictionary = {"pos": HOME, "yaw": 0.0}
	var differs: bool = false
	for _i: int in range(600):
		var ra: Dictionary = _step(a, sa, 0.1)
		var rb: Dictionary = _step(b, sb, 0.1)
		var rc: Dictionary = _step(c, sc, 0.1)
		assert_eq(ra["position"], rb["position"], "same seed same position")
		assert_eq(ra["yaw"], rb["yaw"], "same seed same yaw")
		assert_eq(ra["mode"], rb["mode"], "same seed same mode")
		assert_eq(ra["mode"], a.get_mode())
		var ra_pos: Vector3 = ra["position"] as Vector3
		var rc_pos: Vector3 = rc["position"] as Vector3
		if rc["mode"] != ra["mode"] or rc_pos.distance_to(ra_pos) > 0.01:
			differs = true
	assert_true(differs, "different seed produces a different path")


func test_alternates_graze_rest_and_visible_walk_bouts() -> void:
	var behavior: SheepBehavior = _make(5)
	var state: Dictionary = {"pos": HOME, "yaw": 0.0}
	var dt: float = 0.1
	var walk_ticks: int = 0
	var graze_ticks: int = 0
	var walk_bouts: int = 0
	var graze_bouts: int = 0
	var total_walk_distance: float = 0.0
	var max_from_home: float = 0.0
	var max_step: float = 0.0
	var previous_mode: StringName = behavior.get_mode()
	var bout_ticks: int = 0
	var shortest_later_rest: float = INF
	for _i: int in range(800):
		var before: Vector3 = state["pos"] as Vector3
		var result: Dictionary = _step(behavior, state, dt)
		var after: Vector3 = state["pos"] as Vector3
		var mode: StringName = result["mode"] as StringName
		var step_distance: float = _planar(after, before)
		max_step = maxf(max_step, step_distance)
		max_from_home = maxf(max_from_home, _planar(after, HOME))
		var moved: bool = bool(result["moved"])
		var ratio: float = float(result["speed_ratio"])
		if mode == &"walk":
			walk_ticks += 1
			total_walk_distance += step_distance
			assert_true(ratio >= 0.0 and ratio <= 1.0, "walk ratio bounded (%.2f)" % ratio)
			if moved:
				assert_true(ratio >= 0.2, "moving walk tick reports speed ratio")
		elif mode == &"graze":
			graze_ticks += 1
			if moved:
				# Arrival tick: walked part of the tick, then reached the target.
				assert_true(ratio >= 0.2, "arrival tick keeps the walk speed ratio")
			else:
				assert_almost_eq(step_distance, 0.0, 0.0001, "resting graze holds position")
				assert_almost_eq(ratio, 0.0, 0.0001, "resting graze has zero speed ratio")
		if mode != previous_mode:
			if previous_mode == &"walk":
				walk_bouts += 1
			elif previous_mode == &"graze":
				graze_bouts += 1
				if graze_bouts > 1:
					shortest_later_rest = minf(shortest_later_rest, float(bout_ticks) * dt)
			bout_ticks = 0
		previous_mode = mode
		bout_ticks += 1
	assert_greater(float(walk_ticks), 100.0, "visible walking bouts (%d ticks)" % walk_ticks)
	assert_greater(float(graze_ticks), 250.0, "grazing rest dominates (%d ticks)" % graze_ticks)
	assert_greater(float(walk_bouts), 3.0, "multiple walk bouts (%d)" % walk_bouts)
	assert_greater(float(graze_bouts), 3.0, "multiple rest bouts (%d)" % graze_bouts)
	assert_greater(shortest_later_rest, SheepBehavior.GRAZE_REST_MIN - 0.15, "rest bouts last 4-8 s")
	assert_greater(total_walk_distance, 12.0, "sheep covers real distance over 80 s (%.1f m)" % total_walk_distance)
	assert_greater(max_from_home, 1.5, "wander visibly leaves home (%.2f m)" % max_from_home)
	assert_less_equal(max_from_home, SheepBehavior.WANDER_RADIUS + SheepBehavior.WALK_LEASH_MARGIN + 0.001, "stays on leash")
	assert_less_equal(max_step, SheepBehavior.WALK_SPEED * dt + 0.001, "no per-tick teleport")


func test_walk_turns_smoothly_and_moves_along_facing() -> void:
	var behavior: SheepBehavior = _make(9)
	var state: Dictionary = {"pos": HOME, "yaw": 2.5}
	var previous_yaw: float = 2.5
	var moved_walk_steps: int = 0
	var min_alignment: float = 1.0
	var max_yaw_step: float = 0.0
	var yaw_values: Dictionary = {}
	for _i: int in range(900):
		var before: Vector3 = state["pos"] as Vector3
		var result: Dictionary = _step(behavior, state, 0.05)
		var after: Vector3 = state["pos"] as Vector3
		var yaw: float = float(result["yaw"])
		max_yaw_step = maxf(max_yaw_step, absf(angle_difference(previous_yaw, yaw)))
		previous_yaw = yaw
		assert_true(yaw >= -PI - 0.0001 and yaw <= PI + 0.0001, "yaw wrapped inside [-PI, PI]")
		var mode: StringName = result["mode"] as StringName
		if mode == &"walk" and bool(result["moved"]):
			var travel := Vector2(after.x - before.x, after.z - before.z)
			if travel.length() > 0.005:
				var facing := Vector2(sin(yaw), cos(yaw))
				min_alignment = minf(min_alignment, travel.normalized().dot(facing))
				moved_walk_steps += 1
				yaw_values[snappedf(yaw, 0.01)] = true
	assert_greater(float(moved_walk_steps), 50.0, "walked for multiple seconds")
	assert_greater(min_alignment, 0.8, "never slides sideways/backwards (min alignment %.2f)" % min_alignment)
	assert_less_equal(max_yaw_step, SheepBehavior.TURN_RATE * 0.05 + 0.001, "yaw turns smoothly, no snap")
	assert_greater(float(yaw_values.size()), 3.0, "sheep faces multiple travel directions")


func test_large_invalid_and_trickled_deltas_never_teleport() -> void:
	var behavior: SheepBehavior = _make(11)
	var state: Dictionary = {"pos": HOME, "yaw": 0.0}
	for _i: int in range(100):
		_step(behavior, state, 0.05)
		if behavior.get_mode() == &"walk":
			break
	assert_eq(behavior.get_mode(), &"walk")
	var before_huge: Vector3 = state["pos"] as Vector3
	var huge: Dictionary = behavior.advance(1000.0, before_huge, float(state["yaw"]), Callable(self, "_walkable"))
	var after_huge: Vector3 = huge["position"] as Vector3
	var max_capped_step: float = (
		SheepBehavior.WALK_SPEED * SheepBehavior.MAX_SUBSTEP_SECONDS * float(SheepBehavior.MAX_SUBSTEPS)
	)
	assert_less_equal(_planar(after_huge, before_huge), max_capped_step + 0.001, "huge delta is capped to MAX_SUBSTEPS")
	assert_less_equal(
		_planar(after_huge, HOME), SheepBehavior.WANDER_RADIUS + SheepBehavior.WALK_LEASH_MARGIN + 0.001
	)
	state["pos"] = after_huge
	state["yaw"] = float(huge["yaw"])
	for invalid: float in [0.0, -1.0, NAN, INF]:
		var same: Dictionary = behavior.advance(invalid, state["pos"], state["yaw"], Callable(self, "_walkable"))
		assert_false(bool(same["moved"]))
		assert_eq(same["position"], state["pos"])
		assert_almost_eq(float(same["yaw"]), float(state["yaw"]), 0.0001)
	# Trickled tiny ticks still move smoothly and stay on the leash.
	var trickle: SheepBehavior = _make(11)
	var trickle_state: Dictionary = {"pos": HOME, "yaw": 0.0}
	var trickle_moved: float = 0.0
	for _i: int in range(5000):
		var before: Vector3 = trickle_state["pos"] as Vector3
		var res: Dictionary = _step(trickle, trickle_state, 0.001)
		trickle_moved += _planar(trickle_state["pos"] as Vector3, before)
		assert_less_equal(
			_planar(trickle_state["pos"] as Vector3, HOME),
			SheepBehavior.WANDER_RADIUS + SheepBehavior.WALK_LEASH_MARGIN + 0.001
		)
		if bool(res["moved"]):
			assert_eq(trickle.get_mode(), &"walk", "only walking moves the sheep")
		if trickle.get_mode() == &"graze":
			assert_false(bool(res["moved"]), "grazing never moves")
	assert_greater(trickle_moved, 0.5, "trickled ticks still move the sheep")


func test_startle_without_threat_alerts_then_calms_without_fleeing() -> void:
	var behavior: SheepBehavior = _make(21)
	var state: Dictionary = {"pos": HOME, "yaw": 0.0}
	behavior.startle()
	assert_eq(behavior.get_mode(), &"alert")
	assert_true(behavior.is_distressed())
	assert_false(behavior.has_threat())
	var elapsed: float = 0.0
	while elapsed < 0.5 - 0.000001:
		var res: Dictionary = _step(behavior, state, 0.05)
		assert_eq(res["mode"], &"alert", "stays alert before ALERT_SECONDS")
		assert_false(bool(res["moved"]))
		elapsed += 0.05
	assert_almost_eq(_planar(state["pos"] as Vector3, HOME), 0.0, 0.0001, "alert holds position")
	var calm_at: float = -1.0
	for _i: int in range(40):
		var res: Dictionary = _step(behavior, state, 0.05)
		elapsed += 0.05
		assert_false(res["mode"] == &"flee", "no threat means no panic")
		if res["mode"] == &"graze":
			calm_at = elapsed
			break
	assert_true(calm_at >= SheepBehavior.ALERT_SECONDS - 0.06 and calm_at <= SheepBehavior.ALERT_SECONDS + 0.11, "calms near ALERT_SECONDS (%.2f)" % calm_at)
	assert_false(behavior.is_distressed())
	assert_almost_eq(_planar(state["pos"] as Vector3, HOME), 0.0, 0.0001, "calm rest starts in place")
	# Repeated hits sustain the alert (slaughter strikes must not let it bolt).
	behavior.startle()
	for hit: int in range(5):
		for _i: int in range(10):
			_step(behavior, state, 0.05)
		assert_eq(behavior.get_mode(), &"alert", "hit %d refreshes alert" % hit)
		assert_almost_eq(_planar(state["pos"] as Vector3, HOME), 0.0, 0.0001)
		behavior.startle()
	for _i: int in range(25):
		_step(behavior, state, 0.05)
	assert_eq(behavior.get_mode(), &"graze", "sustained hits finally calm once they stop")


func test_startle_with_threat_flees_away_then_calms() -> void:
	var behavior: SheepBehavior = _make(23)
	var state: Dictionary = {"pos": HOME, "yaw": 0.0}
	behavior.set_threat(HOME + Vector3(1.0, 0.0, 0.0))
	behavior.startle()
	for _i: int in range(10):
		var alert_res: Dictionary = _step(behavior, state, 0.05)
		assert_eq(alert_res["mode"], &"alert")
		assert_false(bool(alert_res["moved"]))
	var flee_start: Vector3 = state["pos"] as Vector3
	var saw_flee: bool = false
	var saw_graze_after: bool = false
	var max_flee_ratio: float = 0.0
	var max_from_home: float = 0.0
	var flee_ticks: int = 0
	var startle_during_panic_ok: bool = false
	for _i: int in range(120):
		var res: Dictionary = _step(behavior, state, 0.05)
		var pos: Vector3 = state["pos"] as Vector3
		max_from_home = maxf(max_from_home, _planar(pos, HOME))
		if res["mode"] == &"flee":
			saw_flee = true
			flee_ticks += 1
			max_flee_ratio = maxf(max_flee_ratio, float(res["speed_ratio"]))
			if flee_ticks == 3:
				behavior.startle()
				startle_during_panic_ok = behavior.get_mode() == &"flee"
		elif saw_flee and res["mode"] == &"graze":
			saw_graze_after = true
			break
	assert_true(saw_flee, "panics after alert when a threat is known")
	assert_true(startle_during_panic_ok, "a hit during panic does not interrupt the bolt")
	assert_true(saw_graze_after, "settles back to grazing after the bolt")
	assert_false(behavior.is_distressed())
	assert_almost_eq(max_flee_ratio, 1.5, 0.0001, "panic speed ratio reflects fleeing speed")
	assert_less_equal(max_from_home, SheepBehavior.PANIC_RADIUS + 0.001, "flee respects PANIC_RADIUS")
	var flee_end: Vector3 = state["pos"] as Vector3
	assert_greater(flee_start.x - flee_end.x, 1.0, "fled west, away from the eastern threat")
	assert_greater(SheepBehavior.PANIC_RADIUS, _planar(flee_end, HOME))
	var calm_pos: Vector3 = flee_end
	for _i: int in range(8):
		_step(behavior, state, 0.05)
	assert_almost_eq(_planar(state["pos"] as Vector3, calm_pos), 0.0, 0.0001, "calm rest holds still")


func test_walkability_predicate_blocks_invalid_targets_and_movement() -> void:
	var blocked: SheepBehavior = _make(3)
	var blocked_state: Dictionary = {"pos": HOME, "yaw": 0.0}
	var none := func(_x: float, _z: float) -> bool: return false
	for _i: int in range(300):
		var res: Dictionary = _step(blocked, blocked_state, 0.1, none)
		assert_eq(res["mode"], &"graze")
		assert_false(bool(res["moved"]))
	assert_eq(blocked_state["pos"], HOME, "blocked sheep never moves")
	var limit_x: float = HOME.x - 1.5
	var west_blocked := func(x: float, _z: float) -> bool: return x >= limit_x
	var behavior: SheepBehavior = _make(4)
	var state: Dictionary = {"pos": HOME, "yaw": 0.0}
	var moved_total: float = 0.0
	var min_x: float = HOME.x
	for _i: int in range(600):
		var before: Vector3 = state["pos"] as Vector3
		_step(behavior, state, 0.1, west_blocked)
		var after: Vector3 = state["pos"] as Vector3
		min_x = minf(min_x, after.x)
		moved_total += _planar(after, before)
	assert_greater(moved_total, 2.0, "sheep still wanders in the allowed area")
	assert_true(min_x >= limit_x - 0.001, "never enters blocked terrain (min x %.2f)" % min_x)
	# Terrain closes mid-walk: sheep stops and backs off into a rest bout.
	var gate: Dictionary = {"open": true}
	var gated := func(_x: float, _z: float) -> bool: return bool(gate["open"])
	var walker: SheepBehavior = _make(6)
	var wstate: Dictionary = {"pos": HOME, "yaw": 0.0}
	for _i: int in range(400):
		_step(walker, wstate, 0.05, gated)
		if walker.get_mode() == &"walk" and _planar(wstate["pos"] as Vector3, HOME) > 0.2:
			break
	assert_eq(walker.get_mode(), &"walk")
	gate["open"] = false
	var frozen_at: Vector3 = wstate["pos"] as Vector3
	var rested: bool = false
	for _i: int in range(40):
		_step(walker, wstate, 0.05, gated)
		if walker.get_mode() == &"graze":
			rested = true
			break
	assert_true(rested, "blocked walk ends in a rest bout")
	assert_almost_eq(_planar(wstate["pos"] as Vector3, frozen_at), 0.0, 0.0001, "blocked sheep does not clip through")


func test_ground_height_sampler_snaps_y_on_walk() -> void:
	var behavior: SheepBehavior = _make(12)
	var state: Dictionary = {"pos": HOME, "yaw": 0.0}
	var flat := func(_x: float, _z: float) -> float: return 2.5
	var moved: bool = false
	for _i: int in range(300):
		var res: Dictionary = _step(behavior, state, 0.05, Callable(), flat)
		if bool(res["moved"]):
			moved = true
			break
	assert_true(moved, "sheep moved onto sampled ground")
	assert_almost_eq((state["pos"] as Vector3).y, 2.5, 0.0001, "y follows ground_height sampler")
	var bad_nan := func(_x: float, _z: float) -> float: return NAN
	var res2: Dictionary = _step(behavior, state, 0.5, Callable(), bad_nan)
	assert_almost_eq((res2["position"] as Vector3).y, 2.5, 0.0001, "non-finite height keeps last y")


func test_sheep_outside_leash_walks_back_toward_home() -> void:
	var home := Vector3.ZERO
	var behavior: SheepBehavior = _make(14, home, true)
	var start := Vector3(10.0, 0.0, 0.0)
	var state: Dictionary = {"pos": start, "yaw": 0.0}
	var initial_distance: float = _planar(start, home)
	for _i: int in range(900):
		_step(behavior, state, 0.1)
		var distance: float = _planar(state["pos"] as Vector3, home)
		assert_less_equal(distance, initial_distance + 0.001, "never strays further while outside the leash")
	var final_distance: float = _planar(state["pos"] as Vector3, home)
	assert_less_equal(
		final_distance, SheepBehavior.WANDER_RADIUS + SheepBehavior.WALK_LEASH_MARGIN + 0.01,
		"returns inside the wander leash (%.2f m)" % final_distance
	)


func test_cancel_walk_and_stop_freeze() -> void:
	var behavior: SheepBehavior = _make(15)
	var state: Dictionary = {"pos": HOME, "yaw": 0.0}
	for _i: int in range(200):
		_step(behavior, state, 0.05)
		if behavior.get_mode() == &"walk" and _planar(state["pos"] as Vector3, HOME) > 0.1:
			break
	assert_eq(behavior.get_mode(), &"walk")
	var mid: Vector3 = state["pos"] as Vector3
	behavior.cancel_walk()
	assert_eq(behavior.get_mode(), &"graze")
	assert_false(behavior.is_distressed())
	var res: Dictionary = _step(behavior, state, 0.1)
	assert_eq(res["mode"], &"graze")
	assert_false(bool(res["moved"]))
	assert_almost_eq(_planar(state["pos"] as Vector3, mid), 0.0, 0.0001)
	behavior.startle()
	assert_eq(behavior.get_mode(), &"alert")
	behavior.stop()
	assert_eq(behavior.get_mode(), &"graze")
	for _i: int in range(400):
		var stopped: Dictionary = _step(behavior, state, 0.1)
		assert_eq(stopped["mode"], &"graze")
		assert_false(bool(stopped["moved"]))
	assert_almost_eq(_planar(state["pos"] as Vector3, mid), 0.0, 0.0001, "stopped behavior never resumes")
	behavior.startle()
	assert_eq(behavior.get_mode(), &"graze", "stopped sheep cannot be startled")
	behavior.reset_home(HOME, true)
	assert_eq(behavior.get_mode(), &"graze")
	var resumed: bool = false
	for _i: int in range(300):
		var r2: Dictionary = _step(behavior, state, 0.05)
		if r2["mode"] == &"walk":
			resumed = true
			break
	assert_true(resumed, "reset_home revives the behavior after stop")
