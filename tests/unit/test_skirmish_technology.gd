extends "res://tests/framework/test_case.gd"
## Deterministic world integration tests for technology research
## (15 technologies, rejection/atomicity, effects stacking with age perks).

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
## Climbs [param building]'s in-place tier chain to [param target_tier] so
## technology tests that train Tier II/III units use a high-enough tier trainer.
func _upgrade_building_to_tier(
	world: SkirmishWorld, player_id: int, building: BuildingEntity, target_tier: int
) -> void:
	var guard: int = 0
	while building.definition != null and building.definition.tier_level < target_tier and guard < 4:
		guard += 1
		_top_up(world, player_id)
		var target_id: StringName = building.definition.upgrades_to
		assert_true(target_id != &"", "tier upgrade target exists for %s" % building.get_display_name())
		if target_id == &"":
			return
		var result: Dictionary = world.request_upgrade_building(player_id, building.entity_id, target_id)
		assert_eq(result, {"ok": true, "reason": &"ok"}, "tier upgrade to %s" % String(target_id))
		if not bool(result.get("ok", false)):
			return
		var duration: float = world.get_upgrade_time(building.entity_id, target_id)
		_simulate(world, duration + 0.2)
		assert_eq(building.definition.building_id, target_id, "tier upgrade completed")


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


## Public-API helper: tops up resources, requests research and ticks past its
## authored duration, asserting success and completion.
func _research_via_public(world: SkirmishWorld, player_id: int, tech_id: StringName) -> void:
	var definition: TechnologyDefinition = world.get_technology_definition(tech_id)
	assert_not_null(definition, "unknown tech %s" % String(tech_id))
	if definition == null:
		return
	_top_up(world, player_id)
	assert_eq(world.request_research(player_id, tech_id), {"ok": true, "reason": &"ok"}, "research %s" % String(tech_id))
	_simulate(world, definition.research_time_seconds + 0.2)
	assert_true(world.get_researched_technologies(player_id).has(tech_id), "completed %s" % String(tech_id))


func test_world_initial_technology_state_and_available_ids() -> void:
	var world: SkirmishWorld = await _create_world()
	var service: TechnologyService = world.get_technology_service()
	assert_not_null(service)
	assert_eq(service.get_parent(), world)
	assert_false(service.is_auto_process())
	assert_eq(world.get_technology_ids().size(), 22)
	assert_true(world.get_technology_ids().has(&"tech.agriculture"))
	assert_true(world.get_technology_ids().has(&"tech.imperial_logistics"))
	for expansion_id: StringName in [
		&"tech.chain_mail", &"tech.hunting_tactics", &"tech.arms_mastery",
		&"tech.engineering_corps", &"tech.imperial_administration",
	]:
		assert_true(world.get_technology_ids().has(expansion_id), "expansion tech %s" % String(expansion_id))
	assert_eq(world.get_researched_technologies(PLAYER), [] as Array[StringName])
	assert_eq(world.get_active_research(PLAYER), &"")
	assert_almost_eq(world.get_research_progress(PLAYER), 0.0)
	assert_almost_eq(world.get_research_remaining(PLAYER), 0.0)
	# No technologies researched: combined effects equal the Outpost age perks.
	assert_eq(world.get_effects(PLAYER), world.get_age_perk_effects(PLAYER))
	var neutral: Dictionary = world.get_effects(PLAYER)
	assert_almost_eq(float(neutral["gather_rate_multiplier"]), 1.0)
	assert_almost_eq(float(neutral["build_speed_multiplier"]), 1.0)
	assert_almost_eq(float(neutral["unit_health_multiplier"]), 1.0)
	assert_almost_eq(float(neutral["building_health_multiplier"]), 1.0)
	assert_almost_eq(float(neutral["melee_damage_multiplier"]), 1.0)
	assert_almost_eq(float(neutral["ranged_damage_multiplier"]), 1.0)
	assert_almost_eq(float(neutral["tower_damage_multiplier"]), 1.0)
	assert_almost_eq(float(neutral["train_time_multiplier"]), 1.0)
	assert_almost_eq(float(neutral["move_speed_multiplier"]), 1.0)
	assert_almost_eq(float(neutral["ranged_range_bonus"]), 0.0)
	# No technology is available at start: Agriculture is hosted by the Resource Camp
	# (not yet built) and Bronze Weapons by the Blacksmith.
	assert_eq(world.get_available_research_ids(PLAYER), [] as Array[StringName])
	assert_eq(world.can_research(PLAYER, &"tech.agriculture"), {"ok": false, "reason": &"missing_building"})
	assert_eq(world.can_research(PLAYER, &"tech.bronze_weapons"), {"ok": false, "reason": &"missing_building"})
	# Tier-2+ technologies are age-gated before prerequisites/buildings are checked.
	for locked_id: StringName in [
		&"tech.toolmaking", &"tech.iron_weapons", &"tech.bodkin_arrow", &"tech.scale_armor",
		&"tech.veteran_arms", &"tech.castle_engineering", &"tech.imperial_guard",
	]:
		assert_eq(world.can_research(PLAYER, locked_id), {"ok": false, "reason": &"age_locked"}, String(locked_id))
	assert_eq(world.get_technology_definition(&"tech.agriculture").display_name, "Agriculture")
	assert_eq(world.get_technology_definition(&"tech.missing"), null)
	# Building the Resource Camp unlocks Agriculture as the only available research.
	_top_up(world, PLAYER)
	_ensure_building(world, PLAYER, &"building.resource_camp")
	assert_eq(world.get_available_research_ids(PLAYER), [&"tech.agriculture"] as Array[StringName])
	assert_eq(world.can_research(PLAYER, &"tech.agriculture"), {"ok": true, "reason": &"ok"})


func test_research_rejection_matrix_spends_nothing_and_emits_feedback() -> void:
	var world: SkirmishWorld = await _create_world()
	var started: Array = []
	var completed: Array = []
	var feedbacks: Array = []
	world.research_started.connect(func(player_id: int, tech_id: StringName) -> void:
		started.append([player_id, tech_id]))
	world.research_completed.connect(func(player_id: int, tech_id: StringName) -> void:
		completed.append([player_id, tech_id]))
	var other_feedbacks: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		if player_id == PLAYER:
			feedbacks.append([message, is_error])
		else:
			other_feedbacks.append([player_id, message, is_error]))
	for invalid_id: int in [0, 3, -1, 99]:
		var before_invalid: Dictionary = world.get_player_resources(PLAYER)
		assert_eq(world.can_research(invalid_id, &"tech.agriculture"), {"ok": false, "reason": &"not_owner"})
		assert_eq(world.request_research(invalid_id, &"tech.agriculture"), {"ok": false, "reason": &"not_owner"})
		assert_eq(world.get_player_resources(PLAYER), before_invalid)
		assert_eq(other_feedbacks[other_feedbacks.size() - 1], [invalid_id, "Only a match player can research.", true])
	var initial: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.can_research(PLAYER, &"tech.nope"), {"ok": false, "reason": &"unknown_tech"})
	assert_eq(world.request_research(PLAYER, &"tech.nope"), {"ok": false, "reason": &"unknown_tech"})
	assert_eq(world.get_player_resources(PLAYER), initial)
	assert_eq(feedbacks[feedbacks.size() - 1], ["Unknown technology.", true])
	# Age lock is checked before prerequisites/buildings/costs.
	assert_eq(world.can_research(PLAYER, &"tech.toolmaking"), {"ok": false, "reason": &"age_locked"})
	assert_eq(world.request_research(PLAYER, &"tech.toolmaking"), {"ok": false, "reason": &"age_locked"})
	assert_eq(world.get_player_resources(PLAYER), initial)
	assert_eq(feedbacks[feedbacks.size() - 1], ["Requires Feudal Age.", true])
	# Missing required Barracks for Bronze Weapons.
	assert_eq(world.can_research(PLAYER, &"tech.bronze_weapons"), {"ok": false, "reason": &"missing_building"})
	assert_eq(world.request_research(PLAYER, &"tech.bronze_weapons"), {"ok": false, "reason": &"missing_building"})
	assert_eq(world.get_player_resources(PLAYER), initial)
	assert_eq(feedbacks[feedbacks.size() - 1], ["Required building is missing.", true])
	# Agriculture is hosted by the Resource Camp; build it before cost checks.
	_top_up(world, PLAYER)
	_ensure_building(world, PLAYER, &"building.resource_camp")
	# Agriculture costs exactly 20 wood + 50 food; time 16s.
	for resources: Array in [[19, 0, 0, 50], [20, 0, 0, 49], [500, 500, 500, 0]]:
		_set_resources(world, PLAYER, resources[0], resources[1], resources[2], resources[3])
		var before_cost: Dictionary = world.get_player_resources(PLAYER)
		assert_eq(world.can_research(PLAYER, &"tech.agriculture"), {"ok": false, "reason": &"not_enough_resources"})
		assert_eq(world.request_research(PLAYER, &"tech.agriculture"), {"ok": false, "reason": &"not_enough_resources"})
		assert_eq(world.get_player_resources(PLAYER), before_cost)
		assert_eq(feedbacks[feedbacks.size() - 1], ["Not enough resources to research.", true])
	assert_true(started.is_empty() and completed.is_empty())
	assert_eq(world.get_active_research(PLAYER), &"")
	_set_resources(world, PLAYER, 20, 0, 0, 50)
	feedbacks.clear()
	assert_eq(world.can_research(PLAYER, &"tech.agriculture"), {"ok": true, "reason": &"ok"})
	assert_eq(world.request_research(PLAYER, &"tech.agriculture"), {"ok": true, "reason": &"ok"})
	assert_eq(world.get_player_resources(PLAYER), {"wood": 0, "stone": 0, "gold": 0, "food": 0})
	assert_eq(world.get_active_research(PLAYER), &"tech.agriculture")
	assert_eq(started, [[PLAYER, &"tech.agriculture"]] as Array)
	assert_eq(feedbacks[feedbacks.size() - 1], ["Researching Agriculture.", false])
	assert_almost_eq(world.get_research_progress(PLAYER), 0.0)
	assert_almost_eq(world.get_research_remaining(PLAYER), 16.0)
	world.advance(15.9)
	assert_almost_eq(world.get_research_progress(PLAYER), 15.9 / 16.0, 0.001)
	assert_almost_eq(world.get_research_remaining(PLAYER), 0.1, 0.001)
	assert_true(world.get_researched_technologies(PLAYER).is_empty())
	assert_true(completed.is_empty())
	# Starting any research while one is active rejects without spending.
	_set_resources(world, PLAYER, 500, 500, 500, 500)
	var before_progress: Dictionary = world.get_player_resources(PLAYER)
	for other_tech: StringName in [&"tech.husbandry", &"tech.agriculture"]:
		assert_eq(world.can_research(PLAYER, other_tech), {"ok": false, "reason": &"research_in_progress"})
		assert_eq(world.request_research(PLAYER, other_tech), {"ok": false, "reason": &"research_in_progress"})
		assert_eq(world.get_player_resources(PLAYER), before_progress)
		assert_eq(feedbacks[feedbacks.size() - 1], ["Another research is already in progress.", true])
	world.advance(0.1)
	assert_eq(world.get_researched_technologies(PLAYER), [&"tech.agriculture"] as Array[StringName])
	assert_eq(world.get_active_research(PLAYER), &"")
	assert_almost_eq(world.get_research_progress(PLAYER), 0.0)
	assert_almost_eq(world.get_research_remaining(PLAYER), 0.0)
	assert_eq(completed, [[PLAYER, &"tech.agriculture"]] as Array)
	assert_eq(feedbacks[feedbacks.size() - 1], ["Agriculture research complete.", false])
	assert_eq(world.get_available_research_ids(PLAYER), [] as Array[StringName])
	# Already researched rejects without spending.
	var before_already: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.can_research(PLAYER, &"tech.agriculture"), {"ok": false, "reason": &"already_researched"})
	assert_eq(world.request_research(PLAYER, &"tech.agriculture"), {"ok": false, "reason": &"already_researched"})
	assert_eq(world.get_player_resources(PLAYER), before_already)
	assert_eq(feedbacks[feedbacks.size() - 1], ["That technology is already researched.", true])
	# Feudal unlocks tier-2 techs; missing prerequisite is reported per tech.
	_advance_age_public(world, PLAYER, 2)
	assert_eq(world.get_current_age(PLAYER), &"age.feudal")
	_top_up(world, PLAYER)
	_ensure_building(world, PLAYER, &"building.resource_camp")
	_ensure_building(world, PLAYER, &"building.blacksmith")
	_set_resources(world, PLAYER, 500, 500, 500, 500)
	var before_prereq: Dictionary = world.get_player_resources(PLAYER)
	feedbacks.clear()
	assert_eq(world.can_research(PLAYER, &"tech.iron_weapons"), {"ok": false, "reason": &"missing_prerequisite"})
	assert_eq(world.request_research(PLAYER, &"tech.iron_weapons"), {"ok": false, "reason": &"missing_prerequisite"})
	assert_eq(world.get_player_resources(PLAYER), before_prereq)
	assert_eq(feedbacks[feedbacks.size() - 1], ["Prerequisites are not met.", true])
	# Toolmaking now has Agriculture + Resource Camp -> researchable.
	assert_eq(world.can_research(PLAYER, &"tech.toolmaking"), {"ok": true, "reason": &"ok"})
	# Match over: valid player id first, then match_over before other checks.
	var enemy_camp: BuildingEntity = _town_center(world, ENEMY)
	enemy_camp.get_state().apply_damage(enemy_camp.get_max_health())
	assert_true(world.is_match_over())
	feedbacks.clear()
	assert_eq(world.can_research(PLAYER, &"tech.toolmaking"), {"ok": false, "reason": &"match_over"})
	assert_eq(world.request_research(PLAYER, &"tech.toolmaking"), {"ok": false, "reason": &"match_over"})
	assert_eq(world.get_player_resources(PLAYER), before_prereq)
	assert_eq(feedbacks[feedbacks.size() - 1], ["The match is over.", true])
	assert_eq(world.can_research(99, &"tech.toolmaking"), {"ok": false, "reason": &"not_owner"})
	assert_eq(started.size(), 1)
	assert_eq(completed.size(), 1)


func test_agriculture_and_toolmaking_gather_and_build_stack() -> void:
	var world: SkirmishWorld = await _create_world()
	_ensure_building(world, PLAYER, &"building.resource_camp")
	var enemy_worker: SkirmishUnitEntity = _workers(world, ENEMY)[0]
	assert_almost_eq(enemy_worker.get_effective_gather_rate(&"wood"), 0.8)
	_advance_age_public(world, PLAYER, 2)
	assert_eq(world.get_current_age(PLAYER), &"age.feudal")
	var workers: Array[SkirmishUnitEntity] = _workers(world, PLAYER)
	assert_eq(workers.size(), 2)
	var generic: SkirmishUnitEntity = workers[0]
	var farmer: SkirmishUnitEntity = workers[1]
	# Feudal age perk: gather x1.05 (build speed unchanged).
	assert_almost_eq(generic.get_effective_gather_rate(&"wood"), 0.8 * 1.05, 0.0001)
	assert_almost_eq(generic.get_effective_gather_rate(&"stone"), 0.8 * 1.05, 0.0001)
	assert_almost_eq(generic.get_effective_build_power(), 1.0, 0.0001)
	assert_eq(world.request_specialize_worker(PLAYER, farmer.entity_id, &"worker.farmer"), {"ok": true, "reason": &"ok"})
	assert_almost_eq(farmer.get_effective_gather_rate(&"wood"), 0.8 * 1.05 * 1.6, 0.0001)
	assert_almost_eq(farmer.get_effective_gather_rate(&"gold"), 0.8 * 1.05 * 0.8, 0.0001, "Farmer off-role drawback -20%")
	assert_almost_eq(farmer.get_effective_build_power(), 0.75, 0.0001, "Farmer build drawback -25%")
	# Agriculture (50 wood, 20 gold, 12s): gather x1.15 for existing workers.
	_research_via_public(world, PLAYER, &"tech.agriculture")
	var after_agri: Dictionary = world.get_effects(PLAYER)
	assert_almost_eq(float(after_agri["gather_rate_multiplier"]), 1.15 * 1.05, 0.0001)
	assert_almost_eq(float(after_agri["build_speed_multiplier"]), 1.0, 0.0001)
	assert_almost_eq(generic.get_effective_gather_rate(&"wood"), 0.8 * 1.15 * 1.05, 0.0001)
	assert_almost_eq(farmer.get_effective_gather_rate(&"wood"), 0.8 * 1.15 * 1.05 * 1.6, 0.0001)
	# Toolmaking (70 wood, 30 gold, 16s, requires Agriculture): gather x1.10, build x1.20.
	_research_via_public(world, PLAYER, &"tech.toolmaking")
	var final_effects: Dictionary = world.get_effects(PLAYER)
	assert_almost_eq(float(final_effects["gather_rate_multiplier"]), 1.15 * 1.10 * 1.05, 0.0001)
	assert_almost_eq(float(final_effects["build_speed_multiplier"]), 1.2, 0.0001)
	assert_almost_eq(generic.get_effective_gather_rate(&"wood"), 0.8 * 1.15 * 1.10 * 1.05, 0.0001)
	assert_almost_eq(generic.get_effective_build_power(), 1.2, 0.0001)
	assert_almost_eq(farmer.get_effective_gather_rate(&"wood"), 0.8 * 1.15 * 1.10 * 1.05 * 1.6, 0.0001)
	assert_almost_eq(farmer.get_effective_build_power(), 1.2 * 0.75, 0.0001, "Farmer build drawback stacks with tech")
	# Builder specialization: gather x0.7 (off-role drawback), build x1.8 (stacks multiplicatively).
	assert_eq(world.request_specialize_worker(PLAYER, generic.entity_id, &"worker.builder"), {"ok": true, "reason": &"ok"})
	assert_almost_eq(generic.get_effective_gather_rate(&"wood"), 0.8 * 1.15 * 1.10 * 1.05 * 0.7, 0.0001)
	assert_almost_eq(generic.get_effective_build_power(), 1.0 * 1.2 * 1.8, 0.0001)
	# Newly spawned workers receive the combined technology multipliers.
	var trained: Array[SkirmishUnitEntity] = []
	world.unit_trained.connect(func(unit: SkirmishUnitEntity) -> void:
		if unit.owner_player_id == PLAYER:
			trained.append(unit))
	_top_up(world, PLAYER)
	var camp: BuildingEntity = _town_center(world, PLAYER)
	assert_eq(world.request_train(PLAYER, camp.entity_id, &"unit.worker"), {"ok": true, "reason": &"ok"})
	_simulate(world, 8.2)
	assert_eq(trained.size(), 1)
	assert_true(trained[0].is_worker())
	assert_almost_eq(trained[0].get_effective_gather_rate(&"wood"), 0.8 * 1.15 * 1.10 * 1.05, 0.0001)
	assert_almost_eq(trained[0].get_effective_build_power(), 1.2, 0.0001)
	# Other player's economy is untouched.
	assert_almost_eq(enemy_worker.get_effective_gather_rate(&"wood"), 0.8)
	assert_almost_eq(world.get_effects(ENEMY)["gather_rate_multiplier"], 1.0)
	assert_almost_eq(world.get_effects(ENEMY)["build_speed_multiplier"], 1.0)


func _trained_events(world: SkirmishWorld, player_id: int) -> Array[SkirmishUnitEntity]:
	var trained: Array[SkirmishUnitEntity] = []
	world.unit_trained.connect(func(unit: SkirmishUnitEntity) -> void:
		if unit.owner_player_id == player_id:
			trained.append(unit))
	return trained


func test_bronze_and_iron_weapons_refresh_spawn_and_affect_combat() -> void:
	var world: SkirmishWorld = await _create_world()
	_advance_age_public(world, PLAYER, 2)
	_top_up(world, PLAYER)
	_ensure_building(world, PLAYER, &"building.barracks")
	_ensure_building(world, PLAYER, &"building.blacksmith")
	var militia: SkirmishUnitEntity = _floor_units(world, PLAYER)[0]
	var worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	var enemy_militia: SkirmishUnitEntity = _floor_units(world, ENEMY)[0]
	var barracks: BuildingEntity = _first_building(world, PLAYER, &"building.barracks")
	# Swordsman requires the Veteran Barracks (Tier II, Feudal-unlocked).
	_upgrade_building_to_tier(world, PLAYER, barracks, 2)
	assert_almost_eq(militia.get_attack_damage(), 11.0)
	assert_almost_eq(worker.get_attack_damage(), 4.0)
	assert_almost_eq(enemy_militia.get_attack_damage(), 11.0)
	# Train a baseline Swordsman before any melee technologies.
	var trained: Array[SkirmishUnitEntity] = _trained_events(world, PLAYER)
	_top_up(world, PLAYER)
	assert_eq(world.request_train(PLAYER, barracks.entity_id, &"unit.swordsman"), {"ok": true, "reason": &"ok"})
	_simulate(world, world.get_unit_definition(&"unit.swordsman").train_time_seconds + 0.2)
	assert_eq(trained.size(), 1)
	var swordsman: SkirmishUnitEntity = trained[0]
	assert_eq(swordsman.definition.unit_id, &"unit.swordsman")
	assert_almost_eq(swordsman.get_attack_damage(), 15.0)
	assert_almost_eq(swordsman.get_max_health(), 110.0)
	# Bronze Weapons: melee x1.2 (worker, ranged and enemy untouched).
	_research_via_public(world, PLAYER, &"tech.bronze_weapons")
	assert_almost_eq(float(world.get_effects(PLAYER)["melee_damage_multiplier"]), 1.2, 0.0001)
	assert_almost_eq(militia.get_attack_damage(), 11.0 * 1.2, 0.001)
	assert_almost_eq(swordsman.get_attack_damage(), 15.0 * 1.2, 0.001)
	assert_almost_eq(worker.get_attack_damage(), 4.0)
	assert_almost_eq(militia.get_max_health(), 60.0)
	assert_almost_eq(swordsman.get_max_health(), 110.0)
	assert_almost_eq(enemy_militia.get_attack_damage(), 11.0)
	# Iron Weapons: melee x1.25 on top (total x1.5); damage does not heal.
	world.get_unit_by_id(militia.entity_id).get_state().apply_damage(20.0)
	assert_almost_eq(militia.get_health(), 40.0)
	_research_via_public(world, PLAYER, &"tech.iron_weapons")
	assert_almost_eq(float(world.get_effects(PLAYER)["melee_damage_multiplier"]), 1.2 * 1.25, 0.0001)
	assert_almost_eq(militia.get_attack_damage(), 11.0 * 1.5, 0.001)
	assert_almost_eq(swordsman.get_attack_damage(), 15.0 * 1.5, 0.001)
	assert_almost_eq(worker.get_attack_damage(), 4.0)
	assert_almost_eq(militia.get_health(), 40.0, 0.0001, "health is not healed by melee research")
	assert_almost_eq(militia.get_max_health(), 60.0)
	assert_almost_eq(enemy_militia.get_attack_damage(), 11.0)
	assert_almost_eq(float(world.get_effects(ENEMY)["melee_damage_multiplier"]), 1.0)
	# Newly spawned Swordsmen use the resolved damage immediately.
	trained.clear()
	_top_up(world, PLAYER)
	assert_eq(world.request_train(PLAYER, barracks.entity_id, &"unit.swordsman"), {"ok": true, "reason": &"ok"})
	_simulate(world, world.get_unit_definition(&"unit.swordsman").train_time_seconds + 0.2)
	assert_eq(trained.size(), 1)
	assert_almost_eq(trained[0].get_attack_damage(), 15.0 * 1.5, 0.001)
	assert_almost_eq(trained[0].get_max_health(), 110.0)
	assert_almost_eq(trained[0].get_health(), 110.0)
	# Combat uses the resolved melee damage: 60 - 16.5 = 43.5 after one hit.
	militia.global_position = Vector3(0.0, 0.0, 8.0)
	enemy_militia.global_position = Vector3(0.0, 0.0, 11.5)
	assert_true(world.request_attack(PLAYER, _ids([militia.entity_id]), enemy_militia.entity_id))
	world.advance(0.5)
	assert_almost_eq(enemy_militia.get_health(), 60.0 - 16.5, 0.01, "iron militia lands a 16.5 damage hit")


func test_fletching_and_bodkin_arrow_extend_damage_and_range() -> void:
	var world: SkirmishWorld = await _create_world()
	_advance_age_public(world, PLAYER, 2)
	_top_up(world, PLAYER)
	_ensure_building(world, PLAYER, &"building.archery_range")
	_ensure_building(world, PLAYER, &"building.blacksmith")
	var archery_range: BuildingEntity = _first_building(world, PLAYER, &"building.archery_range")
	var militia: SkirmishUnitEntity = _floor_units(world, PLAYER)[0]
	var enemy_militia: SkirmishUnitEntity = _floor_units(world, ENEMY)[0]
	var trained: Array[SkirmishUnitEntity] = _trained_events(world, PLAYER)
	_top_up(world, PLAYER)
	assert_eq(world.request_train(PLAYER, archery_range.entity_id, &"unit.archer"), {"ok": true, "reason": &"ok"})
	_simulate(world, world.get_unit_definition(&"unit.archer").train_time_seconds + 0.2)
	assert_eq(trained.size(), 1)
	var archer: SkirmishUnitEntity = trained[0]
	assert_eq(archer.definition.unit_id, &"unit.archer")
	assert_almost_eq(archer.get_attack_damage(), 10.0)
	assert_almost_eq(archer.get_attack_range(), 7.0)
	# Fletching (30 gold, 55 food, 18s): ranged damage x1.2 only.
	_research_via_public(world, PLAYER, &"tech.fletching")
	assert_almost_eq(float(world.get_effects(PLAYER)["ranged_damage_multiplier"]), 1.2, 0.0001)
	assert_almost_eq(float(world.get_effects(PLAYER)["ranged_range_bonus"]), 0.0, 0.0001)
	assert_almost_eq(archer.get_attack_damage(), 12.0, 0.001)
	assert_almost_eq(archer.get_attack_range(), 7.0)
	assert_almost_eq(militia.get_attack_damage(), 11.0)
	assert_almost_eq(militia.get_attack_range(), 1.6)
	# Without range bonus an 8m target is out of reach (base 7.0 + 0.35 radius).
	archer.global_position = Vector3(0.0, 0.0, 8.0)
	enemy_militia.global_position = Vector3(8.0, 0.0, 8.0)
	assert_true(world.request_attack(PLAYER, _ids([archer.entity_id]), enemy_militia.entity_id))
	world.advance(0.05)
	assert_almost_eq(enemy_militia.get_health(), 60.0, 0.01, "8m target unreachable at 7.0 range")
	assert_true(enemy_militia.is_alive())
	assert_true(world.request_stop(PLAYER, _ids([archer.entity_id])))
	# Bodkin Arrow (45 gold, 90 food, 22s; needs Fletching + Archery Range):
	# ranged damage x1.15 (total x1.38) and range +1.5 (7.0 -> 8.5).
	archer.global_position = Vector3(0.0, 0.0, 8.0)
	enemy_militia.global_position = Vector3(8.0, 0.0, 8.0)
	_research_via_public(world, PLAYER, &"tech.bodkin_arrow")
	assert_almost_eq(float(world.get_effects(PLAYER)["ranged_damage_multiplier"]), 1.2 * 1.15, 0.0001)
	assert_almost_eq(float(world.get_effects(PLAYER)["ranged_range_bonus"]), 1.5, 0.0001)
	assert_almost_eq(archer.get_attack_damage(), 10.0 * 1.2 * 1.15, 0.001)
	assert_almost_eq(archer.get_attack_range(), 8.5, 0.001)
	assert_almost_eq(militia.get_attack_damage(), 11.0)
	assert_almost_eq(militia.get_attack_range(), 1.6)
	# Now the same 8m target is in range: immediate 13.8 base × 1.35 pierce
	# bonus vs light_infantry = 18.63 damage without moving.
	archer.global_position = Vector3(0.0, 0.0, 8.0)
	enemy_militia.global_position = Vector3(8.0, 0.0, 8.0)
	assert_almost_eq(enemy_militia.get_health(), 60.0)
	assert_true(world.request_attack(PLAYER, _ids([archer.entity_id]), enemy_militia.entity_id))
	world.advance(0.1)
	assert_almost_eq(enemy_militia.get_health(), 60.0 - 13.8 * 1.35, 0.01, "archer hits at 8m with 8.5 range")
	var planar: Vector2 = Vector2(archer.global_position.x, archer.global_position.z)
	assert_almost_eq(planar.distance_to(Vector2(0.0, 8.0)), 0.0, 0.05, "archer fires without closing in")
	# Newly spawned Archers use the resolved damage/range from birth.
	trained.clear()
	_top_up(world, PLAYER)
	assert_eq(world.request_train(PLAYER, archery_range.entity_id, &"unit.archer"), {"ok": true, "reason": &"ok"})
	_simulate(world, world.get_unit_definition(&"unit.archer").train_time_seconds + 0.2)
	assert_eq(trained.size(), 1)
	assert_almost_eq(trained[0].get_attack_damage(), 13.8, 0.001)
	assert_almost_eq(trained[0].get_attack_range(), 8.5, 0.001)
	# Enemy players do not inherit ranged bonuses.
	assert_almost_eq(float(world.get_effects(ENEMY)["ranged_damage_multiplier"]), 1.0)
	assert_almost_eq(float(world.get_effects(ENEMY)["ranged_range_bonus"]), 0.0)


func test_scale_armor_preserves_health_ratio_and_boosts_new_spawns() -> void:
	var world: SkirmishWorld = await _create_world()
	_advance_age_public(world, PLAYER, 2)
	_top_up(world, PLAYER)
	_ensure_building(world, PLAYER, &"building.barracks")
	_ensure_building(world, PLAYER, &"building.blacksmith")
	_research_via_public(world, PLAYER, &"tech.bronze_weapons")
	var militia: SkirmishUnitEntity = _floor_units(world, PLAYER)[0]
	var worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var enemy_camp: BuildingEntity = _town_center(world, ENEMY)
	var enemy_militia: SkirmishUnitEntity = _floor_units(world, ENEMY)[0]
	assert_almost_eq(militia.get_max_health(), 60.0)
	assert_almost_eq(worker.get_max_health(), 45.0)
	assert_almost_eq(camp.get_max_health(), 1500.0)
	militia.get_state().apply_damage(30.0)
	worker.get_state().apply_damage(40.0)
	camp.get_state().apply_damage(camp.get_max_health() * 0.5)
	var unit_count_before: int = world.get_units(PLAYER).size()
	var building_count_before: int = world.get_buildings(PLAYER).size()
	# Scale Armor (60 food, 20s; needs Bronze + Blacksmith).
	_research_via_public(world, PLAYER, &"tech.scale_armor")
	assert_almost_eq(float(world.get_effects(PLAYER)["unit_health_multiplier"]), 1.2, 0.0001)
	assert_almost_eq(float(world.get_effects(PLAYER)["building_health_multiplier"]), 1.0, 0.0001)
	# Existing units scale max health and preserve current health ratio.
	assert_almost_eq(militia.get_max_health(), 72.0, 0.001)
	assert_almost_eq(militia.get_health(), 36.0, 0.001, "damaged militia keeps 50% health")
	assert_true(militia.is_alive())
	assert_almost_eq(worker.get_max_health(), 54.0, 0.001)
	assert_almost_eq(worker.get_health(), 6.0, 0.001, "damaged worker keeps 1/9 health")
	assert_true(worker.is_alive())
	assert_eq(world.get_units(PLAYER).size(), unit_count_before, "no unit dies or revives on refresh")
	# Buildings are unaffected by unit health research.
	assert_almost_eq(camp.get_max_health(), 1500.0)
	assert_almost_eq(camp.get_health(), 750.0)
	assert_almost_eq(enemy_camp.get_max_health(), 1500.0)
	assert_almost_eq(enemy_militia.get_max_health(), 60.0)
	assert_eq(world.get_buildings(PLAYER).size(), building_count_before)
	# Newly spawned workers start at the resolved full health.
	var trained: Array[SkirmishUnitEntity] = _trained_events(world, PLAYER)
	_top_up(world, PLAYER)
	assert_eq(world.request_train(PLAYER, camp.entity_id, &"unit.worker"), {"ok": true, "reason": &"ok"})
	_simulate(world, world.get_unit_definition(&"unit.worker").train_time_seconds + 0.2)
	assert_eq(trained.size(), 1)
	assert_almost_eq(trained[0].get_max_health(), 54.0, 0.001)
	assert_almost_eq(trained[0].get_health(), 54.0, 0.001)


func test_husbandry_boosts_move_speed_existing_new_and_actual_movement() -> void:
	var world: SkirmishWorld = await _create_world()
	_top_up(world, PLAYER)
	_ensure_building(world, PLAYER, &"building.stable")
	var worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	var militia: SkirmishUnitEntity = _floor_units(world, PLAYER)[0]
	var enemy_worker: SkirmishUnitEntity = _workers(world, ENEMY)[0]
	assert_almost_eq(worker.get_move_speed(), 4.6)
	assert_almost_eq(militia.get_move_speed(), 4.8)
	# Husbandry (60 food, 18s; needs Stable): move speed x1.1.
	_research_via_public(world, PLAYER, &"tech.husbandry")
	assert_almost_eq(float(world.get_effects(PLAYER)["move_speed_multiplier"]), 1.1, 0.0001)
	assert_almost_eq(worker.get_move_speed(), 4.6 * 1.1, 0.001)
	assert_almost_eq(militia.get_move_speed(), 4.8 * 1.1, 0.001)
	assert_almost_eq(enemy_worker.get_move_speed(), 4.6)
	assert_almost_eq(float(world.get_effects(ENEMY)["move_speed_multiplier"]), 1.0)
	# Newly spawned units inherit the boost.
	var trained: Array[SkirmishUnitEntity] = _trained_events(world, PLAYER)
	_top_up(world, PLAYER)
	var camp: BuildingEntity = _town_center(world, PLAYER)
	assert_eq(world.request_train(PLAYER, camp.entity_id, &"unit.worker"), {"ok": true, "reason": &"ok"})
	_simulate(world, world.get_unit_definition(&"unit.worker").train_time_seconds + 0.2)
	assert_eq(trained.size(), 1)
	assert_almost_eq(trained[0].get_move_speed(), 4.6 * 1.1, 0.001)
	# Actual move over 1.0s covers speed * time (~5.06m).
	var mover: SkirmishUnitEntity = trained[0]
	mover.global_position = Vector3(0.0, 0.0, 0.0)
	assert_true(world.request_move(PLAYER, _ids([mover.entity_id]), Vector3(0.0, 0.0, 10.0)))
	world.advance(1.0)
	var moved: float = Vector2(mover.global_position.x, mover.global_position.z).length()
	assert_almost_eq(moved, 4.6 * 1.1, 0.2, "husbandry worker moves ~5.06m in 1s")


func test_masonry_building_health_ratio_tower_damage_and_no_kill_on_refresh() -> void:
	var world: SkirmishWorld = await _create_world()
	_top_up(world, PLAYER)
	_ensure_building(world, PLAYER, &"building.resource_camp")
	var camp: BuildingEntity = _town_center(world, PLAYER)
	_ensure_building(world, PLAYER, &"building.watchtower")
	_ensure_building(world, PLAYER, &"building.barracks")
	_ensure_building(world, PLAYER, &"building.workshop")
	var watchtower: BuildingEntity = _first_building(world, PLAYER, &"building.watchtower")
	var barracks: BuildingEntity = _first_building(world, PLAYER, &"building.barracks")
	var enemy_camp: BuildingEntity = _town_center(world, ENEMY)
	var enemy_militia: SkirmishUnitEntity = _floor_units(world, ENEMY)[0]
	# Derive base values from current definitions and the active nation
	# building-health modifier instead of pinning old balance numbers.
	var camp_def: BuildingDefinition = world.get_building_definition(&"building.town_center")
	var watchtower_def: BuildingDefinition = world.get_building_definition(&"building.watchtower")
	var barracks_def: BuildingDefinition = world.get_building_definition(&"building.barracks")
	var blacksmith_def: BuildingDefinition = world.get_building_definition(&"building.blacksmith")
	var player_hp_mult: float = world.get_nation_building_hp_multiplier(PLAYER)
	var enemy_hp_mult: float = world.get_nation_building_hp_multiplier(ENEMY)
	var camp_base_hp: float = camp_def.max_health * player_hp_mult
	var watchtower_base_hp: float = watchtower_def.max_health * player_hp_mult
	var barracks_base_hp: float = barracks_def.max_health * player_hp_mult
	var enemy_camp_base_hp: float = camp_def.max_health * enemy_hp_mult
	assert_not_null(camp_def)
	assert_not_null(watchtower_def)
	assert_not_null(barracks_def)
	assert_not_null(blacksmith_def)
	if camp_def == null or watchtower_def == null or barracks_def == null or blacksmith_def == null:
		return
	assert_almost_eq(camp.get_max_health(), camp_base_hp, 0.001)
	assert_almost_eq(watchtower.get_max_health(), watchtower_base_hp, 0.001)
	assert_almost_eq(watchtower.get_attack_damage(), watchtower_def.attack_damage, 0.001)
	assert_almost_eq(barracks.get_max_health(), barracks_base_hp, 0.001)
	camp.get_state().apply_damage(camp.get_max_health() * 0.5)
	watchtower.get_state().apply_damage(watchtower.get_max_health() * 0.75)
	barracks.get_state().apply_damage(barracks.get_health() - 0.1)
	assert_true(barracks.is_alive())
	var building_count_before: int = world.get_buildings(PLAYER).size()
	# Masonry: building health x1.25, tower damage x1.15.
	_research_via_public(world, PLAYER, &"tech.masonry")
	var masonry_health_mult: float = 1.25
	var masonry_tower_mult: float = 1.15
	assert_almost_eq(float(world.get_effects(PLAYER)["building_health_multiplier"]), masonry_health_mult, 0.0001)
	assert_almost_eq(float(world.get_effects(PLAYER)["tower_damage_multiplier"]), masonry_tower_mult, 0.0001)
	assert_almost_eq(camp.get_max_health(), camp_base_hp * masonry_health_mult, 0.001)
	assert_almost_eq(camp.get_health(), camp_base_hp * masonry_health_mult * 0.5, 0.001, "town center keeps 50% health")
	assert_almost_eq(watchtower.get_max_health(), watchtower_base_hp * masonry_health_mult, 0.001)
	assert_almost_eq(watchtower.get_health(), watchtower_base_hp * masonry_health_mult * 0.25, 0.001, "watchtower keeps 25% health")
	assert_almost_eq(watchtower.get_attack_damage(), watchtower_def.attack_damage * masonry_tower_mult, 0.001)
	assert_almost_eq(barracks.get_max_health(), barracks_base_hp * masonry_health_mult, 0.001)
	assert_almost_eq(barracks.get_health(), 1.0, 0.001, "nearly dead building clamps to 1 HP, never dies")
	assert_true(barracks.is_alive())
	assert_eq(world.get_buildings(PLAYER).size(), building_count_before, "refresh never removes buildings")
	assert_almost_eq(enemy_camp.get_max_health(), enemy_camp_base_hp, 0.001)
	assert_almost_eq(float(world.get_effects(ENEMY)["building_health_multiplier"]), 1.0)
	# Newly constructed buildings start at full resolved health.
	_top_up(world, PLAYER)
	var blacksmith: BuildingEntity = _complete_building(world, PLAYER, &"building.blacksmith", camp.global_position)
	assert_not_null(blacksmith)
	var expected_blacksmith_hp: float = blacksmith_def.max_health * player_hp_mult * masonry_health_mult
	assert_almost_eq(blacksmith.get_max_health(), expected_blacksmith_hp, 0.001)
	assert_almost_eq(blacksmith.get_health(), expected_blacksmith_hp, 0.001)
	# Watchtower auto-attack applies the tech-adjusted damage. Place the target
	# inside watchtower range but clear of every other armed building (the Town
	# Center now also fires at units inside its own attack_range).
	var target_spot := Vector3(INF, 0.0, INF)
	var away_from_camp: Vector3 = watchtower.global_position - camp.global_position
	away_from_camp.y = 0.0
	if away_from_camp.length() < 0.01:
		away_from_camp = Vector3.RIGHT
	var base_angle: float = atan2(away_from_camp.z, away_from_camp.x)
	var tower_range: float = watchtower_def.attack_range - 0.5
	for step: int in range(24):
		var angle: float = base_angle + TAU * float(step) / 24.0
		var candidate: Vector3 = watchtower.global_position + Vector3(cos(angle), 0.0, sin(angle)) * tower_range
		var safe: bool = true
		for other: BuildingEntity in world.get_buildings(PLAYER):
			if other == watchtower or other.definition == null or other.definition.attack_damage <= 0.0:
				continue
			var other_range: float = other.definition.attack_range + 0.2
			if Vector2(candidate.x - other.global_position.x, candidate.z - other.global_position.z).length() <= other_range:
				safe = false
				break
		if safe:
			target_spot = candidate
			break
	assert_true(is_finite(target_spot.x), "found a target spot inside watchtower range only")
	if not is_finite(target_spot.x):
		return
	var militia_max_hp: float = enemy_militia.get_max_health()
	var expected_tower_damage: float = watchtower_def.attack_damage * masonry_tower_mult
	enemy_militia.global_position = target_spot
	world.advance(0.1)
	assert_almost_eq(
		enemy_militia.get_health(), militia_max_hp - expected_tower_damage, 0.01,
		"masonry watchtower fires its resolved %.1f damage without Town Center fire" % expected_tower_damage
	)


func test_conscription_training_and_drill_durations_keep_existing_queue_times() -> void:
	var world: SkirmishWorld = await _create_world()
	_advance_age_public(world, PLAYER, 2)
	_top_up(world, PLAYER)
	_ensure_building(world, PLAYER, &"building.barracks")
	_ensure_building(world, PLAYER, &"building.blacksmith")
	var base_barracks: BuildingEntity = _first_building(world, PLAYER, &"building.barracks")
	# Conscription requires a completed base Barracks; keep base_barracks for the
	# tech host and train/drill Swordsmen from a second Veteran Barracks (Tier II).
	var veteran_barracks: BuildingEntity = _complete_building(world, PLAYER, &"building.barracks", _town_center(world, PLAYER).global_position)
	assert_not_null(veteran_barracks, "second barracks for Veteran tier")
	if veteran_barracks == null:
		return
	_upgrade_building_to_tier(world, PLAYER, veteran_barracks, 2)
	var barracks: BuildingEntity = veteran_barracks
	assert_not_null(base_barracks, "base barracks stays for Conscription host")
	var trained: Array[SkirmishUnitEntity] = _trained_events(world, PLAYER)
	var sword_train: float = world.get_unit_definition(&"unit.swordsman").train_time_seconds
	var worker_train: float = world.get_unit_definition(&"unit.worker").train_time_seconds
	assert_almost_eq(world.get_drill_time(&"unit.swordsman"), sword_train * 0.7)
	assert_almost_eq(world.get_drill_time(&"unit.worker"), worker_train * 0.7)
	assert_almost_eq(world.get_drill_time_for_player(PLAYER, &"unit.swordsman"), sword_train * 0.7)
	_research_via_public(world, PLAYER, &"tech.bronze_weapons")
	# Start Conscription manually and queue a Swordsman just before it finishes.
	var definition: TechnologyDefinition = world.get_technology_definition(&"tech.conscription")
	assert_eq(definition.research_time_seconds, 24.0)
	_top_up(world, PLAYER)
	assert_eq(world.request_research(PLAYER, &"tech.conscription"), {"ok": true, "reason": &"ok"})
	world.advance(23.9)
	assert_eq(world.get_active_research(PLAYER), &"tech.conscription")
	_top_up(world, PLAYER)
	assert_eq(world.request_train(PLAYER, barracks.entity_id, &"unit.swordsman"), {"ok": true, "reason": &"ok"})
	world.advance(0.2)
	assert_true(world.get_researched_technologies(PLAYER).has(&"tech.conscription"))
	assert_almost_eq(float(world.get_effects(PLAYER)["train_time_multiplier"]), 0.8, 0.0001)
	# Existing queue entry keeps its original 13s duration (not shortened to 10.4s).
	world.advance(sword_train - 0.4)
	assert_true(trained.is_empty(), "pre-conscription Swordsman still training at 12.9s")
	world.advance(0.2)
	assert_eq(trained.size(), 1)
	assert_eq(trained[0].definition.unit_id, &"unit.swordsman")
	# New queue entries use 13 * 0.8 = 10.4s.
	_top_up(world, PLAYER)
	assert_eq(world.request_train(PLAYER, barracks.entity_id, &"unit.swordsman"), {"ok": true, "reason": &"ok"})
	world.advance(sword_train * 0.8 - 0.3)
	assert_eq(trained.size(), 1, "post-conscription Swordsman still training at 10.1s")
	world.advance(0.4)
	assert_eq(trained.size(), 2)
	# Drill base time getter is unchanged; player drill time applies x0.8.
	assert_almost_eq(world.get_drill_time(&"unit.swordsman"), sword_train * 0.7)
	assert_almost_eq(world.get_drill_time(&"unit.worker"), worker_train * 0.7)
	assert_almost_eq(world.get_drill_time_for_player(PLAYER, &"unit.swordsman"), sword_train * 0.7 * 0.8, 0.001)
	assert_almost_eq(world.get_drill_time_for_player(PLAYER, &"unit.worker"), worker_train * 0.7 * 0.8, 0.001)
	var drill_worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	_top_up(world, PLAYER)
	assert_eq(world.can_drill_worker(PLAYER, drill_worker.entity_id, barracks.entity_id, &"unit.swordsman"), {"ok": true, "reason": &"ok"})
	assert_eq(world.request_drill_worker(PLAYER, drill_worker.entity_id, barracks.entity_id, &"unit.swordsman"), {"ok": true, "reason": &"ok"})
	assert_eq(world.get_production_queue_entries(barracks.entity_id).back(), {"unit_id": &"unit.swordsman", "is_drill": true})
	var drill_time: float = sword_train * 0.7 * 0.8
	world.advance(drill_time - 0.2)
	assert_eq(trained.size(), 2, "drill still running just before its shortened duration")
	world.advance(0.3)
	assert_eq(trained.size(), 3)
	assert_eq(trained[2].definition.unit_id, &"unit.swordsman")
	assert_true(world.get_unit_by_id(drill_worker.entity_id) == null, "drilled worker is consumed")


func _research_castle_tech_set(world: SkirmishWorld) -> void:
	for tech_id: StringName in [
		&"tech.bronze_weapons", &"tech.iron_weapons", &"tech.veteran_arms",
		&"tech.fletching", &"tech.bodkin_arrow", &"tech.volley_tactics",
		&"tech.masonry", &"tech.castle_engineering", &"tech.conscription",
	]:
		_research_via_public(world, PLAYER, tech_id)


func test_castle_technologies_stack_with_age_perks_and_refresh() -> void:
	var world: SkirmishWorld = await _create_world()
	_advance_age_public(world, PLAYER, 3)
	assert_eq(world.get_current_age(PLAYER), &"age.castle")
	_top_up(world, PLAYER)
	for building_id: StringName in [
		&"building.resource_camp", &"building.workshop", &"building.archery_range", &"building.watchtower",
	]:
		_ensure_building(world, PLAYER, building_id)
	var militia: SkirmishUnitEntity = _floor_units(world, PLAYER)[0]
	var worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var barracks: BuildingEntity = _first_building(world, PLAYER, &"building.barracks")
	var archery_range: BuildingEntity = _first_building(world, PLAYER, &"building.archery_range")
	var watchtower: BuildingEntity = _first_building(world, PLAYER, &"building.watchtower")
	var enemy_camp: BuildingEntity = _town_center(world, ENEMY)
	var enemy_militia: SkirmishUnitEntity = _floor_units(world, ENEMY)[0]
	# Castle age baseline before Castle technologies: unit/building HP x1.10.
	assert_almost_eq(militia.get_max_health(), 66.0)
	assert_almost_eq(camp.get_max_health(), 1500.0 * 1.10)
	assert_almost_eq(watchtower.get_max_health(), 420.0 * 1.10)
	militia.get_state().apply_damage(militia.get_max_health() * 0.5)
	camp.get_state().apply_damage(camp.get_max_health() * 0.5)
	watchtower.get_state().apply_damage(watchtower.get_max_health() * 0.5)
	# Imperial technologies are age-locked at Castle and spend nothing.
	_set_resources(world, PLAYER, 500, 500, 500, 500)
	var before_locked: Dictionary = world.get_player_resources(PLAYER)
	for locked_id: StringName in [&"tech.imperial_guard", &"tech.imperial_logistics"]:
		assert_eq(world.can_research(PLAYER, locked_id), {"ok": false, "reason": &"age_locked"})
		assert_eq(world.request_research(PLAYER, locked_id), {"ok": false, "reason": &"age_locked"})
		assert_eq(world.get_player_resources(PLAYER), before_locked)
	_research_castle_tech_set(world)
	var effects: Dictionary = world.get_effects(PLAYER)
	assert_almost_eq(float(effects["melee_damage_multiplier"]), 1.2 * 1.25 * 1.1, 0.0001)
	assert_almost_eq(float(effects["ranged_damage_multiplier"]), 1.2 * 1.15 * 1.2, 0.0001)
	assert_almost_eq(float(effects["ranged_range_bonus"]), 1.5 + 1.5, 0.0001)
	assert_almost_eq(float(effects["unit_health_multiplier"]), 1.15 * 1.10, 0.0001)
	assert_almost_eq(float(effects["building_health_multiplier"]), 1.25 * 1.15 * 1.10, 0.0001)
	assert_almost_eq(float(effects["tower_damage_multiplier"]), 1.15 * 1.25, 0.0001)
	assert_almost_eq(float(effects["train_time_multiplier"]), 0.8, 0.0001)
	assert_almost_eq(float(effects["gather_rate_multiplier"]), 1.05, 0.0001)
	assert_almost_eq(float(effects["build_speed_multiplier"]), 1.0, 0.0001)
	assert_almost_eq(float(effects["move_speed_multiplier"]), 1.0, 0.0001)
	# Existing entities keep their health ratio at the new ceilings.
	assert_almost_eq(militia.get_max_health(), 60.0 * 1.265, 0.001)
	assert_almost_eq(militia.get_health(), 60.0 * 1.265 * 0.5, 0.001)
	assert_almost_eq(militia.get_attack_damage(), 11.0 * 1.65, 0.001)
	assert_true(militia.is_alive())
	assert_almost_eq(camp.get_max_health(), 1500.0 * 1.58125, 0.001)
	assert_almost_eq(camp.get_health(), 1500.0 * 1.58125 * 0.5, 0.001)
	assert_almost_eq(watchtower.get_max_health(), 420.0 * 1.58125, 0.001)
	assert_almost_eq(watchtower.get_health(), 420.0 * 1.58125 * 0.5, 0.001)
	assert_almost_eq(watchtower.get_attack_damage(), 14.0 * 1.4375, 0.001)
	assert_almost_eq(worker.get_effective_gather_rate(&"wood"), 0.8 * 1.05, 0.0001)
	assert_almost_eq(worker.get_effective_build_power(), 1.0, 0.0001)
	assert_almost_eq(enemy_camp.get_max_health(), 1500.0)
	assert_almost_eq(enemy_militia.get_attack_damage(), 11.0)
	assert_almost_eq(enemy_militia.get_max_health(), 60.0)
	# Newly trained units use the resolved stats (training speed x0.8).
	# Swordsman and Man-at-Arms require Veteran/Elite Barracks tiers.
	_upgrade_building_to_tier(world, PLAYER, barracks, 3)
	var trained: Array[SkirmishUnitEntity] = _trained_events(world, PLAYER)
	_top_up(world, PLAYER)
	assert_eq(world.request_train(PLAYER, barracks.entity_id, &"unit.swordsman"), {"ok": true, "reason": &"ok"})
	_simulate(world, world.get_unit_definition(&"unit.swordsman").train_time_seconds * 0.8 + 0.2)
	assert_eq(trained.size(), 1)
	assert_eq(trained[0].definition.unit_id, &"unit.swordsman")
	assert_almost_eq(trained[0].get_attack_damage(), 15.0 * 1.65, 0.001)
	assert_almost_eq(trained[0].get_max_health(), 110.0 * 1.265, 0.001)
	assert_almost_eq(trained[0].get_health(), 110.0 * 1.265, 0.001)
	_top_up(world, PLAYER)
	assert_eq(world.request_train(PLAYER, archery_range.entity_id, &"unit.archer"), {"ok": true, "reason": &"ok"})
	_simulate(world, world.get_unit_definition(&"unit.archer").train_time_seconds * 0.8 + 0.2)
	assert_eq(trained.size(), 2)
	assert_eq(trained[1].definition.unit_id, &"unit.archer")
	assert_almost_eq(trained[1].get_attack_damage(), 10.0 * 1.2 * 1.15 * 1.2, 0.001)
	assert_almost_eq(trained[1].get_attack_range(), 7.0 + 3.0, 0.001)
	assert_almost_eq(trained[1].get_max_health(), 55.0 * 1.265, 0.001)
	_top_up(world, PLAYER)
	assert_eq(world.request_train(PLAYER, barracks.entity_id, &"unit.man_at_arms"), {"ok": true, "reason": &"ok"})
	_simulate(world, world.get_unit_definition(&"unit.man_at_arms").train_time_seconds * 0.8 + 0.2)
	assert_eq(trained.size(), 3)
	assert_eq(trained[2].definition.unit_id, &"unit.man_at_arms")
	assert_almost_eq(trained[2].get_attack_damage(), 20.0 * 1.65, 0.001)
	assert_almost_eq(trained[2].get_max_health(), 150.0 * 1.265, 0.001)
	assert_almost_eq(trained[2].get_health(), 150.0 * 1.265, 0.001)
	# Newly constructed buildings start at full resolved health.
	_top_up(world, PLAYER)
	var new_stable: BuildingEntity = _complete_building(world, PLAYER, &"building.stable", camp.global_position)
	assert_not_null(new_stable)
	assert_almost_eq(new_stable.get_max_health(), 500.0 * 1.58125, 0.001)
	assert_almost_eq(new_stable.get_health(), 500.0 * 1.58125, 0.001)
	# Watchtower auto-attack applies 14 * 1.15 * 1.25 = 20.125 damage. Place the
	# target outward from the Tower's Town Center so only the Tower can fire.
	var away: Vector3 = watchtower.global_position - camp.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.RIGHT
	enemy_militia.global_position = watchtower.global_position + away * 5.0
	world.advance(0.1)
	assert_almost_eq(enemy_militia.get_health(), 60.0 - 20.125, 0.01, "Castle-era tower fires 20.125")


func test_imperial_age_and_technologies_stack_and_apply_to_new_spawns() -> void:
	var world: SkirmishWorld = await _create_world()
	_advance_age_public(world, PLAYER, 3)
	_top_up(world, PLAYER)
	for building_id: StringName in [
		&"building.resource_camp", &"building.workshop", &"building.archery_range", &"building.watchtower",
	]:
		_ensure_building(world, PLAYER, building_id)
	_research_castle_tech_set(world)
	var militia: SkirmishUnitEntity = _floor_units(world, PLAYER)[0]
	var worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var barracks: BuildingEntity = _first_building(world, PLAYER, &"building.barracks")
	var watchtower: BuildingEntity = _first_building(world, PLAYER, &"building.watchtower")
	var enemy_camp: BuildingEntity = _town_center(world, ENEMY)
	var enemy_militia: SkirmishUnitEntity = _floor_units(world, ENEMY)[0]
	# Imperial techs still locked at Castle; failed requests spend nothing.
	_set_resources(world, PLAYER, 500, 500, 500, 500)
	var before_locked: Dictionary = world.get_player_resources(PLAYER)
	for locked_id: StringName in [&"tech.imperial_guard", &"tech.imperial_logistics"]:
		assert_eq(world.can_research(PLAYER, locked_id), {"ok": false, "reason": &"age_locked"})
		assert_eq(world.request_research(PLAYER, locked_id), {"ok": false, "reason": &"age_locked"})
		assert_eq(world.get_player_resources(PLAYER), before_locked)
	# Damage at Castle so Imperial health refresh ratio preservation is visible.
	assert_almost_eq(militia.get_max_health(), 60.0 * 1.265, 0.001)
	assert_almost_eq(camp.get_max_health(), 1500.0 * 1.58125, 0.001)
	militia.get_state().apply_damage(militia.get_health() * 0.5)
	camp.get_state().apply_damage(camp.get_health() * 0.5)
	watchtower.get_state().apply_damage(watchtower.get_health() * 0.5)
	assert_almost_eq(militia.get_health() / militia.get_max_health(), 0.5, 0.001)
	var unit_count_before: int = world.get_units(PLAYER).size()
	var building_count_before: int = world.get_buildings(PLAYER).size()
	# Advance to Imperial Age (185 food, 75 gold, 25s).
	_set_resources(world, PLAYER, 500, 500, 500, 500)
	assert_eq(world.request_advance_age(PLAYER), {"ok": true, "reason": &"ok"})
	assert_eq(world.get_player_resources(PLAYER), {"wood": 500, "stone": 500, "gold": 425, "food": 315})
	_simulate(world, 25.2)
	assert_eq(world.get_current_age(PLAYER), &"age.imperial")
	assert_false(world.is_advancing_age(PLAYER))
	# Imperial age perks alone: unit_health 1.20, building_health 1.15,
	# gather 1.10, melee/ranged/tower 1.10, train_time 0.85.
	var imperial_age_effects: Dictionary = world.get_effects(PLAYER)
	assert_almost_eq(float(imperial_age_effects["melee_damage_multiplier"]), 1.65 * 1.10, 0.0001)
	assert_almost_eq(float(imperial_age_effects["ranged_damage_multiplier"]), 1.656 * 1.10, 0.0001)
	assert_almost_eq(float(imperial_age_effects["ranged_range_bonus"]), 3.0, 0.0001)
	assert_almost_eq(float(imperial_age_effects["unit_health_multiplier"]), 1.15 * 1.20, 0.0001)
	assert_almost_eq(float(imperial_age_effects["building_health_multiplier"]), 1.4375 * 1.15, 0.0001)
	assert_almost_eq(float(imperial_age_effects["tower_damage_multiplier"]), 1.4375 * 1.10, 0.0001)
	assert_almost_eq(float(imperial_age_effects["train_time_multiplier"]), 0.8 * 0.85, 0.0001)
	assert_almost_eq(float(imperial_age_effects["gather_rate_multiplier"]), 1.10, 0.0001)
	assert_almost_eq(float(imperial_age_effects["build_speed_multiplier"]), 1.0, 0.0001)
	assert_almost_eq(float(imperial_age_effects["move_speed_multiplier"]), 1.0, 0.0001)
	assert_almost_eq(militia.get_max_health(), 60.0 * 1.38, 0.001)
	assert_almost_eq(militia.get_health(), 60.0 * 1.38 * 0.5, 0.001)
	assert_almost_eq(militia.get_attack_damage(), 11.0 * 1.815, 0.001)
	assert_almost_eq(camp.get_max_health(), 1500.0 * 1.653125, 0.001)
	assert_almost_eq(camp.get_health(), 1500.0 * 1.653125 * 0.5, 0.001)
	assert_almost_eq(watchtower.get_max_health(), 420.0 * 1.653125, 0.001)
	assert_almost_eq(watchtower.get_health(), 420.0 * 1.653125 * 0.5, 0.001)
	assert_almost_eq(watchtower.get_attack_damage(), 14.0 * 1.58125, 0.001)
	assert_true(militia.is_alive())
	assert_eq(world.get_units(PLAYER).size(), unit_count_before)
	assert_eq(world.get_buildings(PLAYER).size(), building_count_before)
	assert_almost_eq(enemy_camp.get_max_health(), 1500.0)
	# Research both Imperial technologies (Guard: 32s; Logistics: 30s).
	_research_via_public(world, PLAYER, &"tech.imperial_guard")
	_research_via_public(world, PLAYER, &"tech.imperial_logistics")
	var effects: Dictionary = world.get_effects(PLAYER)
	assert_almost_eq(float(effects["melee_damage_multiplier"]), 1.2 * 1.25 * 1.1 * 1.15 * 1.10, 0.0001)
	assert_almost_eq(float(effects["ranged_damage_multiplier"]), 1.2 * 1.15 * 1.2 * 1.10, 0.0001)
	assert_almost_eq(float(effects["ranged_range_bonus"]), 3.0, 0.0001)
	assert_almost_eq(float(effects["unit_health_multiplier"]), 1.15 * 1.20 * 1.20, 0.0001)
	assert_almost_eq(float(effects["building_health_multiplier"]), 1.25 * 1.15 * 1.15, 0.0001)
	assert_almost_eq(float(effects["tower_damage_multiplier"]), 1.15 * 1.25 * 1.10, 0.0001)
	assert_almost_eq(float(effects["train_time_multiplier"]), 0.8 * 0.8 * 0.85, 0.0001)
	assert_almost_eq(float(effects["gather_rate_multiplier"]), 1.10 * 1.10, 0.0001)
	assert_almost_eq(float(effects["build_speed_multiplier"]), 1.0, 0.0001)
	assert_almost_eq(float(effects["move_speed_multiplier"]), 1.0, 0.0001)
	# Existing entities scale again while preserving health ratio.
	assert_almost_eq(militia.get_max_health(), 60.0 * 1.656, 0.001)
	assert_almost_eq(militia.get_health(), 60.0 * 1.656 * 0.5, 0.001)
	assert_almost_eq(militia.get_attack_damage(), 11.0 * 2.08725, 0.001)
	assert_almost_eq(camp.get_max_health(), 1500.0 * 1.653125, 0.001)
	assert_almost_eq(camp.get_health(), 1500.0 * 1.653125 * 0.5, 0.001)
	assert_almost_eq(watchtower.get_max_health(), 420.0 * 1.653125, 0.001)
	assert_almost_eq(watchtower.get_health(), 420.0 * 1.653125 * 0.5, 0.001)
	assert_almost_eq(watchtower.get_attack_damage(), 14.0 * 1.58125, 0.001)
	assert_almost_eq(worker.get_effective_gather_rate(&"wood"), 0.8 * 1.21, 0.0001)
	assert_almost_eq(worker.get_effective_build_power(), 1.0, 0.0001)
	assert_eq(world.get_units(PLAYER).size(), unit_count_before)
	assert_eq(world.get_buildings(PLAYER).size(), building_count_before)
	assert_eq(world.get_researched_technologies(PLAYER).size(), 11)
	# Drill helper API includes the Imperial train_time x0.85 * tech x0.8 * x0.8.
	var worker_base: float = world.get_unit_definition(&"unit.worker").train_time_seconds * 0.7
	assert_almost_eq(world.get_drill_time(&"unit.worker"), worker_base, 0.0001)
	assert_almost_eq(world.get_drill_time_for_player(PLAYER, &"unit.worker"), worker_base * 0.544, 0.001)
	# Watchtower auto-attack applies 14 * 1.4375 * 1.10 = 22.1375 damage. Place the
	# target outward from the Tower's Town Center so only the Tower can fire.
	var away: Vector3 = watchtower.global_position - camp.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.RIGHT
	enemy_militia.global_position = watchtower.global_position + away * 5.0
	world.advance(0.1)
	assert_almost_eq(enemy_militia.get_health(), 60.0 - 22.1375, 0.01, "Imperial tower fires 22.1375")
	enemy_militia.global_position = enemy_camp.global_position
	# New Man-at-Arms: 15 * 0.544 = 8.16s, full resolved stats on spawn.
	# Man-at-Arms requires the Elite Barracks (Tier III, Castle/Imperial-unlocked).
	_upgrade_building_to_tier(world, PLAYER, barracks, 3)
	var trained: Array[SkirmishUnitEntity] = _trained_events(world, PLAYER)
	_top_up(world, PLAYER)
	assert_eq(world.request_train(PLAYER, barracks.entity_id, &"unit.man_at_arms"), {"ok": true, "reason": &"ok"})
	var man_at_arms_time: float = world.get_unit_definition(&"unit.man_at_arms").train_time_seconds * 0.544
	world.advance(man_at_arms_time - 0.2)
	assert_true(trained.is_empty(), "Imperial Man-at-Arms still training just before its shortened duration")
	world.advance(0.3)
	assert_eq(trained.size(), 1)
	assert_eq(trained[0].definition.unit_id, &"unit.man_at_arms")
	assert_almost_eq(trained[0].get_attack_damage(), 20.0 * 2.08725, 0.001)
	assert_almost_eq(trained[0].get_max_health(), 150.0 * 1.656, 0.001)
	assert_almost_eq(trained[0].get_health(), 150.0 * 1.656, 0.001)
	# Newly constructed buildings also start at full resolved health.
	_top_up(world, PLAYER)
	var new_barracks: BuildingEntity = _complete_building(world, PLAYER, &"building.barracks", camp.global_position)
	assert_not_null(new_barracks)
	assert_almost_eq(new_barracks.get_max_health(), 520.0 * 1.653125, 0.001)
	assert_almost_eq(new_barracks.get_health(), 520.0 * 1.653125, 0.001)
	assert_almost_eq(enemy_camp.get_max_health(), 1500.0)
	assert_almost_eq(float(world.get_effects(ENEMY)["unit_health_multiplier"]), 1.0)


