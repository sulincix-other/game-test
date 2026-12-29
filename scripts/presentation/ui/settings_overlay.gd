class_name SettingsOverlay
extends CanvasLayer
## Shared modal Settings overlay used by the main menu and the skirmish match.
##
## Presentation-only: every change goes through [GameSettings] (validate,
## apply, save) and the overlay reflects the stored values. Accessibility rows
## (UI scale, text size, colorblind palette, reduced motion, toast duration,
## tooltip delay) apply live. The Controls tab is generated live from InputMap
## and key changes go through [KeyBindingService] (Rebind buttons, capture
## dialog, conflict swap, reset action / reset all).
## Setup-only match rules (fog of war, map starts explored, auto-attack) are
## NOT editable here — they live on the pre-match Game Setup page, and Reset
## defaults leaves them untouched so an in-match overlay can never alter them.

signal closed()
signal setting_changed(key: StringName, value: Variant)
signal keybinds_changed()

const TAB_GAME: StringName = &"game"
const TAB_CONTROLS: StringName = &"controls"
const SLIDER_MIN: float = 0.5
const SLIDER_MAX: float = 2.0
const SLIDER_STEP: float = 0.05
const VOLUME_MIN: float = 0.0
const VOLUME_MAX: float = 100.0
const VOLUME_STEP: float = 1.0
const UI_SCALE_MIN: float = GameSettings.UI_SCALE_MIN
const UI_SCALE_MAX: float = GameSettings.UI_SCALE_MAX
const UI_SCALE_STEP: float = GameSettings.UI_SCALE_STEP
const TOAST_MIN: float = GameSettings.TOAST_DURATION_MIN
const TOAST_MAX: float = GameSettings.TOAST_DURATION_MAX
const TOAST_STEP: float = 0.5
const TOOLTIP_DELAY_MIN: float = GameSettings.TOOLTIP_DELAY_MIN
const TOOLTIP_DELAY_MAX: float = GameSettings.TOOLTIP_DELAY_MAX
const TOOLTIP_DELAY_STEP: float = 0.05
const PANEL_WIDTH: float = 1140.0
const PANEL_HEIGHT: float = 760.0
const TAB_CONTENT_HEIGHT: float = 520.0
const HELPER_GRAPHICS_QUALITY: String = "Low (auto-selected on software/weak hardware) runs 60% 3D scale with glow/fog, sun/point-light shadows and MSAA off. Medium keeps glow/fog with shorter shadows. High enables 2x MSAA and full shadow reach. Huge battles may temporarily trim nonessential shadows/render scale without changing your saved choice; 3D models and animations stay on."
const HELPER_CONTROLS_CARD: String = "Persistent control hints in the skirmish command menu"
const HELPER_TEXT_SIZE: String = "Scales every menu, HUD and overlay font (Small 90%, Normal 100%, Large 115%)."
const HELPER_COLORBLIND: String = "Swaps team and feedback colors and adds shape cues (team 1 circle, team 2 triangle, error cross)."
const HELPER_REDUCED_MOTION: String = "Snaps camera pan and zoom instantly and shortens HUD toasts to at most 2 seconds."
const HELPER_TOAST: String = "How long HUD feedback toasts stay on screen."
const HELPER_TOOLTIP_DELAY: String = "Wait before engine tooltips appear."
const CONTROLS_REBIND_HINT: String = "Select Rebind, then press a key. Esc cancels. Custom shows a changed binding."
const CONTROLS_NOTE: String = "Right-click = context command (move, gather, attack, build, rally)"
const EDGE_PAN_NOTE: String = "Move cursor to screen edge"
const EDGE_PAN_STATE_NOTE: String = "On/Off in Settings"

const TOGGLE_KEYS: Array[StringName] = [
	&"vsync_enabled", &"camera_edge_pan", &"show_controls_in_match", &"start_hud_visible",
	&"reduced_motion",
]
const SLIDER_KEYS: Array[StringName] = [
	&"camera_pan_speed", &"camera_zoom_speed",
	&"ui_scale", &"hud_toast_seconds", &"tooltip_delay_seconds",
]
const CHOICE_KEYS: Array[StringName] = [&"text_size", &"colorblind_mode", &"graphics_quality"]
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
			{
				"key": &"graphics_quality", "kind": "choice", "label": "Graphics quality",
				"helper": HELPER_GRAPHICS_QUALITY,
			},
			{"key": &"ui_scale", "kind": "ui_scale", "label": "UI scale"},
		],
	},
	{
		"title": "CAMERA",
		"column": 0,
		"rows": [
			{"key": &"camera_pan_speed", "kind": "slider", "label": "Pan speed"},
			{"key": &"camera_edge_pan", "kind": "toggle", "label": "Edge pan"},
			{"key": &"camera_zoom_speed", "kind": "slider", "label": "Zoom speed"},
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
		"title": "ACCESSIBILITY",
		"column": 1,
		"rows": [
			{
				"key": &"text_size", "kind": "choice", "label": "Text size",
				"helper": HELPER_TEXT_SIZE,
			},
			{
				"key": &"colorblind_mode", "kind": "choice", "label": "Colorblind palette",
				"helper": HELPER_COLORBLIND,
			},
			{
				"key": &"reduced_motion", "kind": "toggle", "label": "Reduced motion",
				"helper": HELPER_REDUCED_MOTION,
			},
			{
				"key": &"hud_toast_seconds", "kind": "duration", "label": "Toast duration",
				"helper": HELPER_TOAST,
			},
			{
				"key": &"tooltip_delay_seconds", "kind": "delay", "label": "Tooltip delay",
				"helper": HELPER_TOOLTIP_DELAY,
			},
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
var _choices: Dictionary = {}
var _built_text_size: int = -1
var _bindings: KeyBindingControls = KeyBindingControls.new()
var _capture: KeyBindingCapture = KeyBindingCapture.new()

@onready var _panel_border: PanelContainer = $Root/Center/PanelBorder
@onready var _tab_content: VBoxContainer = $Root/Center/PanelBorder/BorderMargin/Panel/PanelMargin/Column/TabContent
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
	if not _open:
		return
	if _capture.is_active():
		var key_event: InputEventKey = event as InputEventKey
		if key_event != null and key_event.pressed and not key_event.echo:
			if key_event.physical_keycode == KEY_ESCAPE or key_event.keycode == KEY_ESCAPE:
				cancel_rebind_capture()
			else:
				_capture.handle_key_event(key_event)
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("ui_cancel"):
			cancel_rebind_capture()
			get_viewport().set_input_as_handled()
		return
	var focus_owner: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if SettingsAccessibilityControls.handle_joypad_adjust(
		event, focus_owner, _sliders, _choices, Callable(self, "_on_choice_selected")
	):
		get_viewport().set_input_as_handled()
		return
	if not handle_cancel_input:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("cancel_action"):
		close()
		get_viewport().set_input_as_handled()


# --- Public API ---------------------------------------------------------------

func open(tab: StringName = TAB_GAME) -> void:
	_ensure_built()
	WarsOfZurnaTheme.get_theme()
	_refresh_from_settings()
	_bindings.refresh_live()
	_update_responsive_layout()
	select_tab(tab)
	_open = true
	visible = true
	var hints: ControllerHintBar = _root.get_node_or_null(ControllerHintBar.NODE_NAME) as ControllerHintBar
	if hints != null:
		hints.sync_with_last_input()
	if _game_tab_button != null:
		_game_tab_button.grab_focus()


func close() -> void:
	_ensure_built()
	_capture.cancel_silently()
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
	if _active_tab == TAB_CONTROLS:
		_bindings.refresh_live()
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
	return KeyBindingControls.collect_groups()


## Flat list of every control row across all groups (label + keys + actions).
func get_control_rows_flat() -> Array[Dictionary]:
	return KeyBindingControls.collect_flat_rows()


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


## Sets an enum choice setting (text_size / colorblind_mode / graphics_quality) by index.
func set_choice_value(key: StringName, index: int) -> bool:
	_ensure_built()
	if not CHOICE_KEYS.has(key):
		return false
	return _apply_setting(key, index)


## Returns the OptionButton for a choice row (text_size / colorblind_mode / graphics_quality).
func get_choice_control(key: StringName) -> OptionButton:
	return _choices.get(key, null) as OptionButton


# --- Settings flow ------------------------------------------------------------

func _apply_setting(key: StringName, value: Variant) -> bool:
	if not GameSettings.set_value(key, value):
		return false
	var stored: Variant = GameSettings.get_value(key)
	GameSettings.apply_to_engine()
	WarsOfZurnaTheme.get_theme()
	GameSettings.save_settings(GameSettings.get_save_path())
	_refresh_from_settings()
	if key == &"ui_scale":
		_update_responsive_layout.call_deferred()
	setting_changed.emit(key, stored)
	return true


func _refresh_from_settings() -> void:
	if not _built:
		return
	if _built_text_size != int(GameSettings.get_value(&"text_size")):
		_rebuild_for_scale()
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
		_refresh_slider(key, float(GameSettings.get_value(key)))
	for key: StringName in VOLUME_KEYS:
		_refresh_slider(key, float(GameSettings.get_value(key)))
	for key: StringName in CHOICE_KEYS:
		var choice: OptionButton = _choices.get(key, null) as OptionButton
		if choice != null:
			choice.select(clampi(int(GameSettings.get_value(key)), 0, choice.item_count - 1))
	var mode: int = int(GameSettings.get_value(&"window_mode"))
	for mode_key: Variant in _window_buttons.keys():
		var mode_button: Button = _window_buttons[mode_key] as Button
		if mode_button != null:
			mode_button.set_pressed_no_signal(int(mode_key) == mode)
	_bindings.refresh_live()
	SettingsOverlayIcons.apply(self)


func _refresh_slider(key: StringName, value: float) -> void:
	var slider: HSlider = _sliders.get(key, null) as HSlider
	var value_label: Label = _value_labels.get(key, null) as Label
	if slider != null:
		slider.set_value_no_signal(clampf(value, slider.min_value, slider.max_value))
	if value_label != null:
		value_label.text = _format_slider_value(key, value)


## Display text for a slider value (camera ×, volume %, UI scale %, seconds).
func _format_slider_value(key: StringName, value: float) -> String:
	match key:
		&"ui_scale":
			return "%d%%" % int(roundf(value * 100.0))
		&"hud_toast_seconds":
			return "%.1f s" % value
		&"tooltip_delay_seconds":
			return "%.2f s" % value
	if VOLUME_KEYS.has(key):
		return "%d%%" % int(roundf(value))
	return "×%.2f" % value


# --- UI construction ----------------------------------------------------------

func _ensure_built() -> void:
	if _built or not is_node_ready():
		return
	_built = true
	_built_text_size = int(GameSettings.get_value(&"text_size"))
	_root.theme = WarsOfZurnaTheme.get_theme()
	WarsOfZurnaTheme.bind_text_size_refresh(_root)
	ControllerHintBar.attach(
		_root, ControllerHintBar.standard_hints([{"glyph": "L/R", "label": "Adjust"}])
	)
	_style_chrome()
	_setup_keybinds()
	_build_game_tab()
	_build_controls_tab()
	_close_button.pressed.connect(close)
	_done_button.pressed.connect(close)
	_reset_button.pressed.connect(_on_reset_pressed)
	_game_tab_button.pressed.connect(func() -> void: select_tab(TAB_GAME))
	_controls_tab_button.pressed.connect(func() -> void: select_tab(TAB_CONTROLS))
	_root.resized.connect(_update_responsive_layout)
	_update_responsive_layout()
	_refresh_from_settings()
	select_tab(_active_tab)


func _style_chrome() -> void:
	if _reset_button != null:
		WarsOfZurnaTheme.apply_button_role(_reset_button, &"GhostButton", 14)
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
		margin.add_theme_constant_override("margin_top", 7)
		margin.add_theme_constant_override("margin_right", 16)
		margin.add_theme_constant_override("margin_bottom", 7)
		card.add_child(margin)
		var column := VBoxContainer.new()
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_theme_constant_override("separation", 3)
		margin.add_child(column)
		var title := Label.new()
		title.name = "GroupTitle"
		title.text = String(group_spec["title"])
		title.theme_type_variation = &"KickerLabel"
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(title)
		for row_spec: Dictionary in group_spec["rows"] as Array:
			column.add_child(_build_game_row(row_spec))
		var group_note: String = String(group_spec.get("note", ""))
		if not group_note.is_empty():
			var note_label := Label.new()
			note_label.name = "GroupNote"
			note_label.text = group_note
			note_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			note_label.add_theme_color_override("font_color", Color(0.64, 0.7, 0.76, 0.92))
			note_label.add_theme_font_size_override("font_size", WarsOfZurnaTheme.scale_font_size(12))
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
	line.custom_minimum_size = Vector2(0, WarsOfZurnaTheme.scale_size(34.0))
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
	label.add_theme_font_size_override("font_size", WarsOfZurnaTheme.scale_font_size(15))
	line.add_child(label)
	_setting_rows[key] = row
	match kind:
		"slider":
			_add_slider_control(line, key)
		"volume":
			_add_volume_control(line, key)
		"ui_scale":
			_add_value_slider_control(line, key, UI_SCALE_MIN, UI_SCALE_MAX, UI_SCALE_STEP, &"ui_scale")
		"duration":
			_add_value_slider_control(line, key, TOAST_MIN, TOAST_MAX, TOAST_STEP, &"seconds")
		"delay":
			_add_value_slider_control(line, key, TOOLTIP_DELAY_MIN, TOOLTIP_DELAY_MAX, TOOLTIP_DELAY_STEP, &"delay")
		"segmented":
			_add_segmented_control(line, key)
		"choice":
			_add_choice_control(line, key)
		_:
			_add_toggle_control(line, key)
	if spec.has("helper"):
		var helper := Label.new()
		helper.name = "Helper"
		helper.text = String(spec["helper"])
		helper.mouse_filter = Control.MOUSE_FILTER_IGNORE
		helper.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		helper.add_theme_color_override("font_color", Color(0.64, 0.7, 0.76, 0.92))
		helper.add_theme_font_size_override("font_size", WarsOfZurnaTheme.scale_font_size(12))
		row.add_child(helper)
		var helper_gap := Control.new()
		helper_gap.name = "HelperGap"
		helper_gap.custom_minimum_size = Vector2(0, WarsOfZurnaTheme.scale_size(6.0))
		helper_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(helper_gap)
	return row


func _make_game_slider(key: StringName, minimum: float, maximum: float, step: float) -> HSlider:
	var slider := HSlider.new()
	slider.name = "Slider_%s" % String(key)
	slider.custom_minimum_size = Vector2(WarsOfZurnaTheme.scale_size(250.0), 22)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.value = float(GameSettings.get_value(key))
	slider.focus_mode = Control.FOCUS_ALL
	_style_slider(slider)
	_sliders[key] = slider
	return slider


func _add_slider_control(line: HBoxContainer, key: StringName) -> void:
	var slider: HSlider = _make_game_slider(key, SLIDER_MIN, SLIDER_MAX, SLIDER_STEP)
	slider.value_changed.connect(func(value: float) -> void: _on_slider_changed(key, value))
	line.add_child(slider)
	_add_value_label(line, key)


func _add_volume_control(line: HBoxContainer, key: StringName) -> void:
	var slider: HSlider = _make_game_slider(key, VOLUME_MIN, VOLUME_MAX, VOLUME_STEP)
	slider.value_changed.connect(func(value: float) -> void: _on_volume_changed(key, value))
	line.add_child(slider)
	_add_value_label(line, key)


func _add_value_slider_control(
	line: HBoxContainer, key: StringName, minimum: float, maximum: float, step: float,
	_tag: StringName
) -> void:
	var slider: HSlider = _make_game_slider(key, minimum, maximum, step)
	slider.value_changed.connect(func(value: float) -> void: _on_slider_changed(key, value))
	line.add_child(slider)
	_add_value_label(line, key)


func _add_value_label(line: HBoxContainer, key: StringName) -> void:
	var value_label := Label.new()
	value_label.name = "Value_%s" % String(key)
	value_label.custom_minimum_size = Vector2(WarsOfZurnaTheme.scale_size(58.0), 0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	value_label.text = _format_slider_value(key, float(GameSettings.get_value(key)))
	value_label.add_theme_color_override("font_color", Color(0.925, 0.855, 0.686, 1.0))
	value_label.add_theme_font_size_override("font_size", WarsOfZurnaTheme.scale_font_size(14))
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
		button.custom_minimum_size = Vector2(WarsOfZurnaTheme.scale_size(104.0), WarsOfZurnaTheme.scale_size(30.0))
		button.focus_mode = Control.FOCUS_ALL
		button.toggle_mode = true
		button.button_group = group
		button.text = String(labels[mode])
		button.add_theme_font_size_override("font_size", WarsOfZurnaTheme.scale_font_size(13))
		_style_segment_button(button)
		button.pressed.connect(func() -> void: _on_window_mode_pressed(mode))
		segment.add_child(button)
		_window_buttons[mode] = button


func _add_choice_control(line: HBoxContainer, key: StringName) -> void:
	var choice := OptionButton.new()
	choice.name = "Choice_%s" % String(key)
	choice.custom_minimum_size = Vector2(WarsOfZurnaTheme.scale_size(196.0), WarsOfZurnaTheme.scale_size(30.0))
	choice.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	choice.focus_mode = Control.FOCUS_ALL
	var labels: Array[String] = _choice_labels(key)
	for index: int in range(labels.size()):
		choice.add_item(labels[index], index)
	choice.select(clampi(int(GameSettings.get_value(key)), 0, labels.size() - 1))
	WarsOfZurnaTheme.apply_button_role(choice, &"GhostButton", 13)
	choice.item_selected.connect(func(index: int) -> void: _on_choice_selected(key, index))
	line.add_child(choice)
	_choices[key] = choice


static func _choice_labels(key: StringName) -> Array[String]:
	match key:
		&"colorblind_mode":
			return GameSettings.COLORBLIND_LABELS
		&"graphics_quality":
			return GameSettings.GRAPHICS_QUALITY_LABELS
		_:
			return GameSettings.TEXT_SIZE_LABELS


func _add_toggle_control(line: HBoxContainer, key: StringName) -> void:
	var button := Button.new()
	button.name = "Toggle_%s" % String(key)
	button.custom_minimum_size = Vector2(WarsOfZurnaTheme.scale_size(78.0), WarsOfZurnaTheme.scale_size(30.0))
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.focus_mode = Control.FOCUS_ALL
	button.toggle_mode = true
	button.text = "Off"
	button.add_theme_font_size_override("font_size", WarsOfZurnaTheme.scale_font_size(13))
	button.pressed.connect(func() -> void: _on_toggle_pressed(key))
	line.add_child(button)
	_toggles[key] = button


func _setup_keybinds() -> void:
	_bindings.rebind_requested.connect(_on_rebind_pressed)
	_bindings.keybinds_changed.connect(func() -> void: keybinds_changed.emit())
	_capture.keybinds_changed.connect(_on_capture_keybinds_changed)
	_capture.status_message.connect(_on_keybind_status)
	_capture.build(_root)


func _build_controls_tab() -> void:
	_bindings.build(_controls_left, _controls_right)


# --- Control data from InputMap -----------------------------------------------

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
	return KeyBindingService.format_event_label(event)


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


func _on_choice_selected(key: StringName, index: int) -> void:
	_apply_setting(key, index)


func _on_reset_pressed() -> void:
	# Overlay-managed settings only: setup-only match rules (fog of war, map
	# starts explored, auto-attack) belong to the Game Setup page and must stay
	# untouched here, including when this overlay is opened in-match.
	var before: Dictionary = GameSettings.get_snapshot()
	for key: StringName in GameSettings.KEYS:
		if GameSettings.MATCH_OPTION_KEYS.has(key):
			continue
		GameSettings.set_value(key, GameSettings.DEFAULT_VALUES[key])
	GameSettings.apply_to_engine()
	WarsOfZurnaTheme.get_theme()
	GameSettings.save_settings(GameSettings.get_save_path())
	_refresh_from_settings()
	_bindings.set_status_text("Settings reset to defaults. Key bindings are unchanged.")
	for key: StringName in GameSettings.KEYS:
		if GameSettings.MATCH_OPTION_KEYS.has(key):
			continue
		var value: Variant = GameSettings.get_value(key)
		if before.get(key) != value:
			setting_changed.emit(key, value)


# --- Key rebinding UI (delegates to KeyBindingControls / KeyBindingCapture) ---

## Rebind button for [param action] (null when unknown).
func get_rebind_button(action: StringName) -> Button:
	_ensure_built()
	return _bindings.get_rebind_button(action)


## "Reset all bindings" button on the Controls tab toolbar.
func get_reset_all_keybinds_button() -> Button:
	_ensure_built()
	return _bindings.get_reset_all_button()


## Toolbar status text (last rebind/reset outcome).
func get_rebind_status_text() -> String:
	_ensure_built()
	return _bindings.get_status_text()


## True while the "Press a key" capture dialog is waiting for input.
func is_rebind_capture_active() -> bool:
	return _capture.is_active()


func get_capture_action() -> StringName:
	return _capture.get_action()


func get_capture_status_text() -> String:
	return _capture.get_status_text()


func get_capture_prompt_text() -> String:
	return _capture.get_prompt_text()


func get_capture_title_text() -> String:
	return _capture.get_title_text()


func get_capture_swap_button() -> Button:
	return _capture.get_swap_button()


func get_capture_cancel_button() -> Button:
	return _capture.get_cancel_button()


## Opens the capture dialog for [param action]. Returns false for unknown actions.
func start_rebind_capture(action: StringName) -> bool:
	_ensure_built()
	return _capture.start(action)


## Closes the capture dialog without changing any binding.
func cancel_rebind_capture() -> void:
	if _capture.is_active():
		_capture.cancel()


## Performs the offered swap for the current conflict (if any).
func confirm_rebind_swap() -> bool:
	return _capture.confirm_swap()


## Restores the default binding of [param action] and saves.
func reset_keybind(action: StringName) -> bool:
	_ensure_built()
	return _bindings.reset_keybind(action)


## Restores every default binding and saves.
func reset_all_keybinds() -> bool:
	_ensure_built()
	return _bindings.reset_all()


func _on_rebind_pressed(action: StringName) -> void:
	_capture.start(action)


func _on_capture_keybinds_changed() -> void:
	_bindings.refresh_live()
	keybinds_changed.emit()


func _on_keybind_status(text: String) -> void:
	_bindings.set_status_text(text)


# --- Capture dialog, scaling and responsive layout ----------------------------

## Keeps the settings panel inside the logical viewport for any UI scale; the
## Game/Controls tabs scroll vertically when the available height is reduced.
func _update_responsive_layout() -> void:
	if _panel_border == null or _root == null:
		return
	var available: Vector2 = _root.size
	if available.x <= 1.0 or available.y <= 1.0:
		available = Vector2(1600.0, 900.0)
	var panel_size := Vector2(
		minf(PANEL_WIDTH, maxf(640.0, available.x - 24.0)),
		minf(PANEL_HEIGHT, maxf(420.0, available.y - 24.0))
	)
	_panel_border.custom_minimum_size = panel_size
	if _tab_content != null:
		_tab_content.custom_minimum_size = Vector2(
			0.0, clampf(panel_size.y - 240.0, 240.0, TAB_CONTENT_HEIGHT)
		)


## Rebuilds the dynamic rows at the new text size (explicit font overrides are
## baked at build time) and restores the active tab and focus.
func _rebuild_for_scale() -> void:
	var focused_key: StringName = SettingsAccessibilityControls.focused_setting_key(
		get_viewport().gui_get_focus_owner() if is_inside_tree() else null,
		_choices, _toggles, _sliders, _window_buttons
	)
	_capture.cancel_silently()
	_clear_dynamic_ui()
	_built_text_size = int(GameSettings.get_value(&"text_size"))
	WarsOfZurnaTheme.get_theme()
	_build_game_tab()
	_build_controls_tab()
	_capture.build(_root)
	_update_responsive_layout()
	_refresh_from_settings()
	select_tab(_active_tab)
	if _active_tab == TAB_CONTROLS and _bindings.get_reset_all_button() != null:
		_bindings.get_reset_all_button().grab_focus()
	elif not focused_key.is_empty() and SettingsAccessibilityControls.focus_setting_key(
		focused_key, _choices, _toggles, _sliders, _window_buttons
	):
		return
	elif _game_tab_button != null:
		_game_tab_button.grab_focus()


func _clear_dynamic_ui() -> void:
	for container: Node in [_game_groups, _game_groups_right, _controls_left, _controls_right]:
		if container == null:
			continue
		for child: Node in container.get_children():
			container.remove_child(child)
			child.queue_free()
	_toggles.clear()
	_sliders.clear()
	_value_labels.clear()
	_window_buttons.clear()
	_setting_rows.clear()
	_choices.clear()
	_bindings.reset_refs()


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


func _make_group_style() -> StyleBoxFlat:
	return WarsOfZurnaTheme.panel_box(
		Color(0.042, 0.056, 0.078, 0.82),
		Color(WarsOfZurnaTheme.BRASS.r, WarsOfZurnaTheme.BRASS.g, WarsOfZurnaTheme.BRASS.b, 0.22),
		8
	)


func _apply_toggle_style(button: Button, _enabled: bool) -> void:
	WarsOfZurnaTheme.apply_button_role(button, &"ToggleButton")


func _style_segment_button(button: Button) -> void:
	WarsOfZurnaTheme.apply_button_role(button, &"TabButton")


func _style_slider(slider: HSlider) -> void:
	var brass: Color = WarsOfZurnaTheme.BRASS
	var track := WarsOfZurnaTheme.panel_box(Color(0.026, 0.038, 0.056, 0.96), Color(brass.r, brass.g, brass.b, 0.32), 4)
	track.content_margin_top = 3.0
	track.content_margin_bottom = 3.0
	var fill := WarsOfZurnaTheme.panel_box(Color(0.62, 0.51, 0.29, 0.95), Color(0.82, 0.70, 0.44, 0.85), 4)
	fill.content_margin_top = 3.0
	fill.content_margin_bottom = 3.0
	var fill_hi := WarsOfZurnaTheme.panel_box(WarsOfZurnaTheme.GOLD, WarsOfZurnaTheme.GOLD_HOVER, 4)
	fill_hi.content_margin_top = 3.0
	fill_hi.content_margin_bottom = 3.0
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill_hi)
	var grabber: Texture2D = _make_grabber_texture(false)
	var focus_grabber: Texture2D = _make_grabber_texture(true)
	slider.add_theme_icon_override("grabber", grabber)
	slider.add_theme_icon_override("grabber_highlight", focus_grabber)
	# Keyboard/gamepad focus enlarges and brightens the grabber so slider focus
	# is visible without relying on hover.
	slider.focus_entered.connect(func() -> void: slider.add_theme_icon_override("grabber", focus_grabber))
	slider.focus_exited.connect(func() -> void: slider.add_theme_icon_override("grabber", grabber))


static func _make_grabber_texture(focused: bool = false) -> Texture2D:
	var size: int = 22 if focused else 18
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
			var core := Color(1.0, 0.94, 0.72, 1.0) if focused else Color(0.93, 0.82, 0.56, 1.0)
			var rim := Color(1.0, 0.86, 0.44, 1.0) if focused else Color(0.44, 0.34, 0.16, 1.0)
			var color: Color = rim.lerp(core, clampf((radius - distance) / 3.2, 0.0, 1.0))
			color.a = edge
			image.set_pixel(x, y, color)
	return ImageTexture.create_from_image(image)

