extends "res://tests/framework/test_case.gd"
## Integration tests for walls converting to gates and the timed gate state
## machine: Closed -> Opening -> Open -> Closing -> Closed, friendly-only
## triggers, enemy pass-through only while Open, overlap/close reversal,
## rotated gate preservation, breach/destroy permanent passage and signals.

const PLAYER: int = 1
const ENEMY: int = 2
const STEP: float = 0.05


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "WallGateWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _simulate(world: SkirmishWorld, seconds: float) -> void:
	var remaining: float = seconds
	while remaining > 0.0001 and not world.is_match_over():
		var slice: float = minf(STEP, remaining)
		world.advance(slice)
		remaining -= slice


func _advance_until_state(
	world: SkirmishWorld, gate_entity_id: int, state: StringName, max_seconds: float
) -> bool:
	var elapsed: float = 0.0
	while elapsed < max_seconds and not world.is_match_over():
		if world.get_gate_state(gate_entity_id) == state:
			return true
		world.advance(STEP)
		elapsed += STEP
	return world.get_gate_state(gate_entity_id) == state


func _stock(world: SkirmishWorld, player_id: int = PLAYER) -> void:
	var inventory: ResourceInventory = world.get_economy()[player_id] as ResourceInventory
	for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
		inventory.add(kind, 5000)


func _force_imperial(world: SkirmishWorld) -> void:
	_stock(world)
	var age_service: AgeService = world.get_age_service()
	var guard: int = 0
	while age_service.get_current_age_order(PLAYER) < 4 and guard < 5:
		guard += 1
		var next_age: AgeDefinition = age_service.get_next_age_definition(PLAYER)
		if next_age == null:
			return
		var completed: Array[StringName] = []
		for required_id: StringName in next_age.required_buildings:
			completed.append(required_id)
		if not bool(age_service.start_advance(PLAYER, completed).get("ok", false)):
			return
		_simulate(world, next_age.advance_time_seconds + 0.2)
	_stock(world)


func _find_open_spot(world: SkirmishWorld, building_id: StringName, clearance: float = 3.0) -> Vector3:
	var definition: BuildingDefinition = world.get_building_definition(building_id)
	if definition == null:
		return Vector3.INF
	var bounds: Rect2 = world.get_bounds()
	var entities: Dictionary = world.get("_entities") as Dictionary
	var z: float = bounds.position.y + 6.0
	while z <= bounds.end.y - 6.0:
		var x: float = bounds.position.x + 6.0
		while x <= bounds.end.x - 6.0:
			var candidate := Vector3(x, 0.0, z)
			if world._validate_building_terrain(definition, candidate, 0.0) != &"":
				x += 2.0
				continue
			var free: bool = true
			for raw: Variant in entities.values():
				if raw is BuildingEntity and (raw as BuildingEntity).is_alive():
					if FootprintCollision.circle_overlap(
						world.get_building_obb(raw as BuildingEntity), Vector2(x, z), clearance, 0.6
					):
						free = false
						break
				elif raw is ResourceNodeEntity and (raw as ResourceNodeEntity).is_alive():
					var node: ResourceNodeEntity = raw as ResourceNodeEntity
					if Vector2(node.position.x - x, node.position.z - z).length() < node.get_selection_radius() + clearance + 0.6:
						free = false
						break
			if free:
				return candidate
			x += 2.0
		z += 2.0
	return Vector3.INF


## Teleports every land unit farther than [param radius] from [param center] to a
## far corner so only units spawned by the test interact with the gate.
func _park_units_away(world: SkirmishWorld, center: Vector3, radius: float = 10.0) -> void:
	var bounds: Rect2 = world.get_bounds()
	var far_corners: Array[Vector3] = [
		Vector3(bounds.position.x + 2.0, 0.0, bounds.position.y + 2.0),
		Vector3(bounds.end.x - 2.0, 0.0, bounds.position.y + 2.0),
		Vector3(bounds.position.x + 2.0, 0.0, bounds.end.y - 2.0),
		Vector3(bounds.end.x - 2.0, 0.0, bounds.end.y - 2.0),
	]
	var far: Vector3 = far_corners[0]
	for corner: Vector3 in far_corners:
		if Vector2(corner.x - center.x, corner.z - center.z).length() > Vector2(far.x - center.x, far.z - center.z).length():
			far = corner
	for player_id: int in [PLAYER, ENEMY]:
		for unit: SkirmishUnitEntity in world.get_units(player_id):
			if unit == null or not unit.is_alive() or unit.is_naval():
				continue
			if Vector2(unit.global_position.x - center.x, unit.global_position.z - center.z).length() < radius:
				var pos := Vector3(far.x, world._ground_height_at(far.x, far.z), far.z)
				unit.global_position = pos
				unit.set_move_via([] as Array[Vector3])


func _make_gate(
	world: SkirmishWorld, wall_id: StringName, spot: Vector3, yaw: float = 0.0
) -> BuildingEntity:
	var wall: BuildingEntity = world._spawn_building(PLAYER, wall_id, spot, true, yaw)
	assert_not_null(wall, "wall spawned")
	if wall == null:
		return null
	var result: Dictionary = world.request_upgrade_building(PLAYER, wall.entity_id)
	assert_true(bool(result.get("ok", false)), "wall -> gate upgrade started: %s" % str(result))
	var options: Array[Dictionary] = world.get_upgrade_options(wall.entity_id, PLAYER)
	assert_true(options.size() >= 1, "wall exposes at least a gate upgrade option")
	var target_id: StringName = wall.definition.get_upgrade_target_ids()[0]
	var target_def: BuildingDefinition = world.get_building_definition(target_id)
	assert_not_null(target_def)
	if target_def == null:
		return null
	# Wait for completion using the gate build time (plus one tick).
	_simulate(world, target_def.build_time_seconds + 0.2)
	if not wall.is_alive() or wall.definition == null or not wall.definition.is_gate:
		fail("wall did not convert into %s" % String(target_id))
		return null
	return wall


func _planar(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func test_wall_to_gate_upgrade_preserves_identity_and_starts_closed() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_imperial(world)
	var spot: Vector3 = _find_open_spot(world, &"building.wooden_wall")
	assert_true(spot.is_finite(), "open wall spot")
	if not spot.is_finite():
		return
	_park_units_away(world, spot)
	var yaw: float = PI * 0.25
	var wall: BuildingEntity = world._spawn_building(PLAYER, &"building.wooden_wall", spot, true, yaw)
	assert_not_null(wall)
	if wall == null:
		return
	var wall_id: int = wall.entity_id
	var gate_def: BuildingDefinition = world.get_upgrade_target_definition(wall_id)
	assert_not_null(gate_def)
	if gate_def == null:
		return
	assert_eq(gate_def.building_id, &"building.wooden_gate", "wooden wall primary conversion is the wooden gate")
	assert_true(gate_def.is_gate)
	assert_false(gate_def.buildable, "gates are only obtained by upgrading walls")
	# Damage the wall first: conversion should heal to full.
	wall.get_state().apply_damage(120.0)
	_stock(world)
	var resources_before: Dictionary = world.get_player_resources(PLAYER)
	var result: Dictionary = world.request_upgrade_building(PLAYER, wall_id)
	assert_true(bool(result.get("ok", false)), "upgrade accepted")
	var resources_after: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(int(resources_after["wood"]), int(resources_before["wood"]) - gate_def.wood_cost, "gate wood cost spent")
	assert_eq(int(resources_after["stone"]), int(resources_before["stone"]) - gate_def.stone_cost, "gate stone cost spent")
	assert_eq(int(resources_after["gold"]), int(resources_before["gold"]) - gate_def.gold_cost, "gate gold cost spent")
	_simulate(world, gate_def.build_time_seconds - 0.2)
	assert_true(wall.is_upgrading(), "gate still under construction before build time elapses")
	_simulate(world, 0.4)
	assert_false(wall.is_upgrading(), "gate upgrade completed")
	assert_eq(wall.definition.building_id, &"building.wooden_gate")
	assert_eq(wall.owner_player_id, PLAYER, "owner preserved")
	assert_eq(wall.entity_id, wall_id, "entity id preserved in-place")
	assert_almost_eq(wall.global_position.x, spot.x, 0.001, "position x preserved")
	assert_almost_eq(wall.global_position.z, spot.z, 0.001, "position z preserved")
	assert_almost_eq(wall.get_yaw(), PI * 0.25, 0.001, "rotated wall keeps its yaw as a gate")
	assert_almost_eq(wall.get_health(), wall.get_max_health(), 0.001, "converted gate starts at full health")
	assert_eq(world.get_gate_state(wall_id), &"closed", "new gate starts closed")
	assert_false(world.is_gate_open(wall_id))
	assert_almost_eq(world.get_gate_progress(wall_id), 0.0, 0.001)
	assert_true(world.is_position_blocked_by_wall(spot.x, spot.z, 0.35), "closed gate blocks movement")
	var tc: BuildingEntity = world._find_completed_town_center(PLAYER)
	if tc != null:
		assert_eq(world.get_gate_state(tc.entity_id), &"", "non-gates have empty gate state")
		assert_false(world.is_gate_open(tc.entity_id))
	var options_after: Array[Dictionary] = world.get_upgrade_options(wall_id, PLAYER)
	assert_true(options_after.is_empty(), "gates cannot be upgraded further")
	assert_eq(StringName(world.can_upgrade_building(PLAYER, wall_id).get("reason", &"")), &"no_upgrade")


func test_gate_timed_state_machine_friendly_enemy_and_overlap() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_imperial(world)
	var spot: Vector3 = _find_open_spot(world, &"building.wooden_wall")
	assert_true(spot.is_finite(), "open wall spot")
	if not spot.is_finite():
		return
	_park_units_away(world, spot)
	var gate: BuildingEntity = _make_gate(world, &"building.wooden_wall", spot, 0.0)
	assert_not_null(gate)
	if gate == null:
		return
	_park_units_away(world, spot)
	var gate_id: int = gate.entity_id
	var gate_pos: Vector3 = gate.global_position
	var definition: BuildingDefinition = gate.definition
	var trigger: float = definition.gate_trigger_radius
	var open_time: float = definition.gate_open_seconds
	var close_time: float = definition.gate_close_seconds
	var transitions: Array[String] = []
	world.gate_state_changed.connect(func(entity_id: int, previous: StringName, current: StringName) -> void:
		if entity_id == gate_id:
			transitions.append("%s>%s" % [String(previous), String(current)]))
	assert_eq(world.get_gate_state(gate_id), &"closed")

	# 1. Enemies near a closed gate never trigger it and cannot pass.
	var enemy: SkirmishUnitEntity = world._spawn_unit(ENEMY, &"unit.militia", gate_pos + Vector3(trigger - 0.4, 0.0, 0.0))
	assert_not_null(enemy)
	if enemy == null:
		return
	_simulate(world, open_time + 0.5)
	assert_eq(world.get_gate_state(gate_id), &"closed", "enemies never trigger opening from Closed")
	assert_true(world.is_position_blocked_by_wall(gate_pos.x, gate_pos.z, 0.35), "enemy proximity does not open the gate")
	_park_units_away(world, spot)
	_simulate(world, 0.2)
	assert_eq(world.get_gate_state(gate_id), &"closed")

	# 2. Friendly approach starts a timed opening; still blocks while opening.
	var friend: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.worker", gate_pos + Vector3(trigger - 0.3, 0.0, 0.0))
	assert_not_null(friend)
	if friend == null:
		return
	world.advance(STEP)
	assert_eq(world.get_gate_state(gate_id), &"opening", "friendly in radius triggers Opening")
	assert_almost_eq(world.get_gate_progress(gate_id), 0.0, 0.05, "opening starts at progress 0")
	assert_true(world.is_position_blocked_by_wall(gate_pos.x, gate_pos.z, 0.35), "gate blocks while Opening")
	_simulate(world, open_time * 0.5)
	assert_eq(world.get_gate_state(gate_id), &"opening", "gate needs the full open duration")
	assert_greater(world.get_gate_progress(gate_id), 0.25)
	assert_true(world.is_position_blocked_by_wall(gate_pos.x, gate_pos.z, 0.35), "gate still blocks mid-opening")
	_simulate(world, open_time * 0.5 + 0.2)
	assert_eq(world.get_gate_state(gate_id), &"open", "gate opens after gate_open_seconds")
	assert_almost_eq(world.get_gate_progress(gate_id), 1.0, 0.001)
	assert_true(world.is_gate_open(gate_id))
	assert_false(world.is_position_blocked_by_wall(gate_pos.x, gate_pos.z, 0.35), "open gate lets everyone pass")

	# 3. Open stays open while the friendly remains; it does not close until clear.
	_simulate(world, 1.0)
	assert_eq(world.get_gate_state(gate_id), &"open", "friendly presence keeps the gate open")

	# 4. An enemy overlapping the open gateway keeps it open after the friend leaves.
	_park_units_away(world, spot)
	enemy.global_position = Vector3(gate_pos.x, enemy.global_position.y, gate_pos.z)
	_simulate(world, 0.6)
	assert_eq(world.get_gate_state(gate_id), &"open", "overlapping enemy keeps the gate Open")
	assert_false(world.is_position_blocked_by_wall(gate_pos.x, gate_pos.z, 0.35), "enemy passes through an Open gate")

	# 5. Clearing all units starts Closing (which blocks again) and takes close time.
	_park_units_away(world, spot)
	world.advance(STEP)
	assert_eq(world.get_gate_state(gate_id), &"closing", "clear gate starts Closing")
	assert_true(world.is_position_blocked_by_wall(gate_pos.x, gate_pos.z, 0.35), "Closing gate blocks everyone again")
	_simulate(world, close_time * 0.4)
	assert_eq(world.get_gate_state(gate_id), &"closing")
	var mid_progress: float = world.get_gate_progress(gate_id)
	assert_true(mid_progress > 0.15 and mid_progress < 0.95, "closing progress decays over gate_close_seconds")

	# 6. Re-entering during Closing reverses smoothly back to Opening.
	friend.global_position = Vector3(gate_pos.x + trigger - 0.3, friend.global_position.y, gate_pos.z)
	world.advance(STEP)
	assert_eq(world.get_gate_state(gate_id), &"opening", "approach during Closing reverses to Opening")
	assert_true(world.get_gate_progress(gate_id) >= mid_progress - 0.05, "reverse keeps opening progress instead of resetting")
	assert_true(world.get_gate_progress(gate_id) < 0.99)
	assert_true(_advance_until_state(world, gate_id, &"open", open_time + 0.5), "re-opens after reversing")
	_park_units_away(world, spot)
	world.advance(STEP)
	assert_eq(world.get_gate_state(gate_id), &"closing")
	var close_start: float = 0.0
	_simulate(world, close_time + 0.3)
	assert_eq(world.get_gate_state(gate_id), &"closed", "gate closes after gate_close_seconds clear")
	assert_almost_eq(world.get_gate_progress(gate_id), 0.0, 0.001)
	assert_true(world.is_position_blocked_by_wall(gate_pos.x, gate_pos.z, 0.35), "closed gate blocks again")
	assert_eq(
		transitions,
		["closed>opening", "opening>open", "open>closing", "closing>opening", "opening>open", "open>closing", "closing>closed"] as Array[String],
		"gate_state_changed reports every phase transition in order"
	)


func test_breached_and_destroyed_gate_keep_permanent_passage() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_imperial(world)
	var spot: Vector3 = _find_open_spot(world, &"building.wooden_wall")
	assert_true(spot.is_finite())
	if not spot.is_finite():
		return
	_park_units_away(world, spot)
	var gate: BuildingEntity = _make_gate(world, &"building.wooden_wall", spot, 0.0)
	assert_not_null(gate)
	if gate == null:
		return
	_park_units_away(world, spot)
	var gate_id: int = gate.entity_id
	var gate_pos: Vector3 = gate.global_position
	var ram: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.battering_ram", gate_pos + Vector3(0.0, 0.0, 4.0))
	assert_not_null(ram)
	if ram == null:
		return
	assert_true(world.is_position_blocked_by_wall(gate_pos.x, gate_pos.z, 0.35), "intact closed gate blocks")
	var guard: int = 0
	# Hit sized to the 1x1 tile gate HP so it crosses the 35% breach threshold
	# while still standing (the old flat 25 hit was sized for 220 HP gates).
	var breach_hit: float = gate.get_max_health() * 0.15
	while gate.is_alive() and not world.is_wall_breached(gate_id) and guard < 40:
		guard += 1
		world._apply_damage_to_entity(gate, breach_hit, ram)
	assert_true(gate.is_alive(), "gate survives at breach threshold")
	assert_true(world.is_wall_breached(gate_id), "gate is breached")
	if gate.definition == null:
		return
	assert_true(gate.definition.is_gate, "breached building is still the gate")
	assert_false(world.is_position_blocked_by_wall(gate_pos.x, gate_pos.z, 0.35), "breached gate keeps a permanent passage")
	# Friendly approach no longer needs to open the breach; state machine skips
	# breached gates and the passage stays clear.
	var friend: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.worker", gate_pos + Vector3(0.0, 0.0, 1.8))
	assert_not_null(friend)
	_simulate(world, 1.5)
	assert_false(world.is_position_blocked_by_wall(gate_pos.x, gate_pos.z, 0.35), "breached passage never closes again")
	# Destroying the breached gate removes its state and keeps the ground clear.
	world._apply_damage_to_entity(gate, gate.get_health() + 500.0, ram)
	assert_false(gate.is_alive(), "gate destroyed")
	assert_eq(world.get_gate_state(gate_id), &"", "destroyed gate state erased")
	assert_false(world.is_gate_open(gate_id))
	assert_false(world.is_position_blocked_by_wall(gate_pos.x, gate_pos.z, 0.35), "destroyed gate leaves a permanent opening")


func test_rotated_stone_gate_spawns_closed_and_opens_for_enemies() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_imperial(world)
	var spot: Vector3 = _find_open_spot(world, &"building.stone_gate")
	assert_true(spot.is_finite(), "open gate spot")
	if not spot.is_finite():
		return
	_park_units_away(world, spot)
	var yaw: float = PI * 0.25
	var gate: BuildingEntity = world._spawn_building(PLAYER, &"building.stone_gate", spot, true, yaw)
	assert_not_null(gate)
	if gate == null:
		return
	var gate_id: int = gate.entity_id
	var gate_pos: Vector3 = gate.global_position
	assert_eq(world.get_gate_state(gate_id), &"closed", "spawned gate initializes closed")
	assert_almost_eq(gate.get_yaw(), PI * 0.25, 0.001, "gate keeps rotation")
	assert_true(world.is_position_blocked_by_wall(gate_pos.x, gate_pos.z, 0.35), "closed rotated gate blocks")
	var enemy: SkirmishUnitEntity = world._spawn_unit(ENEMY, &"unit.militia", gate_pos + Vector3(0.0, 0.0, 5.0))
	assert_not_null(enemy)
	if enemy == null:
		return
	_simulate(world, 1.0)
	assert_eq(world.get_gate_state(gate_id), &"closed", "enemy alone cannot open a stone gate")
	var friend: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.militia", gate_pos + Vector3(1.9, 0.0, 0.0))
	assert_not_null(friend)
	if friend == null:
		return
	assert_true(_advance_until_state(world, gate_id, &"open", gate.definition.gate_open_seconds + 0.5), "friendly opens rotated gate")
	enemy.global_position = Vector3(gate_pos.x, enemy.global_position.y, gate_pos.z)
	world.advance(0.1)
	assert_false(world.is_position_blocked_by_wall(gate_pos.x, gate_pos.z, 0.35), "enemy can pass an open rotated gate")
	# An enemy-only overlap keeps the Open gate from closing.
	_park_units_away(world, spot, 4.0)
	enemy.global_position = Vector3(gate_pos.x, enemy.global_position.y, gate_pos.z)
	_simulate(world, 1.0)
	assert_eq(world.get_gate_state(gate_id), &"open", "enemy overlap delays closing")
	_park_units_away(world, spot)
	assert_true(_advance_until_state(world, gate_id, &"closed", gate.definition.gate_close_seconds + 0.5), "rotated gate closes when clear")
