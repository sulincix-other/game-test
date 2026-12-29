class_name PauseMenu
extends CanvasLayer
## Compact in-match pause overlay presented above a paused skirmish.
##
## Presentation-only: the match owns simulation pausing and reacts to the
## [signal settings_requested], [signal restart_requested], [signal main_menu_requested]
## and [signal resumed] intents.

signal resumed()
signal restart_requested()
signal main_menu_requested()
signal settings_requested(tab: StringName)
## Emitted when the player confirms Surrender in the confirmation modal. The
## match forwards this to the world's authoritative resign API.
signal surrender_requested()
## Emitted when the pause menu's Help button is pressed. The embedded
## [HelpOverlay] already opens itself; the signal exists for extra wiring.
signal help_requested()

const DEFAULT_SUBTITLE: String = "Skirmish vs AI — Test Valley"
const SURRENDER_CONFIRM_TEXT: String = "Surrender and end the match?"

var _open: bool = false
var _built: bool = false
var _refs_ready: bool = false
var _input_blocked_by_parent: bool = false
var _help_overlay: HelpOverlay = null
var _surrender_available: bool = false
var _confirm_open: bool = false
var _confirm_overlay: Control = null
var _confirm_title_label: Label = null
var _confirm_message_label: Label = null
var _confirm_button: Button = null
var _cancel_button: Button = null
var _built_text_size: int = -1

@onready var _root: Control = $Root
@onready var _subtitle_label: Label = %SubtitleLabel
@onready var _resume_button: Button = %ResumeButton
@onready var _settings_button: Button = %SettingsButton
@onready var _controls_button: Button = %ControlsButton
@onready var _help_button: Button = %HelpButton
@onready var _restart_button: Button = %RestartButton
@onready var _surrender_button: Button = %SurrenderButton
@onready var _main_menu_button: Button = %MainMenuButton
@onready var _footer_hint_label: Label = %FooterHint


func _ready() -> void:
	_ensure_ready()
	visible = _open


## Keeps the Esc / Help / HUD footer and the Help button tooltip in sync with
## the live InputMap while the pause menu is on screen (for example right after
## rebinding a key in the Settings overlay underneath).
func _process(_delta: float) -> void:
	if _open:
		refresh_binding_hints()
		if _built_text_size != int(GameSettings.get_value(&"text_size")):
			_style_buttons()


func _ensure_ready() -> void:
	if _built or not is_node_ready():
		return
	_built = true
	_root.theme = WarsOfZurnaTheme.get_theme()
	WarsOfZurnaTheme.bind_text_size_refresh(_root)
	ControllerHintBar.attach(
		_root, ControllerHintBar.standard_hints([{"glyph": "L/R", "label": "Adjust"}])
	)
	_style_buttons()
	if _resume_button != null:
		_resume_button.pressed.connect(_on_resume_pressed)
	if _settings_button != null:
		_settings_button.pressed.connect(_on_settings_pressed)
	if _controls_button != null:
		_controls_button.pressed.connect(_on_controls_pressed)
	if _help_button != null:
		_help_button.pressed.connect(_on_help_pressed)
	if _restart_button != null:
		_restart_button.pressed.connect(_on_restart_pressed)
	if _surrender_button != null:
		_surrender_button.pressed.connect(_on_surrender_pressed)
		_surrender_button.visible = _surrender_available
	if _main_menu_button != null:
		_main_menu_button.pressed.connect(_on_main_menu_pressed)
	_setup_surrender_confirm()
	_setup_help_overlay()
	_refs_ready = true
	_apply_button_focus_state()
	refresh_binding_hints()


# --- Public API ---------------------------------------------------------------

func open() -> void:
	_ensure_ready()
	_open = true
	visible = true
	close_surrender_confirm()
	refresh_binding_hints()
	var hints: ControllerHintBar = _root.get_node_or_null(ControllerHintBar.NODE_NAME) as ControllerHintBar
	if hints != null:
		hints.sync_with_last_input()
	if _resume_button != null:
		_resume_button.grab_focus()


## Rebuilds the footer and Help tooltip from the current input bindings.
## Called on open, while visible and whenever a child overlay closes.
func refresh_binding_hints() -> void:
	if not is_node_ready():
		return
	var help_key: String = HelpContentBuilder.get_action_keys_text(&"toggle_help", "F1")
	if _footer_hint_label != null:
		var footer_text: String = _compute_footer_hint_text(help_key)
		if _footer_hint_label.text != footer_text:
			_footer_hint_label.text = footer_text
		# Gamepad play relies on the controller hint pill; hide the keyboard
		# footer line so both prompts never compete (mirrors the result panel).
		var show_keyboard_hint: bool = not ControllerHintBar.is_gamepad_last_input()
		if _footer_hint_label.visible != show_keyboard_hint:
			_footer_hint_label.visible = show_keyboard_hint
	if _help_button != null:
		var tooltip: String = "Open the Help Codex (%s)" % help_key
		if _help_button.tooltip_text != tooltip:
			_help_button.tooltip_text = tooltip


func get_footer_hint_text() -> String:
	if _footer_hint_label != null:
		return _footer_hint_label.text
	return _compute_footer_hint_text(HelpContentBuilder.get_action_keys_text(&"toggle_help", "F1"))


func _compute_footer_hint_text(help_key: String) -> String:
	var cancel_key: String = HelpContentBuilder.get_action_keys_text(&"cancel_action", "Esc")
	var hud_key: String = HelpContentBuilder.get_action_keys_text(&"toggle_hud", "H / F10")
	return "%s — resume · %s — Help · %s — toggle HUD" % [cancel_key, help_key, hud_key]


func close() -> void:
	_ensure_ready()
	close_surrender_confirm()
	if _help_overlay != null and _help_overlay.is_open():
		_help_overlay.close()
	_open = false
	visible = false


func is_open() -> bool:
	return _open


## Removes/restores keyboard focus on the pause buttons while a modal overlay
## (the shared Settings overlay or the Help Codex) sits above the pause menu.
func set_input_blocked(blocked: bool) -> void:
	if not is_node_ready():
		return
	_ensure_ready()
	_input_blocked_by_parent = blocked
	if blocked:
		close_surrender_confirm()
	_apply_button_focus_state()


func set_subtitle(text: String) -> void:
	_ensure_ready()
	if _subtitle_label == null:
		return
	var trimmed: String = text.strip_edges()
	_subtitle_label.text = trimmed if not trimmed.is_empty() else DEFAULT_SUBTITLE


func get_subtitle_text() -> String:
	if _subtitle_label != null:
		return _subtitle_label.text
	return DEFAULT_SUBTITLE


func get_overlay_root() -> Control:
	return _root if is_node_ready() else null


func get_resume_button() -> Button:
	return _resume_button


func get_settings_button() -> Button:
	return _settings_button


func get_controls_button() -> Button:
	return _controls_button


func get_help_button() -> Button:
	return _help_button


func get_restart_button() -> Button:
	return _restart_button


func get_main_menu_button() -> Button:
	return _main_menu_button


func get_surrender_button() -> Button:
	return _surrender_button


## Enables/hides the Surrender button. Matches hide it when the world exposes
## no authoritative resign/forfeit API so a client can never fake a result.
func set_surrender_available(available: bool) -> void:
	_ensure_ready()
	_surrender_available = available
	if _surrender_button != null:
		_surrender_button.visible = available
	if not available:
		close_surrender_confirm()
	_apply_button_focus_state()


func is_surrender_available() -> bool:
	return _surrender_available


## Opens the "Surrender and end the match?" confirmation modal.
func open_surrender_confirm() -> bool:
	_ensure_ready()
	if not _surrender_available or not _open or _confirm_overlay == null:
		return false
	_confirm_open = true
	_confirm_overlay.visible = true
	_apply_button_focus_state()
	if _cancel_button != null and _cancel_button.is_visible_in_tree():
		_cancel_button.grab_focus()
	return true


func close_surrender_confirm() -> void:
	_confirm_open = false
	if _confirm_overlay != null and is_instance_valid(_confirm_overlay):
		_confirm_overlay.visible = false
	_apply_button_focus_state()


func is_surrender_confirm_open() -> bool:
	return _confirm_open and _confirm_overlay != null and _confirm_overlay.visible


func get_surrender_confirm_text() -> String:
	return _confirm_message_label.text if _confirm_message_label != null else SURRENDER_CONFIRM_TEXT


func get_surrender_confirm_label() -> Label:
	return _confirm_message_label


func get_surrender_confirm_button() -> Button:
	return _confirm_button


func get_surrender_cancel_button() -> Button:
	return _cancel_button


## Accepts surrender: closes the modal and emits [signal surrender_requested].
func confirm_surrender() -> void:
	if not is_surrender_confirm_open():
		return
	_confirm_open = false
	if _confirm_overlay != null:
		_confirm_overlay.visible = false
	_apply_button_focus_state()
	surrender_requested.emit()


func _setup_surrender_confirm() -> void:
	if _confirm_overlay != null and is_instance_valid(_confirm_overlay):
		return
	var overlay := ColorRect.new()
	overlay.name = "SurrenderConfirm"
	overlay.visible = false
	overlay.color = Color(0.012, 0.02, 0.035, 0.72)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(overlay)
	_confirm_overlay = overlay
	var center := CenterContainer.new()
	center.name = "Center"
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.theme_type_variation = &"HudPanel"
	panel.custom_minimum_size = Vector2(380.0, 0.0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(panel)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	_confirm_title_label = Label.new()
	_confirm_title_label.name = "ConfirmTitle"
	_confirm_title_label.text = "SURRENDER"
	_confirm_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	WarsOfZurnaTheme.apply_scaled_font(_confirm_title_label, 14)
	_confirm_title_label.add_theme_color_override("font_color", Color(0.96, 0.72, 0.62, 1.0))
	column.add_child(_confirm_title_label)
	_confirm_message_label = Label.new()
	_confirm_message_label.name = "ConfirmMessage"
	_confirm_message_label.text = SURRENDER_CONFIRM_TEXT
	_confirm_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_message_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	WarsOfZurnaTheme.apply_scaled_font(_confirm_message_label, 16)
	_confirm_message_label.add_theme_color_override("font_color", Color(0.91, 0.89, 0.83, 1.0))
	column.add_child(_confirm_message_label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	column.add_child(row)
	_cancel_button = Button.new()
	_cancel_button.name = "SurrenderCancelButton"
	_cancel_button.text = "Cancel"
	_cancel_button.custom_minimum_size = Vector2(140.0, 40.0)
	WarsOfZurnaTheme.apply_button_role(_cancel_button, &"PrimaryButton", 15)
	UiIconHelper.attach_button(_cancel_button, &"ui.cross", 17, "Cancel surrender")
	for color_key: String in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
		_cancel_button.add_theme_color_override(color_key, Color(0.09, 0.08, 0.055, 1.0))
	_cancel_button.pressed.connect(_on_surrender_cancel_pressed)
	row.add_child(_cancel_button)
	_confirm_button = Button.new()
	_confirm_button.name = "SurrenderConfirmButton"
	_confirm_button.text = "Surrender"
	_confirm_button.custom_minimum_size = Vector2(160.0, 40.0)
	WarsOfZurnaTheme.apply_button_role(_confirm_button, &"GhostButton", 15)
	UiIconHelper.attach_button(_confirm_button, &"ui.surrender", 17, "Confirm surrender")
	_confirm_button.add_theme_color_override("font_hover_color", Color(1.0, 0.78, 0.68, 1.0))
	_confirm_button.pressed.connect(_on_surrender_confirm_pressed)
	row.add_child(_confirm_button)
	_cancel_button.focus_neighbor_right = _cancel_button.get_path_to(_confirm_button)
	_confirm_button.focus_neighbor_left = _confirm_button.get_path_to(_cancel_button)


# --- Help Codex overlay -------------------------------------------------------

## Opens the embedded Help Codex above the pause menu. Esc closes the codex
## first (handled by the overlay itself); the pause menu stays open underneath.
func open_help(section_id: StringName = &"") -> void:
	_ensure_ready()
	_setup_help_overlay()
	refresh_binding_hints()
	if _help_overlay != null:
		_help_overlay.open(section_id)
	_apply_button_focus_state()


func close_help() -> void:
	if _help_overlay != null and _help_overlay.is_open():
		_help_overlay.close()
	_apply_button_focus_state()


func is_help_open() -> bool:
	return _help_overlay != null and _help_overlay.is_open()


func get_help_overlay() -> HelpOverlay:
	_setup_help_overlay()
	return _help_overlay


func _setup_help_overlay() -> void:
	if _help_overlay != null and is_instance_valid(_help_overlay):
		return
	var packed: PackedScene = load("res://scenes/ui/help_overlay.tscn") as PackedScene
	if packed == null:
		return
	_help_overlay = packed.instantiate() as HelpOverlay
	if _help_overlay == null:
		return
	_help_overlay.name = "HelpOverlay"
	add_child(_help_overlay)
	if not _help_overlay.closed.is_connected(_on_help_closed):
		_help_overlay.closed.connect(_on_help_closed)


func _on_help_pressed() -> void:
	open_help(&"")
	help_requested.emit()


func _on_help_closed() -> void:
	refresh_binding_hints()
	_apply_button_focus_state()
	if _open and not _input_blocked_by_parent and _help_button != null and is_instance_valid(_help_button):
		if _help_button.is_inside_tree() and _help_button.is_visible_in_tree() and _help_button.focus_mode != Control.FOCUS_NONE:
			_help_button.grab_focus()


func _all_buttons() -> Array[Button]:
	var buttons: Array[Button] = []
	for raw_button: Variant in [
		_resume_button, _settings_button, _controls_button, _help_button,
		_restart_button, _surrender_button, _main_menu_button,
	]:
		var button: Button = raw_button as Button
		if button != null and is_instance_valid(button):
			buttons.append(button)
	return buttons


func _apply_button_focus_state() -> void:
	if not _refs_ready:
		return
	var focus_enabled: bool = (
		not _input_blocked_by_parent and not is_help_open() and not _confirm_open
	)
	for button: Button in _all_buttons():
		button.focus_mode = Control.FOCUS_ALL if focus_enabled else Control.FOCUS_NONE
	var confirm_focus: Control.FocusMode = (
		Control.FOCUS_ALL if _confirm_open and not _input_blocked_by_parent else Control.FOCUS_NONE
	)
	for button: Button in [_cancel_button, _confirm_button]:
		if button != null and is_instance_valid(button):
			button.focus_mode = confirm_focus


# --- Handlers -----------------------------------------------------------------

func _on_resume_pressed() -> void:
	close()
	resumed.emit()


func _on_settings_pressed() -> void:
	settings_requested.emit(SettingsOverlay.TAB_GAME)


func _on_controls_pressed() -> void:
	settings_requested.emit(SettingsOverlay.TAB_CONTROLS)


func _on_restart_pressed() -> void:
	restart_requested.emit()


func _on_main_menu_pressed() -> void:
	main_menu_requested.emit()


func _on_surrender_pressed() -> void:
	open_surrender_confirm()


func _on_surrender_cancel_pressed() -> void:
	if not _confirm_open:
		return
	close_surrender_confirm()
	if _open and not _input_blocked_by_parent and _surrender_button != null and _surrender_button.visible:
		_surrender_button.grab_focus()


func _on_surrender_confirm_pressed() -> void:
	confirm_surrender()


# --- Styling ------------------------------------------------------------------

func _style_buttons() -> void:
	_built_text_size = int(GameSettings.get_value(&"text_size"))
	if _resume_button != null:
		WarsOfZurnaTheme.apply_button_role(_resume_button, &"PrimaryButton", 17)
	for button: Button in [_settings_button, _controls_button, _help_button, _restart_button, _surrender_button, _main_menu_button]:
		if button == null:
			continue
		WarsOfZurnaTheme.apply_button_role(button, &"GhostButton", 15)
	UiIconHelper.attach_button(_resume_button, &"ui.play", 20, "Resume")
	UiIconHelper.attach_button(_settings_button, &"ui.gear", 18, "Settings")
	UiIconHelper.attach_button(_controls_button, &"ui.controls", 18, "Controls")
	UiIconHelper.attach_button(_help_button, &"ui.help", 18, "Help")
	UiIconHelper.attach_button(_restart_button, &"ui.restart", 18, "Restart")
	UiIconHelper.attach_button(_surrender_button, &"ui.surrender", 18, "Surrender")
	UiIconHelper.attach_button(_main_menu_button, &"ui.exit", 18, "Main Menu")
	for color_key: String in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
		if _resume_button != null:
			_resume_button.add_theme_color_override(color_key, Color(0.09, 0.08, 0.055, 1.0))
	if _surrender_button != null:
		_surrender_button.add_theme_color_override("font_hover_color", Color(1.0, 0.78, 0.68, 1.0))
	if _main_menu_button != null:
		_main_menu_button.add_theme_color_override("font_hover_color", Color(1.0, 0.84, 0.78, 1.0))
	if _root != null:
		WarsOfZurnaTheme.refresh_scaled_fonts(_root)
