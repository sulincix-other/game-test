extends "res://tests/framework/test_case.gd"
## Headless integration tests for the context mouse cursor in the real
## SkirmishMatch scene: hovered entity + selection drive the semantic cursor
## id and SVG texture, while HUD hover, pause/disabled commands, fog-hidden
## enemies, hero mode and scene exit fall back to the default arrow.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1
const ENEMY: int = 2
const R := preload("res://scripts/presentation/skirmish/skirmish_cursor_rules.gd")
const PrerequisiteFixture = preload("res://tests/fixtures/building_prerequisite_fixture.gd")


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
	return match_scene


func _town_center(world: Variant, player_id: int = PLAYER) -> Variant:
	for building: Variant in world.call("get_buildings", player_id):
		var definition: Variant = building.get("definition")
		if definition != null and StringName(str(definition.get("building_id"))) == &"building.town_center":
			return building
	return null


func _worker(world: Variant, player_id: int = PLAYER) -> Variant:
	for unit: Variant in world.call("get_units", player_id):
		if unit != null and bool(unit.call("is_worker")):
			return unit
	return null


func _soldier(world: Variant, player_id: int = PLAYER) -> Variant:
	for unit: Variant in world.call("get_units", player_id):
		if unit != null and not bool(unit.call("is_worker")):
			return unit
	return null


## Projects [param entity] to the screen with the camera focused on it.
func _hover_point(match_scene: SkirmishMatch, entity: Variant) -> Vector2:
	match_scene.get_camera_rig().set_focus_immediate((entity as Node3D).global_position)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	return match_scene.get_input_controller().get_entity_screen_point(entity)


func _stage_near(world: Variant, match_scene: SkirmishMatch, offset: Vector2) -> Vector3:
	var spawn: Vector3 = match_scene.get_map().get_spawn_position()
	return Vector3(spawn.x + offset.x, 0.0, spawn.z + offset.y)


func _stage_resource(world: Variant, match_scene: SkirmishMatch, kind: StringName, offset: Vector2, amount: int = 200, variant: StringName = &"") -> Variant:
	var point: Vector3 = _stage_near(world, match_scene, offset)
	return world.call("_spawn_resource_node", kind, amount, Vector2(point.x, point.z), variant)


func _stage_building(world: Variant, match_scene: SkirmishMatch, building_id: StringName, offset: Vector2, constructed: bool) -> Variant:
	var point: Vector3 = _stage_near(world, match_scene, offset)
	return world.call("_spawn_building", PLAYER, building_id, point, constructed)


## Points the cursor controller at [param entity] and evaluates the cursor.
func _evaluate_over(match_scene: SkirmishMatch, entity: Variant) -> StringName:
	var cursor: SkirmishCursorController = match_scene.get_cursor_controller()
	cursor.set_mouse_position_override(await _hover_point(match_scene, entity))
	return cursor.update_now()


func test_worker_hover_resource_nodes_show_tool_cursors() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var selection: SkirmishSelection = match_scene.get_selection()
	var cursor: SkirmishCursorController = match_scene.get_cursor_controller()
	assert_not_null(cursor, "match creates a cursor controller")
	if cursor == null:
		return
	cursor.set_enabled(true)
	var player_worker: Variant = _worker(world, PLAYER)
	var soldier: Variant = _soldier(world, PLAYER)
	assert_not_null(player_worker, "player starts with a worker")
	assert_not_null(soldier, "player starts with a soldier")
	if player_worker == null or soldier == null:
		return
	var tree: Variant = _stage_resource(world, match_scene, &"tree", Vector2(3.0, 3.0), 180, &"pine")
	var stone: Variant = _stage_resource(world, match_scene, &"stone", Vector2(-4.0, 2.5), 200)
	var gold: Variant = _stage_resource(world, match_scene, &"gold", Vector2(2.5, -4.0), 200)
	var berry: Variant = _stage_resource(world, match_scene, &"berry", Vector2(-3.0, -3.5), 120)
	var sheep: Variant = _stage_resource(world, match_scene, &"sheep", Vector2(5.0, -1.0), 60)
	var entities_before: int = (world.call("get_selectables") as Array).size()
	var worker_task_before: StringName = StringName(player_worker.call("get_worker_task"))

	# Nothing selected: hovering a tree is a plain move -> default arrow.
	cursor.set_mouse_position_override(await _hover_point(match_scene, tree))
	assert_eq(cursor.update_now(), R.CURSOR_DEFAULT, "no selection + tree -> default")
	assert_false(cursor.is_custom_cursor_active(), "default cursor is not custom")

	selection.select_only(player_worker)
	var tree_screen: Vector2 = await _hover_point(match_scene, tree)
	assert_true(match_scene.get_input_controller().pick_entity(tree_screen) == tree, "tree is pickable under the pointer")
	cursor.set_mouse_position_override(tree_screen)
	assert_eq(cursor.update_now(), R.CURSOR_GATHER_WOOD, "worker + tree -> gather_wood (axe)")
	assert_true(cursor.is_custom_cursor_active(), "custom cursor logically applied")
	var axe: Texture2D = cursor.get_cursor_texture(R.CURSOR_GATHER_WOOD)
	assert_not_null(axe, "axe cursor texture loads")
	if axe != null:
		assert_eq(axe.get_size(), Vector2(48.0, 48.0), "axe cursor is 48x48")
	assert_eq(cursor.get_cursor_hotspot(R.CURSOR_GATHER_WOOD), SkirmishCursorController.HOTSPOTS[R.CURSOR_GATHER_WOOD])
	assert_eq(SkirmishCursorController.last_display_cursor_id, R.CURSOR_GATHER_WOOD, "display state tracks the axe")
	var wood_stack: Variant = _stage_resource(world, match_scene, &"wood", Vector2(6.0, 4.0), 150)
	assert_eq(await _evaluate_over(match_scene, wood_stack), R.CURSOR_GATHER_WOOD, "wood stack also uses the axe")
	assert_eq(await _evaluate_over(match_scene, stone), R.CURSOR_GATHER_STONE, "worker + stone -> gather_stone (pickaxe)")
	assert_not_null(cursor.get_cursor_texture(R.CURSOR_GATHER_STONE), "pickaxe icon exists")
	assert_eq(await _evaluate_over(match_scene, gold), R.CURSOR_GATHER_STONE, "worker + gold -> gather_stone (pickaxe)")
	assert_eq(await _evaluate_over(match_scene, berry), R.CURSOR_GATHER_FOOD, "worker + berry bush -> gather_food (basket)")
	assert_not_null(cursor.get_cursor_texture(R.CURSOR_GATHER_FOOD), "basket icon exists")
	assert_eq(await _evaluate_over(match_scene, sheep), R.CURSOR_CARRY, "worker + live sheep -> carry (grab hand)")
	assert_not_null(cursor.get_cursor_texture(R.CURSOR_CARRY), "hand icon exists")

	# Soldiers cannot gather: the same hover resolves to default (move).
	selection.select_only(soldier)
	assert_eq(await _evaluate_over(match_scene, tree), R.CURSOR_DEFAULT, "soldier + tree -> default")
	assert_false(cursor.is_custom_cursor_active(), "default restores the system cursor")
	assert_eq(SkirmishCursorController.last_display_cursor_id, R.CURSOR_DEFAULT, "display state restored to default")

	# Pure presentation: hovering never issued a gather order or spawned anything.
	selection.select_only(player_worker)
	await _evaluate_over(match_scene, tree)
	assert_eq(player_worker.call("get_worker_task"), worker_task_before, "worker task untouched by cursor hover")
	assert_eq((world.call("get_selectables") as Array).size(), entities_before + 1, "only the staged wood stack was added")


func test_worker_building_hover_build_field_and_deliver_cursors() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var selection: SkirmishSelection = match_scene.get_selection()
	var cursor: SkirmishCursorController = match_scene.get_cursor_controller()
	cursor.set_enabled(true)
	var player_worker: Variant = _worker(world, PLAYER)
	var soldier: Variant = _soldier(world, PLAYER)
	var camp: Variant = _town_center(world, PLAYER)
	assert_not_null(player_worker, "own worker exists")
	assert_not_null(soldier, "own soldier exists")
	assert_not_null(camp, "own Town Center exists")
	if player_worker == null or soldier == null or camp == null:
		return
	var site: Variant = _stage_building(world, match_scene, &"building.barracks", Vector2(6.0, 6.0), false)
	var field: Variant = _stage_building(world, match_scene, &"building.field", Vector2(-6.0, 6.0), true)
	var tower: Variant = _stage_building(world, match_scene, &"building.watchtower", Vector2(6.5, -6.5), true)
	assert_not_null(site, "incomplete barracks staged")
	assert_not_null(field, "completed field staged")
	assert_not_null(tower, "completed watchtower staged")
	if site == null or field == null or tower == null:
		return
	assert_false(bool(site.call("is_constructed")), "barracks fixture is an incomplete site")
	assert_true(bool(field.call("is_field")) and bool(field.call("get_field_state").is_ready()), "field fixture is ready")

	selection.select_only(player_worker)
	assert_eq(await _evaluate_over(match_scene, site), R.CURSOR_BUILD, "worker + own incomplete site -> build (hammer)")
	assert_not_null(cursor.get_cursor_texture(R.CURSOR_BUILD), "hammer icon exists")
	assert_eq(await _evaluate_over(match_scene, field), R.CURSOR_GATHER_FOOD, "worker + ready own field -> gather_food")
	assert_eq(await _evaluate_over(match_scene, tower), R.CURSOR_DEFAULT, "worker + finished non-dropoff building -> default")

	# Delivery: only while carrying cargo the hovered drop-off accepts.
	player_worker.call("set_carried", &"wood", 7)
	assert_eq(await _evaluate_over(match_scene, camp), R.CURSOR_DELIVER, "carrying worker + own drop-off -> deliver (sack)")
	assert_not_null(cursor.get_cursor_texture(R.CURSOR_DELIVER), "sack icon exists")
	assert_eq(await _evaluate_over(match_scene, tower), R.CURSOR_DEFAULT, "carrying worker + non-dropoff building -> default")
	player_worker.call("set_carried", &"iron", 3)
	assert_eq(await _evaluate_over(match_scene, camp), R.CURSOR_DEFAULT, "cargo the drop-off refuses -> default")
	player_worker.call("set_carried", &"gold", 4)
	assert_eq(await _evaluate_over(match_scene, camp), R.CURSOR_DELIVER, "gold cargo + Town Center -> deliver")
	player_worker.call("set_carried", &"wood", 0)

	# Military-only selection never shows worker job cursors.
	selection.select_only(soldier)
	assert_eq(await _evaluate_over(match_scene, site), R.CURSOR_DEFAULT, "soldier + own incomplete site -> default")
	assert_eq(await _evaluate_over(match_scene, field), R.CURSOR_DEFAULT, "soldier + own field -> default")
	player_worker.call("set_carried", &"wood", 7)
	assert_eq(await _evaluate_over(match_scene, camp), R.CURSOR_DEFAULT, "soldier + drop-off -> default")
	player_worker.call("set_carried", &"wood", 0)


func _push_mouse(screen_position: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = screen_position
	motion.global_position = screen_position
	get_scene_tree().root.push_input(motion)
	await get_scene_tree().process_frame


## First HUD-free pointer position (no Control hovered) scanning the viewport.
func _find_free_world_point() -> Vector2:
	var root_viewport: Viewport = get_scene_tree().root
	for gy: int in range(300, 620, 40):
		for gx: int in range(520, 1100, 60):
			var point := Vector2(float(gx), float(gy))
			await _push_mouse(point)
			if root_viewport.gui_get_hovered_control() == null:
				return point
	return Vector2(-1.0, -1.0)


func test_attack_fog_ui_hover_pause_and_hero_mode() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var selection: SkirmishSelection = match_scene.get_selection()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var cursor: SkirmishCursorController = match_scene.get_cursor_controller()
	cursor.set_enabled(true)
	var player_worker: Variant = _worker(world, PLAYER)
	var camp: Variant = _town_center(world, PLAYER)
	var enemy_camp: Variant = _town_center(world, ENEMY)
	assert_not_null(player_worker, "own worker exists")
	assert_not_null(enemy_camp, "enemy Town Center exists")
	if player_worker == null or camp == null or enemy_camp == null:
		return
	var fog_on: bool = bool(world.call("is_fog_enabled"))
	if fog_on:
		# Enemy base far outside own vision: hidden by fog -> default, never sword.
		var enemy_screen: Vector2 = await _hover_point(match_scene, enemy_camp)
		assert_false(bool(world.call("is_entity_visible_to", PLAYER, enemy_camp)), "enemy base is fog-hidden")
		assert_null(controller.pick_entity(enemy_screen), "fog-hidden enemy building is not pickable")
		selection.select_only(player_worker)
		cursor.set_mouse_position_override(enemy_screen)
		assert_eq(cursor.update_now(), R.CURSOR_DEFAULT, "worker over fog-hidden enemy building -> default")
	# Enemy soldier right next to the player's camp (inside own vision).
	var spawn: Vector3 = match_scene.get_map().get_spawn_position()
	var raider: Variant = world.call("_spawn_unit", ENEMY, &"unit.militia", spawn + Vector3(2.5, 0.0, 2.0))
	assert_not_null(raider, "enemy raider spawned near own camp")
	if raider == null:
		return
	world.call("_update_visibility")
	assert_true(bool(world.call("is_entity_visible_to", PLAYER, raider)), "raider is visible inside own vision")
	selection.select_only(player_worker)
	var raider_screen: Vector2 = await _hover_point(match_scene, raider)
	assert_true(controller.pick_entity(raider_screen) == raider, "visible enemy unit is pickable")
	cursor.set_mouse_position_override(raider_screen)
	assert_eq(cursor.update_now(), R.CURSOR_ATTACK, "worker + visible enemy unit -> attack (sword)")
	assert_not_null(cursor.get_cursor_texture(R.CURSOR_ATTACK), "sword icon exists")
	assert_eq(player_worker.call("get_worker_task"), &"idle", "hovering an enemy never issues an attack order")

	# Real HUD hover: minimap under the pointer forces the default arrow.
	var minimap: SkirmishMinimap = match_scene.get_minimap()
	assert_not_null(minimap, "match has a minimap control")
	if minimap != null:
		await _push_mouse(minimap.get_global_rect().get_center())
		assert_not_null(match_scene.get_viewport().gui_get_hovered_control(), "minimap is hovered by the viewport")
		assert_eq(cursor.update_now(), R.CURSOR_DEFAULT, "UI hover beats the hovered enemy (default)")
		assert_false(cursor.is_custom_cursor_active(), "UI hover restores the system cursor")
	# Root viewport has no hovered control -> world cursor returns. In headless the
	# viewport mouse does not move, push_input clears the hovered Control properly.
	var free_point: Vector2 = await _find_free_world_point()
	assert_true(free_point.x >= 0.0, "found a HUD-free world point")
	assert_eq(cursor.update_now(), R.CURSOR_ATTACK, "leaving the HUD restores the sword cursor")

	# Pause menu / disabled commands: default arrow until resumed.
	match_scene.open_pause_menu()
	assert_false(controller.are_commands_enabled(), "pause menu disables commands")
	assert_eq(cursor.update_now(), R.CURSOR_DEFAULT, "paused match -> default")
	assert_false(cursor.is_custom_cursor_active(), "paused match restores the system cursor")
	match_scene.close_pause_menu()
	assert_true(controller.are_commands_enabled(), "closing the pause menu re-enables commands")
	assert_eq(cursor.update_now(), R.CURSOR_ATTACK, "resumed match restores the sword cursor")
	controller.set_commands_enabled(false)
	assert_eq(cursor.update_now(), R.CURSOR_DEFAULT, "disabled commands -> default")
	controller.set_commands_enabled(true)
	assert_eq(cursor.update_now(), R.CURSOR_ATTACK, "re-enabled commands -> sword")

	# Hero mode: sword while a live aim target is locked, default otherwise.
	var hero: HeroThirdPersonController = match_scene.get_hero_controller()
	assert_not_null(hero, "match has a hero controller")
	if hero != null:
		var entered: bool = hero.enter_hero_mode()
		assert_true(entered, "hero mode entered for the cursor test")
		if entered:
			assert_false(controller.are_commands_enabled(), "hero mode disables RTS commands by design")
			assert_eq(cursor.update_now(), R.CURSOR_DEFAULT, "hero mode without aim target -> default")
			assert_false(cursor.is_custom_cursor_active(), "hero mode clears the RTS world cursor")
			var hero_unit: Variant = world.call("get_hero_unit", PLAYER)
			assert_not_null(hero_unit, "local hero unit exists")
			if hero_unit != null:
				var forward: Vector3 = SkirmishHeroRules.get_forward_from_yaw(hero.get_yaw_radians())
				var base: Vector3 = (hero_unit as Node3D).global_position
				var aim_pos := Vector3(base.x + forward.x * 2.2, base.y, base.z + forward.z * 2.2)
				var aimed: Variant = world.call("_spawn_unit", ENEMY, &"unit.militia", aim_pos)
				assert_not_null(aimed, "aimed enemy staged in front of the hero")
				if aimed != null:
					var aimed_id: int = int(aimed.get("entity_id"))
					world.call("_update_visibility")
					var had_target: bool = false
					for _frame: int in range(48):
						await get_scene_tree().physics_frame
						await get_scene_tree().process_frame
						if hero.get_aim_target() == aimed_id:
							had_target = true
							break
					assert_true(had_target, "hero aim scan locks the visible enemy in front")
					assert_eq(cursor.update_now(), R.CURSOR_ATTACK, "hero mode + live aim target -> attack (sword)")
					assert_true(cursor.is_custom_cursor_active(), "hero aim target uses the custom sword cursor")
					assert_not_null(cursor.get_cursor_texture(R.CURSOR_ATTACK), "sword icon exists")
					aimed.set_physics_process(false)
					(aimed as Node3D).global_position = Vector3(
						base.x - forward.x * 30.0, base.y, base.z - forward.z * 30.0
					)
					world.call("_update_visibility")
					var cleared: bool = false
					for _frame: int in range(48):
						await get_scene_tree().physics_frame
						await get_scene_tree().process_frame
						if hero.get_aim_target() == 0:
							cleared = true
							break
					assert_true(cleared, "hero aim lock clears when the enemy leaves the cone")
					assert_eq(cursor.update_now(), R.CURSOR_DEFAULT, "hero mode without aim target -> default again")
					assert_false(cursor.is_custom_cursor_active(), "lost aim target restores the system cursor")
			hero.exit_hero_mode(&"cancel")
		assert_true(controller.are_commands_enabled(), "leaving hero mode re-enables RTS commands")
		# Exiting hero mode refocuses the RTS camera, so re-project the raider.
		assert_eq(await _evaluate_over(match_scene, raider), R.CURSOR_ATTACK, "back in RTS mode the sword cursor returns")


## First on-screen dry ground point with no entity picked under it.
func _find_empty_ground_screen(match_scene: SkirmishMatch) -> Vector2:
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var camera: Camera3D = match_scene.get_camera_rig().get_camera()
	var world: Variant = match_scene.get_world()
	for gy: int in range(300, 640, 20):
		for gx: int in range(560, 1080, 20):
			var point := Vector2(float(gx), float(gy))
			if controller.pick_entity(point) != null:
				continue
			var pick: WorldPicker.GroundPickResult = match_scene.get_world_picker().pick_ground(point)
			if pick == null or not pick.has_hit:
				continue
			if bool(world.call("is_water_position", pick.world_position.x, pick.world_position.z, 0.2)):
				continue
			if camera.is_position_behind(pick.world_position):
				continue
			return point
	return Vector2(-1.0, -1.0)


func _find_valid_build_screen(match_scene: SkirmishMatch, building_id: StringName, center: Vector3) -> Vector2:
	var world: Variant = match_scene.get_world()
	var camera: Camera3D = match_scene.get_camera_rig().get_camera()
	for ring: int in range(1, 10):
		for slot: int in range(12):
			var angle: float = TAU * float(slot) / 12.0
			var radius: float = 2.6 * float(ring)
			var candidate := Vector3(center.x + cos(angle) * radius, 0.0, center.z + sin(angle) * radius)
			var check: Variant = world.call("can_place_building", PLAYER, building_id, candidate, false)
			if not (check is Dictionary) or not bool((check as Dictionary).get("ok", false)):
				continue
			if camera.is_position_behind(candidate):
				continue
			var screen: Vector2 = camera.unproject_position(candidate)
			if screen.x < 40.0 or screen.x > 1560.0 or screen.y < 120.0 or screen.y > 780.0:
				continue
			return screen
	return Vector2(-1.0, -1.0)


func test_build_placement_rally_flag_and_exit_restore() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var selection: SkirmishSelection = match_scene.get_selection()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var cursor: SkirmishCursorController = match_scene.get_cursor_controller()
	cursor.set_enabled(true)
	var player_worker: Variant = _worker(world, PLAYER)
	var camp: Variant = _town_center(world, PLAYER)
	assert_not_null(player_worker, "own worker exists")
	assert_not_null(camp, "own Town Center exists")
	if player_worker == null or camp == null:
		return
	world.call("deposit_resource", PLAYER, &"wood", 600)
	world.call("deposit_resource", PLAYER, &"stone", 600)
	world.call("deposit_resource", PLAYER, &"gold", 300)

	# --- Build placement mode: hammer on valid ground, not-allowed on invalid.
	selection.select_only(player_worker)
	match_scene.get_camera_rig().set_focus_immediate((camp as Node3D).global_position)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var valid_screen: Vector2 = _find_valid_build_screen(match_scene, &"building.campfire", (camp as Node3D).global_position)
	assert_true(valid_screen.x >= 0.0, "found a placement-valid screen point near the Town Center")
	if valid_screen.x >= 0.0:
		assert_true(controller.begin_build_placement(&"building.campfire"), "build placement mode started")
		assert_true(controller.is_build_mode(), "input controller is in build mode")
		var preview: Dictionary = controller.update_build_preview(valid_screen)
		assert_true(bool(preview.get("ok", false)), "valid preview reported: %s" % str(preview.get("reason", &"")))
		cursor.set_mouse_position_override(valid_screen)
		assert_eq(cursor.update_now(), R.CURSOR_BUILD, "valid ghost -> build (hammer)")
		assert_not_null(cursor.get_cursor_texture(R.CURSOR_BUILD), "hammer icon exists")
		var blocked_screen: Vector2 = controller.get_entity_screen_point(camp)
		var blocked: Dictionary = controller.update_build_preview(blocked_screen)
		assert_false(bool(blocked.get("ok", true)), "Town Center center is an invalid placement")
		cursor.set_mouse_position_override(blocked_screen)
		assert_eq(cursor.update_now(), R.CURSOR_INVALID, "invalid ghost -> not-allowed cursor")
		assert_not_null(cursor.get_cursor_texture(R.CURSOR_INVALID), "not-allowed icon exists")
		cursor.set_ui_hover_override(true)
		assert_eq(cursor.update_now(), R.CURSOR_DEFAULT, "HUD hover during placement -> default")
		cursor.set_ui_hover_override(null)
		assert_eq(cursor.update_now(), R.CURSOR_INVALID, "leaving the HUD during placement -> not-allowed again")
		controller.handle_cancel()
		assert_false(controller.is_build_mode(), "placement cancelled")
		assert_eq(cursor.update_now(), R.CURSOR_DEFAULT, "leaving build mode restores hover rules (own TC, empty cargo -> default)")

	# --- Rally flag: own production building selected + empty valid ground.
	selection.select_only(camp)
	assert_eq(await _evaluate_over(match_scene, camp), R.CURSOR_DEFAULT, "rally flag never shows over an entity")
	var ground_screen: Vector2 = _find_empty_ground_screen(match_scene)
	var tree: Variant = null
	assert_true(ground_screen.x >= 0.0, "found HUD-free empty ground on screen")
	if ground_screen.x >= 0.0:
		cursor.set_mouse_position_override(ground_screen)
		assert_eq(cursor.update_now(), R.CURSOR_RALLY, "own Town Center + empty ground -> rally (flag)")
		assert_not_null(cursor.get_cursor_texture(R.CURSOR_RALLY), "flag icon exists")
		var tower: Variant = _stage_building(world, match_scene, &"building.watchtower", Vector2(-6.0, 4.0), true)
		assert_not_null(tower, "watchtower staged")
		if tower != null:
			selection.select_only(tower)
			assert_eq(cursor.update_now(), R.CURSOR_DEFAULT, "non-production building never shows the rally flag")
			selection.select_many([camp, tower])
			assert_eq(cursor.update_now(), R.CURSOR_DEFAULT, "mixed producer + non-producer never shows the flag")
		tree = _stage_resource(world, match_scene, &"tree", Vector2(4.0, 2.0), 150, &"oak")
		selection.select_many([player_worker, camp])
		assert_eq(cursor.update_now(), R.CURSOR_DEFAULT, "mixed unit + building selection keeps unit priority (no flag)")
		selection.select_only(camp)
		assert_eq(await _evaluate_over(match_scene, tree), R.CURSOR_DEFAULT, "own building + tree hover -> default (no flag)")
		cursor.set_mouse_position_override(ground_screen)
		assert_eq(cursor.update_now(), R.CURSOR_RALLY, "rally flag returns on empty ground")

	# --- Scene exit: no stale custom cursor is left behind.
	if tree == null:
		tree = _stage_resource(world, match_scene, &"tree", Vector2(4.0, 2.0), 150, &"oak")
	selection.select_only(player_worker)
	assert_eq(await _evaluate_over(match_scene, tree), R.CURSOR_GATHER_WOOD, "worker + tree -> axe before exit")
	assert_eq(SkirmishCursorController.last_display_cursor_id, R.CURSOR_GATHER_WOOD, "display state is custom before exit")
	var restores_before: int = SkirmishCursorController.display_restore_count
	match_scene.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(SkirmishCursorController.last_display_cursor_id, R.CURSOR_DEFAULT, "match exit restores the system cursor")
	assert_greater(float(SkirmishCursorController.display_restore_count), float(restores_before), "exit performed a restore")
	assert_false(is_instance_valid(cursor), "cursor controller freed with the match")
