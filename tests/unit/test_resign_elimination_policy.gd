extends "res://tests/framework/test_case.gd"
## Server-authoritative resignation policy: FFA resign eliminates only the
## resigning seat and keeps the match running; 2v2 continues while a teammate
## owns entities. Match ends only when one living team remains, with reason
## `resign`. Also verifies Iron/Mana gather age gating on the live world.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"


func _make_world(roster: MatchRoster = null, starting_age_id: String = "age.outpost") -> SkirmishWorld:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	assert_not_null(scene, "test valley scene loads")
	if scene == null:
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "ResignPolicyWorld"
	add_root_node(world)
	world.configure(map, {}, {
		"auto_attack_enabled": false, "fog_of_war_enabled": false,
		"heroes_enabled": false, "territory_enabled": false,
		"starting_age_id": starting_age_id,
	}, roster)
	world.set_physics_process(false)
	world.set_ai_enabled(false)
	world.start_match()
	return world


func _find_open_spot(world: SkirmishWorld, clearance: float = 3.0) -> Vector3:
	for ring: int in range(0, 40):
		var radius: float = float(ring) * 1.5
		for step: int in range(0, 32):
			var angle: float = TAU * float(step) / 32.0
			var x: float = cos(angle) * radius
			var z: float = sin(angle) * radius
			if not world.get_bounds().grow(-(clearance + 2.0)).has_point(Vector2(x, z)):
				continue
			if world.is_position_blocked_for_unit(x, z, clearance, &"land"):
				continue
			if not world._is_resource_position_dry(x, z):
				continue
			return Vector3(x, world.get_land_ground_y(x, z), z)
	return Vector3.INF


func test_ffa_resign_eliminates_one_player_and_continues() -> void:
	var roster: MatchRoster = MatchRoster.create_default(4, &"four", 4242, MatchRoster.TEAM_MODE_FFA)
	var world: SkirmishWorld = await _make_world(roster)
	if world == null:
		return
	var eliminated_ids: Array[int] = []
	world.player_eliminated.connect(func(player_id: int) -> void: eliminated_ids.append(player_id))
	assert_true(world.request_resign(1), "FFA resign accepted")
	assert_false(world.is_match_over(), "FFA match continues after one resign")
	assert_true(world.is_player_eliminated(1), "resigner eliminated")
	assert_eq(world.get_units(1).size(), 0, "resigner units removed")
	assert_eq(world.get_buildings(1).size(), 0, "resigner buildings removed")
	assert_eq(eliminated_ids, [1] as Array[int], "player_eliminated emitted once")
	assert_false(world.request_resign(1), "duplicate resign rejected")
	assert_true(world.request_resign(2), "second FFA resign accepted")
	assert_false(world.is_match_over(), "two opponents still remain")
	assert_true(world.request_resign(3), "third FFA resign accepted")
	assert_true(world.is_match_over(), "last remaining player wins")
	var result: Dictionary = world.get_match_result()
	assert_eq(result.get("winner_player_id"), 4, "survivor player 4 wins")
	assert_eq(result.get("reason"), SkirmishWorld.MATCH_REASON_RESIGN, "reason resign")


func test_two_v_two_resign_keeps_teammate_until_team_eliminated() -> void:
	var roster: MatchRoster = MatchRoster.create_default(4, &"four", 4242, MatchRoster.TEAM_MODE_TWO)
	var world: SkirmishWorld = await _make_world(roster)
	if world == null:
		return
	var team_player1: int = world.get_player_team(1)
	var teammate_id: int = 0
	var opponent_team: int = 0
	var opponent_id: int = 0
	for player_id: int in [2, 3, 4]:
		if world.get_player_team(player_id) == team_player1:
			teammate_id = player_id
		else:
			opponent_team = world.get_player_team(player_id)
			if opponent_id == 0:
				opponent_id = player_id
	assert_true(teammate_id > 0, "player 1 has a teammate in two_teams")
	assert_true(opponent_team > 0 and opponent_team != team_player1, "opposing team exists")
	assert_true(world.request_resign(1), "player 1 resigns")
	assert_false(world.is_match_over(), "teammate keeps team alive")
	assert_true(world.is_player_eliminated(1), "only resigner eliminated")
	assert_true(
		world.get_units(teammate_id).size() > 0 or world.get_buildings(teammate_id).size() > 0,
		"teammate assets remain"
	)
	assert_true(world.request_resign(teammate_id), "teammate resigns too")
	assert_true(world.is_match_over(), "team eliminated, match ends")
	var result: Dictionary = world.get_match_result()
	assert_eq(result.get("reason"), SkirmishWorld.MATCH_REASON_RESIGN, "team resignation reason")
	var winner_id: int = int(result.get("winner_player_id", 0))
	assert_eq(world.get_player_team(winner_id), opponent_team, "opposing team wins")


func test_gather_request_blocks_iron_and_mana_until_age_unlocked() -> void:
	var world: SkirmishWorld = await _make_world(null, "age.outpost")
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 2.0)
	assert_true(spot.is_finite(), "open spot found")
	if not spot.is_finite():
		return
	var worker: SkirmishUnitEntity = world._spawn_unit(1, &"unit.worker", spot)
	var iron: ResourceNodeEntity = world._spawn_resource_node(&"iron", 300, Vector2(spot.x + 2.0, spot.z))
	var mana: ResourceNodeEntity = world._spawn_resource_node(&"mana", 300, Vector2(spot.x - 2.0, spot.z))
	var stone: ResourceNodeEntity = world._spawn_resource_node(&"stone", 300, Vector2(spot.x, spot.z + 2.0))
	assert_not_null(worker, "worker spawned")
	assert_not_null(iron, "iron spawned")
	assert_not_null(mana, "mana spawned")
	assert_not_null(stone, "stone spawned")
	if worker == null or iron == null or mana == null or stone == null:
		return
	assert_false(
		world.request_gather(1, [worker.entity_id] as Array[int], iron.entity_id),
		"Iron locked in Outpost"
	)
	assert_false(
		world.request_gather(1, [worker.entity_id] as Array[int], mana.entity_id),
		"Mana locked in Outpost"
	)
	assert_true(
		world.request_gather(1, [worker.entity_id] as Array[int], stone.entity_id),
		"Stone gather accepted in Outpost"
	)


func test_gather_request_allows_iron_in_feudal_and_mana_in_castle() -> void:
	var feudal_world: SkirmishWorld = await _make_world(null, "age.feudal")
	if feudal_world != null:
		var iron_node: ResourceNodeEntity = feudal_world._spawn_resource_node(&"iron", 300, Vector2.ZERO)
		var spot_f: Vector3 = _find_open_spot(feudal_world, 2.0)
		var worker_f: SkirmishUnitEntity = feudal_world._spawn_unit(1, &"unit.worker", spot_f)
		if iron_node != null and worker_f != null:
			assert_true(
				feudal_world.request_gather(1, [worker_f.entity_id] as Array[int], iron_node.entity_id),
				"iron accepted in Feudal"
			)
	var castle_world: SkirmishWorld = await _make_world(null, "age.castle")
	if castle_world != null:
		var mana_node: ResourceNodeEntity = castle_world._spawn_resource_node(&"mana", 300, Vector2.ZERO)
		var spot_c: Vector3 = _find_open_spot(castle_world, 2.0)
		var worker_c: SkirmishUnitEntity = castle_world._spawn_unit(1, &"unit.worker", spot_c)
		if mana_node != null and worker_c != null:
			assert_true(
				castle_world.request_gather(1, [worker_c.entity_id] as Array[int], mana_node.entity_id),
				"mana accepted in Castle"
			)
