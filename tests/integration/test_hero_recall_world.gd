extends "res://tests/framework/test_case.gd"
## Integration tests for paid Town Center hero recall in SkirmishWorld:
## fallen tracking, validation reasons, atomic deduction, spawn placement,
## single-recall guard and legacy/disabled behaviour.

const PLAYER: int = 1
const ENEMY: int = 2
const HEROES_ON: Dictionary = {"heroes_enabled": true}
const NATIONS: Dictionary = {PLAYER: &"nation.ironvale", ENEMY: &"nation.aurelith"}


func before_each() -> void:
	EventBus.reset()


func after_each() -> void:
	EventBus.reset()


func _make_map() -> TestValleyMap:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	return map


func _create_world(
	options: Dictionary = HEROES_ON, start: bool = true, use_roster: bool = false
) -> SkirmishWorld:
	var map: TestValleyMap = await _make_map()
	var world := SkirmishWorld.new()
	world.name = "TestHeroRecallWorld"
	add_root_node(world)
	var roster: MatchRoster = null
	if use_roster:
		roster = MatchRoster.create_default(2, &"duel", 101, &"ffa")
	world.configure(map, NATIONS, options, roster)
	world.set_ai_enabled(false)
	if start:
		world.start_match()
	world.set_physics_process(false)
	return world


func _advance(world: SkirmishWorld, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice


func _find_completed_town_center(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			if building.is_constructed():
				return building
	return null


func _inventory(world: SkirmishWorld, player_id: int) -> ResourceInventory:
	var economies: Dictionary = world.get("_economies") as Dictionary
	return economies.get(player_id) as ResourceInventory


func _kill_hero(world: SkirmishWorld) -> SkirmishUnitEntity:
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	if hero != null:
		world._apply_damage_to_entity(hero, 100000.0)
	return hero


func test_death_marks_fallen_and_blocks_free_timer_respawn() -> void:
	var world: SkirmishWorld = await _create_world()
	var feedback_messages: Array[String] = []
	world.feedback.connect(func(_pid: int, message: String, _is_error: bool) -> void:
		feedback_messages.append(message)
	)
	assert_false(world.has_fallen_hero(PLAYER), "alive hero is not fallen")
	assert_eq(world.get_fallen_hero_id(PLAYER), &"", "no fallen id while hero is alive")
	assert_eq(world.can_recall_hero(PLAYER).get("reason"), &"hero_alive")
	_kill_hero(world)
	assert_true(world.has_fallen_hero(PLAYER))
	assert_eq(world.get_fallen_hero_id(PLAYER), &"hero.ironvale_warden")
	assert_almost_eq(world.get_hero_respawn_remaining(PLAYER), 0.0, 0.0001)
	assert_true(feedback_messages.has("Ironvale Warden has fallen — recall at the Town Center."),
		"owner receives fallen feedback: %s" % str(feedback_messages))
	var spawn_count: int = 0
	world.hero_spawned.connect(func(_pid: int, _unit: SkirmishUnitEntity) -> void: spawn_count += 1)
	_advance(world, SkirmishHeroRules.HERO_RESPAWN_SECONDS + 5.0)
	assert_null(world.get_hero_unit(PLAYER), "old auto-respawn timer no longer revives the hero")
	assert_eq(spawn_count, 0, "no hero_spawned without recall")
	assert_true(world.has_fallen_hero(PLAYER))


func test_recall_requires_completed_town_center() -> void:
	# Roster world: losing the Town Center does not end the legacy duel instantly,
	# so the recall gate (not match_over) is exercised.
	var world: SkirmishWorld = await _create_world(HEROES_ON, true, true)
	_kill_hero(world)
	var town_center: BuildingEntity = _find_completed_town_center(world, PLAYER)
	assert_not_null(town_center)
	if town_center == null:
		return
	town_center.get_state().apply_damage(99999.0)
	var check: Dictionary = world.can_recall_hero(PLAYER)
	assert_false(bool(check.get("ok", true)))
	assert_eq(check.get("reason"), &"town_center_required")
	assert_eq(int(check.get("town_center_id", -1)), 0)
	assert_eq(check.get("hero_id"), &"hero.ironvale_warden")
	assert_eq(check.get("hero_name"), "Ironvale Warden")
	var result: Dictionary = world.request_recall_hero(PLAYER)
	assert_false(bool(result.get("ok", true)))
	assert_eq(result.get("reason"), &"town_center_required")
	assert_eq(int(result.get("entity_id", -1)), 0)
	assert_eq(result.get("deducted"), {})
	assert_null(world.get_hero_unit(PLAYER))
	# An under-construction Town Center site does not count either.
	var site_pos: Vector3 = town_center.global_position + Vector3(9.0, 0.0, 0.0)
	var site: BuildingEntity = world._spawn_building(PLAYER, &"building.town_center", site_pos, false)
	assert_not_null(site)
	if site == null:
		return
	assert_eq(world.can_recall_hero(PLAYER).get("reason"), &"town_center_required",
		"construction site is not a completed Town Center")
	site.advance_construction(1.0)
	assert_true(site.is_constructed())
	var ready_check: Dictionary = world.can_recall_hero(PLAYER)
	assert_eq(int(ready_check.get("town_center_id", 0)), site.entity_id,
		"completed replacement Town Center is reported")
	assert_eq(ready_check.get("reason"), &"not_enough_resources")


func test_recall_call_requires_resources_without_partial_deduction() -> void:
	var world: SkirmishWorld = await _create_world()
	_kill_hero(world)
	var inventory: ResourceInventory = _inventory(world, PLAYER)
	assert_not_null(inventory)
	if inventory == null:
		return
	var cost: Dictionary = world.get_hero_recall_cost(PLAYER)
	assert_eq(cost, {"gold": 150, "food": 100}, "data-driven recall cost")
	# Drain all gold, keep food: only the gold shortfall is reported.
	inventory.spend({"gold": inventory.get_amount(ResourceInventory.GOLD)})
	var before_gold: int = inventory.get_amount(ResourceInventory.GOLD)
	var before_food: int = inventory.get_amount(ResourceInventory.FOOD)
	var check: Dictionary = world.can_recall_hero(PLAYER)
	assert_false(bool(check.get("ok", true)))
	assert_eq(check.get("reason"), &"not_enough_resources")
	assert_eq(check.get("missing"), {"gold": 150})
	var gold_before_short: int = before_gold
	inventory.add(ResourceInventory.GOLD, 50)
	var before_result: Dictionary = world.request_recall_hero(PLAYER)
	assert_false(bool(before_result.get("ok", true)))
	assert_eq(before_result.get("reason"), &"not_enough_resources")
	assert_eq(before_result.get("deducted"), {})
	assert_eq(inventory.get_amount(ResourceInventory.GOLD), gold_before_short + 50,
		"failed recall deducts nothing")
	assert_eq(inventory.get_amount(ResourceInventory.FOOD), before_food)
	assert_null(world.get_hero_unit(PLAYER))
	assert_true(world.has_fallen_hero(PLAYER), "still fallen after failed recall")


func test_paid_recall_deducts_once_spawns_beside_town_center_and_repeats_guard() -> void:
	var world: SkirmishWorld = await _create_world()
	var spawn_events: Array[int] = []
	world.hero_spawned.connect(func(player_id: int, _unit: SkirmishUnitEntity) -> void:
		spawn_events.append(player_id)
	)
	var feedback_messages: Array[String] = []
	world.feedback.connect(func(_pid: int, message: String, _is_error: bool) -> void:
		feedback_messages.append(message)
	)
	var hero_before: SkirmishUnitEntity = _kill_hero(world)
	var old_entity_id: int = hero_before.entity_id if hero_before != null else 0
	var inventory: ResourceInventory = _inventory(world, PLAYER)
	var town_center: BuildingEntity = _find_completed_town_center(world, PLAYER)
	assert_not_null(inventory)
	assert_not_null(town_center)
	if inventory == null or town_center == null:
		return
	inventory.add(ResourceInventory.GOLD, 150)
	var gold_before: int = inventory.get_amount(ResourceInventory.GOLD)
	var food_before: int = inventory.get_amount(ResourceInventory.FOOD)
	var check: Dictionary = world.can_recall_hero(PLAYER)
	assert_true(bool(check.get("ok", false)), "recall is available: %s" % var_to_str(check))
	assert_eq(check.get("reason"), &"")
	assert_eq(int(check.get("town_center_id", 0)), town_center.entity_id)
	var result: Dictionary = world.request_recall_hero(PLAYER)
	assert_true(bool(result.get("ok", false)), "paid recall succeeds: %s" % var_to_str(result))
	assert_eq(result.get("reason"), &"")
	assert_eq(result.get("deducted"), {"gold": 150, "food": 100})
	assert_eq(inventory.get_amount(ResourceInventory.GOLD), gold_before - 150)
	assert_eq(inventory.get_amount(ResourceInventory.FOOD), food_before - 100)
	var returned: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(returned, "hero spawned at the Town Center")
	if returned == null:
		return
	assert_eq(int(result.get("entity_id", 0)), returned.entity_id)
	assert_true(returned.entity_id != old_entity_id, "recalled hero is a fresh entity")
	assert_true(returned.is_alive())
	assert_almost_eq(returned.get_health(), returned.get_max_health(), 0.001, "full health")
	assert_eq(spawn_events.count(PLAYER), 1, "recall emits hero_spawned")
	assert_false(world.has_fallen_hero(PLAYER))
	assert_eq(world.get_fallen_hero_id(PLAYER), &"")
	assert_true(feedback_messages.has("Ironvale Warden recalled at the Town Center."),
		"recall feedback emitted: %s" % str(feedback_messages))
	# Spawn is beside the Town Center, outside its footprint and inside bounds.
	var tc_pos: Vector3 = town_center.global_position
	var hero_pos: Vector3 = returned.global_position
	var planar_distance: float = Vector2(hero_pos.x - tc_pos.x, hero_pos.z - tc_pos.z).length()
	assert_greater(planar_distance, town_center.get_footprint_radius(), "outside Town Center footprint")
	assert_true(planar_distance < town_center.get_footprint_radius() + 12.0, "near the Town Center")
	assert_true(world.get_bounds().grow(0.05).has_point(Vector2(hero_pos.x, hero_pos.z)),
		"recall spot stays inside map bounds")
	assert_false(world.is_water_position(hero_pos.x, hero_pos.z, 0.0), "recall spot is walkable land")
	# Second call is rejected as hero_alive and deducts nothing.
	var gold_after: int = inventory.get_amount(ResourceInventory.GOLD)
	var food_after: int = inventory.get_amount(ResourceInventory.FOOD)
	var repeat: Dictionary = world.request_recall_hero(PLAYER)
	assert_false(bool(repeat.get("ok", true)))
	assert_eq(repeat.get("reason"), &"hero_alive")
	assert_eq(repeat.get("deducted"), {})
	assert_eq(inventory.get_amount(ResourceInventory.GOLD), gold_after)
	assert_eq(inventory.get_amount(ResourceInventory.FOOD), food_after)
	assert_eq(world.get_units(PLAYER).filter(func(unit: SkirmishUnitEntity) -> bool:
		return world.is_hero_unit(unit)).size(), 1, "exactly one hero remains")


func test_recall_rejected_when_match_over_or_player_eliminated() -> void:
	var world: SkirmishWorld = await _create_world()
	_kill_hero(world)
	var inventory: ResourceInventory = _inventory(world, PLAYER)
	if inventory != null:
		inventory.add(ResourceInventory.GOLD, 150)
	var eliminated_players: Dictionary = world.get("_eliminated_players") as Dictionary
	eliminated_players[PLAYER] = true
	var eliminated_check: Dictionary = world.can_recall_hero(PLAYER)
	assert_false(bool(eliminated_check.get("ok", true)))
	assert_eq(eliminated_check.get("reason"), &"eliminated")
	assert_false(world.has_fallen_hero(PLAYER), "eliminated player has no recallable hero")
	eliminated_players.erase(PLAYER)
	assert_true(world.has_fallen_hero(PLAYER))
	world._end_match(ENEMY)
	var over_check: Dictionary = world.can_recall_hero(PLAYER)
	assert_false(bool(over_check.get("ok", true)))
	assert_eq(over_check.get("reason"), &"match_over")
	assert_false(world.has_fallen_hero(PLAYER), "match over hides the recall notice")
	var result: Dictionary = world.request_recall_hero(PLAYER)
	assert_false(bool(result.get("ok", true)))
	assert_eq(result.get("reason"), &"match_over")
	assert_null(world.get_hero_unit(PLAYER))


func test_recall_api_safe_when_heroes_disabled() -> void:
	var world: SkirmishWorld = await _create_world({})
	assert_false(world.is_heroes_enabled())
	assert_false(world.has_fallen_hero(PLAYER))
	assert_eq(world.get_fallen_hero_id(PLAYER), &"")
	assert_almost_eq(world.get_hero_respawn_remaining(PLAYER), 0.0, 0.0001)
	var check: Dictionary = world.can_recall_hero(PLAYER)
	assert_false(bool(check.get("ok", true)))
	assert_eq(check.get("reason"), &"heroes_disabled")
	assert_true(check.has("cost") and check.has("missing") and check.has("hero_id")
		and check.has("hero_name") and check.has("town_center_id"),
		"failure shape carries the full contract keys")
	var result: Dictionary = world.request_recall_hero(PLAYER)
	assert_false(bool(result.get("ok", true)))
	assert_eq(result.get("reason"), &"heroes_disabled")
	assert_eq(int(result.get("entity_id", -1)), 0)
	assert_eq(result.get("deducted"), {})
