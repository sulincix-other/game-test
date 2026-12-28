extends "res://tests/framework/test_case.gd"
## Headless integration tests for harvest logic in the real SkirmishWorld:
## sheep slaughter -> carcass -> butcher -> food, tree chop -> felled -> log
## pile -> wood, combat kills -> carcass, berry regrow, fish/ore depletion,
## parallel workers, persistence and AI wood/food runs.

const PLAYER: int = 1
const ENEMY: int = 2


func _create_world(ai_enabled: bool = false) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "TestHarvestWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(ai_enabled)
	world.start_match()
	world.set_physics_process(false)
	return world


func _ids(values: Array) -> Array[int]:
	var result: Array[int] = []
	for value: Variant in values:
		result.append(int(value))
	return result


func _planar(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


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


func _node_of_kind_near(world: SkirmishWorld, kind: StringName, from: Vector3) -> ResourceNodeEntity:
	var best: ResourceNodeEntity = null
	var best_distance: float = INF
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.resource_kind != kind:
			continue
		var distance: float = _planar(node.global_position, from)
		if distance < best_distance:
			best_distance = distance
			best = node
	return best


## Removes every resource node of [param deposit_kind] except [param keep_id]
## (trees are felled and their spawned log pile removed) so retarget tests can
## assert exact single-node yields.
func _remove_other_deposit_kind(world: SkirmishWorld, deposit_kind: StringName, keep_id: int) -> void:
	for node: ResourceNodeEntity in world.get_resource_nodes().duplicate():
		if node.entity_id == keep_id:
			continue
		if HarvestState.get_deposit_kind(node.get_gathered_kind()) != deposit_kind:
			continue
		if node.is_fellable():
			var pile: ResourceNodeEntity = world.handle_tree_felled(node)
			if pile != null:
				world.handle_resource_node_depleted(pile, 0)
		else:
			world.handle_resource_node_depleted(node, 0)


func _count_kind(world: SkirmishWorld, kind: StringName) -> int:
	var count: int = 0
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.resource_kind == kind:
			count += 1
	return count


func _advance_until(world: SkirmishWorld, predicate: Callable, max_steps: int, step: float = 0.1) -> int:
	var steps: int = 0
	while steps < max_steps and not world.is_match_over() and not bool(predicate.call()):
		world.advance(step)
		steps += 1
	return steps


# --- Sheep: slaughter -> carcass -> butcher -> food -------------------------

func test_sheep_slaughter_carcass_butcher_and_food_deposit() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var worker: SkirmishUnitEntity = _workers(world)[0]
	var sheep: ResourceNodeEntity = _node_of_kind_near(world, &"sheep", camp.global_position)
	assert_not_null(sheep)
	if sheep == null:
		return
	var sheep_id: int = sheep.entity_id
	var sheep_amount: int = sheep.get_max_amount()
	var start_food: int = int(world.get_player_resources(PLAYER)["food"])
	var kills: Array = []
	var strikes: Array = []
	var removed: Array[int] = []
	world.animal_killed.connect(func(node_id: int, kind: StringName, _pos: Vector3, by_combat: bool) -> void:
		kills.append([node_id, kind, by_combat]))
	world.harvest_strike.connect(func(node_id: int, _kind: StringName, strike_kind: StringName, hits_done: int, hits_total: int, _pos: Vector3) -> void:
		strikes.append([node_id, strike_kind, hits_done, hits_total]))
	world.entity_removed.connect(func(entity_id: int) -> void: removed.append(entity_id))
	worker.global_position = sheep.global_position + Vector3(1.2, 0.0, 0.0)
	world.snap_unit_to_ground(worker)
	assert_true(world.request_gather(PLAYER, _ids([worker.entity_id]), sheep.entity_id))
	assert_eq(worker.get_worker_task(), &"gather")
	var meat_before_death: bool = false
	var saw_alive_without_meat: bool = false
	var saw_carcass_butchering: bool = false
	var guard: int = 0
	while int(world.get_player_resources(PLAYER)["food"]) == start_food and guard < 400:
		world.advance(0.1)
		guard += 1
		if sheep.is_live_animal():
			if worker.get_carried_amount() > 0 or sheep.get_remaining() != sheep_amount:
				meat_before_death = true
			if sheep.get_stage_hits().x == 0:
				saw_alive_without_meat = true
		elif worker.get_carried_amount() > 0 and worker.get_carried_kind() == &"food":
			saw_carcass_butchering = true
	assert_false(meat_before_death, "no meat is taken or carried while the sheep is alive")
	assert_true(saw_alive_without_meat, "worker spent time on the live sheep before any meat")
	assert_true(saw_carcass_butchering, "worker auto-continued from slaughter to butchering the carcass")
	assert_true(int(world.get_player_resources(PLAYER)["food"]) > start_food, "butchered meat was delivered as food")
	assert_eq(kills.size(), 1, "animal_killed emitted exactly once")
	if kills.size() == 1:
		assert_eq(kills[0], [sheep_id, &"sheep", false], "slaughter kill payload")
	assert_true(strikes.size() >= 3, "at least three slaughter strikes were reported")
	if not strikes.is_empty():
		assert_eq(strikes[strikes.size() - 1], [sheep_id, &"slaughter", 3, 3], "last strike completes 3/3")
	assert_eq(sheep.get_stage(), HarvestState.STAGE_CARCASS, "sheep became a carcass, not removed")
	assert_eq(sheep.get_display_name(), "Sheep Carcass")
	assert_true(world.get_resource_nodes().has(sheep), "unharvested carcass stays in the world")
	assert_eq(world.get_entity_by_id(sheep_id), sheep)
	# Full butcher loop: carcass is emptied, removed once and all AoE2 sheep meat banked.
	# On depletion the Worker auto-retargets to the nearest same-kind food node;
	# stop it right after the final carcass delivery so the yield stays exact.
	_advance_until(world, func() -> bool: return removed.has(sheep_id), 3000)
	assert_true(removed.has(sheep_id), "emptied carcass is removed")
	assert_eq(removed.count(sheep_id), 1, "carcass removal emitted once")
	_advance_until(world, func() -> bool: return int(world.get_player_resources(PLAYER)["food"]) >= start_food + sheep_amount, 800)
	world.request_stop(PLAYER, _ids([worker.entity_id]))
	assert_eq(worker.get_worker_task(), &"idle", "worker stops when retargeting is cancelled after the carcass")
	assert_eq(worker.get_carried_amount(), 0)
	assert_eq(int(world.get_player_resources(PLAYER)["food"]), start_food + sheep_amount, "exactly the carcass meat was banked")
	assert_eq(kills.size(), 1, "carcass consumption never re-emits animal_killed")


# --- Tree: chop -> felled -> log pile -> collect -> wood --------------------

func test_tree_chop_fells_into_single_log_pile_then_wood_deposit() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var worker: SkirmishUnitEntity = _workers(world)[0]
	var tree: ResourceNodeEntity = _node_of_kind_near(world, &"tree", camp.global_position)
	assert_not_null(tree)
	if tree == null:
		return
	var tree_id: int = tree.entity_id
	var tree_amount: int = tree.get_remaining()
	var tree_variant: StringName = tree.get_variant()
	var tree_pos: Vector3 = tree.global_position
	var start_wood: int = int(world.get_player_resources(PLAYER)["wood"])
	var felled: Array = []
	var removed: Array[int] = []
	var spawned_ids: Array[int] = []
	var strikes: Array = []
	world.tree_felled.connect(func(node_id: int, pos: Vector3, variant: StringName) -> void:
		felled.append([node_id, pos, variant]))
	world.entity_removed.connect(func(entity_id: int) -> void: removed.append(entity_id))
	world.entity_spawned.connect(func(entity: Node3D) -> void:
		if entity is ResourceNodeEntity:
			spawned_ids.append((entity as ResourceNodeEntity).entity_id))
	world.harvest_strike.connect(func(node_id: int, kind: StringName, strike_kind: StringName, hits_done: int, hits_total: int, _pos: Vector3) -> void:
		strikes.append([node_id, kind, strike_kind, hits_done, hits_total]))
	worker.global_position = tree.global_position + Vector3(1.3, 0.0, 0.0)
	world.snap_unit_to_ground(worker)
	assert_true(world.request_gather(PLAYER, _ids([worker.entity_id]), tree.entity_id))
	var wood_before_fell: bool = false
	var guard: int = 0
	while world.get_entity_by_id(tree_id) != null and guard < 400:
		world.advance(0.1)
		guard += 1
		if tree.get_stage() == HarvestState.STAGE_STANDING:
			if worker.get_carried_amount() > 0 or int(world.get_player_resources(PLAYER)["wood"]) != start_wood:
				wood_before_fell = true
			if tree.get_remaining() != tree_amount:
				wood_before_fell = true
	assert_false(wood_before_fell, "a standing/chopped tree never yields or carries wood")
	assert_eq(felled.size(), 1, "tree_felled emitted exactly once")
	assert_true(removed.has(tree_id), "felled tree removed via entity_removed")
	if felled.size() == 1:
		assert_eq(int(felled[0][0]), tree_id)
		assert_eq(felled[0][2], tree_variant, "tree_felled carries the species variant")
		assert_less_equal(_planar(felled[0][1] as Vector3, tree_pos), 0.05, "tree_felled at the tree position")
	var logs: ResourceNodeEntity = null
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.resource_kind == &"logs":
			logs = node
	assert_not_null(logs, "a Log Pile spawned at the fall position")
	if logs == null:
		return
	assert_eq(_count_kind(world, &"logs"), 1, "exactly one log pile per felled tree")
	assert_true(spawned_ids.has(logs.entity_id), "log pile announced via entity_spawned")
	assert_eq(logs.get_display_name(), "Log Pile")
	assert_eq(logs.get_model_key(), &"resource.wood")
	assert_eq(logs.get_gathered_kind(), &"wood")
	assert_eq(logs.get_remaining(), tree_amount, "log pile carries the full species wood yield")
	assert_eq(logs.get_variant(), tree_variant)
	assert_less_equal(_planar(logs.global_position, tree_pos), 0.05, "log pile sits at the fall position")
	assert_eq(worker.get_task_target_id(), logs.entity_id, "chopper auto-retargeted to the log pile")
	assert_eq(worker.get_worker_task(), &"gather")
	assert_null(world.handle_tree_felled(tree), "re-felling a removed tree is rejected")
	assert_eq(_count_kind(world, &"logs"), 1, "no duplicate log pile from a repeated fell call")
	var saw_logs_carry: bool = false
	guard = 0
	while int(world.get_player_resources(PLAYER)["wood"]) == start_wood and guard < 600:
		world.advance(0.1)
		guard += 1
		if worker.get_carried_amount() > 0:
			assert_eq(worker.get_carried_kind(), &"wood")
			saw_logs_carry = true
	assert_true(saw_logs_carry, "worker carried wood collected from the log pile")
	assert_true(int(world.get_player_resources(PLAYER)["wood"]) > start_wood, "log pile wood deposited as wood")
	assert_true(logs.get_remaining() < tree_amount, "collecting logs depletes the pile")
	var chop_strikes: int = 0
	for entry: Array in strikes:
		if entry[2] == &"chop":
			chop_strikes += 1
			assert_eq(entry[1], &"tree")
			assert_true(int(entry[3]) >= 1 and int(entry[3]) <= int(entry[4]), "chop progress within bounds")
	assert_true(chop_strikes >= HarvestState.get_tree_chop_hits(tree_variant), "each chop hit reported once")
	assert_eq(felled.size(), 1, "collecting logs never re-emits tree_felled")


# --- Combat kill -> carcass -> butcher --------------------------------------

func test_combat_kill_turns_sheep_into_persistent_carcass_then_worker_butchers() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var worker: SkirmishUnitEntity = _workers(world)[0]
	var militia: SkirmishUnitEntity = _floor_units(world)[0]
	var sheep: ResourceNodeEntity = _node_of_kind_near(world, &"sheep", camp.global_position)
	var boar: ResourceNodeEntity = _node_of_kind_near(world, &"boar", camp.global_position)
	assert_not_null(sheep)
	assert_not_null(boar)
	if sheep == null or boar == null:
		return
	var sheep_id: int = sheep.entity_id
	var kills: Array = []
	var feed: Array = []
	world.animal_killed.connect(func(node_id: int, kind: StringName, _pos: Vector3, by_combat: bool) -> void:
		kills.append([node_id, kind, by_combat]))
	world.feedback.connect(func(player_id: int, message: String, _is_error: bool) -> void:
		if player_id == PLAYER:
			feed.append(message))
	# Wild game is attackable by either side; a claimed live sheep only by a
	# hostile nation (its owner's own units must slaughter it with a gather order).
	var enemy_militia: SkirmishUnitEntity = _floor_units(world, ENEMY)[0]
	assert_true(world.request_attack(ENEMY, _ids([enemy_militia.entity_id]), boar.entity_id), "enemy units may hunt game")
	world.request_stop(ENEMY, _ids([enemy_militia.entity_id]))
	assert_true(world.request_gather(PLAYER, _ids([worker.entity_id]), boar.entity_id), "live boar accepts a gather order (hunt)")
	world.request_stop(PLAYER, _ids([worker.entity_id]))
	assert_false(world.request_attack(PLAYER, _ids([militia.entity_id]), worker.entity_id), "own units stay invalid targets")
	# Give the sheep to ENEMY with an ENEMY militia standing equally close so
	# ownership hysteresis keeps it hostile while the PLAYER militia attacks.
	sheep.set_owner_player_id(ENEMY)
	enemy_militia.global_position = sheep.global_position + Vector3(-1.0, 0.0, 0.0)
	world.snap_unit_to_ground(enemy_militia)
	militia.global_position = sheep.global_position + Vector3(1.0, 0.0, 0.0)
	world.snap_unit_to_ground(militia)
	assert_true(world.request_attack(PLAYER, _ids([militia.entity_id]), sheep.entity_id), "militia can attack a hostile-owned sheep")
	assert_eq(militia.get_worker_task(), &"attack")
	_advance_until(world, func() -> bool: return sheep.get_stage() == HarvestState.STAGE_CARCASS, 200)
	assert_eq(sheep.get_stage(), HarvestState.STAGE_CARCASS, "militia strikes killed the sheep")
	assert_eq(kills.size(), 1, "combat kill emitted animal_killed once")
	if kills.size() == 1:
		assert_eq(kills[0], [sheep_id, &"sheep", true], "combat kill payload")
	assert_true(feed.has("Sheep slain."), "combat kill feedback: %s" % str(feed))
	assert_eq(militia.get_worker_task(), &"idle", "attackers stop once the animal is a carcass")
	assert_eq(sheep.get_remaining(), MapBiomeProfile.SHEEP_AMOUNT, "combat kill keeps the full meat yield")
	assert_eq(sheep.get_display_name(), "Sheep Carcass")
	assert_true(world.get_entity_by_id(sheep_id) == sheep, "carcass stays registered")
	assert_false(world.request_attack(PLAYER, _ids([militia.entity_id]), sheep.entity_id), "carcasses are not attack targets")
	# Carcasses persist: no arbitrary decay while unharvested.
	for _step: int in range(300):
		world.advance(0.1)
	assert_true(sheep.is_carcass() and sheep.is_alive() and sheep.get_remaining() == MapBiomeProfile.SHEEP_AMOUNT, "carcass persists after 30 s idle")
	# A worker can now butcher the combat carcass and bank food.
	var start_food: int = int(world.get_player_resources(PLAYER)["food"])
	worker.global_position = sheep.global_position + Vector3(1.2, 0.0, 0.0)
	world.snap_unit_to_ground(worker)
	assert_true(world.request_gather(PLAYER, _ids([worker.entity_id]), sheep.entity_id), "carcass accepts gather order")
	_advance_until(world, func() -> bool: return int(world.get_player_resources(PLAYER)["food"]) > start_food, 400)
	assert_true(int(world.get_player_resources(PLAYER)["food"]) > start_food, "butchered combat carcass banks food")
	assert_true(sheep.get_remaining() < MapBiomeProfile.SHEEP_AMOUNT, "butchering removes meat from the carcass")


# --- Wild game: boar fights back, deer flees, both become carcasses ---------

func test_wild_boar_fights_back_while_hunted_and_deer_flees_before_dying() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var workers: Array[SkirmishUnitEntity] = _workers(world)
	var hunter: SkirmishUnitEntity = workers[0]
	var boar: ResourceNodeEntity = _node_of_kind_near(world, &"boar", camp.global_position)
	var deer: ResourceNodeEntity = _node_of_kind_near(world, &"deer", camp.global_position)
	assert_not_null(boar)
	assert_not_null(deer)
	if boar == null or deer == null:
		return
	var boar_start: Vector3 = boar.global_position
	var boar_kills: Array = []
	world.animal_killed.connect(func(node_id: int, kind: StringName, _pos: Vector3, by_combat: bool) -> void:
		if kind == &"boar":
			boar_kills.append([node_id, by_combat]))
	var start_health: float = hunter.get_health()
	hunter.global_position = boar.global_position + Vector3(1.2, 0.0, 0.0)
	world.snap_unit_to_ground(hunter)
	assert_true(world.request_gather(PLAYER, _ids([hunter.entity_id]), boar.entity_id))
	_advance_until(world, func() -> bool: return boar.get_stage() == HarvestState.STAGE_CARCASS, 300)
	assert_eq(boar.get_stage(), HarvestState.STAGE_CARCASS, "8 worker strikes kill the 80 HP boar")
	assert_true(hunter.is_alive(), "worker survives the boar's counter-attacks")
	assert_true(hunter.get_health() < start_health, "boar fought back while being hunted (hp %.1f)" % hunter.get_health())
	assert_eq(boar.get_remaining(), MapBiomeProfile.BOAR_AMOUNT, "boar carcass holds the full AoE2 boar meat")
	assert_eq(boar.get_display_name(), "Boar Carcass")
	assert_less_equal(_planar(boar.global_position, boar_start), 0.001, "boar never moves from its home")
	assert_eq(boar_kills.size(), 1)
	if boar_kills.size() == 1:
		assert_eq(boar_kills[0], [boar.entity_id, false], "worker hunt is not a combat kill")
	var health_after_kill: float = hunter.get_health()
	for _step: int in range(20):
		world.advance(0.1)
	assert_almost_eq(hunter.get_health(), health_after_kill, 0.001, "dead boar deals no further damage")
	_advance_until(world, func() -> bool: return hunter.get_carried_amount() > 0, 200)
	assert_true(hunter.get_carried_amount() > 0, "hunter auto-continues butchering the boar carcass")
	assert_eq(hunter.get_carried_kind(), &"food")
	# Deer: skittish, flees while alive, then its carcass stays put and is harvested.
	var deer_start: Vector3 = deer.global_position
	var deer_hunter: SkirmishUnitEntity = workers[1]
	deer_hunter.global_position = deer.global_position
	world.snap_unit_to_ground(deer_hunter)
	assert_true(world.request_gather(PLAYER, _ids([deer_hunter.entity_id]), deer.entity_id))
	var max_flee: float = 0.0
	var guard: int = 0
	while deer.get_stage() == HarvestState.STAGE_ALIVE and guard < 600:
		world.advance(0.1)
		guard += 1
		max_flee = maxf(max_flee, _planar(deer.global_position, deer_start))
	assert_eq(deer.get_stage(), HarvestState.STAGE_CARCASS, "deer was hunted down at its leash")
	assert_greater(max_flee, 1.0, "deer fled before being killed")
	assert_eq(deer.get_display_name(), "Deer Carcass")
	assert_eq(deer.get_remaining(), MapBiomeProfile.DEER_AMOUNT)
	var carcass_pos: Vector3 = deer.global_position
	for _step: int in range(15):
		world.advance(0.1)
	assert_less_equal(_planar(deer.global_position, carcass_pos), 0.001, "dead deer carcass never flees")
	_advance_until(world, func() -> bool: return deer_hunter.get_carried_amount() > 0, 200)
	assert_true(deer_hunter.get_carried_amount() > 0, "deer hunter butchers the carcass")
	assert_eq(deer_hunter.get_carried_kind(), &"food")


# --- Berry bush: picked clean, stays, regrows after timer -------------------

func test_berry_bush_is_picked_depletes_then_regrows_without_dying() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var worker: SkirmishUnitEntity = _workers(world)[0]
	var bush: ResourceNodeEntity = _node_of_kind_near(world, &"berry", camp.global_position)
	assert_not_null(bush)
	if bush == null:
		return
	var bush_id: int = bush.entity_id
	var full_amount: int = bush.get_max_amount()
	var start_food: int = int(world.get_player_resources(PLAYER)["food"])
	var depleted: Array = []
	var regrown: Array = []
	var removed: Array[int] = []
	var feed: Array[String] = []
	# Lambda captures of primitives are by value in GDScript; use a holder array.
	var depleted_at: Array[float] = [-1.0]
	world.feedback.connect(func(player_id: int, message: String, _is_error: bool) -> void:
		if player_id == PLAYER:
			feed.append(message))
	world.berry_bush_depleted.connect(func(node_id: int, pos: Vector3) -> void:
		depleted_at[0] = world._world_sim_time
		depleted.append([node_id, pos]))
	world.berry_bush_regrown.connect(func(node_id: int, pos: Vector3) -> void:
		regrown.append([node_id, pos]))
	world.entity_removed.connect(func(entity_id: int) -> void: removed.append(entity_id))
	assert_eq(bush.take(full_amount - 6), full_amount - 6, "picking leaves 6 berries for the worker")
	assert_eq(bush.get_remaining(), 6)
	worker.global_position = bush.global_position + Vector3(1.2, 0.0, 0.0)
	world.snap_unit_to_ground(worker)
	assert_true(world.request_gather(PLAYER, _ids([worker.entity_id]), bush.entity_id))
	_advance_until(world, func() -> bool: return bush.get_stage() == HarvestState.STAGE_REGROWING, 200)
	assert_eq(bush.get_stage(), HarvestState.STAGE_REGROWING, "picked-clean bush starts regrowing")
	assert_eq(depleted.size(), 1, "berry_bush_depleted emitted once")
	assert_true(feed.has(HarvestState.BERRY_DEPLETED_FEEDBACK), "berry depleted feedback: %s" % str(feed))
	assert_eq(world.get_entity_by_id(bush_id), bush, "bush entity stays alive in the registry")
	assert_false(removed.has(bush_id), "picking never removes the bush")
	assert_false(world.get_resource_nodes().has(bush), "regrowing bush is not offered as a resource")
	assert_false(bush.is_selectable())
	assert_eq(bush.get_resource_kind(), &"berry")
	assert_false(world.request_gather(PLAYER, _ids([worker.entity_id]), bush.entity_id), "regrowing bush rejects gather orders")
	_advance_until(world, func() -> bool: return int(world.get_player_resources(PLAYER)["food"]) >= start_food + 6, 600)
	assert_eq(int(world.get_player_resources(PLAYER)["food"]), start_food + 6, "last 6 berries banked as food")
	# The regrowing bush is no longer a target: the Worker either auto-retargets
	# to a replacement food node or idles; stop it so regrow timing stays clean.
	world.advance(0.2)
	assert_true(worker.get_task_target_id() != bush_id, "worker leaves the regrowing bush")
	world.request_stop(PLAYER, _ids([worker.entity_id]))
	assert_eq(worker.get_worker_task(), &"idle", "worker stops once its regrowing bush is abandoned")
	assert_greater(depleted_at[0], 0.0, "berry_bush_depleted timestamp captured")
	# Measure the regrow timer from the depletion event, not from delivery.
	var edge_margin: float = 1.0
	while true:
		var elapsed: float = world._world_sim_time - depleted_at[0]
		var until_edge: float = HarvestState.REGROW_SECONDS - edge_margin - elapsed
		if until_edge <= 0.0:
			break
		world.advance(minf(0.1, until_edge))
	assert_eq(bush.get_stage(), HarvestState.STAGE_REGROWING, "bush still regrowing before 45 s")
	assert_eq(regrown.size(), 0)
	var regrow_guard: int = 0
	while bush.get_stage() != HarvestState.STAGE_INTACT and regrow_guard < 100:
		world.advance(0.1)
		regrow_guard += 1
	assert_eq(bush.get_stage(), HarvestState.STAGE_INTACT, "bush regrows after 45 s")
	assert_eq(regrown.size(), 1, "berry_bush_regrown emitted once")
	assert_eq(bush.get_remaining(), full_amount, "regrown bush has its full berry amount")
	assert_true(world.get_resource_nodes().has(bush), "regrown bush available to workers/AI again")
	assert_true(bush.is_alive() and bush.is_selectable())
	assert_true(world.request_gather(PLAYER, _ids([worker.entity_id]), bush.entity_id), "regrown bush accepts a new gather order")
	world.request_stop(PLAYER, _ids([worker.entity_id]))
	assert_eq(regrown.size(), 1)
	world.advance(2.0)
	assert_eq(regrown.size(), 1, "regrow event never repeats while ripe")


# --- Fish, ore, starter stacks: existing depletion rules stay intact --------

func test_fish_ore_and_starter_stacks_follow_stage_rules() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var workers: Array[SkirmishUnitEntity] = _workers(world)
	var worker: SkirmishUnitEntity = workers[0]
	var feed: Array = []
	world.feedback.connect(func(player_id: int, message: String, _is_error: bool) -> void:
		if player_id == PLAYER:
			feed.append(message))
	var fish: ResourceNodeEntity = world.get_resource_nodes().filter(
		func(node: ResourceNodeEntity) -> bool: return node.resource_kind == &"fish")[0] as ResourceNodeEntity
	# Land workers are still rejected on fish; fishing boats still net shoals.
	assert_false(world.request_gather(PLAYER, _ids([worker.entity_id]), fish.entity_id))
	assert_true(feed.has("Only fishing boats can gather fish."), "land worker fish feedback")
	assert_eq(worker.get_worker_task(), &"idle", "rejected fish order leaves the land worker idle")
	var boat: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.fishing_boat", fish.global_position)
	assert_not_null(boat)
	if boat == null:
		return
	assert_true(boat.is_naval() and boat.is_worker())
	var fish_start: int = fish.get_remaining()
	assert_true(world.request_gather(PLAYER, _ids([boat.entity_id]), fish.entity_id))
	_advance_until(world, func() -> bool: return boat.get_carried_amount() > 0, 200)
	assert_true(fish.get_remaining() < fish_start, "netting depletes the fish shoal")
	assert_eq(boat.get_carried_kind(), &"food", "fishing boat carries food")
	var stone: ResourceNodeEntity = _node_of_kind_near(world, &"stone", camp.global_position)
	assert_not_null(stone)
	if stone != null:
		assert_false(world.request_gather(PLAYER, _ids([boat.entity_id]), stone.entity_id), "fishing boat rejected on ore")
		assert_true(feed.has("Fishing boats can only gather fish."), "fishing boat ore feedback")
	# Mining strikes deplete the rock and remove it; 4 ore is still delivered.
	stone.take(stone.get_remaining() - 4)
	var stone_before: int = int(world.get_player_resources(PLAYER)["stone"])
	var stone_id: int = stone.entity_id
	worker.global_position = stone.global_position + Vector3(1.6, 0.0, 0.0)
	world.snap_unit_to_ground(worker)
	assert_true(world.request_gather(PLAYER, _ids([worker.entity_id]), stone.entity_id))
	_advance_until(world, func() -> bool: return world.get_entity_by_id(stone_id) == null, 300)
	assert_null(world.get_entity_by_id(stone_id), "depleted stone node is removed")
	_advance_until(world, func() -> bool: return int(world.get_player_resources(PLAYER)["stone"]) >= stone_before + 4, 1200)
	world.request_stop(PLAYER, _ids([worker.entity_id]))
	assert_eq(int(world.get_player_resources(PLAYER)["stone"]), stone_before + 4, "mined stone delivered (retarget cancelled)")
	# Starter wood stacks are already-felled bundles: no chopping stage needed.
	var stack: ResourceNodeEntity = _node_of_kind_near(world, &"wood", camp.global_position)
	assert_not_null(stack)
	if stack != null:
		var stack_start: int = stack.get_remaining()
		var wood_before: int = int(world.get_player_resources(PLAYER)["wood"])
		worker.global_position = stack.global_position + Vector3(1.6, 0.0, 0.0)
		world.snap_unit_to_ground(worker)
		assert_true(world.request_gather(PLAYER, _ids([worker.entity_id]), stack.entity_id))
		_advance_until(world, func() -> bool: return stack.get_remaining() < stack_start, 100)
		assert_true(stack.get_remaining() < stack_start, "collecting bundles depletes the starter stack")
		_advance_until(world, func() -> bool: return int(world.get_player_resources(PLAYER)["wood"]) > wood_before, 400)
		assert_true(int(world.get_player_resources(PLAYER)["wood"]) > wood_before, "bundle wood delivered")


# --- Parallel workers: no double kills, no double yield ---------------------

func test_parallel_workers_share_one_carcass_and_one_log_pile_without_double_yield() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var workers: Array[SkirmishUnitEntity] = _workers(world)
	var kills: Array = []
	var felled: Array = []
	var removed: Array[int] = []
	world.animal_killed.connect(func(node_id: int, kind: StringName, _pos: Vector3, by_combat: bool) -> void:
		kills.append([node_id, kind, by_combat]))
	world.tree_felled.connect(func(node_id: int, _pos: Vector3, _variant: StringName) -> void:
		felled.append(node_id))
	world.entity_removed.connect(func(entity_id: int) -> void: removed.append(entity_id))
	# Two workers slaughter and butcher one sheep carcass.
	var sheep: ResourceNodeEntity = _node_of_kind_near(world, &"sheep", camp.global_position)
	assert_not_null(sheep)
	if sheep == null:
		return
	var sheep_id: int = sheep.entity_id
	# Isolate the carcass: no other food node exists, so depleted-node auto-
	# retarget cannot add yield from a second node and idle assertions stay exact.
	_remove_other_deposit_kind(world, &"food", sheep_id)
	var start_food: int = int(world.get_player_resources(PLAYER)["food"])
	for index: int in range(2):
		workers[index].global_position = sheep.global_position + Vector3(1.0 + 0.4 * float(index), 0.0, 0.0)
		world.snap_unit_to_ground(workers[index])
	assert_true(world.request_gather(PLAYER, _ids([workers[0].entity_id, workers[1].entity_id]), sheep_id))
	_advance_until(world, func() -> bool: return sheep.is_live_animal() == false, 300)
	assert_eq(sheep.get_stage(), HarvestState.STAGE_CARCASS, "two workers felled the sheep together")
	assert_eq(kills.size(), 1, "one slaughter event even with two workers")
	_advance_until(world, func() -> bool: return removed.has(sheep_id), 3000)
	_advance_until(world, func() -> bool: return int(world.get_player_resources(PLAYER)["food"]) >= start_food + MapBiomeProfile.SHEEP_AMOUNT, 1000)
	world.request_stop(PLAYER, _ids([workers[0].entity_id, workers[1].entity_id]))
	assert_eq(removed.count(sheep_id), 1, "carcass removed exactly once")
	assert_eq(kills.size(), 1, "two butchers never cause a second kill event")
	var food_gained: int = int(world.get_player_resources(PLAYER)["food"]) - start_food
	assert_eq(food_gained, MapBiomeProfile.SHEEP_AMOUNT, "two butchers bank exactly the carcass meat (got %d)" % food_gained)
	for worker: SkirmishUnitEntity in workers:
		assert_eq(worker.get_carried_amount(), 0, "butchers end empty after the carcass is gone")
	# One tree accepts exactly one chopper; once felled, both workers collect
	# from the single shared log pile.
	var tree: ResourceNodeEntity = _node_of_kind_near(world, &"tree", camp.global_position)
	assert_not_null(tree)
	if tree == null:
		return
	var tree_id: int = tree.entity_id
	var tree_amount: int = tree.get_remaining()
	_remove_other_deposit_kind(world, &"wood", tree_id)
	felled.clear()
	var start_wood: int = int(world.get_player_resources(PLAYER)["wood"])
	for index: int in range(2):
		workers[index].global_position = tree.global_position + Vector3(1.1 + 0.4 * float(index), 0.0, 0.0)
		world.snap_unit_to_ground(workers[index])
	assert_true(world.request_gather(PLAYER, _ids([workers[0].entity_id, workers[1].entity_id]), tree_id))
	assert_eq(workers[0].get_task_target_id(), tree_id, "closest worker is assigned to chop the tree")
	assert_true(workers[1].get_task_target_id() != tree_id, "second worker is not assigned to the occupied tree")
	_advance_until(world, func() -> bool: return world.get_entity_by_id(tree_id) == null, 400)
	assert_eq(felled.size(), 1, "two choppers emit tree_felled once")
	var logs: ResourceNodeEntity = null
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.resource_kind == &"logs":
			logs = node
	assert_not_null(logs, "one log pile appeared")
	if logs == null:
		return
	var logs_id: int = logs.entity_id
	assert_eq(_count_kind(world, &"logs"), 1, "parallel choppers spawn only one log pile")
	assert_eq(logs.get_remaining(), tree_amount, "log pile keeps exactly the tree yield")
	assert_eq(workers[0].get_task_target_id(), logs_id, "first chopper retargeted to log pile")
	assert_true(workers[1].get_task_target_id() != logs_id, "idle second worker did not auto-retarget from the tree")
	# Log piles are not trees: both workers can share the same pile.
	assert_true(world.request_gather(PLAYER, _ids([workers[0].entity_id, workers[1].entity_id]), logs_id), "both workers ordered to the shared log pile")
	assert_eq(workers[0].get_task_target_id(), logs_id, "first worker gathers logs")
	assert_eq(workers[1].get_task_target_id(), logs_id, "second worker joins the log pile")
	_advance_until(world, func() -> bool: return world.get_entity_by_id(logs_id) == null, 5000)
	assert_null(world.get_entity_by_id(logs_id), "log pile depleted by both workers")
	_advance_until(world, func() -> bool: return int(world.get_player_resources(PLAYER)["wood"]) >= start_wood + tree_amount, 1000)
	world.request_stop(PLAYER, _ids([workers[0].entity_id, workers[1].entity_id]))
	var wood_gained: int = int(world.get_player_resources(PLAYER)["wood"]) - start_wood
	assert_eq(wood_gained, tree_amount, "log pile yields exactly the tree amount (got %d of %d)" % [wood_gained, tree_amount])
	assert_eq(removed.count(logs_id), 1, "log pile removed once")
	assert_eq(felled.size(), 1, "no extra tree_felled while collecting logs")
	assert_eq(kills.size(), 1, "sheep kill count unaffected by tree work")


# --- AI compatibility -------------------------------------------------------

func test_ai_wood_and_food_runs_work_with_harvest_stages() -> void:
	var world: SkirmishWorld = await _create_world(true)
	var camp: BuildingEntity = _town_center(world, ENEMY)
	assert_not_null(camp)
	var saw_wood_target: bool = false
	var saw_food_target: bool = false
	var saw_logs_or_carcass: bool = false
	var saw_chopped_tree: bool = false
	var saw_carcass_butcher: bool = false
	# Track banked totals at deposit time (AI may spend in the same tick); a
	# Dictionary is captured by reference by the signal lambdas.
	var peaks: Dictionary = {"wood": 0, "food": 0}
	world.resources_changed.connect(func(player_id: int, wood: int, _stone: int, _gold: int) -> void:
		if player_id == ENEMY:
			peaks["wood"] = maxi(int(peaks["wood"]), wood))
	world.food_changed.connect(func(player_id: int, food: int) -> void:
		if player_id == ENEMY:
			peaks["food"] = maxi(int(peaks["food"]), food))
	for _step: int in range(600):
		world.advance(0.1)
		if world.is_match_over():
			break
		for node: ResourceNodeEntity in world.get_resource_nodes():
			if node.resource_kind == &"logs" or node.is_carcass():
				saw_logs_or_carcass = true
			if node.resource_kind == &"tree" and node.get_stage_hits().x > 0:
				saw_chopped_tree = true
		for unit: SkirmishUnitEntity in _workers(world, ENEMY):
			var task: StringName = unit.get_worker_task()
			if task != &"gather" and task != &"deliver":
				continue
			var target: ResourceNodeEntity = world.get_resource_node_by_id(unit.get_task_target_id())
			if target == null:
				continue
			var gathered: StringName = target.get_gathered_kind()
			if gathered == &"wood":
				saw_wood_target = true
			elif gathered == &"food" or target.resource_kind == &"sheep" or target.resource_kind == &"berry":
				saw_food_target = true
			if target.is_carcass() and unit.get_carried_kind() == &"food" and unit.get_carried_amount() > 0:
				saw_carcass_butcher = true
	assert_false(world.is_match_over(), "match stays live during the AI economy run")
	assert_true(saw_wood_target, "AI assigned a worker to wood (tree/stack/log pile)")
	assert_true(saw_food_target, "AI assigned a worker to food (sheep/berry/carcass)")
	assert_greater(float(int(peaks["food"])), 100.0, "AI food deposit rose above the starting 100")
	assert_greater(float(int(peaks["wood"])), 0.0, "AI banked wood deposits (spent immediately on its build order)")
	assert_true(saw_logs_or_carcass or saw_chopped_tree, "AI run worked the new stages (carcass, log pile or chop progress)")
	assert_true(saw_carcass_butcher, "AI worker butchered a carcass for food")
	assert_true(_workers(world, ENEMY).size() >= 2, "AI keeps its workforce alive through harvest stages")
	for unit: SkirmishUnitEntity in _workers(world, ENEMY):
		assert_false(unit.is_naval(), "AI never turns its land workers into boats")
