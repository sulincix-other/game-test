extends "res://tests/framework/test_case.gd"
## Domain tests for morale AI awareness rules: AI decision support based on
## morale state without direct resolver access.


func test_should_retreat_routed() -> void:
	var morale: float = 15.0  # Below ROUT_THRESHOLD (20)
	assert_true(MoraleAiAwarenessRules.should_retreat(morale), "Routed unit should retreat")


func test_should_retreat_shaken() -> void:
	var morale: float = 35.0  # Between SHAKEN (45) and ROUT (20)
	assert_true(MoraleAiAwarenessRules.should_retreat(morale), "Shaken unit should retreat")


func test_should_not_retreat_steady() -> void:
	var morale: float = 70.0  # Above SHAKEN_THRESHOLD (45)
	assert_false(MoraleAiAwarenessRules.should_retreat(morale), "Steady unit should not retreat")


func test_is_stressed_routed() -> void:
	var morale: float = 10.0
	assert_true(MoraleAiAwarenessRules.is_stressed(morale), "Routed unit is stressed")


func test_is_stressed_shaken() -> void:
	var morale: float = 40.0
	assert_true(MoraleAiAwarenessRules.is_stressed(morale), "Shaken unit is stressed")


func test_is_stressed_steady() -> void:
	var morale: float = 80.0
	assert_false(MoraleAiAwarenessRules.is_stressed(morale), "Steady unit is not stressed")


func test_is_low_morale_poor() -> void:
	var morale: float = 40.0
	assert_true(MoraleAiAwarenessRules.is_low_morale(morale), "Morale 40 is low (threshold 50)")


func test_is_low_morale_good() -> void:
	var morale: float = 60.0
	assert_false(MoraleAiAwarenessRules.is_low_morale(morale), "Morale 60 is not low")


func test_is_high_morale_aggressive() -> void:
	var morale: float = 75.0
	assert_true(MoraleAiAwarenessRules.is_high_morale(morale), "Morale 75 is high (threshold 70)")


func test_is_high_morale_normal() -> void:
	var morale: float = 60.0
	assert_false(MoraleAiAwarenessRules.is_high_morale(morale), "Morale 60 is not high")


func test_get_ai_posture_retreat() -> void:
	var morale: float = 15.0
	var posture: StringName = MoraleAiAwarenessRules.get_ai_posture(morale)
	assert_eq(posture, &"retreat", "Routed unit posture should be 'retreat'")


func test_get_ai_posture_cautious() -> void:
	var morale: float = 35.0
	var posture: StringName = MoraleAiAwarenessRules.get_ai_posture(morale)
	assert_eq(posture, &"cautious", "Shaken unit posture should be 'cautious'")


func test_get_ai_posture_balanced() -> void:
	var morale: float = 60.0
	var posture: StringName = MoraleAiAwarenessRules.get_ai_posture(morale)
	assert_eq(posture, &"balanced", "Normal unit posture should be 'balanced'")


func test_get_ai_posture_aggressive() -> void:
	var morale: float = 85.0
	var posture: StringName = MoraleAiAwarenessRules.get_ai_posture(morale)
	assert_eq(posture, &"aggressive", "High morale unit posture should be 'aggressive'")


func test_get_damage_penalty_percent_steady() -> void:
	var morale: float = 70.0
	var penalty: int = MoraleAiAwarenessRules.get_damage_penalty_percent(morale)
	assert_eq(penalty, 0, "Steady unit has no damage penalty")


func test_get_damage_penalty_percent_shaken() -> void:
	var morale: float = 35.0
	var penalty: int = MoraleAiAwarenessRules.get_damage_penalty_percent(morale)
	assert_eq(penalty, 10, "Shaken unit has 10% damage penalty")


func test_get_damage_penalty_percent_routed() -> void:
	var morale: float = 15.0
	var penalty: int = MoraleAiAwarenessRules.get_damage_penalty_percent(morale)
	assert_eq(penalty, 50, "Routed unit has 50% damage penalty")


func test_get_movement_penalty_percent_steady() -> void:
	var morale: float = 70.0
	var penalty: int = MoraleAiAwarenessRules.get_movement_penalty_percent(morale)
	assert_eq(penalty, 0, "Steady unit has no movement penalty")


func test_get_movement_penalty_percent_shaken() -> void:
	var morale: float = 35.0
	var penalty: int = MoraleAiAwarenessRules.get_movement_penalty_percent(morale)
	assert_eq(penalty, 5, "Shaken unit has 5% movement penalty")


func test_get_movement_penalty_percent_routed() -> void:
	var morale: float = 15.0
	var penalty: int = MoraleAiAwarenessRules.get_movement_penalty_percent(morale)
	assert_eq(penalty, 20, "Routed unit has 20% movement penalty")


func test_estimate_recovery_time_at_default() -> void:
	var morale: float = MoraleRules.DEFAULT_MORALE
	var time: float = MoraleAiAwarenessRules.estimate_recovery_time(morale)
	assert_almost_eq(time, 0.0, 0.1, "Unit at default morale needs no recovery")


func test_estimate_recovery_time_shaken() -> void:
	var morale: float = 50.0
	var time: float = MoraleAiAwarenessRules.estimate_recovery_time(morale)
	var deficit: float = MoraleRules.DEFAULT_MORALE - morale
	var expected: float = deficit / MoraleRules.RECOVERY_RATE_PER_SECOND
	assert_almost_eq(time, expected, 0.1, "Shaken unit recovery time matches formula")


func test_estimate_recovery_time_routed() -> void:
	var morale: float = 15.0
	var time: float = MoraleAiAwarenessRules.estimate_recovery_time(morale)
	var deficit: float = MoraleRules.DEFAULT_MORALE - morale
	var expected: float = deficit / MoraleRules.ROUT_RECOVERY_RATE_PER_SECOND
	assert_almost_eq(time, expected, 0.1, "Routed unit uses faster recovery rate")


func test_can_act_steady() -> void:
	var morale: float = 70.0
	assert_true(MoraleAiAwarenessRules.can_act(morale), "Steady unit can act")


func test_can_act_shaken() -> void:
	var morale: float = 35.0
	assert_true(MoraleAiAwarenessRules.can_act(morale), "Shaken unit can act")


func test_can_act_routed() -> void:
	var morale: float = 15.0
	assert_false(MoraleAiAwarenessRules.can_act(morale), "Routed unit cannot act")


func test_get_state_name_steady() -> void:
	var morale: float = 70.0
	var name: String = MoraleAiAwarenessRules.get_state_name(morale)
	assert_eq(name, "STEADY", "Steady state name is 'STEADY'")


func test_get_state_name_shaken() -> void:
	var morale: float = 35.0
	var name: String = MoraleAiAwarenessRules.get_state_name(morale)
	assert_eq(name, "SHAKEN", "Shaken state name is 'SHAKEN'")


func test_get_state_name_routed() -> void:
	var morale: float = 15.0
	var name: String = MoraleAiAwarenessRules.get_state_name(morale)
	assert_eq(name, "ROUTED", "Routed state name is 'ROUTED'")
