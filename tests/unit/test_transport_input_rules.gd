extends "res://tests/framework/test_case.gd"
## Pure/unit tests for SkirmishTransportInput multi-select boarding and landing
## aggregation: board as many eligible units as capacity allows in selection
## order, report remaining counts + cause, classify siege/hero/too-far/full
## without per-unit spam, and keep landing behavior unchanged.

const PLAYER: int = 1
const SHIP_ID: int = 500
const TRANSPORT_DEF: StringName = &"unit.transport_ship"
const MILITIA_DEF: StringName = &"unit.militia"
const CATAPULT_DEF: StringName = &"unit.catapult"
const HERO_DEF: StringName = &"unit.militia"


class StubUnit extends Node3D:
	var entity_id: int = 0
	var owner_player_id: int = 1
	var definition: UnitDefinition = null
	var hero: bool = false
	var alive: bool = true

	func is_alive() -> bool:
		return alive

	func get_display_name() -> String:
		return definition.display_name if definition != null else "Unit"


class StubShip extends StubUnit:
	func get_display_name() -> String:
		return definition.display_name if definition != null else "Ship"


class StubWorld extends RefCounted:
	var ships: Dictionary = {}
	var units: Dictionary = {}
	var passengers: Dictionary = {}
	var capacities: Dictionary = {}
	var landing_ok: bool = true
	var landing_reason: StringName = &"too_far"
	var feedback: Array[String] = []
	var embark_queries: int = 0

	func register_ship(ship: StubShip, capacity: int) -> void:
		ships[ship.entity_id] = ship
		capacities[ship.entity_id] = capacity
		passengers[ship.entity_id] = 0

	func register_unit(unit: StubUnit) -> void:
		units[unit.entity_id] = unit

	func get_ship_transport_capacity(ship_id: int) -> int:
		return int(capacities.get(ship_id, 0))

	func get_ship_passenger_count(ship_id: int) -> int:
		return int(passengers.get(ship_id, 0))

	func get_ship_free_transport_slots(ship_id: int) -> int:
		return maxi(get_ship_transport_capacity(ship_id) - get_ship_passenger_count(ship_id), 0)

	func _block_reason(player_id: int, ship_id: int, unit_id: int) -> StringName:
		embark_queries += 1
		var ship: StubShip = ships.get(ship_id) as StubShip
		var unit: StubUnit = units.get(unit_id) as StubUnit
		if ship == null or unit == null or not unit.alive or unit.owner_player_id != player_id:
			return &"rejected"
		if unit.hero:
			return &"hero"
		if TransportRules.is_siege_weapon(unit.definition):
			return &"siege"
		if not TransportRules.can_embark_unit(unit.definition):
			return &"ineligible"
		if get_ship_free_transport_slots(ship_id) <= 0:
			return &"capacity_full"
		var distance: float = Vector2(
			unit.global_position.x - ship.global_position.x,
			unit.global_position.z - ship.global_position.z
		).length()
		if distance > AmphibiousRules.DEFAULT_DOCK_INTERACTION_RADIUS + 0.0001:
			return &"too_far"
		return &""

	func can_embark_unit_on_ship(player_id: int, ship_id: int, unit_id: int) -> bool:
		return _block_reason(player_id, ship_id, unit_id) == &""

	func request_embark_unit(player_id: int, ship_id: int, unit_id: int) -> bool:
		if not can_embark_unit_on_ship(player_id, ship_id, unit_id):
			return false
		passengers[ship_id] = int(passengers.get(ship_id, 0)) + 1
		var unit: StubUnit = units.get(unit_id) as StubUnit
		if unit != null:
			unit.alive = false
		feedback.append("embarked %d" % unit_id)
		return true

	func validate_ship_landing(_ship_id: int, _position: Vector3) -> Dictionary:
		if landing_ok:
			return {"ok": true, "reason": &"ok"}
		return {"ok": false, "reason": landing_reason}

	func request_ship_landing(
		_player_id: int, ship_id: int, _position: Vector3
	) -> Dictionary:
		if not landing_ok or get_ship_passenger_count(ship_id) <= 0:
			return {"ok": false, "reason": &"too_far"}
		passengers[ship_id] = int(passengers.get(ship_id, 0)) - 1
		return {"ok": true, "reason": &"ok", "ship_id": ship_id}


func _def(unit_id: StringName) -> UnitDefinition:
	return SkirmishContentRegistry.get_unit_definition(unit_id)


func _make_unit(unit_id: int, definition_id: StringName, pos: Vector3 = Vector3.ZERO, hero: bool = false) -> StubUnit:
	var unit := StubUnit.new()
	unit.entity_id = unit_id
	unit.owner_player_id = PLAYER
	unit.definition = _def(definition_id)
	unit.hero = hero
	if hero:
		unit.set_meta(&"is_hero", true)
	unit.position = pos
	add_root_node(unit)
	return unit


func _make_ship(pos: Vector3 = Vector3.ZERO) -> StubShip:
	var ship := StubShip.new()
	ship.entity_id = SHIP_ID
	ship.owner_player_id = PLAYER
	ship.definition = _def(TRANSPORT_DEF)
	ship.position = pos
	add_root_node(ship)
	return ship


func _setup(capacity: int = 5) -> Dictionary:
	var world := StubWorld.new()
	var ship: StubShip = _make_ship()
	world.register_ship(ship, capacity)
	return {"world": world, "ship": ship}


func _add(world: StubWorld, unit: StubUnit) -> StubUnit:
	world.register_unit(unit)
	return unit


func test_multi_select_boards_until_capacity_and_reports_remaining() -> void:
	var fixture: Dictionary = _setup(3)
	var world: StubWorld = fixture["world"] as StubWorld
	var ship: StubShip = fixture["ship"] as StubShip
	var units: Array = []
	for index: int in range(5):
		units.append(_add(world, _make_unit(10 + index, MILITIA_DEF, Vector3(0.5, 0.0, 0.0))))
	var result: Dictionary = SkirmishTransportInput.try_command_result(
		world, PLAYER, units, ship, &"unit", PLAYER, {}
	)
	assert_true(bool(result.get("consumed", false)), "boarding right-click consumed")
	assert_eq(StringName(str(result.get("kind", &""))), &"board")
	assert_eq(int(result.get("boarded", 0)), 3, "three units board up to capacity")
	assert_eq(int(result.get("remaining", 0)), 2, "two units remain")
	assert_eq(StringName(str(result.get("reason", &""))), &"capacity_full")
	assert_eq(str(result.get("message", "")), "Embarked 3 / 5; 2 left (capacity full).")
	assert_true(bool(result.get("is_error", false)), "partial boarding is flagged as warning/error")
	assert_eq(world.get_ship_passenger_count(SHIP_ID), 3)
	assert_true(units[0].alive == false and units[2].alive == false, "first three in selection order boarded")
	assert_true(units[3].alive and units[4].alive, "remaining units stay on the field")
	# Two gate checks per boarded unit (classify + request); the capacity-full
	# tail is counted without any further world gate calls.
	assert_true(world.embark_queries <= 6, "capacity-full tail is not re-queried per unit: %d" % world.embark_queries)


func test_all_eligible_units_board_with_cargo_summary() -> void:
	var fixture: Dictionary = _setup(5)
	var world: StubWorld = fixture["world"] as StubWorld
	var ship: StubShip = fixture["ship"] as StubShip
	var units: Array = [
		_add(world, _make_unit(21, MILITIA_DEF, Vector3(0.4, 0.0, 0.0))),
		_add(world, _make_unit(22, &"unit.archer", Vector3(0.8, 0.0, 0.0))),
		_add(world, _make_unit(23, &"unit.worker", Vector3(1.2, 0.0, 0.0))),
	]
	var result: Dictionary = SkirmishTransportInput.try_command_result(
		world, PLAYER, units, ship, &"unit", PLAYER, {}
	)
	assert_eq(int(result.get("boarded", 0)), 3)
	assert_eq(int(result.get("remaining", 0)), 0)
	assert_false(bool(result.get("is_error", true)), "full boarding success is not an error")
	assert_eq(str(result.get("message", "")), "Embarked 3 / 3 on Troop Transport (Cargo 3 / 5).")
	assert_true(SkirmishTransportInput.try_command(world, PLAYER, [], ship, &"unit", PLAYER, {}) == false,
		"empty selection does not consume the right-click")


func test_mixed_selection_reports_siege_and_keeps_eligible_boarded() -> void:
	var fixture: Dictionary = _setup(5)
	var world: StubWorld = fixture["world"] as StubWorld
	var ship: StubShip = fixture["ship"] as StubShip
	var catapult: StubUnit = _add(world, _make_unit(31, CATAPULT_DEF, Vector3(0.5, 0.0, 0.0)))
	var first: StubUnit = _add(world, _make_unit(32, MILITIA_DEF, Vector3(0.6, 0.0, 0.0)))
	var second: StubUnit = _add(world, _make_unit(33, MILITIA_DEF, Vector3(0.7, 0.0, 0.0)))
	var result: Dictionary = SkirmishTransportInput.try_command_result(
		world, PLAYER, [catapult, first, second], ship, &"unit", PLAYER, {}
	)
	assert_eq(int(result.get("boarded", 0)), 2, "eligible units still board after a rejected siege unit")
	assert_eq(int(result.get("remaining", 0)), 1)
	assert_eq(StringName(str(result.get("reason", &""))), &"siege")
	assert_eq(str(result.get("message", "")), "Embarked 2 / 3; 1 left (siege weapons cannot board).")
	assert_true(catapult.alive, "siege weapon stays on the field")
	assert_false(first.alive or second.alive, "infantry boarded")
	# All-rejected selection gives a specific failure cause and consumes the click.
	var fixture2: Dictionary = _setup(5)
	var world2: StubWorld = fixture2["world"] as StubWorld
	var ship2: StubShip = fixture2["ship"] as StubShip
	var only_catapult: StubUnit = _add(world2, _make_unit(34, CATAPULT_DEF))
	var rejected: Dictionary = SkirmishTransportInput.try_command_result(
		world2, PLAYER, [only_catapult], ship2, &"unit", PLAYER, {}
	)
	assert_true(bool(rejected.get("consumed", false)), "rejected boarding is still consumed")
	assert_eq(int(rejected.get("boarded", 0)), 0)
	assert_true(bool(rejected.get("is_error", false)))
	assert_eq(str(rejected.get("message", "")), "Siege weapons cannot board transports.")
	assert_true(only_catapult.alive, "nothing boarded")


func test_hero_too_far_and_full_ship_failures_are_specific() -> void:
	var fixture: Dictionary = _setup(5)
	var world: StubWorld = fixture["world"] as StubWorld
	var ship: StubShip = fixture["ship"] as StubShip
	var hero: StubUnit = _add(world, _make_unit(41, HERO_DEF, Vector3(0.5, 0.0, 0.0), true))
	var hero_result: Dictionary = SkirmishTransportInput.try_command_result(
		world, PLAYER, [hero], ship, &"unit", PLAYER, {}
	)
	assert_eq(StringName(str(hero_result.get("reason", &""))), &"hero")
	assert_eq(str(hero_result.get("message", "")), "Heroes cannot board transports.")
	var far: StubUnit = _add(world, _make_unit(42, MILITIA_DEF, Vector3(9.0, 0.0, 0.0)))
	var far_result: Dictionary = SkirmishTransportInput.try_command_result(
		world, PLAYER, [far], ship, &"unit", PLAYER, {}
	)
	assert_eq(StringName(str(far_result.get("reason", &""))), &"too_far")
	assert_true(str(far_result.get("message", "")).contains("within 3.2 m"), "too-far message names interaction radius")
	assert_true(far.alive, "distant unit did not board")
	# Fill the ship then try two fresh nearby units: single full-ship failure.
	for index: int in range(5):
		_add(world, _make_unit(50 + index, MILITIA_DEF, Vector3(0.4, 0.0, 0.0)))
		world.request_embark_unit(PLAYER, SHIP_ID, 50 + index)
	assert_eq(world.get_ship_free_transport_slots(SHIP_ID), 0)
	var late_a: StubUnit = _add(world, _make_unit(61, MILITIA_DEF, Vector3(0.3, 0.0, 0.0)))
	var late_b: StubUnit = _add(world, _make_unit(62, MILITIA_DEF, Vector3(0.3, 0.0, 0.0)))
	var full_result: Dictionary = SkirmishTransportInput.try_command_result(
		world, PLAYER, [late_a, late_b], ship, &"unit", PLAYER, {}
	)
	assert_eq(StringName(str(full_result.get("reason", &""))), &"capacity_full")
	assert_eq(str(full_result.get("message", "")), "Ship is full (5 / 5); no unit embarked.")
	assert_true(late_a.alive and late_b.alive, "no unit vanished on a full ship")


func test_landing_unloads_next_passenger_and_ignores_invalid_targets() -> void:
	var fixture: Dictionary = _setup(5)
	var world: StubWorld = fixture["world"] as StubWorld
	var ship: StubShip = fixture["ship"] as StubShip
	for index: int in range(2):
		_add(world, _make_unit(70 + index, MILITIA_DEF, Vector3(0.4, 0.0, 0.0)))
		world.request_embark_unit(PLAYER, SHIP_ID, 70 + index)
	var ground: Dictionary = {"hit": true, "position": Vector3(3.0, 0.0, 0.0)}
	var landed: Dictionary = SkirmishTransportInput.try_command_result(
		world, PLAYER, [ship], null, &"", 0, ground
	)
	assert_true(bool(landed.get("consumed", false)), "valid landing consumed")
	assert_eq(StringName(str(landed.get("kind", &""))), &"land")
	assert_eq(int(landed.get("landed", 0)), 1, "one passenger lands per click")
	assert_eq(str(landed.get("message", "")), "Landed 1 passenger from Troop Transport (Cargo 1 / 5).")
	assert_eq(world.get_ship_passenger_count(SHIP_ID), 1, "cargo decremented")
	# invalid landing target falls through to normal movement (not consumed)
	world.landing_ok = false
	var invalid: Dictionary = SkirmishTransportInput.try_command_result(
		world, PLAYER, [ship], null, &"", 0, ground
	)
	assert_false(bool(invalid.get("consumed", true)), "invalid landing is not consumed")
	assert_eq(int(invalid.get("landed", 0)), 0)
	# Right-clicking a unit with ships-only selection never lands / consumes.
	world.landing_ok = true
	var unit_target: StubUnit = _add(world, _make_unit(79, MILITIA_DEF))
	var unit_click: Dictionary = SkirmishTransportInput.try_command_result(
		world, PLAYER, [ship], unit_target, &"unit", PLAYER, ground
	)
	assert_false(bool(unit_click.get("consumed", true)), "unit target is not a landing click")
	# No ground hit falls through as well.
	var no_ground: Dictionary = SkirmishTransportInput.try_command_result(
		world, PLAYER, [ship], null, &"", 0, {"hit": false}
	)
	assert_false(bool(no_ground.get("consumed", true)), "missing ground pick is not consumed")


func test_mixed_selection_can_click_the_selected_ship_to_board() -> void:
	# Box-selecting a transport together with land units then right-clicking
	# the selected transport must board the land units (cursor already shows
	# EMBARK for this mixed selection).
	var fixture: Dictionary = _setup(5)
	var world: StubWorld = fixture["world"] as StubWorld
	var ship: StubShip = fixture["ship"] as StubShip
	var first: StubUnit = _add(world, _make_unit(81, MILITIA_DEF, Vector3(0.4, 0.0, 0.0)))
	var second: StubUnit = _add(world, _make_unit(82, &"unit.archer", Vector3(0.6, 0.0, 0.0)))
	var result: Dictionary = SkirmishTransportInput.try_command_result(
		world, PLAYER, [ship, first, second], ship, &"unit", PLAYER, {}
	)
	assert_true(bool(result.get("consumed", false)), "mixed selection click on selected ship is consumed")
	assert_eq(StringName(str(result.get("kind", &""))), &"board")
	assert_eq(int(result.get("boarded", 0)), 2, "land units boarded while the ship stays afloat")
	assert_eq(world.get_ship_passenger_count(SHIP_ID), 2)
	assert_eq(str(result.get("message", "")), "Embarked 2 / 2 on Troop Transport (Cargo 2 / 5).")
	assert_false(first.alive or second.alive, "land units left the field")
	# Selecting only ships and right-clicking one never enters boarding.
	var fixture2: Dictionary = _setup(5)
	var world2: StubWorld = fixture2["world"] as StubWorld
	var ship2: StubShip = fixture2["ship"] as StubShip
	var ships_only: Dictionary = SkirmishTransportInput.try_command_result(
		world2, PLAYER, [ship2], ship2, &"unit", PLAYER, {}
	)
	assert_false(bool(ships_only.get("consumed", true)), "ship-only selection never boards")


func test_blocked_landing_messages_are_specific_and_water_stays_move() -> void:
	var fixture: Dictionary = _setup(5)
	var world: StubWorld = fixture["world"] as StubWorld
	var ship: StubShip = fixture["ship"] as StubShip
	for index: int in range(2):
		_add(world, _make_unit(90 + index, MILITIA_DEF, Vector3(0.4, 0.0, 0.0)))
		world.request_embark_unit(PLAYER, SHIP_ID, 90 + index)
	var ground: Dictionary = {"hit": true, "position": Vector3(4.5, 0.0, 0.0)}
	world.landing_ok = false
	world.landing_reason = &"too_far"
	var far: Dictionary = SkirmishTransportInput.try_command_result(
		world, PLAYER, [ship], null, &"", 0, ground
	)
	assert_false(bool(far.get("consumed", true)), "too-far landing still falls through in the pure router")
	assert_true(bool(far.get("blocking_landing", false)), "too-far dry landing is flagged as blocking")
	assert_true(bool(far.get("is_error", false)))
	assert_eq(
		str(far.get("message", "")),
		"No land spot within 2.6 m — move closer to shore, own Dock or ford."
	)
	world.landing_reason = &"blocked"
	var blocked: Dictionary = SkirmishTransportInput.try_command_result(
		world, PLAYER, [ship], null, &"", 0, ground
	)
	assert_eq(str(blocked.get("message", "")), "No land spot there — the landing is blocked.")
	world.landing_reason = &"dock_invalid"
	var dock_invalid: Dictionary = SkirmishTransportInput.try_command_result(
		world, PLAYER, [ship], null, &"", 0, ground
	)
	assert_eq(
		str(dock_invalid.get("message", "")),
		"Cannot land at that Dock — it must be your own completed Dock."
	)
	# Clicking water stays a move fallthrough with no landing error message.
	world.landing_reason = &"target_in_water"
	var water: Dictionary = SkirmishTransportInput.try_command_result(
		world, PLAYER, [ship], null, &"", 0, ground
	)
	assert_false(bool(water.get("consumed", true)), "water click falls through to ship move")
	assert_false(bool(water.get("blocking_landing", true)), "water click is not a blocking landing")
	assert_eq(str(water.get("message", "")), "", "water click has no landing failure toast")
	assert_eq(world.get_ship_passenger_count(SHIP_ID), 2, "failed landings never unload cargo")


func test_group_transport_line_formatting() -> void:
	assert_eq(SkirmishHudFormat.format_group_transport_line(0, 3, 0, 0, 0), "", "no ships -> empty")
	assert_eq(
		SkirmishHudFormat.format_group_transport_line(1, 2, 0, 0, 5),
		"Cargo 0 / 5  ·  Right-click own ship to embark land units",
		"mixed transport + land selection shows cargo and boarding hint"
	)
	assert_eq(
		SkirmishHudFormat.format_group_transport_line(2, 0, 1, 3, 8),
		"Cargo 3 / 8 across 2 ships  ·  Right-click shore to land",
		"multi-ship selection sums cargo and shows landing hint"
	)
	assert_eq(
		SkirmishHudFormat.format_group_transport_line(1, 1, 1, 5, 5),
		"Cargo 5 / 5  ·  Right-click ship to embark, shore to land",
		"loaded mixed selection keeps both actions on one compact line"
	)
	assert_less_equal(
		float(SkirmishHudFormat.format_group_transport_line(1, 1, 1, 5, 5).length()),
		64.0, "loaded mixed selection stays within the 64-char status line budget"
	)
