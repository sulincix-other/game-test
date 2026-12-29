extends "res://tests/framework/test_case.gd"
## Merged Worker command-menu tab: Build + one Worker tab (no separate Plant
## tab); field actions -> repair -> specializations -> drill ordering; distinct
## glyph-only pictograms; tooltips/accessible names; Carry Sheep tile enters
## the carry target mode; local Carry Sheep target-mode click routing.

const HUD_SCENE_PATH: String = "res://scenes/ui/skirmish_hud.tscn"


func _spec_options() -> Array:
	var options: Array = []
	for role: String in ["miner", "farmer", "builder", "lumberjack", "fisherman", "trader", "scholar"]:
		options.append({
			"spec_id": StringName("worker.%s" % role), "display_name": role.capitalize(),
			"description": "%s specialization" % role.capitalize(), "bonus_summary": "+20%", "drawback_summary": "",
			"cost": {&"food": 20},
		})
	return options


func _drill_options() -> Array:
	return [{
		"building_entity_id": 77, "unit_id": &"unit.militia", "unit_name": "Militia",
		"building_name": "Barracks", "building_id": &"building.barracks", "cost": {&"food": 10}, "time": 4.0,
	}]


func _spawn_worker_hud() -> SkirmishHud:
	var packed: PackedScene = load(HUD_SCENE_PATH) as PackedScene
	assert_not_null(packed, "HUD scene loads")
	var hud: SkirmishHud = packed.instantiate() as SkirmishHud
	add_root_node(hud)
	hud.set_build_menu_available(true)
	hud.set_selection_summary("Worker", "45 / 45", "Idle")
	hud.set_selection_context({"has_own_worker": true, "kind": "unit", "owner": "own", "context_key": "worker|merge"})
	hud.show_worker_actions(_spec_options(), _drill_options())
	return hud


func _find_tab(view: Dictionary, tab_id: StringName) -> Dictionary:
	for raw: Variant in view.get("sections", []) as Array:
		var section: Dictionary = raw as Dictionary
		if StringName(str(section.get("id", &""))) == tab_id:
			return section
	return {}


func test_worker_menu_has_build_and_single_merged_worker_tab() -> void:
	var hud: SkirmishHud = _spawn_worker_hud()
	await get_scene_tree().process_frame
	var tab_ids: Array[StringName] = []
	for tab: Dictionary in hud._worker_tabs():
		tab_ids.append(StringName(str(tab.get("id", &""))))
	assert_false(tab_ids.has(&"plant"), "no separate Plant tab")
	assert_eq(tab_ids.slice(0, 2), [&"build", &"worker"] as Array[StringName], "Build + Worker tabs")
	var worker_tab: Dictionary = hud._worker_tabs()[1]
	assert_eq(StringName(str(worker_tab.get("icon_key", &""))), &"action.worker_menu", "dedicated Worker tab icon")
	var view: Dictionary = hud._build_menu_view(&"worker")
	var section: Dictionary = _find_tab(view, &"worker")
	assert_false(section.is_empty(), "Worker section rendered")
	var tiles: Array = section.get("tiles", []) as Array
	var ids: Array[String] = []
	for raw: Variant in tiles:
		ids.append(str((raw as Dictionary).get("id", "")))
	assert_eq(ids[0], "order:plant_sapling", "field actions first: plant")
	assert_eq(ids[1], "order:carry_sheep", "field actions: carry sheep")
	var spec_index: int = ids.find("spec:worker.miner")
	var drill_index: int = ids.find("drill:77:unit.militia")
	assert_true(spec_index > 1, "specializations after field actions")
	assert_true(drill_index > spec_index, "drill after specializations")
	var icon_keys: Dictionary = {}
	for raw: Variant in tiles:
		var tile: Dictionary = raw as Dictionary
		var icon_key: StringName = StringName(str(tile.get("icon_key", &"")))
		assert_true(HudIconCatalog.is_glyph_only(icon_key), "%s uses a glyph-only pictogram" % icon_key)
		assert_true(SkirmishHudIcons.is_known_key(icon_key), "%s icon registered" % icon_key)
		assert_false(str(tile.get("tooltip", "")).is_empty(), "%s has tooltip" % str(tile.get("id", "")))
		assert_false(str(tile.get("name", "")).is_empty(), "%s has accessible name" % str(tile.get("id", "")))
		icon_keys[icon_key] = true
	assert_eq(icon_keys.size(), tiles.size(), "every worker tile has a distinct icon")
	var carry_tile: Dictionary = tiles[1] as Dictionary
	assert_eq(StringName(str((carry_tile.get("meta", {}) as Dictionary).get("mode", &""))), &"carry_sheep", "carry tile enters carry mode")
	assert_eq(str(carry_tile.get("key_text", "")), "C", "carry tile shows the C hotkey")
	assert_true(str(carry_tile.get("tooltip", "")).contains("slaughters"), "tooltip explains right-click slaughter")


func test_carry_tile_press_requests_carry_mode_and_icons_differ() -> void:
	var hud: SkirmishHud = _spawn_worker_hud()
	await get_scene_tree().process_frame
	hud.select_command_tab(&"worker")
	await get_scene_tree().process_frame
	var emitted: Array[StringName] = []
	hud.order_mode_requested.connect(func(mode: StringName) -> void: emitted.append(mode))
	var button: Button = hud._command_menu.get_tile_button("order:carry_sheep")
	assert_not_null(button, "carry tile button exists in merged tab")
	if button != null:
		assert_eq(String(button.get_meta(&"accessible_name", "")), "Carry Sheep", "accessible name")
		button.pressed.emit()
	assert_eq(emitted, [&"carry_sheep"] as Array[StringName], "tile press requests carry target mode")
	assert_not_null(hud._command_menu.get_tile_button("order:plant_sapling"), "plant tile lives in the merged tab")
	var images: Dictionary = {}
	for key: StringName in [
		&"action.plant", &"action.carry_sheep", &"action.demolish", &"action.repair", &"action.drill",
		&"action.worker_menu", &"specialization.worker.miner", &"specialization.worker.farmer",
		&"specialization.worker.builder", &"specialization.worker.lumberjack",
		&"specialization.worker.fisherman", &"specialization.worker.trader", &"specialization.worker.scholar",
	]:
		var image: Image = SkirmishHudIcons._draw_icon(String(key))
		var opaque: int = 0
		for y: int in range(image.get_height()):
			for x: int in range(image.get_width()):
				if image.get_pixel(x, y).a > 0.5:
					opaque += 1
		assert_true(opaque > 250, "%s draws a substantial glyph" % key)
		var data: PackedByteArray = image.get_data()
		assert_false(images.has(data), "%s glyph is unique" % key)
		images[data] = key
		assert_true(IconThumbnailCache.resolve_icon_spec(key).is_empty(), "%s never swaps to a 3D prop" % key)


class FakeBuilding extends RefCounted:
	var entity_id: int = 0
	var owner_player_id: int = 1

	func _init(id: int) -> void:
		entity_id = id

	func is_constructed() -> bool: return true


class FakeHudWorld extends Node3D:
	var buildings: Array = [
		FakeBuilding.new(501), FakeBuilding.new(502), FakeBuilding.new(503),
		FakeBuilding.new(504), FakeBuilding.new(505), FakeBuilding.new(506),
	]

	func get_buildings(_player_id: int) -> Array:
		return buildings

	func get_repair_info(entity_id: int, _player_id: int) -> Dictionary:
		return {
			"ok": true, "health": 100.0, "max_health": 400.0, "missing_health": 300.0,
			"name": "Barracks %d" % entity_id, "building_id": &"building.barracks",
			"cost": {&"wood": 5}, "reason": &"",
		}

	func has_demolishable_buildings() -> bool:
		return true

	func get_demolishable_building_ids() -> Array[int]:
		return [900] as Array[int]

	func get_demolish_summary(_player_id: int) -> Dictionary:
		return {"active": false}


func test_dismantle_and_repair_tiles_reachable_through_worker_pager() -> void:
	var hud: SkirmishHud = _spawn_worker_hud()
	await get_scene_tree().process_frame
	var world := FakeHudWorld.new()
	add_root_node(world)
	hud._world = world
	hud.select_command_tab(&"worker")
	await get_scene_tree().process_frame
	var menu: SkirmishCommandMenu = hud._command_menu
	var all_ids: Array[String] = menu.get_all_tile_ids()
	for expected: String in ["order:plant_sapling", "order:carry_sheep", "order:demolish", "repair:501", "repair:502", "drill:77:unit.militia"]:
		assert_true(all_ids.has(expected), "%s listed in the merged Worker tab" % expected)
	assert_true(all_ids.find("order:demolish") < all_ids.find("repair:501"), "dismantle before repair")
	assert_true(all_ids.find("repair:506") < all_ids.find("spec:worker.miner"), "repair before specializations")
	var panel: SkirmishCommandSectionPanel = menu._focused_panel()
	assert_not_null(panel, "worker section panel focused")
	if panel != null:
		assert_eq(panel.section_id, &"worker", "worker section has focus")
		var capacity: int = panel.columns * SkirmishCommandSectionPanel.GRID_ROWS
		assert_eq(menu.get_page_count(), ceili(float(all_ids.size()) / float(capacity)), "pager pages cover every tile")
		assert_true(all_ids.size() > capacity, "fixture overflows one page (%d tiles, %d per page)" % [all_ids.size(), capacity])
		assert_true(menu.get_page_count() >= 2, "overflowing worker tiles get a second page")
	var reached: Dictionary = {}
	for page: int in range(menu.get_page_count()):
		for tile_id: String in menu.get_tile_ids():
			reached[tile_id] = true
			assert_not_null(menu.get_tile_button(tile_id), "%s has a live button on page %d" % [tile_id, page + 1])
		menu.turn_page(1)
		await get_scene_tree().process_frame
	for tile_id: String in all_ids:
		assert_true(reached.has(tile_id), "%s reachable by paging" % tile_id)
	var next_button: Button = menu.get_pager_next_button()
	assert_not_null(next_button, "worker section shows pager arrows")
	if next_button != null:
		assert_true(next_button.is_visible_in_tree(), "pager arrows visible on the worker section")


func test_dismantle_tile_visible_without_world_query() -> void:
	var hud: SkirmishHud = _spawn_worker_hud()
	await get_scene_tree().process_frame
	var section: Dictionary = _find_tab(hud._build_menu_view(&"worker"), &"worker")
	var dismantle: Dictionary = {}
	for raw: Variant in section.get("tiles", []) as Array:
		if str((raw as Dictionary).get("id", "")) == "order:demolish":
			dismantle = raw as Dictionary
	assert_false(dismantle.is_empty(), "Dismantle always listed in the Worker tab")
	assert_false(bool(dismantle.get("disabled", true)), "Dismantle enabled when the world has no target query (server validates)")


class FakeSheep extends Node3D:
	var entity_id: int = 30
	var owner_player_id: int = 0

	func get_entity_kind() -> StringName: return &"resource_node"
	func get_resource_kind() -> StringName: return &"sheep"
	func is_live_animal() -> bool: return true
	func is_carried() -> bool: return false
	func is_alive() -> bool: return true
	func is_selectable() -> bool: return true
	func set_selected(_value: bool) -> void: pass
	func get_selection_radius() -> float: return 0.8
	func get_display_name() -> String: return "Sheep"


class FakeWorker extends Node3D:
	var entity_id: int = 10
	var owner_player_id: int = 1

	func get_entity_kind() -> StringName: return &"unit"
	func is_alive() -> bool: return true
	func is_selectable() -> bool: return true
	func set_selected(_value: bool) -> void: pass
	func is_worker() -> bool: return true
	func get_task() -> StringName: return &"idle"
	func get_task_target_id() -> int: return 0


class FakeCarryWorld extends Node3D:
	signal feedback(player_id: int, message: String, is_error: bool)

	var carry_requests: Array[Dictionary] = []
	var gather_requests: Array[int] = []
	var sheep: FakeSheep = null

	func request_carry_sheep(player_id: int, worker_ids: Array[int], sheep_entity_id: int) -> bool:
		carry_requests.append({"player_id": player_id, "worker_ids": worker_ids.duplicate(), "sheep": sheep_entity_id})
		return true

	func request_gather(_player_id: int, _worker_ids: Array[int], node_id: int) -> bool:
		gather_requests.append(node_id)
		return true

	func get_selectables() -> Array:
		return [sheep] if sheep != null else []

	func is_entity_visible_to(_player_id: int, _entity: Variant) -> bool:
		return true


func test_local_carry_mode_click_and_plain_right_click_on_sheep() -> void:
	var world := FakeCarryWorld.new()
	add_root_node(world)
	var sheep := FakeSheep.new()
	world.sheep = sheep
	world.add_child(sheep)
	var worker := FakeWorker.new()
	worker.position = Vector3(5.0, 0.0, 0.0)
	world.add_child(worker)
	var rig := RtsCameraController.new()
	add_root_node(rig)
	rig.set_focus_immediate(Vector3.ZERO)
	await get_scene_tree().process_frame
	var camera: Camera3D = rig.get_camera()
	var selection := SkirmishSelection.new()
	add_root_node(selection)
	var controller := SkirmishInputController.new()
	add_root_node(controller)
	controller.configure(world, camera, null, null, selection, null, 1)
	selection.select_only(worker)
	var screen: Vector2 = SkirmishPicking.entity_screen_point(camera, sheep)
	controller.handle_command(screen)
	assert_eq(world.gather_requests, [30] as Array[int], "plain right-click on sheep slaughters (gather)")
	assert_true(world.carry_requests.is_empty(), "plain right-click never carries")
	assert_true(controller.begin_command_mode(SkirmishCommandInput.MODE_CARRY_SHEEP), "carry mode begins")
	assert_true(controller.handle_command_mode_click(screen, false), "left-click sheep issues carry")
	assert_eq(world.carry_requests.size(), 1, "one carry request")
	if world.carry_requests.size() == 1:
		assert_eq(int(world.carry_requests[0].get("sheep", 0)), 30, "carry targets the clicked sheep")
		assert_eq(world.carry_requests[0].get("worker_ids"), [10] as Array[int], "selected worker ids sent")
	assert_false(controller.is_command_mode(), "carry mode is one-shot")
	assert_true(controller.begin_command_mode(SkirmishCommandInput.MODE_CARRY_SHEEP), "carry mode restarts")
	assert_false(controller.handle_command_mode_click(Vector2(-3000.0, -3000.0), false), "empty click rejected")
	assert_eq(world.carry_requests.size(), 1, "no extra carry request")
	sheep.owner_player_id = 1
	assert_false(_is_commandable_click(sheep), "own sheep cannot be Shift-added to a commandable selection")


func _is_commandable_click(entity: Variant) -> bool:
	var rules: GDScript = load("res://scripts/presentation/skirmish/skirmish_selection_box_rules.gd") as GDScript
	return bool(rules.call("is_commandable_click", entity, 1))
