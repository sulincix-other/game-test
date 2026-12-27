extends "res://tests/framework/test_case.gd"
## Integration contract for the Town Center settlement heart and the
## repurposed Campfire rest outpost: data/prerequisite graph, world starting
## building, legacy victory ownership, campfire healing pulse and vision.

const PLAYER: int = 1
const ENEMY: int = 2
const STEP: float = 0.1
const HEAL_RADIUS: float = 6.0


func _create_world(options: Dictionary = {}) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "TownCenterWorld"
	add_root_node(world)
	var merged: Dictionary = {"auto_attack_enabled": false}
	for key: Variant in options.keys():
		merged[key] = options[key]
	world.configure(map, {}, merged)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _advance(world: SkirmishWorld, seconds: float) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		var slice: float = minf(STEP, remaining)
		world.advance(slice)
		remaining -= slice


func _town_center(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _campfires(world: SkirmishWorld, player_id: int) -> Array[BuildingEntity]:
	var result: Array[BuildingEntity] = []
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.campfire":
			result.append(building)
	return result


func test_town_center_and_campfire_data_contract_and_prerequisites() -> void:
	var buildings: Dictionary = SkirmishContentRegistry.get_building_definitions()
	assert_eq(buildings.size(), 35, "35 authored buildings")
	var town_center: BuildingDefinition = buildings.get(&"building.town_center") as BuildingDefinition
	var campfire: BuildingDefinition = buildings.get(&"building.campfire") as BuildingDefinition
	assert_not_null(town_center, "Town Center definition loads")
	assert_not_null(campfire, "Campfire definition loads")
	if town_center == null or campfire == null:
		return
	assert_eq(town_center.validate(), PackedStringArray(), "Town Center validates")
	assert_eq(campfire.validate(), PackedStringArray(), "Campfire validates")
	assert_eq(SkirmishContentRegistry.ROOT_BUILDING_ID, &"building.town_center", "Town Center is the settlement root")
	assert_true(town_center.buildable and town_center.prerequisite_buildings.is_empty(), "Town Center is the only buildable root")
	var expected_campfire_prereqs: Array[StringName] = [&"building.town_center"]
	assert_true(campfire.buildable and campfire.prerequisite_buildings == expected_campfire_prereqs, "Campfire requires a Town Center")
	var roots: Array[StringName] = []
	for raw_id: Variant in buildings.keys():
		var definition: BuildingDefinition = buildings[raw_id] as BuildingDefinition
		if definition != null and definition.buildable and definition.prerequisite_buildings.is_empty():
			roots.append(definition.building_id)
	assert_eq(roots, [&"building.town_center"] as Array[StringName], "only Town Center has no prerequisites")
	assert_eq(SkirmishContentRegistry.get_building_prerequisite_errors(buildings), PackedStringArray(), "prerequisite graph stays valid")
	assert_eq(SkirmishContentRegistry.validate_building_tree(), PackedStringArray(), "building tree stays valid")
	# Contract stats: Town Center hosts economy/ages, Campfire only rests units.
	assert_almost_eq(town_center.max_health, 1600.0)
	assert_eq(town_center.get_cost(), {"wood": 350, "stone": 120, "gold": 0})
	assert_almost_eq(town_center.build_time_seconds, 60.0)
	assert_eq(town_center.population_bonus, 15)
	assert_almost_eq(town_center.vision_range, 15.0)
	assert_eq(town_center.dropoff_kinds, [&"wood", &"stone", &"gold", &"food"] as Array[StringName])
	assert_eq(town_center.trains, [&"unit.worker"] as Array[StringName])
	assert_eq(town_center.aura_ability_id, &"")
	assert_almost_eq(campfire.max_health, 260.0)
	assert_eq(campfire.get_cost(), {"wood": 50, "stone": 0, "gold": 0})
	assert_almost_eq(campfire.build_time_seconds, 12.0)
	assert_eq(campfire.population_bonus, 0)
	assert_almost_eq(campfire.vision_range, 14.0)
	assert_almost_eq(campfire.heal_per_second, 3.0)
	assert_eq(campfire.aura_ability_id, &"ability.campfire_warmth")
	assert_true(campfire.dropoff_kinds.is_empty(), "Campfire has no drop-off")
	assert_true(campfire.trains.is_empty(), "Campfire has no production")
	# Only Town Center and Dock may train workers.
	for raw_id2: Variant in buildings.keys():
		var def2: BuildingDefinition = buildings[raw_id2] as BuildingDefinition
		if def2 != null and def2.trains.has(&"unit.worker"):
			assert_true(def2.building_id == &"building.town_center" or def2.building_id == &"building.dock", "%s must not train workers" % String(def2.building_id))
	var buildable: Array[StringName] = SkirmishContentRegistry.get_buildable_building_ids()
	assert_eq(buildable.size(), 27, "Town Center joins the buildable list")
	assert_eq(buildable[0], &"building.town_center", "Town Center heads the build bar")
	# Campfire aura data and presentation mapping stay data-driven.
	var ability: AbilityDefinition = BuildingAuraVisual.resolve_ability(&"ability.campfire_warmth")
	assert_not_null(ability, "Campfire aura ability loads")
	if ability != null:
		assert_eq(ability.validate(), PackedStringArray(), "Campfire aura validates")
		assert_eq(ability.kind, &"aura")
		assert_eq(ability.target_filter, &"allies")
		assert_eq(ability.effect_id, &"heal")
		assert_almost_eq(ability.radius, HEAL_RADIUS)
		assert_almost_eq(ability.tick_interval, 1.0)
		assert_almost_eq(ability.heal_per_tick, 3.0)
		assert_true(ability.enabled)
		assert_true(ability.tags.has(&"heal") and ability.tags.has(&"aura") and ability.tags.has(&"campfire"))
	assert_almost_eq(BuildingAuraVisual.resolve_radius(&"ability.campfire_warmth"), HEAL_RADIUS)
	assert_eq(BuildingAuraVisual.resolve_color(&"ability.campfire_warmth"), BuildingAuraVisual.CAMPFIRE_COLOR, "Campfire aura uses warm fire color")


func test_starting_settlement_is_a_town_center_not_a_campfire() -> void:
	var world: SkirmishWorld = await _create_world()
	for player_id: int in [PLAYER, ENEMY]:
		var tcs: Array[BuildingEntity] = []
		for building: BuildingEntity in world.get_buildings(player_id):
			if building.definition != null and building.definition.building_id == &"building.town_center":
				tcs.append(building)
		assert_eq(tcs.size(), 1, "player %d starts with exactly one Town Center" % player_id)
		if tcs.size() == 1:
			assert_true(tcs[0].is_constructed(), "starting Town Center is finished")
			assert_true(tcs[0].is_alive(), "starting Town Center is alive")
			assert_almost_eq(world.get_entity_vision_range(tcs[0]), 15.0)
		assert_true(_campfires(world, player_id).is_empty(), "player %d does not start with a Campfire" % player_id)
	# Starting workers and militia still spawn around the Town Center.
	var workers: int = 0
	var militia: int = 0
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if unit.definition == null:
			continue
		if unit.definition.unit_id == &"unit.worker":
			workers += 1
		elif unit.definition.unit_id == &"unit.militia":
			militia += 1
	assert_true(workers >= SkirmishWorld.STARTING_WORKERS, "starting workers spawn around the Town Center")
	assert_true(militia >= SkirmishWorld.STARTING_MILITIA, "starting militia spawns around the Town Center")
	assert_true(world.has_building_prerequisites(PLAYER, &"building.campfire"), "starting Town Center unlocks Campfire")
	assert_true(world.has_building_prerequisites(PLAYER, &"building.barracks"), "starting Town Center unlocks Barracks")


func test_town_center_destruction_wins_legacy_match_and_campfire_does_not() -> void:
	# Destroying an extra Campfire never decides the match.
	var world: SkirmishWorld = await _create_world()
	var enemy_tc: BuildingEntity = _town_center(world, ENEMY)
	var player_tc: BuildingEntity = _town_center(world, PLAYER)
	assert_not_null(enemy_tc, "enemy Town Center present")
	assert_not_null(player_tc, "player Town Center present")
	if enemy_tc == null or player_tc == null:
		return
	var enemy_camp: BuildingEntity = world._spawn_building(ENEMY, &"building.campfire", enemy_tc.global_position + Vector3(0.0, 0.0, 8.0), true)
	var player_camp: BuildingEntity = world._spawn_building(PLAYER, &"building.campfire", player_tc.global_position + Vector3(0.0, 0.0, -8.0), true)
	assert_not_null(enemy_camp, "enemy campfire spawned")
	assert_not_null(player_camp, "player campfire spawned")
	if enemy_camp != null:
		enemy_camp.get_state().apply_damage(enemy_camp.get_max_health())
	assert_false(world.is_match_over(), "destroying an enemy Campfire must not end the match")
	if player_camp != null:
		player_camp.get_state().apply_damage(player_camp.get_max_health())
	assert_false(world.is_match_over(), "destroying the player's Campfire must not end the match")
	assert_true(enemy_tc.is_alive() and player_tc.is_alive(), "both Town Centers still stand")
	# Destroying the enemy Town Center still resolves the legacy 2-player match.
	enemy_tc.get_state().apply_damage(enemy_tc.get_max_health())
	assert_true(world.is_match_over(), "destroying the enemy Town Center ends the match")
	assert_eq(world.get_winner_player_id(), PLAYER, "the opposing player wins")


func test_campfire_heals_nearby_allied_units_only_within_radius() -> void:
	var world: SkirmishWorld = await _create_world()
	var own_tc: BuildingEntity = _town_center(world, PLAYER)
	assert_not_null(own_tc, "player Town Center present")
	if own_tc == null:
		return
	var camp_pos: Vector3 = own_tc.global_position + Vector3(0.0, 0.0, 9.0)
	var campfire: BuildingEntity = world._spawn_building(PLAYER, &"building.campfire", camp_pos, true)
	assert_not_null(campfire, "campfire spawned")
	if campfire == null:
		return
	var near_unit: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.militia", campfire.global_position + Vector3(1.6, 0.0, 0.0))
	var far_unit: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.militia", campfire.global_position + Vector3(HEAL_RADIUS + 2.2, 0.0, 0.0))
	assert_not_null(near_unit, "near unit spawned")
	assert_not_null(far_unit, "far unit spawned")
	if near_unit == null or far_unit == null:
		return
	near_unit.get_state().apply_damage(30.0)
	far_unit.get_state().apply_damage(30.0)
	var near_before: float = near_unit.get_health()
	var far_before: float = far_unit.get_health()
	_advance(world, 1.0)
	assert_almost_eq(near_unit.get_health() - near_before, 3.0, 0.2, "Campfire heals 3 HP/s inside its 6 m radius")
	assert_almost_eq(far_unit.get_health(), far_before, 0.001, "units outside the Campfire radius are not healed")
	# Unfinished campfires never heal.
	var site: BuildingEntity = world._spawn_building(PLAYER, &"building.campfire", own_tc.global_position + Vector3(9.0, 0.0, 0.0), false)
	var site_unit: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.militia", site.global_position + Vector3(1.2, 0.0, 0.0))
	site_unit.get_state().apply_damage(30.0)
	var site_before: float = site_unit.get_health()
	_advance(world, 1.0)
	assert_almost_eq(site_unit.get_health(), site_before, 0.001, "construction-site Campfire does not heal")


func test_campfire_extends_vision_around_forward_outpost() -> void:
	var world: SkirmishWorld = await _create_world({"fog_of_war_enabled": true})
	var own_tc: BuildingEntity = _town_center(world, PLAYER)
	assert_not_null(own_tc, "player Town Center present")
	if own_tc == null:
		return
	assert_true(world.is_fog_enabled(), "fog enabled for vision check")
	assert_almost_eq(world.get_entity_vision_range(own_tc), 15.0)
	var camp_pos: Vector3 = own_tc.global_position + Vector3(15.0, 0.0, 0.0)
	var probe: Vector3 = camp_pos + Vector3(0.0, 0.0, 10.0)
	assert_eq(world.get_fog_state_at(PLAYER, probe), FogGrid.STATE_UNEXPLORED, "probe starts beyond Town Center and unit vision")
	assert_false(world.is_position_visible_to(PLAYER, probe))
	var campfire: BuildingEntity = world._spawn_building(PLAYER, &"building.campfire", camp_pos, true)
	assert_not_null(campfire, "campfire spawned")
	if campfire == null:
		return
	assert_almost_eq(world.get_entity_vision_range(campfire), 14.0)
	_advance(world, 0.3)
	assert_eq(world.get_fog_state_at(PLAYER, probe), FogGrid.STATE_VISIBLE, "constructed Campfire reveals within 14 m")
	assert_true(world.is_position_visible_to(PLAYER, probe))
