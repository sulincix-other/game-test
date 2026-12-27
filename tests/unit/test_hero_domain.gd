extends "res://tests/framework/test_case.gd"
## Pure domain tests for HeroDefinition and HeroState.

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


func test_hero_state_starts_full_and_tracks_owner() -> void:
	var state := HeroState.new(_valid_definition(), 7)
	assert_eq(state.owner_peer_id, 7)
	assert_almost_eq(state.get_current_health(), 120.0)
	assert_almost_eq(state.get_max_health(), 120.0)
	assert_true(state.is_alive())


func test_hero_state_damage_heal_and_death_signals() -> void:
	var state := HeroState.new(_valid_definition(), 2)
	var health_events: Array[Vector2] = []
	var death_count: Array[int] = [0]
	state.health_changed.connect(func(current: float, maximum: float) -> void:
		health_events.append(Vector2(current, maximum))
	)
	state.died.connect(func() -> void:
		death_count[0] += 1
	)

	state.apply_damage(30.0)
	assert_almost_eq(state.get_current_health(), 90.0)
	assert_eq(health_events.size(), 1)
	assert_eq(health_events[0], Vector2(90.0, 120.0))

	state.apply_damage(0.0)
	state.apply_damage(-25.0)
	assert_eq(health_events.size(), 1, "non-positive damage must be ignored")

	state.heal(50.0)
	assert_almost_eq(state.get_current_health(), 120.0, 0.001, "healing clamps to max health")
	assert_eq(health_events.size(), 2)

	state.heal(10.0)
	assert_eq(health_events.size(), 2, "healing at full health emits nothing")

	state.apply_damage(500.0)
	assert_almost_eq(state.get_current_health(), 0.0)
	assert_false(state.is_alive())
	assert_eq(death_count[0], 1)
	assert_eq(health_events.size(), 3)

	state.apply_damage(10.0)
	state.heal(20.0)
	assert_almost_eq(state.get_current_health(), 0.0)
	assert_eq(death_count[0], 1)
	assert_eq(health_events.size(), 3, "dead hero ignores further damage and heal")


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
