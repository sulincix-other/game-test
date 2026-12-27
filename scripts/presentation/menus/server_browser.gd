class_name ServerBrowser
extends Control
## Presentation layer for the online room browser + room lobby.
##
## Root of `res://scenes/multiplayer/server_browser.tscn` is named
## `DedicatedServer` and carries a child `Bridge` ([DedicatedServerBridge]) so
## RPCs match the dedicated server's `/root/DedicatedServer/Bridge` path. The
## scene only sends intents through [DedicatedRoomClient] and renders replicated
## lobby state; the server owns rooms, slots, ready-up and match start.

signal navigation_requested(scene_path: String)

const DUEL_SCENE_PATH: String = "res://scenes/match/dedicated_duel.tscn"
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
var _leaving_to_scene: bool = false
var _transition_pending: bool = false
var _rooms_signature: String = ""
var _shown_error: String = ""
var _last_feedback: String = ""
var _last_feedback_is_error: bool = false
var _room_row_ids: Array[String] = []

var _address_input: LineEdit = null
var _port_input: LineEdit = null
var _name_input: LineEdit = null
var _connect_button: Button = null
var _status_label: Label = null
var _error_label: Label = null
var _server_label: Label = null
var _tip_label: Label = null
var _browser_box: VBoxContainer = null
var _lobby_box: VBoxContainer = null
var _room_list_box: VBoxContainer = null
var _empty_label: Label = null
var _create_input: LineEdit = null
var _create_button: Button = null
var _create_skirmish_button: Button = null
var _skirmish_hint_label: Label = null
var _refresh_button: Button = null
var _lobby_name_label: Label = null
var _lobby_state_label: Label = null
var _slot_panels: Array[PanelContainer] = []
var _slot_labels: Array[Label] = []
var _ready_button: Button = null
var _leave_button: Button = null
var _lobby_feedback_label: Label = null
var _lobby_chat: ChatPanel = null


func _ready() -> void:
	theme = BannerfallTheme.get_theme()
	var bridge: DedicatedServerBridge = get_node_or_null(^"Bridge") as DedicatedServerBridge
	if bridge == null:
		bridge = DedicatedServerBridge.new()
		bridge.name = "Bridge"
		add_child(bridge)
		_bridge = bridge
	_client = DedicatedRoomClient.new()
	_client.configure(_bridge)
	_build_ui()
	_connect_signals()
	_adopt_or_reset()
	_refresh_view()
	var menu_music := MenuMusicController.new()
	menu_music.name = MenuMusicController.NODE_NAME
	add_child(menu_music)


func _exit_tree() -> void:
	if _client != null:
		# Keep the ENet peer alive when transitioning into the duel scene.
		_client.detach_transport_signals()
		if not _leaving_to_scene and not _transition_pending:
			_client.disconnect_from_server()
	_client = null


func _process(delta: float) -> void:
	if _client == null:
		return
	_client.tick(delta)
	if _client.get_phase() == DedicatedRoomClient.Phase.CONNECTING:
		_status_label.text = "Connecting to %s:%d" % [_client.get_address(), _client.get_port()]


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


func set_connection_fields(address: String, port_text: String, player_name: String) -> void:
	if _address_input == null:
		return
	_address_input.text = address
	_port_input.text = port_text
	_name_input.text = player_name


func get_room_row_ids() -> Array[String]:
	return _room_row_ids.duplicate()


func is_lobby_visible() -> bool:
	return _lobby_box != null and _lobby_box.visible


func is_browser_visible() -> bool:
	return _browser_box != null and _browser_box.visible


func is_empty_state_visible() -> bool:
	return _empty_label != null and _empty_label.visible


## Lobby chat card (tests/screenshots).
func get_lobby_chat() -> ChatPanel:
	return _lobby_chat


func get_slot_label_text(slot: int) -> String:
	if slot < 1 or slot > _slot_labels.size():
		return ""
	return _slot_labels[slot - 1].text


func press_connect() -> void:
	_on_connect_pressed()


func press_disconnect() -> void:
	if _client != null and _client.is_connected_phase():
		_disconnect_locally()


func press_refresh() -> void:
	if _client != null:
		_client.request_refresh_rooms()


func press_create_room(room_name: String) -> void:
	if _create_input != null:
		_create_input.text = room_name
	_on_create_pressed()


func press_join_room(room_id: String) -> void:
	_join_room(room_id)


func press_ready() -> void:
	_on_ready_pressed()


func press_leave_room() -> void:
	_on_leave_pressed()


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
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_bottom", 20)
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
	var back_button := Button.new()
	back_button.text = "Back to Menu"
	back_button.custom_minimum_size = Vector2(150, 42)
	back_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_button(back_button, false)
	back_button.pressed.connect(_leave_to_menu)
	header.add_child(back_button)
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
	column.add_child(_address_input)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	column.add_child(row)
	var port_box := VBoxContainer.new()
	port_box.custom_minimum_size = Vector2(112, 0)
	port_box.add_child(_label("Port", 12, COLOR_BRASS.lerp(COLOR_CREAM, 0.35)))
	_port_input = _line_edit(DEFAULT_PORT_TEXT, "7000", 5)
	port_box.add_child(_port_input)
	row.add_child(port_box)
	var name_box := VBoxContainer.new()
	name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_box.add_child(_label("Player name", 12, COLOR_BRASS.lerp(COLOR_CREAM, 0.35)))
	_name_input = _line_edit("Player", "Your name", 24)
	name_box.add_child(_name_input)
	row.add_child(name_box)
	_connect_button = Button.new()
	_connect_button.text = "Connect"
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
	_lobby_box = _build_lobby_box()
	column.add_child(_lobby_box)
	return card


func _build_browser_box() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	var heading := _label("OPEN ROOMS", 13, COLOR_BRASS, &"KickerLabel")
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(heading)
	_refresh_button = Button.new()
	_refresh_button.text = "Refresh"
	_refresh_button.custom_minimum_size = Vector2(120, 38)
	_style_button(_refresh_button, false)
	_refresh_button.pressed.connect(_on_refresh_pressed)
	top.add_child(_refresh_button)
	box.add_child(top)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_room_list_box = VBoxContainer.new()
	_room_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_list_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_room_list_box)
	_empty_label = _label("No open rooms — create one!", 17, COLOR_MUTED)
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_label.custom_minimum_size = Vector2(0, 120)
	_empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	box.add_child(_empty_label)
	var create_row := HBoxContainer.new()
	create_row.add_theme_constant_override("separation", 12)
	box.add_child(create_row)
	_create_input = _line_edit("", "Room name (optional)", 32)
	_create_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	create_row.add_child(_create_input)
	_create_button = Button.new()
	_create_button.text = "Create Room"
	_create_button.custom_minimum_size = Vector2(170, 46)
	_style_button(_create_button, true)
	_create_button.pressed.connect(_on_create_pressed)
	create_row.add_child(_create_button)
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


func _build_lobby_box() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 12)
	box.visible = false
	box.add_child(_label("ROOM LOBBY", 13, COLOR_BRASS, &"KickerLabel"))
	_lobby_name_label = _label("Room", 26, COLOR_CREAM, &"HeadingLabel")
	box.add_child(_lobby_name_label)
	_lobby_state_label = _label("Waiting for players", 14, COLOR_MUTED)
	box.add_child(_lobby_state_label)
	for slot_index: int in range(2):
		var slot_panel := PanelContainer.new()
		slot_panel.custom_minimum_size = Vector2(0, 62)
		slot_panel.add_theme_stylebox_override("panel", _panel_style(COLOR_CARD, COLOR_BRASS_SOFT, 8))
		var slot_margin := _margin(16, 10, 16, 10)
		slot_panel.add_child(slot_margin)
		var slot_label := _label("Slot %d — Empty" % (slot_index + 1), 18, COLOR_CREAM)
		slot_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		slot_margin.add_child(slot_label)
		box.add_child(slot_panel)
		_slot_panels.append(slot_panel)
		_slot_labels.append(slot_label)
	_lobby_feedback_label = _label("Match starts when both players are ready.", 14, COLOR_MUTED)
	_lobby_feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_lobby_feedback_label)
	_lobby_chat = ChatPanel.new()
	_lobby_chat.name = "LobbyChat"
	_lobby_chat.custom_minimum_size = Vector2(0.0, 190.0)
	_lobby_chat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lobby_chat.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lobby_chat.set_embedded(true)
	_lobby_chat.set_line_limit(5)
	_lobby_chat.configure(0, false, [])
	_lobby_chat.set_input_enabled(false)
	_lobby_chat.message_submitted.connect(_on_lobby_chat_submitted)
	box.add_child(_lobby_chat)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 14)
	box.add_child(buttons)
	_ready_button = Button.new()
	_ready_button.text = "Ready"
	_ready_button.custom_minimum_size = Vector2(0, 48)
	_ready_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(_ready_button, true)
	_ready_button.pressed.connect(_on_ready_pressed)
	buttons.add_child(_ready_button)
	_leave_button = Button.new()
	_leave_button.text = "Leave Room"
	_leave_button.custom_minimum_size = Vector2(170, 48)
	_style_button(_leave_button, false)
	_leave_button.pressed.connect(_on_leave_pressed)
	buttons.add_child(_leave_button)
	return box


func _label(text: String, font_size: int, color: Color, variation: StringName = &"") -> Label:
	var label := Label.new()
	label.text = text
	if not variation.is_empty():
		label.theme_type_variation = variation
	label.add_theme_font_size_override("font_size", font_size)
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
	return BannerfallTheme.panel_box(fill, border, radius, 1, 10 if radius >= 10 else 4, 3.0)


func _line_edit(initial: String, placeholder: String, max_length: int) -> LineEdit:
	var edit := LineEdit.new()
	edit.text = initial
	edit.placeholder_text = placeholder
	edit.max_length = max_length
	edit.custom_minimum_size = Vector2(0, 44)
	BannerfallTheme.apply_line_edit(edit, 17)
	return edit


func _style_button(button: Button, primary: bool) -> void:
	BannerfallTheme.apply_button_role(button, &"PrimaryButton" if primary else &"GhostButton", 17)


func _fill_default_fields() -> void:
	_address_input.text = DEFAULT_ADDRESS
	_port_input.text = DEFAULT_PORT_TEXT
	_name_input.text = "Player%d" % (randi() % 900 + 100)


# --- Signals & flow ------------------------------------------------------------

func _connect_signals() -> void:
	_client.state_changed.connect(_refresh_view)
	_bridge.room_joined_received.connect(_on_room_joined_received)
	_bridge.room_updated_received.connect(_on_room_updated_received)
	_bridge.room_left_received.connect(_on_room_left_received)
	_bridge.room_closed_received.connect(_on_room_left_received)
	_bridge.match_started_received.connect(_on_match_started_received)
	_bridge.rooms_received.connect(_on_rooms_received)
	_bridge.error_received.connect(_on_error_received)
	_bridge.feedback_received.connect(_on_feedback_received)
	_client.chat_changed.connect(_on_client_chat_changed)
	_client.chat_notice.connect(_on_client_chat_notice)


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
	if DedicatedConnectionState.has_room_context() \
			and _room_has_slot(DedicatedConnectionState.room_state, DedicatedConnectionState.local_slot):
		_client.restore_room_context(DedicatedConnectionState.room_state, DedicatedConnectionState.local_slot)
	_client.request_refresh_rooms()


func _on_connect_pressed() -> void:
	if _client == null:
		return
	if _client.is_connected_phase() or _client.get_phase() == DedicatedRoomClient.Phase.CONNECTING:
		_disconnect_locally()
		return
	var address: String = _address_input.text.strip_edges()
	var port: int = _parse_port(_port_input.text)
	if address.is_empty():
		_show_error("Enter the server address (for example 127.0.0.1).")
		return
	if port < 0:
		_show_error("Port must be a whole number between %d and %d." % [PORT_MIN, PORT_MAX])
		return
	_shown_error = ""
	_last_feedback = ""
	var player_name: String = DedicatedServerBridge.sanitize_display_name(_name_input.text)
	_name_input.text = player_name
	DedicatedConnectionState.address = address
	DedicatedConnectionState.port = port
	DedicatedConnectionState.player_name = player_name
	DedicatedConnectionState.connected_before_scene_change = false
	var error: Error = _client.connect_to_server(address, port, player_name)
	if error != OK:
		_shown_error = _client.get_last_error()
	_refresh_view()


func _disconnect_locally() -> void:
	if _client == null:
		return
	_client.disconnect_from_server()
	_shown_error = ""
	_last_feedback = ""
	_rooms_signature = ""
	DedicatedConnectionState.connected_before_scene_change = false
	_refresh_view()


func _leave_to_menu() -> void:
	if _client != null:
		_client.disconnect_from_server()
	DedicatedConnectionState.reset()
	_rooms_signature = ""
	_leaving_to_scene = false
	_transition_pending = false
	if is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			tree.change_scene_to_file(MENU_SCENE_PATH)


func _on_refresh_pressed() -> void:
	if _client != null:
		_client.request_refresh_rooms()


func _on_create_pressed() -> void:
	if _client == null:
		return
	_shown_error = ""
	var error: Error = _client.request_create_room(_create_input.text.strip_edges())
	if error != OK:
		_show_error("Could not create a room right now.")
	_refresh_view()


func _join_room(room_id: String) -> void:
	if _client == null:
		return
	if _is_skirmish_summary(room_id):
		open_join_skirmish_lobby(room_id)
		return
	_shown_error = ""
	var error: Error = _client.request_join_room(room_id)
	if error != OK:
		_show_error("Could not join that room.")
	_refresh_view()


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
	_last_feedback = ""
	SkirmishLobby.prepare_launch(action, String(params["address"]), int(params["port"]), String(params["player_name"]), room_name, room_id)
	DedicatedConnectionState.reset()
	DedicatedConnectionState.address = String(params["address"])
	DedicatedConnectionState.port = int(params["port"])
	DedicatedConnectionState.player_name = String(params["player_name"])
	_leaving_to_scene = false
	_transition_pending = false
	if _client != null and _client.get_phase() != DedicatedRoomClient.Phase.DISCONNECTED:
		_client.disconnect_from_server()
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


func _summary_for_room(room_id: String) -> Dictionary:
	if _client == null:
		return {}
	for raw: Variant in _client.get_rooms():
		if not (raw is Dictionary):
			continue
		var summary: Dictionary = raw as Dictionary
		if String(summary.get("room_id", "")) == room_id:
			return summary
	return {}


static func static_is_skirmish_summary(summary: Dictionary) -> bool:
	return ServerBrowserLobbyActions.is_skirmish_summary(summary)


func _is_skirmish_summary(room_id: String) -> bool:
	return static_is_skirmish_summary(_summary_for_room(room_id))


func _on_ready_pressed() -> void:
	if _client == null or _client.get_phase() != DedicatedRoomClient.Phase.IN_ROOM:
		return
	_shown_error = ""
	var room: Dictionary = _client.get_room_state()
	var local_ready: bool = false
	var entry: Dictionary = _find_player_by_slot(room.get("players", []) as Array, _client.get_local_slot())
	if not entry.is_empty():
		local_ready = bool(entry.get("ready", false))
	var error: Error = _client.request_set_ready(not local_ready)
	if error != OK:
		_show_error("Could not change ready state.")
	_refresh_view()


func _on_leave_pressed() -> void:
	if _client == null:
		return
	_client.request_leave_room()


func _on_error_received(_code: StringName, message: String) -> void:
	_shown_error = message
	_last_feedback = ""
	_refresh_view()


func _on_rooms_received(_rooms: Array) -> void:
	_refresh_view()


func _on_feedback_received(message: String, is_error: bool) -> void:
	_last_feedback = message
	_last_feedback_is_error = is_error
	_refresh_view()


func _on_room_joined_received(_room_state: Dictionary, _assigned_slot: int) -> void:
	_shown_error = ""
	_last_feedback = ""
	_create_input.text = ""
	_refresh_view()


func _on_room_updated_received(_room_state: Dictionary) -> void:
	_refresh_view()


func _on_room_left_received(_reason: StringName) -> void:
	_last_feedback = ""
	_shown_error = ""
	_rooms_signature = ""
	if _client != null:
		_client.request_refresh_rooms()
	_refresh_view()


func _on_match_started_received(assigned_slot: int, room_state: Dictionary) -> void:
	if _transition_pending or _client == null:
		return
	_transition_pending = true
	_leaving_to_scene = true
	DedicatedConnectionState.address = _client.get_address()
	DedicatedConnectionState.port = _client.get_port()
	DedicatedConnectionState.player_name = _client.get_player_name()
	DedicatedConnectionState.server_name = _client.get_server_name()
	DedicatedConnectionState.remember_room(room_state, assigned_slot)
	call_deferred("_enter_duel_scene")


func _enter_duel_scene() -> void:
	if not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var error: Error = tree.change_scene_to_file(DUEL_SCENE_PATH)
	if error != OK:
		_leaving_to_scene = false
		_transition_pending = false
		DedicatedConnectionState.reset()
		_show_error("Could not open the duel scene (error %d)." % int(error))


# --- View refresh --------------------------------------------------------------

func _refresh_view() -> void:
	if _client == null or _status_label == null:
		return
	var phase: DedicatedRoomClient.Phase = _client.get_phase()
	var connected: bool = _client.is_connected_phase()
	var connecting: bool = phase == DedicatedRoomClient.Phase.CONNECTING
	var busy: bool = connected or connecting
	var room: Dictionary = _client.get_room_state()
	var in_room: bool = not room.is_empty() and (phase == DedicatedRoomClient.Phase.IN_ROOM or phase == DedicatedRoomClient.Phase.MATCH_OVER)
	_connect_button.text = "Disconnect" if busy else "Connect"
	_connect_button.disabled = phase == DedicatedRoomClient.Phase.IN_MATCH
	_address_input.editable = not busy
	_port_input.editable = not busy
	_name_input.editable = not busy
	_refresh_button.disabled = not connected or not room.is_empty()
	_create_button.disabled = not connected or not room.is_empty()
	_create_input.editable = connected and room.is_empty()
	if connected or connecting:
		var label: String = _client.get_server_name()
		if label.is_empty():
			label = "Dedicated Server"
		_server_label.text = "%s  ·  %s:%d" % [label, _client.get_address(), _client.get_port()]
	else:
		_server_label.text = "Not connected"
	_status_label.text = _status_text_for(phase)
	_status_label.add_theme_color_override("font_color", COLOR_ERROR if phase == DedicatedRoomClient.Phase.FAILED else COLOR_MUTED)
	_error_label.text = _shown_error
	_error_label.visible = not _shown_error.is_empty()
	_browser_box.visible = not in_room
	_lobby_box.visible = in_room
	if in_room:
		_refresh_lobby(room)
	else:
		_clear_lobby_chat()
		if connected:
			_rebuild_room_list_if_needed()


func _status_text_for(phase: DedicatedRoomClient.Phase) -> String:
	match phase:
		DedicatedRoomClient.Phase.DISCONNECTED:
			return "Not connected."
		DedicatedRoomClient.Phase.CONNECTING:
			return "Connecting to %s:%d" % [_client.get_address(), _client.get_port()]
		DedicatedRoomClient.Phase.CONNECTED:
			return "Connected — loading rooms"
		DedicatedRoomClient.Phase.IN_LOBBY:
			return "Connected to %s as %s." % [_client.get_server_name(), _client.get_player_name()]
		DedicatedRoomClient.Phase.IN_ROOM:
			return "Connected to %s as %s." % [_client.get_server_name(), _client.get_player_name()]
		DedicatedRoomClient.Phase.IN_MATCH:
			return "Starting the match"
		DedicatedRoomClient.Phase.MATCH_OVER:
			return "Match finished."
		DedicatedRoomClient.Phase.FAILED:
			return _client.get_last_error()
	return "Not connected."


func _refresh_lobby(room: Dictionary) -> void:
	_lobby_name_label.text = String(room.get("name", "Room"))
	var state_name: StringName = room.get("state", &"waiting") as StringName
	if state_name == RoomRegistry.STATE_FINISHED:
		_lobby_state_label.text = "Match finished — ready up for a rematch."
	elif state_name == RoomRegistry.STATE_IN_MATCH:
		_lobby_state_label.text = "Match in progress"
	else:
		_lobby_state_label.text = "Waiting for players — %d/%d" % [(room.get("players", []) as Array).size(), RoomRegistry.MAX_PLAYERS_PER_ROOM]
	var players: Array = room.get("players", []) as Array
	var local_slot: int = _client.get_local_slot()
	var local_ready: bool = false
	for slot: int in [1, 2]:
		var entry: Dictionary = _find_player_by_slot(players, slot)
		var panel: PanelContainer = _slot_panels[slot - 1]
		var label: Label = _slot_labels[slot - 1]
		if entry.is_empty():
			label.text = "Slot %d — Empty" % slot
			label.add_theme_color_override("font_color", COLOR_DIM)
			panel.modulate = Color(1.0, 1.0, 1.0, 0.7)
			continue
		panel.modulate = Color(1.0, 1.0, 1.0, 1.0)
		var is_local: bool = slot == local_slot
		var ready: bool = bool(entry.get("ready", false))
		var ready_text: String = "Ready" if ready else "Not Ready"
		var you_text: String = " (You)" if is_local else ""
		label.text = "Slot %d — %s%s — %s" % [slot, String(entry.get("name", "Player")), you_text, ready_text]
		label.add_theme_color_override("font_color", COLOR_OK if ready else COLOR_CREAM)
		if is_local:
			local_ready = ready
	_ready_button.text = "Cancel Ready" if local_ready else "Ready"
	_ready_button.disabled = state_name == RoomRegistry.STATE_IN_MATCH or _client.get_phase() != DedicatedRoomClient.Phase.IN_ROOM
	_lobby_feedback_label.text = _last_feedback if not _last_feedback.is_empty() else "Match starts when both players are ready."
	_lobby_feedback_label.add_theme_color_override("font_color", COLOR_ERROR if _last_feedback_is_error and not _last_feedback.is_empty() else COLOR_MUTED)
	_refresh_lobby_chat()


# --- Lobby chat (embedded ChatPanel wired to DedicatedRoomClient) --------------

func _refresh_lobby_chat() -> void:
	if _lobby_chat == null or _client == null:
		return
	var usable: bool = is_lobby_visible() and _client.can_use_chat()
	var entries: Array[Dictionary] = _client.get_chat_entries()
	_lobby_chat.set_local_slot(_client.get_local_slot())
	_lobby_chat.set_has_team(_client.has_team_ally())
	_lobby_chat.set_entries(entries, _client.get_local_team_id())
	_lobby_chat.set_input_enabled(usable)
	if usable:
		# The card is always visible while in the lobby: nothing stays unread.
		_client.mark_chat_read()


func _clear_lobby_chat() -> void:
	if _lobby_chat == null:
		return
	var empty: Array[Dictionary] = []
	_lobby_chat.set_entries(empty, 0)
	_lobby_chat.set_notice("")
	_lobby_chat.set_input_enabled(false)


func _on_client_chat_changed() -> void:
	if is_lobby_visible():
		_refresh_lobby_chat()


func _on_client_chat_notice(message: String) -> void:
	if _lobby_chat != null and is_lobby_visible():
		_lobby_chat.set_notice(message)


func _on_lobby_chat_submitted(channel: StringName, text: String) -> void:
	if _client != null:
		_client.send_chat(channel, text)


func _rebuild_room_list_if_needed() -> void:
	var rooms: Array = _client.get_rooms()
	var signature: String = str(rooms)
	if signature == _rooms_signature:
		return
	_rooms_signature = signature
	_room_row_ids.clear()
	for child: Node in _room_list_box.get_children():
		child.queue_free()
	for entry: Variant in rooms:
		if not (entry is Dictionary):
			continue
		var summary: Dictionary = entry as Dictionary
		var room_id: String = String(summary.get("room_id", ""))
		if room_id.is_empty():
			continue
		_room_row_ids.append(room_id)
		_room_list_box.add_child(_build_room_row(summary))
	_empty_label.visible = _room_row_ids.is_empty()


func _build_room_row(summary: Dictionary) -> Control:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", _panel_style(COLOR_CARD, Color(0.78, 0.635, 0.353, 0.32), 8))
	var margin := _margin(16, 10, 16, 10)
	row.add_child(margin)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	margin.add_child(line)
	var text_box := VBoxContainer.new()
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.add_theme_constant_override("separation", 2)
	var room_id: String = String(summary.get("room_id", ""))
	var room_name: String = String(summary.get("name", "Room"))
	text_box.add_child(_label("%s" % room_name, 19, COLOR_CREAM, &"HeadingLabel"))
	var state_name: StringName = summary.get("state", &"waiting") as StringName
	var state_text: String = ServerBrowserLobbyActions.room_state_text(state_name)
	text_box.add_child(_label(ServerBrowserLobbyActions.room_detail_text(summary, state_text), 14, COLOR_MUTED))
	line.add_child(text_box)
	var join_button := Button.new()
	join_button.custom_minimum_size = Vector2(120, 42)
	join_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_button(join_button, false)
	join_button.text = ServerBrowserLobbyActions.room_button_text(summary)
	join_button.disabled = ServerBrowserLobbyActions.room_button_disabled(summary)
	if not join_button.disabled:
		join_button.pressed.connect(_join_room.bind(room_id))
	line.add_child(join_button)
	return row


func _show_error(message: String) -> void:
	_shown_error = message
	_refresh_view()


func _parse_port(raw: String) -> int:
	return ServerBrowserLobbyActions.parse_port(raw)


func _room_has_slot(room_state: Dictionary, slot: int) -> bool:
	if room_state.is_empty():
		return false
	return not _find_player_by_slot(room_state.get("players", []) as Array, slot).is_empty()


func _find_player_by_slot(players: Array, slot: int) -> Dictionary:
	for entry: Variant in players:
		if not (entry is Dictionary):
			continue
		var player: Dictionary = entry as Dictionary
		if int(player.get("slot", 0)) == slot:
			return player
	return {}