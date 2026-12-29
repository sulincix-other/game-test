class_name ProductionQueueStrip
extends PanelContainer
## Clickable training-queue strip shown at the bottom of the HUD while a
## constructed building with an active production queue is selected.
## Each chip cancels its queue slot (server-authoritative world refunds the
## stored cost and continues with the next entry). The Clear button requests
## canceling every queued entry. Presentation only.

signal cancel_index_requested(index: int)
signal clear_requested()

const MAX_VISIBLE_CHIPS: int = 5
const COLOR_TITLE := Color(0.961, 0.855, 0.612, 1.0)
const COLOR_HINT := Color(0.69, 0.74, 0.80, 0.95)
const COLOR_CHIP_TEXT := Color(0.96, 0.94, 0.88, 1.0)
const COLOR_CHIP_ACTIVE := Color(1.0, 0.90, 0.62, 1.0)

var _entries: Array[Dictionary] = []
var _progress: float = 0.0
var _building_entity_id: int = 0
var _unit_names: Dictionary = {}
var _title_label: Label = null
var _chips_row: HBoxContainer = null
var _hint_label: Label = null
var _clear_button: Button = null
var _chips: Array[Button] = []
var _render_signature: String = ""
var _has_rendered: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", _panel_style())
	_build_ui()
	visible = false


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.050, 0.068, 0.092, 0.97)
	style.border_color = Color(0.792, 0.635, 0.353, 0.85)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	return style


func _build_ui() -> void:
	var row := HBoxContainer.new()
	row.name = "QueueStripRow"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	_title_label = Label.new()
	_title_label.name = "QueueTitle"
	_title_label.text = "TRAIN QUEUE"
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	WarsOfZurnaTheme.apply_scaled_font(_title_label, 10)
	_title_label.add_theme_font_override("font", WarsOfZurnaTheme.font(&"kicker"))
	_title_label.add_theme_color_override("font_color", COLOR_TITLE)
	row.add_child(_title_label)
	_chips_row = HBoxContainer.new()
	_chips_row.name = "QueueChips"
	_chips_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chips_row.add_theme_constant_override("separation", 5)
	row.add_child(_chips_row)
	_hint_label = Label.new()
	_hint_label.name = "QueueHint"
	_hint_label.text = "Click an item to cancel · Clear refunds all"
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	WarsOfZurnaTheme.apply_scaled_font(_hint_label, 10)
	_hint_label.add_theme_color_override("font_color", COLOR_HINT)
	row.add_child(_hint_label)
	_clear_button = _make_clear_button()
	row.add_child(_clear_button)


func set_queue(
	entries: Array,
	progress: float,
	building_entity_id: int,
	unit_names: Dictionary = {}
) -> void:
	_entries.clear()
	for raw: Variant in entries:
		if raw is Dictionary:
			_entries.append((raw as Dictionary).duplicate(true))
	_progress = clampf(progress, 0.0, 1.0) if is_finite(progress) else 0.0
	_building_entity_id = maxi(building_entity_id, 0)
	_unit_names = unit_names.duplicate(true)
	if _chips_row == null:
		return
	_refresh()


func get_entries() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for entry: Dictionary in _entries:
		copy.append(entry.duplicate(true))
	return copy


func get_building_entity_id() -> int:
	return _building_entity_id


func is_showing() -> bool:
	return visible and not _entries.is_empty() and _building_entity_id > 0


func get_chip_texts() -> Array[String]:
	var texts: Array[String] = []
	for index: int in range(_entries.size()):
		if index >= MAX_VISIBLE_CHIPS:
			break
		texts.append(_chip_text(index))
	return texts


func get_chip_button(index: int) -> Button:
	if index < 0 or index >= _chips.size():
		return null
	return _chips[index]


func get_clear_button() -> Button:
	return _clear_button


## Triggers the Clear button when available; returns false while disabled.
func press_clear() -> bool:
	if _clear_button == null or _clear_button.disabled:
		return false
	_clear_button.pressed.emit()
	return true


func _unit_label(entry: Dictionary) -> String:
	var unit_id: StringName = StringName(str(entry.get("unit_id", &"")))
	var label: String = str(_unit_names.get(unit_id, _unit_names.get(String(unit_id), ""))).strip_edges()
	if label.is_empty():
		label = String(unit_id).trim_prefix("unit.").replace("_", " ").capitalize()
	if bool(entry.get("is_drill", false)):
		label = "%s drill" % label
	return label


func _chip_text(index: int) -> String:
	var entry: Dictionary = _entries[index]
	var label: String = _unit_label(entry)
	if index == 0:
		label = "%s %d%%" % [label, int(round(_progress * 100.0))]
	return "✕ %d %s" % [index + 1, label]


func _state_signature() -> String:
	var parts: Array[String] = [str(_building_entity_id), "%.4f" % _progress]
	for entry: Dictionary in _entries:
		parts.append("%s:%s" % [
			str(entry.get("unit_id", &"")), "1" if bool(entry.get("is_drill", false)) else "0",
		])
	for key: Variant in _unit_names.keys():
		parts.append("%s=%s" % [str(key), str(_unit_names[key])])
	return "|".join(parts)


func _make_clear_button() -> Button:
	var button := Button.new()
	button.name = "QueueClearButton"
	button.text = "Clear"
	button.tooltip_text = "Clear all queued units — their costs are refunded."
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.custom_minimum_size = Vector2(0.0, 26.0)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	WarsOfZurnaTheme.apply_scaled_font(button, 10)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var normal := _chip_style(
		Color(0.075, 0.095, 0.125, 0.96), Color(0.792, 0.635, 0.353, 0.45)
	)
	var hover := _chip_style(Color(0.30, 0.11, 0.10, 0.98), Color(0.95, 0.48, 0.40, 0.95))
	var disabled := _chip_style(
		Color(0.075, 0.095, 0.125, 0.55), Color(0.792, 0.635, 0.353, 0.22)
	)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_color_override("font_color", COLOR_CHIP_TEXT)
	button.add_theme_color_override("font_hover_color", Color(1.0, 0.94, 0.88, 1.0))
	button.add_theme_color_override("font_pressed_color", Color(1.0, 0.94, 0.88, 1.0))
	button.add_theme_color_override("font_disabled_color", Color(0.69, 0.74, 0.80, 0.55))
	button.disabled = true
	button.pressed.connect(_on_clear_pressed)
	return button


func _create_chip(index: int) -> Button:
	var chip := Button.new()
	chip.name = "QueueChip%d" % index
	chip.focus_mode = Control.FOCUS_NONE
	chip.mouse_filter = Control.MOUSE_FILTER_STOP
	chip.custom_minimum_size = Vector2(0.0, 26.0)
	WarsOfZurnaTheme.apply_scaled_font(chip, 10)
	chip.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	chip.add_theme_color_override("font_hover_color", Color(1.0, 0.94, 0.88, 1.0))
	chip.pressed.connect(_on_chip_pressed.bind(index))
	_chips_row.add_child(chip)
	_apply_chip_highlight(chip, index == 0)
	return chip


func _apply_chip_highlight(chip: Button, active: bool) -> void:
	if chip.has_meta(&"chip_active") and bool(chip.get_meta(&"chip_active")) == active:
		return
	chip.set_meta(&"chip_active", active)
	var normal := _chip_style(
		Color(0.14, 0.115, 0.066, 0.96) if active else Color(0.075, 0.095, 0.125, 0.96),
		Color(0.95, 0.82, 0.50, 0.75) if active else Color(0.792, 0.635, 0.353, 0.45)
	)
	var hover := _chip_style(Color(0.30, 0.11, 0.10, 0.98), Color(0.95, 0.48, 0.40, 0.95))
	chip.add_theme_stylebox_override("normal", normal)
	chip.add_theme_stylebox_override("hover", hover)
	chip.add_theme_stylebox_override("pressed", hover)
	chip.add_theme_color_override("font_color", COLOR_CHIP_ACTIVE if active else COLOR_CHIP_TEXT)


func _refresh() -> void:
	var signature: String = _state_signature()
	if _has_rendered and signature == _render_signature:
		return
	_has_rendered = true
	_render_signature = signature
	var next_visible: bool = not _entries.is_empty() and _building_entity_id > 0
	if visible != next_visible:
		visible = next_visible
	if _clear_button != null:
		_clear_button.visible = next_visible
		_clear_button.disabled = not next_visible
	if not next_visible:
		_clear_chips()
		return
	var shown: int = mini(_entries.size(), MAX_VISIBLE_CHIPS)
	while _chips.size() > shown:
		var removed: Button = _chips.pop_back()
		if is_instance_valid(removed):
			if removed.get_parent() != null:
				removed.get_parent().remove_child(removed)
			removed.queue_free()
	while _chips.size() < shown:
		_chips.append(_create_chip(_chips.size()))
	for index: int in range(shown):
		var chip: Button = _chips[index]
		var text: String = _chip_text(index)
		if chip.text != text:
			chip.text = text
		var tooltip: String = "Click to cancel %s — its cost is refunded." % _unit_label(_entries[index])
		if chip.tooltip_text != tooltip:
			chip.tooltip_text = tooltip
		_apply_chip_highlight(chip, index == 0)


func _chip_style(bg: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 7.0
	style.content_margin_right = 7.0
	style.content_margin_top = 2.0
	style.content_margin_bottom = 2.0
	return style


func _clear_chips() -> void:
	for chip: Button in _chips:
		if is_instance_valid(chip):
			if chip.get_parent() != null:
				chip.get_parent().remove_child(chip)
			chip.queue_free()
	_chips.clear()


func _on_chip_pressed(index: int) -> void:
	if _building_entity_id <= 0 or index < 0 or index >= _entries.size():
		return
	cancel_index_requested.emit(index)


func _on_clear_pressed() -> void:
	if _building_entity_id <= 0 or _entries.is_empty():
		return
	clear_requested.emit()
