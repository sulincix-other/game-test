class_name HudInputGuard
extends RefCounted
## Pure-ish input-protection helpers: GUI hit classification, visible-card hit
## tests and onboarding confirm-key detection. Reads node geometry only.

static func is_confirm_event(event: InputEvent) -> bool:
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if not key_event.pressed or key_event.echo:
			return false
		var code: int = key_event.physical_keycode if key_event.physical_keycode != 0 else key_event.keycode
		return code == KEY_ENTER or code == KEY_KP_ENTER
	if event is InputEventAction:
		var action_event: InputEventAction = event as InputEventAction
		return action_event.pressed and (action_event.action == &"ui_accept" or action_event.action == &"ui_confirm")
	return false


static func classify_gui_target_at(control: Control, point: Vector2) -> int:
	if control == null or not is_instance_valid(control) or not control.is_visible_in_tree():
		return 0
	if not control.get_global_rect().has_point(point):
		return 0
	for child: Node in control.get_children():
		if child is Control:
			var child_kind: int = classify_gui_target_at(child as Control, point)
			if child_kind != 0:
				return child_kind
	if control.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		return 0
	if control is BaseButton and (control as BaseButton).disabled:
		return 2
	if control.mouse_filter == Control.MOUSE_FILTER_STOP:
		return 1
	return 0


static func is_event_over_gui_control(root: Control, viewport: Viewport, mouse_event: InputEventMouseButton) -> bool:
	if classify_gui_target_at(root, mouse_event.position) == 1:
		return true
	if viewport == null:
		return false
	var canvas_position: Vector2 = viewport.get_final_transform() * mouse_event.position
	if canvas_position.is_equal_approx(mouse_event.position):
		return false
	return classify_gui_target_at(root, canvas_position) == 1


static func is_point_over_cards(point: Vector2, cards: Array, chat_panel: ChatPanel) -> bool:
	for raw_card: Variant in cards:
		if not (raw_card is Control):
			continue
		var card: Control = raw_card as Control
		if card.is_visible_in_tree() and card.get_global_rect().has_point(point):
			return true
	if chat_panel != null and chat_panel.is_open():
		var panel_rect: Rect2 = chat_panel.get_panel_rect()
		if panel_rect.has_area() and panel_rect.has_point(point):
			return true
	return false


static func is_event_over_visible_card(
	mouse_event: InputEventMouseButton,
	hud_visible: bool,
	cards: Array,
	chat_panel: ChatPanel,
	viewport: Viewport
) -> bool:
	if hud_visible and is_point_over_cards(mouse_event.position, cards, chat_panel):
		return true
	if viewport == null or viewport.get_visible_rect().has_point(mouse_event.position):
		return false
	var canvas_position: Vector2 = viewport.get_final_transform() * mouse_event.position
	return hud_visible and is_point_over_cards(canvas_position, cards, chat_panel)


static func is_point_over_control(control: Control, point: Vector2) -> bool:
	return control != null and control.is_visible_in_tree() and control.get_global_rect().has_point(point)


static func is_point_over_chat_ui(
	point: Vector2,
	viewport: Viewport,
	chat_box: Control,
	chat_panel: ChatPanel
) -> bool:
	if is_point_over_chat_canvas(point, chat_box, chat_panel):
		return true
	if viewport == null or viewport.get_visible_rect().has_point(point):
		return false
	return is_point_over_chat_canvas(viewport.get_final_transform() * point, chat_box, chat_panel)


static func is_point_over_chat_canvas(point: Vector2, chat_box: Control, chat_panel: ChatPanel) -> bool:
	if chat_box != null and chat_box.is_visible_in_tree() and chat_box.get_global_rect().has_point(point):
		return true
	if chat_panel != null and chat_panel.is_open():
		var panel_rect: Rect2 = chat_panel.get_panel_rect()
		if panel_rect.has_area() and panel_rect.has_point(point):
			return true
	return false
