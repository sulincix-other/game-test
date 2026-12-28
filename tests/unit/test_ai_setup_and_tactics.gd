extends "res://tests/framework/test_case.gd"
## Unit tests for AiProfileCatalog, AiTacticsRules pure helpers and profile
## driven tactical decisions (morale retreat, stance mapping, site contest,
## repair/cancel triage, island crossing detection and determinism).


func _profile(id: StringName) -> AiProfileDefinition:
	var profile: AiProfileDefinition = AiProfileCatalog.get_profile(id)
	assert_not_null(profile, "profile %s loads" % String(id))
	return profile


func test_catalog_lists_all_five_profiles_with_labels_descriptions_and_tags() -> void:
	AiProfileCatalog.reset_cache()
	var ids: Array[StringName] = AiProfileCatalog.get_ids()
	assert_eq(ids.size(), 5, "five authored profiles are selectable")
	assert_eq(ids[0], &"ai_profile.aggressive_rusher", "default aggressive profile listed first")
	for expected: StringName in [
		&"ai_profile.aggressive_rusher", &"ai_profile.turtle_defender",
		&"ai_profile.economic_boomer", &"ai_profile.naval_dominator", &"ai_profile.magic_arcane",
	]:
		assert_true(ids.has(expected), "catalog includes %s" % String(expected))
		assert_true(AiProfileCatalog.is_valid_profile_id(expected))
		assert_false(AiProfileCatalog.get_label(expected).strip_edges().is_empty(), "label for %s" % String(expected))
		assert_false(AiProfileCatalog.get_description(expected).strip_edges().is_empty(), "description for %s" % String(expected))
		assert_greater(float(AiProfileCatalog.get_tags(expected).size()), 0.0, "tags for %s" % String(expected))
		assert_true(AiProfileCatalog.get_summary_line(expected).contains(AiProfileCatalog.get_label(expected)))
	assert_eq(AiProfileCatalog.normalize(&""), &"ai_profile.aggressive_rusher")
	assert_eq(AiProfileCatalog.normalize(&"bogus"), &"ai_profile.aggressive_rusher")
	assert_eq(AiProfileCatalog.normalize(&"ai_profile.naval_dominator"), &"ai_profile.naval_dominator")
	assert_false(AiProfileCatalog.is_valid_profile_id(&"bogus"))
	assert_not_null(AiProfileCatalog.get_profile(&"bogus"), "unknown id falls back to default profile")
	assert_eq(AiProfileCatalog.get_label(&"bogus"), "Aggressive Rusher")


func test_morale_summary_and_profile_retreat_thresholds() -> void:
	var entries: Array = [
		{"morale": 30.0, "health_ratio": 0.8, "state": &"shaken"},
		{"morale": 40.0, "health_ratio": 0.6, "state": &"routed"},
	]
	var summary: Dictionary = AiTacticsRules.summarize_army(entries, true)
	assert_eq(int(summary["unit_count"]), 2)
	assert_almost_eq(float(summary["average_morale"]), 35.0, 0.001)
	assert_eq(int(summary["routed_count"]), 1, "50% routed counts as routed ratio 0.5")
	assert_almost_eq(float(summary["routed_ratio"]), 0.5, 0.001)
	var aggressive: AiProfileDefinition = _profile(&"ai_profile.aggressive_rusher")
	var turtle: AiProfileDefinition = _profile(&"ai_profile.turtle_defender")
	assert_true(AiTacticsRules.should_morale_retreat(turtle, summary, true), "turtle (threshold 40) retreats at 35 morale")
	assert_true(AiTacticsRules.should_morale_retreat(aggressive, summary, true), "half routed also retreats aggressive")
	assert_false(AiTacticsRules.should_morale_retreat(aggressive, summary, false), "morale disabled never retreats")
	var steady: Dictionary = AiTacticsRules.summarize_army([
		{"morale": 34.0, "health_ratio": 1.0}, {"morale": 35.0, "health_ratio": 1.0},
		{"morale": 35.0, "health_ratio": 1.0}, {"morale": 35.0, "health_ratio": 1.0},
	], true)
	assert_false(AiTacticsRules.should_morale_retreat(aggressive, steady, true), "34-35 steady morale is above aggressive threshold")
	assert_true(AiTacticsRules.should_morale_retreat(turtle, steady, true), "turtle threshold 40 retreats near 40 with no routed")
	var disabled_summary: Dictionary = AiTacticsRules.summarize_army([{"morale": 0.0}], false)
	assert_almost_eq(float(disabled_summary["average_morale"]), 100.0, 0.001)
	assert_eq(int(disabled_summary["routed_count"]), 0)
	assert_eq(AiTacticsRules.summarize_army([], true)["unit_count"], 0)
	assert_false(AiTacticsRules.should_morale_retreat(aggressive, {}, true))


func test_combat_stance_mapping() -> void:
	assert_eq(AiTacticsRules.resolve_combat_stance(StrategicPlanner.STANCE_ATTACK, false), CombatStance.AGGRESSIVE)
	assert_eq(AiTacticsRules.resolve_combat_stance(StrategicPlanner.STANCE_DEFEND, false), CombatStance.DEFEND)
	assert_eq(AiTacticsRules.resolve_combat_stance(StrategicPlanner.STANCE_RETREAT, false), CombatStance.DEFEND)
	assert_eq(AiTacticsRules.resolve_combat_stance(StrategicPlanner.STANCE_BUILD_UP, false), CombatStance.DEFEND)
	assert_eq(AiTacticsRules.resolve_combat_stance(StrategicPlanner.STANCE_ATTACK, true), CombatStance.DEFEND)


func test_island_crossing_detection() -> void:
	var sea: MapDefinition = MapGenerator.generate_for_match(317, &"duel", 2, null, &"sea")
	assert_eq(sea.land_centers.size(), 2, "duel sea map has two spawn islands")
	var first := Vector3(sea.land_centers[0].x, 0.0, sea.land_centers[0].y)
	var second := Vector3(sea.land_centers[1].x, 0.0, sea.land_centers[1].y)
	assert_eq(AiTacticsRules.island_index_at(sea, first), 0)
	assert_eq(AiTacticsRules.island_index_at(sea, second), 1)
	assert_true(AiTacticsRules.requires_naval_crossing(sea, first, second), "separate sea islands need transport crossing")
	assert_false(AiTacticsRules.requires_naval_crossing(sea, first, first), "same island needs no crossing")
	var island: MapDefinition = MapGenerator.generate_for_match(317, &"duel", 2, null, &"island")
	var island_spawn_a := Vector3(island.spawn_points[0].x, 0.0, island.spawn_points[0].y)
	var island_spawn_b := Vector3(island.spawn_points[1].x, 0.0, island.spawn_points[1].y)
	assert_false(AiTacticsRules.requires_naval_crossing(island, island_spawn_a, island_spawn_b), "shared island map is land-connected")
	var mainland: MapDefinition = load("res://data/maps/test_valley.tres") as MapDefinition
	assert_false(AiTacticsRules.requires_naval_crossing(mainland, mainland.spawn_position, mainland.opposing_spawn), "mainland never requires crossing")
	assert_false(AiTacticsRules.requires_naval_crossing(null, first, second))
	assert_eq(AiTacticsRules.island_index_at(sea, Vector3(sea.land_centers[0].x + 9999.0, 0.0, sea.land_centers[0].y)), -1)


func test_site_contest_selection_priorities_and_safety() -> void:
	var sites: Array = [
		{"site_id": &"site.own", "position": Vector3(5.0, 0.0, 0.0), "owner_team": 1, "capturing_team": 0, "contested": false},
		{"site_id": &"site.neutral", "position": Vector3(12.0, 0.0, 0.0), "owner_team": 0, "capturing_team": 0, "contested": false},
		{"site_id": &"site.enemy", "position": Vector3(20.0, 0.0, 0.0), "owner_team": 2, "capturing_team": 2, "contested": false},
	]
	assert_eq(AiTacticsRules.site_contest_priority(sites[0] as Dictionary, 1), 0.0, "own uncontested site ignored")
	assert_eq(AiTacticsRules.site_contest_priority(sites[1] as Dictionary, 1), 3.0, "neutral site priority")
	assert_eq(AiTacticsRules.site_contest_priority(sites[2] as Dictionary, 1), 4.0, "enemy-owned site priority")
	var selected: Dictionary = AiTacticsRules.select_contest_site(sites, 1, Vector3.ZERO, 2, 0.0, false)
	assert_eq(selected.get("site_id", &""), &"site.enemy", "enemy-owned site ranks above neutral")
	# Enemy capturing progress/contested own site ranks highest.
	var contested_sites: Array = [
		{"site_id": &"site.enemy", "position": Vector3(20.0, 0.0, 0.0), "owner_team": 2, "capturing_team": 2, "contested": false},
		{"site_id": &"site.own_contested", "position": Vector3(4.0, 0.0, 0.0), "owner_team": 1, "capturing_team": 2, "contested": true},
	]
	var urgent: Dictionary = AiTacticsRules.select_contest_site(contested_sites, 1, Vector3.ZERO, 2, 0.0, false)
	assert_eq(urgent.get("site_id", &""), &"site.own_contested", "contested own site defended first")
	# Gating: before Feudal, retreating, high threat or empty sites return {}.
	assert_eq(AiTacticsRules.select_contest_site(sites, 1, Vector3.ZERO, 1, 0.0, false), {})
	assert_eq(AiTacticsRules.select_contest_site(sites, 1, Vector3.ZERO, 2, 0.0, true), {})
	assert_eq(AiTacticsRules.select_contest_site(sites, 1, Vector3.ZERO, 2, 0.9, false, 2, 0.5), {})
	assert_eq(AiTacticsRules.select_contest_site([], 1, Vector3.ZERO, 3, 0.0, false), {})
	assert_eq(AiTacticsRules.site_squad_size(10, 3), 3)
	assert_eq(AiTacticsRules.site_squad_size(2, 3), 2)
	assert_eq(AiTacticsRules.site_squad_size(0, 3), 0)


func test_repair_and_cancel_triage_helpers() -> void:
	var resources: Dictionary = {"wood": 100, "stone": 50, "gold": 40, "food": 0}
	var candidates: Array = [
		{"entity_id": 5, "building_id": &"building.house", "health_ratio": 0.5, "cost": {"wood": 10}},
		{"entity_id": 3, "building_id": &"building.town_center", "health_ratio": 0.7, "cost": {"wood": 60}},
		{"entity_id": 4, "building_id": &"building.barracks", "health_ratio": 0.4, "cost": {"wood": 80}},
		{"entity_id": 6, "building_id": &"building.town_center", "health_ratio": 0.9, "cost": {"wood": 1}},
		{"entity_id": 7, "building_id": &"building.town_center", "health_ratio": 0.2, "repairing": true, "cost": {"wood": 1}},
		{"entity_id": 8, "building_id": &"building.barracks", "health_ratio": 0.5, "cost": {"wood": 999}},
	]
	var picked: Dictionary = AiTacticsRules.pick_repair_target(candidates, resources, true)
	assert_eq(int(picked.get("entity_id", 0)), 3, "healthy-enough Town Center (priority 100) above barracks; skipped repairing/unaffordable/full-ish")
	assert_eq(AiTacticsRules.pick_repair_target(candidates, resources, false), {}, "unsafe home never starts repair")
	var no_funds: Dictionary = AiTacticsRules.pick_repair_target(candidates, {"wood": 10}, true)
	assert_eq(int(no_funds.get("entity_id", 0)), 5, "unaffordable key buildings skipped, affordable house chosen")
	assert_true(AiTacticsRules.should_cancel_construction(&"building.barracks", false, 0.5, 2))
	assert_false(AiTacticsRules.should_cancel_construction(&"building.barracks", true, 0.5, 2), "constructed building never canceled as site")
	assert_false(AiTacticsRules.should_cancel_construction(&"building.town_center", false, 0.5, 2), "TC rebuild site preserved")
	assert_false(AiTacticsRules.should_cancel_construction(&"building.barracks", false, 0.9, 2), "healthy site not canceled")
	assert_false(AiTacticsRules.should_cancel_construction(&"building.barracks", false, 0.5, 0), "no enemy near no cancel")
	assert_true(AiTacticsRules.should_cancel_production(true, 0.3, 1, 1))
	assert_false(AiTacticsRules.should_cancel_production(true, 0.3, 1, 0))
	assert_false(AiTacticsRules.should_cancel_production(false, 0.3, 1, 1))
	assert_false(AiTacticsRules.should_cancel_production(true, 0.8, 1, 1))
	var home := Vector3(0.0, 0.0, 0.0)
	assert_eq(AiTacticsRules.pick_defend_point(home, Vector3(8.0, 0.0, 0.0)), Vector3(8.0, 0.0, 0.0), "near hotspot defended")
	assert_eq(AiTacticsRules.pick_defend_point(home, Vector3(80.0, 0.0, 0.0)), home, "far hotspot falls back to home")
	assert_eq(AiTacticsRules.pick_defend_point(home, Vector3.INF), home)
	assert_true(AiTacticsRules.can_afford({"wood": 100, "food": 0}, resources))
	assert_false(AiTacticsRules.can_afford({"food": 1}, resources))
