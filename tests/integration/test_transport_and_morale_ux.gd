extends "res://tests/framework/test_case.gd"
## Headless UI integration for transport hover cursor/hint + multi-select
## boarding feedback, and morale/rout selection + toast UX in the real
## SkirmishMatch scene.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1
const TRANSPORT_ID: StringName = &"unit.transport_ship"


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


func test_transport_hover_cursor_hints_and_multi_select_boarding_feedback() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: SkirmishWorld = match_scene.get_world() as SkirmishWorld
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var cursor: SkirmishCursorController = match_scene.get_cursor_controller()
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
	var units: Array[SkirmishUnitEntity] = []
	for index: int in range(6):
		var unit: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.militia", land_pos) as SkirmishUnitEntity
		assert_not_null(unit, "militia %d spawned" % index)
		if unit != null:
			unit.global_position = land_pos
			units.append(unit)
	assert_eq(units.size(), 6)
	if units.size() != 6:
		return
	# Land units hover an own ship with free slots -> embark cursor + HUD hint.
	selection.select_many(units, false)
	await _focus_camera(match_scene, ship.global_position)
	cursor.set_ui_hover_override(false)
	var ship_screen: Vector2 = controller.get_entity_screen_point(ship)
	cursor.set_mouse_position_override(ship_screen)
	cursor.update_now()
	assert_eq(cursor.get_active_cursor_id(), SkirmishCursorRules.CURSOR_EMBARK,
		"hovering own ship with land units shows embark cursor")
	assert_eq(cursor.get_context_hint(), "Right-click ship to embark")
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	assert_eq(hud.get_build_hint_text(), "Right-click ship to embark",
		"HUD status hint mirrors the embark cursor")
	assert_eq(hud.get_context_hint_text(), "Right-click ship to embark",
		"HUD context hint mirrors the embark cursor")
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	assert_true(menu.get_detail_hint_label().text.contains("Right-click ship to embark"),
		"visible command-menu detail panel shows the embark hint: %s" % menu.get_detail_hint_label().text)
	# Right-click: 5 of 6 board (base capacity 5), one left with capacity feedback.
	controller.handle_command(ship_screen)
	await get_scene_tree().process_frame
	selection.prune_invalid()
	assert_eq(world.get_ship_passenger_count(ship.entity_id), 5, "five eligible units boarded up to capacity")
	assert_true(hud.get_feedback_text().contains("Embarked 5 / 6; 1 left (capacity full)."),
		"aggregated boarding toast reports partial boarding: %s" % hud.get_feedback_text())
	var leftover: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in units:
		if unit != null and is_instance_valid(unit) and unit.is_alive():
			leftover.append(unit)
	assert_eq(leftover.size(), 1, "exactly one selected unit stayed on the field")
	if leftover.size() == 1:
		leftover[0].global_position = land_pos
		world.snap_unit_to_ground(leftover[0])
		selection.select_only(leftover[0])
		await _focus_camera(match_scene, ship.global_position)
		ship_screen = controller.get_entity_screen_point(ship)
		cursor.set_mouse_position_override(ship_screen)
		cursor.update_now()
		assert_eq(cursor.get_active_cursor_id(), SkirmishCursorRules.CURSOR_INVALID,
			"full ship shows not-allowed cursor")
		assert_eq(cursor.get_context_hint(), "Ship is full — no free transport slots")
		match_scene.refresh_hud()
		await get_scene_tree().process_frame
		assert_eq(hud.get_build_hint_text(), "Ship is full — no free transport slots")
		assert_eq(hud.get_context_hint_text(), "Ship is full — no free transport slots")
		assert_true(str(hud.get_command_menu().get_tile_data("context_hint").get("text", "")).contains("Ship is full"),
			"visible selection card row shows the full-ship reason")
		controller.handle_command(ship_screen)
		await get_scene_tree().process_frame
		assert_eq(world.get_ship_passenger_count(ship.entity_id), 5, "full ship rejects further boarding")
		assert_true(hud.get_feedback_text().contains("Ship is full (5 / 5); no unit embarked."),
			"full-ship toast is specific: %s" % hud.get_feedback_text())
	# Move the leftover unit away from the landing patch so it does not block
	# the shore click, then verify the loaded-ship landing cursor + hint.
	if leftover.size() == 1 and is_instance_valid(leftover[0]):
		leftover[0].global_position = land_pos + Vector3(4.5, 0.0, 4.5)
		world.snap_unit_to_ground(leftover[0])
	selection.select_only(ship)
	await _focus_camera(match_scene, ship.global_position)
	var click: Dictionary = _find_landing_click(match_scene, world, ship, ship_pos, land_pos)
	assert_false(click.is_empty(), "valid landing click point found")
	if click.is_empty():
		return
	var landing_screen: Vector2 = click.get("screen", Vector2.ZERO) as Vector2
	cursor.set_mouse_position_override(landing_screen)
	cursor.update_now()
	assert_eq(cursor.get_active_cursor_id(), SkirmishCursorRules.CURSOR_LAND,
		"loaded ship hovering valid shore shows landing cursor")
	assert_eq(cursor.get_context_hint(), "Right-click shore, Dock or ford to land")
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	assert_true(hud.get_build_hint_text().contains("Right-click shore, Dock or ford to land"),
		"HUD status hint mirrors the landing cursor")
	assert_true(str(hud.get_command_menu().get_tile_data("context_hint").get("text", "")).contains("Right-click shore, Dock or ford to land"),
		"visible selection card row shows the landing hint")
	controller.handle_command(landing_screen)
	await get_scene_tree().process_frame
	assert_eq(world.get_ship_passenger_count(ship.entity_id), 4, "one passenger landed")
	assert_true(hud.get_feedback_text().contains("Landed 1 passenger from Troop Transport (Cargo 4 / 5)."),
		"landing toast reports cargo after unload: %s" % hud.get_feedback_text())
	cursor.set_mouse_position_override(null)


func _find_far_dry_landing_point(world: SkirmishWorld, ship: SkirmishUnitEntity) -> Dictionary:
	var ship_pos: Vector3 = ship.global_position
	var bounds: Rect2 = world.get_bounds().grow(-1.0)
	for ring: float in [3.4, 3.8, 4.2, 4.8, 5.5]:
		for step: int in range(32):
			var angle: float = TAU * float(step) / 32.0
			var x: float = ship_pos.x + cos(angle) * ring
			var z: float = ship_pos.z + sin(angle) * ring
			if not bounds.has_point(Vector2(x, z)) or world.is_water_position(x, z):
				continue
			var candidate := Vector3(x, world._ground_height_at(x, z), z)
			var check: Dictionary = world.validate_ship_landing(ship.entity_id, candidate)
			if bool(check.get("ok", false)) or check.get("reason") != &"too_far":
				continue
			return {"position": candidate, "reason": check.get("reason")}
	return {}


func _find_other_shore_pair(world: SkirmishWorld, avoid: Vector3) -> Array[Vector3]:
	var definition: MapDefinition = world.get_map_definition()
	if definition == null or definition.water_radius <= 0.0:
		return []
	var bounds: Rect2 = world.get_bounds()
	for step: int in range(64):
		var angle: float = TAU * float(step) / 64.0
		var edge: float = TerrainShape.water_edge_radius(definition, angle)
		var sx: float = definition.water_center.x + cos(angle) * (edge - 1.3)
		var sz: float = definition.water_center.y + sin(angle) * (edge - 1.3)
		var lx: float = definition.water_center.x + cos(angle) * (edge + 1.4)
		var lz: float = definition.water_center.y + sin(angle) * (edge + 1.4)
		if not bounds.has_point(Vector2(lx, lz)):
			continue
		if world.is_water_position(lx, lz) or not world.is_naval_water_position(sx, sz, 0.1):
			continue
		var ship_pos := Vector3(sx, 0.0, sz)
		var land_pos := Vector3(lx, 0.0, lz)
		if _planar(ship_pos, avoid) < 4.5 or _planar(land_pos, avoid) < 4.5:
			continue
		if world.is_position_blocked_by_wall(lx, lz) or world.is_position_blocked_by_natural_obstacle(lx, lz, 0.45):
			continue
		return [ship_pos, land_pos]
	return []


func test_transport_mixed_selection_blocked_landing_and_multi_ship_landing() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: SkirmishWorld = match_scene.get_world() as SkirmishWorld
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var cursor: SkirmishCursorController = match_scene.get_cursor_controller()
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
	# Mixed selection card shows ship cargo + boarding hint instead of the
	# misleading land-only "move all" instruction.
	var units: Array[SkirmishUnitEntity] = []
	for index: int in range(2):
		var unit: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.militia", land_pos) as SkirmishUnitEntity
		if unit != null:
			unit.global_position = land_pos
			units.append(unit)
	assert_eq(units.size(), 2)
	if units.size() != 2:
		return
	selection.select_many([ship, units[0], units[1]], false)
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	var mixed_status: String = hud.get_selection_status_text()
	assert_true(mixed_status.contains("Cargo 0 / 5"), "mixed card shows ship cargo: %s" % mixed_status)
	assert_true(mixed_status.contains("Right-click own ship to embark land units"),
		"mixed card shows boarding hint: %s" % mixed_status)
	assert_false(mixed_status.contains("Right-click ground to move all"),
		"ships never show the land-only move-all hint: %s" % mixed_status)
	assert_eq(
		mixed_status.split("\n")[0],
		"Cargo 0 / 5  ·  Right-click own ship to embark land units",
		"visible first status line shows cargo + embark guidance"
	)
	# Right-clicking the selected own ship boards the selected land units.
	await _focus_camera(match_scene, ship.global_position)
	var ship_screen: Vector2 = controller.get_entity_screen_point(ship)
	cursor.set_mouse_position_override(ship_screen)
	cursor.update_now()
	assert_eq(cursor.get_active_cursor_id(), SkirmishCursorRules.CURSOR_EMBARK,
		"mixed selection hovering own ship shows embark cursor")
	controller.handle_command(ship_screen)
	await get_scene_tree().process_frame
	selection.prune_invalid()
	assert_eq(world.get_ship_passenger_count(ship.entity_id), 2,
		"right-click selected transport boards the land units in a mixed selection")
	assert_true(str(hud.get_feedback_text()).contains("Embarked 2 / 2"), "boarding toast shown")
	# Blocked dry landing: hovering shows the no-land-spot hint and clicking
	# reports a specific failure without falling through to a land move.
	selection.select_only(ship)
	await _focus_camera(match_scene, ship.global_position)
	var far_target: Dictionary = _find_far_dry_landing_point(world, ship)
	assert_false(far_target.is_empty(), "found a far dry landing target")
	if far_target.is_empty():
		return
	var far_pos: Vector3 = far_target["position"] as Vector3
	var camera: Camera3D = match_scene.get_camera_rig().get_camera()
	var far_screen: Vector2 = camera.unproject_position(far_pos)
	assert_true(controller.pick_entity(far_screen) == null, "far landing point is empty ground")
	if controller.pick_entity(far_screen) != null:
		return
	cursor.set_mouse_position_override(far_screen)
	cursor.update_now()
	assert_eq(cursor.get_active_cursor_id(), SkirmishCursorRules.CURSOR_DEFAULT,
		"blocked dry landing stays on the default cursor")
	assert_eq(cursor.get_context_hint(), SkirmishCursorRules.HINT_NO_LANDING,
		"blocked dry landing shows the no-land-spot hint")
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	assert_eq(hud.get_build_hint_text(), SkirmishCursorRules.HINT_NO_LANDING,
		"HUD status hint mirrors the no-land-spot hint")
	assert_true(str(hud.get_command_menu().get_tile_data("context_hint").get("text", "")).contains("No land spot"),
		"selection card row shows the no-land-spot reason")
	var ship_before: Vector3 = ship.global_position
	controller.handle_command(far_screen)
	await get_scene_tree().process_frame
	assert_true(str(hud.get_feedback_text()).contains("No land spot within 2.6 m"),
		"blocked landing click explains there is no land spot: %s" % hud.get_feedback_text())
	assert_eq(world.get_ship_passenger_count(ship.entity_id), 2, "blocked landing keeps cargo")
	assert_less_equal(_planar(ship.global_position, ship_before), 0.01,
		"blocked landing click never falls through to a ship move")
	# Multi-ship selection: a valid shore for any loaded selected ship shows the
	# landing cursor and lands from that ship even when another loaded ship is
	# far from the target.
	var other_shore: Array[Vector3] = _find_other_shore_pair(world, land_pos)
	assert_eq(other_shore.size(), 2, "found a second lake shore pair")
	if other_shore.size() < 2:
		return
	var far_ship: SkirmishUnitEntity = world._spawn_unit(PLAYER, TRANSPORT_ID, other_shore[0]) as SkirmishUnitEntity
	assert_not_null(far_ship, "far transport spawned")
	if far_ship == null:
		return
	var far_passenger: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.militia", other_shore[1]) as SkirmishUnitEntity
	assert_not_null(far_passenger, "far passenger spawned")
	if far_passenger == null:
		return
	far_passenger.global_position = other_shore[1]
	assert_true(world.request_embark_unit(PLAYER, far_ship.entity_id, far_passenger.entity_id),
		"far ship loaded with one passenger")
	assert_eq(world.get_ship_passenger_count(far_ship.entity_id), 1)
	selection.select_many([far_ship, ship], false)
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	var multi_status: String = hud.get_selection_status_text()
	assert_true(
		multi_status.split("\n")[0].contains("Cargo 3 / 10 across 2 ships"),
		"multi-ship visible status line sums cargo: %s" % multi_status
	)
	assert_true(
		multi_status.split("\n")[0].contains("Right-click shore to land"),
		"multi-ship visible status line shows landing guidance: %s" % multi_status
	)
	await _focus_camera(match_scene, ship.global_position)
	var click: Dictionary = _find_landing_click(match_scene, world, ship, ship_pos, land_pos)
	assert_false(click.is_empty(), "valid landing click for the near selected ship")
	if click.is_empty():
		return
	var landing_screen: Vector2 = click.get("screen", Vector2.ZERO) as Vector2
	cursor.set_mouse_position_override(landing_screen)
	cursor.update_now()
	assert_eq(cursor.get_active_cursor_id(), SkirmishCursorRules.CURSOR_LAND,
		"multi-ship selection shows landing cursor when any loaded ship can land")
	assert_eq(cursor.get_context_hint(), SkirmishCursorRules.HINT_LAND,
		"multi-ship landing hint matches the valid shore")
	controller.handle_command(landing_screen)
	await get_scene_tree().process_frame
	assert_eq(world.get_ship_passenger_count(ship.entity_id), 1,
		"near selected ship landed one passenger")
	assert_eq(world.get_ship_passenger_count(far_ship.entity_id), 1,
		"far selected ship was out of range and kept its passenger")
	cursor.set_mouse_position_override(null)


func test_morale_status_toasts_and_stance_hotkey_fallback() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: SkirmishWorld = match_scene.get_world() as SkirmishWorld
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var selection: SkirmishSelection = match_scene.get_selection()
	world.set_match_options({"combat_morale_enabled": true})
	var anchor: Vector3 = Vector3.ZERO
	for building: BuildingEntity in world.get_buildings(PLAYER):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			anchor = building.global_position
			break
	var fighter: SkirmishUnitEntity = world._spawn_unit(
		PLAYER, &"unit.militia", anchor + Vector3(4.5, 0.0, 0.0)
	) as SkirmishUnitEntity
	assert_not_null(fighter, "militia spawned under morale")
	if fighter == null:
		return
	assert_true(bool(world.is_combat_morale_enabled()), "morale enabled for the match")
	# Shaken line appears on the selection card.
	world.call("_apply_morale_delta_and_emit", fighter.entity_id, -35.0, &"test")
	selection.select_only(fighter)
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	var shaken_status: String = hud.get_selection_status_text()
	assert_true(shaken_status.contains("Shaken"), "selection card shows shaken state: %s" % shaken_status)
	assert_true(shaken_status.contains("Morale 35 / 100"), "selection card shows exact morale value")
	# Routing emits a feedback toast and a Routed indicator.
	world.call("_apply_morale_delta_and_emit", fighter.entity_id, -30.0, &"test")
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	assert_true(hud.get_feedback_text().contains("routed — falling back to recover!"),
		"rout toast informs the player: %s" % hud.get_feedback_text())
	var routed_status: String = hud.get_selection_status_text()
	assert_true(routed_status.contains("Routed — recovering"), "selection card shows routed state: %s" % routed_status)
	assert_true(routed_status.contains("cannot attack"), "routed penalty is explained")
	var morale_row: Button = hud.get_command_menu().get_tile_button("info:0")
	var morale_label: Label = morale_row.get_node_or_null(^"RowBox/RowLabel") as Label if morale_row != null else null
	assert_true(morale_label != null and morale_label.text.contains("Routed — recovering"),
		"rendered selection card list row refreshes live from Shaken to Routed")
	# A second shaken unit contributes to the multi-selection morale summary.
	var second: SkirmishUnitEntity = world._spawn_unit(
		PLAYER, &"unit.militia", anchor + Vector3(5.0, 0.0, 0.6)
	) as SkirmishUnitEntity
	assert_not_null(second)
	if second != null:
		world.call("_apply_morale_delta_and_emit", second.entity_id, -35.0, &"test")
		selection.select_many([fighter, second], false)
		match_scene.refresh_hud()
		await get_scene_tree().process_frame
		var multi_status: String = hud.get_selection_status_text()
		assert_true(multi_status.contains("1 routed — recovering  ·  1 shaken"),
			"multi-selection card summarizes morale states: %s" % multi_status)
	# Recovery clears the routed line and shows recovery toast.
	world.call("_apply_morale_delta_and_emit", fighter.entity_id, 45.0, &"test")
	selection.select_only(fighter)
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	assert_true(hud.get_feedback_text().contains("recovered from rout."),
		"recovery toast shown: %s" % hud.get_feedback_text())
	var steady_status: String = hud.get_selection_status_text()
	assert_true(steady_status.contains("Steady"), "selection card returns to steady: %s" % steady_status)
	# Stance hotkey stays honest when the world has no stance API: clear error,
	# and no stance tiles are fabricated in the Orders UI.
	var cycled: bool = controller.handle_cycle_stance()
	assert_false(cycled, "V reports unavailable without world stance API")
	assert_true(hud.get_feedback_text().contains("Stances are not available in this match."),
		"stance fallback feedback is explicit: %s" % hud.get_feedback_text())
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	assert_false(menu.get_tab_ids().has(&"orders"), "no fake Orders stance tab without stance world API")
