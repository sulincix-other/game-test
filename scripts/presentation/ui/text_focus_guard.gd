class_name TextFocusGuard
extends RefCounted
## Detects when an editable text field (chat box, Help search, lobby inputs)
## owns GUI focus so polled camera controls and game hotkeys yield to typing.


## True when [param viewport]'s focus owner is a visible, editable text field.
static func is_text_input_focused(viewport: Viewport) -> bool:
	if viewport == null:
		return false
	return is_text_control_focused(viewport.gui_get_focus_owner())


## True when [param control] is a visible, editable LineEdit or TextEdit inside
## the scene tree. Read-only or hidden fields never swallow game input.
static func is_text_control_focused(control: Control) -> bool:
	if control == null or not is_instance_valid(control):
		return false
	if not control.is_inside_tree() or not control.is_visible_in_tree():
		return false
	if control is LineEdit:
		return (control as LineEdit).editable
	if control is TextEdit:
		return (control as TextEdit).editable
	return false


## Convenience wrapper for any node inside the scene tree.
static func has_text_focus(node: Node) -> bool:
	if node == null or not is_instance_valid(node) or not node.is_inside_tree():
		return false
	return is_text_input_focused(node.get_viewport())
