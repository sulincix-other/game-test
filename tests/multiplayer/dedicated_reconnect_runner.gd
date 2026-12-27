extends SceneTree
## Multi-process ENet reconnect test ruler for
## tests/multiplayer/run_dedicated_reconnect_test.sh.
##
## Roles:
##   server - real dedicated_server.tscn with --reconnect-timeout=6.
##   alpha  - creates room-1, readies, enters the duel, stays connected and
##            observes: pause overlay, frozen state, resume, second pause,
##            AI takeover notice, AI hero moving/attacking, notice auto-hide.
##   beta   - joins room-1, readies, enters the duel. Drops its transport
##            peer abruptly, auto-reconnects and resumes the same seat, then
##            drops again and stays down past the grace window, and finally
##            reconnects to attempt a late resume that the server rejects
##            with reconnect_expired.
##
## Prints MARKER lines; exits 0 only when every check passes.

const BROWSER_SCENE_PATH: String = "res://scenes/multiplayer/server_browser.tscn"
const SERVER_SCENE_PATH: String = "res://scenes/server/dedicated_server.tscn"
const WINDOW_SIZE := Vector2i(1600, 900)
const GRACE_SECONDS: float = 6.0
const SERVER_LIFETIME_SECONDS: float = 120.0

var _role: String = ""
var _address: String = "127.0.0.1"
var _port: int = 47862
var _checks: int = 0
var _failures: Array[String] = []
var _server: DedicatedServer = null


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			_role = arg.trim_prefix("--role=")
		elif arg.begins_with("--port="):
			_port = int(arg.trim_prefix("--port="))
		elif arg.begins_with("--address="):
			_address = arg.trim_prefix("--address=")
	if _role == "server":
		await _run_server()
		return
	if _role != "alpha" and _role != "beta":
		print("MARKER role_invalid role=%s" % _role)
		quit(2)
		return
	print("MARKER start role=%s port=%d address=%s pid=%d" % [_role, _port, _address, OS.get_process_id()])
	root.size = WINDOW_SIZE
	await process_frame
	if _role == "alpha":
		await _run_alpha()
	else:
		await _run_beta()
	await _finish()


func _finish() -> void:
	print("MARKER summary role=%s checks=%d failures=%d" % [_role, _checks, _failures.size()])
	if _failures.is_empty():
		print("MARKER result role=%s PASS" % _role)
		await process_frame
		await process_frame
		quit(0)
	else:
		for failure: String in _failures:
			print("MARKER failed_check role=%s %s" % [_role, failure])
		print("MARKER result role=%s FAIL" % _role)
		quit(1)


# --- Server role ---------------------------------------------------------------

func _run_server() -> void:
	var packed: PackedScene = load(SERVER_SCENE_PATH) as PackedScene
	if packed == null:
		print("MARKER dedicated FAIL scene_load")
		quit(2)
		return
	_server = packed.instantiate() as DedicatedServer
	if _server == null:
		print("MARKER dedicated FAIL root_type")
		quit(2)
		return
	_server.name = "DedicatedServer"
	root.add_child(_server)
	await process_frame
	if not _server.is_listening():
		print("MARKER dedicated FAIL not_listening")
		quit(2)
		return
	var grace: float = _server.get_config().reconnect_grace_seconds
	print("MARKER dedicated_ready port=%d max_rooms=%d grace=%.1f pid=%d" % [
		_server.get_server_port(), _server.get_config().max_rooms, grace, OS.get_process_id(),
	])
	var started_msec: int = Time.get_ticks_msec()
	while true:
		await process_frame
		if Time.get_ticks_msec() - started_msec >= int(SERVER_LIFETIME_SECONDS * 1000.0):
			break
	print("MARKER dedicated FAIL lifetime_exceeded")
	quit(1)


# --- Shared client helpers -----------------------------------------------------

func _check(condition: bool, label: String) -> bool:
	_checks += 1
	if condition:
		print("MARKER check role=%s PASS %s" % [_role, label])
		return true
	_failures.append(label)
	print("MARKER check role=%s FAIL %s" % [_role, label])
	return false


func _wait_until(predicate: Callable, timeout_seconds: float) -> bool:
	var deadline: int = Time.get_ticks_msec() + int(timeout_seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if bool(predicate.call()):
			return true
		await process_frame
	return bool(predicate.call())


func _sleep_seconds(seconds: float) -> void:
	var deadline: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		await process_frame


func _instantiate_scene(path: String) -> Node:
	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		return null
	var node: Node = packed.instantiate()
	if node == null:
		return null
	root.add_child(node)
	current_scene = node
	return node


func _load_browser() -> ServerBrowser:
	return _instantiate_scene(BROWSER_SCENE_PATH) as ServerBrowser


func _wait_for_duel(timeout_seconds: float) -> DedicatedDuelClient:
	var arrived: bool = await _wait_until(func() -> bool:
		return current_scene is DedicatedDuelClient
	, timeout_seconds)
	if not arrived:
		return null
	return current_scene as DedicatedDuelClient


func _phase_of(duel: DedicatedDuelClient) -> DedicatedRoomClient.Phase:
	return duel.get_client().get_phase() if duel != null and duel.get_client() != null else DedicatedRoomClient.Phase.DISCONNECTED


func _hero_health(hero: HeroEntity) -> float:
	if hero == null or not is_instance_valid(hero):
		return -1.0
	var state: HeroState = hero.get_hero_state()
	return state.get_current_health() if state != null else -1.0


func _hero_max_health(hero: HeroEntity) -> float:
	if hero == null or not is_instance_valid(hero):
		return 0.0
	var state: HeroState = hero.get_hero_state()
	return state.get_max_health() if state != null else 0.0


func _flat_distance(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)


func _player_entry(room: Dictionary, slot: int) -> Dictionary:
	for entry: Variant in room.get("players", []) as Array:
		if entry is Dictionary and int((entry as Dictionary).get("slot", 0)) == slot:
			return entry as Dictionary
	return {}


func _drop_transport(client: DedicatedRoomClient) -> bool:
	if client == null or client.get_bridge() == null:
		return false
	var multiplayer: MultiplayerAPI = client.get_bridge().multiplayer
	if multiplayer == null or not multiplayer.has_multiplayer_peer():
		return false
	var peer: MultiplayerPeer = multiplayer.multiplayer_peer
	if peer == null:
		return false
	# Closing the ENet peer abruptly is a transport loss, not request_leave_room:
	# the server must pause and reserve the seat instead of forfeiting.
	peer.close()
	return true


# --- Alpha: stays connected, observes pause / resume / AI takeover -------------

func _run_alpha() -> void:
	var browser: ServerBrowser = _load_browser()
	if not _check(browser != null, "alpha browser scene loads"):
		return
	await process_frame
	browser.set_connection_fields(_address, str(_port), "Alpha")
	browser.press_connect()
	var client: DedicatedRoomClient = browser.get_client()
	if not _check(await _wait_until(func() -> bool:
		return _phase_of_client(client) == DedicatedRoomClient.Phase.IN_LOBBY
	, 10.0), "alpha connects to lobby"):
		return
	browser.press_create_room("Alpha's Room")
	if not _check(await _wait_until(func() -> bool:
		return _phase_of_client(client) == DedicatedRoomClient.Phase.IN_ROOM
	, 4.0), "alpha creates room-1"):
		return
	browser.press_ready()
	if not _check(await _wait_until(func() -> bool:
		return _player_entry(client.get_room_state(), 1).get("ready", false) == true
	, 4.0), "alpha ready replicated"):
		return
	print("MARKER alpha JOINED_ROOM")
	if not _check(await _wait_until(func() -> bool:
		return _player_entry(client.get_room_state(), 2).size() > 0 \
			and _phase_of_client(client) == DedicatedRoomClient.Phase.IN_ROOM
	, 15.0), "alpha sees beta join room"):
		return
	var duel: DedicatedDuelClient = await _wait_for_duel(15.0)
	if not _check(duel != null, "alpha enters dedicated_duel scene"):
		return
	var overlay: ReconnectOverlay = duel.get_reconnect_overlay()
	if not _check(overlay != null, "alpha has reconnect overlay"):
		return
	if not _check(await _wait_until(func() -> bool:
		return duel.has_client_snapshot() and duel.is_session_active()
	, 5.0), "alpha receives initial snapshots"):
		return
	if not _check(duel.get_local_slot() == 1 and _phase_of(duel) == DedicatedRoomClient.Phase.IN_MATCH,
			"alpha in match slot 1"):
		return
	client = duel.get_client()
	print("MARKER alpha IN_MATCH")

	# 1) Beta drops its transport peer -> server pauses and alpha sees wait UI.
	var paused: bool = await _wait_until(func() -> bool:
		return duel.is_paused_for_reconnect() and overlay.get_kind() == ReconnectOverlay.KIND_WAITING
	, 8.0)
	if not _check(paused, "alpha sees pause overlay after beta drops"):
		return
	_check(overlay.is_overlay_visible(), "alpha pause overlay visible")
	_check(overlay.get_title_text() == "MATCH PAUSED", "alpha pause title MATCH PAUSED")
	_check(overlay.get_body_text().contains("Beta"), "alpha pause body names Beta")
	_check(overlay.get_countdown_text() != "", "alpha pause countdown shown")
	_check(duel.get_pause_state().get("paused", false) == true, "alpha pause state paused")
	var seq_at_pause: int = client.get_last_snapshot_seq()
	var knight_pos: Vector3 = duel.get_knight().global_position
	var crimson_pos: Vector3 = duel.get_crimson_knight().global_position
	var knight_hp: float = _hero_health(duel.get_knight())
	await _sleep_seconds(0.6)
	_check(client.get_last_snapshot_seq() == seq_at_pause, "alpha gets no snapshots while paused")
	_check(duel.get_knight().global_position == knight_pos, "alpha local hero frozen while paused")
	_check(duel.get_crimson_knight().global_position == crimson_pos, "alpha remote hero frozen while paused")
	_check(_hero_health(duel.get_knight()) == knight_hp, "alpha health frozen while paused")
	print("MARKER alpha PAUSED")

	# 2) Beta auto-reconnects within grace -> server resumes for both.
	var resumed: bool = await _wait_until(func() -> bool:
		return not duel.is_paused_for_reconnect() \
			and overlay.get_kind() != ReconnectOverlay.KIND_AI_TAKEOVER \
			and not overlay.is_overlay_visible()
	, 10.0)
	if not _check(resumed, "alpha sees resume and overlay hidden"):
		return
	_check(not duel.is_reconnecting(), "alpha never reconnects itself")
	_check(_phase_of(duel) == DedicatedRoomClient.Phase.IN_MATCH, "alpha phase in_match after resume")
	var beta_entry: Dictionary = _player_entry(client.get_room_state(), 2)
	_check(beta_entry.get("connected", false) == true, "alpha sees beta reconnected")
	_check(beta_entry.get("is_ai", true) == false and beta_entry.get("name", "") == "Beta", "alpha sees beta seat restored")
	var streaming: bool = await _wait_until(func() -> bool:
		return client.get_last_snapshot_seq() > seq_at_pause
	, 6.0)
	_check(streaming, "alpha snapshots resume after reconnect")
	print("MARKER alpha RESUMED")

	# 3) Beta drops again and stays down -> paused again.
	var paused_again: bool = await _wait_until(func() -> bool:
		return duel.is_paused_for_reconnect() and overlay.get_kind() == ReconnectOverlay.KIND_WAITING
	, 8.0)
	if not _check(paused_again, "alpha sees second pause"):
		return
	print("MARKER alpha PAUSED_AGAIN")

	# 4) Grace expires -> AI takeover notice + match resumes without beta.
	var took_over: bool = await _wait_until(func() -> bool:
		return overlay.get_kind() == ReconnectOverlay.KIND_AI_TAKEOVER \
			and not duel.is_paused_for_reconnect()
	, 14.0)
	if not _check(took_over, "alpha sees AI takeover notice and unpause"):
		return
	_check(overlay.is_overlay_visible(), "alpha AI notice visible")
	_check(overlay.get_title_text() == "AI TAKEOVER", "alpha AI notice title")
	_check(overlay.get_body_text() == "AI now controls Beta's forces.", "alpha AI notice names AI-controlled slot")
	_check(duel.get_pause_state().get("paused", true) == false, "alpha pause state cleared")
	var ai_entry: Dictionary = _player_entry(client.get_room_state(), 2)
	_check(ai_entry.get("is_ai", false) == true, "alpha sees slot 2 converted to AI")
	_check(ai_entry.get("name", "") == "AI \u00b7 Beta", "alpha sees AI takeover name")
	var takeover_seq: int = client.get_last_snapshot_seq()
	var ai_start: Vector3 = duel.get_crimson_knight().global_position
	print("MARKER alpha AI_TAKEOVER")

	# 5) Match keeps running: AI hero chases and damages the idle human.
	var knight_max_health: float = _hero_max_health(duel.get_knight())
	var ai_acted: bool = await _wait_until(func() -> bool:
		var moved: float = _flat_distance(duel.get_crimson_knight().global_position, ai_start)
		return moved > 1.0 and knight_max_health > 0.0 and _hero_health(duel.get_knight()) < knight_max_health - 0.01
	, 25.0)
	_check(ai_acted, "AI hero moves and damages alpha")
	_check(client.get_last_snapshot_seq() > takeover_seq, "alpha snapshots continue after takeover")
	print("MARKER alpha AI_ACTS")

	# 6) AI notice auto-hides after ~4 s.
	var hidden: bool = await _wait_until(func() -> bool:
		return not overlay.is_overlay_visible()
	, 6.0)
	_check(hidden, "AI takeover notice auto-hides")
	await _sleep_seconds(0.8)
	print("MARKER alpha DONE")


func _phase_of_client(client: DedicatedRoomClient) -> DedicatedRoomClient.Phase:
	return client.get_phase() if client != null else DedicatedRoomClient.Phase.DISCONNECTED


# --- Beta: drops, auto-reconnects, drops for good, then late resume rejected --

func _run_beta() -> void:
	var browser: ServerBrowser = _load_browser()
	if not _check(browser != null, "beta browser scene loads"):
		return
	await process_frame
	browser.set_connection_fields(_address, str(_port), "Beta")
	browser.press_connect()
	var client: DedicatedRoomClient = browser.get_client()
	if not _check(await _wait_until(func() -> bool:
		return _phase_of_client(client) == DedicatedRoomClient.Phase.IN_LOBBY
	, 10.0), "beta connects to lobby"):
		return
	if not _check(await _wait_until(func() -> bool:
		return client.get_rooms().size() == 1 and String((client.get_rooms()[0] as Dictionary).get("room_id", "")) == "room-1"
	, 8.0), "beta sees room-1 in lobby list"):
		return
	browser.press_join_room("room-1")
	if not _check(await _wait_until(func() -> bool:
		return _phase_of_client(client) == DedicatedRoomClient.Phase.IN_ROOM
	, 4.0), "beta joins room-1"):
		return
	browser.press_ready()
	var duel: DedicatedDuelClient = await _wait_for_duel(12.0)
	if not _check(duel != null, "beta enters dedicated_duel scene"):
		return
	var overlay: ReconnectOverlay = duel.get_reconnect_overlay()
	if not _check(overlay != null, "beta has reconnect overlay"):
		return
	if not _check(await _wait_until(func() -> bool:
		return duel.has_client_snapshot() and duel.is_session_active()
	, 5.0), "beta receives initial snapshots"):
		return
	if not _check(duel.get_local_slot() == 2 and _phase_of(duel) == DedicatedRoomClient.Phase.IN_MATCH,
			"beta in match slot 2"):
		return
	client = duel.get_client()
	var token_one: String = client.get_reconnect_token()
	if not _check(ReconnectPolicy.is_valid_token(token_one), "beta holds a valid reconnect token"):
		return
	print("MARKER beta IN_MATCH")

	# 1) Drop transport abruptly; client must auto-reconnect, not disconnect.
	await _sleep_seconds(0.4)
	var seq_before_drop: int = client.get_last_snapshot_seq()
	duel.set_process(false)
	if not _check(_drop_transport(client), "beta closes transport peer"):
		duel.set_process(true)
		return
	if not _check(await _wait_until(func() -> bool:
		return client.is_reconnecting()
	, 5.0), "beta enters auto-reconnect"):
		duel.set_process(true)
		return
	_check(overlay.get_kind() == ReconnectOverlay.KIND_SELF_RECONNECT, "beta sees self-reconnect overlay")
	_check(overlay.get_title_text() == "RECONNECTING", "beta self-reconnect title")
	_check(overlay.get_countdown_text() != "", "beta self-reconnect countdown shown")
	_check(duel.is_reconnecting() and duel.is_paused_for_reconnect(), "beta duel frozen while reconnecting")
	print("MARKER beta SELF_RECONNECT")
	# Hold the reconnect attempt briefly so alpha can verify the frozen pause.
	await _sleep_seconds(1.1)
	duel.set_process(true)

	var resumed: bool = await _wait_until(func() -> bool:
		return not client.is_reconnecting() \
			and client.get_resume_status() == &"resumed" \
			and _phase_of(duel) == DedicatedRoomClient.Phase.IN_MATCH \
			and not client.get_last_resume_snapshot().is_empty()
	, 10.0)
	if not _check(resumed, "beta auto-reconnects and resumes"):
		return
	_check(client.get_local_slot() == 2, "beta resumes same slot 2")
	_check(int(client.get_last_resume_snapshot().get("seq", -1)) > 0, "beta resume snapshot parsed")
	_check(not overlay.is_overlay_visible(), "beta overlay hidden after resume")
	_check(not duel.is_paused_for_reconnect(), "beta unpaused after resume")
	var beta_after: Dictionary = _player_entry(client.get_room_state(), 2)
	_check(beta_after.get("connected", false) == true and beta_after.get("is_ai", true) == false, "beta seat restored to human")
	var resume_seq: int = int(client.get_last_resume_snapshot().get("seq", -1))
	_check(resume_seq > seq_before_drop, "beta resume snapshot seq advances past drop")
	var stream_ok: bool = await _wait_until(func() -> bool:
		return client.get_last_snapshot_seq() > resume_seq
	, 6.0)
	_check(stream_ok, "beta receives live snapshots after resume")
	print("MARKER beta RESUMED")

	# 2) Drop again and stay down past the 6 s grace window.
	await _sleep_seconds(1.5)
	var token_two: String = client.get_reconnect_token()
	if not _check(ReconnectPolicy.is_valid_token(token_two), "beta still holds reconnect token"):
		return
	var drop_msec: int = Time.get_ticks_msec()
	duel.set_process(false)
	if not _check(_drop_transport(client), "beta closes transport peer again"):
		duel.set_process(true)
		return
	if not _check(await _wait_until(func() -> bool:
		return client.is_reconnecting()
	, 5.0), "beta starts second reconnect"):
		duel.set_process(true)
		return
	_check(overlay.get_kind() == ReconnectOverlay.KIND_SELF_RECONNECT, "beta sees self-reconnect overlay again")
	print("MARKER beta STAYING_DOWN")
	client.cancel_reconnect()
	_check(not client.is_reconnecting(), "beta cancels reconnect while staying down")
	_check(client.get_phase() == DedicatedRoomClient.Phase.DISCONNECTED, "beta offline while grace runs out")
	_check(client.get_local_slot() == 0, "beta local slot cleared while offline")
	duel.set_process(true)
	# Wait until the server's 6 s grace has certainly expired (wall clock).
	var stay_until: int = drop_msec + int((GRACE_SECONDS + 1.3) * 1000.0)
	while Time.get_ticks_msec() < stay_until:
		await process_frame

	# 3) Fresh connection; late resume with the expired token must be rejected.
	if not _check(client.connect_to_server(_address, _port, "Beta") == OK, "beta reconnects fresh"):
		return
	if not _check(await _wait_until(func() -> bool:
		return client.get_phase() == DedicatedRoomClient.Phase.IN_LOBBY
	, 10.0), "beta fresh connection reaches lobby"):
		return
	var bridge: DedicatedServerBridge = client.get_bridge()
	var late: Dictionary = {}
	var on_late: Callable = func(ok: bool, room_state: Dictionary, assigned_slot: int, snapshot: Dictionary, error_code: StringName, message: String) -> void:
		late["received"] = true
		late["ok"] = ok
		late["slot"] = assigned_slot
		late["error_code"] = error_code
		late["message"] = message
		late["room_state"] = room_state
		late["snapshot"] = snapshot
	bridge.resume_session_result_received.connect(on_late)
	if not _check(bridge.request_resume_session(token_two, "Beta") == OK, "beta sends late resume request"):
		bridge.resume_session_result_received.disconnect(on_late)
		return
	if not _check(await _wait_until(func() -> bool:
		return bool(late.get("received", false))
	, 5.0), "beta receives late resume rejection"):
		bridge.resume_session_result_received.disconnect(on_late)
		return
	_check(late.get("ok", true) == false, "late resume is rejected")
	_check(late.get("error_code", &"") == ReconnectPolicy.REASON_RECONNECT_EXPIRED, "late resume code reconnect_expired")
	_check(String(late.get("message", "")) == "Reconnect window expired. AI now controls your forces.",
		"late resume message explains AI takeover")
	_check(int(late.get("slot", -1)) == 0, "late resume returns no slot")
	_check((late.get("room_state", {}) as Dictionary).is_empty(), "late resume returns empty room state")
	_check((late.get("snapshot", {}) as Dictionary).is_empty(), "late resume returns empty snapshot")
	_check(client.get_phase() == DedicatedRoomClient.Phase.IN_LOBBY and client.get_local_slot() == 0,
		"beta stays in lobby after rejected late resume")
	bridge.resume_session_result_received.disconnect(on_late)
	client.disconnect_from_server()
	print("MARKER beta LATE_REJECTED")
	await _sleep_seconds(0.3)
	print("MARKER beta DONE")
