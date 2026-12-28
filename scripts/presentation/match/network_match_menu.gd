class_name NetworkMatchMenu
extends RefCounted
## Shared [PauseMenu] + [SettingsOverlay] host for the networked skirmish match.
##
## Reuses the exact same pause/settings scenes as the single-player match.
## The local menu never pauses server simulation (the match keeps running on
## the dedicated server); opening it only blocks local input/HUD interaction.
## Surrender maps to the server-authoritative forfeit (leave room), Main Menu
## leaves the room, Restart is hidden (rematches happen from the result panel).

const PAUSE_MENU_SCENE_PATH: String = "res://scenes/ui/pause_menu.tscn"
const SETTINGS_OVERLAY_SCENE_PATH: String = "res://scenes/ui/settings_overlay.tscn"

var _match: NetworkSkirmishMatch = null
var _pause_menu: PauseMenu = null
var _settings_overlay: SettingsOverlay = null
var _open: bool = false


func setup(match_node: NetworkSkirmishMatch) -> void:
	_match = match_node
	if _match == null:
		return
	var pause_scene: PackedScene = load(PAUSE_MENU_SCENE_PATH) as PackedScene
	if pause_scene != null:
		_pause_menu = pause_scene.instantiate() as PauseMenu
		if _pause_menu != null:
			_pause_menu.name = "PauseMenu"
			_match.add_child(_pause_menu)
			_pause_menu.set_surrender_available(false)
			var restart_button: Button = _pause_menu.get_restart_button()
			if restart_button != null:
				restart_button.visible = false
			_pause_menu.resumed.connect(close_pause_menu)
			_pause_menu.settings_requested.connect(open_settings)
			_pause_menu.surrender_requested.connect(_on_surrender_requested)
			_pause_menu.main_menu_requested.connect(_on_pause_main_menu_requested)
	var overlay_scene: PackedScene = load(SETTINGS_OVERLAY_SCENE_PATH) as PackedScene
	if overlay_scene != null:
		_settings_overlay = overlay_scene.instantiate() as SettingsOverlay
		if _settings_overlay != null:
			_settings_overlay.name = "SettingsOverlay"
			_match.add_child(_settings_overlay)
			_settings_overlay.handle_cancel_input = false
			_settings_overlay.closed.connect(_on_settings_closed)
			_settings_overlay.setting_changed.connect(_on_setting_changed)


func get_pause_menu() -> PauseMenu:
	return _pause_menu


func get_settings_overlay() -> SettingsOverlay:
	return _settings_overlay


func is_open() -> bool:
	return _open


func is_pause_open() -> bool:
	return _pause_menu != null and _pause_menu.is_open()


func is_settings_open() -> bool:
	return _settings_overlay != null and _settings_overlay.is_open()


func is_surrender_confirm_open() -> bool:
	return _pause_menu != null and _pause_menu.is_surrender_confirm_open()


func close_surrender_confirm() -> void:
	if _pause_menu != null:
		_pause_menu.close_surrender_confirm()


## Opens the shared pause overlay (no server pause: the match keeps running).
func open_pause_menu() -> void:
	if _match == null or _pause_menu == null or _pause_menu.is_open():
		return
	if _match.is_match_over() or not _match.is_session_active() \
			or _match.is_paused_for_reconnect() or _match.is_reconnecting():
		return
	_match.get_hud().close_secondary_panel()
	_pause_menu.set_subtitle(_match.get_map_subtitle())
	_pause_menu.set_surrender_available(_match.can_surrender())
	_pause_menu.open()
	_set_menu_open(true)


func close_pause_menu() -> void:
	if _settings_overlay != null and _settings_overlay.is_open():
		_settings_overlay.close()
	if _pause_menu != null:
		_pause_menu.set_input_blocked(false)
		if _pause_menu.is_open():
			_pause_menu.close()
	if _open:
		_set_menu_open(false)


func open_settings(tab: StringName = &"game") -> void:
	if _match == null:
		return
	if _pause_menu != null and not _pause_menu.is_open():
		_pause_menu.set_subtitle(_match.get_map_subtitle())
		_pause_menu.set_surrender_available(_match.can_surrender())
		_pause_menu.open()
		_set_menu_open(true)
	if _settings_overlay != null:
		_settings_overlay.open(tab)
		if _pause_menu != null and _pause_menu.is_open():
			_pause_menu.set_input_blocked(true)


## Closes settings/pause layers when leaving or a match ends.
func force_close() -> void:
	if _settings_overlay != null and _settings_overlay.is_open():
		_settings_overlay.close()
	if _pause_menu != null:
		_pause_menu.set_input_blocked(false)
		if _pause_menu.is_open():
			_pause_menu.close()
	if _open:
		_set_menu_open(false)


func _set_menu_open(open: bool) -> void:
	_open = open
	_match.notify_menu_state_changed(open)


func _on_settings_closed() -> void:
	if _pause_menu != null and _pause_menu.is_open():
		_pause_menu.set_input_blocked(false)
		var resume_button: Button = _pause_menu.get_resume_button()
		if resume_button != null and is_instance_valid(resume_button):
			resume_button.grab_focus()
	else:
		close_pause_menu()


func _on_setting_changed(_key: StringName, _value: Variant) -> void:
	if _match != null and _match.get_hud() != null:
		_match.get_hud().set_controls_visible(bool(GameSettings.get_value(&"show_controls_in_match")))


func _on_surrender_requested() -> void:
	close_pause_menu()
	if _match != null:
		_match.on_menu_surrender_requested()


func _on_pause_main_menu_requested() -> void:
	close_pause_menu()
	if _match != null:
		_match.on_menu_leave_requested()
