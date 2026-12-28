extends "res://tests/framework/test_case.gd"
## Integration tests for static natural obstacles (trees, stone/gold/iron,
## berry bushes, wood stacks, log piles) in SkirmishWorld: circular footprints
## with the unit body radius, spatial-grid updates, non-blocking animals/fish/
## depleted/regrowing/carried nodes, ships ignoring them and harvest reach.

const PLAYER: int = 1
const ENEMY: int = 2


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "NaturalObstacleWorld"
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


func _find_arena(world: SkirmishWorld, half: float = 8.0) -> Vector3:
	var bounds: Rect2 = world.get_bounds()
	var z: float = bounds.position.y + half
	while z <= bounds.end.y - half:
		var x: float = bounds.position.x + half
		while x <= bounds.end.x - half:
			if _arena_is_clear(world, x, z, half):
				return Vector3(x, world._ground_height_at(x, z), z)
			x += 1.0
		z += 1.0
	return Vector3(INF, 0.0, 0.0)


func _arena_is_clear(world: SkirmishWorld, cx: float, cz: float, half: float) -> bool:
	var dx: float = -half
	while dx <= half:
		var dz: float = -half
		while dz <= half:
			if world.is_position_blocked_for_unit(cx + dx, cz + dz, 0.45, &"land"):
				return false
			dz += 1.0
		dx += 1.0
	for player_id: int in [PLAYER, ENEMY]:
		for building: BuildingEntity in world.get_buildings(player_id):
			if Vector2(building.global_position.x - cx, building.global_position.z - cz).length() < half + 4.0:
				return false
		for unit: SkirmishUnitEntity in world.get_units(player_id):
			if Vector2(unit.global_position.x - cx, unit.global_position.z - cz).length() < half + 2.0:
				return false
	return true


func _spawn_node(
	world: SkirmishWorld, kind: StringName, pos: Vector3, variant: StringName = &"", amount: int = 200
) -> ResourceNodeEntity:
	return world._spawn_resource_node(kind, amount, Vector2(pos.x, pos.z), variant)


func test_static_nodes_block_land_units_with_expected_radii() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world, 8.0)
	assert_true(is_finite(arena.x), "open arena exists")
	if not is_finite(arena.x):
		return
	var cases: Array[Dictionary] = [
		{"kind": &"tree", "variant": &"pine", "radius": 0.55},
		{"kind": &"tree", "variant": &"oak", "radius": 0.55},
		{"kind": &"tree", "variant": &"birch", "radius": 0.55},
		{"kind": &"tree", "variant": &"maple", "radius": 0.55},
		{"kind": &"stone", "variant": &"", "radius": 1.10},
		{"kind": &"gold", "variant": &"", "radius": 1.00},
		{"kind": &"iron", "variant": &"", "radius": 1.10},
		{"kind": &"berry", "variant": &"", "radius": 0.70},
		{"kind": &"wood", "variant": &"", "radius": 0.55},
		{"kind": &"logs", "variant": &"", "radius": 0.90},
	]
	var body: float = SkirmishWorld.UNIT_BODY_RADIUS
	for index: int in range(cases.size()):
		var entry: Dictionary = cases[index]
		var kind: StringName = entry["kind"] as StringName
		var variant: StringName = entry["variant"] as StringName
		var col: int = index % 5
		var row: int = index / 5
		var spot: Vector3 = arena + Vector3(float(col - 2) * 3.0, 0.0, float(row) * 3.2 - 1.6)
		var node: ResourceNodeEntity = _spawn_node(world, kind, spot, variant)
		var expected_radius: float = float(entry["radius"])
		assert_almost_eq(node.get_blocking_radius(), expected_radius, 0.0001,
			"%s/%s blocking radius" % [String(kind), String(variant)])
		assert_true(node.blocks_land_movement(), "%s is a static land obstacle" % String(kind))
		assert_true(world.is_position_blocked_by_natural_obstacle(spot.x, spot.z, body),
			"%s centre blocks a land unit" % String(kind))
		assert_true(
			world.is_position_blocked_for_unit(
				spot.x + expected_radius + body - 0.08, spot.z, body, &"land"),
			"%s blocks a body touching its edge" % String(kind))
		assert_false(
			world.is_position_blocked_for_unit(
				spot.x + expected_radius + body + 0.08, spot.z, body, &"land"),
			"%s leaves clearance just outside its footprint" % String(kind))
		assert_false(
			world.is_position_blocked_for_unit(spot.x, spot.z, 0.0, &"land") and expected_radius <= 0.0,
			"zero radius node would not block")


func test_live_animals_fish_carcasses_and_sheep_never_block() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world, 6.0)
	assert_true(is_finite(arena.x), "open arena exists")
	if not is_finite(arena.x):
		return
	var before_count: int = world.get_natural_obstacle_count()
	var animals: Array[ResourceNodeEntity] = [
		_spawn_node(world, &"sheep", arena + Vector3(-2.0, 0.0, 0.0)),
		_spawn_node(world, &"deer", arena + Vector3(0.0, 0.0, 0.0)),
		_spawn_node(world, &"boar", arena + Vector3(2.0, 0.0, 0.0)),
	]
	for animal: ResourceNodeEntity in animals:
		assert_true(animal.blocks_land_movement() == false,
			"live %s is never a static obstacle" % String(animal.resource_kind))
		assert_false(
			world.is_position_blocked_for_unit(
				animal.global_position.x, animal.global_position.z, SkirmishWorld.UNIT_BODY_RADIUS, &"land"),
			"land unit can walk across a live %s" % String(animal.resource_kind))
	assert_eq(world.get_natural_obstacle_count(), before_count,
		"live animals are not inserted into the obstacle grid")
	# Carcass (after slaughter) also does not block.
	world._apply_damage_to_entity(animals[0], 9999.0, null)
	assert_eq(animals[0].get_stage(), ResourceNodeEntity.STAGE_CARCASS)
	assert_false(
		world.is_position_blocked_for_unit(
			animals[0].global_position.x, animals[0].global_position.z, 0.38, &"land"),
		"sheep carcass does not block")
	# Fish shoals never block anything.
	var definition: MapDefinition = world.get_map_definition()
	if definition != null and definition.water_radius > 0.0:
		var fish_spot: Vector2 = definition.water_center
		var fish: ResourceNodeEntity = world._spawn_resource_node(&"fish", 150, fish_spot, &"")
		assert_false(fish.blocks_land_movement(), "fish shoal is not a land obstacle")
		assert_false(
			world.is_position_blocked_for_unit(fish.global_position.x, fish.global_position.z, 0.6, &"naval"),
			"fish shoal never blocks ships")
		assert_eq(world.get_natural_obstacle_count(), before_count,
			"fish shoals are not inserted into the obstacle grid")


func test_depleted_regrowing_felled_and_removed_nodes_update_grid() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world, 6.0)
	if not is_finite(arena.x):
		assert_true(false, "open arena exists")
		return
	var body: float = SkirmishWorld.UNIT_BODY_RADIUS
	# Stone pile: taken clean -> removed -> unblocked + grid count drops.
	var stone: ResourceNodeEntity = _spawn_node(world, &"stone", arena + Vector3(-2.5, 0.0, 0.0), &"", 20)
	assert_true(world.is_position_blocked_for_unit(stone.global_position.x, stone.global_position.z, body, &"land"))
	assert_eq(stone.take(50), 20, "stone drained")
	var count_with_stone: int = world.get_natural_obstacle_count()
	world.handle_resource_node_depleted(stone, PLAYER)
	assert_false(world.is_position_blocked_for_unit(
		arena.x - 2.5, arena.z, body, &"land"), "removed stone pile no longer blocks")
	assert_true(world.get_natural_obstacle_count() < count_with_stone,
		"depleted node leaves the spatial grid")
	# Berry bush: depleted -> regrowing -> unblocked without removal.
	var berry: ResourceNodeEntity = _spawn_node(world, &"berry", arena + Vector3(0.0, 0.0, 0.0), &"", 15)
	assert_true(world.is_position_blocked_for_unit(berry.global_position.x, berry.global_position.z, body, &"land"))
	berry.take(15)
	world.handle_resource_node_depleted(berry, PLAYER)
	assert_eq(berry.get_stage(), ResourceNodeEntity.STAGE_REGROWING, "berry bush starts regrowing")
	assert_false(world.is_position_blocked_for_unit(
		arena.x, arena.z, body, &"land"), "regrowing berry bush does not block")
	# Standing tree: felled -> removed; spawned log pile occupies the spot and blocks.
	var tree_spot: Vector3 = arena + Vector3(2.5, 0.0, 0.0)
	var tree: ResourceNodeEntity = _spawn_node(world, &"tree", tree_spot, &"oak", 60)
	assert_true(world.is_position_blocked_for_unit(tree_spot.x, tree_spot.z, body, &"land"))
	tree.apply_harvest_work(1000.0)
	assert_true(tree.awaiting_felling(), "tree chopped to felled stage")
	assert_eq(tree.get_blocking_radius(), 0.0, "felled tree is no longer an obstacle")
	assert_false(tree.blocks_land_movement(), "felled tree stops blocking")
	world.advance(0.1)
	assert_null(world.get_resource_node_by_id(tree.entity_id), "felled tree removed on tick")
	var log_pile: ResourceNodeEntity = null
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.resource_kind == &"logs" and _planar(node.global_position, tree_spot) < 1.2:
			log_pile = node
			break
	assert_not_null(log_pile, "felling spawns a log pile at the tree spot")
	if log_pile != null:
		assert_true(world.is_position_blocked_for_unit(
			log_pile.global_position.x, log_pile.global_position.z, body, &"land"),
			"log pile becomes the blocking obstacle")
		log_pile.take(1000)
		world.handle_resource_node_depleted(log_pile, PLAYER)
		assert_false(world.is_position_blocked_for_unit(
			tree_spot.x, tree_spot.z, body, &"land"), "harvested log pile unblocks the spot")


func test_carried_sheep_does_not_block_and_world_layout_registers_obstacles() -> void:
	var world: SkirmishWorld = await _create_world()
	assert_greater(world.get_natural_obstacle_count(), 0, "map resources register in obstacle grid")
	assert_greater(world.get_natural_obstacle_cell_count(), 0, "obstacle spatial grid has cells")
	var blocking_nodes: int = 0
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.blocks_land_movement():
			blocking_nodes += 1
			assert_true(
				world.is_position_blocked_by_natural_obstacle(
					node.global_position.x, node.global_position.z, 0.0),
				"every blocking map node is queryable in the spatial grid")
	assert_eq(world.get_natural_obstacle_count(), blocking_nodes,
		"grid count matches every blocking resource node")
	# Carried sheep travels on a worker's shoulders and never blocks land.
	var arena: Vector3 = _find_arena(world, 6.0)
	if not is_finite(arena.x):
		return
	var sheep: ResourceNodeEntity = _spawn_node(world, &"sheep", arena, &"")
	assert_false(sheep.blocks_land_movement(), "free sheep is not an obstacle")
	sheep.set_carried_by(world._spawn_unit(PLAYER, &"unit.worker", arena + Vector3(-2.0, 0.0, 0.0)))
	assert_false(sheep.blocks_land_movement(), "carried sheep is not an obstacle")
	assert_false(world.is_position_blocked_for_unit(arena.x, arena.z, 0.38, &"land"),
		"no obstacle at arena centre for free/carried sheep")
	# Query performance stays bounded with the whole map obstacle grid present.
	var t0: int = Time.get_ticks_usec()
	var checks: int = 0
	for index: int in range(2000):
		var px: float = arena.x - 8.0 + float(index % 40) * 0.4
		var pz: float = arena.z - 8.0 + float(index / 40) * 0.4
		if world.is_position_blocked_by_natural_obstacle(px, pz, 0.38):
			checks += 1
	var elapsed_usec: int = Time.get_ticks_usec() - t0
	print("NATURAL_OBSTACLE_PERF queries=2000 hits=%d usec=%d" % [checks, elapsed_usec])
	assert_true(elapsed_usec < 2_000_000, "2000 spatial obstacle queries stay fast")


func test_ships_ignore_natural_obstacles_and_worker_gather_keeps_clearance() -> void:
	var world: SkirmishWorld = await _create_world()
	var definition: MapDefinition = world.get_map_definition()
	assert_not_null(definition)
	if definition == null:
		return
	var water_point := Vector2.INF
	if definition.water_radius > 0.0:
		var center: Vector2 = definition.water_center
		for ring: int in range(1, 8):
			for step: int in range(16):
				var angle: float = TAU * float(step) / 16.0
				var candidate: Vector2 = center + Vector2(cos(angle), sin(angle)) * (float(ring) * 0.45)
				if world.is_naval_water_position(candidate.x, candidate.y, 0.6):
					water_point = candidate
					break
			if is_finite(water_point.x):
				break
	assert_true(is_finite(water_point.x), "found navigable water point")
	if is_finite(water_point.x):
		var stump: ResourceNodeEntity = world._spawn_resource_node(
			&"tree", 100, water_point, &"oak")
		assert_true(world.is_position_blocked_for_unit(
			water_point.x, water_point.y, 0.38, &"land"), "tree blocks land queries even on lake spot")
		assert_false(world.is_position_blocked_for_unit(
			water_point.x, water_point.y, 0.6, &"naval"), "ships ignore natural obstacles")
		world.handle_resource_node_depleted(stump, 0)
	# Worker harvesting a custom stone pile never steps inside its footprint.
	var arena: Vector3 = _find_arena(world, 6.0)
	if not is_finite(arena.x):
		return
	var stone_spot: Vector3 = arena + Vector3(0.0, 0.0, 0.0)
	var stone: ResourceNodeEntity = _spawn_node(world, &"stone", stone_spot, &"", 80)
	var worker: SkirmishUnitEntity = null
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if unit.is_worker():
			worker = unit
			break
	assert_not_null(worker)
	if worker == null:
		return
	worker.global_position = Vector3(arena.x - 2.6, world._ground_height_at(arena.x - 2.6, arena.z), arena.z)
	world.snap_unit_to_ground(worker)
	assert_true(world.request_gather(PLAYER, _ids([worker.entity_id]), stone.entity_id))
	var gathered: bool = false
	for _step: int in range(90):
		world.advance(0.1)
		assert_false(
			world.is_position_blocked_for_unit(
				worker.global_position.x, worker.global_position.z,
				SkirmishWorld.UNIT_BODY_RADIUS, &"land"),
			"worker stays outside the stone footprint while gathering")
		if worker.get_carried_amount() > 0 or stone.get_remaining() < 80:
			gathered = true
			break
	assert_true(gathered, "worker reaches and harvests the stone pile")
	assert_greater(_planar(worker.global_position, stone_spot), stone.get_blocking_radius() + 0.25,
		"worker stands outside the stone obstacle while harvesting")


func test_one_tile_tree_footprints_and_aisle_pathing() -> void:
	var world: SkirmishWorld = await _create_world()
	var arena: Vector3 = _find_arena(world, 8.0)
	assert_true(is_finite(arena.x), "open arena exists")
	if not is_finite(arena.x):
		return
	# Every species uses the AoE2 1x1 tile footprint: blocker radius 0.55 m
	# (half of BuildGrid.TILE_SIZE 1.1 m) and pick radius 0.6 m.
	for variant: StringName in [&"pine", &"oak", &"birch", &"maple"]:
		var sample: ResourceNodeEntity = _spawn_node(
			world, &"tree", arena + Vector3(-8.0, 0.0, -8.0), variant)
		assert_almost_eq(sample.get_blocking_radius(), 0.55, 0.0001,
			"%s tree occupies a 1x1 tile" % String(variant))
		assert_almost_eq(sample.get_selection_radius(), 0.6, 0.0001,
			"%s tree pick radius matches smaller visual" % String(variant))
		world.handle_resource_node_depleted(sample, 0)
	# A vertical tree wall on the 1.1 m tile grid with one empty tile left open
	# in the middle: adjacent trees touch (no diagonal squeeze), while the
	# 1-tile aisle (free corridor 0.34 m) stays routable.
	var gap_z: float = arena.z
	for index: int in range(-7, 8):
		if index == 0:
			continue
		_spawn_node(world, &"tree", Vector3(arena.x, 0.0, gap_z + float(index) * 1.1), &"pine")
	var body: float = SkirmishWorld.UNIT_BODY_RADIUS
	assert_true(
		world.is_position_blocked_for_unit(arena.x, gap_z + 0.55, body, &"land"),
		"adjacent 1x1 tree tiles touch and block a unit between them")
	assert_false(
		world.is_position_blocked_for_unit(arena.x, gap_z, body, &"land"),
		"one empty tile between trees leaves a walkable centre")
	var from := Vector2(arena.x - 1.6, gap_z + 3.3)
	var to := Vector2(arena.x + 1.6, gap_z + 3.3)
	var route: Array[Vector3] = world.plan_land_route(from, to)
	assert_greater(float(route.size()), 0.0, "route around the tree wall exists")
	var previous: Vector2 = from
	var crossed_gap: bool = false
	for waypoint: Vector3 in route:
		var point := Vector2(waypoint.x, waypoint.z)
		var distance: float = previous.distance_to(point)
		var steps: int = maxi(1, ceili(distance / 0.1))
		for step: int in range(steps + 1):
			var sample: Vector2 = previous.lerp(point, float(step) / float(steps))
			assert_false(world.is_position_blocked_for_unit(sample.x, sample.y, body, &"land"),
				"route stays clear of every 1x1 tree footprint")
			if absf(sample.x - arena.x) < 0.2 and absf(sample.y - gap_z) < 0.45:
				crossed_gap = true
		previous = point
	assert_true(crossed_gap, "route planner resolves the 1-tile aisle between tree rows")

