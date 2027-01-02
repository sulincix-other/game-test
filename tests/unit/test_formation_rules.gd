extends "res://tests/framework/test_case.gd"
## Formation stat identity: Line defends (-10% damage taken, -5% speed), Column
## marches fast with reduced combat damage (+12% speed, -15% damage), Wedge
## keeps charge damage (+15%, +10% damage taken), Loose resists AoE/siege
## (0.65x) while taking extra melee damage (1.15x).


func _unit_def(role: StringName, damage_type: StringName) -> UnitDefinition:
	var definition := UnitDefinition.new()
	definition.unit_id = &"unit.formation_test_%s_%s" % [String(role), String(damage_type)]
	definition.display_name = "Formation Dummy"
	definition.role = role
	definition.damage_type = damage_type
	definition.model_key = &"unit.militia"
	return definition


func test_formation_modifiers_match_balance_targets() -> void:
	assert_almost_eq(FormationRules.get_move_speed_multiplier(&"line"), 0.95, 0.0001)
	assert_almost_eq(FormationRules.get_armor_multiplier(&"line"), 0.9, 0.0001)
	assert_almost_eq(FormationRules.get_move_speed_multiplier(&"column"), 1.12, 0.0001)
	assert_almost_eq(FormationRules.get_damage_multiplier(&"column"), 0.85, 0.0001)
	assert_almost_eq(FormationRules.get_damage_multiplier(&"wedge"), 1.15, 0.0001)
	assert_almost_eq(FormationRules.get_armor_multiplier(&"wedge"), 1.1, 0.0001)
	assert_almost_eq(FormationRules.get_melee_armor_multiplier(&"loose"), 1.15, 0.0001)
	assert_almost_eq(FormationRules.get_siege_armor_multiplier(&"loose"), 0.65, 0.0001)
	var loose_effects: Dictionary = FormationEffectsRules.get_formation_effects(&"loose")
	assert_almost_eq(float(loose_effects.get("siege_armor_multiplier", 0.0)), 0.65, 0.0001)
	assert_almost_eq(float(loose_effects.get("melee_armor_multiplier", 0.0)), 1.15, 0.0001)


func test_loose_damage_taken_depends_on_attacker_and_damage_type() -> void:
	var siege: UnitDefinition = _unit_def(&"siege", &"siege")
	var infantry: UnitDefinition = _unit_def(&"infantry", &"slash")
	var archer: UnitDefinition = _unit_def(&"ranged", &"pierce")
	var mage: UnitDefinition = _unit_def(&"support", &"magic")
	assert_almost_eq(
		FormationEffectsRules.get_damage_taken_multiplier(&"loose", siege, &"siege"), 0.65, 0.0001,
		"loose resists siege damage"
	)
	assert_almost_eq(
		FormationEffectsRules.get_damage_taken_multiplier(&"loose", mage, &"magic"), 0.65, 0.0001,
		"loose resists AoE magic"
	)
	assert_almost_eq(
		FormationEffectsRules.get_damage_taken_multiplier(&"loose", infantry, &"slash"), 1.15, 0.0001,
		"loose is weaker in melee"
	)
	assert_almost_eq(
		FormationEffectsRules.get_damage_taken_multiplier(&"loose", archer, &"pierce"), 1.0, 0.0001,
		"loose ranged neutral"
	)
	assert_almost_eq(
		FormationEffectsRules.get_damage_taken_multiplier(&"line", infantry, &"slash"), 0.9, 0.0001,
		"line takes 10% less damage"
	)
	assert_almost_eq(
		FormationEffectsRules.get_damage_taken_multiplier(&"bogus", infantry, &"slash"), 0.9, 0.0001,
		"unknown formation normalizes to line"
	)


func test_unit_tracks_formation_id_and_multipliers() -> void:
	var definition: UnitDefinition = SkirmishContentRegistry.get_unit_definition(&"unit.militia")
	assert_not_null(definition, "militia definition exists")
	if definition == null:
		return
	var unit := SkirmishUnitEntity.new()
	unit.setup(9701, definition, 1)
	add_root_node(unit)
	assert_eq(unit.get_formation_id(), FormationRules.normalize(definition.preferred_formation))
	unit.set_formation_id(&"loose")
	unit.set_formation_multipliers(Vector4(
		FormationRules.get_move_speed_multiplier(&"loose"),
		FormationRules.get_range_multiplier(&"loose"),
		FormationRules.get_damage_multiplier(&"loose"),
		FormationRules.get_armor_multiplier(&"loose")
	))
	assert_eq(unit.get_formation_id(), &"loose", "unit records loose formation")
	assert_almost_eq(unit._formation_move_multiplier, 0.95, 0.0001)
	assert_almost_eq(unit._formation_damage_multiplier, 0.95, 0.0001)
