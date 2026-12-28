extends "res://tests/framework/test_case.gd"
## Headless checks for MainMenu (main menu scene, launch intent wiring, layout).
##
## Every test disables navigation_enabled before adding the menu so selecting a
## mode only emits navigation_requested and never replaces the test scene.

const MENU_SCENE_PATH: String = "res://scenes/menus/main_menu.tscn"
const SKIRMISH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const NATION_SELECT_SCENE_PATH: String = "res://scenes/menus/nation_select.tscn"
const GALLERY_SCENE_PATH: String = "res://scenes/bootstrap/content_gallery.tscn"
const SERVER_BROWSER_SCENE_PATH: String = "res://scenes/multiplayer/server_browser.tscn"
const DEDICATED_SERVER_SCENE_PATH: String = "res://scenes/server/dedicated_server.tscn"
const WINDOW_SIZE := Vector2i(1600, 900)
const HD_WINDOW_SIZE := Vector2i(1280, 720)
const DESIGN_SIZE := Vector2(1600.0, 900.0)
const RECT_EPSILON: float = 0.51

const REMOVED_MENU_NODES: Array[String] = [
	"DuelVsAiButton", "HostButton", "JoinButton", "AddressInput", "PortInput",
	"DuelGlyphHost", "DuelTopRow", "SingleDivider",
	"FieldsRow", "MultiButtons", "MultiEnterHint",
	"MultiplayerCard", "MultiMargin", "MultiColumn", "MultiTopRow", "MultiGlyphHost",
	"MultiHeadingBox", "MultiKicker", "MultiHeading", "MultiHelper", "OnlineRoomsButton",
	"StatusSlot",
]
const FEATURE_TITLES: Array[String] = [
	"Economy", "Ages and Research", "Army and Counters",
	"Nations and Heroes", "Fog of War and Stances", "Test Valley",
]

var _emitted_paths: Array[String] = []


func before_each() -> void:
	NetworkLaunchConfig.reset()
	MatchSetupState.reset()
	_emitted_paths.clear()


func after_each() -> void:
	NetworkLaunchConfig.reset()
	MatchSetupState.reset()
	_emitted_paths.clear()


func _on_navigation_requested(scene_path: String) -> void:
	_emitted_paths.append(scene_path)


func _wait_frames(count: int) -> void:
	var tree: SceneTree = get_scene_tree()
	for _index: int in range(maxi(count, 1)):
		await tree.process_frame


func _ensure_window_size(target: Vector2i) -> void:
	var window: Window = get_scene_tree().root
	if window.size != target:
		window.size = target
		await _wait_frames(3)


func _instantiate_menu() -> MainMenu:
	var packed: PackedScene = load(MENU_SCENE_PATH) as PackedScene
	assert_not_null(packed, "main_menu.tscn must load")
	if packed == null:
		return null
	var menu: MainMenu = packed.instantiate() as MainMenu
	assert_not_null(menu, "main_menu.tscn root must be a MainMenu")
	if menu == null:
		return null
	menu.navigation_enabled = false
	add_root_node(menu)
	await _wait_frames(3)
	menu.navigation_requested.connect(_on_navigation_requested)
	return menu


func _spawn_menu() -> MainMenu:
	await _ensure_window_size(WINDOW_SIZE)
	return await _instantiate_menu()


func _spawn_menu_at_size(target: Vector2i) -> MainMenu:
	await _ensure_window_size(target)
	return await _instantiate_menu()


func _collect_label_texts(node: Node, out: Array[String]) -> void:
	for child: Node in node.get_children():
		if child is Label:
			out.append((child as Label).text)
		_collect_label_texts(child, out)


func _find_label_with_text(node: Node, text: String) -> Label:
	for child: Node in node.get_children():
		if child is Label and (child as Label).text == text:
			return child as Label
		var found: Label = _find_label_with_text(child, text)
		if found != null:
			return found
	return null


func _global_rect(menu: MainMenu, path: String) -> Rect2:
	var node: Control = menu.get_node_or_null(path) as Control
	assert_not_null(node, "Missing control at %s" % path)
	if node == null:
		return Rect2()
	return node.get_global_rect()


func _assert_inside_rect(rect: Rect2, bounds: Rect2, label: String) -> void:
	assert_true(
		bounds.grow(RECT_EPSILON).encloses(rect),
		"%s rect %s must stay inside %s" % [label, str(rect), str(bounds)]
	)


func _assert_no_overlap(a: Rect2, a_name: String, b: Rect2, b_name: String) -> void:
	assert_false(
		a.intersects(b),
		"%s %s must not overlap %s %s" % [a_name, str(a), b_name, str(b)]
	)


# ---------------------------------------------------------------------------
# Content and layout
# ---------------------------------------------------------------------------

func test_menu_builds_required_controls() -> void:
	var menu: MainMenu = await _spawn_menu()
	if menu == null:
		return

	var skirmish_button: Button = menu.get_node_or_null("%SkirmishButton") as Button
	var multiplayer_button: Button = menu.get_node_or_null("%MultiplayerButton") as Button
	var quit_button: Button = menu.get_node_or_null("%QuitButton") as Button
	var settings_button: Button = menu.get_node_or_null("%SettingsButton") as Button
	var help_button: Button = menu.get_node_or_null("%HelpButton") as Button
	var status_label: Label = menu.get_node_or_null("%StatusLabel") as Label
	var footer_hint: Label = menu.get_node_or_null("%FooterHintLabel") as Label
	assert_not_null(skirmish_button, "%SkirmishButton must exist")
	assert_not_null(multiplayer_button, "%MultiplayerButton must exist")
	assert_not_null(quit_button, "%QuitButton must exist")
	assert_not_null(settings_button, "%SettingsButton must exist")
	assert_not_null(help_button, "%HelpButton must exist")
	assert_not_null(status_label, "%StatusLabel must exist")
	assert_not_null(footer_hint, "%FooterHintLabel must exist")
	if skirmish_button == null or multiplayer_button == null or quit_button == null:
		return
	if settings_button == null or help_button == null or status_label == null or footer_hint == null:
		return

	assert_eq(skirmish_button.text, "Skirmish vs AI")
	assert_eq(multiplayer_button.text, "Multiplayer")
	assert_eq(quit_button.text, "Quit")
	assert_eq(settings_button.text, "Settings")
	assert_eq(help_button.text, "Help")
	for button: Button in [skirmish_button, multiplayer_button, quit_button, settings_button, help_button]:
		assert_true(button.is_visible_in_tree(), "%s must be visible" % button.name)
		assert_true(button.focus_mode != Control.FOCUS_NONE, "%s must accept keyboard focus" % button.name)
	for button: Button in [skirmish_button, multiplayer_button, quit_button, help_button]:
		assert_true(button.custom_minimum_size.y >= 36.0, "%s needs an adequate target height" % button.name)
	assert_true(skirmish_button.custom_minimum_size.y >= 52.0, "Primary CTA should be large")
	assert_true(skirmish_button.get_theme_font_size("font_size") >= 20, "Primary CTA font should be large")
	assert_eq(menu.get_node("PageMargin/Page/TopBar/QuitButton"), quit_button)
	assert_eq(menu.get_node("PageMargin/Page/TopBar/SettingsButton"), settings_button)
	assert_eq(menu.get_node("PageMargin/Page/TopBar/HelpButton"), help_button)

	assert_false(status_label.visible, "StatusLabel is hidden when there is no message")
	assert_eq(status_label.text, "")
	assert_eq(menu.get_status_text(), "")
	assert_false(menu.is_status_error())

	var title: Label = menu.get_node_or_null("PageMargin/Page/Header/TitleLabel") as Label
	var subtitle: Label = menu.get_node_or_null("PageMargin/Page/Header/SubtitleLabel") as Label
	assert_not_null(title, "Title label must exist")
	assert_not_null(subtitle, "Subtitle label must exist")
	if title != null:
		assert_eq(title.text, "BANNERFALL")
		assert_true(title.get_theme_font_size("font_size") >= 60, "Title must be large")
		var title_color: Color = title.get_theme_color("font_color")
		assert_true(title_color.r > title_color.b, "Title should use the warm gold palette")
	if subtitle != null:
		assert_true(subtitle.text.contains("Foundation Prototype"), "Subtitle names the prototype")

	var label_texts: Array[String] = []
	_collect_label_texts(menu, label_texts)
	var joined: String = "\n".join(label_texts)
	assert_true(joined.contains("Skirmish vs AI"), "Skirmish heading present")
	assert_true(joined.contains("SINGLE-PLAYER  ·  SKIRMISH"), "Skirmish kicker present")
	assert_true(joined.contains("AVAILABLE NOW"), "Mode badge present")
	assert_true(joined.contains("Play locally against the AI or go online in Multiplayer"), "Copy names local Skirmish and online Multiplayer")
	for feature_title: String in FEATURE_TITLES:
		assert_not_null(_find_label_with_text(menu, feature_title), "Feature bullet present: %s" % feature_title)
	assert_null(menu.find_child("MultiplayerCard", true, false), "Old MultiplayerCard must not exist")
	assert_null(menu.find_child("OnlineRoomsButton", true, false), "Old OnlineRoomsButton must not exist")
	assert_null(menu.find_child("MultiGlyphHost", true, false), "Old multiplayer glyph host must not exist")
	assert_not_null(menu.get_node_or_null("PageMargin/Page/Body/SinglePlayerCard/SingleMargin/SingleColumn/MultiplayerButton"), "Multiplayer button lives inside the mode card")
	for online_term: String in ["Online Rooms", "ONLINE ROOMS", "Dedicated Server", "Browse 1v1 duel rooms"]:
		assert_false(joined.contains(online_term), "Old Online Rooms copy must be gone: %s" % online_term)
	for forbidden: String in [
		"Host or Join a Duel", "LAN DUEL", "Duel vs Computer", "LOCAL 1v1",
		"Host Multiplayer Duel", "Join Multiplayer Duel", "HOST ADDRESS", "PORT (",
	]:
		assert_false(joined.contains(forbidden), "Removed duel/LAN copy must be gone: %s" % forbidden)
	for removed_name: String in REMOVED_MENU_NODES:
		assert_null(menu.find_child(removed_name, true, false), "%s must not exist" % removed_name)
	# StatusLabel moved out of the removed multiplayer card into the page itself.
	assert_not_null(menu.get_node_or_null("PageMargin/Page/StatusLabel"), "StatusLabel lives in the page flow")
	var body: Node = menu.get_node_or_null("PageMargin/Page/Body")
	if body != null:
		assert_eq(body.get_child_count(), 1, "Body holds only the single Skirmish card")

	# Clean layout: the permanent controls grid is gone; Settings and Help own the guides.
	assert_null(menu.get_node_or_null("PageMargin/Page/FooterPanel/FooterMargin/FooterColumn/ControlsGrid"), "controls footer grid removed")
	assert_eq(footer_hint.text, "Settings & Help Codex — controls, economy, heroes and more.")
	assert_true(footer_hint.is_visible_in_tree(), "footer hint visible")
	assert_false(joined.contains("Select your hero"), "control scheme no longer shown permanently")

	var focus_owner: Control = menu.get_viewport().gui_get_focus_owner()
	assert_eq(focus_owner, skirmish_button, "Skirmish vs AI should receive initial keyboard focus")


func test_layout_fits_1600x900_without_overlap() -> void:
	var menu: MainMenu = await _spawn_menu()
	if menu == null:
		return
	assert_true(menu.size.x >= 1600.0 - RECT_EPSILON and menu.size.y >= 900.0 - RECT_EPSILON,
		"Root Control must fill the 1600x900 viewport, got %s" % str(menu.size))
	var viewport_rect := Rect2(Vector2.ZERO, menu.size)

	var top_bar: Rect2 = _global_rect(menu, "PageMargin/Page/TopBar")
	var header: Rect2 = _global_rect(menu, "PageMargin/Page/Header")
	var single_card: Rect2 = _global_rect(menu, "PageMargin/Page/Body/SinglePlayerCard")
	var footer: Rect2 = _global_rect(menu, "PageMargin/Page/FooterPanel")
	var card_prefix: String = "PageMargin/Page/Body/SinglePlayerCard/SingleMargin/SingleColumn"

	for path: String in [
		"PageMargin", "PageMargin/Page/TopBar", "PageMargin/Page/TopBar/VersionLabel",
		"PageMargin/Page/TopBar/QuitButton", "PageMargin/Page/TopBar/SettingsButton",
		"PageMargin/Page/Header", "PageMargin/Page/Header/TitleLabel", "PageMargin/Page/Header/SubtitleLabel",
		"PageMargin/Page/Body/SinglePlayerCard",
		"%s/SkirmishTopRow/SkirmishGlyphHost" % card_prefix,
		"%s/SkirmishTopRow/SkirmishBadge" % card_prefix,
		"%s/SkirmishDescription" % card_prefix,
		"%s/SkirmishDivider" % card_prefix,
		"%s/SkirmishFeatureGrid" % card_prefix,
		"%s/SkirmishFeatureGrid/FeatureEconomy" % card_prefix,
		"%s/SkirmishFeatureGrid/FeatureAges" % card_prefix,
		"%s/SkirmishFeatureGrid/FeatureArmy" % card_prefix,
		"%s/SkirmishFeatureGrid/FeatureNations" % card_prefix,
		"%s/SkirmishFeatureGrid/FeatureFog" % card_prefix,
		"%s/SkirmishFeatureGrid/FeatureMap" % card_prefix,
		"%s/SkirmishButton" % card_prefix,
		"%s/MultiplayerButton" % card_prefix,
		"%s/SkirmishCaption" % card_prefix,
		"PageMargin/Page/FooterPanel", "PageMargin/Page/FooterPanel/FooterMargin/FooterHintLabel",
	]:
		_assert_inside_rect(_global_rect(menu, path), viewport_rect, "Menu control %s" % path)

	var blocks: Array[Dictionary] = [
		{"name": "TopBar", "rect": top_bar},
		{"name": "Header", "rect": header},
		{"name": "SinglePlayerCard", "rect": single_card},
		{"name": "FooterPanel", "rect": footer},
	]
	for first_index: int in range(blocks.size()):
		for second_index: int in range(first_index + 1, blocks.size()):
			_assert_no_overlap(
				blocks[first_index].rect, blocks[first_index].name,
				blocks[second_index].rect, blocks[second_index].name
			)
	assert_true(top_bar.end.y <= header.position.y + RECT_EPSILON, "TopBar sits above the header")
	assert_true(header.end.y <= single_card.position.y + RECT_EPSILON, "Header sits above the Skirmish card")
	assert_true(single_card.end.y <= footer.position.y + RECT_EPSILON, "Skirmish card sits above the footer")

	# One wide hero card, centred and generously sized instead of half-empty columns.
	assert_true(single_card.size.x >= 960.0, "Single Skirmish card is a wide hero card: %s" % str(single_card.size))
	assert_true(single_card.size.y >= 380.0, "Single Skirmish card is tall enough for features + CTA: %s" % str(single_card.size))
	assert_almost_eq(single_card.get_center().x, viewport_rect.get_center().x, 1.0, "Skirmish card is horizontally centred")
	assert_true(single_card.position.x >= 100.0, "Card keeps breathing room from the left edge")
	assert_true(viewport_rect.end.x - single_card.end.x >= 100.0, "Card keeps breathing room from the right edge")
	assert_true(header.end.y + 12.0 <= single_card.position.y, "Card does not crowd the header rule")
	assert_true(single_card.end.y + 12.0 <= footer.position.y, "Card does not crowd the footer")
	# Feature grid: two columns, three rows, all six cells inside the card.
	var grid: GridContainer = menu.get_node_or_null("%s/SkirmishFeatureGrid" % card_prefix) as GridContainer
	assert_not_null(grid, "Feature grid exists")
	if grid != null:
		assert_eq(grid.columns, 2, "Feature grid uses two columns")
		assert_eq(grid.get_child_count(), 6, "Feature grid lists six features")
		var grid_rect: Rect2 = grid.get_global_rect()
		for index: int in range(grid.get_child_count()):
			var cell: Control = grid.get_child(index) as Control
			assert_true(single_card.grow(RECT_EPSILON).encloses(cell.get_global_rect()), "Feature cell %d stays inside the card" % index)
			assert_true(cell.get_global_rect().size.x >= 380.0, "Feature cell %d uses the wide column" % index)
		assert_true(grid_rect.size.y >= 100.0, "Feature grid has room for three rows")
		for row_index: int in range(3):
			var left_cell: Control = grid.get_child(row_index * 2) as Control
			var right_cell: Control = grid.get_child(row_index * 2 + 1) as Control
			_assert_no_overlap(left_cell.get_global_rect(), "feature row %d left" % row_index,
				right_cell.get_global_rect(), "feature row %d right" % row_index)
		for row_index: int in range(2):
			var upper: Control = grid.get_child(row_index * 2) as Control
			var lower: Control = grid.get_child((row_index + 1) * 2) as Control
			assert_true(upper.get_global_rect().end.y <= lower.get_global_rect().position.y + RECT_EPSILON,
				"feature row %d sits above row %d" % [row_index, row_index + 1])
	assert_true(single_card.grow(RECT_EPSILON).encloses(_global_rect(menu, "%s/SkirmishFeatureGrid" % card_prefix)),
		"Feature grid stays inside the card")
	var skirmish_rect: Rect2 = _global_rect(menu, "%s/SkirmishButton" % card_prefix)
	assert_true(single_card.grow(RECT_EPSILON).encloses(skirmish_rect), "Skirmish button stays inside the card")
	assert_true(skirmish_rect.size.y >= 48.0, "Skirmish button needs adequate height")
	assert_true(skirmish_rect.size.x >= single_card.size.x - 120.0, "Skirmish CTA spans the wide card")
	var multiplayer_rect: Rect2 = _global_rect(menu, "%s/MultiplayerButton" % card_prefix)
	assert_true(single_card.grow(RECT_EPSILON).encloses(multiplayer_rect), "Multiplayer button stays inside the card")
	assert_true(multiplayer_rect.size.y >= 44.0, "Multiplayer button needs adequate height")
	assert_true(multiplayer_rect.size.x >= single_card.size.x - 120.0, "Multiplayer button spans the wide card")
	assert_true(skirmish_rect.end.y <= multiplayer_rect.position.y + RECT_EPSILON, "Multiplayer sits below Skirmish CTA")
	var caption_rect: Rect2 = _global_rect(menu, "%s/SkirmishCaption" % card_prefix)
	assert_true(single_card.grow(RECT_EPSILON).encloses(caption_rect), "Caption stays inside the card")
	assert_true(multiplayer_rect.end.y <= caption_rect.position.y + RECT_EPSILON, "Caption sits below the Multiplayer button")


func test_layout_fits_1280x720_without_overlap() -> void:
	var menu: MainMenu = await _spawn_menu_at_size(HD_WINDOW_SIZE)
	if menu == null:
		return
	var fit: Dictionary = MainMenu.compute_canvas_fit(DESIGN_SIZE * 0.8)
	assert_almost_eq(float(fit.scale), 0.8, 0.0001, "1600x900 design scales to 0.8x at 1280x720")
	assert_true((fit.origin as Vector2).is_equal_approx(Vector2.ZERO), "16:9 needs no letterbox")

	var canvas: Control = menu.get_node_or_null("PageMargin") as Control
	assert_not_null(canvas, "design canvas exists")
	if canvas == null:
		return
	var viewport_rect := Rect2(Vector2.ZERO, menu.size)
	var expected_scale: float = float((MainMenu.compute_canvas_fit(menu.size) as Dictionary).scale)
	assert_almost_eq(canvas.scale.x, expected_scale, 0.001, "design canvas scale matches viewport fit")
	assert_almost_eq(canvas.scale.y, expected_scale, 0.001, "design canvas scale y matches viewport fit")
	_assert_inside_rect(canvas.get_global_rect(), viewport_rect, "design canvas fills the viewport")

	var top_bar: Rect2 = _global_rect(menu, "PageMargin/Page/TopBar")
	var header: Rect2 = _global_rect(menu, "PageMargin/Page/Header")
	var single_card: Rect2 = _global_rect(menu, "PageMargin/Page/Body/SinglePlayerCard")
	var footer: Rect2 = _global_rect(menu, "PageMargin/Page/FooterPanel")
	var card_prefix: String = "PageMargin/Page/Body/SinglePlayerCard/SingleMargin/SingleColumn"
	for control_path: String in [
		"PageMargin/Page/TopBar/HelpButton", "PageMargin/Page/TopBar/SettingsButton", "PageMargin/Page/TopBar/QuitButton",
		"PageMargin/Page/Header/TitleLabel", "PageMargin/Page/Header/SubtitleLabel",
		"%s/SkirmishTopRow/SkirmishGlyphHost" % card_prefix,
		"%s/SkirmishDescription" % card_prefix,
		"%s/SkirmishFeatureGrid" % card_prefix,
		"%s/SkirmishButton" % card_prefix,
		"%s/MultiplayerButton" % card_prefix,
		"%s/SkirmishCaption" % card_prefix,
		"PageMargin/Page/FooterPanel/FooterMargin/FooterHintLabel",
	]:
		_assert_inside_rect(_global_rect(menu, control_path), viewport_rect, "HD control %s" % control_path)
	var blocks: Array[Dictionary] = [
		{"name": "TopBar", "rect": top_bar},
		{"name": "Header", "rect": header},
		{"name": "SinglePlayerCard", "rect": single_card},
		{"name": "FooterPanel", "rect": footer},
	]
	for first_index: int in range(blocks.size()):
		for second_index: int in range(first_index + 1, blocks.size()):
			_assert_no_overlap(
				blocks[first_index].rect, blocks[first_index].name,
				blocks[second_index].rect, blocks[second_index].name
			)
	assert_true(top_bar.end.y <= header.position.y + RECT_EPSILON, "HD: TopBar sits above header")
	assert_true(header.end.y <= single_card.position.y + RECT_EPSILON, "HD: header sits above Skirmish card")
	assert_true(single_card.end.y <= footer.position.y + RECT_EPSILON, "HD: Skirmish card sits above footer")
	assert_almost_eq(single_card.get_center().x, viewport_rect.get_center().x, 1.0, "HD: Skirmish card stays centred")
	assert_true(single_card.size.x >= 960.0 * expected_scale - RECT_EPSILON, "HD: hero card keeps its wide proportions")
	assert_true(single_card.size.y >= 380.0 * expected_scale - RECT_EPSILON, "HD: hero card keeps its height")
	assert_true(_global_rect(menu, "%s/SkirmishButton" % card_prefix).size.y >= 48.0 * expected_scale - RECT_EPSILON,
		"HD: Skirmish CTA keeps a usable target height")
	assert_true(_global_rect(menu, "%s/MultiplayerButton" % card_prefix).size.y >= 44.0 * expected_scale - RECT_EPSILON,
		"HD: Multiplayer button keeps a usable target height")
	var hd_grid: GridContainer = menu.get_node_or_null("%s/SkirmishFeatureGrid" % card_prefix) as GridContainer
	assert_true(hd_grid != null and hd_grid.get_child_count() == 6, "HD: all six feature bullets stay rendered")
	assert_null(menu.find_child("MultiplayerCard", true, false), "HD: old multiplayer card stays removed")
	await _ensure_window_size(WINDOW_SIZE)


# ---------------------------------------------------------------------------
# Mode selection: Skirmish only
# ---------------------------------------------------------------------------

func test_skirmish_button_exists_and_fits_layout() -> void:
	var menu: MainMenu = await _spawn_menu()
	if menu == null:
		return
	var skirmish_button: Button = menu.get_node_or_null("%SkirmishButton") as Button
	assert_not_null(skirmish_button, "%SkirmishButton must exist")
	if skirmish_button == null:
		return
	assert_eq(skirmish_button.text, "Skirmish vs AI")
	assert_true(skirmish_button.is_visible_in_tree(), "SkirmishButton must be visible")
	assert_true(skirmish_button.focus_mode != Control.FOCUS_NONE, "SkirmishButton must accept keyboard focus")
	assert_true(skirmish_button.custom_minimum_size.y >= 52.0, "Skirmish CTA should be large")
	assert_true(skirmish_button.get_theme_font_size("font_size") >= 20, "Skirmish CTA font should be large")
	assert_eq(
		skirmish_button,
		menu.get_node("PageMargin/Page/Body/SinglePlayerCard/SingleMargin/SingleColumn/SkirmishButton"),
		"SkirmishButton lives in the single-player card"
	)
	var label_texts: Array[String] = []
	_collect_label_texts(menu, label_texts)
	var joined: String = "\n".join(label_texts)
	assert_true(joined.contains("Skirmish vs AI"), "Skirmish heading present")
	assert_true(joined.contains("Build a settlement from nothing"), "Skirmish description explains the mode")
	assert_true(joined.contains("Play locally against the AI or go online in Multiplayer"), "Description names both local Skirmish and online Multiplayer")
	var multiplayer_button: Button = menu.get_node_or_null("%MultiplayerButton") as Button
	assert_not_null(multiplayer_button, "Multiplayer button exists beside Skirmish")
	if multiplayer_button != null:
		assert_true(multiplayer_button.is_visible_in_tree(), "Multiplayer button visible")
		assert_eq(multiplayer_button.text, "Multiplayer")
		assert_true(multiplayer_button.focus_mode != Control.FOCUS_NONE, "Multiplayer accepts keyboard focus")
	var focus_owner: Control = menu.get_viewport().gui_get_focus_owner()
	assert_eq(focus_owner, skirmish_button, "Skirmish vs AI keeps initial focus")


func test_select_skirmish_navigates_without_touching_network_config() -> void:
	var menu: MainMenu = await _spawn_menu()
	if menu == null:
		return
	NetworkLaunchConfig.configure_join("10.0.0.5", 8123)
	assert_true(menu.select_skirmish(), "Skirmish should always be accepted")
	assert_eq(_emitted_paths, [NATION_SELECT_SCENE_PATH] as Array[String], "Skirmish must open the nation select screen first")
	assert_eq(NetworkLaunchConfig.mode, NetworkLaunchConfig.MODE_JOIN, "Skirmish must not reset network launch intent")
	assert_eq(NetworkLaunchConfig.address, "10.0.0.5")
	assert_eq(NetworkLaunchConfig.port, 8123)
	assert_eq(menu.get_status_text(), "")
	assert_false(menu.is_status_error())

	# Pressing the real button behaves identically and keeps config intact.
	NetworkLaunchConfig.configure_host(9000)
	_emitted_paths.clear()
	var skirmish_button: Button = menu.get_node("%SkirmishButton") as Button
	skirmish_button.pressed.emit()
	assert_eq(_emitted_paths, [NATION_SELECT_SCENE_PATH] as Array[String], "Skirmish button opens nation select")
	assert_eq(NetworkLaunchConfig.mode, NetworkLaunchConfig.MODE_HOST)
	assert_eq(NetworkLaunchConfig.port, 9000)


func test_multiplayer_button_opens_server_browser_and_backend_scenes_stay_available() -> void:
	var menu: MainMenu = await _spawn_menu()
	if menu == null:
		return
	# Old Online Rooms card/button/glyph stay gone; the new Multiplayer button replaces them.
	assert_null(menu.find_child("MultiplayerCard", true, false), "Old MultiplayerCard is gone")
	assert_null(menu.find_child("OnlineRoomsButton", true, false), "Old OnlineRoomsButton is gone")
	assert_null(menu.find_child("MultiGlyphHost", true, false), "Old multiplayer glyph is gone")
	assert_false(menu.has_method("select_server_rooms"), "MainMenu no longer exposes select_server_rooms")
	var constants: Dictionary = (menu.get_script() as GDScript).get_script_constant_map()
	assert_true(constants.has("SCENE_SERVER_BROWSER"), "MainMenu references the server browser scene")
	assert_eq(MainMenu.SCENE_SERVER_BROWSER, SERVER_BROWSER_SCENE_PATH)
	var focusable: Array[String] = []
	for node: Node in menu.find_children("*", "Button", true, false):
		if (node as Button).is_visible_in_tree():
			focusable.append(String(node.name))
	focusable.sort()
	assert_eq(focusable, ["HelpButton", "MultiplayerButton", "QuitButton", "SettingsButton", "SkirmishButton"] as Array[String],
		"Visible menu buttons: Skirmish, Multiplayer, Help, Settings and Quit")
	assert_eq(menu.get_status_text(), "")
	assert_false(menu.is_status_error())
	assert_true(menu.select_multiplayer(), "select_multiplayer is accepted")
	assert_eq(_emitted_paths, [SERVER_BROWSER_SCENE_PATH] as Array[String], "Multiplayer opens the server browser")
	_emitted_paths.clear()
	var multiplayer_button: Button = menu.get_node("%MultiplayerButton") as Button
	multiplayer_button.pressed.emit()
	assert_eq(_emitted_paths, [SERVER_BROWSER_SCENE_PATH] as Array[String], "Multiplayer button opens the server browser")
	# The multiplayer backend scenes stay present for the browser/lobby/match flow.
	for internal_scene: String in [
		SERVER_BROWSER_SCENE_PATH,
		"res://scenes/menus/skirmish_lobby.tscn",
		"res://scenes/match/network_skirmish_match.tscn",
		DEDICATED_SERVER_SCENE_PATH,
		"res://scenes/match/dedicated_duel.tscn",
	]:
		assert_true(ResourceLoader.exists(internal_scene), "Multiplayer scene still exists: %s" % internal_scene)
	# Dedicated-server feature builds and the CLI flag still route as tooling.
	var dedicated: Dictionary = MainMenu.parse_launch_args(PackedStringArray(["--dedicated-server", "--port=7123"]))
	assert_eq(dedicated.action, MainMenu.ACTION_DEDICATED_SERVER, "--dedicated-server stays available as tooling")
	assert_eq(MainMenu.SCENE_DEDICATED_SERVER, DEDICATED_SERVER_SCENE_PATH)


func test_keyboard_focus_order_covers_top_bar_controls_and_skirmish() -> void:
	var menu: MainMenu = await _spawn_menu()
	if menu == null:
		return
	var skirmish_button: Button = menu.get_node("%SkirmishButton") as Button
	var multiplayer_button: Button = menu.get_node("%MultiplayerButton") as Button
	var help_button: Button = menu.get_node("%HelpButton") as Button
	var settings_button: Button = menu.get_node("%SettingsButton") as Button
	var quit_button: Button = menu.get_node("%QuitButton") as Button
	var viewport: Viewport = menu.get_viewport()
	assert_eq(viewport.gui_get_focus_owner(), skirmish_button, "Skirmish CTA owns initial focus")
	var visited: Array[Button] = [skirmish_button]
	for _step: int in range(4):
		await _push_key(KEY_TAB)
		var owner: Control = viewport.gui_get_focus_owner()
		assert_true(owner is Button, "Tab focus lands on a menu button")
		if owner is Button:
			visited.append(owner as Button)
	await _push_key(KEY_TAB)
	assert_eq(viewport.gui_get_focus_owner(), skirmish_button, "Tab wraps back to the Skirmish CTA")
	var names: Array[String] = []
	for button: Button in visited:
		names.append(String(button.name))
	names.sort()
	var expected: Array[String] = ["HelpButton", "MultiplayerButton", "QuitButton", "SettingsButton", "SkirmishButton"]
	expected.sort()
	assert_eq(names, expected, "Tab reaches Help, Settings, Quit, Skirmish and Multiplayer exactly once per cycle")
	assert_true(visited.has(multiplayer_button), "Multiplayer button is keyboard reachable")
	assert_true(visited.has(help_button) and visited.has(settings_button) and visited.has(quit_button),
		"Top-bar Help, Settings and Quit are keyboard reachable")
	# Enter on the focused Skirmish CTA activates it.
	skirmish_button.grab_focus()
	_emitted_paths.clear()
	await _push_key(KEY_ENTER)
	assert_eq(_emitted_paths, [NATION_SELECT_SCENE_PATH] as Array[String], "Enter on Skirmish opens nation select")


func _push_key(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.pressed = pressed
		get_scene_tree().root.push_input(event)
		await get_scene_tree().process_frame


# ---------------------------------------------------------------------------
# Settings overlay and navigation switch
# ---------------------------------------------------------------------------

func test_settings_button_opens_and_closes_shared_overlay() -> void:
	var menu: MainMenu = await _spawn_menu()
	if menu == null:
		return
	var overlay: SettingsOverlay = menu.get_settings_overlay()
	assert_not_null(overlay, "main menu hosts the shared SettingsOverlay")
	if overlay == null:
		return
	assert_false(menu.is_settings_open(), "settings closed by default")
	assert_false(overlay.is_open())
	var settings_button: Button = menu.get_node("%SettingsButton") as Button
	settings_button.pressed.emit()
	assert_true(menu.is_settings_open(), "Settings button opens overlay")
	assert_true(overlay.is_open())
	assert_eq(overlay.get_active_tab(), &"game", "Settings button opens Game tab")
	# The full-screen backdrop blocks clicks from reaching the menu underneath.
	var overlay_root: Control = overlay.get_overlay_root()
	assert_eq(overlay_root.mouse_filter, Control.MOUSE_FILTER_STOP, "overlay root consumes mouse input")
	assert_true(overlay_root.is_visible_in_tree())
	# Menu actions stay inert while the overlay is open (even via signals/focus).
	var skirmish_button: Button = menu.get_node("%SkirmishButton") as Button
	var help_button: Button = menu.get_node("%HelpButton") as Button
	for button: Button in [skirmish_button, help_button, settings_button]:
		assert_eq(button.focus_mode, Control.FOCUS_NONE, "%s loses focus while settings open" % button.name)
	skirmish_button.pressed.emit()
	help_button.pressed.emit()
	assert_true(menu.is_settings_open(), "menu actions cannot navigate or close settings")
	assert_true(_emitted_paths.is_empty(), "blocked menu buttons emit no navigation")
	# Menu buttons remain functional after closing the overlay.
	var closed_count: Array[int] = [0]
	overlay.closed.connect(func() -> void: closed_count[0] += 1)
	menu.close_settings()
	assert_false(menu.is_settings_open(), "close_settings closes overlay")
	assert_eq(closed_count[0], 1, "closed signal emitted once")
	assert_false(overlay.is_open())
	menu.open_settings(&"controls")
	assert_true(menu.is_settings_open(), "open_settings reopens overlay")
	assert_eq(overlay.get_active_tab(), &"controls", "open_settings honours tab argument")
	# Closing through the overlay itself (Done / ✕ / Esc path) restores focus
	# only after the Settings button can accept it again (no focus warning).
	overlay.close()
	assert_false(menu.is_settings_open(), "overlay.close closes settings")
	assert_true(skirmish_button.focus_mode != Control.FOCUS_NONE, "menu buttons regain focus after closing")
	assert_eq(menu.get_viewport().gui_get_focus_owner(), settings_button, "focus returns to Settings button after close")
	menu.close_settings()
	assert_true(menu.select_skirmish(), "menu mode selection still works")
	assert_eq(_emitted_paths, [NATION_SELECT_SCENE_PATH] as Array[String], "Skirmish routes through nation select")


func test_navigation_defaults_to_enabled_and_quit_is_wired() -> void:
	# A freshly instantiated menu enables navigation by default; tests flip it off.
	var packed: PackedScene = load(MENU_SCENE_PATH) as PackedScene
	assert_not_null(packed)
	if packed == null:
		return
	var menu: MainMenu = packed.instantiate() as MainMenu
	assert_not_null(menu)
	if menu == null:
		return
	assert_true(menu.navigation_enabled, "navigation_enabled must default to true for real players")
	menu.navigation_enabled = false
	add_root_node(menu)
	await _wait_frames(2)
	menu.navigation_requested.connect(_on_navigation_requested)

	# QuitButton must be wired to a callable (pressing it for real would quit the runner).
	var quit_button: Button = menu.get_node("%QuitButton") as Button
	assert_not_null(quit_button)
	if quit_button != null:
		assert_true(quit_button.pressed.get_connections().size() >= 1, "QuitButton must have a pressed handler")
		var has_quit_handler: bool = false
		for connection: Dictionary in quit_button.pressed.get_connections():
			if connection.callable.get_method() == "_on_quit_pressed":
				has_quit_handler = true
		assert_true(has_quit_handler, "QuitButton should call _on_quit_pressed")
		assert_eq(menu.get_node("PageMargin/Page/TopBar/QuitButton"), quit_button)

	# With navigation disabled, selecting Skirmish does not swap scenes.
	var scene_before: Node = get_scene_tree().current_scene
	assert_true(menu.select_skirmish())
	await _wait_frames(2)
	assert_eq(_emitted_paths, [NATION_SELECT_SCENE_PATH] as Array[String])
	assert_eq(get_scene_tree().current_scene, scene_before)


# ---------------------------------------------------------------------------
# Launch arguments and status feedback
# ---------------------------------------------------------------------------

func test_parse_port_text_shared_helper() -> void:
	assert_eq(MainMenu.parse_port_text("7000"), 7000)
	assert_eq(MainMenu.parse_port_text(" 1024 "), 1024)
	assert_eq(MainMenu.parse_port_text("65535"), 65535)
	for bad: String in ["", "   ", "1023", "65536", "abc", "-1", "7.5", "7000a", "123456"]:
		assert_eq(MainMenu.parse_port_text(bad), -1, "parse_port_text('%s') must be -1" % bad)


func test_parse_launch_args_kept_flags_and_rejected_removed_flags() -> void:
	NetworkLaunchConfig.configure_join("9.9.9.9", 7777)

	var none: Dictionary = MainMenu.parse_launch_args(PackedStringArray())
	assert_eq(none.action, MainMenu.ACTION_NONE)
	assert_eq(none.address, "")
	assert_eq(none.port, 0)
	assert_eq(none.error, "")

	var gallery: Dictionary = MainMenu.parse_launch_args(PackedStringArray(["--gallery"]))
	assert_eq(gallery.action, MainMenu.ACTION_GALLERY)
	assert_eq(gallery.address, "")
	assert_eq(gallery.port, 0)
	assert_eq(gallery.error, "")

	for valid_args: PackedStringArray in [
		PackedStringArray(["--dedicated-server"]),
		PackedStringArray(["--dedicated-server", "--port=8123"]),
		PackedStringArray(["--dedicated-server", "--port", "9001"]),
		PackedStringArray(["--port=9002", "--dedicated-server"]),
		PackedStringArray([
			"--dedicated-server", "--port=7123", "--max-rooms=4",
			"--ready-file=/tmp/opencode/r.txt", "--verbose",
		]),
		PackedStringArray(["--dedicated-server", "--max-rooms", "3"]),
		PackedStringArray(["--dedicated-server", "--ready-file", "/tmp/opencode/r.txt"]),
	]:
		var parsed: Dictionary = MainMenu.parse_launch_args(valid_args)
		assert_eq(parsed.action, MainMenu.ACTION_DEDICATED_SERVER, "Valid dedicated args accepted: %s" % str(valid_args))
		assert_eq(parsed.error, "", "Valid dedicated args carry no error: %s" % str(valid_args))
		assert_eq(parsed.address, "")
		assert_eq(parsed.port, 0, "Dedicated server scene reads --port itself")

	# Removed LAN duel flags are unknown options now.
	for removed_args: PackedStringArray in [
		PackedStringArray(["--host"]),
		PackedStringArray(["--host", "--port=8123"]),
		PackedStringArray(["--port=9002", "--host"]),
		PackedStringArray(["--join=192.168.1.20:7050"]),
		PackedStringArray(["--join", "192.168.1.21"]),
		PackedStringArray(["--join", "10.0.0.1", "--port=7301"]),
		PackedStringArray(["--dedicated-server", "--host"]),
		PackedStringArray(["--dedicated-server", "--join=10.0.0.1"]),
		PackedStringArray(["--skirmish", "--host"]),
		PackedStringArray(["--skirmish", "--join=10.0.0.1"]),
	]:
		var removed: Dictionary = MainMenu.parse_launch_args(removed_args)
		assert_eq(removed.action, MainMenu.ACTION_NONE, "Removed flags reject action: %s" % str(removed_args))
		assert_true(String(removed.error).contains("Unknown launch option"), "Removed flag reports unknown option: %s" % str(removed_args))
		assert_eq(removed.address, "")
		assert_eq(removed.port, 0)

	# --port and dedicated-only flags require --dedicated-server.
	for bad_args: PackedStringArray in [
		PackedStringArray(["--port=7000"]),
		PackedStringArray(["--port", "7000"]),
		PackedStringArray(["--port=7000", "--gallery"]),
		PackedStringArray(["--skirmish", "--port=7000"]),
		PackedStringArray(["--max-rooms=4"]),
		PackedStringArray(["--max-rooms"]),
		PackedStringArray(["--ready-file=/tmp/opencode/r.txt"]),
		PackedStringArray(["--verbose"]),
		PackedStringArray(["--dedicated-server", "--port=80"]),
		PackedStringArray(["--dedicated-server", "--port=1023"]),
		PackedStringArray(["--dedicated-server", "--port=65536"]),
		PackedStringArray(["--dedicated-server", "--port=abc"]),
		PackedStringArray(["--dedicated-server", "--port="]),
		PackedStringArray(["--dedicated-server", "--port"]),
		PackedStringArray(["--dedicated-server", "--max-rooms"]),
		PackedStringArray(["--dedicated-server", "--ready-file"]),
		PackedStringArray(["--dedicated-server", "--gallery"]),
		PackedStringArray(["--dedicated-server", "--skirmish"]),
		PackedStringArray(["--skirmish", "--gallery"]),
		PackedStringArray(["--gallery", "--nation=random"]),
		PackedStringArray(["--unknown"]),
		PackedStringArray(["stray"]),
	]:
		var parsed: Dictionary = MainMenu.parse_launch_args(bad_args)
		assert_eq(parsed.action, MainMenu.ACTION_NONE, "Invalid args should resolve to no action: %s" % str(bad_args))
		assert_false(String(parsed.error).is_empty(), "Invalid args need an error message: %s" % str(bad_args))
		assert_eq(parsed.address, "")
		assert_eq(parsed.port, 0)

	# Parser is pure: every parse call above left the launch config untouched.
	assert_eq(NetworkLaunchConfig.mode, NetworkLaunchConfig.MODE_JOIN)
	assert_eq(NetworkLaunchConfig.address, "9.9.9.9")
	assert_eq(NetworkLaunchConfig.port, 7777)


func test_apply_launch_args_defers_navigation_and_shows_errors() -> void:
	var menu: MainMenu = await _spawn_menu()
	if menu == null:
		return
	var scene_before: Node = get_scene_tree().current_scene

	# No flags: nothing happens.
	NetworkLaunchConfig.configure_join("10.9.9.9", 7999)
	assert_true(menu.apply_launch_args(PackedStringArray()))
	await _wait_frames(2)
	assert_eq(NetworkLaunchConfig.mode, NetworkLaunchConfig.MODE_JOIN, "'none' must not touch config")
	assert_true(_emitted_paths.is_empty())
	assert_eq(menu.get_status_text(), "")

	# Skirmish, gallery and dedicated-server flags defer navigation.
	for entry: Dictionary in [
		{"args": PackedStringArray(["--skirmish"]), "path": SKIRMISH_SCENE_PATH},
		{"args": PackedStringArray(["--gallery"]), "path": GALLERY_SCENE_PATH},
		{"args": PackedStringArray(["--dedicated-server", "--port=7123"]), "path": DEDICATED_SERVER_SCENE_PATH},
	]:
		var entry_args: PackedStringArray = entry["args"] as PackedStringArray
		var expected_path: String = String(entry["path"])
		_emitted_paths.clear()
		assert_true(menu.apply_launch_args(entry_args), "Accepted args: %s" % str(entry_args))
		assert_eq(menu.get_status_text(), "")
		assert_false(menu.is_status_error())
		assert_true(_emitted_paths.is_empty(), "Navigation is deferred until the menu tree is ready")
		await _wait_frames(2)
		assert_eq(_emitted_paths, [expected_path] as Array[String], "Args navigate to expected scene: %s" % str(entry_args))
		assert_eq(get_scene_tree().current_scene, scene_before, "navigation_enabled=false must never swap the scene")

	# Invalid flags: error status, no config change and no navigation.
	_emitted_paths.clear()
	var status_label: Label = menu.get_node("%StatusLabel") as Label
	for bad_args: PackedStringArray in [
		PackedStringArray(["--host"]),
		PackedStringArray(["--host", "--port=8123"]),
		PackedStringArray(["--join=127.0.0.1:7000"]),
		PackedStringArray(["--join", "127.0.0.1"]),
		PackedStringArray(["--port=7000"]),
		PackedStringArray(["--skirmish", "--port=7000"]),
		PackedStringArray(["--dedicated-server", "--port=80"]),
		PackedStringArray(["--nope"]),
	]:
		assert_false(menu.apply_launch_args(bad_args), "Invalid args must be rejected: %s" % str(bad_args))
		assert_true(menu.is_status_error())
		assert_false(menu.get_status_text().is_empty())
		assert_true(status_label.visible, "StatusLabel must be visible on error")
		assert_eq(status_label.text, menu.get_status_text())
		var error_color: Color = status_label.get_theme_color("font_color")
		assert_true(error_color.r > error_color.g + 0.15, "Error status should be red-tinted")
		assert_eq(NetworkLaunchConfig.mode, NetworkLaunchConfig.MODE_JOIN)
		assert_eq(NetworkLaunchConfig.port, 7999)
		await _wait_frames(2)
		assert_true(_emitted_paths.is_empty(), "Invalid args must not navigate: %s" % str(bad_args))
	assert_eq(get_scene_tree().current_scene, scene_before)

	# A later successful launch clears the error status.
	_emitted_paths.clear()
	assert_true(menu.apply_launch_args(PackedStringArray(["--gallery"])))
	assert_eq(menu.get_status_text(), "")
	assert_false(menu.is_status_error())
	assert_false(status_label.visible)
	await _wait_frames(2)
	assert_eq(_emitted_paths, [GALLERY_SCENE_PATH] as Array[String])


func test_skirmish_launch_flag_parses_and_navigates() -> void:
	MatchSetupState.reset()
	NetworkLaunchConfig.configure_join("10.2.2.2", 7666)
	var parsed: Dictionary = MainMenu.parse_launch_args(PackedStringArray(["--skirmish"]))
	assert_eq(parsed.action, MainMenu.ACTION_SKIRMISH)
	assert_eq(parsed.address, "")
	assert_eq(parsed.port, 0)
	assert_eq(parsed.error, "")
	for bad_args: PackedStringArray in [
		PackedStringArray(["--skirmish", "--host"]),
		PackedStringArray(["--skirmish", "--join=10.0.0.1"]),
		PackedStringArray(["--skirmish", "--gallery"]),
		PackedStringArray(["--skirmish", "--port=7000"]),
		PackedStringArray(["--skirmish", "--nation=atlantis"]),
		PackedStringArray(["--skirmish", "--nation="]),
		PackedStringArray(["--skirmish", "--enemy-nation=nowhere"]),
		PackedStringArray(["--nation=nation.aurelith"]),
		PackedStringArray(["--gallery", "--nation=random"]),
	]:
		var bad: Dictionary = MainMenu.parse_launch_args(bad_args)
		assert_eq(bad.action, MainMenu.ACTION_NONE, "Conflicting skirmish args rejected: %s" % str(bad_args))
		assert_false(String(bad.error).is_empty(), "Conflicting skirmish args need an error: %s" % str(bad_args))
	assert_eq(NetworkLaunchConfig.mode, NetworkLaunchConfig.MODE_JOIN, "Parser never mutates config")
	assert_eq(NetworkLaunchConfig.port, 7666)

	var menu: MainMenu = await _spawn_menu()
	if menu == null:
		return
	assert_true(menu.apply_launch_args(PackedStringArray(["--skirmish"])))
	assert_true(_emitted_paths.is_empty(), "Navigation is deferred until the menu tree is ready")
	await _wait_frames(3)
	assert_eq(_emitted_paths, [SKIRMISH_SCENE_PATH] as Array[String])
	assert_eq(NetworkLaunchConfig.mode, NetworkLaunchConfig.MODE_JOIN, "Launch flag keeps network config untouched")
	assert_eq(NetworkLaunchConfig.port, 7666)
	assert_eq(menu.get_status_text(), "")

	# Invalid combination shows an error and does not navigate.
	_emitted_paths.clear()
	assert_false(menu.apply_launch_args(PackedStringArray(["--skirmish", "--host"])))
	assert_true(menu.is_status_error())
	await _wait_frames(2)
	assert_true(_emitted_paths.is_empty())

	# Direct --skirmish resets any pending nation setup to standalone defaults.
	MatchSetupState.configure(&"nation.thornwood", &"nation.dunescar", 12)
	_emitted_paths.clear()
	assert_true(menu.apply_launch_args(PackedStringArray(["--skirmish"])))
	await _wait_frames(3)
	assert_eq(_emitted_paths, [SKIRMISH_SCENE_PATH] as Array[String])
	assert_false(MatchSetupState.has_pending, "--skirmish without nation flags uses standalone defaults")
	assert_eq(MatchSetupState.get_player_nation_id(), &"nation.aurelith")
	assert_eq(MatchSetupState.get_enemy_nation_id(), &"nation.ironvale")

	# Optional --nation / --enemy-nation configure the setup (random allowed).
	var with_nations: Dictionary = MainMenu.parse_launch_args(PackedStringArray([
		"--skirmish", "--nation=thornwood", "--enemy-nation=nation.dunescar",
	]))
	assert_eq(with_nations.action, MainMenu.ACTION_SKIRMISH)
	assert_eq(with_nations.error, "")
	assert_eq(with_nations["player_nation_choice"], "nation.thornwood")
	assert_eq(with_nations["enemy_nation_choice"], "nation.dunescar")
	var with_random: Dictionary = MainMenu.parse_launch_args(PackedStringArray([
		"--skirmish", "--nation=random", "--enemy-nation=random",
	]))
	assert_eq(with_random.action, MainMenu.ACTION_SKIRMISH)
	assert_eq(with_random["player_nation_choice"], "random")
	assert_eq(with_random["enemy_nation_choice"], "random")
	var space_form: Dictionary = MainMenu.parse_launch_args(PackedStringArray([
		"--skirmish", "--nation", "ironvale", "--enemy-nation", "aurelith",
	]))
	assert_eq(space_form.action, MainMenu.ACTION_SKIRMISH)
	assert_eq(space_form["player_nation_choice"], "nation.ironvale")
	assert_eq(space_form["enemy_nation_choice"], "nation.aurelith")
	_emitted_paths.clear()
	assert_true(menu.apply_launch_args(PackedStringArray([
		"--skirmish", "--nation=thornwood", "--enemy-nation=dunescar",
	])))
	await _wait_frames(3)
	assert_eq(_emitted_paths, [SKIRMISH_SCENE_PATH] as Array[String], "--skirmish launches the match directly")
	assert_true(MatchSetupState.has_pending)
	assert_eq(MatchSetupState.player_choice, &"nation.thornwood")
	assert_eq(MatchSetupState.enemy_choice, &"nation.dunescar")
	var consumed: Dictionary = MatchSetupState.consume()
	assert_eq(consumed["player_nation_id"], &"nation.thornwood")
	assert_eq(consumed["enemy_nation_id"], &"nation.dunescar")
	assert_false(bool(consumed["player_rolled"]))
	# Only the player nation flag: enemy falls back to the default enemy nation.
	_emitted_paths.clear()
	assert_true(menu.apply_launch_args(PackedStringArray(["--skirmish", "--nation=random"])))
	await _wait_frames(3)
	assert_eq(_emitted_paths, [SKIRMISH_SCENE_PATH] as Array[String])
	assert_eq(MatchSetupState.player_choice, &"random")
	assert_eq(MatchSetupState.enemy_choice, &"nation.ironvale")
	var rolled: Dictionary = MatchSetupState.consume()
	assert_true(bool(rolled["player_rolled"]), "--nation=random is rolled when the match starts")
	assert_true(NationRegistry.get_nation_ids().has(rolled["player_nation_id"] as StringName))
	assert_eq(rolled["enemy_nation_id"], &"nation.ironvale")
	MatchSetupState.reset()

