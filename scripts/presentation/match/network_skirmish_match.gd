class_name NetworkSkirmishMatch
extends Node3D
## Networked skirmish match scene (2-8 seats) driven by server snapshots.
##
## Root node is named `DedicatedServer` with a child `Bridge`
## ([DedicatedServerBridge]) so RPCs match `/root/DedicatedServer/Bridge`.
## The persistent ENet peer from the lobby/server browser is adopted and the
## room context handed off through [DedicatedConnectionState] is restored:
## [DedicatedRoomClient] owns transport/reconnect/pause and [SkirmishRoomClient]
## owns the validated per-viewer snapshot mirror. Everything rendered here is
## presentation-only: the local device never simulates gameplay, never predicts
## outcomes and only sends validated command intents.

signal session_ready()
signal result_shown(winner_player_id: int)
signal left_match()

const MENU_SCENE_PATH: String = "res://scenes/menus/main_menu.tscn"
const NO_ROOM_TITLE: String = "NO ROOM"
const NO_ROOM_SUBTITLE: String = "No skirmish room context was handed to the network match scene."
const NO_ROOM_NOTE: String = "Start a skirmish room from the lobby or the dedicated test harness, then enter the match again."
const HUD_REFRESH_INTERVAL: float = 0.1
const RECONNECT_LAYER: int = 20
const DRAG_VISIBLE_PX: float = 6.0
const RESULT_REMATCH_NOTE: String = "Press Ready for Rematch: the room starts a new match when every human is ready."

@onready var _camera_rig: RtsCameraController = $CameraRig as RtsCameraController
@onready var _world_picker: WorldPicker = $WorldPicker as WorldPicker
@onready var _bridge: DedicatedServerBridge = $Bridge as DedicatedServerBridge

var _map: TestValleyMap = null
var _pending_prebuilt_map: TestValleyMap = null
var _client: DedicatedRoomClient = null
var _skirmish: SkirmishRoomClient = null
var _mirror: NetworkMatchMirror = null
var _presenter: NetworkMatchPresenter = null
var _input: NetworkMatchInput = null
var _hud: NetworkMatchHud = null
var _reconnect_overlay: ReconnectOverlay = null
var _chat: NetworkMatchChat = null

var _session_active: bool = false
var _match_over: bool = false
var _entering_session: bool = false
var _navigating: bool = false
var _shutting_down: bool = false
var _local_slot: int = 0
var _room_id: String = ""
var _room_state: Dictionary = {}
var _terminal_kind: StringName = &""
var _paused_for_reconnect: bool = false
var _reconnect_failed: bool = false
var _pause_remaining_seconds: float = 0.0
var _local_ai_takeover: bool = false
var _rematch_ready: bool = false
var _first_snapshot_seen: bool = false
var _refresh_accumulator: float = 0.0
var _hero_mounted: Dictionary = {}
var _selection_summary: Dictionary = {"empty": true}
var _peer_adopted: bool = false
var _map_build_step: int = 0


func _ready() -> void:
	if _camera_rig == null or _world_picker == null or _bridge == null:
		push_error("NetworkSkirmishMatch: required scene nodes (CameraRig, WorldPicker, Bridge) are missing.")
		return
	_load_initial_map()
	_mirror = NetworkMatchMirror.new()
	_presenter = NetworkMatchPresenter.new()
	_presenter.name = "Presenter"
	add_child(_presenter)
	_hud = NetworkMatchHud.new()
	add_child(_hud)
	_input = NetworkMatchInput.new()
	_input.name = "NetInput"
	add_child(_input)
	_client = DedicatedRoomClient.new()
	_client.configure(_bridge)
	_skirmish = SkirmishRoomClient.new()
	_skirmish.configure(_bridge)
	_ensure_reconnect_overlay()
	_build_chat()
	_connect_signals()
	_start_from_connection_state()


## Adopts the lobby-prebuild map when one was handed off (fast path), else
## instantiates the authored map scene (offline/tests/direct launch).
func _load_initial_map() -> void:
	var room_state: Dictionary = DedicatedConnectionState.room_state
	if not room_state.is_empty():
		var prebuilt: TestValleyMap = NetworkMatchMapCache.take_for_room(room_state)
		if prebuilt != null:
			prebuilt.name = "TestValley"
			prebuilt.visible = true
			add_child(prebuilt)
			_map = prebuilt
			_pending_prebuilt_map = prebuilt
			return
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var authored: TestValleyMap = map_scene.instantiate() as TestValleyMap
	authored.name = "TestValley"
	add_child(authored)
	_map = authored


func _exit_tree() -> void:
	_shutting_down = true
	_session_active = false
	if _skirmish != null:
		_skirmish.detach()
	if _client != null:
		_client.detach_transport_signals()
		_client.disconnect_from_server()
	if _chat != null:
		_chat.detach()


func _process(delta: float) -> void:
	if _shutting_down or _client == null:
		return
	_client.tick(delta)
	# Stepped map build on a live peer: one heavy step per frame and a manual
	# multiplayer poll (ACK flush) right before each step, so the ENet peer is
	# never silent long enough to trip the server's reliable-packet timeout.
	if _map_build_step == 1:
		_map_build_step = 2
	elif _map_build_step == 2:
		_map_build_step = 3
		_pump_network()
		_presenter.prepare_map_definition()
	elif _map_build_step == 3:
		_map_build_step = 0
		_pump_network()
		_presenter.rebuild_map_for_room()
		_hud.set_map_title(_build_title())
	if _mirror != null:
		_mirror.advance_clock(delta)
	if _presenter != null:
		_presenter.advance(delta)
	_update_drag_overlay()
	_update_reconnect_overlay(delta)
	_refresh_accumulator += delta
	if _refresh_accumulator >= HUD_REFRESH_INTERVAL:
		_refresh_accumulator = 0.0
		_refresh_hud(false)


## Flushes pending multiplayer packets/ACKs before a heavy synchronous step.
func _pump_network() -> void:
	if _bridge == null or not is_instance_valid(_bridge) or not _bridge.is_inside_tree():
		return
	var api: MultiplayerAPI = _bridge.multiplayer
	if api != null and api.has_multiplayer_peer():
		api.poll()


# --- Signal wiring -------------------------------------------------------------

func _connect_signals() -> void:
	_skirmish.snapshot_accepted.connect(_on_snapshot_accepted)
	_skirmish.event_received.connect(_on_event_received)
	_skirmish.feedback_received.connect(_on_feedback_received)
	_skirmish.match_started.connect(_on_match_started)
	_skirmish.match_finished.connect(_on_match_finished)
	_skirmish.local_ai_takeover.connect(_on_local_ai_takeover)
	_skirmish.room_changed.connect(_on_room_changed)
	_skirmish.pause_changed.connect(_on_skirmish_pause_changed)
	_bridge.room_left_received.connect(_on_room_left)
	_bridge.room_closed_received.connect(_on_room_closed)
	_bridge.player_replaced_by_ai_received.connect(_on_player_replaced_by_ai)
	_client.pause_state_changed.connect(_on_pause_state_changed)
	_client.reconnect_state_changed.connect(_on_reconnect_state_changed)
	_client.reconnect_failed.connect(_on_reconnect_failed)
	_client.resumed_from_reconnect.connect(_on_resumed_from_reconnect)
	_input.selection_changed.connect(_on_selection_changed)
	_input.feedback.connect(_on_input_feedback)
	_input.placement_changed.connect(_on_placement_changed)
	_input.command_sent.connect(_on_command_sent)
	_hud.train_requested.connect(_input.issue_train)
	_hud.build_requested.connect(_on_hud_build_requested)
	_hud.research_requested.connect(_input.issue_research)
	_hud.age_advance_requested.connect(_input.issue_advance_age)
	_hud.upgrade_requested.connect(_input.issue_upgrade)
	_hud.specialize_requested.connect(_input.issue_specialize)
	_hud.hero_skill_requested.connect(_on_hud_hero_skill_requested)
	_hud.hero_mount_requested.connect(_input.issue_hero_toggle_mount)
	_hud.recall_requested.connect(_input.issue_recall_hero)
	_hud.stop_requested.connect(_input.issue_stop)
	_hud.clear_rally_requested.connect(_input.issue_clear_rally)
	_hud.rematch_requested.connect(request_rematch_ready)
	_hud.leave_requested.connect(_on_result_leave)
	_hud.resume_requested.connect(close_pause_menu)
	_hud.forfeit_requested.connect(_on_forfeit_requested)


# --- Connection & room handoff -------------------------------------------------

## Restores the handed-off session. The persistent peer is adopted when still
## connected; otherwise (fake bridge in tests) the room context alone boots the
## mirror. Seats 1..8 are accepted from [DedicatedConnectionState] directly
## (bypassing the legacy 2-seat lobby helper clamp).
func _start_from_connection_state() -> void:
	_peer_adopted = _client.adopt_persistent_connection(DedicatedConnectionState.player_name)
	if _peer_adopted:
		_client.set_server_name(DedicatedConnectionState.server_name)
	var room_state: Dictionary = DedicatedConnectionState.room_state
	var slot: int = DedicatedConnectionState.local_slot
	if not room_state.is_empty() and slot >= 1 and slot <= MatchRoster.MAX_SLOTS:
		_enter_session(room_state, slot)
		return
	_show_no_room_state()


func _show_no_room_state() -> void:
	_session_active = false
	_match_over = true
	_terminal_kind = &"no_room"
	_input.set_input_enabled(false)
	_hud.set_map_title("Network Skirmish")
	_show_terminal_result(NO_ROOM_TITLE, NO_ROOM_SUBTITLE, NO_ROOM_NOTE)
	_refresh_chat()


## Boots (or reboots, for a rematch) the local presentation for one match.
func _enter_session(room_state: Dictionary, slot: int) -> void:
	_entering_session = true
	_session_active = false
	_match_over = false
	_rematch_ready = false
	_partial_reset_session()
	_local_slot = clampi(slot, 1, MatchRoster.MAX_SLOTS)
	_room_state = room_state.duplicate(true)
	_room_id = String(_room_state.get("room_id", DedicatedConnectionState.room_id))
	_terminal_kind = &""
	_first_snapshot_seen = false
	_mirror.configure(_room_state, _local_slot, _local_slot)
	_mirror.reset()
	_presenter.configure(_map, _camera_rig, _mirror, _local_slot)
	# Fast paths (no heavy work during the live handoff frame): a lobby-prebuild
	# map is adopted as-is, and a rematch with identical room map inputs keeps
	# the already built map. Only a cold rebuild on a live peer is stepped over
	# frames with the transport pumped around each heavy step.
	if _pending_prebuilt_map != null:
		_presenter.adopt_prebuilt_map(_pending_prebuilt_map)
		_pending_prebuilt_map = null
		_map_build_step = 0
	elif _presenter.matches_built_room():
		_presenter.rebind_map_binding()
		_map_build_step = 0
	else:
		_map_build_step = 1 if _peer_adopted else 0
		if not _peer_adopted:
			_presenter.rebuild_map_now()
	_world_picker.set_camera(_camera_rig.get_camera())
	_input.configure(
		_world_picker, _camera_rig.get_camera(), _camera_rig, _map, _mirror, _presenter, _skirmish
	)
	_input.clear_selection()
	_input.set_input_enabled(false)
	_hud.hide_result()
	_hud.close_pause_menu()
	_hud.set_status_banner("")
	_hud.set_map_title(_build_title())
	if _reconnect_overlay != null:
		_reconnect_overlay.hide_overlay()
	_update_chat_context()
	# Boot both mirrors with the handed-off match context. The server sent
	# `room_started` to the lobby scene before this scene existed, so the fresh
	# SkirmishRoomClient / DedicatedRoomClient instances are seeded through the
	# bridge's match_started signal (the _entering_session guard ignores the
	# controller's own handler during this bootstrap).
	_bridge.match_started_received.emit(_local_slot, _room_state.duplicate(true))
	_entering_session = false
	_session_active = true
	_sync_input_state()
	_chat.clear()
	_chat.request_history()
	_refresh_hud(true)
	_refresh_chat()
	_hud.add_log_line("Joined seat %d as %s." % [_local_slot, NetworkMatchViewModel.team_label(_mirror.get_local_team())])
	_hud.set_feedback("Connected — waiting for the first snapshot.", false)
	session_ready.emit()


func _partial_reset_session() -> void:
	_paused_for_reconnect = false
	_reconnect_failed = false
	_pause_remaining_seconds = 0.0
	_local_ai_takeover = false
	_hero_mounted.clear()
	_rematch_ready = false


func _build_title() -> String:
	return "%s  ·  %s  ·  Seat %d (%s)" % [
		_map_title_with_seed(), _room_name(), _local_slot,
		NetworkMatchViewModel.team_label(_mirror.get_local_team()),
	]


func _map_title_with_seed() -> String:
	var definition: MapDefinition = _presenter.get_map_definition()
	var roster: MatchRoster = _mirror.get_roster()
	var seed_value: int = roster.seed if roster != null else 0
	var size_id: StringName = roster.size_id if roster != null else &"duel"
	var name_text: String = "Skirmish Map"
	if definition != null and not definition.display_name.strip_edges().is_empty():
		name_text = definition.display_name.strip_edges()
	return "%s · %s · seed %d" % [name_text, String(size_id).capitalize(), seed_value]


func _room_name() -> String:
	var room_name: String = String(_room_state.get("name", "")).strip_edges()
	return room_name if not room_name.is_empty() else _room_id


func _sync_input_state() -> void:
	var enabled: bool = (
		_session_active and not _match_over and not _paused_for_reconnect
		and not _reconnect_failed and not _local_ai_takeover
		and _skirmish.is_in_match() and not _skirmish.is_paused()
		and not is_reconnecting()
	)
	_input.set_input_enabled(enabled)


# --- Server mirror handlers ----------------------------------------------------

func _on_match_started(room_state: Dictionary, local_slot: int) -> void:
	if _entering_session or _shutting_down:
		return
	# A new match started while this scene is already active (rematch ready-up).
	_hud.add_log_line("Rematch started.")
	_enter_session(room_state, local_slot)


func _on_room_changed(room_state: Dictionary) -> void:
	if _shutting_down or room_state.is_empty():
		return
	_room_state = room_state.duplicate(true)
	_room_id = String(_room_state.get("room_id", _room_id))
	_update_chat_context()
	if _session_active:
		_refresh_hud(true)
	_refresh_chat()


func _on_snapshot_accepted(snapshot: Dictionary) -> void:
	if _shutting_down or _entering_session or not _session_active or _match_over:
		return
	if _reconnect_failed:
		return
	var removed: Array[int] = _mirror.apply_snapshot(snapshot)
	if _mirror.get_seq() != int(snapshot.get("seq", 0)):
		return
	if _mirror.get_viewer_slot() > 0 and _mirror.get_viewer_slot() != _local_slot:
		return
	_presenter.sync_from_mirror()
	_input.prune_selection()
	if not _first_snapshot_seen:
		_first_snapshot_seen = true
		_hud.set_status_banner("")
		_hud.set_map_title(_build_title())
		_hud.set_feedback("Match live.", false)
		_hud.add_log_line("Match live — rendering %d visible entities." % _mirror.get_entity_count())
	_sync_input_state()
	_refresh_hud(true)


func _on_event_received(event: Dictionary) -> void:
	if _shutting_down or (not _session_active and not _match_over):
		return
	var event_type: StringName = event.get("type", &"") as StringName
	if event_type == &"hero_mount_changed":
		_hero_mounted[int(event.get("owner", 0))] = bool(event.get("mounted", false))
	var line: String = NetworkMatchViewModel.humanize_event(event, _mirror)
	if not line.is_empty():
		_hud.add_log_line(line)
	_refresh_hud(true)


func _on_feedback_received(message: String, is_error: bool) -> void:
	if _shutting_down:
		return
	_hud.set_feedback(message, is_error)


func _on_match_finished(winner_player_id: int, winner_team_id: int, final_snapshot: Dictionary) -> void:
	if _shutting_down:
		return
	_match_over = true
	_session_active = false
	_rematch_ready = false
	_paused_for_reconnect = false
	_terminal_kind = &""
	if _reconnect_overlay != null:
		_reconnect_overlay.hide_overlay()
	_input.set_input_enabled(false)
	_input.cancel_placement()
	var summary: Dictionary = NetworkMatchViewModel.build_result_summary(
		_mirror, winner_player_id, winner_team_id, final_snapshot
	)
	_hud.set_status_banner("")
	_hud.show_result(summary, RESULT_REMATCH_NOTE)
	_hud.set_rematch_state(false, RESULT_REMATCH_NOTE)
	_hud.add_log_line("%s — %s" % [String(summary["title"]), String(summary["subtitle"])])
	_refresh_chat()
	result_shown.emit(winner_player_id)


func _on_local_ai_takeover(slot: int, ai_name: String) -> void:
	if _shutting_down:
		return
	if slot != _local_slot:
		_hud.add_log_line("%s is now controlled by AI." % ai_name)
		return
	_local_ai_takeover = true
	_input.set_input_enabled(false)
	_hud.set_status_banner("AI took over your seat (%s). You are spectating." % ai_name, BannerfallTheme.CREAM)
	_hud.set_feedback("AI took over your seat.", true)
	_hud.add_log_line("AI %s took over your seat." % ai_name)
	_refresh_hud(true)


# --- Pause / reconnect / AI takeover -------------------------------------------

func _ensure_reconnect_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.name = "ReconnectLayer"
	layer.layer = RECONNECT_LAYER
	add_child(layer)
	_reconnect_overlay = ReconnectOverlay.new()
	_reconnect_overlay.name = "ReconnectOverlay"
	_reconnect_overlay.visible = false
	layer.add_child(_reconnect_overlay)


func _update_reconnect_overlay(delta: float) -> void:
	if _reconnect_overlay == null or _reconnect_failed:
		return
	if is_reconnecting():
		_reconnect_overlay.update_countdown(_client.get_reconnect_remaining_seconds())
		return
	if _paused_for_reconnect:
		_pause_remaining_seconds = maxf(_pause_remaining_seconds - delta, 0.0)
		_reconnect_overlay.update_countdown(_pause_remaining_seconds)


func _on_pause_state_changed(pause_state: Dictionary) -> void:
	if _shutting_down or _match_over or not _session_active or _reconnect_failed:
		return
	var paused: bool = bool(pause_state.get("paused", false))
	if paused:
		_paused_for_reconnect = true
		_input.set_input_enabled(false)
		_pause_remaining_seconds = float(int(pause_state.get("min_remaining_ms", 0))) / 1000.0
		var players: Array = pause_state.get("players", []) as Array
		if _reconnect_overlay != null:
			if players.size() == 1:
				var entry: Dictionary = players[0] as Dictionary
				_reconnect_overlay.show_waiting(String(entry.get("name", "a player")), _pause_remaining_seconds)
			elif players.size() > 1:
				_reconnect_overlay.show_waiting_many(players.size(), _pause_remaining_seconds)
			else:
				_reconnect_overlay.show_waiting("a disconnected player", _pause_remaining_seconds)
		_hud.set_status_banner("Match paused — waiting for a disconnected player")
		_refresh_chat()
		return
	if _paused_for_reconnect:
		_paused_for_reconnect = false
		_pause_remaining_seconds = 0.0
		if _reconnect_overlay != null and _reconnect_overlay.get_kind() != ReconnectOverlay.KIND_AI_TAKEOVER:
			_reconnect_overlay.hide_overlay()
		_sync_input_state()
		_update_status_after_resume()
	_refresh_chat()


func _on_skirmish_pause_changed(paused: bool, _pause_state: Dictionary) -> void:
	if _shutting_down or _match_over or not _session_active or _reconnect_failed:
		return
	if paused and not _paused_for_reconnect:
		_paused_for_reconnect = true
		_input.set_input_enabled(false)
		_hud.set_status_banner("Match paused — waiting for a disconnected player")
	elif not paused:
		_paused_for_reconnect = false
		_pause_remaining_seconds = 0.0
		_update_status_after_resume()
	_sync_input_state()
	_refresh_chat()


func _on_player_replaced_by_ai(slot: int, player_name: String) -> void:
	if _shutting_down or not _session_active or _match_over:
		return
	if slot == _local_slot:
		return
	_hud.add_log_line("AI took over %s's forces." % player_name)
	if _reconnect_overlay != null:
		_reconnect_overlay.show_ai_takeover(player_name)


func _on_reconnect_state_changed() -> void:
	if _shutting_down or _client == null:
		return
	if is_reconnecting():
		_paused_for_reconnect = true
		_input.set_input_enabled(false)
		if _reconnect_overlay != null:
			_reconnect_overlay.show_self_reconnect(_client.get_reconnect_remaining_seconds())
		_hud.set_status_banner("Connection lost — reconnecting to the room")
		_refresh_chat()
		return
	if _client.get_resume_status() == &"resumed" and _reconnect_overlay != null and not _reconnect_failed:
		_reconnect_overlay.hide_overlay()
	_refresh_chat()


func _on_reconnect_failed(_reason: StringName, message: String) -> void:
	if _shutting_down:
		return
	_reconnect_failed = true
	_terminal_kind = &"reconnect_failed"
	_session_active = false
	_match_over = true
	_paused_for_reconnect = false
	_room_state = {}
	_input.set_input_enabled(false)
	_input.cancel_placement()
	if _reconnect_overlay != null:
		_reconnect_overlay.show_failed(message)
	_hud.set_status_banner("")
	_show_terminal_result("DISCONNECTED", message, "Press Enter to return to the menu.")
	_refresh_chat()


func _on_resumed_from_reconnect(_snapshot: Dictionary) -> void:
	if _shutting_down or _match_over or not _session_active:
		return
	_paused_for_reconnect = false
	_reconnect_failed = false
	_terminal_kind = &""
	_pause_remaining_seconds = 0.0
	if _reconnect_overlay != null:
		_reconnect_overlay.hide_overlay()
	var room: Dictionary = _skirmish.get_room_state()
	if not room.is_empty():
		_room_state = room.duplicate(true)
		_room_id = String(_room_state.get("room_id", _room_id))
	var resumed_slot: int = _skirmish.get_local_slot()
	if resumed_slot > 0:
		_local_slot = resumed_slot
	_update_chat_context()
	_update_status_after_resume()
	_sync_input_state()
	_hud.set_status_banner("")
	_hud.set_feedback("Reconnected — match resumed.", false)
	_hud.add_log_line("Reconnected to the match.")
	_refresh_hud(true)
	_refresh_chat()


func _update_status_after_resume() -> void:
	if _paused_for_reconnect or is_reconnecting():
		return
	if _local_ai_takeover:
		return
	_hud.set_status_banner("")


# --- Result / rematch / leave / pause menu -------------------------------------

func _show_terminal_result(title: String, subtitle: String, note: String) -> void:
	var summary: Dictionary = {
		"title": title, "subtitle": subtitle, "winner_text": "",
		"elapsed_text": NetworkMatchViewModel.format_clock(_mirror.get_elapsed() if _mirror != null else 0.0),
		"rows": [],
	}
	_hud.show_result(summary, note)
	_hud.set_rematch_state(true, note)
	_hud.get_rematch_button().text = "Rematch Unavailable"


## Asks the server to ready the local seat for a rematch after a finished match.
func request_rematch_ready() -> bool:
	if _skirmish == null or not _match_over or _terminal_kind != &"" or _local_ai_takeover:
		return false
	if _rematch_ready:
		return false
	var error: Error = _skirmish.request_ready(true)
	if error != OK:
		_hud.set_feedback("Could not ready for a rematch.", true)
		return false
	_rematch_ready = true
	_hud.set_rematch_state(true, "Rematch ready — waiting for other players.")
	_hud.set_feedback("Rematch ready — waiting for other players.", false)
	return true


## Sends the server-authoritative leave request (mid-match = forfeit).
func request_forfeit() -> bool:
	if _client == null or _skirmish == null or _terminal_kind != &"":
		return false
	if not _client.is_connected_phase() and _room_id.is_empty():
		return false
	var error: Error = _client.request_leave_room()
	return error == OK


func _on_result_leave() -> void:
	if _client != null and _client.is_connected_phase():
		_client.request_leave_room()
	leave_to_menu()


func _on_forfeit_requested() -> void:
	if _match_over or not _session_active:
		return
	_hud.close_pause_menu()
	_hud.set_feedback("Forfeit sent.", false)
	request_forfeit()
	leave_to_menu()


## Leaves the room scene for the main menu and closes the transport.
func leave_to_menu() -> void:
	if _navigating:
		return
	_navigating = true
	_input.set_input_enabled(false)
	if _client != null:
		_client.detach_transport_signals()
		_client.disconnect_from_server()
	DedicatedConnectionState.reset()
	NetworkMatchMapCache.dispose()
	left_match.emit()
	if is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			tree.change_scene_to_file(MENU_SCENE_PATH)


func open_pause_menu() -> void:
	if _match_over or not _session_active or _paused_for_reconnect or is_reconnecting():
		return
	_hud.open_pause_menu("The match keeps running on the server while this menu is open.")


func close_pause_menu() -> void:
	_hud.close_pause_menu()


func _unhandled_input(event: InputEvent) -> void:
	if _shutting_down or _hud == null:
		return
	if _reconnect_failed:
		if _is_confirm_press(event) or _is_escape_press(event):
			get_viewport().set_input_as_handled()
			leave_to_menu()
		return
	if _hud.is_result_visible():
		if _is_escape_press(event):
			get_viewport().set_input_as_handled()
			if _terminal_kind != &"":
				leave_to_menu()
			else:
				_on_result_leave()
		elif _is_confirm_press(event):
			get_viewport().set_input_as_handled()
			if _terminal_kind == &"":
				request_rematch_ready()
		return
	if _paused_for_reconnect or is_reconnecting():
		if event is InputEventKey or event is InputEventMouseButton:
			get_viewport().set_input_as_handled()
		return
	if TextFocusGuard.has_text_focus(self):
		return
	if _is_escape_press(event):
		get_viewport().set_input_as_handled()
		if _hud.is_pause_menu_visible():
			close_pause_menu()
		else:
			open_pause_menu()


func _is_escape_press(event: InputEvent) -> bool:
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.is_pressed() and not key_event.is_echo():
			if key_event.keycode == KEY_ESCAPE or key_event.physical_keycode == KEY_ESCAPE:
				return true
	return event.is_action_pressed("ui_cancel")


func _is_confirm_press(event: InputEvent) -> bool:
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo:
			if key_event.keycode == KEY_ENTER or key_event.keycode == KEY_KP_ENTER:
				return true
			if key_event.physical_keycode == KEY_ENTER or key_event.physical_keycode == KEY_KP_ENTER:
				return true
	return event.is_action_pressed("restart_match")


func _on_room_left(reason: StringName) -> void:
	if _shutting_down or _navigating:
		return
	_terminal_kind = &"left"
	_close_session_with_terminal("ROOM LEFT", _departure_text(reason, "You left the room."))


func _on_room_closed(reason: StringName) -> void:
	if _shutting_down or _navigating:
		return
	_terminal_kind = &"closed"
	_close_session_with_terminal("ROOM CLOSED", _departure_text(reason, "The room is no longer available."))
	if reason == &"host_left":
		_hud.add_log_line("The host left the room.")


func _departure_text(reason: StringName, fallback: String) -> String:
	match reason:
		&"host_left":
			return "The host left the room."
		&"kicked":
			return "You were removed from the room."
		&"room_closed":
			return "The room was closed."
		&"room_in_match":
			return "The match started without you."
	return fallback


func _close_session_with_terminal(title: String, subtitle: String) -> void:
	_session_active = false
	_match_over = true
	_rematch_ready = false
	_paused_for_reconnect = false
	_room_state = {}
	if _reconnect_overlay != null:
		_reconnect_overlay.hide_overlay()
	_input.set_input_enabled(false)
	_input.cancel_placement()
	_hud.set_status_banner("")
	_show_terminal_result(title, subtitle, "Press Enter to return to the menu.")
	_refresh_chat()


# --- HUD / input callbacks -----------------------------------------------------

func _on_selection_changed(_selected_ids: Array, _livestock_ids: Array) -> void:
	_refresh_hud(true)


func _on_input_feedback(message: String, is_error: bool) -> void:
	_hud.set_feedback(message, is_error)


func _on_placement_changed(active: bool, building_id: StringName) -> void:
	if not active:
		return
	var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
	var name_text: String = definition.display_name if definition != null else String(building_id)
	var hint: String = "Placing %s — left-click to confirm, right-click/Esc to cancel." % name_text
	if definition != null and definition.blocks_movement and String(building_id).contains("wall"):
		hint = "Wall line: left-click points (max 24), right-click or Enter to send, Esc to cancel."
	_hud.set_feedback(hint, false)


func _on_command_sent(_action: StringName, _request_id: int) -> void:
	pass


func _on_hud_build_requested(building_id: StringName) -> void:
	if not _input.begin_placement(building_id):
		_refresh_hud(true)


func _on_hud_hero_skill_requested(ability_id: StringName, target_position: Vector3) -> void:
	var target: Vector3 = target_position
	if target == Vector3.ZERO:
		for entity_id: int in _input.get_selection():
			var entry: Dictionary = _mirror.get_entity(entity_id)
			if entry.is_empty() or not _mirror.is_own_owner(int(entry.get("owner", 0))):
				continue
			if String(entry.get("def_id", "")).begins_with("hero."):
				target = Vector3(float(entry.get("x", 0.0)), float(entry.get("y", 0.0)), float(entry.get("z", 0.0)))
				break
	_input.issue_hero_skill(ability_id, target)


func _update_drag_overlay() -> void:
	if _input == null or _hud == null:
		return
	var rect: Rect2 = _input.get_drag_rect()
	var visible_now: bool = _input.is_dragging() and (
		rect.size.x >= DRAG_VISIBLE_PX or rect.size.y >= DRAG_VISIBLE_PX
	)
	_hud.set_drag_rect(rect, visible_now)


func _refresh_hud(_force: bool) -> void:
	if _hud == null or _mirror == null or _input == null:
		return
	_selection_summary = NetworkMatchViewModel.build_selection_summary(
		_mirror, _input.get_selection(), _input.get_livestock_selection()
	)
	_hud.refresh(_mirror, _selection_summary, _room_state)


# --- Chat (delegated to NetworkMatchChat) ---------------------------------------

func _build_chat() -> void:
	_chat = NetworkMatchChat.new()
	_chat.setup(self, _bridge, _is_chat_context_available)
	_update_chat_context()


func _is_chat_context_available() -> bool:
	if _client == null or _reconnect_failed or _paused_for_reconnect or is_reconnecting():
		return false
	if _hud == null or _hud.is_result_visible() or _match_over or not _session_active:
		return false
	if _terminal_kind != &"" or _local_ai_takeover:
		return false
	return _bridge.is_connected_client()


func _update_chat_context() -> void:
	if _chat == null:
		return
	var team_id: int = _mirror.get_local_team() if _mirror != null else 0
	var members: int = 0
	if _mirror != null and team_id > 0:
		for player_id: int in _mirror.get_active_player_ids():
			if _mirror.get_team_for_player(player_id) == team_id:
				members += 1
	_chat.set_context(_local_slot, team_id, members >= 2)


func _refresh_chat() -> void:
	if _chat != null:
		_chat.refresh()



# --- Public API (tests / automation / HUD) -------------------------------------

func get_client() -> DedicatedRoomClient:
	return _client


func get_skirmish_client() -> SkirmishRoomClient:
	return _skirmish


func get_bridge() -> DedicatedServerBridge:
	return _bridge


func get_mirror() -> NetworkMatchMirror:
	return _mirror


func get_presenter() -> NetworkMatchPresenter:
	return _presenter


func get_input() -> NetworkMatchInput:
	return _input


func get_hud() -> NetworkMatchHud:
	return _hud


func get_camera_rig() -> RtsCameraController:
	return _camera_rig


func get_map() -> TestValleyMap:
	return _map


func get_chat_panel() -> ChatPanel:
	return _chat.get_panel() if _chat != null else null


func get_reconnect_overlay() -> ReconnectOverlay:
	return _reconnect_overlay


func is_session_active() -> bool:
	return _session_active


func is_match_over() -> bool:
	return _match_over


func has_snapshot() -> bool:
	return _mirror != null and _mirror.has_snapshot()


func is_paused_for_reconnect() -> bool:
	return _paused_for_reconnect


func is_reconnecting() -> bool:
	return _client != null and _client.is_reconnecting()


func is_reconnect_failed() -> bool:
	return _reconnect_failed


func is_local_ai_taken_over() -> bool:
	return _local_ai_takeover


func is_rematch_ready() -> bool:
	return _rematch_ready


func get_local_slot() -> int:
	return _local_slot


func get_room_id() -> String:
	return _room_id


func get_room_state() -> Dictionary:
	return _room_state.duplicate(true)


func get_elapsed() -> float:
	return _mirror.get_elapsed() if _mirror != null else 0.0


func get_selection_summary() -> Dictionary:
	return _selection_summary.duplicate(true)


func is_hero_mounted(player_id: int) -> bool:
	return bool(_hero_mounted.get(player_id, false))


func is_chat_input_available() -> bool:
	return _chat != null and _chat.is_available()


func press_open_chat() -> bool:
	return _chat != null and _chat.press_open()


## Remembers the room context for this scene (seats 1..8). Keeps the ENet peer
## alive across the lobby -> match scene change and carries the reconnect
## token; unlike the legacy 2-seat [method DedicatedConnectionState.remember_room]
## it never clamps the local slot, so skirmish seats 3-8 hand off intact.
static func remember_handoff(room_state: Dictionary, local_slot: int, reconnect_token: String = "") -> void:
	DedicatedConnectionState.remember_room(room_state, local_slot)
	DedicatedConnectionState.local_slot = clampi(local_slot, 0, MatchRoster.MAX_SLOTS)
	DedicatedConnectionState.room_state = room_state.duplicate(true)
	DedicatedConnectionState.room_id = String(room_state.get("room_id", ""))
	DedicatedConnectionState.connected_before_scene_change = true
	if not reconnect_token.is_empty():
		DedicatedConnectionState.remember_token(reconnect_token)
