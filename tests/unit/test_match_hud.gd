extends "res://tests/framework/test_case.gd"
## Headless checks for MatchHud and HeroStatusPanel (duel HUD additions).
##
## Covers the existing hint/hero/feedback contract used by the match scene plus
## the enemy card, team styling, result overlay input blocking and 1600x900
## layout non-overlap.

const HUD_SCENE_PATH: String = "res://scenes/ui/match_hud.tscn"
const KNIGHT_SCENE_PATH: String = "res://scenes/entities/heroes/knight.tscn"
const WINDOW_SIZE := Vector2i(1600, 900)
const VIEWPORT_RECT := Rect2(0.0, 0.0, 1600.0, 900.0)
const PLAY_CENTER := Vector2(800.0, 450.0)
const ENEMY_ACCENT := Color(0.78, 0.24, 0.2, 1.0)
const ENEMY_SUBTITLE := "ENEMY  ·  TEAM RED"

var _probe: MouseProbe = null


class MouseProbe extends Node:
	var clicks: int = 0
	var wheels: int = 0

	func reset() -> void:
		clicks = 0
		wheels = 0

	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mouse_event: InputEventMouseButton = event
			if mouse_event.button_index in [
				MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN,
				MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT,
			]:
				wheels += 1
			else:
				clicks += 1


func before_each() -> void:
	_probe = null


func _ensure_window_size() -> void:
	var window: Window = get_scene_tree().root
	if window.size != WINDOW_SIZE:
		window.size = WINDOW_SIZE
		await get_scene_tree().process_frame
		await get_scene_tree().process_frame


func _spawn_hud() -> MatchHud:
	await _ensure_window_size()
	var packed: PackedScene = load(HUD_SCENE_PATH) as PackedScene
	assert_not_null(packed, "match_hud.tscn must load")
	if packed == null:
		return null
	var hud: MatchHud = packed.instantiate() as MatchHud
	assert_not_null(hud, "match_hud.tscn root must be a MatchHud")
	if hud == null:
		return null
	add_root_node(hud)
	await _wait_frames(2)
	return hud


func _spawn_knight(owner_peer_id: int = 1) -> HeroEntity:
	var packed: PackedScene = load(KNIGHT_SCENE_PATH) as PackedScene
	assert_not_null(packed, "knight.tscn must load")
	if packed == null:
		return null
	var hero: HeroEntity = packed.instantiate() as HeroEntity
	hero.owner_peer_id = owner_peer_id
	add_root_node(hero)
	await _wait_frames(1)
	return hero


func _ensure_probe() -> MouseProbe:
	if _probe == null or not is_instance_valid(_probe):
		_probe = MouseProbe.new()
		add_root_node(_probe)
	await _wait_frames(1)
	return _probe


func _wait_frames(count: int) -> void:
	var tree: SceneTree = get_scene_tree()
	for _index: int in range(maxi(count, 1)):
		await tree.process_frame


func _button_event(position: Vector2, button: MouseButton, pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = position
	event.global_position = position
	if pressed and button == MOUSE_BUTTON_LEFT:
		event.button_mask = MOUSE_BUTTON_MASK_LEFT
	elif pressed and button == MOUSE_BUTTON_RIGHT:
		event.button_mask = MOUSE_BUTTON_MASK_RIGHT
	return event


func _click(position: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var tree: SceneTree = get_scene_tree()
	tree.root.push_input(_button_event(position, button, true))
	tree.root.push_input(_button_event(position, button, false))
	await tree.process_frame


func _wheel(position: Vector2, button: MouseButton = MOUSE_BUTTON_WHEEL_UP) -> void:
	var tree: SceneTree = get_scene_tree()
	tree.root.push_input(_button_event(position, button, true))
	await tree.process_frame


func _rects_overlap(a: Rect2, b: Rect2) -> bool:
	return a.intersects(b)


func _approx(a: float, b: float, tolerance: float = 0.6) -> bool:
	return absf(a - b) <= tolerance


func _find_descendant_label_texts(node: Node, out: Array[String]) -> void:
	for child: Node in node.get_children():
		if child is Label:
			out.append((child as Label).text)
		_find_descendant_label_texts(child, out)


func test_enemy_panel_binds_updates_health_and_stays_visible_through_death() -> void:
	var hud: MatchHud = await _spawn_hud()
	if hud == null:
		return
	var enemy: HeroEntity = await _spawn_knight(2)
	var enemy_state: HeroState = enemy.get_hero_state()
	var panel: HeroStatusPanel = hud.get_enemy_panel()
	assert_not_null(panel, "get_enemy_panel must return the enemy card")
	assert_true(panel == hud.get_node_or_null("%EnemyPanel"), "get_enemy_panel must be the %EnemyPanel node")
	if panel == null:
		return

	# Persistent duel card: visible in normal play and styled as the enemy.
	assert_true(panel.visible, "enemy card must be visible in normal play")
	assert_eq(panel.get_subtitle_text(), ENEMY_SUBTITLE, "enemy subtitle")
	assert_eq(panel.mouse_filter, Control.MOUSE_FILTER_STOP, "enemy card consumes mouse input")

	hud.show_enemy(enemy)
	await _wait_frames(1)
	assert_true(panel.visible, "show_enemy keeps the card visible")
	assert_true(panel.get_bound_state() == enemy_state, "enemy card bound to enemy HeroState")
	assert_eq(panel.get_displayed_hero_name(), "Knight", "enemy display name from definition")
	assert_eq(panel.get_health_text(), "520 / 520", "enemy starts at full health")
	assert_almost_eq(panel.get_health_bar_value(), 520.0)
	assert_almost_eq(panel.get_health_bar_max(), 520.0)

	enemy_state.apply_damage(30.0)
	await _wait_frames(1)
	assert_true(panel.visible, "enemy card stays visible while wounded")
	assert_eq(panel.get_health_text(), "490 / 520", "health_changed updates enemy card")
	assert_almost_eq(panel.get_health_bar_value(), 490.0)
	assert_almost_eq(enemy_state.get_current_health(), 490.0, 0.001, "HUD must not mutate enemy state")

	enemy_state.apply_damage(600.0)
	await _wait_frames(1)
	assert_false(enemy_state.is_alive(), "enemy state is dead")
	assert_true(panel.visible, "enemy card remains visible when the enemy dies")
	assert_eq(panel.get_health_text(), "Fallen", "dead enemy shows Fallen")
	assert_almost_eq(panel.get_health_bar_value(), 0.0, 0.001, "dead enemy bar at 0")
	assert_almost_eq(panel.get_health_bar_max(), 520.0, 0.001, "dead enemy bar keeps max")
	var hint_panel: Control = hud.get_node_or_null("%HintPanel") as Control
	assert_true(hint_panel != null and hint_panel.visible, "enemy death must not affect the player hint state")

	# Rebinding to another enemy disconnects the old state safely.
	var other_enemy: HeroEntity = await _spawn_knight(2)
	var other_state: HeroState = other_enemy.get_hero_state()
	hud.show_enemy(other_enemy)
	await _wait_frames(1)
	assert_eq(panel.get_health_text(), "520 / 520", "rebinding shows the new enemy at full health")
	enemy_state.apply_damage(10.0)
	await _wait_frames(1)
	assert_eq(panel.get_health_text(), "520 / 520", "damage to the old enemy no longer changes the card")

	hud.clear_enemy()
	await _wait_frames(1)
	assert_false(panel.visible, "clear_enemy hides the enemy card")
	assert_null(panel.get_bound_state(), "clear_enemy unbinds the enemy state")
	assert_eq(panel.get_health_text(), "-- / --", "unbound enemy card shows idle readout")
	other_state.apply_damage(20.0)
	await _wait_frames(1)
	assert_false(panel.visible, "damage after clear_enemy leaves the card hidden")
	assert_eq(panel.get_health_text(), "-- / --", "damage after clear_enemy is ignored")

	hud.show_enemy(other_enemy)
	await _wait_frames(1)
	assert_true(panel.visible, "show_enemy after clear_enemy shows the card again")
	assert_eq(panel.get_health_text(), "500 / 520", "re-showing reads current enemy health")
	assert_true(hud.get_enemy_panel() == panel, "enemy panel reference is stable")

	hud.show_enemy(null)
	await _wait_frames(1)
	assert_null(panel.get_bound_state(), "show_enemy(null) safely unbinds")


func test_team_style_updates_accent_and_subtitle_before_and_after_bind() -> void:
	var knight: HeroEntity = await _spawn_knight(1)
	var state: HeroState = knight.get_hero_state()

	# Standalone widget keeps blue hero defaults.
	var panel := HeroStatusPanel.new()
	add_root_node(panel)
	await _wait_frames(1)
	var accent_rect: ColorRect = panel.get_node("Layout/TeamAccent") as ColorRect
	assert_eq(panel.get_subtitle_text(), "HERO  ·  TEAM BLUE", "default subtitle is blue hero")
	var default_subtitle_label: Label = panel.get_node("Layout/ContentMargin/Column/TeamLabel") as Label
	assert_eq(default_subtitle_label.text, "HERO  ·  TEAM BLUE", "default subtitle label text")
	assert_eq(accent_rect.color, Color(0.294, 0.565, 0.902, 1.0), "default accent is team blue")
	assert_true(panel.get_subtitle_color().b > panel.get_subtitle_color().r, "default subtitle color is blue toned")

	# set_team_style works before bind_state.
	panel.set_team_style(ENEMY_ACCENT, ENEMY_SUBTITLE)
	assert_eq(panel.get_team_accent_color(), ENEMY_ACCENT, "accent getter returns enemy crimson")
	assert_eq(panel.get_subtitle_text(), ENEMY_SUBTITLE, "subtitle getter returns enemy text")
	assert_eq(accent_rect.color, ENEMY_ACCENT, "accent ColorRect updated before bind")
	assert_eq(default_subtitle_label.text, ENEMY_SUBTITLE, "subtitle label updated before bind")
	var enemy_subtitle_color: Color = panel.get_subtitle_color()
	assert_eq(default_subtitle_label.get_theme_color("font_color"), enemy_subtitle_color, "subtitle label uses matching color")
	assert_true(enemy_subtitle_color.r > enemy_subtitle_color.g and enemy_subtitle_color.r > enemy_subtitle_color.b, "enemy subtitle color is red toned")

	panel.bind_state(state, "Knight")
	await _wait_frames(1)
	assert_eq(panel.get_subtitle_text(), ENEMY_SUBTITLE, "style survives bind_state")
	assert_eq(accent_rect.color, ENEMY_ACCENT, "accent survives bind_state")
	assert_eq(panel.get_health_text(), "520 / 520", "health still binds after styling")

	# set_team_style works after bind_state without disturbing health.
	panel.set_team_style(Color(0.294, 0.565, 0.902, 1.0), "ALLY  ·  TEAM BLUE")
	assert_eq(accent_rect.color, Color(0.294, 0.565, 0.902, 1.0), "accent updated after bind")
	assert_eq(default_subtitle_label.text, "ALLY  ·  TEAM BLUE", "subtitle updated after bind")
	assert_true(panel.get_bound_state() == state, "restyling does not unbind")
	state.apply_damage(25.0)
	await _wait_frames(1)
	assert_eq(panel.get_health_text(), "495 / 520", "restyled panel still follows health")

	# In the HUD, EnemyPanel is crimson/enemy and HeroPanel stays blue/hero.
	var hud: MatchHud = await _spawn_hud()
	if hud == null:
		return
	var enemy_panel: HeroStatusPanel = hud.get_enemy_panel()
	assert_eq(enemy_panel.get_subtitle_text(), ENEMY_SUBTITLE, "HUD enemy card subtitle")
	assert_eq(enemy_panel.get_team_accent_color(), ENEMY_ACCENT, "HUD enemy card accent")
	var enemy_accent_rect: ColorRect = enemy_panel.get_node("Layout/TeamAccent") as ColorRect
	assert_eq(enemy_accent_rect.color, ENEMY_ACCENT, "HUD enemy accent rect is crimson")
	var enemy_label: Label = enemy_panel.get_node("Layout/ContentMargin/Column/TeamLabel") as Label
	assert_eq(enemy_label.text, ENEMY_SUBTITLE, "HUD enemy subtitle label")
	assert_true(enemy_label.get_theme_color("font_color").r > enemy_label.get_theme_color("font_color").b, "HUD enemy subtitle is red toned")
	var hero_panel: HeroStatusPanel = hud.get_node("%HeroPanel") as HeroStatusPanel
	assert_eq(hero_panel.get_subtitle_text(), "HERO  ·  TEAM BLUE", "hero card keeps blue subtitle")
	assert_eq(hero_panel.get_team_accent_color(), Color(0.294, 0.565, 0.902, 1.0), "hero card keeps blue accent")


func test_result_overlay_lifecycle_and_full_screen_input_blocking() -> void:
	var hud: MatchHud = await _spawn_hud()
	if hud == null:
		return
	var probe: MouseProbe = await _ensure_probe()
	var root_control: Control = hud.get_node("Root") as Control
	var overlay: Control = hud.get_node_or_null("%ResultOverlay") as Control
	var result_panel: Control = hud.get_node_or_null("%ResultPanel") as Control
	var title_label: Label = hud.get_node_or_null("%ResultTitleLabel") as Label
	var message_label: Label = hud.get_node_or_null("%ResultMessageLabel") as Label
	var prompt_label: Label = hud.get_node_or_null("%ResultPromptLabel") as Label
	assert_not_null(overlay, "HUD must expose %ResultOverlay")
	assert_not_null(result_panel, "HUD must expose %ResultPanel")
	assert_not_null(title_label, "HUD must expose %ResultTitleLabel")
	assert_not_null(message_label, "HUD must expose %ResultMessageLabel")
	assert_not_null(prompt_label, "HUD must expose %ResultPromptLabel")
	if overlay == null or result_panel == null or title_label == null or message_label == null or prompt_label == null:
		return

	# Hidden by default; overlay is the last child of Root so it renders on top.
	assert_false(overlay.visible, "result overlay hidden by default")
	assert_false(hud.is_result_visible(), "is_result_visible false by default")
	assert_eq(hud.get_result_title(), "", "result title empty by default")
	assert_eq(hud.get_result_message(), "", "result message empty by default")
	assert_eq(prompt_label.text, "Press Enter to duel again", "result prompt text")
	assert_true(root_control.get_child(root_control.get_child_count() - 1) == overlay, "ResultOverlay must be the last child of Root")
	assert_eq(root_control.mouse_filter, Control.MOUSE_FILTER_IGNORE, "Root stays IGNORE")
	assert_eq(overlay.mouse_filter, Control.MOUSE_FILTER_STOP, "ResultOverlay is STOP when shown")
	assert_eq(result_panel.mouse_filter, Control.MOUSE_FILTER_STOP, "ResultPanel is STOP")

	# Normal play: world clicks/wheel pass through empty HUD space.
	probe.reset()
	await _click(PLAY_CENTER)
	await _wheel(PLAY_CENTER)
	assert_eq(probe.clicks, 2, "normal play: left click reaches _unhandled_input")
	assert_eq(probe.wheels, 1, "normal play: wheel reaches _unhandled_input")

	# Victory overlay.
	hud.show_match_result(true, "VICTORY", "The Vanguard has fallen. The valley is yours.")
	await _wait_frames(1)
	assert_true(overlay.visible, "show_match_result shows the overlay")
	assert_true(hud.is_result_visible(), "is_result_visible true after show")
	assert_eq(hud.get_result_title(), "VICTORY", "result title getter")
	assert_eq(hud.get_result_message(), "The Vanguard has fallen. The valley is yours.", "result message getter")
	assert_eq(title_label.text, "VICTORY", "result title label")
	assert_eq(message_label.text, "The Vanguard has fallen. The valley is yours.", "result message label")
	assert_eq(prompt_label.text, "Press Enter to duel again", "result prompt label")
	var victory_color: Color = title_label.get_theme_color("font_color")
	assert_true(victory_color.g > victory_color.b and victory_color.g > 0.6 and victory_color.r > 0.6, "victory title is gold/green: %s" % victory_color)
	assert_true(victory_color.g >= victory_color.b + 0.2, "victory title is greener than defeat tone")

	var overlay_rect: Rect2 = overlay.get_global_rect()
	var panel_rect: Rect2 = result_panel.get_global_rect()
	print("result overlay rect: ", overlay_rect, " panel rect: ", panel_rect)
	assert_true(_approx(overlay_rect.position.x, 0.0) and _approx(overlay_rect.position.y, 0.0), "overlay starts at screen origin")
	assert_true(_approx(overlay_rect.size.x, 1600.0) and _approx(overlay_rect.size.y, 900.0), "overlay covers the full 1600x900 screen")
	assert_true(_approx(panel_rect.get_center().x, 800.0, 1.5) and _approx(panel_rect.get_center().y, 450.0, 1.5), "result panel centered on screen")
	assert_true(panel_rect.size.x >= 520.0 and panel_rect.size.x <= 640.0, "result panel compact width: %s" % panel_rect.size)
	assert_true(panel_rect.size.y < 500.0, "result panel does not cover the play area: %s" % panel_rect.size)
	assert_true(VIEWPORT_RECT.encloses(panel_rect), "result panel within viewport")

	# While visible, clicks and wheel anywhere on screen are consumed.
	probe.reset()
	var blocked_points: Array[Vector2] = [
		PLAY_CENTER, Vector2(40.0, 40.0), Vector2(60.0, 840.0),
		Vector2(1560.0, 860.0), Vector2(800.0, 40.0), Vector2(1400.0, 80.0),
	]
	for point: Vector2 in blocked_points:
		await _click(point, MOUSE_BUTTON_LEFT)
		await _click(point, MOUSE_BUTTON_RIGHT)
		await _wheel(point, MOUSE_BUTTON_WHEEL_UP)
		await _wheel(point, MOUSE_BUTTON_WHEEL_DOWN)
	assert_eq(probe.clicks, 0, "overlay consumes left/right clicks across the whole screen")
	assert_eq(probe.wheels, 0, "overlay consumes mouse wheel across the whole screen")

	# Defeat restyle: crimson title.
	hud.show_match_result(false, "DEFEAT", "The Knight has fallen. The Vanguard holds the valley.")
	await _wait_frames(1)
	assert_true(overlay.visible, "defeat overlay visible")
	assert_eq(title_label.text, "DEFEAT", "defeat title label")
	assert_eq(hud.get_result_title(), "DEFEAT", "defeat title getter")
	assert_eq(message_label.text, "The Knight has fallen. The Vanguard holds the valley.", "defeat message label")
	var defeat_color: Color = title_label.get_theme_color("font_color")
	assert_true(defeat_color.r > defeat_color.g and defeat_color.r > defeat_color.b, "defeat title is crimson: %s" % defeat_color)
	assert_true(defeat_color != victory_color, "defeat title color differs from victory")

	# Hiding restores pass-through immediately while cards still consume input.
	hud.hide_match_result()
	await _wait_frames(1)
	assert_false(overlay.visible, "hide_match_result hides the overlay")
	assert_false(hud.is_result_visible(), "is_result_visible false after hide")
	probe.reset()
	await _click(PLAY_CENTER)
	await _wheel(PLAY_CENTER)
	assert_eq(probe.clicks, 2, "after hiding, left click reaches _unhandled_input again")
	assert_eq(probe.wheels, 1, "after hiding, wheel reaches _unhandled_input again")
	probe.reset()
	var hint_panel: Control = hud.get_node("%HintPanel") as Control
	var enemy_panel: Control = hud.get_node("%EnemyPanel") as Control
	await _click(hint_panel.get_global_rect().get_center())
	await _wheel(enemy_panel.get_global_rect().get_center())
	assert_eq(probe.clicks, 0, "hint card still consumes clicks after overlay hides")
	assert_eq(probe.wheels, 0, "enemy card still consumes wheel after overlay hides")

	# show_match_result before _ready is cached and applied once added to the tree.
	var packed: PackedScene = load(HUD_SCENE_PATH) as PackedScene
	var pending_hud: MatchHud = packed.instantiate() as MatchHud
	pending_hud.show_match_result(true, "VICTORY", "Pre-ready result.")
	assert_true(pending_hud.is_result_visible(), "pre-ready show_match_result records result state")
	assert_eq(pending_hud.get_result_title(), "VICTORY", "pre-ready title getter")
	assert_eq(pending_hud.get_result_message(), "Pre-ready result.", "pre-ready message getter")
	add_root_node(pending_hud)
	await _wait_frames(2)
	var pending_overlay: Control = pending_hud.get_node("%ResultOverlay") as Control
	var pending_title: Label = pending_hud.get_node("%ResultTitleLabel") as Label
	var pending_message: Label = pending_hud.get_node("%ResultMessageLabel") as Label
	assert_true(pending_overlay.visible, "pre-ready result overlay is visible after _ready")
	assert_eq(pending_title.text, "VICTORY", "pre-ready title applied after _ready")
	assert_eq(pending_message.text, "Pre-ready result.", "pre-ready message applied after _ready")
	pending_hud.hide_match_result()
	await _wait_frames(1)
	assert_false(pending_overlay.visible, "pre-ready result can be hidden after _ready")


func test_hint_hero_and_feedback_contract_still_works() -> void:
	var hud: MatchHud = await _spawn_hud()
	if hud == null:
		return
	var probe: MouseProbe = await _ensure_probe()
	var hint_panel: Control = hud.get_node("%HintPanel") as Control
	var hero_panel: HeroStatusPanel = hud.get_node("%HeroPanel") as HeroStatusPanel
	var hint_body: Label = hint_panel.get_node("HintLayout/HintMargin/HintColumn/HintBodyLabel") as Label
	var title_label: Label = hud.get_node("Root/TitleCard/TitleMargin/TitleColumn/GameTitleLabel") as Label
	assert_eq(title_label.text, "BANNERFALL", "HUD title")
	assert_true(hint_panel.visible and not hero_panel.visible, "no-selection hint shown initially")
	assert_true(hint_body.text.contains("Left-click your Knight to select"), "hint mentions selecting the Knight")
	assert_true(hint_body.text.contains("Right-click the ground to move"), "hint mentions moving on the ground")
	assert_true(hint_body.text.contains("Right-click the enemy hero to attack"), "hint mentions attacking the enemy hero")
	assert_true(hint_body.text.begins_with("Left-click your Knight to select. Right-click the ground to move."), "hint keeps the original wording prefix")

	var knight: HeroEntity = await _spawn_knight(1)
	var state: HeroState = knight.get_hero_state()
	hud.show_hero(knight)
	await _wait_frames(1)
	assert_true(hero_panel.visible and not hint_panel.visible, "show_hero swaps hint for hero card")
	assert_eq(hero_panel.get_displayed_hero_name(), "Knight", "hero display name")
	assert_eq(hero_panel.get_health_text(), "520 / 520", "hero full HP string")
	assert_almost_eq(hero_panel.get_health_bar_value(), 520.0)
	state.apply_damage(25.0)
	await _wait_frames(1)
	assert_eq(hero_panel.get_health_text(), "495 / 520", "hero health follows authoritative damage")
	assert_almost_eq(hero_panel.get_health_bar_value(), 495.0)

	# Hero card consumes clicks/wheel; open space passes through.
	probe.reset()
	await _click(hero_panel.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	await _wheel(hero_panel.get_global_rect().get_center())
	assert_eq(probe.clicks, 0, "hero card consumes right click")
	assert_eq(probe.wheels, 0, "hero card consumes wheel")
	await _click(PLAY_CENTER)
	assert_eq(probe.clicks, 2, "empty HUD area passes clicks through to _unhandled_input")

	hud.clear_hero()
	await _wait_frames(1)
	assert_true(hint_panel.visible and not hero_panel.visible, "clear_hero restores hint")
	assert_null(hero_panel.get_bound_state(), "clear_hero unbinds hero state")
	assert_eq(hero_panel.get_health_text(), "-- / --", "unbound hero card idle readout")

	# Feedback toast contract.
	var toast: PanelContainer = hud.get_node("%FeedbackToast") as PanelContainer
	var feedback_label: Label = hud.get_node("%FeedbackLabel") as Label
	assert_false(toast.visible, "toast hidden initially")
	hud.show_feedback("Knight is moving.", false)
	await _wait_frames(1)
	assert_true(toast.visible and hud.is_feedback_visible(), "normal feedback visible")
	assert_eq(feedback_label.text, "Knight is moving.", "feedback text")
	assert_true(hud.get_feedback_text().contains("moving"), "feedback getter text")
	var normal_color: Color = feedback_label.get_theme_color("font_color")
	assert_true(normal_color.r > normal_color.b and normal_color.g > normal_color.b, "normal feedback gold/green toned")
	hud.show_feedback("Move order rejected: outside the valley.", true)
	await _wait_frames(1)
	var error_color: Color = feedback_label.get_theme_color("font_color")
	assert_true(error_color.r > error_color.g and error_color.r > error_color.b, "error feedback red toned")
	assert_true(error_color != normal_color, "error feedback differs from normal")
	probe.reset()
	var toast_center: Vector2 = toast.get_global_rect().get_center()
	await _click(toast_center)
	await _wheel(toast_center)
	assert_eq(probe.clicks, 0, "visible toast consumes clicks")
	assert_eq(probe.wheels, 0, "visible toast consumes wheel")
	await get_scene_tree().create_timer(2.7).timeout
	await _wait_frames(1)
	assert_false(toast.visible, "toast auto-clears after ~2.5s")
	assert_eq(hud.get_feedback_text(), "", "feedback text cleared after timeout")
	hud.show_feedback("", false)
	await _wait_frames(1)
	assert_false(toast.visible, "empty feedback keeps toast hidden")


func test_enter_action_label_customization_and_default_restore() -> void:
	var hud: MatchHud = await _spawn_hud()
	if hud == null:
		return
	var label: Label = hud.get_node("Root/ControlsCard/ControlsMargin/ControlsColumn/ControlsGrid/ActionDuelAgainLabel") as Label
	assert_eq(label.text, "Duel again (after match)", "default Enter action hint")
	hud.set_enter_action_label("Return to menu (after match)")
	assert_eq(label.text, "Return to menu (after match)", "custom network Enter hint")
	hud.set_enter_action_label("   ")
	assert_eq(label.text, "Duel again (after match)", "blank input restores default hint")


func test_layout_geometry_controls_and_non_overlap_at_1600x900() -> void:
	var hud: MatchHud = await _spawn_hud()
	if hud == null:
		return
	var knight: HeroEntity = await _spawn_knight(1)
	var root_control: Control = hud.get_node("Root") as Control
	var title_card: Control = hud.get_node("Root/TitleCard") as Control
	var controls_card: Control = hud.get_node("Root/ControlsCard") as Control
	var enemy_panel: Control = hud.get_node("%EnemyPanel") as Control
	var hint_panel: Control = hud.get_node("%HintPanel") as Control
	var hero_panel: Control = hud.get_node("%HeroPanel") as Control
	var toast: Control = hud.get_node("%FeedbackToast") as Control
	var dock: Control = hud.get_node("Root/BottomLeftDock") as Control
	await _wait_frames(1)

	var title_rect: Rect2 = title_card.get_global_rect()
	var controls_rect: Rect2 = controls_card.get_global_rect()
	var enemy_rect: Rect2 = enemy_panel.get_global_rect()
	var hint_rect: Rect2 = hint_panel.get_global_rect()
	var dock_rect: Rect2 = dock.get_global_rect()
	print("layout title=", title_rect, " enemy=", enemy_rect, " controls=", controls_rect, " hint=", hint_rect, " dock=", dock_rect)

	var root_rect: Rect2 = root_control.get_global_rect()
	assert_true(_approx(root_rect.size.x, 1600.0, 1.0) and _approx(root_rect.size.y, 900.0, 1.0), "Root covers 1600x900, got %s" % root_rect)
	assert_true(_approx(enemy_rect.position.x, 1220.0) and _approx(enemy_rect.position.y, 20.0), "EnemyPanel at (1220,20), got %s" % enemy_rect)
	assert_true(_approx(enemy_rect.size.x, 360.0) and _approx(enemy_rect.size.y, 128.0), "EnemyPanel ~360x128, got %s" % enemy_rect.size)
	assert_true(VIEWPORT_RECT.encloses(enemy_rect), "EnemyPanel inside viewport")
	assert_true(VIEWPORT_RECT.encloses(controls_rect), "ControlsCard inside viewport, got %s" % controls_rect)
	assert_true(VIEWPORT_RECT.encloses(title_rect), "TitleCard inside viewport")
	assert_true(VIEWPORT_RECT.encloses(hint_rect), "HintPanel inside viewport")
	assert_true(_approx(title_rect.position.x, 20.0) and _approx(title_rect.position.y, 20.0), "TitleCard at top-left (20,20)")
	assert_true(_approx(controls_rect.end.x, 1580.0) and _approx(controls_rect.end.y, 880.0), "ControlsCard ends at bottom-right (1580,880), got %s" % controls_rect)
	assert_true(_approx(hint_rect.position.x, 20.0) and _approx(hint_rect.end.y, 880.0), "HintPanel bottom-left (20, bottom 880)")

	assert_false(_rects_overlap(enemy_rect, title_rect), "EnemyPanel must not overlap TitleCard")
	assert_false(_rects_overlap(enemy_rect, controls_rect), "EnemyPanel must not overlap ControlsCard")
	assert_false(_rects_overlap(enemy_rect, hint_rect), "EnemyPanel must not overlap HintPanel")
	assert_false(_rects_overlap(enemy_rect, dock_rect), "EnemyPanel must not overlap BottomLeftDock")
	assert_false(_rects_overlap(controls_rect, title_rect), "ControlsCard must not overlap TitleCard")
	assert_false(_rects_overlap(controls_rect, hint_rect), "ControlsCard must not overlap HintPanel")
	assert_false(_rects_overlap(controls_rect, dock_rect), "ControlsCard must not overlap BottomLeftDock")
	assert_false(_rects_overlap(title_rect, hint_rect), "TitleCard must not overlap HintPanel")

	# Feedback toast (top-center) must clear the enemy card while shown.
	hud.show_feedback("Hero ready.", false)
	await _wait_frames(1)
	var toast_rect: Rect2 = toast.get_global_rect()
	assert_true(VIEWPORT_RECT.encloses(toast_rect), "FeedbackToast inside viewport")
	assert_false(_rects_overlap(toast_rect, enemy_rect), "FeedbackToast must not overlap EnemyPanel, toast=%s enemy=%s" % [toast_rect, enemy_rect])
	assert_false(_rects_overlap(toast_rect, title_rect), "FeedbackToast must not overlap TitleCard")
	hud.show_feedback("", false)
	await _wait_frames(1)

	# Selected hero card must also clear EnemyPanel and ControlsCard.
	hud.show_hero(knight)
	await _wait_frames(1)
	var hero_rect: Rect2 = hero_panel.get_global_rect()
	assert_true(_approx(hero_rect.size.x, 360.0) and _approx(hero_rect.size.y, 128.0), "HeroPanel ~360x128, got %s" % hero_rect.size)
	assert_false(_rects_overlap(hero_rect, enemy_rect), "EnemyPanel must not overlap HeroPanel")
	assert_false(_rects_overlap(hero_rect, controls_rect), "ControlsCard must not overlap HeroPanel")
	hud.clear_hero()
	await _wait_frames(1)

	assert_eq(root_control.mouse_filter, Control.MOUSE_FILTER_IGNORE, "Root stays IGNORE")
	for card: Control in [title_card, controls_card, enemy_panel, hint_panel, hero_panel, toast]:
		assert_eq(card.mouse_filter, Control.MOUSE_FILTER_STOP, "%s uses STOP" % card.name)

	# Controls card lists the original rows plus the duel rows.
	var grid: GridContainer = controls_card.get_node("ControlsMargin/ControlsColumn/ControlsGrid") as GridContainer
	assert_eq(grid.columns, 2, "controls grid has 2 columns")
	var texts: Array[String] = []
	_find_descendant_label_texts(grid, texts)
	print("controls rows: ", texts)
	for expected: String in [
		"WASD / Arrows", "Pan camera", "Mouse wheel", "Zoom", "Q / E", "Rotate",
		"Middle mouse drag", "Pan", "Left click", "Select Knight",
		"Right click", "Move", "X", "Stop",
		"Right click enemy", "Attack", "Enter", "Duel again (after match)",
	]:
		assert_true(texts.has(expected), "controls card must list '%s'" % expected)
	assert_eq(texts.size(), 18, "controls grid has 9 rows (18 labels)")
