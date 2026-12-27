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
const ONLINE_ROOMS_HELPER_TEXT: String = "Browse 1v1 duel rooms hosted on dedicated servers. Skirmish multiplayer rooms are not available yet."

const REMOVED_MENU_NODES: Array[String] = [
	"DuelVsAiButton", "HostButton", "JoinButton", "AddressInput", "PortInput",
	"DuelGlyphHost", "DuelTopRow", "SingleDivider",
	"FieldsRow", "MultiButtons", "MultiEnterHint",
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
	var online_rooms_button: Button = menu.get_node_or_null("%OnlineRoomsButton") as Button
	var quit_button: Button = menu.get_node_or_null("%QuitButton") as Button
	var settings_button: Button = menu.get_node_or_null("%SettingsButton") as Button
	var help_button: Button = menu.get_node_or_null("%HelpButton") as Button
	var status_label: Label = menu.get_node_or_null("%StatusLabel") as Label
	var footer_hint: Label = menu.get_node_or_null("%FooterHintLabel") as Label
	assert_not_null(skirmish_button, "%SkirmishButton must exist")
	assert_not_null(online_rooms_button, "%OnlineRoomsButton must exist")
	assert_not_null(quit_button, "%QuitButton must exist")
	assert_not_null(settings_button, "%SettingsButton must exist")
	assert_not_null(help_button, "%HelpButton must exist")
	assert_not_null(status_label, "%StatusLabel must exist")
	assert_not_null(footer_hint, "%FooterHintLabel must exist")
	if skirmish_button == null or online_rooms_button == null or quit_button == null:
		return
	if settings_button == null or help_button == null or status_label == null or footer_hint == null:
		return

	assert_eq(skirmish_button.text, "Skirmish vs AI")
	assert_eq(online_rooms_button.text, "Online Rooms — Dedicated Server")
	assert_eq(quit_button.text, "Quit")
	assert_eq(settings_button.text, "Settings")
	assert_eq(help_button.text, "Help")
	for button: Button in [skirmish_button, online_rooms_button, quit_button, settings_button, help_button]:
		assert_true(button.is_visible_in_tree(), "%s must be visible" % button.name)
		assert_true(button.focus_mode != Control.FOCUS_NONE, "%s must accept keyboard focus" % button.name)
	for button: Button in [skirmish_button, online_rooms_button, quit_button, help_button]:
		assert_true(button.custom_minimum_size.y >= 36.0, "%s needs an adequate target height" % button.name)
	assert_true(skirmish_button.custom_minimum_size.y >= 52.0, "Primary CTA should be large")
	assert_true(skirmish_button.get_theme_font_size("font_size") >= 20, "Primary CTA font should be large")
	assert_true(online_rooms_button.get_theme_font_size("font_size") >= 16, "Online Rooms button font should be readable")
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
	assert_true(joined.contains("Online Rooms"), "Online Rooms heading present")
	assert_true(joined.contains("MULTIPLAYER  ·  ONLINE ROOMS"), "Online Rooms kicker present")
	assert_not_null(
		_find_label_with_text(menu, ONLINE_ROOMS_HELPER_TEXT),
		"Online Rooms helper text must honestly describe the current 1v1 dedicated rooms"
	)
	for forbidden: String in [
		"Host or Join a Duel", "LAN DUEL", "Duel vs Computer", "LOCAL 1v1",
		"Host Multiplayer Duel", "Join Multiplayer Duel", "HOST ADDRESS", "PORT (",
	]:
		assert_false(joined.contains(forbidden), "Removed duel/LAN copy must be gone: %s" % forbidden)
	for removed_name: String in REMOVED_MENU_NODES:
		assert_null(menu.find_child(removed_name, true, false), "%s must not exist" % removed_name)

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
	var multi_card: Rect2 = _global_rect(menu, "PageMargin/Page/Body/MultiplayerCard")
	var footer: Rect2 = _global_rect(menu, "PageMargin/Page/FooterPanel")

	for path: String in [
		"PageMargin", "PageMargin/Page/TopBar", "PageMargin/Page/TopBar/VersionLabel",
		"PageMargin/Page/TopBar/QuitButton", "PageMargin/Page/TopBar/SettingsButton",
		"PageMargin/Page/Header", "PageMargin/Page/Header/TitleLabel", "PageMargin/Page/Header/SubtitleLabel",
		"PageMargin/Page/Body/SinglePlayerCard",
		"PageMargin/Page/Body/SinglePlayerCard/SingleMargin/SingleColumn/SkirmishTopRow/SkirmishGlyphHost",
		"PageMargin/Page/Body/SinglePlayerCard/SingleMargin/SingleColumn/SkirmishDescription",
		"PageMargin/Page/Body/SinglePlayerCard/SingleMargin/SingleColumn/SkirmishButton",
		"PageMargin/Page/Body/MultiplayerCard",
		"PageMargin/Page/Body/MultiplayerCard/MultiMargin/MultiColumn/MultiTopRow/MultiGlyphHost",
		"PageMargin/Page/Body/MultiplayerCard/MultiMargin/MultiColumn/MultiHelper",
		"PageMargin/Page/Body/MultiplayerCard/MultiMargin/MultiColumn/OnlineRoomsButton",
		"PageMargin/Page/Body/MultiplayerCard/MultiMargin/MultiColumn/StatusSlot",
		"PageMargin/Page/FooterPanel", "PageMargin/Page/FooterPanel/FooterMargin/FooterHintLabel",
	]:
		_assert_inside_rect(_global_rect(menu, path), viewport_rect, "Menu control %s" % path)

	var blocks: Array[Dictionary] = [
		{"name": "TopBar", "rect": top_bar},
		{"name": "Header", "rect": header},
		{"name": "SinglePlayerCard", "rect": single_card},
		{"name": "MultiplayerCard", "rect": multi_card},
		{"name": "FooterPanel", "rect": footer},
	]
	for first_index: int in range(blocks.size()):
		for second_index: int in range(first_index + 1, blocks.size()):
			_assert_no_overlap(
				blocks[first_index].rect, blocks[first_index].name,
				blocks[second_index].rect, blocks[second_index].name
			)
	assert_true(top_bar.end.y <= header.position.y + RECT_EPSILON, "TopBar sits above the header")
	assert_true(header.end.y <= single_card.position.y + RECT_EPSILON, "Header sits above the mode cards")
	assert_true(header.end.y <= multi_card.position.y + RECT_EPSILON, "Header sits above the mode cards")
	assert_true(single_card.end.y <= footer.position.y + RECT_EPSILON, "Cards sit above the footer")
	assert_true(multi_card.end.y <= footer.position.y + RECT_EPSILON, "Cards sit above the footer")

	var skirmish_rect: Rect2 = _global_rect(menu, "PageMargin/Page/Body/SinglePlayerCard/SingleMargin/SingleColumn/SkirmishButton")
	assert_true(single_card.grow(RECT_EPSILON).encloses(skirmish_rect), "Skirmish button stays inside the single-player card")
	assert_true(skirmish_rect.size.y >= 48.0, "Skirmish button needs adequate height")
	var online_rooms_rect: Rect2 = _global_rect(menu, "PageMargin/Page/Body/MultiplayerCard/MultiMargin/MultiColumn/OnlineRoomsButton")
	assert_true(multi_card.grow(RECT_EPSILON).encloses(online_rooms_rect), "Online Rooms button stays inside the multiplayer card")
	assert_true(online_rooms_rect.size.y >= 44.0, "Online Rooms button needs adequate height")
	var multi_column_path: String = "PageMargin/Page/Body/MultiplayerCard/MultiMargin/MultiColumn"
	for child_name: String in ["MultiTopRow", "MultiHelper", "OnlineRoomsButton", "StatusSlot"]:
		var child_rect: Rect2 = _global_rect(menu, "%s/%s" % [multi_column_path, child_name])
		assert_true(multi_card.grow(RECT_EPSILON).encloses(child_rect), "%s must stay inside the multiplayer card" % child_name)
	_assert_no_overlap(single_card, "SinglePlayerCard", multi_card, "MultiplayerCard")
	assert_true(single_card.size.x >= 400.0 and multi_card.size.x >= 540.0,
		"Cards should be generously sized: %s / %s" % [str(single_card.size), str(multi_card.size)])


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
	var multi_card: Rect2 = _global_rect(menu, "PageMargin/Page/Body/MultiplayerCard")
	var footer: Rect2 = _global_rect(menu, "PageMargin/Page/FooterPanel")
	for control_path: String in [
		"PageMargin/Page/TopBar/SettingsButton", "PageMargin/Page/TopBar/QuitButton",
		"PageMargin/Page/Header/TitleLabel", "PageMargin/Page/Header/SubtitleLabel",
		"PageMargin/Page/Body/SinglePlayerCard/SingleMargin/SingleColumn/SkirmishButton",
		"PageMargin/Page/Body/MultiplayerCard/MultiMargin/MultiColumn/OnlineRoomsButton",
		"PageMargin/Page/FooterPanel/FooterMargin/FooterHintLabel",
	]:
		_assert_inside_rect(_global_rect(menu, control_path), viewport_rect, "HD control %s" % control_path)
	var blocks: Array[Dictionary] = [
		{"name": "TopBar", "rect": top_bar},
		{"name": "Header", "rect": header},
		{"name": "SinglePlayerCard", "rect": single_card},
		{"name": "MultiplayerCard", "rect": multi_card},
		{"name": "FooterPanel", "rect": footer},
	]
	for first_index: int in range(blocks.size()):
		for second_index: int in range(first_index + 1, blocks.size()):
			_assert_no_overlap(
				blocks[first_index].rect, blocks[first_index].name,
				blocks[second_index].rect, blocks[second_index].name
			)
	assert_true(top_bar.end.y <= header.position.y + RECT_EPSILON, "HD: TopBar sits above header")
	assert_true(header.end.y <= single_card.position.y + RECT_EPSILON, "HD: header sits above single card")
	assert_true(header.end.y <= multi_card.position.y + RECT_EPSILON, "HD: header sits above multiplayer card")
	assert_true(single_card.end.y <= footer.position.y + RECT_EPSILON, "HD: single card sits above footer")
	assert_true(multi_card.end.y <= footer.position.y + RECT_EPSILON, "HD: multiplayer card sits above footer")
	assert_true(_global_rect(menu, "PageMargin/Page/Body/SinglePlayerCard/SingleMargin/SingleColumn/SkirmishButton").size.y >= 48.0 * expected_scale - RECT_EPSILON,
		"HD: Skirmish CTA keeps a usable target height")
	assert_true(_global_rect(menu, "PageMargin/Page/Body/MultiplayerCard/MultiMargin/MultiColumn/OnlineRoomsButton").size.y >= 44.0 * expected_scale - RECT_EPSILON,
		"HD: Online Rooms button keeps a usable target height")
	await _ensure_window_size(WINDOW_SIZE)


# ---------------------------------------------------------------------------
# Mode selection: Skirmish, Online Rooms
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
	assert_true(joined.contains("Age of Empires-style economy and army"), "Skirmish description explains the mode")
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


func test_select_server_rooms_navigates_to_browser() -> void:
	var menu: MainMenu = await _spawn_menu()
	if menu == null:
		return
	var button: Button = menu.get_node_or_null(
		"PageMargin/Page/Body/MultiplayerCard/MultiMargin/MultiColumn/OnlineRoomsButton"
	) as Button
	assert_not_null(button, "OnlineRoomsButton keeps its multiplayer card path")
	if button == null:
		return
	assert_eq(button.text, "Online Rooms — Dedicated Server")
	assert_true(button.is_visible_in_tree(), "OnlineRoomsButton visible")
	assert_true(button.focus_mode != Control.FOCUS_NONE, "OnlineRoomsButton focusable")
	assert_true(menu.select_server_rooms(), "select_server_rooms accepted")
	assert_eq(_emitted_paths, [SERVER_BROWSER_SCENE_PATH] as Array[String])
	assert_eq(menu.get_status_text(), "")
	assert_false(menu.is_status_error())

	_emitted_paths.clear()
	button.pressed.emit()
	assert_eq(_emitted_paths, [SERVER_BROWSER_SCENE_PATH] as Array[String], "Online Rooms button opens the server browser")
	assert_eq(menu.get_status_text(), "")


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
	var online_rooms_button: Button = menu.get_node("%OnlineRoomsButton") as Button
	for button: Button in [skirmish_button, online_rooms_button, settings_button]:
		assert_eq(button.focus_mode, Control.FOCUS_NONE, "%s loses focus while settings open" % button.name)
	skirmish_button.pressed.emit()
	online_rooms_button.pressed.emit()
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

	# With navigation disabled, selecting a mode does not swap scenes.
	var scene_before: Node = get_scene_tree().current_scene
	assert_true(menu.select_server_rooms())
	await _wait_frames(2)
	assert_eq(_emitted_paths, [SERVER_BROWSER_SCENE_PATH] as Array[String])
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

