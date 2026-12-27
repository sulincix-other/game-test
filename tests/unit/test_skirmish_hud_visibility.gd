extends "res://tests/framework/test_case.gd"
## Unit tests for HUD Pass 3e: HUD show/hide with restore hint, controls/help
## folded into the single integrated CommandMenu, scene structure (no legacy
## panels, no ScrollContainer), legacy selection/result/feedback APIs and the
## in-menu building-hosted progression tiles.

const HUD_SCENE_PATH: String = "res://scenes/ui/skirmish_hud.tscn"
const REMOVED_PANELS: Array[String] = [
	"BuildBar", "TrainPanel", "WorkerPanel", "SelectionPanel", "ProgressionCard",
	"ResearchOverlay", "CombatLogPanel", "ControlsCard",
]
const REMOVED_BOTTOM_RIGHT_BUTTONS: Array[String] = [
	"CombatLogButton", "HelpToggleTile", "HudToggleTile",
]


class StubBuilding extends Node:
	var definition: Variant = null
	var constructed: bool = true
	var entity_id: int = 1

	func is_alive() -> bool:
		return true

	func is_constructed() -> bool:
		return constructed

	func get_definition() -> Variant:
		return definition


func _spawn_hud() -> SkirmishHud:
	var packed: PackedScene = load(HUD_SCENE_PATH) as PackedScene
	var hud: SkirmishHud = packed.instantiate() as SkirmishHud
	add_root_node(hud)
	await wait_physics_frames(2)
	return hud


func _worker_context(has_own_worker: bool = true) -> Dictionary:
	return {
		"empty": false, "kind": "unit", "owner": "own", "context_key": "unit:7:1",
		"icon_key": &"unit.worker", "kicker": "Your Worker", "title": "Worker",
		"hp_current": 60.0, "hp_max": 60.0, "health_text": "HP 60 / 60",
		"status": "Idle", "status_tooltip": "Idle",
		"has_own_worker": has_own_worker, "show_focus": true,
	}


func _building_context(building_id: StringName, entity_id: int, constructed: bool = true, progress: float = 1.0) -> Dictionary:
	var context: Dictionary = {
		"empty": false, "kind": "building", "owner": "own",
		"context_key": "building:%d:1" % entity_id,
		"icon_key": building_id, "kicker": "Your Building", "title": "Building",
		"hp_current": 400.0, "hp_max": 400.0, "health_text": "HP 400 / 400",
		"status": "Constructed" if constructed else "Under construction",
		"status_tooltip": "Constructed" if constructed else "Under construction",
		"has_own_worker": false, "building_id": building_id,
		"building_entity_id": entity_id, "constructed": constructed,
		"build_progress": progress, "show_focus": true,
	}
	return context


func test_default_visible_hint_hidden_and_controls_help_in_menu() -> void:
	var hud: SkirmishHud = await _spawn_hud()
	assert_true(hud.is_hud_visible(), "HUD starts visible")
	var root: Control = hud.get_node(^"Root") as Control
	assert_true(root.visible, "Root starts visible")
	var hint: Control = hud.get_node(^"%HudHiddenHint") as Control
	assert_not_null(hint, "HudHiddenHint exists")
	assert_false(hint.visible, "hidden hint starts hidden")
	assert_eq(hint.mouse_filter, Control.MOUSE_FILTER_IGNORE, "hint never blocks mouse")
	for child: Node in hint.get_children():
		if child is Control:
			assert_eq((child as Control).mouse_filter, Control.MOUSE_FILTER_IGNORE)
	var hint_label: Label = hud.get_node(^"%HudHiddenHintLabel") as Label
	assert_true(hint_label.text.contains("H / F10"), "hint mentions the restore keys")
	assert_eq(hint_label.text, hud.get_hud_hidden_hint_text())
	var hint_rect: Rect2 = hint.get_global_rect()
	assert_true(Rect2(0, 0, 1600, 900).encloses(hint_rect), "hint pill fits 1600x900")
	assert_almost_eq(hint_rect.get_center().x, 800.0, 2.0, "hint pill is bottom-center")

	# Clean HUD default: controls help hidden, no selection hides the menu.
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	assert_false(hud.is_controls_card_visible(), "controls hidden by default")
	assert_false(hud.is_command_menu_visible(), "empty selection hides CommandMenu")
	assert_false(menu.is_visible_in_tree(), "CommandMenu node hidden")
	hud.set_controls_visible(true)
	assert_true(hud.is_controls_card_visible(), "controls toggle visible")
	assert_true(menu.is_visible_in_tree(), "controls help shows inside CommandMenu")
	assert_eq(menu.get_context(), &"controls", "menu switches to controls context")
	assert_eq(menu.get_view().get("mode", ""), "list", "controls help is a paged list")
	assert_eq(menu.get_page_count(), 3, "ten help rows page four per page")
	assert_eq(menu.get_tile_ids().size(), 4, "first help page holds four rows")
	assert_true(menu.get_pager_label().text.begins_with("1/3"), "pager label shows page 1/3")
	assert_eq(menu.get_header_name_label().text, "Controls", "mode header names Controls")
	var help_ids: Array[String] = menu.get_all_tile_ids()
	assert_eq(help_ids.size(), 10, "all ten help rows are reachable by paging")
	assert_true(menu.turn_page(1), "next page turn succeeds")
	assert_eq(menu.get_page(), 1, "page index advances")
	assert_true(menu.get_tile_ids()[0] == "help:4", "second page starts at fifth help row")
	menu.turn_page(2)
	assert_eq(menu.get_page(), 2, "clamped to last page")
	assert_false(menu.turn_page(1), "cannot page past the end")
	var last_row_button: Button = menu.get_tile_button("help:9")
	assert_not_null(last_row_button, "last help row exists on last page")
	if last_row_button != null:
		var key_cap: Node = last_row_button.find_child("KeyCap", true, false)
		assert_not_null(key_cap, "help rows keep a keycap")
		var key_label: Label = last_row_button.find_child("KeyLabel", true, false) as Label
		assert_true(key_label != null and key_label.text == "Wheel", "last help row documents wheel paging")
		var row_label: Label = last_row_button.find_child("RowLabel", true, false) as Label
		assert_true(row_label != null and row_label.text.to_lower().contains("page"), "last help row describes menu pages")
	hud.set_controls_visible(false)
	assert_false(hud.is_controls_card_visible())
	assert_false(menu.is_visible_in_tree(), "hiding help hides the empty-selection menu")


func test_hud_visibility_toggle_restore_hint_and_toggle_signal() -> void:
	var hud: SkirmishHud = await _spawn_hud()
	var emitted_visibility: Array[bool] = []
	hud.hud_visibility_changed.connect(func(visible_now: bool) -> void: emitted_visibility.append(visible_now))
	hud.set_hud_visible(false)
	assert_false(hud.is_hud_visible(), "HUD hidden")
	assert_false((hud.get_node(^"Root") as Control).visible, "Root hidden")
	assert_true(hud.get_hud_hidden_hint().visible, "restore hint shown while hidden")
	assert_eq(hud.get_hud_root().mouse_filter, Control.MOUSE_FILTER_IGNORE, "root never swallows world input")
	# No on-screen toggle button exists anymore; the HUD toggles through
	# toggle_hud() (driven by the toggle_hud input action in SkirmishMatch).
	for removed_name: String in REMOVED_BOTTOM_RIGHT_BUTTONS:
		assert_null(hud.find_child(removed_name, true, false), "%s is removed from the HUD tree" % removed_name)
	assert_true(hud.toggle_hud(), "toggle restores HUD")
	assert_true(hud.is_hud_visible())
	assert_true((hud.get_node(^"Root") as Control).visible)
	assert_false(hud.get_hud_hidden_hint().visible, "hint hides again")
	assert_eq(emitted_visibility, [false, true], "visibility signal mirrors changes")
	assert_false(hud.toggle_hud(), "toggle_hud returns the new hidden state")
	assert_true(hud.toggle_hud(), "toggle_hud restores the HUD again")


func test_scene_structure_single_menu_no_scroll_containers_no_legacy_panels() -> void:
	var file: FileAccess = FileAccess.open(HUD_SCENE_PATH, FileAccess.READ)
	assert_not_null(file, "HUD scene file readable")
	if file != null:
		var text: String = file.get_as_text()
		assert_false(text.contains("ScrollContainer"), "no ScrollContainer nodes in skirmish_hud.tscn")
		for removed: String in REMOVED_PANELS:
			assert_false(text.contains("name=\"%s\"" % removed), "removed panel %s stays deleted" % removed)
		for removed_button: String in REMOVED_BOTTOM_RIGHT_BUTTONS:
			assert_false(text.contains("name=\"%s\"" % removed_button), "bottom-right button %s stays deleted" % removed_button)
		assert_true(text.contains("name=\"CommandMenu\""), "integrated CommandMenu node exists")
	var hud: SkirmishHud = await _spawn_hud()
	assert_true(hud.find_children("*", "ScrollContainer", true, false).is_empty(), "no ScrollContainer instances at runtime")
	for removed: String in REMOVED_PANELS:
		assert_null(hud.find_child(removed, true, false), "removed panel %s is not in the tree" % removed)
	for removed_button: String in REMOVED_BOTTOM_RIGHT_BUTTONS:
		assert_null(hud.find_child(removed_button, true, false), "bottom-right button %s is not in the tree" % removed_button)
		assert_null(hud.get_node_or_null("Root/%s" % removed_button), "bottom-right slot %s has no node" % removed_button)
	var menu_count: int = 0
	for child: Node in (hud.get_node(^"Root") as Control).get_children():
		if child is SkirmishCommandMenu:
			menu_count += 1
	assert_eq(menu_count, 1, "exactly one CommandMenu panel drives all actions")
	assert_null(hud.get_node_or_null(^"Root/TitleCard"), "top-left title card removed")
	assert_null(hud.get_node_or_null(^"Root/ResourceBar"), "top resource bar removed")
	var match_strip: Control = hud.get_match_strip()
	var top_right: Control = hud.get_top_right_bar()
	var resource_column: Control = hud.get_resource_column()
	var toast: Control = hud.get_node(^"%FeedbackToast") as Control
	var minimap: Control = hud.get_node(^"%Minimap") as Control
	assert_true(match_strip.visible and top_right.visible and resource_column.visible and minimap.visible, "status HUD pieces stay visible")
	assert_true(hud.get_menu_button().visible, "top-right menu button visible")
	assert_true(hud.get_chat_box().visible, "top-right chat box visible")
	assert_false(toast.visible, "toast hidden until feedback")
	for removed_button: String in REMOVED_BOTTOM_RIGHT_BUTTONS:
		assert_null(hud.find_child(removed_button, true, false), "no bottom-right %s button" % removed_button)


func test_empty_selection_hides_menu_and_legacy_selection_card() -> void:
	var hud: SkirmishHud = await _spawn_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	assert_false(hud.is_command_menu_visible(), "menu hidden with no selection")
	assert_eq(hud.get_selection_title(), "No selection", "placeholder title kept when hidden")
	hud.set_selection_summary("Militia", "HP 80 / 100", "Idle")
	await get_scene_tree().process_frame
	assert_true(hud.is_command_menu_visible(), "selection shows the menu")
	assert_eq(menu.get_context(), &"card", "own unit uses identity card context")
	assert_eq(menu.get_view().get("mode", ""), "list", "identity card is a compact list")
	assert_eq(menu.get_header_name_label().text, "Militia", "header shows selected name")
	var hp_bar: ProgressBar = menu.get_header_hp_bar()
	assert_true(hp_bar.visible, "header shows HP bar for legacy health text")
	assert_almost_eq(hp_bar.value, 0.8, 0.01, "HP bar tracks 80/100")
	assert_eq(menu.get_header_hp_label().text, "HP 80 / 100", "header shows HP number")
	assert_eq(menu.get_header_status_label().text, "Idle", "header shows status")
	assert_true(menu.get_focus_button().visible, "focus button shown for a selection")
	assert_true(hud.get_selection_text().contains("Militia"), "legacy selection text still readable")
	var info_row: Button = menu.get_tile_button("info:0")
	assert_not_null(info_row, "identity card renders an info row")
	assert_false(hud.press_focus_button() == false, "focus button is pressable")
	hud.clear_selection_summary()
	await get_scene_tree().process_frame
	assert_false(menu.is_visible_in_tree(), "clearing selection hides the menu")
	assert_eq(hud.get_selection_title(), "No selection")


func test_result_overlay_and_feedback_toast() -> void:
	var hud: SkirmishHud = await _spawn_hud()
	assert_false(hud.is_result_visible(), "result starts hidden")
	hud.show_result("VICTORY", "Enemy campfire destroyed.")
	assert_true(hud.is_result_visible(), "result visible")
	assert_eq(hud.get_result_title(), "VICTORY")
	assert_eq(hud.get_result_message(), "Enemy campfire destroyed.")
	assert_eq(hud.get_result_prompt_text(), "Press Enter to skirmish again")
	assert_true(hud.get_result_overlay().visible, "result overlay node visible")
	hud.hide_result()
	assert_false(hud.is_result_visible())
	assert_false(hud.get_result_overlay().visible)
	assert_false(hud.is_feedback_visible(), "toast hidden at start")
	hud.show_feedback("Construction started", false)
	assert_true(hud.is_feedback_visible(), "toast shows message")
	assert_eq(hud.get_feedback_text(), "Construction started")
	assert_false(hud.is_feedback_error())
	hud.show_feedback("Not enough wood", true)
	assert_true(hud.is_feedback_error(), "error flag recorded")
	assert_eq(hud.get_feedback_text(), "Not enough wood")
	hud.show_feedback("", false)
	assert_false(hud.is_feedback_visible(), "empty message clears toast")


func test_building_hosted_progression_and_upgrade_tiles() -> void:
	var hud: SkirmishHud = await _spawn_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var age_requests: Array[int] = [0]
	var upgrade_requests: Array[int] = []
	hud.age_advance_requested.connect(func() -> void: age_requests[0] += 1)
	hud.upgrade_requested.connect(func(entity_id: int) -> void: upgrade_requests.append(entity_id))
	var stub := StubBuilding.new()
	stub.entity_id = 1
	stub.definition = {"building_id": &"building.town_center", "display_name": "Town Center", "trains": [&"unit.worker"]}
	add_root_node(stub)
	hud.set_selection_context(_building_context(&"building.town_center", 1))
	hud.show_train_options(stub)
	hud.update_age_status({
		"current_age_id": &"age.outpost", "current_age_name": "Outpost Age",
		"next_age_id": &"age.feudal", "next_age_name": "Feudal Age",
		"advancing": false, "progress": 0.0, "remaining": 0.0,
		"cost": {&"wood": 80, &"stone": 40}, "cost_text": "80 wood, 40 stone",
		"can_advance": true, "block_reason_text": "", "advance_visible": true,
	})
	await get_scene_tree().process_frame
	assert_eq(menu.get_context(), &"building")
	assert_eq(menu.get_tab_ids(), [&"train", &"age"], "Town Center shows Train and Age tabs only")
	assert_eq(menu.get_active_tab(), &"train", "Train is the default building tab")
	assert_eq(menu.get_all_tile_ids(), ["unit.worker"], "Town Center trains Workers")
	menu.tab_selected.emit(&"age")
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(menu.get_active_tab(), &"age")
	assert_eq(menu.get_all_tile_ids(), ["age:age.feudal"], "Age tab lists the next age tile")
	var age_button: Button = menu.get_tile_button("age:age.feudal")
	assert_not_null(age_button, "next age tile rendered")
	assert_false(age_button.disabled, "affordable/available age tile is enabled")
	assert_true(hud.press_age_button(), "age tile press works")
	assert_eq(age_requests[0], 1, "age click emits age_advance_requested")
	var age_tip: String = menu.get_tile_tooltip("age:age.feudal")
	assert_true(age_tip.contains("Feudal Age") and age_tip.contains("80"), "age tooltip carries name and cost")
	# Blocked age dims but stays visible.
	hud.update_age_status({
		"current_age_id": &"age.outpost", "current_age_name": "Outpost Age",
		"next_age_id": &"age.feudal", "next_age_name": "Feudal Age",
		"advancing": false, "can_advance": false, "block_reason_text": "Requires Barracks",
		"advance_visible": true,
	})
	await get_scene_tree().process_frame
	age_button = menu.get_tile_button("age:age.feudal")
	assert_not_null(age_button, "blocked age tile stays visible")
	assert_true(age_button.disabled, "blocked age tile disabled")
	assert_true(age_button.modulate.r < 0.8, "blocked age tile dimmed")
	assert_true(age_button.modulate.a >= 0.99, "dimmed tile stays legible")
	assert_true(menu.get_tile_tooltip("age:age.feudal").contains("Requires Barracks"), "block reason in tooltip")
	assert_false(hud.press_age_button(), "dimmed age tile ignores clicks")
	assert_eq(age_requests[0], 1, "no extra age request from a dimmed click")
	# Active age advance shows progress bar + percentage on the tile and status strip.
	hud.update_age_status({
		"current_age_id": &"age.outpost", "current_age_name": "Outpost Age",
		"next_age_id": &"age.feudal", "next_age_name": "Feudal Age",
		"advancing": true, "progress": 0.4, "remaining": 12.0,
		"can_advance": false, "advance_visible": true,
	})
	await get_scene_tree().process_frame
	age_button = menu.get_tile_button("age:age.feudal")
	var mini_bar: ProgressBar = age_button.get_node_or_null(^"MiniBar") as ProgressBar
	assert_true(mini_bar != null and mini_bar.visible, "active age tile shows progress bar")
	assert_almost_eq(mini_bar.value, 0.4, 0.01, "tile progress tracks advance progress")
	var badge: Label = age_button.get_node_or_null(^"BadgeLabel") as Label
	assert_true(badge != null and badge.text == "40%", "active age tile shows percent badge")
	assert_true(menu.get_status_progress_bar().visible, "status strip shows progress")
	assert_almost_eq(menu.get_status_progress_bar().value, 0.4, 0.01)
	assert_true(menu.get_status_label().text.contains("Advancing"), "status strip says Advancing")
	# Max age badge.
	hud.update_age_status({
		"current_age_id": &"age.imperial", "current_age_name": "Imperial Age",
		"next_age_id": &"", "next_age_name": "", "advancing": false,
		"can_advance": false, "advance_visible": false,
	})
	await get_scene_tree().process_frame
	assert_eq(menu.get_all_tile_ids(), ["age:max"], "max age shows a single final-age tile")
	var max_button: Button = menu.get_tile_button("age:max")
	var max_badge: Label = max_button.get_node_or_null(^"BadgeLabel") as Label
	assert_true(max_badge != null and max_badge.text == "MAX", "final age tile carries MAX badge")
	assert_true(max_button.disabled, "final age tile is not clickable")
	# Upgrade tab appears only when an upgrade option exists.
	hud.show_upgrade_option(1, "Guard Tower", {&"wood": 50}, false, 0.0, "Requires Blacksmith")
	await get_scene_tree().process_frame
	assert_true(menu.get_tab_ids().has(&"upgrade"), "Upgrade tab appears for upgrade option")
	menu.tab_selected.emit(&"upgrade")
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var upgrade_button: Button = menu.get_tile_button("upgrade")
	assert_not_null(upgrade_button, "upgrade tile rendered")
	assert_true(upgrade_button.disabled, "blocked upgrade tile dimmed and disabled")
	assert_false(hud.press_upgrade_button(), "blocked upgrade ignores clicks")
	assert_eq(upgrade_requests.size(), 0)
	hud.show_upgrade_option(1, "Guard Tower", {&"wood": 50}, false, 0.0, "")
	hud.update_resources(100, 100, 100)
	await get_scene_tree().process_frame
	upgrade_button = menu.get_tile_button("upgrade")
	assert_false(upgrade_button.disabled, "affordable upgrade tile enabled")
	assert_almost_eq(upgrade_button.modulate.r, 1.0, 0.01, "affordable upgrade tile full brightness")
	assert_true(hud.press_upgrade_button(), "upgrade tile press works")
	assert_eq(upgrade_requests, [1], "upgrade click emits upgrade_requested with entity id")
	hud.hide_upgrade_option()
	await get_scene_tree().process_frame
	assert_false(menu.get_tab_ids().has(&"upgrade"), "Upgrade tab removed when option hides")


func test_worker_tabs_specialize_and_drill_dimming_click_ignored_brightens() -> void:
	var hud: SkirmishHud = await _spawn_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var spec_clicks: Array[StringName] = []
	var drill_clicks: Array = []
	hud.specialize_button_pressed.connect(func(spec_id: StringName) -> void: spec_clicks.append(spec_id))
	hud.drill_button_pressed.connect(func(entity_id: int, unit_id: StringName) -> void: drill_clicks.append([entity_id, unit_id]))
	hud.set_selection_context(_worker_context(true))
	hud.set_build_menu_available(true)
	hud.show_worker_actions(
		[{
			"spec_id": &"spec.miner", "display_name": "Miner", "description": "Stone expert.",
			"bonus_summary": "+25% stone", "cost": {&"wood": 25},
		}],
		[{
			"building_entity_id": 9, "building_id": &"building.barracks", "building_name": "Barracks",
			"unit_id": &"unit.swordsman", "unit_name": "Swordsman",
			"cost": {&"wood": 30, &"gold": 10}, "time": 7.0,
		}]
	)
	await get_scene_tree().process_frame
	assert_eq(menu.get_context(), &"worker", "own Worker opens worker context")
	assert_eq(menu.get_tab_ids(), [&"build", &"worker"], "worker tabs are Build + Worker")
	assert_eq(menu.get_active_tab(), &"build", "Build is the default worker tab")
	menu.tab_selected.emit(&"worker")
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(menu.get_active_tab(), &"worker")
	assert_eq(menu.get_all_tile_ids(), ["spec:spec.miner", "drill:9:unit.swordsman"], "worker tab lists specialize + drill tiles")
	var spec_button: Button = menu.get_tile_button("spec:spec.miner")
	var drill_button: Button = menu.get_tile_button("drill:9:unit.swordsman")
	assert_true(spec_button.disabled, "unaffordable specialize tile is dimmed/disabled")
	assert_true(spec_button.modulate.r < 0.8, "unaffordable specialize tile is darkened")
	assert_true(spec_button.modulate.a >= 0.99, "dimmed specialize tile stays legible")
	assert_true(drill_button.disabled, "unaffordable drill tile is dimmed/disabled")
	assert_true(drill_button.modulate.r < 0.8, "unaffordable drill tile is darkened")
	var lock_icon: TextureRect = spec_button.get_node_or_null(^"LockIcon") as TextureRect
	assert_true(lock_icon != null and lock_icon.visible, "dimmed tile shows lock cue")
	assert_true(menu.get_tile_tooltip("spec:spec.miner").contains("Need 25 wood"), "tooltip carries short block reason")
	assert_false(hud.press_specialize_button(&"spec.miner"), "dimmed specialize click ignored")
	assert_false(hud.press_drill_button(9, &"unit.swordsman"), "dimmed drill click ignored")
	assert_eq(spec_clicks.size(), 0, "no specialize request from dimmed click")
	assert_eq(drill_clicks.size(), 0, "no drill request from dimmed click")
	hud.update_resources(100, 0, 100)
	await get_scene_tree().process_frame
	spec_button = menu.get_tile_button("spec:spec.miner")
	drill_button = menu.get_tile_button("drill:9:unit.swordsman")
	assert_false(spec_button.disabled, "affordable specialize tile brightens immediately")
	assert_almost_eq(spec_button.modulate.r, 1.0, 0.01, "affordable specialize tile full brightness")
	assert_false(drill_button.disabled, "affordable drill tile brightens immediately")
	assert_false((spec_button.get_node(^"LockIcon") as TextureRect).visible, "lock cue hides when affordable")
	assert_eq(menu.get_active_tab(), &"worker", "affordability refresh keeps the active tab")
	assert_true(hud.press_specialize_button(&"spec.miner"), "affordable specialize click works")
	assert_eq(spec_clicks, [&"spec.miner"], "specialize signal emitted")
	assert_true(hud.press_drill_button(9, &"unit.swordsman"), "affordable drill click works")
	assert_eq(drill_clicks.size(), 1)
	assert_eq(drill_clicks[0][0], 9)
	assert_eq(drill_clicks[0][1], &"unit.swordsman")


func test_under_construction_building_shows_progress_without_tabs() -> void:
	var hud: SkirmishHud = await _spawn_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	hud.set_selection_context(_building_context(&"building.barracks", 12, false, 0.35))
	await get_scene_tree().process_frame
	assert_eq(menu.get_context(), &"building_progress", "construction site uses progress context")
	assert_eq(menu.get_tab_ids().size(), 0, "no action tabs for a construction site")
	assert_eq(menu.get_view().get("mode", ""), "list", "progress view is a compact list")
	assert_true(menu.get_status_progress_bar().visible, "status strip shows build progress")
	assert_almost_eq(menu.get_status_progress_bar().value, 0.35, 0.01, "progress value tracks building")
	assert_true(menu.get_status_label().text.contains("Under construction"), "status strip labels construction")


func test_combat_log_pages_inside_menu_and_auto_closes_on_selection_change() -> void:
	var hud: SkirmishHud = await _spawn_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var toggles: Array[bool] = []
	hud.combat_log_toggled.connect(func(open: bool) -> void: toggles.append(open))
	assert_false(hud.is_combat_log_open(), "log starts closed")
	assert_true(hud.toggle_combat_log(), "log toggle API opens the log without a selection")
	await get_scene_tree().process_frame
	assert_true(hud.is_combat_log_open(), "log opens inside the menu without a selection")
	assert_true(menu.is_visible_in_tree(), "menu shows the log section")
	assert_eq(menu.get_context(), &"log", "log overrides the whole menu")
	assert_eq(menu.get_header_name_label().text, "Combat Log", "log header names the section")
	assert_eq(menu.get_all_tile_ids().size(), 0, "empty log shows no rows")
	assert_true(menu.get_status_label().text.contains("No combat log"), "empty log status explains")
	var entries: Array = []
	for index: int in range(10):
		entries.append({"text": "Entry %d happened in the valley" % index, "category": &"combat" if index % 2 == 0 else &"economy"})
	hud.update_combat_log(entries)
	await get_scene_tree().process_frame
	assert_eq(menu.get_view().get("mode", ""), "list", "log entries render as compact rows")
	assert_eq(menu.get_page_count(), 2, "eight newest entries page four per page")
	assert_eq(menu.get_tile_ids().size(), 4, "first log page shows four rows")
	var first_row: Button = menu.get_tile_button("log:0")
	assert_not_null(first_row, "newest entry is first")
	var first_label: Label = first_row.find_child("RowLabel", true, false) as Label
	assert_true(first_label.text.begins_with("Entry 9"), "newest entry first; oldest two trimmed")
	assert_true(menu.turn_page(1), "log pages forward")
	assert_eq(menu.get_page(), 1)
	hud.set_selection_context(_worker_context(true))
	await get_scene_tree().process_frame
	assert_false(hud.is_combat_log_open(), "selection change auto-closes the log")
	assert_eq(toggles, [true, false], "log toggle signal mirrors open/close")
	assert_eq(menu.get_context(), &"worker", "menu returns to the selection context")
	hud.set_combat_log_open(true)
	await get_scene_tree().process_frame
	assert_true(hud.close_secondary_panel(), "Esc helper closes log")
	assert_false(hud.is_combat_log_open())
	assert_false(hud.close_secondary_panel(), "second close reports nothing open")
	# Optional input-action bridge: when the project defines toggle_combat_log,
	# the HUD's _input opens/closes the log (the removed button's replacement).
	var key_event := InputEventKey.new()
	key_event.physical_keycode = KEY_L
	key_event.pressed = true
	get_scene_tree().root.push_input(key_event)
	await get_scene_tree().process_frame
	assert_false(hud.is_combat_log_open(), "unbound L key does nothing while no action exists")
	InputMap.add_action(&"toggle_combat_log")
	InputMap.action_add_event(&"toggle_combat_log", key_event)
	get_scene_tree().root.push_input(key_event)
	await get_scene_tree().process_frame
	assert_true(hud.is_combat_log_open(), "toggle_combat_log action opens the log through _input")
	get_scene_tree().root.push_input(key_event)
	await get_scene_tree().process_frame
	assert_false(hud.is_combat_log_open(), "toggle_combat_log action closes the log again")
	InputMap.erase_action(&"toggle_combat_log")


func test_wheel_over_menu_turns_page_and_is_consumed() -> void:
	var hud: SkirmishHud = await _spawn_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	hud.set_selection_context(_worker_context(true))
	hud.set_build_menu_available(true)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(menu.get_page_count(), 2, "build roster spans two pages")
	assert_eq(menu.get_page(), 0)
	var window: Window = get_scene_tree().root
	var center: Vector2 = menu.get_tiles_grid().get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = center
	motion.global_position = center
	window.push_input(motion)
	await get_scene_tree().process_frame
	var wheel_down := InputEventMouseButton.new()
	wheel_down.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel_down.pressed = true
	wheel_down.factor = 1.0
	wheel_down.position = center
	wheel_down.global_position = center
	window.push_input(wheel_down)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(menu.get_page(), 1, "wheel down over the menu turns to the next page")
	var wheel_up := InputEventMouseButton.new()
	wheel_up.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel_up.pressed = true
	wheel_up.factor = 1.0
	wheel_up.position = center
	wheel_up.global_position = center
	window.push_input(wheel_up)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(menu.get_page(), 0, "wheel up returns to the first page")
