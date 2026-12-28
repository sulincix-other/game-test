extends SceneTree
## Headless cross-play transport E2E for the networked skirmish match scene
## (WebSocket TCP default, ENet UDP when WARS_OF_ZURNA_TRANSPORT=enet).
##
## Each process first drives the real lobby protocol (real DedicatedServerBridge,
## DedicatedRoomClient, SkirmishRoomClient) against the dedicated server, then
## hands the live room context to the real `network_skirmish_match.tscn` scene
## (adopting the persistent transport peer, exactly like SkirmishLobby's handoff):
##   alpha - hosts room-1, configures four seats/seed 4242/two teams/fog on/
##           heroes on/territory on/AI slot 3/closed slot 4, readies; in the
##           scene selects its worker, moves/gathers, trains via the SHARED
##           SkirmishHud, mounts the hero, checks interpolation + frame budget,
##           waits through beta's reconnect pause/resume and receives the
##           forfeit win on the shared rich result overlay.
##   beta  - joins slot 2, readies; in the scene verifies fog-hidden enemy
##           absence, forged/duplicate/out-of-rate rejections, reconnect+resume
##           snapshot streaming, then forfeits/leaves.
## Prints MARKER lines; exits 0 only when every check passes.

const ROOM_NAME: String = "Network Match Arena"
const SETTINGS_SEED: int = 4242
const INVALID_COMMAND_TEXT: String = "Invalid command."
const SLOW_DOWN_TEXT: String = "Too many commands - slow down."

var _role: String = ""
var _address: String = "127.0.0.1"
var _port: int = 47891
var _checks: int = 0
var _failures: Array[String] = []
var _holder: Node = null
var _bridge: DedicatedServerBridge = null
var _room_client: DedicatedRoomClient = null
var _skirmish: SkirmishRoomClient = null
var _match: NetworkSkirmishMatch = null
var _scene_skirmish: SkirmishRoomClient = null
var _last_tick_ms: int = 0
var _events: Array[Dictionary] = []
var _feedback: Array[Dictionary] = []
var _pause_events: Array[bool] = []
var _chat_seen: Array[String] = []
var _match_started: int = 0
var _saw_owner_one: bool = false
var _results: Array[Dictionary] = []
var _bridge_errors: Array[String] = []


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
	_skirmish.match_started.connect(func(_state: Dictionary, _slot: int) -> void: _match_started += 1)
	var player_name: String = "Alpha" if _role == "alpha" else "Beta"
	_check(_room_client.connect_to_server(_address, _port, player_name) == OK, "connect request")
	var welcomed := await _wait_until(
		func() -> bool: return _room_client.get_phase() == DedicatedRoomClient.Phase.IN_LOBBY, 10000
	)
	_check(welcomed, "connected and welcomed")
	if welcomed:
		print("MARKER %s TRANSPORT %s" % [_role, _room_client.get_transport()])
		if _role == "alpha":
			await _run_lobby_alpha()
		else:
			await _run_lobby_beta()
	# Stagger client exits so the server handles each transport disconnect cleanly.
	await _wait_ms(1800 if _role == "alpha" else 600)
	if _match != null and is_instance_valid(_match):
		_match.queue_free()
	await process_frame
	await _wait_ms(200)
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
	if str(roster.get("size_id", "")) != "four" or str(roster.get("team_mode", "")) != "two_teams":
		return false
	var slots: Array = roster.get("slots", []) as Array
	if slots.size() < 4 or not (slots[2] is Dictionary) or not (slots[3] is Dictionary):
		return false
	if str((slots[2] as Dictionary).get("kind", "")) != "ai":
		return false
	if str((slots[3] as Dictionary).get("kind", "")) != "closed":
		return false
	var options: Dictionary = _skirmish.get_room_state().get("match_options", {}) as Dictionary
	return (
		bool(options.get("fog_of_war_enabled", false))
		and bool(options.get("heroes_enabled", false))
		and bool(options.get("territory_enabled", false))
		and str(options.get("starting_age_id", "")) == "age.outpost"
		and _player_count(_skirmish.get_room_state()) == 2
	)


# --- Lobby phase -> scene handoff ----------------------------------------------

func _run_lobby_alpha() -> void:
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
		"fog_of_war_enabled": true, "heroes_enabled": true, "territory_enabled": true,
		"starting_age_id": "age.outpost", "auto_attack_enabled": false,
		"slots": {
			1: {"team_id": 1, "nation_id": "nation.aurelith"},
			2: {"team_id": 2, "nation_id": "nation.ironvale"},
			3: {"kind": "ai", "team_id": 2},
			4: {"kind": "closed"},
		},
	}
	_check(_skirmish.request_settings(settings) == OK, "host settings request")
	var applied: bool = await _wait_until(_settings_applied, 5000)
	_check(applied, "room settings applied and broadcast")
	if not applied:
		return
	var prebuilt: TestValleyMap = NetworkMatchMapCache.prepare_for_room(root, _skirmish.get_room_state())
	_check(prebuilt != null and NetworkMatchMapCache.has_prepared_for(_skirmish.get_room_state()), "alpha prebuilt the room map in the lobby phase")
	_check(_skirmish.request_ready(true) == OK, "host ready request")
	await _start_match_scene()


func _run_lobby_beta() -> void:
	_check(_room_client.request_refresh_rooms() == OK, "refresh rooms request")
	var listed: bool = await _wait_until(func() -> bool: return not _room_client.get_rooms().is_empty(), 5000)
	_check(listed, "beta sees room list")
	if not listed:
		return
	var room_id: String = ""
	for raw: Variant in _room_client.get_rooms():
		if raw is Dictionary and str((raw as Dictionary).get("name", "")) == ROOM_NAME:
			room_id = str((raw as Dictionary).get("room_id", ""))
	_check(not room_id.is_empty(), "room summary present in list")
	if room_id.is_empty():
		return
	_check(_room_client.request_join_room(room_id) == OK, "join room request")
	var joined: bool = await _wait_until(
		func() -> bool: return _skirmish.get_room_id() == room_id and _skirmish.get_local_slot() == 2, 6000
	)
	_check(joined, "beta joined slot 2")
	if not joined:
		return
	var applied: bool = await _wait_until(_settings_applied, 12000)
	_check(applied, "beta received host settings")
	if not applied:
		return
	var prebuilt: TestValleyMap = NetworkMatchMapCache.prepare_for_room(root, _skirmish.get_room_state())
	_check(prebuilt != null and NetworkMatchMapCache.has_prepared_for(_skirmish.get_room_state()), "beta prebuilt the room map in the lobby phase")
	_check(_skirmish.request_ready(true) == OK, "beta ready request")
	await _start_match_scene()


## Waits for the lobby `room_started`, remembers the room context and swaps the
## lobby harness for the real network match scene on the same peer.
func _start_match_scene() -> void:
	var started: bool = await _wait_until(
		func() -> bool: return _skirmish.is_in_match() and _match_started >= 1, 15000
	)
	_check(started, "lobby observed match start")
	if not started:
		return
	var room_state: Dictionary = _skirmish.get_room_state()
	var local_slot: int = _skirmish.get_local_slot()
	DedicatedConnectionState.address = _room_client.get_address()
	DedicatedConnectionState.port = _room_client.get_port()
	DedicatedConnectionState.transport = _room_client.get_transport()
	DedicatedConnectionState.player_name = _room_client.get_player_name()
	DedicatedConnectionState.server_name = _room_client.get_server_name()
	NetworkSkirmishMatch.remember_handoff(room_state, local_slot, _room_client.get_reconnect_token())
	var packed: PackedScene = load("res://scenes/match/network_skirmish_match.tscn") as PackedScene
	# Swap the lobby harness for the real match scene in one synchronous block
	# (same as SceneTree.change_scene_to_file): the map was prebuilt during the
	# lobby phase, so the scene's _ready stays fast and the transport keeps
	# polling (no reliable-packet timeout).
	_room_client.detach_transport_signals()
	_skirmish.detach()
	_holder.free()
	_holder = null
	_bridge = null
	_room_client = null
	_skirmish = null
	_match = packed.instantiate() as NetworkSkirmishMatch
	root.add_child(_match)
	_scene_skirmish = _match.get_skirmish_client()
	_scene_skirmish.event_received.connect(func(event: Dictionary) -> void: _events.append(event))
	_scene_skirmish.feedback_received.connect(func(message: String, is_error: bool) -> void:
		_feedback.append({"message": message, "is_error": is_error})
	)
	_scene_skirmish.snapshot_accepted.connect(func(snapshot: Dictionary) -> void:
		for raw: Variant in snapshot.get("entities", []) as Array:
			if raw is Dictionary and int((raw as Dictionary).get("owner", 0)) == 1:
				_saw_owner_one = true
	)
	_match.get_client().pause_state_changed.connect(func(pause_state: Dictionary) -> void:
		_pause_events.append(bool(pause_state.get("paused", false)))
	)
	_match.result_shown.connect(func(winner: int) -> void: _results.append({"winner": winner}))
	_match.get_bridge().error_received.connect(func(code: StringName, message: String) -> void:
		_bridge_errors.append("%s:%s" % [String(code), message])
	)
	_match.get_bridge().chat_entries_received.connect(func(entries: Array) -> void:
		for raw: Variant in entries:
			if raw is Dictionary and StringName(String((raw as Dictionary).get("channel", &""))) == &"global":
				_chat_seen.append(String((raw as Dictionary).get("text", "")))
	)
	var booted: bool = await _wait_until(
		func() -> bool: return _match.is_session_active() and _match.has_snapshot() \
			and _match.get_presenter().get_map_definition() != null, 15000
	)
	_check(booted, "network match scene booted with a first snapshot")
	if not booted:
		print("MARKER %s BOOT_DEBUG active=%s snapshot=%s room=%s slot=%d phase=%d skirmish_in_match=%s viewer=%d stats=%s connected=%s reconnecting=%s" % [
			_role, str(_match.is_session_active()), str(_match.has_snapshot()), _match.get_room_id(),
			_match.get_local_slot(), _match.get_client().get_phase(), str(_scene_skirmish.is_in_match()),
			_scene_skirmish.get_viewer_slot(), str(_scene_skirmish.get_sync_stats()),
			str(_match.get_bridge().is_connected_client()), str(_match.is_reconnecting()),
		])
		print("MARKER %s BOOT_ERROR last_error='%s' code='%s' adopted=%s" % [
			_role, _match.get_client().get_last_error(), String(_match.get_client().get_last_error_code()),
			str(_match.get_client().get_local_peer_id()),
		])
	_check(DedicatedConnectionState.local_slot == local_slot, "handoff kept the 2-8 seat slot")
	if booted:
		print("MARKER %s SCENE_READY slot=%d room=%s" % [_role, _match.get_local_slot(), _match.get_room_id()])
		if _role == "alpha":
			await _run_scene_alpha()
		else:
			await _run_scene_beta()


# --- Scene helpers -------------------------------------------------------------

func _mirror() -> NetworkMatchMirror:
	return _match.get_mirror()


func _find_entity(owner_id: int, kind: StringName, def_id: StringName = &"", exclude: Array = []) -> Dictionary:
	for entity: Dictionary in _mirror().get_entities():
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


func _find_hero(owner_id: int) -> Dictionary:
	for entity: Dictionary in _mirror().get_entities():
		if int(entity.get("owner", 0)) == owner_id and String(entity.get("def_id", "")).begins_with("hero."):
			return entity
	return {}


func _owned_entity_count(owner_id: int) -> int:
	return _mirror().count_entities(owner_id)


func _nearest_resource_node(origin: Vector3, kinds: Array[StringName]) -> Dictionary:
	var best: Dictionary = {}
	var best_distance: float = INF
	for node: Dictionary in _mirror().get_resources():
		if not kinds.has(node.get("kind", &"") as StringName):
			continue
		var dx: float = float(node.get("x", 0.0)) - origin.x
		var dz: float = float(node.get("z", 0.0)) - origin.z
		var distance: float = dx * dx + dz * dz
		if distance < best_distance:
			best_distance = distance
			best = node
	return best


func _drop_transport() -> bool:
	if _match == null or _match.get_bridge() == null:
		return false
	var multiplayer: MultiplayerAPI = _match.get_bridge().multiplayer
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


func _feedback_count(message: String) -> int:
	var count: int = 0
	for entry: Dictionary in _feedback:
		if String(entry.get("message", "")) == message:
			count += 1
	return count


func _state_signature() -> String:
	var p1: Dictionary = _mirror().get_player_state(1)
	var p2: Dictionary = _mirror().get_player_state(2)
	return "P1 wood=%d age=%s P2 wood=%d age=%s" % [
		int(p1.get("wood", -1)), String(p1.get("age", "")),
		int(p2.get("wood", -1)), String(p2.get("age", "")),
	]


# --- Alpha scene phase ---------------------------------------------------------

func _initial_worker_ids(owner_id: int) -> Array:
	var ids: Array = []
	for entity: Dictionary in _mirror().get_entities():
		if int(entity.get("owner", 0)) == owner_id and StringName(String(entity.get("kind", &""))) == &"unit" \
				and String(entity.get("def_id", "")) == "unit.worker":
			ids.append(int(entity.get("id", 0)))
	return ids


func _run_scene_alpha() -> void:
	var have_initial: bool = await _wait_until(func() -> bool:
		return not _find_entity(1, &"building").is_empty() \
			and not _find_entity(1, &"unit", &"unit.worker").is_empty() \
			and not _find_hero(1).is_empty() and not _mirror().get_player_state(1).is_empty(), 10000)
	_check(have_initial, "alpha scene mirror has town center, worker, hero and wallet")
	if not have_initial:
		return
	var presenter: NetworkMatchPresenter = _match.get_presenter()
	var input: NetworkMatchInput = _match.get_input()
	var hud: SkirmishHud = _match.get_hud()
	_check(hud is SkirmishHud, "alpha scene exposes the shared single-player SkirmishHud")
	var definition: MapDefinition = presenter.get_map_definition()
	_check(definition != null and definition.map_size_id == &"four", "alpha map rebuilt as four-seat map")
	_check(definition != null and definition.player_capacity == 4, "alpha map capacity 4")
	_check(presenter.get_map().get_spawn_positions().size() == 3, "alpha map has one spawn per active seat")
	_check(_mirror().get_viewer_slot() == 1, "compact frame viewer slot is 1")
	_check(presenter.get_view_count() == _mirror().get_entity_count(), "alpha views match mirrored entity count")
	var resources_ok: bool = await _wait_until(func() -> bool:
		return _mirror().get_resource_count() > 0 and presenter.get_resource_view_count() == _mirror().get_resource_count(), 8000)
	_check(resources_ok, "alpha explored resource nodes streamed and rendered")
	var alpha_wallet: Dictionary = _mirror().get_player_state(1)
	var alpha_wood_text: String = str(int(alpha_wallet.get("wood", -1)))
	_check(hud.get_column_value_text(&"wood") == alpha_wood_text, "alpha HUD wood column matches wallet (hud='%s' wallet='%s')" % [hud.get_column_value_text(&"wood"), alpha_wood_text])
	_check(hud.get_resource_text().contains("Wood %s" % alpha_wood_text), "alpha shared HUD resource text matches wallet (text='%s')" % hud.get_resource_text())
	_check(hud.is_territory_hud_visible(), "alpha shared territory panel is visible")
	var alpha_territory: Dictionary = hud.get_territory_view()
	_check((alpha_territory.get("sites", []) as Array).size() >= 1, "alpha territory panel lists capture sites")
	_check(hud.get_objective_text().length() > 0, "alpha shared HUD objective strip populated")
	var initial_workers: Array = _initial_worker_ids(1)
	_check(initial_workers.size() >= 1, "alpha has starting worker entities")
	var worker: Dictionary = _find_entity(1, &"unit", &"unit.worker")
	var worker_id: int = int(worker["id"])
	var tc: Dictionary = _find_entity(1, &"building")
	var tc_id: int = int(tc["id"])
	var hero: Dictionary = _find_hero(1)
	var hero_id: int = int(hero["id"])
	var wood_start: int = int(_mirror().get_player_state(1).get("wood", 0))
	# --- Move + gather through the input controller (contextual right-click).
	input.select_ids([worker_id])
	await process_frame
	_check(hud.get_selection_title() == "Worker", "alpha shared HUD selection card shows Worker")
	var worker_pos := Vector3(float(worker["x"]), 0.0, float(worker["z"]))
	var move_dest: Vector3 = worker_pos + Vector3(2.4, 0.0, 1.4)
	var move_req: int = input.handle_right_click_target(NetworkMatchIntents.describe_ground_target(move_dest))
	_check(move_req > 0, "alpha move intent accepted locally (req=%d enabled=%s can=%s paused=%s sel=%s worker_empty=%s)" % [
		move_req, str(input.is_input_enabled()), str(_scene_skirmish.can_issue_commands()),
		str(_scene_skirmish.is_paused()), str(input.get_selection()), str(_mirror().get_entity(worker_id).is_empty()),
	])
	var moved: bool = await _wait_until(func() -> bool:
		var entry: Dictionary = _mirror().get_entity(worker_id)
		if entry.is_empty():
			return false
		return Vector2(float(entry.get("x", 0.0)) - worker_pos.x, float(entry.get("z", 0.0)) - worker_pos.z).length() > 0.35, 6000)
	if not moved:
		# The opponent's reconnect pause can freeze the room while the order is
		# in flight (or reject it as paused); wait for resume and re-issue once.
		await _wait_until(func() -> bool: return input.is_input_enabled(), 9000)
		input.select_ids([worker_id])
		input.handle_right_click_target(NetworkMatchIntents.describe_ground_target(move_dest))
		var moved_again := func() -> bool:
			var entry: Dictionary = _mirror().get_entity(worker_id)
			if entry.is_empty():
				return false
			return Vector2(float(entry.get("x", 0.0)) - worker_pos.x, float(entry.get("z", 0.0)) - worker_pos.z).length() > 0.35
		moved = await _wait_until(moved_again, 7000)
	_check(moved, "alpha worker moved through snapshot stream")
	# The view samples the mirror buffer in its own _process; give it a frame or
	# two to catch up with a snapshot that arrived just before this check.
	var view_followed: bool = await _wait_until(func() -> bool:
		var v: NetworkEntityView = presenter.get_view(worker_id)
		if v == null:
			return false
		var gap: float = v.position.distance_to(_mirror().sample_position(worker_id))
		return gap < 0.75 and v.position.distance_to(worker_pos) > 0.04, 1500)
	var view: NetworkEntityView = presenter.get_view(worker_id)
	var view_gap: float = view.position.distance_to(_mirror().sample_position(worker_id)) if view != null else INF
	var view_travel: float = view.position.distance_to(worker_pos) if view != null else 0.0
	_check(view_followed and view != null and view_gap < 0.75 and view_travel > 0.04, "alpha entity view follows interpolated mirror position (gap=%.3f travel=%.3f)" % [view_gap, view_travel])
	_check(view != null and view.has_facing(), "moving alpha view faces its heading")
	_check(input.is_input_enabled(), "alpha input enabled while live")
	var gather_node: Dictionary = _nearest_resource_node(worker_pos, [&"tree", &"wood", &"berry"] as Array[StringName])
	_check(not gather_node.is_empty(), "explored resource nodes in alpha mirror")
	if not gather_node.is_empty():
		input.select_ids([worker_id])
		var gather_req: int = input.handle_right_click_target(
			NetworkMatchIntents.describe_resource_target(_mirror(), int(gather_node["id"]))
		)
		_check(gather_req > 0, "alpha gather intent accepted locally")
		var gathering: bool = await _wait_until(func() -> bool:
			var entry: Dictionary = _mirror().get_entity(worker_id)
			return not entry.is_empty() and (entry.get("state", &"idle") as StringName) != &"idle", 6000)
		_check(gathering, "gather intent applied to worker task in snapshots")
	# --- Train a worker from the shared HUD train tab (before beta's reconnect pause).
	input.select_ids([tc_id])
	await process_frame
	_check(hud.get_selection_title() == "Town Center", "alpha shared HUD selection card shows Town Center")
	hud.select_command_tab(&"train")
	await process_frame
	_check(hud.get_train_button(&"unit.worker") != null, "alpha shared HUD train tile for Worker present")
	_check(hud.press_train_button(&"unit.worker"), "alpha shared HUD train tile sends intent")
	# --- Hero mount toggle from the shared HUD hero tab.
	input.select_ids([hero_id])
	await process_frame
	hud.select_command_tab(&"hero")
	await process_frame
	var warhorse_tile_id: String = "hero_skill:ability.warhorse"
	var warhorse_button: Button = hud.get_tile_button(warhorse_tile_id)
	_check(warhorse_button != null and not warhorse_button.disabled, "alpha shared HUD hero Warhorse tile present")
	if warhorse_button != null:
		warhorse_button.pressed.emit()
	var mounted: bool = await _wait_until(func() -> bool:
		return _event_count(&"hero_mount_changed", 1) >= 1 and _match.is_hero_mounted(1), 6000)
	_check(mounted, "hero_mount_changed event received by alpha")
	if mounted:
		print("MARKER alpha HERO_MOUNTED")
	# --- Beta reconnect: host observes pause + resume and keeps commanding.
	var pause_seen: bool = await _wait_until(func() -> bool:
		return _pause_events.has(true) and _pause_events.has(false), 25000)
	_check(pause_seen, "alpha observed pause and resume around beta reconnect")
	var resumed_ok: bool = await _wait_until(func() -> bool:
		return not _match.is_paused_for_reconnect() and input.is_input_enabled(), 8000)
	_check(resumed_ok, "alpha input re-enabled after beta resumed")
	# --- Trained worker completes after the pause; event + snapshot converge.
	var trained: bool = await _wait_until(func() -> bool:
		return not _find_entity(1, &"unit", &"unit.worker", initial_workers).is_empty(), 22000)
	_check(trained, "trained worker appeared in alpha snapshot stream")
	if trained:
		var trained_event: bool = await _wait_until(func() -> bool: return _event_count(&"unit_trained", 1) >= 1, 4000)
		_check(trained_event, "unit_trained event received by alpha")
	# --- Wait for a gather delivery (global wallet change), then stop to settle.
	var delivered: bool = await _wait_until(func() -> bool:
		return int(_mirror().get_player_state(1).get("wood", 0)) != wood_start, 25000)
	_check(delivered, "gather delivery changed alpha wood via snapshots")
	input.select_ids([worker_id])
	input.issue_stop()
	await _wait_ms(700)
	var sig_a: String = _state_signature()
	await _wait_ms(800)
	if sig_a != _state_signature():
		input.select_ids([worker_id])
		input.issue_stop()
		await _wait_ms(1000)
	var stats: Dictionary = _scene_skirmish.get_sync_stats()
	_check(int(stats.get("keyframes", 0)) >= 1, "alpha received keyframes")
	_check(int(stats.get("deltas", 0)) >= 1, "alpha received deltas after ack")
	_check(int(stats.get("max_frame_bytes", 99999)) <= SkirmishWire.MAX_FRAME_BYTES, "alpha compact frames within chunk budget")
	print("MARKER alpha SYNC keyframes=%d deltas=%d max_frame=%d resources=%d" % [
		int(stats.get("keyframes", 0)), int(stats.get("deltas", 0)),
		int(stats.get("max_frame_bytes", 0)), _mirror().get_resource_count(),
	])
	print("MARKER alpha STATE %s" % _state_signature())
	# Tell beta (through the real server chat relay) that alpha's economy and
	# training settled, so beta leaves only after all convergence checks.
	_match.get_bridge().request_chat(&"global", "alpha_ready")
	# --- Forfeit result delivered to alpha.
	var finished_ok: bool = await _wait_until(func() -> bool:
		return hud.is_result_visible() and not _results.is_empty(), 35000)
	_check(finished_ok, "forfeit result overlay shown to alpha")
	if not finished_ok:
		return
	_check(int(_results[0]["winner"]) == 1, "alpha wins by forfeit as slot 1")
	_check(hud.get_result_title() == "VICTORY", "alpha shared result title is VICTORY")
	_check(hud.is_result_rich(), "alpha shared rich result panel is shown")
	var alpha_details: MatchResultPanel = hud.get_result_details_panel()
	_check(alpha_details != null and alpha_details.get_winner_text().contains("You") and alpha_details.get_winner_text().contains("Team 1"), "alpha result winner line names You / Team 1")
	_check(hud.get_result_message().length() > 0, "alpha result message populated (message='%s')" % hud.get_result_message())
	_check(hud.get_result_reason_text().length() > 0, "alpha result reason line populated (reason='%s')" % hud.get_result_reason_text())
	_check(hud.get_result_stats().size() > 0, "alpha result stat rows populated")
	_check(_match.is_match_over() and not _match.is_session_active(), "alpha scene marked match over")
	_check(_match.request_rematch_ready(), "alpha can ready for a rematch from the result overlay")
	await process_frame
	_check(_match.get_hud().get_result_rematch_button() != null and _match.get_hud().get_result_rematch_button().disabled, "rematch button locks after ready")
	print("MARKER alpha RESULT winner=1 team=1 title=%s" % hud.get_result_title())


# --- Beta scene phase ----------------------------------------------------------

func _run_scene_beta() -> void:
	var have_initial: bool = await _wait_until(func() -> bool:
		return not _find_entity(2, &"building").is_empty() \
			and not _find_entity(2, &"unit", &"unit.worker").is_empty() \
			and not _find_entity(3, &"building").is_empty(), 10000)
	_check(have_initial, "beta scene mirror has own and allied AI entities")
	if not have_initial:
		return
	var presenter: NetworkMatchPresenter = _match.get_presenter()
	var input: NetworkMatchInput = _match.get_input()
	var hud: SkirmishHud = _match.get_hud()
	_check(hud is SkirmishHud, "beta scene exposes the shared single-player SkirmishHud")
	_check(presenter.get_map_definition() != null and presenter.get_map_definition().map_size_id == &"four", "beta map rebuilt as four-seat map")
	await _wait_ms(700)
	_check(_find_entity(1, &"building").is_empty() and _find_entity(1, &"unit").is_empty(), "fog hides slot-1 entities from beta mirror")
	_check(not _saw_owner_one, "beta never received slot-1 entities in snapshot stream")
	_check(presenter.get_view_count() == _mirror().get_entity_count(), "beta views match mirrored entity count")
	var owners_seen: Dictionary = {}
	for entry: Dictionary in _mirror().get_entities():
		owners_seen[int(entry.get("owner", 0))] = true
	_check(not owners_seen.has(1), "no enemy owner-1 view exists in beta scene")
	if not _saw_owner_one:
		print("MARKER beta FOG_HIDDEN")
	var resources_ok: bool = await _wait_until(func() -> bool:
		return _mirror().get_resource_count() > 0 and presenter.get_resource_view_count() == _mirror().get_resource_count(), 8000)
	_check(resources_ok, "beta explored resource nodes streamed and rendered")
	_check(_mirror().get_viewer_slot() == 2, "beta compact frame viewer slot is 2")
	var own_worker: Dictionary = _find_entity(2, &"unit", &"unit.worker")
	var ai_tc: Dictionary = _find_entity(3, &"building")
	var own_worker_id: int = int(own_worker["id"])
	var initial_alpha_wood: int = int(_mirror().get_player_state(1).get("wood", 0))
	# --- Forged local intent (extra identity key) is rejected before send.
	var next_before: int = _scene_skirmish.get_next_request_id()
	_check(_scene_skirmish.send_action(&"stop", {"entity_ids": [own_worker_id], "player_id": 1}) == 0, "forged local intent rejected")
	_check(_scene_skirmish.get_next_request_id() == next_before, "rejected local intent consumes no request id")
	# --- Forged raw RPC with player_id -> server error feedback.
	var feedback_before: int = _feedback.size()
	var raw_error: Error = _match.get_bridge().rpc_id(DedicatedServerBridge.SERVER_PEER_ID, &"submit_skirmish_command", {
		"request_id": 900, "action": "stop", "entity_ids": [own_worker_id], "player_id": 1,
	})
	var forged_rejected: bool = await _wait_until(func() -> bool:
		return _feedback.size() > feedback_before and bool((_feedback[_feedback.size() - 1] as Dictionary)["is_error"]), 4000)
	_check(forged_rejected, "forged raw command rejected with error feedback (rpc_err=%d feedback=%s bridge_errors=%s last_feedback=%s)" % [
		int(raw_error), str(_feedback.slice(maxi(0, feedback_before))), str(_bridge_errors), str(_scene_skirmish.get_last_feedback()),
	])
	if forged_rejected:
		_check(String((_feedback[_feedback.size() - 1] as Dictionary)["message"]) == INVALID_COMMAND_TEXT, "forged command error message")
	# --- Ownership forgery: valid-schema command against an allied AI building.
	var wallet_own_before: Dictionary = _mirror().get_player_state(2)
	var own_count_before: int = _owned_entity_count(2)
	var forge_train_req: int = _scene_skirmish.request_train(int(ai_tc["id"]), &"unit.worker")
	_check(forge_train_req > 0, "ownership forgery dispatched")
	input.select_ids([own_worker_id])
	var stop_req: int = input.issue_stop()
	_check(stop_req > forge_train_req, "valid scene intent keeps monotonic request id")
	await _wait_ms(600)
	_check(_mirror().get_player_state(2) == wallet_own_before, "forged train did not spend beta resources")
	_check(_owned_entity_count(2) == own_count_before, "forged train spawned nothing for beta")
	# --- Duplicate request id is silently ignored (no double effect, no error).
	var fb_dup_before: int = _feedback.size()
	for _i: int in range(2):
		_match.get_bridge().rpc_id(DedicatedServerBridge.SERVER_PEER_ID, &"submit_skirmish_command", {
			"request_id": 950, "action": "stop", "entity_ids": [own_worker_id],
		})
	await _wait_ms(500)
	_check(_feedback.size() == fb_dup_before, "duplicate request id produces no feedback/error")
	_check(_mirror().get_player_state(2) == wallet_own_before, "duplicate request id changes nothing")
	# --- Out-of-rate burst: server rate limiter sends slow-down feedback.
	await _wait_ms(1100)
	var burst_sent: int = 0
	for _index: int in range(28):
		if _scene_skirmish.request_stop([own_worker_id]) > 0:
			burst_sent += 1
	_check(burst_sent >= 20, "burst commands dispatched with monotonic ids")
	var throttled: bool = await _wait_until(func() -> bool: return _feedback_count(SLOW_DOWN_TEXT) >= 1, 5000)
	_check(throttled, "rate limiter rejects burst with slow-down feedback")
	if throttled:
		print("MARKER beta RATE_LIMITED")
	# --- Abrupt disconnect -> scene reconnect overlay -> resume snapshot + keyframe.
	await _wait_ms(300)
	var seq_before: int = _mirror().get_seq()
	var stats_before: Dictionary = _scene_skirmish.get_sync_stats()
	_check(_drop_transport(), "beta closes transport peer abruptly")
	var reconnecting: bool = await _wait_until(func() -> bool:
		return _match.is_reconnecting() or _match.is_paused_for_reconnect(), 5000)
	_check(reconnecting, "beta scene enters reconnect state")
	if reconnecting:
		_check(_match.get_reconnect_overlay().is_overlay_visible() or _match.is_reconnecting(), "beta reconnect overlay visible")
		_check(not input.is_input_enabled(), "beta input disabled while reconnecting")
	var resumed: bool = await _wait_until(func() -> bool:
		return not _match.is_reconnecting() and _match.get_client().get_resume_status() == &"resumed" \
			and _match.has_snapshot() and _mirror().get_seq() > seq_before \
			and int(_scene_skirmish.get_sync_stats().get("legacy_frames", 0)) > int(stats_before.get("legacy_frames", 0)), 18000)
	_check(resumed, "beta auto-reconnects and applies filtered resume snapshot")
	if resumed:
		var post_resume: bool = await _wait_until(func() -> bool:
			return not _match.is_paused_for_reconnect() and input.is_input_enabled() \
				and int(_scene_skirmish.get_sync_stats().get("keyframes", 0)) > int(stats_before.get("keyframes", 0)) \
				and _mirror().get_seq() > seq_before + 1, 8000)
		_check(post_resume, "beta compact keyframe stream resumes after reconnect and input re-enables")
		_check(_match.get_local_slot() == 2, "beta resumed same slot 2")
		_check(_find_entity(1, &"unit").is_empty() and _find_entity(1, &"building").is_empty(), "beta post-reconnect mirror stays fog-filtered")
		_check(not _saw_owner_one, "beta never saw slot-1 entities across reconnect")
		_check(presenter.get_view_count() == _mirror().get_entity_count(), "beta views reconciled after reconnect")
		if post_resume:
			print("MARKER beta RECONNECTED seq=%d" % _mirror().get_seq())
	# --- Wait until alpha's gather delivery shows up globally and alpha signals
	# through the server chat relay that its training/economy settled.
	var host_delivery: bool = await _wait_until(func() -> bool:
		return int(_mirror().get_player_state(1).get("wood", initial_alpha_wood)) != initial_alpha_wood, 30000)
	_check(host_delivery, "beta observed alpha gather delivery through global player state")
	var chat_ready: bool = await _wait_until(func() -> bool: return _chat_seen.has("alpha_ready"), 30000)
	_check(chat_ready, "beta received alpha's chat marker through the server relay")
	var stable: bool = false
	for _attempt: int in range(12):
		var sig_first: String = _state_signature()
		await _wait_ms(400)
		if sig_first == _state_signature():
			stable = true
			break
	_check(stable, "global player state settled before leaving")
	print("MARKER beta STATE %s" % _state_signature())
	# --- Forfeit (leave) mid-match: server awards the win to alpha, beta returns to lobby/terminal.
	_check(_match.request_forfeit(), "beta forfeit request sent")
	var left_overlay: bool = await _wait_until(func() -> bool: return hud.is_result_visible(), 7000)
	_check(left_overlay, "beta shows the shared terminal result overlay after forfeiting")
	if left_overlay:
		await process_frame
		_check(hud.get_result_title() == "DEFEAT", "beta terminal shared result title is DEFEAT")
		_check(hud.get_result_rematch_button() != null and hud.get_result_rematch_button().disabled, "beta terminal rematch button is disabled")
		print("MARKER beta LEFT title=%s" % hud.get_result_title())
