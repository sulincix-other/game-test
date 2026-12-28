extends "res://tests/framework/test_case.gd"
## Unit tests for HeroSkillRules: skill lists per hero/nation, ability data
## resolution, mount multiplier, geometry, formation slots, targeting helpers,
## cooldown math and determinism.

const NATION_HERO_SKILLS: Dictionary = {
	&"hero.aurelith_dawnmarshal": &"ability.dawn_benediction",
	&"hero.dunescar_sandblade": &"ability.sandstorm",
	&"hero.ironvale_warden": &"ability.iron_oath",
	&"hero.thornwood_huntmaster": &"ability.hawkeye_volley",
}
const LEGACY_HEROES: Array[StringName] = [
	&"hero.knight", &"hero.vanguard", &"hero.crimson_knight",
]


func test_universal_skills_for_every_hero_and_legacy() -> void:
	var expected_universal: Array[StringName] = [
		&"ability.warhorse", &"ability.mend_allies", &"ability.call_retinue",
	]
	assert_eq(HeroSkillRules.UNIVERSAL_SKILL_IDS, expected_universal)
	for hero_id: StringName in NATION_HERO_SKILLS.keys():
		var ids: Array[StringName] = HeroSkillRules.get_skill_ids_for_hero(hero_id)
		assert_eq(ids.size(), 4, "%s gets 3 universal + 1 nation skill" % String(hero_id))
		assert_eq(ids[0], &"ability.warhorse")
		assert_eq(ids[1], &"ability.mend_allies")
		assert_eq(ids[2], &"ability.call_retinue")
		assert_eq(ids[3], NATION_HERO_SKILLS[hero_id])
	for legacy_id: StringName in LEGACY_HEROES:
		assert_eq(HeroSkillRules.get_skill_ids_for_hero(legacy_id), expected_universal, "%s gets universal skills" % String(legacy_id))
		assert_eq(HeroSkillRules.get_nation_skill_id(legacy_id), &"")
	assert_eq(HeroSkillRules.get_skill_ids_for_hero(&"hero.unknown"), expected_universal)
	assert_true(HeroSkillRules.get_skill_ids_for_hero(&"").is_empty(), "empty hero id has no skills")


func test_nation_skill_mapping_accepts_hero_and_nation_ids() -> void:
	assert_eq(HeroSkillRules.get_nation_skill_id(&"hero.aurelith_dawnmarshal"), &"ability.dawn_benediction")
	assert_eq(HeroSkillRules.get_nation_skill_id(&"nation.aurelith"), &"ability.dawn_benediction")
	assert_eq(HeroSkillRules.get_nation_skill_id(&"hero.dunescar_sandblade"), &"ability.sandstorm")
	assert_eq(HeroSkillRules.get_nation_skill_id(&"nation.dunescar"), &"ability.sandstorm")
	assert_eq(HeroSkillRules.get_nation_skill_id(&"hero.ironvale_warden"), &"ability.iron_oath")
	assert_eq(HeroSkillRules.get_nation_skill_id(&"nation.ironvale"), &"ability.iron_oath")
	assert_eq(HeroSkillRules.get_nation_skill_id(&"hero.thornwood_huntmaster"), &"ability.hawkeye_volley")
	assert_eq(HeroSkillRules.get_nation_skill_id(&"nation.thornwood"), &"ability.hawkeye_volley")
	assert_eq(HeroSkillRules.get_nation_skill_id(&"nation.unknown"), &"")
	assert_eq(HeroSkillRules.get_nation_skill_id(&""), &"")
	# Every authored nation hero resolves through the real hero catalog.
	for hero_id: StringName in NationHeroCatalog.get_hero_ids():
		var expected: StringName = NATION_HERO_SKILLS.get(hero_id, &"")
		assert_eq(HeroSkillRules.get_nation_skill_id(hero_id), expected, "%s mapping matches catalog" % String(hero_id))


func test_all_skill_ids_resolve_to_valid_ability_definitions() -> void:
	var definitions: Dictionary = HeroSkillRules.load_skill_definitions()
	assert_eq(definitions.size(), HeroSkillRules.ALL_SKILL_IDS.size(), "all 7 skill .tres load")
	for ability_id: StringName in HeroSkillRules.ALL_SKILL_IDS:
		assert_true(HeroSkillRules.is_hero_skill(ability_id))
		var definition: AbilityDefinition = definitions.get(ability_id) as AbilityDefinition
		assert_not_null(definition, "%s has an AbilityDefinition" % String(ability_id))
		if definition == null:
			continue
		assert_eq(definition.ability_id, ability_id)
		assert_eq(definition.validate(), PackedStringArray(), "%s validates" % String(ability_id))
		assert_false(definition.display_name.strip_edges().is_empty())
		assert_false(definition.description.strip_edges().is_empty())
		assert_true(definition.cooldown > 0.0)
	assert_false(HeroSkillRules.is_hero_skill(&"ability.rally_cry"))
	assert_false(HeroSkillRules.is_hero_skill(&"ability.unknown"))
	assert_false(HeroSkillRules.is_hero_skill(&""))
	# Every skill of every authored hero resolves.
	for hero_id: StringName in NationHeroCatalog.get_hero_ids():
		for skill_id: StringName in HeroSkillRules.get_skill_ids_for_hero(hero_id):
			assert_true(definitions.has(skill_id), "%s of %s resolves" % [String(skill_id), String(hero_id)])


func test_ability_data_is_seeded_from_the_design_values() -> void:
	var definitions: Dictionary = HeroSkillRules.load_skill_definitions()
	var warhorse: AbilityDefinition = definitions.get(&"ability.warhorse") as AbilityDefinition
	var mend: AbilityDefinition = definitions.get(&"ability.mend_allies") as AbilityDefinition
	var retinue: AbilityDefinition = definitions.get(&"ability.call_retinue") as AbilityDefinition
	var benediction: AbilityDefinition = definitions.get(&"ability.dawn_benediction") as AbilityDefinition
	var sandstorm: AbilityDefinition = definitions.get(&"ability.sandstorm") as AbilityDefinition
	var oath: AbilityDefinition = definitions.get(&"ability.iron_oath") as AbilityDefinition
	var volley: AbilityDefinition = definitions.get(&"ability.hawkeye_volley") as AbilityDefinition
	assert_not_null(warhorse)
	assert_not_null(mend)
	assert_not_null(retinue)
	assert_not_null(benediction)
	assert_not_null(sandstorm)
	assert_not_null(oath)
	assert_not_null(volley)
	if warhorse == null or mend == null or retinue == null or benediction == null \
			or sandstorm == null or oath == null or volley == null:
		return
	assert_almost_eq(HeroSkillRules.resolve_mount_multiplier(warhorse), 1.45)
	assert_almost_eq(HeroSkillRules.resolve_mount_multiplier(warhorse), HeroSkillRules.MOUNTED_MOVE_SPEED_MULTIPLIER)
	assert_eq(HeroSkillRules.resolve_mount_multiplier(null), HeroSkillRules.MOUNTED_MOVE_SPEED_MULTIPLIER)
	assert_almost_eq(HeroSkillRules.resolve_mount_damage_taken_multiplier(warhorse), 1.25, 0.0001)
	assert_true(HeroSkillRules.resolve_mount_damage_taken_multiplier(warhorse) > 1.0,
		"mounted hero takes +25% damage (mount disadvantage)")
	assert_almost_eq(HeroSkillRules.resolve_mount_damage_taken_multiplier(null), 1.25, 0.0001)
	assert_true(warhorse.description.to_lower().contains("more damage"), "ability copy states the mount downside")
	var safe_mount: AbilityDefinition = warhorse.duplicate(true) as AbilityDefinition
	safe_mount.damage_taken_multiplier = 0.5
	assert_almost_eq(HeroSkillRules.resolve_mount_damage_taken_multiplier(safe_mount), 1.25, 0.0001)
	safe_mount.damage_taken_multiplier = 1.0
	assert_almost_eq(HeroSkillRules.resolve_mount_damage_taken_multiplier(safe_mount), 1.25, 0.0001)
	assert_eq(HeroSkillRules.get_skill_kind(warhorse), &"toggle")
	assert_eq(HeroSkillRules.get_skill_kind(mend), &"active")
	assert_eq(HeroSkillRules.get_skill_kind(retinue), &"active")
	# Mount multiplier falls back to the constant when data is neutral/invalid.
	var neutral: AbilityDefinition = warhorse.duplicate(true) as AbilityDefinition
	neutral.move_speed_multiplier = 1.0
	assert_almost_eq(HeroSkillRules.resolve_mount_multiplier(neutral), HeroSkillRules.MOUNTED_MOVE_SPEED_MULTIPLIER)
	neutral.move_speed_multiplier = -2.0
	assert_almost_eq(HeroSkillRules.resolve_mount_multiplier(neutral), HeroSkillRules.MOUNTED_MOVE_SPEED_MULTIPLIER)
	assert_almost_eq(warhorse.cooldown, 2.0)
	assert_eq(warhorse.effect_id, &"mount")
	assert_almost_eq(mend.radius, 6.0)
	assert_almost_eq(mend.heal_per_tick, 35.0)
	assert_almost_eq(mend.cooldown, 18.0)
	assert_eq(mend.effect_id, &"heal")
	assert_almost_eq(retinue.radius, 10.0)
	assert_almost_eq(retinue.cooldown, 12.0)
	assert_eq(retinue.effect_id, &"retinue")
	assert_almost_eq(benediction.radius, 8.0)
	assert_almost_eq(benediction.heal_per_tick, 70.0)
	assert_almost_eq(benediction.cooldown, 30.0)
	assert_almost_eq(sandstorm.radius, 6.0)
	assert_almost_eq(sandstorm.damage_per_tick, 40.0)
	assert_almost_eq(sandstorm.cooldown, 25.0)
	assert_eq(sandstorm.damage_type, &"pierce")
	assert_almost_eq(oath.radius, 6.0)
	assert_almost_eq(oath.secondary_radius, 5.0)
	assert_almost_eq(oath.heal_per_tick, 35.0)
	assert_almost_eq(oath.damage_per_tick, 25.0)
	assert_almost_eq(oath.cooldown, 28.0)
	assert_almost_eq(volley.cast_range, 14.0)
	assert_almost_eq(volley.radius, 3.5)
	assert_almost_eq(volley.damage_per_tick, 50.0)
	assert_almost_eq(volley.cooldown, 22.0)
	assert_eq(volley.target_type, &"ground")
	assert_almost_eq(HeroSkillRules.MOUNTED_MOVE_SPEED_MULTIPLIER, 1.45)
	assert_eq(HeroSkillRules.RETINUE_MAX_UNITS, 8)
	assert_almost_eq(HeroSkillRules.RETINUE_ENGAGE_RADIUS, 8.0)
	assert_almost_eq(HeroSkillRules.RETINUE_REISSUE_DISTANCE, 0.8)
	assert_almost_eq(HeroSkillRules.RETINUE_REISSUE_INTERVAL, 0.25)
	assert_almost_eq(HeroSkillRules.HAWKEYE_DEFAULT_FORWARD_DISTANCE, 8.0)


func test_retinue_slots_are_deterministic_and_behind_or_beside_the_hero() -> void:
	var origin := Vector3(10.0, 2.0, -4.0)
	# Facing +Z (yaw 0): forward = +Z, right = +X.
	var front_slot: Vector3 = HeroSkillRules.get_retinue_slot_position(origin, 0.0, 2)
	assert_almost_eq(front_slot.z, origin.z - 2.0, 0.001, "slot 2 sits behind a +Z facing hero")
	assert_almost_eq(front_slot.y, origin.y, 0.001, "slots keep hero height")
	var slot0: Vector3 = HeroSkillRules.get_retinue_slot_position(origin, 0.0, 0)
	assert_less_equal(slot0.z, origin.z, "flank slot never ahead of the hero")
	assert_true(slot0.x < origin.x, "slot 0 is on the hero's left when facing +Z")
	var slot1: Vector3 = HeroSkillRules.get_retinue_slot_position(origin, 0.0, 1)
	assert_true(slot1.x > origin.x, "slot 1 is on the hero's right")
	# Facing +X (yaw = PI/2): forward = +X, right = -Z; slot 4 is straight behind.
	var turned: Vector3 = HeroSkillRules.get_retinue_slot_position(origin, PI * 0.5, 4)
	assert_almost_eq(turned.x, origin.x - 2.6, 0.001, "rear slots rotate with hero yaw")
	assert_almost_eq(turned.z, origin.z, 0.001)
	assert_almost_eq(HeroSkillRules.get_hero_forward(PI * 0.5).x, 1.0, 0.001)
	assert_almost_eq(HeroSkillRules.get_hero_right(0.0).x, 1.0, 0.001)
	for index: int in range(HeroSkillRules.RETINUE_SLOT_OFFSETS.size()):
		var a: Vector3 = HeroSkillRules.get_retinue_slot_position(origin, 0.7, index)
		var b: Vector3 = HeroSkillRules.get_retinue_slot_position(origin, 0.7, index)
		assert_eq(a, b, "slot %d is deterministic" % index)
		assert_true(HeroSkillRules.planar_distance(origin, a) > 0.1, "slot %d is offset from origin" % index)
	# Slot indices wrap by slot count.
	assert_eq(
		HeroSkillRules.get_retinue_slot_position(origin, 0.7, 0),
		HeroSkillRules.get_retinue_slot_position(origin, 0.7, HeroSkillRules.RETINUE_SLOT_OFFSETS.size())
	)
	assert_almost_eq(HeroSkillRules.get_hero_forward_position(Vector3.ZERO, 0.0, 8.0).z, 8.0)
	assert_almost_eq(HeroSkillRules.get_hero_forward_position(Vector3.ZERO, PI * 0.5, 8.0).x, 8.0)


func test_radius_selection_candidates_and_bounds() -> void:
	var origin := Vector3.ZERO
	assert_true(HeroSkillRules.is_in_radius(origin, Vector3(3.0, 5.0, 4.0), 5.0), "radius is XZ distance")
	assert_false(HeroSkillRules.is_in_radius(origin, Vector3(5.01, 0.0, 0.0), 5.0))
	assert_false(HeroSkillRules.is_in_radius(origin, Vector3(NAN, 0.0, 0.0), 5.0))
	assert_false(HeroSkillRules.is_in_radius(origin, Vector3(1.0, 0.0, 0.0), -1.0))
	var candidates: Array[Dictionary] = [
		{"entity_id": 9, "position": Vector3(2.0, 0.0, 0.0)},
		{"entity_id": 4, "position": Vector3(-2.0, 0.0, 0.0)},
		{"entity_id": 7, "position": Vector3(0.0, 0.0, 1.0)},
		{"entity_id": 2, "position": Vector3(30.0, 0.0, 0.0)},
		{"entity_id": 5, "position": Vector3(1.0, 0.0, 0.0)},
	]
	var picked: Array[int] = HeroSkillRules.select_retinue_candidates(candidates, origin, 10.0, 3)
	assert_eq(picked, [5, 7, 4] as Array[int], "closest first, ties by entity id, capped at max")
	var picked_again: Array[int] = HeroSkillRules.select_retinue_candidates(candidates, origin, 10.0, 3)
	assert_eq(picked, picked_again, "selection is deterministic")
	assert_eq(HeroSkillRules.select_retinue_candidates(candidates, origin, 10.0, 0), [] as Array[int])
	assert_eq(HeroSkillRules.select_retinue_candidates(candidates, origin, 0.5, 8), [] as Array[int])
	assert_eq(HeroSkillRules.select_ids_in_radius(candidates, origin, 2.5), [4, 5, 7, 9] as Array[int])
	assert_eq(HeroSkillRules.select_nearest_candidate(candidates, origin, 10.0), 5)
	assert_eq(HeroSkillRules.select_nearest_candidate(candidates, origin, 0.5), 0)
	var tie: Array[Dictionary] = [
		{"entity_id": 8, "position": Vector3(1.0, 0.0, 0.0)},
		{"entity_id": 3, "position": Vector3(-1.0, 0.0, 0.0)},
	]
	assert_eq(HeroSkillRules.select_nearest_candidate(tie, origin, 5.0), 3, "ties pick lowest entity id")
	var bounds := Rect2(-50.0, -50.0, 100.0, 100.0)
	assert_true(HeroSkillRules.is_within_bounds(Vector3(49.0, 0.0, 0.0), bounds, 0.5))
	assert_false(HeroSkillRules.is_within_bounds(Vector3(49.8, 0.0, 0.0), bounds, 0.5))
	assert_true(HeroSkillRules.is_within_bounds(Vector3(900.0, 0.0, 0.0), Rect2(), 0.5), "empty bounds never reject")
	var clamped: Vector3 = HeroSkillRules.clamp_position_to_bounds(Vector3(80.0, 3.0, -80.0), bounds, 1.0)
	assert_eq(clamped, Vector3(49.0, 3.0, -49.0))


func test_retinue_eligibility_rules() -> void:
	assert_true(HeroSkillRules.is_retinue_eligible(true, false, false, false, 12.0))
	assert_false(HeroSkillRules.is_retinue_eligible(false, false, false, false, 12.0), "dead units are ineligible")
	assert_false(HeroSkillRules.is_retinue_eligible(true, true, false, false, 12.0), "workers are ineligible")
	assert_false(HeroSkillRules.is_retinue_eligible(true, false, true, false, 12.0), "ships are ineligible")
	assert_false(HeroSkillRules.is_retinue_eligible(true, false, false, true, 12.0), "heroes are ineligible")
	assert_false(HeroSkillRules.is_retinue_eligible(true, false, false, false, 0.0), "non-combatants are ineligible")
	assert_false(HeroSkillRules.is_retinue_eligible(true, false, false, false, NAN))


func test_ground_target_resolution_for_hawkeye() -> void:
	var bounds := Rect2(-50.0, -50.0, 100.0, 100.0)
	var origin := Vector3(0.0, 1.0, 0.0)
	var forward: Dictionary = HeroSkillRules.resolve_ground_target(origin, 0.0, Vector3.ZERO, 14.0, bounds)
	assert_true(bool(forward.get("ok", false)))
	var point: Vector3 = forward.get("impact_point", Vector3.ZERO) as Vector3
	assert_almost_eq(point.x, 0.0, 0.001)
	assert_almost_eq(point.z, 8.0, 0.001, "zero target falls back to 8 m along hero forward")
	assert_almost_eq(point.y, 1.0, 0.001)
	var aimed: Dictionary = HeroSkillRules.resolve_ground_target(origin, 0.0, Vector3(10.0, 0.0, 5.0), 14.0, bounds)
	assert_true(bool(aimed.get("ok", false)))
	assert_eq(aimed.get("impact_point", Vector3.ZERO) as Vector3, Vector3(10.0, 1.0, 5.0))
	var too_far: Dictionary = HeroSkillRules.resolve_ground_target(origin, 0.0, Vector3(14.5, 0.0, 0.0), 14.0, bounds)
	assert_false(bool(too_far.get("ok", true)))
	assert_eq(too_far.get("reason", &""), HeroSkillRules.REASON_OUT_OF_RANGE)
	var nan_target: Dictionary = HeroSkillRules.resolve_ground_target(origin, 0.0, Vector3(NAN, 0.0, 0.0), 14.0, bounds)
	assert_true(bool(nan_target.get("ok", false)), "non-finite target falls back to hero forward")
	var out_of_bounds: Dictionary = HeroSkillRules.resolve_ground_target(
		Vector3(46.0, 0.0, 0.0), PI * 0.5, Vector3.ZERO, 14.0, bounds
	)
	assert_false(bool(out_of_bounds.get("ok", true)))
	assert_eq(out_of_bounds.get("reason", &""), HeroSkillRules.REASON_OUT_OF_RANGE)
	assert_eq(out_of_bounds.get("impact_point", Vector3.ZERO) as Vector3, Vector3(46.0, 0.0, 0.0))


func test_cooldown_helpers_and_reason_constants() -> void:
	assert_almost_eq(HeroSkillRules.roll_cooldown(10.0, 4.0), 6.0)
	assert_almost_eq(HeroSkillRules.roll_cooldown(2.0, 4.0), 0.0)
	assert_almost_eq(HeroSkillRules.roll_cooldown(5.0, NAN), 5.0)
	assert_almost_eq(HeroSkillRules.roll_cooldown(5.0, -1.0), 5.0)
	assert_almost_eq(HeroSkillRules.roll_cooldown(NAN, 1.0), 0.0)
	assert_true(HeroSkillRules.is_ready(0.0))
	assert_true(HeroSkillRules.is_ready(-1.0))
	assert_true(HeroSkillRules.is_ready(NAN))
	assert_false(HeroSkillRules.is_ready(0.2))
	assert_almost_eq(HeroSkillRules.clamp_cooldown(3.0), 3.0)
	assert_almost_eq(HeroSkillRules.clamp_cooldown(-3.0), 0.0)
	assert_eq(HeroSkillRules.format_amount(35.0), "35")
	assert_eq(HeroSkillRules.format_amount(12.5), "12.5")
	assert_eq(HeroSkillRules.format_amount(NAN), "0")
	assert_eq(HeroSkillRules.REASON_OK, &"")
	assert_eq(HeroSkillRules.REASON_HEROES_DISABLED, &"heroes_disabled")
	assert_eq(HeroSkillRules.REASON_MATCH_INACTIVE, &"match_inactive")
	assert_eq(HeroSkillRules.REASON_ELIMINATED, &"eliminated")
	assert_eq(HeroSkillRules.REASON_NO_HERO, &"no_hero")
	assert_eq(HeroSkillRules.REASON_HERO_DEAD, &"hero_dead")
	assert_eq(HeroSkillRules.REASON_UNKNOWN_SKILL, &"unknown_skill")
	assert_eq(HeroSkillRules.REASON_ON_COOLDOWN, &"on_cooldown")
	assert_eq(HeroSkillRules.REASON_OUT_OF_RANGE, &"out_of_range")
	assert_eq(HeroSkillRules.REASON_NO_TARGETS, &"no_targets")
	# Repeated pure calls produce identical results (determinism).
	for _index: int in range(3):
		assert_eq(HeroSkillRules.get_skill_ids_for_hero(&"hero.ironvale_warden"), [
			&"ability.warhorse", &"ability.mend_allies", &"ability.call_retinue", &"ability.iron_oath",
		] as Array[StringName])
