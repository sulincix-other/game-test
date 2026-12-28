extends "res://tests/framework/test_case.gd"
## Integration tests for siege-only stone fortifications: data flags, siege
## attacker rules, attack-order rejection (`needs_siege`) across single/mixed
## selections and hero ranged shots, the direct damage safety net, and the
## wooden-wall exception.

const PLAYER: int = 1
const ENEMY: int = 2
const STEP: float = 0.1


func _create_world(options: Dictionary = {}) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "WallSiegeOnlyWorld"
	add_root_node(world)
	world.configure(map, {}, options)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _simulate(world: SkirmishWorld, seconds: float) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		var slice: float = minf(STEP, remaining)
		world.advance(slice)
		remaining -= slice


func _stock(world: SkirmishWorld, player_id: int) -> void:
	var inventory: ResourceInventory = world.get_economy()[player_id] as ResourceInventory
	inventory.add(&"wood", 5000)
	inventory.add(&"stone", 5000)
	inventory.add(&"gold", 5000)
	inventory.add(&"food", 5000)


func _force_imperial(world: SkirmishWorld) -> void:
	_stock(world, PLAYER)
	var age_service: AgeService = world.get_age_service()
	var guard: int = 0
	while age_service.get_current_age_order(PLAYER) < 4 and guard < 5:
		guard += 1
		var next_age: AgeDefinition = age_service.get_next_age_definition(PLAYER)
		if next_age == null:
			return
		var completed: Array[StringName] = []
		for required_id: StringName in next_age.required_buildings:
			completed.append(required_id)
		var result: Dictionary = age_service.start_advance(PLAYER, completed)
		if not bool(result.get("ok", false)):
			return
		_simulate(world, next_age.advance_time_seconds + 0.2)
	_stock(world, PLAYER)


## Open dry ground for a direct enemy spawn, independent of build-menu age or
## prerequisite chains (terrain + existing buildings/resource nodes + walls).
func _find_open_spot(world: SkirmishWorld, building_id: StringName, clearance: float = 1.6) -> Vector3:
	var definition: BuildingDefinition = world.get_building_definition(building_id)
	if definition == null:
		return Vector3.INF
	var bounds: Rect2 = world.get_bounds()
	var entities: Dictionary = world.get("_entities") as Dictionary
	var z: float = bounds.position.y + 5.0
	while z <= bounds.end.y - 5.0:
		var x: float = bounds.position.x + 5.0
		while x <= bounds.end.x - 5.0:
			var candidate := Vector3(x, 0.0, z)
			if world._validate_building_terrain(definition, candidate, 0.0) != &"":
				x += 1.7
				continue
			# Also require the unit spawn column south of the wall to be clear
			# of static blockers so spawned attackers are never inside a node.
			var spawn_column_free: bool = true
			for offset_z: float in [2.2, 2.5, 4.0]:
				if world.is_position_blocked_for_unit(x, z + offset_z, 0.38, &"land"):
					spawn_column_free = false
					break
			if not spawn_column_free:
				x += 1.7
				continue
			var free: bool = true
			for raw: Variant in entities.values():
				if raw is BuildingEntity and (raw as BuildingEntity).is_alive():
					var other: BuildingEntity = raw as BuildingEntity
					if FootprintCollision.circle_overlap(
						world.get_building_obb(other), Vector2(x, z), clearance, 0.6
					):
						free = false
						break
				elif raw is ResourceNodeEntity and (raw as ResourceNodeEntity).is_alive():
					var node: ResourceNodeEntity = raw as ResourceNodeEntity
					if Vector2(node.position.x - x, node.position.z - z).length() < node.get_selection_radius() + clearance + 0.6:
						free = false
						break
			if free:
				return candidate
			x += 1.7
		z += 1.7
	return Vector3.INF


func test_data_flags_and_siege_attacker_rules() -> void:
	var expectations: Dictionary = {
		&"building.wooden_wall": false,
		&"building.stone_wall": true,
		&"building.reinforced_wall": true,
		&"building.great_wall": true,
		&"building.wooden_gate": false,
		&"building.stone_gate": true,
		&"building.reinforced_gate": true,
		&"building.great_gate": true,
	}
	for building_id: StringName in expectations.keys():
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
		assert_not_null(definition, "%s loads" % String(building_id))
		if definition == null:
			continue
		var expected: bool = bool(expectations[building_id])
		assert_eq(definition.siege_only_attack, expected, "%s siege_only_attack" % String(building_id))
		assert_eq(SiegeRules.requires_siege_attacker(definition), expected, "%s rule helper" % String(building_id))
	assert_true(SiegeRules.requires_siege_attacker({"siege_only_attack": true}), "dictionary contract works")
	assert_false(SiegeRules.requires_siege_attacker({"siege_only_attack": false}))
	assert_false(SiegeRules.requires_siege_attacker(null))
	for unit_id: StringName in [&"unit.catapult", &"unit.battering_ram", &"unit.trebuchet", &"unit.bombard"]:
		var siege_def: UnitDefinition = SkirmishContentRegistry.get_unit_definition(unit_id)
		assert_not_null(siege_def, "%s loads" % String(unit_id))
		if siege_def != null:
			assert_true(SiegeRules.is_siege_attacker(siege_def), "%s is a siege attacker" % String(unit_id))
	for unit_id: StringName in [&"unit.militia", &"unit.archer", &"unit.knight", &"unit.worker"]:
		var regular_def: UnitDefinition = SkirmishContentRegistry.get_unit_definition(unit_id)
		assert_not_null(regular_def, "%s loads" % String(unit_id))
		if regular_def != null:
			assert_false(SiegeRules.is_siege_attacker(regular_def), "%s is not a siege attacker" % String(unit_id))


func test_non_siege_orders_and_damage_rejected_for_stone_tiers_and_gates() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_imperial(world)
	var spot: Vector3 = _find_open_spot(world, &"building.stone_wall")
	assert_true(spot.is_finite(), "open stone wall spot")
	if not spot.is_finite():
		return
	var militia: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.militia", spot + Vector3(0.0, 0.0, 2.5))
	var catapult: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.catapult", spot + Vector3(0.0, 0.0, 4.0))
	assert_not_null(militia)
	assert_not_null(catapult)
	if militia == null or catapult == null:
		return
	var feedbacks: Array[String] = []
	world.feedback.connect(func(player_id: int, message: String, _is_error: bool) -> void:
		if player_id == PLAYER:
			feedbacks.append(message))
	for building_id: StringName in [
		&"building.stone_wall", &"building.reinforced_wall", &"building.great_wall",
		&"building.stone_gate", &"building.reinforced_gate", &"building.great_gate",
	]:
		var wall: BuildingEntity = world._spawn_building(ENEMY, building_id, spot, true)
		assert_not_null(wall, "%s spawned" % String(building_id))
		if wall == null:
			continue
		var blocked: Dictionary = world.can_attack_target(PLAYER, [militia.entity_id] as Array[int], wall.entity_id)
		assert_false(bool(blocked.get("ok", true)), "%s rejects militia order" % String(building_id))
		assert_eq(StringName(blocked.get("reason", &"")), &"needs_siege", "%s reason" % String(building_id))
		assert_true(String(blocked.get("message", "")).contains("Siege weapons"), "%s message mentions siege" % String(building_id))
		var health_before: float = wall.get_health()
		assert_false(
			world.request_attack(PLAYER, [militia.entity_id] as Array[int], wall.entity_id),
			"%s refuses non-siege request_attack" % String(building_id)
		)
		assert_eq(StringName(militia.get_task()), SkirmishUnitEntity.TASK_IDLE, "militia was not ordered onto the wall")
		world._apply_damage_to_entity(wall, 40.0, militia)
		assert_almost_eq(wall.get_health(), health_before, 0.001, "%s ignores direct non-siege damage" % String(building_id))
		world._apply_damage_to_entity(wall, 40.0, null)
		assert_almost_eq(wall.get_health(), health_before, 0.001, "%s ignores sourceless damage" % String(building_id))
		var allowed: Dictionary = world.can_attack_target(PLAYER, [catapult.entity_id] as Array[int], wall.entity_id)
		assert_true(bool(allowed.get("ok", false)), "%s accepts catapult order: %s" % [String(building_id), str(allowed)])
		world._apply_damage_to_entity(wall, 40.0, catapult)
		assert_true(wall.get_health() < health_before, "%s takes siege damage" % String(building_id))
		world._on_building_died(wall)
	assert_true(feedbacks.size() >= 6, "rejections emit player feedback")
	for message: String in feedbacks:
		assert_true(message.contains("Siege weapons"), "feedback explains siege requirement: %s" % message)


func test_mixed_selection_filters_to_siege_only_and_orders_them() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_imperial(world)
	var spot: Vector3 = _find_open_spot(world, &"building.stone_wall")
	assert_true(spot.is_finite())
	if not spot.is_finite():
		return
	var wall: BuildingEntity = world._spawn_building(ENEMY, &"building.stone_wall", spot, true)
	var militia: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.militia", spot + Vector3(0.0, 0.0, 2.5))
	var ram: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.battering_ram", spot + Vector3(0.0, 0.0, 4.0))
	assert_not_null(wall)
	assert_not_null(militia)
	assert_not_null(ram)
	if wall == null or militia == null or ram == null:
		return
	var ids: Array[int] = [militia.entity_id, ram.entity_id]
	var check: Dictionary = world.can_attack_target(PLAYER, ids, wall.entity_id)
	assert_true(bool(check.get("ok", false)), "mixed selection accepted for siege subset")
	assert_eq(int(check.get("skipped", -1)), 1, "non-siege unit filtered out")
	var allowed_ids: Array[int] = []
	allowed_ids.assign(check.get("unit_ids", [] as Array[int]))
	assert_eq(allowed_ids, [ram.entity_id] as Array[int], "only the ram receives the attack order")
	var health_before: float = wall.get_health()
	assert_true(world.request_attack(PLAYER, ids, wall.entity_id))
	assert_eq(ram.get_task(), SkirmishUnitEntity.TASK_ATTACK, "ram ordered to attack")
	assert_eq(ram.get_task_target_id(), wall.entity_id)
	assert_eq(militia.get_task(), SkirmishUnitEntity.TASK_IDLE, "militia keeps its idle task")
	_simulate(world, 3.0)
	assert_true(wall.get_health() < health_before, "siege unit actually damages the stone wall through the attack task")


func test_wooden_walls_and_wooden_gate_accept_non_siege_attacks() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_imperial(world)
	var spot: Vector3 = _find_open_spot(world, &"building.wooden_wall")
	assert_true(spot.is_finite())
	if not spot.is_finite():
		return
	for building_id: StringName in [&"building.wooden_wall", &"building.wooden_gate"]:
		var wooden: BuildingEntity = world._spawn_building(ENEMY, building_id, spot, true)
		var militia: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.militia", spot + Vector3(0.0, 0.0, 2.5))
		assert_not_null(wooden)
		assert_not_null(militia)
		if wooden == null or militia == null:
			continue
		assert_false(world._attack_blocked_by_siege_requirement(militia.definition, wooden), "%s not siege-gated" % String(building_id))
		var check: Dictionary = world.can_attack_target(PLAYER, [militia.entity_id] as Array[int], wooden.entity_id)
		assert_true(bool(check.get("ok", false)), "%s accepts militia: %s" % [String(building_id), str(check)])
		var health_before: float = wooden.get_health()
		world._apply_damage_to_entity(wooden, 30.0, militia)
		assert_true(wooden.get_health() < health_before, "%s takes non-siege damage" % String(building_id))
		world._on_building_died(wooden)


func test_tick_guard_stops_non_siege_attack_on_promoted_wall() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_imperial(world)
	var spot: Vector3 = _find_open_spot(world, &"building.wooden_wall")
	assert_true(spot.is_finite())
	if not spot.is_finite():
		return
	# Start with a wooden wall (non-siege can attack), then promote it in place
	# to a stone wall while the militia is already attacking.
	var wall: BuildingEntity = world._spawn_building(ENEMY, &"building.wooden_wall", spot, true)
	var militia: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.militia", spot + Vector3(0.0, 0.0, 2.2))
	assert_not_null(wall)
	assert_not_null(militia)
	if wall == null or militia == null:
		return
	assert_true(world.request_attack(PLAYER, [militia.entity_id] as Array[int], wall.entity_id))
	assert_eq(militia.get_task(), SkirmishUnitEntity.TASK_ATTACK)
	var stone_def: BuildingDefinition = world.get_building_definition(&"building.stone_wall")
	assert_not_null(stone_def)
	if stone_def == null:
		return
	wall.begin_upgrade(stone_def)
	wall.advance_upgrade(5.0)
	var target_stats: Dictionary = world._resolve_building_stats_for(ENEMY, stone_def)
	assert_true(wall.complete_upgrade(target_stats), "in-place wall promotion succeeded")
	var health_before: float = wall.get_health()
	_simulate(world, 1.5)
	assert_eq(militia.get_task(), SkirmishUnitEntity.TASK_IDLE, "militia drops attack when target becomes siege-only")
	assert_almost_eq(wall.get_health(), health_before, 0.001, "promoted stone wall takes no non-siege damage")


func test_hero_ranged_attack_reports_needs_siege_without_spending_cooldown() -> void:
	var world: SkirmishWorld = await _create_world({"heroes_enabled": true})
	_force_imperial(world)
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero, "hero spawned")
	if hero == null:
		return
	var bounds: Rect2 = world.get_bounds()
	var aim: Vector3 = SkirmishHeroRangedRules.sanitize_aim_direction(Vector3.RIGHT)
	if hero.global_position.x + 6.0 > bounds.end.x - 2.0:
		aim = Vector3.LEFT
	var wall_pos: Vector3 = hero.global_position + aim * 4.0
	wall_pos.y = world._ground_height_at(wall_pos.x, wall_pos.z)
	var wall: BuildingEntity = world._spawn_building(ENEMY, &"building.stone_wall", wall_pos, true)
	assert_not_null(wall)
	if wall == null:
		return
	var to_wall: Vector3 = SkirmishHeroRangedRules.sanitize_aim_direction(wall_pos - hero.global_position)
	var service: HeroRangedAttackService = world.get_hero_ranged_service()
	assert_not_null(service)
	if service == null:
		return
	var cooldown_before: float = service.get_cooldown_remaining(hero.entity_id)
	var result: Dictionary = world.request_hero_ranged_attack(PLAYER, hero.entity_id, to_wall)
	assert_false(bool(result.get("ok", true)), "hero shot at stone wall rejected")
	assert_eq(StringName(result.get("reason", &"")), &"needs_siege", "hero ranged failure reason is needs_siege")
	assert_almost_eq(service.get_cooldown_remaining(hero.entity_id), cooldown_before, 0.001, "no cooldown spent")
	assert_eq(service.get_active_shots().size(), 0, "no projectile fired")
	assert_true(world._attack_blocked_by_siege_requirement(hero.definition, wall), "helper flags the hero as non-siege")
	var failure: Dictionary = HeroRangedAttackService.build_failure_result(&"needs_siege")
	assert_eq(StringName(failure.get("reason", &"")), &"needs_siege")
