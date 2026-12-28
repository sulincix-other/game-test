class_name OrderQueueStrip
extends PanelContainer
## Visible, cancellable Shift order-queue strip (presentation only).
##
## Shows numbered pending-order chips for the selected own unit plus
## cancel-last / clear buttons. Hidden and non-interactive when the queue is
## empty; emits intent signals only (SkirmishMatch forwards them to the world).

signal cancel_index_requested(index: int)
signal cancel_last_requested()
signal clear_requested()

const TYPE_LABELS: Dictionary = {
	&"move": "Move",
	&"attack": "Attack",
	&"attack_move": "Attack-move",
	&"patrol": "Patrol",
}
const MAX_VISIBLE_CHIPS: int = 5

var _entries: Array[Dictionary] = []
var _unit_label: String = ""
var _title: Label = null
var _chips_row: HBoxContainer = null
var _overflow_label: Label = null
var _chips: Array[Button] = []
var _cancel_button: Button = null
var _clear_button: Button = null


## Human-readable chip label for one canonical order dict, e.g.
## "Move", "Attack Barracks", "Attack-move · Wedge", "Patrol".
static func describe_order(entry: Dictionary) -> String:
	var order_type: StringName = entry.get("type", &"") as StringName
	var base: String = str(TYPE_LABELS.get(order_type, String(order_type).capitalize()))
	if order_type == &"attack":
		var target_label: String = str(entry.get("target_label", "")).strip_edges()
		if not target_label.is_empty():
			base = "Attack %s" % target_label
		elif int(entry.get("target_id", 0)) > 0:
			base = "Attack #%d" % int(entry.get("target_id", 0))
	var formation: StringName = entry.get("formation", &"") as StringName
	if formation != &"" and FormationRules.is_valid(formation):
		base = "%s · %s" % [base, FormationRules.get_display_name(formation)]
	return base


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", _panel_style())
	_build_ui()
	visible = false


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.072, 0.095, 0.96)
	style.border_color = Color(0.792, 0.635, 0.353, 0.85)
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
	return style


func _build_ui() -> void:
	var row := HBoxContainer.new()
	row.name = "QueueStripRow"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	add_child(row)
	_title = Label.new()
	_title.name = "QueueTitle"
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_theme_font_size_override("font_size", 11)
	_title.add_theme_color_override("font_color", Color(0.961, 0.855, 0.612, 1.0))
	row.add_child(_title)
	_chips_row = HBoxContainer.new()
	_chips_row.name = "QueueChips"
	_chips_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chips_row.add_theme_constant_override("separation", 4)
	row.add_child(_chips_row)
	_overflow_label = Label.new()
	_overflow_label.name = "QueueOverflow"
	_overflow_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overflow_label.add_theme_font_size_override("font_size", 11)
	_overflow_label.add_theme_color_override("font_color", Color(0.73, 0.78, 0.84, 0.96))
	row.add_child(_overflow_label)
	_cancel_button = _make_button("CancelLastButton", "Cancel last", "Remove the newest queued order")
	_cancel_button.pressed.connect(func() -> void: cancel_last_requested.emit())
	row.add_child(_cancel_button)
	_clear_button = _make_button("ClearQueueButton", "Clear", "Clear all queued orders (current order keeps running)")
	_clear_button.pressed.connect(func() -> void: clear_requested.emit())
	row.add_child(_clear_button)


func _make_button(node_name: String, text: String, tooltip: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.tooltip_text = tooltip
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.add_theme_font_size_override("font_size", 11)
	return button


## Replaces the visible queue. Entries are defensive copies of pending orders.
func set_entries(entries: Array, unit_label: String = "") -> void:
	_entries.clear()
	for raw: Variant in entries:
		if raw is Dictionary:
			_entries.append((raw as Dictionary).duplicate(true))
	_unit_label = unit_label.strip_edges()
	if _title != null:
		_refresh()


func get_entries() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for entry: Dictionary in _entries:
		copy.append(entry.duplicate(true))
	return copy


func is_showing() -> bool:
	return visible and not _entries.is_empty()


func get_chip_texts() -> Array[String]:
	var texts: Array[String] = []
	for index: int in range(_entries.size()):
		if index >= MAX_VISIBLE_CHIPS:
			break
		texts.append("%d %s" % [index + 1, describe_order(_entries[index])])
	return texts


func get_title_text() -> String:
	return _title.text if _title != null else ""


func get_cancel_button() -> Button:
	return _cancel_button


func get_clear_button() -> Button:
	return _clear_button


func get_chip_button(index: int) -> Button:
	if index < 0 or index >= _chips.size():
		return null
	return _chips[index]


func _refresh() -> void:
	visible = not _entries.is_empty()
	if not visible:
		_clear_chips()
		return
	var title: String = "Queue"
	if not _unit_label.is_empty():
		title = "Queue · %s" % _unit_label
	_title.text = title
	_clear_chips()
	var shown: int = mini(_entries.size(), MAX_VISIBLE_CHIPS)
	for index: int in range(shown):
		var chip := Button.new()
		chip.name = "QueueChip%d" % index
		chip.text = "%d %s" % [index + 1, describe_order(_entries[index])]
		chip.tooltip_text = "Click to cancel queued order %d" % (index + 1)
		chip.focus_mode = Control.FOCUS_NONE
		chip.mouse_filter = Control.MOUSE_FILTER_STOP
		chip.add_theme_font_size_override("font_size", 11)
		chip.pressed.connect(_on_chip_pressed.bind(index))
		_chips_row.add_child(chip)
		_chips.append(chip)
	_overflow_label.text = "+%d more" % (_entries.size() - shown) if _entries.size() > shown else ""
	_overflow_label.visible = _entries.size() > shown
	_cancel_button.disabled = false
	_clear_button.disabled = false


func _clear_chips() -> void:
	for chip: Button in _chips:
		if is_instance_valid(chip):
			if chip.get_parent() != null:
				chip.get_parent().remove_child(chip)
			chip.queue_free()
	_chips.clear()
	if _overflow_label != null:
		_overflow_label.text = ""
		_overflow_label.visible = false


func _on_chip_pressed(index: int) -> void:
	cancel_index_requested.emit(index)
