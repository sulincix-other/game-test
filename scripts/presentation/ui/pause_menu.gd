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

const DEFAULT_SUBTITLE: String = "Skirmish vs AI — Test Valley"

var _open: bool = false
var _built: bool = false
var _refs_ready: bool = false

@onready var _root: Control = $Root
@onready var _subtitle_label: Label = %SubtitleLabel
@onready var _resume_button: Button = %ResumeButton
@onready var _settings_button: Button = %SettingsButton
@onready var _controls_button: Button = %ControlsButton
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
	if _restart_button != null:
		_restart_button.pressed.connect(_on_restart_pressed)
	if _main_menu_button != null:
		_main_menu_button.pressed.connect(_on_main_menu_pressed)
	_refs_ready = true


# --- Public API ---------------------------------------------------------------

func open() -> void:
	_ensure_ready()
	_open = true
	visible = true
	if _resume_button != null:
		_resume_button.grab_focus()


func close() -> void:
	_ensure_ready()
	_open = false
	visible = false


func is_open() -> bool:
	return _open


## Removes/restores keyboard focus on the pause buttons while a modal overlay
## (the shared Settings overlay) sits above the pause menu.
func set_input_blocked(blocked: bool) -> void:
	if not is_node_ready():
		return
	_ensure_ready()
	for button: Button in [
		_resume_button, _settings_button, _controls_button,
		_restart_button, _main_menu_button,
	]:
		if button != null and is_instance_valid(button):
			button.focus_mode = Control.FOCUS_NONE if blocked else Control.FOCUS_ALL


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


func get_restart_button() -> Button:
	return _restart_button


func get_main_menu_button() -> Button:
	return _main_menu_button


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
	for button: Button in [_settings_button, _controls_button, _restart_button, _main_menu_button]:
		if button == null:
			continue
		BannerfallTheme.apply_button_role(button, &"GhostButton", 15)
	if _main_menu_button != null:
		_main_menu_button.add_theme_color_override("font_hover_color", Color(1.0, 0.84, 0.78, 1.0))
