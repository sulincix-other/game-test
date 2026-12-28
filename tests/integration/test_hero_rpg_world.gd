extends "res://tests/framework/test_case.gd"
## Live SkirmishWorld integration tests for hero RPG progression and relics:
## initial progression/pickups, kill/building/site XP, level-up stat
## application without heal exploits, relic effects, pickup/channel/drop,
## recall persistence, AI relic policy and match reset.

const PLAYER: int = 1
const ENEMY: int = 2
const HEROES_ON: Dictionary = {"heroes_enabled": true}
const NATIONS: Dictionary = {PLAYER: &"nation.aurelith", ENEMY: &"nation.ironvale"}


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
	nations: Dictionary = NATIONS, options: Dictionary = HEROES_ON,
	ai_enabled: bool = false
) -> SkirmishWorld:
	var map: TestValleyMap = await _make_map()
	var world := SkirmishWorld.new()
	world.name = "TestHeroRpgWorld"
	add_root_node(world)
	world.configure(map, nations, options)
	world.set_ai_enabled(ai_enabled)
	world.start_match()
	world.set_physics_process(false)
	return world


func _advance(world: SkirmishWorld, seconds: float, step: float = 0.05) -> void:
	var remaining: float = seconds
	while remaining > 0.00001 and not world.is_match_over():
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice


func _ground_spot(world: SkirmishWorld, origin: Vector3, radius: float = 3.0) -> Vector3:
	var bounds: Rect2 = world.get_bounds()
	for ring: int in range(1, 20):
		for step: int in range(16):
			var angle: float = TAU * float(step) / 16.0
			var dist: float = radius + float(ring) * 0.75
			var x: float = origin.x + cos(angle) * dist
			var z: float = origin.z + sin(angle) * dist
			if not bounds.grow(-2.0).has_point(Vector2(x, z)):
				continue
			if world.is_water_position(x, z, 0.4):
				continue
			if world.is_position_blocked_for_unit(x, z, 0.45, &"land"):
				continue
			return Vector3(x, world._ground_height_at(x, z), z)
	var fallback: Vector2 = bounds.grow(-3.0).get_center()
	return Vector3(fallback.x, world._ground_height_at(fallback.x, fallback.y), fallback.y)


func _pickup_for(world: SkirmishWorld, relic_id: StringName) -> Dictionary:
	for raw: Dictionary in world.get_relic_pickups():
		if StringName(str(raw.get("relic_id", &""))) == relic_id:
			return raw
	return {}


func _owned_relic_ids(world: SkirmishWorld, player_id: int) -> Array:
	var relic_view: Dictionary = world.get_hero_relic(player_id)
	var raw: Variant = relic_view.get("owned_relic_ids", [])
	return raw as Array if raw is Array else []


func _kill(world: SkirmishWorld, target: Node3D, source: Node3D) -> void:
	world._apply_damage_to_entity(target, 100000.0, source)


func test_initial_progression_pickups_and_legacy_world() -> void:
	var world: SkirmishWorld = await _create_world()
	assert_true(world.has_method("get_hero_rpg_service") and world.has_method("get_hero_progression"))
	var p1: Dictionary = world.get_hero_progression(PLAYER)
	assert_false(p1.is_empty(), "hero progression exists at match start")
	assert_eq(int(p1.get("level", 0)), 1)
	assert_eq(int(p1.get("xp", -1)), 0)
	assert_eq(int(p1.get("xp_to_next", 0)), 100)
	assert_eq(int(p1.get("max_level", 0)), 10)
	assert_eq(int(p1.get("total_xp", -1)), 0)
	assert_eq(int(p1.get("relic_slots", 0)), 3)
	assert_eq(p1.get("relic_id"), &"relic.sunstone", "Aurelith starts with Sunstone")
	assert_eq(str(p1.get("relic_name", "")), "Sunstone")
	assert_true(str(p1.get("relic_summary", "")).contains("+10% gold income"))
	var bonuses: Dictionary = p1.get("stat_bonuses", {}) as Dictionary
	assert_almost_eq(float(bonuses.get("max_health_bonus", -1.0)), 0.0)
	assert_almost_eq(float(bonuses.get("attack_damage_bonus", -1.0)), 0.0)
	assert_almost_eq(float(bonuses.get("armor_bonus", -1.0)), 0.0)
	var unlocked: Array = p1.get("unlocked_abilities", []) as Array
	assert_true(unlocked.has(&"ability.command_aura"), "level 1 unlocks first hero ability")
	var next_unlock: Dictionary = p1.get("next_unlock", {}) as Dictionary
	assert_false(next_unlock.is_empty(), "next unlock advertised")
	assert_eq(int(next_unlock.get("unlock_level", 0)), 2)
	var p2: Dictionary = world.get_hero_progression(ENEMY)
	assert_eq(p2.get("relic_id"), &"relic.iron_seal", "Ironvale starts with Iron Seal")
	var p2_relic: Dictionary = world.get_hero_relic(ENEMY)
	assert_eq(p2_relic.get("equipped_relic_ids"), [&"relic.iron_seal"] as Array[StringName])
	var p1_relic: Dictionary = world.get_hero_relic(PLAYER)
	assert_true(str(p1_relic.get("relic_summary", "")).contains("gold income"))

	# All 8 relic definitions are live: owned + pickups = 8 unique ids.
	var service: SkirmishHeroRpgService = world.get_hero_rpg_service()
	var pickups: Array[Dictionary] = world.get_relic_pickups()
	assert_eq(pickups.size(), 6, "two starting relics leave six world pickups")
	var live_ids: Dictionary = {}
	for raw_id: Variant in _owned_relic_ids(world, PLAYER):
		live_ids[raw_id] = true
	for raw_id: Variant in _owned_relic_ids(world, ENEMY):
		assert_false(live_ids.has(raw_id), "starting relics are unique across players")
		live_ids[raw_id] = true
	var spawn_points: Array[Vector3] = []
	for player_id: int in [PLAYER, ENEMY]:
		var spawn: Vector3 = world._spawn_position_for_player(player_id)
		spawn_points.append(spawn)
		spawn_points.append(spawn + SkirmishWorld.HERO_SPAWN_OFFSET)
	var bounds: Rect2 = world.get_bounds()
	for pickup: Dictionary in pickups:
		var relic_id: StringName = pickup.get("relic_id", &"") as StringName
		assert_false(live_ids.has(relic_id), "no duplicate relic ownership or pickup %s" % relic_id)
		live_ids[relic_id] = true
		var pos: Vector3 = pickup.get("position", Vector3.ZERO) as Vector3
		assert_true(bounds.has_point(Vector2(pos.x, pos.z)), "pickup inside map bounds")
		assert_false(world.is_water_position(pos.x, pos.z, 0.35), "pickup is on dry land")
		assert_false(world.is_position_blocked_for_unit(pos.x, pos.z, 0.5, &"land"), "pickup not inside a blocker")
		for spawn: Vector3 in spawn_points:
			var spawn_distance: float = Vector2(pos.x - spawn.x, pos.z - spawn.z).length()
			assert_greater(spawn_distance, HeroRpgRules.PICKUP_MIN_SPAWN_DISTANCE - 0.05, "pickup clear of spawns")
		for other: Dictionary in pickups:
			if int(other.get("entity_id", 0)) <= int(pickup.get("entity_id", 0)):
				continue
			var other_pos: Vector3 = other.get("position", Vector3.ZERO) as Vector3
			assert_greater(
				Vector2(pos.x - other_pos.x, pos.z - other_pos.z).length(),
				HeroRpgRules.PICKUP_MIN_SPACING - 0.05, "pickups spaced apart"
			)
	for relic_id: StringName in service.get_relic_ids():
		assert_true(live_ids.has(relic_id), "every relic definition is live somewhere: %s" % relic_id)
	assert_true(world.get_relic_effect_summary(&"relic.aegis_shard").contains("+10% armor"))
	assert_eq(world.get_relic_effect_summary(&"relic.missing"), "")
	assert_eq(world.get_hero_command_aura(PLAYER).get("radius", 0.0), 7.0)

	# List order is deterministic across identical fresh worlds.
	var world_b: SkirmishWorld = await _create_world()
	var pickups_b: Array[Dictionary] = world_b.get_relic_pickups()
	assert_eq(pickups_b.size(), pickups.size())
	for index: int in range(pickups.size()):
		assert_eq(pickups_b[index].get("relic_id"), pickups[index].get("relic_id"))
		assert_true((pickups_b[index].get("position", Vector3.ZERO) as Vector3).is_equal_approx(
			pickups[index].get("position", Vector3.ZERO) as Vector3
		), "deterministic pickup placement")

	# Heroes-disabled legacy worlds keep every RPG API inert.
	var legacy: SkirmishWorld = await _create_world(NATIONS, {})
	assert_true(legacy.get_hero_progression(PLAYER).is_empty())
	assert_true(legacy.get_relic_pickups().is_empty())
	assert_true(legacy.get_hero_relic(PLAYER).is_empty())
	assert_eq(legacy.award_hero_xp(PLAYER, 25, HeroRpgRules.SOURCE_KILL_UNIT).get("reason"), &"heroes_disabled")
	assert_eq(legacy.request_pickup_relic(PLAYER, 1).get("reason"), &"heroes_disabled")
	assert_eq(legacy.get_hero_level(PLAYER), 0)


func test_kill_building_site_xp_levelup_stats_and_award_gates() -> void:
	var world: SkirmishWorld = await _create_world()
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero)
	if hero == null:
		return
	var xp_events: Array[Dictionary] = []
	var level_events: Array[Dictionary] = []
	world.hero_xp_changed.connect(func(_pid: int, progression: Dictionary) -> void:
		xp_events.append(progression.duplicate(true))
	)
	world.hero_leveled_up.connect(func(_pid: int, level: int, unlocks: Array[StringName]) -> void:
		level_events.append({"level": level, "unlocks": unlocks})
	)
	var attacker_spot: Vector3 = _ground_spot(world, hero.global_position, 4.0)
	var militia: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.militia", attacker_spot) as SkirmishUnitEntity
	assert_not_null(militia)
	if militia == null:
		return
	# Three hostile unit kills by an owned unit -> 3 x 25 = 75 XP.
	for _index: int in range(3):
		var victim_spot: Vector3 = _ground_spot(world, militia.global_position, 2.0)
		var victim: SkirmishUnitEntity = world._spawn_unit(ENEMY, &"unit.militia", victim_spot) as SkirmishUnitEntity
		assert_not_null(victim)
		if victim == null:
			continue
		_kill(world, victim, militia)
	var progress: Dictionary = world.get_hero_progression(PLAYER)
	assert_eq(int(progress.get("level", 0)), 1)
	assert_eq(int(progress.get("xp", 0)), 75)
	assert_eq(int(progress.get("total_xp", 0)), 75)
	assert_true(xp_events.size() >= 3, "hero_xp_changed emitted for kill XP")
	assert_true(level_events.is_empty(), "no level-up yet")

	# Friendly/own kills never award XP.
	var own_victim: SkirmishUnitEntity = world._spawn_unit(
		PLAYER, &"unit.militia", _ground_spot(world, militia.global_position, 2.0)
	) as SkirmishUnitEntity
	if own_victim != null:
		_kill(world, own_victim, militia)
	assert_eq(int(world.get_hero_progression(PLAYER).get("xp", 0)), 75, "friendly kill grants no XP")

	# Damage the hero, then level up: max health and current health both +12,
	# preserving the damage deficit (no full-heal exploit).
	world._apply_damage_to_entity(hero, 50.0, null)
	var max_before: float = hero.get_max_health()
	var health_before: float = hero.get_health()
	var deficit: float = max_before - health_before
	var damage_before: float = hero.get_attack_damage()
	assert_greater(deficit, 0.0, "hero took damage before level-up")
	var fourth_spot: Vector3 = _ground_spot(world, militia.global_position, 2.0)
	var fourth: SkirmishUnitEntity = world._spawn_unit(ENEMY, &"unit.militia", fourth_spot) as SkirmishUnitEntity
	if fourth != null:
		_kill(world, fourth, militia)
	progress = world.get_hero_progression(PLAYER)
	assert_eq(int(progress.get("level", 0)), 2, "100 XP levels the hero to 2")
	assert_eq(int(progress.get("xp", -1)), 0)
	assert_eq(int(progress.get("xp_to_next", 0)), 135)
	assert_eq(int(progress.get("total_xp", 0)), 100)
	assert_almost_eq(hero.get_max_health(), max_before + 12.0, 0.001, "level 2 adds +12 max health")
	assert_almost_eq(hero.get_max_health() - hero.get_health(), deficit, 0.001, "damage taken preserved on level-up")
	assert_almost_eq(hero.get_attack_damage(), damage_before + 2.0, 0.001, "level 2 adds +2 attack damage")
	assert_almost_eq(hero.get_hero_armor_bonus(), 1.0, 0.001, "level 2 adds +1 armor")
	assert_eq(level_events.size(), 1, "one hero_leveled_up event")
	if not level_events.is_empty():
		assert_eq(int(level_events[0].get("level", 0)), 2)
		var unlocks: Array = level_events[0].get("unlocks", []) as Array
		assert_true(unlocks.has(&"ability.rally_cry"), "Aurelith level 2 unlocks its second ability")
	var unlocked: Array = world.get_hero_progression(PLAYER).get("unlocked_abilities", []) as Array
	assert_true(unlocked.has(&"ability.command_aura") and unlocked.has(&"ability.rally_cry"))

	# Hostile building destruction by an owned unit -> +60 XP.
	var building_spot: Vector3 = _ground_spot(world, hero.global_position, 6.0)
	var building: BuildingEntity = world._spawn_building(
		ENEMY, &"building.campfire", building_spot, true
	) as BuildingEntity
	assert_not_null(building)
	if building != null:
		_kill(world, building, militia)
	assert_eq(int(world.get_hero_progression(PLAYER).get("xp", 0)), 60, "building kill awards 60 XP")

	# Site capture bonus for the capturing team; neutralization gives nothing.
	world._on_capture_site_owner_changed(&"site.test", 0, 1)
	assert_eq(int(world.get_hero_progression(PLAYER).get("xp", 0)), 60, "neutralized site gives no XP")
	world._on_capture_site_owner_changed(&"site.test", 1, 1)
	assert_eq(int(world.get_hero_progression(PLAYER).get("xp", 0)), 110, "site capture awards 50 XP")
	var objective: Dictionary = world.award_objective_xp(PLAYER)
	assert_true(bool(objective.get("ok", false)), "objective bonus accepted")
	assert_eq(int(objective.get("gained", 0)), 75)
	assert_eq(int(world.get_hero_progression(PLAYER).get("level", 0)), 3, "110 + 75 reaches level 3")

	# Award validation gates.
	assert_eq(world.award_hero_xp(PLAYER, 0, &"kill_unit").get("reason"), &"invalid_amount")
	assert_eq(world.award_hero_xp(PLAYER, -10, &"kill_unit").get("reason"), &"invalid_amount")
	assert_eq(
		world.award_hero_xp(PLAYER, HeroRpgRules.MAX_XP_AWARD + 1, &"objective").get("reason"),
		&"invalid_amount"
	)
	assert_eq(world.award_hero_xp(PLAYER, 25, &"refund").get("reason"), &"invalid_source")
	assert_eq(world.award_hero_xp(PLAYER, 25, &"cheat").get("reason"), &"invalid_source")
	assert_eq(world.award_hero_xp(99, 25, &"kill_unit").get("reason"), &"eliminated", "inactive/unknown player ids reject as eliminated before hero lookup")
	(world.get("_eliminated_players") as Dictionary)[PLAYER] = true
	assert_eq(world.award_hero_xp(PLAYER, 25, &"objective").get("reason"), &"eliminated")
	(world.get("_eliminated_players") as Dictionary).erase(PLAYER)
	world._apply_damage_to_entity(hero, 100000.0, null)
	assert_eq(world.award_hero_xp(PLAYER, 25, &"objective").get("reason"), &"hero_dead")
	world._end_match(ENEMY)
	assert_eq(world.award_hero_xp(ENEMY, 25, &"objective").get("reason"), &"match_over")

	# Level cap: XP beyond max level is discarded and further awards fail.
	var cap_world: SkirmishWorld = await _create_world()
	for _index: int in range(12):
		cap_world.award_hero_xp(PLAYER, 500, HeroRpgRules.SOURCE_OBJECTIVE)
	var capped: Dictionary = cap_world.get_hero_progression(PLAYER)
	assert_eq(int(capped.get("level", 0)), 10)
	assert_eq(int(capped.get("total_xp", 0)), 3968)
	assert_eq(int(capped.get("xp_to_next", -1)), 0)
	assert_true(bool(capped.get("is_max_level", false)))
	var blocked: Dictionary = cap_world.award_hero_xp(PLAYER, 10, HeroRpgRules.SOURCE_OBJECTIVE)
	assert_false(bool(blocked.get("ok", true)))
	assert_eq(blocked.get("reason"), &"max_level")
	assert_eq(int(cap_world.get_hero_progression(PLAYER).get("total_xp", 0)), 3968)


func test_relic_effects_pickup_channel_drop_and_recall_persistence() -> void:
	var world: SkirmishWorld = await _create_world()
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	var enemy_hero: SkirmishUnitEntity = world.get_hero_unit(ENEMY)
	assert_not_null(hero)
	assert_not_null(enemy_hero)
	if hero == null or enemy_hero == null:
		return
	# Starting relics are live immediately.
	assert_almost_eq(
		world._get_player_gold_income_multiplier(PLAYER),
		world.get_nation_gold_income_multiplier(PLAYER) * 1.10, 0.0001,
		"Sunstone scales gold income by +10%"
	)
	var tc_def: BuildingDefinition = world.get_building_definition(&"building.town_center")
	var enemy_tc: BuildingEntity = null
	for building: BuildingEntity in world.get_buildings(ENEMY):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			enemy_tc = building
			break
	assert_not_null(tc_def)
	assert_not_null(enemy_tc, "enemy Town Center spawned before its hero")
	if tc_def != null and enemy_tc != null:
		assert_almost_eq(
			enemy_tc.get_max_health(),
			tc_def.max_health * world.get_nation_building_hp_multiplier(ENEMY) * 1.12,
			0.001, "Iron Seal scales the existing Town Center max health by +12%"
		)

	# Invalid pickup requests.
	var crown_pickup: Dictionary = _pickup_for(world, &"relic.ancient_crown")
	assert_false(crown_pickup.is_empty(), "crown is on the map")
	if crown_pickup.is_empty():
		return
	var crown_id: int = int(crown_pickup.get("entity_id", 0))
	assert_eq(world.request_pickup_relic(PLAYER, 999999).get("reason"), &"unknown_pickup")
	assert_eq(world.request_pickup_relic(PLAYER, crown_id).get("reason"), &"too_far", "hero is out of pickup range")
	assert_eq(
		world.request_pickup_relic(PLAYER, crown_id, enemy_hero.entity_id).get("reason"),
		&"invalid_hero", "foreign hero id rejected"
	)
	(world.get("_eliminated_players") as Dictionary)[PLAYER] = true
	assert_eq(world.request_pickup_relic(PLAYER, crown_id).get("reason"), &"eliminated")
	(world.get("_eliminated_players") as Dictionary).erase(PLAYER)
	# Too-far request can be healed by moving the hero onto the site.
	hero.global_position = crown_pickup.get("position", Vector3.ZERO) as Vector3
	var crown_result: Dictionary = world.request_pickup_relic(PLAYER, crown_id, hero.entity_id)
	assert_true(bool(crown_result.get("ok", false)), "in-range pickup succeeds: %s" % str(crown_result))
	assert_eq(crown_result.get("relic_id"), &"relic.ancient_crown")
	assert_true(str(crown_result.get("relic_summary", "")).contains("+15% command aura radius"))
	assert_true(_pickup_for(world, &"relic.ancient_crown").is_empty(), "pickup removed after equipping")
	assert_eq(world.request_pickup_relic(PLAYER, crown_id).get("reason"), &"unknown_pickup")
	var relic_view: Dictionary = world.get_hero_relic(PLAYER)
	assert_true((relic_view.get("equipped_relic_ids", []) as Array).has(&"relic.ancient_crown"))
	assert_eq(world.get_hero_relic(PLAYER).get("relic_id"), &"relic.sunstone", "first equipped relic stays primary")

	# Crown effect: aura radius 7.0 * 1.15 and near-aura allied damage boost.
	assert_almost_eq(float(world.get_hero_command_aura(PLAYER).get("radius", 0.0)), 8.05, 0.001)
	var near_ally: SkirmishUnitEntity = world._spawn_unit(
		PLAYER, &"unit.militia", _ground_spot(world, hero.global_position, 2.0)
	) as SkirmishUnitEntity
	var far_ally: SkirmishUnitEntity = world._spawn_unit(
		PLAYER, &"unit.militia", _ground_spot(world, hero.global_position, 3.0)
	) as SkirmishUnitEntity
	var near_target: SkirmishUnitEntity = world._spawn_unit(
		ENEMY, &"unit.militia", _ground_spot(world, hero.global_position, 5.0)
	) as SkirmishUnitEntity
	var far_target: SkirmishUnitEntity = world._spawn_unit(
		ENEMY, &"unit.militia", _ground_spot(world, hero.global_position, 6.0)
	) as SkirmishUnitEntity
	assert_not_null(near_ally)
	assert_not_null(far_ally)
	assert_not_null(near_target)
	assert_not_null(far_target)
	if near_ally != null and far_ally != null and near_target != null and far_target != null:
		near_ally.global_position = hero.global_position + Vector3(7.55, 0.0, 0.0)
		far_ally.global_position = hero.global_position + Vector3(9.0, 0.0, 0.0)
		var near_before: float = near_target.get_health()
		var far_before: float = far_target.get_health()
		world._apply_damage_to_entity(near_target, 20.0, near_ally)
		world._apply_damage_to_entity(far_target, 20.0, far_ally)
		var near_damage: float = near_before - near_target.get_health()
		var far_damage: float = far_before - far_target.get_health()
		assert_greater(near_damage, far_damage, "ally inside the extended aura deals more damage")
		assert_almost_eq(near_damage / far_damage, 1.06, 0.001, "Aurelith command aura damage multiplier applies")

	# Wolf Totem acquired through the automatic channel (1 s in range).
	var wolf_pickup: Dictionary = _pickup_for(world, &"relic.wolf_totem")
	assert_false(wolf_pickup.is_empty())
	if wolf_pickup.is_empty():
		return
	var wolf_id: int = int(wolf_pickup.get("entity_id", 0))
	var move_before: float = hero.get_move_speed()
	var ally_speed_before: float = near_ally.get_move_speed() if near_ally != null else 0.0
	hero.global_position = wolf_pickup.get("position", Vector3.ZERO) as Vector3
	_advance(world, 0.5, 0.05)
	assert_false(_owned_relic_ids(world, PLAYER).has(&"relic.wolf_totem"), "0.5 s channel not complete")
	_advance(world, 0.7, 0.05)
	assert_true(_owned_relic_ids(world, PLAYER).has(&"relic.wolf_totem"), "auto-channel equips Wolf Totem after 1 s")
	assert_true(_pickup_for(world, &"relic.wolf_totem").is_empty(), "channeled pickup removed")
	assert_almost_eq(hero.get_move_speed(), move_before * 1.08, 0.001, "Wolf Totem scales hero speed by +8%")
	if near_ally != null:
		assert_almost_eq(near_ally.get_move_speed(), ally_speed_before * 1.08, 0.001, "Wolf Totem scales owned unit speed")

	# All three relic slots are full now.
	var storm_pickup: Dictionary = _pickup_for(world, &"relic.storm_feather")
	if not storm_pickup.is_empty():
		hero.global_position = storm_pickup.get("position", Vector3.ZERO) as Vector3
		assert_eq(
			world.request_pickup_relic(PLAYER, int(storm_pickup.get("entity_id", 0)), hero.entity_id).get("reason"),
			&"relic_slots_full"
		)
		hero.global_position = _ground_spot(world, hero.global_position, 6.0)

	# Award XP -> level 2, persistent across death and recall.
	world.award_hero_xp(PLAYER, 100, HeroRpgRules.SOURCE_OBJECTIVE)
	assert_eq(world.get_hero_level(PLAYER), 2)
	var level2_max: float = hero.get_max_health()
	var level2_attack: float = hero.get_attack_damage()
	var death_spot: Vector3 = _ground_spot(world, hero.global_position, 4.0)
	hero.global_position = death_spot
	world._apply_damage_to_entity(hero, 100000.0, null)
	assert_null(world.get_hero_unit(PLAYER), "hero died")
	assert_true(world.has_fallen_hero(PLAYER))
	var dropped_pickups: Array[Dictionary] = []
	for raw: Dictionary in world.get_relic_pickups():
		if bool(raw.get("dropped", false)) and int(raw.get("dropped_by_player_id", 0)) == PLAYER:
			dropped_pickups.append(raw)
	assert_eq(dropped_pickups.size(), 3, "all three owned relics dropped on death")
	assert_true(_owned_relic_ids(world, PLAYER).is_empty(), "dead hero owns no relics")
	for drop: Dictionary in dropped_pickups:
		var drop_pos: Vector3 = drop.get("position", Vector3.ZERO) as Vector3
		assert_true(
			Vector2(drop_pos.x - death_spot.x, drop_pos.z - death_spot.z).length()
			<= HeroRpgRules.DROP_RING_RADIUS + 0.5, "dropped relic stays near the death position"
		)
	# Effects removed immediately on drop.
	assert_almost_eq(
		world._get_player_gold_income_multiplier(PLAYER),
		world.get_nation_gold_income_multiplier(PLAYER), 0.0001,
		"Sunstone gold bonus removed after drop"
	)
	if near_ally != null and ally_speed_before > 0.0:
		assert_almost_eq(near_ally.get_move_speed(), ally_speed_before, 0.001, "Wolf Totem speed removed after drop")
	# Dead hero cannot pick up or receive XP.
	var any_drop_id: int = int(dropped_pickups[0].get("entity_id", 0)) if not dropped_pickups.is_empty() else 0
	if any_drop_id > 0:
		assert_eq(world.request_pickup_relic(PLAYER, any_drop_id).get("reason"), &"hero_dead")
	assert_eq(world.award_hero_xp(PLAYER, 25, &"objective").get("reason"), &"hero_dead")

	# Recall restores the hero with progression + level bonuses re-applied once.
	var inventory: ResourceInventory = (world.get("_economies") as Dictionary).get(PLAYER) as ResourceInventory
	if inventory != null:
		inventory.add(&"gold", 200)
		inventory.add(&"food", 200)
	var recall: Dictionary = world.request_recall_hero(PLAYER)
	assert_true(bool(recall.get("ok", false)), "recall succeeds: %s" % str(recall))
	var recalled: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(recalled)
	if recalled != null:
		assert_true(recalled.entity_id != hero.entity_id, "fresh hero entity after recall")
		assert_eq(world.get_hero_level(PLAYER), 2, "level persists across recall")
		assert_almost_eq(recalled.get_health(), recalled.get_max_health(), 0.001, "recalled hero starts full")
		assert_almost_eq(recalled.get_max_health(), level2_max, 0.001, "level 2 max health re-applied once")
		assert_almost_eq(recalled.get_attack_damage(), level2_attack, 0.001, "level 2 attack bonus re-applied once")
		assert_true(_owned_relic_ids(world, PLAYER).is_empty(), "dropped relics stay on the ground after recall")

	# Another living hero (enemy) can recover a dropped relic; no duplicate copy.
	if any_drop_id > 0:
		var drop_info: Dictionary = {}
		for drop: Dictionary in world.get_relic_pickups():
			if int(drop.get("entity_id", 0)) == any_drop_id:
				drop_info = drop
				break
		var dropped_relic_id: StringName = drop_info.get("relic_id", &"") as StringName
		enemy_hero.global_position = drop_info.get("position", Vector3.ZERO) as Vector3
		var enemy_pickup: Dictionary = world.request_pickup_relic(ENEMY, any_drop_id, enemy_hero.entity_id)
		assert_true(bool(enemy_pickup.get("ok", false)), "enemy hero recovers dropped relic: %s" % str(enemy_pickup))
		assert_true(_owned_relic_ids(world, ENEMY).has(dropped_relic_id))
		assert_true(_pickup_for(world, dropped_relic_id).is_empty(), "recovered relic leaves the map")
		assert_eq(world.request_pickup_relic(PLAYER, any_drop_id).get("reason"), &"unknown_pickup")

	# Match-over rejects pickups and awards but progression stays readable.
	world._end_match(ENEMY)
	assert_eq(world.award_hero_xp(ENEMY, 25, &"objective").get("reason"), &"match_over")
	if not storm_pickup.is_empty():
		assert_eq(
			world.request_pickup_relic(PLAYER, int(storm_pickup.get("entity_id", 0))).get("reason"),
			&"match_over"
		)
	# New match world starts clean (level 1, full pickup set, no leaked drops).
	var fresh: SkirmishWorld = await _create_world()
	var fresh_progress: Dictionary = fresh.get_hero_progression(PLAYER)
	assert_eq(int(fresh_progress.get("level", 0)), 1)
	assert_eq(int(fresh_progress.get("xp", -1)), 0)
	assert_eq(fresh.get_relic_pickups().size(), 6)
	for raw: Dictionary in fresh.get_relic_pickups():
		assert_false(bool(raw.get("dropped", true)), "fresh match has no dropped relic pickups")


func test_ranged_mana_lifesteal_armor_relic_effects_live() -> void:
	var world: SkirmishWorld = await _create_world(
		{PLAYER: &"nation.dunescar", ENEMY: &"nation.thornwood"}
	)
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	var enemy_hero: SkirmishUnitEntity = world.get_hero_unit(ENEMY)
	assert_not_null(hero)
	assert_not_null(enemy_hero)
	if hero == null or enemy_hero == null:
		return
	var definition: HeroDefinition = world.get_player_hero_definition(PLAYER)
	assert_true(definition.has_ranged_attack())
	assert_almost_eq(
		world.get_hero_effective_ranged_range(PLAYER, definition),
		definition.ranged_range + 1.0, 0.001, "Storm Feather adds +1 m ranged range"
	)
	# Exact aim just beyond the authored range is accepted and not clamped.
	var bounds: Rect2 = world.get_bounds()
	var center: Vector2 = bounds.get_center()
	var flat_dir := Vector3(center.x - hero.global_position.x, 0.0, center.y - hero.global_position.z)
	if flat_dir.length() < 1.0:
		flat_dir = Vector3.RIGHT
	var aim_dir: Vector3 = flat_dir.normalized()
	var beyond_authored: float = definition.ranged_range + 0.5
	var shot: Dictionary = world.request_hero_ranged_attack(
		PLAYER, hero.entity_id, aim_dir * beyond_authored, beyond_authored
	)
	assert_true(bool(shot.get("ok", false)), "relic-extended shot accepted: %s" % str(shot))
	assert_false(bool(shot.get("clamped_range", true)), "shot beyond authored range is not clamped")
	assert_almost_eq(float(shot.get("max_range", 0.0)), definition.ranged_range + 1.0, 0.001, "max_range includes Storm Feather")

	# Mana Crystal: +1 mana per second ticked by the world.
	var mana_pickup: Dictionary = _pickup_for(world, &"relic.mana_crystal")
	assert_false(mana_pickup.is_empty())
	if mana_pickup.is_empty():
		return
	var mana_before: int = world.get_player_mana(PLAYER)
	hero.global_position = mana_pickup.get("position", Vector3.ZERO) as Vector3
	var mana_result: Dictionary = world.request_pickup_relic(PLAYER, int(mana_pickup.get("entity_id", 0)), hero.entity_id)
	assert_true(bool(mana_result.get("ok", false)), "Mana Crystal equipped")
	_advance(world, 2.0, 0.1)
	assert_eq(world.get_player_mana(PLAYER), mana_before + 2, "Mana Crystal grants +1 mana per second")
	hero.global_position = _ground_spot(world, hero.global_position, 8.0)

	# Blood Chalice: hero heals 15% of damage dealt to an enemy.
	var chalice_pickup: Dictionary = _pickup_for(world, &"relic.blood_chalice")
	assert_false(chalice_pickup.is_empty())
	if chalice_pickup.is_empty():
		return
	hero.global_position = chalice_pickup.get("position", Vector3.ZERO) as Vector3
	var chalice_result: Dictionary = world.request_pickup_relic(PLAYER, int(chalice_pickup.get("entity_id", 0)), hero.entity_id)
	assert_true(bool(chalice_result.get("ok", false)), "Blood Chalice equipped")
	world._apply_damage_to_entity(hero, 40.0, null)
	var hero_health_before: float = hero.get_health()
	var enemy_spot: Vector3 = _ground_spot(world, hero.global_position, 2.0)
	var victim: SkirmishUnitEntity = world._spawn_unit(ENEMY, &"unit.militia", enemy_spot) as SkirmishUnitEntity
	assert_not_null(victim)
	if victim != null:
		var victim_before: float = victim.get_health()
		world._apply_damage_to_entity(victim, 20.0, hero)
		var dealt: float = victim_before - victim.get_health()
		assert_greater(dealt, 0.0)
		assert_almost_eq(hero.get_health() - hero_health_before, dealt * 0.15, 0.01, "Blood Chalice heals 15% of damage dealt")
	hero.global_position = _ground_spot(world, hero.global_position, 8.0)

	# Aegis Shard on the enemy hero reduces incoming damage to enemy units by /1.10.
	var aegis_pickup: Dictionary = _pickup_for(world, &"relic.aegis_shard")
	assert_false(aegis_pickup.is_empty())
	if aegis_pickup.is_empty():
		return
	enemy_hero.global_position = aegis_pickup.get("position", Vector3.ZERO) as Vector3
	var aegis_result: Dictionary = world.request_pickup_relic(ENEMY, int(aegis_pickup.get("entity_id", 0)), enemy_hero.entity_id)
	assert_true(bool(aegis_result.get("ok", false)), "Aegis Shard equipped: %s" % str(aegis_result))
	hero.global_position = world._spawn_position_for_player(PLAYER)
	var attacker: SkirmishUnitEntity = world._spawn_unit(
		PLAYER, &"unit.militia", _ground_spot(world, enemy_hero.global_position, 3.0)
	) as SkirmishUnitEntity
	var armoured: SkirmishUnitEntity = world._spawn_unit(
		ENEMY, &"unit.militia", _ground_spot(world, enemy_hero.global_position, 4.0)
	) as SkirmishUnitEntity
	assert_not_null(attacker)
	assert_not_null(armoured)
	if attacker != null and armoured != null:
		var health_before: float = armoured.get_health()
		world._apply_damage_to_entity(armoured, 20.0, attacker)
		var expected: float = 20.0 * DamageMatrix.get_multiplier(
			attacker.definition.damage_type, armoured.definition.armor_type
		) * world.get_nation_unit_damage_multiplier(PLAYER, attacker.definition) / 1.10
		assert_almost_eq(health_before - armoured.get_health(), expected, 0.05, "Aegis Shard divides incoming unit damage by 1.10")


func test_ai_hero_prefers_safe_nearby_relic() -> void:
	var world: SkirmishWorld = await _create_world(NATIONS, HEROES_ON, true)
	var ai_hero: SkirmishUnitEntity = world.get_hero_unit(ENEMY)
	assert_not_null(ai_hero)
	if ai_hero == null:
		return
	for raw: Dictionary in world.get_relic_pickups():
		var pos: Vector3 = raw.get("position", Vector3.ZERO) as Vector3
		assert_greater(
			Vector2(pos.x - ai_hero.global_position.x, pos.z - ai_hero.global_position.z).length(),
			HeroRpgRules.AI_RELIC_SEEK_RADIUS, "default pickup placement never distracts the opening AI hero"
		)
	var service: SkirmishHeroRpgService = world.get_hero_rpg_service()
	var pickups: Array[Dictionary] = world.get_relic_pickups()
	assert_false(pickups.is_empty())
	if pickups.is_empty():
		return
	var moved_pickup: Dictionary = pickups[0]
	var target_relic: StringName = moved_pickup.get("relic_id", &"") as StringName
	var pickup_id: int = int(moved_pickup.get("entity_id", 0))
	var spot: Vector3 = _ground_spot(world, ai_hero.global_position, 2.5)
	assert_true(
		Vector2(spot.x - ai_hero.global_position.x, spot.z - ai_hero.global_position.z).length()
		<= HeroRpgRules.AI_RELIC_SEEK_RADIUS, "test pickup lies inside the AI seek radius"
	)
	assert_true(service.move_relic_pickup(pickup_id, spot), "test pickup moved near the AI hero")
	_advance(world, 8.0, 0.1)
	var owned: Array = _owned_relic_ids(world, ENEMY)
	assert_true(owned.has(target_relic), "AI hero walks to and channels the nearby relic")
	assert_true(_pickup_for(world, target_relic).is_empty(), "AI pickup removed from the map")
	assert_true(ai_hero.is_alive(), "AI hero survives the relic trip")
