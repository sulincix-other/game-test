extends "res://tests/framework/test_case.gd"
## Unit tests for the deterministic procedural SheepAnimator and the pivoted
## ewe + lamb sheep model produced by SheepModelBuilder.

func _model() -> Node3D:
	var model: Node3D = SheepModelBuilder.build_sheep()
	add_root_node(model)
	return model


func _bound(seed_value: int = 7) -> Array:
	var model: Node3D = _model()
	var animator := SheepAnimator.new()
	var ok: bool = animator.bind(model, seed_value)
	return [model, animator, ok]


func _advance_for(animator: SheepAnimator, seconds: float, mode: StringName, step: float = 0.05, moving: bool = false, speed_ratio: float = 0.0) -> void:
	var elapsed: float = 0.0
	while elapsed < seconds - 0.000001:
		var slice: float = minf(step, seconds - elapsed)
		animator.advance(slice, mode, moving, speed_ratio)
		elapsed += slice


func _pivot(model: Node3D, pivot_name: String) -> Node3D:
	return model.find_child(pivot_name, true, false) as Node3D


func _snapshot(animator: SheepAnimator) -> Dictionary:
	return animator.get_pivot_snapshot()


func test_model_has_required_pivots_materials_and_bounds() -> void:
	var model: Node3D = _model()
	assert_eq(model.name, "SheepResourceModel")
	for pivot_name: String in SheepAnimator.REQUIRED_PIVOTS:
		var pivot: Node3D = _pivot(model, pivot_name)
		assert_not_null(pivot, "pivot %s exists" % pivot_name)
	assert_not_null(_pivot(model, "Ewe"), "Ewe root pivot present")
	assert_not_null(_pivot(model, "Lamb"), "Lamb group present")
	assert_not_null(_pivot(model, "EarL"), "ear pivots present")
	var mesh_count: int = PlaceholderPalette.count_meshes(model)
	assert_true(mesh_count >= 35 and mesh_count <= 145, "sheep mesh count %d within 35..145" % mesh_count)
	var names: Dictionary = {}
	_collect_material_names(model, names)
	for expected: String in ["placeholder_cloth_white", "placeholder_cloth_cream", "placeholder_horse_dark", "placeholder_bone", "placeholder_hair_dark", "placeholder_team_blue", "placeholder_team_blue_light"]:
		assert_true(names.has(expected), "sheep model uses material %s" % expected)
	# Grounded at y = 0 and front facing +Z (head mesh sits toward +Z).
	var bounds: AABB = _model_bounds(model)
	assert_true(bounds.position.y >= -0.06 and bounds.position.y <= 0.12, "sheep rests on ground, min y %.3f" % bounds.position.y)
	assert_true(bounds.size.y >= 0.7 and bounds.size.y <= 1.4, "sheep height %.2f readable" % bounds.size.y)
	assert_true(bounds.size.x >= 0.8 and bounds.size.x <= 2.4, "sheep footprint x %.2f" % bounds.size.x)
	assert_true(bounds.end.z > 0.55, "sheep head points toward +Z (max z %.2f)" % bounds.end.z)
	assert_true(bounds.position.z < -0.35, "sheep tail toward -Z (min z %.2f)" % bounds.position.z)


func _collect_material_names(node: Node, out: Dictionary) -> void:
	if node is MeshInstance3D:
		var mesh: MeshInstance3D = node as MeshInstance3D
		var mat: StandardMaterial3D = mesh.material_override as StandardMaterial3D
		if mat != null:
			out[mat.resource_name] = true
	for child: Node in node.get_children():
		_collect_material_names(child, out)


func _model_bounds(root: Node3D) -> AABB:
	var result: AABB = AABB()
	var first: bool = true
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			var mesh_instance: MeshInstance3D = node as MeshInstance3D
			if mesh_instance.mesh != null:
				var box: AABB = _relative_transform(root, mesh_instance) * mesh_instance.mesh.get_aabb()
				if first:
					result = box
					first = false
				else:
					result = result.merge(box)
		for child: Node in node.get_children():
			stack.append(child)
	return result


func _relative_transform(root: Node3D, node: Node3D) -> Transform3D:
	var xform: Transform3D = Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != root:
		if current is Node3D:
			xform = (current as Node3D).transform * xform
		current = current.get_parent()
	return xform


func test_carcass_model_is_static_and_grounded() -> void:
	var carcass: Node3D = SheepModelBuilder.build_carcass()
	add_root_node(carcass)
	assert_false(carcass.has_node("Ewe"), "carcass has no animation pivots")
	assert_true(PlaceholderPalette.count_meshes(carcass) >= 12, "carcass has readable geometry")
	var bounds: AABB = _model_bounds(carcass)
	assert_true(bounds.position.y >= -0.03 and bounds.size.y <= 0.65, "carcass lies low on the ground (min y %.3f, height %.2f)" % [bounds.position.y, bounds.size.y])


func test_bind_requires_all_pivots() -> void:
	var empty := Node3D.new()
	add_root_node(empty)
	var animator := SheepAnimator.new()
	assert_false(animator.bind(null, 1))
	assert_false(animator.bind(empty, 1), "empty root cannot bind")
	assert_false(animator.is_bound())
	animator.advance(0.1, &"graze")
	assert_eq(animator.get_pivot_snapshot()["neck_pitch"], 0.0, "unbound animator stays neutral")
	# A model missing one required pivot also fails cleanly.
	var partial: Node3D = _model()
	var neck: Node3D = _pivot(partial, "NeckPivot")
	if neck.get_parent() != null:
		neck.get_parent().remove_child(neck)
	neck.free()
	assert_false(animator.bind(partial, 1), "missing NeckPivot fails bind")
	assert_false(animator.is_bound())


func test_bind_succeeds_and_resets_authored_pose() -> void:
	var pair: Array = _bound(11)
	var model: Node3D = pair[0] as Node3D
	var animator: SheepAnimator = pair[1] as SheepAnimator
	assert_true(bool(pair[2]), "bind succeeds on the built model")
	assert_true(animator.is_bound())
	assert_eq(animator.get_mode(), SheepAnimator.MODE_GRAZE)
	var neck: Node3D = _pivot(model, "NeckPivot")
	var authored: Vector3 = neck.position
	# Pose the model, then bind a fresh animator: authored transforms must hold.
	_advance_for(animator, 1.5, &"walk", 0.05, true, 1.0)
	assert_true(neck.rotation.x != 0.0 or _pivot(model, "LegFL").rotation.x != 0.0)
	animator.unbind()
	var fresh := SheepAnimator.new()
	assert_true(fresh.bind(model, 11))
	assert_eq(neck.position, authored, "re-bind restores authored neck position")
	assert_true(is_zero_approx(_pivot(model, "LegFL").rotation.x), "legs reset to authored pose")
	assert_true(is_zero_approx(neck.rotation.x), "neck resets to authored pose")


func test_graze_starts_immediately_and_drives_pivots() -> void:
	# Seed 0 starts at the beginning of the graze window (look-around comes later).
	var pair: Array = _bound(0)
	var model: Node3D = pair[0] as Node3D
	var animator: SheepAnimator = pair[1] as SheepAnimator
	var neck: Node3D = _pivot(model, "NeckPivot")
	assert_almost_eq(neck.rotation.x, 0.0, 0.0001, "bound pose starts neutral")
	# First advance from idle must already lower the head visibly (no dead period).
	animator.advance(0.15, &"graze")
	assert_greater(float(_snapshot(animator)["neck_pitch"]), 0.25, "head lowers within 0.15 s")
	assert_greater(neck.rotation.x, 0.25, "NeckPivot rotates down on X")
	assert_almost_eq(neck.rotation.x, float(_snapshot(animator)["neck_pitch"]), 0.0001, "snapshot matches pivot")
	# Continued grazing: head stays down with a nibble bob, body breathes, tail swishes.
	var min_pitch: float = 10.0
	var max_pitch: float = -10.0
	var min_breath: float = 10.0
	var max_breath: float = -10.0
	var max_tail: float = 0.0
	for step: int in range(70):
		animator.advance(0.05, &"graze")
		var snap: Dictionary = _snapshot(animator)
		min_pitch = minf(min_pitch, float(snap["neck_pitch"]))
		max_pitch = maxf(max_pitch, float(snap["neck_pitch"]))
		min_breath = minf(min_breath, float(snap["body_breath"]))
		max_breath = maxf(max_breath, float(snap["body_breath"]))
		max_tail = maxf(max_tail, absf(float(snap["tail_angle"])))
	assert_true(min_pitch > 0.65, "grazing head pitch stays lowered (min %.2f rad)" % min_pitch)
	assert_greater(max_pitch - min_pitch, 0.02, "nibble bob varies head pitch")
	assert_greater(max_breath - min_breath, 0.004, "breathing scale varies")
	assert_true(min_breath >= 0.97 and max_breath <= 1.03, "breathing stays within 1.5%% (+-): %.3f..%.3f" % [min_breath, max_breath])
	assert_greater(max_tail, 0.2, "tail swishes while grazing")


func test_graze_look_around_lifts_head_and_turns() -> void:
	var pair: Array = _bound(5)
	var animator: SheepAnimator = pair[1] as SheepAnimator
	var min_pitch: float = 10.0
	var max_yaw: float = 0.0
	var look_seen: bool = false
	for step: int in range(260):
		animator.advance(0.05, &"graze")
		var snap: Dictionary = _snapshot(animator)
		var pitch: float = float(snap["neck_pitch"])
		min_pitch = minf(min_pitch, pitch)
		max_yaw = maxf(max_yaw, absf(float(snap["neck_yaw"])))
		if pitch < 0.2 and absf(float(snap["neck_yaw"])) > 0.3:
			look_seen = true
	assert_true(look_seen, "look-around occurs within the 10 s graze cycle")
	assert_less_equal(min_pitch, 0.0, "look lifts head above neutral")
	assert_greater(max_yaw, 0.4, "look turns head left/right")
	# Lamb has its own idle life.
	var lamb_seen: Dictionary = animator.get_pivot_snapshot()
	assert_eq(lamb_seen["lamb_visible"], true, "lamb visible while grazing")


func test_walk_swings_diagonal_legs_opposite() -> void:
	var pair: Array = _bound(9)
	var model: Node3D = pair[0] as Node3D
	var animator: SheepAnimator = pair[1] as SheepAnimator
	var max_swing: float = 0.0
	var saw_opposite_pairs: bool = false
	for step: int in range(40):
		animator.advance(0.05, &"walk", true, 0.8)
		var snap: Dictionary = _snapshot(animator)
		var fl: float = float(snap["leg_fl_angle"])
		var fr: float = float(snap["leg_fr_angle"])
		var bl: float = float(snap["leg_bl_angle"])
		var br: float = float(snap["leg_br_angle"])
		max_swing = maxf(max_swing, absf(fl))
		if absf(fl) > 0.15:
			assert_almost_eq(fl, br, 0.0001, "FL and BR move in phase")
			assert_almost_eq(fr, bl, 0.0001, "FR and BL move in phase")
			assert_almost_eq(fr, -fl, 0.0001, "diagonal pairs are opposite")
			if fl * fr < 0.0:
				saw_opposite_pairs = true
	assert_true(saw_opposite_pairs, "diagonal legs alternate signs")
	assert_greater(max_swing, 0.32, "walk swing reaches roughly +-28 deg (%.2f rad)" % max_swing)
	assert_less_equal(max_swing, 0.52, "walk swing bounded")
	assert_almost_eq((_pivot(model, "LegFL") as Node3D).rotation.x, float(_snapshot(animator)["leg_fl_angle"]), 0.0001, "leg pivot follows snapshot")
	# Head is carried raised forward while walking.
	assert_less_equal(float(_snapshot(animator)["neck_pitch"]), 0.05, "head raised forward on the move")
	# Lamb trots with its own leg swing.
	var max_lamb_swing: float = 0.0
	for _step: int in range(30):
		animator.advance(0.05, &"walk", true, 0.8)
		max_lamb_swing = maxf(max_lamb_swing, absf(float(_snapshot(animator)["lamb_leg_fl_angle"])))
	assert_greater(max_lamb_swing, 0.25, "lamb trots while the ewe walks")


func test_alert_raises_head_and_stops_grazing() -> void:
	var pair: Array = _bound(4)
	var animator: SheepAnimator = pair[1] as SheepAnimator
	_advance_for(animator, 1.0, &"graze", 0.05)
	assert_greater(float(_snapshot(animator)["neck_pitch"]), 0.5)
	_advance_for(animator, 1.2, &"alert", 0.05)
	var snap: Dictionary = _snapshot(animator)
	assert_true(float(snap["neck_pitch"]) < -0.25, "alert lifts head high (%.2f)" % float(snap["neck_pitch"]))
	assert_true(float(snap["tail_pitch"]) > 0.35, "alert clamps tail down")
	assert_true(absf(float(snap["ewe_roll"])) < 0.05, "alert keeps ewe upright")


func test_carried_tilts_tucks_legs_hides_lamb_and_sways() -> void:
	var pair: Array = _bound(6)
	var model: Node3D = pair[0] as Node3D
	var animator: SheepAnimator = pair[1] as SheepAnimator
	_advance_for(animator, 1.5, &"graze", 0.05)
	var graze_snap: Dictionary = _snapshot(animator)
	_advance_for(animator, 1.5, &"carried", 0.05)
	var carried_snap: Dictionary = _snapshot(animator)
	assert_true(float(carried_snap["ewe_roll"]) < -0.7, "carried ewe lies tilted across shoulders (%.2f)" % float(carried_snap["ewe_roll"]))
	assert_true(float(carried_snap["neck_pitch"]) > 0.2, "carried head hangs forward")
	assert_true(absf(float(carried_snap["ewe_roll"])) > 0.5, "carried pose differs from graze")
	assert_true(float(carried_snap["leg_fl_angle"]) > 0.3, "front legs dangle")
	assert_true(float(carried_snap["leg_bl_angle"]) < -0.25, "back legs dangle opposite")
	assert_true(float(carried_snap["neck_pitch"]) - float(graze_snap["neck_pitch"]) < -0.5, "no grazing while carried")
	assert_eq(carried_snap["lamb_visible"], false, "lamb tucks away while ewe is carried")
	assert_true(float(carried_snap["lamb_presence"]) < 0.2, "lamb presence collapses")
	# Gentle sway: ewe roll oscillates over time.
	var min_roll: float = 10.0
	var max_roll: float = -10.0
	for _step: int in range(40):
		animator.advance(0.05, &"carried")
		var roll: float = float(_snapshot(animator)["ewe_roll"])
		min_roll = minf(min_roll, roll)
		max_roll = maxf(max_roll, roll)
	assert_greater(max_roll - min_roll, 0.08, "carried ewe sways with the carrier")
	assert_true((_pivot(model, "Ewe") as Node3D).rotation.z < -0.6, "Ewe pivot carries the tilt")


func test_carcass_and_unknown_modes_settle_to_rest_pose() -> void:
	var pair: Array = _bound(8)
	var model: Node3D = pair[0] as Node3D
	var animator: SheepAnimator = pair[1] as SheepAnimator
	_advance_for(animator, 1.5, &"walk", 0.05, true, 1.0)
	_advance_for(animator, 2.0, &"carcass", 0.05)
	var snap: Dictionary = _snapshot(animator)
	assert_almost_eq(float(snap["neck_pitch"]), 0.0, 0.01, "carcass neutralises neck")
	assert_almost_eq(float(snap["leg_fl_angle"]), 0.0, 0.01, "carcass neutralises legs")
	assert_almost_eq(float(snap["body_bob"]), 0.0, 0.01, "carcass neutralises body bounce")
	assert_almost_eq(float(snap["ewe_roll"]), 0.0, 0.01, "carcass neutralises ewe tilt")
	assert_eq(snap["lamb_visible"], true, "rest pose restores lamb visibility")
	var ewe: Node3D = _pivot(model, "Ewe")
	assert_true(ewe.transform.is_equal_approx(Transform3D(ewe.basis.orthonormalized(), ewe.position)) and ewe.position.y < 0.05)
	# Unknown mode behaves like the static rest pose too.
	_advance_for(animator, 1.0, &"graze", 0.05)
	_advance_for(animator, 2.0, &"unknown_mode", 0.05)
	assert_almost_eq(float(_snapshot(animator)["neck_pitch"]), 0.0, 0.01, "unknown mode rests")


func test_deterministic_per_seed_and_independent_instances() -> void:
	var a_pair: Array = _bound(21)
	var b_pair: Array = _bound(21)
	var c_pair: Array = _bound(22)
	var a: SheepAnimator = a_pair[1] as SheepAnimator
	var b: SheepAnimator = b_pair[1] as SheepAnimator
	var c: SheepAnimator = c_pair[1] as SheepAnimator
	for step: int in range(120):
		var mode: StringName = &"walk" if step >= 60 else &"graze"
		a.advance(0.05, mode, mode == &"walk", 0.5)
		b.advance(0.05, mode, mode == &"walk", 0.5)
		c.advance(0.05, mode, mode == &"walk", 0.5)
	var snap_a: Dictionary = _snapshot(a)
	var snap_b: Dictionary = _snapshot(b)
	for key: String in snap_a.keys():
		if snap_a[key] is float:
			assert_almost_eq(float(snap_a[key]), float(snap_b[key]), 0.00001, "same seed matches on %s" % key)
	assert_true(
		absf(float(snap_a["neck_pitch"]) - float(_snapshot(c)["neck_pitch"])) > 0.0001
		or absf(float(snap_a["neck_yaw"]) - float(_snapshot(c)["neck_yaw"])) > 0.0001,
		"different seeds desync phases"
	)


func test_reset_pose_and_zero_delta_are_safe() -> void:
	var pair: Array = _bound(12)
	var model: Node3D = pair[0] as Node3D
	var animator: SheepAnimator = pair[1] as SheepAnimator
	_advance_for(animator, 1.0, &"walk", 0.05, true, 1.0)
	animator.advance(0.0, &"graze")
	animator.advance(-1.0, &"graze")
	animator.reset_pose()
	assert_eq(animator.get_mode(), SheepAnimator.MODE_GRAZE)
	var snap: Dictionary = _snapshot(animator)
	assert_almost_eq(float(snap["neck_pitch"]), 0.0, 0.0001)
	assert_almost_eq(float(snap["leg_fl_angle"]), 0.0, 0.0001)
	assert_true(is_zero_approx((_pivot(model, "NeckPivot") as Node3D).rotation.x))
	assert_true(is_zero_approx((_pivot(model, "LegFL") as Node3D).rotation.x))
	animator.unbind()
	assert_false(animator.is_bound())
	animator.advance(0.1, &"graze")
	animator.reset_pose()


func test_flee_mode_panics_with_fast_stride_head_high_and_lamb_bounding() -> void:
	assert_eq(SheepAnimator.MODE_FLEE, &"flee")
	var pair: Array = _bound(13)
	var model: Node3D = pair[0] as Node3D
	var animator: SheepAnimator = pair[1] as SheepAnimator
	_advance_for(animator, 1.5, &"graze", 0.05)
	# Walk reference swing for comparison.
	var max_walk_swing: float = 0.0
	for _step: int in range(40):
		animator.advance(0.05, &"walk", true, 1.0)
		if _step >= 10:
			max_walk_swing = maxf(max_walk_swing, absf(float(_snapshot(animator)["leg_fl_angle"])))
	# Blend into the flee pose before sampling steady-state motion.
	for _step: int in range(20):
		animator.advance(0.05, &"flee")
	var max_swing: float = 0.0
	var min_swing: float = 0.0
	var saw_opposite_pairs: bool = false
	var max_body_pitch: float = -10.0
	var min_body_pitch: float = 10.0
	var min_neck_pitch: float = 10.0
	var max_neck_pitch: float = -10.0
	var max_tail_pitch: float = -10.0
	var max_lamb_swing: float = 0.0
	var max_lamb_hop: float = 0.0
	for _step: int in range(30):
		animator.advance(0.05, &"flee")
		var snap: Dictionary = _snapshot(animator)
		var fl: float = float(snap["leg_fl_angle"])
		var fr: float = float(snap["leg_fr_angle"])
		var bl: float = float(snap["leg_bl_angle"])
		var br: float = float(snap["leg_br_angle"])
		max_swing = maxf(max_swing, absf(fl))
		min_swing = minf(min_swing, absf(fl))
		if absf(fl) > 0.2:
			assert_almost_eq(fl, br, 0.0001, "FL and BR stay in phase while fleeing")
			assert_almost_eq(fr, bl, 0.0001, "FR and BL stay in phase while fleeing")
			assert_almost_eq(fr, -fl, 0.0001, "diagonal pairs stay opposite while fleeing")
			if fl * fr < 0.0:
				saw_opposite_pairs = true
		max_body_pitch = maxf(max_body_pitch, float(snap["body_pitch"]))
		min_body_pitch = minf(min_body_pitch, float(snap["body_pitch"]))
		min_neck_pitch = minf(min_neck_pitch, float(snap["neck_pitch"]))
		max_neck_pitch = maxf(max_neck_pitch, float(snap["neck_pitch"]))
		max_tail_pitch = maxf(max_tail_pitch, float(snap["tail_pitch"]))
		max_lamb_swing = maxf(max_lamb_swing, absf(float(snap["lamb_leg_fl_angle"])))
		max_lamb_hop = maxf(max_lamb_hop, float(snap["lamb_hop"]))
		assert_eq(snap["lamb_visible"], true, "lamb stays visible while fleeing")
	assert_eq(animator.get_mode(), &"flee")
	assert_true(saw_opposite_pairs, "flee legs alternate diagonally")
	assert_greater(max_swing, 0.45, "flee stride is clearly wide after smoothing (%.2f rad)" % max_swing)
	assert_less_equal(max_swing, 0.75, "flee swing bounded (%.2f rad)" % max_swing)
	assert_greater(max_swing, max_walk_swing + 0.08, "flee swings wider than walk (%.2f vs %.2f)" % [max_swing, max_walk_swing])
	assert_true(min_body_pitch > 0.06 and min_body_pitch < max_body_pitch, "body pitches forward and pumps while fleeing")
	assert_true(max_neck_pitch < -0.2, "head stays high while fleeing (%.2f rad)" % max_neck_pitch)
	assert_true(min_neck_pitch < -0.26 and max_neck_pitch > min_neck_pitch, "head pitch vibrates while fleeing")
	assert_greater(max_tail_pitch, 0.45, "tail lifts up while fleeing")
	assert_greater(max_lamb_swing, 0.30, "lamb bounds with its own faster stride")
	assert_greater(max_lamb_hop, 0.03, "lamb hops while fleeing")
	assert_almost_eq(
		(_pivot(model, "LegFL") as Node3D).rotation.x,
		float(_snapshot(animator)["leg_fl_angle"]),
		0.0001,
		"LegFL pivot follows flee snapshot"
	)
	# Zero delta is safe in flee mode.
	var before_zero: Dictionary = _snapshot(animator)
	animator.advance(0.0, &"flee")
	animator.advance(-0.5, &"flee")
	assert_almost_eq(float(_snapshot(animator)["leg_fl_angle"]), float(before_zero["leg_fl_angle"]), 0.0001)
