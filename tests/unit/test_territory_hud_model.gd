extends "res://tests/framework/test_case.gd"
## Unit tests for TerritoryHudModel: world snapshot collection (duck-typed),
## clock/scores/site rows/rate formatting, sudden death and multi-team labels.

const CROSSROADS_PATH: String = "res://data/territory/crossroads.tres"
const RIVER_FORD_PATH: String = "res://data/territory/river_ford.tres"


class LegacyWorld extends RefCounted:
	func get_bounds() -> Rect2:
		return Rect2(-10, -10, 20, 20)


class TerritoryStubWorld extends RefCounted:
	var sudden: bool = false
	var sites: Array = []
	var elapsed: float = 125.0
	var remaining: float = 475.0
	var active: Array = [1, 2]
	var scores: Dictionary = {1: 120.4, 2: 45.0}

	func is_territory_enabled() -> bool:
		return true

	func get_territory_options() -> Dictionary:
		return {
			"territory_enabled": true,
			"match_time_limit_seconds": 600.0,
			"score_target": 300.0,
		}

	func get_match_elapsed_seconds() -> float:
		return elapsed

	func get_match_time_remaining() -> float:
		return remaining

	func is_sudden_death() -> bool:
		return sudden

	func get_active_player_ids() -> Array:
		return active

	func get_player_team(player_id: int) -> int:
		return player_id

	func get_match_result() -> Dictionary:
		return {"team_scores": scores}

	func get_team_score(team_id: int) -> float:
		return float(scores.get(team_id, 0.0))

	func get_capture_sites() -> Array:
		return sites


func _definition(path: String) -> CaptureSiteDefinition:
	return load(path) as CaptureSiteDefinition


func test_collect_snapshot_hides_when_disabled_or_missing_api() -> void:
	var legacy := LegacyWorld.new()
	var snapshot: Dictionary = TerritoryHudModel.collect_snapshot(legacy, 1)
	assert_false(bool(snapshot.get("enabled", true)), "legacy world reports territory disabled")
	var view: Dictionary = TerritoryHudModel.build_view(snapshot)
	assert_false(bool(view.get("visible", true)), "disabled snapshot yields hidden view")
	assert_eq(int(view.get("site_count", -1)), 0, "hidden view has no site rows")
	assert_eq(view.get("clock_primary_text", ""), "Elapsed 00:00", "hidden fallback is not a countdown")
	assert_eq(view.get("clock_secondary_text", ""), "No time limit")
	assert_eq(view.get("remaining_text", ""), "No time limit")
	assert_false(bool(TerritoryHudModel.build_view({}).get("visible", true)), "empty snapshot hidden")
	var null_snapshot: Dictionary = TerritoryHudModel.collect_snapshot(null, 1)
	assert_false(bool(null_snapshot.get("enabled", true)), "null world safe")


func test_collect_snapshot_and_view_clock_scores_sites() -> void:
	var world := TerritoryStubWorld.new()
	world.sites = [
		{
			"site_id": &"site.crossroads", "definition": _definition(CROSSROADS_PATH),
			"owner_team": 1, "capturing_team": 0, "progress": 0.0, "contested": false,
			"position": Vector3.ZERO,
		},
		{
			"site_id": &"site.river_ford", "definition": _definition(RIVER_FORD_PATH),
			"owner_team": 0, "capturing_team": 2, "progress": 0.42, "contested": true,
			"position": Vector3(2, 0, 3),
		},
		{
			"site_id": &"site.old_watch", "definition": null,
			"owner_team": 2, "capturing_team": 0, "progress": 0.0, "contested": false,
		},
	]
	var snapshot: Dictionary = TerritoryHudModel.collect_snapshot(world, 1)
	assert_true(bool(snapshot.get("enabled", false)), "enabled snapshot collected")
	assert_eq(int(snapshot.get("local_team", 0)), 1)
	assert_eq(snapshot.get("teams", []) as Array, [1, 2] as Array[int], "teams sorted")
	assert_almost_eq(float(snapshot.get("time_limit_seconds", -1.0)), 0.0, 0.0001, "limit ignored (unlimited)")
	assert_almost_eq(float(snapshot.get("time_remaining", -1.0)), 0.0, 0.0001, "remaining is unlimited sentinel")
	var view: Dictionary = TerritoryHudModel.build_view(snapshot)
	assert_true(bool(view["visible"]), "view visible")
	assert_eq(view["clock_primary_text"], "Elapsed 02:05", "elapsed time primary")
	assert_eq(view["clock_secondary_text"], "No time limit  ·  Last team standing wins", "no countdown; combat-only")
	assert_eq(view["elapsed_text"], "02:05")
	assert_eq(view["remaining_text"], "No time limit")
	assert_almost_eq(float(view["remaining_seconds"]), 0.0, 0.0001, "remaining sentinel")
	assert_false(bool(view["sudden_death"]), "not sudden death")
	assert_eq(view["score_target_text"], "", "no score target text (score never wins)")
	var rows: Array = view["score_rows"] as Array
	assert_eq(rows.size(), 2, "two team score rows")
	assert_eq(rows[0]["label"], "You", "local team labeled You")
	assert_eq(rows[0]["score_text"], "120", "floor score text")
	assert_true(bool(rows[0]["is_leader"]), "local team leads")
	assert_eq(rows[1]["label"], "Enemy")
	assert_eq(rows[1]["score_text"], "45")
	assert_false(bool(rows[1]["is_leader"]))
	var sites: Array = view["sites"] as Array
	assert_eq(sites.size(), 3, "three site rows")
	assert_eq(sites[0]["letter"], "A")
	assert_eq(sites[0]["display_name"], "Crossroads")
	assert_eq(sites[0]["owner_label"], "You")
	assert_eq(sites[0]["status_text"], "You holds")
	assert_true(String(sites[0]["rate_text"]).contains("+1.5/s"), "score rate shown")
	assert_true(String(sites[0]["rate_text"]).contains("+15 gold / 10s"), "income trickle shown")
	assert_eq(sites[1]["letter"], "B")
	assert_true(bool(sites[1]["contested"]), "contested flag carried")
	assert_eq(int(sites[1]["progress_percent"]), 42)
	assert_eq(sites[1]["status_text"], "Contested  ·  42%", "contested progress status")
	assert_eq(sites[1]["owner_label"], "Neutral")
	assert_eq(sites[2]["letter"], "C")
	assert_eq(sites[2]["display_name"], "Old Watch", "fallback name humanized from site id")
	assert_eq(sites[2]["owner_label"], "Enemy")
	assert_eq(sites[2]["status_text"], "Enemy holds")
	assert_eq(int(view["local_sites"]), 1)
	assert_eq(int(view["enemy_sites"]), 1)
	var texts: Array = view["row_texts"] as Array
	assert_true(String(texts[0]).begins_with("A  Crossroads — You holds"), "row text format (%s)" % texts[0])


func test_no_sudden_death_and_multi_team_labels_and_helpers() -> void:
	var view: Dictionary = TerritoryHudModel.build_view({
		"enabled": true, "elapsed_seconds": 600.0, "time_remaining": 0.0,
		"sudden_death": true, "local_team": 1, "teams": [1, 2, 3],
		"team_scores": {1: 10.0, 2: 10.0, 3: 4.0}, "sites": [],
		"score_target": 0.0,
	})
	assert_eq(view["clock_primary_text"], "Elapsed 10:00", "elapsed clock always shown")
	assert_eq(view["clock_secondary_text"], "No time limit  ·  Last team standing wins")
	assert_false(bool(view["sudden_death"]), "territory HUD never shows sudden death")
	assert_eq(view["score_target_text"], "", "no score target")
	var rows: Array = view["score_rows"] as Array
	assert_eq(rows[0]["label"], "You")
	assert_eq(rows[1]["label"], "Team 2", "multi-team opponent label")
	assert_eq(rows[2]["label"], "Team 3")
	assert_false(bool(rows[0]["is_leader"]), "tied top score yields no sole leader")
	assert_false(bool(rows[1]["is_leader"]), "tied top score yields no sole leader")
	assert_eq(TerritoryHudModel.format_clock(0.0), "00:00")
	assert_eq(TerritoryHudModel.format_clock(125.9), "02:05")
	assert_eq(TerritoryHudModel.format_clock(3661.0), "61:01", "long clocks support >59 minutes")
	assert_eq(TerritoryHudModel.letter_for_index(0), "A")
	assert_eq(TerritoryHudModel.letter_for_index(2), "C")
	assert_eq(TerritoryHudModel.letter_for_index(-1), "?")
	assert_eq(TerritoryHudModel.format_score_rate(0.0), "")
	assert_eq(TerritoryHudModel.format_income({"wood": 20, "gold": 0, "food": 10}, 10.0),
		"+20 wood / 10s  ·  +10 food / 10s")
	assert_eq(TerritoryHudModel.format_rate(2.0, {}, 10.0), "+2/s")
	assert_eq(TerritoryHudModel.format_number(1.5), "1.5")
	assert_eq(TerritoryHudModel.format_number(10.0), "10")
	var clamped: Dictionary = TerritoryHudModel.snapshot_site({
		"site_id": &"site.x", "owner_team": 0, "capturing_team": 0,
		"progress": 2.5, "contested": false,
	})
	assert_almost_eq(float(clamped["progress"]), 1.0, 0.0001, "progress clamped to 1")
	assert_eq(clamped["display_name"], "X", "humanized fallback name")