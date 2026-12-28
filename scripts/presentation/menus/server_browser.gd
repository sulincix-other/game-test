class_name ServerBrowser
extends Control
## Presentation layer for the online skirmish room browser.
##
## Root of `res://scenes/multiplayer/server_browser.tscn` is named
## `DedicatedServer` and carries a child `Bridge` ([DedicatedServerBridge]) so
## RPCs match the dedicated server's `/root/DedicatedServer/Bridge` path. The
## scene lists rooms through [DedicatedRoomClient]; creating or joining a room
## hands off to the skirmish lobby scene where the server owns slots, settings,
## ready-up and match start.

signal navigation_requested(scene_path: String)

const LOBBY_SCENE_PATH: String = "res://scenes/menus/skirmish_lobby.tscn"
const MENU_SCENE_PATH: String = "res://scenes/menus/main_menu.tscn"
const DEFAULT_ADDRESS: String = "127.0.0.1"
const DEFAULT_PORT_TEXT: String = "7000"
const PORT_MIN: int = 1024
const PORT_MAX: int = 65535

const COLOR_BG := Color(0.043, 0.063, 0.09, 1.0)
const COLOR_PANEL := Color(0.058, 0.082, 0.112, 0.96)
const COLOR_CARD := Color(0.078, 0.106, 0.142, 0.95)
const COLOR_BRASS := Color(0.858, 0.714, 0.42, 1.0)
const COLOR_BRASS_SOFT := Color(0.78, 0.635, 0.353, 0.6)
const COLOR_CREAM := Color(0.945, 0.925, 0.875, 1.0)
const COLOR_MUTED := Color(0.68, 0.73, 0.79, 0.95)
const COLOR_DIM := Color(0.56, 0.62, 0.69, 0.9)
const COLOR_ERROR := Color(1.0, 0.655, 0.596, 1.0)
const COLOR_OK := Color(0.72, 0.86, 0.62, 1.0)

@onready var _bridge: DedicatedServerBridge = $Bridge as DedicatedServerBridge

## Public test/automation switch: when false, lobby navigation only prepares
## the launch hand-off and emits navigation_requested.
var navigation_enabled: bool = true

var _client: DedicatedRoomClient = null
var _rooms_signature: String = ""
var _shown_error: String = ""
var _room_row_ids: Array[String] = []

var _address_input: LineEdit = null
var _port_input: LineEdit = null
var _name_input: LineEdit = null
var _password_input: LineEdit = null
var _connect_button: Button = null
var _filter_bar: ServerBrowserFilterBar = null
var _quick_match_button: Button = null
var _back_button: Button = null
var _status_label: Label = null
var _error_label: Label = null
var _server_label: Label = null
var _tip_label: Label = null
var _browser_box: VBoxContainer = null
var _room_list_box: VBoxContainer = null
var _empty_label: Label = null
var _create_input: LineEdit = null
var _create_skirmish_button: Button = null
var _skirmish_hint_label: Label = null
var _refresh_button: Button = null


func _ready() -> void:
	theme = WarsOfZurnaTheme.get_theme()
	var bridge: DedicatedServerBridge = get_node_or_null(^"Bridge") as DedicatedServerBridge
	if bridge == null:
		bridge = DedicatedServerBridge.new()
		bridge.name = "Bridge"
		add_child(bridge)
		_bridge = bridge
	_client = DedicatedRoomClient.new()
	_client.configure(_bridge)
	_build_ui()
	WarsOfZurnaTheme.bind_text_size_refresh(self)
	_connect_signals()
	_adopt_or_reset()
	_refresh_view()
	var menu_music := MenuMusicController.new()
	menu_music.name = MenuMusicController.NODE_NAME
	add_child(menu_music)


func _exit_tree() -> void:
	if _client != null:
		_client.disconnect_from_server()
	_client = null


func _process(delta: float) -> void:
	if _client == null:
		return
	_client.tick(delta)
	if _client.get_phase() == DedicatedRoomClient.Phase.CONNECTING:
		_status_label.text = "Connecting to %s:%d" % [_client.get_address(), _client.get_port()]


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or (event as InputEventKey).echo or not event.is_action_pressed("ui_cancel"):
		return
	if not is_visible_in_tree() or not TextFocusGuard.has_text_focus(self):
		return
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	if focus_owner != null:
		focus_owner.release_focus()
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.echo:
			return
		if key_event.pressed and key_event.keycode == KEY_F5:
			if _refresh_button != null and not _refresh_button.disabled:
				accept_event()
				_on_refresh_pressed()
			return
	if not event.is_action_pressed("ui_cancel"):
		return
	accept_event()
	_handle_escape()


# --- Public API (used by tests/automation) -------------------------------------

func get_client() -> DedicatedRoomClient:
	return _client


func get_bridge() -> DedicatedServerBridge:
	return _bridge


func get_status_text() -> String:
	return _status_label.text if _status_label != null else ""


func get_error_text() -> String:
	if _error_label == null or not _error_label.visible:
		return ""
	return _error_label.text


func set_connection_fields(address: String, port_text: String, player_name: String, password: String = "") -> void:
	if _address_input == null:
		return
	_address_input.text = address
	_port_input.text = port_text
	_name_input.text = player_name
	if _password_input != null:
		_password_input.text = password


func get_room_row_ids() -> Array[String]:
	return _room_row_ids.duplicate()


func get_filter_bar() -> ServerBrowserFilterBar:
	return _filter_bar


func set_room_filter(query: String, mode_id: String) -> void:
	if _filter_bar != null:
		_filter_bar.set_filter(query, mode_id)


func get_filter_summary_text() -> String:
	return _filter_bar.get_summary_text() if _filter_bar != null else ""


func get_empty_state_text() -> String:
	if _empty_label == null or not _empty_label.visible:
		return ""
	return _empty_label.text


func get_quick_match_button() -> Button:
	return _quick_match_button


func press_quick_match() -> void:
	_on_quick_match_pressed()


func press_escape() -> void:
	_handle_escape()


func is_browser_visible() -> bool:
	return _browser_box != null and _browser_box.visible


func is_empty_state_visible() -> bool:
	return _empty_label != null and _empty_label.visible


func press_connect() -> void:
	_on_connect_pressed()


func press_disconnect() -> void:
	if _client != null and _client.is_connected_phase():
		_disconnect_locally()


func press_refresh() -> void:
	if _client != null:
		_client.request_refresh_rooms()


func press_join_room(room_id: String) -> void:
	_join_room(room_id)


func press_back_to_menu() -> void:
	_leave_to_menu()


## Skirmish lobby entry points (host/port/player name come from the
## connection card; the lobby scene opens its own fresh connection).
func get_create_skirmish_button() -> Button:
	return _create_skirmish_button


func press_create_skirmish_room(room_name: String = "") -> bool:
	if _create_input != null and not room_name.is_empty():
		_create_input.text = room_name
	return open_create_skirmish_lobby()


func open_create_skirmish_lobby() -> bool:
	var room_name: String = _create_input.text.strip_edges() if _create_input != null else ""
	return _go_to_lobby("create", "", room_name)


func open_join_skirmish_lobby(room_id: String) -> bool:
	if not DedicatedServerBridge.is_valid_room_id(room_id):
		_show_error("Could not join that room.")
		return false
	return _go_to_lobby("join", room_id, "")


func create_browser_room_row_for_test(summary: Dictionary) -> Control:
	return _build_room_row(summary)


# --- UI construction -----------------------------------------------------------

func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = COLOR_BG
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)

	var root_column := VBoxContainer.new()
	root_column.add_theme_constant_override("separation", 14)
	margin.add_child(root_column)
	root_column.add_child(_build_header())

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 18)
	root_column.add_child(body)
	body.add_child(_build_connection_card())
	body.add_child(_build_content_card())

	_fill_default_fields()


func _build_header() -> Control:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 0)
	title_box.add_child(_label("MULTIPLAYER  ·  DEDICATED SERVER", 12, COLOR_BRASS, &"KickerLabel"))
	title_box.add_child(_label("Online Rooms", 30, COLOR_CREAM, &"ScreenTitleLabel"))
	header.add_child(title_box)
	_server_label = _label("Not connected", 14, COLOR_MUTED)
	_server_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_server_label)
	_back_button = Button.new()
	_back_button.name = "BackButton"
	_back_button.text = "Back to Menu"
	_back_button.tooltip_text = "Back to Menu (Esc)."
	_back_button.custom_minimum_size = Vector2(150, 42)
	_back_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_button(_back_button, false)
	_back_button.pressed.connect(_leave_to_menu)
	header.add_child(_back_button)
	return header


func _build_connection_card() -> Control:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(372, 0)
	card.add_theme_stylebox_override("panel", _panel_style(COLOR_PANEL, COLOR_BRASS_SOFT, 12))
	var margin := _margin(22, 20, 22, 20)
	card.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 9)
	margin.add_child(column)
	column.add_child(_label("CONNECTION", 13, COLOR_BRASS, &"KickerLabel"))
	column.add_child(_label("Server address", 12, COLOR_BRASS.lerp(COLOR_CREAM, 0.35)))
	_address_input = _line_edit("127.0.0.1", "192.168.1.20 or hostname", 64)
	_address_input.text_submitted.connect(_on_connect_field_submitted)
	_address_input.tooltip_text = "Server address or hostname. Press Enter to connect."
	column.add_child(_address_input)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	column.add_child(row)
	var port_box := VBoxContainer.new()
	port_box.custom_minimum_size = Vector2(112, 0)
	port_box.add_child(_label("Port", 12, COLOR_BRASS.lerp(COLOR_CREAM, 0.35)))
	_port_input = _line_edit(DEFAULT_PORT_TEXT, "7000", 5)
	_port_input.text_submitted.connect(_on_connect_field_submitted)
	_port_input.tooltip_text = "Server port (1024 to 65535). Press Enter to connect."
	port_box.add_child(_port_input)
	row.add_child(port_box)
	var name_box := VBoxContainer.new()
	name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_box.add_child(_label("Player name", 12, COLOR_BRASS.lerp(COLOR_CREAM, 0.35)))
	_name_input = _line_edit("Player", "Your name", 24)
	_name_input.text_submitted.connect(_on_connect_field_submitted)
	_name_input.tooltip_text = "Name shown to other players. Press Enter to connect."
	name_box.add_child(_name_input)
	row.add_child(name_box)
	column.add_child(_label("Server password (optional)", 12, COLOR_BRASS.lerp(COLOR_CREAM, 0.35)))
	_password_input = _line_edit("", "Leave empty for open servers", DedicatedServerAuth.MAX_PASSWORD_LENGTH)
	_password_input.name = "PasswordInput"
	_password_input.secret = true
	_password_input.text_submitted.connect(_on_connect_field_submitted)
	_password_input.tooltip_text = "Optional shared password configured on the server. Never saved to disk or shown in logs."
	column.add_child(_password_input)
	_connect_button = Button.new()
	_connect_button.name = "ConnectButton"
	_connect_button.text = "Connect"
	_connect_button.tooltip_text = "Connect to the server (Enter in a field)."
	_connect_button.custom_minimum_size = Vector2(0, 46)
	_style_button(_connect_button, true)
	_connect_button.pressed.connect(_on_connect_pressed)
	column.add_child(_connect_button)
	_status_label = _label("Not connected.", 14, COLOR_MUTED)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status_label)
	_error_label = _label("", 14, COLOR_ERROR)
	_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error_label.visible = false
	column.add_child(_error_label)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	_tip_label = _label("Start the headless server with tools/start_dedicated_server.sh and share its address and port.", 12, COLOR_DIM)
	_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_tip_label)
	return card


func _build_content_card() -> Control:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _panel_style(COLOR_PANEL, COLOR_BRASS_SOFT, 12))
	var margin := _margin(24, 20, 24, 20)
	card.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	_browser_box = _build_browser_box()
	column.add_child(_browser_box)
	return card


func _build_browser_box() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	var heading := _label("OPEN ROOMS", 13, COLOR_BRASS, &"KickerLabel")
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(heading)
	_quick_match_button = Button.new()
	_quick_match_button.name = "QuickMatchButton"
	_quick_match_button.text = "Quick Match"
	_quick_match_button.custom_minimum_size = Vector2(148, 38)
	_style_button(_quick_match_button, false)
	_quick_match_button.pressed.connect(_on_quick_match_pressed)
	top.add_child(_quick_match_button)
	_refresh_button = Button.new()
	_refresh_button.name = "RefreshButton"
	_refresh_button.text = "Refresh"
	_refresh_button.tooltip_text = "Refresh room list (F5)."
	_refresh_button.custom_minimum_size = Vector2(120, 38)
	_style_button(_refresh_button, false)
	_refresh_button.pressed.connect(_on_refresh_pressed)
	top.add_child(_refresh_button)
	box.add_child(top)
	_filter_bar = ServerBrowserFilterBar.new()
	_filter_bar.filter_changed.connect(_on_filter_changed)
	box.add_child(_filter_bar)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_room_list_box = VBoxContainer.new()
	_room_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_list_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_room_list_box)
	_empty_label = _label("Connect to a server to see open rooms.", 17, COLOR_MUTED)
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty_label.custom_minimum_size = Vector2(0, 120)
	_empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	box.add_child(_empty_label)
	var create_row := HBoxContainer.new()
	create_row.add_theme_constant_override("separation", 12)
	box.add_child(create_row)
	_create_input = _line_edit("", "Room name (optional)", 32)
	_create_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_create_input.tooltip_text = "Optional name for the skirmish room you create. Press Enter to open the lobby."
	_create_input.text_submitted.connect(_on_create_field_submitted)
	create_row.add_child(_create_input)
	var skirmish_row := HBoxContainer.new()
	skirmish_row.name = "SkirmishRow"
	skirmish_row.add_theme_constant_override("separation", 12)
	box.add_child(skirmish_row)
	_skirmish_hint_label = _label("Up to 8 seats with teams, AI commanders, nations and match settings.", 13, COLOR_MUTED)
	_skirmish_hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skirmish_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_skirmish_hint_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	skirmish_row.add_child(_skirmish_hint_label)
	_create_skirmish_button = Button.new()
	_create_skirmish_button.name = "CreateSkirmishButton"
	_create_skirmish_button.text = "Create Skirmish Room"
	_create_skirmish_button.tooltip_text = "Open the 8-seat skirmish lobby on this server."
	_create_skirmish_button.custom_minimum_size = Vector2(230, 42)
	_style_button(_create_skirmish_button, false)
	_create_skirmish_button.pressed.connect(_on_create_skirmish_pressed)
	skirmish_row.add_child(_create_skirmish_button)
	return box


func _label(text: String, font_size: int, color: Color, variation: StringName = &"") -> Label:
	var label := Label.new()
	label.text = text
	if not variation.is_empty():
		label.theme_type_variation = variation
	WarsOfZurnaTheme.apply_scaled_font(label, font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _margin(left: int, top: int, right: int, bottom: int) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", left)
	margin.add_theme_constant_override("margin_top", top)
	margin.add_theme_constant_override("margin_right", right)
	margin.add_theme_constant_override("margin_bottom", bottom)
	return margin


func _panel_style(fill: Color, border: Color, radius: int) -> StyleBoxFlat:
	return WarsOfZurnaTheme.panel_box(fill, border, radius, 1, 10 if radius >= 10 else 4, 3.0)


func _line_edit(initial: String, placeholder: String, max_length: int) -> LineEdit:
	var edit := LineEdit.new()
	edit.text = initial
	edit.placeholder_text = placeholder
	edit.max_length = max_length
	edit.custom_minimum_size = Vector2(0, 44)
	WarsOfZurnaTheme.apply_line_edit(edit, 17)
	return edit


func _style_button(button: Button, primary: bool) -> void:
	WarsOfZurnaTheme.apply_button_role(button, &"PrimaryButton" if primary else &"GhostButton", 17)


func _fill_default_fields() -> void:
	_address_input.text = DEFAULT_ADDRESS
	_port_input.text = DEFAULT_PORT_TEXT
	_name_input.text = "Player%d" % (randi() % 900 + 100)


# --- Signals & flow ------------------------------------------------------------

func _connect_signals() -> void:
	_client.state_changed.connect(_refresh_view)
	_bridge.rooms_received.connect(_on_rooms_received)
	_bridge.error_received.connect(_on_error_received)
	_bridge.auth_result_received.connect(_on_auth_result_received)


func _adopt_or_reset() -> void:
	if not DedicatedConnectionState.connected_before_scene_change:
		return
	if not _client.adopt_persistent_connection(DedicatedConnectionState.player_name):
		DedicatedConnectionState.connected_before_scene_change = false
		return
	_address_input.text = DedicatedConnectionState.address
	_port_input.text = str(DedicatedConnectionState.port)
	_name_input.text = DedicatedConnectionState.player_name
	_client.set_server_name(DedicatedConnectionState.server_name)
	_client.request_refresh_rooms()


func _on_connect_pressed() -> void:
	if _client == null:
		return
	if _client.is_connected_phase() or _client.get_phase() == DedicatedRoomClient.Phase.CONNECTING:
		_disconnect_locally()
		return
	var address: String = _address_input.text.strip_edges()
	var port: int = ServerBrowserLobbyActions.parse_port(_port_input.text)
	if address.is_empty():
		_show_error("Enter the server address (for example 127.0.0.1).")
		return
	if port < 0:
		_show_error("Port must be a whole number between %d and %d." % [PORT_MIN, PORT_MAX])
		return
	_shown_error = ""
	var player_name: String = DedicatedServerBridge.sanitize_display_name(_name_input.text)
	_name_input.text = player_name
	var password: String = DedicatedServerAuth.sanitize_config_password(_password_input.text if _password_input != null else "")
	DedicatedConnectionState.address = address
	DedicatedConnectionState.port = port
	DedicatedConnectionState.player_name = player_name
	DedicatedConnectionState.server_password = password
	DedicatedConnectionState.transport = NetworkTransport.resolve_transport(DedicatedConnectionState.transport)
	DedicatedConnectionState.connected_before_scene_change = false
	var error: Error = _client.connect_to_server(address, port, player_name, "", password)
	if error == OK:
		DedicatedConnectionState.transport = _client.get_transport()
	else:
		_shown_error = _client.get_last_error()
	_refresh_view()


func _disconnect_locally() -> void:
	if _client == null:
		return
	_client.disconnect_from_server()
	_shown_error = ""
	_rooms_signature = ""
	if _password_input != null:
		_password_input.text = ""
	DedicatedConnectionState.connected_before_scene_change = false
	_refresh_view()


func _leave_to_menu() -> void:
	if _client != null:
		_client.disconnect_from_server()
	DedicatedConnectionState.reset()
	_rooms_signature = ""
	if navigation_enabled and is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			tree.change_scene_to_file(MENU_SCENE_PATH)


func _on_refresh_pressed() -> void:
	if _client != null:
		_client.request_refresh_rooms()


func _on_connect_field_submitted(_text: String) -> void:
	_on_connect_pressed()


func _on_create_field_submitted(_text: String) -> void:
	if _create_skirmish_button != null:
		_on_create_skirmish_pressed()


func _on_filter_changed() -> void:
	_refresh_view()


func _on_quick_match_pressed() -> void:
	if _client == null:
		return
	if not _client.is_connected_phase():
		_show_error("Connect to the server before quick match.")
		return
	if not _client.get_room_state().is_empty():
		return
	_shown_error = ""
	_refresh_view()
	var plan: Dictionary = ServerBrowserLobbyActions.quick_match_plan(_client.get_rooms())
	if String(plan.get("action", "create")) == "join_skirmish":
		open_join_skirmish_lobby(String(plan.get("room_id", "")))
	else:
		open_create_skirmish_lobby()


func _handle_escape() -> void:
	if TextFocusGuard.has_text_focus(self):
		var focus_owner: Control = get_viewport().gui_get_focus_owner()
		if focus_owner != null:
			focus_owner.release_focus()
		return
	_leave_to_menu()


func _join_room(room_id: String) -> void:
	open_join_skirmish_lobby(room_id)


func _on_create_skirmish_pressed() -> void:
	open_create_skirmish_lobby()


func _validated_launch_params() -> Dictionary:
	var params: Dictionary = ServerBrowserLobbyActions.validate_launch_fields(_address_input.text, _port_input.text, _name_input.text)
	if bool(params["ok"]):
		_name_input.text = String(params["player_name"])
	return params


func _go_to_lobby(action: String, room_id: String, room_name: String) -> bool:
	var params: Dictionary = _validated_launch_params()
	if not bool(params.get("ok", false)):
		_show_error(String(params.get("error", "Check the connection fields.")))
		return false
	_shown_error = ""
	var password: String = DedicatedServerAuth.sanitize_config_password(_password_input.text if _password_input != null else "")
	var chosen_transport: String = String(DedicatedConnectionState.transport)
	if _client != null and _client.get_phase() != DedicatedRoomClient.Phase.DISCONNECTED:
		chosen_transport = _client.get_transport()
		_client.disconnect_from_server()
	DedicatedConnectionState.reset()
	DedicatedConnectionState.address = String(params["address"])
	DedicatedConnectionState.port = int(params["port"])
	DedicatedConnectionState.player_name = String(params["player_name"])
	DedicatedConnectionState.transport = NetworkTransport.resolve_transport(chosen_transport)
	DedicatedConnectionState.server_password = password
	SkirmishLobby.prepare_launch(action, String(params["address"]), int(params["port"]), String(params["player_name"]), room_name, room_id, password)
	navigation_requested.emit(LOBBY_SCENE_PATH)
	if not navigation_enabled:
		return true
	if not is_inside_tree():
		return false
	var tree: SceneTree = get_tree()
	if tree == null:
		return false
	var error: Error = tree.change_scene_to_file(LOBBY_SCENE_PATH)
	if error != OK:
		_show_error("Could not open the skirmish lobby (error %d)." % int(error))
		return false
	return true


func _on_error_received(_code: StringName, message: String) -> void:
	_shown_error = message
	_refresh_view()


func _on_auth_result_received(ok: bool, code: StringName, message: String) -> void:
	if not ok:
		_shown_error = message if not message.is_empty() else DedicatedServerAuth.error_message(code)
	_refresh_view()


func _on_rooms_received(_rooms: Array) -> void:
	_refresh_view()


# --- View refresh --------------------------------------------------------------

func _refresh_view() -> void:
	if _client == null or _status_label == null:
		return
	var phase: DedicatedRoomClient.Phase = _client.get_phase()
	var connected: bool = _client.is_connected_phase()
	var connecting: bool = phase == DedicatedRoomClient.Phase.CONNECTING
	var busy: bool = connected or connecting
	_connect_button.text = "Disconnect" if busy else "Connect"
	_connect_button.disabled = phase == DedicatedRoomClient.Phase.IN_MATCH
	_address_input.editable = not busy
	_port_input.editable = not busy
	_name_input.editable = not busy
	if _password_input != null:
		_password_input.editable = not busy
	var can_browse: bool = connected
	_refresh_button.disabled = not can_browse
	_create_input.editable = can_browse
	if _quick_match_button != null:
		_quick_match_button.disabled = not can_browse
		_quick_match_button.tooltip_text = ServerBrowserLobbyActions.quick_match_tooltip(connected, false)
	if _filter_bar != null:
		_filter_bar.set_controls_enabled(can_browse)
	if connected or connecting:
		var label: String = _client.get_server_name()
		if label.is_empty():
			label = "Dedicated Server"
		_server_label.text = "%s  ·  %s:%d  ·  %s" % [
			label, _client.get_address(), _client.get_port(),
			NetworkTransport.transport_label(_client.get_transport()),
		]
	else:
		_server_label.text = "Not connected"
	_status_label.text = _status_text_for(phase)
	_status_label.add_theme_color_override("font_color", COLOR_ERROR if phase == DedicatedRoomClient.Phase.FAILED else COLOR_MUTED)
	_error_label.text = _shown_error
	_error_label.visible = not _shown_error.is_empty()
	_browser_box.visible = true
	_rebuild_room_list_if_needed()


func _status_text_for(phase: DedicatedRoomClient.Phase) -> String:
	return ServerBrowserLobbyActions.status_text_for(
		int(phase), _client.get_address(), _client.get_port(),
		_client.get_server_name(), _client.get_player_name(), _client.get_last_error()
	)


func _rebuild_room_list_if_needed() -> void:
	var phase: DedicatedRoomClient.Phase = _client.get_phase()
	var connected: bool = _client.is_connected_phase()
	var connecting: bool = phase == DedicatedRoomClient.Phase.CONNECTING
	var all_rooms: Array = _client.get_rooms() if (connected or connecting) else []
	var query: String = _filter_bar.get_query() if _filter_bar != null else ""
	var mode: String = _filter_bar.get_mode() if _filter_bar != null else "all"
	var filtered: bool = ServerBrowserLobbyActions.is_filtered(query, mode)
	var shown_rooms: Array[Dictionary] = ServerBrowserLobbyActions.filter_rooms(all_rooms, query, mode)
	var joinable_shown: int = ServerBrowserLobbyActions.count_joinable(shown_rooms)
	_empty_label.text = ServerBrowserLobbyActions.empty_state_text(
		connected, connecting, all_rooms.size(), shown_rooms.size(), filtered
	)
	_empty_label.visible = not _empty_label.text.is_empty()
	if _filter_bar != null:
		_filter_bar.set_summary(all_rooms.size(), shown_rooms.size(), joinable_shown, filtered)
	var signature: String = "%s|%s|%s" % [str(all_rooms), query.to_lower(), mode]
	if signature == _rooms_signature:
		return
	_rooms_signature = signature
	_room_row_ids.clear()
	for child: Node in _room_list_box.get_children():
		child.queue_free()
	for summary: Dictionary in shown_rooms:
		var room_id: String = String(summary.get("room_id", ""))
		_room_row_ids.append(room_id)
		_room_list_box.add_child(ServerBrowserRoomRow.build(summary, _join_room))


func _build_room_row(summary: Dictionary) -> Control:
	return ServerBrowserRoomRow.build(summary, _join_room)


func _show_error(message: String) -> void:
	_shown_error = message
	_refresh_view()