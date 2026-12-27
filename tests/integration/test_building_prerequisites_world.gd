extends "res://tests/framework/test_case.gd"
## Headless integration tests for server-authoritative building construction
## prerequisites: rejection feedback/no-spend, own-completed-only counting,
## destroyed prerequisite re-blocking, can_build_building precedence,
## can_place_building missing_prerequisites, unchanged upgrade path, role
## summaries and the fresh-world build-offer matrix.

const PLAYER: int = 1
const ENEMY: int = 2
const STEP: float = 0.1
const PrerequisiteFixture = preload("res://tests/fixtures/building_prerequisite_fixture.gd")
const UPGRADE_ONLY_IDS: Array[StringName] = [
	&"building.bazaar",
	&"building.mill",
	&"building.guard_tower",
	&"building.ballista_tower",
	&"building.grand_bastion",
	&"building.reinforced_wall",
	&"building.great_wall",
	&"building.shipyard",
]


func _create_world(ai_enabled: bool = false) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "PrerequisiteWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(ai_enabled)
	world.start_match()
	world.set_physics_process(false)
	return world


func _simulate(world: SkirmishWorld, seconds: float) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		var slice: float = minf(STEP, remaining)
		world.advance(slice)
		remaining -= slice


func _advance_until(world: SkirmishWorld, predicate: Callable, max_seconds: float) -> bool:
	var elapsed: float = 0.0
	while elapsed < max_seconds and not world.is_match_over() and not bool(predicate.call()):
		world.advance(STEP)
		elapsed += STEP
	return bool(predicate.call())


func _force_advance_age(world: SkirmishWorld, player_id: int, target_order: int) -> void:
	var age_service: AgeService = world.get_age_service()
	var guard: int = 0
	while age_service.get_current_age_order(player_id) < target_order and guard < 4:
		guard += 1
		var next_age: AgeDefinition = age_service.get_next_age_definition(player_id)
		if next_age == null:
			return
		var completed: Array[StringName] = []
		for required_id: StringName in next_age.required_buildings:
			completed.append(required_id)
		var result: Dictionary = age_service.start_advance(player_id, completed)
		assert_true(bool(result.get("ok", false)), "force age advance start: %s" % str(result))
		if not bool(result.get("ok", false)):
			return
		_simulate(world, next_age.advance_time_seconds + 0.2)
		assert_eq(world.get_current_age(player_id), next_age.age_id)


func _worker_ids(world: SkirmishWorld, player_id: int = PLAYER) -> Array[int]:
	var result: Array[int] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker():
			result.append(unit.entity_id)
	return result


func _town_center(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _top_up(world: SkirmishWorld, player_id: int = PLAYER) -> void:
	var inventory: ResourceInventory = world.get_economy()[player_id] as ResourceInventory
	inventory.add(&"wood", 5000)
	inventory.add(&"stone", 5000)
	inventory.add(&"gold", 5000)


func _drain_resources(world: SkirmishWorld, player_id: int = PLAYER) -> void:
	var inventory: ResourceInventory = world.get_economy()[player_id] as ResourceInventory
	inventory.spend(inventory.get_snapshot())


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


## Free spot found with the prerequisite-free root Town Center as probe building.
func _find_free_spot(world: SkirmishWorld, player_id: int, center: Vector3) -> Vector3:
	for ring: int in range(1, 14):
		for slot: int in range(12):
			var angle: float = TAU * float(slot) / 12.0
			var radius: float = 1.5 * float(ring)
			var candidate := Vector3(center.x + cos(angle) * radius, 0.0, center.z + sin(angle) * radius)
			if bool(world.can_place_building(player_id, &"building.town_center", candidate, false)["ok"]):
				return candidate
	return Vector3(INF, 0.0, 0.0)


func _build_completed(
	world: SkirmishWorld, player_id: int, building_id: StringName, center: Vector3
) -> BuildingEntity:
	var position: Vector3 = _find_open_position(world, player_id, building_id, center)
	assert_true(is_finite(position.x), "no open position for %s" % String(building_id))
	if not is_finite(position.x):
		return null
	var result: Dictionary = world.request_build(player_id, _worker_ids(world, player_id), building_id, position)
	assert_true(bool(result["ok"]), "request_build %s: %s" % [String(building_id), str(result)])
	if not bool(result["ok"]):
		return null
	var building: BuildingEntity = result["building"] as BuildingEntity
	_advance_until(world, func() -> bool: return building != null and building.is_constructed(), 120.0)
	return building


func test_missing_prerequisite_blocks_build_spends_nothing_and_reports_feedback() -> void:
	var world: SkirmishWorld = await _create_world()
	_top_up(world)
	var worker_ids: Array[int] = _worker_ids(world)
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var spot: Vector3 = _find_free_spot(world, PLAYER, camp.global_position)
	assert_true(is_finite(spot.x), "free spot near camp")
	var feedbacks: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		if player_id == PLAYER:
			feedbacks.append([message, is_error]))
	var before_resources: Dictionary = world.get_player_resources(PLAYER).duplicate()
	var before_buildings: int = world.get_buildings(PLAYER).size()
	var result: Dictionary = world.request_build(PLAYER, worker_ids, &"building.workshop", spot)
	assert_eq(result, {
		"ok": false,
		"reason": &"missing_prerequisite",
		"building": null,
		"missing_prerequisites": [&"building.resource_camp", &"building.barracks"],
	}, "workshop needs Resource Camp and Barracks in definition order")
	assert_eq(feedbacks.size(), 1, "exactly one rejection feedback")
	if feedbacks.size() == 1:
		assert_eq(feedbacks[0], ["Requires Resource Camp, Barracks.", true])
	assert_eq(world.get_player_resources(PLAYER), before_resources, "rejected build spends nothing")
	assert_eq(world.get_buildings(PLAYER).size(), before_buildings, "rejected build spawns no site")
	for worker_id: int in worker_ids:
		var worker: SkirmishUnitEntity = world.get_unit_by_id(worker_id) as SkirmishUnitEntity
		assert_eq(worker.get_worker_task(), &"idle", "workers stay idle after rejected build")
	# One prerequisite completed narrows the missing list and message in order.
	PrerequisiteFixture.ensure_building(world, PLAYER, &"building.resource_camp", camp.global_position)
	feedbacks.clear()
	before_resources = world.get_player_resources(PLAYER).duplicate()
	var partial: Dictionary = world.request_build(PLAYER, worker_ids, &"building.workshop", spot)
	assert_eq(partial, {
		"ok": false,
		"reason": &"missing_prerequisite",
		"building": null,
		"missing_prerequisites": [&"building.barracks"],
	})
	assert_eq(feedbacks.size(), 1)
	if feedbacks.size() == 1:
		assert_eq(feedbacks[0], ["Requires Barracks.", true])
	assert_eq(world.get_player_resources(PLAYER), before_resources, "partial prerequisites still spend nothing")
	assert_eq(world.get_buildings(PLAYER).size(), before_buildings + 1, "only the helper prerequisite was added")


func test_own_completed_prerequisite_allows_build_and_site_does_not_count() -> void:
	var world: SkirmishWorld = await _create_world()
	_top_up(world)
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var workers: Array[int] = _worker_ids(world)
	var barracks_spot: Vector3 = _find_open_position(world, PLAYER, &"building.barracks", camp.global_position)
	assert_true(is_finite(barracks_spot.x), "barracks spot")
	var placed: Dictionary = world.request_build(PLAYER, workers, &"building.barracks", barracks_spot)
	assert_true(bool(placed["ok"]), "barracks needs only the completed starter campfire: %s" % str(placed))
	if not bool(placed["ok"]):
		return
	var site: BuildingEntity = placed["building"] as BuildingEntity
	assert_not_null(site)
	if site == null:
		return
	assert_false(site.is_constructed(), "barracks is still a construction site")
	assert_eq(world.get_missing_prerequisites(PLAYER, &"building.archery_range"), [&"building.barracks"], "site does not count")
	assert_false(world.has_building_prerequisites(PLAYER, &"building.archery_range"))
	var feedbacks: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		if player_id == PLAYER:
			feedbacks.append([message, is_error]))
	var site_spot: Vector3 = _find_free_spot(world, PLAYER, camp.global_position)
	var before_resources: Dictionary = world.get_player_resources(PLAYER).duplicate()
	var blocked: Dictionary = world.request_build(PLAYER, workers, &"building.archery_range", site_spot)
	assert_eq(blocked, {
		"ok": false,
		"reason": &"missing_prerequisite",
		"building": null,
		"missing_prerequisites": [&"building.barracks"],
	})
	assert_eq(feedbacks.size(), 1)
	if feedbacks.size() == 1:
		assert_eq(feedbacks[0], ["Requires Barracks.", true])
	assert_eq(world.get_player_resources(PLAYER), before_resources, "site prerequisite rejection spends nothing")
	assert_true(_advance_until(world, func() -> bool: return site.is_constructed(), 60.0), "barracks completes")
	assert_true(site.is_alive(), "completed barracks still alive")
	assert_true(world.get_missing_prerequisites(PLAYER, &"building.archery_range").is_empty(), "completed barracks satisfies archery range")
	assert_true(world.has_building_prerequisites(PLAYER, &"building.archery_range"))
	assert_eq(world.can_build_building(PLAYER, &"building.archery_range", false), {
		"ok": true, "reason": &"ok", "missing_prerequisites": [],
	})
	feedbacks.clear()
	var allowed_spot: Vector3 = _find_open_position(world, PLAYER, &"building.archery_range", camp.global_position)
	assert_true(is_finite(allowed_spot.x), "archery range spot after prerequisites")
	var allowed: Dictionary = world.request_build(PLAYER, workers, &"building.archery_range", allowed_spot)
	assert_true(bool(allowed["ok"]), "archery range allowed after completed barracks: %s" % str(allowed))
	assert_not_null(allowed["building"])


func test_enemy_prerequisite_does_not_count_and_destroyed_prerequisite_reblocks() -> void:
	var world: SkirmishWorld = await _create_world()
	_top_up(world)
	var player_camp: BuildingEntity = _town_center(world, PLAYER)
	var enemy_camp: BuildingEntity = _town_center(world, ENEMY)
	PrerequisiteFixture.ensure_building(world, ENEMY, &"building.resource_camp", enemy_camp.global_position)
	assert_true(PrerequisiteFixture.has_completed(world, ENEMY, &"building.resource_camp"), "enemy resource camp exists")
	assert_eq(world.get_missing_prerequisites(PLAYER, &"building.blacksmith"), [&"building.resource_camp"], "enemy prerequisite does not count for player")
	assert_true(world.get_missing_prerequisites(ENEMY, &"building.blacksmith").is_empty(), "enemy own prerequisite counts")
	assert_eq(world.can_build_building(ENEMY, &"building.blacksmith", false), {
		"ok": true, "reason": &"ok", "missing_prerequisites": [],
	})
	var workers: Array[int] = _worker_ids(world)
	var spot: Vector3 = _find_free_spot(world, PLAYER, player_camp.global_position)
	var before_resources: Dictionary = world.get_player_resources(PLAYER).duplicate()
	var rejected: Dictionary = world.request_build(PLAYER, workers, &"building.blacksmith", spot)
	assert_eq(rejected, {
		"ok": false,
		"reason": &"missing_prerequisite",
		"building": null,
		"missing_prerequisites": [&"building.resource_camp"],
	}, "enemy prerequisite cannot unlock player blacksmith")
	assert_eq(world.get_player_resources(PLAYER), before_resources)
	PrerequisiteFixture.ensure_building(world, PLAYER, &"building.resource_camp", player_camp.global_position)
	assert_true(world.get_missing_prerequisites(PLAYER, &"building.blacksmith").is_empty(), "own completed prerequisite unlocks")
	assert_eq(world.can_build_building(PLAYER, &"building.blacksmith", false), {
		"ok": true, "reason": &"ok", "missing_prerequisites": [],
	})
	var own_camp: BuildingEntity = null
	for building: BuildingEntity in world.get_buildings(PLAYER):
		if building.definition != null and building.definition.building_id == &"building.resource_camp":
			own_camp = building
			break
	assert_not_null(own_camp, "player resource camp found")
	if own_camp == null:
		return
	own_camp.get_state().apply_damage(own_camp.get_max_health())
	assert_false(own_camp.is_alive(), "resource camp destroyed")
	assert_eq(world.get_missing_prerequisites(PLAYER, &"building.blacksmith"), [&"building.resource_camp"], "destroyed prerequisite re-blocks")
	assert_eq(world.can_build_building(PLAYER, &"building.blacksmith", false), {
		"ok": false,
		"reason": &"missing_prerequisite",
		"missing_prerequisites": [&"building.resource_camp"],
	})
	var feedbacks: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		if player_id == PLAYER:
			feedbacks.append([message, is_error]))
	before_resources = world.get_player_resources(PLAYER).duplicate()
	var blocked_again: Dictionary = world.request_build(PLAYER, workers, &"building.blacksmith", spot)
	assert_eq(blocked_again, {
		"ok": false,
		"reason": &"missing_prerequisite",
		"building": null,
		"missing_prerequisites": [&"building.resource_camp"],
	})
	assert_eq(feedbacks.size(), 1)
	if feedbacks.size() == 1:
		assert_eq(feedbacks[0], ["Requires Resource Camp.", true])
	assert_eq(world.get_player_resources(PLAYER), before_resources, "re-blocked build spends nothing")


func test_can_build_building_reason_precedence_and_missing_lists() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world, PLAYER)
	assert_eq(world.can_build_building(PLAYER, &"building.nope", false), {
		"ok": false, "reason": &"unknown_building", "missing_prerequisites": [],
	})
	for upgrade_only: StringName in [&"building.bazaar", &"building.reinforced_wall", &"building.guard_tower"]:
		assert_eq(world.can_build_building(PLAYER, upgrade_only, false), {
			"ok": false, "reason": &"not_buildable", "missing_prerequisites": [],
		}, "%s is upgrade-only before age/prerequisite checks" % String(upgrade_only))
	assert_eq(world.can_build_building(PLAYER, &"building.siege_foundry", false), {
		"ok": false, "reason": &"age_locked", "missing_prerequisites": [],
	}, "age lock precedes missing prerequisites")
	assert_eq(world.can_build_building(PLAYER, &"building.stone_wall", false), {
		"ok": false, "reason": &"age_locked", "missing_prerequisites": [],
	})
	assert_eq(world.can_build_building(PLAYER, &"building.forgehold", false), {
		"ok": false, "reason": &"nation_locked", "missing_prerequisites": [],
	}, "nation lock precedes missing prerequisites")
	_drain_resources(world)
	assert_eq(world.can_build_building(PLAYER, &"building.archery_range", true), {
		"ok": false,
		"reason": &"missing_prerequisite",
		"missing_prerequisites": [&"building.barracks"],
	}, "missing prerequisite precedes affordability")
	assert_eq(world.can_build_building(PLAYER, &"building.archery_range", false), {
		"ok": false,
		"reason": &"missing_prerequisite",
		"missing_prerequisites": [&"building.barracks"],
	})
	assert_eq(world.can_build_building(PLAYER, &"building.resource_camp", true), {
		"ok": false, "reason": &"not_enough_resources", "missing_prerequisites": [],
	}, "cost checked when prerequisites are satisfied")
	assert_eq(world.can_build_building(PLAYER, &"building.resource_camp", false), {
		"ok": true, "reason": &"ok", "missing_prerequisites": [],
	}, "include_cost=false skips affordability")
	assert_eq(world.get_building_prerequisites(&"building.workshop"), [&"building.resource_camp", &"building.barracks"])
	assert_eq(world.get_building_prerequisites(&"building.siege_foundry"), [&"building.workshop", &"building.blacksmith"])
	assert_eq(world.get_building_prerequisites(&"building.command_post"), [&"building.barracks", &"building.blacksmith"])
	assert_true(world.get_building_prerequisites(&"building.town_center").is_empty(), "root town center has no prerequisites")
	assert_eq(world.get_building_prerequisites(&"building.campfire"), [&"building.town_center"] as Array[StringName], "campfire outpost requires the town center")
	assert_true(world.get_building_prerequisites(&"building.unknown").is_empty(), "unknown building has no prerequisites")
	assert_eq(world.get_missing_prerequisites(PLAYER, &"building.command_post"), [&"building.barracks", &"building.blacksmith"])
	assert_eq(world.get_missing_prerequisites(PLAYER, &"building.workshop"), [&"building.resource_camp", &"building.barracks"], "definition order preserved")
	assert_false(world.has_building_prerequisites(PLAYER, &"building.workshop"))
	assert_true(world.has_building_prerequisites(PLAYER, &"building.resource_camp"), "starter campfire satisfies resource camp")
	assert_true(world.has_building_prerequisites(PLAYER, &"building.campfire"), "starter town center unlocks the campfire outpost")
	assert_true(world.has_building_prerequisites(PLAYER, &"building.town_center"), "root town center is always satisfied")
	PrerequisiteFixture.ensure_building(world, PLAYER, &"building.resource_camp", camp.global_position)
	assert_eq(world.get_missing_prerequisites(PLAYER, &"building.workshop"), [&"building.barracks"])
	PrerequisiteFixture.ensure_building(world, PLAYER, &"building.barracks", camp.global_position)
	assert_true(world.get_missing_prerequisites(PLAYER, &"building.workshop").is_empty())
	assert_eq(world.can_build_building(PLAYER, &"building.workshop", false), {
		"ok": true, "reason": &"ok", "missing_prerequisites": [],
	})
	# Match over is the highest-priority reason, before unknown/prerequisite/cost.
	var world2: SkirmishWorld = await _create_world()
	var enemy_camp: BuildingEntity = _town_center(world2, ENEMY)
	enemy_camp.get_state().apply_damage(enemy_camp.get_max_health())
	assert_true(world2.is_match_over(), "destroying the enemy campfire ends the match")
	assert_eq(world2.can_build_building(PLAYER, &"building.nope", false), {
		"ok": false, "reason": &"match_over", "missing_prerequisites": [],
	})
	assert_eq(world2.can_build_building(PLAYER, &"building.workshop", true), {
		"ok": false, "reason": &"match_over", "missing_prerequisites": [],
	})


func test_can_place_building_carries_missing_prerequisites_and_checks_gate_first() -> void:
	var world: SkirmishWorld = await _create_world()
	_top_up(world)
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var expected_missing: Dictionary = {
		"ok": false,
		"reason": &"missing_prerequisite",
		"missing_prerequisites": [&"building.resource_camp", &"building.barracks"],
	}
	assert_eq(world.can_place_building(PLAYER, &"building.workshop", Vector3(9999.0, 0.0, 9999.0), false), expected_missing, "gate precedes bounds")
	assert_eq(world.can_place_building(PLAYER, &"building.workshop", Vector3(INF, 0.0, 0.0), false), expected_missing, "gate precedes finiteness")
	assert_eq(world.can_place_building(PLAYER, &"building.workshop", camp.global_position, false), expected_missing, "gate precedes overlap")
	assert_eq(world.can_place_building(PLAYER, &"building.workshop", camp.global_position, true), expected_missing, "gate precedes cost")
	PrerequisiteFixture.ensure_prerequisites(world, PLAYER, &"building.workshop", camp.global_position)
	assert_true(world.has_building_prerequisites(PLAYER, &"building.workshop"), "helper spawned both prerequisites")
	assert_eq(world.can_place_building(PLAYER, &"building.workshop", Vector3(9999.0, 0.0, 9999.0), false), {
		"ok": false, "reason": &"out_of_bounds", "missing_prerequisites": [],
	}, "bounds checked once prerequisites pass")
	assert_eq(world.can_place_building(PLAYER, &"building.workshop", Vector3(INF, 0.0, 0.0), false), {
		"ok": false, "reason": &"out_of_bounds", "missing_prerequisites": [],
	})
	assert_eq(world.can_place_building(PLAYER, &"building.workshop", camp.global_position, false), {
		"ok": false, "reason": &"blocked", "missing_prerequisites": [],
	})
	var spot: Vector3 = _find_open_position(world, PLAYER, &"building.workshop", camp.global_position)
	assert_true(is_finite(spot.x), "workshop spot after prerequisites")
	assert_eq(world.can_place_building(PLAYER, &"building.workshop", spot, false), {
		"ok": true, "reason": &"ok", "missing_prerequisites": [],
	})
	_drain_resources(world)
	assert_eq(world.can_place_building(PLAYER, &"building.workshop", spot, true), {
		"ok": false, "reason": &"not_enough_resources", "missing_prerequisites": [],
	})
	assert_eq(world.can_place_building(PLAYER, &"building.workshop", spot, false), {
		"ok": true, "reason": &"ok", "missing_prerequisites": [],
	}, "include_cost=false still skips cost")
	_top_up(world)
	assert_eq(world.can_place_building(PLAYER, &"building.workshop", spot, true), {
		"ok": true, "reason": &"ok", "missing_prerequisites": [],
	})
	var workers: Array[int] = _worker_ids(world)
	var placed: Dictionary = world.request_build(PLAYER, workers, &"building.workshop", spot)
	assert_true(bool(placed["ok"]), "workshop build allowed once prerequisites are completed: %s" % str(placed))
	var site: BuildingEntity = placed["building"] as BuildingEntity
	assert_not_null(site)
	if site != null:
		assert_eq(site.get_definition().building_id, &"building.workshop")


func test_upgrade_path_unchanged_and_stone_wall_direct_build_needs_wooden_wall() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_advance_age(world, PLAYER, 2)
	assert_eq(world.get_current_age(PLAYER), &"age.feudal")
	_top_up(world)
	var camp: BuildingEntity = _town_center(world, PLAYER)
	assert_eq(world.get_building_prerequisites(&"building.stone_wall"), [&"building.wooden_wall"])
	assert_true(world.get_building_prerequisites(&"building.reinforced_wall").is_empty(), "upgrade-only tier keeps empty prerequisites")
	assert_eq(world.can_build_building(PLAYER, &"building.stone_wall", false), {
		"ok": false,
		"reason": &"missing_prerequisite",
		"missing_prerequisites": [&"building.wooden_wall"],
	}, "direct stone wall needs completed wooden wall")
	var workers: Array[int] = _worker_ids(world)
	var free_spot: Vector3 = _find_free_spot(world, PLAYER, camp.global_position)
	var feedbacks: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		if player_id == PLAYER:
			feedbacks.append([message, is_error]))
	var before_resources: Dictionary = world.get_player_resources(PLAYER).duplicate()
	var blocked: Dictionary = world.request_build(PLAYER, workers, &"building.stone_wall", free_spot)
	assert_eq(blocked, {
		"ok": false,
		"reason": &"missing_prerequisite",
		"building": null,
		"missing_prerequisites": [&"building.wooden_wall"],
	})
	assert_eq(feedbacks.size(), 1)
	if feedbacks.size() == 1:
		assert_eq(feedbacks[0], ["Requires Wooden Wall.", true])
	assert_eq(world.get_player_resources(PLAYER), before_resources, "blocked stone wall spends nothing")
	var wall: BuildingEntity = _build_completed(world, PLAYER, &"building.wooden_wall", camp.global_position)
	assert_not_null(wall, "wooden wall completed through public build")
	if wall == null:
		return
	assert_eq(wall.get_definition().building_id, &"building.wooden_wall")
	assert_eq(world.can_build_building(PLAYER, &"building.stone_wall", false), {
		"ok": true, "reason": &"ok", "missing_prerequisites": [],
	}, "completed wooden wall unlocks direct stone wall")
	var stone_spot: Vector3 = _find_open_position(world, PLAYER, &"building.stone_wall", camp.global_position)
	assert_true(is_finite(stone_spot.x), "stone wall spot")
	assert_eq(world.can_place_building(PLAYER, &"building.stone_wall", stone_spot, false), {
		"ok": true, "reason": &"ok", "missing_prerequisites": [],
	})
	assert_eq(world.can_upgrade_building(PLAYER, wall.entity_id), {"ok": true, "reason": &"ok"})
	assert_eq(world.request_upgrade_building(PLAYER, wall.entity_id), {"ok": true, "reason": &"ok"})
	assert_true(
		_advance_until(world, func() -> bool: return wall.get_definition().building_id == &"building.stone_wall", 60.0),
		"wooden wall upgrades to stone wall"
	)
	assert_false(wall.is_upgrading())
	assert_eq(wall.get_definition().building_id, &"building.stone_wall")
	assert_eq(world.can_build_building(PLAYER, &"building.reinforced_wall", false), {
		"ok": false, "reason": &"not_buildable", "missing_prerequisites": [],
	})
	_top_up(world)
	assert_eq(world.can_upgrade_building(PLAYER, wall.entity_id), {"ok": false, "reason": &"age_locked"})
	assert_eq(world.request_upgrade_building(PLAYER, wall.entity_id), {"ok": false, "reason": &"age_locked"})
	assert_false(wall.is_upgrading(), "age-locked upgrade keeps stone wall")
	_force_advance_age(world, PLAYER, 3)
	assert_eq(world.get_current_age(PLAYER), &"age.castle")
	_top_up(world)
	assert_eq(world.can_upgrade_building(PLAYER, wall.entity_id), {"ok": true, "reason": &"ok"})
	assert_eq(world.request_upgrade_building(PLAYER, wall.entity_id), {"ok": true, "reason": &"ok"})
	assert_true(
		_advance_until(world, func() -> bool: return wall.get_definition().building_id == &"building.reinforced_wall", 60.0),
		"stone wall upgrades to reinforced wall"
	)
	assert_eq(wall.get_definition().building_id, &"building.reinforced_wall")


func test_building_role_summaries_are_non_empty_unique_and_unknown_empty() -> void:
	var world: SkirmishWorld = await _create_world()
	var ids: Array[StringName] = world.get_buildable_building_ids()
	for upgrade_only: StringName in UPGRADE_ONLY_IDS:
		ids.append(upgrade_only)
	assert_eq(ids.size(), 35, "every authored building definition covered")
	var seen: Dictionary = {}
	for building_id: StringName in ids:
		var summary: String = world.get_building_role_summary(building_id)
		var trimmed: String = summary.strip_edges()
		assert_false(trimmed.is_empty(), "%s has a non-empty role summary" % String(building_id))
		var key: String = trimmed.to_lower()
		assert_false(seen.has(key), "%s role summary is unique" % String(building_id))
		seen[key] = true
	assert_eq(world.get_building_role_summary(&"building.unknown"), "", "unknown building has empty role summary")


func test_fresh_world_offer_matrix_matches_prerequisite_graph() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world, PLAYER)
	assert_not_null(camp, "starter campfire exists")
	if camp == null:
		return
	assert_true(camp.is_constructed(), "starter campfire counts as completed")
	var unlocked_offers: int = 0
	var blocked_offers: int = 0
	var free_spot: Vector3 = _find_free_spot(world, PLAYER, camp.global_position)
	assert_true(is_finite(free_spot.x), "a free spot exists near the campfire")
	for building_id: StringName in world.get_buildable_building_ids_for_player(PLAYER):
		var definition: BuildingDefinition = world.get_building_definition(building_id)
		assert_not_null(definition, "%s definition exists" % String(building_id))
		if definition == null:
			continue
		var lock_check: Dictionary = world.can_build_building(PLAYER, building_id, false)
		if not world.is_building_unlocked(PLAYER, building_id):
			assert_false(bool(lock_check["ok"]), "%s locked offer rejected" % String(building_id))
			assert_true(
				lock_check["reason"] == &"age_locked" or lock_check["reason"] == &"nation_locked",
				"%s lock reason before prerequisites: %s" % [String(building_id), str(lock_check["reason"])]
			)
			assert_true((lock_check["missing_prerequisites"] as Array).is_empty(), "locked offers carry empty missing list")
			continue
		unlocked_offers += 1
		var prerequisites: Array[StringName] = world.get_building_prerequisites(building_id)
		var missing: Array[StringName] = world.get_missing_prerequisites(PLAYER, building_id)
		if building_id == &"building.town_center":
			assert_true(prerequisites.is_empty(), "town center is the prerequisite root")
			assert_true(missing.is_empty(), "town center has no missing prerequisites")
			var camp_spot: Vector3 = _find_open_position(world, PLAYER, building_id, camp.global_position)
			assert_true(is_finite(camp_spot.x), "town center spot available")
			assert_eq(world.can_place_building(PLAYER, building_id, camp_spot, false), {
				"ok": true, "reason": &"ok", "missing_prerequisites": [],
			}, "root town center placeable without prerequisite blocks")
			continue
		assert_false(prerequisites.is_empty(), "%s non-root has authored prerequisites" % String(building_id))
		# Fresh world owns only the starter campfire, so every other authored
		# prerequisite is missing while campfire prerequisites are satisfied.
		var expected_missing: Array[StringName] = []
		for prerequisite_id: StringName in prerequisites:
			if prerequisite_id != &"building.town_center":
				expected_missing.append(prerequisite_id)
		assert_eq(missing, expected_missing, "%s fresh missing list" % String(building_id))
		assert_eq(world.has_building_prerequisites(PLAYER, building_id), missing.is_empty(), "%s has_building_prerequisites" % String(building_id))
		if missing.is_empty():
			assert_eq(prerequisites, [&"building.town_center"] as Array[StringName], "%s satisfied via starter town center only" % String(building_id))
			var spot: Vector3 = _find_open_position(world, PLAYER, building_id, camp.global_position)
			assert_true(is_finite(spot.x), "%s spot available" % String(building_id))
			assert_eq(world.can_place_building(PLAYER, building_id, spot, false), {
				"ok": true, "reason": &"ok", "missing_prerequisites": [],
			}, "%s placeable after starter town center" % String(building_id))
		else:
			blocked_offers += 1
			assert_eq(world.can_build_building(PLAYER, building_id, false), {
				"ok": false, "reason": &"missing_prerequisite", "missing_prerequisites": missing,
			}, "%s blocked by missing prerequisites" % String(building_id))
			assert_eq(world.can_place_building(PLAYER, building_id, free_spot, false), {
				"ok": false, "reason": &"missing_prerequisite", "missing_prerequisites": missing,
			}, "%s placement reports missing prerequisites" % String(building_id))
	assert_true(unlocked_offers > 0, "fresh world has unlocked build offers")
	assert_true(blocked_offers > 0, "fresh world has offers blocked by missing prerequisites")
	assert_eq(world.get_missing_prerequisites(PLAYER, &"building.archery_range"), [&"building.barracks"])
	assert_eq(world.get_missing_prerequisites(PLAYER, &"building.stable"), [&"building.barracks"])
	assert_eq(world.get_missing_prerequisites(PLAYER, &"building.workshop"), [&"building.resource_camp", &"building.barracks"])
	assert_eq(world.get_missing_prerequisites(PLAYER, &"building.blacksmith"), [&"building.resource_camp"])
	assert_true(world.get_missing_prerequisites(PLAYER, &"building.barracks").is_empty(), "barracks only needs starter campfire")
	assert_true(world.get_missing_prerequisites(PLAYER, &"building.field").is_empty(), "field only needs starter campfire")
