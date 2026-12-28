extends "res://tests/framework/test_case.gd"
## Unit tests for Battle Realms-style drill math and production queue entries.


func _make_world() -> SkirmishWorld:
	var world := SkirmishWorld.new()
	return world


func test_drill_constants_and_cost_time_math() -> void:
	var world: SkirmishWorld = _make_world()
	assert_almost_eq(SkirmishWorld.DRILL_COST_MULTIPLIER, 0.6)
	assert_almost_eq(SkirmishWorld.DRILL_TIME_MULTIPLIER, 0.7)
	assert_eq(world.get_drill_cost(&"unit.swordsman"), {"wood": 0, "stone": 0, "gold": 12, "food": 27})
	assert_eq(world.get_drill_cost(&"unit.militia"), {"wood": 0, "stone": 0, "gold": 9, "food": 24})
	assert_eq(world.get_drill_cost(&"unit.man_at_arms"), {"wood": 0, "stone": 0, "gold": 15, "food": 33})
	assert_eq(world.get_drill_cost(&"unit.war_hound"), {"wood": 6, "stone": 0, "gold": 0, "food": 24})
	assert_eq(world.get_drill_cost(&"unit.ballista"), {"wood": 42, "stone": 0, "gold": 27})
	assert_eq(world.get_drill_cost(&"unit.lancer"), {"wood": 0, "stone": 0, "gold": 21, "food": 30})
	assert_eq(world.get_drill_cost(&"unit.banner_bearer"), {"wood": 0, "stone": 0, "gold": 9, "food": 18})
	assert_eq(world.get_drill_cost(&"unit.catapult"), {"wood": 48, "stone": 0, "gold": 30})
	assert_eq(world.get_drill_cost(&"unit.unknown"), {"wood": 0, "stone": 0, "gold": 0})
	assert_eq(world.get_drill_cost(&""), {"wood": 0, "stone": 0, "gold": 0})
	assert_almost_eq(world.get_drill_time(&"unit.swordsman"), 9.1)
	assert_almost_eq(world.get_drill_time(&"unit.militia"), 7.7)
	assert_almost_eq(world.get_drill_time(&"unit.man_at_arms"), 10.5)
	assert_almost_eq(world.get_drill_time(&"unit.war_hound"), 6.3)
	assert_almost_eq(world.get_drill_time(&"unit.ballista"), 16.8)
	assert_almost_eq(world.get_drill_time(&"unit.unknown"), 0.0)
	assert_almost_eq(world.get_drill_time(&""), 0.0)
	# Every trainable unit has a discounted drill cost and faster drill time.
	for unit_id: StringName in SkirmishContentRegistry.UNIT_FILES.keys():
		var definition: UnitDefinition = world.get_unit_definition(unit_id)
		var drill_cost: Dictionary = world.get_drill_cost(unit_id)
		var base_cost: Dictionary = definition.get_cost()
		var base_total: int = 0
		var drill_total: int = 0
		for kind: String in ["wood", "stone", "gold", "food"]:
			var base_amount: int = int(base_cost.get(kind, 0))
			var drill_amount: int = int(drill_cost.get(kind, 0))
			assert_true(drill_amount <= base_amount, "%s %s discount" % [String(unit_id), kind])
			base_total += base_amount
			drill_total += drill_amount
		assert_greater(float(base_total), 0.0, "%s has an authored cost" % String(unit_id))
		assert_true(drill_total < base_total, "%s must be cheaper" % String(unit_id))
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
	var militia_time: float = SkirmishContentRegistry.get_unit_definition(&"unit.militia").train_time_seconds
	assert_eq(service.advance(77, militia_time * 0.5), &"")
	assert_almost_eq(service.get_progress(77), 0.5, 0.0001, "militia full train duration")
	assert_false(service.is_front_drill(77))
	assert_eq(service.advance(77, militia_time * 0.5), &"unit.militia")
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
