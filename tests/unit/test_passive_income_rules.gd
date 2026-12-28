extends "res://tests/framework/test_case.gd"
## Pure tests for PassiveIncomeRules, authored passive-income conditions and
## data-driven condition metadata + the Trader specialization change.

const PLAYER: int = 1
const ENEMY: int = 2


func _building_def(building_id: StringName) -> BuildingDefinition:
	return SkirmishContentRegistry.get_building_definition(building_id)


func _unit_def(unit_id: StringName) -> UnitDefinition:
	return SkirmishContentRegistry.get_unit_definition(unit_id)


func _spec(spec_id: StringName) -> WorkerSpecializationDefinition:
	return SkirmishContentRegistry.get_worker_specialization_definition(spec_id)


func _building_entry(
	entity_id: int, owner_id: int, definition: BuildingDefinition,
	position: Vector2 = Vector2.ZERO, constructed: bool = true, alive: bool = true
) -> Dictionary:
	return {
		"entity_id": entity_id, "owner_id": owner_id, "position": position,
		"constructed": constructed, "alive": alive, "definition": definition,
	}


func _unit_entry(
	entity_id: int, owner_id: int, definition: UnitDefinition,
	alive: bool = true, specialization_id: StringName = &""
) -> Dictionary:
	return {
		"entity_id": entity_id, "owner_id": owner_id, "alive": alive,
		"definition": definition, "specialization_id": specialization_id,
	}


func _field_entry(owner_id: int, position: Vector2, extra: Dictionary = {}) -> Dictionary:
	var entry: Dictionary = {
		"owner_id": owner_id, "position": position, "constructed": true,
		"alive": true, "source_id": &"building.field",
	}
	for key: Variant in extra.keys():
		entry[key] = extra[key]
	return entry


func _site_entry(
	owner_team: int, player_team: int, contested: bool = false,
	owner_team_alive: bool = true, income: Dictionary = {},
	interval_seconds: float = 10.0
) -> Dictionary:
	return {
		"site_id": &"site.crossroads", "name": "Crossroads",
		"owner_team": owner_team, "player_team": player_team,
		"owner_team_alive": owner_team_alive, "contested": contested,
		"income": income, "interval_seconds": interval_seconds,
	}


func test_authored_definitions_declare_enforced_conditions() -> void:
	var farm: BuildingDefinition = _building_def(&"building.farm")
	var mill: BuildingDefinition = _building_def(&"building.mill")
	for definition: BuildingDefinition in [farm, mill]:
		assert_not_null(definition)
		if definition == null:
			continue
		assert_eq(definition.validate(), PackedStringArray(), "%s validates" % String(definition.building_id))
		assert_eq(definition.income_condition_kind, PassiveIncomeRules.KIND_FIELD_AURA)
		assert_almost_eq(definition.income_field_aura_radius, 8.0)
		assert_almost_eq(definition.income_field_bonus_per_extra, 0.5)
		assert_eq(definition.income_field_max_fields, 4)
		assert_true(definition.requires_field_aura())
		assert_true(definition.has_passive_income())
	assert_almost_eq(farm.income_food_per_second, 0.35, 0.0001)
	assert_almost_eq(mill.income_food_per_second, 0.6, 0.0001)
	for building_id: StringName in [&"building.market", &"building.bazaar", &"building.caravanserai"]:
		var hub: BuildingDefinition = _building_def(building_id)
		assert_not_null(hub, "missing %s" % String(building_id))
		if hub == null:
			continue
		assert_eq(hub.validate(), PackedStringArray(), "%s validates" % String(building_id))
		assert_eq(hub.income_condition_kind, PassiveIncomeRules.KIND_TRADE_NETWORK)
		assert_true(hub.requires_trade_network())
		assert_almost_eq(hub.income_field_aura_radius, 0.0)
	var shipyard: BuildingDefinition = _building_def(&"building.shipyard")
	assert_not_null(shipyard)
	if shipyard != null:
		assert_eq(shipyard.validate(), PackedStringArray())
		assert_eq(shipyard.income_condition_kind, PassiveIncomeRules.KIND_FISHING_FLEET)
		assert_almost_eq(shipyard.income_food_per_second, 0.3, 0.0001)
	var field: BuildingDefinition = _building_def(&"building.field")
	assert_not_null(field)
	if field != null:
		assert_eq(field.validate(), PackedStringArray())
		assert_false(field.has_passive_income(), "Field is not a passive trickle source")
		assert_eq(field.income_condition_kind, PassiveIncomeRules.KIND_NONE)
		assert_true(field.is_field())
		assert_eq(field.field_renew_wood_cost, 20, "Field auto-replant already requires wood")
	var cog: UnitDefinition = _unit_def(&"unit.merchant_cog")
	assert_not_null(cog)
	if cog != null:
		assert_eq(cog.validate(), PackedStringArray())
		assert_almost_eq(cog.trade_gold_per_second, 0.35, 0.0001)
		assert_eq(cog.trade_income_condition, PassiveIncomeRules.KIND_TRADE_HUB)
		assert_true(cog.has_trade_income())


func test_definition_validation_requires_conditions_for_positive_passive_rates() -> void:
	var missing: BuildingDefinition = _building_def(&"building.market").duplicate() as BuildingDefinition
	missing.income_condition_kind = PassiveIncomeRules.KIND_NONE
	var missing_errors: PackedStringArray = missing.validate()
	assert_false(missing_errors.is_empty(), "positive gold income needs a condition")
	assert_true(str(missing_errors).contains("income_condition_kind"), "mentions condition: %s" % str(missing_errors))

	var bad_aura: BuildingDefinition = _building_def(&"building.farm").duplicate() as BuildingDefinition
	bad_aura.income_field_aura_radius = 0.0
	assert_false(bad_aura.validate().is_empty(), "field_aura needs radius > 0")
	bad_aura.income_field_aura_radius = 8.0
	bad_aura.income_field_max_fields = 0
	assert_false(bad_aura.validate().is_empty(), "field_aura needs max fields >= 1")
	bad_aura.income_field_max_fields = 4
	bad_aura.income_condition_kind = PassiveIncomeRules.KIND_TRADE_NETWORK
	assert_false(bad_aura.validate().is_empty(), "trade_network invalid on food income")
	bad_aura.income_condition_kind = PassiveIncomeRules.KIND_FISHING_FLEET
	assert_false(bad_aura.validate().is_empty(), "non-field_aura condition with nonzero aura radius rejected")
	bad_aura.income_field_aura_radius = 0.0
	assert_true(bad_aura.validate().is_empty(), "fishing_fleet valid on food income with radius 0")
	bad_aura.income_condition_kind = PassiveIncomeRules.KIND_SITE_OWNED
	assert_false(bad_aura.validate().is_empty(), "site_owned not a building-authored condition")
	bad_aura.income_condition_kind = PassiveIncomeRules.KIND_ALWAYS
	assert_false(bad_aura.validate().is_empty(), "always internal-only")

	var both: BuildingDefinition = _building_def(&"building.market").duplicate() as BuildingDefinition
	both.income_food_per_second = 0.1
	assert_false(both.validate().is_empty(), "one building cannot mix gold and food passive income")

	var stray: BuildingDefinition = _building_def(&"building.barracks").duplicate() as BuildingDefinition
	stray.income_condition_kind = PassiveIncomeRules.KIND_TRADE_NETWORK
	assert_false(stray.validate().is_empty(), "condition without income rejected")
	stray.income_condition_kind = PassiveIncomeRules.KIND_NONE
	assert_true(stray.validate().is_empty(), "neutral building valid")
	stray.income_field_aura_radius = 6.0
	assert_false(stray.validate().is_empty(), "stray aura radius rejected")
	stray.income_field_aura_radius = 0.0
	stray.income_gold_per_second = 0.2
	stray.income_condition_kind = PassiveIncomeRules.KIND_TRADE_NETWORK
	assert_true(stray.validate().is_empty(), "valid trade_network synthetic building")

	var bad_trade: UnitDefinition = UnitDefinition.new()
	bad_trade.unit_id = &"unit.test_trade"
	bad_trade.display_name = "Test Trade"
	bad_trade.role = &"naval"
	bad_trade.model_key = &"unit.test_trade"
	bad_trade.movement_domain = &"naval"
	bad_trade.trade_gold_per_second = 0.5
	assert_false(bad_trade.validate().is_empty(), "positive trade gold needs trade_hub")
	bad_trade.trade_income_condition = &"field_aura"
	assert_false(bad_trade.validate().is_empty(), "unit trade cannot use field_aura")
	bad_trade.trade_income_condition = PassiveIncomeRules.KIND_TRADE_HUB
	assert_true(bad_trade.validate().is_empty(), "trade_hub accepted on unit")
	bad_trade.trade_gold_per_second = 0.0
	assert_false(bad_trade.validate().is_empty(), "trade_hub invalid without trade gold")
	bad_trade.trade_income_condition = PassiveIncomeRules.KIND_NONE
	assert_true(bad_trade.validate().is_empty())


func test_trader_specialization_has_no_gold_mining_bonus() -> void:
	var trader: WorkerSpecializationDefinition = _spec(&"worker.trader")
	assert_not_null(trader)
	if trader == null:
		return
	assert_true(trader.bonus_resources.is_empty(), "Trader bonus_resources must not include gold")
	assert_false(trader.applies_to_resource(&"gold"))
	assert_almost_eq(trader.gather_rate_multiplier, 1.0, 0.0001, "no active gather bonus multiplier")
	assert_almost_eq(trader.get_gather_multiplier_for(&"gold"), 0.8, 0.0001, "gold mining is off-role slowed")
	assert_almost_eq(trader.get_gather_multiplier_for(&"wood"), 0.8, 0.0001)
	assert_almost_eq(trader.get_gather_multiplier_for(&"stone"), 0.8, 0.0001)
	assert_almost_eq(trader.get_gather_multiplier_for(&"gold"), trader.get_gather_multiplier_for(&"stone"), 0.0001)
	assert_almost_eq(trader.gold_income_multiplier, 1.1, 0.0001, "+10% passive gold preserved")
	assert_almost_eq(trader.trade_bonus_multiplier, 1.15, 0.0001, "+15% trade value preserved")
	assert_almost_eq(trader.get_build_multiplier(), 0.8, 0.0001)
	assert_eq(trader.get_cost(), {"wood": 5, "stone": 0, "gold": 25})
	assert_eq(trader.get_bonus_summary(), "+10% gold income · +15% trade")
	assert_eq(trader.get_drawback_summary(), "-20% gathering & build")
	assert_false(trader.description.contains("gathers gold 30%"), "old gold-mining copy removed")
	assert_false(trader.description.contains("30% faster"), "no 30% mining claim")
	assert_true(trader.description.contains("+10% passive gold income"))
	assert_true(trader.description.contains("+15% trade value"))
	assert_true(trader.description.contains("Markets/Bazaars"))
	assert_almost_eq(SkirmishContentRegistry.get_worker_gather_multiplier(&"worker.trader", &"gold"), 0.8, 0.0001)
	assert_almost_eq(SkirmishContentRegistry.get_worker_gold_income_multiplier(&"worker.trader"), 1.1, 0.0001)
	assert_almost_eq(SkirmishContentRegistry.get_worker_trade_bonus_multiplier(&"worker.trader"), 1.15, 0.0001)


func test_condition_evaluation_matrix() -> void:
	assert_eq(PassiveIncomeRules.condition_from_kind(PassiveIncomeRules.KIND_FIELD_AURA), PassiveIncomeRules.Condition.FIELD_AURA)
	assert_eq(PassiveIncomeRules.kind_from_condition(PassiveIncomeRules.Condition.TRADE_HUB), PassiveIncomeRules.KIND_TRADE_HUB)
	assert_eq(PassiveIncomeRules.condition_from_kind(&"bogus"), -1)
	assert_eq(PassiveIncomeRules.kind_from_condition(99), &"")

	var none_verdict: Dictionary = PassiveIncomeRules.evaluate_condition(PassiveIncomeRules.KIND_NONE, {})
	assert_false(bool(none_verdict["active"]))
	assert_eq(none_verdict["reason"], PassiveIncomeRules.REASON_NO_CONDITION)
	var unknown: Dictionary = PassiveIncomeRules.evaluate_condition(&"bogus", {})
	assert_false(bool(unknown["active"]))
	assert_eq(unknown["reason"], PassiveIncomeRules.REASON_UNKNOWN_CONDITION)
	assert_true(bool(PassiveIncomeRules.evaluate_condition(PassiveIncomeRules.KIND_ALWAYS, {})["active"]), "always internal-only")

	# Field aura condition.
	assert_false(bool(PassiveIncomeRules.evaluate_condition(PassiveIncomeRules.KIND_FIELD_AURA, {"field_count": 0})["active"]))
	assert_eq(
		PassiveIncomeRules.evaluate_condition(PassiveIncomeRules.KIND_FIELD_AURA, {"field_count": 0})["reason"],
		PassiveIncomeRules.REASON_NO_FIELD_IN_AURA
	)
	assert_true(bool(PassiveIncomeRules.evaluate_condition(PassiveIncomeRules.KIND_FIELD_AURA, {"field_count": 1})["active"]))
	assert_eq(
		PassiveIncomeRules.evaluate_condition(PassiveIncomeRules.KIND_FIELD_AURA, {"field_count": 1})["reason"],
		PassiveIncomeRules.REASON_OK
	)
	assert_false(bool(PassiveIncomeRules.evaluate_condition(PassiveIncomeRules.KIND_FIELD_AURA, {"field_count": 2, "aura_radius": 0.0})["active"]))
	assert_eq(
		PassiveIncomeRules.evaluate_condition(PassiveIncomeRules.KIND_FIELD_AURA, {"field_count": 2, "aura_radius": 0.0})["reason"],
		PassiveIncomeRules.REASON_FIELD_AURA_DISABLED
	)

	# Trade network: own living Trader OR living Merchant Cog.
	for context: Dictionary in [{}, {"trader_count": 0, "merchant_cog_count": 0}]:
		var verdict: Dictionary = PassiveIncomeRules.evaluate_condition(PassiveIncomeRules.KIND_TRADE_NETWORK, context)
		assert_false(bool(verdict["active"]))
		assert_eq(verdict["reason"], PassiveIncomeRules.REASON_NO_TRADE_NETWORK)
	assert_true(bool(PassiveIncomeRules.evaluate_condition(PassiveIncomeRules.KIND_TRADE_NETWORK, {"trader_count": 1, "merchant_cog_count": 0})["active"]))
	assert_true(bool(PassiveIncomeRules.evaluate_condition(PassiveIncomeRules.KIND_TRADE_NETWORK, {"trader_count": 0, "merchant_cog_count": 1})["active"]))
	assert_true(bool(PassiveIncomeRules.evaluate_condition(PassiveIncomeRules.KIND_TRADE_NETWORK, {"trader_count": 2, "merchant_cog_count": 1})["active"]))

	# Trade hub.
	assert_eq(
		PassiveIncomeRules.evaluate_condition(PassiveIncomeRules.KIND_TRADE_HUB, {"trade_hub_count": 0})["reason"],
		PassiveIncomeRules.REASON_NO_TRADE_HUB
	)
	assert_true(bool(PassiveIncomeRules.evaluate_condition(PassiveIncomeRules.KIND_TRADE_HUB, {"trade_hub_count": 1})["active"]))

	# Fishing fleet.
	assert_eq(
		PassiveIncomeRules.evaluate_condition(PassiveIncomeRules.KIND_FISHING_FLEET, {"fishing_boat_count": 0})["reason"],
		PassiveIncomeRules.REASON_NO_FISHING_BOAT
	)
	assert_true(bool(PassiveIncomeRules.evaluate_condition(PassiveIncomeRules.KIND_FISHING_FLEET, {"fishing_boat_count": 1})["active"]))
	assert_false(bool(PassiveIncomeRules.evaluate_condition(PassiveIncomeRules.KIND_FISHING_FLEET, {"fishing_boat_count": -3})["active"]))

	# Site owned: owned + team alive + not contested.
	assert_true(bool(PassiveIncomeRules.evaluate_condition(PassiveIncomeRules.KIND_SITE_OWNED, {
		"owner_team": 1, "player_team": 1, "owner_team_alive": true, "contested": false,
	})["active"]))
	assert_eq(
		PassiveIncomeRules.evaluate_condition(PassiveIncomeRules.KIND_SITE_OWNED, {
			"owner_team": 0, "player_team": 1, "owner_team_alive": true, "contested": false,
		})["reason"],
		PassiveIncomeRules.REASON_SITE_NOT_OWNED
	)
	assert_eq(
		PassiveIncomeRules.evaluate_condition(PassiveIncomeRules.KIND_SITE_OWNED, {
			"owner_team": 2, "player_team": 1, "owner_team_alive": true, "contested": false,
		})["reason"],
		PassiveIncomeRules.REASON_SITE_NOT_OWNED
	)
	assert_eq(
		PassiveIncomeRules.evaluate_condition(PassiveIncomeRules.KIND_SITE_OWNED, {
			"owner_team": 1, "player_team": 1, "owner_team_alive": false, "contested": false,
		})["reason"],
		PassiveIncomeRules.REASON_SITE_OWNER_ELIMINATED
	)
	assert_eq(
		PassiveIncomeRules.evaluate_condition(PassiveIncomeRules.KIND_SITE_OWNED, {
			"owner_team": 1, "player_team": 1, "owner_team_alive": true, "contested": true,
		})["reason"],
		PassiveIncomeRules.REASON_SITE_CONTESTED
	)
	assert_false(PassiveIncomeRules.is_site_income_active(0, true, false))
	assert_false(PassiveIncomeRules.is_site_income_active(1, false, false))
	assert_false(PassiveIncomeRules.is_site_income_active(1, true, true))
	assert_true(PassiveIncomeRules.is_site_income_active(1, true, false))

	# Hero relic.
	assert_eq(
		PassiveIncomeRules.evaluate_condition(PassiveIncomeRules.KIND_HERO_RELIC, {"hero_alive": false, "relic_equipped": true})["reason"],
		PassiveIncomeRules.REASON_HERO_NOT_ALIVE
	)
	assert_eq(
		PassiveIncomeRules.evaluate_condition(PassiveIncomeRules.KIND_HERO_RELIC, {"hero_alive": true, "relic_equipped": false})["reason"],
		PassiveIncomeRules.REASON_RELIC_NOT_EQUIPPED
	)
	assert_true(bool(PassiveIncomeRules.evaluate_condition(PassiveIncomeRules.KIND_HERO_RELIC, {"hero_alive": true, "relic_equipped": true})["active"]))


func test_field_aura_scaling_table_and_definition_fail_closed() -> void:
	var farm: BuildingDefinition = _building_def(&"building.farm")
	var mill: BuildingDefinition = _building_def(&"building.mill")
	var expected_farm: Array[float] = [0.0, 0.35, 0.525, 0.7, 0.875, 0.875]
	var expected_mill: Array[float] = [0.0, 0.6, 0.9, 1.2, 1.5, 1.5]
	for field_count: int in range(6):
		var farm_result: Dictionary = PassiveIncomeRules.compute_building_income(
			farm, PassiveIncomeRules.RESOURCE_FOOD, {"field_count": field_count}
		)
		assert_almost_eq(float(farm_result["condition_rate"]), expected_farm[field_count], 0.0001, "farm with %d fields" % field_count)
		assert_eq(bool(farm_result["active"]), field_count >= 1)
		assert_eq(int(farm_result["counted_fields"]), mini(field_count, 4))
		var mill_result: Dictionary = PassiveIncomeRules.compute_building_income(
			mill, PassiveIncomeRules.RESOURCE_FOOD, {"field_count": field_count}
		)
		assert_almost_eq(float(mill_result["condition_rate"]), expected_mill[field_count], 0.0001, "mill with %d fields" % field_count)
		if field_count == 0:
			assert_eq(farm_result["reason"], PassiveIncomeRules.REASON_NO_FIELD_IN_AURA)
			assert_almost_eq(float(farm_result["multiplier"]), 0.0, 0.0001)
		else:
			assert_eq(farm_result["reason"], PassiveIncomeRules.REASON_OK)
			assert_almost_eq(float(farm_result["multiplier"]), 1.0 + 0.5 * float(mini(field_count, 4) - 1), 0.0001)

	var disabled: BuildingDefinition = farm.duplicate() as BuildingDefinition
	disabled.income_condition_kind = PassiveIncomeRules.KIND_NONE
	var failed: Dictionary = PassiveIncomeRules.compute_building_income(disabled, PassiveIncomeRules.RESOURCE_FOOD, {"field_count": 4})
	assert_false(bool(failed["active"]), "unconditional authored income fails closed")
	assert_eq(failed["reason"], PassiveIncomeRules.REASON_NO_CONDITION)
	assert_almost_eq(float(failed["condition_rate"]), 0.0, 0.0001)

	var market: BuildingDefinition = _building_def(&"building.market")
	var no_trade: Dictionary = PassiveIncomeRules.compute_building_income(market, PassiveIncomeRules.RESOURCE_GOLD, {})
	assert_false(bool(no_trade["active"]))
	assert_eq(no_trade["reason"], PassiveIncomeRules.REASON_NO_TRADE_NETWORK)
	assert_almost_eq(float(no_trade["condition_rate"]), 0.0, 0.0001)
	var with_trade: Dictionary = PassiveIncomeRules.compute_building_income(
		market, PassiveIncomeRules.RESOURCE_GOLD, {"trader_count": 1}
	)
	assert_true(bool(with_trade["active"]))
	assert_almost_eq(float(with_trade["condition_rate"]), 0.25, 0.0001)
	assert_almost_eq(float(with_trade["multiplier"]), 1.0, 0.0001)

	var cog: UnitDefinition = _unit_def(&"unit.merchant_cog")
	var cog_no_hub: Dictionary = PassiveIncomeRules.compute_unit_trade_income(cog, {"trade_hub_count": 0})
	assert_false(bool(cog_no_hub["active"]))
	assert_eq(cog_no_hub["reason"], PassiveIncomeRules.REASON_NO_TRADE_HUB)
	assert_almost_eq(float(cog_no_hub["condition_rate"]), 0.0, 0.0001)
	var cog_with_hub: Dictionary = PassiveIncomeRules.compute_unit_trade_income(cog, {"trade_hub_count": 1})
	assert_true(bool(cog_with_hub["active"]))
	assert_almost_eq(float(cog_with_hub["condition_rate"]), 0.35, 0.0001)

	var uncond_unit: UnitDefinition = cog.duplicate() as UnitDefinition
	uncond_unit.trade_income_condition = PassiveIncomeRules.KIND_NONE
	var unit_failed: Dictionary = PassiveIncomeRules.compute_unit_trade_income(uncond_unit, {"trade_hub_count": 1})
	assert_false(bool(unit_failed["active"]), "unit trade without condition fails closed")
	assert_eq(unit_failed["reason"], PassiveIncomeRules.REASON_NO_CONDITION)

	var shipyard: BuildingDefinition = _building_def(&"building.shipyard")
	var no_boat: Dictionary = PassiveIncomeRules.compute_building_income(shipyard, PassiveIncomeRules.RESOURCE_FOOD, {"fishing_boat_count": 0})
	assert_false(bool(no_boat["active"]))
	assert_eq(no_boat["reason"], PassiveIncomeRules.REASON_NO_FISHING_BOAT)
	var with_boat: Dictionary = PassiveIncomeRules.compute_building_income(shipyard, PassiveIncomeRules.RESOURCE_FOOD, {"fishing_boat_count": 1})
	assert_true(bool(with_boat["active"]))
	assert_almost_eq(float(with_boat["condition_rate"]), 0.3, 0.0001)


func test_aura_field_counting_filters_and_overlap() -> void:
	var fields: Array = [
		_field_entry(PLAYER, Vector2(3.0, 4.0)),                # exactly 5 m -> inside 8 m
		_field_entry(PLAYER, Vector2(8.0, 0.0)),                # boundary inclusive
		_field_entry(PLAYER, Vector2(8.01, 0.0)),               # outside
		_field_entry(ENEMY, Vector2(1.0, 0.0)),                 # enemy excluded
		_field_entry(PLAYER, Vector2(1.0, 0.0), {"alive": false}),
		_field_entry(PLAYER, Vector2(1.0, 0.0), {"constructed": false}),
		_field_entry(PLAYER, Vector2(1.0, 0.0), {"source_id": &"building.farm"}),
	]
	assert_eq(PassiveIncomeRules.count_aura_fields(PLAYER, Vector2.ZERO, 8.0, fields), 2)
	assert_eq(PassiveIncomeRules.count_aura_fields(PLAYER, Vector2.ZERO, 0.0, fields), 0, "zero radius never counts")
	assert_eq(PassiveIncomeRules.count_aura_fields(PLAYER, Vector2.ZERO, -2.0, fields), 0)
	assert_eq(PassiveIncomeRules.count_aura_fields(0, Vector2.ZERO, 8.0, fields), 0)
	# Wide aura sees the out-of-8m own field too (9 m from origin).
	assert_eq(PassiveIncomeRules.count_aura_fields(PLAYER, Vector2.ZERO, 9.0, fields), 3)
	# Overlapping auras: one own Field can support two buildings.
	var shared_field: Array = [_field_entry(PLAYER, Vector2(4.0, 0.0))]
	assert_eq(PassiveIncomeRules.count_aura_fields(PLAYER, Vector2(0.0, 0.0), 8.0, shared_field), 1)
	assert_eq(PassiveIncomeRules.count_aura_fields(PLAYER, Vector2(8.0, 0.0), 8.0, shared_field), 1)
	# Definition object snapshot works as a Field entry too.
	var field_def: BuildingDefinition = _building_def(&"building.field")
	assert_eq(PassiveIncomeRules.count_aura_fields(PLAYER, Vector2.ZERO, 8.0, [
		{"owner_id": PLAYER, "position": Vector2(2.0, 2.0), "constructed": true, "alive": true, "definition": field_def},
	]), 1)
	# Unit summary filters owner, alive, specialization and unit ids.
	var cog: UnitDefinition = _unit_def(&"unit.merchant_cog")
	var boat: UnitDefinition = _unit_def(&"unit.fishing_boat")
	var worker: UnitDefinition = _unit_def(&"unit.worker")
	var units: Array = [
		_unit_entry(1, PLAYER, worker, true, &"worker.trader"),
		_unit_entry(2, PLAYER, cog),
		_unit_entry(3, PLAYER, boat),
		_unit_entry(4, PLAYER, boat, false),
		_unit_entry(5, PLAYER, worker, true, &"worker.trader"),
		_unit_entry(6, ENEMY, cog),
		_unit_entry(7, ENEMY, worker, true, &"worker.trader"),
	]
	var summary: Dictionary = PassiveIncomeRules.summarize_units(units, PLAYER)
	assert_eq(int(summary["trader_count"]), 2)
	assert_eq(int(summary["merchant_cog_count"]), 1)
	assert_eq(int(summary["fishing_boat_count"]), 1, "dead boat excluded")
	assert_eq(int(summary["trade_network_count"]), 3)
	var hub_def: BuildingDefinition = _building_def(&"building.market")
	var hubs: Array = [
		_building_entry(1, PLAYER, hub_def),
		_building_entry(2, PLAYER, hub_def, Vector2.ZERO, false),
		_building_entry(3, ENEMY, hub_def),
		_building_entry(4, PLAYER, _building_def(&"building.farm")),
	]
	assert_eq(PassiveIncomeRules.count_trade_hubs(hubs, PLAYER), 1)


func _snapshot(
	buildings: Array, units: Array, hero: Dictionary = {}, sites: Array = [],
	relic_specs: Array = [], multipliers: Dictionary = {}
) -> Dictionary:
	return PassiveIncomeRules.build_player_breakdown(
		PLAYER, buildings, units, hero, sites, relic_specs, multipliers
	)


func test_breakdown_farm_mill_aura_and_multipliers() -> void:
	var farm: BuildingDefinition = _building_def(&"building.farm")
	var mill: BuildingDefinition = _building_def(&"building.mill")
	var field: BuildingDefinition = _building_def(&"building.field")
	var buildings: Array = [
		_building_entry(10, PLAYER, farm, Vector2(0.0, 0.0)),
		_building_entry(11, PLAYER, mill, Vector2(20.0, 0.0)),
		_building_entry(20, PLAYER, field, Vector2(2.0, 0.0)),     # in farm aura
		_building_entry(21, PLAYER, field, Vector2(4.0, 0.0)),     # in farm aura (2 fields -> x1.5)
		_building_entry(22, PLAYER, field, Vector2(21.0, 0.0)),    # in mill aura (1 field -> base)
		_building_entry(23, PLAYER, field, Vector2(100.0, 0.0)),   # out of every aura
		_building_entry(24, ENEMY, field, Vector2(1.0, 0.0)),      # enemy field excluded
		_building_entry(25, PLAYER, field, Vector2(0.5, 0.0), false), # unconstructed excluded
		_building_entry(26, PLAYER, field, Vector2(0.5, 0.0), true, false), # dead excluded
	]
	var result: Dictionary = _snapshot(buildings, [], {}, [], [], {
		"food_income_multiplier": 1.15,
	})
	var farm_row: Dictionary = PassiveIncomeRules.find_breakdown_row(
		result["rows"], PassiveIncomeRules.SOURCE_KIND_BUILDING, &"building.farm", PassiveIncomeRules.RESOURCE_FOOD
	)
	assert_false(farm_row.is_empty())
	assert_true(bool(farm_row["active"]))
	assert_eq(int(farm_row["field_count"]), 2)
	assert_eq(int(farm_row["counted_fields"]), 2)
	assert_eq(farm_row["condition_kind"], PassiveIncomeRules.KIND_FIELD_AURA)
	assert_eq(farm_row["reason"], PassiveIncomeRules.REASON_OK)
	assert_almost_eq(float(farm_row["base_rate"]), 0.35, 0.0001)
	assert_almost_eq(float(farm_row["condition_rate"]), 0.525, 0.0001, "2 fields -> x1.5")
	assert_almost_eq(float(farm_row["player_multiplier"]), 1.15, 0.0001)
	assert_almost_eq(float(farm_row["effective_rate"]), 0.525 * 1.15, 0.0001)
	var mill_row: Dictionary = PassiveIncomeRules.find_breakdown_row(
		result["rows"], PassiveIncomeRules.SOURCE_KIND_BUILDING, &"building.mill", PassiveIncomeRules.RESOURCE_FOOD
	)
	assert_true(bool(mill_row["active"]), "mill counts fields in its own aura independently")
	assert_eq(int(mill_row["field_count"]), 1)
	assert_almost_eq(float(mill_row["condition_rate"]), 0.6, 0.0001)
	assert_almost_eq(float(result["food_per_second"]), (0.525 + 0.6) * 1.15, 0.0001)

	# No fields anywhere -> both inactive with reason, zero totals.
	var empty_result: Dictionary = _snapshot([
		_building_entry(10, PLAYER, farm),
		_building_entry(11, PLAYER, mill, Vector2(20.0, 0.0)),
	], [])
	assert_almost_eq(float(empty_result["food_per_second"]), 0.0, 0.0001)
	var empty_farm: Dictionary = PassiveIncomeRules.find_breakdown_row(
		empty_result["rows"], PassiveIncomeRules.SOURCE_KIND_BUILDING, &"building.farm", PassiveIncomeRules.RESOURCE_FOOD
	)
	assert_false(bool(empty_farm["active"]))
	assert_eq(empty_farm["reason"], PassiveIncomeRules.REASON_NO_FIELD_IN_AURA)
	assert_eq(int(empty_result["active_source_count"]), 0)
	assert_eq(int(empty_result["inactive_source_count"]), 2)

	# Cap at 4 fields (5 in aura -> still x2.5).
	var capped_buildings: Array = [_building_entry(10, PLAYER, farm)]
	for index: int in range(5):
		capped_buildings.append(_building_entry(100 + index, PLAYER, field, Vector2(float(index) + 0.5, 0.0)))
	var capped: Dictionary = _snapshot(capped_buildings, [])
	var capped_row: Dictionary = PassiveIncomeRules.find_breakdown_row(
		capped["rows"], PassiveIncomeRules.SOURCE_KIND_BUILDING, &"building.farm", PassiveIncomeRules.RESOURCE_FOOD
	)
	assert_eq(int(capped_row["field_count"]), 5)
	assert_eq(int(capped_row["counted_fields"]), 4)
	assert_almost_eq(float(capped_row["multiplier"]), 2.5, 0.0001)
	assert_almost_eq(float(capped_row["condition_rate"]), 0.875, 0.0001)
	assert_almost_eq(float(capped["food_per_second"]), 0.875, 0.0001)


func test_breakdown_trade_network_trade_hub_and_fishing_fleet() -> void:
	var market: BuildingDefinition = _building_def(&"building.market")
	var bazaar: BuildingDefinition = _building_def(&"building.bazaar")
	var caravanserai: BuildingDefinition = _building_def(&"building.caravanserai")
	var shipyard: BuildingDefinition = _building_def(&"building.shipyard")
	var cog: UnitDefinition = _unit_def(&"unit.merchant_cog")
	var boat: UnitDefinition = _unit_def(&"unit.fishing_boat")
	var worker: UnitDefinition = _unit_def(&"unit.worker")
	var buildings: Array = [
		_building_entry(30, PLAYER, market),
		_building_entry(31, PLAYER, bazaar),
		_building_entry(32, PLAYER, caravanserai),
		_building_entry(33, PLAYER, shipyard),
	]
	# Market/Bazaar/Caravanserai inactive with no trade network; shipyard inactive with no boat.
	var idle: Dictionary = _snapshot(buildings, [])
	assert_almost_eq(float(idle["gold_per_second"]), 0.0, 0.0001)
	assert_almost_eq(float(idle["trade_gold_per_second"]), 0.0, 0.0001)
	assert_almost_eq(float(idle["food_per_second"]), 0.0, 0.0001)
	var market_idle: Dictionary = PassiveIncomeRules.find_breakdown_row(
		idle["rows"], PassiveIncomeRules.SOURCE_KIND_BUILDING, &"building.market", PassiveIncomeRules.RESOURCE_GOLD
	)
	assert_eq(market_idle["reason"], PassiveIncomeRules.REASON_NO_TRADE_NETWORK)
	var shipyard_idle: Dictionary = PassiveIncomeRules.find_breakdown_row(
		idle["rows"], PassiveIncomeRules.SOURCE_KIND_BUILDING, &"building.shipyard", PassiveIncomeRules.RESOURCE_FOOD
	)
	assert_eq(shipyard_idle["reason"], PassiveIncomeRules.REASON_NO_FISHING_BOAT)

	# Trader worker alone activates markets (but not the shipyard), applies +10% trader & nation gold multiplier.
	var trader_only: Array = [_unit_entry(40, PLAYER, worker, true, &"worker.trader")]
	var with_trader: Dictionary = _snapshot(buildings, trader_only, {}, [], [], {
		"gold_income_multiplier": 1.1 * 1.15,
	})
	assert_almost_eq(float(with_trader["gold_per_second"]), (0.25 + 0.5 + 0.3) * 1.1 * 1.15, 0.0001)
	assert_almost_eq(float(with_trader["food_per_second"]), 0.0, 0.0001, "still no fishing boat")
	var market_active: Dictionary = PassiveIncomeRules.find_breakdown_row(
		with_trader["rows"], PassiveIncomeRules.SOURCE_KIND_BUILDING, &"building.market", PassiveIncomeRules.RESOURCE_GOLD
	)
	assert_almost_eq(float(market_active["condition_rate"]), 0.25, 0.0001)
	assert_almost_eq(float(market_active["effective_rate"]), 0.25 * 1.1 * 1.15, 0.0001)
	assert_almost_eq(float(market_active["player_multiplier"]), 1.1 * 1.15, 0.0001)

	# Dead trader or enemy trader does not activate the network.
	var dead_trader: Array = [_unit_entry(40, PLAYER, worker, false, &"worker.trader")]
	assert_almost_eq(float(_snapshot(buildings, dead_trader)["gold_per_second"]), 0.0, 0.0001)
	var enemy_trader: Array = [_unit_entry(40, ENEMY, worker, true, &"worker.trader")]
	assert_almost_eq(float(_snapshot(buildings, enemy_trader)["gold_per_second"]), 0.0, 0.0001)

	# Merchant Cog activates trade network; with a trade hub it also pays its own 0.35/s; without hub it pays 0.
	var no_hub: Array = [_unit_entry(41, PLAYER, cog)]
	var cog_no_hub: Dictionary = _snapshot([], no_hub)
	assert_almost_eq(float(cog_no_hub["trade_gold_per_second"]), 0.0, 0.0001)
	var cog_row_inactive: Dictionary = PassiveIncomeRules.find_breakdown_row(
		cog_no_hub["rows"], PassiveIncomeRules.SOURCE_KIND_UNIT, &"unit.merchant_cog", PassiveIncomeRules.RESOURCE_GOLD
	)
	assert_false(bool(cog_row_inactive["active"]))
	assert_eq(cog_row_inactive["reason"], PassiveIncomeRules.REASON_NO_TRADE_HUB)

	var hub_and_cog: Array = [
		_building_entry(30, PLAYER, market),
		_unit_entry(41, PLAYER, cog),
		_unit_entry(42, ENEMY, cog),
	]
	var traded: Dictionary = _snapshot(hub_and_cog, hub_and_cog.slice(1), {}, [], [], {
		"gold_income_multiplier": 1.01,
	})
	# Market active via own cog + own cog active via own market; enemy cog excluded.
	assert_almost_eq(float(traded["gold_per_second"]), 0.25 * 1.01, 0.0001)
	assert_almost_eq(float(traded["trade_gold_per_second"]), 0.35 * 1.01, 0.0001)
	var cog_row: Dictionary = PassiveIncomeRules.find_breakdown_row(
		traded["rows"], PassiveIncomeRules.SOURCE_KIND_UNIT, &"unit.merchant_cog", PassiveIncomeRules.RESOURCE_GOLD, 41
	)
	assert_true(bool(cog_row["active"]))
	assert_almost_eq(float(cog_row["effective_rate"]), 0.35 * 1.01, 0.0001)

	# Fishing boat activates shipyard food income; dead/enemy boats do not.
	var boats: Array = [_unit_entry(43, PLAYER, boat), _unit_entry(44, ENEMY, boat)]
	var fishing: Dictionary = _snapshot(buildings, boats, {}, [], [], {"food_income_multiplier": 1.15})
	assert_almost_eq(float(fishing["food_per_second"]), 0.3 * 1.15, 0.0001)
	var shipyard_row: Dictionary = PassiveIncomeRules.find_breakdown_row(
		fishing["rows"], PassiveIncomeRules.SOURCE_KIND_BUILDING, &"building.shipyard", PassiveIncomeRules.RESOURCE_FOOD
	)
	assert_true(bool(shipyard_row["active"]))
	assert_eq(shipyard_row["reason"], PassiveIncomeRules.REASON_OK)
	var dead_boats: Array = [_unit_entry(43, PLAYER, boat, false)]
	assert_almost_eq(float(_snapshot(buildings, dead_boats)["food_per_second"]), 0.0, 0.0001)


func test_breakdown_relics_sites_ordering_and_totals() -> void:
	var market: BuildingDefinition = _building_def(&"building.market")
	var farm: BuildingDefinition = _building_def(&"building.farm")
	var field: BuildingDefinition = _building_def(&"building.field")
	var worker: UnitDefinition = _unit_def(&"unit.worker")
	var cog: UnitDefinition = _unit_def(&"unit.merchant_cog")
	var relic_specs: Array = [
		{
			"relic_id": &"relic.sunstone", "display_name": "Sunstone",
			"resource_kind": PassiveIncomeRules.RESOURCE_GOLD, "base_rate": 0.0,
			"modifier_bonus": 0.1, "bonus_key": "gold_income_multiplier",
		},
		{
			"relic_id": &"relic.mana_crystal", "display_name": "Mana Crystal",
			"resource_kind": PassiveIncomeRules.RESOURCE_MANA, "base_rate": 1.0,
			"modifier_bonus": 0.0, "bonus_key": "mana_per_second",
		},
	]
	var buildings: Array = [
		_building_entry(1, PLAYER, market),
		_building_entry(2, PLAYER, farm, Vector2(4.0, 0.0)),
		_building_entry(3, PLAYER, field, Vector2(5.0, 0.0)),
	]
	var units: Array = [
		_unit_entry(4, PLAYER, worker, true, &"worker.trader"),
		_unit_entry(5, PLAYER, cog),
	]
	var sites: Array = [
		{
			"site_id": &"site.crossroads", "name": "Crossroads", "owner_team": 1,
			"player_team": 1, "owner_team_alive": true, "contested": false,
			"income": {"wood": 0, "gold": 15, "food": 0}, "interval_seconds": 10.0,
		},
		{
			"site_id": &"site.river_ford", "name": "River Ford", "owner_team": 1,
			"player_team": 1, "owner_team_alive": true, "contested": true,
			"income": {"wood": 0, "gold": 0, "food": 15}, "interval_seconds": 10.0,
		},
		{
			"site_id": &"site.old_watch", "name": "Old Watch", "owner_team": 0,
			"player_team": 1, "owner_team_alive": true, "contested": false,
			"income": {"wood": 20, "gold": 0, "food": 0}, "interval_seconds": 10.0,
		},
	]
	# Hero dead -> both relic rows inactive even if ids remain listed.
	var dead_hero: Dictionary = {
		"alive": false, "equipped_relic_ids": [&"relic.sunstone", &"relic.mana_crystal"],
	}
	var dead_result: Dictionary = _snapshot(buildings, units, dead_hero, sites, relic_specs, {
		"gold_income_multiplier": 1.1, "food_income_multiplier": 1.0,
	})
	assert_almost_eq(float(dead_result["mana_per_second"]), 0.0, 0.0001)
	var sunstone_dead: Dictionary = PassiveIncomeRules.find_breakdown_row(
		dead_result["rows"], PassiveIncomeRules.SOURCE_KIND_RELIC, &"relic.sunstone"
	)
	assert_false(bool(sunstone_dead["active"]))
	assert_eq(sunstone_dead["reason"], PassiveIncomeRules.REASON_HERO_NOT_ALIVE)
	assert_almost_eq(float(sunstone_dead["applied_modifier_bonus"]), 0.0, 0.0001)
	var mana_dead: Dictionary = PassiveIncomeRules.find_breakdown_row(
		dead_result["rows"], PassiveIncomeRules.SOURCE_KIND_RELIC, &"relic.mana_crystal"
	)
	assert_false(bool(mana_dead["active"]))
	assert_eq(mana_dead["reason"], PassiveIncomeRules.REASON_HERO_NOT_ALIVE)
	# Site rows: crossroads active 1.5/s gold; river ford contested inactive; old watch unowned inactive.
	assert_almost_eq(float(dead_result["site_gold_per_second"]), 1.5, 0.0001)
	assert_almost_eq(float(dead_result["site_food_per_second"]), 0.0, 0.0001)
	assert_almost_eq(float(dead_result["site_wood_per_second"]), 0.0, 0.0001)
	var ford_row: Dictionary = PassiveIncomeRules.find_breakdown_row(
		dead_result["rows"], PassiveIncomeRules.SOURCE_KIND_SITE, &"site.river_ford", PassiveIncomeRules.RESOURCE_FOOD
	)
	assert_eq(ford_row["reason"], PassiveIncomeRules.REASON_SITE_CONTESTED)
	var watch_row: Dictionary = PassiveIncomeRules.find_breakdown_row(
		dead_result["rows"], PassiveIncomeRules.SOURCE_KIND_SITE, &"site.old_watch", PassiveIncomeRules.RESOURCE_WOOD
	)
	assert_eq(watch_row["reason"], PassiveIncomeRules.REASON_SITE_NOT_OWNED)

	# Alive hero with Sunstone equipped only (Mana Crystal not equipped).
	var alive_hero: Dictionary = {"alive": true, "equipped_relic_ids": [&"relic.sunstone"]}
	var alive_result: Dictionary = _snapshot(buildings, units, alive_hero, sites, relic_specs, {
		"gold_income_multiplier": 1.1, "food_income_multiplier": 1.0,
	})
	var sunstone_row: Dictionary = PassiveIncomeRules.find_breakdown_row(
		alive_result["rows"], PassiveIncomeRules.SOURCE_KIND_RELIC, &"relic.sunstone"
	)
	assert_true(bool(sunstone_row["active"]))
	assert_eq(sunstone_row["effect_kind"], &"modifier")
	assert_almost_eq(float(sunstone_row["applied_modifier_bonus"]), 0.1, 0.0001)
	assert_almost_eq(float(sunstone_row["effective_rate"]), 0.0, 0.0001, "modifier row never double-counts gold")
	assert_almost_eq(float(alive_result["gold_per_second"]), 0.25 * 1.1, 0.0001)
	assert_almost_eq(float(alive_result["trade_gold_per_second"]), 0.35 * 1.1, 0.0001)
	var mana_unequipped: Dictionary = PassiveIncomeRules.find_breakdown_row(
		alive_result["rows"], PassiveIncomeRules.SOURCE_KIND_RELIC, &"relic.mana_crystal"
	)
	assert_false(bool(mana_unequipped["active"]))
	assert_eq(mana_unequipped["reason"], PassiveIncomeRules.REASON_RELIC_NOT_EQUIPPED)
	# Mana Crystal equipped while alive -> +1 mana/s.
	var mana_hero: Dictionary = {
		"alive": true, "equipped_relic_ids": [&"relic.mana_crystal"],
	}
	var mana_result: Dictionary = _snapshot([], [], mana_hero, [], relic_specs)
	assert_almost_eq(float(mana_result["mana_per_second"]), 1.0, 0.0001)
	var crystal_row: Dictionary = PassiveIncomeRules.find_breakdown_row(
		mana_result["rows"], PassiveIncomeRules.SOURCE_KIND_RELIC, &"relic.mana_crystal"
	)
	assert_true(bool(crystal_row["active"]))
	assert_almost_eq(float(crystal_row["effective_rate"]), 1.0, 0.0001)

	# Deterministic ordering: building rows sorted by resource order (food before gold),
	# then source id, then unit, relic, site.
	var rows: Array = alive_result["rows"] as Array
	var keys: Array[String] = []
	for raw_row: Variant in rows:
		var row: Dictionary = raw_row as Dictionary
		keys.append("%s:%s:%s:%d" % [
			String(row["source_kind"]), String(row["resource_kind"]),
			String(row["source_id"]), int(row["entity_id"]),
		])
	var expected_keys: Array[String] = [
		"building:food:building.farm:2",
		"building:gold:building.market:1",
		"unit:gold:unit.merchant_cog:5",
		"relic:gold:relic.sunstone:0",
		"relic:mana:relic.mana_crystal:0",
		"site:food:site.river_ford:0",
		"site:gold:site.crossroads:0",
		"site:wood:site.old_watch:0",
	]
	assert_eq(keys, expected_keys, "breakdown rows are in deterministic sorted order")
	# Building order: farm (food) before market (gold); market entity 1 before unit cog 5.
	assert_eq(keys[0], "building:food:building.farm:2")
	assert_eq(keys[1], "building:gold:building.market:1")
	assert_eq(keys[2], "unit:gold:unit.merchant_cog:5")
	assert_true(keys[3].begins_with("relic:"))
	assert_true(keys[5].begins_with("site:"))
	# Totals equal sum of active rows' effective rates (and match the sort order).
	assert_almost_eq(
		float(alive_result["gold_per_second"]) + float(alive_result["trade_gold_per_second"]),
		0.25 * 1.1 + 0.35 * 1.1, 0.0001
	)
	assert_eq(int(alive_result["active_source_count"]) + int(alive_result["inactive_source_count"]), rows.size())
	# find_breakdown_row resource filter + entity filter.
	assert_true(PassiveIncomeRules.find_breakdown_row(alive_result["rows"], PassiveIncomeRules.SOURCE_KIND_BUILDING, &"building.farm", &"gold").is_empty())
	assert_false(PassiveIncomeRules.find_breakdown_row(alive_result["rows"], PassiveIncomeRules.SOURCE_KIND_BUILDING, &"building.market", &"gold", 1).is_empty())
	assert_true(PassiveIncomeRules.find_breakdown_row(alive_result["rows"], PassiveIncomeRules.SOURCE_KIND_BUILDING, &"building.market", &"gold", 99).is_empty())


func test_formatting_copy_and_hud_tooltip_passive_lines() -> void:
	var farm: BuildingDefinition = _building_def(&"building.farm")
	var condition_text: String = PassiveIncomeRules.describe_condition(
		PassiveIncomeRules.KIND_FIELD_AURA,
		{"aura_radius": farm.income_field_aura_radius, "bonus_per_extra": farm.income_field_bonus_per_extra, "max_fields": farm.income_field_max_fields}
	)
	assert_true(condition_text.contains("at least 1 own completed Field"))
	assert_true(condition_text.contains("8 m"))
	assert_true(condition_text.contains("+50%"))
	assert_true(condition_text.contains("up to 4"))
	assert_true(condition_text.contains("×2.50"))
	assert_true(PassiveIncomeRules.describe_condition(PassiveIncomeRules.KIND_TRADE_NETWORK).contains("Trader"))
	assert_true(PassiveIncomeRules.describe_condition(PassiveIncomeRules.KIND_TRADE_NETWORK).contains("Merchant Cog"))
	assert_true(PassiveIncomeRules.describe_condition(PassiveIncomeRules.KIND_TRADE_HUB).contains("Market, Bazaar or Caravanserai"))
	assert_true(PassiveIncomeRules.describe_condition(PassiveIncomeRules.KIND_FISHING_FLEET).contains("Fishing Boat"))
	assert_true(PassiveIncomeRules.describe_condition(PassiveIncomeRules.KIND_SITE_OWNED).contains("not contested"))
	assert_true(PassiveIncomeRules.describe_condition(PassiveIncomeRules.KIND_HERO_RELIC).contains("living hero"))
	assert_eq(PassiveIncomeRules.describe_reason(PassiveIncomeRules.REASON_NO_FIELD_IN_AURA), "No own completed Field within aura")
	assert_eq(PassiveIncomeRules.describe_reason(PassiveIncomeRules.REASON_SITE_CONTESTED), "Site is contested")
	assert_eq(PassiveIncomeRules.format_number(8.0), "8")
	assert_eq(PassiveIncomeRules.format_number(0.35), "0.35")
	assert_eq(PassiveIncomeRules.format_multiplier(2.5), "2.50")

	var inactive_farm: Dictionary = PassiveIncomeRules.compute_building_income(farm, PassiveIncomeRules.RESOURCE_FOOD, {"field_count": 0})
	var inactive_line: String = PassiveIncomeRules.format_rate_line(PassiveIncomeRules.RESOURCE_FOOD, inactive_farm)
	assert_true(inactive_line.begins_with("0 food /s"))
	assert_true(inactive_line.contains("Inactive"))
	var active_farm: Dictionary = PassiveIncomeRules.compute_building_income(farm, PassiveIncomeRules.RESOURCE_FOOD, {"field_count": 2})
	active_farm["effective_rate"] = 0.525
	var active_line: String = PassiveIncomeRules.format_rate_line(PassiveIncomeRules.RESOURCE_FOOD, active_farm)
	assert_true(active_line.contains("+0.525 food /s"))
	assert_true(active_line.contains("Active"))
	var inspect_lines: String = PassiveIncomeRules.format_inspect_lines(
		PassiveIncomeRules.KIND_FIELD_AURA, active_farm,
		{"aura_radius": 8.0, "bonus_per_extra": 0.5, "max_fields": 4}
	)
	assert_true(inspect_lines.contains("Needs at least 1 own completed Field"))
	assert_true(inspect_lines.contains("Active: 2 Fields in 8 m (×1.50)"))

	# HUD passive lines and tooltip extension preserve the legacy tooltip format.
	var field: BuildingDefinition = _building_def(&"building.field")
	var result: Dictionary = _snapshot([
		_building_entry(1, PLAYER, farm, Vector2(0.0, 0.0)),
		_building_entry(2, PLAYER, field, Vector2(2.0, 0.0)),
	], [])
	var food_lines: Array[String] = PassiveIncomeRules.format_hud_passive_lines(
		result, PassiveIncomeRules.RESOURCE_FOOD
	)
	assert_eq(food_lines.size(), 1)
	assert_true(food_lines[0].contains("Farm"))
	assert_true(food_lines[0].contains("+0.35 food/s"))
	# Unowned sites and inactive relic rows are hidden from HUD passive lines.
	var unowned_site: Dictionary = _snapshot([], [], {}, [_site_entry(0, 1, false, true, {"wood": 20}, 10.0)])
	assert_true(PassiveIncomeRules.format_hud_passive_lines(unowned_site, PassiveIncomeRules.RESOURCE_WOOD).is_empty(), "unowned site hidden in HUD lines")
	var contested_site: Dictionary = _snapshot([], [], {}, [_site_entry(1, 1, true, true, {"wood": 20}, 10.0)])
	var contested_lines: Array[String] = PassiveIncomeRules.format_hud_passive_lines(contested_site, PassiveIncomeRules.RESOURCE_WOOD)
	assert_eq(contested_lines.size(), 1, "owned contested site stays visible")
	assert_true(contested_lines[0].contains("inactive"))
	assert_true(contested_lines[0].contains("Site is contested"))
	var inactive_relic_gold: Array[String] = PassiveIncomeRules.format_hud_passive_lines(
		_snapshot([], [], {"alive": false, "equipped_relic_ids": [&"relic.sunstone"]}, [], [{
			"relic_id": &"relic.sunstone", "display_name": "Sunstone",
			"resource_kind": PassiveIncomeRules.RESOURCE_GOLD, "base_rate": 0.0,
			"modifier_bonus": 0.1, "bonus_key": "gold_income_multiplier",
		}]), PassiveIncomeRules.RESOURCE_GOLD
	)
	assert_true(inactive_relic_gold.is_empty(), "inactive relic row hidden in HUD lines")
	var legacy_tip: String = ResourceHudRates.format_tooltip(
		&"food", 90.0, ResourceHudRates.empty_worker_counts()
	)
	assert_eq(legacy_tip, "Food — +90 / min · no workers gathering", "3-arg tooltip unchanged")
	var extended_tip: String = ResourceHudRates.format_tooltip(
		&"food", 90.0, ResourceHudRates.empty_worker_counts(), food_lines
	)
	assert_eq(legacy_tip, "Food — +90 / min · no workers gathering", "3-arg tooltip unchanged")
	assert_true(extended_tip.begins_with("Food — Gathering: +90 / min · 0 workers") or extended_tip.begins_with("Food — Gathering: +90 / min (no workers gathering)"), "extended tooltip labels gathering component (%s)" % extended_tip)
	assert_true(extended_tip.contains("\nFarm:"))
	var empty_lines: Array[String] = []
	assert_eq(
		ResourceHudRates.format_tooltip(&"gold", 0.0, ResourceHudRates.empty_worker_counts(), empty_lines),
		"Gold — +0 / min · no workers gathering"
	)
