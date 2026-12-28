extends "res://tests/framework/test_case.gd"
## Integration tests for the networked skirmish match scene driven by a fake
## bridge (no ENet): real scene tree, real TestValleyMap + deterministic map
## rebuild, real DedicatedRoomClient/SkirmishRoomClient mirrors, presenter,
## input controller, HUD, chat panel and result/pause overlays.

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


const SEED: int = 4242
const ROOM_ID: String = "room-1"


func before_each() -> void:
	SkirmishLobby.pending_launch = {}
	DedicatedConnectionState.reset()


func after_each() -> void:
	SkirmishLobby.pending_launch = {}
	DedicatedConnectionState.reset()


func _room_state(seed_value: int = SEED) -> Dictionary:
	var roster: MatchRoster = MatchRoster.create_lobby(1001, "Alpha", &"four")
	roster.set_seed(seed_value)
	roster.set_player_kind(2, MatchRoster.KIND_HUMAN, 2002, "Beta")
	roster.set_player_kind(3, MatchRoster.KIND_AI)
	roster.set_player_kind(4, MatchRoster.KIND_CLOSED)
	roster.apply_team_mode(&"two_teams")
	roster.set_slot_nation(1, &"nation.aurelith")
	roster.set_slot_nation(2, &"nation.ironvale")
	roster.set_slot_team(1, 1)
	roster.set_slot_team(2, 2)
	roster.set_slot_team(3, 2)
	roster.resolve_names(seed_value)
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
	await wait_physics_frames(3)
	return {"match": match_node, "bridge": fake, "room": room_state}


func _players(alpha_wood: int = 200, beta_wood: int = 150) -> Dictionary:
	return {
		1: {"wood": alpha_wood, "stone": 100, "gold": 50, "food": 100, "age": &"age.outpost", "score": 0, "eliminated": false},
		2: {"wood": beta_wood, "stone": 80, "gold": 40, "food": 90, "age": &"age.outpost", "score": 12, "eliminated": false},
		3: {"wood": 150, "stone": 80, "gold": 40, "food": 90, "age": &"age.outpost", "score": 12, "eliminated": false},
	}


func _ent(id: int, kind: StringName, owner: int, def_id: StringName, x: float, z: float, extra: Dictionary = {}) -> Dictionary:
	var entry: Dictionary = {
		"id": id, "kind": kind, "owner": owner, "def_id": def_id, "x": x, "y": 0.0, "z": z,
		"health": 100.0, "max_health": 100.0, "state": &"idle", "construction": 1.0,
	}
	for key: Variant in extra.keys():
		entry[key] = extra[key]
	return entry


func _legacy_snapshot(seq: int, elapsed: float, entities: Array, players: Dictionary, winner_player: int = 0, winner_team: int = 0) -> Dictionary:
	var safe: Array = []
	for raw: Variant in entities:
		var e: Dictionary = raw as Dictionary
		safe.append(SkirmishSnapshot.make_entity_entry(
			int(e["id"]), e["kind"] as StringName, int(e["owner"]), e["def_id"] as StringName,
			Vector3(float(e["x"]), float(e["y"]), float(e["z"])),
			float(e["health"]), float(e["max_health"]), e["state"] as StringName, float(e["construction"])
		))
	return SkirmishSnapshot.build(seq, seq * 2, elapsed, players, safe, winner_player, winner_team)


## Materialized compact-shaped snapshot (same shape SkirmishRoomClient emits
## after applying a compact frame: includes resources + sites).
func _materialized(seq: int, elapsed: float, entities: Array, players: Dictionary, resources: Array = [], sites: Array = []) -> Dictionary:
	return {
		"kind": "skirmish", "seq": seq, "tick": seq * 2, "elapsed": elapsed,
		"players": players, "entities": entities, "resources": resources, "sites": sites,
		"winner_player_id": 0, "winner_team_id": 0, "you_slot": 0,
	}


func _standard_entities() -> Array:
	return [
		_ent(10, &"building", 1, &"building.town_center", 0.0, 0.0, {"health": 800.0, "max_health": 800.0}),
		_ent(11, &"unit", 1, &"unit.worker", 2.0, 2.0),
		_ent(12, &"unit", 1, &"hero.aurelith_dawnmarshal", 1.0, 3.0, {"health": 520.0, "max_health": 520.0}),
		_ent(13, &"unit", 2, &"unit.worker", 20.0, 20.0),
		_ent(22, &"building", 1, &"building.watchtower", 5.0, 1.0, {"health": 360.0, "max_health": 360.0}),
	]


func _push_legacy(bridge: FakeBridge, seq: int, elapsed: float, entities: Array, players: Dictionary = {}) -> void:
	var snap: Dictionary = _legacy_snapshot(seq, elapsed, entities, players if not players.is_empty() else _players())
	bridge.snapshot_received.emit(ROOM_ID, snap)


func test_scene_boots_map_entities_resources_and_hud_from_handoff() -> void:
	var mounted: Dictionary = await _mount_match(_room_state(), 1)
	var match_node: NetworkSkirmishMatch = mounted["match"] as NetworkSkirmishMatch
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	assert_true(match_node.is_session_active(), "session active after handoff boot")
	assert_false(match_node.has_snapshot())
	assert_eq(match_node.get_local_slot(), 1)
	assert_eq(match_node.get_client().get_phase(), DedicatedRoomClient.Phase.IN_MATCH)
	assert_true(match_node.get_skirmish_client().is_in_match())
	assert_eq(bridge.chat_history_requests, 1, "chat history requested on session boot")
	# Map is rebuilt deterministically from room settings (four / seed 4242).
	var presenter: NetworkMatchPresenter = match_node.get_presenter()
	var definition: MapDefinition = presenter.get_map_definition()
	assert_not_null(definition)
	assert_eq(definition.map_size_id, &"four")
	assert_eq(definition.player_capacity, 4)
	assert_eq(presenter.get_map().get_spawn_positions().size(), 3, "one spawn per active seat (2 humans + AI)")
	var roster: MatchRoster = match_node.get_mirror().get_roster()
	assert_eq(roster.seed, SEED)
	assert_eq(match_node.get_camera_rig().focus_bounds, presenter.get_playable_bounds())
	assert_not_null(presenter.get_edge_void())
	var spawn: Vector3 = presenter.get_local_spawn_position()
	assert_almost_eq(spawn.x, presenter.get_map().get_spawn_position_for(1).x, 0.001)
	assert_false(match_node.get_hud().is_result_visible())
	# First snapshot from the server.
	var entities: Array = _standard_entities()
	_push_legacy(bridge, 1, 5.0, entities)
	await wait_physics_frames(1)
	assert_true(match_node.has_snapshot())
	assert_eq(match_node.get_mirror().get_seq(), 1)
	assert_eq(match_node.get_mirror().get_entity_count(), 5)
	assert_eq(presenter.get_view_count(), 5, "every mirrored entity gets a 3D view")
	for entity_id: int in [10, 11, 12, 13, 22]:
		var view: NetworkEntityView = presenter.get_view(entity_id)
		assert_not_null(view, "view %d created" % entity_id)
		if view != null:
			assert_eq(view.view_kind, &"building" if entity_id in [10, 22] else &"unit")
	var tc_view: NetworkEntityView = presenter.get_view(10)
	assert_eq(tc_view.get_selection_radius() >= 0.7, true)
	assert_eq(presenter.get_view(10).team_color, LobbyRosterModel.team_color(1))
	assert_eq(presenter.get_view(13).team_color, LobbyRosterModel.team_color(2))
	# HUD reflects the snapshot.
	var hud: NetworkMatchHud = match_node.get_hud()
	var top_text: String = hud.get_top_bar_text()
	assert_true(top_text.contains("wood=200"), "top bar shows local wood: " + top_text)
	assert_true(top_text.contains("age=Outpost Age"), "top bar shows age")
	assert_true(top_text.contains("clock=00:05"), "top bar shows match clock")
	assert_true(hud.get_roster_rows_text().contains("Alpha"), "roster shows local seat")
	assert_true(hud.get_roster_rows_text().contains("AI 3"), "roster shows AI seat")
	assert_true(hud.get_roster_rows_text().contains("YOU"))
	assert_true(match_node.get_input().is_input_enabled(), "commands enabled once live")
	# Materialized compact-shaped snapshot with resources + territory site.
	var resources: Array = [
		{"id": 100, "kind": &"tree", "x": 3.0, "y": 0.0, "z": 2.0, "remaining": 40, "owner": 0, "carried": false},
		{"id": 101, "kind": &"sheep", "x": 4.0, "y": 0.0, "z": 2.0, "remaining": 1, "owner": 1, "carried": false},
	]
	var sites: Array = [
		{"site_id": "site_center", "x": 0.0, "z": 0.0, "owner_team": 0, "capturing_team": 1, "progress": 0.4, "contested": false},
	]
	match_node.get_skirmish_client().snapshot_accepted.emit(
		_materialized(2, 5.5, entities, _players(), resources, sites)
	)
	await wait_physics_frames(1)
	assert_eq(match_node.get_mirror().get_seq(), 2)
	assert_eq(match_node.get_mirror().get_resource_count(), 2)
	assert_eq(presenter.get_resource_view_count(), 2, "resource nodes rendered from mirror cache")
	assert_not_null(presenter.get_resource_view(100))
	assert_eq(presenter.get_site_view_count(), 1, "capture site marker rendered")
	assert_true(hud.get_sites_text().contains("Team A capturing 40%"), "territory panel: " + hud.get_sites_text())
	assert_true(hud.get_top_bar_text().contains("Team A 0 / 600"))
	# Fog/interest removal: enemy worker drops out of the viewer's snapshot.
	_push_legacy(bridge, 3, 6.0, [entities[0], entities[1], entities[2], entities[4]])
	await wait_physics_frames(1)
	assert_false(match_node.get_mirror().has_entity(13))
	assert_null(presenter.get_view(13), "fog-hidden enemy view is freed")
	assert_eq(presenter.get_view_count(), 4)
	# Legacy full frames reset resource/site caches in SkirmishRoomClient; the
	# next compact-shaped frame restores them (streams are self-healing).
	match_node.get_skirmish_client().snapshot_accepted.emit(
		_materialized(4, 6.5, [entities[0], entities[1], entities[2], entities[4]], _players(), resources, sites)
	)
	await wait_physics_frames(1)
	assert_eq(presenter.get_resource_view_count(), 2)
	assert_eq(presenter.get_site_view_count(), 1)
	# Reliable events feed the log + hero mount tracking.
	bridge.skirmish_events_received.emit([
		{"seq": 1, "tick": 4, "type": &"unit_trained", "entity_id": 14, "owner": 1, "def_id": &"unit.worker"},
		{"seq": 2, "tick": 5, "type": &"hero_mount_changed", "owner": 1, "mounted": true},
	])
	await wait_physics_frames(1)
	assert_true(hud.get_log_text().contains("You trained a Worker."), "event log: " + hud.get_log_text())
	assert_true(match_node.is_hero_mounted(1))
	# Server feedback lands in the HUD toast.
	bridge.feedback_received.emit("Not enough wood.", true)
	await wait_physics_frames(1)
	assert_eq(hud.get_feedback_text(), "Not enough wood.")
	assert_true(hud.is_feedback_error())
	assert_true(hud.is_feedback_visible())
	assert_true(bridge.acks.is_empty(), "legacy full frames are not acked (compact frames are)")
	match_node.queue_free()
	await wait_physics_frames(1)


func test_fog_hidden_enemy_absent_for_slot_two() -> void:
	var mounted: Dictionary = await _mount_match(_room_state(), 2)
	var match_node: NetworkSkirmishMatch = mounted["match"] as NetworkSkirmishMatch
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	# Server fog filter: slot 2 only receives own + allied AI (slot 3) entities.
	var visible: Array = [
		_ent(30, &"building", 2, &"building.town_center", 30.0, 30.0, {"health": 800.0, "max_health": 800.0}),
		_ent(31, &"unit", 2, &"unit.worker", 31.0, 31.0),
		_ent(40, &"building", 3, &"building.town_center", 25.0, 25.0, {"health": 800.0, "max_health": 800.0}),
		_ent(41, &"unit", 3, &"unit.militia", 26.0, 25.0),
	]
	_push_legacy(bridge, 1, 3.0, visible)
	await wait_physics_frames(1)
	var mirror: NetworkMatchMirror = match_node.get_mirror()
	assert_eq(mirror.get_entity_count(), 4)
	assert_eq(match_node.get_presenter().get_view_count(), 4)
	assert_null(match_node.get_presenter().get_view(10), "no enemy slot-1 view exists")
	var owners_seen: Dictionary = {}
	for entry: Dictionary in mirror.get_entities():
		owners_seen[int(entry["owner"])] = true
	assert_false(owners_seen.has(1), "hidden enemies never enter the mirror or the 3D scene")
	assert_true(mirror.is_allied_owner(3), "AI seat 3 is allied to slot 2")
	# Input only selects own entities (AI ally and enemies are not selectable).
	var input: NetworkMatchInput = match_node.get_input()
	input.select_ids([31, 41, 10])
	assert_eq(input.get_selection(), [31] as Array[int])
	assert_eq(match_node.get_hud().get_selection_title_text(), "Worker")
	# Enemy appears when a scout reveals it; disappears again when it leaves vision.
	_push_legacy(bridge, 2, 3.5, visible + [_ent(50, &"unit", 1, &"unit.scout", 28.0, 28.0)])
	await wait_physics_frames(1)
	assert_not_null(match_node.get_presenter().get_view(50), "revealed enemy gets a view")
	_push_legacy(bridge, 3, 4.0, visible)
	await wait_physics_frames(1)
	assert_null(match_node.get_presenter().get_view(50), "enemy leaving vision is removed again")
	assert_eq(match_node.get_presenter().get_view_count(), 4)
	match_node.queue_free()
	await wait_physics_frames(1)


func _last_command(bridge: FakeBridge) -> Dictionary:
	if bridge.commands.is_empty():
		return {}
	return bridge.commands[bridge.commands.size() - 1]


func test_selection_command_menu_and_intent_routing() -> void:
	var mounted: Dictionary = await _mount_match(_room_state(), 1)
	var match_node: NetworkSkirmishMatch = mounted["match"] as NetworkSkirmishMatch
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	var entities: Array = _standard_entities()
	_push_legacy(bridge, 1, 5.0, entities)
	var resources: Array = [
		{"id": 100, "kind": &"tree", "x": 3.0, "y": 0.0, "z": 2.0, "remaining": 40, "owner": 0, "carried": false},
		{"id": 101, "kind": &"sheep", "x": 4.0, "y": 0.0, "z": 2.0, "remaining": 1, "owner": 1, "carried": false},
	]
	match_node.get_skirmish_client().snapshot_accepted.emit(_materialized(2, 5.5, entities, _players(), resources, []))
	await wait_physics_frames(1)
	var mirror: NetworkMatchMirror = match_node.get_mirror()
	var presenter: NetworkMatchPresenter = match_node.get_presenter()
	var input: NetworkMatchInput = match_node.get_input()
	var hud: NetworkMatchHud = match_node.get_hud()
	var commands_card: NetworkMatchCommands = hud.get_commands()
	# --- Worker selection: build menu, stop, placement ghost direct + wall line.
	input.select_ids([11])
	await wait_physics_frames(1)
	assert_eq(hud.get_selection_title_text(), "Worker")
	assert_true(hud.get_selection_body_text().contains("Health 100 / 100"))
	assert_not_null(commands_card.find_button(&"build_pick", &"building.barracks"))
	assert_not_null(commands_card.find_button(&"build_pick", &"building.wooden_wall"))
	assert_not_null(commands_card.find_button(&"stop", &"stop"))
	assert_true(commands_card.invoke(&"build_pick", &"building.barracks"))
	assert_true(input.is_placing())
	assert_eq(input.get_placement_building_id(), &"building.barracks")
	assert_true(hud.get_feedback_text().contains("Placing Barracks"))
	var worker_entry: Dictionary = mirror.get_entity(11)
	var worker_pos := Vector3(float(worker_entry["x"]), 0.0, float(worker_entry["z"]))
	var barracks_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.barracks")
	var test_map: TestValleyMap = presenter.get_map()
	var valid_point := Vector3.INF
	for offset: Vector3 in [Vector3(3.2, 0, 1.0), Vector3(-3.2, 0, 1.0), Vector3(0, 0, 3.2), Vector3(2.2, 0, 0), Vector3(0, 0, -2.2), Vector3(4.4, 0, 0)]:
		var candidate: Vector3 = worker_pos + offset
		candidate.y = test_map.get_ground_height(candidate)
		if NetworkMatchIntents.placement_advisory(test_map, barracks_def, candidate, worker_pos) == &"ok":
			valid_point = candidate
			break
	assert_true(valid_point != Vector3.INF, "found an advisory-valid placement near the worker")
	var outside := Vector3(900.0, 0.0, 900.0)
	assert_eq(input.confirm_placement(outside), 0, "out-of-bounds placement is not sent")
	assert_true(input.is_placing(), "ghost stays active after an invalid click")
	assert_true(bridge.commands.is_empty())
	var build_request: int = input.confirm_placement(valid_point)
	assert_greater(float(build_request), 0.0, "advisory-valid placement sends a build intent")
	assert_false(input.is_placing(), "single building placement ends after sending")
	var build_cmd: Dictionary = _last_command(bridge)
	assert_eq(build_cmd.get("action"), &"build")
	assert_eq(build_cmd.get("building_id"), &"building.barracks")
	assert_eq(build_cmd.get("worker_ids"), [11] as Array[int])
	assert_eq(build_cmd.get("request_id"), build_request)
	assert_true((build_cmd.get("position", Vector3.ZERO) as Vector3).distance_to(valid_point) < 0.01)
	# Wall line placement: two points then finish -> build_wall_line.
	input.select_ids([11])
	assert_true(input.begin_placement(&"building.wooden_wall"))
	assert_true(input.is_placement_wall_line())
	assert_eq(input.confirm_placement(valid_point), 0, "wall point appends locally")
	assert_eq(input.confirm_placement(valid_point + Vector3(2.2, 0.0, 0.0)), 0)
	assert_eq(input.get_wall_points().size(), 2)
	var wall_request: int = input.finish_wall_line()
	assert_greater(float(wall_request), 0.0)
	var wall_cmd: Dictionary = _last_command(bridge)
	assert_eq(wall_cmd.get("action"), &"build_wall_line")
	assert_eq((wall_cmd.get("positions", []) as Array).size(), 2)
	assert_eq(wall_cmd.get("building_id"), &"building.wooden_wall")
	assert_false(input.is_placing())
	# --- Town Center selection: train + age advance from the command card.
	input.select_ids([10])
	await wait_physics_frames(1)
	assert_eq(hud.get_selection_title_text(), "Town Center")
	assert_not_null(commands_card.find_button(&"train", &"unit.worker"))
	assert_true(commands_card.invoke(&"train", &"unit.worker"))
	var train_cmd: Dictionary = _last_command(bridge)
	assert_eq(train_cmd.get("action"), &"train")
	assert_eq(train_cmd.get("building_entity_id"), 10)
	assert_eq(train_cmd.get("unit_id"), &"unit.worker")
	assert_not_null(commands_card.find_button(&"age_advance", &"age.feudal"))
	assert_true(commands_card.invoke(&"age_advance"))
	assert_eq(_last_command(bridge).get("action"), &"advance_age")
	assert_not_null(commands_card.find_button(&"clear_rally", &"clear_rally"))
	assert_true(commands_card.invoke(&"clear_rally"))
	assert_eq(_last_command(bridge).get("action"), &"clear_rally")
	assert_eq(_last_command(bridge).get("building_ids"), [10] as Array[int])
	# --- Watchtower selection: upgrade with explicit target id.
	input.select_ids([22])
	await wait_physics_frames(1)
	assert_eq(hud.get_selection_title_text(), "Watchtower")
	assert_not_null(commands_card.find_button(&"upgrade", &"building.guard_tower"))
	assert_true(commands_card.invoke(&"upgrade", &"building.guard_tower"))
	var upgrade_cmd: Dictionary = _last_command(bridge)
	assert_eq(upgrade_cmd.get("action"), &"upgrade_building")
	assert_eq(upgrade_cmd.get("building_entity_id"), 22)
	assert_eq(upgrade_cmd.get("target_id"), &"building.guard_tower")
	# --- Hero selection: active skills + mount + recall.
	input.select_ids([12])
	await wait_physics_frames(1)
	assert_eq(hud.get_selection_title_text(), "Aurelith Dawnmarshal")
	assert_not_null(commands_card.find_button(&"hero_skill", &"ability.rally_cry"))
	assert_true(commands_card.invoke(&"hero_skill", &"ability.rally_cry"))
	var skill_cmd: Dictionary = _last_command(bridge)
	assert_eq(skill_cmd.get("action"), &"hero_skill")
	assert_eq(skill_cmd.get("ability_id"), &"ability.rally_cry")
	assert_eq(skill_cmd.get("target_position", Vector3.ZERO), Vector3(1.0, 0.0, 3.0))
	assert_true(commands_card.invoke(&"hero_mount", &"mount"))
	assert_eq(_last_command(bridge).get("action"), &"hero_toggle_mount")
	assert_eq(_last_command(bridge).get("hero_entity_id"), 12)
	assert_true(commands_card.invoke(&"recall_hero", &"recall"))
	assert_eq(_last_command(bridge).get("action"), &"recall_hero")
	# --- Contextual right-click mapping through the input controller.
	input.select_ids([11])
	var before_gather_commands: int = bridge.commands.size()
	var gather_req: int = input.handle_right_click_target(NetworkMatchIntents.describe_resource_target(mirror, 100))
	assert_greater(float(gather_req), 0.0)
	assert_eq(bridge.commands.size(), before_gather_commands + 1)
	assert_eq(_last_command(bridge).get("action"), &"gather")
	assert_eq(_last_command(bridge).get("worker_ids"), [11] as Array[int])
	assert_eq(_last_command(bridge).get("node_entity_id"), 100)
	assert_eq(bridge.commands[0].get("request_id"), 1, "request ids are monotonic from 1")
	# Commands never mutate the mirrored state locally.
	assert_almost_eq(float(mirror.get_entity(11).get("x", 0.0)), 2.0, 0.001)
	input.handle_right_click_target(NetworkMatchIntents.describe_resource_target(mirror, 101))
	assert_eq(_last_command(bridge).get("action"), &"carry_sheep")
	input.select_ids([11, 12])
	input.handle_right_click_target(NetworkMatchIntents.describe_entity_target(mirror, 13))
	assert_eq(_last_command(bridge).get("action"), &"attack")
	assert_eq(_last_command(bridge).get("target_entity_id"), 13)
	input.handle_right_click_target(NetworkMatchIntents.describe_ground_target(Vector3(6.0, 0.0, 5.0)))
	assert_eq(_last_command(bridge).get("action"), &"move")
	assert_eq(_last_command(bridge).get("destination"), Vector3(6.0, 0.0, 5.0))
	input.select_ids([10])
	input.handle_right_click_target(NetworkMatchIntents.describe_ground_target(Vector3(7.0, 0.0, 5.0)))
	assert_eq(_last_command(bridge).get("action"), &"set_rally")
	assert_eq(_last_command(bridge).get("building_ids"), [10] as Array[int])
	# Livestock selection + move_livestock.
	input.select_livestock([101])
	await wait_physics_frames(1)
	assert_eq(hud.get_selection_title_text(), "Sheep")
	input.handle_right_click_target(NetworkMatchIntents.describe_ground_target(Vector3(8.0, 0.0, 5.0)))
	assert_eq(_last_command(bridge).get("action"), &"move_livestock")
	assert_eq(_last_command(bridge).get("sheep_ids"), [101] as Array[int])
	# Stop hotkey path + local schema forgery rejection (consumes no request id).
	input.select_ids([11])
	var next_before: int = match_node.get_skirmish_client().get_next_request_id()
	assert_eq(match_node.get_skirmish_client().send_action(&"stop", {"entity_ids": [11], "player_id": 1}), 0)
	assert_eq(match_node.get_skirmish_client().get_next_request_id(), next_before, "forged local intent rejected before send")
	var count_before_stop: int = bridge.commands.size()
	assert_greater(float(input.issue_stop()), 0.0)
	assert_eq(bridge.commands.size(), count_before_stop + 1)
	assert_eq(_last_command(bridge).get("action"), &"stop")
	# Commands with an enemy-only selection never send anything.
	input.clear_selection()
	input.select_ids([13])
	assert_true(input.get_selection().is_empty(), "enemy entities are not selectable")
	assert_eq(input.issue_move(Vector3(1, 0, 1)), 0)
	assert_eq(bridge.commands.size(), count_before_stop + 1)
	match_node.queue_free()
	await wait_physics_frames(1)


func test_pause_ai_takeover_result_rematch_and_room_left() -> void:
	var room_state: Dictionary = _room_state()
	var mounted: Dictionary = await _mount_match(room_state, 1)
	var match_node: NetworkSkirmishMatch = mounted["match"] as NetworkSkirmishMatch
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	var entities: Array = _standard_entities()
	_push_legacy(bridge, 1, 5.0, entities)
	await wait_physics_frames(1)
	var hud: NetworkMatchHud = match_node.get_hud()
	var input: NetworkMatchInput = match_node.get_input()
	input.select_ids([11])
	assert_true(input.is_input_enabled())
	# --- Server pause for a disconnected opponent.
	bridge.match_paused_received.emit({
		"paused": true, "players": [{"slot": 2, "name": "Beta", "remaining_ms": 5000}],
		"min_remaining_ms": 5000, "label": "Beta disconnected",
	})
	await wait_physics_frames(1)
	assert_true(match_node.is_paused_for_reconnect())
	assert_false(input.is_input_enabled(), "commands disabled while paused")
	assert_true(match_node.get_reconnect_overlay().is_overlay_visible())
	assert_eq(match_node.get_reconnect_overlay().get_kind(), ReconnectOverlay.KIND_WAITING)
	assert_true(match_node.get_reconnect_overlay().get_body_text().contains("Beta"))
	assert_true(hud.get_status_text().contains("Match paused"))
	var commands_before: int = bridge.commands.size()
	assert_eq(input.issue_stop(), 0, "no intent leaves the client while paused")
	assert_eq(bridge.commands.size(), commands_before)
	assert_false(match_node.is_chat_input_available())
	# --- Resume after the player returns.
	bridge.match_resumed_received.emit(room_state)
	await wait_physics_frames(1)
	assert_false(match_node.is_paused_for_reconnect())
	assert_true(input.is_input_enabled(), "commands re-enabled after resume")
	assert_false(match_node.get_reconnect_overlay().is_overlay_visible())
	assert_eq(hud.get_status_text(), "")
	# --- Another player replaced by AI: notice, local commands stay enabled.
	bridge.player_replaced_by_ai_received.emit(2, "Beta")
	await wait_physics_frames(1)
	assert_true(match_node.get_reconnect_overlay().is_overlay_visible())
	assert_eq(match_node.get_reconnect_overlay().get_kind(), ReconnectOverlay.KIND_AI_TAKEOVER)
	assert_true(hud.get_log_text().contains("AI took over Beta's forces."))
	assert_true(input.is_input_enabled())
	# --- Local seat replaced by AI: spectating state.
	bridge.player_replaced_by_ai_received.emit(1, "Alpha")
	await wait_physics_frames(1)
	assert_true(match_node.is_local_ai_taken_over())
	assert_false(input.is_input_enabled())
	assert_true(hud.get_status_text().contains("AI took over your seat"))
	assert_eq(input.issue_stop(), 0)
	match_node.queue_free()
	await wait_physics_frames(1)
	# --- Fresh mount for the match-end / rematch flow (no AI takeover state).
	mounted = await _mount_match(room_state, 1)
	match_node = mounted["match"] as NetworkSkirmishMatch
	bridge = mounted["bridge"] as FakeBridge
	hud = match_node.get_hud()
	_push_legacy(bridge, 1, 295.0, entities)
	await wait_physics_frames(1)
	var final_snapshot: Dictionary = _legacy_snapshot(60, 300.0, [entities[0], entities[1], entities[2], entities[4]], _players(320, 90), 1, 1)
	bridge.match_ended_received.emit(1, final_snapshot)
	await wait_physics_frames(1)
	assert_true(match_node.is_match_over())
	assert_false(match_node.is_session_active())
	assert_false(match_node.get_input().is_input_enabled())
	assert_true(hud.is_result_visible())
	assert_eq(hud.get_result_title_text(), "VICTORY")
	assert_true(hud.get_result_subtitle_text().contains("Alpha wins for Team A"), hud.get_result_subtitle_text())
	var rows_text: String = hud.get_result_rows_text()
	assert_true(rows_text.contains("Alpha"), rows_text)
	assert_true(rows_text.contains("Beta"), rows_text)
	assert_true(rows_text.contains("WINNER"), rows_text)
	assert_true(rows_text.contains("300 pts") || rows_text.contains("0 pts"))
	assert_false(match_node.is_chat_input_available(), "chat hidden behind result overlay")
	# Ready for rematch -> server ready request + button locks.
	assert_true(match_node.request_rematch_ready())
	assert_eq(bridge.ready_requests, [true] as Array)
	assert_false(match_node.request_rematch_ready(), "second ready request is ignored")
	assert_true(hud.get_rematch_button().disabled)
	assert_true(hud.get_rematch_button().text.contains("Waiting"))
	# Server starts the rematch: same scene re-enters a clean session in place.
	bridge.match_started_received.emit(1, room_state)
	await wait_physics_frames(2)
	assert_true(match_node.is_session_active())
	assert_false(match_node.is_match_over())
	assert_false(match_node.has_snapshot())
	assert_false(hud.is_result_visible())
	assert_false(match_node.is_rematch_ready())
	assert_eq(match_node.get_presenter().get_view_count(), 0, "old views cleared for the new match")
	_push_legacy(bridge, 1, 1.0, [entities[0], entities[1]])
	await wait_physics_frames(1)
	assert_true(match_node.has_snapshot())
	assert_eq(match_node.get_presenter().get_view_count(), 2)
	assert_true(match_node.get_input().is_input_enabled())
	match_node.queue_free()
	await wait_physics_frames(1)
	# --- Forfeit request + room-left terminal overlay.
	mounted = await _mount_match(room_state, 1)
	match_node = mounted["match"] as NetworkSkirmishMatch
	bridge = mounted["bridge"] as FakeBridge
	hud = match_node.get_hud()
	_push_legacy(bridge, 1, 5.0, entities)
	await wait_physics_frames(1)
	assert_true(match_node.request_forfeit())
	assert_eq(bridge.leave_requests, 1)
	bridge.room_left_received.emit(&"kicked")
	await wait_physics_frames(1)
	assert_true(hud.is_result_visible())
	assert_eq(hud.get_result_title_text(), "ROOM LEFT")
	assert_true(hud.get_result_subtitle_text().contains("removed from the room"), hud.get_result_subtitle_text())
	assert_true(hud.get_rematch_button().disabled)
	assert_false(match_node.request_rematch_ready())
	assert_false(match_node.is_chat_input_available())
	match_node.queue_free()
	await wait_physics_frames(1)


func test_chat_feed_panel_and_rate_limit() -> void:
	var mounted: Dictionary = await _mount_match(_room_state(), 1)
	var match_node: NetworkSkirmishMatch = mounted["match"] as NetworkSkirmishMatch
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	_push_legacy(bridge, 1, 5.0, _standard_entities())
	await wait_physics_frames(1)
	assert_true(match_node.is_chat_input_available())
	var panel: ChatPanel = match_node.get_chat_panel()
	assert_not_null(panel)
	assert_true(panel.visible, "chat toggle visible during live match")
	assert_false(panel.is_open())
	var entry_one: Dictionary = ChatPolicy.make_entry(1, ChatPolicy.CHANNEL_GLOBAL, 2, "Beta", 2, "hello alpha", 1000)
	var entry_two: Dictionary = ChatPolicy.make_entry(2, ChatPolicy.CHANNEL_SYSTEM, 0, "", 0, "Match started.", 1001)
	bridge.chat_entries_received.emit([entry_one, entry_two])
	await wait_physics_frames(1)
	assert_true(panel.get_unread_count() >= 1, "incoming message increments unread badge")
	assert_true(match_node.press_open_chat())
	assert_true(panel.is_open())
	await wait_physics_frames(1)
	assert_eq(panel.get_unread_count(), 0, "opening chat marks messages read")
	var rendered: String = "\n".join(PackedStringArray(panel.get_rendered_lines()))
	assert_true(rendered.contains("hello alpha"), rendered)
	# Submitting a line goes straight through the bridge chat relay.
	panel.message_submitted.emit(ChatPolicy.CHANNEL_GLOBAL, "gl hf")
	assert_eq(bridge.chat_requests.size(), 1)
	assert_eq(bridge.chat_requests[0], [ChatPolicy.CHANNEL_GLOBAL, "gl hf"] as Array)
	# Rate limit (300 ms): immediate second send is dropped with a notice.
	panel.message_submitted.emit(ChatPolicy.CHANNEL_GLOBAL, "again")
	assert_eq(bridge.chat_requests.size(), 1)
	# History snapshot replaces the ring.
	var replacement: Dictionary = ChatPolicy.make_entry(5, ChatPolicy.CHANNEL_GLOBAL, 1, "Alpha", 1, "fresh history", 2000)
	bridge.chat_history_loaded.emit([replacement])
	await wait_physics_frames(1)
	rendered = "\n".join(PackedStringArray(panel.get_rendered_lines()))
	assert_true(rendered.contains("fresh history"), rendered)
	assert_false(rendered.contains("hello alpha"), "history snapshot replaced older entries")
	# Paused match hides chat input.
	bridge.match_paused_received.emit({
		"paused": true, "players": [{"slot": 2, "name": "Beta", "remaining_ms": 4000}],
		"min_remaining_ms": 4000, "label": "Beta disconnected",
	})
	await wait_physics_frames(1)
	assert_false(match_node.is_chat_input_available())
	assert_false(panel.visible)
	match_node.queue_free()
	await wait_physics_frames(1)
