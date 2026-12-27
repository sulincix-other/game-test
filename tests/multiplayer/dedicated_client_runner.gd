extends SceneTree
## Client process for tests/multiplayer/run_dedicated_server_test.sh.
##
## Drives the real ServerBrowser + DedicatedDuelClient scenes over ENet:
##   alpha: connect -> empty list -> create "Alpha's Room" -> ready -> duel 1
##          -> out-of-bounds feedback + move -> loses to beta -> rematch ready
##          -> duel 2 fresh -> wins by forfeit when beta leaves -> browser lobby
##          -> leave room -> disconnect -> back to main menu.
##   beta:  connect -> sees 1 room -> join -> ready -> duel 1 -> approaches
##          and attacks alpha until KO -> rematch ready -> duel 2 fresh -> leaves
##          mid-match (forfeit) -> browser -> disconnect.
##   gamma: connects while room-1 is in match -> invalid join errors -> creates
##          room-2 -> leaves -> room list reflects state -> disconnects.
## Prints MARKER lines; exits 0 only when every check passes.

const BROWSER_SCENE_PATH: String = "res://scenes/multiplayer/server_browser.tscn"
const MAIN_MENU_SCENE_PATH: String = "res://scenes/menus/main_menu.tscn"
const WINDOW_SIZE := Vector2i(1600, 900)

var _role: String = ""
var _address: String = "127.0.0.1"
var _port: int = 47860
var _checks: int = 0
var _failures: Array[String] = []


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
	if _role != "alpha" and _role != "beta" and _role != "gamma":
		print("MARKER role_invalid role=%s" % _role)
		quit(2)
		return
	print("MARKER start role=%s port=%d address=%s pid=%d" % [_role, _port, _address, OS.get_process_id()])
	if _role == "alpha" or _role == "beta":
		_clear_rematch_sync()
	root.size = WINDOW_SIZE
	await process_frame
	match _role:
		"alpha":
			await _run_alpha()
		"beta":
			await _run_beta()
		"gamma":
			await _run_gamma()
	await _finish()


func _rematch_sync_path() -> String:
	return "user://dedicated_rematch_sync_%d.ready" % _port


func _write_rematch_sync() -> void:
	var file: FileAccess = FileAccess.open(_rematch_sync_path(), FileAccess.WRITE)
	if file != null:
		file.store_string("alpha")
		file.close()


func _clear_rematch_sync() -> void:
	var global_path: String = ProjectSettings.globalize_path(_rematch_sync_path())
	if FileAccess.file_exists(_rematch_sync_path()):
		DirAccess.remove_absolute(global_path)


func _finish() -> void:
	_clear_rematch_sync()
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


# --- Shared helpers ------------------------------------------------------------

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
	var node: Node = _instantiate_scene(BROWSER_SCENE_PATH)
	return node as ServerBrowser


func _current_scene_id() -> int:
	return current_scene.get_instance_id() if current_scene != null else 0


func _wait_for_duel(timeout_seconds: float, previous_id: int = 0) -> DedicatedDuelClient:
	var arrived: bool = await _wait_until(func() -> bool:
		var scene: Node = current_scene
		return scene is DedicatedDuelClient and scene.get_instance_id() != previous_id
	, timeout_seconds)
	if not arrived:
		return null
	return current_scene as DedicatedDuelClient


func _wait_for_browser(timeout_seconds: float, previous_id: int = 0) -> ServerBrowser:
	var arrived: bool = await _wait_until(func() -> bool:
		var scene: Node = current_scene
		return scene is ServerBrowser and scene.get_instance_id() != previous_id
	, timeout_seconds)
	if not arrived:
		return null
	return current_scene as ServerBrowser


func _phase_of_client(client: DedicatedRoomClient) -> DedicatedRoomClient.Phase:
	if client == null:
		return DedicatedRoomClient.Phase.DISCONNECTED
	return client.get_phase()


func _phase_of_browser(browser: ServerBrowser) -> DedicatedRoomClient.Phase:
	if browser == null:
		return DedicatedRoomClient.Phase.DISCONNECTED
	return _phase_of_client(browser.get_client())


func _phase_of_duel(duel: DedicatedDuelClient) -> DedicatedRoomClient.Phase:
	if duel == null:
		return DedicatedRoomClient.Phase.DISCONNECTED
	return _phase_of_client(duel.get_client())


func _player_count(room: Dictionary) -> int:
	return (room.get("players", []) as Array).size()


func _is_player_ready(room: Dictionary, slot: int) -> bool:
	for entry: Variant in room.get("players", []) as Array:
		if entry is Dictionary and int((entry as Dictionary).get("slot", 0)) == slot:
			return bool((entry as Dictionary).get("ready", false))
	return false


func _has_player_slot(room: Dictionary, slot: int) -> bool:
	for entry: Variant in room.get("players", []) as Array:
		if entry is Dictionary and int((entry as Dictionary).get("slot", 0)) == slot:
			return true
	return false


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


func _hero_at_full_health(hero: HeroEntity) -> bool:
	return _hero_max_health(hero) > 0.0 and _hero_health(hero) >= _hero_max_health(hero) - 0.01


func _flat_distance(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)


# --- Gamma: lobby listing, lobby errors, second room, leave --------------------

func _run_gamma() -> void:
	var browser: ServerBrowser = _load_browser()
	if not _check(browser != null, "gamma browser scene loads"):
		return
	await process_frame
	browser.set_connection_fields(_address, str(_port), "Gamma")
	browser.press_connect()
	var client: DedicatedRoomClient = browser.get_client()
	var connected: bool = await _wait_until(func() -> bool:
		return _phase_of_client(client) == DedicatedRoomClient.Phase.IN_LOBBY
	, 10.0)
	if not _check(connected, "gamma connects to lobby"):
		return
	_check(browser.get_status_text().contains("Gamma"), "gamma status names player")
	var listed: bool = await _wait_until(func() -> bool:
		return _phase_of_client(client) == DedicatedRoomClient.Phase.IN_LOBBY and client.get_rooms().size() == 1
	, 4.0)
	var rooms: Array = client.get_rooms()
	_check(listed and rooms.size() == 1, "gamma sees exactly one room")
	if rooms.size() == 1:
		var summary: Dictionary = rooms[0] as Dictionary
		_check(summary.get("room_id", "") == "room-1", "gamma room-1 id")
		_check(summary.get("name", "") == "Alpha's Room", "gamma room-1 name")
		_check(int(summary.get("player_count", 0)) == 2, "gamma room-1 has two players")
		_check(int(summary.get("max_players", 0)) == 2, "gamma room-1 max players 2")
		_check(summary.get("state", &"") in [&"in_match", &"finished"], "gamma room-1 is in match/rematch")
		_check(summary.get("player_names", []) == ["Alpha", "Beta"], "gamma room-1 player names")
		_check(not summary.has("players") and not summary.has("owner_peer_id"), "gamma summaries omit private fields")
	_check(browser.get_room_row_ids().has("room-1"), "gamma room row rendered")
	_check(not browser.is_empty_state_visible(), "gamma empty state hidden")

	# Invalid join id -> lobby_error from the server.
	browser.press_join_room("room-999")
	var not_found: bool = await _wait_until(func() -> bool:
		return client.get_last_error_code() == &"not_found"
	, 3.0)
	_check(not_found, "gamma invalid join returns not_found")
	_check(browser.get_error_text().contains("not found"), "gamma browser shows not found error")

	# Joining a room that is currently in a match is rejected.
	var room_one_state: StringName = &""
	for entry: Variant in client.get_rooms():
		if entry is Dictionary and String((entry as Dictionary).get("room_id", "")) == "room-1":
			room_one_state = (entry as Dictionary).get("state", &"") as StringName
	if room_one_state == &"in_match":
		browser.press_join_room("room-1")
		var rejected: bool = await _wait_until(func() -> bool:
			return client.get_last_error_code() == &"room_in_match"
		, 3.0)
		_check(rejected, "gamma join in-match room returns room_in_match")
		_check(browser.get_error_text().contains("already in a match"), "gamma browser shows in-match error")
		print("MARKER gamma IN_MATCH_JOIN_TESTED")
	else:
		print("MARKER gamma IN_MATCH_JOIN_SKIPPED state=%s" % String(room_one_state))
	_check(_phase_of_client(client) == DedicatedRoomClient.Phase.IN_LOBBY, "gamma still in lobby after errors")

	# Create a second room while room-1 exists.
	browser.press_create_room("  Gamma's   Room  ")
	var created: bool = await _wait_until(func() -> bool:
		return _phase_of_client(client) == DedicatedRoomClient.Phase.IN_ROOM
	, 4.0)
	_check(created, "gamma creates room-2")
	_check(client.get_room_id() == "room-2", "gamma room id room-2")
	_check(client.get_local_slot() == 1, "gamma slot 1")
	var room: Dictionary = client.get_room_state()
	_check(room.get("name", "") == "Gamma's Room", "gamma room name sanitized")
	_check(room.get("state", &"") == &"waiting", "gamma room waiting")
	_check(browser.is_lobby_visible() and not browser.is_browser_visible(), "gamma lobby visible")
	_check(browser.get_slot_label_text(1).contains("Gamma") and browser.get_slot_label_text(2).contains("Empty"), "gamma lobby slots")
	var two_rooms: bool = await _wait_until(func() -> bool:
		return client.get_rooms().size() == 2
	, 4.0)
	var rooms_after: Array = client.get_rooms()
	_check(two_rooms, "gamma sees two rooms")
	if rooms_after.size() == 2:
		var ids: Array[String] = []
		for entry: Variant in rooms_after:
			ids.append(String((entry as Dictionary).get("room_id", "")))
		_check(ids == ["room-1", "room-2"], "gamma room ordering room-1 then room-2")
		var second: Dictionary = rooms_after[1] as Dictionary
		_check(second.get("name", "") == "Gamma's Room" and second.get("state", &"") == &"waiting", "gamma room-2 summary")
		_check(second.get("player_names", []) == ["Gamma"] and int(second.get("player_count", 0)) == 1, "gamma room-2 players")
	print("MARKER gamma ROOM_CREATED")

	# Leave room-2; it closes because Gamma was the only member.
	browser.press_leave_room()
	var left: bool = await _wait_until(func() -> bool:
		return _phase_of_client(client) == DedicatedRoomClient.Phase.IN_LOBBY
	, 4.0)
	_check(left, "gamma leaves room-2 back to lobby")
	_check(browser.is_browser_visible() and not browser.is_lobby_visible(), "gamma browser visible again")
	var shrunk: bool = await _wait_until(func() -> bool:
		var rows: Array = client.get_rooms()
		return rows.size() == 1 and String((rows[0] as Dictionary).get("room_id", "")) == "room-1"
	, 4.0)
	_check(shrunk, "gamma room-2 closed and room-1 remains")
	_check(browser.get_room_row_ids() == (["room-1"] as Array[String]), "gamma room row list updated")
	browser.press_disconnect()
	var disconnected: bool = await _wait_until(func() -> bool:
		return _phase_of_client(client) == DedicatedRoomClient.Phase.DISCONNECTED
	, 3.0)
	_check(disconnected and browser.get_status_text() == "Not connected.", "gamma disconnects cleanly")
	print("MARKER gamma DONE")


# --- Alpha: host of room-1, loses duel 1, wins rematch by forfeit ---------------

func _run_alpha() -> void:
	var browser: ServerBrowser = _load_browser()
	if not _check(browser != null, "alpha browser scene loads"):
		return
	await process_frame
	browser.set_connection_fields(_address, str(_port), "Alpha")
	browser.press_connect()
	var client: DedicatedRoomClient = browser.get_client()
	var connected: bool = await _wait_until(func() -> bool:
		return _phase_of_client(client) == DedicatedRoomClient.Phase.IN_LOBBY
	, 10.0)
	if not _check(connected, "alpha connects to lobby"):
		return
	_check(browser.is_browser_visible() and not browser.is_lobby_visible(), "alpha browser visible after connect")
	_check(browser.get_client().get_rooms().is_empty(), "alpha initial room list empty")
	_check(browser.is_empty_state_visible(), "alpha empty state visible")
	_check(browser.get_status_text().contains("Alpha"), "alpha status names player")
	_check(browser.get_status_text().contains("Bannerfall Dedicated"), "alpha status shows server name")

	browser.press_create_room("  Alpha's   Room ")
	var created: bool = await _wait_until(func() -> bool:
		return _phase_of_client(client) == DedicatedRoomClient.Phase.IN_ROOM
	, 4.0)
	if not _check(created, "alpha creates room-1"):
		return
	_check(client.get_room_id() == "room-1", "alpha room id room-1")
	_check(client.get_local_slot() == 1, "alpha assigned slot 1")
	_check(client.get_room_state().get("name", "") == "Alpha's Room", "alpha room name sanitized")
	_check(browser.is_lobby_visible() and not browser.is_browser_visible(), "alpha lobby visible")
	_check(browser.get_slot_label_text(1).contains("Alpha") and browser.get_slot_label_text(1).contains("(You)"), "alpha slot 1 label")
	_check(browser.get_slot_label_text(2).contains("Empty"), "alpha slot 2 empty label")

	browser.press_ready()
	var ready_ok: bool = await _wait_until(func() -> bool:
		var room: Dictionary = client.get_room_state()
		return _is_player_ready(room, 1) and _player_count(room) == 1
	, 4.0)
	if not _check(ready_ok, "alpha ready state replicated"):
		return
	_check(_phase_of_client(client) == DedicatedRoomClient.Phase.IN_ROOM, "alpha waits for opponent")
	print("MARKER alpha JOINED_ROOM")

	# Beta joins and readies -> server sends room_started -> browser switches scene.
	var beta_joined: bool = await _wait_until(func() -> bool:
		return _player_count(client.get_room_state()) == 2 and _phase_of_client(client) == DedicatedRoomClient.Phase.IN_ROOM
	, 15.0)
	_check(beta_joined, "alpha sees beta join room")
	var joined_room: Dictionary = client.get_room_state()
	_check(_has_player_slot(joined_room, 2) and _is_player_ready(joined_room, 1), "alpha lobby shows beta in slot 2")
	_check(browser.get_slot_label_text(2).contains("Beta"), "alpha slot 2 label shows Beta")
	var duel: DedicatedDuelClient = await _wait_for_duel(15.0)
	if not _check(duel != null, "alpha enters dedicated_duel scene"):
		return

	# First duel: identity, snapshots, feedback and movement.
	_check(duel.get_local_slot() == 1, "alpha duel slot 1")
	_check(duel.get_local_hero() == duel.get_knight(), "alpha controls Knight")
	_check(duel.get_remote_hero() == duel.get_crimson_knight(), "alpha remote hero is CrimsonKnight")
	_check(_phase_of_duel(duel) == DedicatedRoomClient.Phase.IN_MATCH, "alpha client phase in_match")
	_check(duel.is_session_active() and not duel.is_match_over(), "alpha duel session active")
	_check(duel.get_hud().get_enemy_panel() != null, "alpha HUD has enemy panel")
	var got_snapshot: bool = await _wait_until(func() -> bool:
		return duel.has_client_snapshot() and duel.get_remote_hero() != null
	, 5.0)
	if not _check(got_snapshot, "alpha receives room snapshots"):
		return
	client = duel.get_client()
	# Out-of-bounds move is rejected by the server simulation with feedback.
	_check(client.request_move(Vector3(500.0, 0.0, 500.0)) == OK, "alpha out-of-bounds request sent")
	var oob_feedback: bool = await _wait_until(func() -> bool:
		var hud: MatchHud = duel.get_hud()
		return hud.is_feedback_visible() and hud.get_feedback_text().contains("outside the valley")
	, 3.0)
	_check(oob_feedback, "alpha sees outside-the-valley feedback")
	# A valid ground move to the valley centre moves the hero through
	# authoritative snapshots (keeps both heroes on reachable navmesh).
	var start_pos: Vector3 = duel.get_knight().global_position
	var destination := Vector3(0.0, 0.0, 0.0)
	_check(client.request_move(destination) == OK, "alpha move request sent")
	var moved: bool = await _wait_until(func() -> bool:
		return _flat_distance(duel.get_knight().global_position, start_pos) > 2.0
	, 6.0)
	_check(moved, "alpha hero moves from snapshots")
	var near_center: bool = await _wait_until(func() -> bool:
		return _flat_distance(duel.get_knight().global_position, destination) <= 0.6
	, 6.0)
	_check(near_center, "alpha hero reaches the valley centre")
	var stop_error: Error = client.request_stop()
	_check(stop_error == OK, "alpha stop request accepted")
	print("MARKER alpha IN_MATCH")

	# Beta kills the idle alpha hero with real server-side combat.
	var ended: bool = await _wait_until(func() -> bool:
		return duel.is_match_over()
	, 45.0)
	if not _check(ended, "alpha sees match end after KO"):
		return
	_check(duel.get_winner_slot() == 2, "alpha match winner slot 2")
	var hud: MatchHud = duel.get_hud()
	_check(hud.is_result_visible(), "alpha result overlay visible")
	_check(hud.get_result_title() == "DEFEAT", "alpha result title DEFEAT")
	_check(not hud.get_result_message().is_empty(), "alpha result message present")
	_check(_phase_of_duel(duel) == DedicatedRoomClient.Phase.MATCH_OVER, "alpha client phase match_over")
	_check(duel.get_client().get_match_winner_slot() == 2, "alpha client recorded winner slot 2")
	_check(_hero_health(duel.get_knight()) <= 0.01, "alpha knight health replicated to 0")
	_check(_hero_at_full_health(duel.get_crimson_knight()), "alpha sees beta at full health")

	# Enter on the result overlay -> rematch ready via submit_set_ready(true).
	var old_id: int = duel.get_instance_id()
	duel.press_enter_on_result()
	_check(await _wait_until(func() -> bool:
		return is_instance_valid(duel) and duel.is_rematch_requested()
	, 2.0), "alpha rematch ready sent")
	print("MARKER alpha REMATCH_READY")
	var rematch_duel: DedicatedDuelClient = await _wait_for_duel(15.0, old_id)
	if not _check(rematch_duel != null, "alpha enters rematch duel scene"):
		return
	_check(rematch_duel.get_local_slot() == 1, "alpha rematch slot 1")
	var rematch_live: bool = await _wait_until(func() -> bool:
		return rematch_duel.has_client_snapshot() and not rematch_duel.is_match_over() and rematch_duel.is_session_active()
	, 6.0)
	if not _check(rematch_live, "alpha rematch receives fresh snapshots"):
		return
	# Signal beta that alpha has observed the live rematch before beta leaves
	# mid-match (otherwise the forfeit can race alpha's scene hand-off).
	_write_rematch_sync()
	_check(_phase_of_duel(rematch_duel) == DedicatedRoomClient.Phase.IN_MATCH, "alpha rematch player phase in_match")
	_check(not rematch_duel.get_hud().is_result_visible(), "alpha rematch result overlay hidden")
	_check(_hero_at_full_health(rematch_duel.get_knight()), "alpha rematch hero at full health")
	_check(_hero_at_full_health(rematch_duel.get_crimson_knight()), "alpha rematch opponent at full health")
	_check(rematch_duel.get_client().get_room_state().get("match_index", 0) == 2, "alpha rematch match_index 2")
	print("MARKER alpha REMATCH_STARTED")

	# Beta leaves mid-rematch -> server forfeits the match to alpha.
	var forfeit_ended: bool = await _wait_until(func() -> bool:
		return rematch_duel.is_match_over()
	, 12.0)
	if not _check(forfeit_ended, "alpha sees forfeit match end"):
		return
	_check(rematch_duel.get_winner_slot() == 1, "alpha forfeit winner slot 1")
	var forfeit_hud: MatchHud = rematch_duel.get_hud()
	_check(forfeit_hud.is_result_visible() and forfeit_hud.get_result_title() == "VICTORY", "alpha forfeit VICTORY overlay")
	var opponent_noted: bool = await _wait_until(func() -> bool:
		return forfeit_hud.get_result_message().contains("Opponent left the room.")
	, 3.0)
	_check(opponent_noted, "alpha sees opponent-left note")

	# Esc returns to the server browser, still seated in the waiting room.
	rematch_duel.press_escape_on_result()
	var browser2: ServerBrowser = await _wait_for_browser(8.0)
	if not _check(browser2 != null, "alpha returns to server browser"):
		return
	var restored: bool = await _wait_until(func() -> bool:
		return _phase_of_browser(browser2) == DedicatedRoomClient.Phase.IN_ROOM
	, 4.0)
	_check(restored, "alpha browser restored in room")
	_check(browser2.is_lobby_visible() and not browser2.is_browser_visible(), "alpha browser shows lobby")
	_check(browser2.get_slot_label_text(1).contains("Alpha"), "alpha lobby keeps slot 1")
	_check(browser2.get_slot_label_text(2).contains("Empty"), "alpha lobby shows beta seat empty")
	_check(browser2.get_status_text().contains("Alpha"), "alpha browser restores player name")
	print("MARKER alpha BACK_IN_LOBBY")

	# Hold the waiting room briefly so beta's browser can observe room-1 still
	# open with Alpha alone (wall-clock, not frame count: headless is uncapped).
	var hold_until: int = Time.get_ticks_msec() + 2500
	while Time.get_ticks_msec() < hold_until:
		await process_frame

	# Leave the waiting room, confirm empty browser, disconnect, back to menu.
	browser2.press_leave_room()
	var lobby_again: bool = await _wait_until(func() -> bool:
		return _phase_of_browser(browser2) == DedicatedRoomClient.Phase.IN_LOBBY
	, 4.0)
	_check(lobby_again, "alpha leaves waiting room")
	_check(browser2.is_browser_visible() and not browser2.is_lobby_visible(), "alpha browser visible after leave")
	var rows_empty: bool = await _wait_until(func() -> bool:
		return browser2.get_client().get_rooms().is_empty() and browser2.get_room_row_ids().is_empty()
	, 4.0)
	_check(rows_empty, "alpha sees empty room list after leaving")
	_check(browser2.is_empty_state_visible(), "alpha empty state visible again")
	browser2.press_disconnect()
	var gone: bool = await _wait_until(func() -> bool:
		return _phase_of_browser(browser2) == DedicatedRoomClient.Phase.DISCONNECTED
	, 3.0)
	_check(gone and browser2.get_status_text() == "Not connected.", "alpha disconnects cleanly")
	browser2.press_back_to_menu()
	var at_menu: bool = await _wait_until(func() -> bool:
		return current_scene != null and current_scene.scene_file_path == MAIN_MENU_SCENE_PATH
	, 6.0)
	_check(at_menu, "alpha back to menu opens main_menu scene")
	print("MARKER alpha DONE")


# --- Beta: joins room-1, wins duel 1 by KO, rematch, leaves mid-match ----------

func _run_beta() -> void:
	var browser: ServerBrowser = _load_browser()
	if not _check(browser != null, "beta browser scene loads"):
		return
	await process_frame
	browser.set_connection_fields(_address, str(_port), "Beta")
	browser.press_connect()
	var client: DedicatedRoomClient = browser.get_client()
	var connected: bool = await _wait_until(func() -> bool:
		return _phase_of_client(client) == DedicatedRoomClient.Phase.IN_LOBBY
	, 10.0)
	if not _check(connected, "beta connects to lobby"):
		return
	var listed: bool = await _wait_until(func() -> bool:
		return client.get_rooms().size() == 1 and browser.get_room_row_ids().has("room-1")
	, 8.0)
	_check(listed, "beta sees one open room")
	var rows: Array = client.get_rooms()
	if rows.size() == 1:
		var summary: Dictionary = rows[0] as Dictionary
		_check(summary.get("room_id", "") == "room-1" and summary.get("name", "") == "Alpha's Room", "beta room-1 summary")
		_check(summary.get("state", &"") == &"waiting", "beta room-1 waiting")
		_check(int(summary.get("player_count", 0)) == 1 and summary.get("player_names", []) == ["Alpha"], "beta sees Alpha waiting")
	browser.press_join_room("room-1")
	var joined: bool = await _wait_until(func() -> bool:
		return _phase_of_client(client) == DedicatedRoomClient.Phase.IN_ROOM
	, 4.0)
	if not _check(joined, "beta joins room-1"):
		return
	_check(client.get_local_slot() == 2, "beta assigned slot 2")
	_check(client.get_room_state().get("name", "") == "Alpha's Room", "beta room name")
	_check(browser.is_lobby_visible() and not browser.is_browser_visible(), "beta lobby visible")
	_check(browser.get_slot_label_text(1).contains("Alpha") and browser.get_slot_label_text(2).contains("Beta") and browser.get_slot_label_text(2).contains("(You)"), "beta lobby slot labels")
	_check(_is_player_ready(client.get_room_state(), 1), "beta sees Alpha already ready")
	print("MARKER beta JOINED_ROOM")

	browser.press_ready()
	var duel: DedicatedDuelClient = await _wait_for_duel(12.0)
	if not _check(duel != null, "beta enters dedicated_duel scene"):
		return
	_check(duel.get_local_slot() == 2, "beta duel slot 2")
	_check(duel.get_local_hero() == duel.get_crimson_knight(), "beta controls CrimsonKnight")
	_check(duel.get_remote_hero() == duel.get_knight(), "beta remote hero is Knight")
	_check(_phase_of_duel(duel) == DedicatedRoomClient.Phase.IN_MATCH, "beta client phase in_match")
	_check(duel.is_session_active() and not duel.is_match_over(), "beta duel session active")
	var got_snapshot: bool = await _wait_until(func() -> bool:
		return duel.has_client_snapshot()
	, 5.0)
	if not _check(got_snapshot, "beta receives room snapshots"):
		return
	client = duel.get_client()
	print("MARKER beta IN_MATCH")

	# Walk next to Alpha with real move intents, then attack slot 1.
	var local_hero: HeroEntity = duel.get_crimson_knight()
	var remote_hero: HeroEntity = duel.get_knight()
	var approach_deadline: int = Time.get_ticks_msec() + 14000
	var in_range: bool = false
	var frames_until_reissue: int = 0
	while Time.get_ticks_msec() < approach_deadline:
		if _flat_distance(local_hero.global_position, remote_hero.global_position) <= 1.85:
			in_range = true
			break
		frames_until_reissue -= 1
		if frames_until_reissue <= 0:
			frames_until_reissue = 12
			var away: Vector3 = local_hero.global_position - remote_hero.global_position
			away.y = 0.0
			if away.length_squared() < 0.0001:
				away = Vector3.RIGHT
			var target: Vector3 = remote_hero.global_position + away.normalized() * 1.45
			client.request_move(target)
		await process_frame
	if not _check(in_range, "beta walks into attack range"):
		return
	_check(client.request_stop() == OK, "beta stops before attacking")
	var closed: bool = await _wait_until(func() -> bool:
		return _flat_distance(local_hero.global_position, remote_hero.global_position) <= 2.2
	, 2.0)
	_check(closed, "beta stays in attack range after stop")
	_check(client.request_attack(1) == OK, "beta attack request accepted")
	var remote_max_health: float = _hero_max_health(remote_hero)
	var first_hit: bool = await _wait_until(func() -> bool:
		return remote_max_health > 0.0 and _hero_health(remote_hero) < remote_max_health - 0.01
	, 5.0)
	_check(first_hit, "beta sees first hit damage on alpha")
	_check(_hero_at_full_health(local_hero), "beta hero stays undamaged")
	print("MARKER beta FIRST_HIT")

	var ended: bool = await _wait_until(func() -> bool:
		return duel.is_match_over()
	, 45.0)
	if not _check(ended, "beta sees match end after KO"):
		return
	_check(duel.get_winner_slot() == 2, "beta match winner slot 2")
	var hud: MatchHud = duel.get_hud()
	_check(hud.is_result_visible() and hud.get_result_title() == "VICTORY", "beta result overlay VICTORY")
	_check(_phase_of_duel(duel) == DedicatedRoomClient.Phase.MATCH_OVER, "beta client phase match_over")
	_check(duel.get_client().get_match_winner_slot() == 2, "beta client recorded winner slot 2")
	_check(_hero_health(remote_hero) <= 0.01, "beta sees alpha health 0")
	_check(_hero_at_full_health(local_hero), "beta hero survives with full health")

	# Rematch: Enter -> both ready -> server starts match 2 -> scene reloads fresh.
	var old_id: int = duel.get_instance_id()
	duel.press_enter_on_result()
	_check(await _wait_until(func() -> bool:
		return is_instance_valid(duel) and duel.is_rematch_requested()
	, 2.0), "beta rematch ready sent")
	print("MARKER beta REMATCH_READY")
	var rematch_duel: DedicatedDuelClient = await _wait_for_duel(15.0, old_id)
	if not _check(rematch_duel != null, "beta enters rematch duel scene"):
		return
	_check(rematch_duel.get_local_slot() == 2, "beta rematch slot 2")
	_check(_phase_of_duel(rematch_duel) == DedicatedRoomClient.Phase.IN_MATCH, "beta rematch player phase in_match")
	var rematch_live: bool = await _wait_until(func() -> bool:
		return rematch_duel.has_client_snapshot() and not rematch_duel.is_match_over() and rematch_duel.is_session_active()
	, 6.0)
	if not _check(rematch_live, "beta rematch receives fresh snapshots"):
		return
	_check(not rematch_duel.get_hud().is_result_visible(), "beta rematch result overlay hidden")
	_check(_hero_at_full_health(rematch_duel.get_crimson_knight()), "beta rematch hero at full health")
	_check(_hero_at_full_health(rematch_duel.get_knight()), "beta rematch opponent at full health")
	_check(rematch_duel.get_client().get_room_state().get("match_index", 0) == 2, "beta rematch match_index 2")
	print("MARKER beta REMATCH_STARTED")
	# Wait until alpha has entered the live rematch before leaving, so the
	# forfeit does not race alpha's rematch scene hand-off.
	var alpha_synced: bool = await _wait_until(func() -> bool:
		return FileAccess.file_exists(_rematch_sync_path())
	, 8.0)
	_check(alpha_synced, "beta waits for alpha rematch ready")

	# Leave mid-rematch -> forfeit; ROOM LEFT overlay -> Enter -> browser.
	_check(rematch_duel.get_client().request_leave_room() == OK, "beta leave request sent")
	var left_overlay: bool = await _wait_until(func() -> bool:
		var over_hud: MatchHud = rematch_duel.get_hud()
		return rematch_duel.is_match_over() and over_hud.is_result_visible() and over_hud.get_result_title() == "ROOM LEFT"
	, 5.0)
	_check(left_overlay, "beta sees ROOM LEFT overlay")
	rematch_duel.press_enter_on_result()
	var browser2: ServerBrowser = await _wait_for_browser(8.0)
	if not _check(browser2 != null, "beta returns to server browser"):
		return
	var in_lobby: bool = await _wait_until(func() -> bool:
		return _phase_of_browser(browser2) == DedicatedRoomClient.Phase.IN_LOBBY
	, 4.0)
	_check(in_lobby, "beta browser restored in lobby")
	_check(browser2.is_browser_visible() and not browser2.is_lobby_visible(), "beta browser visible after leave")
	var sees_room: bool = await _wait_until(func() -> bool:
		return browser2.get_client().get_rooms().size() == 1 and browser2.get_room_row_ids() == (["room-1"] as Array[String])
	, 5.0)
	_check(sees_room, "beta sees room-1 still open for Alpha")
	var after_rows: Array = browser2.get_client().get_rooms()
	if after_rows.size() == 1:
		var remaining: Dictionary = after_rows[0] as Dictionary
		_check(int(remaining.get("player_count", 0)) == 1 and remaining.get("player_names", []) == ["Alpha"], "beta sees Alpha alone in room-1")
	browser2.press_disconnect()
	var gone: bool = await _wait_until(func() -> bool:
		return _phase_of_browser(browser2) == DedicatedRoomClient.Phase.DISCONNECTED
	, 3.0)
	_check(gone and browser2.get_status_text() == "Not connected.", "beta disconnects cleanly")
	print("MARKER beta DONE")
