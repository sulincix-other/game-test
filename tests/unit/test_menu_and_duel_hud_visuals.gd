extends "res://tests/framework/test_case.gd"
## Presentation checks for the main menu identity pass and the duel HUD restyle.
## Complements test_main_menu.gd / test_match_hud.gd without duplicating their
## behavioural contracts.

const MENU_SCENE_PATH: String = "res://scenes/menus/main_menu.tscn"
const HUD_SCENE_PATH: String = "res://scenes/ui/match_hud.tscn"
const KNIGHT_SCENE_PATH: String = "res://scenes/entities/heroes/knight.tscn"
const WINDOW_SIZE := Vector2i(1600, 900)


func _wait_frames(count: int) -> void:
	for _index: int in range(maxi(count, 1)):
		await get_scene_tree().process_frame


func _spawn_menu() -> MainMenu:
	var window: Window = get_scene_tree().root
	if window.size != WINDOW_SIZE:
		window.size = WINDOW_SIZE
		await _wait_frames(2)
	var packed: PackedScene = load(MENU_SCENE_PATH) as PackedScene
	assert_not_null(packed, "main menu loads")
	if packed == null:
		return null
	var menu: MainMenu = packed.instantiate() as MainMenu
	menu.navigation_enabled = false
	add_root_node(menu)
	await _wait_frames(3)
	return menu


func _spawn_hud() -> MatchHud:
	var window: Window = get_scene_tree().root
	if window.size != WINDOW_SIZE:
		window.size = WINDOW_SIZE
		await _wait_frames(2)
	var packed: PackedScene = load(HUD_SCENE_PATH) as PackedScene
	assert_not_null(packed, "match hud loads")
	if packed == null:
		return null
	var hud: MatchHud = packed.instantiate() as MatchHud
	add_root_node(hud)
	await _wait_frames(2)
	return hud


func _spawn_knight(owner_peer_id: int = 1) -> HeroEntity:
	var packed: PackedScene = load(KNIGHT_SCENE_PATH) as PackedScene
	assert_not_null(packed, "knight scene loads")
	if packed == null:
		return null
	var hero: HeroEntity = packed.instantiate() as HeroEntity
	hero.owner_peer_id = owner_peer_id
	add_root_node(hero)
	await _wait_frames(1)
	return hero


func _collect_labels(node: Node, out: Array[String]) -> void:
	for child: Node in node.get_children():
		if child is Label:
			out.append((child as Label).text)
		_collect_labels(child, out)


func test_menu_ornaments_glyphs_and_style_hierarchy() -> void:
	var menu: MainMenu = await _spawn_menu()
	if menu == null:
		return
	var header: Control = menu.get_node_or_null("PageMargin/Page/Header") as Control
	assert_not_null(header, "header exists")
	if header != null:
		var crest_row: Control = header.get_node_or_null("CrestRow") as Control
		assert_not_null(crest_row, "heraldic crest row installed above the title")
		if crest_row != null:
			assert_eq(crest_row.get_index(), 0, "crest sits above TitleLabel")
			assert_not_null(crest_row.get_node_or_null("Crest"), "crest emblem exists")
			assert_not_null(crest_row.get_node_or_null("OrnamentLeft"), "left flourish exists")
			assert_not_null(crest_row.get_node_or_null("OrnamentRight"), "right flourish exists")
		var title: Label = header.get_node_or_null("TitleLabel") as Label
		assert_not_null(title, "title stays a direct header child")
		if title != null:
			assert_true(title.get_theme_color("font_color").r > 0.9, "title keeps bright gold")
			assert_greater(float(title.get_theme_font_size("font_size")), 68.0, "title remains dominant")
	# Single Skirmish mode glyph badge is attached to its host and sized.
	var host_path: String = "PageMargin/Page/Body/SinglePlayerCard/SingleMargin/SingleColumn/SkirmishTopRow/SkirmishGlyphHost"
	var host: Control = menu.get_node_or_null(host_path) as Control
	assert_not_null(host, "glyph host %s exists" % host_path)
	if host != null:
		var glyph: Control = host.get_node_or_null("Glyph") as Control
		assert_not_null(glyph, "procedural glyph in %s" % host_path)
		if glyph != null:
			assert_greater(glyph.size.x, 30.0, "glyph has visible size")
			assert_greater(glyph.size.y, 30.0, "glyph has visible height")
	# Old Online Rooms card and glyph are gone; the Skirmish card carries the
	# local Skirmish CTA plus the Multiplayer option button.
	assert_null(menu.get_node_or_null("PageMargin/Page/Body/MultiplayerCard"), "old multiplayer card removed")
	assert_null(menu.get_node_or_null("%OnlineRoomsButton"), "old online rooms button removed")
	assert_eq((menu.get_node("PageMargin/Page/Body") as Node).get_child_count(), 1, "Body holds a single mode card")
	var multiplayer_button: Button = menu.get_node_or_null("%MultiplayerButton") as Button
	assert_not_null(multiplayer_button, "Multiplayer button exists in the mode card")
	if multiplayer_button != null:
		assert_eq(multiplayer_button.text, "Multiplayer")
		for state_name: String in ["normal", "hover", "pressed", "focus"]:
			assert_true(multiplayer_button.get_theme_stylebox(state_name) is StyleBoxFlat, "Multiplayer has flat %s style" % state_name)
		assert_true(multiplayer_button.is_visible_in_tree(), "Multiplayer button visible")
		assert_true(multiplayer_button.get_theme_font_size("font_size") < (menu.get_node("%SkirmishButton") as Button).get_theme_font_size("font_size"), "Multiplayer stays secondary to the gold Skirmish CTA")
	# Primary gold CTA vs slate secondary buttons.
	var skirmish: Button = menu.get_node("%SkirmishButton") as Button
	var quit_button: Button = menu.get_node("%QuitButton") as Button
	for button: Button in [skirmish, quit_button]:
		for state_name: String in ["normal", "hover", "pressed", "focus"]:
			var box: StyleBox = button.get_theme_stylebox(state_name)
			assert_true(box is StyleBoxFlat, "%s has flat %s style" % [button.name, state_name])
	var primary: StyleBoxFlat = skirmish.get_theme_stylebox("normal") as StyleBoxFlat
	var secondary: StyleBoxFlat = quit_button.get_theme_stylebox("normal") as StyleBoxFlat
	var settings_button: Button = menu.get_node("%SettingsButton") as Button
	var settings_secondary: StyleBoxFlat = settings_button.get_theme_stylebox("normal") as StyleBoxFlat
	assert_greater(primary.bg_color.r, primary.bg_color.b + 0.3, "Skirmish CTA is gold")
	assert_true(secondary.bg_color.b > secondary.bg_color.r, "Quit button is slate")
	assert_true(settings_secondary.bg_color.b >= settings_secondary.bg_color.r, "Settings button is slate")
	assert_true(primary.bg_color.get_luminance() > secondary.bg_color.get_luminance() + 0.3, "primary CTA outshines secondary")
	assert_true(primary.bg_color.get_luminance() > settings_secondary.bg_color.get_luminance() + 0.3, "primary CTA outshines Settings")
	var hover: StyleBoxFlat = skirmish.get_theme_stylebox("hover") as StyleBoxFlat
	assert_true(hover.bg_color.get_luminance() > primary.bg_color.get_luminance(), "primary hover brightens")
	assert_true(primary.shadow_size > 0, "primary CTA has a soft glow shadow")
	var quit_hover: StyleBoxFlat = quit_button.get_theme_stylebox("hover") as StyleBoxFlat
	assert_true(quit_hover.bg_color.r > quit_hover.bg_color.b, "Quit hover warns in warm crimson")
	assert_true(quit_button.get_theme_font_size("font_size") < skirmish.get_theme_font_size("font_size"), "Quit stays quiet next to the CTA")
	# Clean layout: permanent controls grid removed; compact Settings + footer hint.
	assert_null(menu.get_node_or_null("PageMargin/Page/FooterPanel/FooterMargin/FooterColumn/ControlsGrid"), "controls grid removed from main menu")
	assert_not_null(settings_button)
	for state_name: String in ["normal", "hover", "pressed", "focus"]:
		assert_true(settings_button.get_theme_stylebox(state_name) is StyleBoxFlat, "Settings has flat %s style" % state_name)
	var settings_normal: StyleBoxFlat = settings_button.get_theme_stylebox("normal") as StyleBoxFlat
	if settings_normal != null:
		assert_true(settings_normal.bg_color.b >= settings_normal.bg_color.r, "Settings button stays slate")
	var footer_hint: Label = menu.get_node_or_null("%FooterHintLabel") as Label
	assert_not_null(footer_hint, "compact footer hint exists")
	if footer_hint != null:
		assert_eq(footer_hint.get_theme_font_size("font_size"), 13, "footer hint is compact")
		assert_eq(footer_hint.horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER)
	var overlay: SettingsOverlay = menu.get_settings_overlay()
	assert_not_null(overlay, "settings overlay attached to menu")
	if overlay != null:
		var root_control: Control = overlay.get_overlay_root()
		assert_eq(root_control.mouse_filter, Control.MOUSE_FILTER_STOP, "overlay root blocks clicks")
		assert_not_null(overlay.get_node_or_null("Root/Center/PanelBorder/BorderMargin/Panel"), "double-bordered panel exists")
	# The single hero card keeps a strong brass border, lift and soft corners.
	var single: PanelContainer = menu.get_node("PageMargin/Page/Body/SinglePlayerCard") as PanelContainer
	var single_box: StyleBoxFlat = single.get_theme_stylebox("panel") as StyleBoxFlat
	assert_not_null(single_box, "single card style")
	if single_box != null:
		assert_true(single_box.border_color.a >= 0.6, "hero card has a clear brass border")
		assert_true(single_box.border_color.r > single_box.border_color.b, "hero card border is warm brass")
		assert_greater(single_box.shadow_size, 12.0, "hero card lifts above the valley backdrop")
		assert_true(single_box.corner_radius_top_left >= 10, "hero card is softly rounded")
	# Mode badge label sits in a warm gold pill on the card's top row.
	var badge_panel: PanelContainer = menu.get_node_or_null("PageMargin/Page/Body/SinglePlayerCard/SingleMargin/SingleColumn/SkirmishTopRow/SkirmishBadge") as PanelContainer
	assert_not_null(badge_panel, "mode badge exists")
	if badge_panel != null:
		var badge_box: StyleBoxFlat = badge_panel.get_theme_stylebox("panel") as StyleBoxFlat
		assert_not_null(badge_box, "mode badge style")
		if badge_box != null:
			assert_true(badge_box.border_color.r > badge_box.border_color.b, "badge pill uses the gold accent")
			assert_true(badge_box.corner_radius_top_left >= 4, "badge pill is rounded")


func test_menu_design_canvas_fits_common_window_sizes() -> void:
	var menu: MainMenu = await _spawn_menu()
	if menu == null:
		return
	var canvas: Control = menu.get_node_or_null("PageMargin") as Control
	assert_not_null(canvas, "design canvas exists")
	if canvas != null:
		assert_almost_eq(canvas.scale.x, 1.0, 0.001, "design canvas is 1:1 at 1600x900")
		assert_almost_eq(canvas.scale.y, 1.0, 0.001, "design canvas scale y is 1:1")
		var page_rect: Rect2 = canvas.get_global_rect()
		assert_true(Rect2(0.0, 0.0, 1600.0, 900.0).grow(0.6).encloses(page_rect), "design canvas fills 1600x900: %s" % str(page_rect))
	var hd: Dictionary = MainMenu.compute_canvas_fit(Vector2(1280.0, 720.0))
	assert_almost_eq(float(hd.scale), 0.8, 0.0001, "1280x720 fits at 0.8x")
	assert_true((hd.origin as Vector2).is_equal_approx(Vector2.ZERO), "16:9 window needs no letterbox")
	var design: Dictionary = MainMenu.compute_canvas_fit(Vector2(1600.0, 900.0))
	assert_almost_eq(float(design.scale), 1.0, 0.0001, "native design resolution is 1.0x")
	var tall: Dictionary = MainMenu.compute_canvas_fit(Vector2(1600.0, 1000.0))
	assert_almost_eq(float(tall.scale), 1.0, 0.0001, "extra height keeps width fit")
	assert_almost_eq((tall.origin as Vector2).y, 50.0, 0.001, "letterboxed vertically and centred")
	var ultrawide: Dictionary = MainMenu.compute_canvas_fit(Vector2(2400.0, 900.0))
	assert_almost_eq(float(ultrawide.scale), 1.0, 0.0001, "extra width keeps height fit")
	assert_almost_eq((ultrawide.origin as Vector2).x, 400.0, 0.001, "letterboxed horizontally and centred")
	var small: Dictionary = MainMenu.compute_canvas_fit(Vector2(1200.0, 900.0))
	assert_almost_eq(float(small.scale), 0.75, 0.0001, "narrow window scales by width")
	assert_almost_eq((small.origin as Vector2).y, 112.5, 0.001, "narrow window centred vertically")


func test_duel_hud_panels_portraits_bars_and_chips_are_styled() -> void:
	var hud: MatchHud = await _spawn_hud()
	if hud == null:
		return
	# Title card: gold left accent, warm title, rule under the subtitle.
	var title_card: PanelContainer = hud.get_node("Root/TitleCard") as PanelContainer
	var title_box: StyleBoxFlat = title_card.get_theme_stylebox("panel") as StyleBoxFlat
	assert_not_null(title_box, "title card style")
	if title_box != null:
		assert_greater(float(title_box.border_width_left), 2.0, "title card has a brass accent edge")
		assert_true(title_box.border_color.r > title_box.border_color.b, "title card border is warm brass")
	var title_label: Label = hud.get_node("Root/TitleCard/TitleMargin/TitleColumn/GameTitleLabel") as Label
	assert_not_null(title_label, "title label path preserved")
	if title_label != null:
		assert_greater(float(title_label.get_theme_font_size("font_size")), 17.0, "title is more prominent")
		assert_gt_color(title_label.get_theme_color("font_color"), 0.85, "title is warm gold")
	assert_not_null(hud.get_node_or_null("Root/TitleCard/TitleMargin/TitleColumn/TitleRule"), "title rule exists")
	# Hero status panels: portrait badge + segmented bar overlay inside the fixed 360x128 frame.
	var enemy_panel: HeroStatusPanel = hud.get_node("%EnemyPanel") as HeroStatusPanel
	var hero_panel: HeroStatusPanel = hud.get_node("%HeroPanel") as HeroStatusPanel
	for panel: HeroStatusPanel in [enemy_panel, hero_panel]:
		assert_almost_eq(panel.custom_minimum_size.x, 360.0, 0.01, "%s keeps min width" % panel.name)
		assert_almost_eq(panel.custom_minimum_size.y, 128.0, 0.01, "%s keeps min height" % panel.name)
		var portrait: Control = panel.get_node_or_null("Layout/ContentMargin/Column/HeaderRow/PortraitBadge") as Control
		assert_not_null(portrait, "%s has a portrait badge" % panel.name)
		if portrait != null:
			assert_greater(portrait.size.x, 30.0, "%s portrait has visible width" % panel.name)
		var overlay: Control = panel.get_node_or_null("Layout/ContentMargin/Column/HealthBar/BarOverlay") as Control
		assert_not_null(overlay, "%s health bar carries sheen/ticks overlay" % panel.name)
		if overlay != null:
			assert_eq(overlay.mouse_filter, Control.MOUSE_FILTER_IGNORE, "bar overlay ignores mouse")
			assert_almost_eq(overlay.size.x, panel.get_node("Layout/ContentMargin/Column/HealthBar").size.x, 1.5, "overlay spans the bar")
		assert_not_null(panel.get_node_or_null("Layout/ContentMargin/Column/TeamLabel"), "team label path preserved")
	# Enemy stays crimson, hero stays blue after restyle.
	assert_eq(enemy_panel.get_team_accent_color(), Color(0.78, 0.24, 0.2, 1.0), "enemy accent unchanged")
	assert_eq(hero_panel.get_team_accent_color(), Color(0.294, 0.565, 0.902, 1.0), "hero accent unchanged")
	var knight: HeroEntity = await _spawn_knight(1)
	if knight == null:
		return
	var state: HeroState = knight.get_hero_state()
	hud.show_hero(knight)
	hud.show_enemy(knight)
	await _wait_frames(2)
	assert_true(hero_panel.visible and enemy_panel.visible, "both panels bound and visible")
	var state_label: Label = hero_panel.get_node("Layout/ContentMargin/Column/HeaderRow/HealthStateLabel") as Label
	assert_eq(state_label.text, "ALIVE", "alive state shows pill text")
	var alive_style: StyleBox = state_label.get_theme_stylebox("normal")
	assert_true(alive_style is StyleBoxFlat, "alive state uses a pill stylebox")
	state.apply_damage(60.0)
	await _wait_frames(1)
	assert_eq(state_label.text, "ALIVE", "wounded hero still alive")
	state.apply_damage(1000.0)
	await _wait_frames(1)
	assert_eq(state_label.text, "FALLEN", "dead hero shows fallen pill")
	var fallen_style: StyleBox = state_label.get_theme_stylebox("normal")
	assert_true(fallen_style is StyleBoxFlat, "fallen state uses a pill stylebox")
	if alive_style is StyleBoxFlat and fallen_style is StyleBoxFlat:
		assert_true((alive_style as StyleBoxFlat).border_color != (fallen_style as StyleBoxFlat).border_color, "pill recolors on death")
		assert_true((fallen_style as StyleBoxFlat).border_color.r > (fallen_style as StyleBoxFlat).border_color.g, "fallen pill is crimson toned")
	var portrait_after: Control = hero_panel.get_node("Layout/ContentMargin/Column/HeaderRow/PortraitBadge") as Control
	assert_less_equal(portrait_after.modulate.a, 0.8, "fallen portrait dims")
	# Controls card: keycap chips in a two-column grid, Enter action label path intact.
	var grid: GridContainer = hud.get_node("Root/ControlsCard/ControlsMargin/ControlsColumn/ControlsGrid") as GridContainer
	assert_eq(grid.columns, 2, "controls grid keeps two columns")
	assert_not_null(grid.get_node_or_null("ActionDuelAgainLabel"), "Enter action label stays a direct grid child")
	var chip: PanelContainer = grid.get_node_or_null("KeyPanChip") as PanelContainer
	assert_not_null(chip, "Pan key is wrapped in a keycap chip")
	if chip != null:
		var chip_box: StyleBoxFlat = chip.get_theme_stylebox("panel") as StyleBoxFlat
		assert_not_null(chip_box, "controls keycap style present")
		if chip_box != null:
			assert_eq(chip_box.border_width_bottom, 2, "controls keycap has beveled base")
		assert_not_null(chip.get_node_or_null("KeyPanLabel"), "original key label node name kept")
	var labels: Array[String] = []
	_collect_labels(grid, labels)
	assert_eq(labels.size(), 18, "controls grid still exposes 18 labels")
	# Hint card and result overlay refinements.
	var hint_panel: PanelContainer = hud.get_node("%HintPanel") as PanelContainer
	var hint_box: StyleBoxFlat = hint_panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_not_null(hint_box, "hint panel style")
	if hint_box != null:
		assert_eq(hint_box.corner_radius_top_right, 8, "hint card softened corners")
	var hint_title: Label = hint_panel.get_node_or_null("HintLayout/HintMargin/HintColumn/HintTitleLabel") as Label
	assert_not_null(hint_title, "hint title path preserved")
	if hint_title != null:
		assert_true(hint_title.get_theme_color("font_color").r > hint_title.get_theme_color("font_color").b, "hint title warm gold")
	hud.show_match_result(true, "VICTORY", "The Vanguard has fallen.")
	await _wait_frames(1)
	var result_panel: PanelContainer = hud.get_node("%ResultPanel") as PanelContainer
	var result_box: StyleBoxFlat = result_panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_not_null(result_box, "result panel style")
	if result_box != null:
		assert_true(result_box.corner_radius_top_left >= 10, "result panel softly rounded")
		assert_greater(result_box.shadow_size, 12.0, "result panel lifted with shadow")
	assert_not_null(hud.get_node_or_null("Root/ResultOverlay/ResultCenter/ResultPanel/ResultMargin/ResultColumn/ResultTopRule"), "result top rule exists")
	var result_title: Label = hud.get_node("%ResultTitleLabel") as Label
	assert_true(result_title.get_theme_color("font_color").g > result_title.get_theme_color("font_color").b + 0.2, "victory title stays gold-green")


func assert_gt_color(color: Color, threshold: float, message: String) -> void:
	assert_true(color.r > threshold and color.g > threshold, message)
