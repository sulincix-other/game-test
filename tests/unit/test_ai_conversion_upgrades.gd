extends "res://tests/framework/test_case.gd"
## AI upgrade-only conversions (Barracks -> Command Post, Workshop -> Siege
## Foundry, Blacksmith -> Forgehold) through public request_upgrade_building
## intents in a real headless SkirmishWorld.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"


func _make_world(nations: Dictionary = {}) -> SkirmishWorld:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	if scene == null:
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	if map == null:
		return null
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "AiConversionWorld"
	add_root_node(world)
	world.configure(map, nations, {
		"auto_attack_enabled": false, "fog_of_war_enabled": false,
		"heroes_enabled": false, "territory_enabled": false,
		"starting_age_id": "age.imperial",
	})
	world.set_physics_process(false)
	world.set_ai_enabled(false)
	world.start_match()
	return world


func _open_spot(world: SkirmishWorld, origin: Vector3, used: Array[Vector3]) -> Vector3:
	for ring: int in range(10, 40, 2):
		for step: int in range(24):
			var angle: float = TAU * float(step) / 24.0
			var x: float = origin.x + cos(angle) * float(ring)
			var z: float = origin.z + sin(angle) * float(ring)
			if not world.get_bounds().grow(-5.0).has_point(Vector2(x, z)):
				continue
			if world.is_position_blocked_for_unit(x, z, 4.0, &"land"):
				continue
			var clear: bool = true
			for other: Vector3 in used:
				if Vector2(other.x - x, other.z - z).length() < 9.0:
					clear = false
					break
			if clear:
				var spot := Vector3(x, world.get_land_ground_y(x, z), z)
				used.append(spot)
				return spot
	return Vector3.INF


func _setup(world: SkirmishWorld) -> Dictionary:
	var controller: SkirmishAiController = world.get_ai_controller(2)
	var home: Vector3 = controller._get_own_town_center_position()
	var inventory: ResourceInventory = world._economies[2] as ResourceInventory
	for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
		inventory.add(kind, 20000)
	var spawned: Dictionary = {}
	var used: Array[Vector3] = []
	# Resource Camp satisfies the Dock prerequisite so the opportunistic Dock
	# chain does not hold optional spending for the whole test.
	for key: String in ["barracks_a", "barracks_b", "workshop", "blacksmith", "resource_camp"]:
		var building_id: StringName = StringName("building.%s" % key.trim_suffix("_a").trim_suffix("_b"))
		var spot: Vector3 = _open_spot(world, home, used)
		assert_true(spot.is_finite(), "open spot for %s" % key)
		if not spot.is_finite():
			continue
		spawned[key] = world._spawn_building(2, building_id, spot, true)
		assert_not_null(spawned[key], "spawned %s" % key)
	controller._elapsed = 400.0
	controller._invalidate_world_cache()
	return spawned


func test_conversion_converts_second_copy_and_one_per_target() -> void:
	var world: SkirmishWorld = await _make_world()
	if world == null:
		return
	var controller: SkirmishAiController = world.get_ai_controller(2)
	var spawned: Dictionary = _setup(world)
	if spawned.size() < 5:
		return
	var barracks_a: BuildingEntity = spawned["barracks_a"] as BuildingEntity
	var barracks_b: BuildingEntity = spawned["barracks_b"] as BuildingEntity
	var workshop: BuildingEntity = spawned["workshop"] as BuildingEntity
	for _index: int in range(4):
		controller._invalidate_world_cache()
		controller._construction_planner._try_conversion_upgrades()
	var newer: BuildingEntity = barracks_b if barracks_b.entity_id > barracks_a.entity_id else barracks_a
	var older: BuildingEntity = barracks_a if newer == barracks_b else barracks_b
	assert_true(newer.is_upgrading(), "second Barracks converts")
	assert_eq(newer.get_upgrade_target_id(), &"building.command_post", "Barracks -> Command Post")
	assert_false(older.is_upgrading(), "primary Barracks keeps producing")
	assert_true(workshop.is_upgrading(), "single Workshop still converts")
	assert_eq(workshop.get_upgrade_target_id(), &"building.siege_foundry", "Workshop -> Siege Foundry")
	var blacksmith: BuildingEntity = spawned["blacksmith"] as BuildingEntity
	assert_true(blacksmith.is_upgrading(), "the Blacksmith converts")
	if world.is_building_unlocked(2, &"building.forgehold"):
		assert_eq(blacksmith.get_upgrade_target_id(), &"building.forgehold", "Ironvale: Blacksmith -> Forgehold first")
	else:
		assert_eq(blacksmith.get_upgrade_target_id(), &"building.grand_armory", "other nations: Blacksmith -> Grand Armory")
	# Never a direct build request for upgrade-only targets.
	assert_false(controller._wants_nation_unique_building() and
		controller._nation_unique_building_id() == &"building.forgehold",
		"Forgehold never claimed as a direct nation-unique build")


func test_ironvale_forgehold_first_then_second_blacksmith_grand_armory() -> void:
	var world: SkirmishWorld = await _make_world({2: "nation.ironvale"})
	if world == null:
		return
	var controller: SkirmishAiController = world.get_ai_controller(2)
	assert_true(world.is_building_unlocked(2, &"building.forgehold"), "Ironvale unlocks Forgehold")
	var spawned: Dictionary = _setup(world)
	if spawned.size() < 5:
		return
	var planner: AiConstructionPlanner = controller._construction_planner
	var blacksmith_entry: Dictionary = {"id": &"building.blacksmith", "count": 1}
	assert_eq(planner._plan_target_count(blacksmith_entry), 1, "one Blacksmith before any conversion")
	for _index: int in range(4):
		controller._invalidate_world_cache()
		planner._try_conversion_upgrades()
	var first: BuildingEntity = spawned["blacksmith"] as BuildingEntity
	assert_eq(first.get_upgrade_target_id(), &"building.forgehold", "only Blacksmith -> Forgehold first")
	controller._invalidate_world_cache()
	assert_eq(planner._plan_target_count(blacksmith_entry), 2, "plan asks for a second Blacksmith")
	var used: Array[Vector3] = []
	for building: BuildingEntity in world.get_buildings(2):
		used.append(building.global_position)
	var spot: Vector3 = _open_spot(world, controller._get_own_town_center_position(), used)
	var second: BuildingEntity = world._spawn_building(2, &"building.blacksmith", spot, true) if spot.is_finite() else null
	assert_not_null(second, "second Blacksmith spawned")
	if second == null:
		return
	for _index: int in range(3):
		controller._invalidate_world_cache()
		planner._try_conversion_upgrades()
	assert_eq(second.get_upgrade_target_id(), &"building.grand_armory", "second Blacksmith -> Grand Armory")
	controller._invalidate_world_cache()
	assert_eq(planner._plan_target_count(blacksmith_entry), 1, "no further Blacksmith wanted")


func test_other_nation_grand_armory_and_no_extra_blacksmith() -> void:
	var world: SkirmishWorld = await _make_world({2: "nation.aurelith"})
	if world == null:
		return
	var controller: SkirmishAiController = world.get_ai_controller(2)
	assert_false(world.is_building_unlocked(2, &"building.forgehold"), "Forgehold nation-locked")
	var spawned: Dictionary = _setup(world)
	if spawned.size() < 5:
		return
	var planner: AiConstructionPlanner = controller._construction_planner
	for _index: int in range(4):
		controller._invalidate_world_cache()
		planner._try_conversion_upgrades()
	var blacksmith: BuildingEntity = spawned["blacksmith"] as BuildingEntity
	assert_eq(blacksmith.get_upgrade_target_id(), &"building.grand_armory", "Blacksmith -> Grand Armory")
	controller._invalidate_world_cache()
	assert_eq(planner._plan_target_count({"id": &"building.blacksmith", "count": 1}), 1, "single Blacksmith plan")


func test_ai_decisions_eventually_issue_conversion_intents_deterministically() -> void:
	var hashes: Array[String] = []
	for _run: int in range(2):
		var world: SkirmishWorld = await _make_world()
		if world == null:
			return
		var controller: SkirmishAiController = world.get_ai_controller(2)
		var spawned: Dictionary = _setup(world)
		if spawned.size() < 5:
			return
		controller.set_enabled(true)
		for _step: int in range(12):
			controller.advance(1.0)
		var converting: Array[String] = []
		for building: BuildingEntity in world.get_buildings(2):
			if building.is_upgrading():
				converting.append("%d>%s" % [building.entity_id, building.get_upgrade_target_id()])
			elif building.definition.building_id in [&"building.command_post", &"building.siege_foundry"]:
				converting.append("%d=%s" % [building.entity_id, building.definition.building_id])
		var joined: String = ",".join(converting)
		assert_true(joined.contains("building.command_post"), "AI decisions convert a Barracks (%s)" % joined)
		assert_true(joined.contains("building.siege_foundry"), "AI decisions convert the Workshop (%s)" % joined)
		hashes.append(joined)
		world.queue_free()
		await get_scene_tree().process_frame
	assert_eq(hashes[0], hashes[1], "same setup => same conversion intents")
