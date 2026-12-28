extends "res://tests/framework/test_case.gd"
## Headless UI integration for the local troop transport workflow in the real
## SkirmishMatch scene: Cargo X / Y selection status, right-click boarding with
## siege rejection feedback, live capacity upgrades and right-click shore landing.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1
const TRANSPORT_ID: StringName = &"unit.transport_ship"
const REINFORCED_TECH: StringName = &"tech.reinforced_transports"


func _spawn_match() -> SkirmishMatch:
	MatchSetupState.reset()
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Variant = match_scene.get_world()
	if world != null and world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	if world != null and world.has_method("set_physics_process"):
		world.call("set_physics_process", false)
	match_scene.get_camera_rig().edge_pan_enabled = false
	await wait_physics_frames(4)
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	return match_scene


func _planar(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _find_shore_pair(world: SkirmishWorld) -> Array[Vector3]:
	var definition: MapDefinition = world.get_map_definition()
	if definition == null or definition.water_radius <= 0.0:
		return []
	var bounds: Rect2 = world.get_bounds()
	for step: int in range(64):
		var angle: float = TAU * float(step) / 64.0
		var edge: float = TerrainShape.water_edge_radius(definition, angle)
		for land_outset: float in [0.7, 1.0, 1.3, 1.6, 1.9]:
			var lx: float = definition.water_center.x + cos(angle) * (edge + land_outset)
			var lz: float = definition.water_center.y + sin(angle) * (edge + land_outset)
			if not bounds.has_point(Vector2(lx, lz)):
				continue
			if world.is_water_position(lx, lz):
				continue
			if world.is_position_blocked_by_wall(lx, lz):
				continue
			if world.is_position_blocked_by_building(lx, lz, 0.45):
				continue
			if world.is_position_blocked_by_natural_obstacle(lx, lz, 0.45):
				continue
			var land_pos := Vector3(lx, 0.0, lz)
			for ship_inset: float in [1.8, 1.4, 1.0, 0.6, 0.3]:
				var sx: float = definition.water_center.x + cos(angle) * (edge - ship_inset)
				var sz: float = definition.water_center.y + sin(angle) * (edge - ship_inset)
				if not world.is_water_position(sx, sz) or not world.is_naval_water_position(sx, sz, 0.1):
					continue
				var ship_pos := Vector3(sx, 0.0, sz)
				if _planar(ship_pos, land_pos) > 2.1:
					continue
				return [ship_pos, land_pos]
	return []


func _focus_camera(match_scene: SkirmishMatch, point: Vector3) -> void:
	match_scene.get_camera_rig().set_focus_immediate(point)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame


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
		assert_true(bool(result.get("ok", false)), "age advance: %s" % str(result))
		if not bool(result.get("ok", false)):
			return
		var remaining: float = next_age.advance_time_seconds + 0.2
		while remaining > 0.0 and not world.is_match_over():
			var slice: float = minf(0.1, remaining)
			world.advance(slice)
			remaining -= slice


func _research_reinforced(world: SkirmishWorld) -> void:
	var anchor := Vector3.ZERO
	for building: BuildingEntity in world.get_buildings(PLAYER):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			anchor = building.global_position
			break
	world._spawn_building(PLAYER, &"building.dock", anchor + Vector3(9.0, 0.0, 9.0), true)
	_force_advance_age(world, PLAYER, 2)
	world.deposit_resource(PLAYER, &"wood", 800)
	world.deposit_resource(PLAYER, &"stone", 800)
	world.deposit_resource(PLAYER, &"gold", 800)
	world.deposit_resource(PLAYER, &"food", 800)
	var definition: TechnologyDefinition = world.get_technology_definition(REINFORCED_TECH)
	assert_not_null(definition)
	if definition == null:
		return
	assert_eq(world.request_research(PLAYER, REINFORCED_TECH), {"ok": true, "reason": &"ok"})
	world.advance(definition.research_time_seconds + 0.2)


func _find_landing_click(
	match_scene: SkirmishMatch, world: SkirmishWorld, ship: SkirmishUnitEntity,
	ship_pos: Vector3, land_pos: Vector3
) -> Dictionary:
	var direction: Vector3 = land_pos - ship_pos
	direction.y = 0.0
	if direction.length() < 0.01:
		direction = Vector3(1.0, 0.0, 0.0)
	direction = direction.normalized()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var camera: Camera3D = match_scene.get_camera_rig().get_camera()
	for extra: float in [0.0, 0.25, 0.45, 0.6, -0.2]:
		var candidate: Vector3 = land_pos + direction * extra
		if world.is_water_position(candidate.x, candidate.z):
			continue
		var check: Dictionary = world.validate_ship_landing(ship.entity_id, candidate)
		if not bool(check.get("ok", false)):
			continue
		var ground_y: float = world._ground_height_at(candidate.x, candidate.z)
		var screen: Vector2 = camera.unproject_position(Vector3(candidate.x, ground_y, candidate.z))
		if controller.pick_entity(screen) == null:
			return {"position": candidate, "screen": screen}
	return {}


func test_right_click_board_siege_reject_cargo_status_upgrade_and_land() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: SkirmishWorld = match_scene.get_world() as SkirmishWorld
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var selection: SkirmishSelection = match_scene.get_selection()
	var shore: Array[Vector3] = _find_shore_pair(world)
	assert_eq(shore.size(), 2, "test map has a free lake shore pair")
	if shore.size() < 2:
		return
	var ship_pos: Vector3 = shore[0]
	var land_pos: Vector3 = shore[1]
	var ship: SkirmishUnitEntity = world._spawn_unit(PLAYER, TRANSPORT_ID, ship_pos) as SkirmishUnitEntity
	assert_not_null(ship, "transport ship spawned")
	if ship == null:
		return
	# Initial selection card shows live cargo line on a transport ship.
	selection.select_only(ship)
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	var initial_status: String = hud.get_selection_status_text()
	assert_true(initial_status.contains("Troop transport"), "transport label in status: %s" % initial_status)
	assert_true(initial_status.contains("Cargo 0 / 5"), "base cargo line 0 / 5: %s" % initial_status)
	# Spawn three land units on the adjacent shore within embark range.
	var units: Array[SkirmishUnitEntity] = []
	var unit_entity_ids: Array[int] = []
	for unit_id: StringName in [&"unit.militia", &"unit.archer", &"unit.worker"]:
		var unit: SkirmishUnitEntity = world._spawn_unit(PLAYER, unit_id, land_pos) as SkirmishUnitEntity
		assert_not_null(unit, "%s spawned" % String(unit_id))
		if unit != null:
			unit.global_position = land_pos
			units.append(unit)
			unit_entity_ids.append(unit.entity_id)
	assert_eq(units.size(), 3)
	if units.size() != 3:
		return
	# Right-click own ship with selected own land units -> all eligible board.
	selection.select_many(units, false)
	await _focus_camera(match_scene, ship.global_position)
	var ship_screen: Vector2 = controller.get_entity_screen_point(ship)
	assert_true(controller.pick_entity(ship_screen) == ship, "ship pickable under cursor")
	controller.handle_command(ship_screen)
	await get_scene_tree().process_frame
	assert_eq(world.get_ship_passenger_count(ship.entity_id), 3, "three land units boarded via right-click")
	for unit_id: int in unit_entity_ids:
		assert_null(world.get_unit_by_id(unit_id), "boarded unit leaves field")
	# Selection card now shows Cargo 3 / 5.
	selection.select_only(ship)
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	var cargo_status: String = hud.get_selection_status_text()
	assert_true(cargo_status.contains("Cargo 3 / 5"), "cargo line after boarding: %s" % cargo_status)
	# Siege weapon right-click own ship -> rejected with clear feedback.
	var catapult: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.catapult", land_pos) as SkirmishUnitEntity
	assert_not_null(catapult, "catapult spawned")
	if catapult != null:
		catapult.global_position = land_pos
		selection.select_only(catapult)
		await _focus_camera(match_scene, ship.global_position)
		var ship_screen_2: Vector2 = controller.get_entity_screen_point(ship)
		controller.handle_command(ship_screen_2)
		await get_scene_tree().process_frame
		assert_eq(world.get_ship_passenger_count(ship.entity_id), 3, "siege did not board")
		assert_not_null(world.get_unit_by_id(catapult.entity_id), "siege stays on field")
		assert_true(
			hud.get_feedback_text().contains("Siege weapons cannot board transports."),
			"siege rejection feedback: %s" % hud.get_feedback_text()
		)
		catapult.get_state().apply_damage(9999.0)
		await get_scene_tree().process_frame
	# Research Reinforced Transports -> existing ship capacity is immediately 8.
	_research_reinforced(world)
	match_scene.refresh_hud()
	selection.select_only(ship)
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	var upgraded_status: String = hud.get_selection_status_text()
	assert_true(upgraded_status.contains("Cargo 3 / 8"), "upgraded cargo line 3 / 8: %s" % upgraded_status)
	# Selected own ship + right-click valid shore -> lands next passenger.
	selection.select_only(ship)
	await _focus_camera(match_scene, ship.global_position)
	var click: Dictionary = _find_landing_click(match_scene, world, ship, ship_pos, land_pos)
	assert_false(click.is_empty(), "found a valid unoccupied shore landing click")
	if click.is_empty():
		return
	var ground_units_before: int = world.get_units(PLAYER).size()
	controller.handle_command(click["screen"] as Vector2)
	await get_scene_tree().process_frame
	assert_eq(world.get_ship_passenger_count(ship.entity_id), 2, "one passenger landed via right-click")
	assert_eq(world.get_units(PLAYER).size(), ground_units_before + 1, "landed unit joins the field")
	selection.select_only(ship)
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	var after_landing_status: String = hud.get_selection_status_text()
	assert_true(after_landing_status.contains("Cargo 2 / 8"), "cargo line after landing: %s" % after_landing_status)
