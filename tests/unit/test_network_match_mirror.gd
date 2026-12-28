extends "res://tests/framework/test_case.gd"
## Unit tests for the network match presentation layer pure helpers:
## mirror/interpolation, intent mapping vs. the shared wire codec, HUD view
## model formatting and deterministic map settings.

const RES := "res://scripts/presentation/match/"


func _room_state(seed_value: int = 4242) -> Dictionary:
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
		"room_id": "room-1", "name": "Skirmish Arena", "state": &"in_match",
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


func _entity(id: int, kind: StringName, owner: int, def_id: StringName, pos: Vector3, extra: Dictionary = {}) -> Dictionary:
	var entry: Dictionary = {
		"id": id, "kind": kind, "owner": owner, "def_id": def_id,
		"x": pos.x, "y": pos.y, "z": pos.z,
		"health": 100.0, "max_health": 100.0, "state": &"idle", "construction": 1.0,
	}
	for key: Variant in extra.keys():
		entry[key] = extra[key]
	return entry


func _snapshot(seq: int, elapsed: float, entities: Array, players: Dictionary = {}, resources: Array = [], sites: Array = []) -> Dictionary:
	if players.is_empty():
		players = {
			1: {"wood": 200, "stone": 100, "gold": 50, "food": 100, "age": &"age.outpost", "score": 0, "eliminated": false},
			2: {"wood": 150, "stone": 80, "gold": 40, "food": 90, "age": &"age.outpost", "score": 12, "eliminated": false},
			3: {"wood": 150, "stone": 80, "gold": 40, "food": 90, "age": &"age.outpost", "score": 12, "eliminated": false},
		}
	return {
		"kind": "skirmish", "seq": seq, "tick": seq * 2, "elapsed": elapsed,
		"players": players, "entities": entities, "resources": resources, "sites": sites,
		"winner_player_id": 0, "winner_team_id": 0, "you_slot": 1,
	}


func _configured_mirror(local_slot: int = 1) -> NetworkMatchMirror:
	var mirror := NetworkMatchMirror.new()
	mirror.configure(_room_state(), local_slot, local_slot)
	return mirror


func test_mirror_applies_snapshot_and_tracks_state() -> void:
	var mirror: NetworkMatchMirror = _configured_mirror(1)
	assert_eq(mirror.get_local_slot(), 1)
	assert_false(mirror.has_snapshot())
	var entities: Array = [
		_entity(10, &"building", 1, &"building.town_center", Vector3(1, 0, 1)),
		_entity(11, &"unit", 1, &"unit.worker", Vector3(2, 0, 1), {"state": &"gather"}),
		_entity(12, &"unit", 2, &"unit.worker", Vector3(30, 0, 30)),
		_entity(13, &"unit", 3, &"unit.militia", Vector3(28, 0, 28)),
	]
	var resources: Array = [
		{"id": 100, "kind": &"tree", "x": 3.0, "y": 0.0, "z": 2.0, "remaining": 40, "owner": 0, "carried": false},
		{"id": 101, "kind": &"sheep", "x": 4.0, "y": 0.0, "z": 2.0, "remaining": 1, "owner": 1, "carried": false},
	]
	var sites: Array = [
		{"site_id": "site_center", "x": 0.0, "z": 0.0, "owner_team": 0, "capturing_team": 1, "progress": 0.4, "contested": false},
	]
	var removed: Array[int] = mirror.apply_snapshot(_snapshot(1, 1.0, entities, {}, resources, sites))
	assert_true(removed.is_empty())
	assert_true(mirror.has_snapshot())
	assert_eq(mirror.get_seq(), 1)
	assert_almost_eq(mirror.get_elapsed(), 1.0)
	assert_eq(mirror.get_entity_count(), 4)
	assert_eq(mirror.get_player_state(2).get("wood", 0), 150)
	assert_eq(mirror.get_resource_count(), 2)
	assert_eq(mirror.get_site_count(), 1)
	assert_eq(mirror.get_sites()[0]["site_id"], "site_center")
	assert_eq(mirror.count_entities(1, &"unit"), 1)
	assert_eq(mirror.estimate_population(1), 1)
	# Team helpers: slot 1 is team 1; slot 2 and AI slot 3 are allied team 2.
	assert_eq(mirror.get_team_for_player(1), 1)
	assert_eq(mirror.get_local_team(), 1)
	assert_eq(mirror.get_team_for_player(3), 2)
	assert_true(mirror.is_own_owner(1))
	assert_false(mirror.is_allied_owner(2))
	assert_true(mirror.is_enemy_owner(2))
	assert_eq(mirror.get_team_score(2), 12)
	var mirror_beta: NetworkMatchMirror = _configured_mirror(2)
	mirror_beta.apply_snapshot(_snapshot(1, 1.0, entities, {}, resources, sites))
	assert_true(mirror_beta.is_allied_owner(3), "AI seat 3 is allied with beta")
	assert_true(mirror_beta.is_enemy_owner(1))
	# Delta-style next snapshot drops entity 12 (fog / death) and keeps 13 removed too.
	var removed2: Array[int] = mirror.apply_snapshot(_snapshot(2, 1.1, [entities[0], entities[1]]))
	removed2.sort()
	assert_eq(removed2, [12, 13] as Array[int])
	assert_eq(mirror.get_entity_count(), 2)
	assert_false(mirror.has_entity(12))
	assert_true(mirror.get_entity(12).is_empty())
	# Stale seq / wrong kind are ignored without touching state.
	assert_true(mirror.apply_snapshot(_snapshot(2, 1.2, [])).is_empty())
	assert_eq(mirror.get_seq(), 2)
	assert_eq(mirror.get_entity_count(), 2)
	assert_true(mirror.apply_snapshot({"kind": "duel", "seq": 9}).is_empty())
	assert_eq(mirror.get_seq(), 2)
	mirror.reset()
	assert_false(mirror.has_snapshot())
	assert_eq(mirror.get_entity_count(), 0)


func test_interpolation_is_deterministic_clamped_and_snaps() -> void:
	var mirror: NetworkMatchMirror = _configured_mirror(1)
	mirror.apply_snapshot(_snapshot(1, 1.0, [_entity(10, &"unit", 1, &"unit.worker", Vector3(0, 0, 0))]))
	mirror.apply_snapshot(_snapshot(2, 1.1, [_entity(10, &"unit", 1, &"unit.worker", Vector3(1.0, 0, 0))]))
	# Same quantized elapsed replaces the newest sample without collapsing history.
	mirror.apply_snapshot(_snapshot(3, 1.1, [_entity(10, &"unit", 1, &"unit.worker", Vector3(1.2, 0, 0))]))
	mirror.apply_snapshot(_snapshot(4, 1.2, [_entity(10, &"unit", 1, &"unit.worker", Vector3(2.4, 0, 0))]))
	# Buffer holds the last two elapsed samples: (1.1 -> 1.2) and (1.2 -> 2.4).
	assert_almost_eq(mirror.sample_position_at(10, 1.0).x, 1.2, 0.001, "clamped to oldest sample")
	assert_almost_eq(mirror.sample_position_at(10, 1.15).x, 1.8, 0.001)
	assert_almost_eq(mirror.sample_position_at(10, 1.2).x, 2.4, 0.001)
	# Clamped at both ends (no extrapolation beyond the newest sample).
	assert_almost_eq(mirror.sample_position_at(10, 0.2).x, 1.2, 0.001)
	assert_almost_eq(mirror.sample_position_at(10, 9.0).x, 2.4, 0.001)
	# Render clock starts at elapsed - INTERP_DELAY and only advances via
	# advance_clock (clamped to the latest snapshot elapsed).
	assert_almost_eq(mirror.get_render_time(), 0.9, 0.001)
	mirror.advance_clock(0.05)
	assert_almost_eq(mirror.get_render_time(), 0.95, 0.001)
	mirror.advance_clock(0.25)
	assert_almost_eq(mirror.get_render_time(), 1.2, 0.001, "clock never runs past server elapsed")
	mirror.advance_clock(0.2)
	assert_almost_eq(mirror.get_render_time(), 1.2, 0.001)
	mirror.apply_snapshot(_snapshot(5, 1.3, [_entity(10, &"unit", 1, &"unit.worker", Vector3(3.6, 0, 0))]))
	assert_almost_eq(mirror.sample_position(10).x, 2.4, 0.001)
	mirror.advance_clock(0.05)
	assert_almost_eq(mirror.get_render_time(), 1.25, 0.001)
	assert_almost_eq(mirror.sample_position(10).x, 3.0, 0.001)
	var first: Vector3 = mirror.sample_position(10)
	mirror.advance_clock(0.0)
	assert_eq(mirror.sample_position(10), first, "sampling is deterministic for a fixed clock")
	# Teleport jump (> SNAP_DISTANCE) collapses the buffer: immediate snap.
	mirror.apply_snapshot(_snapshot(6, 1.4, [_entity(10, &"unit", 1, &"unit.worker", Vector3(24.0, 0, 0))]))
	assert_almost_eq(mirror.sample_position(10).x, 24.0, 0.001)
	assert_almost_eq(mirror.sample_position_at(10, 1.35).x, 24.0, 0.001)
	# Unknown entity id samples to zero.
	assert_eq(mirror.sample_position(999), Vector3.ZERO)
	# A long frame delta is clamped to MAX_CLOCK_STEP (deterministic catch-up).
	mirror.apply_snapshot(_snapshot(7, 1.5, [_entity(10, &"unit", 1, &"unit.worker", Vector3(25.0, 0, 0))]))
	var clock_before: float = mirror.get_render_time()
	mirror.advance_clock(3.0)
	assert_almost_eq(mirror.get_render_time(), minf(clock_before + NetworkMatchMirror.MAX_CLOCK_STEP, 1.5), 0.0001)
	# A clock far behind elapsed (stall) resyncs toward elapsed - INTERP_DELAY.
	mirror.apply_snapshot(_snapshot(8, 5.0, [_entity(10, &"unit", 1, &"unit.worker", Vector3(26.0, 0, 0))]))
	assert_almost_eq(mirror.get_render_time(), 4.9, 0.0001)


func test_gap_resume_snapshot_snaps_and_reports_removed() -> void:
	var mirror: NetworkMatchMirror = _configured_mirror(1)
	mirror.apply_snapshot(_snapshot(1, 2.0, [
		_entity(10, &"unit", 1, &"unit.worker", Vector3(0, 0, 0)),
		_entity(11, &"unit", 1, &"unit.militia", Vector3(2, 0, 0)),
	]))
	mirror.apply_snapshot(_snapshot(2, 2.1, [
		_entity(10, &"unit", 1, &"unit.worker", Vector3(0.5, 0, 0)),
		_entity(11, &"unit", 1, &"unit.militia", Vector3(2.5, 0, 0)),
	]))
	var snaps_before: int = mirror.get_snap_count()
	# Resume / keyframe jump (seq gap > 2): clock snaps to elapsed and all
	# entities snap to their newest positions; missing entity is reported.
	var removed: Array[int] = mirror.apply_snapshot(_snapshot(9, 3.0, [
		_entity(10, &"unit", 1, &"unit.worker", Vector3(1.0, 0, 0)),
	]))
	assert_eq(removed, [11] as Array[int])
	assert_eq(mirror.get_snap_count(), snaps_before + 1)
	assert_almost_eq(mirror.get_render_time(), 2.9, 0.001)
	assert_almost_eq(mirror.sample_position(10).x, 1.0, 0.001, "gap frame snaps instead of interpolating")
	# Elapsed going backwards (new match / resume) also snaps.
	mirror.apply_snapshot(_snapshot(10, 0.5, [_entity(10, &"unit", 1, &"unit.worker", Vector3(7.0, 0, 0))]))
	assert_almost_eq(mirror.sample_position(10).x, 7.0, 0.001)


func test_intent_builders_cover_all_actions_and_match_codec() -> void:
	var intents: Dictionary = {
		&"move": NetworkMatchIntents.build_move([1, 2], Vector3(1, 0, 2)),
		&"stop": NetworkMatchIntents.build_stop([1]),
		&"attack": NetworkMatchIntents.build_attack([1], 9),
		&"gather": NetworkMatchIntents.build_gather([1], 50),
		&"build": NetworkMatchIntents.build_build([1], &"building.barracks", Vector3(3, 0, 4)),
		&"build_wall_line": NetworkMatchIntents.build_wall_line([1], &"building.wooden_wall", [Vector3(1, 0, 1), Vector3(2, 0, 2)]),
		&"train": NetworkMatchIntents.build_train(20, &"unit.worker"),
		&"research": NetworkMatchIntents.build_research(&"tech.farming"),
		&"advance_age": NetworkMatchIntents.build_advance_age(),
		&"upgrade_building": NetworkMatchIntents.build_upgrade_building(20, &"building.guard_tower"),
		&"specialize_worker": NetworkMatchIntents.build_specialize_worker(5, &"worker.farmer"),
		&"drill_worker": NetworkMatchIntents.build_drill_worker(5, 20, &"unit.swordsman"),
		&"set_rally": NetworkMatchIntents.build_set_rally([20], Vector3(4, 0, 4)),
		&"clear_rally": NetworkMatchIntents.build_clear_rally([20]),
		&"assign_build": NetworkMatchIntents.build_assign_build([5], 21),
		&"work_field": NetworkMatchIntents.build_work_field([5], 22),
		&"move_livestock": NetworkMatchIntents.build_move_livestock([60], Vector3(5, 0, 5)),
		&"stop_livestock": NetworkMatchIntents.build_stop_livestock([60]),
		&"carry_sheep": NetworkMatchIntents.build_carry_sheep([5], 60),
		&"embark": NetworkMatchIntents.build_embark(30, 5),
		&"land": NetworkMatchIntents.build_land(30, Vector3(6, 0, 6)),
		&"convert": NetworkMatchIntents.build_convert(7, 40),
		&"hero_move": NetworkMatchIntents.build_hero_move(8, Vector3(1, 0, 0), 0.05, true),
		&"hero_attack": NetworkMatchIntents.build_hero_attack(8, 40),
		&"hero_ranged_attack": NetworkMatchIntents.build_hero_ranged_attack(8, Vector3(0, 0, 1), 12.0),
		&"hero_skill": NetworkMatchIntents.build_hero_skill(&"ability.rally_cry", Vector3(1, 0, 1)),
		&"recall_hero": NetworkMatchIntents.build_recall_hero(),
		&"hero_toggle_mount": NetworkMatchIntents.build_hero_toggle_mount(8),
	}
	var codec_actions: Array = SkirmishCommandCodec.action_names()
	assert_eq(codec_actions.size(), 28, "wire allowlist keeps 28 actions")
	assert_eq(intents.size(), codec_actions.size(), "every allowlisted action has an intent builder")
	for action: Variant in codec_actions:
		var intent: Dictionary = intents.get(action as StringName, {}) as Dictionary
		assert_false(intent.is_empty(), "missing builder for %s" % String(action))
		if intent.is_empty():
			continue
		var request: Dictionary = NetworkMatchIntents.to_request(intent, 7)
		assert_false(request.is_empty(), "builder for %s must satisfy the codec" % String(action))
		assert_eq(request.get("action", &""), action as StringName)
		assert_eq(int(request.get("request_id", 0)), 7)
		# The request re-sanitizes to itself through the shared codec.
		assert_eq(SkirmishCommandCodec.sanitize(request), request)
	# Local schema rejections consume nothing and return {}.
	assert_true(NetworkMatchIntents.to_request(NetworkMatchIntents.build_move([], Vector3.ZERO), 8).is_empty())
	assert_true(NetworkMatchIntents.to_request(NetworkMatchIntents.build_move([1], Vector3.ZERO), 0).is_empty())
	assert_true(NetworkMatchIntents.to_request({"action": &"teleport", "params": {}}, 9).is_empty())
	assert_true(NetworkMatchIntents.to_request(NetworkMatchIntents.build_stop([1]), -3).is_empty())
	# build_wall_line limit: 25 positions is rejected by the codec.
	var too_many: Array = []
	for _i: int in range(25):
		too_many.append(Vector3(1, 0, 1))
	assert_true(NetworkMatchIntents.to_request(NetworkMatchIntents.build_wall_line([1], &"building.wooden_wall", too_many), 10).is_empty())


func _context_mirror() -> NetworkMatchMirror:
	var mirror: NetworkMatchMirror = _configured_mirror(1)
	var entities: Array = [
		_entity(10, &"unit", 1, &"unit.worker", Vector3(2, 0, 2)),
		_entity(11, &"unit", 1, &"unit.militia", Vector3(3, 0, 2)),
		_entity(12, &"unit", 1, &"hero.aurelith_dawnmarshal", Vector3(4, 0, 2)),
		_entity(13, &"building", 1, &"building.town_center", Vector3(0, 0, 0)),
		_entity(14, &"building", 1, &"building.barracks", Vector3(6, 0, 2)),
		_entity(15, &"building", 1, &"building.barracks", Vector3(8, 0, 2), {"construction": 0.4, "state": &"construction"}),
		_entity(16, &"unit", 1, &"unit.priest", Vector3(5, 0, 2)),
		_entity(17, &"unit", 2, &"unit.worker", Vector3(30, 0, 30)),
		_entity(18, &"building", 2, &"building.barracks", Vector3(31, 0, 30)),
		_entity(22, &"building", 1, &"building.watchtower", Vector3(7, 0, 2)),
	]
	var resources: Array = [
		{"id": 20, "kind": &"tree", "x": 3.0, "y": 0.0, "z": 2.0, "remaining": 40, "owner": 0, "carried": false},
		{"id": 21, "kind": &"sheep", "x": 4.0, "y": 0.0, "z": 2.0, "remaining": 1, "owner": 1, "carried": false},
	]
	var sites: Array = [
		{"site_id": "site_center", "x": 0.0, "z": 0.0, "owner_team": 0, "capturing_team": 1, "progress": 0.4, "contested": false},
	]
	mirror.apply_snapshot(_snapshot(1, 1.0, entities, {}, resources, sites))
	return mirror


func test_right_click_context_mapping() -> void:
	var mirror: NetworkMatchMirror = _context_mirror()
	var enemy_unit: Dictionary = NetworkMatchIntents.describe_entity_target(mirror, 17)
	assert_true(bool(enemy_unit["is_enemy"]))
	assert_true(bool(enemy_unit["is_worker"]))
	var tree: Dictionary = NetworkMatchIntents.describe_resource_target(mirror, 20)
	assert_eq(tree.get("type"), NetworkMatchIntents.TARGET_RESOURCE)
	var sheep: Dictionary = NetworkMatchIntents.describe_resource_target(mirror, 21)
	var ground: Dictionary = NetworkMatchIntents.describe_ground_target(Vector3(9, 0, 9))
	# Units -> attack enemy unit; workers alone still attack.
	var attack: Dictionary = NetworkMatchIntents.context_right_click(mirror, [10, 11], [], enemy_unit)
	assert_eq(attack.get("action"), &"attack")
	assert_eq((attack.get("params", {}) as Dictionary).get("target_entity_id"), 17)
	assert_eq((attack.get("params", {}) as Dictionary).get("unit_ids"), [10, 11] as Array[int])
	assert_false(NetworkMatchIntents.to_request(attack, 1).is_empty())
	# Priest vs enemy unit -> convert.
	var convert: Dictionary = NetworkMatchIntents.context_right_click(mirror, [16], [], enemy_unit)
	assert_eq(convert.get("action"), &"convert")
	assert_eq((convert.get("params", {}) as Dictionary).get("priest_entity_id"), 16)
	assert_false(NetworkMatchIntents.to_request(convert, 2).is_empty())
	# Workers -> gather tree / carry sheep.
	var gather: Dictionary = NetworkMatchIntents.context_right_click(mirror, [10], [], tree)
	assert_eq(gather.get("action"), &"gather")
	assert_eq((gather.get("params", {}) as Dictionary).get("node_entity_id"), 20)
	assert_false(NetworkMatchIntents.to_request(gather, 3).is_empty())
	var carry: Dictionary = NetworkMatchIntents.context_right_click(mirror, [10], [], sheep)
	assert_eq(carry.get("action"), &"carry_sheep")
	assert_eq((carry.get("params", {}) as Dictionary).get("sheep_entity_id"), 21)
	# Ground: units move, buildings set rally, selected livestock move.
	var move: Dictionary = NetworkMatchIntents.context_right_click(mirror, [10, 11], [], ground)
	assert_eq(move.get("action"), &"move")
	assert_eq((move.get("params", {}) as Dictionary).get("destination"), Vector3(9, 0, 9))
	var rally: Dictionary = NetworkMatchIntents.context_right_click(mirror, [13, 14], [], ground)
	assert_eq(rally.get("action"), &"set_rally")
	assert_eq((rally.get("params", {}) as Dictionary).get("building_ids"), [13, 14] as Array[int])
	var livestock: Dictionary = NetworkMatchIntents.context_right_click(mirror, [], [21], ground)
	assert_eq(livestock.get("action"), &"move_livestock")
	assert_eq((livestock.get("params", {}) as Dictionary).get("sheep_ids"), [21] as Array[int])
	# Own building under construction / field with workers -> assign_build / work_field.
	var own_construction: Dictionary = NetworkMatchIntents.describe_entity_target(mirror, 15)
	assert_true(bool(own_construction["under_construction"]))
	var assign: Dictionary = NetworkMatchIntents.context_right_click(mirror, [10], [], own_construction)
	assert_eq(assign.get("action"), &"assign_build")
	assert_eq((assign.get("params", {}) as Dictionary).get("building_entity_id"), 15)
	var field_entities: Array = [_entity(19, &"building", 1, &"building.field", Vector3(10, 0, 2))]
	mirror.apply_snapshot(_snapshot(2, 1.1, mirror.get_entities() + field_entities))
	var own_field: Dictionary = NetworkMatchIntents.describe_entity_target(mirror, 19)
	assert_true(bool(own_field["is_field"]))
	var work_field: Dictionary = NetworkMatchIntents.context_right_click(mirror, [10], [], own_field)
	assert_eq(work_field.get("action"), &"work_field")
	# Buildings-only selection on an enemy target or resource has no order.
	var none_attack: Dictionary = NetworkMatchIntents.context_right_click(mirror, [13], [], enemy_unit)
	assert_true(none_attack.is_empty())
	var none_gather: Dictionary = NetworkMatchIntents.context_right_click(mirror, [13], [], tree)
	assert_true(none_gather.is_empty())
	# Enemy selection is never treated as own units.
	var enemy_selected: Dictionary = NetworkMatchIntents.context_right_click(mirror, [17], [], ground)
	assert_true(enemy_selected.is_empty())


func test_view_model_formatting_rows_and_options() -> void:
	var mirror: NetworkMatchMirror = _context_mirror()
	assert_eq(NetworkMatchViewModel.format_clock(0.0), "00:00")
	assert_eq(NetworkMatchViewModel.format_clock(125.4), "02:05")
	assert_eq(NetworkMatchViewModel.team_label(1), "Team A")
	assert_eq(NetworkMatchViewModel.team_label(2), "Team B")
	assert_eq(NetworkMatchViewModel.team_color(1), LobbyRosterModel.team_color(1))
	assert_eq(NetworkMatchViewModel.age_display_name(&"age.outpost"), "Outpost Age")
	assert_eq(NetworkMatchViewModel.task_label(&"gather"), "Gathering")
	var top: Dictionary = NetworkMatchViewModel.build_top_bar(mirror)
	assert_eq(int(top["wood"]), 200)
	assert_eq(int(top["gold"]), 50)
	assert_eq(String(top["age_text"]), "Outpost Age")
	assert_eq(String(top["clock_text"]), "00:01")
	assert_true(bool(top["territory_enabled"]))
	assert_eq(String(top["territory_text"]), "Team A 0 / 600")
	assert_eq(String(top["pop_text"]), "Units 4")
	var roster_rows: Array[Dictionary] = NetworkMatchViewModel.build_roster_rows(mirror, _room_state())
	assert_eq(roster_rows.size(), 3, "closed seat 4 stays absent")
	assert_eq(String(roster_rows[0]["name"]), "Alpha")
	assert_true(bool(roster_rows[0]["is_local"]))
	assert_true(bool(roster_rows[1]["is_ai"]) == false, "beta is a human seat")
	assert_eq(int(roster_rows[1]["team_id"]), 2)
	assert_true(String(roster_rows[1]["nation_name"]).begins_with("Ironvale"))
	assert_eq(String(roster_rows[2]["name"]), "AI 3")
	assert_true(bool(roster_rows[2]["is_ai"]))
	assert_true((mirror.get_entities() as Array).size() >= 10)
	var site_rows: Array[Dictionary] = NetworkMatchViewModel.build_site_rows(mirror)
	assert_eq(site_rows.size(), 1)
	assert_eq(String(site_rows[0]["status_text"]), "Team A capturing 40%")
	# Selection summaries.
	var worker_summary: Dictionary = NetworkMatchViewModel.build_selection_summary(mirror, [10])
	assert_eq(String(worker_summary["title"]), "Worker")
	assert_true(bool(worker_summary["is_worker"]))
	assert_true(not bool(worker_summary["empty"]))
	var tc_summary: Dictionary = NetworkMatchViewModel.build_selection_summary(mirror, [13])
	assert_eq(String(tc_summary["title"]), "Town Center")
	assert_true(bool(tc_summary["is_own"]))
	var construction_summary: Dictionary = NetworkMatchViewModel.build_selection_summary(mirror, [15])
	assert_eq(String(construction_summary["state_text"]), "Under construction 40%")
	var multi_summary: Dictionary = NetworkMatchViewModel.build_selection_summary(mirror, [10, 11])
	assert_eq(String(multi_summary["title"]), "2 selected")
	assert_eq(int(multi_summary["own_units"]), 2)
	var livestock_summary: Dictionary = NetworkMatchViewModel.build_selection_summary(mirror, [], [21])
	assert_eq(String(livestock_summary["title"]), "Sheep")
	var empty_summary: Dictionary = NetworkMatchViewModel.build_selection_summary(mirror, [], [])
	assert_true(bool(empty_summary["empty"]))
	# Command options.
	var tc_train: Array[Dictionary] = NetworkMatchViewModel.train_options(mirror, 13)
	assert_true(not tc_train.is_empty(), "town center trains workers")
	assert_eq(tc_train[0]["id"], &"unit.worker")
	var aurelith: NationDefinition = NationRegistry.get_nation_definition(&"nation.aurelith")
	assert_eq(tc_train[0]["cost"], aurelith.get_worker_cost(), "worker cost comes from the player's nation")
	assert_true(String(tc_train[0]["cost_text"]).contains("wood"))
	var enemy_train: Array[Dictionary] = NetworkMatchViewModel.train_options(mirror, 18)
	assert_true(enemy_train.is_empty(), "enemy buildings expose no train options")
	var builds: Array[Dictionary] = NetworkMatchViewModel.build_options()
	assert_greater(float(builds.size()), 5.0)
	for option: Dictionary in builds:
		assert_true(option["id"] != &"building.town_center", "town center is not directly buildable")
	var research: Array[Dictionary] = NetworkMatchViewModel.research_options(mirror, [14])
	assert_true(not research.is_empty(), "barracks exposes required-building technologies")
	for option: Dictionary in research:
		var tech: TechnologyDefinition = SkirmishContentRegistry.get_technology_definition(option["id"] as StringName)
		assert_eq(tech.required_building, &"building.barracks")
	assert_true(NetworkMatchViewModel.research_options(mirror, [13]).is_empty())
	var upgrades: Array[Dictionary] = NetworkMatchViewModel.upgrade_options(mirror, 22)
	assert_true(not upgrades.is_empty(), "watchtower has an upgrade target")
	assert_eq(upgrades[0]["id"], &"building.guard_tower")
	assert_true(NetworkMatchViewModel.upgrade_options(mirror, 18).is_empty(), "enemy buildings expose no upgrade")
	var age_option: Dictionary = NetworkMatchViewModel.age_advance_option(mirror)
	assert_false(age_option.is_empty())
	assert_eq(age_option.get("id"), &"age.feudal")
	var hero_skills: Array[Dictionary] = NetworkMatchViewModel.hero_skill_options(mirror, 12)
	assert_true(not hero_skills.is_empty(), "aurelith hero exposes active skills")
	var active_count: int = 0
	for option: Dictionary in hero_skills:
		assert_false(NetworkMatchIntents.to_request(NetworkMatchIntents.build_hero_skill(option["id"] as StringName), 5).is_empty())
		active_count += 1
	assert_greater(float(active_count), 0.0)
	assert_true(NetworkMatchViewModel.specialization_options().size() >= 3)
	# Result summary: local slot 1 wins on team 1; beta (team 2) sees DEFEAT.
	var final_snapshot: Dictionary = _snapshot(20, 300.0, [])
	var win: Dictionary = NetworkMatchViewModel.build_result_summary(mirror, 1, 1, final_snapshot)
	assert_eq(String(win["title"]), "VICTORY")
	assert_eq(String(win["elapsed_text"]), "05:00")
	assert_true((win["rows"] as Array).size() == 3)
	assert_true(bool(((win["rows"] as Array)[0] as Dictionary)["is_winner"]))
	var mirror_beta: NetworkMatchMirror = _configured_mirror(2)
	mirror_beta.apply_snapshot(_snapshot(1, 300.0, [_entity(12, &"unit", 1, &"unit.worker", Vector3.ZERO)]))
	var loss: Dictionary = NetworkMatchViewModel.build_result_summary(mirror_beta, 1, 1)
	assert_eq(String(loss["title"]), "DEFEAT")
	var draw: Dictionary = NetworkMatchViewModel.build_result_summary(mirror, 0, 0)
	assert_eq(String(draw["title"]), "DRAW")
	# Event log lines.
	var event: Dictionary = {"seq": 1, "tick": 2, "type": &"hero_mount_changed", "owner": 1, "mounted": true}
	assert_eq(NetworkMatchViewModel.humanize_event(event, mirror), "You mounted up.")
	var trained: Dictionary = {"seq": 2, "tick": 2, "type": &"unit_trained", "owner": 2, "entity_id": 50, "def_id": &"unit.worker"}
	assert_true(NetworkMatchViewModel.humanize_event(trained, mirror).contains("trained a Worker"))
	assert_eq(NetworkMatchViewModel.humanize_event({"type": &"tree_felled"}, mirror), "")


func test_map_generation_matches_room_settings() -> void:
	var mirror: NetworkMatchMirror = _configured_mirror(1)
	var roster: MatchRoster = mirror.get_roster()
	assert_not_null(roster)
	assert_eq(roster.size_id, &"four")
	assert_eq(roster.seed, 4242)
	assert_eq(roster.get_player_count(), 3)
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var base_map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	var base_definition: MapDefinition = base_map.definition
	# Same call shape as SkirmishRoomSimulation._build_world (no map type: the
	# room settings do not carry map_type_id, so both sides use the default).
	var player_count: int = maxi(roster.get_player_count(), 2)
	var client_def: MapDefinition = MapGenerator.generate_for_match(
		roster.seed, roster.size_id, player_count, base_definition
	)
	var server_def: MapDefinition = MapGenerator.generate_for_match(
		roster.seed, roster.size_id, maxi(roster.get_player_count(), 2), base_definition
	)
	assert_eq(client_def.map_size_id, &"four")
	assert_eq(client_def.player_capacity, 4)
	assert_eq(client_def.spawn_points.size(), server_def.spawn_points.size())
	assert_true(client_def.spawn_points.size() >= 2)
	assert_eq(client_def.playable_bounds, server_def.playable_bounds)
	assert_eq(client_def.spawn_points, server_def.spawn_points)
	assert_eq(_map_signature(client_def), _map_signature(server_def))
	assert_eq(client_def.get_spawn_xz(0), server_def.get_spawn_xz(0))
	var explicit_mainland: MapDefinition = MapGenerator.generate_for_match(
		roster.seed, roster.size_id, player_count, base_definition, &"mainland"
	)
	assert_eq(_map_signature(explicit_mainland), _map_signature(client_def))
	# Determinism: a second generation is identical; a different seed differs.
	var repeat_def: MapDefinition = MapGenerator.generate_for_match(
		roster.seed, roster.size_id, player_count, base_definition
	)
	assert_eq(repeat_def.spawn_points, client_def.spawn_points)
	assert_eq(_map_signature(repeat_def), _map_signature(client_def))
	var other_seed: MapDefinition = MapGenerator.generate_for_match(
		77, roster.size_id, player_count, base_definition
	)
	assert_true(_map_signature(other_seed) != _map_signature(client_def), "seed changes the layout")
	assert_true(other_seed.spawn_points != client_def.spawn_points or other_seed.water_center != client_def.water_center)
	base_map.free()


func _map_signature(definition: MapDefinition) -> String:
	return "%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s" % [
		String(definition.map_size_id), String(definition.map_type_id), str(definition.terrain_seed),
		str(definition.playable_bounds), str(definition.spawn_points), str(definition.water_center),
		str(definition.water_level), str(definition.river_points), str(definition.ford_points),
		str(definition.extra_water_centers), str(definition.land_centers),
		str(definition.forest_centers), str(definition.forest_radii), String(definition.biome),
	]


func test_placement_advisory_and_clamp() -> void:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await wait_physics_frames(1)
	var bounds: Rect2 = map.get_playable_bounds()
	assert_greater(bounds.size.x, 10.0)
	var spawn: Vector3 = map.get_spawn_position()
	var barracks: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.barracks")
	assert_not_null(barracks)
	var origin: Vector3 = spawn + Vector3(4.0, 0.0, 0.0)
	var ground: Vector3 = Vector3(origin.x, map.get_ground_height(origin), origin.z)
	assert_eq(NetworkMatchIntents.placement_advisory(map, barracks, ground, origin), &"ok")
	var outside := Vector3(bounds.end.x + 50.0, 0.0, bounds.end.y + 50.0)
	assert_eq(NetworkMatchIntents.placement_advisory(map, barracks, outside, origin), &"out_of_bounds")
	var far := Vector3(origin.x + 120.0, 0.0, origin.z)
	if bounds.grow(-2.5).has_point(Vector2(far.x, far.z)):
		assert_eq(NetworkMatchIntents.placement_advisory(map, barracks, far, origin), &"too_far")
	var clamped: Vector3 = NetworkMatchIntents.clamp_to_bounds(bounds, outside)
	assert_true(bounds.grow(0.01).has_point(Vector2(clamped.x, clamped.z)))
	assert_eq(NetworkMatchIntents.placement_advisory(map, null, ground), &"invalid")
	assert_eq(NetworkMatchIntents.placement_advisory(map, barracks, Vector3(NAN, 0, 0)), &"invalid")
