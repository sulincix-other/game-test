extends "res://tests/framework/test_case.gd"
## Pure unit tests for AI progression policy and anti-repetition memory helpers.


func test_action_memory_backoff_grows_and_success_clears() -> void:
	var memory: AiActionMemory = AiActionMemory.new()
	assert_false(memory.is_blocked("build:barracks", 0.0), "fresh key is not blocked")
	var first: float = memory.record_failure("build:barracks", 10.0, "not_enough_resources")
	assert_almost_eq(first, AiActionMemory.BASE_BACKOFF_SECONDS, 0.001)
	assert_true(memory.is_blocked("build:barracks", 11.0))
	assert_false(memory.is_blocked("build:barracks", 13.1))
	var second: float = memory.record_failure("build:barracks", 20.0, "invalid_position")
	assert_greater(second, first, "repeated failure backs off longer")
	assert_eq(memory.fail_streak("build:barracks"), 2)
	assert_eq(memory.last_fail_reason("build:barracks"), "invalid_position")
	# Cooldown is capped deterministically.
	for _i: int in range(10):
		memory.record_failure("build:barracks", 30.0, "invalid_position")
	assert_less_equal(
		float(memory._blocked_until["build:barracks"]) - 30.0,
		AiActionMemory.MAX_BACKOFF_SECONDS + 0.001
	)
	memory.record_success("build:barracks")
	assert_false(memory.is_blocked("build:barracks", 31.0), "success clears the block")
	assert_eq(memory.fail_streak("build:barracks"), 0)
	assert_eq(memory.total_failures("build:barracks"), 12)
	assert_eq(memory.total_attempts("build:barracks"), 13)


func test_action_memory_placement_rejection_and_rotation() -> void:
	var memory: AiActionMemory = AiActionMemory.new()
	var building_id: StringName = &"building.barracks"
	var cell := Vector3(12.25, 0.0, -4.75)
	assert_false(memory.is_placement_rejected(building_id, cell, 5.0))
	memory.record_placement_rejected(building_id, cell, 10.0)
	assert_true(memory.is_placement_rejected(building_id, cell, 12.0))
	assert_true(memory.is_placement_rejected(building_id, Vector3(12.4, 0.0, -4.6), 12.0))
	assert_false(memory.is_placement_rejected(&"building.house", cell, 12.0))
	assert_false(memory.is_placement_rejected(building_id, cell, 10.0 + AiActionMemory.PLACEMENT_REJECT_SECONDS + 1.0))
	assert_eq(memory.rejected_count(building_id), 1)
	memory.clear_rejected_placements(building_id)
	assert_eq(memory.rejected_count(building_id), 0)
	assert_eq(AiProgressionRules.rotated_angle_step(20, 5, 24), 1)
	assert_eq(AiProgressionRules.rotated_angle_step(0, 1, 24), 1)
	assert_eq(AiProgressionRules.rotated_angle_step(3, 0, 0), 0)


func test_action_memory_target_no_progress_cooldown() -> void:
	var memory: AiActionMemory = AiActionMemory.new()
	assert_false(memory.update_target_progress(77, 1.0, 0.0, 45.0))
	# Damage resets the no-progress timer.
	assert_false(memory.update_target_progress(77, 0.9, 20.0, 45.0))
	assert_false(memory.update_target_progress(77, 0.7, 56.0, 45.0))
	assert_false(memory.is_target_cooled_down(77, 56.0))
	# No meaningful damage for 45 s triggers cooldown.
	assert_true(memory.update_target_progress(77, 0.7, 101.0, 45.0))
	assert_true(memory.is_target_cooled_down(77, 102.0))
	assert_false(memory.is_target_cooled_down(77, 101.0 + AiActionMemory.TARGET_COOLDOWN_SECONDS + 1.0))
	memory.cooldown_target(88, 10.0, 30.0)
	assert_true(memory.is_target_cooled_down(88, 39.9))
	assert_false(memory.is_target_cooled_down(88, 40.0))
	assert_almost_eq(memory.target_cooldown_remaining(88, 35.0), 5.0, 0.001)


func test_progression_worker_and_army_goals_scale() -> void:
	assert_eq(AiProgressionRules.worker_goal(3, 1, 10.0, 2), 5)
	assert_eq(AiProgressionRules.worker_goal(3, 2, 10.0, 5), 7)
	assert_eq(AiProgressionRules.worker_goal(3, 3, 10.0, 7), 9)
	assert_eq(AiProgressionRules.worker_goal(3, 4, 10.0, 9), 11)
	assert_eq(AiProgressionRules.worker_goal(7, 1, 10.0, 2), 7, "profile target is a floor")
	assert_eq(AiProgressionRules.worker_goal(20, 4, 10.0, 9), AiProgressionRules.MAX_WORKER_GOAL)
	assert_greater(
		float(AiProgressionRules.army_goal(3, 60.0, 0.9, 0.4)),
		float(AiProgressionRules.army_goal(1, 60.0, 0.9, 0.4))
	)
	assert_greater(
		float(AiProgressionRules.army_goal(2, 720.0, 0.5, 0.5)),
		float(AiProgressionRules.army_goal(2, 60.0, 0.5, 0.5))
	)
	assert_less_equal(AiProgressionRules.save_army_floor(1, 60.0, 0.95), 2)
	assert_greater(
		float(AiProgressionRules.save_army_floor(3, 720.0, 0.95)),
		float(AiProgressionRules.save_army_floor(1, 60.0, 0.5))
	)


func test_progression_attack_force_scales_with_age_time_and_failures() -> void:
	var base: int = AiProgressionRules.min_attack_force(1, 60.0, 5, 0)
	assert_eq(base, 5)
	assert_greater(
		float(AiProgressionRules.min_attack_force(3, 60.0, 5, 0)), float(base),
		"Castle forces are larger than Outpost forces"
	)
	assert_eq(
		AiProgressionRules.min_attack_force(1, 360.0, 5, 0), base + 1,
		"late match raises the minimum wave size"
	)
	assert_eq(
		AiProgressionRules.min_attack_force(1, 60.0, 5, 1), base + 2,
		"failed wave raises the next minimum force"
	)
	assert_eq(
		AiProgressionRules.min_attack_force(1, 60.0, 5, 9),
		base + AiProgressionRules.MAX_FAILED_WAVE_PENALTY,
		"failure penalty is capped"
	)
	assert_greater(float(AiProgressionRules.min_attack_force(4, 800.0, 5, 2)), 10.0)


func test_progression_building_scaling_tables() -> void:
	assert_eq(AiProgressionRules.house_goal(1), 6)
	assert_greater(float(AiProgressionRules.house_goal(3)), float(AiProgressionRules.house_goal(1)))
	assert_eq(AiProgressionRules.farm_goal(2), 2)
	assert_eq(AiProgressionRules.farm_goal(4), 4)
	assert_eq(AiProgressionRules.fields_per_farm_goal(2), 2)
	assert_eq(AiProgressionRules.fields_per_farm_goal(4), 4)
	assert_eq(
		AiProgressionRules.production_building_target(&"building.barracks", 1, 1), 1
	)
	assert_eq(
		AiProgressionRules.production_building_target(&"building.barracks", 1, 3), 2
	)
	assert_eq(
		AiProgressionRules.production_building_target(&"building.barracks", 3, 4), 3,
		"base count floor wins"
	)
	assert_eq(
		AiProgressionRules.production_building_target(&"building.market", 1, 4), 1,
		"non-production buildings keep base count"
	)


func test_progression_age_bank_and_pending_building_reserves() -> void:
	var age_cost: Dictionary = {"food": 250}
	var resources: Dictionary = {"wood": 100, "food": 200, "gold": 50}
	var tech_cost: Dictionary = {"wood": 20, "food": 50}
	assert_false(
		AiProgressionRules.can_spend_keeping_age_fraction(resources, tech_cost, age_cost, 1.0),
		"full age bank protection blocks food spending below age cost"
	)
	assert_true(
		AiProgressionRules.can_spend_keeping_age_fraction(resources, tech_cost, age_cost, 0.6),
		"60% bank fraction leaves 150 food >= 150 floor"
	)
	assert_false(
		AiProgressionRules.can_spend_keeping_age_fraction(resources, {"food": 60}, age_cost, 0.6)
	)
	assert_true(
		AiProgressionRules.can_spend_keeping_age_fraction(resources, {"wood": 60}, age_cost, 1.0),
		"non-age resources are spendable while saving"
	)
	assert_false(AiProgressionRules.cost_preserves_pending_building(
		{"wood": 15}, {"wood": 40, "food": 20}, {"wood": 70, "stone": 20}
	), "worker wood would starve the pending Blacksmith")
	assert_true(AiProgressionRules.cost_preserves_pending_building(
		{"wood": 15}, {"wood": 90, "food": 20}, {"wood": 70, "stone": 20}
	), "spending surplus wood above the pending cost is fine")
	assert_true(AiProgressionRules.cost_preserves_pending_building(
		{"food": 35}, {"wood": 40, "food": 20}, {"wood": 70, "stone": 20}
	), "food spending does not touch missing wood/stone")


func test_progression_saving_army_floor_and_hoard_spend() -> void:
	assert_true(AiProgressionRules.should_train_army(2, 10, 3, true, 100, false))
	assert_false(AiProgressionRules.should_train_army(3, 10, 3, true, 100, false))
	assert_true(AiProgressionRules.should_train_army(4, 10, 3, false, 50, false))
	assert_false(AiProgressionRules.should_train_army(10, 10, 3, false, 100, false))
	assert_true(
		AiProgressionRules.should_train_army(10, 10, 3, false, 500, false),
		"hoarded resources above threshold buy more army"
	)
	assert_true(AiProgressionRules.should_train_army(10, 10, 3, false, 50, true))


func test_progression_miner_hysteresis_and_worker_split() -> void:
	assert_true(AiProgressionRules.next_miner_gold_mode(false, 20, 80))
	assert_false(AiProgressionRules.next_miner_gold_mode(false, 90, 80))
	assert_true(AiProgressionRules.next_miner_gold_mode(true, 90, 80), "hysteresis keeps miners on gold")
	assert_false(AiProgressionRules.next_miner_gold_mode(true, 130, 80))
	var early: Dictionary = AiProgressionRules.worker_food_wood_split(2, true, false, false, 0, 80, false)
	assert_eq(early[&"wood"], 1)
	assert_eq(early[&"food"], 1)
	var saving: Dictionary = AiProgressionRules.worker_food_wood_split(4, true, true, true, 10, 80, true)
	assert_eq(saving[&"food"], 3)
	assert_eq(saving[&"wood"], 1)
	var no_food: Dictionary = AiProgressionRules.worker_food_wood_split(4, false, false, true, 0, 80, false)
	assert_eq(no_food[&"wood"], 4)
	assert_eq(no_food[&"food"], 0)
