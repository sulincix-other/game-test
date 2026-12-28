extends "res://tests/framework/test_case.gd"
## In-process 8-seat multiplayer soak/integration tests using the real
## DedicatedServer + RoomRegistry + SkirmishRoomSimulation + RecordingBridge
## with real SkirmishRoomClient mirrors per human peer (no ENet transport, no
## rendering/sleeps). Covers full 8-human lobby/settings/chat/commands/soak,
## MTU+fog-filtered streams, match end/forfeit consistency, disconnect grace ->
## resume -> AI takeover -> late-token rejection at scale, mixed 4 humans + 4 AI
## full-capacity ticks, per-peer chat/command rate-limit isolation and room /
## simulation cleanup without token leaks.
const PEERS: Array[int] = [101, 102, 103, 104, 105, 106, 107, 108]
const ROOM_ID: String = "room-1"
const NATIONS: Array[String] = [
	"nation.aurelith", "nation.ironvale", "nation.thornwood", "nation.dunescar",
]
class SoakClientBridge extends DedicatedServerBridge:
	var peer_id: int = 0
	var server: DedicatedServer = null
	var acks: Array[int] = []
	var resyncs: Array[String] = []
	var commands: Array[Dictionary] = []
	func is_connected_client() -> bool:
		return true
	func request_skirmish_ack(room_id: String, seq: int) -> Error:
		if room_id.is_empty() or seq <= 0 or seq > SkirmishSnapshot.MAX_ID:
			return ERR_INVALID_PARAMETER
		acks.append(seq)
		if server != null and is_instance_valid(server):
			server._on_skirmish_ack_requested(peer_id, room_id, seq)
		return OK
	func request_skirmish_resync(room_id: String) -> Error:
		if room_id.is_empty():
			return ERR_INVALID_PARAMETER
		resyncs.append(room_id)
		if server != null and is_instance_valid(server):
			server._on_skirmish_resync_requested(peer_id, room_id)
		return OK
	func request_skirmish_command(request: Dictionary) -> Error:
		var safe: Dictionary = SkirmishBridgeSanitizer.sanitize_command(request)
		if safe.is_empty():
			return ERR_INVALID_PARAMETER
		commands.append(safe)
		if server != null and is_instance_valid(server):
			server._on_skirmish_command_requested(peer_id, safe)
		return OK
class RecordingBridge extends DedicatedServerBridge:
	var clients: Dictionary = {}
	var sent: Array[Dictionary] = []
	var counts: Dictionary = {}
	var snapshot_peers: Dictionary = {}
	var raw_frames: Dictionary = {}
	var events_by_peer: Dictionary = {}
	var chat_delivered: Dictionary = {}
	var chat_notices: Dictionary = {}
	var invalid_snapshots: int = 0
	var max_frame_bytes: int = 0
	var max_rpc_bytes: int = 0
	var max_chunk_count: int = 0
	var keyframes: Dictionary = {}
	var deltas: Dictionary = {}
	func _client(peer_id: int) -> SoakClientBridge:
		return clients.get(peer_id, null) as SoakClientBridge
	func _rec(kind: String, peer_id: int, payload: Dictionary) -> Error:
		sent.append({"kind": kind, "peer": peer_id, "payload": payload})
		counts[kind] = int(counts.get(kind, 0)) + 1
		return OK
	func send_lobby_welcome(peer_id: int, rooms: Array, server_name: String) -> Error:
		var error: Error = _rec("lobby_welcome", peer_id, {"rooms": rooms, "server_name": server_name})
		var client: SoakClientBridge = _client(peer_id)
		if client != null:
			client.welcome_received.emit(peer_id, rooms, server_name)
		return error
	func send_lobby_rooms(peer_id: int, rooms: Array) -> Error:
		var error: Error = _rec("lobby_rooms", peer_id, {"rooms": rooms})
		var client: SoakClientBridge = _client(peer_id)
		if client != null:
			client.rooms_received.emit(rooms)
		return error
	func send_lobby_error(peer_id: int, code: StringName, message: String) -> Error:
		var error: Error = _rec("lobby_error", peer_id, {"code": code, "message": message})
		var client: SoakClientBridge = _client(peer_id)
		if client != null:
			client.error_received.emit(code, message)
		return error
	func send_room_joined(peer_id: int, room_state: Dictionary, assigned_slot: int) -> Error:
		var error: Error = _rec("room_joined", peer_id, {"room_state": room_state, "slot": assigned_slot})
		var client: SoakClientBridge = _client(peer_id)
		if client != null:
			client.room_joined_received.emit(room_state, assigned_slot)
		return error
	func send_room_updated(peer_id: int, room_state: Dictionary) -> Error:
		var error: Error = _rec("room_updated", peer_id, {"room_state": room_state})
		var client: SoakClientBridge = _client(peer_id)
		if client != null:
			client.room_updated_received.emit(room_state)
		return error
	func send_room_left(peer_id: int, reason: StringName) -> Error:
		var error: Error = _rec("room_left", peer_id, {"reason": reason})
		var client: SoakClientBridge = _client(peer_id)
		if client != null:
			client.room_left_received.emit(reason)
		return error
	func send_room_match_starting(peer_id: int, room_state: Dictionary) -> Error:
		var error: Error = _rec("room_match_starting", peer_id, {"room_state": room_state})
		var client: SoakClientBridge = _client(peer_id)
		if client != null:
			client.match_starting_received.emit(room_state)
		return error
	func send_room_started(peer_id: int, assigned_slot: int, room_state: Dictionary) -> Error:
		var error: Error = _rec("room_started", peer_id, {"slot": assigned_slot, "room_state": room_state})
		var client: SoakClientBridge = _client(peer_id)
		if client != null:
			client.match_started_received.emit(assigned_slot, room_state)
		return error
	func send_room_feedback(peer_id: int, message: String, is_error: bool) -> Error:
		var error: Error = _rec("room_feedback", peer_id, {"message": message, "is_error": is_error})
		var client: SoakClientBridge = _client(peer_id)
		if client != null:
			client.feedback_received.emit(message, is_error)
		return error
	func send_room_match_ended(peer_id: int, winner_slot: int, final_snapshot: Dictionary) -> Error:
		var error: Error = _rec("room_match_ended", peer_id, {"winner_slot": winner_slot, "snapshot": final_snapshot})
		var client: SoakClientBridge = _client(peer_id)
		if client != null:
			client.match_ended_received.emit(winner_slot, final_snapshot)
		return error
	func send_room_snapshot(peer_id: int, room_id: String, snapshot: Dictionary) -> Error:
		var meta: Dictionary = SkirmishWire.validate_envelope(snapshot)
		if meta.is_empty():
			invalid_snapshots += 1
			return ERR_INVALID_PARAMETER
		var frame_bytes: int = (snapshot["f"] as PackedByteArray).size()
		var rpc_bytes: int = var_to_bytes([room_id, snapshot]).size()
		max_frame_bytes = maxi(max_frame_bytes, frame_bytes)
		max_rpc_bytes = maxi(max_rpc_bytes, rpc_bytes)
		max_chunk_count = maxi(max_chunk_count, int(meta["chunk_count"]))
		var seq: int = int(meta["seq"])
		var delta: bool = bool(meta["delta"])
		if delta:
			deltas[peer_id] = int(deltas.get(peer_id, 0)) + 1
		else:
			keyframes[peer_id] = int(keyframes.get(peer_id, 0)) + 1
		snapshot_peers[peer_id] = int(snapshot_peers.get(peer_id, 0)) + 1
		var frames: Array = raw_frames.get(peer_id, []) as Array
		frames.append({
			"seq": seq, "delta": delta, "viewer": int(meta["viewer"]),
			"chunk_count": int(meta["chunk_count"]), "frame_bytes": frame_bytes,
			"rpc_bytes": rpc_bytes, "f": snapshot["f"],
		})
		raw_frames[peer_id] = frames
		var error: Error = _rec("room_snapshot", peer_id, {"room_id": room_id, "snapshot": snapshot})
		var client: SoakClientBridge = _client(peer_id)
		if client != null:
			client.snapshot_received.emit(room_id, snapshot)
		return error
	func send_room_events(peer_id: int, events: Array) -> Error:
		var safe: Array = SkirmishBridgeSanitizer.sanitize_events(events)
		if safe.is_empty():
			return ERR_INVALID_PARAMETER
		var error: Error = _rec("room_events", peer_id, {"events": safe})
		var list: Array = events_by_peer.get(peer_id, []) as Array
		for raw_event: Variant in safe:
			list.append((raw_event as Dictionary).duplicate(true))
		events_by_peer[peer_id] = list
		var client: SoakClientBridge = _client(peer_id)
		if client != null:
			client.skirmish_events_received.emit(safe)
		return error
	func send_room_closed(peer_id: int, reason: StringName) -> Error:
		var error: Error = _rec("room_closed", peer_id, {"reason": reason})
		var client: SoakClientBridge = _client(peer_id)
		if client != null:
			client.room_closed_received.emit(reason)
		return error
	func send_server_notice(peer_id: int, message: String) -> Error:
		var error: Error = _rec("server_notice", peer_id, {"message": message})
		var client: SoakClientBridge = _client(peer_id)
		if client != null:
			client.notice_received.emit(message)
		return error
	func send_session_token(peer_id: int, token: String) -> Error:
		var error: Error = _rec("session_token", peer_id, {"token": token})
		var client: SoakClientBridge = _client(peer_id)
		if client != null:
			client.session_token_received.emit(token)
		return error
	func send_match_paused(peer_id: int, pause_state: Dictionary) -> Error:
		var error: Error = _rec("match_paused", peer_id, {"pause_state": pause_state})
		var client: SoakClientBridge = _client(peer_id)
		if client != null:
			client.match_paused_received.emit(pause_state)
		return error
	func send_match_resumed(peer_id: int, room_state: Dictionary) -> Error:
		var error: Error = _rec("match_resumed", peer_id, {"room_state": room_state})
		var client: SoakClientBridge = _client(peer_id)
		if client != null:
			client.match_resumed_received.emit(room_state)
		return error
	func send_player_replaced_by_ai(peer_id: int, slot: int, player_name: String) -> Error:
		var error: Error = _rec("player_replaced_by_ai", peer_id, {"slot": slot, "player_name": player_name})
		var client: SoakClientBridge = _client(peer_id)
		if client != null:
			client.player_replaced_by_ai_received.emit(slot, player_name)
		return error
	func send_resume_session_result(peer_id: int, ok: bool, room_state: Dictionary, assigned_slot: int, snapshot: Dictionary, error_code: StringName, message: String) -> Error:
		var error: Error = _rec("resume_session_result", peer_id, {
			"ok": ok, "room_state": room_state, "slot": assigned_slot,
			"snapshot": snapshot, "error_code": error_code, "message": message,
		})
		var client: SoakClientBridge = _client(peer_id)
		if client != null:
			client.resume_session_result_received.emit(ok, room_state, assigned_slot, snapshot, error_code, message)
		return error
	func send_chat_entry(peer_id: int, entry: Dictionary) -> Error:
		return send_chat_entries(peer_id, [entry])
	func send_chat_entries(peer_id: int, entries: Array) -> Error:
		var safe: Array = SkirmishBridgeSanitizer.sanitize_chat_entries(entries)
		if safe.is_empty():
			return ERR_INVALID_PARAMETER
		var error: Error = _rec("chat_entries", peer_id, {"entries": safe})
		var list: Array = chat_delivered.get(peer_id, []) as Array
		for raw_entry: Variant in safe:
			list.append((raw_entry as Dictionary).duplicate(true))
		chat_delivered[peer_id] = list
		var client: SoakClientBridge = _client(peer_id)
		if client != null:
			client.chat_entries_received.emit(safe)
		return error
	func send_chat_history(peer_id: int, entries: Array) -> Error:
		var error: Error = _rec("chat_history", peer_id, {"entries": entries})
		var client: SoakClientBridge = _client(peer_id)
		if client != null:
			client.chat_history_loaded.emit(entries)
		return error
	func send_chat_notice(peer_id: int, code: StringName, message: String) -> Error:
		var error: Error = _rec("chat_notice", peer_id, {"code": code, "message": message})
		var notices: Array = chat_notices.get(peer_id, []) as Array
		notices.append({"code": code, "message": message})
		chat_notices[peer_id] = notices
		var client: SoakClientBridge = _client(peer_id)
		if client != null:
			client.chat_notice.emit(code, message)
		return error
func _calls(bridge: RecordingBridge, kind: String, peer_id: int = -1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in bridge.sent:
		if String(entry["kind"]) != kind:
			continue
		if peer_id >= 0 and int(entry["peer"]) != peer_id:
			continue
		out.append(entry["payload"] as Dictionary)
	return out
func _last_call(bridge: RecordingBridge, kind: String, peer_id: int = -1) -> Dictionary:
	var calls: Array[Dictionary] = _calls(bridge, kind, peer_id)
	if calls.is_empty():
		return {}
	return calls[calls.size() - 1]
func _new_client_entry(server: DedicatedServer, bridge: RecordingBridge, peer_id: int) -> Dictionary:
	var client_bridge := SoakClientBridge.new()
	client_bridge.name = "ClientBridge_%d" % peer_id
	client_bridge.peer_id = peer_id
	client_bridge.server = server
	add_root_node(client_bridge)
	bridge.clients[peer_id] = client_bridge
	var client := SkirmishRoomClient.new()
	var log: Dictionary = {
		"snapshots": 0, "last_snapshot": {}, "events": [], "finished": [],
		"pauses": [], "resumes": [], "resume_results": [], "takeovers": [],
		"feedback": [], "room_changes": 0, "roster_changes": 0,
		"started": [], "left": 0, "closed": 0,
	}
	client.snapshot_accepted.connect(func(snapshot: Dictionary) -> void:
		log["snapshots"] = int(log["snapshots"]) + 1
		log["last_snapshot"] = snapshot
	)
	client.event_received.connect(func(event: Dictionary) -> void: (log["events"] as Array).append(event.duplicate(true)))
	client.match_finished.connect(func(winner: int, team: int, snapshot: Dictionary) -> void:
		(log["finished"] as Array).append({"winner": winner, "team": team, "snapshot": snapshot})
	)
	client.feedback_received.connect(func(message: String, is_error: bool) -> void:
		(log["feedback"] as Array).append({"message": message, "is_error": is_error})
	)
	client.pause_changed.connect(func(paused: bool, state: Dictionary) -> void:
		(log["pauses"] as Array).append({"paused": paused, "state": state})
	)
	client.resumed.connect(func(state: Dictionary) -> void: (log["resumes"] as Array).append(state))
	client.local_ai_takeover.connect(func(slot: int, name: String) -> void:
		(log["takeovers"] as Array).append({"slot": slot, "name": name})
	)
	client.match_started.connect(func(state: Dictionary, slot: int) -> void:
		(log["started"] as Array).append({"state": state, "slot": slot})
	)
	client.room_changed.connect(func(_state: Dictionary) -> void: log["room_changes"] = int(log["room_changes"]) + 1)
	client.roster_changed.connect(func(_roster: Dictionary) -> void: log["roster_changes"] = int(log["roster_changes"]) + 1)
	client.configure(client_bridge)
	return {"client_bridge": client_bridge, "client": client, "log": log}
func _build_server(peers: Array[int], grace: float = 10.0) -> Dictionary:
	var server := DedicatedServer.new()
	server.auto_start_network = false
	var bridge := RecordingBridge.new()
	bridge.name = "Bridge"
	server.add_child(bridge)
	add_root_node(server)
	server.get_config().reconnect_grace_seconds = grace
	var clients: Dictionary = {}
	for index: int in range(peers.size()):
		var peer_id: int = peers[index]
		clients[peer_id] = _new_client_entry(server, bridge, peer_id)
		bridge.register_peer(peer_id)
		bridge.hello_received.emit(peer_id, "Player%d" % (index + 1))
	return {
		"server": server, "bridge": bridge, "registry": server.get_room_registry(),
		"clients": clients,
	}
func _add_late_client(ctx: Dictionary, peer_id: int, display_name: String = "") -> Dictionary:
	var server: DedicatedServer = ctx["server"] as DedicatedServer
	var bridge: RecordingBridge = ctx["bridge"] as RecordingBridge
	var entry: Dictionary = _new_client_entry(server, bridge, peer_id)
	(ctx["clients"] as Dictionary)[peer_id] = entry
	bridge.register_peer(peer_id)
	bridge.hello_received.emit(peer_id, display_name if not display_name.is_empty() else "Late%d" % peer_id)
	return entry
func _setup_eight_match(ctx: Dictionary, settings: Dictionary = {}) -> Dictionary:
	var server: DedicatedServer = ctx["server"] as DedicatedServer
	var bridge: RecordingBridge = ctx["bridge"] as RecordingBridge
	var registry: RoomRegistry = ctx["registry"] as RoomRegistry
	bridge.create_room_requested.emit(PEERS[0], "Eight Seat Room")
	var room_id: String = registry.get_room_id_for_peer(PEERS[0])
	var used_settings: Dictionary = settings if not settings.is_empty() else _settings_two_teams()
	bridge.room_settings_requested.emit(PEERS[0], {
		"map_size": "eight", "seed": 1, "fog_of_war_enabled": true,
	})
	for index: int in range(1, PEERS.size()):
		bridge.join_room_requested.emit(PEERS[index], room_id)
	bridge.room_settings_requested.emit(PEERS[0], used_settings)
	var tokens: Dictionary = {}
	for index: int in range(PEERS.size()):
		var peer_id: int = PEERS[index]
		tokens[peer_id] = registry.get_token_for_peer(peer_id)
		bridge.ready_requested.emit(peer_id, true)
	bridge.sent.clear()
	return {
		"room_id": room_id, "sim": server.get_skirmish_simulation(room_id),
		"tokens": tokens,
	}
func _sent_peers(bridge: RecordingBridge, kind: String) -> Dictionary:
	var seen: Dictionary = {}
	for entry: Dictionary in bridge.sent:
		if String(entry["kind"]) == kind:
			seen[int(entry["peer"])] = true
	return seen
func _scan_for_token_leaks(bridge: RecordingBridge, tokens: Array) -> Array[String]:
	var leaks: Array[String] = []
	for token: Variant in tokens:
		var token_text: String = String(token)
		if token_text.is_empty():
			continue
		for entry: Dictionary in bridge.sent:
			if String(entry["kind"]) == "session_token":
				continue
			var serialized: String = str(entry["payload"])
			if serialized.contains(token_text):
				var label: String = "%s:%s" % [String(entry["kind"]), token_text]
				if not leaks.has(label):
					leaks.append(label)
	return leaks
func _contains_bytes(haystack: PackedByteArray, needle: PackedByteArray) -> bool:
	if needle.is_empty() or needle.size() > haystack.size():
		return false
	for index: int in range(haystack.size() - needle.size() + 1):
		var matched: bool = true
		for offset: int in range(needle.size()):
			if haystack[index + offset] != needle[offset]:
				matched = false
				break
		if matched:
			return true
	return false
func _position_bytes(x: float, y: float, z: float) -> PackedByteArray:
	var buf := StreamPeerBuffer.new()
	buf.put_u16(SkirmishWire.position_to_q(x) + SkirmishWire.POS_BIAS)
	buf.put_u16(SkirmishWire.position_to_q(y) + SkirmishWire.POS_BIAS)
	buf.put_u16(SkirmishWire.position_to_q(z) + SkirmishWire.POS_BIAS)
	return buf.data_array
func _has_chat_text(bridge: RecordingBridge, peer_id: int, text: String) -> bool:
	for raw: Variant in bridge.chat_delivered.get(peer_id, []) as Array:
		if String((raw as Dictionary).get("text", "")) == text:
			return true
	return false
func _last_seq_for_peer(bridge: RecordingBridge, peer_id: int) -> int:
	var frames: Array = bridge.raw_frames.get(peer_id, []) as Array
	if frames.is_empty():
		return 0
	return int((frames[frames.size() - 1] as Dictionary)["seq"])
func _settings_two_teams() -> Dictionary:
	var slots: Dictionary = {}
	for slot: int in range(1, 9):
		slots[slot] = {
			"nation_id": NATIONS[(slot - 1) % NATIONS.size()],
			"team_id": 1 if slot % 2 == 1 else 2,
		}
	return {
		"map_size": "eight", "seed": 4242, "team_mode": "two_teams",
		"fog_of_war_enabled": true, "fog_start_explored": false,
		"heroes_enabled": false, "territory_enabled": false,
		"starting_age_id": "age.outpost", "map_type_id": "mainland",
		"slots": slots,
	}
func test_eight_humans_lobby_settings_chat_soak_fog_mtu_and_finish() -> void:
	var ctx: Dictionary = _build_server(PEERS, 10.0)
	var server: DedicatedServer = ctx["server"] as DedicatedServer
	var bridge: RecordingBridge = ctx["bridge"] as RecordingBridge
	var registry: RoomRegistry = ctx["registry"] as RoomRegistry
	var clients: Dictionary = ctx["clients"] as Dictionary
	# --- Host creates room, hostile controls sanitized, no token exposed.
	bridge.create_room_requested.emit(PEERS[0], "  Eight\u0085 Seat\u202e Soak  ")
	var room_id: String = registry.get_room_id_for_peer(PEERS[0])
	assert_eq(room_id, ROOM_ID)
	assert_eq(registry.get_room(room_id)["name"], "Eight Seat Soak")
	assert_false(str(registry.get_room(room_id)).contains("reconnect_token"))
	# Expand to 8 seats before joins, then join all 7 remaining humans.
	bridge.room_settings_requested.emit(PEERS[0], {
		"map_size": "eight", "seed": 111, "fog_of_war_enabled": true,
		"heroes_enabled": false, "territory_enabled": false,
	})
	assert_eq(registry.get_room(room_id)["max_players"], 8)
	for index: int in range(1, PEERS.size()):
		var peer_id: int = PEERS[index]
		bridge.join_room_requested.emit(peer_id, room_id)
		assert_eq(registry.get_slot_for_peer(peer_id), index + 1)
		assert_eq(registry.get_room(room_id)["state"], &"waiting")
	# Ninth human is rejected by max 8 seat capacity.
	bridge.register_peer(109)
	bridge.hello_received.emit(109, "Ninth")
	bridge.join_room_requested.emit(109, room_id)
	assert_eq(registry.get_room_id_for_peer(109), "", "ninth peer has no seat")
	assert_eq(_last_call(bridge, "lobby_error", 109)["code"], RoomRegistry.ERROR_FULL)
	# Non-host settings and invalid occupied-slot settings are rejected atomically.
	var roster_before: Dictionary = registry.get_room(room_id)["roster"]
	bridge.room_settings_requested.emit(PEERS[1], {"seed": 5})
	assert_eq(_last_call(bridge, "lobby_error", PEERS[1])["code"], RoomRegistry.ERROR_NOT_HOST)
	bridge.room_settings_requested.emit(PEERS[0], {"slots": {1: {"kind": "ai"}}})
	assert_eq(_last_call(bridge, "lobby_error", PEERS[0])["code"], RoomRegistry.ERROR_SLOT_OCCUPIED)
	assert_eq(registry.get_room(room_id)["roster"], roster_before, "invalid settings are atomic")
	# Host updates teams/nations/seed/options; all 8 seated humans get the update.
	bridge.room_settings_requested.emit(PEERS[0], _settings_two_teams())
	var room: Dictionary = registry.get_room(room_id)
	assert_eq(room["mode"], &"skirmish")
	assert_eq(int(room["max_players"]), 8)
	assert_eq(room["roster"]["team_mode"], "two_teams")
	assert_eq(room["roster"]["seed"], 4242)
	for slot: int in range(1, 9):
		var slot_row: Dictionary = (room["roster"]["slots"] as Array)[slot - 1] as Dictionary
		assert_eq(slot_row["kind"], "human")
		assert_eq(int(slot_row["team_id"]), 1 if slot % 2 == 1 else 2)
		assert_eq(String(slot_row["nation_id"]), NATIONS[(slot - 1) % NATIONS.size()])
	var updated_peers: Dictionary = _sent_peers(bridge, "room_updated")
	for peer_id: int in PEERS:
		assert_true(updated_peers.has(peer_id), "peer %d received room update" % peer_id)
		var entry: Dictionary = clients[peer_id] as Dictionary
		var client: SkirmishRoomClient = entry["client"] as SkirmishRoomClient
		assert_eq(client.get_room_id(), room_id)
		assert_true(client.get_roster()["slots"] is Array)
		assert_eq((client.get_roster()["slots"] as Array).size(), 8)
	# --- Chat broadcast, team filtering, sanitize and relay bounds.
	bridge.chat_requested.emit(PEERS[0], &"team", "  Team\u0085 one\u202e plan  ")
	for index: int in range(PEERS.size()):
		var peer_id: int = PEERS[index]
		var slot: int = index + 1
		assert_eq(_has_chat_text(bridge, peer_id, "Team one plan"), slot % 2 == 1, "team 1 message routed to slot %d" % slot)
	server.advance_server_time(1.0)
	bridge.chat_requested.emit(PEERS[1], &"global", "  All\u0085 hands\u202e here  ")
	for peer_id: int in PEERS:
		assert_true(_has_chat_text(bridge, peer_id, "All hands here"), "global sanitized chat to %d" % peer_id)
	server.advance_server_time(1.0)
	bridge.chat_requested.emit(PEERS[0], &"team", "   ")
	assert_eq((_last_call(bridge, "chat_notice", PEERS[0]) as Dictionary).get("code", &""), &"empty")
	server.advance_server_time(1.0)
	var stored_before: int = registry.get_room_chat_count(room_id)
	bridge.chat_requested.emit(PEERS[0], &"global", "x".repeat(ChatPolicy.MAX_RAW_LENGTH + 1))
	assert_eq(registry.get_room_chat_count(room_id), stored_before, "oversized raw chat rejected before storage")
	# --- 8 seats spawn; ready-up starts when the 8th human readies.
	for index: int in range(PEERS.size()):
		var peer_id: int = PEERS[index]
		bridge.ready_requested.emit(peer_id, true)
		if index < PEERS.size() - 1:
			assert_eq(registry.get_room(room_id)["state"], &"waiting")
			assert_null(server.get_skirmish_simulation(room_id), "no simulation before last ready")
	var sim: SkirmishRoomSimulation = server.get_skirmish_simulation(room_id)
	assert_not_null(sim, "8-seat room starts SkirmishRoomSimulation")
	if sim == null:
		return
	assert_eq(registry.get_room(room_id)["state"], &"in_match")
	assert_eq(sim.get_active_player_ids(), [1, 2, 3, 4, 5, 6, 7, 8] as Array[int])
	assert_eq(sim.get_roster().get_human_count(), 8)
	var started_peers: Dictionary = _sent_peers(bridge, "room_started")
	for index: int in range(PEERS.size()):
		var peer_id: int = PEERS[index]
		assert_true(started_peers.has(peer_id), "room_started to %d" % peer_id)
		var start_payload: Dictionary = _last_call(bridge, "room_started", peer_id)
		assert_eq(int(start_payload["slot"]), index + 1)
		var started_log: Array = (clients[peer_id] as Dictionary)["log"]["started"] as Array
		assert_eq(started_log.size(), 1, "client %d observed match start" % peer_id)
		assert_eq(int((started_log[0] as Dictionary)["slot"]), index + 1)
	# --- 8-peer command traffic + per-slot rate-limit isolation.
	var world: SkirmishWorld = sim.get_world()
	var first_unit_by_slot: Dictionary = {}
	for slot: int in range(1, 9):
		var units: Array = world.get_units(slot)
		assert_true(not units.is_empty(), "slot %d has units" % slot)
		var first_unit: SkirmishUnitEntity = units[0] as SkirmishUnitEntity
		var unit_id: int = first_unit.entity_id
		first_unit_by_slot[slot] = unit_id
		bridge.skirmish_command_requested.emit(PEERS[slot - 1], {
			"request_id": 1, "action": "stop", "entity_ids": [unit_id],
		})
	for request_id: int in range(2, SkirmishRoomSimulation.COMMANDS_PER_SECOND + 6):
		bridge.skirmish_command_requested.emit(PEERS[0], {
			"request_id": request_id, "action": "stop", "entity_ids": [first_unit_by_slot[1]],
		})
	var host_feedback: Array = (clients[PEERS[0]] as Dictionary)["log"]["feedback"] as Array
	var slow_count: int = 0
	for raw_feedback: Variant in host_feedback:
		if String((raw_feedback as Dictionary)["message"]) == SkirmishRoomSimulation.TOO_MANY_COMMANDS_FEEDBACK:
			slow_count += 1
	assert_eq(slow_count, 1, "flooding host gets one throttled slow-down feedback")
	# Slot 2's own budget is independent and still accepts its next request.
	bridge.skirmish_command_requested.emit(PEERS[1], {
		"request_id": 2, "action": "stop", "entity_ids": [first_unit_by_slot[2]],
	})
	var slot2_errors: int = 0
	for raw_feedback: Variant in (clients[PEERS[1]] as Dictionary)["log"]["feedback"] as Array:
		if bool((raw_feedback as Dictionary)["is_error"]):
			slot2_errors += 1
	assert_eq(slot2_errors, 0, "slot 2 command accepted while slot 1 flooded")
	# --- Deterministic 100-tick soak (5 s simulated) with all 8 real mirrors.
	var tokens: Array = []
	for peer_id: int in PEERS:
		tokens.append(registry.get_token_for_peer(peer_id))
	var ticks: int = 100
	for tick: int in range(ticks):
		server.advance_server_time(0.05)
		sim.advance(0.05)
	assert_eq(bridge.invalid_snapshots, 0, "no invalid snapshot envelopes emitted")
	assert_less_equal(float(bridge.max_frame_bytes), float(SkirmishWire.MAX_FRAME_BYTES), "every compact frame <= 1064 B")
	assert_less_equal(float(bridge.max_rpc_bytes), 1400.0, "serialized snapshot RPC <= MTU safety budget")
	assert_greater(float(bridge.max_chunk_count), 0.0)
	assert_true(int(bridge.counts.get("room_snapshot", 0)) >= ticks * 8, "8 viewer streams emitted over soak")
	for slot: int in range(1, 9):
		var peer_id: int = PEERS[slot - 1]
		var entry: Dictionary = clients[peer_id] as Dictionary
		var client: SkirmishRoomClient = entry["client"] as SkirmishRoomClient
		var log: Dictionary = entry["log"] as Dictionary
		assert_true(int(log["snapshots"]) >= ticks, "client slot %d applied snapshots" % slot)
		assert_eq(client.get_last_snapshot_seq(), ticks, "client slot %d caught up to final seq" % slot)
		assert_true(int(bridge.keyframes.get(peer_id, 0)) >= 2, "slot %d received initial+periodic keyframes" % slot)
		assert_true(int(bridge.deltas.get(peer_id, 0)) >= 60, "slot %d received delta frames" % slot)
		var peer_frames: Array = bridge.raw_frames.get(peer_id, []) as Array
		for raw_frame: Variant in peer_frames:
			var frame_info: Dictionary = raw_frame as Dictionary
			assert_less_equal(float(int(frame_info["frame_bytes"])), float(SkirmishWire.MAX_FRAME_BYTES))
			assert_less_equal(float(int(frame_info["rpc_bytes"])), 1400.0)
			assert_eq(int(frame_info["viewer"]), slot, "frame tagged with viewer slot")
		var sync_stats: Dictionary = sim.get_sync_stats(slot)
		assert_eq(int(sync_stats.get("acked_seq", -1)), ticks, "server acked slot %d" % slot)
		# Fog/team filtering: own team only mid-match; mirror matches authority.
		var snapshot: Dictionary = client.get_last_snapshot()
		var entities: Array = snapshot.get("entities", []) as Array
		assert_true(not entities.is_empty(), "slot %d snapshot has own entities" % slot)
		var viewer_team: int = sim.get_roster().get_team_id(slot)
		for raw_entity: Variant in entities:
			var owner: int = int((raw_entity as Dictionary)["owner"])
			assert_eq(sim.get_roster().get_team_id(owner), viewer_team, "slot %d sees no hostile entity" % slot)
		var expected_state: Dictionary = SkirmishInterest.build_state(world, sim.get_roster(), slot)
		var expected_ids: Array = (expected_state["entities"] as Dictionary).keys()
		assert_eq(entities.size(), expected_ids.size(), "slot %d mirror entity count matches authority" % slot)
		assert_eq((snapshot["players"] as Dictionary).size(), 8, "global player table has 8 entries")
		for pid: int in range(1, 9):
			var server_resources: Dictionary = world.get_player_resources(pid)
			var client_player: Dictionary = client.get_player_state(pid)
			for key: String in ["wood", "stone", "gold", "food"]:
				assert_eq(int(client_player[key]), int(server_resources[key]), "slot %d player %d %s matches" % [slot, pid, key])
	# Hidden-enemy bytes absent from viewer 1 wire frames.
	var viewer_one_frames: Array = bridge.raw_frames.get(PEERS[0], []) as Array
	assert_true(not viewer_one_frames.is_empty())
	var hidden_positions: Array[PackedByteArray] = []
	for raw_unit: Variant in world.get_units(2) as Array:
		var enemy_unit: SkirmishUnitEntity = raw_unit as SkirmishUnitEntity
		if enemy_unit != null and is_instance_valid(enemy_unit) and not world.is_entity_visible_to(1, enemy_unit):
			hidden_positions.append(_position_bytes(enemy_unit.global_position.x, enemy_unit.global_position.y, enemy_unit.global_position.z))
	for raw_building: Variant in world.get_buildings(2) as Array:
		var enemy_building: BuildingEntity = raw_building as BuildingEntity
		if enemy_building != null and is_instance_valid(enemy_building) and not world.is_entity_visible_to(1, enemy_building):
			hidden_positions.append(_position_bytes(enemy_building.global_position.x, enemy_building.global_position.y, enemy_building.global_position.z))
	assert_true(not hidden_positions.is_empty(), "team-2 spawn entities are hidden from team-1 viewer")
	for raw_frame: Variant in viewer_one_frames:
		var frame_bytes: PackedByteArray = (raw_frame as Dictionary)["f"] as PackedByteArray
		for needle: PackedByteArray in hidden_positions:
			assert_false(_contains_bytes(frame_bytes, needle), "hidden enemy position bytes absent from viewer 1 frame")
	# --- Match end: all 8 clients see consistent result + fog-filtered final snapshots.
	world._end_match(2, &"conquest")
	assert_true(sim.is_finished())
	assert_eq(registry.get_room(room_id)["state"], &"finished")
	assert_eq(registry.get_room(room_id)["last_winner_slot"], 2)
	assert_null(server.get_skirmish_simulation(room_id), "simulation released on finish")
	assert_eq(server.get_simulation_count(), 0)
	var ended_calls: Array[Dictionary] = _calls(bridge, "room_match_ended")
	assert_eq(ended_calls.size(), 8, "all 8 humans receive one match result")
	for index: int in range(PEERS.size()):
		var peer_id: int = PEERS[index]
		var slot: int = index + 1
		var payload: Dictionary = _last_call(bridge, "room_match_ended", peer_id)
		assert_false(payload.is_empty(), "match result sent to %d" % peer_id)
		assert_eq(int(payload["winner_slot"]), 2, "consistent winner slot for peer %d" % peer_id)
		var parsed_final: Dictionary = SkirmishSnapshot.parse(payload["snapshot"] as Dictionary)
		assert_false(parsed_final.is_empty(), "final snapshot strict for slot %d" % slot)
		assert_eq(int(parsed_final["winner_player_id"]), 2)
		assert_eq(int(parsed_final["winner_team_id"]), 2)
		assert_eq((parsed_final["players"] as Dictionary).size(), 8)
		var viewer_team: int = 1 if slot % 2 == 1 else 2
		for raw_entity: Variant in parsed_final["entities"] as Array:
			var owner: int = int((raw_entity as Dictionary)["owner"])
			assert_eq(1 if owner % 2 == 1 else 2, viewer_team, "final snapshot fog/team filtered for slot %d" % slot)
		var entry: Dictionary = clients[peer_id] as Dictionary
		var log: Dictionary = entry["log"] as Dictionary
		var finished: Array = log["finished"] as Array
		assert_eq(finished.size(), 1, "client slot %d sees one match_finished" % slot)
		assert_eq(int((finished[0] as Dictionary)["winner"]), 2)
		assert_eq(int((finished[0] as Dictionary)["team"]), 2)
		var event_types: Array = []
		for raw_event: Variant in log["events"] as Array:
			event_types.append((raw_event as Dictionary)["type"])
		assert_true(event_types.has(&"match_ended"), "global match_ended event reaches slot %d" % slot)
	# --- Cleanup: leave all, disconnect all, no room/simulation leak, no token leak.
	for peer_id: int in PEERS:
		bridge.leave_room_requested.emit(peer_id)
	assert_eq(registry.get_room_count(), 0, "all humans leaving removes the room")
	assert_eq(registry.get_peer_count(), 0)
	assert_eq(server.get_pending_disconnect_count(), 0)
	for peer_id: int in PEERS:
		server._on_peer_disconnected(peer_id)
	assert_eq(server.get_pending_disconnect_count(), 0)
	var leaks: Array[String] = _scan_for_token_leaks(bridge, tokens)
	assert_eq(leaks, [] as Array[String], "reconnect tokens never leak into client payloads")
	server.stop_server()
	await wait_physics_frames(2)
	assert_null(server.get_node_or_null("RoomSim_room_1"), "simulation node freed after queue_free")
	assert_eq(server.get_simulation_count(), 0)
	assert_eq(registry.get_room_count(), 0)
func test_eight_seat_disconnect_resume_ai_takeover_forfeit_and_cleanup() -> void:
	var ctx: Dictionary = _build_server(PEERS, 10.0)
	var server: DedicatedServer = ctx["server"] as DedicatedServer
	var bridge: RecordingBridge = ctx["bridge"] as RecordingBridge
	var registry: RoomRegistry = ctx["registry"] as RoomRegistry
	var clients: Dictionary = ctx["clients"] as Dictionary
	var setup: Dictionary = _setup_eight_match(ctx)
	var room_id: String = String(setup["room_id"])
	var sim: SkirmishRoomSimulation = setup["sim"] as SkirmishRoomSimulation
	var tokens: Dictionary = setup["tokens"] as Dictionary
	assert_not_null(sim)
	if sim == null:
		return
	server.advance_server_time(0.05)
	sim.advance(0.05)
	# Disconnect slot 3 and slot 6 mid-match: pause + reserve both seats.
	var token_slot3: String = String(tokens[PEERS[2]])
	var token_slot6: String = String(tokens[PEERS[5]])
	server._on_peer_disconnected(PEERS[2])
	assert_true(sim.is_paused())
	assert_eq(server.get_pending_disconnect_count(), 1)
	assert_true(server.is_room_waiting_for_reconnect(room_id))
	assert_eq(registry.get_connected_peers(room_id), [101, 102, 104, 105, 106, 107, 108] as Array[int])
	assert_false(bridge.is_peer_known(PEERS[2]))
	server._on_peer_disconnected(PEERS[5])
	assert_eq(server.get_pending_disconnect_count(), 2)
	assert_true(sim.is_paused())
	assert_eq(registry.get_connected_peers(room_id), [101, 102, 104, 105, 107, 108] as Array[int])
	var room_state: Dictionary = registry.get_room(room_id)
	assert_eq(room_state["state"], &"in_match")
	var paused_players: Array = (_last_call(bridge, "match_paused", PEERS[0])["pause_state"] as Dictionary)["players"] as Array
	assert_eq(paused_players.size(), 2)
	assert_eq(int((paused_players[0] as Dictionary)["slot"]), 3)
	assert_eq(int((paused_players[1] as Dictionary)["slot"]), 6)
	# Paused sim emits no frames and rejects commands.
	var snapshot_total_before: int = int(bridge.counts.get("room_snapshot", 0))
	for _step: int in range(5):
		sim.advance(0.1)
	assert_eq(int(bridge.counts.get("room_snapshot", 0)), snapshot_total_before, "paused room emits no snapshots")
	assert_false(sim.handle_command(1, {
		"request_id": 1, "action": "stop", "entity_ids": [sim.get_world().get_units(1)[0].entity_id],
	}))
	var paused_feedback: Dictionary = _last_call(bridge, "room_feedback", PEERS[0])
	assert_eq(paused_feedback.get("message", ""), SkirmishRoomSimulation.MATCH_PAUSED_FEEDBACK)
	assert_true(_calls(bridge, "room_match_ended").is_empty(), "disconnect must not forfeit")
	# Slot 3 resumes on peer 203 within grace: still paused because slot 6 pending.
	_add_late_client(ctx, 203, "Gamma Reborn")
	bridge.resume_session_requested.emit(203, token_slot3, "Gamma Reborn")
	var resumed: Dictionary = _last_call(bridge, "resume_session_result", 203)
	assert_true(bool(resumed.get("ok", false)), "slot 3 resume accepted")
	assert_eq(int(resumed["slot"]), 3)
	assert_eq(server.get_pending_disconnect_count(), 1)
	assert_true(sim.is_paused(), "still paused while slot 6 pending")
	assert_eq(sim.get_peer_for_slot(3), 203)
	assert_eq(sim.get_slot_for_peer(PEERS[2]), 0)
	assert_eq(registry.get_slot_for_peer(203), 3)
	var resumed_legacy: Dictionary = SkirmishSnapshot.parse(resumed["snapshot"] as Dictionary)
	assert_false(resumed_legacy.is_empty(), "resume snapshot strict legacy")
	for raw_entity: Variant in resumed_legacy["entities"] as Array:
		var owner: int = int((raw_entity as Dictionary)["owner"])
		assert_eq(1 if owner % 2 == 1 else 2, 1, "resume snapshot fog/team filtered for slot 3")
	assert_false(_last_call(bridge, "match_paused", 203).is_empty(), "resumed peer sees remaining pause")
	assert_true(_calls(bridge, "match_resumed").is_empty(), "not resumed while another seat pending")
	# Grace expiry: slot 6 becomes AI, room resumes for the 7 remaining humans.
	server.advance_server_time(10.1)
	assert_eq(server.get_pending_disconnect_count(), 0)
	assert_false(sim.is_paused())
	assert_true(sim.is_ai_slot(6))
	assert_eq(sim.get_peer_for_slot(6), 0)
	assert_eq(sim.get_peer_for_slot(3), 203)
	var room_after_ai: Dictionary = registry.get_room(room_id)
	var ai_player: Dictionary = {}
	for raw_player: Variant in room_after_ai["players"] as Array:
		if int((raw_player as Dictionary)["slot"]) == 6:
			ai_player = raw_player as Dictionary
	assert_true(bool(ai_player.get("is_ai", false)))
	assert_eq(int(ai_player.get("peer_id", -1)), 0)
	assert_true(bool(ai_player.get("connected", false)))
	assert_true(String(ai_player.get("name", "")).begins_with("AI \u00b7 "))
	var humans_after: Array[int] = [101, 102, 203, 104, 105, 107, 108]
	assert_eq(registry.get_connected_peers(room_id), [101, 102, 203, 104, 105, 107, 108] as Array[int])
	var resumed_peers: Dictionary = _sent_peers(bridge, "match_resumed")
	var takeover_peers: Dictionary = _sent_peers(bridge, "player_replaced_by_ai")
	for peer_id: int in humans_after:
		assert_true(resumed_peers.has(peer_id), "match_resumed to remaining human %d" % peer_id)
		assert_true(takeover_peers.has(peer_id), "AI takeover notice to %d" % peer_id)
		assert_eq(int(_last_call(bridge, "player_replaced_by_ai", peer_id)["slot"]), 6)
		var log: Dictionary = (clients[peer_id] as Dictionary)["log"] as Dictionary
		assert_true((log["resumes"] as Array).size() >= 1)
		assert_true((log["takeovers"] as Array).size() >= 1)
	for stale_peer: int in [PEERS[2], PEERS[5]]:
		assert_false(resumed_peers.has(stale_peer), "old disconnected peer %d receives no resume" % stale_peer)
	# AI slot 6 receives no frames; connected humans get a keyframe then deltas.
	var before_after_ai: Dictionary = bridge.snapshot_peers.duplicate()
	var total_before: int = int(bridge.counts.get("room_snapshot", 0))
	server.advance_server_time(0.05)
	sim.advance(0.05)
	assert_greater(float(int(bridge.counts.get("room_snapshot", 0))), float(total_before))
	assert_false(bridge.snapshot_peers.has(0), "AI takeover slot has no peer 0 stream")
	for raw_peer: Variant in bridge.snapshot_peers.keys():
		var peer_key: int = int(raw_peer)
		var after_count: int = int(bridge.snapshot_peers[raw_peer])
		var before_count: int = int(before_after_ai.get(peer_key, 0))
		if humans_after.has(peer_key):
			assert_greater(float(after_count), float(before_count), "human %d continues streaming" % peer_key)
		else:
			assert_eq(after_count, before_count, "stale/AI peer %d receives no new snapshots" % peer_key)
	for peer_id: int in humans_after:
		var last_frame: Dictionary = (bridge.raw_frames[peer_id] as Array).back() as Dictionary
		assert_false(bool(last_frame["delta"]), "first resumed frame for %d is keyframe" % peer_id)
		assert_eq(int(last_frame["viewer"]), sim.get_slot_for_peer(peer_id))
	# Late token for AI-taken slot 6 rejected as reconnect_expired; active token replay rejected.
	_add_late_client(ctx, 206, "Late")
	bridge.resume_session_requested.emit(206, token_slot6, "Late")
	var late_result: Dictionary = _last_call(bridge, "resume_session_result", 206)
	assert_false(bool(late_result["ok"]))
	assert_eq(late_result["error_code"], ReconnectPolicy.REASON_RECONNECT_EXPIRED)
	assert_eq(int(late_result["slot"]), 0)
	assert_eq(registry.get_room_id_for_peer(206), "")
	assert_true(sim.is_ai_slot(6), "AI takeover persists after rejected late resume")
	_add_late_client(ctx, 205, "Replay")
	bridge.resume_session_requested.emit(205, token_slot3, "Replay")
	var replay_result: Dictionary = _last_call(bridge, "resume_session_result", 205)
	assert_false(bool(replay_result["ok"]))
	assert_eq(replay_result["error_code"], ReconnectPolicy.REASON_INVALID_TOKEN)
	assert_eq(registry.get_room_id_for_peer(205), "")
	# Explicit leave (forfeit) by peer 104 while AI slot 6 exists: remaining 6 humans
	# receive one consistent result and fog-filtered final snapshots; no AI/leaver RPC.
	server.advance_server_time(0.05)
	sim.advance(0.05)
	bridge.leave_room_requested.emit(PEERS[3])
	var remaining_after_forfeit: Array[int] = [101, 102, 203, 105, 107, 108]
	assert_eq(registry.get_room(room_id)["state"], &"waiting")
	assert_null(server.get_skirmish_simulation(room_id), "forfeit frees simulation")
	assert_eq(server.get_simulation_count(), 0)
	assert_eq(registry.get_room_id_for_peer(PEERS[3]), "")
	var ended_peers: Dictionary = _sent_peers(bridge, "room_match_ended")
	assert_false(ended_peers.has(PEERS[3]), "leaver receives no match result")
	for peer_id: int in remaining_after_forfeit:
		assert_true(ended_peers.has(peer_id), "remaining human %d receives forfeit result" % peer_id)
		var payload: Dictionary = _last_call(bridge, "room_match_ended", peer_id)
		assert_eq(int(payload["winner_slot"]), 1, "consistent forfeit winner slot")
		var final_snapshot: Dictionary = SkirmishSnapshot.parse(payload["snapshot"] as Dictionary)
		assert_false(final_snapshot.is_empty(), "forfeit final snapshot strict")
		var viewer_slot: int = registry.get_slot_for_peer(peer_id)
		var viewer_team: int = 1 if viewer_slot % 2 == 1 else 2
		for raw_entity: Variant in final_snapshot["entities"] as Array:
			var owner: int = int((raw_entity as Dictionary)["owner"])
			assert_eq(1 if owner % 2 == 1 else 2, viewer_team, "final snapshot filtered for viewer slot %d" % viewer_slot)
		var log: Dictionary = (clients[peer_id] as Dictionary)["log"] as Dictionary
		var finished: Array = log["finished"] as Array
		assert_eq(finished.size(), 1, "remaining client %d sees forfeit finish" % peer_id)
		assert_eq(int((finished[0] as Dictionary)["winner"]), 1)
		assert_eq(int((finished[0] as Dictionary)["team"]), 1)
	var leaver_log: Dictionary = (clients[PEERS[3]] as Dictionary)["log"] as Dictionary
	assert_eq((leaver_log["finished"] as Array).size(), 0, "leaver client gets no finish")
	assert_true(_last_call(bridge, "room_left", PEERS[3]).get("reason", &"") == &"left")
	# Remaining humans leave; last leave removes room; pending counters stay clean.
	for peer_id: int in remaining_after_forfeit:
		bridge.leave_room_requested.emit(peer_id)
	assert_eq(registry.get_room_count(), 0, "all remaining humans leaving removes room")
	assert_eq(registry.get_peer_count(), 0)
	assert_eq(server.get_pending_disconnect_count(), 0)
	assert_eq(server.get_simulation_count(), 0)
	# Disconnect all transport peers (including stale/late ids): no crash/no leak.
	for peer_id: int in [101, 102, 103, 104, 105, 106, 107, 108, 203, 205, 206]:
		server._on_peer_disconnected(peer_id)
	assert_eq(server.get_pending_disconnect_count(), 0)
	assert_eq(registry.get_room_count(), 0)
	var tokens_array: Array = []
	for raw_peer: Variant in tokens.keys():
		tokens_array.append(tokens[raw_peer])
	var leaks: Array[String] = _scan_for_token_leaks(bridge, tokens_array)
	assert_eq(leaks, [] as Array[String], "no reconnect token leaks during disconnect/forfeit flow")
	server.stop_server()
	await wait_physics_frames(2)
	assert_null(server.get_node_or_null("RoomSim_room_1"))
	assert_eq(server.get_simulation_count(), 0)
func test_mixed_four_humans_four_ai_full_capacity_chat_limits_and_forfeit() -> void:
	var peers: Array[int] = [301, 302, 303, 304]
	var ctx: Dictionary = _build_server(peers, 10.0)
	var server: DedicatedServer = ctx["server"] as DedicatedServer
	var bridge: RecordingBridge = ctx["bridge"] as RecordingBridge
	var registry: RoomRegistry = ctx["registry"] as RoomRegistry
	var clients: Dictionary = ctx["clients"] as Dictionary
	bridge.create_room_requested.emit(301, "Mixed Eight")
	var room_id: String = registry.get_room_id_for_peer(301)
	bridge.room_settings_requested.emit(301, {
		"map_size": "eight", "seed": 31337, "team_mode": "ffa",
		"fog_of_war_enabled": true, "heroes_enabled": false, "territory_enabled": false,
	})
	for _index: int in range(4):
		bridge.room_settings_requested.emit(301, {"add_ai": true})
	for index: int in range(1, peers.size()):
		bridge.join_room_requested.emit(peers[index], room_id)
	var room_before: Dictionary = registry.get_room(room_id)
	assert_eq(int(room_before["max_players"]), 8)
	var roster_slots: Array = room_before["roster"]["slots"] as Array
	assert_eq(String((roster_slots[0] as Dictionary)["kind"]), "human")
	for slot_index: int in range(1, 5):
		assert_eq(String((roster_slots[slot_index] as Dictionary)["kind"]), "ai")
	for slot_index: int in range(5, 8):
		assert_eq(String((roster_slots[slot_index] as Dictionary)["kind"]), "human")
	bridge.room_settings_requested.emit(301, {
		"slots": {
			1: {"nation_id": "nation.aurelith"}, 2: {"nation_id": "nation.ironvale"},
			6: {"nation_id": "nation.thornwood"}, 8: {"nation_id": "nation.dunescar"},
		},
	})
	var tokens_array: Array = []
	for peer_id: int in peers:
		tokens_array.append(registry.get_token_for_peer(peer_id))
	# Chat rate limits are per peer: one flooding human is throttled while another speaks.
	bridge.chat_requested.emit(302, &"global", "  first\u0085 message  ")
	assert_true(_has_chat_text(bridge, 301, "first message"))
	bridge.chat_requested.emit(302, &"global", "second too fast")
	var flood_notice: Dictionary = _last_call(bridge, "chat_notice", 302)
	assert_eq(flood_notice.get("code", &""), &"rate_limited")
	assert_false(_has_chat_text(bridge, 301, "second too fast"), "throttled chat not delivered")
	bridge.chat_requested.emit(303, &"global", "independent speaker")
	for peer_id: int in peers:
		assert_true(_has_chat_text(bridge, peer_id, "independent speaker"), "peer %d unaffected by peer 302 throttle" % peer_id)
	assert_true(_calls(bridge, "chat_notice", 303).is_empty(), "peer 303 had no rate notice")
	server.advance_server_time(1.0)
	bridge.chat_requested.emit(302, &"global", "after window")
	assert_true(_has_chat_text(bridge, 301, "after window"), "peer 302 allowed after window")
	# 4 humans + 4 AI ready/start at full capacity.
	for index: int in range(peers.size()):
		bridge.ready_requested.emit(peers[index], true)
		if index < peers.size() - 1:
			assert_eq(registry.get_room(room_id)["state"], &"waiting")
	var sim: SkirmishRoomSimulation = server.get_skirmish_simulation(room_id)
	assert_not_null(sim, "mixed 8-seat room starts skirmish simulation")
	if sim == null:
		return
	assert_eq(sim.get_active_player_ids(), [1, 2, 3, 4, 5, 6, 7, 8] as Array[int])
	for ai_slot: int in [2, 3, 4, 5]:
		assert_true(sim.is_ai_slot(ai_slot), "slot %d is AI" % ai_slot)
		assert_eq(sim.get_peer_for_slot(ai_slot), 0, "AI slot %d has no peer" % ai_slot)
	for human_peer: int in peers:
		var human_slot: int = registry.get_slot_for_peer(human_peer)
		assert_true(sim.is_ai_slot(human_slot) == false)
		assert_eq(sim.get_peer_for_slot(human_slot), human_peer)
	# 60 deterministic ticks with 4 AI controllers; AI slots never receive RPC frames.
	var ticks: int = 60
	for _tick: int in range(ticks):
		server.advance_server_time(0.05)
		sim.advance(0.05)
	assert_eq(bridge.invalid_snapshots, 0)
	assert_less_equal(float(bridge.max_frame_bytes), float(SkirmishWire.MAX_FRAME_BYTES))
	assert_false(bridge.snapshot_peers.has(0), "AI slots (peer 0) receive no snapshots")
	for peer_id: int in bridge.snapshot_peers.keys():
		assert_true(peers.has(int(peer_id)), "only human peers receive snapshots (%s)" % str(peer_id))
	# Mixed forfeit: peer 303 leaves; remaining 3 humans get consistent fog-filtered result.
	var leaver_peer: int = 303
	var leaver_slot: int = registry.get_slot_for_peer(leaver_peer)
	assert_true(leaver_slot > 0)
	var remaining_humans: Array[int] = [301, 302, 304]
	bridge.leave_room_requested.emit(leaver_peer)
	assert_eq(registry.get_room(room_id)["state"], &"waiting")
	assert_null(server.get_skirmish_simulation(room_id))
	assert_eq(server.get_simulation_count(), 0)
	var ended_peers: Dictionary = _sent_peers(bridge, "room_match_ended")
	assert_false(ended_peers.has(leaver_peer), "leaver gets no result")
	for peer_id: int in remaining_humans:
		assert_true(ended_peers.has(peer_id), "remaining human %d gets forfeit result" % peer_id)
		var payload: Dictionary = _last_call(bridge, "room_match_ended", peer_id)
		var final_snapshot: Dictionary = SkirmishSnapshot.parse(payload["snapshot"] as Dictionary)
		assert_false(final_snapshot.is_empty(), "mixed forfeit final snapshot strict")
		var viewer_slot: int = registry.get_slot_for_peer(peer_id)
		for raw_entity: Variant in final_snapshot["entities"] as Array:
			assert_eq(int((raw_entity as Dictionary)["owner"]), viewer_slot, "FFA fog final snapshot own entities only")
		var log: Dictionary = (clients[peer_id] as Dictionary)["log"] as Dictionary
		var finished: Array = log["finished"] as Array
		assert_eq(finished.size(), 1, "remaining human %d sees match finish" % peer_id)
		assert_eq(int((finished[0] as Dictionary)["winner"]), 1, "consistent forfeit winner")
	# Leaving the remaining humans removes the room even with AI seats present.
	for peer_id: int in remaining_humans:
		bridge.leave_room_requested.emit(peer_id)
	assert_eq(registry.get_room_count(), 0)
	assert_eq(registry.get_peer_count(), 0)
	assert_eq(server.get_pending_disconnect_count(), 0)
	assert_eq(server.get_simulation_count(), 0)
	var leaks: Array[String] = _scan_for_token_leaks(bridge, tokens_array)
	assert_eq(leaks, [] as Array[String], "no token leaks in mixed room")
	server.stop_server()
	await wait_physics_frames(2)
	assert_null(server.get_node_or_null("RoomSim_room_1"))
func test_skirmish_all_humans_disconnect_grace_frees_room_and_rejects_late_tokens() -> void:
	var peers: Array[int] = [401, 402]
	var ctx: Dictionary = _build_server(peers, 5.0)
	var server: DedicatedServer = ctx["server"] as DedicatedServer
	var bridge: RecordingBridge = ctx["bridge"] as RecordingBridge
	var registry: RoomRegistry = ctx["registry"] as RoomRegistry
	bridge.create_room_requested.emit(401, "Two Team Skirmish")
	var room_id: String = registry.get_room_id_for_peer(401)
	bridge.room_settings_requested.emit(401, {
		"map_size": "duel", "seed": 9, "team_mode": "two_teams",
		"fog_of_war_enabled": true, "heroes_enabled": false,
	})
	bridge.join_room_requested.emit(402, room_id)
	var token_a: String = registry.get_token_for_peer(401)
	var token_b: String = registry.get_token_for_peer(402)
	bridge.ready_requested.emit(401, true)
	bridge.ready_requested.emit(402, true)
	var sim: SkirmishRoomSimulation = server.get_skirmish_simulation(room_id)
	assert_not_null(sim, "explicit team mode uses skirmish sim at 2 humans")
	if sim == null:
		return
	server.advance_server_time(0.05)
	sim.advance(0.05)
	server._on_peer_disconnected(401)
	server._on_peer_disconnected(402)
	assert_eq(server.get_pending_disconnect_count(), 2)
	assert_true(sim.is_paused())
	assert_eq(registry.get_connected_peers(room_id), [] as Array[int])
	server.advance_server_time(5.1)
	assert_eq(server.get_pending_disconnect_count(), 0, "all gone deadlines cleared")
	assert_eq(registry.get_room_count(), 0, "all-human-gone room closed")
	assert_eq(server.get_simulation_count(), 0, "simulation freed")
	assert_null(server.get_skirmish_simulation(room_id))
	_add_late_client(ctx, 403, "LateA")
	bridge.resume_session_requested.emit(403, token_a, "LateA")
	var late_a: Dictionary = _last_call(bridge, "resume_session_result", 403)
	assert_false(bool(late_a["ok"]))
	assert_eq(late_a["error_code"], ReconnectPolicy.REASON_INVALID_TOKEN)
	_add_late_client(ctx, 404, "LateB")
	bridge.resume_session_requested.emit(404, token_b, "LateB")
	assert_false(bool(_last_call(bridge, "resume_session_result", 404)["ok"]))
	assert_eq(registry.get_room_count(), 0)
	var leaks: Array[String] = _scan_for_token_leaks(bridge, [token_a, token_b])
	assert_eq(leaks, [] as Array[String])
	server.stop_server()
	await wait_physics_frames(2)
	assert_null(server.get_node_or_null("RoomSim_room_1"))
