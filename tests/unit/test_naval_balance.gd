extends "res://tests/framework/test_case.gd"
## Deterministic naval balance evidence: armed-ship cost-efficiency stays inside
## the global combat band (no S/D outliers and not more cost-efficient than the
## best land unit), and naval counters/roles follow the authored data:
## ram anti-naval bonus, turtle close-range brawler, flagship line breaker,
## range tiers, bombard anti-fortification siege, fire-ship mobility and the
## unarmed cheaper troop transport.

const SHIP_IDS: Array[StringName] = [
	&"unit.fishing_boat", &"unit.war_galley", &"unit.ram_ship", &"unit.fire_ship",
	&"unit.flagship", &"unit.transport_ship", &"unit.scout_skiff",
	&"unit.merchant_cog", &"unit.ballista_galley", &"unit.turtle_ship",
	&"unit.bombard_galleon",
]
const ARMED_SHIP_IDS: Array[StringName] = [
	&"unit.war_galley", &"unit.ram_ship", &"unit.fire_ship", &"unit.flagship",
	&"unit.scout_skiff", &"unit.merchant_cog", &"unit.ballista_galley",
	&"unit.turtle_ship", &"unit.bombard_galleon",
]
const RESOURCE_WEIGHTS: Dictionary = {
	"wood": 1.0, "stone": 1.25, "food": 1.25, "gold": 2.0, "iron": 2.5, "mana": 3.0,
}


func _all_units() -> Array:
	var units: Array = []
	for raw_id: Variant in SkirmishContentRegistry.get_unit_definitions().keys():
		var definition: UnitDefinition = SkirmishContentRegistry.get_unit_definition(
			StringName(str(raw_id))
		)
		if definition != null:
			units.append(definition)
	return units


func _def(unit_id: StringName) -> UnitDefinition:
	var definition: UnitDefinition = SkirmishContentRegistry.get_unit_definition(unit_id)
	assert_not_null(definition, "%s registered" % String(unit_id))
	return definition


func _effective_cost(definition: UnitDefinition) -> float:
	var cost: Dictionary = definition.get_cost()
	var total: float = definition.train_time_seconds
	for kind: String in RESOURCE_WEIGHTS.keys():
		total += float(cost.get(kind, 0)) * float(RESOURCE_WEIGHTS[kind])
	return total


func _raw_dps(definition: UnitDefinition) -> float:
	if definition.attack_damage <= 0.0 or definition.attack_interval <= 0.0:
		return 0.0
	return definition.attack_damage / definition.attack_interval


## Stationary ship-vs-ship DPS: damage matrix x authored naval bonus.
func _duel_dps(attacker: UnitDefinition, target: UnitDefinition) -> float:
	var multiplier: float = DamageMatrix.get_multiplier(
		attacker.damage_type, target.armor_type
	)
	if target.is_naval():
		multiplier *= attacker.damage_multiplier_vs_naval
	return _raw_dps(attacker) * multiplier


func _duel_ttk(attacker: UnitDefinition, target: UnitDefinition) -> float:
	var dps: float = _duel_dps(attacker, target)
	if dps <= 0.0:
		return INF
	return target.max_health / dps


func test_armed_ship_efficiency_stays_in_combat_band_and_below_top_land() -> void:
	var report: Dictionary = BalanceSimulator.new().simulate(_all_units())
	assert_true(bool(report.get("ok", false)), "balance simulator succeeds")
	assert_eq(int(report.get("count", 0)), 69, "all 69 units evaluated")
	assert_eq(int(report.get("combat_count", 0)), 66, "66 combat units form the median pool")
	var rows_by_id: Dictionary = {}
	var land_composites: Array[float] = []
	for raw_row: Variant in report.get("units", []) as Array:
		var row: Dictionary = raw_row as Dictionary
		var row_id: StringName = StringName(str(row.get("id", "")))
		rows_by_id[row_id] = row
		if str(row.get("role", "")) != "naval" and not bool(row.get("non_combat", false)):
			land_composites.append(float(row.get("composite", 0.0)))
	land_composites.sort()
	var top_land: float = land_composites[land_composites.size() - 1] if not land_composites.is_empty() else 0.0
	assert_greater(top_land, 0.3, "top land composite is sane")
	for ship_id: StringName in SHIP_IDS:
		assert_true(rows_by_id.has(ship_id), "%s present in balance report" % String(ship_id))
	var top_ship: float = 0.0
	for ship_id: StringName in ARMED_SHIP_IDS:
		var row: Dictionary = rows_by_id.get(ship_id, {}) as Dictionary
		assert_false(bool(row.get("non_combat", true)), "%s counts as a combat ship" % String(ship_id))
		var composite_index: float = float(row.get("composite_index", 0.0))
		assert_true(composite_index >= 0.75 and composite_index <= 1.35,
			"%s composite index %.2f stays inside the combat band" % [String(ship_id), composite_index])
		var tier: String = str(row.get("tier", ""))
		assert_true(tier != "S" and tier != "D",
			"%s tier %s is not a degenerate S/D outlier" % [String(ship_id), tier])
		top_ship = maxf(top_ship, float(row.get("composite", 0.0)))
	# Ships are water-locked; no ship may be strictly more cost-efficient than
	# the best land combat unit on the simulator's neutral metrics.
	assert_true(top_ship <= top_land + 0.01,
		"top ship composite %.4f <= top land %.4f + 0.01" % [top_ship, top_land])
	var outliers: Dictionary = report.get("outliers", {}) as Dictionary
	assert_true((outliers.get("above", []) as Array).is_empty(), "no composite outliers above")
	assert_true((outliers.get("below", []) as Array).is_empty(), "no composite outliers below")
	# Transport/fishing boat stay excluded from the combat median pool.
	var transport_row: Dictionary = rows_by_id.get(&"unit.transport_ship", {}) as Dictionary
	assert_true(bool(transport_row.get("non_combat", false)), "transport excluded from combat pool")
	assert_almost_eq(float(transport_row.get("dps_raw", -1.0)), 0.0, 0.0001, "transport is unarmed")
	assert_true(bool((rows_by_id.get(&"unit.fishing_boat", {}) as Dictionary).get("non_combat", false)),
		"fishing boat excluded from combat pool")


func test_naval_counter_matchups_roles_and_transport_economy() -> void:
	var war_galley: UnitDefinition = _def(&"unit.war_galley")
	var ram_ship: UnitDefinition = _def(&"unit.ram_ship")
	var fire_ship: UnitDefinition = _def(&"unit.fire_ship")
	var flagship: UnitDefinition = _def(&"unit.flagship")
	var scout_skiff: UnitDefinition = _def(&"unit.scout_skiff")
	var ballista_galley: UnitDefinition = _def(&"unit.ballista_galley")
	var turtle_ship: UnitDefinition = _def(&"unit.turtle_ship")
	var bombard_galleon: UnitDefinition = _def(&"unit.bombard_galleon")
	var transport_ship: UnitDefinition = _def(&"unit.transport_ship")
	assert_almost_eq(ram_ship.damage_multiplier_vs_naval, 1.5, 0.0001, "ram anti-naval bonus")
	assert_almost_eq(turtle_ship.damage_multiplier_vs_naval, 1.35, 0.0001, "turtle anti-naval bonus")
	assert_almost_eq(_duel_dps(ram_ship, war_galley), 32.0, 0.05, "ram deals 32 DPS vs war galley")
	assert_almost_eq(_duel_dps(war_galley, ram_ship), 20.0 / 1.15, 0.05, "galley has no naval bonus")
	var ram_vs_galley: float = _duel_ttk(ram_ship, war_galley)
	var galley_vs_ram: float = _duel_ttk(war_galley, ram_ship)
	assert_less_equal(ram_vs_galley, 8.5, "ram sinks a war galley quickly in melee")
	assert_greater(galley_vs_ram, ram_vs_galley * 2.0, "war galley loses a stationary brawl to the ram")
	# Turtle closes the anti-ram matchup; flagship is the heavier line breaker.
	assert_greater(_duel_ttk(ram_ship, turtle_ship), _duel_ttk(turtle_ship, ram_ship),
		"turtle ship beats ram ship in a stationary brawl")
	assert_greater(_duel_ttk(ram_ship, flagship), _duel_ttk(flagship, ram_ship),
		"flagship beats ram ship in a stationary brawl")
	assert_greater(_effective_cost(flagship), _effective_cost(ram_ship),
		"flagship pays more than the ram for its line-breaking edge")
	# Range tiers create kiting/coastal-bombardment counterplay.
	assert_greater(war_galley.attack_range, ram_ship.attack_range * 4.0, "galley outranges the ram")
	assert_greater(war_galley.attack_range, turtle_ship.attack_range, "galley outranges the turtle")
	assert_greater(ballista_galley.attack_range, bombard_galleon.attack_range, "ballista is the longest-range ship")
	assert_greater(ballista_galley.attack_range, flagship.attack_range, "ballista outranges the flagship")
	assert_greater(fire_ship.move_speed, ram_ship.move_speed, "fire ship outruns the ram")
	assert_greater(fire_ship.move_speed, war_galley.move_speed, "fire ship outruns the war galley")
	assert_greater(scout_skiff.move_speed, fire_ship.move_speed, "scout skiff is the fastest ship")
	# Bombard galleon carries siege damage for coastal fortifications.
	var bombard_vs_fortified: float = DamageMatrix.get_multiplier(
		bombard_galleon.damage_type, &"fortified"
	)
	var galley_vs_fortified: float = DamageMatrix.get_multiplier(
		war_galley.damage_type, &"fortified"
	)
	assert_greater(bombard_vs_fortified, galley_vs_fortified * 2.0,
		"bombard siege damage greatly outpaces slash vs fortified targets")
	assert_false(TransportRules.can_embark_unit(bombard_galleon), "siege ship is not cargo")
	assert_true(TransportRules.can_embark_unit(_def(&"unit.militia")), "militia can board transport")
	# Troop transport is the cheap unarmed logistic hull vs armed ships.
	assert_almost_eq(transport_ship.attack_damage, 0.0, 0.0001, "transport unarmed")
	assert_eq(transport_ship.transport_capacity, 5, "base cargo 5")
	assert_eq(transport_ship.population_cost, 1, "transport pop 1")
	assert_greater(_effective_cost(transport_ship), _effective_cost(scout_skiff),
		"scout skiff is the cheapest armed hull")
	assert_greater(_effective_cost(war_galley), _effective_cost(transport_ship),
		"troop transport is cheaper than a war galley")
	assert_greater(_effective_cost(flagship), _effective_cost(war_galley),
		"war galley cheaper than flagship")
	assert_greater(_effective_cost(turtle_ship), _effective_cost(ram_ship),
		"turtle ship pays a premium over the ram")
