extends "res://tests/framework/test_case.gd"
## Unit tests for pure OrderRules: attack-move acquisition/leash/resume and rally rules.


func _candidate(
	entity_id: int, x: float, z: float, overrides: Dictionary = {}
) -> Dictionary:
	var candidate: Dictionary = {
		"entity_id": entity_id,
		"position": Vector3(x, 0.0, z),
		"hostile": true,
		"visible": true,
		"targetable": true,
		"alive": true,
	}
	for key: Variant in overrides.keys():
		candidate[key] = overrides[key]
	return candidate


func test_leash_defaults_and_helpers() -> void:
	assert_almost_eq(OrderRules.DEFAULT_ACQUISITION_RADIUS, 8.0)
	assert_almost_eq(OrderRules.DEFAULT_ARRIVAL_DISTANCE, 0.35)
	assert_almost_eq(OrderRules.get_leash_radius(8.0), 12.0, 0.001, "default leash = 1.5x radius")
	assert_almost_eq(OrderRules.get_leash_radius(8.0, 5.0), 5.0, 0.001, "explicit leash wins")
	assert_almost_eq(OrderRules.get_leash_radius(8.0, -1.0), 12.0, 0.001, "negative uses default")
	assert_almost_eq(OrderRules.get_leash_radius(8.0, 0.0), 12.0, 0.001, "zero uses default")
	assert_almost_eq(OrderRules.get_leash_radius(0.0), 0.0, 0.001, "invalid radius yields 0")
	assert_almost_eq(OrderRules.get_leash_radius(NAN), 0.0, 0.001, "NaN radius yields 0")
	assert_true(OrderRules.is_within_leash(Vector3.ZERO, Vector3(12.0, 0.0, 0.0), 8.0), "at leash boundary accepted")
	assert_false(OrderRules.is_within_leash(Vector3.ZERO, Vector3(12.1, 0.0, 0.0), 8.0), "beyond leash rejected")
	assert_true(OrderRules.is_within_leash(Vector3.ZERO, Vector3(4.0, 0.0, 0.0), 8.0, 5.0), "custom leash inside")
	assert_false(OrderRules.is_within_leash(Vector3.ZERO, Vector3(6.0, 0.0, 0.0), 8.0, 5.0), "custom leash outside")
	assert_false(OrderRules.is_within_leash(Vector3(NAN, 0.0, 0.0), Vector3.ZERO, 8.0), "non-finite anchor rejected")


func test_select_target_filters_and_tie_breaks() -> void:
	var unit: Vector3 = Vector3.ZERO
	var candidates: Array[Dictionary] = [
		_candidate(1, 1.0, 0.0, {"hostile": false}),
		_candidate(2, 1.0, 0.0, {"visible": false}),
		_candidate(3, 1.0, 0.0, {"targetable": false}),
		_candidate(4, 1.0, 0.0, {"alive": false}),
		_candidate(5, 8.5, 0.0),
		_candidate(6, 5.0, 0.0),
		_candidate(7, 0.0, 3.0),
		_candidate(8, 3.0, 0.0),
		{"entity_id": 9, "position": "bad", "hostile": true, "visible": true, "targetable": true},
		_candidate(10, 2.0, 0.0, {"position": Vector3(NAN, 0.0, 0.0)}),
	]
	assert_eq(OrderRules.select_attack_move_target(unit, candidates), 7, "nearest valid target, lower id on tie")
	var without_7: Array[Dictionary] = []
	for candidate: Dictionary in candidates:
		if int(candidate.get("entity_id", 0)) != 7:
			without_7.append(candidate)
	assert_eq(OrderRules.select_attack_move_target(unit, without_7), 8, "next nearest after exclusion")
	assert_eq(OrderRules.select_attack_move_target(unit, without_7, 8.0, 8), 6, "exclude_entity_id skips id 8")
	assert_eq(OrderRules.select_attack_move_target(unit, without_7, 2.0), 0, "outside acquisition radius returns 0")
	var edge: Array[Dictionary] = [_candidate(11, 8.0, 0.0)]
	assert_eq(OrderRules.select_attack_move_target(unit, edge, 8.0), 11, "exact radius boundary included")
	assert_eq(OrderRules.select_attack_move_target(Vector3(NAN, 0.0, 0.0), candidates), 0, "invalid unit position")
	assert_eq(OrderRules.select_attack_move_target(unit, candidates, 0.0), 0, "invalid radius")
	assert_eq(OrderRules.select_attack_move_target(unit, [] as Array[Dictionary]), 0, "empty candidates")
	var ally_only: Array[Dictionary] = [_candidate(12, 1.0, 0.0, {"hostile": false})]
	assert_eq(OrderRules.select_attack_move_target(unit, ally_only), 0, "allied units never acquired")
	var alive_omitted: Array[Dictionary] = [{"entity_id": 13, "position": Vector3(1.0, 0.0, 0.0), "hostile": true, "visible": true, "targetable": true}]
	assert_eq(OrderRules.select_attack_move_target(unit, alive_omitted), 13, "missing alive key defaults alive")


func test_decide_acquires_engages_and_moves_to_destination() -> void:
	var unit: Vector3 = Vector3.ZERO
	var destination: Vector3 = Vector3(20.0, 0.0, 0.0)
	var empty: Array[Dictionary] = []
	var move_decision: Dictionary = OrderRules.decide_attack_move(unit, destination, empty)
	assert_eq(move_decision.get("action"), &"move", "no targets -> move")
	assert_eq(move_decision.get("target_id"), 0)
	assert_eq(move_decision.get("destination"), destination, "destination preserved")
	assert_eq(move_decision.get("reason"), &"move_to_destination")
	var near: Array[Dictionary] = [_candidate(21, 5.0, 0.0)]
	var attack_decision: Dictionary = OrderRules.decide_attack_move(unit, destination, near)
	assert_eq(attack_decision.get("action"), &"attack", "visible hostile in radius -> attack")
	assert_eq(attack_decision.get("target_id"), 21)
	assert_eq(attack_decision.get("reason"), &"acquired")
	assert_eq(attack_decision.get("destination"), destination, "destination kept for resume")
	var hidden: Array[Dictionary] = [_candidate(22, 2.0, 0.0, {"visible": false})]
	assert_eq(OrderRules.decide_attack_move(unit, destination, hidden).get("action"), &"move", "invisible target ignored")
	var far: Array[Dictionary] = [_candidate(23, 10.0, 0.0)]
	assert_eq(OrderRules.decide_attack_move(unit, destination, far).get("action"), &"move", "target outside radius ignored")
	var ally: Array[Dictionary] = [_candidate(24, 2.0, 0.0, {"hostile": false})]
	assert_eq(OrderRules.decide_attack_move(unit, destination, ally).get("action"), &"move", "ally ignored")


func test_decide_keeps_target_within_leash_and_resumes_when_cleared() -> void:
	var unit: Vector3 = Vector3.ZERO
	var destination: Vector3 = Vector3(30.0, 0.0, 0.0)
	var closer: Array[Dictionary] = [_candidate(60, 1.0, 0.0)]
	var kept: Dictionary = OrderRules.decide_attack_move(
		unit, destination, closer, 50, Vector3(5.0, 0.0, 0.0), true, Vector3.ZERO
	)
	assert_eq(kept.get("action"), &"attack", "existing target kept within leash")
	assert_eq(kept.get("target_id"), 50, "current target not replaced by closer one")
	assert_eq(kept.get("reason"), &"current_target")
	var leashed_out: Dictionary = OrderRules.decide_attack_move(
		unit, destination, closer, 50, Vector3(13.0, 0.0, 0.0), true, Vector3.ZERO
	)
	assert_eq(leashed_out.get("action"), &"attack", "out-of-leash target drops, new candidate acquired")
	assert_eq(leashed_out.get("target_id"), 60, "new target acquired after leash break")
	assert_eq(leashed_out.get("reason"), &"acquired")
	var empty: Array[Dictionary] = []
	var resumed: Dictionary = OrderRules.decide_attack_move(
		unit, destination, empty, 50, Vector3(13.0, 0.0, 0.0), true, Vector3.ZERO
	)
	assert_eq(resumed.get("action"), &"move", "target cleared -> resume move")
	assert_eq(resumed.get("target_id"), 0)
	assert_eq(resumed.get("destination"), destination)
	assert_eq(resumed.get("reason"), &"resume_move", "reason distinguishes resume from fresh move")
	var custom_leash: Dictionary = OrderRules.decide_attack_move(
		unit, destination, empty, 50, Vector3(6.0, 0.0, 0.0), true, Vector3.ZERO, 8.0, 0.35, 5.0
	)
	assert_eq(custom_leash.get("action"), &"move", "custom leash of 5 drops target at 6")
	assert_eq(custom_leash.get("reason"), &"resume_move")
	var invalid_target: Dictionary = OrderRules.decide_attack_move(
		unit, destination, empty, 50, Vector3(1.0, 0.0, 0.0), false, Vector3.ZERO
	)
	assert_eq(invalid_target.get("action"), &"move", "invalid existing target dropped")
	assert_eq(invalid_target.get("reason"), &"resume_move")
	var fallback_anchor: Dictionary = OrderRules.decide_attack_move(
		Vector3(10.0, 0.0, 0.0), destination, empty, 50, Vector3(16.0, 0.0, 0.0), true, Vector3.INF
	)
	assert_eq(fallback_anchor.get("action"), &"attack", "INF anchor falls back to current unit position")
	assert_eq(fallback_anchor.get("target_id"), 50)
	var bad_target_pos: Dictionary = OrderRules.decide_attack_move(
		unit, destination, empty, 50, Vector3(NAN, 0.0, 0.0), true, Vector3.ZERO
	)
	assert_eq(bad_target_pos.get("action"), &"move", "non-finite target position drops target")
	var anchor_far: Dictionary = OrderRules.decide_attack_move(
		unit, destination, empty, 50, Vector3(8.0, 0.0, 0.0), true, Vector3(10.0, 0.0, 0.0), 8.0, 0.35, 1.0
	)
	assert_eq(anchor_far.get("action"), &"move", "leash is measured from acquire anchor, not unit")


func test_decide_arrived_and_invalid_inputs() -> void:
	var destination: Vector3 = Vector3(10.0, 0.0, 0.0)
	var empty: Array[Dictionary] = []
	var near: Array[Dictionary] = [_candidate(70, 10.5, 0.0)]
	var arrived: Dictionary = OrderRules.decide_attack_move(destination, destination, near)
	assert_eq(arrived.get("action"), &"arrived", "at destination -> arrived")
	assert_eq(arrived.get("target_id"), 0)
	assert_eq(arrived.get("reason"), &"arrived")
	var almost: Dictionary = OrderRules.decide_attack_move(Vector3(9.8, 0.0, 0.0), destination, empty)
	assert_eq(almost.get("action"), &"arrived", "within arrival distance -> arrived")
	var exact_arrival: Dictionary = OrderRules.decide_attack_move(
		Vector3(9.0, 0.0, 0.0), destination, empty, 0, Vector3.ZERO, false, Vector3.INF, 8.0, 1.0
	)
	assert_eq(exact_arrival.get("action"), &"arrived", "custom arrival distance boundary")
	var bad_unit: Dictionary = OrderRules.decide_attack_move(Vector3(NAN, 0.0, 0.0), destination, empty)
	assert_eq(bad_unit.get("action"), &"idle", "non-finite unit position invalid")
	assert_eq(bad_unit.get("reason"), &"invalid")
	assert_eq(OrderRules.decide_attack_move(Vector3.ZERO, Vector3(INF, 0.0, 0.0), empty).get("action"), &"idle")
	assert_eq(OrderRules.decide_attack_move(Vector3.ZERO, destination, empty, 0, Vector3.ZERO, false, Vector3.INF, 0.0).get("action"), &"idle", "zero radius invalid")
	assert_eq(OrderRules.decide_attack_move(Vector3.ZERO, destination, empty, 0, Vector3.ZERO, false, Vector3.INF, 8.0, -1.0).get("action"), &"idle", "negative arrival invalid")
	assert_eq(OrderRules.decide_attack_move(Vector3.ZERO, destination, empty, 0, Vector3.ZERO, false, Vector3.INF, NAN).get("action"), &"idle", "NaN radius invalid")


func test_rally_position_validation() -> void:
	var bounds: Rect2 = Rect2(-10.0, -10.0, 20.0, 20.0)
	assert_true(OrderRules.is_valid_rally_position(Vector3(0.0, 2.0, 0.0), bounds), "inside bounds valid")
	assert_true(OrderRules.is_valid_rally_position(Vector3(-9.9, 0.0, 9.9), bounds), "near edge valid")
	assert_false(OrderRules.is_valid_rally_position(Vector3(10.0, 0.0, 0.0), bounds), "exact max edge outside Rect2.has_point")
	assert_false(OrderRules.is_valid_rally_position(Vector3(10.5, 0.0, 0.0), bounds), "outside bounds rejected")
	assert_false(OrderRules.is_valid_rally_position(Vector3(0.0, NAN, 0.0), bounds), "non-finite position rejected")
	assert_false(OrderRules.is_valid_rally_position(Vector3(0.0, 0.0, 0.0), Rect2(0, 0, 0, 10)), "zero-width bounds invalid")
	assert_false(OrderRules.is_valid_rally_position(Vector3(0.0, 0.0, 0.0), Rect2(0, 0, -4, 10)), "negative bounds invalid")
	assert_true(OrderRules.is_valid_rally_position(Vector3(8.0, 0.0, 0.0), bounds, 1.5), "inside inset valid")
	assert_false(OrderRules.is_valid_rally_position(Vector3(8.7, 0.0, 0.0), bounds, 1.5), "outside inset rejected")
	assert_false(OrderRules.is_valid_rally_position(Vector3(9.0, 0.0, 0.0), bounds, 1.0), "exact inset edge rejected")
	assert_false(OrderRules.is_valid_rally_position(Vector3(0.0, 0.0, 0.0), bounds, -1.0), "negative inset rejected")
	assert_false(OrderRules.is_valid_rally_position(Vector3(0.0, 0.0, 0.0), bounds, NAN), "NaN inset rejected")
	assert_false(OrderRules.is_valid_rally_position(Vector3(0.0, 0.0, 0.0), bounds, 25.0), "inset larger than bounds rejected")


func test_rally_slots_reuse_formation_rules_and_clamp() -> void:
	var bounds: Rect2 = Rect2(-10.0, -10.0, 20.0, 20.0)
	var rally: Vector3 = Vector3(0.0, 1.5, 0.0)
	for formation: StringName in FormationRules.FORMATIONS:
		var expected: Array[Vector3] = FormationRules.compute_slots(formation, 5, Vector3.FORWARD)
		var slots: Array[Vector3] = OrderRules.get_rally_slots(rally, 5, bounds, formation)
		assert_eq(slots.size(), 5, "%s produces 5 slots" % formation)
		for index: int in range(expected.size()):
			assert_almost_eq(slots[index].x, rally.x + expected[index].x, 0.001, "%s slot %d matches FormationRules" % [formation, index])
			assert_almost_eq(slots[index].z, rally.z + expected[index].z, 0.001, "%s slot %d z matches" % [formation, index])
			assert_almost_eq(slots[index].y, rally.y, 0.001, "rally Y preserved")
	var unknown: Array[Vector3] = OrderRules.get_rally_slots(rally, 4, bounds, &"bogus")
	var line: Array[Vector3] = OrderRules.get_rally_slots(rally, 4, bounds, &"line")
	assert_eq(unknown, line, "unknown formation normalizes like FormationRules")
	var rotated: Array[Vector3] = OrderRules.get_rally_slots(
		rally, 3, bounds, &"wedge", Vector3(1.0, 0.0, 0.0), 2.0
	)
	var rotated_expected: Array[Vector3] = FormationRules.compute_slots(&"wedge", 3, Vector3(1.0, 0.0, 0.0), 2.0)
	for index: int in range(rotated.size()):
		assert_almost_eq(rotated[index].x, rally.x + rotated_expected[index].x, 0.001)
		assert_almost_eq(rotated[index].z, rally.z + rotated_expected[index].z, 0.001)
	# Slots near the map edge are clamped inside the inset bounds.
	var edge_rally: Vector3 = Vector3(8.5, 0.0, 8.5)
	var clamped: Array[Vector3] = OrderRules.get_rally_slots(edge_rally, 6, bounds, &"line", Vector3.FORWARD, 2.0, 1.0)
	assert_eq(clamped.size(), 6)
	for slot: Vector3 in clamped:
		assert_true(slot.x <= 9.0 + 0.0001 and slot.x >= -9.0 - 0.0001, "slot x clamped to inset bounds")
		assert_true(slot.z <= 9.0 + 0.0001 and slot.z >= -9.0 - 0.0001, "slot z clamped to inset bounds")
	assert_almost_eq(clamped[0].x, 3.5, 0.001, "in-bounds slot keeps formation offset")
	assert_almost_eq(clamped[5].x, 9.0, 0.001, "slot beyond right inset edge clamps to edge")
	assert_almost_eq(clamped[4].x, 9.0, 0.001, "multiple overflow slots clamp to edge")
	assert_eq(OrderRules.get_rally_slots(rally, 0, bounds), [] as Array[Vector3], "zero count returns empty")
	assert_eq(OrderRules.get_rally_slots(rally, -2, bounds), [] as Array[Vector3], "negative count returns empty")
	assert_eq(OrderRules.get_rally_slots(Vector3(50.0, 0.0, 0.0), 3, bounds), [] as Array[Vector3], "rally outside bounds returns empty")
	assert_eq(OrderRules.get_rally_slots(rally, 3, Rect2()), [] as Array[Vector3], "invalid bounds returns empty")
	assert_eq(OrderRules.get_rally_slots(rally, 3, bounds, &"line", Vector3.FORWARD, -1.0, 50.0), [] as Array[Vector3], "over-inset returns empty")
	assert_eq(OrderRules.get_rally_slots(rally, 4, bounds), OrderRules.get_rally_slots(rally, 4, bounds), "slots deterministic")


func test_is_at_rally() -> void:
	var rally: Vector3 = Vector3(5.0, 0.0, -3.0)
	assert_true(OrderRules.is_at_rally(rally, rally), "same position reached")
	assert_true(OrderRules.is_at_rally(Vector3(5.2, 0.0, -3.0), rally), "within default arrival distance")
	assert_false(OrderRules.is_at_rally(Vector3(5.5, 0.0, -3.0), rally), "outside default arrival distance")
	assert_true(OrderRules.is_at_rally(Vector3(5.5, 0.0, -3.0), rally, 0.5), "custom arrival distance")
	assert_false(OrderRules.is_at_rally(Vector3(NAN, 0.0, 0.0), rally), "non-finite unit rejected")
	assert_false(OrderRules.is_at_rally(rally, rally, -1.0), "negative arrival rejected")
	assert_false(OrderRules.is_at_rally(rally, rally, NAN), "NaN arrival rejected")
