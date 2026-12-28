extends "res://tests/framework/test_case.gd"
## Headless integration tests for Phase 2 sheep domestication in the real
## SkirmishWorld: nearest-nation ownership tick, worker carrying/dropping,
## ownership enforcement on gather/attack, input routing and multi-player-safe
## active-player iteration.

const PLAYER: int = 1
const ENEMY: int = 2


class MultiPlayerWorld extends SkirmishWorld:
	func get_active_player_ids() -> Array[int]:
		var ids: Array[int] = [3, 1, 2]
		return ids

	func is_hostile(first_player_id: int, second_player_id: int) -> bool:
		if first_player_id <= 0 or second_player_id <= 0:
			return false
		return first_player_id == 3 or second_player_id == 3

	func get_player_display_name(player_id: int) -> String:
		match player_id:
			1:
				return "Alpha"
			2:
				return "Beta"
			3:
				return "Gamma"
		return "Player %d" % player_id

	func get_player_team_color(player_id: int) -> Color:
		match player_id:
			1:
				return Color(0.2, 0.45, 0.95)
			2:
				return Color(0.9, 0.25, 0.2)
			3:
				return Color(0.2, 0.8, 0.3)
		return TeamColors.get_team_color(player_id)


class FakeCommandWorld extends Node3D:
	var gather_calls: Array = []
	var carry_calls: Array = []

	func request_gather(player_id: int, worker_ids: Array[int], node_entity_id: int) -> bool:
		var copied_workers: Array[int] = []
		copied_workers.assign(worker_ids)
		gather_calls.append([player_id, copied_workers, node_entity_id])
		return true

	func request_carry_sheep(player_id: int, worker_ids: Array[int], sheep_entity_id: int) -> bool:
		var copied_workers: Array[int] = []
		copied_workers.assign(worker_ids)
		carry_calls.append([player_id, copied_workers, sheep_entity_id])
		return true


class FakeGatherOnlyWorld extends Node3D:
	var gather_calls: Array = []

	func request_gather(player_id: int, worker_ids: Array[int], node_entity_id: int) -> bool:
		var copied_workers: Array[int] = []
		copied_workers.assign(worker_ids)
		gather_calls.append([player_id, copied_workers, node_entity_id])
		return true


class FakeTarget extends RefCounted:
	var entity_id: int = 0
	var owner_player_id: int = 0
	var kind: StringName = &"resource_node"
	var resource_kind: StringName = &"sheep"
	var live_animal: bool = true
	var display_name: String = "Sheep"

	func get_entity_kind() -> StringName:
		return kind

	func get_resource_kind() -> StringName:
		return resource_kind

	func is_live_animal() -> bool:
		return live_animal

	func get_display_name() -> String:
		return display_name


class FakeUnit extends RefCounted:
	var entity_id: int = 0
	var owner_player_id: int = 1


class FakeSelection extends SkirmishSelection:
	var own_units: Array = []
	var worker_ids: Array[int] = []

	func get_owned_units(_player_id: int) -> Array:
		return own_units

	func get_owned_worker_ids(_player_id: int) -> Array[int]:
		return worker_ids


class RoutingInputController extends SkirmishInputController:
	var picked_target: Variant = null

	func pick_entity(_screen_position: Vector2) -> Variant:
		return picked_target


func _create_world(ai_enabled: bool = false) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "TestSheepWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(ai_enabled)
	world.start_match()
	world.set_physics_process(false)
	return world


func _create_multi_world() -> MultiPlayerWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := MultiPlayerWorld.new()
	world.name = "TestSheepMultiWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(false)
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


func _sheep_nodes(world: SkirmishWorld) -> Array[ResourceNodeEntity]:
	var result: Array[ResourceNodeEntity] = []
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.resource_kind == &"sheep":
			result.append(node)
	return result


func _place_unit(world: SkirmishWorld, unit: SkirmishUnitEntity, target: Vector3) -> void:
	unit.global_position = Vector3(target.x, world._ground_height_at(target.x, target.z), target.z)
	world.snap_unit_to_ground(unit)


func _place_sheep(world: SkirmishWorld, sheep: ResourceNodeEntity, target: Vector3) -> void:
	sheep.global_position = Vector3(target.x, world._ground_height_at(target.x, target.z), target.z)
	sheep.set_home_position(sheep.global_position)


func _is_open_arena_spot(
	world: SkirmishWorld, x: float, z: float, camps: Array[BuildingEntity]
) -> bool:
	if not world._is_resource_position_dry(x, z):
		return false
	if world.is_water_position(x, z, 0.05) or world.is_position_blocked_by_wall(x, z, 0.4):
		return false
	for camp: BuildingEntity in camps:
		if camp != null and _planar(camp.global_position, Vector3(x, 0.0, z)) < 12.0:
			return false
	for ring: int in range(12):
		var angle: float = TAU * float(ring) / 12.0
		for radius: float in [2.0, 3.5, 5.0]:
			var px: float = x + cos(angle) * radius
			var pz: float = z + sin(angle) * radius
			if not world._is_resource_position_dry(px, pz):
				return false
			if world.is_water_position(px, pz, 0.05) or world.is_position_blocked_by_wall(px, pz, 0.4):
				return false
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if _planar(node.global_position, Vector3(x, 0.0, z)) < 4.0:
			return false
	for player_id: int in [PLAYER, ENEMY]:
		for unit: SkirmishUnitEntity in world.get_units(player_id):
			if _planar(unit.global_position, Vector3(x, 0.0, z)) < 11.5:
				return false
	return true


## Finds dry, unblocked open ground far (> 12 m) from both starting camps so
## ownership tests can control player distances explicitly.
func _find_arena(world: SkirmishWorld) -> Vector3:
	var camps: Array[BuildingEntity] = [_town_center(world, PLAYER), _town_center(world, ENEMY)]
	var bounds: Rect2 = world.get_bounds()
	var z: float = bounds.position.y + 5.0
	while z <= bounds.end.y - 5.0:
		var x: float = bounds.position.x + 5.0
		while x <= bounds.end.x - 5.0:
			if _is_open_arena_spot(world, x, z, camps):
				return Vector3(x, world._ground_height_at(x, z), z)
			x += 1.0
		z += 1.0
	return Vector3(INF, 0.0, 0.0)


func _find_water_point(world: SkirmishWorld) -> Vector3:
	var bounds: Rect2 = world.get_bounds()
	var z: float = bounds.position.y + 2.0
	while z <= bounds.end.y - 2.0:
		var x: float = bounds.position.x + 2.0
		while x <= bounds.end.x - 2.0:
			if world.is_water_position(x, z, 0.25):
				return Vector3(x, world.get_water_level(), z)
			x += 1.0
		z += 1.0
	return Vector3(INF, 0.0, 0.0)


func _nearest_owned_distance(world: SkirmishWorld, player_id: int, from: Vector3) -> float:
	var best: float = INF
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.is_alive():
			best = minf(best, _planar(from, building.global_position))
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_alive():
			best = minf(best, _planar(from, unit.global_position))
	return best if is_finite(best) else -1.0


func _expected_owner(world: SkirmishWorld, sheep: ResourceNodeEntity, player_ids: Array[int]) -> int:
	var distances: Dictionary = {}
	for player_id: int in player_ids:
		var nearest: float = _nearest_owned_distance(world, player_id, sheep.global_position)
		if nearest >= 0.0:
			distances[player_id] = nearest
	return LivestockRules.choose_owner(0, distances)


func _advance_until(world: SkirmishWorld, predicate: Callable, max_steps: int = 200, step: float = 0.1) -> bool:
	for _index: int in range(max_steps):
		if bool(predicate.call()):
			return true
		world.advance(step)
	return bool(predicate.call())


## Moves a worker next to a neutral arena sheep and orders a carry; advances
## until the sheep rests on the worker's shoulders.
func _carry_on_worker(
	world: SkirmishWorld, sheep: ResourceNodeEntity, worker: SkirmishUnitEntity
) -> bool:
	if not world.request_carry_sheep(worker.owner_player_id, _ids([worker.entity_id]), sheep.entity_id):
		return false
	var picked: bool = _advance_until(
		world, func() -> bool: return world.is_sheep_carried(sheep.entity_id), 40, 0.05
	)
	return picked and worker.is_carrying_sheep()


## Runs the first ownership tick so the six map sheep settle with their camps
## before an arena test starts capturing ownership signals/feedback.
func _settle_initial_ownership(world: SkirmishWorld) -> void:
	world.advance(LivestockRules.OWNERSHIP_TICK_INTERVAL + 0.05)


# --- Ownership tick ----------------------------------------------------------

func test_ownership_tick_claims_nearest_and_stays_stable() -> void:
	var world: SkirmishWorld = await _create_world()
	var sheep_nodes: Array[ResourceNodeEntity] = _sheep_nodes(world)
	assert_eq(sheep_nodes.size(), 8, "test valley starts with eight sheep")
	# Relocate every sheep into a controlled ring near one of the two camps so
	# the test does not depend on the generated resource layout (near/far bands).
	var camps: Array[BuildingEntity] = [_town_center(world, PLAYER), _town_center(world, ENEMY)]
	for index: int in range(sheep_nodes.size()):
		var camp: BuildingEntity = camps[index % 2]
		var angle: float = TAU * float(index) / float(sheep_nodes.size())
		var radius: float = camp.get_footprint_radius() + 2.2
		var hip: Vector3 = world.get_building_by_id(camp.entity_id).global_position
		_place_sheep(world, sheep_nodes[index], hip + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius))
	for sheep: ResourceNodeEntity in sheep_nodes:
		sheep.set_owner_player_id(0)
		assert_eq(sheep.get_owner_player_id(), 0, "spawned sheep start neutral")
		assert_eq(world.get_livestock_owner(sheep.entity_id), 0, "helper reports neutral")
	var changes: Array = []
	world.livestock_owner_changed.connect(
		func(sheep_id: int, previous: int, current: int) -> void:
			changes.append([sheep_id, previous, current])
	)
	var feed: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		feed.append([player_id, message, is_error]))
	world.advance(LivestockRules.OWNERSHIP_TICK_INTERVAL + 0.05)
	assert_eq(changes.size(), sheep_nodes.size(), "first tick claims every sheep near a camp")
	var expected_owned: Dictionary = {}
	var active_ids: Array[int] = [PLAYER, ENEMY]
	for sheep: ResourceNodeEntity in sheep_nodes:
		var owner_id: int = sheep.get_owner_player_id()
		assert_true(owner_id == PLAYER or owner_id == ENEMY, "sheep %d claimed by a player" % sheep.entity_id)
		assert_eq(owner_id, _expected_owner(world, sheep, active_ids),
			"sheep %d claimed by nearest nation" % sheep.entity_id)
		assert_eq(world.get_livestock_owner(sheep.entity_id), owner_id, "helper mirrors entity owner")
		expected_owned[owner_id] = int(expected_owned.get(owner_id, 0)) + 1
		assert_true(world.get_owned_sheep_ids(owner_id).has(sheep.entity_id), "owned list includes sheep")
		assert_false(world.is_sheep_carried(sheep.entity_id), "fresh sheep is not carried")
		assert_eq(world.get_carrying_worker_id(sheep.entity_id), 0, "no carrier yet")
	var owned_by_player: Array[int] = world.get_owned_sheep_ids(PLAYER)
	var owned_by_enemy: Array[int] = world.get_owned_sheep_ids(ENEMY)
	assert_eq(owned_by_player.size(), int(expected_owned.get(PLAYER, 0)), "player owned list size")
	assert_eq(owned_by_enemy.size(), int(expected_owned.get(ENEMY, 0)), "enemy owned list size")
	assert_eq(owned_by_player.size() + owned_by_enemy.size(), 8, "ownership partitions all sheep")
	var sorted_player: Array[int] = owned_by_player.duplicate()
	sorted_player.sort()
	assert_eq(owned_by_player, sorted_player, "owned sheep ids are sorted")
	for sheep_id: int in owned_by_player:
		assert_false(owned_by_enemy.has(sheep_id), "a sheep has exactly one owner")
	var player_claims: int = 0
	var enemy_claims: int = 0
	for entry: Array in feed:
		if String(entry[1]) == "Your nation claims a sheep.":
			if int(entry[0]) == PLAYER:
				player_claims += 1
			elif int(entry[0]) == ENEMY:
				enemy_claims += 1
	assert_eq(player_claims, owned_by_player.size(), "player claim feedback count")
	assert_eq(enemy_claims, owned_by_enemy.size(), "enemy claim feedback count")
	# Non-sheep helper queries stay neutral.
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.resource_kind != &"sheep":
			assert_eq(world.get_livestock_owner(node.entity_id), 0, "non-sheep reports owner 0")
			break
	assert_eq(world.get_livestock_owner(999999), 0, "unknown id reports owner 0")
	# Stability: 60 simulated seconds with idle units must not flip ownership.
	var snapshot: Array = []
	for sheep: ResourceNodeEntity in sheep_nodes:
		snapshot.append(sheep.get_owner_player_id())
	changes.clear()
	for _step: int in range(600):
		world.advance(0.1)
	assert_eq(changes.size(), 0, "no ownership flicker across 600 ticks: %s" % str(changes))
	var after: Array = []
	for sheep: ResourceNodeEntity in sheep_nodes:
		after.append(sheep.get_owner_player_id())
	assert_eq(after, snapshot, "ownership snapshot unchanged after 60 s")


func test_neutral_sheep_out_of_radius_kept_then_claimed_by_nearby_unit() -> void:
	var world: SkirmishWorld = await _create_world()
	_settle_initial_ownership(world)
	var arena: Vector3 = _find_arena(world)
	assert_true(is_finite(arena.x), "open arena exists on test valley")
	if not is_finite(arena.x):
		return
	var sheep: ResourceNodeEntity = _sheep_nodes(world)[0]
	_place_sheep(world, sheep, arena)
	sheep.set_owner_player_id(0)
	var changes: Array = []
	world.livestock_owner_changed.connect(
		func(sheep_id: int, previous: int, current: int) -> void:
			changes.append([sheep_id, previous, current])
	)
	var feed: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		feed.append([player_id, message, is_error]))
	world.advance(LivestockRules.OWNERSHIP_TICK_INTERVAL + 0.05)
	assert_eq(sheep.get_owner_player_id(), 0, "sheep outside every claim radius stays wild")
	assert_eq(changes.size(), 0, "no ownership signal outside radius")
	var worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	var worker_home: Vector3 = worker.global_position
	_place_unit(world, worker, arena + Vector3(2.5, 0.0, 0.0))
	world.advance(LivestockRules.OWNERSHIP_TICK_INTERVAL + 0.05)
	assert_eq(sheep.get_owner_player_id(), PLAYER, "nearby player worker claims neutral sheep")
	assert_eq(world.get_livestock_owner(sheep.entity_id), PLAYER, "helper reports new owner")
	assert_eq(changes, [[sheep.entity_id, 0, PLAYER]], "owner change signal emitted once")
	assert_true(feed.has([PLAYER, "Your nation claims a sheep.", false]), "new owner feedback")
	assert_true(world.get_owned_sheep_ids(PLAYER).has(sheep.entity_id), "owned list updated")
	# Owner leaves the radius: no rival within radius -> current owner kept.
	_place_unit(world, worker, worker_home)
	world.advance(LivestockRules.OWNERSHIP_TICK_INTERVAL * 2.0)
	assert_eq(sheep.get_owner_player_id(), PLAYER, "out-of-radius sheep keeps its current owner")
	assert_eq(changes.size(), 1, "no signal when owner stays")


func test_steal_respects_hysteresis_and_reclaims_when_owner_leaves_radius() -> void:
	var world: SkirmishWorld = await _create_world()
	_settle_initial_ownership(world)
	var arena: Vector3 = _find_arena(world)
	assert_true(is_finite(arena.x), "open arena exists")
	if not is_finite(arena.x):
		return
	var sheep: ResourceNodeEntity = _sheep_nodes(world)[0]
	_place_sheep(world, sheep, arena)
	sheep.set_owner_player_id(PLAYER)
	var changes: Array = []
	var tracked_id: int = sheep.entity_id
	world.livestock_owner_changed.connect(
		func(sheep_id: int, previous: int, current: int) -> void:
			if sheep_id == tracked_id:
				changes.append([sheep_id, previous, current])
	)
	var feed: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		feed.append([player_id, message, is_error]))
	var player_worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	var enemy_worker: SkirmishUnitEntity = _workers(world, ENEMY)[0]
	var player_home: Vector3 = player_worker.global_position
	var enemy_home: Vector3 = enemy_worker.global_position
	_place_unit(world, player_worker, arena + Vector3(2.0, 0.0, 0.0))
	_place_unit(world, enemy_worker, arena - Vector3(6.0, 0.0, 0.0))
	world.advance(LivestockRules.OWNERSHIP_TICK_INTERVAL + 0.05)
	assert_eq(sheep.get_owner_player_id(), PLAYER, "far rival cannot steal")
	assert_eq(changes.size(), 0, "no steal event while far")
	# Rival is closer (1.0 vs 2.0) but inside hysteresis margin (1.0 + 1.25 > 2.0).
	_place_unit(world, enemy_worker, arena + Vector3(1.0, 0.0, 0.0))
	world.advance(LivestockRules.OWNERSHIP_TICK_INTERVAL + 0.05)
	assert_eq(sheep.get_owner_player_id(), PLAYER, "hysteresis keeps owner against marginal lead")
	assert_eq(changes.size(), 0, "hysteresis blocks steal signal")
	# Rival clearly closer (0.6 + 1.25 <= 2.0) -> steal.
	_place_unit(world, enemy_worker, arena - Vector3(0.6, 0.0, 0.0))
	world.advance(LivestockRules.OWNERSHIP_TICK_INTERVAL + 0.05)
	assert_eq(sheep.get_owner_player_id(), ENEMY, "clear lead steals the sheep")
	assert_eq(changes, [[sheep.entity_id, PLAYER, ENEMY]], "steal signal payload")
	assert_true(feed.has([ENEMY, "Your nation claims a sheep.", false]), "thief claim feedback")
	assert_true(feed.has([PLAYER, "A sheep was claimed by Player 2.", false]), "previous owner notified")
	# Current owner leaves claim radius entirely; remaining rival re-claims.
	_place_unit(world, enemy_worker, enemy_home)
	world.advance(LivestockRules.OWNERSHIP_TICK_INTERVAL + 0.05)
	assert_eq(sheep.get_owner_player_id(), PLAYER, "abandoned sheep is re-claimed by player in radius")
	assert_eq(changes.size(), 2, "re-claim emits a second signal")
	assert_eq(changes[1], [sheep.entity_id, ENEMY, PLAYER], "re-claim payload")
	assert_true(feed.has([ENEMY, "A sheep was claimed by Player 1.", false]), "old owner notified of re-claim")
	_place_unit(world, player_worker, player_home)


func test_owner_signal_tint_and_carried_owner_sticks_to_carrier() -> void:
	var world: SkirmishWorld = await _create_world()
	_settle_initial_ownership(world)
	var arena: Vector3 = _find_arena(world)
	assert_true(is_finite(arena.x), "open arena exists")
	if not is_finite(arena.x):
		return
	var sheep: ResourceNodeEntity = _sheep_nodes(world)[0]
	_place_sheep(world, sheep, arena)
	sheep.set_owner_player_id(0)
	var node_changes: Array = []
	sheep.owner_changed.connect(func(_node: ResourceNodeEntity, previous: int, current: int) -> void:
		node_changes.append([previous, current]))
	var changes: Array = []
	world.livestock_owner_changed.connect(
		func(sheep_id: int, previous: int, current: int) -> void:
			changes.append([sheep_id, previous, current])
	)
	var feed: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		feed.append([player_id, message, is_error]))
	var worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	var militia: SkirmishUnitEntity = _floor_units(world, ENEMY)[0]
	_place_unit(world, worker, arena + Vector3(2.5, 0.0, 0.0))
	world.advance(LivestockRules.OWNERSHIP_TICK_INTERVAL + 0.05)
	assert_eq(sheep.get_owner_player_id(), PLAYER, "worker claims neutral sheep")
	assert_eq(node_changes, [[0, PLAYER]], "entity owner_changed emitted")
	assert_eq(changes, [[sheep.entity_id, 0, PLAYER]], "world signal emitted")
	var root: Node3D = sheep.get_visual_root()
	assert_not_null(root, "sheep VisualRoot exists")
	if root != null:
		assert_greater(float(TeamColorApplier.get_recolored_mesh_count(root)), 0.0, "owned sheep tinted")
		assert_not_null(TeamColorApplier.get_base_marker(root), "owned sheep has ground marker")
	# Pick the sheep up; an enemy standing right next to the carrier cannot claim it.
	_place_unit(world, worker, arena + Vector3(1.2, 0.0, 0.0))
	assert_true(world.request_carry_sheep(PLAYER, _ids([worker.entity_id]), sheep.entity_id))
	assert_true(_advance_until(
		world, func() -> bool: return world.is_sheep_carried(sheep.entity_id), 40, 0.05
	), "worker picks up friendly sheep")
	_place_unit(world, militia, worker.global_position + Vector3(0.4, 0.0, 0.0))
	var carried_changes: int = changes.size()
	world.advance(LivestockRules.OWNERSHIP_TICK_INTERVAL + 0.05)
	assert_true(world.is_sheep_carried(sheep.entity_id), "still carried next tick")
	assert_eq(sheep.get_owner_player_id(), PLAYER, "carried sheep stays with carrier's player")
	assert_eq(changes.size(), carried_changes, "no ownership signal while carried")
	assert_false(
		world.request_attack(ENEMY, _ids([militia.entity_id]), sheep.entity_id),
		"carried sheep is not an attack target"
	)
	assert_false(
		world.request_gather(PLAYER, _ids([_workers(world, ENEMY)[0].entity_id]), sheep.entity_id),
		"carried sheep is not gatherable"
	)
	assert_true(
		feed.is_empty() or not feed.has([ENEMY, "Your nation claims a sheep.", false]),
		"enemy never claims a carried sheep"
	)


func test_multi_player_active_ids_hostility_names_and_tint() -> void:
	var world: MultiPlayerWorld = await _create_multi_world()
	_settle_initial_ownership(world)
	var arena: Vector3 = _find_arena(world)
	assert_true(is_finite(arena.x), "open arena exists")
	if not is_finite(arena.x):
		return
	var sheep: ResourceNodeEntity = _sheep_nodes(world)[0]
	_place_sheep(world, sheep, arena)
	sheep.set_owner_player_id(0)
	var changes: Array = []
	world.livestock_owner_changed.connect(
		func(sheep_id: int, previous: int, current: int) -> void:
			changes.append([sheep_id, previous, current])
	)
	var feed: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		feed.append([player_id, message, is_error]))
	var third_worker: SkirmishUnitEntity = _workers(world, ENEMY)[0]
	var third_home: Vector3 = third_worker.global_position
	third_worker.set_owner_player_id(3)
	var second_worker: SkirmishUnitEntity = _workers(world, ENEMY)[0]
	assert_not_null(second_worker, "enemy keeps one worker after player 3 takes the other")
	_place_unit(world, third_worker, arena + Vector3(2.0, 0.0, 0.0))
	world.advance(LivestockRules.OWNERSHIP_TICK_INTERVAL + 0.05)
	assert_eq(sheep.get_owner_player_id(), 3, "third player from get_active_player_ids claims sheep")
	assert_eq(world.get_owned_sheep_ids(3), [sheep.entity_id], "third player's owned list")
	assert_eq(changes, [[sheep.entity_id, 0, 3]], "third player claim signal")
	assert_true(feed.has([3, "Your nation claims a sheep.", false]), "third player claim feedback")
	var root: Node3D = sheep.get_visual_root()
	assert_not_null(root, "sheep VisualRoot exists")
	if root != null:
		assert_greater(
			float(TeamColorApplier.get_recolored_mesh_count(root)), 0.0,
			"custom player 3 team color applied"
		)
		assert_not_null(TeamColorApplier.get_base_marker(root), "player 3 ground marker exists")
	# Player 1 is hostile to player 3 under the custom is_hostile().
	var player_worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	var player_militia: SkirmishUnitEntity = _floor_units(world, PLAYER)[0]
	_place_unit(world, player_worker, arena + Vector3(2.5, 0.0, -2.0))
	assert_false(
		world.request_carry_sheep(PLAYER, _ids([player_worker.entity_id]), sheep.entity_id),
		"hostile third-player sheep cannot be carried"
	)
	assert_true(
		feed.has([PLAYER, "That sheep belongs to another nation.", true]),
		"hostile carry rejection feedback"
	)
	assert_false(
		world.request_gather(PLAYER, _ids([player_worker.entity_id]), sheep.entity_id),
		"hostile third-player sheep cannot be gathered"
	)
	assert_true(
		world.request_attack(PLAYER, _ids([player_militia.entity_id]), sheep.entity_id),
		"hostile live sheep can be attacked"
	)
	world.request_stop(PLAYER, _ids([player_militia.entity_id]))
	# Player 2 is an ally of player 1 under the custom is_hostile(): friendly rules.
	sheep.set_owner_player_id(ENEMY)
	assert_false(
		world.request_attack(PLAYER, _ids([player_militia.entity_id]), sheep.entity_id),
		"allied live sheep is not an attack target"
	)
	assert_true(
		world.request_gather(PLAYER, _ids([player_worker.entity_id]), sheep.entity_id),
		"allied live sheep may be slaughtered"
	)
	world.request_stop(PLAYER, _ids([player_worker.entity_id]))
	assert_true(
		world.request_carry_sheep(PLAYER, _ids([player_worker.entity_id]), sheep.entity_id),
		"allied sheep may be carried"
	)
	world.request_stop(PLAYER, _ids([player_worker.entity_id]))
	# Steal reports the custom display name of the claiming player.
	_place_unit(world, third_worker, third_home)
	sheep.set_owner_player_id(PLAYER)
	_place_unit(world, player_worker, arena + Vector3(2.0, 0.0, 0.0))
	_place_unit(world, second_worker, arena - Vector3(0.5, 0.0, 0.0))
	world.advance(LivestockRules.OWNERSHIP_TICK_INTERVAL + 0.05)
	assert_eq(sheep.get_owner_player_id(), ENEMY, "player 2 steals with clear lead")
	assert_true(
		feed.has([PLAYER, "A sheep was claimed by Beta.", false]),
		"custom display name used in loss feedback: %s" % str(feed)
	)


# --- Carrying ----------------------------------------------------------------

func _stage_carry(
	world: SkirmishWorld, arena: Vector3, wool: ResourceNodeEntity, worker: SkirmishUnitEntity
) -> void:
	_place_sheep(world, wool, arena)
	wool.set_owner_player_id(0)
	_place_unit(world, worker, arena + Vector3(2.2, 0.0, 0.0))


func test_carry_pickup_follows_carrier_slows_and_leaves_world_lists() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world)
	assert_true(is_finite(arena.x), "open arena exists")
	if not is_finite(arena.x):
		return
	var sheep: ResourceNodeEntity = _sheep_nodes(world)[0]
	var worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	var other_worker: SkirmishUnitEntity = _workers(world, PLAYER)[1]
	_stage_carry(world, arena, sheep, worker)
	var changes: Array = []
	world.livestock_owner_changed.connect(
		func(sheep_id: int, previous: int, current: int) -> void:
			changes.append([sheep_id, previous, current])
	)
	var base_speed: float = worker.get_move_speed()
	assert_true(
		world.request_carry_sheep(PLAYER, _ids([worker.entity_id]), sheep.entity_id),
		"neutral live sheep accepts carry order"
	)
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_CARRY, "worker enters carry task")
	assert_eq(worker.get_task_target_id(), sheep.entity_id, "carry target is the sheep")
	assert_true(worker.get_move_speed() > base_speed * 0.99, "approach speed is not reduced yet")
	assert_false(
		world.request_carry_sheep(PLAYER, _ids([other_worker.entity_id]), sheep.entity_id),
		"sheep already targeted for carry rejects duplicate request"
	)
	var picked: bool = _advance_until(
		world, func() -> bool: return world.is_sheep_carried(sheep.entity_id), 40, 0.05
	)
	assert_true(picked, "worker reaches and picks up the sheep")
	assert_true(worker.is_carrying_sheep(), "carrier reports carrying")
	assert_eq(worker.get_carried_sheep_id(), sheep.entity_id, "carrier stores sheep id")
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_IDLE, "carrier is idle while holding sheep")
	assert_true(world.is_sheep_carried(sheep.entity_id), "world reports carried")
	assert_eq(world.get_carrying_worker_id(sheep.entity_id), worker.entity_id, "world reports carrier id")
	assert_eq(sheep.get_carrier_entity_id(), worker.entity_id, "entity carrier id set")
	assert_true(sheep.get_carrier() == worker, "entity carrier node set")
	assert_eq(sheep.get_behavior_mode(), &"carried", "sheep animates in carried mode")
	assert_eq(sheep.get_owner_player_id(), PLAYER, "neutral sheep claimed by carrier on pickup")
	assert_eq(changes, [[sheep.entity_id, 0, PLAYER]], "pickup claim emits world signal")
	assert_true(
		absf(worker.get_move_speed() - base_speed * LivestockRules.CARRY_SPEED_MULTIPLIER) < 0.001,
		"carrying reduces worker move speed by 0.8x"
	)
	assert_true(sheep.global_position.distance_to(worker.global_position) < 0.001, "carried sheep mirrors carrier")
	assert_false(world.get_resource_nodes().has(sheep), "carried sheep excluded from resource nodes")
	assert_false(world.get_selectables().has(sheep), "carried sheep excluded from selectables")
	assert_false(sheep.is_selectable(), "carried sheep not selectable")
	assert_false(
		world.request_carry_sheep(PLAYER, _ids([worker.entity_id]), sheep.entity_id),
		"already carried sheep rejects carry order"
	)


func test_carry_move_syncs_each_tick_and_drops_at_facing_offset_on_arrival() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world)
	assert_true(is_finite(arena.x), "open arena exists")
	if not is_finite(arena.x):
		return
	var sheep: ResourceNodeEntity = _sheep_nodes(world)[0]
	var worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	_stage_carry(world, arena, sheep, worker)
	assert_true(_carry_on_worker(world, sheep, worker), "worker picks up neutral sheep")
	var target: Vector3 = arena - Vector3(3.0, 0.0, 0.0)
	assert_true(world._is_resource_position_dry(target.x, target.z), "move target is dry")
	assert_true(world.request_move(PLAYER, _ids([worker.entity_id]), target), "carrying worker accepts move")
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_MOVE, "worker walks move task")
	var carried_ticks: int = 0
	var guard: int = 0
	while world.is_sheep_carried(sheep.entity_id) and guard < 120:
		world.advance(0.05)
		guard += 1
		if world.is_sheep_carried(sheep.entity_id):
			carried_ticks += 1
			assert_true(
				sheep.global_position.distance_to(worker.global_position) < 0.01,
				"carried sheep position mirrors carrier every tick"
			)
			assert_true(
				absf(sheep.global_rotation.y - worker.global_rotation.y) < 0.001,
				"carried sheep yaw mirrors carrier every tick"
			)
	assert_greater(float(carried_ticks), 1.0, "carried sheep was transported over multiple ticks")
	assert_false(world.is_sheep_carried(sheep.entity_id), "arrival drops the sheep")
	assert_eq(worker.get_carried_sheep_id(), 0, "carrier link cleared on drop")
	assert_eq(world.get_carrying_worker_id(sheep.entity_id), 0, "world carrier id cleared")
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_IDLE, "worker idles after drop")
	assert_true(world.get_resource_nodes().has(sheep), "dropped sheep returns to resource nodes")
	assert_true(world.get_selectables().has(sheep), "dropped sheep selectable again")
	assert_true(sheep.is_selectable(), "dropped sheep entity selectable")
	assert_eq(sheep.get_owner_player_id(), PLAYER, "dropped sheep owned by carrier")
	var expected_drop: Vector3 = LivestockRules.get_drop_position(
		worker.global_position, worker.global_rotation.y, LivestockRules.CARRY_DROP_DISTANCE
	)
	assert_true(
		_planar(sheep.global_position, expected_drop) < 0.05,
		"drop sits in front of carrier at CARRY_DROP_DISTANCE"
	)
	assert_true(
		absf(_planar(sheep.global_position, worker.global_position) - LivestockRules.CARRY_DROP_DISTANCE) < 0.05,
		"drop distance matches contract constant"
	)
	assert_true(
		sheep.get_home_position().distance_to(sheep.global_position) < 0.001,
		"drop position becomes new wander home"
	)
	assert_true(
		absf(sheep.global_position.y - world._ground_height_at(sheep.global_position.x, sheep.global_position.z)) < 0.05,
		"drop is snapped to ground height"
	)
	world.advance(LivestockRules.OWNERSHIP_TICK_INTERVAL + 0.05)
	assert_eq(sheep.get_owner_player_id(), PLAYER, "owner kept after dropping outside claim radius")


func test_request_stop_drops_carried_sheep_at_carrier_feet_offset() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world)
	assert_true(is_finite(arena.x), "open arena exists")
	if not is_finite(arena.x):
		return
	var sheep: ResourceNodeEntity = _sheep_nodes(world)[0]
	var worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	_stage_carry(world, arena, sheep, worker)
	assert_true(_carry_on_worker(world, sheep, worker), "worker picks up sheep")
	var far_target: Vector3 = arena - Vector3(3.0, 0.0, 0.0)
	assert_true(world.request_move(PLAYER, _ids([worker.entity_id]), far_target))
	world.advance(0.1)
	assert_true(world.is_sheep_carried(sheep.entity_id), "still carried while walking")
	var stop_pos: Vector3 = worker.global_position
	var stop_yaw: float = worker.global_rotation.y
	assert_true(world.request_stop(PLAYER, _ids([worker.entity_id])), "stop accepted")
	assert_false(world.is_sheep_carried(sheep.entity_id), "stop drops the sheep immediately")
	assert_eq(worker.get_carried_sheep_id(), 0, "carried link cleared by stop")
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_IDLE, "worker idle after stop")
	assert_true(world.get_resource_nodes().has(sheep), "dropped sheep back in world lists")
	var expected_drop: Vector3 = LivestockRules.get_drop_position(
		stop_pos, stop_yaw, LivestockRules.CARRY_DROP_DISTANCE
	)
	assert_true(_planar(sheep.global_position, expected_drop) < 0.05, "stop drop offset matches facing")
	assert_true(sheep.get_home_position().distance_to(sheep.global_position) < 0.001, "stop drop re-homes sheep")
	assert_eq(sheep.get_owner_player_id(), PLAYER, "stop drop keeps owner")


func test_new_carry_order_drops_first_sheep_then_picks_up_second() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world)
	assert_true(is_finite(arena.x), "open arena exists")
	if not is_finite(arena.x):
		return
	var first: ResourceNodeEntity = _sheep_nodes(world)[0]
	var second: ResourceNodeEntity = _sheep_nodes(world)[1]
	var worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	_stage_carry(world, arena, first, worker)
	assert_true(_carry_on_worker(world, first, worker), "worker picks up first sheep")
	var second_spot: Vector3 = arena + Vector3(0.0, 0.0, 1.5)
	assert_true(world._is_resource_position_dry(second_spot.x, second_spot.z), "second sheep spot is dry")
	_place_sheep(world, second, second_spot)
	second.set_owner_player_id(0)
	var worker_pos: Vector3 = worker.global_position
	var worker_yaw: float = worker.global_rotation.y
	var expected_drop: Vector3 = LivestockRules.get_drop_position(
		worker_pos, worker_yaw, LivestockRules.CARRY_DROP_DISTANCE
	)
	assert_true(
		world.request_carry_sheep(PLAYER, _ids([worker.entity_id]), second.entity_id),
		"second carry order accepted"
	)
	assert_false(world.is_sheep_carried(first.entity_id), "first sheep dropped by new carry order")
	assert_eq(worker.get_carried_sheep_id(), 0, "carrier hands freed before fetching second")
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_CARRY, "worker approaches second sheep")
	assert_eq(worker.get_task_target_id(), second.entity_id, "new carry target is second sheep")
	assert_true(world.get_resource_nodes().has(first), "dropped first sheep is a world node again")
	assert_true(_planar(first.global_position, expected_drop) < 0.05, "first sheep dropped in front of worker")
	assert_true(first.get_home_position().distance_to(first.global_position) < 0.001, "first sheep re-homed")
	assert_eq(first.get_owner_player_id(), PLAYER, "dropped first sheep stays player owned")
	var picked_second: bool = _advance_until(
		world, func() -> bool: return world.is_sheep_carried(second.entity_id), 60, 0.05
	)
	assert_true(picked_second, "worker picks up second sheep")
	assert_true(world.is_sheep_carried(second.entity_id), "second sheep carried")
	assert_eq(worker.get_carried_sheep_id(), second.entity_id, "carrier holds second sheep")
	assert_eq(second.get_owner_player_id(), PLAYER, "neutral second sheep claimed on pickup")
	assert_false(world.is_sheep_carried(first.entity_id), "first sheep stays dropped")
	assert_true(world.get_resource_nodes().has(first), "first sheep remains in world lists")


func test_worker_death_drops_carried_sheep_at_last_position() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world)
	assert_true(is_finite(arena.x), "open arena exists")
	if not is_finite(arena.x):
		return
	var sheep: ResourceNodeEntity = _sheep_nodes(world)[0]
	var worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	_stage_carry(world, arena, sheep, worker)
	assert_true(_carry_on_worker(world, sheep, worker), "worker picks up sheep")
	var death_pos: Vector3 = worker.global_position
	worker.get_state().apply_damage(worker.get_max_health() + 500.0)
	assert_false(world.get_units(PLAYER).has(worker), "dead carrier removed from roster")
	assert_false(world.is_sheep_carried(sheep.entity_id), "sheep dropped when carrier dies")
	assert_eq(world.get_carrying_worker_id(sheep.entity_id), 0, "carrier id cleared on death")
	assert_true(world.get_resource_nodes().has(sheep), "dropped sheep back in resource nodes")
	assert_true(sheep.get_stage() == ResourceNodeEntity.STAGE_ALIVE, "sheep survives carrier death")
	assert_eq(sheep.get_owner_player_id(), PLAYER, "dropped sheep stays owned by carrier's player")
	assert_true(
		_planar(sheep.global_position, death_pos) <= LivestockRules.CARRY_DROP_DISTANCE + 0.05,
		"death drop lands beside the carrier's last position"
	)
	assert_true(
		sheep.get_home_position().distance_to(sheep.global_position) < 0.001,
		"death drop re-homes the sheep"
	)


# --- Ownership enforcement on gather / attack / carry eligibility ------------

func test_hostile_sheep_rejected_for_carry_and_gather_with_feedback() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world)
	assert_true(is_finite(arena.x), "open arena exists")
	if not is_finite(arena.x):
		return
	var sheep: ResourceNodeEntity = _sheep_nodes(world)[0]
	_place_sheep(world, sheep, arena)
	sheep.set_owner_player_id(ENEMY)
	var player_worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	_place_unit(world, player_worker, arena + Vector3(2.2, 0.0, 0.0))
	var enemy_worker: SkirmishUnitEntity = _workers(world, ENEMY)[0]
	var feed: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		feed.append([player_id, message, is_error]))
	assert_false(
		world.request_carry_sheep(PLAYER, _ids([player_worker.entity_id]), sheep.entity_id),
		"hostile-owned sheep rejects carry order"
	)
	assert_eq(feed, [[PLAYER, "That sheep belongs to another nation.", true]], "carry rejection feedback")
	assert_eq(player_worker.get_worker_task(), SkirmishUnitEntity.TASK_IDLE, "rejected worker stays idle")
	assert_false(sheep.is_carried(), "rejected sheep not carried")
	feed.clear()
	assert_false(
		world.request_gather(PLAYER, _ids([player_worker.entity_id]), sheep.entity_id),
		"hostile-owned live sheep rejects gather/slaughter"
	)
	assert_true(
		feed.has([PLAYER, "That sheep belongs to another nation.", true]),
		"gather rejection feedback"
	)
	assert_eq(player_worker.get_worker_task(), SkirmishUnitEntity.TASK_IDLE, "worker not tasked on rejection")
	# Owner may slaughter and carry its own sheep.
	assert_true(
		world.request_gather(ENEMY, _ids([enemy_worker.entity_id]), sheep.entity_id),
		"owner may slaughter its own live sheep"
	)
	world.request_stop(ENEMY, _ids([enemy_worker.entity_id]))
	assert_true(
		world.request_carry_sheep(ENEMY, _ids([enemy_worker.entity_id]), sheep.entity_id),
		"owner may carry its own live sheep"
	)
	world.request_stop(ENEMY, _ids([enemy_worker.entity_id]))
	# Neutral live sheep stay open to everyone for both gather and carry.
	sheep.set_owner_player_id(0)
	assert_true(
		world.request_gather(PLAYER, _ids([player_worker.entity_id]), sheep.entity_id),
		"neutral live sheep accepts gather order"
	)
	world.request_stop(PLAYER, _ids([player_worker.entity_id]))
	assert_true(
		world.request_carry_sheep(PLAYER, _ids([player_worker.entity_id]), sheep.entity_id),
		"neutral live sheep accepts carry order"
	)
	world.request_stop(PLAYER, _ids([player_worker.entity_id]))


func test_non_worker_naval_and_dead_units_rejected_for_carry() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world)
	assert_true(is_finite(arena.x), "open arena exists")
	if not is_finite(arena.x):
		return
	var sheep: ResourceNodeEntity = _sheep_nodes(world)[0]
	_place_sheep(world, sheep, arena)
	sheep.set_owner_player_id(0)
	var worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	var spare_worker: SkirmishUnitEntity = _workers(world, PLAYER)[1]
	var militia: SkirmishUnitEntity = _floor_units(world, PLAYER)[0]
	_place_unit(world, worker, arena + Vector3(2.2, 0.0, 0.0))
	_place_unit(world, militia, arena + Vector3(2.6, 0.0, 0.4))
	assert_false(
		world.request_carry_sheep(PLAYER, _ids([militia.entity_id]), sheep.entity_id),
		"combat unit cannot carry a sheep"
	)
	assert_eq(militia.get_worker_task(), SkirmishUnitEntity.TASK_IDLE, "militia stays idle")
	assert_true(
		world.request_carry_sheep(PLAYER, _ids([militia.entity_id, worker.entity_id]), sheep.entity_id),
		"mixed selection picks the eligible worker"
	)
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_CARRY, "worker chosen from mixed selection")
	assert_eq(militia.get_worker_task(), SkirmishUnitEntity.TASK_IDLE, "militia ignored in mixed selection")
	world.request_stop(PLAYER, _ids([worker.entity_id]))
	var water_point: Vector3 = _find_water_point(world)
	if is_finite(water_point.x):
		var boat: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.fishing_boat", water_point)
		assert_not_null(boat, "fishing boat spawned on water")
		if boat != null:
			assert_true(boat.is_worker() and boat.is_naval(), "boat is a naval worker")
			assert_false(
				world.request_carry_sheep(PLAYER, _ids([boat.entity_id]), sheep.entity_id),
				"naval worker cannot carry sheep"
			)
			assert_eq(boat.get_worker_task(), SkirmishUnitEntity.TASK_IDLE, "boat stays idle")
			assert_true(
				world.request_carry_sheep(PLAYER, _ids([boat.entity_id, worker.entity_id]), sheep.entity_id),
				"mixed land/naval selection picks land worker"
			)
			assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_CARRY, "land worker chosen over boat")
			world.request_stop(PLAYER, _ids([worker.entity_id]))
	spare_worker.get_state().apply_damage(spare_worker.get_max_health() + 100.0)
	world.advance(0.05)
	assert_false(
		world.request_carry_sheep(PLAYER, _ids([spare_worker.entity_id]), sheep.entity_id),
		"dead worker cannot carry"
	)
	assert_false(sheep.is_carried(), "sheep remains free after rejected requests")


func _dry_spot_near(
	world: SkirmishWorld, center: Vector3, avoid: Array[ResourceNodeEntity]
) -> Vector3:
	for radius: float in [1.8, 2.2, 2.6, 3.0]:
		for index: int in range(16):
			var angle: float = TAU * float(index) / 16.0
			var candidate := Vector3(center.x + cos(angle) * radius, center.y, center.z + sin(angle) * radius)
			if not world._is_resource_position_dry(candidate.x, candidate.z):
				continue
			if world.is_water_position(candidate.x, candidate.z, 0.05):
				continue
			if world.is_position_blocked_by_wall(candidate.x, candidate.z, 0.3):
				continue
			var clear: bool = true
			for other: ResourceNodeEntity in avoid:
				if other != null and _planar(other.global_position, candidate) < 0.9:
					clear = false
					break
			if clear:
				return Vector3(candidate.x, world._ground_height_at(candidate.x, candidate.z), candidate.z)
	return Vector3(INF, 0.0, 0.0)


func test_gather_and_attack_ownership_rules_live_sheep_vs_carcass() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world)
	assert_true(is_finite(arena.x), "open arena exists")
	if not is_finite(arena.x):
		return
	var sheep_nodes: Array[ResourceNodeEntity] = _sheep_nodes(world)
	var doomed: ResourceNodeEntity = sheep_nodes[0]
	var live_sheep: ResourceNodeEntity = sheep_nodes[1]
	_place_sheep(world, doomed, arena)
	_place_sheep(world, live_sheep, _dry_spot_near(world, arena, [doomed]))
	doomed.set_owner_player_id(PLAYER)
	live_sheep.set_owner_player_id(PLAYER)
	var worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	var enemy_worker: SkirmishUnitEntity = _workers(world, ENEMY)[0]
	var player_militia: SkirmishUnitEntity = _floor_units(world, PLAYER)[0]
	_place_unit(world, worker, doomed.global_position + Vector3(1.2, 0.0, 0.0))
	_place_unit(world, enemy_worker, doomed.global_position - Vector3(1.2, 0.0, 0.0))
	var feed: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		feed.append([player_id, message, is_error]))
	assert_false(
		world.request_gather(ENEMY, _ids([enemy_worker.entity_id]), doomed.entity_id),
		"hostile worker cannot slaughter player-owned live sheep"
	)
	assert_true(feed.has([ENEMY, "That sheep belongs to another nation.", true]), "hostile gather feedback")
	assert_false(
		world.request_attack(PLAYER, _ids([player_militia.entity_id]), doomed.entity_id),
		"own live sheep is not an attack target"
	)
	assert_true(
		feed.has([PLAYER, "Select an enemy unit, building or wild animal to attack.", true]),
		"own sheep attack rejection feedback"
	)
	world.request_stop(PLAYER, _ids([player_militia.entity_id]))
	assert_true(
		world.request_gather(PLAYER, _ids([worker.entity_id]), doomed.entity_id),
		"owner can slaughter own live sheep"
	)
	assert_true(
		_advance_until(
			world,
			func() -> bool: return doomed.get_stage() == ResourceNodeEntity.STAGE_CARCASS,
			300, 0.1
		),
		"own worker slaughters the sheep into a carcass"
	)
	assert_eq(doomed.get_display_name(), "Sheep Carcass", "slaughtered sheep is a carcass")
	assert_false(
		world.request_attack(PLAYER, _ids([player_militia.entity_id]), doomed.entity_id),
		"carcass is not an attack target"
	)
	assert_true(
		world.request_gather(ENEMY, _ids([enemy_worker.entity_id]), doomed.entity_id),
		"carcass can be butchered by a hostile nation"
	)
	world.request_stop(PLAYER, _ids([worker.entity_id]))
	world.request_stop(ENEMY, _ids([enemy_worker.entity_id]))
	# Live sheep attack rules: neutral and hostile are valid, own is not.
	live_sheep.set_owner_player_id(0)
	assert_true(
		world.request_attack(PLAYER, _ids([player_militia.entity_id]), live_sheep.entity_id),
		"neutral wild sheep is attackable"
	)
	world.request_stop(PLAYER, _ids([player_militia.entity_id]))
	live_sheep.set_owner_player_id(ENEMY)
	assert_true(
		world.request_attack(PLAYER, _ids([player_militia.entity_id]), live_sheep.entity_id),
		"hostile-owned live sheep is attackable"
	)
	world.request_stop(PLAYER, _ids([player_militia.entity_id]))
	live_sheep.set_owner_player_id(PLAYER)
	assert_false(
		world.request_attack(PLAYER, _ids([player_militia.entity_id]), live_sheep.entity_id),
		"own live sheep stays protected from attack orders"
	)


# --- Input controller right-click routing ------------------------------------

func test_carry_sheep_action_and_input_routing() -> void:
	assert_true(InputMap.has_action("carry_sheep"), "carry_sheep input action registered in project.godot")
	var has_ctrl: bool = false
	for event: InputEvent in InputMap.action_get_events("carry_sheep"):
		if event is InputEventKey:
			var key: InputEventKey = event as InputEventKey
			if key.physical_keycode == KEY_CTRL or key.keycode == KEY_CTRL:
				has_ctrl = true
	assert_true(has_ctrl, "carry_sheep defaults to Ctrl")
	assert_true(InputMap.has_action("force_gather"), "legacy force_gather action stays registered")
	var fake_world := FakeCommandWorld.new()
	add_root_node(fake_world)
	var selection := FakeSelection.new()
	var fake_unit := FakeUnit.new()
	fake_unit.entity_id = 11
	selection.own_units = [fake_unit]
	selection.worker_ids = [11]
	var controller := RoutingInputController.new()
	add_root_node(controller)
	controller.configure(fake_world, null, null, null, selection, null, PLAYER)
	var controller_feed: Array = []
	controller.feedback.connect(func(message: String, is_error: bool) -> void:
		controller_feed.append([message, is_error]))
	var live_sheep := FakeTarget.new()
	live_sheep.entity_id = 77
	live_sheep.resource_kind = &"sheep"
	live_sheep.live_animal = true
	controller.picked_target = live_sheep
	# Plain right-click slaughters/gathers a live sheep by default (AoE2-style).
	controller.handle_command(Vector2.ZERO)
	assert_eq(fake_world.gather_calls, [[PLAYER, [11], 77]], "plain right-click on live sheep requests gather/slaughter")
	assert_eq(fake_world.carry_calls, [], "plain right-click does not request carry")
	assert_eq(controller_feed, [["Workers sent to gather Sheep.", false]], "slaughter feedback shown")
	# Carry modifier + right-click picks the sheep up instead.
	Input.action_press("carry_sheep")
	controller.handle_command(Vector2.ZERO)
	Input.action_release("carry_sheep")
	assert_eq(fake_world.carry_calls, [[PLAYER, [11], 77]], "carry_sheep + right-click requests carry")
	assert_eq(fake_world.gather_calls.size(), 1, "no extra gather request while carry modifier held")
	assert_eq(controller_feed[1], ["Workers sent to carry the sheep.", false], "carry feedback shown")
	# Legacy force_gather alone still forces gather/slaughter, never carry.
	Input.action_press("force_gather")
	controller.handle_command(Vector2.ZERO)
	Input.action_release("force_gather")
	assert_eq(fake_world.gather_calls.size(), 2, "force_gather + right-click requests gather")
	assert_eq(fake_world.carry_calls.size(), 1, "force_gather alone never carries")
	var carcass := FakeTarget.new()
	carcass.entity_id = 78
	carcass.resource_kind = &"sheep"
	carcass.live_animal = false
	carcass.display_name = "Sheep Carcass"
	controller.picked_target = carcass
	controller.handle_command(Vector2.ZERO)
	assert_eq(fake_world.gather_calls.size(), 3, "carcass right-click always gathers")
	assert_eq(fake_world.carry_calls.size(), 1, "carcass never requests carry")
	var tree := FakeTarget.new()
	tree.entity_id = 79
	tree.resource_kind = &"tree"
	tree.live_animal = false
	tree.display_name = "Oak Tree"
	controller.picked_target = tree
	controller.handle_command(Vector2.ZERO)
	assert_eq(fake_world.gather_calls.size(), 4, "non-sheep resource node gathers")
	assert_eq(fake_world.carry_calls.size(), 1, "non-sheep never requests carry")
	# Older worlds without request_carry_sheep fall back to gather even with modifier.
	var legacy_world := FakeGatherOnlyWorld.new()
	add_root_node(legacy_world)
	var legacy_controller := RoutingInputController.new()
	add_root_node(legacy_controller)
	legacy_controller.configure(legacy_world, null, null, null, selection, null, PLAYER)
	legacy_controller.picked_target = live_sheep
	Input.action_press("carry_sheep")
	legacy_controller.handle_command(Vector2.ZERO)
	Input.action_release("carry_sheep")
	assert_eq(legacy_world.gather_calls, [[PLAYER, [11], 77]], "legacy world falls back to gather")


func test_right_click_slaughters_live_sheep_and_carry_modifier_carries() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world)
	assert_true(is_finite(arena.x), "open arena exists")
	if not is_finite(arena.x):
		return
	var sheep: ResourceNodeEntity = _sheep_nodes(world)[0]
	_place_sheep(world, sheep, arena)
	sheep.set_owner_player_id(0)
	var worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	_place_unit(world, worker, arena + Vector3(2.2, 0.0, 0.0))
	var selection := SkirmishSelection.new()
	add_root_node(selection)
	selection.select_only(worker)
	assert_eq(selection.get_owned_worker_ids(PLAYER), [worker.entity_id], "worker selected")
	var controller := RoutingInputController.new()
	add_root_node(controller)
	controller.configure(world, null, null, null, selection, null, PLAYER)
	controller.picked_target = sheep
	var controller_feed: Array = []
	controller.feedback.connect(func(message: String, is_error: bool) -> void:
		controller_feed.append([message, is_error]))
	var world_feed: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		world_feed.append([player_id, message, is_error]))
	# Plain right-click sends the worker to slaughter/gather the live sheep.
	controller.handle_command(Vector2.ZERO)
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_GATHER, "plain right-click slaughters live sheep")
	assert_eq(controller_feed[controller_feed.size() - 1], ["Workers sent to gather Sheep.", false],
		"slaughter feedback")
	world.request_stop(PLAYER, _ids([worker.entity_id]))
	# Carry modifier + right-click is the separate carry path.
	Input.action_press("carry_sheep")
	controller.handle_command(Vector2.ZERO)
	Input.action_release("carry_sheep")
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_CARRY, "carry_sheep + right-click sends worker to carry")
	assert_eq(worker.get_task_target_id(), sheep.entity_id, "carry task targets the sheep")
	assert_eq(controller_feed[controller_feed.size() - 1], ["Workers sent to carry the sheep.", false],
		"carry feedback")
	world.request_stop(PLAYER, _ids([worker.entity_id]))
	# Hostile-owned sheep: carry modifier is rejected by the world with feedback.
	sheep.set_owner_player_id(ENEMY)
	controller_feed.clear()
	world_feed.clear()
	Input.action_press("carry_sheep")
	controller.handle_command(Vector2.ZERO)
	Input.action_release("carry_sheep")
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_IDLE, "hostile carry routed to world and rejected")
	assert_true(controller_feed.is_empty(), "controller shows no false success on rejection")
	assert_true(world_feed.has([PLAYER, "That sheep belongs to another nation.", true]),
		"world rejection feedback reaches player")
	# Carcass: right-click routes to gather/butcher.
	world._apply_damage_to_entity(sheep, 9999.0, null)
	assert_eq(sheep.get_stage(), ResourceNodeEntity.STAGE_CARCASS, "sheep became carcass")
	worker_retask_check(world, worker, controller, sheep)


func worker_retask_check(
	world: SkirmishWorld, worker: SkirmishUnitEntity, controller: RoutingInputController,
	carcass: ResourceNodeEntity
) -> void:
	controller.picked_target = carcass
	controller.handle_command(Vector2.ZERO)
	assert_eq(worker.get_worker_task(), SkirmishUnitEntity.TASK_GATHER, "carcass right-click gathers")
	world.request_stop(PLAYER, _ids([worker.entity_id]))


# --- Phase 3 behavior audit: real-world wander, slaughter alert, flee --------

func test_dropped_sheep_wanders_around_new_home_and_keeps_owner() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world)
	assert_true(is_finite(arena.x), "open arena exists")
	if not is_finite(arena.x):
		return
	var sheep: ResourceNodeEntity = _sheep_nodes(world)[0]
	var worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	_stage_carry(world, arena, sheep, worker)
	assert_true(_carry_on_worker(world, sheep, worker), "worker picks up neutral sheep")
	var target: Vector3 = arena - Vector3(3.0, 0.0, 0.0)
	assert_true(world._is_resource_position_dry(target.x, target.z), "move target is dry")
	assert_true(world.request_move(PLAYER, _ids([worker.entity_id]), target), "carrying worker accepts move")
	var dropped: bool = _advance_until(
		world, func() -> bool: return not world.is_sheep_carried(sheep.entity_id), 160, 0.05
	)
	assert_true(dropped, "arrival drops the sheep")
	var drop_pos: Vector3 = sheep.global_position
	assert_greater(_planar(drop_pos, arena), 1.5, "sheep was carried away from its old home")
	assert_true(sheep.get_home_position().distance_to(drop_pos) < 0.001, "drop becomes new home")
	var moved_total: float = 0.0
	var max_from_home: float = 0.0
	var saw_walk: bool = false
	var saw_graze: bool = false
	var previous: Vector3 = sheep.global_position
	var leash: float = SheepBehavior.WANDER_RADIUS + SheepBehavior.WALK_LEASH_MARGIN + 0.05
	for _step: int in range(300):
		world.advance(0.1)
		var pos: Vector3 = sheep.global_position
		moved_total += _planar(pos, previous)
		previous = pos
		max_from_home = maxf(max_from_home, _planar(pos, drop_pos))
		var mode: StringName = sheep.get_behavior_mode()
		if mode == &"walk":
			saw_walk = true
		elif mode == &"graze":
			saw_graze = true
		assert_less_equal(_planar(pos, drop_pos), leash, "stays near the new drop home")
	assert_true(saw_walk, "dropped sheep wanders from its new home")
	assert_true(saw_graze, "dropped sheep also grazes")
	assert_greater(moved_total, 2.0, "dropped sheep visibly moves over 30 s (%.1f m)" % moved_total)
	assert_greater(max_from_home, 1.0, "wander uses the new home area (%.2f m)" % max_from_home)
	assert_eq(sheep.get_owner_player_id(), PLAYER, "dropped sheep keeps its carrier's owner")
	assert_eq(world.get_livestock_owner(sheep.entity_id), PLAYER, "world owner query agrees after wandering")


func test_slaughtered_sheep_alerts_until_carcass_without_fleeing() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world)
	assert_true(is_finite(arena.x), "open arena exists")
	if not is_finite(arena.x):
		return
	var sheep: ResourceNodeEntity = _sheep_nodes(world)[0]
	var worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	_stage_carry(world, arena, sheep, worker)
	sheep.set_owner_player_id(PLAYER)
	assert_true(
		world.request_gather(PLAYER, _ids([worker.entity_id]), sheep.entity_id),
		"own worker ordered to slaughter"
	)
	var alert_pos: Vector3 = Vector3(INF, 0.0, 0.0)
	var has_alert: bool = false
	var saw_flee: bool = false
	var guard: int = 0
	while sheep.get_stage() == ResourceNodeEntity.STAGE_ALIVE and guard < 300:
		world.advance(0.05)
		guard += 1
		var mode: StringName = sheep.get_behavior_mode()
		if mode == &"flee":
			saw_flee = true
		if mode == &"alert":
			if not has_alert:
				has_alert = true
				alert_pos = sheep.global_position
			assert_true(sheep.is_sheep_distressed(), "alert sheep reports distressed while butchered")
			assert_almost_eq(
				sheep.global_position.distance_to(alert_pos), 0.0, 0.001,
				"alert holds still during consecutive strikes"
			)
	assert_eq(sheep.get_stage(), ResourceNodeEntity.STAGE_CARCASS, "worker butchered the sheep")
	assert_true(has_alert, "slaughtered sheep enters alert on the first strike")
	assert_false(saw_flee, "consecutive strikes keep the sheep alert so it never bolts mid-butcher")
	assert_eq(sheep.get_behavior_mode(), &"carcass")
	assert_false(sheep.is_sheep_distressed(), "carcass is not distressed")
	var carcass_pos: Vector3 = sheep.global_position
	for _step: int in range(30):
		world.advance(0.1)
	assert_almost_eq(sheep.global_position.distance_to(carcass_pos), 0.0, 0.001, "carcass never wanders")
	assert_eq(sheep.get_behavior_mode(), &"carcass")


func test_struck_sheep_flees_from_worker_and_animator_swings_legs() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world)
	assert_true(is_finite(arena.x), "open arena exists")
	if not is_finite(arena.x):
		return
	var sheep: ResourceNodeEntity = _sheep_nodes(world)[0]
	var worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	_stage_carry(world, arena, sheep, worker)
	sheep.set_owner_player_id(PLAYER)
	var controller := SkirmishAnimationController.new()
	controller.name = "SheepFleeAnimations"
	controller.set_auto_process(false)
	add_root_node(controller)
	controller.configure(world)
	var animator: SheepAnimator = controller.get_sheep_animator_for(sheep.entity_id)
	assert_not_null(animator, "world sheep has a tracked sheep animator")
	if animator == null:
		return
	sheep.apply_damage(5.0)
	controller.advance(0.05)
	assert_eq(sheep.get_behavior_mode(), &"alert")
	assert_eq(animator.get_mode(), &"alert", "alert mode reaches the animator")
	var start_pos: Vector3 = sheep.global_position
	var saw_flee: bool = false
	for _step: int in range(60):
		world.advance(0.05)
		controller.advance(0.05)
		if sheep.get_behavior_mode() == &"flee":
			saw_flee = true
			break
	assert_true(saw_flee, "struck sheep bolts from the nearby worker")
	assert_eq(animator.get_mode(), &"flee", "controller forwards flee mode")
	var min_leg: float = 10.0
	var max_leg: float = -10.0
	var flee_ticks: int = 0
	for _step: int in range(20):
		world.advance(0.05)
		controller.advance(0.05)
		if sheep.get_behavior_mode() != &"flee":
			break
		flee_ticks += 1
		var angle: float = float(animator.get_pivot_snapshot()["leg_fl_angle"])
		min_leg = minf(min_leg, angle)
		max_leg = maxf(max_leg, angle)
	assert_greater(float(flee_ticks), 5.0, "flee lasts several ticks")
	assert_greater(max_leg - min_leg, 0.35, "legs visibly swing while fleeing (range %.2f rad)" % (max_leg - min_leg))
	assert_greater(start_pos.x - sheep.global_position.x, 0.6, "fled west, away from the worker standing east")
	var settled: bool = _advance_until(
		world, func() -> bool: return sheep.get_behavior_mode() == &"graze", 80, 0.05
	)
	assert_true(settled, "flee ends in grazing rest")
	assert_false(sheep.is_sheep_distressed(), "calm after fleeing")
	assert_eq(sheep.get_owner_player_id(), PLAYER, "owner kept after fleeing")
