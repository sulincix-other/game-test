extends "res://tests/framework/test_case.gd"
## ChatPanel presentation tests: open/close/focus, Enter/Tab/Esc keys, prefix
## parsing through the input, TEAM disabled/dimmed state, 7-line log cap with
## color classes, dedupe, unread badge, notice auto-clear, disabled input and
## band-rect placement that never overlaps the minimap.

const MINIMAP_RECT_720 := Rect2(20.0, 484.0, 216.0, 216.0)
const BAND_RECT_720 := Rect2(280.0, 484.0, 470.0, 216.0)

var _submitted: Array[Dictionary] = []
var _opened_count: int = 0
var _closed_count: int = 0


func before_each() -> void:
	_submitted.clear()
	_opened_count = 0
	_closed_count = 0


func _on_submitted(channel: StringName, text: String) -> void:
	_submitted.append({"channel": channel, "text": text})


func _on_opened() -> void:
	_opened_count += 1


func _on_closed() -> void:
	_closed_count += 1


func _spawn_panel(local_slot: int = 1, has_team: bool = true, host_size: Vector2 = Vector2(1600.0, 900.0), configure_panel: bool = true) -> ChatPanel:
	var host := Control.new()
	host.name = "ChatHost"
	host.position = Vector2.ZERO
	host.size = host_size
	add_root_node(host)
	var panel := ChatPanel.new()
	host.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.message_submitted.connect(_on_submitted)
	panel.chat_opened.connect(_on_opened)
	panel.chat_closed.connect(_on_closed)
	if configure_panel:
		panel.configure(local_slot, has_team, [])
	return panel


func _entry(entry_id: int, channel: StringName, slot: int, sender_name: String, team_id: int, text: String) -> Dictionary:
	return ChatPolicy.make_entry(entry_id, channel, slot, sender_name, team_id, text, 1000 + entry_id)


func _key(keycode: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	return event


func _log_box(panel: ChatPanel) -> VBoxContainer:
	return panel.find_child("LogLines", true, false) as VBoxContainer


func _row_texts(panel: ChatPanel) -> Array[String]:
	var texts: Array[String] = []
	for row: Node in _log_box(panel).get_children():
		for child: Node in row.get_children():
			if child is RichTextLabel:
				texts.append((child as RichTextLabel).text)
	return texts


func _row_badges(panel: ChatPanel) -> Array[String]:
	var badges: Array[String] = []
	for row: Node in _log_box(panel).get_children():
		for child: Node in row.get_children():
			if child is Label:
				badges.append((child as Label).text)
	return badges


func test_toggle_open_close_focus_and_signals() -> void:
	var panel: ChatPanel = _spawn_panel(1, true)
	await wait_physics_frames(1)
	assert_false(panel.is_open())
	assert_eq(panel.get_channel(), &"global")
	assert_eq(panel.get_panel_rect(), Rect2(), "closed panel has no visible rect")
	assert_true(panel.get_toggle_button().is_visible_in_tree())
	assert_eq(panel.get_toggle_button().get_global_rect().size, ChatPanel.TOGGLE_SIZE)
	panel.press_toggle()
	assert_true(panel.is_open())
	assert_eq(_opened_count, 1)
	assert_true(panel.get_input_line_edit().has_focus(), "open chat grabs input focus")
	assert_false(panel.get_toggle_button().is_visible_in_tree())
	assert_true(panel.get_panel_rect().has_area())
	panel.press_toggle()
	assert_false(panel.is_open())
	assert_eq(_closed_count, 1)
	assert_false(panel.get_input_line_edit().has_focus())
	assert_true(panel.get_toggle_button().is_visible_in_tree())
	panel.get_close_button().pressed.emit()
	assert_false(panel.is_open(), "close button is inert while already closed")
	assert_eq(_closed_count, 1)
	panel.open_chat()
	panel.get_close_button().pressed.emit()
	assert_false(panel.is_open())
	assert_eq(_closed_count, 2)


func test_enter_opens_esc_closes_tab_toggles_channel() -> void:
	var panel: ChatPanel = _spawn_panel(1, true)
	await wait_physics_frames(1)
	assert_false(panel.handle_key_event(_key(KEY_TAB)), "Tab outside chat is not consumed")
	assert_true(panel.handle_key_event(_key(KEY_ENTER)))
	assert_true(panel.is_open())
	assert_eq(panel.get_channel(), &"global")
	assert_true(panel.handle_key_event(_key(KEY_TAB)))
	assert_eq(panel.get_channel(), &"team")
	assert_eq(panel.get_input_line_edit().placeholder_text, ChatPanel.PLACEHOLDER_TEAM)
	assert_true(panel.handle_key_event(_key(KEY_TAB)))
	assert_eq(panel.get_channel(), &"global")
	assert_eq(panel.get_input_line_edit().placeholder_text, ChatPanel.PLACEHOLDER_GLOBAL)
	assert_true(panel.handle_key_event(_key(KEY_ESCAPE)))
	assert_false(panel.is_open())
	assert_false(panel.get_input_line_edit().has_focus())
	assert_false(panel.handle_key_event(_key(KEY_ESCAPE)), "Esc when closed is left to the host")


func test_real_input_pipeline_enter_tab_and_typing() -> void:
	var panel: ChatPanel = _spawn_panel(1, true)
	await wait_physics_frames(2)
	var viewport: Viewport = panel.get_viewport()
	viewport.push_input(_key(KEY_ENTER))
	await wait_physics_frames(1)
	assert_true(panel.is_open(), "Enter through the input pipeline opens chat")
	var tab_pressed: InputEventKey = _key(KEY_TAB)
	viewport.push_input(tab_pressed)
	await wait_physics_frames(1)
	assert_eq(panel.get_channel(), &"team", "Tab through the input pipeline switches channel")
	var tab_released := InputEventKey.new()
	tab_released.keycode = KEY_TAB
	tab_released.physical_keycode = KEY_TAB
	tab_released.pressed = false
	viewport.push_input(tab_released)
	panel.get_input_line_edit().text = "hold the bridge"
	panel.get_input_line_edit().text_submitted.emit("hold the bridge")
	await wait_physics_frames(1)
	assert_eq(_submitted.size(), 1)
	assert_eq(_submitted[0]["channel"], &"team")
	assert_eq(_submitted[0]["text"], "hold the bridge")
	assert_eq(panel.get_input_line_edit().text, "", "accepted message clears the input")
	assert_true(panel.is_open(), "submitting keeps chat open")
	var esc_pressed: InputEventKey = _key(KEY_ESCAPE)
	viewport.push_input(esc_pressed)
	await wait_physics_frames(1)
	assert_false(panel.is_open(), "Esc through the input pipeline closes chat")


func test_submit_global_team_and_prefix_parsing() -> void:
	var panel: ChatPanel = _spawn_panel(1, true)
	panel.open_chat()
	panel.set_text("hello everyone")
	assert_true(panel.press_send())
	assert_eq(_submitted.size(), 1)
	assert_eq(_submitted[0]["channel"], &"global")
	assert_eq(_submitted[0]["text"], "hello everyone")
	assert_eq(panel.get_text(), "")
	assert_true(panel.press_channel(&"team"))
	assert_eq(panel.get_channel(), &"team")
	assert_eq(panel.get_input_line_edit().placeholder_text, ChatPanel.PLACEHOLDER_TEAM)
	panel.set_text("push mid")
	panel.get_input_line_edit().text_submitted.emit("push mid")
	assert_eq(_submitted[1]["channel"], &"team")
	assert_eq(_submitted[1]["text"], "push mid")
	panel.set_text("/all regroup at camp")
	assert_true(panel.press_send())
	assert_eq(panel.get_channel(), &"global", "prefix switches the active channel")
	assert_eq(_submitted[2]["channel"], &"global")
	assert_eq(_submitted[2]["text"], "regroup at camp")
	panel.set_text("  /t   flank   now \n ")
	assert_true(panel.press_send())
	assert_eq(panel.get_channel(), &"team")
	assert_eq(_submitted[3]["channel"], &"team")
	assert_eq(_submitted[3]["text"], "flank now")
	panel.set_text("/genel gl hf")
	assert_true(panel.press_send())
	assert_eq(_submitted[4]["channel"], &"global")
	assert_eq(_submitted[4]["text"], "gl hf")
	panel.set_text("/w unknown prefix")
	assert_true(panel.press_send())
	assert_eq(_submitted[5]["channel"], &"global")
	assert_eq(_submitted[5]["text"], "/w unknown prefix")
	panel.set_text("   ")
	var empty_result: Dictionary = panel.submit_current_text()
	assert_false(bool(empty_result["ok"]))
	assert_eq(empty_result["reason"], &"empty")
	assert_eq(_submitted.size(), 6, "empty input emits nothing")
	assert_true(panel.get_notice_label().visible)
	assert_eq(panel.get_notice_label().text, ChatPanel.NOTICE_EMPTY)
	assert_eq(panel.get_input_line_edit().max_length, ChatPolicy.MAX_MESSAGE_LENGTH)
	panel.set_text("x".repeat(300))
	assert_eq(panel.get_text().length(), ChatPolicy.MAX_MESSAGE_LENGTH)


func test_team_chip_disabled_and_dimmed_without_allies() -> void:
	var panel: ChatPanel = _spawn_panel(1, false)
	panel.open_chat()
	var all_button: Button = panel.get_channel_button(&"all")
	var team_button: Button = panel.get_channel_button(&"team")
	assert_not_null(all_button)
	assert_not_null(team_button)
	assert_eq(panel.get_channel_button(&"global"), all_button)
	assert_false(all_button.disabled)
	assert_true(team_button.disabled)
	assert_eq(team_button.tooltip_text, "No allies in this match.")
	assert_eq(team_button.get_meta(&"available"), false)
	assert_eq(team_button.get_theme_color("font_disabled_color"), ChatPanel.CHIP_DISABLED_TEXT)
	assert_false(panel.select_channel(&"team"))
	assert_false(panel.press_channel(&"team"))
	assert_eq(panel.get_channel(), &"global")
	assert_false(panel.select_channel(&"bogus"))
	panel.set_text("/t secret plan")
	var result: Dictionary = panel.submit_current_text()
	assert_false(bool(result["ok"]))
	assert_eq(result["reason"], &"no_team")
	assert_eq(_submitted.size(), 0, "team message without allies is never emitted")
	assert_eq(panel.get_notice_label().text, ChatPanel.NOTICE_NO_TEAM)
	assert_true(panel.get_notice_label().visible)
	assert_eq(panel.get_text(), "/t secret plan", "rejected text stays in the input")
	panel.set_has_team(true)
	assert_false(team_button.disabled)
	assert_eq(team_button.tooltip_text, ChatPanel.TOOLTIP_TEAM)
	assert_true(panel.select_channel(&"team"))
	assert_eq(panel.get_channel(), &"team")
	panel.set_has_team(false)
	assert_eq(panel.get_channel(), &"global", "losing allies falls back to ALL")
	assert_true(team_button.disabled)
	panel.set_has_team(true)
	panel.select_channel(&"team")
	panel.configure(1, false, [])
	assert_eq(panel.get_channel(), &"global")
	assert_true(team_button.disabled)


func test_entries_render_color_coded_lines() -> void:
	var panel: ChatPanel = _spawn_panel(1, true)
	panel.open_chat()
	var own: Dictionary = _entry(1, &"global", 1, "Ann", 0, "hello from me")
	var ally: Dictionary = _entry(2, &"team", 3, "Cara", 7, "team push now")
	var enemy: Dictionary = _entry(3, &"global", 2, "Bob", 0, "enemy sighted")
	var ally_global: Dictionary = _entry(4, &"global", 4, "Dan", 7, "ally on all")
	var system_entry: Dictionary = _entry(5, &"system", 0, "", 0, "Match started.")
	var entries: Array[Dictionary] = [own, ally, enemy, ally_global, system_entry]
	panel.set_entries(entries, 7)
	assert_eq(panel.get_rendered_lines(), [
		"[ALL] Ann: hello from me",
		"[TEAM] Cara: team push now",
		"[ALL] Bob: enemy sighted",
		"[ALL] Dan: ally on all",
		"[SYSTEM] Match started.",
	] as Array[String])
	assert_eq(panel.get_name_color_class(own), &"own")
	assert_eq(panel.get_name_color_class(ally), &"ally")
	assert_eq(panel.get_name_color_class(ally_global), &"ally")
	assert_eq(panel.get_name_color_class(enemy), &"enemy")
	assert_eq(panel.get_name_color_class(system_entry), &"system")
	assert_eq(panel.get_name_color(own), ChatPanel.OWN_NAME_COLOR)
	assert_eq(panel.get_name_color(ally), ChatPanel.ALLY_NAME_COLOR)
	assert_eq(panel.get_name_color(enemy), ChatPanel.ENEMY_NAME_COLOR)
	assert_eq(panel.get_name_color(system_entry), ChatPanel.SYSTEM_TEXT_COLOR)
	assert_eq(_row_badges(panel), ["ALL", "TEAM", "ALL", "ALL"] as Array[String])
	var texts: Array[String] = _row_texts(panel)
	assert_eq(texts.size(), 5)
	assert_true(texts[0].contains(ChatPanel.OWN_NAME_COLOR.to_html(false)), "own sender uses cream/gold")
	assert_true(texts[0].contains("Ann"))
	assert_true(texts[1].contains(ChatPanel.ALLY_NAME_COLOR.to_html(false)), "ally/team sender uses teal")
	assert_true(texts[2].contains(ChatPanel.ENEMY_NAME_COLOR.to_html(false)), "enemy sender uses soft red")
	assert_true(texts[4].contains("[i]Match started.[/i]"), "system line is italic muted gold")
	panel.set_local_slot(2)
	assert_eq(panel.get_name_color_class(own), &"enemy", "slot change reclassifies own lines")
	assert_eq(panel.get_name_color_class(enemy), &"own")
	assert_eq(panel.get_name_color_class(ally), &"ally")


func test_log_caps_at_seven_lines_and_dedupes_ids() -> void:
	var panel: ChatPanel = _spawn_panel(1, true)
	panel.open_chat()
	for index: int in range(1, 11):
		panel.append_entry(_entry(index, &"global", 2, "Bob", 0, "line %d" % index), 7)
	panel.append_entry(_entry(10, &"global", 2, "Bob", 0, "duplicate ten"), 7)
	panel.append_entry(_entry(4, &"global", 2, "Bob", 0, "old duplicate"), 7)
	panel.append_entry({}, 7)
	panel.append_entry({"channel": &"trade", "text": "bad"}, 7)
	var lines: Array[String] = panel.get_rendered_lines()
	assert_eq(lines.size(), ChatPanel.MAX_VISIBLE_LINES)
	assert_eq(lines[0], "[ALL] Bob: line 4")
	assert_eq(lines[6], "[ALL] Bob: line 10")
	assert_eq(_log_box(panel).get_child_count(), 7)
	assert_eq(_row_texts(panel)[6].contains("duplicate ten"), false)
	panel.set_entries([_entry(20, &"team", 3, "Cara", 8, "other team"), _entry(21, &"team", 3, "Cara", 7, "our team"), _entry(22, &"system", 0, "", 8, "other team notice"), _entry(23, &"system", 0, "", 7, "our team notice")] as Array[Dictionary], 7)
	assert_eq(panel.get_rendered_lines(), ["[TEAM] Cara: our team", "[SYSTEM] our team notice"] as Array[String])
	panel.append_entry(_entry(24, &"global", 2, "Bob", 0, "all hear"), 7)
	assert_eq(panel.get_rendered_lines().size(), 3)
	panel.set_entries([] as Array[Dictionary], 7)
	assert_eq(panel.get_rendered_lines().size(), 0)
	assert_eq(_log_box(panel).get_child_count(), 0)


func test_unread_badge_caps_at_nine_plus() -> void:
	var panel: ChatPanel = _spawn_panel(1, true)
	await wait_physics_frames(1)
	var badge: Label = panel.get_unread_badge()
	assert_false(badge.visible)
	panel.set_unread_count(3)
	assert_eq(panel.get_unread_count(), 3)
	assert_true(badge.visible)
	assert_eq(badge.text, "3")
	panel.set_unread_count(9)
	assert_eq(badge.text, "9")
	panel.set_unread_count(12)
	assert_eq(badge.text, "9+", "unread badge caps at 9+")
	assert_true(panel.get_toggle_button().tooltip_text.contains("12 unread"))
	panel.open_chat()
	assert_false(badge.visible, "badge hides while chat is open")
	assert_false(panel.get_toggle_button().visible)
	panel.close_chat()
	assert_true(badge.visible, "badge returns if host has not marked read")
	panel.set_unread_count(0)
	assert_false(badge.visible)
	panel.set_unread_count(-5)
	assert_eq(panel.get_unread_count(), 0)


func test_notice_shows_and_auto_clears() -> void:
	var panel: ChatPanel = _spawn_panel(1, true)
	panel.open_chat()
	var label: Label = panel.get_notice_label()
	var timer: Timer = label.get_node("NoticeTimer") as Timer
	assert_not_null(timer)
	assert_almost_eq(timer.wait_time, 2.0, 0.001)
	assert_false(label.visible)
	panel.set_notice("  You are sending\nmessages too fast.  ")
	assert_true(label.visible)
	assert_eq(label.text, "You are sending messages too fast.")
	timer.timeout.emit()
	assert_false(label.visible)
	assert_eq(label.text, "")
	panel.set_notice("Message is empty.")
	assert_true(label.visible)
	panel.set_notice("   ")
	assert_false(label.visible)


func test_input_disabled_state_blocks_typing_and_enter_open() -> void:
	var panel: ChatPanel = _spawn_panel(1, true)
	await wait_physics_frames(1)
	var edit: LineEdit = panel.get_input_line_edit()
	var send: Button = panel.get_send_button()
	panel.open_chat()
	assert_true(edit.has_focus())
	panel.set_text("draft before pause")
	panel.set_input_enabled(false)
	assert_false(edit.editable)
	assert_false(edit.has_focus(), "disabling input releases focus")
	assert_eq(edit.text, "", "draft clears so the unavailable placeholder is visible")
	assert_eq(edit.placeholder_text, "Chat unavailable")
	assert_true(send.disabled)
	panel.set_text("blocked message")
	var rejected: Dictionary = panel.submit_current_text()
	assert_false(bool(rejected["ok"]))
	assert_eq(rejected["reason"], &"unavailable")
	assert_false(panel.press_send())
	assert_eq(_submitted.size(), 0)
	panel.close_chat()
	assert_false(panel.handle_key_event(_key(KEY_ENTER)), "Enter cannot open chat while unavailable")
	assert_false(panel.is_open())
	panel.open_chat()
	assert_true(panel.is_open(), "log stays readable while input is disabled")
	assert_false(edit.has_focus(), "open_chat never focuses a disabled input")
	panel.press_channel(&"team")
	assert_eq(edit.placeholder_text, "Chat unavailable")
	panel.set_input_enabled(true)
	assert_true(edit.editable)
	assert_false(send.disabled)
	assert_eq(edit.placeholder_text, ChatPanel.PLACEHOLDER_TEAM)
	panel.press_channel(&"global")
	assert_eq(edit.placeholder_text, ChatPanel.PLACEHOLDER_GLOBAL)
	panel.close_chat()
	assert_true(panel.handle_key_event(_key(KEY_ENTER)))
	assert_true(panel.is_open())
	assert_true(edit.has_focus())


func test_band_rect_placement_never_overlaps_minimap() -> void:
	var panel: ChatPanel = _spawn_panel(1, true, Vector2(1280.0, 720.0))
	await wait_physics_frames(1)
	panel.set_band_rect(BAND_RECT_720)
	var toggle_rect: Rect2 = panel.get_toggle_rect()
	assert_true(BAND_RECT_720.encloses(toggle_rect), "closed toggle stays inside the band rect: %s" % str(toggle_rect))
	assert_false(toggle_rect.intersects(MINIMAP_RECT_720))
	panel.open_chat()
	for index: int in range(7):
		panel.append_entry(_entry(index + 1, &"global", 2, "Bob", 0, "line %d %s" % [index, "word ".repeat(22)]), 0)
	await wait_physics_frames(2)
	var rect: Rect2 = panel.get_panel_rect()
	assert_eq(rect, BAND_RECT_720, "open panel fills the supplied band rect exactly even with wrapped lines")
	assert_true(rect.position.y >= MINIMAP_RECT_720.position.y, "panel never rises above the minimap top")
	assert_false(rect.intersects(MINIMAP_RECT_720), "panel never overlaps the minimap")
	var log_clip: Control = panel.find_child("LogClip", true, false) as Control
	assert_not_null(log_clip)
	assert_true(log_clip.clip_contents)
	var rows: Array[Node] = _log_box(panel).get_children()
	assert_eq(rows.size(), ChatPanel.MAX_VISIBLE_LINES)
	var newest_row: Control = rows[rows.size() - 1] as Control
	assert_less_equal(newest_row.get_global_rect().end.y, log_clip.get_global_rect().end.y + 1.0, "newest line stays visible at the bottom")
	assert_true(log_clip.get_global_rect().position.y >= rect.position.y, "log area stays inside the band")
	assert_true(log_clip.get_global_rect().end.y <= rect.end.y)


func test_band_rect_compact_and_oversized_clamp() -> void:
	var panel: ChatPanel = _spawn_panel(1, true, Vector2(1600.0, 900.0))
	await wait_physics_frames(1)
	var compact_band := Rect2(560.0, 520.0, 420.0, 190.0)
	panel.set_band_rect(compact_band)
	panel.open_chat()
	for index: int in range(7):
		panel.append_entry(_entry(index + 1, &"team", 3, "Cara", 0, "team line %d" % index), 0)
	await wait_physics_frames(2)
	assert_eq(panel.get_panel_rect(), compact_band, "compact 1600x900 band is filled without growing above its top")
	assert_true(panel.get_panel_rect().position.y >= compact_band.position.y)
	panel.set_band_rect(Rect2(1100.0, 800.0, 900.0, 500.0))
	await wait_physics_frames(1)
	var clamped: Rect2 = panel.get_panel_rect()
	assert_true(Rect2(Vector2.ZERO, Vector2(1600.0, 900.0)).encloses(clamped), "oversized band rect clamps inside the host")
	assert_eq(clamped.end, Vector2(1600.0, 900.0))
	panel.close_chat()
	assert_eq(panel.get_panel_rect(), Rect2())


func test_default_placement_bottom_right_and_toggle_rect_override() -> void:
	var panel: ChatPanel = _spawn_panel(1, true, Vector2(1600.0, 900.0))
	await wait_physics_frames(1)
	var margin := Vector2(ChatPanel.SCREEN_MARGIN, ChatPanel.SCREEN_MARGIN)
	assert_eq(panel.get_toggle_rect().end, Vector2(1600.0, 900.0) - margin)
	panel.open_chat()
	await wait_physics_frames(1)
	var rect: Rect2 = panel.get_panel_rect()
	assert_eq(rect.size, ChatPanel.DEFAULT_PANEL_SIZE)
	assert_eq(rect.end, Vector2(1600.0, 900.0) - margin)
	panel.set_toggle_rect(Rect2(40.0, 44.0, 62.0, 34.0))
	panel.close_chat()
	assert_eq(panel.get_toggle_rect().position, Vector2(40.0, 44.0))


func test_configure_accepts_untyped_entries_and_never_builds_scroll_container() -> void:
	var panel: ChatPanel = _spawn_panel(1, true, Vector2(1600.0, 900.0), false)
	await wait_physics_frames(1)
	panel.configure(1, true, [
		_entry(1, &"global", 2, "Bob", 0, "first"),
		"junk",
		{"channel": &"nope"},
		null,
		_entry(2, &"system", 0, "", 0, "Second."),
	])
	assert_eq(panel.get_rendered_lines(), ["[ALL] Bob: first", "[SYSTEM] Second."] as Array[String])
	assert_true(panel.find_children("*", "ScrollContainer", true, false).is_empty(), "chat log never uses a ScrollContainer")
	assert_eq(panel.find_children("*", "RichTextLabel", true, false).size(), 2)
	assert_true(panel.get_input_line_edit().has_focus() == false)
	assert_false(panel.is_open())

