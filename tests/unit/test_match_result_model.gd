extends "res://tests/framework/test_case.gd"
## Unit tests for MatchResultModel: outcome resolution, reason aliases/texts,
## messages, winner/meta lines, stat table rows and unavailable placeholders.

func _stats_map(view: Dictionary) -> Dictionary:
	var rows: Array[Dictionary] = []
	for raw: Variant in view.get("stats", []) as Array:
		rows.append(raw as Dictionary)
	return MatchResultModel.stats_to_map(rows)


func test_reason_aliases_and_texts() -> void:
	assert_eq(MatchResultModel.canonical_reason(&"town_center_destroyed"), &"town_center")
	assert_eq(MatchResultModel.canonical_reason(&"conquest"), &"town_center")
	assert_eq(MatchResultModel.canonical_reason(&"score_target"), &"territory_score")
	assert_eq(MatchResultModel.canonical_reason(&"territory_score"), &"territory_score")
	assert_eq(MatchResultModel.canonical_reason(&"time_limit"), &"time_limit")
	assert_eq(MatchResultModel.canonical_reason(&"sudden_death"), &"sudden_death")
	assert_eq(MatchResultModel.canonical_reason(&"elimination"), &"elimination")
	assert_eq(MatchResultModel.canonical_reason(&"forfeit"), &"resign")
	assert_eq(MatchResultModel.canonical_reason(&"resign"), &"resign")
	assert_eq(MatchResultModel.canonical_reason(&"disconnect"), &"disconnect")
	assert_eq(MatchResultModel.canonical_reason(&"something_else"), &"default")
	assert_eq(MatchResultModel.reason_text(&"town_center_destroyed", &"victory"), "Enemy Town Center destroyed")
	assert_eq(MatchResultModel.reason_text(&"town_center_destroyed", &"defeat"), "Your Town Center was destroyed")
	assert_eq(MatchResultModel.reason_text(&"territory_score", &"victory"), "Territory score target reached")
	assert_eq(MatchResultModel.reason_text(&"time_limit", &"defeat"), "Time limit reached")
	assert_eq(MatchResultModel.reason_text(&"sudden_death", &"victory"), "Sudden death tiebreak")
	assert_eq(MatchResultModel.reason_text(&"elimination", &"victory"), "Enemy eliminated")
	assert_eq(MatchResultModel.reason_text(&"resign", &"defeat"), "You surrendered")
	assert_eq(MatchResultModel.reason_text(&"forfeit", &"victory"), "Opponent surrendered")
	assert_eq(MatchResultModel.reason_text(&"disconnect", &"victory"), "Opponent disconnected")
	assert_eq(MatchResultModel.reason_text(&"disconnect", &"defeat"), "You disconnected")
	assert_eq(MatchResultModel.reason_text(&"unknown_token", &"victory"), "Match complete")


func test_outcome_resolution_team_aware_and_draw() -> void:
	assert_eq(MatchResultModel.resolve_outcome(1, 1, 1, 1), &"victory", "local winner")
	assert_eq(MatchResultModel.resolve_outcome(2, 1, 2, 1), &"defeat", "enemy winner")
	assert_eq(MatchResultModel.resolve_outcome(0, 1, 0, 1), &"draw", "zero winner is draw")
	assert_eq(MatchResultModel.resolve_outcome(0, 1, 0, 0), &"draw", "zero team and winner is draw")
	assert_eq(MatchResultModel.resolve_outcome(3, 1, 1, 1), &"victory", "teammate winner is victory")
	assert_eq(MatchResultModel.resolve_outcome(4, 1, 2, 1), &"defeat", "other team winner is defeat")
	assert_eq(MatchResultModel.title_for(&"victory"), "VICTORY")
	assert_eq(MatchResultModel.title_for(&"defeat"), "DEFEAT")
	assert_eq(MatchResultModel.title_for(&"draw"), "DRAW")
	assert_eq(MatchResultModel.palette_outcome(&"victory"), &"win")
	assert_eq(MatchResultModel.palette_outcome(&"defeat"), &"loss")
	assert_eq(MatchResultModel.palette_outcome(&"draw"), &"draw")


func test_build_view_victory_with_stats_and_meta() -> void:
	var view: Dictionary = MatchResultModel.build_view({
		"winner_player_id": 1, "winner_team_id": 1, "reason": &"territory_score",
		"local_player_id": 1, "local_team": 1, "elapsed_seconds": 372.0,
		"team_scores": {1: 600.0, 2: 420.0},
		"sites": [{"owner_team": 1}, {"owner_team": 1}, {"owner_team": 2}],
		"map_name": "Test Valley", "seed": 77, "nation": "Aurelith", "hero": "Aurelia",
		"tracked_stats": {
			"units_trained": 12, "units_lost": 4, "buildings_built": 5,
			"buildings_lost": 1, "heroes_recalled": 2, "resources_gathered": null,
		},
	})
	assert_eq(view["title"], "VICTORY")
	assert_eq(view["outcome"], &"victory")
	assert_eq(view["palette_outcome"], &"win")
	assert_eq(view["reason_key"], &"territory_score")
	assert_eq(view["reason_text"], "Territory score target reached")
	assert_true(String(view["message"]).contains("score target on Test Valley"), "message mentions map/reason")
	assert_eq(view["winner_text"], "Winner: You (Team 1)")
	assert_eq(view["meta_text"], "Test Valley #77  ·  Aurelith  ·  Hero: Aurelia")
	assert_eq(view["prompt_text"], MatchResultModel.RESULT_PROMPT_TEXT)
	assert_eq(view["rematch_label"], "Rematch")
	assert_eq(view["menu_label"], "Return to Menu")
	var stats: Dictionary = _stats_map(view)
	assert_eq(stats["duration"], "06:12")
	assert_eq(stats["territory_score"], "You 600  ·  Enemy 420")
	assert_eq(stats["sites_held"], "2 / 3")
	assert_eq(stats["resources_gathered"], "—", "missing world gather totals render —")
	assert_eq(stats["units_trained"], "12")
	assert_eq(stats["units_lost"], "4")
	assert_eq(stats["buildings_built"], "5")
	assert_eq(stats["buildings_lost"], "1")
	assert_eq(stats["heroes_recalled"], "2")
	var rows: Array = view["stats"] as Array
	assert_eq(rows.size(), 9, "nine stat rows")
	assert_eq(rows[0]["label"], "Duration")
	assert_eq(rows[3]["available"], false, "unavailable resource row flagged")


func test_defeat_time_limit_resign_and_draw_views() -> void:
	var defeat: Dictionary = MatchResultModel.build_view({
		"winner_player_id": 2, "winner_team_id": 2, "reason": &"time_limit",
		"local_player_id": 1, "local_team": 1, "elapsed_seconds": 600.0,
		"team_scores": {1: 100.0, 2: 260.0}, "sites": [{"owner_team": 2}],
		"tracked_stats": {},
	})
	assert_eq(defeat["title"], "DEFEAT")
	assert_eq(defeat["outcome"], &"defeat")
	assert_eq(defeat["palette_outcome"], &"loss")
	assert_eq(defeat["reason_text"], "Time limit reached")
	assert_eq(defeat["message"], "Time ran out with the enemy ahead on territory score.")
	assert_eq(defeat["winner_text"], "Winner: Enemy (Team 2)")
	assert_eq(defeat["meta_text"], "Test Valley", "map fallback without seed/nation/hero")
	var defeat_stats: Dictionary = _stats_map(defeat)
	assert_eq(defeat_stats["duration"], "10:00")
	assert_eq(defeat_stats["sites_held"], "0 / 1")
	assert_eq(defeat_stats["units_trained"], "—", "missing tracked stat renders —")
	assert_eq(defeat_stats["heroes_recalled"], "—", "missing hero recall stat renders —")
	var resign_defeat: Dictionary = MatchResultModel.build_view({
		"winner_player_id": 2, "winner_team_id": 2, "reason": &"resign",
		"local_player_id": 1, "local_team": 1, "timed_stats": {},
	})
	assert_eq(resign_defeat["reason_text"], "You surrendered")
	assert_eq(resign_defeat["message"], "You surrendered the match.")
	var resign_win: Dictionary = MatchResultModel.build_view({
		"winner_player_id": 1, "winner_team_id": 1, "reason": &"forfeit",
		"local_player_id": 1, "local_team": 1,
	})
	assert_eq(resign_win["reason_text"], "Opponent surrendered")
	assert_true(String(resign_win["message"]).contains("surrendered"))
	var draw: Dictionary = MatchResultModel.build_view({
		"winner_player_id": 0, "winner_team_id": 0, "reason": &"sudden_death",
		"local_player_id": 1, "local_team": 1, "team_scores": {1: 25.0, 2: 25.0},
	})
	assert_eq(draw["title"], "DRAW")
	assert_eq(draw["outcome"], &"draw")
	assert_eq(draw["reason_text"], "Sudden death tiebreak")
	assert_eq(draw["message"], "Sudden death ended level.")
	assert_eq(draw["winner_text"], "Draw — no winner")


func test_resources_gathered_formatting_and_multi_team_scores() -> void:
	assert_eq(
		MatchResultModel.format_resources_gathered({"wood": 120, "stone": 30, "gold": 80, "food": 40}),
		"Wood 120  ·  Stone 30  ·  Gold 80  ·  Food 40"
	)
	assert_eq(MatchResultModel.format_resources_gathered({}), "—")
	assert_eq(MatchResultModel.format_resources_gathered(null), "—")
	var view: Dictionary = MatchResultModel.build_view({
		"winner_player_id": 2, "winner_team_id": 2, "reason": &"score_target",
		"local_player_id": 1, "local_team": 1, "elapsed_seconds": 200.0,
		"teams": [1, 2, 3], "team_scores": {1: 10.0, 2: 30.0, 3: 5.0},
		"tracked_stats": {"resources_gathered": {"wood": 5, "stone": 0, "gold": 3, "food": 2}},
	})
	assert_true(String(view["message"]).contains("enemy held the territory"), "multi-team defeat message")
	var stats: Dictionary = _stats_map(view)
	assert_eq(stats["territory_score"], "You 10  ·  Team 2 30  ·  Team 3 5")
	assert_eq(stats["resources_gathered"], "Wood 5  ·  Stone 0  ·  Gold 3  ·  Food 2")