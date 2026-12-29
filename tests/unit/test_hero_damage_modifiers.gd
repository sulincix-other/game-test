extends "res://tests/framework/test_case.gd"
## Domain tests for hero damage modifier rules: mounted heroes, ranged heroes,
## and class-based vulnerability multipliers.


func test_knight_has_mounted_vulnerability() -> void:
	var multiplier: float = HeroDamageModifierRules.get_hero_class_damage_taken_multiplier(&"knight")
	assert_almost_eq(multiplier, 1.25, 0.001, "Knight (mounted) should take +25% damage")


func test_ranger_has_ranged_vulnerability() -> void:
	var multiplier: float = HeroDamageModifierRules.get_hero_class_damage_taken_multiplier(&"ranger")
	assert_almost_eq(multiplier, 1.30, 0.001, "Ranger (ranged) should take +30% damage")


func test_commander_has_no_vulnerability() -> void:
	var multiplier: float = HeroDamageModifierRules.get_hero_class_damage_taken_multiplier(&"commander")
	assert_almost_eq(multiplier, 1.0, 0.001, "Commander should have neutral damage taken")


func test_rogue_has_no_vulnerability() -> void:
	var multiplier: float = HeroDamageModifierRules.get_hero_class_damage_taken_multiplier(&"rogue")
	assert_almost_eq(multiplier, 1.0, 0.001, "Rogue should have neutral damage taken")


func test_unknown_hero_class_returns_neutral() -> void:
	var multiplier: float = HeroDamageModifierRules.get_hero_class_damage_taken_multiplier(&"unknown")
	assert_almost_eq(multiplier, 1.0, 0.001, "Unknown hero class should return neutral multiplier")


func test_is_vulnerable_hero_class_knight() -> void:
	assert_true(HeroDamageModifierRules.is_vulnerable_hero_class(&"knight"), "Knight should be vulnerable")


func test_is_vulnerable_hero_class_ranger() -> void:
	assert_true(HeroDamageModifierRules.is_vulnerable_hero_class(&"ranger"), "Ranger should be vulnerable")


func test_is_vulnerable_hero_class_commander() -> void:
	assert_false(HeroDamageModifierRules.is_vulnerable_hero_class(&"commander"), "Commander should not be vulnerable")


func test_is_vulnerable_hero_class_rogue() -> void:
	assert_false(HeroDamageModifierRules.is_vulnerable_hero_class(&"rogue"), "Rogue should not be vulnerable")


func test_apply_hero_class_damage_taken_multiplier_knight() -> void:
	var damage: float = 100.0
	var result: float = HeroDamageModifierRules.apply_hero_class_damage_taken_multiplier(damage, &"knight")
	assert_almost_eq(result, 125.0, 0.001, "Knight should take 125 damage (100 * 1.25)")


func test_apply_hero_class_damage_taken_multiplier_ranger() -> void:
	var damage: float = 100.0
	var result: float = HeroDamageModifierRules.apply_hero_class_damage_taken_multiplier(damage, &"ranger")
	assert_almost_eq(result, 130.0, 0.001, "Ranger should take 130 damage (100 * 1.30)")


func test_apply_hero_class_damage_taken_multiplier_commander() -> void:
	var damage: float = 100.0
	var result: float = HeroDamageModifierRules.apply_hero_class_damage_taken_multiplier(damage, &"commander")
	assert_almost_eq(result, 100.0, 0.001, "Commander should take 100 damage (100 * 1.0)")


func test_apply_hero_class_damage_zero_damage() -> void:
	var result: float = HeroDamageModifierRules.apply_hero_class_damage_taken_multiplier(0.0, &"knight")
	assert_almost_eq(result, 0.0, 0.001, "Zero damage should remain zero")


func test_apply_hero_class_damage_negative_damage() -> void:
	var result: float = HeroDamageModifierRules.apply_hero_class_damage_taken_multiplier(-50.0, &"knight")
	assert_almost_eq(result, 0.0, 0.001, "Negative damage should return zero")


func test_apply_hero_class_damage_infinite_damage() -> void:
	var result: float = HeroDamageModifierRules.apply_hero_class_damage_taken_multiplier(INF, &"knight")
	assert_almost_eq(result, 0.0, 0.001, "Infinite damage should return zero")


func test_resolve_incoming_damage_knight_mounted() -> void:
	var damage: float = 100.0
	var result: float = HeroDamageModifierRules.resolve_incoming_damage(damage, &"knight", true)
	assert_almost_eq(result, 125.0, 0.001, "Mounted knight should take 125 damage")


func test_resolve_incoming_damage_knight_not_mounted() -> void:
	var damage: float = 100.0
	var result: float = HeroDamageModifierRules.resolve_incoming_damage(damage, &"knight", false)
	assert_almost_eq(result, 100.0, 0.001, "Dismounted knight should take 100 damage (neutral)")


func test_resolve_incoming_damage_ranger() -> void:
	var damage: float = 100.0
	var result: float = HeroDamageModifierRules.resolve_incoming_damage(damage, &"ranger", false)
	assert_almost_eq(result, 130.0, 0.001, "Ranger always takes +30% damage")


func test_resolve_incoming_damage_ranger_mounted() -> void:
	var damage: float = 100.0
	var result: float = HeroDamageModifierRules.resolve_incoming_damage(damage, &"ranger", true)
	assert_almost_eq(result, 130.0, 0.001, "Ranger mounted still takes +30% (ranger vulnerability dominates)")


func test_sanitize_multiplier_valid_float() -> void:
	var result: float = HeroDamageModifierRules.sanitize_multiplier(1.5)
	assert_almost_eq(result, 1.5, 0.001, "Valid float multiplier should pass through")


func test_sanitize_multiplier_valid_int() -> void:
	var result: float = HeroDamageModifierRules.sanitize_multiplier(2)
	assert_almost_eq(result, 2.0, 0.001, "Valid int multiplier should be converted to float")


func test_sanitize_multiplier_zero() -> void:
	var result: float = HeroDamageModifierRules.sanitize_multiplier(0.0)
	assert_almost_eq(result, 1.0, 0.001, "Zero multiplier should return neutral")


func test_sanitize_multiplier_negative() -> void:
	var result: float = HeroDamageModifierRules.sanitize_multiplier(-1.0)
	assert_almost_eq(result, 1.0, 0.001, "Negative multiplier should return neutral")


func test_sanitize_multiplier_infinite() -> void:
	var result: float = HeroDamageModifierRules.sanitize_multiplier(INF)
	assert_almost_eq(result, 1.0, 0.001, "Infinite multiplier should return neutral")


func test_sanitize_multiplier_null() -> void:
	var result: float = HeroDamageModifierRules.sanitize_multiplier(null)
	assert_almost_eq(result, 1.0, 0.001, "Null multiplier should return neutral")


func test_sanitize_multiplier_string() -> void:
	var result: float = HeroDamageModifierRules.sanitize_multiplier("not a number")
	assert_almost_eq(result, 1.0, 0.001, "String multiplier should return neutral")
