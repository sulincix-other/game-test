extends "res://tests/framework/test_case.gd"
## Unit tests for SiegeRules (wall physics, breach ratios, ram/bombard bonuses)
## and AmphibiousRules (ship landing, docks, fords, ford crossings).

const WOODEN_WALL_PATH: String = "res://data/buildings/wooden_wall.tres"
const STONE_WALL_PATH: String = "res://data/buildings/stone_wall.tres"
const REINFORCED_WALL_PATH: String = "res://data/buildings/reinforced_wall.tres"
const TEST_VALLEY_PATH: String = "res://data/maps/test_valley.tres"


func test_wall_and_fortification_detection() -> void:
	var stone_wall: BuildingDefinition = load(STONE_WALL_PATH) as BuildingDefinition
	assert_not_null(stone_wall)
	if stone_wall != null:
		assert_true(SiegeRules.is_wall_definition(stone_wall))
		assert_true(SiegeRules.is_fortification(stone_wall))
	var campfire: BuildingDefinition = load("res://data/buildings/campfire.tres") as BuildingDefinition
	assert_not_null(campfire)
	if campfire != null:
		assert_false(SiegeRules.is_wall_definition(campfire))
	assert_false(SiegeRules.is_wall_definition(null))
	assert_false(SiegeRules.is_fortification(null))
	assert_true(SiegeRules.is_fortification({"armor_type": &"fortified"}))
	assert_true(SiegeRules.is_fortification({"building_id": &"building.any"}))
	assert_false(SiegeRules.is_fortification({"armor_type": &"light"}))


func test_wall_damage_multipliers_for_ram_bombard_siege_and_infantry() -> void:
	var wall: Dictionary = {"armor_type": &"fortified", "blocks_movement": true}
	var fortified_keep: Dictionary = {"armor_type": &"fortified"}
	var light_unit: Dictionary = {"armor_type": &"light"}
	var infantry: Dictionary = {"role": &"infantry", "tags": []}
	var siege_role: Dictionary = {"role": &"siege", "tags": []}
	var ram: Dictionary = {"role": &"siege", "tags": [&"ram"]}
	var bombard: Dictionary = {"role": &"siege", "tags": [&"bombard"]}
	var artillery: Dictionary = {"role": &"siege", "tags": [&"artillery"]}
	var tag_only_ram: Dictionary = {"role": &"infantry", "tags": [&"ram"]}
	assert_almost_eq(SiegeRules.get_wall_damage_multiplier(infantry, wall), 0.5)
	assert_almost_eq(SiegeRules.get_wall_damage_multiplier(infantry, fortified_keep), 1.0, 0.0001, "non-walls are not penalized")
	assert_almost_eq(SiegeRules.get_wall_damage_multiplier(infantry, light_unit), 1.0, 0.0001)
	assert_almost_eq(SiegeRules.get_wall_damage_multiplier(siege_role, wall), 1.25)
	assert_almost_eq(SiegeRules.get_wall_damage_multiplier(ram, wall), 2.0, 0.0001, "role 1.25 × ram 1.6")
	assert_almost_eq(SiegeRules.get_wall_damage_multiplier(bombard, wall), 1.75, 0.0001)
	assert_almost_eq(SiegeRules.get_wall_damage_multiplier(artillery, wall), 1.6875, 0.0001)
	assert_almost_eq(SiegeRules.get_wall_damage_multiplier(tag_only_ram, wall), 1.6, 0.0001)
	assert_almost_eq(SiegeRules.get_wall_damage_multiplier(infantry, wall, {"ignore_wall_penalty": true}), 1.0)
	assert_true(SiegeRules.is_siege_attacker(ram))
	assert_true(SiegeRules.is_siege_attacker(siege_role))
	assert_false(SiegeRules.is_siege_attacker(infantry))
	assert_eq(SiegeRules.get_siege_keyword(ram), &"ram")
	assert_eq(SiegeRules.get_siege_keyword(bombard), &"bombard")
	assert_eq(SiegeRules.get_siege_keyword(siege_role), &"siege")
	assert_eq(SiegeRules.get_siege_keyword(infantry), &"none")


func test_compute_wall_damage_combines_matrix_and_siege_physics() -> void:
	var ram_def: Dictionary = {"role": &"siege", "tags": [&"ram"], "damage_type": &"siege", "bonus_damage_by_tag": {}}
	var wall_def: Dictionary = {"armor_type": &"fortified", "blocks_movement": true, "tags": []}
	var ram_hit: Dictionary = SiegeRules.compute_wall_damage(ram_def, wall_def, 34.0, {"attacker_id": 5, "target_id": 6})
	assert_almost_eq(float(ram_hit["matrix_multiplier"]), 1.5)
	assert_almost_eq(float(ram_hit["wall_multiplier"]), 2.0)
	assert_almost_eq(float(ram_hit["pre_siege_damage"]), 51.0)
	assert_almost_eq(float(ram_hit["damage"]), 102.0)
	assert_almost_eq(float(ram_hit["total_multiplier"]), 3.0)
	assert_almost_eq(float(ram_hit["raw_damage"]), 34.0)
	assert_eq(ram_hit["siege_keyword"], &"ram")
	assert_eq(int(ram_hit["attacker_id"]), 5)

	var militia: Dictionary = {"role": &"infantry", "damage_type": &"slash", "bonus_damage_by_tag": {}}
	var wall_chip: Dictionary = SiegeRules.compute_wall_damage(militia, wall_def, 20.0)
	assert_almost_eq(float(wall_chip["damage"]), 5.0, 0.0001, "slash 0.5 × non-siege 0.5 = 0.25")
	assert_almost_eq(float(wall_chip["wall_multiplier"]), 0.5)
	var field_hit: Dictionary = SiegeRules.compute_wall_damage(militia, {"armor_type": &"light"}, 20.0)
	assert_almost_eq(float(field_hit["damage"]), 20.0, 0.0001, "no siege penalty vs field units")
	assert_almost_eq(float(field_hit["wall_multiplier"]), 1.0)


func test_breach_ratio_and_movement_blocking() -> void:
	var wall: Dictionary = {"blocks_movement": true, "armor_type": &"fortified"}
	assert_almost_eq(SiegeRules.get_breach_threshold(480.0), 168.0)
	assert_almost_eq(SiegeRules.get_breach_threshold(0.0), 0.0)
	assert_false(SiegeRules.is_breached(168.1, 480.0))
	assert_true(SiegeRules.is_breached(168.0, 480.0), "breach threshold is inclusive")
	assert_true(SiegeRules.is_breached(100.0, 480.0))
	assert_true(SiegeRules.is_breached(0.0, 480.0))
	assert_false(SiegeRules.is_breached(50.0, 0.0))
	assert_almost_eq(SiegeRules.get_health_ratio(240.0, 480.0), 0.5)
	assert_almost_eq(SiegeRules.get_health_ratio(-5.0, 480.0), 0.0)
	assert_almost_eq(SiegeRules.get_health_ratio(NAN, 480.0), 0.0)
	assert_true(SiegeRules.blocks_movement(wall, 480.0, 480.0))
	assert_true(SiegeRules.blocks_movement(wall, 169.0, 480.0))
	assert_false(SiegeRules.blocks_movement(wall, 168.0, 480.0), "breached walls open a gap")
	assert_false(SiegeRules.blocks_movement(wall, 0.0, 480.0))
	assert_false(SiegeRules.blocks_movement({"blocks_movement": false}, 480.0, 480.0))

	var state: Dictionary = SiegeRules.get_breach_state(wall, 150.0, 480.0)
	assert_true(bool(state["is_wall"]))
	assert_true(bool(state["is_breached"]))
	assert_false(bool(state["blocks_movement"]))
	assert_almost_eq(float(state["breach_threshold"]), 168.0)
	assert_almost_eq(float(state["health_ratio"]), 150.0 / 480.0, 0.0001)
	var intact: Dictionary = SiegeRules.get_breach_state(wall, 400.0, 480.0)
	assert_false(bool(intact["is_breached"]))
	assert_true(bool(intact["blocks_movement"]))


func test_authored_wall_definitions_and_ram_breach_sequence() -> void:
	var wooden: BuildingDefinition = load(WOODEN_WALL_PATH) as BuildingDefinition
	var stone: BuildingDefinition = load(STONE_WALL_PATH) as BuildingDefinition
	var reinforced: BuildingDefinition = load(REINFORCED_WALL_PATH) as BuildingDefinition
	assert_not_null(wooden)
	assert_not_null(stone)
	assert_not_null(reinforced)
	if wooden == null or stone == null or reinforced == null:
		return
	assert_almost_eq(SiegeRules.get_breach_threshold(wooden.max_health), 77.0)
	assert_almost_eq(SiegeRules.get_breach_threshold(stone.max_health), 168.0)
	assert_almost_eq(SiegeRules.get_breach_threshold(reinforced.max_health), 266.0)
	var ram: UnitDefinition = load("res://data/units/battering_ram.tres") as UnitDefinition
	assert_not_null(ram)
	if ram == null:
		return
	var ram_def: Dictionary = {"role": ram.role, "tags": [&"ram"], "damage_type": &"siege", "bonus_damage_by_tag": {}}
	var wall_def: Dictionary = {"armor_type": &"fortified", "blocks_movement": true, "tags": []}
	var damage: float = float(SiegeRules.compute_wall_damage(ram_def, wall_def, ram.attack_damage)["damage"])
	assert_almost_eq(damage, 102.0, 0.001)
	var health: float = stone.max_health
	var hits: int = 0
	while SiegeRules.blocks_movement(wall_def, health, stone.max_health) and hits < 10:
		health = maxf(health - damage, 0.0)
		hits += 1
	assert_eq(hits, 4, "battering ram breaches a 480 HP stone wall in 4 hits (72 HP left)")
	assert_true(SiegeRules.is_breached(health, stone.max_health))


func test_amphibious_landing_validation_shore_dock_ford() -> void:
	var ship := Vector3(10.0, -0.35, -6.0)
	var shore := Vector3(12.0, 0.8, -6.0)
	var shore_result: Dictionary = AmphibiousRules.validate_landing(ship, shore)
	assert_true(bool(shore_result["ok"]))
	assert_eq(shore_result["reason"], &"ok")
	assert_eq(shore_result["kind"], &"shore")
	assert_almost_eq(float(shore_result["distance"]), 2.0, 0.0001, "height is ignored for landing distance")
	assert_almost_eq(float(shore_result["max_distance"]), AmphibiousRules.DEFAULT_MAX_LANDING_DISTANCE)
	assert_true(AmphibiousRules.can_land(ship, shore))

	var far: Dictionary = AmphibiousRules.validate_landing(ship, Vector3(13.5, 0.0, -6.0))
	assert_false(bool(far["ok"]))
	assert_eq(far["reason"], &"too_far")
	assert_false(AmphibiousRules.can_land(ship, Vector3(13.5, 0.0, -6.0)))
	var water: Dictionary = AmphibiousRules.validate_landing(ship, shore, {"target_is_water": true})
	assert_eq(water["reason"], &"target_in_water")
	var blocked: Dictionary = AmphibiousRules.validate_landing(ship, shore, {"landing_blocked": true})
	assert_eq(blocked["reason"], &"blocked")
	var invalid: Dictionary = AmphibiousRules.validate_landing(Vector3(NAN, 0.0, 0.0), shore)
	assert_eq(invalid["reason"], &"invalid_position")
	var extended: Dictionary = AmphibiousRules.validate_landing(ship, Vector3(14.0, 0.0, -6.0), {"max_distance": 4.5})
	assert_true(bool(extended["ok"]))

	var dock: Dictionary = AmphibiousRules.validate_landing(ship, shore, {"near_dock": true})
	assert_true(bool(dock["ok"]))
	assert_eq(dock["kind"], &"dock")
	var dead_dock: Dictionary = AmphibiousRules.validate_landing(ship, shore, {"near_dock": true, "dock_alive": false})
	assert_eq(dead_dock["reason"], &"dock_invalid")
	var unfinished_dock: Dictionary = AmphibiousRules.validate_landing(ship, shore, {"near_dock": true, "dock_constructed": false})
	assert_eq(unfinished_dock["reason"], &"dock_invalid")
	var enemy_dock: Dictionary = AmphibiousRules.validate_landing(ship, shore, {"near_dock": true, "dock_owned": false})
	assert_eq(enemy_dock["reason"], &"dock_invalid")
	var ford: Dictionary = AmphibiousRules.validate_landing(ship, shore, {"is_ford": true})
	assert_eq(ford["kind"], &"ford")
	var ford_and_dock: Dictionary = AmphibiousRules.validate_landing(ship, shore, {"is_ford": true, "near_dock": true})
	assert_eq(ford_and_dock["kind"], &"dock", "docks take priority over fords")

	var dock_ok: Dictionary = AmphibiousRules.validate_dock_landing(ship, Vector3(13.0, 0.0, -6.0))
	assert_true(bool(dock_ok["ok"]))
	assert_eq(dock_ok["kind"], &"dock")
	var dock_far: Dictionary = AmphibiousRules.validate_dock_landing(ship, Vector3(14.0, 0.0, -6.0))
	assert_false(bool(dock_far["ok"]))
	assert_eq(dock_far["reason"], &"too_far")
	assert_eq(dock_far["kind"], &"none")
	var dock_wide: Dictionary = AmphibiousRules.validate_dock_landing(ship, Vector3(14.0, 0.0, -6.0), {"dock_radius": 5.0})
	assert_true(bool(dock_wide["ok"]))


func test_landing_target_selection() -> void:
	var ship := Vector3.ZERO
	var candidates: Array = [
		Vector3(5.0, 0.0, 0.0),
		{"position": Vector3(1.5, 0.0, 0.0), "kind": &"ford"},
		{"position": Vector3(2.5, 0.0, 0.0)},
		{"position": Vector3(0.5, 0.0, 0.0), "is_water": true},
		{"position": Vector3(0.2, 0.0, 0.0), "blocked": true},
		{"position": Vector3(NAN, 0.0, 0.0)},
	]
	var target: Dictionary = AmphibiousRules.get_landing_target(ship, candidates)
	assert_true(bool(target["ok"]))
	assert_eq(target["kind"], &"ford")
	assert_eq(target["position"], Vector3(1.5, 0.0, 0.0))
	assert_almost_eq(float(target["distance"]), 1.5)
	var dock_pick: Dictionary = AmphibiousRules.get_landing_target(
		ship, [Vector3(1.0, 0.0, 0.0), {"position": Vector3(2.0, 0.0, 0.0), "kind": "dock"}], {"near_dock": false, "dock_radius": 3.2}
	)
	assert_true(bool(dock_pick["ok"]))
	assert_eq(dock_pick["kind"], &"shore", "nearest valid candidate wins")
	var none: Dictionary = AmphibiousRules.get_landing_target(ship, [Vector3(9.0, 0.0, 0.0)])
	assert_false(bool(none["ok"]))
	assert_eq(none["reason"], &"too_far")
	var empty: Dictionary = AmphibiousRules.get_landing_target(ship, [])
	assert_false(bool(empty["ok"]))


func test_ford_positions_and_crossing_rules() -> void:
	var map_definition: Dictionary = {"ford_points": PackedVector2Array([Vector2(2.0, 3.0)]), "ford_radius": 1.8}
	assert_true(AmphibiousRules.is_ford_position(map_definition, 2.5, 3.0))
	assert_true(AmphibiousRules.is_ford_position(map_definition, 3.8, 3.0))
	assert_false(AmphibiousRules.is_ford_position(map_definition, 4.2, 3.0))
	assert_false(AmphibiousRules.is_ford_position(null, 2.0, 3.0))
	assert_false(AmphibiousRules.is_ford_position({"ford_points": PackedVector2Array(), "ford_radius": 1.8}, 0.0, 0.0))
	var valley: MapDefinition = load(TEST_VALLEY_PATH) as MapDefinition
	assert_not_null(valley)
	if valley != null and valley.ford_points.size() > 0:
		var ford_point: Vector2 = valley.ford_points[0]
		assert_true(AmphibiousRules.is_ford_position(valley, ford_point.x, ford_point.y))
		assert_false(AmphibiousRules.is_ford_position(valley, ford_point.x + valley.ford_radius * 3.0, ford_point.y + valley.ford_radius * 3.0))

	var ford_center := Vector3(0.0, 0.0, 0.0)
	assert_true(AmphibiousRules.is_in_ford(Vector3(1.8, 0.0, 0.0), ford_center, 1.8))
	assert_false(AmphibiousRules.is_in_ford(Vector3(1.81, 0.0, 0.0), ford_center, 1.8))
	assert_almost_eq(AmphibiousRules.get_ford_speed_multiplier(true), 0.65)
	assert_almost_eq(AmphibiousRules.get_ford_speed_multiplier(false), 1.0)

	var approach: Dictionary = AmphibiousRules.validate_ford_crossing(Vector3(-4.0, 0.0, 0.0), Vector3(4.0, 0.0, 0.0), ford_center, 1.8)
	assert_true(bool(approach["ok"]))
	assert_eq(approach["reason"], &"ok")
	assert_false(bool(approach["in_ford"]), "unit starts on the bank")
	assert_almost_eq(float(approach["speed_multiplier"]), 1.0)
	assert_almost_eq(float(approach["distance_in_ford"]), 1.8, 0.0001)
	var wading: Dictionary = AmphibiousRules.validate_ford_crossing(Vector3(0.5, 0.0, 0.0), Vector3(4.0, 0.0, 0.0), ford_center, 1.8)
	assert_true(bool(wading["ok"]))
	assert_true(bool(wading["in_ford"]))
	assert_almost_eq(float(wading["speed_multiplier"]), 0.65)
	var dry_path: Dictionary = AmphibiousRules.validate_ford_crossing(Vector3(-4.0, 0.0, 5.0), Vector3(4.0, 0.0, 5.0), ford_center, 1.8)
	assert_false(bool(dry_path["ok"]))
	assert_eq(dry_path["reason"], &"no_ford")
	var bad_ford: Dictionary = AmphibiousRules.validate_ford_crossing(Vector3(-1.0, 0.0, 0.0), Vector3(1.0, 0.0, 0.0), ford_center, 0.0)
	assert_eq(bad_ford["reason"], &"invalid_ford")
	var bad_position: Dictionary = AmphibiousRules.validate_ford_crossing(Vector3(NAN, 0.0, 0.0), Vector3(1.0, 0.0, 0.0), ford_center, 1.8)
	assert_eq(bad_position["reason"], &"invalid_position")
