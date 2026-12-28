extends "res://tests/framework/test_case.gd"
## Network match audio parity: NetworkSkirmishMatch hosts an
## AudioCueService through NetworkMatchAudioController, maps mirrored server
## events to the same cue/music/ambience rules as the local match, routes
## positional cues, ducks on pause, resolves results once and releases every
## audio player when the scene is freed.

class FakeBridge extends DedicatedServerBridge:
	var connected: bool = true
	var commands: Array[Dictionary] = []
	var acks: Array = []
	var resyncs: Array = []
	var ready_requests: Array = []
	var leave_requests: int = 0
	var chat_requests: Array = []
	var chat_history_requests: int = 0
	var server_side: bool = false

	func is_connected_client() -> bool:
		return connected

	func is_server_side() -> bool:
		return server_side

	func request_skirmish_command(request: Dictionary) -> Error:
		commands.append(request.duplicate(true))
		return OK

	func request_skirmish_ack(room_id: String, seq: int) -> Error:
		acks.append([room_id, seq])
		return OK

	func request_skirmish_resync(room_id: String) -> Error:
		resyncs.append(room_id)
		return OK

	func request_set_ready(ready: bool) -> Error:
		ready_requests.append(ready)
		return OK

	func request_leave_room() -> Error:
		leave_requests += 1
		return OK

	func request_chat(channel: StringName, text: String) -> Error:
		chat_requests.append([channel, text])
		return OK

	func request_chat_history() -> Error:
		chat_history_requests += 1
		return OK


const ROOM_ID: String = "audio-room"
const SEED: int = 4242


func before_each() -> void:
	SkirmishLobby.pending_launch = {}
	DedicatedConnectionState.reset()
	NetworkMatchMapCache.dispose()
	if get_scene_tree() != null:
		get_scene_tree().paused = false


func after_each() -> void:
	get_scene_tree().paused = false
	SkirmishLobby.pending_launch = {}
	DedicatedConnectionState.reset()
	NetworkMatchMapCache.dispose()
	GameSettings.set_value(&"master_volume", 100)
	GameSettings.set_value(&"music_volume", 100)
	GameSettings.set_value(&"sfx_volume", 100)
	GameSettings.apply_to_engine()
	AudioSettingsApplier.reset_buses()
	AudioCueService.clear_stream_cache()
	MusicDirector.clear_stream_cache()
	AmbienceDirector.clear_stream_cache()
	ProceduralAudioSynth.clear_tables()
	EventBus.reset()


func _room_state() -> Dictionary:
	var roster: MatchRoster = MatchRoster.create_lobby(1001, "Alpha", &"four")
	roster.set_seed(SEED)
	roster.set_player_kind(2, MatchRoster.KIND_HUMAN, 2002, "Beta")
	roster.set_player_kind(3, MatchRoster.KIND_AI)
	roster.set_player_kind(4, MatchRoster.KIND_CLOSED)
	roster.apply_team_mode(&"two_teams")
	roster.set_slot_team(1, 1)
	roster.set_slot_team(2, 2)
	roster.set_slot_team(3, 2)
	roster.resolve_names(SEED)
	return {
		"room_id": ROOM_ID, "name": "Audio Arena", "state": &"in_match",
		"max_players": 4, "mode": &"skirmish",
		"roster": roster.to_dict(),
		"match_options": {
			"fog_of_war_enabled": false, "heroes_enabled": true, "territory_enabled": true,
			"starting_age_id": "age.outpost", "score_target": 600, "match_time_limit_seconds": 900,
		},
		"players": [
			{"slot": 1, "name": "Alpha", "is_ai": false, "connected": true},
			{"slot": 2, "name": "Beta", "is_ai": false, "connected": true},
			{"slot": 3, "name": "AI 3", "is_ai": true, "connected": true},
		],
	}


func _mount_match(room_state: Dictionary, local_slot: int) -> Dictionary:
	NetworkSkirmishMatch.remember_handoff(room_state, local_slot, "")
	var packed: PackedScene = load("res://scenes/match/network_skirmish_match.tscn") as PackedScene
	var match_node: NetworkSkirmishMatch = packed.instantiate() as NetworkSkirmishMatch
	var old_bridge: Node = match_node.get_node("Bridge")
	match_node.remove_child(old_bridge)
	old_bridge.free()
	var fake := FakeBridge.new()
	fake.name = "Bridge"
	match_node.add_child(fake)
	add_root_node(match_node)
	await wait_physics_frames(4)
	return {"match": match_node, "bridge": fake}


func _players() -> Dictionary:
	return {
		1: {"wood": 185, "stone": 100, "gold": 80, "food": 65, "age": &"age.outpost", "score": 65, "eliminated": false,
			"pop_used": 4, "pop_cap": 20, "age_advancing": false, "age_progress": 0.0, "age_remaining": 0.0,
			"research_id": &"", "research_progress": 0.0, "research_remaining": 0.0},
		2: {"wood": 150, "stone": 80, "gold": 40, "food": 90, "age": &"age.outpost", "score": 40, "eliminated": false,
			"pop_used": 3, "pop_cap": 10, "age_advancing": false, "age_progress": 0.0, "age_remaining": 0.0,
			"research_id": &"", "research_progress": 0.0, "research_remaining": 0.0},
	}


func _ent(id: int, kind: StringName, owner: int, def_id: StringName, x: float, z: float) -> Dictionary:
	return {
		"id": id, "kind": kind, "owner": owner, "def_id": def_id, "x": x, "y": 0.0, "z": z,
		"health": 500.0, "max_health": 500.0, "state": &"idle", "construction": 1.0,
	}


func _standard_entities() -> Array:
	return [
		_ent(10, &"building", 1, &"building.town_center", 0.0, 0.0),
		_ent(11, &"unit", 1, &"unit.worker", 2.0, 2.0),
		_ent(12, &"unit", 1, &"hero.aurelith_dawnmarshal", 1.0, 3.0),
		_ent(13, &"unit", 2, &"unit.worker", 20.0, 20.0),
		_ent(22, &"building", 1, &"building.watchtower", 5.0, 1.0),
	]


func _compact(seq: int, elapsed: float, entities: Array) -> Dictionary:
	return {
		"kind": "skirmish", "seq": seq, "tick": seq * 2, "elapsed": elapsed,
		"players": _players(), "entities": entities, "resources": [],
		"sites": [{"site_id": "site.crossroads", "x": 2.0, "z": 2.0, "owner_team": 0, "capturing_team": 1, "progress": 0.4, "contested": false}],
		"winner_player_id": 0, "winner_team_id": 0, "you_slot": 0,
	}


func _emit_events(bridge: FakeBridge, events: Array) -> void:
	bridge.skirmish_events_received.emit(events)


func _has_spatial_history(service: AudioCueService) -> bool:
	for entry: Dictionary in service.get_history():
		if bool(entry.get("spatial", false)):
			return true
	return false


func _count_players(node: Node) -> int:
	if not is_instance_valid(node):
		return 0
	var count: int = 0
	for child: Node in node.get_children():
		if child is AudioStreamPlayer or child is AudioStreamPlayer3D:
			count += 1
		count += _count_players(child)
	return count


func test_network_match_hosts_audio_and_plays_event_cues() -> void:
	var mounted: Dictionary = await _mount_match(_room_state(), 1)
	var match_node: NetworkSkirmishMatch = mounted["match"] as NetworkSkirmishMatch
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	var controller: NetworkMatchAudioController = match_node.get_audio_controller()
	assert_not_null(controller, "network match creates the audio controller")
	if controller == null:
		return
	var service: AudioCueService = controller.get_audio_service()
	assert_not_null(service)
	var music: MusicDirector = service.get_music_director()
	var ambience: AmbienceDirector = service.get_ambience_director()
	assert_true(service.has_directors())
	assert_eq(service.get_local_player_id(), 1, "audio follows the local seat")
	assert_eq(music.get_mode(), MusicDirector.Mode.MATCH, "network match starts match music")
	assert_true(ambience.is_active(), "network match starts ambience")
	assert_true(service.is_auto_processing(), "unpaused network match advances audio")
	assert_true(ambience.get_target(AmbienceDirector.BED_WIND) > 0.9, "wind ambience on")
	var camera: Camera3D = match_node.get_camera_rig().get_camera()
	camera.make_current()
	var listener := Node3D.new()
	listener.name = "TestListener"
	listener.position = Vector3(0.0, 12.0, 18.0)
	match_node.add_child(listener)
	service.get_positional_pool().set_listener(listener)
	assert_true(service.get_positional_pool().is_listener_available(), "network match has an active spatial listener")
	var skirmish: SkirmishRoomClient = match_node.get_skirmish_client()
	skirmish.snapshot_accepted.emit(_compact(1, 4.0, _standard_entities()))
	await wait_physics_frames(1)
	service.advance(AudioCueService.STATE_POLL_INTERVAL + 0.05)
	assert_greater(service.get_campfire_level(), 0.0, "own mirrored buildings raise the campfire bed target")
	assert_almost_eq(ambience.get_target(AmbienceDirector.BED_FIRE), service.get_campfire_level(), 0.001)
	# Selection + command acknowledgement cues from the network input.
	var input: NetworkMatchInput = match_node.get_input()
	input.select_ids([11])
	assert_eq(service.get_played_count(AudioCueService.CUE_UNIT_SELECTED), 1, "network selection plays the selection cue")
	input.select_ids([12])
	assert_eq(service.get_played_count(AudioCueService.CUE_UNIT_SELECTED), 1, "rapid selection is rate-limited")
	input.command_sent.emit(&"move", 1)
	assert_eq(service.get_played_count(AudioCueService.CUE_ORDER_ACK), 1, "network command plays the order ack cue")
	# Server event batches map onto the same cues with local-owner filtering.
	_emit_events(bridge, [
		{"seq": 1, "tick": 2, "type": &"building_placed", "entity_id": 30, "owner": 1, "def_id": &"building.barracks", "x": 4.0, "y": 0.0, "z": 4.0},
		{"seq": 2, "tick": 3, "type": &"building_placed", "entity_id": 31, "owner": 2, "def_id": &"building.barracks", "x": 18.0, "y": 0.0, "z": 18.0},
		{"seq": 3, "tick": 4, "type": &"building_completed", "entity_id": 22, "owner": 1, "def_id": &"building.watchtower"},
		{"seq": 4, "tick": 5, "type": &"unit_trained", "entity_id": 11, "owner": 1, "def_id": &"unit.worker"},
		{"seq": 5, "tick": 6, "type": &"unit_trained", "entity_id": 13, "owner": 2, "def_id": &"unit.worker"},
	])
	await wait_physics_frames(1)
	assert_eq(service.get_played_count(AudioCueService.CUE_BUILDING_PLACED), 1, "only own building_placed cue")
	assert_eq(service.get_played_count(AudioCueService.CUE_BUILDING_COMPLETED), 1, "own building completion cue")
	assert_eq(service.get_played_count(AudioCueService.CUE_UNIT_TRAINED), 1, "own unit trained cue")
	service.advance(0.2)
	_emit_events(bridge, [
		{"seq": 6, "tick": 7, "type": &"research_started", "owner": 1, "tech_id": &"tech.masonry"},
		{"seq": 7, "tick": 8, "type": &"research_completed", "owner": 1, "tech_id": &"tech.masonry"},
		{"seq": 8, "tick": 9, "type": &"age_advance_started", "owner": 1, "target_age_id": &"age.fortress"},
		{"seq": 9, "tick": 10, "type": &"age_advanced", "owner": 1, "previous_age_id": &"age.outpost", "new_age_id": &"age.fortress"},
		{"seq": 10, "tick": 11, "type": &"hero_skill_used", "owner": 1, "ability_id": &"ability.warhorse"},
		{"seq": 11, "tick": 12, "type": &"hero_mount_changed", "owner": 1, "mounted": true},
		{"seq": 12, "tick": 13, "type": &"wall_breached", "entity_id": 22, "owner": 1},
		{"seq": 13, "tick": 14, "type": &"hero_spawned", "entity_id": 40, "owner": 1, "hero_id": &"hero.aurelith_dawnmarshal"},
		{"seq": 14, "tick": 15, "type": &"site_captured", "site_id": &"site.crossroads", "owner_team": 1, "capturing_team": 1},
	])
	await wait_physics_frames(1)
	assert_eq(service.get_played_count(AudioCueService.CUE_RESEARCH_STARTED), 1)
	assert_eq(service.get_played_count(AudioCueService.CUE_RESEARCH_COMPLETED), 1)
	assert_eq(service.get_played_count(AudioCueService.CUE_AGE_STARTED), 1)
	assert_eq(service.get_played_count(AudioCueService.CUE_AGE_ADVANCED), 1)
	assert_eq(service.get_played_count(AudioCueService.CUE_HERO_SKILL), 1)
	assert_eq(service.get_played_count(AudioCueService.CUE_HERO_MOUNT), 1)
	assert_eq(service.get_played_count(AudioCueService.CUE_WALL_BREACHED), 1)
	assert_eq(service.get_played_count(AudioCueService.CUE_HERO_RECALL), 1)
	assert_eq(service.get_played_count(AudioCueService.CUE_SITE_CAPTURED), 1)
	assert_true(_has_spatial_history(service), "screen-space events use positional voices when positions are mirrored")
	# Feedback errors throttle to a single deny cue.
	bridge.feedback_received.emit("Not enough wood.", true)
	bridge.feedback_received.emit("Not enough stone.", true)
	await wait_physics_frames(1)
	assert_eq(service.get_played_count(AudioCueService.CUE_UI_DENY), 1, "network feedback error plays one deny cue")
	service.advance(AudioCueService.DENY_COOLDOWN + 0.02)
	bridge.feedback_received.emit("Invalid placement.", true)
	await wait_physics_frames(1)
	assert_eq(service.get_played_count(AudioCueService.CUE_UI_DENY), 2)
	# Combat topics drive the combat music layer exactly like the local match.
	service.advance(MusicDirector.COMBAT_FADE_IN_SECONDS + 0.2)
	assert_greater(music.get_combat_mix(), 0.8, "network combat events crossfade the combat layer in")
	# Building vs unit removal: tracked building -> destruction cue, unit -> death cue.
	_emit_events(bridge, [
		{"seq": 15, "tick": 16, "type": &"entity_removed", "entity_id": 22},
		{"seq": 16, "tick": 17, "type": &"entity_removed", "entity_id": 11},
	])
	await wait_physics_frames(1)
	assert_eq(service.get_played_count(AudioCueService.CUE_BUILDING_DESTROYED), 1, "building removal plays destruction cue")
	assert_eq(service.get_played_count(AudioCueService.CUE_UNIT_DIED), 1, "unit removal plays death cue")
	match_node.queue_free()
	await wait_physics_frames(2)


func test_network_pause_duck_result_sting_and_cleanup() -> void:
	var players_before: int = _count_players(get_scene_tree().root)
	var mounted: Dictionary = await _mount_match(_room_state(), 1)
	var match_node: NetworkSkirmishMatch = mounted["match"] as NetworkSkirmishMatch
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	var controller: NetworkMatchAudioController = match_node.get_audio_controller()
	var service: AudioCueService = controller.get_audio_service() if controller != null else null
	assert_not_null(service)
	if service == null:
		return
	var music: MusicDirector = service.get_music_director()
	var ambience: AmbienceDirector = service.get_ambience_director()
	match_node.get_skirmish_client().snapshot_accepted.emit(_compact(1, 3.0, _standard_entities()))
	await wait_physics_frames(1)
	match_node.open_pause_menu()
	await wait_physics_frames(2)
	assert_true(controller.is_ducked(), "pause menu ducks network audio")
	assert_false(service.is_auto_processing(), "network audio freezes while paused")
	assert_true(music.is_paused() and ambience.is_paused())
	assert_almost_eq(music.get_bed_gain(), MusicDirector.PAUSE_DUCK_GAIN, 0.0001)
	assert_almost_eq(ambience.get_duck_gain(), AmbienceDirector.PAUSE_DUCK_GAIN, 0.0001)
	var frozen: float = service.get_clock()
	await wait_physics_frames(2)
	assert_almost_eq(service.get_clock(), frozen, 0.0001, "paused network audio clock does not drift")
	match_node.close_pause_menu()
	await wait_physics_frames(2)
	assert_false(controller.is_ducked(), "closing pause menu resumes network audio")
	assert_true(service.is_auto_processing())
	assert_false(music.is_paused() or ambience.is_paused())
	service.advance(MusicDirector.PAUSE_DUCK_FADE_SECONDS + 0.1)
	assert_almost_eq(music.get_bed_gain(), 1.0, 0.0001)
	assert_almost_eq(ambience.get_duck_gain(), 1.0, 0.0001)
	# Live settings apply to the network match audio buses.
	GameSettings.set_value(&"music_volume", 0)
	GameSettings.apply_to_engine()
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Music")), "network match respects live music mute")
	GameSettings.set_value(&"music_volume", 100)
	GameSettings.apply_to_engine()
	assert_false(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Music")))
	# Server result resolves victory once and releases the match beds.
	bridge.match_ended_received.emit(1, {})
	await wait_physics_frames(2)
	assert_true(service.is_result_handled(), "network result is resolved")
	assert_eq(service.get_played_count(AudioCueService.CUE_VICTORY), 1, "local winner hears the victory cue")
	assert_eq(music.get_mode(), MusicDirector.Mode.RESULT)
	assert_eq(music.get_active_sting(), MusicDirector.TRACK_VICTORY)
	assert_false((music.get_layer_player(&"calm") as AudioStreamPlayer).playing, "network match beds stop on result")
	assert_false((music.get_layer_player(&"combat") as AudioStreamPlayer).playing)
	assert_eq(music.get_player_count(), 4, "no extra music players created")
	var victory_count: int = service.get_played_count(AudioCueService.CUE_VICTORY)
	service.resolve_result(false)
	assert_eq(service.get_played_count(AudioCueService.CUE_VICTORY), victory_count, "second result ignored")
	# Freeing the whole scene releases every 2D and 3D audio player.
	var weak_service: WeakRef = weakref(service)
	var weak_controller: WeakRef = weakref(controller)
	var weak_voice: WeakRef = weakref(music.get_layer_player(&"sting"))
	match_node.queue_free()
	await wait_physics_frames(3)
	assert_null(weak_service.get_ref(), "AudioCueService is freed with the network match")
	assert_null(weak_controller.get_ref(), "NetworkMatchAudioController is freed")
	assert_null(weak_voice.get_ref(), "music player is freed")
	assert_eq(_count_players(get_scene_tree().root), players_before, "no AudioStreamPlayer/3D leaks after freeing the network match")
