extends "res://tests/framework/test_case.gd"
## Text-size coverage, live refresh and contrast checks for owned menus and
## overlays at 1600x900 and 1280x720 (Help, Inspect, Pause, Result, menus).

const MISSING_PATH: String = "user://__missing_a11y_text_layout.cfg"
const TEMP_SETTINGS_PATH: String = "user://test_a11y_text_layout_settings.cfg"
const SCENE_HELP: String = "res://scenes/ui/help_overlay.tscn"
const SCENE_PAUSE: String = "res://scenes/ui/pause_menu.tscn"
const SCENE_MENU: String = "res://scenes/menus/main_menu.tscn"
const SCENE_NATION: String = "res://scenes/menus/nation_select.tscn"
const SCENE_MAP: String = "res://scenes/menus/map_select.tscn"
const SCENE_SETUP: String = "res://scenes/menus/game_setup.tscn"


func before_each() -> void:
	_delete_temp()
	GameSettings.load_settings(MISSING_PATH)
	GameSettings.set_save_path_override(TEMP_SETTINGS_PATH)
	ControllerHintBar.reset_device_memory()
	MatchSetupState.reset()
	NetworkLaunchConfig.reset()
	BannerfallTheme.get_theme()


func after_each() -> void:
	get_scene_tree().root.size = Vector2i(1600, 900)
	ControllerHintBar.reset_device_memory()
	MatchSetupState.reset()
	NetworkLaunchConfig.reset()
	GameSettings.set_save_path_override("")
	GameSettings.load_settings(MISSING_PATH)
	BannerfallTheme.get_theme()
	_delete_temp()


func _delete_temp() -> void:
	if FileAccess.file_exists(TEMP_SETTINGS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEMP_SETTINGS_PATH))


func _frames(count: int = 1) -> void:
	for _index: int in range(maxi(count, 1)):
		await get_scene_tree().process_frame


func _set_window_size(target: Vector2i) -> void:
	var window: Window = get_scene_tree().root
	if window.size != target:
		window.size = target
		await _frames(3)


func _apply_text_size(size: int) -> void:
	GameSettings.set_value(&"text_size", size)
	BannerfallTheme.get_theme()


func _blend(color: Color, backdrop: Color) -> Color:
	var alpha: float = clampf(color.a, 0.0, 1.0)
	return Color(
		color.r * alpha + backdrop.r * (1.0 - alpha),
		color.g * alpha + backdrop.g * (1.0 - alpha),
		color.b * alpha + backdrop.b * (1.0 - alpha),
		1.0
	)


func _min_contrast(fg: Color, bg: Color, backdrop: Color) -> float:
	return AccessibilityPalette.contrast_ratio(_blend(fg, backdrop), _blend(bg, backdrop))


func _inside_viewport(viewport: Viewport, rect: Rect2, target: Vector2i) -> bool:
	var logical := Rect2(Vector2.ZERO, viewport.get_visible_rect().size).grow(1.5)
	if not logical.encloses(rect):
		return false
	var transform: Transform2D = viewport.get_final_transform()
	var scale: Vector2 = transform.get_scale()
	var physical := Rect2(transform.origin + rect.position * scale, rect.size * scale)
	return Rect2(Vector2.ZERO, Vector2(target)).grow(1.5).encloses(physical)


func _find_descendant_with_name(root: Node, target_name: String) -> Node:
	if root == null:
		return null
	if String(root.name) == target_name:
		return root
	for child: Node in root.get_children():
		var found: Node = _find_descendant_with_name(child, target_name)
		if found != null:
			return found
	return null


func _find_all_scaled(root: Node, out: Array[Control]) -> void:
	if root is Control and root.has_meta(&"base_font_size"):
		out.append(root as Control)
	for child: Node in root.get_children():
		_find_all_scaled(child, out)


func test_theme_contrast_for_text_hover_disabled_and_popup_states() -> void:
	var theme: Theme = BannerfallTheme.get_theme()
	var backdrop: Color = BannerfallTheme.BG_DEEP
	for variation: StringName in [&"GhostButton", &"PrimaryButton", &"ToggleButton", &"TabButton", &"DangerButton"]:
		var disabled_style: StyleBoxFlat = theme.get_stylebox(&"disabled", variation) as StyleBoxFlat
		assert_not_null(disabled_style, "%s has a disabled stylebox" % variation)
		if disabled_style != null:
			var disabled_font: Color = theme.get_color(&"font_disabled_color", variation)
			var ratio: float = _min_contrast(disabled_font, disabled_style.bg_color, backdrop)
			assert_true(ratio >= AccessibilityPalette.MIN_TEXT_CONTRAST, "%s disabled text contrast %.2f >= 4.5" % [variation, ratio])
		for state: StringName in [&"normal", &"hover", &"pressed"]:
			var box: StyleBoxFlat = theme.get_stylebox(state, variation) as StyleBoxFlat
			if box == null:
				continue
			var font_key: StringName = &"font_color"
			if state == &"hover":
				font_key = &"font_hover_color"
			elif state == &"pressed":
				font_key = &"font_pressed_color"
			var font_color: Color = theme.get_color(font_key, variation)
			var state_ratio: float = _min_contrast(font_color, box.bg_color, backdrop)
			assert_true(state_ratio >= AccessibilityPalette.MIN_TEXT_CONTRAST, "%s %s text contrast %.2f >= 4.5" % [variation, state, state_ratio])
	var popup_panel: StyleBoxFlat = theme.get_stylebox(&"panel", &"PopupMenu") as StyleBoxFlat
	var popup_hover: StyleBoxFlat = theme.get_stylebox(&"hover", &"PopupMenu") as StyleBoxFlat
	assert_not_null(popup_panel, "PopupMenu panel styled")
	assert_not_null(popup_hover, "PopupMenu hover styled")
	if popup_panel != null and popup_hover != null:
		var popup_ratio: float = _min_contrast(theme.get_color(&"font_color", &"PopupMenu"), popup_panel.bg_color, backdrop)
		var hover_ratio: float = _min_contrast(theme.get_color(&"font_hover_color", &"PopupMenu"), popup_hover.bg_color, backdrop)
		assert_true(popup_ratio >= AccessibilityPalette.MIN_TEXT_CONTRAST, "PopupMenu text contrast %.2f" % popup_ratio)
		assert_true(hover_ratio >= AccessibilityPalette.MIN_TEXT_CONTRAST, "PopupMenu hover contrast %.2f" % hover_ratio)
	# Core muted/secondary label colors on the panel stay readable.
	for pair: Array in [
		[BannerfallTheme.MUTED, BannerfallTheme.PANEL],
		[BannerfallTheme.DIM, BannerfallTheme.PANEL],
		[BannerfallTheme.ERROR, BannerfallTheme.PANEL],
		[BannerfallTheme.OK, BannerfallTheme.PANEL],
	]:
		var label_ratio: float = AccessibilityPalette.contrast_ratio(pair[0] as Color, pair[1] as Color)
		assert_true(label_ratio >= AccessibilityPalette.MIN_TEXT_CONTRAST, "label color contrast %.2f" % label_ratio)


func test_overlays_scale_text_live_and_fit_both_key_viewports() -> void:
	for target: Vector2i in [Vector2i(1600, 900), Vector2i(1280, 720)]:
		await _set_window_size(target)
		_apply_text_size(GameSettings.TEXT_SIZE_NORMAL)
		# --- Help overlay: live theme refresh + contained panel ---
		var help_packed: PackedScene = load(SCENE_HELP) as PackedScene
		var help: HelpOverlay = help_packed.instantiate() as HelpOverlay
		add_root_node(help)
		await _frames(2)
		help.open(&"start")
		await _frames(2)
		var card_title: Label = _find_descendant_with_name(help.get_node("%ContentScroll"), "CardTitle") as Label
		assert_not_null(card_title, "help card title exists at %s" % str(target))
		if card_title != null:
			assert_eq(card_title.get_theme_font_size("font_size"), BannerfallTheme.scale_font_size(15), "help card title normal size")
		var help_panel: PanelContainer = help.get_node("%PanelBorder") as PanelContainer
		assert_true(_inside_viewport(help.get_viewport(), help_panel.get_global_rect(), target), "help panel fits %s" % str(target))
		_apply_text_size(GameSettings.TEXT_SIZE_LARGE)
		await _frames(2)
		if card_title != null:
			assert_eq(card_title.get_theme_font_size("font_size"), BannerfallTheme.scale_font_size(15), "help card title updates live to large")
			assert_true(card_title.get_theme_font_size("font_size") > 15, "large help title is bigger than normal")
			assert_false(card_title.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS)
		var footer_label: Label = help.get_node("%FooterHintLabel") as Label
		assert_true(footer_label.autowrap_mode != TextServer.AUTOWRAP_OFF, "help footer wraps")
		assert_true(_inside_viewport(help.get_viewport(), footer_label.get_global_rect(), target), "help footer inside viewport at large text %s" % str(target))
		help.close()
		await cleanup_root_nodes()
		await _frames(1)
		# --- Inspect overlay: live refresh + contained panel ---
		_apply_text_size(GameSettings.TEXT_SIZE_NORMAL)
		var inspect := InspectOverlay.new()
		add_root_node(inspect)
		await _frames(1)
		inspect.open({
			"kicker": "ACCESSIBILITY", "title": "Inspect Entry With A Longer Title",
			"subtitle": "Subtitle text that should wrap or fit without ellipsis.",
			"summary": "Summary line for text-size layout coverage.",
			"sections": [{"id": "s", "title": "Section", "note": "Wrapped note text for the card.",
				"rows": [{"label": "Row label", "value": "Value text", "detail": "Detail line that can wrap on narrow panels.", "cost": {}}]}],
			"footer": "Esc or B closes",
		})
		await _frames(2)
		var title_label: Label = _find_descendant_with_name(inspect.get_overlay_root(), "TitleLabel") as Label
		assert_not_null(title_label, "inspect title label exists")
		if title_label != null:
			assert_eq(title_label.get_theme_font_size("font_size"), BannerfallTheme.scale_font_size(28), "inspect title normal size")
			assert_eq(title_label.text_overrun_behavior, TextServer.OVERRUN_NO_TRIMMING, "inspect title never trims with ellipsis")
		assert_true(_inside_viewport(inspect.get_viewport(), inspect.get_panel_rect(), target), "inspect panel fits %s at normal text" % str(target))
		_apply_text_size(GameSettings.TEXT_SIZE_LARGE)
		await _frames(2)
		if title_label != null:
			assert_eq(title_label.get_theme_font_size("font_size"), BannerfallTheme.scale_font_size(28), "inspect title updates live to large")
		assert_true(_inside_viewport(inspect.get_viewport(), inspect.get_panel_rect(), target), "inspect panel still fits %s at large text" % str(target))
		inspect.close()
		await cleanup_root_nodes()
		await _frames(1)
		# --- Pause menu: live refresh of buttons + confirm modal ---
		_apply_text_size(GameSettings.TEXT_SIZE_NORMAL)
		var pause_packed: PackedScene = load(SCENE_PAUSE) as PackedScene
		var pause: PauseMenu = pause_packed.instantiate() as PauseMenu
		add_root_node(pause)
		await _frames(2)
		pause.set_surrender_available(true)
		pause.open()
		pause.open_surrender_confirm()
		await _frames(2)
		assert_eq(pause.get_resume_button().get_theme_font_size("font_size"), BannerfallTheme.scale_font_size(17), "pause resume normal size")
		var message: Label = pause.get_surrender_confirm_label()
		assert_eq(message.get_theme_font_size("font_size"), BannerfallTheme.scale_font_size(16), "confirm message normal size")
		_apply_text_size(GameSettings.TEXT_SIZE_LARGE)
		await _frames(3)
		assert_eq(pause.get_resume_button().get_theme_font_size("font_size"), BannerfallTheme.scale_font_size(17), "pause resume live large size")
		assert_eq(message.get_theme_font_size("font_size"), BannerfallTheme.scale_font_size(16), "confirm message live large size")
		assert_true(message.get_theme_font_size("font_size") > 16, "large confirm message grows")
		var pause_panel: Control = pause.get_node("Root/Center/PanelBorder") as Control
		assert_true(_inside_viewport(pause.get_viewport(), pause_panel.get_global_rect(), target), "pause panel fits %s at large text" % str(target))
		pause.close()
		await cleanup_root_nodes()
		await _frames(1)
		# --- Result panel: scale + live refresh ---
		_apply_text_size(GameSettings.TEXT_SIZE_NORMAL)
		var result := MatchResultPanel.new()
		add_root_node(result)
		await _frames(1)
		result.apply_view({
			"reason_text": "Enemy Town Center destroyed.", "winner_text": "Winner: Blue",
			"meta_text": "Test Valley", "rematch_label": "Rematch", "menu_label": "Return to Menu",
			"stats": [{"key": "kills", "label": "Units defeated", "value": "12"}],
		})
		await _frames(2)
		var reason_label: Label = result.get_node("ReasonLabel") as Label
		assert_eq(reason_label.get_theme_font_size("font_size"), BannerfallTheme.scale_font_size(15), "result reason normal size")
		assert_true(result.get_rematch_button().focus_mode == Control.FOCUS_ALL, "result Rematch focusable")
		_apply_text_size(GameSettings.TEXT_SIZE_LARGE)
		await _frames(2)
		assert_eq(reason_label.get_theme_font_size("font_size"), BannerfallTheme.scale_font_size(15), "result reason live large size")
		assert_true(result.get_rematch_button().get_theme_font_size("font_size") == BannerfallTheme.scale_font_size(16), "result button scaled")
		result.clear()
		await cleanup_root_nodes()
		await _frames(1)


func test_menus_use_scaled_labels_and_attach_controller_hints() -> void:
	await _set_window_size(Vector2i(1280, 720))
	_apply_text_size(GameSettings.TEXT_SIZE_LARGE)
	var expected_scale: float = GameSettings.get_text_size_scale()
	assert_almost_eq(expected_scale, 1.15, 0.001)
	for entry: Array in [
		[SCENE_NATION, "NationSelect"], [SCENE_MAP, "MapSelect"], [SCENE_SETUP, "GameSetup"],
	]:
		var packed: PackedScene = load(entry[0] as String) as PackedScene
		var node: Node = packed.instantiate()
		if node is NationSelect:
			(node as NationSelect).navigation_enabled = false
		elif node is MapSelect:
			(node as MapSelect).navigation_enabled = false
		elif node is GameSetup:
			(node as GameSetup).navigation_enabled = false
		add_root_node(node)
		await _frames(3)
		var scaled: Array[Control] = []
		_find_all_scaled(node, scaled)
		assert_greater(float(scaled.size()), 3.0, "%s has explicit scaled labels/buttons" % String(entry[1]))
		for control: Control in scaled:
			var base: int = int(control.get_meta(&"base_font_size"))
			assert_eq(control.get_theme_font_size("font_size"), BannerfallTheme.scale_font_size(base), "%s %s font follows large text" % [String(entry[1]), control.name])
		assert_true(node.get_node_or_null(ControllerHintBar.NODE_NAME) != null, "%s attaches controller hint bar" % String(entry[1]))
		await cleanup_root_nodes()
		await _frames(1)
	# Main menu: theme-derived labels update live and controls stay inside 1280x720.
	_apply_text_size(GameSettings.TEXT_SIZE_NORMAL)
	var menu_packed: PackedScene = load(SCENE_MENU) as PackedScene
	var menu: MainMenu = menu_packed.instantiate() as MainMenu
	add_root_node(menu)
	await _frames(3)
	var version_label: Label = menu.get_node("PageMargin/Page/TopBar/VersionLabel") as Label
	var normal_font: int = version_label.get_theme_font_size("font_size")
	assert_eq(normal_font, BannerfallTheme.scale_font_size(12), "main menu scene label follows normal text scale")
	_apply_text_size(GameSettings.TEXT_SIZE_LARGE)
	await _frames(2)
	assert_eq(version_label.get_theme_font_size("font_size"), BannerfallTheme.scale_font_size(12), "main menu scene label follows large text live")
	assert_true(version_label.get_theme_font_size("font_size") > normal_font, "large text grows main menu label")
	for button: Button in [menu.get_node("%SkirmishButton") as Button, menu.get_node("%SettingsButton") as Button, menu.get_node("%HelpButton") as Button]:
		assert_true(_inside_viewport(menu.get_viewport(), button.get_global_rect(), Vector2i(1280, 720)), "%s stays inside 1280x720" % button.name)
	assert_true(menu.get_node_or_null(ControllerHintBar.NODE_NAME) != null, "main menu attaches controller hint bar")
