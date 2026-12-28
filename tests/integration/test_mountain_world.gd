extends "res://tests/framework/test_case.gd"
## Integration tests for mountain terrain features in SkirmishWorld:
## server-authoritative mountain blocking (movement, routing, reachable
## destination resolution, hero third-person input), pass-through gaps,
## building placement rejection on mountains/steep slopes and free-spot
## helpers / generated resource layout avoiding mountain cores.

const PLAYER: int = 1
const ENEMY: int = 2
const HEROES_ON: Dictionary = {"heroes_enabled": true}
const NATIONS: Dictionary = {PLAYER: &"nation.ironvale", ENEMY: &"nation.aurelith"}
const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"


func _mountain_definition(
	mountain_centers: Array[Vector2], mountain_radii: Array[float], keep_water: bool = false
) -> MapDefinition:
	var base: MapDefinition = load("res://data/maps/test_valley.tres") as MapDefinition
	var definition: MapDefinition = base.duplicate(true) as MapDefinition
	definition.map_id = &"map.mountain_world_test"
	definition.display_name = "Mountain World Test"
	definition.mountain_centers = PackedVector2Array(mountain_centers)
	definition.mountain_radii = PackedFloat32Array(mountain_radii)
	var heights := PackedFloat32Array()
	for _index: int in range(mountain_centers.size()):
		heights.append(8.5)
	definition.mountain_heights = heights
	definition.hill_centers = PackedVector2Array()
	definition.hill_radii = PackedFloat32Array()
	definition.hill_heights = PackedFloat32Array()
	return definition


func _nearest_clear_spot(world: SkirmishWorld, desired: Vector2, max_offset: float = 2.0) -> Vector3:
	for ring: int in range(0, 9):
		var radius: float = float(ring) * 0.35
		for step: int in range(12):
			var angle: float = TAU * float(step) / 12.0
			var px: float = desired.x + cos(angle) * radius
			var pz: float = desired.y + sin(angle) * radius
			if not world.is_position_blocked_for_unit(px, pz, SkirmishWorld.UNIT_BODY_RADIUS, &"land"):
				return Vector3(px, world._ground_height_at(px, pz), pz)
	return Vector3(desired.x, world._ground_height_at(desired.x, desired.y), desired.y)


func _create_world(
	definition: MapDefinition, options: Dictionary = {}
) -> SkirmishWorld:
	var map_scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	map.rebuild_for_definition(definition)
	await get_scene_tree().process_frame
	await get_scene_tree().physics_frame
	var world := SkirmishWorld.new()
	world.name = "MountainWorldTest"
	add_root_node(world)
	if options.is_empty():
		world.configure(map)
	else:
		world.configure(map, NATIONS, options)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _planar(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _place(world: SkirmishWorld, unit: SkirmishUnitEntity, x: float, z: float) -> void:
	unit.global_position = Vector3(x, world._ground_height_at(x, z), z)
	world.snap_unit_to_ground(unit)


func _blocked_radius(definition: MapDefinition, index: int, radius: float) -> float:
	return TerrainShape.mountain_core_radius(definition, index) + radius


func _advance_until_idle(world: SkirmishWorld, unit: SkirmishUnitEntity, max_seconds: float) -> bool:
	var elapsed: float = 0.0
	while elapsed < max_seconds and not world.is_match_over():
		world.advance(0.1)
		elapsed += 0.1
		if unit.get_task() == &"idle":
			return true
	return unit.get_task() == &"idle"


func test_unit_cannot_enter_mountain_core_and_routes_around() -> void:
	var definition: MapDefinition = _mountain_definition([Vector2(0.0, 0.0)], [6.5])
	var world: SkirmishWorld = await _create_world(definition)
	var center := Vector2(0.0, 0.0)
	var safe_radius: float = _blocked_radius(definition, 0, SkirmishWorld.UNIT_BODY_RADIUS)
	assert_true(world.is_position_blocked_for_unit(center.x, center.y, 0.38, &"land"),
		"mountain core centre blocks land units")
	assert_true(
		world.is_position_blocked_for_unit(center.x + safe_radius - 0.15, center.y, 0.38, &"land"),
		"mountain core expands by the unit radius")
	assert_false(
		world.is_position_blocked_for_unit(center.x + safe_radius + 0.5, center.y, 0.38, &"land"),
		"ground outside the expanded core is walkable")
	assert_true(world.is_position_blocked_for_unit(center.x, center.y, 0.38, &"naval"),
		"naval domain treats dry land as non-navigable water")
	# Mountain target resolves to the nearest walkable edge outside the core.
	var resolved: Vector3 = world.resolve_reachable_destination(
		Vector2(-10.0, 0.0), center, SkirmishWorld.UNIT_BODY_RADIUS, &"land")
	assert_false(world.is_position_blocked_for_unit(resolved.x, resolved.z, 0.38, &"land"),
		"resolved mountain destination is walkable")
	assert_greater(Vector2(resolved.x, resolved.z).distance_to(center), safe_radius - 0.05,
		"resolved point stays outside the blocked core")
	var start: Vector3 = _nearest_clear_spot(world, Vector2(-9.5, 0.0))
	var militia: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.militia", start)
	assert_not_null(militia)
	if militia == null:
		return
	militia.global_position = start
	world.snap_unit_to_ground(militia)
	var destination: Vector3 = _nearest_clear_spot(world, Vector2(9.5, 0.0))
	destination.y = world._ground_height_at(destination.x, destination.z)
	assert_true(world.request_move(PLAYER, [militia.entity_id] as Array[int], destination))
	var max_side: float = 0.0
	var arrived: bool = false
	for _step: int in range(220):
		world.advance(0.1)
		max_side = maxf(max_side, absf(militia.global_position.z))
		assert_false(
			world.is_position_blocked_for_unit(
				militia.global_position.x, militia.global_position.z,
				SkirmishWorld.UNIT_BODY_RADIUS, &"land"),
			"unit never enters the mountain core during detour")
		if militia.get_task() == &"idle":
			arrived = true
			break
	assert_true(arrived, "unit routes around the mountain and arrives")
	assert_less_equal(_planar(militia.global_position, destination), 0.7, "unit settles near destination")
	assert_greater(max_side, _blocked_radius(definition, 0, SkirmishWorld.UNIT_BODY_RADIUS) + 0.05,
		"route detours around the blocked mountain flank")


func test_units_pass_through_gap_between_mountains() -> void:
	var definition: MapDefinition = _mountain_definition(
		[Vector2(0.0, -9.5), Vector2(0.0, 9.5)], [6.0, 6.0])
	var world: SkirmishWorld = await _create_world(definition)
	var pass_point := Vector2(0.0, 0.0)
	assert_false(world.is_position_blocked_for_unit(pass_point.x, pass_point.y, 0.38, &"land"),
		"gap between two mountain cores is walkable")
	var blocked_upper: float = 9.5 - _blocked_radius(definition, 1, 0.38)
	assert_greater(blocked_upper, 0.5, "gap remains between mountain cores")
	var start: Vector3 = _nearest_clear_spot(world, Vector2(-9.0, 0.0))
	var militia: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.militia", start)
	assert_not_null(militia)
	if militia == null:
		return
	militia.global_position = start
	world.snap_unit_to_ground(militia)
	var destination: Vector3 = _nearest_clear_spot(world, Vector2(9.0, 0.0))
	destination.y = world._ground_height_at(destination.x, destination.z)
	assert_true(world.request_move(PLAYER, [militia.entity_id] as Array[int], destination))
	var max_abs_z: float = 0.0
	var crossed: bool = false
	for _step: int in range(180):
		world.advance(0.1)
		max_abs_z = maxf(max_abs_z, absf(militia.global_position.z))
		assert_false(
			world.is_position_blocked_for_unit(
				militia.global_position.x, militia.global_position.z,
				SkirmishWorld.UNIT_BODY_RADIUS, &"land"),
			"unit never enters either mountain")
		if militia.get_task() == &"idle" and _planar(militia.global_position, destination) <= 0.7:
			crossed = true
			break
	assert_true(crossed, "unit reaches destination behind the mountain wall via the gap")
	assert_true(max_abs_z < 4.0, "route passes through the central gap instead of walking around")


func test_building_placement_rejects_mountain_core_and_steep_slope() -> void:
	var definition: MapDefinition = _mountain_definition([Vector2(0.0, 0.0)], [6.5])
	var world: SkirmishWorld = await _create_world(definition)
	var core_center := Vector3(0.0, 0.0, 0.0)
	var mountain: Dictionary = world.can_place_building(PLAYER, &"building.house", core_center, false)
	assert_false(bool(mountain.get("ok", true)), "cannot build on the mountain core")
	assert_eq(mountain.get("reason"), &"mountain", "mountain placement reason")
	assert_eq(
		world.get_placement_error_message(&"mountain", &"building.house"),
		"Cannot build on a mountain.", "mountain error message")
	# Find a skirt point outside the expanded core where the slope is steep.
	var steep_point := Vector3.INF
	var ring_distance: float = 5.5
	while ring_distance <= 8.0:
		var candidate := Vector3(ring_distance, 0.0, 0.0)
		var outside_core: bool = not TerrainShape.is_terrain_blocked(
			definition, candidate.x, candidate.z, -SkirmishWorld.MOUNTAIN_BUILDING_CLEARANCE)
		if outside_core and TerrainShape.get_slope_degrees(definition, candidate.x, candidate.z) > 22.0:
			steep_point = candidate
			break
		ring_distance += 0.1
	assert_true(is_finite(steep_point.x), "mountain skirt has buildable-free steep ground")
	if is_finite(steep_point.x):
		var slope: Dictionary = world.can_place_building(PLAYER, &"building.house", steep_point, false)
		assert_false(bool(slope.get("ok", true)), "cannot build on steep mountain skirt")
		assert_true(
			slope.get("reason") == &"steep_slope" or slope.get("reason") == &"mountain",
			"steep slope placement reason: %s" % str(slope.get("reason")))
		var message: String = world.get_placement_error_message(&"steep_slope", &"building.house")
		assert_true(message.contains("steep"), "steep slope error message is descriptive")
	# Flat open ground away from the mountain still accepts a house.
	var flat_point := Vector3(-18.0, 0.0, 8.0)
	var flat: Dictionary = world.can_place_building(PLAYER, &"building.house", flat_point, false)
	if not bool(flat.get("ok", false)):
		# Scan a small grid for a clear flat non-mountain spot (resource layout varies).
		for gx: int in range(-24, -10):
			for gz: int in range(-2, 18):
				var probe := Vector3(float(gx), 0.0, float(gz))
				if TerrainShape.get_slope_degrees(definition, probe.x, probe.z) > 22.0:
					continue
				var status: Dictionary = world.can_place_building(
					PLAYER, &"building.house", probe, false)
				if bool(status.get("ok", false)):
					flat_point = probe
					flat = status
					break
			if bool(flat.get("ok", false)):
				break
	assert_true(bool(flat.get("ok", false)), "flat ground outside the mountain remains buildable: %s" % str(flat))
	# Free-spot helpers skip the mountain core.
	assert_false(world._is_spawn_candidate_free(Vector3(0.0, 0.0, 0.0)),
		"spawn candidate helper rejects mountain core")
	var house: BuildingEntity = world._spawn_building(PLAYER, &"building.house", Vector3(-7.4, 0.0, 0.0), true)
	assert_not_null(house)
	if house != null:
		var spawn: Vector3 = world._find_spawn_position(house)
		assert_false(
			world.is_position_blocked_for_unit(
				spawn.x, spawn.z, SkirmishWorld.UNIT_BODY_RADIUS, &"land"),
			"trained-unit spawn ring skips the adjacent mountain core")
	var generated_on_mountain: int = 0
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if TerrainShape.is_terrain_blocked(definition, node.global_position.x, node.global_position.z, 1.0):
			generated_on_mountain += 1
	assert_eq(generated_on_mountain, 0, "generated resource nodes avoid mountain cores/skirts")


func test_hero_third_person_input_and_rts_respect_mountains() -> void:
	var definition: MapDefinition = _mountain_definition([Vector2(0.0, 0.0)], [6.5])
	var world: SkirmishWorld = await _create_world(definition, HEROES_ON)
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero, "hero spawned")
	if hero == null:
		return
	var safe_radius: float = _blocked_radius(definition, 0, SkirmishWorld.UNIT_BODY_RADIUS)
	var hero_start: Vector3 = _nearest_clear_spot(world, Vector2(-(safe_radius + 0.7), 0.0))
	hero.global_position = hero_start
	world.snap_unit_to_ground(hero)
	for _step: int in range(40):
		world.request_hero_move_input(PLAYER, hero.entity_id, Vector3.RIGHT, Vector3.ZERO, 0.05)
		assert_false(
			world.is_position_blocked_for_unit(
				hero.global_position.x, hero.global_position.z,
				SkirmishWorld.UNIT_BODY_RADIUS, &"land"),
			"hero third-person input never enters the mountain core")
	assert_less_equal(hero.global_position.x, -safe_radius + 0.2,
		"hero is stopped at the mountain flank")
	# RTS move order routes the hero around the mountain.
	var rts_start: Vector3 = _nearest_clear_spot(world, Vector2(-9.5, 0.0))
	hero.global_position = rts_start
	world.snap_unit_to_ground(hero)
	var destination: Vector3 = _nearest_clear_spot(world, Vector2(9.5, 0.0))
	destination.y = world._ground_height_at(destination.x, destination.z)
	assert_true(world.request_move(PLAYER, [hero.entity_id] as Array[int], destination))
	var arrived: bool = false
	for _step: int in range(260):
		world.advance(0.1)
		assert_false(
			world.is_position_blocked_for_unit(
				hero.global_position.x, hero.global_position.z,
				SkirmishWorld.UNIT_BODY_RADIUS, &"land"),
			"hero route never enters the mountain core")
		if hero.get_task() == &"idle" and _planar(hero.global_position, destination) <= 0.8:
			arrived = true
			break
	assert_true(arrived, "hero RTS move reaches the far side of the mountain")
