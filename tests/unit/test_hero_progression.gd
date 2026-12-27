extends "res://tests/framework/test_case.gd"
## Pure domain tests for HeroProgression (XP curve, level-ups, caps, bonuses).

const KNIGHT_PATH: String = "res://data/heroes/knight.tres"


func test_default_xp_curve_and_max_level_cap() -> void:
	var definition: HeroDefinition = _hero()
	assert_eq(HeroProgression.get_max_level_for(definition), 10)
	assert_eq(HeroProgression.get_xp_to_next_for_level(1, definition), 100)
	assert_eq(HeroProgression.get_xp_to_next_for_level(2, definition), 135)
	assert_eq(HeroProgression.get_xp_to_next_for_level(3, definition), 182)
	assert_eq(HeroProgression.get_xp_to_next_for_level(9, definition), 1103)
	assert_eq(HeroProgression.get_xp_to_next_for_level(10, definition), 0, "max level needs no XP")
	assert_eq(HeroProgression.get_xp_to_next_for_level(0, definition), 0)
	assert_eq(HeroProgression.get_cumulative_xp_for(1, definition), 0)
	assert_eq(HeroProgression.get_cumulative_xp_for(10, definition), 3968)


func test_static_helpers_fall_back_to_defaults_for_null_definition() -> void:
	assert_eq(HeroProgression.get_max_level_for(null), 10)
	assert_eq(HeroProgression.get_xp_to_next_for_level(1, null), 100)
	assert_eq(HeroProgression.get_xp_to_next_for_level(2, null), 135)
	var bonuses: Dictionary = HeroProgression.get_level_bonuses_for(3, null)
	assert_almost_eq(float(bonuses["max_health_bonus"]), 24.0)
	assert_almost_eq(float(bonuses["attack_damage_bonus"]), 4.0)
	assert_almost_eq(float(bonuses["armor_bonus"]), 2.0)


func test_grant_xp_levels_up_and_carries_remainder() -> void:
	var progression := HeroProgression.new(_hero())
	assert_eq(progression.get_level(), 1)
	assert_eq(progression.get_xp_to_next(), 100)
	assert_almost_eq(progression.get_xp_progress(), 0.0)

	var first: Dictionary = progression.grant_xp(60)
	assert_true(bool(first["ok"]))
	assert_eq(int(first["gained"]), 60)
	assert_eq(int(first["level"]), 1)
	assert_eq(int(first["levels_gained"]), 0)
	assert_eq(progression.get_total_xp(), 60)
	assert_eq(progression.get_xp_remaining(), 40)
	assert_almost_eq(progression.get_xp_progress(), 0.6)

	var second: Dictionary = progression.grant_xp(190)
	assert_true(bool(second["ok"]))
	assert_eq(int(second["previous_level"]), 1)
	assert_eq(int(second["level"]), 3, "60 + 190 crosses level 2 (100) and level 3 (135)")
	assert_eq(int(second["levels_gained"]), 2)
	assert_eq(int(second["gained"]), 190)
	assert_eq(progression.get_total_xp(), 250)
	assert_eq(progression.get_xp_into_level(), 15)
	assert_eq(progression.get_xp_to_next(), 182)
	var level_ups: Array = second["level_ups"]
	assert_eq(level_ups.size(), 2)
	assert_eq(int((level_ups[0] as Dictionary)["level"]), 2)
	assert_eq(int((level_ups[1] as Dictionary)["level"]), 3)
	assert_almost_eq(float(((level_ups[1] as Dictionary)["bonuses"] as Dictionary)["max_health_bonus"]), 24.0)


func test_max_level_discards_excess_xp_and_blocks_further_grants() -> void:
	var progression := HeroProgression.new(_hero())
	var outcome: Dictionary = progression.grant_xp(100000)
	assert_true(bool(outcome["ok"]))
	assert_eq(progression.get_level(), 10)
	assert_true(progression.is_max_level())
	assert_eq(int(outcome["levels_gained"]), 9)
	assert_eq(progression.get_total_xp(), 3968, "XP beyond max level is discarded")
	assert_eq(int(outcome["gained"]), 3968)
	assert_eq(progression.get_xp_to_next(), 0)
	assert_eq(progression.get_xp_remaining(), 0)
	assert_almost_eq(progression.get_xp_progress(), 1.0)

	var blocked: Dictionary = progression.grant_xp(50)
	assert_false(bool(blocked["ok"]))
	assert_eq(blocked["reason"], HeroProgression.REASON_MAX_LEVEL)
	assert_eq(progression.get_total_xp(), 3968)


func test_invalid_amounts_do_not_change_state() -> void:
	var progression := HeroProgression.new(_hero())
	for amount: int in [0, -5, -100]:
		var outcome: Dictionary = progression.grant_xp(amount)
		assert_false(bool(outcome["ok"]))
		assert_eq(outcome["reason"], HeroProgression.REASON_INVALID_AMOUNT)
	assert_eq(progression.get_level(), 1)
	assert_eq(progression.get_total_xp(), 0)
	assert_eq(progression.get_xp_into_level(), 0)


func test_level_bonuses_scale_with_level() -> void:
	var definition: HeroDefinition = _hero()
	var level_one: Dictionary = HeroProgression.get_level_bonuses_for(1, definition)
	assert_almost_eq(float(level_one["max_health_bonus"]), 0.0)
	assert_almost_eq(float(level_one["attack_damage_bonus"]), 0.0)
	assert_almost_eq(float(level_one["armor_bonus"]), 0.0)
	var level_five: Dictionary = HeroProgression.get_level_bonuses_for(5, definition)
	assert_almost_eq(float(level_five["max_health_bonus"]), 48.0)
	assert_almost_eq(float(level_five["attack_damage_bonus"]), 8.0)
	assert_almost_eq(float(level_five["armor_bonus"]), 4.0)
	var progression := HeroProgression.new(definition)
	progression.set_level(5)
	assert_eq(progression.get_level(), 5)
	assert_almost_eq(float(progression.get_level_bonuses()["max_health_bonus"]), 48.0)


func test_set_level_clamps_and_derives_total_xp() -> void:
	var progression := HeroProgression.new(_hero())
	progression.set_level(0)
	assert_eq(progression.get_level(), 1)
	progression.set_level(99)
	assert_eq(progression.get_level(), 10)
	assert_eq(progression.get_xp_into_level(), 0)
	progression.set_level(3, 10)
	assert_eq(progression.get_level(), 3)
	assert_eq(progression.get_total_xp(), 245, "100 + 135 + 10")
	progression.set_level(3, 9999)
	assert_eq(progression.get_xp_into_level(), 181, "xp_into_level clamps below the next threshold")


func test_configure_resets_progress() -> void:
	var progression := HeroProgression.new(_hero())
	progression.grant_xp(250)
	progression.configure(load(KNIGHT_PATH) as HeroDefinition)
	assert_eq(progression.get_level(), 1)
	assert_eq(progression.get_total_xp(), 0)
	assert_not_null(progression.get_definition())


func _hero() -> HeroDefinition:
	var definition := HeroDefinition.new()
	definition.hero_id = &"hero.progression_test"
	definition.display_name = "Progression Test"
	definition.max_health = 120.0
	definition.move_speed = 5.0
	definition.arrival_distance = 0.3
	return definition
