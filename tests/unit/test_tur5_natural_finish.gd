extends "res://tests/framework/test_case.gd"
## Tur 5 pure rules: natural collapse window, exposed building damage, siege
## role building bonus, inward dock shore bias and territory score data.

func test_collapse_timer_and_exposed_damage_rules() -> void:
	assert_almost_eq(CollapseRules.COLLAPSE_SECONDS, 10.0, 0.0001)
	var deadline: float = CollapseRules.collapse_deadline(100.0)
	assert_almost_eq(deadline, 110.0, 0.0001)
	assert_almost_eq(CollapseRules.collapse_remaining(deadline, 104.0), 6.0, 0.0001)
	assert_false(CollapseRules.has_collapsed(deadline, 109.9), "still within exposed window")
	assert_true(CollapseRules.has_collapsed(deadline, 110.0), "collapses at deadline")
	assert_eq(CollapseRules.collapse_remaining(INF, 5.0), 0.0)
	assert_true(CollapseRules.has_collapsed(INF, 5.0), "invalid deadline counts as collapsed")
	assert_almost_eq(CollapseRules.apply_building_damage(80.0, true), 120.0, 0.0001)
	assert_almost_eq(CollapseRules.apply_building_damage(80.0, false), 80.0, 0.0001)
	assert_eq(CollapseRules.apply_building_damage(-5.0, true), 0.0)


func test_siege_role_deals_bonus_to_ordinary_buildings_and_town_center() -> void:
	var siege_def: Dictionary = {
		"role": &"siege", "building_id": &"", "tags": [] as Array[StringName],
	}
	var infantry_def: Dictionary = {
		"role": &"infantry", "building_id": &"", "tags": [] as Array[StringName],
	}
	var town_center_def: Dictionary = {"building_id": &"building.town_center"}
	var barracks_def: Dictionary = {"building_id": &"building.barracks"}
	assert_almost_eq(
		SiegeRules.get_wall_damage_multiplier(siege_def, town_center_def), 1.25, 0.0001,
		"siege role +25% vs Town Center"
	)
	assert_almost_eq(
		SiegeRules.get_wall_damage_multiplier(siege_def, barracks_def), 1.25, 0.0001,
		"siege role +25% vs ordinary building"
	)
	assert_almost_eq(
		SiegeRules.get_wall_damage_multiplier(infantry_def, town_center_def), 1.0, 0.0001,
		"non-siege damage to ordinary buildings unchanged"
	)


func test_dock_inward_shore_bias_prefers_target_facing_coast() -> void:
	var map: MapDefinition = MapDefinition.new()
	map.land_centers = PackedVector2Array([Vector2.ZERO])
	map.land_radii = PackedFloat32Array([70.0])
	var planner: AiPlacementPlanner = AiPlacementPlanner.new(null)
	var targets: Array[Vector2] = [Vector2.ZERO, Vector2(100.0, 0.0)]
	var facing: float = planner._dock_candidate_score(
		Vector2(60.0, 0.0), Vector2.ZERO, map, targets
	)
	var away: float = planner._dock_candidate_score(
		Vector2(-60.0, 0.0), Vector2.ZERO, map, targets
	)
	assert_true(facing < away - 30.0, "target-facing shore gets the +40 inward bias")


func test_territory_nodes_use_tuned_uncontested_rate() -> void:
	for node_name: String in ["crossroads", "gold_pass", "old_watch", "river_ford"]:
		var site: CaptureSiteDefinition = load("res://data/territory/%s.tres" % node_name) as CaptureSiteDefinition
		assert_true(site != null, "%s resource loads" % node_name)
		if site != null:
			assert_almost_eq(
				site.score_per_second, 1.5, 0.0001,
				"%s uncontested score rate 1.5/s" % node_name
			)


func test_pure_combat_reveal_activates_only_after_13_minutes() -> void:
	assert_almost_eq(PureCombatRevealRules.REVEAL_SECONDS, 780.0, 0.0001)
	assert_false(PureCombatRevealRules.is_active(false, 779.9), "no reveal before 13:00")
	assert_true(PureCombatRevealRules.is_active(false, 780.0), "pure combat reveals at 13:00")
	assert_true(PureCombatRevealRules.is_active(false, 900.0))
	assert_false(PureCombatRevealRules.is_active(true, 900.0), "territory mode unaffected")
	assert_false(PureCombatRevealRules.is_active(false, NAN))
	assert_false(PureCombatRevealRules.is_active(false, INF))
	assert_almost_eq(PureCombatRevealRules.building_damage_multiplier(true), 8.0, 0.0001)
	assert_almost_eq(PureCombatRevealRules.building_damage_multiplier(false), 1.0, 0.0001)


func test_shared_island_organic_shore_pair_is_available_all_angles() -> void:
	var definition: MapDefinition = MapDefinition.new()
	definition.terrain_seed = 4242
	definition.land_centers = PackedVector2Array([Vector2.ZERO])
	definition.land_radii = PackedFloat32Array([70.0])
	for step: int in range(-180, 180, 20):
		var angle: float = deg_to_rad(float(step))
		var coast: float = TerrainShape.land_edge_radius(definition, 0, angle)
		assert_true(coast > 50.0 and coast < 90.0, "organic coast radius finite at %d deg" % step)


func test_large_match_closure_escalation_rules() -> void:
	assert_false(
		LargeMatchClosureRules.is_active(4, true, 900.0),
		"4p matches never use the large-match closure"
	)
	assert_false(
		LargeMatchClosureRules.is_active(8, false, 900.0),
		"pure-combat mode keeps its own 13:00 closure"
	)
	assert_false(
		LargeMatchClosureRules.is_active(8, true, 539.9),
		"large-match closure starts at 9:00"
	)
	assert_almost_eq(
		LargeMatchClosureRules.building_damage_multiplier(8, true, 540.0), 2.0, 0.0001
	)
	assert_almost_eq(
		LargeMatchClosureRules.building_damage_multiplier(5, true, 600.0), 4.0, 0.0001
	)
	assert_almost_eq(
		LargeMatchClosureRules.building_damage_multiplier(8, true, 660.0), 8.0, 0.0001
	)
	assert_almost_eq(
		LargeMatchClosureRules.building_damage_multiplier(4, true, 900.0), 1.0, 0.0001
	)
	assert_false(LargeMatchClosureRules.is_active(8, true, NAN))
