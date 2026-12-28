extends "res://tests/framework/test_case.gd"
## Pure domain tests for HeroDefinition validation and content stats.

const KNIGHT_PATH: String = "res://data/heroes/knight.tres"


func test_knight_definition_loads_and_is_valid() -> void:
	var knight: HeroDefinition = load(KNIGHT_PATH) as HeroDefinition
	assert_not_null(knight, "knight.tres should load as HeroDefinition")
	if knight == null:
		return
	assert_eq(knight.hero_id, &"hero.knight")
	assert_eq(knight.display_name, "Knight")
	assert_almost_eq(knight.max_health, 520.0)
	assert_almost_eq(knight.move_speed, 5.5)
	assert_almost_eq(knight.arrival_distance, 0.35)
	assert_true(knight.is_valid(), "knight definition should validate")


func test_definition_validation_rejects_bad_values() -> void:
	var empty := HeroDefinition.new()
	assert_true(empty.validate().size() >= 2, "empty definition should report id and name")
	assert_false(empty.is_valid())

	var definition: HeroDefinition = _valid_definition()
	definition.hero_id = &""
	_assert_has_error(definition, "hero_id")

	definition = _valid_definition()
	definition.display_name = "   "
	_assert_has_error(definition, "display_name")

	definition = _valid_definition()
	definition.max_health = 0.0
	_assert_has_error(definition, "max_health")

	definition = _valid_definition()
	definition.move_speed = -1.0
	_assert_has_error(definition, "move_speed")

	definition = _valid_definition()
	definition.arrival_distance = 0.0
	_assert_has_error(definition, "arrival_distance")


func _valid_definition() -> HeroDefinition:
	var definition := HeroDefinition.new()
	definition.hero_id = &"hero.test"
	definition.display_name = "Test Hero"
	definition.max_health = 120.0
	definition.move_speed = 4.0
	definition.arrival_distance = 0.3
	return definition


func _assert_has_error(definition: HeroDefinition, expected_fragment: String) -> void:
	var errors: PackedStringArray = definition.validate()
	var found: bool = false
	for error: String in errors:
		if error.contains(expected_fragment):
			found = true
	assert_true(found, "expected validation error containing '%s', got %s" % [expected_fragment, str(errors)])
	assert_false(definition.is_valid())
