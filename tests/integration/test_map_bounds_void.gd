extends "res://tests/framework/test_case.gd"
## Headless integration tests for playable-bounds enforcement and the black
## map-edge void: authoritative clamps for hero input, orders, chases, animals
## and spawns; rejected out-of-bounds placement/line/rally; MapEdgeVoid visual
## contract, dynamic perimeters, backdrop/scenery hiding and map rebuilds.

const PLAYER: int = 1
const ENEMY: int = 2
const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const HERO_INSET: float = 0.3
const RESOURCE_INSET: float = 0.15
const UNIT_BODY_RADIUS: float = 0.38
const WALL_ID: StringName = &"building.wooden_wall"
const HEROES_ON: Dictionary = {"heroes_enabled": true, "fog_of_war_enabled": false}
const NO_FOG: Dictionary = {"fog_of_war_enabled": false}


func before_each() -> void:
	EventBus.reset()


func after_each() -> void:
	for action: StringName in [
		&"camera_pan_up", &"camera_pan_down", &"camera_pan_left", &"camera_pan_right",
		&"hero_sprint", &"camera_zoom_in", &"camera_zoom_out",
	]:
		Input.action_release(action)
	EventBus.reset()


func _make_map(definition: MapDefinition = null) -> TestValleyMap:
	var map_scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	if definition != null:
		map.rebuild_for_definition(definition)
		await get_scene_tree().process_frame
	return map


func _create_world(
	options: Dictionary = NO_FOG, nations: Dictionary = {}, definition: MapDefinition = null
) -> SkirmishWorld:
	var map: TestValleyMap = await _make_map(definition)
	var world := SkirmishWorld.new()
	world.name = "MapBoundsWorld"
	add_root_node(world)
	world.configure(map, nations, options)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _spawn_match() -> SkirmishMatch:
	MatchSetupState.reset()
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Node3D = match_scene.get_world()
	if world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	if world.has_method("set_physics_process"):
		world.call("set_physics_process", false)
	await wait_physics_frames(4)
	return match_scene


func _inside(pos: Vector3, bounds: Rect2, inset: float) -> bool:
	var eps: float = 0.0001
	return (
		pos.x >= bounds.position.x + inset - eps and pos.x <= bounds.end.x - inset + eps
		and pos.z >= bounds.position.y + inset - eps and pos.z <= bounds.end.y - inset + eps
	)


func _center(bounds: Rect2) -> Vector2:
	return bounds.position + bounds.size * 0.5


func _dry_land(world: SkirmishWorld, point: Vector2) -> bool:
	return not bool(world.is_position_blocked_for_unit(point.x, point.y, UNIT_BODY_RADIUS, &"land"))


func _is_unit_entity(world: SkirmishWorld, entity: Node3D) -> bool:
	return entity is SkirmishUnitEntity and (entity as SkirmishUnitEntity).is_alive()


func _boundary_distance(pos: Vector3, bounds: Rect2, inset: float) -> float:
	return minf(
		minf(pos.x - (bounds.position.x + inset), (bounds.end.x - inset) - pos.x),
		minf(pos.z - (bounds.position.y + inset), (bounds.end.y - inset) - pos.z)
	)


func _find_edge_run_up(world: SkirmishWorld, bounds: Rect2, dir: Vector3, inset: float) -> Dictionary:
	var center: Vector2 = _center(bounds)
	var half_len: float = (bounds.size.x if absf(dir.z) > 0.5 else bounds.size.y) * 0.5 - 2.0
	var boundary: Vector3
	if dir.z < -0.5:
		boundary = Vector3(center.x, 0.0, bounds.position.y + inset)
	elif dir.z > 0.5:
		boundary = Vector3(center.x, 0.0, bounds.end.y - inset)
	elif dir.x > 0.5:
		boundary = Vector3(bounds.end.x - inset, 0.0, center.y)
	else:
		boundary = Vector3(bounds.position.x + inset, 0.0, center.y)
	var lateral_axis := Vector3(1.0, 0.0, 0.0) if absf(dir.z) > 0.5 else Vector3(0.0, 0.0, 1.0)
	for step: int in range(0, int(half_len) + 1):
		for sign_value: float in ([0.0] if step == 0 else [1.0, -1.0]):
			var lateral: float = float(step) * sign_value
			var edge_point: Vector3 = boundary + lateral_axis * lateral
			var start_point: Vector3 = edge_point - dir * 0.6
			var all_clear: bool = true
			for sample: int in range(5):
				var p: Vector3 = start_point.lerp(edge_point, float(sample) / 4.0)
				if not _dry_land(world, Vector2(p.x, p.z)):
					all_clear = false
					break
			if all_clear:
				return {"start": start_point, "boundary": edge_point}
	return {"start": boundary - dir * 0.6, "boundary": boundary}


func _find_free_box(world: SkirmishWorld, bounds: Rect2, inset: float) -> Vector3:
	var center: Vector2 = _center(bounds)
	for ring: int in range(1, 30):
		for slot: int in range(16):
			var angle: float = TAU * float(slot) / 16.0
			var radius: float = 2.0 * float(ring)
			var p := Vector3(center.x + cos(angle) * radius, 0.0, center.y + sin(angle) * radius)
			if _inside(p, bounds, inset + 0.5) and _dry_land(world, Vector2(p.x, p.z)):
				return p
	return Vector3(center.x, 0.0, center.y)


func _assert_all_entities_inside(world: SkirmishWorld, bounds: Rect2, label: String) -> bool:
	for child: Node in world.get_children():
		if child is SkirmishUnitEntity:
			var unit: SkirmishUnitEntity = child as SkirmishUnitEntity
			if not _inside(unit.global_position, bounds, HERO_INSET):
				fail("%s: unit %s at %s escaped bounds %s" % [label, unit.name, str(unit.global_position), str(bounds)])
				return false
		elif child is ResourceNodeEntity:
			var node: ResourceNodeEntity = child as ResourceNodeEntity
			if node.is_carried():
				continue
			if not _inside(node.global_position, bounds, RESOURCE_INSET):
				fail("%s: resource %s at %s escaped bounds %s" % [label, node.name, str(node.global_position), str(bounds)])
				return false
	return true


# --- 1) Authoritative hero input clamp --------------------------------------

func test_hero_wasd_sprint_input_stays_inside_bounds_at_all_edges_and_diagonal() -> void:
	var world: SkirmishWorld = await _create_world(
		HEROES_ON, {PLAYER: &"nation.aurelith", ENEMY: &"nation.ironvale"}
	)
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero, "hero spawned")
	if hero == null:
		return
	var bounds: Rect2 = world.get_bounds()
	var edge_directions: Array[Vector3] = [
		Vector3(0.0, 0.0, -1.0), Vector3(1.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 1.0), Vector3(-1.0, 0.0, 0.0),
	]
	var stopped_at_edge: int = 0
	for dir: Vector3 in edge_directions:
		var lane: Dictionary = _find_edge_run_up(world, bounds, dir, HERO_INSET)
		hero.global_position = lane["start"] as Vector3
		world.snap_unit_to_ground(hero)
		var left_bounds: bool = false
		for _step: int in range(480):
			world.request_hero_move_input(PLAYER, hero.entity_id, dir, dir, 1.0 / 60.0, true)
			if not _inside(hero.global_position, bounds, HERO_INSET):
				left_bounds = true
				break
		assert_false(left_bounds, "hero WASD+sprint toward %s never leaves bounds" % str(dir))
		if not left_bounds and _boundary_distance(hero.global_position, bounds, HERO_INSET) <= 0.02:
			stopped_at_edge += 1
		assert_true(
			_boundary_distance(hero.global_position, bounds, HERO_INSET) >= -0.0001,
			"hero stops at or inside the %s inset edge" % str(dir)
		)
	assert_eq(stopped_at_edge, 4, "hero reaches and is clamped at all 4 edges under sprint input")
	# Diagonal sprint drive toward a dry corner: both axes clamp at the corner.
	var center: Vector2 = _center(bounds)
	var diagonal_checked: int = 0
	for corner_sign: Vector2 in [Vector2(1.0, -1.0), Vector2(-1.0, 1.0), Vector2(1.0, 1.0), Vector2(-1.0, -1.0)]:
		var corner := Vector3(
			bounds.end.x - HERO_INSET if corner_sign.x > 0.0 else bounds.position.x + HERO_INSET,
			0.0,
			bounds.end.y - HERO_INSET if corner_sign.y > 0.0 else bounds.position.y + HERO_INSET
		)
		if not _dry_land(world, Vector2(corner.x, corner.z)):
			continue
		diagonal_checked += 1
		var diag := Vector3(corner_sign.x, 0.0, corner_sign.y).normalized()
		var start: Vector3 = corner - Vector3(corner_sign.x, 0.0, corner_sign.y) * 0.6
		if not _dry_land(world, Vector2(start.x, start.z)):
			start = corner - Vector3(corner_sign.x, 0.0, corner_sign.y) * 0.25
		hero.global_position = start
		world.snap_unit_to_ground(hero)
		var diagonal_left: bool = false
		for _step: int in range(720):
			world.request_hero_move_input(PLAYER, hero.entity_id, diag, diag, 1.0 / 60.0, true)
			if not _inside(hero.global_position, bounds, HERO_INSET):
				diagonal_left = true
				break
		assert_false(diagonal_left, "hero diagonal sprint toward corner never leaves bounds")
		assert_true(
			_boundary_distance(hero.global_position, bounds, HERO_INSET) <= 0.02,
			"hero diagonal sprint stops at the corner inset"
		)
	assert_true(diagonal_checked >= 1, "at least one dry corner exercised the diagonal clamp")


# --- 2) Orders, attack chase and rally --------------------------------------

func _first_sheep(world: SkirmishWorld) -> ResourceNodeEntity:
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.resource_kind == &"sheep" and node.is_alive():
			return node
	return null


func test_ordered_move_attack_chase_and_rally_beyond_bounds_are_clamped_or_rejected() -> void:
	var world: SkirmishWorld = await _create_world()
	var bounds: Rect2 = world.get_bounds()
	var units: Array[SkirmishUnitEntity] = world.get_units(PLAYER)
	assert_greater(float(units.size()), 0.0, "player has starting units")
	if units.is_empty():
		return
	var unit: SkirmishUnitEntity = units[0]
	var center: Vector2 = _center(bounds)
	var beyond := Vector3(bounds.end.x + 12.0, 0.0, bounds.end.y + 9.0)
	# Out-of-bounds move requests keep being rejected outright.
	assert_false(world.request_move(PLAYER, [unit.entity_id] as Array[int], beyond), "move beyond bounds rejected")
	# An accepted move toward the edge stops on the inset line.
	var lane: Dictionary = _find_edge_run_up(world, bounds, Vector3(0.0, 0.0, -1.0), HERO_INSET)
	unit.global_position = lane["start"] as Vector3
	world.snap_unit_to_ground(unit)
	var edge_point: Vector3 = Vector3(center.x, 0.0, bounds.position.y + 0.6)
	assert_true(world.request_move(PLAYER, [unit.entity_id] as Array[int], edge_point), "in-bounds edge move accepted")
	for _step: int in range(120):
		world.advance(0.05)
		assert_true(_inside(unit.global_position, bounds, HERO_INSET), "ordered move stays inside bounds")
	assert_true(
		_boundary_distance(unit.global_position, bounds, HERO_INSET) <= 0.45,
		"ordered move reaches the map edge without crossing it"
	)
	# A displaced wild sheep is pulled back inside on the next tick.
	var sheep: ResourceNodeEntity = _first_sheep(world)
	assert_not_null(sheep, "wild sheep exists")
	if sheep != null:
		sheep.global_position = Vector3(bounds.end.x + 6.0, 0.0, center.y)
		world.advance(0.05)
		assert_true(_inside(sheep.global_position, bounds, RESOURCE_INSET), "displaced sheep is clamped after one tick")
	# Attack-chase: an enemy displaced near the edge stays clamped and the
	# chasing unit stays inside bounds for the whole pursuit.
	var enemies: Array[SkirmishUnitEntity] = world.get_units(ENEMY)
	assert_greater(float(enemies.size()), 0.0, "enemy starting units exist")
	if enemies.is_empty():
		return
	var target: SkirmishUnitEntity = enemies[0]
	var east_lane: Dictionary = _find_edge_run_up(world, bounds, Vector3(1.0, 0.0, 0.0), HERO_INSET)
	target.global_position = east_lane["boundary"] as Vector3
	world.snap_unit_to_ground(target)
	unit.global_position = (east_lane["start"] as Vector3) - Vector3(0.5, 0.0, 0.0)
	world.snap_unit_to_ground(unit)
	if not _dry_land(world, Vector2(unit.global_position.x, unit.global_position.z)):
		unit.global_position = (east_lane["start"] as Vector3) - Vector3(1.2, 0.0, 0.0)
		world.snap_unit_to_ground(unit)
	assert_true(world.request_attack(PLAYER, [unit.entity_id] as Array[int], target.entity_id), "attack order accepted")
	var attacked_unit: SkirmishUnitEntity = target
	for _step: int in range(160):
		world.advance(0.05)
		if not _inside(unit.global_position, bounds, HERO_INSET):
			fail("attack-chasing unit left bounds at %s" % str(unit.global_position))
			break
		if not is_instance_valid(target) or not target.is_alive():
			break
		if not _inside(target.global_position, bounds, HERO_INSET):
			fail("attacked enemy left bounds at %s" % str(target.global_position))
			break
	assert_true(attacked_unit == target, "attack chase target identity stable")
	# Rally points beyond bounds keep being rejected; an edge rally resolves inside.
	var barracks_spot: Vector3 = _find_free_box(world, bounds, 5.0)
	for _attempt: int in range(80):
		if bool(world.can_place_building(PLAYER, &"building.barracks", barracks_spot, false).get("ok", false)):
			break
		var angle: float = float(_attempt) * 1.7
		barracks_spot = Vector3(
			clampf(_center(bounds).x + cos(angle) * (4.0 + float(_attempt) * 0.4), bounds.position.x + 4.0, bounds.end.x - 4.0),
			0.0,
			clampf(_center(bounds).y + sin(angle) * (4.0 + float(_attempt) * 0.4), bounds.position.y + 4.0, bounds.end.y - 4.0)
		)
	var barracks: BuildingEntity = world._spawn_building(PLAYER, &"building.barracks", barracks_spot, true)
	assert_not_null(barracks, "barracks spawned for rally test")
	if barracks == null:
		return
	var ids: Array[int] = [barracks.entity_id]
	var rejected: Dictionary = world.request_set_rally_point(PLAYER, ids, beyond)
	assert_false(bool(rejected.get("ok", true)), "rally point beyond bounds rejected")
	assert_eq(StringName(rejected.get("reason", &"")), &"out_of_bounds", "rally rejection reason")
	var accepted: Dictionary = world.request_set_rally_point(
		PLAYER, ids, Vector3(bounds.end.x - 0.4, 0.0, center.y)
	)
	assert_true(bool(accepted.get("ok", false)), "in-bounds edge rally accepted")
	var resolved: Vector3 = accepted.get("position", Vector3.INF) as Vector3
	assert_true(_inside(resolved, bounds, HERO_INSET), "edge rally resolved inside bounds: %s" % str(resolved))


# --- 3) Long simulation clamp for every unit + animal -----------------------

func test_all_units_and_animals_stay_inside_bounds_over_long_simulation() -> void:
	var world: SkirmishWorld = await _create_world(NO_FOG, {PLAYER: &"nation.aurelith", ENEMY: &"nation.ironvale"})
	var bounds: Rect2 = world.get_bounds()
	var center: Vector2 = _center(bounds)
	var own_units: Array[SkirmishUnitEntity] = world.get_units(PLAYER)
	var enemy_units: Array[SkirmishUnitEntity] = world.get_units(ENEMY)
	assert_greater(float(own_units.size()), 0.0, "own units exist")
	var worker_count: int = 0
	for unit: SkirmishUnitEntity in own_units:
		if unit.is_worker():
			worker_count += 1
	assert_greater(float(worker_count), 0.0, "workers are present in the long simulation")
	# Ships obey the same authoritative clamp even when spawned/displaced outside.
	var ship_definition: UnitDefinition = world.get_unit_definition(&"unit.fishing_boat")
	assert_not_null(ship_definition, "naval definition resolves")
	var ship: SkirmishUnitEntity = null
	if ship_definition != null:
		ship = world._spawn_unit_with_definition(
			PLAYER, ship_definition, Vector3(bounds.position.x - 18.0, 0.0, center.y)
		)
		assert_not_null(ship, "ship spawned through the shared spawn path")
		if ship != null:
			assert_true(_inside(ship.global_position, bounds, HERO_INSET), "ship spawn clamped inside bounds")
			assert_almost_eq(ship.global_position.y, world.get_water_level(), 0.001, "ship sits on the water level")
			ship.global_position = Vector3(bounds.end.x + 14.0, 0.0, bounds.position.y - 8.0)
	# Forced-out entities are snapped back inside on the very next tick.
	var forced_unit: SkirmishUnitEntity = own_units[own_units.size() - 1]
	forced_unit.global_position = Vector3(bounds.end.x + 7.0, 0.0, bounds.end.y + 5.0)
	var forced_sheep: ResourceNodeEntity = _first_sheep(world)
	assert_not_null(forced_sheep, "sheep exists for wander test")
	var enemy_unit: SkirmishUnitEntity = enemy_units[0] if not enemy_units.is_empty() else null
	if enemy_unit != null:
		enemy_unit.global_position = Vector3(bounds.position.x - 9.0, 0.0, center.y)
	if forced_sheep != null:
		forced_sheep.global_position = Vector3(bounds.position.x - 4.0, 0.0, bounds.position.y - 3.0)
	world.advance(0.05)
	assert_true(_inside(forced_unit.global_position, bounds, HERO_INSET), "forced-out unit clamped after one tick")
	if enemy_unit != null:
		assert_true(_inside(enemy_unit.global_position, bounds, HERO_INSET), "forced-out enemy clamped after one tick")
	if forced_sheep != null:
		assert_true(_inside(forced_sheep.global_position, bounds, RESOURCE_INSET), "forced-out sheep clamped after one tick")
	if ship != null:
		assert_true(_inside(ship.global_position, bounds, HERO_INSET), "forced-out ship clamped after one tick")
		assert_almost_eq(ship.global_position.y, world.get_water_level(), 0.001, "clamped ship stays on water level")
	# Send every own unit to an edge destination, then let sheep wander/flee for 30 s.
	var edge_targets: Array[Vector3] = []
	for dir: Vector3 in [Vector3(-1, 0, 0), Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 0, 1)]:
		edge_targets.append(_find_edge_run_up(world, bounds, dir, HERO_INSET)["boundary"] as Vector3)
	for index: int in range(own_units.size()):
		var unit: SkirmishUnitEntity = own_units[index]
		if not unit.is_alive():
			continue
		var target: Vector3 = edge_targets[index % edge_targets.size()]
		if _dry_land(world, Vector2(target.x, target.z)):
			world.request_move(PLAYER, [unit.entity_id] as Array[int], target)
	if forced_sheep != null:
		forced_sheep.global_position = Vector3(bounds.end.x - 1.0, 0.0, center.y)
		forced_sheep.note_threat(Vector3(center.x, 0.0, center.y))
	var min_boundary_distance: float = INF
	for _step: int in range(300):
		world.advance(0.1)
		if not _assert_all_entities_inside(world, bounds, "long advance"):
			break
		if _inside(forced_unit.global_position, bounds, HERO_INSET):
			min_boundary_distance = minf(min_boundary_distance, _boundary_distance(forced_unit.global_position, bounds, HERO_INSET))
	assert_true(min_boundary_distance <= 1.5, "at least one unit actually travelled to the map edge")
	assert_true(world.enforce_world_bounds() == 0, "clean state needs no extra clamping")


# --- 4) Out-of-bounds placement, wall line and rally rejection --------------

func _owned_workers(world: SkirmishWorld) -> Array[int]:
	var ids: Array[int] = []
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if unit.is_worker():
			ids.append(unit.entity_id)
	return ids


func _simulate(world: SkirmishWorld, seconds: float) -> void:
	var remaining: float = seconds
	var guard: int = 0
	while remaining > 0.0 and not world.is_match_over() and guard < 2000:
		guard += 1
		var slice: float = minf(0.1, remaining)
		world.advance(slice)
		remaining -= slice


func _stock(world: SkirmishWorld, player_id: int, wood: int, stone: int, gold: int) -> void:
	var inventory: ResourceInventory = world.get_economy()[player_id] as ResourceInventory
	if inventory == null:
		return
	inventory.add(&"wood", wood)
	inventory.add(&"stone", stone)
	inventory.add(&"gold", gold)


func _force_advance_age(world: SkirmishWorld, player_id: int, target_order: int) -> void:
	var age_service: AgeService = world.get_age_service()
	var guard: int = 0
	while age_service.get_current_age_order(player_id) < target_order and guard < 4:
		guard += 1
		var next_age: AgeDefinition = age_service.get_next_age_definition(player_id)
		if next_age == null:
			return
		var completed: Array[StringName] = []
		for required_id: StringName in next_age.required_buildings:
			completed.append(required_id)
		var result: Dictionary = age_service.start_advance(player_id, completed)
		assert_true(bool(result.get("ok", false)), "force age advance start: %s" % str(result))
		if not bool(result.get("ok", false)):
			return
		_simulate(world, next_age.advance_time_seconds + 0.2)


func test_out_of_bounds_placement_wall_line_and_rally_are_rejected() -> void:
	var world: SkirmishWorld = await _create_world()
	var bounds: Rect2 = world.get_bounds()
	var center: Vector2 = _center(bounds)
	# Age advance ticks only while its host building stands: place a completed
	# Town Center so the wall-unlocking age advance can finish in this fixture.
	_stock(world, PLAYER, 400, 100, 100)
	var host: BuildingEntity = world._spawn_building(
		PLAYER, &"building.town_center", _find_free_box(world, bounds, 8.0), true
	)
	assert_not_null(host, "age host building spawned for fixture")
	_force_advance_age(world, PLAYER, 2)
	var beyond := Vector3(bounds.end.x + 3.5, 0.0, center.y)
	var worker_ids: Array[int] = _owned_workers(world)
	assert_greater(float(worker_ids.size()), 0.0, "workers exist")
	var wood_before: int = int(world.get_player_resources(PLAYER).get("wood", 0))
	var check: Dictionary = world.can_place_building(PLAYER, WALL_ID, beyond, false)
	assert_false(bool(check.get("ok", true)), "placement beyond bounds invalid")
	assert_eq(StringName(check.get("reason", &"")), &"out_of_bounds", "placement reason out_of_bounds")
	var build_result: Dictionary = world.request_build(PLAYER, worker_ids, WALL_ID, beyond)
	assert_false(bool(build_result.get("ok", true)), "build request beyond bounds rejected")
	assert_eq(int(world.get_player_resources(PLAYER).get("wood", -1)), wood_before, "rejected build spends nothing")
	# Wall line entirely outside bounds places nothing.
	var outside_line: Array[Vector3] = [
		Vector3(bounds.end.x + 2.0, 0.0, center.y - 2.0), Vector3(bounds.end.x + 4.0, 0.0, center.y),
	]
	var line_fail: Dictionary = world.request_build_wall_line(PLAYER, worker_ids, WALL_ID, outside_line)
	assert_false(bool(line_fail.get("ok", true)), "wall line outside bounds rejected")
	assert_eq(int(line_fail.get("placed_count", -1)), 0, "no wall segment placed outside bounds")
	# Mixed line: valid inside segments placed, outside segment skipped.
	var inside_pair: Array[Vector3] = []
	for z_step: int in range(-24, 25):
		for x_step: int in range(-28, 29):
			var candidate := Vector3(center.x + float(x_step), 0.0, center.y + float(z_step))
			if not bool(world.can_place_building(PLAYER, WALL_ID, candidate, false).get("ok", false)):
				continue
			var next := candidate + Vector3(2.0, 0.0, 0.0)
			if bool(world.can_place_building(PLAYER, WALL_ID, next, false).get("ok", false)):
				inside_pair = [candidate, next]
				break
		if not inside_pair.is_empty():
			break
	assert_eq(inside_pair.size(), 2, "found two valid inside wall positions")
	if inside_pair.size() == 2:
		var mixed: Array[Vector3] = [inside_pair[0], beyond, inside_pair[1]]
		var placed_result: Dictionary = world.request_build_wall_line(PLAYER, worker_ids, WALL_ID, mixed)
		assert_true(bool(placed_result.get("ok", false)), "mixed wall line places valid segments")
		assert_eq(int(placed_result.get("placed_count", 0)), 2, "two inside segments placed")
		assert_eq(int(placed_result.get("skipped", 0)), 1, "outside segment skipped")
		for placed_value: Variant in placed_result.get("placed", []) as Array:
			var placed_building: BuildingEntity = placed_value as BuildingEntity
			assert_true(
				_inside(placed_building.global_position, bounds, placed_building.get_footprint_radius()),
				"placed wall stays inside bounds"
			)
	# Rally on a completed barracks: out-of-bounds rejected, inside edge clamped.
	var barracks: BuildingEntity = world._spawn_building(
		PLAYER, &"building.barracks", _find_free_box(world, bounds, 6.0), true
	)
	assert_not_null(barracks, "barracks available")
	if barracks != null:
		var rejected: Dictionary = world.request_set_rally_point(
			PLAYER, [barracks.entity_id] as Array[int], Vector3(bounds.position.x - 0.2, 0.0, center.y)
		)
		assert_false(bool(rejected.get("ok", true)), "rally just outside bounds rejected")
		assert_eq(StringName(rejected.get("reason", &"")), &"out_of_bounds")
		var accepted: Dictionary = world.request_set_rally_point(
			PLAYER, [barracks.entity_id] as Array[int], Vector3(bounds.position.x + 0.5, 0.0, center.y)
		)
		assert_true(bool(accepted.get("ok", false)), "rally inside near edge accepted")
		var resolved: Vector3 = accepted.get("position", Vector3.INF) as Vector3
		assert_true(_inside(resolved, bounds, HERO_INSET), "clamped rally stays inside bounds")


# --- 5) MapEdgeVoid in the real match scene ---------------------------------

func test_match_void_is_black_unshaded_visual_only_and_hides_backdrop() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Node3D = match_scene.get_world()
	var map: TestValleyMap = match_scene.get_map()
	var void_node: MapEdgeVoid = match_scene.get_map_edge_void()
	assert_not_null(void_node, "match attaches MapEdgeVoid")
	if void_node == null:
		return
	var bounds: Rect2 = world.call("get_bounds") as Rect2
	assert_eq(void_node.get_bounds(), bounds, "void uses world playable bounds")
	assert_eq(void_node.get_parent(), match_scene, "void is presentation sibling of the map")
	assert_true(void_node.get_void_material() is StandardMaterial3D, "material is StandardMaterial3D")
	var material: StandardMaterial3D = void_node.get_void_material()
	assert_eq(material.shading_mode, BaseMaterial3D.SHADING_MODE_UNSHADED, "void is unshaded")
	assert_eq(material.albedo_color, Color(0.0, 0.0, 0.0, 1.0), "void albedo is pure black")
	assert_true(material.disable_fog, "void ignores scene fog")
	assert_true(material.disable_ambient_light, "void ignores ambient light")
	assert_true(material.disable_receive_shadows, "void receives no shadows")
	var mesh_node: MeshInstance3D = void_node.get_mesh_instance()
	assert_not_null(mesh_node, "void mesh instance exists")
	if mesh_node != null:
		assert_eq(mesh_node.material_override, material, "mesh uses the void material")
		assert_eq(mesh_node.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "void casts no shadow")
		assert_true(mesh_node.mesh != null, "void mesh data exists")
	assert_true(
		void_node.find_children("*", "CollisionObject3D", true, false).is_empty(),
		"void has no physics/collision body"
	)
	assert_true(
		void_node.find_children("*", "CollisionShape3D", true, false).is_empty(),
		"void has no collision shape"
	)
	assert_false(void_node.is_processing(), "void does not process per frame")
	assert_false(void_node.is_physics_processing(), "void does not physics-process")
	var backdrop: Node = map.get_node_or_null("Backdrop")
	assert_not_null(backdrop, "map builds a Backdrop")
	if backdrop is Node3D:
		assert_false((backdrop as Node3D).visible, "Backdrop (hills/trees/peaks/clouds) hidden")
	assert_true(void_node.is_backdrop_hidden(), "void reports backdrop hidden")
	var edge_pines: Node = map.get_node_or_null("Dressing/EdgePineMultiMesh")
	if edge_pines is Node3D:
		assert_false((edge_pines as Node3D).visible, "out-of-bounds edge pines hidden")
	# Spawns/resources regression checks.
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	assert_not_null(hero, "hero still spawns with void enabled")
	if hero != null:
		assert_true(_inside(hero.global_position, bounds, HERO_INSET), "hero spawn inside bounds")
	assert_eq(world.call("get_units", PLAYER).size(), 4, "starting force + hero unchanged")
	assert_eq(world.call("get_units", ENEMY).size(), 4, "enemy starting force + hero unchanged")
	var resources: Array = world.call("get_resource_nodes") as Array
	assert_greater(float(resources.size()), 40.0, "resource layout unchanged in size")
	for value: Variant in resources:
		var node: ResourceNodeEntity = value as ResourceNodeEntity
		if node == null:
			continue
		assert_true(_inside(node.global_position, bounds, RESOURCE_INSET), "resource %s inside bounds" % node.name)
	var spawn: Vector3 = map.get_spawn_position()
	assert_true(bounds.has_point(Vector2(spawn.x, spawn.z)), "map spawn stays inside playable bounds")
	# RTS camera focus is configured to the same bounds and clamps requests.
	var rig: RtsCameraController = match_scene.get_camera_rig()
	assert_eq(rig.focus_bounds, bounds, "camera rig bounds match playable bounds")
	rig.set_focus_immediate(Vector3(bounds.end.x + 40.0, 0.0, bounds.position.y - 40.0))
	var focus: Vector3 = rig.get_focus_point()
	assert_almost_eq(focus.x, bounds.end.x, 0.001, "RTS focus clamped to east bound")
	assert_almost_eq(focus.z, bounds.position.y, 0.001, "RTS focus clamped to north bound")


# --- 6) Dynamic void geometry around any playable_bounds --------------------

func _assert_void_geometry(definition: MapDefinition, label: String) -> void:
	var holder := Node3D.new()
	holder.name = "VoidHolder_%s" % label
	add_root_node(holder)
	var void_node: MapEdgeVoid = MapEdgeVoid.attach(holder, null, definition)
	var bounds: Rect2 = definition.playable_bounds
	assert_eq(void_node.get_bounds(), bounds, "%s: void bounds match definition" % label)
	var mesh_node: MeshInstance3D = void_node.get_mesh_instance()
	assert_not_null(mesh_node, "%s: void mesh instance" % label)
	if mesh_node == null or mesh_node.mesh == null:
		fail("%s: void mesh missing" % label)
		return
	var outer_extent: float = void_node.get_outer_extent()
	var ground_margin: float = maxf(
		maxf(bounds.position.x + definition.ground_size.x * 0.5, definition.ground_size.x * 0.5 - bounds.end.x),
		maxf(bounds.position.y + definition.ground_size.y * 0.5, definition.ground_size.y * 0.5 - bounds.end.y)
	)
	assert_greater(outer_extent, ground_margin + 1000.0, "%s: void extends far past terrain margin" % label)
	var aabb: AABB = mesh_node.mesh.get_aabb()
	assert_almost_eq(aabb.position.x, bounds.position.x - outer_extent, 0.05, "%s: AABB reaches west outer extent" % label)
	assert_almost_eq(aabb.position.z, bounds.position.y - outer_extent, 0.05, "%s: AABB reaches north outer extent" % label)
	assert_almost_eq(aabb.end.x, bounds.end.x + outer_extent, 0.05, "%s: AABB reaches east outer extent" % label)
	assert_almost_eq(aabb.end.z, bounds.end.y + outer_extent, 0.05, "%s: AABB reaches south outer extent" % label)
	var arrays: Array = mesh_node.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	assert_greater(float(vertices.size()), 100.0, "%s: void mesh has geometry" % label)
	assert_false(bool(void_node.find_children("*", "CollisionObject3D", true, false).size() > 0), "visual only")
	var inside_count: int = 0
	var west: int = 0
	var east: int = 0
	var north: int = 0
	var south: int = 0
	var below_terrain: int = 0
	var huge_lift: int = 0
	for vertex: Vector3 in vertices:
		var xz := Vector2(vertex.x, vertex.z)
		if bounds.grow(-0.001).has_point(xz):
			inside_count += 1
		if is_equal_approx(vertex.x, bounds.position.x):
			west += 1
		if is_equal_approx(vertex.x, bounds.end.x):
			east += 1
		if is_equal_approx(vertex.z, bounds.position.y):
			north += 1
		if is_equal_approx(vertex.z, bounds.end.y):
			south += 1
		if (
			is_equal_approx(vertex.x, bounds.position.x) or is_equal_approx(vertex.x, bounds.end.x)
			or is_equal_approx(vertex.z, bounds.position.y) or is_equal_approx(vertex.z, bounds.end.y)
		):
			var terrain_y: float = TerrainShape.height_at(definition, vertex.x, vertex.z)
			if vertex.y < terrain_y - 0.001:
				below_terrain += 1
			if vertex.y > terrain_y + 2.5:
				huge_lift += 1
	assert_eq(inside_count, 0, "%s: no void vertex lies inside playable bounds" % label)
	assert_greater(float(west), 0.0, "%s: west perimeter edge covered" % label)
	assert_greater(float(east), 0.0, "%s: east perimeter edge covered" % label)
	assert_greater(float(north), 0.0, "%s: north perimeter edge covered" % label)
	assert_greater(float(south), 0.0, "%s: south perimeter edge covered" % label)
	assert_eq(below_terrain, 0, "%s: perimeter void never dips under terrain" % label)
	assert_eq(huge_lift, 0, "%s: perimeter void hugs terrain height" % label)


func test_void_geometry_surrounds_full_perimeter_for_test_valley_and_generated_preset() -> void:
	var base: MapDefinition = load("res://data/maps/test_valley.tres") as MapDefinition
	assert_not_null(base, "authored Test Valley definition loads")
	_assert_void_geometry(base, "test_valley")
	var generated: MapDefinition = MapGenerator.generate_for_match(4242, MapSizePreset.ID_FOUR, 2, base)
	assert_not_null(generated, "generated four-player definition")
	if generated != null:
		assert_greater(
			generated.playable_bounds.size.x, base.playable_bounds.size.x,
			"generated preset is larger than Test Valley"
		)
		_assert_void_geometry(generated, "generated_four")
	# Synthetic smaller bounds prove the void reads bounds dynamically.
	var synthetic: MapDefinition = base.duplicate(true) as MapDefinition
	synthetic.playable_bounds = Rect2(-19.5, -15.5, 39.0, 31.0)
	synthetic.ground_size = Vector2(48.0, 40.0)
	_assert_void_geometry(synthetic, "synthetic_bounds")


# --- 7) Void follows map rebuilds -------------------------------------------

func test_void_rebuilds_and_rehides_backdrop_when_map_definition_changes() -> void:
	var map: TestValleyMap = await _make_map()
	var holder := Node3D.new()
	add_root_node(holder)
	var void_node: MapEdgeVoid = MapEdgeVoid.attach(holder, map, map.definition)
	assert_true(void_node.is_backdrop_hidden(), "authored map backdrop hidden")
	var old_bounds: Rect2 = (map.definition as MapDefinition).playable_bounds
	var generated: MapDefinition = MapGenerator.generate_for_match(
		99, MapSizePreset.ID_FOUR, 2, map.definition
	)
	assert_not_null(generated, "generated definition for rebuild")
	if generated == null:
		return
	map.rebuild_for_definition(generated)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(void_node.get_bounds(), generated.playable_bounds, "void bounds follow rebuilt map")
	assert_true(void_node.get_bounds().size.x != old_bounds.size.x, "bounds actually changed")
	var mesh_node: MeshInstance3D = void_node.get_mesh_instance()
	assert_not_null(mesh_node, "void mesh rebuilt")
	if mesh_node != null and mesh_node.mesh != null:
		assert_almost_eq(
			mesh_node.mesh.get_aabb().position.x,
			generated.playable_bounds.position.x - void_node.get_outer_extent(),
			0.05,
			"rebuilt mesh matches new bounds"
		)
	var backdrop: Node = map.get_node_or_null("Backdrop")
	assert_not_null(backdrop, "rebuilt map has a fresh Backdrop")
	if backdrop is Node3D:
		assert_false((backdrop as Node3D).visible, "fresh Backdrop hidden after rebuild")
	assert_true(void_node.is_backdrop_hidden(), "void re-hid the rebuilt backdrop")
	var edge_pines: Node = map.get_node_or_null("Dressing/EdgePineMultiMesh")
	if edge_pines is Node3D:
		assert_false((edge_pines as Node3D).visible, "fresh out-of-bounds pines hidden after rebuild")


# --- 8) Cameras at the edges ------------------------------------------------

func test_hero_and_rts_cameras_stay_valid_at_map_edges() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Node3D = match_scene.get_world()
	var map: TestValleyMap = match_scene.get_map()
	var bounds: Rect2 = world.call("get_bounds") as Rect2
	var center: Vector2 = _center(bounds)
	var rig: RtsCameraController = match_scene.get_camera_rig()
	rig.edge_pan_enabled = false
	rig.pan_by_world_offset(Vector3(999.0, 0.0, 999.0))
	for _i: int in range(30):
		await get_scene_tree().process_frame
	var focus: Vector3 = rig.get_focus_point()
	assert_true(
		focus.x >= bounds.position.x - 0.001 and focus.x <= bounds.end.x + 0.001
		and focus.z >= bounds.position.y - 0.001 and focus.z <= bounds.end.y + 0.001,
		"RTS focus stays clamped inside bounds after panning (%.2f, %.2f)" % [focus.x, focus.z]
	)
	var hero: SkirmishUnitEntity = world.call("get_hero_unit", PLAYER) as SkirmishUnitEntity
	assert_not_null(hero, "hero exists for third-person camera check")
	if hero == null:
		return
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	assert_true(controller.enter_hero_mode(), "hero mode enters")
	var hero_cam: Camera3D = controller.get_camera()
	assert_not_null(hero_cam, "hero camera exists")
	var edge_spots: Array[Vector3] = [
		Vector3(center.x, 0.0, bounds.position.y + HERO_INSET + 0.02),
		Vector3(bounds.end.x - HERO_INSET - 0.02, 0.0, center.y),
		Vector3(center.x, 0.0, bounds.end.y - HERO_INSET - 0.02),
		Vector3(bounds.position.x + HERO_INSET + 0.02, 0.0, center.y),
	]
	for spot: Vector3 in edge_spots:
		spot.y = float(map.get_ground_height(spot))
		hero.global_position = spot
		await wait_physics_frames(16)
		var cam_pos: Vector3 = hero_cam.global_position
		assert_true(hero_cam.current, "hero camera is current in hero mode")
		assert_true(
			is_finite(cam_pos.x) and is_finite(cam_pos.y) and is_finite(cam_pos.z),
			"hero camera position stays finite at edge"
		)
		var ground_y: float = float(map.get_ground_height(cam_pos))
		assert_greater(cam_pos.y, ground_y + 0.1, "hero camera stays above ground at edge")
		assert_true(_inside(hero.global_position, bounds, HERO_INSET), "hero stays inside bounds at edge")
	controller.exit_hero_mode(&"test")
	await get_scene_tree().process_frame
	assert_false(controller.is_hero_mode_active(), "hero mode exits cleanly")
	assert_true(rig.get_camera().current, "RTS camera resumes after hero mode")
