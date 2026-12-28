extends "res://tests/framework/test_case.gd"
## Pure domain tests for P0-04 territory capture, contest, score, clock and
## victory resolution (no scene tree).

const EPS: float = 0.0001


func _def(overrides: Dictionary = {}) -> CaptureSiteDefinition:
	var definition := CaptureSiteDefinition.new()
	definition.site_id = &"site.test"
	definition.display_name = "Test Site"
	definition.capture_radius = 5.0
	definition.capture_seconds = 8.0
	definition.contested_policy = CaptureSiteDefinition.POLICY_HOLD
	definition.contested_decay_per_second = 0.25
	definition.progress_decay_per_second = 0.25
	definition.max_capturers = 4
	definition.score_per_second = 2.0
	definition.wood_per_interval = 10
	definition.gold_per_interval = 5
	definition.food_per_interval = 3
	definition.income_interval = 10.0
	for key: Variant in overrides.keys():
		definition.set(String(key), overrides[key])
	return definition


func _state(owner_team: int = 0) -> Dictionary:
	return TerritoryRules.make_state(Vector3.ZERO, owner_team)


func test_registry_definitions_are_valid_and_unique() -> void:
	var definitions: Array[CaptureSiteDefinition] = CaptureSiteRegistry.get_definitions()
	assert_eq(definitions.size(), 4, "four authored capture sites")
	assert_eq(CaptureSiteRegistry.validate_all(), PackedStringArray(), "all registered sites validate")
	assert_eq(CaptureSiteRegistry.get_site_ids().size(), 4)
	var ids: Array[StringName] = []
	for definition: CaptureSiteDefinition in definitions:
		assert_false(ids.has(definition.site_id), "unique id %s" % String(definition.site_id))
		ids.append(definition.site_id)
		assert_eq(definition.validate(), PackedStringArray(), "%s validates" % String(definition.site_id))
		assert_true(definition.capture_radius >= 4.0 and definition.capture_radius <= 5.5, "radius 4-5 m band")
		assert_true(definition.capture_seconds >= 8.0 and definition.capture_seconds <= 12.0, "capture 8-12 s band")
	assert_not_null(CaptureSiteRegistry.get_definition(&"site.crossroads"))
	assert_not_null(CaptureSiteRegistry.get_definition(&"site.gold_pass"))
	assert_null(CaptureSiteRegistry.get_definition(&"site.missing"))
	var bad := _def({"capture_seconds": 0.0, "contested_policy": &"nope", "max_capturers": 0})
	assert_true(bad.validate().size() >= 3, "invalid definition reports errors")


func test_invalid_definition_validation_covers_edges() -> void:
	var bare := CaptureSiteDefinition.new()
	assert_true(bare.validate().size() >= 2, "empty id/name rejected")
	var negative_income := _def({"wood_per_interval": -5, "income_interval": 0.1})
	assert_true(negative_income.validate().size() >= 2, "negative income/interval rejected")
	var bad_radius := _def({"capture_radius": NAN, "score_per_second": -1.0})
	assert_true(bad_radius.validate().size() >= 2, "NaN radius/negative score rejected")


func test_neutral_capture_time_single_unit_and_progress() -> void:
	var definition: CaptureSiteDefinition = _def()
	var state: Dictionary = _state(0)
	for step: int in range(7):
		var result: Dictionary = TerritoryRules.step_site(state, definition, {1: 1}, 1.0)
		state = _apply(state, result)
		assert_eq(int(result["owner_team"]), 0, "still neutral at %d s" % (step + 1))
		assert_false(bool(result["owner_changed"]))
		assert_eq(int(result["capturing_team"]), 1)
		assert_almost_eq(float(result["progress"]), float(step + 1) / 8.0, EPS)
	var final: Dictionary = TerritoryRules.step_site(state, definition, {1: 1}, 1.0)
	assert_true(bool(final["owner_changed"]), "capture completes at capture_seconds")
	assert_eq(int(final["previous_owner_team"]), 0)
	assert_eq(int(final["owner_team"]), 1)
	assert_eq(int(final["capturing_team"]), 0)
	assert_almost_eq(float(final["progress"]), 0.0, EPS)


func _apply(state: Dictionary, result: Dictionary) -> Dictionary:
	var next: Dictionary = state.duplicate(true)
	next["owner_team"] = int(result["owner_team"])
	next["capturing_team"] = int(result["capturing_team"])
	next["progress"] = float(result["progress"])
	next["contested"] = bool(result["contested"])
	return next


func test_more_units_capture_faster_up_to_cap() -> void:
	var definition: CaptureSiteDefinition = _def()
	var solo: Dictionary = _state(0)
	var duo: Dictionary = _state(0)
	var swarm: Dictionary = _state(0)
	for _step: int in range(4):
		solo = _apply(solo, TerritoryRules.step_site(solo, definition, {1: 1}, 1.0))
		duo = _apply(duo, TerritoryRules.step_site(duo, definition, {1: 2}, 1.0))
		swarm = _apply(swarm, TerritoryRules.step_site(swarm, definition, {1: 99}, 1.0))
	assert_eq(int(solo["owner_team"]), 0, "one unit not done at 4 s")
	assert_almost_eq(float(solo["progress"]), 0.5, EPS)
	assert_eq(int(duo["owner_team"]), 1, "two units finish a neutral site in half time")
	assert_eq(int(swarm["owner_team"]), 1, "capped swarm finishes in half time too")
	assert_almost_eq(float(swarm["progress"]), 0.0, EPS)
	assert_eq(TerritoryRules.effective_capturer_count(9, 4), 4, "presence cap applies")
	assert_almost_eq(TerritoryRules.capture_speed_multiplier(9, 4), 4.0, EPS)
	assert_eq(TerritoryRules.effective_capturer_count(-2, 4), 0)


func test_contested_hold_freezes_progress_and_resumes() -> void:
	var definition: CaptureSiteDefinition = _def()
	var state: Dictionary = _state(0)
	for _step: int in range(2):
		state = _apply(state, TerritoryRules.step_site(state, definition, {1: 1}, 2.0))
	assert_almost_eq(float(state["progress"]), 0.5, EPS)
	var contested: Dictionary = TerritoryRules.step_site(state, definition, {1: 1, 2: 1}, 2.0)
	assert_true(bool(contested["contested"]), "two hostile teams contest")
	assert_true(bool(contested["contested_changed"]))
	assert_almost_eq(float(contested["progress"]), 0.5, EPS, "hold policy freezes progress")
	assert_eq(int(contested["owner_team"]), 0, "no owner change while contested")
	assert_eq(int(contested["capturing_team"]), 1)
	state = _apply(state, contested)
	var resumed: Dictionary = TerritoryRules.step_site(state, definition, {1: 1, 2: 0}, 2.0)
	assert_false(bool(resumed["contested"]), "contest clears once rival leaves")
	assert_almost_eq(float(resumed["progress"]), 0.75, EPS, "capture resumes after contest")
	assert_eq(int(resumed["owner_team"]), 0)


func test_contested_decay_policy_bleeds_progress_to_zero() -> void:
	var definition: CaptureSiteDefinition = _def({"contested_policy": CaptureSiteDefinition.POLICY_DECAY})
	var state: Dictionary = _state(0)
	state = _apply(state, TerritoryRules.step_site(state, definition, {1: 1}, 4.0))
	assert_almost_eq(float(state["progress"]), 0.5, EPS)
	state = _apply(state, TerritoryRules.step_site(state, definition, {1: 1, 2: 3}, 1.0))
	assert_true(bool(state["contested"]))
	assert_almost_eq(float(state["progress"]), 0.25, EPS, "decay policy loses contested_decay_per_second")
	state = _apply(state, TerritoryRules.step_site(state, definition, {1: 1, 2: 3}, 1.0))
	assert_almost_eq(float(state["progress"]), 0.0, EPS)
	assert_eq(int(state["capturing_team"]), 0, "capturing team clears at zero progress")
	assert_eq(int(state["owner_team"]), 0, "site stays neutral")


func test_abandoned_progress_decays_and_rival_team_resets() -> void:
	var definition: CaptureSiteDefinition = _def()
	var state: Dictionary = _state(0)
	state = _apply(state, TerritoryRules.step_site(state, definition, {1: 1}, 4.0))
	assert_almost_eq(float(state["progress"]), 0.5, EPS)
	var abandoned: Dictionary = TerritoryRules.step_site(state, definition, {}, 1.0)
	assert_almost_eq(float(abandoned["progress"]), 0.25, EPS, "abandoned progress decays")
	assert_eq(int(abandoned["capturing_team"]), 1)
	var cleared: Dictionary = TerritoryRules.step_site(state, definition, {}, 2.5)
	assert_almost_eq(float(cleared["progress"]), 0.0, EPS)
	assert_eq(int(cleared["capturing_team"]), 0, "abandoned bar clears")
	var rival: Dictionary = TerritoryRules.step_site(state, definition, {2: 1}, 1.0)
	assert_eq(int(rival["capturing_team"]), 2, "new team claims the bar")
	assert_almost_eq(float(rival["progress"]), 0.125, EPS, "rival progress resets before accruing")


func test_owner_presence_clears_hostile_progress_and_keeps_owner() -> void:
	var definition: CaptureSiteDefinition = _def()
	var state: Dictionary = _state(1)
	var enemy_push: Dictionary = TerritoryRules.step_site(state, definition, {2: 1}, 4.0)
	assert_almost_eq(float(enemy_push["progress"]), 0.5, EPS)
	assert_eq(int(enemy_push["capturing_team"]), 2)
	assert_eq(int(enemy_push["owner_team"]), 1, "owner only changes via completed capture")
	state = _apply(state, enemy_push)
	var cleared: Dictionary = TerritoryRules.step_site(state, definition, {1: 1}, 2.0)
	assert_eq(int(cleared["owner_team"]), 1, "owner presence never flips ownership")
	assert_almost_eq(float(cleared["progress"]), 0.0, EPS, "owner presence clears hostile progress")
	assert_eq(int(cleared["capturing_team"]), 0, "capturing team cleared")
	assert_false(bool(cleared["owner_changed"]))


func test_owner_team_captures_neutral_and_team_keys_share_progress() -> void:
	var definition: CaptureSiteDefinition = _def()
	var state: Dictionary = _state(0)
	# Allies are merged into one team bucket before step_site; team id 1 wins.
	for _step: int in range(4):
		state = _apply(state, TerritoryRules.step_site(state, definition, {1: 4}, 0.5))
	assert_eq(int(state["owner_team"]), 1, "team captures in 2 s with 4 units")
	assert_eq(TerritoryRules.hostile_team_count({1: 3}), 1)
	assert_eq(TerritoryRules.hostile_team_count({1: 3, 2: 1, 3: 0}), 2)
	assert_eq(TerritoryRules.hostile_team_count({}), 0)
	assert_true(TerritoryRules.team_owns_site(1, 1))
	assert_false(TerritoryRules.team_owns_site(0, 0))
	assert_true(TerritoryRules.is_inside_radius(Vector3(3.0, 99.0, 4.0), Vector3.ZERO, 5.0))
	assert_false(TerritoryRules.is_inside_radius(Vector3(5.1, 0.0, 0.0), Vector3.ZERO, 5.0))


func test_step_site_guards_invalid_inputs() -> void:
	var definition: CaptureSiteDefinition = _def()
	var state: Dictionary = _state(2)
	var same: Dictionary = TerritoryRules.step_site(state, definition, {1: 1}, 0.0)
	assert_eq(int(same["owner_team"]), 2)
	assert_false(bool(same["owner_changed"]))
	var nan_delta: Dictionary = TerritoryRules.step_site(state, definition, {1: 1}, NAN)
	assert_almost_eq(float(nan_delta["progress"]), 0.0, EPS)
	var no_def: Dictionary = TerritoryRules.step_site(state, null, {1: 1}, 1.0)
	assert_eq(int(no_def["owner_team"]), 2, "null definition is a safe no-op")
	assert_almost_eq(TerritoryRules.accrue_team_score(10.0, 2.0, 3.0), 16.0, EPS)
	assert_almost_eq(TerritoryRules.accrue_team_score(10.0, -2.0, 3.0), 10.0, EPS)
	assert_almost_eq(TerritoryRules.accrue_team_score(-5.0, 2.0, 1.0), 2.0, EPS)


func _clock(limit: float = 100.0, target: float = 50.0) -> Dictionary:
	return TerritoryVictoryRules.make_state(limit, target)


func test_clock_advances_without_time_limit_or_warning() -> void:
	var state: Dictionary = _clock(100.0, 50.0)
	var first: Dictionary = TerritoryVictoryRules.step(state, {1: 10.0, 2: 5.0}, [1, 2], [], 10.0)
	assert_false(bool(first["finished"]), "below score target stays live")
	assert_almost_eq(float(first["elapsed_seconds"]), 10.0, EPS)
	assert_false(bool(first["time_warning"]))
	assert_almost_eq(float(first["time_warning_seconds"]), 0.0, EPS)
	assert_almost_eq(TerritoryVictoryRules.time_remaining(first), 0.0, EPS, "unlimited sentinel")
	var later: Dictionary = TerritoryVictoryRules.step(first, {1: 10.0, 2: 5.0}, [1, 2], [], 35.0)
	assert_almost_eq(float(later["elapsed_seconds"]), 45.0, EPS)
	assert_false(bool(later["time_warning"]), "no time warning ever fires")
	assert_almost_eq(float(later["time_warning_seconds"]), 0.0, EPS)
	var much_later: Dictionary = TerritoryVictoryRules.step(
		later, {1: 10.0, 2: 5.0}, [1, 2], [], 50000.0
	)
	assert_false(bool(much_later["finished"]), "elapsed time never ends the match")
	assert_false(bool(much_later["sudden_death"]))
	assert_almost_eq(float(much_later["elapsed_seconds"]), 50045.0, EPS)


func test_score_target_never_ends_match_and_has_no_sudden_death() -> void:
	var win: Dictionary = TerritoryVictoryRules.step(
		_clock(100.0, 50.0), {1: 55.0, 2: 20.0}, [1, 2], [] as Array[int], 1.0
	)
	assert_false(bool(win["finished"]), "reaching the score target never ends a match")
	assert_eq(int(win["winner_team_id"]), 0)
	assert_eq(win["reason"], &"")
	assert_false(bool(win["sudden_death"]))
	var tie: Dictionary = TerritoryVictoryRules.step(
		_clock(100.0, 50.0), {1: 50.0, 2: 50.0}, [1, 2], [] as Array[int], 1.0
	)
	assert_false(bool(tie["finished"]), "tied target stays live")
	assert_false(bool(tie["sudden_death"]), "no sudden death state")
	assert_almost_eq(TerritoryVictoryRules.time_remaining(tie), 0.0, EPS)
	var capture: Dictionary = TerritoryVictoryRules.step(
		tie, {1: 500.0, 2: 500.0}, [1, 2], [1, 2] as Array[int], 100.0
	)
	assert_false(bool(capture["finished"]), "captures never end the match")
	assert_eq(capture["reason"], &"")
	assert_almost_eq(float(capture["elapsed_seconds"]), 101.0, EPS, "clock still advances")
	assert_false(bool(capture["sudden_death"]))


func test_legacy_time_limit_option_is_ignored() -> void:
	var ahead: Dictionary = TerritoryVictoryRules.step(
		_clock(10.0, 500.0), {1: 4.0, 2: 9.0}, [1, 2], [], 10.0
	)
	assert_false(bool(ahead["finished"]), "legacy time limit never ends the match")
	assert_eq(ahead["reason"], &"", "no time_limit reason is emitted live")
	assert_false(bool(ahead["sudden_death"]))
	assert_almost_eq(float(ahead["elapsed_seconds"]), 10.0, EPS)
	assert_almost_eq(float(ahead["time_limit_seconds"]), 0.0, EPS, "limit coerced to unlimited")
	var tie: Dictionary = TerritoryVictoryRules.step(
		_clock(10.0, 500.0), {1: 7.0, 2: 7.0}, [1, 2], [], 10.0
	)
	assert_false(bool(tie["finished"]), "tie below score target does not end")
	assert_false(bool(tie["sudden_death"]), "legacy clock tie no longer triggers sudden death")
	var extra: Dictionary = TerritoryVictoryRules.step(
		tie, {1: 7.0, 2: 7.0}, [1, 2], [], 50.0
	)
	assert_false(bool(extra["finished"]), "match stays live indefinitely while scores are below target")


func test_score_leads_and_captures_never_finish_match() -> void:
	var state: Dictionary = _clock(0.0, 7.0)
	for tick: int in range(6):
		state = TerritoryVictoryRules.step(
			state, {1: 7.0 + float(tick), 2: 7.0 + float(tick) * 0.5},
			[1, 2] as Array[int], [2] as Array[int], 10.0
		)
		assert_false(bool(state["finished"]), "score lead/capture never ends the match")
		assert_false(bool(state["sudden_death"]), "no sudden death tiebreak")
		assert_eq(int(state["winner_team_id"]), 0)
		assert_eq(state["reason"], &"")
	assert_almost_eq(float(state["elapsed_seconds"]), 60.0, EPS)
	# Combat elimination is handled by SkirmishWorld, not territory clock rules.
	var finished: Dictionary = state.duplicate(true)
	finished["finished"] = true
	finished["winner_team_id"] = 1
	finished["reason"] = TerritoryVictoryRules.REASON_TOWN_CENTER_DESTROYED
	var frozen: Dictionary = TerritoryVictoryRules.step(
		finished, {1: 0.0, 2: 999.0}, [1, 2] as Array[int], [2] as Array[int], 10.0
	)
	assert_eq(int(frozen["winner_team_id"]), 1, "finished state is frozen")
	assert_almost_eq(float(frozen["elapsed_seconds"]), 60.0, EPS, "clock stops after finish")


func test_option_sanitizers_and_top_teams_edges() -> void:
	assert_almost_eq(TerritoryVictoryRules.sanitize_time_limit(-5.0), 0.0, EPS)
	assert_almost_eq(TerritoryVictoryRules.sanitize_time_limit(NAN), 0.0, EPS)
	assert_almost_eq(TerritoryVictoryRules.sanitize_time_limit(1.0), 0.0, EPS)
	assert_almost_eq(TerritoryVictoryRules.sanitize_time_limit(99999), 0.0, EPS)
	assert_almost_eq(TerritoryVictoryRules.sanitize_time_limit(900), 0.0, EPS)
	assert_almost_eq(TerritoryVictoryRules.sanitize_score_target("x"), 600.0, EPS)
	assert_almost_eq(TerritoryVictoryRules.sanitize_score_target(0.0), 600.0, EPS)
	assert_almost_eq(TerritoryVictoryRules.sanitize_score_target(250), 250.0, EPS)
	assert_eq(TerritoryVictoryRules.top_teams({1: 5.0, 2: 5.0, 3: 1.0}, [1, 2, 3] as Array[int]), [1, 2] as Array[int])
	assert_eq(TerritoryVictoryRules.top_teams({1: 5.0, 2: 4.0}, [1, 2] as Array[int]), [1] as Array[int])
	assert_eq(TerritoryVictoryRules.top_teams({}, [] as Array[int]), [] as Array[int])
	var zero: Dictionary = TerritoryVictoryRules.step(_clock(10.0, 500.0), {}, [] as Array[int], [] as Array[int], 5.0)
	assert_false(bool(zero["finished"]), "no eligible teams is a safe no-op")
	var bad_delta: Dictionary = TerritoryVictoryRules.step(_clock(), {1: 99.0}, [1] as Array[int], [] as Array[int], NAN)
	assert_false(bool(bad_delta["finished"]), "invalid delta ignored")


func test_site_count_is_half_map_player_capacity() -> void:
	assert_eq(TerritoryPlacement.site_count_for_player_capacity(2), 1, "2-player map -> 1 site")
	assert_eq(TerritoryPlacement.site_count_for_player_capacity(4), 2, "4-player map -> 2 sites")
	assert_eq(TerritoryPlacement.site_count_for_player_capacity(6), 3, "6-player map -> 3 sites")
	assert_eq(TerritoryPlacement.site_count_for_player_capacity(8), 4, "8-player map -> 4 sites")
	assert_eq(TerritoryPlacement.site_count_for_player_capacity(0), 1, "invalid capacity floors at 1")


func test_placement_derives_anchors_and_skips_water_deterministically() -> void:
	var bounds := Rect2(-32.0, -29.0, 64.0, 58.0)
	var spawns: Array[Vector3] = [Vector3(-19.6, 0.0, -14.5), Vector3(22.4, 0.0, 13.9)]
	var spacing: float = TerritoryPlacement.min_site_spacing(bounds)
	assert_almost_eq(spacing, 28.0, EPS, "small maps use the 28 m absolute spacing floor")
	var anchors: Array[Vector2] = TerritoryPlacement.compute_anchors(3, spawns, bounds)
	var anchors_again: Array[Vector2] = TerritoryPlacement.compute_anchors(3, spawns, bounds)
	assert_eq(anchors.size(), 3)
	assert_eq(anchors, anchors_again, "anchors are deterministic")
	var center := Vector2.ZERO
	for index: int in range(anchors.size()):
		assert_almost_eq(anchors[index].distance_to(center), anchors[1].distance_to(center), EPS, "ring anchors equidistant from centre")
		assert_greater(anchors[index].distance_to(center), bounds.size.x * 0.25, "anchor %d spread away from centre" % index)
		for other: int in range(index + 1, anchors.size()):
			assert_true(anchors[index].distance_to(anchors[other]) >= spacing - 0.05,
				"anchor pair %d/%d keeps spacing (%.1f >= %.1f)" % [index, other, anchors[index].distance_to(anchors[other]), spacing])
	var definition: CaptureSiteDefinition = _def({"capture_radius": 5.0})
	var defs: Array[CaptureSiteDefinition] = [definition, definition, definition]
	var dry_only := func(x: float, z: float, _r: float) -> bool:
		return Vector2(x, z).distance_to(anchors[0]) > 3.0
	var placed: Array[Dictionary] = TerritoryPlacement.place_sites(defs, spawns, bounds, dry_only, [] as Array[Vector3])
	assert_eq(placed.size(), 3, "water anchor is offset but all three sites still place apart")
	var spot: Vector3 = placed[0]["position"] as Vector3
	assert_true(Vector2(spot.x, spot.z).distance_to(anchors[0]) > 3.0, "offset leaves wet area")
	for index: int in range(placed.size()):
		var pos: Vector3 = placed[index]["position"] as Vector3
		for player_spawn: Vector3 in spawns:
			assert_true(Vector2(pos.x - player_spawn.x, pos.z - player_spawn.z).length() >= TerritoryPlacement.SPAWN_CLEARANCE, "spawn clearance kept")
		for other_index: int in range(index + 1, placed.size()):
			var other_pos: Vector3 = placed[other_index]["position"] as Vector3
			assert_true(Vector2(pos.x - other_pos.x, pos.z - other_pos.z).length() >= spacing - 0.05,
				"placed sites respect min spacing")
	var blocked := func(_x: float, _z: float, _r: float) -> bool: return false
	var skipped: Array[Dictionary] = TerritoryPlacement.place_sites(defs, spawns, bounds, blocked, [] as Array[Vector3])
	assert_eq(skipped.size(), 0, "no valid spot skips every site")
	var empty: Array[Dictionary] = TerritoryPlacement.place_sites(
		[] as Array[CaptureSiteDefinition], spawns, Rect2(), blocked, [] as Array[Vector3]
	)
	assert_eq(empty.size(), 0)


func test_placement_spacing_scales_with_map_size_and_never_clusters() -> void:
	var sizes: Array[Vector2] = [
		Vector2(44.0, 40.0), Vector2(64.0, 58.0), Vector2(72.0, 66.0), Vector2(90.0, 82.0),
		Vector2(144.0, 132.0), Vector2(180.0, 164.0), Vector2(220.0, 200.0),
		Vector2(272.0, 248.0), Vector2(352.0, 324.0),
	]
	var definition: CaptureSiteDefinition = _def({"capture_radius": 5.0})
	var defs: Array[CaptureSiteDefinition] = [definition, definition, definition]
	var dry_all := func(_x: float, _z: float, r: float) -> bool: return r > 0.0
	for size_value: Vector2 in sizes:
		var bounds := Rect2(-size_value * 0.5, size_value)
		var short_edge: float = minf(size_value.x, size_value.y)
		var expected_spacing: float = maxf(TerritoryPlacement.SITE_SPACING_FRACTION * short_edge, TerritoryPlacement.MIN_SITE_SPACING)
		assert_almost_eq(TerritoryPlacement.min_site_spacing(bounds), expected_spacing, 0.001,
			"%s min spacing contract" % str(size_value))
		var spawns: Array[Vector3] = [
			Vector3(-size_value.x * 0.3, 0.0, -size_value.y * 0.26),
			Vector3(size_value.x * 0.3, 0.0, size_value.y * 0.26),
		]
		var anchors: Array[Vector2] = TerritoryPlacement.compute_anchors(3, spawns, bounds)
		assert_eq(anchors.size(), 3)
		for index: int in range(anchors.size()):
			assert_true(bounds.has_point(anchors[index]), "%s anchor %d inside bounds" % [str(size_value), index])
			for other: int in range(index + 1, anchors.size()):
				assert_true(anchors[index].distance_to(anchors[other]) >= expected_spacing - 0.1,
					"%s anchor spacing %.1f >= %.1f" % [str(size_value), anchors[index].distance_to(anchors[other]), expected_spacing])
		var placed: Array[Dictionary] = TerritoryPlacement.place_sites(defs, spawns, bounds, dry_all, [] as Array[Vector3])
		if short_edge < 52.0:
			assert_true(placed.size() >= 1 and placed.size() <= 3, "%s cramped map places only spaced sites" % str(size_value))
		else:
			assert_eq(placed.size(), 3, "%s places all three sites" % str(size_value))
		for index: int in range(placed.size()):
			var pos: Vector3 = placed[index]["position"] as Vector3
			assert_true(bounds.has_point(Vector2(pos.x, pos.z)), "%s site inside bounds" % str(size_value))
			for spawn: Vector3 in spawns:
				assert_true(Vector2(pos.x - spawn.x, pos.z - spawn.z).length() >= 9.0,
					"%s site clear of spawn" % str(size_value))
			for other: int in range(index + 1, placed.size()):
				var other_pos: Vector3 = placed[other]["position"] as Vector3
				assert_true(Vector2(pos.x - other_pos.x, pos.z - other_pos.z).length() >= expected_spacing - 0.1,
					"%s placed spacing >= %.1f" % [str(size_value), expected_spacing])
		var again: Array[Dictionary] = TerritoryPlacement.place_sites(defs, spawns, bounds, dry_all, [] as Array[Vector3])
		assert_eq(placed, again, "%s placement is deterministic" % str(size_value))
		var two_anchors: Array[Vector2] = TerritoryPlacement.compute_anchors(2, spawns, bounds)
		assert_eq(two_anchors.size(), 2)
		assert_true(two_anchors[0].distance_to(two_anchors[1]) >= expected_spacing - 0.1,
			"%s two-site anchors keep spacing" % str(size_value))
		if short_edge >= 120.0:
			assert_true(anchors[1].distance_to(anchors[2]) >= 0.45 * short_edge,
				"%s three-site ring spans wide triangle" % str(size_value))
	var strip_bounds := Rect2(-72.0, -66.0, 144.0, 132.0)
	var strip_spawns: Array[Vector3] = [Vector3(-43.0, 0.0, -34.0), Vector3(43.0, 0.0, 34.0)]
	var narrow_strip := func(x: float, z: float, _r: float) -> bool:
		return x < -52.0 and absf(z) < 8.0
	var strip_placed: Array[Dictionary] = TerritoryPlacement.place_sites(defs, strip_spawns, strip_bounds, narrow_strip, [] as Array[Vector3])
	assert_true(strip_placed.size() <= 1, "small valid pocket cannot hold two sites %.1f m apart" % TerritoryPlacement.min_site_spacing(strip_bounds))
	if strip_placed.size() == 1:
		var only: Vector3 = strip_placed[0]["position"] as Vector3
		assert_true(only.x < -52.0 and absf(only.z) < 8.0, "surviving site stays on valid land")
