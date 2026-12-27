extends "res://tests/framework/test_case.gd"
## Unit tests for the deterministic procedural WildAnimalAnimator driving the
## pivoted deer and boar frontier resource models (pure presentation).

const DEER_KEY: StringName = &"resource.deer"
const BOAR_KEY: StringName = &"resource.boar"
const PIVOT_NAMES: Array[String] = ["body", "head", "tail", "leg_fl", "leg_fr", "leg_rl", "leg_rr"]


func _build(key: StringName) -> Node3D:
	var model: Node3D = PlaceholderModelFactory.build_model(key)
	add_root_node(model)
	# Root siblings with the same model name are auto-renamed by add_child, so
	# restore a unique name that still contains "deer"/"boar" for kind inference.
	model.name = ("DeerResourceModel_%d" % model.get_instance_id()) if key == DEER_KEY else ("BoarResourceModel_%d" % model.get_instance_id())
	return model


func _bound(key: StringName, seed_value: int = 11) -> Array:
	var model: Node3D = _build(key)
	var animator: WildAnimalAnimator = WildAnimalAnimator.new()
	var ok: bool = animator.bind(model, seed_value)
	return [model, animator, ok]


func _pivot(model: Node3D, pivot_name: String) -> Node3D:
	return model.find_child(pivot_name, true, false) as Node3D


func _transforms(model: Node3D) -> Dictionary:
	var out: Dictionary = {}
	for pivot_name: String in PIVOT_NAMES:
		var pivot: Node3D = _pivot(model, pivot_name)
		if pivot != null:
			out[pivot_name] = [pivot.position, pivot.rotation]
	return out


func _rest_matches(model: Node3D, rest: Dictionary) -> bool:
	for pivot_name: String in rest.keys():
		var pivot: Node3D = _pivot(model, pivot_name)
		if pivot == null:
			return false
		var stored: Array = rest[pivot_name] as Array
		if not pivot.position.is_equal_approx(stored[0] as Vector3):
			return false
		if not pivot.rotation.is_equal_approx(stored[1] as Vector3):
			return false
	return true


func _advance_for(
	animator: WildAnimalAnimator,
	seconds: float,
	mode: StringName,
	step: float = 0.02,
	moving: bool = false,
	ratio: float = 0.0,
	yaw_delta: float = 0.0
) -> void:
	var elapsed: float = 0.0
	while elapsed < seconds - 0.000001:
		var slice: float = minf(step, seconds - elapsed)
		animator.advance(slice, mode, moving, ratio, yaw_delta)
		elapsed += slice


func _settled(
	key: StringName, mode: StringName, moving: bool = false, ratio: float = 0.0, seconds: float = 1.4
) -> Dictionary:
	var bundle: Array = _bound(key)
	var animator: WildAnimalAnimator = bundle[1] as WildAnimalAnimator
	_advance_for(animator, seconds, mode, 0.02, moving, ratio)
	return animator.get_pivot_snapshot()


func _all_finite(snapshot: Dictionary) -> bool:
	for key: String in snapshot.keys():
		var value: Variant = snapshot[key]
		if value is float and not is_finite(float(value)):
			return false
	return true


func _pose_diff(a: Dictionary, b: Dictionary) -> float:
	var largest: float = 0.0
	for key: String in ["head_pitch", "head_y", "body_pitch", "body_roll", "body_y", "body_z", "leg_fl", "leg_fr", "leg_rl", "leg_rr", "tail_x"]:
		largest = maxf(largest, absf(float(a.get(key, 0.0)) - float(b.get(key, 0.0))))
	return largest


func _model_bounds(root: Node3D) -> AABB:
	var result: AABB = AABB()
	var first: bool = true
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var mi: MeshInstance3D = node as MeshInstance3D
			var relative: Transform3D = Transform3D.IDENTITY
			var cursor: Node = mi
			while cursor != null and cursor != root:
				if cursor is Node3D:
					relative = (cursor as Node3D).transform * relative
				cursor = cursor.get_parent()
			var box: AABB = relative * mi.mesh.get_aabb()
			if first:
				result = box
				first = false
			else:
				result = result.merge(box)
		for child: Node in node.get_children():
			stack.append(child)
	return result


func test_models_bind_with_expected_pivots_and_preserve_rest_pose() -> void:
	var expected: Dictionary = {
		DEER_KEY: {"meshes": 46, "kind": &"deer", "height": 1.79, "max_z": 1.025},
		BOAR_KEY: {"meshes": 41, "kind": &"boar", "height": 1.11, "max_z": 1.138},
	}
	for key: StringName in [DEER_KEY, BOAR_KEY]:
		var model: Node3D = _build(key)
		var rest: Dictionary = _transforms(model)
		for pivot_name: String in PIVOT_NAMES:
			assert_not_null(_pivot(model, pivot_name), "%s has pivot %s" % [key, pivot_name])
		var animator: WildAnimalAnimator = WildAnimalAnimator.new()
		assert_true(animator.bind(model, 5), "%s binds" % key)
		assert_true(animator.is_bound(), "%s bound" % key)
		var spec: Dictionary = expected[key] as Dictionary
		assert_eq(animator.get_kind(), spec["kind"], "%s kind inferred from model name" % key)
		assert_eq(animator.get_mode(), &"graze", "fresh bind starts grazing")
		assert_true(_rest_matches(model, rest), "%s bind leaves rest pose untouched" % key)
		assert_eq(PlaceholderModelFactory.count_meshes(model), int(spec["meshes"]), "%s mesh count unchanged" % key)
		var bounds: AABB = _model_bounds(model)
		assert_almost_eq(bounds.size.y, float(spec["height"]), 0.03, "%s height preserved" % key)
		assert_almost_eq(bounds.end.z, float(spec["max_z"]), 0.03, "%s faces +Z" % key)
		assert_true(bounds.position.y > -0.06 and bounds.position.y < 0.05, "%s grounded" % key)
		_advance_for(animator, 0.8, &"flee", 0.02, true, 1.5)
		assert_false(_rest_matches(model, rest), "%s poses move pivots" % key)
		animator.reset_pose()
		assert_true(_rest_matches(model, rest), "%s reset_pose restores authored transforms" % key)
		animator.unbind()
		assert_false(animator.is_bound(), "%s unbound" % key)
		animator.advance(0.1, &"flee", true, 1.5)
		assert_true(_rest_matches(model, rest), "%s unbound advance is a no-op" % key)
	# Invalid roots and non-wild models are rejected.
	var animator_invalid: WildAnimalAnimator = WildAnimalAnimator.new()
	assert_false(animator_invalid.bind(null, 1), "null root rejected")
	var sheep: Node3D = SheepModelBuilder.build_sheep()
	add_root_node(sheep)
	assert_false(animator_invalid.bind(sheep, 1), "sheep model rejected by wild animator")
	var explicit_deer: Array = _bound(DEER_KEY)
	var explicit_animator: WildAnimalAnimator = explicit_deer[1] as WildAnimalAnimator
	explicit_animator.unbind()
	assert_true(explicit_animator.bind(explicit_deer[0] as Node3D, 3, &"deer"), "explicit kind binds")


func test_seed_offsets_and_zero_or_invalid_delta_are_safe() -> void:
	var first: Array = _bound(DEER_KEY, 11)
	var second: Array = _bound(DEER_KEY, 12)
	var a1: WildAnimalAnimator = first[1] as WildAnimalAnimator
	var a2: WildAnimalAnimator = second[1] as WildAnimalAnimator
	var p1: float = float(a1.get_pivot_snapshot()["stride_phase_offset"])
	var p2: float = float(a2.get_pivot_snapshot()["stride_phase_offset"])
	assert_true(absf(p1 - p2) > 0.01, "seeds offset stride phase")
	var before: Dictionary = a1.get_pivot_snapshot()
	a1.advance(0.0, &"walk", true, 1.0)
	a1.advance(-0.5, &"walk", true, 1.0)
	a1.advance(NAN, &"walk", true, 1.0)
	assert_almost_eq(float(a1.get_pivot_snapshot()["stride_phase"]), float(before["stride_phase"]), 0.00001, "zero/negative/NaN delta does not advance")
	# Same seed + same call sequence -> identical snapshot on another model.
	var third: Array = _bound(DEER_KEY, 11)
	var a3: WildAnimalAnimator = third[1] as WildAnimalAnimator
	for animator: WildAnimalAnimator in [a1, a3]:
		_advance_for(animator, 0.6, &"walk", 0.03, true, 0.9)
		_advance_for(animator, 0.4, &"alert", 0.03, false, 0.0)
		_advance_for(animator, 0.5, &"flee", 0.03, true, 1.4)
	var s1: Dictionary = a1.get_pivot_snapshot()
	var s3: Dictionary = a3.get_pivot_snapshot()
	for key: String in ["stride_phase", "body_pitch", "head_pitch", "leg_fl", "leg_fr", "leg_rl", "leg_rr", "tail_x"]:
		assert_almost_eq(float(s1[key]), float(s3[key]), 0.000001, "deterministic %s for equal seed+sequence" % key)
	# Different seed still yields different gait timing after the same calls.
	_advance_for(a2, 0.6, &"walk", 0.03, true, 0.9)
	assert_false(is_equal_approx(float(a2.get_pivot_snapshot()["stride_phase"]), float(s1["stride_phase"])), "different seed desyncs stride")


func test_diagonal_gait_pairs_and_zero_movement_stops_stride() -> void:
	for key: StringName in [DEER_KEY, BOAR_KEY]:
		var bundle: Array = _bound(key, 4)
		var animator: WildAnimalAnimator = bundle[1] as WildAnimalAnimator
		# Walk with zero ratio / not moving never creates a gait.
		_advance_for(animator, 0.5, &"walk", 0.02, true, 0.0)
		var still: Dictionary = animator.get_pivot_snapshot()
		assert_almost_eq(float(still["leg_fl"]), 0.0, 0.0001, "%s walk ratio 0 has no leg swing" % key)
		assert_almost_eq(float(still["body_y"]), 0.0, 0.001, "%s walk ratio 0 keeps body at rest height" % key)
		var phase_still: float = float(still["stride_phase"])
		_advance_for(animator, 0.5, &"walk", 0.02, false, 1.0)
		assert_almost_eq(float(animator.get_pivot_snapshot()["stride_phase"]), phase_still, 0.00001, "%s not moving keeps phase frozen" % key)
		# Moving advances phase and swings diagonal pairs in exact opposition.
		# Sample the peak swing: smoothed channels lag a moving sine wave and can
		# cross zero at any single instant.
		var peak_leg: float = 0.0
		var min_body_y: float = 99.0
		var max_body_y: float = -99.0
		var walk: Dictionary = animator.get_pivot_snapshot()
		for _step_index: int in range(40):
			animator.advance(0.02, &"walk", true, 1.0)
			var snap: Dictionary = animator.get_pivot_snapshot()
			min_body_y = minf(min_body_y, float(snap["body_y"]))
			max_body_y = maxf(max_body_y, float(snap["body_y"]))
			if absf(float(snap["leg_fl"])) > peak_leg:
				peak_leg = absf(float(snap["leg_fl"]))
				walk = snap
		assert_true(absf(float(walk["stride_phase"]) - phase_still) > 0.5, "%s walk phase advances" % key)
		assert_true(peak_leg > 0.08, "%s walk legs swing (peak %.2f)" % [key, peak_leg])
		assert_almost_eq(float(walk["leg_fl"]), float(walk["leg_rr"]), 0.0001, "%s FL/RR diagonal pair in sync" % key)
		assert_almost_eq(float(walk["leg_fr"]), float(walk["leg_rl"]), 0.0001, "%s FR/RL diagonal pair in sync" % key)
		assert_almost_eq(float(walk["leg_fl"]), -float(walk["leg_fr"]), 0.0001, "%s diagonal pairs opposite phase" % key)
		assert_true(max_body_y - min_body_y > 0.015, "%s walk body bobs with the stride (range %.3f)" % [key, max_body_y - min_body_y])
		# Stopping settles the legs back to neutral with the phase frozen.
		var phase_walk: float = float(animator.get_pivot_snapshot()["stride_phase"])
		_advance_for(animator, 1.2, &"walk", 0.02, false, 1.0)
		var stopped: Dictionary = animator.get_pivot_snapshot()
		assert_almost_eq(float(stopped["stride_phase"]), phase_walk, 0.00001, "%s gait phase stops with movement" % key)
		for leg_key: String in ["leg_fl", "leg_fr", "leg_rl", "leg_rr"]:
			assert_almost_eq(float(stopped[leg_key]), 0.0, 0.001, "%s %s returns to rest" % [key, leg_key])


func test_fast_modes_and_speed_ratio_scale_cadence() -> void:
	var deer_bundle: Array = _bound(DEER_KEY, 9)
	var deer: WildAnimalAnimator = deer_bundle[1] as WildAnimalAnimator
	var walk_total: float = _phase_progress(deer, 1.0, &"walk", 1.0, 0.02)
	deer.reset_pose()
	var slow_total: float = _phase_progress(deer, 1.0, &"walk", 0.5, 0.02)
	deer.reset_pose()
	var flee_total: float = _phase_progress(deer, 1.0, &"flee", 1.0, 0.02)
	assert_true(slow_total < walk_total * 0.75, "deer slower ratio lowers stride cadence (%.2f vs %.2f)" % [slow_total, walk_total])
	assert_true(flee_total > walk_total * 1.15, "deer flee cadence outpaces walk (%.2f vs %.2f)" % [flee_total, walk_total])
	var boar_bundle: Array = _bound(BOAR_KEY, 9)
	var boar: WildAnimalAnimator = boar_bundle[1] as WildAnimalAnimator
	var b_walk: float = _phase_progress(boar, 1.0, &"walk", 1.0, 0.02)
	boar.reset_pose()
	var b_charge: float = _phase_progress(boar, 1.0, &"charge", 1.0, 0.02)
	boar.reset_pose()
	var b_slow: float = _phase_progress(boar, 1.0, &"charge", 0.4, 0.02)
	assert_true(b_charge > b_walk * 1.15, "boar charge cadence outpaces walk (%.2f vs %.2f)" % [b_charge, b_walk])
	assert_true(b_slow < b_charge * 0.75, "boar charge cadence scales with speed ratio (%.2f vs %.2f)" % [b_slow, b_charge])
	# Flee/charge swing amplitudes exceed walk swings.
	var deer_walk: Dictionary = _settled_peak(DEER_KEY, &"walk", 1.0, 1.4)
	var deer_flee: Dictionary = _settled_peak(DEER_KEY, &"flee", 1.6, 1.4)
	assert_true(float(deer_flee["leg_peak"]) > float(deer_walk["leg_peak"]) * 1.4, "deer flee leg swing larger than walk")
	assert_true(float(deer_flee["body_pitch"]) > float(deer_walk["body_pitch"]) * 1.8, "deer flee leans forward more")
	var boar_walk: Dictionary = _settled_peak(BOAR_KEY, &"walk", 1.0, 1.4)
	var boar_charge: Dictionary = _settled_peak(BOAR_KEY, &"charge", 1.6, 1.4)
	assert_true(float(boar_charge["leg_peak"]) > float(boar_walk["leg_peak"]) * 1.3, "boar charge leg swing larger than walk")
	assert_true(float(boar_charge["body_pitch"]) > float(boar_walk["body_pitch"]) * 2.0, "boar charge leans forward hard")


func _phase_progress(animator: WildAnimalAnimator, seconds: float, mode: StringName, ratio: float, step: float) -> float:
	var total: float = 0.0
	var elapsed: float = 0.0
	var last: float = float(animator.get_pivot_snapshot()["stride_phase"])
	while elapsed < seconds - 0.000001:
		animator.advance(minf(step, seconds - elapsed), mode, true, ratio)
		elapsed += step
		var now: float = float(animator.get_pivot_snapshot()["stride_phase"])
		total += fposmod(now - last + 0.00001, TAU)
		last = now
	return total


func _settled_peak(key: StringName, mode: StringName, ratio: float, seconds: float) -> Dictionary:
	var bundle: Array = _bound(key, 6)
	var animator: WildAnimalAnimator = bundle[1] as WildAnimalAnimator
	var leg_peak: float = 0.0
	var pitch_max: float = -999.0
	var elapsed: float = 0.0
	while elapsed < seconds:
		animator.advance(0.02, mode, true, ratio)
		elapsed += 0.02
		var snap: Dictionary = animator.get_pivot_snapshot()
		leg_peak = maxf(leg_peak, absf(float(snap["leg_fl"])))
		pitch_max = maxf(pitch_max, float(snap["body_pitch"]))
	return {"leg_peak": leg_peak, "body_pitch": pitch_max}


func test_deer_poses_differ_across_graze_walk_alert_and_flee() -> void:
	var graze: Dictionary = _settled(DEER_KEY, &"graze", false, 0.0, 0.9)
	var walk: Dictionary = _settled(DEER_KEY, &"walk", true, 0.9, 1.2)
	var alert: Dictionary = _settled(DEER_KEY, &"alert", false, 0.0, 0.8)
	var flee: Dictionary = _settled(DEER_KEY, &"flee", true, 1.6, 1.0)
	var retreat: Dictionary = _settled(DEER_KEY, &"return", true, 0.7, 1.0)
	# Graze lowers the head to root/peck with a lowered body and tail sway.
	assert_true(float(graze["head_pitch"]) > 0.45, "deer graze lowers head (%.2f)" % float(graze["head_pitch"]))
	assert_true(float(graze["head_y"]) < -0.05, "deer graze head drops toward ground")
	# Alert raises the head high, leans back tense and holds still.
	assert_true(float(alert["head_pitch"]) < 0.0, "deer alert raises head (%.2f)" % float(alert["head_pitch"]))
	assert_true(float(alert["head_y"]) > 0.02, "deer alert lifts head up")
	assert_true(float(alert["body_pitch"]) < -0.03, "deer alert leans back tense")
	assert_true(float(alert["leg_fl"]) < 0.0 and float(alert["leg_rl"]) > 0.0, "deer alert braces legs without gait")
	# Walk holds head level with a moderate gait; flee drops forward and bounds.
	assert_true(float(walk["head_pitch"]) > -0.05 and float(walk["head_pitch"]) < 0.15, "deer walk head level")
	assert_true(float(flee["head_pitch"]) > float(walk["head_pitch"]) + 0.05, "deer flee stretches head forward")
	assert_true(float(flee["body_pitch"]) > float(walk["body_pitch"]) + 0.08, "deer flee pitches body forward")
	assert_true(float(retreat["body_pitch"]) < float(flee["body_pitch"]), "deer return calmer than flee")
	for pair: Array in [["graze", graze, "walk", walk], ["walk", walk, "alert", alert], ["alert", alert, "flee", flee], ["flee", flee, "return", retreat], ["graze", graze, "alert", alert]]:
		var diff: float = _pose_diff(pair[1] as Dictionary, pair[3] as Dictionary)
		assert_true(diff > 0.05, "deer %s vs %s poses differ (%.2f)" % [pair[0], pair[2], diff])
	# Graze is alive: nibble, look-around and tail flick vary over its cycle.
	var bundle: Array = _bound(DEER_KEY, 21)
	var animator: WildAnimalAnimator = bundle[1] as WildAnimalAnimator
	var min_head_yaw: float = 99.0
	var max_head_yaw: float = -99.0
	var min_tail_y: float = 99.0
	var max_tail_y: float = -99.0
	var min_head_pitch: float = 99.0
	var max_head_pitch: float = -99.0
	var elapsed: float = 0.0
	while elapsed < 6.0:
		animator.advance(0.04, &"graze")
		elapsed += 0.04
		var snap: Dictionary = animator.get_pivot_snapshot()
		min_head_yaw = minf(min_head_yaw, float(snap["head_yaw"]))
		max_head_yaw = maxf(max_head_yaw, float(snap["head_yaw"]))
		min_tail_y = minf(min_tail_y, float(snap["tail_y"]))
		max_tail_y = maxf(max_tail_y, float(snap["tail_y"]))
		min_head_pitch = minf(min_head_pitch, float(snap["head_pitch"]))
		max_head_pitch = maxf(max_head_pitch, float(snap["head_pitch"]))
	assert_true(max_head_yaw - min_head_yaw > 0.15, "deer graze looks around (yaw range %.2f)" % (max_head_yaw - min_head_yaw))
	assert_true(max_tail_y - min_tail_y > 0.1, "deer graze flicks tail (range %.2f)" % (max_tail_y - min_tail_y))
	assert_true(max_head_pitch - min_head_pitch > 0.05, "deer graze head pecks while lowered")


func test_boar_poses_differ_across_idle_alert_charge_attack_and_return() -> void:
	var idle: Dictionary = _settled(BOAR_KEY, &"graze", false, 0.0, 2.0)
	var alert: Dictionary = _settled(BOAR_KEY, &"alert", false, 0.0, 0.8)
	var walk: Dictionary = _settled(BOAR_KEY, &"walk", true, 0.8, 1.0)
	var charge: Dictionary = _settled(BOAR_KEY, &"charge", true, 1.6, 1.0)
	var retreat: Dictionary = _settled(BOAR_KEY, &"return", true, 0.7, 1.0)
	# Idle/snuffle roots with the head low and body slightly swaying.
	assert_true(float(idle["head_pitch"]) > 0.2, "boar idle lowers head to root (%.2f)" % float(idle["head_pitch"]))
	assert_true(float(idle["body_pitch"]) > 0.0, "boar idle leans into rooting")
	# Alert raises the snout/tusks, shakes and paws with the front leg.
	assert_true(float(alert["body_pitch"]) > float(idle["body_pitch"]) + 0.02, "boar alert tenses forward stance")
	assert_true(float(alert["leg_fr"]) > 0.03, "boar alert paws with front right leg")
	# Charge drops the head even lower, leans forward hard and gallops.
	assert_true(float(charge["head_pitch"]) > float(walk["head_pitch"]) + 0.15, "boar charge drops head and leads tusks")
	assert_true(float(charge["body_pitch"]) > float(walk["body_pitch"]) + 0.1, "boar charge leans forward")
	assert_true(absf(float(charge["leg_fl"])) > 0.03 or absf(float(charge["leg_fr"])) > 0.03, "boar charge runs with a heavy gait")
	assert_true(float(charge["body_y"]) > -0.05, "boar charge bounces without sinking")
	# Return calms the posture back down versus charge/alert.
	assert_true(float(retreat["head_pitch"]) < float(charge["head_pitch"]) - 0.15, "boar return lifts head calmer")
	assert_true(float(retreat["body_pitch"]) < float(charge["body_pitch"]) - 0.08, "boar return relaxes lean")
	for pair: Array in [["idle", idle, "alert", alert], ["alert", alert, "charge", charge], ["charge", charge, "return", retreat], ["idle", idle, "charge", charge], ["walk", walk, "charge", charge]]:
		var diff: float = _pose_diff(pair[1] as Dictionary, pair[3] as Dictionary)
		assert_true(diff > 0.04, "boar %s vs %s poses differ (%.2f)" % [pair[0], pair[2], diff])
	# Charge body shake is alive (high-frequency roll/yaw oscillation).
	var bundle: Array = _bound(BOAR_KEY, 15)
	var animator: WildAnimalAnimator = bundle[1] as WildAnimalAnimator
	var min_roll: float = 99.0
	var max_roll: float = -99.0
	var min_head_yaw: float = 99.0
	var max_head_yaw: float = -99.0
	var elapsed: float = 0.0
	while elapsed < 1.6:
		animator.advance(0.01, &"charge", true, 1.6)
		elapsed += 0.01
		var snap: Dictionary = animator.get_pivot_snapshot()
		min_roll = minf(min_roll, float(snap["body_roll"]))
		max_roll = maxf(max_roll, float(snap["body_roll"]))
		min_head_yaw = minf(min_head_yaw, float(snap["head_yaw"]))
		max_head_yaw = maxf(max_head_yaw, float(snap["head_yaw"]))
	assert_true(max_roll - min_roll > 0.06, "boar charge body shakes (roll range %.2f)" % (max_roll - min_roll))
	assert_true(absf(max_head_yaw - min_head_yaw) < 0.001, "boar gait keeps head locked forward")


func test_attack_and_hit_pulses_are_short_and_cycle_in_attack_mode() -> void:
	for key: StringName in [DEER_KEY, BOAR_KEY]:
		var bundle: Array = _bound(key, 8)
		var animator: WildAnimalAnimator = bundle[1] as WildAnimalAnimator
		_advance_for(animator, 0.3, &"graze", 0.02)
		var calm: Dictionary = animator.get_pivot_snapshot()
		animator.trigger_attack()
		_advance_for(animator, 0.12, &"attack", 0.02)
		var lunge: Dictionary = animator.get_pivot_snapshot()
		assert_true(float(lunge["attack"]) > 0.4, "%s attack pulse active (%.2f)" % [key, float(lunge["attack"])])
		assert_true(float(lunge["body_z"]) > 0.01, "%s attack lunges forward" % key)
		if key == BOAR_KEY:
			assert_true(float(lunge["head_pitch"]) > float(calm["head_pitch"]), "boar tusk swing raises attack head")
		_advance_for(animator, 0.6, &"graze", 0.02)
		var recovered: Dictionary = animator.get_pivot_snapshot()
		assert_almost_eq(float(recovered["attack"]), 0.0, 0.001, "%s attack pulse decays" % key)
		assert_almost_eq(float(recovered["body_z"]), 0.0, 0.01, "%s lunge pulls back" % key)
		# Hit flinch is a brief pulse that decays back into the mode pose.
		animator.trigger_hit()
		_advance_for(animator, 0.08, &"graze", 0.02)
		var hit: Dictionary = animator.get_pivot_snapshot()
		assert_true(float(hit["hit"]) > 0.4, "%s hit reaction active (%.2f)" % [key, float(hit["hit"])])
		_advance_for(animator, 0.5, &"graze", 0.02)
		assert_almost_eq(float(animator.get_pivot_snapshot()["hit"]), 0.0, 0.001, "%s hit reaction decays" % key)
	# Attack mode auto-cycles a lunge every ATTACK_CYCLE without an external counter.
	var boar_bundle: Array = _bound(BOAR_KEY, 2)
	var boar: WildAnimalAnimator = boar_bundle[1] as WildAnimalAnimator
	var peaks: int = 0
	var was_active: bool = false
	var elapsed: float = 0.0
	while elapsed < WildAnimalAnimator.ATTACK_CYCLE * 1.45:
		boar.advance(0.02, &"attack")
		elapsed += 0.02
		var active: bool = float(boar.get_pivot_snapshot()["attack"]) > 0.05
		if active and not was_active:
			peaks += 1
		was_active = active
	assert_true(peaks >= 2, "attack mode repeats tusk pulses (%d peaks in %.2fs)" % [peaks, elapsed])
	# Explicit trigger_attack restarts the pulse during attack mode.
	boar.trigger_attack()
	var before: float = float(boar.get_pivot_snapshot()["attack"])
	boar.advance(0.02, &"attack")
	assert_true(float(boar.get_pivot_snapshot()["attack"]) > before, "trigger_attack extends the envelope")


func test_carcass_carried_and_unknown_modes_rest_static() -> void:
	for key: StringName in [DEER_KEY, BOAR_KEY]:
		var bundle: Array = _bound(key, 13)
		var model: Node3D = bundle[0] as Node3D
		var animator: WildAnimalAnimator = bundle[1] as WildAnimalAnimator
		var rest: Dictionary = _transforms(model)
		_advance_for(animator, 0.6, &"flee", 0.02, true, 1.6)
		assert_false(_rest_matches(model, rest), "%s alive pose moved off rest" % key)
		for mode: StringName in [&"carcass", &"carried", &"dead", &"unexpected_mode"]:
			_advance_for(animator, 1.0, mode, 0.02, true, 1.6)
			var snap: Dictionary = animator.get_pivot_snapshot()
			for channel: String in ["body_y", "body_z", "body_pitch", "body_roll", "head_pitch", "head_yaw", "leg_fl", "leg_fr", "leg_rl", "leg_rr", "tail_x"]:
				assert_almost_eq(float(snap[channel]), 0.0, 0.002, "%s %s rests %s" % [key, mode, channel])
			assert_true(_rest_matches(model, rest), "%s %s returns pivots to rest" % [key, mode])
			var phase_before: float = float(snap["stride_phase"])
			animator.advance(0.1, mode, true, 1.6)
			assert_almost_eq(float(animator.get_pivot_snapshot()["stride_phase"]), phase_before, 0.00001, "%s %s freezes stride" % [key, mode])
			_advance_for(animator, 0.3, &"flee", 0.02, true, 1.6)
	# Carcass directly after a big lunge pulse ignores the pending attack offset.
	var boar_bundle: Array = _bound(BOAR_KEY, 3)
	var boar: WildAnimalAnimator = boar_bundle[1] as WildAnimalAnimator
	var boar_model: Node3D = boar_bundle[0] as Node3D
	var boar_rest: Dictionary = _transforms(boar_model)
	boar.trigger_attack()
	boar.trigger_hit()
	_advance_for(boar, 0.6, &"carcass", 0.02)
	assert_true(_rest_matches(boar_model, boar_rest), "carcass overrides pending attack/hit pulses")
	assert_almost_eq(float(boar.get_pivot_snapshot()["body_z"]), 0.0, 0.001, "dead boar never lunges")


func test_mode_switches_blend_smoothly_without_snapping() -> void:
	for key: StringName in [DEER_KEY, BOAR_KEY]:
		var bundle: Array = _bound(key, 17)
		var animator: WildAnimalAnimator = bundle[1] as WildAnimalAnimator
		var before: Dictionary = animator.get_pivot_snapshot()
		for _flee_index: int in range(60):
			animator.advance(0.02, &"flee", true, 1.6)
			before = animator.get_pivot_snapshot()
			if absf(float(before["leg_fl"])) > 0.3:
				break
		animator.advance(0.016, &"graze", false, 0.0)
		var after: Dictionary = animator.get_pivot_snapshot()
		var old_leg: float = float(before["leg_fl"])
		var new_leg: float = float(after["leg_fl"])
		assert_true(absf(old_leg) > 0.08, "%s flee built leg swing before switch" % key)
		assert_true(signf(old_leg) == signf(new_leg) and absf(new_leg) < absf(old_leg), "%s switching to graze eases legs out" % key)
		assert_true(absf(new_leg) > absf(old_leg) * 0.5, "%s single tick does not snap legs to rest" % key)
		var head_step: float = absf(float(after["head_pitch"]) - float(before["head_pitch"]))
		assert_true(head_step > 0.001 and head_step < 0.35, "%s single tick blends head gradually (%.2f)" % [key, head_step])
		# After a long settle the graze pose is reached.
		_advance_for(animator, 1.2, &"graze", 0.02)
		var graze: Dictionary = animator.get_pivot_snapshot()
		assert_almost_eq(float(graze["leg_fl"]), 0.0, 0.01, "%s graze settles legs after switch" % key)
		# Switching into carcass also blends to rest instead of popping.
		_advance_for(animator, 0.4, &"flee", 0.02, true, 1.6)
		animator.advance(0.016, &"carcass", false, 0.0)
		assert_true(absf(float(animator.get_pivot_snapshot()["leg_fl"])) > 0.03, "%s carcass entry blends out over ticks" % key)
		_advance_for(animator, 1.0, &"carcass", 0.02)
		assert_almost_eq(float(animator.get_pivot_snapshot()["leg_fl"]), 0.0, 0.002, "%s carcass eventually settles static" % key)


func test_turn_lean_follows_yaw_only_while_moving_and_stays_bounded() -> void:
	var bundle: Array = _bound(DEER_KEY, 23)
	var animator: WildAnimalAnimator = bundle[1] as WildAnimalAnimator
	_advance_for(animator, 0.5, &"walk", 0.02, true, 0.9, 0.4)
	var turning: Dictionary = animator.get_pivot_snapshot()
	assert_true(float(turning["turn_lean"]) > 0.3, "turn lean builds while moving")
	assert_true(float(turning["turn_lean"]) <= 0.5, "turn lean bounded")
	assert_true(float(turning["body_yaw"]) > 0.02, "turning yaws the body into the turn")
	# Extreme yaw deltas (including invalid values) stay clamped and finite.
	_advance_for(animator, 0.3, &"walk", 0.02, true, 0.9, 99.0)
	assert_true(float(animator.get_pivot_snapshot()["turn_lean"]) <= 0.5, "huge yaw delta clamped")
	_advance_for(animator, 0.3, &"walk", 0.02, true, 0.9, NAN)
	assert_true(_all_finite(animator.get_pivot_snapshot()), "NaN yaw delta ignored safely")
	# Standing in place does not lean with yaw.
	var standing: Array = _bound(DEER_KEY, 23)
	var idle: WildAnimalAnimator = standing[1] as WildAnimalAnimator
	_advance_for(idle, 0.8, &"walk", 0.02, false, 0.0, 0.4)
	var still: Dictionary = idle.get_pivot_snapshot()
	assert_almost_eq(float(still["body_roll"]), 0.0, 0.005, "yaw delta does not bank a standing animal")
	assert_almost_eq(float(still["body_yaw"]), 0.0, 0.005, "yaw delta does not twist a standing animal")
	# Lean decays once turning stops.
	_advance_for(animator, 0.8, &"walk", 0.02, true, 0.9, 0.0)
	assert_true(absf(float(animator.get_pivot_snapshot()["turn_lean"])) < 0.02, "turn lean relaxes after turning")


func test_frame_rate_independence_and_non_finite_inputs() -> void:
	for case: Array in [[DEER_KEY, &"graze", false, 0.0], [DEER_KEY, &"walk", true, 0.9], [BOAR_KEY, &"charge", true, 1.5]]:
		var key: StringName = case[0] as StringName
		var coarse: Array = _bound(key, 31)
		var fine: Array = _bound(key, 31)
		var a_coarse: WildAnimalAnimator = coarse[1] as WildAnimalAnimator
		var a_fine: WildAnimalAnimator = fine[1] as WildAnimalAnimator
		_advance_for(a_coarse, 1.0, case[1] as StringName, 0.02, bool(case[2]), float(case[3]))
		_advance_for(a_fine, 1.0, case[1] as StringName, 0.005, bool(case[2]), float(case[3]))
		var s_coarse: Dictionary = a_coarse.get_pivot_snapshot()
		var s_fine: Dictionary = a_fine.get_pivot_snapshot()
		var phase_diff: float = absf(wrapf(float(s_coarse["stride_phase"]) - float(s_fine["stride_phase"]), -PI, PI))
		assert_true(phase_diff < 0.002, "%s %s phase matches across frame rates (%.5f)" % [key, case[1], phase_diff])
		var diff: float = _pose_diff(s_coarse, s_fine)
		assert_true(diff < 0.06, "%s %s pose matches across frame rates (%.3f)" % [key, case[1], diff])
		assert_true(_all_finite(s_coarse) and _all_finite(s_fine), "%s %s snapshots finite" % [key, case[1]])
	# Hostile numeric inputs never poison channels or pivots.
	var bundle: Array = _bound(BOAR_KEY, 41)
	var model: Node3D = bundle[0] as Node3D
	var animator: WildAnimalAnimator = bundle[1] as WildAnimalAnimator
	animator.advance(NAN, &"charge", true, 1.0)
	animator.advance(INF, &"charge", true, 1.0)
	animator.advance(0.05, &"charge", true, NAN)
	animator.advance(0.05, &"charge", true, INF)
	animator.advance(0.05, &"charge", true, -5.0)
	animator.advance(0.05, &"charge", true, 1.0, NAN)
	animator.advance(0.05, &"charge", true, 1.0, INF)
	animator.trigger_attack()
	animator.trigger_hit()
	animator.advance(0.05, &"attack", true, 1.0)
	var snap: Dictionary = animator.get_pivot_snapshot()
	assert_true(_all_finite(snap), "snapshot contains no NaN/Inf after hostile inputs")
	for pivot_name: String in PIVOT_NAMES:
		var pivot: Node3D = _pivot(model, pivot_name)
		if pivot != null:
			assert_true(_vector_finite(pivot.position) and _vector_finite(pivot.rotation), "%s pivot stays finite" % pivot_name)
	assert_true(float(snap["speed_ratio"]) <= WildAnimalAnimator.MAX_SPEED_RATIO, "speed ratio clamped")
	assert_true(float(snap["speed_ratio"]) >= 0.0, "negative ratio clamped to zero")


func _vector_finite(value: Vector3) -> bool:
	return is_finite(value.x) and is_finite(value.y) and is_finite(value.z)
