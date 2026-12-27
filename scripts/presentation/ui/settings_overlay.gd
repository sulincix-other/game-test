class_name SettingsOverlay
extends CanvasLayer
## Shared modal Settings overlay used by the main menu and the skirmish match.
##
## Presentation-only: every change goes through [GameSettings] (validate,
## apply, save) and the overlay reflects the stored values. The Controls tab is
## generated live from InputMap so key labels never drift from the bindings.

signal closed()
signal setting_changed(key: StringName, value: Variant)

const TAB_GAME: StringName = &"game"
const TAB_CONTROLS: StringName = &"controls"
const SLIDER_MIN: float = 0.5
const SLIDER_MAX: float = 2.0
const SLIDER_STEP: float = 0.05
const VOLUME_MIN: float = 0.0
const VOLUME_MAX: float = 100.0
const VOLUME_STEP: float = 1.0
const HELPER_CONTROLS_CARD: String = "Persistent control hints in the top-right of the skirmish HUD"
const CONTROLS_NOTE: String = "Right-click = context command (move, gather, attack, build, rally)"
const EDGE_PAN_NOTE: String = "Move cursor to screen edge"
const EDGE_PAN_STATE_NOTE: String = "On/Off in Settings"

const HELPER_AUTO_ATTACK: String = "Idle soldiers engage enemy units within vision."
const HELPER_FOG_OF_WAR: String = "Hide areas outside your vision; explored ground stays dimmed."
const HELPER_FOG_EXPLORED: String = "Reveal the whole map at start (enemies still need vision)."
const MATCH_RULES_NOTE: String = "Match rules apply when the next match starts."

const TOGGLE_KEYS: Array[StringName] = [
	&"vsync_enabled", &"camera_edge_pan", &"show_controls_in_match", &"start_hud_visible",
	&"auto_attack_enabled", &"fog_of_war_enabled", &"fog_start_explored",
]
const SLIDER_KEYS: Array[StringName] = [
	&"camera_pan_speed", &"camera_zoom_speed", &"camera_rotate_speed",
]
const VOLUME_KEYS: Array[StringName] = [
	&"master_volume", &"music_volume", &"sfx_volume",
]

const GAME_GROUPS: Array[Dictionary] = [
	{
		"title": "DISPLAY",
		"column": 0,
		"rows": [
			{"key": &"window_mode", "kind": "segmented", "label": "Window mode"},
			{"key": &"vsync_enabled", "kind": "toggle", "label": "VSync"},
		],
	},
	{
		"title": "CAMERA",
		"column": 0,
		"rows": [
			{"key": &"camera_pan_speed", "kind": "slider", "label": "Pan speed"},
			{"key": &"camera_edge_pan", "kind": "toggle", "label": "Edge pan"},
			{"key": &"camera_zoom_speed", "kind": "slider", "label": "Zoom speed"},
			{"key": &"camera_rotate_speed", "kind": "slider", "label": "Rotate speed"},
		],
	},
	{
		"title": "AUDIO",
		"column": 0,
		"rows": [
			{"key": &"master_volume", "kind": "volume", "label": "Master volume"},
			{"key": &"music_volume", "kind": "volume", "label": "Music volume"},
			{"key": &"sfx_volume", "kind": "volume", "label": "SFX volume"},
		],
	},
	{
		"title": "INTERFACE",
		"column": 1,
		"rows": [
			{
				"key": &"show_controls_in_match",
				"kind": "toggle",
				"label": "Show controls card in match",
				"helper": HELPER_CONTROLS_CARD,
			},
			{"key": &"start_hud_visible", "kind": "toggle", "label": "Start match with HUD visible"},
		],
	},
	{
		"title": "MATCH RULES",
		"column": 1,
		"note": MATCH_RULES_NOTE,
		"rows": [
			{
				"key": &"auto_attack_enabled",
				"kind": "toggle",
				"label": "Auto-attack",
				"helper": HELPER_AUTO_ATTACK,
			},
			{
				"key": &"fog_of_war_enabled",
				"kind": "toggle",
				"label": "Fog of war",
				"helper": HELPER_FOG_OF_WAR,
			},
			{
				"key": &"fog_start_explored",
				"kind": "toggle",
				"label": "Map starts explored",
				"helper": HELPER_FOG_EXPLORED,
			},
		],
	},
]

const CONTROLS_GROUPS: Array[Dictionary] = [
	{
		"name": "CAMERA",
		"column": 0,
		"rows": [
			{"label": "Pan up", "actions": [&"camera_pan_up"]},
			{"label": "Pan down", "actions": [&"camera_pan_down"]},
			{"label": "Pan left", "actions": [&"camera_pan_left"]},
			{"label": "Pan right", "actions": [&"camera_pan_right"]},
			{"label": "Edge pan", "kind": "note", "keys": [EDGE_PAN_NOTE, EDGE_PAN_STATE_NOTE]},
			{"label": "Drag pan", "actions": [&"camera_drag"]},
			{"label": "Zoom", "actions": [&"camera_zoom_in", &"camera_zoom_out"]},
			{"label": "Rotate", "actions": [&"camera_rotate_left", &"camera_rotate_right"]},
			{"label": "Focus selection", "actions": [&"focus_selection"]},
		],
	},
	{
		"name": "SELECTION & ORDERS",
		"column": 1,
		"rows": [
			{"label": "Select", "actions": [&"select"]},
			{"label": "Add / remove unit", "actions": [&"add_to_selection"]},
			{"label": "Command", "actions": [&"command"]},
			{"label": "Queue order", "actions": [&"queue_order"]},
			{"label": "Attack-move", "actions": [&"attack_move"]},
			{"label": "Stop", "actions": [&"stop"]},
			{"label": "Cycle stance", "actions": [&"cycle_stance"]},
			{"label": "Build menu", "actions": [&"toggle_build_menu"]},
			{"label": "Group 1", "actions": [&"group_1"]},
			{"label": "Group 2", "actions": [&"group_2"]},
			{"label": "Group 3", "actions": [&"group_3"]},
			{"label": "Group 4", "actions": [&"group_4"]},
			{"label": "Group 5", "actions": [&"group_5"]},
		],
	},
	{
		"name": "MATCH & HUD",
		"column": 0,
		"note": CONTROLS_NOTE,
		"rows": [
			{"label": "Cancel action / Menu", "actions": [&"cancel_action"]},
			{"label": "Hide / show HUD", "actions": [&"toggle_hud"]},
			{"label": "Restart / new skirmish", "actions": [&"restart_match"]},
		],
	},
]

## When false the parent (SkirmishMatch) handles Esc itself; standalone overlays
## (main menu) still close on ui_cancel out of the box.
var handle_cancel_input: bool = true

var _open: bool = false
var _active_tab: StringName = TAB_GAME
var _built: bool = false
var _toggles: Dictionary = {}
var _sliders: Dictionary = {}
var _value_labels: Dictionary = {}
var _window_buttons: Dictionary = {}
var _setting_rows: Dictionary = {}
var _controls_groups_cache: Array[Dictionary] = []

@onready var _root: Control = $Root
@onready var _game_tab: ScrollContainer = %GameTab
@onready var _controls_tab: ScrollContainer = %ControlsTab
@onready var _game_groups: VBoxContainer = %GameGroups
@onready var _game_groups_right: VBoxContainer = %GameGroupsRight
@onready var _controls_left: VBoxContainer = %ControlsLeftColumn
@onready var _controls_right: VBoxContainer = %ControlsRightColumn
@onready var _game_tab_button: Button = %GameTabButton
@onready var _controls_tab_button: Button = %ControlsTabButton
@onready var _close_button: Button = %CloseButton
@onready var _reset_button: Button = %ResetButton
@onready var _done_button: Button = %DoneButton


func _ready() -> void:
	_ensure_built()
	visible = _open


func _input(event: InputEvent) -> void:
	if not _open or not handle_cancel_input:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("cancel_action"):
		close()
		get_viewport().set_input_as_handled()


# --- Public API ---------------------------------------------------------------

func open(tab: StringName = TAB_GAME) -> void:
	_ensure_built()
	_refresh_from_settings()
	select_tab(tab)
	_open = true
	visible = true
	if _game_tab_button != null:
		_game_tab_button.grab_focus()


func close() -> void:
	_ensure_built()
	var was_open: bool = _open
	_open = false
	visible = false
	if was_open:
		closed.emit()


func is_open() -> bool:
	return _open


func select_tab(tab: StringName) -> void:
	_ensure_built()
	var normalized: StringName = StringName(str(tab))
	if normalized != TAB_CONTROLS:
		normalized = TAB_GAME
	_active_tab = normalized
	if _game_tab != null:
		_game_tab.visible = _active_tab == TAB_GAME
	if _controls_tab != null:
		_controls_tab.visible = _active_tab == TAB_CONTROLS
	if _game_tab_button != null:
		_game_tab_button.set_pressed_no_signal(_active_tab == TAB_GAME)
	if _controls_tab_button != null:
		_controls_tab_button.set_pressed_no_signal(_active_tab == TAB_CONTROLS)


func get_active_tab() -> StringName:
	return _active_tab


## Grouped control scheme generated from InputMap. Every row carries its label,
## the formatted key labels and the source action names.
func get_controls_groups() -> Array[Dictionary]:
	return _collect_controls_groups()


## Flat list of every control row across all groups (label + keys + actions).
func get_control_rows_flat() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for group: Dictionary in _collect_controls_groups():
		for row: Dictionary in group.get("rows", []) as Array:
			rows.append(row)
	return rows


func get_overlay_root() -> Control:
	return _root


func get_close_button() -> Button:
	return _close_button


func get_tab_button(tab: StringName) -> Button:
	return _controls_tab_button if StringName(str(tab)) == TAB_CONTROLS else _game_tab_button


func get_setting_control(key: StringName) -> Control:
	return _setting_rows.get(key, null) as Control


## Presses a toggle/segmented setting through the same path as the UI.
func press_setting(key: StringName) -> bool:
	_ensure_built()
	if key == &"window_mode":
		var current: int = int(GameSettings.get_value(&"window_mode"))
		var next_mode: int = (
			GameSettings.WINDOW_MODE_FULLSCREEN
			if current == GameSettings.WINDOW_MODE_WINDOWED
			else GameSettings.WINDOW_MODE_WINDOWED
		)
		return _apply_setting(&"window_mode", next_mode)
	if TOGGLE_KEYS.has(key):
		return _apply_setting(key, not bool(GameSettings.get_value(key)))
	return false


## Sets a camera or volume slider (clamped by GameSettings) and applies it live.
func set_slider_value(key: StringName, value: float) -> bool:
	_ensure_built()
	if not SLIDER_KEYS.has(key) and not VOLUME_KEYS.has(key):
		return false
	return _apply_setting(key, value)


# --- Settings flow ------------------------------------------------------------

func _apply_setting(key: StringName, value: Variant) -> bool:
	if not GameSettings.set_value(key, value):
		return false
	var stored: Variant = GameSettings.get_value(key)
	GameSettings.apply_to_engine()
	GameSettings.save_settings(GameSettings.get_save_path())
	_refresh_from_settings()
	setting_changed.emit(key, stored)
	return true


func _refresh_from_settings() -> void:
	if not _built:
		return
	for key: StringName in TOGGLE_KEYS:
		var button: Button = _toggles.get(key, null) as Button
		if button == null:
			continue
		var enabled: bool = bool(GameSettings.get_value(key))
		button.set_pressed_no_signal(enabled)
		button.text = "On" if enabled else "Off"
		_apply_toggle_style(button, enabled)
	for key: StringName in SLIDER_KEYS:
		var slider: HSlider = _sliders.get(key, null) as HSlider
		var value_label: Label = _value_labels.get(key, null) as Label
		var value: float = float(GameSettings.get_value(key))
		if slider != null:
			slider.set_value_no_signal(clampf(value, SLIDER_MIN, SLIDER_MAX))
		if value_label != null:
			value_label.text = "×%.2f" % value
	for key: StringName in VOLUME_KEYS:
		var volume_slider: HSlider = _sliders.get(key, null) as HSlider
		var volume_label: Label = _value_labels.get(key, null) as Label
		var volume: float = float(GameSettings.get_value(key))
		if volume_slider != null:
			volume_slider.set_value_no_signal(clampf(volume, VOLUME_MIN, VOLUME_MAX))
		if volume_label != null:
			volume_label.text = "%d%%" % int(roundf(volume))
	var mode: int = int(GameSettings.get_value(&"window_mode"))
	for mode_key: Variant in _window_buttons.keys():
		var mode_button: Button = _window_buttons[mode_key] as Button
		if mode_button != null:
			mode_button.set_pressed_no_signal(int(mode_key) == mode)


# --- UI construction ----------------------------------------------------------

func _ensure_built() -> void:
	if _built or not is_node_ready():
		return
	_built = true
	_style_chrome()
	_build_game_tab()
	_build_controls_tab()
	_close_button.pressed.connect(close)
	_done_button.pressed.connect(close)
	_reset_button.pressed.connect(_on_reset_pressed)
	_game_tab_button.pressed.connect(func() -> void: select_tab(TAB_GAME))
	_controls_tab_button.pressed.connect(func() -> void: select_tab(TAB_CONTROLS))
	_refresh_from_settings()
	select_tab(_active_tab)


func _style_chrome() -> void:
	var secondary := _make_button_style(
		Color(0.092, 0.12, 0.16, 1.0), Color(0.78, 0.635, 0.353, 0.45), 6, 18, 8, 18, 8
	)
	var secondary_hover := _make_button_style(
		Color(0.13, 0.17, 0.22, 1.0), Color(0.86, 0.72, 0.44, 0.85), 6, 18, 8, 18, 8
	)
	var secondary_pressed := _make_button_style(
		Color(0.075, 0.098, 0.13, 1.0), Color(0.9, 0.78, 0.5, 0.9), 6, 18, 8, 18, 8
	)
	var focus := _make_outline_style(Color(0.98, 0.88, 0.62, 0.9), 7, 2)
	for button: Button in [_reset_button]:
		button.add_theme_stylebox_override("normal", secondary)
		button.add_theme_stylebox_override("hover", secondary_hover)
		button.add_theme_stylebox_override("pressed", secondary_pressed)
		button.add_theme_stylebox_override("focus", focus)
		button.add_theme_color_override("font_color", Color(0.88, 0.86, 0.8, 0.96))
		button.add_theme_color_override("font_hover_color", Color(0.98, 0.93, 0.8, 1.0))
		button.add_theme_color_override("font_pressed_color", Color(0.96, 0.88, 0.68, 1.0))
		button.add_theme_color_override("font_focus_color", Color(0.96, 0.9, 0.76, 1.0))
		button.add_theme_font_size_override("font_size", 14)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP


func _build_game_tab() -> void:
	for group_spec: Dictionary in GAME_GROUPS:
		var target_column: VBoxContainer = (
			_game_groups_right if int(group_spec.get("column", 0)) == 1 else _game_groups
		)
		var card := PanelContainer.new()
		card.name = "Group_%s" % String(group_spec["title"]).capitalize().replace(" ", "")
		card.mouse_filter = Control.MOUSE_FILTER_PASS
		card.add_theme_stylebox_override("panel", _make_group_style())
		var margin := MarginContainer.new()
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_theme_constant_override("margin_left", 16)
		margin.add_theme_constant_override("margin_top", 9)
		margin.add_theme_constant_override("margin_right", 16)
		margin.add_theme_constant_override("margin_bottom", 10)
		card.add_child(margin)
		var column := VBoxContainer.new()
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_theme_constant_override("separation", 3)
		margin.add_child(column)
		var title := Label.new()
		title.name = "GroupTitle"
		title.text = String(group_spec["title"])
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title.add_theme_color_override("font_color", Color(0.847, 0.722, 0.451, 1.0))
		title.add_theme_font_size_override("font_size", 12)
		column.add_child(title)
		for row_spec: Dictionary in group_spec["rows"] as Array:
			column.add_child(_build_game_row(row_spec))
		var group_note: String = String(group_spec.get("note", ""))
		if not group_note.is_empty():
			var note_label := Label.new()
			note_label.name = "GroupNote"
			note_label.text = group_note
			note_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			note_label.add_theme_color_override("font_color", Color(0.64, 0.7, 0.76, 0.92))
			note_label.add_theme_font_size_override("font_size", 12)
			column.add_child(note_label)
		target_column.add_child(card)
	_game_groups.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_game_groups_right.size_flags_vertical = Control.SIZE_SHRINK_BEGIN


func _build_game_row(spec: Dictionary) -> Control:
	var key: StringName = spec["key"] as StringName
	var kind: String = String(spec["kind"])
	var row := VBoxContainer.new()
	row.name = "Row_%s" % String(key)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_theme_constant_override("separation", 1)
	var line := HBoxContainer.new()
	line.custom_minimum_size = Vector2(0, 34)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 14)
	row.add_child(line)
	var label := Label.new()
	label.name = "Label"
	label.text = String(spec["label"])
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", Color(0.89, 0.9, 0.88, 0.97))
	label.add_theme_font_size_override("font_size", 15)
	line.add_child(label)
	_setting_rows[key] = row
	match kind:
		"slider":
			_add_slider_control(line, key)
		"volume":
			_add_volume_control(line, key)
		"segmented":
			_add_segmented_control(line, key)
		_:
			_add_toggle_control(line, key)
	if spec.has("helper"):
		var helper := Label.new()
		helper.name = "Helper"
		helper.text = String(spec["helper"])
		helper.mouse_filter = Control.MOUSE_FILTER_IGNORE
		helper.add_theme_color_override("font_color", Color(0.64, 0.7, 0.76, 0.92))
		helper.add_theme_font_size_override("font_size", 12)
		row.add_child(helper)
		# Breathing room so the next row reads as a separate setting.
		var helper_gap := Control.new()
		helper_gap.name = "HelperGap"
		helper_gap.custom_minimum_size = Vector2(0, 6)
		helper_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(helper_gap)
	return row


func _add_slider_control(line: HBoxContainer, key: StringName) -> void:
	var slider := HSlider.new()
	slider.name = "Slider_%s" % String(key)
	slider.custom_minimum_size = Vector2(300, 22)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.min_value = SLIDER_MIN
	slider.max_value = SLIDER_MAX
	slider.step = SLIDER_STEP
	slider.value = float(GameSettings.get_value(key))
	slider.focus_mode = Control.FOCUS_ALL
	_style_slider(slider)
	slider.value_changed.connect(func(value: float) -> void: _on_slider_changed(key, value))
	line.add_child(slider)
	_sliders[key] = slider
	var value_label := Label.new()
	value_label.name = "Value_%s" % String(key)
	value_label.custom_minimum_size = Vector2(54, 0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	value_label.text = "×%.2f" % slider.value
	value_label.add_theme_color_override("font_color", Color(0.925, 0.855, 0.686, 1.0))
	value_label.add_theme_font_size_override("font_size", 14)
	line.add_child(value_label)
	_value_labels[key] = value_label


func _add_volume_control(line: HBoxContainer, key: StringName) -> void:
	var slider := HSlider.new()
	slider.name = "Slider_%s" % String(key)
	slider.custom_minimum_size = Vector2(300, 22)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.min_value = VOLUME_MIN
	slider.max_value = VOLUME_MAX
	slider.step = VOLUME_STEP
	slider.value = float(GameSettings.get_value(key))
	slider.focus_mode = Control.FOCUS_ALL
	_style_slider(slider)
	slider.value_changed.connect(func(value: float) -> void: _on_volume_changed(key, value))
	line.add_child(slider)
	_sliders[key] = slider
	var value_label := Label.new()
	value_label.name = "Value_%s" % String(key)
	value_label.custom_minimum_size = Vector2(54, 0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	value_label.text = "%d%%" % int(roundf(slider.value))
	value_label.add_theme_color_override("font_color", Color(0.925, 0.855, 0.686, 1.0))
	value_label.add_theme_font_size_override("font_size", 14)
	line.add_child(value_label)
	_value_labels[key] = value_label


func _add_segmented_control(line: HBoxContainer, key: StringName) -> void:
	var segment := HBoxContainer.new()
	segment.name = "Segment_%s" % String(key)
	segment.mouse_filter = Control.MOUSE_FILTER_IGNORE
	segment.add_theme_constant_override("separation", 4)
	line.add_child(segment)
	var group := ButtonGroup.new()
	var labels: Dictionary = {0: "Windowed", 1: "Fullscreen"}
	for mode: int in [GameSettings.WINDOW_MODE_WINDOWED, GameSettings.WINDOW_MODE_FULLSCREEN]:
		var button := Button.new()
		button.name = "WindowedButton" if mode == 0 else "FullscreenButton"
		button.custom_minimum_size = Vector2(112, 30)
		button.focus_mode = Control.FOCUS_ALL
		button.toggle_mode = true
		button.button_group = group
		button.text = String(labels[mode])
		button.add_theme_font_size_override("font_size", 13)
		_style_segment_button(button)
		button.pressed.connect(func() -> void: _on_window_mode_pressed(mode))
		segment.add_child(button)
		_window_buttons[mode] = button


func _add_toggle_control(line: HBoxContainer, key: StringName) -> void:
	var button := Button.new()
	button.name = "Toggle_%s" % String(key)
	button.custom_minimum_size = Vector2(78, 30)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.focus_mode = Control.FOCUS_ALL
	button.toggle_mode = true
	button.text = "Off"
	button.add_theme_font_size_override("font_size", 13)
	button.pressed.connect(func() -> void: _on_toggle_pressed(key))
	line.add_child(button)
	_toggles[key] = button

func _build_controls_tab() -> void:
	_controls_groups_cache = _collect_controls_groups()
	for group: Dictionary in _controls_groups_cache:
		var column: VBoxContainer = (
			_controls_right if int(group.get("column", 0)) == 1 else _controls_left
		)
		var card := PanelContainer.new()
		card.name = "ControlsGroup_%s" % String(group["name"]).to_pascal_case()
		card.mouse_filter = Control.MOUSE_FILTER_PASS
		card.add_theme_stylebox_override("panel", _make_group_style())
		var margin := MarginContainer.new()
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_theme_constant_override("margin_left", 16)
		margin.add_theme_constant_override("margin_top", 9)
		margin.add_theme_constant_override("margin_right", 16)
		margin.add_theme_constant_override("margin_bottom", 10)
		card.add_child(margin)
		var box := VBoxContainer.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_theme_constant_override("separation", 3)
		margin.add_child(box)
		var title := Label.new()
		title.name = "GroupTitle"
		title.text = String(group["name"])
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title.add_theme_color_override("font_color", Color(0.847, 0.722, 0.451, 1.0))
		title.add_theme_font_size_override("font_size", 12)
		box.add_child(title)
		for row: Dictionary in group.get("rows", []) as Array:
			box.add_child(_build_control_row(row))
		var note: String = String(group.get("note", ""))
		if not note.is_empty():
			var note_label := Label.new()
			note_label.name = "ContextNote"
			note_label.text = note
			note_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			note_label.add_theme_color_override("font_color", Color(0.69, 0.75, 0.8, 0.9))
			note_label.add_theme_font_size_override("font_size", 12)
			box.add_child(note_label)
		column.add_child(card)
	# The left column defines the natural content height; the right column and
	# its card stretch to that height so both columns end on the same baseline
	# without leaving dead space inside the taller left-hand cards.
	_controls_left.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_controls_right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if _controls_right.get_child_count() > 0:
		var right_card: Control = _controls_right.get_child(0) as Control
		if right_card != null:
			right_card.size_flags_vertical = Control.SIZE_EXPAND_FILL


func _build_control_row(row_spec: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, 23)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	var label := Label.new()
	label.name = "ActionLabel"
	label.text = String(row_spec["label"])
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", Color(0.87, 0.89, 0.89, 0.96))
	label.add_theme_font_size_override("font_size", 13)
	row.add_child(label)
	if String(row_spec.get("kind", "")) == "note":
		var note := Label.new()
		note.name = "NoteLabel"
		note.text = "%s · %s" % [EDGE_PAN_NOTE, EDGE_PAN_STATE_NOTE]
		note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		note.mouse_filter = Control.MOUSE_FILTER_IGNORE
		note.add_theme_color_override("font_color", Color(0.66, 0.72, 0.79, 0.92))
		note.add_theme_font_size_override("font_size", 12)
		row.add_child(note)
		return row
	var keys_box := HBoxContainer.new()
	keys_box.name = "Keys"
	keys_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	keys_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	keys_box.add_theme_constant_override("separation", 4)
	row.add_child(keys_box)
	for key_text: String in row_spec.get("keys", []) as Array:
		keys_box.add_child(_make_key_chip(key_text))
	return row


func _make_key_chip(text: String) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_theme_stylebox_override(
		"panel",
		_make_button_style(Color(0.03, 0.045, 0.065, 0.96), Color(0.78, 0.635, 0.353, 0.4), 4, 8, 1, 8, 2)
	)
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", Color(0.925, 0.855, 0.686, 1.0))
	label.add_theme_font_size_override("font_size", 12)
	chip.add_child(label)
	return chip


# --- Control data from InputMap -----------------------------------------------

func _collect_controls_groups() -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	for spec: Dictionary in CONTROLS_GROUPS:
		var rows: Array[Dictionary] = []
		for row_spec: Dictionary in spec["rows"] as Array:
			var row: Dictionary = {"label": String(row_spec["label"]), "keys": [], "actions": []}
			if row_spec.has("kind"):
				row["kind"] = String(row_spec["kind"])
			var actions: Array = row_spec.get("actions", []) as Array
			if actions.is_empty():
				var manual_keys: Array[String] = []
				for key_text: Variant in row_spec.get("keys", []) as Array:
					manual_keys.append(String(key_text))
				row["keys"] = manual_keys
			else:
				var labels: Array[String] = []
				var action_names: Array[StringName] = []
				for action: Variant in actions:
					var action_name: StringName = StringName(str(action))
					action_names.append(action_name)
					for key_label: String in get_action_key_labels(action_name):
						if not labels.has(key_label):
							labels.append(key_label)
				row["keys"] = labels
				row["actions"] = action_names
			rows.append(row)
		var group: Dictionary = {
			"name": String(spec["name"]),
			"column": int(spec.get("column", 0)),
			"rows": rows,
		}
		if spec.has("note"):
			group["note"] = String(spec["note"])
		groups.append(group)
	return groups


## Formats the live InputMap bindings of [param action] as display labels.
static func get_action_key_labels(action: StringName) -> Array[String]:
	var labels: Array[String] = []
	if not InputMap.has_action(action):
		return labels
	for event: InputEvent in InputMap.action_get_events(action):
		var label: String = format_event_label(event)
		if not label.is_empty() and not labels.has(label):
			labels.append(label)
	return labels


static func format_event_label(event: InputEvent) -> String:
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		var code: int = key_event.physical_keycode
		if code == 0:
			code = key_event.keycode
		match code:
			KEY_UP:
				return "↑"
			KEY_DOWN:
				return "↓"
			KEY_LEFT:
				return "←"
			KEY_RIGHT:
				return "→"
			KEY_SPACE:
				return "Space"
			KEY_ENTER, KEY_KP_ENTER:
				return "Enter"
			KEY_ESCAPE:
				return "Esc"
			KEY_SHIFT:
				return "Shift"
			KEY_CTRL:
				return "Ctrl"
		return OS.get_keycode_string(code)
	if event is InputEventMouseButton:
		match (event as InputEventMouseButton).button_index:
			MOUSE_BUTTON_LEFT:
				return "Left Click"
			MOUSE_BUTTON_RIGHT:
				return "Right Click"
			MOUSE_BUTTON_MIDDLE:
				return "Middle Click"
			MOUSE_BUTTON_WHEEL_UP:
				return "Wheel Up"
			MOUSE_BUTTON_WHEEL_DOWN:
				return "Wheel Down"
	return ""

# --- Widget handlers ----------------------------------------------------------

func _on_toggle_pressed(key: StringName) -> void:
	# The button already flipped visually; apply the opposite of the stored value.
	_apply_setting(key, not bool(GameSettings.get_value(key)))


func _on_slider_changed(key: StringName, value: float) -> void:
	_apply_setting(key, value)


func _on_volume_changed(key: StringName, value: float) -> void:
	_apply_setting(key, value)


func _on_window_mode_pressed(mode: int) -> void:
	_apply_setting(&"window_mode", mode)


func _on_reset_pressed() -> void:
	var before: Dictionary = GameSettings.get_snapshot()
	GameSettings.reset_defaults(GameSettings.get_save_path())
	_refresh_from_settings()
	for key: StringName in GameSettings.KEYS:
		var value: Variant = GameSettings.get_value(key)
		if before.get(key) != value:
			setting_changed.emit(key, value)


# --- Styling helpers ----------------------------------------------------------

func _make_button_style(
	bg: Color, border: Color, radius: int, ml: int, mt: int, mr: int, mb: int
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	style.content_margin_left = float(ml)
	style.content_margin_top = float(mt)
	style.content_margin_right = float(mr)
	style.content_margin_bottom = float(mb)
	return style


func _make_outline_style(color: Color, radius: int, width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.draw_center = false
	style.border_color = color
	style.border_width_left = width
	style.border_width_top = width
	style.border_width_right = width
	style.border_width_bottom = width
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	return style


func _make_group_style() -> StyleBoxFlat:
	var style := _make_button_style(
		Color(0.042, 0.056, 0.078, 0.82), Color(0.78, 0.635, 0.353, 0.2), 7, 0, 0, 0, 0
	)
	return style


func _apply_toggle_style(button: Button, _enabled: bool) -> void:
	var off := _make_button_style(
		Color(0.086, 0.112, 0.15, 1.0), Color(0.78, 0.635, 0.353, 0.38), 6, 14, 5, 14, 5
	)
	var off_hover := _make_button_style(
		Color(0.12, 0.155, 0.2, 1.0), Color(0.84, 0.71, 0.44, 0.75), 6, 14, 5, 14, 5
	)
	var on := _make_button_style(
		Color(0.33, 0.41, 0.24, 1.0), Color(0.76, 0.84, 0.5, 0.9), 6, 14, 5, 14, 5
	)
	var on_hover := _make_button_style(
		Color(0.38, 0.47, 0.28, 1.0), Color(0.86, 0.92, 0.62, 0.95), 6, 14, 5, 14, 5
	)
	button.add_theme_stylebox_override("normal", off)
	button.add_theme_stylebox_override("hover", off_hover)
	button.add_theme_stylebox_override("pressed", on)
	button.add_theme_stylebox_override("hover_pressed", on_hover)
	button.add_theme_stylebox_override("focus", _make_outline_style(Color(0.98, 0.88, 0.62, 0.85), 6, 1))
	button.add_theme_color_override("font_color", Color(0.8, 0.83, 0.86, 0.94))
	button.add_theme_color_override("font_hover_color", Color(0.95, 0.92, 0.84, 1.0))
	button.add_theme_color_override("font_pressed_color", Color(0.95, 0.97, 0.86, 1.0))
	button.add_theme_color_override("font_hover_pressed_color", Color(1.0, 1.0, 0.92, 1.0))
	button.add_theme_color_override("font_focus_color", Color(0.92, 0.92, 0.86, 1.0))


func _style_segment_button(button: Button) -> void:
	var normal := _make_button_style(
		Color(0.078, 0.102, 0.138, 1.0), Color(0.78, 0.635, 0.353, 0.32), 5, 14, 5, 14, 5
	)
	var hover := _make_button_style(
		Color(0.11, 0.145, 0.19, 1.0), Color(0.84, 0.71, 0.44, 0.7), 5, 14, 5, 14, 5
	)
	var pressed := _make_button_style(
		Color(0.78, 0.63, 0.35, 1.0), Color(0.94, 0.83, 0.56, 0.95), 5, 14, 5, 14, 5
	)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("hover_pressed", pressed)
	button.add_theme_stylebox_override("focus", _make_outline_style(Color(0.98, 0.88, 0.62, 0.9), 5, 1))
	button.add_theme_color_override("font_color", Color(0.78, 0.82, 0.86, 0.95))
	button.add_theme_color_override("font_hover_color", Color(0.96, 0.93, 0.84, 1.0))
	button.add_theme_color_override("font_pressed_color", Color(0.11, 0.082, 0.035, 1.0))
	button.add_theme_color_override("font_hover_pressed_color", Color(0.09, 0.065, 0.025, 1.0))
	button.add_theme_color_override("font_focus_color", Color(0.9, 0.9, 0.86, 1.0))


func _style_slider(slider: HSlider) -> void:
	var track := _make_button_style(
		Color(0.026, 0.038, 0.056, 0.96), Color(0.78, 0.635, 0.353, 0.32), 3, 0, 3, 0, 3
	)
	var fill := _make_button_style(
		Color(0.62, 0.51, 0.29, 0.95), Color(0.82, 0.7, 0.44, 0.85), 3, 0, 3, 0, 3
	)
	var fill_hi := _make_button_style(
		Color(0.78, 0.64, 0.37, 1.0), Color(0.94, 0.83, 0.56, 0.95), 3, 0, 3, 0, 3
	)
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill_hi)
	var grabber: Texture2D = _make_grabber_texture()
	slider.add_theme_icon_override("grabber", grabber)
	slider.add_theme_icon_override("grabber_highlight", grabber)


static func _make_grabber_texture() -> Texture2D:
	var size: int = 18
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := Vector2(float(size - 1) * 0.5, float(size - 1) * 0.5)
	var radius: float = float(size) * 0.5
	for y: int in range(size):
		for x: int in range(size):
			var distance: float = Vector2(float(x), float(y)).distance_to(center)
			if distance > radius:
				image.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var edge: float = clampf(radius - distance, 0.0, 1.6) / 1.6
			var core := Color(0.93, 0.82, 0.56, 1.0)
			var rim := Color(0.44, 0.34, 0.16, 1.0)
			var color: Color = rim.lerp(core, clampf((radius - distance) / 3.2, 0.0, 1.0))
			color.a = edge
			image.set_pixel(x, y, color)
	return ImageTexture.create_from_image(image)

