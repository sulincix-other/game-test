extends "res://tests/framework/test_case.gd"
## Integration tests for the match-flow presentation layer: territory HUD
## panel + minimap objective markers, rich result overlay, pause menu surrender
## confirmation, authoritative surrender routing and clean rematch.

const MATCH_PATH: String = "res://scenes/match/skirmish_match.tscn"
const HUD_PATH: String = "res://scenes/ui/skirmish_hud.tscn"
const PAUSE_PATH: String = "res://scenes/ui/pause_menu.tscn"
const CROSSROADS_PATH: String = "res://data/territory/crossroads.tres"
const RIVER_FORD_PATH: String = "res://data/territory/river_ford.tres"
const OLD_WATCH_PATH: String = "res://data/territory/old_watch.tres"
const PLAYER: int = 1
const ENEMY: int = 2
const MISSING_SETTINGS: String = "user://__missing_match_flow_hud.cfg"


class TerritoryStubWorld extends Node3D:
	var enabled: bool = true
	var sites: Array = []
	var elapsed: float = 125.0
	var remaining: float = 475.0
	var sudden: bool = false
	var active: Array = [1, 2]
	var scores: Dictionary = {1: 120.4, 2: 45.0}
	var team_ids: Dictionary = {1: 1, 2: 2}

	func get_bounds() -> Rect2:
		return Rect2(-32.0, -32.0, 64.0, 64.0)

	func is_territory_enabled() -> bool:
		return enabled

	func get_territory_options() -> Dictionary:
		return {
			"territory_enabled": enabled,
			"match_time_limit_seconds": 600.0,
			"score_target": 300.0,
		}

	func get_match_elapsed_seconds() -> float:
		return elapsed

	func get_match_time_remaining() -> float:
		return remaining

	func is_sudden_death() -> bool:
		return sudden

	func get_active_player_ids() -> Array:
		return active.duplicate()

	func get_player_team(player_id: int) -> int:
		return int(team_ids.get(player_id, player_id))

	func get_match_result() -> Dictionary:
		return {"team_scores": scores}

	func get_team_score(team_id: int) -> float:
		return float(scores.get(team_id, 0.0))

	func get_capture_sites() -> Array:
		return sites


class LegacyStubWorld extends Node3D:
	func get_bounds() -> Rect2:
		return Rect2(-32.0, -32.0, 64.0, 64.0)


## SkirmishWorld subclass adding the pending COMBAT resign intent for tests.
class ResignWorld extends SkirmishWorld:
	var resign_requests: int = 0
	var reject_next: bool = false

	func request_resign(player_id: int) -> bool:
		resign_requests += 1
		if reject_next or _match_over or not is_active_player(player_id):
			return false
		var winner_id: int = 0
		for candidate: int in _active_player_ids:
			if candidate != player_id:
				winner_id = candidate
				break
		_end_match(winner_id, &"resign")
		return true


func before_each() -> void:
	MatchSetupState.reset()
	GameSettings.load_settings(MISSING_SETTINGS)


func after_each() -> void:
	MatchSetupState.reset()
	GameSettings.load_settings(MISSING_SETTINGS)


func _site(
	path: String, site_id: StringName, position: Vector3, owner_team: int,
	capturing_team: int, progress: float, contested: bool
) -> Dictionary:
	return {
		"site_id": site_id,
		"definition": load(path) as CaptureSiteDefinition,
		"position": position,
		"owner_team": owner_team,
		"capturing_team": capturing_team,
		"progress": progress,
		"contested": contested,
	}


func _fill_three_sites(world: TerritoryStubWorld) -> void:
	world.sites = [
		_site(CROSSROADS_PATH, &"site.crossroads", Vector3(-12.0, 0.0, -6.0), 1, 0, 0.0, false),
		_site(RIVER_FORD_PATH, &"site.river_ford", Vector3(4.0, 0.0, 2.0), 0, 2, 0.42, true),
		_site(OLD_WATCH_PATH, &"site.old_watch", Vector3(18.0, 0.0, 14.0), 2, 0, 0.0, false),
	]


func _spawn_hud(world: Node3D) -> SkirmishHud:
	var packed: PackedScene = load(HUD_PATH) as PackedScene
	assert_not_null(packed, "skirmish_hud.tscn loads")
	if packed == null:
		return null
	var hud: SkirmishHud = packed.instantiate() as SkirmishHud
	add_root_node(hud)
	await wait_physics_frames(2)
	hud.configure(world)
	var minimap: SkirmishMinimap = hud.get_minimap()
	if minimap != null:
		minimap.configure(world, null, null, null)
	await wait_physics_frames(2)
	return hud


func _spawn_pause_menu() -> PauseMenu:
	var packed: PackedScene = load(PAUSE_PATH) as PackedScene
	if packed == null:
		assert_not_null(packed, "pause_menu.tscn loads")
		return null
	var menu: PauseMenu = packed.instantiate() as PauseMenu
	add_root_node(menu)
	await wait_physics_frames(2)
	return menu


func _result_snapshot(overrides: Dictionary = {}) -> Dictionary:
	var snapshot: Dictionary = {
		"winner_player_id": 1,
		"winner_team_id": 1,
		"reason": &"town_center_destroyed",
		"local_player_id": 1,
		"local_team": 1,
		"elapsed_seconds": 372.0,
		"teams": [1, 2],
		"team_scores": {1: 240.0, 2: 120.0},
		"sites": [
			{"owner_team": 1}, {"owner_team": 1}, {"owner_team": 2},
		],
		"map_name": "Test Valley",
		"seed": 4242,
		"nation": "Aurelith",
		"hero": "Aurelia",
		"tracked_stats": {
			"units_trained": 12,
			"units_lost": 4,
			"buildings_built": 5,
			"buildings_lost": 1,
			"heroes_recalled": 2,
			"resources_gathered": null,
		},
	}
	for key: Variant in overrides.keys():
		snapshot[key] = overrides[key]
	return snapshot


func test_territory_hud_panel_tick_and_minimap_objective_markers() -> void:
	var world := TerritoryStubWorld.new()
	world.name = "TerritoryStub"
	add_root_node(world)
	_fill_three_sites(world)
	var hud: SkirmishHud = await _spawn_hud(world)
	if hud == null:
		return
	hud.refresh_territory_hud()
	var minimap: SkirmishMinimap = hud.get_minimap()
	if minimap != null:
		minimap.refresh()
	await wait_physics_frames(2)

	# Territory panel visible and populated from the stub world.
	assert_true(hud.is_territory_hud_visible(), "territory HUD visible when enabled")
	var panel: TerritoryHudPanel = hud.get_territory_panel()
	assert_not_null(panel)
	if panel == null:
		return
	assert_eq(panel.get_clock_primary_text(), "Elapsed 02:05", "elapsed time is primary (no countdown)")
	assert_eq(panel.get_clock_secondary_text(), "No time limit  ·  Last team standing wins", "unlimited combat-only note")
	var scores: Array[String] = panel.get_score_entry_texts()
	assert_eq(scores.size(), 2, "two team score entries")
	if scores.size() == 2:
		assert_eq(scores[0], "You 120", "local team score entry")
		assert_eq(scores[1], "Enemy 45", "enemy team score entry")
	assert_eq(panel.get_site_row_count(), 3, "three capture-site rows")
	assert_eq(panel.get_site_status_label(0).text, "You holds", "owned site status")
	var contested_status: Label = panel.get_site_status_label(1)
	assert_not_null(contested_status)
	if contested_status != null:
		assert_true(contested_status.text.contains("Contested"), "contested status text (%s)" % contested_status.text)
		assert_true(contested_status.text.contains("42%"), "contested capture percent shown")
	var bar: ProgressBar = panel.get_site_progress_bar(1)
	assert_not_null(bar, "site progress bar exists")
	if bar != null:
		assert_almost_eq(bar.value, 42.0, 0.01, "progress bar reflects capture progress")
	assert_eq(panel.get_site_row_view(2).get("display_name", ""), "Old Watch", "third site name")
	var view: Dictionary = hud.get_territory_view()
	assert_eq(int(view.get("local_sites", -1)), 1, "one site held by local team")

	# Initial minimap markers before any world mutation: A owned, B neutral contested.
	var initial_markers: Array[Dictionary] = minimap.get_objective_markers()
	if initial_markers.size() == 3:
		assert_eq(initial_markers[0]["letter"], "A", "initial marker A")
		assert_eq(initial_markers[1]["letter"], "B", "initial marker B")
		assert_eq(initial_markers[2]["letter"], "C", "initial marker C")
		assert_eq(initial_markers[0]["owner_color"], MinimapObjectiveLayer.owner_color(1), "initial local color")
		assert_eq(initial_markers[1]["owner_color"], MinimapObjectiveLayer.NEUTRAL_COLOR, "initial neutral color")
		assert_eq(initial_markers[2]["owner_color"], AccessibilityPalette.team_color(2), "initial enemy color")
		assert_true(bool(initial_markers[1]["contested"]), "initial contested marker flagged")
		assert_almost_eq(float(initial_markers[1]["progress"]), 0.42, 0.001, "initial marker progress")
		assert_true(bool(initial_markers[0]["is_local_owned"]), "initial local-owned marker")
		assert_true(minimap.has_contested_objective(), "initial contested pulse active")

	# Panel fits the top-left corner clear of the centred match strip and minimap.
	var panel_rect: Rect2 = panel.get_global_rect()
	var strip: Control = hud.get_match_strip()
	var minimap_rect: Rect2 = minimap.get_global_rect()
	assert_false(panel_rect.intersects(strip.get_global_rect()), "territory panel clear of match strip")
	assert_false(panel_rect.intersects(minimap_rect), "territory panel clear of minimap")
	var viewport_rect: Rect2 = (hud.get_node(^"Root") as Control).get_viewport_rect()
	assert_true(viewport_rect.encloses(panel_rect), "territory panel inside viewport (%s)" % panel_rect)

	# Signal-style refreshed state updates elapsed clock, scores, score-tie
	# sudden death + contested.
	world.elapsed = 600.0
	world.remaining = 0.0
	world.sudden = true
	world.scores[1] = 300.0
	world.sites[1]["contested"] = false
	world.sites[1]["capturing_team"] = 0
	world.sites[1]["progress"] = 1.0
	world.sites[1]["owner_team"] = 2
	hud.refresh_territory_hud()
	assert_eq(panel.get_clock_primary_text(), "Elapsed 10:00", "elapsed clock stays primary (no sudden death)")
	assert_eq(panel.get_clock_secondary_text(), "No time limit  ·  Last team standing wins",
		"combat-only subtitle; no sudden death")
	assert_eq(panel.get_site_status_label(1).text, "Enemy holds", "captured site shows new owner")
	minimap.refresh()
	assert_false(minimap.has_contested_objective(), "minimap contested flag cleared once resolved")

	# 4 Hz auto-process tick: changing stub data is picked up without manual refresh.
	world.scores[2] = 333.0
	panel.set_process(true)
	panel._process(0.30)
	var ticked: Array[String] = panel.get_score_entry_texts()
	if ticked.size() == 2:
		assert_eq(ticked[1], "Enemy 333", "panel tick refreshed score from world")
	hud.set_territory_auto_process(false)
	assert_false(panel.is_auto_processing(), "territory panel auto-process toggled off")
	hud.set_territory_auto_process(true)
	assert_true(panel.is_auto_processing(), "territory panel auto-process toggled on")

	# Minimap markers refresh after the site changed owner.
	if minimap == null:
		return
	minimap.refresh()
	assert_eq(minimap.get_objective_marker_count(), 3, "three minimap objective markers")
	var markers: Array[Dictionary] = minimap.get_objective_markers()
	if markers.size() == 3:
		assert_eq(markers[0]["letter"], "A", "first marker letter A")
		assert_eq(markers[1]["letter"], "B")
		assert_eq(markers[2]["letter"], "C")
		assert_eq(markers[0]["owner_color"], MinimapObjectiveLayer.owner_color(1), "local team color")
		assert_eq(markers[1]["owner_color"], AccessibilityPalette.team_color(2), "captured marker team color")
		assert_eq(markers[2]["owner_color"], AccessibilityPalette.team_color(2), "enemy team color")
		assert_true(markers[0]["is_local_owned"], "local-owned marker highlighted")
		assert_false(markers[2]["is_local_owned"])

	# Re-enable contested state and verify pulse redraw path + contested marker.
	world.sites[1]["contested"] = true
	world.sites[1]["owner_team"] = 0
	world.sites[1]["capturing_team"] = 1
	world.sites[1]["progress"] = 0.6
	minimap.refresh()
	assert_true(minimap.has_contested_objective(), "contested objective flagged on minimap")
	var refreshed: Array[Dictionary] = minimap.get_objective_markers()
	if refreshed.size() == 3:
		assert_true(refreshed[1]["contested"], "contested marker flagged")
		assert_almost_eq(float(refreshed[1]["progress"]), 0.6, 0.001, "marker progress arc value")
		assert_eq(refreshed[1]["capturing_team"], 1, "capturing team carried to marker")
	minimap.advance(0.05)

	# Disabled territory or missing API hides panel and clears markers.
	world.enabled = false
	hud.refresh_territory_hud()
	minimap.refresh()
	assert_false(hud.is_territory_hud_visible(), "panel hidden when territory disabled")
	assert_eq(minimap.get_objective_marker_count(), 0, "markers cleared when territory disabled")
	assert_false(minimap.has_contested_objective())
	var legacy := LegacyStubWorld.new()
	legacy.name = "LegacyStub"
	add_root_node(legacy)
	hud.configure(legacy)
	minimap.configure(legacy, null, null, null)
	hud.refresh_territory_hud()
	minimap.refresh()
	assert_false(hud.is_territory_hud_visible(), "panel hidden for world without territory API")
	assert_eq(minimap.get_objective_marker_count(), 0, "no markers without territory API")


func test_rich_result_overlay_buttons_legacy_contract_and_input_block() -> void:
	var world := LegacyStubWorld.new()
	world.name = "ResultHudStub"
	add_root_node(world)
	var hud: SkirmishHud = await _spawn_hud(world)
	if hud == null:
		return
	var rematches: Array[int] = [0]
	var menus: Array[int] = [0]
	hud.result_rematch_requested.connect(func() -> void: rematches[0] += 1)
	hud.result_menu_requested.connect(func() -> void: menus[0] += 1)

	# Rich victory overlay: title, reason, message, meta, stats, buttons.
	hud.show_match_result(_result_snapshot())
	await wait_physics_frames(2)
	assert_true(hud.is_result_visible(), "rich result overlay visible")
	assert_true(hud.is_result_rich(), "rich result flag set")
	assert_eq(hud.get_result_title(), "VICTORY", "victory title")
	assert_eq(
		hud.get_result_message(),
		"The enemy Town Center has fallen. Test Valley is yours.",
		"legacy town-center victory message preserved"
	)
	assert_eq(hud.get_result_reason_text(), "Enemy Town Center destroyed", "reason line from details panel")
	assert_eq(hud.get_result_prompt_text(), MatchResultModel.RESULT_PROMPT_TEXT, "rich prompt text")
	assert_true(hud.are_result_buttons_visible(), "rich result buttons visible")
	var details: MatchResultPanel = hud.get_result_details_panel()
	assert_not_null(details)
	if details == null:
		return
	assert_true(details.visible, "details panel visible")
	assert_eq(details.get_winner_text(), "Winner: You (Team 1)", "winner line")
	assert_eq(
		details.get_meta_text(), "Test Valley #4242  ·  Aurelith  ·  Hero: Aurelia", "meta line"
	)
	assert_eq(details.get_stat_row_count(), 9, "nine stat rows")
	assert_eq(details.get_stat_value("duration"), "06:12")
	assert_eq(details.get_stat_value("territory_score"), "You 240  ·  Enemy 120")
	assert_eq(details.get_stat_value("sites_held"), "2 / 3")
	assert_eq(details.get_stat_value("resources_gathered"), MatchResultModel.UNAVAILABLE)
	assert_eq(details.get_stat_value("units_trained"), "12")
	assert_eq(details.get_stat_value("buildings_built"), "5")
	assert_eq(details.get_stat_value("heroes_recalled"), "2")
	var rematch_button: Button = hud.get_result_rematch_button()
	var menu_button: Button = hud.get_result_return_button()
	assert_eq(rematch_button.text, "Rematch", "rematch button label")
	assert_eq(menu_button.text, "Return to Menu", "return to menu button label")
	var overlay: Control = hud.get_result_overlay()
	assert_true(overlay.visible, "result overlay root visible")
	var backdrop: ColorRect = overlay.get_node(^"ResultBackdrop") as ColorRect
	assert_eq(backdrop.mouse_filter, Control.MOUSE_FILTER_STOP, "backdrop blocks world input")
	# Rich overlay lets mouse events reach its buttons while still open.
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = rematch_button.get_global_rect().get_center()
	hud._input(click)
	assert_true(hud.press_result_rematch(), "rematch button press accepted")
	assert_true(hud.press_result_return_to_menu(), "return button press accepted")
	assert_eq(rematches[0], 1, "rematch signal emitted once")
	assert_eq(menus[0], 1, "menu signal emitted once")
	assert_true(hud.is_result_visible(), "pressing buttons leaves closing to the match")

	# Defeat by time limit renders defeat palette, reason and unavailable rows.
	hud.show_match_result(_result_snapshot({
		"winner_player_id": 2, "winner_team_id": 2, "reason": &"time_limit",
		"elapsed_seconds": 600.0, "team_scores": {1: 100.0, 2: 260.0},
		"sites": [{"owner_team": 2}],
		"tracked_stats": {"units_trained": 3, "resources_gathered": null},
	}))
	await wait_physics_frames(1)
	assert_eq(hud.get_result_title(), "DEFEAT", "defeat title")
	assert_eq(hud.get_result_reason_text(), "Time limit reached", "time limit reason")
	assert_eq(
		hud.get_result_message(), "Time ran out with the enemy ahead on territory score.",
		"time limit defeat message"
	)
	if details != null:
		assert_eq(details.get_stat_value("duration"), "10:00")
		assert_eq(details.get_stat_value("sites_held"), "0 / 1")
		assert_eq(details.get_stat_value("units_trained"), "3")
		assert_eq(details.get_stat_value("units_lost"), MatchResultModel.UNAVAILABLE)
		assert_eq(details.get_stat_value("resources_gathered"), MatchResultModel.UNAVAILABLE)

	# Draw by sudden death.
	hud.show_match_result(_result_snapshot({
		"winner_player_id": 0, "winner_team_id": 0, "reason": &"sudden_death",
		"team_scores": {1: 25.0, 2: 25.0}, "sites": [],
	}))
	await wait_physics_frames(1)
	assert_eq(hud.get_result_title(), "DRAW", "draw title")
	assert_eq(hud.get_result_reason_text(), "Sudden death tiebreak", "sudden death reason")
	if details != null:
		assert_eq(details.get_winner_text(), "Draw — no winner", "draw winner line")
		assert_eq(details.get_stat_value("sites_held"), MatchResultModel.UNAVAILABLE)

	# Legacy show_result(title, message) API still renders compact prompt only.
	hud.show_result("VICTORY", "Legacy message")
	await wait_physics_frames(1)
	assert_true(hud.is_result_visible(), "legacy result visible")
	assert_false(hud.is_result_rich(), "legacy result is not rich")
	assert_eq(hud.get_result_title(), "VICTORY")
	assert_eq(hud.get_result_message(), "Legacy message")
	assert_eq(
		hud.get_result_prompt_text(), SkirmishHudFormat.RESULT_PROMPT_TEXT,
		"legacy prompt text preserved"
	)
	if details != null:
		assert_false(details.visible, "details hidden for legacy result")
	assert_eq(hud.get_result_stats().size(), 0, "legacy result exposes no rich stats")
	assert_false(hud.are_result_buttons_visible(), "rich buttons hidden for legacy result")
	# Legacy overlay consumes mouse input so clicks cannot leak into the world.
	var legacy_click := InputEventMouseButton.new()
	legacy_click.button_index = MOUSE_BUTTON_LEFT
	legacy_click.pressed = true
	legacy_click.position = Vector2(120.0, 120.0)
	hud._input(legacy_click)
	assert_false(hud.press_result_rematch(), "hidden rematch button cannot emit")
	assert_eq(rematches[0], 1, "no extra rematch signal after legacy switch")
	hud.hide_result()
	await wait_physics_frames(1)
	assert_false(hud.is_result_visible(), "hide_result hides overlay")
	assert_false(hud.is_result_rich(), "hide_result clears rich flag")
	if details != null:
		assert_false(details.visible, "hide_result hides details")


func test_pause_menu_surrender_confirmation_modal_and_availability() -> void:
	var menu: PauseMenu = await _spawn_pause_menu()
	if menu == null:
		return
	var requests: Array[int] = [0]
	menu.surrender_requested.connect(func() -> void: requests[0] += 1)
	assert_false(menu.is_surrender_available(), "surrender unavailable by default")
	var button: Button = menu.get_surrender_button()
	assert_not_null(button, "Surrender button exists")
	if button == null:
		return
	assert_false(button.visible, "Surrender button hidden when unavailable")
	menu.open()
	assert_false(menu.open_surrender_confirm(), "cannot open confirm while unavailable")
	menu.close()

	menu.set_surrender_available(true)
	assert_true(menu.is_surrender_available(), "surrender enabled")
	menu.open()
	await wait_physics_frames(1)
	assert_true(button.visible, "Surrender button visible when available")
	assert_true(button.is_visible_in_tree(), "Surrender button in tree when open")
	var panel_rect: Rect2 = (menu.get_node(^"Root/Center/PanelBorder") as Control).get_global_rect()
	assert_true(panel_rect.encloses(button.get_global_rect()), "Surrender button inside pause panel")
	button.pressed.emit()
	assert_true(menu.is_surrender_confirm_open(), "Surrender opens confirmation modal")
	var confirm_overlay: Control = menu.get_node(^"Root/SurrenderConfirm") as Control
	assert_not_null(confirm_overlay, "confirmation overlay exists")
	assert_true(confirm_overlay.visible, "confirmation overlay visible")
	assert_eq(confirm_overlay.mouse_filter, Control.MOUSE_FILTER_STOP, "modal blocks pause buttons")
	var message: Label = menu.get_surrender_confirm_label()
	assert_not_null(message)
	if message != null:
		assert_eq(message.text, "Surrender and end the match?", "confirmation copy")
	assert_eq(menu.get_surrender_confirm_text(), "Surrender and end the match?")
	var cancel: Button = menu.get_surrender_cancel_button()
	var confirm: Button = menu.get_surrender_confirm_button()
	assert_not_null(cancel, "Cancel button exists")
	assert_not_null(confirm, "Confirm button exists")
	if cancel == null or confirm == null:
		return
	assert_eq(cancel.text, "Cancel")
	assert_true(confirm.text.contains("Confirm"), "confirm label (%s)" % confirm.text)
	assert_eq(menu.get_resume_button().focus_mode, Control.FOCUS_NONE, "pause buttons lose focus under modal")
	assert_eq(cancel.focus_mode, Control.FOCUS_ALL, "cancel button focusable in modal")
	assert_eq(requests[0], 0, "opening confirm does not emit surrender")

	# Cancel closes modal, keeps pause open, never emits surrender.
	cancel.pressed.emit()
	assert_false(menu.is_surrender_confirm_open(), "Cancel closes modal")
	assert_false(confirm_overlay.visible, "confirmation overlay hidden")
	assert_true(menu.is_open(), "Cancel keeps pause menu open")
	assert_eq(requests[0], 0, "Cancel does not emit surrender_requested")
	assert_eq(menu.get_resume_button().focus_mode, Control.FOCUS_ALL, "pause buttons focus restored")
	assert_eq(button.focus_mode, Control.FOCUS_ALL, "Surrender button focusable again")

	# Confirm closes modal and emits exactly one surrender_requested.
	button.pressed.emit()
	assert_true(menu.is_surrender_confirm_open())
	confirm.pressed.emit()
	assert_false(menu.is_surrender_confirm_open(), "Confirm closes modal")
	assert_eq(requests[0], 1, "Confirm emits surrender_requested once")
	assert_true(menu.is_open(), "Confirm leaves closing to the match")
	assert_false(confirm_overlay.visible)

	# Disabling availability hides the button and closes any open modal.
	button.pressed.emit()
	assert_true(menu.is_surrender_confirm_open())
	menu.set_surrender_available(false)
	assert_false(button.visible, "Surrender button hidden when disabled again")
	assert_false(menu.is_surrender_confirm_open(), "disabling closes confirmation modal")
	assert_false(confirm_overlay.visible)
	menu.open()
	assert_true(menu.is_open(), "reopening pause works after disabling surrender")
	menu.close()


func _esc_event() -> InputEventAction:
	var event := InputEventAction.new()
	event.action = &"cancel_action"
	event.pressed = true
	return event


func _spawn_match(use_resign_world: bool = false) -> SkirmishMatch:
	MatchSetupState.reset()
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale")
	MatchSetupState.resolve_and_store(4242)
	var packed: PackedScene = load(MATCH_PATH) as PackedScene
	assert_not_null(packed, "skirmish_match.tscn loads")
	if packed == null:
		return null
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	if use_resign_world:
		var base_world: Node = match_scene.get_node_or_null(^"SkirmishWorld")
		assert_not_null(base_world, "match scene ships a SkirmishWorld child")
		if base_world != null:
			match_scene.remove_child(base_world)
			base_world.free()
			var resign_world := ResignWorld.new()
			resign_world.name = "SkirmishWorld"
			match_scene.add_child(resign_world)
	add_root_node(match_scene)
	var world: Variant = match_scene.get_world()
	if world != null and world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	if world != null and world.has_method("set_physics_process"):
		world.call("set_physics_process", false)
	var rig: RtsCameraController = match_scene.get_camera_rig()
	if rig != null:
		rig.edge_pan_enabled = false
	await wait_physics_frames(6)
	match_scene.refresh_hud()
	await wait_physics_frames(3)
	return match_scene


func _advance_world(world: Variant, seconds: float, step: float = 1.0) -> float:
	var advanced: float = 0.0
	while advanced < seconds and not bool(world.call("is_match_over")):
		var slice: float = minf(step, seconds - advanced)
		world.call("advance", slice)
		advanced += slice
	return advanced


func test_real_match_territory_hud_combat_result_and_rematch() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	if match_scene == null:
		return
	var world: Variant = match_scene.get_world()
	var hud: SkirmishHud = match_scene.get_hud()
	var pause: PauseMenu = match_scene.get_pause_menu()
	assert_true(bool(world.call("is_territory_enabled")), "normal skirmish launch enables territory")
	var minimap: SkirmishMinimap = match_scene.get_minimap()
	assert_not_null(minimap)
	if minimap == null:
		return
	minimap.refresh()
	hud.refresh_territory_hud()
	await wait_physics_frames(2)
	assert_true(hud.is_territory_hud_visible(), "territory HUD visible in real match")
	var panel: TerritoryHudPanel = hud.get_territory_panel()
	assert_not_null(panel)
	if panel == null:
		return
	assert_eq(panel.get_site_row_count(), 1, "2-player map places one capture site")
	assert_true(panel.get_clock_primary_text().begins_with("Elapsed "),
		"elapsed clock shown (no countdown)")
	assert_eq(panel.get_clock_secondary_text(), "No time limit  ·  Last team standing wins", "unlimited combat-only note in real match")
	var scores: Array[String] = panel.get_score_entry_texts()
	assert_eq(scores.size(), 2, "two team score entries in 1v1")
	assert_eq(minimap.get_objective_marker_count(), 1, "one minimap objective marker in real match")
	var panel_rect: Rect2 = panel.get_global_rect()
	var strip_rect: Rect2 = hud.get_match_strip().get_global_rect()
	assert_false(panel_rect.intersects(strip_rect), "real match territory panel clear of match strip")
	assert_almost_eq(panel.get_site_progress_bar(0).value, 0.0, 0.01, "uncontested site starts empty")

	# Tracker derives counters from real entities/signals, then resets cleanly.
	var tracker: MatchStatsTracker = match_scene.get_match_stats_tracker()
	tracker.reset()
	var units: Array = world.call("get_units", PLAYER) as Array
	var buildings: Array = world.call("get_buildings", PLAYER) as Array
	assert_true(units.size() > 0 and buildings.size() > 0, "real match spawned units and buildings")
	if units.size() > 0 and buildings.size() > 0:
		var unit: Variant = units[0]
		var building: Variant = buildings[0]
		tracker.record_unit_trained(unit)
		tracker.record_building_completed(building)
		tracker.record_hero_spawned(PLAYER)
		tracker.record_hero_spawned(PLAYER)
		tracker.record_entity_spawned(unit)
		tracker.record_entity_spawned(building)
		tracker.record_entity_removed(int(unit.get("entity_id")))
		tracker.record_entity_removed(int(building.get("entity_id")))
		var tracked: Dictionary = tracker.get_stats_for(PLAYER, true)
		assert_eq(int(tracked["units_trained"]), 1, "trained unit counted")
		assert_eq(int(tracked["units_lost"]), 1, "removed tracked unit counted as lost")
		assert_eq(int(tracked["buildings_built"]), 1, "completed building counted")
		assert_eq(int(tracked["buildings_lost"]), 1, "removed tracked building counted as lost")
		assert_eq(int(tracked["heroes_recalled"]), 1, "second hero spawn counted as recall")
		assert_true(tracker.get_stats_for(PLAYER, false)["heroes_recalled"] == null, "recalls unavailable without heroes")
		tracker.record_entity_spawned(unit)
		tracker.record_unit_owner_changed(unit, ENEMY)
		tracker.record_entity_removed(int(unit.get("entity_id")))
		assert_eq(int(tracker.get_stats_for(ENEMY, true)["units_lost"]), 1, "converted unit loss credited to new owner")
	tracker.reset()
	assert_eq(int(tracker.get_stats_for(PLAYER, true)["units_trained"]), 0, "tracker reset clears counters")

	# Real SkirmishWorld exposes request_resign: pause surrender is available
	# and cancelling the confirmation leaves the live match untouched.
	assert_true(match_scene.can_surrender(), "surrender available with world resign API")
	match_scene.open_pause_menu()
	assert_true(pause.is_surrender_available(), "pause shows Surrender for real match")
	if pause.get_surrender_button() != null:
		assert_true(pause.get_surrender_button().visible, "Surrender button visible in real match")
	assert_true(pause.open_surrender_confirm(), "confirmation opens while surrender available")
	assert_true(pause.is_surrender_confirm_open(), "surrender confirmation modal open")
	pause.close_surrender_confirm()
	assert_false(pause.is_surrender_confirm_open(), "confirmation closes on cancel")
	match_scene.close_pause_menu()
	assert_false(bool(world.call("is_match_over")), "cancelled confirmation never ends the match")

	# Real capture: stand one own unit in the first site radius until captured.
	var sites: Array = world.call("get_capture_sites") as Array
	assert_eq(sites.size(), 1, "world exposes one placed site on 2-player map")
	var first_site: Dictionary = sites[0] as Dictionary
	var site_id: StringName = first_site.get("site_id", &"") as StringName
	var site_pos: Vector3 = first_site.get("position", Vector3.ZERO) as Vector3
	if units.size() > 0:
		var capturer: Node3D = units[0] as Node3D
		if capturer != null:
			capturer.global_position = Vector3(site_pos.x, capturer.global_position.y, site_pos.z)
	_advance_world(world, 9.5, 0.5)
	await wait_physics_frames(2)
	var site_state: Dictionary = world.call("get_capture_site", site_id) as Dictionary
	assert_eq(int(site_state.get("owner_team", 0)), 1, "own unit captured the first site")
	assert_greater(float(world.call("get_team_score", PLAYER)), 0.0, "captured site accrues score")
	assert_eq(panel.get_site_status_label(0).text, "You holds", "HUD refreshed on capture signal")
	var live_markers: Array[Dictionary] = minimap.get_objective_markers()
	if live_markers.size() == 1:
		assert_eq(int(live_markers[0].get("owner_team", 0)), 1, "minimap marker refreshed on capture signal")
		assert_true(bool(live_markers[0].get("is_local_owned", false)), "captured marker marked local-owned")
	else:
		assert_eq(live_markers.size(), 1, "minimap keeps one marker after capture")

	# Territory score never ends the match: advancing past any legacy target
	# leaves the match live. Combat elimination is the only victory.
	var advanced: float = _advance_world(world, 910.0, 1.0)
	assert_false(bool(world.call("is_match_over")), "score never ends the match (advanced %.1fs)" % advanced)
	assert_false(bool(world.call("is_sudden_death")), "no sudden death")
	assert_greater(float(world.call("get_team_score", PLAYER)), 600.0, "score still accrues past the legacy target")
	var enemy_buildings: Array = world.call("get_buildings", ENEMY) as Array
	var enemy_tc: Variant = null
	for candidate: Variant in enemy_buildings:
		if candidate != null and candidate.get("definition") != null and candidate.get("definition").building_id == &"building.town_center":
			enemy_tc = candidate
			break
	assert_not_null(enemy_tc, "enemy Town Center exists for the combat finish")
	if enemy_tc != null:
		enemy_tc.get_state().apply_damage(99999.0)
	_advance_world(world, 0.2, 0.1)
	await wait_physics_frames(2)
	assert_true(bool(world.call("is_match_over")), "destroying the enemy Town Center ends the match")
	assert_true(match_scene.is_match_over(), "match observes authoritative match over")
	var result: Dictionary = world.call("get_match_result") as Dictionary
	assert_eq(StringName(str(result.get("reason", &""))), &"town_center_destroyed", "combat victory reason")
	assert_eq(int(result.get("winner_player_id", -1)), PLAYER, "the side that destroys the enemy wins")
	var final_elapsed: float = float(result.get("elapsed_seconds", 0.0))
	assert_true(final_elapsed > 900.0, "match lasted past the old score target (%.1fs)" % final_elapsed)
	assert_true(hud.is_result_visible(), "result overlay visible at match end")
	assert_true(hud.is_result_rich(), "result overlay uses rich layout")
	assert_eq(hud.get_result_title(), "VICTORY", "victory title for combat win")
	assert_eq(hud.get_result_reason_text(), "Enemy Town Center destroyed", "combat reason line")
	assert_eq(
		hud.get_result_message(),
		"The enemy Town Center has fallen. Test Valley is yours.",
		"combat victory message"
	)
	assert_true(hud.are_result_buttons_visible(), "result buttons visible")
	var details: MatchResultPanel = hud.get_result_details_panel()
	assert_not_null(details)
	if details != null:
		assert_eq(details.get_winner_text(), "Winner: You (Team 1)", "local player credited as winner")
		assert_eq(
			details.get_stat_value("duration"), TerritoryHudModel.format_clock(final_elapsed),
			"duration matches authoritative elapsed"
		)
		assert_eq(details.get_stat_value("sites_held"), "1 / 1", "captured site counted as held")
		var expected_gathered: String = MatchResultModel.format_resources_gathered(
			world.call("get_match_resources_gathered", PLAYER)
		)
		assert_eq(
			details.get_stat_value("resources_gathered"), expected_gathered,
			"result shows authoritative gathered totals"
		)
		assert_eq(details.get_stat_value("units_trained"), "0", "no units trained while idle")
		var heroes_enabled: bool = bool(world.call("is_heroes_enabled"))
		var expected_recalls: String = "0" if heroes_enabled else MatchResultModel.UNAVAILABLE
		assert_eq(details.get_stat_value("heroes_recalled"), expected_recalls, "hero recalls availability follows heroes flag")
		var score_text: String = details.get_stat_value("territory_score")
		assert_true(score_text.begins_with("You "), "territory score line starts with local score (%s)" % score_text)
		assert_true(score_text.contains("Enemy 0"), "enemy idle score is zero (%s)" % score_text)
		var meta: String = details.get_meta_text()
		assert_true(meta.contains("Test Valley"), "meta line names the map (%s)" % meta)
		assert_true(meta.contains("#4242"), "meta line includes match seed")
	assert_false(pause.is_surrender_available(), "surrender stays unavailable after match over")

	# Rematch button triggers the clean restart path (embedded -> signal).
	var restarts: Array[int] = [0]
	var menus: Array[int] = [0]
	match_scene.restart_requested.connect(func() -> void: restarts[0] += 1)
	match_scene.main_menu_requested.connect(func() -> void: menus[0] += 1)
	assert_true(hud.press_result_rematch(), "rematch press reaches button")
	assert_eq(restarts[0], 1, "rematch requests restart/rematch once")
	assert_false(hud.is_result_visible(), "rematch hides the result overlay")
	assert_false(hud.is_result_rich(), "rematch clears rich result state")
	assert_eq(int(tracker.get_stats_for(PLAYER, true)["units_trained"]), 0, "tracker reset on rematch")
	# Return to Menu button emits its intent and leaves scene swapping to the match.
	hud.show_match_result(match_scene.build_match_result_snapshot())
	await wait_physics_frames(2)
	assert_true(hud.press_result_return_to_menu(), "return-to-menu press reaches button")
	assert_eq(menus[0], 1, "return to menu signal emitted once")
	assert_eq(restarts[0], 1, "return to menu does not restart")


func test_real_match_surrender_confirm_ends_match_with_resign_result() -> void:
	var match_scene: SkirmishMatch = await _spawn_match(true)
	if match_scene == null:
		return
	var world: Variant = match_scene.get_world()
	var resign_world: ResignWorld = world as ResignWorld
	assert_not_null(resign_world, "test world exposes request_resign")
	if resign_world == null:
		return
	var hud: SkirmishHud = match_scene.get_hud()
	var pause: PauseMenu = match_scene.get_pause_menu()
	assert_true(match_scene.can_surrender(), "surrender available when world exposes request_resign")
	match_scene.open_pause_menu()
	await wait_physics_frames(1)
	assert_true(pause.is_surrender_available(), "pause shows Surrender for resign-capable world")
	var surrender_button: Button = pause.get_surrender_button()
	assert_not_null(surrender_button)
	if surrender_button == null:
		return
	assert_true(surrender_button.visible and surrender_button.is_visible_in_tree(), "Surrender button visible")

	# Surrender -> confirmation -> Esc cancels without touching the world.
	surrender_button.pressed.emit()
	assert_true(pause.is_surrender_confirm_open(), "Surrender opens confirmation modal")
	match_scene._unhandled_input(_esc_event())
	assert_false(pause.is_surrender_confirm_open(), "Esc closes the confirmation modal first")
	assert_true(match_scene.is_pause_menu_open(), "pause menu stays open after cancelling confirmation")
	assert_true(match_scene.is_menu_paused(), "match stays paused after cancelling confirmation")
	assert_false(bool(world.call("is_match_over")), "cancelled confirmation does not end the match")
	assert_eq(resign_world.resign_requests, 0, "cancelled confirmation never calls request_resign")

	# Surrender -> Cancel button also aborts safely.
	surrender_button.pressed.emit()
	var cancel: Button = pause.get_surrender_cancel_button()
	assert_not_null(cancel)
	if cancel != null:
		cancel.pressed.emit()
	assert_false(pause.is_surrender_confirm_open(), "Cancel closes confirmation modal")
	assert_eq(resign_world.resign_requests, 0, "Cancel never calls request_resign")

	# Surrender -> Confirm forwards to world.request_resign(player_id).
	surrender_button.pressed.emit()
	var confirm: Button = pause.get_surrender_confirm_button()
	assert_not_null(confirm)
	if confirm == null:
		return
	confirm.pressed.emit()
	await wait_physics_frames(2)
	assert_eq(resign_world.resign_requests, 1, "Confirm calls authoritative request_resign once")
	assert_true(bool(world.call("is_match_over")), "world ends the match on accepted resign")
	assert_true(match_scene.is_match_over(), "match receives match_ended from world")
	assert_false(match_scene.is_pause_menu_open(), "confirmed surrender closes pause menu")
	assert_false(match_scene.is_menu_paused(), "confirmed surrender unpauses presentation")
	assert_true(hud.is_result_visible() and hud.is_result_rich(), "resign shows rich result overlay")
	assert_eq(hud.get_result_title(), "DEFEAT", "local player resigned -> DEFEAT")
	assert_eq(hud.get_result_reason_text(), "You surrendered", "resign reason line")
	assert_eq(hud.get_result_message(), "You surrendered the match.", "resign message")
	assert_eq(hud.get_result_prompt_text(), MatchResultModel.RESULT_PROMPT_TEXT, "rich prompt on resign")
	var details: MatchResultPanel = hud.get_result_details_panel()
	if details != null:
		assert_eq(details.get_winner_text(), "Winner: Player 2 (Team 2)", "opponent credited as winner")
		assert_true(hud.are_result_buttons_visible(), "resign result shows Rematch / Return to Menu")
		assert_eq(
			details.get_stat_value("resources_gathered"),
			MatchResultModel.format_resources_gathered(
				resign_world.get_match_resources_gathered(PLAYER)
			),
			"resign result shows authoritative gathered totals"
		)
	assert_false(pause.is_surrender_available(), "surrender hidden after match over")
	# Repeated requests after match over are refused and never re-emit.
	assert_false(match_scene.request_surrender(), "surrender refused once match is over")
	assert_eq(resign_world.resign_requests, 1, "no extra request_resign after match over")
