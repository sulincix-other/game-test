extends "res://tests/framework/test_case.gd"
## Local single-player lobby: pure model (player count, teams, nations, rules,
## all-AI spectator), real scene controls and main-menu routing/CLI guards.

const LOBBY_SCENE: String = "res://scenes/menus/local_skirmish_lobby.tscn"
const MAIN_MENU_SCENE: String = "res://scenes/menus/main_menu.tscn"


func before_each() -> void:
	LocalSkirmishState.clear()
	MatchSetupState.reset()


func after_each() -> void:
	LocalSkirmishState.clear()
	MatchSetupState.reset()


func test_model_defaults_and_player_count_capacity() -> void:
	var model := LocalLobbyModel.new()
	assert_true(model.can_start(), "default 2-seat roster can start")
	assert_eq(model.get_player_count(), 2, "default 2 players")
	assert_eq(model.get_capacity(), 2, "duel capacity 2")
	assert_eq(model.team_mode, MatchRoster.TEAM_MODE_FFA, "default FFA")
	assert_false(model.is_spectator(), "human by default")
	assert_false(model.set_player_count(3), "duel rejects 3 players")
	assert_false(model.set_player_count(1), "below 2 players rejected")
	assert_true(model.set_map_size(&"four"), "four map accepted")
	assert_eq(model.get_capacity(), 4, "four capacity 4")
	assert_true(model.set_player_count(4), "4 players on four map")
	assert_eq(model.get_player_count(), 4, "active count 4")
	assert_eq(model.roster.get_slot_kind(1), MatchRoster.KIND_HUMAN, "seat 1 human")
	assert_eq(model.roster.get_ai_player_ids(), [2, 3, 4] as Array[int], "seats 2..4 AI")
	assert_true(model.roster.validate().is_empty(), "roster validates")
	assert_false(model.set_player_count(5), "above capacity rejected")
	assert_true(model.set_map_size(&"duel"), "back to duel")
	assert_eq(model.get_player_count(), 2, "player count clamps to smaller capacity")
	assert_eq(model.roster.get_active_player_ids(), [1, 2] as Array[int], "extra seats closed")


func test_team_modes_and_slot_team_assignment() -> void:
	var model := LocalLobbyModel.new()
	assert_true(model.set_map_size(&"four"), "four map")
	assert_true(model.set_player_count(4), "4 players")
	# FFA fixes team_id == player_id and rejects overrides.
	assert_eq(model.roster.get_team_id(1), 1, "FFA seat 1 team 1")
	assert_eq(model.roster.get_team_id(3), 3, "FFA seat 3 team 3")
	assert_false(model.set_slot_team(1, 2), "FFA rejects team override")
	assert_eq(model.cycle_slot_team(2), 2, "FFA cycle keeps own id")
	assert_true(model.set_team_mode(MatchRoster.TEAM_MODE_TWO), "2 teams valid for 4")
	assert_eq(model.get_team_count(), 2, "two teams")
	assert_eq(model.roster.get_team_id(1), 1, "round robin seat 1 team 1")
	assert_eq(model.roster.get_team_id(2), 2, "round robin seat 2 team 2")
	assert_eq(model.roster.get_team_id(3), 1, "round robin seat 3 team 1")
	assert_eq(model.roster.get_team_id(4), 2, "round robin seat 4 team 2")
	assert_true(model.set_slot_team(2, 1), "seat 2 joins team 1")
	assert_eq(model.roster.get_team_id(2), 1, "team override stored")
	assert_false(model.set_slot_team(2, 3), "team beyond mode count rejected")
	assert_eq(model.cycle_slot_team(2), 2, "cycle wraps to team 2")
	assert_true(model.set_team_mode(MatchRoster.TEAM_MODE_FOUR), "4 teams valid for 4")
	assert_eq(model.get_team_count(), 4, "four teams")
	assert_true(model.set_map_size(&"duel"), "shrink map to duel")
	assert_eq(model.get_player_count(), 2, "count clamped to 2")
	assert_eq(model.team_mode, MatchRoster.TEAM_MODE_TWO, "4-team mode downgrades to 2 teams at 2 players")
	assert_false(model.set_team_mode(MatchRoster.TEAM_MODE_THREE), "3 teams rejected at 2 players")


func test_nations_options_and_plan_resolution() -> void:
	var model := LocalLobbyModel.new()
	var nations: Array[StringName] = NationRegistry.get_nation_ids()
	assert_true(model.set_map_size(&"four"), "four map")
	assert_true(model.set_player_count(3), "3 players")
	var first: StringName = nations[0]
	var second: StringName = nations[1]
	assert_true(model.set_slot_nation(1, first), "seat 1 nation")
	assert_true(model.set_slot_nation(2, second), "seat 2 nation")
	assert_true(model.set_slot_nation(3, &"random"), "seat 3 random")
	assert_eq(model.roster.get_slot_nation(1), first, "seat 1 stored")
	assert_eq(model.roster.get_slot_nation(2), second, "seat 2 stored")
	assert_eq(model.roster.get_slot_nation(3), &"", "random stored empty")
	assert_false(model.set_slot_nation(1, &"nation.does_not_exist"), "unknown nation rejected")
	assert_false(model.set_slot_nation(4, &"random"), "inactive seat rejected")
	assert_true(model.set_map_type(&"unknown"), "map type unknown accepted")
	assert_false(model.set_map_type(&"not_a_map"), "unknown map type rejected")
	assert_true(model.set_seed(12345), "seed accepted")
	assert_false(model.set_seed(-1), "negative seed rejected")
	assert_true(model.set_starting_age(&"age.castle"), "starting age accepted")
	assert_false(model.set_starting_age(&"age.nope"), "bad age rejected")
	assert_true(model.set_starting_resources(5.0), "starting resources accepted")
	assert_false(model.set_starting_resources(2.5), "unsupported multiplier rejected")
	assert_true(model.set_rule("auto_attack_enabled", false), "auto attack rule")
	assert_true(model.set_rule("territory_enabled", false), "territory rule")
	var profile_ids: Array[StringName] = AiProfileCatalog.get_ids()
	assert_true(not profile_ids.is_empty(), "AI profiles exist")
	assert_true(model.set_ai_profile(profile_ids[0]), "AI profile accepted")
	assert_false(model.set_ai_profile(&"ai.missing_profile"), "bad profile rejected")
	assert_true(model.set_player_hero_id(&""), "hero hook default nation hero")
	assert_false(model.set_player_hero_id(&"hero.missing"), "bad hero hook rejected")
	var plan: Dictionary = model.build_match_plan()
	assert_eq(String(plan["source"]), "local_lobby", "plan source")
	assert_eq(String(plan["size_id"]), "four", "plan size")
	assert_eq(int(plan["seed"]), 12345, "fixed seed preserved")
	assert_eq(String(plan["map_type_id"]), "unknown", "map type in plan")
	assert_false(bool(plan["spectator"]), "human plan not spectator")
	assert_eq(int(plan["player_count"]), 3, "plan player count 3")
	var plan_roster: MatchRoster = MatchRoster.from_dict(plan["roster"] as Dictionary)
	assert_eq(plan_roster.get_active_player_ids(), [1, 2, 3] as Array[int], "plan roster active seats")
	assert_eq(plan_roster.get_slot_nation(1), first, "plan seat 1 nation")
	assert_eq(plan_roster.get_slot_nation(2), second, "plan seat 2 nation")
	assert_true(plan_roster.get_slot_nation(3) != &"", "random nation resolved")
	assert_true(plan_roster.validate().is_empty(), "plan roster validates")
	var plan_options: Dictionary = plan["options"] as Dictionary
	assert_false(bool(plan_options["auto_attack_enabled"]), "auto attack option")
	assert_false(bool(plan_options["territory_enabled"]), "territory option preserved")
	assert_eq(String(plan_options["starting_age_id"]), "age.castle", "age option")
	assert_almost_eq(float(plan_options["starting_resources_multiplier"]), 5.0, 0.0001, "resources option")
	assert_eq(String(plan["ai_profile_id"]), String(profile_ids[0]), "AI profile in plan")
	var plan_nations: Dictionary = plan["nations"] as Dictionary
	assert_eq(String(plan_nations[1]), String(first), "nations map seat 1")
	assert_eq(String(plan_nations[2]), String(second), "nations map seat 2")
	assert_true(String(plan_nations[3]).begins_with("nation."), "nations map seat 3 resolved")


func test_all_ai_spectator_mode_and_roster() -> void:
	var model := LocalLobbyModel.new()
	assert_true(model.set_map_size(&"four"), "four map")
	assert_true(model.set_player_count(4), "4 players")
	assert_true(model.set_team_mode(MatchRoster.TEAM_MODE_TWO), "2 teams")
	assert_true(model.set_slot_nation(1, NationRegistry.get_nation_ids()[0]), "seat 1 nation before spectate")
	var fog_before: bool = bool(model.options.get("fog_of_war_enabled", false))
	assert_true(model.set_all_ai_mode(true), "enter Watch AI vs AI")
	assert_true(model.is_spectator(), "spectator flag")
	assert_eq(model.roster.get_human_count(), 0, "no human seats")
	assert_eq(model.roster.get_ai_player_ids(), [1, 2, 3, 4] as Array[int], "all 4 seats AI including seat 1")
	assert_eq(model.roster.get_slot_kind(1), MatchRoster.KIND_AI, "seat 1 AI")
	assert_false(bool(model.options.get("fog_of_war_enabled", true)), "spectator fog forced off")
	assert_false(model.set_rule("fog_of_war_enabled", true), "fog rule locked in spectator")
	assert_true(model.roster.validate().is_empty(), "all-AI roster validates")
	assert_true(model.can_start(), "spectator match can start")
	assert_eq(model.roster.get_team_id(1), 1, "custom teams kept across spectate toggle")
	assert_eq(model.roster.get_team_id(2), 2, "seat 2 team kept")
	assert_eq(model.roster.get_slot_nation(1), NationRegistry.get_nation_ids()[0], "nation kept")
	var view: Dictionary = model.build_view()
	assert_true(bool(view["all_ai_mode"]), "view spectator flag")
	assert_eq(String(view["start_button_text"]), "Watch AI vs AI", "start button label")
	assert_true(String(view["mode_badge"]).contains("AI vs AI"), "mode badge")
	assert_true(bool(view["fog_locked"]), "fog locked in view")
	assert_true(String(view["roster_hint"]).to_lower().contains("spectator") or String(view["roster_hint"]).to_lower().contains("ai vs ai"), "spectator hint")
	var plan: Dictionary = model.build_match_plan()
	assert_true(bool(plan["spectator"]), "plan spectator flag")
	assert_false(bool((plan["options"] as Dictionary)["fog_of_war_enabled"]), "spectator plan fog off")
	var plan_roster: MatchRoster = MatchRoster.from_dict(plan["roster"] as Dictionary)
	assert_true(plan_roster.all_ai_mode, "serialized roster keeps all_ai_mode")
	assert_eq(plan_roster.get_ai_player_ids(), [1, 2, 3, 4] as Array[int], "serialized roster all AI")
	assert_true(plan_roster.validate().is_empty(), "serialized all-AI roster validates")
	assert_true(model.set_all_ai_mode(false), "return to human seat 1")
	assert_eq(model.roster.get_slot_kind(1), MatchRoster.KIND_HUMAN, "seat 1 human again")
	assert_eq(model.roster.get_human_player_ids(), [1] as Array[int], "only seat 1 human")
	assert_eq(bool(model.options.get("fog_of_war_enabled", false)), fog_before, "human fog restored")
	assert_true(model.can_start(), "human match can start again")
	# MatchRoster guards: online/normal rosters still reject an AI seat 1.
	var normal: MatchRoster = MatchRoster.create_default(2, &"duel", 0, MatchRoster.TEAM_MODE_FFA)
	assert_false(normal.set_player_kind(1, MatchRoster.KIND_AI), "normal roster rejects AI seat 1")
	assert_true(normal.validate().is_empty(), "normal roster still valid")
	var spectator: MatchRoster = MatchRoster.create_ai_spectator(3, &"four", 99, MatchRoster.TEAM_MODE_FFA)
	assert_true(spectator.all_ai_mode, "factory all_ai_mode")
	assert_eq(spectator.get_ai_player_ids(), [1, 2, 3] as Array[int], "factory AI ids")
	assert_true(spectator.validate().is_empty(), "factory roster validates")
	assert_false(MatchRoster.from_dict({"size_id": "duel", "slots": [{"kind": "ai"}, {"kind": "ai"}]}).validate().is_empty(), "all-AI dict without flag rejected")
	var restored: MatchRoster = MatchRoster.from_dict(spectator.to_dict())
	assert_true(restored.all_ai_mode, "to_dict/from_dict roundtrip flag")
	assert_eq(restored.get_ai_player_ids(), [1, 2, 3] as Array[int], "roundtrip AI ids")


func test_local_skirmish_state_handoff() -> void:
	assert_false(LocalSkirmishState.has_pending(), "empty initially")
	var model := LocalLobbyModel.new()
	model.set_map_size(&"four")
	model.set_player_count(3)
	var plan: Dictionary = model.build_match_plan()
	LocalSkirmishState.prepare(plan)
	assert_true(LocalSkirmishState.has_pending(), "pending after prepare")
	assert_eq(int(LocalSkirmishState.peek().get("player_count", 0)), 3, "peek returns plan")
	var consumed: Dictionary = LocalSkirmishState.consume()
	assert_eq(int(consumed.get("player_count", 0)), 3, "consume returns plan")
	assert_false(LocalSkirmishState.has_pending(), "consumed once")
	assert_true(LocalSkirmishState.consume().is_empty(), "second consume empty")
	LocalSkirmishState.prepare(plan)
	LocalSkirmishState.clear()
	assert_false(LocalSkirmishState.has_pending(), "clear drops pending")


func test_real_lobby_scene_controls() -> void:
	var scene: PackedScene = load(LOBBY_SCENE) as PackedScene
	assert_not_null(scene, "local lobby scene loads")
	var lobby: Control = scene.instantiate() as Control
	lobby.set("navigation_enabled", false)
	add_root_node(lobby)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var start_button: Button = lobby.call("get_widget", &"start_button") as Button
	assert_not_null(start_button, "start button exists")
	assert_eq(String(start_button.text), "Start Match", "start button default label")
	assert_true(not start_button.disabled, "start button enabled")
	var count_option: OptionButton = lobby.call("get_widget", &"player_count_option") as OptionButton
	assert_not_null(count_option, "player count option exists")
	assert_eq(count_option.item_count, 1, "duel offers only 2 players")
	assert_eq(int(count_option.get_item_metadata(0)), 2, "first option is 2")
	var size_four: Button = lobby.call("get_chip_button", &"map_size", &"four") as Button
	assert_not_null(size_four, "four map chip exists")
	size_four.pressed.emit()
	var view_after_size: Dictionary = lobby.call("get_view") as Dictionary
	assert_eq(String(view_after_size.get("size_id", "")), "four", "map size chip selects four")
	assert_eq(count_option.item_count, 3, "four map offers 2..4 players")
	count_option.select(2)
	count_option.item_selected.emit(2)
	var view_after_count: Dictionary = lobby.call("get_view") as Dictionary
	assert_eq(int(view_after_count.get("player_count", 0)), 4, "player count option selects 4")
	var slot4: Control = lobby.call("get_slot_widget", 4, &"panel") as Control
	assert_not_null(slot4, "slot 4 row exists")
	assert_true(slot4.visible, "slot 4 row visible for 4 players")
	var nation_option: OptionButton = lobby.call("get_slot_widget", 2, &"nation_option") as OptionButton
	assert_eq(nation_option.item_count, LobbyRosterModel.nation_options().size(), "slot nation options complete")
	nation_option.select(1)
	nation_option.item_selected.emit(1)
	var expected_nation: String = String(nation_option.get_item_metadata(1))
	var view_after_nation: Dictionary = lobby.call("get_view") as Dictionary
	assert_eq(String(view_after_nation.get("slots", [])[1].get("nation_id", "")), expected_nation, "slot nation selection stored")
	var team_two: Button = lobby.call("get_chip_button", &"team_mode", &"two_teams") as Button
	team_two.pressed.emit()
	assert_eq(String((lobby.call("get_view") as Dictionary).get("team_mode", "")), "two_teams", "team mode chip selects 2 teams")
	var team_button: Button = lobby.call("get_slot_widget", 2, &"team_button") as Button
	assert_true(team_button.visible and not team_button.disabled, "team cycle enabled in team mode")
	var before_team: int = int((lobby.call("get_view") as Dictionary).get("slots", [])[1].get("team_id", 0))
	team_button.pressed.emit()
	assert_true(int((lobby.call("get_view") as Dictionary).get("slots", [])[1].get("team_id", 0)) != before_team, "team button cycles seat team")
	var map_type_option: OptionButton = lobby.call("get_widget", &"map_type_option") as OptionButton
	assert_eq(map_type_option.item_count, MapTypeCatalog.get_ids().size(), "map type option lists registry")
	var rule_fog: Button = lobby.call("get_rule_button", "fog_of_war_enabled") as Button
	assert_not_null(rule_fog, "fog rule button exists")
	assert_false(rule_fog.disabled, "fog toggle enabled for human match")
	var watch_button: Button = lobby.call("get_widget", &"watch_ai_button") as Button
	assert_not_null(watch_button, "Watch AI vs AI button exists")
	watch_button.button_pressed = true
	assert_true(bool((lobby.call("get_view") as Dictionary).get("all_ai_mode", false)), "watch toggle switches all-AI mode")
	assert_eq(String(start_button.text), "Watch AI vs AI", "start button switches to Watch AI vs AI")
	assert_true(rule_fog.disabled, "fog rule locked in spectator mode")
	var local_summary: Label = lobby.call("get_widget", &"local_summary_label") as Label
	assert_true(local_summary.text.contains("Spectator"), "footer shows spectator")
	var slot1_kind: Button = lobby.call("get_slot_widget", 1, &"kind_button") as Button
	assert_true(slot1_kind.visible, "seat 1 kind toggle visible")
	assert_eq(String(slot1_kind.text), "Make Human", "seat 1 offers Make Human while spectating")
	slot1_kind.pressed.emit()
	assert_false(bool((lobby.call("get_view") as Dictionary).get("all_ai_mode", true)), "Make Human returns to single-player")
	# Watch again and start: hands off spectator plan and emits match_start_requested.
	watch_button.button_pressed = true
	var emitted: Array[Dictionary] = []
	lobby.connect("match_start_requested", func(plan: Dictionary) -> void: emitted.append(plan))
	assert_true(bool(lobby.call("press_start")), "press_start succeeds")
	assert_eq(emitted.size(), 1, "match_start_requested emitted once")
	assert_true(bool(emitted[0].get("spectator", false)), "emitted plan is spectator")
	assert_true(LocalSkirmishState.has_pending(), "plan prepared for match scene")
	assert_eq(int(LocalSkirmishState.peek().get("player_count", 0)), 4, "plan keeps 4 active seats")


func test_main_menu_routes_skirmish_to_local_lobby_and_cli_stays_direct() -> void:
	assert_true(ResourceLoader.exists(MainMenu.SCENE_LOCAL_LOBBY), "local lobby scene path exists")
	var scene: PackedScene = load(MAIN_MENU_SCENE) as PackedScene
	var menu: MainMenu = scene.instantiate() as MainMenu
	menu.set("navigation_enabled", false)
	add_root_node(menu)
	await get_scene_tree().process_frame
	var requested: Array[String] = []
	menu.navigation_requested.connect(func(path: String) -> void: requested.append(path))
	assert_true(menu.select_skirmish(), "select_skirmish accepted")
	assert_eq(requested.size(), 1, "navigation emitted")
	assert_eq(requested[0], MainMenu.SCENE_LOCAL_LOBBY, "Skirmish button routes to local lobby")
	# CLI --skirmish keeps direct launch and clears stale local lobby plan.
	var model := LocalLobbyModel.new()
	LocalSkirmishState.prepare(model.build_match_plan())
	assert_eq(String(MainMenu.parse_launch_args(PackedStringArray(["--skirmish"])).get("action", "")), "skirmish", "CLI skirmish parsed")
	assert_true(menu.apply_launch_args(PackedStringArray(["--skirmish"])), "CLI skirmish accepted")
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_false(LocalSkirmishState.has_pending(), "CLI launch clears pending local lobby plan")
	assert_true(requested.has(MainMenu.SCENE_SKIRMISH), "CLI --skirmish navigates directly to match scene")
