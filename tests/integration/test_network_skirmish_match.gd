extends "res://tests/framework/test_case.gd"
## Integration tests for the networked skirmish match scene (real scene tree,
## real TestValleyMap, real DedicatedRoomClient/SkirmishRoomClient mirrors,
## presenter, input, and the SHARED single-player `SkirmishHud` scene), driven
## by a fake bridge (no ENet).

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
	NetworkMatchMapCache.dispose()
	if get_scene_tree() != null:
		get_scene_tree().paused = false


func after_each() -> void:
	get_scene_tree().paused = false
	SkirmishLobby.pending_launch = {}
	DedicatedConnectionState.reset()
	NetworkMatchMapCache.dispose()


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


func _players(alpha_wood: int = 185, beta_wood: int = 150) -> Dictionary:
	return {
		1: {"wood": alpha_wood, "stone": 100, "gold": 80, "food": 65, "age": &"age.outpost", "score": 65, "eliminated": false,
			"pop_used": 4, "pop_cap": 20, "age_advancing": false, "age_progress": 0.0, "age_remaining": 0.0,
			"research_id": &"", "research_progress": 0.0, "research_remaining": 0.0},
		2: {"wood": beta_wood, "stone": 80, "gold": 40, "food": 90, "age": &"age.outpost", "score": 40, "eliminated": false,
			"pop_used": 3, "pop_cap": 10, "age_advancing": false, "age_progress": 0.0, "age_remaining": 0.0,
			"research_id": &"", "research_progress": 0.0, "research_remaining": 0.0},
		3: {"wood": 150, "stone": 80, "gold": 40, "food": 90, "age": &"age.outpost", "score": 40, "eliminated": false,
			"pop_used": 3, "pop_cap": 10, "age_advancing": false, "age_progress": 0.0, "age_remaining": 0.0,
			"research_id": &"", "research_progress": 0.0, "research_remaining": 0.0},
	}


func _ent(id: int, kind: StringName, owner: int, def_id: StringName, x: float, z: float, extra: Dictionary = {}) -> Dictionary:
	var entry: Dictionary = {
		"id": id, "kind": kind, "owner": owner, "def_id": def_id, "x": x, "y": 0.0, "z": z,
		"health": 100.0, "max_health": 100.0, "state": &"idle", "construction": 1.0,
	}
	for key: Variant in extra.keys():
		entry[key] = extra[key]
	return entry


## Mirrors the client-shaped entries SkirmishRoomClient materializes from
## compact frames (extended fields included); emitted through snapshot_accepted.
func _compact(seq: int, elapsed: float, entities: Array, players: Dictionary, resources: Array = [], sites: Array = []) -> Dictionary:
	return {
		"kind": "skirmish", "seq": seq, "tick": seq * 2, "elapsed": elapsed,
		"players": players, "entities": entities, "resources": resources, "sites": sites,
		"winner_player_id": 0, "winner_team_id": 0, "you_slot": 0,
	}


func _standard_entities() -> Array:
	return [
		_ent(10, &"building", 1, &"building.town_center", 0.0, 0.0, {"health": 800.0, "max_health": 800.0}),
		_ent(11, &"unit", 1, &"unit.worker", 2.0, 2.0, {"health": 45.0, "max_health": 45.0}),
		_ent(12, &"unit", 1, &"hero.aurelith_dawnmarshal", 1.0, 3.0, {"health": 520.0, "max_health": 520.0, "mounted": false}),
		_ent(13, &"unit", 2, &"unit.worker", 20.0, 20.0, {"health": 45.0, "max_health": 45.0}),
		_ent(22, &"building", 1, &"building.watchtower", 5.0, 1.0, {"health": 360.0, "max_health": 360.0}),
	]


func _push_compact(skirmish: SkirmishRoomClient, seq: int, elapsed: float, entities: Array, players: Dictionary = {}, resources: Array = [], sites: Array = []) -> void:
	skirmish.snapshot_accepted.emit(
		_compact(seq, elapsed, entities, players if not players.is_empty() else _players(), resources, sites)
	)


func _site_center() -> Array:
	return [{"site_id": "site.crossroads", "x": 2.0, "z": 2.0, "owner_team": 0, "capturing_team": 1, "progress": 0.4, "contested": false}]


func _resource_nodes() -> Array:
	return [
		{"id": 100, "kind": &"tree", "x": 3.0, "y": 0.0, "z": 2.0, "remaining": 40, "owner": 0, "carried": false},
		{"id": 101, "kind": &"sheep", "x": 4.0, "y": 0.0, "z": 2.0, "remaining": 1, "owner": 1, "carried": false},
	]


func test_scene_boots_shared_hud_map_views_resources_and_readouts() -> void:
	var mounted: Dictionary = await _mount_match(_room_state(), 1)
	var match_node: NetworkSkirmishMatch = mounted["match"] as NetworkSkirmishMatch
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	var hud: SkirmishHud = match_node.get_hud()
	assert_not_null(hud)
	assert_true(hud is SkirmishHud, "network match exposes the shared SkirmishHud type")
	var local_hud_scene: PackedScene = load("res://scenes/ui/skirmish_hud.tscn") as PackedScene
	var local_hud: SkirmishHud = local_hud_scene.instantiate() as SkirmishHud
	assert_eq(hud.scene_file_path, local_hud.scene_file_path, "same HUD scene file as single-player")
	assert_eq(hud.get_script(), local_hud.get_script(), "same HUD script as single-player")
	local_hud.free()
	for node_path: String in ["Root", "Root/ResourceColumn", "Root/Minimap", "Root/CommandMenu", "Root/TerritoryPanel", "Root/ResultOverlay", "Root/TopRightBar/ChatBox", "Root/TopRightBar/MenuButton", "Root/FeedbackToast"]:
		assert_not_null(hud.get_node_or_null(node_path), "shared HUD node %s present" % node_path)
	assert_true(match_node.is_session_active(), "session active after handoff boot")
	assert_eq(match_node.get_local_slot(), 1)
	assert_eq(hud.get_local_player_id(), 1, "shared HUD bound to the local seat")
	assert_eq(match_node.get_client().get_phase(), DedicatedRoomClient.Phase.IN_MATCH)
	assert_true(match_node.get_skirmish_client().is_in_match())
	assert_eq(bridge.chat_history_requests >= 1, true, "chat history requested on session boot")
	var presenter: NetworkMatchPresenter = match_node.get_presenter()
	var definition: MapDefinition = presenter.get_map_definition()
	assert_not_null(definition)
	assert_eq(definition.map_size_id, &"four")
	assert_eq(definition.player_capacity, 4)
	assert_eq(presenter.get_map().get_spawn_positions().size(), 3)
	assert_eq(match_node.get_camera_rig().focus_bounds, presenter.get_playable_bounds())
	assert_true(hud.get_map_name().contains("Test Valley"), "HUD shows the map name: " + hud.get_map_name())
	assert_true(hud.get_map_name().contains("Skirmish Arena"), "HUD title carries room/seat: " + hud.get_map_name())
	# First snapshot (compact-shaped with extended player/entity fields).
	var entities: Array = _standard_entities()
	_push_compact(match_node.get_skirmish_client(), 1, 5.0, entities, _players(), _resource_nodes(), _site_center())
	await wait_physics_frames(1)
	assert_true(match_node.has_snapshot())
	assert_eq(match_node.get_mirror().get_entity_count(), 5)
	assert_eq(presenter.get_view_count(), 5)
	var world: NetworkHudWorld = match_node.get_hud_world()
	assert_eq(world.get_units(1).size(), 2, "wrapper units for slot 1: worker + hero")
	assert_eq(world.get_buildings(1).size(), 2, "wrapper buildings for slot 1")
	assert_eq(world.get_resource_nodes().size(), 2)
	assert_eq(world.get_capture_sites().size(), 1)
	assert_not_null(world.get_hero_unit(1), "live own hero wrapper resolved")
	# Shared HUD resource column / population / feedback readouts.
	assert_eq(hud.get_column_value_text(&"wood"), "185")
	assert_eq(hud.get_column_value_text(&"stone"), "100")
	assert_eq(hud.get_column_value_text(&"gold"), "80")
	assert_eq(hud.get_column_value_text(&"food"), "65")
	assert_eq(hud.get_population_text(), "Population 4 / 20", "population comes from the authoritative snapshot fields")
	assert_true(hud.get_resource_text().contains("Wood 185"))
	assert_true(hud.get_selection_text().contains("No selection") or hud.get_selection_title().length() >= 0)
	# Territory panel consumes the adapter (sites + clock + score).
	assert_true(hud.is_territory_hud_visible(), "territory panel visible when sites are streamed")
	var territory_view: Dictionary = hud.get_territory_view()
	assert_true(territory_view.has("sites"), "territory view carries site rows")
	assert_eq(hud.get_objective_text().length() > 0, true, "objective strip text set")
	# Minimap blips come from mirrored wrappers/resources only.
	var minimap: SkirmishMinimap = hud.get_minimap()
	minimap.refresh()
	var counts: Dictionary = minimap.get_blip_counts()
	assert_eq(int(counts.get("own_units", 0)), 2, "minimap own unit blips")
	assert_eq(int(counts.get("own_buildings", 0)), 2, "minimap own building blips")
	assert_eq(int(counts.get("resources", 0)), 2, "mirrored resource blips")
	assert_eq(int(counts.get("enemy_units", 0)), 1, "only the mirrored visible enemy worker is blipped")
	assert_eq(int(counts.get("enemy_buildings", 0)), 0)
	# Reliable events feed the shared combat log; feedback reaches the toast.
	bridge.skirmish_events_received.emit([
		{"seq": 1, "tick": 4, "type": &"unit_trained", "entity_id": 14, "owner": 1, "def_id": &"unit.worker"},
		{"seq": 2, "tick": 5, "type": &"hero_mount_changed", "owner": 1, "mounted": true},
	])
	await wait_physics_frames(1)
	assert_false(match_node.is_hero_mounted(1), "events alone do not mutate mirrored snapshot state")
	var mounted_entities: Array = _standard_entities()
	mounted_entities[2]["mounted"] = true
	_push_compact(match_node.get_skirmish_client(), 2, 5.1, mounted_entities, _players(), _resource_nodes(), _site_center())
	await wait_physics_frames(1)
	assert_true(match_node.is_hero_mounted(1), "mounted state read from the snapshot getter")
	var log_texts: Array[String] = hud.get_combat_log_entry_texts()
	var joined: String = "\n".join(PackedStringArray(log_texts))
	assert_true(joined.contains("You trained a Worker."), "combat log carries event lines: " + joined)
	assert_true(joined.contains("You mounted up."), "combat log carries mount event")
	bridge.feedback_received.emit("Not enough wood.", true)
	await wait_physics_frames(1)
	assert_eq(hud.get_feedback_text(), "Not enough wood.")
	assert_true(hud.is_feedback_error())
	assert_true(hud.is_feedback_visible())
	# Fog/interest removal: enemy worker drops out of the viewer's snapshot.
	var next_entities: Array = [entities[0], entities[1], entities[2], entities[4]]
	_push_compact(match_node.get_skirmish_client(), 3, 5.5, next_entities, _players(), _resource_nodes(), _site_center())
	await wait_physics_frames(1)
	assert_null(world.get_entity_by_id(13), "removed/fog-hidden enemy wrapper freed")
	assert_null(presenter.get_view(13))
	assert_eq(world.get_units(2).size(), 0)
	minimap.refresh()
	assert_eq(int(minimap.get_blip_counts().get("enemy_units", 0)), 0)
	match_node.queue_free()
	await wait_physics_frames(1)


func test_fog_hidden_enemy_absent_for_slot_two_and_scout_reveal() -> void:
	var mounted: Dictionary = await _mount_match(_room_state(), 2)
	var match_node: NetworkSkirmishMatch = mounted["match"] as NetworkSkirmishMatch
	var hud: SkirmishHud = match_node.get_hud()
	var world: NetworkHudWorld = match_node.get_hud_world()
	assert_eq(hud.get_local_player_id(), 2, "HUD bound to local seat 2")
	# Server fog filter: slot 2 only receives own + allied AI (slot 3) entities.
	var visible: Array = [
		_ent(30, &"building", 2, &"building.town_center", 30.0, 30.0, {"health": 800.0, "max_health": 800.0}),
		_ent(31, &"unit", 2, &"unit.worker", 31.0, 31.0, {"health": 45.0, "max_health": 45.0}),
		_ent(40, &"building", 3, &"building.town_center", 25.0, 25.0, {"health": 800.0, "max_health": 800.0}),
		_ent(41, &"unit", 3, &"unit.militia", 26.0, 25.0),
	]
	_push_compact(match_node.get_skirmish_client(), 1, 3.0, visible, _players(), _resource_nodes(), _site_center())
	await wait_physics_frames(1)
	assert_eq(world.get_selectables().size() >= 6, true, "own + ally + resources selectable")
	var owners_seen: Dictionary = {}
	for raw: Variant in world.get_selectables():
		var wrapper: NetworkHudEntity = raw as NetworkHudEntity
		if wrapper != null and not wrapper.is_resource_node:
			owners_seen[wrapper.owner_player_id] = true
	assert_false(owners_seen.has(1), "hidden enemy slot-1 wrappers never exist")
	assert_null(world.get_entity_by_id(10))
	var minimap: SkirmishMinimap = hud.get_minimap()
	minimap.refresh()
	var counts: Dictionary = minimap.get_blip_counts()
	assert_eq(int(counts.get("own_units", 0)), 1)
	assert_eq(int(counts.get("own_buildings", 0)), 1)
	assert_eq(int(counts.get("enemy_units", 0)), 1, "allied AI seat 3 blips count as non-local blips")
	assert_eq(int(counts.get("enemy_buildings", 0)), 1)
	# Input only selects own entities (AI ally and enemies are not selectable).
	var input: NetworkMatchInput = match_node.get_input()
	input.select_ids([31, 41, 10])
	assert_eq(input.get_selection(), [31] as Array[int])
	assert_eq(hud.get_selection_title(), "Worker")
	assert_eq(hud.get_selection_status_text(), "Idle", "worker card status from shared HUD")
	# Enemy appears when a scout reveals it; disappears again when it leaves vision.
	_push_compact(match_node.get_skirmish_client(), 2, 3.5, visible + [_ent(50, &"unit", 1, &"unit.scout", 28.0, 28.0)], _players(), _resource_nodes(), _site_center())
	await wait_physics_frames(1)
	assert_not_null(world.get_entity_by_id(50), "revealed enemy wrapper created")
	assert_not_null(match_node.get_presenter().get_view(50))
	_push_compact(match_node.get_skirmish_client(), 3, 4.0, visible, _players(), _resource_nodes(), _site_center())
	await wait_physics_frames(1)
	assert_null(world.get_entity_by_id(50), "enemy leaving vision removed again")
	assert_null(match_node.get_presenter().get_view(50))
	match_node.queue_free()
	await wait_physics_frames(1)


func _last_command(bridge: FakeBridge) -> Dictionary:
	if bridge.commands.is_empty():
		return {}
	return bridge.commands[bridge.commands.size() - 1]


func test_shared_hud_selection_commands_inspect_and_intents() -> void:
	var mounted: Dictionary = await _mount_match(_room_state(), 1)
	var match_node: NetworkSkirmishMatch = mounted["match"] as NetworkSkirmishMatch
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	var hud: SkirmishHud = match_node.get_hud()
	var input: NetworkMatchInput = match_node.get_input()
	var world: NetworkHudWorld = match_node.get_hud_world()
	var mirror: NetworkMatchMirror = match_node.get_mirror()
	var entities: Array = _standard_entities()
	entities.append(_ent(14, &"building", 1, &"building.barracks", 7.0, 1.0, {
		"health": 520.0, "max_health": 520.0, "queue_count": 1, "queue_unit_id": &"unit.worker", "queue_progress": 0.5,
	}))
	entities[0]["queue_count"] = 1
	entities[0]["queue_unit_id"] = &"unit.worker"
	entities[0]["queue_progress"] = 0.25
	var skirmish: SkirmishRoomClient = match_node.get_skirmish_client()
	var players: Dictionary = _players()
	(players[1] as Dictionary)["food"] = 300
	_push_compact(skirmish, 1, 5.0, entities, players, _resource_nodes(), _site_center())
	await wait_physics_frames(1)
	var test_map: TestValleyMap = match_node.get_presenter().get_map()
	# --- Worker selection: shared card + build tab + ghost placement.
	input.select_ids([11])
	await wait_physics_frames(1)
	assert_eq(hud.get_selection_title(), "Worker")
	assert_eq(hud.get_selection_health_text(), "HP 45 / 45")
	assert_eq(hud.get_selection_status_text(), "Idle")
	assert_true(hud.is_build_bar_visible(), "worker selection exposes the shared build bar")
	assert_eq(hud.get_command_menu_context(), &"worker")
	assert_true(hud.get_build_button_ids().has(&"building.barracks"), "build button list comes from definitions")
	assert_true(hud.press_build_button(&"building.barracks"), "build tile press starts placement")
	assert_true(input.is_placing())
	assert_eq(input.get_placement_building_id(), &"building.barracks")
	assert_true(hud.is_build_mode_active(), "HUD reflects active build mode")
	assert_true(hud.get_build_hint_text().contains("Placing Barracks"), "build hint: " + hud.get_build_hint_text())
	var worker_entry: Dictionary = mirror.get_entity(11)
	var worker_pos := Vector3(float(worker_entry.get("x", 0.0)), 0.0, float(worker_entry.get("z", 0.0)))
	var barracks_def: BuildingDefinition = world.get_building_definition(&"building.barracks")
	var valid_point := Vector3.INF
	for offset: Vector3 in [Vector3(3.2, 0, 1.0), Vector3(-3.2, 0, 1.0), Vector3(0, 0, 3.2), Vector3(2.2, 0, 0), Vector3(0, 0, -2.2), Vector3(4.4, 0, 0)]:
		var candidate: Vector3 = worker_pos + offset
		candidate.y = test_map.get_ground_height(candidate)
		if NetworkMatchIntents.placement_advisory(test_map, barracks_def, candidate, worker_pos) == &"ok":
			valid_point = candidate
			break
	assert_true(valid_point != Vector3.INF, "found an advisory-valid placement near the worker")
	assert_eq(input.confirm_placement(Vector3(900.0, 0.0, 900.0)), 0, "out-of-bounds placement is not sent")
	assert_true(input.is_placing(), "ghost stays active after an invalid click")
	assert_true(hud.get_build_hint_text().contains("too far") or hud.get_build_hint_text().contains("out of bounds"), "hint shows the advisory reason: " + hud.get_build_hint_text())
	assert_true(bridge.commands.is_empty())
	var build_request: int = input.confirm_placement(valid_point)
	assert_greater(float(build_request), 0.0, "valid placement sends a build intent")
	assert_false(input.is_placing())
	await wait_physics_frames(1)
	assert_false(hud.is_build_mode_active(), "HUD build mode clears after placing")
	var build_cmd: Dictionary = _last_command(bridge)
	assert_eq(build_cmd.get("action"), &"build")
	assert_eq(build_cmd.get("building_id"), &"building.barracks")
	assert_eq(build_cmd.get("worker_ids"), [11] as Array[int])
	assert_eq(build_cmd.get("request_id"), build_request)
	# Wall line placement: two points then finish -> build_wall_line.
	input.select_ids([11])
	assert_true(input.begin_placement(&"building.wooden_wall"))
	await wait_physics_frames(1)
	assert_true(hud.is_build_mode_active())
	assert_true(hud.get_build_hint_text().contains("Wall line") or hud.get_build_hint_text().contains("wall"))
	assert_eq(input.confirm_placement(valid_point), 0, "wall point appends locally")
	assert_eq(input.confirm_placement(valid_point + Vector3(2.2, 0.0, 0.0)), 0)
	var expected_wall_points: Array[Vector3] = input.get_wall_points()
	assert_greater(expected_wall_points.size(), 2, "tile wall line expands between endpoints")
	var wall_request: int = input.finish_wall_line()
	assert_greater(float(wall_request), 0.0)
	await wait_physics_frames(1)
	assert_false(hud.is_build_mode_active())
	var wall_cmd: Dictionary = _last_command(bridge)
	assert_eq(wall_cmd.get("action"), &"build_wall_line")
	assert_eq((wall_cmd.get("positions", []) as Array).size(), expected_wall_points.size())
	# --- Town Center: Train tab, queue readout, age tile, recall tab affordances.
	input.select_ids([10])
	await wait_physics_frames(1)
	assert_eq(hud.get_selection_title(), "Town Center")
	assert_true(hud.get_selection_status_text().contains("Operational"), "building status: " + hud.get_selection_status_text())
	hud.select_command_tab(&"train")
	assert_true(hud.is_train_panel_visible(), "train tab available on constructed TC")
	assert_true(hud.get_queue_text().contains("Worker 25%"), "queue readout from snapshot production state: " + hud.get_queue_text())
	assert_almost_eq(hud.get_progress_value(), 0.25, 0.001)
	assert_true(hud.press_train_button(&"unit.worker"), "active queue tile stays clickable to queue another")
	var repeat_cmd: Dictionary = _last_command(bridge)
	assert_eq(repeat_cmd.get("action"), &"train", "active queue tile press sends train intent")
	assert_eq(repeat_cmd.get("building_entity_id"), 10)
	assert_eq(repeat_cmd.get("unit_id"), &"unit.worker")
	var cleared_entities: Array = entities.duplicate(true)
	cleared_entities[0]["queue_count"] = 0
	cleared_entities[0]["queue_unit_id"] = &""
	cleared_entities[0]["queue_progress"] = 0.0
	_push_compact(skirmish, 2, 5.2, cleared_entities, players, _resource_nodes(), _site_center())
	await wait_physics_frames(1)
	assert_true(hud.press_train_button(&"unit.worker"), "Train Worker tile press sends intent")
	var train_cmd: Dictionary = _last_command(bridge)
	assert_eq(train_cmd.get("action"), &"train")
	assert_eq(train_cmd.get("building_entity_id"), 10)
	assert_eq(train_cmd.get("unit_id"), &"unit.worker")
	hud.select_command_tab(&"train")
	assert_true(hud.open_inspect_tile("unit.worker"), "right-click inspect on the Train Worker tile opens the shared InspectOverlay")
	assert_true(hud.is_inspect_open())
	var tile_target: Dictionary = hud.get_inspect_target()
	assert_eq(String(tile_target.get("kind", "")), "unit")
	assert_eq(String(tile_target.get("id", "")), "unit.worker")
	var tile_cost: Dictionary = tile_target.get("cost_override", {}) as Dictionary
	assert_eq(int(tile_cost.get("wood", 0)), 15, "Aurelith worker inspect cost wood")
	assert_eq(int(tile_cost.get("food", 0)), 35, "Aurelith worker inspect cost food")
	assert_true(get_scene_tree().paused, "inspect pauses the local tree")
	var commands_before_inspect: int = bridge.commands.size()
	hud.close_inspect()
	assert_false(hud.is_inspect_open())
	assert_false(get_scene_tree().paused, "closing inspect restores the tree")
	assert_eq(bridge.commands.size(), commands_before_inspect, "inspect never fires a command")
	# Age tile (Town Center hosts the next age).
	hud.select_command_tab(&"age")
	assert_true(hud.press_age_button(), "age tile press sends advance_age")
	assert_eq(_last_command(bridge).get("action"), &"advance_age")
	# Hero tab recall tile (hero alive -> recall tile hidden; emit mapping directly).
	hud.select_command_tab(&"hero")
	hud.get_command_menu().tile_pressed.emit(&"recall_hero", "recall_hero")
	assert_eq(_last_command(bridge).get("action"), &"recall_hero")
	# --- Barracks: research tab sends research_requested.
	input.select_ids([14])
	await wait_physics_frames(1)
	assert_eq(hud.get_selection_title(), "Barracks")
	var tech_ids: Array[StringName] = world.get_technologies_for_building(&"building.barracks")
	assert_true(not tech_ids.is_empty(), "barracks hosts technologies")
	hud.get_command_menu().tile_pressed.emit(&"research", String(tech_ids[0]))
	assert_eq(_last_command(bridge).get("action"), &"research")
	assert_eq(_last_command(bridge).get("tech_id"), tech_ids[0])
	# --- Watchtower: upgrade tile sends upgrade_building with target id.
	input.select_ids([22])
	await wait_physics_frames(1)
	assert_true(hud.is_upgrade_option_visible(), "watchtower exposes upgrade options through the shared HUD")
	var upgrade_ids: Array[String] = hud.get_upgrade_tile_ids()
	assert_true(not upgrade_ids.is_empty(), "upgrade tiles rendered")
	assert_eq(hud.get_upgrade_tile_target_id(upgrade_ids[0]), &"building.guard_tower")
	hud.get_command_menu().tile_pressed.emit(&"upgrade", upgrade_ids[0])
	var upgrade_cmd: Dictionary = _last_command(bridge)
	assert_eq(upgrade_cmd.get("action"), &"upgrade_building")
	assert_eq(upgrade_cmd.get("building_entity_id"), 22)
	assert_eq(upgrade_cmd.get("target_id"), &"building.guard_tower")
	# --- Hero selection: shared hero skill tiles (Warhorse -> mount toggle, skills -> hero_skill).
	input.select_ids([12])
	await wait_physics_frames(1)
	assert_eq(hud.get_selection_title(), "Aurelith Dawnmarshal")
	hud.select_command_tab(&"hero")
	var skill_tiles: Array[String] = hud.get_hero_skill_tile_ids()
	assert_true(skill_tiles.has("hero_skill:ability.warhorse"), "Warhorse tile present: " + str(skill_tiles))
	assert_eq(hud.get_hero_skill_tile_ability_id("hero_skill:ability.warhorse"), &"ability.warhorse")
	hud.get_command_menu().tile_pressed.emit(&"hero_skill", "hero_skill:ability.warhorse")
	assert_eq(_last_command(bridge).get("action"), &"hero_toggle_mount")
	assert_eq(_last_command(bridge).get("hero_entity_id"), 12, "selected own hero entity id")
	var skill_tile: String = ""
	for tile_id: String in skill_tiles:
		var ability_id: StringName = hud.get_hero_skill_tile_ability_id(tile_id)
		if ability_id != &"ability.warhorse":
			skill_tile = tile_id
			break
	assert_true(not skill_tile.is_empty(), "a second active skill tile exists")
	var skill_ability_id: StringName = hud.get_hero_skill_tile_ability_id(skill_tile)
	hud.get_command_menu().tile_pressed.emit(&"hero_skill", skill_tile)
	var skill_cmd: Dictionary = _last_command(bridge)
	assert_eq(skill_cmd.get("action"), &"hero_skill")
	assert_eq(skill_cmd.get("ability_id"), skill_ability_id)
	assert_eq(skill_cmd.get("target_position", Vector3.ZERO), Vector3.ZERO)
	# --- Worker selection-card inspect (right-click header) shows mixed wood/food cost.
	input.select_ids([11])
	await wait_physics_frames(1)
	assert_true(hud.open_selection_inspect(), "selection inspect opens through the shared HUD")
	var worker_target: Dictionary = hud.get_inspect_target()
	assert_eq(String(worker_target.get("kind", "")), "unit")
	assert_eq(String(worker_target.get("id", "")), "unit.worker")
	var worker_cost: Dictionary = worker_target.get("cost_override", {}) as Dictionary
	assert_eq(int(worker_cost.get("wood", 0)), 15)
	assert_eq(int(worker_cost.get("food", 0)), 35)
	assert_false(worker_cost.has("gold"), "worker cost never shows gold")
	hud.close_inspect()
	# --- Contextual right-click intents through the input controller.
	input.select_ids([11])
	input.handle_right_click_target(NetworkMatchIntents.describe_resource_target(mirror, 100))
	assert_eq(_last_command(bridge).get("action"), &"gather")
	assert_eq(_last_command(bridge).get("worker_ids"), [11] as Array[int])
	assert_eq(_last_command(bridge).get("node_entity_id"), 100)
	assert_eq(bridge.commands[0].get("request_id"), 1, "request ids are monotonic from 1")
	assert_almost_eq(float(mirror.get_entity(11).get("x", 0.0)), 2.0, 0.001, "commands never mutate the mirror locally")
	input.handle_right_click_target(NetworkMatchIntents.describe_resource_target(mirror, 101))
	assert_eq(_last_command(bridge).get("action"), &"carry_sheep")
	input.select_ids([11, 12])
	input.handle_right_click_target(NetworkMatchIntents.describe_entity_target(mirror, 13))
	assert_eq(_last_command(bridge).get("action"), &"attack")
	assert_eq(_last_command(bridge).get("target_entity_id"), 13)
	input.handle_right_click_target(NetworkMatchIntents.describe_ground_target(Vector3(6.0, 0.0, 5.0)))
	assert_eq(_last_command(bridge).get("action"), &"move")
	input.select_ids([10])
	input.handle_right_click_target(NetworkMatchIntents.describe_ground_target(Vector3(7.0, 0.0, 5.0)))
	assert_eq(_last_command(bridge).get("action"), &"set_rally")
	input.select_livestock([101])
	await wait_physics_frames(1)
	assert_eq(hud.get_selection_title(), "Sheep")
	assert_true(hud.get_selection_status_text().contains("deposit"), "resource card status: " + hud.get_selection_status_text())
	input.handle_right_click_target(NetworkMatchIntents.describe_ground_target(Vector3(8.0, 0.0, 5.0)))
	assert_eq(_last_command(bridge).get("action"), &"move_livestock")
	# --- Forged local intent + enemy-only selection never send.
	input.select_ids([11])
	var next_before: int = skirmish.get_next_request_id()
	assert_eq(skirmish.send_action(&"stop", {"entity_ids": [11], "player_id": 1}), 0)
	assert_eq(skirmish.get_next_request_id(), next_before, "forged local intent rejected before send")
	var count_before_stop: int = bridge.commands.size()
	assert_greater(float(input.issue_stop()), 0.0)
	assert_eq(bridge.commands.size(), count_before_stop + 1)
	input.clear_selection()
	input.select_ids([13])
	assert_true(input.get_selection().is_empty(), "enemy entities are not selectable")
	assert_eq(input.issue_move(Vector3(1, 0, 1)), 0)
	assert_eq(bridge.commands.size(), count_before_stop + 1)
	match_node.queue_free()
	await wait_physics_frames(1)


func test_chat_through_shared_hud_chat_box_and_panel() -> void:
	var mounted: Dictionary = await _mount_match(_room_state(), 1)
	var match_node: NetworkSkirmishMatch = mounted["match"] as NetworkSkirmishMatch
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	var hud: SkirmishHud = match_node.get_hud()
	_push_compact(match_node.get_skirmish_client(), 1, 5.0, _standard_entities(), _players(), _resource_nodes(), _site_center())
	await wait_physics_frames(1)
	assert_true(hud.is_chat_input_editable(), "shared chat box editable during live match")
	assert_true(match_node.is_chat_input_available())
	var chat_panel: ChatPanel = hud.get_chat_panel()
	assert_not_null(chat_panel, "shared HUD owns the single ChatPanel")
	var entry_one: Dictionary = ChatPolicy.make_entry(1, ChatPolicy.CHANNEL_GLOBAL, 2, "Beta", 2, "hello alpha", 1000)
	var entry_two: Dictionary = ChatPolicy.make_entry(2, ChatPolicy.CHANNEL_SYSTEM, 0, "", 0, "Match started.", 1001)
	bridge.chat_entries_received.emit([entry_one, entry_two])
	await wait_physics_frames(1)
	assert_eq(hud.get_chat_unread_count(), 1, "incoming message increments the shared chat unread badge")
	hud.get_chat_log_button().pressed.emit()
	await wait_physics_frames(1)
	assert_true(hud.is_chat_log_open(), "chat log opens through the shared HUD button")
	var rendered: String = "\n".join(PackedStringArray(hud.get_chat_rendered_lines()))
	assert_true(rendered.contains("hello alpha"), rendered)
	assert_eq(hud.get_chat_unread_count(), 0, "opening chat marks messages read")
	# Sending through the shared chat box goes to the bridge relay.
	hud.set_chat_input_text("gl hf")
	assert_true(hud.press_chat_send_button(), "chat send button submits")
	await wait_physics_frames(1)
	assert_eq(bridge.chat_requests.size(), 1)
	assert_eq(bridge.chat_requests[0], [ChatPolicy.CHANNEL_GLOBAL, "gl hf"] as Array)
	# Local 300 ms throttle keeps the second send from reaching the bridge.
	hud.set_chat_input_text("again")
	hud.press_chat_send_button()
	await wait_physics_frames(1)
	assert_eq(bridge.chat_requests.size(), 1)
	assert_true(hud.get_feedback_text().contains("too fast") or hud.get_feedback_text().contains("too many"), "rate limit notice via chat backend: " + hud.get_feedback_text())
	# History snapshot replaces the ring.
	var replacement: Dictionary = ChatPolicy.make_entry(5, ChatPolicy.CHANNEL_GLOBAL, 1, "Alpha", 1, "fresh history", 2000)
	bridge.chat_history_loaded.emit([replacement])
	await wait_physics_frames(1)
	rendered = "\n".join(PackedStringArray(hud.get_chat_rendered_lines()))
	assert_true(rendered.contains("fresh history"), rendered)
	assert_false(rendered.contains("hello alpha"), "history snapshot replaced older entries")
	# Pause hides/disables chat input through the backend availability gate.
	bridge.match_paused_received.emit({
		"paused": true, "players": [{"slot": 2, "name": "Beta", "remaining_ms": 4000}],
		"min_remaining_ms": 4000, "label": "Beta disconnected",
	})
	await wait_physics_frames(1)
	assert_false(hud.is_chat_input_editable(), "chat input disabled while paused")
	assert_false(match_node.is_chat_input_available())
	match_node.queue_free()
	await wait_physics_frames(1)


func test_pause_menu_ai_takeover_result_rematch_and_terminal_flows() -> void:
	var room_state: Dictionary = _room_state()
	var mounted: Dictionary = await _mount_match(room_state, 1)
	var match_node: NetworkSkirmishMatch = mounted["match"] as NetworkSkirmishMatch
	var bridge: FakeBridge = mounted["bridge"] as FakeBridge
	var hud: SkirmishHud = match_node.get_hud()
	var input: NetworkMatchInput = match_node.get_input()
	_push_compact(match_node.get_skirmish_client(), 1, 5.0, _standard_entities(), _players(), _resource_nodes(), _site_center())
	await wait_physics_frames(1)
	# --- Server pause for a disconnected opponent -> reconnect overlay + gating.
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
	assert_true(hud.get_feedback_text().contains("paused"), "pause feedback: " + hud.get_feedback_text())
	var commands_before: int = bridge.commands.size()
	assert_eq(input.issue_stop(), 0, "no intent leaves the client while paused")
	assert_eq(bridge.commands.size(), commands_before)
	assert_false(hud.is_chat_input_editable())
	bridge.match_resumed_received.emit(room_state)
	await wait_physics_frames(1)
	assert_false(match_node.is_paused_for_reconnect())
	assert_true(input.is_input_enabled(), "commands re-enabled after resume")
	assert_false(match_node.get_reconnect_overlay().is_overlay_visible())
	# --- Shared PauseMenu (same scenes as single-player): open, resume, settings, surrender.
	assert_true(hud.press_menu_button(), "shared HUD menu button opens the pause menu")
	await wait_physics_frames(1)
	assert_true(match_node.is_pause_menu_open(), "Menu button opens the shared PauseMenu")
	assert_false(input.is_input_enabled(), "world input blocked under the pause menu")
	assert_true(match_node.get_pause_menu().get_subtitle_text().contains("Skirmish Arena"), "pause subtitle carries room context")
	assert_false(match_node.get_pause_menu().get_restart_button().visible, "restart is hidden in networked matches")
	match_node.get_pause_menu().get_resume_button().pressed.emit()
	await wait_physics_frames(1)
	assert_false(match_node.is_pause_menu_open())
	assert_true(input.is_input_enabled(), "input re-enabled after closing pause menu")
	hud.get_menu_button().pressed.emit()
	await wait_physics_frames(1)
	match_node.get_pause_menu().get_settings_button().pressed.emit()
	await wait_physics_frames(1)
	assert_true(match_node.is_settings_open(), "shared SettingsOverlay opens from the pause menu")
	match_node.get_settings_overlay().close()
	await wait_physics_frames(1)
	assert_false(match_node.is_settings_open())
	assert_true(match_node.is_pause_menu_open(), "pause menu stays open under settings")
	assert_false(get_scene_tree().paused, "server keeps running; the local tree is not paused by the menu")
	match_node.get_pause_menu().get_surrender_button().pressed.emit()
	await wait_physics_frames(1)
	assert_true(match_node.get_pause_menu().is_surrender_confirm_open(), "surrender opens the shared confirmation")
	match_node.get_pause_menu().get_surrender_cancel_button().pressed.emit()
	await wait_physics_frames(1)
	assert_true(match_node.is_pause_menu_open())
	match_node.get_pause_menu().get_surrender_button().pressed.emit()
	match_node.get_pause_menu().get_surrender_confirm_button().pressed.emit()
	await wait_physics_frames(1)
	assert_eq(bridge.leave_requests, 1, "surrender confirm sends the server-authoritative forfeit")
	assert_true(hud.get_feedback_text().contains("Forfeit"), "forfeit feedback: " + hud.get_feedback_text())
	assert_false(match_node.is_pause_menu_open())
	# --- AI takeover: other seat notice, then local seat spectating state.
	bridge.player_replaced_by_ai_received.emit(2, "Beta")
	await wait_physics_frames(1)
	assert_true(match_node.get_reconnect_overlay().is_overlay_visible())
	assert_eq(match_node.get_reconnect_overlay().get_kind(), ReconnectOverlay.KIND_AI_TAKEOVER)
	assert_true("\n".join(PackedStringArray(hud.get_combat_log_entry_texts())).contains("AI took over Beta's forces."))
	assert_true(input.is_input_enabled())
	bridge.player_replaced_by_ai_received.emit(1, "Alpha")
	await wait_physics_frames(1)
	assert_true(match_node.is_local_ai_taken_over())
	assert_false(input.is_input_enabled())
	assert_true(hud.get_feedback_text().contains("AI took over your seat"))
	assert_eq(input.issue_stop(), 0)
	match_node.queue_free()
	await wait_physics_frames(1)
	# --- Fresh mount for match end -> rich shared result overlay -> rematch in place.
	mounted = await _mount_match(room_state, 1)
	match_node = mounted["match"] as NetworkSkirmishMatch
	bridge = mounted["bridge"] as FakeBridge
	hud = match_node.get_hud()
	_push_compact(match_node.get_skirmish_client(), 1, 295.0, _standard_entities(), _players(320, 90), _resource_nodes(), _site_center())
	await wait_physics_frames(1)
	match_node.get_skirmish_client().event_received.emit({"seq": 1, "tick": 2, "type": &"unit_trained", "entity_id": 14, "owner": 1, "def_id": &"unit.worker"})
	match_node.get_skirmish_client().event_received.emit({"seq": 2, "tick": 2, "type": &"building_completed", "entity_id": 14, "owner": 1, "def_id": &"building.barracks"})
	await wait_physics_frames(1)
	var final_snapshot: Dictionary = SkirmishSnapshot.build(60, 120, 300.0, _players(320, 90), [], 1, 1)
	bridge.match_ended_received.emit(1, final_snapshot)
	await wait_physics_frames(1)
	assert_true(match_node.is_match_over())
	assert_false(match_node.is_session_active())
	assert_false(match_node.get_input().is_input_enabled())
	assert_true(hud.is_result_visible(), "rich result overlay shown through the shared HUD")
	assert_true(hud.is_result_rich(), "result uses MatchResultPanel (rich view)")
	assert_eq(hud.get_result_title(), "VICTORY")
	assert_true(hud.get_result_message().length() > 0)
	var panel: MatchResultPanel = hud.get_result_details_panel()
	assert_not_null(panel)
	assert_true(hud.are_result_buttons_visible(), "rematch / return buttons visible")
	assert_eq(hud.get_result_rematch_button().text, "Ready for Rematch")
	assert_false(hud.get_result_rematch_button().disabled)
	assert_eq(hud.get_result_reason_text().length() > 0, true, "reason line present")
	var stats: Array[Dictionary] = hud.get_result_stats()
	var stats_map: Dictionary = MatchResultModel.stats_to_map(stats)
	assert_eq(String(stats_map.get("duration", "")), "05:00")
	assert_eq(String(stats_map.get("units_trained", "")), "1", "tracked units trained from events")
	assert_eq(String(stats_map.get("buildings_built", "")), "1", "tracked buildings built from events")
	assert_false(hud.is_chat_input_editable(), "chat gated behind the result overlay")
	assert_true(hud.press_result_rematch(), "Rematch button emits result_rematch_requested")
	assert_eq(bridge.ready_requests, [true] as Array)
	assert_false(match_node.request_rematch_ready(), "second ready request is ignored")
	await wait_physics_frames(1)
	assert_true(hud.get_result_rematch_button().disabled)
	assert_true(hud.get_result_rematch_button().text.contains("Waiting"))
	# Server starts the rematch: same scene re-enters a clean session in place.
	bridge.match_started_received.emit(1, room_state)
	await wait_physics_frames(2)
	assert_true(match_node.is_session_active())
	assert_false(match_node.is_match_over())
	assert_false(match_node.has_snapshot())
	assert_false(hud.is_result_visible(), "result overlay hidden for the new match")
	assert_false(match_node.is_rematch_ready())
	assert_eq(match_node.get_presenter().get_view_count(), 0, "old views cleared for the new match")
	assert_eq(match_node.get_hud_world().get_units(1).size(), 0, "old wrappers freed for the new match")
	_push_compact(match_node.get_skirmish_client(), 1, 1.0, [entities_first(), entities_second()], _players(), [], [])
	await wait_physics_frames(1)
	assert_true(match_node.has_snapshot())
	assert_eq(match_node.get_presenter().get_view_count(), 2)
	assert_true(match_node.get_input().is_input_enabled())
	match_node.queue_free()
	await wait_physics_frames(1)
	# --- Terminal room-left flow through the shared rich result overlay.
	mounted = await _mount_match(room_state, 1)
	match_node = mounted["match"] as NetworkSkirmishMatch
	bridge = mounted["bridge"] as FakeBridge
	hud = match_node.get_hud()
	_push_compact(match_node.get_skirmish_client(), 1, 5.0, _standard_entities(), _players(), _resource_nodes(), _site_center())
	await wait_physics_frames(1)
	assert_true(match_node.request_forfeit())
	assert_eq(bridge.leave_requests, 1)
	bridge.room_left_received.emit(&"kicked")
	await wait_physics_frames(1)
	assert_true(hud.is_result_visible())
	assert_true(hud.is_result_rich())
	assert_eq(hud.get_result_title(), "DEFEAT")
	assert_true(hud.get_result_reason_text().contains("surrendered"), "terminal reason text: " + hud.get_result_reason_text())
	assert_true(hud.get_result_rematch_button().disabled)
	assert_eq(hud.get_result_rematch_button().text, "Rematch Unavailable")
	assert_true(hud.get_feedback_text().contains("removed from the room"), "terminal detail feedback: " + hud.get_feedback_text())
	assert_false(match_node.request_rematch_ready())
	assert_false(hud.is_chat_input_editable())
	match_node.queue_free()
	await wait_physics_frames(1)


func entities_first() -> Dictionary:
	return _ent(10, &"building", 1, &"building.town_center", 0.0, 0.0, {"health": 800.0, "max_health": 800.0})


func entities_second() -> Dictionary:
	return _ent(11, &"unit", 1, &"unit.worker", 2.0, 2.0, {"health": 45.0, "max_health": 45.0})