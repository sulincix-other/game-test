class_name ControllerHintBar
extends Control
## Bottom-centre controller glyph hint bar shared by menus, overlays and lobby.
##
## Hidden during keyboard/mouse play and shown automatically as soon as any
## joypad button or stick motion arrives, so gamepad players always see the
## active mapping ("D-pad Navigate", "A Select", "B Back"). Presentation-only:
## it never handles input or changes focus; the InputMap actions do the work.

const NODE_NAME: String = "ControllerHintBar"
const BAR_HEIGHT: float = 44.0

static var _last_input_was_gamepad: bool = false

var _bar: PanelContainer = null
var _row: HBoxContainer = null
var _hint_text: String = ""
var _hint_entries: Array[Dictionary] = []
var _gamepad_active: bool = false
var _enabled: bool = true
var _forced_visible: bool = false


## Adds (or returns the existing) hint bar on [param root] with [param hints]
## entries shaped {"glyph": "A", "label": "Select"}.
static func attach(root: Control, hints: Array) -> ControllerHintBar:
	if root == null:
		return null
	var existing: ControllerHintBar = root.get_node_or_null(NODE_NAME) as ControllerHintBar
	if existing != null:
		existing.set_hints(hints)
		return existing
	var bar := ControllerHintBar.new()
	bar.name = NODE_NAME
	bar.set_hints(hints)
	root.add_child(bar)
	# Centred pill above the bottom safe edge instead of a full-width strip so
	# it never covers corner HUD widgets (minimap, resource column) when the
	# parent is a gameplay screen.
	bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bar.offset_left = -260.0
	bar.offset_right = 260.0
	bar.offset_top = -BAR_HEIGHT - 8.0
	bar.offset_bottom = -8.0
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	return bar


## Standard controller hint rows (D-pad/stick navigate, A select, B back).
static func standard_hints(include_extra: Array = []) -> Array:
	var hints: Array = [
		{"glyph": "D-pad", "label": "Navigate"},
		{"glyph": "A", "label": "Select"},
		{"glyph": "B", "label": "Back"},
	]
	for extra: Variant in include_extra:
		if extra is Dictionary:
			hints.append(extra)
	return hints


## True when the most recent detected input device was a gamepad.
static func is_gamepad_last_input() -> bool:
	return _last_input_was_gamepad


## Resets the remembered device (tests only).
static func reset_device_memory() -> void:
	_last_input_was_gamepad = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = WarsOfZurnaTheme.get_theme()
	if not theme.changed.is_connected(_rebuild_row_from_text):
		theme.changed.connect(_rebuild_row_from_text)
	_build()
	_refresh_visibility()


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		if (event as InputEventJoypadButton).pressed:
			_set_gamepad_active(true)
	elif event is InputEventJoypadMotion:
		if absf((event as InputEventJoypadMotion).axis_value) > 0.4:
			_set_gamepad_active(true)
	elif event is InputEventKey or event is InputEventMouseButton:
		if event.is_pressed():
			_set_gamepad_active(false)


## Replaces the hint rows and rebuilds the chips.
func set_hints(hints: Array) -> void:
	var labels: Array[String] = []
	_hint_entries.clear()
	for raw: Variant in hints:
		if raw is Dictionary:
			var hint: Dictionary = raw as Dictionary
			_hint_entries.append(hint.duplicate(true))
			labels.append("[%s] %s" % [str(hint.get("glyph", "")), str(hint.get("label", ""))])
	_hint_text = "   ".join(labels)
	if _row != null:
		_rebuild_row_from_text()


## Plain-text form of the current hints (tests/tooltips).
func get_hint_text() -> String:
	return _hint_text


## Adopts the last remembered input device (called by overlays when they open).
func sync_with_last_input() -> void:
	_set_gamepad_active(_last_input_was_gamepad)


## Shows the bar regardless of the detected device (screenshots/tests only).
func force_visible(active: bool) -> void:
	_forced_visible = active
	_refresh_visibility()


## True when the bar is currently visible.
func is_hint_visible() -> bool:
	return visible


func _set_gamepad_active(active: bool) -> void:
	_gamepad_active = active
	_last_input_was_gamepad = active
	_refresh_visibility()


func _refresh_visibility() -> void:
	visible = _enabled and (_gamepad_active or _forced_visible)


func _build() -> void:
	if _bar != null:
		return
	_bar = PanelContainer.new()
	_bar.name = "Bar"
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = WarsOfZurnaTheme.panel_box(
		Color(0.035, 0.048, 0.068, 0.92),
		Color(WarsOfZurnaTheme.BRASS.r, WarsOfZurnaTheme.BRASS.g, WarsOfZurnaTheme.BRASS.b, 0.65),
		16, 1, 6, 2.0
	)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 3.0
	style.content_margin_bottom = 3.0
	_bar.add_theme_stylebox_override("panel", style)
	add_child(_bar)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_bar.add_child(center)
	_row = HBoxContainer.new()
	_row.name = "Hints"
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_theme_constant_override("separation", 16)
	center.add_child(_row)
	_rebuild_row_from_text()


func _rebuild_row_from_text() -> void:
	if _row == null:
		return
	for child: Node in _row.get_children():
		_row.remove_child(child)
		child.queue_free()
	if _hint_entries.is_empty() and not _hint_text.is_empty():
		var parts: PackedStringArray = _hint_text.split("   ", false)
		for token: String in parts:
			var raw: String = token.strip_edges()
			if raw.begins_with("[") and raw.contains("]"):
				var split_at: int = raw.find("]")
				_add_hint_chip(raw.substr(1, split_at - 1), raw.substr(split_at + 1).strip_edges())
			else:
				_add_hint_chip("", raw)
		return
	for entry: Dictionary in _hint_entries:
		_add_hint_chip(str(entry.get("glyph", "")), str(entry.get("label", "")), StringName(str(entry.get("icon", &""))))


func _add_hint_chip(glyph_text: String, caption: String, icon_override: StringName = &"") -> void:
	var chip := HBoxContainer.new()
	chip.name = "HintChip"
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_theme_constant_override("separation", 5)
	var glyph_key: StringName = icon_override if icon_override != &"" else _icon_for_caption(caption)
	if glyph_text.is_empty() and glyph_key != &"":
		chip.add_child(UiIconHelper.make_icon(glyph_key, 17))
	if not glyph_text.is_empty():
		var cap := PanelContainer.new()
		cap.name = "KeyCap"
		cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style: StyleBoxFlat = WarsOfZurnaTheme.panel_box(
			Color(0.12, 0.095, 0.06, 0.96), Color(0.86, 0.74, 0.46, 0.62), 4, 1
		)
		style.content_margin_left = 6.0
		style.content_margin_right = 6.0
		style.content_margin_top = 1.0
		style.content_margin_bottom = 1.0
		cap.add_theme_stylebox_override("panel", style)
		var glyph_label := Label.new()
		glyph_label.name = "KeyGlyph"
		glyph_label.text = glyph_text
		glyph_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		glyph_label.add_theme_font_override("font", WarsOfZurnaTheme.font(&"strong"))
		glyph_label.add_theme_font_size_override("font_size", WarsOfZurnaTheme.scale_font_size(11))
		glyph_label.add_theme_color_override("font_color", Color(0.98, 0.90, 0.70, 1.0))
		cap.add_child(glyph_label)
		chip.add_child(cap)
		if glyph_key != &"":
			chip.add_child(UiIconHelper.make_icon(glyph_key, 17))
	if not caption.is_empty():
		var label := Label.new()
		label.name = "HintLabel"
		label.text = caption
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_override("font", WarsOfZurnaTheme.font(&"strong"))
		label.add_theme_font_size_override("font_size", WarsOfZurnaTheme.scale_font_size(12))
		label.add_theme_color_override("font_color", Color(0.96, 0.90, 0.76, 1.0))
		chip.add_child(label)
	_row.add_child(chip)


static func _icon_for_caption(caption: String) -> StringName:
	match caption.strip_edges().to_lower():
		"navigate":
			return &"ui.controls"
		"select":
			return &"ui.check"
		"back":
			return &"ui.back"
		"adjust":
			return &"ui.gear"
		"next":
			return &"ui.chevron_right"
	return &""

