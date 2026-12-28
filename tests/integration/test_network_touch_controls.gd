extends "res://tests/framework/test_case.gd"
## Targeted integration tests for SkirmishTouchControls in the real networked
## skirmish match scene (NetworkSkirmishMatch + NetworkMatchInput + shared HUD,
## driven by a fake bridge like test_network_skirmish_match.gd). Touch events go
## through Input.parse_input_event so Godot's emulated mouse runs exactly as on
## a phone/tablet, and touch commands must become real network intents through
## the existing NetworkMatchIntents/NetworkMatchInput path.

class FakeBridge extends DedicatedServerBridge:
	var connected: bool = true
	var commands: Array[Dictionary] = []
	var acks: Array = []
	var resyncs: Array = []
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

	func request_chat(channel: StringName, text: String) -> Error:
		return OK

	func request_chat_history() -> Error:
		chat_history_requests += 1
		return OK


const SEED: int = 4242
const ROOM_ID: String = "room-1"
const WORKER_ID: int = 11
const ENEMY_ID: int = 13


func before_each() -> void:
	SkirmishTouchControls.reset_hint_session_for_tests()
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


func _room_state() -> Dictionary:
	var roster: MatchRoster = MatchRoster.create_lobby(1001, "Alpha", &"four")
	roster.set_seed(SEED)
	roster.set_player_kind(2, MatchRoster.KIND_HUMAN, 2002, "Beta")
	roster.set_player_kind(3, MatchRoster.KIND_AI)
	roster.set_player_kind(4, MatchRoster.KIND_CLOSED)
	roster.apply_team_mode(&"two_teams")
	roster.set_slot_nation(1, &"nation.aurelith")
	roster.set_slot_nation(2, &"nation.ironvale")
	roster.set_slot_team(1, 1)
	roster.set_slot_team(2, 2)
	roster.set_slot_team(3, 2)
	roster.resolve_names(SEED)
	return {
		"room_id": ROOM_ID, "name": "Skirmish Arena", "state": &"in_match",
		"max_players": 4, "mode": &"skirmish",
		"roster": roster.to_dict(),
		"match_options": {
			"fog_of_war_enabled": true, "heroes_enabled": true, "territory_enabled": true,
			"starting_age_id": "age.outpost", "score_target": 600, "match_time_limit_seconds": 900,
		},
		"players": [
			{"slot": 1, "name": "Alpha", "is_ai": false, "connected": true},
			{"slot": 2, "name": "Beta", "is_ai": false, "connected": true},
			{"slot": 3, "name": "AI 3", "is_ai": true, "connected": true},
		],
	}


func _players() -> Dictionary:
	var entry: Dictionary = {
		"wood": 185, "stone": 100, "gold": 80, "food": 65, "age": &"age.outpost", "score": 65,
		"eliminated": false, "pop_used": 4, "pop_cap": 20, "age_advancing": false,
		"age_progress": 0.0, "age_remaining": 0.0, "research_id": &"", "research_progress": 0.0,
		"research_remaining": 0.0,
	}
	return {1: entry.duplicate(true), 2: entry.duplicate(true), 3: entry.duplicate(true)}


func _ent(id: int, kind: StringName, owner: int, def_id: StringName, x: float, z: float) -> Dictionary:
	return {
		"id": id, "kind": kind, "owner": owner, "def_id": def_id, "x": x, "y": 0.0, "z": z,
		"health": 100.0, "max_health": 100.0, "state": &"idle", "construction": 1.0,
	}


func _entities() -> Array:
	return [
		_ent(10, &"building", 1, &"building.town_center", 0.0, 0.0),
		_ent(WORKER_ID, &"unit", 1, &"unit.worker", 2.0, 2.0),
		_ent(12, &"unit", 1, &"hero.aurelith_dawnmarshal", 1.0, 3.0),
		_ent(ENEMY_ID, &"unit", 2, &"unit.worker", 20.0, 20.0),
	]


func _mount_match() -> Dictionary:
	var room_state: Dictionary = _room_state()
	NetworkSkirmishMatch.remember_handoff(room_state, 1, "")
	var packed: PackedScene = load("res://scenes/match/network_skirmish_match.tscn") as PackedScene
	var match_node: NetworkSkirmishMatch = packed.instantiate() as NetworkSkirmishMatch
	var old_bridge: Node = match_node.get_node("Bridge")
	match_node.remove_child(old_bridge)
	old_bridge.free()
	var fake := FakeBridge.new()
	fake.name = "Bridge"
	match_node.add_child(fake)
	add_root_node(match_node)
	await wait_physics_frames(3)
	var rig: RtsCameraController = match_node.get_camera_rig()
	rig.edge_pan_enabled = false
	rig.smooth_speed = 0.0
	var snapshot: Dictionary = {
		"kind": "skirmish", "seq": 1, "tick": 2, "elapsed": 5.0,
		"players": _players(), "entities": _entities(), "resources": [], "sites": [],
		"winner_player_id": 0, "winner_team_id": 0, "you_slot": 0,
	}
	match_node.get_skirmish_client().snapshot_accepted.emit(snapshot)
	await wait_physics_frames(2)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	return {"match": match_node, "bridge": fake}


func _to_window(canvas_position: Vector2) -> Vector2:
	return get_scene_tree().root.get_final_transform() * canvas_position


func _touch(index: int, pressed: bool, canvas_position: Vector2) -> void:
	var event: InputEventScreenTouch = InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = _to_window(canvas_position)
	Input.parse_input_event(event)
	await get_scene_tree().process_frame


func _drag(index: int, canvas_position: Vector2, relative: Vector2 = Vector2.ZERO) -> void:
	var event: InputEventScreenDrag = InputEventScreenDrag.new()
	event.index = index
	event.position = _to_window(canvas_position)
	event.relative = relative
	Input.parse_input_event(event)
	await get_scene_tree().process_frame


func _two_finger_tap(centroid: Vector2, spread: float = 40.0) -> void:
	await _touch(0, true, centroid + Vector2(-spread, 0.0))
	await _touch(1, true, centroid + Vector2(spread, 0.0))
	await _drag(0, centroid + Vector2(-spread + 2.0, 1.0))
	await _drag(1, centroid + Vector2(spread - 2.0, 1.0))
	await _touch(0, false, centroid + Vector2(-spread + 2.0, 1.0))
	await _touch(1, false, centroid + Vector2(spread - 2.0, 1.0))


func _focus_and_screen(match_node: NetworkSkirmishMatch, world_point: Vector3) -> Vector2:
	var rig: RtsCameraController = match_node.get_camera_rig()
	rig.set_focus_immediate(world_point)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	return rig.get_camera().unproject_position(world_point)


func _last_command(bridge: FakeBridge) -> Dictionary:
	if bridge.commands.is_empty():
		return {}
	return bridge.commands[bridge.commands.size() - 1]


func _find_open_ground(match_node: NetworkSkirmishMatch, origin: Vector3) -> Vector2:
	var presenter: NetworkMatchPresenter = match_node.get_presenter()
	var camera: Camera3D = match_node.get_camera_rig().get_camera()
	for offset: Vector3 in [Vector3(4.5, 0.0, 2.5), Vector3(-4.5, 0.0, 2.5), Vector3(4.5, 0.0, -2.5), Vector3(-4.5, 0.0, -2.5)]:
		var screen: Vector2 = await _focus_and_screen(match_node, origin + offset)
		var picked: Dictionary = presenter.pick_at_screen(screen, camera)
		if String(picked.get("type", "none")) == "none":
			return screen
	return Vector2.ZERO


func test_network_match_attaches_touch_layer_and_sends_move_and_attack_intents() -> void:
	var mounted: Dictionary = await _mount_match()
	var match_node: NetworkSkirmishMatch = mounted["match"] as NetworkSkirmishMatch
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	var input: NetworkMatchInput = match_node.get_input()
	var touch: SkirmishTouchControls = match_node.get_touch_controls()
	assert_not_null(touch, "NetworkSkirmishMatch auto-attaches the touch layer")
	if touch == null:
		return
	assert_eq(touch.name, &"SkirmishTouch")
	assert_eq(touch.get_parent(), match_node, "layer lives in the network match tree")
	assert_eq(touch.process_mode, Node.PROCESS_MODE_PAUSABLE, "touch layer pauses under Help/Inspect modals")
	assert_true(input.are_commands_enabled(), "network input is live after the first snapshot")
	assert_true(touch.get_rules().is_idle(), "touch rules start idle")
	assert_not_null(match_node.get_hud().get_minimap(), "shared HUD minimap present")

	# One-finger tap selects the own worker through emulated mouse + NetworkMatchInput.
	var worker_screen: Vector2 = await _focus_and_screen(match_node, Vector3(2.0, 0.0, 2.0))
	await _touch(0, true, worker_screen)
	await _touch(0, false, worker_screen)
	await get_scene_tree().process_frame
	assert_true(input.get_selection().has(WORKER_ID), "one-finger tap selects own worker")
	assert_eq(touch.get_command_gesture_count(), 0, "plain tap issues no context command")

	# Two-finger tap on open ground -> network move intent.
	var ground_screen: Vector2 = await _find_open_ground(match_node, Vector3(2.0, 0.0, 2.0))
	assert_true(ground_screen != Vector2.ZERO, "found open ground beside the worker")
	if ground_screen == Vector2.ZERO:
		return
	var commands_before: int = bridge.commands.size()
	await _two_finger_tap(ground_screen)
	assert_eq(touch.get_command_gesture_count(), 1, "two-finger tap fires one context command")
	assert_eq(touch.get_last_command_source(), &"two_finger_tap")
	assert_eq(bridge.commands.size(), commands_before + 1, "touch command reached the network bridge")
	var move_command: Dictionary = _last_command(bridge)
	assert_eq(move_command.get("action"), &"move", "two-finger tap on ground sends a move intent")
	assert_eq(move_command.get("entity_ids"), [WORKER_ID] as Array[int], "only the selected own worker moves")
	assert_true((move_command.get("destination", Vector3.ZERO) as Vector3).length() > 0.0, "move destination present")
	assert_true(input.get_selection().has(WORKER_ID), "two-finger tap keeps selection")

	# Two-finger tap on a visible enemy -> network attack intent.
	var enemy_screen: Vector2 = await _focus_and_screen(match_node, Vector3(20.0, 0.0, 20.0))
	var picked: Dictionary = match_node.get_presenter().pick_at_screen(enemy_screen, match_node.get_camera_rig().get_camera())
	assert_eq(String(picked.get("type", "")), "entity", "enemy projected under the tap")
	assert_eq(int(picked.get("id", 0)), ENEMY_ID, "picked entity is the enemy worker")
	commands_before = bridge.commands.size()
	await _two_finger_tap(enemy_screen)
	assert_eq(touch.get_command_gesture_count(), 2, "enemy two-finger tap fires a command")
	assert_eq(bridge.commands.size(), commands_before + 1, "attack intent sent to the network bridge")
	var attack_command: Dictionary = _last_command(bridge)
	assert_eq(attack_command.get("action"), &"attack", "two-finger tap on enemy sends an attack intent")
	assert_eq(attack_command.get("unit_ids"), [WORKER_ID] as Array[int], "selected own worker attacks")
	assert_eq(int(attack_command.get("target_entity_id", 0)), ENEMY_ID, "attack targets the picked enemy")
	assert_true(input.get_selection().has(WORKER_ID), "attack gesture keeps selection")

	# Long-press on open ground -> one move intent (same route as right-click).
	var origin: Vector3 = Vector3(2.0, 0.0, 2.0)
	var long_press_screen: Vector2 = await _find_open_ground(match_node, origin)
	if long_press_screen != Vector2.ZERO:
		commands_before = bridge.commands.size()
		await _touch(0, true, long_press_screen)
		assert_eq(touch.get_rules().get_state(), TouchGestureRules.State.ONE_FINGER, "long-press starts tracking")
		await get_scene_tree().create_timer(TouchGestureRules.LONG_PRESS_SECONDS + 0.12).timeout
		assert_eq(touch.get_command_gesture_count(), 3, "long-press fires one context command")
		assert_eq(touch.get_last_command_source(), &"long_press")
		assert_true(touch.is_suppressing_emulated_mouse(), "long-press suppresses the pending emulated left release")
		await _touch(0, false, long_press_screen)
		assert_eq(bridge.commands.size(), commands_before + 1, "long-press produced exactly one network intent")
		assert_eq(_last_command(bridge).get("action"), &"move")
		assert_true(input.get_selection().has(WORKER_ID), "emulated release after long-press did not clear selection")
		assert_true(touch.get_rules().is_idle(), "gesture ends after release")
		assert_false(touch.is_suppressing_emulated_mouse())

	# Camera two-finger pan still drives the shared RtsCameraController.
	var rig: RtsCameraController = match_node.get_camera_rig()
	var view_center: Vector2 = get_scene_tree().root.get_visible_rect().size * 0.5
	rig.set_focus_immediate(Vector3.ZERO)
	await get_scene_tree().process_frame
	var focus_before: Vector3 = rig.get_focus_point()
	var pan_a: Vector2 = view_center + Vector2(-60.0, 0.0)
	var pan_b: Vector2 = view_center + Vector2(60.0, 0.0)
	await _touch(0, true, pan_a)
	await _touch(1, true, pan_b)
	await _drag(0, pan_a + Vector2(64.0, 0.0), Vector2(64.0, 0.0))
	await _drag(1, pan_b + Vector2(64.0, 0.0), Vector2(64.0, 0.0))
	await get_scene_tree().process_frame
	await _touch(0, false, pan_a + Vector2(64.0, 0.0))
	await _touch(1, false, pan_b + Vector2(64.0, 0.0))
	assert_true(rig.get_focus_point().distance_to(focus_before) > 0.5, "two-finger drag pans the network camera")
	assert_eq(touch.get_command_gesture_count(), 3, "pan issues no extra command")


func test_hud_pause_help_and_reconnect_block_network_touch() -> void:
	var mounted: Dictionary = await _mount_match()
	var match_node: NetworkSkirmishMatch = mounted["match"] as NetworkSkirmishMatch
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	var input: NetworkMatchInput = match_node.get_input()
	var hud: SkirmishHud = match_node.get_hud()
	var touch: SkirmishTouchControls = match_node.get_touch_controls()
	if touch == null:
		fail("touch layer missing")
		return
	var rig: RtsCameraController = match_node.get_camera_rig()
	rig.set_focus_immediate(Vector3(2.0, 0.0, 2.0))
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var center: Vector2 = await _find_open_ground(match_node, Vector3(2.0, 0.0, 2.0))
	assert_true(center != Vector2.ZERO, "found open ground for touch commands")
	if center == Vector2.ZERO:
		return
	input.select_ids([WORKER_ID], false)
	await get_scene_tree().process_frame

	# World two-finger tap baseline through the same path as right-click.
	await _two_finger_tap(center)
	assert_eq(touch.get_command_gesture_count(), 1, "world two-finger tap issues a command")
	assert_eq(_last_command(bridge).get("action"), &"move", "world two-finger tap sends move")
	assert_true(input.get_selection().has(WORKER_ID), "selection preserved")

	# Touch starting on HUD (minimap) is GUI-owned: no world command, no pinch/pan.
	var minimap: Control = hud.get_minimap() as Control
	assert_not_null(minimap, "HUD minimap exists")
	if minimap == null:
		return
	var minimap_center: Vector2 = minimap.get_global_rect().get_center()
	var distance_before: float = rig.get_camera().position.length()
	var camera_drags: Array[int] = [0]
	touch.touch_gesture.connect(func(kind: StringName, _pos: Vector2, _detail: Dictionary) -> void:
		if kind == &"multi_drag":
			camera_drags[0] += 1
	)
	await _touch(0, true, minimap_center)
	assert_true(touch.get_rules().is_idle(), "touch over HUD does not start a world gesture")
	assert_true(touch.has_passive_gesture(), "HUD-owned touch is tracked as passive")
	await _touch(1, true, center)
	assert_true(touch.get_rules().is_idle(), "second finger cannot hijack a HUD-owned gesture")
	await _drag(0, minimap_center + Vector2(40.0, 0.0), Vector2(40.0, 0.0))
	await _drag(1, center + Vector2(90.0, 0.0), Vector2(90.0, 0.0))
	await _touch(0, false, minimap_center + Vector2(40.0, 0.0))
	await _touch(1, false, center + Vector2(90.0, 0.0))
	assert_false(touch.has_passive_gesture(), "passive gesture clears when fingers lift")
	assert_eq(touch.get_command_gesture_count(), 1, "HUD gesture issued no network command")
	assert_eq(bridge.commands.size(), 1, "HUD gesture sent nothing to the bridge")
	assert_almost_eq(rig.get_camera().position.length(), distance_before, 0.1, "HUD gesture never pinches the network camera")
	assert_eq(camera_drags[0], 0, "HUD gesture never drives the touch camera pan/pinch")
	assert_false(touch.is_suppressing_emulated_mouse(), "HUD gesture never swallows emulated mouse")

	# Shared PauseMenu blocks touch world commands and cancels any active gesture.
	assert_true(hud.press_menu_button(), "shared HUD menu button opens the pause menu")
	await get_scene_tree().process_frame
	assert_true(match_node.is_pause_menu_open(), "pause menu open")
	assert_false(input.are_commands_enabled(), "network touch input disabled under pause")
	assert_true(touch.get_rules().is_idle(), "gesture cancelled when pause opens")
	var commands_at_pause: int = bridge.commands.size()
	await _two_finger_tap(center)
	assert_eq(touch.get_command_gesture_count(), 1, "no touch command while paused")
	assert_eq(bridge.commands.size(), commands_at_pause, "nothing sent to bridge while paused")
	assert_false(touch.is_suppressing_emulated_mouse(), "paused touches never suppress UI mouse")
	match_node.close_pause_menu()
	await get_scene_tree().process_frame
	assert_true(input.are_commands_enabled(), "touch commands restored after closing pause")

	# Help overlay pauses the scene tree; pausable touch layer + interactive gate block it.
	hud.open_help(&"")
	await get_scene_tree().process_frame
	assert_true(hud.is_help_open(), "help overlay open")
	var commands_at_help: int = bridge.commands.size()
	await _two_finger_tap(center)
	assert_eq(touch.get_command_gesture_count(), 1, "no touch command while help modal is open")
	assert_eq(bridge.commands.size(), commands_at_help, "nothing sent to bridge while help modal is open")
	assert_true(touch.get_rules().is_idle(), "help modal leaves touch rules idle")
	hud.close_help()
	await get_scene_tree().process_frame
	assert_false(hud.is_help_open(), "help overlay closed")

	# Server pause (reconnecting opponent) blocks touch too, then resumes cleanly.
	bridge.match_paused_received.emit({
		"paused": true, "players": [{"slot": 2, "name": "Beta", "remaining_ms": 5000}],
		"min_remaining_ms": 5000, "label": "Beta disconnected",
	})
	await get_scene_tree().process_frame
	assert_true(match_node.is_paused_for_reconnect(), "server pause active")
	assert_false(input.are_commands_enabled(), "world touch commands blocked during reconnect pause")
	await _two_finger_tap(center)
	assert_eq(touch.get_command_gesture_count(), 1, "no touch command during reconnect pause")
	assert_eq(bridge.commands.size(), commands_at_help, "nothing sent during reconnect pause")
	bridge.match_resumed_received.emit(_room_state())
	await get_scene_tree().process_frame
	assert_false(match_node.is_paused_for_reconnect(), "server pause cleared")

	# World touch works again after pause/help/reconnect gates clear.
	await _two_finger_tap(center)
	assert_eq(touch.get_command_gesture_count(), 2, "world two-finger tap works again after gates clear")
	assert_eq(bridge.commands.size(), commands_at_help + 1, "resumed touch command reached the bridge")
	assert_eq(_last_command(bridge).get("action"), &"move")
