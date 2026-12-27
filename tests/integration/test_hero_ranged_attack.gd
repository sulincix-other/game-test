extends "res://tests/framework/test_case.gd"
## Headless integration tests for the aimed hero ranged attack through the real
## SkirmishWorld API: world.request_hero_ranged_attack / get_hero_ranged_service,
## travel-time damage through the combat pipeline, cooldown, skill-shot misses,
## friendly-fire safety, building hits, ownership validation and fog gating.
##
## Requires the world hook from docs/integration/hero_ranged_attack.md.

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
	world.name = "TestHeroRangedWorld"
	add_root_node(world)
	world.configure(map, nations, options)
	world.set_ai_enabled(false)
	if start:
		world.start_match()
	world.set_physics_process(false)
	return world


func _advance(world: SkirmishWorld, seconds: float, step: float = 0.02) -> void:
	var remaining: float = seconds
	while remaining > 0.00001 and not world.is_match_over():
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice


func _aim(from: Vector3, to: Vector3) -> Vector3:
	return SkirmishHeroRangedRules.sanitize_aim_direction(to - from)


## Places [param entity] on the ground at [param xz] and returns the position used.
func _place(world: SkirmishWorld, entity: Node3D, xz: Vector3) -> Vector3:
	var bounds: Rect2 = world.get_bounds()
	var x: float = clampf(xz.x, bounds.position.x + 1.5, bounds.end.x - 1.5)
	var z: float = clampf(xz.z, bounds.position.y + 1.5, bounds.end.y - 1.5)
	var position := Vector3(x, world._ground_height_at(x, z), z)
	entity.global_position = position
	return position


## Horizontal direction from the hero toward open ground inside the map bounds.
func _open_direction(world: SkirmishWorld, hero: SkirmishUnitEntity, preferred: Vector3) -> Vector3:
	var bounds: Rect2 = world.get_bounds()
	var origin: Vector3 = hero.global_position
	var candidates: Array[Vector3] = [
		preferred, -preferred, Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD
	]
	for direction: Vector3 in candidates:
		var flat: Vector3 = SkirmishHeroRangedRules.sanitize_aim_direction(direction)
		if flat == Vector3.ZERO:
			continue
		var probe: Vector3 = origin + flat * 14.0
		if (
			probe.x > bounds.position.x + 2.0 and probe.x < bounds.end.x - 2.0
			and probe.z > bounds.position.y + 2.0 and probe.z < bounds.end.y - 2.0
		):
			return flat
	return Vector3.RIGHT


func _expected_damage(world: SkirmishWorld, player_id: int, hero: SkirmishUnitEntity, definition: HeroDefinition) -> float:
	return definition.ranged_damage * world.get_nation_unit_damage_multiplier(player_id, hero.definition)


func test_fire_damages_target_after_travel_time() -> void:
	var world: SkirmishWorld = await _create_world({PLAYER: &"nation.thornwood", ENEMY: &"nation.aurelith"})
	var service: HeroRangedAttackService = world.get_hero_ranged_service()
	assert_not_null(service, "world exposes the ranged attack service")
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	if service == null or hero == null:
		return
	var definition: HeroDefinition = world.get_player_hero_definition(PLAYER)
	var aim: Vector3 = _open_direction(world, hero, Vector3.RIGHT)
	var target_pos: Vector3 = _place(world, hero, world._spawn_position_for_player(PLAYER))
	target_pos = hero.global_position + aim * 8.0
	var target: SkirmishUnitEntity = world._spawn_unit(ENEMY, &"unit.militia", target_pos)
	assert_not_null(target)
	if target == null:
		return
	_advance(world, 0.1)
	var fired: Array[Dictionary] = []
	var resolved: Array[Dictionary] = []
	service.shot_fired.connect(func(shot: Dictionary) -> void: fired.append(shot))
	service.shot_resolved.connect(func(shot: Dictionary) -> void: resolved.append(shot))
	var health_before: float = target.get_health()
	var crosshair: Vector3 = target.global_position + Vector3(0.0, 1.0, 0.0)
	var displacement: Vector3 = crosshair - hero.global_position
	var distance: float = SkirmishHeroRangedRules.planar_distance(hero.global_position, crosshair)
	var result: Dictionary = world.request_hero_ranged_attack(PLAYER, hero.entity_id, displacement, distance)
	assert_true(bool(result.get("ok", false)), "valid aimed shot accepted: %s" % str(result))
	assert_eq(result.get("reason", &"?"), &"", "ok result has empty reason")
	assert_eq(int(result.get("target_entity_id", -1)), target.entity_id, "enemy under the exact reticle selected")
	assert_true(bool(result.get("exact_aim", false)), "crosshair intent uses exact aim path")
	assert_almost_eq((result.get("to", Vector3.ZERO) as Vector3).distance_to(crosshair), 0.0, 0.001, "arrow lands on the exact reticle point")
	assert_eq(result.get("projectile_kind", &""), &"arrow", "Huntmaster fires an arrow")
	assert_almost_eq(float(result.get("damage", 0.0)), definition.ranged_damage, 0.001, "reported damage is definition-driven")
	assert_true(int(result.get("shot_id", 0)) > 0, "shot id assigned")
	assert_true(float(result.get("travel_time", 0.0)) > 0.05, "projectile has a real travel time")
	assert_eq(fired.size(), 1, "shot_fired emitted once")
	assert_eq(service.get_active_shots().size(), 1, "shot is in flight")
	var travel: float = float(result.get("travel_time", 0.0))
	_advance(world, travel * 0.6)
	assert_almost_eq(target.get_health(), health_before, 0.001, "no damage before the projectile arrives")
	assert_eq(service.get_active_shots().size(), 1, "shot still in flight mid-way")
	_advance(world, travel * 0.6 + 0.08)
	assert_true(target.get_health() < health_before - 0.05, "damage applied on arrival through the combat pipeline")
	assert_eq(resolved.size(), 1, "shot_resolved emitted once")
	if resolved.size() == 1:
		assert_true(bool(resolved[0].get("hit", false)), "resolved shot reports a hit")
		assert_eq(int(resolved[0].get("target_entity_id", 0)), target.entity_id, "resolved shot keeps target id")
		assert_eq(resolved[0].get("from", Vector3.ZERO) is Vector3, true, "shot has from")
		assert_eq(resolved[0].get("to", Vector3.ZERO) is Vector3, true, "shot has to")
		assert_false(resolved[0].has(HeroRangedAttackService.SHOT_SOURCE_KEY), "signal payload omits internal node ref")
	assert_eq(service.get_active_shots().size(), 0, "no shots left in flight")
	assert_eq(HeroRangedAttackService.build_failure_result(&"cooldown", 1.0).get("ok", true), false, "failure helper shape")


func test_cooldown_blocks_rapid_refire_until_interval_elapses() -> void:
	var world: SkirmishWorld = await _create_world({PLAYER: &"nation.dunescar", ENEMY: &"nation.ironvale"})
	var service: HeroRangedAttackService = world.get_hero_ranged_service()
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(service)
	assert_not_null(hero)
	if service == null or hero == null:
		return
	var definition: HeroDefinition = world.get_player_hero_definition(PLAYER)
	var aim: Vector3 = _open_direction(world, hero, Vector3.RIGHT)
	world.request_hero_move_input(PLAYER, hero.entity_id, Vector3.ZERO, aim, 0.05)
	var first: Dictionary = world.request_hero_ranged_attack(PLAYER, hero.entity_id, aim, 8.0)
	assert_true(bool(first.get("ok", false)), "first dagger throw accepted")
	assert_eq(first.get("projectile_kind", &""), &"dagger", "Sandblade throws daggers")
	assert_almost_eq(float(first.get("cooldown_remaining", 0.0)), definition.ranged_interval, 0.001, "cooldown starts at interval")
	assert_almost_eq(service.get_cooldown_total(hero.entity_id), definition.ranged_interval, 0.001, "cooldown total reported")
	var second: Dictionary = world.request_hero_ranged_attack(PLAYER, hero.entity_id, aim, 8.0)
	assert_false(bool(second.get("ok", true)), "rapid re-fire rejected")
	assert_eq(second.get("reason", &""), &"cooldown", "rejection reason is cooldown")
	assert_true(float(second.get("cooldown_remaining", 0.0)) > 0.0, "remaining cooldown reported")
	assert_eq(int(second.get("shot_id", -1)), 0, "rejected request has no shot id")
	_advance(world, definition.ranged_interval * 0.5)
	assert_false(bool(world.request_hero_ranged_attack(PLAYER, hero.entity_id, aim, 8.0).get("ok", true)), "still cooling down halfway")
	_advance(world, definition.ranged_interval * 0.6 + 0.05)
	assert_almost_eq(service.get_cooldown_remaining(hero.entity_id), 0.0, 0.0001, "cooldown elapsed")
	var third: Dictionary = world.request_hero_ranged_attack(PLAYER, hero.entity_id, aim, 8.0)
	assert_true(bool(third.get("ok", false)), "fire allowed again after cooldown")
	assert_true(int(third.get("shot_id", 0)) > int(first.get("shot_id", 0)), "shot ids increase")


func test_out_of_range_or_miss_fires_resolves_and_deals_no_damage() -> void:
	var world: SkirmishWorld = await _create_world({PLAYER: &"nation.ironvale", ENEMY: &"nation.aurelith"})
	var service: HeroRangedAttackService = world.get_hero_ranged_service()
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(service)
	assert_not_null(hero)
	if service == null or hero == null:
		return
	var definition: HeroDefinition = world.get_player_hero_definition(PLAYER)
	# Aim back toward the player's own camp: friendly entities only, so it is a miss.
	var home: Vector3 = world._spawn_position_for_player(PLAYER)
	var aim: Vector3 = _aim(hero.global_position, home)
	if aim == Vector3.ZERO:
		aim = _open_direction(world, hero, Vector3.LEFT)
	var resolved: Array[Dictionary] = []
	service.shot_resolved.connect(func(shot: Dictionary) -> void: resolved.append(shot))
	var own_health: Dictionary = {}
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		own_health[unit.entity_id] = unit.get_health()
	for building: BuildingEntity in world.get_buildings(PLAYER):
		own_health[building.entity_id] = building.get_health()
	var result: Dictionary = world.request_hero_ranged_attack(PLAYER, hero.entity_id, aim, 6.0)
	assert_true(bool(result.get("ok", false)), "skill-shot miss is still a valid shot: %s" % str(result))
	assert_eq(int(result.get("target_entity_id", -1)), 0, "no hostile targeted -> miss")
	assert_eq(result.get("projectile_kind", &""), &"bolt", "Warden fires a crossbow bolt")
	assert_almost_eq(float(result.get("damage", 0.0)), definition.ranged_damage, 0.001, "miss still reports weapon damage")
	var impact: Vector3 = result.get("impact_point", Vector3.ZERO) as Vector3
	assert_almost_eq(SkirmishHeroRangedRules.planar_distance(hero.global_position, impact), 6.0, 0.05, "miss flies the requested aim distance")
	var travel: float = float(result.get("travel_time", 0.0))
	assert_true(travel > 0.02, "miss projectile takes travel time")
	_advance(world, travel + 0.1)
	assert_eq(resolved.size(), 1, "miss shot resolves")
	if resolved.size() == 1:
		assert_false(bool(resolved[0].get("hit", true)), "miss reports hit = false")
		assert_eq(int(resolved[0].get("target_entity_id", -1)), 0, "miss target id stays 0")
		assert_almost_eq(float(resolved[0].get("applied_damage", 1.0)), 0.0, 0.0001, "miss applies no damage")
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		assert_almost_eq(unit.get_health(), float(own_health.get(unit.entity_id, -1.0)), 0.0001, "friendly unit unharmed by miss")
	for building: BuildingEntity in world.get_buildings(PLAYER):
		assert_almost_eq(building.get_health(), float(own_health.get(building.entity_id, -1.0)), 0.0001, "friendly building unharmed by miss")
	# A full-range miss (default distance) flies to weapon range once reloaded.
	_advance(world, definition.ranged_interval + 0.05)
	var full: Dictionary = world.request_hero_ranged_attack(PLAYER, hero.entity_id, aim)
	assert_true(bool(full.get("ok", false)), "full-range miss accepted")
	var full_impact: Vector3 = full.get("impact_point", Vector3.ZERO) as Vector3
	assert_true(
		SkirmishHeroRangedRules.planar_distance(hero.global_position, full_impact) <= definition.ranged_range + 0.01,
		"miss never exceeds weapon range"
	)


func test_friendly_unit_is_never_hit_and_enemy_behind_it_is_targeted() -> void:
	var world: SkirmishWorld = await _create_world({PLAYER: &"nation.thornwood", ENEMY: &"nation.aurelith"})
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	if hero == null:
		return
	var aim: Vector3 = _open_direction(world, hero, Vector3.RIGHT)
	var front: Vector3 = hero.global_position + aim * 4.0
	var friendly: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.militia", front)
	var enemy: SkirmishUnitEntity = world._spawn_unit(ENEMY, &"unit.militia", hero.global_position + aim * 9.0)
	assert_not_null(friendly)
	assert_not_null(enemy)
	if friendly == null or enemy == null:
		return
	_advance(world, 0.05)
	var friendly_health: float = friendly.get_health()
	var enemy_health: float = enemy.get_health()
	var result: Dictionary = world.request_hero_ranged_attack(PLAYER, hero.entity_id, aim)
	assert_true(bool(result.get("ok", false)), "shot over a friendly unit is accepted")
	assert_eq(int(result.get("target_entity_id", 0)), enemy.entity_id, "arrow passes the ally and targets the hostile behind it")
	_advance(world, float(result.get("travel_time", 0.0)) + 0.1)
	assert_almost_eq(friendly.get_health(), friendly_health, 0.0001, "friendly unit takes no damage")
	assert_true(enemy.get_health() < enemy_health, "hostile behind the ally is damaged")


func test_enemy_building_in_aim_cone_is_targeted_and_damaged() -> void:
	var world: SkirmishWorld = await _create_world({PLAYER: &"nation.dunescar", ENEMY: &"nation.aurelith"})
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	if hero == null:
		return
	var definition: HeroDefinition = world.get_player_hero_definition(PLAYER)
	var aim: Vector3 = _open_direction(world, hero, Vector3.RIGHT)
	var site: Vector3 = hero.global_position + aim * 10.0
	var building: BuildingEntity = world._spawn_building(ENEMY, &"building.barracks", site, true)
	assert_not_null(building, "enemy barracks spawned")
	if building == null:
		return
	_advance(world, 0.05)
	var building_health: float = building.get_health()
	var crosshair: Vector3 = building.global_position + Vector3(0.0, 1.5, 0.0)
	var result: Dictionary = world.request_hero_ranged_attack(
		PLAYER, hero.entity_id, crosshair - hero.global_position,
		SkirmishHeroRangedRules.planar_distance(hero.global_position, crosshair)
	)
	assert_true(bool(result.get("ok", false)), "shot at building accepted: %s" % str(result))
	assert_eq(int(result.get("target_entity_id", 0)), building.entity_id, "enemy building under the reticle selected")
	var impact: Vector3 = result.get("impact_point", Vector3.ZERO) as Vector3
	assert_almost_eq(impact.distance_to(crosshair), 0.0, 0.001, "building impact lands on the exact reticle point")
	_advance(world, float(result.get("travel_time", 0.0)) + 0.1)
	assert_true(building.get_health() < building_health - 0.05, "building took ranged damage")
	assert_true(building.is_alive(), "one dagger does not destroy a barracks")


func test_request_validation_ownership_liveness_aim_and_match_state() -> void:
	var world: SkirmishWorld = await _create_world({PLAYER: &"nation.aurelith", ENEMY: &"nation.ironvale"}, HEROES_ON, false)
	assert_null(world.get_hero_unit(PLAYER), "no hero is spawned before start_match")
	var before_start: Dictionary = world.request_hero_ranged_attack(PLAYER, 1, Vector3.RIGHT)
	assert_false(bool(before_start.get("ok", true)), "cannot fire before match start")
	assert_eq(before_start.get("reason", &""), &"match_inactive", "pre-start reason")
	assert_almost_eq(float(before_start.get("cooldown_remaining", -1.0)), 0.0, 0.0001, "pre-start result shape")
	world.start_match()
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero, "hero exists once started")
	if hero == null:
		return
	var service: HeroRangedAttackService = world.get_hero_ranged_service()
	assert_not_null(service)
	if service == null:
		return
	var wrong_owner: Dictionary = world.request_hero_ranged_attack(ENEMY, hero.entity_id, Vector3.RIGHT)
	assert_false(bool(wrong_owner.get("ok", true)), "enemy cannot fire the player's hero")
	assert_eq(wrong_owner.get("reason", &""), &"invalid_hero", "wrong owner -> invalid_hero")
	var own_unit: SkirmishUnitEntity = null
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if unit != hero:
			own_unit = unit
			break
	assert_not_null(own_unit)
	if own_unit != null:
		var not_hero: Dictionary = world.request_hero_ranged_attack(PLAYER, own_unit.entity_id, Vector3.RIGHT)
		assert_eq(not_hero.get("reason", &""), &"invalid_hero", "non-hero unit cannot use the hero ranged attack")
	var missing: Dictionary = world.request_hero_ranged_attack(PLAYER, 999999, Vector3.RIGHT)
	assert_eq(missing.get("reason", &""), &"invalid_hero", "unknown entity -> invalid_hero")
	var zero_aim: Dictionary = world.request_hero_ranged_attack(PLAYER, hero.entity_id, Vector3.ZERO)
	assert_eq(zero_aim.get("reason", &""), &"invalid_aim", "zero aim rejected")
	var down_aim: Dictionary = world.request_hero_ranged_attack(PLAYER, hero.entity_id, Vector3(0.0, -1.0, 0.0))
	assert_eq(down_aim.get("reason", &""), &"invalid_aim", "vertical-only aim rejected")
	assert_almost_eq(service.get_cooldown_remaining(hero.entity_id), 0.0, 0.0001, "failed requests never start cooldown")
	world._apply_damage_to_entity(hero, 100000.0)
	assert_false(hero.is_alive(), "hero killed for the dead-hero check")
	var dead: Dictionary = world.request_hero_ranged_attack(PLAYER, hero.entity_id, Vector3.RIGHT)
	assert_eq(dead.get("reason", &""), &"invalid_hero", "dead hero cannot fire")
	world._match_over = true
	var ended: Dictionary = world.request_hero_ranged_attack(PLAYER, hero.entity_id, Vector3.RIGHT)
	assert_eq(ended.get("reason", &""), &"match_inactive", "cannot fire after match end")


func test_fog_hidden_enemy_is_not_targeted_but_visible_enemy_is() -> void:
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
		for own: Vector3 in own_positions:
			nearest = minf(nearest, Vector2(corner.x - own.x, corner.z - own.z).length())
		if nearest > best_distance:
			best_distance = nearest
			best = corner
	hero.global_position = Vector3(best.x, world._ground_height_at(best.x, best.z), best.z)
	_advance(world, 0.1)
	var sign_z: float = 1.0 if best.z + 22.0 < bounds.end.y - 1.0 else -1.0
	var far_point := Vector3(best.x, 0.0, best.z + 22.0 * sign_z)
	far_point.x = clampf(far_point.x, bounds.position.x + 1.0, bounds.end.x - 1.0)
	far_point.z = clampf(far_point.z, bounds.position.y + 1.0, bounds.end.y - 1.0)
	if world.is_position_visible_to(PLAYER, far_point):
		return
	var hidden: SkirmishUnitEntity = world._spawn_unit(ENEMY, &"unit.militia", far_point)
	assert_not_null(hidden)
	if hidden == null:
		return
	world.advance(0.05)
	assert_false(world.is_entity_visible_to(PLAYER, hidden), "distant hostile stays hidden in fog")
	var aim: Vector3 = _aim(hero.global_position, hidden.global_position)
	var hidden_dist: float = SkirmishHeroRangedRules.planar_distance(hero.global_position, hidden.global_position)
	assert_true(hidden_dist <= 26.0, "hidden hostile is inside longbow range (%.2f m)" % hidden_dist)
	var hidden_fire: Dictionary = world.request_hero_ranged_attack(PLAYER, hero.entity_id, aim)
	assert_true(bool(hidden_fire.get("ok", false)), "shot toward fog fires as a miss")
	assert_eq(int(hidden_fire.get("target_entity_id", -1)), 0, "fog-hidden enemy is never targeted")
	assert_almost_eq(hidden.get_health(), hidden.get_max_health(), 0.001, "hidden enemy takes no damage")
	var huntmaster_def: HeroDefinition = world.get_player_hero_definition(PLAYER)
	_advance(world, maxf(huntmaster_def.ranged_interval, 27.0 / huntmaster_def.ranged_projectile_speed) + 0.2)
	# A visible hostile inside vision and range is targeted normally.
	var near_pos: Vector3 = hero.global_position + Vector3(0.0, 0.0, 8.0 * -sign_z)
	near_pos.x = clampf(near_pos.x, bounds.position.x + 1.0, bounds.end.x - 1.0)
	near_pos.z = clampf(near_pos.z, bounds.position.y + 1.0, bounds.end.y - 1.0)
	var visible_enemy: SkirmishUnitEntity = world._spawn_unit(ENEMY, &"unit.militia", near_pos)
	assert_not_null(visible_enemy)
	if visible_enemy == null:
		return
	world.advance(0.05)
	assert_true(world.is_entity_visible_to(PLAYER, visible_enemy), "nearby hostile is visible within hero vision")
	var near_aim: Vector3 = _aim(hero.global_position, visible_enemy.global_position)
	var visible_fire: Dictionary = world.request_hero_ranged_attack(PLAYER, hero.entity_id, near_aim)
	assert_true(bool(visible_fire.get("ok", false)), "shot at visible enemy accepted")
	assert_eq(int(visible_fire.get("target_entity_id", 0)), visible_enemy.entity_id, "visible hostile is targeted")


class _FxStubWorld extends Node:
	var service: HeroRangedAttackService = null

	func get_hero_ranged_service() -> HeroRangedAttackService:
		return service


func _fx_shot(shot_id: int, kind: StringName, travel: float, hit: bool) -> Dictionary:
	return {
		"shot_id": shot_id, "owner_player_id": PLAYER, "hero_entity_id": 1, "kind": kind,
		"projectile_kind": kind, "damage": 20.0, "damage_type": &"pierce",
		"target_entity_id": shot_id if hit else 0, "from": Vector3(0.0, 1.25, 0.0),
		"to": Vector3(0.0, 1.0, -20.0), "aim_direction": Vector3(0.0, 0.0, -1.0),
		"speed": 20.0, "travel_time": travel, "elapsed": 0.0, "hit": hit, "resolved": false,
	}


func test_projectile_fx_pools_shots_deterministically_and_unbinds() -> void:
	var stub := _FxStubWorld.new()
	add_root_node(stub)
	stub.service = HeroRangedAttackService.new()
	var fx := HeroRangedProjectileFx.new()
	add_root_node(fx)
	fx.set_auto_process(false)
	fx.configure(stub)
	assert_true(fx.is_bound_to_service(), "fx binds to world.get_hero_ranged_service()")
	for kind: StringName in SkirmishHeroRangedRules.VALID_PROJECTILE_KINDS:
		assert_eq(fx.get_pool_size(kind), HeroRangedProjectileFx.POOL_PER_KIND, "pool built for %s" % String(kind))
	for index: int in range(HeroRangedProjectileFx.POOL_PER_KIND + 1):
		stub.service.shot_fired.emit(_fx_shot(index + 1, &"arrow", 1.0, true))
	assert_eq(fx.get_active_projectile_count(), HeroRangedProjectileFx.POOL_PER_KIND, "pool caps active visuals and reuses the oldest slot")
	fx.advance(0.5)
	assert_eq(fx.get_active_projectile_count(), HeroRangedProjectileFx.POOL_PER_KIND, "shots still flying at half travel time")
	stub.service.shot_resolved.emit(_fx_shot(2, &"arrow", 1.0, true))
	fx.advance(0.6)
	assert_eq(fx.get_active_projectile_count(), 0, "every shot lands and frees its slot")
	stub.service.shot_fired.emit(_fx_shot(9, &"javelin", 0.0, false))
	fx.advance(0.05)
	assert_eq(fx.get_active_projectile_count(), 0, "zero-travel shot resolves on the next advance")
	fx.advance(NAN)
	fx.advance(-1.0)
	assert_eq(fx.get_active_projectile_count(), 0, "invalid delta ignored")
	fx.configure(null)
	assert_false(fx.is_bound_to_service(), "configure(null) unbinds the service")
	fx.advance(0.1)
	assert_eq(fx.get_active_projectile_count(), 0, "unbound fx stays idle")
