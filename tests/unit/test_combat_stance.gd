extends "res://tests/framework/test_case.gd"
## Domain + controller tests for combat stances (CombatStance, CombatStanceRules,
## StanceController). Fully deterministic and headless; no scene content needed.


func test_stance_constants_labels_cycle_and_normalize() -> void:
	assert_eq(CombatStance.AGGRESSIVE, &"aggressive")
	assert_eq(CombatStance.DEFEND, &"defend")
	assert_eq(CombatStance.PATROL, &"patrol")
	assert_eq(CombatStance.DEFAULT_STANCE, CombatStance.AGGRESSIVE)
	assert_eq(CombatStance.ALL_STANCES.size(), 3)
	assert_eq(CombatStance.ALL_STANCES, [CombatStance.AGGRESSIVE, CombatStance.DEFEND, CombatStance.PATROL])

	for stance: StringName in CombatStance.ALL_STANCES:
		assert_true(CombatStance.is_valid(stance), "valid stance %s" % stance)
	assert_false(CombatStance.is_valid(&"stand_ground"))
	assert_false(CombatStance.is_valid(&""))

	assert_eq(CombatStance.get_display_name(CombatStance.AGGRESSIVE), "Aggressive")
	assert_eq(CombatStance.get_display_name(CombatStance.DEFEND), "Defend")
	assert_eq(CombatStance.get_display_name(CombatStance.PATROL), "Patrol")
	assert_eq(CombatStance.get_display_name(&"bogus"), "Aggressive", "unknown stances fall back to default label")

	assert_eq(CombatStance.normalize(CombatStance.DEFEND), CombatStance.DEFEND)
	assert_eq(CombatStance.normalize(CombatStance.PATROL), CombatStance.PATROL)
	assert_eq(CombatStance.normalize(&"bogus"), CombatStance.DEFAULT_STANCE)
	assert_eq(CombatStance.normalize(&""), CombatStance.AGGRESSIVE)

	assert_eq(CombatStance.cycle(CombatStance.AGGRESSIVE), CombatStance.DEFEND)
	assert_eq(CombatStance.cycle(CombatStance.DEFEND), CombatStance.PATROL)
	assert_eq(CombatStance.cycle(CombatStance.PATROL), CombatStance.AGGRESSIVE)
	assert_eq(CombatStance.cycle(&"bogus"), CombatStance.DEFEND, "invalid normalizes to aggressive before cycling")


func test_rules_default_radii_constants() -> void:
	assert_almost_eq(CombatStanceRules.DEFAULT_AGGRO_RADIUS, 8.0)
	assert_almost_eq(CombatStanceRules.DEFAULT_DEFEND_LEASH_RADIUS, 6.0)
	assert_almost_eq(CombatStanceRules.DEFAULT_PATROL_LEASH_RADIUS, 10.0)
	assert_almost_eq(CombatStanceRules.DEFAULT_ARRIVAL_DISTANCE, 0.35)
	assert_almost_eq(CombatStanceRules.default_leash_radius(CombatStance.DEFEND), 6.0)
	assert_almost_eq(CombatStanceRules.default_leash_radius(CombatStance.PATROL), 10.0)
	assert_almost_eq(CombatStanceRules.default_leash_radius(CombatStance.AGGRESSIVE), 0.0)
	assert_almost_eq(CombatStanceRules.resolve_leash_radius(CombatStance.DEFEND, -1.0), 6.0)
	assert_almost_eq(CombatStanceRules.resolve_leash_radius(CombatStance.DEFEND, 0.0), 6.0)
	assert_almost_eq(CombatStanceRules.resolve_leash_radius(CombatStance.DEFEND, NAN), 6.0)
	assert_almost_eq(CombatStanceRules.resolve_leash_radius(CombatStance.DEFEND, 2.5), 2.5)
	assert_almost_eq(CombatStanceRules.resolve_leash_radius(CombatStance.PATROL, -1.0), 10.0)


func test_select_acquire_target_aggressive_nearest_and_filtering() -> void:
	var origin := Vector3.ZERO
	var candidates: Array[Dictionary] = [
		_cand(1, Vector3(5.0, 0.0, 0.0)),
		_cand(2, Vector3(2.0, 0.0, 0.0)),
		_cand(3, Vector3(1.0, 0.0, 0.0), false, true),   # dead
		_cand(4, Vector3(0.5, 0.0, 0.0), true, false),   # friendly
		_cand(0, Vector3(0.2, 0.0, 0.0)),                # invalid id
		_cand(-7, Vector3(0.2, 0.0, 0.0)),               # invalid id
		{"id": 5, "position": Vector3(NAN, 0.0, 0.0), "alive": true, "hostile": true},  # non-finite position
		{"id": 6, "position": Vector3(0.1, 0.0, 0.0), "alive": true},  # missing hostile
		_cand(7, Vector3(9.0, 0.0, 0.0)),                # outside default 8m
		_cand(8, Vector3(2.0, 50.0, 0.0)),               # tie at 2m, height ignored
	]
	# Nearest valid is id 2/8 tie at 2m -> lowest id 2; height must not matter.
	assert_eq(CombatStanceRules.select_acquire_target(CombatStance.AGGRESSIVE, origin, Vector3(100.0, 0.0, 0.0), candidates), 2)
	# Anchor is ignored for aggressive: enemy near anchor does not matter if far from unit.
	var far_candidates: Array[Dictionary] = [_cand(10, Vector3(101.0, 0.0, 0.0))]
	assert_eq(CombatStanceRules.select_acquire_target(CombatStance.AGGRESSIVE, origin, Vector3(100.0, 0.0, 0.0), far_candidates), -1)
	# Radius edge is inclusive.
	var edge: Array[Dictionary] = [_cand(11, Vector3(8.0, 3.0, 0.0))]
	assert_eq(CombatStanceRules.select_acquire_target(CombatStance.AGGRESSIVE, origin, origin, edge), 11)
	var outside: Array[Dictionary] = [_cand(11, Vector3(8.01, 0.0, 0.0))]
	assert_eq(CombatStanceRules.select_acquire_target(CombatStance.AGGRESSIVE, origin, origin, outside), -1)
	# Custom radius.
	assert_eq(CombatStanceRules.select_acquire_target(CombatStance.AGGRESSIVE, origin, origin, candidates, 2.0), 2)
	assert_eq(CombatStanceRules.select_acquire_target(CombatStance.AGGRESSIVE, origin, origin, candidates, 1.5), -1)
	# Deterministic regardless of candidate order and duplicates of the same id never crash.
	var reversed: Array[Dictionary] = []
	for index: int in range(candidates.size() - 1, -1, -1):
		reversed.append(candidates[index])
	assert_eq(CombatStanceRules.select_acquire_target(CombatStance.AGGRESSIVE, origin, origin, reversed), 2)
	assert_eq(CombatStanceRules.select_acquire_target(CombatStance.AGGRESSIVE, origin, origin, []), -1)


func test_select_acquire_target_defend_and_patrol_origins() -> void:
	var anchor := Vector3(20.0, 0.0, 0.0)
	var unit_pos := Vector3(24.0, 0.0, 0.0)
	# Enemy at (25,0,0): 5m from anchor, 1m from unit.
	# Enemy at (27.5,0,0): 7.5m from anchor, 3.5m from unit.
	var candidates: Array[Dictionary] = [
		_cand(1, Vector3(25.0, 0.0, 0.0)),
		_cand(2, Vector3(27.5, 0.0, 0.0)),
	]
	# Aggressive/patrol measure from the unit: id 1 is nearest (1m vs 3.5m).
	assert_eq(CombatStanceRules.select_acquire_target(CombatStance.AGGRESSIVE, unit_pos, anchor, candidates), 1)
	assert_eq(CombatStanceRules.select_acquire_target(CombatStance.PATROL, unit_pos, anchor, candidates), 1)
	# Defend measures from the anchor: id 1 (5m) vs id 2 (7.5m) -> id 1.
	assert_eq(CombatStanceRules.select_acquire_target(CombatStance.DEFEND, unit_pos, anchor, candidates), 1)
	# Unit far from anchor, enemy next to the unit but 9m from anchor -> defend ignores it.
	var far_unit := Vector3(29.0, 0.0, 0.0)
	var near_unit: Array[Dictionary] = [_cand(3, Vector3(29.5, 0.0, 0.0))]
	assert_eq(CombatStanceRules.select_acquire_target(CombatStance.AGGRESSIVE, far_unit, anchor, near_unit), 3)
	assert_eq(CombatStanceRules.select_acquire_target(CombatStance.PATROL, far_unit, anchor, near_unit), 3)
	assert_eq(CombatStanceRules.select_acquire_target(CombatStance.DEFEND, far_unit, anchor, near_unit), -1)
	# Enemy at 7.5m from anchor is within aggro (8m) even though beyond the 6m leash:
	# the leash applies to the chase destination, not acquisition.
	var beyond_leash: Array[Dictionary] = [_cand(4, Vector3(27.5, 0.0, 0.0))]
	assert_eq(CombatStanceRules.select_acquire_target(CombatStance.DEFEND, unit_pos, anchor, beyond_leash, 8.0, 6.0), 4)
	# ...but beyond the aggro radius of the anchor it is ignored.
	var beyond_aggro: Array[Dictionary] = [_cand(5, Vector3(28.5, 0.0, 0.0))]
	assert_eq(CombatStanceRules.select_acquire_target(CombatStance.DEFEND, unit_pos, anchor, beyond_aggro, 8.0, 6.0), -1)


func test_select_acquire_target_rejects_invalid_inputs() -> void:
	var origin := Vector3.ZERO
	var candidates: Array[Dictionary] = [_cand(1, Vector3(1.0, 0.0, 0.0))]
	assert_eq(CombatStanceRules.select_acquire_target(&"bogus", origin, origin, candidates), -1)
	assert_eq(CombatStanceRules.select_acquire_target(CombatStance.AGGRESSIVE, Vector3(NAN, 0.0, 0.0), origin, candidates), -1)
	assert_eq(CombatStanceRules.select_acquire_target(CombatStance.DEFEND, origin, Vector3(NAN, 0.0, 0.0), candidates), -1)
	assert_eq(CombatStanceRules.select_acquire_target(CombatStance.AGGRESSIVE, origin, origin, candidates, 0.0), -1)
	assert_eq(CombatStanceRules.select_acquire_target(CombatStance.AGGRESSIVE, origin, origin, candidates, -3.0), -1)
	assert_eq(CombatStanceRules.select_acquire_target(CombatStance.AGGRESSIVE, origin, origin, candidates, NAN), -1)
	assert_eq(CombatStanceRules.select_acquire_target(CombatStance.AGGRESSIVE, origin, origin, candidates, INF), -1)


func test_retaliation_helpers() -> void:
	# Auto-retaliation is independent of stance, including unknown stances.
	for stance: StringName in [CombatStance.AGGRESSIVE, CombatStance.DEFEND, CombatStance.PATROL, &"bogus"]:
		assert_true(CombatStanceRules.should_retaliate(stance, true, true, true), "valid attacker always provokes retaliation")
		assert_false(CombatStanceRules.should_retaliate(stance, false, true, true), "dead attacker")
		assert_false(CombatStanceRules.should_retaliate(stance, true, false, true), "friendly attacker")
		assert_false(CombatStanceRules.should_retaliate(stance, true, true, false), "dead victim")

	assert_eq(CombatStanceRules.resolve_retaliation_target(42, true, true, 0), 42)
	assert_eq(CombatStanceRules.resolve_retaliation_target(42, true, true, 7), 42, "valid attacker overrides current target")
	assert_eq(CombatStanceRules.resolve_retaliation_target(42, true, true, 42), 42)
	assert_eq(CombatStanceRules.resolve_retaliation_target(42, false, true, 7), 7, "dead attacker keeps current target")
	assert_eq(CombatStanceRules.resolve_retaliation_target(42, true, false, 7), 7, "friendly keeps current target")
	assert_eq(CombatStanceRules.resolve_retaliation_target(0, true, true, 7), 7, "invalid id keeps current target")
	assert_eq(CombatStanceRules.resolve_retaliation_target(-3, true, true, 0), 0)
	assert_eq(CombatStanceRules.resolve_retaliation_target(0, true, true, 0), 0)


func test_clamp_chase_destination_per_stance() -> void:
	var anchor := Vector3(10.0, 0.0, 10.0)
	var target := Vector3(22.0, 2.0, 10.0)  # 12m east of anchor
	# Aggressive never clamps.
	assert_eq(CombatStanceRules.clamp_chase_destination(CombatStance.AGGRESSIVE, anchor, target, 3.0), target)
	assert_eq(CombatStanceRules.clamp_chase_destination(CombatStance.AGGRESSIVE, anchor, target), target)
	# Defend default leash 6m, Y preserved from the target.
	var defend_point: Vector3 = CombatStanceRules.clamp_chase_destination(CombatStance.DEFEND, anchor, target)
	_assert_vec_almost(defend_point, Vector3(16.0, 2.0, 10.0), "defend clamps to 6m around anchor")
	# Patrol default leash 10m.
	var patrol_point: Vector3 = CombatStanceRules.clamp_chase_destination(CombatStance.PATROL, anchor, target)
	_assert_vec_almost(patrol_point, Vector3(20.0, 2.0, 10.0), "patrol clamps to 10m around anchor")
	# Explicit leash overrides the default; diagonal clamping keeps direction and radius.
	var diagonal: Vector3 = CombatStanceRules.clamp_chase_destination(CombatStance.DEFEND, Vector3.ZERO, Vector3(6.0, 0.0, 8.0), 5.0)
	_assert_vec_almost(diagonal, Vector3(3.0, 0.0, 4.0), "diagonal clamp to 5m")
	assert_almost_eq(CombatRules.flat_distance(Vector3.ZERO, diagonal), 5.0)
	# Inside the leash the target is returned unchanged, including height.
	var near := Vector3(13.0, 4.0, 14.0)  # 5m from anchor
	assert_eq(CombatStanceRules.clamp_chase_destination(CombatStance.DEFEND, anchor, near), near)
	# Edge is inclusive and non-finite targets pass through untouched.
	var edge := Vector3(16.0, 0.0, 10.0)
	assert_eq(CombatStanceRules.clamp_chase_destination(CombatStance.DEFEND, anchor, edge), edge)
	var nan_result: Vector3 = CombatStanceRules.clamp_chase_destination(CombatStance.DEFEND, anchor, Vector3(NAN, 0.0, 0.0))
	assert_true(is_nan(nan_result.x), "non-finite target passes through")


func test_should_return_to_anchor() -> void:
	var anchor := Vector3(5.0, 0.0, 5.0)
	assert_true(CombatStanceRules.should_return_to_anchor(CombatStance.DEFEND, Vector3(6.0, 0.0, 5.0), anchor))
	assert_false(CombatStanceRules.should_return_to_anchor(CombatStance.DEFEND, Vector3(5.35, 0.0, 5.0), anchor), "within arrival distance")
	assert_true(CombatStanceRules.should_return_to_anchor(CombatStance.DEFEND, Vector3(5.36, 0.0, 5.0), anchor), "just beyond arrival distance")
	assert_false(CombatStanceRules.should_return_to_anchor(CombatStance.DEFEND, Vector3(5.0, 30.0, 5.0), anchor), "height ignored")
	assert_true(CombatStanceRules.should_return_to_anchor(CombatStance.DEFEND, Vector3(5.0, 30.0, 6.0), anchor), "height ignored")
	assert_false(CombatStanceRules.should_return_to_anchor(CombatStance.AGGRESSIVE, Vector3(50.0, 0.0, 0.0), anchor))
	assert_false(CombatStanceRules.should_return_to_anchor(CombatStance.PATROL, Vector3(50.0, 0.0, 0.0), anchor))
	assert_false(CombatStanceRules.should_return_to_anchor(&"bogus", Vector3(50.0, 0.0, 0.0), anchor))
	assert_false(CombatStanceRules.should_return_to_anchor(CombatStance.DEFEND, Vector3(NAN, 0.0, 0.0), anchor))
	assert_false(CombatStanceRules.should_return_to_anchor(CombatStance.DEFEND, Vector3(6.0, 0.0, 5.0), anchor, -1.0))
	assert_true(CombatStanceRules.should_return_to_anchor(CombatStance.DEFEND, Vector3(7.0, 0.0, 5.0), anchor, 1.5))
	assert_false(CombatStanceRules.should_return_to_anchor(CombatStance.DEFEND, Vector3(6.4, 0.0, 5.0), anchor, 1.5))


func test_next_patrol_point_wrapping_and_empty() -> void:
	var empty: Array[Vector3] = []
	var none: Dictionary = CombatStanceRules.next_patrol_point(empty, 0)
	assert_eq(none["index"], -1)
	assert_eq(none["position"], Vector3.ZERO)
	var points: Array[Vector3] = [Vector3(1.0, 0.0, 0.0), Vector3(2.0, 0.0, 0.0), Vector3(3.0, 0.0, 0.0)]
	var next: Dictionary = CombatStanceRules.next_patrol_point(points, 0)
	assert_eq(next["index"], 1)
	assert_eq(next["position"], points[1])
	next = CombatStanceRules.next_patrol_point(points, 1)
	assert_eq(next["index"], 2)
	assert_eq(next["position"], points[2])
	next = CombatStanceRules.next_patrol_point(points, 2)
	assert_eq(next["index"], 0, "wraps back to the first waypoint")
	assert_eq(next["position"], points[0])
	# Invalid indices wrap safely via posmod: -1 -> 0, -2 -> 2, 3 -> 1, 7 -> 2.
	assert_eq(CombatStanceRules.next_patrol_point(points, -1)["index"], 0)
	assert_eq(CombatStanceRules.next_patrol_point(points, -2)["index"], 2)
	assert_eq(CombatStanceRules.next_patrol_point(points, 3)["index"], 1)
	assert_eq(CombatStanceRules.next_patrol_point(points, 7)["index"], 2)
	# Single-point route always returns point 0.
	var single: Array[Vector3] = [Vector3(4.0, 0.0, 0.0)]
	var single_next: Dictionary = CombatStanceRules.next_patrol_point(single, 0)
	assert_eq(single_next["index"], 0)
	assert_eq(single_next["position"], single[0])
	# Non-finite waypoints are skipped; all-non-finite yields the empty result.
	var poisoned: Array[Vector3] = [Vector3(1.0, 0.0, 0.0), Vector3(NAN, 0.0, 0.0), Vector3.ZERO]
	var skip: Dictionary = CombatStanceRules.next_patrol_point(poisoned, 0)
	assert_eq(skip["index"], 2)
	assert_eq(skip["position"], Vector3.ZERO)
	var all_bad: Array[Vector3] = [Vector3(NAN, 0.0, 0.0), Vector3(INF, 0.0, 0.0)]
	var bad_result: Dictionary = CombatStanceRules.next_patrol_point(all_bad, 0)
	assert_eq(bad_result["index"], -1)
	assert_eq(bad_result["position"], Vector3.ZERO)


func test_controller_register_unregister_and_clear() -> void:
	var controller: StanceController = _new_controller()
	assert_false(controller.has_unit(1))
	assert_true(controller.register_unit(1))
	assert_true(controller.has_unit(1))
	assert_eq(controller.get_stance(1), CombatStance.DEFAULT_STANCE)
	assert_eq(controller.get_patrol_index(1), -1, "no route registered")
	assert_false(controller.register_unit(1), "duplicate registration rejected")
	assert_false(controller.register_unit(0), "zero id rejected")
	assert_false(controller.register_unit(-4), "negative id rejected")
	assert_false(controller.register_unit(2, &"bogus"), "invalid stance rejected")
	assert_false(controller.register_unit(2, CombatStance.DEFEND, Vector3(NAN, 0.0, 0.0)), "non-finite anchor rejected")
	assert_false(controller.has_unit(2))
	assert_true(controller.register_unit(2, CombatStance.DEFEND, Vector3(4.0, 0.0, 0.0)))
	assert_eq(controller.get_stance(2), CombatStance.DEFEND)
	assert_true(controller.register_unit(3, CombatStance.PATROL))
	assert_eq(controller.get_stance(3), CombatStance.PATROL)
	controller.unregister_unit(1)
	assert_false(controller.has_unit(1))
	assert_eq(controller.get_stance(1), &"")
	assert_eq(controller.get_patrol_index(1), -1)
	assert_eq(controller.get_forced_target(1), 0)
	assert_eq(controller.get_patrol_points(1).size(), 0)
	assert_eq(controller.advance_patrol(1), Vector3.INF)
	controller.unregister_unit(999)  # no-op
	controller.clear()
	assert_false(controller.has_unit(2))
	assert_false(controller.has_unit(3))
	assert_eq(controller.get_stance(2), &"")


func test_controller_set_and_cycle_stance() -> void:
	var controller: StanceController = _new_controller()
	controller.register_unit(1, CombatStance.AGGRESSIVE, Vector3(1.0, 0.0, 1.0))
	assert_false(controller.set_stance(99, CombatStance.DEFEND), "unregistered rejected")
	assert_false(controller.set_stance(1, &"bogus"), "invalid stance rejected")
	assert_false(controller.set_stance(1, CombatStance.DEFEND, Vector3(NAN, 0.0, 0.0)), "non-finite anchor rejected")
	assert_eq(controller.get_stance(1), CombatStance.AGGRESSIVE)
	# DEFEND without anchor keeps the existing anchor.
	assert_true(controller.set_stance(1, CombatStance.DEFEND))
	assert_eq(controller.get_stance(1), CombatStance.DEFEND)
	var decision: Dictionary = controller.decide(1, Vector3(10.0, 0.0, 10.0), _none())
	assert_eq(decision["mode"], StanceController.MODE_RETURN)
	_assert_vec_almost(decision["move_destination"], Vector3(1.0, 0.0, 1.0), "kept existing anchor")
	# DEFEND with anchor captures the supplied anchor.
	assert_true(controller.set_stance(1, CombatStance.DEFEND, Vector3(20.0, 0.0, 20.0)))
	decision = controller.decide(1, Vector3(10.0, 0.0, 10.0), _none())
	_assert_vec_almost(decision["move_destination"], Vector3(20.0, 0.0, 20.0), "captured new anchor")
	# AGGRESSIVE ignores the anchor payload.
	assert_true(controller.set_stance(1, CombatStance.AGGRESSIVE, Vector3(50.0, 0.0, 50.0)))
	assert_eq(controller.get_stance(1), CombatStance.AGGRESSIVE)
	assert_eq(controller.cycle_stance(99), &"", "unregistered cycle returns empty")
	assert_eq(controller.cycle_stance(1, Vector3(7.0, 0.0, 7.0)), CombatStance.DEFEND)
	assert_eq(controller.get_stance(1), CombatStance.DEFEND)
	assert_eq(controller.cycle_stance(1), CombatStance.PATROL)
	assert_eq(controller.cycle_stance(1), CombatStance.AGGRESSIVE)
	assert_eq(controller.cycle_stance(1), CombatStance.DEFEND, "cycles back around to defend")
	decision = controller.decide(1, Vector3(30.0, 0.0, 30.0), _none())
	_assert_vec_almost(decision["move_destination"], Vector3(7.0, 0.0, 7.0), "anchor captured while cycling")
	# Invalid anchor payload fails the cycle and leaves stance and anchor unchanged.
	assert_eq(controller.cycle_stance(1, Vector3(INF, 0.0, 0.0)), &"")
	assert_eq(controller.get_stance(1), CombatStance.DEFEND)
	decision = controller.decide(1, Vector3(30.0, 0.0, 30.0), _none())
	_assert_vec_almost(decision["move_destination"], Vector3(7.0, 0.0, 7.0), "failed cycle leaves anchor")


func test_controller_patrol_points_and_advance() -> void:
	var controller: StanceController = _new_controller()
	var points: Array[Vector3] = [Vector3(1.0, 0.0, 0.0), Vector3(2.0, 0.0, 0.0), Vector3(3.0, 0.0, 0.0)]
	assert_false(controller.set_patrol_points(1, points), "unregistered rejected")
	controller.register_unit(1, CombatStance.PATROL)
	var empty: Array[Vector3] = []
	assert_false(controller.set_patrol_points(1, empty), "empty rejected")
	var bad: Array[Vector3] = [Vector3(1.0, 0.0, 0.0), Vector3(NAN, 0.0, 0.0)]
	assert_false(controller.set_patrol_points(1, bad), "non-finite rejected")
	assert_eq(controller.get_patrol_index(1), -1, "rejected routes leave state untouched")
	assert_eq(controller.advance_patrol(1), Vector3.INF, "no route returns INF")
	assert_true(controller.set_patrol_points(1, points))
	assert_eq(controller.get_patrol_index(1), 0)
	# Returned route is a copy; mutating it does not affect controller state.
	var copy: Array[Vector3] = controller.get_patrol_points(1)
	assert_eq(copy.size(), 3)
	copy[0] = Vector3(99.0, 0.0, 0.0)
	assert_eq(controller.get_patrol_points(1)[0], points[0])
	# advance_patrol returns the next point and wraps the index.
	assert_eq(controller.advance_patrol(1), points[1])
	assert_eq(controller.get_patrol_index(1), 1)
	assert_eq(controller.advance_patrol(1), points[2])
	assert_eq(controller.get_patrol_index(1), 2)
	assert_eq(controller.advance_patrol(1), points[0])
	assert_eq(controller.get_patrol_index(1), 0)
	# Failed route replacement is atomic; a valid one resets the index.
	assert_eq(controller.advance_patrol(1), points[1])
	var bad_again: Array[Vector3] = [Vector3(INF, 0.0, 0.0)]
	assert_false(controller.set_patrol_points(1, bad_again))
	assert_eq(controller.get_patrol_index(1), 1, "failed set keeps old index")
	assert_eq(controller.get_patrol_points(1).size(), 3, "failed set keeps old route")
	var replacement: Array[Vector3] = [Vector3(8.0, 0.0, 0.0), Vector3(9.0, 0.0, 0.0)]
	assert_true(controller.set_patrol_points(1, replacement))
	assert_eq(controller.get_patrol_index(1), 0, "new route resets index")
	assert_eq(controller.advance_patrol(1), replacement[1])
	assert_eq(controller.advance_patrol(99), Vector3.INF, "unregistered returns INF")


func test_controller_notify_attacked_and_clear_retaliation() -> void:
	var controller: StanceController = _new_controller()
	controller.register_unit(1, CombatStance.AGGRESSIVE)
	controller.register_unit(2, CombatStance.DEFEND, Vector3.ZERO)
	assert_eq(controller.notify_attacked(99, 2), 0, "unregistered victim")
	assert_eq(controller.notify_attacked(1, 0), 0, "invalid attacker")
	assert_eq(controller.notify_attacked(1, -5), 0)
	assert_eq(controller.notify_attacked(1, 1), 0, "self attack rejected")
	assert_eq(controller.get_forced_target(1), 0)
	assert_eq(controller.notify_attacked(1, 2), 2)
	assert_eq(controller.get_forced_target(1), 2)
	assert_eq(controller.notify_attacked(1, 3), 3, "latest attacker replaces previous")
	assert_eq(controller.notify_attacked(1, 0), 0, "invalid attacker keeps existing target")
	assert_eq(controller.get_forced_target(1), 3)
	# Mismatched target id does not clear; matching id or 0 clears.
	controller.clear_retaliation(1, 2)
	assert_eq(controller.get_forced_target(1), 3)
	controller.clear_retaliation(1, 3)
	assert_eq(controller.get_forced_target(1), 0)
	controller.notify_attacked(1, 5)
	controller.clear_retaliation(1)
	assert_eq(controller.get_forced_target(1), 0, "target_id 0 clears always")
	controller.clear_retaliation(77)  # unregistered no-op
	controller.notify_attacked(2, 1)
	controller.unregister_unit(2)
	assert_eq(controller.get_forced_target(2), 0)
	# set_stance clears the forced target for aggressive/patrol and on any change.
	controller.register_unit(3, CombatStance.DEFEND, Vector3.ZERO)
	controller.notify_attacked(3, 2)
	assert_eq(controller.get_forced_target(3), 2)
	assert_true(controller.set_stance(3, CombatStance.DEFEND))
	assert_eq(controller.get_forced_target(3), 2, "identical defend stance keeps forced target")
	assert_true(controller.set_stance(3, CombatStance.DEFEND, Vector3.ZERO))
	assert_eq(controller.get_forced_target(3), 2, "identical anchor keeps forced target")
	assert_true(controller.set_stance(3, CombatStance.DEFEND, Vector3(5.0, 0.0, 0.0)))
	assert_eq(controller.get_forced_target(3), 0, "anchor change clears forced target")
	controller.notify_attacked(3, 2)
	assert_true(controller.set_stance(3, CombatStance.PATROL))
	assert_eq(controller.get_forced_target(3), 0, "switching to patrol clears")
	controller.notify_attacked(1, 2)
	assert_true(controller.set_stance(1, CombatStance.AGGRESSIVE))
	assert_eq(controller.get_forced_target(1), 0, "re-setting aggressive clears")
	controller.notify_attacked(1, 2)
	assert_eq(controller.cycle_stance(1, Vector3(3.0, 0.0, 0.0)), CombatStance.DEFEND)
	assert_eq(controller.get_forced_target(1), 0, "cycle to defend clears stale target")


func test_controller_decide_aggressive() -> void:
	var controller: StanceController = _new_controller()
	controller.register_unit(1, CombatStance.AGGRESSIVE, Vector3(50.0, 0.0, 50.0))
	# No enemies: aggressive holds in place and ignores its anchor.
	var idle_decision: Dictionary = controller.decide(1, Vector3.ZERO, _none())
	_assert_decision(idle_decision, StanceController.MODE_HOLD, 0, false, Vector3.ZERO, -1)
	# Picks the nearest valid hostile; ignores dead, friendly, self, invalid and far entries.
	var candidates: Array[Dictionary] = [
		_cand(10, Vector3(5.0, 0.0, 0.0)),
		_cand(11, Vector3(2.0, 0.0, 0.0)),
		_cand(12, Vector3(0.5, 0.0, 0.0), true, false),
		_cand(1, Vector3(0.2, 0.0, 0.0)),  # the unit itself must never be targeted
		_cand(13, Vector3(0.1, 0.0, 0.0), false, true),
		_cand(14, Vector3(12.0, 0.0, 0.0)),  # outside default aggro radius 8
		{"garbage": true},
	]
	var decision: Dictionary = controller.decide(1, Vector3.ZERO, candidates)
	_assert_decision(decision, StanceController.MODE_ENGAGE, 11, true, Vector3(2.0, 0.0, 0.0), -1)
	assert_eq(candidates.size(), 7, "decide never mutates the candidate list")
	# Aggressive ignores the leash parameter entirely.
	decision = controller.decide(1, Vector3.ZERO, candidates, 8.0, 1.0)
	_assert_decision(decision, StanceController.MODE_ENGAGE, 11, true, Vector3(2.0, 0.0, 0.0), -1)
	# Larger aggro radius reaches the distant enemy 14 (12m away).
	var far_only: Array[Dictionary] = [_cand(14, Vector3(12.0, 0.0, 0.0))]
	_assert_decision(controller.decide(1, Vector3.ZERO, far_only), StanceController.MODE_HOLD, 0, false, Vector3.ZERO, -1)
	_assert_decision(controller.decide(1, Vector3.ZERO, far_only, 12.0), StanceController.MODE_ENGAGE, 14, true, Vector3(12.0, 0.0, 0.0), -1)
	# Self-only hostile list holds.
	var self_only: Array[Dictionary] = [_cand(1, Vector3(1.0, 0.0, 0.0))]
	_assert_decision(controller.decide(1, Vector3.ZERO, self_only), StanceController.MODE_HOLD, 0, false, Vector3.ZERO, -1)


func test_controller_decide_defend() -> void:
	var controller: StanceController = _new_controller()
	var anchor := Vector3(10.0, 0.0, 0.0)
	controller.register_unit(1, CombatStance.DEFEND, anchor)
	# At the anchor with no enemies: hold.
	_assert_decision(controller.decide(1, anchor, _none()), StanceController.MODE_HOLD, 0, false, Vector3.ZERO, -1)
	# Slightly off anchor (within 0.35m arrival): still hold.
	_assert_decision(controller.decide(1, anchor + Vector3(0.2, 0.0, 0.0), _none()), StanceController.MODE_HOLD, 0, false, Vector3.ZERO, -1)
	# Beyond arrival distance with no enemies: return to anchor.
	_assert_decision(controller.decide(1, anchor + Vector3(3.5, 0.0, 0.0), _none()), StanceController.MODE_RETURN, 0, true, anchor, -1)
	# Enemy within aggro of anchor but 7m away: engaged, chase clamped to default 6m leash.
	var enemy_far: Array[Dictionary] = [_cand(20, Vector3(17.0, 0.0, 0.0))]
	_assert_decision(controller.decide(1, anchor, enemy_far), StanceController.MODE_ENGAGE, 20, true, Vector3(16.0, 0.0, 0.0), -1)
	# Custom leash of 3m clamps tighter; Y of the target is preserved.
	var enemy_south: Array[Dictionary] = [_cand(21, Vector3(10.0, 1.5, 5.0))]
	_assert_vec_almost(controller.decide(1, anchor, enemy_south, 8.0, 3.0)["move_destination"], Vector3(10.0, 1.5, 3.0), "defend clamp 3m south")
	# Enemy inside the leash is chased directly.
	var enemy_near: Array[Dictionary] = [_cand(22, Vector3(12.0, 0.0, 0.0))]
	_assert_decision(controller.decide(1, anchor, enemy_near), StanceController.MODE_ENGAGE, 22, true, Vector3(12.0, 0.0, 0.0), -1)
	# Enemy just outside aggro of the anchor (8.5m): not acquired, unit returns.
	var out_of_aggro: Array[Dictionary] = [_cand(23, Vector3(18.5, 0.0, 0.0))]
	_assert_decision(controller.decide(1, anchor + Vector3(1.0, 0.0, 0.0), out_of_aggro), StanceController.MODE_RETURN, 0, true, anchor, -1)
	# Unit wandered far from its post; enemy next to the unit but outside anchor aggro is ignored.
	_assert_decision(
		controller.decide(1, Vector3(23.0, 0.0, 0.0), [_cand(24, Vector3(24.0, 0.0, 0.0))]),
		StanceController.MODE_RETURN, 0, true, anchor, -1
	)
	# Same enemy list is acquired by an aggressive unit at the same spot for comparison.
	controller.register_unit(2, CombatStance.AGGRESSIVE)
	_assert_decision(
		controller.decide(2, Vector3(23.0, 0.0, 0.0), [_cand(24, Vector3(24.0, 0.0, 0.0))]),
		StanceController.MODE_ENGAGE, 24, true, Vector3(24.0, 0.0, 0.0), -1
	)


func test_controller_decide_patrol() -> void:
	var controller: StanceController = _new_controller()
	controller.register_unit(1, CombatStance.PATROL)
	# Patrol without a route holds.
	_assert_decision(controller.decide(1, Vector3.ZERO, _none()), StanceController.MODE_HOLD, 0, false, Vector3.ZERO, -1)
	var points: Array[Vector3] = [Vector3(5.0, 0.0, 0.0), Vector3(10.0, 0.0, 0.0), Vector3(15.0, 0.0, 0.0)]
	assert_true(controller.set_patrol_points(1, points))
	# No enemies: walks to the current waypoint; decide never advances the index.
	_assert_decision(controller.decide(1, Vector3(5.0, 0.0, 0.0), _none()), StanceController.MODE_PATROL, 0, true, points[0], 0)
	_assert_decision(controller.decide(1, Vector3(5.1, 0.0, 0.0), _none()), StanceController.MODE_PATROL, 0, true, points[0], 0)
	assert_eq(controller.get_patrol_index(1), 0, "decide must not advance the patrol index")
	assert_eq(controller.advance_patrol(1), points[1])
	_assert_decision(controller.decide(1, points[1], _none()), StanceController.MODE_PATROL, 0, true, points[1], 1)
	# Threat within aggro of the unit interrupts patrol -> engage; route progress is unchanged.
	var threat: Array[Dictionary] = [_cand(30, Vector3(14.0, 0.0, 0.0))]
	_assert_decision(controller.decide(1, points[1], threat), StanceController.MODE_ENGAGE, 30, true, Vector3(14.0, 0.0, 0.0), 1)
	assert_eq(controller.get_patrol_index(1), 1, "engaging keeps the patrol index")
	# Patrol chase leash (default 10m) is measured from the current waypoint (10,0,0).
	# Unit at (14,0,0), enemy at (22,0,0): 8m from unit (acquired), 12m from waypoint -> clamped to 10m.
	var far_threat: Array[Dictionary] = [_cand(31, Vector3(22.0, 0.0, 0.0))]
	_assert_decision(controller.decide(1, Vector3(14.0, 0.0, 0.0), far_threat), StanceController.MODE_ENGAGE, 31, true, Vector3(20.0, 0.0, 0.0), 1)
	# Custom leash of 4m clamps to the waypoint.
	_assert_vec_almost(controller.decide(1, Vector3(14.0, 0.0, 0.0), far_threat, 8.0, 4.0)["move_destination"], Vector3(14.0, 0.0, 0.0), "patrol clamp 4m around waypoint")
	# Threat beyond aggro of the unit is ignored and patrol resumes to the waypoint.
	var distant_threat: Array[Dictionary] = [_cand(32, Vector3(25.0, 0.0, 0.0))]
	_assert_decision(controller.decide(1, points[1], distant_threat), StanceController.MODE_PATROL, 0, true, points[1], 1)
	# Wrapping advance returns to the first waypoint.
	assert_eq(controller.advance_patrol(1), points[2])
	assert_eq(controller.advance_patrol(1), points[0])
	assert_eq(controller.get_patrol_index(1), 0)
	_assert_decision(controller.decide(1, points[0], _none()), StanceController.MODE_PATROL, 0, true, points[0], 0)


func test_controller_decide_forced_retaliation() -> void:
	var controller: StanceController = _new_controller()
	controller.register_unit(1, CombatStance.AGGRESSIVE)
	var candidates: Array[Dictionary] = [
		_cand(10, Vector3(3.0, 0.0, 0.0)),
		_cand(11, Vector3(7.0, 0.0, 0.0)),
	]
	# Forced attacker 11 overrides the nearer acquired target 10.
	assert_eq(controller.notify_attacked(1, 11), 11)
	_assert_decision(controller.decide(1, Vector3.ZERO, candidates), StanceController.MODE_RETALIATE, 11, true, Vector3(7.0, 0.0, 0.0), -1)
	assert_eq(controller.get_forced_target(1), 11, "live forced target stays stored")
	# Forced target dies -> forced cleared, falls back to nearest acquired target 10.
	var dead_attacker: Array[Dictionary] = [_cand(10, Vector3(3.0, 0.0, 0.0)), _cand(11, Vector3(7.0, 0.0, 0.0), false, true)]
	_assert_decision(controller.decide(1, Vector3.ZERO, dead_attacker), StanceController.MODE_ENGAGE, 10, true, Vector3(3.0, 0.0, 0.0), -1)
	assert_eq(controller.get_forced_target(1), 0, "dead forced target is cleared")
	# Forced target turned friendly -> cleared.
	controller.notify_attacked(1, 11)
	var friendly_attacker: Array[Dictionary] = [_cand(10, Vector3(3.0, 0.0, 0.0)), _cand(11, Vector3(7.0, 0.0, 0.0), true, false)]
	_assert_decision(controller.decide(1, Vector3.ZERO, friendly_attacker), StanceController.MODE_ENGAGE, 10, true, Vector3(3.0, 0.0, 0.0), -1)
	assert_eq(controller.get_forced_target(1), 0, "non-hostile forced target is cleared")
	# Forced target vanished from candidates -> cleared, no enemies -> hold.
	controller.notify_attacked(1, 11)
	_assert_decision(controller.decide(1, Vector3.ZERO, _none()), StanceController.MODE_HOLD, 0, false, Vector3.ZERO, -1)
	assert_eq(controller.get_forced_target(1), 0, "missing forced target is cleared")
	# Forced self-target is ignored and cleared.
	controller.notify_attacked(1, 1)
	assert_eq(controller.get_forced_target(1), 0, "self attacker rejected at notify")
	controller.register_unit(2, CombatStance.DEFEND, Vector3(10.0, 0.0, 0.0))
	# Defend retaliates against a distant attacker beyond aggro, chasing only to its 6m leash.
	controller.notify_attacked(2, 40)
	var far_attacker: Array[Dictionary] = [_cand(40, Vector3(25.0, 0.0, 0.0))]
	_assert_decision(controller.decide(2, Vector3(10.0, 0.0, 0.0), far_attacker), StanceController.MODE_RETALIATE, 40, true, Vector3(16.0, 0.0, 0.0), -1)
	assert_eq(controller.get_forced_target(2), 40, "leashed retaliation keeps the forced target")
	# Patrol retaliates too, leashing the chase around the current waypoint (15,0,0).
	controller.register_unit(3, CombatStance.PATROL)
	var route: Array[Vector3] = [Vector3(15.0, 0.0, 0.0), Vector3(20.0, 0.0, 0.0)]
	assert_true(controller.set_patrol_points(3, route))
	controller.notify_attacked(3, 41)
	var behind_attacker: Array[Dictionary] = [_cand(41, Vector3(2.0, 0.0, 0.0))]
	_assert_decision(controller.decide(3, Vector3(15.0, 0.0, 0.0), behind_attacker), StanceController.MODE_RETALIATE, 41, true, Vector3(5.0, 0.0, 0.0), 0)
	# Once the attacker dies the patroller resumes its route.
	var dead_behind: Array[Dictionary] = [_cand(41, Vector3(2.0, 0.0, 0.0), false, true)]
	_assert_decision(controller.decide(3, Vector3(15.0, 0.0, 0.0), dead_behind), StanceController.MODE_PATROL, 0, true, route[0], 0)
	assert_eq(controller.get_forced_target(3), 0)


func test_controller_decide_invalid_inputs_return_idle() -> void:
	var controller: StanceController = _new_controller()
	controller.register_unit(1, CombatStance.PATROL)
	var route: Array[Vector3] = [Vector3(4.0, 0.0, 0.0)]
	assert_true(controller.set_patrol_points(1, route))
	var enemy: Array[Dictionary] = [_cand(2, Vector3(1.0, 0.0, 0.0))]
	# Unregistered unit.
	_assert_decision(controller.decide(99, Vector3.ZERO, enemy), StanceController.MODE_IDLE, 0, false, Vector3.ZERO, -1)
	# Non-finite unit position.
	_assert_decision(controller.decide(1, Vector3(NAN, 0.0, 0.0), enemy), StanceController.MODE_IDLE, 0, false, Vector3.ZERO, -1)
	_assert_decision(controller.decide(1, Vector3(INF, 0.0, 0.0), enemy), StanceController.MODE_IDLE, 0, false, Vector3.ZERO, -1)
	# Invalid aggro radius.
	_assert_decision(controller.decide(1, Vector3.ZERO, enemy, 0.0), StanceController.MODE_IDLE, 0, false, Vector3.ZERO, -1)
	_assert_decision(controller.decide(1, Vector3.ZERO, enemy, -2.0), StanceController.MODE_IDLE, 0, false, Vector3.ZERO, -1)
	_assert_decision(controller.decide(1, Vector3.ZERO, enemy, NAN), StanceController.MODE_IDLE, 0, false, Vector3.ZERO, -1)
	_assert_decision(controller.decide(1, Vector3.ZERO, enemy, INF), StanceController.MODE_IDLE, 0, false, Vector3.ZERO, -1)
	# Invalid leash radius.
	_assert_decision(controller.decide(1, Vector3.ZERO, enemy, 8.0, NAN), StanceController.MODE_IDLE, 0, false, Vector3.ZERO, -1)
	_assert_decision(controller.decide(1, Vector3.ZERO, enemy, 8.0, INF), StanceController.MODE_IDLE, 0, false, Vector3.ZERO, -1)
	# Malformed candidates are skipped without failing the decision.
	var malformed: Array[Dictionary] = [
		{},
		{"id": "two", "position": Vector3.ONE, "alive": true, "hostile": true},
		{"id": 3, "position": "not a vector", "alive": true, "hostile": true},
		{"id": 4, "position": Vector3(NAN, 0.0, 0.0), "alive": true, "hostile": true},
		_cand(5, Vector3(1.0, 0.0, 0.0), false, true),
		_cand(6, Vector3(1.0, 0.0, 0.0), true, false),
	]
	_assert_decision(controller.decide(1, Vector3.ZERO, malformed), StanceController.MODE_PATROL, 0, true, route[0], 0)
	# Negative leash falls back to the patrol default (10m), so the unit still engages.
	_assert_decision(controller.decide(1, Vector3.ZERO, enemy, 8.0, -1.0), StanceController.MODE_ENGAGE, 2, true, Vector3(1.0, 0.0, 0.0), 0)
	# After unregistering, the same call turns idle.
	controller.unregister_unit(1)
	_assert_decision(controller.decide(1, Vector3.ZERO, enemy), StanceController.MODE_IDLE, 0, false, Vector3.ZERO, -1)


func _assert_decision(actual: Dictionary, mode: StringName, target_id: int, has_move: bool, destination: Vector3, patrol_index: int, message: String = "") -> void:
	assert_eq(actual.get("mode"), mode, "mode %s" % message)
	assert_eq(actual.get("target_id"), target_id, "target_id %s" % message)
	assert_eq(actual.get("has_move"), has_move, "has_move %s" % message)
	_assert_vec_almost(actual.get("move_destination", Vector3.INF), destination, "move_destination %s" % message)
	assert_eq(actual.get("patrol_index"), patrol_index, "patrol_index %s" % message)
	assert_eq(actual.size(), 5, "decision has exactly the documented keys")


func _new_controller() -> StanceController:
	var controller := StanceController.new()
	add_root_node(controller)
	return controller


func _none() -> Array[Dictionary]:
	var empty: Array[Dictionary] = []
	return empty


func _cand(id: int, position: Vector3, alive: bool = true, hostile: bool = true) -> Dictionary:
	return {"id": id, "position": position, "alive": alive, "hostile": hostile}


func _assert_vec_almost(actual: Vector3, expected: Vector3, message: String = "") -> void:
	assert_almost_eq(actual.x, expected.x, 0.0001, "%s (x)" % message)
	assert_almost_eq(actual.y, expected.y, 0.0001, "%s (y)" % message)
	assert_almost_eq(actual.z, expected.z, 0.0001, "%s (z)" % message)
