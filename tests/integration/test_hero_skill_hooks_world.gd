extends "res://tests/framework/test_case.gd"
## Integration tests for the thin SkirmishWorld hero-skill hook layer
## (HeroSkillService delegates, Warhorse mount speed multiplier, Mend Allies
## healing, world signals and safe disabled/null-service behaviour).

const PLAYER: int = 1
const ENEMY: int = 2
const HEROES_ON: Dictionary = {"heroes_enabled": true}
const NATIONS: Dictionary = {PLAYER: &"nation.ironvale", ENEMY: &"nation.aurelith"}


func before_each() -> void:
	EventBus.reset()


func after_each() -> void:
	EventBus.reset()


func _create_world(options: Dictionary = HEROES_ON) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "HeroSkillHooksWorld"
	add_root_node(world)
	world.configure(map, NATIONS, options)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _advance(world: SkirmishWorld, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice


func test_world_exposes_hero_skill_service_and_full_delegates() -> void:
	var world: SkirmishWorld = await _create_world()
	var service: HeroSkillService = world.get_hero_skill_service()
	assert_not_null(service, "HeroSkillService wired on the world")
	if service == null:
		return
	var skills: Array[Dictionary] = world.get_hero_skills(PLAYER)
	assert_true(skills.size() >= 3, "hero skill info lists universal skills: %d" % skills.size())
	var ids: Array[StringName] = []
	for entry: Dictionary in skills:
		ids.append(entry.get("ability_id") as StringName)
		assert_true(entry.has("ready") and entry.has("reason") and entry.has("cooldown_remaining"))
	assert_true(ids.has(&"ability.warhorse"), "Warhorse listed")
	assert_true(ids.has(&"ability.mend_allies"), "Mend Allies listed")
	assert_true(ids.has(&"ability.call_retinue"), "Call Retinue listed")
	var verdict: Dictionary = world.can_use_hero_skill(PLAYER, &"ability.warhorse")
	assert_true(bool(verdict.get("ok", false)), "Warhorse usable at start: %s" % var_to_str(verdict))
	assert_false(world.is_hero_mounted(PLAYER), "hero starts unmounted")


func test_toggle_mount_changes_speed_emits_signals_and_dismount_restores() -> void:
	var world: SkirmishWorld = await _create_world()
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	if hero == null:
		return
	var mount_events: Array[Array] = []
	world.hero_mount_changed.connect(func(player_id: int, mounted: bool) -> void:
		mount_events.append([player_id, mounted])
	)
	var skill_events: Array[Dictionary] = []
	world.hero_skill_used.connect(func(payload: Dictionary) -> void:
		skill_events.append(payload)
	)
	var base_speed: float = hero.get_move_speed()
	assert_almost_eq(hero.get_mount_speed_multiplier(), 1.0, 0.0001)
	# Wrong hero entity id is rejected without mounting.
	var wrong: Dictionary = world.request_hero_toggle_mount(PLAYER, hero.entity_id + 9999)
	assert_false(bool(wrong.get("ok", true)))
	assert_eq(wrong.get("reason"), &"no_hero")
	assert_false(world.is_hero_mounted(PLAYER))
	var mount_result: Dictionary = world.request_hero_toggle_mount(PLAYER, hero.entity_id)
	assert_true(bool(mount_result.get("ok", false)), "mount request succeeds: %s" % var_to_str(mount_result))
	assert_true(bool(mount_result.get("mounted", false)))
	assert_true(world.is_hero_mounted(PLAYER))
	var multiplier: float = hero.get_mount_speed_multiplier()
	assert_true(multiplier > 1.0, "mount multiplier above 1.0 (got %.3f)" % multiplier)
	assert_almost_eq(hero.get_move_speed(), base_speed * multiplier, 0.0001,
		"mounted move speed scales by the mount multiplier")
	assert_eq(mount_events.size(), 1, "hero_mount_changed emitted once")
	if mount_events.size() == 1:
		assert_eq(int(mount_events[0][0]), PLAYER)
		assert_eq(bool(mount_events[0][1]), true)
	assert_eq(skill_events.size(), 1, "hero_skill_used emitted once")
	if skill_events.size() == 1:
		assert_eq(skill_events[0].get("ability_id"), &"ability.warhorse")
		assert_eq(bool(skill_events[0].get("mounted", false)), true)
	# Cooldown blocks an immediate dismount; after it elapses dismount restores speed.
	var too_soon: Dictionary = world.request_hero_toggle_mount(PLAYER, hero.entity_id)
	assert_false(bool(too_soon.get("ok", true)))
	assert_eq(too_soon.get("reason"), &"on_cooldown")
	assert_true(world.is_hero_mounted(PLAYER))
	_advance(world, 2.2)
	var dismount: Dictionary = world.request_hero_toggle_mount(PLAYER, hero.entity_id)
	assert_true(bool(dismount.get("ok", false)), "dismount after cooldown: %s" % var_to_str(dismount))
	assert_false(bool(dismount.get("mounted", true)))
	assert_false(world.is_hero_mounted(PLAYER))
	assert_almost_eq(hero.get_mount_speed_multiplier(), 1.0, 0.0001)
	assert_almost_eq(hero.get_move_speed(), base_speed, 0.0001, "dismount restores base speed")
	assert_eq(mount_events.size(), 2)
	if mount_events.size() == 2:
		assert_eq(bool(mount_events[1][1]), false)


func test_mend_allies_heals_damaged_unit_through_world_and_starts_cooldown() -> void:
	var world: SkirmishWorld = await _create_world()
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	if hero == null:
		return
	var ally: SkirmishUnitEntity = null
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if unit != null and unit.is_alive() and not world.is_hero_unit(unit) and unit != hero:
			ally = unit
			break
	assert_not_null(ally)
	if ally == null:
		return
	ally.global_position = hero.global_position + Vector3(1.5, 0.0, 0.0)
	world._apply_damage_to_entity(ally, 25.0)
	var wounded: float = ally.get_health()
	assert_true(wounded < ally.get_max_health(), "ally is wounded before the heal")
	var heal: Dictionary = world.request_hero_skill(PLAYER, &"ability.mend_allies")
	assert_true(bool(heal.get("ok", false)), "Mend Allies succeeds: %s" % var_to_str(heal))
	assert_greater(float(heal.get("healed_total", 0.0)), 0.0, "heal restores health")
	assert_true((heal.get("affected_ids", []) as Array).has(ally.entity_id), "ally affected")
	assert_greater(ally.get_health(), wounded, "ally health increased")
	assert_true(float(heal.get("cooldown_remaining", 0.0)) > 0.0, "cooldown starts")
	var blocked: Dictionary = world.request_hero_skill(PLAYER, &"ability.mend_allies")
	assert_false(bool(blocked.get("ok", true)))
	assert_eq(blocked.get("reason"), &"on_cooldown")
	var can_again: Dictionary = world.can_use_hero_skill(PLAYER, &"ability.mend_allies")
	assert_false(bool(can_again.get("ok", true)))
	assert_eq(can_again.get("reason"), &"on_cooldown")
	assert_greater(float(can_again.get("cooldown_remaining", 0.0)), 0.0)


func test_reset_clears_mount_and_cooldowns() -> void:
	var world: SkirmishWorld = await _create_world()
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	if hero == null:
		return
	var base_speed: float = hero.get_move_speed()
	assert_true(bool(world.request_hero_toggle_mount(PLAYER).get("ok", false)))
	assert_true(world.is_hero_mounted(PLAYER))
	var service: HeroSkillService = world.get_hero_skill_service()
	assert_not_null(service)
	if service != null:
		service.reset()
	assert_false(world.is_hero_mounted(PLAYER), "reset clears mount state")
	assert_almost_eq(hero.get_move_speed(), base_speed, 0.0001, "reset restores hero speed")
	var verdict: Dictionary = world.can_use_hero_skill(PLAYER, &"ability.warhorse")
	assert_true(bool(verdict.get("ok", false)), "reset clears cooldowns")
	var remount: Dictionary = world.request_hero_skill(PLAYER, &"ability.warhorse")
	assert_true(bool(remount.get("ok", false)), "Warhorse castable again after a fresh reset")
	assert_true(world.is_hero_mounted(PLAYER))


func test_disabled_world_and_missing_service_return_safe_shapes() -> void:
	var legacy: SkirmishWorld = await _create_world({})
	assert_false(legacy.is_heroes_enabled())
	var disabled_result: Dictionary = legacy.request_hero_skill(PLAYER, &"ability.warhorse")
	assert_false(bool(disabled_result.get("ok", true)))
	assert_eq(disabled_result.get("reason"), &"heroes_disabled")
	assert_true(disabled_result.has("affected_ids") and disabled_result.has("cooldown_remaining"))
	var toggle: Dictionary = legacy.request_hero_toggle_mount(PLAYER)
	assert_false(bool(toggle.get("ok", true)))
	assert_false(legacy.is_hero_mounted(PLAYER))
	var can_use: Dictionary = legacy.can_use_hero_skill(PLAYER, &"ability.mend_allies")
	assert_false(bool(can_use.get("ok", true)))
	# Null service never crashes any delegate.
	var world: SkirmishWorld = await _create_world()
	world.set("_hero_skill_service", null)
	assert_null(world.get_hero_skill_service())
	assert_eq(world.get_hero_skills(PLAYER), [] as Array[Dictionary])
	var missing_skill: Dictionary = world.request_hero_skill(PLAYER, &"ability.mend_allies")
	assert_false(bool(missing_skill.get("ok", true)))
	assert_eq(missing_skill.get("reason"), &"unknown_skill")
	assert_true(missing_skill.has("affected_ids") and missing_skill.has("healed_total"))
	assert_false(bool(world.can_use_hero_skill(PLAYER, &"ability.mend_allies").get("ok", true)))
	assert_false(bool(world.request_hero_toggle_mount(PLAYER).get("ok", true)))
	assert_false(world.is_hero_mounted(PLAYER))


func test_mounted_hero_takes_increased_damage_and_dismount_restores() -> void:
	var world: SkirmishWorld = await _create_world()
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	if hero == null:
		return
	# Baseline unmounted damage.
	hero.get_state().heal(9999.0)
	var health_before: float = hero.get_health()
	world._apply_damage_to_entity(hero, 20.0)
	var unmounted_loss: float = health_before - hero.get_health()
	assert_greater(unmounted_loss, 0.0, "baseline hit deals damage")
	# Mount: speed goes up, incoming damage vulnerability applies.
	hero.get_state().heal(9999.0)
	var mount_result: Dictionary = world.request_hero_toggle_mount(PLAYER, hero.entity_id)
	assert_true(bool(mount_result.get("ok", false)), "mount succeeds")
	assert_true(world.is_hero_mounted(PLAYER))
	assert_almost_eq(hero.get_mount_damage_taken_multiplier(), 1.25, 0.0001,
		"mounted hero has +25% damage-taken multiplier")
	health_before = hero.get_health()
	world._apply_damage_to_entity(hero, 20.0)
	var mounted_loss: float = health_before - hero.get_health()
	assert_almost_eq(mounted_loss, unmounted_loss * 1.25, 0.05,
		"mounted hero takes 25%% more damage (%.2f vs %.2f)" % [mounted_loss, unmounted_loss])
	# Dismount restores both speed and normal damage intake.
	hero.get_state().heal(9999.0)
	_advance(world, 2.2)
	var dismount: Dictionary = world.request_hero_toggle_mount(PLAYER, hero.entity_id)
	assert_true(bool(dismount.get("ok", false)), "dismount succeeds after cooldown")
	assert_false(world.is_hero_mounted(PLAYER))
	assert_almost_eq(hero.get_mount_damage_taken_multiplier(), 1.0, 0.0001,
		"dismount clears the damage vulnerability")
	health_before = hero.get_health()
	world._apply_damage_to_entity(hero, 20.0)
	var dismounted_loss: float = health_before - hero.get_health()
	assert_almost_eq(dismounted_loss, unmounted_loss, 0.05, "dismounted damage intake returns to baseline")
