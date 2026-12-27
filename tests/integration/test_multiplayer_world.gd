extends "res://tests/framework/test_case.gd"
## Integration tests for multi-player/team SkirmishWorld and per-player AI.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const STEP: float = 0.1


func _spawn_map() -> TestValleyMap:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	assert_not_null(scene, "test valley scene loads")
	if scene == null:
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	assert_not_null(map)
	if map == null:
		return null
	add_root_node(map)
	await get_scene_tree().process_frame
	return map


func _rebuild_map(
	map: TestValleyMap, seed_value: int, size_id: StringName, count: int
) -> MapDefinition:
	var definition: MapDefinition = MapGenerator.generate_for_match(seed_value, size_id, count)
	assert_eq(
		MapGenerator.validate_multiplayer_definition(definition), PackedStringArray(),
		"generated %s/%d map valid" % [String(size_id), count]
	)
	map.rebuild_for_definition(definition)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	return definition


func _create_world(
	map: TestValleyMap,
	roster: MatchRoster,
	options: Dictionary,
	ai_enabled: bool,
	world_name: String
) -> SkirmishWorld:
	var world := SkirmishWorld.new()
	world.name = world_name
	add_root_node(world)
	world.configure(map, {}, options, roster)
	world.set_ai_enabled(ai_enabled)
	world.start_match()
	world.set_physics_process(false)
	return world


func _town_center(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


## Root building that can currently train workers (town center).
func _worker_trainer(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.trains.has(&"unit.worker"):
			return building
	return _town_center(world, player_id)


func _workers(world: SkirmishWorld, player_id: int) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker():
			result.append(unit)
	return result


func _first_non_worker(world: SkirmishWorld, player_id: int) -> SkirmishUnitEntity:
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if not unit.is_worker():
			return unit
	return null


func _ids(values: Array) -> Array[int]:
	var result: Array[int] = []
	for value: Variant in values:
		result.append(int(value))
	return result


func _planar(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _place_unit(world: SkirmishWorld, unit: SkirmishUnitEntity, target: Vector3) -> void:
	unit.global_position = Vector3(target.x, world._ground_height_at(target.x, target.z), target.z)
	world.snap_unit_to_ground(unit)


func _place_sheep(world: SkirmishWorld, sheep: ResourceNodeEntity, target: Vector3) -> void:
	sheep.global_position = Vector3(target.x, world._ground_height_at(target.x, target.z), target.z)
	sheep.set_home_position(sheep.global_position)


func _eliminate_player(world: SkirmishWorld, player_id: int) -> void:
	var units: Array[SkirmishUnitEntity] = world.get_units(player_id)
	for unit: SkirmishUnitEntity in units:
		if unit != null and is_instance_valid(unit) and unit.is_alive():
			unit.get_state().apply_damage(99999.0)
	var buildings: Array[BuildingEntity] = world.get_buildings(player_id)
	for building: BuildingEntity in buildings:
		if building != null and is_instance_valid(building) and building.is_alive():
			building.get_state().apply_damage(99999.0)


func _advance(world: SkirmishWorld, seconds: float, step: float = STEP) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and remaining >= 0.000001:
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice


func _is_open_spot(
	world: SkirmishWorld, x: float, z: float, camps: Array[BuildingEntity]
) -> bool:
	if not world._is_resource_position_dry(x, z):
		return false
	if world.is_water_position(x, z, 0.05) or world.is_position_blocked_by_wall(x, z, 0.4):
		return false
	var point: Vector3 = Vector3(x, 0.0, z)
	for camp: BuildingEntity in camps:
		if camp != null and _planar(camp.global_position, point) < 10.0:
			return false
	for radius: float in [2.0, 3.5]:
		for ring: int in range(8):
			var angle: float = TAU * float(ring) / 8.0
			var px: float = x + cos(angle) * radius
			var pz: float = z + sin(angle) * radius
			if not world._is_resource_position_dry(px, pz):
				return false
			if world.is_water_position(px, pz, 0.05) or world.is_position_blocked_by_wall(px, pz, 0.4):
				return false
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if _planar(node.global_position, point) < 4.0:
			return false
	for player_id: int in world.get_active_player_ids():
		for unit: SkirmishUnitEntity in world.get_units(player_id):
			if _planar(unit.global_position, point) < 4.0:
				return false
	return true


func _find_arena(world: SkirmishWorld) -> Vector3:
	var camps: Array[BuildingEntity] = []
	for player_id: int in world.get_active_player_ids():
		var camp: BuildingEntity = _town_center(world, player_id)
		if camp != null:
			camps.append(camp)
	var bounds: Rect2 = world.get_bounds()
	var z: float = bounds.position.y + 5.0
	while z <= bounds.end.y - 5.0:
		var x: float = bounds.position.x + 5.0
		while x <= bounds.end.x - 5.0:
			if _is_open_spot(world, x, z, camps):
				return Vector3(x, world._ground_height_at(x, z), z)
			x += 1.5
		z += 1.5
	return Vector3(INF, 0.0, 0.0)


func _sorted_controller_ids(world: SkirmishWorld) -> Array[int]:
	var ids: Array[int] = []
	for raw_key: Variant in world.get_ai_controllers().keys():
		ids.append(int(raw_key))
	ids.sort()
	return ids


func test_four_player_ffa_spawns_hostiles_and_elimination_order() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	await _rebuild_map(map, 317, &"four", 4)
	var roster: MatchRoster = MatchRoster.create_default(4, &"four", 317, &"ffa")
	var world: SkirmishWorld = _create_world(map, roster, {}, false, "FfaWorld")
	assert_eq(world.get_active_player_ids(), [1, 2, 3, 4] as Array[int])
	assert_not_null(world.get_roster())
	if world.get_roster() != null:
		assert_eq(world.get_roster().get_active_player_ids(), [1, 2, 3, 4] as Array[int])
	assert_eq(_sorted_controller_ids(world), [2, 3, 4] as Array[int])
	for player_id: int in [1, 2, 3, 4]:
		assert_true(world.is_active_player(player_id), "player %d active" % player_id)
		assert_eq(world.get_player_team(player_id), player_id, "FFA team is own id")
		assert_eq(world.is_ai_player(player_id), player_id != 1, "AI slot detection")
		var controller: SkirmishAiController = world.get_ai_controller(player_id)
		if player_id == 1:
			assert_null(controller, "human slot has no AI controller")
		else:
			assert_not_null(controller, "AI controller %d exists" % player_id)
			if controller != null:
				assert_eq(controller.get_player_id(), player_id)
				assert_false(controller.is_enabled(), "AI disabled for test")
		var spawn: Vector3 = map.get_spawn_position_for(player_id)
		var camp: BuildingEntity = _town_center(world, player_id)
		assert_not_null(camp, "player %d town center" % player_id)
		if camp != null:
			assert_less_equal(_planar(camp.global_position, spawn), 0.01, "camp at spawn %d" % player_id)
		assert_eq(world.get_buildings(player_id).size(), 1, "one starting building %d" % player_id)
		assert_eq(world.get_units(player_id).size(), 3, "three starting units %d" % player_id)
		assert_eq(_workers(world, player_id).size(), 2, "two starting workers %d" % player_id)
	assert_eq(world.get_hostile_player_ids(1), [2, 3, 4] as Array[int])
	assert_eq(world.get_hostile_player_ids(3), [1, 2, 4] as Array[int])
	assert_eq(world.get_allied_player_ids(1), [] as Array[int])
	assert_true(world.is_hostile(2, 3))
	assert_false(world.is_hostile(2, 2))
	assert_false(world.is_hostile(2, 9))
	assert_eq(world.get_opposing_player_id(2), 1)
	assert_eq(world.get_opposing_player_id(4), 1)
	assert_eq(world.get_opposing_player_id(9), 0)
	assert_true(world.is_ai_player(3))
	assert_true(world.get_ai_controller(3).is_enabled() == false)
	world.set_ai_enabled(true)
	for ai_id: int in [2, 3, 4]:
		var enabled_controller: SkirmishAiController = world.get_ai_controller(ai_id)
		assert_not_null(enabled_controller)
		if enabled_controller != null:
			assert_true(enabled_controller.is_enabled(), "AI %d enabled" % ai_id)
	world.set_ai_enabled(false)
	for ai_id: int in [2, 3, 4]:
		var disabled_controller: SkirmishAiController = world.get_ai_controller(ai_id)
		if disabled_controller != null:
			assert_false(disabled_controller.is_enabled(), "AI %d disabled again" % ai_id)
	var militia1: SkirmishUnitEntity = _first_non_worker(world, 1)
	var unit3: SkirmishUnitEntity = _first_non_worker(world, 3)
	assert_not_null(militia1)
	assert_not_null(unit3)
	if militia1 != null and unit3 != null:
		assert_true(
			world.request_attack(1, _ids([militia1.entity_id]), unit3.entity_id),
			"FFA player 1 can attack player 3"
		)
		assert_eq(militia1.get_task(), SkirmishUnitEntity.TASK_ATTACK)
		assert_eq(militia1.get_task_target_id(), unit3.entity_id)
		world.request_stop(1, _ids([militia1.entity_id]))
	var visible_enemy_ids: Array[int] = world.get_visible_enemy_unit_ids(1)
	var sorted_visible: Array[int] = visible_enemy_ids.duplicate()
	sorted_visible.sort()
	assert_eq(visible_enemy_ids, sorted_visible, "visible enemy ids sorted")
	for player_id: int in [2, 3, 4]:
		for unit: SkirmishUnitEntity in world.get_units(player_id):
			assert_true(visible_enemy_ids.has(unit.entity_id), "hostile unit visible to player 1")
	for ai_id: int in [2, 3, 4]:
		var controller: SkirmishAiController = world.get_ai_controller(ai_id)
		if controller == null:
			continue
		var target: Node3D = controller.call("_pick_attack_target") as Node3D
		assert_not_null(target, "AI %d picks a hostile target" % ai_id)
		if target != null:
			var owner_id: int = int(target.get("owner_player_id"))
			assert_true(world.is_hostile(ai_id, owner_id), "AI %d targets a hostile owner" % ai_id)
	var eliminated: Array[int] = []
	var ended: Array[int] = []
	world.player_eliminated.connect(
		func(player_id: int) -> void: eliminated.append(player_id)
	)
	world.match_ended.connect(
		func(winner_player_id: int) -> void: ended.append(winner_player_id)
	)
	var camp4: BuildingEntity = _town_center(world, 4)
	assert_not_null(camp4)
	if camp4 != null:
		camp4.get_state().apply_damage(99999.0)
	assert_false(world.is_player_eliminated(4), "loss of town center alone keeps player 4 alive")
	assert_false(world.is_match_over(), "roster world waits for entity elimination")
	assert_eq(eliminated, [] as Array[int])
	_eliminate_player(world, 4)
	assert_eq(eliminated, [4] as Array[int], "player 4 eliminated")
	assert_true(world.is_player_eliminated(4))
	assert_false(world.is_match_over())
	_eliminate_player(world, 2)
	assert_eq(eliminated, [4, 2] as Array[int])
	assert_false(world.is_match_over())
	_eliminate_player(world, 3)
	assert_eq(eliminated, [4, 2, 3] as Array[int])
	assert_true(world.is_match_over())
	assert_eq(ended, [1] as Array[int], "match ends once with player 1")
	assert_eq(world.get_winner_player_id(), 1)
	assert_eq(world.get_winner_team_id(), 1)
	assert_false(world.is_player_eliminated(1))


func test_two_v_two_diplomacy_shared_vision_and_victory() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	await _rebuild_map(map, 24, &"four", 4)
	var roster: MatchRoster = MatchRoster.create_default(4, &"four", 24, &"two_teams")
	assert_true(roster.set_player_kind(3, &"human", 33, "Ally"), "slot 3 becomes second human")
	var options: Dictionary = {
		"auto_attack_enabled": true,
		"fog_of_war_enabled": true,
		"fog_start_explored": false,
	}
	var world: SkirmishWorld = _create_world(map, roster, options, false, "TeamsWorld")
	assert_eq(world.get_active_player_ids(), [1, 2, 3, 4] as Array[int])
	assert_eq(_sorted_controller_ids(world), [2, 4] as Array[int], "only AI slots own controllers")
	assert_false(world.is_ai_player(1))
	assert_false(world.is_ai_player(3), "human teammate is not AI")
	assert_true(world.is_ai_player(2))
	assert_true(world.is_ai_player(4))
	assert_null(world.get_ai_controller(3))
	assert_eq(world.get_player_team(1), 1)
	assert_eq(world.get_player_team(2), 2)
	assert_eq(world.get_player_team(3), 1)
	assert_eq(world.get_player_team(4), 2)
	assert_eq(world.get_allied_player_ids(1), [3] as Array[int])
	assert_eq(world.get_hostile_player_ids(1), [2, 4] as Array[int])
	assert_eq(world.get_hostile_player_ids(2), [1, 3] as Array[int])
	assert_eq(world.get_allied_player_ids(2), [4] as Array[int])
	assert_false(world.is_hostile(1, 3))
	assert_false(world.is_hostile(2, 4))
	assert_true(world.is_hostile(1, 2))
	assert_eq(world.get_opposing_player_id(1), 2)
	# Same-team units never damage or auto-attack each other.
	var militia1: SkirmishUnitEntity = _first_non_worker(world, 1)
	var militia3: SkirmishUnitEntity = _first_non_worker(world, 3)
	var camp1: BuildingEntity = _town_center(world, 1)
	var camp3: BuildingEntity = _town_center(world, 3)
	assert_not_null(militia1)
	assert_not_null(militia3)
	assert_not_null(camp1)
	assert_not_null(camp3)
	if militia1 == null or militia3 == null or camp1 == null or camp3 == null:
		return
	_place_unit(world, militia1, camp1.global_position + Vector3(3.0, 0.0, 0.0))
	_place_unit(world, militia3, camp1.global_position + Vector3(4.0, 0.0, 1.0))
	var health1: float = militia1.get_health()
	var health3: float = militia3.get_health()
	_advance(world, 2.0)
	assert_eq(militia1.get_health(), health1, "ally took no damage")
	assert_eq(militia3.get_health(), health3, "ally took no damage")
	assert_false(world.is_unit_auto_attacking(militia1.entity_id), "no auto-attack on ally")
	assert_false(world.is_unit_auto_attacking(militia3.entity_id), "no auto-attack on ally")
	assert_true(militia1.get_task() != SkirmishUnitEntity.TASK_ATTACK, "ally stays out of attack task")
	assert_true(militia3.get_task() != SkirmishUnitEntity.TASK_ATTACK, "ally stays out of attack task")
	var feed: Array[Dictionary] = []
	world.feedback.connect(
		func(player_id: int, message: String, is_error: bool) -> void:
			feed.append({"player_id": player_id, "message": message, "is_error": is_error})
	)
	assert_false(
		world.request_attack(1, _ids([militia1.entity_id]), militia3.entity_id),
		"same-team unit cannot be attack-ordered"
	)
	assert_false(
		world.request_attack(1, _ids([militia1.entity_id]), camp3.entity_id),
		"same-team building cannot be attack-ordered"
	)
	assert_false(feed.is_empty(), "rejected attacks emit feedback")
	if not feed.is_empty():
		assert_true(bool(feed[feed.size() - 1]["is_error"]), "rejection is an error feedback")
	# Same-team Priest conversion rejects with the standard feedback.
	var priest: SkirmishUnitEntity = world._spawn_unit(
		1, &"unit.priest", camp1.global_position + Vector3(2.0, 0.0, 2.0)
	) as SkirmishUnitEntity
	assert_not_null(priest)
	feed.clear()
	if priest != null:
		assert_false(
			world.request_convert_unit(1, priest.entity_id, militia3.entity_id),
			"ally unit cannot be converted"
		)
		assert_false(world.is_priest_channeling(priest.entity_id), "no channel started")
		assert_eq(priest.get_task(), SkirmishUnitEntity.TASK_IDLE, "priest stays idle")
		assert_false(feed.is_empty())
		if not feed.is_empty():
			assert_eq(String(feed[feed.size() - 1]["message"]), "Priest cannot convert that unit.")
	# Shared vision: hostile unit near ally base is visible to viewer 1 via ally 3.
	var enemy2: SkirmishUnitEntity = _first_non_worker(world, 2)
	assert_not_null(enemy2)
	if enemy2 == null:
		return
	world.set_match_options({"auto_attack_enabled": false})
	_place_unit(world, enemy2, camp3.global_position + Vector3(3.0, 0.0, 0.0))
	_advance(world, 0.1)
	assert_true(world.is_fog_enabled())
	assert_true(world.is_entity_visible_to(1, militia3), "allied unit always visible")
	assert_true(world.is_entity_visible_to(1, camp3), "allied building always visible")
	assert_true(world.is_entity_visible_to(1, enemy2), "shared vision reveals hostile near ally")
	assert_true(
		world.get_visible_enemy_unit_ids(1).has(enemy2.entity_id),
		"shared visible enemy list includes ally-spotted hostile"
	)
	assert_true(
		world.get_visibility_service().is_position_visible(1, enemy2.global_position),
		"viewer 1 grid unions ally 3 sources"
	)
	assert_greater(
		_planar(camp1.global_position, enemy2.global_position), 13.0,
		"enemy unit is outside viewer 1 own town center vision"
	)
	assert_false(
		world.is_entity_visible_to(2, camp1),
		"hostile team cannot see player 1 base without its own source"
	)
	assert_false(world.is_entity_visible_to(4, camp1), "other enemy cannot see player 1 base")
	# Player 1 tower fires only at hostiles, never at the allied player 3 unit.
	var tower: BuildingEntity = world._spawn_building(
		1, &"building.watchtower", camp1.global_position + Vector3(6.0, 0.0, -4.0), true
	) as BuildingEntity
	assert_not_null(tower)
	if tower != null:
		_place_unit(world, militia3, tower.global_position + Vector3(-1.8, 0.0, 0.4))
		_place_unit(world, enemy2, tower.global_position + Vector3(2.2, 0.0, 0.6))
		var ally_hp_before: float = militia3.get_health()
		var hostile_hp_before: float = enemy2.get_health()
		_advance(world, 1.3)
		assert_eq(militia3.get_health(), ally_hp_before, "tower never damages an ally")
		assert_less_equal(
			enemy2.get_health(), hostile_hp_before - 1.0,
			"tower fires at a hostile unit in range"
		)
		camp3 = _town_center(world, 3)
		assert_not_null(camp3)
		if camp3 != null:
			_place_unit(world, enemy2, camp3.global_position + Vector3(3.0, 0.0, 0.0))
	# Both enemies must be eliminated; lowest human id of winning team wins.
	var eliminated: Array[int] = []
	var ended: Array[int] = []
	world.player_eliminated.connect(
		func(player_id: int) -> void: eliminated.append(player_id)
	)
	world.match_ended.connect(
		func(winner_player_id: int) -> void: ended.append(winner_player_id)
	)
	_eliminate_player(world, 2)
	assert_eq(eliminated, [2] as Array[int])
	assert_true(world.is_player_eliminated(2))
	assert_false(world.is_match_over(), "team 2 still owns player 4")
	assert_eq(ended, [] as Array[int])
	_eliminate_player(world, 4)
	assert_eq(eliminated, [2, 4] as Array[int])
	assert_true(world.is_match_over(), "both enemy players eliminated ends match")
	assert_eq(ended, [1] as Array[int], "lowest human id of team 1 wins")
	assert_eq(world.get_winner_player_id(), 1)
	assert_eq(world.get_winner_team_id(), 1)
	assert_true(world.is_player_eliminated(4))
	assert_false(world.is_player_eliminated(1))


func test_team_winner_prefers_lowest_human_id_over_lower_ai_id() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	await _rebuild_map(map, 55, &"four", 4)
	var roster: MatchRoster = MatchRoster.create_default(4, &"four", 55, &"two_teams")
	assert_true(roster.set_player_kind(3, &"human", 44, "Ally"))
	assert_true(roster.set_slot_team(1, 2))
	assert_true(roster.set_slot_team(2, 1))
	assert_true(roster.set_slot_team(3, 1))
	assert_true(roster.set_slot_team(4, 2))
	var world: SkirmishWorld = _create_world(map, roster, {}, false, "SwappedTeamsWorld")
	assert_eq(world.get_allied_player_ids(3), [2] as Array[int])
	assert_eq(world.get_hostile_player_ids(3), [1, 4] as Array[int])
	assert_eq(world.get_player_team(2), 1)
	assert_eq(world.get_player_team(3), 1)
	assert_eq(_sorted_controller_ids(world), [2, 4] as Array[int])
	var eliminated: Array[int] = []
	var ended: Array[int] = []
	world.player_eliminated.connect(
		func(player_id: int) -> void: eliminated.append(player_id)
	)
	world.match_ended.connect(
		func(winner_player_id: int) -> void: ended.append(winner_player_id)
	)
	_eliminate_player(world, 4)
	assert_eq(eliminated, [4] as Array[int])
	assert_false(world.is_match_over(), "player 1 still alive for team 2")
	_eliminate_player(world, 1)
	assert_eq(eliminated, [4, 1] as Array[int])
	assert_true(world.is_match_over())
	assert_eq(ended, [3] as Array[int], "human 3 wins over lower AI id 2")
	assert_eq(world.get_winner_player_id(), 3)
	assert_eq(world.get_winner_team_id(), 1)


func _world_snapshot(world: SkirmishWorld) -> Array[String]:
	var rows: Array[String] = []
	rows.append(
		"match:%s:%d:%d" % [
			str(world.is_match_over()), world.get_winner_player_id(), world.get_winner_team_id()
		]
	)
	for player_id: int in world.get_active_player_ids():
		var res: Dictionary = world.get_player_resources(player_id)
		rows.append(
			"p%d:res:%d,%d,%d,%d:elim:%s" % [
				player_id, int(res.get("wood", 0)), int(res.get("stone", 0)),
				int(res.get("gold", 0)), int(res.get("food", 0)),
				str(world.is_player_eliminated(player_id)),
			]
		)
		var units: Array[SkirmishUnitEntity] = world.get_units(player_id)
		units.sort_custom(
			func(a: SkirmishUnitEntity, b: SkirmishUnitEntity) -> bool:
				return a.entity_id < b.entity_id
		)
		for unit: SkirmishUnitEntity in units:
			var unit_key: String = String(unit.definition.unit_id) if unit.definition != null else "?"
			rows.append(
				"p%d:u:%d:%s:%.4f,%.4f:task:%s:target:%d:hp:%.3f" % [
					player_id, unit.entity_id, unit_key, unit.global_position.x,
					unit.global_position.z, String(unit.get_task()),
					unit.get_task_target_id(), unit.get_health(),
				]
			)
		var buildings: Array[BuildingEntity] = world.get_buildings(player_id)
		buildings.sort_custom(
			func(a: BuildingEntity, b: BuildingEntity) -> bool:
				return a.entity_id < b.entity_id
		)
		for building: BuildingEntity in buildings:
			var building_key: String = (
				String(building.definition.building_id) if building.definition != null else "?"
			)
			rows.append(
				"p%d:b:%d:%s:%.4f,%.4f:c:%s:progress:%.3f:hp:%.3f" % [
					player_id, building.entity_id, building_key, building.global_position.x,
					building.global_position.z, str(building.is_constructed()),
					building.get_construction_progress(), building.get_health(),
				]
			)
	var nodes: Array[ResourceNodeEntity] = world.get_resource_nodes()
	rows.append("nodes:%d" % nodes.size())
	for player_id: int in world.get_active_player_ids():
		rows.append("sheep:%d:%s" % [player_id, str(world.get_owned_sheep_ids(player_id))])
	return rows


func _has_non_idle_worker(world: SkirmishWorld, player_id: int) -> bool:
	for worker: SkirmishUnitEntity in _workers(world, player_id):
		if worker.get_worker_task() != SkirmishUnitEntity.TASK_IDLE:
			return true
	return false


func test_eight_player_huge_boots_and_advances_deterministically() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	var started_ms: int = Time.get_ticks_msec()
	var definition: MapDefinition = await _rebuild_map(map, 9001, &"huge", 8)
	var rebuild_ms: int = Time.get_ticks_msec() - started_ms
	assert_less_equal(float(rebuild_ms), 30000.0, "huge map rebuild completed")
	assert_eq(map.get_spawn_positions().size(), 8, "huge map has 8 spawns")
	var roster: MatchRoster = MatchRoster.create_default(8, &"huge", 9001, &"ffa")
	var options: Dictionary = {"fog_of_war_enabled": true}
	var world_a: SkirmishWorld = _create_world(map, roster, options, true, "HugeWorldA")
	var world_b: SkirmishWorld = _create_world(map, roster, options, true, "HugeWorldB")
	assert_eq(world_a.get_active_player_ids(), [1, 2, 3, 4, 5, 6, 7, 8] as Array[int])
	assert_eq(_sorted_controller_ids(world_a), [2, 3, 4, 5, 6, 7, 8] as Array[int])
	assert_eq(_sorted_controller_ids(world_b), [2, 3, 4, 5, 6, 7, 8] as Array[int])
	for ai_id: int in range(2, 9):
		var controller_a: SkirmishAiController = world_a.get_ai_controller(ai_id)
		var controller_b: SkirmishAiController = world_b.get_ai_controller(ai_id)
		assert_not_null(controller_a, "huge AI controller %d exists" % ai_id)
		assert_not_null(controller_b, "huge second world AI controller %d exists" % ai_id)
		if controller_a != null:
			assert_eq(controller_a.get_player_id(), ai_id)
			assert_true(controller_a.is_enabled(), "AI %d enabled by default" % ai_id)
		if controller_b != null:
			assert_eq(controller_b.get_player_id(), ai_id)
	for player_id: int in range(1, 9):
		for world: SkirmishWorld in [world_a, world_b]:
			var spawn: Vector3 = map.get_spawn_position_for(player_id)
			var camp: BuildingEntity = _town_center(world, player_id)
			assert_not_null(camp, "player %d town center exists" % player_id)
			if camp != null:
				assert_less_equal(
					_planar(camp.global_position, spawn), 0.01,
					"player %d camp at own huge spawn" % player_id
				)
			assert_eq(world.get_units(player_id).size(), 3, "player %d starting units" % player_id)
			assert_eq(world.get_buildings(player_id).size(), 1, "player %d starting buildings" % player_id)
	var expected_layout: Array[Dictionary] = MapGenerator.build_resource_layout(definition)
	assert_eq(world_a.get_resource_nodes().size(), expected_layout.size(), "huge world spawns every node")
	assert_eq(world_b.get_resource_nodes().size(), expected_layout.size(), "huge second world nodes")
	for _step: int in range(40):
		world_a.advance(0.1)
		world_b.advance(0.1)
	assert_true(_has_non_idle_worker(world_a, 2), "AI 2 issued gather orders during short advance")
	assert_true(_has_non_idle_worker(world_a, 8), "AI 8 issued gather orders during short advance")
	var snapshot_a: Array[String] = _world_snapshot(world_a)
	var snapshot_b: Array[String] = _world_snapshot(world_b)
	assert_greater(float(snapshot_a.size()), 40.0, "snapshot covers all players and nodes")
	assert_eq(snapshot_a, snapshot_b, "two fixed-seed 8p huge runs are identical")
	assert_eq(world_a.is_match_over(), world_b.is_match_over())
	assert_eq(world_a.get_winner_player_id(), world_b.get_winner_player_id())


func _advance_until(world: SkirmishWorld, predicate: Callable, max_steps: int = 80) -> bool:
	for _index: int in range(max_steps):
		if bool(predicate.call()):
			return true
		world.advance(0.05)
	return bool(predicate.call())


func test_sheep_ownership_and_carry_steer_use_roster_teams() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	await _rebuild_map(map, 111, &"four", 4)
	var roster: MatchRoster = MatchRoster.create_default(4, &"four", 111, &"two_teams")
	var world: SkirmishWorld = _create_world(map, roster, {}, false, "SheepTeamsWorld")
	assert_eq(world.get_allied_player_ids(1), [3] as Array[int])
	assert_eq(world.get_hostile_player_ids(1), [2, 4] as Array[int])
	var arena: Vector3 = _find_arena(world)
	assert_true(is_finite(arena.x), "open arena exists for sheep staging")
	if not is_finite(arena.x):
		return
	var sheep: ResourceNodeEntity = null
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.resource_kind == &"sheep":
			sheep = node
			break
	assert_not_null(sheep, "generated map provides sheep")
	if sheep == null:
		return
	var worker1: SkirmishUnitEntity = _workers(world, 1)[0]
	var worker2: SkirmishUnitEntity = _workers(world, 2)[0]
	var worker3: SkirmishUnitEntity = _workers(world, 3)[0]
	var militia1: SkirmishUnitEntity = _first_non_worker(world, 1)
	var militia2: SkirmishUnitEntity = _first_non_worker(world, 2)
	assert_not_null(worker1)
	assert_not_null(worker2)
	assert_not_null(worker3)
	assert_not_null(militia1)
	assert_not_null(militia2)
	if militia1 == null or militia2 == null:
		return
	_place_sheep(world, sheep, arena)
	sheep.set_owner_player_id(0)
	_place_unit(world, worker3, arena + Vector3(-1.6, 0.0, 0.0))
	_place_unit(world, worker1, arena + Vector3(2.2, 0.0, 0.0))
	_place_unit(world, worker2, arena + Vector3(0.0, 0.0, 3.0))
	var feed: Array[Dictionary] = []
	world.feedback.connect(
		func(player_id: int, message: String, is_error: bool) -> void:
			feed.append({"player_id": player_id, "message": message, "is_error": is_error})
	)
	# Ownership tick claims the neutral sheep for the nearest active player (ally 3).
	world.advance(LivestockRules.OWNERSHIP_TICK_INTERVAL + 0.05)
	assert_eq(sheep.get_owner_player_id(), 3, "nearest ally 3 claims sheep under roster teams")
	assert_true(world.get_owned_sheep_ids(3).has(sheep.entity_id))
	# Ally-owned live sheep cannot be attack-ordered by teammate, but enemy can.
	assert_false(
		world.request_attack(1, _ids([militia1.entity_id]), sheep.entity_id),
		"teammate cannot attack ally-owned live sheep"
	)
	assert_true(
		world.request_attack(2, _ids([militia2.entity_id]), sheep.entity_id),
		"hostile player can attack enemy-owned live sheep"
	)
	world.request_stop(2, _ids([militia2.entity_id]))
	# Teammate may gather/carry ally sheep; enemy is rejected with feedback.
	assert_true(
		world.request_gather(1, _ids([worker1.entity_id]), sheep.entity_id),
		"teammate may slaughter/gather ally sheep"
	)
	world.request_stop(1, _ids([worker1.entity_id]))
	feed.clear()
	assert_false(
		world.request_gather(2, _ids([worker2.entity_id]), sheep.entity_id),
		"enemy cannot gather hostile-owned sheep"
	)
	assert_true(
		feed.has({"player_id": 2, "message": "That sheep belongs to another nation.", "is_error": true}),
		"enemy gather rejection feedback"
	)
	feed.clear()
	assert_false(
		world.request_carry_sheep(2, _ids([worker2.entity_id]), sheep.entity_id),
		"enemy cannot carry hostile-owned sheep"
	)
	assert_true(
		feed.has({"player_id": 2, "message": "That sheep belongs to another nation.", "is_error": true}),
		"enemy carry rejection feedback"
	)
	assert_true(
		world.request_carry_sheep(1, _ids([worker1.entity_id]), sheep.entity_id),
		"teammate may carry ally-owned sheep"
	)
	assert_eq(worker1.get_worker_task(), SkirmishUnitEntity.TASK_CARRY)
	var picked: bool = _advance_until(
		world, func() -> bool: return world.is_sheep_carried(sheep.entity_id), 80
	)
	assert_true(picked, "worker reaches and picks up ally sheep")
	assert_true(worker1.is_carrying_sheep())
	assert_eq(sheep.get_owner_player_id(), 1, "carrier claims the sheep on pickup")
	assert_true(world.is_sheep_carried(sheep.entity_id))
	assert_false(world.get_resource_nodes().has(sheep), "carried sheep leaves world node list")
	# Enemy can no longer steal the carrier-owned sheep.
	assert_false(
		world.request_carry_sheep(2, _ids([worker2.entity_id]), sheep.entity_id),
		"enemy cannot steal carrier-owned sheep"
	)
	# Steering the carrier drags the sheep along until arrival drops it ahead.
	var start_pos: Vector3 = worker1.global_position
	var target: Vector3 = arena + Vector3(4.0, 0.0, 2.0)
	assert_true(world.request_move(1, _ids([worker1.entity_id]), target), "carrying worker accepts move")
	for _step: int in range(3):
		world.advance(0.1)
		assert_true(world.is_sheep_carried(sheep.entity_id), "still carried during steer")
		assert_true(
			sheep.global_position.distance_to(worker1.global_position) < 0.01,
			"carried sheep mirrors carrier each steer tick"
		)
		assert_eq(sheep.get_owner_player_id(), 1, "carried owner sticks to carrier")
	assert_greater(_planar(worker1.global_position, start_pos), 0.5, "carrier moved while steering")
	assert_true(world.request_stop(1, _ids([worker1.entity_id])), "stop drops carried sheep")
	assert_false(world.is_sheep_carried(sheep.entity_id), "sheep dropped by stop")
	assert_false(worker1.is_carrying_sheep())
	assert_eq(world.get_carrying_worker_id(sheep.entity_id), 0)
	assert_eq(sheep.get_owner_player_id(), 1, "dropped sheep keeps friendly owner")
	assert_true(world.get_resource_nodes().has(sheep), "dropped sheep returns to world list")
	assert_true(
		_planar(sheep.global_position, worker1.global_position)
		<= LivestockRules.CARRY_DROP_DISTANCE + 0.1,
		"drop lands in front of carrier"
	)


func _resource_total(resources: Dictionary) -> int:
	return (
		int(resources.get("wood", 0)) + int(resources.get("stone", 0))
		+ int(resources.get("gold", 0)) + int(resources.get("food", 0))
	)


func test_per_player_ai_economies_and_nation_resolution() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	await _rebuild_map(map, 77, &"four", 4)
	var roster: MatchRoster = MatchRoster.create_default(4, &"four", 77, &"ffa")
	assert_true(roster.set_slot_nation(2, &"nation.ironvale"))
	assert_true(roster.set_slot_nation(3, &"nation.thornwood"))
	assert_true(roster.set_slot_nation(4, &"nation.dunescar"))
	var world: SkirmishWorld = _create_world(map, roster, {}, true, "EconomyWorld")
	var copied_roster: MatchRoster = world.get_roster()
	assert_not_null(copied_roster)
	if copied_roster != null:
		assert_true(copied_roster != roster, "world stores a roster copy")
		copied_roster.set_seed(1)
		assert_eq(world.get_roster().seed, 77, "mutating returned roster copy does not affect world")
	assert_eq(world.get_player_nation(2).nation_id, &"nation.ironvale", "roster slot nation applied")
	assert_eq(world.get_player_nation(3).nation_id, &"nation.thornwood")
	assert_eq(world.get_player_nation(4).nation_id, &"nation.dunescar")
	assert_eq(
		world.get_player_nation(1).nation_id,
		NationRegistry.get_default_player_nation_id(),
		"human slot without nation falls back to default"
	)
	assert_eq(_sorted_controller_ids(world), [2, 3, 4] as Array[int])
	for ai_id: int in [2, 3, 4]:
		var controller: SkirmishAiController = world.get_ai_controller(ai_id)
		assert_not_null(controller)
		if controller != null:
			assert_true(controller.is_enabled(), "AI controllers default enabled")
	var economy: Dictionary = world.get_economy()
	assert_eq(economy.size(), 4, "one economy per active player")
	var economy_ids: Array[int] = []
	for raw_key: Variant in economy.keys():
		economy_ids.append(int(raw_key))
	economy_ids.sort()
	assert_eq(economy_ids, [1, 2, 3, 4] as Array[int])
	assert_true(economy.get(1) != economy.get(2), "economies are distinct instances")
	assert_true(economy.get(2) != economy.get(3))
	assert_true(economy.get(3) != economy.get(4))
	# Isolate AI 2: disable 3 and 4, then verify only AI 2's side acts.
	var controller3: SkirmishAiController = world.get_ai_controller(3)
	var controller4: SkirmishAiController = world.get_ai_controller(4)
	if controller3 != null:
		controller3.set_enabled(false)
	if controller4 != null:
		controller4.set_enabled(false)
	var res_before: Dictionary = {}
	for player_id: int in [1, 2, 3, 4]:
		res_before[player_id] = world.get_player_resources(player_id).duplicate()
	# Human player 1 spends only from its own wallet.
	var camp1: BuildingEntity = _worker_trainer(world, 1)
	assert_not_null(camp1)
	if camp1 != null:
		var train: Dictionary = world.request_train(1, camp1.entity_id, &"unit.worker")
		assert_true(bool(train.get("ok", false)), "player 1 trains worker from its root building")
		var res1_after: Dictionary = world.get_player_resources(1)
		assert_true(
			_resource_total(res1_after) < _resource_total(res_before[1] as Dictionary),
			"player 1 spend reduces own resources"
		)
		for other_id: int in [2, 3, 4]:
			assert_eq(
				world.get_player_resources(other_id), res_before[other_id],
				"player %d wallet unaffected by player 1 spend" % other_id
			)
	var res3_before: Dictionary = world.get_player_resources(3).duplicate()
	var res4_before: Dictionary = world.get_player_resources(4).duplicate()
	_advance(world, 3.2)
	assert_true(_has_non_idle_worker(world, 2), "AI 2 assigns its own workers")
	assert_false(_has_non_idle_worker(world, 3), "disabled AI 3 workers stay idle")
	assert_false(_has_non_idle_worker(world, 4), "disabled AI 4 workers stay idle")
	assert_false(_has_non_idle_worker(world, 1), "human player 1 workers stay idle")
	assert_eq(world.get_player_resources(3), res3_before, "player 3 economy untouched")
	assert_eq(world.get_player_resources(4), res4_before, "player 4 economy untouched")
	assert_eq(world.get_buildings(3).size(), 1, "AI 3 built nothing while disabled")
	assert_eq(world.get_buildings(4).size(), 1, "AI 4 built nothing while disabled")
	var camp2: BuildingEntity = _town_center(world, 2)
	assert_not_null(camp2)
	var buildings2: Array[BuildingEntity] = world.get_buildings(2)
	assert_true(buildings2.size() >= 1)
	if camp2 != null:
		for building: BuildingEntity in buildings2:
			if building.definition != null and building.definition.building_id == &"building.town_center":
				continue
			assert_less_equal(
				_planar(building.global_position, camp2.global_position), 26.0,
				"AI 2 build plan stays near its own camp"
			)
			assert_eq(building.owner_player_id, 2, "AI 2 building owned by player 2")
	# Enabling AI 3 only activates player 3's economy/units.
	if controller3 != null:
		controller3.set_enabled(true)
	_advance(world, 3.2)
	assert_true(_has_non_idle_worker(world, 3), "enabled AI 3 assigns its own workers")
	assert_false(_has_non_idle_worker(world, 4), "AI 4 remains idle")
	assert_eq(world.get_player_resources(4), res4_before, "player 4 still untouched")
	# Explicit nations dict overrides roster slot nations while roster fills the rest.
	var override_roster: MatchRoster = MatchRoster.create_default(4, &"four", 77, &"ffa")
	assert_true(override_roster.set_slot_nation(2, &"nation.ironvale"))
	assert_true(override_roster.set_slot_nation(3, &"nation.thornwood"))
	var override_world := SkirmishWorld.new()
	override_world.name = "NationOverrideWorld"
	add_root_node(override_world)
	override_world.configure(
		map, {2: &"nation.aurelith", 4: "nation.dunescar"}, {}, override_roster
	)
	override_world.set_ai_enabled(false)
	override_world.start_match()
	override_world.set_physics_process(false)
	assert_eq(
		override_world.get_player_nation(2).nation_id, &"nation.aurelith",
		"explicit nations dict wins over roster slot nation"
	)
	assert_eq(
		override_world.get_player_nation(3).nation_id, &"nation.thornwood",
		"roster slot nation used when not explicitly overridden"
	)
	assert_eq(
		override_world.get_player_nation(4).nation_id, &"nation.dunescar",
		"explicit short-name nation string accepted"
	)


func test_legacy_no_roster_two_player_behavior_is_unchanged() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	var world := SkirmishWorld.new()
	world.name = "LegacyDefaultWorld"
	add_root_node(world)
	world.configure(map)
	world.start_match()
	world.set_physics_process(false)
	assert_null(world.get_roster())
	assert_eq(world.get_active_player_ids(), [1, 2] as Array[int])
	assert_true(world.is_active_player(1))
	assert_true(world.is_active_player(2))
	assert_false(world.is_active_player(3))
	assert_eq(world.get_player_team(1), 1)
	assert_eq(world.get_player_team(2), 2)
	assert_eq(world.get_player_team(3), 0)
	assert_true(world.is_hostile(1, 2))
	assert_true(world.is_hostile(2, 1))
	assert_false(world.is_hostile(1, 1))
	assert_false(world.is_hostile(1, 3))
	assert_false(world.is_hostile(3, 2))
	assert_false(world.is_hostile(3, 4))
	assert_eq(world.get_hostile_player_ids(1), [2] as Array[int])
	assert_eq(world.get_hostile_player_ids(2), [1] as Array[int])
	assert_eq(world.get_hostile_player_ids(3), [] as Array[int])
	assert_eq(world.get_allied_player_ids(1), [] as Array[int])
	assert_eq(world.get_opposing_player_id(), 2, "default opposing player keeps legacy default")
	assert_eq(world.get_opposing_player_id(1), 2)
	assert_eq(world.get_opposing_player_id(2), 1)
	assert_eq(world.get_opposing_player_id(3), 0)
	assert_eq(_sorted_controller_ids(world), [2] as Array[int], "legacy world creates only AI 2")
	var legacy_ai: SkirmishAiController = world.get_ai_controller()
	assert_not_null(legacy_ai)
	if legacy_ai != null:
		assert_eq(legacy_ai.get_player_id(), 2)
		assert_true(legacy_ai == world.get_ai_controller(2))
		assert_true(legacy_ai.is_enabled(), "legacy AI enabled by default")
	assert_null(world.get_ai_controller(1))
	assert_true(world.is_ai_player(2), "legacy AI slot reports AI while enabled")
	assert_false(world.is_ai_player(1))
	world.set_ai_enabled(false)
	assert_false(world.is_ai_player(2), "legacy is_ai_player follows legacy ai toggle")
	if legacy_ai != null:
		assert_false(legacy_ai.is_enabled(), "set_ai_enabled toggles legacy controller")
	for player_id: int in [1, 2]:
		var camp: BuildingEntity = _town_center(world, player_id)
		assert_not_null(camp, "town center exists for player %d" % player_id)
		if camp != null:
			var expected_spawn: Vector3 = (
				map.get_spawn_position() if player_id == 1 else map.get_opposing_spawn_position()
			)
			assert_less_equal(
				_planar(camp.global_position, expected_spawn), 0.01,
				"town center at expected spawn %d" % player_id
			)
		assert_eq(world.get_units(player_id).size(), 3, "legacy starting units %d" % player_id)
		assert_eq(world.get_buildings(player_id).size(), 1, "legacy starting buildings %d" % player_id)
	assert_eq(
		world.get_player_nation(1).nation_id,
		NationRegistry.get_default_player_nation_id(),
		"legacy default player nation unchanged"
	)
	assert_eq(
		world.get_player_nation(2).nation_id,
		NationRegistry.get_default_enemy_nation_id(),
		"legacy default enemy nation unchanged"
	)
	assert_eq(world.get_winner_player_id(), 0)
	assert_eq(world.get_winner_team_id(), 0)
	assert_false(world.is_player_eliminated(1))
	assert_false(world.is_player_eliminated(2))
	assert_false(world.is_match_over())
