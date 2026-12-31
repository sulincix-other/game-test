extends "res://tests/framework/test_case.gd"
## AI seats do not get fog grids or fog-limited queries: only human seats own
## FogGrid viewer state; AI players always see/explore every position.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"


func _make_fog_world(roster: MatchRoster) -> Dictionary:
	var packed: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var map: TestValleyMap = packed.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "AiFogViewerWorld"
	add_root_node(world)
	world.configure(map, {}, {
		"auto_attack_enabled": false, "fog_of_war_enabled": true,
		"heroes_enabled": false, "territory_enabled": false,
	}, roster)
	world.set_physics_process(false)
	world.set_ai_enabled(false)
	world.start_match()
	return {"world": world, "map": map}


func test_fog_grids_only_exist_for_human_seats_and_ai_queries_always_visible() -> void:
	var roster: MatchRoster = MatchRoster.create_default(4, &"four", 4242, MatchRoster.TEAM_MODE_FFA)
	var context: Dictionary = await _make_fog_world(roster)
	var world: SkirmishWorld = context["world"] as SkirmishWorld
	var map: TestValleyMap = context["map"] as TestValleyMap
	assert_eq(world.get_fog_viewer_ids(), [1] as Array[int], "human seat 1 is the only fog viewer")
	var service: VisibilityService = world.get_visibility_service()
	assert_eq(service._viewer_ids, [1] as Array[int], "visibility service configures human viewers only")
	assert_not_null(service.get_grid(1), "human viewer grid exists")
	var far := Vector3(1000.0, 0.0, 1000.0)
	assert_false(world.is_position_visible_to(1, far), "human viewer remains fog-limited")
	for ai_id: int in [2, 3, 4]:
		assert_null(service.get_grid(ai_id), "no fog grid for AI seat %d" % ai_id)
		assert_true(world.is_position_visible_to(ai_id, far), "AI seat %d position query bypasses fog" % ai_id)
		assert_true(world.is_position_explored_to(ai_id, far), "AI seat %d explored query bypasses fog" % ai_id)
		assert_eq(
			world.get_fog_state_at(ai_id, far), FogGrid.STATE_VISIBLE,
			"AI seat %d fog state is visible" % ai_id
		)
	var enemy_unit: Node3D = null
	for unit: SkirmishUnitEntity in world.get_units(2):
		if unit != null and unit.is_alive():
			enemy_unit = unit
			break
	assert_not_null(enemy_unit, "AI 2 has a unit")
	if enemy_unit != null:
		assert_true(world.is_entity_visible_to(2, enemy_unit), "AI sees its own unit without fog lookup")
		assert_true(world.is_entity_visible_to(3, enemy_unit), "AI sees enemy unit without fog lookup")
	var taken_over: MatchRoster = roster.duplicate_roster()
	assert_true(taken_over.set_all_ai_mode(true), "roster moves to all-AI takeover")
	world.set_roster(taken_over)
	assert_eq(world.get_fog_viewer_ids(), [] as Array[int], "AI takeover removes human fog viewers")
	assert_null(service.get_grid(1), "human fog grid dropped after AI takeover")
	assert_true(world.is_position_visible_to(1, far), "takeover AI seat bypasses fog")
	world.queue_free()
	map.queue_free()
	await get_scene_tree().process_frame


func test_viewer_set_update_drops_removed_grid_and_keeps_existing() -> void:
	var service := VisibilityService.new()
	service.configure(Rect2(-20.0, -20.0, 40.0, 40.0), true, false, 2.0, [1, 2] as Array[int], true)
	var human_grid: FogGrid = service.get_grid(1)
	assert_not_null(human_grid, "viewer 1 grid created")
	assert_not_null(service.get_grid(2), "viewer 2 grid created")
	service.set_viewer_ids([1] as Array[int])
	assert_eq(service._viewer_ids, [1] as Array[int], "viewer list updated")
	assert_true(service.get_grid(1) == human_grid, "retained viewer keeps its explored grid")
	assert_null(service.get_grid(2), "removed AI viewer grid freed")


func test_all_ai_roster_configures_zero_fog_viewers_even_if_fog_option_on() -> void:
	var roster: MatchRoster = MatchRoster.create_ai_spectator(4, &"four", 4242, MatchRoster.TEAM_MODE_FFA)
	var context: Dictionary = await _make_fog_world(roster)
	var world: SkirmishWorld = context["world"] as SkirmishWorld
	var map: TestValleyMap = context["map"] as TestValleyMap
	assert_eq(world.get_fog_viewer_ids(), [] as Array[int], "all-AI roster has no fog viewers")
	var service: VisibilityService = world.get_visibility_service()
	assert_true(service._viewer_ids.is_empty(), "visibility service keeps zero viewer grids")
	for player_id: int in [1, 2, 3, 4]:
		assert_null(service.get_grid(player_id), "no fog grid for all-AI seat %d" % player_id)
		assert_true(
			world.is_position_visible_to(player_id, Vector3(1000.0, 0.0, 1000.0)),
			"all-AI seat %d position visibility is free" % player_id
		)
	world.queue_free()
	map.queue_free()
	await get_scene_tree().process_frame
