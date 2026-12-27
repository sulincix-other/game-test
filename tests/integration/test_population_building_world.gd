extends "res://tests/framework/test_case.gd"
## Integration contract for the population building "House" in SkirmishWorld:
## worker-built completion (+10 cap only once constructed), cost atomicity,
## stacking and destruction, unlocking training at the cap, and the deterministic
## bounded AI rule near the population cap.

const PLAYER: int = 1
const ENEMY: int = 2
const STEP: float = 0.1
const HOUSE_ID: StringName = &"building.house"
const TC_ID: StringName = &"building.town_center"


func _create_world(ai_enabled: bool = false) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "PopulationBuildingWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(ai_enabled)
	world.start_match()
	world.set_physics_process(false)
	return world


func _ids(values: Array) -> Array[int]:
	var result: Array[int] = []
	for value: Variant in values:
		result.append(int(value))
	return result


func _advance(world: SkirmishWorld, seconds: float) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		var slice: float = minf(STEP, remaining)
		world.advance(slice)
		remaining -= slice


func _town_center(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == TC_ID:
			return building
	return null


func _buildings_of(world: SkirmishWorld, player_id: int, building_id: StringName) -> Array[BuildingEntity]:
	var result: Array[BuildingEntity] = []
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == building_id:
			result.append(building)
	return result


func _workers(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker():
			result.append(unit)
	return result


func _top_up(world: SkirmishWorld, player_id: int) -> void:
	var inventory: ResourceInventory = world.get_economy()[player_id] as ResourceInventory
	if inventory == null:
		return
	inventory.add(&"wood", 5000)
	inventory.add(&"stone", 5000)
	inventory.add(&"gold", 5000)
	inventory.add(&"food", 5000)


func _find_open_position(
	world: SkirmishWorld, player_id: int, building_id: StringName, center: Vector3
) -> Vector3:
	for ring: int in range(1, 18):
		for slot: int in range(16):
			var angle: float = TAU * float(slot) / 16.0
			var radius: float = 1.5 * float(ring)
			var candidate := Vector3(center.x + cos(angle) * radius, 0.0, center.z + sin(angle) * radius)
			if bool(world.can_place_building(player_id, building_id, candidate, false)["ok"]):
				return candidate
	return Vector3(INF, 0.0, 0.0)


## Builds one House through the real worker construction flow and advances
## until the site is finished. Returns the completed building (or null).
func _complete_house(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	var tc: BuildingEntity = _town_center(world, player_id)
	if tc == null:
		return null
	var position: Vector3 = _find_open_position(world, player_id, HOUSE_ID, tc.global_position)
	assert_true(is_finite(position.x), "open position exists for House")
	if not is_finite(position.x):
		return null
	var result: Dictionary = world.request_build(
		player_id, _ids(_worker_ids(world, player_id)), HOUSE_ID, position
	)
	assert_true(bool(result["ok"]), "request_build House: %s" % str(result))
	if not bool(result["ok"]):
		return null
	var building: BuildingEntity = result["building"] as BuildingEntity
	var guard: int = 0
	while building != null and is_instance_valid(building) and not building.is_constructed() and guard < 1500:
		world.advance(STEP)
		guard += 1
	return building


func _worker_ids(world: SkirmishWorld, player_id: int) -> Array:
	var ids: Array = []
	for worker: SkirmishUnitEntity in _workers(world, player_id):
		ids.append(worker.entity_id)
	return ids


func _spawn_ring_units(
	world: SkirmishWorld, player_id: int, anchor: Vector3, count: int, unit_id: StringName = &"unit.militia"
) -> void:
	for index: int in range(count):
		var angle: float = TAU * float(index) / float(maxi(count, 1))
		var radius: float = 2.8 + 0.12 * float(index % 7)
		var spot := Vector3(anchor.x + cos(angle) * radius, 0.0, anchor.z + sin(angle) * radius)
		var unit: SkirmishUnitEntity = world._spawn_unit(player_id, unit_id, spot)
		assert_not_null(unit, "spawned extra unit %d for player %d" % [index, player_id])


func test_house_build_raises_population_cap_only_when_constructed_and_stacks() -> void:
	var world: SkirmishWorld = await _create_world()
	assert_eq(world.get_population(PLAYER), {"used": 3, "cap": 15}, "starting Town Center gives 15 cap")
	var tc: BuildingEntity = _town_center(world, PLAYER)
	assert_not_null(tc, "player Town Center present")
	if tc == null:
		return
	var buildable: Array[StringName] = world.get_buildable_building_ids_for_player(PLAYER)
	assert_true(buildable.has(HOUSE_ID), "House is offered in the player's build menu")
	assert_eq(buildable.find(HOUSE_ID), 2, "House is the third build tile (after Town Center and Campfire)")
	assert_true(world.is_building_unlocked(PLAYER, HOUSE_ID), "House is unlocked in Outpost")
	assert_true(world.has_building_prerequisites(PLAYER, HOUSE_ID), "starting Town Center satisfies House prerequisite")
	assert_true(world.get_building_role_summary(HOUSE_ID).contains("population cap"), "world exposes the House role summary from data")
	assert_eq(world.get_building_prerequisites(HOUSE_ID), [TC_ID] as Array[StringName])
	# Cost gating: 39 wood is rejected without side effects, 40 wood is accepted.
	var inventory: ResourceInventory = world.get_economy()[PLAYER] as ResourceInventory
	assert_not_null(inventory)
	if inventory == null:
		return
	var wood_before: int = inventory.get_amount(&"wood")
	assert_eq(wood_before, 200, "starting wood stock")
	var position: Vector3 = _find_open_position(world, PLAYER, HOUSE_ID, tc.global_position)
	assert_true(is_finite(position.x), "open position exists for House")
	if not is_finite(position.x):
		return
	assert_true(inventory.spend_cost({"wood": wood_before - 39}), "drain wood down to 39")
	var rejected_check: Dictionary = world.can_place_building(PLAYER, HOUSE_ID, position, true)
	assert_false(bool(rejected_check["ok"]), "39 wood cannot afford a 40-wood House")
	assert_eq(StringName(String(rejected_check["reason"])), &"not_enough_resources")
	assert_eq(world.get_player_resources(PLAYER)["wood"], 39, "rejected check spends nothing")
	inventory.add(&"wood", 1)
	assert_true(bool(world.can_place_building(PLAYER, HOUSE_ID, position, true)["ok"]), "40 wood affords the House")
	# Place the site: cost is deducted once, construction starts unfinished.
	var result: Dictionary = world.request_build(PLAYER, _ids(_worker_ids(world, PLAYER)), HOUSE_ID, position)
	assert_true(bool(result["ok"]), "request_build House accepted: %s" % str(result))
	if not bool(result["ok"]):
		return
	var house: BuildingEntity = result["building"] as BuildingEntity
	assert_not_null(house, "construction site spawned")
	if house == null:
		return
	assert_eq(house.definition.building_id, HOUSE_ID)
	assert_eq(world.get_player_resources(PLAYER)["wood"], 0, "40 wood deducted atomically on placement")
	assert_false(house.is_constructed(), "House site starts unfinished")
	_advance(world, 1.0)
	assert_false(house.is_constructed(), "10 s build time keeps the House unfinished after 1 s")
	assert_eq(world.get_population(PLAYER), {"used": 3, "cap": 15}, "unfinished House site adds no population cap")
	_advance(world, 30.0)
	assert_true(house.is_alive(), "House survives construction")
	assert_true(house.is_constructed(), "workers finish the House")
	assert_almost_eq(house.get_max_health(), 220.0, 0.001, "House max health is 220")
	assert_eq(world.get_population(PLAYER), {"used": 3, "cap": 25}, "completed House raises the cap 15 -> 25")
	# A second and third House stack (+10 each), with no per-type cap.
	_top_up(world, PLAYER)
	var second: BuildingEntity = _complete_house(world, PLAYER)
	assert_not_null(second, "second House completes")
	assert_eq(world.get_population(PLAYER), {"used": 3, "cap": 35}, "two Houses give +20 cap")
	var third: BuildingEntity = _complete_house(world, PLAYER)
	assert_not_null(third, "third House completes")
	assert_eq(world.get_population(PLAYER), {"used": 3, "cap": 45}, "three Houses give +30 cap")
	assert_eq(_buildings_of(world, PLAYER, HOUSE_ID).size(), 3, "three alive Houses exist")
	# Losing a House removes only its own +10 bonus; used stays unchanged.
	if second != null:
		second.get_state().apply_damage(second.get_max_health())
		assert_false(second.is_alive(), "destroyed House is no longer alive")
		assert_eq(world.get_population(PLAYER), {"used": 3, "cap": 35}, "destroying one House removes its +10 cap")
		assert_eq(_buildings_of(world, PLAYER, HOUSE_ID).size(), 2, "two Houses remain after one is destroyed")


func test_house_unlocks_training_when_population_cap_is_reached() -> void:
	var world: SkirmishWorld = await _create_world()
	var tc: BuildingEntity = _town_center(world, PLAYER)
	assert_not_null(tc, "player Town Center present")
	if tc == null:
		return
	_top_up(world, PLAYER)
	var pop_before: Dictionary = world.get_population(PLAYER)
	var cap: int = int(pop_before["cap"])
	var missing: int = cap - int(pop_before["used"])
	_spawn_ring_units(world, PLAYER, tc.global_position, missing)
	assert_eq(world.get_population(PLAYER), {"used": 15, "cap": 15}, "player is at the 15 population cap")
	assert_eq(world.request_train(PLAYER, tc.entity_id, &"unit.worker"), {"ok": false, "reason": &"population_cap"}, "training is blocked at the cap")
	# One completed House raises the cap and immediately unlocks training.
	var house_spot: Vector3 = _find_open_position(world, PLAYER, HOUSE_ID, tc.global_position)
	assert_true(is_finite(house_spot.x), "open spot for completed House")
	if not is_finite(house_spot.x):
		return
	var house: BuildingEntity = world._spawn_building(PLAYER, HOUSE_ID, house_spot, true)
	assert_not_null(house, "completed House spawned")
	if house == null:
		return
	assert_eq(world.get_population(PLAYER), {"used": 15, "cap": 25}, "House raises cap 15 -> 25")
	var trained: Dictionary = world.request_train(PLAYER, tc.entity_id, &"unit.worker")
	assert_eq(trained, {"ok": true, "reason": &"ok"}, "training is accepted once the House raises the cap")
	var guard: int = 0
	while int(world.get_population(PLAYER)["used"]) < 16 and guard < 400:
		world.advance(STEP)
		guard += 1
	assert_eq(world.get_population(PLAYER), {"used": 16, "cap": 25}, "trained unit spawns within the expanded cap")


func test_house_ai_builds_when_near_cap_and_respects_bound() -> void:
	# Baseline: far from the cap the AI never starts a House.
	var calm_world: SkirmishWorld = await _create_world(true)
	_advance(calm_world, 3.0)
	assert_eq(_buildings_of(calm_world, ENEMY, HOUSE_ID).size(), 0, "AI ignores Houses while far from its population cap")
	# Near the cap (used + 4 >= cap) the AI places one House site on its first decision.
	var world: SkirmishWorld = await _create_world(true)
	var enemy_tc: BuildingEntity = _town_center(world, ENEMY)
	assert_not_null(enemy_tc, "enemy AI Town Center present")
	if enemy_tc == null:
		return
	_spawn_ring_units(world, ENEMY, enemy_tc.global_position, 9)
	assert_eq(world.get_population(ENEMY), {"used": 12, "cap": 15}, "AI is within 4 of its cap")
	_advance(world, 1.0)
	assert_eq(_buildings_of(world, ENEMY, HOUSE_ID).size(), 0, "AI respects its opening delay")
	_advance(world, 2.0)
	var houses: Array[BuildingEntity] = _buildings_of(world, ENEMY, HOUSE_ID)
	assert_eq(houses.size(), 1, "AI starts a House when near its population cap")
	if houses.size() == 1:
		assert_false(houses[0].is_constructed(), "AI House starts as a construction site")
	_advance(world, 30.0)
	assert_eq(houses.size(), 1, "AI does not spam Houses after starting one")
	if houses.size() == 1:
		assert_true(houses[0].is_constructed(), "AI worker completes the House")
		assert_true(houses[0].is_alive(), "AI House stays alive")
	var ai_pop: Dictionary = world.get_population(ENEMY)
	assert_eq(int(ai_pop["cap"]), 25, "completed AI House raises the AI cap 15 -> 25")
	assert_true(int(ai_pop["used"]) >= 12, "AI keeps its existing units while using the new cap")
	# Bounded: at four Houses the AI never starts a fifth even when pop-capped.
	var capped_world: SkirmishWorld = await _create_world(true)
	var capped_tc: BuildingEntity = _town_center(capped_world, ENEMY)
	assert_not_null(capped_tc, "bounded test Town Center present")
	if capped_tc == null:
		return
	for index: int in range(4):
		var spot: Vector3 = _find_open_position(capped_world, ENEMY, HOUSE_ID, capped_tc.global_position)
		assert_true(is_finite(spot.x), "open spot for AI House %d" % index)
		if not is_finite(spot.x):
			return
		var placed: BuildingEntity = capped_world._spawn_building(ENEMY, HOUSE_ID, spot, true)
		assert_not_null(placed, "AI House %d spawned" % index)
	_spawn_ring_units(capped_world, ENEMY, capped_tc.global_position, 48)
	assert_eq(capped_world.get_population(ENEMY), {"used": 51, "cap": 55}, "AI is within 4 of its 55 cap")
	_advance(capped_world, 3.0)
	assert_eq(_buildings_of(capped_world, ENEMY, HOUSE_ID).size(), 4, "AI House count stays bounded at four")
	# Unaffordable House: the AI falls through without stalling, then builds one once affordable.
	var broke_world: SkirmishWorld = await _create_world(true)
	var broke_tc: BuildingEntity = _town_center(broke_world, ENEMY)
	assert_not_null(broke_tc, "unaffordable test Town Center present")
	if broke_tc == null:
		return
	_spawn_ring_units(broke_world, ENEMY, broke_tc.global_position, 9)
	var enemy_inventory: ResourceInventory = broke_world.get_economy()[ENEMY] as ResourceInventory
	assert_not_null(enemy_inventory)
	if enemy_inventory == null:
		return
	var enemy_wood: int = enemy_inventory.get_amount(&"wood")
	assert_true(enemy_inventory.spend_cost({"wood": enemy_wood}), "drain AI wood to 0")
	_advance(broke_world, 3.0)
	assert_eq(_buildings_of(broke_world, ENEMY, HOUSE_ID).size(), 0, "AI cannot start a House without 40 wood")
	enemy_inventory.add(&"wood", 200)
	_advance(broke_world, 2.5)
	assert_eq(_buildings_of(broke_world, ENEMY, HOUSE_ID).size(), 1, "AI resumes and starts the House once it can afford one")
