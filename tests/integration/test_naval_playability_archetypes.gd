extends "res://tests/framework/test_case.gd"
## End-to-end naval/transport playability across all 10 map archetypes and
## representative sizes/seeds with a lightweight headless map (no terrain/nav
## mesh build needed by SkirmishWorld): geometry proofs for dock shore, landing
## pair, navigable water and fish; live world loop for Dock construction, ship
## production, boarding, move, landing and naval combat.

const PLAYER: int = 1
const ENEMY: int = 2
const PrerequisiteFixture = preload("res://tests/fixtures/building_prerequisite_fixture.gd")
const ARCHETYPES: Array[StringName] = [
	&"mainland", &"ponds", &"island", &"sea", &"oasis",
	&"highlands", &"riverlands", &"twin_lakes", &"badlands", &"marshlands",
]
const WORLD_SIZES: Array[StringName] = [&"duel", &"four"]
const GEOMETRY_SEEDS: Array[int] = [317, 4]
const DOCK_OFFSETS: Array[float] = [1.3, 1.8, 2.3, 2.8]
const SHIP_MARGIN: float = SkirmishWorld.SHIP_WATER_MARGIN
const BOARDING_IDS: Array[StringName] = [
	&"unit.worker", &"unit.militia", &"unit.archer", &"unit.cavalry", &"unit.healer",
]


## Minimal TestValleyMap stand-in: SkirmishWorld only reads definition queries
## (bounds/ground height/water), so skip terrain meshes and nav baking.
class FastMap extends TestValleyMap:
	func _ready() -> void:
		pass


func _label(type_id: StringName, size_id: StringName, seed_value: int) -> String:
	return "%s/%s/seed=%d" % [String(type_id), String(size_id), seed_value]


func _shore_candidates(definition: MapDefinition, angle_steps: int = 24) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for offset: float in DOCK_OFFSETS:
		if definition.water_radius > 0.0:
			for step: int in range(angle_steps):
				var angle: float = TAU * float(step) / float(angle_steps)
				var radius: float = TerrainShape.water_edge_radius(definition, angle) + offset
				out.append(definition.water_center + Vector2(cos(angle), sin(angle)) * radius)
		if definition.has_ponds():
			for pond_index: int in range(definition.extra_water_centers.size()):
				for step: int in range(angle_steps):
					var angle: float = TAU * float(step) / float(angle_steps)
					var radius: float = TerrainShape.pond_edge_radius(
						definition, pond_index, angle
					) + offset
					out.append(
						definition.extra_water_centers[pond_index]
						+ Vector2(cos(angle), sin(angle)) * radius
					)
		if definition.has_ocean():
			for land_index: int in range(definition.land_centers.size()):
				for step: int in range(angle_steps):
					var angle: float = TAU * float(step) / float(angle_steps)
					var coast: float = TerrainShape.land_edge_radius(
						definition, land_index, angle
					)
					var radius: float = coast - offset
					if radius > 0.0:
						out.append(
							definition.land_centers[land_index]
							+ Vector2(cos(angle), sin(angle)) * radius
						)
	return out


func _footprint_offsets() -> Array[Vector2]:
	# Mirrors the Dock footprint 3.3 x 2.2 m sample rule at yaw 0.
	var half := Vector2(1.65, 1.1)
	return [
		Vector2(-half.x, -half.y), Vector2(0.0, -half.y), Vector2(half.x, -half.y),
		Vector2(-half.x, 0.0), Vector2(half.x, 0.0),
		Vector2(-half.x, half.y), Vector2(0.0, half.y), Vector2(half.x, half.y),
	]


func _dock_terrain_ok(definition: MapDefinition, point: Vector2) -> bool:
	if not definition.playable_bounds.grow(-2.4).has_point(point):
		return false
	var water_distance: float = TerrainShape.water_distance(definition, point.x, point.y)
	if water_distance < 0.1 or water_distance > SkirmishWorld.DOCK_MAX_SHORE_DISTANCE:
		return false
	if TerrainShape.is_river(definition, point.x, point.y, 0.1):
		return false
	if definition.has_terrain_features():
		if TerrainShape.is_terrain_blocked(
			definition, point.x, point.y, -SkirmishWorld.MOUNTAIN_BUILDING_CLEARANCE
		):
			return false
		if TerrainShape.get_slope_degrees(definition, point.x, point.y) > SkirmishWorld.MAX_BUILDING_SLOPE_DEGREES:
			return false
	for offset: Vector2 in _footprint_offsets():
		var sx: float = point.x + offset.x
		var sz: float = point.y + offset.y
		if TerrainShape.water_distance(definition, sx, sz) < 0.1:
			return false
		if TerrainShape.is_river(definition, sx, sz, 0.1):
			return false
		if definition.has_terrain_features():
			if TerrainShape.is_terrain_blocked(
				definition, sx, sz, -SkirmishWorld.MOUNTAIN_BUILDING_CLEARANCE
			):
				return false
			if TerrainShape.get_slope_degrees(definition, sx, sz) > SkirmishWorld.MAX_BUILDING_SLOPE_DEGREES:
				return false
	return true


func _has_dock_shore_geometry(definition: MapDefinition) -> bool:
	for candidate: Vector2 in _shore_candidates(definition):
		if _dock_terrain_ok(definition, candidate):
			return true
	return false


func _land_point_ok(definition: MapDefinition, point: Vector2) -> bool:
	if not definition.playable_bounds.grow(-1.0).has_point(point):
		return false
	if TerrainShape.is_water(definition, point.x, point.y, 0.0):
		return false
	if TerrainShape.is_river(definition, point.x, point.y, 0.0):
		return false
	return not TerrainShape.is_terrain_blocked(definition, point.x, point.y, 0.0)


func _has_landing_geometry(definition: MapDefinition) -> bool:
	if definition.water_radius > 0.0:
		for step: int in range(48):
			var angle: float = TAU * float(step) / 48.0
			var dir := Vector2(cos(angle), sin(angle))
			var edge: float = TerrainShape.water_edge_radius(definition, angle)
			var water: Vector2 = definition.water_center + dir * (edge - 1.05)
			var land: Vector2 = definition.water_center + dir * (edge + 1.05)
			if TerrainShape.is_naval_water(definition, water.x, water.y, SHIP_MARGIN):
				if _land_point_ok(definition, land) and water.distance_to(land) <= 2.5:
					return true
	if definition.has_ponds():
		for index: int in range(definition.extra_water_centers.size()):
			for step: int in range(48):
				var angle: float = TAU * float(step) / 48.0
				var dir := Vector2(cos(angle), sin(angle))
				var edge: float = TerrainShape.pond_edge_radius(definition, index, angle)
				var water: Vector2 = definition.extra_water_centers[index] + dir * (edge - 1.05)
				var land: Vector2 = definition.extra_water_centers[index] + dir * (edge + 1.05)
				if TerrainShape.is_naval_water(definition, water.x, water.y, SHIP_MARGIN):
					if _land_point_ok(definition, land) and water.distance_to(land) <= 2.5:
						return true
	if definition.has_ocean():
		for index: int in range(definition.land_centers.size()):
			for step: int in range(48):
				var angle: float = TAU * float(step) / 48.0
				var dir := Vector2(cos(angle), sin(angle))
				var coast: float = TerrainShape.land_edge_radius(definition, index, angle)
				var water: Vector2 = definition.land_centers[index] + dir * (coast + 1.05)
				var land: Vector2 = definition.land_centers[index] + dir * (coast - 1.05)
				if TerrainShape.is_naval_water(definition, water.x, water.y, SHIP_MARGIN):
					if _land_point_ok(definition, land) and water.distance_to(land) <= 2.5:
						return true
	return false


func _has_naval_water(definition: MapDefinition) -> bool:
	for body: Dictionary in definition.get_water_bodies():
		var kind: StringName = body["kind"] as StringName
		if kind == &"ocean":
			var bounds: Rect2 = definition.playable_bounds
			var x: float = bounds.position.x + 2.0
			while x < bounds.end.x:
				var z: float = bounds.position.y + 2.0
				while z < bounds.end.y:
					if TerrainShape.is_naval_water(definition, x, z, SHIP_MARGIN):
						return true
					z += 4.0
				x += 4.0
		else:
			var center: Vector2 = body["center"] as Vector2
			if TerrainShape.is_naval_water(definition, center.x, center.y, SHIP_MARGIN):
				return true
	return false


func _has_naval_fish(definition: MapDefinition) -> bool:
	for entry: Dictionary in MapGenerator.build_resource_layout(definition):
		if (entry["kind"] as StringName) != &"fish":
			continue
		var pos: Vector2 = entry["pos"] as Vector2
		if TerrainShape.is_naval_water(definition, pos.x, pos.y, 0.5):
			return true
	return false


func test_all_archetypes_and_sizes_have_dock_shore_naval_water_and_landing_geometry() -> void:
	for type_id: StringName in ARCHETYPES:
		for size_id: StringName in WORLD_SIZES:
			for seed_value: int in GEOMETRY_SEEDS:
				var label: String = _label(type_id, size_id, seed_value)
				var definition: MapDefinition = MapGenerator.generate_for_match(
					seed_value, size_id, 0, null, type_id
				)
				assert_eq(definition.map_type_id, type_id, "%s type id" % label)
				assert_true(definition.has_water(), "%s has still water" % label)
				assert_true(definition.get_water_bodies().size() >= 1, "%s lists water bodies" % label)
				assert_true(_has_naval_water(definition), "%s has ship-navigable water" % label)
				assert_true(_has_naval_fish(definition), "%s has fish on naval water" % label)
				assert_true(_has_dock_shore_geometry(definition), "%s has a legal shoreline Dock spot" % label)
				assert_true(_has_landing_geometry(definition), "%s has a valid shore landing pair" % label)


func _create_fast_world(definition: MapDefinition) -> SkirmishWorld:
	var map := FastMap.new()
	map.definition = definition
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "NavalPlayabilityWorld"
	world.set_meta(&"fast_map", map)
	add_root_node(world)
	world.configure(map, {}, {"starting_age_id": "age.feudal"})
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _advance(world: SkirmishWorld, seconds: float, step: float = 0.5) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice



func _anchor_town_center(world: SkirmishWorld, player_id: int) -> Vector3:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building.global_position
	var definition: MapDefinition = world.get_map_definition()
	return Vector3(definition.spawn_position.x, 0.0, definition.spawn_position.z)


func _find_dock_position(world: SkirmishWorld, player_id: int, anchor: Vector3) -> Vector3:
	var definition: MapDefinition = world.get_map_definition()
	var candidates: Array[Vector2] = _shore_candidates(definition)
	candidates.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		var da: float = a.distance_squared_to(Vector2(anchor.x, anchor.z))
		var db: float = b.distance_squared_to(Vector2(anchor.x, anchor.z))
		if not is_equal_approx(da, db):
			return da < db
		return a.x < b.x if not is_equal_approx(a.x, b.x) else a.y < b.y)
	var bounds: Rect2 = world.get_bounds()
	var tried: int = 0
	for candidate: Vector2 in candidates:
		if not bounds.has_point(candidate):
			continue
		tried += 1
		if tried > 600:
			break
		var position := Vector3(candidate.x, 0.0, candidate.y)
		var check: Dictionary = world.can_place_building(player_id, &"building.dock", position, false)
		if bool(check.get("ok", false)):
			return check.get("position", position) as Vector3
	return Vector3.INF


func _find_landing_point(world: SkirmishWorld, ship: SkirmishUnitEntity) -> Vector3:
	var origin: Vector3 = ship.global_position
	for ring: float in [1.2, 1.6, 2.0, 2.4]:
		for step: int in range(32):
			var angle: float = TAU * float(step) / 32.0
			var x: float = origin.x + cos(angle) * ring
			var z: float = origin.z + sin(angle) * ring
			if world.is_water_position(x, z):
				continue
			var candidate := Vector3(x, world._ground_height_at(x, z), z)
			var check: Dictionary = world.validate_ship_landing(ship.entity_id, candidate)
			if bool(check.get("ok", false)):
				return candidate
	return Vector3.INF


## Water point near [param landing] that is reachable from the ship and far
## enough to prove movement while staying within landing range of the shore.
func _find_shore_move_target(
	world: SkirmishWorld, ship: SkirmishUnitEntity, landing: Vector3
) -> Vector3:
	var ship_xz := Vector2(ship.global_position.x, ship.global_position.z)
	var landing_xz := Vector2(landing.x, landing.z)
	for ring: float in [1.2, 1.6, 2.0]:
		for step: int in range(16):
			var angle: float = TAU * float(step) / 16.0
			var candidate := landing_xz + Vector2(cos(angle), sin(angle)) * ring
			if candidate.distance_to(ship_xz) < 0.7:
				continue
			if not world.is_naval_water_position(candidate.x, candidate.y, 0.9):
				continue
			if not world.can_naval_reach(ship_xz, candidate):
				continue
			return Vector3(candidate.x, world.get_water_level(), candidate.y)
	return Vector3.INF


func _unit_by_id(world: SkirmishWorld, player_id: int, unit_id: StringName) -> SkirmishUnitEntity:
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit != null and unit.is_alive() and unit.definition != null and unit.definition.unit_id == unit_id:
			return unit
	return null


func _wait_for_unit(
	world: SkirmishWorld, player_id: int, unit_id: StringName, max_seconds: float
) -> SkirmishUnitEntity:
	var elapsed: float = 0.0
	while elapsed < max_seconds and not world.is_match_over():
		var found: SkirmishUnitEntity = _unit_by_id(world, player_id, unit_id)
		if found != null:
			return found
		world.advance(1.0)
		elapsed += 1.0
	return _unit_by_id(world, player_id, unit_id)


func _free_fast_world(world: SkirmishWorld) -> void:
	var map_node: Node = world.get_meta(&"fast_map") as Node
	world.queue_free()
	if map_node != null and is_instance_valid(map_node):
		map_node.queue_free()
	await get_scene_tree().process_frame


func _run_world_naval_flow(type_id: StringName, size_id: StringName, seed_value: int) -> void:
	var label: String = _label(type_id, size_id, seed_value)
	var definition: MapDefinition = MapGenerator.generate_for_match(
		seed_value, size_id, 2, null, type_id
	)
	var world: SkirmishWorld = await _create_fast_world(definition)
	var anchor: Vector3 = _anchor_town_center(world, PLAYER)
	PrerequisiteFixture.ensure_prerequisites(world, PLAYER, &"building.dock", anchor)
	for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
		world.deposit_resource(PLAYER, kind, 3000)
		world.deposit_resource(ENEMY, kind, 3000)
	var dock_position: Vector3 = _find_dock_position(world, PLAYER, anchor)
	assert_true(is_finite(dock_position.x), "%s legal Dock position found" % label)
	if not is_finite(dock_position.x):
		await _free_fast_world(world)
		return
	var water_distance: float = TerrainShape.water_distance(
		definition, dock_position.x, dock_position.z
	)
	assert_true(
		water_distance > 0.1 and water_distance <= SkirmishWorld.DOCK_MAX_SHORE_DISTANCE,
		"%s Dock site hugs still water (distance %.2f)" % [label, water_distance]
	)
	var worker_ids: Array[int] = []
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if unit.is_worker():
			worker_ids.append(unit.entity_id)
	var build_result: Dictionary = world.request_build(
		PLAYER, worker_ids, &"building.dock", dock_position
	)
	assert_true(bool(build_result.get("ok", false)), "%s Dock build accepted: %s" % [label, str(build_result)])
	if not bool(build_result.get("ok", false)):
		await _free_fast_world(world)
		return
	var dock: BuildingEntity = build_result["building"] as BuildingEntity
	var dock_elapsed: float = 0.0
	while (
		dock_elapsed < 30.0 and not world.is_match_over()
		and dock != null and is_instance_valid(dock) and not dock.is_constructed()
	):
		world.advance(1.0)
		dock_elapsed += 1.0
	var dock_done: bool = dock != null and is_instance_valid(dock) and dock.is_constructed()
	assert_true(dock_done, "%s Dock constructs" % label)
	if not dock_done:
		await _free_fast_world(world)
		return
	assert_eq(
		world.request_train(PLAYER, dock.entity_id, &"unit.transport_ship"),
		{"ok": true, "reason": &"ok"},
		"%s transport ship queued" % label
	)
	var transport: SkirmishUnitEntity = _wait_for_unit(
		world, PLAYER, &"unit.transport_ship", 25.0
	)
	assert_not_null(transport, "%s transport ship spawns from Dock" % label)
	if transport == null:
		await _free_fast_world(world)
		return
	var ship_pos: Vector3 = transport.global_position
	assert_true(
		world.is_naval_water_position(ship_pos.x, ship_pos.z, SkirmishWorld.SHIP_WATER_MARGIN),
		"%s transport spawns on navigable water" % label
	)
	assert_almost_eq(ship_pos.y, world.get_water_level(), 0.001, "%s transport floats at water level" % label)
	var landing: Vector3 = _find_landing_point(world, transport)
	assert_true(is_finite(landing.x), "%s transport has a valid landing point" % label)
	if not is_finite(landing.x):
		await _free_fast_world(world)
		return
	var boarded: int = 0
	for index: int in range(BOARDING_IDS.size()):
		var angle: float = TAU * float(index) / float(BOARDING_IDS.size())
		var spot := landing + Vector3(cos(angle) * 0.45, 0.0, sin(angle) * 0.45)
		var passenger: SkirmishUnitEntity = world._spawn_unit(
			PLAYER, BOARDING_IDS[index], spot
		) as SkirmishUnitEntity
		if passenger == null:
			continue
		passenger.global_position = spot
		if world.request_embark_unit(PLAYER, transport.entity_id, passenger.entity_id):
			boarded += 1
	assert_eq(boarded, 5, "%s five land units board the transport" % label)
	assert_eq(world.get_ship_passenger_count(transport.entity_id), 5, "%s cargo full 5" % label)
	var move_target: Vector3 = _find_shore_move_target(world, transport, landing)
	assert_true(is_finite(move_target.x), "%s reachable shore-side water point exists" % label)
	if not is_finite(move_target.x):
		await _free_fast_world(world)
		return
	var ship_before_move: Vector3 = transport.global_position
	assert_true(
		world.request_move(PLAYER, [transport.entity_id], move_target),
		"%s transport move order accepted" % label
	)
	_advance(world, 2.0, 0.1)
	assert_greater(
		Vector2(transport.global_position.x - ship_before_move.x, transport.global_position.z - ship_before_move.z).length(),
		0.15, "%s transport moved on water" % label
	)
	assert_true(
		world.is_naval_water_position(transport.global_position.x, transport.global_position.z, SkirmishWorld.SHIP_WATER_MARGIN - 0.05),
		"%s transport stays on navigable water after moving" % label
	)
	var new_landing: Vector3 = _find_landing_point(world, transport)
	assert_true(is_finite(new_landing.x), "%s landing after move exists" % label)
	if is_finite(new_landing.x):
		var landed_unit_count_before: int = world.get_units(PLAYER).size()
		var landing_result: Dictionary = world.request_ship_landing(
			PLAYER, transport.entity_id, new_landing
		)
		assert_true(bool(landing_result.get("ok", false)), "%s ship lands a passenger: %s" % [label, str(landing_result)])
		assert_eq(world.get_ship_passenger_count(transport.entity_id), 4, "%s cargo drops to 4" % label)
		assert_eq(world.get_units(PLAYER).size(), landed_unit_count_before + 1, "%s landed unit joins the field" % label)
	assert_eq(
		world.request_train(PLAYER, dock.entity_id, &"unit.war_galley"),
		{"ok": true, "reason": &"ok"},
		"%s war galley queued" % label
	)
	var galley: SkirmishUnitEntity = _wait_for_unit(
		world, PLAYER, &"unit.war_galley", 25.0
	)
	assert_not_null(galley, "%s war galley spawns from Dock" % label)
	if galley == null:
		await _free_fast_world(world)
		return
	var enemy_pos: Vector3 = galley.global_position + Vector3(1.6, 0.0, 0.0)
	if not world.is_naval_water_position(enemy_pos.x, enemy_pos.z, 0.1):
		enemy_pos = galley.global_position - Vector3(1.6, 0.0, 0.0)
	var enemy_ship: SkirmishUnitEntity = world._spawn_unit(
		ENEMY, &"unit.war_galley", enemy_pos
	) as SkirmishUnitEntity
	assert_not_null(enemy_ship, "%s enemy ship spawned" % label)
	if enemy_ship != null:
		var health_before: float = enemy_ship.get_health()
		assert_true(
			world.request_attack(PLAYER, [galley.entity_id], enemy_ship.entity_id),
			"%s galley attack order accepted" % label
		)
		_advance(world, 1.6, 0.1)
		assert_true(enemy_ship.get_health() < health_before, "%s naval combat deals damage" % label)
	await _free_fast_world(world)


func test_world_naval_loop_all_archetypes_duel_seed317() -> void:
	for type_id: StringName in ARCHETYPES:
		await _run_world_naval_flow(type_id, &"duel", 317)


func test_world_naval_loop_representative_archetypes_four_seed4() -> void:
	# Larger 4-player-size maps (4x area) for each water family; geometry test
	# above already proves all 10 archetypes x 2 sizes x 2 seeds.
	for type_id: StringName in [&"ponds", &"riverlands", &"twin_lakes", &"marshlands", &"island", &"sea"]:
		await _run_world_naval_flow(type_id, &"four", 4)



func _run_stationary_ship_duel(
	first_id: StringName, second_id: StringName
) -> StringName:
	var definition: MapDefinition = MapGenerator.generate_for_match(
		317, &"duel", 2, null, &"mainland"
	)
	var world: SkirmishWorld = await _create_fast_world(definition)
	var center := Vector2(definition.water_center.x, definition.water_center.y)
	assert_true(
		world.is_naval_water_position(center.x, center.y, 1.5),
		"mainland lake center is navigable water"
	)
	var first: SkirmishUnitEntity = world._spawn_unit(
		PLAYER, first_id, Vector3(center.x - 1.0, 0.0, center.y)
	) as SkirmishUnitEntity
	var second: SkirmishUnitEntity = world._spawn_unit(
		ENEMY, second_id, Vector3(center.x + 1.0, 0.0, center.y)
	) as SkirmishUnitEntity
	if first == null or second == null:
		await _free_fast_world(world)
		return &""
	assert_true(world.request_attack(PLAYER, [first.entity_id], second.entity_id), "first attack ordered")
	assert_true(world.request_attack(ENEMY, [second.entity_id], first.entity_id), "second attack ordered")
	var elapsed: float = 0.0
	while elapsed < 30.0 and first.is_alive() and second.is_alive() and not world.is_match_over():
		world.advance(0.1)
		elapsed += 0.1
	var winner: StringName = &""
	if first.is_alive() and not second.is_alive():
		winner = first_id
	elif second.is_alive() and not first.is_alive():
		winner = second_id
	await _free_fast_world(world)
	return winner


func test_naval_counter_duels_in_world_are_deterministic() -> void:
	assert_eq(
		await _run_stationary_ship_duel(&"unit.ram_ship", &"unit.war_galley"),
		&"unit.ram_ship", "ram ship wins the close-range anti-naval duel"
	)
	assert_eq(
		await _run_stationary_ship_duel(&"unit.turtle_ship", &"unit.ram_ship"),
		&"unit.turtle_ship", "turtle ship beats the ram ship in a close brawl"
	)
	assert_eq(
		await _run_stationary_ship_duel(&"unit.flagship", &"unit.ram_ship"),
		&"unit.flagship", "flagship beats the ram ship in a line duel"
	)
