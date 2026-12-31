extends "res://tests/framework/test_case.gd"
## Headless wiring tests for local lobby -> SkirmishMatch startup: full roster,
## nations, teams, map generation player count, AI profile/controllers and the
## all-AI spectator lock.

const MATCH_SCENE: String = "res://scenes/match/skirmish_match.tscn"


func before_each() -> void:
	LocalSkirmishState.clear()
	MatchSetupState.reset()


func after_each() -> void:
	LocalSkirmishState.clear()
	MatchSetupState.reset()


func _prepare_lobby_plan(all_ai: bool, player_count: int, map_size: StringName) -> Dictionary:
	var model := LocalLobbyModel.new()
	assert_true(model.set_map_size(map_size), "map size selected")
	assert_true(model.set_player_count(player_count), "player count selected")
	assert_true(model.set_team_mode(MatchRoster.TEAM_MODE_TWO), "2 teams selected")
	var nations: Array[StringName] = NationRegistry.get_nation_ids()
	var nation_count: int = nations.size()
	for slot: int in range(1, player_count + 1):
		assert_true(model.set_slot_nation(slot, nations[(slot - 1) % nation_count]), "nation slot %d" % slot)
	assert_true(model.set_seed(4242), "seed selected")
	assert_true(model.set_rule("auto_attack_enabled", false), "auto-attack off")
	assert_true(model.set_rule("territory_enabled", true), "territory on")
	var profiles: Array[StringName] = AiProfileCatalog.get_ids()
	var profile_id: StringName = profiles[mini(1, profiles.size() - 1)]
	assert_true(model.set_ai_profile(profile_id), "AI profile selected")
	if all_ai:
		assert_true(model.set_all_ai_mode(true), "all-AI spectator mode on")
	var plan: Dictionary = model.build_match_plan()
	LocalSkirmishState.prepare(plan)
	return plan


func _boot_match() -> SkirmishMatch:
	var scene: PackedScene = load(MATCH_SCENE) as PackedScene
	assert_not_null(scene, "match scene loads")
	var match_node: SkirmishMatch = scene.instantiate() as SkirmishMatch
	add_root_node(match_node)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	return match_node


func test_human_four_player_local_plan_wires_roster_nations_map_and_ai() -> void:
	var plan: Dictionary = _prepare_lobby_plan(false, 4, &"four")
	var match_node: SkirmishMatch = await _boot_match()
	assert_true(match_node.is_backend_ready(), "world backend ready")
	assert_false(match_node.is_spectator_mode(), "human match is not spectator")
	assert_true(match_node.is_local_input_enabled(), "local human commands enabled")
	assert_eq(match_node.get_spectator_banner_text(), "", "no spectator banner in human match")
	var roster: MatchRoster = match_node.get_match_roster()
	assert_not_null(roster, "match stores its roster")
	assert_eq(roster.get_player_count(), 4, "roster has 4 active seats")
	assert_eq(roster.get_active_player_ids(), [1, 2, 3, 4] as Array[int], "active seat ids")
	assert_eq(roster.get_human_player_ids(), [1] as Array[int], "seat 1 is local human")
	assert_eq(roster.get_ai_player_ids(), [2, 3, 4] as Array[int], "seats 2..4 AI")
	assert_false(roster.all_ai_mode, "human roster not all-AI")
	var world: Node3D = match_node.get_world()
	assert_not_null(world, "world exists")
	assert_eq(world.call("get_active_player_ids"), [1, 2, 3, 4] as Array[int], "world runs all 4 active players")
	var world_roster: MatchRoster = world.call("get_roster") as MatchRoster
	assert_not_null(world_roster, "world received roster")
	assert_eq(world_roster.get_player_count(), 4, "world roster active count")
	assert_false(world_roster.all_ai_mode, "world roster human mode")
	var plan_nations: Dictionary = plan["nations"] as Dictionary
	for player_id: int in [1, 2, 3, 4]:
		assert_eq(
			String(world.call("get_player_nation_id", player_id)),
			String(plan_nations[player_id]),
			"world nation for player %d" % player_id
		)
		assert_eq(
			int(world.call("get_player_team", player_id)),
			roster.get_team_id(player_id),
			"world team for player %d" % player_id
		)
	assert_true(world.call("is_ai_player", 1) == false, "player 1 is not AI in human mode")
	var controllers: Dictionary = world.call("get_ai_controllers") as Dictionary
	assert_eq(controllers.size(), 3, "one AI controller per AI slot")
	for ai_id: int in [2, 3, 4]:
		var controller: SkirmishAiController = controllers.get(ai_id, null) as SkirmishAiController
		assert_not_null(controller, "AI controller for slot %d" % ai_id)
		if controller != null:
			assert_true(controller.is_enabled(), "AI controller %d enabled" % ai_id)
			assert_eq(controller.get_player_id(), ai_id, "AI controller player id")
	assert_null(controllers.get(1, null), "human slot has no AI controller")
	assert_eq(
		StringName(world.call("get_ai_profile_id")),
		StringName(String(plan["ai_profile_id"])),
		"world uses lobby AI profile"
	)
	assert_false(bool(world.call("is_auto_attack_enabled")), "auto-attack option applied")
	assert_true(bool(world.call("is_territory_enabled")), "territory option applied")
	var map: TestValleyMap = match_node.get_map()
	assert_not_null(map, "map exists")
	assert_eq(String(map.definition.map_size_id), "four", "map size id from roster")
	assert_eq(map.definition.spawn_points.size(), 4, "map generated for 4 active players, not hardcoded 2")
	var hud: SkirmishHud = match_node.get_hud()
	assert_true(hud.get_map_name().contains("4 Players"), "HUD map subtitle reports 4 players")
	assert_true(match_node.has_local_human_viewer(), "human seat drives local HUD")
	assert_false(hud.is_ai_only_view(), "human HUD not AI-only")
	var minimap: SkirmishMinimap = hud.get_minimap()
	assert_true(minimap.is_auto_processing(), "human minimap stays on its cadence")
	assert_eq(world.call("get_fog_viewer_ids"), [1] as Array[int], "fog viewers are human seats only")
	# Embedding host can request a clean restart; scene stays intact.
	var restarts: Array[bool] = []
	match_node.connect("restart_requested", func() -> void: restarts.append(true))
	match_node.request_restart()
	assert_eq(restarts.size(), 1, "rematch/restart still available in human match")


func test_three_player_local_plan_generates_three_spawns() -> void:
	_prepare_lobby_plan(false, 3, &"four")
	var match_node: SkirmishMatch = await _boot_match()
	assert_true(match_node.is_backend_ready(), "backend ready for 3 players")
	var world: Node3D = match_node.get_world()
	assert_eq(world.call("get_active_player_ids"), [1, 2, 3] as Array[int], "3 active players")
	assert_eq((world.call("get_ai_controllers") as Dictionary).keys().size(), 2, "2 AI controllers for seats 2 and 3")
	var map: TestValleyMap = match_node.get_map()
	assert_eq(String(map.definition.map_size_id), "four", "size four map")
	assert_eq(map.definition.spawn_points.size(), 3, "map generates exactly 3 active spawns")


func test_all_ai_spectator_plan_runs_ai_everywhere_and_locks_local_input() -> void:
	var plan: Dictionary = _prepare_lobby_plan(true, 2, &"duel")
	var match_node: SkirmishMatch = await _boot_match()
	assert_true(match_node.is_backend_ready(), "spectator backend ready")
	assert_true(match_node.is_spectator_mode(), "spectator flag resolved")
	assert_false(match_node.is_local_input_enabled(), "local RTS commands disabled in spectator")
	assert_false(match_node.get_input_controller().are_commands_enabled(), "input controller commands disabled")
	assert_true(match_node.get_selection().is_empty(), "spectator has no selection")
	assert_not_null(match_node.get_world(), "spectator world exists")
	var world: Node3D = match_node.get_world()
	var roster: MatchRoster = world.call("get_roster") as MatchRoster
	assert_not_null(roster, "spectator world roster")
	assert_true(roster.all_ai_mode, "world roster all-AI spectator")
	assert_eq(roster.get_human_count(), 0, "spectator roster has no human")
	assert_eq(roster.get_ai_player_ids(), [1, 2] as Array[int], "both seats AI")
	assert_true(world.call("is_ai_player", 1) == true, "player 1 AI-controlled")
	assert_true(world.call("is_ai_player", 2) == true, "player 2 AI-controlled")
	var controllers: Dictionary = world.call("get_ai_controllers") as Dictionary
	assert_eq(controllers.size(), 2, "AI controllers for every active slot")
	for ai_id: int in [1, 2]:
		var controller: SkirmishAiController = controllers.get(ai_id, null) as SkirmishAiController
		assert_not_null(controller, "AI controller slot %d" % ai_id)
		if controller != null:
			assert_true(controller.is_enabled(), "AI controller %d enabled" % ai_id)
			controller.advance(3.5)
			assert_false(controller.get_last_plan().is_empty(), "AI controller %d runs a decision (player 1 included)" % ai_id)
	assert_false(bool(world.call("is_fog_enabled")), "spectator view forces fog off")
	var map: TestValleyMap = match_node.get_map()
	assert_eq(map.definition.spawn_points.size(), 2, "duel map for 2 AI seats")
	var hud: SkirmishHud = match_node.get_hud()
	assert_true(hud.get_map_name().contains("AI vs AI"), "HUD subtitle shows AI vs AI")
	assert_true(hud.get_map_name().contains("Spectating"), "HUD subtitle shows Spectating")
	assert_eq(hud.get_objective_label().text, "Spectating AI vs AI", "HUD objective shows spectating")
	assert_false(match_node.has_local_human_viewer(), "AI-only spectator has no human HUD seat")
	assert_true(hud.is_ai_only_view(), "spectator HUD disabled for AI-only view")
	assert_false(hud.get_hud_root().visible, "AI-only spectator HUD root stays hidden")
	var spectator_minimap: SkirmishMinimap = hud.get_minimap()
	assert_false(spectator_minimap.is_auto_processing(), "AI-only spectator minimap processing disabled")
	assert_false(spectator_minimap.is_processing(), "AI-only spectator minimap not per-frame processing")
	assert_false(spectator_minimap.visible, "AI-only spectator minimap hidden")
	assert_eq(world.call("get_fog_viewer_ids"), [] as Array[int], "no fog grids for all-AI roster")
	var banner_text: String = match_node.get_spectator_banner_text()
	assert_true(banner_text.contains("SPECTATING"), "visible spectator banner text")
	assert_false(match_node.request_surrender(), "spectator cannot surrender an AI seat")
	assert_true(bool(plan["spectator"]), "plan spectator flag")
	# Result snapshot/model present a spectator outcome (no local victory/defeat).
	var snapshot: Dictionary = match_node.build_match_result_snapshot()
	assert_true(bool(snapshot.get("spectator", false)), "result snapshot carries spectator flag")
	var view: Dictionary = MatchResultModel.build_view({
		"spectator": true,
		"winner_player_id": 2,
		"winner_team_id": 2,
		"winner_name": "AI 2",
		"reason": &"town_center_destroyed",
		"map_name": "Test Valley",
		"elapsed_seconds": 120.0,
	})
	assert_eq(String(view.get("title", "")), "AI 2 WINS", "spectator result title names AI winner")
	assert_true(String(view.get("message", "")).contains("AI 2"), "spectator result message names winner")
	assert_false(String(view.get("message", "")).contains("your"), "spectator message is not addressed to a local player")
	var draw_view: Dictionary = MatchResultModel.build_view({"spectator": true, "winner_player_id": 0, "winner_team_id": 0})
	assert_eq(String(draw_view.get("title", "")), "DRAW", "spectator draw title")
	# Rematch/return-to-menu flow remains available while match is not over.
	var restarts: Array[bool] = []
	match_node.connect("restart_requested", func() -> void: restarts.append(true))
	match_node.request_rematch()
	assert_eq(restarts.size(), 1, "spectator can request rematch")
