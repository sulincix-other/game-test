extends "res://tests/framework/test_case.gd"
## Headless integration tests for fictional nations in the real SkirmishWorld:
## assignment, starting bonuses, nation/age gating, offers, unique training,
## stat/income/gather/research modifiers, upgrade HP, world isolation and the
## deterministic Ironvale AI unique-building run.

const PLAYER: int = 1
const ENEMY: int = 2
const PrerequisiteFixture = preload("res://tests/fixtures/building_prerequisite_fixture.gd")

const BASE_RESOURCES: Dictionary = {"wood": 200, "stone": 100, "gold": 50, "food": 100}
const UNIQUE_BUILDINGS: Array[StringName] = [
	&"building.dawnspire_sanctum", &"building.forgehold",
	&"building.wardengrove_lodge", &"building.caravanserai",
]
const UNIQUE_UNITS: Array[StringName] = [
	&"unit.dawnblade", &"unit.luminarch", &"unit.ironbreaker", &"unit.runebreaker",
	&"unit.thornstalker", &"unit.stagrider", &"unit.dune_lancer", &"unit.sandcaller",
]

# --- Helpers ----------------------------------------------------------------

func _create_world(nations: Dictionary = {}, ai_enabled: bool = false) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "NationWorldTest"
	add_root_node(world)
	world.configure(map, nations)
	world.set_ai_enabled(ai_enabled)
	world.start_match()
	world.set_physics_process(false)
	return world


func _simulate(world: SkirmishWorld, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice


func _ids(values: Array) -> Array[int]:
	var result: Array[int] = []
	for value: Variant in values:
		result.append(int(value))
	return result


func _workers(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker():
			result.append(unit)
	return result


func _worker_ids(world: SkirmishWorld, player_id: int = PLAYER) -> Array[int]:
	var result: Array[int] = []
	for worker: SkirmishUnitEntity in _workers(world, player_id):
		result.append(worker.entity_id)
	return result


func _town_center(world: SkirmishWorld, player_id: int = PLAYER) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _first_building(world: SkirmishWorld, player_id: int, building_id: StringName) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == building_id:
			return building
	return null


func _set_resources(
	world: SkirmishWorld, player_id: int, wood: int, stone: int, gold: int, food: int = 0
) -> void:
	var inventory: ResourceInventory = world.get_economy()[player_id] as ResourceInventory
	inventory.spend(inventory.get_snapshot())
	if wood > 0:
		inventory.add(&"wood", wood)
	if stone > 0:
		inventory.add(&"stone", stone)
	if gold > 0:
		inventory.add(&"gold", gold)
	if food > 0:
		inventory.add(&"food", food)


func _zero_resources(world: SkirmishWorld, player_id: int) -> void:
	_set_resources(world, player_id, 0, 0, 0, 0)


func _top_up(world: SkirmishWorld, player_id: int) -> void:
	var inventory: ResourceInventory = world.get_economy()[player_id] as ResourceInventory
	inventory.add(&"wood", 5000)
	inventory.add(&"stone", 5000)
	inventory.add(&"gold", 5000)
	inventory.add(&"food", 5000)


func _find_open_position(
	world: SkirmishWorld,
	player_id: int,
	building_id: StringName,
	center: Vector3,
	avoid: Array[Vector3] = []
) -> Vector3:
	for ring: int in range(1, 24):
		for slot: int in range(16):
			var angle: float = TAU * float(slot) / 16.0
			var radius: float = 1.6 * float(ring)
			var candidate := Vector3(center.x + cos(angle) * radius, 0.0, center.z + sin(angle) * radius)
			if not bool(world.can_place_building(player_id, building_id, candidate, false)["ok"]):
				continue
			var overlaps_avoided: bool = false
			for other: Vector3 in avoid:
				if Vector2(candidate.x - other.x, candidate.z - other.z).length() < 4.2:
					overlaps_avoided = true
					break
			if not overlaps_avoided:
				return candidate
	return Vector3(INF, 0.0, 0.0)


## Advances [param player_id] to [param target_order] through the real
## AgeService without paying costs or raising buildings (age perks still fire).
func _force_advance_age(world: SkirmishWorld, player_id: int, target_order: int) -> void:
	var age_service: AgeService = world.get_age_service()
	var guard: int = 0
	while age_service.get_current_age_order(player_id) < target_order and guard < 4:
		guard += 1
		var next_age: AgeDefinition = age_service.get_next_age_definition(player_id)
		if next_age == null:
			return
		var completed: Array[StringName] = []
		for required_id: StringName in next_age.required_buildings:
			completed.append(required_id)
		var result: Dictionary = age_service.start_advance(player_id, completed)
		assert_true(bool(result.get("ok", false)), "force age advance start: %s" % str(result))
		if not bool(result.get("ok", false)):
			return
		_simulate(world, next_age.advance_time_seconds + 0.2)
		assert_eq(world.get_current_age(player_id), next_age.age_id)


func _count_units(world: SkirmishWorld, player_id: int, unit_id: StringName) -> int:
	var count: int = 0
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.definition != null and unit.definition.unit_id == unit_id and unit.is_alive():
			count += 1
	return count


func _nearest_tree(world: SkirmishWorld, from: Vector3) -> ResourceNodeEntity:
	var best: ResourceNodeEntity = null
	var best_distance: float = INF
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if not node.is_fellable() or not node.is_alive():
			continue
		var distance: float = Vector2(node.global_position.x - from.x, node.global_position.z - from.z).length()
		if distance < best_distance:
			best_distance = distance
			best = node
	return best


func _nearest_node_of_kind(world: SkirmishWorld, kind: StringName, from: Vector3) -> ResourceNodeEntity:
	var best: ResourceNodeEntity = null
	var best_distance: float = INF
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.resource_kind != kind or not node.is_alive() or node.get_remaining() <= 0:
			continue
		var distance: float = Vector2(node.global_position.x - from.x, node.global_position.z - from.z).length()
		if distance < best_distance:
			best_distance = distance
			best = node
	return best


# --- Tests ------------------------------------------------------------------

func test_configure_and_set_player_nation_assigns_and_validates() -> void:
	var world: SkirmishWorld = await _create_world({
		PLAYER: &"nation.thornwood",
		ENEMY: NationRegistry.get_nation_definition(&"nation.dunescar"),
	})
	assert_eq(world.get_player_nation_id(PLAYER), &"nation.thornwood")
	assert_eq(world.get_player_nation_id(ENEMY), &"nation.dunescar")
	assert_eq(String(world.get_player_nation(PLAYER).display_name), "Thornwood Wardens")
	assert_eq(String(world.get_player_nation(ENEMY).display_name), "Dunescar Nomads")
	var mods: Dictionary = world.get_nation_modifiers(PLAYER)
	assert_eq(mods.size(), NationDefinition.MULTIPLIER_KEYS.size() + 1)
	assert_almost_eq(float(mods["wood_gather_multiplier"]), 1.2, 0.0001)
	assert_almost_eq(float(world.get_nation_modifiers(ENEMY)["cavalry_speed_multiplier"]), 1.15, 0.0001)
	(mods["starting_resources"] as Dictionary)["wood"] = 999
	assert_eq(int(world.get_nation_modifiers(PLAYER)["starting_resources"]["wood"]), 60, "modifiers payload is a copy")
	# Short ids normalize; definitions accepted; invalid ids/players rejected.
	assert_true(world.set_player_nation(PLAYER, &"dunescar"))
	assert_eq(world.get_player_nation_id(PLAYER), &"nation.dunescar")
	assert_true(world.set_player_nation(ENEMY, &"nation.aurelith"))
	assert_eq(world.get_player_nation_id(ENEMY), &"nation.aurelith")
	for bad_id: StringName in [&"nation.unknown", &"nope", &"random", &"", &"nation."]:
		assert_false(world.set_player_nation(PLAYER, bad_id), "reject nation id %s" % String(bad_id))
	for bad_player: int in [0, 3, -1, 99]:
		assert_false(world.set_player_nation(bad_player, &"nation.aurelith"), "reject player %d" % bad_player)
	assert_eq(world.get_player_nation_id(PLAYER), &"nation.dunescar", "rejected calls keep assignment")
	# Unconfigured world reports default identities but stays stat-neutral.
	var bare: SkirmishWorld = await _create_world()
	assert_eq(bare.get_player_nation_id(PLAYER), NationRegistry.get_default_player_nation_id())
	assert_eq(bare.get_player_nation_id(ENEMY), NationRegistry.get_default_enemy_nation_id())
	var neutral: Dictionary = bare.get_nation_modifiers(PLAYER)
	for key: String in NationDefinition.MULTIPLIER_KEYS:
		assert_almost_eq(float(neutral[key]), 1.0, 0.0001, "neutral modifier %s" % key)
	assert_eq(bare.get_player_resources(PLAYER), BASE_RESOURCES)
	assert_eq(bare.get_player_resources(ENEMY), BASE_RESOURCES)


func test_starting_resource_bonuses_apply_on_top_of_base() -> void:
	var cases: Array[Dictionary] = [
		{"id": &"nation.aurelith", "expected": {"wood": 200, "stone": 100, "gold": 100, "food": 100}},
		{"id": &"nation.ironvale", "expected": {"wood": 200, "stone": 150, "gold": 50, "food": 100}},
		{"id": &"nation.thornwood", "expected": {"wood": 260, "stone": 100, "gold": 50, "food": 100}},
		{"id": &"nation.dunescar", "expected": {"wood": 200, "stone": 100, "gold": 50, "food": 150}},
	]
	for entry: Dictionary in cases:
		var nation_id: StringName = entry["id"] as StringName
		var world: SkirmishWorld = await _create_world({PLAYER: nation_id})
		assert_eq(world.get_player_resources(PLAYER), entry["expected"], "player bonus for %s" % String(nation_id))
		# Enemy defaults to Ironvale when only the player is assigned.
		assert_eq(world.get_player_nation_id(ENEMY), NationRegistry.get_default_enemy_nation_id())
		assert_eq(world.get_player_resources(ENEMY), {"wood": 200, "stone": 150, "gold": 50, "food": 100})


func test_nation_and_age_gating_with_feedback_messages() -> void:
	var world: SkirmishWorld = await _create_world({
		PLAYER: &"nation.aurelith", ENEMY: &"nation.ironvale",
	})
	var feedbacks: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		if player_id == PLAYER:
			feedbacks.append([message, is_error]))
	var workers: Array[int] = _worker_ids(world, PLAYER)
	var anchor: Vector3 = _town_center(world, PLAYER).global_position
	# Spawn the sanctum prerequisite first so spot probes avoid its footprint.
	PrerequisiteFixture.ensure_prerequisites(world, PLAYER, &"building.dawnspire_sanctum", anchor)
	# Probe free spots with the shared Barracks (unique buildings are still
	# age-locked at Outpost, so can_place_building would reject every probe).
	var sanctum_pos: Vector3 = _find_open_position(world, PLAYER, &"building.barracks", anchor)
	var forge_pos: Vector3 = _find_open_position(world, PLAYER, &"building.barracks", anchor, [sanctum_pos])
	var barracks_pos: Vector3 = _find_open_position(world, PLAYER, &"building.barracks", anchor, [sanctum_pos, forge_pos])
	assert_true(is_finite(sanctum_pos.x), "sanctum spot available")
	assert_true(is_finite(forge_pos.x), "forgehold spot available")
	assert_true(is_finite(barracks_pos.x), "barracks spot available")
	var before: Dictionary = world.get_player_resources(PLAYER)
	# Outpost: own unique exists but is age-locked; foreign unique is nation-locked.
	assert_false(world.is_building_unlocked(PLAYER, &"building.dawnspire_sanctum"))
	assert_true(PrerequisiteFixture.placement_matches(
		world.can_place_building(PLAYER, &"building.dawnspire_sanctum", sanctum_pos, false), false, &"age_locked"),
		"own unique building age-locked in Outpost: %s" % str(world.can_place_building(PLAYER, &"building.dawnspire_sanctum", sanctum_pos, false)))
	assert_true(PrerequisiteFixture.placement_matches(
		world.can_place_building(PLAYER, &"building.forgehold", forge_pos, false), false, &"nation_locked"),
		"foreign unique building nation-locked: %s" % str(world.can_place_building(PLAYER, &"building.forgehold", forge_pos, false)))
	var early: Dictionary = world.request_build(PLAYER, workers, &"building.dawnspire_sanctum", sanctum_pos)
	assert_eq(early["reason"], &"age_locked")
	assert_eq(feedbacks[feedbacks.size() - 1], ["Requires Feudal Age.", true])
	var foreign_build: Dictionary = world.request_build(PLAYER, workers, &"building.forgehold", forge_pos)
	assert_eq(foreign_build["reason"], &"nation_locked")
	assert_eq(feedbacks[feedbacks.size() - 1], ["Not available to your nation.", true])
	assert_eq(world.get_player_resources(PLAYER), before, "rejected placements spend nothing")
	# Feudal: unique building + first unique unit unlock; second unit stays Castle-locked.
	_force_advance_age(world, PLAYER, 2)
	assert_eq(world.get_current_age(PLAYER), &"age.feudal")
	sanctum_pos = _find_open_position(world, PLAYER, &"building.dawnspire_sanctum", anchor)
	forge_pos = _find_open_position(world, PLAYER, &"building.barracks", anchor, [sanctum_pos])
	barracks_pos = _find_open_position(world, PLAYER, &"building.barracks", anchor, [sanctum_pos, forge_pos])
	assert_true(is_finite(sanctum_pos.x) and is_finite(forge_pos.x) and is_finite(barracks_pos.x), "Feudal unique/shared spots available")
	assert_true(world.is_building_unlocked(PLAYER, &"building.dawnspire_sanctum"), "sanctum unlocks in Feudal")
	assert_true(world.is_unit_unlocked(PLAYER, &"unit.dawnblade"), "dawnblade unlocks in Feudal")
	assert_false(world.is_unit_unlocked(PLAYER, &"unit.luminarch"))
	assert_eq(world.can_place_building(PLAYER, &"building.forgehold", forge_pos, false)["reason"], &"nation_locked")
	assert_true(bool(world.can_place_building(PLAYER, &"building.dawnspire_sanctum", sanctum_pos, false)["ok"]),
		"Feudal sanctum placement valid: %s" % str(world.can_place_building(PLAYER, &"building.dawnspire_sanctum", sanctum_pos, false)))
	var sanctum: BuildingEntity = world._spawn_building(PLAYER, &"building.dawnspire_sanctum", sanctum_pos, true) as BuildingEntity
	assert_not_null(sanctum)
	_top_up(world, PLAYER)
	var locked_unit: Dictionary = world.request_train(PLAYER, sanctum.entity_id, &"unit.luminarch")
	assert_eq(locked_unit, {"ok": false, "reason": &"age_locked"})
	assert_eq(feedbacks[feedbacks.size() - 1], ["Requires Castle Age.", true])
	var foreign_unit: Dictionary = world.request_train(PLAYER, sanctum.entity_id, &"unit.ironbreaker")
	assert_eq(foreign_unit, {"ok": false, "reason": &"cannot_train"})
	# A foreign-nation unique in a player-owned trainer is rejected by nation lock.
	var foreign_hold: BuildingEntity = world._spawn_building(PLAYER, &"building.forgehold", forge_pos, true) as BuildingEntity
	assert_not_null(foreign_hold)
	var nation_denied: Dictionary = world.request_train(PLAYER, foreign_hold.entity_id, &"unit.ironbreaker")
	assert_eq(nation_denied, {"ok": false, "reason": &"nation_locked"})
	assert_eq(feedbacks[feedbacks.size() - 1], ["Not available to your nation.", true])
	# Castle: second unique unit unlocks; shared content stays available throughout.
	_force_advance_age(world, PLAYER, 3)
	assert_eq(world.get_current_age(PLAYER), &"age.castle")
	assert_true(world.is_unit_unlocked(PLAYER, &"unit.luminarch"), "luminarch unlocks in Castle")
	_top_up(world, PLAYER)
	var luminarch_train: Dictionary = world.request_train(PLAYER, sanctum.entity_id, &"unit.luminarch")
	assert_true(bool(luminarch_train["ok"]), "Castle sanctum trains luminarch: %s" % str(luminarch_train))
	assert_true(world.is_building_unlocked(PLAYER, &"building.barracks"), "shared barracks unlocked in Castle")
	assert_true(world.is_unit_unlocked(PLAYER, &"unit.swordsman"), "shared swordsman unlocked in Castle")
	assert_true(bool(world.can_place_building(PLAYER, &"building.barracks", barracks_pos, false)["ok"]),
		"shared building remains placeable for the nation player")


func test_buildable_and_trainable_offers_per_player() -> void:
	var world: SkirmishWorld = await _create_world({
		PLAYER: &"nation.aurelith", ENEMY: &"nation.ironvale",
	})
	var global_ids: Array[StringName] = world.get_buildable_building_ids()
	var shared_buildable: Array[StringName] = []
	for building_id: StringName in global_ids:
		if NationRegistry.get_item_owner_nation(building_id) == null:
			shared_buildable.append(building_id)
	assert_eq(global_ids.size(), shared_buildable.size() + UNIQUE_BUILDINGS.size(),
		"global buildable = all shared buildable + 4 nation uniques")
	assert_true(shared_buildable.size() >= 21, "shared buildable roster kept (>= 21), got %d" % shared_buildable.size())
	for building_id: StringName in UNIQUE_BUILDINGS:
		assert_true(global_ids.has(building_id), "global buildable includes %s" % String(building_id))
	var player_offers: Array[StringName] = world.get_buildable_building_ids_for_player(PLAYER)
	var enemy_offers: Array[StringName] = world.get_buildable_building_ids_for_player(ENEMY)
	assert_eq(player_offers.size(), shared_buildable.size() + 1, "player buildable = shared + own unique")
	assert_eq(enemy_offers.size(), shared_buildable.size() + 1, "enemy buildable = shared + own unique")
	for shared_id: StringName in shared_buildable:
		assert_true(player_offers.has(shared_id), "player offer keeps shared %s" % String(shared_id))
		assert_true(enemy_offers.has(shared_id), "enemy offer keeps shared %s" % String(shared_id))
	assert_true(player_offers.has(&"building.dawnspire_sanctum"))
	assert_true(enemy_offers.has(&"building.forgehold"))
	for foreign: StringName in [&"building.forgehold", &"building.wardengrove_lodge", &"building.caravanserai"]:
		assert_false(player_offers.has(foreign), "player offer excludes %s" % String(foreign))
	for foreign: StringName in [&"building.dawnspire_sanctum", &"building.wardengrove_lodge", &"building.caravanserai"]:
		assert_false(enemy_offers.has(foreign), "enemy offer excludes %s" % String(foreign))
	for shared: StringName in [&"building.town_center", &"building.campfire", &"building.barracks", &"building.farm", &"building.monastery"]:
		assert_true(player_offers.has(shared) and enemy_offers.has(shared), "shared %s kept" % String(shared))
	assert_true(world.get_buildable_building_ids_for_player(0).is_empty())
	assert_true(world.get_buildable_building_ids_for_player(99).is_empty())
	# Trainable offers follow age gating and ownership.
	assert_eq(world.get_trainable_unit_ids_for_player(PLAYER, &"building.dawnspire_sanctum"), [] as Array[StringName])
	_force_advance_age(world, PLAYER, 2)
	assert_eq(world.get_trainable_unit_ids_for_player(PLAYER, &"building.dawnspire_sanctum"),
		[&"unit.dawnblade"] as Array[StringName])
	_force_advance_age(world, PLAYER, 3)
	assert_eq(world.get_trainable_unit_ids_for_player(PLAYER, &"building.dawnspire_sanctum"),
		[&"unit.dawnblade", &"unit.luminarch"] as Array[StringName])
	assert_eq(world.get_trainable_unit_ids_for_player(ENEMY, &"building.dawnspire_sanctum"), [] as Array[StringName])
	_force_advance_age(world, ENEMY, 2)
	assert_eq(world.get_trainable_unit_ids_for_player(ENEMY, &"building.forgehold"),
		[&"unit.ironbreaker"] as Array[StringName])
	_force_advance_age(world, ENEMY, 3)
	assert_eq(world.get_trainable_unit_ids_for_player(ENEMY, &"building.forgehold"),
		[&"unit.ironbreaker", &"unit.runebreaker"] as Array[StringName])
	assert_eq(world.get_trainable_unit_ids_for_player(99, &"building.forgehold"), [] as Array[StringName])
	# get_units_for_building filters by owner's unlocked age content.
	var sanctum: BuildingEntity = world._spawn_building(PLAYER, &"building.dawnspire_sanctum",
		_town_center(world, PLAYER).global_position + Vector3(5.0, 0.0, 5.0), true) as BuildingEntity
	assert_eq(world.get_units_for_building(sanctum.entity_id),
		[&"unit.dawnblade", &"unit.luminarch"] as Array[StringName])
	# Unlock-age resolution works for every nation-unique item.
	for raw_nation: Variant in NationRegistry.get_nation_definitions().values():
		var nation: NationDefinition = raw_nation as NationDefinition
		for item_id: StringName in nation.get_all_unique_ids():
			var unlock_age: AgeDefinition = world.get_unlocking_age_definition(item_id)
			assert_not_null(unlock_age, "unlock age resolves for %s" % String(item_id))
			if unlock_age != null:
				assert_eq(unlock_age.age_id, nation.get_unlock_age_id(item_id))
	# Unlocked lists contain shared content plus only the player's own uniques.
	var shared_castle: Dictionary = SkirmishContentRegistry.get_unlocked_ids_up_to(3)
	var player_units: Array[StringName] = world.get_unlocked_unit_ids(PLAYER)
	for foreign_unit: StringName in [&"unit.ironbreaker", &"unit.runebreaker", &"unit.thornstalker",
			&"unit.stagrider", &"unit.dune_lancer", &"unit.sandcaller"]:
		assert_false(player_units.has(foreign_unit), "player unlock list excludes %s" % String(foreign_unit))
	for own_unit: StringName in [&"unit.dawnblade", &"unit.luminarch"]:
		assert_true(player_units.has(own_unit))
		assert_false((shared_castle["units"] as Array).has(own_unit), "own unique is not in age lists")
	assert_eq(player_units.size(), (shared_castle["units"] as Array).size() + 2)
	var player_buildings: Array[StringName] = world.get_unlocked_building_ids(PLAYER)
	assert_true(player_buildings.has(&"building.dawnspire_sanctum"))
	assert_false(player_buildings.has(&"building.forgehold"))
	assert_eq(player_buildings.size(), (shared_castle["buildings"] as Array).size() + 1)


func test_unique_building_trains_exactly_its_two_units() -> void:
	var world: SkirmishWorld = await _create_world({PLAYER: &"nation.aurelith"})
	_force_advance_age(world, PLAYER, 3)
	var anchor: Vector3 = _town_center(world, PLAYER).global_position
	var sanctum: BuildingEntity = world._spawn_building(
		PLAYER, &"building.dawnspire_sanctum", anchor + Vector3(5.0, 0.0, 4.0), true
	) as BuildingEntity
	assert_not_null(sanctum)
	assert_eq(world.get_units_for_building(sanctum.entity_id),
		[&"unit.dawnblade", &"unit.luminarch"] as Array[StringName])
	_top_up(world, PLAYER)
	var before_blades: int = _count_units(world, PLAYER, &"unit.dawnblade")
	var before_luminarch: int = _count_units(world, PLAYER, &"unit.luminarch")
	assert_true(bool(world.request_train(PLAYER, sanctum.entity_id, &"unit.dawnblade")["ok"]))
	_simulate(world, 17.0)
	assert_eq(_count_units(world, PLAYER, &"unit.dawnblade"), before_blades + 1, "Dawnblade spawned")
	assert_true(bool(world.request_train(PLAYER, sanctum.entity_id, &"unit.luminarch")["ok"]))
	_simulate(world, 25.0)
	assert_eq(_count_units(world, PLAYER, &"unit.luminarch"), before_luminarch + 1, "Luminarch spawned")
	assert_eq(world.get_production_queue(sanctum.entity_id), [] as Array[StringName])
	# Every nation's unique building trains exactly that nation's two unique units.
	for raw_nation: Variant in NationRegistry.get_nation_definitions().values():
		var nation: NationDefinition = raw_nation as NationDefinition
		assert_eq(nation.unique_buildings.size(), 1)
		assert_eq(nation.unique_units.size(), 2)
		var trainer: BuildingDefinition = world.get_building_definition(nation.unique_buildings[0])
		assert_not_null(trainer)
		assert_eq(trainer.trains, nation.unique_units, "trains list of %s" % String(nation.nation_id))


func test_unit_modifiers_stats_and_outgoing_damage() -> void:
	var iron: SkirmishWorld = await _create_world({PLAYER: &"nation.ironvale", ENEMY: &"nation.thornwood"})
	var sword: UnitDefinition = iron.get_unit_definition(&"unit.swordsman")
	var archer: UnitDefinition = iron.get_unit_definition(&"unit.archer")
	var outrider: UnitDefinition = iron.get_unit_definition(&"unit.outrider")
	assert_not_null(sword)
	assert_not_null(archer)
	assert_not_null(outrider)
	assert_eq(outrider.role, &"cavalry")
	# Ironvale: +10% melee damage, -5% unit speed, neutral HP/ranged damage.
	assert_almost_eq(iron.get_nation_unit_max_health(PLAYER, sword), sword.max_health, 0.001)
	assert_almost_eq(iron.get_nation_unit_damage_multiplier(PLAYER, sword), 1.1, 0.0001)
	assert_almost_eq(iron.get_nation_unit_damage_multiplier(PLAYER, outrider), 1.1, 0.0001)
	assert_almost_eq(iron.get_nation_unit_damage_multiplier(PLAYER, archer), 1.0, 0.0001)
	assert_almost_eq(iron.get_nation_unit_speed_multiplier(PLAYER, sword), 0.95, 0.0001)
	assert_almost_eq(iron.get_nation_unit_speed_multiplier(PLAYER, outrider), 0.95, 0.0001)
	var player_pos: Vector3 = _town_center(iron, PLAYER).global_position
	var enemy_pos: Vector3 = _town_center(iron, ENEMY).global_position
	var iron_sword: SkirmishUnitEntity = iron._spawn_unit(PLAYER, &"unit.swordsman", player_pos + Vector3(4.0, 0.0, 0.0)) as SkirmishUnitEntity
	assert_not_null(iron_sword)
	assert_almost_eq(iron_sword.get_max_health(), sword.max_health, 0.001)
	assert_almost_eq(iron_sword.get_move_speed(), sword.move_speed * 0.95, 0.001)
	# Thornwood: +12% ranged damage only.
	assert_almost_eq(iron.get_nation_unit_damage_multiplier(ENEMY, archer), 1.12, 0.0001)
	assert_almost_eq(iron.get_nation_unit_damage_multiplier(ENEMY, sword), 1.0, 0.0001)
	assert_almost_eq(iron.get_nation_unit_speed_multiplier(ENEMY, sword), 1.0, 0.0001)
	assert_almost_eq(iron.get_nation_unit_max_health(ENEMY, archer), archer.max_health, 0.001)
	# Outgoing damage: Ironvale melee 20 -> 22.0; Thornwood ranged 20 -> 22.4.
	var thorn_sword: SkirmishUnitEntity = iron._spawn_unit(ENEMY, &"unit.swordsman", enemy_pos + Vector3(4.0, 0.0, 0.0)) as SkirmishUnitEntity
	var thorn_archer: SkirmishUnitEntity = iron._spawn_unit(ENEMY, &"unit.archer", enemy_pos + Vector3(5.0, 0.0, 2.0)) as SkirmishUnitEntity
	iron._apply_damage_to_entity(thorn_sword, 20.0, iron_sword)
	assert_almost_eq(thorn_sword.get_health(), sword.max_health - 22.0, 0.001, "Ironvale melee x1.1")
	var ranged_counter: Dictionary = CounterRules.get_counter_multiplier(thorn_archer.definition, iron_sword.definition)
	var expected_ranged_damage: float = 20.0 * 1.12 * float(ranged_counter.get("multiplier", 1.0))
	iron._apply_damage_to_entity(iron_sword, 20.0, thorn_archer)
	assert_almost_eq(iron_sword.get_health(), sword.max_health - expected_ranged_damage, 0.001, "Thornwood ranged x1.12 incl. counter tag")
	iron._apply_damage_to_entity(iron_sword, 10.0, null)
	assert_almost_eq(iron_sword.get_health(), sword.max_health - expected_ranged_damage - 10.0, 0.001, "non-unit damage is unscaled")
	# Dunescar: +15% cavalry speed only; Ironvale enemy keeps -5% speed.
	var dune: SkirmishWorld = await _create_world({PLAYER: &"nation.dunescar", ENEMY: &"nation.ironvale"})
	assert_almost_eq(dune.get_nation_unit_speed_multiplier(PLAYER, sword), 1.0, 0.0001)
	assert_almost_eq(dune.get_nation_unit_speed_multiplier(PLAYER, outrider), 1.15, 0.0001)
	assert_almost_eq(dune.get_nation_unit_damage_multiplier(PLAYER, sword), 1.0, 0.0001)
	assert_almost_eq(dune.get_nation_unit_max_health(PLAYER, sword), sword.max_health, 0.001)
	assert_almost_eq(dune.get_nation_unit_speed_multiplier(ENEMY, outrider), 0.95, 0.0001)
	var dune_pos: Vector3 = _town_center(dune, PLAYER).global_position
	var cav: SkirmishUnitEntity = dune._spawn_unit(PLAYER, &"unit.outrider", dune_pos + Vector3(4.0, 0.0, 0.0)) as SkirmishUnitEntity
	assert_not_null(cav)
	assert_almost_eq(cav.get_move_speed(), outrider.move_speed * 1.15, 0.001, "Dunescar cavalry speed")
	assert_almost_eq(cav.get_max_health(), outrider.max_health, 0.001)
	# Aurelith keeps neutral unit offense/speed/health.
	var aurelith: SkirmishWorld = await _create_world({PLAYER: &"nation.aurelith"})
	assert_almost_eq(aurelith.get_nation_unit_damage_multiplier(PLAYER, sword), 1.0, 0.0001)
	assert_almost_eq(aurelith.get_nation_unit_speed_multiplier(PLAYER, outrider), 1.0, 0.0001)
	assert_almost_eq(aurelith.get_nation_unit_max_health(PLAYER, sword), sword.max_health, 0.001)


func test_building_hp_modifiers_and_upgrade_completion() -> void:
	var cases: Array[Dictionary] = [
		{"id": &"nation.aurelith", "unique": &"building.dawnspire_sanctum"},
		{"id": &"nation.ironvale", "unique": &"building.forgehold"},
		{"id": &"nation.thornwood", "unique": &"building.wardengrove_lodge"},
		{"id": &"nation.dunescar", "unique": &"building.caravanserai"},
	]
	for entry: Dictionary in cases:
		var nation_id: StringName = entry["id"] as StringName
		var world: SkirmishWorld = await _create_world({PLAYER: nation_id})
		var player_pos: Vector3 = _town_center(world, PLAYER).global_position
		var enemy_pos: Vector3 = _town_center(world, ENEMY).global_position
		var shared: BuildingEntity = world._spawn_building(
			PLAYER, &"building.barracks", player_pos + Vector3(5.0, 0.0, 0.0), true
		) as BuildingEntity
		var unique_id: StringName = entry["unique"] as StringName
		var unique: BuildingEntity = world._spawn_building(
			PLAYER, unique_id, player_pos + Vector3(8.0, 0.0, 4.0), true
		) as BuildingEntity
		var enemy_shared: BuildingEntity = world._spawn_building(
			ENEMY, &"building.barracks", enemy_pos + Vector3(5.0, 0.0, 0.0), true
		) as BuildingEntity
		assert_not_null(shared)
		assert_not_null(unique)
		assert_not_null(enemy_shared)
		var shared_def: BuildingDefinition = world.get_building_definition(&"building.barracks")
		var unique_def: BuildingDefinition = world.get_building_definition(unique_id)
		var multiplier: float = world.get_nation_building_hp_multiplier(PLAYER)
		var enemy_multiplier: float = world.get_nation_building_hp_multiplier(ENEMY)
		assert_almost_eq(shared.get_max_health(), shared_def.max_health * multiplier, 0.001, "shared barracks HP %s" % String(nation_id))
		assert_almost_eq(unique.get_max_health(), unique_def.max_health * multiplier, 0.001, "unique HP %s" % String(nation_id))
		# Enemy defaults to Ironvale (+20% building HP) in every world.
		assert_almost_eq(enemy_shared.get_max_health(), shared_def.max_health * enemy_multiplier, 0.001)
	# Upgrade completion resolves target HP with the nation modifier.
	var iron: SkirmishWorld = await _create_world({PLAYER: &"nation.ironvale"})
	_force_advance_age(iron, PLAYER, 3)
	var farm: BuildingEntity = iron._spawn_building(
		PLAYER, &"building.farm", _town_center(iron, PLAYER).global_position + Vector3(5.0, 0.0, 0.0), true
	) as BuildingEntity
	assert_not_null(farm)
	var farm_def: BuildingDefinition = iron.get_building_definition(&"building.farm")
	var iron_multiplier: float = iron.get_nation_building_hp_multiplier(PLAYER)
	var castle_hp: float = float(iron.get_effects(PLAYER).get("building_health_multiplier", 1.0))
	assert_true(castle_hp > 1.0, "Castle age perk scales building health on top of the nation trait")
	assert_almost_eq(farm.get_max_health(), farm_def.max_health * iron_multiplier * castle_hp, 0.001)
	_top_up(iron, PLAYER)
	var mill_def: BuildingDefinition = iron.get_building_definition(&"building.mill")
	assert_not_null(mill_def)
	assert_true(bool(iron.request_upgrade_building(PLAYER, farm.entity_id).get("ok", false)))
	_simulate(iron, mill_def.build_time_seconds + 0.3)
	assert_eq(farm.definition.building_id, &"building.mill")
	assert_almost_eq(farm.get_max_health(), mill_def.max_health * iron_multiplier * castle_hp, 0.001, "mill upgrade HP keeps Ironvale +20%")
	assert_almost_eq(farm.get_health(), mill_def.max_health * iron_multiplier * castle_hp, 0.001)


func test_gold_and_food_income_modifiers() -> void:
	var world: SkirmishWorld = await _create_world({PLAYER: &"nation.aurelith", ENEMY: &"nation.ironvale"})
	assert_almost_eq(world.get_nation_gold_income_multiplier(PLAYER), 1.15, 0.0001)
	assert_almost_eq(world.get_nation_gold_income_multiplier(ENEMY), 0.9, 0.0001)
	assert_almost_eq(world.get_building_income_gold_per_second(&"building.market"), 0.25, 0.0001)
	var player_market: BuildingEntity = world._spawn_building(
		PLAYER, &"building.market", _town_center(world, PLAYER).global_position + Vector3(5.0, 0.0, 0.0), true
	) as BuildingEntity
	var enemy_market: BuildingEntity = world._spawn_building(
		ENEMY, &"building.market", _town_center(world, ENEMY).global_position + Vector3(5.0, 0.0, 0.0), true
	) as BuildingEntity
	assert_not_null(player_market)
	assert_not_null(enemy_market)
	# Trade network condition: Markets pay 0 without a living Trader or Merchant Cog.
	assert_almost_eq(world.get_player_gold_income_per_second(PLAYER), 0.0, 0.0001, "Market needs trade network")
	assert_almost_eq(world.get_player_gold_income_per_second(ENEMY), 0.0, 0.0001, "Enemy Market needs trade network")
	# Trader specialization activates the network and its +10% chain multiplies with the nation multiplier.
	var trader_def: WorkerSpecializationDefinition = world.get_worker_specialization_definition(&"worker.trader")
	assert_not_null(trader_def)
	var trader: SkirmishUnitEntity = world._spawn_unit(
		PLAYER, &"unit.worker", _town_center(world, PLAYER).global_position + Vector3(3.0, 0.0, 3.0)
	) as SkirmishUnitEntity
	assert_not_null(trader)
	assert_true(trader.apply_specialization(trader_def))
	var trader_mult: float = SkirmishTechBonuses.get_gold_income_multiplier(trader_def)
	assert_almost_eq(trader_mult, 1.1, 0.0001)
	var player_rate: float = 0.25 * trader_mult * 1.15
	var enemy_trader: SkirmishUnitEntity = world._spawn_unit(
		ENEMY, &"unit.worker", _town_center(world, ENEMY).global_position + Vector3(3.0, 0.0, 3.0)
	) as SkirmishUnitEntity
	assert_not_null(enemy_trader)
	assert_true(enemy_trader.apply_specialization(trader_def))
	var enemy_rate: float = 0.25 * trader_mult * 0.9
	assert_almost_eq(world.get_player_gold_income_per_second(PLAYER), player_rate, 0.0001)
	assert_almost_eq(world.get_player_gold_income_per_second(ENEMY), enemy_rate, 0.0001)
	_zero_resources(world, PLAYER)
	_zero_resources(world, ENEMY)
	_simulate(world, 20.0, 1.0)
	assert_eq(int(world.get_player_resources(PLAYER)["gold"]), int(floor(player_rate * 20.0)), "Aurelith active Market rate x 20 s")
	assert_eq(int(world.get_player_resources(ENEMY)["gold"]), int(floor(enemy_rate * 20.0)), "Ironvale active Market rate x 20 s")
	# Food income: Dunescar +15%, Aurelith neutral; Farms need an own completed Field in aura.
	var dune: SkirmishWorld = await _create_world({PLAYER: &"nation.dunescar", ENEMY: &"nation.aurelith"})
	assert_almost_eq(dune.get_nation_food_income_multiplier(PLAYER), 1.15, 0.0001)
	assert_almost_eq(dune.get_nation_food_income_multiplier(ENEMY), 1.0, 0.0001)
	var dune_farm: BuildingEntity = dune._spawn_building(PLAYER, &"building.farm",
		_town_center(dune, PLAYER).global_position + Vector3(5.0, 0.0, 0.0), true) as BuildingEntity
	var enemy_farm: BuildingEntity = dune._spawn_building(ENEMY, &"building.farm",
		_town_center(dune, ENEMY).global_position + Vector3(5.0, 0.0, 0.0), true) as BuildingEntity
	assert_not_null(dune_farm)
	assert_not_null(enemy_farm)
	assert_almost_eq(dune.get_player_food_income_per_second(PLAYER), 0.0, 0.0001, "Farm without Field pays 0")
	assert_not_null(dune._spawn_building(PLAYER, &"building.field",
		dune_farm.global_position + Vector3(2.0, 0.0, 0.0), true))
	assert_not_null(dune._spawn_building(ENEMY, &"building.field",
		enemy_farm.global_position + Vector3(2.0, 0.0, 0.0), true))
	var dune_rate: float = 0.35 * 1.15
	var aurelith_rate: float = 0.35
	assert_almost_eq(dune.get_player_food_income_per_second(PLAYER), dune_rate, 0.0001)
	assert_almost_eq(dune.get_player_food_income_per_second(ENEMY), aurelith_rate, 0.0001)
	_zero_resources(dune, PLAYER)
	_zero_resources(dune, ENEMY)
	_simulate(dune, 20.0, 1.0)
	var dune_food: int = int(dune.get_player_resources(PLAYER)["food"])
	var aurelith_food: int = int(dune.get_player_resources(ENEMY)["food"])
	assert_true(dune_food == int(floor(dune_rate * 20.0)) or dune_food == int(ceilf(dune_rate * 20.0)), "Dunescar active Farm rate x 20 s, got %d" % dune_food)
	assert_true(aurelith_food == 6 or aurelith_food == 7, "Aurelith active Farm rate x 20 s, got %d" % aurelith_food)
	assert_greater(float(dune_food), float(aurelith_food), "Dunescar +15% food income out-earns Aurelith")
	# Unique building income: Caravanserai 0.3 gold/s, needs a trade network.
	var caravan_world: SkirmishWorld = await _create_world({PLAYER: &"nation.dunescar"})
	assert_almost_eq(caravan_world.get_building_income_gold_per_second(&"building.caravanserai"), 0.3, 0.0001)
	var caravanserai: BuildingEntity = caravan_world._spawn_building(
		PLAYER, &"building.caravanserai", _town_center(caravan_world, PLAYER).global_position + Vector3(5.0, 0.0, 0.0), true
	) as BuildingEntity
	assert_not_null(caravanserai)
	assert_almost_eq(caravan_world.get_player_gold_income_per_second(PLAYER), 0.0, 0.0001, "Caravanserai needs trade network")
	var dune_trader_def: WorkerSpecializationDefinition = caravan_world.get_worker_specialization_definition(&"worker.trader")
	var dune_trader: SkirmishUnitEntity = caravan_world._spawn_unit(
		PLAYER, &"unit.worker", _town_center(caravan_world, PLAYER).global_position + Vector3(3.0, 0.0, 3.0)
	) as SkirmishUnitEntity
	assert_not_null(dune_trader)
	assert_true(dune_trader.apply_specialization(dune_trader_def))
	var caravan_rate: float = 0.3 * 1.1
	assert_almost_eq(caravan_world.get_player_gold_income_per_second(PLAYER), caravan_rate, 0.0001)
	_zero_resources(caravan_world, PLAYER)
	_simulate(caravan_world, 12.0, 1.0)
	assert_eq(int(caravan_world.get_player_resources(PLAYER)["gold"]), int(floor(caravan_rate * 12.0)), "Caravanserai active rate x 12 s")


func test_research_and_age_speed_modifiers() -> void:
	var world: SkirmishWorld = await _create_world({PLAYER: &"nation.aurelith", ENEMY: &"nation.dunescar"})
	assert_almost_eq(world.get_nation_research_speed_multiplier(PLAYER), 1.15, 0.0001)
	assert_almost_eq(world.get_nation_research_speed_multiplier(ENEMY), 0.9, 0.0001)
	# Agriculture is hosted by the Resource Camp: both players need one.
	world._spawn_building(PLAYER, &"building.resource_camp", _town_center(world, PLAYER).global_position + Vector3(4.0, 0.0, 0.0), true)
	world._spawn_building(ENEMY, &"building.resource_camp", _town_center(world, ENEMY).global_position + Vector3(4.0, 0.0, 0.0), true)
	_set_resources(world, PLAYER, 500, 0, 500, 500)
	_set_resources(world, ENEMY, 500, 0, 500, 500)
	assert_eq(world.request_research(PLAYER, &"tech.agriculture"), {"ok": true, "reason": &"ok"})
	assert_eq(world.request_research(ENEMY, &"tech.agriculture"), {"ok": true, "reason": &"ok"})
	var agriculture: TechnologyDefinition = world.get_technology_definition(&"tech.agriculture")
	assert_not_null(agriculture)
	var research_time: float = agriculture.research_time_seconds
	var sample_window: float = 5.0
	world.advance(sample_window)
	assert_almost_eq(world.get_research_progress(PLAYER), sample_window * 1.15 / research_time, 0.0001,
		"Aurelith research +15%")
	assert_almost_eq(world.get_research_progress(ENEMY), sample_window * 0.9 / research_time, 0.0001,
		"Dunescar research -10%")
	var research_player_finish: float = research_time / 1.15
	var research_enemy_finish: float = research_time / 0.9
	world.advance(research_player_finish - sample_window + 0.05)
	assert_eq(world.get_researched_technologies(PLAYER), [&"tech.agriculture"] as Array[StringName])
	assert_true(world.get_researched_technologies(ENEMY).is_empty())
	world.advance(research_enemy_finish - research_player_finish + 0.05)
	assert_eq(world.get_researched_technologies(ENEMY), [&"tech.agriculture"] as Array[StringName])
	# Age advance progress uses the same research_speed_multiplier per player.
	var age_world: SkirmishWorld = await _create_world({PLAYER: &"nation.aurelith", ENEMY: &"nation.dunescar"})
	var age_service: AgeService = age_world.get_age_service()
	var next_age: AgeDefinition = age_world.get_next_age_definition(PLAYER)
	assert_not_null(next_age)
	var completed: Array[StringName] = []
	for required_id: StringName in next_age.required_buildings:
		completed.append(required_id)
	assert_true(bool(age_service.start_advance(PLAYER, completed).get("ok", false)))
	assert_true(bool(age_service.start_advance(ENEMY, completed).get("ok", false)))
	var age_time: float = next_age.advance_time_seconds
	assert_greater(age_time, 5.0, "next age advance lasts longer than the sample window")
	age_world.advance(5.0)
	assert_almost_eq(age_world.get_age_advance_progress(PLAYER), 5.0 * 1.15 / age_time, 0.0001)
	assert_almost_eq(age_world.get_age_advance_progress(ENEMY), 5.0 * 0.9 / age_time, 0.0001)
	var player_finish: float = age_time / 1.15
	age_world.advance(player_finish - 5.0 + 0.05)
	assert_eq(age_world.get_current_age(PLAYER), next_age.age_id, "Aurelith finishes age advance first")
	assert_eq(age_world.get_current_age(ENEMY), &"age.outpost", "Dunescar still advancing")
	var enemy_finish: float = age_time / 0.9
	age_world.advance(enemy_finish - player_finish + 0.05)
	assert_eq(age_world.get_current_age(ENEMY), next_age.age_id, "Dunescar finishes later")


func _harvest_log_pile_for(world: SkirmishWorld, seconds: float) -> int:
	var anchor: Vector3 = _town_center(world, PLAYER).global_position
	var tree: ResourceNodeEntity = _nearest_tree(world, anchor)
	assert_not_null(tree, "tree near player camp")
	if tree == null:
		return 0
	var pile: ResourceNodeEntity = world.handle_tree_felled(tree)
	assert_not_null(pile, "log pile spawned")
	if pile == null:
		return 0
	var worker: SkirmishUnitEntity = world._spawn_unit(
		PLAYER, &"unit.worker", pile.global_position + Vector3(0.9, 0.0, 0.0)
	) as SkirmishUnitEntity
	assert_not_null(worker)
	if worker == null:
		return 0
	assert_true(world.request_gather(PLAYER, [worker.entity_id], pile.entity_id))
	_simulate(world, seconds)
	return worker.get_carried_amount()


func _harvest_stone_for(world: SkirmishWorld, seconds: float) -> int:
	var anchor: Vector3 = _town_center(world, PLAYER).global_position
	var node: ResourceNodeEntity = _nearest_node_of_kind(world, &"stone", anchor)
	assert_not_null(node, "stone node near player camp")
	if node == null:
		return 0
	var worker: SkirmishUnitEntity = world._spawn_unit(
		PLAYER, &"unit.worker", node.global_position + Vector3(0.9, 0.0, 0.0)
	) as SkirmishUnitEntity
	assert_not_null(worker)
	if worker == null:
		return 0
	assert_true(world.request_gather(PLAYER, [worker.entity_id], node.entity_id))
	_simulate(world, seconds)
	return worker.get_carried_amount()


func test_gather_rate_modifiers_with_real_harvesting() -> void:
	var thorn: SkirmishWorld = await _create_world({PLAYER: &"nation.thornwood"})
	var aurelith: SkirmishWorld = await _create_world({PLAYER: &"nation.aurelith"})
	assert_almost_eq(thorn.get_nation_gather_multiplier(PLAYER, &"wood"), 1.2, 0.0001)
	assert_almost_eq(aurelith.get_nation_gather_multiplier(PLAYER, &"wood"), 0.9, 0.0001)
	# Food-axis normalization: every food-yield kind resolves to food_gather_multiplier.
	for food_kind: StringName in [&"food", &"fish", &"meat", &"berry", &"sheep", &"deer", &"boar"]:
		assert_almost_eq(thorn.get_nation_gather_multiplier(PLAYER, food_kind),
			thorn.get_nation_gather_multiplier(PLAYER, &"food"), 0.0001, "kind %s uses food axis" % String(food_kind))
	assert_almost_eq(thorn.get_nation_gather_multiplier(PLAYER, &"stone"), 1.0, 0.0001)
	assert_almost_eq(thorn.get_nation_gather_multiplier(PLAYER, &"gold"), 1.0, 0.0001)
	var thorn_wood: int = _harvest_log_pile_for(thorn, 10.0)
	var aurelith_wood: int = _harvest_log_pile_for(aurelith, 10.0)
	assert_eq(thorn_wood, 9, "Thornwood worker carries 0.8 * 1.2 * 10 = 9 wood")
	assert_eq(aurelith_wood, 7, "Aurelith worker carries 0.8 * 0.9 * 10 = 7 wood")
	var iron: SkirmishWorld = await _create_world({PLAYER: &"nation.ironvale"})
	assert_almost_eq(iron.get_nation_gather_multiplier(PLAYER, &"stone"), 1.15, 0.0001)
	assert_almost_eq(iron.get_nation_gather_multiplier(PLAYER, &"wood"), 1.0, 0.0001)
	var iron_stone: int = _harvest_stone_for(iron, 10.0)
	var neutral_stone: int = _harvest_stone_for(aurelith, 10.0)
	assert_true(
		iron_stone > neutral_stone,
		"Ironvale +15%% stone gather out-harvests neutral in the same window (%d vs %d)" % [iron_stone, neutral_stone]
	)
	assert_true(neutral_stone > 0 and iron_stone <= 10, "stone cargo stays within worker carry capacity")


func test_two_worlds_with_different_nations_do_not_leak_state() -> void:
	var world_a: SkirmishWorld = await _create_world({
		PLAYER: &"nation.thornwood", ENEMY: &"nation.dunescar",
	})
	var world_b: SkirmishWorld = await _create_world({
		PLAYER: &"nation.ironvale", ENEMY: &"nation.aurelith",
	})
	assert_eq(world_a.get_player_nation_id(PLAYER), &"nation.thornwood")
	assert_eq(world_a.get_player_nation_id(ENEMY), &"nation.dunescar")
	assert_eq(world_b.get_player_nation_id(PLAYER), &"nation.ironvale")
	assert_eq(world_b.get_player_nation_id(ENEMY), &"nation.aurelith")
	assert_eq(world_a.get_player_resources(PLAYER), {"wood": 260, "stone": 100, "gold": 50, "food": 100})
	assert_eq(world_a.get_player_resources(ENEMY), {"wood": 200, "stone": 100, "gold": 50, "food": 150})
	assert_eq(world_b.get_player_resources(PLAYER), {"wood": 200, "stone": 150, "gold": 50, "food": 100})
	assert_eq(world_b.get_player_resources(ENEMY), {"wood": 200, "stone": 100, "gold": 100, "food": 100})
	assert_true(world_a.set_player_nation(PLAYER, &"nation.dunescar"))
	assert_eq(world_b.get_player_nation_id(PLAYER), &"nation.ironvale", "world B player nation unchanged")
	assert_eq(world_b.get_player_nation_id(ENEMY), &"nation.aurelith", "world B enemy nation unchanged")
	assert_almost_eq(world_b.get_nation_building_hp_multiplier(PLAYER), 1.2, 0.0001)
	assert_almost_eq(world_a.get_nation_building_hp_multiplier(PLAYER), 0.85, 0.0001)
	var a_barracks: BuildingEntity = world_a._spawn_building(PLAYER, &"building.barracks",
		_town_center(world_a, PLAYER).global_position + Vector3(5.0, 0.0, 0.0), true) as BuildingEntity
	var b_barracks: BuildingEntity = world_b._spawn_building(PLAYER, &"building.barracks",
		_town_center(world_b, PLAYER).global_position + Vector3(5.0, 0.0, 0.0), true) as BuildingEntity
	assert_not_null(a_barracks)
	assert_not_null(b_barracks)
	var shared_barracks_def: BuildingDefinition = world_a.get_building_definition(&"building.barracks")
	assert_almost_eq(a_barracks.get_max_health(), shared_barracks_def.max_health * 0.85, 0.001, "Dunescar world A x0.85")
	assert_almost_eq(b_barracks.get_max_health(), shared_barracks_def.max_health * 1.2, 0.001, "Ironvale world B x1.2")
	var archer: UnitDefinition = world_b.get_unit_definition(&"unit.archer")
	assert_almost_eq(world_b.get_nation_unit_damage_multiplier(ENEMY, archer), 1.0, 0.0001,
		"Aurelith enemy in world B has neutral ranged damage")
	assert_almost_eq(world_a.get_nation_unit_damage_multiplier(ENEMY, archer), 1.0, 0.0001,
		"Dunescar enemy in world A has neutral ranged damage")


func test_invalid_nation_inputs_and_legacy_shared_content() -> void:
	var world: SkirmishWorld = await _create_world({99: &"nation.aurelith", 0: &"nation.bogus"})
	assert_eq(world.get_player_nation_id(PLAYER), NationRegistry.get_default_player_nation_id())
	assert_eq(world.get_player_resources(PLAYER), BASE_RESOURCES, "invalid assignments stay neutral")
	assert_null(world.get_player_nation(0))
	assert_null(world.get_player_nation(99))
	assert_eq(world.get_player_nation_id(99), &"")
	assert_eq(world.get_player_nation_id(-1), &"")
	assert_almost_eq(float(world.get_nation_modifiers(99)["unit_speed_multiplier"]), 1.0, 0.0001)
	var sword: UnitDefinition = world.get_unit_definition(&"unit.swordsman")
	var barracks_def: BuildingDefinition = world.get_building_definition(&"building.barracks")
	assert_not_null(sword)
	assert_not_null(barracks_def)
	assert_almost_eq(world.get_nation_unit_max_health(99, sword), sword.max_health, 0.001)
	assert_almost_eq(world.get_nation_unit_damage_multiplier(99, sword), 1.0, 0.0001)
	assert_almost_eq(world.get_nation_unit_damage_multiplier(99, null), 1.0, 0.0001)
	assert_almost_eq(world.get_nation_unit_speed_multiplier(99, sword), 1.0, 0.0001)
	assert_almost_eq(world.get_nation_gather_multiplier(99, &"wood"), 1.0, 0.0001)
	assert_almost_eq(world.get_nation_gold_income_multiplier(99), 1.0, 0.0001)
	assert_almost_eq(world.get_nation_food_income_multiplier(99), 1.0, 0.0001)
	assert_almost_eq(world.get_nation_research_speed_multiplier(99), 1.0, 0.0001)
	assert_null(world.get_building_definition(&"building.nope"))
	assert_null(world.get_unit_definition(&"unit.nope"))
	assert_true(PrerequisiteFixture.placement_matches(
		world.can_place_building(PLAYER, &"building.nope", Vector3.ZERO, false), false, &"unknown_building"))
	# Shared legacy content stays available to every nation at every age.
	var king: SkirmishWorld = await _create_world({PLAYER: &"nation.ironvale"})
	var shared_units: Array = (SkirmishContentRegistry.get_unlocked_ids_up_to(4)["units"] as Array)
	var shared_buildings: Array = (SkirmishContentRegistry.get_unlocked_ids_up_to(4)["buildings"] as Array)
	_force_advance_age(king, PLAYER, 4)
	var offers: Array[StringName] = king.get_buildable_building_ids_for_player(PLAYER)
	for raw_building: Variant in shared_buildings:
		var building_id: StringName = StringName(raw_building)
		var building_def: BuildingDefinition = king.get_building_definition(building_id)
		if building_def != null and building_def.buildable:
			assert_true(offers.has(building_id), "shared buildable %s offered" % String(building_id))
	var unlocked_units: Array[StringName] = king.get_unlocked_unit_ids(PLAYER)
	for raw_unit: Variant in shared_units:
		var unit_id: StringName = StringName(raw_unit)
		assert_true(unlocked_units.has(unit_id), "shared unit %s unlocked at Imperial" % String(unit_id))
	for own_unique: StringName in [&"unit.ironbreaker", &"unit.runebreaker"]:
		assert_true(unlocked_units.has(own_unique))
		assert_true(king.get_unlocked_building_ids(PLAYER).has(&"building.forgehold"))
	for foreign_unique: StringName in UNIQUE_UNITS:
		if foreign_unique == &"unit.ironbreaker" or foreign_unique == &"unit.runebreaker":
			continue
		assert_false(unlocked_units.has(foreign_unique), "foreign %s stays locked" % String(foreign_unique))


func test_ironvale_ai_builds_forgehold_and_trains_ironbreaker() -> void:
	var max_ticks: int = 3000
	var world: SkirmishWorld = await _create_world({PLAYER: &"nation.aurelith", ENEMY: &"nation.ironvale"}, true)
	assert_eq(world.get_player_nation_id(ENEMY), &"nation.ironvale")
	_town_center(world, PLAYER).get_state().upgrade_max_health(10000000.0)
	var inventory: ResourceInventory = world.get_economy()[ENEMY] as ResourceInventory
	for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
		inventory.add(kind, 50000)
	# Dictionary cells are shared with the signal lambdas (scalars are copied).
	var clock: Dictionary = {"ticks": 0, "feudal": -1, "forgehold": -1, "ironbreaker": -1}
	world.building_completed.connect(func(building: BuildingEntity) -> void:
		if building.owner_player_id == ENEMY and building.definition != null:
			if building.definition.building_id == &"building.forgehold" and int(clock["forgehold"]) < 0:
				clock["forgehold"] = int(clock["ticks"])
			if building.definition.building_id == &"building.dawnspire_sanctum":
				fail("Ironvale AI must not build a foreign nation's unique building"))
	world.unit_trained.connect(func(unit: SkirmishUnitEntity) -> void:
		if unit.owner_player_id == ENEMY and unit.definition != null:
			if unit.definition.unit_id == &"unit.ironbreaker" and int(clock["ironbreaker"]) < 0:
				clock["ironbreaker"] = int(clock["ticks"])
			if UNIQUE_UNITS.has(unit.definition.unit_id) and not [&"unit.ironbreaker", &"unit.runebreaker"].has(unit.definition.unit_id):
				fail("Ironvale AI trained a foreign unique unit: %s" % String(unit.definition.unit_id)))
	var ticks: int = 0
	while ticks < max_ticks and not world.is_match_over():
		clock["ticks"] = ticks + 1
		world.advance(0.1)
		ticks += 1
		if int(clock["feudal"]) < 0 and world.get_current_age(ENEMY) == &"age.feudal":
			clock["feudal"] = ticks
		if int(clock["feudal"]) > 0 and int(clock["forgehold"]) > 0 and int(clock["ironbreaker"]) > 0:
			break
	var feudal_tick: int = int(clock["feudal"])
	var forgehold_tick: int = int(clock["forgehold"])
	var ironbreaker_tick: int = int(clock["ironbreaker"])
	assert_greater(float(feudal_tick), 0.0, "Ironvale AI reached Feudal")
	assert_less_equal(float(feudal_tick) * 0.1, 120.0, "Feudal within 120s")
	assert_greater(float(forgehold_tick), 0.0, "Ironvale AI completed Forgehold, ticks=%d" % ticks)
	assert_greater(float(ironbreaker_tick), 0.0, "Ironvale AI trained Ironbreaker, ticks=%d" % ticks)
	assert_true(ticks < max_ticks, "AI milestones reached within 300s")
	assert_false(world.is_match_over(), "bounded AI run stays live")
	assert_not_null(_first_building(world, ENEMY, &"building.forgehold"))
	assert_true(_count_units(world, ENEMY, &"unit.ironbreaker") >= 1, "Ironbreaker alive in AI army")
	# Determinism: replaying the same ticks yields identical buildings/units/resources.
	var first_summary: Dictionary = _ai_summary(world)
	var world2: SkirmishWorld = await _create_world({PLAYER: &"nation.aurelith", ENEMY: &"nation.ironvale"}, true)
	_town_center(world2, PLAYER).get_state().upgrade_max_health(10000000.0)
	var inventory2: ResourceInventory = world2.get_economy()[ENEMY] as ResourceInventory
	for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
		inventory2.add(kind, 50000)
	for _tick: int in range(ticks):
		world2.advance(0.1)
	assert_eq(_ai_summary(world2), first_summary, "Ironvale AI run is deterministic")


func _ai_summary(world: SkirmishWorld) -> Dictionary:
	var building_ids: Array[StringName] = []
	for building: BuildingEntity in world.get_buildings(ENEMY):
		if building.definition != null:
			building_ids.append(building.definition.building_id)
	building_ids.sort()
	var unit_ids: Array[StringName] = []
	for unit: SkirmishUnitEntity in world.get_units(ENEMY):
		if unit.definition != null:
			unit_ids.append(unit.definition.unit_id)
	unit_ids.sort()
	return {
		"age": world.get_current_age(ENEMY),
		"researched": world.get_researched_technologies(ENEMY),
		"units": unit_ids,
		"buildings": building_ids,
		"resources": world.get_player_resources(ENEMY),
	}
