extends "res://tests/framework/test_case.gd"
## Headless integration tests for the hero skills through the real SkirmishWorld
## API (world hook from docs/integration/hero_skills.md): world delegates,
## Warhorse mount speed via SkirmishUnitEntity.set_mount_speed_multiplier,
## Mend Allies / Dawn Benediction / Iron Oath / Sandstorm / Hawkeye Volley
## through the world damage pipeline, and Call Retinue following real units.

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
	world.name = "TestHeroSkillsWorld"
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


func _planar(a: Vector3, b: Vector3) -> float:
	return HeroSkillRules.planar_distance(a, b)


func _open_direction(world: SkirmishWorld, origin: Vector3, preferred: Vector3) -> Vector3:
	var bounds: Rect2 = world.get_bounds()
	var candidates: Array[Vector3] = [
		preferred, -preferred, Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD,
	]
	for direction: Vector3 in candidates:
		var flat: Vector3 = SkirmishHeroRangedRules.sanitize_aim_direction(direction)
		if flat == Vector3.ZERO:
			continue
		var probe: Vector3 = origin + flat * 16.0
		if (
			probe.x > bounds.position.x + 3.0 and probe.x < bounds.end.x - 3.0
			and probe.z > bounds.position.y + 3.0 and probe.z < bounds.end.y - 3.0
		):
			return flat
	return Vector3.RIGHT


func _ground(world: SkirmishWorld, xz: Vector3) -> Vector3:
	var bounds: Rect2 = world.get_bounds()
	var x: float = clampf(xz.x, bounds.position.x + 2.0, bounds.end.x - 2.0)
	var z: float = clampf(xz.z, bounds.position.y + 2.0, bounds.end.y - 2.0)
	return Vector3(x, world._ground_height_at(x, z), z)


func _has_hostile_near(
	world: SkirmishWorld, player_id: int, origin: Vector3, radius: float
) -> bool:
	for hostile_id: int in world.get_hostile_player_ids(player_id):
		for unit: SkirmishUnitEntity in world.get_units(hostile_id):
			if unit != null and unit.is_alive() \
					and _planar(unit.global_position, origin) <= radius:
				return true
		for building: BuildingEntity in world.get_buildings(hostile_id):
			if building != null and building.is_alive() \
					and _planar(building.global_position, origin) <= radius:
				return true
	return false


func _is_open_clearing(world: SkirmishWorld, x: float, z: float, radius: float) -> bool:
	var bounds: Rect2 = world.get_bounds()
	if not bounds.grow(-2.0).has_point(Vector2(x, z)):
		return false
	if world.is_position_blocked_for_unit(x, z, 0.5, &"land"):
		return false
	for step: int in range(24):
		var angle: float = TAU * float(step) / 24.0
		for ring: int in range(1, int(radius) + 1):
			var px: float = x + cos(angle) * float(ring)
			var pz: float = z + sin(angle) * float(ring)
			if not bounds.grow(-1.0).has_point(Vector2(px, pz)):
				return false
			if world.is_position_blocked_for_unit(px, pz, 0.4, &"land"):
				return false
	return true


func _slots_clear(world: SkirmishWorld, origin: Vector3, yaw: float) -> bool:
	var bounds: Rect2 = world.get_bounds()
	for slot_index: int in range(HeroSkillRules.RETINUE_MAX_UNITS):
		var slot: Vector3 = HeroSkillRules.get_retinue_slot_position(origin, yaw, slot_index)
		var point: Vector3 = HeroSkillRules.clamp_position_to_bounds(
			slot, bounds, HeroSkillRules.SLOT_BOUNDS_INSET
		)
		if world.is_position_blocked_for_unit(point.x, point.z, 0.38, &"land"):
			return false
	return true


## Moves [param hero] to a genuinely open clearing away from hostile forces
## and faces it toward an open direction. Returns that ground direction.
func _relocate_hero(world: SkirmishWorld, hero: SkirmishUnitEntity) -> Vector3:
	var bounds: Rect2 = world.get_bounds()
	var base: Vector3 = world._spawn_position_for_player(hero.owner_player_id)
	var preferred: Vector3 = _open_direction(
		world, hero.global_position, hero.global_position - base
	)
	var directions: Array[Vector3] = [
		preferred, -preferred, Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD,
	]
	var candidates: Array[Vector2] = []
	for gx: int in range(int(bounds.position.x) + 5, int(bounds.end.x) - 4, 3):
		for gz: int in range(int(bounds.position.y) + 5, int(bounds.end.y) - 4, 3):
			candidates.append(Vector2(float(gx), float(gz)))
	for candidate: Vector2 in candidates:
		var target := Vector3(
			candidate.x, world._ground_height_at(candidate.x, candidate.y), candidate.y
		)
		if not _is_open_clearing(world, candidate.x, candidate.y, 9.0):
			continue
		if _has_hostile_near(world, hero.owner_player_id, target, 14.0):
			continue
		var chosen: Vector3 = Vector3.ZERO
		for direction: Vector3 in directions:
			if direction == Vector3.ZERO:
				continue
			if not _slots_clear(world, target, SkirmishHeroRules.get_facing_yaw(direction)):
				continue
			chosen = direction
			break
		if chosen == Vector3.ZERO:
			continue
		hero.global_position = target
		hero.rotation.y = SkirmishHeroRules.get_facing_yaw(chosen)
		return chosen
	var fallback: Vector3 = _open_direction(
		world, hero.global_position, hero.global_position - base
	)
	var fallback_pos: Vector3 = _ground(world, hero.global_position + fallback * 7.0)
	hero.global_position = fallback_pos
	hero.rotation.y = SkirmishHeroRules.get_facing_yaw(fallback)
	return fallback


func _spawn_own(world: SkirmishWorld, unit_id: StringName, pos: Vector3) -> SkirmishUnitEntity:
	var unit: SkirmishUnitEntity = world._spawn_unit(PLAYER, unit_id, _ground(world, pos))
	assert_not_null(unit, "%s spawned" % String(unit_id))
	return unit


func _spawn_hostile(world: SkirmishWorld, unit_id: StringName, pos: Vector3) -> SkirmishUnitEntity:
	var unit: SkirmishUnitEntity = world._spawn_unit(ENEMY, unit_id, _ground(world, pos))
	assert_not_null(unit, "hostile %s spawned" % String(unit_id))
	return unit


func _hurt(unit: SkirmishUnitEntity, amount: float) -> void:
	unit.get_state().apply_damage(amount)


func _health(unit: SkirmishUnitEntity) -> float:
	return unit.get_state().get_current_health()


func _heal_full(unit: SkirmishUnitEntity) -> void:
	if unit != null and unit.is_alive():
		unit.get_state().heal(100000.0)


func _sort_ids(ids: Array[int]) -> Array[int]:
	var sorted: Array[int] = ids.duplicate()
	sorted.sort()
	return sorted


func test_world_delegates_mount_toggle_speed_signals_and_cooldown() -> void:
	var world: SkirmishWorld = await _create_world({PLAYER: &"nation.aurelith", ENEMY: &"nation.ironvale"})
	var service: HeroSkillService = world.get_hero_skill_service()
	assert_not_null(service, "world exposes the hero skill service")
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	if service == null or hero == null:
		return
	var used: Array[Dictionary] = []
	var mount_events: Array[Dictionary] = []
	var messages: Array[String] = []
	world.hero_skill_used.connect(func(payload: Dictionary) -> void: used.append(payload))
	world.hero_mount_changed.connect(func(player_id: int, mounted: bool) -> void:
		mount_events.append({"player_id": player_id, "mounted": mounted})
	)
	world.feedback.connect(func(player_id: int, message: String, _is_error: bool) -> void:
		if player_id == PLAYER and not message.to_lower().contains("sheep"):
			messages.append(message)
	)
	var skills: Array[Dictionary] = world.get_hero_skills(PLAYER)
	assert_eq(skills.size(), 4, "Aurelith hero exposes 3 universal + 1 nation skill")
	assert_eq(skills[0].get("ability_id", &""), &"ability.warhorse")
	assert_eq(skills[0].get("kind", &""), &"toggle")
	assert_true(bool(skills[0].get("ready", false)))
	assert_eq(skills[3].get("ability_id", &""), &"ability.dawn_benediction")
	assert_eq(world.can_use_hero_skill(PLAYER, &"ability.warhorse").get("reason", &"?"), &"")
	assert_eq(world.request_hero_skill(PLAYER, &"ability.iron_oath").get("reason", &""), &"unknown_skill", "other nation skill is unknown")
	var base_speed: float = hero.get_move_speed()
	assert_almost_eq(hero.get_mount_speed_multiplier(), 1.0, 0.001)
	var mounted: Dictionary = world.request_hero_toggle_mount(PLAYER, hero.entity_id)
	assert_true(bool(mounted.get("ok", false)), "mount accepted: %s" % str(mounted))
	assert_eq(mounted.get("mounted", false), true)
	assert_eq(mounted.get("impact_point", Vector3.ONE) as Vector3, hero.global_position)
	assert_true(world.is_hero_mounted(PLAYER))
	assert_almost_eq(hero.get_move_speed(), base_speed * 1.45, 0.001, "mounted speed = base * 1.45")
	assert_almost_eq(hero.get_mount_speed_multiplier(), 1.45, 0.001)
	assert_eq(mount_events, [{"player_id": PLAYER, "mounted": true}] as Array[Dictionary])
	assert_eq(used.size(), 1)
	assert_eq(used[0].get("ability_id", &""), &"ability.warhorse")
	assert_eq(used[0].get("hero_entity_id", 0), hero.entity_id)
	assert_eq(used[0].get("mounted", false), true)
	assert_eq(messages, ["Warhorse mounted."] as Array[String])
	var wrong_hero: Dictionary = world.request_hero_toggle_mount(PLAYER, 999999)
	assert_false(bool(wrong_hero.get("ok", true)))
	assert_eq(wrong_hero.get("reason", &""), &"no_hero")
	var blocked: Dictionary = world.request_hero_skill(PLAYER, &"ability.warhorse")
	assert_eq(blocked.get("reason", &""), &"on_cooldown")
	assert_almost_eq(float(blocked.get("cooldown_remaining", 0.0)), 2.0, 0.001)
	assert_true(service.is_hero_mounted(PLAYER), "rejected toggle keeps mount")
	var info: Array[Dictionary] = world.get_hero_skills(PLAYER)
	assert_false(bool(info[0].get("ready", true)))
	assert_eq(info[0].get("reason", &""), &"on_cooldown")
	assert_almost_eq(float(info[0].get("cooldown_remaining", 0.0)), 2.0, 0.001)
	_advance(world, 2.1)
	assert_almost_eq(service.get_skill_cooldown_remaining(PLAYER, &"ability.warhorse"), 0.0, 0.001, "world.advance ticks cooldowns")
	assert_true(bool(world.get_hero_skills(PLAYER)[0].get("ready", false)))
	var dismounted: Dictionary = world.request_hero_toggle_mount(PLAYER, hero.entity_id)
	assert_true(bool(dismounted.get("ok", false)))
	assert_eq(dismounted.get("mounted", true), false)
	assert_false(world.is_hero_mounted(PLAYER))
	assert_almost_eq(hero.get_move_speed(), base_speed, 0.001, "dismounted speed restored")
	assert_almost_eq(hero.get_mount_speed_multiplier(), 1.0, 0.001)
	assert_eq(mount_events.size(), 2)
	assert_eq(mount_events[1], {"player_id": PLAYER, "mounted": false})
	assert_eq(messages, ["Warhorse mounted.", "Dismounted."] as Array[String])
	assert_eq(used.size(), 2)
	assert_eq(used[1].get("mounted", true), false)


func test_world_mend_allies_and_dawn_benediction_heal_and_cool_down() -> void:
	var world: SkirmishWorld = await _create_world({PLAYER: &"nation.aurelith", ENEMY: &"nation.ironvale"})
	var service: HeroSkillService = world.get_hero_skill_service()
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	if service == null or hero == null:
		return
	_relocate_hero(world, hero)
	var messages: Array[String] = []
	world.feedback.connect(func(player_id: int, message: String, _is_error: bool) -> void:
		if player_id == PLAYER and not message.to_lower().contains("sheep"):
			messages.append(message)
	)
	var ally_a: SkirmishUnitEntity = _spawn_own(world, &"unit.militia", hero.global_position + Vector3(2.0, 0.0, 0.0))
	var ally_b: SkirmishUnitEntity = _spawn_own(world, &"unit.archer", hero.global_position + Vector3(7.0, 0.0, 0.0))
	var far_ally: SkirmishUnitEntity = _spawn_own(world, &"unit.militia", hero.global_position + Vector3(9.0, 0.0, 0.0))
	if ally_a == null or ally_b == null or far_ally == null:
		return
	var hero_max: float = hero.get_max_health()
	_hurt(hero, 100.0)
	_hurt(ally_a, 15.0)
	_hurt(ally_b, 45.0)
	_hurt(far_ally, 20.0)
	var mend: Dictionary = world.request_hero_skill(PLAYER, &"ability.mend_allies")
	assert_true(bool(mend.get("ok", false)), "Mend Allies accepted: %s" % str(mend))
	assert_eq(mend.get("affected_ids", [] as Array[int]), _sort_ids([hero.entity_id, ally_a.entity_id] as Array[int]), "hero + militia in 6 m")
	assert_almost_eq(float(mend.get("healed_total", 0.0)), 50.0, 0.001, "35 to hero + 15 to militia")
	assert_almost_eq(float(mend.get("radius", 0.0)), 6.0, 0.001)
	assert_almost_eq(float(mend.get("cooldown_remaining", 0.0)), 18.0, 0.001)
	assert_almost_eq(_health(hero), hero_max - 65.0, 0.001)
	assert_almost_eq(_health(ally_a), ally_a.get_max_health(), 0.001)
	assert_almost_eq(_health(ally_b), ally_b.get_max_health() - 45.0, 0.001, "ally at 7 m is outside Mend radius")
	assert_almost_eq(_health(far_ally), far_ally.get_max_health() - 20.0, 0.001, "ally at 9 m untouched")
	assert_eq(messages, ["Mend Allies restored 50 health to 2 units."] as Array[String])
	assert_eq(world.can_use_hero_skill(PLAYER, &"ability.mend_allies").get("reason", &""), &"on_cooldown")
	_advance(world, 5.0)
	assert_almost_eq(service.get_skill_cooldown_remaining(PLAYER, &"ability.mend_allies"), 13.0, 0.1, "world.advance ticks Mend cooldown")
	_advance(world, 13.2)
	assert_almost_eq(service.get_skill_cooldown_remaining(PLAYER, &"ability.mend_allies"), 0.0, 0.001)
	# Nobody within 6 m is wounded: Mend Allies fails no_targets without cooldown.
	for unit: SkirmishUnitEntity in [hero, ally_a, ally_b, far_ally]:
		_heal_full(unit)
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		_heal_full(unit)
	var none_verdict: Dictionary = world.can_use_hero_skill(PLAYER, &"ability.mend_allies")
	assert_false(bool(none_verdict.get("ok", true)))
	assert_eq(none_verdict.get("reason", &""), &"no_targets")
	var none: Dictionary = world.request_hero_skill(PLAYER, &"ability.mend_allies")
	assert_false(bool(none.get("ok", true)))
	assert_eq(none.get("reason", &""), &"no_targets")
	assert_almost_eq(float(none.get("cooldown_remaining", -1.0)), 0.0, 0.001, "no_targets spends no cooldown")
	# Dawn Benediction: 8 m radius, +70 including full-health casts.
	_hurt(far_ally, 20.0)
	_hurt(hero, 100.0)
	_hurt(ally_b, 45.0)
	var dawn: Dictionary = world.request_hero_skill(PLAYER, &"ability.dawn_benediction")
	assert_true(bool(dawn.get("ok", false)), "Dawn Benediction accepted: %s" % str(dawn))
	assert_eq(dawn.get("affected_ids", [] as Array[int]), _sort_ids([hero.entity_id, ally_b.entity_id] as Array[int]), "hero + ally at 7 m")
	assert_almost_eq(float(dawn.get("healed_total", 0.0)), 115.0, 0.001, "70 to hero + 45 to archer (capped)")
	assert_almost_eq(float(dawn.get("cooldown_remaining", 0.0)), 30.0, 0.001)
	assert_almost_eq(float(dawn.get("radius", 0.0)), 8.0, 0.001)
	assert_almost_eq(_health(hero), hero_max - 30.0, 0.001)
	assert_almost_eq(_health(ally_b), ally_b.get_max_health(), 0.001, "archer at 7 m healed to full")
	assert_almost_eq(_health(far_ally), far_ally.get_max_health() - 20.0, 0.001, "ally at 9 m outside Dawn radius")
	assert_eq(messages[1], "Dawn Benediction restored 115 health to 2 units.")
	_advance(world, 30.2)
	assert_almost_eq(service.get_skill_cooldown_remaining(PLAYER, &"ability.dawn_benediction"), 0.0, 0.001, "Dawn cooldown elapses on world.advance")
	assert_true(bool(world.can_use_hero_skill(PLAYER, &"ability.dawn_benediction").get("ok", false)))


func test_world_call_retinue_follows_engages_resumes_and_releases() -> void:
	var world: SkirmishWorld = await _create_world({PLAYER: &"nation.aurelith", ENEMY: &"nation.ironvale"})
	var service: HeroSkillService = world.get_hero_skill_service()
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	if service == null or hero == null:
		return
	var direction: Vector3 = _relocate_hero(world, hero)
	var messages: Array[String] = []
	world.feedback.connect(func(player_id: int, message: String, _is_error: bool) -> void:
		if player_id == PLAYER and not message.to_lower().contains("sheep"):
			messages.append(message)
	)
	var m1: SkirmishUnitEntity = _spawn_own(world, &"unit.militia", hero.global_position + Vector3(1.0, 0.0, 0.0))
	var m2: SkirmishUnitEntity = _spawn_own(world, &"unit.militia", hero.global_position + Vector3(1.5, 0.0, 0.5))
	if m1 == null or m2 == null:
		return
	var bounds: Rect2 = world.get_bounds()
	var called: Dictionary = world.request_hero_skill(PLAYER, &"ability.call_retinue")
	assert_true(bool(called.get("ok", false)), "Call Retinue accepted: %s" % str(called))
	var retinue_ids: Array[int] = called.get("retinue_ids", [] as Array[int]) as Array[int]
	assert_true(retinue_ids.has(m1.entity_id) and retinue_ids.has(m2.entity_id), "spawned soldiers joined: %s" % str(retinue_ids))
	assert_true(retinue_ids.size() >= 2 and retinue_ids.size() <= HeroSkillRules.RETINUE_MAX_UNITS)
	assert_eq(service.get_retinue_unit_ids(PLAYER), retinue_ids, "service roster equals result")
	assert_almost_eq(float(called.get("cooldown_remaining", 0.0)), 12.0, 0.001)
	assert_eq(messages, ["%d soldiers fell in beside your hero." % retinue_ids.size()] as Array[String])
	for slot_index: int in range(retinue_ids.size()):
		var member: SkirmishUnitEntity = world.get_unit_by_id(retinue_ids[slot_index])
		assert_not_null(member)
		if member == null:
			continue
		var slot: Vector3 = HeroSkillRules.clamp_position_to_bounds(
			HeroSkillRules.get_retinue_slot_position(hero.global_position, hero.rotation.y, slot_index),
			bounds, HeroSkillRules.SLOT_BOUNDS_INSET
		)
		assert_true(member.get_task() == SkirmishUnitEntity.TASK_MOVE or member.get_task() == SkirmishUnitEntity.TASK_IDLE, "member %d follows" % slot_index)
		if member.get_task() == SkirmishUnitEntity.TASK_MOVE:
			assert_true(_planar(member.get_move_target(), slot) <= 0.05, "member %d walks to its slot" % slot_index)
	# Followers walk to their slots and settle.
	_advance(world, 5.0)
	for slot_index: int in range(retinue_ids.size()):
		var member: SkirmishUnitEntity = world.get_unit_by_id(retinue_ids[slot_index])
		if member == null:
			continue
		var slot: Vector3 = HeroSkillRules.clamp_position_to_bounds(
			HeroSkillRules.get_retinue_slot_position(hero.global_position, hero.rotation.y, slot_index),
			bounds, HeroSkillRules.SLOT_BOUNDS_INSET
		)
		assert_eq(member.get_task(), SkirmishUnitEntity.TASK_IDLE, "member %d settled at slot" % slot_index)
		assert_true(_planar(member.global_position, slot) <= 1.6, "member %d stands near its slot (%.2f m)" % [slot_index, _planar(member.global_position, slot)])
	assert_eq(service.get_retinue_unit_ids(PLAYER), retinue_ids, "settled followers stay in the retinue")
	# Hero moves: after the 0.25 s throttle followers re-target the new slots.
	var moved_pos: Vector3 = _ground(world, hero.global_position + direction * 6.0)
	hero.global_position = moved_pos
	_advance(world, 0.5)
	var moving_count: int = 0
	for member_id: int in retinue_ids:
		var member: SkirmishUnitEntity = world.get_unit_by_id(member_id)
		if member != null and member.get_task() == SkirmishUnitEntity.TASK_MOVE:
			moving_count += 1
	assert_true(moving_count > 0, "followers re-issue move orders after the hero moved 6 m")
	_advance(world, 5.0)
	for slot_index: int in range(retinue_ids.size()):
		var member: SkirmishUnitEntity = world.get_unit_by_id(retinue_ids[slot_index])
		if member == null:
			continue
		var slot: Vector3 = HeroSkillRules.clamp_position_to_bounds(
			HeroSkillRules.get_retinue_slot_position(hero.global_position, hero.rotation.y, slot_index),
			bounds, HeroSkillRules.SLOT_BOUNDS_INSET
		)
		assert_true(_planar(member.global_position, slot) <= 1.6, "member %d caught up at its new slot (%.2f m)" % [slot_index, _planar(member.global_position, slot)])
	# A hostile within 8 m of the hero pulls the retinue into an attack order.
	var enemy: SkirmishUnitEntity = _spawn_hostile(world, &"unit.militia", hero.global_position + direction * 5.0)
	if enemy == null:
		return
	_advance(world, 0.1)
	for follower: SkirmishUnitEntity in [m1, m2]:
		assert_eq(follower.get_task(), SkirmishUnitEntity.TASK_ATTACK, "follower attacks the nearby hostile")
		assert_eq(follower.get_task_target_id(), enemy.entity_id, "attacks the hostile entity id")
	assert_eq(service.get_retinue_unit_ids(PLAYER), retinue_ids, "engaging followers stay in the retinue")
	_advance(world, 0.4)
	assert_eq(m1.get_task_target_id(), enemy.entity_id, "attack order is held while the target lives")
	assert_true(enemy.is_alive(), "militia has not killed the target in 0.4 s")
	# Target dies: the world clears attackers and the retinue resumes following.
	world._apply_damage_to_entity(enemy, 100000.0, hero)
	assert_false(enemy.is_alive(), "hostile killed")
	_advance(world, 0.4)
	assert_eq(service.get_retinue_unit_ids(PLAYER), retinue_ids, "followers survive target death")
	for follower: SkirmishUnitEntity in [m1, m2]:
		assert_true(follower.get_task() != SkirmishUnitEntity.TASK_ATTACK, "follower resumes following after target death")
	# Manual move order releases only that follower and keeps its order.
	var manual_dest: Vector3 = _ground(world, m1.global_position - direction * 5.0)
	assert_true(world.request_move(PLAYER, [m1.entity_id] as Array[int], manual_dest), "manual move accepted")
	_advance(world, 0.1)
	var after_release: Array[int] = service.get_retinue_unit_ids(PLAYER)
	assert_false(after_release.has(m1.entity_id), "manually ordered follower released")
	assert_true(after_release.has(m2.entity_id), "other follower stays")
	assert_eq(m1.get_task(), SkirmishUnitEntity.TASK_MOVE, "released follower keeps its manual move order")
	# Hero death clears the retinue.
	world._apply_damage_to_entity(hero, 100000.0, null)
	assert_false(hero.is_alive(), "hero killed")
	_advance(world, 0.1)
	assert_eq(service.get_retinue_unit_ids(PLAYER), [] as Array[int], "hero death clears the retinue")
	assert_eq(world.request_hero_skill(PLAYER, &"ability.call_retinue").get("reason", &""), &"hero_dead")
	assert_false(world.is_hero_mounted(PLAYER))


func test_world_sandstorm_and_iron_oath_damage_through_the_combat_pipeline() -> void:
	var world: SkirmishWorld = await _create_world({PLAYER: &"nation.dunescar", ENEMY: &"nation.aurelith"})
	var service: HeroSkillService = world.get_hero_skill_service()
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	if service == null or hero == null:
		return
	var direction: Vector3 = _relocate_hero(world, hero)
	var perp := Vector3(-direction.z, 0.0, direction.x)
	var near_one: SkirmishUnitEntity = _spawn_hostile(world, &"unit.militia", hero.global_position + direction * 3.0)
	var near_two: SkirmishUnitEntity = _spawn_hostile(world, &"unit.archer", hero.global_position - direction * 4.0)
	var far_enemy: SkirmishUnitEntity = _spawn_hostile(world, &"unit.militia", hero.global_position + direction * 9.0)
	var ally: SkirmishUnitEntity = _spawn_own(world, &"unit.militia", hero.global_position + perp * 1.5)
	var barracks: BuildingEntity = world._spawn_building(
		ENEMY, &"building.barracks", _ground(world, hero.global_position + perp * 4.0), true
	)
	assert_not_null(barracks, "enemy barracks spawned near the hero")
	if near_one == null or near_two == null or far_enemy == null or ally == null or barracks == null:
		return
	var before: Dictionary = {
		"one": _health(near_one), "two": _health(near_two), "far": _health(far_enemy),
		"ally": _health(ally), "building": barracks.get_health(),
	}
	var sandstorm: Dictionary = world.request_hero_skill(PLAYER, &"ability.sandstorm")
	assert_true(bool(sandstorm.get("ok", false)), "Sandstorm accepted: %s" % str(sandstorm))
	assert_eq(sandstorm.get("affected_ids", [] as Array[int]), _sort_ids([near_one.entity_id, near_two.entity_id] as Array[int]), "only hostile units within 6 m")
	assert_almost_eq(float(sandstorm.get("cooldown_remaining", 0.0)), 25.0, 0.001)
	assert_almost_eq(float(sandstorm.get("radius", 0.0)), 6.0, 0.001)
	var delta_one: float = float(before["one"]) - _health(near_one)
	var delta_two: float = float(before["two"]) - _health(near_two)
	assert_true(delta_one > 0.0, "near militia took damage")
	assert_true(delta_two > 0.0, "near archer took damage")
	assert_almost_eq(float(sandstorm.get("damage_total", 0.0)), delta_one + delta_two, 0.01, "damage_total equals health actually removed")
	assert_almost_eq(_health(far_enemy), float(before["far"]), 0.001, "hostile at 9 m untouched")
	assert_almost_eq(_health(ally), float(before["ally"]), 0.001, "ally untouched")
	assert_almost_eq(barracks.get_health(), float(before["building"]), 0.001, "Sandstorm hits units only, not buildings")
	# Iron Oath in an Ironvale world: heal 6 m + damage 5 m, units only.
	var oath_world: SkirmishWorld = await _create_world({PLAYER: &"nation.ironvale", ENEMY: &"nation.aurelith"})
	var oath_service: HeroSkillService = oath_world.get_hero_skill_service()
	var oath_hero: SkirmishUnitEntity = oath_world.get_hero_unit(PLAYER)
	assert_not_null(oath_hero)
	if oath_service == null or oath_hero == null:
		return
	var oath_dir: Vector3 = _relocate_hero(oath_world, oath_hero)
	var oath_perp := Vector3(-oath_dir.z, 0.0, oath_dir.x)
	var hero_max: float = oath_hero.get_max_health()
	_hurt(oath_hero, 50.0)
	var near_ally: SkirmishUnitEntity = _spawn_own(oath_world, &"unit.militia", oath_hero.global_position + oath_dir * 5.5)
	var far_ally: SkirmishUnitEntity = _spawn_own(oath_world, &"unit.archer", oath_hero.global_position - oath_dir * 6.8)
	var enemy_in: SkirmishUnitEntity = _spawn_hostile(oath_world, &"unit.militia", oath_hero.global_position + oath_perp * 4.5)
	var enemy_edge: SkirmishUnitEntity = _spawn_hostile(oath_world, &"unit.archer", oath_hero.global_position - oath_dir * 5.6)
	var oath_barracks: BuildingEntity = oath_world._spawn_building(
		ENEMY, &"building.barracks", _ground(oath_world, oath_hero.global_position + oath_dir * 2.5), true
	)
	assert_not_null(oath_barracks, "enemy barracks spawned")
	if near_ally == null or far_ally == null or enemy_in == null or enemy_edge == null or oath_barracks == null:
		return
	_hurt(near_ally, 10.0)
	_hurt(far_ally, 10.0)
	var enemy_before: float = _health(enemy_in)
	var edge_before: float = _health(enemy_edge)
	var barracks_before: float = oath_barracks.get_health()
	var oath: Dictionary = oath_world.request_hero_skill(PLAYER, &"ability.iron_oath")
	assert_true(bool(oath.get("ok", false)), "Iron Oath accepted: %s" % str(oath))
	assert_eq(oath.get("affected_ids", [] as Array[int]), _sort_ids([oath_hero.entity_id, near_ally.entity_id, enemy_in.entity_id] as Array[int]), "healed allies + damaged enemy")
	assert_almost_eq(float(oath.get("healed_total", 0.0)), 45.0, 0.001, "35 to hero + 10 to militia")
	assert_almost_eq(float(oath.get("damage_total", 0.0)), enemy_before - _health(enemy_in), 0.01, "damage_total equals health actually removed")
	assert_true(enemy_before - _health(enemy_in) > 0.0, "enemy in 5 m took damage")
	assert_almost_eq(float(oath.get("cooldown_remaining", 0.0)), 28.0, 0.001)
	assert_almost_eq(_health(oath_hero), hero_max - 15.0, 0.001, "hero healed 35 of 50 missing")
	assert_almost_eq(_health(near_ally), near_ally.get_max_health(), 0.001, "ally at 5.5 m healed to full")
	assert_almost_eq(_health(far_ally), far_ally.get_max_health() - 10.0, 0.001, "ally at 6.8 m outside heal radius")
	assert_almost_eq(_health(enemy_edge), edge_before, 0.001, "enemy at 5.6 m outside damage radius")
	assert_almost_eq(oath_barracks.get_health(), barracks_before, 0.001, "Iron Oath does not damage buildings")
	assert_false(oath_world.is_hero_mounted(PLAYER), "Iron Oath does not toggle the mount")


func test_world_hawkeye_volley_aims_damages_and_enforces_range_and_bounds() -> void:
	var world: SkirmishWorld = await _create_world({PLAYER: &"nation.thornwood", ENEMY: &"nation.aurelith"})
	var service: HeroSkillService = world.get_hero_skill_service()
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	if service == null or hero == null:
		return
	var direction: Vector3 = _relocate_hero(world, hero)
	var perp := Vector3(-direction.z, 0.0, direction.x)
	var impact_guess: Vector3 = hero.global_position + direction * 8.0
	var near_one: SkirmishUnitEntity = _spawn_hostile(world, &"unit.militia", impact_guess)
	var near_two: SkirmishUnitEntity = _spawn_hostile(world, &"unit.archer", impact_guess + perp * 2.5)
	var far_enemy: SkirmishUnitEntity = _spawn_hostile(world, &"unit.militia", impact_guess + direction * 5.0)
	var ally: SkirmishUnitEntity = _spawn_own(world, &"unit.militia", impact_guess - perp * 2.0)
	if near_one == null or near_two == null or far_enemy == null or ally == null:
		return
	var ally_health: float = _health(ally)
	var far_health: float = _health(far_enemy)
	var near_one_before: float = _health(near_one)
	var near_two_before: float = _health(near_two)
	var volley: Dictionary = world.request_hero_skill(PLAYER, &"ability.hawkeye_volley")
	assert_true(bool(volley.get("ok", false)), "Hawkeye Volley accepted: %s" % str(volley))
	var impact: Vector3 = volley.get("impact_point", Vector3.ZERO) as Vector3
	assert_almost_eq(impact.x, impact_guess.x, 0.01, "zero target lands 8 m forward (x)")
	assert_almost_eq(impact.z, impact_guess.z, 0.01, "zero target lands 8 m forward (z)")
	assert_almost_eq(float(volley.get("radius", 0.0)), 3.5, 0.001)
	assert_almost_eq(float(volley.get("cooldown_remaining", 0.0)), 22.0, 0.001)
	assert_eq(volley.get("affected_ids", [] as Array[int]), _sort_ids([near_one.entity_id, near_two.entity_id] as Array[int]), "enemies within 3.5 m of the impact")
	var delta_one: float = near_one_before - _health(near_one)
	var delta_two: float = near_two_before - _health(near_two)
	assert_true(delta_one > 0.0 and delta_two > 0.0, "both enemies took pierce damage")
	assert_almost_eq(float(volley.get("damage_total", 0.0)), delta_one + delta_two, 0.01, "damage_total equals health removed")
	assert_almost_eq(_health(far_enemy), far_health, 0.001, "enemy 5 m from impact untouched")
	assert_almost_eq(_health(ally), ally_health, 0.001, "allies are never hit")
	# On cooldown, then out-of-range and out-of-bounds rejections spend no cooldown.
	_advance(world, 22.1)
	assert_almost_eq(service.get_skill_cooldown_remaining(PLAYER, &"ability.hawkeye_volley"), 0.0, 0.001)
	var too_far: Dictionary = world.request_hero_skill(
		PLAYER, &"ability.hawkeye_volley", hero.global_position + direction * 20.0
	)
	assert_false(bool(too_far.get("ok", true)))
	assert_eq(too_far.get("reason", &""), &"out_of_range")
	assert_almost_eq(float(too_far.get("cooldown_remaining", -1.0)), 0.0, 0.001, "out_of_range spends no cooldown")
	assert_eq(world.can_use_hero_skill(PLAYER, &"ability.hawkeye_volley").get("reason", &"?"), &"")
	var bounds: Rect2 = world.get_bounds()
	var edge_pos := Vector3(bounds.end.x - 1.0, 0.0, bounds.position.y + bounds.size.y * 0.5)
	edge_pos.y = world._ground_height_at(edge_pos.x, edge_pos.z)
	hero.global_position = edge_pos
	hero.rotation.y = SkirmishHeroRules.get_facing_yaw(Vector3(1.0, 0.0, 0.0))
	var outside: Vector3 = Vector3(bounds.end.x + 1.0, 0.0, edge_pos.z)
	var out_of_bounds: Dictionary = world.request_hero_skill(PLAYER, &"ability.hawkeye_volley", outside)
	assert_eq(out_of_bounds.get("reason", &""), &"out_of_range", "target outside map bounds rejected")
	var edge_forward: Dictionary = world.request_hero_skill(PLAYER, &"ability.hawkeye_volley")
	assert_eq(edge_forward.get("reason", &""), &"out_of_range", "forward fallback from the map edge rejected")
	# Valid aimed cast inside bounds lands on the requested point.
	var aimed_point: Vector3 = _ground(world, edge_pos - Vector3(6.0, 0.0, 0.0))
	far_enemy.global_position = aimed_point
	far_enemy.global_position.y = aimed_point.y
	var aimed: Dictionary = world.request_hero_skill(PLAYER, &"ability.hawkeye_volley", aimed_point)
	assert_true(bool(aimed.get("ok", false)), "aimed volley accepted: %s" % str(aimed))
	var aimed_impact: Vector3 = aimed.get("impact_point", Vector3.ZERO) as Vector3
	assert_almost_eq(aimed_impact.x, aimed_point.x, 0.01)
	assert_almost_eq(aimed_impact.z, aimed_point.z, 0.01)
	assert_true((aimed.get("affected_ids", [] as Array[int]) as Array).has(far_enemy.entity_id), "enemy at the aimed point is hit")
	assert_true(float(aimed.get("damage_total", 0.0)) > 0.0)
	assert_almost_eq(hero.rotation.y, -PI * 0.5, 0.05, "hero faces the impact point (-X)")


func test_world_validation_inactive_disabled_unknown_hero_dead_and_ended() -> void:
	var pending: SkirmishWorld = await _create_world(
		{PLAYER: &"nation.aurelith", ENEMY: &"nation.ironvale"}, HEROES_ON, false
	)
	var pre_start: Dictionary = pending.request_hero_skill(PLAYER, &"ability.warhorse")
	assert_false(bool(pre_start.get("ok", true)))
	assert_eq(pre_start.get("reason", &""), &"match_inactive", "pre-start request rejected")
	assert_eq(pending.can_use_hero_skill(PLAYER, &"ability.mend_allies").get("reason", &""), &"match_inactive")
	for entry: Dictionary in pending.get_hero_skills(PLAYER):
		assert_false(bool(entry.get("ready", true)), "no skill is ready before start")
		assert_eq(entry.get("reason", &""), &"match_inactive", "pre-start info entries report match_inactive")
	pending.start_match()
	var world: SkirmishWorld = pending
	var service: HeroSkillService = world.get_hero_skill_service()
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(service)
	assert_not_null(hero)
	if service == null or hero == null:
		return
	assert_eq(world.get_hero_skills(PLAYER).size(), 4, "skills available once the match starts")
	assert_eq(world.request_hero_skill(PLAYER, &"ability.unknown").get("reason", &""), &"unknown_skill")
	assert_eq(world.request_hero_skill(PLAYER, &"ability.sandstorm").get("reason", &""), &"unknown_skill", "other nation skill rejected")
	assert_eq(world.request_hero_toggle_mount(PLAYER, 424242).get("reason", &""), &"no_hero", "stale hero entity id rejected")
	assert_true(bool(world.request_hero_skill(PLAYER, &"ability.warhorse").get("ok", false)))
	world._apply_damage_to_entity(hero, 100000.0, null)
	assert_false(hero.is_alive(), "hero killed through the world")
	assert_true(world.has_fallen_hero(PLAYER), "world records the fallen hero")
	_advance(world, 0.1)
	assert_false(world.is_hero_mounted(PLAYER), "hero death clears the mount")
	assert_eq(world.get_hero_skills(PLAYER)[0].get("reason", &""), &"hero_dead")
	var dead: Dictionary = world.request_hero_skill(PLAYER, &"ability.call_retinue")
	assert_eq(dead.get("reason", &""), &"hero_dead")
	assert_almost_eq(float(dead.get("cooldown_remaining", -1.0)), 0.0, 0.001)
	world._match_over = true
	var ended: Dictionary = world.request_hero_skill(PLAYER, &"ability.warhorse")
	assert_eq(ended.get("reason", &""), &"match_inactive", "ended match rejects skills")
	# Heroes disabled world: delegates exist but every skill reports heroes_disabled.
	var disabled: SkirmishWorld = await _create_world(
		{PLAYER: &"nation.aurelith", ENEMY: &"nation.ironvale"}, {}, true
	)
	assert_false(disabled.is_heroes_enabled())
	assert_null(disabled.get_hero_unit(PLAYER), "no hero spawns when heroes are disabled")
	var disabled_service: HeroSkillService = disabled.get_hero_skill_service()
	assert_not_null(disabled_service, "service still exists when heroes are disabled")
	if disabled_service != null:
		var disabled_result: Dictionary = disabled.request_hero_skill(PLAYER, &"ability.warhorse")
		assert_false(bool(disabled_result.get("ok", true)))
		assert_eq(disabled_result.get("reason", &""), &"heroes_disabled")
		assert_eq(disabled.can_use_hero_skill(PLAYER, &"ability.mend_allies").get("reason", &""), &"heroes_disabled")
		assert_false(disabled.request_hero_toggle_mount(PLAYER).get("ok", true))
		for entry: Dictionary in disabled.get_hero_skills(PLAYER):
			assert_false(bool(entry.get("ready", true)))
			assert_eq(entry.get("reason", &""), &"heroes_disabled")
		assert_true(disabled_service.get_retinue_unit_ids(PLAYER).is_empty())
