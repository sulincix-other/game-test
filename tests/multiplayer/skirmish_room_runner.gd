extends SceneTree
## Headless ENet clients for tests/multiplayer/run_skirmish_room_test.sh.
##
## Drives real [DedicatedServerBridge], [DedicatedRoomClient] and
## [SkirmishRoomClient] instances against the real dedicated server process
## (no UI scenes). Alpha hosts a room, expands it to 4 slots, adds an AI seat,
## sets teams/nations/seed and readies; beta joins, verifies non-host settings
## rejection, readies; both receive the authoritative snapshot/event streams,
## converge on resources and the trained unit, reject forged commands, and the
## match ends by server-authoritative forfeit when beta leaves.
##
## Prints MARKER lines; exits 0 only when every check passes.

const ROOM_NAME: String = "Skirmish Arena"
const SETTINGS_SEED: int = 4242
const INVALID_COMMAND_TEXT: String = "Invalid command."

var _role: String = ""
var _address: String = "127.0.0.1"
var _port: int = 47870
var _checks: int = 0
var _failures: Array[String] = []
var _holder: Node = null
var _bridge: DedicatedServerBridge = null
var _room_client: DedicatedRoomClient = null
var _skirmish: SkirmishRoomClient = null
var _last_tick_ms: int = 0
var _events: Array[Dictionary] = []
var _feedback: Array[Dictionary] = []
var _finished: Array[Dictionary] = []
var _match_started: int = 0


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			_role = arg.trim_prefix("--role=")
		elif arg.begins_with("--address="):
			_address = arg.trim_prefix("--address=")
		elif arg.begins_with("--port="):
			_port = int(arg.trim_prefix("--port="))
	call_deferred("_run")


func _run() -> void:
	if _role != "alpha" and _role != "beta":
		print("MARKER result role=%s FAIL unknown_role" % _role)
		quit(2)
		return
	_last_tick_ms = Time.get_ticks_msec()
	_holder = Node.new()
	_holder.name = "DedicatedServer"
	root.add_child(_holder)
	_bridge = DedicatedServerBridge.new()
	_bridge.name = "Bridge"
	_holder.add_child(_bridge)
	_room_client = DedicatedRoomClient.new()
	_skirmish = SkirmishRoomClient.new()
	await process_frame
	_room_client.configure(_bridge)
	_skirmish.configure(_bridge)
	_skirmish.event_received.connect(func(event: Dictionary) -> void: _events.append(event))
	_skirmish.feedback_received.connect(func(message: String, is_error: bool) -> void:
		_feedback.append({"message": message, "is_error": is_error})
	)
	_skirmish.match_started.connect(func(_state: Dictionary, _slot: int) -> void: _match_started += 1)
	_skirmish.match_finished.connect(func(winner: int, team: int, snapshot: Dictionary) -> void:
		_finished.append({"winner": winner, "team": team, "snapshot": snapshot})
	)
	var player_name: String = "Alpha" if _role == "alpha" else "Beta"
	_check(_room_client.connect_to_server(_address, _port, player_name) == OK, "connect request")
	var welcomed := await _wait_until(
		func() -> bool: return _room_client.get_phase() == DedicatedRoomClient.Phase.IN_LOBBY,
		10000
	)
	_check(welcomed, "connected and welcomed")
	if welcomed:
		if _role == "alpha":
			await _run_alpha()
		else:
			await _run_beta()
	# Stagger client exits so the server handles each ENet disconnect cleanly.
	await _wait_ms(1800 if _role == "alpha" else 600)
	_skirmish.detach()
	_room_client.disconnect_from_server()
	await process_frame
	if _failures.is_empty():
		print("MARKER result role=%s PASS checks=%d" % [_role, _checks])
		quit(0)
		return
	for reason: String in _failures:
		print("MARKER %s FAIL %s" % [_role, reason])
	print("MARKER result role=%s FAIL checks=%d failures=%d" % [_role, _checks, _failures.size()])
	quit(1)


func _check(condition: bool, label: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(label)
		print("MARKER %s CHECK_FAIL %s" % [_role, label])
	return condition


func _tick() -> void:
	var now: int = Time.get_ticks_msec()
	var delta: float = clampf(float(now - _last_tick_ms) / 1000.0, 0.0, 0.25)
	_last_tick_ms = now
	if _room_client != null:
		_room_client.tick(delta)


func _wait_until(predicate: Callable, timeout_ms: int) -> bool:
	var deadline: int = Time.get_ticks_msec() + timeout_ms
	while true:
		_tick()
		if bool(predicate.call()):
			return true
		if Time.get_ticks_msec() >= deadline:
			return false
		await process_frame
	return false


func _wait_ms(ms: int) -> void:
	var deadline: int = Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < deadline:
		_tick()
		await process_frame


func _player_count(room: Dictionary) -> int:
	return (room.get("players", []) as Array).size()


func _settings_applied() -> bool:
	var roster: Dictionary = _skirmish.get_roster()
	if roster.is_empty() or int(roster.get("seed", -1)) != SETTINGS_SEED:
		return false
	if str(roster.get("size_id", "")) != "four":
		return false
	if str(roster.get("team_mode", "")) != "two_teams":
		return false
	var slots: Array = roster.get("slots", []) as Array
	if slots.size() < 4 or not (slots[2] is Dictionary) or not (slots[3] is Dictionary):
		return false
	if str((slots[2] as Dictionary).get("kind", "")) != "ai":
		return false
	if str((slots[3] as Dictionary).get("kind", "")) != "closed":
		return false
	return _player_count(_skirmish.get_room_state()) == 2


func _snapshot_entities() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var last: Dictionary = _skirmish.get_last_snapshot()
	for raw: Variant in last.get("entities", []) as Array:
		if raw is Dictionary:
			out.append(raw as Dictionary)
	return out


func _find_entity(owner_id: int, kind: StringName, def_id: StringName = &"", exclude: Array = []) -> Dictionary:
	for entity: Dictionary in _snapshot_entities():
		if int(entity.get("owner", 0)) != owner_id:
			continue
		if (entity.get("kind", &"") as StringName) != kind:
			continue
		if def_id != &"" and (entity.get("def_id", &"") as StringName) != def_id:
			continue
		if exclude.has(int(entity.get("id", 0))):
			continue
		return entity
	return {}


func _owned_entity_count(owner_id: int) -> int:
	var count: int = 0
	for entity: Dictionary in _snapshot_entities():
		if int(entity.get("owner", 0)) == owner_id:
			count += 1
	return count


func _event_seen(event_type: StringName, entity_id: int = 0) -> bool:
	for event: Dictionary in _events:
		if (event.get("type", &"") as StringName) != event_type:
			continue
		if entity_id > 0 and int(event.get("entity_id", 0)) != entity_id:
			continue
		return true
	return false


func _run_alpha() -> void:
	_check(_room_client.request_create_room(ROOM_NAME) == OK, "create room request")
	var joined: bool = await _wait_until(
		func() -> bool: return _skirmish.get_room_id() != "" and _skirmish.get_local_slot() == 1, 5000
	)
	_check(joined, "host joined room slot 1")
	if not joined:
		return
	print("MARKER alpha JOINED_ROOM room=%s slot=%d" % [_skirmish.get_room_id(), _skirmish.get_local_slot()])
	var second: bool = await _wait_until(
		func() -> bool: return _player_count(_skirmish.get_room_state()) >= 2, 20000
	)
	_check(second, "beta joined the room")
	if not second:
		return
	var settings: Dictionary = {
		"map_size": "four", "seed": SETTINGS_SEED, "team_mode": "two_teams",
		"slots": {
			1: {"team_id": 1, "nation_id": "nation.aurelith"},
			2: {"team_id": 2},
			3: {"kind": "ai", "team_id": 2},
			4: {"kind": "closed"},
		},
	}
	_check(_skirmish.request_settings(settings) == OK, "host settings request")
	var applied: bool = await _wait_until(_settings_applied, 5000)
	_check(applied, "room settings applied and broadcast")
	if not applied:
		return
	_check(str(_skirmish.get_room_state().get("mode", "")) == "skirmish", "room mode skirmish")
	_check(int(_skirmish.get_room_state().get("max_players", 0)) == 4, "room max_players 4")
	var roster: MatchRoster = MatchRoster.from_dict(_skirmish.get_roster())
	_check(
		roster.get_team_id(1) == 1 and roster.get_team_id(2) == 2 and roster.get_team_id(3) == 2,
		"host/beta/AI team layout 1/2/2"
	)
	print("MARKER alpha SETTINGS_APPLIED mode=skirmish size=four ai_slot=3")
	_check(_skirmish.request_ready(true) == OK, "host ready request")
	var started: bool = await _wait_until(
		func() -> bool: return _skirmish.is_in_match() and _match_started >= 1, 8000
	)
	_check(started, "match started for host")
	if not started:
		return
	print("MARKER alpha IN_MATCH slot=%d" % _skirmish.get_local_slot())
	await _run_match_alpha()


func _run_match_alpha() -> void:
	var have_initial: bool = await _wait_until(func() -> bool:
		return not _find_entity(1, &"building").is_empty() \
			and not _find_entity(1, &"unit", &"unit.worker").is_empty() \
			and not _skirmish.get_player_state(1).is_empty(), 6000)
	_check(have_initial, "initial snapshot with host town center and worker")
	if not have_initial:
		return
	var players: Dictionary = _skirmish.get_last_snapshot().get("players", {}) as Dictionary
	_check(players.has(1) and players.has(2) and players.has(3), "snapshot contains all 3 active seats")
	_check(not players.has(4), "closed seat absent from snapshot")
	var initial_ids: Array[int] = []
	for entity: Dictionary in _snapshot_entities():
		initial_ids.append(int(entity["id"]))
	var tc: Dictionary = _find_entity(1, &"building")
	var worker: Dictionary = _find_entity(1, &"unit", &"unit.worker")
	var fighter: Dictionary = _find_entity(1, &"unit", &"", [int(worker["id"])])
	var initial_p1_entities: int = _owned_entity_count(1)
	_check(not fighter.is_empty(), "host has a second unit to move")
	_check(int(_skirmish.get_player_state(1).get("wood", 0)) >= 50, "host starts with wood for a worker")
	_check(_skirmish.request_train(int(tc["id"]), &"unit.worker") > 0, "train worker command sent")
	if not fighter.is_empty():
		var dest := Vector3(float(fighter["x"]) + 3.0, 0.0, float(fighter["z"]) + 3.0)
		_check(_skirmish.request_move([int(fighter["id"])], dest) > 0, "move command sent")
	var appeared: bool = await _wait_until(func() -> bool:
		return not _find_entity(1, &"unit", &"unit.worker", initial_ids).is_empty(), 18000)
	_check(appeared, "trained worker appeared in snapshot stream")
	if not appeared:
		return
	var trained_id: int = int(_find_entity(1, &"unit", &"unit.worker", initial_ids)["id"])
	var converged: bool = await _wait_until(func() -> bool:
		return int(_skirmish.get_player_state(1).get("wood", -1)) == 150 \
			and _owned_entity_count(1) == initial_p1_entities + 1, 4000)
	_check(converged, "resource deduction and trained unit converged on host")
	_check(int(_skirmish.get_player_state(1).get("stone", -1)) == 100, "stone unchanged on host")
	_check(_event_seen(&"unit_trained", trained_id), "unit_trained event received by host")
	var trained_events: int = 0
	for event: Dictionary in _events:
		if (event["type"] as StringName) == &"unit_trained" and int(event.get("owner", 0)) == 1:
			trained_events += 1
	_check(trained_events == 1, "exactly one host training event")
	print("MARKER alpha STATE wood=%d trained_id=%d p1_entities=%d" % [
		int(_skirmish.get_player_state(1)["wood"]), trained_id, _owned_entity_count(1),
	])
	var finished_ok: bool = await _wait_until(func() -> bool: return _finished.size() >= 1, 25000)
	_check(finished_ok, "forfeit result delivered to host")
	if not finished_ok:
		return
	var result: Dictionary = _finished[0]
	_check(int(result["winner"]) == 1 and int(result["team"]) == 1, "host wins by forfeit as team 1")
	_check(_skirmish.is_match_over() and not _skirmish.is_in_match(), "host mirror marked match over")
	var final_snapshot: Dictionary = _skirmish.get_final_snapshot()
	_check(not final_snapshot.is_empty(), "final snapshot parsed")
	var final_players: Dictionary = final_snapshot.get("players", {}) as Dictionary
	_check(int((final_players.get(1, {}) as Dictionary).get("wood", -1)) == 150, "final snapshot keeps host resources")
	var final_ids: Array[int] = []
	for raw: Variant in final_snapshot.get("entities", []) as Array:
		if raw is Dictionary:
			final_ids.append(int((raw as Dictionary)["id"]))
	_check(final_ids.has(trained_id), "final snapshot includes trained worker")
	var waiting: bool = await _wait_until(
		func() -> bool: return str(_skirmish.get_room_state().get("state", "")) == "waiting", 4000
	)
	_check(waiting, "room returned to waiting after forfeit")
	_check(_skirmish.get_local_slot() == 1, "host keeps slot 1 after forfeit")
	print("MARKER alpha RESULT winner=1 team=1")


func _run_beta() -> void:
	_check(_room_client.request_refresh_rooms() == OK, "refresh rooms request")
	var listed: bool = await _wait_until(func() -> bool: return not _room_client.get_rooms().is_empty(), 5000)
	_check(listed, "beta sees room list")
	if not listed:
		return
	var room_id: String = ""
	var summary_mode: String = ""
	for raw: Variant in _room_client.get_rooms():
		if raw is Dictionary:
			var entry: Dictionary = raw as Dictionary
			if str(entry.get("name", "")) == ROOM_NAME:
				room_id = str(entry.get("room_id", ""))
				summary_mode = str(entry.get("mode", ""))
	_check(not room_id.is_empty(), "room summary present in list")
	_check(summary_mode == "duel", "fresh 2-player room summary is duel mode")
	if room_id.is_empty():
		return
	_check(_room_client.request_join_room(room_id) == OK, "join room request")
	var joined: bool = await _wait_until(
		func() -> bool: return _skirmish.get_room_id() == room_id and _skirmish.get_local_slot() == 2, 6000
	)
	_check(joined, "beta joined slot 2")
	if not joined:
		return
	print("MARKER beta JOINED_ROOM room=%s slot=%d" % [room_id, _skirmish.get_local_slot()])
	var applied: bool = await _wait_until(_settings_applied, 12000)
	_check(applied, "beta received host settings")
	if not applied:
		return
	print("MARKER beta SETTINGS_APPLIED mode=skirmish size=four ai_slot=3")
	_check(_skirmish.request_settings({"seed": 1}) == OK, "non-host settings request dispatched")
	var rejected: bool = await _wait_until(
		func() -> bool: return not _room_client.get_last_error().is_empty(), 4000
	)
	_check(rejected, "non-host settings rejected")
	_check(int(_skirmish.get_roster().get("seed", 0)) == SETTINGS_SEED, "seed unchanged by non-host request")
	_check(_skirmish.request_ready(true) == OK, "beta ready request")
	var started: bool = await _wait_until(
		func() -> bool: return _skirmish.is_in_match() and _match_started >= 1, 12000
	)
	_check(started, "match started for beta")
	if not started:
		return
	print("MARKER beta IN_MATCH slot=%d" % _skirmish.get_local_slot())
	await _run_match_beta()


func _run_match_beta() -> void:
	var have_initial: bool = await _wait_until(func() -> bool:
		return not _find_entity(1, &"building").is_empty() \
			and not _find_entity(1, &"unit", &"unit.worker").is_empty() \
			and not _find_entity(2, &"unit", &"unit.worker").is_empty(), 6000)
	_check(have_initial, "beta initial snapshot contains all seats' entities")
	if not have_initial:
		return
	var initial_ids: Array[int] = []
	for entity: Dictionary in _snapshot_entities():
		initial_ids.append(int(entity["id"]))
	var alpha_tc: Dictionary = _find_entity(1, &"building")
	var alpha_worker: Dictionary = _find_entity(1, &"unit", &"unit.worker")
	var own_worker: Dictionary = _find_entity(2, &"unit", &"unit.worker")
	var initial_p1_entities: int = _owned_entity_count(1)
	var roster: MatchRoster = MatchRoster.from_dict(_skirmish.get_roster())
	_check(roster.get_team_id(1) == 1 and roster.get_team_id(2) == 2 and roster.get_team_id(3) == 2, "beta roster teams")
	var appeared: bool = await _wait_until(func() -> bool:
		return not _find_entity(1, &"unit", &"unit.worker", initial_ids).is_empty() \
			and _owned_entity_count(1) == initial_p1_entities + 1, 18000)
	_check(appeared, "trained worker converged on beta mirror")
	if not appeared:
		return
	var trained_id: int = int(_find_entity(1, &"unit", &"unit.worker", initial_ids)["id"])
	_check(int(_skirmish.get_player_state(1).get("wood", -1)) == 150, "beta sees host wood 150")
	_check(_event_seen(&"unit_trained", trained_id), "unit_trained event received by beta")
	print("MARKER beta STATE wood=%d trained_id=%d p1_entities=%d" % [
		int(_skirmish.get_player_state(1)["wood"]), trained_id, _owned_entity_count(1),
	])
	var next_before: int = _skirmish.get_next_request_id()
	_check(
		_skirmish.send_action(&"stop", {"entity_ids": [int(alpha_worker["id"])], "player_id": 1}) == 0,
		"forged local command rejected"
	)
	_check(_skirmish.get_next_request_id() == next_before, "rejected local command consumes no request id")
	var feedback_before: int = _feedback.size()
	_bridge.rpc_id(DedicatedServerBridge.SERVER_PEER_ID, &"submit_skirmish_command", {
		"request_id": 900, "action": "stop", "entity_ids": [int(alpha_worker["id"])], "player_id": 1,
	})
	var forged_rejected: bool = await _wait_until(func() -> bool:
		return _feedback.size() > feedback_before \
			and bool((_feedback[_feedback.size() - 1] as Dictionary)["is_error"]), 4000)
	_check(forged_rejected, "forged command rejected with error feedback")
	if forged_rejected:
		var last: Dictionary = _feedback[_feedback.size() - 1]
		_check(String(last["message"]) == INVALID_COMMAND_TEXT, "forged command error message")
	var forge_train_req: int = _skirmish.request_train(int(alpha_tc["id"]), &"unit.worker")
	_check(forge_train_req > 0, "forged ownership command dispatched")
	var stop_req: int = _skirmish.request_stop([int(own_worker["id"])])
	_check(stop_req > 0 and stop_req > forge_train_req, "valid command keeps monotonic request id")
	await _wait_ms(400)
	_check(int(_skirmish.get_player_state(1).get("wood", -1)) == 150, "forged train did not spend host resources")
	_check(_owned_entity_count(1) == initial_p1_entities + 1, "forged train spawned nothing")
	_check(_skirmish.request_leave() == OK, "beta leave request")
	var left: bool = await _wait_until(
		func() -> bool: return _skirmish.get_room_id().is_empty() and not _skirmish.is_in_match(), 5000
	)
	_check(left, "beta mirror cleared after leaving")
	_check(_room_client.get_phase() == DedicatedRoomClient.Phase.IN_LOBBY, "transport client returned to lobby phase")
	print("MARKER beta LEFT")
