extends "res://tests/framework/test_case.gd"
## Unit tests for the 6 damage × 5 armor DamageMatrix and legacy parity.

const SPEARMAN_PATH: String = "res://data/units/spearman.tres"
const KNIGHT_PATH: String = "res://data/heroes/knight.tres"


func test_matrix_has_six_damage_types_and_five_armor_types() -> void:
	assert_eq(DamageMatrix.DAMAGE_TYPES.size(), 6)
	assert_eq(DamageMatrix.ARMOR_TYPES.size(), 5)
	assert_eq(DamageMatrix.DAMAGE_TYPES, [&"pierce", &"slash", &"blunt", &"siege", &"magic", &"fire"])
	assert_eq(DamageMatrix.ARMOR_TYPES, [&"light", &"medium", &"heavy", &"fortified", &"ethereal"])
	var matrix: Dictionary = DamageMatrix.get_matrix()
	assert_eq(matrix.size(), 6)
	for damage_type: StringName in DamageMatrix.DAMAGE_TYPES:
		var row: Dictionary = DamageMatrix.get_row(damage_type)
		assert_eq(row.size(), 5, "row %s must cover every armor type" % damage_type)
		for armor_type: StringName in DamageMatrix.ARMOR_TYPES:
			var value: float = DamageMatrix.get_multiplier(damage_type, armor_type)
			assert_true(is_finite(value) and value > 0.0, "%s × %s must be positive" % [damage_type, armor_type])
			assert_almost_eq(float(row.get(armor_type, -1.0)), value)
			assert_true(DamageMatrix.is_valid_damage_type(damage_type))
			assert_true(DamageMatrix.is_valid_armor_type(armor_type))


func test_matrix_is_a_defensive_copy() -> void:
	var first: Dictionary = DamageMatrix.get_matrix()
	(first[&"slash"] as Dictionary)[&"light"] = 99.0
	assert_almost_eq(DamageMatrix.get_multiplier(&"slash", &"light"), 1.0, 0.0001, "mutating a copy must not change the table")
	var row: Dictionary = DamageMatrix.get_row(&"slash")
	row[&"light"] = -5.0
	assert_almost_eq(DamageMatrix.get_multiplier(&"slash", &"light"), 1.0)


func test_expected_counter_cells() -> void:
	assert_almost_eq(DamageMatrix.get_multiplier(&"slash", &"light"), 1.0)
	assert_almost_eq(DamageMatrix.get_multiplier(&"pierce", &"heavy"), 0.7)
	assert_almost_eq(DamageMatrix.get_multiplier(&"blunt", &"heavy"), 1.25)
	assert_almost_eq(DamageMatrix.get_multiplier(&"siege", &"fortified"), 1.5)
	assert_almost_eq(DamageMatrix.get_multiplier(&"magic", &"ethereal"), 1.4)
	assert_almost_eq(DamageMatrix.get_multiplier(&"fire", &"light"), 1.2)
	assert_almost_eq(DamageMatrix.get_multiplier(&"slash", &"fortified"), 0.5)


func test_unknown_types_fall_back_to_neutral() -> void:
	assert_false(DamageMatrix.is_valid_damage_type(&"poison"))
	assert_false(DamageMatrix.is_valid_armor_type(&"wooden"))
	assert_almost_eq(DamageMatrix.get_multiplier(&"poison", &"light"), 1.0)
	assert_almost_eq(DamageMatrix.get_multiplier(&"slash", &"wooden"), 1.0)
	assert_almost_eq(DamageMatrix.get_multiplier(&"nonsense", &"nonsense"), 1.0)


func test_compute_damage_guards_invalid_inputs() -> void:
	assert_almost_eq(DamageMatrix.compute_damage(20.0, &"slash", &"light"), 20.0)
	assert_almost_eq(DamageMatrix.compute_damage(20.0, &"siege", &"fortified"), 30.0)
	assert_almost_eq(DamageMatrix.compute_damage(20.0, &"blunt", &"heavy", 1.5), 37.5)
	assert_almost_eq(DamageMatrix.compute_damage(0.0, &"slash", &"light"), 0.0)
	assert_almost_eq(DamageMatrix.compute_damage(-10.0, &"slash", &"light"), 0.0)
	assert_almost_eq(DamageMatrix.compute_damage(NAN, &"slash", &"light"), 0.0)
	assert_almost_eq(DamageMatrix.compute_damage(20.0, &"slash", &"light", 0.0), 20.0, 0.0001, "invalid bonus is neutral")
	assert_almost_eq(DamageMatrix.compute_damage(20.0, &"slash", &"light", NAN), 20.0, 0.0001)


func test_legacy_parity_for_existing_unit_and_hero_definitions() -> void:
	var spearman: UnitDefinition = load(SPEARMAN_PATH) as UnitDefinition
	var knight: HeroDefinition = load(KNIGHT_PATH) as HeroDefinition
	assert_not_null(spearman)
	assert_not_null(knight)
	if spearman == null or knight == null:
		return
	var result: Dictionary = DamageMatrix.resolve(spearman, spearman, 14.0)
	assert_almost_eq(float(result["damage"]), 14.0, 0.0001, "legacy slash × light must stay 1.0")
	assert_almost_eq(float(result["matrix_multiplier"]), 1.0)
	assert_almost_eq(float(result["tag_multiplier"]), 1.0, 0.0001, "empty tag bonuses must stay neutral")
	assert_almost_eq(float(result["raw_damage"]), 14.0)
	assert_eq(result["damage_type"], &"slash")
	assert_eq(result["armor_type"], &"light")
	var bare: Dictionary = DamageMatrix.resolve(UnitDefinition.new(), UnitDefinition.new(), 25.0)
	assert_almost_eq(float(bare["damage"]), 25.0, 0.0001)
	var null_result: Dictionary = DamageMatrix.resolve(null, null, 10.0)
	assert_almost_eq(float(null_result["damage"]), 10.0, 0.0001)
	var zero_result: Dictionary = DamageMatrix.resolve(spearman, spearman, -5.0)
	assert_almost_eq(float(zero_result["damage"]), 0.0)
	var knight_hit: Dictionary = DamageMatrix.resolve(spearman, knight, 14.0)
	assert_almost_eq(float(knight_hit["matrix_multiplier"]), 0.8, 0.0001, "data-driven knight armor is heavy (slash × heavy = 0.8)")
	assert_almost_eq(float(knight_hit["damage"]), 11.2, 0.001)


func test_resolve_combines_matrix_tag_bonus_and_context() -> void:
	var attacker: Dictionary = {
		"display_name": "Pikeman",
		"damage_type": &"blunt",
		"bonus_damage_by_tag": {"cavalry": 1.5, &"heavy": 2.0},
	}
	var target: Dictionary = {
		"display_name": "Cavalry",
		"armor_type": &"heavy",
		"tags": [&"cavalry", &"mounted", &"heavy"],
	}
	var result: Dictionary = DamageMatrix.resolve(attacker, target, 20.0, {
		"attacker_id": 7,
		"target_id": 9,
		"ability_id": &"ability.rally_cry",
		"bonus_multiplier": 1.1,
	})
	assert_almost_eq(float(result["matrix_multiplier"]), 1.25)
	assert_almost_eq(float(result["tag_multiplier"]), 3.0, 0.0001, "matching tags multiply (1.5 × 2.0)")
	assert_almost_eq(float(result["bonus_multiplier"]), 1.1)
	assert_almost_eq(float(result["damage"]), 20.0 * 1.25 * 3.0 * 1.1, 0.001)
	assert_almost_eq(float(result["raw_damage"]), 20.0)
	assert_almost_eq(float(result["total_multiplier"]), 1.25 * 3.0 * 1.1, 0.0001)
	assert_eq(int(result["attacker_id"]), 7)
	assert_eq(int(result["target_id"]), 9)
	assert_eq(result["ability_id"], &"ability.rally_cry")
	assert_eq(result["damage_type"], &"blunt")
	assert_eq(result["armor_type"], &"heavy")


func test_resolve_context_overrides_and_hit_payload() -> void:
	var attacker: Dictionary = {"damage_type": &"slash", "bonus_damage_by_tag": {}}
	var target: Dictionary = {"armor_type": &"light"}
	var result: Dictionary = DamageMatrix.resolve(attacker, target, 30.0, {
		"damage_type": &"fire",
		"armor_type": &"ethereal",
		"attacker_id": 3,
		"target_id": 4,
	})
	assert_eq(result["damage_type"], &"fire")
	assert_eq(result["armor_type"], &"ethereal")
	assert_almost_eq(float(result["matrix_multiplier"]), 0.65)
	assert_almost_eq(float(result["damage"]), 19.5)
	assert_eq(DamageMatrix.read_damage_type({"damage_type": "slash"}), &"slash")
	assert_eq(DamageMatrix.read_armor_type({"armor_type": "fortified"}), &"fortified")
	assert_eq(DamageMatrix.read_damage_type({"damage_type": &"bogus"}), &"slash")
	var payload: Dictionary = DamageMatrix.to_hit_payload(result)
	for key: String in ["attacker_id", "target_id", "damage", "raw_damage", "damage_type", "armor_type", "matrix_multiplier", "tag_multiplier", "ability_id"]:
		assert_true(payload.has(key), "combat_hit payload must include %s" % key)
	assert_almost_eq(float(payload["damage"]), 19.5)
	assert_eq(int(payload["attacker_id"]), 3)
