extends "res://tests/framework/test_case.gd"
## Deterministic tests for AI combined-arms production, wave compositions,
## seeded build order variety and enemy/map adaptation.

const ArmyComposition = preload("res://scripts/ai/ai_army_composition.gd")
const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"


func _full_entries() -> Array[Dictionary]:
	return [
		{"unit_id": &"unit.militia", "role": &"infantry"},
		{"unit_id": &"unit.spearman", "role": &"infantry"},
		{"unit_id": &"unit.archer", "role": &"ranged"},
		{"unit_id": &"unit.cavalry", "role": &"cavalry"},
		{"unit_id": &"unit.catapult", "role": &"siege"},
	]


func test_combined_arms_pattern_examples() -> void:
	var entries: Array[Dictionary] = _full_entries()
	var cav_arch: Dictionary = ArmyComposition.resolve_cycle(11, entries, &"cavalry_archer")
	assert_eq(cav_arch["pattern_id"], &"cavalry_archer")
	assert_true((cav_arch["roles"] as Array).has(&"cavalry"), "cavalry role present")
	assert_true((cav_arch["roles"] as Array).has(&"ranged"), "ranged role present")
	assert_true((cav_arch["cycle"] as Array).has(&"unit.cavalry"), "cavalry unit selected")
	assert_true((cav_arch["cycle"] as Array).has(&"unit.archer"), "archer selected")
	var spear_siege: Dictionary = ArmyComposition.resolve_cycle(12, entries, &"spearman_siege")
	assert_eq(spear_siege["pattern_id"], &"spearman_siege")
	assert_true((spear_siege["cycle"] as Array).has(&"unit.spearman"), "spearman hint selected")
	assert_true((spear_siege["cycle"] as Array).has(&"unit.catapult"), "siege unit selected")
	var inf_arch: Dictionary = ArmyComposition.resolve_cycle(13, entries, &"infantry_archer")
	assert_true((inf_arch["roles"] as Array).has(&"infantry"))
	assert_true((inf_arch["roles"] as Array).has(&"ranged"))
	var cav_spear: Dictionary = ArmyComposition.resolve_cycle(14, entries, &"cavalry_spearman")
	assert_true((cav_spear["cycle"] as Array).has(&"unit.cavalry"))
	assert_true((cav_spear["cycle"] as Array).has(&"unit.spearman"))
	var mixed: Dictionary = ArmyComposition.resolve_cycle(15, entries, &"mixed_balanced")
	assert_eq((mixed["cycle"] as Array).size(), 4, "mixed pattern uses four arms")
	for role: StringName in [&"infantry", &"ranged", &"cavalry", &"siege"]:
		assert_true((mixed["roles"] as Array).has(role), "mixed includes %s" % String(role))


func test_seeded_patterns_and_waves_vary_deterministically() -> void:
	var entries: Array[Dictionary] = _full_entries()
	var patterns: Dictionary = {}
	var cycles: Dictionary = {}
	for seed_value: int in range(1, 49):
		var pattern_id: StringName = ArmyComposition.choose_pattern(seed_value, entries)
		patterns[pattern_id] = true
		var cycle: Dictionary = ArmyComposition.resolve_cycle(seed_value, entries)
		cycles[str(cycle["cycle"])] = true
		var again: Dictionary = ArmyComposition.resolve_cycle(seed_value, entries)
		assert_eq(again["pattern_id"], cycle["pattern_id"], "seeded pattern deterministic")
		assert_eq(again["cycle"], cycle["cycle"], "seeded cycle deterministic")
	assert_greater(float(patterns.size()), 2.0, "multiple combined-arms patterns across seeds")
	assert_greater(float(cycles.size()), 2.0, "multiple army cycles across seeds")
	var wave_cycles: Dictionary = {}
	var wave_patterns: Dictionary = {}
	for wave_index: int in range(1, 9):
		var wave: Dictionary = ArmyComposition.resolve_cycle(7, entries, &"", wave_index)
		wave_cycles[str(wave["cycle"])] = true
		wave_patterns[wave["pattern_id"]] = true
		var repeat: Dictionary = ArmyComposition.resolve_cycle(7, entries, &"", wave_index)
		assert_eq(repeat["cycle"], wave["cycle"], "wave composition deterministic")
	assert_greater(float(wave_cycles.size()), 2.0, "attack waves vary composition")
	assert_greater(float(wave_patterns.size()), 1.0, "attack waves vary pattern")


func test_fallback_only_uses_trainable_units_and_multiple_types() -> void:
	var barracks_only: Array[Dictionary] = [
		{"unit_id": &"unit.militia", "role": &"infantry"},
		{"unit_id": &"unit.spearman", "role": &"infantry"},
		{"unit_id": &"unit.axeman", "role": &"infantry"},
	]
	var resolved: Dictionary = ArmyComposition.resolve_cycle(99, barracks_only, &"cavalry_archer")
	assert_eq(resolved["pattern_id"], &"cavalry_archer", "match pattern stays sticky")
	var cycle: Array = resolved["cycle"] as Array
	assert_greater(float(cycle.size()), 1.0, "fallback still mixes available unit types")
	for raw_id: Variant in cycle:
		assert_true(barracks_only.any(func(entry: Dictionary) -> bool:
			return entry["unit_id"] == raw_id
		), "fallback unit is trainable")
	var empty: Dictionary = ArmyComposition.resolve_cycle(1, [])
	assert_true((empty["cycle"] as Array).is_empty(), "no units -> empty cycle")
	var partial: Array[Dictionary] = [
		{"unit_id": &"unit.archer", "role": &"ranged"},
		{"unit_id": &"unit.cavalry", "role": &"cavalry"},
	]
	var restricted: Dictionary = ArmyComposition.resolve_cycle(5, partial, &"spearman_siege")
	for raw_id: Variant in restricted["cycle"] as Array:
		assert_true(raw_id == &"unit.archer" or raw_id == &"unit.cavalry", "only available units used")


func test_enemy_roster_weights_pattern_adaptation() -> void:
	var entries: Array[Dictionary] = _full_entries()
	var spear_siege: Dictionary = ArmyComposition.pattern_by_id(&"spearman_siege")
	var cav_arch: Dictionary = ArmyComposition.pattern_by_id(&"cavalry_archer")
	var inf_arch: Dictionary = ArmyComposition.pattern_by_id(&"infantry_archer")
	var enemy_cavalry: Dictionary = {&"cavalry": 1.0}
	var enemy_ranged: Dictionary = {&"ranged": 1.0}
	assert_greater(
		ArmyComposition.pattern_weight(spear_siege, enemy_cavalry),
		ArmyComposition.pattern_weight(cav_arch, enemy_cavalry),
		"cavalry enemy favors spear infantry pattern"
	)
	assert_greater(
		ArmyComposition.pattern_weight(cav_arch, enemy_ranged),
		ArmyComposition.pattern_weight(inf_arch, enemy_ranged),
		"ranged enemy favors cavalry pattern"
	)
	var changed: bool = false
	for seed_value: int in range(1, 30):
		var pick_cav: StringName = ArmyComposition.choose_pattern(seed_value, entries, enemy_cavalry)
		var pick_ranged: StringName = ArmyComposition.choose_pattern(seed_value, entries, enemy_ranged)
		if pick_cav != pick_ranged:
			changed = true
			break
	assert_true(changed, "observed enemy roles change seeded pattern choice")


func test_build_plan_excludes_upgrade_only_conversions() -> void:
	var targets: Array[StringName] = []
	for entry: Dictionary in SkirmishAiController.CONVERSION_UPGRADE_PLAN:
		targets.append(entry["target"] as StringName)
	for expected: StringName in [
		&"building.command_post", &"building.siege_foundry", &"building.forgehold",
		&"building.grand_armory",
	]:
		assert_true(targets.has(expected), "%s reached by conversion" % expected)
	assert_true(
		targets.find(&"building.forgehold") < targets.find(&"building.grand_armory"),
		"Forgehold conversion precedes Grand Armory for the Blacksmith"
	)
	var plan_ids: Array[StringName] = []
	for entry: Dictionary in SkirmishAiController.BUILD_PLAN:
		plan_ids.append(entry["id"] as StringName)
	for entry: Dictionary in SkirmishAiController.CONVERSION_UPGRADE_PLAN:
		var target_id: StringName = entry["target"] as StringName
		assert_false(plan_ids.has(target_id), "%s is not a direct build entry" % target_id)
		assert_false(SkirmishAiController.NEW_BUILDING_IDS.has(target_id), "%s not a wave-2 build" % target_id)
		var target_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(target_id)
		assert_not_null(target_def, "%s definition exists" % target_id)
		if target_def != null:
			assert_false(target_def.buildable, "%s is upgrade-only" % target_id)
		var source_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(
			entry["source"] as StringName
		)
		assert_not_null(source_def, "conversion source exists")
		if source_def != null:
			assert_true(source_def.get_upgrade_target_ids().has(target_id), "source offers %s" % target_id)


func _plan_ids() -> Array[StringName]:
	return [
		&"building.resource_camp", &"building.barracks", &"building.blacksmith",
		&"building.farm", &"building.field", &"building.market",
		&"building.archery_range", &"building.stable", &"building.workshop",
		&"building.castle",
		&"building.healing_shrine", &"building.dock", &"building.campfire",
	]


func test_seeded_build_order_varies_and_adapts() -> void:
	var plan_ids: Array[StringName] = _plan_ids()
	var roles: Array[StringName] = []
	var base: Array[StringName] = AiConstructionPlanner.ordered_build_plan_ids(
		101, &"ai_profile.aggressive_rusher", roles, false, plan_ids
	)
	var repeated: Array[StringName] = AiConstructionPlanner.ordered_build_plan_ids(
		101, &"ai_profile.aggressive_rusher", roles, false, plan_ids
	)
	assert_eq(base, repeated, "same seed/profile build order deterministic")
	assert_eq(base[0], &"building.resource_camp", "core anchor stays first")
	assert_eq(base[1], &"building.barracks", "core anchor stays second")
	assert_eq(base.size(), plan_ids.size(), "permutation keeps all buildings")
	for building_id: StringName in plan_ids:
		assert_true(base.has(building_id), "no building dropped")
	var variants: Dictionary = {}
	for seed_value: int in range(1, 15):
		var order: Array[StringName] = AiConstructionPlanner.ordered_build_plan_ids(
			seed_value, &"ai_profile.aggressive_rusher", roles, false, plan_ids
		)
		variants[str(order)] = true
	assert_greater(float(variants.size()), 2.0, "seeded build orders vary")
	var profile_a: Array[StringName] = AiConstructionPlanner.ordered_build_plan_ids(
		7, &"ai_profile.aggressive_rusher", roles, false, plan_ids
	)
	var profile_b: Array[StringName] = AiConstructionPlanner.ordered_build_plan_ids(
		7, &"ai_profile.turtle_defender", roles, false, plan_ids
	)
	assert_true(profile_a != profile_b, "profiles produce different build orders")
	var cav_roles: Array[StringName] = [&"cavalry"]
	var cav_order: Array[StringName] = AiConstructionPlanner.ordered_build_plan_ids(
		55, &"ai_profile.aggressive_rusher", cav_roles, false, plan_ids
	)
	assert_eq(cav_order[2], &"building.stable", "cavalry pattern boosts Stable early")
	var siege_roles: Array[StringName] = [&"siege"]
	var siege_order: Array[StringName] = AiConstructionPlanner.ordered_build_plan_ids(
		55, &"ai_profile.aggressive_rusher", siege_roles, false, plan_ids
	)
	assert_true(siege_order.find(&"building.workshop") <= 3, "siege pattern boosts Workshop")
	# Siege Foundry is upgrade-only (Workshop conversion), never a plan entry.
	assert_false(siege_order.has(&"building.siege_foundry"), "no direct Siege Foundry build")
	var water_order: Array[StringName] = AiConstructionPlanner.ordered_build_plan_ids(
		55, &"ai_profile.aggressive_rusher", roles, true, plan_ids
	)
	assert_eq(water_order[2], &"building.dock", "water map boosts Dock early")


func _make_world() -> SkirmishWorld:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	if scene == null:
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	if map == null:
		return null
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "AiProductionDiversityWorld"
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


func _open_spot(world: SkirmishWorld, origin: Vector3, min_radius: float, max_radius: float) -> Vector3:
	for ring: int in range(int(ceil(min_radius)), int(ceil(max_radius)) + 1):
		for step: int in range(24):
			var angle: float = TAU * float(step) / 24.0
			var x: float = origin.x + cos(angle) * float(ring)
			var z: float = origin.z + sin(angle) * float(ring)
			if not world.get_bounds().grow(-4.0).has_point(Vector2(x, z)):
				continue
			if world.is_position_blocked_for_unit(x, z, 3.0, &"land"):
				continue
			return Vector3(x, world.get_land_ground_y(x, z), z)
	return Vector3.INF


func test_headless_production_trains_mixed_types_and_wave_compositions() -> void:
	var world: SkirmishWorld = await _make_world()
	if world == null:
		return
	var controller: SkirmishAiController = world.get_ai_controller(2)
	assert_not_null(controller, "AI controller exists")
	if controller == null:
		return
	var home: Vector3 = controller._get_own_town_center_position()
	var inventory: ResourceInventory = world._economies[2] as ResourceInventory
	for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
		inventory.add(kind, 5000)
	var military: Array[BuildingEntity] = []
	for building_id: StringName in [
		&"building.barracks", &"building.archery_range", &"building.stable",
	]:
		var spot: Vector3 = _open_spot(world, home, 8.0, 34.0)
		assert_true(spot.is_finite(), "found open building spot")
		if not spot.is_finite():
			break
		var building: BuildingEntity = world._spawn_building(2, building_id, spot, true)
		assert_not_null(building, "spawned own %s" % String(building_id))
		if building != null:
			military.append(building)
	assert_greater(float(military.size()), 1.0, "multiple production buildings exist")
	controller._elapsed = 120.0
	controller._assault_engaged = false
	controller._last_threat_evaluation = {"threat_level": 0.0, "hotspots": []}
	controller._last_plan = {
		"stance": StrategicPlanner.STANCE_BUILD_UP, "threat_level": 0.0,
		"attack": false, "defend": false, "retreat": false,
	}
	var snapshot: Dictionary = controller.get_ai_planning_variety_snapshot()
	assert_true(int(snapshot.get("seed", 0)) != 0, "match planning seed set")
	assert_true(
		int(snapshot.get("placement_angle_offset", -1)) >= 0
		and int(snapshot.get("placement_angle_offset", 99)) < 24,
		"placement angle offset seeded"
	)
	var trained_types: Dictionary = {}
	var trained_by_building: Dictionary = {}
	for _cycle: int in range(8):
		controller._invalidate_world_cache()
		controller._try_train_units()
		for building: BuildingEntity in military:
			var queue: Array[StringName] = world.get_production_queue(building.entity_id)
			for unit_id: StringName in queue:
				trained_types[unit_id] = true
				if not trained_by_building.has(building.entity_id):
					trained_by_building[building.entity_id] = {}
				(trained_by_building[building.entity_id] as Dictionary)[unit_id] = true
			world._production_service.clear(building.entity_id)
	assert_greater(float(trained_types.size()), 1.0, "AI trains multiple unit types")
	var max_single_building_types: int = 0
	for raw_bucket: Variant in trained_by_building.values():
		max_single_building_types = maxi(max_single_building_types, (raw_bucket as Dictionary).size())
	assert_greater(float(max_single_building_types), 1.0, "single building cycles composition members")
	var allowed: Dictionary = {}
	for entry: Dictionary in controller._collect_trainable_army_entries():
		allowed[entry["unit_id"]] = true
	assert_false(allowed.is_empty(), "trainable combat entries available")
	var wave_patterns: Dictionary = {}
	var wave_cycles: Dictionary = {}
	for _wave: int in range(1, 9):
		var wave: Dictionary = controller._begin_attack_wave_composition()
		assert_eq(int(wave.get("wave_index", 0)), _wave, "wave index increments")
		wave_patterns[wave.get("pattern_id", &"")] = true
		wave_cycles[str(wave.get("cycle", []))] = true
		for raw_id: Variant in wave.get("cycle", []) as Array:
			assert_true(allowed.has(raw_id), "wave composition uses trainable unit")
	assert_greater(float(wave_patterns.size()), 1.0, "attack wave patterns vary")
	assert_greater(float(wave_cycles.size()), 1.0, "attack wave cycles vary")
	var final_snapshot: Dictionary = controller.get_ai_planning_variety_snapshot()
	assert_eq(int(final_snapshot.get("wave_index", 0)), 8, "wave counter tracked")
