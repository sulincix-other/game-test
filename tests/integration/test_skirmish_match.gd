extends "res://tests/framework/test_case.gd"
## Headless integration tests for the Skirmish vs AI presentation slice:
## scene wiring, HUD, geometric picking, contextual orders, build placement,
## training UI, result overlay and restart wiring.
##
## Backend objects are accessed with dynamic calls (untyped locals) because the
## presentation layer codes against the Skirmish contract, not concrete classes.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1
const ENEMY: int = 2

const NON_BUILDABLE_IDS: Array[StringName] = [
	&"building.guard_tower",
	&"building.ballista_tower",
	&"building.grand_bastion",
]


func _spawn_match() -> SkirmishMatch:
	MatchSetupState.reset()
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Variant = match_scene.get_world()
	if world != null and world.has_method("set_match_options"):
		world.call("set_match_options", {"fog_of_war_enabled": false})
	if world != null and world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	if world != null and world.has_method("set_physics_process"):
		world.call("set_physics_process", false)
	await wait_physics_frames(4)
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	return match_scene


func _workers(world: Variant, player_id: int = PLAYER) -> Array:
	var result: Array = []
	for unit: Variant in world.call("get_units", player_id):
		if bool(unit.call("is_worker")):
			result.append(unit)
	return result


func _militia(world: Variant, player_id: int = PLAYER) -> Variant:
	for unit: Variant in world.call("get_units", player_id):
		if not bool(unit.call("is_worker")):
			return unit
	return null


func _assert_resources(world: Variant, wood: int, stone: int, gold: int, label: String = "") -> void:
	var actual: Dictionary = world.call("get_player_resources", PLAYER) as Dictionary
	var suffix: String = " (%s)" % label if label != "" else ""
	assert_eq(int(actual.get("wood", -1)), wood, "wood mismatch%s" % suffix)
	assert_eq(int(actual.get("stone", -1)), stone, "stone mismatch%s" % suffix)
	assert_eq(int(actual.get("gold", -1)), gold, "gold mismatch%s" % suffix)


func _train_ids_for(world: Variant, building_id: StringName) -> Array[StringName]:
	var ids: Array[StringName] = []
	var definition: Variant = world.call("get_building_definition", building_id)
	if definition != null:
		for unit_id: Variant in definition.get("trains"):
			ids.append(StringName(str(unit_id)))
	return ids


func _town_center(world: Variant, player_id: int) -> Variant:
	for building: Variant in world.call("get_buildings", player_id):
		var definition: Variant = building.get("definition")
		if definition != null and StringName(str(definition.get("building_id"))) == &"building.town_center":
			return building
	return null


func _unit_cost(world: Variant, unit_id: StringName) -> Dictionary:
	if world.has_method("get_unit_cost"):
		var resolved: Variant = world.call("get_unit_cost", PLAYER, unit_id)
		if resolved is Dictionary and not (resolved as Dictionary).is_empty():
			var cost: Dictionary = resolved as Dictionary
			return {
				&"wood": int(cost.get("wood", 0)),
				&"stone": int(cost.get("stone", 0)),
				&"gold": int(cost.get("gold", 0)),
				&"food": int(cost.get("food", 0)),
			}
	var definition: Variant = world.call("get_unit_definition", unit_id)
	if definition == null:
		return {}
	return {
		&"wood": int(definition.get("wood_cost")),
		&"stone": int(definition.get("stone_cost")),
		&"gold": int(definition.get("gold_cost")),
		&"food": int(definition.get("food_cost")),
	}


func _train_button_text(world: Variant, unit_id: StringName) -> String:
	var definition: Variant = world.call("get_unit_definition", unit_id)
	if definition == null:
		return ""
	return SkirmishHudFormat.format_train_button_text(
		str(definition.get("display_name")), _unit_cost(world, unit_id)
	)


func _drill_button_text(world: Variant, unit_id: StringName, building_name: String) -> String:
	var definition: Variant = world.call("get_unit_definition", unit_id)
	if definition == null:
		return ""
	var drill_cost: Dictionary = world.call("get_drill_cost", unit_id) as Dictionary
	return SkirmishHudFormat.format_drill_button_text(
		str(definition.get("display_name")), building_name, drill_cost
	)


func _building_cost(world: Variant, building_id: StringName) -> Dictionary:
	var definition: Variant = world.call("get_building_definition", building_id)
	if definition == null:
		return {}
	return {
		&"wood": int(definition.get("wood_cost")),
		&"stone": int(definition.get("stone_cost")),
		&"gold": int(definition.get("gold_cost")),
		&"food": int(definition.get("food_cost")),
	}


func _assert_tile_dimensions(button: Button, label: String) -> void:
	assert_not_null(button, "%s tile exists" % label)
	if button == null:
		return
	var min_width: float = SkirmishCommandMenuTiles.MIN_TILE_WIDTH
	var max_width: float = SkirmishCommandMenuTiles.MAX_TILE_WIDTH
	var height: float = SkirmishCommandMenuTiles.TILE_HEIGHT
	assert_true(
		button.size.x >= min_width - 0.5 and button.size.x <= max_width + 0.5,
		"%s tile width %.1f is inside %.0f-%.0f" % [label, button.size.x, min_width, max_width]
	)
	assert_almost_eq(button.size.y, height, 0.5, "%s tile height is %.0f" % [label, height])


func _column_icon(hud: SkirmishHud, kind: StringName) -> TextureRect:
	if kind == &"population":
		return hud.get_node_or_null(^"%ColumnPopulationIcon") as TextureRect
	var row: Control = hud.get_resource_row(kind)
	if row == null:
		return null
	return row.find_child("*Icon", true, false) as TextureRect


func _nearest_resource_node(world: Variant, from: Vector3) -> Variant:
	var best: Variant = null
	var best_distance: float = INF
	for node: Variant in world.call("get_resource_nodes"):
		var distance: float = node.global_position.distance_squared_to(from)
		if distance < best_distance:
			best = node
			best_distance = distance
	return best


## Points the camera at `world_point`, waits one frame for transforms to settle,
## and verifies the entity can be geometrically picked at its screen point.
func _focus_and_pick(match_scene: SkirmishMatch, entity: Variant) -> Vector2:
	match_scene.get_camera_rig().set_focus_immediate(entity.global_position)
	await get_scene_tree().process_frame
	return match_scene.get_input_controller().get_entity_screen_point(entity)


func _find_empty_ground_screen(match_scene: SkirmishMatch) -> Vector2:
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var camera: Camera3D = match_scene.get_camera_rig().get_camera()
	for gx: int in range(560, 1040, 24):
		for gy: int in range(300, 620, 24):
			var point := Vector2(float(gx), float(gy))
			if not camera.is_position_behind(match_scene.get_map().get_spawn_position()):
				if controller.pick_entity(point) == null:
					var ground: WorldPicker.GroundPickResult = match_scene.get_world_picker().pick_ground(point)
					if ground != null and ground.has_hit:
						return point
	return Vector2(-1.0, -1.0)


## Finds a free, affordable placement screen point using the same preview path
## the player uses (geometric entity avoidance + placer validation).
func _find_valid_placement_screen(match_scene: SkirmishMatch, building_id: StringName) -> Vector2:
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var placer: SkirmishBuildPlacer = match_scene.get_build_placer()
	for gx: int in range(500, 1100, 10):
		for gy: int in range(280, 680, 10):
			var point := Vector2(float(gx), float(gy))
			if controller.pick_entity(point) != null:
				continue
			var preview: Dictionary = placer.update_preview(point)
			if bool(preview.get("ok", false)):
				return point
	return Vector2(-1.0, -1.0)


func _advance_until(world: Variant, condition: Callable, max_seconds: float, step: float = 0.1) -> float:
	var elapsed: float = 0.0
	while not bool(condition.call()) and elapsed < max_seconds:
		world.call("advance", step)
		elapsed += step
	return elapsed if bool(condition.call()) else -1.0


func _find_descendant(root: Node, node_name: String) -> Node:
	if root == null:
		return null
	for child: Node in root.get_children():
		if child.name == node_name:
			return child
		var nested: Node = _find_descendant(child, node_name)
		if nested != null:
			return nested
	return null


func test_scene_wires_camera_world_hud_and_initial_state() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	if match_scene == null:
		return
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	assert_not_null(world, "match must create SkirmishWorld")
	assert_not_null(hud, "match must contain SkirmishHud")
	assert_not_null(controller, "match must create SkirmishInputController")
	assert_not_null(match_scene.get_camera_rig(), "match must contain CameraRig")
	assert_not_null(match_scene.get_world_picker(), "match must contain WorldPicker")
	assert_not_null(match_scene.get_map(), "match must contain TestValley")
	assert_not_null(match_scene.get_selection(), "match must create a selection controller")
	assert_not_null(match_scene.get_build_placer(), "match must create a build placer")
	assert_true(match_scene.is_backend_ready(), "backend should be ready")
	var animations: SkirmishAnimationController = match_scene.get_animation_controller()
	assert_not_null(animations, "match must expose the procedural animation controller")
	if animations != null:
		assert_greater(float(animations.get_tracked_count()), 0.0, "animation controller tracks spawned entities")
	assert_eq(
		match_scene.find_children("SkirmishAnimations", "", true, false).size(), 1,
		"exactly one animation controller is created"
	)
	var vfx: BattlefieldVfxController = match_scene.get_vfx_controller()
	assert_not_null(vfx, "match must expose the battlefield VFX controller")
	if vfx != null:
		assert_true(match_scene.get_node_or_null(^"BattlefieldVfx") == vfx, "VFX controller is a match child")
		assert_eq(
			match_scene.find_children("BattlefieldVfx", "", true, false).size(), 1,
			"exactly one battlefield VFX controller is created"
		)
		assert_true(vfx.get_world() == world, "VFX controller is bound to the match world")
		assert_true(vfx.is_auto_processing(), "VFX controller auto-advances during live matches")
		assert_greater(float(vfx.get_tracked_count()), 0.0, "VFX controller tracks spawned entities")
	assert_true(match_scene.is_hud_visible(), "HUD starts visible")
	assert_true(hud.is_hud_visible(), "HUD API reports visible")
	assert_false(hud.is_command_menu_visible(), "empty selection hides the CommandMenu at start")
	assert_false(hud.get_hud_hidden_hint().visible, "restore hint hidden at start")
	assert_true(match_scene.get_node_or_null(^"SkirmishWorld") == world, "SkirmishWorld node must be wired")
	assert_true(match_scene.get_node_or_null(^"SkirmishHud") == hud, "SkirmishHud must be a scene child")
	assert_not_null(match_scene.get_node_or_null(^"TestValley"), "map node must exist")
	assert_not_null(match_scene.get_node_or_null(^"CameraRig/Camera3D"), "camera must exist under rig")
	assert_not_null(match_scene.get_node_or_null(^"WorldPicker"), "picker node must exist")
	assert_not_null(match_scene.get_node_or_null(^"%SkirmishHud"), "HUD must use a unique scene name")

	assert_eq(hud.get_map_name(), "Test Valley #317 | Aurelith Compact vs Ironvale Clans | Skirmish")
	assert_eq(hud.get_resource_text(), "Wood 200    Stone 100    Gold 100    Food 100")
	assert_eq(hud.get_population_text(), "Population 3 / 15")
	assert_true(hud.get_selection_text().begins_with("No selection"), "selection card starts empty")
	assert_eq(hud.get_feedback_text(), "")
	assert_false(hud.is_result_visible(), "result overlay starts hidden")
	assert_false(match_scene.is_match_over(), "match starts live")
	assert_false(match_scene.get_build_placer().is_active(), "build mode starts inactive")
	assert_true(controller.are_commands_enabled(), "input starts enabled")
	assert_true(match_scene.get_selection().is_empty(), "selection starts empty")

	var spawn: Vector3 = match_scene.get_map().get_spawn_position()
	var focus: Vector3 = match_scene.get_camera_rig().get_focus_point()
	assert_almost_eq(focus.x, spawn.x, 0.25, "camera starts near the player camp")
	assert_almost_eq(focus.z, spawn.z, 0.25, "camera starts near the player camp")

	# Worker context exposes the nation-filtered build roster across two pages.
	var workers: Array = _workers(world)
	assert_not_null(_town_center(world, PLAYER), "player starts with a Town Center")
	match_scene.get_selection().select_only(workers[0])
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	assert_true(hud.is_command_menu_visible(), "selecting an own Worker opens the CommandMenu")
	assert_eq(menu.get_context(), &"worker", "own Worker opens worker context")
	var build_ids: Array[StringName] = hud.get_build_button_ids()
	var expected_build_ids: Array = world.call("get_buildable_building_ids_for_player", PLAYER) as Array
	assert_greater(float(expected_build_ids.size()), 0.0, "world exposes player buildable building ids")
	assert_eq(build_ids.size(), expected_build_ids.size(), "build page exposes every player-buildable building")
	for index: int in range(expected_build_ids.size()):
		var building_id: StringName = StringName(str(expected_build_ids[index]))
		assert_eq(build_ids[index], building_id, "build tile order follows the world player helper")
	for excluded: StringName in NON_BUILDABLE_IDS:
		assert_false(build_ids.has(excluded), "non-buildable %s must not appear in build tiles" % excluded)
	assert_false(build_ids.has(&"building.forgehold"), "foreign nation-unique must not appear")
	var seen_build_buttons: int = 0
	for page_index: int in range(menu.get_page_count()):
		menu.turn_page(page_index - menu.get_page())
		for tile_id: String in menu.get_tile_ids():
			assert_not_null(hud.get_build_button(StringName(tile_id)), "missing build button for %s" % tile_id)
			seen_build_buttons += 1
	menu.turn_page(-menu.get_page())
	assert_eq(seen_build_buttons, expected_build_ids.size(), "paged tiles cover the whole build roster")
	var barracks_cost: Dictionary = _building_cost(world, &"building.barracks")
	var campfire_cost: Dictionary = _building_cost(world, &"building.campfire")
	assert_true(hud.get_build_button_text(&"building.barracks").contains("Barracks"))
	assert_true(hud.get_build_button_text(&"building.barracks").contains(SkirmishHudFormat.format_compact_cost(barracks_cost)))
	assert_true(hud.get_build_button_text(&"building.campfire").contains("Campfire"))
	assert_true(hud.get_build_button_text(&"building.campfire").contains(SkirmishHudFormat.format_compact_cost(campfire_cost)))
	var cost: Dictionary = hud.get_building_cost(&"building.barracks")
	assert_eq(int(cost.get("wood", cost.get(&"wood", 0))), int(barracks_cost[&"wood"]))
	assert_eq(int(cost.get("stone", cost.get(&"stone", 0))), int(barracks_cost[&"stone"]))
	assert_true(not menu.get_detail_hint_label().text.strip_edges().is_empty(), "build page carries a short hint line")


func test_geometric_picking_selection_rings_shift_toggle_and_inspection() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var selection: SkirmishSelection = match_scene.get_selection()
	var workers: Array = _workers(world)
	assert_eq(workers.size(), 2, "player starts with two Workers")
	if workers.size() < 2:
		return
	var worker_a: Variant = workers[0]
	var worker_b: Variant = workers[1]
	var camp: Variant = _town_center(world, PLAYER)

	# Own Town Center is pickable from its projected screen point.
	var camp_screen: Vector2 = controller.get_entity_screen_point(camp)
	assert_true(controller.pick_entity(camp_screen) == camp, "own Town Center must be pickable")
	assert_true(controller.pick_entity(Vector2(-500.0, -500.0)) == null, "empty screen space picks nothing")

	# Left click selects a Worker and toggles its ring + HUD selection card.
	var worker_screen: Vector2 = controller.get_entity_screen_point(worker_a)
	assert_true(controller.pick_entity(worker_screen) == worker_a, "Worker must be pickable")
	controller.handle_select(worker_screen)
	assert_true(selection.get_primary() == worker_a, "clicking a Worker selects it")
	assert_true(bool(worker_a.call("is_selected")), "entity highlight flag must be set")
	var ring_a: Node3D = _find_descendant(worker_a, "SelectionIndicator") as Node3D
	if ring_a != null:
		assert_true(ring_a.visible, "selection ring should be visible for selected Worker")
	var selection_text: String = hud.get_selection_text()
	assert_true(selection_text.contains("Worker"), "selection card names the Worker")
	assert_true(selection_text.contains("HP 45 / 45"), "selection card shows health")
	assert_true(selection_text.contains("Idle"), "selection card shows worker task")

	# Shift+click adds/removes own units.
	controller.handle_select(controller.get_entity_screen_point(worker_b), true)
	assert_eq(selection.get_count(), 2, "Shift+click adds a second own unit")
	assert_true(bool(worker_b.call("is_selected")), "second Worker highlighted")
	assert_true(hud.get_selection_text().contains("×2"), "selection card shows group count")
	controller.handle_select(controller.get_entity_screen_point(worker_b), true)
	assert_eq(selection.get_count(), 1, "Shift+click again removes the unit")
	assert_false(bool(worker_b.call("is_selected")), "removed Worker ring turns off")

	# Clicking the Town Center switches selection; previous ring clears.
	controller.handle_select(controller.get_entity_screen_point(camp))
	assert_true(selection.get_primary() == camp, "clicking the Town Center selects it")
	assert_false(bool(worker_a.call("is_selected")), "previous selection highlight cleared")
	if ring_a != null:
		assert_false(ring_a.visible, "previous selection ring hidden")
	var camp_text: String = hud.get_selection_text()
	assert_true(camp_text.contains("Town Center"))
	assert_true(camp_text.contains("Operational"))
	assert_true(camp_text.contains("Trains: Worker"))
	assert_true(hud.is_train_panel_visible(), "constructed Town Center shows the train panel")
	var expected_train_ids: Array[StringName] = [&"unit.worker"]
	assert_eq(hud.get_train_button_ids(), expected_train_ids)
	assert_eq(hud.get_train_button_text(&"unit.worker"), _train_button_text(world, &"unit.worker"))

	# Resource node inspection: neutral label, remaining amount, no train panel.
	var node: Variant = _nearest_resource_node(world, worker_a.global_position)
	var node_screen: Vector2 = await _focus_and_pick(match_scene, node)
	assert_true(controller.pick_entity(node_screen) == node, "resource node must be pickable")
	controller.handle_select(node_screen)
	assert_true(selection.get_primary() == node, "resource node can be inspected")
	assert_eq(hud.get_command_menu().get_header_kicker_label().text, "Resource Node", "node card marks it as a resource")
	assert_true(hud.get_selection_text().contains("remaining"), "node card shows remaining amount")
	assert_false(hud.is_train_panel_visible(), "resource node hides the train panel")

	# Enemy Town Center inspection: enemy label, no commands/training.
	var enemy_camp: Variant = _town_center(world, ENEMY)
	var enemy_screen: Vector2 = await _focus_and_pick(match_scene, enemy_camp)
	assert_true(controller.pick_entity(enemy_screen) == enemy_camp, "enemy Town Center must be pickable")
	controller.handle_select(enemy_screen)
	assert_true(selection.get_primary() == enemy_camp, "enemy building can be inspected")
	assert_eq(hud.get_command_menu().get_header_kicker_label().text, "Enemy Building", "enemy entity card says Enemy Building")
	assert_false(hud.is_train_panel_visible(), "enemy building does not show train options")

	# Empty ground click clears the selection.
	match_scene.get_camera_rig().set_focus_immediate(match_scene.get_map().get_spawn_position())
	await get_scene_tree().process_frame
	var empty_screen: Vector2 = _find_empty_ground_screen(match_scene)
	assert_true(empty_screen.x >= 0.0, "test needs an empty ground point")
	controller.handle_select(empty_screen)
	assert_true(selection.is_empty(), "empty ground clears the selection")
	assert_true(hud.get_selection_text().begins_with("No selection"))


func test_contextual_right_click_gather_attack_move_stop_and_rejections() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var selection: SkirmishSelection = match_scene.get_selection()
	var worker: Variant = _workers(world)[0]
	var militia: Variant = _militia(world)

	# Own Worker + resource node -> request_gather accepted.
	controller.handle_select(controller.get_entity_screen_point(worker))
	var node: Variant = _nearest_resource_node(world, worker.global_position)
	var node_screen: Vector2 = await _focus_and_pick(match_scene, node)
	assert_true(controller.pick_entity(node_screen) == node, "resource node pickable for commands")
	# Live sheep are carried on plain right-click; Ctrl+right-click butchers.
	var live_sheep_target: bool = (
		StringName(node.call("get_resource_kind")) == &"sheep"
		and bool(node.call("is_live_animal"))
	)
	if live_sheep_target and InputMap.has_action("force_gather"):
		Input.action_press("force_gather")
	controller.handle_command(node_screen)
	if live_sheep_target and InputMap.has_action("force_gather"):
		Input.action_release("force_gather")
	assert_eq(worker.call("get_worker_task"), &"gather", "Worker should switch to gathering")
	assert_eq(int(worker.call("get_task_target_id")), int(node.get("entity_id")))
	assert_true(hud.get_feedback_text().contains("gather"), "gather order shows feedback")
	assert_false(hud.is_feedback_error(), "accepted gather is not an error toast")

	# X stops own selected units.
	controller.handle_stop()
	assert_eq(worker.call("get_worker_task"), &"idle", "stop returns Worker to idle")

	# Own units + enemy entity -> request_attack accepted.
	controller.handle_select(controller.get_entity_screen_point(militia))
	var enemy_camp: Variant = _town_center(world, ENEMY)
	var enemy_screen: Vector2 = await _focus_and_pick(match_scene, enemy_camp)
	assert_true(controller.pick_entity(enemy_screen) == enemy_camp)
	controller.handle_command(enemy_screen)
	assert_eq(militia.call("get_worker_task"), &"attack", "Militia should attack the enemy Town Center")
	assert_eq(int(militia.call("get_task_target_id")), int(enemy_camp.get("entity_id")))
	assert_true(hud.get_feedback_text().contains("Attacking"), "attack order shows feedback")
	controller.handle_stop()
	assert_eq(militia.call("get_worker_task"), &"idle")

	# Own units + empty ground -> request_move accepted.
	match_scene.get_camera_rig().set_focus_immediate(match_scene.get_map().get_spawn_position())
	await get_scene_tree().process_frame
	var ground_screen: Vector2 = _find_empty_ground_screen(match_scene)
	var before_position: Vector3 = militia.global_position
	controller.handle_select(controller.get_entity_screen_point(militia))
	controller.handle_command(ground_screen)
	assert_eq(militia.call("get_worker_task"), &"move", "right-click ground moves selected units")
	assert_true(bool(militia.call("is_moving")), "unit should be moving after move order")
	assert_eq(hud.get_feedback_text(), "Moving.")
	world.call("advance", 0.5)
	assert_greater(militia.global_position.distance_to(before_position), 0.1, "unit should advance toward destination")
	controller.handle_stop()
	assert_eq(militia.call("get_worker_task"), &"idle")

	# Selecting only inspectable entities (enemy Town Center) rejects commands.
	var enemy_screen_2: Vector2 = await _focus_and_pick(match_scene, enemy_camp)
	controller.handle_select(enemy_screen_2)
	controller.handle_command(Vector2(800.0, 450.0))
	assert_true(hud.is_feedback_error(), "commanding without own units is an error")
	assert_true(hud.get_feedback_text().contains("own units"), "rejection explains own-unit requirement")
	assert_eq(militia.call("get_worker_task"), &"idle", "rejected command must not move units")

	# Commands disabled (e.g. match over) are ignored entirely.
	controller.set_commands_enabled(false)
	controller.handle_select(controller.get_entity_screen_point(militia))
	assert_true(selection.get_primary() == enemy_camp, "disabled controller ignores selection clicks")
	controller.set_commands_enabled(true)


func test_build_mode_requires_worker_ghost_validation_cancel_and_placement() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var placer: SkirmishBuildPlacer = match_scene.get_build_placer()
	var worker: Variant = _workers(world)[0]
	var camp: Variant = _town_center(world, PLAYER)

	# No Worker selected -> menu hidden, no tile to press, no placement mode.
	assert_false(hud.is_command_menu_visible(), "CommandMenu hidden without a selection")
	assert_false(hud.press_build_button(&"building.barracks"), "hidden build tile ignores presses")
	assert_null(hud.get_build_button(&"building.barracks"), "no build tile exists without a selected Worker")
	assert_false(placer.is_active(), "build button without a selected Worker must not enter placement")
	assert_eq(hud.get_build_mode_id(), &"")

	# With a Worker selected, the build tile enters placement mode and highlights.
	controller.handle_select(controller.get_entity_screen_point(worker))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var barracks_button: Button = hud.get_build_button(&"building.barracks")
	assert_not_null(barracks_button, "Barracks build tile exists on the Worker page")
	assert_true(hud.press_build_button(&"building.barracks"))
	assert_true(placer.is_active())
	assert_eq(placer.get_active_building_id(), &"building.barracks")
	assert_eq(hud.get_build_mode_id(), &"building.barracks")
	if barracks_button != null:
		assert_false(barracks_button.button_pressed, "icon tile is not a toggle button")
	assert_eq(str(menu.get_tile_data("building.barracks").get("state", "")), "selected", "active build tile is highlighted")
	assert_not_null(placer.get_ghost_node(), "ghost preview node exists in placement mode")
	assert_true(hud.get_build_hint_text().contains("Placing Barracks"))
	assert_true(hud.get_build_hint_text().contains(SkirmishHudFormat.format_cost(_building_cost(world, &"building.barracks"))))
	assert_true(hud.get_build_hint_text().contains("Workers ready: 1"))

	# Blocked preview (on top of the Town Center) tints red and rejects placement.
	var camp_screen: Vector2 = await _focus_and_pick(match_scene, camp)
	var blocked_preview: Dictionary = placer.update_preview(camp_screen)
	assert_false(bool(blocked_preview.get("ok", true)), "Town Center overlap must be invalid")
	assert_eq(StringName(blocked_preview.get("reason", &"")), &"blocked")
	assert_eq(placer.get_last_reason(), &"blocked")
	assert_false(placer.is_preview_valid())
	assert_eq(placer.get_preview_tint_color(), SkirmishBuildPlacer.INVALID_TINT, "invalid ghost tint is red")
	assert_true(placer.get_ghost_node().visible, "ghost stays visible on a blocked ground point")
	var blocked_place: Dictionary = controller.place_active_building(camp_screen)
	assert_false(bool(blocked_place.get("ok", true)), "blocked placement is rejected")
	assert_true(placer.is_active(), "failed placement keeps placement mode open")
	assert_true(hud.is_feedback_error())
	assert_eq(hud.get_feedback_text(), "Blocked by another structure or resource.")
	_assert_resources(world, 200, 100, 100, "after blocked placement")
	assert_eq(world.call("get_buildings", PLAYER).size(), 1, "no site spawned on rejection")

	# Esc cancels placement and clears the highlight.
	controller.handle_cancel()
	assert_false(placer.is_active(), "Esc cancels placement mode")
	assert_eq(hud.get_build_mode_id(), &"")
	assert_null(placer.get_ghost_node(), "ghost freed on cancel")
	if is_instance_valid(barracks_button):
		assert_false(barracks_button.button_pressed)
	assert_eq(str(menu.get_tile_data("building.barracks").get("state", "")), "normal", "cancelled build tile returns to normal")
	assert_eq(hud.get_feedback_text(), "Placement cancelled.")

	# Right click also cancels placement without issuing a move order.
	assert_true(hud.press_build_button(&"building.barracks"))
	assert_true(placer.is_active())
	controller.handle_command(Vector2(800.0, 450.0))
	assert_false(placer.is_active(), "right-click cancels placement mode")
	assert_eq(worker.call("get_worker_task"), &"idle", "cancel click must not issue a move order")

	# Valid ground: green ghost follows the preview, placement spends and spawns a site.
	assert_true(hud.press_build_button(&"building.barracks"))
	var valid_screen: Vector2 = _find_valid_placement_screen(match_scene, &"building.barracks")
	assert_true(valid_screen.x >= 0.0, "test needs a valid open placement point")
	var preview: Dictionary = placer.update_preview(valid_screen)
	assert_true(bool(preview.get("ok", false)), "open ground preview is valid")
	assert_eq(placer.get_preview_tint_color(), SkirmishBuildPlacer.VALID_TINT, "valid ghost tint is green")
	assert_true(placer.has_preview() and placer.is_preview_valid())
	assert_true(placer.get_ghost_node().visible, "ghost visible on valid ground")
	assert_almost_eq(placer.get_ghost_position().x, (preview.get("position") as Vector3).x, 0.05)
	var placed: Dictionary = controller.place_active_building(valid_screen)
	assert_true(bool(placed.get("ok", false)), "valid placement should succeed")
	assert_false(placer.is_active(), "successful placement exits build mode")
	assert_null(placer.get_ghost_node(), "ghost freed after placement")
	assert_eq(hud.get_build_mode_id(), &"")
	if is_instance_valid(barracks_button):
		assert_false(barracks_button.button_pressed)
	assert_eq(str(menu.get_tile_data("building.barracks").get("state", "")), "normal", "placed build tile returns to normal")
	var site: Variant = placed.get("building")
	assert_not_null(site, "placement returns the construction site")
	if site == null:
		return
	assert_eq(placed.get("building_id"), &"building.barracks")
	_assert_resources(world, 120, 100, 100, "after Barracks placement")
	var buildings: Array = world.call("get_buildings", PLAYER)
	assert_eq(buildings.size(), 2, "construction site added to player buildings")
	assert_true(buildings.has(site), "site tracked by the world")
	assert_false(bool(site.call("is_constructed")), "new site starts unfinished")
	assert_eq(StringName(str(site.get("definition").get("building_id"))), &"building.barracks")
	assert_almost_eq((preview.get("position") as Vector3).x, site.global_position.x, 0.25)
	assert_almost_eq((preview.get("position") as Vector3).z, site.global_position.z, 0.25)
	assert_false(hud.is_feedback_error(), "successful placement is not an error")
	assert_true(hud.get_feedback_text().contains("Construction site placed"))
	assert_eq(worker.call("get_worker_task"), &"build", "placed builders are auto-assigned")
	assert_eq(int(worker.call("get_task_target_id")), int(site.get("entity_id")))

	# Right-clicking an unfinished own building re-assigns selected workers.
	controller.handle_stop()
	assert_eq(worker.call("get_worker_task"), &"idle")
	var site_screen: Vector2 = await _focus_and_pick(match_scene, site)
	assert_true(controller.pick_entity(site_screen) == site, "construction site must be pickable")
	controller.handle_select(site_screen)
	assert_true(hud.get_selection_text().contains("Under construction"))
	assert_false(hud.is_train_panel_visible(), "unfinished building has no training panel")
	assert_true(hud.get_selection_text().contains("Right-click with Workers to help build"))
	controller.handle_select(controller.get_entity_screen_point(worker))
	controller.handle_command(site_screen)
	assert_eq(worker.call("get_worker_task"), &"build", "right-click assigns Workers to an unfinished building")
	assert_eq(int(worker.call("get_task_target_id")), int(site.get("entity_id")))
	assert_true(hud.get_feedback_text().contains("assigned to build"))


func test_construction_completion_training_buttons_queue_progress_and_population() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var worker: Variant = _workers(world)[0]
	controller.handle_select(controller.get_entity_screen_point(worker))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	assert_true(hud.press_build_button(&"building.barracks"), "visible Barracks build tile accepts the press")
	var valid_screen: Vector2 = _find_valid_placement_screen(match_scene, &"building.barracks")
	assert_true(valid_screen.x >= 0.0, "test needs a valid open placement point")
	var placed: Dictionary = controller.place_active_building(valid_screen)
	assert_true(bool(placed.get("ok", false)))
	var site: Variant = placed.get("building")
	if site == null:
		return

	# Advance deterministic simulation until workers finish the Barracks.
	var build_time: float = _advance_until(
		world, func() -> bool: return bool(site.call("is_constructed")), 45.0
	)
	assert_true(build_time > 0.0, "Barracks should finish construction with assigned Workers")
	assert_true(bool(site.call("is_constructed")))
	assert_true(hud.get_feedback_text().contains("Barracks completed."), "completion emits a toast")
	assert_false(hud.is_feedback_error())
	assert_eq(hud.get_population_text(), "Population 3 / 20", "Barracks adds +5 population cap")

	# Selecting the completed Barracks shows its train buttons.
	var site_screen: Vector2 = await _focus_and_pick(match_scene, site)
	assert_true(controller.pick_entity(site_screen) == site)
	controller.handle_select(site_screen)
	assert_true(match_scene.get_selection().get_primary() == site)
	var selection_text: String = hud.get_selection_text()
	assert_true(selection_text.contains("Barracks"))
	assert_true(selection_text.contains(hud.get_selection_health_text()), "selection text carries the Barracks HP line")
	assert_true(hud.get_selection_health_text().begins_with("HP "), "health line uses HP format")
	assert_true(selection_text.contains("Operational"))
	assert_true(selection_text.contains("Trains: Militia, Spearman, Axeman"))
	assert_true(hud.is_train_panel_visible(), "constructed Barracks shows the training panel")
	var train_ids: Array[StringName] = hud.get_train_button_ids()
	for required_id: StringName in [&"unit.militia", &"unit.spearman", &"unit.axeman"]:
		assert_true(train_ids.has(required_id), "Tier I Barracks must offer %s" % required_id)
	assert_eq(hud.get_train_button_text(&"unit.militia"), _train_button_text(world, &"unit.militia"))
	assert_eq(hud.get_train_button_text(&"unit.spearman"), _train_button_text(world, &"unit.spearman"))
	assert_eq(hud.get_train_button_text(&"unit.axeman"), _train_button_text(world, &"unit.axeman"))
	assert_null(hud.get_train_button(&"unit.worker"), "Barracks must not offer Worker training")

	# Queue a Militia through the HUD button.
	assert_true(hud.press_train_button(&"unit.militia"))
	_assert_resources(world, 120, 100, 85, "after queuing Militia")
	var queue: Array = world.call("get_production_queue", int(site.get("entity_id")))
	assert_eq(queue.size(), 1)
	assert_eq(StringName(str(queue[0])), &"unit.militia")
	assert_eq(hud.get_feedback_text(), "Training Militia.")
	assert_false(hud.is_feedback_error())
	assert_eq(hud.get_resource_text(), "Wood 120    Stone 100    Gold 85    Food 60", "resource bar follows signals")
	match_scene.refresh_hud()
	assert_eq(hud.get_queue_text(), "Militia 0%")
	assert_almost_eq(hud.get_progress_value(), 0.0, 0.001)
	assert_true(hud.get_progress_value() <= 0.001)

	# Queue a Spearman behind it; queue text lists the follow-up.
	assert_true(hud.press_train_button(&"unit.spearman"))
	_assert_resources(world, 100, 100, 85, "after queuing Spearman")
	match_scene.refresh_hud()
	assert_eq(hud.get_queue_text(), "Militia 0%  ×2")

	# Progress ticks from authoritative world state into the HUD.
	var militia_time: float = float(world.call("get_unit_definition", &"unit.militia").get("train_time_seconds"))
	world.call("advance", militia_time * 0.5)
	var progress: float = float(world.call("get_production_progress", int(site.get("entity_id"))))
	assert_almost_eq(progress, 0.5, 0.05, "Militia is half done after half its train time")
	match_scene.refresh_hud()
	assert_true(hud.get_queue_text().begins_with("Militia 50%"), "queue text shows progress")
	assert_almost_eq(hud.get_progress_value(), progress, 0.05, "HUD progress bar mirrors world progress")

	# Finish both units: population, resources and feedback update.
	var train_time: float = _advance_until(
		world,
		func() -> bool: return (world.call("get_production_queue", int(site.get("entity_id"))) as Array).is_empty(),
		35.0
	)
	assert_true(train_time > 0.0, "queued units should finish training")
	assert_eq(world.call("get_units", PLAYER).size(), 6, "two new units spawned (4 starting incl. hero + 2 trained)")
	match_scene.refresh_hud()
	assert_eq(hud.get_population_text(), "Population 5 / 20")
	assert_eq(hud.get_queue_text(), "Queue empty")
	assert_almost_eq(hud.get_progress_value(), 0.0, 0.001)
	assert_eq(hud.get_feedback_text(), "Spearman trained.")
	assert_false(hud.is_feedback_error())

	# Deselecting hides the train panel and resets its text.
	var empty_screen: Vector2 = _find_empty_ground_screen(match_scene)
	controller.handle_select(empty_screen)
	assert_true(match_scene.get_selection().is_empty())
	assert_false(hud.is_train_panel_visible(), "train panel hides without a selected building")
	assert_eq(hud.get_queue_text(), "Queue empty")


func test_result_overlay_blocks_input_and_enter_restarts_skirmish() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var selection: SkirmishSelection = match_scene.get_selection()
	var worker: Variant = _workers(world)[0]
	controller.handle_select(controller.get_entity_screen_point(worker))
	assert_true(hud.press_build_button(&"building.barracks"))
	assert_true(match_scene.get_build_placer().is_active())

	# Destroy the enemy Town Center through authoritative health state -> VICTORY.
	var enemy_camp: Variant = _town_center(world, ENEMY)
	assert_not_null(enemy_camp)
	enemy_camp.call("get_state").call("apply_damage", 100000.0)
	await get_scene_tree().process_frame
	assert_true(match_scene.is_match_over(), "match must end when enemy Town Center falls")
	assert_eq(match_scene.get_winner_player_id(), PLAYER)
	assert_true(bool(world.call("is_match_over")))
	assert_eq(int(world.call("get_winner_player_id")), PLAYER)

	# Result overlay shows VICTORY with prompt, is modal, and cleans up gameplay UI.
	assert_true(hud.is_result_visible(), "result overlay must appear")
	assert_eq(hud.get_result_title(), "VICTORY")
	assert_eq(hud.get_result_message(), SkirmishHudFormat.get_result_message(PLAYER, PLAYER))
	var prompt: Label = hud.get_node_or_null(^"%ResultPromptLabel") as Label
	assert_not_null(prompt)
	if prompt != null:
		assert_eq(prompt.text, MatchResultModel.RESULT_PROMPT_TEXT)
	var overlay: Control = hud.get_result_overlay()
	assert_not_null(overlay)
	if overlay != null:
		assert_true(overlay.is_visible_in_tree(), "overlay visible in tree")
		assert_eq(overlay.mouse_filter, Control.MOUSE_FILTER_STOP, "modal overlay blocks mouse input")
		assert_almost_eq(overlay.size.x, 1600.0, 1.0, "overlay covers the viewport width")
		assert_almost_eq(overlay.size.y, 900.0, 1.0, "overlay covers the viewport height")
	assert_true(hud._is_point_over_visible_card(Vector2(800.0, 450.0)), "overlay blocks centre clicks")
	assert_true(hud._is_point_over_visible_card(Vector2(800.0, 870.0)), "HUD cards block clicks while visible")
	assert_false(selection.get_count() > 0, "selection clears when the match ends")
	assert_false(bool(worker.call("is_selected")))
	assert_false(match_scene.get_build_placer().is_active(), "placement mode cancels on match end")
	assert_eq(hud.get_build_mode_id(), &"")
	assert_false(controller.are_commands_enabled(), "world commands disabled after match end")
	assert_true(hud.get_build_hint_text().contains("Enter"))

	# Disabled controller ignores world clicks under the overlay.
	var before_task: StringName = worker.call("get_worker_task")
	controller.handle_select(controller.get_entity_screen_point(worker))
	controller.handle_command(Vector2(800.0, 450.0))
	assert_true(selection.is_empty(), "selection stays empty after match end")
	assert_eq(worker.call("get_worker_task"), before_task, "commands ignored after match end")

	# Enter key emits restart_requested (embedded scene is not current_scene).
	var restarts: Array[int] = [0]
	match_scene.restart_requested.connect(func() -> void: restarts[0] += 1)
	var enter_event := InputEventKey.new()
	enter_event.keycode = KEY_ENTER
	enter_event.pressed = true
	match_scene._unhandled_input(enter_event)
	assert_eq(restarts[0], 1, "Enter on the result overlay requests a restart")
	var echo_event := InputEventKey.new()
	echo_event.keycode = KEY_ENTER
	echo_event.pressed = true
	echo_event.echo = true
	match_scene._unhandled_input(echo_event)
	assert_eq(restarts[0], 1, "echo Enter events do not restart twice")
	var action_event := InputEventAction.new()
	action_event.action = &"restart_match"
	action_event.pressed = true
	match_scene._unhandled_input(action_event)
	assert_eq(restarts[0], 2, "restart_match action also requests a restart")
	match_scene.request_restart()
	assert_eq(restarts[0], 3, "request_restart emits when not the current scene")

	# Overlay title variants for defeat/draw and hide_result (pure HUD API).
	hud.show_result("DEFEAT", SkirmishHudFormat.get_result_message(ENEMY, PLAYER))
	assert_true(hud.is_result_visible())
	assert_eq(hud.get_result_title(), "DEFEAT")
	var title_label: Label = hud.get_node_or_null(^"%ResultTitleLabel") as Label
	if title_label != null:
		assert_eq(title_label.text, "DEFEAT")
	hud.show_result("DRAW", SkirmishHudFormat.get_result_message(0, PLAYER))
	assert_eq(hud.get_result_title(), "DRAW")
	hud.hide_result()
	assert_false(hud.is_result_visible(), "hide_result dismisses the overlay")
	if overlay != null:
		assert_false(overlay.visible)


func test_defeat_and_draw_flow_into_result_overlay_titles() -> void:
	# Defeat: the player's own Town Center falls.
	var defeat_match: SkirmishMatch = await _spawn_match()
	var defeat_world: Variant = defeat_match.get_world()
	var own_camp: Variant = _town_center(defeat_world, PLAYER)
	own_camp.call("get_state").call("apply_damage", 100000.0)
	await get_scene_tree().process_frame
	assert_true(defeat_match.is_match_over())
	assert_eq(defeat_match.get_winner_player_id(), ENEMY)
	assert_true(defeat_match.get_hud().is_result_visible())
	assert_eq(defeat_match.get_hud().get_result_title(), "DEFEAT")
	assert_eq(
		defeat_match.get_hud().get_result_message(),
		SkirmishHudFormat.get_result_message(ENEMY, PLAYER)
	)

	# Draw: match_ended(0) signal updates the overlay to DRAW.
	var draw_match: SkirmishMatch = await _spawn_match()
	var draw_world: Variant = draw_match.get_world()
	assert_true(draw_world.has_signal("match_ended"))
	draw_world.emit_signal("match_ended", 0)
	await get_scene_tree().process_frame
	assert_true(draw_match.is_match_over())
	assert_eq(draw_match.get_winner_player_id(), 0)
	assert_true(draw_match.get_hud().is_result_visible())
	assert_eq(draw_match.get_hud().get_result_title(), "DRAW")
	assert_eq(
		draw_match.get_hud().get_result_message(),
		MatchResultModel.message_for(MatchResultModel.OUTCOME_DRAW, &"default", "Test Valley")
	)


func test_hud_format_helpers_for_costs_status_queue_and_results() -> void:
	assert_eq(SkirmishHudFormat.format_cost({&"wood": 100, &"stone": 20, &"gold": 0}), "100 wood, 20 stone")
	assert_eq(SkirmishHudFormat.format_cost({"wood": 10, "gold": 5}), "10 wood, 5 gold")
	assert_eq(SkirmishHudFormat.format_cost({}), "Free")
	assert_eq(SkirmishHudFormat.format_compact_cost({&"wood": 100, &"stone": 20, &"gold": 30}), "100w 20s 30g")
	assert_eq(SkirmishHudFormat.format_compact_cost({&"wood": 50}), "50w")
	assert_eq(SkirmishHudFormat.format_resources(200, 100, 50), "Wood 200    Stone 100    Gold 50")
	assert_eq(SkirmishHudFormat.format_resources(-5, 0, 12), "Wood 0    Stone 0    Gold 12")
	assert_eq(SkirmishHudFormat.format_resources(200, 100, 50, 75), "Wood 200    Stone 100    Gold 50    Food 75")
	assert_eq(SkirmishHudFormat.format_resources(0, 0, 0, 0), "Wood 0    Stone 0    Gold 0    Food 0")
	assert_eq(SkirmishHudFormat.format_resources(0, 0, 0, -5), "Wood 0    Stone 0    Gold 0")
	assert_eq(SkirmishHudFormat.format_cost({&"wood": 100, &"gold": 70, &"food": 15}), "100 wood, 70 gold, 15 food")
	assert_eq(SkirmishHudFormat.format_compact_cost({&"wood": 45, &"gold": 15, &"food": 10}), "45w 15g 10f")
	assert_eq(SkirmishHudFormat.format_compact_cost({&"food": 10}), "10f")
	assert_eq(SkirmishHudFormat.format_population(3, 10), "Population 3 / 10")
	assert_eq(SkirmishHudFormat.format_population(0, 0), "Population 0 / 0")
	assert_eq(
		SkirmishHudFormat.format_train_button_text("Militia", {&"wood": 40, &"gold": 10}),
		"Train Militia (40 wood, 10 gold)"
	)
	assert_eq(
		SkirmishHudFormat.format_build_button_text("Barracks", {&"wood": 100, &"stone": 20}),
		"Barracks\n100w 20s"
	)
	assert_eq(SkirmishHudFormat.format_health(75.0, 100.0), "75 / 100")
	assert_eq(SkirmishHudFormat.format_health(0.0, 0.0), "-- / --")

	assert_eq(SkirmishHudFormat.get_result_title(1, 1), "VICTORY")
	assert_eq(SkirmishHudFormat.get_result_title(2, 1), "DEFEAT")
	assert_eq(SkirmishHudFormat.get_result_title(0, 1), "DRAW")
	assert_true(SkirmishHudFormat.get_result_message(1, 1).contains("enemy Town Center"))
	assert_true(SkirmishHudFormat.get_result_message(2, 1).contains("Your Town Center"))
	assert_true(SkirmishHudFormat.get_result_message(0, 1).contains("Both settlements"))
	assert_eq(SkirmishHudFormat.RESULT_PROMPT_TEXT, "Press Enter to skirmish again")

	assert_eq(SkirmishHudFormat.format_worker_status(&"idle", &"", 0), "Idle")
	assert_eq(SkirmishHudFormat.format_worker_status(&"gather", &"wood", 7), "Gathering wood (carrying 7 wood)")
	assert_eq(SkirmishHudFormat.format_worker_status(&"deliver", &"stone", 4), "Delivering (carrying 4 stone)")
	assert_eq(SkirmishHudFormat.format_worker_status(&"build", &"", 0), "Building")
	assert_eq(SkirmishHudFormat.format_worker_status(&"attack", &"", 0), "Fighting")
	assert_eq(SkirmishHudFormat.format_worker_status(&"move", &"gold", 2), "Moving (carrying 2 gold)")
	assert_eq(SkirmishHudFormat.format_role_status(&"infantry", false), "Infantry  ·  Ready")
	assert_eq(SkirmishHudFormat.format_role_status(&"ranged", true), "Ranged  ·  Fighting")
	assert_eq(SkirmishHudFormat.format_building_status(true, 1.0), "Operational")
	assert_eq(SkirmishHudFormat.format_building_status(false, 0.42), "Under construction 42%")
	assert_eq(
		SkirmishHudFormat.format_resource_node_status(&"gold", 350, 600),
		"Gold deposit  ·  350 / 600 remaining"
	)
	assert_eq(SkirmishHudFormat.format_queue_text([], 0.0), "Queue empty")
	assert_eq(
		SkirmishHudFormat.format_queue_text([&"unit.militia"], 0.25, {&"unit.militia": "Militia"}),
		"Training Militia 25%"
	)
	assert_eq(
		SkirmishHudFormat.format_queue_text([&"unit.militia", &"unit.spearman"], 0.5),
		"Training Militia 50%  ·  Queue: Spearman"
	)

	for reason: StringName in [
		&"unknown_building", &"out_of_bounds", &"blocked", &"not_enough_resources",
		&"match_over", &"not_owner", &"not_constructed", &"cannot_train", &"queue_full",
		&"population_cap", &"no_workers", &"no_worker", &"not_placing",
	]:
		var text: String = SkirmishHudFormat.describe_reason(reason)
		assert_false(text.is_empty(), "reason %s needs a message" % reason)
		assert_false(text.begins_with("Order rejected ("), "reason %s should be described" % reason)
	assert_eq(SkirmishHudFormat.describe_reason(&"blocked"), "Blocked by another structure or resource.")
	assert_eq(SkirmishHudFormat.describe_reason(&"no_workers"), "Select at least one Worker first.")
	assert_eq(SkirmishHudFormat.describe_reason(&""), "Order rejected.")
	assert_eq(SkirmishHudFormat.describe_reason(&"odd_reason"), "Order rejected (odd_reason).")


func test_build_bar_buttons_emit_intents_and_hud_cards_block_world_clicks() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var requested: Array[StringName] = []
	hud.build_button_pressed.connect(func(building_id: StringName) -> void: requested.append(building_id))
	# Empty selection hides the integrated menu: no build tile exists, so nothing fires.
	assert_false(hud.is_command_menu_visible(), "CommandMenu hidden without a selection")
	assert_null(hud.get_build_button(&"building.barracks"), "hidden menu exposes no build tile")
	assert_false(hud.press_build_button(&"building.barracks"), "hidden build tile cannot be pressed")
	assert_eq(requested.size(), 0, "no build intent is emitted while hidden")
	assert_false(match_scene.get_build_placer().is_active(), "placement never starts without a selected Worker")
	assert_false(hud._is_point_over_visible_card(Vector2(800.0, 400.0)), "open battlefield is not a HUD card")
	assert_null(hud.find_child("TitleCard", true, false), "legacy TitleCard is removed")
	var strip: Control = hud.get_match_strip()
	assert_not_null(strip, "objective MatchStrip exists")
	if strip != null:
		assert_true(hud._is_point_over_visible_card(strip.get_global_rect().get_center()), "MatchStrip blocks world clicks")
	# Bottom-right buttons are removed: the old slot corner is clean world space.
	for removed_name: String in ["CombatLogButton", "HelpToggleTile", "HudToggleTile"]:
		assert_null(hud.find_child(removed_name, true, false), "bottom-right button %s is removed" % removed_name)
	var viewport_size: Vector2 = hud.get_viewport_size()
	assert_false(hud._is_point_over_visible_card(Vector2(viewport_size.x - 42.0, viewport_size.y - 214.0)), "old bottom-right slot is no longer a HUD card")
	# Controls help is folded into the CommandMenu (no floating ControlsCard node).
	assert_null(hud.find_child("ControlsCard", true, false), "legacy ControlsCard is gone")
	assert_false(hud.find_child("BuildBar", true, false) != null, "legacy BuildBar is gone")
	assert_false(hud.is_controls_card_visible(), "controls help hidden by default")

	# Selecting an own Worker opens the docked menu; its band consumes world clicks.
	var worker: Variant = _workers(world)[0]
	match_scene.get_camera_rig().set_focus_immediate(worker.global_position)
	await get_scene_tree().process_frame
	controller.handle_select(controller.get_entity_screen_point(worker))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(hud.is_command_menu_visible(), "own Worker opens the CommandMenu")
	assert_eq(menu.get_context(), &"worker", "Worker context active")
	assert_true(hud._is_point_over_visible_card(menu.get_global_rect().get_center()), "docked CommandMenu consumes clicks")
	for tile_id: String in menu.get_tile_ids():
		var tile_button: Button = menu.get_tile_button(tile_id)
		if tile_button != null and tile_button.is_visible_in_tree():
			assert_true(
				hud._is_point_over_visible_card(tile_button.get_global_rect().get_center()),
				"tile %s sits inside a blocking HUD card" % tile_id
			)
	# Pressing a visible build tile emits the intent once and starts placement.
	assert_true(hud.press_build_button(&"building.barracks"), "visible build tile emits")
	assert_eq(requested.size(), 1, "one build intent emitted")
	assert_eq(requested[0], &"building.barracks")
	assert_true(match_scene.get_build_placer().is_active(), "placement starts for a selected Worker")
	match_scene.get_build_placer().cancel(false)
	match_scene.refresh_hud()
	await get_scene_tree().process_frame

	# Controls help toggles inside the menu and remains a blocking card while open.
	hud.set_controls_visible(true)
	assert_true(hud.is_controls_card_visible(), "controls help can be shown inside the CommandMenu")
	assert_true(menu.is_visible_in_tree(), "CommandMenu stays visible for controls help")
	assert_true(hud._is_point_over_visible_card(menu.get_global_rect().get_center()), "controls view still blocks world clicks")
	hud.set_controls_visible(false)
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	assert_false(hud.is_controls_card_visible(), "controls help collapses again")


func _visible_hud_cards(hud: SkirmishHud) -> Array:
	var cards: Array = []
	for card_name: String in [
		"MatchStrip", "TopRightBar", "ResourceColumn", "IdleWorkersButton",
		"CommandMenu", "Minimap", "FeedbackToast",
	]:
		var card: Control = hud.get_node_or_null("Root/%s" % card_name) as Control
		if card != null and card.is_visible_in_tree():
			cards.append({"name": card_name, "rect": card.get_global_rect()})
	return cards


func _assert_hud_layout_clean(hud: SkirmishHud, label: String) -> void:
	var viewport_rect := Rect2(0.0, 0.0, 1600.0, 900.0)
	var cards: Array = _visible_hud_cards(hud)
	for card: Dictionary in cards:
		var rect: Rect2 = card["rect"] as Rect2
		assert_true(viewport_rect.encloses(rect), "%s: %s must stay inside 1600x900 (%s)" % [label, card["name"], rect])
		assert_greater(rect.size.x, 1.0, "%s: %s has width" % [label, card["name"]])
		assert_greater(rect.size.y, 1.0, "%s: %s has height" % [label, card["name"]])
	for i: int in range(cards.size()):
		for j: int in range(i + 1, cards.size()):
			var a: Rect2 = cards[i]["rect"] as Rect2
			var b: Rect2 = cards[j]["rect"] as Rect2
			assert_false(
				a.intersects(b),
				"%s: %s overlaps %s (%s vs %s)" % [label, cards[i]["name"], cards[j]["name"], a, b]
			)


func _find_worker(match_scene: SkirmishMatch) -> Variant:
	var world: Variant = match_scene.get_world()
	for unit: Variant in world.call("get_units", PLAYER):
		if bool(unit.call("is_worker")):
			return unit
	return null


func _find_specialized_worker(world: Variant, specialization_id: StringName) -> Variant:
	for unit: Variant in world.call("get_units", PLAYER):
		if bool(unit.call("is_worker")) and StringName(str(unit.call("get_specialization"))) == specialization_id:
			return unit
	return null


## Page index that currently materializes `tile_id`, restoring the start page.
func _page_of_tile(menu: SkirmishCommandMenu, tile_id: String) -> int:
	var start_page: int = menu.get_page()
	for page_index: int in range(menu.get_page_count()):
		menu.turn_page(page_index - menu.get_page())
		if menu.get_tile_button(tile_id) != null:
			menu.turn_page(start_page - menu.get_page())
			return page_index
	menu.turn_page(start_page - menu.get_page())
	return -1


func _place_barracks(match_scene: SkirmishMatch, worker: Variant) -> Variant:
	return await _place_building(match_scene, worker, &"building.barracks")


func _place_building(match_scene: SkirmishMatch, worker: Variant, building_id: StringName) -> Variant:
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var world: Variant = match_scene.get_world()
	controller.handle_select(controller.get_entity_screen_point(worker))
	assert_true(hud.press_build_button(building_id), "build button %s pressed" % building_id)
	var valid_screen: Vector2 = _find_valid_placement_screen(match_scene, building_id)
	assert_true(valid_screen.x >= 0.0, "test needs a valid open placement point for %s" % building_id)
	var placed: Dictionary = controller.place_active_building(valid_screen)
	assert_true(bool(placed.get("ok", false)), "%s placement should succeed" % building_id)
	var site: Variant = placed.get("building")
	if site == null:
		return null
	var build_time: float = _advance_until(
		world, func() -> bool: return bool(site.call("is_constructed")), 45.0
	)
	assert_true(build_time > 0.0, "%s should finish construction" % building_id)
	return site


func test_worker_specialize_buttons_specialize_worker_and_show_effective_rates() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var workers: Array = _workers(world)
	assert_eq(workers.size(), 2)
	var worker_a: Variant = workers[0]
	var worker_b: Variant = workers[1]
	var worker_a_id: int = int(worker_a.get("entity_id"))
	var worker_b_id: int = int(worker_b.get("entity_id"))

	# Generic Worker selected: Build page by default, Worker page hosts specialties.
	controller.handle_select(controller.get_entity_screen_point(worker_a))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	assert_true(hud.is_command_menu_visible(), "selecting a generic Worker opens the CommandMenu")
	assert_eq(menu.get_context(), &"worker", "Worker context active")
	assert_eq(menu.get_tab_ids(), [&"build", &"worker"], "Worker offers Build + Worker tabs")
	assert_eq(menu.get_active_tab(), &"build", "Build is the default Worker page")
	hud.select_command_tab(&"worker")
	await get_scene_tree().process_frame
	assert_eq(menu.get_active_tab(), &"worker", "Worker tab opens specialties + drills")
	var expected_spec_count: int = (world.call("get_worker_specialization_ids") as Array).size()
	assert_greater(float(expected_spec_count), 2.0, "world exposes worker specializations")
	var spec_buttons: Array[Button] = hud.get_specialize_buttons()
	assert_eq(spec_buttons.size(), expected_spec_count, "every world specialization is offered")
	var spec_ids: Array[StringName] = hud.get_specialize_button_ids()
	for required: StringName in [&"worker.farmer", &"worker.miner", &"worker.builder"]:
		assert_true(spec_ids.has(required), "missing specialize button for %s" % required)
	assert_eq(hud.get_specialize_button_text(&"worker.farmer"), "Farmer · +60% wood")
	assert_eq(hud.get_specialize_button_text(&"worker.miner"), "Miner · +60% stone & gold")
	assert_eq(hud.get_specialize_button_text(&"worker.builder"), "Builder · +80% build speed")
	for spec_id: StringName in spec_ids:
		var button: Button = hud.get_specialize_button(spec_id)
		_assert_square_icon_tile(button, "specialize %s" % spec_id)
		if button != null:
			assert_eq(StringName(str(button.get_meta(&"specialization_id", &""))), spec_id)
			assert_false(button.tooltip_text.is_empty(), "specialize tooltip carries the description")
			assert_true(button.tooltip_text.contains("Cost:"), "specialize tooltip carries the fee")
	assert_true(hud.get_drill_buttons().is_empty(), "Town Center only trains Workers, so no drill options exist yet")
	assert_true(hud._is_point_over_visible_card(menu.get_global_rect().get_center()), "CommandMenu blocks world clicks")
	assert_false(hud.get_selection_text().contains("1.28/s"), "generic Worker does not list specialization rates")
	_assert_hud_layout_clean(hud, "generic worker")

	# Clicking Farmer specializes the Worker (5 wood / 5 stone / 15 gold) and updates the card.
	assert_true(hud.press_specialize_button(&"worker.farmer"))
	assert_eq(StringName(str(worker_a.call("get_specialization"))), &"worker.farmer")
	assert_eq(hud.get_feedback_text(), "Worker specialized as Farmer.")
	assert_false(hud.is_feedback_error())
	var farmer_text: String = hud.get_selection_text()
	assert_eq(hud.get_selection_title(), "Farmer", "card title shows profession")
	assert_eq(menu.get_header_kicker_label().text, "Your Worker", "specialized Worker keeps the worker kicker")
	assert_true(farmer_text.contains("HP 45 / 45"))
	assert_true(farmer_text.contains("Wood 1.28/s · Stone 0.64/s · Gold 0.64/s · Build 0.8x"), "card lists effective rates")
	assert_true(farmer_text.contains("Idle"), "card keeps task status")
	assert_true(hud.get_specialize_buttons().is_empty(), "specialized Worker hides the specialize tiles")
	assert_true(hud.get_drill_buttons().is_empty(), "no drill tiles without a military building")
	assert_true(hud.press_specialize_button(&"worker.farmer") == false, "specialize tile no longer accepts presses")
	assert_almost_eq(float(worker_a.call("get_effective_gather_rate", &"wood")), 1.28, 0.001)
	assert_almost_eq(float(worker_a.call("get_effective_gather_rate", &"stone")), 0.64, 0.001)
	assert_almost_eq(float(worker_a.call("get_effective_build_power")), 0.75, 0.001)

	# Second Worker -> Miner: stone/gold rates improve, wood stays generic.
	controller.handle_select(controller.get_entity_screen_point(worker_b))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	assert_eq(menu.get_active_tab(), &"build", "new selection resets to the Build page")
	hud.select_command_tab(&"worker")
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	assert_eq(hud.get_specialize_buttons().size(), expected_spec_count, "generic Worker still sees specialize tiles")
	assert_true(hud.press_specialize_button(&"worker.miner"))
	var miner_text: String = hud.get_selection_text()
	assert_eq(hud.get_selection_title(), "Miner", "card title shows Miner profession")
	assert_true(miner_text.contains("Wood 0.64/s · Stone 1.28/s · Gold 1.28/s · Build 0.8x"), "Miner rates reflected")
	assert_almost_eq(float(worker_b.call("get_effective_gather_rate", &"stone")), 1.28, 0.001)
	assert_almost_eq(float(worker_b.call("get_effective_gather_rate", &"gold")), 1.28, 0.001)
	assert_almost_eq(float(worker_b.call("get_effective_gather_rate", &"wood")), 0.64, 0.001)
	assert_true(hud.get_specialize_buttons().is_empty())

	# Train a fresh Worker at the Town Center to cover the Builder specialization.
	var camp: Variant = _town_center(world, PLAYER)
	controller.handle_select(controller.get_entity_screen_point(camp))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	assert_true(hud.is_train_panel_visible())
	assert_true(hud.press_train_button(&"unit.worker"))
	# Farmer (5/5/15) + Miner (5/15/10) + Aurelith Worker (15 wood, 35 food) from 200/100/100.
	_assert_resources(world, 175, 80, 75, "after training Worker")
	var train_time: float = _advance_until(
		world,
		func() -> bool: return (world.call("get_production_queue", int(camp.get("entity_id"))) as Array).is_empty(),
		15.0
	)
	assert_true(train_time > 0.0, "trained Worker should finish")
	var worker_c: Variant = null
	for unit: Variant in world.call("get_units", PLAYER):
		if not bool(unit.call("is_worker")):
			continue
		var unit_id: int = int(unit.get("entity_id"))
		if unit_id != worker_a_id and unit_id != worker_b_id:
			worker_c = unit
	assert_not_null(worker_c, "new generic Worker spawned at the Town Center")
	if worker_c == null:
		return
	match_scene.refresh_hud()
	assert_eq(hud.get_population_text(), "Population 4 / 15")
	controller.handle_select(controller.get_entity_screen_point(worker_c))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	hud.select_command_tab(&"worker")
	await get_scene_tree().process_frame
	assert_eq(hud.get_specialize_buttons().size(), expected_spec_count)
	assert_true(hud.press_specialize_button(&"worker.builder"))
	assert_eq(hud.get_selection_title(), "Builder", "card title shows Builder profession")
	assert_true(hud.get_selection_text().contains("Wood 0.56/s · Stone 0.56/s · Gold 0.56/s · Build 1.8x"), "Builder rates include drawbacks and 1.8x build")
	assert_almost_eq(float(worker_c.call("get_effective_build_power")), 1.8, 0.001)
	assert_true(hud.get_specialize_buttons().is_empty(), "Builder hides specialize tiles")
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	_assert_hud_layout_clean(hud, "specialized builder")


func test_worker_drill_buttons_consume_worker_mark_queue_and_complete() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var worker: Variant = _workers(world)[0]
	var worker_id: int = int(worker.get("entity_id"))
	var site: Variant = await _place_barracks(match_scene, worker)
	if site == null:
		return
	var building_entity_id: int = int(site.get("entity_id"))
	_assert_resources(world, 120, 100, 100, "after drill Barracks placement")

	# Worker selected + constructed Barracks -> Worker page carries drill tiles.
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	hud.select_command_tab(&"worker")
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(hud.is_command_menu_visible(), "Worker selection keeps the menu open")
	assert_eq(menu.get_active_tab(), &"worker", "Worker page active with drill choices")
	var expected_spec_count: int = (world.call("get_worker_specialization_ids") as Array).size()
	assert_eq(hud.get_specialize_buttons().size(), expected_spec_count, "generic Worker still sees Specialize tiles")
	_assert_hud_layout_clean(hud, "worker drill + specialize")

	# Ensure the Worker is selected at its screen point (context stays worker).
	controller.handle_select(controller.get_entity_screen_point(worker))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var barracks_train_ids: Array[StringName] = _train_ids_for(world, &"building.barracks")
	var expected_train_count: int = barracks_train_ids.size()
	var drill_options: Array[Dictionary] = hud.get_drill_options()
	assert_eq(drill_options.size(), expected_train_count, "Barracks drills every soldier it trains (never Worker)")
	var drill_ids: Array[StringName] = []
	for option: Dictionary in drill_options:
		var unit_id: StringName = StringName(str(option.get("unit_id", &"")))
		drill_ids.append(unit_id)
		assert_true(unit_id != &"unit.worker", "Workers cannot be drilled")
		assert_eq(int(option.get("building_entity_id", 0)), building_entity_id)
		assert_eq(StringName(str(option.get("building_id", &""))), &"building.barracks")
		assert_eq(StringName(str(option.get("building_name", ""))), &"Barracks")
		assert_eq(option.get("cost"), world.call("get_drill_cost", unit_id), "discounted drill cost per unit")
		assert_almost_eq(float(option.get("time", 0.0)), float(world.call("get_drill_time", unit_id)), 0.001)
	for required_id: StringName in barracks_train_ids:
		assert_true(drill_ids.has(required_id), "Barracks drill list missing %s" % required_id)
	# 3 specialize + 3 Tier I drill = 6 tiles fit on a single Worker page; paging covers them all.
	var seen_specs: int = 0
	var seen_drills: int = 0
	for page_index: int in range(menu.get_page_count()):
		menu.turn_page(page_index - menu.get_page())
		seen_specs += hud.get_specialize_buttons().size()
		seen_drills += hud.get_drill_buttons().size()
	menu.turn_page(-menu.get_page())
	assert_eq(seen_specs, expected_spec_count, "all specialize tiles rendered across Worker pages")
	assert_eq(seen_drills, expected_train_count, "all Barracks drill tiles rendered across Worker pages")
	assert_true(hud.find_children("*", "ScrollContainer", true, false).is_empty(), "no ScrollContainer in the HUD")
	assert_null(hud.get_drill_button(building_entity_id, &"unit.worker"))

	var spearman_button: Button = hud.get_drill_button(building_entity_id, &"unit.spearman")
	_assert_square_icon_tile(spearman_button, "drill spearman")
	if spearman_button != null:
		assert_eq(StringName(str(spearman_button.get_meta(&"icon_key", &""))), &"unit.spearman")
		assert_eq(StringName(str(spearman_button.get_meta(&"unit_id", &""))), &"unit.spearman")
		assert_eq(int(spearman_button.get_meta(&"building_id", 0)), building_entity_id)
		assert_eq(int(spearman_button.get_meta(&"building_entity_id", 0)), building_entity_id)
		assert_eq(StringName(str(spearman_button.get_meta(&"building_definition_id", &""))), &"building.barracks")
		assert_true(spearman_button.tooltip_text.contains("Drill at Barracks"), "drill tooltip names the host building")
	# Age-locked drills stay visible but dimmed with a lock cue and ignore clicks.
	var axeman_button: Button = hud.get_drill_button(building_entity_id, &"unit.axeman")
	assert_not_null(axeman_button, "age-locked Axeman drill tile stays visible")
	if axeman_button != null:
		assert_true(axeman_button.disabled, "age-locked drill tile disabled")
		assert_true(axeman_button.modulate.r < 0.75, "age-locked drill tile visibly dimmed")
		assert_true(axeman_button.tooltip_text.contains("Requires"), "age-locked drill tooltip names the unlocking age")
		var lock_icon: TextureRect = axeman_button.get_node_or_null(^"LockIcon") as TextureRect
		assert_true(lock_icon != null and lock_icon.visible, "age-locked drill tile shows lock cue")
	assert_false(hud.press_drill_button(building_entity_id, &"unit.axeman"), "dimmed age-locked drill ignores click")
	assert_eq(
		hud.get_drill_button_text(building_entity_id, &"unit.spearman"),
		_drill_button_text(world, &"unit.spearman", "Barracks")
	)
	assert_eq(
		hud.get_drill_button_text(building_entity_id, &"unit.axeman"),
		_drill_button_text(world, &"unit.axeman", "Barracks")
	)
	assert_eq(
		hud.get_drill_button_text(building_entity_id, &"unit.militia"),
		_drill_button_text(world, &"unit.militia", "Barracks")
	)

	# Click Drill Spearman: discounted cost, Worker consumed, queue marked as drill.
	var spearman_drill_cost: Dictionary = world.call("get_drill_cost", &"unit.spearman") as Dictionary
	assert_true(hud.press_drill_button(building_entity_id, &"unit.spearman"))
	_assert_resources(
		world,
		120 - int(spearman_drill_cost.get(&"wood", 0)),
		100 - int(spearman_drill_cost.get(&"stone", 0)),
		100 - int(spearman_drill_cost.get(&"gold", 0)),
		"after Drill Spearman"
	)
	assert_eq(hud.get_feedback_text(), "Worker entered Barracks for drill: Spearman.")
	assert_false(hud.is_feedback_error())
	await get_scene_tree().process_frame
	assert_null(world.call("get_entity_by_id", worker_id), "drilled Worker is removed from the world")
	assert_true(match_scene.get_selection().is_empty(), "drilled Worker leaves the selection")
	assert_false(hud.is_command_menu_visible(), "CommandMenu hides with no selection")
	assert_true(hud.get_selection_text().begins_with("No selection"))
	var entries: Array = world.call("get_production_queue_entries", building_entity_id)
	assert_eq(entries.size(), 1)
	assert_eq(StringName(str((entries[0] as Dictionary).get("unit_id", &""))), &"unit.spearman")
	assert_true(bool((entries[0] as Dictionary).get("is_drill", false)), "queue entry flagged as drill")

	# Selecting the Barracks keeps every full-cost Train tile and marks the drill queue.
	match_scene.get_camera_rig().set_focus_immediate(site.global_position)
	await get_scene_tree().process_frame
	controller.handle_select(controller.get_entity_screen_point(site))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_false(hud.is_build_bar_visible(), "building selection closes the worker context")
	assert_true(hud.is_train_panel_visible(), "building selection opens the Train page")
	var train_ids: Array[StringName] = hud.get_train_button_ids()
	assert_eq(train_ids.size(), expected_train_count, "Barracks exposes every direct-train tile")
	for required_id: StringName in barracks_train_ids:
		assert_true(train_ids.has(required_id), "Train tiles missing %s" % required_id)
		assert_eq(hud.get_train_button_text(required_id), _train_button_text(world, required_id), "full-cost label for %s" % required_id)
	assert_eq(hud.get_queue_text(), "Spearman drill 0%", "queue marks drill entries")
	assert_almost_eq(hud.get_progress_value(), 0.0, 0.001)
	_assert_hud_layout_clean(hud, "building train panel all units")

	# Direct training still works next to the drill entry (full cost); Militia
	# is a different Tier I unit, so its tile is not the active drill queue row.
	var militia_cost: Dictionary = _unit_cost(world, &"unit.militia")
	assert_true(hud.press_train_button(&"unit.militia"))
	_assert_resources(
		world,
		120 - int(spearman_drill_cost.get(&"wood", 0)) - int(militia_cost.get(&"wood", 0)),
		100 - int(spearman_drill_cost.get(&"stone", 0)) - int(militia_cost.get(&"stone", 0)),
		100 - int(spearman_drill_cost.get(&"gold", 0)) - int(militia_cost.get(&"gold", 0)),
		"after direct Militia queue"
	)
	var mixed: Array = world.call("get_production_queue_entries", building_entity_id)
	assert_eq(mixed.size(), 2)
	assert_true(bool((mixed[0] as Dictionary).get("is_drill", false)))
	assert_false(bool((mixed[1] as Dictionary).get("is_drill", true)))
	assert_eq(StringName(str((mixed[1] as Dictionary).get("unit_id", &""))), &"unit.militia")
	match_scene.refresh_hud()
	assert_eq(hud.get_queue_text(), "Spearman drill 0%  ×2")

	# Drill finishes in 0.7 x train time, not the full direct train time.
	var drill_time: float = float(world.call("get_drill_time", &"unit.spearman"))
	var spearman_train_time: float = float(world.call("get_unit_definition", &"unit.spearman").get("train_time_seconds"))
	assert_almost_eq(drill_time, spearman_train_time * 0.7, 0.001, "Spearman drill time is 70% of train time")
	world.call("advance", drill_time * 0.5)
	match_scene.refresh_hud()
	assert_true(hud.get_queue_text().begins_with("Spearman drill 50%"), "drill progress in queue text")
	assert_almost_eq(hud.get_progress_value(), 0.5, 0.05)
	var remaining_time: float = _advance_until(
		world,
		func() -> bool: return (world.call("get_production_queue_entries", building_entity_id) as Array).size() <= 1,
		drill_time * 0.6 + 1.0
	)
	assert_true(remaining_time > 0.0, "drill entry should complete")
	match_scene.refresh_hud()
	assert_eq(hud.get_feedback_text(), "Drill complete: Spearman.")
	assert_false(hud.is_feedback_error())
	var post_entries: Array = world.call("get_production_queue_entries", building_entity_id)
	assert_eq(post_entries.size(), 1)
	assert_false(bool((post_entries[0] as Dictionary).get("is_drill", true)), "only direct Militia remains")
	assert_eq(StringName(str((post_entries[0] as Dictionary).get("unit_id", &""))), &"unit.militia")
	var display_names: Array[String] = []
	for unit: Variant in world.call("get_units", PLAYER):
		display_names.append(str(unit.call("get_display_name")))
	assert_eq(display_names.size(), 4, "Worker + Militia + hero + drilled Spearman")
	assert_true(display_names.has("Spearman"), "drilled Spearman spawned")
	assert_eq(hud.get_population_text(), "Population 3 / 20")
	assert_true(hud.get_queue_text().begins_with("Militia"), "direct training continues after drill")
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	_assert_hud_layout_clean(hud, "building train panel after drill")


func test_worker_panel_scrolls_multiple_buildings_and_specialized_workers_stay_drillable() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var workers: Array = _workers(world)
	var worker_a: Variant = workers[0]
	var worker_b: Variant = workers[1]
	var worker_b_id: int = int(worker_b.get("entity_id"))
	var barracks: Variant = await _place_barracks(match_scene, worker_a)
	if barracks == null:
		return
	var barracks_id: int = int(barracks.get("entity_id"))

	# Build an Archery Range with the remaining resources.
	controller.handle_select(controller.get_entity_screen_point(worker_a))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	assert_true(hud.press_build_button(&"building.archery_range"))
	var valid_screen: Vector2 = _find_valid_placement_screen(match_scene, &"building.archery_range")
	assert_true(valid_screen.x >= 0.0, "test needs a valid open point for the Archery Range")
	var placed: Dictionary = controller.place_active_building(valid_screen)
	assert_true(bool(placed.get("ok", false)), "Archery Range placement should succeed")
	var archery: Variant = placed.get("building")
	if archery == null:
		return
	var archery_id: int = int(archery.get("entity_id"))
	var second_build_time: float = _advance_until(
		world, func() -> bool: return bool(archery.call("is_constructed")), 45.0
	)
	assert_true(second_build_time > 0.0, "Archery Range should finish construction")
	var barracks_cost: Dictionary = _building_cost(world, &"building.barracks")
	var archery_cost: Dictionary = _building_cost(world, &"building.archery_range")
	var after_two_builds := {
		&"wood": 200 - int(barracks_cost.get(&"wood", 0)) - int(archery_cost.get(&"wood", 0)),
		&"stone": 100 - int(barracks_cost.get(&"stone", 0)) - int(archery_cost.get(&"stone", 0)),
		&"gold": 100 - int(barracks_cost.get(&"gold", 0)) - int(archery_cost.get(&"gold", 0)),
	}
	_assert_resources(
		world, int(after_two_builds[&"wood"]), int(after_two_builds[&"stone"]), int(after_two_builds[&"gold"]),
		"build/drill balance check"
	)
	# Add three more Tier I Barracks (fixture grant covers their cost) so the
	# combined Worker drill roster exceeds the 16-tile page and exercises paging.
	var extra_barracks_count: int = 3
	var extra_wood_grant: int = extra_barracks_count * int(barracks_cost.get(&"wood", 0)) + 60
	var fixture_inventory: ResourceInventory = (world.call("get_economy") as Dictionary)[PLAYER] as ResourceInventory
	fixture_inventory.add(&"wood", extra_wood_grant)
	for _extra: int in range(extra_barracks_count):
		var extra_barracks: Variant = await _place_barracks(match_scene, worker_a)
		assert_not_null(extra_barracks, "extra Tier I Barracks placed for paging fixture")
	after_two_builds[&"wood"] = int(after_two_builds[&"wood"]) + extra_wood_grant - extra_barracks_count * int(barracks_cost.get(&"wood", 0))
	# Generic Worker pages through every Barracks + Archery Range drill tile (no scrolling).
	var expected_drill_total: int = (
		_train_ids_for(world, &"building.barracks").size() * (1 + extra_barracks_count)
		+ _train_ids_for(world, &"building.archery_range").size()
	)
	assert_greater(float(expected_drill_total), 13.0, "multiple buildings provide more drill tiles than one page holds")
	controller.handle_select(controller.get_entity_screen_point(worker_b))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	hud.select_command_tab(&"worker")
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(hud.is_command_menu_visible())
	assert_eq(menu.get_active_tab(), &"worker", "Worker page active")
	assert_eq(hud.get_drill_options().size(), expected_drill_total, "Barracks + Archery Range drill options")
	assert_true(hud.find_children("*", "ScrollContainer", true, false).is_empty(), "no ScrollContainer in the HUD")
	assert_greater(float(menu.get_page_count()), 1.0, "long Worker page pages across multiple pages")
	var paged_drills: int = 0
	for page_index: int in range(menu.get_page_count()):
		menu.turn_page(page_index - menu.get_page())
		paged_drills += hud.get_drill_buttons().size()
	menu.turn_page(-menu.get_page())
	assert_eq(paged_drills, expected_drill_total, "paging reaches every drill tile")
	var archer_tile_id: String = "drill:%d:unit.archer" % archery_id
	var archer_page: int = _page_of_tile(menu, archer_tile_id)
	assert_greater(float(archer_page), -1.0, "Archery Range drill tile exists on some page")
	if archer_page >= 0:
		menu.turn_page(archer_page - menu.get_page())
		var archer_button: Button = menu.get_tile_button(archer_tile_id)
		_assert_square_icon_tile(archer_button, "drill archer")
		if archer_button != null:
			assert_eq(StringName(str(archer_button.get_meta(&"building_definition_id", &""))), &"building.archery_range")
			assert_eq(int(archer_button.get_meta(&"building_id", 0)), archery_id)
		menu.turn_page(-menu.get_page())
	assert_eq(
		hud.get_drill_button_text(archery_id, &"unit.archer"),
		_drill_button_text(world, &"unit.archer", "Archery Range")
	)
	assert_greater(float(_page_of_tile(menu, "drill:%d:unit.spearman" % barracks_id)), -1.0, "Tier I Barracks drill tiles remain")
	var minimap_rect: Rect2 = hud.get_minimap().get_global_rect()
	assert_almost_eq(menu.get_global_rect().size.y, minimap_rect.size.y, 1.0, "Worker menu matches the minimap band height")
	_assert_hud_layout_clean(hud, "worker page with many drill options")

	# Specializing hides Specialize tiles but keeps Drill tiles (specialized can be drilled).
	# Farmer costs 5 wood + 5 stone + 15 gold.
	menu.turn_page(-menu.get_page())
	assert_true(hud.press_specialize_button(&"worker.farmer"))
	assert_eq(hud.get_selection_title(), "Farmer", "specializing updates the selection title")
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(menu.get_active_tab(), &"worker", "Farmer stays on the Worker page")
	assert_true(hud.get_specialize_buttons().is_empty(), "specialized Worker hides Specialize tiles")
	var drill_after: int = 0
	for page_index: int in range(menu.get_page_count()):
		menu.turn_page(page_index - menu.get_page())
		drill_after += hud.get_drill_buttons().size()
	menu.turn_page(-menu.get_page())
	assert_eq(drill_after, expected_drill_total, "Drill remains available for a specialized Worker")
	_assert_hud_layout_clean(hud, "specialized worker drill-only panel")

	# Drain gold/food with two direct Militia so the Militia drill becomes unaffordable.
	var farmer_cost: Dictionary = world.call("get_worker_specialization_cost", &"worker.farmer") as Dictionary if world.has_method("get_worker_specialization_cost") else {}
	if farmer_cost.is_empty():
		farmer_cost = {&"wood": 5, &"stone": 5, &"gold": 15}
	var after_farmer := {
		&"wood": int(after_two_builds[&"wood"]) - int(farmer_cost.get(&"wood", 0)),
		&"stone": int(after_two_builds[&"stone"]) - int(farmer_cost.get(&"stone", 0)),
		&"gold": int(after_two_builds[&"gold"]) - int(farmer_cost.get(&"gold", 0)),
	}
	for _index: int in range(2):
		var train_result: Dictionary = world.call("request_train", PLAYER, barracks_id, &"unit.militia") as Dictionary
		assert_true(bool(train_result.get("ok", false)), "direct Militia queue for affordability drain")
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var militia_cost: Dictionary = _unit_cost(world, &"unit.militia")
	after_farmer[&"gold"] = int(after_farmer[&"gold"]) - 2 * int(militia_cost.get(&"gold", 0))
	var militia_drill_cost: Dictionary = world.call("get_drill_cost", &"unit.militia") as Dictionary
	var expected_missing_food: int = int(militia_drill_cost.get(&"food", 0)) - (100 - 2 * int(militia_cost.get(&"food", 0)))
	assert_greater(float(expected_missing_food), 0.0, "fixture leaves the Militia drill short on food")
	# Unaffordable drill is dimmed/disabled: clicks emit nothing and cost nothing.
	var entries_before: Array = world.call("get_production_queue_entries", barracks_id)
	var militia_tile_id: String = "drill:%d:unit.militia" % barracks_id
	var militia_page: int = _page_of_tile(menu, militia_tile_id)
	assert_greater(float(militia_page), -1.0, "militia drill tile exists on some page")
	if militia_page >= 0:
		menu.turn_page(militia_page - menu.get_page())
		var militia_button: Button = menu.get_tile_button(militia_tile_id)
		assert_not_null(militia_button)
		if militia_button != null:
			assert_true(militia_button.disabled, "unaffordable drill tile is non-clickable")
			assert_true(militia_button.modulate.r < 0.9, "unaffordable drill tile is dimmed (%s)" % militia_button.modulate)
			assert_true((militia_button.get_node(^"LockIcon") as TextureRect).visible, "dimmed drill tile shows a lock cue")
			assert_true(
				militia_button.tooltip_text.contains("Need %d food" % expected_missing_food),
				"tooltip carries the short resource reason (%s)" % militia_button.tooltip_text
			)
		menu.turn_page(-menu.get_page())
	var feedback_before: String = hud.get_feedback_text()
	assert_false(hud.press_drill_button(barracks_id, &"unit.militia"), "dimmed drill tile ignores presses")
	assert_eq(hud.get_feedback_text(), feedback_before, "dimmed drill click emits no toast")
	assert_not_null(world.call("get_entity_by_id", worker_b_id), "ignored drill must not consume the Worker")
	assert_true(match_scene.get_selection().get_primary() == worker_b, "Worker stays selected after ignored click")
	assert_true(hud.is_command_menu_visible(), "CommandMenu stays open after ignored click")
	assert_eq(menu.get_active_tab(), &"worker", "Worker page stays open after ignored click")
	_assert_resources(
		world, int(after_farmer[&"wood"]), int(after_farmer[&"stone"]), int(after_farmer[&"gold"]),
		"build/drill balance check"
	)
	assert_eq((world.call("get_production_queue_entries", barracks_id) as Array).size(), entries_before.size())


func test_building_train_panel_directly_trains_new_roster_unit_at_full_cost() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var worker: Variant = _workers(world)[0]
	var site: Variant = await _place_barracks(match_scene, worker)
	if site == null:
		return
	match_scene.get_camera_rig().set_focus_immediate(site.global_position)
	await get_scene_tree().process_frame
	controller.handle_select(controller.get_entity_screen_point(site))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(hud.is_train_panel_visible())
	var expected_train_count: int = _train_ids_for(world, &"building.barracks").size()
	assert_eq(hud.get_train_button_ids().size(), expected_train_count)
	_assert_hud_layout_clean(hud, "building train panel with new roster")

	# Spearman is unlocked in the starting Outpost age (Man-at-Arms needs the Castle age).
	var spearman_cost: Dictionary = _unit_cost(world, &"unit.spearman")
	assert_true(hud.press_train_button(&"unit.spearman"))
	_assert_resources(
		world,
		200 - int(_building_cost(world, &"building.barracks").get(&"wood", 0)) - int(spearman_cost.get(&"wood", 0)),
		100 - int(_building_cost(world, &"building.barracks").get(&"stone", 0)) - int(spearman_cost.get(&"stone", 0)),
		100 - int(_building_cost(world, &"building.barracks").get(&"gold", 0)) - int(spearman_cost.get(&"gold", 0)),
		"full Spearman definition cost"
	)
	var entries: Array = world.call("get_production_queue_entries", int(site.get("entity_id")))
	assert_eq(entries.size(), 1)
	assert_eq(StringName(str((entries[0] as Dictionary).get("unit_id", &""))), &"unit.spearman")
	assert_false(bool((entries[0] as Dictionary).get("is_drill", true)), "direct train is not a drill entry")
	assert_eq(hud.get_feedback_text(), "Training Spearman.")
	assert_false(hud.is_feedback_error())
	match_scene.refresh_hud()
	assert_eq(hud.get_queue_text(), "Spearman 0%")
	assert_false(hud.get_queue_text().contains("drill"))

	var train_time: float = _advance_until(
		world,
		func() -> bool: return (world.call("get_production_queue_entries", int(site.get("entity_id"))) as Array).is_empty(),
		17.0
	)
	assert_true(train_time > 0.0, "Spearman should finish direct training")
	match_scene.refresh_hud()
	assert_eq(hud.get_feedback_text(), "Spearman trained.")
	assert_eq(world.call("get_units", PLAYER).size(), 5, "two Workers + Militia + hero + Spearman")
	var display_names: Array[String] = []
	for unit: Variant in world.call("get_units", PLAYER):
		display_names.append(str(unit.call("get_display_name")))
	assert_true(display_names.has("Spearman"), "Spearman spawned from direct training")
	assert_eq(hud.get_population_text(), "Population 4 / 20", "Spearman costs 1 population")
	assert_eq(hud.get_queue_text(), "Queue empty")
	assert_almost_eq(hud.get_progress_value(), 0.0, 0.001)


func _bounding_rect(points: Array[Vector2]) -> Rect2:
	if points.is_empty():
		return Rect2()
	var top_left: Vector2 = points[0]
	var bottom_right: Vector2 = points[0]
	for point: Vector2 in points:
		top_left = Vector2(minf(top_left.x, point.x), minf(top_left.y, point.y))
		bottom_right = Vector2(maxf(bottom_right.x, point.x), maxf(bottom_right.y, point.y))
	return Rect2(top_left, bottom_right - top_left)


## Grid tiles follow SkirmishCommandMenuTiles: 76-80 px wide x 84 px tall with
## a dedicated render slot (cached 3D building thumbnail or 2D icon fallback)
## and a visible name row beneath it. Standalone square controls outside the
## grid (e.g. the HUD toggle slot) keep the legacy 48 px Button.icon layout.
func _assert_square_icon_tile(button: Button, label: String) -> void:
	assert_not_null(button, "%s tile exists" % label)
	if button == null:
		return
	var render: TextureRect = button.get_node_or_null(^"TileRender") as TextureRect
	if render != null:
		var tile_rect: Rect2 = button.get_global_rect()
		var min_width: float = SkirmishCommandMenuTiles.MIN_TILE_WIDTH
		var max_width: float = SkirmishCommandMenuTiles.MAX_TILE_WIDTH
		var height: float = SkirmishCommandMenuTiles.TILE_HEIGHT
		assert_true(
			button.custom_minimum_size.x >= min_width - 0.5 and button.custom_minimum_size.x <= max_width + 0.5,
			"%s tile width %.1f is inside %.0f-%.0f" % [label, button.custom_minimum_size.x, min_width, max_width]
		)
		assert_almost_eq(button.custom_minimum_size.y, height, 0.5, "%s tile height is %.0f" % [label, height])
		assert_true(render.expand_mode == TextureRect.EXPAND_IGNORE_SIZE, "%s tile expands its render slot" % label)
		assert_true(render.mouse_filter == Control.MOUSE_FILTER_IGNORE, "%s render slot ignores mouse" % label)
		assert_not_null(render.texture, "%s tile has a render texture" % label)
		if render.texture != null:
			assert_true(render.texture.get_width() >= 44, "%s render texture has a usable size" % label)
		assert_null(button.icon, "%s tile does not use the 2D Button.icon channel" % label)
		assert_true(tile_rect.encloses(render.get_global_rect()), "%s render slot sits inside the tile" % label)
		var name_label: Label = button.get_node_or_null(^"NameLabel") as Label
		assert_not_null(name_label, "%s tile has a name label" % label)
		if name_label != null:
			assert_true(name_label.visible, "%s name label is visible" % label)
			assert_false(name_label.text.strip_edges().is_empty(), "%s name label is not empty" % label)
			assert_true(tile_rect.encloses(name_label.get_global_rect()), "%s name label sits inside the tile" % label)
			assert_true(name_label.get_global_rect().position.y >= render.get_global_rect().end.y - 0.5, "%s name label sits under the render" % label)
		assert_eq(button.text, "", "%s tile uses render + name row instead of raw text" % label)
		assert_false(button.tooltip_text.strip_edges().is_empty(), "%s tile has descriptive tooltip" % label)
		return
	assert_eq(button.custom_minimum_size.x, button.custom_minimum_size.y, "%s tile is square" % label)
	assert_greater(button.custom_minimum_size.x, 40.0, "%s tile is large enough" % label)
	assert_true(button.expand_icon, "%s tile expands its icon" % label)
	assert_not_null(button.icon, "%s tile has an icon" % label)
	if button.icon != null:
		assert_eq(button.icon.get_size(), Vector2(48.0, 48.0), "%s icon is 48x48" % label)
		var image: Image = button.icon.get_image()
		assert_not_null(image, "%s icon has image data" % label)
		if image != null:
			assert_eq(image.get_size(), Vector2i(48, 48), "%s icon image is 48x48" % label)
	assert_eq(button.text, "", "%s tile uses icon + caption overlay instead of raw text" % label)
	assert_false(button.tooltip_text.strip_edges().is_empty(), "%s tile has descriptive tooltip" % label)


func test_square_icon_tiles_for_build_train_worker_and_focus() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var worker: Variant = _workers(world)[0]

	# Resource bar: small square icons + unchanged text getters.
	for res_key: StringName in [&"resource.wood", &"resource.stone", &"resource.gold", &"resource.food", &"resource.population"]:
		var texture: Texture2D = hud.get_resource_icon_texture(res_key)
		assert_not_null(texture, "resource icon getter works for %s" % res_key)
		if texture != null:
			assert_eq(texture.get_size(), Vector2(48.0, 48.0), "resource icon is 48x48")
	for kind: StringName in [&"wood", &"stone", &"gold", &"food", &"population"]:
		var icon_rect: TextureRect = _column_icon(hud, kind)
		assert_not_null(icon_rect, "%s column icon exists" % String(kind))
		if icon_rect != null:
			assert_not_null(icon_rect.texture, "%s column icon textured" % String(kind))
			assert_eq(icon_rect.custom_minimum_size.x, icon_rect.custom_minimum_size.y, "%s column icon is square" % String(kind))
	var res_icons: Dictionary = hud.get_resource_icons()
	for key: StringName in [&"wood", &"stone", &"gold", &"food", &"population"]:
		assert_not_null(res_icons.get(key) as Texture2D, "resource bar icon for %s" % key)
	assert_eq(hud.get_resource_text(), "Wood 200    Stone 100    Gold 100    Food 100")
	assert_eq(hud.get_food_value(), 100, "Food pool starts populated in the resource bar")
	assert_eq(hud.get_column_value_text(&"food"), "100", "food column value starts populated")
	assert_eq(hud.get_population_text(), "Population 3 / 15")

	# Worker context -> Build page by default: every buildable is a square icon tile.
	controller.handle_select(controller.get_entity_screen_point(worker))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	assert_true(hud.is_command_menu_visible(), "own Worker opens the CommandMenu")
	assert_eq(menu.get_context(), &"worker", "Worker context active")
	assert_eq(menu.get_active_tab(), &"build", "Build page default")
	assert_eq(menu.get_tiles_grid().columns, 8, "build tiles use an 8-column paged grid")
	assert_true(hud.find_children("*", "ScrollContainer", true, false).is_empty(), "no ScrollContainer in the HUD")
	var build_ids: Array[StringName] = hud.get_build_button_ids()
	var expected_build_ids: Array = world.call("get_buildable_building_ids_for_player", PLAYER) as Array
	assert_eq(build_ids.size(), expected_build_ids.size(), "player-buildable roster matches the world helper")
	var seen_build_tiles: int = 0
	for page_index: int in range(menu.get_page_count()):
		menu.turn_page(page_index - menu.get_page())
		for tile_id: String in menu.get_tile_ids():
			var button: Button = menu.get_tile_button(tile_id)
			_assert_square_icon_tile(button, "build %s" % tile_id)
			seen_build_tiles += 1
			if button == null:
				continue
			assert_eq(StringName(str(button.get_meta(&"icon_key", &""))), StringName(tile_id))
			assert_true(button.tooltip_text.contains("Cost:"), "build tooltip carries cost (%s)" % button.tooltip_text)
			assert_true(button.tooltip_text.contains(hud.get_build_button_text(StringName(tile_id)).split("\n")[0]), "build tooltip names the building")
			assert_not_null(button.get_node_or_null(^"CostStrip"), "build tile shows compact cost badges")
			assert_not_null(button.get_node_or_null(^"LockIcon"), "build tile carries a lock cue slot")
	menu.turn_page(-menu.get_page())
	assert_eq(seen_build_tiles, expected_build_ids.size(), "paging exposes every build tile")
	assert_true(hud.get_build_hint_text().contains("Worker"), "build status strip mentions Workers")
	assert_true(hud.get_build_button_text(&"building.barracks").contains("Barracks"))
	assert_true(hud.get_build_button_text(&"building.barracks").contains(SkirmishHudFormat.format_compact_cost(_building_cost(world, &"building.barracks"))))
	assert_true(hud.get_build_button_text(&"building.campfire").contains("Campfire"))
	assert_true(hud.get_build_button_text(&"building.campfire").contains(SkirmishHudFormat.format_compact_cost(_building_cost(world, &"building.campfire"))))
	assert_true(hud.get_build_button_text(&"building.wooden_wall").contains("Wooden Wall"))

	# Focus button lives in the compact CommandMenu header (icon-only, documented).
	var focus_button: Button = hud.get_focus_button()
	assert_not_null(focus_button, "focus button exists in the menu header")
	if focus_button != null:
		assert_true(focus_button.is_visible_in_tree(), "Focus button visible for an own unit")
		assert_eq(focus_button.text, "", "Focus button is icon-only")
		assert_not_null(focus_button.icon, "Focus button has an icon")
		assert_true(focus_button.tooltip_text.contains("Focus selection (Space)"))
		assert_true(menu.get_global_rect().encloses(focus_button.get_global_rect()), "Focus button sits inside the menu")
	assert_eq(hud.get_focus_button_text(), "Focus selection (Space)")

	# Train page (Barracks): square unit tiles in the paged icon grid.
	var barracks: Variant = await _place_barracks(match_scene, worker)
	if barracks == null:
		return
	match_scene.get_camera_rig().set_focus_immediate(barracks.global_position)
	await get_scene_tree().process_frame
	controller.handle_select(controller.get_entity_screen_point(barracks))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	assert_true(hud.is_train_panel_visible())
	assert_eq(menu.get_tab_ids(), [&"train", &"research", &"upgrade"], "Barracks offers Train + Research + Upgrade pages")
	var expected_train_count: int = _train_ids_for(world, &"building.barracks").size()
	var train_ids: Array[StringName] = hud.get_train_button_ids()
	assert_eq(train_ids.size(), expected_train_count, "all Barracks units are offered")
	for unit_id: StringName in train_ids:
		var button: Button = hud.get_train_button(unit_id)
		_assert_square_icon_tile(button, "train %s" % unit_id)
		if button != null:
			assert_eq(StringName(str(button.get_meta(&"icon_key", &""))), unit_id)
			assert_eq(StringName(str(button.get_meta(&"unit_id", &""))), unit_id)
			assert_true(button.tooltip_text.contains("Cost:"), "train tooltip carries cost (%s)" % button.tooltip_text)
			assert_not_null(button.get_node_or_null(^"CostStrip"), "train tile shows compact cost badges")
			assert_not_null(button.get_node_or_null(^"LockIcon"), "train tile carries a lock cue slot")
	assert_eq(hud.get_train_button_text(&"unit.militia"), _train_button_text(world, &"unit.militia"))
	assert_eq(hud.get_train_button_text(&"unit.spearman"), _train_button_text(world, &"unit.spearman"))
	assert_eq(hud.get_train_button_text(&"unit.axeman"), _train_button_text(world, &"unit.axeman"))
	var first: Button = hud.get_train_button(train_ids[0])
	var second: Button = hud.get_train_button(train_ids[1])
	assert_almost_eq(first.get_global_rect().position.y, second.get_global_rect().position.y, 0.5, "train row 1 aligned")
	assert_greater(second.get_global_rect().position.x, first.get_global_rect().position.x + 10.0, "train columns advance right")
	assert_true(menu.get_global_rect().encloses(first.get_global_rect()), "train tile sits inside the docked menu")

	# Worker page: square specialize tiles + drill tiles (paged, never scrolled).
	match_scene.get_camera_rig().set_focus_immediate(worker.global_position)
	await get_scene_tree().process_frame
	controller.handle_select(controller.get_entity_screen_point(worker))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	hud.select_command_tab(&"worker")
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(menu.get_active_tab(), &"worker", "Worker page opens")
	assert_false(hud.is_train_panel_visible(), "Worker page is not the Train page")
	var spec_ids: Array[StringName] = hud.get_specialize_button_ids()
	var expected_spec_count: int = (world.call("get_worker_specialization_ids") as Array).size()
	assert_eq(spec_ids.size(), expected_spec_count, "every world specialization has a tile")
	for spec_id: StringName in spec_ids:
		var button: Button = hud.get_specialize_button(spec_id)
		_assert_square_icon_tile(button, "specialize %s" % spec_id)
		if button != null:
			assert_eq(StringName(str(button.get_meta(&"icon_key", &""))), spec_id)
			assert_eq(StringName(str(button.get_meta(&"specialization_id", &""))), spec_id)
	assert_eq(hud.get_specialize_button_text(&"worker.farmer"), "Farmer · +60% wood")
	assert_eq(hud.get_specialize_button_text(&"worker.miner"), "Miner · +60% stone & gold")
	assert_eq(hud.get_specialize_button_text(&"worker.builder"), "Builder · +80% build speed")
	var drill_buttons: Array[Button] = hud.get_drill_buttons()
	assert_eq(drill_buttons.size(), expected_train_count, "Barracks yields all drill tiles on the Worker page")
	for button: Button in drill_buttons:
		_assert_square_icon_tile(button, "drill tile")
		assert_true(button.tooltip_text.contains("Drill at Barracks"), "drill tooltip names the host building")
	var barracks_id: int = int(barracks.get("entity_id"))
	_assert_square_icon_tile(hud.get_drill_button(barracks_id, &"unit.spearman"), "drill spearman")
	assert_eq(hud.get_drill_button_text(barracks_id, &"unit.spearman"), _drill_button_text(world, &"unit.spearman", "Barracks"))


func test_box_select_multi_select_card_orders_and_enemy_ignored() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var selection: SkirmishSelection = match_scene.get_selection()
	var workers: Array = _workers(world)
	var worker_a: Variant = workers[0]
	var worker_b: Variant = workers[1]
	var militia: Variant = _militia(world)
	var own_units: Array = [worker_a, worker_b, militia]

	# Camera on the player camp so all three own units are on screen.
	match_scene.get_camera_rig().set_focus_immediate(match_scene.get_map().get_spawn_position())
	await get_scene_tree().process_frame
	var viewport_rect := Rect2(0.0, 0.0, 1600.0, 900.0)
	var own_points: Array[Vector2] = []
	for unit: Variant in own_units:
		var screen: Vector2 = controller.get_entity_screen_point(unit)
		assert_true(viewport_rect.has_point(screen), "own unit must be on screen")
		own_points.append(screen)
	var rect: Rect2 = _bounding_rect(own_points).grow(24.0)
	assert_true(viewport_rect.encloses(rect), "box rect stays on screen")
	for card: Dictionary in _visible_hud_cards(hud):
		assert_false((card["rect"] as Rect2).intersects(rect), "box drag must start over open ground, not %s" % card["name"])

	# Sub-threshold drag behaves like a plain click (selects one unit).
	controller.handle_select_press(own_points[0], false)
	controller.handle_select_drag(own_points[0] + Vector2(4.0, 3.0))
	assert_false(controller.is_box_selecting(), "movement under 8 px is not a box drag")
	assert_eq(controller.get_box_rect(), Rect2(), "no visible box rect under threshold")
	controller.handle_select_release(own_points[0] + Vector2(4.0, 3.0), false)
	assert_eq(selection.get_count(), 1, "sub-threshold drag selects the single clicked unit")
	assert_true(selection.get_primary() == worker_a, "clicked Worker is selected")

	# Real drag: overlay appears above the world, ignores mouse, selects all boxed own units.
	controller.handle_select_press(rect.position, false)
	controller.handle_select_drag(rect.position + Vector2(40.0, 30.0))
	assert_true(controller.is_box_selecting(), "drag beyond 8 px starts box selection")
	var live_rect: Rect2 = controller.get_box_rect()
	assert_almost_eq(live_rect.position.x, rect.position.x, 0.01)
	assert_almost_eq(live_rect.size.x, 40.0, 0.01)
	assert_almost_eq(live_rect.size.y, 30.0, 0.01)
	var selection_box: Control = controller.get_selection_box()
	assert_not_null(selection_box, "SelectionBox overlay exists")
	if selection_box != null:
		assert_eq(selection_box.name, &"SelectionBox")
		assert_eq(selection_box.mouse_filter, Control.MOUSE_FILTER_IGNORE, "overlay never blocks input")
		assert_true(selection_box.visible, "overlay visible while dragging")
		assert_true(selection_box.get_parent() is CanvasLayer, "overlay lives on a CanvasLayer")
	controller.handle_select_drag(rect.end)
	controller.handle_select_release(rect.end, false)
	assert_false(controller.is_box_selecting(), "box selection ends on release")
	if selection_box != null:
		assert_false(selection_box.visible, "overlay hides after release")
	assert_eq(selection.get_count(), 3, "box selects all three own units")
	for unit: Variant in own_units:
		assert_true(bool(unit.call("is_selected")), "every boxed unit is highlighted")
		var ring: Node3D = _find_descendant(unit, "SelectionIndicator") as Node3D
		if ring != null:
			assert_true(ring.visible, "selection ring visible for boxed unit")

	# Multi-select card: composition title, summed HP, role mix and icon chips.
	var title: String = hud.get_selection_title()
	assert_true(title.begins_with("3 units · "), "multi-select title counts units: %s" % title)
	assert_true(title.contains("Worker ×2"), "composition collapses identical units: %s" % title)
	assert_true(title.contains("Militia"), "composition lists every type: %s" % title)
	var sum_current: float = 0.0
	var sum_max: float = 0.0
	for unit: Variant in own_units:
		sum_current += float(unit.call("get_health"))
		sum_max += float(unit.call("get_max_health"))
	var expected_health: String = "HP %d / %d" % [int(round(sum_current)), int(round(sum_max))]
	assert_eq(hud.get_selection_health_text(), expected_health, "multi-select health sums current/max HP")
	var status_text: String = hud.get_selection_status_text()
	assert_true(status_text.contains("Worker ×2"), "role mix counts Workers: %s" % status_text)
	assert_true(status_text.contains("Infantry"), "role mix includes Militia role: %s" % status_text)
	assert_true(status_text.contains("Focus"), "multi-select status mentions focus hint")
	# The integrated menu shows a paged icon+count summary (one tile per unit type).
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	assert_true(hud.is_command_menu_visible(), "mixed multi-select opens the CommandMenu")
	assert_eq(menu.get_context(), &"worker", "mixed selection with an own Worker keeps the worker context")
	assert_eq(menu.get_tab_ids(), [&"build", &"worker"], "mixed selection keeps Build + Worker tabs")
	assert_true(menu.get_tiles_grid().is_visible_in_tree(), "Build tiles stay in the paged grid")
	var chips: Array[Control] = hud.get_selection_chips()
	assert_eq(hud.get_selection_chip_count(), 2, "two unit-type summary entries tracked (Worker ×2 + Militia)")
	assert_eq(hud.get_selection_overflow_count(), 0, "three units do not overflow the summary")
	assert_eq(chips.size(), 0, "worker context renders tabs instead of summary tiles")
	assert_eq(menu.get_header_kicker_label().text, "Your Units", "mixed multi-select header kicker")
	assert_true(menu.get_header_name_label().text.begins_with("3 units"), "mixed multi-select header counts units")
	# Worker-free multi-selection renders the paged icon+count summary tiles.
	var extra_militia: Variant = world.call(
		"_spawn_unit", PLAYER, &"unit.militia", (militia as Node3D).global_position + Vector3(0.0, 0.0, 9.0)
	)
	assert_not_null(extra_militia, "extra Militia spawned for the summary check")
	selection.select_many([militia, extra_militia], false)
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(hud.is_command_menu_visible(), "multi-select opens the CommandMenu")
	assert_eq(menu.get_context(), &"multi", "multi-select without Workers uses the paged summary context")
	assert_eq(menu.get_tab_ids().size(), 0, "multi-select summary has no tabs")
	assert_true(menu.get_tiles_grid().is_visible_in_tree(), "summary tiles live in the paged grid")
	assert_eq(hud.get_selection_chip_count(), 1, "identical units collapse into one summary entry (Militia ×2)")
	var summary_chips: Array[Control] = hud.get_selection_chips()
	assert_eq(summary_chips.size(), 1, "one summary tile rendered")
	var militia_chip: Button = menu.get_tile_button("multi:0")
	assert_not_null(militia_chip, "militia summary tile exists")
	if militia_chip != null:
		_assert_tile_dimensions(militia_chip, "summary tile")
		var militia_render: TextureRect = militia_chip.get_node_or_null(^"TileRender") as TextureRect
		assert_true(militia_render != null, "summary tile has a render slot")
		if militia_render != null:
			assert_eq(militia_render.texture, SkirmishHudIcons.get_icon(&"unit.militia"), "militia summary icon")
		var militia_name: Label = militia_chip.get_node_or_null(^"NameLabel") as Label
		assert_true(militia_name != null and militia_name.text == "Militia", "militia summary tile shows its name")
		var militia_badge: Label = militia_chip.get_node(^"BadgeLabel") as Label
		assert_true(militia_badge.visible and militia_badge.text == "×2", "summary tile shows count ×2")
		assert_true(menu.get_global_rect().encloses(militia_chip.get_global_rect()), "summary tile sits inside the menu")
	assert_eq(hud.get_selection_overflow_count(), 0, "two units do not overflow the summary")
	assert_eq(menu.get_detail_state_label().text, "2 selected", "summary detail counts every selected unit")

	# Longer summary feeds page through the menu; overflow count surfaces in the detail line.
	selection.clear()
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	hud.set_selection_context({
		"empty": false, "kind": "multi", "owner": "own", "context_key": "multi:legacy-feed",
		"icon_key": &"action.focus", "kicker": "Your Units", "title": "8 units · Worker ×8",
		"hp_current": 360.0, "hp_max": 360.0, "health_text": "HP 360 / 360", "status": "Worker ×8",
		"has_own_worker": false, "show_focus": true,
	})
	var many_chips: Array = []
	for index: int in range(8):
		many_chips.append({"unit_id": &"unit.worker", "icon_key": &"unit.worker", "label": "Worker", "count": 1})
	hud.set_selection_chips(many_chips, 0)
	assert_eq(hud.get_selection_chip_count(), 8, "eight summary entries tracked")
	assert_eq(menu.get_context(), &"multi", "legacy chip feed renders the multi summary")
	assert_eq(menu.get_page_count(), 1, "eight summary tiles fit one page")
	assert_eq(hud.get_selection_chips().size(), 8, "all eight summary tiles rendered")
	var overflow_chips: Array = []
	for index: int in range(20):
		overflow_chips.append({"unit_id": &"unit.worker", "icon_key": &"unit.worker", "label": "Worker", "count": 1})
	hud.set_selection_chips(overflow_chips, 4)
	assert_eq(menu.get_page_count(), 2, "twenty summary entries page into two pages")
	assert_true(menu.get_detail_state_label().text.contains("20 selected"), "summary counts every selected unit (%s)" % menu.get_detail_state_label().text)
	assert_true(menu.get_detail_state_label().text.contains("+4 more"), "overflow count surfaces in the summary (%s)" % menu.get_detail_state_label().text)
	selection.select_many([workers[0], workers[1], militia], false)
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	assert_eq(hud.get_selection_chip_count(), 2, "refresh restores the real selection summary")
	assert_eq(hud.get_selection_overflow_count(), 0, "real three-unit selection has no overflow")
	assert_eq(menu.get_context(), &"worker", "worker context restored by refresh")
	assert_greater(float(menu.get_page_count()), 1.0, "worker Build roster pages instead of scrolling")
	selection.clear()
	match_scene.refresh_hud()
	await get_scene_tree().process_frame

	# Shift+box adds and dedupes; shift+empty box keeps; plain empty box clears.
	controller.handle_select(own_points[0])
	assert_eq(selection.get_count(), 1)
	controller.handle_select_press(rect.position, true)
	controller.handle_select_drag(rect.end)
	controller.handle_select_release(rect.end, true)
	assert_eq(selection.get_count(), 3, "Shift+box adds all boxed own units")
	controller.handle_select_press(rect.position, true)
	controller.handle_select_drag(rect.end)
	controller.handle_select_release(rect.end, true)
	assert_eq(selection.get_count(), 3, "Shift+box dedupes already selected units")
	var empty_rect := Rect2(600.0, 130.0, 120.0, 80.0)
	for card: Dictionary in _visible_hud_cards(hud):
		assert_false((card["rect"] as Rect2).intersects(empty_rect), "empty box sits over open ground")
	controller.handle_select_press(empty_rect.position, true)
	controller.handle_select_drag(empty_rect.end)
	controller.handle_select_release(empty_rect.end, true)
	assert_eq(selection.get_count(), 3, "Shift+empty box keeps the current selection")
	controller.handle_select_press(empty_rect.position, false)
	controller.handle_select_drag(empty_rect.end)
	controller.handle_select_release(empty_rect.end, false)
	assert_true(selection.is_empty(), "non-additive empty box clears the selection")

	# Multi-select right-click moves every selected unit.
	controller.handle_select_press(rect.position, false)
	controller.handle_select_drag(rect.end)
	controller.handle_select_release(rect.end, false)
	assert_eq(selection.get_count(), 3)
	var ground_screen: Vector2 = _find_empty_ground_screen(match_scene)
	assert_true(ground_screen.x >= 0.0, "test needs an empty ground point")
	var before_positions: Array[Vector3] = []
	for unit: Variant in own_units:
		before_positions.append(unit.global_position)
	controller.handle_command(ground_screen)
	for index: int in range(own_units.size()):
		var unit: Variant = own_units[index]
		assert_eq(unit.call("get_worker_task"), &"move", "multi-select right-click moves unit %d" % index)
		assert_true(bool(unit.call("is_moving")), "unit %d is moving after group order" % index)
	world.call("advance", 0.5)
	for index: int in range(own_units.size()):
		var unit: Variant = own_units[index]
		assert_greater(
			unit.global_position.distance_to(before_positions[index]), 0.05,
			"unit %d advances toward the group destination" % index
		)
	controller.handle_stop()

	# Enemy units are ignored by box selection (focus their camp so the whole
	# enemy force is on screen regardless of map layout tweaks). Clear the
	# selection first so the docked CommandMenu does not cover the enemy box;
	# the Shift/box checks below reselect an own Worker as needed.
	selection.clear()
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	match_scene.get_camera_rig().zoom_by(10.0)
	var enemy_units: Array = world.call("get_units", ENEMY)
	var enemy_center := Vector3.ZERO
	for enemy_unit: Variant in enemy_units:
		enemy_center += (enemy_unit as Node3D).global_position
	if not enemy_units.is_empty():
		enemy_center /= float(enemy_units.size())
	match_scene.get_camera_rig().set_focus_immediate(enemy_center)
	for _frame: int in range(5):
		await get_scene_tree().process_frame
	var camera: Camera3D = match_scene.get_camera_rig().get_camera()
	var enemy_points: Array[Vector2] = []
	for enemy_unit: Variant in enemy_units:
		var pick_point: Vector3 = controller.get_pick_point(enemy_unit)
		if camera.is_position_behind(pick_point):
			continue
		var point: Vector2 = camera.unproject_position(pick_point)
		if viewport_rect.has_point(point):
			enemy_points.append(point)
	assert_true(enemy_points.size() >= 2, "zoomed-out view shows enemy units for the box test")
	var enemy_rect: Rect2 = _bounding_rect(enemy_points).grow(10.0)
	assert_true(viewport_rect.encloses(enemy_rect), "enemy box stays on screen")
	for card: Dictionary in _visible_hud_cards(hud):
		assert_false((card["rect"] as Rect2).intersects(enemy_rect), "enemy box must not sit under %s" % card["name"])
	selection.select_only(worker_a)
	controller.handle_select_press(enemy_rect.position, true)
	controller.handle_select_drag(enemy_rect.end)
	controller.handle_select_release(enemy_rect.end, true)
	assert_eq(selection.get_count(), 1, "Shift+box over enemy units adds nothing")
	assert_true(selection.get_primary() == worker_a, "own Worker stays selected")
	for enemy_unit: Variant in world.call("get_units", ENEMY):
		assert_false(bool(enemy_unit.call("is_selected")), "enemy unit never gets a selection ring from box select")
	controller.handle_select_press(enemy_rect.position, false)
	controller.handle_select_drag(enemy_rect.end)
	controller.handle_select_release(enemy_rect.end, false)
	assert_true(selection.is_empty(), "non-additive box over only enemies clears the selection")


func test_focus_selection_space_action_hud_button_and_double_click() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var selection: SkirmishSelection = match_scene.get_selection()
	var rig: RtsCameraController = match_scene.get_camera_rig()
	var workers: Array = _workers(world)
	var worker_a: Variant = workers[0]
	var worker_b: Variant = workers[1]
	var militia: Variant = _militia(world)

	# Focus on selection: own unit centroid, clamped by rig bounds, ground height.
	controller.handle_select(controller.get_entity_screen_point(worker_a))
	assert_eq(selection.get_count(), 1)
	rig.set_focus_immediate(Vector3.ZERO)
	assert_true(match_scene.focus_on_selection(), "focus_on_selection succeeds with a selection")
	var focus: Vector3 = rig.get_focus_point()
	assert_almost_eq(focus.x, worker_a.global_position.x, 0.05, "focus x matches selected Worker")
	assert_almost_eq(focus.z, worker_a.global_position.z, 0.05, "focus z matches selected Worker")
	var ground_y: float = float(match_scene.get_map().get_ground_height(worker_a.global_position))
	assert_almost_eq(focus.y, ground_y, 0.25, "focus sits on the ground height")

	# Empty selection: returns false with error feedback and leaves the camera alone.
	selection.clear()
	rig.set_focus_immediate(Vector3.ZERO)
	assert_false(match_scene.focus_on_selection(), "focus_on_selection fails with empty selection")
	assert_true(hud.is_feedback_error(), "empty focus is an error toast")
	assert_true(hud.get_feedback_text().contains("Select units to focus on"))
	assert_almost_eq(rig.get_focus_point().x, 0.0, 0.01, "camera unchanged on failed focus")

	# HUD Focus tile emits focus_button_pressed and moves the camera.
	var focus_signals: Array[int] = []
	hud.focus_button_pressed.connect(func() -> void: focus_signals.append(1))
	controller.handle_select(controller.get_entity_screen_point(worker_b))
	rig.set_focus_immediate(Vector3.ZERO)
	assert_true(hud.press_focus_button(), "press_focus_button works")
	assert_eq(focus_signals.size(), 1, "focus tile emits focus_button_pressed")
	assert_almost_eq(rig.get_focus_point().x, worker_b.global_position.x, 0.05, "Focus tile centers on Worker B")
	assert_almost_eq(rig.get_focus_point().z, worker_b.global_position.z, 0.05)

	# Space/F action routed through the scene tree triggers focus (controller handles it).
	controller.handle_select(controller.get_entity_screen_point(worker_a))
	rig.set_focus_immediate(Vector3.ZERO)
	var focus_event := InputEventAction.new()
	focus_event.action = &"focus_selection"
	focus_event.pressed = true
	get_scene_tree().root.push_input(focus_event)
	assert_almost_eq(rig.get_focus_point().x, worker_a.global_position.x, 0.05, "Space action focuses selection via controller")

	# Direct match handler also focuses when commands are enabled, ignores when disabled.
	controller.handle_select(controller.get_entity_screen_point(worker_b))
	rig.set_focus_immediate(Vector3.ZERO)
	match_scene._unhandled_input(focus_event)
	assert_almost_eq(rig.get_focus_point().x, worker_b.global_position.x, 0.05, "match _unhandled_input focuses selection")
	controller.set_commands_enabled(false)
	selection.select_only(worker_a)
	rig.set_focus_immediate(Vector3.ZERO)
	assert_false(match_scene.focus_on_selection(), "focus is ignored while commands are disabled")
	match_scene._unhandled_input(focus_event)
	assert_almost_eq(rig.get_focus_point().x, 0.0, 0.01, "disabled commands ignore the focus action")
	controller.set_commands_enabled(true)

	# Double-click selects all own units of the same type on screen + focuses.
	var midpoint: Vector3 = (worker_a.global_position + worker_b.global_position) * 0.5
	rig.set_focus_immediate(midpoint + Vector3(2.0, 0.0, 2.0))
	await get_scene_tree().process_frame
	var point_a: Vector2 = controller.get_entity_screen_point(worker_a)
	var point_b: Vector2 = controller.get_entity_screen_point(worker_b)
	assert_true(controller.pick_entity(point_a) == worker_a, "Worker A pickable for double-click")
	var same_type: Array = controller.select_same_type_on_screen(worker_a)
	assert_eq(same_type.size(), 2, "both on-screen Workers match the Worker type")
	assert_true(same_type.has(worker_a) and same_type.has(worker_b))
	controller.handle_select_press(point_a, false)
	controller.handle_select_release(point_a, false)
	assert_eq(selection.get_count(), 1, "first click selects only Worker A")
	controller.handle_select_press(point_a, false)
	controller.handle_select_release(point_a, false)
	assert_eq(selection.get_count(), 2, "double-click selects all same-type own units on screen")
	assert_true(selection.has_entity(worker_a) and selection.has_entity(worker_b), "both Workers selected")
	assert_true(bool(worker_a.call("is_selected")) and bool(worker_b.call("is_selected")), "both rings enabled")
	assert_almost_eq(rig.get_focus_point().x, midpoint.x, 0.05, "double-click focuses centroid x")
	assert_almost_eq(rig.get_focus_point().z, midpoint.z, 0.05, "double-click focuses centroid z")
	assert_true(hud.get_selection_title().contains("Worker ×2"), "double-click updates multi-select card")

	# Double-click a unique type keeps it selected and focuses it; enemy is ignored.
	rig.set_focus_immediate(match_scene.get_map().get_spawn_position())
	await get_scene_tree().process_frame
	controller.handle_double_click(militia)
	assert_eq(selection.get_count(), 1, "single same-type unit stays the only selection")
	assert_true(selection.get_primary() == militia, "Militia selected after double-click")
	assert_almost_eq(rig.get_focus_point().x, militia.global_position.x, 0.05, "Militia double-click focuses it")
	var enemy_unit: Variant = (world.call("get_units", ENEMY) as Array)[0]
	controller.handle_double_click(enemy_unit)
	assert_eq(selection.get_count(), 1, "double-click on an enemy unit does nothing")
	assert_true(selection.get_primary() == militia, "selection unchanged by enemy double-click")


func test_minimap_wired_blips_clicks_drag_polygon_and_blocks_world_clicks() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var selection: SkirmishSelection = match_scene.get_selection()
	var rig: RtsCameraController = match_scene.get_camera_rig()
	var minimap: SkirmishMinimap = match_scene.get_minimap()
	assert_not_null(minimap, "match exposes the minimap")
	assert_true(minimap == hud.get_minimap(), "HUD and match expose the same minimap node")
	assert_eq(minimap.mouse_filter, Control.MOUSE_FILTER_STOP, "minimap consumes mouse input")
	assert_not_null(hud.get_node_or_null(^"%Minimap"), "minimap is a unique scene node")
	var map_rect: Rect2 = minimap.get_map_rect()
	assert_true(is_equal_approx(map_rect.size.x, map_rect.size.y), "minimap inner map is square")
	assert_true(map_rect.size.x >= 150.0, "minimap inner map is large enough")
	assert_true(Rect2(Vector2.ZERO, minimap.size).encloses(map_rect), "inner map fits inside the panel")

	# Blips reflect the live scenario (own/enemy units incl. heroes + town center,
	# and every live map resource node — counts derive from world selectables).
	minimap.refresh()
	var expected_counts: Dictionary = {
		"own_units": 0, "own_buildings": 0, "enemy_units": 0, "enemy_buildings": 0, "resources": 0,
	}
	for entity: Variant in world.call("get_selectables"):
		if entity.has_method("is_alive") and not bool(entity.call("is_alive")):
			continue
		var entity_kind: StringName = StringName(entity.get_entity_kind())
		var owner_id: int = int(entity.get("owner_player_id"))
		if entity_kind == &"resource_node":
			expected_counts["resources"] = int(expected_counts["resources"]) + 1
		elif entity_kind == &"unit":
			if owner_id == PLAYER:
				expected_counts["own_units"] = int(expected_counts["own_units"]) + 1
			elif owner_id == ENEMY:
				expected_counts["enemy_units"] = int(expected_counts["enemy_units"]) + 1
		elif entity_kind == &"building":
			if owner_id == PLAYER:
				expected_counts["own_buildings"] = int(expected_counts["own_buildings"]) + 1
			elif owner_id == ENEMY:
				expected_counts["enemy_buildings"] = int(expected_counts["enemy_buildings"]) + 1
	assert_eq(minimap.get_blip_counts(), expected_counts, "blip counts match live world selectables")
	var counts: Dictionary = minimap.get_blip_counts()
	var own_units: Array = world.call("get_units", PLAYER)
	var enemy_units: Array = world.call("get_units", ENEMY)
	assert_eq(int(counts.get("own_units", 0)), own_units.size(), "own unit blips match live own units")
	assert_eq(int(counts.get("own_buildings", 0)), 1)
	assert_eq(int(counts.get("enemy_units", 0)), enemy_units.size(), "enemy unit blips match live enemy units")
	assert_eq(int(counts.get("enemy_buildings", 0)), 1)
	assert_greater(float(expected_counts.get("resources", 0)), 0.0, "live map has resource nodes")
	assert_eq(int(counts.get("resources", 0)), int(expected_counts.get("resources", -1)), "resource blips cover every live node")

	# Blip data + selected flags follow the selection controller.
	var worker: Variant = _workers(world)[0]
	var worker_blip: Dictionary = {}
	for blip: Dictionary in minimap.get_last_blips():
		if (blip.get("world_position") as Vector3).is_equal_approx(worker.global_position):
			worker_blip = blip
	assert_false(worker_blip.is_empty(), "own Worker has a minimap blip")
	if not worker_blip.is_empty():
		assert_eq(StringName(str(worker_blip.get("kind", &""))), &"unit")
		assert_eq(int(worker_blip.get("owner", 0)), PLAYER)
		assert_false(bool(worker_blip.get("selected", true)), "unselected blip is not flagged")
		var expected_pos: Vector2 = minimap.world_to_minimap(worker.global_position)
		assert_true((worker_blip.get("minimap_position") as Vector2).is_equal_approx(expected_pos), "blip position maps world pos")
		var world_bounds: Rect2 = world.call("get_bounds") as Rect2
		assert_true(
			minimap.world_to_minimap(Vector3(world_bounds.position.x, 0.0, world_bounds.position.y)).is_equal_approx(map_rect.position),
			"bounds min -> map min"
		)
		assert_true(
			minimap.world_to_minimap(Vector3(world_bounds.end.x, 0.0, world_bounds.end.y)).is_equal_approx(map_rect.end),
			"bounds max -> map max"
		)
	controller.handle_select(controller.get_entity_screen_point(worker))
	minimap.refresh()
	var selected_blips: int = 0
	for blip: Dictionary in minimap.get_last_blips():
		if bool(blip.get("selected", false)):
			selected_blips += 1
			assert_true((blip.get("world_position") as Vector3).is_equal_approx(worker.global_position), "selected blip is the Worker")
	assert_eq(selected_blips, 1, "only the selected entity blip is highlighted")

	# Left-click focuses the camera on the mapped world point (bounds center = origin).
	var center: Vector2 = map_rect.get_center()
	assert_true(minimap.handle_minimap_click(center, MOUSE_BUTTON_LEFT), "left click inside map is handled")
	assert_true(minimap.minimap_to_world(center).is_equal_approx(Vector3.ZERO), "map center maps to world origin")
	var focus: Vector3 = rig.get_focus_point()
	assert_almost_eq(focus.x, 0.0, 0.1, "center click focuses world x=0")
	assert_almost_eq(focus.z, 0.0, 0.1, "center click focuses world z=0")

	# Left drag pans continuously; release stops panning.
	var drag_start: Vector2 = map_rect.position + map_rect.size * Vector2(0.40, 0.40)
	var drag_end: Vector2 = map_rect.position + map_rect.size * Vector2(0.62, 0.56)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = drag_start
	minimap._gui_input(press)
	var drag_start_focus: Vector3 = rig.get_focus_point()
	assert_almost_eq(drag_start_focus.x, minimap.minimap_to_world(drag_start).x, 0.15, "press focuses mapped point")
	var motion := InputEventMouseMotion.new()
	motion.position = drag_end
	minimap._gui_input(motion)
	var drag_focus: Vector3 = rig.get_focus_point()
	assert_almost_eq(drag_focus.x, minimap.minimap_to_world(drag_end).x, 0.15, "drag pans camera x")
	assert_almost_eq(drag_focus.z, minimap.minimap_to_world(drag_end).z, 0.15, "drag pans camera z")
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = drag_end
	minimap._gui_input(release)
	var after_release: Vector3 = rig.get_focus_point()
	var stray_motion := InputEventMouseMotion.new()
	stray_motion.position = drag_start
	minimap._gui_input(stray_motion)
	assert_true(rig.get_focus_point().is_equal_approx(after_release), "drag stops after left release")

	# Right-click orders every selected own unit to move to the mapped point.
	var workers: Array = _workers(world)
	var worker_b: Variant = workers[1]
	var militia: Variant = _militia(world)
	var group: Array = [worker, worker_b, militia]
	selection.select_many(group, false)
	assert_eq(selection.get_count(), 3)
	var order_point: Vector2 = map_rect.position + map_rect.size * Vector2(0.55, 0.45)
	var order_world: Vector3 = minimap.minimap_to_world(order_point)
	var start_positions: Array[Vector3] = []
	for unit: Variant in group:
		start_positions.append(unit.global_position)
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	right.position = order_point
	minimap._gui_input(right)
	for index: int in range(group.size()):
		var unit: Variant = group[index]
		assert_eq(unit.call("get_worker_task"), &"move", "minimap right-click moves selected unit %d" % index)
		assert_true(bool(unit.call("is_moving")), "selected unit %d receives a move order" % index)
	world.call("advance", 0.5)
	for index: int in range(group.size()):
		var unit: Variant = group[index]
		assert_greater(unit.global_position.distance_to(start_positions[index]), 0.05, "unit %d moves after minimap order" % index)
		assert_true(
			unit.global_position.distance_to(order_world) < start_positions[index].distance_to(order_world) + 0.01,
			"unit %d moves toward the minimap destination" % index
		)
	controller.handle_stop()

	# Camera footprint polygon follows the camera and stays on the inner map.
	minimap.refresh()
	var polygon: PackedVector2Array = minimap.get_view_polygon()
	assert_eq(polygon.size(), 4, "camera footprint polygon has four corners")
	var expanded_map: Rect2 = map_rect.grow(0.5)
	for corner: Vector2 in polygon:
		assert_true(expanded_map.has_point(corner), "view polygon corner lies on the minimap")
	var before_polygon: PackedVector2Array = polygon.duplicate()
	rig.set_focus_immediate(Vector3(7.0, 0.0, 6.0))
	minimap.refresh()
	var moved_polygon: PackedVector2Array = minimap.get_view_polygon()
	assert_eq(moved_polygon.size(), 4, "moved camera still yields a four-corner polygon")
	assert_false(moved_polygon[0].is_equal_approx(before_polygon[0]), "view polygon updates when the camera moves")

	# Minimap sits over the world: real clicks on it focus the camera and never leak to selection/orders.
	rig.set_focus_immediate(match_scene.get_map().get_spawn_position())
	await get_scene_tree().process_frame
	var worker_screen: Vector2 = controller.get_entity_screen_point(worker)
	controller.handle_select(worker_screen)
	assert_eq(selection.get_count(), 1)
	var minimap_center: Vector2 = minimap.get_global_rect().get_center()
	assert_true(hud._is_point_over_visible_card(minimap_center), "minimap counts as a blocking HUD card")
	var inner_center_global: Vector2 = minimap.global_position + map_rect.get_center()
	rig.set_focus_immediate(Vector3(7.0, 0.0, 6.0))
	var push_press := InputEventMouseButton.new()
	push_press.button_index = MOUSE_BUTTON_LEFT
	push_press.pressed = true
	push_press.position = inner_center_global
	push_press.global_position = inner_center_global
	get_scene_tree().root.push_input(push_press)
	var push_release := InputEventMouseButton.new()
	push_release.button_index = MOUSE_BUTTON_LEFT
	push_release.pressed = false
	push_release.position = inner_center_global
	push_release.global_position = inner_center_global
	get_scene_tree().root.push_input(push_release)
	assert_eq(selection.get_count(), 1, "minimap click does not leak into world click selection")
	assert_true(selection.get_primary() == worker, "selected Worker survives the minimap click")
	assert_almost_eq(rig.get_focus_point().x, 0.0, 0.15, "minimap click focused the world origin")
	assert_almost_eq(rig.get_focus_point().z, 0.0, 0.15, "minimap click focused the world origin z")

	# Control check: the same pushed click on open ground still reaches the world and clears selection.
	var ground_screen: Vector2 = _find_empty_ground_screen(match_scene)
	assert_true(ground_screen.x >= 0.0, "test needs an empty ground point")
	var ground_press := InputEventMouseButton.new()
	ground_press.button_index = MOUSE_BUTTON_LEFT
	ground_press.pressed = true
	ground_press.position = ground_screen
	ground_press.global_position = ground_screen
	get_scene_tree().root.push_input(ground_press)
	var ground_release := InputEventMouseButton.new()
	ground_release.button_index = MOUSE_BUTTON_LEFT
	ground_release.pressed = false
	ground_release.position = ground_screen
	ground_release.global_position = ground_screen
	get_scene_tree().root.push_input(ground_release)
	assert_true(selection.is_empty(), "pushed click on open ground reaches world selection and clears it")


func test_full_hud_layout_1600x900_with_minimap_and_all_panels() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var selection: SkirmishSelection = match_scene.get_selection()
	var minimap: SkirmishMinimap = match_scene.get_minimap()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var viewport_rect := Rect2(0.0, 0.0, 1600.0, 900.0)

	# Initial state: top cards + minimap fit cleanly; one menu band replaces old panels.
	_assert_hud_layout_clean(hud, "initial HUD with minimap")
	var minimap_rect: Rect2 = minimap.get_global_rect()
	assert_true(viewport_rect.encloses(minimap_rect), "minimap sits inside the viewport")
	assert_greater(minimap_rect.size.x, 180.0, "minimap panel is roughly 200 px wide")
	for legacy_name: String in [
		"BuildBar", "TrainPanel", "WorkerPanel", "SelectionPanel", "ProgressionCard",
		"CombatLogPanel", "ControlsCard", "ResearchOverlay", "BuildScroll", "TrainScroll",
		"WorkerScroll", "DrillScroll", "ResearchScroll", "SelectionChips",
	]:
		assert_null(hud.find_child(legacy_name, true, false), "legacy HUD node %s is gone" % legacy_name)
	assert_true(hud.find_children("*", "ScrollContainer", true, false).is_empty(), "the HUD has no ScrollContainers")
	assert_eq(hud.find_children("*", "SkirmishCommandMenu", true, false).size(), 1, "exactly one integrated CommandMenu")
	assert_false(hud.is_command_menu_visible(), "no selection keeps the CommandMenu hidden")
	assert_false(hud.is_build_bar_visible(), "no build context without a Worker")
	for kind: StringName in [&"wood", &"stone", &"gold", &"food", &"population"]:
		var icon_rect: TextureRect = _column_icon(hud, kind)
		assert_true(icon_rect != null and icon_rect.is_visible_in_tree() and icon_rect.size.x > 8.0, "%s column icon visible" % String(kind))

	# Controls help folded into the menu: open with empty selection, paged rows.
	hud.set_controls_visible(true)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(hud.is_controls_card_visible(), "controls help visible inside the menu")
	assert_true(menu.is_visible_in_tree(), "controls help renders in the CommandMenu")
	_assert_hud_layout_clean(hud, "controls help inside CommandMenu")
	var controls_text: String = ""
	for page_index: int in range(menu.get_page_count()):
		menu.turn_page(page_index - menu.get_page())
		for tile_id: String in menu.get_tile_ids():
			controls_text += "%s\n%s\n" % [
				str(menu.get_tile_data(tile_id).get("text", "")), menu.get_tile_tooltip(tile_id),
			]
	menu.turn_page(-menu.get_page())
	assert_true(controls_text.contains("Focus selection"), "controls help mentions Focus selection")
	assert_true(controls_text.contains("Box select"), "controls help mentions box select")
	hud.set_controls_visible(false)
	await get_scene_tree().process_frame
	assert_false(hud.is_command_menu_visible(), "closing controls help hides the menu with no selection")

	# Multi-select: paged summary in the docked band, clear of minimap/top cards.
	var workers: Array = _workers(world)
	selection.select_many([workers[0], workers[1], _militia(world)], false)
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(hud.get_selection_chip_count(), 2, "two type-summary entries tracked for multi-select")
	assert_eq(menu.get_context(), &"worker", "mixed multi-select keeps the worker context")
	assert_eq(menu.get_tab_ids(), [&"build", &"worker"], "mixed multi-select keeps Build + Worker tabs")
	assert_true(menu.is_visible_in_tree(), "multi-select opens the menu")
	_assert_hud_layout_clean(hud, "multi-select HUD with minimap")
	var focus_button: Button = hud.get_focus_button()
	assert_true(focus_button.is_visible_in_tree(), "Focus button visible")
	assert_true(menu.get_global_rect().encloses(focus_button.get_global_rect()), "Focus button inside the menu header")
	assert_false(menu.get_global_rect().intersects(minimap_rect), "menu stays clear of minimap")
	assert_true(menu.get_header_name_label().text.begins_with("3 units"), "header carries the composition (%s)" % menu.get_header_name_label().text)
	assert_eq(menu.get_header_kicker_label().text, "Your Units", "mixed multi-select header kicker")
	assert_true(hud.is_build_bar_visible(), "multi-select with Workers keeps the worker context")

	# Worker context: Build page fills the 216 px band right of the minimap, paged 16/page.
	controller.handle_select(controller.get_entity_screen_point(workers[0]))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(hud.is_command_menu_visible(), "Worker opens the Build page")
	assert_eq(menu.get_context(), &"worker", "Worker context")
	assert_eq(menu.get_active_tab(), &"build", "Build page default")
	assert_false(hud.is_train_panel_visible(), "Train page hidden for a Worker")
	var menu_rect: Rect2 = menu.get_global_rect()
	assert_true(viewport_rect.encloses(menu_rect), "menu inside viewport")
	assert_almost_eq(menu_rect.size.y, minimap_rect.size.y, 1.0, "menu height equals minimap height")
	assert_almost_eq(menu_rect.end.y, minimap_rect.end.y, 1.0, "menu shares minimap bottom edge")
	assert_almost_eq(menu_rect.position.y, minimap_rect.position.y, 1.0, "menu top aligns with minimap top")
	assert_almost_eq(menu_rect.position.x, minimap_rect.end.x + 10.0, 1.0, "menu sits 10 px right of the minimap")
	assert_almost_eq(menu_rect.end.x, viewport_rect.end.x - 20.0, 1.0, "menu ends at the 20 px right margin with no right slot")
	_assert_hud_layout_clean(hud, "worker build page + minimap at 1600x900")
	var build_ids: Array[StringName] = hud.get_build_button_ids()
	var expected_build_ids: Array = world.call("get_buildable_building_ids_for_player", PLAYER) as Array
	assert_eq(build_ids.size(), expected_build_ids.size(), "build roster exposes every player-buildable building")
	assert_greater(float(menu.get_page_count()), 1.0, "build roster pages instead of scrolling")
	var seen_build_tiles: int = 0
	for page_index: int in range(menu.get_page_count()):
		menu.turn_page(page_index - menu.get_page())
		for tile_id: String in menu.get_tile_ids():
			var button: Button = menu.get_tile_button(tile_id)
			assert_not_null(button, "build tile %s materialized on page %d" % [tile_id, page_index])
			seen_build_tiles += 1
			if button == null:
				continue
			_assert_tile_dimensions(button, "build tile %s" % tile_id)
			var build_name: Label = menu.get_tile_name_label(tile_id)
			assert_true(build_name != null and not build_name.text.strip_edges().is_empty(), "build tile %s shows its name" % tile_id)
			assert_true(menu_rect.encloses(button.get_global_rect()), "build tile %s inside the docked menu" % tile_id)
			assert_true(viewport_rect.encloses(button.get_global_rect()), "build tile %s inside viewport" % tile_id)
	menu.turn_page(-menu.get_page())
	assert_eq(seen_build_tiles, expected_build_ids.size(), "paging reaches every build tile")
	assert_true(menu_rect.encloses(menu.get_pager_label().get_global_rect()), "pager label inside the menu")
	assert_true(menu_rect.encloses(menu.get_pager_next_button().get_global_rect()), "pager next inside the menu")

	# Worker page with Barracks drills: 3 specialize + 8 drill tiles paged inside the same band.
	var worker: Variant = workers[0]
	var barracks: Variant = await _place_barracks(match_scene, worker)
	if barracks == null:
		return
	match_scene.get_camera_rig().set_focus_immediate(worker.global_position)
	await get_scene_tree().process_frame
	controller.handle_select(controller.get_entity_screen_point(worker))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	hud.select_command_tab(&"worker")
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(menu.get_active_tab(), &"worker", "Worker page visible for a generic Worker")
	assert_false(hud.is_train_panel_visible(), "Train page hidden while a Worker is selected")
	_assert_hud_layout_clean(hud, "worker page + minimap at 1600x900")
	assert_almost_eq(menu.get_global_rect().size.y, minimap_rect.size.y, 1.0, "Worker page keeps the minimap band height")
	assert_almost_eq(menu.get_global_rect().position.x, minimap_rect.end.x + 10.0, 1.0, "Worker page stays right of the minimap")
	var expected_drill_count: int = _train_ids_for(world, &"building.barracks").size()
	var expected_spec_count: int = (world.call("get_worker_specialization_ids") as Array).size()
	var seen_specs: int = 0
	var seen_drills: int = 0
	for page_index: int in range(menu.get_page_count()):
		menu.turn_page(page_index - menu.get_page())
		for button: Button in hud.get_specialize_buttons():
			assert_true(menu_rect.encloses(button.get_global_rect()), "specialize tile inside the menu")
			_assert_tile_dimensions(button, "specialize tile")
			seen_specs += 1
		for button: Button in hud.get_drill_buttons():
			assert_true(menu_rect.encloses(button.get_global_rect()), "drill tile inside the menu")
			_assert_tile_dimensions(button, "drill tile")
			seen_drills += 1
	menu.turn_page(-menu.get_page())
	assert_eq(seen_specs, expected_spec_count, "all specialize tiles rendered across Worker pages")
	assert_eq(seen_drills, expected_drill_count, "all Barracks drill tiles rendered across Worker pages")

	# Train page (single selected Barracks): 8 square tiles in the 8-column icon grid.
	match_scene.get_camera_rig().set_focus_immediate(barracks.global_position)
	await get_scene_tree().process_frame
	controller.handle_select(controller.get_entity_screen_point(barracks))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(hud.is_train_panel_visible(), "Train page visible for single selected Barracks")
	assert_false(hud.is_build_bar_visible(), "Worker context hidden for building selection")
	assert_eq(hud.get_selection_chip_count(), 0, "no multi summary for a single building")
	_assert_hud_layout_clean(hud, "train page + minimap at 1600x900")
	assert_almost_eq(menu.get_global_rect().size.y, minimap_rect.size.y, 1.0, "Train page keeps the minimap band height")
	assert_almost_eq(menu.get_global_rect().end.y, minimap_rect.end.y, 1.0, "Train page shares the minimap bottom edge")
	var train_ids_all: Array[StringName] = hud.get_train_button_ids()
	var expected_train_count: int = _train_ids_for(world, &"building.barracks").size()
	assert_eq(train_ids_all.size(), expected_train_count)
	var train_rects: Array[Rect2] = []
	for unit_id: StringName in train_ids_all:
		var button: Button = hud.get_train_button(unit_id)
		assert_not_null(button, "train tile %s exists on the Train page" % unit_id)
		if button == null:
			continue
		var rect: Rect2 = button.get_global_rect()
		train_rects.append(rect)
		_assert_tile_dimensions(button, "train tile %s" % unit_id)
		assert_true(menu_rect.encloses(rect), "train tile %s inside the menu" % unit_id)
		assert_true(viewport_rect.encloses(rect), "train tile %s inside viewport" % unit_id)
	for i: int in range(train_rects.size()):
		for j: int in range(i + 1, train_rects.size()):
			assert_false((train_rects[i] as Rect2).intersects(train_rects[j] as Rect2), "train tiles must not overlap")
	if train_rects.size() >= 8:
		assert_almost_eq((train_rects[0] as Rect2).position.y, (train_rects[7] as Rect2).position.y, 0.5, "eight train tiles fill row one")
		var pitch: float = (train_rects[1] as Rect2).position.x - (train_rects[0] as Rect2).position.x
		assert_greater(pitch, SkirmishCommandMenuTiles.MIN_TILE_WIDTH - 1.0, "train tile pitch clears the minimum tile width")
		assert_almost_eq((train_rects[7] as Rect2).position.x - (train_rects[0] as Rect2).position.x, 7.0 * pitch, 1.5, "train tiles keep a uniform pitch")
	# Research tab hosts only Barracks techs inside the same band.
	hud.select_command_tab(&"research")
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(menu.get_active_tab(), &"research", "Research page opens on the Barracks")
	_assert_hud_layout_clean(hud, "Barracks research page + minimap at 1600x900")
	assert_true(hud.is_train_panel_visible() == false, "Train page hidden while Research is active")
	var research_ids: Array[String] = menu.get_all_tile_ids()
	assert_greater(float(research_ids.size()), 0.0, "Barracks hosts at least one technology")
	for page_index: int in range(menu.get_page_count()):
		menu.turn_page(page_index - menu.get_page())
		for tile_id: String in menu.get_tile_ids():
			var button: Button = menu.get_tile_button(tile_id)
			if button != null:
				assert_true(menu_rect.encloses(button.get_global_rect()), "research tile %s inside the menu" % tile_id)
	menu.turn_page(-menu.get_page())

	# Mixed worker + building selection: worker context wins, Train page hides, layout stays clean.
	selection.select_many([barracks, worker], false)
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_false(hud.is_train_panel_visible(), "Train page hidden when a Worker is in the selection")
	assert_true(hud.is_build_bar_visible(), "Worker context appears when any own Worker is selected")
	_assert_hud_layout_clean(hud, "mixed building + Worker selection at 1600x900")


func _push_hud_toggle_event() -> void:
	var event := InputEventAction.new()
	event.action = &"toggle_hud"
	event.pressed = true
	get_scene_tree().root.push_input(event)


func test_hud_contextual_panels_across_selection_states_and_destroyed_building() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var selection: SkirmishSelection = match_scene.get_selection()
	var minimap: SkirmishMinimap = match_scene.get_minimap()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	assert_null(hud.find_child("BuildBar", true, false), "legacy BuildBar node is gone")

	# Empty selection: the integrated menu hides; minimap and top cards stay visible.
	assert_false(hud.is_command_menu_visible(), "empty selection hides CommandMenu")
	assert_false(hud.is_selection_panel_visible(), "legacy selection-panel query false when hidden")
	assert_false(hud.is_train_panel_visible(), "empty selection hides Train")
	assert_false(hud.is_build_bar_visible(), "empty selection hides Build")
	assert_eq(hud.get_selection_title(), "No selection", "placeholder title kept when hidden")
	assert_true(minimap.is_visible_in_tree(), "minimap visible without selection")
	_assert_hud_layout_clean(hud, "no selection")

	# Own Worker -> worker context (Build + Worker tabs), no Train.
	var workers: Array = _workers(world)
	var worker: Variant = workers[0]
	controller.handle_select(await _focus_and_pick(match_scene, worker))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(selection.get_primary() == worker, "own Worker selected")
	assert_true(hud.is_command_menu_visible(), "Worker opens the CommandMenu")
	assert_true(hud.is_selection_panel_visible(), "selection-panel alias follows the menu")
	assert_eq(menu.get_context(), &"worker", "Worker context active")
	assert_eq(menu.get_tab_ids(), [&"build", &"worker"], "Worker tabs are Build + Worker")
	assert_true(hud.is_build_bar_visible(), "Worker exposes the Build page")
	assert_false(hud.is_train_panel_visible(), "Worker hides Train")
	_assert_hud_layout_clean(hud, "own worker selected")

	# Own constructed building (Town Center) -> building context: Train + Age, no Build.
	var camp: Variant = _town_center(world, PLAYER)
	controller.handle_select(await _focus_and_pick(match_scene, camp))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(selection.get_primary() == camp, "own Town Center selected")
	assert_true(hud.is_selection_panel_visible())
	assert_eq(menu.get_context(), &"building", "own Town Center uses building context")
	assert_eq(menu.get_tab_ids(), [&"train", &"age", &"hero", &"garrison"], "Town Center hosts Train + Age + Hero + Garrison")
	assert_true(hud.is_train_panel_visible(), "Town Center defaults to the Train page")
	assert_false(hud.is_build_bar_visible(), "building hides the Worker Build page")
	_assert_hud_layout_clean(hud, "own building selected")

	# Enemy unit -> identity card only (no tabs).
	var enemy_unit: Variant = world.call("get_units", ENEMY)[0]
	controller.handle_select(await _focus_and_pick(match_scene, enemy_unit))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(selection.get_primary() == enemy_unit, "enemy unit selected")
	assert_true(hud.is_command_menu_visible(), "enemy shows the identity card")
	assert_eq(menu.get_context(), &"card", "enemy uses the card context")
	assert_eq(menu.get_tab_ids().size(), 0, "enemy card has no tabs")
	assert_eq(menu.get_header_kicker_label().text, "Enemy Unit", "enemy card kicker marked")
	assert_false(hud.is_train_panel_visible(), "enemy hides Train")
	assert_false(hud.is_build_bar_visible(), "enemy hides Build")
	_assert_hud_layout_clean(hud, "enemy unit selected")

	# Resource node -> identity card only.
	var node: Variant = _nearest_resource_node(world, camp.global_position)
	controller.handle_select(await _focus_and_pick(match_scene, node))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(selection.get_primary() == node, "resource node selected")
	assert_true(hud.is_command_menu_visible(), "resource node shows the identity card")
	assert_eq(menu.get_context(), &"card", "node uses the card context")
	assert_eq(menu.get_tab_ids().size(), 0, "node card has no tabs")
	assert_eq(menu.get_header_kicker_label().text, "Resource Node", "node card kicker marked")
	assert_false(hud.is_train_panel_visible(), "resource node hides Train")
	assert_false(hud.is_build_bar_visible(), "resource node hides Build")
	_assert_hud_layout_clean(hud, "resource node selected")

	# Deselect -> the menu hides.
	selection.clear()
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	assert_false(hud.is_command_menu_visible(), "deselect hides CommandMenu")
	assert_false(hud.is_train_panel_visible(), "deselect hides Train")
	assert_false(hud.is_build_bar_visible(), "deselect hides Build")

	# Multi-select units incl. Worker -> paged summary, worker context kept, no Train.
	selection.select_many([workers[0], workers[1], _militia(world)], false)
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(hud.is_selection_panel_visible(), "multi-select shows the menu")
	assert_eq(menu.get_context(), &"worker", "multi-select with a Worker keeps worker context")
	assert_eq(hud.get_selection_chip_count(), 2, "multi-select summary groups by unit type")
	assert_eq(menu.get_tab_ids(), [&"build", &"worker"], "multi-select with a Worker keeps worker tabs")
	assert_true(hud.is_build_bar_visible(), "multi-select with a Worker keeps Build")
	assert_false(hud.is_train_panel_visible(), "multi-select hides Train")
	_assert_hud_layout_clean(hud, "multi-select units")

	# Selected building destroyed -> menu hides on the next refresh.
	var barracks: Variant = await _place_barracks(match_scene, workers[0])
	if barracks == null:
		return
	controller.handle_select(await _focus_and_pick(match_scene, barracks))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(selection.get_primary() == barracks, "Barracks selected")
	assert_true(hud.is_selection_panel_visible())
	assert_true(hud.is_train_panel_visible(), "constructed own Barracks shows Train")
	assert_eq(menu.get_tab_ids(), [&"train", &"research", &"upgrade"], "Barracks hosts Train + Research + Upgrade")
	assert_false(hud.is_build_bar_visible(), "Barracks hides Build")
	barracks.call("get_state").call("apply_damage", 100000.0)
	var waited: float = _advance_until(
		world,
		func() -> bool: return not is_instance_valid(barracks) or not bool(barracks.call("is_alive")),
		30.0
	)
	assert_true(waited >= 0.0, "lethally damaged Barracks should die")
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(selection.is_empty(), "dead building is pruned from selection")
	assert_false(hud.is_train_panel_visible(), "destroyed building hides Train")
	assert_false(hud.is_command_menu_visible(), "destroyed building hides CommandMenu")
	assert_false(hud.is_selection_panel_visible(), "nothing selected hides the menu")
	assert_false(hud.is_build_bar_visible(), "nothing selected hides Build")


func test_hud_toggle_action_hidden_persistence_passthrough_and_restore() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var selection: SkirmishSelection = match_scene.get_selection()
	var rig: RtsCameraController = match_scene.get_camera_rig()
	var minimap: SkirmishMinimap = match_scene.get_minimap()
	var hint: Control = hud.get_hud_hidden_hint()
	var root: Control = hud.get_node(^"Root") as Control
	assert_true(match_scene.is_hud_visible(), "match HUD starts visible")
	assert_true(hud.is_hud_visible(), "hud starts visible")
	assert_not_null(hint)
	assert_false(hint.visible, "hint hidden while HUD visible")
	assert_true(minimap.is_visible_in_tree())
	for removed_name: String in ["CombatLogButton", "HelpToggleTile", "HudToggleTile"]:
		assert_null(hud.find_child(removed_name, true, false), "bottom-right button %s is removed" % removed_name)

	# Select a Worker, then the toggle_hud action hides every HUD element.
	var workers: Array = _workers(world)
	controller.handle_select(await _focus_and_pick(match_scene, workers[0]))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	assert_true(hud.is_selection_panel_visible(), "selection panel shown before hiding")
	_push_hud_toggle_event()
	assert_false(match_scene.is_hud_visible(), "toggle_hud action hides the HUD")
	assert_false(hud.is_hud_visible())
	assert_false(root.visible, "Root hidden")
	for child: Node in root.get_children():
		if child is Control:
			assert_false((child as Control).is_visible_in_tree(), "Root child %s hidden" % child.name)
	assert_false(minimap.is_visible_in_tree(), "minimap hidden with HUD")
	assert_eq(_visible_hud_cards(hud).size(), 0, "no HUD cards stay visible")
	assert_false(hud.is_selection_panel_visible(), "selection panel not visible while hidden")
	assert_true(hint.visible and hint.is_visible_in_tree(), "restore hint pill shown")
	assert_true(Rect2(0, 0, 1600, 900).encloses(hint.get_global_rect()), "hint pill inside viewport")
	assert_eq(hint.mouse_filter, Control.MOUSE_FILTER_IGNORE, "hint pill never blocks input")

	# Hidden state survives refresh, selection changes, minimap refresh and world events.
	selection.select_many([workers[0], workers[1], _militia(world)], false)
	match_scene.refresh_hud()
	minimap.refresh()
	world.call("advance", 0.2)
	hud.show_feedback("hidden toast", false)
	await get_scene_tree().process_frame
	assert_false(match_scene.is_hud_visible(), "still hidden after refresh/selection/world updates")
	assert_false(root.visible, "Root stays hidden after updates")
	assert_true(hint.visible, "hint stays visible after updates")

	# Keyboard focus action still reaches the game while the HUD is hidden.
	selection.select_only(workers[1])
	rig.set_focus_immediate(Vector3.ZERO)
	var focus_event := InputEventAction.new()
	focus_event.action = &"focus_selection"
	focus_event.pressed = true
	get_scene_tree().root.push_input(focus_event)
	assert_almost_eq(rig.get_focus_point().x, workers[1].global_position.x, 0.05, "Space focuses while HUD hidden")
	assert_false(match_scene.is_hud_visible(), "focus action does not reshow hidden HUD")

	# Entity removal (enemy unit dies) while hidden also keeps the HUD hidden.
	var enemy_units: Array = world.call("get_units", ENEMY)
	if not enemy_units.is_empty():
		enemy_units[0].call("get_state").call("apply_damage", 100000.0)
		world.call("advance", 0.2)
		match_scene.refresh_hud()
		await get_scene_tree().process_frame
		assert_false(match_scene.is_hud_visible(), "entity removal does not reshow hidden HUD")
		assert_false(root.visible, "Root stays hidden after entity removal")
		assert_true(hint.visible, "hint stays visible after entity removal")

	# Hidden HUD does not intercept mouse input (minimap click must not move camera).
	var map_center_global: Vector2 = minimap.global_position + minimap.get_map_rect().get_center()
	rig.set_focus_immediate(Vector3(7.0, 0.0, 6.0))
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = map_center_global
	press.global_position = map_center_global
	get_scene_tree().root.push_input(press)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = map_center_global
	release.global_position = map_center_global
	get_scene_tree().root.push_input(release)
	await get_scene_tree().process_frame
	assert_almost_eq(rig.get_focus_point().x, 7.0, 0.15, "hidden minimap must not receive clicks")
	assert_almost_eq(rig.get_focus_point().z, 6.0, 0.15, "hidden minimap must not receive clicks z")

	# Spend resources via the normal build flow while hidden; restore must show fresh values.
	var selection_now: SkirmishSelection = match_scene.get_selection()
	selection_now.select_only(workers[0])
	match_scene.refresh_hud()
	assert_true(hud.press_build_button(&"building.watchtower"), "build intent accepted while hidden")
	var place_screen: Vector2 = _find_valid_placement_screen(match_scene, &"building.watchtower")
	assert_true(place_screen.x >= 0.0, "test needs a valid Watchtower placement point")
	var placed: Dictionary = controller.place_active_building(place_screen)
	assert_true(bool(placed.get("ok", false)), "Watchtower placement succeeds while HUD hidden")
	if match_scene.get_build_placer().is_active():
		match_scene.get_build_placer().cancel(false)
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	assert_false(match_scene.is_hud_visible(), "build placement does not reshow hidden HUD")
	var res: Dictionary = world.call("get_player_resources", PLAYER)
	var expected_resources: String = SkirmishHudFormat.format_resources(
		int(res.get("wood", 0)), int(res.get("stone", 0)), int(res.get("gold", 0)), int(res.get("food", 0))
	)
	assert_eq(hud.get_resource_text(), expected_resources, "resources update internally while hidden")

	# Toggle back restores fresh values, minimap, selection panels and layout.
	_push_hud_toggle_event()
	assert_true(match_scene.is_hud_visible(), "toggle_hud action restores the HUD")
	assert_true(hud.is_hud_visible())
	assert_true(root.visible)
	assert_false(hint.visible, "hint hidden after restore")
	assert_true(minimap.is_visible_in_tree(), "minimap restored")
	assert_eq(hud.get_resource_text(), expected_resources, "fresh resource values after restore")
	assert_eq(hud.get_selection_title(), "Worker", "current selection title restored")
	assert_true(hud.is_selection_panel_visible(), "selection panel restored")
	assert_true(hud.is_command_menu_visible(), "CommandMenu restored for selected Worker")
	assert_true(hud.is_build_bar_visible(), "worker Build context restored for selected Worker")
	_assert_hud_layout_clean(hud, "restored HUD after hidden")

	# toggle_hud action (H / F10) hides the HUD without the removed buttons;
	# match API mirrors HUD state.
	_push_hud_toggle_event()
	assert_false(match_scene.is_hud_visible(), "toggle_hud action hides HUD via match wiring")
	assert_true(match_scene.toggle_hud(), "match.toggle_hud returns new visibility")
	assert_true(hud.is_hud_visible(), "match.toggle_hud restores HUD")
	match_scene.set_hud_visible(false)
	assert_false(hud.is_hud_visible())
	match_scene.set_hud_visible(true)
	assert_true(hud.is_hud_visible())

	# Clean HUD: controls help starts hidden; toggling opens it inside the CommandMenu.
	assert_null(hud.find_child("ControlsCard", true, false), "legacy ControlsCard is gone")
	assert_false(hud.is_controls_card_visible(), "controls help hidden by default")
	hud.set_controls_visible(true)
	assert_true(hud.is_controls_card_visible(), "controls help can be shown")
	assert_true(hud.get_command_menu().is_visible_in_tree(), "controls help renders inside the CommandMenu")
	hud.set_controls_visible(false)
	assert_false(hud.is_controls_card_visible(), "controls help can be collapsed")
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	assert_false(hud.is_controls_card_visible(), "collapsed controls help stays collapsed after refresh")
	assert_eq(hud.get_command_menu().get_context(), &"worker", "closing controls returns to the Worker context")
	selection.clear()
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	assert_false(hud.get_command_menu().is_visible_in_tree(), "no selection keeps the menu hidden again")
	selection.select_only(workers[0])
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	hud.set_controls_visible(true)
	assert_true(hud.is_controls_card_visible(), "controls help restored")
	hud.set_controls_visible(false)
	await get_scene_tree().process_frame


func test_match_end_forces_hud_visible_and_restart_restores_default_visible() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var minimap: SkirmishMinimap = match_scene.get_minimap()
	var hint: Control = hud.get_hud_hidden_hint()
	var worker: Variant = _workers(world)[0]
	controller.handle_select(await _focus_and_pick(match_scene, worker))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	assert_true(hud.is_selection_panel_visible())
	assert_true(hud.is_build_bar_visible())
	match_scene.toggle_hud()
	assert_false(match_scene.is_hud_visible(), "HUD hidden before match end")
	assert_true(hint.visible, "hint visible while hidden before match end")

	var enemy_camp: Variant = _town_center(world, ENEMY)
	enemy_camp.call("get_state").call("apply_damage", 100000.0)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(match_scene.is_match_over(), "match ends")
	assert_true(match_scene.is_hud_visible(), "match end forces HUD visible")
	assert_true(hud.is_hud_visible())
	assert_false(hint.visible, "restore hint hides at match end")
	assert_true((hud.get_node(^"Root") as Control).visible, "Root visible at match end")
	assert_true(minimap.is_visible_in_tree(), "minimap visible at match end")
	assert_true(hud.is_result_visible(), "result overlay flagged visible")
	var overlay: Control = hud.get_result_overlay()
	assert_not_null(overlay)
	if overlay != null:
		assert_true(overlay.is_visible_in_tree(), "ResultOverlay visible in tree at match end")
	assert_eq(hud.get_result_title(), "VICTORY")
	assert_false(hud.is_selection_panel_visible(), "Selection panel hidden at match end")
	assert_false(hud.is_command_menu_visible(), "CommandMenu hidden at match end")
	assert_false(hud.is_train_panel_visible(), "Train page hidden at match end")
	assert_false(hud.is_build_bar_visible(), "Build page hidden at match end")

	# Toggle action / H key still work while the match is over; restart defaults visible.
	_push_hud_toggle_event()
	assert_false(match_scene.is_hud_visible(), "toggle action works while match over")
	var h_key := InputEventKey.new()
	h_key.physical_keycode = KEY_H
	h_key.keycode = KEY_H
	h_key.pressed = true
	match_scene._unhandled_input(h_key)
	assert_true(match_scene.is_hud_visible(), "H key toggles HUD via the toggle_hud action")
	var restarts: Array[int] = [0]
	match_scene.restart_requested.connect(func() -> void: restarts[0] += 1)
	match_scene.set_hud_visible(false)
	match_scene.request_restart()
	assert_eq(restarts[0], 1, "restart still requested")
	assert_true(match_scene.is_hud_visible(), "restart request restores HUD visible by default")
	assert_false(hint.visible, "hint hidden after restart default visible")


func test_food_changed_signal_updates_bar_and_food_cost_training_spends_food() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var worker: Variant = _workers(world)[0]
	assert_eq(hud.get_food_value(), 100, "starting Food pool")
	assert_eq(hud.get_column_value_text(&"food"), "100", "food column starts at 100")

	# Food income emits food_changed -> HUD updates without touching other pools.
	world.call("deposit_resource", PLAYER, &"food", 25)
	assert_eq(hud.get_food_value(), 125, "deposit updates Food through food_changed")
	assert_eq(hud.get_resource_text(), "Wood 200    Stone 100    Gold 100    Food 125")
	assert_eq(hud.get_column_value_text(&"food"), "125", "food column follows food_changed")
	assert_eq(hud.get_column_value_text(&"wood"), "200", "wood pool untouched by food income")
	# Other players' food changes never leak into the local resource bar.
	world.call("deposit_resource", ENEMY, &"food", 40)
	assert_eq(hud.get_food_value(), 125, "enemy food income ignored")
	# refresh_hud re-reads authoritative food (incl. direct world changes).
	world.call("deposit_resource", PLAYER, &"food", 5)
	match_scene.refresh_hud()
	assert_eq(hud.get_food_value(), 130, "refresh reads authoritative food")
	_assert_resources(world, 200, 100, 100, "food deposits do not change wood/stone/gold")

	# Tavern (Feudal age, Market prerequisite) trains Mercenary whose cost includes Food.
	if not (world.call("get_buildable_building_ids") as Array).has(&"building.tavern"):
		return
	var age_cost: Dictionary = world.call("get_age_advance_cost", PLAYER) as Dictionary
	var wallet: Dictionary = world.call("get_player_resources", PLAYER) as Dictionary
	for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
		var need: int = int(age_cost.get(kind, 0))
		var have: int = int(wallet.get(kind, 0))
		if need > have:
			world.call("deposit_resource", PLAYER, kind, need - have)
	var age_started: Dictionary = world.call("request_advance_age", PLAYER) as Dictionary
	assert_true(bool(age_started.get("ok", false)), "Outpost -> Feudal age advance starts")
	var age_time: float = _advance_until(
		world,
		func() -> bool: return StringName(str(world.call("get_current_age", PLAYER))) == &"age.feudal",
		70.0
	)
	assert_true(age_time > 0.0, "Feudal age unlocks Tavern")
	# Top up pools so the prerequisite chain + Mercenary (incl. Food) stay affordable.
	world.call("deposit_resource", PLAYER, &"wood", 320)
	world.call("deposit_resource", PLAYER, &"stone", 120)
	world.call("deposit_resource", PLAYER, &"gold", 100)
	world.call("deposit_resource", PLAYER, &"food", 200)
	match_scene.get_camera_rig().set_focus_immediate(worker.global_position)
	await get_scene_tree().process_frame
	# Prerequisite chain: Resource Camp -> Market -> Tavern.
	var camp: Variant = await _place_building(match_scene, worker, &"building.resource_camp")
	if camp == null:
		return
	match_scene.get_camera_rig().set_focus_immediate(worker.global_position)
	await get_scene_tree().process_frame
	var market: Variant = await _place_building(match_scene, worker, &"building.market")
	if market == null:
		return
	match_scene.get_camera_rig().set_focus_immediate(worker.global_position)
	await get_scene_tree().process_frame
	var tavern: Variant = await _place_building(match_scene, worker, &"building.tavern")
	if tavern == null:
		return
	match_scene.get_camera_rig().set_focus_immediate(tavern.global_position)
	await get_scene_tree().process_frame
	controller.handle_select(controller.get_entity_screen_point(tavern))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(hud.is_train_panel_visible(), "Tavern shows the Train page")
	var mercenary_cost: Dictionary = _unit_cost(world, &"unit.mercenary")
	assert_greater(float(int(mercenary_cost.get(&"food", 0))), 0.0, "Mercenary definition carries a food cost")
	assert_eq(hud.get_train_button_text(&"unit.mercenary"), _train_button_text(world, &"unit.mercenary"))
	var merc_button: Button = hud.get_train_button(&"unit.mercenary")
	assert_not_null(merc_button)
	if merc_button != null:
		var strip: HFlowContainer = merc_button.get_node_or_null(^"CostStrip") as HFlowContainer
		assert_not_null(strip, "Mercenary tile carries compact resource badges")
		if strip != null:
			for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
				var amount: int = int(mercenary_cost.get(kind, 0))
				if amount <= 0:
					continue
				assert_eq(
					(strip.get_node(String("CostAmount_%s" % String(kind))) as Label).text,
					str(amount),
					"compact %s badge matches definition" % String(kind)
				)
				assert_not_null(
					strip.get_node_or_null(String("CostIcon_%s" % String(kind))),
					"%s badge carries the resource icon" % String(kind)
				)
	# Complete construction spending before training: compute current pool.
	var before: Dictionary = world.call("get_player_resources", PLAYER) as Dictionary
	assert_true(hud.press_train_button(&"unit.mercenary"), "Mercenary train request accepted")
	var after: Dictionary = world.call("get_player_resources", PLAYER) as Dictionary
	for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
		assert_eq(
			int(after.get(kind, -1)),
			int(before.get(kind, 0)) - int(mercenary_cost.get(kind, 0)),
			"Mercenary %s cost matches definition" % String(kind)
		)
	assert_eq(hud.get_food_value(), int(after.get("food", 0)), "resource bar Food follows spending signal")
	assert_eq(
		hud.get_resource_text(),
		SkirmishHudFormat.format_resources(
			int(after.get("wood", 0)), int(after.get("stone", 0)),
			int(after.get("gold", 0)), int(after.get("food", 0))
		),
		"full resource text stays in sync after food spending"
	)
	assert_true(hud.get_feedback_text().contains("Mercenary"), "training feedback names the unit")


func test_hud_layout_fits_1280x720_window_with_full_roster() -> void:
	var tree: SceneTree = get_scene_tree()
	var previous_size: Vector2i = tree.root.size
	tree.root.size = Vector2i(1280, 720)
	await tree.process_frame
	await tree.process_frame
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	assert_eq(tree.root.get_visible_rect().size, Vector2(1600.0, 900.0), "canvas_items stretch keeps 1600x900 logical layout")
	var stretch: Vector2 = tree.root.get_final_transform().get_scale()
	assert_almost_eq(stretch.x, 0.8, 0.001, "1280x720 scales logical x by 0.8")
	assert_almost_eq(stretch.y, 0.8, 0.001, "1280x720 scales logical y by 0.8")
	_assert_hud_layout_clean(hud, "initial HUD in 1280x720 window")
	var physical_rect := Rect2(0.0, 0.0, 1280.0, 720.0)
	# Worker context exercises the full docked CommandMenu at this window size.
	var workers: Array = _workers(world)
	match_scene.get_selection().select_only(workers[0])
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(menu.is_visible_in_tree(), "Worker opens the CommandMenu at 1280x720")
	_assert_hud_layout_clean(hud, "worker HUD in 1280x720 window")
	for card_name: String in [
		"TitleCard", "ResourceBar", "CommandMenu", "Minimap",
	]:
		var card: Control = hud.get_node_or_null("Root/%s" % card_name) as Control
		if card == null or not card.is_visible_in_tree():
			continue
		var logical: Rect2 = card.get_global_rect()
		var physical := Rect2(logical.position * stretch, logical.size * stretch)
		assert_true(physical_rect.encloses(physical), "%s inside physical 1280x720 (%s)" % [card_name, physical])
	var minimap_rect: Rect2 = hud.get_minimap().get_global_rect()
	var menu_rect: Rect2 = menu.get_global_rect()
	assert_almost_eq(menu_rect.position.x, minimap_rect.end.x + 10.0, 1.0, "menu sits right of minimap at 1280x720")
	assert_almost_eq(menu_rect.end.x, 1600.0 - 20.0, 1.0, "menu ends at the 20 px right margin at 1280x720")
	assert_almost_eq(menu_rect.size.y, minimap_rect.size.y, 1.0, "menu shares minimap height at 1280x720")
	var build_ids: Array[StringName] = hud.get_build_button_ids()
	var expected_build_ids: Array = world.call("get_buildable_building_ids_for_player", PLAYER) as Array
	assert_eq(build_ids.size(), expected_build_ids.size(), "paged build roster exposes all buildables")
	assert_greater(float(menu.get_page_count()), 1.0, "build roster pages at 1280x720")
	var paged_tiles: int = 0
	for page_index: int in range(menu.get_page_count()):
		menu.turn_page(page_index - menu.get_page())
		for tile_id: String in menu.get_tile_ids():
			var button: Button = menu.get_tile_button(tile_id)
			if button == null:
				continue
			paged_tiles += 1
			assert_true(menu_rect.encloses(button.get_global_rect()), "%s inside CommandMenu" % tile_id)
			_assert_tile_dimensions(button, "%s at 1280x720" % tile_id)
	menu.turn_page(-menu.get_page())
	assert_eq(paged_tiles, expected_build_ids.size(), "paging reaches every build tile")
	tree.root.size = previous_size
	await tree.process_frame
	await tree.process_frame


