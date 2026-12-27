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
## Emitted when the pause menu's Help button is pressed. The embedded
## [HelpOverlay] already opens itself; the signal exists for extra wiring.
signal help_requested()

const DEFAULT_SUBTITLE: String = "Skirmish vs AI — Test Valley"

var _open: bool = false
var _built: bool = false
var _refs_ready: bool = false
var _input_blocked_by_parent: bool = false
var _help_overlay: HelpOverlay = null

@onready var _root: Control = $Root
@onready var _subtitle_label: Label = %SubtitleLabel
@onready var _resume_button: Button = %ResumeButton
@onready var _settings_button: Button = %SettingsButton
@onready var _controls_button: Button = %ControlsButton
@onready var _help_button: Button = %HelpButton
@onready var _restart_button: Button = %RestartButton
@onready var _main_menu_button: Button = %MainMenuButton


func _ready() -> void:
	_ensure_ready()
	visible = _open


func _ensure_ready() -> void:
	if _built or not is_node_ready():
		return
	_built = true
	_root.theme = BannerfallTheme.get_theme()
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
	if _main_menu_button != null:
		_main_menu_button.pressed.connect(_on_main_menu_pressed)
	_setup_help_overlay()
	_refs_ready = true
	_apply_button_focus_state()


# --- Public API ---------------------------------------------------------------

func open() -> void:
	_ensure_ready()
	_open = true
	visible = true
	if _resume_button != null:
		_resume_button.grab_focus()


func close() -> void:
	_ensure_ready()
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


# --- Help Codex overlay -------------------------------------------------------

## Opens the embedded Help Codex above the pause menu. Esc closes the codex
## first (handled by the overlay itself); the pause menu stays open underneath.
func open_help(section_id: StringName = &"") -> void:
	_ensure_ready()
	_setup_help_overlay()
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
	_apply_button_focus_state()
	if _open and not _input_blocked_by_parent and _help_button != null and is_instance_valid(_help_button):
		if _help_button.is_inside_tree() and _help_button.is_visible_in_tree() and _help_button.focus_mode != Control.FOCUS_NONE:
			_help_button.grab_focus()


func _all_buttons() -> Array[Button]:
	var buttons: Array[Button] = []
	for raw_button: Variant in [
		_resume_button, _settings_button, _controls_button, _help_button,
		_restart_button, _main_menu_button,
	]:
		var button: Button = raw_button as Button
		if button != null and is_instance_valid(button):
			buttons.append(button)
	return buttons


func _apply_button_focus_state() -> void:
	if not _refs_ready:
		return
	var focus_enabled: bool = not _input_blocked_by_parent and not is_help_open()
	for button: Button in _all_buttons():
		button.focus_mode = Control.FOCUS_ALL if focus_enabled else Control.FOCUS_NONE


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


# --- Styling ------------------------------------------------------------------

func _style_buttons() -> void:
	if _resume_button != null:
		BannerfallTheme.apply_button_role(_resume_button, &"PrimaryButton", 17)
	for button: Button in [_settings_button, _controls_button, _help_button, _restart_button, _main_menu_button]:
		if button == null:
			continue
		BannerfallTheme.apply_button_role(button, &"GhostButton", 15)
	if _main_menu_button != null:
		_main_menu_button.add_theme_color_override("font_hover_color", Color(1.0, 0.84, 0.78, 1.0))
