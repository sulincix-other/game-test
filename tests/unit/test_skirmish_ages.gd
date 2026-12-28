extends "res://tests/framework/test_case.gd"
## Deterministic world integration tests for the four-age progression
## (Outpost -> Feudal -> Castle -> Imperial) and age gating.

const PLAYER: int = 1
const ENEMY: int = 2
const PrerequisiteFixture = preload("res://tests/fixtures/building_prerequisite_fixture.gd")


func _create_world(ai_enabled: bool = false) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "AgeTestWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(ai_enabled)
	world.start_match()
	world.set_physics_process(false)
	return world


func _simulate(world: SkirmishWorld, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice


func _ids(values: Array) -> Array[int]:
	var result: Array[int] = []
	for value: Variant in values:
		result.append(int(value))
	return result


func _workers(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker():
			result.append(unit)
	return result


func _floor_units(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if not unit.is_worker():
			result.append(unit)
	return result


func _town_center(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _set_resources(
	world: SkirmishWorld, player_id: int, wood: int, stone: int, gold: int, food: int = 0
) -> void:
	var inventory: ResourceInventory = world.get_economy()[player_id] as ResourceInventory
	inventory.spend(inventory.get_snapshot())
	if wood > 0:
		inventory.add(&"wood", wood)
	if stone > 0:
		inventory.add(&"stone", stone)
	if gold > 0:
		inventory.add(&"gold", gold)
	if food > 0:
		inventory.add(&"food", food)


func _top_up(world: SkirmishWorld, player_id: int) -> void:
	var inventory: ResourceInventory = world.get_economy()[player_id] as ResourceInventory
	inventory.add(&"wood", 5000)
	inventory.add(&"stone", 5000)
	inventory.add(&"gold", 5000)
	inventory.add(&"food", 5000)


func _find_open_position(
	world: SkirmishWorld, player_id: int, building_id: StringName, center: Vector3
) -> Vector3:
	for ring: int in range(1, 14):
		for slot: int in range(12):
			var angle: float = TAU * float(slot) / 12.0
			var radius: float = 1.5 * float(ring)
			var candidate := Vector3(center.x + cos(angle) * radius, 0.0, center.z + sin(angle) * radius)
			if bool(world.can_place_building(player_id, building_id, candidate, false)["ok"]):
				return candidate
	return Vector3(INF, 0.0, 0.0)


func _complete_building(
	world: SkirmishWorld, player_id: int, building_id: StringName, center: Vector3
) -> BuildingEntity:
	PrerequisiteFixture.ensure_prerequisites(world, player_id, building_id, center)
	var position: Vector3 = _find_open_position(world, player_id, building_id, center)
	assert_true(is_finite(position.x), "no open position for %s" % String(building_id))
	if not is_finite(position.x):
		return null
	var worker_ids: Array[int] = []
	for worker: SkirmishUnitEntity in _workers(world, player_id):
		worker_ids.append(worker.entity_id)
	var result: Dictionary = world.request_build(player_id, worker_ids, building_id, position)
	assert_true(bool(result["ok"]), "request_build %s: %s" % [String(building_id), str(result.get("reason", ""))])
	if not bool(result["ok"]):
		return null
	var building: BuildingEntity = result["building"] as BuildingEntity
	var guard: int = 0
	while building != null and is_instance_valid(building) and not building.is_constructed() and guard < 1200:
		world.advance(0.1)
		guard += 1
	return building


func _first_building(world: SkirmishWorld, player_id: int, building_id: StringName) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == building_id:
			return building
	return null


func _has_constructed(world: SkirmishWorld, player_id: int, building_id: StringName) -> bool:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.is_constructed() and building.definition != null and building.definition.building_id == building_id:
			return true
	return false


func _ensure_building(world: SkirmishWorld, player_id: int, building_id: StringName) -> void:
	if _has_constructed(world, player_id, building_id):
		return
	var camp: BuildingEntity = _town_center(world, player_id)
	assert_not_null(camp)
	if camp == null:
		return
	var built: BuildingEntity = _complete_building(world, player_id, building_id, camp.global_position)
	assert_not_null(built, "setup building %s" % String(building_id))


## Public-API setup helper: tops up resources, builds required buildings for the
## next age, calls request_advance_age and ticks until completion.
func _advance_age_public(world: SkirmishWorld, player_id: int, target_order: int) -> void:
	var guard: int = 0
	while world.get_age_service().get_current_age_order(player_id) < target_order and guard < 4:
		guard += 1
		var next_def: AgeDefinition = world.get_next_age_definition(player_id)
		if next_def == null:
			return
		_top_up(world, player_id)
		for required_id: StringName in next_def.required_buildings:
			_ensure_building(world, player_id, required_id)
		if not String(next_def.host_building_id).strip_edges().is_empty():
			_ensure_building(world, player_id, next_def.host_building_id)
		var result: Dictionary = world.request_advance_age(player_id)
		assert_true(bool(result.get("ok", false)), "request_advance_age failed: %s" % str(result))
		if not bool(result.get("ok", false)):
			return
		_simulate(world, next_def.advance_time_seconds + 0.2)
		assert_eq(world.get_current_age(player_id), next_def.age_id)


func test_world_initial_age_state_unlocks_perks_and_population() -> void:
	var world: SkirmishWorld = await _create_world()
	var service: AgeService = world.get_age_service()
	assert_not_null(service)
	assert_eq(service.get_parent(), world)
	assert_false(service.is_auto_process())
	assert_eq(world.get_current_age(PLAYER), &"age.outpost")
	assert_eq(world.get_current_age_definition(PLAYER).display_name, "Outpost Age")
	assert_eq(world.get_current_age_definition(PLAYER).order, 1)
	assert_eq(world.get_next_age_definition(PLAYER).age_id, &"age.feudal")
	assert_false(world.is_advancing_age(PLAYER))
	assert_almost_eq(world.get_age_advance_progress(PLAYER), 0.0)
	assert_almost_eq(world.get_age_advance_remaining(PLAYER), 0.0)
	assert_eq(world.get_age_advance_cost(PLAYER), {"wood": 0, "stone": 0, "gold": 0, "food": 250})
	assert_eq(world.get_age_advance_cost(PLAYER), world.get_next_age_definition(PLAYER).get_advance_cost())
	# Starting valley stock (100 food) cannot afford the 250-food Feudal advance.
	assert_eq(world.get_age_advance_block_reason(PLAYER), &"not_enough_resources")
	assert_eq(world.get_age_population_bonus(PLAYER), 0)
	var neutral: Dictionary = SkirmishTechBonuses.combine_effects({}, {})
	assert_eq(world.get_age_perk_effects(PLAYER), neutral)
	assert_eq(world.get_effects(PLAYER), neutral)
	assert_eq(world.get_population(PLAYER), {"used": 3, "cap": 15})
	var units: Array[StringName] = world.get_unlocked_unit_ids(PLAYER)
	var buildings: Array[StringName] = world.get_unlocked_building_ids(PLAYER)
	var techs: Array[StringName] = world.get_unlocked_technology_ids(PLAYER)
	assert_eq(units.size(), 9)
	assert_eq(buildings.size(), 13)
	assert_eq(techs.size(), 5)
	for unit_id: StringName in [&"unit.worker", &"unit.militia", &"unit.swordsman", &"unit.spearman", &"unit.archer", &"unit.crossbowman", &"unit.cavalry", &"unit.catapult", &"unit.healer"]:
		assert_true(units.has(unit_id) and world.is_unit_unlocked(PLAYER, unit_id), "Outpost unit %s" % String(unit_id))
	for building_id: StringName in [&"building.town_center", &"building.campfire", &"building.house", &"building.resource_camp", &"building.barracks", &"building.archery_range", &"building.stable", &"building.workshop", &"building.watchtower", &"building.blacksmith", &"building.healing_shrine", &"building.field", &"building.wooden_bridge"]:
		assert_true(buildings.has(building_id) and world.is_building_unlocked(PLAYER, building_id), "Outpost building %s" % String(building_id))
	for tech_id: StringName in [&"tech.agriculture", &"tech.bronze_weapons", &"tech.fletching", &"tech.husbandry", &"tech.masonry"]:
		assert_true(techs.has(tech_id) and world.is_technology_unlocked(PLAYER, tech_id), "Outpost tech %s" % String(tech_id))
	for locked_unit: StringName in [&"unit.skirmisher", &"unit.man_at_arms", &"unit.lancer", &"unit.ballista", &"unit.rogue", &"unit.paladin"]:
		assert_false(world.is_unit_unlocked(PLAYER, locked_unit), "%s locked in Outpost" % String(locked_unit))
	for locked_building: StringName in [&"building.wooden_wall", &"building.wooden_gate", &"building.guard_tower", &"building.reinforced_wall", &"building.reinforced_gate", &"building.ballista_tower", &"building.market", &"building.grand_bastion", &"building.great_gate"]:
		assert_false(world.is_building_unlocked(PLAYER, locked_building))
	for locked_tech: StringName in [&"tech.toolmaking", &"tech.castle_engineering", &"tech.imperial_guard"]:
		assert_false(world.is_technology_unlocked(PLAYER, locked_tech))
	assert_eq(world.get_unlocking_age_definition(&"unit.skirmisher").age_id, &"age.feudal")
	assert_eq(world.get_unlocking_age_definition(&"building.wooden_wall").age_id, &"age.feudal")
	assert_eq(world.get_unlocking_age_definition(&"building.guard_tower").age_id, &"age.feudal")
	assert_eq(world.get_unlocking_age_definition(&"unit.man_at_arms").age_id, &"age.castle")
	assert_eq(world.get_unlocking_age_definition(&"building.reinforced_wall").age_id, &"age.castle")
	assert_eq(world.get_unlocking_age_definition(&"building.reinforced_gate").age_id, &"age.castle")
	assert_eq(world.get_unlocking_age_definition(&"building.great_gate").age_id, &"age.imperial")
	assert_eq(world.get_unlocking_age_definition(&"tech.veteran_arms").age_id, &"age.castle")
	assert_eq(world.get_unlocking_age_definition(&"tech.imperial_guard").age_id, &"age.imperial")
	assert_null(world.get_unlocking_age_definition(&"unit.unknown"))


func test_age_advance_rejection_matrix_spends_nothing() -> void:
	var world: SkirmishWorld = await _create_world()
	var started: Array = []
	var advanced: Array = []
	world.age_advance_started.connect(func(player_id: int, age_id: StringName) -> void:
		started.append([player_id, age_id]))
	world.age_advanced.connect(func(player_id: int, previous_id: StringName, new_id: StringName) -> void:
		advanced.append([player_id, previous_id, new_id]))
	# Invalid player ids reject before anything else.
	for invalid_id: int in [0, 3, -1, 99]:
		var before_invalid: Dictionary = world.get_player_resources(PLAYER)
		assert_eq(world.can_advance_age(invalid_id), {"ok": false, "reason": &"not_owner"})
		assert_eq(world.request_advance_age(invalid_id), {"ok": false, "reason": &"not_owner"})
		assert_eq(world.get_player_resources(PLAYER), before_invalid)
	# Affordability: exact 250 food is required; wood/stone/gold do not substitute.
	_set_resources(world, PLAYER, 500, 500, 500, 249)
	assert_eq(world.can_advance_age(PLAYER), {"ok": false, "reason": &"not_enough_resources"})
	assert_eq(world.get_age_advance_block_reason(PLAYER), &"not_enough_resources")
	assert_eq(world.request_advance_age(PLAYER), {"ok": false, "reason": &"not_enough_resources"})
	assert_eq(world.get_player_resources(PLAYER), {"wood": 500, "stone": 500, "gold": 500, "food": 249})
	_set_resources(world, PLAYER, 500, 500, 500, 0)
	assert_eq(world.can_advance_age(PLAYER), {"ok": false, "reason": &"not_enough_resources"})
	assert_eq(world.request_advance_age(PLAYER), {"ok": false, "reason": &"not_enough_resources"})
	assert_eq(world.get_player_resources(PLAYER), {"wood": 500, "stone": 500, "gold": 500, "food": 0})
	assert_true(started.is_empty() and advanced.is_empty())
	assert_false(world.is_advancing_age(PLAYER))
	# Advancing: second request rejects without spending until completion.
	_set_resources(world, PLAYER, 500, 500, 500, 500)
	assert_eq(world.request_advance_age(PLAYER), {"ok": true, "reason": &"ok"})
	var after_first: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(after_first, {"wood": 500, "stone": 500, "gold": 500, "food": 250})
	assert_eq(world.can_advance_age(PLAYER), {"ok": false, "reason": &"advancing"})
	assert_eq(world.request_advance_age(PLAYER), {"ok": false, "reason": &"advancing"})
	assert_eq(world.get_player_resources(PLAYER), after_first)
	assert_eq(started.size(), 1)
	_simulate(world, 45.2)
	assert_eq(world.get_current_age(PLAYER), &"age.feudal")
	assert_eq(advanced.size(), 1)
	# Missing building: Castle requires a constructed Barracks and Blacksmith.
	_set_resources(world, PLAYER, 500, 500, 500, 500)
	var castle_before: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.can_advance_age(PLAYER), {"ok": false, "reason": &"missing_building"})
	assert_eq(world.request_advance_age(PLAYER), {"ok": false, "reason": &"missing_building"})
	assert_eq(world.get_player_resources(PLAYER), castle_before)
	assert_false(world.is_advancing_age(PLAYER))
	assert_eq(started.size(), 1)
	# Match over: checked after valid player id, before any age/cost checks.
	var enemy_camp: BuildingEntity = _town_center(world, ENEMY)
	enemy_camp.get_state().apply_damage(enemy_camp.get_max_health())
	assert_true(world.is_match_over())
	assert_eq(world.can_advance_age(PLAYER), {"ok": false, "reason": &"match_over"})
	assert_eq(world.request_advance_age(PLAYER), {"ok": false, "reason": &"match_over"})
	assert_eq(world.can_advance_age(99), {"ok": false, "reason": &"not_owner"})
	assert_eq(world.get_player_resources(PLAYER), castle_before)
	assert_eq(advanced.size(), 1)


func test_feudal_advance_costs_timing_signals_feedback_pop_and_unlocks() -> void:
	var world: SkirmishWorld = await _create_world()
	var started: Array = []
	var advanced: Array = []
	var pop_events: Array = []
	var feedbacks: Array = []
	world.age_advance_started.connect(func(player_id: int, age_id: StringName) -> void:
		started.append([player_id, age_id]))
	world.age_advanced.connect(func(player_id: int, previous_id: StringName, new_id: StringName) -> void:
		advanced.append([player_id, previous_id, new_id]))
	world.population_changed.connect(func(player_id: int, used: int, cap: int) -> void:
		if player_id == PLAYER:
			pop_events.append([used, cap]))
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		if player_id == PLAYER:
			feedbacks.append([message, is_error]))
	var worker: SkirmishUnitEntity = _workers(world)[0]
	assert_almost_eq(worker.get_effective_gather_rate(&"wood"), 0.8)
	_set_resources(world, PLAYER, 300, 120, 40, 250)
	assert_eq(world.request_advance_age(PLAYER), {"ok": true, "reason": &"ok"})
	assert_eq(world.get_player_resources(PLAYER), {"wood": 300, "stone": 120, "gold": 40, "food": 0})
	assert_eq(started.size(), 1)
	assert_eq(started[0], [PLAYER, &"age.feudal"] as Array)
	assert_eq(feedbacks[feedbacks.size() - 1], ["Advancing to Feudal Age.", false])
	assert_true(world.is_advancing_age(PLAYER))
	assert_almost_eq(world.get_age_advance_progress(PLAYER), 0.0)
	assert_almost_eq(world.get_age_advance_remaining(PLAYER), 45.0)
	assert_eq(world.get_age_service().get_advancing_to(PLAYER), &"age.feudal")
	world.advance(22.5)
	assert_almost_eq(world.get_age_advance_progress(PLAYER), 0.5, 0.001)
	assert_almost_eq(world.get_age_advance_remaining(PLAYER), 22.5, 0.001)
	assert_eq(world.get_current_age(PLAYER), &"age.outpost")
	assert_true(advanced.is_empty())
	world.advance(22.4)
	assert_true(world.is_advancing_age(PLAYER), "not complete before 45s")
	world.advance(0.2)
	assert_false(world.is_advancing_age(PLAYER))
	assert_almost_eq(world.get_age_advance_progress(PLAYER), 0.0)
	assert_almost_eq(world.get_age_advance_remaining(PLAYER), 0.0)
	assert_eq(started.size(), 1)
	assert_eq(advanced.size(), 1)
	assert_eq(advanced[0], [PLAYER, &"age.outpost", &"age.feudal"] as Array)
	assert_eq(world.get_current_age(PLAYER), &"age.feudal")
	assert_eq(world.get_current_age_definition(PLAYER).display_name, "Feudal Age")
	assert_eq(world.get_next_age_definition(PLAYER).age_id, &"age.castle")
	assert_eq(world.get_age_advance_cost(PLAYER), {"wood": 0, "stone": 0, "gold": 70, "food": 150})
	assert_eq(world.get_age_advance_cost(PLAYER), world.get_next_age_definition(PLAYER).get_advance_cost())
	assert_true(feedbacks.has(["Feudal Age reached!", false]))
	assert_eq(world.get_age_population_bonus(PLAYER), 5)
	assert_eq(world.get_population(PLAYER), {"used": 3, "cap": 20})
	assert_true(pop_events.has([3, 20]))
	world.advance(30.0)
	assert_eq(advanced.size(), 1)
	# Feudal perks: pop +5 and gather x1.05 only (current age totals, not summed).
	var perks: Dictionary = world.get_age_perk_effects(PLAYER)
	assert_almost_eq(float(perks["gather_rate_multiplier"]), 1.05)
	assert_almost_eq(float(perks["unit_health_multiplier"]), 1.0)
	assert_almost_eq(float(perks["building_health_multiplier"]), 1.0)
	assert_almost_eq(float(perks["train_time_multiplier"]), 1.0)
	assert_eq(world.get_effects(PLAYER), perks)
	assert_almost_eq(worker.get_effective_gather_rate(&"wood"), 0.84, 0.0001)
	assert_almost_eq(worker.get_effective_build_power(), 1.0)
	assert_almost_eq(_workers(world, ENEMY)[0].get_effective_gather_rate(&"wood"), 0.8)
	# Cumulative unlocks through Feudal.
	var units: Array[StringName] = world.get_unlocked_unit_ids(PLAYER)
	var buildings: Array[StringName] = world.get_unlocked_building_ids(PLAYER)
	var techs: Array[StringName] = world.get_unlocked_technology_ids(PLAYER)
	assert_eq(units.size(), 27)
	assert_eq(buildings.size(), 26)
	assert_eq(techs.size(), 13)
	for unit_id: StringName in [&"unit.skirmisher", &"unit.longbowman", &"unit.scout", &"unit.war_hound", &"unit.banner_bearer", &"unit.rogue", &"unit.mercenary", &"unit.slinger", &"unit.horse_archer", &"unit.pikeman", &"unit.scout_skiff", &"unit.merchant_cog", &"unit.transport_ship"]:
		assert_true(world.is_unit_unlocked(PLAYER, unit_id), "Feudal unit %s" % String(unit_id))
	for building_id: StringName in [&"building.wooden_wall", &"building.stone_wall", &"building.guard_tower", &"building.market", &"building.tavern", &"building.dock", &"building.hunting_lodge", &"building.farm", &"building.wooden_gate", &"building.stone_gate", &"building.barracks_veteran", &"building.archery_range_veteran", &"building.stable_veteran"]:
		assert_true(world.is_building_unlocked(PLAYER, building_id), "Feudal building %s" % String(building_id))
	for tech_id: StringName in [&"tech.toolmaking", &"tech.iron_weapons", &"tech.bodkin_arrow", &"tech.scale_armor", &"tech.conscription", &"tech.chain_mail", &"tech.hunting_tactics", &"tech.reinforced_transports"]:
		assert_true(world.is_technology_unlocked(PLAYER, tech_id), "Feudal tech %s" % String(tech_id))
	for locked_unit: StringName in [&"unit.man_at_arms", &"unit.halberdier", &"unit.berserker", &"unit.lancer", &"unit.ballista", &"unit.knight", &"unit.trebuchet", &"unit.paladin", &"unit.champion"]:
		assert_false(world.is_unit_unlocked(PLAYER, locked_unit), "Castle unit %s still locked" % String(locked_unit))
	for locked_building: StringName in [&"building.reinforced_wall", &"building.reinforced_gate", &"building.ballista_tower", &"building.command_post", &"building.grand_bastion", &"building.great_gate", &"building.bazaar", &"building.great_wall", &"building.barracks_elite", &"building.archery_range_elite", &"building.stable_elite"]:
		assert_false(world.is_building_unlocked(PLAYER, locked_building))
	for locked_tech: StringName in [&"tech.castle_engineering", &"tech.veteran_arms", &"tech.volley_tactics", &"tech.arms_mastery", &"tech.engineering_corps", &"tech.imperial_guard", &"tech.imperial_logistics", &"tech.imperial_administration"]:
		assert_false(world.is_technology_unlocked(PLAYER, locked_tech))


func test_age_locked_content_rejected_without_spending() -> void:
	var world: SkirmishWorld = await _create_world()
	_top_up(world, PLAYER)
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var buildings_to_build: Array[StringName] = [
		&"building.resource_camp", &"building.barracks", &"building.archery_range",
		&"building.stable", &"building.healing_shrine", &"building.workshop", &"building.watchtower",
	]
	for building_id: StringName in buildings_to_build:
		_ensure_building(world, PLAYER, building_id)
	# Agriculture at Outpost so toolmaking's only remaining gate is the age.
	assert_eq(world.request_research(PLAYER, &"tech.agriculture"), {"ok": true, "reason": &"ok"})
	_simulate(world, world.get_technology_definition(&"tech.agriculture").research_time_seconds + 0.2)
	assert_true(world.get_researched_technologies(PLAYER).has(&"tech.agriculture"), "agriculture research completed")
	var feedbacks: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		if player_id == PLAYER:
			feedbacks.append([message, is_error]))
	# Locked build placement / request (Wooden Wall and Stone Wall are Feudal).
	var blocked_spot: Vector3 = camp.global_position + Vector3(6.0, 0.0, 0.0)
	for wall_id: StringName in [&"building.wooden_wall", &"building.stone_wall"]:
		assert_true(PrerequisiteFixture.placement_matches(world.can_place_building(PLAYER, wall_id, blocked_spot, false), false, &"age_locked"), "age_locked wall %s: %s" % [String(wall_id), str(world.can_place_building(PLAYER, wall_id, blocked_spot, false))])
		var before_wall: Dictionary = world.get_player_resources(PLAYER)
		var count_before: int = world.get_buildings(PLAYER).size()
		feedbacks.clear()
		assert_eq(world.request_build(PLAYER, _ids([_workers(world)[0].entity_id]), wall_id, blocked_spot), {"ok": false, "reason": &"age_locked", "building": null})
		assert_eq(world.get_player_resources(PLAYER), before_wall)
		assert_eq(world.get_buildings(PLAYER).size(), count_before)
		assert_eq(feedbacks[feedbacks.size() - 1], ["Requires Feudal Age.", true], "locked build feedback")
	# Reinforced Wall is Castle-unlocked; age gating rejects it before placement checks.
	assert_true(PrerequisiteFixture.placement_matches(world.can_place_building(PLAYER, &"building.reinforced_wall", blocked_spot, false), false, &"age_locked"), "reinforced wall age_locked: %s" % str(world.can_place_building(PLAYER, &"building.reinforced_wall", blocked_spot, false)))
	# Locked training per building. Tier II/III units are not yet on the Tier I
	# rosters in Outpost (they reject as cannot_train before any age check);
	# these entries are Tier I/untiered units gated purely by age.
	var locked_trains: Array = [
		[&"building.archery_range", &"unit.skirmisher", "Requires Feudal Age."],
		[&"building.stable", &"unit.scout", "Requires Feudal Age."],
		[&"building.stable", &"unit.war_hound", "Requires Feudal Age."],
		[&"building.healing_shrine", &"unit.banner_bearer", "Requires Feudal Age."],
		[&"building.workshop", &"unit.ballista", "Requires Castle Age."],
	]
	for entry: Array in locked_trains:
		var building: BuildingEntity = _first_building(world, PLAYER, entry[0] as StringName)
		assert_not_null(building)
		var before_train: Dictionary = world.get_player_resources(PLAYER)
		feedbacks.clear()
		assert_eq(world.request_train(PLAYER, building.entity_id, entry[1] as StringName), {"ok": false, "reason": &"age_locked"})
		assert_eq(world.get_player_resources(PLAYER), before_train, "locked train spends nothing")
		assert_true(world.get_production_queue(building.entity_id).is_empty(), "locked train queue empty %s" % str(entry[1]))
		assert_eq(feedbacks[feedbacks.size() - 1][0], entry[2])
	# Locked drill checks the target age after building/trains and before cost.
	var worker: SkirmishUnitEntity = _workers(world)[0]
	var stable: BuildingEntity = _first_building(world, PLAYER, &"building.stable")
	var barracks: BuildingEntity = _first_building(world, PLAYER, &"building.barracks")
	var before_drill: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.can_drill_worker(PLAYER, worker.entity_id, stable.entity_id, &"unit.scout"), {"ok": false, "reason": &"age_locked"})
	feedbacks.clear()
	assert_eq(world.request_drill_worker(PLAYER, worker.entity_id, stable.entity_id, &"unit.scout"), {"ok": false, "reason": &"age_locked"})
	assert_eq(feedbacks[feedbacks.size() - 1], ["Requires Feudal Age.", true])
	assert_eq(world.can_drill_worker(PLAYER, worker.entity_id, barracks.entity_id, &"unit.axeman"), {"ok": false, "reason": &"age_locked"})
	assert_eq(world.request_drill_worker(PLAYER, worker.entity_id, barracks.entity_id, &"unit.axeman"), {"ok": false, "reason": &"age_locked"})
	assert_eq(world.get_player_resources(PLAYER), before_drill)
	assert_not_null(world.get_entity_by_id(worker.entity_id))
	assert_true(world.get_production_queue(stable.entity_id).is_empty(), "locked drill stable queue empty")
	assert_true(world.get_production_queue(barracks.entity_id).is_empty(), "locked drill barracks queue empty")
	# Locked upgrade: Watchtower -> Guard Tower needs Feudal.
	var watchtower: BuildingEntity = _first_building(world, PLAYER, &"building.watchtower")
	assert_eq(world.can_upgrade_building(PLAYER, watchtower.entity_id), {"ok": false, "reason": &"age_locked", "target_id": &"building.guard_tower"})
	feedbacks.clear()
	assert_eq(world.request_upgrade_building(PLAYER, watchtower.entity_id), {"ok": false, "reason": &"age_locked"})
	assert_eq(feedbacks[feedbacks.size() - 1], ["Requires Feudal Age.", true])
	assert_eq(world.get_player_resources(PLAYER), before_drill)
	assert_false(watchtower.is_upgrading())
	# Locked research: age gate before tree prerequisite/building checks.
	for entry: Array in [
		[&"tech.toolmaking", "Requires Feudal Age."],
		[&"tech.castle_engineering", "Requires Castle Age."],
		[&"tech.imperial_guard", "Requires Imperial Age."],
	]:
		var before_research: Dictionary = world.get_player_resources(PLAYER)
		assert_eq(world.can_research(PLAYER, entry[0] as StringName), {"ok": false, "reason": &"age_locked"})
		feedbacks.clear()
		assert_eq(world.request_research(PLAYER, entry[0] as StringName), {"ok": false, "reason": &"age_locked"})
		assert_eq(world.get_player_resources(PLAYER), before_research, "locked research spends nothing")
		assert_eq(world.get_active_research(PLAYER), &"")
		assert_eq(feedbacks[feedbacks.size() - 1], [entry[1], true])
	# --- Advance to Feudal: tier-1 of the new age unlocks. ---
	_set_resources(world, PLAYER, 500, 500, 500, 500)
	assert_eq(world.request_advance_age(PLAYER), {"ok": true, "reason": &"ok"})
	_simulate(world, world.get_next_age_definition(PLAYER).advance_time_seconds + 0.2)
	assert_eq(world.get_current_age(PLAYER), &"age.feudal")
	_top_up(world, PLAYER)
	# Stone Wall direct placement needs a completed Wooden Wall prerequisite.
	PrerequisiteFixture.ensure_building(world, PLAYER, &"building.wooden_wall", camp.global_position)
	# Feudal buildings now placeable; build a Wooden Wall site.
	for wall_id: StringName in [&"building.wooden_wall", &"building.stone_wall"]:
		var wall_pos: Vector3 = _find_open_position(world, PLAYER, wall_id, camp.global_position)
		assert_true(is_finite(wall_pos.x), "Feudal %s has a valid placement" % String(wall_id))
	assert_true(bool(world.request_build(PLAYER, _ids([_workers(world)[0].entity_id]), &"building.wooden_wall", _find_open_position(world, PLAYER, &"building.wooden_wall", camp.global_position))["ok"]), "feudal wooden wall build accepted")
	# Feudal units trainable from their production buildings (Tier I rosters;
	# Longbowman is now an Elite Archery Range Tier III unit).
	var allowed_trains: Array = [
		[&"building.archery_range", &"unit.skirmisher"],
		[&"building.stable", &"unit.scout"],
		[&"building.stable", &"unit.war_hound"],
		[&"building.healing_shrine", &"unit.banner_bearer"],
	]
	for entry: Array in allowed_trains:
		var producer: BuildingEntity = _first_building(world, PLAYER, entry[0] as StringName)
		assert_eq(world.request_train(PLAYER, producer.entity_id, entry[1] as StringName), {"ok": true, "reason": &"ok"}, "Feudal train %s" % String(entry[1]))
	# Feudal tier-2 research (Agriculture already done, Resource Camp built).
	assert_eq(world.can_research(PLAYER, &"tech.toolmaking"), {"ok": true, "reason": &"ok"})
	assert_eq(world.request_research(PLAYER, &"tech.toolmaking"), {"ok": true, "reason": &"ok"})
	assert_eq(world.get_active_research(PLAYER), &"tech.toolmaking")
	_simulate(world, world.get_technology_definition(&"tech.toolmaking").research_time_seconds + 0.2)
	assert_true(world.get_researched_technologies(PLAYER).has(&"tech.toolmaking"))
	# Guard Tower upgrade allowed at Feudal; Ballista Tower still Castle-locked.
	assert_eq(world.can_upgrade_building(PLAYER, watchtower.entity_id), {"ok": true, "reason": &"ok", "target_id": &"building.guard_tower"})
	assert_eq(world.request_upgrade_building(PLAYER, watchtower.entity_id), {"ok": true, "reason": &"ok"})
	_simulate(world, world.get_building_definition(&"building.guard_tower").build_time_seconds + 0.2)
	assert_true(watchtower.is_constructed() and not watchtower.is_upgrading(), "guard tower upgrade completed")
	assert_eq(watchtower.get_definition().building_id, &"building.guard_tower")
	var before_ballista: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.can_upgrade_building(PLAYER, watchtower.entity_id), {"ok": false, "reason": &"age_locked", "target_id": &"building.ballista_tower"})
	feedbacks.clear()
	assert_eq(world.request_upgrade_building(PLAYER, watchtower.entity_id), {"ok": false, "reason": &"age_locked"})
	assert_eq(world.get_player_resources(PLAYER), before_ballista)
	assert_eq(feedbacks[feedbacks.size() - 1], ["Requires Castle Age.", true])
	# Feudal unlocks Veteran tiers: upgrade Barracks and Stable in place so their
	# Tier II roster units can prove Castle/Imperial age locks (Berserker, Lancer).
	for tiered_building: BuildingEntity in [barracks, stable]:
		var tier2_id: StringName = tiered_building.definition.upgrades_to
		_top_up(world, PLAYER)
		assert_eq(world.request_upgrade_building(PLAYER, tiered_building.entity_id, tier2_id), {"ok": true, "reason": &"ok"}, "Feudal Veteran upgrade starts")
		_simulate(world, world.get_upgrade_time(tiered_building.entity_id, tier2_id) + 0.2)
		assert_eq(tiered_building.definition.building_id, tier2_id, "Veteran tier active in Feudal")
	# Castle units and technologies remain locked during Feudal.
	var workshop: BuildingEntity = _first_building(world, PLAYER, &"building.workshop")
	for entry: Array in [
		[barracks, &"unit.berserker"],
		[stable, &"unit.lancer"],
		[workshop, &"unit.ballista"],
	]:
		var castle_producer: BuildingEntity = entry[0] as BuildingEntity
		var before_castle_train: Dictionary = world.get_player_resources(PLAYER)
		assert_eq(world.request_train(PLAYER, castle_producer.entity_id, entry[1] as StringName), {"ok": false, "reason": &"age_locked"})
		assert_eq(world.get_player_resources(PLAYER), before_castle_train)
	for locked_tech: StringName in [&"tech.castle_engineering", &"tech.veteran_arms", &"tech.volley_tactics", &"tech.arms_mastery", &"tech.engineering_corps", &"tech.imperial_logistics", &"tech.imperial_administration"]:
		var before_locked_tech: Dictionary = world.get_player_resources(PLAYER)
		assert_eq(world.can_research(PLAYER, locked_tech), {"ok": false, "reason": &"age_locked"})
		assert_eq(world.request_research(PLAYER, locked_tech), {"ok": false, "reason": &"age_locked"})
		assert_eq(world.get_player_resources(PLAYER), before_locked_tech)
	# Feudal drill into a newly unlocked unit succeeds.
	var drill_worker: SkirmishUnitEntity = _workers(world)[1]
	assert_eq(world.can_drill_worker(PLAYER, drill_worker.entity_id, stable.entity_id, &"unit.scout"), {"ok": true, "reason": &"ok"})
	assert_eq(world.request_drill_worker(PLAYER, drill_worker.entity_id, stable.entity_id, &"unit.scout"), {"ok": true, "reason": &"ok"})
	assert_eq(world.get_production_queue_entries(stable.entity_id).back(), {"unit_id": &"unit.scout", "is_drill": true})


func test_castle_advance_requires_barracks_and_blacksmith_unlocks_and_perks() -> void:
	var world: SkirmishWorld = await _create_world()
	_advance_age_public(world, PLAYER, 2)
	assert_eq(world.get_current_age(PLAYER), &"age.feudal")
	var started: Array = []
	var advanced: Array = []
	var feedbacks: Array = []
	var pop_events: Array = []
	world.age_advance_started.connect(func(player_id: int, age_id: StringName) -> void:
		if player_id == PLAYER:
			started.append(age_id))
	world.age_advanced.connect(func(player_id: int, previous_id: StringName, new_id: StringName) -> void:
		if player_id == PLAYER:
			advanced.append([previous_id, new_id]))
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		if player_id == PLAYER:
			feedbacks.append([message, is_error]))
	world.population_changed.connect(func(player_id: int, used: int, cap: int) -> void:
		if player_id == PLAYER:
			pop_events.append([used, cap]))
	_set_resources(world, PLAYER, 500, 500, 500, 500)
	assert_eq(world.can_advance_age(PLAYER), {"ok": false, "reason": &"missing_building"})
	assert_eq(world.request_advance_age(PLAYER), {"ok": false, "reason": &"missing_building"})
	assert_eq(world.get_player_resources(PLAYER), {"wood": 500, "stone": 500, "gold": 500, "food": 500})
	_top_up(world, PLAYER)
	_ensure_building(world, PLAYER, &"building.barracks")
	_set_resources(world, PLAYER, 500, 500, 500, 500)
	assert_eq(world.can_advance_age(PLAYER), {"ok": false, "reason": &"missing_building"}, "Blacksmith still required")
	assert_eq(world.request_advance_age(PLAYER), {"ok": false, "reason": &"missing_building"})
	assert_eq(world.get_player_resources(PLAYER), {"wood": 500, "stone": 500, "gold": 500, "food": 500})
	_top_up(world, PLAYER)
	_ensure_building(world, PLAYER, &"building.blacksmith")
	# Blacksmith setup spawns its completed Resource Camp prerequisite (+5 pop).
	assert_eq(world.get_population(PLAYER), {"used": 3, "cap": 32})
	var militia: SkirmishUnitEntity = _floor_units(world, PLAYER)[0]
	assert_almost_eq(militia.get_max_health(), 60.0)
	militia.get_state().apply_damage(30.0)
	var camp: BuildingEntity = _town_center(world, PLAYER)
	camp.get_state().apply_damage(camp.get_max_health() * 0.5)
	_set_resources(world, PLAYER, 500, 500, 500, 500)
	assert_eq(world.can_advance_age(PLAYER), {"ok": true, "reason": &"ok"})
	assert_eq(world.request_advance_age(PLAYER), {"ok": true, "reason": &"ok"})
	assert_eq(world.get_player_resources(PLAYER), {"wood": 500, "stone": 500, "gold": 430, "food": 350})
	assert_eq(started, [&"age.castle"] as Array)
	assert_eq(feedbacks[feedbacks.size() - 1], ["Advancing to Castle Age.", false])
	world.advance(31.9)
	assert_true(world.is_advancing_age(PLAYER), "Castle advance takes 32s")
	assert_eq(world.get_current_age(PLAYER), &"age.feudal")
	world.advance(0.2)
	assert_eq(world.get_current_age(PLAYER), &"age.castle")
	assert_eq(advanced, [[&"age.feudal", &"age.castle"]] as Array)
	assert_false(world.is_advancing_age(PLAYER))
	assert_eq(feedbacks[feedbacks.size() - 1], ["Castle Age reached!", false])
	assert_eq(world.get_age_population_bonus(PLAYER), 10)
	assert_eq(world.get_population(PLAYER), {"used": 3, "cap": 37})
	assert_true(pop_events.has([3, 37]))
	# Castle unlocks cumulative roster/buildings/technologies; Imperial stays locked.
	var units: Array[StringName] = world.get_unlocked_unit_ids(PLAYER)
	var buildings: Array[StringName] = world.get_unlocked_building_ids(PLAYER)
	var techs: Array[StringName] = world.get_unlocked_technology_ids(PLAYER)
	assert_eq(units.size(), 53)
	assert_eq(buildings.size(), 39)
	assert_eq(techs.size(), 19)
	for unit_id: StringName in [&"unit.man_at_arms", &"unit.halberdier", &"unit.berserker", &"unit.lancer", &"unit.ballista", &"unit.marksman", &"unit.knight", &"unit.royal_guard", &"unit.battle_mage", &"unit.alchemist", &"unit.trebuchet", &"unit.battering_ram", &"unit.fire_thrower", &"unit.ballista_galley", &"unit.turtle_ship"]:
		assert_true(world.is_unit_unlocked(PLAYER, unit_id), "Castle unit %s" % String(unit_id))
	for building_id: StringName in [&"building.reinforced_wall", &"building.reinforced_gate", &"building.ballista_tower", &"building.siege_foundry", &"building.command_post", &"building.university", &"building.mill", &"building.shipyard", &"building.barracks_elite", &"building.archery_range_elite", &"building.stable_elite"]:
		assert_true(world.is_building_unlocked(PLAYER, building_id))
	for locked_unit: StringName in [&"unit.paladin", &"unit.champion"]:
		assert_false(world.is_unit_unlocked(PLAYER, locked_unit), "Imperial unit %s still locked" % String(locked_unit))
	assert_false(world.is_building_unlocked(PLAYER, &"building.grand_bastion"), "Grand Bastion locked until Imperial")
	for tech_id: StringName in [&"tech.castle_engineering", &"tech.veteran_arms", &"tech.volley_tactics", &"tech.arms_mastery", &"tech.engineering_corps", &"tech.armored_transports"]:
		assert_true(world.is_technology_unlocked(PLAYER, tech_id))
	for locked_tech: StringName in [&"tech.imperial_guard", &"tech.imperial_logistics", &"tech.imperial_administration"]:
		assert_false(world.is_technology_unlocked(PLAYER, locked_tech))
	# Castle perks only (not summed with Feudal): pop +10, gather 1.05, health 1.10.
	var perks: Dictionary = world.get_age_perk_effects(PLAYER)
	assert_almost_eq(float(perks["gather_rate_multiplier"]), 1.05)
	assert_almost_eq(float(perks["unit_health_multiplier"]), 1.10)
	assert_almost_eq(float(perks["building_health_multiplier"]), 1.10)
	assert_almost_eq(float(perks["train_time_multiplier"]), 1.0)
	assert_eq(world.get_effects(PLAYER), perks)
	assert_almost_eq(_workers(world)[0].get_effective_gather_rate(&"wood"), 0.84, 0.0001)
	# Existing damaged unit/building keep their health ratio at the new ceiling.
	assert_almost_eq(militia.get_max_health(), 66.0)
	assert_almost_eq(militia.get_health(), 33.0)
	assert_true(militia.is_alive())
	assert_almost_eq(camp.get_max_health(), 1500.0 * 1.10)
	assert_almost_eq(camp.get_health(), 1500.0 * 1.10 * 0.5)
	assert_true(camp.is_alive())
	assert_almost_eq(_first_building(world, PLAYER, &"building.barracks").get_max_health(), 520.0 * 1.10)
	assert_almost_eq(_first_building(world, PLAYER, &"building.blacksmith").get_max_health(), 480.0 * 1.10)
	# New spawns use resolved full stats.
	var trained: Array[SkirmishUnitEntity] = []
	world.unit_trained.connect(func(unit: SkirmishUnitEntity) -> void:
		if unit.owner_player_id == PLAYER:
			trained.append(unit))
	_set_resources(world, PLAYER, 500, 500, 500, 500)
	var barracks: BuildingEntity = _first_building(world, PLAYER, &"building.barracks")
	# Man-at-Arms requires the Elite Barracks (Tier III); climb the per-building
	# Veteran -> Elite chain before training the Castle unit.
	for tier_target_id: StringName in [&"building.barracks_veteran", &"building.barracks_elite"]:
		_top_up(world, PLAYER)
		assert_eq(world.request_upgrade_building(PLAYER, barracks.entity_id, tier_target_id), {"ok": true, "reason": &"ok"}, "Castle tier upgrade %s" % String(tier_target_id))
		_simulate(world, world.get_upgrade_time(barracks.entity_id, tier_target_id) + 0.2)
		assert_eq(barracks.definition.building_id, tier_target_id, "barracks reached %s" % String(tier_target_id))
	_set_resources(world, PLAYER, 500, 500, 500, 500)
	assert_eq(world.request_train(PLAYER, barracks.entity_id, &"unit.man_at_arms"), {"ok": true, "reason": &"ok"})
	_simulate(world, world.get_unit_definition(&"unit.man_at_arms").train_time_seconds + 0.2)
	assert_eq(trained.size(), 1)
	assert_almost_eq(trained[0].get_max_health(), 150.0 * 1.10)
	assert_almost_eq(trained[0].get_health(), 150.0 * 1.10)
	assert_almost_eq(trained[0].get_attack_damage(), 20.0)


func test_imperial_advance_requires_workshop_perks_stack_with_techs_and_refresh_ratio() -> void:
	var world: SkirmishWorld = await _create_world()
	_top_up(world, PLAYER)
	_ensure_building(world, PLAYER, &"building.barracks")
	_ensure_building(world, PLAYER, &"building.blacksmith")
	_ensure_building(world, PLAYER, &"building.resource_camp")
	_advance_age_public(world, PLAYER, 3)
	assert_eq(world.get_current_age(PLAYER), &"age.castle")
	_top_up(world, PLAYER)
	_ensure_building(world, PLAYER, &"building.watchtower")
	var watchtower: BuildingEntity = _first_building(world, PLAYER, &"building.watchtower")
	for tech_id: StringName in [&"tech.agriculture", &"tech.bronze_weapons", &"tech.scale_armor"]:
		_top_up(world, PLAYER)
		assert_eq(world.request_research(PLAYER, tech_id), {"ok": true, "reason": &"ok"}, "research %s" % String(tech_id))
		_simulate(world, world.get_technology_definition(tech_id).research_time_seconds + 0.2)
		assert_true(world.get_researched_technologies(PLAYER).has(tech_id))
	var worker: SkirmishUnitEntity = _workers(world)[0]
	assert_eq(world.request_specialize_worker(PLAYER, worker.entity_id, &"worker.farmer"), {"ok": true, "reason": &"ok"})
	var castle_effects: Dictionary = world.get_effects(PLAYER)
	assert_almost_eq(float(castle_effects["gather_rate_multiplier"]), 1.05 * 1.15, 0.0001)
	assert_almost_eq(float(castle_effects["unit_health_multiplier"]), 1.10 * 1.20, 0.0001)
	assert_almost_eq(float(castle_effects["melee_damage_multiplier"]), 1.20, 0.0001)
	assert_almost_eq(worker.get_effective_gather_rate(&"wood"), 0.8 * 1.2075 * 1.6, 0.0001, "Farmer stacking: 1.5456")
	assert_almost_eq(_workers(world)[1].get_effective_gather_rate(&"wood"), 0.8 * 1.2075, 0.0001, "generic worker 0.966")
	var militia: SkirmishUnitEntity = _floor_units(world, PLAYER)[0]
	assert_almost_eq(militia.get_max_health(), 79.2)
	militia.get_state().apply_damage(militia.get_health() * 0.75)
	var militia_ratio: float = militia.get_health() / militia.get_max_health()
	assert_almost_eq(militia_ratio, 0.25, 0.001)
	var camp: BuildingEntity = _town_center(world, PLAYER)
	assert_almost_eq(camp.get_max_health(), 1500.0 * 1.10)
	camp.get_state().apply_damage(camp.get_health() * 0.5)
	assert_almost_eq(camp.get_health(), 1500.0 * 1.10 * 0.5)
	assert_almost_eq(watchtower.get_max_health(), 420.0 * 1.10)
	assert_almost_eq(watchtower.get_attack_damage(), 14.0)
	# Imperial requires a constructed Workshop (Barracks + Blacksmith already exist).
	_set_resources(world, PLAYER, 500, 500, 500, 500)
	assert_eq(world.can_advance_age(PLAYER), {"ok": false, "reason": &"missing_building"})
	assert_eq(world.request_advance_age(PLAYER), {"ok": false, "reason": &"missing_building"})
	assert_eq(world.get_player_resources(PLAYER), {"wood": 500, "stone": 500, "gold": 500, "food": 500})
	_top_up(world, PLAYER)
	_ensure_building(world, PLAYER, &"building.workshop")
	var buildings_before: int = world.get_buildings(PLAYER).size()
	var started: Array = []
	var advanced: Array = []
	var feedbacks: Array = []
	world.age_advance_started.connect(func(player_id: int, age_id: StringName) -> void:
		if player_id == PLAYER:
			started.append(age_id))
	world.age_advanced.connect(func(player_id: int, previous_id: StringName, new_id: StringName) -> void:
		if player_id == PLAYER:
			advanced.append([previous_id, new_id]))
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		if player_id == PLAYER:
			feedbacks.append([message, is_error]))
	_set_resources(world, PLAYER, 500, 500, 500, 500)
	assert_eq(world.can_advance_age(PLAYER), {"ok": true, "reason": &"ok"})
	assert_eq(world.request_advance_age(PLAYER), {"ok": true, "reason": &"ok"})
	assert_eq(world.get_player_resources(PLAYER), {"wood": 500, "stone": 500, "gold": 425, "food": 315})
	assert_eq(started, [&"age.imperial"] as Array)
	assert_eq(feedbacks[feedbacks.size() - 1], ["Advancing to Imperial Age.", false])
	world.advance(24.9)
	assert_true(world.is_advancing_age(PLAYER), "Imperial advance takes 25s")
	assert_eq(world.get_current_age(PLAYER), &"age.castle")
	# Queue a unit just before completion: its Castle-era 10s duration must stick.
	var trained: Array[SkirmishUnitEntity] = []
	world.unit_trained.connect(func(unit: SkirmishUnitEntity) -> void:
		if unit.owner_player_id == PLAYER:
			trained.append(unit))
	var barracks: BuildingEntity = _first_building(world, PLAYER, &"building.barracks")
	assert_eq(world.request_train(PLAYER, barracks.entity_id, &"unit.militia"), {"ok": true, "reason": &"ok"})
	world.advance(0.2)
	assert_eq(world.get_current_age(PLAYER), &"age.imperial")
	assert_eq(advanced, [[&"age.castle", &"age.imperial"]] as Array)
	assert_false(world.is_advancing_age(PLAYER))
	assert_eq(feedbacks[feedbacks.size() - 1], ["Imperial Age reached!", false])
	assert_null(world.get_next_age_definition(PLAYER))
	assert_eq(world.get_age_advance_cost(PLAYER), {"wood": 0, "stone": 0, "gold": 0})
	assert_eq(world.get_age_advance_block_reason(PLAYER), &"max_age")
	assert_eq(world.get_unlocked_technology_ids(PLAYER).size(), 22)
	assert_eq(world.get_unlocked_unit_ids(PLAYER).size(), 61)
	assert_eq(world.get_unlocked_building_ids(PLAYER).size(), 42)
	assert_true(world.is_unit_unlocked(PLAYER, &"unit.paladin"))
	assert_true(world.is_unit_unlocked(PLAYER, &"unit.champion"))
	assert_true(world.is_building_unlocked(PLAYER, &"building.grand_bastion"))
	assert_true(world.get_unlocked_technology_ids(PLAYER).has(&"tech.imperial_guard"))
	assert_true(world.get_unlocked_technology_ids(PLAYER).has(&"tech.imperial_logistics"))
	assert_true(world.get_unlocked_technology_ids(PLAYER).has(&"tech.imperial_administration"))
	assert_eq(world.get_age_population_bonus(PLAYER), 20)
	assert_eq(int(world.get_population(PLAYER)["cap"]), 54, "Town Center 15 + buildings 19 (incl. Resource Camp) + Imperial pop 20")
	var perks: Dictionary = world.get_age_perk_effects(PLAYER)
	assert_almost_eq(float(perks["gather_rate_multiplier"]), 1.10)
	assert_almost_eq(float(perks["build_speed_multiplier"]), 1.0)
	assert_almost_eq(float(perks["unit_health_multiplier"]), 1.20)
	assert_almost_eq(float(perks["building_health_multiplier"]), 1.15)
	assert_almost_eq(float(perks["melee_damage_multiplier"]), 1.10)
	assert_almost_eq(float(perks["ranged_damage_multiplier"]), 1.10)
	assert_almost_eq(float(perks["tower_damage_multiplier"]), 1.10)
	assert_almost_eq(float(perks["train_time_multiplier"]), 0.85)
	assert_almost_eq(float(perks["move_speed_multiplier"]), 1.0)
	assert_almost_eq(float(perks["ranged_range_bonus"]), 0.0)
	var effects: Dictionary = world.get_effects(PLAYER)
	assert_almost_eq(float(effects["gather_rate_multiplier"]), 1.10 * 1.15, 0.0001)
	assert_almost_eq(float(effects["build_speed_multiplier"]), 1.0, 0.0001)
	assert_almost_eq(float(effects["unit_health_multiplier"]), 1.20 * 1.20, 0.0001)
	assert_almost_eq(float(effects["building_health_multiplier"]), 1.15, 0.0001)
	assert_almost_eq(float(effects["melee_damage_multiplier"]), 1.10 * 1.20, 0.0001)
	assert_almost_eq(float(effects["ranged_damage_multiplier"]), 1.10, 0.0001)
	assert_almost_eq(float(effects["tower_damage_multiplier"]), 1.10, 0.0001)
	assert_almost_eq(float(effects["train_time_multiplier"]), 0.85, 0.0001)
	assert_almost_eq(worker.get_effective_gather_rate(&"wood"), 0.8 * 1.265 * 1.6, 0.0001)
	assert_almost_eq(_workers(world)[1].get_effective_gather_rate(&"wood"), 0.8 * 1.265, 0.0001)
	assert_almost_eq(_workers(world)[1].get_effective_build_power(), 1.0, 0.0001)
	# Existing entities keep their health ratio at the new ceilings.
	assert_almost_eq(militia.get_max_health(), 86.4)
	assert_almost_eq(militia.get_health(), 86.4 * militia_ratio, 0.05)
	assert_true(militia.is_alive())
	assert_almost_eq(militia.get_attack_damage(), 11.0 * 1.32, 0.001)
	assert_almost_eq(camp.get_max_health(), 1500.0 * 1.15)
	assert_almost_eq(camp.get_health(), 1500.0 * 1.15 * 0.5)
	assert_true(camp.is_alive())
	assert_eq(world.get_buildings(PLAYER).size(), buildings_before, "refresh never destroys buildings")
	assert_almost_eq(_first_building(world, PLAYER, &"building.barracks").get_max_health(), 520.0 * 1.15)
	assert_almost_eq(_first_building(world, PLAYER, &"building.blacksmith").get_max_health(), 480.0 * 1.15)
	assert_almost_eq(watchtower.get_max_health(), 420.0 * 1.15)
	assert_almost_eq(watchtower.get_health(), 420.0 * 1.15)
	assert_almost_eq(watchtower.get_attack_damage(), 15.4)
	# Pre-Imperial queue entry keeps its stored 11s Castle-era duration (not shortened to 9.35s).
	world.advance(10.7)
	assert_true(trained.is_empty(), "old queue entry still running at 10.9s")
	world.advance(0.2)
	assert_eq(trained.size(), 1)
	assert_eq(trained[0].definition.unit_id, &"unit.militia")
	assert_almost_eq(trained[0].get_max_health(), 86.4)
	assert_almost_eq(trained[0].get_health(), 86.4)
	assert_almost_eq(trained[0].get_attack_damage(), 11.0 * 1.32, 0.001)
	# New Imperial queue entry uses train_time x0.85 => 11 * 0.85 = 9.35s.
	trained.clear()
	assert_eq(world.request_train(PLAYER, barracks.entity_id, &"unit.militia"), {"ok": true, "reason": &"ok"})
	world.advance(9.2)
	assert_true(trained.is_empty(), "Imperial militia training takes 9.35s")
	world.advance(0.2)
	assert_eq(trained.size(), 1)
	assert_almost_eq(trained[0].get_max_health(), 86.4)
	assert_almost_eq(trained[0].get_health(), 86.4)


func _ai_summary(world: SkirmishWorld) -> Dictionary:
	var building_ids: Array[StringName] = []
	for building: BuildingEntity in world.get_buildings(ENEMY):
		if building.definition != null:
			building_ids.append(building.definition.building_id)
	building_ids.sort()
	return {
		"age": world.get_current_age(ENEMY),
		"researched": world.get_researched_technologies(ENEMY),
		"units": world.get_units(ENEMY).size(),
		"buildings": building_ids,
		"resources": world.get_player_resources(ENEMY),
	}


func test_ai_reaches_feudal_deterministically_and_keeps_playing() -> void:
	var world: SkirmishWorld = await _create_world(true)
	# Keep the idle player's Campfire standing so the deterministic AI run can
	# be observed through Feudal and the follow-up economy/military activity.
	_town_center(world, PLAYER).get_state().upgrade_max_health(100000.0)
	var age_events: Array = []
	var completed_research: Array[StringName] = []
	world.age_advanced.connect(func(player_id: int, previous_id: StringName, new_id: StringName) -> void:
		if player_id == ENEMY:
			age_events.append([previous_id, new_id]))
	world.research_completed.connect(func(player_id: int, tech_id: StringName) -> void:
		if player_id == ENEMY:
			completed_research.append(tech_id))
	var ticks: int = 0
	var feudal_tick: int = -1
	# The food-priced Feudal/Castle advances slow the AI opening; 720s lets it
	# reach Castle and finish its first research while remaining deterministic.
	while ticks < 7200 and not world.is_match_over():
		world.advance(0.1)
		ticks += 1
		if feudal_tick < 0 and world.get_current_age(ENEMY) == &"age.feudal":
			feudal_tick = ticks
	assert_greater(feudal_tick, 0, "AI reached Feudal Age within bounded run")
	if feudal_tick < 0:
		return
	assert_less_equal(float(feudal_tick) * 0.1, 320.0, "AI reaches Feudal within 320s")
	assert_true(age_events.has([&"age.outpost", &"age.feudal"]), "AI emitted age advance once")
	assert_true(completed_research.size() >= 1, "AI completed at least one research")
	assert_true(world.get_current_age(ENEMY) == &"age.castle", "AI progressed to Castle Age")
	assert_true(world.get_researched_technologies(ENEMY).size() >= 1)
	var busy_workers: int = 0
	for worker: SkirmishUnitEntity in _workers(world, ENEMY):
		var task: StringName = worker.get_worker_task()
		if task == &"gather" or task == &"deliver" or task == &"build":
			busy_workers += 1
	assert_true(busy_workers >= 1, "AI economy continues after Feudal")
	assert_true(world.get_buildings(ENEMY).size() >= 2, "AI keeps building structures")
	assert_true(world.get_units(ENEMY).size() >= 3, "AI maintains an army")
	var first_summary: Dictionary = _ai_summary(world)
	# Same deterministic tick sequence on a fresh world yields identical state.
	var world2: SkirmishWorld = await _create_world(true)
	_town_center(world2, PLAYER).get_state().upgrade_max_health(100000.0)
	for _tick: int in range(ticks):
		world2.advance(0.1)
	assert_eq(_ai_summary(world2), first_summary, "AI progression is deterministic")
