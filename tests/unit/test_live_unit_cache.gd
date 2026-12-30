extends "res://tests/framework/test_case.gd"
## Live per-owner unit cache parity: spawn, death, ownership transfer, order and
## defensive-copy semantics against a full _unit_entities scan.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"


func _make_world() -> SkirmishWorld:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	if scene == null:
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "LiveUnitCacheTestWorld"
	add_root_node(world)
	world.configure(map, {}, {
		"auto_attack_enabled": false, "fog_of_war_enabled": false,
		"heroes_enabled": false, "territory_enabled": false,
	})
	world.set_physics_process(false)
	world.set_ai_enabled(false)
	world.start_match()
	return world


func _assert_matches_scan(world: SkirmishWorld, player_id: int) -> void:
	var cached: Array[SkirmishUnitEntity] = world.get_units(player_id)
	var manual: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world._unit_entities:
		if unit.owner_player_id != player_id:
			continue
		var state: UnitState = unit._state
		if state != null and state._is_alive:
			manual.append(unit)
	assert_eq(cached.size(), manual.size(), "owner %d cached count" % player_id)
	for index: int in range(mini(cached.size(), manual.size())):
		assert_eq(cached[index], manual[index], "owner %d cached order %d" % [player_id, index])


func test_live_unit_cache_tracks_spawn_death_and_transfer() -> void:
	var world: SkirmishWorld = await _make_world()
	if world == null:
		return
	for player_id: int in [1, 2]:
		_assert_matches_scan(world, player_id)
	var initial_count: int = world.get_units(1).size()
	var returned: Array[SkirmishUnitEntity] = world.get_units(1)
	returned.clear()
	assert_eq(world.get_units(1).size(), initial_count, "get_units returns a defensive copy")
	var home: Vector3 = world._spawn_position_for_player(1)
	var spawned: SkirmishUnitEntity = world._spawn_unit(1, &"unit.militia", home + Vector3(6.0, 0.0, 6.0))
	assert_not_null(spawned, "militia spawned")
	assert_true(world.get_units(1).has(spawned), "spawn adds to owner cache")
	_assert_matches_scan(world, 1)
	var enemy_spawn: SkirmishUnitEntity = world._spawn_unit(2, &"unit.militia", world._spawn_position_for_player(2) + Vector3(-6.0, 0.0, 6.0))
	assert_false(world.get_units(1).has(enemy_spawn), "enemy spawn stays out of owner cache")
	# Ownership transfer (Priest conversion path): old owner loses, new owner
	# gains in exact _unit_entities order.
	world._transfer_converted_owner(spawned, 2)
	assert_false(world.get_units(1).has(spawned), "transferred unit removed from old owner")
	assert_true(world.get_units(2).has(spawned), "transferred unit added to new owner")
	_assert_matches_scan(world, 1)
	_assert_matches_scan(world, 2)
	# Lethal damage triggers died -> world removal + cache removal immediately.
	spawned._state.apply_damage(999999.0)
	assert_false(world.get_units(2).has(spawned), "dead unit removed from cache")
	_assert_matches_scan(world, 2)
	var grouped: Dictionary = world.get_alive_entities_by_owner()
	var grouped_units: Dictionary = grouped.get("units", {}) as Dictionary
	for player_id: int in [1, 2]:
		var listed: Array = grouped_units.get(player_id, []) as Array
		assert_eq(listed.size(), world.get_units(player_id).size(), "grouped alive units match cache for %d" % player_id)
