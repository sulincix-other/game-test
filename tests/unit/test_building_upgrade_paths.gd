extends "res://tests/framework/test_case.gd"
## Upgrade-only content rules: workers build only base-tier structures; Command
## Post (from any Barracks tier), Siege Foundry (from Workshop), Forgehold
## (Ironvale Blacksmith only), Grand Armory (any Blacksmith) and Reinforced/Great Walls are reached by
## in-place upgrades that keep lineage (prerequisites, age requirements and
## research hosting), validate the larger footprint and push units out.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
## Base-tier structures that are also offered as a conversion target.
const BUILDABLE_UPGRADE_TARGETS: Array[StringName] = [&"building.watchtower"]
const UPGRADE_ONLY_IDS: Array[StringName] = [
	&"building.command_post", &"building.siege_foundry", &"building.forgehold", &"building.grand_armory",
	&"building.reinforced_wall", &"building.great_wall", &"building.stone_gate",
	&"building.reinforced_gate", &"building.great_gate", &"building.guard_tower",
	&"building.ballista_tower", &"building.grand_bastion", &"building.grand_castle",
	&"building.mill", &"building.bazaar", &"building.shipyard",
	&"building.barracks_veteran", &"building.barracks_elite",
]


func _make_world(age_id: String) -> SkirmishWorld:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	if scene == null:
		fail("map scene missing")
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "UpgradePathWorld"
	add_root_node(world)
	world.configure(map, {}, {"auto_attack_enabled": false, "fog_of_war_enabled": false})
	world.set_physics_process(false)
	world.set_ai_enabled(false)
	world.set_match_options({"starting_age_id": age_id})
	world.start_match()
	var inventory: ResourceInventory = world._economies[1] as ResourceInventory
	for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
		inventory.add(kind, 5000)
	return world


func _open_spot(world: SkirmishWorld, clearance: float) -> Vector3:
	for ring: int in range(5, 40):
		for step: int in range(0, 24):
			var angle: float = TAU * float(step) / 24.0
			var x: float = cos(angle) * float(ring)
			var z: float = sin(angle) * float(ring)
			if not world.get_bounds().grow(-clearance).has_point(Vector2(x, z)):
				continue
			var position := Vector3(x, world.get_land_ground_y(x, z), z)
			var probe: Dictionary = world.can_place_building(1, &"building.castle", position, false, 0.0, true)
			if not bool(probe.get("ok", false)):
				continue
			var clear: bool = true
			for building: BuildingEntity in world._building_entities:
				if Vector2(building.global_position.x, building.global_position.z).distance_to(Vector2(x, z)) < clearance:
					clear = false
					break
			if clear:
				return position
	return Vector3.INF


func _option(world: SkirmishWorld, building: BuildingEntity, target_id: StringName, player_id: int = 1) -> Dictionary:
	for option: Dictionary in world.get_upgrade_options(building.entity_id, player_id):
		if option.get("target_id") == target_id:
			return option
	return {}


func _finish_upgrade(world: SkirmishWorld, building: BuildingEntity) -> void:
	for _tick: int in range(2000):
		world.advance(0.1)
		if not building.is_upgrading():
			return


func test_workers_only_build_base_tier_structures() -> void:
	assert_eq(SkirmishContentRegistry.validate_building_tree(), PackedStringArray(), "building tree validates")
	var buildable: Array[StringName] = SkirmishContentRegistry.get_buildable_building_ids()
	for building_id: StringName in UPGRADE_ONLY_IDS:
		assert_false(buildable.has(building_id), "%s is upgrade-only" % String(building_id))
	for building_id: StringName in SkirmishContentRegistry.get_building_ids():
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
		for target_id: StringName in definition.get_upgrade_target_ids():
			var target: BuildingDefinition = SkirmishContentRegistry.get_building_definition(target_id)
			if target.buildable:
				assert_true(BUILDABLE_UPGRADE_TARGETS.has(target_id), "%s -> %s target must be upgrade-only" % [building_id, target_id])
	assert_false(SkirmishHudFormat.BUILDING_ORDER.has(&"building.command_post"), "build bar omits Command Post")
	assert_false(SkirmishHudFormat.BUILDING_ORDER.has(&"building.siege_foundry"), "build bar omits Siege Foundry")
	for building_id: StringName in SkirmishHudFormat.BUILDING_ORDER:
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
		assert_true(definition != null and definition.buildable, "build bar entry %s is buildable" % building_id)


func test_upgrade_lineage_and_offer_tables() -> void:
	var barracks: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.barracks")
	var elite: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.barracks_elite")
	var command_post: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.command_post")
	assert_eq(barracks.get_upgrade_target_ids(), [&"building.barracks_veteran", &"building.command_post"] as Array[StringName])
	assert_true(elite.get_upgrade_target_ids().has(&"building.command_post"), "Elite Barracks converts to Command Post")
	for unit_id: StringName in elite.trains:
		assert_true(command_post.trains.has(unit_id), "Command Post keeps %s" % unit_id)
	var stone: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.stone_wall")
	assert_eq(stone.get_upgrade_target_ids(), [&"building.reinforced_wall", &"building.stone_gate", &"building.watchtower"] as Array[StringName])
	var reinforced: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.reinforced_wall")
	assert_eq(reinforced.upgrades_to, &"building.great_wall", "Reinforced -> Great Wall tier step")
	assert_true(SkirmishContentRegistry.get_building_family_ids(&"building.blacksmith").has(&"building.forgehold"))
	assert_true(SkirmishContentRegistry.get_building_family_ids(&"building.forgehold").has(&"building.blacksmith"))
	assert_true(SkirmishContentRegistry.get_building_family_ids(&"building.siege_foundry").has(&"building.workshop"))
	assert_false(
		SkirmishContentRegistry.get_building_family_ids(&"building.watchtower").has(&"building.stone_wall"),
		"standalone Watchtower never counts as a Stone Wall"
	)
	var cp_cost: Dictionary = BuildingUpgradeRules.get_upgrade_cost(barracks, command_post, command_post.building_id)
	var path_cost: Dictionary = {"wood": 0, "stone": 0, "gold": 0}
	for step: Array in [
		[barracks, &"building.barracks_veteran"], [SkirmishContentRegistry.get_building_definition(&"building.barracks_veteran"), &"building.barracks_elite"],
		[elite, &"building.command_post"],
	]:
		var step_cost: Dictionary = BuildingUpgradeRules.get_upgrade_cost(
			step[0] as BuildingDefinition, SkirmishContentRegistry.get_building_definition(step[1] as StringName), step[1] as StringName
		)
		for kind: String in ["wood", "stone", "gold"]:
			path_cost[kind] = int(path_cost[kind]) + int(step_cost.get(kind, 0))
	assert_eq(cp_cost, BuildingUpgradeRules.canonical_cost(path_cost), "Barracks -> Command Post costs the full tier path")


func test_barracks_converts_to_command_post_and_keeps_lineage() -> void:
	var world: SkirmishWorld = await _make_world("age.castle")
	if world == null:
		return
	var spot: Vector3 = _open_spot(world, 7.0)
	assert_true(spot.is_finite(), "open spot")
	var direct: Dictionary = world.can_build_building(1, &"building.command_post", false)
	assert_eq(direct.get("reason"), &"not_buildable", "Command Post is not directly buildable")
	var barracks: BuildingEntity = world._spawn_building(1, &"building.barracks", spot, true, 0.0)
	var option: Dictionary = _option(world, barracks, &"building.command_post")
	assert_true(bool(option.get("available", false)), "Command Post option available: %s" % str(option.get("reason_text")))
	var worker: SkirmishUnitEntity = world._spawn_unit(1, &"unit.worker", spot + Vector3(1.4, 0.0, 0.0))
	var result: Dictionary = world.request_upgrade_building(1, barracks.entity_id, &"building.command_post")
	assert_true(bool(result.get("ok", false)), "Command Post upgrade accepted")
	_finish_upgrade(world, barracks)
	assert_eq(barracks.definition.building_id, &"building.command_post", "barracks became Command Post")
	assert_true(barracks.definition.trains.has(&"unit.militia"), "Command Post still trains Militia")
	assert_true(world._has_completed_building(1, &"building.barracks"), "Command Post satisfies Barracks requirements")
	assert_false(world.get_technologies_for_building(&"building.command_post").is_empty(), "Command Post hosts barracks research")
	if worker != null:
		var obb: Dictionary = world.get_building_obb(barracks)
		assert_false(
			FootprintCollision.circle_overlap(obb, Vector2(worker.global_position.x, worker.global_position.z), SkirmishWorld.UNIT_BODY_RADIUS),
			"unit inside the grown footprint is pushed out"
		)


func test_conversion_footprint_must_fit() -> void:
	var world: SkirmishWorld = await _make_world("age.castle")
	if world == null:
		return
	var spot: Vector3 = _open_spot(world, 8.0)
	var barracks: BuildingEntity = world._spawn_building(1, &"building.barracks", spot, true, 0.0)
	# House flush beside the 2.2 m barracks lies inside the 3.3 m Command Post.
	var house: BuildingEntity = world._spawn_building(1, &"building.house", spot + Vector3(2.4, 0.0, 0.0), true, 0.0)
	assert_not_null(house, "blocking house spawned")
	var option: Dictionary = _option(world, barracks, &"building.command_post")
	assert_false(bool(option.get("available", true)), "blocked conversion is unavailable")
	assert_eq(option.get("reason"), &"upgrade_blocked", "blocked reason surfaced")
	var veteran: Dictionary = _option(world, barracks, &"building.barracks_veteran")
	assert_true(bool(veteran.get("available", false)), "same-footprint tier upgrade still available")


func test_workshop_to_siege_foundry_and_forgehold_nation_gate() -> void:
	var world: SkirmishWorld = await _make_world("age.castle")
	if world == null:
		return
	world.set_player_nation(1, &"nation.ironvale")
	world.set_player_nation(2, &"nation.aurelith")
	var spot: Vector3 = _open_spot(world, 7.0)
	var workshop: BuildingEntity = world._spawn_building(1, &"building.workshop", spot, true, 0.0)
	var result: Dictionary = world.request_upgrade_building(1, workshop.entity_id, &"building.siege_foundry")
	assert_true(bool(result.get("ok", false)), "Siege Foundry upgrade accepted: %s" % str(result.get("reason")))
	_finish_upgrade(world, workshop)
	assert_eq(workshop.definition.building_id, &"building.siege_foundry")
	assert_true(workshop.definition.trains.has(&"unit.catapult"), "Siege Foundry keeps light siege")
	var smith_spot: Vector3 = _open_spot(world, 7.0)
	var smith: BuildingEntity = world._spawn_building(1, &"building.blacksmith", smith_spot, true, 0.0)
	var forge: Dictionary = _option(world, smith, &"building.forgehold")
	assert_true(bool(forge.get("available", false)), "Ironvale Blacksmith offers Forgehold: %s" % str(forge.get("reason_text")))
	var enemy_spot: Vector3 = _open_spot(world, 7.0)
	var enemy_smith: BuildingEntity = world._spawn_building(2, &"building.blacksmith", enemy_spot, true, 0.0)
	assert_true(_option(world, enemy_smith, &"building.forgehold", 2).is_empty(), "other nations never see Forgehold")
	var rejected: Dictionary = world.request_upgrade_building(2, enemy_smith.entity_id, &"building.forgehold")
	assert_eq(rejected.get("reason"), &"nation_locked", "foreign Forgehold request rejected")
	result = world.request_upgrade_building(1, smith.entity_id, &"building.forgehold")
	assert_true(bool(result.get("ok", false)), "Forgehold upgrade accepted")
	_finish_upgrade(world, smith)
	assert_eq(smith.definition.building_id, &"building.forgehold")
	assert_true(world._has_completed_building(1, &"building.blacksmith"), "Forgehold counts as Blacksmith")
	assert_false(world.get_technologies_for_building(&"building.forgehold").is_empty(), "Forgehold hosts forge research")


func test_blacksmith_converts_to_grand_armory_for_every_nation() -> void:
	var smith_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.blacksmith")
	var armory_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.grand_armory")
	assert_eq(smith_def.get_upgrade_target_ids(), [&"building.forgehold", &"building.grand_armory"] as Array[StringName])
	assert_false(armory_def.buildable, "Grand Armory is upgrade-only")
	assert_true(armory_def.prerequisite_buildings.is_empty(), "upgrade-only target has no prerequisites")
	assert_true(armory_def.trains.has(&"unit.foot_knight") and armory_def.trains.has(&"unit.legionnaire"))
	assert_true(SkirmishContentRegistry.get_building_family_ids(&"building.grand_armory").has(&"building.blacksmith"))
	assert_eq(
		BuildingUpgradeRules.get_upgrade_cost(smith_def, armory_def, armory_def.building_id),
		BuildingUpgradeRules.canonical_cost({"wood": 90, "stone": 20, "gold": 20}), "Blacksmith reuse discount"
	)
	assert_eq(BuildingUpgradeRules.get_upgrade_time(smith_def, armory_def, armory_def.building_id), 20.0)
	var world: SkirmishWorld = await _make_world("age.castle")
	if world == null:
		return
	world.set_player_nation(1, &"nation.ironvale")
	world.set_player_nation(2, &"nation.aurelith")
	assert_eq(world.can_build_building(1, &"building.grand_armory", false).get("reason"), &"not_buildable")
	var smith: BuildingEntity = world._spawn_building(1, &"building.blacksmith", _open_spot(world, 7.0), true, 0.0)
	var ironvale_ids: Array[StringName] = []
	for option: Dictionary in world.get_upgrade_options(smith.entity_id, 1):
		ironvale_ids.append(option.get("target_id") as StringName)
	assert_eq(ironvale_ids, [&"building.forgehold", &"building.grand_armory"] as Array[StringName], "Ironvale sees both")
	var enemy_smith: BuildingEntity = world._spawn_building(2, &"building.blacksmith", _open_spot(world, 7.0), true, 0.0)
	var enemy_ids: Array[StringName] = []
	for option: Dictionary in world.get_upgrade_options(enemy_smith.entity_id, 2):
		enemy_ids.append(option.get("target_id") as StringName)
	assert_eq(enemy_ids, [&"building.grand_armory"] as Array[StringName], "other nations see only Grand Armory")
	var armory: Dictionary = _option(world, smith, &"building.grand_armory")
	assert_true(bool(armory.get("available", false)), "Grand Armory available: %s" % str(armory.get("reason_text")))
	var result: Dictionary = world.request_upgrade_building(1, smith.entity_id, &"building.grand_armory")
	assert_true(bool(result.get("ok", false)), "Grand Armory upgrade accepted: %s" % str(result.get("reason")))
	_finish_upgrade(world, smith)
	assert_eq(smith.definition.building_id, &"building.grand_armory")
	assert_true(world._has_completed_building(1, &"building.blacksmith"), "Grand Armory counts as Blacksmith")
	assert_false(world.get_technologies_for_building(&"building.grand_armory").is_empty(), "Grand Armory hosts forge research")


func test_blacksmith_grand_armory_locked_before_castle_age() -> void:
	var world: SkirmishWorld = await _make_world("age.feudal")
	if world == null:
		return
	world.set_player_nation(1, &"nation.aurelith")
	var smith: BuildingEntity = world._spawn_building(1, &"building.blacksmith", _open_spot(world, 7.0), true, 0.0)
	var option: Dictionary = _option(world, smith, &"building.grand_armory")
	assert_false(option.is_empty(), "Grand Armory listed with a reason before Castle Age")
	assert_false(bool(option.get("available", true)), "Grand Armory needs Castle Age")
	assert_false(String(option.get("reason_text", "")).is_empty(), "locked reason text shown")
