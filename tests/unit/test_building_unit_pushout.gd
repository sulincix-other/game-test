extends "res://tests/framework/test_case.gd"
## Regression coverage for pushing land units out of solid building footprints:
## construction site placement (stale spacing grid / constructed=true), building
## completion, upgrade completion, per-tick safety net, adjacent blockers and
## pure perimeter exit candidate generation.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"


func _make_world(start_match: bool = false) -> SkirmishWorld:
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	assert_not_null(scene, "test valley scene loads")
	if scene == null:
		return null
	var map: TestValleyMap = scene.instantiate() as TestValleyMap
	assert_not_null(map, "test valley instantiates")
	if map == null:
		return null
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "PushoutTestWorld"
	add_root_node(world)
	world.configure(map, {}, {"auto_attack_enabled": false, "fog_of_war_enabled": false})
	world.set_physics_process(false)
	if start_match:
		world.set_ai_enabled(false)
		world.start_match()
	return world


func _find_open_spot(world: SkirmishWorld, clearance: float = 3.0) -> Vector3:
	for ring: int in range(0, 30):
		var radius: float = float(ring)
		for step: int in range(0, 32):
			var angle: float = TAU * float(step) / 32.0
			var x: float = cos(angle) * radius
			var z: float = sin(angle) * radius
			if world.is_position_blocked_for_unit(x, z, clearance, &"land"):
				continue
			var bounds: Rect2 = world.get_bounds().grow(-clearance)
			if bounds.size.x <= 0.0 or not bounds.has_point(Vector2(x, z)):
				continue
			return Vector3(x, world.get_land_ground_y(x, z), z)
	return Vector3.INF


func _spawn_unit_at(world: SkirmishWorld, unit_id: StringName, spot: Vector3) -> SkirmishUnitEntity:
	var unit: SkirmishUnitEntity = world._spawn_unit(1, unit_id, spot)
	assert_not_null(unit, "spawned %s" % String(unit_id))
	return unit


func _teleport_unit(unit: SkirmishUnitEntity, world: SkirmishWorld, xz: Vector2) -> void:
	unit.global_position = Vector3(xz.x, world.get_land_ground_y(xz.x, xz.y), xz.y)


func _assert_outside_building(
	world: SkirmishWorld, unit: SkirmishUnitEntity, building: BuildingEntity, label: String
) -> void:
	var obb: Dictionary = world.get_building_obb(building)
	var xz := Vector2(unit.global_position.x, unit.global_position.z)
	assert_false(
		FootprintCollision.circle_overlap(
			obb, xz, SkirmishWorld.UNIT_BODY_RADIUS
		),
		"%s: unit must be outside %s footprint" % [label, String(building.definition.building_id)]
	)
	var distance: float = FootprintCollision.distance_to_point(obb, xz)
	assert_greater(distance, SkirmishWorld.UNIT_BODY_RADIUS, "%s: unit has body clearance" % label)
	assert_almost_eq(
		unit.global_position.y,
		world.get_land_ground_y(xz.x, xz.y),
		0.02,
		"%s: unit snapped to ground" % label
	)


func test_footprint_perimeter_candidates_are_valid_exits() -> void:
	var obb: Dictionary = FootprintCollision.make_obb(Vector2(4.0, -2.0), Vector2(2.2, 2.2), 0.45)
	var point := Vector2(4.1, -1.8)
	var margin: float = 0.44
	var face: Array[Vector2] = FootprintCollision.push_out_candidates_at_distance(
		obb, point, margin, 0.0
	)
	assert_eq(face.size(), 4, "four nearest face candidates")
	for candidate: Vector2 in face:
		assert_false(
			FootprintCollision.circle_overlap(obb, candidate, margin - 0.001),
			"face candidate clears primary footprint"
		)
		assert_almost_eq(
			FootprintCollision.distance_to_point(obb, candidate), margin, 0.01,
			"face candidate sits on margin ring"
		)
	var perimeter: Array[Vector2] = FootprintCollision.push_out_perimeter_candidates(
		obb, point, margin, 0.75, 0.5
	)
	assert_greater(float(perimeter.size()), 8.0, "perimeter has edge/corner samples")
	for candidate: Vector2 in perimeter:
		assert_false(
			FootprintCollision.circle_overlap(obb, candidate, margin + 0.75 - 0.001),
			"perimeter sample clears expanded ring"
		)
		assert_greater(
			FootprintCollision.distance_to_point(obb, candidate), margin + 0.74,
			"perimeter sample distance >= expanded margin"
		)


func test_site_placement_over_units_pushes_immediately_with_stale_grid() -> void:
	var world: SkirmishWorld = await _make_world()
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 3.0)
	assert_true(spot.is_finite(), "found open construction spot")
	if not spot.is_finite():
		return
	var center := Vector2(spot.x, spot.z)
	var worker: SkirmishUnitEntity = _spawn_unit_at(world, &"unit.worker", Vector3(center.x + 6.0, spot.y, center.y))
	var militia: SkirmishUnitEntity = _spawn_unit_at(world, &"unit.militia", Vector3(center.x - 6.0, spot.y, center.y))
	var far_unit: SkirmishUnitEntity = _spawn_unit_at(world, &"unit.militia", Vector3(center.x, spot.y, center.y + 9.0))
	assert_not_null(worker)
	assert_not_null(militia)
	assert_not_null(far_unit)
	if worker == null or militia == null or far_unit == null:
		return
	# Build the land spacing grid while the units are outside; then teleport
	# both into the future footprint WITHOUT refreshing the spacing grid.
	world._resolve_unit_spacing(world._unit_entities)
	_teleport_unit(worker, world, center)
	_teleport_unit(militia, world, center + Vector2(0.4, 0.2))
	var far_before: Vector3 = far_unit.global_position
	var building: BuildingEntity = world._spawn_building(1, &"building.house", spot, false, 0.0)
	assert_not_null(building, "construction site spawned")
	if building == null:
		return
	_assert_outside_building(world, worker, building, "site placement worker")
	_assert_outside_building(world, militia, building, "site placement militia")
	assert_true(
		far_unit.global_position.distance_to(far_before) <= 0.001,
		"far unit is not teleported or duplicated"
	)


func test_constructed_placement_over_unit_pushes_immediately() -> void:
	var world: SkirmishWorld = await _make_world()
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 3.0)
	if not spot.is_finite():
		fail("no open spot")
		return
	var center := Vector2(spot.x, spot.z)
	var unit: SkirmishUnitEntity = _spawn_unit_at(world, &"unit.militia", Vector3(center.x, spot.y, center.y))
	if unit == null:
		return
	var building: BuildingEntity = world._spawn_building(1, &"building.house", spot, true, 0.0)
	assert_not_null(building, "constructed building spawned")
	if building == null:
		return
	assert_true(building.is_constructed(), "building is constructed")
	_assert_outside_building(world, unit, building, "constructed placement")


func test_completion_pushes_overlapping_builder_and_unit() -> void:
	var world: SkirmishWorld = await _make_world()
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 3.0)
	if not spot.is_finite():
		fail("no open spot")
		return
	var center := Vector2(spot.x, spot.z)
	var building: BuildingEntity = world._spawn_building(1, &"building.house", spot, false, 0.0)
	if building == null:
		fail("site spawn failed")
		return
	var worker: SkirmishUnitEntity = _spawn_unit_at(world, &"unit.worker", Vector3(center.x + 4.0, spot.y, center.y))
	var soldier: SkirmishUnitEntity = _spawn_unit_at(world, &"unit.militia", Vector3(center.x, spot.y, center.y - 4.0))
	if worker == null or soldier == null:
		return
	worker.order_build(building.entity_id)
	world._resolve_unit_spacing(world._unit_entities)
	_teleport_unit(worker, world, center)
	_teleport_unit(soldier, world, center + Vector2(0.3, 0.0))
	assert_true(building.advance_construction(2.0), "construction marked complete")
	world.handle_building_completed(building)
	assert_true(building.is_constructed(), "building completed")
	assert_true(worker.get_worker_task() != SkirmishUnitEntity.TASK_BUILD, "builder task cleared")
	_assert_outside_building(world, worker, building, "completion builder")
	_assert_outside_building(world, soldier, building, "completion soldier")


func test_upgrade_completion_pushes_overlapping_unit() -> void:
	var world: SkirmishWorld = await _make_world()
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 3.5)
	if not spot.is_finite():
		fail("no open spot")
		return
	var wall: BuildingEntity = world._spawn_building(1, &"building.stone_wall", spot, true, 0.0)
	if wall == null:
		fail("wall spawn failed")
		return
	var gate_def: BuildingDefinition = world.get_building_definition(&"building.stone_gate")
	assert_not_null(gate_def, "stone gate definition exists")
	if gate_def == null:
		return
	var unit: SkirmishUnitEntity = _spawn_unit_at(
		world, &"unit.militia",
		Vector3(spot.x + 1.8, spot.y, spot.z)
	)
	if unit == null:
		return
	assert_true(wall.begin_upgrade(gate_def), "upgrade started")
	world._tick_upgrades(999.0)
	assert_eq(wall.definition, gate_def, "upgrade applied to wider gate footprint")
	_assert_outside_building(world, unit, wall, "upgrade completion")


func test_per_tick_safety_net_pushes_unit_inside_completed_building() -> void:
	var world: SkirmishWorld = await _make_world(true)
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 3.0)
	if not spot.is_finite():
		fail("no open spot")
		return
	var center := Vector2(spot.x, spot.z)
	var building: BuildingEntity = world._spawn_building(1, &"building.house", spot, true, 0.0)
	if building == null:
		fail("completed building spawn failed")
		return
	var unit: SkirmishUnitEntity = _spawn_unit_at(
		world, &"unit.militia", Vector3(center.x + 4.0, spot.y, center.y)
	)
	if unit == null:
		return
	# Refresh spacing grid while outside, then place the unit inside; both the
	# direct safety net and a real advance() tick must push it out.
	world._resolve_unit_spacing(world._unit_entities)
	_teleport_unit(unit, world, center)
	world._resolve_units_inside_solid_buildings()
	_assert_outside_building(world, unit, building, "safety net stale-grid push")
	# Repeat through actual simulation advance.
	world._resolve_unit_spacing(world._unit_entities)
	_teleport_unit(unit, world, center + Vector2(0.2, -0.15))
	world.advance(0.1)
	_assert_outside_building(world, unit, building, "advance tick safety net")


func test_bridge_deck_ditch_exception_and_naval_units_never_pushed() -> void:
	var world: SkirmishWorld = await _make_world()
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 3.5)
	if not spot.is_finite():
		fail("no open spot")
		return
	var ditch: BuildingEntity = world._spawn_building(1, &"building.ditch", spot, true, 0.0)
	var bridge: BuildingEntity = world._spawn_building(1, &"building.wooden_bridge", spot, true, 0.0)
	if ditch == null or bridge == null:
		fail("ditch/bridge spawn failed")
		return
	var center := Vector2(spot.x, spot.z)
	assert_true(world.is_position_on_bridge_deck(center.x, center.y), "deck covers ditch center")
	var deck_unit: SkirmishUnitEntity = _spawn_unit_at(
		world, &"unit.militia", Vector3(center.x, spot.y, center.y)
	)
	if deck_unit == null:
		return
	var before: Vector3 = deck_unit.global_position
	world._resolve_units_inside_solid_buildings()
	assert_true(
		deck_unit.global_position.distance_to(before) <= 0.001,
		"land unit on completed bridge deck is not pushed off the ditch"
	)
	# A naval unit is never pushed onto land even if it overlaps a solid
	# building footprint through an authoritative safety-net call.
	var boat_def: UnitDefinition = load("res://data/units/fishing_boat.tres") as UnitDefinition
	var boat_spot: Vector3 = _find_open_spot(world, 3.0)
	var boat: SkirmishUnitEntity = world._spawn_unit_with_definition(1, boat_def, boat_spot)
	if boat == null:
		fail("boat spawn failed")
		return
	var boat_before: Vector3 = boat.global_position
	var house: BuildingEntity = world._spawn_building(1, &"building.house", boat_spot, true, 0.0)
	if house == null:
		fail("house spawn failed")
		return
	var blockers: Array[BuildingEntity] = world._collect_solid_blockers()
	assert_false(
		world._push_unit_out_of_solid_buildings(boat, blockers),
		"naval unit push-out is refused"
	)
	world._resolve_units_inside_solid_buildings()
	assert_true(
		boat.global_position.distance_to(boat_before) <= 0.001,
		"naval unit stays on water"
	)


func test_adjacent_blockers_choose_clear_deterministic_exit() -> void:
	var world: SkirmishWorld = await _make_world()
	if world == null:
		return
	var spot: Vector3 = _find_open_spot(world, 3.5)
	if not spot.is_finite():
		fail("no open spot")
		return
	# Three touching wall segments in a row; a unit inside the middle one has
	# both side exits blocked by its neighbours and must leave via a free face.
	var center := Vector2(spot.x, spot.z)
	var middle: BuildingEntity = world._spawn_building(1, &"building.stone_wall", spot, true, 0.0)
	var left: BuildingEntity = world._spawn_building(
		1, &"building.stone_wall", Vector3(center.x - 2.2, spot.y, center.y), true, 0.0
	)
	var right: BuildingEntity = world._spawn_building(
		1, &"building.stone_wall", Vector3(center.x + 2.2, spot.y, center.y), true, 0.0
	)
	if middle == null or left == null or right == null:
		fail("wall blockers spawn failed")
		return
	var unit: SkirmishUnitEntity = _spawn_unit_at(world, &"unit.militia", Vector3(center.x, spot.y, center.y + 5.0))
	if unit == null:
		return
	_teleport_unit(unit, world, center + Vector2(0.1, 0.0))
	world._resolve_units_inside_solid_buildings()
	var blockers: Array[BuildingEntity] = [middle, left, right]
	for blocker: BuildingEntity in blockers:
		_assert_outside_building(world, unit, blocker, "adjacent wall exit")
	var exit_pos := Vector2(unit.global_position.x, unit.global_position.z)
	assert_less_equal(
		exit_pos.distance_to(center), 4.0, "exit stays local (no map teleport)"
	)
	# Deterministic: push another unit from the same spot and compare result.
	var unit_two: SkirmishUnitEntity = _spawn_unit_at(world, &"unit.militia", Vector3(center.x, spot.y, center.y + 5.0))
	if unit_two == null:
		return
	_teleport_unit(unit_two, world, center + Vector2(0.1, 0.0))
	world._resolve_units_inside_solid_buildings()
	var exit_pos_two := Vector2(unit_two.global_position.x, unit_two.global_position.z)
	assert_almost_eq(exit_pos.x, exit_pos_two.x, 0.001, "deterministic exit x")
	assert_almost_eq(exit_pos.y, exit_pos_two.y, 0.001, "deterministic exit y")
