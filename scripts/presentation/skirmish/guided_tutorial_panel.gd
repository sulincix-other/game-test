class_name GuidedTutorialPanel
extends CanvasLayer
## Presentation-only view for the optional guided first-match tutorial.
##
## Lives on its own CanvasLayer (layer [constant LAYER], above the HUD at 10 so
## the completed card can celebrate over the result overlay, below pause 30,
## settings 40 and Help 45). It is created only by [SkirmishMatch], never by
## the shared [SkirmishHud], so the local/network HUD parity stays untouched.
## The panel renders a plain view dictionary from [method apply_view] and emits
## intent signals; [SkirmishMatch] owns the model, persistence and visibility.
## It never reads gameplay state and never blocks world input outside its card.

signal hide_requested()
signal skip_requested()
signal chip_requested()

const LAYER: int = 12
const WIDTH: float = 330.0
const TOP_OFFSET: float = 64.0
const RIGHT_OFFSET: float = 18.0
const CHIP_HEIGHT: float = 30.0
const CHIP_MIN_WIDTH: float = 132.0
## Comfortable touch/gamepad target for the Hide and Skip header buttons.
const HEADER_BUTTON_MIN_SIZE: Vector2 = Vector2(48.0, 44.0)

const COLOR_KICKER: Color = Color(0.882, 0.753, 0.49, 0.95)
const COLOR_TITLE: Color = Color(0.945, 0.925, 0.875, 1.0)
const COLOR_BODY: Color = Color(0.86, 0.87, 0.84, 0.96)
const COLOR_MUTED: Color = Color(0.62, 0.68, 0.74, 0.92)
const COLOR_HINT: Color = Color(0.74, 0.77, 0.70, 0.92)
const COLOR_PROGRESS_TEXT: Color = Color(0.925, 0.855, 0.686, 1.0)
const CARD_BG: Color = Color(0.045, 0.062, 0.086, 0.95)
const CARD_BORDER: Color = Color(0.82, 0.69, 0.43, 0.72)
const CARD_BORDER_DONE: Color = Color(0.639, 0.776, 0.427, 0.88)

var _built: bool = false
var _root: Control = null
var _card: PanelContainer = null
var _chip: Button = null
var _kicker_label: Label = null
var _step_icon: TextureRect = null
var _title_label: Label = null
var _instruction_label: Label = null
var _hint_label: Label = null
var _progress_bar: ProgressBar = null
var _progress_label: Label = null
var _progress_caption: Label = null
var _hide_button: Button = null
var _skip_button: Button = null
var _mode: StringName = &"inactive"
var _completed: bool = false
var _gamepad_reachability: bool = false


func _ready() -> void:
	layer = LAYER
	_build()
	_set_gamepad_reachability(ControllerHintBar.is_gamepad_last_input())


## Tracks the active input device like [ControllerHintBar]. Keyboard/mouse play
## keeps Hide/Skip non-focusable (gameplay hotkeys are never stolen); once a
## gamepad is active the header buttons and Tutorial chip become D-pad reachable.
func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		if (event as InputEventJoypadButton).pressed:
			_set_gamepad_reachability(true)
	elif event is InputEventJoypadMotion:
		if absf((event as InputEventJoypadMotion).axis_value) > 0.4:
			_set_gamepad_reachability(true)
	elif event is InputEventKey or event is InputEventMouseButton:
		if event.is_pressed():
			_set_gamepad_reachability(false)
	# CanvasLayers hidden by SkirmishMatch still receive _input. Never grab,
	# hold or swallow focus unless the panel is actually shown on screen.
	if not _is_panel_visible_in_tree():
		_release_tutorial_focus()
		return
	if not _gamepad_reachability:
		return
	if _is_tutorial_focus_owner() and event.is_action_pressed("ui_cancel"):
		_release_tutorial_focus()
		get_viewport().set_input_as_handled()
		return
	if _is_tutorial_focus_owner():
		return
	var focus_press: bool = (
		event.is_action_pressed("ui_focus_next")
		or event.is_action_pressed("ui_down")
		or event.is_action_pressed("ui_left")
		or event.is_action_pressed("ui_right")
	)
	if not focus_press:
		return
	if _is_control_visible_in_tree(_hide_button):
		_hide_button.grab_focus()
		get_viewport().set_input_as_handled()
	elif _is_control_visible_in_tree(_chip):
		_chip.grab_focus()
		get_viewport().set_input_as_handled()


## CanvasLayer has no is_visible_in_tree(); its root Control does and also
## accounts for the layer's own `visible` flag once it is inside the tree.
func _is_panel_visible_in_tree() -> bool:
	if not is_inside_tree() or not visible:
		return false
	return _root != null and _root.is_visible_in_tree()


func _is_control_visible_in_tree(control: Control) -> bool:
	return control != null and _is_panel_visible_in_tree() and control.is_visible_in_tree()


## Raw focus-owner check used for both reporting and cleanup while hidden.
func _has_tutorial_focus() -> bool:
	if not is_inside_tree():
		return false
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return false
	var owner: Control = viewport.gui_get_focus_owner()
	if owner == null:
		return false
	return owner == _hide_button or owner == _skip_button or owner == _chip


func _is_tutorial_focus_owner() -> bool:
	return _is_panel_visible_in_tree() and _has_tutorial_focus()


func _release_tutorial_focus() -> void:
	if not _has_tutorial_focus():
		return
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return
	var owner: Control = viewport.gui_get_focus_owner()
	if owner != null:
		owner.release_focus()


func _set_gamepad_reachability(active: bool) -> void:
	_gamepad_reachability = active
	if not active:
		_release_tutorial_focus()
	_apply_focus_modes()


func _apply_focus_modes() -> void:
	var mode: Control.FocusMode = Control.FOCUS_ALL if _gamepad_reachability else Control.FOCUS_NONE
	for button: Button in [_hide_button, _skip_button, _chip]:
		if button != null:
			button.focus_mode = mode
	if _hide_button != null and _skip_button != null:
		_hide_button.focus_neighbor_right = _hide_button.get_path_to(_skip_button)
		_hide_button.focus_neighbor_left = _hide_button.get_path_to(_hide_button)
		_skip_button.focus_neighbor_left = _skip_button.get_path_to(_hide_button)
		_skip_button.focus_neighbor_right = _skip_button.get_path_to(_hide_button)


## True when a gamepad was the last input device and tutorial controls are
## focusable through D-pad navigation.
func is_gamepad_reachable() -> bool:
	return _gamepad_reachability


func is_tutorial_control_focused() -> bool:
	return _is_tutorial_focus_owner()


func _build() -> void:
	if _built or not is_node_ready():
		return
	_built = true
	_root = Control.new()
	_root.name = "TutorialRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.anchor_right = 1.0
	_root.anchor_bottom = 1.0
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = WarsOfZurnaTheme.get_theme()
	add_child(_root)
	WarsOfZurnaTheme.bind_text_size_refresh(_root)

	_card = PanelContainer.new()
	_card.name = "TutorialCard"
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.anchor_left = 1.0
	_card.anchor_right = 1.0
	_card.anchor_top = 0.0
	_card.anchor_bottom = 0.0
	_card.offset_left = -(RIGHT_OFFSET + WIDTH)
	_card.offset_right = -RIGHT_OFFSET
	_card.offset_top = TOP_OFFSET
	_card.offset_bottom = TOP_OFFSET
	_card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_card.grow_vertical = Control.GROW_DIRECTION_END
	_card.custom_minimum_size = Vector2(WIDTH, 0.0)
	_card.add_theme_stylebox_override(
		"panel",
		WarsOfZurnaTheme.panel_box(CARD_BG, CARD_BORDER, 8, 1, 10, 3.0)
	)
	_root.add_child(_card)

	var margin := MarginContainer.new()
	margin.name = "CardMargin"
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	_card.add_child(margin)

	var column := VBoxContainer.new()
	column.name = "CardColumn"
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 5)
	margin.add_child(column)

	var header := HBoxContainer.new()
	header.name = "CardHeader"
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 4)
	column.add_child(header)

	_step_icon = UiIconHelper.make_icon(&"ui.play", 20)
	_step_icon.name = "TutorialStepIcon"
	header.add_child(_step_icon)
	_kicker_label = Label.new()
	_kicker_label.name = "TutorialKicker"
	_kicker_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_kicker_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_kicker_label.add_theme_font_override("font", WarsOfZurnaTheme.font(&"kicker"))
	_kicker_label.add_theme_color_override("font_color", COLOR_KICKER)
	WarsOfZurnaTheme.apply_scaled_font(_kicker_label, 11)
	_kicker_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_kicker_label.clip_text = false
	_kicker_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	header.add_child(_kicker_label)

	_hide_button = _make_header_button("TutorialHideButton", "Hide", "Collapse to a small Tutorial chip")
	UiIconHelper.attach_button(_hide_button, &"ui.chevron_down", 13, "Collapse tutorial")
	_hide_button.pressed.connect(func() -> void: hide_requested.emit())
	header.add_child(_hide_button)

	_skip_button = _make_header_button("TutorialSkipButton", "Skip", "Skip tracking; the Tutorial chip stays to reopen it")
	UiIconHelper.attach_button(_skip_button, &"ui.close", 13, "Skip tutorial")
	_skip_button.pressed.connect(func() -> void: skip_requested.emit())
	header.add_child(_skip_button)

	_title_label = Label.new()
	_title_label.name = "TutorialTitle"
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_label.add_theme_font_override("font", WarsOfZurnaTheme.font(&"heading"))
	_title_label.add_theme_color_override("font_color", COLOR_TITLE)
	WarsOfZurnaTheme.apply_scaled_font(_title_label, 17)
	column.add_child(_title_label)

	_instruction_label = Label.new()
	_instruction_label.name = "TutorialInstruction"
	_instruction_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_instruction_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_instruction_label.add_theme_color_override("font_color", COLOR_BODY)
	WarsOfZurnaTheme.apply_scaled_font(_instruction_label, 14)
	column.add_child(_instruction_label)

	var progress_row := HBoxContainer.new()
	progress_row.name = "TutorialProgressRow"
	progress_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress_row.add_theme_constant_override("separation", 8)
	column.add_child(progress_row)

	var progress_stack := VBoxContainer.new()
	progress_stack.name = "TutorialProgressStack"
	progress_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	progress_stack.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	progress_stack.add_theme_constant_override("separation", 2)
	progress_row.add_child(progress_stack)

	_progress_caption = Label.new()
	_progress_caption.name = "TutorialProgressCaption"
	_progress_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress_caption.text = "STEP PROGRESS"
	_progress_caption.add_theme_font_override("font", WarsOfZurnaTheme.font(&"kicker"))
	_progress_caption.add_theme_color_override("font_color", COLOR_MUTED)
	WarsOfZurnaTheme.apply_scaled_font(_progress_caption, 11)
	progress_stack.add_child(_progress_caption)

	_progress_bar = ProgressBar.new()
	_progress_bar.name = "TutorialProgressBar"
	_progress_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 100.0
	_progress_bar.step = 0.1
	_progress_bar.value = 0.0
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size = Vector2(0.0, 7.0)
	_progress_bar.add_theme_stylebox_override(
		"background", WarsOfZurnaTheme.panel_box(Color(0.13, 0.16, 0.21, 0.96), Color(0.82, 0.69, 0.43, 0.28), 4, 1)
	)
	_progress_bar.add_theme_stylebox_override(
		"fill", WarsOfZurnaTheme.panel_box(Color(0.82, 0.69, 0.43, 0.95), Color(0.96, 0.86, 0.61, 0.95), 4, 1)
	)
	progress_stack.add_child(_progress_bar)

	_progress_label = Label.new()
	_progress_label.name = "TutorialProgressLabel"
	_progress_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress_label.add_theme_color_override("font_color", COLOR_PROGRESS_TEXT)
	WarsOfZurnaTheme.apply_scaled_font(_progress_label, 13)
	_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_progress_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_progress_label.custom_minimum_size = Vector2(104.0, 0.0)
	progress_row.add_child(_progress_label)

	_hint_label = Label.new()
	_hint_label.name = "TutorialHint"
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.add_theme_color_override("font_color", COLOR_HINT)
	WarsOfZurnaTheme.apply_scaled_font(_hint_label, 12)
	column.add_child(_hint_label)

	_chip = Button.new()
	_chip.name = "TutorialChip"
	_chip.focus_mode = Control.FOCUS_NONE
	_chip.mouse_filter = Control.MOUSE_FILTER_STOP
	_chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_chip.anchor_left = 1.0
	_chip.anchor_right = 1.0
	_chip.anchor_top = 0.0
	_chip.anchor_bottom = 0.0
	_chip.offset_left = -(RIGHT_OFFSET + CHIP_MIN_WIDTH)
	_chip.offset_right = -RIGHT_OFFSET
	_chip.offset_top = TOP_OFFSET
	_chip.offset_bottom = TOP_OFFSET + CHIP_HEIGHT
	_chip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_chip.grow_vertical = Control.GROW_DIRECTION_END
	_chip.custom_minimum_size = Vector2(CHIP_MIN_WIDTH, CHIP_HEIGHT)
	_chip.add_theme_font_override("font", WarsOfZurnaTheme.font(&"button"))
	WarsOfZurnaTheme.apply_scaled_font(_chip, 12)
	_chip.add_theme_color_override("font_color", Color(0.945, 0.925, 0.875, 1.0))
	_chip.add_theme_color_override("font_hover_color", Color(1.0, 0.95, 0.84, 1.0))
	_chip.add_theme_color_override("font_pressed_color", Color(0.96, 0.86, 0.61, 1.0))
	_apply_chip_style(Color(0.82, 0.69, 0.43, 0.62))
	_chip.pressed.connect(func() -> void: chip_requested.emit())
	UiIconHelper.attach_button(_chip, &"ui.play", 14, "Open guided tutorial")
	_root.add_child(_chip)

	_card.visible = false
	_chip.visible = false
	_mode = &"inactive"


func _make_header_button(node_name: String, label_text: String, tooltip: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = label_text
	button.tooltip_text = tooltip
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.custom_minimum_size = HEADER_BUTTON_MIN_SIZE
	WarsOfZurnaTheme.apply_button_role(button, &"GhostButton", 12)
	button.add_theme_font_override("font", WarsOfZurnaTheme.font(&"button"))
	button.add_theme_color_override("font_color", Color(0.86, 0.79, 0.62, 0.98))
	button.add_theme_color_override("font_hover_color", Color(1.0, 0.95, 0.84, 1.0))
	button.add_theme_color_override("font_pressed_color", Color(0.96, 0.86, 0.61, 1.0))
	button.add_theme_color_override("font_focus_color", Color(1.0, 0.95, 0.84, 1.0))
	for state: String in ["normal", "hover", "pressed", "focus"]:
		if state == "focus":
			button.add_theme_stylebox_override("focus", WarsOfZurnaTheme.focus_styles())
			continue
		var box: StyleBoxFlat = WarsOfZurnaTheme.panel_box(
			Color(0.08, 0.10, 0.13, 0.85), Color(0.82, 0.69, 0.43, 0.45), 5, 1
		)
		box.content_margin_left = 7.0
		box.content_margin_right = 7.0
		box.content_margin_top = 2.0
		box.content_margin_bottom = 2.0
		if state == "hover":
			box.bg_color = Color(0.82, 0.69, 0.43, 0.22)
			box.border_color = Color(0.96, 0.86, 0.61, 0.85)
		elif state == "pressed":
			box.bg_color = Color(0.82, 0.69, 0.43, 0.32)
		button.add_theme_stylebox_override(state, box)
	return button


func _apply_chip_style(border: Color) -> void:
	if _chip == null:
		return
	for state: String in ["normal", "hover", "pressed", "focus"]:
		if state == "focus":
			_chip.add_theme_stylebox_override("focus", WarsOfZurnaTheme.focus_styles())
			continue
		var fill: Color = Color(0.045, 0.062, 0.086, 0.95)
		var line: Color = border
		if state == "hover":
			line = Color(0.96, 0.86, 0.61, 0.95)
		elif state == "pressed":
			fill = Color(0.09, 0.11, 0.14, 0.97)
		_chip.add_theme_stylebox_override(state, WarsOfZurnaTheme.panel_box(fill, line, 15, 1, 6, 2.0))


# --- Public view API ----------------------------------------------------------

## Renders [param view]: {mode ("expanded" | "collapsed" | "launcher" |
## "inactive" | "completed"), kicker, title, instruction, hint, progress_visible,
## progress_ratio, progress_text, chip_text, completed}. Unknown modes hide
## both card and chip. Safe before _ready() (deferred until the node is built).
func apply_view(view: Dictionary) -> void:
	if not is_node_ready():
		return
	if not _built:
		_build()
	_set_gamepad_reachability(ControllerHintBar.is_gamepad_last_input())
	var mode: StringName = StringName(str(view.get("mode", &"inactive")))
	_mode = mode
	_completed = bool(view.get("completed", false))
	if mode == &"expanded" or mode == &"completed":
		_card.visible = true
		_chip.visible = false
		_kicker_label.text = str(view.get("kicker", "GUIDED TUTORIAL"))
		if _step_icon != null:
			var glyph: StringName = &"ui.check" if mode == &"completed" else &"ui.play"
			_step_icon.texture = UiGlyphIcons.get_icon(glyph)
		_title_label.text = str(view.get("title", ""))
		_instruction_label.text = str(view.get("instruction", ""))
		_hint_label.text = str(view.get("hint", ""))
		_hint_label.visible = not _hint_label.text.is_empty()
		var show_progress: bool = bool(view.get("progress_visible", false))
		_progress_bar.visible = show_progress
		_progress_label.visible = show_progress
		var ratio: float = clampf(float(view.get("progress_ratio", 0.0)), 0.0, 1.0)
		_progress_bar.value = ratio * 100.0
		_progress_label.text = str(view.get("progress_text", ""))
		_progress_caption.text = str(view.get("progress_caption", "STEP PROGRESS"))
		_progress_caption.visible = show_progress
		_hide_button.text = "Close" if mode == &"completed" else "Hide"
		_hide_button.tooltip_text = (
			"Close the completed tutorial card" if mode == &"completed"
			else "Collapse to a small Tutorial chip"
		)
		_skip_button.visible = mode != &"completed"
		_card.add_theme_stylebox_override(
			"panel",
			WarsOfZurnaTheme.panel_box(
				CARD_BG, CARD_BORDER_DONE if _completed else CARD_BORDER, 8, 1 if not _completed else 2, 10, 3.0
			)
		)
		_apply_chip_style(CARD_BORDER_DONE if _completed else CARD_BORDER)
		_release_hidden_focus()
		return
	_card.visible = false
	if mode == &"collapsed" or mode == &"launcher":
		_chip.visible = true
		_chip.text = str(view.get("chip_text", "Tutorial"))
		_chip.tooltip_text = (
			"Show the guided tutorial step" if mode == &"collapsed"
			else "Open the guided tutorial"
		)
		_apply_chip_style(CARD_BORDER if mode == &"collapsed" else Color(0.72, 0.76, 0.80, 0.55))
		_release_hidden_focus()
		return
	_chip.visible = false
	_release_hidden_focus()


## Drops focus owned by a tutorial control once its panel/control is hidden.
func _release_hidden_focus() -> void:
	if _has_tutorial_focus() and not _is_tutorial_focus_owner():
		_release_tutorial_focus()


func get_mode() -> StringName:
	return _mode


func is_card_visible() -> bool:
	return _card != null and _card.visible


func is_chip_visible() -> bool:
	return _chip != null and _chip.visible


func get_card() -> Control:
	return _card


func get_chip() -> Button:
	return _chip


func get_title_label() -> Label:
	return _title_label


func get_instruction_label() -> Label:
	return _instruction_label


func get_kicker_label() -> Label:
	return _kicker_label


func get_hint_label() -> Label:
	return _hint_label


func get_progress_bar() -> ProgressBar:
	return _progress_bar


func get_progress_label() -> Label:
	return _progress_label


func get_progress_caption() -> Label:
	return _progress_caption


func get_hide_button() -> Button:
	return _hide_button


func get_skip_button() -> Button:
	return _skip_button


func get_card_rect() -> Rect2:
	return _card.get_global_rect() if _card != null and _card.visible else Rect2()


func get_chip_rect() -> Rect2:
	return _chip.get_global_rect() if _chip != null and _chip.visible else Rect2()
