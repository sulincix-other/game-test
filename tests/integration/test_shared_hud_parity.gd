extends "res://tests/framework/test_case.gd"
## Parity test: the networked skirmish match and the single-player skirmish
## match use the exact same shared `SkirmishHud` scene/script and produce the
## same visible HUD layout/rects at 1600x900 and 1280x720 for common states
## (empty selection, worker build tab, Town Center train/age tabs, result
## overlay). Network-only behavior (mirror authority, chat, pause/result flow)
## is covered by test_network_skirmish_match.gd.

class FakeBridge extends DedicatedServerBridge:
	var commands: Array[Dictionary] = []
	var chat_requests: Array = []

	func is_connected_client() -> bool:
		return true

	func is_server_side() -> bool:
		return false

	func request_skirmish_command(request: Dictionary) -> Error:
		commands.append(request.duplicate(true))
		return OK

	func request_skirmish_ack(_room_id: String, _seq: int) -> Error:
		return OK

	func request_skirmish_resync(_room_id: String) -> Error:
		return OK

	func request_set_ready(_ready: bool) -> Error:
		return OK

	func request_leave_room() -> Error:
		return OK

	func request_chat(channel: StringName, text: String) -> Error:
		chat_requests.append([channel, text])
		return OK

	func request_chat_history() -> Error:
		return OK


const SEED: int = 4242
const LOCAL_MATCH_SCENE: String = "res://scenes/match/skirmish_match.tscn"
const NETWORK_MATCH_SCENE: String = "res://scenes/match/network_skirmish_match.tscn"
const HUD_SCENE: String = "res://scenes/ui/skirmish_hud.tscn"
const WINDOW_SIZES: Array[Vector2i] = [Vector2i(1600, 900), Vector2i(1280, 720)]
const FIXED_PANELS: Array[String] = [
	"Root/MatchStrip", "Root/ResourceColumn", "Root/Minimap",
	"Root/TopRightBar", "Root/CommandMenu", "Root/FeedbackToast",
]
const RECT_TOLERANCE: float = 1.0


func before_each() -> void:
	if get_scene_tree() != null:
		get_scene_tree().paused = false
		get_scene_tree().root.size = Vector2i(1600, 900)


func after_each() -> void:
	get_scene_tree().paused = false
	get_scene_tree().root.size = Vector2i(1600, 900)
	SkirmishLobby.pending_launch = {}
	DedicatedConnectionState.reset()
	NetworkMatchMapCache.dispose()


func _room_state() -> Dictionary:
	var roster: MatchRoster = MatchRoster.create_lobby(1001, "Alpha", &"duel")
	roster.set_seed(SEED)
	roster.set_player_kind(2, MatchRoster.KIND_HUMAN, 2002, "Beta")
	roster.apply_team_mode(&"two_teams")
	roster.set_slot_nation(1, &"nation.aurelith")
	roster.set_slot_nation(2, &"nation.ironvale")
	roster.set_slot_team(1, 1)
	roster.set_slot_team(2, 2)
	roster.resolve_names(SEED)
	return {
		"room_id": "parity-room", "name": "Parity Room", "state": &"in_match",
		"max_players": 2, "mode": &"skirmish", "roster": roster.to_dict(),
		"match_options": {
			"fog_of_war_enabled": false, "fog_start_explored": true,
			"heroes_enabled": true, "territory_enabled": false,
			"starting_age_id": "age.outpost", "score_target": 600,
			"match_time_limit_seconds": 900, "auto_attack_enabled": false,
		},
		"players": [
			{"slot": 1, "name": "Alpha", "is_ai": false, "connected": true},
			{"slot": 2, "name": "Beta", "is_ai": false, "connected": true},
		],
	}


func _spawn_local_match() -> SkirmishMatch:
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", SEED, &"duel", {
		"auto_attack_enabled": false, "fog_of_war_enabled": false, "fog_start_explored": true,
	})
	MatchSetupState.resolve_and_store(SEED)
	var packed: PackedScene = load(LOCAL_MATCH_SCENE) as PackedScene
	assert_not_null(packed, "single-player skirmish_match.tscn loads")
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Variant = match_scene.get_world()
	if world != null and world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	if world != null and world.has_method("set_physics_process"):
		world.call("set_physics_process", false)
	match_scene.get_camera_rig().edge_pan_enabled = false
	await wait_physics_frames(6)
	var hud: SkirmishHud = match_scene.get_hud()
	hud.onboarding_hints_enabled = false
	hud.dismiss_onboarding_hints()
	hud.show_feedback("", false)
	match_scene.refresh_hud()
	await wait_physics_frames(3)
	return match_scene


func _spawn_network_match() -> NetworkSkirmishMatch:
	var room: Dictionary = _room_state()
	NetworkSkirmishMatch.remember_handoff(room, 1, "")
	var packed: PackedScene = load(NETWORK_MATCH_SCENE) as PackedScene
	var match_node: NetworkSkirmishMatch = packed.instantiate() as NetworkSkirmishMatch
	var old_bridge: Node = match_node.get_node("Bridge")
	match_node.remove_child(old_bridge)
	old_bridge.free()
	var fake := FakeBridge.new()
	fake.name = "Bridge"
	match_node.add_child(fake)
	add_root_node(match_node)
	await wait_physics_frames(3)
	var entities: Array = [
		{"id": 10, "kind": &"building", "owner": 1, "def_id": &"building.town_center", "x": 0.0, "y": 0.0, "z": 0.0, "health": 800.0, "max_health": 800.0, "state": &"idle", "construction": 1.0, "yaw": 0.0},
		{"id": 11, "kind": &"unit", "owner": 1, "def_id": &"unit.worker", "x": 2.0, "y": 0.0, "z": 2.0, "health": 45.0, "max_health": 45.0, "state": &"idle", "construction": 1.0, "yaw": 0.0},
		{"id": 12, "kind": &"unit", "owner": 1, "def_id": &"hero.aurelith_dawnmarshal", "x": 1.0, "y": 0.0, "z": 3.0, "health": 520.0, "max_health": 520.0, "state": &"idle", "construction": 1.0, "yaw": 0.0, "mounted": false},
		{"id": 20, "kind": &"unit", "owner": 2, "def_id": &"unit.worker", "x": 30.0, "y": 0.0, "z": 30.0, "health": 45.0, "max_health": 45.0, "state": &"idle", "construction": 1.0, "yaw": 0.0},
	]
	var players: Dictionary = {
		1: {"wood": 200, "stone": 100, "gold": 80, "food": 300, "age": &"age.outpost", "score": 0, "eliminated": false, "pop_used": 3, "pop_cap": 20},
		2: {"wood": 200, "stone": 100, "gold": 80, "food": 300, "age": &"age.outpost", "score": 0, "eliminated": false, "pop_used": 1, "pop_cap": 20},
	}
	match_node.get_skirmish_client().snapshot_accepted.emit({
		"kind": "skirmish", "seq": 1, "tick": 2, "elapsed": 5.0,
		"players": players, "entities": entities, "resources": [], "sites": [],
		"winner_player_id": 0, "winner_team_id": 0, "you_slot": 0,
	})
	await wait_physics_frames(2)
	var hud: SkirmishHud = match_node.get_hud()
	hud.onboarding_hints_enabled = false
	hud.dismiss_onboarding_hints()
	hud.show_feedback("", false)
	await wait_physics_frames(1)
	return match_node


func _local_worker(match_scene: SkirmishMatch) -> Variant:
	var world: Variant = match_scene.get_world()
	for unit: Variant in world.call("get_units", 1) as Array:
		if unit != null and is_instance_valid(unit) and bool(unit.call("is_worker")):
			return unit
	return null


func _local_town_center(match_scene: SkirmishMatch) -> Variant:
	var world: Variant = match_scene.get_world()
	for building: Variant in world.call("get_buildings", 1) as Array:
		if building == null or not is_instance_valid(building):
			continue
		var definition: Variant = building.call("get_definition")
		if definition != null and StringName(str(definition.get("building_id"))) == &"building.town_center":
			return building
	return null


func _frame_settle() -> void:
	for _index: int in range(3):
		await get_scene_tree().process_frame
	await wait_physics_frames(2)
	await get_scene_tree().process_frame


func _assert_same_control_tree(local_hud: SkirmishHud, network_hud: SkirmishHud) -> void:
	var local_nodes: Dictionary = _control_tree(local_hud)
	var network_nodes: Dictionary = _control_tree(network_hud)
	assert_eq(local_nodes.keys().size(), network_nodes.keys().size(), "identical Control node count in shared HUD")
	for path: Variant in local_nodes.keys():
		assert_true(network_nodes.has(path), "Control path present in both HUDs: %s" % String(path))
		assert_eq(network_nodes.get(path), local_nodes.get(path), "same Control class at %s" % String(path))


func _control_tree(hud: SkirmishHud) -> Dictionary:
	# Dynamic list rows (chat lines, territory site rows) depend on live match
	# content; compare the static authored Control skeleton around them.
	var result: Dictionary = {}
	var stack: Array[Node] = [hud]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		var node_path: String = String(hud.get_path_to(node))
		var dynamic_row: bool = (
			node_path.begins_with("Root/TerritoryPanel/Margin/Column/SiteList/")
			or node_path.begins_with("Root/TerritoryPanel/Margin/Column/ScoreRow/")
			or (node_path.begins_with("Root/ChatPanel/") and node_path.contains("/LogLines/"))
		)
		if node is Control and not dynamic_row:
			result[node_path] = (node as Control).get_class()
		for child: Node in node.get_children():
			stack.append(child)
	return result


func _assert_panel_rects_match(label: String, local_hud: SkirmishHud, network_hud: SkirmishHud) -> void:
	for panel_path: String in FIXED_PANELS:
		var local_panel: Control = local_hud.get_node_or_null(panel_path) as Control
		var network_panel: Control = network_hud.get_node_or_null(panel_path) as Control
		assert_not_null(local_panel, "local HUD panel %s exists" % panel_path)
		assert_not_null(network_panel, "network HUD panel %s exists" % panel_path)
		if local_panel == null or network_panel == null:
			continue
		assert_eq(network_panel.visible, local_panel.visible, "%s: %s visibility matches single-player" % [label, panel_path])
		if not local_panel.visible:
			continue
		_assert_rects_close(local_panel.get_global_rect(), network_panel.get_global_rect(), "%s: %s rect matches single-player" % [label, panel_path])


func _assert_rects_close(a: Rect2, b: Rect2, message: String) -> void:
	var close: bool = (
		absf(a.position.x - b.position.x) <= RECT_TOLERANCE
		and absf(a.position.y - b.position.y) <= RECT_TOLERANCE
		and absf(a.size.x - b.size.x) <= RECT_TOLERANCE
		and absf(a.size.y - b.size.y) <= RECT_TOLERANCE
	)
	assert_true(close, "%s (local=%s network=%s)" % [message, str(a), str(b)])


func _find_network_worker_id(match_node: NetworkSkirmishMatch) -> int:
	for entity: Dictionary in match_node.get_mirror().get_entities():
		if int(entity.get("owner", 0)) == 1 and String(entity.get("def_id", "")) == "unit.worker":
			return int(entity.get("id", 0))
	return 0


func _find_network_tc_id(match_node: NetworkSkirmishMatch) -> int:
	for entity: Dictionary in match_node.get_mirror().get_entities():
		if int(entity.get("owner", 0)) == 1 and String(entity.get("def_id", "")) == "building.town_center":
			return int(entity.get("id", 0))
	return 0


func _result_snapshot() -> Dictionary:
	return {
		"winner_player_id": 1, "winner_team_id": 1, "reason": &"territory_score",
		"elapsed_seconds": 300.0, "sudden_death": false,
		"local_player_id": 1, "local_team": 1, "teams": [1, 2],
		"team_scores": {1: 120, 2: 80},
		"sites": [{"site_id": "site.crossroads", "label": "Crossroads", "owner_team": 1, "capturing_team": 0, "progress": 0.0, "contested": false}],
		"winner_name": "", "map_name": "Test Valley", "seed": SEED,
		"nation": "Aurelith", "hero": "Aurelith Dawnmarshal",
		"tracked_stats": {"units_trained": 4, "buildings_built": 2, "units_lost": 1, "buildings_lost": 0, "hero_kills": 1},
	}


func test_shared_hud_scene_script_structure_and_layout_parity() -> void:
	# Both match scenes instance the same HUD scene resource.
	var local_scene_text: String = FileAccess.get_file_as_string(LOCAL_MATCH_SCENE)
	var network_scene_text: String = FileAccess.get_file_as_string(NETWORK_MATCH_SCENE)
	assert_true(local_scene_text.contains("path=\"res://scenes/ui/skirmish_hud.tscn\""), "single-player scene instances skirmish_hud.tscn")
	assert_true(network_scene_text.contains("path=\"res://scenes/ui/skirmish_hud.tscn\""), "network scene instances skirmish_hud.tscn")
	var local_match: SkirmishMatch = await _spawn_local_match()
	var network_match: NetworkSkirmishMatch = await _spawn_network_match()
	var local_hud: SkirmishHud = local_match.get_hud()
	var network_hud: SkirmishHud = network_match.get_hud()
	assert_true(local_hud is SkirmishHud and network_hud is SkirmishHud, "both matches expose SkirmishHud")
	assert_eq(network_hud.scene_file_path, local_hud.scene_file_path, "network HUD uses the single-player HUD scene file")
	assert_eq(network_hud.get_script(), local_hud.get_script(), "network HUD runs the single-player HUD script")
	var fresh_hud: SkirmishHud = (load(HUD_SCENE) as PackedScene).instantiate() as SkirmishHud
	assert_eq(network_hud.scene_file_path, fresh_hud.scene_file_path)
	fresh_hud.free()
	_assert_same_control_tree(local_hud, network_hud)
	for size: Vector2i in WINDOW_SIZES:
		get_scene_tree().root.size = size
		await _frame_settle()
		_assert_panel_rects_match("empty selection @%dx%d" % [size.x, size.y], local_hud, network_hud)
	# Worker selection -> shared worker build card / build tab.
	var local_worker: Variant = _local_worker(local_match)
	assert_not_null(local_worker, "local match starts with a worker")
	local_match.get_selection().select_many([local_worker])
	local_match.refresh_hud()
	var worker_id: int = _find_network_worker_id(network_match)
	assert_greater(float(worker_id), 0.0, "network mirror has a worker")
	network_match.get_input().select_ids([worker_id])
	await _frame_settle()
	assert_eq(network_hud.get_selection_title(), local_hud.get_selection_title(), "both HUDs show the same worker title")
	assert_eq(network_hud.get_selection_title(), "Worker")
	assert_eq(network_hud.get_command_menu_context(), local_hud.get_command_menu_context(), "both HUDs resolve the worker command context")
	assert_eq(network_hud.get_command_menu_context(), &"worker")
	assert_eq(network_hud.get_active_tab(), local_hud.get_active_tab(), "both HUDs open the same default worker tab")
	assert_eq(network_hud.is_build_bar_visible(), local_hud.is_build_bar_visible(), "build bar visibility parity")
	var local_builds: Array[StringName] = local_hud.get_build_button_ids()
	var network_builds: Array[StringName] = network_hud.get_build_button_ids()
	local_builds.sort()
	network_builds.sort()
	assert_eq(network_builds, local_builds, "worker build tiles come from the same content/unlock rules")
	assert_greater(float(network_builds.size()), 5.0, "shared build tab renders building tiles")
	for size: Vector2i in WINDOW_SIZES:
		get_scene_tree().root.size = size
		await _frame_settle()
		_assert_panel_rects_match("worker build tab @%dx%d" % [size.x, size.y], local_hud, network_hud)
	# Town Center selection -> shared train / age tabs.
	var local_tc: Variant = _local_town_center(local_match)
	assert_not_null(local_tc, "local match starts with a town center")
	local_match.get_selection().select_many([local_tc])
	local_match.refresh_hud()
	await _frame_settle()
	var tc_id: int = _find_network_tc_id(network_match)
	assert_greater(float(tc_id), 0.0, "network mirror has a town center")
	network_match.get_input().select_ids([tc_id])
	await _frame_settle()
	assert_eq(network_hud.get_selection_title(), local_hud.get_selection_title(), "both HUDs show the same town center title")
	assert_eq(network_hud.get_selection_title(), "Town Center")
	assert_eq(network_hud.get_command_menu_context(), local_hud.get_command_menu_context(), "both HUDs resolve the own-building command context")
	assert_eq(network_hud.get_command_menu_context(), &"building")
	assert_eq(network_hud.get_train_button_ids(), local_hud.get_train_button_ids(), "same train tile list from the shared town center definition")
	assert_true(network_hud.get_train_button_ids().has(&"unit.worker"), "town center exposes worker training")
	network_hud.select_command_tab(&"train")
	local_hud.select_command_tab(&"train")
	await _frame_settle()
	assert_eq(network_hud.get_command_menu().get_tab_ids(), local_hud.get_command_menu().get_tab_ids(), "same building tab list (train/age/hero)")
	assert_true(network_hud.get_command_menu().get_tab_ids().has(&"age"), "age tab hosted by town center in both HUDs")
	network_hud.select_command_tab(&"age")
	local_hud.select_command_tab(&"age")
	await _frame_settle()
	network_hud.select_command_tab(&"train")
	local_hud.select_command_tab(&"train")
	await _frame_settle()
	for size: Vector2i in WINDOW_SIZES:
		get_scene_tree().root.size = size
		await _frame_settle()
		_assert_panel_rects_match("town center train tab @%dx%d" % [size.x, size.y], local_hud, network_hud)
	# Shared rich result overlay parity with the exact same snapshot.
	var result_snapshot: Dictionary = _result_snapshot()
	local_hud.show_match_result(result_snapshot)
	network_hud.show_match_result(result_snapshot)
	await _frame_settle()
	assert_true(local_hud.is_result_rich() and network_hud.is_result_rich(), "both HUDs render the rich MatchResultPanel")
	assert_eq(network_hud.get_result_title(), local_hud.get_result_title(), "same result title")
	assert_eq(network_hud.get_result_message(), local_hud.get_result_message(), "same result message")
	assert_eq(network_hud.get_result_reason_text(), local_hud.get_result_reason_text(), "same result reason")
	assert_eq(MatchResultModel.stats_to_map(network_hud.get_result_stats()), MatchResultModel.stats_to_map(local_hud.get_result_stats()), "same result stat rows")
	for size: Vector2i in WINDOW_SIZES:
		get_scene_tree().root.size = size
		await _frame_settle()
		var local_overlay: Control = local_hud.get_result_overlay()
		var network_overlay: Control = network_hud.get_result_overlay()
		assert_not_null(local_overlay)
		assert_not_null(network_overlay)
		if local_overlay != null and network_overlay != null:
			assert_eq(network_overlay.visible, local_overlay.visible)
			_assert_rects_close(local_overlay.get_global_rect(), network_overlay.get_global_rect(), "result overlay rect @%dx%d" % [size.x, size.y])
		var local_panel: MatchResultPanel = local_hud.get_result_details_panel()
		var network_panel: MatchResultPanel = network_hud.get_result_details_panel()
		assert_not_null(local_panel)
		assert_not_null(network_panel)
		if local_panel != null and network_panel != null:
			_assert_rects_close(local_panel.get_global_rect(), network_panel.get_global_rect(), "result panel rect @%dx%d" % [size.x, size.y])
			assert_eq(network_panel.get_winner_text(), local_panel.get_winner_text(), "same result winner line")
			assert_eq(network_panel.get_meta_text(), local_panel.get_meta_text(), "same result meta line")
	network_hud.hide_result()
	local_hud.hide_result()
	await _frame_settle()
	assert_false(network_hud.is_result_visible())
	# Network-only behavior sanity on the same HUD: chat input is wired to the
	# chat backend (single ChatPanel, not a second HUD copy).
	assert_true(network_hud.is_chat_input_editable(), "shared chat box editable in the live networked session")
	assert_not_null(network_hud.get_chat_panel(), "shared HUD owns the single network ChatPanel")
	local_match.queue_free()
	network_match.queue_free()
	await wait_physics_frames(1)
