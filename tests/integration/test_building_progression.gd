extends "res://tests/framework/test_case.gd"
## Building-hosted progression: technology/age host mapping, gating and
## pause/resume of active research and age advance while the host is missing.

const PLAYER: int = 1
const ENEMY: int = 2
const PrerequisiteFixture = preload("res://tests/fixtures/building_prerequisite_fixture.gd")

const EXPECTED_HOSTS: Dictionary = {
	&"tech.agriculture": &"building.resource_camp",
	&"tech.toolmaking": &"building.resource_camp",
	&"tech.imperial_logistics": &"building.resource_camp",
	&"tech.imperial_administration": &"building.resource_camp",
	&"tech.masonry": &"building.workshop",
	&"tech.castle_engineering": &"building.workshop",
	&"tech.engineering_corps": &"building.workshop",
	&"tech.bronze_weapons": &"building.blacksmith",
	&"tech.iron_weapons": &"building.blacksmith",
	&"tech.chain_mail": &"building.blacksmith",
	&"tech.scale_armor": &"building.blacksmith",
	&"tech.conscription": &"building.barracks",
	&"tech.arms_mastery": &"building.barracks",
	&"tech.veteran_arms": &"building.barracks",
	&"tech.imperial_guard": &"building.barracks",
	&"tech.fletching": &"building.archery_range",
	&"tech.bodkin_arrow": &"building.archery_range",
	&"tech.volley_tactics": &"building.archery_range",
	&"tech.husbandry": &"building.stable",
	&"tech.hunting_tactics": &"building.hunting_lodge",
	&"tech.reinforced_transports": &"building.dock",
	&"tech.armored_transports": &"building.dock",
}


func _create_world(nations: Dictionary = {}) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "BuildingProgressionWorld"
	add_root_node(world)
	world.configure(map, nations)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _simulate(world: SkirmishWorld, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice


func _ids(values: Array) -> Array[StringName]:
	var result: Array[StringName] = []
	for value: Variant in values:
		result.append(StringName(String(value)))
	return result


func _workers(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker():
			result.append(unit)
	return result


func _town_center(world: SkirmishWorld, player_id: int = PLAYER) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _first_building(world: SkirmishWorld, player_id: int, building_id: StringName) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == building_id:
			return building
	return null


func _set_resources(world: SkirmishWorld, player_id: int, wood: int, stone: int, gold: int) -> void:
	var inventory: ResourceInventory = world.get_economy()[player_id] as ResourceInventory
	inventory.spend(inventory.get_snapshot())
	if wood > 0:
		inventory.add(&"wood", wood)
	if stone > 0:
		inventory.add(&"stone", stone)
	if gold > 0:
		inventory.add(&"gold", gold)


func _top_up(world: SkirmishWorld, player_id: int = PLAYER) -> void:
	var inventory: ResourceInventory = world.get_economy()[player_id] as ResourceInventory
	inventory.add(&"wood", 5000)
	inventory.add(&"stone", 5000)
	inventory.add(&"gold", 5000)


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


## Builds [param building_id] for [param player_id] through the public build
## intent and ticks until the site is constructed.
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


func _build_for(world: SkirmishWorld, player_id: int, building_id: StringName) -> BuildingEntity:
	_top_up(world, player_id)
	var camp: BuildingEntity = _town_center(world, player_id)
	assert_not_null(camp)
	if camp == null:
		return null
	var built: BuildingEntity = _complete_building(world, player_id, building_id, camp.global_position)
	assert_not_null(built, "setup building %s" % String(building_id))
	return built


func _destroy_building(building: BuildingEntity) -> void:
	if building != null:
		building.get_state().apply_damage(building.get_max_health())


func test_host_mapping_helpers_and_sort_order() -> void:
	var world: SkirmishWorld = await _create_world()
	var expected_by_building: Dictionary = {
		&"building.resource_camp": _ids([
			"tech.agriculture", "tech.toolmaking", "tech.imperial_administration", "tech.imperial_logistics",
		]),
		&"building.workshop": _ids([
			"tech.masonry", "tech.castle_engineering", "tech.engineering_corps",
		]),
		&"building.blacksmith": _ids([
			"tech.bronze_weapons", "tech.chain_mail", "tech.iron_weapons", "tech.scale_armor",
		]),
		&"building.barracks": _ids([
			"tech.conscription", "tech.arms_mastery", "tech.veteran_arms", "tech.imperial_guard",
		]),
		&"building.archery_range": _ids([
			"tech.fletching", "tech.bodkin_arrow", "tech.volley_tactics",
		]),
		&"building.stable": _ids(["tech.husbandry"]),
		&"building.hunting_lodge": _ids(["tech.hunting_tactics"]),
		&"building.dock": _ids(["tech.reinforced_transports", "tech.armored_transports"]),
	}
	assert_eq(world.get_technology_ids().size(), 22)
	var host_counts: Dictionary = {}
	var seen_techs: Array[StringName] = []
	for tech_id: StringName in world.get_technology_ids():
		assert_true(EXPECTED_HOSTS.has(tech_id), "unexpected tech %s" % String(tech_id))
		var host: StringName = world.get_technology_host_building_id(tech_id)
		assert_eq(host, EXPECTED_HOSTS[tech_id] as StringName, "host of %s" % String(tech_id))
		var definition: TechnologyDefinition = world.get_technology_definition(tech_id)
		assert_not_null(definition)
		if definition != null:
			assert_eq(definition.required_building, host, "required_building of %s" % String(tech_id))
		host_counts[host] = int(host_counts.get(host, 0)) + 1
		seen_techs.append(tech_id)
	assert_eq(seen_techs.size(), 22)
	assert_eq(int(host_counts.get(&"building.resource_camp", 0)), 4)
	assert_eq(int(host_counts.get(&"building.workshop", 0)), 3)
	assert_eq(int(host_counts.get(&"building.blacksmith", 0)), 4)
	assert_eq(int(host_counts.get(&"building.barracks", 0)), 4)
	assert_eq(int(host_counts.get(&"building.archery_range", 0)), 3)
	assert_eq(int(host_counts.get(&"building.stable", 0)), 1)
	assert_eq(int(host_counts.get(&"building.hunting_lodge", 0)), 1)
	assert_eq(int(host_counts.get(&"building.dock", 0)), 2)
	for building_id: Variant in expected_by_building.keys():
		var expected: Array[StringName] = expected_by_building[building_id] as Array[StringName]
		assert_eq(world.get_technologies_for_building(building_id as StringName), expected, "list for %s" % String(building_id))
	assert_eq(world.get_technologies_for_building(&"building.campfire"), [] as Array[StringName])
	assert_eq(world.get_technologies_for_building(&"building.unknown"), [] as Array[StringName])
	assert_eq(world.get_technologies_for_building(&""), [] as Array[StringName])
	assert_eq(world.get_technology_host_building_id(&"tech.unknown"), &"")
	assert_eq(world.get_technology_host_building_id(&""), &"")
	# Age host helper: Campfire is required for every authored advance; max age has none.
	assert_eq(world.get_age_host_building_id(PLAYER), &"building.town_center")
	assert_eq(world.get_age_host_building_id(ENEMY), &"building.town_center")
	var service: AgeService = world.get_age_service()
	service.configure_player(PLAYER)
	assert_true(bool(service.start_advance(PLAYER, [] as Array[StringName]).get("ok", false)))
	service.advance_player(PLAYER, 42.0)
	assert_eq(world.get_current_age(PLAYER), &"age.feudal")
	assert_eq(world.get_age_host_building_id(PLAYER), &"building.town_center")
	assert_true(bool(service.start_advance(PLAYER, _ids(["building.barracks", "building.blacksmith"])).get("ok", false)))
	service.advance_player(PLAYER, 38.0)
	assert_eq(world.get_current_age(PLAYER), &"age.castle")
	assert_eq(world.get_age_host_building_id(PLAYER), &"building.town_center")
	assert_true(bool(service.start_advance(PLAYER, _ids(["building.barracks", "building.blacksmith", "building.workshop"])).get("ok", false)))
	service.advance_player(PLAYER, 50.0)
	assert_eq(world.get_current_age(PLAYER), &"age.imperial")
	assert_eq(world.get_age_host_building_id(PLAYER), &"")


func test_research_blocked_without_host_and_pauses_while_host_missing() -> void:
	var world: SkirmishWorld = await _create_world()
	var feedbacks: Array = []
	var completed_events: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		if player_id == PLAYER:
			feedbacks.append([message, is_error]))
	world.research_completed.connect(func(player_id: int, tech_id: StringName) -> void:
		completed_events.append([player_id, tech_id]))
	_top_up(world, PLAYER)
	# Agriculture is hosted by the Resource Camp; the starting Campfire is not a host.
	assert_eq(world.get_technology_host_building_id(&"tech.agriculture"), &"building.resource_camp")
	assert_eq(world.get_technologies_for_building(&"building.resource_camp").has(&"tech.agriculture"), true)
	var before_reject: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.can_research(PLAYER, &"tech.agriculture"), {"ok": false, "reason": &"missing_building"})
	assert_eq(world.request_research(PLAYER, &"tech.agriculture"), {"ok": false, "reason": &"missing_building"})
	assert_eq(world.get_player_resources(PLAYER), before_reject)
	assert_eq(feedbacks[feedbacks.size() - 1], ["Required building is missing.", true])
	assert_eq(world.get_active_research(PLAYER), &"")
	# Another player's host building does not satisfy this player's requirement.
	var enemy_camp: BuildingEntity = _build_for(world, ENEMY, &"building.resource_camp")
	assert_not_null(enemy_camp)
	assert_eq(world.can_research(PLAYER, &"tech.agriculture"), {"ok": false, "reason": &"missing_building"})
	# Own completed Resource Camp allows starting research.
	var host: BuildingEntity = _build_for(world, PLAYER, &"building.resource_camp")
	assert_not_null(host)
	_top_up(world, PLAYER)
	assert_eq(world.can_research(PLAYER, &"tech.agriculture"), {"ok": true, "reason": &"ok"})
	var before_start: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.request_research(PLAYER, &"tech.agriculture"), {"ok": true, "reason": &"ok"})
	assert_eq(world.get_active_research(PLAYER), &"tech.agriculture")
	assert_eq(int(world.get_player_resources(PLAYER)["wood"]), int(before_start["wood"]) - 50)
	assert_eq(int(world.get_player_resources(PLAYER)["gold"]), int(before_start["gold"]) - 20)
	_simulate(world, 4.0)
	assert_almost_eq(world.get_research_progress(PLAYER), 4.0 / 12.0, 0.001)
	assert_almost_eq(world.get_research_remaining(PLAYER), 8.0, 0.01)
	assert_true(world.get_researched_technologies(PLAYER).is_empty())
	assert_true(completed_events.is_empty())
	# Destroying the host freezes progress without losing it or completing research.
	_destroy_building(host)
	assert_null(_first_building(world, PLAYER, &"building.resource_camp"))
	var paused_progress: float = world.get_research_progress(PLAYER)
	var paused_remaining: float = world.get_research_remaining(PLAYER)
	assert_almost_eq(paused_progress, 4.0 / 12.0, 0.001)
	assert_eq(world.get_active_research(PLAYER), &"tech.agriculture")
	_simulate(world, 30.0)
	assert_almost_eq(world.get_research_progress(PLAYER), paused_progress, 0.00001, "research paused without host")
	assert_almost_eq(world.get_research_remaining(PLAYER), paused_remaining, 0.01)
	assert_eq(world.get_active_research(PLAYER), &"tech.agriculture")
	assert_true(world.get_researched_technologies(PLAYER).is_empty())
	assert_true(completed_events.is_empty())
	# Rebuilding the host resumes from the paused progress and completes once.
	var rebuilt: BuildingEntity = _build_for(world, PLAYER, &"building.resource_camp")
	assert_not_null(rebuilt)
	assert_eq(world.get_active_research(PLAYER), &"tech.agriculture")
	var resumed_remaining: float = world.get_research_remaining(PLAYER)
	assert_less_equal(resumed_remaining, paused_remaining + 0.05, "no hidden catch-up while host missing")
	_simulate(world, resumed_remaining + 0.25)
	assert_true(world.get_researched_technologies(PLAYER).has(&"tech.agriculture"))
	assert_eq(world.get_active_research(PLAYER), &"")
	assert_eq(completed_events, [[PLAYER, &"tech.agriculture"]] as Array, "research completes exactly once")
	_simulate(world, 5.0)
	assert_eq(completed_events.size(), 1, "no duplicate completion events")


func test_age_advance_requires_own_completed_town_center() -> void:
	var world: SkirmishWorld = await _create_world()
	var feedbacks: Array = []
	var age_started: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		if player_id == PLAYER:
			feedbacks.append([message, is_error]))
	world.age_advance_started.connect(func(player_id: int, age_id: StringName) -> void:
		age_started.append([player_id, age_id]))
	var camp: BuildingEntity = _town_center(world, PLAYER)
	assert_not_null(camp)
	if camp == null:
		return
	assert_eq(world.get_age_host_building_id(PLAYER), &"building.town_center")
	# Fixture: detach the player's Town Center from the world registry to represent a
	# missing/under-construction host (destroying the Town Center ends the match).
	var camp_id: int = camp.entity_id
	world._entities.erase(camp_id)
	assert_null(_town_center(world, PLAYER))
	assert_not_null(_town_center(world, ENEMY), "enemy town center still stands")
	_set_resources(world, PLAYER, 500, 500, 500)
	var before: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.can_advance_age(PLAYER), {"ok": false, "reason": &"missing_building"})
	assert_eq(world.request_advance_age(PLAYER), {"ok": false, "reason": &"missing_building"})
	assert_eq(world.get_player_resources(PLAYER), before)
	assert_eq(feedbacks[feedbacks.size() - 1], ["Requires completed Town Center.", true])
	assert_false(world.is_advancing_age(PLAYER))
	assert_true(age_started.is_empty())
	# Restoring the own completed Town Center allows the advance.
	world._entities[camp_id] = camp
	assert_not_null(_town_center(world, PLAYER))
	assert_eq(world.can_advance_age(PLAYER), {"ok": true, "reason": &"ok"})
	assert_eq(world.request_advance_age(PLAYER), {"ok": true, "reason": &"ok"})
	assert_true(world.is_advancing_age(PLAYER))
	assert_eq(age_started, [[PLAYER, &"age.feudal"]] as Array)
	assert_eq(world.get_player_resources(PLAYER), {"wood": 330, "stone": 470, "gold": 500, "food": 0})
	world.advance(1.0)
	assert_almost_eq(world.get_age_advance_progress(PLAYER), 1.0 / 42.0, 0.001)
	assert_almost_eq(world.get_age_advance_remaining(PLAYER), 41.0, 0.01)
	assert_eq(world.get_age_host_building_id(PLAYER), &"building.town_center")
	_simulate(world, 41.2)
	assert_eq(world.get_current_age(PLAYER), &"age.feudal")
	assert_false(world.is_advancing_age(PLAYER))
	assert_eq(world.get_age_host_building_id(PLAYER), &"building.town_center")


func test_age_progress_pauses_without_host_and_resumes_when_rebuilt() -> void:
	var world: SkirmishWorld = await _create_world()
	# Use copied ages with Barracks as the Feudal host so the host can be
	# destroyed and rebuilt without ending the match through the Town Center rule.
	var authored: Dictionary = SkirmishContentRegistry.get_age_definitions()
	var copies: Array[AgeDefinition] = []
	for age_id: StringName in SkirmishContentRegistry.get_age_ids():
		var copy: AgeDefinition = (authored[age_id] as AgeDefinition).duplicate() as AgeDefinition
		if copy.age_id == &"age.feudal":
			copy.host_building_id = &"building.barracks"
		copies.append(copy)
	var service: AgeService = world.get_age_service()
	service.configure(copies)
	service.configure_player(PLAYER)
	service.configure_player(ENEMY)
	var feedbacks: Array = []
	var advanced_events: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		if player_id == PLAYER:
			feedbacks.append([message, is_error]))
	world.age_advanced.connect(func(player_id: int, previous_id: StringName, new_id: StringName) -> void:
		if player_id == PLAYER:
			advanced_events.append([previous_id, new_id]))
	assert_eq(world.get_age_host_building_id(PLAYER), &"building.barracks")
	_set_resources(world, PLAYER, 500, 500, 500)
	var before: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.can_advance_age(PLAYER), {"ok": false, "reason": &"missing_building"})
	assert_eq(world.request_advance_age(PLAYER), {"ok": false, "reason": &"missing_building"})
	assert_eq(world.get_player_resources(PLAYER), before)
	assert_eq(feedbacks[feedbacks.size() - 1], ["Requires completed Barracks.", true])
	assert_false(world.is_advancing_age(PLAYER))
	var host: BuildingEntity = _build_for(world, PLAYER, &"building.barracks")
	assert_not_null(host)
	_set_resources(world, PLAYER, 500, 500, 500)
	assert_eq(world.can_advance_age(PLAYER), {"ok": true, "reason": &"ok"})
	assert_eq(world.request_advance_age(PLAYER), {"ok": true, "reason": &"ok"})
	assert_true(world.is_advancing_age(PLAYER))
	world.advance(4.0)
	assert_almost_eq(world.get_age_advance_progress(PLAYER), 4.0 / 42.0, 0.001)
	assert_almost_eq(world.get_age_advance_remaining(PLAYER), 38.0, 0.01)
	assert_true(advanced_events.is_empty())
	# Destroy the host mid-advance: progress freezes, nothing is refunded or lost.
	_destroy_building(host)
	assert_null(_first_building(world, PLAYER, &"building.barracks"))
	var paused_progress: float = world.get_age_advance_progress(PLAYER)
	var paused_remaining: float = world.get_age_advance_remaining(PLAYER)
	assert_true(world.is_advancing_age(PLAYER), "advance stays active while paused")
	_simulate(world, 20.0)
	assert_almost_eq(world.get_age_advance_progress(PLAYER), paused_progress, 0.00001, "age advance paused without host")
	assert_almost_eq(world.get_age_advance_remaining(PLAYER), paused_remaining, 0.01)
	assert_true(world.is_advancing_age(PLAYER))
	assert_eq(world.get_current_age(PLAYER), &"age.outpost")
	assert_true(advanced_events.is_empty())
	# Rebuilding the host resumes from the paused progress and completes once.
	var rebuilt: BuildingEntity = _build_for(world, PLAYER, &"building.barracks")
	assert_not_null(rebuilt)
	assert_true(world.is_advancing_age(PLAYER))
	assert_eq(world.get_current_age(PLAYER), &"age.outpost")
	var resumed_remaining: float = world.get_age_advance_remaining(PLAYER)
	assert_less_equal(resumed_remaining, paused_remaining + 0.05, "no hidden catch-up while host missing")
	_simulate(world, resumed_remaining + 0.25)
	assert_eq(world.get_current_age(PLAYER), &"age.feudal")
	assert_false(world.is_advancing_age(PLAYER))
	assert_eq(advanced_events, [[&"age.outpost", &"age.feudal"]] as Array)
	assert_eq(world.get_age_host_building_id(PLAYER), &"building.town_center")
	_simulate(world, 5.0)
	assert_eq(advanced_events.size(), 1, "age advance completes exactly once")


func test_nation_research_speed_scales_once_while_hosted() -> void:
	var world: SkirmishWorld = await _create_world({PLAYER: &"nation.aurelith", ENEMY: &"nation.dunescar"})
	var speed: float = world.get_nation_research_speed_multiplier(PLAYER)
	assert_almost_eq(speed, 1.15, 0.0001)
	assert_almost_eq(world.get_nation_research_speed_multiplier(ENEMY), 0.9, 0.0001)
	var host: BuildingEntity = _build_for(world, PLAYER, &"building.resource_camp")
	assert_not_null(host)
	_set_resources(world, PLAYER, 500, 0, 500)
	assert_eq(world.request_research(PLAYER, &"tech.agriculture"), {"ok": true, "reason": &"ok"})
	world.advance(2.0)
	assert_almost_eq(world.get_research_progress(PLAYER), 2.0 * speed / 12.0, 0.0001, "research ticks once with nation speed")
	assert_eq(world.get_active_research(PLAYER), &"tech.agriculture")
	_destroy_building(host)
	var paused_progress: float = world.get_research_progress(PLAYER)
	world.advance(15.0)
	assert_almost_eq(world.get_research_progress(PLAYER), paused_progress, 0.00001, "nation speed does not bypass missing host")
	assert_false(world.get_researched_technologies(PLAYER).has(&"tech.agriculture"))
	var rebuilt: BuildingEntity = _build_for(world, PLAYER, &"building.resource_camp")
	assert_not_null(rebuilt)
	var remaining: float = world.get_research_remaining(PLAYER)
	world.advance(remaining / speed + 0.25)
	assert_true(world.get_researched_technologies(PLAYER).has(&"tech.agriculture"))
	# Age advance uses the same per-player multiplier without double ticking.
	_set_resources(world, PLAYER, 500, 500, 500)
	assert_eq(world.request_advance_age(PLAYER), {"ok": true, "reason": &"ok"})
	world.advance(2.0)
	assert_almost_eq(world.get_age_advance_progress(PLAYER), 2.0 * speed / 42.0, 0.0001, "age ticks once with nation speed")
	assert_eq(world.get_current_age(PLAYER), &"age.outpost")
	var age_remaining: float = world.get_age_advance_remaining(PLAYER)
	world.advance(age_remaining / speed + 0.25)
	assert_eq(world.get_current_age(PLAYER), &"age.feudal")
