extends "res://tests/framework/test_case.gd"
## Island/sea AI crossing: on a sea map with the enemy HQ on another island the
## AI builds a Dock, trains a transport ship (even with profile max_ships=0),
## embarks land fighters at its shore, ferries them across, lands them on the
## enemy island and resumes normal attacks against an enemy unit there.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const PLAYER: int = 1
const ENEMY: int = 2
const TRANSPORT_ID: StringName = &"unit.transport_ship"


func _create_sea_world() -> SkirmishWorld:
	var map_scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var definition: MapDefinition = MapGenerator.generate_for_match(317, &"duel", 2, null, &"sea")
	assert_eq(definition.map_type_id, &"sea")
	map.rebuild_for_definition(definition)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "AiIslandCrossingWorld"
	add_root_node(world)
	world.configure(map, {}, {}, null, &"ai_profile.aggressive_rusher")
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _advance(world: SkirmishWorld, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice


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
		assert_true(bool(result.get("ok", false)), "force age start: %s" % str(result))
		if not bool(result.get("ok", false)):
			return
		_advance(world, next_age.advance_time_seconds + 0.2)


func _town_center(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func test_sea_map_ai_builds_transport_embarks_lands_and_attacks_enemy_island() -> void:
	var world: SkirmishWorld = await _create_sea_world()
	var definition: MapDefinition = world.get_map_definition()
	assert_not_null(definition)
	if definition == null:
		return
	assert_true(definition.has_ocean(), "sea map uses ocean islands")
	var player_tc: BuildingEntity = _town_center(world, PLAYER)
	var enemy_tc: BuildingEntity = _town_center(world, ENEMY)
	assert_not_null(player_tc)
	assert_not_null(enemy_tc)
	if player_tc == null or enemy_tc == null:
		return
	var target_island: int = AiTacticsRules.island_index_at(definition, player_tc.global_position)
	var home_island: int = AiTacticsRules.island_index_at(definition, enemy_tc.global_position)
	assert_true(target_island >= 0 and home_island >= 0 and target_island != home_island,
		"sea duel spawns HQ on separate islands")
	_force_advance_age(world, ENEMY, 2)
	for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
		world.deposit_resource(ENEMY, kind, 3000)
	# Five AI land fighters (transport capacity 5) near the AI Town Center.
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
	assert_eq(fighters.size(), 5, "five AI fighters ready at home shore")
	# One player defender on the enemy island to verify normal attacks resume.
	var defender: SkirmishUnitEntity = world._spawn_unit(
		PLAYER, &"unit.militia", player_tc.global_position + Vector3(3.6, 0.0, 0.0)
	) as SkirmishUnitEntity
	assert_not_null(defender)
	if defender == null:
		return
	var defender_health: float = defender.get_health()
	world.set_ai_enabled(true)
	var ai: SkirmishAiController = world.get_ai_controller(ENEMY)
	assert_not_null(ai)
	if ai == null:
		return
	assert_eq(ai.get_profile().max_ships, 0, "aggressive profile has max_ships=0; crossing policy must override")
	var saw_dock: bool = false
	var saw_transport: bool = false
	var saw_embarked: bool = false
	var saw_landed: bool = false
	var ship_stayed_on_water: bool = true
	var target_damaged: bool = false
	var landed_attacker: bool = false
	var elapsed: float = 0.0
	while elapsed < 190.0 and not world.is_match_over():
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
	assert_true(ai._naval_crossing_needed or saw_landed, "controller detected the island crossing requirement")
	assert_true(saw_dock, "AI built a Dock on its island shore")
	assert_true(saw_transport, "AI trained a transport ship despite max_ships=0")
	assert_true(saw_embarked, "AI land fighters embarked onto the transport at shore")
	assert_true(saw_landed, "AI land fighters landed on the enemy island")
	assert_true(ship_stayed_on_water, "transport ship stayed on navigable water while crossing")
	assert_true(target_damaged or landed_attacker, "landed AI squad resumed normal attacks on the enemy island (t=%.1f)" % elapsed)
