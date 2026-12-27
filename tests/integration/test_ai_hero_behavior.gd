extends "res://tests/framework/test_case.gd"
## Headless integration tests for nation-hero handling in SkirmishAiController:
## opening defensive posture, profile-independent release rule, home-incursion
## defense, escorted commitment, passive-player opening safety and determinism.

const PLAYER: int = 1
const ENEMY: int = 2
const HEROES_ON: Dictionary = {"heroes_enabled": true}


func before_each() -> void:
	EventBus.reset()


func after_each() -> void:
	EventBus.reset()


func _make_hero_world(ai_enabled: bool = true) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "TestAiHeroWorld"
	add_root_node(world)
	world.configure(map, {}, HEROES_ON)
	world.set_ai_enabled(ai_enabled)
	world.start_match()
	world.set_physics_process(false)
	return world


func _advance(world: SkirmishWorld, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice


func _planar(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _player_starting_health(world: SkirmishWorld) -> Dictionary:
	var health: Dictionary = {}
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		health[unit.entity_id] = unit.get_health()
	for building: BuildingEntity in world.get_buildings(PLAYER):
		health[building.entity_id] = building.get_health()
	return health


func _health_unchanged(world: SkirmishWorld, snapshot: Dictionary) -> bool:
	for raw_id: Variant in snapshot.keys():
		var entity_id: int = int(raw_id)
		var expected: float = float(snapshot[raw_id])
		var entity: Node3D = world.get_entity_by_id(entity_id)
		if entity == null or not is_instance_valid(entity):
			return false
		var current: float = float(entity.call("get_health"))
		if absf(current - expected) > 0.001:
			return false
	return true


func _living_ai_army(world: SkirmishWorld, ai: SkirmishAiController) -> Array[int]:
	return ai._army_fighter_ids()


func test_release_rule_boundaries_and_all_profiles() -> void:
	var min_time: float = SkirmishAiController.HERO_RELEASE_MIN_SECONDS
	var min_age: int = SkirmishAiController.HERO_RELEASE_MIN_AGE_ORDER
	var min_escorts: int = SkirmishAiController.HERO_RELEASE_MIN_ESCORTS
	assert_greater(min_time, 0.0)
	assert_greater(min_age, 1, "Feudal order or later is required")
	assert_greater(min_escorts, 1, "hero is never released as a lone unit")
	assert_false(SkirmishAiController.is_hero_release_allowed(0.0, 4, 99, false), "t=0 never releases the hero")
	assert_false(SkirmishAiController.is_hero_release_allowed(min_time - 0.1, min_age, min_escorts, false), "time threshold")
	assert_false(SkirmishAiController.is_hero_release_allowed(min_time, min_age - 1, min_escorts, false), "age threshold")
	assert_false(SkirmishAiController.is_hero_release_allowed(min_time, min_age, min_escorts - 1, false), "escort threshold")
	assert_false(SkirmishAiController.is_hero_release_allowed(min_time, min_age, min_escorts, true), "home threat blocks release")
	assert_true(SkirmishAiController.is_hero_release_allowed(min_time, min_age, min_escorts, false), "all conditions met")
	var profiles: Dictionary = AiProfileDefinition.load_profiles()
	assert_eq(profiles.size(), 5)
	for profile_id: Variant in profiles.keys():
		var profile: AiProfileDefinition = profiles[profile_id] as AiProfileDefinition
		assert_not_null(profile)
		# Even the aggressive rusher cannot send its hero alone at match start.
		assert_false(
			SkirmishAiController.is_hero_release_allowed(0.0, 4, 99, false),
			"%s: no lone hero rush at t=0" % String(profile.profile_id)
		)
		assert_false(
			SkirmishAiController.is_hero_release_allowed(min_time, 4, 1, false),
			"%s: single escort cannot release the hero" % String(profile.profile_id)
		)
		assert_true(
			profile.attack_timings.is_empty() or profile.attack_timings[0] >= 0.0,
			"%s timings stay data-driven" % String(profile.profile_id)
		)


func test_opening_hero_holds_home_post_and_spares_passive_player() -> void:
	var world: SkirmishWorld = await _make_hero_world(true)
	var ai: SkirmishAiController = world.get_ai_controller(ENEMY)
	assert_not_null(ai)
	var hero: SkirmishUnitEntity = world.get_hero_unit(ENEMY)
	assert_not_null(hero, "AI nation hero spawns in hero mode")
	if hero == null or ai == null:
		return
	var player_snapshot: Dictionary = _player_starting_health(world)
	var post: Vector3 = ai.get_hero_defense_post_position()
	var enemy_spawn: Vector3 = world._spawn_position_for_player(PLAYER)
	assert_true(ai._hero_unit_ids().has(hero.entity_id), "hero is identified separately from the army")
	assert_false(ai._should_commit_hero_to_attack(), "hero starts in defensive posture")
	assert_false(SkirmishAiController.is_hero_release_allowed(0.0, 4, 99, false))
	var max_post_distance: float = 0.0
	var min_player_distance: float = INF
	var t: float = 0.0
	while t < 180.0 and not world.is_match_over():
		world.advance(0.1)
		t += 0.1
		var living_hero: SkirmishUnitEntity = world.get_hero_unit(ENEMY)
		assert_not_null(living_hero, "AI hero stays alive during the opening")
		if living_hero == null:
			break
		var dpost: float = _planar(living_hero.global_position, post)
		max_post_distance = maxf(max_post_distance, dpost)
		min_player_distance = minf(min_player_distance, _planar(living_hero.global_position, enemy_spawn))
		assert_true(dpost <= 6.0, "hero holds near its base post at t=%.1f (%.2f m)" % [t, dpost])
		assert_true(
			living_hero.get_task() != SkirmishUnitEntity.TASK_ATTACK,
			"opening hero never receives an attack order (t=%.1f)" % t
		)
		assert_true(
			_health_unchanged(world, player_snapshot),
			"passive player starting units/hero/base take no damage at t=%.1f" % t
		)
	assert_true(max_post_distance <= 6.0, "hero never leaves its defensive post in the opening")
	assert_greater(min_player_distance, 20.0, "hero never approaches the enemy start in the opening")
	assert_true(_health_unchanged(world, player_snapshot), "player took no damage in the first 180 s")
	assert_false(ai._should_commit_hero_to_attack(), "hero is still held before escorts are ready")


func test_opening_hero_defends_home_against_early_incursion() -> void:
	var world: SkirmishWorld = await _make_hero_world(true)
	var ai: SkirmishAiController = world.get_ai_controller(ENEMY)
	assert_not_null(ai)
	if ai == null:
		return
	_advance(world, 15.0)
	var hero: SkirmishUnitEntity = world.get_hero_unit(ENEMY)
	assert_not_null(hero)
	if hero == null:
		return
	var player_snapshot: Dictionary = _player_starting_health(world).duplicate()
	# Remove the player's own base snapshot comparison only for incursion spot;
	# the player's starting units/hero/base must still take no damage.
	var post: Vector3 = ai.get_hero_defense_post_position()
	var intruder_spot: Vector3 = post + Vector3(-6.0, 0.0, 0.0)
	var intruder: SkirmishUnitEntity = world._spawn_unit(
		PLAYER, &"unit.militia", intruder_spot
	) as SkirmishUnitEntity
	assert_not_null(intruder, "hostile incursion unit spawns near the AI base")
	if intruder == null:
		return
	# Exclude the spawned intruder from the player health snapshot comparison.
	player_snapshot.erase(intruder.entity_id)
	var max_hero_post_distance: float = 0.0
	var engaged: bool = false
	var t: float = 0.0
	while t < 25.0 and not world.is_match_over():
		world.advance(0.1)
		t += 0.1
		var living_hero: SkirmishUnitEntity = world.get_hero_unit(ENEMY)
		if living_hero == null:
			break
		max_hero_post_distance = maxf(
			max_hero_post_distance, _planar(living_hero.global_position, post)
		)
		if living_hero.get_task() == SkirmishUnitEntity.TASK_ATTACK:
			engaged = true
		if not intruder.is_alive():
			break
	assert_true(engaged, "hero actively engages the home incursion")
	assert_false(intruder.is_alive(), "hero defeats the early incursion")
	assert_less_equal(
		max_hero_post_distance, SkirmishAiController.HERO_DEFENSE_LEASH_RADIUS + 1.5,
		"hero never chases beyond the home defensive leash"
	)
	# After the incursion is cleared the hero returns to its defensive post.
	_advance(world, 15.0)
	var returned: SkirmishUnitEntity = world.get_hero_unit(ENEMY)
	assert_not_null(returned)
	if returned != null:
		assert_true(
			_planar(returned.global_position, post) <= 4.0,
			"hero returns to its home post after defending"
		)
		assert_true(returned.get_task() != SkirmishUnitEntity.TASK_ATTACK)
	assert_true(_health_unchanged(world, player_snapshot), "incursion did not damage the passive player")


func test_hero_never_forms_a_lone_survivor_attack_wave() -> void:
	var world: SkirmishWorld = await _make_hero_world(true)
	var ai: SkirmishAiController = world.get_ai_controller(ENEMY)
	assert_not_null(ai)
	if ai == null:
		return
	_advance(world, 11.5)
	var hero: SkirmishUnitEntity = world.get_hero_unit(ENEMY)
	assert_not_null(hero)
	if hero == null:
		return
	# Remove every non-hero fighter and every worker (leaving the Town Center
	# alive) so the legacy endgame lone-survivor fallback would try to commit
	# the last unit; the hero must still be excluded.
	for unit: SkirmishUnitEntity in world.get_units(ENEMY):
		if unit.entity_id != hero.entity_id:
			world._apply_damage_to_entity(unit, 100000.0)
	assert_true(world.is_match_started() and not world.is_match_over(), "match stays live")
	assert_eq(ai._own_workers().size(), 0, "no workers remain")
	assert_eq(ai._army_fighter_ids().size(), 0, "only the hero remains")
	assert_eq(ai._count_fighters(), 0, "hero does not count as trained army")
	ai._run_attack_step()
	assert_true(
		hero.get_task() != SkirmishUnitEntity.TASK_ATTACK,
		"hero is never ordered to attack as a lone survivor"
	)


func test_released_hero_commits_with_escort_and_never_alone_or_ahead() -> void:
	var world: SkirmishWorld = await _make_hero_world(true)
	var ai: SkirmishAiController = world.get_ai_controller(ENEMY)
	assert_not_null(ai)
	if ai == null:
		return
	var post: Vector3 = ai.get_hero_defense_post_position()
	var t: float = 0.0
	# Advance naturally until the age/time gates are met (deterministic pacing).
	while t < 300.0 and not world.is_match_over():
		if ai._elapsed >= SkirmishAiController.HERO_RELEASE_MIN_SECONDS and ai._own_age_order() >= SkirmishAiController.HERO_RELEASE_MIN_AGE_ORDER:
			break
		world.advance(0.1)
		t += 0.1
	assert_true(ai._elapsed >= SkirmishAiController.HERO_RELEASE_MIN_SECONDS, "time gate reached")
	assert_true(ai._own_age_order() >= SkirmishAiController.HERO_RELEASE_MIN_AGE_ORDER, "age gate reached")
	assert_false(ai._should_commit_hero_to_attack(), "still held while under escort strength")
	var hero: SkirmishUnitEntity = world.get_hero_unit(ENEMY)
	assert_not_null(hero)
	if hero == null:
		return
	# Add deterministic escorts beside the hero until the minimum is reached.
	var spawn_offsets: Array[Vector3] = [
		Vector3(2.5, 0.0, 0.0), Vector3(0.0, 0.0, 2.5), Vector3(2.5, 0.0, 2.5),
	]
	var spawned: int = 0
	while ai._army_fighter_ids().size() < SkirmishAiController.HERO_RELEASE_MIN_ESCORTS and spawned < spawn_offsets.size():
		var extra: SkirmishUnitEntity = world._spawn_unit(
			ENEMY, &"unit.militia", post + spawn_offsets[spawned]
		) as SkirmishUnitEntity
		assert_not_null(extra)
		spawned += 1
	assert_true(
		ai._army_fighter_ids().size() >= SkirmishAiController.HERO_RELEASE_MIN_ESCORTS,
		"minimum escorts assembled"
	)
	_advance(world, 1.5)
	assert_true(ai._should_commit_hero_to_attack(), "release rule opens once time/age/escorts are met")
	var max_post_distance: float = 0.0
	var saw_escorted_attack: bool = false
	var elapsed_after: float = 0.0
	while elapsed_after < 32.0 and not world.is_match_over():
		world.advance(0.1)
		elapsed_after += 0.1
		var living_hero: SkirmishUnitEntity = world.get_hero_unit(ENEMY)
		assert_not_null(living_hero)
		if living_hero == null:
			break
		var army_ids: Array[int] = ai._army_fighter_ids()
		max_post_distance = maxf(max_post_distance, _planar(living_hero.global_position, post))
		if living_hero.get_task() == SkirmishUnitEntity.TASK_ATTACK:
			var target_id: int = living_hero.get_task_target_id()
			var escorted_on_target: bool = false
			for army_id: int in army_ids:
				var ally: SkirmishUnitEntity = world.get_unit_by_id(army_id)
				if ally != null and ally.get_task() == SkirmishUnitEntity.TASK_ATTACK and ally.get_task_target_id() == target_id:
					escorted_on_target = true
					break
			assert_true(
				escorted_on_target and army_ids.size() >= 1,
				"hero attack order always shares its target with at least one army unit (t=%.1f)" % elapsed_after
			)
			if escorted_on_target:
				saw_escorted_attack = true
		if ai._should_commit_hero_to_attack(army_ids):
			assert_true(army_ids.size() >= 1, "committed hero always has living escorts")
			var centroid: Vector3 = ai._fighters_centroid(army_ids)
			var separation: float = _planar(living_hero.global_position, centroid)
			assert_true(
				separation <= SkirmishAiController.HERO_ESCORT_JOIN_RADIUS + 2.0,
				"hero stays with the army while released (sep %.2f m)" % separation
			)
			var target: Node3D = world.get_entity_by_id(ai._attack_last_target_id)
			if target != null and is_instance_valid(target):
				var hero_dist: float = _planar(living_hero.global_position, target.global_position)
				var army_dist: float = _planar(centroid, target.global_position)
				assert_true(
					army_dist - hero_dist <= SkirmishAiController.HERO_AHEAD_MARGIN + 2.0,
					"released hero never runs ahead of the army"
				)
	assert_true(saw_escorted_attack, "released hero attacks alongside the army")
	assert_greater(max_post_distance, 8.0, "released hero leaves the defensive post with the wave")


func test_hero_returns_to_defend_when_wave_regroups() -> void:
	var world: SkirmishWorld = await _make_hero_world(true)
	var ai: SkirmishAiController = world.get_ai_controller(ENEMY)
	assert_not_null(ai)
	if ai == null:
		return
	var t: float = 0.0
	while t < 300.0 and not world.is_match_over():
		if ai._elapsed >= SkirmishAiController.HERO_RELEASE_MIN_SECONDS and ai._own_age_order() >= SkirmishAiController.HERO_RELEASE_MIN_AGE_ORDER:
			break
		world.advance(0.1)
		t += 0.1
	var post: Vector3 = ai.get_hero_defense_post_position()
	var spawn_offsets: Array[Vector3] = [
		Vector3(2.5, 0.0, 0.0), Vector3(0.0, 0.0, 2.5), Vector3(2.5, 0.0, 2.5),
	]
	var spawned: int = 0
	while ai._army_fighter_ids().size() < SkirmishAiController.HERO_RELEASE_MIN_ESCORTS and spawned < spawn_offsets.size():
		world._spawn_unit(ENEMY, &"unit.militia", post + spawn_offsets[spawned])
		spawned += 1
	_advance(world, 1.5)
	assert_true(ai._should_commit_hero_to_attack(), "hero released with escorts")
	# Cut the wave down below escort strength (regroup/retreat situation).
	var escorts: Array[int] = ai._army_fighter_ids()
	for index: int in range(1, escorts.size()):
		var unit: SkirmishUnitEntity = world.get_unit_by_id(escorts[index])
		if unit != null:
			world._apply_damage_to_entity(unit, 100000.0)
	assert_true(ai._army_fighter_ids().size() < SkirmishAiController.HERO_RELEASE_MIN_ESCORTS)
	_advance(world, 2.5)
	var hero: SkirmishUnitEntity = world.get_hero_unit(ENEMY)
	assert_not_null(hero)
	if hero != null:
		assert_false(ai._should_commit_hero_to_attack(), "release closes when escorts are lost")
		var task: StringName = hero.get_task()
		var returning: bool = (
			_planar(hero.global_position, post) <= SkirmishAiController.HERO_DEFENSE_HOLD_RADIUS + 0.5
			or (task == SkirmishUnitEntity.TASK_MOVE and _planar(hero.get_move_target(), post) <= 1.0)
		)
		assert_true(returning, "hero returns to its defensive post on regroup/retreat")
		assert_true(task != SkirmishUnitEntity.TASK_ATTACK, "recalled hero stops attacking")


func test_passive_player_opening_safe_then_ai_army_attacks_later() -> void:
	var world: SkirmishWorld = await _make_hero_world(true)
	var ai: SkirmishAiController = world.get_ai_controller(ENEMY)
	assert_not_null(ai)
	if ai == null:
		return
	var player_snapshot: Dictionary = _player_starting_health(world)
	var player_positions: Dictionary = {}
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		player_positions[unit.entity_id] = unit.global_position
	for building: BuildingEntity in world.get_buildings(PLAYER):
		player_positions[building.entity_id] = building.global_position
	var post: Vector3 = ai.get_hero_defense_post_position()
	var t: float = 0.0
	while t < 180.0 and not world.is_match_over():
		world.advance(0.1)
		t += 0.1
		assert_true(_health_unchanged(world, player_snapshot), "no player damage in first 180 s (t=%.1f)" % t)
		var opening_hero: SkirmishUnitEntity = world.get_hero_unit(ENEMY)
		if opening_hero != null:
			assert_true(_planar(opening_hero.global_position, post) <= 6.0, "AI hero stays at home post in opening")
			assert_true(opening_hero.get_task() != SkirmishUnitEntity.TASK_ATTACK, "opening hero deals no attack order")
	# Continue until a passive player entity takes damage from the AI army.
	var damaged_id: int = 0
	var damaged_position: Vector3 = Vector3.ZERO
	while t < 600.0 and not world.is_match_over() and damaged_id == 0:
		world.advance(0.1)
		t += 0.1
		for raw_id: Variant in player_snapshot.keys():
			var entity_id: int = int(raw_id)
			var entity: Node3D = world.get_entity_by_id(entity_id)
			if entity == null or not is_instance_valid(entity):
				damaged_id = entity_id
				damaged_position = player_positions.get(entity_id, post) as Vector3
				break
			var current: float = float(entity.call("get_health"))
			if current < float(player_snapshot[raw_id]) - 0.001:
				damaged_id = entity_id
				damaged_position = (entity as Node3D).global_position
				break
	assert_true(damaged_id > 0, "AI eventually attacks the passive player after the opening")
	assert_greater(t, 180.0, "first player damage happens after the opening window")
	if damaged_id > 0:
		var army_near: int = 0
		for raw_army_id: Variant in ai._army_fighter_ids():
			var fighter: SkirmishUnitEntity = world.get_unit_by_id(int(raw_army_id))
			if fighter == null or not fighter.is_alive():
				continue
			var distance: float = _planar(fighter.global_position, damaged_position)
			var task_attacking: bool = fighter.get_task() == SkirmishUnitEntity.TASK_ATTACK
			if distance <= 14.0 or task_attacking:
				army_near += 1
		assert_true(army_near >= 1, "damage comes from at least one non-hero AI army unit")
		var hero_now: SkirmishUnitEntity = world.get_hero_unit(ENEMY)
		if hero_now != null and _planar(hero_now.global_position, post) > 8.0:
			var living_army: Array[int] = ai._army_fighter_ids()
			assert_true(living_army.size() >= 1, "any deployed AI hero still has army escorts")
	assert_true(world.is_match_over() or t < 600.0, "simulation reached the later attack within 600 s")


func test_ai_hero_opening_simulation_is_deterministic() -> void:
	var snapshots: Array[Dictionary] = []
	for run_index: int in range(2):
		var world: SkirmishWorld = await _make_hero_world(true)
		var ai: SkirmishAiController = world.get_ai_controller(ENEMY)
		assert_not_null(ai)
		if ai == null:
			return
		var t: float = 0.0
		while t < 120.0 and not world.is_match_over():
			world.advance(0.1)
			t += 0.1
		var hero: SkirmishUnitEntity = world.get_hero_unit(ENEMY)
		assert_not_null(hero)
		if hero == null:
			return
		snapshots.append({
			"hero_pos": hero.global_position,
			"hero_task": hero.get_task(),
			"hero_target": hero.get_task_target_id(),
			"resources": world.get_player_resources(ENEMY),
			"age": ai._own_age_order(),
			"army": ai._army_fighter_ids().size(),
			"hero_post": ai.get_hero_defense_post_position(),
			"player_health": _player_starting_health(world),
		})
	assert_eq(snapshots.size(), 2)
	if snapshots.size() == 2:
		assert_eq(snapshots[0]["hero_pos"], snapshots[1]["hero_pos"], "deterministic hero position")
		assert_eq(snapshots[0]["hero_task"], snapshots[1]["hero_task"], "deterministic hero task")
		assert_eq(snapshots[0]["hero_target"], snapshots[1]["hero_target"], "deterministic hero target")
		assert_eq(snapshots[0]["resources"], snapshots[1]["resources"], "deterministic AI economy")
		assert_eq(snapshots[0]["age"], snapshots[1]["age"], "deterministic age pacing")
		assert_eq(snapshots[0]["army"], snapshots[1]["army"], "deterministic army count")
		assert_eq(snapshots[0]["hero_post"], snapshots[1]["hero_post"], "deterministic defensive post")
		assert_eq(snapshots[0]["player_health"], snapshots[1]["player_health"], "deterministic passive player state")

