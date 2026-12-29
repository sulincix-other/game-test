extends RefCounted
## Read-only HUD query/format helpers and top-bar button probes.
## Presentation only; reads host HUD state and nodes via _host.

const NO_SELECTION_TITLE: String = "No selection"

var _host: Variant = null


func _init(host: Variant) -> void:
	_host = host


func resource_icons() -> Dictionary:
	var icons: Dictionary = {}
	for key: StringName in [&"wood", &"stone", &"gold", &"food", &"population"]:
		icons[key] = _host.get_resource_icon_texture(key)
	return icons


func selection_text() -> String:
	if not _host._selection_present:
		return NO_SELECTION_TITLE
	var parts: Array[String] = [_host._selection_title]
	if not _host._selection_health.is_empty():
		parts.append(_host._selection_health)
	if not _host._selection_status.is_empty():
		parts.append(_host._selection_status)
	return "  ·  ".join(parts)


func selection_chips() -> Array[Control]:
	var result: Array[Control] = []
	if not _host.is_node_ready():
		return result
	for index: int in range(_host._selection_chips.size()):
		var button: Button = _host._command_menu.get_tile_button("multi:%d" % index)
		if button != null:
			result.append(button)
	return result


func column_value_text(kind: StringName) -> String:
	if not _host._resource_rows.has(kind):
		return ""
	var entry: Dictionary = _host._resource_rows[kind] as Dictionary
	var label: Label = entry.get("value") as Label
	return label.text if label != null else ""


func set_chat_input_text(text: String) -> void:
	if _host._chat_input != null:
		_host._chat_input.text = text.left(ChatPolicy.MAX_MESSAGE_LENGTH)


func press_menu_button() -> bool:
	if not _host.is_node_ready() or _host._menu_button == null:
		return false
	_host._menu_button.pressed.emit()
	return true


func press_chat_send_button() -> bool:
	if (
		not _host.is_node_ready()
		or _host._chat_send_button == null
		or _host._chat_send_button.disabled
	):
		return false
	_host._chat_send_button.pressed.emit()
	return true
