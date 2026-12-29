extends RefCounted
## HUD input protection and keyboard shortcut glue: hit-card filtering, chat
## blur click consumption, onboarding hint keys, Help and combat-log shortcuts.
## Presentation only; mutates host HUD nodes and viewport handling via _host.

const HUD_INPUT_GUARD_SCRIPT = preload("res://scripts/presentation/skirmish/hud_input_guard.gd")

var _host: Variant = null


func _init(host: Variant) -> void:
	_host = host


func handle_input(event: InputEvent) -> void:
	if not _host.is_node_ready() or _host._input_blocked or not _host._hud_visible:
		return
	if event is InputEventKey or event is InputEventAction:
		_handle_shortcut_input(event)
		return
	if event is InputEventMouseMotion and _host._result_visible:
		# Rich result panels host clickable buttons; let GUI hover reach them
		# (the full-screen backdrop still blocks world input).
		if _host._result_rich:
			return
		_host.get_viewport().set_input_as_handled()
		return
	if not (event is InputEventMouseButton):
		return
	var mouse_event: InputEventMouseButton = event as InputEventMouseButton
	var blurred_chat_click: bool = false
	if (
		mouse_event.pressed
		and mouse_event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]
		and _host._chat_input != null and _host._chat_input.has_focus()
		and not _is_point_over_chat_ui(mouse_event.position)
	):
		_host._chat_input.release_focus()
		_host._close_chat_log(true)
		blurred_chat_click = true
	if _host._result_visible:
		if _host._result_rich:
			return
		_host.get_viewport().set_input_as_handled()
		return
	if blurred_chat_click and not _is_event_over_gui_control(mouse_event):
		# The click that blurs chat over the world is consumed so it never
		# turns into a stray selection or move order.
		_host.get_viewport().set_input_as_handled()
		return
	if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_RIGHT:
		# Disabled BaseButtons receive no gui_input, so right-click inspect on a
		# dimmed/locked tile is resolved here before the event is swallowed.
		if _host._overlays()._inspect_disabled_tile_at(mouse_event.position):
			return
	if _is_point_over_minimap(mouse_event.position):
		return
	if (
		mouse_event.pressed
		and (mouse_event.button_index == MOUSE_BUTTON_WHEEL_UP or mouse_event.button_index == MOUSE_BUTTON_WHEEL_DOWN)
		and _host._command_menu.is_visible_in_tree()
		and _host._command_menu.get_global_rect().has_point(mouse_event.position)
	):
		# Wheel over the integrated menu flips pages instead of zooming camera.
		# Page flips are clamped, so consume the event even at the first/last page.
		_host._command_menu.turn_page(-1 if mouse_event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		_host.get_viewport().set_input_as_handled()
		return
	if _is_event_over_visible_card(mouse_event):
		if _is_event_over_gui_control(mouse_event):
			return
		_host.get_viewport().set_input_as_handled()


func _handle_shortcut_input(event: InputEvent) -> void:
	# Any focused text field (chat box, Help search, ...) owns its keystrokes.
	var text_focused: bool = TextFocusGuard.is_text_input_focused(_host.get_viewport())
	# First-match hint card: Enter/click advances, Esc dismisses. Never steals
	# keys while a text field is focused or the result overlay is up.
	if not text_focused and not _host._result_visible and _host._onboarding_hints.is_active():
		if _is_onboarding_confirm_event(event):
			_host.advance_onboarding_hint()
			_host.get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("cancel_action"):
			_host.dismiss_onboarding_hints()
			_host.get_viewport().set_input_as_handled()
			return
	# Help Codex shortcut (toggle_help, F1 by default).
	if not text_focused and InputMap.has_action(&"toggle_help") and event.is_action_pressed(&"toggle_help"):
		if _host.is_help_open():
			_host.close_help()
		else:
			_host.open_help()
		_host.get_viewport().set_input_as_handled()
		return
	if _host._result_visible or not InputMap.has_action(&"toggle_combat_log"):
		return
	if text_focused:
		return
	if event.is_action_pressed(&"toggle_combat_log"):
		_host.toggle_combat_log()
		_host.get_viewport().set_input_as_handled()


func _is_onboarding_confirm_event(event: InputEvent) -> bool:
	return HUD_INPUT_GUARD_SCRIPT.is_confirm_event(event)


func _visible_hit_cards() -> Array:
	return [
		_host._match_strip, _host._top_right_bar, _host._command_menu, _host._minimap,
		_host._feedback_toast, _host._result_overlay, _host._resource_column,
		_host._idle_workers_button, _host._territory_panel, _host._order_queue_strip,
		_host._production_queue_strip,
	]


func _is_event_over_visible_card(mouse_event: InputEventMouseButton) -> bool:
	return HUD_INPUT_GUARD_SCRIPT.is_event_over_visible_card(
		mouse_event, _host._hud_visible, _visible_hit_cards(), _host._chat_panel, _host.get_viewport()
	)


func _is_event_over_gui_control(mouse_event: InputEventMouseButton) -> bool:
	return HUD_INPUT_GUARD_SCRIPT.is_event_over_gui_control(_host._root, _host.get_viewport(), mouse_event)


func _classify_gui_target_at(control: Control, point: Vector2) -> int:
	return HUD_INPUT_GUARD_SCRIPT.classify_gui_target_at(control, point)


func _is_point_over_visible_card(point: Vector2) -> bool:
	return _host._hud_visible and HUD_INPUT_GUARD_SCRIPT.is_point_over_cards(
		point, _visible_hit_cards(), _host._chat_panel
	)


func _is_point_over_minimap(point: Vector2) -> bool:
	return HUD_INPUT_GUARD_SCRIPT.is_point_over_control(_host._minimap, point)


func _is_point_over_chat_ui(point: Vector2) -> bool:
	return HUD_INPUT_GUARD_SCRIPT.is_point_over_chat_ui(
		point, _host.get_viewport(), _host._chat_box, _host._chat_panel
	)
