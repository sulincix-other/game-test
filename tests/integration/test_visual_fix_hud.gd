extends "res://tests/framework/test_case.gd"
## Match/HUD tests: live inspect passive_income/health_note target fields,
## HUD/command-menu large-text live scaling, transport card instruction,
## Garrison G key badge, and local match relic/income layer hookup.

const PLAYER: int = 1
const ENEMY: int = 2
const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const MISSING_PATH: String = "user://__missing_visual_fix_hud.cfg"
const TEMP_SETTINGS_PATH: String = "user://test_visual_fix_hud.cfg"


class HpStubWorld extends Node3D:
	func get_building_definition(building_id: StringName) -> BuildingDefinition:
		return SkirmishContentRegistry.get_building_definition(building_id)

	func get_nation_building_hp_multiplier(_player_id: int) -> float:
		return 0.9

	func get_buildings(_player_id: int) -> Array:
		return []


func before_each() -> void:
	GameSettings.load_settings(MISSING_PATH)
	GameSettings.set_save_path_override(TEMP_SETTINGS_PATH)
	GameSettings.set_value(&"colorblind_mode", AccessibilityPalette.MODE_OFF)
	GameSettings.set_value(&"text_size", GameSettings.TEXT_SIZE_NORMAL)
	EventBus.reset()


func after_each() -> void:
	GameSettings.set_value(&"colorblind_mode", AccessibilityPalette.MODE_OFF)
	GameSettings.set_value(&"text_size", GameSettings.TEXT_SIZE_NORMAL)
	WarsOfZurnaTheme.get_theme()
	GameSettings.set_save_path_override("")
	GameSettings.load_settings(MISSING_PATH)
	MatchSetupState.reset()
	EventBus.reset()


func _spawn_match() -> SkirmishMatch:
	MatchSetupState.reset()
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", 4242, &"duel", {
		"fog_of_war_enabled": false, "fog_start_explored": true,
		"auto_attack_enabled": false, "heroes_enabled": true,
	})
	MatchSetupState.resolve_and_store(4242)
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: SkirmishWorld = match_scene.get_world() as SkirmishWorld
	if world != null:
		world.set_ai_enabled(false)
		world.set_physics_process(false)
	match_scene.get_camera_rig().edge_pan_enabled = false
	await wait_physics_frames(6)
	var hud: SkirmishHud = match_scene.get_hud()
	hud.onboarding_hints_enabled = false
	hud.dismiss_onboarding_hints()
	hud.show_feedback("", false)
	match_scene.refresh_hud()
	await wait_physics_frames(3)
	return match_scene


func _settle() -> void:
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	await wait_physics_frames(2)


func _own_tc(world: SkirmishWorld) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(PLAYER):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func test_inspect_target_live_passive_income_and_health_note() -> void:
	# Pure contract: health note when nation modifier changes effective max HP.
	var stub := HpStubWorld.new()
	add_root_node(stub)
	var direct: Dictionary = {"kind": &"building", "id": "building.market"}
	SkirmishInspectLiveFields.enrich_building_target(direct, stub, PLAYER, &"building.market", 0, 378.0)
	assert_eq(float(direct.get("health_base_max", 0.0)), 420.0, "base max health recorded")
	assert_eq(float(direct.get("health_effective_max", 0.0)), 378.0, "effective max health recorded")
	var note: String = str(direct.get("health_note", ""))
	assert_true(note.contains("Base 420") and note.contains("nation -10%") and note.contains("378"), "health note: %s" % note)
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: SkirmishWorld = match_scene.get_world() as SkirmishWorld
	var hud: SkirmishHud = match_scene.get_hud()
	var tc: BuildingEntity = _own_tc(world)
	assert_not_null(tc, "own Town Center exists")
	if tc == null:
		return
	var tc_id: int = tc.entity_id
	match_scene.get_selection().select_only(tc)
	match_scene.refresh_hud()
	await _settle()
	assert_true(hud.open_selection_inspect(), "TC selection inspect opens")
	var tc_target: Dictionary = hud.get_inspect_target()
	hud.close_inspect()
	assert_eq(StringName(str(tc_target.get("kind", &""))), &"building", "TC inspect target building")
	var nation_mult: float = world.get_nation_building_hp_multiplier(PLAYER)
	if absf(nation_mult - 1.0) > 0.005:
		assert_true(tc_target.has("health_note"), "effective HP note supplied when nation modifier active")
		assert_almost_eq(float(tc_target.get("health_base_max", 0.0)), tc.definition.max_health, 0.01, "def base max in target")
	# Market + Trader: inactive then active live passive income in inspect target.
	var anchor: Vector3 = tc.global_position
	var market: BuildingEntity = world.call(
		"_spawn_building", PLAYER, &"building.market", anchor + Vector3(8.0, 0.0, 0.0), true
	) as BuildingEntity
	assert_not_null(market, "own Market spawned")
	if market == null:
		return
	match_scene.get_selection().select_only(market)
	match_scene.refresh_hud()
	await _settle()
	assert_true(hud.open_selection_inspect(), "Market inspect opens (inactive)")
	var inactive_target: Dictionary = hud.get_inspect_target()
	hud.close_inspect()
	assert_eq(StringName(str(inactive_target.get("kind", &""))), &"building")
	assert_eq(String(str(inactive_target.get("id", ""))), "building.market")
	var inactive_live: Dictionary = inactive_target.get("passive_income", {}) as Dictionary
	assert_true(inactive_live.has("active") and inactive_live.has("effective_rate") and inactive_live.has("summary"), "passive_income contract keys")
	assert_false(bool(inactive_live.get("active", true)), "Market passive income inactive without Trader")
	assert_almost_eq(float(inactive_live.get("effective_rate", -1.0)), 0.0, 0.0001, "inactive effective rate 0")
	var worker: SkirmishUnitEntity = world.call(
		"_spawn_unit", PLAYER, &"unit.worker", anchor + Vector3(4.0, 0.0, 2.0)
	) as SkirmishUnitEntity
	assert_not_null(worker, "worker spawned for Trader")
	if worker == null:
		return
	var spec: WorkerSpecializationDefinition = world.get_worker_specialization_definition(&"worker.trader")
	assert_true(worker.apply_specialization(spec), "worker specialized as Trader")
	match_scene.get_selection().select_only(market)
	match_scene.refresh_hud()
	await _settle()
	assert_true(hud.open_selection_inspect(), "Market inspect opens (active)")
	var active_target: Dictionary = hud.get_inspect_target()
	hud.close_inspect()
	var active_live: Dictionary = active_target.get("passive_income", {}) as Dictionary
	assert_true(bool(active_live.get("active", false)), "Market passive income active with Trader")
	assert_greater(float(active_live.get("effective_rate", 0.0)), 0.0, "active effective gold rate > 0")
	assert_true(str(active_live.get("summary", "")).contains("gold /s"), "live summary names gold/s: %s" % str(active_live.get("summary", "")))
	# Selecting an enemy/building never yields a hero target; own hero selection does.
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero, "own hero exists")
	if hero != null:
		match_scene.get_selection().select_only(hero)
		match_scene.refresh_hud()
		await _settle()
		assert_true(hud.open_selection_inspect(), "hero inspect opens")
		var hero_target: Dictionary = hud.get_inspect_target()
		hud.close_inspect()
		assert_eq(StringName(str(hero_target.get("kind", &""))), &"hero", "hero selection inspect kind hero")
	var market_target: Dictionary = {"kind": &"building", "id": "building.market", "building_id": &"building.market"}
	SkirmishInspectLiveFields.enrich_building_target(market_target, world, PLAYER, &"building.market", market.entity_id, market.get_max_health())
	var live_preview: Dictionary = market_target.get("passive_income", {}) as Dictionary
	assert_true(bool(live_preview.get("active", false)), "helper enriches by entity id")


func test_hud_large_text_live_scaling() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var hud: SkirmishHud = match_scene.get_hud()
	await _settle()
	var feedback: Label = hud.get_node("%FeedbackLabel") as Label
	assert_not_null(feedback, "feedback toast label exists")
	assert_true(_hud_has_text_proxy(hud), "HUD root has text-size refresh proxy")
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	assert_true(menu.get_node_or_null(^"TextSizeRefreshProxy") != null, "command menu has text-size refresh proxy")
	var normal_size: int = feedback.get_theme_font_size("font_size")
	assert_eq(normal_size, WarsOfZurnaTheme.scale_font_size(15), "feedback label normal scaled size")
	GameSettings.set_value(&"text_size", GameSettings.TEXT_SIZE_LARGE)
	WarsOfZurnaTheme.get_theme()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var large_size: int = feedback.get_theme_font_size("font_size")
	assert_eq(large_size, WarsOfZurnaTheme.scale_font_size(15), "feedback label follows large text live")
	assert_true(large_size > normal_size, "large text grows feedback label")
	var scaled_labels: int = 0
	for node: Node in menu.find_children("*", "Label", true, false):
		var label: Label = node as Label
		if label == null or not label.has_meta(&"base_font_size"):
			continue
		scaled_labels += 1
		var base: int = int(label.get_meta(&"base_font_size"))
		assert_eq(label.get_theme_font_size("font_size"), WarsOfZurnaTheme.scale_font_size(base), "%s follows large text" % label.name)
	assert_greater(float(scaled_labels), 3.0, "command menu labels register base sizes")
	# Back to normal live (hud feedback label returns to design size).
	GameSettings.set_value(&"text_size", GameSettings.TEXT_SIZE_NORMAL)
	WarsOfZurnaTheme.get_theme()
	await get_scene_tree().process_frame
	assert_eq(feedback.get_theme_font_size("font_size"), WarsOfZurnaTheme.scale_font_size(15), "feedback label returns to normal")


func _hud_has_text_proxy(hud: SkirmishHud) -> bool:
	return hud.get_node_or_null(^"Root/TextSizeRefreshProxy") != null


func test_transport_card_instruction_and_garrison_key_badge() -> void:
	assert_eq(SkirmishHudFormat.format_ship_transport_instruction(-1), "", "negative passengers no instruction")
	assert_eq(SkirmishHudFormat.format_ship_transport_instruction(0), "Right-click ship to embark land units.", "empty ship boarding hint")
	assert_eq(SkirmishHudFormat.format_ship_transport_instruction(3), "Right-click a valid shore to land next passenger.", "loaded ship landing hint")
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: SkirmishWorld = match_scene.get_world() as SkirmishWorld
	var hud: SkirmishHud = match_scene.get_hud()
	var tc: BuildingEntity = _own_tc(world)
	assert_not_null(tc, "own TC exists")
	if tc == null:
		return
	# Transport ship card shows cargo + right-click boarding instruction.
	var water_center: Vector2 = world.get_map_definition().water_center
	var ship: SkirmishUnitEntity = world.call(
		"_spawn_unit", PLAYER, &"unit.transport_ship", Vector3(water_center.x, 0.0, water_center.y)
	) as SkirmishUnitEntity
	assert_not_null(ship, "transport ship spawned on water")
	if ship != null:
		match_scene.get_selection().select_only(ship)
		match_scene.refresh_hud()
		await _settle()
		var ship_status: String = hud.get_selection_status_text()
		assert_true(ship_status.contains("Cargo 0 / 5"), "ship card cargo line: %s" % ship_status)
		assert_true(ship_status.contains("Right-click ship to embark land units."), "ship card boarding instruction: %s" % ship_status)
		var menu: SkirmishCommandMenu = hud.get_command_menu()
		var card_texts: Array[String] = []
		for tile_id: String in menu.get_all_tile_ids():
			card_texts.append(str(menu.get_tile_data(tile_id).get("text", "")))
		assert_true(" ".join(card_texts).contains("Right-click ship to embark land units."), "card row shows instruction")
	# Garrison tab tile carries the G key badge and card status line.
	match_scene.get_selection().select_only(tc)
	match_scene.refresh_hud()
	await _settle()
	var menu2: SkirmishCommandMenu = hud.get_command_menu()
	menu2.tab_selected.emit(&"garrison")
	await _settle()
	var garrison_tile: Dictionary = hud.get_tile_data("garrison_alarm")
	var hotkey: String = KeyBindingService.get_primary_key_label(&"garrison_alarm")
	assert_true(not hotkey.is_empty(), "garrison hotkey label exists")
	assert_eq(str(garrison_tile.get("key_text", "")), hotkey, "garrison tile key_text matches binding")
	assert_true(hud.get_garrison_status_text().contains("Garrison 0 / 10"), "garrison status text")
	assert_true(hud.get_selection_status_text().contains("Garrison 0 / 10"), "selection card includes garrison status")
	var garage_button: Button = menu2.get_tile_button("garrison_alarm")
	assert_not_null(garage_button, "garrison tile button exists")
	if garage_button != null:
		var key_label: Label = garage_button.find_child("KeyLabel", true, false) as Label
		assert_true(key_label != null and key_label.is_visible_in_tree() and key_label.text == hotkey, "G badge rendered on tile")
	assert_true(hud.press_garrison_alarm_tile(), "garrison tile press accepted")
	match_scene.refresh_hud()
	await _settle()
	var header_text: String = menu2.get_header_status_label().text
	assert_true(header_text.contains("Garrison 2 / 10 · Alarm active"), "card header shows short garrison status: %s" % header_text)
	assert_false(header_text.contains("Calm"), "card header omits long calm countdown")


func test_hud_hero_class_vs_active_skill_wording_and_result_prompt() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: SkirmishWorld = match_scene.get_world() as SkirmishWorld
	var hud: SkirmishHud = match_scene.get_hud()
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero, "own hero exists")
	if hero == null:
		return
	match_scene.get_selection().select_only(hero)
	match_scene.refresh_hud()
	await _settle()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	var tooltip: String = menu.get_header_status_label().tooltip_text
	assert_true(tooltip.contains("Next class unlock:"), "hero tooltip labels class unlock: %s" % tooltip)
	assert_true(tooltip.contains("Active skill bar:"), "hero tooltip labels active skill bar: %s" % tooltip)
	var view: Dictionary = menu.get_view()
	var status_tooltip: String = str((view.get("status", {}) as Dictionary).get("tooltip", ""))
	assert_true(status_tooltip.contains("Next class unlock:"), "hero tab status labels class unlock")
	var summary_text: String = str((view.get("detail", {}) as Dictionary).get("state", ""))
	assert_true(summary_text.contains("usable now"), "hero skill summary says usable now: %s" % summary_text)
	# Result overlay: HUD keyboard-only prompt hides while gamepad is active.
	hud.show_result("Victory", "Done")
	await _settle()
	var prompt_label: Label = hud.get_node("%ResultPromptLabel") as Label
	assert_true(prompt_label.visible, "keyboard result prompt visible by default")
	ControllerHintBar._last_input_was_gamepad = true
	await _settle()
	assert_false(prompt_label.visible, "keyboard result prompt hidden with gamepad last input")
	ControllerHintBar.reset_device_memory()
	await _settle()
	assert_true(prompt_label.visible, "keyboard result prompt returns with keyboard input")
	hud.hide_result()


func test_match_relic_and_income_layers_hooked() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: SkirmishWorld = match_scene.get_world() as SkirmishWorld
	var hud: SkirmishHud = match_scene.get_hud()
	var relic_layer: RelicPickupVisualLayer = match_scene.get_relic_visual_layer()
	var income_layer: IncomeAuraVisualLayer = match_scene.get_income_aura_layer()
	assert_not_null(relic_layer, "match creates relic visual layer")
	assert_not_null(income_layer, "match creates income aura layer")
	if relic_layer == null or income_layer == null:
		return
	assert_eq(relic_layer.get_pickup_count(), world.get_relic_pickups().size(), "match relic layer mirrors pickups")
	assert_true(relic_layer.visible, "relic beacons visible in local match")
	var tc: BuildingEntity = _own_tc(world)
	assert_not_null(tc)
	if tc == null:
		return
	var anchor: Vector3 = tc.global_position
	var farm: BuildingEntity = world.call(
		"_spawn_building", PLAYER, &"building.farm", anchor + Vector3(12.0, 0.0, 0.0), true
	) as BuildingEntity
	var field: BuildingEntity = world.call(
		"_spawn_building", PLAYER, &"building.field", anchor + Vector3(16.0, 0.0, 0.0), true
	) as BuildingEntity
	assert_not_null(farm)
	assert_not_null(field)
	if farm == null or field == null:
		return
	assert_false(income_layer.has_visible_auras(), "income aura hidden with no selection")
	match_scene.get_selection().select_only(farm)
	match_scene.refresh_hud()
	await _settle()
	assert_true(income_layer.has_visible_auras(), "selecting own Farm shows aura ring in match")
	assert_almost_eq(income_layer.get_ring_radius(farm.entity_id), 8.0, 0.001, "match Farm aura radius 8 m")
	assert_true(income_layer.has_field_highlight(field.entity_id), "own Field inside aura highlighted")
	assert_true(hud.is_inspect_open() == false, "inspect closed")
