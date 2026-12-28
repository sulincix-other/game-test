extends "res://tests/framework/test_case.gd"
## Live SkirmishWorld integration matrix for troop transport ships:
## base/legacy capacity, siege exclusion, boarding to capacity, dynamic
## owner-scoped upgrades (5 -> 8 -> 12), landing health/slot semantics and
## configure/new-match reset.

const PLAYER: int = 1
const ENEMY: int = 2
const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const TRANSPORT_ID: StringName = &"unit.transport_ship"
const LEGACY_SHIP_ID: StringName = &"unit.war_galley"
const REINFORCED_TECH: StringName = &"tech.reinforced_transports"
const ARMORED_TECH: StringName = &"tech.armored_transports"
const SIEGE_IDS: Array[StringName] = [
	&"unit.catapult", &"unit.trebuchet", &"unit.battering_ram",
	&"unit.ballista", &"unit.scorpion", &"unit.bombard", &"unit.fire_thrower",
]
const BOARDING_IDS: Array[StringName] = [
	&"unit.worker", &"unit.militia", &"unit.archer", &"unit.cavalry", &"unit.healer",
]


func _create_world(ai_enabled: bool = false) -> SkirmishWorld:
	var map_scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "TransportShipWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(ai_enabled)
	world.start_match()
	world.set_physics_process(false)
	return world


func _planar(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _find_shore_pair(world: SkirmishWorld) -> Array[Vector3]:
	var definition: MapDefinition = world.get_map_definition()
	if definition == null or definition.water_radius <= 0.0:
		return []
	var bounds: Rect2 = world.get_bounds()
	for step: int in range(64):
		var angle: float = TAU * float(step) / 64.0
		var edge: float = TerrainShape.water_edge_radius(definition, angle)
		for land_outset: float in [0.7, 1.0, 1.3, 1.6, 1.9]:
			var lx: float = definition.water_center.x + cos(angle) * (edge + land_outset)
			var lz: float = definition.water_center.y + sin(angle) * (edge + land_outset)
			if not bounds.has_point(Vector2(lx, lz)):
				continue
			if world.is_water_position(lx, lz):
				continue
			if world.is_position_blocked_by_wall(lx, lz):
				continue
			var land_pos := Vector3(lx, 0.0, lz)
			for ship_inset: float in [1.8, 1.4, 1.0, 0.6, 0.3]:
				var sx: float = definition.water_center.x + cos(angle) * (edge - ship_inset)
				var sz: float = definition.water_center.y + sin(angle) * (edge - ship_inset)
				if not world.is_water_position(sx, sz) or not world.is_naval_water_position(sx, sz, 0.1):
					continue
				var ship_pos := Vector3(sx, 0.0, sz)
				if _planar(ship_pos, land_pos) > 2.1:
					continue
				return [ship_pos, land_pos]
	return []


func _spawn_ship(world: SkirmishWorld, player_id: int, unit_id: StringName, pos: Vector3) -> SkirmishUnitEntity:
	var ship: SkirmishUnitEntity = world._spawn_unit(player_id, unit_id, pos) as SkirmishUnitEntity
	assert_not_null(ship, "%s spawned for player %d" % [String(unit_id), player_id])
	return ship


func _spawn_land(world: SkirmishWorld, player_id: int, unit_id: StringName, pos: Vector3) -> SkirmishUnitEntity:
	var unit: SkirmishUnitEntity = world._spawn_unit(player_id, unit_id, pos) as SkirmishUnitEntity
	if unit != null and _planar(unit.global_position, pos) > 3.2:
		# Keep near-ship tests deterministic even if the spot was occupied.
		unit.global_position = pos
	return unit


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
		assert_true(bool(result.get("ok", false)), "age advance: %s" % str(result))
		if not bool(result.get("ok", false)):
			return
		var remaining: float = next_age.advance_time_seconds + 0.2
		while remaining > 0.0 and not world.is_match_over():
			var slice: float = minf(0.1, remaining)
			world.advance(slice)
			remaining -= slice


func _spawn_dock(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	var anchor := Vector3.ZERO
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			anchor = building.global_position
			break
	var dock: BuildingEntity = world._spawn_building(
		player_id, &"building.dock", anchor + Vector3(9.0, 0.0, 9.0), true
	) as BuildingEntity
	assert_not_null(dock, "Dock spawned for player %d" % player_id)
	return dock


func _top_up(world: SkirmishWorld, player_id: int) -> void:
	world.deposit_resource(player_id, &"wood", 800)
	world.deposit_resource(player_id, &"stone", 800)
	world.deposit_resource(player_id, &"gold", 800)
	world.deposit_resource(player_id, &"food", 800)


func _research(world: SkirmishWorld, player_id: int, tech_id: StringName) -> void:
	var definition: TechnologyDefinition = world.get_technology_definition(tech_id)
	assert_not_null(definition, "tech %s exists" % String(tech_id))
	if definition == null:
		return
	_top_up(world, player_id)
	var result: Dictionary = world.request_research(player_id, tech_id)
	assert_eq(result, {"ok": true, "reason": &"ok"}, "research %s" % String(tech_id))
	if not bool(result.get("ok", false)):
		return
	world.advance(definition.research_time_seconds + 0.2)
	assert_true(world.get_researched_technologies(player_id).has(tech_id), "%s completed" % String(tech_id))


func _feedback_tail(feedbacks: Array) -> String:
	if feedbacks.is_empty():
		return ""
	return str(feedbacks[feedbacks.size() - 1])


func test_capacity_base_legacy_and_public_getters() -> void:
	var world: SkirmishWorld = await _create_world()
	var shore: Array[Vector3] = _find_shore_pair(world)
	assert_eq(shore.size(), 2, "test map has a lake shore pair")
	if shore.size() < 2:
		return
	var ship_pos: Vector3 = shore[0]
	var land_pos: Vector3 = shore[1]
	var transport: SkirmishUnitEntity = _spawn_ship(world, PLAYER, TRANSPORT_ID, ship_pos)
	var legacy: SkirmishUnitEntity = _spawn_ship(world, ENEMY, LEGACY_SHIP_ID, ship_pos)
	var land: SkirmishUnitEntity = _spawn_land(world, PLAYER, &"unit.militia", land_pos)
	if transport == null or legacy == null or land == null:
		return
	assert_eq(world.get_transport_capacity_bonus(PLAYER), 0)
	assert_eq(world.get_transport_capacity_bonus(ENEMY), 0)
	assert_eq(world.get_ship_transport_capacity(transport.entity_id), 5, "transport ship base capacity 5")
	assert_eq(world.get_ship_max_capacity(transport.entity_id), 5, "alias matches")
	assert_eq(world.get_ship_free_transport_slots(transport.entity_id), 5)
	assert_eq(legacy.definition.transport_capacity, 0, "legacy ship keeps authored default 0")
	assert_eq(world.get_ship_transport_capacity(legacy.entity_id), 4, "legacy ship base fallback 4")
	assert_eq(world.get_ship_free_transport_slots(legacy.entity_id), 4)
	assert_eq(world.get_ship_transport_capacity(land.entity_id), 0, "land unit is not a ship")
	assert_eq(world.get_ship_free_transport_slots(land.entity_id), 0)
	assert_eq(world.get_ship_transport_capacity(999999), 0, "unknown ship id")
	assert_eq(world.get_ship_transport_capacity(-5), 0)
	assert_eq(world.get_ship_free_transport_slots(999999), 0)
	assert_false(world.can_embark_unit_on_ship(PLAYER, transport.entity_id, 999999))
	assert_false(world.can_embark_unit_on_ship(PLAYER, 999999, land.entity_id))


func test_siege_rejected_and_non_siege_land_units_board_to_five_then_full() -> void:
	var world: SkirmishWorld = await _create_world()
	var shore: Array[Vector3] = _find_shore_pair(world)
	if shore.size() < 2:
		assert_true(false, "shore pair required")
		return
	var ship_pos: Vector3 = shore[0]
	var land_pos: Vector3 = shore[1]
	var ship: SkirmishUnitEntity = _spawn_ship(world, PLAYER, TRANSPORT_ID, ship_pos)
	if ship == null:
		return
	var feedbacks: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		if player_id == PLAYER:
			feedbacks.append([message, is_error]))
	# Every authored siege weapon is rejected with clear feedback and stays on field.
	for siege_id: StringName in SIEGE_IDS:
		var siege: SkirmishUnitEntity = _spawn_land(world, PLAYER, siege_id, land_pos)
		assert_not_null(siege, "siege %s spawned" % String(siege_id))
		if siege == null:
			continue
		assert_true(TransportRules.is_siege_weapon(siege.definition), "%s is siege" % String(siege_id))
		assert_false(world.can_embark_unit_on_ship(PLAYER, ship.entity_id, siege.entity_id))
		feedbacks.clear()
		assert_false(
			world.request_embark_unit(PLAYER, ship.entity_id, siege.entity_id),
			"%s rejected" % String(siege_id)
		)
		assert_eq(world.get_ship_passenger_count(ship.entity_id), 0)
		assert_not_null(world.get_unit_by_id(siege.entity_id), "%s remains on field" % String(siege_id))
		assert_true(
			_feedback_tail(feedbacks).contains("Siege weapons cannot board transports."),
			"siege feedback: %s" % _feedback_tail(feedbacks)
		)
		siege.get_state().apply_damage(9999.0)
	# Role/tag-based siege rejection through a synthetic definition.
	var tag_siege := UnitDefinition.new()
	tag_siege.unit_id = &"unit.test_tag_siege"
	tag_siege.display_name = "Tag Siege"
	tag_siege.role = &"infantry"
	tag_siege.model_key = &"unit.militia"
	tag_siege.tags = [&"siege"] as Array[StringName]
	var synthetic: SkirmishUnitEntity = world._spawn_unit_with_definition(PLAYER, tag_siege, land_pos) as SkirmishUnitEntity
	assert_not_null(synthetic, "synthetic tag siege spawned")
	if synthetic != null:
		feedbacks.clear()
		assert_false(world.request_embark_unit(PLAYER, ship.entity_id, synthetic.entity_id))
		assert_true(
			_feedback_tail(feedbacks).contains("Siege weapons cannot board transports."),
			"tag siege feedback: %s" % _feedback_tail(feedbacks)
		)
		synthetic.get_state().apply_damage(9999.0)
	# Five non-siege land units (worker, infantry, ranged, cavalry, support) board in order.
	var boarded_ids: Array[StringName] = []
	for unit_id: StringName in BOARDING_IDS:
		var unit: SkirmishUnitEntity = _spawn_land(world, PLAYER, unit_id, land_pos)
		assert_not_null(unit, "%s spawned" % String(unit_id))
		if unit == null:
			continue
		assert_true(
			world.can_embark_unit_on_ship(PLAYER, ship.entity_id, unit.entity_id),
			"%s embark gate true" % String(unit_id)
		)
		feedbacks.clear()
		assert_true(
			world.request_embark_unit(PLAYER, ship.entity_id, unit.entity_id),
			"%s embarked" % String(unit_id)
		)
		assert_null(world.get_unit_by_id(unit.entity_id), "%s left the field" % String(unit_id))
		assert_eq(world.get_ship_passenger_count(ship.entity_id), boarded_ids.size() + 1)
		boarded_ids.append(unit_id)
	assert_eq(world.get_ship_passenger_count(ship.entity_id), 5, "five passengers boarded")
	assert_eq(world.get_ship_free_transport_slots(ship.entity_id), 0, "no free slots at 5")
	assert_eq(world.get_ship_transport_capacity(ship.entity_id), 5)
	var cargo: Array[Dictionary] = world.get_ship_cargo(ship.entity_id)
	assert_eq(cargo.size(), 5)
	for index: int in range(mini(cargo.size(), boarded_ids.size())):
		assert_eq(cargo[index]["unit_id"], boarded_ids[index], "cargo order %d" % index)
	# Sixth passenger is rejected as full and stays alive.
	var sixth: SkirmishUnitEntity = _spawn_land(world, PLAYER, &"unit.swordsman", land_pos)
	assert_not_null(sixth)
	if sixth == null:
		return
	assert_false(world.can_embark_unit_on_ship(PLAYER, ship.entity_id, sixth.entity_id), "full gate false")
	feedbacks.clear()
	assert_false(world.request_embark_unit(PLAYER, ship.entity_id, sixth.entity_id), "sixth rejected")
	assert_eq(world.get_ship_passenger_count(ship.entity_id), 5)
	assert_not_null(world.get_unit_by_id(sixth.entity_id), "sixth stays on field")
	assert_true(
		_feedback_tail(feedbacks).contains("already full") and _feedback_tail(feedbacks).contains("5 / 5"),
		"full feedback: %s" % _feedback_tail(feedbacks)
	)
	# Returned cargo is a defensive copy.
	var cargo_copy: Array[Dictionary] = world.get_ship_cargo(ship.entity_id)
	cargo_copy[0]["unit_id"] = &"unit.hacked"
	assert_eq(world.get_ship_cargo(ship.entity_id)[0]["unit_id"], boarded_ids[0], "cargo copy isolated")


func test_transport_upgrades_immediate_owner_scoped_and_prerequisites() -> void:
	var world: SkirmishWorld = await _create_world()
	var shore: Array[Vector3] = _find_shore_pair(world)
	if shore.size() < 2:
		assert_true(false, "shore pair required")
		return
	var ship_pos: Vector3 = shore[0]
	var land_pos: Vector3 = shore[1]
	var transport: SkirmishUnitEntity = _spawn_ship(world, PLAYER, TRANSPORT_ID, ship_pos)
	var center: Vector2 = world.get_map_definition().water_center
	var enemy_pos := Vector3(center.x, 0.0, center.y)
	if not world.is_naval_water_position(enemy_pos.x, enemy_pos.z, 0.1):
		enemy_pos = ship_pos
	var enemy_transport: SkirmishUnitEntity = _spawn_ship(world, ENEMY, TRANSPORT_ID, enemy_pos)
	if transport == null or enemy_transport == null:
		return
	var feedbacks: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		if player_id == PLAYER:
			feedbacks.append([message, is_error]))
	assert_eq(world.get_ship_transport_capacity(transport.entity_id), 5)
	assert_eq(world.get_ship_transport_capacity(enemy_transport.entity_id), 5)
	# Board 5 units before any upgrade.
	for unit_id: StringName in BOARDING_IDS:
		var unit: SkirmishUnitEntity = _spawn_land(world, PLAYER, unit_id, land_pos)
		if unit == null:
			continue
		assert_true(world.request_embark_unit(PLAYER, transport.entity_id, unit.entity_id))
	assert_eq(world.get_ship_passenger_count(transport.entity_id), 5)
	assert_eq(world.get_ship_free_transport_slots(transport.entity_id), 0)
	_spawn_dock(world, PLAYER)
	_force_advance_age(world, PLAYER, 2)
	assert_eq(world.get_current_age(PLAYER), &"age.feudal")
	_top_up(world, PLAYER)
	assert_eq(
		world.can_research(PLAYER, ARMORED_TECH), {"ok": false, "reason": &"age_locked"},
		"armored transports is Castle-gated"
	)
	assert_eq(world.can_research(PLAYER, REINFORCED_TECH), {"ok": true, "reason": &"ok"})
	_research(world, PLAYER, REINFORCED_TECH)
	assert_eq(world.get_researched_technologies(PLAYER).has(REINFORCED_TECH), true)
	assert_eq(world.get_transport_capacity_bonus(PLAYER), 3, "+3 bonus from reinforced transports")
	assert_eq(world.get_ship_transport_capacity(transport.entity_id), 8, "existing ship grows 5 -> 8 immediately")
	assert_eq(world.get_ship_free_transport_slots(transport.entity_id), 3, "5 passengers leave 3 of 8 slots")
	assert_eq(world.get_transport_capacity_bonus(ENEMY), 0, "enemy did not research")
	assert_eq(world.get_ship_transport_capacity(enemy_transport.entity_id), 5, "owner-scoped capacity")
	# Three more units fit up to 8; the ninth is rejected as full 8 / 8.
	for index: int in range(3):
		var unit: SkirmishUnitEntity = _spawn_land(world, PLAYER, &"unit.swordsman", land_pos)
		if unit == null:
			continue
		var ok: bool = world.request_embark_unit(PLAYER, transport.entity_id, unit.entity_id)
		assert_true(ok, "passenger %d of 8 boards" % (6 + index))
	assert_eq(world.get_ship_passenger_count(transport.entity_id), 8)
	assert_eq(world.get_ship_free_transport_slots(transport.entity_id), 0)
	var ninth: SkirmishUnitEntity = _spawn_land(world, PLAYER, &"unit.spearman", land_pos)
	if ninth != null:
		feedbacks.clear()
		assert_false(world.request_embark_unit(PLAYER, transport.entity_id, ninth.entity_id))
		assert_true(
			_feedback_tail(feedbacks).contains("already full") and _feedback_tail(feedbacks).contains("8 / 8"),
			"full 8/8 feedback: %s" % _feedback_tail(feedbacks)
		)
		ninth.get_state().apply_damage(9999.0)
	# Enemy reaches Castle without the first upgrade: prerequisite is enforced.
	_spawn_dock(world, ENEMY)
	_force_advance_age(world, ENEMY, 3)
	assert_eq(world.get_current_age(ENEMY), &"age.castle")
	_top_up(world, ENEMY)
	assert_eq(
		world.can_research(ENEMY, ARMORED_TECH),
		{"ok": false, "reason": &"missing_prerequisite"},
		"armored transports requires reinforced transports"
	)
	assert_eq(world.request_research(ENEMY, ARMORED_TECH), {"ok": false, "reason": &"missing_prerequisite"})
	assert_eq(world.get_ship_transport_capacity(enemy_transport.entity_id), 5)
	# Player unlocks Castle, researches armored transports: existing ship 8 -> 12.
	_force_advance_age(world, PLAYER, 3)
	assert_eq(world.get_current_age(PLAYER), &"age.castle")
	_research(world, PLAYER, ARMORED_TECH)
	assert_eq(world.get_researched_technologies(PLAYER).has(ARMORED_TECH), true)
	assert_eq(world.get_transport_capacity_bonus(PLAYER), 7, "+3 +4 = +7 bonus")
	assert_eq(world.get_ship_transport_capacity(transport.entity_id), 12, "existing ship grows 8 -> 12 immediately")
	assert_eq(world.get_ship_free_transport_slots(transport.entity_id), 4, "8 passengers leave 4 of 12 slots")
	assert_eq(world.get_ship_transport_capacity(enemy_transport.entity_id), 5, "enemy still base 5")
	for index: int in range(4):
		var unit: SkirmishUnitEntity = _spawn_land(world, PLAYER, &"unit.militia", land_pos)
		if unit == null:
			continue
		assert_true(
			world.request_embark_unit(PLAYER, transport.entity_id, unit.entity_id),
			"passenger %d of 12 boards" % (9 + index)
		)
	assert_eq(world.get_ship_passenger_count(transport.entity_id), 12)
	var thirteenth: SkirmishUnitEntity = _spawn_land(world, PLAYER, &"unit.archer", land_pos)
	if thirteenth != null:
		feedbacks.clear()
		assert_false(world.request_embark_unit(PLAYER, transport.entity_id, thirteenth.entity_id))
		assert_true(
			_feedback_tail(feedbacks).contains("already full") and _feedback_tail(feedbacks).contains("12 / 12"),
			"full 12/12 feedback: %s" % _feedback_tail(feedbacks)
		)


func test_landing_preserves_health_and_frees_slot_semantics() -> void:
	var world: SkirmishWorld = await _create_world()
	var shore: Array[Vector3] = _find_shore_pair(world)
	if shore.size() < 2:
		assert_true(false, "shore pair required")
		return
	var ship_pos: Vector3 = shore[0]
	var land_pos: Vector3 = shore[1]
	var ship: SkirmishUnitEntity = _spawn_ship(world, PLAYER, TRANSPORT_ID, ship_pos)
	var militia: SkirmishUnitEntity = _spawn_land(world, PLAYER, &"unit.militia", land_pos)
	if ship == null or militia == null:
		return
	assert_eq(world.request_ship_landing(99, ship.entity_id, land_pos).get("reason"), &"invalid_ship")
	militia.get_state().apply_damage(20.0)
	var saved_health: float = militia.get_health()
	assert_true(saved_health < militia.get_max_health(), "militia is damaged before boarding")
	assert_true(world.request_embark_unit(PLAYER, ship.entity_id, militia.entity_id))
	var archer: SkirmishUnitEntity = _spawn_land(world, PLAYER, &"unit.archer", land_pos)
	assert_not_null(archer)
	if archer != null:
		assert_true(world.request_embark_unit(PLAYER, ship.entity_id, archer.entity_id))
	assert_eq(world.get_ship_passenger_count(ship.entity_id), 2)
	assert_eq(world.get_ship_free_transport_slots(ship.entity_id), 3)
	var landing: Dictionary = world.request_ship_landing(PLAYER, ship.entity_id, land_pos)
	assert_true(bool(landing.get("ok", false)), "first shore landing succeeds: %s" % str(landing))
	assert_eq(landing.get("kind"), AmphibiousRules.KIND_SHORE)
	assert_eq(landing.get("unit_id"), &"unit.militia", "next passenger lands")
	assert_almost_eq(float(landing.get("health", 0.0)), saved_health, 0.01, "payload keeps saved health")
	var landed: SkirmishUnitEntity = world.get_unit_by_id(int(landing.get("entity_id", 0)))
	assert_not_null(landed, "passenger lands as a live unit")
	if landed != null:
		assert_almost_eq(landed.get_health(), saved_health, 0.01, "landed unit health preserved")
		assert_eq(landed.owner_player_id, PLAYER)
		assert_false(landed.is_naval())
		assert_almost_eq(landed.get_max_health(), militia.get_max_health(), 0.01)
		assert_less_equal(_planar(landed.global_position, land_pos), 2.0)
	assert_eq(world.get_ship_passenger_count(ship.entity_id), 1, "slot freed after landing")
	assert_eq(world.get_ship_free_transport_slots(ship.entity_id), 4)
	var second: Dictionary = world.request_ship_landing(PLAYER, ship.entity_id, land_pos)
	assert_true(bool(second.get("ok", false)), "second passenger lands")
	assert_eq(second.get("unit_id"), &"unit.archer")
	assert_eq(world.get_ship_passenger_count(ship.entity_id), 0)
	assert_eq(world.get_ship_free_transport_slots(ship.entity_id), 5)
	# Invalid landings keep existing validation semantics.
	var center: Vector2 = world.get_map_definition().water_center
	var water_check: Dictionary = world.request_ship_landing(
		PLAYER, ship.entity_id, Vector3(center.x, 0.0, center.y)
	)
	assert_false(bool(water_check.get("ok", false)))
	assert_eq(water_check.get("reason"), AmphibiousRules.REASON_TARGET_IN_WATER)
	assert_false(bool(world.request_ship_landing(ENEMY, ship.entity_id, land_pos).get("ok", false)), "wrong owner rejected")


func test_invalid_owner_hero_naval_distance_and_ids_rejected() -> void:
	var world: SkirmishWorld = await _create_world()
	var shore: Array[Vector3] = _find_shore_pair(world)
	if shore.size() < 2:
		assert_true(false, "shore pair required")
		return
	var ship_pos: Vector3 = shore[0]
	var land_pos: Vector3 = shore[1]
	var ship: SkirmishUnitEntity = _spawn_ship(world, PLAYER, TRANSPORT_ID, ship_pos)
	var center: Vector2 = world.get_map_definition().water_center
	var enemy_pos := Vector3(center.x, 0.0, center.y)
	if not world.is_naval_water_position(enemy_pos.x, enemy_pos.z, 0.1):
		enemy_pos = ship_pos
	var enemy_ship: SkirmishUnitEntity = _spawn_ship(world, ENEMY, TRANSPORT_ID, enemy_pos)
	var militia: SkirmishUnitEntity = _spawn_land(world, PLAYER, &"unit.militia", land_pos)
	if ship == null or enemy_ship == null or militia == null:
		return
	var feedbacks: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		feedbacks.append([player_id, message, is_error]))
	# Wrong sender / wrong ship owner.
	assert_false(world.can_embark_unit_on_ship(ENEMY, ship.entity_id, militia.entity_id))
	assert_false(world.request_embark_unit(ENEMY, ship.entity_id, militia.entity_id), "enemy sender rejected")
	assert_false(world.can_embark_unit_on_ship(PLAYER, enemy_ship.entity_id, militia.entity_id))
	feedbacks.clear()
	assert_false(world.request_embark_unit(PLAYER, enemy_ship.entity_id, militia.entity_id), "enemy ship rejected")
	assert_true(_feedback_tail(feedbacks).contains("Select an own ship"), "own-ship feedback")
	# Enemy-owned land unit cannot board own ship.
	var enemy_land: SkirmishUnitEntity = _spawn_land(world, ENEMY, &"unit.militia", land_pos)
	if enemy_land != null:
		assert_false(world.can_embark_unit_on_ship(PLAYER, ship.entity_id, enemy_land.entity_id))
		feedbacks.clear()
		assert_false(world.request_embark_unit(PLAYER, ship.entity_id, enemy_land.entity_id))
		assert_true(_feedback_tail(feedbacks).contains("Select an own land unit"), "own-unit feedback")
		enemy_land.get_state().apply_damage(9999.0)
	# Hero units are rejected (existing is_hero meta exclusion).
	var hero: SkirmishUnitEntity = _spawn_land(world, PLAYER, &"unit.swordsman", land_pos)
	if hero != null:
		hero.set_meta(&"is_hero", true)
		assert_false(world.can_embark_unit_on_ship(PLAYER, ship.entity_id, hero.entity_id))
		feedbacks.clear()
		assert_false(world.request_embark_unit(PLAYER, ship.entity_id, hero.entity_id))
		assert_true(_feedback_tail(feedbacks).contains("cannot embark"), "hero feedback: %s" % _feedback_tail(feedbacks))
		hero.get_state().apply_damage(9999.0)
	# Naval unit cannot be cargo.
	var galley: SkirmishUnitEntity = _spawn_ship(world, PLAYER, LEGACY_SHIP_ID, ship_pos)
	if galley != null:
		assert_false(world.can_embark_unit_on_ship(PLAYER, ship.entity_id, galley.entity_id))
		feedbacks.clear()
		assert_false(world.request_embark_unit(PLAYER, ship.entity_id, galley.entity_id))
		assert_true(
			_feedback_tail(feedbacks).contains("Only land units can embark"),
			"naval cargo feedback: %s" % _feedback_tail(feedbacks)
		)
	# Land unit used as ship id is rejected.
	feedbacks.clear()
	assert_false(world.request_embark_unit(PLAYER, militia.entity_id, militia.entity_id), "non-ship id rejected")
	assert_true(_feedback_tail(feedbacks).contains("Only ships can transport"), "non-ship feedback")
	# Invalid ids rejected without mutating state.
	assert_false(world.can_embark_unit_on_ship(PLAYER, 999999, militia.entity_id))
	assert_false(world.can_embark_unit_on_ship(PLAYER, ship.entity_id, 999999))
	assert_false(world.request_embark_unit(PLAYER, 999999, militia.entity_id))
	assert_false(world.request_embark_unit(PLAYER, ship.entity_id, 999999))
	assert_false(world.request_embark_unit(-1, ship.entity_id, militia.entity_id))
	assert_eq(world.get_ship_passenger_count(ship.entity_id), 0)
	# Too-far land unit is rejected by request_embark_unit.
	var bounds: Rect2 = world.get_bounds()
	var far_point := Vector3(bounds.position.x + 2.0, 0.0, bounds.position.y + 2.0)
	var far_unit: SkirmishUnitEntity = _spawn_land(world, PLAYER, &"unit.archer", far_point)
	if far_unit != null:
		feedbacks.clear()
		assert_false(world.request_embark_unit(PLAYER, ship.entity_id, far_unit.entity_id), "far unit rejected")
		assert_true(_feedback_tail(feedbacks).contains("too far"), "far feedback: %s" % _feedback_tail(feedbacks))


func test_configure_new_match_resets_cargo_and_transport_bonus() -> void:
	var world: SkirmishWorld = await _create_world()
	var shore: Array[Vector3] = _find_shore_pair(world)
	if shore.size() < 2:
		assert_true(false, "shore pair required")
		return
	var ship_pos: Vector3 = shore[0]
	var land_pos: Vector3 = shore[1]
	var ship: SkirmishUnitEntity = _spawn_ship(world, PLAYER, TRANSPORT_ID, ship_pos)
	if ship == null:
		return
	_spawn_dock(world, PLAYER)
	_force_advance_age(world, PLAYER, 2)
	_research(world, PLAYER, REINFORCED_TECH)
	var unit: SkirmishUnitEntity = _spawn_land(world, PLAYER, &"unit.militia", land_pos)
	if unit != null:
		assert_true(world.request_embark_unit(PLAYER, ship.entity_id, unit.entity_id))
	assert_eq(world.get_transport_capacity_bonus(PLAYER), 3)
	assert_eq(world.get_ship_transport_capacity(ship.entity_id), 8)
	assert_eq(world.get_ship_passenger_count(ship.entity_id), 1)
	assert_true(world.get_researched_technologies(PLAYER).has(REINFORCED_TECH))
	# Reconfiguring for a fresh match clears cargo and research bonuses.
	world.configure(world._map)
	assert_eq(world.get_transport_capacity_bonus(PLAYER), 0, "research bonus reset")
	assert_eq(world.get_researched_technologies(PLAYER), [] as Array[StringName], "researched techs reset")
	assert_eq(world.get_ship_passenger_count(ship.entity_id), 0, "cargo reset")
	assert_eq(world.get_ship_transport_capacity(ship.entity_id), 5, "capacity back to base 5")
	assert_eq(world.get_ship_free_transport_slots(ship.entity_id), 5)
