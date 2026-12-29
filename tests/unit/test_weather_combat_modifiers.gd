extends "res://tests/framework/test_case.gd"
## Domain tests for weather combat modifier rules: environmental damage/speed/range
## adjustments based on weather conditions.


func test_valid_weather_clear() -> void:
	assert_true(WeatherCombatModifierRules.is_valid_weather(&"clear"), "Clear is valid weather")


func test_valid_weather_rain() -> void:
	assert_true(WeatherCombatModifierRules.is_valid_weather(&"rain"), "Rain is valid weather")


func test_valid_weather_fog() -> void:
	assert_true(WeatherCombatModifierRules.is_valid_weather(&"fog"), "Fog is valid weather")


func test_valid_weather_storm() -> void:
	assert_true(WeatherCombatModifierRules.is_valid_weather(&"storm"), "Storm is valid weather")


func test_invalid_weather() -> void:
	assert_false(WeatherCombatModifierRules.is_valid_weather(&"tornado"), "Tornado is not in valid list")


func test_get_weather_effects_clear() -> void:
	var effects: Dictionary = WeatherCombatModifierRules.get_weather_effects(&"clear")
	assert_true(&"move_speed_multiplier" in effects, "Clear weather should have effects dict")


func test_get_weather_effects_invalid_fallback_to_clear() -> void:
	var effects: Dictionary = WeatherCombatModifierRules.get_weather_effects(&"unknown")
	assert_almost_eq(effects.get("move_speed_multiplier", 1.0), 1.0, 0.001, "Invalid weather falls back to clear")


func test_clear_weather_no_modifiers() -> void:
	var move: float = WeatherCombatModifierRules.get_weather_move_speed_multiplier(&"clear")
	var accuracy: float = WeatherCombatModifierRules.get_weather_ranged_accuracy_multiplier(&"clear")
	var range_mult: float = WeatherCombatModifierRules.get_weather_ranged_range_multiplier(&"clear")
	var damage_taken: float = WeatherCombatModifierRules.get_weather_damage_taken_multiplier(&"clear")
	
	assert_almost_eq(move, 1.0, 0.001)
	assert_almost_eq(accuracy, 1.0, 0.001)
	assert_almost_eq(range_mult, 1.0, 0.001)
	assert_almost_eq(damage_taken, 1.0, 0.001)


func test_rain_weather_modifiers() -> void:
	var move: float = WeatherCombatModifierRules.get_weather_move_speed_multiplier(&"rain")
	var accuracy: float = WeatherCombatModifierRules.get_weather_ranged_accuracy_multiplier(&"rain")
	
	assert_almost_eq(move, 0.90, 0.001, "Rain reduces movement by 10%")
	assert_almost_eq(accuracy, 0.80, 0.001, "Rain reduces accuracy by 20%")


func test_fog_weather_modifiers() -> void:
	var move: float = WeatherCombatModifierRules.get_weather_move_speed_multiplier(&"fog")
	var range_mult: float = WeatherCombatModifierRules.get_weather_ranged_range_multiplier(&"fog")
	
	assert_almost_eq(move, 0.95, 0.001, "Fog reduces movement by 5%")
	assert_almost_eq(range_mult, 0.85, 0.001, "Fog reduces range by 15%")


func test_storm_weather_modifiers() -> void:
	var move: float = WeatherCombatModifierRules.get_weather_move_speed_multiplier(&"storm")
	var range_mult: float = WeatherCombatModifierRules.get_weather_ranged_range_multiplier(&"storm")
	var damage_taken: float = WeatherCombatModifierRules.get_weather_damage_taken_multiplier(&"storm")
	
	assert_almost_eq(move, 0.85, 0.001, "Storm reduces movement by 15%")
	assert_almost_eq(range_mult, 0.75, 0.001, "Storm reduces range by 25%")
	assert_almost_eq(damage_taken, 1.10, 0.001, "Storm increases damage taken by 10%")


func test_apply_weather_movement_clear() -> void:
	var result: float = WeatherCombatModifierRules.apply_weather_movement(10.0, &"clear")
	assert_almost_eq(result, 10.0, 0.001, "Clear weather does not modify movement")


func test_apply_weather_movement_rain() -> void:
	var result: float = WeatherCombatModifierRules.apply_weather_movement(10.0, &"rain")
	assert_almost_eq(result, 9.0, 0.001, "Rain reduces movement to 90%")


func test_apply_weather_movement_zero() -> void:
	var result: float = WeatherCombatModifierRules.apply_weather_movement(0.0, &"rain")
	assert_almost_eq(result, 0.0, 0.001, "Zero movement remains zero")


func test_apply_weather_movement_negative() -> void:
	var result: float = WeatherCombatModifierRules.apply_weather_movement(-5.0, &"rain")
	assert_almost_eq(result, 0.0, 0.001, "Negative movement returns zero")


func test_apply_weather_range_fog() -> void:
	var result: float = WeatherCombatModifierRules.apply_weather_range(20.0, &"fog")
	assert_almost_eq(result, 17.0, 0.001, "Fog reduces range to 85%")


func test_apply_weather_range_storm() -> void:
	var result: float = WeatherCombatModifierRules.apply_weather_range(20.0, &"storm")
	assert_almost_eq(result, 15.0, 0.001, "Storm reduces range to 75%")


func test_apply_weather_damage_taken_storm() -> void:
	var result: float = WeatherCombatModifierRules.apply_weather_damage_taken(100.0, &"storm")
	assert_almost_eq(result, 110.0, 0.001, "Storm increases damage to 110%")


func test_apply_weather_damage_taken_clear() -> void:
	var result: float = WeatherCombatModifierRules.apply_weather_damage_taken(100.0, &"clear")
	assert_almost_eq(result, 100.0, 0.001, "Clear weather does not modify damage")


func test_apply_weather_accuracy_clear() -> void:
	var result: float = WeatherCombatModifierRules.apply_weather_accuracy(0.8, &"clear")
	assert_almost_eq(result, 0.8, 0.001, "Clear weather does not modify accuracy")


func test_apply_weather_accuracy_rain() -> void:
	var result: float = WeatherCombatModifierRules.apply_weather_accuracy(0.8, &"rain")
	assert_almost_eq(result, 0.64, 0.001, "Rain reduces accuracy (0.8 * 0.80)")


func test_apply_weather_accuracy_clamp_low() -> void:
	var result: float = WeatherCombatModifierRules.apply_weather_accuracy(-0.1, &"clear")
	assert_almost_eq(result, 0.0, 0.001, "Negative accuracy is clamped to 0")


func test_apply_weather_accuracy_clamp_high() -> void:
	var result: float = WeatherCombatModifierRules.apply_weather_accuracy(1.5, &"clear")
	assert_almost_eq(result, 1.0, 0.001, "Accuracy over 1.0 is clamped to 1.0")


func test_has_active_effects_clear() -> void:
	assert_false(WeatherCombatModifierRules.has_active_effects(&"clear"), "Clear has no active effects")


func test_has_active_effects_rain() -> void:
	assert_true(WeatherCombatModifierRules.has_active_effects(&"rain"), "Rain has active effects")


func test_has_active_effects_storm() -> void:
	assert_true(WeatherCombatModifierRules.has_active_effects(&"storm"), "Storm has active effects")


func test_has_active_effects_invalid() -> void:
	assert_false(WeatherCombatModifierRules.has_active_effects(&"unknown"), "Invalid weather has no effects")


func test_event_modifiers_exists() -> void:
	var mods: Dictionary = WeatherCombatModifierRules.get_event_modifiers(&"victory_surge")
	assert_true("duration_seconds" in mods, "Victory surge event should have modifiers")


func test_event_modifiers_missing() -> void:
	var mods: Dictionary = WeatherCombatModifierRules.get_event_modifiers(&"unknown_event")
	assert_true(mods.is_empty(), "Unknown event should return empty modifiers")
