extends "res://tests/framework/test_case.gd"
## Unit tests for Battle Realms-style drill math and production queue entries.


func _make_world() -> SkirmishWorld:
	var world := SkirmishWorld.new()
	return world


func test_drill_constants_and_cost_time_math() -> void:
	var world: SkirmishWorld = _make_world()
	assert_almost_eq(SkirmishWorld.DRILL_COST_MULTIPLIER, 0.6)
	assert_almost_eq(SkirmishWorld.DRILL_TIME_MULTIPLIER, 0.7)
	assert_eq(world.get_drill_cost(&"unit.swordsman"), {"wood": 36, "stone": 0, "gold": 12})
	assert_eq(world.get_drill_cost(&"unit.militia"), {"wood": 24, "stone": 0, "gold": 6})
	assert_eq(world.get_drill_cost(&"unit.man_at_arms"), {"wood": 45, "stone": 0, "gold": 27})
	assert_eq(world.get_drill_cost(&"unit.war_hound"), {"wood": 12, "stone": 0, "gold": 12})
	assert_eq(world.get_drill_cost(&"unit.ballista"), {"wood": 66, "stone": 0, "gold": 42})
	assert_eq(world.get_drill_cost(&"unit.lancer"), {"wood": 57, "stone": 0, "gold": 33})
	assert_eq(world.get_drill_cost(&"unit.banner_bearer"), {"wood": 27, "stone": 0, "gold": 18})
	assert_eq(world.get_drill_cost(&"unit.catapult"), {"wood": 60, "stone": 0, "gold": 48})
	assert_eq(world.get_drill_cost(&"unit.unknown"), {"wood": 0, "stone": 0, "gold": 0})
	assert_eq(world.get_drill_cost(&""), {"wood": 0, "stone": 0, "gold": 0})
	assert_almost_eq(world.get_drill_time(&"unit.swordsman"), 11.2)
	assert_almost_eq(world.get_drill_time(&"unit.militia"), 7.0)
	assert_almost_eq(world.get_drill_time(&"unit.man_at_arms"), 13.3)
	assert_almost_eq(world.get_drill_time(&"unit.war_hound"), 4.9)
	assert_almost_eq(world.get_drill_time(&"unit.ballista"), 21.0)
	assert_almost_eq(world.get_drill_time(&"unit.unknown"), 0.0)
	assert_almost_eq(world.get_drill_time(&""), 0.0)
	# Every trainable unit has a discounted drill cost and faster drill time.
	for unit_id: StringName in SkirmishContentRegistry.UNIT_FILES.keys():
		var definition: UnitDefinition = world.get_unit_definition(unit_id)
		var drill_cost: Dictionary = world.get_drill_cost(unit_id)
		assert_true(int(drill_cost["wood"]) <= definition.wood_cost, "%s wood discount" % String(unit_id))
		assert_true(int(drill_cost["stone"]) <= definition.stone_cost)
		assert_true(int(drill_cost["gold"]) <= definition.gold_cost)
		assert_greater(float(definition.wood_cost + definition.gold_cost), 0.0)
		assert_true(int(drill_cost["wood"]) < definition.wood_cost or int(drill_cost["gold"]) < definition.gold_cost, "%s must be cheaper" % String(unit_id))
		assert_almost_eq(world.get_drill_time(unit_id), definition.train_time_seconds * 0.7, 0.0001)
		assert_true(world.get_drill_time(unit_id) < definition.train_time_seconds)
	world.free()


func test_production_service_entries_drill_flags_and_durations() -> void:
	var service := SkirmishProductionService.new()
	service.configure(SkirmishContentRegistry.get_unit_definitions())
	assert_eq(SkirmishProductionService.MAX_QUEUE_LENGTH, 5)
	assert_true(service.get_entries(77).is_empty())
	assert_eq(service.get_progress(77), 0.0)
	assert_false(service.is_front_drill(77))
	service.enqueue(77, &"unit.militia")
	service.enqueue(77, &"unit.swordsman", 11.2, true)
	assert_eq(service.get_queue(77), [&"unit.militia", &"unit.swordsman"] as Array[StringName])
	var entries: Array[Dictionary] = service.get_entries(77)
	assert_eq(entries.size(), 2)
	assert_eq(entries[0], {"unit_id": &"unit.militia", "is_drill": false})
	assert_eq(entries[1], {"unit_id": &"unit.swordsman", "is_drill": true})
	# Entry copies must not expose internal mutable state.
	entries[1]["is_drill"] = false
	entries[1]["unit_id"] = &"unit.scout"
	assert_true(service.is_front_drill(77) == false)
	assert_eq(service.get_entries(77)[1], {"unit_id": &"unit.swordsman", "is_drill": true})
	assert_almost_eq(service.get_progress(77), 0.0)
	assert_eq(service.advance(77, 5.0), &"")
	assert_almost_eq(service.get_progress(77), 0.5, 0.0001, "militia full 10s duration")
	assert_false(service.is_front_drill(77))
	assert_eq(service.advance(77, 5.0), &"unit.militia")
	assert_eq(service.get_queue(77), [&"unit.swordsman"] as Array[StringName])
	assert_true(service.is_front_drill(77), "drill entry is now at the front")
	assert_almost_eq(service.get_progress(77), 0.0)
	assert_eq(service.advance(77, 5.6), &"")
	assert_almost_eq(service.get_progress(77), 0.5, 0.0001, "drill entry uses its 11.2s override")
	assert_eq(service.advance(77, 5.7), &"unit.swordsman")
	assert_true(service.get_queue(77).is_empty())
	assert_false(service.has_active_queue(77))
	assert_almost_eq(service.get_progress(77), 0.0)
	# clear() drops both normal and drill entries.
	service.enqueue(78, &"unit.archer", -1.0, false)
	service.enqueue(78, &"unit.longbowman", 13.3, true)
	assert_true(service.is_front_drill(78) == false)
	service.advance(78, 14.5)
	assert_true(service.is_front_drill(78))
	service.clear(78)
	assert_true(service.get_entries(78).is_empty())
	assert_almost_eq(service.get_progress(78), 0.0)
