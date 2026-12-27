extends "res://tests/framework/test_case.gd"
## Domain tests for CombatRules, combat stat validation and hero combat resources.

const KNIGHT_PATH: String = "res://data/heroes/knight.tres"
const VANGUARD_PATH: String = "res://data/heroes/vanguard.tres"


func test_knight_and_vanguard_resources_have_combat_stats() -> void:
	var knight: HeroDefinition = load(KNIGHT_PATH) as HeroDefinition
	assert_not_null(knight, "knight.tres should load as HeroDefinition")
	if knight != null:
		assert_eq(knight.hero_id, &"hero.knight")
		assert_almost_eq(knight.attack_damage, 18.0)
		assert_almost_eq(knight.attack_range, 1.9)
		assert_almost_eq(knight.attack_interval, 0.9)
		assert_true(knight.is_valid(), "knight definition should validate: %s" % str(knight.validate()))

	var vanguard: HeroDefinition = load(VANGUARD_PATH) as HeroDefinition
	assert_not_null(vanguard, "vanguard.tres should load as HeroDefinition")
	if vanguard == null:
		return
	assert_eq(vanguard.hero_id, &"hero.vanguard")
	assert_eq(vanguard.display_name, "Vanguard")
	assert_almost_eq(vanguard.max_health, 420.0)
	assert_almost_eq(vanguard.move_speed, 4.6)
	assert_almost_eq(vanguard.arrival_distance, 0.35)
	assert_almost_eq(vanguard.attack_damage, 12.0)
	assert_almost_eq(vanguard.attack_range, 1.9)
	assert_almost_eq(vanguard.attack_interval, 1.1)
	assert_true(vanguard.is_valid(), "vanguard definition should validate: %s" % str(vanguard.validate()))


func test_combat_stat_validation_rejects_non_positive_values() -> void:
	var base: HeroDefinition = _valid_definition()
	assert_true(base.is_valid(), "baseline definition should be valid: %s" % str(base.validate()))

	var definition: HeroDefinition = _valid_definition()
	definition.attack_damage = 0.0
	_assert_has_error(definition, "attack_damage")

	definition = _valid_definition()
	definition.attack_damage = -5.0
	_assert_has_error(definition, "attack_damage")

	definition = _valid_definition()
	definition.attack_range = 0.0
	_assert_has_error(definition, "attack_range")

	definition = _valid_definition()
	definition.attack_range = -1.0
	_assert_has_error(definition, "attack_range")

	definition = _valid_definition()
	definition.attack_interval = 0.0
	_assert_has_error(definition, "attack_interval")

	definition = _valid_definition()
	definition.attack_interval = -0.5
	_assert_has_error(definition, "attack_interval")


func test_flat_distance_uses_xz_plane_only() -> void:
	assert_almost_eq(CombatRules.flat_distance(Vector3.ZERO, Vector3(3.0, 0.0, 4.0)), 5.0)
	assert_almost_eq(CombatRules.flat_distance(Vector3(1.0, 0.0, 1.0), Vector3(1.0, 99.0, 1.0)), 0.0, 0.0001, "height difference must be ignored")
	assert_almost_eq(CombatRules.flat_distance(Vector3(-2.0, 5.0, 7.0), Vector3(1.0, -3.0, 3.0)), 5.0)


func test_is_in_attack_range_boundaries_and_invalid_ranges() -> void:
	var origin := Vector3(0.0, 0.0, 0.0)
	assert_true(CombatRules.is_in_attack_range(origin, Vector3(1.9, 0.0, 0.0), 1.9), "exact range edge is inclusive")
	assert_true(CombatRules.is_in_attack_range(origin, Vector3(0.0, 50.0, 1.0), 1.9), "height must not affect range")
	assert_false(CombatRules.is_in_attack_range(origin, Vector3(1.91, 0.0, 0.0), 1.9))
	assert_false(CombatRules.is_in_attack_range(origin, Vector3.ZERO, 0.0), "zero range is invalid")
	assert_false(CombatRules.is_in_attack_range(origin, Vector3(0.1, 0.0, 0.0), 0.0))
	assert_false(CombatRules.is_in_attack_range(origin, origin, -1.0), "negative range is invalid")
	assert_false(CombatRules.is_in_attack_range(origin, origin, NAN))
	assert_false(CombatRules.is_in_attack_range(Vector3(NAN, 0.0, 0.0), origin, 2.0))


func test_is_hostile_requires_two_distinct_non_zero_owners() -> void:
	assert_true(CombatRules.is_hostile(1, 2))
	assert_true(CombatRules.is_hostile(2, 1))
	assert_false(CombatRules.is_hostile(1, 1))
	assert_false(CombatRules.is_hostile(0, 1), "owner 0 is not a valid combatant")
	assert_false(CombatRules.is_hostile(1, 0))
	assert_false(CombatRules.is_hostile(0, 0))


func test_compute_damage_reads_definition_and_guards_invalid_values() -> void:
	var definition: HeroDefinition = _valid_definition()
	assert_almost_eq(CombatRules.compute_damage(definition), 25.0)
	assert_almost_eq(CombatRules.compute_damage(null), 0.0, 0.001, "null definition deals no damage")

	definition.attack_damage = 0.0
	assert_almost_eq(CombatRules.compute_damage(definition), 0.0)
	definition.attack_damage = -10.0
	assert_almost_eq(CombatRules.compute_damage(definition), 0.0)
	definition.attack_damage = NAN
	assert_almost_eq(CombatRules.compute_damage(definition), 0.0)

	var knight: HeroDefinition = load(KNIGHT_PATH) as HeroDefinition
	assert_almost_eq(CombatRules.compute_damage(knight), 18.0)
	var vanguard: HeroDefinition = load(VANGUARD_PATH) as HeroDefinition
	assert_almost_eq(CombatRules.compute_damage(vanguard), 12.0)


func _valid_definition() -> HeroDefinition:
	var definition := HeroDefinition.new()
	definition.hero_id = &"hero.test"
	definition.display_name = "Test Hero"
	definition.max_health = 120.0
	definition.move_speed = 4.0
	definition.arrival_distance = 0.3
	definition.attack_damage = 25.0
	definition.attack_range = 1.8
	definition.attack_interval = 1.0
	return definition


func _assert_has_error(definition: HeroDefinition, expected_fragment: String) -> void:
	var errors: PackedStringArray = definition.validate()
	var found: bool = false
	for error: String in errors:
		if error.contains(expected_fragment):
			found = true
	assert_true(found, "expected validation error containing '%s', got %s" % [expected_fragment, str(errors)])
	assert_false(definition.is_valid())
