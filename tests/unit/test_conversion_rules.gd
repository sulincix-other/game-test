extends "res://tests/framework/test_case.gd"
## Unit tests for ConversionRules and the UnitDefinition conversion profile.

const PRIEST_PATH: String = "res://data/units/priest.tres"


func _valid_definition() -> UnitDefinition:
	var definition := UnitDefinition.new()
	definition.unit_id = &"unit.test_dummy"
	definition.display_name = "Test Dummy"
	definition.role = &"infantry"
	definition.model_key = &"unit.militia"
	return definition


func _errors_mention(errors: PackedStringArray, field: String) -> bool:
	for line: String in errors:
		if line.contains(field):
			return true
	return false


func test_convertible_unit_rules() -> void:
	assert_false(ConversionRules.is_convertible_unit(null), "null definition")
	var archer: UnitDefinition = load("res://data/units/archer.tres") as UnitDefinition
	var worker: UnitDefinition = load("res://data/units/worker.tres") as UnitDefinition
	var boat: UnitDefinition = load("res://data/units/fishing_boat.tres") as UnitDefinition
	var priest: UnitDefinition = load(PRIEST_PATH) as UnitDefinition
	var monk: UnitDefinition = load("res://data/units/monk.tres") as UnitDefinition
	var catapult: UnitDefinition = load("res://data/units/catapult.tres") as UnitDefinition
	assert_true(ConversionRules.is_convertible_unit(archer), "archer is convertible")
	assert_true(ConversionRules.is_convertible_unit(monk), "monk is convertible")
	assert_true(ConversionRules.is_convertible_unit(catapult), "siege land unit is convertible")
	assert_false(ConversionRules.is_convertible_unit(worker), "workers are not convertible")
	assert_false(ConversionRules.is_convertible_unit(boat), "naval units are not convertible")
	assert_false(ConversionRules.is_convertible_unit(priest), "priests are immune to conversion")
	var zero_health: UnitDefinition = _valid_definition()
	zero_health.max_health = 0.0
	assert_false(ConversionRules.is_convertible_unit(zero_health), "zero health rejected")
	var converter: UnitDefinition = _valid_definition()
	converter.can_convert = true
	assert_false(ConversionRules.is_convertible_unit(converter), "converters are immune")


func test_range_rules() -> void:
	var origin := Vector3(1.0, 0.0, 1.0)
	assert_true(ConversionRules.is_within_range(origin, Vector3(8.0, 9.5, 1.0), 7.0))
	assert_true(ConversionRules.is_within_range(origin, Vector3(8.0, 0.0, 1.0), 7.0), "boundary inclusive")
	assert_false(ConversionRules.is_within_range(origin, Vector3(8.01, 0.0, 1.0), 7.0))
	assert_true(ConversionRules.is_within_range(origin, Vector3(8.4, 0.0, 1.0), 7.0, 0.5), "grace")
	assert_false(ConversionRules.is_within_range(origin, Vector3(8.6, 0.0, 1.0), 7.0, 0.5))
	assert_true(ConversionRules.is_within_range(origin, Vector3(4.0, 0.0, 5.0), 5.0), "planar 3-4-5")
	assert_true(ConversionRules.is_within_range(origin, origin, 0.0), "zero range at same point")
	assert_false(ConversionRules.is_within_range(origin, origin + Vector3(0.5, 0.0, 0.0), 0.0))
	assert_false(ConversionRules.is_within_range(origin, origin, -0.1), "negative range")
	assert_false(ConversionRules.is_within_range(origin, origin, -0.5, 2.0), "negative range with grace")
	assert_false(ConversionRules.is_within_range(Vector3(NAN, 0.0, 0.0), origin, 7.0), "nan position")
	assert_false(ConversionRules.is_within_range(origin, Vector3(0.0, 0.0, INF), 7.0), "infinite position")
	assert_false(ConversionRules.is_within_range(origin, origin, NAN), "nan range")
	assert_false(ConversionRules.is_within_range(origin, origin, INF), "infinite range")
	assert_false(ConversionRules.is_within_range(origin, origin, 5.0, NAN), "nan tolerance")


func test_timing_and_cooldown_helpers() -> void:
	assert_true(ConversionRules.is_channel_complete(2.5, 2.5))
	assert_true(ConversionRules.is_channel_complete(3.0, 2.5))
	assert_false(ConversionRules.is_channel_complete(2.4, 2.5))
	assert_true(ConversionRules.is_channel_complete(2.5 - 0.00005, 2.5), "epsilon tolerance")
	assert_false(ConversionRules.is_channel_complete(1.0, 0.0), "zero channel never completes")
	assert_false(ConversionRules.is_channel_complete(1.0, -1.0), "negative channel never completes")
	assert_false(ConversionRules.is_channel_complete(NAN, 2.5), "nan elapsed")
	assert_false(ConversionRules.is_channel_complete(1.0, INF), "infinite channel")
	assert_almost_eq(ConversionRules.clamp_cooldown(-3.0), 0.0)
	assert_almost_eq(ConversionRules.clamp_cooldown(0.0), 0.0)
	assert_almost_eq(ConversionRules.clamp_cooldown(4.25), 4.25)
	assert_almost_eq(ConversionRules.clamp_cooldown(NAN), 0.0)
	assert_almost_eq(ConversionRules.clamp_cooldown(INF), 0.0)
	assert_true(ConversionRules.should_revert(0.5, 0.5), "exact expiry")
	assert_true(ConversionRules.should_revert(0.1, 0.2), "overshoot expiry")
	assert_true(ConversionRules.should_revert(0.0, 0.1), "already expired")
	assert_false(ConversionRules.should_revert(0.5, 0.4))
	assert_false(ConversionRules.should_revert(INF, 1.0), "infinite remaining never reverts")
	assert_false(ConversionRules.should_revert(NAN, 1.0), "nan remaining never reverts")
	assert_almost_eq(ConversionRules.roll_cooldown(16.0, 16.0, 1.0), 15.0)
	assert_almost_eq(ConversionRules.roll_cooldown(16.0, 0.5, 1.0), 0.0, 0.001, "never below zero")
	assert_almost_eq(ConversionRules.roll_cooldown(3.0, 3.0, 1.0), 2.0)
	assert_almost_eq(ConversionRules.roll_cooldown(16.0, 20.0, 1.0), 15.0, 0.001, "capped then rolled")
	assert_almost_eq(ConversionRules.roll_cooldown(16.0, 20.0, 0.0), 16.0, 0.001, "capped to ceiling")
	assert_almost_eq(ConversionRules.roll_cooldown(16.0, 5.0, 0.0), 5.0)
	assert_almost_eq(ConversionRules.roll_cooldown(16.0, 5.0, -2.0), 5.0, 0.001, "negative delta ignored")
	assert_almost_eq(ConversionRules.roll_cooldown(0.0, 5.0, 1.0), 0.0, 0.001, "zero ceiling")


func test_reason_constants_are_complete_and_distinct() -> void:
	var expected: Dictionary = {
		"REASON_INVALID_PRIEST": &"invalid_priest",
		"REASON_NOT_OWNER": &"not_owner",
		"REASON_PRIEST_DEAD": &"priest_dead",
		"REASON_NOT_A_PRIEST": &"not_a_priest",
		"REASON_PRIEST_CHANNELING": &"priest_channeling",
		"REASON_COOLDOWN": &"cooldown",
		"REASON_INVALID_TARGET": &"invalid_target",
		"REASON_TARGET_NOT_ENEMY": &"target_not_enemy",
		"REASON_TARGET_DEAD": &"target_dead",
		"REASON_TARGET_NOT_CONVERTIBLE": &"target_not_convertible",
		"REASON_TARGET_RESERVED": &"target_reserved",
		"REASON_TARGET_CONVERTED": &"target_converted",
		"REASON_OUT_OF_RANGE": &"out_of_range",
		"REASON_ORDER_CHANGED": &"order_changed",
		"REASON_TARGET_OUT_OF_RANGE": &"target_out_of_range",
		"REASON_TARGET_DIED": &"target_died",
		"REASON_PRIEST_DIED": &"priest_died",
		"REASON_TARGET_OWNER_CHANGED": &"target_owner_changed",
	}
	var rules_script: GDScript = load("res://scripts/domain/combat/conversion_rules.gd") as GDScript
	assert_not_null(rules_script)
	if rules_script == null:
		return
	var constants: Dictionary = rules_script.get_script_constant_map()
	var seen: Dictionary = {}
	for name: String in expected.keys():
		assert_true(constants.has(name), "missing constant %s" % name)
		var value: StringName = constants.get(name, &"") as StringName
		assert_eq(value, expected[name] as StringName, "value of %s" % name)
		assert_false(seen.has(value), "duplicate reason %s" % String(value))
		seen[value] = true
	assert_eq(seen.size(), 18)


func test_definition_defaults_stay_valid() -> void:
	var definition: UnitDefinition = _valid_definition()
	assert_eq(definition.validate().size(), 0, "default definition valid: %s" % str(definition.validate()))
	assert_false(definition.can_convert)
	assert_almost_eq(definition.conversion_range, 7.0)
	assert_almost_eq(definition.conversion_channel_seconds, 2.5)
	assert_almost_eq(definition.conversion_cooldown_seconds, 16.0)
	assert_almost_eq(definition.conversion_duration_seconds, 30.0)
	assert_almost_eq(definition.conversion_interrupt_cooldown_seconds, 3.0)
	var archer: UnitDefinition = load("res://data/units/archer.tres") as UnitDefinition
	assert_eq(archer.validate().size(), 0)
	assert_false(archer.can_convert)


func test_definition_rejects_negative_conversion_fields() -> void:
	var cases: Array = [
		["conversion_range", -0.1],
		["conversion_channel_seconds", -1.0],
		["conversion_cooldown_seconds", -0.5],
		["conversion_duration_seconds", -2.0],
		["conversion_interrupt_cooldown_seconds", -0.5],
	]
	for entry: Array in cases:
		var definition: UnitDefinition = _valid_definition()
		var field: String = String(entry[0])
		definition.set(field, float(entry[1]))
		var errors: PackedStringArray = definition.validate()
		assert_true(_errors_mention(errors, field), "negative %s must error: %s" % [field, str(errors)])
		var convert_errors: PackedStringArray
		definition.can_convert = true
		convert_errors = definition.validate()
		assert_true(
			_errors_mention(convert_errors, field),
			"negative %s rejected on converter too" % field
		)
	# Zero values are allowed for non-converters (legacy units untouched).
	var legacy: UnitDefinition = _valid_definition()
	legacy.conversion_range = 0.0
	legacy.conversion_channel_seconds = 0.0
	legacy.conversion_cooldown_seconds = 0.0
	legacy.conversion_duration_seconds = 0.0
	legacy.conversion_interrupt_cooldown_seconds = 0.0
	assert_eq(legacy.validate().size(), 0, "non-converter zero profile valid")


func test_definition_requires_convert_profile_when_can_convert() -> void:
	var definition: UnitDefinition = _valid_definition()
	definition.can_convert = true
	assert_eq(definition.validate().size(), 0, "defaults already satisfy converter profile")
	definition.conversion_range = 0.5
	assert_true(
		_errors_mention(definition.validate(), "conversion_range"),
		"range below 1.0 rejected"
	)
	definition.conversion_range = 1.0
	assert_eq(definition.validate().size(), 0, "range 1.0 accepted")
	definition.conversion_range = 0.0
	assert_true(_errors_mention(definition.validate(), "conversion_range"), "zero range rejected")
	definition.conversion_range = 7.0
	definition.conversion_channel_seconds = 0.0
	assert_true(
		_errors_mention(definition.validate(), "conversion_channel_seconds"),
		"zero channel rejected for converter"
	)
	definition.conversion_channel_seconds = 2.5
	definition.conversion_duration_seconds = 0.0
	assert_true(
		_errors_mention(definition.validate(), "conversion_duration_seconds"),
		"zero duration rejected for converter"
	)
	definition.conversion_duration_seconds = 30.0
	definition.conversion_cooldown_seconds = 0.0
	definition.conversion_interrupt_cooldown_seconds = 0.0
	assert_eq(definition.validate().size(), 0, "zero cooldowns allowed")
	definition.conversion_cooldown_seconds = 16.0
	definition.conversion_interrupt_cooldown_seconds = 3.0
	assert_eq(definition.validate().size(), 0)


func test_priest_resource_matches_contract() -> void:
	var priest: UnitDefinition = load(PRIEST_PATH) as UnitDefinition
	assert_not_null(priest, "priest.tres loads")
	if priest == null:
		return
	assert_eq(priest.validate().size(), 0, "priest valid: %s" % str(priest.validate()))
	assert_eq(priest.unit_id, &"unit.priest")
	assert_eq(priest.display_name, "Priest")
	assert_eq(priest.model_key, &"unit.priest")
	assert_eq(priest.role, &"support")
	assert_eq(priest.movement_domain, &"land")
	assert_almost_eq(priest.max_health, 90.0)
	assert_almost_eq(priest.move_speed, 4.8)
	assert_almost_eq(priest.attack_damage, 8.0)
	assert_almost_eq(priest.attack_range, 5.0)
	assert_almost_eq(priest.attack_interval, 1.6)
	assert_almost_eq(priest.gather_rate, 0.0)
	assert_eq(priest.carry_capacity, 0)
	assert_almost_eq(priest.build_power, 0.0)
	assert_eq(priest.wood_cost, 35)
	assert_eq(priest.stone_cost, 0)
	assert_eq(priest.gold_cost, 30)
	assert_eq(priest.food_cost, 0)
	assert_eq(priest.iron_cost, 0)
	assert_eq(priest.mana_cost, 0)
	assert_almost_eq(priest.train_time_seconds, 22.0)
	assert_eq(priest.population_cost, 2)
	assert_eq(priest.damage_type, &"magic")
	assert_eq(priest.armor_type, &"light")
	assert_eq(priest.preferred_formation, &"loose")
	assert_true(priest.can_convert)
	assert_almost_eq(priest.conversion_range, 7.0)
	assert_almost_eq(priest.conversion_channel_seconds, 2.5)
	assert_almost_eq(priest.conversion_cooldown_seconds, 16.0)
	assert_almost_eq(priest.conversion_duration_seconds, 30.0)
	assert_almost_eq(priest.conversion_interrupt_cooldown_seconds, 3.0)
	assert_true(ConversionRules.is_convertible_unit(priest) == false, "priest immune to conversion")
