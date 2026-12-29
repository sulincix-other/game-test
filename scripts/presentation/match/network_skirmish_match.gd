class_name NetworkSkirmishMatch
extends Node3D
## Networked skirmish match scene (2-8 seats) driven by server snapshots.
## Root `DedicatedServer/Bridge` RPCs match the dedicated server; the shared
## `SkirmishHud` child is the same scene as single-player. [DedicatedRoomClient]
## owns transport/reconnect/pause, [SkirmishRoomClient] owns the mirrored
## per-viewer snapshot, [NetworkHudWorld]/[NetworkHudPresenter] project it into
## the HUD. Presentation-only: commands are validated intents, never outcomes.

signal session_ready()
signal result_shown(winner_player_id: int)
signal left_match()

const MENU_SCENE_PATH: String = "res://scenes/menus/main_menu.tscn"
const NO_ROOM_SUBTITLE: String = "No skirmish room context was handed to the network match scene."
const HUD_REFRESH_INTERVAL: float = 0.1
const HUD_POSITION_SYNC_INTERVAL: float = 0.05

@onready var _camera_rig: RtsCameraController = $CameraRig as RtsCameraController
@onready var _world_picker: WorldPicker = $WorldPicker as WorldPicker
@onready var _bridge: DedicatedServerBridge = $Bridge as DedicatedServerBridge
@onready var _hud: SkirmishHud = $SkirmishHud as SkirmishHud

var _map: TestValleyMap = null
var _pending_prebuilt_map: TestValleyMap = null
var _client: DedicatedRoomClient = null
var _skirmish: SkirmishRoomClient = null
var _mirror: NetworkMatchMirror = null
var _presenter: NetworkMatchPresenter = null
var _hud_world: NetworkHudWorld = null
var _hud_presenter: NetworkHudPresenter = null
var _input: NetworkMatchInput = null
var _touch: NetworkMatchTouch = null
var _chat: NetworkMatchChat = null
var _menu: NetworkMatchMenu = null
var _hud_glue: NetworkMatchHudGlue = null
var _flow: NetworkMatchFlow = null
var _audio: NetworkMatchAudioController = null
var _behind_marker_bridge: NetworkBehindBuildingMarkerBridge = null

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
var _local_ai_takeover: bool = false
var _rematch_ready: bool = false
var _first_snapshot_seen: bool = false
var _refresh_accumulator: float = 0.0
var _position_sync_accumulator: float = HUD_POSITION_SYNC_INTERVAL
var _peer_adopted: bool = false
var _map_build_step: int = 0
var _chat_context_signature: String = ""

func _ready() -> void:
	if _camera_rig == null or _world_picker == null or _bridge == null or _hud == null:
		push_error("NetworkSkirmishMatch: required scene nodes (CameraRig, WorldPicker, Bridge, SkirmishHud) are missing.")
		return
	# Keep the network tick + presentation alive while HUD modals (Help/Inspect)
	# pause the scene tree; the world input node is explicitly pausable so no
	# RTS input leaks through a modal.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_initial_map()
	_mirror = NetworkMatchMirror.new()
	_presenter = NetworkMatchPresenter.new()
	_presenter.name = "Presenter"
	add_child(_presenter)
	_hud_world = NetworkHudWorld.new()
	_hud_world.name = "HudWorld"
	add_child(_hud_world)
	_behind_marker_bridge = NetworkBehindBuildingMarkerBridge.new()
	_behind_marker_bridge.name = "BehindMarkerBridge"
	add_child(_behind_marker_bridge)
	_behind_marker_bridge.configure(_hud_world, _camera_rig, _presenter)
	_hud_presenter = NetworkHudPresenter.new()
	_input = NetworkMatchInput.new()
	_input.name = "NetInput"
	_input.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_input)
	_touch = NetworkMatchTouch.new()
	_touch.setup(self, _input, _camera_rig, Callable(self, "_is_touch_world_interactive"))
	_client = DedicatedRoomClient.new()
	_client.configure(_bridge)
	_skirmish = SkirmishRoomClient.new()
	_skirmish.configure(_bridge)
	_chat = NetworkMatchChat.new()
	_chat.setup(_bridge, _is_chat_context_available)
	_menu = NetworkMatchMenu.new()
	_menu.setup(self)
	_hud_glue = NetworkMatchHudGlue.new()
	_hud_glue.setup(self)
	_flow = NetworkMatchFlow.new()
	_flow.setup(self)
	_setup_hud()
	_connect_signals()
	_audio = NetworkMatchAudioController.new()
	_audio.name = NetworkMatchAudioController.NODE_NAME
	add_child(_audio)
	_audio.setup(self)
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

func _setup_hud() -> void:
	_hud.configure(_hud_world)
	_hud.set_local_player_id(1)
	_hud.set_input_controller(_input)
	_hud.set_controls_visible(bool(GameSettings.get_value(&"show_controls_in_match")))
	_hud.set_hud_visible(bool(GameSettings.get_value(&"start_hud_visible")))
	_hud.configure_chat(_chat, 1, 0, "Player")
	_hud.set_map_name("%s | Network Skirmish" % _map_display_name())
	_setup_minimap()

func _setup_minimap() -> void:
	var minimap: SkirmishMinimap = _hud.get_minimap()
	if minimap == null:
		return
	var definition: MapDefinition = _presenter.get_map_definition() if _presenter != null else null
	if definition == null and _map != null:
		definition = _map.definition
	minimap.set_map_definition(definition)
	minimap.set_map_name(_map_display_name())
	minimap.configure(_hud_world, _camera_rig, _input, _input)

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
		_on_map_ready()
	if _mirror != null:
		_mirror.advance_clock(delta)
	if _presenter != null:
		_presenter.advance(delta)
	if _hud_world != null and _mirror != null:
		_position_sync_accumulator += maxf(delta, 0.0)
		if _position_sync_accumulator >= HUD_POSITION_SYNC_INTERVAL:
			_position_sync_accumulator = fmod(_position_sync_accumulator, HUD_POSITION_SYNC_INTERVAL)
			_hud_world.sync_positions(_mirror, _presenter)
	if _behind_marker_bridge != null:
		var markers_hidden: bool = (
			_match_over or (_menu != null and _menu.is_open())
			or (_hud != null and (_hud.is_help_open() or _hud.is_inspect_open()))
		)
		_behind_marker_bridge.tick(delta, markers_hidden)
	if _flow != null:
		_flow.update_reconnect_overlay(delta)
		_flow.update_rematch_flow(delta)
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

func _on_map_ready() -> void:
	LoadingScreen.finish_loading()
	var definition: MapDefinition = _presenter.get_map_definition()
	_hud_world.set_map_definition(definition)
	_setup_minimap()
	_hud.set_map_name(_map_display_name())
	_hud.refresh_territory_hud()
	_refresh_hud(true)


# --- Signal wiring -------------------------------------------------------------

func _connect_signals() -> void:
	_skirmish.snapshot_accepted.connect(_on_snapshot_accepted)
	_skirmish.event_received.connect(_on_event_received)
	_skirmish.feedback_received.connect(_on_feedback_received)
	_skirmish.match_started.connect(_on_match_started)
	_skirmish.match_finished.connect(_flow.on_match_finished)
	_skirmish.local_ai_takeover.connect(_flow.on_local_ai_takeover)
	_skirmish.room_changed.connect(_on_room_changed)
	_skirmish.pause_changed.connect(_flow.on_skirmish_pause_changed)
	_bridge.room_left_received.connect(_on_room_left)
	_bridge.room_closed_received.connect(_on_room_closed)
	_bridge.player_replaced_by_ai_received.connect(_flow.on_player_replaced_by_ai)
	_client.pause_state_changed.connect(_flow.on_pause_state_changed)
	_client.reconnect_state_changed.connect(_flow.on_reconnect_state_changed)
	_client.reconnect_failed.connect(_flow.on_reconnect_failed)
	_client.resumed_from_reconnect.connect(_flow.on_resumed_from_reconnect)
	_input.selection_changed.connect(_hud_glue.on_selection_changed)
	_input.feedback.connect(_hud_glue.on_input_feedback)
	_input.placement_changed.connect(_hud_glue.on_placement_changed)
	_input.command_sent.connect(_hud_glue.on_command_sent)
	_chat.chat_notice.connect(_on_chat_notice)
	# Shared SkirmishHud intents -> validated network command intents.
	_hud.build_button_pressed.connect(_hud_glue.on_build_button_pressed)
	_hud.train_button_pressed.connect(_hud_glue.on_train_button_pressed)
	_hud.drill_button_pressed.connect(_hud_glue.on_drill_button_pressed)
	_hud.specialize_button_pressed.connect(_hud_glue.on_specialize_button_pressed)
	_hud.focus_button_pressed.connect(_hud_glue.on_focus_button_pressed)
	_hud.order_mode_requested.connect(_hud_glue.on_order_mode_requested)
	_hud.formation_selected.connect(_hud_glue.on_formation_selected)
	_hud.order_stop_requested.connect(_hud_glue.on_order_stop_requested)
	_hud.queue_cancel_index_requested.connect(_hud_glue.on_queue_cancel_index_requested)
	_hud.queue_cancel_last_requested.connect(_hud_glue.on_queue_cancel_last_requested)
	_hud.queue_clear_requested.connect(_hud_glue.on_queue_clear_requested)
	_hud.research_requested.connect(_hud_glue.on_research_requested)
	_hud.age_advance_requested.connect(_hud_glue.on_age_advance_requested)
	_hud.upgrade_option_requested.connect(_hud_glue.on_upgrade_option_requested)
	_hud.cancel_construction_requested.connect(_hud_glue.on_cancel_construction_requested)
	_hud.cancel_production_requested.connect(_hud_glue.on_cancel_production_requested)
	_hud.cancel_research_requested.connect(_hud_glue.on_cancel_research_requested)
	_hud.cancel_upgrade_requested.connect(_hud_glue.on_cancel_upgrade_requested)
	_hud.repair_requested.connect(_hud_glue.on_repair_requested)
	_hud.hero_skill_requested.connect(_hud_glue.on_hero_skill_requested)
	_hud.hero_recall_requested.connect(_hud_glue.on_hero_recall_requested)
	_hud.garrison_alarm_requested.connect(_hud_glue.on_garrison_alarm_requested)
	_hud.menu_requested.connect(open_pause_menu)
	_hud.result_rematch_requested.connect(request_rematch_ready)
	_hud.result_menu_requested.connect(_on_result_leave)
	_hud.combat_log_toggled.connect(_on_hud_secondary_panel_toggled)
	_hud.research_panel_toggled.connect(_on_hud_secondary_panel_toggled)
	_hud.help_toggled.connect(_hud_glue.on_hud_modal_toggled)
	_hud.inspect_toggled.connect(_hud_glue.on_hud_modal_toggled)


# --- Connection & room handoff -------------------------------------------------

## Restores the handed-off session. The persistent peer is adopted when still
## connected; otherwise (fake bridge in tests) the room context alone boots the
## mirror. Seats 1..8 come from [DedicatedConnectionState] directly.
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
	LoadingScreen.finish_loading()
	_session_active = false
	_match_over = true
	_terminal_kind = &"no_room"
	_input.set_input_enabled(false)
	_hud.set_map_name("Network Skirmish")
	if _flow != null:
		_flow.show_terminal_result(NO_ROOM_SUBTITLE, &"disconnect")


## Boots (or reboots, for a rematch) the local presentation for one match.
func _enter_session(room_state: Dictionary, slot: int) -> void:
	_entering_session = true
	_session_active = false
	_match_over = false
	_rematch_ready = false
	_partial_reset_session()
	_local_slot = clampi(slot, 1, MatchRoster.MAX_SLOTS)
	if _behind_marker_bridge != null:
		_behind_marker_bridge.begin_session(_local_slot)
	_room_state = room_state.duplicate(true)
	_room_id = String(_room_state.get("room_id", DedicatedConnectionState.room_id))
	_terminal_kind = &""
	_first_snapshot_seen = false
	_chat_context_signature = ""
	_hud_glue.reset()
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
	_hud_world.configure(_mirror, _skirmish, _room_state, _local_slot)
	_hud_world.set_map_definition(_presenter.get_map_definition())
	_hud_world.set_match_state(true, false)
	_hud_world.set_match_result({})
	_hud_world.set_move_callback(Callable(_hud_glue, "on_minimap_move_requested"))
	_hud.set_local_player_id(_local_slot)
	_hud.set_input_controller(_input)
	_hud.configure(_hud_world)
	_setup_minimap()
	_world_picker.set_camera(_camera_rig.get_camera())
	_input.configure(
		_world_picker, _camera_rig.get_camera(), _camera_rig, _map, _mirror, _presenter, _skirmish
	)
	_input.clear_selection()
	_input.set_input_enabled(false)
	_hud_presenter.configure(_hud, _hud_world, _mirror, _input, _local_slot)
	_hud_presenter.reset_session(_local_slot)
	_hud.hide_result()
	close_pause_menu()
	_hud.set_input_blocked(false)
	_hud.show_feedback("", false)
	_hud.set_map_name(_hud_title_text())
	if _flow != null:
		_flow.reset()
	_update_chat_context()
	# Seed both mirrors with the handed-off match context. Prefer the public
	# restore APIs; fall back to the bridge match_started signal (guarded by
	# _entering_session) for older clients / partial contexts.
	var restored_skirmish: bool = false
	if _skirmish.has_method("restore_match_context"):
		restored_skirmish = bool(_skirmish.call("restore_match_context", _room_state, _local_slot))
	if _client.has_method("restore_room_context"):
		_client.restore_room_context(_room_state, _local_slot)
	var client_ok: bool = _client.get_local_slot() == _local_slot \
		and _client.get_phase() == DedicatedRoomClient.Phase.IN_MATCH
	if not restored_skirmish or not client_ok or not _skirmish.is_in_match():
		_bridge.match_started_received.emit(_local_slot, _room_state.duplicate(true))
	_entering_session = false
	_session_active = true
	_chat.clear()
	_chat.request_history()
	_sync_input_state()
	_refresh_hud(true)
	if _map_build_step == 0:
		LoadingScreen.finish_loading()
	_hud.show_feedback("Connected — waiting for the first snapshot.", false)
	_hud_presenter.add_combat_entry("Joined seat %d as %s." % [
		_local_slot, NetworkMatchViewModel.team_label(_hud_world.get_local_team()),
	], &"event")
	session_ready.emit()

func _partial_reset_session() -> void:
	_paused_for_reconnect = false
	_reconnect_failed = false
	_local_ai_takeover = false
	_rematch_ready = false

func _map_display_name() -> String:
	var definition: MapDefinition = _presenter.get_map_definition() if _presenter != null else null
	if definition == null and _map != null:
		definition = _map.definition
	if definition != null and not definition.display_name.strip_edges().is_empty():
		return definition.display_name.strip_edges()
	return "Test Valley"

func _hud_title_text() -> String:
	return "%s | %s" % [_map_display_name(), _map_subtitle_text()]

func _map_subtitle_text() -> String:
	var roster: MatchRoster = _mirror.get_roster() if _mirror != null else null
	var size_id: StringName = roster.size_id if roster != null else &"duel"
	var seed_value: int = roster.seed if roster != null else 0
	var room_name: String = String(_room_state.get("name", "")).strip_edges()
	if room_name.is_empty():
		room_name = _room_id
	return "%s · seed %d · %s · Seat %d (%s)" % [
		String(size_id).capitalize(), seed_value, room_name, _local_slot,
		NetworkMatchViewModel.team_label(_hud_world.get_local_team()),
	]

func _update_chat_context() -> void:
	if _chat == null or _hud_world == null or _local_slot <= 0:
		return
	var team_id: int = _hud_world.get_local_team()
	var members: int = 0
	for player_id: int in _hud_world.get_active_player_ids():
		if _hud_world.get_player_team(player_id) == team_id:
			members += 1
	var has_team: bool = members >= 2
	_chat.set_context(_local_slot, team_id, has_team)
	var player_name: String = _hud_world.get_live_player_name(_local_slot)
	var signature: String = "%d|%d|%s|%s" % [_local_slot, team_id, str(has_team), player_name]
	if signature != _chat_context_signature:
		_chat_context_signature = signature
		_hud.configure_chat(_chat, _local_slot, team_id, player_name)

func _is_chat_context_available() -> bool:
	if _client == null or _reconnect_failed or _paused_for_reconnect or is_reconnecting():
		return false
	if _match_over or not _session_active or _terminal_kind != &"" or _local_ai_takeover:
		return false
	return _bridge.is_connected_client()

func _sync_input_state() -> void:
	var enabled: bool = (
		_session_active and not _match_over and not _paused_for_reconnect
		and not _reconnect_failed and not _local_ai_takeover and (_menu == null or not _menu.is_open())
		and _skirmish.is_in_match() and not _skirmish.is_paused()
		and not is_reconnecting()
	)
	_input.set_input_enabled(enabled)
	if not enabled and _touch != null: _touch.cancel_gesture()
	if _chat != null: _chat.notify_changed()


# --- Server mirror handlers ----------------------------------------------------

func _on_match_started(room_state: Dictionary, local_slot: int) -> void:
	if _entering_session or _shutting_down:
		return
	# A new match started while this scene is already active (rematch ready-up).
	_enter_session(room_state, local_slot)

func _on_room_changed(room_state: Dictionary) -> void:
	if _shutting_down or room_state.is_empty():
		return
	_room_state = room_state.duplicate(true)
	_room_id = String(_room_state.get("room_id", _room_id))
	if _hud_world != null and _local_slot > 0:
		_hud_world.refresh_room_state(_room_state, _local_slot)
		_update_chat_context()
	if _session_active:
		_refresh_hud(true)

func _on_snapshot_accepted(snapshot: Dictionary) -> void:
	if _shutting_down or _entering_session or not _session_active or _match_over or _reconnect_failed:
		return
	_mirror.apply_snapshot(snapshot)
	if _mirror.get_seq() != int(snapshot.get("seq", 0)):
		return
	if _mirror.get_viewer_slot() > 0 and _mirror.get_viewer_slot() != _local_slot:
		return
	_presenter.sync_from_mirror()
	_hud_world.sync_from_mirror()
	_position_sync_accumulator = HUD_POSITION_SYNC_INTERVAL
	_input.prune_selection()
	_hud_world.set_selected_entity_ids(_input.get_selection(), _input.get_livestock_selection())
	if not _first_snapshot_seen:
		_first_snapshot_seen = true
		_hud.show_feedback("Match live.", false)
		_hud.set_map_name(_hud_title_text())
		_hud_presenter.add_combat_entry("Match live — rendering %d visible entities." % _mirror.get_entity_count(), &"event")
	_sync_input_state()
	_refresh_hud(true)

func _on_event_received(event: Dictionary) -> void:
	if _shutting_down or (not _session_active and not _match_over):
		return
	if StringName(str(event.get("type", &""))) == &"under_attack_alert":
		_handle_under_attack_alert(event)
	_hud_world.note_event(event)
	_hud_presenter.note_event(event)
	var line: String = NetworkMatchViewModel.humanize_event(event, _mirror)
	if not line.is_empty():
		_hud_presenter.add_combat_entry(line, _event_category(event))
	_refresh_hud(true)

func _handle_under_attack_alert(event: Dictionary) -> void:
	if int(event.get("owner", 0)) != _local_slot or _match_over or _hud == null:
		return
	var entity_id: int = int(event.get("entity_id", 0))
	var entity_name: String = ""
	var wrapper: NetworkHudEntity = _hud_world.get_entity_by_id(entity_id) if _hud_world != null else null
	if wrapper != null and wrapper.is_alive():
		entity_name = wrapper.get_display_name()
	else:
		var def_id: StringName = StringName(str(event.get("def_id", &"")))
		var building_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(def_id)
		if building_def != null:
			entity_name = building_def.display_name
		else:
			var unit_def: UnitDefinition = SkirmishContentRegistry.get_unit_definition(def_id)
			if unit_def != null:
				entity_name = unit_def.display_name
			else:
				var hero_def: HeroDefinition = NationHeroCatalog.get_hero_definition(def_id)
				if hero_def != null:
					entity_name = hero_def.display_name
	var position := Vector3(
		float(event.get("x", 0.0)), float(event.get("y", 0.0)), float(event.get("z", 0.0))
	)
	var severity: StringName = StringName(str(event.get("severity", &"unit")))
	_hud.show_under_attack_alert(position, severity, entity_name)
	var minimap: SkirmishMinimap = _hud.get_minimap()
	if minimap != null:
		var color: Color = (
			SkirmishMinimap.COLOR_PING_BUILDING if severity == &"building"
			else SkirmishMinimap.COLOR_PING_UNIT
		)
		minimap.add_ping(position, color, SkirmishMinimap.PING_DEFAULT_DURATION, severity)

func _event_category(event: Dictionary) -> StringName:
	var event_type: StringName = event.get("type", &"") as StringName
	if event_type == &"hero_skill_used":
		return &"ability"
	if event_type == &"hero_spawned" or event_type == &"hero_died" or event_type == &"hero_mount_changed" \
			or event_type == &"hero_leveled_up" or event_type == &"relic_picked_up" or event_type == &"relic_dropped":
		return &"hero"
	if event_type == &"unit_trained" or event_type == &"unit_converted" or event_type == &"entity_removed":
		return &"army"
	if event_type == &"site_captured" or event_type == &"age_advanced" or event_type == &"research_completed":
		return &"world"
	return &"event"

func _on_feedback_received(message: String, is_error: bool) -> void:
	if _shutting_down:
		return
	_hud.show_feedback(message, is_error)
	if is_error and not message.strip_edges().is_empty() and message != _hud_glue._last_logged_feedback:
		_hud_glue._last_logged_feedback = message
		_hud_presenter.add_combat_entry(message, &"general")

func _on_chat_notice(message: String) -> void:
	if _hud != null and not message.strip_edges().is_empty():
		_hud.show_feedback(message, true)


# --- Result / rematch / leave / pause menu -------------------------------------

## Asks the server to ready the local seat for a rematch after a finished match.
func request_rematch_ready() -> bool:
	if _skirmish == null or not _match_over or _terminal_kind != &"" or _local_ai_takeover:
		return false
	if _rematch_ready:
		return false
	var error: Error = _skirmish.request_ready(true)
	if error != OK:
		_hud.show_feedback("Could not ready for a rematch.", true)
		return false
	_rematch_ready = true
	_sync_input_state()
	_flow.configure_result_buttons(false)
	_hud.show_feedback("Rematch ready — waiting for other players.", false)
	return true


## Sends the server-authoritative leave request (mid-match = forfeit).
func request_forfeit() -> bool:
	if _client == null or _skirmish == null or _terminal_kind != &"":
		return false
	if not _client.is_connected_phase() and _room_id.is_empty():
		return false
	return _client.request_leave_room() == OK


## True while the pause menu's Surrender (forfeit) action is meaningful.
func can_surrender() -> bool:
	return (
		_session_active and not _match_over and not _local_ai_takeover
		and _client != null and _client.is_connected_phase()
	)

func on_menu_surrender_requested() -> void:
	if not _session_active or _match_over:
		return
	if not request_forfeit():
		leave_to_menu()
		return
	_hud.show_feedback("Forfeit sent.", false)

func on_menu_leave_requested() -> void:
	_on_result_leave()

func _on_result_leave() -> void:
	if _client != null and _client.is_connected_phase():
		_client.request_leave_room()
	leave_to_menu()


## Leaves the room scene for the main menu and closes the transport.
func leave_to_menu() -> void:
	if _navigating:
		return
	_navigating = true
	close_pause_menu()
	_input.set_input_enabled(false)
	if _client != null:
		_client.detach_transport_signals()
		_client.disconnect_from_server()
	DedicatedConnectionState.reset()
	NetworkMatchMapCache.dispose()
	left_match.emit()
	LoadingScreen.finish_loading()
	if is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			tree.change_scene_to_file(MENU_SCENE_PATH)

func open_pause_menu() -> void:
	if _menu != null:
		_menu.open_pause_menu()


func close_pause_menu() -> void:
	if _menu != null:
		_menu.force_close()


func open_settings(tab: StringName = &"game") -> void:
	if _menu != null:
		_menu.open_settings(tab)


func is_pause_menu_open() -> bool:
	return _menu != null and _menu.is_pause_open()


func is_settings_open() -> bool:
	return _menu != null and _menu.is_settings_open()


## Called by [NetworkMatchMenu] when the pause/settings layer opens or closes.
func notify_menu_state_changed(open: bool) -> void:
	_hud.set_input_blocked(open)
	if open:
		_input.set_input_enabled(false)
		if _touch != null: _touch.cancel_gesture()
		if _input.is_placing(): _input.cancel_placement()
		_sync_input_state()
	else:
		_sync_input_state()
		_refresh_hud(true)


func get_map_subtitle() -> String:
	return _map_subtitle_text()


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
			if _terminal_kind != &"" or _local_ai_takeover:
				leave_to_menu()
			else:
				_on_result_leave()
		elif _is_confirm_press(event):
			get_viewport().set_input_as_handled()
			if _terminal_kind == &"" and not _local_ai_takeover:
				request_rematch_ready()
		return
	if _paused_for_reconnect or is_reconnecting():
		if event is InputEventKey or event is InputEventMouseButton:
			get_viewport().set_input_as_handled()
		return
	if TextFocusGuard.has_text_focus(self):
		return
	if event.is_action_pressed("toggle_hud"):
		get_viewport().set_input_as_handled()
		_hud.toggle_hud()
		return
	if _is_escape_press(event):
		get_viewport().set_input_as_handled()
		if is_settings_open() and _menu != null:
			_menu.get_settings_overlay().close()
		elif _menu != null and _menu.is_surrender_confirm_open():
			_menu.close_surrender_confirm()
		elif is_pause_menu_open():
			close_pause_menu()
		elif _hud.close_secondary_panel():
			pass
		else:
			open_pause_menu()
		return
	if not _match_over and event.is_action_pressed("focus_selection"):
		if _input.focus_selection():
			get_viewport().set_input_as_handled()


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
	_close_session_with_terminal(_departure_text(reason, "You left the room."), &"resign")


func _on_room_closed(reason: StringName) -> void:
	if _shutting_down or _navigating:
		return
	_terminal_kind = &"closed"
	_close_session_with_terminal(_departure_text(reason, "The room is no longer available."), &"disconnect")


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


func _close_session_with_terminal(detail: String, reason: StringName) -> void:
	_session_active = false
	_match_over = true
	_rematch_ready = false
	_paused_for_reconnect = false
	_room_state = {}
	close_pause_menu()
	if _flow != null:
		_flow.reset()
	_input.set_input_enabled(false)
	_input.cancel_placement()
	_hud_world.set_match_state(false, true)
	if _behind_marker_bridge != null:
		_behind_marker_bridge.hide_and_clear()
	if _flow != null:
		_flow.show_terminal_result(detail, reason)
	_sync_input_state()


# --- HUD / input helpers -------------------------------------------------------

## Shared HUD callbacks that only re-project state (log/research panels).
func _on_hud_secondary_panel_toggled(_open: bool) -> void:
	_refresh_hud(true)


func is_entering_session() -> bool:
	return _entering_session


## Re-projects mirror/wrapper state into the shared HUD (HUD glue/tests).
func refresh_ui(force_train_panel: bool = true) -> void:
	_refresh_hud(force_train_panel)


func sync_input_state_public() -> void:
	_sync_input_state()


func _refresh_hud(force_train_panel: bool = false) -> void:
	if _hud == null or _mirror == null or _hud_world == null or _hud_presenter == null:
		return
	if not _session_active and not _match_over:
		return
	_hud_presenter.refresh_all(force_train_panel)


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


## Touch-first RTS gesture layer (long-press/two-finger command, pinch, pan).
func get_touch_controls() -> SkirmishTouchControls:
	return _touch.get_controls() if _touch != null else null


## Extra gate for world touch gestures: match-over/reconnect/AI states, pause/settings menu and Help/Inspect modals.
func _is_touch_world_interactive() -> bool:
	if _match_over or _terminal_kind != &"" or _paused_for_reconnect or _reconnect_failed or _local_ai_takeover:
		return false
	if _menu != null and _menu.is_open():
		return false
	if _hud != null and _hud.is_help_open():
		return false
	return not (is_inside_tree() and get_tree().paused)


func get_hud() -> SkirmishHud:
	return _hud


func get_hud_world() -> NetworkHudWorld:
	return _hud_world


func get_behind_building_marker_layer() -> BehindBuildingMarkerLayer:
	return _behind_marker_bridge.get_layer() if _behind_marker_bridge != null else null


func get_relic_visual_layer() -> RelicPickupVisualLayer:
	return _hud_world.get_relic_visual_layer() if _hud_world != null else null


func get_hud_presenter() -> NetworkHudPresenter:
	return _hud_presenter


func get_chat_backend() -> NetworkMatchChat:
	return _chat


func get_pause_menu() -> PauseMenu:
	return _menu.get_pause_menu() if _menu != null else null


func get_settings_overlay() -> SettingsOverlay:
	return _menu.get_settings_overlay() if _menu != null else null


func get_hud_glue() -> NetworkMatchHudGlue:
	return _hud_glue


func get_camera_rig() -> RtsCameraController:
	return _camera_rig


func get_map() -> TestValleyMap:
	return _map


func get_reconnect_overlay() -> ReconnectOverlay:
	return _flow.get_overlay() if _flow != null else null


func get_flow() -> NetworkMatchFlow:
	return _flow


func get_audio_controller() -> NetworkMatchAudioController:
	return _audio


func is_shutting_down() -> bool:
	return _shutting_down


func is_result_visible() -> bool:
	return _hud != null and _hud.is_result_visible()


func update_chat_context_public() -> void:
	_update_chat_context()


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


func is_hero_mounted(player_id: int) -> bool:
	return _hud_world.is_hero_mounted(player_id) if _hud_world != null else false


func is_chat_input_available() -> bool:
	return _is_chat_context_available() and _hud != null and _hud.is_chat_input_editable()


func press_open_chat() -> bool:
	if _hud == null or not _is_chat_context_available():
		return false
	return _hud.focus_chat_input()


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
