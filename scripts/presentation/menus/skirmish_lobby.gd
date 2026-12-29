class_name SkirmishLobby
extends Control
## Online skirmish lobby screen (2-8 seats) for dedicated servers.
##
## Root of `res://scenes/menus/skirmish_lobby.tscn` is named `DedicatedServer`
## and carries a child `Bridge` ([DedicatedServerBridge]) so RPCs match the
## dedicated server's `/root/DedicatedServer/Bridge` path. The scene is a pure
## presentation layer: [DedicatedRoomClient] owns transport/chat/phase,
## [SkirmishRoomClient] mirrors the skirmish room state and [LobbyRosterModel]
## builds every roster row, control matrix and settings patch. Clients only
## send intents; the server stays authoritative for roster, settings, ready-up and match start.

signal match_start_requested(room_state: Dictionary)
signal back_to_browser_requested()
signal state_changed(phase_name: String)
signal room_left(reason: StringName)

const BROWSER_SCENE_PATH: String = "res://scenes/multiplayer/server_browser.tscn"
const NETWORK_MATCH_SCENE_PATH: String = "res://scenes/match/network_skirmish_match.tscn"
const LEAVE_CONFIRM_MS: int = 3000
const CHAT_MIN_INTERVAL_MS: int = 300

## Launch hand-off from [ServerBrowser] (consumed once by [method _ready]).
## Keys: action ("create"|"join"), address, port, player_name, room_name, room_id.
static var pending_launch: Dictionary = {}

var navigation_enabled: bool = true

var _ui: LobbyWidgets = null
var _bridge: DedicatedServerBridge = null
var _client: DedicatedRoomClient = null
var _skirmish: SkirmishRoomClient = null
var _auto_connect: bool = true
var _ui_built: bool = false
var _leaving_to_scene: bool = false
var _launch_pending: bool = false
var _launch_action: String = ""
var _launch_room_name: String = ""
var _launch_room_id: String = ""
var _launch_request_sent: bool = false
var _room_was_joined: bool = false
var _match_transition_pending: bool = false
var _transition_to_match: bool = false
var _now_ms_override: int = -1

var _view: Dictionary = {}
var _room_state: Dictionary = {}
var _local_rules: Dictionary = {}
var _optimistic: Dictionary = {}
var _server_feedback: String = ""
var _server_feedback_error: bool = false
var _local_feedback: String = ""
var _local_feedback_error: bool = false
var _last_settings_ms: int = 0
var _last_ready_ms: int = 0
var _last_chat_ms: int = 0
var _leave_confirm_until_ms: int = 0

## Stores a launch request for the next lobby scene instance.
static func prepare_launch(
	action: String, address: String, port: int, player_name: String,
	room_name: String = "", room_id: String = "", password: String = ""
) -> void:
	pending_launch = {
		"action": action, "address": address, "port": port, "player_name": player_name,
		"room_name": room_name, "room_id": room_id,
	}
	if not password.is_empty():
		pending_launch["password"] = password
	DedicatedConnectionState.address = address
	DedicatedConnectionState.port = port
	DedicatedConnectionState.player_name = player_name
	DedicatedConnectionState.server_password = password
	DedicatedConnectionState.connected_before_scene_change = false

static func consume_launch() -> Dictionary:
	var launch: Dictionary = pending_launch.duplicate(true)
	pending_launch = {}
	return launch

func _ready() -> void:
	theme = WarsOfZurnaTheme.get_theme()
	WarsOfZurnaTheme.bind_text_size_refresh(self)
	ControllerHintBar.attach(self, ControllerHintBar.standard_hints())
	_bridge = get_node_or_null(^"Bridge") as DedicatedServerBridge
	if _bridge == null:
		_bridge = DedicatedServerBridge.new()
		_bridge.name = "Bridge"
		add_child(_bridge)
	_client = DedicatedRoomClient.new()
	_client.configure(_bridge)
	_skirmish = SkirmishRoomClient.new()
	_skirmish.configure(_bridge)
	_ui = LobbyWidgets.new()
	_ui.build(self)
	_ui_built = true
	_connect_ui_signals()
	_connect_signals()
	_refresh_view()
	_ui.call_deferred("grab_initial_focus")
	if _auto_connect:
		var launch: Dictionary = consume_launch()
		if not launch.is_empty():
			start_from_launch(launch)
	var menu_music := MenuMusicController.new()
	menu_music.name = MenuMusicController.NODE_NAME
	add_child(menu_music)

func _exit_tree() -> void:
	if _client != null:
		_client.detach_transport_signals()
		if not _transition_to_match:  # handoff keeps the ENet peer alive for the network match
			_client.disconnect_from_server()
	if _skirmish != null:
		_skirmish.detach()
	_client = null
	_skirmish = null

func _process(delta: float) -> void:
	if _client == null:
		return
	_client.tick(delta)
	NetworkMatchMapCache.lobby_tick(self, _room_state, _client.get_phase() == DedicatedRoomClient.Phase.IN_ROOM)
	if _launch_pending and not _launch_request_sent and _client.get_phase() == DedicatedRoomClient.Phase.IN_LOBBY:
		_send_launch_request()
	if _launch_pending and _client.get_phase() == DedicatedRoomClient.Phase.FAILED:
		_launch_pending = false
		_set_local_feedback(_client.get_last_error(), true)
		_refresh_view()
	if _leave_confirm_until_ms > 0 and _now_ms() >= _leave_confirm_until_ms:
		_leave_confirm_until_ms = 0
		_refresh_leave_button()

func _draw() -> void:
	LobbyWidgets.draw_backdrop(self, maxf(size.x, 1.0), maxf(size.y, 1.0))

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or (event as InputEventKey).echo or not event.is_action_pressed("ui_cancel"):
		return
	if _is_in_match_state():
		return
	if _ui._chat_panel != null and _ui._chat_panel.get_input_line_edit().has_focus():
		return
	if not TextFocusGuard.has_text_focus(self):
		return
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	if focus_owner != null:
		focus_owner.release_focus()
	get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).echo:
		return
	if not event.is_action_pressed("ui_cancel"):
		return
	if _ui._chat_panel != null and _ui._chat_panel.get_input_line_edit().has_focus():
		return
	accept_event()
	if _is_in_match_state():
		return
	press_escape()

# --- Public launch / test API --------------------------------------------------

func set_auto_connect(enabled: bool) -> void:
	_auto_connect = enabled

func set_now_ms_override(value: int) -> void:
	_now_ms_override = value

func reset_rate_limits() -> void:
	_last_settings_ms = 0
	_last_ready_ms = 0
	_last_chat_ms = 0

## Starts the create/join hand-off from [ServerBrowser]. With
## [param connect_transport] false the lobby reuses an already-connected
## transport (test or future scene-adoption path) and only sends the request.
func start_from_launch(launch: Dictionary, connect_transport: bool = true) -> void:
	if _client == null:
		return
	_launch_action = String(launch.get("action", "join"))
	_launch_room_name = String(launch.get("room_name", ""))
	_launch_room_id = String(launch.get("room_id", ""))
	var address: String = String(launch.get("address", DedicatedConnectionState.address))
	var port: int = int(launch.get("port", DedicatedConnectionState.port))
	var player_name: String = String(launch.get("player_name", DedicatedConnectionState.player_name))
	var password: String = String(launch.get("password", DedicatedConnectionState.server_password))
	_launch_request_sent = false
	_launch_pending = true
	_set_local_feedback("", false)
	if _launch_action == "join" and _launch_room_id.is_empty():
		_launch_pending = false
		_set_local_feedback("No room was selected. Pick a room in the server browser.", true)
		_refresh_view()
		return
	if not connect_transport:
		_refresh_view()
		return
	var error: Error = _client.connect_to_server(address, port, player_name, "", password)
	if error != OK:
		_launch_pending = false
		_set_local_feedback(_client.get_last_error(), true)
	_refresh_view()

func _send_launch_request() -> void:
	if _client == null or _launch_request_sent:
		return
	_launch_request_sent = true
	var error: Error = ERR_UNAVAILABLE
	if _launch_action == "create":
		error = _client.request_create_room(_launch_room_name)
	else:
		error = _client.request_join_room(_launch_room_id)
	if error != OK:
		_launch_pending = false
		var message: String = "Could not create the room." if _launch_action == "create" else "Could not join that room."
		if not _client.get_last_error().is_empty():
			message = _client.get_last_error()
		_set_local_feedback(message, true)
	_refresh_view()

func get_view() -> Dictionary:
	return _view.duplicate(true)
func get_room_state() -> Dictionary:
	return _room_state.duplicate(true)
func get_client() -> DedicatedRoomClient:
	return _client
func get_skirmish_client() -> SkirmishRoomClient:
	return _skirmish
func get_bridge() -> DedicatedServerBridge:
	return _bridge

# --- Signals -------------------------------------------------------------------

func _connect_signals() -> void:
	_client.state_changed.connect(_on_client_state_changed)
	_client.chat_changed.connect(_on_chat_changed)
	_client.chat_notice.connect(_on_chat_notice)
	_client.reconnect_state_changed.connect(_on_client_state_changed)
	_skirmish.room_changed.connect(_on_room_changed)
	_skirmish.feedback_received.connect(_on_feedback_received)
	_skirmish.match_started.connect(_on_match_started)
	_skirmish.match_finished.connect(_on_match_finished)
	_skirmish.local_ai_takeover.connect(_on_local_ai_takeover)
	_bridge.error_received.connect(_on_bridge_error)
	_bridge.room_joined_received.connect(_on_room_joined_received)
	_bridge.room_left_received.connect(_on_room_left_received)
	_bridge.room_closed_received.connect(_on_room_closed_received)
	_bridge.notice_received.connect(_on_server_notice_received)

func _connect_ui_signals() -> void:
	_ui._leave_button.pressed.connect(_on_leave_pressed)
	for row: Dictionary in _ui._slot_rows:
		var slot: int = int(row["slot"])
		(row["team_button"] as Button).pressed.connect(_on_slot_team_pressed.bind(slot))
		(row["nation_option"] as OptionButton).item_selected.connect(_on_slot_nation_selected.bind(slot))
		(row["add_ai"] as Button).pressed.connect(_on_slot_add_ai_pressed.bind(slot))
		(row["close"] as Button).pressed.connect(_on_slot_close_pressed.bind(slot))
		(row["open"] as Button).pressed.connect(_on_slot_open_pressed.bind(slot))
		(row["remove_ai"] as Button).pressed.connect(_on_slot_remove_ai_pressed.bind(slot))
		(row["kick"] as Button).pressed.connect(_on_slot_kick_pressed.bind(slot))
		(row["transfer_host"] as Button).pressed.connect(_on_slot_transfer_host_pressed.bind(slot))
	for key: Variant in _ui._size_buttons.keys():
		(_ui._size_buttons[key] as Button).pressed.connect(_on_map_size_pressed.bind(key as StringName))
	for key: Variant in _ui._team_mode_buttons.keys():
		(_ui._team_mode_buttons[key] as Button).pressed.connect(_on_team_mode_pressed.bind(key as StringName))
	_ui._map_type_option.item_selected.connect(_on_map_type_selected)
	_ui._seed_input.text_submitted.connect(_on_seed_submitted)
	_ui._seed_input.focus_exited.connect(_on_seed_focus_exited)
	_ui._seed_random_button.pressed.connect(_on_seed_random_pressed)
	for key: Variant in _ui._age_buttons.keys():
		(_ui._age_buttons[key] as Button).pressed.connect(_on_starting_age_pressed.bind(key as StringName))
	for key: Variant in _ui._starting_resources_buttons.keys():
		(_ui._starting_resources_buttons[key] as Button).pressed.connect(_on_starting_resources_pressed.bind(float(key)))
	for key: Variant in _ui._rule_buttons.keys():
		(_ui._rule_buttons[key] as Button).pressed.connect(_on_rule_toggle_pressed.bind(String(key)))
	_ui._local_nation_option.item_selected.connect(_on_local_nation_selected)
	_ui._local_team_option.item_selected.connect(_on_local_team_selected)
	_ui._ready_button.pressed.connect(_on_ready_pressed)
	_ui._start_button.pressed.connect(_on_start_pressed)
	_ui._chat_panel.message_submitted.connect(_on_chat_submitted)

func _on_client_state_changed() -> void:
	_refresh_view()
	if _client != null:
		state_changed.emit(_client.get_phase_name())

func _on_room_joined_received(_room_state_in: Dictionary, _assigned_slot: int) -> void:
	_room_was_joined = true
	_launch_pending = false
	_optimistic.clear()
	_set_local_feedback("", false)
	_set_server_feedback("", false)
	_refresh_view()

func _on_room_changed(room_state: Dictionary) -> void:
	_optimistic.clear()
	_local_rules = LobbyRosterModel.reconcile_local_rules(_local_rules, room_state)
	_refresh_view()

func _on_room_left_received(reason: StringName) -> void:
	if _leaving_to_scene:
		return
	_handle_room_gone(_departure_text(reason, "You left the room."))
	room_left.emit(reason)
	if reason == &"kicked":
		_leave_to_browser()


func _on_server_notice_received(message: String) -> void:
	if _leaving_to_scene or message.strip_edges().is_empty():
		return
	_set_server_feedback(message, false)
	_refresh_view()

func _on_room_closed_received(reason: StringName) -> void:
	if _leaving_to_scene:
		return
	_handle_room_gone(_departure_text(reason, "The room was closed."))
	room_left.emit(reason)

func _departure_text(reason: StringName, fallback: String) -> String:
	if reason == &"host_left":
		return "The host left the room."
	if reason == &"kicked":
		return "You were removed from the room."
	if reason == &"draining":
		return "The server is shutting down for maintenance."
	match reason:
		&"room_in_match":
			return "The match started without you."
		&"room_closed":
			return "The room was closed."
		&"":
			return fallback
	return fallback

func _handle_room_gone(message: String) -> void:
	_launch_pending = false
	_room_was_joined = false
	_optimistic.clear()
	_server_feedback = ""
	_server_feedback_error = false
	_set_local_feedback(message, true)
	_refresh_view()

func _on_bridge_error(code: StringName, message: String) -> void:
	if _room_state.is_empty() or _launch_pending or not _launch_request_sent:
		_launch_pending = false
	_optimistic.clear()
	_set_local_feedback(LobbyRosterModel.humanize_error(code, message), true)
	_set_server_feedback("", false)
	_refresh_view()

func _on_feedback_received(message: String, is_error: bool) -> void:
	_optimistic.clear()
	_set_local_feedback("", false)
	_set_server_feedback(message, is_error)
	_refresh_view()

func _on_local_ai_takeover(slot: int, ai_name: String) -> void:
	_set_server_feedback("AI took over seat %d for %s." % [slot, ai_name], false)
	_refresh_view()

func _on_match_started(room_state_in: Dictionary, _local_slot_in: int) -> void:
	if _match_transition_pending:
		return
	_match_transition_pending = true
	if not NETWORK_MATCH_SCENE_PATH.is_empty() and ResourceLoader.exists(NETWORK_MATCH_SCENE_PATH) and navigation_enabled and is_inside_tree():
		_handoff_to_network_match_scene()
		return
	_set_local_feedback("", false)
	_set_server_feedback("Match starting. Network match handoff is pending.", false)
	_refresh_view()
	match_start_requested.emit(room_state_in.duplicate(true))

func _handoff_to_network_match_scene() -> void:
	_leaving_to_scene = true
	_transition_to_match = true
	DedicatedConnectionState.address = _client.get_address()
	DedicatedConnectionState.port = _client.get_port()
	DedicatedConnectionState.transport = _client.get_transport()
	DedicatedConnectionState.player_name = _client.get_player_name()
	DedicatedConnectionState.server_name = _client.get_server_name()
	NetworkSkirmishMatch.remember_handoff(_room_state, _client.get_local_slot(), _client.get_reconnect_token())
	match_start_requested.emit(_room_state.duplicate(true))
	if is_inside_tree():
		LoadingScreen.go_to_scene(
			NETWORK_MATCH_SCENE_PATH,
			"Joining Network Match",
			LoadingScreen.loading_subtitle_for_scene(NETWORK_MATCH_SCENE_PATH)
		)

func _on_match_finished(winner_player_id: int, winner_team_id: int, _final_snapshot: Dictionary) -> void:
	_match_transition_pending = false
	_optimistic.clear()
	var summary: String = "Match finished."
	if winner_player_id > 0:
		summary = "Match finished. Winner: seat %d, team %d." % [winner_player_id, winner_team_id]
	_set_server_feedback(summary, false)
	_refresh_view()

func _on_chat_changed() -> void:
	_refresh_chat()

func _on_chat_notice(message: String) -> void:
	if _ui._chat_panel != null:
		_ui._chat_panel.set_notice(message)

# --- View refresh --------------------------------------------------------------

func _read_room_state() -> Dictionary:
	if _skirmish != null and not _skirmish.get_room_state().is_empty():
		return _skirmish.get_room_state()
	if _client != null:
		return _client.get_room_state()
	return {}

func _local_slot() -> int:
	if _client != null and _client.get_local_slot() > 0:
		return _client.get_local_slot()
	if _skirmish != null:
		return _skirmish.get_local_slot()
	return 0

func _local_peer_id() -> int:
	return _client.get_local_peer_id() if _client != null else 0

func _effective_room_state() -> Dictionary:
	if _room_state.is_empty() or _optimistic.is_empty():
		return _room_state
	var state: Dictionary = _room_state.duplicate(true)
	var roster: Dictionary = (state.get("roster", {}) as Dictionary).duplicate(true)
	if _optimistic.has("map_size"):
		roster["size_id"] = String(_optimistic["map_size"])
	if _optimistic.has("size_id"):
		roster["size_id"] = String(_optimistic["size_id"])
	if _optimistic.has("seed"):
		roster["seed"] = int(_optimistic["seed"])
	if _optimistic.has("team_mode"):
		roster["team_mode"] = String(_optimistic["team_mode"])
	state["roster"] = roster
	return state

func _refresh_view() -> void:
	if not _ui_built or _client == null:
		return
	_room_state = _read_room_state()
	_view = LobbyRosterModel.build_view(_effective_room_state(), _local_peer_id(), _local_slot(), _local_rules)
	_refresh_header()
	_refresh_roster()
	_ui.refresh_settings(_view)
	_ui.refresh_footer(_view, _current_feedback_text(), _current_feedback_color(), bool(_view.get("is_host", false)))
	_sync_local_team_context()
	_refresh_chat()
	_refresh_leave_button()

func _refresh_header() -> void:
	_ui._title_label.text = String(_view.get("room_name", "Skirmish Room"))
	var room_id: String = String(_view.get("room_id", ""))
	_ui._room_id_label.text = room_id.to_upper()
	_ui._room_id_label.visible = not room_id.is_empty()
	_ui._mode_badge.text = String(_view.get("mode_badge", "SKIRMISH"))
	var heading: String = LobbyUxHelpers.empty_state_heading(
		_launch_pending, _launch_action, _client.get_phase_name(), bool(_view.get("empty", true))
	)
	_ui._state_label.text = heading if not heading.is_empty() else String(_view.get("state_text", "Waiting for players"))
	var state_name: String = String(_view.get("state", "empty"))
	var state_color: Color = WarsOfZurnaTheme.MUTED
	if state_name == "waiting":
		state_color = WarsOfZurnaTheme.CREAM
	elif state_name == "in_match":
		state_color = WarsOfZurnaTheme.GOLD
	_ui._state_label.add_theme_color_override("font_color", state_color)
	_ui._connection_label.text = _connection_text()
	_ui._connection_label.add_theme_color_override("font_color", WarsOfZurnaTheme.ERROR if _client.get_phase() == DedicatedRoomClient.Phase.FAILED else WarsOfZurnaTheme.MUTED)

func _connection_text() -> String:
	if _client == null:
		return "Not connected"
	return LobbyUxHelpers.connection_text(
		_client.is_reconnecting(), _client.get_phase_name(), _client.get_address(), _client.get_port(),
		_client.get_server_name(), _client.get_player_name(), _client.get_last_error()
	)

func _refresh_roster() -> void:
	var slots: Array = _view.get("slots", []) as Array
	var capacity: int = int(_view.get("capacity", 8))
	var active: int = int(_view.get("active_count", 0))
	_ui._capacity_label.text = "%d / %d players  ·  %s" % [active, capacity, String(_view.get("effective_team_mode_label", "Auto"))]
	for index: int in range(mini(slots.size(), _ui._slot_rows.size())):
		_refresh_slot_row(_ui._slot_rows[index], slots[index] as Dictionary)
	_ui._roster_hint_label.text = String(_view.get("roster_hint", ""))
	_ui._roster_hint_label.add_theme_color_override("font_color", _tone_color(String(_view.get("roster_hint_tone", "muted"))))

func _refresh_slot_row(row: Dictionary, slot: Dictionary) -> void:
	var kind: String = String(slot.get("kind", "closed"))
	var is_active: bool = bool(slot.get("is_active", false))
	var is_open: bool = bool(slot.get("is_open", false))
	var within: bool = bool(slot.get("within_capacity", false))
	var emblem: NationEmblem = row["emblem"] as NationEmblem
	emblem.configure(slot["nation_primary"] as Color, slot["nation_accent"] as Color, String(slot.get("nation_glyph", "?")), bool(slot.get("nation_is_random", true)))
	emblem.modulate = Color(1.0, 1.0, 1.0, 1.0) if is_active else Color(1.0, 1.0, 1.0, 0.35)
	var panel: PanelContainer = row["panel"] as PanelContainer
	panel.add_theme_stylebox_override("panel", _ui._slot_style(bool(slot.get("is_local", false)), bool(slot.get("is_host", false)), not is_active and not is_open))
	var index_label: Label = row["index"] as Label
	index_label.add_theme_color_override("font_color", WarsOfZurnaTheme.GOLD if bool(slot.get("is_local", false)) else (WarsOfZurnaTheme.BRASS if is_active else WarsOfZurnaTheme.DIM))
	var name_label: Label = row["name"] as Label
	name_label.text = String(slot.get("name", "Closed"))
	var name_color: Color = WarsOfZurnaTheme.PARCHMENT
	if not is_active:
		name_color = WarsOfZurnaTheme.MUTED if is_open else WarsOfZurnaTheme.DIM
	elif kind == "ai":
		name_color = Color(0.78, 0.85, 0.98, 1.0)
	name_label.add_theme_color_override("font_color", name_color)
	var badge: Label = row["badge"] as Label
	var badge_text: String = String(slot.get("badge_text", ""))
	badge.text = badge_text
	badge.visible = not badge_text.is_empty()
	badge.add_theme_color_override("font_color", Color(0.69, 0.78, 0.95, 1.0) if badge_text == "AI" else WarsOfZurnaTheme.GOLD)
	var nation_label: Label = row["nation"] as Label
	nation_label.text = String(slot.get("nation_name", "Random")) if is_active else ("Open seat" if is_open else "")
	nation_label.visible = is_active
	var team_pill: Label = row["team"] as Label
	team_pill.visible = is_active
	if is_active:
		team_pill.text = String(slot.get("team_label", "Team A"))
		var team_color: Color = slot.get("team_color", LobbyRosterModel.team_color(1)) as Color
		team_pill.add_theme_color_override("font_color", team_color.lightened(0.25))
		var pill_style: StyleBoxFlat = WarsOfZurnaTheme.panel_box(Color(team_color.r, team_color.g, team_color.b, 0.16), Color(team_color.r, team_color.g, team_color.b, 0.62), 7)
		pill_style.content_margin_left = 7.0
		pill_style.content_margin_right = 7.0
		pill_style.content_margin_top = 1.0
		pill_style.content_margin_bottom = 2.0
		team_pill.add_theme_stylebox_override("normal", pill_style)
	var state_label: Label = row["state"] as Label
	state_label.text = String(slot.get("state_text", ""))
	state_label.add_theme_color_override("font_color", _tone_color(String(slot.get("state_tone", "dim"))))
	var team_button: Button = row["team_button"] as Button
	team_button.visible = is_active
	team_button.disabled = not bool(slot.get("can_cycle_team", false))
	team_button.text = String(slot.get("team_short", "A"))
	var nation_option: OptionButton = row["nation_option"] as OptionButton
	nation_option.visible = is_active
	nation_option.disabled = not bool(slot.get("can_pick_nation", false))
	var wanted_nation: String = String(slot.get("nation_id", "random"))
	if not nation_option.disabled or wanted_nation != "":
		_ui.select_option_by_meta(nation_option, wanted_nation if not wanted_nation.is_empty() else "random")
	var add_ai: Button = row["add_ai"] as Button
	add_ai.visible = is_open
	add_ai.disabled = not bool(slot.get("can_add_ai", false))
	var close_button: Button = row["close"] as Button
	close_button.visible = is_open
	close_button.disabled = not bool(slot.get("can_close", false))
	var open_button: Button = row["open"] as Button
	open_button.visible = within and kind == "closed"
	open_button.disabled = not bool(slot.get("can_open", false))
	var remove_button: Button = row["remove_ai"] as Button
	remove_button.visible = kind == "ai"
	remove_button.disabled = not bool(slot.get("can_remove_ai", false))
	_ui.apply_slot_moderation(row, slot)

func _tone_color(tone: String) -> Color:
	match tone:
		"ok":
			return WarsOfZurnaTheme.OK
		"warn":
			return WarsOfZurnaTheme.GOLD
		"error":
			return WarsOfZurnaTheme.ERROR
		"ai":
			return Color(0.69, 0.78, 0.95, 1.0)
		"cream":
			return WarsOfZurnaTheme.CREAM
		"muted":
			return WarsOfZurnaTheme.MUTED
	return WarsOfZurnaTheme.DIM

func _refresh_footer_view() -> void:
	_ui.refresh_footer(_view, _current_feedback_text(), _current_feedback_color(), bool(_view.get("is_host", false)))


func _current_feedback_text() -> String:
	if not _local_feedback.is_empty():
		return _local_feedback
	if not _server_feedback.is_empty():
		return _server_feedback
	if bool(_view.get("empty", true)):
		var launch_hint: String = LobbyUxHelpers.launch_hint(_launch_pending, _launch_action, _client.get_phase_name())
		if not launch_hint.is_empty():
			return launch_hint
	if not _view.is_empty():
		return String(_view.get("roster_hint", ""))
	return "Waiting for room state"

func _current_feedback_color() -> Color:
	if not _local_feedback.is_empty():
		return WarsOfZurnaTheme.ERROR if _local_feedback_error else WarsOfZurnaTheme.MUTED
	if not _server_feedback.is_empty():
		return WarsOfZurnaTheme.ERROR if _server_feedback_error else WarsOfZurnaTheme.OK
	if not _view.is_empty():
		return _tone_color(String(_view.get("roster_hint_tone", "muted")))
	return WarsOfZurnaTheme.MUTED

func _sync_local_team_context() -> void:
	if _client == null:
		return
	var local: Dictionary = _view.get("local", {}) as Dictionary
	if not bool(local.get("present", false)):
		_client.set_local_team_context(-1, -1)
		return
	var local_slot: int = int(local.get("slot", 0))
	var team_id: int = int(local.get("team_id", 0))
	var has_ally: int = 0
	for raw: Variant in _view.get("slots", []) as Array:
		var slot: Dictionary = raw as Dictionary
		if int(slot.get("slot", 0)) != local_slot and bool(slot.get("is_active", false)) and int(slot.get("team_id", 0)) == team_id:
			has_ally = 1
			break
	_client.set_local_team_context(team_id, has_ally)

func _refresh_chat() -> void:
	if _ui._chat_panel == null or _client == null:
		return
	var usable: bool = _client.can_use_chat()
	_ui._chat_panel.set_local_slot(_client.get_local_slot())
	_ui._chat_panel.set_has_team(_client.has_team_ally())
	_ui._chat_panel.set_entries(_client.get_chat_entries(), _client.get_local_team_id())
	_ui._chat_panel.set_input_enabled(usable)
	if usable:
		_client.mark_chat_read()

func _refresh_leave_button() -> void:
	if _ui._leave_button == null:
		return
	var confirming: bool = _leave_confirm_until_ms > 0 and _now_ms() < _leave_confirm_until_ms
	var in_match: bool = _is_in_match_state()
	var room_empty: bool = _room_state.is_empty()
	_ui._leave_button.disabled = in_match
	_ui._leave_button.text = LobbyUxHelpers.leave_button_text(in_match, room_empty, confirming)
	_ui._leave_button.tooltip_text = LobbyUxHelpers.leave_button_tooltip(room_empty, confirming)

func _is_in_match_state() -> bool:
	return not _room_state.is_empty() and String(_room_state.get("state", &"waiting")) == "in_match"

# --- Host settings actions -----------------------------------------------------

func _request_settings_action(action: StringName, args: Dictionary) -> bool:
	if _client == null or _room_state.is_empty():
		_set_local_feedback("You are not in a room.", true)
		_refresh_footer_view()
		return false
	if not bool(_view.get("is_host", false)):
		_set_local_feedback(LobbyRosterModel.humanize_error(&"not_host"), true)
		_refresh_footer_view()
		return false
	if not bool(_view.get("can_edit_settings", false)):
		_set_local_feedback(LobbyRosterModel.humanize_error(&"room_in_match"), true)
		_refresh_footer_view()
		return false
	var now: int = _now_ms()
	if LobbyRosterModel.is_rate_limited(_last_settings_ms, now, LobbyRosterModel.MIN_SETTINGS_INTERVAL_MS):
		_set_local_feedback("Please wait a moment before changing settings again.", true)
		_refresh_footer_view()
		return false
	var request: Dictionary = LobbyRosterModel.build_settings_request(
		_room_state, action, args, LobbyRosterModel.supported_settings_keys(_room_state)
	)
	if not bool(request.get("ok", false)):
		_set_local_feedback(String(request.get("error", "That setting is not valid.")), true)
		_refresh_footer_view()
		return false
	_last_settings_ms = now
	var patch: Dictionary = request.get("patch", {}) as Dictionary
	var unsupported: Array = request.get("unsupported", []) as Array
	if not unsupported.is_empty():
		_apply_local_rule_change(action, args)
		_optimistic.clear()
		_set_server_feedback("", false)
		_set_local_feedback("Kept on this host — the server does not accept this setting yet.", false)
		_refresh_view()
		return true
	_set_local_feedback("", false)
	_set_server_feedback("", false)
	_optimistic = _optimistic_from_patch(patch)
	_refresh_view()
	var error: Error = _send_settings_patch(patch)
	if error != OK:
		_optimistic.clear()
		_set_local_feedback("Could not send the room settings to the server.", true)
		_refresh_view()
		return false
	return true

func _send_settings_patch(patch: Dictionary) -> Error:
	if _skirmish != null and _skirmish.has_method("request_settings"):
		return _skirmish.request_settings(patch)
	if _bridge != null and _bridge.has_method("request_room_settings"):
		return _bridge.request_room_settings(patch)
	return ERR_UNCONFIGURED

func _optimistic_from_patch(patch: Dictionary) -> Dictionary:
	var optimistic: Dictionary = {}
	for key: String in ["map_size", "size_id", "seed", "team_mode"]:
		if patch.has(key):
			optimistic[key] = patch[key]
	return optimistic

func _apply_local_rule_change(action: StringName, args: Dictionary) -> void:
	match action:
		&"map_type":
			_local_rules["map_type_id"] = String(MapArchetypeRegistry.normalize(StringName(String(args.get("map_type_id", "")))))
		&"starting_age":
			_local_rules["starting_age_id"] = String(GameSettings.normalize_starting_age_id(args.get("starting_age_id", "")))
		&"starting_resources":
			_local_rules["starting_resources_multiplier"] = GameSettings.normalize_starting_resources_multiplier(args.get("starting_resources_multiplier", 1.0))
		&"rule":
			var key: String = String(args.get("key", ""))
			if LobbyRosterModel.RULE_TOGGLE_KEYS.has(key):
				_local_rules[key] = bool(args.get("value", false))
		&"territory_config":
			var target: int = int(args.get("score_target", LobbyRosterModel.DEFAULT_SCORE_TARGET))
			_local_rules["score_target"] = clampi(target, LobbyRosterModel.MIN_SCORE_TARGET, LobbyRosterModel.MAX_SCORE_TARGET)

func _on_map_size_pressed(size_id: StringName) -> void:
	_request_settings_action(&"map_size", {"size_id": String(size_id)})

func _on_team_mode_pressed(mode_id: StringName) -> void:
	_request_settings_action(&"team_mode", {"mode": String(mode_id)})

func _on_starting_age_pressed(age_id: StringName) -> void:
	_request_settings_action(&"starting_age", {"starting_age_id": String(age_id)})
func _on_starting_resources_pressed(multiplier: float) -> void: _request_settings_action(&"starting_resources", {"starting_resources_multiplier": multiplier})

func _on_map_type_selected(index: int) -> void:
	if index < 0 or index >= _ui._map_type_ids.size():
		return
	_request_settings_action(&"map_type", {"map_type_id": _ui._map_type_ids[index]})

func _on_rule_toggle_pressed(key: String) -> void:
	var rules: Dictionary = _view.get("rules", {}) as Dictionary
	var current: bool = bool(rules.get(key, LobbyRosterModel.RULE_TOGGLE_DEFAULTS.get(key, false)))
	_request_settings_action(&"rule", {"key": key, "value": not current})

func _on_seed_submitted(text: String) -> void:
	submit_seed_text(text)

func _on_seed_focus_exited() -> void:
	if _ui._seed_input == null or not _ui._seed_input.editable:
		return
	var trimmed: String = _ui._seed_input.text.strip_edges()
	if trimmed != String(_view.get("seed_text", "")):
		submit_seed_text(trimmed)

func _on_seed_random_pressed() -> void:
	_request_settings_action(&"seed", {"seed": LobbyRosterModel.random_seed_value()})

func submit_seed_text(text: String) -> bool:
	var value: int = LobbyRosterModel.parse_seed_text(text)
	if value < 0:
		_set_local_feedback("Seed must be a whole number from 0 to %d." % MatchRoster.MAX_SEED, true)
		_refresh_footer_view()
		return false
	return _request_settings_action(&"seed", {"seed": value})

func _on_slot_team_pressed(slot: int) -> void: _request_settings_action(&"cycle_team", {"slot": slot})

func _on_slot_nation_selected(index: int, slot: int) -> void:
	if slot < 1 or slot > _ui._slot_rows.size():
		return
	var option: OptionButton = _ui._slot_rows[slot - 1]["nation_option"] as OptionButton
	if index < 0 or index >= option.item_count:
		return
	_request_settings_action(&"nation", {"slot": slot, "nation_id": String(option.get_item_metadata(index))})

func _on_slot_add_ai_pressed(slot: int) -> void: _request_settings_action(&"add_ai", {"slot": slot})
func _on_slot_close_pressed(slot: int) -> void: _request_settings_action(&"seat_open", {"slot": slot, "open": false})
func _on_slot_open_pressed(slot: int) -> void: _request_settings_action(&"seat_open", {"slot": slot, "open": true})
func _on_slot_remove_ai_pressed(slot: int) -> void: _request_settings_action(&"remove_ai", {"slot": slot})
func _on_slot_kick_pressed(slot: int) -> void: _request_moderation_action(LobbyModerationModel.ACTION_KICK, slot)
func _on_slot_transfer_host_pressed(slot: int) -> void: _request_moderation_action(LobbyModerationModel.ACTION_TRANSFER, slot)
func press_kick_slot(slot: int) -> bool:
	return _request_moderation_action(LobbyModerationModel.ACTION_KICK, slot)
func press_transfer_host_slot(slot: int) -> bool:
	return _request_moderation_action(LobbyModerationModel.ACTION_TRANSFER, slot)

func _request_moderation_action(action: StringName, target_slot: int) -> bool:
	var check: Dictionary = LobbyModerationModel.validate_action(_view, _room_state, action, target_slot)
	if not bool(check.get("ok", false)):
		_set_local_feedback(String(check.get("message", "That action is not available.")), true)
		_refresh_footer_view()
		return false
	_set_local_feedback("", false)
	_set_server_feedback("", false)
	var error: Error = LobbyModerationModel.send_request(_bridge, action, target_slot)
	var outcome: Dictionary = LobbyModerationModel.result_message(action, target_slot, error)
	_set_local_feedback(String(outcome.get("message", "")), bool(outcome.get("is_error", false)))
	_refresh_view()
	return error == OK

func _on_local_nation_selected(index: int) -> void:
	if index < 0 or index >= _ui._local_nation_ids.size():
		return
	_request_settings_action(&"nation", {"slot": _local_slot(), "nation_id": _ui._local_nation_ids[index]})

func _on_local_team_selected(index: int) -> void:
	if index < 0:
		return
	_request_settings_action(&"set_team", {"slot": _local_slot(), "team_id": index + 1})

# --- Ready / start / leave / chat ----------------------------------------------

func _on_ready_pressed() -> void: press_ready()

func press_ready() -> bool:
	if _client == null:
		return false
	var local: Dictionary = _view.get("local", {}) as Dictionary
	if not bool(local.get("can_toggle_ready", false)):
		_set_local_feedback("Ready is unavailable right now.", true)
		_refresh_footer_view()
		return false
	var target: bool = not bool(local.get("ready", false))
	return _send_ready_intent(target)

func _send_ready_intent(target: bool) -> bool:
	if _client == null:
		return false
	var now: int = _now_ms()
	if LobbyRosterModel.is_rate_limited(_last_ready_ms, now, LobbyRosterModel.MIN_READY_INTERVAL_MS):
		return false
	_last_ready_ms = now
	_set_local_feedback("", false)
	_set_server_feedback("", false)
	var error: Error = ERR_UNCONFIGURED
	if target:
		NetworkMatchMapCache.lobby_ensure(self, _room_state)
	if _skirmish != null and _skirmish.has_method("request_ready"):
		error = _skirmish.request_ready(target)
	elif _bridge != null:
		error = _bridge.request_set_ready(target)
	if error != OK:
		_set_local_feedback("Could not change ready state.", true)
	_refresh_view()
	return error == OK

func _on_start_pressed() -> void: press_start()

func press_start() -> bool:
	var start: Dictionary = _view.get("start", {}) as Dictionary
	if not bool(_view.get("is_host", false)):
		_set_local_feedback(LobbyRosterModel.humanize_error(&"not_host"), true)
		_refresh_footer_view()
		return false
	if not bool(start.get("can_start", false)):
		_set_local_feedback(String(start.get("start_disabled_reason", "The room is not ready to start yet.")), false)
		_refresh_footer_view()
		return false
	return _send_ready_intent(true)

func _on_leave_pressed() -> void: press_leave()

func press_leave() -> bool:
	if _is_in_match_state():
		return false
	if _room_state.is_empty():
		_leave_to_browser()
		return true
	var now: int = _now_ms()
	if _leave_confirm_until_ms > now:
		_leave_confirm_until_ms = 0
		_leave_to_browser()
		return true
	_leave_confirm_until_ms = now + LEAVE_CONFIRM_MS
	_refresh_leave_button()
	return false

func press_escape() -> void:
	if _is_in_match_state():
		return
	_leave_confirm_until_ms = 0
	_leave_to_browser()

func _leave_to_browser() -> void:
	if _client != null:
		if _client.is_connected_phase() and not _client.get_room_state().is_empty():
			_client.request_leave_room()
		DedicatedConnectionState.address = _client.get_address()
		DedicatedConnectionState.port = _client.get_port()
		DedicatedConnectionState.transport = _client.get_transport()
		DedicatedConnectionState.player_name = _client.get_player_name()
	DedicatedConnectionState.room_state = {}
	DedicatedConnectionState.room_id = ""
	DedicatedConnectionState.local_slot = 0
	DedicatedConnectionState.connected_before_scene_change = false
	DedicatedConnectionState.clear_token()
	NetworkMatchMapCache.dispose()
	_leaving_to_scene = true
	back_to_browser_requested.emit()
	if navigation_enabled and is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			tree.change_scene_to_file(BROWSER_SCENE_PATH)

func _on_chat_submitted(channel: StringName, text: String) -> void:
	if _client == null:
		return
	var now: int = _now_ms()
	if LobbyRosterModel.is_rate_limited(_last_chat_ms, now, CHAT_MIN_INTERVAL_MS):
		if _ui._chat_panel != null:
			_ui._chat_panel.set_notice("You are sending messages too fast.")
		return
	_last_chat_ms = now
	_client.send_chat(channel, text)

# --- Public UI / automation API ------------------------------------------------

func get_feedback_text() -> String: return _ui._feedback_label.text if _ui != null else ""
func get_roster_hint_text() -> String: return _ui._roster_hint_label.text if _ui != null else ""
func get_header_title_text() -> String: return _ui._title_label.text if _ui != null else ""
func get_room_id_text() -> String: return _ui._room_id_label.text if _ui != null else ""
func get_state_label_text() -> String: return _ui._state_label.text if _ui != null else ""
func get_connection_label_text() -> String: return _ui._connection_label.text if _ui != null else ""
func get_capacity_text() -> String: return _ui._capacity_label.text if _ui != null else ""
func get_rules_note_text() -> String: return _ui._rules_note_label.text if _ui != null else ""
func get_local_summary_text() -> String: return _ui._local_summary_label.text if _ui != null else ""

func get_slot_summary(slot: int) -> String:
	var slots: Array = _view.get("slots", []) as Array
	if slot < 1 or slot > slots.size():
		return ""
	var entry: Dictionary = slots[slot - 1] as Dictionary
	var parts: Array[String] = [String(entry.get("name", "")), String(entry.get("state_text", ""))]
	if bool(entry.get("is_active", false)):
		parts.append(String(entry.get("team_label", "")))
		parts.append(String(entry.get("nation_name", "")))
	if not String(entry.get("badge_text", "")).is_empty():
		parts.append(String(entry.get("badge_text", "")))
	return "  ·  ".join(PackedStringArray(parts))

func get_host_lock_label() -> Label: return _ui._host_lock_label
func get_rules_note_label() -> Label: return _ui._rules_note_label
func get_chat_panel() -> ChatPanel: return _ui._chat_panel

func get_widget(widget_name: StringName) -> Control:
	match widget_name:
		&"leave_button": return _ui._leave_button
		&"map_type_option": return _ui._map_type_option
		&"map_type_detail_label": return _ui._map_type_detail_label
		&"map_preview": return _ui._map_preview
		&"seed_input": return _ui._seed_input
		&"seed_random_button": return _ui._seed_random_button
		&"territory_clock_option": return null
		&"territory_score_option": return null
		&"local_nation_option": return _ui._local_nation_option
		&"local_team_option": return _ui._local_team_option
		&"ready_button": return _ui._ready_button
		&"start_button": return _ui._start_button
		&"chat_panel": return _ui._chat_panel
		&"feedback_label": return _ui._feedback_label
		&"host_lock_label": return _ui._host_lock_label
		&"rules_note_label": return _ui._rules_note_label
	return null

func _slot_row(slot: int) -> Dictionary:
	return _ui._slot_rows[slot - 1] if slot >= 1 and slot <= _ui._slot_rows.size() else {}
func get_slot_widget(slot: int, widget_name: StringName) -> Control:
	return _slot_row(slot).get(String(widget_name), null) as Control

func get_chip_button(kind: StringName, id: StringName) -> Button:
	match kind:
		&"map_size": return _ui._size_buttons.get(id, null) as Button
		&"team_mode": return _ui._team_mode_buttons.get(id, null) as Button
	return null

func get_age_button(age_id: StringName) -> Button:
	return _ui._age_buttons.get(age_id, null) as Button
func get_starting_resources_button(multiplier: float) -> Button:
	return _ui._starting_resources_buttons.get(GameSettings.normalize_starting_resources_multiplier(multiplier), null) as Button

func get_rule_button(key: String) -> Button:
	return _ui._rule_buttons.get(key, null) as Button

# --- Small state helpers -------------------------------------------------------

func _now_ms() -> int: return _now_ms_override if _now_ms_override >= 0 else Time.get_ticks_msec()

func _set_local_feedback(message: String, is_error: bool) -> void:
	_local_feedback = message
	_local_feedback_error = is_error and not message.is_empty()

func _set_server_feedback(message: String, is_error: bool) -> void:
	_server_feedback = message
	_server_feedback_error = is_error and not message.is_empty()

# __PART7__

