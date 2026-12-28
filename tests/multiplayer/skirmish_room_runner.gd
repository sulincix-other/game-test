extends SceneTree
## Headless cross-play transport clients (WebSocket TCP default, ENet UDP when
## WARS_OF_ZURNA_TRANSPORT=enet) for tests/multiplayer/run_skirmish_room_test.sh.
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
var _saw_enemy_one: bool = false
var _pause_events: Array[bool] = []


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
	if _role != "alpha" and _role != "beta" and _role != "gamma":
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
	_skirmish.snapshot_accepted.connect(func(snapshot: Dictionary) -> void:
		for raw: Variant in snapshot.get("entities", []) as Array:
			if int((raw as Dictionary).get("owner", 0)) == 1:
				_saw_enemy_one = true
	)
	_skirmish.pause_changed.connect(func(paused: bool, _state: Dictionary) -> void:
		_pause_events.append(paused)
	)
	var player_name: String = "Alpha" if _role == "alpha" else ("Beta" if _role == "beta" else "Gamma")
	_check(_room_client.connect_to_server(_address, _port, player_name) == OK, "connect request")
	var welcomed := await _wait_until(
		func() -> bool: return _room_client.get_phase() == DedicatedRoomClient.Phase.IN_LOBBY,
		10000
	)
	_check(welcomed, "connected and welcomed")
	if welcomed:
		print("MARKER %s TRANSPORT %s" % [_role, _room_client.get_transport()])
		if _role == "alpha":
			await _run_alpha()
		elif _role == "beta":
			await _run_beta()
		else:
			await _run_gamma()
	# Stagger client exits so the server handles each transport disconnect cleanly
	# (gamma stays longest so the server's final room-list broadcast has no
	# already-closed peer targets).
	await _wait_ms(3200 if _role == "gamma" else (1800 if _role == "alpha" else 600))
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


## Core economy wallet only (population/age/research meta changes every tick
## and must not be mistaken for resource spending in forged-command checks).
func _core_wallet(player_id: int) -> Dictionary:
	var state: Dictionary = _skirmish.get_player_state(player_id)
	var out: Dictionary = {}
	for key: String in ["wood", "stone", "gold", "food", "age", "score", "eliminated"]:
		out[key] = state.get(key, null)
	return out


func _settings_expanded() -> bool:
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
	if str((slots[3] as Dictionary).get("kind", "")) != "closed":
		return false
	if str((slots[2] as Dictionary).get("kind", "")) == "closed":
		return false
	var options: Dictionary = _skirmish.get_room_state().get("match_options", {}) as Dictionary
	if not bool(options.get("fog_of_war_enabled", false)):
		return false
	if not bool(options.get("heroes_enabled", false)):
		return false
	if str(options.get("starting_age_id", "")) != "age.outpost":
		return false
	return int(_skirmish.get_room_state().get("max_players", 0)) == 4


func _settings_applied() -> bool:
	if not _settings_expanded():
		return false
	var roster: Dictionary = _skirmish.get_roster()
	var slots: Array = roster.get("slots", []) as Array
	if str((slots[2] as Dictionary).get("kind", "")) != "human":
		return false
	if int((slots[2] as Dictionary).get("team_id", 0)) != 2:
		return false
	return _player_count(_skirmish.get_room_state()) == 3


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


func _find_hero(owner_id: int) -> Dictionary:
	for entity: Dictionary in _snapshot_entities():
		if int(entity.get("owner", 0)) != owner_id:
			continue
		if String(entity.get("def_id", "")).begins_with("hero."):
			return entity
	return {}


func _nearest_resource_node(origin: Vector3, kinds: Array[StringName]) -> Dictionary:
	var best: Dictionary = {}
	var best_distance: float = INF
	for raw: Variant in _skirmish.get_resource_nodes():
		var node: Dictionary = raw as Dictionary
		if not kinds.has(node.get("kind", &"") as StringName):
			continue
		var dx: float = float(node.get("x", 0.0)) - origin.x
		var dz: float = float(node.get("z", 0.0)) - origin.z
		var distance: float = dx * dx + dz * dz
		if distance < best_distance:
			best_distance = distance
			best = node
	return best


func _drop_transport(client: DedicatedRoomClient) -> bool:
	if client == null or client.get_bridge() == null:
		return false
	var multiplayer: MultiplayerAPI = client.get_bridge().multiplayer
	if multiplayer == null or not multiplayer.has_multiplayer_peer():
		return false
	var peer: MultiplayerPeer = multiplayer.multiplayer_peer
	if peer == null:
		return false
	peer.close()
	return true


func _event_count(event_type: StringName, owner_id: int = -1) -> int:
	var count: int = 0
	for event: Dictionary in _events:
		if (event.get("type", &"") as StringName) != event_type:
			continue
		if owner_id >= 0 and int(event.get("owner", -1)) != owner_id:
			continue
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
		"fog_of_war_enabled": true, "heroes_enabled": true,
		"starting_age_id": "age.outpost", "auto_attack_enabled": false,
		"territory_enabled": false,
		"slots": {
			1: {"team_id": 1, "nation_id": "nation.aurelith"},
			2: {"team_id": 2},
			4: {"kind": "closed"},
		},
	}
	_check(_skirmish.request_settings(settings) == OK, "host settings request")
	var expanded: bool = await _wait_until(_settings_expanded, 5000)
	_check(expanded, "room expanded to four seats and options broadcast")
	if not expanded:
		return
	var third: bool = await _wait_until(
		func() -> bool: return _player_count(_skirmish.get_room_state()) == 3, 25000
	)
	_check(third, "gamma joined slot 3")
	if not third:
		return
	_check(_skirmish.request_settings({"slots": {3: {"team_id": 2}}}) == OK, "host team settings request")
	var applied: bool = await _wait_until(_settings_applied, 5000)
	_check(applied, "room settings applied and broadcast")
	if not applied:
		return
	_check(str(_skirmish.get_room_state().get("mode", "")) == "skirmish", "room mode skirmish")
	_check(int(_skirmish.get_room_state().get("max_players", 0)) == 4, "room max_players 4")
	var roster: MatchRoster = MatchRoster.from_dict(_skirmish.get_roster())
	_check(
		roster.get_team_id(1) == 1 and roster.get_team_id(2) == 2 and roster.get_team_id(3) == 2,
		"host/beta/gamma team layout 1/2/2"
	)
	print("MARKER alpha SETTINGS_APPLIED mode=skirmish size=four gamma_slot=3")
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
		return not _find_entity(1, &"building").is_empty() 			and not _find_entity(1, &"unit", &"unit.worker").is_empty() 			and not _find_hero(1).is_empty() 			and not _skirmish.get_player_state(1).is_empty(), 8000)
	_check(have_initial, "initial snapshot with host town center, worker and hero")
	if not have_initial:
		return
	var players: Dictionary = _skirmish.get_last_snapshot().get("players", {}) as Dictionary
	_check(players.has(1) and players.has(2) and players.has(3), "snapshot contains all 3 active seats")
	_check(not players.has(4), "closed seat absent from snapshot")
	_check(_skirmish.get_viewer_slot() == 1, "compact frame viewer slot is 1")
	var initial_ids: Array[int] = []
	for entity: Dictionary in _snapshot_entities():
		initial_ids.append(int(entity["id"]))
	var tc: Dictionary = _find_entity(1, &"building")
	var worker: Dictionary = _find_entity(1, &"unit", &"unit.worker")
	var hero: Dictionary = _find_hero(1)
	var initial_p1_entities: int = _owned_entity_count(1)
	_check(int(_skirmish.get_player_state(1).get("wood", 0)) >= 50, "host starts with wood for a worker")
	# Hero mount toggle intent (heroes_enabled from host settings).
	var mount_req: int = _skirmish.request_hero_toggle_mount(int(hero["id"]))
	_check(mount_req > 0, "hero toggle mount command sent")
	var mounted: bool = await _wait_until(func() -> bool: return _event_count(&"hero_mount_changed", 1) >= 1, 4000)
	_check(mounted, "hero_mount_changed event received by host")
	if mounted:
		print("MARKER alpha HERO_MOUNTED")
	# Move + gather intents.
	var wallet_before_train: Dictionary = _core_wallet(1)
	_check(_skirmish.request_train(int(tc["id"]), &"unit.worker") > 0, "train worker command sent")
	var worker_pos := Vector3(float(worker["x"]), 0.0, float(worker["z"]))
	var dest: Vector3 = worker_pos + Vector3(2.0, 0.0, 1.0)
	_check(_skirmish.request_move([int(worker["id"])], dest) > 0, "move command sent")
	var gather_node: Dictionary = _nearest_resource_node(
		Vector3(float(tc["x"]), 0.0, float(tc["z"])), [&"tree", &"wood", &"berry"] as Array[StringName]
	)
	_check(not gather_node.is_empty(), "explored resource nodes streamed to host")
	if not gather_node.is_empty():
		_check(_skirmish.request_gather([int(worker["id"])], int(gather_node["id"])) > 0, "gather command sent")
		var gathering: bool = await _wait_until(func() -> bool:
			var entry: Dictionary = _skirmish.get_entity_state(int(worker["id"]))
			return not entry.is_empty() and (entry.get("state", &"idle") as StringName) != &"idle", 4000)
		_check(gathering, "gather intent applied to worker task in snapshot stream")
	var appeared: bool = await _wait_until(func() -> bool:
		return not _find_entity(1, &"unit", &"unit.worker", initial_ids).is_empty(), 20000)
	_check(appeared, "trained worker appeared in snapshot stream")
	if not appeared:
		return
	var trained_id: int = int(_find_entity(1, &"unit", &"unit.worker", initial_ids)["id"])
	var converged: bool = await _wait_until(func() -> bool:
		return _core_wallet(1) != wallet_before_train \
			and _owned_entity_count(1) == initial_p1_entities + 1, 4000)
	_check(converged, "nation worker cost deducted and trained unit converged on host")
	_check(_event_seen(&"unit_trained", trained_id), "unit_trained event received by host")
	_check(_event_count(&"unit_trained", 1) == 1, "exactly one host training event")
	var stats: Dictionary = _skirmish.get_sync_stats()
	_check(int(stats.get("keyframes", 0)) >= 1, "host received keyframes")
	_check(int(stats.get("deltas", 0)) >= 1, "host received deltas after ack")
	_check(int(stats.get("max_frame_bytes", 99999)) <= SkirmishWire.MAX_FRAME_BYTES, "host compact frames within MTU chunk budget")
	_check(int(stats.get("resync_requests", 0)) == 0, "host stream needed no resync")
	_check(_skirmish.get_resource_node_count() > 0, "host mirror tracks explored resource nodes")
	print("MARKER alpha SYNC keyframes=%d deltas=%d max_frame=%d resources=%d" % [
		int(stats.get("keyframes", 0)), int(stats.get("deltas", 0)),
		int(stats.get("max_frame_bytes", 0)), _skirmish.get_resource_node_count(),
	])
	var state_age: StringName = _skirmish.get_player_state(1).get("age", &"") as StringName
	print("MARKER alpha STATE seed=%d age=%s" % [int(_skirmish.get_roster().get("seed", -1)), String(state_age)])
	# Beta's reconnect briefly pauses the room; alpha must see pause + resume.
	var pause_seen: bool = await _wait_until(func() -> bool:
		return _pause_events.has(true) and _pause_events.has(false), 15000)
	_check(pause_seen, "host observed pause and resume around beta reconnect")
	var finished_ok: bool = await _wait_until(func() -> bool: return _finished.size() >= 1, 30000)
	_check(finished_ok, "forfeit result delivered to host")
	if not finished_ok:
		return
	var result: Dictionary = _finished[0]
	_check(int(result["winner"]) == 1 and int(result["team"]) == 1, "host wins by forfeit as team 1")
	_check(_skirmish.is_match_over() and not _skirmish.is_in_match(), "host mirror marked match over")
	var final_snapshot: Dictionary = _skirmish.get_final_snapshot()
	_check(not final_snapshot.is_empty(), "final snapshot parsed")
	var final_players: Dictionary = final_snapshot.get("players", {}) as Dictionary
	_check(final_players.has(1) and final_players.has(2), "final snapshot keeps global player entries")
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
	_check(summary_mode == "skirmish", "fresh 2-player room summary is skirmish mode")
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
	print("MARKER beta SETTINGS_APPLIED mode=skirmish size=four gamma_slot=3")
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
		return not _find_entity(2, &"building").is_empty() 			and not _find_entity(2, &"unit", &"unit.worker").is_empty() 			and not _find_entity(3, &"building").is_empty(), 8000)
	_check(have_initial, "beta initial snapshot contains own and allied AI entities")
	if not have_initial:
		return
	await _wait_ms(800)
	_check(_find_entity(1, &"building").is_empty() and _find_entity(1, &"unit").is_empty(), "fog hides enemy slot-1 entities from beta mirror")
	_check(not _saw_enemy_one, "beta never received slot-1 entities in snapshot stream")
	if not _saw_enemy_one:
		print("MARKER beta FOG_HIDDEN")
	var players: Dictionary = _skirmish.get_last_snapshot().get("players", {}) as Dictionary
	_check(players.has(1) and players.has(2) and players.has(3), "beta receives global economy/score for all seats")
	var own_worker: Dictionary = _find_entity(2, &"unit", &"unit.worker")
	var ai_tc: Dictionary = _find_entity(3, &"building")
	var roster: MatchRoster = MatchRoster.from_dict(_skirmish.get_roster())
	_check(roster.get_team_id(1) == 1 and roster.get_team_id(2) == 2 and roster.get_team_id(3) == 2, "beta roster teams")
	await _wait_ms(700)
	var host_wallet: Dictionary = _skirmish.get_player_state(1)
	_check(
		not host_wallet.is_empty() and host_wallet.has("wood") and host_wallet.has("age") and host_wallet.has("score"),
		"beta sees host economy/age/score through global player state"
	)
	_check(_event_count(&"unit_trained", 1) == 0, "enemy unit_trained event filtered under fog")
	_check(_find_entity(1, &"unit", &"unit.worker").is_empty(), "host trained worker stays hidden from beta")
	var stats_before: Dictionary = _skirmish.get_sync_stats()
	_check(int(stats_before.get("keyframes", 0)) >= 1 and int(stats_before.get("deltas", 0)) >= 1, "beta received keyframe + delta frames")
	_check(int(stats_before.get("max_frame_bytes", 99999)) <= SkirmishWire.MAX_FRAME_BYTES, "beta compact frames within MTU chunk budget")
	_check(_skirmish.get_viewer_slot() == 2, "beta frame viewer slot is 2")
	var state_age: StringName = _skirmish.get_player_state(1).get("age", &"") as StringName
	print("MARKER beta STATE seed=%d age=%s" % [int(_skirmish.get_roster().get("seed", -1)), String(state_age)])
	# Forged commands: local extra key, raw RPC with player_id, valid-schema ownership forgery.
	var next_before: int = _skirmish.get_next_request_id()
	_check(
		_skirmish.send_action(&"stop", {"entity_ids": [int(own_worker["id"])], "player_id": 1}) == 0,
		"forged local command rejected"
	)
	_check(_skirmish.get_next_request_id() == next_before, "rejected local command consumes no request id")
	var feedback_before: int = _feedback.size()
	_bridge.rpc_id(DedicatedServerBridge.SERVER_PEER_ID, &"submit_skirmish_command", {
		"request_id": 900, "action": "stop", "entity_ids": [int(own_worker["id"])], "player_id": 1,
	})
	var forged_rejected: bool = await _wait_until(func() -> bool:
		return _feedback.size() > feedback_before 			and bool((_feedback[_feedback.size() - 1] as Dictionary)["is_error"]), 4000)
	_check(forged_rejected, "forged command rejected with error feedback")
	if forged_rejected:
		var last: Dictionary = _feedback[_feedback.size() - 1]
		_check(String(last["message"]) == INVALID_COMMAND_TEXT, "forged command error message")
	# Gamma (ally, slot 3) may be auto-reconnecting right now, which pauses the
	# room; commands are rejected locally while paused, so wait for resume.
	var unpaused: bool = await _wait_until(func() -> bool:
		return not _skirmish.is_paused() and _skirmish.can_issue_commands(), 10000)
	_check(unpaused, "beta unpaused and command-ready before forged command checks")
	var own_wallet_before: Dictionary = _core_wallet(2)
	var host_wallet_before: Dictionary = _core_wallet(1)
	var own_entities_before: int = _owned_entity_count(2)
	var forge_train_req: int = _skirmish.request_train(int(ai_tc["id"]), &"unit.worker")
	_check(forge_train_req > 0, "forged ownership command dispatched")
	var stop_req: int = _skirmish.request_stop([int(own_worker["id"])])
	_check(stop_req > 0 and stop_req > forge_train_req, "valid command keeps monotonic request id")
	await _wait_ms(500)
	_check(_core_wallet(2) == own_wallet_before, "forged train did not spend beta resources")
	_check(_owned_entity_count(2) == own_entities_before, "forged train spawned nothing for beta")
	_check(_core_wallet(1) == host_wallet_before, "forged train did not spend host resources")
	# Reconnect: abrupt transport drop -> auto-reconnect -> fog-filtered legacy resume snapshot + compact stream resumes.
	await _wait_ms(300)
	var seq_before: int = _skirmish.get_last_snapshot_seq()
	var before_reconnect: Dictionary = _skirmish.get_sync_stats()
	_check(_drop_transport(_room_client), "beta closes transport peer abruptly")
	var reconnecting: bool = await _wait_until(func() -> bool: return _room_client.is_reconnecting(), 5000)
	_check(reconnecting, "beta client enters auto-reconnect")
	var resumed: bool = await _wait_until(func() -> bool:
		return not _room_client.is_reconnecting() 			and _room_client.get_resume_status() == &"resumed" 			and _skirmish.is_in_match() 			and _skirmish.get_last_snapshot_seq() > seq_before 			and int(_skirmish.get_sync_stats().get("legacy_frames", 0)) > int(before_reconnect.get("legacy_frames", 0)), 14000)
	_check(resumed, "beta auto-reconnects and applies filtered full resume snapshot")
	if resumed:
		var post_resume: bool = await _wait_until(func() -> bool:
			return not _skirmish.is_paused() and _skirmish.can_issue_commands() 				and int(_skirmish.get_sync_stats().get("keyframes", 0)) > int(before_reconnect.get("keyframes", 0)), 5000)
		_check(post_resume, "beta compact stream resumes with a keyframe after reconnect")
		_check(_skirmish.get_local_slot() == 2, "beta resumed same slot 2")
		_check(_find_entity(1, &"unit").is_empty() and _find_entity(1, &"building").is_empty(), "beta post-reconnect state stays fog-filtered")
		_check(not _saw_enemy_one, "beta never saw slot-1 entities across reconnect")
		if post_resume:
			print("MARKER beta RECONNECTED seq=%d" % _skirmish.get_last_snapshot_seq())
	# Rate limit: burst commands until the server sends slow-down feedback.
	await _wait_ms(1100)
	var burst_sent: int = 0
	for _index: int in range(28):
		if _skirmish.request_stop([int(own_worker["id"])]) > 0:
			burst_sent += 1
	var throttled: bool = await _wait_until(func() -> bool:
		for entry: Dictionary in _feedback:
			if String(entry.get("message", "")) == "Too many commands - slow down.":
				return true
		return false, 5000)
	_check(burst_sent >= 20, "burst commands dispatched with monotonic ids")
	_check(throttled, "rate limiter rejects burst with slow-down feedback")
	if throttled:
		print("MARKER beta RATE_LIMITED")
	# Stay seated past alpha's 8 s worker training (the trained enemy worker is
	# hidden by fog, so beta waits on wall clock rather than snapshot state).
	await _wait_ms(9500)
	_check(_find_entity(1, &"unit", &"unit.worker").is_empty(), "trained enemy worker stays hidden after completion")
	_check(_event_count(&"unit_trained", 1) == 0, "completed enemy training event still filtered")
	_check(_skirmish.can_issue_commands(), "beta can still issue commands before leaving")
	_check(_skirmish.request_leave() == OK, "beta leave request")
	var left: bool = await _wait_until(
		func() -> bool: return _skirmish.get_room_id().is_empty() and not _skirmish.is_in_match(), 5000
	)
	_check(left, "beta mirror cleared after leaving")
	_check(_room_client.get_phase() == DedicatedRoomClient.Phase.IN_LOBBY, "transport client returned to lobby phase")
	print("MARKER beta LEFT")


func _run_gamma() -> void:
	# Wait for alpha's 4-seat expansion, then join slot 3 (throttled room refresh).
	var deadline: int = Time.get_ticks_msec() + 25000
	var room_id: String = ""
	while Time.get_ticks_msec() < deadline and room_id.is_empty():
		_room_client.request_refresh_rooms()
		await _wait_ms(350)
		for raw: Variant in _room_client.get_rooms():
			if raw is Dictionary:
				var entry: Dictionary = raw as Dictionary
				if str(entry.get("name", "")) == ROOM_NAME and int(entry.get("max_players", 0)) == 4 \
						and int(entry.get("player_count", 0)) == 2:
					room_id = str(entry.get("room_id", ""))
	_check(not room_id.is_empty(), "gamma sees expanded 4-seat room")
	if room_id.is_empty():
		return
	_check(_room_client.request_join_room(room_id) == OK, "gamma join room request")
	var joined: bool = await _wait_until(func() -> bool:
		return _skirmish.get_room_id() == room_id and _skirmish.get_local_slot() == 3, 8000)
	_check(joined, "gamma joined slot 3")
	if not joined:
		return
	print("MARKER gamma JOINED_ROOM room=%s slot=%d" % [room_id, _skirmish.get_local_slot()])
	var applied: bool = await _wait_until(_settings_applied, 12000)
	_check(applied, "gamma received host settings")
	if not applied:
		return
	print("MARKER gamma SETTINGS_APPLIED mode=skirmish size=four slot=3")
	_check(_skirmish.request_ready(true) == OK, "gamma ready request")
	var started: bool = await _wait_until(func() -> bool:
		return _skirmish.is_in_match() and _match_started >= 1, 12000)
	_check(started, "match started for gamma")
	if not started:
		return
	print("MARKER gamma IN_MATCH slot=%d" % _skirmish.get_local_slot())
	await _run_match_gamma()


func _run_match_gamma() -> void:
	var have_initial: bool = await _wait_until(func() -> bool:
		return not _find_entity(3, &"building").is_empty() \
			and not _find_entity(3, &"unit", &"unit.worker").is_empty() \
			and not _find_entity(2, &"building").is_empty(), 8000)
	_check(have_initial, "gamma initial snapshot has own entities and ally beta town center")
	if not have_initial:
		return
	await _wait_ms(700)
	_check(_find_entity(1, &"building").is_empty() and _find_entity(1, &"unit").is_empty(), "fog hides enemy slot-1 entities from gamma mirror")
	_check(not _saw_enemy_one, "gamma never received slot-1 entities before reconnect")
	_check(_skirmish.get_viewer_slot() == 3, "gamma frame viewer slot is 3")
	print("MARKER gamma FOG_HIDDEN")
	# Abrupt transport drop on seat 3 -> auto-reconnect resumes slot 3 with a
	# fog-filtered full resume snapshot and resumes compact streaming.
	await _wait_ms(300)
	var seq_before: int = _skirmish.get_last_snapshot_seq()
	var before_stats: Dictionary = _skirmish.get_sync_stats()
	_check(_drop_transport(_room_client), "gamma closes transport peer abruptly")
	var reconnecting: bool = await _wait_until(func() -> bool: return _room_client.is_reconnecting(), 5000)
	_check(reconnecting, "gamma client enters auto-reconnect on slot 3")
	var resumed: bool = await _wait_until(func() -> bool:
		return not _room_client.is_reconnecting() \
			and _room_client.get_resume_status() == &"resumed" \
			and _skirmish.is_in_match() \
			and _skirmish.get_local_slot() == 3 \
			and _skirmish.get_last_snapshot_seq() > seq_before \
			and int(_skirmish.get_sync_stats().get("legacy_frames", 0)) > int(before_stats.get("legacy_frames", 0)), 14000)
	_check(resumed, "gamma auto-reconnects and applies fog-filtered full resume snapshot")
	if resumed:
		var room_resume: Dictionary = _room_client.get_last_resume_snapshot()
		_check(not room_resume.is_empty() and String(room_resume.get("kind", "")) == "skirmish", "DedicatedRoomClient stores skirmish resume snapshot")
		var resume_has_enemy: bool = false
		for raw: Variant in room_resume.get("entities", []) as Array:
			if int((raw as Dictionary).get("owner", 0)) == 1:
				resume_has_enemy = true
		_check(not resume_has_enemy, "gamma resume snapshot stays fog-filtered (no enemy slot 1)")
		var post_resume: bool = await _wait_until(func() -> bool:
			return not _skirmish.is_paused() and _skirmish.can_issue_commands() \
				and int(_skirmish.get_sync_stats().get("keyframes", 0)) > int(before_stats.get("keyframes", 0)), 5000)
		_check(post_resume, "gamma compact stream resumes with keyframe on slot 3")
		_check(_skirmish.get_local_slot() == 3, "gamma resumed same slot 3")
		_check(_find_entity(1, &"unit").is_empty() and _find_entity(1, &"building").is_empty(), "gamma post-reconnect state stays fog-filtered")
		_check(not _saw_enemy_one, "gamma never saw slot-1 entities across reconnect")
		if post_resume:
			print("MARKER gamma RECONNECTED seq=%d" % _skirmish.get_last_snapshot_seq())
	# Beta's explicit leave ends the room for its winner peer; other remaining
	# humans (gamma, same team as the leaver) observe the room returning to
	# waiting via room_updated and stay connected without errors.
	var waiting: bool = await _wait_until(func() -> bool:
		return str(_skirmish.get_room_state().get("state", "")) == "waiting", 32000)
	_check(waiting, "gamma sees room return to waiting after beta forfeits")
	_check(_skirmish.get_room_id() != "", "gamma stays in the room after forfeit")
	print("MARKER gamma DONE")
