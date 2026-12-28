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
	for raw: Variant in hints:
		if raw is Dictionary:
			var hint: Dictionary = raw as Dictionary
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
	for token: String in _hint_text.split("   ", false):
		var label := Label.new()
		label.text = token
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_override("font", WarsOfZurnaTheme.font(&"strong"))
		label.add_theme_font_size_override("font_size", WarsOfZurnaTheme.scale_font_size(13))
		label.add_theme_color_override("font_color", Color(0.96, 0.90, 0.76, 1.0))
		_row.add_child(label)

