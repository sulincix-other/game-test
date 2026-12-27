class_name SkirmishRoomClient
extends RefCounted
## Client-side skirmish room endpoint and headless mirror state.
##
## Companion to [DedicatedRoomClient] (which owns the ENet transport, lobby
## phase, reconnect token and chat): this helper understands the skirmish
## subset of the room protocol — room roster/state, host settings requests,
## monotonic command intents, validated [SkirmishSnapshot] streams, reliable
## event batches, pause/resume and AI-takeover notifications. It never trusts
## or predicts gameplay outcomes: everything it exposes comes from server RPCs.

signal room_changed(room_state: Dictionary)
signal roster_changed(roster: Dictionary)
signal match_started(room_state: Dictionary, local_slot: int)
signal snapshot_accepted(parsed_snapshot: Dictionary)
signal event_received(event: Dictionary)
signal feedback_received(message: String, is_error: bool)
signal match_finished(winner_player_id: int, winner_team_id: int, final_snapshot: Dictionary)
signal pause_changed(paused: bool, pause_state: Dictionary)
signal resumed(room_state: Dictionary)
signal resume_result(ok: bool, error_code: StringName, message: String)
signal local_ai_takeover(slot: int, ai_name: String)

var _bridge: DedicatedServerBridge = null
var _room_state: Dictionary = {}
var _roster: Dictionary = {}
var _local_slot: int = 0
var _in_match: bool = false
var _match_over: bool = false
var _paused: bool = false
var _pause_state: Dictionary = {}
var _last_snapshot_seq: int = 0
var _last_snapshot: Dictionary = {}
var _last_event_seq: int = 0
var _queued_events: Array[Dictionary] = []
var _winner_player_id: int = -1
var _winner_team_id: int = 0
var _final_snapshot: Dictionary = {}
var _next_request_id: int = 0
var _last_feedback_message: String = ""
var _last_feedback_error: bool = false
var _feedback_count: int = 0
var _local_ai_slot: int = 0
var _ai_takeover_name: String = ""


## Wires this helper to the scene's bridge node (must be inside the tree).
func configure(bridge: DedicatedServerBridge) -> void:
	if _bridge != null:
		detach()
	_bridge = bridge
	if _bridge == null:
		return
	_bridge.room_joined_received.connect(_on_room_joined_received)
	_bridge.room_updated_received.connect(_on_room_updated_received)
	_bridge.match_starting_received.connect(_on_match_starting_received)
	_bridge.match_started_received.connect(_on_match_started_received)
	_bridge.room_left_received.connect(_on_room_left_received)
	_bridge.room_closed_received.connect(_on_room_closed_received)
	_bridge.snapshot_received.connect(_on_snapshot_received)
	_bridge.skirmish_events_received.connect(_on_skirmish_events)
	_bridge.match_ended_received.connect(_on_match_ended_received)
	_bridge.feedback_received.connect(_on_feedback_received)
	_bridge.match_paused_received.connect(_on_match_paused_received)
	_bridge.match_resumed_received.connect(_on_match_resumed_received)
	_bridge.player_replaced_by_ai_received.connect(_on_player_replaced_by_ai_received)
	_bridge.resume_session_result_received.connect(_on_resume_session_result_received)


## Disconnects bridge signals; safe to call multiple times.
func detach() -> void:
	if _bridge == null or not is_instance_valid(_bridge):
		_bridge = null
		return
	var pairs: Array = [
		[&"room_joined_received", _on_room_joined_received],
		[&"room_updated_received", _on_room_updated_received],
		[&"match_starting_received", _on_match_starting_received],
		[&"match_started_received", _on_match_started_received],
		[&"room_left_received", _on_room_left_received],
		[&"room_closed_received", _on_room_closed_received],
		[&"snapshot_received", _on_snapshot_received],
		[&"skirmish_events_received", _on_skirmish_events],
		[&"match_ended_received", _on_match_ended_received],
		[&"feedback_received", _on_feedback_received],
		[&"match_paused_received", _on_match_paused_received],
		[&"match_resumed_received", _on_match_resumed_received],
		[&"player_replaced_by_ai_received", _on_player_replaced_by_ai_received],
		[&"resume_session_result_received", _on_resume_session_result_received],
	]
	for pair: Variant in pairs:
		var entry: Array = pair as Array
		var sig: StringName = entry[0] as StringName
		var cb: Callable = entry[1] as Callable
		if _bridge.is_connected(sig, cb):
			_bridge.disconnect(sig, cb)
	_bridge = null


func is_configured() -> bool:
	return _bridge != null and is_instance_valid(_bridge)


# --- Requests ------------------------------------------------------------------

## Host-only: sends a room settings change (map size, seed, teams, AI slots,
## nations, open/closed slots). Non-host requests are rejected by the server.
func request_settings(settings: Dictionary) -> Error:
	if not _bridge_active():
		return ERR_UNCONFIGURED
	return _bridge.request_room_settings(settings)


func request_ready(ready: bool) -> Error:
	if not _bridge_active():
		return ERR_UNCONFIGURED
	return _bridge.request_set_ready(ready)


func request_leave() -> Error:
	if not _bridge_active():
		return ERR_UNCONFIGURED
	return _bridge.request_leave_room()


## Builds, validates and sends one command intent with the next monotonic
## request id. Returns the request id on success or 0 when rejected locally.
func send_action(action: StringName, params: Dictionary = {}) -> int:
	if not can_issue_commands():
		return 0
	var candidate_id: int = _next_request_id + 1
	var request: Dictionary = params.duplicate(true)
	request["request_id"] = candidate_id
	request["action"] = action
	var safe: Dictionary = SkirmishBridgeSanitizer.sanitize_command(request)
	if safe.is_empty():
		return 0
	_next_request_id = candidate_id
	var error: Error = _bridge.request_skirmish_command(safe)
	return candidate_id if error == OK else 0


func request_move(entity_ids: Array, destination: Vector3) -> int:
	return send_action(&"move", {"entity_ids": entity_ids, "destination": destination})


func request_stop(entity_ids: Array) -> int:
	return send_action(&"stop", {"entity_ids": entity_ids})


func request_attack(unit_ids: Array, target_entity_id: int) -> int:
	return send_action(&"attack", {"unit_ids": unit_ids, "target_entity_id": target_entity_id})


func request_gather(worker_ids: Array, node_entity_id: int) -> int:
	return send_action(&"gather", {"worker_ids": worker_ids, "node_entity_id": node_entity_id})


func request_build(worker_ids: Array, building_id: StringName, position: Vector3) -> int:
	return send_action(&"build", {
		"worker_ids": worker_ids, "building_id": building_id, "position": position,
	})


func request_train(building_entity_id: int, unit_id: StringName) -> int:
	return send_action(&"train", {"building_entity_id": building_entity_id, "unit_id": unit_id})


func request_research(tech_id: StringName) -> int:
	return send_action(&"research", {"tech_id": tech_id})


func request_advance_age() -> int:
	return send_action(&"advance_age", {})


# --- Mirror state getters ------------------------------------------------------

func is_in_match() -> bool:
	return _in_match


func can_issue_commands() -> bool:
	if not _bridge_active() or not _bridge.is_connected_client():
		return false
	if not _in_match or _match_over or _paused:
		return false
	if _local_slot <= 0 or _local_ai_slot == _local_slot:
		return false
	return true


func get_room_state() -> Dictionary:
	return _room_state.duplicate(true)


func get_room_id() -> String:
	return String(_room_state.get("room_id", ""))


func get_local_slot() -> int:
	return _local_slot


func get_local_peer_id() -> int:
	if not _bridge_active() or not _bridge.is_connected_client():
		return 0
	return _bridge.multiplayer.get_unique_id()


func get_roster() -> Dictionary:
	return _roster.duplicate(true)


func is_host() -> bool:
	if _room_state.is_empty():
		return false
	var peer_id: int = get_local_peer_id()
	return peer_id > 0 and peer_id == int(_room_state.get("host_peer_id", 0))


func get_next_request_id() -> int:
	return _next_request_id + 1


func get_last_snapshot() -> Dictionary:
	return _last_snapshot.duplicate(true)


func get_last_snapshot_seq() -> int:
	return _last_snapshot_seq


func get_last_snapshot_tick() -> int:
	return int(_last_snapshot.get("tick", -1))


func get_last_snapshot_elapsed() -> float:
	return float(_last_snapshot.get("elapsed", 0.0))


func get_player_state(player_id: int) -> Dictionary:
	var players: Dictionary = _last_snapshot.get("players", {}) as Dictionary
	if not players.has(player_id):
		return {}
	return (players[player_id] as Dictionary).duplicate(true)


func get_entity_state(entity_id: int) -> Dictionary:
	for raw: Variant in _last_snapshot.get("entities", []) as Array:
		var entry: Dictionary = raw as Dictionary
		if int(entry.get("id", 0)) == entity_id:
			return entry.duplicate(true)
	return {}


func get_entity_count() -> int:
	return (_last_snapshot.get("entities", []) as Array).size()


## Returns queued reliable events (FIFO, copies) and clears the queue.
func take_events() -> Array[Dictionary]:
	var drained: Array[Dictionary] = _queued_events.duplicate(true)
	_queued_events.clear()
	return drained


func get_queued_event_count() -> int:
	return _queued_events.size()


func is_paused() -> bool:
	return _paused


func get_pause_state() -> Dictionary:
	return _pause_state.duplicate(true)


func is_match_over() -> bool:
	return _match_over


func get_winner_player_id() -> int:
	return _winner_player_id


func get_winner_team_id() -> int:
	return _winner_team_id


func get_final_snapshot() -> Dictionary:
	return _final_snapshot.duplicate(true)


func get_last_feedback() -> Dictionary:
	return {
		"message": _last_feedback_message, "is_error": _last_feedback_error,
		"count": _feedback_count,
	}


func is_local_ai_taken_over() -> bool:
	return _local_slot > 0 and _local_ai_slot == _local_slot


func get_ai_takeover_name() -> String:
	return _ai_takeover_name


# --- Bridge handlers -----------------------------------------------------------

func _bridge_active() -> bool:
	return _bridge != null and is_instance_valid(_bridge) and _bridge.is_inside_tree()


func _apply_room_state(room_state: Dictionary) -> void:
	_room_state = room_state.duplicate(true)
	_roster = (_room_state.get("roster", {}) as Dictionary).duplicate(true)
	roster_changed.emit(_roster.duplicate(true))
	room_changed.emit(_room_state.duplicate(true))


func _reset_match_state() -> void:
	_last_snapshot_seq = 0
	_last_snapshot = {}
	_last_event_seq = 0
	_queued_events.clear()
	_match_over = false
	_paused = false
	_pause_state = {}
	_winner_player_id = -1
	_winner_team_id = 0
	_final_snapshot = {}
	_local_ai_slot = 0
	_ai_takeover_name = ""


func _on_room_joined_received(room_state: Dictionary, assigned_slot: int) -> void:
	_local_slot = assigned_slot
	_in_match = false
	_apply_room_state(room_state)


func _on_room_updated_received(room_state: Dictionary) -> void:
	_apply_room_state(room_state)


func _on_match_starting_received(room_state: Dictionary) -> void:
	_apply_room_state(room_state)


func _on_match_started_received(assigned_slot: int, room_state: Dictionary) -> void:
	_local_slot = assigned_slot
	_reset_match_state()
	_in_match = true
	_apply_room_state(room_state)
	match_started.emit(_room_state.duplicate(true), _local_slot)


func _on_room_left_received(_reason: StringName) -> void:
	_clear_room()


func _on_room_closed_received(_reason: StringName) -> void:
	_clear_room()


func _clear_room() -> void:
	_room_state = {}
	_roster = {}
	_local_slot = 0
	_in_match = false
	_reset_match_state()
	roster_changed.emit({})
	room_changed.emit({})


func _on_snapshot_received(room_id: String, snapshot: Dictionary) -> void:
	var accepted: Dictionary = _accept_snapshot(room_id, snapshot)
	if accepted.is_empty():
		return
	snapshot_accepted.emit(accepted.duplicate(true))


## Validates room id + strictly increasing seq via [SkirmishSnapshot.parse].
func _accept_snapshot(room_id: String, snapshot: Dictionary) -> Dictionary:
	if not _in_match and not _match_over:
		return {}
	var expected_room: String = get_room_id()
	if expected_room.is_empty() or room_id != expected_room:
		return {}
	var parsed: Dictionary = SkirmishSnapshot.parse(snapshot)
	if parsed.is_empty():
		return {}
	var seq: int = int(parsed["seq"])
	if seq <= _last_snapshot_seq:
		return {}
	_last_snapshot_seq = seq
	_last_snapshot = parsed
	return parsed


func _on_skirmish_events(events: Array) -> void:
	for raw: Variant in events:
		var event: Dictionary = SkirmishSnapshot.sanitize_event(raw)
		if event.is_empty():
			continue
		var seq: int = int(event["seq"])
		if seq <= _last_event_seq:
			continue
		_last_event_seq = seq
		_queued_events.append(event)
		event_received.emit(event.duplicate(true))


func _on_match_ended_received(winner_slot: int, final_snapshot: Dictionary) -> void:
	_in_match = false
	_match_over = true
	_paused = false
	_pause_state = {}
	_winner_player_id = winner_slot
	var parsed_final: Dictionary = SkirmishSnapshot.parse(final_snapshot)
	_final_snapshot = parsed_final if not parsed_final.is_empty() else final_snapshot.duplicate(true)
	_winner_team_id = 0
	if winner_slot > 0:
		if not parsed_final.is_empty():
			_winner_team_id = int(parsed_final.get("winner_team_id", 0))
		if _winner_team_id <= 0 and not _roster.is_empty():
			_winner_team_id = MatchRoster.from_dict(_roster).get_team_id(winner_slot)
	match_finished.emit(_winner_player_id, _winner_team_id, _final_snapshot.duplicate(true))


func _on_feedback_received(message: String, is_error: bool) -> void:
	_last_feedback_message = message
	_last_feedback_error = is_error
	_feedback_count += 1
	feedback_received.emit(message, is_error)


func _on_match_paused_received(pause_state: Dictionary) -> void:
	_pause_state = pause_state.duplicate(true)
	_paused = bool(_pause_state.get("paused", false))
	pause_changed.emit(_paused, _pause_state.duplicate(true))


func _on_match_resumed_received(room_state: Dictionary) -> void:
	_paused = false
	_pause_state = {"paused": false, "players": [], "min_remaining_ms": 0, "label": ""}
	_apply_room_state(room_state)
	pause_changed.emit(false, _pause_state.duplicate(true))
	resumed.emit(_room_state.duplicate(true))


func _on_player_replaced_by_ai_received(slot: int, player_name: String) -> void:
	if slot > 0 and slot == _local_slot:
		_local_ai_slot = slot
		_ai_takeover_name = player_name
	local_ai_takeover.emit(slot, player_name)


func _on_resume_session_result_received(ok: bool, room_state: Dictionary, assigned_slot: int, snapshot: Dictionary, error_code: StringName, message: String) -> void:
	if not ok:
		_last_feedback_message = message
		_last_feedback_error = true
		_feedback_count += 1
		resume_result.emit(false, error_code, message)
		return
	_local_slot = assigned_slot
	_apply_room_state(room_state)
	_in_match = (room_state.get("state", &"") as StringName) == &"in_match"
	_paused = false
	_pause_state = {}
	if _in_match and not snapshot.is_empty():
		var parsed: Dictionary = _accept_snapshot(get_room_id(), snapshot)
		if not parsed.is_empty():
			snapshot_accepted.emit(parsed.duplicate(true))
	resume_result.emit(true, &"", "")
