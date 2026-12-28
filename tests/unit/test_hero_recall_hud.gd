extends "res://tests/framework/test_case.gd"
## Unit tests for the Town Center Hero tab paid recall tile in the CommandMenu:
## tab/tile visibility, world `can_recall_hero` state matrix (enabled, alive,
## no fallen hero, missing resources, no space, no Town Center, heroes
## disabled), cost/tooltip text, icon registration, click signal emission and
## legacy worlds without the recall API hiding the tab.

const HUD_SCENE_PATH: String = "res://scenes/ui/skirmish_hud.tscn"


class LegacyWorld extends Node3D:
	func get_building_definition(building_id: StringName) -> Variant:
		return SkirmishContentRegistry.get_building_definition(building_id)

	func get_building_role_summary(_building_id: StringName) -> String:
		return ""

	func get_technologies_for_building(_building_id: StringName) -> Array[StringName]:
		return []


class RecallWorld extends LegacyWorld:
	var snapshot: Dictionary = {}
	var queries: Array[int] = []

	func can_recall_hero(player_id: int) -> Dictionary:
		queries.append(player_id)
		return snapshot.duplicate(true)


func _building_context(building_id: StringName, entity_id: int = 77, constructed: bool = true, progress: float = 1.0) -> Dictionary:
	return {
		"empty": false, "kind": "building", "owner": "own",
		"context_key": "building:%d:1" % entity_id,
		"icon_key": building_id, "kicker": "Your Building", "title": "Building",
		"hp_current": 1200.0, "hp_max": 1200.0, "health_text": "HP 1200 / 1200",
		"status": "Constructed" if constructed else "Under construction",
		"status_tooltip": "Constructed" if constructed else "Under construction",
		"has_own_worker": false, "building_id": building_id,
		"building_entity_id": entity_id, "constructed": constructed,
		"build_progress": progress, "show_focus": true,
	}


func _snapshot(ok: bool, reason: StringName = &"", gold: int = 150, food: int = 100) -> Dictionary:
	return {
		"ok": ok, "reason": reason,
		"cost": {"gold": gold, "food": food}, "missing": {},
		"hero_id": &"hero.ironvale_warden", "hero_name": "Ironvale Warden",
		"town_center_id": 77 if ok else 0,
	}


func _spawn(world: Node3D) -> SkirmishHud:
	var packed: PackedScene = load(HUD_SCENE_PATH) as PackedScene
	var hud: SkirmishHud = packed.instantiate() as SkirmishHud
	add_root_node(hud)
	add_root_node(world)
	await wait_physics_frames(2)
	hud.configure(world)
	await wait_physics_frames(1)
	await get_scene_tree().process_frame
	return hud


func _show_hero_tab(hud: SkirmishHud, building_id: StringName = &"building.town_center", constructed: bool = true) -> SkirmishCommandMenu:
	hud.set_selection_context(_building_context(building_id, 77, constructed))
	await get_scene_tree().process_frame
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	menu.tab_selected.emit(&"hero")
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	return menu


func test_town_center_hero_tab_enabled_tile_cost_tooltip_and_click() -> void:
	var world := RecallWorld.new()
	world.snapshot = _snapshot(true)
	var hud: SkirmishHud = await _spawn(world)
	var requests: Array[int] = [0]
	hud.hero_recall_requested.connect(func() -> void: requests[0] += 1)
	hud.set_selection_context(_building_context(&"building.town_center"))
	await get_scene_tree().process_frame
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	assert_eq(menu.get_context(), &"building")
	assert_true(menu.get_tab_ids().has(&"hero"), "completed Town Center exposes the Hero tab")
	assert_eq(hud.get_hero_recall_tile_id(), "recall_hero", "tile id exposed while Hero tab available")
	menu.tab_selected.emit(&"hero")
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(menu.get_active_tab(), &"hero")
	assert_eq(menu.get_all_tile_ids(), ["recall_hero"], "Hero tab holds the single recall tile")
	assert_eq(hud.get_hero_recall_tile_id(), "recall_hero")
	assert_true(world.queries.size() >= 1 and world.queries[world.queries.size() - 1] == 1, "world queried for local player 1")
	var data: Dictionary = hud.get_tile_data("recall_hero")
	assert_eq(String(data.get("name", "")), "Ironvale Warden Recall", "tile name uses hero display name")
	assert_eq(StringName(str(data.get("action", &""))), &"recall_hero", "tile action is recall_hero")
	assert_eq(StringName(str(data.get("icon_key", &""))), &"action.recall_hero", "tile uses the recall icon")
	assert_eq(data.get("cost"), {"gold": 150, "food": 100}, "cost strip carries gold and food from world")
	assert_eq(String(data.get("cost_text", "")), "150g 100f", "compact cost formatter used for cost strip")
	assert_false(bool(data.get("dim", true)), "enabled recall tile is not dimmed")
	assert_false(bool(data.get("disabled", true)), "enabled recall tile is clickable")
	assert_eq(String(data.get("state_text", "")), "Recall to Town Center", "state text names recall destination")
	var tooltip: String = hud.get_tile_tooltip("recall_hero")
	assert_true(tooltip.contains("Ironvale Warden Recall"), "tooltip names the hero")
	assert_true(tooltip.contains("150"), "tooltip lists the gold cost")
	assert_true(tooltip.contains("Recall to Town Center"), "tooltip names the ready state")
	var button: Button = hud.get_tile_button("recall_hero")
	assert_not_null(button, "recall tile button exists")
	if button != null:
		assert_false(button.disabled, "ready recall button is enabled")
		button.pressed.emit()
	await get_scene_tree().process_frame
	assert_eq(requests[0], 1, "pressing the tile emits hero_recall_requested once")


func test_recall_tile_disabled_state_matrix() -> void:
	var world := RecallWorld.new()
	var hud: SkirmishHud = await _spawn(world)
	var cases: Array[Dictionary] = [
		{"reason": &"hero_alive", "text": "Hero is alive", "missing": {}},
		{"reason": &"no_fallen_hero", "text": "No fallen hero", "missing": {}},
		{"reason": &"not_enough_resources", "text": "Need 40 gold, 25 food", "missing": {"gold": 40, "food": 25}},
		{"reason": &"not_enough_resources", "text": "Need 70 gold", "missing": {"gold": 70}},
		{"reason": &"town_center_required", "text": "A completed Town Center is required to recall your hero", "missing": {}},
		{"reason": &"no_space", "text": "No free space beside the Town Center", "missing": {}},
		{"reason": &"heroes_disabled", "text": "Heroes are not enabled in this match", "missing": {}},
		{"reason": &"match_over", "text": "The match is already over", "missing": {}},
		{"reason": &"eliminated", "text": "Your nation has been eliminated", "missing": {}},
	]
	for entry: Dictionary in cases:
		var snap: Dictionary = _snapshot(false, entry["reason"] as StringName)
		snap["missing"] = entry["missing"]
		world.snapshot = snap
		var menu: SkirmishCommandMenu = await _show_hero_tab(hud)
		assert_eq(menu.get_active_tab(), &"hero", "Hero tab stays selected for %s" % String(entry["reason"]))
		var data: Dictionary = hud.get_tile_data("recall_hero")
		assert_true(bool(data.get("dim", false)), "tile is dimmed for %s" % String(entry["reason"]))
		assert_true(bool(data.get("disabled", false)), "tile is disabled for %s" % String(entry["reason"]))
		assert_eq(String(data.get("state_text", "")), String(entry["text"]), "state text for %s" % String(entry["reason"]))
		assert_true(hud.get_tile_tooltip("recall_hero").contains(String(entry["text"])), "tooltip repeats the disabled reason")
		var button: Button = hud.get_tile_button("recall_hero")
		assert_true(button != null and button.disabled, "button disabled for %s" % String(entry["reason"]))


func test_hero_tab_hidden_for_non_town_center_site_and_legacy_world() -> void:
	var legacy := LegacyWorld.new()
	var legacy_hud: SkirmishHud = await _spawn(legacy)
	legacy_hud.set_selection_context(_building_context(&"building.town_center"))
	await get_scene_tree().process_frame
	var legacy_menu: SkirmishCommandMenu = legacy_hud.get_command_menu()
	assert_false(legacy_menu.get_tab_ids().has(&"hero"), "world without can_recall_hero hides the Hero tab")
	assert_eq(legacy_hud.get_hero_recall_tile_id(), "", "no recall tile id on legacy world")

	var world := RecallWorld.new()
	world.snapshot = _snapshot(true)
	var hud: SkirmishHud = await _spawn(world)
	hud.set_selection_context(_building_context(&"building.barracks"))
	await get_scene_tree().process_frame
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	assert_false(menu.get_tab_ids().has(&"hero"), "Barracks never exposes the Hero tab")
	assert_eq(hud.get_hero_recall_tile_id(), "", "non Town Center has no recall tile")

	hud.set_selection_context(_building_context(&"building.town_center", 88, false, 0.4))
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_eq(menu.get_context(), &"building_progress", "under-construction Town Center uses progress view")
	assert_eq(menu.get_tab_ids().size(), 0, "construction site exposes no tabs")
	assert_eq(hud.get_hero_recall_tile_id(), "", "construction site has no recall tile")

	# Switching back to a completed Town Center restores the Hero tab.
	hud.set_selection_context(_building_context(&"building.town_center", 77, true, 1.0))
	await get_scene_tree().process_frame
	assert_true(menu.get_tab_ids().has(&"hero"), "Hero tab returns for completed Town Center")

	assert_true(SkirmishHudIcons.is_known_key(&"action.recall_hero"), "recall icon key is registered")
	var icon: Texture2D = SkirmishHudIcons.get_icon(&"action.recall_hero")
	assert_not_null(icon, "recall icon texture is generated")
	if icon != null:
		assert_eq(icon.get_width(), 48, "recall icon is 48 px wide")
