extends "res://tests/framework/test_case.gd"
## Integration tests for conditional passive income in SkirmishWorld:
## Farm/Mill 8 m Field aura scaling/exclusions/overlap, Market/Bazaar/
## Caravanserai trade network, Merchant Cog trade hub, Shipyard fishing fleet,
## territory owned/contested/alive condition, Sunstone/Mana Crystal living-hero
## condition, breakdown rows/totals, real tick payouts and inspect/HUD copy.

const PLAYER: int = 1
const ENEMY: int = 2
const NATIONS: Dictionary = {PLAYER: &"nation.aurelith", ENEMY: &"nation.ironvale"}
const HEROES_ON: Dictionary = {"heroes_enabled": true}
const TERRITORY_ON: Dictionary = {
	"territory_enabled": true, "match_time_limit_seconds": 900, "score_target": 600,
}
const CROSSROADS: StringName = &"site.crossroads"


func before_each() -> void:
	EventBus.reset()


func after_each() -> void:
	EventBus.reset()


func _create_world(
	options: Dictionary = {}, nations: Dictionary = NATIONS, ai_enabled: bool = false
) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var merged: Dictionary = {"auto_attack_enabled": false}
	for key: Variant in options.keys():
		merged[key] = options[key]
	var world := SkirmishWorld.new()
	world.name = "PassiveIncomeWorld"
	add_root_node(world)
	world.configure(map, nations, merged)
	world.set_ai_enabled(ai_enabled)
	world.start_match()
	world.set_physics_process(false)
	return world


func _tc(world: SkirmishWorld, player_id: int = PLAYER) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _anchor(world: SkirmishWorld, player_id: int = PLAYER) -> Vector3:
	var tc: BuildingEntity = _tc(world, player_id)
	return tc.global_position if tc != null else Vector3.ZERO


func _spawn(
	world: SkirmishWorld, player_id: int, building_id: StringName,
	offset: Vector2 = Vector2.ZERO, constructed: bool = true
) -> BuildingEntity:
	var center: Vector3 = _anchor(world) if player_id == PLAYER else _anchor(world, ENEMY)
	var pos := Vector3(center.x + offset.x, 0.0, center.z + offset.y)
	var building: BuildingEntity = world.call(
		"_spawn_building", player_id, building_id, pos, constructed
	) as BuildingEntity
	assert_not_null(building, "spawn %s" % String(building_id))
	return building


func _water_point(world: SkirmishWorld) -> Vector3:
	var center: Vector2 = world.get_map_definition().water_center
	return Vector3(center.x, 0.0, center.y)


func _spawn_unit(world: SkirmishWorld, player_id: int, unit_id: StringName, spot: Vector3 = Vector3.INF) -> SkirmishUnitEntity:
	var pos: Vector3 = spot
	if not is_finite(pos.x):
		var center: Vector3 = _anchor(world, player_id)
		pos = Vector3(center.x + 2.0, 0.0, center.z + 2.0)
	return world._spawn_unit(player_id, unit_id, pos) as SkirmishUnitEntity


func _spawn_trader(world: SkirmishWorld, player_id: int = PLAYER) -> SkirmishUnitEntity:
	var worker: SkirmishUnitEntity = _spawn_unit(world, player_id, &"unit.worker")
	assert_not_null(worker)
	if worker == null:
		return null
	var spec: WorkerSpecializationDefinition = world.get_worker_specialization_definition(&"worker.trader")
	assert_true(worker.apply_specialization(spec), "worker specialized as Trader")
	return worker


func _spawn_ship(world: SkirmishWorld, player_id: int, unit_id: StringName) -> SkirmishUnitEntity:
	var ship: SkirmishUnitEntity = _spawn_unit(world, player_id, unit_id, _water_point(world))
	assert_not_null(ship, "spawn ship %s" % String(unit_id))
	return ship


func _advance(world: SkirmishWorld, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.00001 and not world.is_match_over():
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice


func _row(breakdown: Dictionary, source_kind: StringName, source_id: StringName, resource_kind: StringName, entity_id: int = -1) -> Dictionary:
	return PassiveIncomeRules.find_breakdown_row(
		breakdown.get("rows", []) as Array, source_kind, source_id, resource_kind, entity_id
	)


func _food_gold(world: SkirmishWorld, player_id: int = PLAYER) -> Dictionary:
	return world.get_player_resources(player_id)


func test_farm_mill_field_aura_scaling_and_ticks() -> void:
	var world: SkirmishWorld = await _create_world()
	var food_mult: float = world.get_nation_food_income_multiplier(PLAYER)
	var farm: BuildingEntity = _spawn(world, PLAYER, &"building.farm", Vector2(8.0, 0.0))
	assert_not_null(farm)
	if farm == null:
		return
	assert_almost_eq(world.get_player_food_income_per_second(PLAYER), 0.0, 0.0001, "Farm without Fields pays 0")
	assert_eq(world.get_farm_field_count(farm), 0, "no Fields in aura")
	var empty_bd: Dictionary = world.get_passive_income_breakdown(PLAYER)
	var farm_row: Dictionary = _row(empty_bd, PassiveIncomeRules.SOURCE_KIND_BUILDING, &"building.farm", PassiveIncomeRules.RESOURCE_FOOD, farm.entity_id)
	assert_false(bool(farm_row.get("active", true)), "Farm row inactive without Fields")
	assert_eq(farm_row.get("reason"), PassiveIncomeRules.REASON_NO_FIELD_IN_AURA)
	assert_almost_eq(float(farm_row.get("base_rate", 0.0)), 0.35, 0.0001)
	assert_almost_eq(float(farm_row.get("effective_rate", 1.0)), 0.0, 0.0001)
	assert_almost_eq(float(empty_bd.get("food_per_second", -1.0)), 0.0, 0.0001)
	# Ticks credit nothing while the condition is false.
	var food_before: int = int(_food_gold(world)["food"])
	_advance(world, 10.0)
	assert_eq(int(_food_gold(world)["food"]), food_before, "inactive Farm banks no food over 10 s")

	# 1 Field within 8 m activates base Farm rate (0.35/s).
	var field1: BuildingEntity = _spawn(world, PLAYER, &"building.field", Vector2(13.0, 0.0))
	assert_not_null(field1)
	if field1 == null:
		return
	assert_eq(world.get_farm_field_count(farm), 1)
	assert_almost_eq(world.get_player_food_income_per_second(PLAYER), 0.35 * food_mult, 0.0001)
	var before_one: int = int(_food_gold(world)["food"])
	_advance(world, 10.0)
	assert_eq(int(_food_gold(world)["food"]), before_one + int(floor(0.35 * food_mult * 10.0)), "active Farm banks food")

	# 2/3/4/5 Fields: 1.5x, 2.0x, 2.5x cap.
	_spawn(world, PLAYER, &"building.field", Vector2(10.0, 3.0))
	assert_almost_eq(world.get_player_food_income_per_second(PLAYER), 0.35 * 1.5 * food_mult, 0.0001, "2 Fields x1.5")
	_spawn(world, PLAYER, &"building.field", Vector2(10.0, -3.0))
	assert_almost_eq(world.get_player_food_income_per_second(PLAYER), 0.35 * 2.0 * food_mult, 0.0001, "3 Fields x2.0")
	_spawn(world, PLAYER, &"building.field", Vector2(12.0, 4.0))
	assert_almost_eq(world.get_player_food_income_per_second(PLAYER), 0.35 * 2.5 * food_mult, 0.0001, "4 Fields x2.5")
	_spawn(world, PLAYER, &"building.field", Vector2(12.0, -4.0))
	assert_eq(world.get_farm_field_count(farm), 5)
	assert_almost_eq(world.get_player_food_income_per_second(PLAYER), 0.35 * 2.5 * food_mult, 0.0001, "5th Field capped at x2.5")
	var capped_bd: Dictionary = world.get_passive_income_breakdown(PLAYER)
	var capped_row: Dictionary = _row(capped_bd, PassiveIncomeRules.SOURCE_KIND_BUILDING, &"building.farm", PassiveIncomeRules.RESOURCE_FOOD, farm.entity_id)
	assert_eq(int(capped_row.get("field_count", 0)), 5)
	assert_eq(int(capped_row.get("counted_fields", 0)), 4)
	assert_almost_eq(float(capped_row.get("multiplier", 0.0)), 2.5, 0.0001)
	assert_almost_eq(float(capped_row.get("condition_rate", 0.0)), 0.875, 0.0001)
	assert_almost_eq(float(capped_row.get("effective_rate", 0.0)), 0.875 * food_mult, 0.0001)
	assert_almost_eq(float(capped_bd.get("food_per_second", 0.0)), world.get_player_food_income_per_second(PLAYER), 0.0001)

	# Mill with its own independent aura: 0, base, 1.5, 2.0, 2.5 cap.
	var mill: BuildingEntity = _spawn(world, PLAYER, &"building.mill", Vector2(-8.0, 0.0))
	assert_not_null(mill)
	if mill == null:
		return
	var mill_food_base: float = world.get_player_food_income_per_second(PLAYER)
	assert_eq(world.get_farm_field_count(mill), 0)
	assert_almost_eq(mill_food_base, 0.875 * food_mult, 0.0001, "Mill without Fields adds 0")
	_spawn(world, PLAYER, &"building.field", Vector2(-11.0, 0.0))
	assert_almost_eq(world.get_player_food_income_per_second(PLAYER) - mill_food_base, 0.6 * food_mult, 0.0001)
	_spawn(world, PLAYER, &"building.field", Vector2(-11.0, 2.0))
	assert_almost_eq(world.get_player_food_income_per_second(PLAYER) - mill_food_base, 0.9 * food_mult, 0.0001)
	_spawn(world, PLAYER, &"building.field", Vector2(-11.0, -2.0))
	assert_almost_eq(world.get_player_food_income_per_second(PLAYER) - mill_food_base, 1.2 * food_mult, 0.0001)
	_spawn(world, PLAYER, &"building.field", Vector2(-5.0, 2.0))
	assert_almost_eq(world.get_player_food_income_per_second(PLAYER) - mill_food_base, 1.5 * food_mult, 0.0001, "Mill 4 Fields x2.5")
	_spawn(world, PLAYER, &"building.field", Vector2(-5.0, -2.0))
	assert_almost_eq(world.get_player_food_income_per_second(PLAYER) - mill_food_base, 1.5 * food_mult, 0.0001, "Mill cap")


func test_field_aura_exclusions_destroyed_and_overlapping_auras() -> void:
	var world: SkirmishWorld = await _create_world()
	var food_mult: float = world.get_nation_food_income_multiplier(PLAYER)
	# Farm A at +8, Mill B at -8 (16 m apart, auras do not overlap initially).
	var farm: BuildingEntity = _spawn(world, PLAYER, &"building.farm", Vector2(8.0, 0.0))
	var mill: BuildingEntity = _spawn(world, PLAYER, &"building.mill", Vector2(-8.0, 0.0))
	assert_not_null(farm)
	assert_not_null(mill)
	if farm == null or mill == null:
		return
	# Excluded candidates within/near Farm A aura: enemy, unconstructed, dead, non-Field.
	_spawn(world, ENEMY, &"building.field", Vector2(10.0, 0.0))
	_spawn(world, PLAYER, &"building.field", Vector2(8.0, 2.0), false)
	var dead_field: BuildingEntity = _spawn(world, PLAYER, &"building.field", Vector2(6.0, 0.0))
	if dead_field != null:
		dead_field.get_state().apply_damage(99999.0)
	_spawn(world, PLAYER, &"building.house", Vector2(9.0, 1.0))
	# Out-of-aura own Field (10 m from Farm A, near neither).
	_spawn(world, PLAYER, &"building.field", Vector2(8.0, 10.0))
	assert_eq(world.get_farm_field_count(farm), 0, "enemy/unbuilt/dead/out-of-aura do not count")
	assert_almost_eq(world.get_player_food_income_per_second(PLAYER), 0.0, 0.0001)
	var idle_bd: Dictionary = world.get_passive_income_breakdown(PLAYER)
	assert_eq(_row(idle_bd, PassiveIncomeRules.SOURCE_KIND_BUILDING, &"building.farm", PassiveIncomeRules.RESOURCE_FOOD, farm.entity_id).get("reason"), PassiveIncomeRules.REASON_NO_FIELD_IN_AURA)
	assert_eq(_row(idle_bd, PassiveIncomeRules.SOURCE_KIND_BUILDING, &"building.mill", PassiveIncomeRules.RESOURCE_FOOD, mill.entity_id).get("reason"), PassiveIncomeRules.REASON_NO_FIELD_IN_AURA)

	# Overlapping aura: one Field within 8 m of both Farm A and Mill B? A/B are 16 m apart,
	# so place 1 field at midpoint (x=0): 8 m from both buildings (inclusive boundary).
	_spawn(world, PLAYER, &"building.field", Vector2(0.0, 0.0))
	assert_eq(world.get_farm_field_count(farm), 1, "shared Field supports Farm at 8 m boundary")
	assert_eq(world.get_farm_field_count(mill), 1, "shared Field supports Mill at 8 m boundary")
	assert_almost_eq(world.get_player_food_income_per_second(PLAYER), (0.35 + 0.6) * food_mult, 0.0001)
	# Second Field only in Farm A aura (-4? x=4 is 4 m from A, 12 m from B).
	_spawn(world, PLAYER, &"building.field", Vector2(4.0, 0.0))
	assert_eq(world.get_farm_field_count(farm), 2, "Farm sees 2 own Fields")
	assert_eq(world.get_farm_field_count(mill), 1, "Mill still sees 1 Field")
	assert_almost_eq(world.get_player_food_income_per_second(PLAYER), (0.35 * 1.5 + 0.6) * food_mult, 0.0001)
	var bd: Dictionary = world.get_passive_income_breakdown(PLAYER)
	assert_almost_eq(float(bd.get("food_per_second", 0.0)), (0.525 + 0.6) * food_mult, 0.0001)


func test_trade_network_trade_hub_and_shipyard_conditions() -> void:
	var world: SkirmishWorld = await _create_world()
	var gold_mult_nation: float = world.get_nation_gold_income_multiplier(PLAYER)
	var food_mult: float = world.get_nation_food_income_multiplier(PLAYER)
	var market: BuildingEntity = _spawn(world, PLAYER, &"building.market", Vector2(8.0, 0.0))
	assert_not_null(market)
	if market == null:
		return
	# Market alone: no living Trader / Merchant Cog -> inactive, 0 gold, no tick payout.
	assert_almost_eq(world.get_player_gold_income_per_second(PLAYER), 0.0, 0.0001, "Market needs trade network")
	var idle_bd: Dictionary = world.get_passive_income_breakdown(PLAYER)
	var market_row: Dictionary = _row(idle_bd, PassiveIncomeRules.SOURCE_KIND_BUILDING, &"building.market", PassiveIncomeRules.RESOURCE_GOLD, market.entity_id)
	assert_false(bool(market_row.get("active", true)))
	assert_eq(market_row.get("reason"), PassiveIncomeRules.REASON_NO_TRADE_NETWORK)
	assert_almost_eq(float(market_row.get("base_rate", 0.0)), 0.25, 0.0001)
	var gold_start: int = int(_food_gold(world)["gold"])
	_advance(world, 10.0)
	assert_eq(int(_food_gold(world)["gold"]), gold_start, "inactive Market banks no gold over 10 s")

	# Living own Trader activates the trade network (+10% Trader, nation gold multiplier).
	var trader: SkirmishUnitEntity = _spawn_trader(world)
	assert_not_null(trader)
	if trader == null:
		return
	var expected_market: float = 0.25 * 1.1 * gold_mult_nation
	assert_almost_eq(world.get_player_gold_income_per_second(PLAYER), expected_market, 0.0001, "Trader activates Market + multiplier chain")
	var active_bd: Dictionary = world.get_passive_income_breakdown(PLAYER)
	var active_row: Dictionary = _row(active_bd, PassiveIncomeRules.SOURCE_KIND_BUILDING, &"building.market", PassiveIncomeRules.RESOURCE_GOLD, market.entity_id)
	assert_true(bool(active_row.get("active", false)))
	assert_eq(active_row.get("reason"), PassiveIncomeRules.REASON_OK)
	assert_eq(active_row.get("condition_kind"), PassiveIncomeRules.KIND_TRADE_NETWORK)
	assert_almost_eq(float(active_row.get("condition_rate", 0.0)), 0.25, 0.0001)
	assert_almost_eq(float(active_row.get("player_multiplier", 0.0)), 1.1 * gold_mult_nation, 0.0001)
	assert_almost_eq(float(active_row.get("effective_rate", 0.0)), expected_market, 0.0001)
	assert_almost_eq(float(active_bd.get("gold_per_second", 0.0)), world.get_player_gold_income_per_second(PLAYER), 0.0001)
	var gold_before: int = int(_food_gold(world)["gold"])
	_advance(world, 10.0)
	assert_eq(int(_food_gold(world)["gold"]), gold_before + int(floor(expected_market * 10.0)), "active Market banks gold")

	# Dead Trader deactivates the network.
	trader.get_state().apply_damage(99999.0)
	assert_almost_eq(world.get_player_gold_income_per_second(PLAYER), 0.0, 0.0001, "dead Trader does not keep network active")
	var stopped_before: int = int(_food_gold(world)["gold"])
	_advance(world, 10.0)
	assert_eq(int(_food_gold(world)["gold"]), stopped_before, "no gold after Trader dies")

	# Merchant Cog activates the trade network; with an own trade hub it also pays 0.35/s.
	var cog: SkirmishUnitEntity = _spawn_ship(world, PLAYER, &"unit.merchant_cog")
	assert_not_null(cog)
	if cog == null:
		return
	var expected_market_cog: float = 0.25 * gold_mult_nation
	var expected_cog: float = 0.35 * gold_mult_nation
	assert_almost_eq(world.get_player_gold_income_per_second(PLAYER), expected_market_cog, 0.0001, "Cog activates Market network (no living Trader multiplier)")
	assert_almost_eq(world.get_player_trade_gold_per_second(PLAYER), expected_cog, 0.0001, "Cog pays with own Market hub")
	var cog_bd: Dictionary = world.get_passive_income_breakdown(PLAYER)
	var cog_row: Dictionary = _row(cog_bd, PassiveIncomeRules.SOURCE_KIND_UNIT, &"unit.merchant_cog", PassiveIncomeRules.RESOURCE_GOLD, cog.entity_id)
	assert_true(bool(cog_row.get("active", false)))
	assert_eq(cog_row.get("condition_kind"), PassiveIncomeRules.KIND_TRADE_HUB)
	assert_eq(cog_row.get("reason"), PassiveIncomeRules.REASON_OK)
	assert_almost_eq(float(cog_row.get("effective_rate", 0.0)), expected_cog, 0.0001)
	assert_almost_eq(float(cog_bd.get("trade_gold_per_second", 0.0)), world.get_player_trade_gold_per_second(PLAYER), 0.0001)
	# Bazaar + Caravanserai join the active trade network.
	_spawn(world, PLAYER, &"building.bazaar", Vector2(11.0, 0.0))
	var caravanserai: BuildingEntity = _spawn(world, PLAYER, &"building.caravanserai", Vector2(14.0, 0.0))
	assert_not_null(caravanserai)
	assert_almost_eq(
		world.get_player_gold_income_per_second(PLAYER),
		(0.25 + 0.5 + 0.3) * gold_mult_nation, 0.0001,
		"Market + Bazaar + Caravanserai all pay with active trade network"
	)
	# Cog tick: building gold and trade gold bank separately per accumulator.
	var combined_before: int = int(_food_gold(world)["gold"])
	var expected_building_gold: float = (0.25 + 0.5 + 0.3) * gold_mult_nation
	_advance(world, 10.0)
	var expected_gain: int = int(floor(expected_building_gold * 10.0)) + int(floor(expected_cog * 10.0))
	assert_eq(int(_food_gold(world)["gold"]), combined_before + expected_gain, "active building + cog gold banked")

	# Destroy all trade hubs: Cog loses its hub condition and pays 0.
	for building: BuildingEntity in world.get_buildings(PLAYER):
		if building.definition != null and PassiveIncomeRules.TRADE_HUB_BUILDING_IDS.has(building.definition.building_id):
			building.get_state().apply_damage(99999.0)
	assert_almost_eq(world.get_player_trade_gold_per_second(PLAYER), 0.0, 0.0001, "Cog needs own completed trade hub")
	assert_almost_eq(world.get_player_gold_income_per_second(PLAYER), 0.0, 0.0001)
	var no_hub_bd: Dictionary = world.get_passive_income_breakdown(PLAYER)
	var cog_no_hub: Dictionary = _row(no_hub_bd, PassiveIncomeRules.SOURCE_KIND_UNIT, &"unit.merchant_cog", PassiveIncomeRules.RESOURCE_GOLD, cog.entity_id)
	assert_eq(cog_no_hub.get("reason"), PassiveIncomeRules.REASON_NO_TRADE_HUB)
	assert_almost_eq(float(cog_no_hub.get("effective_rate", 1.0)), 0.0, 0.0001)
	var no_hub_before: int = int(_food_gold(world)["gold"])
	_advance(world, 10.0)
	assert_eq(int(_food_gold(world)["gold"]), no_hub_before, "Cog without hub banks no gold")

	# Shipyard needs an own living Fishing Boat (enemy boat excluded).
	var shipyard: BuildingEntity = _spawn(world, PLAYER, &"building.shipyard", Vector2(8.0, 6.0))
	assert_not_null(shipyard)
	if shipyard == null:
		return
	assert_almost_eq(world.get_player_food_income_per_second(PLAYER), 0.0, 0.0001, "Shipyard needs Fishing Boat")
	var shipyard_idle: Dictionary = _row(world.get_passive_income_breakdown(PLAYER), PassiveIncomeRules.SOURCE_KIND_BUILDING, &"building.shipyard", PassiveIncomeRules.RESOURCE_FOOD, shipyard.entity_id)
	assert_eq(shipyard_idle.get("reason"), PassiveIncomeRules.REASON_NO_FISHING_BOAT)
	_spawn_ship(world, ENEMY, &"unit.fishing_boat")
	assert_almost_eq(world.get_player_food_income_per_second(PLAYER), 0.0, 0.0001, "enemy Fishing Boat does not activate Shipyard")
	var boat: SkirmishUnitEntity = _spawn_ship(world, PLAYER, &"unit.fishing_boat")
	assert_not_null(boat)
	if boat == null:
		return
	assert_almost_eq(world.get_player_food_income_per_second(PLAYER), 0.3 * food_mult, 0.0001, "own Fishing Boat activates Shipyard")
	var shipyard_active: Dictionary = _row(world.get_passive_income_breakdown(PLAYER), PassiveIncomeRules.SOURCE_KIND_BUILDING, &"building.shipyard", PassiveIncomeRules.RESOURCE_FOOD, shipyard.entity_id)
	assert_true(bool(shipyard_active.get("active", false)))
	assert_eq(shipyard_active.get("reason"), PassiveIncomeRules.REASON_OK)
	var food_before: int = int(_food_gold(world)["food"])
	_advance(world, 10.0)
	assert_eq(int(_food_gold(world)["food"]), food_before + int(floor(0.3 * food_mult * 10.0)), "active Shipyard banks food")
	boat.get_state().apply_damage(99999.0)
	assert_almost_eq(world.get_player_food_income_per_second(PLAYER), 0.0, 0.0001, "dead Fishing Boat deactivates Shipyard")
	var dead_boat_before: int = int(_food_gold(world)["food"])
	_advance(world, 10.0)
	assert_eq(int(_food_gold(world)["food"]), dead_boat_before, "no Shipyard food after boat dies")


func test_territory_income_owned_contested_and_alive() -> void:
	var world: SkirmishWorld = await _create_world(TERRITORY_ON)
	var site_pos: Vector3 = (world.get_capture_site(CROSSROADS).get("position", Vector3.ZERO) as Vector3)
	for offset: Vector3 in [Vector3(0.0, 0.0, 0.0), Vector3(1.5, 0.0, 0.0), Vector3(-1.5, 0.0, 0.0)]:
		_spawn_unit(world, PLAYER, &"unit.militia", site_pos + offset)
	_advance(world, 3.0)
	assert_eq(world.get_site_owner_team(CROSSROADS), 1, "three units capture the crossroads")
	assert_false(world.get_site_contested(CROSSROADS))
	var bd: Dictionary = world.get_passive_income_breakdown(PLAYER)
	var site_row: Dictionary = _row(bd, PassiveIncomeRules.SOURCE_KIND_SITE, CROSSROADS, PassiveIncomeRules.RESOURCE_GOLD)
	assert_true(bool(site_row.get("active", false)), "owned uncontested site row active")
	assert_eq(site_row.get("reason"), PassiveIncomeRules.REASON_OK)
	assert_eq(site_row.get("condition_kind"), PassiveIncomeRules.KIND_SITE_OWNED)
	assert_almost_eq(float(site_row.get("effective_rate", 0.0)), 1.5, 0.0001, "15 gold per 10 s = 1.5/s")
	assert_almost_eq(float(bd.get("site_gold_per_second", 0.0)), 1.5, 0.0001)
	var gold_before: int = int(_food_gold(world)["gold"])
	_advance(world, 10.0)
	assert_eq(int(_food_gold(world)["gold"]), gold_before + 15, "owned uncontested site pays 15 gold per interval")

	# Enemy contest pauses payout (condition false) and freezes accumulator.
	var enemy_unit: SkirmishUnitEntity = _spawn_unit(world, ENEMY, &"unit.militia", site_pos + Vector3(0.0, 0.0, 1.0))
	assert_not_null(enemy_unit)
	_advance(world, 0.3)
	assert_true(world.get_site_contested(CROSSROADS), "hostile unit contests the owned site")
	var contested_bd: Dictionary = world.get_passive_income_breakdown(PLAYER)
	var contested_row: Dictionary = _row(contested_bd, PassiveIncomeRules.SOURCE_KIND_SITE, CROSSROADS, PassiveIncomeRules.RESOURCE_GOLD)
	assert_false(bool(contested_row.get("active", true)), "contested site row inactive")
	assert_eq(contested_row.get("reason"), PassiveIncomeRules.REASON_SITE_CONTESTED)
	assert_almost_eq(float(contested_row.get("effective_rate", 1.0)), 0.0, 0.0001)
	assert_almost_eq(float(contested_bd.get("site_gold_per_second", 1.0)), 0.0, 0.0001)
	var contested_before: int = int(_food_gold(world)["gold"])
	_advance(world, 10.0)
	assert_eq(int(_food_gold(world)["gold"]), contested_before, "contested site pays no trickle")
	# Removing the contest resumes payouts.
	if enemy_unit != null:
		enemy_unit.get_state().apply_damage(99999.0)
	_advance(world, 0.3)
	assert_false(world.get_site_contested(CROSSROADS), "site is uncontested after enemy dies")
	_advance(world, 10.0)
	assert_eq(int(_food_gold(world)["gold"]), contested_before + 15, "trickle resumes after contest ends")

	# Eliminated owning team condition (breakdown check, no tick while flagged).
	var eliminated: Dictionary = world.get("_eliminated_players") as Dictionary
	eliminated[PLAYER] = true
	var eliminated_bd: Dictionary = world.get_passive_income_breakdown(PLAYER)
	var eliminated_row: Dictionary = _row(eliminated_bd, PassiveIncomeRules.SOURCE_KIND_SITE, CROSSROADS, PassiveIncomeRules.RESOURCE_GOLD)
	assert_false(bool(eliminated_row.get("active", true)))
	assert_eq(eliminated_row.get("reason"), PassiveIncomeRules.REASON_SITE_OWNER_ELIMINATED)
	eliminated.erase(PLAYER)
	# Unrelated enemy player never sees team-1 site income.
	var enemy_bd: Dictionary = world.get_passive_income_breakdown(ENEMY)
	var enemy_row: Dictionary = _row(enemy_bd, PassiveIncomeRules.SOURCE_KIND_SITE, CROSSROADS, PassiveIncomeRules.RESOURCE_GOLD)
	assert_eq(enemy_row.get("reason"), PassiveIncomeRules.REASON_SITE_NOT_OWNED)
	assert_almost_eq(float(enemy_bd.get("site_gold_per_second", 1.0)), 0.0, 0.0001)


func test_relic_sunstone_and_mana_crystal_require_living_hero() -> void:
	var world: SkirmishWorld = await _create_world(HEROES_ON)
	var hero: SkirmishUnitEntity = world.get_hero_unit(PLAYER)
	assert_not_null(hero, "Aurelith hero starts with Sunstone")
	if hero == null:
		return
	# Aurelith starts with Sunstone (+10% gold) equipped while alive.
	var market: BuildingEntity = _spawn(world, PLAYER, &"building.market", Vector2(8.0, 0.0))
	assert_not_null(market)
	if market == null:
		return
	_spawn_trader(world)
	var nation_gold: float = world.get_nation_gold_income_multiplier(PLAYER)
	var base_with_trader: float = 0.25 * 1.1 * nation_gold
	assert_almost_eq(world.get_player_gold_income_per_second(PLAYER), base_with_trader * 1.10, 0.0001, "Sunstone alive hero +10% gold")
	var bd: Dictionary = world.get_passive_income_breakdown(PLAYER)
	var sun_row: Dictionary = _row(bd, PassiveIncomeRules.SOURCE_KIND_RELIC, &"relic.sunstone", PassiveIncomeRules.RESOURCE_GOLD)
	assert_true(bool(sun_row.get("active", false)), "Sunstone row active while living hero holds it")
	assert_eq(sun_row.get("condition_kind"), PassiveIncomeRules.KIND_HERO_RELIC)
	assert_eq(sun_row.get("reason"), PassiveIncomeRules.REASON_OK)
	assert_almost_eq(float(sun_row.get("applied_modifier_bonus", 0.0)), 0.10, 0.0001)
	assert_almost_eq(float(sun_row.get("effective_rate", 1.0)), 0.0, 0.0001, "modifier row never double-counts gold")

	# Mana Crystal: pick up with the living hero -> +1 mana/s ticked.
	var mana_pickup: Dictionary = {}
	for raw_pickup: Dictionary in world.get_relic_pickups():
		if StringName(str(raw_pickup.get("relic_id", &""))) == &"relic.mana_crystal":
			mana_pickup = raw_pickup
			break
	assert_false(mana_pickup.is_empty(), "Mana Crystal pickup exists on map")
	if mana_pickup.is_empty():
		return
	hero.global_position = mana_pickup.get("position", Vector3.ZERO) as Vector3
	var pickup_result: Dictionary = world.request_pickup_relic(
		PLAYER, int(mana_pickup.get("entity_id", 0)), hero.entity_id
	)
	assert_true(bool(pickup_result.get("ok", false)), "Mana Crystal equipped: %s" % str(pickup_result))
	var mana_bd: Dictionary = world.get_passive_income_breakdown(PLAYER)
	var mana_row: Dictionary = _row(mana_bd, PassiveIncomeRules.SOURCE_KIND_RELIC, &"relic.mana_crystal", PassiveIncomeRules.RESOURCE_MANA)
	assert_true(bool(mana_row.get("active", false)))
	assert_eq(mana_row.get("reason"), PassiveIncomeRules.REASON_OK)
	assert_almost_eq(float(mana_row.get("effective_rate", 0.0)), 1.0, 0.0001)
	var mana_before: int = world.get_player_mana(PLAYER)
	_advance(world, 2.0)
	assert_eq(world.get_player_mana(PLAYER), mana_before + 2, "living hero + Mana Crystal ticks +1 mana/s")

	# Hero death drops relics: Sunstone multiplier and Mana Crystal income stop.
	world._apply_damage_to_entity(hero, 100000.0, null)
	assert_eq(world.get_hero_unit(PLAYER), null, "hero is dead")
	var dropped_view: Dictionary = world.get_hero_relic(PLAYER)
	assert_true((dropped_view.get("owned_relic_ids", []) as Array).is_empty(), "relics dropped on death")
	assert_almost_eq(
		world.get_player_gold_income_per_second(PLAYER), base_with_trader, 0.0001,
		"dead hero Sunstone multiplier no longer applies"
	)
	var dead_bd: Dictionary = world.get_passive_income_breakdown(PLAYER)
	var dead_sun: Dictionary = _row(dead_bd, PassiveIncomeRules.SOURCE_KIND_RELIC, &"relic.sunstone", PassiveIncomeRules.RESOURCE_GOLD)
	assert_false(bool(dead_sun.get("active", true)), "Sunstone inactive without living hero")
	assert_eq(dead_sun.get("reason"), PassiveIncomeRules.REASON_HERO_NOT_ALIVE)
	assert_almost_eq(float(dead_sun.get("applied_modifier_bonus", 1.0)), 0.0, 0.0001)
	var dead_mana: Dictionary = _row(dead_bd, PassiveIncomeRules.SOURCE_KIND_RELIC, &"relic.mana_crystal", PassiveIncomeRules.RESOURCE_MANA)
	assert_false(bool(dead_mana.get("active", true)), "Mana Crystal inactive without living hero")
	assert_eq(dead_mana.get("reason"), PassiveIncomeRules.REASON_HERO_NOT_ALIVE)
	var mana_after_death: int = world.get_player_mana(PLAYER)
	_advance(world, 2.0)
	assert_eq(world.get_player_mana(PLAYER), mana_after_death, "dead hero pays no Mana Crystal income")
	assert_almost_eq(world.get_passive_income_breakdown(PLAYER).get("mana_per_second", 1.0), 0.0, 0.0001)
	# Enemy (Ironvale, no gold relic) never gets the Sunstone condition.
	var enemy_bd: Dictionary = world.get_passive_income_breakdown(ENEMY)
	var enemy_sun: Dictionary = _row(enemy_bd, PassiveIncomeRules.SOURCE_KIND_RELIC, &"relic.sunstone", PassiveIncomeRules.RESOURCE_GOLD)
	assert_false(bool(enemy_sun.get("active", true)))
	assert_almost_eq(float(enemy_sun.get("applied_modifier_bonus", 1.0)), 0.0, 0.0001)


func test_breakdown_rows_totals_reset_hud_and_inspect_copy() -> void:
	var world: SkirmishWorld = await _create_world()
	var farm: BuildingEntity = _spawn(world, PLAYER, &"building.farm", Vector2(8.0, 0.0))
	_spawn(world, PLAYER, &"building.field", Vector2(11.0, 0.0))
	var market: BuildingEntity = _spawn(world, PLAYER, &"building.market", Vector2(-8.0, 0.0))
	_spawn(world, PLAYER, &"building.shipyard", Vector2(-14.0, 0.0))
	assert_not_null(farm)
	assert_not_null(market)
	var bd_a: Dictionary = world.get_passive_income_breakdown(PLAYER)
	var bd_b: Dictionary = world.get_passive_income_breakdown(PLAYER)
	assert_eq(bd_a.get("rows"), bd_b.get("rows"), "breakdown rows are deterministic across calls")
	var rows: Array = bd_a.get("rows", []) as Array
	assert_greater(float(rows.size()), 0.0, "breakdown has rows")
	var keys: Array[String] = []
	for raw_row: Variant in rows:
		var row: Dictionary = raw_row as Dictionary
		for field: String in ["source_kind", "entity_id", "source_id", "name", "resource_kind", "base_rate", "condition_rate", "effective_rate", "multiplier", "player_multiplier", "active", "reason", "condition_kind", "condition_text", "message", "field_count", "counted_fields", "max_fields", "aura_radius"]:
			assert_true(row.has(field), "row has key %s" % field)
		keys.append("%s:%s:%s:%d" % [
			String(row["source_kind"]), String(row["resource_kind"]),
			String(row["source_id"]), int(row["entity_id"]),
		])
	# Sorted order: building food (farm, shipyard sorted by source id) before building gold (market),
	# then relic gold/mana rows; values are deterministic and active rows sum to getters.
	assert_eq(keys[0], "building:food:building.farm:%d" % farm.entity_id, "food row sorted first")
	assert_true(keys[1].begins_with("building:food:building.shipyard:"), "shipyard food row second")
	assert_true(keys[2].begins_with("building:gold:building.market:"), "market gold row third")
	assert_true(keys[3].begins_with("relic:gold:relic.sunstone:"), "sunstone relic modifier row fourth")
	assert_true(keys[4].begins_with("relic:mana:relic.mana_crystal:"), "mana crystal relic row fifth")
	assert_almost_eq(float(bd_a.get("food_per_second", 0.0)), world.get_player_food_income_per_second(PLAYER), 0.0001)
	assert_almost_eq(float(bd_a.get("gold_per_second", -1.0)), world.get_player_gold_income_per_second(PLAYER), 0.0001)
	assert_almost_eq(float(bd_a.get("trade_gold_per_second", -1.0)), world.get_player_trade_gold_per_second(PLAYER), 0.0001)
	assert_almost_eq(world.get_player_food_income_per_second(PLAYER), 0.35 * world.get_nation_food_income_multiplier(PLAYER), 0.0001, "Farm active via Field")
	assert_almost_eq(world.get_player_gold_income_per_second(PLAYER), 0.0, 0.0001, "Market inactive without network")
	assert_almost_eq(world.get_player_trade_gold_per_second(PLAYER), 0.0, 0.0001)
	var layers: Dictionary = world.get_economy_layers(PLAYER)
	var income: Dictionary = layers.get("income", {}) as Dictionary
	assert_almost_eq(float(income.get("food_per_second", 0.0)), world.get_player_food_income_per_second(PLAYER), 0.0001)
	assert_almost_eq(float(income.get("gold_per_second", 0.0)), 0.0, 0.0001)
	assert_almost_eq(float(income.get("trade_gold_per_second", 0.0)), 0.0, 0.0001)
	# Restart safety: a fresh start_match clears all passive accumulators.
	var reset_map: TestValleyMap = (load("res://scenes/maps/test_valley.tscn") as PackedScene).instantiate() as TestValleyMap
	add_root_node(reset_map)
	await get_scene_tree().process_frame
	var reset_world := SkirmishWorld.new()
	reset_world.name = "PassiveIncomeResetWorld"
	add_root_node(reset_world)
	reset_world.configure(reset_map, NATIONS, {"auto_attack_enabled": false})
	reset_world.set_ai_enabled(false)
	reset_world.set_physics_process(false)
	reset_world._income_accumulators[PLAYER] = 0.75
	reset_world._food_income_accumulators[PLAYER] = 0.5
	reset_world._unit_gold_income_accumulators[PLAYER] = 0.25
	reset_world.start_match()
	assert_true(reset_world._income_accumulators.is_empty(), "building gold accumulator cleared on start_match")
	assert_true(reset_world._food_income_accumulators.is_empty(), "food accumulator cleared on start_match")
	assert_true(reset_world._unit_gold_income_accumulators.is_empty(), "trade accumulator cleared on start_match")
	assert_almost_eq(reset_world.get_player_food_income_per_second(PLAYER), 0.0, 0.0001, "fresh match has no passive income")

	# Inspect pages show condition, aura radius and 0..4 scaling table.
	var farm_text: String = InspectContentBuilder.flatten_page_text(
		InspectContentBuilder.build({"kind": &"building", "id": &"building.farm"})
	)
	for expected: String in ["Field aura", "8 m radius", "+50% per extra Field", "cap 4, max x2.50", "0 Fields: 0/s (inactive)", "1 Field: 0.35/s (x1.00)", "2 Fields: 0.525/s (x1.50)", "3 Fields: 0.7/s (x2.00)", "4+ Fields: 0.875/s (x2.50 cap)", "Needs at least 1 own completed Field within 8 m"]:
		assert_true(farm_text.contains(expected), "Farm inspect shows '%s'" % expected)
	var mill_text: String = InspectContentBuilder.flatten_page_text(
		InspectContentBuilder.build({"kind": &"building", "id": &"building.mill"})
	)
	assert_true(mill_text.contains("Field aura"), "Mill inspect shows Field aura")
	assert_true(mill_text.contains("2 Fields: 0.9/s (x1.50)"), "Mill inspect shows mid table")
	assert_true(mill_text.contains("4+ Fields: 1.5/s (x2.50 cap)"), "Mill inspect shows cap table")
	assert_true(mill_text.contains("Needs at least 1 own completed Field"), "Mill inspect shows condition")
	for hub_id: StringName in [&"building.market", &"building.bazaar", &"building.caravanserai"]:
		var hub_text: String = InspectContentBuilder.flatten_page_text(
			InspectContentBuilder.build({"kind": &"building", "id": hub_id})
		)
		assert_true(hub_text.contains("Needs an active trade network"), "%s inspect shows trade network condition" % String(hub_id))
	var shipyard_text: String = InspectContentBuilder.flatten_page_text(
		InspectContentBuilder.build({"kind": &"building", "id": &"building.shipyard"})
	)
	assert_true(shipyard_text.contains("Needs at least 1 own living Fishing Boat"), "Shipyard inspect shows fishing fleet condition")
	var field_text: String = InspectContentBuilder.flatten_page_text(
		InspectContentBuilder.build({"kind": &"building", "id": &"building.field"})
	)
	assert_true(field_text.contains("affordable wood"), "Field inspect shows replant wood condition")
	var cog_page: Dictionary = InspectContentBuilder.build({"kind": &"unit", "id": &"unit.merchant_cog"})
	var cog_text: String = InspectContentBuilder.flatten_page_text(cog_page)
	assert_true(cog_text.contains("Needs at least 1 own completed Market, Bazaar or Caravanserai"), "Merchant Cog inspect shows trade hub condition")
	assert_true(cog_text.contains("+0.35 gold /s"), "Merchant Cog inspect keeps authored base rate")
	for relic_id: StringName in [&"relic.sunstone", &"relic.mana_crystal"]:
		var relic_text: String = InspectContentBuilder.flatten_page_text(
			InspectContentBuilder.build({"kind": &"relic", "id": relic_id})
		)
		assert_true(relic_text.contains("Living hero equipped"), "%s inspect shows living hero condition" % String(relic_id))
		assert_true(relic_text.contains("Works only while a living hero carries the relic"), "%s inspect shows condition detail" % String(relic_id))

	# Help codex economy section includes the passive conditions card.
	var economy_section: Dictionary = HelpContentBuilder.build_section(&"economy")
	var economy_text: String = JSON.stringify(economy_section)
	for expected: String in ["Passive income conditions", "Field aura (8 m)", "Trade network", "Trade hub", "Fishing fleet", "Owned and uncontested", "Living hero equipped", "Wood to replant", "Active base only"]:
		assert_true(economy_text.contains(expected), "Help economy mentions '%s'" % expected)

	# HUD tooltip passive lines: resource breakdown lines + ResourceHudRates extension.
	var fresh_world: SkirmishWorld = await _create_world()
	_spawn(fresh_world, PLAYER, &"building.farm", Vector2(8.0, 0.0))
	var hud_bd: Dictionary = fresh_world.get_passive_income_breakdown(PLAYER)
	var food_lines: Array[String] = PassiveIncomeRules.format_hud_passive_lines(hud_bd, PassiveIncomeRules.RESOURCE_FOOD)
	assert_eq(food_lines.size(), 1, "one food passive row (Farm)")
	assert_true(food_lines[0].contains("Farm: inactive"), "inactive Farm line shown")
	assert_true(food_lines[0].contains("No own completed Field within aura"), "inactive reason shown")
	assert_true(food_lines[0].contains("Needs at least 1 own completed Field within 8 m"), "condition text shown")
	_spawn(fresh_world, PLAYER, &"building.field", Vector2(11.0, 0.0))
	var active_lines: Array[String] = PassiveIncomeRules.format_hud_passive_lines(
		fresh_world.get_passive_income_breakdown(PLAYER), PassiveIncomeRules.RESOURCE_FOOD
	)
	assert_true(active_lines[0].contains("Farm: +"), "active Farm line shows effective rate")
	assert_true(active_lines[0].contains("food/s"), "active Farm line names resource")
	var tooltip: String = ResourceHudRates.format_tooltip(
		&"food", 0.0, ResourceHudRates.empty_worker_counts(), active_lines
	)
	assert_true(tooltip.contains("Food — Gathering: +0 / min"), "tooltip labels gathering head when passive lines show")
	assert_true(tooltip.contains("\nFarm: +"), "tooltip appends passive condition line")
	assert_true(tooltip.contains("food/s"), "tooltip passive line includes rate")
