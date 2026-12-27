class_name DedicatedDuelClient
extends Node3D
## Client-only presentation root for a duel played inside a dedicated-server room.
##
## Root node is named `DedicatedServer` with a child `Bridge`
## ([DedicatedServerBridge]) so RPCs match `/root/DedicatedServer/Bridge`.
## The scene reuses the persistent ENet peer from the server browser; there are
## no host services and no AI. Input intents go through
## [DedicatedClientCommandEndpoint] -> [DedicatedRoomClient] -> RPC, and the
## authoritative room snapshots / match result from the server drive both heroes
## and the HUD.

const BROWSER_SCENE_PATH: String = "res://scenes/multiplayer/server_browser.tscn"
const MENU_SCENE_PATH: String = "res://scenes/menus/main_menu.tscn"
const DUEL_SCENE_PATH: String = "res://scenes/match/dedicated_duel.tscn"
const HOST_SLOT: int = 1
const CLIENT_SLOT: int = 2
const DRAW_SLOT: int = 0
const NO_WINNER_SLOT: int = -1
const HERO_SPAWN_Y_OFFSET: float = 0.05
const SNAPSHOT_LERP_SPEED: float = 12.0
const NO_ROOM_MESSAGE: String = "Not connected to a server room"
const PROMPT_REMATCH: String = "Press Enter to ready for a rematch — Esc to leave the room"
const PROMPT_OPPONENT_LEFT: String = "Press Enter to return to the rooms"
const PROMPT_NO_ROOM: String = "Press Enter to return to the menu"
const PROMPT_DISCONNECTED: String = "Press Enter to return to the menu"
const FALLBACK_MAP_NAME: String = "Test Valley"

@onready var _map: TestValleyMap = $TestValley as TestValleyMap
@onready var _camera_rig: RtsCameraController = $CameraRig as RtsCameraController
@onready var _world_picker: WorldPicker = $WorldPicker as WorldPicker
@onready var _hero_selection: HeroSelectionController = $HeroSelection as HeroSelectionController
@onready var _input_controller: PrototypeInputController = $InputController as PrototypeInputController
@onready var _knight: HeroEntity = $Knight as HeroEntity
@onready var _crimson_knight: HeroEntity = $CrimsonKnight as HeroEntity
@onready var _hud: MatchHud = $MatchHud as MatchHud
@onready var _bridge: DedicatedServerBridge = $Bridge as DedicatedServerBridge
@onready var _reconnect_overlay: ReconnectOverlay = get_node_or_null(^"ReconnectLayer/ReconnectOverlay") as ReconnectOverlay

var _client: DedicatedRoomClient = null
var _endpoint: DedicatedClientCommandEndpoint = null
var _visibility_culler: VisibilityCullingController = null
var _local_slot: int = 0
var _room_id: String = ""
var _room_state: Dictionary = {}
var _local_hero: HeroEntity = null
var _remote_hero: HeroEntity = null
var _session_active: bool = false
var _match_over: bool = false
var _winner_slot: int = NO_WINNER_SLOT
var _opponent_left: bool = false
var _terminal_kind: StringName = &""
var _rematch_requested_local: bool = false
var _navigating: bool = false
var _reload_pending: bool = false
var _shutting_down: bool = false
var _client_has_snapshot: bool = false
var _last_snapshot_seq: int = -1
var _target_positions: Dictionary = {}
var _target_yaws: Dictionary = {}
var _paused_for_reconnect: bool = false
var _reconnect_failed_terminal: bool = false
var _pause_remaining_seconds: float = 0.0
var _chat: DuelChatController = null


func _ready() -> void:
	if not _has_required_bindings():
		return
	_configure_presentation()
	_ensure_reconnect_overlay()
	_client = DedicatedRoomClient.new()
	_client.configure(_bridge)
	_chat = DuelChatController.new()
	_chat.setup(self, _client)
	_endpoint = DedicatedClientCommandEndpoint.new()
	_configure_input(1)
	_connect_bridge_signals()
	_connect_reconnect_signals()
	_start_from_connection_state()


func _exit_tree() -> void:
	_shutting_down = true
	_session_active = false
	ProceduralAnimationBinder.detach(_knight)
	ProceduralAnimationBinder.detach(_crimson_knight)
	if _client != null:
		_client.detach_transport_signals()
		if not _navigating:
			_client.disconnect_from_server()


func _process(delta: float) -> void:
	if _client != null:
		_client.tick(delta)
	_update_reconnect_overlay(delta)
	var frozen: bool = _paused_for_reconnect or _reconnect_failed_terminal or is_reconnecting()
	if _client_has_snapshot and not _match_over and _session_active and not frozen:
		_apply_client_interpolation(delta)


func _unhandled_input(event: InputEvent) -> void:
	if _reconnect_failed_terminal:
		if _is_escape_press(event) or _is_enter_press(event):
			get_viewport().set_input_as_handled()
			_on_reconnect_failed_confirm()
		return
	if _paused_for_reconnect or is_reconnecting():
		if event is InputEventKey or event is InputEventMouseButton:
			get_viewport().set_input_as_handled()
		return
	if _hud == null or not _hud.is_result_visible():
		return
	if _is_escape_press(event):
		get_viewport().set_input_as_handled()
		_on_result_escape()
		return
	if not _is_enter_press(event):
		return
	get_viewport().set_input_as_handled()
	_on_result_enter()


# --- Public API (tests/automation) ---------------------------------------------

func get_client() -> DedicatedRoomClient:
	return _client


func get_bridge() -> DedicatedServerBridge:
	return _bridge


## Dedicated-duel chat panel (created on the chat CanvasLayer above the HUD).
func get_chat_panel() -> ChatPanel:
	return _chat.get_panel() if _chat != null else null


## True when chat may accept input: in an active match, not paused/reconnecting
## and the result overlay is not up.
func is_chat_input_available() -> bool:
	return _is_chat_input_available()


## Test/automation hook: opens the chat window when input is allowed.
func press_open_chat() -> bool:
	var panel: ChatPanel = get_chat_panel()
	if panel == null or not _is_chat_input_available():
		return false
	panel.open_chat()
	return panel.is_open()


func _is_chat_input_available() -> bool:
	if _client == null or _paused_for_reconnect or is_reconnecting() or _reconnect_failed_terminal:
		return false
	if _hud == null or _hud.is_result_visible():
		return false
	if not _session_active or _match_over or _terminal_kind != &"":
		return false
	return _client.can_use_chat()


func _refresh_chat() -> void:
	if _chat != null:
		_chat.refresh(_is_chat_input_available())


## Reconnect/pause overlay (waiting-for-player, self reconnect, AI notice,
## expired failure). Always non-null once the scene is ready.
func get_reconnect_overlay() -> ReconnectOverlay:
	return _reconnect_overlay


## True while the server has paused this match for a disconnected player.
func is_paused_for_reconnect() -> bool:
	return _paused_for_reconnect


## True while this client is auto-reconnecting to resume its seat.
func is_reconnecting() -> bool:
	return _client != null and _client.is_reconnecting()


## Latest sanitized pause state from the server (empty/not paused by default).
func get_pause_state() -> Dictionary:
	if _client == null:
		return {"paused": false, "players": [], "min_remaining_ms": 0, "label": ""}
	return _client.get_pause_state()


## True when the reconnect window expired and the overlay is a terminal state.
func is_reconnect_failed() -> bool:
	return _reconnect_failed_terminal


func get_hud() -> MatchHud:
	return _hud


func get_input_controller() -> PrototypeInputController:
	return _input_controller


func get_selection() -> HeroSelectionController:
	return _hero_selection


func get_camera_rig() -> RtsCameraController:
	return _camera_rig


func get_world_picker() -> WorldPicker:
	return _world_picker


func get_map() -> TestValleyMap:
	return _map


func get_knight() -> HeroEntity:
	return _knight


func get_crimson_knight() -> HeroEntity:
	return _crimson_knight


func get_local_slot() -> int:
	return _local_slot


func get_local_hero() -> HeroEntity:
	return _local_hero


func get_remote_hero() -> HeroEntity:
	return _remote_hero


func get_hero_for_slot(slot: int) -> HeroEntity:
	return _hero_for_slot(slot)


func get_room_id() -> String:
	return _room_id


func is_match_over() -> bool:
	return _match_over


func get_winner_slot() -> int:
	return _winner_slot


func has_client_snapshot() -> bool:
	return _client_has_snapshot


func is_session_active() -> bool:
	return _session_active


func is_rematch_requested() -> bool:
	return _rematch_requested_local


## Programmatic equivalents of pressing Enter/Esc on the visible result overlay.
func press_enter_on_result() -> void:
	if _hud != null and _hud.is_result_visible():
		_on_result_enter()


func press_escape_on_result() -> void:
	if _hud != null and _hud.is_result_visible():
		_on_result_escape()


# --- Setup ---------------------------------------------------------------------

func _has_required_bindings() -> bool:
	if _map == null:
		push_error("DedicatedDuelClient: TestValley map node is missing or has the wrong type.")
	if _camera_rig == null:
		push_error("DedicatedDuelClient: CameraRig node is missing or has the wrong type.")
	if _world_picker == null:
		push_error("DedicatedDuelClient: WorldPicker node is missing or has the wrong type.")
	if _hero_selection == null:
		push_error("DedicatedDuelClient: HeroSelection node is missing or has the wrong type.")
	if _input_controller == null:
		push_error("DedicatedDuelClient: InputController node is missing or has the wrong type.")
	if _knight == null or _crimson_knight == null:
		push_error("DedicatedDuelClient: hero nodes are missing or have the wrong type.")
	if _hud == null:
		push_error("DedicatedDuelClient: MatchHud node is missing or has the wrong type.")
	if _bridge == null:
		push_error("DedicatedDuelClient: Bridge node is missing or has the wrong type.")
	return (
		_map != null and _camera_rig != null and _world_picker != null
		and _hero_selection != null and _input_controller != null
		and _knight != null and _crimson_knight != null and _hud != null
		and _bridge != null
	)


func _configure_presentation() -> void:
	# Guests never simulate: hero bodies stay static and follow snapshots.
	_knight.set_physics_process(false)
	_crimson_knight.set_physics_process(false)
	_knight.owner_peer_id = HOST_SLOT
	_crimson_knight.owner_peer_id = CLIENT_SLOT
	var offset := Vector3(0.0, HERO_SPAWN_Y_OFFSET, 0.0)
	_knight.global_position = _map.get_spawn_position() + offset
	_crimson_knight.global_position = _map.get_opposing_spawn_position() + offset
	_camera_rig.configure_bounds(_map.get_playable_bounds())
	var camera: Camera3D = _camera_rig.get_camera()
	if camera != null:
		_world_picker.set_camera(camera)
		_setup_visibility_culling(camera)
	_hero_selection.selection_changed.connect(_on_selection_changed)
	_hud.set_result_prompt(PROMPT_REMATCH)
	_hud.set_enter_action_label("Ready for rematch (after match)")
	_hud.clear_hero()
	_hud.show_enemy(_remote_or_default_enemy())
	_hud.hide_match_result()
	for hero: HeroEntity in [_knight, _crimson_knight]:
		if hero != null and is_instance_valid(hero):
			ProceduralAnimationBinder.attach_to_hero(hero, true, true)
	_apply_team_color_to_hero(_knight, TeamColors.get_team_color(HOST_SLOT))
	_apply_team_color_to_hero(_crimson_knight, TeamColors.get_team_color(CLIENT_SLOT))


func _setup_visibility_culling(camera: Camera3D) -> void:
	_visibility_culler = VisibilityCullingController.new()
	_visibility_culler.name = "VisibilityCulling"
	add_child(_visibility_culler)
	_visibility_culler.configure(camera, null, _map)
	for hero: HeroEntity in [_knight, _crimson_knight]:
		if hero != null and is_instance_valid(hero):
			_visibility_culler.register_entity_node(hero)


func _apply_team_color_to_hero(hero: HeroEntity, team_color: Color) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	var visual_root: Node3D = hero.get_node_or_null(HeroEntity.VISUAL_ROOT_PATH) as Node3D
	if visual_root != null:
		TeamColorApplier.apply_to_hero(visual_root, team_color)


func _configure_input(local_slot: int) -> void:
	_endpoint.configure(_client, local_slot)
	_input_controller.configure(_world_picker, _hero_selection, _endpoint, local_slot)
	_input_controller.set_commands_enabled(false)


func _set_input_enabled(enabled: bool) -> void:
	if _input_controller != null:
		_input_controller.set_commands_enabled(enabled)


func _connect_bridge_signals() -> void:
	_bridge.snapshot_received.connect(_on_snapshot_received)
	_bridge.feedback_received.connect(_on_feedback_received)
	_bridge.match_ended_received.connect(_on_match_ended_received)
	_bridge.match_started_received.connect(_on_match_started_received)
	_bridge.room_updated_received.connect(_on_room_updated_received)
	_bridge.room_left_received.connect(_on_room_left_received)
	_bridge.room_closed_received.connect(_on_room_closed_received)
	_bridge.error_received.connect(_on_error_received)
	_bridge.disconnected_from_server.connect(_on_disconnected_from_server)
	_bridge.player_replaced_by_ai_received.connect(_on_player_replaced_by_ai_received)


## Creates the overlay layer in code when the scene was built without one
## (keeps the duel scene robust for embedded/test instances).
func _ensure_reconnect_overlay() -> void:
	if _reconnect_overlay != null:
		return
	var layer := CanvasLayer.new()
	layer.name = "ReconnectLayer"
	layer.layer = 20
	add_child(layer)
	var overlay := ReconnectOverlay.new()
	overlay.name = "ReconnectOverlay"
	overlay.visible = false
	layer.add_child(overlay)
	_reconnect_overlay = overlay


func _connect_reconnect_signals() -> void:
	_client.pause_state_changed.connect(_on_pause_state_changed)
	_client.reconnect_state_changed.connect(_on_reconnect_state_changed)
	_client.reconnect_failed.connect(_on_reconnect_failed)
	_client.resumed_from_reconnect.connect(_on_resumed_from_reconnect)


func _update_reconnect_overlay(delta: float) -> void:
	if _reconnect_overlay == null or _reconnect_failed_terminal:
		return
	if is_reconnecting():
		_reconnect_overlay.update_countdown(_client.get_reconnect_remaining_seconds())
		return
	if _paused_for_reconnect:
		_pause_remaining_seconds = maxf(_pause_remaining_seconds - delta, 0.0)
		_reconnect_overlay.update_countdown(_pause_remaining_seconds)


func _start_from_connection_state() -> void:
	var adopted: bool = _client.adopt_persistent_connection(DedicatedConnectionState.player_name)
	if adopted:
		_client.set_server_name(DedicatedConnectionState.server_name)
	if adopted and DedicatedConnectionState.has_room_context():
		_enter_session(DedicatedConnectionState.room_state, DedicatedConnectionState.local_slot)
		return
	_show_no_room_overlay()


func _enter_session(room_state: Dictionary, slot: int) -> void:
	_local_slot = clampi(slot, HOST_SLOT, CLIENT_SLOT)
	_room_state = room_state.duplicate(true)
	_room_id = String(_room_state.get("room_id", ""))
	_client.restore_room_context(_room_state, _local_slot)
	_local_hero = _hero_for_slot(_local_slot)
	_remote_hero = _hero_for_slot(CLIENT_SLOT if _local_slot == HOST_SLOT else HOST_SLOT)
	_configure_input(_local_slot)
	_hud.clear_hero()
	_hud.show_enemy(_remote_hero)
	_hud.set_map_name("%s | Online Duel - Slot %d (%s)" % [_map_display_name(), _local_slot, _hero_name(_local_hero)])
	_hud.set_result_prompt(PROMPT_REMATCH)
	_hud.set_enter_action_label("Ready for rematch (after match)")
	_hud.hide_match_result()
	_session_active = true
	_match_over = false
	_terminal_kind = &""
	_paused_for_reconnect = false
	_reconnect_failed_terminal = false
	if _reconnect_overlay != null:
		_reconnect_overlay.hide_overlay()
	_set_input_enabled(true)
	_hud.show_feedback("Duel begins - good luck!", false)
	_refresh_chat()


func _show_no_room_overlay() -> void:
	_session_active = false
	_match_over = true
	_terminal_kind = &"no_room"
	_set_input_enabled(false)
	_hud.set_result_prompt(PROMPT_NO_ROOM)
	_hud.set_enter_action_label("Return to menu")
	_hud.show_match_result(false, NO_ROOM_MESSAGE, "Open Online Rooms from the main menu to connect to a dedicated server.")
	_refresh_chat()


func _remote_or_default_enemy() -> HeroEntity:
	return _remote_hero if _remote_hero != null else _crimson_knight


# --- Server event handlers -----------------------------------------------------

func _on_snapshot_received(room_id: String, snapshot: Dictionary) -> void:
	if _shutting_down or _match_over or not _session_active:
		return
	if _paused_for_reconnect or is_reconnecting() or _reconnect_failed_terminal:
		return
	if _room_id.is_empty() or room_id != _room_id:
		return
	var parsed: Dictionary = DuelSnapshot.parse(snapshot, _max_health_by_slot())
	if parsed.is_empty():
		return
	var seq: int = int(parsed["seq"])
	if seq <= _last_snapshot_seq:
		return
	_last_snapshot_seq = seq
	_apply_snapshot_data(parsed["heroes"] as Dictionary, false)


func _on_feedback_received(message: String, is_error: bool) -> void:
	if _shutting_down or _match_over or not _session_active:
		return
	_hud.show_feedback(message, is_error)


func _on_match_started_received(assigned_slot: int, room_state: Dictionary) -> void:
	if _shutting_down or _reload_pending or _client == null:
		return
	if assigned_slot < HOST_SLOT or assigned_slot > CLIENT_SLOT:
		return
	_reload_pending = true
	DedicatedConnectionState.address = _client.get_address()
	DedicatedConnectionState.port = _client.get_port()
	DedicatedConnectionState.player_name = _client.get_player_name()
	DedicatedConnectionState.server_name = _client.get_server_name()
	DedicatedConnectionState.remember_room(room_state, assigned_slot)
	call_deferred("_reload_duel_scene")


func _reload_duel_scene() -> void:
	if not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	_navigating = true
	tree.change_scene_to_file(DUEL_SCENE_PATH)


func _on_match_ended_received(winner_slot: int, final_snapshot: Dictionary) -> void:
	if _shutting_down or _match_over or _client == null or not _session_active:
		return
	if winner_slot < DRAW_SLOT or winner_slot > CLIENT_SLOT:
		return
	var parsed: Dictionary = DuelSnapshot.parse(final_snapshot, _max_health_by_slot())
	if not parsed.is_empty():
		_apply_snapshot_data(parsed["heroes"] as Dictionary, true)
	_winner_slot = winner_slot
	_enter_match_over(winner_slot, "")


func _enter_match_over(winner_slot: int, note: String) -> void:
	_match_over = true
	_session_active = false
	_rematch_requested_local = false
	_paused_for_reconnect = false
	if _reconnect_overlay != null and not _reconnect_failed_terminal:
		_reconnect_overlay.hide_overlay()
	_set_input_enabled(false)
	_hero_selection.clear_selection()
	var player_won: bool = _local_slot != 0 and winner_slot == _local_slot
	_hud.set_result_prompt(PROMPT_REMATCH)
	_hud.set_enter_action_label("Ready for rematch (after match)")
	_hud.show_match_result(player_won, _result_title(winner_slot), _result_message(winner_slot, note))
	_refresh_chat()


func _on_room_updated_received(room_state: Dictionary) -> void:
	if _shutting_down or _client == null:
		return
	_room_state = room_state.duplicate(true)
	if not _match_over:
		return
	if _terminal_kind == &"disconnected" or _terminal_kind == &"closed" or _terminal_kind == &"left" or _terminal_kind == &"no_room":
		return
	var players: Array = _room_state.get("players", []) as Array
	if players.size() < 2 or not _has_slot(players, _local_slot):
		_mark_opponent_left("Opponent left the room.")


func _mark_opponent_left(note: String) -> void:
	if _opponent_left:
		return
	_opponent_left = true
	_rematch_requested_local = false
	_hud.set_result_prompt(PROMPT_OPPONENT_LEFT)
	_hud.set_enter_action_label("Return to rooms")
	_hud.show_feedback(note, true)
	if _winner_slot != NO_WINNER_SLOT:
		var player_won: bool = _local_slot != 0 and _winner_slot == _local_slot
		_hud.show_match_result(player_won, _result_title(_winner_slot), _result_message(_winner_slot, note))
	_refresh_chat()


func _on_room_left_received(_reason: StringName) -> void:
	if _shutting_down:
		return
	_terminal_kind = &"left"
	_opponent_left = true
	_session_active = false
	_match_over = true
	_rematch_requested_local = false
	_paused_for_reconnect = false
	_room_state = {}
	if _reconnect_overlay != null:
		_reconnect_overlay.hide_overlay()
	_set_input_enabled(false)
	_hero_selection.clear_selection()
	_hud.set_result_prompt(PROMPT_OPPONENT_LEFT)
	_hud.set_enter_action_label("Return to rooms")
	_hud.show_match_result(false, "ROOM LEFT", "You left the room.")
	_refresh_chat()


func _on_room_closed_received(_reason: StringName) -> void:
	if _shutting_down:
		return
	_terminal_kind = &"closed"
	_opponent_left = true
	_session_active = false
	_match_over = true
	_rematch_requested_local = false
	_paused_for_reconnect = false
	_room_state = {}
	if _reconnect_overlay != null:
		_reconnect_overlay.hide_overlay()
	_set_input_enabled(false)
	_hero_selection.clear_selection()
	_hud.set_result_prompt(PROMPT_OPPONENT_LEFT)
	_hud.set_enter_action_label("Return to rooms")
	_hud.show_match_result(false, "ROOM CLOSED", "The room is no longer available.")
	_refresh_chat()


func _on_disconnected_from_server() -> void:
	if _shutting_down:
		return
	_terminal_kind = &"disconnected"
	_opponent_left = true
	_session_active = false
	_match_over = true
	_rematch_requested_local = false
	_set_input_enabled(false)
	_hero_selection.clear_selection()
	_hud.set_result_prompt(PROMPT_DISCONNECTED)
	_hud.set_enter_action_label("Return to menu")
	_hud.show_match_result(false, "DISCONNECTED", "Connection to the dedicated server was lost.")
	_refresh_chat()


# --- Reconnect / pause-on-disconnect handlers ----------------------------------

func _on_pause_state_changed(pause_state: Dictionary) -> void:
	if _shutting_down or _match_over or not _session_active or _reconnect_failed_terminal:
		return
	var paused: bool = bool(pause_state.get("paused", false))
	if paused:
		_paused_for_reconnect = true
		_set_input_enabled(false)
		_pause_remaining_seconds = float(int(pause_state.get("min_remaining_ms", 0))) / 1000.0
		var players: Array = pause_state.get("players", []) as Array
		if _reconnect_overlay != null:
			if players.size() == 1:
				var entry: Dictionary = players[0] as Dictionary
				_reconnect_overlay.show_waiting(String(entry.get("name", "opponent")), _pause_remaining_seconds)
			elif players.size() > 1:
				_reconnect_overlay.show_waiting_many(players.size(), _pause_remaining_seconds)
		_refresh_chat()
		return
	if _paused_for_reconnect:
		_paused_for_reconnect = false
		_pause_remaining_seconds = 0.0
		if _reconnect_overlay != null and _reconnect_overlay.get_kind() != ReconnectOverlay.KIND_AI_TAKEOVER:
			_reconnect_overlay.hide_overlay()
		if _session_active and not _match_over and _client != null:
			_set_input_enabled(not is_reconnecting())
	_refresh_chat()


func _on_reconnect_state_changed() -> void:
	if _shutting_down or _client == null:
		return
	if is_reconnecting():
		_paused_for_reconnect = true
		_set_input_enabled(false)
		_hero_selection.clear_selection()
		if _reconnect_overlay != null:
			_reconnect_overlay.show_self_reconnect(_client.get_reconnect_remaining_seconds())
		_refresh_chat()
		return
	if _client.get_resume_status() == &"resumed" and _reconnect_overlay != null and not _reconnect_failed_terminal:
		_reconnect_overlay.hide_overlay()
	_refresh_chat()


func _on_reconnect_failed(_reason: StringName, message: String) -> void:
	if _shutting_down:
		return
	_reconnect_failed_terminal = true
	_terminal_kind = &"reconnect_failed"
	_opponent_left = true
	_session_active = false
	_match_over = true
	_paused_for_reconnect = false
	_rematch_requested_local = false
	_room_state = {}
	_set_input_enabled(false)
	_hero_selection.clear_selection()
	if _reconnect_overlay != null:
		_reconnect_overlay.show_failed(message)
	_hud.show_feedback(message, true)
	_refresh_chat()


func _on_resumed_from_reconnect(snapshot: Dictionary) -> void:
	if _shutting_down or _match_over or not _session_active:
		return
	_paused_for_reconnect = false
	_reconnect_failed_terminal = false
	_terminal_kind = &""
	_pause_remaining_seconds = 0.0
	if _reconnect_overlay != null:
		_reconnect_overlay.hide_overlay()
	if _client != null:
		var room: Dictionary = _client.get_room_state()
		if not room.is_empty():
			_room_state = room.duplicate(true)
			_room_id = String(_room_state.get("room_id", _room_id))
		_local_slot = _client.get_local_slot()
	var parsed: Dictionary = DuelSnapshot.parse(snapshot, _max_health_by_slot())
	if not parsed.is_empty():
		_last_snapshot_seq = int(parsed["seq"])
		_apply_snapshot_data(parsed["heroes"] as Dictionary, true)
	_set_input_enabled(true)
	_hud.show_feedback("Reconnected - match resumed.", false)
	_refresh_chat()


func _on_player_replaced_by_ai_received(slot: int, player_name: String) -> void:
	if _shutting_down or _match_over or not _session_active or _reconnect_failed_terminal:
		return
	if slot == _local_slot:
		return
	_hud.show_feedback("AI now controls %s's forces." % player_name, false)
	# Server sends this immediately before match_resumed while the pause
	# overlay may still be up, so always show the notice; the following
	# unpause keeps KIND_AI_TAKEOVER visible until its auto-hide timer ends.
	if _reconnect_overlay != null:
		_reconnect_overlay.show_ai_takeover(player_name)


func _on_reconnect_failed_confirm() -> void:
	if not _reconnect_failed_terminal:
		return
	_return_to_browser(false)


func _on_error_received(_code: StringName, message: String) -> void:
	if _shutting_down or _client == null:
		return
	if _match_over and not _opponent_left and _rematch_requested_local:
		_rematch_requested_local = false
		_hud.set_result_prompt(PROMPT_REMATCH)
		if not message.is_empty():
			_hud.show_feedback(message, true)
	elif _session_active and not message.is_empty():
		_hud.show_feedback(message, true)


# --- Result overlay actions ----------------------------------------------------

func _on_result_enter() -> void:
	if _client == null:
		return
	if _terminal_kind == &"no_room" or _terminal_kind == &"disconnected":
		_leave_to_menu()
		return
	if _terminal_kind == &"closed" or _terminal_kind == &"left" or _opponent_left:
		_return_to_browser(_terminal_kind == &"" and not _client.get_room_state().is_empty())
		return
	if _client.get_phase() != DedicatedRoomClient.Phase.MATCH_OVER:
		_return_to_browser(not _client.get_room_state().is_empty())
		return
	if _rematch_requested_local:
		return
	var error: Error = _client.request_rematch_ready()
	if error == OK:
		_rematch_requested_local = true
		_hud.set_result_prompt("Ready for rematch - waiting for opponent...")
		_hud.show_feedback("Rematch ready - waiting for opponent.", false)
	else:
		_hud.show_feedback("Could not ready for a rematch.", true)


func _on_result_escape() -> void:
	if _client == null:
		return
	if _terminal_kind != &"" or _opponent_left:
		_on_result_enter()
		return
	if _client.is_connected_phase():
		_client.request_leave_room()
	_return_to_browser(false)


func _return_to_browser(keep_room: bool) -> void:
	if _client == null:
		return
	_navigating = true
	DedicatedConnectionState.address = _client.get_address()
	DedicatedConnectionState.port = _client.get_port()
	DedicatedConnectionState.player_name = _client.get_player_name()
	DedicatedConnectionState.server_name = _client.get_server_name()
	DedicatedConnectionState.connected_before_scene_change = true
	if keep_room:
		var room: Dictionary = _client.get_room_state()
		DedicatedConnectionState.room_state = room
		DedicatedConnectionState.room_id = String(room.get("room_id", ""))
		DedicatedConnectionState.local_slot = _local_slot
		DedicatedConnectionState.remember_token(_client.get_reconnect_token())
	else:
		DedicatedConnectionState.room_state = {}
		DedicatedConnectionState.room_id = ""
		DedicatedConnectionState.local_slot = 0
		DedicatedConnectionState.clear_token()
	if is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			tree.change_scene_to_file(BROWSER_SCENE_PATH)


func _leave_to_menu() -> void:
	_navigating = true
	if _client != null:
		_client.disconnect_from_server()
	DedicatedConnectionState.reset()
	if is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			tree.change_scene_to_file(MENU_SCENE_PATH)


# --- Snapshot application & interpolation --------------------------------------

func _apply_snapshot_data(heroes: Dictionary, snap_pose: bool) -> void:
	var should_snap: bool = snap_pose or not _client_has_snapshot
	for slot: int in [HOST_SLOT, CLIENT_SLOT]:
		if not heroes.has(slot):
			continue
		var entry: Dictionary = heroes[slot] as Dictionary
		var hero: HeroEntity = _hero_for_slot(slot)
		if hero == null:
			continue
		var position: Vector3 = entry["position"] as Vector3
		var yaw: float = float(entry["yaw"])
		var health: float = float(entry["health"])
		_target_positions[slot] = position
		_target_yaws[slot] = yaw
		if should_snap:
			hero.global_position = position
			_set_visual_yaw(hero, yaw)
		_apply_replicated_health(hero, health)
	_client_has_snapshot = true


func _apply_replicated_health(hero: HeroEntity, replicated_health: float) -> void:
	var state: HeroState = hero.get_hero_state()
	if state == null:
		return
	var current_health: float = state.get_current_health()
	if replicated_health < current_health:
		state.apply_damage(current_health - replicated_health)


func _apply_client_interpolation(delta: float) -> void:
	var weight: float = 1.0 - exp(-SNAPSHOT_LERP_SPEED * delta)
	for slot: int in [HOST_SLOT, CLIENT_SLOT]:
		var hero: HeroEntity = _hero_for_slot(slot)
		if hero == null or not _target_positions.has(slot):
			continue
		var target_position: Vector3 = _target_positions[slot] as Vector3
		hero.global_position = hero.global_position.lerp(target_position, weight)
		var visual_root: Node3D = _get_visual_root(hero)
		if visual_root != null:
			visual_root.rotation.y = lerp_angle(visual_root.rotation.y, float(_target_yaws.get(slot, 0.0)), weight)


func _max_health_by_slot() -> Dictionary:
	var limits: Dictionary = {}
	for slot: int in [HOST_SLOT, CLIENT_SLOT]:
		var hero: HeroEntity = _hero_for_slot(slot)
		if hero == null:
			continue
		var state: HeroState = hero.get_hero_state()
		if state != null:
			limits[slot] = state.get_max_health()
	return limits


func _hero_for_slot(slot: int) -> HeroEntity:
	if slot == HOST_SLOT:
		return _knight
	if slot == CLIENT_SLOT:
		return _crimson_knight
	return null


func _get_visual_root(hero: HeroEntity) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	return hero.get_node_or_null(HeroEntity.VISUAL_ROOT_PATH) as Node3D


func _set_visual_yaw(hero: HeroEntity, yaw: float) -> void:
	var visual_root: Node3D = _get_visual_root(hero)
	if visual_root != null:
		visual_root.rotation.y = yaw


# --- Text helpers --------------------------------------------------------------

func _on_selection_changed(selected_hero: HeroEntity) -> void:
	if selected_hero != null:
		_hud.show_hero(selected_hero)
	else:
		_hud.clear_hero()


func _result_title(winner_slot: int) -> String:
	if winner_slot == DRAW_SLOT:
		return "DRAW"
	return "VICTORY" if winner_slot == _local_slot else "DEFEAT"


func _result_message(winner_slot: int, note: String) -> String:
	var message: String = "Both duelists have fallen."
	if winner_slot != DRAW_SLOT and winner_slot == _local_slot:
		message = "Your rival has fallen. The valley is yours."
	elif winner_slot != DRAW_SLOT:
		message = "Your hero has fallen. Your rival holds the valley."
	if not note.is_empty():
		message += " " + note
	return message


func _map_display_name() -> String:
	if _map != null and _map.definition != null:
		var display_name: String = _map.definition.display_name.strip_edges()
		if not display_name.is_empty():
			return display_name
	return FALLBACK_MAP_NAME


func _hero_name(hero: HeroEntity) -> String:
	if hero != null and is_instance_valid(hero) and hero.get_hero_state() != null:
		var definition: HeroDefinition = hero.get_hero_state().definition
		if definition != null and not definition.display_name.strip_edges().is_empty():
			return definition.display_name
	return "Hero"


func _has_slot(players: Array, slot: int) -> bool:
	for entry: Variant in players:
		if entry is Dictionary and int((entry as Dictionary).get("slot", 0)) == slot:
			return true
	return false


func _is_enter_press(event: InputEvent) -> bool:
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo:
			if key_event.keycode == KEY_ENTER or key_event.physical_keycode == KEY_ENTER:
				return true
			if key_event.keycode == KEY_KP_ENTER or key_event.physical_keycode == KEY_KP_ENTER:
				return true
	if event.is_action_pressed("restart_match"):
		return true
	return false


func _is_escape_press(event: InputEvent) -> bool:
	if event is InputEventKey:
		var key_event: InputEvent = event as InputEventKey
		if key_event.is_pressed() and not key_event.is_echo():
			var pressed_key: int = (event as InputEventKey).keycode
			if pressed_key == KEY_ESCAPE or (event as InputEventKey).physical_keycode == KEY_ESCAPE:
				return true
	return event.is_action_pressed("ui_cancel")