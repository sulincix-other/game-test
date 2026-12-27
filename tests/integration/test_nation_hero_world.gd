extends "res://tests/framework/test_case.gd"
## Headless integration tests for nation heroes in SkirmishWorld: spawn,
## third-person move/attack input APIs, hero respawn, fog vision and legacy
## compatibility when heroes are disabled (default).

const PLAYER: int = 1
const ENEMY: int = 2
const HEROES_ON: Dictionary = {"heroes_enabled": true}


func before_each() -> void:
	EventBus.reset()


func after_each() -> void:
	EventBus.reset()


func _make_map() -> TestValleyMap:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	return map


func _create_world(
	nations: Dictionary = {}, options: Dictionary = HEROES_ON, start: bool = true
) -> SkirmishWorld:
	var map: TestValleyMap = await _make_map()
	var world := SkirmishWorld.new()
	world.name = "TestNationHeroWorld"
	add_root_node(world)
	world.configure(map, nations, options)
	world.set_ai_enabled(false)
	if start:
		world.start_match()
	world.set_physics_process(false)
	return world


func _advance(world: SkirmishWorld, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice


func test_heroes_are_off_by_default_so_legacy_worlds_are_unchanged() -> void:
	var world: SkirmishWorld = await _create_world({}, {})
	assert_false(world.is_heroes_enabled(), "heroes are opt-in")
	assert_null(world.get_hero_unit(PLAYER))
	assert_eq(world.get_units(PLAYER).size(), 3, "legacy starting force stays 2 workers + 1 militia")
	assert_almost_eq(world.get_hero_respawn_remaining(PLAYER), 0.0, 0.0001)
	assert_null(world.get_hero_unit(ENEMY))


func test_each_nation_spawns_its_own_hero_at_start() -> void:
	var expected: Dictionary = {
		&"nation.aurelith": "Aurelith Dawnmarshal",
		&"nation.ironvale": "Ironvale Warden",
		&"nation.thornwood": "Thornwood Huntmaster",
		&"nation.dunescar": "Dunescar Sandblade",
	}
	for nation_id: StringName in expected.keys():
		var world: SkirmishWorld = await _create_world({PLAYER: nation_id, ENEMY: &"nation.ironvale"})
		assert_true(world.is_heroes_enabled())
		var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
		assert_not_null(hero, "%s hero spawns" % String(nation_id))
		if hero == null:
			continue
		assert_eq(hero.get_display_name(), String(expected[nation_id]), "hero belongs to the player's nation")
		assert_true(world.is_hero_unit(hero))
		assert_eq(StringName(hero.get_meta(&"hero_id", &"")), world.get_player_hero_definition(PLAYER).hero_id)
		assert_eq(hero.owner_player_id, PLAYER)
		assert_true(hero.is_alive())
		assert_true(world.get_selectables().has(hero), "hero is selectable like any unit")
		assert_eq(world.get_units(PLAYER).size(), 4, "starting force + hero")
		var spawn: Vector3 = world._spawn_position_for_player(PLAYER) as Vector3
		var distance: float = Vector2(hero.global_position.x - spawn.x, hero.global_position.z - spawn.z).length()
		assert_true(distance < 6.0, "hero spawns beside the camp (%.2f m)" % distance)
		assert_eq(hero.get_meta(&"is_hero", false), true)
		var enemy_hero: SkirmishUnitEntity = world.get_hero_unit(ENEMY)
		assert_not_null(enemy_hero, "enemy nation hero spawns too")
		if enemy_hero != null:
			assert_eq(enemy_hero.get_display_name(), "Ironvale Warden")
			assert_true(enemy_hero.entity_id != hero.entity_id)


func test_hero_costs_no_population_and_receives_nation_modifiers() -> void:
	var world: SkirmishWorld = await _create_world({PLAYER: &"nation.ironvale", ENEMY: &"nation.aurelith"})
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	if hero == null:
		return
	assert_eq(hero.definition.population_cost, 0, "hero is free of population cost")
	assert_eq(hero.get_task(), SkirmishUnitEntity.TASK_IDLE)
	# Ironvale: +10% melee damage; hero damage type blunt (melee school).
	var base_damage: float = world.get_player_hero_definition(PLAYER).attack_damage
	assert_almost_eq(hero.get_attack_damage(), base_damage, 0.001, "base damage is definition-driven")
	assert_almost_eq(
		world.get_nation_unit_damage_multiplier(PLAYER, hero.definition), 1.1, 0.001,
		"nation melee bonus applies to the melee hero"
	)


func test_hero_move_input_moves_validates_and_clamps() -> void:
	var world: SkirmishWorld = await _create_world({PLAYER: &"nation.aurelith", ENEMY: &"nation.ironvale"})
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	if hero == null:
		return
	var hero_id: int = hero.entity_id
	var start: Vector3 = hero.global_position
	var moved: bool = world.request_hero_move_input(PLAYER, hero_id, Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0), 0.1)
	assert_true(moved, "valid hero move input is accepted")
	var expected_step: float = hero.get_move_speed() * 0.1
	var dx: float = hero.global_position.x - start.x
	assert_almost_eq(dx, expected_step, 0.02, "hero steps speed * delta along +X")
	assert_almost_eq(hero.global_position.z, start.z, 0.001)
	assert_almost_eq(hero.rotation.y, 0.0, 0.001, "hero faces the camera look direction (+Z)")
	assert_true(hero.is_moving(), "walking flag set for animation")

	# Sprint multiplies the step distance.
	var before_sprint: Vector3 = hero.global_position
	world.request_hero_move_input(PLAYER, hero_id, Vector3(0.0, 0.0, -1.0), Vector3(0.0, 0.0, 1.0), 0.1, true)
	var sprint_dz: float = before_sprint.z - hero.global_position.z
	assert_almost_eq(sprint_dz, expected_step * SkirmishHeroRules.HERO_SPRINT_MULTIPLIER, 0.03, "sprint step is 1.35x")
	assert_almost_eq(hero.rotation.y, 0.0, 0.001, "strafe keeps facing the look direction")

	# Zero input stops walking and turns with the look direction.
	assert_true(world.request_hero_move_input(PLAYER, hero_id, Vector3.ZERO, Vector3(-1.0, 0.0, 0.0), 0.1))
	assert_false(hero.is_moving(), "releasing movement stops the walk")
	assert_almost_eq(hero.rotation.y, -PI * 0.5, 0.001, "idle hero faces look direction")

	# Oversized deltas are clamped to a single 0.1 s step (no teleporting).
	var before_clamp: Vector3 = hero.global_position
	assert_true(world.request_hero_move_input(PLAYER, hero_id, Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0), 5.0))
	var clamped_dx: float = hero.global_position.x - before_clamp.x
	assert_almost_eq(clamped_dx, expected_step, 0.02, "input delta is clamped to 0.1 s")

	# Validation failures never move the hero.
	var guard_position: Vector3 = hero.global_position
	assert_false(world.request_hero_move_input(ENEMY, hero_id, Vector3(1.0, 0.0, 0.0), Vector3.ZERO, 0.1), "other player rejected")
	var worker: SkirmishUnitEntity = null
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if unit.is_worker():
			worker = unit
			break
	assert_not_null(worker)
	if worker != null:
		assert_false(world.request_hero_move_input(PLAYER, worker.entity_id, Vector3(1.0, 0.0, 0.0), Vector3.ZERO, 0.1), "non-hero unit rejected")
	assert_false(world.request_hero_move_input(PLAYER, hero_id, Vector3(1.0, 0.0, 0.0), Vector3.ZERO, 0.0), "zero delta rejected")
	assert_false(world.request_hero_move_input(PLAYER, hero_id, Vector3(1.0, 0.0, 0.0), Vector3.ZERO, NAN), "NaN delta rejected")
	assert_true(hero.global_position.is_equal_approx(guard_position), "invalid input leaves the hero untouched")


func test_hero_attack_targeting_respects_aim_reach_and_damage_pipeline() -> void:
	var world: SkirmishWorld = await _create_world({PLAYER: &"nation.ironvale", ENEMY: &"nation.aurelith"})
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	if hero == null:
		return
	var forward := Vector3(0.0, 0.0, 1.0)
	assert_eq(world.find_hero_attack_target(PLAYER, hero.entity_id, forward), 0, "no target in reach yet")
	var near: SkirmishUnitEntity = world._spawn_unit(ENEMY, &"unit.militia", hero.global_position + Vector3(0.0, 0.0, 2.0)) as SkirmishUnitEntity
	var behind: SkirmishUnitEntity = world._spawn_unit(ENEMY, &"unit.militia", hero.global_position + Vector3(0.0, 0.0, -1.2)) as SkirmishUnitEntity
	assert_not_null(near)
	assert_not_null(behind)
	var target_id: int = world.find_hero_attack_target(PLAYER, hero.entity_id, forward)
	assert_eq(target_id, near.entity_id, "target in the aim cone beats a closer target behind")
	assert_eq(world.find_hero_attack_target(PLAYER, hero.entity_id, -forward), behind.entity_id, "turning around selects the other target")
	assert_false(world.request_hero_attack(ENEMY, hero.entity_id, near.entity_id), "enemy cannot order the hero")
	assert_false(world.request_hero_attack(PLAYER, behind.entity_id, near.entity_id), "non-hero cannot use the hero attack request")
	assert_true(world.request_hero_attack(PLAYER, hero.entity_id, near.entity_id), "valid hero attack accepted")
	var health_before: float = near.get_health()
	_advance(world, 2.2, 0.05)
	assert_greater(health_before - near.get_health(), 0.0, "hero damage flows through the normal attack tick")
	# Moving cancels the attack task so third-person control always has priority.
	world.request_hero_move_input(PLAYER, hero.entity_id, Vector3(1.0, 0.0, 0.0), Vector3(1.0, 0.0, 0.0), 0.1)
	assert_eq(hero.get_task(), SkirmishUnitEntity.TASK_IDLE, "moving clears the attack order")


func test_hero_vision_reveals_fog_and_hidden_targets_are_not_attackable() -> void:
	var options: Dictionary = {
		"heroes_enabled": true,
		"fog_of_war_enabled": true,
		"fog_start_explored": false,
	}
	var world: SkirmishWorld = await _create_world({PLAYER: &"nation.thornwood", ENEMY: &"nation.aurelith"}, options)
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	if hero == null:
		return
	assert_almost_eq(world.get_entity_vision_range(hero), 15.0, 0.001, "Huntmaster has 15 m vision")
	# Move the hero to the corner farthest from the player's camp buildings/units.
	var bounds: Rect2 = world.get_bounds()
	var corners: Array[Vector3] = [
		Vector3(bounds.position.x + 1.5, 0.0, bounds.position.y + 1.5),
		Vector3(bounds.end.x - 1.5, 0.0, bounds.position.y + 1.5),
		Vector3(bounds.position.x + 1.5, 0.0, bounds.end.y - 1.5),
		Vector3(bounds.end.x - 1.5, 0.0, bounds.end.y - 1.5),
	]
	var own_positions: Array[Vector3] = []
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if unit != hero:
			own_positions.append(unit.global_position)
	for building: BuildingEntity in world.get_buildings(PLAYER):
		own_positions.append(building.global_position)
	var best: Vector3 = corners[0]
	var best_distance: float = -1.0
	for corner: Vector3 in corners:
		var nearest: float = INF
		for own_position: Vector3 in own_positions:
			nearest = minf(nearest, Vector2(corner.x - own_position.x, corner.z - own_position.z).length())
		if nearest > best_distance:
			best_distance = nearest
			best = corner
	hero.global_position = Vector3(best.x, world._ground_height_at(best.x, best.z), best.z)
	_advance(world, 0.1)
	assert_true(world.is_entity_visible_to(PLAYER, hero), "own hero is always visible")
	var ahead := Vector3(best.x, 0.0, best.z + (8.0 if best.z + 8.0 < bounds.end.y else -8.0))
	assert_true(world.is_position_visible_to(PLAYER, ahead), "hero vision reveals 8 m around the hero")
	# A hostile far outside every own vision source is hidden from hero targeting.
	var far_point := Vector3(best.x, 0.0, best.z + (-22.0 if best.z + 8.0 < bounds.end.y else 22.0))
	far_point.x = clampf(far_point.x, bounds.position.x + 1.0, bounds.end.x - 1.0)
	far_point.z = clampf(far_point.z, bounds.position.y + 1.0, bounds.end.y - 1.0)
	if not world.is_position_visible_to(PLAYER, far_point):
		var hidden: SkirmishUnitEntity = world._spawn_unit(ENEMY, &"unit.militia", far_point) as SkirmishUnitEntity
		assert_not_null(hidden)
		if hidden != null:
			world.advance(0.05)
			assert_false(world.is_entity_visible_to(PLAYER, hidden), "distant hostile stays hidden in fog")
			assert_eq(world.find_hero_attack_target(PLAYER, hero.entity_id, Vector3(0.0, 0.0, 1.0), 40.0), 0, "fogged targets are never strike targets")


func test_hero_death_starts_respawn_timer_and_returns_at_base() -> void:
	var world: SkirmishWorld = await _create_world({PLAYER: &"nation.ironvale", ENEMY: &"nation.aurelith"}, HEROES_ON, false)
	var died_payloads: Array[Array] = []
	world.hero_died.connect(func(player_id: int, hero_id: StringName) -> void:
		died_payloads.append([player_id, hero_id])
	)
	var spawn_events: Array[int] = []
	world.hero_spawned.connect(func(player_id: int, _unit: SkirmishUnitEntity) -> void:
		spawn_events.append(player_id)
	)
	world.start_match()
	assert_eq(spawn_events.size(), 2, "both starting heroes emitted hero_spawned")
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	if hero == null:
		return
	var first_entity_id: int = hero.entity_id
	world._apply_damage_to_entity(hero, 100000.0)
	assert_eq(died_payloads.size(), 1, "hero_died emitted once")
	if died_payloads.size() == 1:
		assert_eq(int(died_payloads[0][0]), PLAYER)
		assert_eq(died_payloads[0][1] as StringName, &"hero.ironvale_warden")
	assert_null(world.get_hero_unit(PLAYER), "dead hero is removed immediately")
	assert_almost_eq(world.get_hero_respawn_remaining(PLAYER), SkirmishHeroRules.HERO_RESPAWN_SECONDS, 0.2, "respawn timer starts at 20 s")
	_advance(world, 10.0)
	assert_null(world.get_hero_unit(PLAYER), "hero stays dead until the timer elapses")
	assert_true(world.get_hero_respawn_remaining(PLAYER) > 8.0 and world.get_hero_respawn_remaining(PLAYER) <= 10.0)
	_advance(world, 10.5)
	var returned: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(returned, "hero respawns after the timer")
	if returned != null:
		assert_true(returned.entity_id != first_entity_id, "respawned hero is a fresh entity")
		assert_eq(returned.get_display_name(), "Ironvale Warden")
		assert_true(returned.is_alive())
		assert_almost_eq(returned.get_health(), returned.get_max_health(), 0.001, "respawned hero is at full health")
		assert_almost_eq(world.get_hero_respawn_remaining(PLAYER), 0.0, 0.0001)
		assert_eq(spawn_events.size(), 3, "respawn emits hero_spawned again")


func test_hero_remains_a_regular_controllable_unit_for_rts_orders() -> void:
	var world: SkirmishWorld = await _create_world({PLAYER: &"nation.dunescar", ENEMY: &"nation.aurelith"})
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	if hero == null:
		return
	var ids: Array[int] = [hero.entity_id]
	var destination: Vector3 = hero.global_position + Vector3(3.0, 0.0, 0.0)
	var start: Vector3 = hero.global_position
	assert_true(world.request_move(PLAYER, ids, destination), "RTS right-click move order works on the hero")
	_advance(world, 0.6)
	assert_greater(hero.global_position.x - start.x, 1.0, "hero walks toward the RTS move order")
	assert_true(world.request_stop(PLAYER, ids))
	assert_eq(hero.get_task(), SkirmishUnitEntity.TASK_IDLE)
	var damage_multiplier: float = world.get_nation_unit_damage_multiplier(PLAYER, hero.definition)
	assert_true(is_finite(damage_multiplier) and damage_multiplier > 0.0)
