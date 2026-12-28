extends "res://tests/framework/test_case.gd"
## Multi-option building upgrades: authored data (walls convert to gates or
## towers, gates terminal, tower chains intact) and the SkirmishWorld contract
## (get_upgrade_options / can_upgrade_building_to / request_upgrade_building)
## including validation reasons, costs/times, legacy primary getters and
## in-place transformation.

const PLAYER: int = 1
const ENEMY: int = 2
const STEP: float = 0.1


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "UpgradeOptionsWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(false)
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


func _force_imperial(world: SkirmishWorld) -> void:
	_stock(world)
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
		if not bool(age_service.start_advance(PLAYER, completed).get("ok", false)):
			return
		_simulate(world, next_age.advance_time_seconds + 0.2)
	_stock(world)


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


func _ids(entries: Array[Dictionary]) -> Array[StringName]:
	var result: Array[StringName] = []
	for entry: Dictionary in entries:
		result.append(StringName(entry.get("target_id", &"")))
	return result


func test_authored_upgrade_graph_offers_gate_and_tower_options() -> void:
	var expected: Dictionary = {
		&"building.wooden_wall": [&"building.wooden_gate"],
		&"building.stone_wall": [&"building.stone_gate", &"building.watchtower"],
		&"building.reinforced_wall": [&"building.reinforced_gate", &"building.guard_tower"],
		&"building.great_wall": [&"building.great_gate", &"building.grand_bastion"],
		&"building.wooden_gate": [] as Array[StringName],
		&"building.stone_gate": [] as Array[StringName],
		&"building.reinforced_gate": [] as Array[StringName],
		&"building.great_gate": [] as Array[StringName],
		&"building.watchtower": [&"building.guard_tower"],
		&"building.guard_tower": [&"building.ballista_tower"],
		&"building.ballista_tower": [&"building.grand_bastion"],
		&"building.grand_bastion": [] as Array[StringName],
	}
	for building_id: StringName in expected.keys():
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
		assert_not_null(definition, "%s loads" % String(building_id))
		if definition == null:
			continue
		var wanted: Array[StringName] = []
		wanted.assign(expected[building_id])
		assert_eq(definition.get_upgrade_target_ids(), wanted, "%s upgrade options" % String(building_id))
		if String(building_id).ends_with("_gate"):
			assert_true(definition.is_gate)
			assert_false(definition.buildable, "%s only comes from wall conversion" % String(building_id))
			assert_true(definition.blocks_movement)
		for target_id: StringName in wanted:
			assert_not_null(SkirmishContentRegistry.get_building_definition(target_id), "%s target exists" % String(target_id))
		assert_eq(definition.validate().size(), 0, "%s definition validates: %s" % [String(building_id), str(definition.validate())])
	# Primary legacy upgrades_to still points at the gate for every wall.
	assert_eq(SkirmishContentRegistry.get_building_definition(&"building.stone_wall").upgrades_to, &"building.stone_gate")
	assert_eq(SkirmishContentRegistry.get_building_definition(&"building.reinforced_wall").upgrades_to, &"building.reinforced_gate")
	assert_eq(SkirmishContentRegistry.get_building_definition(&"building.great_wall").upgrades_to, &"building.great_gate")
	var upgrade_errors: PackedStringArray = SkirmishContentRegistry.get_building_upgrade_errors(
		SkirmishContentRegistry.get_building_definitions()
	)
	assert_eq(upgrade_errors.size(), 0, "registry upgrade graph has no errors: %s" % str(upgrade_errors))
	var tree_errors: PackedStringArray = SkirmishContentRegistry.validate_building_tree()
	assert_eq(tree_errors.size(), 0, "building tree validation passes: %s" % str(tree_errors))


func test_world_options_contract_and_target_choice() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_imperial(world)
	var spot: Vector3 = _find_open_spot(world, &"building.stone_wall")
	assert_true(spot.is_finite())
	if not spot.is_finite():
		return
	var wall: BuildingEntity = world._spawn_building(PLAYER, &"building.stone_wall", spot, true, PI * 0.25)
	assert_not_null(wall)
	if wall == null:
		return
	var wall_id: int = wall.entity_id
	var options: Array[Dictionary] = world.get_upgrade_options(wall_id, PLAYER)
	assert_eq(options.size(), 2, "stone wall lists gate and tower conversions")
	assert_eq(_ids(options), [&"building.stone_gate", &"building.watchtower"] as Array[StringName], "option order: gate primary then tower")
	for entry: Dictionary in options:
		var target_id: StringName = entry.get("target_id", &"") as StringName
		var target_def: BuildingDefinition = world.get_building_definition(target_id)
		assert_not_null(target_def)
		if target_def == null:
			continue
		assert_eq(StringName(entry.get("option_id", &"")), target_id, "option_id is stable")
		assert_eq(String(entry.get("name", "")), target_def.display_name)
		assert_eq(String(entry.get("display_name", "")), target_def.display_name)
		assert_eq(entry.get("cost", {}) as Dictionary, target_def.get_cost(), "cost matches target definition")
		assert_almost_eq(float(entry.get("time", -1.0)), target_def.build_time_seconds, 0.001, "time matches target")
		assert_almost_eq(float(entry.get("time_seconds", -1.0)), target_def.build_time_seconds, 0.001)
		assert_true(bool(entry.get("available", false)), "option available with resources")
		assert_eq(StringName(entry.get("reason", &"x")), &"", "available option has empty reason")
		assert_eq(String(entry.get("reason_text", "x")), "")
	# player_id = 0 falls back to the building owner.
	assert_eq(_ids(world.get_upgrade_options(wall_id)), [&"building.stone_gate", &"building.watchtower"] as Array[StringName])
	# Enemy viewer gets not_owner options.
	var enemy_options: Array[Dictionary] = world.get_upgrade_options(wall_id, ENEMY)
	assert_eq(enemy_options.size(), 2)
	for entry: Dictionary in enemy_options:
		assert_false(bool(entry.get("available", true)))
		assert_eq(StringName(entry.get("reason", &"")), &"not_owner")
		assert_false(String(entry.get("reason_text", "")).is_empty(), "disabled option carries reason_text")
	# Legacy getters expose the primary (gate) option.
	assert_eq(world.get_upgrade_target_definition(wall_id).building_id, &"building.stone_gate")
	assert_eq(world.get_upgrade_target_definition(wall_id, &"building.watchtower").building_id, &"building.watchtower")
	assert_null(world.get_upgrade_target_definition(wall_id, &"building.barracks"))
	assert_eq(world.get_upgrade_cost(wall_id), {"wood": 30, "stone": 20, "gold": 0})
	assert_eq(world.get_upgrade_cost(wall_id, &"building.watchtower"), {"wood": 25, "stone": 100, "gold": 0})
	assert_almost_eq(world.get_upgrade_time(wall_id), 8.0, 0.001)
	assert_almost_eq(world.get_upgrade_time(wall_id, &"building.watchtower"), 18.0, 0.001)
	assert_true(bool(world.can_upgrade_building(PLAYER, wall_id).get("ok", false)), "legacy primary validation ok")
	# Invalid option target is rejected without spending or starting.
	var invalid: Dictionary = world.can_upgrade_building_to(PLAYER, wall_id, &"building.barracks")
	assert_false(bool(invalid.get("ok", true)))
	assert_eq(StringName(invalid.get("reason", &"")), &"invalid_option")
	var before: Dictionary = world.get_player_resources(PLAYER)
	var bad_request: Dictionary = world.request_upgrade_building(PLAYER, wall_id, &"building.barracks")
	assert_eq(bad_request, {"ok": false, "reason": &"invalid_option"})
	assert_eq(world.get_player_resources(PLAYER), before, "invalid option spends nothing")
	assert_false(wall.is_upgrading())
	# Explicit tower conversion spends the tower cost and completes into it.
	var tower_def: BuildingDefinition = world.get_building_definition(&"building.watchtower")
	assert_not_null(tower_def)
	if tower_def == null:
		return
	var tower_request: Dictionary = world.request_upgrade_building(PLAYER, wall_id, &"building.watchtower")
	assert_eq(tower_request, {"ok": true, "reason": &"ok"})
	assert_eq(wall.get_upgrade_target_id(), &"building.watchtower", "in-place upgrade targets the chosen option")
	var after: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(int(after["wood"]), int(before["wood"]) - tower_def.wood_cost, "chosen option wood cost spent")
	assert_eq(int(after["stone"]), int(before["stone"]) - tower_def.stone_cost, "chosen option stone cost spent")
	assert_eq(int(after["gold"]), int(before["gold"]) - tower_def.gold_cost, "chosen option gold cost spent")
	for entry: Dictionary in world.get_upgrade_options(wall_id, PLAYER):
		assert_false(bool(entry.get("available", true)))
		assert_eq(StringName(entry.get("reason", &"")), &"already_upgrading")
	var again: Dictionary = world.request_upgrade_building(PLAYER, wall_id, &"building.watchtower")
	assert_eq(again, {"ok": false, "reason": &"already_upgrading"})
	assert_eq(world.get_player_resources(PLAYER), after, "duplicate request spends nothing")
	_simulate(world, tower_def.build_time_seconds - 0.2)
	assert_true(wall.is_upgrading(), "conversion respects target build time")
	_simulate(world, 0.4)
	assert_false(wall.is_upgrading())
	assert_eq(wall.definition.building_id, &"building.watchtower", "wall converted into a functioning watchtower")
	assert_almost_eq(wall.get_yaw(), PI * 0.25, 0.001, "yaw preserved through conversion")
	assert_almost_eq(wall.global_position.x, spot.x, 0.001, "position preserved through conversion")
	assert_almost_eq(wall.get_health(), wall.get_max_health(), 0.001, "converted building heals to full")
	var next_options: Array[Dictionary] = world.get_upgrade_options(wall_id, PLAYER)
	assert_eq(_ids(next_options), [&"building.guard_tower"] as Array[StringName], "tower continues its own upgrade chain")
	assert_true(bool(next_options[0].get("available", false)))
	assert_eq(world.get_upgrade_target_definition(wall_id).building_id, &"building.guard_tower")
	# Default (empty target) picks the primary gate conversion.
	var spot2: Vector3 = _find_open_spot(world, &"building.stone_wall")
	assert_true(spot2.is_finite())
	if not spot2.is_finite():
		return
	var wall2: BuildingEntity = world._spawn_building(PLAYER, &"building.stone_wall", spot2, true, 0.0)
	assert_not_null(wall2)
	if wall2 == null:
		return
	var primary: Dictionary = world.request_upgrade_building(PLAYER, wall2.entity_id)
	assert_eq(primary, {"ok": true, "reason": &"ok"})
	_simulate(world, world.get_upgrade_time(wall2.entity_id, &"building.stone_gate") + 0.2)
	assert_eq(wall2.definition.building_id, &"building.stone_gate", "default upgrade converts to the primary gate option")
	assert_eq(world.get_gate_state(wall2.entity_id), &"closed", "converted gate initializes closed")
	assert_true(world.get_upgrade_options(wall2.entity_id, PLAYER).is_empty(), "gates are terminal")
	assert_eq(StringName(world.can_upgrade_building(PLAYER, wall2.entity_id).get("reason", &"")), &"no_upgrade")
	assert_null(world.get_upgrade_target_definition(wall2.entity_id))
	assert_eq(world.get_upgrade_cost(wall2.entity_id), {"wood": 0, "stone": 0, "gold": 0})
	assert_almost_eq(world.get_upgrade_time(wall2.entity_id), 0.0, 0.001)


func test_upgrade_rejection_reasons_cover_age_cost_construction_and_owner() -> void:
	# Age lock: a fresh Outpost player owns a wooden wall; the Wooden Gate is Feudal.
	var fresh: SkirmishWorld = await _create_world()
	_stock(fresh)
	var spot: Vector3 = _find_open_spot(fresh, &"building.wooden_wall")
	assert_true(spot.is_finite())
	if not spot.is_finite():
		return
	var locked_wall: BuildingEntity = fresh._spawn_building(PLAYER, &"building.wooden_wall", spot, true)
	assert_not_null(locked_wall)
	if locked_wall == null:
		return
	var locked_options: Array[Dictionary] = fresh.get_upgrade_options(locked_wall.entity_id, PLAYER)
	assert_eq(locked_options.size(), 1)
	assert_false(bool(locked_options[0].get("available", true)))
	assert_eq(StringName(locked_options[0].get("reason", &"")), &"age_locked")
	assert_false(String(locked_options[0].get("reason_text", "")).is_empty())
	var before_locked: Dictionary = fresh.get_player_resources(PLAYER)
	assert_eq(fresh.request_upgrade_building(PLAYER, locked_wall.entity_id), {"ok": false, "reason": &"age_locked"})
	assert_eq(fresh.get_player_resources(PLAYER), before_locked, "age-locked request spends nothing")

	var world: SkirmishWorld = await _create_world()
	_force_imperial(world)
	# Not owner.
	var owner_spot: Vector3 = _find_open_spot(world, &"building.stone_wall")
	var wall: BuildingEntity = world._spawn_building(PLAYER, &"building.stone_wall", owner_spot, true)
	assert_not_null(wall)
	if wall == null:
		return
	assert_eq(StringName(world.can_upgrade_building_to(ENEMY, wall.entity_id).get("reason", &"")), &"not_owner")
	assert_eq(world.request_upgrade_building(ENEMY, wall.entity_id), {"ok": false, "reason": &"not_owner"})
	# Not enough resources.
	_clear_resources(world)
	var poor_options: Array[Dictionary] = world.get_upgrade_options(wall.entity_id, PLAYER)
	assert_eq(poor_options.size(), 2)
	for entry: Dictionary in poor_options:
		assert_false(bool(entry.get("available", true)))
		assert_eq(StringName(entry.get("reason", &"")), &"not_enough_resources")
	var before_poor: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.request_upgrade_building(PLAYER, wall.entity_id), {"ok": false, "reason": &"not_enough_resources"})
	assert_eq(world.get_player_resources(PLAYER), before_poor)
	# Not constructed.
	_stock(world)
	var site_spot: Vector3 = _find_open_spot(world, &"building.stone_wall")
	var site: BuildingEntity = world._spawn_building(PLAYER, &"building.stone_wall", site_spot, false)
	assert_not_null(site)
	if site == null:
		return
	var site_options: Array[Dictionary] = world.get_upgrade_options(site.entity_id, PLAYER)
	assert_eq(site_options.size(), 2)
	for entry: Dictionary in site_options:
		assert_false(bool(entry.get("available", true)))
		assert_eq(StringName(entry.get("reason", &"")), &"not_constructed")
	assert_eq(world.request_upgrade_building(PLAYER, site.entity_id), {"ok": false, "reason": &"not_constructed"})
	# Reinforced and Great walls expose their full option pairs once unlocked.
	var reinforced: BuildingEntity = world._spawn_building(PLAYER, &"building.reinforced_wall", _find_open_spot(world, &"building.reinforced_wall"), true)
	var great: BuildingEntity = world._spawn_building(PLAYER, &"building.great_wall", _find_open_spot(world, &"building.great_wall"), true)
	assert_not_null(reinforced)
	assert_not_null(great)
	if reinforced != null:
		assert_eq(_ids(world.get_upgrade_options(reinforced.entity_id, PLAYER)), [&"building.reinforced_gate", &"building.guard_tower"] as Array[StringName])
	if great != null:
		assert_eq(_ids(world.get_upgrade_options(great.entity_id, PLAYER)), [&"building.great_gate", &"building.grand_bastion"] as Array[StringName])
