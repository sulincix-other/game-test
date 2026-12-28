extends "res://tests/framework/test_case.gd"
## Focused tests for visual-audit widget fixes: inspect overlay sparse/dense
## fit and scroll hint, focus-ring hierarchy, result meta wrapping, controller
## hint bar safe placement, guided tutorial touch/gamepad reachability and map
## select scroll affordance copy.

func _make_joy_button(button: int) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.device = 0
	event.button_index = button as JoyButton
	event.pressed = true
	return event


func test_inspect_overlay_adapts_height_and_keeps_scroll_affordance() -> void:
	var overlay := InspectOverlay.new()
	add_root_node(overlay)
	await get_scene_tree().process_frame
	var sparse_page: Dictionary = {
		"kicker": "RELIC", "title": "Sunstone", "subtitle": "Hero relic", "summary": "Short summary.",
		"sections": [{"id": "s", "title": "EFFECTS", "note": "", "rows": [{"label": "Bonus", "value": "+10% gold", "detail": "", "cost": {}}]}],
		"footer": "Esc closes",
	}
	overlay.open(sparse_page)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var viewport_size: Vector2 = overlay.get_viewport().get_visible_rect().size
	var sparse_rect: Rect2 = overlay.get_panel_rect()
	assert_true(sparse_rect.size.y < viewport_size.y - 36.0 - 1.0, "sparse page panel shrinks below full viewport height (%s)" % str(sparse_rect))
	assert_true(sparse_rect.size.y >= InspectOverlay.PANEL_MIN_HEIGHT - 1.0, "sparse panel keeps minimum readable height")
	var hint: Label = overlay.get_scroll_hint_label()
	assert_not_null(hint, "scroll hint label exists")
	assert_false(hint.visible, "sparse page hides the scroll footer hint")
	var dense_sections: Array[Dictionary] = []
	for index: int in range(10):
		var rows: Array[Dictionary] = []
		for row_index: int in range(5):
			rows.append({"label": "Row %d" % row_index, "value": "Value with a longer explanatory line for row %d of section %d." % [row_index, index], "detail": "Detail text that wraps at narrow widths and makes the page dense.", "cost": {}})
		dense_sections.append({"id": "s%d" % index, "title": "SECTION %d" % index, "note": "", "rows": rows})
	var dense_page: Dictionary = {
		"kicker": "UNIT", "title": "Dense", "subtitle": "Long page", "summary": "Summary.",
		"sections": dense_sections, "footer": "Esc closes",
	}
	overlay.open(dense_page)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var dense_rect: Rect2 = overlay.get_panel_rect()
	assert_true(dense_rect.size.y <= viewport_size.y - 36.0 + 1.0, "dense panel caps at viewport height")
	assert_true(dense_rect.size.y > sparse_rect.size.y, "dense panel is taller than sparse panel")
	assert_true(hint.visible, "overflowing page shows scroll hint")
	assert_true(hint.text.contains("Scroll") or hint.text.contains("End of page"), "scroll hint text is actionable")
	var scroll: ScrollContainer = overlay.get_scroll()
	assert_greater(scroll.get_v_scroll_bar().max_value, scroll.size.y, "dense page scrolls")
	var cards: Array[Control] = overlay.get_section_cards()
	assert_true(cards.size() > 0, "dense page builds section cards")
	for card: Control in cards:
		assert_less_equal(card.size.x, scroll.size.x + 1.0, "section card fits inside the scroll viewport")
	var bar_style: StyleBox = WarsOfZurnaTheme.get_theme().get_stylebox(&"scroll", &"VScrollBar")
	assert_not_null(bar_style, "scroll track style exists")
	if bar_style != null:
		assert_true(bar_style.content_margin_left >= 4.0 and bar_style.content_margin_right >= 4.0, "scrollbar track is thick enough to notice")
	var grabber: StyleBox = WarsOfZurnaTheme.get_theme().get_stylebox(&"grabber", &"VScrollBar")
	if grabber is StyleBoxFlat:
		assert_true((grabber as StyleBoxFlat).bg_color.a >= 0.75, "scrollbar grabber has strong contrast")
	overlay.close()
	await cleanup_root_nodes()


func test_theme_focus_ring_is_stronger_than_before() -> void:
	for styles: Dictionary in [
		WarsOfZurnaTheme.ghost_styles(), WarsOfZurnaTheme.primary_styles(),
		WarsOfZurnaTheme.toggle_styles(), WarsOfZurnaTheme.tab_styles(),
	]:
		var focus_box: StyleBoxFlat = styles.get("focus") as StyleBoxFlat
		assert_not_null(focus_box, "focus stylebox exists")
		if focus_box == null:
			continue
		assert_true(focus_box.border_width_top >= 3, "focus ring is at least 3 px")
		assert_true(focus_box.shadow_size >= 4, "focus ring carries a glow halo")
		assert_true(focus_box.draw_center, "focus ring draws a fill change")
		assert_true(focus_box.bg_color.a >= 0.12, "focus fill is visibly tinted")
	var plain: StyleBoxFlat = WarsOfZurnaTheme.outline_box(WarsOfZurnaTheme.FOCUS, 8, 2, 2.0)
	assert_true(plain.draw_center == false, "default outline_box without fill keeps transparent center")
	var ghost_focus: StyleBoxFlat = WarsOfZurnaTheme.ghost_styles().get("focus") as StyleBoxFlat
	var primary_focus: StyleBoxFlat = WarsOfZurnaTheme.primary_styles().get("focus") as StyleBoxFlat
	assert_true(ghost_focus.bg_color.a > 0.1 and primary_focus.border_width_top >= 3, "focused secondary and primary both read clearly")


func test_result_panel_meta_wraps_and_controller_hint_tracks_input() -> void:
	var result := MatchResultPanel.new()
	add_root_node(result)
	await get_scene_tree().process_frame
	result.apply_view({
		"reason_text": "Enemy Town Center destroyed after a long siege in the final age.",
		"winner_text": "Winner: The Very Long Named Northern Coalition of Wars of Zurna",
		"meta_text": "The Long Named Highlands Map · Seed 1234567890 · Aurelith Compact vs Dunescar Sultanate · Hard AI",
		"rematch_label": "Rematch", "menu_label": "Return to Menu",
		"stats": [{"key": "kills", "label": "Units defeated", "value": "12"}],
	})
	await get_scene_tree().process_frame
	var meta: Label = result.get_node("MetaLabel") as Label
	assert_eq(meta.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART, "result meta wraps on long map/nation names")
	assert_eq(meta.horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER, "result meta stays centred")
	var reason: Label = result.get_node("ReasonLabel") as Label
	assert_eq(reason.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART, "reason line wraps too")
	var hint: Label = result.get_controller_hint_label()
	assert_not_null(hint, "controller hint row exists")
	result._input(_make_joy_button(JOY_BUTTON_A))
	assert_true(hint.visible, "controller hint shows after joypad input")
	var key_event := InputEventKey.new()
	key_event.keycode = KEY_ENTER
	key_event.physical_keycode = KEY_ENTER
	key_event.pressed = true
	result._input(key_event)
	assert_false(hint.visible, "controller hint hides again after keyboard input")
	result.clear()
	await cleanup_root_nodes()


func test_controller_hint_bar_is_centered_safe_width_not_full_strip() -> void:
	ControllerHintBar.reset_device_memory()
	var root := Control.new()
	root.name = "HintHost"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_root_node(root)
	var bar: ControllerHintBar = ControllerHintBar.attach(root, ControllerHintBar.standard_hints())
	assert_not_null(bar, "hint bar attaches")
	await get_scene_tree().process_frame
	assert_false(bar.is_hint_visible(), "hidden for keyboard/mouse")
	assert_eq(bar.anchor_left, 0.5, "hint pill anchors to horizontal centre")
	assert_eq(bar.anchor_right, 0.5, "hint pill keeps fixed width anchors")
	assert_true(bar.offset_right - bar.offset_left <= 560.0, "hint bar does not span the full bottom strip")
	bar._input(_make_joy_button(JOY_BUTTON_DPAD_DOWN))
	assert_true(bar.is_hint_visible(), "visible after joypad input")
	ControllerHintBar.reset_device_memory()
	await cleanup_root_nodes()


func test_guided_tutorial_panel_grows_targets_scales_text_and_accepts_gamepad_focus() -> void:
	ControllerHintBar.reset_device_memory()
	var panel := GuidedTutorialPanel.new()
	add_root_node(panel)
	await get_scene_tree().process_frame
	panel.apply_view({
		"mode": "expanded", "kicker": "GUIDED TUTORIAL · 1 / 10", "title": "Select a Worker",
		"instruction": "Click one of your Workers in the world.", "hint": "Hint line",
		"progress_visible": true, "progress_ratio": 0.0, "progress_text": "0 / 1 selected",
	})
	await get_scene_tree().process_frame
	var hide_button: Button = panel.get_hide_button()
	var skip_button: Button = panel.get_skip_button()
	assert_not_null(hide_button, "Hide exists")
	assert_not_null(skip_button, "Skip exists")
	assert_true(hide_button.custom_minimum_size.x >= 44.0 and hide_button.custom_minimum_size.y >= 44.0, "Hide target is touch sized")
	assert_true(skip_button.custom_minimum_size.x >= 44.0 and skip_button.custom_minimum_size.y >= 44.0, "Skip target is touch sized")
	assert_eq(hide_button.focus_mode, Control.FOCUS_NONE, "keyboard/mouse play keeps Hide non-focusable")
	assert_eq(skip_button.focus_mode, Control.FOCUS_NONE, "keyboard/mouse play keeps Skip non-focusable")
	var title: Label = panel.get_title_label()
	assert_true(title.has_meta(&"base_font_size"), "tutorial labels register a base font size for live scaling")
	assert_eq(title.get_theme_font_size("font_size"), WarsOfZurnaTheme.scale_font_size(int(title.get_meta(&"base_font_size"))), "tutorial title font follows the text-size scale")
	# Joypad input enables focus and D-pad focuses Hide -> Skip.
	panel._input(_make_joy_button(JOY_BUTTON_A))
	assert_true(panel.is_gamepad_reachable(), "joypad input enables tutorial control focus")
	assert_eq(hide_button.focus_mode, Control.FOCUS_ALL, "Hide becomes focusable on gamepad")
	assert_eq(skip_button.focus_mode, Control.FOCUS_ALL, "Skip becomes focusable on gamepad")
	var dpad := InputEventJoypadButton.new()
	dpad.device = 0
	dpad.button_index = JOY_BUTTON_DPAD_DOWN
	dpad.pressed = true
	panel._input(dpad)
	assert_true(panel.is_tutorial_control_focused(), "D-pad lands focus on a tutorial control")
	assert_true(get_scene_tree().root.gui_get_focus_owner() == hide_button, "Hide receives initial tutorial focus")
	assert_true(hide_button.focus_neighbor_right != NodePath(), "Hide connects focus to Skip")
	var cancel := InputEventJoypadButton.new()
	cancel.device = 0
	cancel.button_index = JOY_BUTTON_B
	cancel.pressed = true
	panel._input(cancel)
	assert_false(panel.is_tutorial_control_focused(), "B releases tutorial focus back to gameplay")
	var key_event := InputEventKey.new()
	key_event.keycode = KEY_TAB
	key_event.physical_keycode = KEY_TAB
	key_event.pressed = true
	panel._input(key_event)
	assert_false(panel.is_gamepad_reachable(), "keyboard input returns tutorial controls to non-focusable")
	assert_eq(hide_button.focus_mode, Control.FOCUS_NONE, "Hide non-focusable again after keyboard input")
	ControllerHintBar.reset_device_memory()
	await cleanup_root_nodes()


func test_hidden_guided_tutorial_panel_releases_focus_and_does_not_capture_dpad() -> void:
	ControllerHintBar.reset_device_memory()
	var host := Control.new()
	host.name = "HiddenTutorialHost"
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_root_node(host)
	var pause_button := Button.new()
	pause_button.name = "PauseProbeButton"
	pause_button.focus_mode = Control.FOCUS_ALL
	host.add_child(pause_button)
	var panel := GuidedTutorialPanel.new()
	host.add_child(panel)
	await get_scene_tree().process_frame
	panel.apply_view({
		"mode": "expanded", "kicker": "GUIDED TUTORIAL", "title": "T", "instruction": "I",
		"hint": "", "progress_visible": false,
	})
	await get_scene_tree().process_frame
	var hide_button: Button = panel.get_hide_button()
	# SkirmishMatch hides the whole CanvasLayer under pause/result/help while
	# leaving the card's own visible flag set (e.g. completed profile).
	panel.visible = false
	pause_button.grab_focus()
	panel._input(_make_joy_button(JOY_BUTTON_A))
	var dpad := InputEventJoypadButton.new()
	dpad.device = 0
	dpad.button_index = JOY_BUTTON_DPAD_DOWN
	dpad.pressed = true
	panel._input(dpad)
	assert_true(get_scene_tree().root.gui_get_focus_owner() == pause_button, "hidden tutorial leaves external pause focus untouched")
	assert_false(panel.is_tutorial_control_focused(), "hidden tutorial reports no focus ownership")
	assert_false(hide_button.has_focus(), "hidden Hide button never grabs focus")
	# Visible tutorial still accepts D-pad focus on Hide and releases on B.
	panel.visible = true
	panel._input(dpad)
	assert_true(hide_button.has_focus(), "visible tutorial still accepts D-pad focus")
	assert_true(panel.is_tutorial_control_focused(), "visible tutorial reports focus ownership")
	var cancel := InputEventJoypadButton.new()
	cancel.device = 0
	cancel.button_index = JOY_BUTTON_B
	cancel.pressed = true
	panel._input(cancel)
	assert_false(panel.is_tutorial_control_focused(), "B releases tutorial focus")
	# Hiding while Hide owns focus drops tutorial focus instead of holding it.
	panel._input(_make_joy_button(JOY_BUTTON_A))
	panel._input(dpad)
	assert_true(hide_button.has_focus(), "Hide regains focus while visible")
	panel.visible = false
	panel._input(dpad)
	assert_false(panel.is_tutorial_control_focused(), "hiding releases tutorial focus")
	assert_false(get_scene_tree().root.gui_get_focus_owner() == hide_button, "hidden Hide never keeps focus")
	# Collapsed launcher chip is D-pad reachable when the panel is shown.
	panel.visible = true
	panel.apply_view({"mode": "collapsed", "chip_text": "Tutorial"})
	await get_scene_tree().process_frame
	panel._input(_make_joy_button(JOY_BUTTON_A))
	panel._input(dpad)
	assert_true(panel.get_chip().has_focus(), "collapsed tutorial chip accepts D-pad focus when visible")
	panel.visible = false
	panel._input(dpad)
	assert_false(panel.is_tutorial_control_focused(), "hidden collapsed panel releases chip focus")
	ControllerHintBar.reset_device_memory()
	await cleanup_root_nodes()


func _first_meta_control(node: Node, want_button: bool) -> Control:
	if want_button and node is Button and (node as Control).has_meta(&"base_font_size"):
		return node as Control
	if not want_button and node is Label and (node as Control).has_meta(&"base_font_size"):
		return node as Control
	for child: Node in node.get_children():
		var found: Control = _first_meta_control(child, want_button)
		if found != null:
			return found
	return null


func test_server_browser_code_built_controls_refresh_with_text_size() -> void:
	var previous_size: int = int(GameSettings.get_value(&"text_size"))
	GameSettings.set_value(&"text_size", GameSettings.TEXT_SIZE_NORMAL)
	WarsOfZurnaTheme.get_theme()
	var packed: PackedScene = load("res://scenes/multiplayer/server_browser.tscn") as PackedScene
	assert_not_null(packed, "server browser scene loads")
	if packed != null:
		var browser: Control = packed.instantiate() as Control
		add_root_node(browser)
		await get_scene_tree().process_frame
		var button: Control = _first_meta_control(browser, true)
		var label: Control = _first_meta_control(browser, false)
		assert_not_null(button, "code-built browser buttons register a scaled base font")
		assert_not_null(label, "code-built browser labels register a scaled base font")
		if button != null:
			var button_base: int = int(button.get_meta(&"base_font_size"))
			assert_eq(button.get_theme_font_size("font_size"), WarsOfZurnaTheme.scale_font_size(button_base), "browser button uses scaled font at normal text")
			GameSettings.set_value(&"text_size", GameSettings.TEXT_SIZE_LARGE)
			WarsOfZurnaTheme.get_theme()
			await get_scene_tree().process_frame
			assert_eq(button.get_theme_font_size("font_size"), WarsOfZurnaTheme.scale_font_size(button_base), "browser button refreshes live at large text")
			assert_true(button.get_theme_font_size("font_size") > button_base, "large text grows browser button label")
		if label != null:
			var label_base: int = int(label.get_meta(&"base_font_size"))
			assert_eq(label.get_theme_font_size("font_size"), WarsOfZurnaTheme.scale_font_size(label_base), "browser label refreshes live at large text")
		GameSettings.set_value(&"text_size", GameSettings.TEXT_SIZE_NORMAL)
		WarsOfZurnaTheme.get_theme()
		await cleanup_root_nodes()
	GameSettings.set_value(&"text_size", previous_size)
	WarsOfZurnaTheme.get_theme()


func test_map_select_scroll_affordance_copy_and_compact_cards() -> void:
	assert_eq(MapSelect.format_picker_count(10, 0), "10 available", "all-visible picker count")
	assert_eq(MapSelect.format_picker_count(10, 2), "10 available · 2 more below ▾", "overflow picker count names hidden cards")
	assert_true(MapSelect.CARD_MIN_HEIGHT <= 162.0, "map cards compacted so four rows fit at 900 logical height")
	assert_true(MapSelect.CARD_PREVIEW_MIN_HEIGHT >= 56.0, "card previews stay readable after compaction")
