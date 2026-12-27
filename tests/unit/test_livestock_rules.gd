extends "res://tests/framework/test_case.gd"
## Unit tests for the pure livestock ownership and carrying rules.

func test_constants_match_contract() -> void:
	assert_almost_eq(LivestockRules.CLAIM_RADIUS, 9.0, 0.0001)
	assert_almost_eq(LivestockRules.CLAIM_HYSTERESIS, 1.25, 0.0001)
	assert_almost_eq(LivestockRules.OWNERSHIP_TICK_INTERVAL, 0.5, 0.0001)
	assert_almost_eq(LivestockRules.CARRY_SPEED_MULTIPLIER, 0.8, 0.0001)
	assert_almost_eq(LivestockRules.CARRY_PICKUP_DISTANCE, 1.35, 0.0001)
	assert_almost_eq(LivestockRules.CARRY_DROP_DISTANCE, 1.05, 0.0001)
	assert_almost_eq(LivestockRules.CARRY_DROP_ARRIVAL_DISTANCE, 0.6, 0.0001)
	assert_eq(LivestockRules.get_carry_visual_offset(), Vector3(0.0, 1.02, -0.12))
	assert_almost_eq(LivestockRules.get_carry_speed_multiplier(true), 0.8, 0.0001)
	assert_almost_eq(LivestockRules.get_carry_speed_multiplier(false), 1.0, 0.0001)


func test_choose_owner_claims_nearest_player() -> void:
	assert_eq(LivestockRules.choose_owner(0, {1: 6.0, 2: 3.5}), 2)
	assert_eq(LivestockRules.choose_owner(0, {1: 2.0, 2: 7.0}), 1)
	assert_eq(LivestockRules.choose_owner(0, {2: 1.0}), 2)


func test_choose_owner_tie_breaks_to_smaller_player_id() -> void:
	assert_eq(LivestockRules.choose_owner(0, {3: 4.0, 1: 4.0, 2: 4.0}), 1)
	# Tied challenger with smaller id than the current owner still needs hysteresis.
	assert_eq(LivestockRules.choose_owner(2, {1: 4.0, 2: 4.0}), 2)


func test_choose_owner_out_of_radius_keeps_current() -> void:
	assert_eq(LivestockRules.choose_owner(0, {1: 9.01, 2: 12.0}), 0, "nobody in range keeps neutral")
	assert_eq(LivestockRules.choose_owner(1, {1: 12.0, 2: 10.0}), 1, "nobody in range keeps owner")
	assert_eq(LivestockRules.choose_owner(0, {1: 9.0}), 1, "exactly at radius claims")


func test_choose_owner_hysteresis_prevents_flicker() -> void:
	var owner: int = LivestockRules.choose_owner(0, {1: 5.0, 2: 8.0})
	assert_eq(owner, 1)
	# Challenger 0.5 m closer is inside the 1.25 m hysteresis margin -> no flip.
	assert_eq(LivestockRules.choose_owner(owner, {1: 5.0, 2: 4.5}), 1)
	assert_eq(LivestockRules.choose_owner(owner, {1: 5.0, 2: 3.8}), 1, "margin edge stays")
	# Repeated ticks in the contested band keep the same owner (no flicker).
	for _tick: int in range(50):
		owner = LivestockRules.choose_owner(owner, {1: 5.0, 2: 4.2})
	assert_eq(owner, 1)
	# Challenger beats the margin -> transfer.
	assert_eq(LivestockRules.choose_owner(owner, {1: 5.0, 2: 3.6}), 2)
	assert_eq(LivestockRules.choose_owner(owner, {1: 5.0, 2: 3.75}), 2, "exact hysteresis boundary")

	# Custom radii are honoured.
	assert_eq(LivestockRules.choose_owner(1, {1: 3.0, 2: 2.0}, 5.0, 0.5), 2)
	assert_eq(LivestockRules.choose_owner(1, {1: 3.0, 2: 2.2}, 5.0, 1.5), 1)


func test_choose_owner_reclaims_when_owner_leaves_radius() -> void:
	# Owner missing from distances -> challenger takes over.
	assert_eq(LivestockRules.choose_owner(1, {2: 7.0}), 2)
	# Owner moved outside claim radius -> challenger re-claims even if far.
	assert_eq(LivestockRules.choose_owner(1, {1: 9.5, 2: 8.9}), 2)
	# Owner inside radius keeps claim while the challenger is within the margin.
	assert_eq(LivestockRules.choose_owner(1, {1: 4.0, 2: 3.0}), 1)
	# A much closer challenger does take over from an in-radius owner.
	assert_eq(LivestockRules.choose_owner(1, {1: 8.0, 2: 2.0}), 2)


func test_choose_owner_ignores_invalid_entries() -> void:
	var distances: Dictionary = {
		0: 1.0,
		-1: 0.5,
		1: NAN,
		2: -3.0,
		3: INF,
		4: "bad",
		"5": 1.0,
		6: 4.0,
	}
	assert_eq(LivestockRules.choose_owner(0, distances), 6)
	assert_eq(LivestockRules.choose_owner(0, {}), 0)
	# Float keys that represent whole player ids are accepted.
	assert_eq(LivestockRules.choose_owner(0, {2.0: 1.0}), 2)


func test_can_carry_eligibility_matrix() -> void:
	# Eligible: own worker, neutral sheep, ally-resolved sheep.
	var ok: Dictionary = LivestockRules.can_carry(1, 1, true, false, false, true)
	assert_eq(ok["ok"], true)
	assert_eq(ok["reason"], LivestockRules.REASON_NONE)
	assert_eq(LivestockRules.can_carry(1, 0, true, false, false, true)["ok"], true, "neutral sheep")
	assert_eq(LivestockRules.can_carry(1, 2, true, false, false, true, true)["ok"], true, "ally sheep")
	# Rejections with specific reasons.
	assert_eq(LivestockRules.can_carry(1, 1, true, false, false, false)["reason"], LivestockRules.REASON_DEAD)
	assert_eq(LivestockRules.can_carry(1, 1, false, false, false, true)["reason"], LivestockRules.REASON_NOT_WORKER)
	assert_eq(LivestockRules.can_carry(1, 1, true, true, false, true)["reason"], LivestockRules.REASON_NOT_WORKER, "ships never carry")
	assert_eq(LivestockRules.can_carry(1, 1, true, false, true, true)["reason"], LivestockRules.REASON_ALREADY_CARRYING)
	var hostile: Dictionary = LivestockRules.can_carry(1, 2, true, false, false, true)
	assert_eq(hostile["ok"], false)
	assert_eq(hostile["reason"], LivestockRules.REASON_NOT_ALLOWED)
	assert_eq(LivestockRules.can_carry(0, 0, true, false, false, true)["reason"], LivestockRules.REASON_NOT_ALLOWED, "unowned actor")
	# Dead actor wins over every other rejection reason.
	assert_eq(LivestockRules.can_carry(1, 2, false, true, true, false)["reason"], LivestockRules.REASON_DEAD)


func test_can_slaughter_gather_ownership_matrix() -> void:
	assert_true(LivestockRules.can_slaughter_gather(1, 0, false), "neutral sheep open to all")
	assert_true(LivestockRules.can_slaughter_gather(1, 1, false), "owner may slaughter own sheep")
	assert_true(LivestockRules.can_slaughter_gather(1, 2, true), "ally may slaughter")
	assert_true(LivestockRules.can_slaughter_gather(2, 1, true), "ally helper symmetric")
	assert_false(LivestockRules.can_slaughter_gather(1, 2, false), "hostile sheep protected")
	assert_false(LivestockRules.can_slaughter_gather(0, 1, false), "unowned actor blocked on owned sheep")
	assert_true(LivestockRules.can_slaughter_gather(0, 0, false), "neutral open to unowned actor")


func test_get_drop_position_math() -> void:
	var carrier := Vector3(3.0, 1.5, -2.0)
	var forward: Vector3 = LivestockRules.get_drop_position(carrier, 0.0)
	assert_almost_eq(forward.x, 3.0, 0.0001)
	assert_almost_eq(forward.y, 1.5, 0.0001)
	assert_almost_eq(forward.z, -2.0 + LivestockRules.CARRY_DROP_DISTANCE, 0.0001)
	var east: Vector3 = LivestockRules.get_drop_position(carrier, PI * 0.5)
	assert_almost_eq(east.x, 3.0 + LivestockRules.CARRY_DROP_DISTANCE, 0.0001)
	assert_almost_eq(east.z, -2.0, 0.0001)
	var back: Vector3 = LivestockRules.get_drop_position(carrier, PI, 2.0)
	assert_almost_eq(back.z, -4.0, 0.0001)
	assert_almost_eq(back.x, 3.0, 0.0001)
	# Invalid distance/yaw fall back to safe defaults.
	var fallback: Vector3 = LivestockRules.get_drop_position(carrier, NAN, -4.0)
	assert_almost_eq(fallback.z, -2.0 + LivestockRules.CARRY_DROP_DISTANCE, 0.0001)
	var zero: Vector3 = LivestockRules.get_drop_position(carrier, 0.0, 0.0)
	assert_eq(zero, carrier)


func test_distressed_mode_rule() -> void:
	assert_true(LivestockRules.is_distressed_mode(&"alert"), "alert is distressed")
	assert_true(LivestockRules.is_distressed_mode(&"flee"), "flee is distressed")
	assert_false(LivestockRules.is_distressed_mode(&"graze"), "grazing is calm")
	assert_false(LivestockRules.is_distressed_mode(&"walk"), "walking is calm")
	assert_false(LivestockRules.is_distressed_mode(&"carried"), "carried is not distressed")
	assert_false(LivestockRules.is_distressed_mode(&""), "empty mode is calm")


func test_sheep_behavior_tuning_fits_claim_and_readability_bounds() -> void:
	# Wander tuning must be visible at RTS zoom and stay inside the claim radius.
	assert_true(SheepBehavior.WANDER_RADIUS >= 3.0 and SheepBehavior.WANDER_RADIUS <= 4.5)
	assert_true(SheepBehavior.WALK_SPEED >= 0.9 and SheepBehavior.WALK_SPEED <= 1.2)
	assert_true(SheepBehavior.MIN_TARGET_DISTANCE >= SheepBehavior.WANDER_RADIUS * 0.4, "targets force a readable walk")
	assert_true(SheepBehavior.GRAZE_REST_MIN >= 3.0 and SheepBehavior.GRAZE_REST_MAX > SheepBehavior.GRAZE_REST_MIN)
	var walk_leash: float = SheepBehavior.WANDER_RADIUS + SheepBehavior.WALK_LEASH_MARGIN
	assert_true(walk_leash < LivestockRules.CLAIM_RADIUS, "normal wander stays inside the claim radius")
	assert_true(SheepBehavior.PANIC_RADIUS < LivestockRules.CLAIM_RADIUS, "panic radius stays inside claim radius")
	assert_true(SheepBehavior.PANIC_SPEED > SheepBehavior.WALK_SPEED, "panic is faster than walking")
	assert_true(SheepBehavior.ALERT_SECONDS > HarvestState.get_animal_strike_interval(&"sheep"),
		"slaughter strikes keep a sheep alert instead of letting it bolt mid-butcher")
	assert_almost_eq(SheepBehavior.TURN_RATE, 5.5, 0.0001)
	assert_almost_eq(SheepBehavior.MAX_SUBSTEP_SECONDS, 0.05, 0.0001)
