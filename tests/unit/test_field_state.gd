extends "res://tests/framework/test_case.gd"
## Unit tests for the worker-tended Field: BuildingDefinition field tuning and
## validation plus the pure FieldState lifecycle (fill/take/deplete/renew).


func _field_definition() -> BuildingDefinition:
	return SkirmishContentRegistry.get_building_definition(&"building.field")


func _synthetic_field(capacity: int = 100, wood_cost: int = 15, renew_seconds: float = 10.0) -> BuildingDefinition:
	var definition := BuildingDefinition.new()
	definition.building_id = &"building.test_field"
	definition.display_name = "Test Field"
	definition.model_key = &"building.field"
	definition.role_summary = "Synthetic test field."
	definition.footprint = Vector2(3.3, 2.2)
	definition.build_time_seconds = 10.0
	definition.field_food_capacity = capacity
	definition.field_renew_wood_cost = wood_cost
	definition.field_renew_seconds = renew_seconds
	return definition


func test_field_definition_resource_loads_with_contract_values() -> void:
	var definition: BuildingDefinition = _field_definition()
	assert_not_null(definition, "building.field must be registered and valid")
	if definition == null:
		return
	assert_true(definition.validate().is_empty(), "field.tres validates clean: %s" % str(definition.validate()))
	assert_eq(definition.building_id, &"building.field")
	assert_eq(definition.display_name, "Field")
	assert_eq(definition.model_key, &"building.field")
	assert_almost_eq(definition.max_health, 240.0)
	assert_eq(definition.footprint, Vector2(3.3, 2.2))
	assert_eq(definition.wood_cost, 40)
	assert_eq(definition.stone_cost, 0)
	assert_eq(definition.gold_cost, 0)
	assert_eq(definition.food_cost, 0)
	assert_eq(definition.iron_cost, 0)
	assert_eq(definition.mana_cost, 0)
	assert_almost_eq(definition.build_time_seconds, 10.0)
	assert_eq(definition.population_bonus, 0)
	assert_true(definition.dropoff_kinds.is_empty())
	assert_true(definition.trains.is_empty())
	assert_almost_eq(definition.attack_damage, 0.0)
	assert_almost_eq(definition.attack_range, 0.0)
	assert_almost_eq(definition.heal_per_second, 0.0)
	assert_almost_eq(definition.income_gold_per_second, 0.0)
	assert_almost_eq(definition.income_food_per_second, 0.0)
	assert_true(definition.buildable)
	assert_false(definition.blocks_movement)
	assert_eq(definition.upgrades_to, &"")
	assert_false(definition.requires_water)
	assert_true(definition.is_field())
	assert_eq(definition.field_food_capacity, 150)
	assert_eq(definition.field_renew_wood_cost, 20)
	assert_almost_eq(definition.field_renew_seconds, 12.0)
	assert_true(SkirmishContentRegistry.get_buildable_building_ids().has(&"building.field"))
	assert_true(SkirmishContentRegistry.BUILDING_FILES.has(&"building.field"))


func test_passive_farm_is_not_a_field() -> void:
	var farm: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.farm")
	assert_not_null(farm)
	if farm == null:
		return
	assert_false(farm.is_field())
	assert_eq(farm.field_food_capacity, 0)
	assert_eq(farm.field_renew_wood_cost, 0)
	assert_almost_eq(farm.field_renew_seconds, 0.0)
	assert_almost_eq(farm.income_food_per_second, 0.35, 0.001, "passive farm income stays untouched")
	assert_true(farm.validate().is_empty())


func test_field_validation_rejects_negative_and_inconsistent_renewal() -> void:
	var valid: BuildingDefinition = _synthetic_field()
	assert_true(valid.is_valid(), "synthetic field is valid: %s" % str(valid.validate()))
	var negative_capacity: BuildingDefinition = _synthetic_field()
	negative_capacity.field_food_capacity = -1
	assert_false(negative_capacity.is_valid())
	assert_true(str(negative_capacity.validate()).contains("field_food_capacity must not be negative."))
	var negative_wood: BuildingDefinition = _synthetic_field()
	negative_wood.field_renew_wood_cost = -5
	assert_false(negative_wood.is_valid())
	assert_true(str(negative_wood.validate()).contains("field_renew_wood_cost must not be negative."))
	var negative_seconds: BuildingDefinition = _synthetic_field()
	negative_seconds.field_renew_seconds = -1.0
	assert_false(negative_seconds.is_valid())
	assert_true(str(negative_seconds.validate()).contains("field_renew_seconds must not be negative."))
	var zero_wood: BuildingDefinition = _synthetic_field(100, 0, 10.0)
	assert_false(zero_wood.is_valid(), "a field must cost wood to replant")
	assert_true(str(zero_wood.validate()).contains("field_renew_wood_cost must be greater than zero"))
	var zero_seconds: BuildingDefinition = _synthetic_field(100, 10, 0.0)
	assert_false(zero_seconds.is_valid(), "a field must have a positive regrow time")
	assert_true(str(zero_seconds.validate()).contains("field_renew_seconds must be greater than zero"))
	var non_field_with_wood: BuildingDefinition = _synthetic_field(0, 20, 0.0)
	assert_false(non_field_with_wood.is_field())
	assert_false(non_field_with_wood.is_valid(), "non-fields keep renewal wood cost at zero")
	assert_true(str(non_field_with_wood.validate()).contains("field_renew_wood_cost must be zero when field_food_capacity is zero."))
	var non_field_with_seconds: BuildingDefinition = _synthetic_field(0, 0, 12.0)
	assert_false(non_field_with_seconds.is_valid(), "non-fields keep renewal seconds at zero")
	assert_true(str(non_field_with_seconds.validate()).contains("field_renew_seconds must be zero when field_food_capacity is zero."))
	var clean_non_field: BuildingDefinition = _synthetic_field(0, 0, 0.0)
	assert_true(clean_non_field.is_valid(), "zero renewal fields on a non-field are valid")


func test_field_state_configure_and_construction_reset() -> void:
	assert_eq(FieldState.WORK_KIND, &"farm")
	var state := FieldState.new()
	assert_false(state.configure(null), "null definition rejected")
	assert_false(state.configure(SkirmishContentRegistry.get_building_definition(&"building.farm")), "farm is not a field")
	assert_eq(state.get_state(), FieldState.STATE_DEPLETED)
	assert_eq(state.get_remaining(), 0)
	var field_def: BuildingDefinition = _field_definition()
	assert_true(state.configure(field_def))
	assert_eq(state.get_capacity(), 150)
	assert_eq(state.get_renew_wood_cost(), 20)
	assert_eq(state.get_state(), FieldState.STATE_DEPLETED)
	assert_true(state.is_depleted())
	assert_false(state.is_ready())
	assert_false(state.is_renewing())
	assert_eq(state.get_remaining(), 0)
	assert_almost_eq(state.get_renew_progress(), 0.0)
	state.fill()
	assert_true(state.is_ready())
	assert_eq(state.get_remaining(), 150)
	assert_almost_eq(state.get_renew_progress(), 1.0)
	assert_almost_eq(state.get_renew_seconds_left(), 0.0)
	state.reset_for_construction()
	assert_true(state.is_depleted())
	assert_eq(state.get_remaining(), 0)
	assert_almost_eq(state.get_renew_progress(), 0.0)


func test_field_state_take_depletes_exactly_once() -> void:
	var state := FieldState.new()
	assert_true(state.configure(_synthetic_field(100, 15, 10.0)))
	state.fill()
	assert_eq(state.take(0), 0, "zero take returns nothing")
	assert_eq(state.take(-8), 0, "negative take returns nothing")
	assert_eq(state.take(40), 40)
	assert_eq(state.get_remaining(), 60)
	assert_true(state.is_ready())
	assert_eq(state.take(60), 60)
	assert_eq(state.get_remaining(), 0)
	assert_true(state.is_depleted())
	assert_false(state.is_ready())
	assert_eq(state.take(25), 0, "depleted field gives nothing")
	state.fill()
	assert_eq(state.take(999), 100, "take clamps to remaining capacity")
	assert_eq(state.get_remaining(), 0)
	assert_true(state.is_depleted())


func test_field_state_renew_lifecycle_and_snapshot() -> void:
	var state := FieldState.new()
	assert_true(state.configure(SkirmishContentRegistry.get_building_definition(&"building.field")))
	state.fill()
	assert_false(state.begin_renew(), "ready field cannot start renewing")
	assert_eq(state.take(150), 150)
	assert_true(state.is_depleted())
	assert_false(state.advance(5.0), "depleted field does not advance without begin_renew")
	assert_true(state.is_depleted())
	assert_true(state.begin_renew())
	assert_true(state.is_renewing())
	assert_false(state.begin_renew(), "already renewing")
	assert_almost_eq(state.get_renew_progress(), 0.0)
	assert_almost_eq(state.get_renew_seconds_left(), 12.0)
	assert_false(state.advance(NAN), "non-finite delta ignored")
	assert_false(state.advance(-1.0), "negative delta ignored")
	assert_false(state.advance(INF), "infinite delta ignored")
	assert_false(state.advance(6.0))
	assert_true(state.is_renewing())
	assert_almost_eq(state.get_renew_progress(), 0.5, 0.001)
	assert_almost_eq(state.get_renew_seconds_left(), 6.0, 0.001)
	var snapshot: Dictionary = state.get_snapshot()
	assert_eq(snapshot["state"], FieldState.STATE_RENEWING)
	assert_eq(snapshot["remaining"], 0)
	assert_eq(snapshot["capacity"], 150)
	assert_almost_eq(float(snapshot["renew_seconds_left"]), 6.0, 0.001)
	assert_almost_eq(float(snapshot["renew_seconds_total"]), 12.0)
	assert_almost_eq(float(snapshot["renew_progress"]), 0.5, 0.001)
	assert_eq(snapshot["renew_wood_cost"], 20)
	assert_false(state.advance(5.9), "just before completion")
	assert_true(state.advance(0.1), "completing tick returns true")
	assert_true(state.is_ready())
	assert_eq(state.get_remaining(), 150, "renewal refills to full capacity")
	assert_almost_eq(state.get_renew_progress(), 1.0)
	assert_almost_eq(state.get_renew_seconds_left(), 0.0)
	assert_false(state.advance(1.0), "ready field advance is a no-op")
	var ready_snapshot: Dictionary = state.get_snapshot()
	assert_eq(ready_snapshot["state"], FieldState.STATE_READY)
	assert_eq(ready_snapshot["remaining"], 150)
	assert_almost_eq(float(ready_snapshot["renew_progress"]), 1.0)
	assert_false(state.begin_renew(), "ready field cannot begin renew")
	# Second depletion/renewal cycle reuses the same state object.
	assert_eq(state.take(150), 150)
	assert_true(state.is_depleted())
	assert_true(state.begin_renew())
	assert_true(state.advance(12.0))
	assert_true(state.is_ready())
	assert_eq(state.get_remaining(), 150)


func test_field_state_defensive_tuning_inputs() -> void:
	var state := FieldState.new()
	var weird: BuildingDefinition = _synthetic_field(50, 7, NAN)
	assert_true(state.configure(weird), "configure still accepts positive capacity")
	assert_true(state.is_depleted())
	state.fill()
	assert_eq(state.take(50), 50)
	assert_true(state.begin_renew())
	assert_true(state.advance(0.1), "non-finite regrow duration falls back to instant refill")
	assert_true(state.is_ready())
	assert_eq(state.get_remaining(), 50)
	var negative_seconds: BuildingDefinition = _synthetic_field(50, 7, -3.0)
	state.configure(negative_seconds)
	state.fill()
	state.take(50)
	state.begin_renew()
	assert_almost_eq(state.get_renew_progress(), 0.0)
