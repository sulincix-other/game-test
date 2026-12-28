extends "res://tests/framework/test_case.gd"
## Integration tests for the garrison alarm UI/input on the real SkirmishMatch
## scene: G key calls/dismisses (selected hosts or all own hosts), HUD Garrison
## tab tile labels/status, selection card garrison status, and the selection-
## only GarrisonAuraVisualLayer (hidden by default/unselected/other selections,
## visible for own selected TC with linked tower rings).

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1
const ENEMY: int = 2
const TC: StringName = &"building.town_center"
const WATCH: StringName = &"building.watchtower"


func _spawn_match() -> SkirmishMatch:
	MatchSetupState.reset()
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	assert_not_null(packed, "skirmish_match.tscn loads")
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Variant = match_scene.get_world()
	if world != null and world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	if world != null and world.has_method("set_physics_process"):
		world.call("set_physics_process", false)
	match_scene.get_camera_rig().edge_pan_enabled = false
	await wait_physics_frames(6)
	match_scene.refresh_hud()
	await wait_physics_frames(3)
	return match_scene


func _settle() -> void:
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	await wait_physics_frames(2)


func _own_tc(world: Variant) -> BuildingEntity:
	for building: BuildingEntity in world.call("get_buildings", PLAYER):
		if building.definition != null and building.definition.building_id == TC and building.is_constructed():
			return building
	return null


func _own_soldier(world: Variant) -> SkirmishUnitEntity:
	for unit: SkirmishUnitEntity in world.call("get_units", PLAYER):
		if unit.is_alive() and not unit.is_worker():
			return unit
	return null


func _push_key(keycode: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.keycode = keycode
	event.pressed = true
	get_scene_tree().root.push_input(event)


func _select_garrison_tab(match_scene: SkirmishMatch, building: Variant) -> SkirmishCommandMenu:
	match_scene.get_selection().select_only(building)
	match_scene.refresh_hud()
	await _settle()
	var hud: SkirmishHud = match_scene.get_hud()
	var menu: SkirmishCommandMenu = hud.get_command_menu()
	if menu.get_active_tab() != &"garrison":
		menu.tab_selected.emit(&"garrison")
		await _settle()
	return menu


func test_g_key_tile_status_and_selection_only_aura() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var selection: SkirmishSelection = match_scene.get_selection()
	var layer: GarrisonAuraVisualLayer = match_scene.get_garrison_aura_layer()
	var tc: BuildingEntity = _own_tc(world)
	var soldier: SkirmishUnitEntity = _own_soldier(world)
	assert_not_null(tc, "own Town Center exists")
	assert_not_null(soldier, "own soldier exists")
	assert_not_null(layer, "match creates the garrison aura layer")
	if tc == null or soldier == null or layer == null:
		return
	var tc_id: int = tc.entity_id
	# Hidden by default and for non-host/unit selections; no persistent aura.
	assert_false(layer.visible, "aura layer starts hidden")
	assert_eq(layer.get_ring_count(), 0, "no rings before any host selection")
	selection.clear()
	await _settle()
	assert_false(layer.has_visible_auras(), "empty selection keeps auras hidden")
	selection.select_only(soldier)
	await _settle()
	assert_false(layer.has_visible_auras(), "unit selection shows no garrison aura")
	assert_eq(hud.get_command_menu().get_tab_ids().has(&"garrison"), false, "unit selection has no Garrison tab")
	# Selecting the own completed TC shows only its aura ring (gold, 12 m).
	selection.select_only(tc)
	await _settle()
	assert_true(layer.visible, "selected own TC shows the aura layer")
	assert_eq(layer.get_ring_entity_ids(), [tc_id] as Array[int], "only the selected TC ring is drawn")
	assert_true(layer.is_ring_anchor(tc_id))
	assert_almost_eq(layer.get_ring_radius(tc_id), 12.0, 0.001, "TC aura radius 12 m")
	# A watchtower inside the TC aura adds its own linked blue ring.
	var watch: BuildingEntity = world.call(
		"_spawn_building", PLAYER, WATCH,
		tc.global_position + Vector3(8.0, 0.0, 0.0), true
	) as BuildingEntity
	assert_not_null(watch, "watchtower spawned inside TC aura")
	if watch != null:
		selection.clear()
		await _settle()
		assert_false(layer.has_visible_auras(), "deselect clears auras")
		selection.select_only(tc)
		await _settle()
		assert_eq(layer.get_ring_entity_ids(), [tc_id, watch.entity_id] as Array[int], "linked tower ring drawn with TC")
		assert_almost_eq(layer.get_ring_radius(watch.entity_id), 7.0, 0.001, "linked watchtower ring 7 m")
		assert_false(layer.is_ring_anchor(watch.entity_id), "linked tower ring uses linked style")
	# Deselect hides again even while the alarm is active.
	selection.clear()
	await _settle()
	assert_false(layer.has_visible_auras(), "selection cleared hides aura")
	# HUD Garrison tab exists on the selected own host with tile + status.
	var menu: SkirmishCommandMenu = await _select_garrison_tab(match_scene, tc)
	assert_eq(menu.get_context(), &"building", "TC uses building context")
	assert_true(menu.get_tab_ids().has(&"garrison"), "own host exposes Garrison tab")
	assert_true(menu.get_all_tile_ids().has("garrison_alarm"), "Garrison tile exists")
	assert_eq(hud.get_garrison_tile_label(), "Call Workers", "inactive tile label")
	assert_eq(hud.get_garrison_status_text(), "Garrison 0 / 10 · Alarm off", "inactive status text")
	assert_true(hud.get_selection_status_text().contains("Garrison 0 / 10 · Alarm off"), "selection card includes garrison status")
	# Pressing the tile calls the alarm: starting workers inside aura are sheltered.
	assert_true(hud.press_garrison_alarm_tile(), "Garrison tile press accepted")
	await _settle()
	var state: Dictionary = world.call("get_garrison_state", tc_id) as Dictionary
	assert_true(bool(state.get("active", false)), "tile press activates alarm")
	assert_eq(int(state.get("worker_count", 0)), 2, "two starting workers sheltered")
	assert_eq(hud.get_garrison_tile_label(), "Dismiss Workers", "active tile label switches")
	assert_true(hud.get_garrison_status_text().begins_with("Garrison 2 / 10 · Alarm active"), "active status text shown: %s" % hud.get_garrison_status_text())
	assert_true(hud.get_selection_status_text().contains("Garrison 2 / 10 · Alarm active"), "selection card reflects active alarm")
	# G key with the TC selected toggles the alarm off (manual dismiss).
	_push_key(KEY_G)
	await _settle()
	state = world.call("get_garrison_state", tc_id) as Dictionary
	assert_false(bool(state.get("active", true)), "G key dismisses active selected-host alarm")
	assert_eq(int(state.get("worker_count", -1)), 0)
	assert_true(hud.get_garrison_status_text() == "Garrison 0 / 10 · Alarm off", "status back to Alarm off")
	assert_eq(hud.get_garrison_tile_label(), "Call Workers")
	# G key with the TC selected toggles it back on.
	_push_key(KEY_G)
	await _settle()
	state = world.call("get_garrison_state", tc_id) as Dictionary
	assert_true(bool(state.get("active", false)), "G key calls alarm for selected host")
	assert_eq(int(state.get("worker_count", 0)), 2, "workers sheltered again by G")
	# With no selected host, G targets all own hosts: TC active + watchtower
	# inactive -> activates the inactive host; next press (all active) dismisses both.
	selection.clear()
	await _settle()
	assert_false(layer.has_visible_auras(), "aura hidden with empty selection while alarm active")
	var watch_id: int = watch.entity_id if watch != null else 0
	_push_key(KEY_G)
	await _settle()
	state = world.call("get_garrison_state", tc_id) as Dictionary
	assert_true(bool(state.get("active", false)), "G with no selection keeps/activates TC")
	if watch_id > 0:
		assert_true(bool((world.call("get_garrison_state", watch_id) as Dictionary).get("active", false)), "G with no selection activates the other own host too")
	_push_key(KEY_G)
	await _settle()
	state = world.call("get_garrison_state", tc_id) as Dictionary
	assert_false(bool(state.get("active", true)), "G with no selection dismisses all own hosts when all are active")
	if watch_id > 0:
		assert_false(bool((world.call("get_garrison_state", watch_id) as Dictionary).get("active", true)), "other own host dismissed too")
	_push_key(KEY_G)
	await _settle()
	state = world.call("get_garrison_state", tc_id) as Dictionary
	assert_true(bool(state.get("active", false)), "G with no selection calls all own hosts")
	assert_false(layer.has_visible_auras(), "alarm does not force auras visible while unselected")
	# A selected host turns the aura back on; selecting another entity hides it.
	selection.select_only(tc)
	await _settle()
	assert_true(layer.has_visible_auras(), "selecting host re-shows selection-only aura")
	selection.select_only(soldier)
	await _settle()
	assert_false(layer.has_visible_auras(), "switching to a unit hides the aura")
	# Enemy building selection never shows an aura (select enemy TC if present).
	for building: BuildingEntity in world.call("get_buildings", ENEMY):
		if building.definition != null and building.definition.building_id == TC:
			selection.select_only(building)
			await _settle()
			assert_false(layer.has_visible_auras(), "enemy Town Center selection shows no aura")
			break
