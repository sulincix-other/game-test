extends "res://tests/framework/test_case.gd"
## Integration tests for P0-04 server-authoritative territory control, elapsed
## match clock, map-capacity site counts and combat-only victory (unlimited
## matches).

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const STEP: float = 0.1
const CROSSROADS: StringName = &"site.crossroads"
const RIVER_FORD: StringName = &"site.river_ford"
const OLD_WATCH: StringName = &"site.old_watch"
const TERRITORY_ON: Dictionary = {
	"territory_enabled": true, "match_time_limit_seconds": 900, "score_target": 600,
}


func before_each() -> void:
	EventBus.reset()


func after_each() -> void:
	EventBus.reset()


func _spawn_map() -> TestValleyMap:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	assert_not_null(scene, "test valley scene loads")
	if scene == null:
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	return map


func _rebuild_map(map: TestValleyMap, seed_value: int, size_id: StringName, count: int) -> void:
	var definition: MapDefinition = MapGenerator.generate_for_match(seed_value, size_id, count)
	map.rebuild_for_definition(definition)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame


func _create_world(
	map: TestValleyMap, options: Dictionary, roster: MatchRoster = null, ai_enabled: bool = false
) -> SkirmishWorld:
	var merged: Dictionary = {"auto_attack_enabled": false}
	for key: Variant in options.keys():
		merged[key] = options[key]
	var world := SkirmishWorld.new()
	world.name = "TerritoryWorld"
	add_root_node(world)
	world.configure(map, {}, merged, roster)
	world.set_ai_enabled(ai_enabled)
	world.start_match()
	world.set_physics_process(false)
	return world


func _advance(world: SkirmishWorld, seconds: float, step: float = STEP) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and remaining >= 0.000001 and not world.is_match_over():
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice


func _town_center(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _unit(world: SkirmishWorld, player_id: int, unit_id: StringName = &"unit.militia") -> SkirmishUnitEntity:
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.definition != null and unit.definition.unit_id == unit_id:
			return unit
	return null


func _place_unit(world: SkirmishWorld, unit: SkirmishUnitEntity, target: Vector3) -> void:
	unit.global_position = Vector3(target.x, world._ground_height_at(target.x, target.z), target.z)
	world.snap_unit_to_ground(unit)


func _site_pos(world: SkirmishWorld, site_id: StringName) -> Vector3:
	var snapshot: Dictionary = world.get_capture_site(site_id)
	return snapshot.get("position", Vector3.ZERO) as Vector3


func _park(world: SkirmishWorld, unit: SkirmishUnitEntity) -> void:
	var tc: BuildingEntity = _town_center(world, unit.owner_player_id)
	if tc != null:
		_place_unit(world, unit, tc.global_position)


func _resources(world: SkirmishWorld, player_id: int) -> Dictionary:
	return world.get_player_resources(player_id)


func test_legacy_default_off_options_and_settings_contract() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	var options_before: Dictionary = GameSettings.get_match_options()
	assert_eq(options_before.size(), 4, "GameSettings match options: three legacy bools + starting_age_id")
	for key: Variant in options_before.keys():
		if String(key) == "starting_age_id":
			assert_eq(typeof(options_before[key]), TYPE_STRING, "starting_age_id option is a validated String")
			assert_eq(options_before[key], "age.outpost", "default starting age is Outpost")
			continue
		assert_eq(typeof(options_before[key]), TYPE_BOOL, "legacy option %s is bool" % String(key))
	var full: Dictionary = GameSettings.get_match_options(true)
	assert_eq(full.get("territory_enabled"), true)
	assert_eq(full.get("match_time_limit_seconds"), 0, "matches are unlimited (0 sentinel)")
	assert_eq(full.get("score_target"), 600)
	assert_eq(GameSettings.get_territory_match_options(), {
		"territory_enabled": true, "match_time_limit_seconds": 0, "score_target": 600,
	} as Dictionary)
	assert_eq(GameSettings.get_snapshot().size(), GameSettings.KEYS.size(),
		"snapshot covers exactly the persisted keys")
	assert_true(GameSettings.KEYS.size() >= 15, "persisted starting_age_id key still present")
	var world: SkirmishWorld = _create_world(map, {})
	assert_false(world.is_territory_enabled(), "territory off by default")
	assert_eq(world.get_match_options(), {
		"auto_attack_enabled": false, "fog_of_war_enabled": false,
		"fog_start_explored": false, "heroes_enabled": false,
		"starting_age_id": "age.outpost",
	} as Dictionary, "world option dict keeps legacy options plus default starting age")
	assert_eq(world.get_territory_options(), {
		"territory_enabled": false, "match_time_limit_seconds": 0.0, "score_target": 600.0,
	} as Dictionary)
	assert_eq(world.get_capture_sites(), [] as Array[Dictionary], "no sites when disabled")
	assert_eq(world.get_capture_site(CROSSROADS), {})
	assert_eq(world.get_site_owner_team(CROSSROADS), 0)
	assert_almost_eq(world.get_site_capture_progress(CROSSROADS), 0.0, 0.0001)
	assert_false(world.get_site_contested(CROSSROADS))
	var ended: Array[int] = []
	world.match_ended.connect(func(winner_id: int) -> void: ended.append(winner_id))
	_advance(world, 20.0)
	assert_almost_eq(world.get_match_elapsed_seconds(), 20.0, 0.2,
		"elapsed time tracked even without territory")
	assert_almost_eq(world.get_match_time_remaining(), 0.0, 0.0001, "unlimited sentinel")
	assert_almost_eq(world.get_team_score(1), 0.0, 0.0001)
	assert_false(world.is_match_over(), "no timer victory without territory")
	assert_eq(ended, [] as Array[int])
	var pending: Dictionary = world.get_match_result()
	assert_eq(int(pending.get("winner_player_id", -1)), 0)
	assert_eq(pending.get("reason", &"x"), &"")
	assert_true(pending.has("elapsed_seconds") and pending.has("team_scores"))
	# Invalid territory option values are ignored/sanitized.
	var bad_world: SkirmishWorld = _create_world(map, {
		"territory_enabled": "yes", "match_time_limit_seconds": "fast", "score_target": -10,
	})
	assert_false(bad_world.is_territory_enabled(), "non-bool enabled ignored")
	assert_almost_eq(float(bad_world.get_territory_options()["score_target"]), 600.0, 0.0001,
		"negative score target falls back to default")
	var clamped_world: SkirmishWorld = _create_world(map, {
		"territory_enabled": true, "match_time_limit_seconds": 1.0, "score_target": 5.0,
	})
	assert_true(clamped_world.is_territory_enabled())
	assert_almost_eq(float(clamped_world.get_territory_options()["match_time_limit_seconds"]), 0.0, 0.0001,
		"any positive time limit is coerced to unlimited")
	assert_almost_eq(float(clamped_world.get_territory_options()["score_target"]), 5.0, 0.0001)
	var alias_world: SkirmishWorld = _create_world(map, {
		"territory_enabled": true, "territory_time_limit": 30, "score_target": 5.0,
	})
	assert_almost_eq(float(alias_world.get_territory_options()["match_time_limit_seconds"]), 0.0, 0.0001,
		"legacy territory_time_limit alias is coerced to unlimited")


func test_sites_placed_deterministically_on_dry_land() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	var world_a: SkirmishWorld = _create_world(map, TERRITORY_ON)
	var world_b: SkirmishWorld = _create_world(map, TERRITORY_ON)
	var sites_a: Array[Dictionary] = world_a.get_capture_sites()
	var sites_b: Array[Dictionary] = world_b.get_capture_sites()
	assert_eq(sites_a.size(), 1, "2-player map places one capture site")
	assert_eq(sites_a.size(), sites_b.size())
	var bounds: Rect2 = world_a.get_bounds()
	var placed_positions: Array[Vector3] = []
	for index: int in range(sites_a.size()):
		var row: Dictionary = sites_a[index]
		var other: Dictionary = sites_b[index]
		var site_id: StringName = row["site_id"] as StringName
		assert_eq(site_id, other["site_id"] as StringName, "deterministic site order")
		var pos: Vector3 = row["position"] as Vector3
		assert_eq(pos, other["position"] as Vector3, "deterministic site position %s" % String(site_id))
		assert_eq(row["owner_team"], 0, "sites start neutral")
		assert_almost_eq(float(row["progress"]), 0.0, 0.0001)
		assert_false(bool(row["contested"]))
		assert_eq(world_a.get_capture_site(site_id).get("site_id"), site_id)
		assert_true(bounds.has_point(Vector2(pos.x, pos.z)), "site inside playable bounds")
		assert_false(world_a.is_water_position(pos.x, pos.z, 0.1), "site centre is dry land")
		var definition: CaptureSiteDefinition = row["definition"] as CaptureSiteDefinition
		assert_not_null(definition)
		var sample: float = definition.capture_radius * 0.5
		for offset: Vector2 in [Vector2(sample, 0.0), Vector2(-sample, 0.0), Vector2(0.0, sample), Vector2(0.0, -sample)]:
			assert_false(world_a.is_water_position(pos.x + offset.x, pos.z + offset.y, 0.05),
				"site %s samples dry land" % String(site_id))
		for player_id: int in world_a.get_active_player_ids():
			var spawn: Vector3 = world_a._spawn_position_for_player(player_id)
			assert_greater(
				Vector2(pos.x - spawn.x, pos.z - spawn.z).length(), 8.5,
				"site clear of player %d spawn" % player_id
			)
		for other_pos: Vector3 in placed_positions:
			assert_greater(Vector2(pos.x - other_pos.x, pos.z - other_pos.z).length(), 7.5, "sites spaced apart")
		placed_positions.append(pos)
	assert_true(world_a.get_capture_site(CROSSROADS).size() > 0, "crossroads site placed")
	assert_eq(CaptureSiteRegistry.get_site_ids().size(), 4, "four authored site definitions")
	assert_eq(world_a.get_capture_site(RIVER_FORD), {}, "river ford not placed on 2-player map")


func test_neutral_capture_worker_counts_owner_change_and_signal() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	var world: SkirmishWorld = _create_world(map, TERRITORY_ON)
	assert_true(world.is_territory_enabled())
	var owner_events: Array[Dictionary] = []
	world.capture_site_owner_changed.connect(
		func(site_id: StringName, owner: int, capturing: int) -> void:
			owner_events.append({"id": site_id, "owner": owner, "capturing": capturing})
	)
	var pos: Vector3 = _site_pos(world, CROSSROADS)
	var worker: SkirmishUnitEntity = _unit(world, 1, &"unit.worker")
	assert_not_null(worker)
	if worker == null:
		return
	_place_unit(world, worker, pos + Vector3(1.0, 0.0, 0.5))
	_advance(world, 7.8)
	assert_eq(world.get_site_owner_team(CROSSROADS), 0, "not captured before capture_seconds")
	assert_almost_eq(world.get_site_capture_progress(CROSSROADS), 7.8 / 8.0, 0.002, "progress tracks elapsed time")
	assert_eq(owner_events.size(), 0)
	_advance(world, 0.3)
	assert_eq(world.get_site_owner_team(CROSSROADS), 1, "worker captures neutral site over 8 s")
	assert_almost_eq(world.get_site_capture_progress(CROSSROADS), 0.0, 0.0001, "progress resets after capture")
	assert_eq(world.get_capture_site(CROSSROADS)["capturing_team"], 0)
	assert_eq(owner_events.size(), 1, "owner change emitted once")
	if not owner_events.is_empty():
		assert_eq(owner_events[0]["id"], CROSSROADS)
		assert_eq(int(owner_events[0]["owner"]), 1)
		assert_eq(int(owner_events[0]["capturing"]), 1)
	_advance(world, 10.0)
	assert_eq(owner_events.size(), 1, "owner stays stable")
	assert_true(world.get_team_score(1) > 15.0 and world.get_team_score(1) < 16.0,
		"owned site accrues score_per_second (got %.2f)" % world.get_team_score(1))
	# Enemy cannot flip ownership without completing a capture.
	var enemy: SkirmishUnitEntity = _unit(world, 2)
	assert_not_null(enemy)
	if enemy != null:
		_park(world, worker)
		_place_unit(world, enemy, pos)
		_advance(world, 4.0)
		assert_eq(world.get_site_owner_team(CROSSROADS), 1, "owner only changes via completed capture")
		assert_eq(world.get_capture_site(CROSSROADS)["capturing_team"], 2)
		assert_almost_eq(world.get_site_capture_progress(CROSSROADS), 0.5, 0.01)
		_advance(world, 4.3)
		assert_eq(world.get_site_owner_team(CROSSROADS), 2, "enemy completes capture and takes ownership")
		assert_eq(owner_events.size(), 2)
		if owner_events.size() == 2:
			assert_eq(int(owner_events[1]["owner"]), 2)


func test_contest_hold_and_decay_policies() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	await _rebuild_map(map, 24, &"four", 2)
	var world: SkirmishWorld = _create_world(map, TERRITORY_ON)
	assert_eq(world.get_capture_sites().size(), 2, "4-player capacity map places two sites")
	var contested_events: Array[Dictionary] = []
	world.capture_site_contested_changed.connect(
		func(site_id: StringName, contested: bool) -> void:
			contested_events.append({"id": site_id, "contested": contested})
	)
	var hold_pos: Vector3 = _site_pos(world, CROSSROADS)
	var p1: SkirmishUnitEntity = _unit(world, 1)
	var p2: SkirmishUnitEntity = _unit(world, 2)
	assert_not_null(p1)
	assert_not_null(p2)
	if p1 == null or p2 == null:
		return
	_place_unit(world, p1, hold_pos)
	_advance(world, 4.0)
	assert_almost_eq(world.get_site_capture_progress(CROSSROADS), 0.5, 0.01)
	_place_unit(world, p2, hold_pos + Vector3(2.0, 0.0, 0.0))
	_advance(world, 2.0)
	assert_true(world.get_site_contested(CROSSROADS), "rival team contests hold site")
	assert_eq(world.get_site_owner_team(CROSSROADS), 0, "no capture while contested")
	assert_almost_eq(world.get_site_capture_progress(CROSSROADS), 0.5, 0.01, "hold policy freezes progress")
	assert_eq(contested_events.size(), 1)
	if not contested_events.is_empty():
		assert_true(bool(contested_events[0]["contested"]))
	# Owner presence contests too: once team 1 owns it, a team 1 defender freezes team 2's push.
	_park(world, p2)
	_advance(world, 4.2)
	assert_eq(world.get_site_owner_team(CROSSROADS), 1, "team 1 completes capture after contest ends")
	assert_false(world.get_site_contested(CROSSROADS))
	assert_eq(contested_events.size(), 2, "contest clear emitted")
	_park(world, p1)
	_place_unit(world, p2, hold_pos)
	_advance(world, 4.0)
	assert_almost_eq(world.get_site_capture_progress(CROSSROADS), 0.5, 0.01)
	_place_unit(world, p1, hold_pos)
	_advance(world, 3.0)
	assert_true(world.get_site_contested(CROSSROADS), "owner defender contests enemy capture")
	assert_almost_eq(world.get_site_capture_progress(CROSSROADS), 0.5, 0.01, "progress frozen under hold")
	assert_eq(world.get_site_owner_team(CROSSROADS), 1, "defended site stays owned")
	# Decay policy site: contested progress bleeds away and clears the capturing team.
	var decay_pos: Vector3 = _site_pos(world, RIVER_FORD)
	_park(world, p1)
	_park(world, p2)
	_place_unit(world, p1, decay_pos)
	_advance(world, 4.5)
	assert_almost_eq(world.get_site_capture_progress(RIVER_FORD), 0.5, 0.01)
	_place_unit(world, p2, decay_pos)
	_advance(world, 2.0)
	assert_true(world.get_site_contested(RIVER_FORD))
	assert_almost_eq(world.get_site_capture_progress(RIVER_FORD), 0.5 - 0.12 * 2.0, 0.01,
		"decay policy bleeds progress while contested")
	_advance(world, 3.0)
	assert_almost_eq(world.get_site_capture_progress(RIVER_FORD), 0.0, 0.001, "progress bottoms out at zero")
	assert_eq(world.get_capture_site(RIVER_FORD)["capturing_team"], 0, "capturing team clears at zero")
	assert_eq(world.get_site_owner_team(RIVER_FORD), 0, "decay site remains neutral")


func test_owned_site_grants_score_and_income_trickle() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	var world: SkirmishWorld = _create_world(map, TERRITORY_ON)
	var score_events: Array[Dictionary] = []
	world.match_score_changed.connect(
		func(team_id: int, score: float) -> void: score_events.append({"team": team_id, "score": score})
	)
	var pos: Vector3 = _site_pos(world, CROSSROADS)
	var unit: SkirmishUnitEntity = _unit(world, 1)
	var worker: SkirmishUnitEntity = _unit(world, 1, &"unit.worker")
	assert_not_null(unit)
	assert_not_null(worker)
	if unit == null or worker == null:
		return
	# Three team-1 units capture the crossroads in ~8/3 s.
	_place_unit(world, unit, pos)
	_place_unit(world, worker, pos + Vector3(1.5, 0.0, 0.0))
	var extra_worker: SkirmishUnitEntity = world._spawn_unit(1, &"unit.worker", pos + Vector3(-1.5, 0.0, 0.0))
	assert_not_null(extra_worker)
	_advance(world, 3.0)
	assert_eq(world.get_site_owner_team(CROSSROADS), 1, "three units capture in ~2.7 s")
	var before: Dictionary = _resources(world, 1)
	_advance(world, 10.0)
	var mid: Dictionary = _resources(world, 1)
	assert_eq(int(mid["gold"]), int(before["gold"]) + 15, "gold trickle paid at 10 s interval")
	assert_eq(int(mid["wood"]), int(before["wood"]), "no wood income on crossroads")
	assert_eq(int(mid["stone"]), int(before["stone"]), "stone untouched")
	_advance(world, 10.0)
	var after: Dictionary = _resources(world, 1)
	assert_eq(int(after["gold"]), int(mid["gold"]) + 15, "second interval pays again")
	assert_true(world.get_team_score(1) >= 1.5 * 20.0 - 1.0, "score accrues across intervals")
	assert_true(world.get_team_score(2) == 0.0, "enemy team gets no score")
	assert_true(score_events.size() >= 2, "match_score_changed fires on score changes")
	for event: Dictionary in score_events:
		assert_eq(int(event["team"]), 1, "only owning team score events")


func test_score_threshold_never_ends_match_and_combat_elimination_ends() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	var options: Dictionary = {
		"territory_enabled": true, "match_time_limit_seconds": 900, "score_target": 10.0,
	}
	var world: SkirmishWorld = _create_world(map, options)
	var ended: Array[int] = []
	world.match_ended.connect(func(winner_id: int) -> void: ended.append(winner_id))
	var unit: SkirmishUnitEntity = _unit(world, 1)
	assert_not_null(unit)
	if unit == null:
		return
	_place_unit(world, unit, _site_pos(world, CROSSROADS))
	_advance(world, 8.0)
	assert_false(world.is_match_over(), "capture alone does not end the match")
	_advance(world, 20.0)
	assert_true(world.get_team_score(1) >= 10.0, "team score surpassed the legacy target")
	assert_false(world.is_match_over(), "reaching the score target never ends the match")
	assert_eq(ended, [] as Array[int], "no score victory emitted")
	assert_false(world.is_sudden_death(), "no sudden death")
	var pending: Dictionary = world.get_match_result()
	assert_eq(int(pending["winner_player_id"]), 0, "no winner before combat elimination")
	assert_eq(pending["reason"], &"")
	# Combat victory: destroying the enemy Town Center ends the match.
	var enemy_tc: BuildingEntity = _town_center(world, 2)
	assert_not_null(enemy_tc)
	if enemy_tc == null:
		return
	enemy_tc.get_state().apply_damage(99999.0)
	assert_true(world.is_match_over(), "combat elimination ends the match")
	assert_eq(ended, [1] as Array[int], "match_ended emitted exactly once")
	assert_eq(world.get_winner_player_id(), 1)
	assert_eq(world.get_winner_team_id(), 1)
	var result: Dictionary = world.get_match_result()
	assert_eq(int(result["winner_player_id"]), 1)
	assert_eq(int(result["winner_team_id"]), 1)
	assert_eq(result["reason"], &"town_center_destroyed")
	assert_true(float(result["team_scores"].get(1, 0.0)) >= 10.0, "territory score kept for stats")
	var frozen_elapsed: float = world.get_match_elapsed_seconds()
	var frozen_reason: StringName = result["reason"] as StringName
	_advance(world, 5.0)
	assert_eq(ended.size(), 1, "no second match_ended after finish")
	assert_almost_eq(world.get_match_elapsed_seconds(), frozen_elapsed, 0.0001, "clock stops when match ends")
	assert_eq(world.get_match_result()["reason"] as StringName, frozen_reason)


func test_legacy_time_limit_never_ends_match() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	var options: Dictionary = {
		"territory_enabled": true, "match_time_limit_seconds": 20.0, "score_target": 500.0,
	}
	var world: SkirmishWorld = _create_world(map, options)
	var warnings: Array[float] = []
	var ended: Array[int] = []
	world.match_time_warning.connect(func(remaining: float) -> void: warnings.append(remaining))
	world.match_ended.connect(func(winner_id: int) -> void: ended.append(winner_id))
	assert_almost_eq(float(world.get_territory_options()["match_time_limit_seconds"]), 0.0, 0.0001,
		"positive limit coerced to unlimited")
	var unit: SkirmishUnitEntity = _unit(world, 1)
	assert_not_null(unit)
	if unit == null:
		return
	_place_unit(world, unit, _site_pos(world, CROSSROADS))
	_advance(world, 19.0)
	assert_false(world.is_match_over(), "match still live past old 20 s limit")
	assert_almost_eq(world.get_match_time_remaining(), 0.0, 0.0001, "no countdown (unlimited sentinel)")
	assert_eq(warnings.size(), 0, "no timer warning ever fires")
	_advance(world, 25.0)
	assert_false(world.is_match_over(), "match keeps running past the legacy limit")
	assert_eq(ended, [] as Array[int], "no timer end emitted")
	assert_eq(warnings.size(), 0, "still no timer warning")
	assert_true(world.get_team_score(1) > world.get_team_score(2), "higher score keeps accruing")
	assert_true(world.get_match_elapsed_seconds() >= 44.0, "elapsed keeps counting up")
	var pending: Dictionary = world.get_match_result()
	assert_eq(int(pending["winner_player_id"]), 0)
	assert_eq(pending["reason"], &"")
	assert_almost_eq(world.get_match_time_remaining(), 0.0, 0.0001)


func test_score_ties_leads_and_captures_never_trigger_sudden_death() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	var options: Dictionary = {
		"territory_enabled": true, "match_time_limit_seconds": 10.0, "score_target": 10.0,
	}
	var world: SkirmishWorld = _create_world(map, options)
	var ended: Array[int] = []
	world.match_ended.connect(func(winner_id: int) -> void: ended.append(winner_id))
	world._territory_service.add_team_score(1, 5.0)
	world._territory_service.add_team_score(2, 5.0)
	_advance(world, 9.9)
	assert_false(world.is_match_over())
	assert_false(world.is_sudden_death(), "legacy time limit does not trigger sudden death")
	world._territory_service.add_team_score(1, 5.0)
	world._territory_service.add_team_score(2, 5.0)
	_advance(world, 0.2)
	assert_false(world.is_match_over(), "tied score target never ends the match")
	assert_false(world.is_sudden_death(), "ties never enter sudden death")
	assert_almost_eq(world.get_match_time_remaining(), 0.0, 0.0001, "unlimited sentinel")
	var pending: Dictionary = world.get_match_result()
	assert_eq(int(pending["winner_player_id"]), 0)
	assert_eq(pending["reason"], &"")
	assert_false(bool(pending["sudden_death"]))
	world._territory_service.add_team_score(2, 0.5)
	_advance(world, 0.2)
	assert_false(world.is_match_over(), "a strict score lead never ends the match")
	assert_eq(ended, [] as Array[int], "no score/sudden-death end emitted")
	assert_false(world.is_sudden_death())
	# A completed capture also never ends the match.
	var unit: SkirmishUnitEntity = _unit(world, 1)
	assert_not_null(unit)
	if unit == null:
		return
	_place_unit(world, unit, _site_pos(world, CROSSROADS))
	_advance(world, 9.0)
	assert_eq(world.get_site_owner_team(CROSSROADS), 1, "capture completes")
	assert_false(world.is_match_over(), "completed capture never ends the match")
	assert_eq(ended, [] as Array[int])
	assert_eq(world.get_match_result()["reason"], &"")


func test_town_center_destruction_still_wins_with_territory_enabled() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	var world: SkirmishWorld = _create_world(map, TERRITORY_ON)
	var ended: Array[int] = []
	world.match_ended.connect(func(winner_id: int) -> void: ended.append(winner_id))
	_advance(world, 3.0)
	var enemy_tc: BuildingEntity = _town_center(world, 2)
	assert_not_null(enemy_tc)
	if enemy_tc == null:
		return
	enemy_tc.get_state().apply_damage(99999.0)
	assert_true(world.is_match_over(), "town center destruction still ends legacy match")
	assert_eq(ended, [1] as Array[int], "match_ended emitted exactly once")
	var result: Dictionary = world.get_match_result()
	assert_eq(int(result["winner_player_id"]), 1)
	assert_eq(int(result["winner_team_id"]), 1)
	assert_eq(result["reason"], &"town_center_destroyed")
	assert_true(float(result["elapsed_seconds"]) >= 2.9, "elapsed recorded on destruction")
	assert_eq(typeof(result["team_scores"]), TYPE_DICTIONARY, "team_scores present in result")
	var elapsed: float = world.get_match_elapsed_seconds()
	_advance(world, 15.0)
	assert_eq(ended.size(), 1, "no double end after destruction")
	assert_almost_eq(world.get_match_elapsed_seconds(), elapsed, 0.0001, "clock stops at destruction")
	assert_eq(world.get_match_result()["reason"], &"town_center_destroyed")


func test_eight_player_map_places_four_capture_sites() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	await _rebuild_map(map, 31, &"eight", 8)
	var roster: MatchRoster = MatchRoster.create_default(8, &"eight", 31, &"ffa")
	var world: SkirmishWorld = _create_world(map, TERRITORY_ON, roster)
	assert_eq(world.get_active_player_ids().size(), 8)
	var sites: Array[Dictionary] = world.get_capture_sites()
	assert_eq(sites.size(), 4, "8-player map places four capture sites")
	var ids: Array[StringName] = []
	for site: Dictionary in sites:
		ids.append(site["site_id"] as StringName)
	assert_eq(ids, [CROSSROADS, RIVER_FORD, OLD_WATCH, &"site.gold_pass"] as Array[StringName],
		"four deterministic site definitions placed in order")


func test_two_v_two_team_sharing_contest_and_shared_income() -> void:
	var map: TestValleyMap = await _spawn_map()
	if map == null:
		return
	await _rebuild_map(map, 24, &"four", 4)
	var roster: MatchRoster = MatchRoster.create_default(4, &"four", 24, &"two_teams")
	var world: SkirmishWorld = _create_world(map, TERRITORY_ON, roster)
	assert_eq(world.get_active_player_ids(), [1, 2, 3, 4] as Array[int])
	assert_eq(world.get_player_team(1), 1)
	assert_eq(world.get_player_team(3), 1)
	assert_eq(world.get_player_team(2), 2)
	assert_eq(world.get_player_team(4), 2)
	var sites: Array[Dictionary] = world.get_capture_sites()
	assert_eq(sites.size(), 2, "4-player map places two sites")
	var p1: SkirmishUnitEntity = _unit(world, 1)
	var p2: SkirmishUnitEntity = _unit(world, 2)
	var p3: SkirmishUnitEntity = _unit(world, 3)
	var p4: SkirmishUnitEntity = _unit(world, 4)
	assert_not_null(p1)
	assert_not_null(p2)
	assert_not_null(p3)
	assert_not_null(p4)
	if p1 == null or p2 == null or p3 == null or p4 == null:
		return
	var pos: Vector3 = _site_pos(world, CROSSROADS)
	_place_unit(world, p1, pos + Vector3(1.0, 0.0, 0.0))
	_place_unit(world, p3, pos + Vector3(-1.0, 0.0, 0.0))
	_advance(world, 4.2)
	assert_eq(world.get_site_owner_team(CROSSROADS), 1, "allied units capture together (2x speed)")
	assert_true(world.get_team_score(1) >= 0.0)
	var gold_before: Dictionary = {}
	for player_id: int in [1, 2, 3, 4]:
		gold_before[player_id] = int(_resources(world, player_id)["gold"])
	_advance(world, 10.0)
	assert_eq(int(_resources(world, 1)["gold"]), int(gold_before[1]) + 15, "team member 1 receives income")
	assert_eq(int(_resources(world, 3)["gold"]), int(gold_before[3]) + 15, "ally member 3 receives income")
	assert_eq(int(_resources(world, 2)["gold"]), int(gold_before[2]), "enemy 2 receives no income")
	assert_eq(int(_resources(world, 4)["gold"]), int(gold_before[4]), "enemy 4 receives no income")
	assert_true(world.get_team_score(1) > 10.0, "team 1 shares one score total")
	# Hostile teams contest river ford: team 2 pushes, team 1 arrives to contest.
	_park(world, p1)
	_park(world, p3)
	var ford: Vector3 = _site_pos(world, RIVER_FORD)
	_place_unit(world, p2, ford)
	_place_unit(world, p4, ford + Vector3(2.0, 0.0, 0.0))
	_advance(world, 4.0)
	assert_eq(world.get_site_owner_team(RIVER_FORD), 0, "river ford not yet captured by team 2")
	assert_eq(world.get_capture_site(RIVER_FORD)["capturing_team"], 2)
	var progress_before: float = world.get_site_capture_progress(RIVER_FORD)
	assert_true(progress_before > 0.5, "allied team 2 units push together")
	_place_unit(world, p3, ford + Vector3(-1.5, 0.0, 0.0))
	_advance(world, 1.0)
	assert_true(world.get_site_contested(RIVER_FORD), "hostile team 1 contests river ford")
	assert_true(world.get_site_capture_progress(RIVER_FORD) < progress_before,
		"decay policy bleeds contested progress")
	_park(world, p2)
	_park(world, p4)
	_place_unit(world, p3, ford)
	_advance(world, 9.2)
	assert_eq(world.get_site_owner_team(RIVER_FORD), 1, "ally 3 captures for team 1")
	assert_false(world.is_match_over())
