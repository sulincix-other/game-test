extends "res://tests/framework/test_case.gd"
## Pure rules tests for HeroRpgRules: XP source table/validation, XP curve
## alignment with HeroProgression, level bonus table, relic bonus summaries,
## armor math, pickup geometry and deterministic drop offsets.


func test_xp_source_table_and_award_validation() -> void:
	assert_eq(HeroRpgRules.XP_KILL_UNIT, 25)
	assert_eq(HeroRpgRules.XP_KILL_BUILDING, 60)
	assert_eq(HeroRpgRules.XP_SITE_CAPTURE, 50)
	assert_eq(HeroRpgRules.XP_OBJECTIVE, 75)
	assert_eq(HeroRpgRules.VALID_SOURCES.size(), 4)
	for source: StringName in HeroRpgRules.VALID_SOURCES:
		assert_true(HeroRpgRules.is_valid_source(source), "valid source %s" % source)
		assert_eq(HeroRpgRules.get_xp_for_source(source), int(HeroRpgRules.XP_BY_SOURCE[source]))
		assert_eq(HeroRpgRules.validate_award(50, source), HeroRpgRules.REASON_OK)
	assert_false(HeroRpgRules.is_valid_source(&"cheat"))
	assert_false(HeroRpgRules.is_valid_source(&"refund"))
	assert_eq(HeroRpgRules.get_xp_for_source(&"unknown"), 0)
	assert_eq(HeroRpgRules.validate_award(10, &"refund"), HeroRpgRules.REASON_INVALID_SOURCE)
	assert_eq(HeroRpgRules.validate_award(0, HeroRpgRules.SOURCE_KILL_UNIT), HeroRpgRules.REASON_INVALID_AMOUNT)
	assert_eq(HeroRpgRules.validate_award(-5, HeroRpgRules.SOURCE_KILL_UNIT), HeroRpgRules.REASON_INVALID_AMOUNT)
	assert_eq(HeroRpgRules.validate_award(HeroRpgRules.MAX_XP_AWARD + 1, HeroRpgRules.SOURCE_OBJECTIVE), HeroRpgRules.REASON_INVALID_AMOUNT)
	assert_eq(HeroRpgRules.validate_award(HeroRpgRules.MAX_XP_AWARD, HeroRpgRules.SOURCE_OBJECTIVE), HeroRpgRules.REASON_OK)


func test_xp_table_matches_hero_progression_curve() -> void:
	var hero: HeroDefinition = load("res://data/heroes/knight.tres") as HeroDefinition
	assert_not_null(hero)
	var table: Array[Dictionary] = HeroRpgRules.build_xp_table(hero)
	assert_eq(table.size(), hero.max_level)
	assert_eq(int(table[0]["level"]), 1)
	assert_eq(int(table[0]["xp_to_next"]), 100)
	assert_eq(int(table[0]["cumulative"]), 0)
	assert_eq(int(table[1]["xp_to_next"]), 135)
	assert_eq(int(table[1]["cumulative"]), 100)
	assert_eq(int(table[2]["xp_to_next"]), 182)
	assert_eq(int(table[2]["cumulative"]), 235)
	assert_eq(int(table[hero.max_level - 1]["xp_to_next"]), 0)
	assert_eq(int(table[hero.max_level - 1]["cumulative"]), 3968)
	for row: Dictionary in table:
		var level: int = int(row["level"])
		assert_eq(int(row["xp_to_next"]), HeroProgression.get_xp_to_next_for_level(level, hero))
		assert_eq(int(row["cumulative"]), HeroProgression.get_cumulative_xp_for(level, hero))
	assert_eq(HeroRpgRules.build_xp_table(null).size(), HeroProgression.DEFAULT_MAX_LEVEL)


func test_level_bonus_table_constants_are_documented() -> void:
	var hero: HeroDefinition = load("res://data/heroes/vanguard.tres") as HeroDefinition
	var level_one: Dictionary = HeroProgression.get_level_bonuses_for(1, hero)
	assert_almost_eq(float(level_one["max_health_bonus"]), 0.0)
	assert_almost_eq(float(level_one["attack_damage_bonus"]), 0.0)
	assert_almost_eq(float(level_one["armor_bonus"]), 0.0)
	var level_four: Dictionary = HeroProgression.get_level_bonuses_for(4, hero)
	assert_almost_eq(float(level_four["max_health_bonus"]), 36.0)
	assert_almost_eq(float(level_four["attack_damage_bonus"]), 6.0)
	assert_almost_eq(float(level_four["armor_bonus"]), 3.0)


func test_relic_bonus_summaries_all_eight_keys_deterministic() -> void:
	var bonuses: Dictionary = {
		"lifesteal_fraction": 0.15,
		"ranged_range_bonus": 1.0,
		"mana_per_second": 1.0,
		"hero_aura_radius_multiplier": 0.15,
		"building_health_multiplier": 0.12,
		"armor_multiplier": 0.10,
		"move_speed_multiplier": 0.08,
		"gold_income_multiplier": 0.10,
	}
	var summary: String = HeroRpgRules.summarize_bonuses(bonuses)
	assert_eq(summary, "+10% gold income, +8% unit move speed, +10% armor, +12% building health, +15% command aura radius, +1 mana per second, +1 m ranged range, +15% hero lifesteal")
	assert_eq(HeroRpgRules.summarize_bonuses({}), "")
	assert_eq(HeroRpgRules.describe_bonus("mana_per_second", 1.5), "+1.5 mana per second")
	assert_eq(HeroRpgRules.describe_bonus("ranged_range_bonus", 2.0), "+2 m ranged range")
	var rows: Array[Dictionary] = HeroRpgRules.describe_bonus_rows(bonuses)
	assert_eq(rows.size(), 8)
	assert_eq(str(rows[0]["key"]), "gold_income_multiplier")
	assert_eq(str(rows[0]["text"]), "+10% gold income")
	assert_eq(str(rows[7]["key"]), "lifesteal_fraction")
	assert_eq(rows.size(), RelicDefinition.ALL_BONUS_KEYS.size())


func test_relic_armor_and_hero_armor_damage_math() -> void:
	assert_almost_eq(HeroRpgRules.apply_relic_armor(100.0, 0.0), 100.0)
	assert_almost_eq(HeroRpgRules.apply_relic_armor(110.0, 0.10), 100.0, 0.0001)
	assert_almost_eq(HeroRpgRules.apply_relic_armor(50.0, -1.0), 50.0)
	assert_almost_eq(HeroRpgRules.apply_relic_armor(0.0, 0.5), 0.0)
	assert_almost_eq(HeroRpgRules.apply_relic_armor(INF, 0.5), 0.0)
	assert_almost_eq(HeroRpgRules.apply_hero_armor_bonus(50.0, 0.0), 50.0)
	assert_almost_eq(HeroRpgRules.apply_hero_armor_bonus(50.0, 3.0), 47.0)
	assert_almost_eq(HeroRpgRules.apply_hero_armor_bonus(50.0, 100.0), 12.5, 0.001, "flat armor floor keeps 25% damage")
	assert_almost_eq(HeroRpgRules.apply_hero_armor_bonus(-5.0, 3.0), 0.0)


func test_pickup_geometry_and_drop_offsets_are_deterministic() -> void:
	assert_almost_eq(HeroRpgRules.PICKUP_RADIUS, 2.5)
	assert_almost_eq(HeroRpgRules.PICKUP_CHANNEL_SECONDS, 1.0)
	assert_true(HeroRpgRules.is_within_pickup_radius(Vector3.ZERO, Vector3(2.5, 5.0, 0.0)), "Y ignored, boundary inclusive")
	assert_false(HeroRpgRules.is_within_pickup_radius(Vector3.ZERO, Vector3(2.51, 0.0, 0.0)))
	assert_false(HeroRpgRules.is_within_pickup_radius(Vector3.ZERO, Vector3(NAN, 0.0, 0.0)))
	assert_false(HeroRpgRules.is_within_pickup_radius(Vector3.ZERO, Vector3.ZERO, -1.0))
	var first: Array[Vector3] = HeroRpgRules.get_drop_offsets(3)
	var second: Array[Vector3] = HeroRpgRules.get_drop_offsets(3)
	assert_eq(first.size(), 3)
	assert_eq(first, second, "drop offsets deterministic")
	assert_eq(first[0], Vector3.ZERO, "first relic drops on the death spot")
	assert_true(first[1].length() > 0.5 and first[2].length() > 0.5)
	assert_almost_eq(first[1].length(), HeroRpgRules.DROP_RING_RADIUS, 0.001)
	assert_true(HeroRpgRules.get_drop_offsets(0).is_empty())
	var sorted: Array[StringName] = HeroRpgRules.sort_relic_ids([&"relic.wolf_totem", &"relic.aegis_shard", &"relic.sunstone", 5])
	assert_eq(sorted, [&"relic.aegis_shard", &"relic.sunstone", &"relic.wolf_totem"] as Array[StringName])
	assert_eq(HeroRpgRules.format_number(10.0), "10")
	assert_eq(HeroRpgRules.format_number(1.35), "1.35")
