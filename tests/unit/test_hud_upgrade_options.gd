extends "res://tests/framework/test_case.gd"
## Unit tests for multi-option upgrade tiles in the CommandMenu (wall to gate
## and stone wall to tower conversions). Covers world contract consumption
## through get_upgrade_options, legacy single-option fallbacks, per-option
## costs/times/tooltips, disabled reasons, active upgrade progress and click
## payload dispatch with target_id.

const HUD_SCENE_PATH: String = "res://scenes/ui/skirmish_hud.tscn"


class LegacyWorld extends Node3D:
	var upgrade_time: float = 9.0
	var request_args: Array = []

	func get_building_definition(building_id: StringName) -> Variant:
		return SkirmishContentRegistry.get_building_definition(building_id)

	func request_upgrade_building(player_id: int, entity_id: int) -> Dictionary:
		request_args.append([player_id, entity_id])
		return {"ok": true, "reason": &"ok"}

	func get_building_role_summary(_building_id: StringName) -> String:
		return ""

	func get_technologies_for_building(_building_id: StringName) -> Array[StringName]:
		return []

	func get_upgrade_time(_entity_id: int) -> float:
		return upgrade_time


class OptionsWorld extends LegacyWorld:
	var options: Array[Dictionary] = []
	var option_queries: Array[Dictionary] = []

	func get_upgrade_options(entity_id: int, player_id: int = 0) -> Array[Dictionary]:
		option_queries.append({"entity_id": entity_id, "player_id": player_id})
		return options.duplicate(true)

	func request_upgrade_building(player_id: int, entity_id: int, target_id: StringName = &"") -> Dictionary:
		request_args.append([player_id, entity_id, target_id])
		return {"ok": true, "reason": &"ok"}


class ThreeArgWorld extends LegacyWorld:
	func request_upgrade_building(player_id: int, entity_id: int, target_id: StringName = &"") -> Dictionary:
		request_args.append([player_id, entity_id, target_id])
		return {"ok": true, "reason": &"ok"}


class TestMatch extends SkirmishMatch:
	var refresh_calls: int = 0
	var feedback_calls: int = 0

	func _refresh_hud(_force_train_panel: bool) -> void:
		refresh_calls += 1

	func _on_feedback(_text: String, _is_error: bool = false) -> void:
		feedback_calls += 1


func _building_context(building_id: StringName, entity_id: int = 77) -> Dictionary:
	return {
		"empty": false, "kind": "building", "owner": "own",
		"context_key": "building:%d:1" % entity_id,
		"icon_key": building_id, "kicker": "Your Building", "title": "Wall",
		"hp_current": 600.0, "hp_max": 600.0, "health_text": "HP 600 / 600",
		"status": "Operational", "status_tooltip": "Operational",
		"has_own_worker": false, "building_id": building_id,
		"building_entity_id": entity_id, "constructed": true,
		"build_progress": 1.0, "show_focus": true,
	}


func _gate_option(available: bool = true, reason: StringName = &"") -> Dictionary:
	return {
		"option_id": &"wall_gate", "target_id": &"building.stone_gate", "name": "Stone Gate",
		"cost": {&"wood": 30, &"stone": 20}, "time": 6.0,
		"available": available, "reason": reason,
	}


func _tower_option(available: bool = true, reason: StringName = &"") -> Dictionary:
	return {
		"option_id": &"wall_tower", "target_id": &"building.wall_tower", "name": "Watchtower",
		"cost": {&"wood": 50, &"stone": 40}, "time": 12.0,
		"available": available, "reason": reason,
	}


func _spawn(world: Node3D, resources: Array[int] = [500, 500, 300, 100]) -> SkirmishHud:
	var packed: PackedScene = load(HUD_SCENE_PATH) as PackedScene
	var hud: SkirmishHud = packed.instantiate() as SkirmishHud
	add_root_node(hud)
	add_root_node(world)
	await wait_physics_frames(2)
	hud.configure(world)
	hud.update_resources(resources[0], resources[1], resources[2], resources[3])
	hud.set_selection_context(_building_context(&"building.stone_wall"))
	await wait_physics_frames(1)
	await get_scene_tree().process_frame
	return hud


func _wait_frames(count: int = 3) -> void:
	for _index: int in range(count):
		await get_scene_tree().process_frame


func _icon_hash(texture: Texture2D) -> int:
	if texture == null:
		return 0
	var image: Image = texture.get_image()
	return hash(image.get_data()) if image != null else 0


func test_stone_wall_renders_gate_and_tower_tiles_with_payloads() -> void:
	var world := OptionsWorld.new()
	world.name = "OptionsWorld"
	var hud: SkirmishHud = await _spawn(world)
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var option_events: Array = []
	var legacy_events: Array[int] = []
	hud.upgrade_option_requested.connect(func(entity_id: int, target_id: StringName) -> void:
		option_events.append([entity_id, target_id]))
	hud.upgrade_requested.connect(func(entity_id: int) -> void:
		legacy_events.append(entity_id))
	hud.show_upgrade_options(77, [_gate_option(), _tower_option()])
	await _wait_frames(3)
	assert_true(hud.is_upgrade_option_visible(), "stone wall exposes the Upgrade tab")
	assert_eq(menu.get_tab_ids(), [&"upgrade"], "wall has only the Upgrade tab")
	assert_eq(menu.get_active_tab(), &"upgrade", "Upgrade tab active by default")
	assert_eq(hud.get_upgrade_option_count(), 2, "stone wall renders two upgrade tiles")
	var expected_ids: Array[String] = ["upgrade", "upgrade:wall_tower"]
	assert_eq(hud.get_upgrade_tile_ids(), expected_ids,
		"primary tile keeps the legacy id and the extra option gets its own id")
	assert_eq(menu.get_all_tile_ids().size(), 2, "both upgrade tiles live in the command grid")
	var gate_button: Button = menu.get_tile_button("upgrade")
	var tower_button: Button = menu.get_tile_button("upgrade:wall_tower")
	assert_not_null(gate_button, "gate tile rendered")
	assert_not_null(tower_button, "tower tile rendered")
	if gate_button == null or tower_button == null:
		return
	var gate_label: Label = menu.get_tile_name_label("upgrade")
	var tower_label: Label = menu.get_tile_name_label("upgrade:wall_tower")
	assert_true(gate_label != null and gate_label.text == "Stone Gate", "gate tile names the gate")
	assert_true(tower_label != null and tower_label.text == "Watchtower", "tower tile names the tower")
	assert_false(gate_button.disabled, "affordable gate tile is enabled")
	assert_false(tower_button.disabled, "affordable tower tile is enabled")
	assert_eq(hud.get_upgrade_tile_target_id("upgrade"), &"building.stone_gate", "gate tile carries its target id")
	assert_eq(hud.get_upgrade_tile_target_id("upgrade:wall_tower"), &"building.wall_tower", "tower tile carries its target id")
	assert_eq(gate_button.get_meta(&"target_id", &""), &"building.stone_gate", "gate tile meta exposes target_id")
	assert_eq(tower_button.get_meta(&"target_id", &""), &"building.wall_tower", "tower tile meta exposes target_id")
	assert_eq(gate_button.get_meta(&"upgrade_tile_id", &""), "upgrade", "gate tile meta keeps its tile id")
	assert_eq(tower_button.get_meta(&"option_id", &""), &"wall_tower", "tower tile meta carries option_id")
	var gate_data: Dictionary = menu.get_tile_data("upgrade")
	var tower_data: Dictionary = menu.get_tile_data("upgrade:wall_tower")
	assert_eq(int((gate_data["cost"] as Dictionary)["wood"]), 30, "gate tile cost keeps world wood cost")
	assert_eq(int((tower_data["cost"] as Dictionary)["stone"]), 40, "tower tile cost keeps world stone cost")
	assert_almost_eq(float(gate_data["time"]), 6.0, 0.001, "gate tile keeps world time")
	assert_almost_eq(float(tower_data["time"]), 12.0, 0.001, "tower tile keeps world time")
	var gate_tip: String = menu.get_tile_tooltip("upgrade")
	var tower_tip: String = menu.get_tile_tooltip("upgrade:wall_tower")
	assert_true(gate_tip.contains("Upgrade to Stone Gate"), "gate tooltip names the gate (%s)" % gate_tip)
	assert_true(gate_tip.contains("30 wood, 20 stone"), "gate tooltip lists the cost (%s)" % gate_tip)
	assert_true(gate_tip.contains("in 6s"), "gate tooltip lists the build time (%s)" % gate_tip)
	assert_true(tower_tip.contains("Upgrade to Watchtower"), "tower tooltip names the tower (%s)" % tower_tip)
	assert_true(tower_tip.contains("50 wood, 40 stone"), "tower tooltip lists the cost (%s)" % tower_tip)
	assert_true(tower_tip.contains("in 12s"), "tower tooltip lists the build time (%s)" % tower_tip)
	# Known building keys now have dedicated HUD glyphs (Stone Gate registry
	# icon); unknown targets still fall back to the action glyphs.
	assert_true(SkirmishHudIcons.is_known_key(&"building.stone_gate"), "Stone Gate has a dedicated icon key")
	assert_false(SkirmishHudIcons.is_known_key(&"building.wall_tower"), "Wall Tower conversion falls back to action glyph")
	assert_eq(str(gate_data.get("icon_key", &"")), "building.stone_gate", "gate tile uses the known Stone Gate glyph")
	assert_eq(str(tower_data.get("icon_key", &"")), "action.upgrade_tower", "tower tile uses the tower fallback glyph")
	var gate_render: TextureRect = menu.get_tile_render("upgrade")
	var tower_render: TextureRect = menu.get_tile_render("upgrade:wall_tower")
	assert_true(gate_render != null and gate_render.texture != null, "gate tile renders a texture")
	assert_true(tower_render != null and tower_render.texture != null, "tower tile renders a texture")
	if gate_render != null and tower_render != null:
		assert_eq(gate_render.texture, SkirmishHudIcons.get_icon(&"building.stone_gate"), "gate tile renders the Stone Gate glyph")
		assert_eq(tower_render.texture, SkirmishHudIcons.get_icon(&"action.upgrade_tower"), "tower tile falls back to the tower glyph")
		assert_true(_icon_hash(gate_render.texture) != _icon_hash(tower_render.texture), "gate and tower glyphs are visually distinct")
		assert_true(_icon_hash(gate_render.texture) != _icon_hash(SkirmishHudIcons.get_icon(&"action.upgrade")), "gate glyph differs from the generic upgrade arrow")
	assert_eq(hud.get_upgrade_button_text(), "Upgrade → Stone Gate (30w 20s)", "primary upgrade text describes the first option")
	assert_eq(hud.get_upgrade_tile_text("upgrade:wall_tower"), "Upgrade → Watchtower (50w 40s)", "extra tile text describes its option")
	assert_false(gate_tip.contains("..."), "gate tooltip never uses ASCII ellipsis")
	assert_false(gate_tip.contains("…"), "gate tooltip never uses an ellipsis character")
	gate_button.pressed.emit()
	await _wait_frames(2)
	assert_eq(option_events.size(), 1, "gate click emits one option request")
	if option_events.size() == 1:
		assert_eq((option_events[0] as Array)[0], 77, "gate click passes the building entity id")
		assert_eq((option_events[0] as Array)[1], &"building.stone_gate", "gate click passes the gate target id")
	assert_eq(legacy_events.size(), 1, "legacy upgrade_requested still fires for the gate")
	if legacy_events.size() == 1:
		assert_eq(legacy_events[0], 77, "legacy upgrade_requested carries the entity id")
	tower_button.pressed.emit()
	await _wait_frames(2)
	assert_eq(option_events.size(), 2, "tower click emits a second option request")
	if option_events.size() == 2:
		assert_eq((option_events[1] as Array)[0], 77, "tower click passes the building entity id")
		assert_eq((option_events[1] as Array)[1], &"building.wall_tower", "tower click passes the tower target id")


func test_wooden_wall_offers_only_the_gate_conversion() -> void:
	var world := OptionsWorld.new()
	world.name = "OptionsWorld"
	var hud: SkirmishHud = await _spawn(world)
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var option_events: Array = []
	hud.upgrade_option_requested.connect(func(entity_id: int, target_id: StringName) -> void:
		option_events.append([entity_id, target_id]))
	hud.set_selection_context(_building_context(&"building.wooden_wall"))
	hud.show_upgrade_options(77, [_gate_option()])
	await _wait_frames(3)
	assert_eq(hud.get_upgrade_option_count(), 1, "wooden wall renders a single upgrade tile")
	var expected_single: Array[String] = ["upgrade"]
	assert_eq(hud.get_upgrade_tile_ids(), expected_single, "single option uses the legacy tile id")
	assert_eq(menu.get_all_tile_ids(), expected_single, "no tower tile appears for the wooden wall")
	var names: Array[String] = []
	for tile_id: String in menu.get_all_tile_ids():
		var label: Label = menu.get_tile_name_label(tile_id)
		if label != null:
			names.append(label.text)
	assert_eq(names.size(), 1, "wooden wall lists exactly one tile name")
	if names.size() == 1:
		assert_eq(names[0], "Stone Gate", "wooden wall only lists the gate name")
	var button: Button = menu.get_tile_button("upgrade")
	assert_not_null(button, "wooden wall gate tile exists")
	if button != null:
		button.pressed.emit()
	await _wait_frames(2)
	assert_eq(option_events.size(), 1, "wooden wall gate click emits one request")
	if option_events.size() == 1:
		assert_eq((option_events[0] as Array)[1], &"building.stone_gate", "wooden wall click sends the gate target id")


func test_legacy_world_fallback_tile_and_world_option_detection() -> void:
	# Legacy world (no get_upgrade_options) keeps the single synthesized tile.
	var legacy_world := LegacyWorld.new()
	legacy_world.name = "LegacyWorld"
	var hud: SkirmishHud = await _spawn(legacy_world)
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var option_events: Array = []
	hud.upgrade_option_requested.connect(func(entity_id: int, target_id: StringName) -> void:
		option_events.append([entity_id, target_id]))
	assert_false(legacy_world.has_method(&"get_upgrade_options"), "legacy stub lacks the options contract")
	hud.show_upgrade_option(77, "Guard Tower", {&"wood": 100, &"stone": 50}, false, 0.0, "")
	await _wait_frames(3)
	assert_eq(hud.get_upgrade_option_count(), 1, "legacy building renders one tile")
	var tile: Dictionary = menu.get_tile_data("upgrade")
	assert_eq(str(tile.get("name", "")), "Guard Tower", "legacy tile keeps the target name")
	assert_eq(hud.get_upgrade_tile_target_id("upgrade"), &"building.guard_tower", "legacy tile resolves the target building id")
	assert_eq(str(tile.get("icon_key", &"")), "building.guard_tower", "legacy tile reuses the target glyph")
	assert_true(menu.get_tile_tooltip("upgrade").contains("Upgrade to Guard Tower"), "legacy tooltip names the target")
	assert_true(menu.get_tile_tooltip("upgrade").contains("in 9s"), "legacy tooltip reads the world time (%s)" % menu.get_tile_tooltip("upgrade"))
	assert_eq(hud.get_upgrade_button_text(), "Upgrade → Guard Tower (100w 50s)", "legacy tile text is unchanged")
	var legacy_button: Button = menu.get_tile_button("upgrade")
	assert_not_null(legacy_button, "legacy tile rendered")
	if legacy_button != null:
		legacy_button.pressed.emit()
	await _wait_frames(2)
	assert_eq(option_events.size(), 1, "legacy click emits one request")
	if option_events.size() == 1:
		assert_eq((option_events[0] as Array)[1], &"building.guard_tower", "legacy click resolves the target id")
	hud.hide_upgrade_option()
	await _wait_frames(2)
	assert_false(hud.is_upgrade_option_visible(), "hide clears the upgrade option")
	assert_eq(hud.get_upgrade_option_count(), 0, "hide clears cached upgrade tiles")
	assert_false(menu.get_tab_ids().has(&"upgrade"), "Upgrade tab disappears after hide")
	# A world that exposes get_upgrade_options is detected even when the match
	# still calls the legacy single-option entry point.
	var options_world := OptionsWorld.new()
	options_world.name = "OptionsWorld"
	options_world.options = [_gate_option(), _tower_option()]
	var detected: SkirmishHud = await _spawn(options_world)
	var detected_menu: SkirmishCommandMenu = detected.get_command_menu()
	detected.show_upgrade_option(77, "Stone Gate", {&"wood": 30, &"stone": 20}, false, 0.0, "")
	await _wait_frames(3)
	assert_eq(detected.get_upgrade_option_count(), 2, "HUD detects get_upgrade_options on the world")
	assert_true(options_world.option_queries.size() >= 1, "HUD queried get_upgrade_options")
	if not options_world.option_queries.is_empty():
		assert_eq(int((options_world.option_queries[0] as Dictionary)["entity_id"]), 77, "query uses the selected entity id")
		assert_eq(int((options_world.option_queries[0] as Dictionary)["player_id"]), 1, "query uses the local player id")
	assert_eq(detected_menu.get_all_tile_ids().size(), 2, "detected options render two tiles")


func test_disabled_reasons_affordability_and_upgrading_progress() -> void:
	var world := OptionsWorld.new()
	world.name = "OptionsWorld"
	var hud: SkirmishHud = await _spawn(world, [10, 10, 0, 0])
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var option_events: Array = []
	hud.upgrade_option_requested.connect(func(entity_id: int, target_id: StringName) -> void:
		option_events.append([entity_id, target_id]))
	# Wall still under construction: both options dim with the world reason.
	hud.show_upgrade_options(77, [
		_gate_option(false, &"not_constructed"), _tower_option(false, &"not_constructed"),
	])
	await _wait_frames(3)
	var gate_button: Button = menu.get_tile_button("upgrade")
	var tower_button: Button = menu.get_tile_button("upgrade:wall_tower")
	assert_true(gate_button != null and gate_button.disabled, "under-construction gate tile is disabled")
	assert_true(tower_button != null and tower_button.disabled, "under-construction tower tile is disabled")
	if gate_button != null:
		assert_true(gate_button.modulate.r < 0.75, "disabled gate tile is dimmed")
		assert_true(gate_button.tooltip_text.contains("Finish construction first"), "gate tooltip explains construction (%s)" % gate_button.tooltip_text)
	if tower_button != null:
		assert_true(tower_button.tooltip_text.contains("Finish construction first"), "tower tooltip explains construction (%s)" % tower_button.tooltip_text)
		gate_button.pressed.emit()
		tower_button.pressed.emit()
	await _wait_frames(2)
	assert_eq(option_events.size(), 0, "disabled tiles never dispatch upgrade requests")
	# Constructed but unaffordable: each tile reports its own missing resources.
	hud.show_upgrade_options(77, [_gate_option(), _tower_option()])
	await _wait_frames(3)
	gate_button = menu.get_tile_button("upgrade")
	tower_button = menu.get_tile_button("upgrade:wall_tower")
	assert_true(gate_button != null and gate_button.disabled, "unaffordable gate tile is disabled")
	assert_true(tower_button != null and tower_button.disabled, "unaffordable tower tile is disabled")
	if gate_button != null:
		assert_true(gate_button.tooltip_text.contains("Need 20 wood, 10 stone"), "gate tooltip lists its shortfall (%s)" % gate_button.tooltip_text)
	if tower_button != null:
		assert_true(tower_button.tooltip_text.contains("Need 40 wood, 30 stone"), "tower tooltip lists its shortfall (%s)" % tower_button.tooltip_text)
	hud.update_resources(100, 100, 100, 100)
	await _wait_frames(3)
	gate_button = menu.get_tile_button("upgrade")
	tower_button = menu.get_tile_button("upgrade:wall_tower")
	assert_true(gate_button != null and not gate_button.disabled, "affordable gate tile enables after resources arrive")
	assert_true(tower_button != null and not tower_button.disabled, "affordable tower tile enables after resources arrive")
	if gate_button != null:
		gate_button.pressed.emit()
	await _wait_frames(2)
	assert_eq(option_events.size(), 1, "enabled tile dispatches its request")
	if option_events.size() == 1:
		assert_eq((option_events[0] as Array)[1], &"building.stone_gate", "gate request carries the gate target id")
	# Active upgrade on the tower conversion marks only that tile as active.
	hud.show_upgrade_options(77, [
		_gate_option(false, &"already_upgrading"), _tower_option(false, &"already_upgrading"),
	], true, 0.5, &"building.wall_tower")
	await _wait_frames(3)
	assert_eq(menu.get_all_tile_ids().size(), 2, "both options stay visible while upgrading")
	var active_data: Dictionary = menu.get_tile_data("upgrade:wall_tower")
	var idle_data: Dictionary = menu.get_tile_data("upgrade")
	assert_eq(str(active_data.get("state", "")), "active", "upgrading option tile is active")
	assert_eq(str(idle_data.get("state", "")), "normal", "other option tile stays normal")
	assert_true(bool(idle_data.get("dim", false)), "other option tile dims during the upgrade")
	assert_true(str(active_data.get("state_text", "")).contains("Upgrading"), "active tile text names progress (%s)" % str(active_data.get("state_text", "")))
	assert_true(str(active_data.get("badge", "")) == "50%", "active tile badge shows percent")
	assert_almost_eq(float(active_data.get("progress", -1.0)), 0.5, 0.001, "active tile carries progress")
	var active_button: Button = menu.get_tile_button("upgrade:wall_tower")
	assert_true(active_button != null and active_button.disabled, "active upgrade tile is locked while progressing")
	if active_button != null:
		var mini_bar: ProgressBar = active_button.get_node_or_null(^"MiniBar") as ProgressBar
		assert_true(mini_bar != null and mini_bar.visible, "active upgrade tile shows its progress bar")
		if mini_bar != null:
			assert_almost_eq(mini_bar.value, 0.5, 0.01, "progress bar tracks upgrading progress")
	assert_true(hud.get_upgrade_tile_text("upgrade:wall_tower").contains("Upgrading → Watchtower"), "active tile text names the tower")
	assert_true(hud.get_upgrade_tile_text("upgrade:wall_tower").contains("50%"), "active tile text shows percent")
	assert_true(menu.get_status_label().text.contains("Upgrading"), "status strip follows the active option")
	assert_true(menu.get_status_progress_bar().visible, "status strip progress bar visible while upgrading")


func test_malformed_options_empty_list_and_icon_keys() -> void:
	var world := OptionsWorld.new()
	world.name = "OptionsWorld"
	var hud: SkirmishHud = await _spawn(world)
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	hud.show_upgrade_options(77, [
		{"name": ""}, "not a dictionary", 3, {"target_id": &"building.foo", "name": "Field Fort"},
	])
	await _wait_frames(3)
	assert_eq(hud.get_upgrade_option_count(), 1, "malformed option entries are skipped")
	var tile: Dictionary = menu.get_tile_data("upgrade")
	assert_eq(str(tile.get("name", "")), "Field Fort", "valid option without cost still renders")
	assert_false(bool(tile.get("dim", false)), "free option is affordable")
	hud.show_upgrade_options(77, [])
	await _wait_frames(2)
	assert_false(hud.is_upgrade_option_visible(), "empty option list hides the upgrade option")
	assert_false(menu.get_tab_ids().has(&"upgrade"), "empty option list removes the Upgrade tab")
	for key: StringName in [&"action.upgrade_gate", &"action.upgrade_tower"]:
		assert_true(SkirmishHudIcons.is_known_key(key), "%s is a known icon key" % String(key))
		var texture: Texture2D = SkirmishHudIcons.get_icon(key)
		assert_eq(texture.get_width(), 48, "%s is 48 wide" % String(key))
		assert_eq(texture.get_height(), 48, "%s is 48 tall" % String(key))
		var generic: Texture2D = SkirmishHudIcons.get_icon(&"action.upgrade")
		assert_true(_icon_hash(texture) != _icon_hash(generic), "%s differs from the generic upgrade glyph" % String(key))


func test_match_forwards_target_id_only_when_world_accepts_it() -> void:
	var match_scene := SkirmishMatch.new()
	assert_false(match_scene._world_accepts_upgrade_target(), "missing world keeps the two-argument call")
	var legacy_world := LegacyWorld.new()
	match_scene._world = legacy_world
	assert_false(match_scene._world_accepts_upgrade_target(), "two-argument world keeps the legacy call")
	var three_arg_world := ThreeArgWorld.new()
	match_scene._world = three_arg_world
	assert_true(match_scene._world_accepts_upgrade_target(), "world with a third target_id argument is detected")
	var options_world := OptionsWorld.new()
	match_scene._world = options_world
	assert_true(match_scene._world_accepts_upgrade_target(), "world exposing get_upgrade_options accepts target ids")
	match_scene._world = null
	match_scene.free()
	legacy_world.free()
	three_arg_world.free()
	options_world.free()


func test_match_dispatch_passes_target_id_to_three_arg_world() -> void:
	var match_scene := TestMatch.new()
	var legacy_world := LegacyWorld.new()
	match_scene._world = legacy_world
	match_scene._on_upgrade_option_requested(77, &"building.guard_tower")
	assert_eq(legacy_world.request_args.size(), 1, "legacy world receives one upgrade request")
	if legacy_world.request_args.size() == 1:
		assert_eq(legacy_world.request_args[0], [1, 77] as Array, "legacy world receives two arguments only")
	var options_world := OptionsWorld.new()
	match_scene._world = options_world
	match_scene._on_upgrade_option_requested(77, &"building.stone_gate")
	match_scene._on_upgrade_option_requested(77, &"")
	assert_eq(options_world.request_args.size(), 2, "options world receives both requests")
	if options_world.request_args.size() == 2:
		var first: Array = options_world.request_args[0] as Array
		var second: Array = options_world.request_args[1] as Array
		assert_eq(first.size(), 3, "three-argument call routes the chosen target id")
		assert_eq(first[0], 1, "request sends the local player id")
		assert_eq(first[1], 77, "request sends the building entity id")
		assert_eq(first[2], &"building.stone_gate", "request forwards the tile target id")
		assert_eq(second.size(), 3, "empty target keeps the optional argument at its default")
		assert_eq(second[0], 1, "empty target keeps the local player id")
		assert_eq(second[1], 77, "empty target keeps the building entity id")
		assert_eq(second[2], &"", "empty target sends an empty target id for the primary option")
	assert_eq(match_scene.refresh_calls, 3, "each dispatched upgrade refreshes the HUD")
	assert_eq(match_scene.feedback_calls, 0, "accepted upgrades produce no extra error feedback")
	match_scene._world = null
	match_scene.free()
	legacy_world.free()
	options_world.free()
