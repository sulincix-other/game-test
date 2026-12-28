extends "res://tests/framework/test_case.gd"
## World contract for Barracks / Archery Range / Stable building tiers:
## training is gated by both tier and age, each building instance upgrades
## independently in place (entity id/position preserved, costs/time spent once,
## stats/name/trains/banner swap on completion) and invalid requests reject
## without side effects.

const PLAYER: int = 1
const ENEMY: int = 2
const STEP: float = 0.1
const IMPERIAL_BUILDING_HEALTH: float = 1.15

const FAMILIES: Dictionary = {
	&"building.barracks": {
		"tier2": &"building.barracks_veteran", "tier3": &"building.barracks_elite",
		"tier1_units": [&"unit.militia", &"unit.spearman", &"unit.axeman"],
		"tier2_added": [&"unit.swordsman", &"unit.pikeman", &"unit.berserker"],
		"tier3_added": [&"unit.man_at_arms", &"unit.halberdier"],
		"hp": [520.0, 700.0, 880.0], "costs": [[80, 0, 0], [70, 25, 0], [100, 55, 25]],
		"times": [20.0, 14.0, 20.0],
		"names": ["Barracks", "Veteran Barracks", "Elite Barracks"],
	},
	&"building.archery_range": {
		"tier2": &"building.archery_range_veteran", "tier3": &"building.archery_range_elite",
		"tier1_units": [&"unit.archer", &"unit.slinger", &"unit.skirmisher"],
		"tier2_added": [&"unit.crossbowman"],
		"tier3_added": [&"unit.longbowman", &"unit.marksman"],
		"hp": [480.0, 650.0, 820.0], "costs": [[100, 0, 0], [75, 25, 0], [105, 55, 25]],
		"times": [22.0, 15.0, 21.0],
		"names": ["Archery Range", "Veteran Archery Range", "Elite Archery Range"],
	},
	&"building.stable": {
		"tier2": &"building.stable_veteran", "tier3": &"building.stable_elite",
		"tier1_units": [&"unit.scout", &"unit.war_hound", &"unit.cavalry"],
		"tier2_added": [&"unit.horse_archer", &"unit.outrider", &"unit.lancer"],
		"tier3_added": [&"unit.dragoon"],
		"hp": [500.0, 675.0, 850.0], "costs": [[110, 0, 0], [80, 30, 0], [110, 60, 30]],
		"times": [24.0, 16.0, 22.0],
		"names": ["Stable", "Veteran Stable", "Elite Stable"],
	},
}


func _create_world(ai_enabled: bool = false) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "BuildingTiersWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(ai_enabled)
	world.start_match()
	world.set_physics_process(false)
	return world


func _simulate(world: SkirmishWorld, seconds: float) -> void:
	var remaining: float = seconds
	while remaining > 0.0001 and not world.is_match_over():
		var slice: float = minf(STEP, remaining)
		world.advance(slice)
		remaining -= slice


func _stock(world: SkirmishWorld, player_id: int = PLAYER) -> void:
	var inventory: ResourceInventory = world.get_economy()[player_id] as ResourceInventory
	for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
		inventory.add(kind, 5000)


func _clear_resources(world: SkirmishWorld, player_id: int = PLAYER) -> void:
	var inventory: ResourceInventory = world.get_economy()[player_id] as ResourceInventory
	inventory.spend(inventory.get_snapshot())


func _force_age_order(world: SkirmishWorld, target_order: int, player_id: int = PLAYER) -> void:
	_stock(world, player_id)
	var age_service: AgeService = world.get_age_service()
	var guard: int = 0
	while age_service.get_current_age_order(player_id) < target_order and guard < 5:
		guard += 1
		var next_age: AgeDefinition = age_service.get_next_age_definition(player_id)
		if next_age == null:
			return
		var completed: Array[StringName] = []
		for required_id: StringName in next_age.required_buildings:
			completed.append(required_id)
		if not bool(age_service.start_advance(player_id, completed).get("ok", false)):
			return
		_simulate(world, next_age.advance_time_seconds + 0.2)
	_stock(world, player_id)


func _find_open_spot(world: SkirmishWorld, building_id: StringName, clearance: float = 3.0) -> Vector3:
	var definition: BuildingDefinition = world.get_building_definition(building_id)
	if definition == null:
		return Vector3.INF
	var bounds: Rect2 = world.get_bounds()
	var entities: Dictionary = world.get("_entities") as Dictionary
	var z: float = bounds.position.y + 6.0
	while z <= bounds.end.y - 6.0:
		var x: float = bounds.position.x + 6.0
		while x <= bounds.end.x - 6.0:
			var candidate := Vector3(x, 0.0, z)
			if world._validate_building_terrain(definition, candidate, 0.0) != &"":
				x += 2.0
				continue
			var free: bool = true
			for raw: Variant in entities.values():
				if raw is BuildingEntity and (raw as BuildingEntity).is_alive():
					if FootprintCollision.circle_overlap(
						world.get_building_obb(raw as BuildingEntity), Vector2(x, z), clearance, 0.6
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
			x += 2.0
		z += 2.0
	return Vector3.INF


func _spawn(
	world: SkirmishWorld, building_id: StringName, constructed: bool = true, player_id: int = PLAYER
) -> BuildingEntity:
	var spot: Vector3 = _find_open_spot(world, building_id)
	assert_true(spot.is_finite(), "open spot for %s" % String(building_id))
	if not spot.is_finite():
		return null
	var building: BuildingEntity = world._spawn_building(player_id, building_id, spot, constructed)
	assert_not_null(building, "%s spawned" % String(building_id))
	return building


func _ids(values: Array) -> Array[StringName]:
	var result: Array[StringName] = []
	for value: Variant in values:
		result.append(value as StringName)
	return result


func _clear_queue(world: SkirmishWorld, entity_id: int) -> void:
	var production: SkirmishProductionService = world.get("_production_service") as SkirmishProductionService
	if production != null:
		production.clear(entity_id)


func _assert_train(
	world: SkirmishWorld,
	building: BuildingEntity,
	unit_id: StringName,
	expected_ok: bool,
	expected_reason: StringName
) -> void:
	var before: Dictionary = world.get_player_resources(PLAYER)
	var result: Dictionary = world.request_train(PLAYER, building.entity_id, unit_id)
	var label: String = "%s -> %s" % [building.get_display_name(), String(unit_id)]
	if expected_ok:
		assert_eq(result, {"ok": true, "reason": &"ok"}, "%s should be accepted" % label)
		assert_true(world.get_production_queue(building.entity_id).has(unit_id), "%s queued" % label)
		var entries: Array[Dictionary] = world.get_production_queue_entries(building.entity_id)
		if not entries.is_empty():
			assert_eq(entries.back()["unit_id"], unit_id, "%s queue entry" % label)
		assert_true(world.get_player_resources(PLAYER) != before, "%s spent resources" % label)
		_clear_queue(world, building.entity_id)
	else:
		assert_eq(result, {"ok": false, "reason": expected_reason}, "%s should be rejected as %s" % [label, String(expected_reason)])
		assert_eq(world.get_player_resources(PLAYER), before, "%s rejected without spending" % label)
		assert_true(world.get_production_queue(building.entity_id).is_empty(), "%s queues nothing" % label)


func _expected_hp(world: SkirmishWorld, definition: BuildingDefinition) -> float:
	var effects: Dictionary = world.get_age_perk_effects(PLAYER)
	return definition.max_health * float(effects.get("building_health_multiplier", 1.0))


func _assert_banner_height(building: BuildingEntity, expected: float) -> void:
	assert_almost_eq(building.get_tier_banner_height(), expected, 0.001, "%s tier banner height" % building.get_display_name())
	var banner: Node3D = TeamColorApplier.get_banner(building.get_visual_root())
	assert_not_null(banner, "%s has team banner" % building.get_display_name())
	if banner == null:
		return
	var pole: MeshInstance3D = banner.get_node_or_null("Pole") as MeshInstance3D
	assert_not_null(pole, "%s banner pole exists" % building.get_display_name())
	if pole != null:
		var pole_mesh: CylinderMesh = pole.mesh as CylinderMesh
		assert_not_null(pole_mesh, "%s banner pole mesh exists" % building.get_display_name())
		if pole_mesh != null:
			assert_almost_eq(pole_mesh.height, expected, 0.001, "%s banner pole height matches tier" % building.get_display_name())


func test_tier_training_gating_matrix_at_imperial() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_age_order(world, 4)
	assert_eq(world.get_current_age(PLAYER), &"age.imperial")
	_stock(world)
	for raw_base: Variant in FAMILIES.keys():
		var base_id: StringName = raw_base as StringName
		var row: Dictionary = FAMILIES[base_id] as Dictionary
		var tier_ids: Array[StringName] = [base_id, row["tier2"] as StringName, row["tier3"] as StringName]
		var tier1_units: Array[StringName] = _ids(row["tier1_units"] as Array)
		var tier2_units: Array[StringName] = _ids(row["tier2_added"] as Array)
		var tier3_units: Array[StringName] = _ids(row["tier3_added"] as Array)
		for tier_index: int in range(3):
			var tier_id: StringName = tier_ids[tier_index]
			var definition: BuildingDefinition = world.get_building_definition(tier_id)
			var building: BuildingEntity = _spawn(world, tier_id)
			assert_not_null(building, "spawned %s" % String(tier_id))
			if building == null or definition == null:
				continue
			var expected_trains: Array[StringName] = []
			expected_trains.append_array(tier1_units)
			if tier_index >= 1:
				expected_trains.append_array(tier2_units)
			if tier_index >= 2:
				expected_trains.append_array(tier3_units)
			assert_eq(definition.trains, expected_trains, "%s trains match tier table" % String(tier_id))
			assert_eq(world.get_units_for_building(building.entity_id), expected_trains, "%s entity roster" % String(tier_id))
			assert_eq(world.get_trainable_unit_ids_for_player(PLAYER, tier_id), expected_trains, "%s definition roster" % String(tier_id))
			for unit_id: StringName in tier1_units:
				_assert_train(world, building, unit_id, true, &"")
			for unit_id: StringName in tier2_units:
				_assert_train(world, building, unit_id, tier_index >= 1, &"" if tier_index >= 1 else &"cannot_train")
			for unit_id: StringName in tier3_units:
				_assert_train(world, building, unit_id, tier_index >= 2, &"" if tier_index >= 2 else &"cannot_train")
	# Authoritative network command executor maps train/upgrade intents to the
	# same per-building tier rules.
	var exec_base: BuildingEntity = _spawn(world, &"building.barracks")
	if exec_base == null:
		return
	_stock(world)
	var before_exec: Dictionary = world.get_player_resources(PLAYER)
	assert_false(
		SkirmishCommandExecutor.execute(world, PLAYER, &"train", {
			"building_entity_id": exec_base.entity_id, "unit_id": &"unit.swordsman",
		}),
		"executor rejects tier-locked train"
	)
	assert_eq(world.get_player_resources(PLAYER), before_exec, "rejected executor train spends nothing")
	assert_true(
		SkirmishCommandExecutor.execute(world, PLAYER, &"upgrade_building", {
			"building_entity_id": exec_base.entity_id, "target_id": &"building.barracks_veteran",
		}),
		"executor starts per-building tier upgrade"
	)
	assert_eq(exec_base.get_upgrade_target_id(), &"building.barracks_veteran")
	_simulate(world, world.get_upgrade_time(exec_base.entity_id, &"building.barracks_veteran") + 0.2)
	assert_eq(exec_base.definition.building_id, &"building.barracks_veteran", "executor upgrade completed on that instance")
	assert_true(
		SkirmishCommandExecutor.execute(world, PLAYER, &"train", {
			"building_entity_id": exec_base.entity_id, "unit_id": &"unit.swordsman",
		}),
		"executor accepts veteran train"
	)
	assert_true(world.get_production_queue(exec_base.entity_id).has(&"unit.swordsman"), "executor train enqueued")


func test_age_locks_still_apply_on_top_of_building_tier() -> void:
	var world: SkirmishWorld = await _create_world()
	_stock(world)
	var barracks: BuildingEntity = _spawn(world, &"building.barracks")
	var archery: BuildingEntity = _spawn(world, &"building.archery_range")
	var stable: BuildingEntity = _spawn(world, &"building.stable")
	if barracks == null or archery == null or stable == null:
		return
	# Outpost: tier gate rejects strong Outpost-unlocked units; age lock rejects
	# the Feudal units that are already listed on the Tier I roster.
	_assert_train(world, barracks, &"unit.militia", true, &"")
	_assert_train(world, barracks, &"unit.spearman", true, &"")
	_assert_train(world, barracks, &"unit.axeman", false, &"age_locked")
	_assert_train(world, barracks, &"unit.swordsman", false, &"cannot_train")
	_assert_train(world, barracks, &"unit.pikeman", false, &"cannot_train")
	_assert_train(world, barracks, &"unit.berserker", false, &"cannot_train")
	_assert_train(world, barracks, &"unit.man_at_arms", false, &"cannot_train")
	_assert_train(world, barracks, &"unit.halberdier", false, &"cannot_train")
	_assert_train(world, archery, &"unit.archer", true, &"")
	_assert_train(world, archery, &"unit.crossbowman", false, &"cannot_train")
	_assert_train(world, archery, &"unit.slinger", false, &"age_locked")
	_assert_train(world, archery, &"unit.skirmisher", false, &"age_locked")
	_assert_train(world, archery, &"unit.longbowman", false, &"cannot_train")
	_assert_train(world, archery, &"unit.marksman", false, &"cannot_train")
	_assert_train(world, stable, &"unit.cavalry", true, &"")
	_assert_train(world, stable, &"unit.scout", false, &"age_locked")
	_assert_train(world, stable, &"unit.war_hound", false, &"age_locked")
	_assert_train(world, stable, &"unit.horse_archer", false, &"cannot_train")
	_assert_train(world, stable, &"unit.outrider", false, &"cannot_train")
	_assert_train(world, stable, &"unit.lancer", false, &"cannot_train")
	_assert_train(world, stable, &"unit.dragoon", false, &"cannot_train")
	for building: BuildingEntity in [barracks, archery, stable]:
		var options: Array[Dictionary] = world.get_upgrade_options(building.entity_id, PLAYER)
		assert_eq(options.size(), 1, "%s single tier option" % building.get_display_name())
		if not options.is_empty():
			assert_false(bool(options[0]["available"]), "%s upgrade unavailable in Outpost" % building.get_display_name())
			assert_eq(StringName(options[0]["reason"]), &"age_locked", "%s upgrade age_locked in Outpost" % building.get_display_name())
		var before: Dictionary = world.get_player_resources(PLAYER)
		assert_eq(world.request_upgrade_building(PLAYER, building.entity_id), {"ok": false, "reason": &"age_locked"})
		assert_eq(world.get_player_resources(PLAYER), before, "age-locked tier upgrade spends nothing")
	# Feudal: Veteran tiers unlock; their Tier II units train, Castle/Imperial
	# units stay age-locked, and Elite upgrades stay age-locked.
	_force_age_order(world, 2)
	assert_eq(world.get_current_age(PLAYER), &"age.feudal")
	for building: BuildingEntity in [barracks, archery, stable]:
		assert_eq(world.request_upgrade_building(PLAYER, building.entity_id), {"ok": true, "reason": &"ok"}, "Feudal tier upgrade starts")
		_simulate(world, world.get_upgrade_time(building.entity_id, building.get_upgrade_target_id()) + 0.2)
	assert_eq(barracks.definition.building_id, &"building.barracks_veteran")
	assert_eq(archery.definition.building_id, &"building.archery_range_veteran")
	assert_eq(stable.definition.building_id, &"building.stable_veteran")
	_assert_train(world, barracks, &"unit.militia", true, &"")
	_assert_train(world, barracks, &"unit.swordsman", true, &"")
	_assert_train(world, barracks, &"unit.pikeman", true, &"")
	_assert_train(world, barracks, &"unit.berserker", false, &"age_locked")
	_assert_train(world, barracks, &"unit.man_at_arms", false, &"cannot_train")
	_assert_train(world, barracks, &"unit.halberdier", false, &"cannot_train")
	_assert_train(world, archery, &"unit.archer", true, &"")
	_assert_train(world, archery, &"unit.crossbowman", true, &"")
	_assert_train(world, archery, &"unit.slinger", true, &"")
	_assert_train(world, archery, &"unit.skirmisher", true, &"")
	_assert_train(world, archery, &"unit.longbowman", false, &"cannot_train")
	_assert_train(world, archery, &"unit.marksman", false, &"cannot_train")
	_assert_train(world, stable, &"unit.scout", true, &"")
	_assert_train(world, stable, &"unit.war_hound", true, &"")
	_assert_train(world, stable, &"unit.cavalry", true, &"")
	_assert_train(world, stable, &"unit.horse_archer", true, &"")
	_assert_train(world, stable, &"unit.outrider", true, &"")
	_assert_train(world, stable, &"unit.lancer", false, &"age_locked")
	_assert_train(world, stable, &"unit.dragoon", false, &"cannot_train")
	for building: BuildingEntity in [barracks, archery, stable]:
		var options: Array[Dictionary] = world.get_upgrade_options(building.entity_id, PLAYER)
		assert_eq(options.size(), 1, "%s single elite option" % building.get_display_name())
		if not options.is_empty():
			assert_eq(StringName(options[0]["reason"]), &"age_locked", "%s elite upgrade age_locked in Feudal" % building.get_display_name())
		var before: Dictionary = world.get_player_resources(PLAYER)
		assert_eq(world.request_upgrade_building(PLAYER, building.entity_id), {"ok": false, "reason": &"age_locked"})
		assert_eq(world.get_player_resources(PLAYER), before, "Feudal elite upgrade spends nothing")
	# Castle: Elite tiers unlock; Castle units train, Dragoon stays Imperial-locked.
	_force_age_order(world, 3)
	assert_eq(world.get_current_age(PLAYER), &"age.castle")
	for building: BuildingEntity in [barracks, archery, stable]:
		assert_eq(world.request_upgrade_building(PLAYER, building.entity_id), {"ok": true, "reason": &"ok"}, "Castle elite upgrade starts")
		_simulate(world, world.get_upgrade_time(building.entity_id, building.get_upgrade_target_id()) + 0.2)
	assert_eq(barracks.definition.building_id, &"building.barracks_elite")
	assert_eq(archery.definition.building_id, &"building.archery_range_elite")
	assert_eq(stable.definition.building_id, &"building.stable_elite")
	for unit_id: StringName in [&"unit.militia", &"unit.spearman", &"unit.axeman", &"unit.swordsman", &"unit.pikeman", &"unit.berserker", &"unit.man_at_arms", &"unit.halberdier"]:
		_assert_train(world, barracks, unit_id, true, &"")
	for unit_id: StringName in [&"unit.archer", &"unit.slinger", &"unit.skirmisher", &"unit.crossbowman", &"unit.longbowman", &"unit.marksman"]:
		_assert_train(world, archery, unit_id, true, &"")
	for unit_id: StringName in [&"unit.scout", &"unit.war_hound", &"unit.cavalry", &"unit.horse_archer", &"unit.outrider", &"unit.lancer"]:
		_assert_train(world, stable, unit_id, true, &"")
	_assert_train(world, stable, &"unit.dragoon", false, &"age_locked")
	_force_age_order(world, 4)
	assert_eq(world.get_current_age(PLAYER), &"age.imperial")
	_assert_train(world, stable, &"unit.dragoon", true, &"")


func test_barracks_instances_upgrade_independently_and_preserve_identity() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_age_order(world, 4)
	_stock(world)
	var first: BuildingEntity = _spawn(world, &"building.barracks")
	var second: BuildingEntity = _spawn(world, &"building.barracks")
	if first == null or second == null:
		return
	var cap_before: int = int(world.get_population(PLAYER)["cap"])
	var first_id: int = first.entity_id
	var second_id: int = second.entity_id
	var first_pos: Vector3 = first.global_position
	var second_pos: Vector3 = second.global_position
	assert_true(first_id != second_id, "two distinct building entities")
	var upgrades: Array = []
	world.building_upgraded.connect(func(building: BuildingEntity, previous_id: StringName, new_id: StringName) -> void:
		upgrades.append([building.entity_id, previous_id, new_id]))
	var tier1_units: Array[StringName] = _ids([&"unit.militia", &"unit.spearman", &"unit.axeman"])
	var tier2_units: Array[StringName] = _ids([&"unit.militia", &"unit.spearman", &"unit.axeman", &"unit.swordsman", &"unit.pikeman", &"unit.berserker"])
	var tier3_units: Array[StringName] = _ids([&"unit.militia", &"unit.spearman", &"unit.axeman", &"unit.swordsman", &"unit.pikeman", &"unit.berserker", &"unit.man_at_arms", &"unit.halberdier"])
	assert_eq(first.definition.building_id, &"building.barracks")
	assert_eq(second.definition.building_id, &"building.barracks")
	for instance: BuildingEntity in [first, second]:
		assert_eq(instance.get_display_name(), "Barracks")
		assert_almost_eq(instance.get_max_health(), 520.0 * IMPERIAL_BUILDING_HEALTH, 0.001)
		assert_eq(world.get_units_for_building(instance.entity_id), tier1_units)
		assert_eq(world.get_upgrade_cost(instance.entity_id), {"wood": 70, "stone": 25, "gold": 0})
		assert_almost_eq(world.get_upgrade_time(instance.entity_id), 14.0, 0.001)
		_assert_banner_height(instance, 2.8)
	first.get_state().apply_damage(120.0)
	assert_true(first.get_health() < first.get_max_health(), "first barracks is damaged before upgrading")
	# Unconstructed sites cannot upgrade.
	var site: BuildingEntity = _spawn(world, &"building.barracks", false)
	if site != null:
		assert_eq(world.request_upgrade_building(PLAYER, site.entity_id), {"ok": false, "reason": &"not_constructed"})
		assert_eq(StringName(world.get_upgrade_options(site.entity_id, PLAYER)[0]["reason"]), &"not_constructed")
	# Invalid target / non-owner rejections leave resources and state untouched.
	var before_reject: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.request_upgrade_building(PLAYER, first_id, &"building.barracks_elite"), {"ok": false, "reason": &"invalid_option"})
	assert_eq(StringName(world.can_upgrade_building_to(PLAYER, first_id, &"building.barracks_elite")["reason"]), &"invalid_option")
	assert_eq(world.request_upgrade_building(ENEMY, first_id), {"ok": false, "reason": &"not_owner"})
	assert_eq(world.get_player_resources(PLAYER), before_reject, "rejected upgrades spend nothing")
	assert_false(first.is_upgrading() and second.is_upgrading(), "no upgrade started by rejected intents")
	# Upgrade only the first barracks to Veteran: exact cost, 14s, in place.
	var before_start: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.request_upgrade_building(PLAYER, first_id), {"ok": true, "reason": &"ok"})
	var after_start: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(int(before_start["wood"]) - int(after_start["wood"]), 70, "veteran wood cost spent")
	assert_eq(int(before_start["stone"]) - int(after_start["stone"]), 25, "veteran stone cost spent")
	assert_eq(int(before_start["gold"]) - int(after_start["gold"]), 0, "veteran gold cost spent")
	assert_true(first.is_upgrading(), "first barracks upgrading")
	assert_eq(first.get_upgrade_target_id(), &"building.barracks_veteran")
	assert_false(second.is_upgrading(), "second barracks untouched")
	assert_eq(world.request_upgrade_building(PLAYER, first_id), {"ok": false, "reason": &"already_upgrading"})
	assert_eq(world.get_player_resources(PLAYER), after_start, "duplicate upgrade spends nothing")
	_simulate(world, 7.0)
	assert_true(first.is_upgrading(), "upgrade still in progress at half time")
	assert_eq(first.definition.building_id, &"building.barracks", "tier swaps only on completion")
	assert_eq(first.get_display_name(), "Barracks")
	_assert_train(world, first, &"unit.swordsman", false, &"cannot_train")
	_simulate(world, 7.2)
	assert_false(first.is_upgrading(), "veteran upgrade completed")
	assert_true(world.get_building_by_id(first_id) == first, "upgrade keeps the same entity instance")
	assert_eq(first.entity_id, first_id, "entity id preserved")
	assert_almost_eq(first.global_position.x, first_pos.x, 0.001, "x position preserved")
	assert_almost_eq(first.global_position.z, first_pos.z, 0.001, "z position preserved")
	assert_eq(first.definition.building_id, &"building.barracks_veteran")
	assert_eq(first.get_display_name(), "Veteran Barracks")
	assert_almost_eq(first.get_max_health(), 700.0 * IMPERIAL_BUILDING_HEALTH, 0.001, "veteran resolves age HP multiplier")
	assert_almost_eq(first.get_health(), first.get_max_health(), 0.001, "completed upgrade restores full health")
	assert_almost_eq(first.get_vision_range(), 12.0, 0.001, "veteran vision")
	assert_eq(first.definition.trains, tier2_units, "veteran roster retains tier I and adds tier II")
	assert_eq(world.get_units_for_building(first_id), tier2_units)
	assert_eq(world.get_upgrade_cost(first_id), {"wood": 100, "stone": 55, "gold": 25}, "next elite cost")
	assert_almost_eq(world.get_upgrade_time(first_id), 20.0, 0.001, "next elite time")
	_assert_banner_height(first, 3.25)
	# Second barracks still Tier I after the first upgraded.
	assert_eq(second.definition.building_id, &"building.barracks", "second stays tier I")
	assert_eq(second.get_display_name(), "Barracks")
	assert_almost_eq(second.get_max_health(), 520.0 * IMPERIAL_BUILDING_HEALTH, 0.001)
	assert_eq(world.get_units_for_building(second_id), tier1_units)
	_assert_banner_height(second, 2.8)
	_assert_train(world, second, &"unit.swordsman", false, &"cannot_train")
	_assert_train(world, second, &"unit.militia", true, &"")
	_assert_train(world, first, &"unit.swordsman", true, &"")
	_assert_train(world, first, &"unit.man_at_arms", false, &"cannot_train")
	# Affordability check on second, then upgrade it separately to Veteran.
	_clear_resources(world)
	var poor: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.request_upgrade_building(PLAYER, second_id), {"ok": false, "reason": &"not_enough_resources"})
	assert_eq(StringName(world.get_upgrade_options(second_id, PLAYER)[0]["reason"]), &"not_enough_resources")
	assert_eq(world.get_player_resources(PLAYER), poor, "unaffordable upgrade spends nothing")
	_stock(world)
	assert_eq(world.request_upgrade_building(PLAYER, second_id), {"ok": true, "reason": &"ok"})
	_simulate(world, world.get_upgrade_time(second_id) + 0.2)
	assert_eq(second.definition.building_id, &"building.barracks_veteran", "second upgraded independently")
	assert_true(world.get_building_by_id(second_id) == second, "second entity id preserved")
	assert_almost_eq(second.global_position.x, second_pos.x, 0.001, "second x position preserved")
	assert_almost_eq(second.global_position.z, second_pos.z, 0.001, "second z position preserved")
	assert_eq(first.definition.building_id, &"building.barracks_veteran", "first unchanged by second upgrade")
	# Chain first Veteran -> Elite; second stays Veteran.
	var before_elite: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.request_upgrade_building(PLAYER, first_id), {"ok": true, "reason": &"ok"})
	var after_elite_start: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(int(before_elite["wood"]) - int(after_elite_start["wood"]), 100)
	assert_eq(int(before_elite["stone"]) - int(after_elite_start["stone"]), 55)
	assert_eq(int(before_elite["gold"]) - int(after_elite_start["gold"]), 25)
	_simulate(world, 19.8)
	assert_true(first.is_upgrading(), "elite upgrade still in progress before 20s")
	_simulate(world, 0.4)
	assert_false(first.is_upgrading(), "elite upgrade completed")
	assert_eq(first.entity_id, first_id, "elite upgrade preserves entity id")
	assert_eq(first.definition.building_id, &"building.barracks_elite")
	assert_eq(first.get_display_name(), "Elite Barracks")
	assert_almost_eq(first.get_max_health(), 880.0 * IMPERIAL_BUILDING_HEALTH, 0.001)
	assert_almost_eq(first.get_health(), first.get_max_health(), 0.001)
	assert_eq(first.definition.trains, tier3_units)
	assert_eq(world.get_units_for_building(first_id), tier3_units)
	_assert_banner_height(first, 3.7)
	assert_eq(second.definition.building_id, &"building.barracks_veteran", "second remains veteran")
	assert_eq(second.get_display_name(), "Veteran Barracks")
	_assert_banner_height(second, 3.25)
	_assert_train(world, first, &"unit.man_at_arms", true, &"")
	_assert_train(world, first, &"unit.halberdier", true, &"")
	_assert_train(world, second, &"unit.man_at_arms", false, &"cannot_train")
	_assert_train(world, second, &"unit.halberdier", false, &"cannot_train")
	assert_eq(int(world.get_population(PLAYER)["cap"]), cap_before, "tier upgrades keep population bonus unchanged")
	assert_eq(upgrades.size(), 3, "three upgrade completions recorded")
	assert_eq(upgrades[0], [first_id, &"building.barracks", &"building.barracks_veteran"] as Array)
	assert_eq(upgrades[1], [second_id, &"building.barracks", &"building.barracks_veteran"] as Array)
	assert_eq(upgrades[2], [first_id, &"building.barracks_veteran", &"building.barracks_elite"] as Array)
	# Elite is terminal: no options, no_upgrade rejection, zero cost/time.
	assert_true(world.get_upgrade_options(first_id, PLAYER).is_empty(), "elite terminal options empty")
	assert_eq(world.can_upgrade_building(PLAYER, first_id), {"ok": false, "reason": &"no_upgrade"})
	var terminal_resources: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.request_upgrade_building(PLAYER, first_id), {"ok": false, "reason": &"no_upgrade"})
	assert_eq(world.get_player_resources(PLAYER), terminal_resources, "terminal upgrade request spends nothing")
	assert_eq(world.get_upgrade_cost(first_id), {"wood": 0, "stone": 0, "gold": 0})
	assert_almost_eq(world.get_upgrade_time(first_id), 0.0, 0.001)


func test_archery_and_stable_instances_chain_independently() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_age_order(world, 4)
	for base_id: StringName in [&"building.archery_range", &"building.stable"]:
		var row: Dictionary = FAMILIES[base_id] as Dictionary
		var tier2_id: StringName = row["tier2"] as StringName
		var tier3_id: StringName = row["tier3"] as StringName
		var tier1_units: Array[StringName] = _ids(row["tier1_units"] as Array)
		var tier2_added: Array[StringName] = _ids(row["tier2_added"] as Array)
		var tier3_added: Array[StringName] = _ids(row["tier3_added"] as Array)
		var tier2_units: Array[StringName] = []
		tier2_units.append_array(tier1_units)
		tier2_units.append_array(tier2_added)
		var tier3_units: Array[StringName] = []
		tier3_units.append_array(tier2_units)
		tier3_units.append_array(tier3_added)
		var hp: Array = row["hp"] as Array
		var costs: Array = row["costs"] as Array
		var times: Array = row["times"] as Array
		var names: Array = row["names"] as Array
		_stock(world)
		var first: BuildingEntity = _spawn(world, base_id)
		var second: BuildingEntity = _spawn(world, base_id)
		if first == null or second == null:
			continue
		var first_id: int = first.entity_id
		var second_id: int = second.entity_id
		var first_pos: Vector3 = first.global_position
		assert_eq(first.get_display_name(), str(names[0]), "%s starts at tier I name" % String(base_id))
		assert_eq(world.get_units_for_building(first_id), tier1_units)
		assert_almost_eq(first.get_max_health(), float(hp[0]) * IMPERIAL_BUILDING_HEALTH, 0.001)
		_assert_banner_height(first, 2.8)
		for unit_id: StringName in tier2_added + tier3_added:
			_assert_train(world, first, unit_id, false, &"cannot_train")
			_assert_train(world, second, unit_id, false, &"cannot_train")
		# Tier I -> Tier II on the first instance, exact cost/time, in place.
		var before_t2: Dictionary = world.get_player_resources(PLAYER)
		assert_eq(world.request_upgrade_building(PLAYER, first_id, tier2_id), {"ok": true, "reason": &"ok"})
		var after_t2: Dictionary = world.get_player_resources(PLAYER)
		var cost_t2: Array = costs[1] as Array
		assert_eq(int(before_t2["wood"]) - int(after_t2["wood"]), int(cost_t2[0]), "%s T2 wood cost" % String(base_id))
		assert_eq(int(before_t2["stone"]) - int(after_t2["stone"]), int(cost_t2[1]), "%s T2 stone cost" % String(base_id))
		assert_eq(int(before_t2["gold"]) - int(after_t2["gold"]), int(cost_t2[2]), "%s T2 gold cost" % String(base_id))
		_simulate(world, float(times[1]) * 0.5)
		assert_true(first.is_upgrading(), "%s T2 mid-upgrade" % String(base_id))
		assert_eq(first.definition.building_id, base_id, "%s still tier I mid-upgrade" % String(base_id))
		assert_false(second.is_upgrading(), "%s second not upgrading" % String(base_id))
		_simulate(world, float(times[1]) * 0.5 + 0.2)
		assert_false(first.is_upgrading(), "%s T2 completed" % String(base_id))
		assert_eq(world.get_building_by_id(first_id) == first, true, "%s T2 keeps entity" % String(base_id))
		assert_eq(first.entity_id, first_id)
		assert_almost_eq(first.global_position.x, first_pos.x, 0.001)
		assert_almost_eq(first.global_position.z, first_pos.z, 0.001)
		assert_eq(first.definition.building_id, tier2_id)
		assert_eq(first.get_display_name(), str(names[1]))
		assert_almost_eq(first.get_max_health(), float(hp[1]) * IMPERIAL_BUILDING_HEALTH, 0.001)
		assert_almost_eq(first.get_health(), first.get_max_health(), 0.001)
		assert_almost_eq(first.get_vision_range(), 12.0, 0.001)
		assert_eq(world.get_units_for_building(first_id), tier2_units)
		_assert_banner_height(first, 3.25)
		assert_eq(second.definition.building_id, base_id, "%s second stays tier I" % String(base_id))
		assert_eq(world.get_units_for_building(second_id), tier1_units)
		_assert_banner_height(second, 2.8)
		for unit_id: StringName in tier2_added:
			_assert_train(world, first, unit_id, true, &"")
			_assert_train(world, second, unit_id, false, &"cannot_train")
		for unit_id: StringName in tier3_added:
			_assert_train(world, first, unit_id, false, &"cannot_train")
		# Tier II -> Tier III on the first instance; second remains Tier II.
		var before_t3: Dictionary = world.get_player_resources(PLAYER)
		assert_eq(world.request_upgrade_building(PLAYER, first_id, tier3_id), {"ok": true, "reason": &"ok"})
		var after_t3: Dictionary = world.get_player_resources(PLAYER)
		var cost_t3: Array = costs[2] as Array
		assert_eq(int(before_t3["wood"]) - int(after_t3["wood"]), int(cost_t3[0]), "%s T3 wood cost" % String(base_id))
		assert_eq(int(before_t3["stone"]) - int(after_t3["stone"]), int(cost_t3[1]), "%s T3 stone cost" % String(base_id))
		assert_eq(int(before_t3["gold"]) - int(after_t3["gold"]), int(cost_t3[2]), "%s T3 gold cost" % String(base_id))
		_simulate(world, float(times[2]) + 0.2)
		assert_false(first.is_upgrading(), "%s T3 completed" % String(base_id))
		assert_eq(first.entity_id, first_id)
		assert_eq(first.definition.building_id, tier3_id)
		assert_eq(first.get_display_name(), str(names[2]))
		assert_almost_eq(first.get_max_health(), float(hp[2]) * IMPERIAL_BUILDING_HEALTH, 0.001)
		assert_almost_eq(first.get_health(), first.get_max_health(), 0.001)
		assert_almost_eq(first.get_vision_range(), 14.0, 0.001)
		assert_eq(world.get_units_for_building(first_id), tier3_units)
		_assert_banner_height(first, 3.7)
		assert_true(world.get_upgrade_options(first_id, PLAYER).is_empty(), "%s elite terminal" % String(base_id))
		assert_eq(second.definition.building_id, base_id, "%s second still tier I after first elite" % String(base_id))
		assert_eq(world.request_upgrade_building(ENEMY, second_id), {"ok": false, "reason": &"not_owner"})
		# Upgrade the second instance separately to Tier II only.
		assert_eq(world.request_upgrade_building(PLAYER, second_id, tier2_id), {"ok": true, "reason": &"ok"})
		_simulate(world, float(times[1]) + 0.2)
		assert_eq(second.entity_id, second_id, "%s second id preserved" % String(base_id))
		assert_eq(second.definition.building_id, tier2_id, "%s second upgraded separately" % String(base_id))
		assert_eq(world.get_units_for_building(second_id), tier2_units)
		assert_eq(first.definition.building_id, tier3_id, "%s first unaffected by second upgrade" % String(base_id))
		for unit_id: StringName in tier3_added:
			_assert_train(world, first, unit_id, true, &"")
			_assert_train(world, second, unit_id, false, &"cannot_train")
		assert_eq(StringName(world.get_upgrade_options(second_id, PLAYER)[0]["target_id"]), tier3_id, "%s second can continue to elite" % String(base_id))


func test_world_family_aware_requirements_research_and_age_advance() -> void:
	var world: SkirmishWorld = await _create_world()
	var families: Array = [
		[&"building.barracks", &"building.barracks_veteran", &"building.barracks_elite"],
		[&"building.archery_range", &"building.archery_range_veteran", &"building.archery_range_elite"],
		[&"building.stable", &"building.stable_veteran", &"building.stable_elite"],
	]
	for raw_family: Variant in families:
		var family: Array = raw_family as Array
		var base_id: StringName = family[0] as StringName
		var base_techs: Array[StringName] = world.get_technologies_for_building(base_id)
		assert_false(base_techs.is_empty(), "%s hosts technologies" % String(base_id))
		for raw_member: Variant in family:
			var member_id: StringName = raw_member as StringName
			assert_eq(world.get_technologies_for_building(member_id), base_techs, "%s lists family technologies" % String(member_id))
	assert_true(world.get_technologies_for_building(&"building.barracks_elite").has(&"tech.conscription"), "Elite Barracks lists Conscription")
	assert_true(world.get_technologies_for_building(&"building.archery_range_elite").has(&"tech.fletching"), "Elite Archery Range lists Fletching")
	assert_true(world.get_technologies_for_building(&"building.stable_elite").has(&"tech.husbandry"), "Elite Stable lists Husbandry")
	assert_false(world.get_technologies_for_building(&"building.barracks_elite").has(&"tech.fletching"), "cross-family tech never leaks")
	assert_false(world.get_technologies_for_building(&"building.archery_range_elite").has(&"tech.conscription"), "cross-family tech never leaks")
	assert_false(world.get_technologies_for_building(&"building.stable_elite").has(&"tech.fletching"), "cross-family tech never leaks")
	assert_false(world.get_technologies_for_building(&"building.barracks_elite").has(&"tech.husbandry"), "cross-family tech never leaks")
	# Direct TechnologyService family path (Fletching/Husbandry have no tech prereqs).
	var tech_service: TechnologyService = world.get_technology_service()
	for tiered_id: StringName in [&"building.archery_range_veteran", &"building.archery_range_elite"]:
		assert_eq(tech_service.can_start_research(PLAYER, &"tech.fletching", [tiered_id]), {"ok": true, "reason": &"ok"}, "%s hosts Fletching" % String(tiered_id))
	for tiered_id: StringName in [&"building.stable_veteran", &"building.stable_elite"]:
		assert_eq(tech_service.can_start_research(PLAYER, &"tech.husbandry", [tiered_id]), {"ok": true, "reason": &"ok"}, "%s hosts Husbandry" % String(tiered_id))
	for wrong_family_id: StringName in [&"building.barracks_elite", &"building.stable_elite"]:
		assert_eq(tech_service.can_start_research(PLAYER, &"tech.fletching", [wrong_family_id]), {"ok": false, "reason": &"missing_building"}, "%s cannot host Fletching" % String(wrong_family_id))
	for wrong_family_id: StringName in [&"building.barracks_elite", &"building.archery_range_elite"]:
		assert_eq(tech_service.can_start_research(PLAYER, &"tech.husbandry", [wrong_family_id]), {"ok": false, "reason": &"missing_building"}, "%s cannot host Husbandry" % String(wrong_family_id))
	# Feudal setup: direct AgeService Castle check accepts tier-family ids only.
	_force_age_order(world, 2)
	assert_eq(world.get_current_age(PLAYER), &"age.feudal")
	var age_service: AgeService = world.get_age_service()
	assert_eq(age_service.can_start_advance(PLAYER, [&"building.barracks_veteran", &"building.blacksmith"]), {"ok": true, "reason": &"ok"}, "Veteran Barracks satisfies Castle age requirement")
	assert_eq(age_service.can_start_advance(PLAYER, [&"building.barracks_elite", &"building.blacksmith"]), {"ok": true, "reason": &"ok"}, "Elite Barracks satisfies Castle age requirement")
	assert_eq(age_service.can_start_advance(PLAYER, [&"building.archery_range_elite", &"building.blacksmith"]), {"ok": false, "reason": &"missing_building"}, "Archery Range family never satisfies Barracks requirement")
	assert_eq(age_service.can_start_advance(PLAYER, [&"building.stable_elite", &"building.blacksmith"]), {"ok": false, "reason": &"missing_building"}, "Stable family never satisfies Barracks requirement")
	# World Castle advance with only an upgraded Barracks (no base Barracks entity).
	_stock(world)
	var barracks: BuildingEntity = _spawn(world, &"building.barracks")
	var blacksmith: BuildingEntity = _spawn(world, &"building.blacksmith")
	assert_not_null(barracks, "barracks spawned")
	assert_not_null(blacksmith, "blacksmith spawned")
	if barracks == null or blacksmith == null:
		return
	assert_eq(world.request_upgrade_building(PLAYER, barracks.entity_id), {"ok": true, "reason": &"ok"})
	_simulate(world, world.get_upgrade_time(barracks.entity_id, &"building.barracks_veteran") + 0.2)
	assert_eq(barracks.definition.building_id, &"building.barracks_veteran")
	assert_eq(world.can_advance_age(PLAYER), {"ok": true, "reason": &"ok"}, "Veteran Barracks satisfies world Castle requirement")
	var castle_age: AgeDefinition = world.get_next_age_definition(PLAYER)
	assert_eq(world.request_advance_age(PLAYER), {"ok": true, "reason": &"ok"})
	_simulate(world, castle_age.advance_time_seconds + 0.2)
	assert_eq(world.get_current_age(PLAYER), &"age.castle")
	_stock(world)
	assert_eq(world.request_upgrade_building(PLAYER, barracks.entity_id), {"ok": true, "reason": &"ok"})
	_simulate(world, world.get_upgrade_time(barracks.entity_id, &"building.barracks_elite") + 0.2)
	assert_eq(barracks.definition.building_id, &"building.barracks_elite")
	var workshop: BuildingEntity = _spawn(world, &"building.workshop")
	assert_not_null(workshop, "workshop spawned")
	assert_eq(world.can_advance_age(PLAYER), {"ok": true, "reason": &"ok"}, "Elite Barracks satisfies world Imperial requirement")
	assert_true(world.get_missing_prerequisites(PLAYER, &"building.archery_range").is_empty(), "Elite Barracks satisfies Archery Range prerequisite")
	# Research Barracks-hosted Conscription from Elite Barracks with no base Barracks.
	_stock(world)
	assert_eq(world.request_research(PLAYER, &"tech.bronze_weapons"), {"ok": true, "reason": &"ok"})
	_simulate(world, world.get_technology_definition(&"tech.bronze_weapons").research_time_seconds + 0.2)
	assert_true(world.get_researched_technologies(PLAYER).has(&"tech.bronze_weapons"))
	assert_eq(world.can_research(PLAYER, &"tech.conscription"), {"ok": true, "reason": &"ok"}, "Elite Barracks hosts Conscription")
	assert_eq(world.request_research(PLAYER, &"tech.conscription"), {"ok": true, "reason": &"ok"})
	_simulate(world, world.get_technology_definition(&"tech.conscription").research_time_seconds + 0.2)
	assert_true(world.get_researched_technologies(PLAYER).has(&"tech.conscription"))
	# Archery Range and Stable families likewise host their base research.
	for spec: Array in [
		[&"building.archery_range", &"tech.fletching"],
		[&"building.stable", &"tech.husbandry"],
	]:
		var base_id: StringName = spec[0] as StringName
		var tech_id: StringName = spec[1] as StringName
		_stock(world)
		var base_building: BuildingEntity = _spawn(world, base_id)
		assert_not_null(base_building, "%s spawned" % String(base_id))
		if base_building == null:
			continue
		for tier_target: StringName in [
			SkirmishContentRegistry.get_building_definition(base_id).upgrades_to,
			SkirmishContentRegistry.get_building_definition(SkirmishContentRegistry.get_building_definition(base_id).upgrades_to).upgrades_to,
		]:
			_stock(world)
			assert_eq(world.request_upgrade_building(PLAYER, base_building.entity_id, tier_target), {"ok": true, "reason": &"ok"}, "%s upgrade %s" % [String(base_id), String(tier_target)])
			_simulate(world, world.get_upgrade_time(base_building.entity_id, tier_target) + 0.2)
		assert_true(String(base_building.definition.building_id).ends_with("_elite"), "%s reached Elite tier" % String(base_id))
		_stock(world)
		assert_eq(world.can_research(PLAYER, tech_id), {"ok": true, "reason": &"ok"}, "%s hosts %s" % [String(base_building.definition.building_id), String(tech_id)])
		assert_eq(world.request_research(PLAYER, tech_id), {"ok": true, "reason": &"ok"})
		_simulate(world, world.get_technology_definition(tech_id).research_time_seconds + 0.2)
		assert_true(world.get_researched_technologies(PLAYER).has(tech_id), "%s researched from Elite tier" % String(tech_id))


func _run_ai_until(world: SkirmishWorld, max_iterations: int, done: Callable) -> void:
	var iterations: int = 0
	while iterations < max_iterations and not world.is_match_over():
		iterations += 1
		world.advance(0.5)
		if iterations % 20 == 0:
			_stock(world, ENEMY)
		if bool(done.call()):
			return


func _enemy_tier_for(world: SkirmishWorld, entity_id: int) -> int:
	var building: BuildingEntity = world.get_building_by_id(entity_id)
	if building == null or building.definition == null:
		return 0
	return building.definition.tier_level


func test_ai_upgrades_production_buildings_and_trains_strong_units() -> void:
	var world: SkirmishWorld = await _create_world()
	_stock(world, PLAYER)
	for building: BuildingEntity in world.get_buildings(PLAYER):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			building.get_state().upgrade_max_health(10000000.0)
	_force_age_order(world, 2, ENEMY)
	assert_eq(world.get_current_age(ENEMY), &"age.feudal")
	_clear_resources(world, ENEMY)
	_stock(world, ENEMY)
	var barracks: BuildingEntity = _spawn(world, &"building.barracks", true, ENEMY)
	var archery: BuildingEntity = _spawn(world, &"building.archery_range", true, ENEMY)
	var stable: BuildingEntity = _spawn(world, &"building.stable", true, ENEMY)
	if barracks == null or archery == null or stable == null:
		return
	var tracked_ids: Array[int] = [barracks.entity_id, archery.entity_id, stable.entity_id]
	var trained_units: Array[StringName] = []
	world.unit_trained.connect(func(unit: SkirmishUnitEntity) -> void:
		if unit.owner_player_id == ENEMY and unit.definition != null:
			if not trained_units.has(unit.definition.unit_id):
				trained_units.append(unit.definition.unit_id))
	world.set_ai_enabled(true)
	# Feudal: every base production building climbs to Veteran and trains its
	# newly unlocked Feudal units (Swordsman, Crossbowman, Horse Archer/Outrider).
	_run_ai_until(world, 400, func() -> bool:
		if not (trained_units.has(&"unit.swordsman") and trained_units.has(&"unit.crossbowman") and (trained_units.has(&"unit.horse_archer") or trained_units.has(&"unit.outrider"))):
			return false
		for entity_id: int in tracked_ids:
			if _enemy_tier_for(world, entity_id) < 2:
				return false
		return true)
	for entity_id: int in tracked_ids:
		assert_eq(_enemy_tier_for(world, entity_id), 2, "AI reached Veteran tier in Feudal")
	assert_true(trained_units.has(&"unit.swordsman"), "AI trained Swordsman after Veteran Barracks, got %s" % str(trained_units))
	assert_true(trained_units.has(&"unit.crossbowman"), "AI trained Crossbowman after Veteran Archery Range, got %s" % str(trained_units))
	assert_true(trained_units.has(&"unit.horse_archer") or trained_units.has(&"unit.outrider"), "AI trained Veteran Stable unit, got %s" % str(trained_units))
	# Castle: Barracks/Archery Range climb to Elite and train Man-at-Arms and
	# Longbowman; Veteran Stable already unlocks Lancer at Castle.
	world.set_ai_enabled(false)
	_force_age_order(world, 3, ENEMY)
	_clear_resources(world, ENEMY)
	_stock(world, ENEMY)
	world.set_ai_enabled(true)
	_run_ai_until(world, 500, func() -> bool:
		return (
			trained_units.has(&"unit.man_at_arms")
			and trained_units.has(&"unit.longbowman")
			and trained_units.has(&"unit.lancer")
			and _enemy_tier_for(world, tracked_ids[0]) == 3
			and _enemy_tier_for(world, tracked_ids[1]) == 3
		))
	assert_eq(_enemy_tier_for(world, tracked_ids[0]), 3, "Elite Barracks reached in Castle")
	assert_eq(_enemy_tier_for(world, tracked_ids[1]), 3, "Elite Archery Range reached in Castle")
	assert_true(trained_units.has(&"unit.man_at_arms"), "AI trained Man-at-Arms, got %s" % str(trained_units))
	assert_true(trained_units.has(&"unit.longbowman"), "AI trained Longbowman, got %s" % str(trained_units))
	assert_true(trained_units.has(&"unit.lancer"), "AI trained Lancer, got %s" % str(trained_units))
	# Imperial: Elite Stable unlocks Dragoon, so the AI upgrades the Stable and
	# trains Dragoon.
	world.set_ai_enabled(false)
	_force_age_order(world, 4, ENEMY)
	_clear_resources(world, ENEMY)
	_stock(world, ENEMY)
	world.set_ai_enabled(true)
	_run_ai_until(world, 500, func() -> bool:
		return (
			trained_units.has(&"unit.dragoon")
			and _enemy_tier_for(world, tracked_ids[2]) == 3
		))
	assert_false(world.is_match_over(), "bounded AI tier test stays live")
	for entity_id: int in tracked_ids:
		assert_eq(_enemy_tier_for(world, entity_id), 3, "AI upgraded every tiered production building to Elite")
	assert_true(trained_units.has(&"unit.dragoon"), "AI trained Dragoon after Elite Stable, got %s" % str(trained_units))
	# Family-aware AI helpers accept upgraded tiers and never double-count/replan them.
	var ai_controller: SkirmishAiController = world.get_ai_controller(ENEMY)
	assert_not_null(ai_controller, "AI controller exists")
	if ai_controller != null:
		assert_true(ai_controller._has_building_or_site(&"building.barracks"), "Elite Barracks satisfies AI building/age check")
		assert_true(ai_controller._has_building_or_site(&"building.archery_range"), "Elite Archery Range satisfies AI building/age check")
		assert_true(ai_controller._has_building_or_site(&"building.stable"), "Elite Stable satisfies AI building/age check")
		assert_eq(ai_controller._count_own_buildings(&"building.barracks"), 1, "Elite Barracks counts as the single planned Barracks")
		assert_eq(ai_controller._count_own_buildings(&"building.archery_range"), 1, "Elite Archery Range counts as the single planned Archery Range")
		assert_eq(ai_controller._count_own_buildings(&"building.stable"), 1, "Elite Stable counts as the single planned Stable")
		assert_true(ai_controller._has_constructed_military_production(), "Elite production buildings count as military production")
