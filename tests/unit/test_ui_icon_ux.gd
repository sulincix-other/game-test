extends "res://tests/framework/test_case.gd"
## Shared procedural UI glyph library + icon-first menu/overlay pass:
## cached textures, catalog/legend coverage, real scene controls and accessible
## names/tooltips without breaking existing labels.

const MAIN_MENU_SCENE: String = "res://scenes/menus/main_menu.tscn"
const LOCAL_LOBBY_SCENE: String = "res://scenes/menus/local_skirmish_lobby.tscn"
const NATION_SELECT_SCENE: String = "res://scenes/menus/nation_select.tscn"
const PAUSE_MENU_SCENE: String = "res://scenes/ui/pause_menu.tscn"
const HELP_OVERLAY_SCENE: String = "res://scenes/ui/help_overlay.tscn"
const SETTINGS_OVERLAY_SCENE: String = "res://scenes/ui/settings_overlay.tscn"
const HUD_SCENE: String = "res://scenes/ui/skirmish_hud.tscn"
const ONBOARDING_HINT_SCRIPT: GDScript = preload("res://scripts/presentation/skirmish/hud_onboarding_hint.gd")
const ONBOARDING_TEST_SAVE: String = "/tmp/opencode/test_onboarding_icon_ux.cfg"


func before_each() -> void:
	LocalSkirmishState.clear()
	MatchSetupState.reset()
	UiGlyphIcons.clear_cache()


func after_each() -> void:
	LocalSkirmishState.clear()
	MatchSetupState.reset()


func _assert_icon_button(button: Button, label: String, require_text: bool = true) -> void:
	assert_not_null(button, "%s button exists" % label)
	if button == null:
		return
	assert_not_null(button.icon, "%s has an icon" % label)
	if require_text:
		assert_false(button.text.strip_edges().is_empty(), "%s keeps visible text" % label)
	var accessible: String = String(button.get_meta(&"accessible_name", ""))
	assert_false(accessible.strip_edges().is_empty(), "%s has accessible name meta" % label)
	assert_false(button.tooltip_text.strip_edges().is_empty(), "%s has tooltip" % label)


func _assert_icon_only_button(button: Button, label: String) -> void:
	assert_not_null(button, "%s button exists" % label)
	if button == null:
		return
	assert_not_null(button.icon, "%s has an icon" % label)
	assert_true(button.has_meta(&"icon_only") and bool(button.get_meta(&"icon_only")), "%s marked icon-only" % label)
	assert_false(String(button.get_meta(&"accessible_name", "")).strip_edges().is_empty(), "%s keeps accessible name" % label)
	assert_false(button.tooltip_text.strip_edges().is_empty(), "%s keeps tooltip" % label)


func test_glyph_library_renders_and_caches_textures() -> void:
	var keys: Array[StringName] = UiGlyphCatalog.get_all_keys()
	assert_greater(float(keys.size()), 40.0, "catalog covers universal glyphs")
	assert_true(UiGlyphCatalog.has_glyph(&"ui.play"), "play glyph registered")
	assert_eq(UiGlyphCatalog.resolve_key(&"ui.spectate"), &"ui.eye", "alias resolves")
	for key: StringName in keys:
		var image: Image = UiGlyphIcons.draw_icon(key)
		assert_eq(image.get_width(), 48, "%s image width" % key)
		assert_eq(image.get_height(), 48, "%s image height" % key)
		var opaque: int = 0
		for y: int in range(0, 48, 4):
			for x: int in range(0, 48, 4):
				if image.get_pixel(x, y).a > 0.2:
					opaque += 1
		assert_greater(float(opaque), 4.0, "%s draws visible pixels" % key)
		var texture: Texture2D = UiGlyphIcons.get_icon(key)
		assert_not_null(texture, "%s texture cached/returned" % key)
		assert_true(UiGlyphIcons.is_cached(key), "%s present in cache" % key)
		assert_true(UiGlyphIcons.get_icon(key) == texture, "%s reuses cached texture" % key)
	var cached_before: int = UiGlyphIcons.get_cached_icon_count()
	var hud_icon: Texture2D = UiGlyphIcons.get_icon(&"hud:unit.militia")
	assert_not_null(hud_icon, "hud: prefix forwards to HudIconLoader")
	var hud_age: Texture2D = UiGlyphIcons.get_icon(&"hud:age.castle")
	assert_not_null(hud_age, "hud age icon available for legend")
	assert_true(UiGlyphIcons.get_cached_icon_count() >= cached_before, "cache count monotonic")
	for hero_class: StringName in [&"knight", &"ranger", &"rogue", &"commander", &"mage"]:
		var glyph: StringName = UiGlyphCatalog.icon_for_hero_class(hero_class)
		assert_true(keys.has(glyph), "hero class %s maps to registered glyph" % hero_class)
		assert_false(UiGlyphCatalog.label_for(glyph).strip_edges().is_empty(), "glyph label present for %s" % glyph)
	UiGlyphIcons.clear_cache()
	assert_eq(UiGlyphIcons.get_cached_icon_count(), 0, "clear_cache empties cache")


func test_icon_legend_groups_cover_language_independent_categories() -> void:
	var groups: Array[Dictionary] = UiGlyphCatalog.get_legend_groups()
	assert_greater(float(groups.size()), 5.0, "legend covers resources/roles/commands/map/stances/ages")
	var ids: Array[String] = []
	var item_total: int = 0
	for group: Dictionary in groups:
		ids.append(String(group.get("id", "")))
		var items: Array = group.get("items", []) as Array
		assert_true(items.size() >= 3, "legend group %s has compact items" % group.get("id", ""))
		for raw: Variant in items:
			var item: Dictionary = raw as Dictionary
			assert_false(UiGlyphCatalog.label_for(item.get("glyph", &"") as StringName).strip_edges().is_empty(), "legend item label")
			assert_false(String(item.get("label", "")).strip_edges().is_empty(), "legend item caption")
			item_total += 1
	for required: String in ["resources", "roles", "commands", "map", "stances", "ages"]:
		assert_true(ids.has(required), "legend includes %s group" % required)
	assert_greater(float(item_total), 24.0, "legend chips total")


func test_main_menu_icon_tiles_and_short_copy() -> void:
	var scene: PackedScene = load(MAIN_MENU_SCENE) as PackedScene
	var menu: MainMenu = scene.instantiate() as MainMenu
	menu.set("navigation_enabled", false)
	add_root_node(menu)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	_assert_icon_button(menu.get_node_or_null(^"%SkirmishButton") as Button, "Skirmish")
	_assert_icon_button(menu.get_node_or_null(^"%MultiplayerButton") as Button, "Multiplayer")
	_assert_icon_button(menu.get_node_or_null(^"%HelpButton") as Button, "Help")
	_assert_icon_button(menu.get_node_or_null(^"%QuitButton") as Button, "Quit")
	var settings_button: Button = menu.get_node_or_null(^"PageMargin/Page/TopBar/SettingsButton") as Button
	_assert_icon_button(settings_button, "Settings")
	var description: Label = menu.get_node_or_null(^"PageMargin/Page/Body/SinglePlayerCard/SingleMargin/SingleColumn/SkirmishDescription") as Label
	assert_not_null(description, "menu description label exists")
	if description != null:
		assert_less_equal(float(description.text.length()), 48.0, "menu description trimmed to short phrase")
		assert_false(description.tooltip_text.strip_edges().is_empty(), "long description moved to tooltip")
	var grid: GridContainer = menu.get_node_or_null(^"PageMargin/Page/Body/SinglePlayerCard/SingleMargin/SingleColumn/SkirmishFeatureGrid") as GridContainer
	assert_not_null(grid, "feature grid exists")
	if grid != null:
		assert_eq(grid.columns, 3, "compact 3-column icon tile grid")
		assert_eq(grid.get_child_count(), 6, "six feature tiles kept")
		for child: Node in grid.get_children():
			var tile: HBoxContainer = child as HBoxContainer
			assert_not_null(tile, "feature tile node kept")
			if tile == null:
				continue
			var icon: TextureRect = tile.get_node_or_null(^"Icon") as TextureRect
			assert_not_null(icon, "%s icon added" % tile.name)
			if icon != null:
				assert_not_null(icon.texture, "%s icon texture set" % tile.name)
			var title: Label = tile.get_node_or_null(^"Text/Title") as Label
			var detail: Label = tile.get_node_or_null(^"Text/Detail") as Label
			assert_not_null(title, "%s caption exists" % tile.name)
			if title != null:
				var words: PackedStringArray = title.text.strip_edges().split(" ", false)
				assert_true(words.size() >= 2 and words.size() <= 4, "%s caption is 2-4 words: '%s'" % [tile.name, title.text])
				assert_false(title.tooltip_text.strip_edges().is_empty(), "%s tooltip carries detail" % tile.name)
			if detail != null:
				assert_false(detail.visible, "%s verbose detail hidden" % tile.name)


func test_local_lobby_icon_controls_and_toggle_glyphs() -> void:
	var scene: PackedScene = load(LOCAL_LOBBY_SCENE) as PackedScene
	var lobby: Control = scene.instantiate() as Control
	lobby.set("navigation_enabled", false)
	add_root_node(lobby)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	_assert_icon_button(lobby.call("get_widget", &"start_button") as Button, "Lobby Start")
	_assert_icon_button(lobby.call("get_widget", &"watch_ai_button") as Button, "Watch AI vs AI")
	_assert_icon_button(lobby.call("get_widget", &"back_button") as Button, "Lobby Back")
	_assert_icon_button(lobby.call("get_widget", &"seed_random_button") as Button, "Seed Random")
	var kind_icon: TextureRect = lobby.call("get_slot_widget", 1, &"kind_icon") as TextureRect
	assert_not_null(kind_icon, "slot 1 human/AI icon exists")
	if kind_icon != null:
		assert_true(kind_icon.visible and kind_icon.texture != null, "human icon shown on seat 1")
	var team_icon: TextureRect = lobby.call("get_slot_widget", 1, &"team_icon") as TextureRect
	assert_not_null(team_icon, "slot team shield icon exists")
	if team_icon != null:
		assert_true(team_icon.visible and team_icon.texture != null, "team shield shown on active seat")
	var team_button: Button = lobby.call("get_slot_widget", 2, &"team_button") as Button
	assert_not_null(team_button, "slot team button exists")
	if team_button != null:
		assert_not_null(team_button.icon, "team button has shield icon")
	var rule_fog: Button = lobby.call("get_rule_button", "fog_of_war_enabled") as Button
	assert_not_null(rule_fog, "fog rule button exists")
	if rule_fog != null:
		assert_not_null(rule_fog.icon, "fog rule has eye glyph")
		assert_true(rule_fog.text.begins_with("Fog:"), "fog rule text shortened with state")
	var rule_auto: Button = lobby.call("get_rule_button", "auto_attack_enabled") as Button
	assert_not_null(rule_auto, "auto-attack rule button exists")
	if rule_auto != null:
		assert_not_null(rule_auto.icon, "auto-attack rule has swords glyph")
	var start_button: Button = lobby.call("get_widget", &"start_button") as Button
	assert_true(bool(lobby.call("set_watch_ai_mode", true)), "enable Watch AI vs AI")
	if start_button != null:
		assert_eq(String(start_button.text), "Watch AI vs AI", "spectator start text")
		assert_not_null(start_button.icon, "spectator start icon remains")
	if rule_fog != null:
		assert_true(rule_fog.disabled, "fog locked in spectator")
		assert_eq(String(rule_fog.get_meta(&"ui_glyph", "")), "ui.lock", "locked fog shows lock glyph")


func test_nation_select_icons_hero_buttons_and_traits() -> void:
	var scene: PackedScene = load(NATION_SELECT_SCENE) as PackedScene
	var select: Control = scene.instantiate() as Control
	select.set("navigation_enabled", false)
	add_root_node(select)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	_assert_icon_button(select.call("get_start_button") as Button, "Nation Start")
	_assert_icon_button(select.call("get_back_button") as Button, "Nation Back")
	_assert_icon_button(select.call("get_game_setup_button") as Button, "Game Setup")
	_assert_icon_button(select.call("get_seed_roll_button") as Button, "Seed Roll")
	var enemy_icon: TextureRect = select.get_node_or_null(^"PageMargin/Page/EnemyPanel/EnemyMargin/EnemyRow/EnemyTitleIcon") as TextureRect
	assert_not_null(enemy_icon, "AI opponent robot icon exists")
	if enemy_icon != null:
		assert_true(enemy_icon.visible and enemy_icon.texture != null, "AI opponent icon visible")
	var hero_buttons: Dictionary = select.call("get_hero_buttons") as Dictionary
	assert_eq(hero_buttons.size(), 8, "all eight hero buttons built")
	for hero_id: Variant in hero_buttons.keys():
		var button: Button = hero_buttons[hero_id] as Button
		assert_not_null(button.icon, "hero button %s has class icon" % hero_id)
		assert_false(button.text.strip_edges().is_empty(), "hero button %s keeps name/class text" % hero_id)
	var picker: PanelContainer = select.call("get_hero_picker") as PanelContainer
	var auto_button: Button = picker.find_child("HeroAutoButton", true, false) as Button if picker != null else null
	_assert_icon_button(auto_button, "Hero Auto / Nation Default")
	var strengths: VBoxContainer = select.get_node_or_null(^"%DetailStrengths") as VBoxContainer
	assert_not_null(strengths, "strengths rows exist")
	if strengths != null:
		assert_greater(float(strengths.get_child_count()), 0.0, "strengths populated")
		var first_row: Node = strengths.get_child(0)
		var has_icon: bool = false
		for child: Node in first_row.get_children():
			if child is TextureRect and (child as TextureRect).texture != null:
				has_icon = true
		assert_true(has_icon, "trait row carries up/strength icon")
	var subtitle: Label = select.get_node_or_null(^"PageMargin/Page/Header/HeaderText/SubtitleLabel") as Label
	if subtitle != null:
		assert_less_equal(float(subtitle.text.length()), 48.0, "nation subtitle trimmed")
		assert_false(subtitle.tooltip_text.strip_edges().is_empty(), "nation subtitle tooltip keeps detail")


func test_pause_menu_buttons_have_icons_and_compact_labels() -> void:
	var scene: PackedScene = load(PAUSE_MENU_SCENE) as PackedScene
	var pause: PauseMenu = scene.instantiate() as PauseMenu
	add_root_node(pause)
	await get_scene_tree().process_frame
	pause.set_surrender_available(true)
	pause.open()
	await get_scene_tree().process_frame
	_assert_icon_button(pause.get_resume_button(), "Resume")
	_assert_icon_button(pause.get_settings_button(), "Pause Settings")
	_assert_icon_button(pause.get_controls_button(), "Pause Controls")
	_assert_icon_button(pause.get_help_button(), "Pause Help")
	_assert_icon_button(pause.get_restart_button(), "Pause Restart")
	_assert_icon_button(pause.get_surrender_button(), "Pause Surrender")
	_assert_icon_button(pause.get_main_menu_button(), "Pause Main Menu")
	assert_true(pause.open_surrender_confirm(), "surrender confirm opens")
	_assert_icon_button(pause.get_surrender_cancel_button(), "Cancel Surrender")
	_assert_icon_button(pause.get_surrender_confirm_button(), "Confirm Surrender")
	assert_true(String(pause.get_surrender_confirm_button().text).length() <= 10, "confirm button text compact")
	pause.close()


func test_help_overlay_icon_nav_and_legend_section() -> void:
	var scene: PackedScene = load(HELP_OVERLAY_SCENE) as PackedScene
	var help: HelpOverlay = scene.instantiate() as HelpOverlay
	help.handle_cancel_input = false
	add_root_node(help)
	await get_scene_tree().process_frame
	help.open()
	await get_scene_tree().process_frame
	_assert_icon_only_button(help.get_close_button(), "Help Close")
	_assert_icon_button(help.get_done_button(), "Help Done")
	var clear_button: Button = help.get_node_or_null(^"%ClearSearchButton") as Button
	_assert_icon_button(clear_button, "Clear Search")
	var ids: Array[StringName] = help.get_section_ids()
	assert_true(ids.has(&"legend"), "Icon Legend section exists")
	for section_id: StringName in ids:
		var nav_button: Button = help.get_section_button(section_id)
		_assert_icon_button(nav_button, "Help nav %s" % section_id)
	assert_true(help.select_section(&"legend"), "legend section selectable")
	await get_scene_tree().process_frame
	var legend_panel: Control = help.find_child("IconLegend", true, false) as Control
	assert_not_null(legend_panel, "icon legend panel rendered")
	if legend_panel != null:
		var chips: Array[Node] = legend_panel.find_children("LegendChip*", "PanelContainer", true, false)
		assert_greater(float(chips.size()), 24.0, "legend renders compact icon chips")
		var group_boxes: Array[Node] = legend_panel.find_children("LegendGroup_*", "VBoxContainer", true, false)
		assert_greater(float(group_boxes.size()), 5.0, "legend renders grouped categories")
	assert_true(String(help.get_section(&"legend").get("title", "")) == "Icon Legend", "legend metadata title")
	help.set_search_query("wood")
	assert_greater(float(help.get_search_match_count()), 0.0, "search still works after legend section")
	help.set_search_query("")
	assert_true(help.select_section(&"controls"), "controls section still selectable")
	help.close()


func test_settings_overlay_icon_tabs_rows_and_toggles() -> void:
	var scene: PackedScene = load(SETTINGS_OVERLAY_SCENE) as PackedScene
	var settings: SettingsOverlay = scene.instantiate() as SettingsOverlay
	settings.handle_cancel_input = false
	add_root_node(settings)
	await get_scene_tree().process_frame
	settings.open(&"game")
	await get_scene_tree().process_frame
	_assert_icon_only_button(settings.get_close_button(), "Settings Close")
	_assert_icon_button(settings.get_tab_button(&"game") as Button, "Game tab")
	_assert_icon_button(settings.get_tab_button(&"controls") as Button, "Controls tab")
	var reset_button: Button = settings.get_node_or_null(^"%ResetButton") as Button
	var done_button: Button = settings.get_node_or_null(^"%DoneButton") as Button
	_assert_icon_button(reset_button, "Reset defaults")
	_assert_icon_button(done_button, "Settings Done")
	var vsync_row: Control = settings.get_setting_control(&"vsync_enabled")
	assert_not_null(vsync_row, "settings row exists")
	if vsync_row != null:
		var row_icon: TextureRect = vsync_row.find_child("RowIcon", true, false) as TextureRect
		assert_not_null(row_icon, "settings row has leading icon")
		if row_icon != null:
			assert_not_null(row_icon.texture, "settings row icon texture set")
	var toggle: Button = settings.find_child("Toggle_reduced_motion", true, false) as Button
	assert_not_null(toggle, "reduced motion toggle exists")
	if toggle != null:
		assert_not_null(toggle.icon, "toggle has on/off glyph")
		assert_true(toggle.text == "On" or toggle.text == "Off", "toggle keeps short state text")
	var choice: OptionButton = settings.get_choice_control(&"text_size") as OptionButton
	assert_not_null(choice, "text size choice exists")
	if choice != null:
		assert_not_null(choice.icon, "choice control has icon")
	var reset_bindings: Button = settings.get_reset_all_keybinds_button()
	_assert_icon_button(reset_bindings, "Reset all bindings")
	settings.select_tab(&"controls")
	await get_scene_tree().process_frame
	assert_eq(StringName(settings.get_active_tab()), &"controls", "controls tab still works")
	settings.close()


func test_hud_resources_objective_idle_chat_and_hint_badges() -> void:
	var scene: PackedScene = load(HUD_SCENE) as PackedScene
	var hud: SkirmishHud = scene.instantiate() as SkirmishHud
	add_root_node(hud)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	for icon_name: String in ["ColumnWoodIcon", "ColumnStoneIcon", "ColumnGoldIcon", "ColumnFoodIcon", "ColumnPopulationIcon"]:
		var resource_icon: TextureRect = hud.find_child(icon_name, true, false) as TextureRect
		assert_not_null(resource_icon, "%s exists" % icon_name)
		if resource_icon != null:
			assert_not_null(resource_icon.texture, "%s has a procedural texture" % icon_name)
	var wood_row: Control = hud.get_node_or_null(^"Root/ResourceColumn/ColumnMargin/ColumnStack/ResourceRowWood") as Control
	if wood_row != null:
		assert_eq(String(wood_row.get_meta(&"accessible_name", "")), "Wood", "resource row accessible name")
	var objective_label: Label = hud.get_objective_label()
	assert_eq(objective_label.text, "Destroy enemy Town Center", "objective copy trimmed")
	var objective_icon: TextureRect = hud.find_child("ObjectiveIcon", true, false) as TextureRect
	assert_not_null(objective_icon, "objective icon badge exists")
	if objective_icon != null:
		assert_not_null(objective_icon.texture, "objective icon has texture")
	var idle_button: Button = hud.get_node_or_null(^"Root/IdleWorkersButton") as Button
	assert_not_null(idle_button, "idle workers button exists")
	if idle_button != null:
		assert_not_null(idle_button.icon, "idle workers button has worker icon")
		assert_false(String(idle_button.get_meta(&"accessible_name", "")).is_empty(), "idle button accessible name")
		assert_false(idle_button.tooltip_text.strip_edges().is_empty(), "idle button has tooltip")
		assert_true(idle_button.text.length() <= 8, "idle button text compact: '%s'" % idle_button.text)
	var menu_button: Button = hud.get_menu_button()
	_assert_icon_only_button(menu_button, "HUD menu")
	var chat_send: Button = hud.get_chat_send_button()
	var chat_log: Button = hud.get_chat_log_button()
	if chat_send != null:
		assert_not_null(chat_send.icon, "chat send has icon")
	if chat_log != null:
		assert_not_null(chat_log.icon, "chat log has icon")
	# Onboarding hint pill: icon badge + key-cap/key text and shortened copy.
	OnboardingHints.set_save_path_override(ONBOARDING_TEST_SAVE)
	OnboardingHints.clear_seen()
	OnboardingHints.set_force_visible(true)
	var hint_host := CanvasLayer.new()
	add_root_node(hint_host)
	var hint_root := Control.new()
	hint_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hint_host.add_child(hint_root)
	var onboarding: RefCounted = ONBOARDING_HINT_SCRIPT.new()
	assert_true(bool(onboarding.call("maybe_show", hint_host, hint_root, true, true, false)), "onboarding hint shows in forced mode")
	var pill: Control = onboarding.call("get_pill") as Control
	assert_not_null(pill, "onboarding pill built")
	if pill != null:
		var hint_icon: TextureRect = pill.find_child("HintIcon", true, false) as TextureRect
		assert_not_null(hint_icon, "onboarding hint has leading icon")
		if hint_icon != null:
			assert_not_null(hint_icon.texture, "onboarding icon texture set")
		var dismiss: Button = pill.find_child("HintDismissButton", true, false) as Button
		_assert_icon_only_button(dismiss, "Onboarding dismiss")
		var hint_text: String = String(onboarding.call("get_hint_text"))
		assert_less_equal(float(hint_text.length()), 74.0, "onboarding hint copy concise: '%s'" % hint_text)
	for index: int in range(OnboardingHints.get_hint_count(false)):
		assert_true(UiGlyphCatalog.has_glyph(OnboardingHints.get_hint_glyph(index)), "hint %d has registered glyph" % index)
	onboarding.call("dismiss")
	OnboardingHints.set_force_visible(false)
	OnboardingHints.set_save_path_override("")
	OnboardingHints.clear_seen()
	# Guided tutorial card + chip icons.
	var tutorial: GuidedTutorialPanel = GuidedTutorialPanel.new()
	add_root_node(tutorial)
	await get_scene_tree().process_frame
	tutorial.apply_view({
		"mode": &"expanded", "kicker": "GUIDED TUTORIAL", "title": "Select a Worker",
		"instruction": "Click a Worker.", "hint": "RMB to gather", "progress_visible": true,
		"progress_ratio": 0.25, "progress_text": "1 / 4", "progress_caption": "STEP PROGRESS",
	})
	await get_scene_tree().process_frame
	var step_icon: TextureRect = tutorial.find_child("TutorialStepIcon", true, false) as TextureRect
	assert_not_null(step_icon, "tutorial step icon exists")
	if step_icon != null:
		assert_not_null(step_icon.texture, "tutorial step icon texture set")
	var hide_button: Button = tutorial.find_child("TutorialHideButton", true, false) as Button
	var skip_button: Button = tutorial.find_child("TutorialSkipButton", true, false) as Button
	assert_not_null(hide_button, "tutorial hide button exists")
	assert_not_null(skip_button, "tutorial skip button exists")
	if hide_button != null:
		assert_not_null(hide_button.icon, "tutorial hide icon")
		assert_false(hide_button.text.strip_edges().is_empty(), "tutorial hide keeps label")
	if skip_button != null:
		assert_not_null(skip_button.icon, "tutorial skip icon")
		assert_false(skip_button.text.strip_edges().is_empty(), "tutorial skip keeps label")
	tutorial.apply_view({"mode": &"completed", "kicker": "DONE", "title": "Victory", "instruction": "Done.", "hint": "", "progress_visible": true, "progress_ratio": 1.0, "progress_text": "4 / 4"})
	await get_scene_tree().process_frame
	if step_icon != null:
		assert_true(step_icon.texture == UiGlyphIcons.get_icon(&"ui.check"), "completed tutorial shows check glyph")
	tutorial.apply_view({"mode": &"launcher", "chip_text": "Tutorial"})
	await get_scene_tree().process_frame
	var chip: Button = tutorial.get_chip()
	assert_not_null(chip, "tutorial chip exists")
	if chip != null:
		assert_not_null(chip.icon, "tutorial chip has icon")
		assert_false(chip.text.strip_edges().is_empty(), "tutorial chip keeps label")
	# Controller hint bar: key-cap badges + action icons.
	var bar_root := Control.new()
	add_root_node(bar_root)
	var bar: ControllerHintBar = ControllerHintBar.attach(bar_root, ControllerHintBar.standard_hints())
	assert_not_null(bar, "controller hint bar attaches")
	if bar != null:
		bar.force_visible(true)
		await get_scene_tree().process_frame
		assert_true(bar.get_hint_text().contains("[A] Select"), "hint bar keeps readable text API")
		var key_caps: Array[Node] = bar.find_children("KeyCap", "PanelContainer", true, false)
		assert_eq(key_caps.size(), 3, "standard hints render key-cap badges")
		var glyphs: Array[Node] = bar.find_children("KeyGlyph", "Label", true, false)
		assert_eq(glyphs.size(), 3, "key-cap glyph labels rendered")
		var hint_icons: Array[Node] = bar.find_children("GlyphIcon", "TextureRect", true, false)
		assert_true(hint_icons.size() >= 3, "hint chips carry action icons")


func test_hud_command_tiles_costs_demolish_and_state_cues() -> void:
	var styles: Dictionary = SkirmishCommandMenuStyles.build()
	var tile_spec: Dictionary = {
		"id": "building:barracks", "name": "Barracks", "icon_key": &"building.barracks",
		"cost": {&"wood": 15, &"food": 35}, "key_text": "B", "tooltip": "Train infantry",
		"state": "normal", "dim": false, "disabled": false, "badge": "2",
	}
	var button: Button = SkirmishCommandMenuTiles.create_tile_button(tile_spec, Vector2(80.0, 84.0), false)
	assert_not_null(button, "tile button builds")
	if button != null:
		add_root_node(button)
		var render: TextureRect = button.get_node_or_null(^"TileRender") as TextureRect
		assert_not_null(render, "tile render slot exists")
		if render != null:
			assert_not_null(render.texture, "tile render uses procedural icon texture")
		var strip: HFlowContainer = button.get_node_or_null(^"CostStrip") as HFlowContainer
		SkirmishCommandMenuTiles.fill_cost_strip(strip, tile_spec["cost"] as Dictionary, WarsOfZurnaTheme.font(&"body"), 76.0)
		if strip != null:
			var wood_icon: TextureRect = strip.get_node_or_null(^"CostIcon_wood") as TextureRect
			var food_icon: TextureRect = strip.get_node_or_null(^"CostIcon_food") as TextureRect
			if wood_icon != null:
				assert_not_null(wood_icon.texture, "cost wood icon texture")
			if food_icon != null:
				assert_not_null(food_icon.texture, "cost food icon texture")
		var key_cap: Control = button.get_node_or_null(^"KeyCap") as Control
		assert_not_null(key_cap, "tile key-cap badge exists")
		var key_label: Label = button.get_node_or_null(^"KeyCap/KeyLabel") as Label
		if key_label != null:
			assert_eq(key_label.text, "B", "key-cap shows hotkey")
		var lock_icon: TextureRect = button.get_node_or_null(^"LockIcon") as TextureRect
		assert_not_null(lock_icon, "lock cue node exists")
		if lock_icon != null:
			assert_eq(StringName(lock_icon.get_meta(&"batched_icon_key", &"")), &"action.lock", "lock icon key preserved")
		SkirmishCommandMenuTiles.apply_tile_visual(
			button, tile_spec, styles, false, 80.0, WarsOfZurnaTheme.font(&"body"), render.texture if render != null else null,
			Callable(SkirmishHudIcons, "get_icon")
		)
		assert_eq(String(button.tooltip_text), "Train infantry", "tile keeps tooltip")
		assert_eq(String(button.get_meta(&"accessible_name", "")), "Barracks", "tile has accessible name meta")
		assert_eq(String(button.get_meta(&"tile_state", "")), "normal", "tile state metadata")
		var disabled_spec: Dictionary = tile_spec.duplicate(true)
		disabled_spec["disabled"] = true
		disabled_spec["state"] = "locked"
		disabled_spec["tooltip"] = "Locked: needs Barracks"
		SkirmishCommandMenuTiles.apply_tile_visual(
			button, disabled_spec, styles, false, 80.0, WarsOfZurnaTheme.font(&"body"), render.texture if render != null else null,
			Callable(SkirmishHudIcons, "get_icon")
		)
		assert_true(button.disabled, "locked tile disables button")
		if lock_icon != null:
			assert_true(lock_icon.visible, "locked tile shows lock cue")
		assert_eq(String(button.get_meta(&"tile_state", "")), "locked", "locked tile state metadata")
		assert_true(button.modulate.r < 0.95, "locked tile dimmed visually")
	# Demolition tile dictionary: hammer icon + compact label + state text preserved.
	var menu_views_script: GDScript = load("res://scripts/presentation/skirmish/hud_menu_views.gd") as GDScript
	assert_not_null(menu_views_script, "worker menu views loadable")
	assert_true(SkirmishHudIcons.is_known_key(&"action.demolish"), "demolition hammer icon registered")
	var demolish_icon: Texture2D = SkirmishHudIcons.get_icon(&"action.demolish")
	assert_not_null(demolish_icon, "demolition icon texture resolves")
	# Stance tiles carry stance icon keys + short labels.
	var stance_tiles: Array[Dictionary] = SkirmishStanceUi.build_stance_tiles(CombatStance.AGGRESSIVE, "C", true)
	assert_true(stance_tiles.size() >= 3, "stance tiles built")
	for stance_tile: Dictionary in stance_tiles:
		assert_true(String(stance_tile.get("icon_key", "")).begins_with("stance."), "stance tile icon key")
		var stance_name: String = String(stance_tile.get("name", ""))
		assert_true(stance_name.length() > 0 and stance_name.length() <= 12, "stance tile has short caption")
		assert_not_null(SkirmishHudIcons.get_icon(stance_tile.get("icon_key", &"") as StringName), "stance icon texture resolves")
