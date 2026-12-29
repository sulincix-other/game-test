extends "res://tests/framework/test_case.gd"
## Domain tests for ability status effect rules: status type validation, effect
## modifiers, duration tracking, and buff/debuff classification.


func test_valid_status_type_poison() -> void:
	assert_true(AbilityStatusEffectRules.is_valid_status_type(&"poison"), "Poison is valid")


func test_valid_status_type_slow() -> void:
	assert_true(AbilityStatusEffectRules.is_valid_status_type(&"slow"), "Slow is valid")


func test_valid_status_type_shield_wall() -> void:
	assert_true(AbilityStatusEffectRules.is_valid_status_type(&"shield_wall"), "Shield wall is valid")


func test_invalid_status_type() -> void:
	assert_false(AbilityStatusEffectRules.is_valid_status_type(&"unknown_effect"), "Unknown status is invalid")


func test_get_status_duration_poison() -> void:
	var duration: float = AbilityStatusEffectRules.get_status_duration(&"poison")
	assert_almost_eq(duration, 8.0, 0.001, "Poison duration should be 8 seconds")


func test_get_status_duration_slow() -> void:
	var duration: float = AbilityStatusEffectRules.get_status_duration(&"slow")
	assert_almost_eq(duration, 5.0, 0.001, "Slow duration should be 5 seconds")


func test_get_status_duration_none() -> void:
	var duration: float = AbilityStatusEffectRules.get_status_duration(&"none")
	assert_almost_eq(duration, 0.0, 0.001, "None has instantaneous effect")


func test_get_status_modifiers_slow() -> void:
	var mods: Dictionary = AbilityStatusEffectRules.get_status_modifiers(&"slow")
	var move_mult: Variant = mods.get("move_speed_multiplier")
	assert_almost_eq(float(move_mult), 0.70, 0.001, "Slow reduces movement to 70%")


func test_get_status_modifiers_shield_wall() -> void:
	var mods: Dictionary = AbilityStatusEffectRules.get_status_modifiers(&"shield_wall")
	assert_true("armor_multiplier" in mods, "Shield wall includes armor bonus")
	assert_true("move_speed_multiplier" in mods, "Shield wall includes movement penalty")


func test_is_instantaneous_none() -> void:
	assert_true(AbilityStatusEffectRules.is_instantaneous(&"none"), "None is instantaneous")


func test_is_instantaneous_poison() -> void:
	assert_false(AbilityStatusEffectRules.is_instantaneous(&"poison"), "Poison has tracked duration")


func test_is_damage_over_time_poison() -> void:
	assert_true(AbilityStatusEffectRules.is_damage_over_time(&"poison"), "Poison is DoT")


func test_is_damage_over_time_burn() -> void:
	assert_true(AbilityStatusEffectRules.is_damage_over_time(&"burn"), "Burn is DoT")


func test_is_damage_over_time_slow() -> void:
	assert_false(AbilityStatusEffectRules.is_damage_over_time(&"slow"), "Slow is not DoT")


func test_is_defensive_buff_shield_wall() -> void:
	assert_true(AbilityStatusEffectRules.is_defensive_buff(&"shield_wall"), "Shield wall is defensive")


func test_is_defensive_buff_armor_buff() -> void:
	assert_true(AbilityStatusEffectRules.is_defensive_buff(&"armor_buff"), "Armor buff is defensive")


func test_is_defensive_buff_slow() -> void:
	assert_false(AbilityStatusEffectRules.is_defensive_buff(&"slow"), "Slow is not defensive")


func test_is_offensive_buff_damage_buff() -> void:
	assert_true(AbilityStatusEffectRules.is_offensive_buff(&"damage_buff"), "Damage buff is offensive")


func test_is_offensive_buff_slow() -> void:
	assert_false(AbilityStatusEffectRules.is_offensive_buff(&"slow"), "Slow is not offensive")


func test_is_debuff_poison() -> void:
	assert_true(AbilityStatusEffectRules.is_debuff(&"poison"), "Poison is debuff")


func test_is_debuff_slow() -> void:
	assert_true(AbilityStatusEffectRules.is_debuff(&"slow"), "Slow is debuff")


func test_is_debuff_blind() -> void:
	assert_true(AbilityStatusEffectRules.is_debuff(&"blind"), "Blind is debuff")


func test_is_debuff_armor_buff() -> void:
	assert_false(AbilityStatusEffectRules.is_debuff(&"armor_buff"), "Armor buff is not debuff")


func test_get_armor_modifier_shield_wall() -> void:
	var mult: float = AbilityStatusEffectRules.get_armor_modifier(&"shield_wall")
	assert_almost_eq(mult, 1.30, 0.001, "Shield wall gives 30% armor bonus")


func test_get_armor_modifier_no_buff() -> void:
	var mult: float = AbilityStatusEffectRules.get_armor_modifier(&"poison")
	assert_almost_eq(mult, 1.0, 0.001, "Poison has no armor modifier")


func test_get_move_speed_modifier_slow() -> void:
	var mult: float = AbilityStatusEffectRules.get_move_speed_modifier(&"slow")
	assert_almost_eq(mult, 0.70, 0.001, "Slow reduces movement to 70%")


func test_get_move_speed_modifier_shield_wall() -> void:
	var mult: float = AbilityStatusEffectRules.get_move_speed_modifier(&"shield_wall")
	assert_almost_eq(mult, 0.85, 0.001, "Shield wall reduces movement to 85%")


func test_get_damage_modifier_damage_buff() -> void:
	var mult: float = AbilityStatusEffectRules.get_damage_modifier(&"damage_buff")
	assert_almost_eq(mult, 1.15, 0.001, "Damage buff increases damage by 15%")


func test_get_damage_modifier_no_buff() -> void:
	var mult: float = AbilityStatusEffectRules.get_damage_modifier(&"slow")
	assert_almost_eq(mult, 1.0, 0.001, "Slow has no damage modifier")


func test_get_accuracy_modifier_blind() -> void:
	var mult: float = AbilityStatusEffectRules.get_accuracy_modifier(&"blind")
	assert_almost_eq(mult, 0.50, 0.001, "Blind reduces accuracy to 50%")


func test_get_accuracy_modifier_normal() -> void:
	var mult: float = AbilityStatusEffectRules.get_accuracy_modifier(&"poison")
	assert_almost_eq(mult, 1.0, 0.001, "Poison has no accuracy modifier")


func test_can_act_normal() -> void:
	assert_true(AbilityStatusEffectRules.can_act(&"slow"), "Unit can act while slowed")


func test_can_act_blind() -> void:
	assert_true(AbilityStatusEffectRules.can_act(&"blind"), "Unit can act while blinded")


func test_can_act_stun() -> void:
	assert_false(AbilityStatusEffectRules.can_act(&"stun"), "Unit cannot act while stunned")


func test_get_display_name_poison() -> void:
	var name: String = AbilityStatusEffectRules.get_display_name(&"poison")
	assert_eq(name, "Poisoned", "Poison display name")


func test_get_display_name_shield_wall() -> void:
	var name: String = AbilityStatusEffectRules.get_display_name(&"shield_wall")
	assert_eq(name, "Shield Wall", "Shield wall display name")


func test_get_display_name_unknown() -> void:
	var name: String = AbilityStatusEffectRules.get_display_name(&"unknown_status")
	assert_false(name.is_empty(), "Unknown status gets a display name")


func test_max_concurrent_effects_constant() -> void:
	assert_eq(AbilityStatusEffectRules.MAX_STATUS_EFFECTS_PER_UNIT, 8, "Max concurrent effects is 8")


func test_minimum_tracked_duration_constant() -> void:
	assert_eq(AbilityStatusEffectRules.MINIMUM_TRACKED_DURATION, 0.1, "Minimum tracked duration is 0.1 seconds")
