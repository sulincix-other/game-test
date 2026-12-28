extends "res://tests/framework/test_case.gd"
## AI naval playability across map sizes/seeds and non-ocean water archetypes:
## - sea archipelago AI crossing (Dock -> transport -> embark -> sail -> land ->
##   resume attacks) on duel/four/six sizes and multiple deterministic seeds;
## - non-ocean water maps (ponds / marshlands): AI Dock, fishing boat, warship
##   production and naval combat against a hostile ship.
## Uses a lightweight headless map stub (SkirmishWorld only reads definition
## queries), keeping the full scenario deterministic and fast.

const PLAYER: int = 1
const ENEMY: int = 2
const TRANSPORT_ID: StringName = &"unit.transport_ship"

class FastMap extends TestValleyMap:
	func _ready() -> void:
		pass


func _create_world(
	type_id: StringName, size_id: StringName, seed_value: int,
	starting_age: StringName, profile_id: StringName
) -> SkirmishWorld:
	var definition: MapDefinition = MapGenerator.generate_for_match(
		seed_value, size_id, 2, null, type_id
	)
	var map := FastMap.new()
	map.definition = definition
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "AiNavalFlowWorld"
	world.set_meta(&"fast_map", map)
	add_root_node(world)
	world.configure(map, {}, {"starting_age_id": String(starting_age)}, null, profile_id)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _free_world(world: SkirmishWorld) -> void:
	var map_node: Node = world.get_meta(&"fast_map") as Node
	world.queue_free()
	if map_node != null and is_instance_valid(map_node):
		map_node.queue_free()
	await get_scene_tree().process_frame


func _town_center(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _assert_ai_sea_crossing(size_id: StringName, seed_value: int) -> void:
	var label: String = "sea/%s/seed=%d" % [String(size_id), seed_value]
	var world: SkirmishWorld = await _create_world(
		&"sea", size_id, seed_value, &"age.feudal", &"ai_profile.aggressive_rusher"
	)
	var definition: MapDefinition = world.get_map_definition()
	assert_true(definition.has_ocean(), "%s uses ocean islands" % label)
	var player_tc: BuildingEntity = _town_center(world, PLAYER)
	var enemy_tc: BuildingEntity = _town_center(world, ENEMY)
	assert_not_null(player_tc, "%s player TC exists" % label)
	assert_not_null(enemy_tc, "%s enemy TC exists" % label)
	if player_tc == null or enemy_tc == null:
		await _free_world(world)
		return
	var target_island: int = AiTacticsRules.island_index_at(definition, player_tc.global_position)
	var home_island: int = AiTacticsRules.island_index_at(definition, enemy_tc.global_position)
	assert_true(target_island >= 0 and home_island >= 0 and target_island != home_island,
		"%s spawns HQ on separate islands (%d vs %d)" % [label, home_island, target_island])
	for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
		world.deposit_resource(ENEMY, kind, 3000)
	var fighters: Array[SkirmishUnitEntity] = []
	for index: int in range(5):
		var angle: float = TAU * float(index) / 5.0
		var spot := Vector3(
			enemy_tc.global_position.x + cos(angle) * 3.6, 0.0,
			enemy_tc.global_position.z + sin(angle) * 3.6
		)
		var unit: SkirmishUnitEntity = world._spawn_unit(ENEMY, &"unit.militia", spot) as SkirmishUnitEntity
		if unit != null:
			fighters.append(unit)
	assert_eq(fighters.size(), 5, "%s five AI fighters ready" % label)
	var defender: SkirmishUnitEntity = world._spawn_unit(
		PLAYER, &"unit.militia", player_tc.global_position + Vector3(3.6, 0.0, 0.0)
	) as SkirmishUnitEntity
	assert_not_null(defender, "%s defender on enemy island" % label)
	if defender == null:
		await _free_world(world)
		return
	var defender_health: float = defender.get_health()
	world.set_ai_enabled(true)
	var ai: SkirmishAiController = world.get_ai_controller(ENEMY)
	assert_not_null(ai, "%s AI controller exists" % label)
	if ai == null:
		await _free_world(world)
		return
	assert_eq(ai.get_profile().max_ships, 0, "%s crossing overrides max_ships=0" % label)
	var saw_dock: bool = false
	var saw_transport: bool = false
	var saw_embarked: bool = false
	var saw_landed: bool = false
	var ship_stayed_on_water: bool = true
	var target_damaged: bool = false
	var landed_attacker: bool = false
	var elapsed: float = 0.0
	while elapsed < 230.0 and not world.is_match_over():
		world.advance(0.1)
		elapsed += 0.1
		if not saw_dock:
			for building: BuildingEntity in world.get_buildings(ENEMY):
				if (
					building.is_constructed() and building.definition != null
					and (building.definition.building_id == &"building.dock"
						or building.definition.building_id == &"building.shipyard")
				):
					saw_dock = true
					break
		for unit: SkirmishUnitEntity in world.get_units(ENEMY):
			if not unit.is_alive() or unit.definition == null:
				continue
			if unit.definition.unit_id == TRANSPORT_ID:
				saw_transport = true
				if not world.is_naval_water_position(unit.global_position.x, unit.global_position.z, 0.5):
					ship_stayed_on_water = false
				if world.get_ship_passenger_count(unit.entity_id) > 0:
					saw_embarked = true
			if unit.is_worker() or unit.is_naval() or world.is_hero_unit(unit):
				continue
			if AiTacticsRules.island_index_at(definition, unit.global_position) == target_island:
				saw_landed = true
				if unit.get_task() == SkirmishUnitEntity.TASK_ATTACK:
					landed_attacker = true
		if defender.is_alive() and defender.get_health() < defender_health - 0.01:
			target_damaged = true
		if saw_dock and saw_transport and saw_embarked and saw_landed and (target_damaged or landed_attacker):
			break
	assert_true(saw_dock, "%s AI builds Dock on its shore (t=%.1f)" % [label, elapsed])
	assert_true(saw_transport, "%s AI trains transport despite max_ships=0" % label)
	assert_true(saw_embarked, "%s AI fighters embark at shore" % label)
	assert_true(saw_landed, "%s AI fighters land on the enemy island" % label)
	assert_true(ship_stayed_on_water, "%s transport stays on navigable water" % label)
	assert_true(target_damaged or landed_attacker, "%s landed squad resumes attacks (t=%.1f)" % [label, elapsed])
	await _free_world(world)


func test_sea_ai_crossing_across_sizes_and_seeds() -> void:
	# Existing test_ai_island_crossing covers sea/duel seed 317; add larger
	# sizes and a different seed while keeping the suite fast.
	for combo: Array in [[&"four", 317], [&"six", 4]]:
		await _assert_ai_sea_crossing(combo[0] as StringName, int(combo[1]))


func _assert_ai_water_flow(type_id: StringName, size_id: StringName, seed_value: int) -> void:
	var label: String = "%s/%s/seed=%d" % [String(type_id), String(size_id), seed_value]
	var world: SkirmishWorld = await _create_world(
		type_id, size_id, seed_value, &"age.imperial", &"ai_profile.naval_dominator"
	)
	for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
		world.deposit_resource(ENEMY, kind, 3000)
	world.set_ai_enabled(true)
	var saw_dock: bool = false
	var saw_boat: bool = false
	var saw_warship: bool = false
	var saw_attack: bool = false
	var enemy_ship: SkirmishUnitEntity = null
	var enemy_health: float = 0.0
	var elapsed: float = 0.0
	while elapsed < 130.0 and not world.is_match_over():
		world.advance(0.1)
		elapsed += 0.1
		for building: BuildingEntity in world.get_buildings(ENEMY):
			if (
				building.definition != null and building.definition.building_id == &"building.dock"
				and building.is_constructed()
			):
				saw_dock = true
				break
		for unit: SkirmishUnitEntity in world.get_units(ENEMY):
			if not unit.is_alive() or unit.definition == null:
				continue
			if unit.definition.unit_id == &"unit.fishing_boat":
				saw_boat = true
			if unit.definition.unit_id == &"unit.war_galley":
				saw_warship = true
				if enemy_ship == null:
					for offset: Vector3 in [
						Vector3(1.5, 0.0, 0.0), Vector3(-1.5, 0.0, 0.0),
						Vector3(0.0, 0.0, 1.5), Vector3(0.0, 0.0, -1.5),
					]:
						var spot: Vector3 = unit.global_position + offset
						if not world.is_naval_water_position(spot.x, spot.z, 0.1):
							continue
						enemy_ship = world._spawn_unit(
							PLAYER, &"unit.war_galley", spot
						) as SkirmishUnitEntity
						if enemy_ship != null:
							enemy_health = enemy_ship.get_health()
							break
			if enemy_ship != null and enemy_ship.is_alive() and enemy_ship.get_health() < enemy_health - 0.01:
				saw_attack = true
		if saw_dock and saw_boat and saw_warship and saw_attack:
			break
	var ai: SkirmishAiController = world.get_ai_controller(ENEMY)
	assert_not_null(ai, "%s AI controller exists" % label)
	assert_true(saw_dock, "%s AI builds Dock on water shoreline (t=%.1f)" % [label, elapsed])
	assert_true(saw_boat, "%s AI trains fishing boat" % label)
	assert_true(saw_warship, "%s AI trains warship" % label)
	assert_true(saw_attack, "%s AI warship attacks hostile ship (t=%.1f)" % [label, elapsed])
	await _free_world(world)


func test_ai_naval_flow_on_ponds_and_marshlands() -> void:
	await _assert_ai_water_flow(&"ponds", &"duel", 317)
	await _assert_ai_water_flow(&"marshlands", &"four", 4)
