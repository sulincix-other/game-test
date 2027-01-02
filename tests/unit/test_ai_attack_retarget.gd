extends "res://tests/framework/test_case.gd"
## Deterministic AI attack retarget tests: after a targeted building dies the
## squad must acquire and order the next hostile target on the same tick instead
## of idling for the attack interval.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"


func test_retarget_rule_gates() -> void:
	assert_true(AiTacticsRules.should_retarget_after_target_lost(42, true, false, false, false))
	assert_false(AiTacticsRules.should_retarget_after_target_lost(0, true, false, false, false))
	assert_false(AiTacticsRules.should_retarget_after_target_lost(42, false, false, false, false))
	assert_false(AiTacticsRules.should_retarget_after_target_lost(42, true, true, false, false))
	assert_false(AiTacticsRules.should_retarget_after_target_lost(42, true, false, true, false))
	assert_false(AiTacticsRules.should_retarget_after_target_lost(42, true, false, false, true))


func _make_world() -> SkirmishWorld:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	assert_not_null(scene, "test valley scene loads")
	if scene == null:
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	assert_not_null(map, "test valley instantiates")
	if map == null:
		return null
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "AiRetargetWorld"
	add_root_node(world)
	world.configure(map, {}, {
		"auto_attack_enabled": false, "fog_of_war_enabled": false,
		"heroes_enabled": false, "territory_enabled": false,
		"starting_age_id": "age.feudal",
	})
	world.set_physics_process(false)
	world.set_ai_enabled(false)
	world.start_match()
	return world


func _open_spot(world: SkirmishWorld, origin: Vector3, min_radius: float, max_radius: float, clearance: float) -> Vector3:
	for ring: int in range(int(ceil(min_radius)), int(ceil(max_radius)) + 1):
		for step: int in range(24):
			var angle: float = TAU * float(step) / 24.0
			var x: float = origin.x + cos(angle) * float(ring)
			var z: float = origin.z + sin(angle) * float(ring)
			if not world.get_bounds().grow(-(clearance + 2.0)).has_point(Vector2(x, z)):
				continue
			if world.is_position_blocked_for_unit(x, z, clearance, &"land"):
				continue
			return Vector3(x, world.get_land_ground_y(x, z), z)
	return Vector3.INF


func _spawn_ai_fighters(world: SkirmishWorld, home: Vector3) -> Array[SkirmishUnitEntity]:
	var fighters: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world._unit_entities:
		if unit.owner_player_id == 2 and not unit.is_worker() and not unit.is_naval() and unit.is_alive():
			fighters.append(unit)
	while fighters.size() < 3:
		var spot: Vector3 = _open_spot(world, home, 6.0, 16.0, 1.5)
		assert_true(spot.is_finite(), "found open spawn spot near home")
		if not spot.is_finite():
			break
		var spawned: SkirmishUnitEntity = world._spawn_unit(2, &"unit.militia", spot)
		assert_not_null(spawned, "spawned extra AI militia")
		if spawned == null:
			break
		fighters.append(spawned)
	return fighters


func _teleport_near(unit: SkirmishUnitEntity, world: SkirmishWorld, origin: Vector3, offset: Vector3) -> void:
	var x: float = origin.x + offset.x
	var z: float = origin.z + offset.z
	unit.global_position = Vector3(x, world.get_land_ground_y(x, z), z)


func test_ai_retargets_immediately_after_building_destroyed() -> void:
	var world: SkirmishWorld = await _make_world()
	if world == null:
		return
	var controller: SkirmishAiController = world.get_ai_controller(2)
	assert_not_null(controller, "AI controller exists for player 2")
	if controller == null:
		return
	var home: Vector3 = controller._get_own_town_center_position()
	# Remove hostile field units so the assault wave targets hostile buildings.
	for hostile_unit: SkirmishUnitEntity in world.get_units(1):
		world._apply_damage_to_entity(hostile_unit, 100000.0)
	for unit_after: SkirmishUnitEntity in world.get_units(1):
		assert_false(unit_after.is_alive(), "hostile field unit removed")
	var pos_a: Vector3 = _open_spot(world, home, 30.0, 60.0, 4.0)
	assert_true(pos_a.is_finite(), "found first building spot")
	if not pos_a.is_finite():
		return
	var building_a: BuildingEntity = world._spawn_building(1, &"building.barracks", pos_a, true)
	assert_not_null(building_a, "spawned hostile barracks")
	if building_a == null:
		return
	var pos_b: Vector3 = _open_spot(world, pos_a, 12.0, 30.0, 4.0)
	assert_true(pos_b.is_finite(), "found second building spot")
	if not pos_b.is_finite():
		return
	var building_b: BuildingEntity = world._spawn_building(1, &"building.archery_range", pos_b, true)
	assert_not_null(building_b, "spawned hostile archery range")
	if building_b == null:
		return
	var fighters: Array[SkirmishUnitEntity] = _spawn_ai_fighters(world, home)
	assert_eq(fighters.size(), 3, "three AI fighters ready")
	controller._elapsed = 400.0
	controller._assault_engaged = true
	controller._retreating = false
	controller._home_defending = false
	controller._decision_timer = 100.0
	controller._attack_timer = 3.5
	controller._last_threat_evaluation = {"threat_level": 0.0, "hotspots": []}
	controller._last_plan = {
		"stance": StrategicPlanner.STANCE_ATTACK, "threat_level": 0.0,
		"attack": true, "defend": false, "retreat": false,
	}
	controller.set_enabled(true)
	controller._invalidate_world_cache()
	controller._run_attack_step()
	var first_id: int = controller._attack_last_target_id
	assert_true(first_id == building_a.entity_id or first_id == building_b.entity_id, "first building targeted")
	if first_id != building_a.entity_id and first_id != building_b.entity_id:
		return
	var first_building: BuildingEntity = building_a if first_id == building_a.entity_id else building_b
	var second_building: BuildingEntity = building_b if first_building == building_a else building_a
	# Move the squad into attack range and lock its attack order on target one.
	_teleport_near(fighters[0], world, first_building.global_position, Vector3(4.0, 0.0, 0.0))
	_teleport_near(fighters[1], world, first_building.global_position, Vector3(0.0, 0.0, 4.0))
	_teleport_near(fighters[2], world, first_building.global_position, Vector3(-4.0, 0.0, 0.0))
	controller._invalidate_world_cache()
	controller._run_attack_step()
	for unit: SkirmishUnitEntity in fighters:
		assert_eq(unit.get_task(), SkirmishUnitEntity.TASK_ATTACK, "squad attacking first building")
		assert_eq(unit.get_task_target_id(), first_building.entity_id, "attack target is first building")
	# Destroy the building through the real world damage/death flow; attackers
	# are stopped by world cleanup and must be retargeted on the same tick.
	var first_id_plus: int = first_building.entity_id
	world._apply_damage_to_entity(first_building, 100000.0)
	assert_null(world.get_entity_by_id(first_id_plus), "first building destroyed and removed")
	var attack_timer_before: float = controller._attack_timer
	assert_greater(attack_timer_before, 1.0, "regular attack timer still far from firing")
	controller.advance(0.1)
	assert_eq(controller._attack_last_target_id, second_building.entity_id, "next building acquired immediately")
	assert_almost_eq(controller._attack_wave_cooldown, 0.0, 0.001, "no regroup cooldown after kill")
	assert_eq(controller._attack_failed_waves, 0, "failed wave memory reset on kill")
	for unit: SkirmishUnitEntity in fighters:
		if unit.get_task() == SkirmishUnitEntity.TASK_ATTACK:
			assert_eq(unit.get_task_target_id(), second_building.entity_id, "ordered attack on next building")
			continue
		assert_eq(unit.get_task(), SkirmishUnitEntity.TASK_MOVE, "ordered toward next building")
		var to_next: float = Vector2(
			unit.get_move_target().x - second_building.global_position.x,
			unit.get_move_target().z - second_building.global_position.z
		).length()
		assert_less_equal(to_next, 4.0, "move target is next building")


func test_non_siege_attackers_do_not_treat_stone_walls_as_attackable_block_line() -> void:
	var world: SkirmishWorld = await _make_world()
	if world == null:
		return
	var hostile_tc: BuildingEntity = null
	for building: BuildingEntity in world.get_buildings(1):
		if building != null and building.definition != null \
				and building.definition.building_id == &"building.town_center":
			hostile_tc = building
			break
	assert_not_null(hostile_tc, "player 1 town center exists")
	if hostile_tc == null:
		return
	var center: Vector3 = hostile_tc.position
	var unit_x: float = center.x + 9.0
	var unit_pos := Vector3(unit_x, world.get_land_ground_y(unit_x, center.z), center.z)
	var wall_pos := Vector3(
		center.x + 4.5, world.get_land_ground_y(center.x + 4.5, center.z), center.z
	)
	var militia: SkirmishUnitEntity = world._spawn_unit(2, &"unit.militia", unit_pos)
	var catapult: SkirmishUnitEntity = world._spawn_unit(
		2, &"unit.catapult", Vector3(unit_x, world.get_land_ground_y(unit_x, center.z + 2.0), center.z + 2.0)
	)
	assert_not_null(militia, "militia spawned")
	assert_not_null(catapult, "catapult spawned")
	if militia == null or catapult == null:
		return
	var stone_wall: BuildingEntity = world._spawn_building(1, &"building.stone_wall", wall_pos, true)
	assert_not_null(stone_wall, "stone wall spawned")
	if stone_wall == null:
		return
	world._wall_attack_blockers.clear()
	world._wall_attack_blockers.append(stone_wall)
	assert_false(
		world._enemy_wall_blocks_attack_line(militia, hostile_tc),
		"non-siege militia routes around stone wall instead of pushing into it"
	)
	assert_true(
		world._enemy_wall_blocks_attack_line(catapult, hostile_tc),
		"siege catapult still engages blocking stone wall"
	)
	var wooden_wall: BuildingEntity = world._spawn_building(1, &"building.wooden_wall", wall_pos, true)
	assert_not_null(wooden_wall, "wooden wall spawned")
	if wooden_wall == null:
		return
	world._wall_attack_blockers.clear()
	world._wall_attack_blockers.append(wooden_wall)
	assert_true(
		world._enemy_wall_blocks_attack_line(militia, hostile_tc),
		"non-siege militia can still attack blocking wooden palisade"
	)
