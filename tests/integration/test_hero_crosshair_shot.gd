extends "res://tests/framework/test_case.gd"
## End-to-end integration tests for the exact-crosshair ballistic hero shot:
## world/service exact reticle targeting + range clamp + siege policy, and the
## real skirmish_match hero-mode camera ray, reticle marker/readout, pooled FX
## parabola/tangent and hit/miss feedback.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1
const ENEMY: int = 2
const HEROES_ON: Dictionary = {"heroes_enabled": true}


func before_each() -> void:
	EventBus.reset()


func after_each() -> void:
	Input.action_release("hero_ranged_aim")
	Input.action_release("hero_attack")
	EventBus.reset()


func _make_world(
	nations: Dictionary = {PLAYER: &"nation.aurelith", ENEMY: &"nation.ironvale"}
) -> SkirmishWorld:
	var map: TestValleyMap = (load("res://scenes/maps/test_valley.tscn") as PackedScene).instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "TestHeroCrosshairWorld"
	add_root_node(world)
	world.configure(map, nations, HEROES_ON)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _advance(world: SkirmishWorld, seconds: float, step: float = 0.02) -> void:
	var remaining: float = seconds
	while remaining > 0.00001 and not world.is_match_over():
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice


func _open_direction(world: SkirmishWorld, hero: SkirmishUnitEntity) -> Vector3:
	var bounds: Rect2 = world.get_bounds()
	var origin: Vector3 = hero.global_position
	for candidate: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		var flat: Vector3 = SkirmishHeroRangedRules.sanitize_aim_direction(candidate)
		var probe_min: Vector3 = origin + flat * 26.0
		var probe_max: Vector3 = origin + flat * 42.0
		var all_inside: bool = true
		for probe: Vector3 in [probe_min, probe_max]:
			if (
				probe.x <= bounds.position.x + 2.0 or probe.x >= bounds.end.x - 2.0
				or probe.z <= bounds.position.y + 2.0 or probe.z >= bounds.end.y - 2.0
			):
				all_inside = false
		if all_inside:
			return flat
	return Vector3.RIGHT


func _ground_point(world: SkirmishWorld, x: float, z: float) -> Vector3:
	return Vector3(x, world._ground_height_at(x, z), z)


func _displacement(hero: SkirmishUnitEntity, point: Vector3) -> Vector3:
	return point - hero.global_position


func _distance(hero: SkirmishUnitEntity, point: Vector3) -> float:
	return SkirmishHeroRangedRules.planar_distance(hero.global_position, point)


func _spawn_at(world: SkirmishWorld, player_id: int, unit_id: StringName, position: Vector3) -> SkirmishUnitEntity:
	var unit: SkirmishUnitEntity = world._spawn_unit(player_id, unit_id, position)
	if unit != null:
		unit.global_position = position
	return unit


func test_exact_crosshair_hits_body_target_not_off_axis_neighbour() -> void:
	var world: SkirmishWorld = await _make_world()
	var service: HeroRangedAttackService = world.get_hero_ranged_service()
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	var definition: HeroDefinition = world.get_player_hero_definition(PLAYER)
	assert_not_null(service)
	assert_not_null(hero)
	if service == null or hero == null or definition == null:
		return
	var aim: Vector3 = _open_direction(world, hero)
	var lateral: Vector3 = Vector3(-aim.z, 0.0, aim.x)
	var target_point: Vector3 = hero.global_position + aim * 8.0
	var neighbour_point: Vector3 = target_point + lateral * 1.6
	target_point.y = world._ground_height_at(target_point.x, target_point.z)
	neighbour_point.y = world._ground_height_at(neighbour_point.x, neighbour_point.z)
	var target: SkirmishUnitEntity = _spawn_at(world, ENEMY, &"unit.militia", target_point)
	var neighbour: SkirmishUnitEntity = _spawn_at(world, ENEMY, &"unit.militia", neighbour_point)
	assert_not_null(target)
	assert_not_null(neighbour)
	if target == null:
		return
	_advance(world, 0.04)
	var crosshair: Vector3 = target.global_position + Vector3(0.0, 1.0, 0.0)
	var resolved: Array[Dictionary] = []
	service.shot_resolved.connect(func(shot: Dictionary) -> void: resolved.append(shot))
	var health_before: float = target.get_health()
	var neighbour_before: float = neighbour.get_health() if neighbour != null else 0.0
	var result: Dictionary = world.request_hero_ranged_attack(
		PLAYER, hero.entity_id, _displacement(hero, crosshair), _distance(hero, crosshair)
	)
	assert_true(bool(result.get("ok", false)), "exact reticle shot accepted: %s" % str(result))
	assert_true(bool(result.get("exact_aim", false)), "service recognised exact crosshair intent")
	assert_eq(int(result.get("target_entity_id", 0)), target.entity_id, "enemy under the reticle is targeted")
	assert_true(bool(result.get("hit", false)), "result reports a hit")
	assert_false(bool(result.get("clamped_range", true)), "in-range shot is not clamped")
	var to: Vector3 = result.get("to", Vector3.ZERO) as Vector3
	assert_almost_eq(to.distance_to(crosshair), 0.0, 0.002, "shot lands on the exact body point")
	var from: Vector3 = result.get("from", Vector3.ZERO) as Vector3
	var velocity: Vector3 = result.get("launch_velocity", Vector3.ZERO) as Vector3
	var gravity: float = float(result.get("gravity", 0.0))
	assert_almost_eq(velocity.length(), definition.ranged_projectile_speed, 0.01, "fixed launch speed")
	assert_eq(gravity, SkirmishHeroRangedRules.ARROW_GRAVITY, "shared arrow gravity")
	assert_true(float(result.get("launch_angle_degrees", 0.0)) > 0.0, "javelin lofts upward on a level shot")
	assert_true(float(result.get("arc_height", 0.0)) > 0.0, "shot has a visible arc over the chord")
	var travel: float = float(result.get("travel_time", 0.0))
	var landed: Vector3 = SkirmishHeroRangedRules.compute_ballistic_position(from, velocity, gravity, travel)
	assert_almost_eq(landed.distance_to(to), 0.0, 0.002, "parabola lands exactly at the reticle point")
	_advance(world, travel * 0.5)
	assert_almost_eq(target.get_health(), health_before, 0.001, "no damage mid-flight")
	_advance(world, travel * 0.5 + 0.08)
	assert_eq(resolved.size(), 1, "shot resolved once")
	if resolved.size() == 1:
		assert_true(bool(resolved[0].get("hit", false)), "resolved hit flag true")
		assert_almost_eq(float(resolved[0].get("applied_damage", 0.0)), definition.ranged_damage, 0.05, "reported damage applied")
	assert_true(target.get_health() < health_before - 0.05, "target took damage on arrival")
	if neighbour != null:
		assert_almost_eq(neighbour.get_health(), neighbour_before, 0.001, "off-reticle neighbour was never hit")


func test_ground_friendly_and_out_of_range_shots_land_on_crosshair_without_damage() -> void:
	var world: SkirmishWorld = await _make_world()
	var service: HeroRangedAttackService = world.get_hero_ranged_service()
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	var definition: HeroDefinition = world.get_player_hero_definition(PLAYER)
	assert_not_null(service)
	assert_not_null(hero)
	if service == null or hero == null or definition == null:
		return
	var aim: Vector3 = _open_direction(world, hero)
	var ground_x: float = hero.global_position.x + aim.x * 6.0
	var ground_z: float = hero.global_position.z + aim.z * 6.0
	var ground: Vector3 = _ground_point(world, ground_x, ground_z)
	var resolved: Array[Dictionary] = []
	service.shot_resolved.connect(func(shot: Dictionary) -> void: resolved.append(shot))
	var ground_shot: Dictionary = world.request_hero_ranged_attack(
		PLAYER, hero.entity_id, _displacement(hero, ground), _distance(hero, ground)
	)
	assert_true(bool(ground_shot.get("ok", false)), "ground reticle shot accepted")
	assert_eq(int(ground_shot.get("target_entity_id", -1)), 0, "ground reticle selects no target")
	assert_almost_eq((ground_shot.get("to", Vector3.ZERO) as Vector3).distance_to(ground), 0.0, 0.002, "ground shot lands exactly on the crosshair point")
	assert_false(bool(ground_shot.get("hit", true)), "ground shot is a miss")
	_advance(world, float(ground_shot.get("travel_time", 0.0)) + 0.08)
	assert_eq(resolved.size(), 1, "ground shot resolved")
	if resolved.size() == 1:
		assert_false(bool(resolved[0].get("hit", true)), "ground miss resolves hit=false")
		assert_almost_eq(float(resolved[0].get("applied_damage", 1.0)), 0.0, 0.0001, "ground miss deals no damage")
	# Friendly unit under the exact reticle takes no damage; hostile behind it is not hit either.
	_advance(world, definition.ranged_interval + 0.05)
	var friendly_point: Vector3 = hero.global_position + aim * 5.0
	friendly_point.y = world._ground_height_at(friendly_point.x, friendly_point.z)
	var enemy_point: Vector3 = hero.global_position + aim * 9.0
	enemy_point.y = world._ground_height_at(enemy_point.x, enemy_point.z)
	var friendly: SkirmishUnitEntity = _spawn_at(world, PLAYER, &"unit.militia", friendly_point)
	var enemy: SkirmishUnitEntity = _spawn_at(world, ENEMY, &"unit.militia", enemy_point)
	assert_not_null(friendly)
	assert_not_null(enemy)
	if friendly == null or enemy == null:
		return
	_advance(world, 0.02)
	var friendly_body: Vector3 = friendly.global_position + Vector3(0.0, 1.0, 0.0)
	var friendly_health: float = friendly.get_health()
	var enemy_health: float = enemy.get_health()
	var friendly_shot: Dictionary = world.request_hero_ranged_attack(
		PLAYER, hero.entity_id, _displacement(hero, friendly_body), _distance(hero, friendly_body)
	)
	assert_true(bool(friendly_shot.get("ok", false)), "friendly reticle shot accepted")
	assert_eq(int(friendly_shot.get("target_entity_id", -1)), 0, "friendly unit under reticle is not a target")
	assert_almost_eq((friendly_shot.get("to", Vector3.ZERO) as Vector3).distance_to(friendly_body), 0.0, 0.002, "friendly reticle shot lands exactly on the reticle point")
	_advance(world, float(friendly_shot.get("travel_time", 0.0)) + 0.08)
	assert_almost_eq(friendly.get_health(), friendly_health, 0.0001, "friendly unit takes no damage")
	assert_almost_eq(enemy.get_health(), enemy_health, 0.0001, "enemy behind the friendly is not auto-hit")
	# Crosshair beyond weapon range clamps to the range edge; enemy beyond range is unharmed.
	_advance(world, definition.ranged_interval + 0.05)
	var far_point: Vector3 = hero.global_position + aim * 32.0
	far_point = _ground_point(world, far_point.x, far_point.z)
	var far_enemy_point: Vector3 = hero.global_position + aim * 24.0
	far_enemy_point = _ground_point(world, far_enemy_point.x, far_enemy_point.z)
	var far_enemy: SkirmishUnitEntity = _spawn_at(world, ENEMY, &"unit.militia", far_enemy_point + Vector3(0.0, 1.0, 0.0))
	assert_not_null(far_enemy)
	if far_enemy == null:
		return
	_advance(world, 0.02)
	var far_point_2: Vector3 = hero.global_position + aim * 32.0
	far_point_2.y = hero.global_position.y
	var far_body: Vector3 = far_enemy.global_position
	var far_health: float = far_enemy.get_health()
	var clamped: Dictionary = world.request_hero_ranged_attack(
		PLAYER, hero.entity_id, _displacement(hero, far_body), _distance(hero, far_body)
	)
	assert_true(bool(clamped.get("ok", false)), "out-of-range reticle shot accepted as clamped")
	assert_true(bool(clamped.get("clamped_range", false)), "out-of-range shot reports clamped_range")
	assert_eq(int(clamped.get("target_entity_id", -1)), 0, "target beyond weapon range is not selected")
	var clamped_to: Vector3 = clamped.get("to", Vector3.ZERO) as Vector3
	assert_almost_eq(SkirmishHeroRangedRules.planar_distance(hero.global_position, clamped_to), definition.ranged_range, 0.02, "clamped landing sits at max horizontal range")
	_advance(world, float(clamped.get("travel_time", 0.0)) + 0.08)
	assert_almost_eq(far_enemy.get_health(), far_health, 0.0001, "enemy beyond max range takes no damage")


func test_target_death_or_movement_before_impact_turns_shot_into_miss() -> void:
	var world: SkirmishWorld = await _make_world()
	var service: HeroRangedAttackService = world.get_hero_ranged_service()
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	var definition: HeroDefinition = world.get_player_hero_definition(PLAYER)
	assert_not_null(service)
	assert_not_null(hero)
	if service == null or hero == null or definition == null:
		return
	var aim: Vector3 = _open_direction(world, hero)
	var point_a: Vector3 = hero.global_position + aim * 9.0
	point_a.y = world._ground_height_at(point_a.x, point_a.z)
	var target_a: SkirmishUnitEntity = _spawn_at(world, ENEMY, &"unit.militia", point_a)
	assert_not_null(target_a)
	if target_a == null:
		return
	_advance(world, 0.03)
	var body_a: Vector3 = target_a.global_position + Vector3(0.0, 1.0, 0.0)
	var first: Dictionary = world.request_hero_ranged_attack(
		PLAYER, hero.entity_id, _displacement(hero, body_a), _distance(hero, body_a)
	)
	assert_eq(int(first.get("target_entity_id", 0)), target_a.entity_id, "first shot locks the reticle target")
	var resolved: Array[Dictionary] = []
	service.shot_resolved.connect(func(shot: Dictionary) -> void: resolved.append(shot))
	var travel: float = float(first.get("travel_time", 0.0))
	_advance(world, travel * 0.4)
	world._apply_damage_to_entity(target_a, 100000.0)
	assert_false(target_a.is_alive(), "target killed before impact")
	_advance(world, travel * 0.6 + 0.08)
	assert_eq(resolved.size(), 1, "first shot still resolves")
	if resolved.size() == 1:
		assert_false(bool(resolved[0].get("hit", true)), "dead target turns the hit into a miss")
		assert_almost_eq(float(resolved[0].get("applied_damage", 1.0)), 0.0, 0.0001, "dead target takes no damage")
	_advance(world, definition.ranged_interval + 0.05)
	var point_b: Vector3 = hero.global_position + aim * 8.0
	point_b.y = world._ground_height_at(point_b.x, point_b.z)
	var target_b: SkirmishUnitEntity = _spawn_at(world, ENEMY, &"unit.militia", point_b)
	assert_not_null(target_b)
	if target_b == null:
		return
	_advance(world, 0.03)
	var body_b: Vector3 = target_b.global_position + Vector3(0.0, 1.0, 0.0)
	var second: Dictionary = world.request_hero_ranged_attack(
		PLAYER, hero.entity_id, _displacement(hero, body_b), _distance(hero, body_b)
	)
	assert_eq(int(second.get("target_entity_id", 0)), target_b.entity_id, "second shot locks the reticle target")
	var health_b: float = target_b.get_health()
	var travel_b: float = float(second.get("travel_time", 0.0))
	_advance(world, travel_b * 0.35)
	var lateral: Vector3 = Vector3(-aim.z, 0.0, aim.x)
	target_b.global_position += lateral * 2.5
	_advance(world, travel_b * 0.65 + 0.08)
	assert_almost_eq(target_b.get_health(), health_b, 0.0001, "target that stepped away from the landing point takes no damage")
	assert_eq(resolved.size(), 2, "second shot resolved")
	if resolved.size() == 2:
		assert_false(bool(resolved[1].get("hit", true)), "moved target turns the hit into a miss")
		assert_almost_eq((resolved[1].get("to", Vector3.ZERO) as Vector3).distance_to(body_b), 0.0, 0.002, "miss still lands at the old reticle point")


func test_mounted_shot_uses_higher_muzzle_origin() -> void:
	var world: SkirmishWorld = await _make_world()
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	var service: HeroRangedAttackService = world.get_hero_ranged_service()
	assert_not_null(hero)
	assert_not_null(service)
	if hero == null or service == null:
		return
	var aim: Vector3 = _open_direction(world, hero)
	var point: Vector3 = _ground_point(world, hero.global_position.x + aim.x * 7.0, hero.global_position.z + aim.z * 7.0)
	_advance(world, 0.02)
	point = _ground_point(world, hero.global_position.x + aim.x * 7.0, hero.global_position.z + aim.z * 7.0)
	var foot_shot: Dictionary = world.request_hero_ranged_attack(
		PLAYER, hero.entity_id, _displacement(hero, point), _distance(hero, point)
	)
	assert_almost_eq((foot_shot.get("from", Vector3.ZERO) as Vector3).y, hero.global_position.y + SkirmishHeroRangedRules.MUZZLE_HEIGHT, 0.001, "foot muzzle height")
	_advance(world, float(foot_shot.get("travel_time", 0.0)) + 0.05)
	var mount: Dictionary = world.request_hero_toggle_mount(PLAYER, hero.entity_id)
	assert_true(bool(mount.get("ok", false)), "hero mounted: %s" % str(mount))
	if not bool(mount.get("ok", false)):
		return
	assert_true(world.is_hero_mounted(PLAYER), "world reports the hero mounted")
	_advance(world, 2.0)
	var definition: HeroDefinition = world.get_player_hero_definition(PLAYER)
	_advance(world, definition.ranged_interval + 0.05)
	point = _ground_point(world, hero.global_position.x + aim.x * 7.0, hero.global_position.z + aim.z * 7.0)
	var mounted_shot: Dictionary = world.request_hero_ranged_attack(
		PLAYER, hero.entity_id, _displacement(hero, point), _distance(hero, point)
	)
	assert_true(bool(mounted_shot.get("ok", false)), "mounted shot accepted: %s" % str(mounted_shot))
	var mounted_from: Vector3 = mounted_shot.get("from", Vector3.ZERO) as Vector3
	assert_almost_eq(mounted_from.y, hero.global_position.y + SkirmishHeroRangedRules.MOUNTED_MUZZLE_HEIGHT, 0.01, "mounted bow origin is lifted")
	assert_true(mounted_from.y > (foot_shot.get("from", Vector3.ZERO) as Vector3).y + 0.5, "mounted origin is higher than on foot")
	assert_almost_eq((mounted_shot.get("to", Vector3.ZERO) as Vector3).distance_to(point), 0.0, 0.002, "mounted shot still lands on the reticle point")


func test_siege_only_wall_under_exact_reticle_reports_needs_siege_without_cooldown() -> void:
	var world: SkirmishWorld = await _make_world()
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	var service: HeroRangedAttackService = world.get_hero_ranged_service()
	assert_not_null(hero)
	assert_not_null(service)
	if hero == null or service == null:
		return
	var aim: Vector3 = _open_direction(world, hero)
	var wall_point: Vector3 = _ground_point(world, hero.global_position.x + aim.x * 5.0, hero.global_position.z + aim.z * 5.0)
	var wall: BuildingEntity = world._spawn_building(ENEMY, &"building.stone_wall", wall_point, true)
	assert_not_null(wall)
	if wall == null:
		return
	_advance(world, 0.03)
	var crosshair: Vector3 = wall.global_position + Vector3(0.0, 1.2, 0.0)
	var result: Dictionary = world.request_hero_ranged_attack(
		PLAYER, hero.entity_id, _displacement(hero, crosshair), _distance(hero, crosshair)
	)
	assert_false(bool(result.get("ok", true)), "siege-only wall shot rejected")
	assert_eq(StringName(result.get("reason", &"")), &"needs_siege", "failure preserves needs_siege")
	assert_almost_eq(service.get_cooldown_remaining(hero.entity_id), 0.0, 0.0001, "siege refusal spends no cooldown")
	assert_eq(service.get_active_shots().size(), 0, "siege refusal fires no projectile")


func _spawn_match() -> SkirmishMatch:
	MatchSetupState.reset()
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale")
	MatchSetupState.resolve_and_store(4242)
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: SkirmishWorld = match_scene.get_world() as SkirmishWorld
	world.set_ai_enabled(false)
	world.set_physics_process(false)
	await wait_physics_frames(4)
	return match_scene


func _find_empty_spot(world: SkirmishWorld, hero: SkirmishUnitEntity) -> Vector3:
	var bounds: Rect2 = world.get_bounds()
	var obstacles: Array[Vector3] = []
	for node: Variant in world.get_resource_nodes():
		obstacles.append((node as Node3D).global_position)
	for player_id: int in [PLAYER, ENEMY]:
		for building: BuildingEntity in world.get_buildings(player_id):
			obstacles.append(building.global_position)
		for unit: SkirmishUnitEntity in world.get_units(player_id):
			if unit != hero:
				obstacles.append(unit.global_position)
	var best: Vector3 = hero.global_position
	var best_clearance: float = -1.0
	var inset: float = minf(10.0, minf(bounds.size.x, bounds.size.y) * 0.25)
	var x: float = bounds.position.x + inset
	while x <= bounds.end.x - inset:
		var z: float = bounds.position.y + inset
		while z <= bounds.end.y - inset:
			var nearest: float = INF
			for obstacle: Vector3 in obstacles:
				nearest = minf(nearest, Vector2(x - obstacle.x, z - obstacle.z).length())
			if nearest > best_clearance:
				best_clearance = nearest
				best = Vector3(x, hero.global_position.y, z)
			z += 2.5
		x += 2.5
	return best


func _ray_alignment(point: Vector3, camera: Camera3D) -> float:
	var origin: Vector3 = camera.global_position
	var direction: Vector3 = -camera.global_transform.basis.z
	var offset: Vector3 = point - origin
	return (offset - direction * offset.dot(direction)).length()


func test_hero_mode_crosshair_marker_fx_parabola_and_clamped_state() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var world: SkirmishWorld = match_scene.get_world() as SkirmishWorld
	var controller: HeroThirdPersonController = match_scene.get_hero_controller()
	var overlay: HeroModeOverlay = match_scene.get_hero_overlay()
	var fx: HeroRangedProjectileFx = match_scene.get_hero_ranged_fx()
	var service: HeroRangedAttackService = world.get_hero_ranged_service()
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(controller)
	assert_not_null(overlay)
	assert_not_null(fx)
	assert_not_null(service)
	assert_not_null(hero)
	if controller == null or overlay == null or fx == null or service == null or hero == null:
		return
	fx.set_auto_process(false)
	hero.global_position = _find_empty_spot(world, hero)
	world.call("snap_unit_to_ground", hero)
	if world.has_method("_update_visibility"):
		world.call("_update_visibility")
	assert_true(controller.enter_hero_mode(), "entered hero mode")
	for _i: int in range(3):
		await get_scene_tree().process_frame
	Input.action_press("hero_ranged_aim")
	await wait_physics_frames(2)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(controller.is_ranged_aiming(), "holding RMB enters ranged aim")
	var camera: Camera3D = controller.get_camera()
	var definition: HeroDefinition = world.get_player_hero_definition(PLAYER)
	# Neutral ground aim: marker sits at the projected exact aim point, readout shows range/arc.
	var neutral: Dictionary = controller.get_ranged_aim_info()
	assert_true(bool(neutral.get("valid", false)), "crosshair resolves a ground aim point")
	assert_eq(neutral.get("state", &"?"), &"neutral", "ground reticle is neutral")
	assert_false(controller.is_ranged_aim_clamped(), "ground reticle inside range is not clamped")
	assert_false(controller.is_ranged_target_in_range(), "ground reticle has no hostile target")
	var neutral_point: Vector3 = controller.get_ranged_aim_point()
	assert_almost_eq(neutral_point.distance_to(neutral.get("aim_point", Vector3.ZERO) as Vector3), 0.0, 0.0001, "getter matches aim info")
	assert_true(_ray_alignment(neutral_point, camera) < 0.01, "aim point lies on the camera centre ray")
	overlay.refresh_now()
	assert_true(overlay.is_ranged_aim_marker_visible(), "reticle marker visible while aiming on ground")
	assert_eq(overlay.get_ranged_aim_marker_state(), &"neutral", "marker neutral state")
	assert_almost_eq(overlay.get_ranged_aim_marker_screen_position().distance_to(camera.unproject_position(neutral_point)), 0.0, 0.1, "marker projects to the exact aim point")
	var neutral_readout: String = overlay.get_ranged_aim_readout_text()
	assert_true(neutral_readout.contains("/ %d m" % roundi(definition.ranged_range)), "readout shows distance / max range: %s" % neutral_readout)
	assert_true(neutral_readout.contains("arc"), "readout shows trajectory arc: %s" % neutral_readout)
	# Hostile under the reticle flips the marker to target lock.
	var enemy: SkirmishUnitEntity = world._spawn_unit(ENEMY, &"unit.militia", neutral_point)
	assert_not_null(enemy)
	if enemy == null:
		return
	if world.has_method("_update_visibility"):
		world.call("_update_visibility")
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var locked: Dictionary = controller.get_ranged_aim_info()
	assert_eq(locked.get("state", &"?"), &"target", "hostile under reticle locks target state")
	assert_true(controller.is_ranged_target_in_range(), "target lock reports in range")
	assert_eq(controller.get_ranged_target_id(), enemy.entity_id, "target id getter matches reticle enemy")
	assert_eq(controller.get_ranged_target_name(), enemy.get_display_name(), "target name getter matches reticle enemy")
	var locked_point: Vector3 = controller.get_ranged_aim_point()
	assert_true(_ray_alignment(locked_point, camera) < 0.01, "locked aim point lies on the camera centre ray")
	overlay.refresh_now()
	assert_eq(overlay.get_ranged_aim_marker_state(), &"target", "marker shows target lock state")
	assert_true(overlay.get_ranged_aim_readout_text().contains(enemy.get_display_name()), "target readout names the locked enemy")
	assert_almost_eq(overlay.get_ranged_aim_marker_screen_position().distance_to(camera.unproject_position(locked_point)), 0.0, 0.1, "target marker projects to the locked point")
	# Fire: shot `to` is the exact marker point and the FX follows the service parabola.
	var result: Dictionary = controller.perform_ranged_attack()
	assert_true(bool(result.get("ok", false)), "crosshair shot accepted: %s" % str(result))
	assert_true(bool(result.get("exact_aim", false)), "controller sends exact crosshair intent")
	assert_eq(int(result.get("target_entity_id", 0)), enemy.entity_id, "controller shot targets the reticle enemy")
	var shot_to: Vector3 = result.get("to", Vector3.ZERO) as Vector3
	assert_almost_eq(shot_to.distance_to(controller.get_ranged_aim_point()), 0.0, 0.0001, "shot landing equals the reticle aim point")
	assert_true(_ray_alignment(shot_to, camera) < 0.01, "shot landing equals the camera crosshair point")
	var from: Vector3 = result.get("from", Vector3.ZERO) as Vector3
	var launch: Vector3 = result.get("launch_velocity", Vector3.ZERO) as Vector3
	var gravity: float = float(result.get("gravity", 0.0))
	var travel: float = float(result.get("travel_time", 0.0))
	var shot_id: int = int(result.get("shot_id", 0))
	assert_true(travel > 0.05, "ballistic shot has real travel time")
	assert_true(float(result.get("arc_height", 0.0)) > 0.0, "ballistic shot has positive arc height")
	assert_eq(fx.get_active_projectile_count(), 1, "FX slot flying")
	var step_a: float = travel * 0.3
	world.advance(step_a)
	fx.advance(step_a)
	var expected_a: Vector3 = SkirmishHeroRangedRules.compute_ballistic_position(from, launch, gravity, step_a)
	var actual_a: Vector3 = fx.get_active_visual_position(shot_id)
	assert_almost_eq(actual_a.distance_to(expected_a), 0.0, 0.002, "FX projectile position at t matches the service parabola")
	var expected_vel_a: Vector3 = SkirmishHeroRangedRules.compute_ballistic_velocity(launch, gravity, step_a)
	var actual_forward: Vector3 = fx.get_active_visual_forward(shot_id)
	assert_true(actual_forward.normalized().dot(expected_vel_a.normalized()) > 0.998, "arrow nose follows the velocity tangent mid-flight")
	var step_b: float = travel * 0.35
	world.advance(step_b)
	fx.advance(step_b)
	var elapsed_b: float = step_a + step_b
	var expected_b: Vector3 = SkirmishHeroRangedRules.compute_ballistic_position(from, launch, gravity, elapsed_b)
	var actual_b: Vector3 = fx.get_active_visual_position(shot_id)
	assert_almost_eq(actual_b.distance_to(expected_b), 0.0, 0.002, "FX projectile stays on the parabola near apex")
	var chord_y: float = from.lerp(shot_to, clampf(elapsed_b / travel, 0.0, 1.0)).y
	assert_true(actual_b.y > chord_y + 0.01, "mid-arc projectile rises visibly above the straight chord")
	var tangent_b: Vector3 = SkirmishHeroRangedRules.compute_ballistic_velocity(launch, gravity, elapsed_b)
	assert_true(fx.get_active_visual_forward(shot_id).normalized().dot(tangent_b.normalized()) > 0.998, "arrow tangent follows gravity bend")
	var remaining: float = maxf(travel - elapsed_b, 0.0) + 0.05
	world.advance(remaining)
	fx.advance(remaining)
	assert_eq(fx.get_active_projectile_count(), 0, "FX lands and returns to pool")
	assert_true(fx.has_active_impact(), "impact flash active on landing")
	assert_almost_eq(fx.get_last_impact_position().distance_to(shot_to), 0.0, 0.002, "impact flash sits exactly on the crosshair point")
	assert_true(fx.get_last_impact_hit(), "impact flash is the hit variant")
	assert_true(enemy.get_health() < enemy.get_max_health(), "reticle enemy took damage on impact")
	overlay.refresh_now()
	assert_true(overlay.get_toast_text().begins_with("Hit for "), "hit feedback toast after impact: %s" % overlay.get_toast_text())
	assert_true(overlay.is_attack_flash_active(), "hit flashes the crosshair")
	# Clamped out-of-range state: look up toward the horizon, reticle locks at max range.
	_advance(world, definition.ranged_interval + 0.2, 0.05)
	fx.advance(0.5)
	controller.apply_look_delta(Vector2(0.0, -500.0))
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var clamped_info: Dictionary = controller.get_ranged_aim_info()
	assert_true(controller.is_ranged_aim_clamped(), "crosshair beyond weapon range clamps")
	assert_true(bool(clamped_info.get("clamped", false)), "aim info reports clamped")
	assert_eq(clamped_info.get("state", &"?"), &"clamped", "clamped state distinct from neutral/target")
	assert_false(controller.is_ranged_target_in_range(), "clamped reticle never reports target-in-range")
	var clamp_point: Vector3 = controller.get_ranged_aim_point()
	assert_almost_eq(SkirmishHeroRangedRules.planar_distance(hero.global_position, clamp_point), definition.ranged_range, 0.05, "clamped aim point sits at max range")
	var raw_clamp_direction: Vector3 = clamped_info.get("raw_aim_direction", Vector3.ZERO) as Vector3
	assert_almost_eq(controller.get_ranged_aim_distance(), definition.ranged_range, 0.02, "clamped aim distance equals weapon range")
	assert_true(SkirmishHeroRangedRules.is_exact_aim_intent(raw_clamp_direction, float(clamped_info.get("raw_aim_distance", 1.0))), "raw clamped crosshair intent stays exact for the service")
	overlay.refresh_now()
	assert_true(overlay.is_ranged_aim_marker_visible(), "clamped marker stays visible")
	assert_eq(overlay.get_ranged_aim_marker_state(), &"clamped", "marker shows clamped state")
	assert_almost_eq(overlay.get_ranged_aim_marker_screen_position().distance_to(camera.unproject_position(clamp_point)), 0.0, 0.1, "clamped marker projects to the clamped point")
	var clamp_readout: String = overlay.get_ranged_aim_readout_text()
	assert_true(clamp_readout.contains("Max range %d m" % roundi(definition.ranged_range)), "clamped readout explains max range: %s" % clamp_readout)
	var clamped_shot: Dictionary = controller.perform_ranged_attack()
	assert_true(bool(clamped_shot.get("ok", false)), "clamped shot still fires: %s" % str(clamped_shot))
	assert_true(bool(clamped_shot.get("clamped_range", false)), "controller result reports clamped_range")
	assert_eq(int(clamped_shot.get("target_entity_id", -1)), 0, "clamped shot has no target")
	assert_almost_eq((clamped_shot.get("to", Vector3.ZERO) as Vector3).distance_to(clamp_point), 0.0, 0.002, "clamped arrow lands on the clamped reticle point")
	var clamp_travel: float = float(clamped_shot.get("travel_time", 0.0))
	world.advance(clamp_travel + 0.05)
	fx.advance(clamp_travel + 0.05)
	assert_almost_eq(fx.get_last_impact_position().distance_to(clamp_point), 0.0, 0.002, "clamped impact flash at clamped reticle point")
	assert_false(fx.get_last_impact_hit(), "clamped impact uses the miss variant")
	overlay.refresh_now()
	assert_eq(overlay.get_toast_text(), "Missed.", "out-of-range shot resolves as a miss toast")
	assert_true(overlay.is_attack_flash_active(), "miss flashes muted crosshair")
	# Releasing RMB hides the marker/readout; RTS view keeps it hidden.
	Input.action_release("hero_ranged_aim")
	await wait_physics_frames(2)
	await get_scene_tree().process_frame
	overlay.refresh_now()
	assert_false(controller.is_ranged_aiming(), "released ranged aim")
	assert_false(overlay.is_ranged_aim_marker_visible(), "marker hidden when not aiming")
	assert_eq(overlay.get_ranged_aim_readout_text(), "", "readout hidden when not aiming")
	controller.exit_hero_mode(&"toggle")
	await get_scene_tree().process_frame
	overlay.refresh_now()
	assert_false(overlay.is_ranged_aim_marker_visible(), "marker hidden in RTS view")
