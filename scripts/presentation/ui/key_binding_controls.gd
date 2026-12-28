class_name KeyBindingControls
extends RefCounted
## Controls-tab presenter for key rebinding rows, toolbar and Reset all button.
##
## Generated live from [KeyBindingService] action specs and InputMap: one row
## per action with live key chips, a "Custom" tag when rebound, and a focusable
## Rebind button. Lives inside the Settings overlay's two Controls columns; the
## owner connects [signal rebind_requested] to its capture dialog.

signal rebind_requested(action: StringName)
signal keybinds_changed()
signal status_changed(text: String)

const CONTROLS_NOTE: String = "Right-click = context command (move, gather, attack, build, rally)"
const EDGE_PAN_NOTE: String = "Move cursor to screen edge"
const EDGE_PAN_STATE_NOTE: String = "On/Off in Settings"
const REBIND_HINT: String = "Select Rebind, then press a key. Esc cancels. Custom shows a changed binding."

const GROUP_SPECS: Array[Dictionary] = [
	{
		"name": KeyBindingService.GROUP_CAMERA,
		"column": 0,
		"notes": [{"label": "Edge pan", "after": &"camera_pan_right"}],
	},
	{"name": KeyBindingService.GROUP_SELECTION, "column": 1, "notes": []},
	{"name": KeyBindingService.GROUP_HERO, "column": 0, "notes": []},
	{
		"name": KeyBindingService.GROUP_MATCH,
		"column": 1,
		"notes": [],
		"note": CONTROLS_NOTE,
	},
]

var _key_boxes: Dictionary = {}
var _rebind_buttons: Dictionary = {}
var _rebound_tags: Dictionary = {}
var _status_label: Label = null
var _reset_all_button: Button = null


## Builds the toolbar and four control-group cards into [param left] and
## [param right]. Containers must already be empty.
func build(left: VBoxContainer, right: VBoxContainer) -> void:
	reset_refs()
	if left == null or right == null:
		return
	_build_toolbar(left)
	for spec: Dictionary in GROUP_SPECS:
		var column: VBoxContainer = right if int(spec.get("column", 0)) == 1 else left
		column.add_child(_build_group_card(spec))
	left.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	right.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	refresh_live()


## Drops references after the owner freed the tab containers' children.
func reset_refs() -> void:
	_key_boxes.clear()
	_rebind_buttons.clear()
	_rebound_tags.clear()
	_status_label = null
	_reset_all_button = null


func refresh_live() -> void:
	for action_variant: Variant in _key_boxes.keys():
		var action: StringName = action_variant as StringName
		var keys_box: HBoxContainer = _key_boxes[action] as HBoxContainer
		if keys_box == null or not is_instance_valid(keys_box):
			continue
		for child: Node in keys_box.get_children():
			keys_box.remove_child(child)
			child.queue_free()
		var labels: Array[String] = KeyBindingService.get_bound_keys(action)
		if labels.is_empty():
			labels.append("Unbound")
		for key_text: String in labels:
			keys_box.add_child(_make_key_chip(key_text))
		var tag: Label = _rebound_tags.get(action, null) as Label
		if tag != null and is_instance_valid(tag):
			tag.visible = KeyBindingService.is_rebound(action)


func get_rebind_button(action: StringName) -> Button:
	return _rebind_buttons.get(action, null) as Button


func get_reset_all_button() -> Button:
	return _reset_all_button


func get_status_text() -> String:
	return _status_label.text if _status_label != null else ""


func set_status_text(text: String) -> void:
	if _status_label != null:
		_status_label.text = text


## Restores the default binding of [param action], saves and refreshes chips.
func reset_keybind(action: StringName) -> bool:
	if not KeyBindingService.reset_action(action):
		return false
	KeyBindingService.save()
	refresh_live()
	var message: String = "%s reset to default." % KeyBindingService.get_action_label(action)
	set_status_text(message)
	status_changed.emit(message)
	keybinds_changed.emit()
	return true


## Restores every default binding, saves and refreshes chips.
func reset_all() -> bool:
	KeyBindingService.reset_all()
	KeyBindingService.save()
	refresh_live()
	var message: String = "All key bindings reset to defaults."
	set_status_text(message)
	status_changed.emit(message)
	keybinds_changed.emit()
	return true


## Grouped control data generated from live InputMap bindings.
static func collect_groups() -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	for spec: Dictionary in GROUP_SPECS:
		var group_name: String = String(spec["name"])
		var rows: Array[Dictionary] = []
		var notes_after: Dictionary = {}
		for manual: Dictionary in spec.get("notes", []) as Array:
			notes_after[manual.get("after", &"")] = manual
		for action: StringName in KeyBindingService.get_actions_in_group(group_name):
			rows.append({
				"label": KeyBindingService.get_action_label(action),
				"keys": KeyBindingService.get_bound_keys(action),
				"actions": [action] as Array[StringName],
			})
			if notes_after.has(action):
				rows.append(_make_manual_row(notes_after[action] as Dictionary))
		var group: Dictionary = {
			"name": group_name,
			"column": int(spec.get("column", 0)),
			"rows": rows,
		}
		if spec.has("note"):
			group["note"] = String(spec["note"])
		groups.append(group)
	return groups


## Flat list of every control row across all groups.
static func collect_flat_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for group: Dictionary in collect_groups():
		for row: Dictionary in group.get("rows", []) as Array:
			rows.append(row)
	return rows


static func _make_manual_row(manual: Dictionary) -> Dictionary:
	return {
		"label": String(manual["label"]),
		"kind": "note",
		"keys": [EDGE_PAN_NOTE, EDGE_PAN_STATE_NOTE] as Array[String],
		"actions": [] as Array[StringName],
	}


func _group_style() -> StyleBoxFlat:
	return WarsOfZurnaTheme.panel_box(
		Color(0.042, 0.056, 0.078, 0.82),
		Color(WarsOfZurnaTheme.BRASS.r, WarsOfZurnaTheme.BRASS.g, WarsOfZurnaTheme.BRASS.b, 0.22),
		8
	)


func _card_margin(inner: Control) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_bottom", 8)
	margin.add_child(inner)
	return margin


func _build_toolbar(left: VBoxContainer) -> void:
	var card := PanelContainer.new()
	card.name = "ControlsToolbar"
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_theme_stylebox_override("panel", _group_style())
	left.add_child(card)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 4)
	card.add_child(_card_margin(column))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)
	var hint := Label.new()
	hint.name = "RebindHintLabel"
	hint.text = REBIND_HINT
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.add_theme_color_override("font_color", Color(0.69, 0.75, 0.8, 0.92))
	hint.add_theme_font_size_override("font_size", WarsOfZurnaTheme.scale_font_size(12))
	row.add_child(hint)
	_reset_all_button = Button.new()
	_reset_all_button.name = "ResetAllBindingsButton"
	_reset_all_button.text = "Reset all bindings"
	_reset_all_button.focus_mode = Control.FOCUS_ALL
	_reset_all_button.custom_minimum_size = Vector2(
		WarsOfZurnaTheme.scale_size(130.0), WarsOfZurnaTheme.scale_size(30.0)
	)
	WarsOfZurnaTheme.apply_button_role(_reset_all_button, &"GhostButton", 12)
	_reset_all_button.pressed.connect(_on_reset_all_pressed)
	row.add_child(_reset_all_button)
	_status_label = Label.new()
	_status_label.name = "RebindStatusLabel"
	_status_label.text = "Bindings are saved automatically."
	_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_color_override("font_color", Color(0.925, 0.855, 0.686, 0.95))
	_status_label.add_theme_font_size_override("font_size", WarsOfZurnaTheme.scale_font_size(12))
	column.add_child(_status_label)


func _build_group_card(spec: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "ControlsGroup_%s" % String(spec["name"]).to_pascal_case()
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_theme_stylebox_override("panel", _group_style())
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	card.add_child(_card_margin(box))
	var title := Label.new()
	title.name = "GroupTitle"
	title.text = String(spec["name"])
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_color_override("font_color", Color(0.847, 0.722, 0.451, 1.0))
	title.add_theme_font_size_override("font_size", WarsOfZurnaTheme.scale_font_size(12))
	box.add_child(title)
	var notes_after: Dictionary = {}
	for manual: Dictionary in spec.get("notes", []) as Array:
		notes_after[manual.get("after", &"")] = manual
	for action: StringName in KeyBindingService.get_actions_in_group(String(spec["name"])):
		box.add_child(_build_action_row(action))
		if notes_after.has(action):
			box.add_child(_build_note_row(String((notes_after[action] as Dictionary).get("label", "Edge pan"))))
	var note: String = String(spec.get("note", ""))
	if not note.is_empty():
		var note_label := Label.new()
		note_label.name = "ContextNote"
		note_label.text = note
		note_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note_label.add_theme_color_override("font_color", Color(0.69, 0.75, 0.8, 0.9))
		note_label.add_theme_font_size_override("font_size", WarsOfZurnaTheme.scale_font_size(12))
		box.add_child(note_label)
	return card


func _make_action_label(text: String) -> Label:
	var label := Label.new()
	label.name = "ActionLabel"
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", Color(0.87, 0.89, 0.89, 0.96))
	label.add_theme_font_size_override("font_size", WarsOfZurnaTheme.scale_font_size(13))
	return label


func _build_note_row(label_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, WarsOfZurnaTheme.scale_size(26.0))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	row.add_child(_make_action_label(label_text))
	var note := Label.new()
	note.name = "NoteLabel"
	note.text = "%s · %s" % [EDGE_PAN_NOTE, EDGE_PAN_STATE_NOTE]
	note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note.add_theme_color_override("font_color", Color(0.66, 0.72, 0.79, 0.92))
	note.add_theme_font_size_override("font_size", WarsOfZurnaTheme.scale_font_size(12))
	row.add_child(note)
	return row


func _build_action_row(action: StringName) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, WarsOfZurnaTheme.scale_size(26.0))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	row.add_child(_make_action_label(KeyBindingService.get_action_label(action)))
	var keys_box := HBoxContainer.new()
	keys_box.name = "Keys"
	keys_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	keys_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	keys_box.add_theme_constant_override("separation", 4)
	row.add_child(keys_box)
	var tag := Label.new()
	tag.name = "Rebound_%s" % String(action)
	tag.text = "Custom"
	tag.visible = false
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_theme_color_override("font_color", WarsOfZurnaTheme.GOLD)
	tag.add_theme_font_size_override("font_size", WarsOfZurnaTheme.scale_font_size(10))
	row.add_child(tag)
	var button := Button.new()
	button.name = "Rebind_%s" % String(action)
	button.text = "Rebind"
	button.focus_mode = Control.FOCUS_ALL
	button.custom_minimum_size = Vector2(
		WarsOfZurnaTheme.scale_size(66.0), WarsOfZurnaTheme.scale_size(24.0)
	)
	button.tooltip_text = "Rebind %s" % KeyBindingService.get_action_label(action)
	WarsOfZurnaTheme.apply_button_role(button, &"GhostButton", 11)
	button.pressed.connect(_on_rebind_pressed.bind(action))
	row.add_child(button)
	_key_boxes[action] = keys_box
	_rebind_buttons[action] = button
	_rebound_tags[action] = tag
	return row


func _make_key_chip(text: String) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := WarsOfZurnaTheme.panel_box(
		Color(0.03, 0.045, 0.065, 0.96), Color(0.78, 0.635, 0.353, 0.4), 4
	)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 1.0
	style.content_margin_bottom = 2.0
	chip.add_theme_stylebox_override("panel", style)
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", Color(0.925, 0.855, 0.686, 1.0))
	label.add_theme_font_size_override("font_size", WarsOfZurnaTheme.scale_font_size(12))
	chip.add_child(label)
	return chip


func _on_rebind_pressed(action: StringName) -> void:
	rebind_requested.emit(action)


func _on_reset_all_pressed() -> void:
	reset_all()
