extends "res://tests/framework/test_case.gd"
## Loading overlay (autoload) presentation contract + staged match startup.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const SKIRMISH_SCENE: String = "res://scenes/match/skirmish_match.tscn"
const NETWORK_MATCH_SCENE: String = "res://scenes/match/network_skirmish_match.tscn"


func _loading_screen() -> Node:
	return get_scene_tree().root.get_node_or_null("LoadingScreen")


func _overlay() -> Control:
	var loading: Node = _loading_screen()
	if loading == null:
		return null
	return loading.find_child("LoadingOverlay", true, false) as Control


func test_overlay_shows_stages_and_finishes() -> void:
	var loading: Node = _loading_screen()
	assert_not_null(loading, "LoadingScreen autoload exists")
	if loading == null:
		return
	loading.call("finish_loading")
	var overlay: Control = _overlay()
	assert_not_null(overlay, "LoadingOverlay node exists")
	assert_false(bool(loading.call("is_loading")), "loading hidden by default")
	assert_false(overlay.visible, "overlay hidden by default")
	assert_eq(overlay.mouse_filter, Control.MOUSE_FILTER_IGNORE, "hidden overlay never blocks input")
	loading.call("show_loading", "Preparing the Battlefield", "Mainland Valley · Seed 321", 0.25)
	assert_true(bool(loading.call("is_loading")), "show_loading marks loading active")
	assert_true(overlay.visible, "overlay visible")
	assert_eq(overlay.mouse_filter, Control.MOUSE_FILTER_STOP, "overlay blocks input while loading")
	var title_label: Label = loading.find_child("LoadingTitle", true, false) as Label
	var subtitle_label: Label = loading.find_child("LoadingSubtitle", true, false) as Label
	var status_label: Label = loading.find_child("LoadingStatus", true, false) as Label
	var progress: Control = loading.find_child("LoadingProgress", true, false) as Control
	var kicker: Label = loading.find_child("LoadingKicker", true, false) as Label
	var tip_label: Label = loading.find_child("LoadingTip", true, false) as Label
	assert_not_null(title_label, "loading title exists")
	assert_not_null(subtitle_label, "loading subtitle exists")
	assert_not_null(status_label, "loading stage label exists")
	assert_not_null(progress, "loading progress bar exists")
	assert_not_null(kicker, "loading kicker exists")
	assert_not_null(tip_label, "loading tip exists")
	if title_label != null:
		assert_eq(title_label.text, "Preparing the Battlefield", "title text applied")
	if subtitle_label != null:
		assert_eq(subtitle_label.text, "Mainland Valley · Seed 321", "subtitle text applied")
		assert_true(subtitle_label.visible, "subtitle visible when provided")
	if status_label != null:
		assert_eq(status_label.text, "Preparing the battlefield…", "initial status text")
	loading.call("set_stage", "Planting forests…", 0.6)
	if status_label != null:
		assert_eq(status_label.text, "Planting forests…", "set_stage updates status text")
	loading.call("finish_loading")
	assert_false(bool(loading.call("is_loading")), "finish_loading clears loading state")
	assert_false(overlay.visible, "overlay hidden after finish")
	assert_eq(overlay.mouse_filter, Control.MOUSE_FILTER_IGNORE, "finished overlay stops blocking input")


func test_titles_and_subtitles_for_match_scenes() -> void:
	var loading: Node = _loading_screen()
	assert_not_null(loading, "LoadingScreen autoload exists")
	if loading == null:
		return
	assert_eq(String(loading.call("loading_title_for_scene", SKIRMISH_SCENE)), "Preparing the Battlefield", "skirmish loading title")
	assert_eq(String(loading.call("loading_title_for_scene", NETWORK_MATCH_SCENE)), "Joining Network Match", "network match loading title")
	assert_true(bool(loading.call("is_match_scene", SKIRMISH_SCENE)), "skirmish scene is a heavy match scene")
	assert_true(bool(loading.call("is_match_scene", NETWORK_MATCH_SCENE)), "network match scene is a heavy match scene")
	assert_false(bool(loading.call("is_match_scene", "res://scenes/menus/main_menu.tscn")), "menu scenes skip the loading overlay")
	MatchSetupState.reset()
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", 321, &"duel", {}, &"mainland")
	MatchSetupState.resolve_and_store(321)
	var subtitle: String = String(loading.call("loading_subtitle_for_scene", SKIRMISH_SCENE))
	assert_true(subtitle.contains("Seed 321"), "subtitle carries the match seed (%s)" % subtitle)
	assert_true(subtitle.contains("Aurelith"), "subtitle names the player nation (%s)" % subtitle)
	assert_true(subtitle.contains("Ironvale"), "subtitle names the enemy nation (%s)" % subtitle)
	DedicatedConnectionState.reset()
	DedicatedConnectionState.server_name = "Keep of Dawn"
	var network_subtitle: String = String(loading.call("loading_subtitle_for_scene", NETWORK_MATCH_SCENE))
	assert_true(network_subtitle.contains("Keep of Dawn"), "network subtitle uses the connected server name (%s)" % network_subtitle)
	DedicatedConnectionState.reset()
	MatchSetupState.reset()


func test_match_scene_staged_loading_finishes_and_clears_overlay() -> void:
	var loading: Node = _loading_screen()
	assert_not_null(loading, "LoadingScreen autoload exists")
	if loading == null:
		return
	MatchSetupState.reset()
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	assert_not_null(packed, "skirmish match scene loads")
	if packed == null:
		return
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	loading.call("show_loading", "Preparing the Battlefield", "Test", -1.0)
	add_root_node(match_scene)
	var frames: int = 0
	while bool(loading.call("is_loading")) and frames < 600:
		await get_scene_tree().process_frame
		frames += 1
	assert_false(bool(loading.call("is_loading")), "staged match loading finishes and hides the overlay")
	var overlay: Control = _overlay()
	assert_true(overlay == null or not overlay.visible, "overlay hidden once the match is ready")
	var world: Variant = match_scene.get_world()
	assert_not_null(world, "world configured after staged loading")
	if world != null:
		var own_units: Array = world.call("get_units", 1) as Array
		assert_greater(float(own_units.size()), 0.0, "starting units exist after staged loading")
		assert_false((world.call("get_buildings", 1) as Array).is_empty(), "starting buildings exist after staged loading")
	assert_true(match_scene.get_hud().is_node_ready(), "HUD ready after staged loading")
