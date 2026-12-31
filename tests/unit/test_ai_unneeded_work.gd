extends "res://tests/framework/test_case.gd"
## AI hot-path guardrails: cached roster/AI masks, cached hostility lists,
## lazy hostile snapshots (own-only planner stages never copy enemy lists) and
## idle-tick route-gate state.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const OrderGateScript = preload("res://scripts/ai/ai_order_gate.gd")


func _make_world(roster: MatchRoster = null) -> Dictionary:
	var packed: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var map: TestValleyMap = packed.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "AiUnneededWorkWorld"
	add_root_node(world)
	world.configure(map, {}, {
		"auto_attack_enabled": false, "fog_of_war_enabled": false,
		"heroes_enabled": false, "territory_enabled": false,
	}, roster)
	world.set_physics_process(false)
	world.set_ai_enabled(false)
	world.start_match()
	return {"world": world, "map": map}


func test_world_ai_mask_and_hostility_lists_cache_until_roster_changes() -> void:
	var roster: MatchRoster = MatchRoster.create_default(4, &"four", 4242, MatchRoster.TEAM_MODE_FFA)
	var context: Dictionary = await _make_world(roster)
	var world: SkirmishWorld = context["world"] as SkirmishWorld
	var map: TestValleyMap = context["map"] as TestValleyMap
	assert_false(world.is_ai_player(1), "human seat is not AI")
	for ai_id: int in [2, 3, 4]:
		assert_true(world.is_ai_player(ai_id), "AI seat %d is AI" % ai_id)
	var hostiles_first: Array[int] = world.get_hostile_player_ids(1)
	assert_eq(hostiles_first, [2, 3, 4] as Array[int], "hostile ids sorted")
	assert_true(is_same(world.get_hostile_player_ids(1), hostiles_first), "hostile id list cached")
	var allies: Array[int] = world.get_allied_player_ids(1)
	assert_eq(allies, [] as Array[int], "FFA human has no allies")
	assert_true(is_same(world.get_allied_player_ids(1), allies), "allied id list cached")
	var taken_over: MatchRoster = roster.duplicate_roster()
	assert_true(taken_over.set_all_ai_mode(true), "roster moves to all-AI takeover")
	world.set_roster(taken_over)
	assert_true(world.is_ai_player(1), "AI mask refreshed on roster change")
	assert_eq(world.get_hostile_player_ids(1), [2, 3, 4] as Array[int], "hostility list rebuilt after roster change")
	assert_false(is_same(world.get_hostile_player_ids(1), hostiles_first), "roster change rebuilds cached list")
	world.queue_free()
	map.queue_free()
	await get_scene_tree().process_frame


func test_ai_query_cache_loads_hostiles_lazily_and_keeps_idle_invalidate_cheap() -> void:
	var roster: MatchRoster = MatchRoster.create_default(4, &"four", 4242, MatchRoster.TEAM_MODE_FFA)
	var context: Dictionary = await _make_world(roster)
	var world: SkirmishWorld = context["world"] as SkirmishWorld
	var map: TestValleyMap = context["map"] as TestValleyMap
	var controller: SkirmishAiController = world.get_ai_controller(2)
	assert_not_null(controller, "AI 2 controller exists")
	if controller != null:
		controller._invalidate_world_cache()
		var own_units: Array[SkirmishUnitEntity] = controller._own_units()
		assert_true(own_units.size() > 0, "own unit snapshot built")
		assert_true(controller._cached_hostile_units.is_empty(), "own query does not copy hostile units")
		assert_true(controller._cached_hostile_buildings.is_empty(), "own query does not copy hostile buildings")
		assert_false(controller._cached_hostile_ids_loaded, "hostile id list stays lazy")
		var hostiles: Array[int] = controller._hostile_player_ids()
		assert_eq(hostiles, [1, 3, 4] as Array[int], "hostile ids loaded on demand")
		assert_true(controller._cached_hostile_ids_loaded, "hostile ids marked loaded")
		var enemy_units: Array[SkirmishUnitEntity] = controller._hostile_units(1)
		assert_true(enemy_units.size() > 0, "hostile unit snapshot loaded on demand")
		assert_true(controller._cached_hostile_units.has(1), "hostile unit snapshot cached")
		assert_true(controller._hostile_buildings(1).size() > 0, "hostile building snapshot loaded on demand")
		controller._invalidate_world_cache()
		assert_false(controller._world_cache_valid, "invalidation only marks snapshot stale")
		assert_true(controller._cached_own_units.size() > 0, "idle invalidation does not clear arrays")
		var gate: OrderGateScript = controller._order_gate()
		gate.reset()
		var tick_before: int = gate._tick
		gate.note_idle_tick()
		assert_eq(gate._tick, tick_before + 1, "idle tick advances route stride")
		assert_eq(gate.routes_this_tick, 0, "idle tick routes reset")
		assert_false(gate._budget_active, "idle tick keeps budget window closed")
	world.queue_free()
	map.queue_free()
	await get_scene_tree().process_frame
