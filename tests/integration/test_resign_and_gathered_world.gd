extends "res://tests/framework/test_case.gd"
## Integration tests for the authoritative resign/surrender hook and the
## cumulative match resources-gathered stats, including real-match HUD wiring.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const MATCH_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1
const ENEMY: int = 2
const STEP: float = 0.1
const GATHER_KEYS: Array[String] = ["wood", "stone", "gold", "food", "iron", "mana"]


func _spawn_map() -> TestValleyMap:
	var map_scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	if map_scene == null:
		return null
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	return map


func _spawn_map_for(seed_value: int, size_id: StringName, count: int) -> TestValleyMap:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return null
	var definition: MapDefinition = MapGenerator.generate_for_match(seed_value, size_id, count)
	map.rebuild_for_definition(definition)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	return map


func _create_world(
	map: TestValleyMap,
	options: Dictionary = {},
	roster: MatchRoster = null
) -> SkirmishWorld:
	var world := SkirmishWorld.new()
	world.name = "ResignGatheredWorld"
	add_root_node(world)
	world.configure(map, {}, options, roster)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _advance(world: SkirmishWorld, seconds: float, step: float = STEP) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice


func _eliminate_player(world: SkirmishWorld, player_id: int) -> void:
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit != null and is_instance_valid(unit) and unit.is_alive():
			unit.get_state().apply_damage(99999.0)
	for building: BuildingEntity in world.get_buildings(player_id):
		if building != null and is_instance_valid(building) and building.is_alive():
			building.get_state().apply_damage(99999.0)


func _find_open_spot(world: SkirmishWorld, near: Vector3, step: float = 2.0) -> Vector3:
	for ring: int in range(1, 24):
		for slot: int in range(12):
			var angle: float = TAU * float(slot) / 12.0
			var radius: float = step * float(ring)
			var x: float = near.x + cos(angle) * radius
			var z: float = near.z + sin(angle) * radius
			if not world.get_bounds().has_point(Vector2(x, z)):
				continue
			if world.is_position_blocked_for_unit(x, z, 1.4, &"land"):
				continue
			var blocked: bool = false
			for player_id: int in world.get_active_player_ids():
				if blocked:
					break
				for building: BuildingEntity in world.get_buildings(player_id):
					if FootprintCollision.circle_overlap(
						world.get_building_obb(building), Vector2(x, z), 1.2, 0.4
					):
						blocked = true
						break
			if not blocked:
				return Vector3(x, 0.0, z)
	return Vector3.INF


func _workers(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit != null and unit.is_alive() and unit.is_worker():
			result.append(unit)
	return result


func _nearest_node(
	world: SkirmishWorld, kinds: Array[StringName], from: Vector3
) -> ResourceNodeEntity:
	var best: ResourceNodeEntity = null
	var best_distance: float = INF
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node == null or not node.is_alive() or node.get_remaining() <= 0:
			continue
		if node.is_naval_kind() or not kinds.has(node.get_resource_kind()):
			continue
		var distance: float = Vector2(
			node.global_position.x - from.x, node.global_position.z - from.z
		).length()
		if distance < best_distance:
			best_distance = distance
			best = node
	return best


func _town_center(world: SkirmishWorld, player_id: int = PLAYER) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if (
			building != null and building.definition != null
			and building.definition.building_id == &"building.town_center"
		):
			return building
	return null


func test_resign_two_player_accepted_once_and_result_reason() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	var unconfigured := SkirmishWorld.new()
	add_root_node(unconfigured)
	assert_false(unconfigured.request_resign(PLAYER), "resign rejected before match start")
	var world: SkirmishWorld = _create_world(map)
	assert_false(world.request_resign(99), "unknown player resign rejected")
	assert_false(world.request_resign(0), "zero player resign rejected")
	var ended: Array[int] = []
	world.match_ended.connect(func(winner_id: int) -> void: ended.append(winner_id))
	assert_true(world.get_active_player_ids().has(ENEMY), "legacy opponent slot active")
	assert_true(world.request_resign(ENEMY), "active opponent slot may resign authoritatively")
	assert_true(world.is_match_over(), "resign ends the match")
	assert_eq(world.get_winner_player_id(), PLAYER, "2-player opponent wins")
	assert_eq(world.get_winner_team_id(), world.get_player_team(PLAYER), "winner team matches opponent")
	assert_eq(world.get_match_result().get("reason", &""), &"resign", "result reason is resign")
	assert_eq(ended, [PLAYER] as Array[int], "match_ended emitted once with winner")
	assert_false(world.request_resign(ENEMY), "duplicate resign after match over rejected")
	assert_false(world.request_resign(PLAYER), "winner resign after match over rejected")
	assert_eq(ended.size(), 1, "no extra match_ended signal")
	assert_eq(
		MatchResultModel.canonical_reason(world.get_match_result().get("reason", &"")),
		MatchResultModel.REASON_RESIGN,
		"result model canonizes resign reason"
	)


func test_resign_rejects_eliminated_player_and_resolves_ffa_and_teams() -> void:
	var ffa_map: TestValleyMap = await _spawn_map_for(317, &"four", 4)
	if ffa_map == null:
		return
	var ffa_roster: MatchRoster = MatchRoster.create_default(4, &"four", 317, &"ffa")
	var ffa: SkirmishWorld = _create_world(ffa_map, {}, ffa_roster)
	# AI-controller slots do not end the match on their own.
	ffa.set_ai_enabled(true)
	_advance(ffa, 1.0)
	ffa.set_ai_enabled(false)
	assert_false(ffa.is_match_over(), "AI slots leave the match running without an intent")
	assert_eq(ffa.get_active_player_ids(), [1, 2, 3, 4] as Array[int], "four-player FFA active")
	_eliminate_player(ffa, 4)
	assert_true(ffa.is_player_eliminated(4), "player 4 eliminated in live FFA")
	assert_false(ffa.is_match_over(), "three players remain in FFA")
	assert_false(ffa.request_resign(4), "eliminated player cannot resign")
	var ffa_ended: Array[int] = []
	ffa.match_ended.connect(func(winner_id: int) -> void: ffa_ended.append(winner_id))
	assert_true(ffa.request_resign(2), "AI player 2 may resign in FFA")
	assert_true(ffa.is_match_over(), "FFA resign ends the match")
	assert_eq(ffa.get_winner_player_id(), 1, "lowest opposing team id wins deterministic FFA fallback")
	assert_eq(ffa.get_winner_team_id(), 1, "FFA winner team id")
	assert_eq(ffa.get_match_result().get("reason", &""), &"resign", "FFA resign reason")
	assert_eq(ffa_ended, [1] as Array[int], "FFA match_ended once")

	var team_map: TestValleyMap = await _spawn_map_for(24, &"four", 4)
	if team_map == null:
		return
	var team_roster: MatchRoster = MatchRoster.create_default(4, &"four", 24, &"two_teams")
	var teams: SkirmishWorld = _create_world(team_map, {}, team_roster)
	assert_eq(teams.get_player_team(1), 1, "team setup player 1 team 1")
	assert_eq(teams.get_player_team(3), 1, "team setup player 3 team 1")
	assert_eq(teams.get_player_team(2), 2, "team setup player 2 team 2")
	assert_eq(teams.get_player_team(4), 2, "team setup player 4 team 2")
	var team_ended: Array[int] = []
	teams.match_ended.connect(func(winner_id: int) -> void: team_ended.append(winner_id))
	assert_true(teams.request_resign(1), "team player 1 resign accepted")
	assert_true(teams.is_match_over(), "team resignation ends match")
	assert_eq(teams.get_winner_team_id(), 2, "opposing team wins")
	assert_eq(teams.get_winner_player_id(), 2, "opposing team representative wins")
	assert_eq(teams.get_match_result().get("reason", &""), &"resign", "team resign reason")
	assert_eq(team_ended, [2] as Array[int], "team match_ended once")


func test_resources_gathered_tracks_worker_farm_trade_and_excludes_grants() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	var world: SkirmishWorld = _create_world(map)
	var start: Dictionary = world.get_match_resources_gathered(PLAYER)
	for key: String in GATHER_KEYS:
		assert_eq(int(start.get(key, -1)), 0, "starting %s gathered is zero" % key)
	# Returned dictionaries are copies and cannot corrupt world state.
	start["wood"] = 9999
	assert_eq(int(world.get_match_resources_gathered(PLAYER).get("wood", -1)), 0, "copy isolation")
	var unknown: Dictionary = world.get_match_resources_gathered(999)
	for key: String in GATHER_KEYS:
		assert_eq(int(unknown.get(key, -1)), 0, "unknown player %s zero" % key)
	# Raw test/admin grants and wallet refunds never count as gathered.
	world.deposit_resource(PLAYER, &"wood", 500)
	world.deposit_resource(PLAYER, &"stone", 500)
	world.deposit_resource(PLAYER, &"gold", 500)
	world.deposit_resource(PLAYER, &"food", 500)
	var inventory: ResourceInventory = world.get_economy()[PLAYER] as ResourceInventory
	inventory.refund_cost({"wood": 25})
	assert_eq(int(world.get_match_resources_gathered(PLAYER)["wood"]), 0, "raw grant excluded")
	assert_eq(int(world.get_match_resources_gathered(PLAYER)["stone"]), 0, "raw stone grant excluded")
	# Genuine worker gather delivery counts (wood stack or nearest choppable wood).
	var camp: BuildingEntity = _town_center(world)
	assert_not_null(camp, "town center exists")
	if camp == null:
		return
	var worker: SkirmishUnitEntity = _workers(world)[0]
	var wood_node: ResourceNodeEntity = _nearest_node(world, [&"wood", &"logs"], camp.global_position)
	if wood_node == null:
		wood_node = _nearest_node(world, [&"tree"], camp.global_position)
	assert_not_null(wood_node, "gatherable wood node exists")
	if worker == null or wood_node == null:
		return
	var wood_before: int = int(world.get_player_resources(PLAYER)["wood"])
	assert_true(
		world.request_gather(PLAYER, [worker.entity_id] as Array[int], wood_node.entity_id),
		"worker ordered to gather wood"
	)
	var guard: int = 0
	while guard < 1600 and int(world.get_player_resources(PLAYER)["wood"]) <= wood_before:
		world.advance(STEP)
		guard += 1
	var wood_delta: int = int(world.get_player_resources(PLAYER)["wood"]) - wood_before
	assert_greater(float(wood_delta), 0.0, "worker delivered gathered wood")
	assert_eq(
		int(world.get_match_resources_gathered(PLAYER)["wood"]), wood_delta,
		"gathered wood matches worker deposit"
	)
	# Passive farm food income counts.
	var spot: Vector3 = _find_open_spot(world, camp.global_position)
	assert_true(is_finite(spot.x), "open farm spot exists")
	var farm: BuildingEntity = null
	if is_finite(spot.x):
		farm = world._spawn_building(PLAYER, &"building.farm", spot, true)
	assert_not_null(farm, "completed farm spawned")
	if farm != null:
		# Passive farm food requires an own completed Field inside its 8 m aura.
		var field: BuildingEntity = world._spawn_building(
			PLAYER, &"building.field", farm.global_position + Vector3(2.0, 0.0, 0.0), true
		) as BuildingEntity
		assert_not_null(field, "farm aura Field spawned")
		var food_before: int = int(world.get_player_resources(PLAYER)["food"])
		_advance(world, 6.0)
		var food_delta: int = int(world.get_player_resources(PLAYER)["food"]) - food_before
		assert_greater(float(food_delta), 0.0, "farm passive food banked")
		assert_eq(
			int(world.get_match_resources_gathered(PLAYER)["food"]), food_delta,
			"farm food income tracked as gathered"
		)
	# Trader conversion records the actual banked kept resource + gold bonus.
	var market_spot: Vector3 = _find_open_spot(world, camp.global_position)
	var market: BuildingEntity = null
	if is_finite(market_spot.x):
		market = world._spawn_building(PLAYER, &"building.market", market_spot, true)
	assert_not_null(market, "completed market spawned")
	var trader: SkirmishUnitEntity = _workers(world)[1] if _workers(world).size() > 1 else worker
	if market != null and trader != null:
		assert_true(
			bool(world.request_specialize_worker(PLAYER, trader.entity_id, &"worker.trader").get("ok", false)),
			"worker specialized as trader"
		)
		var before_count: Dictionary = world.get_match_resources_gathered(PLAYER)
		trader.set_carried(&"wood", 10)
		var deposited: Dictionary = world.deposit_trader_cargo(trader, market)
		assert_true(bool(deposited.get("ok", false)), "trader cargo deposited")
		var after_count: Dictionary = world.get_match_resources_gathered(PLAYER)
		assert_eq(
			int(after_count["wood"]) - int(before_count["wood"]), 5,
			"trader kept wood counted"
		)
		assert_eq(
			int(after_count["gold"]) - int(before_count["gold"]), 6,
			"trader converted gold counted"
		)
	# Enemy totals stay isolated and match end preserves the snapshot.
	world.deposit_gathered_resource(ENEMY, &"stone", 7)
	assert_eq(int(world.get_match_resources_gathered(ENEMY)["stone"]), 7, "enemy tracked separately")
	assert_eq(
		int(world.get_match_resources_gathered(PLAYER)["stone"]), 0,
		"enemy deposit does not leak to player"
	)
	var final_before_end: Dictionary = world.get_match_resources_gathered(PLAYER)
	assert_true(world.request_resign(PLAYER), "resigning ends match for snapshot test")
	assert_true(world.is_match_over(), "match over")
	assert_eq(
		world.get_match_resources_gathered(PLAYER), final_before_end,
		"match end keeps gathered snapshot"
	)
	assert_eq(
		world.get_match_result().get("reason", &""), &"resign",
		"resign result reason available at end"
	)


func test_real_match_surrender_shows_resign_result_and_gathered_stats() -> void:
	MatchSetupState.reset()
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale")
	MatchSetupState.resolve_and_store(4242)
	var packed: PackedScene = load(MATCH_PATH) as PackedScene
	if packed == null:
		return
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Variant = match_scene.get_world()
	if world != null and world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	if world != null and world.has_method("set_physics_process"):
		world.call("set_physics_process", false)
	var rig: RtsCameraController = match_scene.get_camera_rig()
	if rig != null:
		rig.edge_pan_enabled = false
	await wait_physics_frames(6)
	assert_true(match_scene.can_surrender(), "real SkirmishWorld exposes request_resign")
	if world != null and world.has_method("deposit_gathered_resource"):
		world.call("deposit_gathered_resource", PLAYER, &"wood", 12)
		world.call("deposit_gathered_resource", PLAYER, &"food", 8)
	assert_true(match_scene.request_surrender(), "real match forwards surrender intent")
	await wait_physics_frames(2)
	var hud: SkirmishHud = match_scene.get_hud()
	assert_not_null(hud, "hud exists")
	if hud == null:
		return
	assert_true(bool(world.call("is_match_over")), "real world ends match")
	assert_eq(
		StringName(str(world.call("get_match_result").get("reason", &""))), &"resign",
		"real world result reason resign"
	)
	assert_true(hud.is_result_visible() and hud.is_result_rich(), "rich result overlay visible")
	assert_eq(hud.get_result_title(), "DEFEAT", "local resign shows defeat")
	assert_eq(hud.get_result_reason_text(), "You surrendered", "resign reason line")
	var details: MatchResultPanel = hud.get_result_details_panel()
	if details != null:
		assert_eq(details.get_winner_text(), "Winner: Player 2 (Team 2)", "opponent shown as winner")
		var resources_text: String = details.get_stat_value("resources_gathered")
		assert_true(
			resources_text != MatchResultModel.UNAVAILABLE and resources_text.contains("Wood 12"),
			"real match result shows authoritative gathered resources: %s" % resources_text
		)
	assert_false(match_scene.can_surrender(), "surrender unavailable after match over")
	assert_false(match_scene.request_surrender(), "repeat surrender refused")
	MatchSetupState.reset()
