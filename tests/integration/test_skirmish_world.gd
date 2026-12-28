extends "res://tests/framework/test_case.gd"
## Headless integration tests for the complete skirmish gameplay backend.
## Every test drives SkirmishWorld deterministically through its public API
## without the Skirmish match scene or any UI.

const PLAYER: int = 1
const ENEMY: int = 2
const PrerequisiteFixture = preload("res://tests/fixtures/building_prerequisite_fixture.gd")


func _create_world(ai_enabled: bool = false) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "TestSkirmishWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(ai_enabled)
	world.start_match()
	world.set_physics_process(false)
	return world


func _simulate(world: SkirmishWorld, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice


## Advances [param player_id] up to [param target_order] directly through the
## world's AgeService, supplying the next age's required building ids without
## building/spending anything. Used by non-age tests to satisfy age gating while
## keeping their cost and population baselines intact (age perks still apply).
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
		assert_true(bool(result.get("ok", false)), "force age advance start: %s" % str(result))
		if not bool(result.get("ok", false)):
			return
		_simulate(world, next_age.advance_time_seconds + 0.2)


func _ids(values: Array) -> Array[int]:
	var result: Array[int] = []
	for value: Variant in values:
		result.append(int(value))
	return result


func _planar(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _workers(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker():
			result.append(unit)
	return result


func _floor_units(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if not unit.is_worker():
			result.append(unit)
	return result


func _town_center(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _find_open_position(
	world: SkirmishWorld,
	player_id: int,
	building_id: StringName,
	center: Vector3,
	step: float = 1.5
) -> Vector3:
	for ring: int in range(1, 14):
		for slot: int in range(12):
			var angle: float = TAU * float(slot) / 12.0
			var radius: float = step * float(ring)
			var candidate := Vector3(center.x + cos(angle) * radius, 0.0, center.z + sin(angle) * radius)
			var check: Dictionary = world.can_place_building(player_id, building_id, candidate, false)
			if bool(check["ok"]):
				return candidate
	return Vector3(INF, 0.0, 0.0)


func _complete_building(
	world: SkirmishWorld,
	player_id: int,
	building_id: StringName,
	center: Vector3
) -> BuildingEntity:
	PrerequisiteFixture.ensure_prerequisites(world, player_id, building_id, center)
	var position: Vector3 = _find_open_position(world, player_id, building_id, center)
	assert_true(is_finite(position.x), "no open position for %s" % String(building_id))
	if not is_finite(position.x):
		return null
	var workers: Array[int] = []
	for worker: SkirmishUnitEntity in _workers(world, player_id):
		workers.append(worker.entity_id)
	var result: Dictionary = world.request_build(player_id, workers, building_id, position)
	if not bool(result["ok"]):
		fail("request_build failed: %s" % String(result["reason"]))
		return null
	var building: BuildingEntity = result["building"] as BuildingEntity
	var guard: int = 0
	while building != null and is_instance_valid(building) and not building.is_constructed() and guard < 1200:
		world.advance(0.1)
		guard += 1
	return building


func _build_at(
	world: SkirmishWorld,
	player_id: int,
	building_id: StringName,
	position: Vector3
) -> BuildingEntity:
	var workers: Array[int] = []
	for worker: SkirmishUnitEntity in _workers(world, player_id):
		workers.append(worker.entity_id)
	var result: Dictionary = world.request_build(player_id, workers, building_id, position)
	assert_true(bool(result["ok"]), "request_build %s at fixed spot: %s" % [String(building_id), str(result["reason"])])
	if not bool(result["ok"]):
		return null
	var building: BuildingEntity = result["building"] as BuildingEntity
	var guard: int = 0
	while building != null and is_instance_valid(building) and not building.is_constructed() and guard < 1200:
		world.advance(0.1)
		guard += 1
	return building


## Upgrades [param building] in place to [param target_tier] through the public
## request_upgrade_building intent, temporarily adding exactly the upgrade cost
## first so the fixture keeps its exact pre-upgrade resource totals (spent once,
## atomically) while exercising the real tier chain.
func _upgrade_building_to_tier(
	world: SkirmishWorld, player_id: int, building: BuildingEntity, target_tier: int
) -> void:
	var guard: int = 0
	while building != null and building.definition != null and building.definition.tier_level < target_tier and guard < 4:
		guard += 1
		var target_id: StringName = building.definition.upgrades_to
		assert_true(target_id != &"", "tier upgrade target exists for %s" % building.get_display_name())
		if target_id == &"":
			return
		var cost: Dictionary = world.get_upgrade_cost(building.entity_id, target_id)
		var inventory: ResourceInventory = world.get_economy()[player_id] as ResourceInventory
		for raw_kind: Variant in cost.keys():
			var kind: StringName = StringName(str(raw_kind))
			var amount: int = int(cost[raw_kind])
			if amount > 0:
				inventory.add(kind, amount)
		var result: Dictionary = world.request_upgrade_building(player_id, building.entity_id, target_id)
		assert_eq(result, {"ok": true, "reason": &"ok"}, "tier upgrade to %s" % String(target_id))
		if not bool(result.get("ok", false)):
			return
		var duration: float = world.get_upgrade_time(building.entity_id, target_id)
		_simulate(world, duration + 0.2)
		assert_eq(building.definition.building_id, target_id, "tier upgrade completed")


# --- Scenario & queries -----------------------------------------------------

func test_scenario_setup_players_resources_and_nodes() -> void:
	var world: SkirmishWorld = await _create_world()
	# Re-baseline from the live map definition + generator layout rather than
	# pinning the legacy 64x58 map, 55-node layout or old Town Center HP.
	var map_definition: MapDefinition = world.get_map_definition()
	assert_not_null(map_definition, "world exposes the configured map definition")
	if map_definition == null:
		return
	var expected_bounds: Rect2 = map_definition.playable_bounds
	assert_eq(world.get_bounds(), expected_bounds, "world bounds match authored map playable bounds")
	var town_center_def: BuildingDefinition = world.get_building_definition(&"building.town_center")
	assert_not_null(town_center_def, "Town Center definition exists")
	if town_center_def == null:
		return
	for player_id: int in [PLAYER, ENEMY]:
		assert_eq(world.get_player_resources(player_id), {"wood": 200, "stone": 100, "gold": 50, "food": 100})
		assert_eq(world.get_population(player_id), {"used": 3, "cap": 15})
		assert_eq(world.get_units(player_id).size(), 3)
		assert_eq(_workers(world, player_id).size(), 2)
		assert_eq(_floor_units(world, player_id).size(), 1)
		var buildings: Array[BuildingEntity] = world.get_buildings(player_id)
		assert_eq(buildings.size(), 1)
		var town_center: BuildingEntity = buildings[0]
		assert_eq(town_center.get_definition().building_id, &"building.town_center")
		assert_true(town_center.is_constructed())
		assert_true(town_center.is_alive())
		var expected_tc_hp: float = town_center_def.max_health * world.get_nation_building_hp_multiplier(player_id)
		assert_almost_eq(town_center.get_health(), expected_tc_hp, 0.001)
		assert_eq(town_center.owner_player_id, player_id)
		assert_eq(town_center.get_parent(), world)
		for unit: SkirmishUnitEntity in world.get_units(player_id):
			assert_eq(unit.get_parent(), world)
			assert_true(unit.is_alive())
			assert_true(unit.is_selectable())
	var player_camp: BuildingEntity = _town_center(world, PLAYER)
	var enemy_camp: BuildingEntity = _town_center(world, ENEMY)
	assert_greater(_planar(player_camp.global_position, enemy_camp.global_position), 8.0)
	var layout: Array[Dictionary] = MapGenerator.build_resource_layout(map_definition)
	assert_greater(layout.size(), 0, "map generator produced a resource layout")
	var expected_counts: Dictionary = {}
	var expected_amount_ranges: Dictionary = {}
	for entry: Dictionary in layout:
		var entry_kind: StringName = StringName(str(entry.get("kind", &"")))
		var entry_amount: int = int(entry.get("amount", 0))
		expected_counts[entry_kind] = int(expected_counts.get(entry_kind, 0)) + 1
		if expected_amount_ranges.has(entry_kind):
			var existing: Array = expected_amount_ranges[entry_kind] as Array
			existing[0] = mini(int(existing[0]), entry_amount)
			existing[1] = maxi(int(existing[1]), entry_amount)
		else:
			expected_amount_ranges[entry_kind] = [entry_amount, entry_amount]
	var counts: Dictionary = {
		&"tree": 0, &"wood": 0, &"stone": 0, &"gold": 0, &"berry": 0,
		&"sheep": 0, &"deer": 0, &"boar": 0, &"fish": 0,
	}
	for node: ResourceNodeEntity in world.get_resource_nodes():
		counts[node.resource_kind] = int(counts.get(node.resource_kind, 0)) + 1
		assert_eq(node.get_entity_kind(), &"resource_node")
		assert_eq(node.owner_player_id, 0)
		assert_true(expected_amount_ranges.has(node.resource_kind), "unexpected kind %s" % String(node.resource_kind))
		var bounds: Array = expected_amount_ranges.get(node.resource_kind, [0, 100000]) as Array
		assert_true(
			node.get_max_amount() >= int(bounds[0]) and node.get_max_amount() <= int(bounds[1]),
			"%s amount %d outside generator range %s" % [String(node.resource_kind), node.get_max_amount(), str(bounds)]
		)
		assert_eq(node.get_remaining(), node.get_max_amount())
		assert_true(node.is_selectable())
		assert_true(node.is_alive())
		assert_eq(node.get_parent(), world)
		assert_eq(world.get_entity_by_id(node.entity_id), node)
		assert_greater(node.global_position.y, -5.0)
		assert_true(world.get_bounds().grow(-0.5).has_point(Vector2(node.global_position.x, node.global_position.z)))
		if node.is_naval_kind():
			assert_true(world.is_water_position(node.global_position.x, node.global_position.z, 0.0), "fish inside water")
			assert_almost_eq(node.global_position.y, world.get_water_level(), 0.01)
		else:
			assert_false(world.is_water_position(node.global_position.x, node.global_position.z, 0.05), "%s node on dry land" % String(node.resource_kind))
		for player_id: int in [PLAYER, ENEMY]:
			for building: BuildingEntity in world.get_buildings(player_id):
				assert_greater(
					_planar(node.global_position, building.global_position),
					building.get_footprint_radius() + node.get_selection_radius()
				)
	for expected_kind: Variant in expected_counts.keys():
		var kind_id: StringName = StringName(str(expected_kind))
		assert_eq(
			int(counts.get(kind_id, 0)), int(expected_counts[expected_kind]),
			"world spawns generator count for %s" % String(kind_id)
		)
	assert_eq(world.get_resource_nodes().size(), layout.size(), "world spawns one node per generator layout entry")
	var expected_selectables: int = (
		world.get_resource_nodes().size()
		+ world.get_units(PLAYER).size() + world.get_units(ENEMY).size()
		+ world.get_buildings(PLAYER).size() + world.get_buildings(ENEMY).size()
	)
	assert_eq(world.get_selectables().size(), expected_selectables)
	assert_false(world.is_match_over())
	assert_eq(world.get_winner_player_id(), 0)
	assert_eq(world.get_selectables().size(), expected_selectables)


func test_selectable_api_definitions_visuals_and_selection() -> void:
	var world: SkirmishWorld = await _create_world()
	var unit: SkirmishUnitEntity = _workers(world)[0]
	var militia: SkirmishUnitEntity = _floor_units(world)[0]
	var building: BuildingEntity = _town_center(world, PLAYER)
	var node: ResourceNodeEntity = world.get_resource_nodes()[0]
	for candidate: ResourceNodeEntity in world.get_resource_nodes():
		if candidate.resource_kind == &"wood":
			node = candidate
			break
	assert_eq(unit.get_entity_kind(), &"unit")
	assert_eq(building.get_entity_kind(), &"building")
	assert_eq(node.get_entity_kind(), &"resource_node")
	assert_eq(unit.get_display_name(), "Worker")
	assert_eq(militia.get_display_name(), "Militia")
	assert_eq(building.get_display_name(), "Town Center")
	assert_eq(node.get_display_name(), "Wood Stack")
	assert_eq(node.get_resource_kind(), &"wood")
	assert_true(unit.is_worker())
	assert_false(militia.is_worker())
	assert_eq(unit.get_worker_task(), &"idle")
	assert_false(unit.is_moving())
	assert_eq(unit.get_carried_amount(), 0)
	assert_eq(unit.get_carried_kind(), &"")
	assert_almost_eq(unit.get_max_health(), unit.definition.max_health)
	assert_almost_eq(militia.get_max_health(), 60.0)
	assert_eq(militia.get_state().is_alive(), true)
	assert_greater(unit.get_selection_radius(), 0.0)
	assert_greater(building.get_selection_radius(), 0.0)
	assert_almost_eq(building.get_footprint_radius(), building.definition.footprint.x * 0.5)
	assert_false(building.is_selected())
	unit.set_selected(true)
	building.set_selected(true)
	node.set_selected(true)
	assert_true(unit.is_selected() and building.is_selected() and node.is_selected())
	unit.set_selected(false)
	building.set_selected(false)
	node.set_selected(false)
	assert_false(unit.is_selected())
	for entity: Node3D in [unit, militia, building, node]:
		var visual_root: Node3D = entity.get_node_or_null("VisualRoot") as Node3D
		assert_not_null(visual_root, "missing VisualRoot on %s" % entity.name)
		if visual_root != null:
			var meshes: Array[Node] = visual_root.find_children("*", "MeshInstance3D", true, false)
			assert_true(meshes.size() > 0, "VisualRoot has no mesh for %s" % entity.name)
	assert_eq(world.get_unit_definition(&"unit.archer").unit_id, &"unit.archer")
	assert_eq(world.get_building_definition(&"building.barracks").building_id, &"building.barracks")
	assert_null(world.get_unit_definition(&"unit.dragon"))
	assert_null(world.get_building_definition(&"building.castle"))
	assert_true(world.get_economy().get(PLAYER) is ResourceInventory)
	assert_eq(world.get_production_queue(building.entity_id).is_empty(), true)
	assert_almost_eq(world.get_production_progress(building.entity_id), 0.0)


# --- Move & stop ------------------------------------------------------------

func test_request_move_and_stop_validate_and_spread_units() -> void:
	var world: SkirmishWorld = await _create_world()
	var workers: Array[SkirmishUnitEntity] = _workers(world)
	var militia: SkirmishUnitEntity = _floor_units(world)[0]
	var enemy_militia: SkirmishUnitEntity = _floor_units(world, ENEMY)[0]
	var empty_ids: Array[int] = []
	assert_false(world.request_move(PLAYER, empty_ids, Vector3.ZERO))
	assert_false(world.request_move(PLAYER, _ids([enemy_militia.entity_id]), Vector3(0, 0, 0)))
	var mixed: Array[int] = [workers[0].entity_id, enemy_militia.entity_id]
	assert_false(world.request_move(PLAYER, mixed, Vector3(0, 0, 0)), "mixed ownership must be rejected")
	assert_false(world.request_move(PLAYER, _ids([workers[0].entity_id]), Vector3(NAN, 0, 0)))
	assert_false(world.request_move(PLAYER, _ids([workers[0].entity_id]), Vector3(500, 0, 0)))
	assert_false(world.request_move(ENEMY, _ids([militia.entity_id]), Vector3(0, 0, 0)))
	assert_eq(workers[0].get_worker_task(), &"idle", "rejected moves do not change tasks")
	var destination := Vector3(-2.0, 0.0, 2.0)
	var ids: Array[int] = [workers[0].entity_id, workers[1].entity_id, militia.entity_id]
	assert_true(world.request_move(PLAYER, ids, destination))
	var targets: Array[Vector3] = []
	for entity_id: int in ids:
		var unit: SkirmishUnitEntity = world.get_unit_by_id(entity_id)
		assert_eq(unit.get_worker_task(), &"move")
		assert_true(unit.is_moving())
		targets.append(unit.get_move_target())
	assert_greater(_planar(targets[0], targets[1]), 0.8, "multiple units must spread around destination")
	assert_greater(_planar(targets[0], targets[2]), 0.8)
	for target: Vector3 in targets:
		assert_true(world.get_bounds().has_point(Vector2(target.x, target.z)))
	var travel_guard: float = 0.0
	while travel_guard < 30.0:
		var all_arrived: bool = true
		for entity_id: int in ids:
			var unit: SkirmishUnitEntity = world.get_unit_by_id(entity_id)
			if unit.get_worker_task() != &"idle" or unit.is_moving():
				all_arrived = false
				break
		if all_arrived:
			break
		world.advance(0.1)
		travel_guard += 0.1
	for index: int in range(ids.size()):
		var unit: SkirmishUnitEntity = world.get_unit_by_id(ids[index])
		assert_eq(unit.get_worker_task(), &"idle", "unit idles on arrival")
		assert_false(unit.is_moving())
		assert_less_equal(_planar(unit.global_position, targets[index]), 0.2)
	# Stop cancels an in-progress move immediately.
	assert_true(world.request_move(PLAYER, _ids([workers[0].entity_id]), Vector3(5.0, 0.0, -2.0)))
	world.advance(0.3)
	var before_stop: Vector3 = workers[0].global_position
	assert_true(world.request_stop(PLAYER, _ids([workers[0].entity_id])))
	assert_eq(workers[0].get_worker_task(), &"idle")
	assert_false(workers[0].is_moving())
	world.advance(0.5)
	assert_less_equal(_planar(workers[0].global_position, before_stop), 0.01, "stopped unit does not drift")
	assert_false(world.request_stop(PLAYER, empty_ids))
	assert_false(world.request_stop(ENEMY, _ids([workers[0].entity_id])))


# --- Gather loop ------------------------------------------------------------

func test_worker_gathers_wood_full_loop_and_carries() -> void:
	var world: SkirmishWorld = await _create_world()
	var worker: SkirmishUnitEntity = _workers(world)[0]
	var wood_node: ResourceNodeEntity = null
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.resource_kind == &"wood":
			wood_node = node
			break
	assert_not_null(wood_node)
	var starting_wood: int = int(world.get_player_resources(PLAYER)["wood"])
	var initial_amount: int = wood_node.get_remaining()
	var resource_events: Array = []
	world.resources_changed.connect(func(player_id: int, wood: int, _stone: int, _gold: int) -> void:
		if player_id == PLAYER:
			resource_events.append(wood))
	# Non-workers and enemies are rejected.
	assert_false(world.request_gather(PLAYER, _ids([_floor_units(world)[0].entity_id]), wood_node.entity_id))
	assert_false(world.request_gather(PLAYER, _ids([_workers(world, ENEMY)[0].entity_id]), wood_node.entity_id))
	assert_false(world.request_gather(PLAYER, _ids([worker.entity_id]), 99999))
	var ids: Array[int] = [worker.entity_id]
	assert_true(world.request_gather(PLAYER, ids, wood_node.entity_id))
	assert_eq(worker.get_worker_task(), &"gather")
	var saw_carry: bool = false
	var saw_deliver: bool = false
	var guard: int = 0
	while int(world.get_player_resources(PLAYER)["wood"]) == starting_wood and guard < 1200:
		world.advance(0.1)
		guard += 1
		if worker.get_worker_task() == &"deliver" and worker.get_carried_amount() > 0:
			saw_deliver = true
		if worker.get_carried_amount() > 0:
			saw_carry = true
			assert_eq(worker.get_carried_kind(), &"wood")
			assert_less_equal(worker.get_carried_amount(), 10)
	assert_true(saw_carry, "worker should carry wood while harvesting")
	assert_true(saw_deliver, "worker should switch to deliver task with cargo")
	assert_eq(int(world.get_player_resources(PLAYER)["wood"]), starting_wood + 10, "full carry deposited")
	assert_eq(worker.get_carried_amount(), 0)
	assert_eq(worker.get_carried_kind(), &"")
	assert_eq(worker.get_worker_task(), &"gather", "worker loops back to gather after depositing")
	assert_true(resource_events.size() >= 1)
	assert_eq(resource_events[resource_events.size() - 1], starting_wood + 10)
	# Node slowly depletes and worker keeps cycling.
	_simulate(world, 40.0)
	assert_true(wood_node.get_remaining() < initial_amount, "node must deplete while harvested")
	assert_greater(int(world.get_player_resources(PLAYER)["wood"]), starting_wood + 20)


func test_worker_gathers_stone_gold_depletes_node_and_idles() -> void:
	var world: SkirmishWorld = await _create_world()
	var worker: SkirmishUnitEntity = _workers(world)[0]
	var removed_ids: Array[int] = []
	world.entity_removed.connect(func(entity_id: int) -> void:
		removed_ids.append(entity_id))
	for kind: StringName in [&"stone", &"gold"]:
		var node: ResourceNodeEntity = null
		for candidate: ResourceNodeEntity in world.get_resource_nodes():
			if candidate.resource_kind == kind:
				node = candidate
				break
		assert_not_null(node)
		# Leave only 4 units so depletion happens quickly; this is legal via take().
		node.take(node.get_remaining() - 4)
		var before: Dictionary = world.get_player_resources(PLAYER)
		worker.global_position = node.global_position + Vector3(2.0, 0.0, 0.0)
		assert_true(world.request_gather(PLAYER, _ids([worker.entity_id]), node.entity_id))
		var guard: int = 0
		while not removed_ids.has(node.entity_id) and guard < 600:
			world.advance(0.1)
			guard += 1
		assert_true(removed_ids.has(node.entity_id), "%s node removed when depleted" % String(kind))
		assert_null(world.get_entity_by_id(node.entity_id))
		assert_false(node.is_selectable())
		assert_false(world.get_resource_nodes().has(node))
		# Rejected once depleted.
		assert_false(world.request_gather(PLAYER, _ids([worker.entity_id]), node.entity_id))
		# Worker delivers the carried 4 units; on depletion it would normally
		# auto-retarget to another same-kind node, so stop it after the first
		# delivery to keep the exact single-node yield assertion.
		var deliver_guard: int = 0
		while int(world.get_player_resources(PLAYER)[kind]) < int(before[kind]) + 4 and deliver_guard < 400:
			world.advance(0.1)
			deliver_guard += 1
		world.request_stop(PLAYER, _ids([worker.entity_id]))
		var after: Dictionary = world.get_player_resources(PLAYER)
		assert_eq(int(after[kind]), int(before[kind]) + 4, "%s deposited" % String(kind))
		assert_eq(worker.get_worker_task(), &"idle")
		assert_eq(worker.get_carried_amount(), 0)
	assert_true(removed_ids.size() >= 2)


# --- Placement & construction -----------------------------------------------

func test_building_placement_reasons_and_request_build_validation() -> void:
	var world: SkirmishWorld = await _create_world()
	var workers: Array[SkirmishUnitEntity] = _workers(world)
	var militia: SkirmishUnitEntity = _floor_units(world)[0]
	var enemy_worker: SkirmishUnitEntity = _workers(world, ENEMY)[0]
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var open_pos: Vector3 = _find_open_position(world, PLAYER, &"building.barracks", camp.global_position)
	assert_true(is_finite(open_pos.x))
	var check: Dictionary = world.can_place_building(PLAYER, &"building.castle", open_pos)
	assert_true(PrerequisiteFixture.placement_matches(check, false, &"unknown_building"))
	check = world.can_place_building(PLAYER, &"building.barracks", Vector3(500.0, 0.0, 0.0))
	assert_true(PrerequisiteFixture.placement_matches(check, false, &"out_of_bounds"))
	check = world.can_place_building(PLAYER, &"building.barracks", Vector3(NAN, 0.0, 0.0))
	assert_true(PrerequisiteFixture.placement_matches(check, false, &"out_of_bounds"))
	check = world.can_place_building(PLAYER, &"building.barracks", camp.global_position)
	assert_true(PrerequisiteFixture.placement_matches(check, false, &"blocked"), "overlapping campfire")
	var node: ResourceNodeEntity = world.get_resource_nodes()[0]
	check = world.can_place_building(PLAYER, &"building.barracks", node.global_position)
	assert_true(PrerequisiteFixture.placement_matches(check, false, &"blocked"), "overlapping resource node")
	check = world.can_place_building(PLAYER, &"building.barracks", open_pos)
	assert_true(PrerequisiteFixture.placement_matches(check, true, &"ok"))
	var inventory: ResourceInventory = world.get_economy()[PLAYER] as ResourceInventory
	inventory.spend(inventory.get_snapshot())
	check = world.can_place_building(PLAYER, &"building.barracks", open_pos, true)
	assert_true(PrerequisiteFixture.placement_matches(check, false, &"not_enough_resources"))
	check = world.can_place_building(PLAYER, &"building.barracks", open_pos, false)
	assert_true(PrerequisiteFixture.placement_matches(check, true, &"ok"), "include_cost=false ignores affordability")
	# Rejected request_build calls never spend or spawn.
	var before: Dictionary = world.get_player_resources(PLAYER)
	var result: Dictionary = world.request_build(PLAYER, _ids([militia.entity_id]), &"building.barracks", open_pos)
	assert_false(bool(result["ok"]), "non-worker cannot build")
	assert_null(result["building"])
	assert_eq(world.get_player_resources(PLAYER), before)
	inventory.add(&"wood", 200)
	inventory.add(&"stone", 100)
	inventory.add(&"gold", 50)
	assert_eq(world.get_player_resources(PLAYER), {"wood": 200, "stone": 100, "gold": 50, "food": 0})
	result = world.request_build(PLAYER, _ids([enemy_worker.entity_id]), &"building.barracks", open_pos)
	assert_false(bool(result["ok"]), "enemy worker rejected")
	result = world.request_build(PLAYER, _ids([workers[0].entity_id]), &"building.barracks", camp.global_position)
	assert_false(bool(result["ok"]))
	assert_eq(result["reason"], &"blocked")
	assert_eq(world.get_player_resources(PLAYER), {"wood": 200, "stone": 100, "gold": 50, "food": 0}, "blocked placement costs nothing")
	assert_eq(world.get_buildings(PLAYER).size(), 1)
	inventory.spend(inventory.get_snapshot())
	result = world.request_build(PLAYER, _ids([workers[0].entity_id]), &"building.barracks", open_pos)
	assert_false(bool(result["ok"]))
	assert_eq(result["reason"], &"not_enough_resources")
	assert_eq(world.get_buildings(PLAYER).size(), 1, "unaffordable placement spawns nothing")
	inventory.add(&"wood", 200)
	inventory.add(&"stone", 100)
	inventory.add(&"gold", 50)


func test_construction_completes_with_workers_and_unlocks_population() -> void:
	var world: SkirmishWorld = await _create_world()
	var workers: Array[SkirmishUnitEntity] = _workers(world)
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var open_pos: Vector3 = _find_open_position(world, PLAYER, &"building.barracks", camp.global_position)
	var completed: Array[BuildingEntity] = []
	world.building_completed.connect(func(building: BuildingEntity) -> void:
		completed.append(building))
	var result: Dictionary = world.request_build(
		PLAYER, _ids([workers[0].entity_id, workers[1].entity_id]), &"building.barracks", open_pos
	)
	assert_true(bool(result["ok"]), "build accepted: %s" % String(result.get("reason", "")))
	assert_eq(result["reason"], &"ok")
	var site: BuildingEntity = result["building"] as BuildingEntity
	assert_not_null(site)
	var barracks_cost: Dictionary = world.get_building_definition(&"building.barracks").get_cost()
	assert_eq(world.get_player_resources(PLAYER), {
		"wood": 200 - int(barracks_cost.get("wood", 0)),
		"stone": 100 - int(barracks_cost.get("stone", 0)),
		"gold": 50 - int(barracks_cost.get("gold", 0)),
		"food": 100 - int(barracks_cost.get("food", 0)),
	})
	assert_false(site.is_constructed())
	assert_true(site.is_alive())
	assert_almost_eq(site.get_construction_progress(), 0.0)
	assert_almost_eq(site.get_health(), site.get_max_health())
	assert_eq(site.get_definition().building_id, &"building.barracks")
	assert_eq(world.get_buildings(PLAYER).size(), 2)
	assert_eq(world.get_population(PLAYER)["cap"], 15, "unfinished building adds no population cap")
	assert_eq(workers[0].get_worker_task(), &"build")
	assert_eq(workers[1].get_worker_task(), &"build")
	assert_false(world.request_assign_build(PLAYER, _ids([workers[0].entity_id]), camp.entity_id), "complete buildings reject builders")
	assert_false(world.request_assign_build(ENEMY, _ids([workers[0].entity_id]), site.entity_id), "ownership enforced")
	assert_true(world.request_assign_build(PLAYER, _ids([workers[0].entity_id, workers[1].entity_id]), site.entity_id))
	var elapsed: float = 0.0
	while site.get_construction_progress() < 0.25 and elapsed < 30.0:
		world.advance(0.1)
		elapsed += 0.1
	assert_true(site.get_construction_progress() >= 0.25, "workers make construction progress")
	assert_false(site.is_constructed())
	while not site.is_constructed() and elapsed < 60.0:
		world.advance(0.1)
		elapsed += 0.1
	assert_true(site.is_constructed(), "site completes")
	assert_almost_eq(site.get_construction_progress(), 1.0)
	assert_true(elapsed < 18.0, "two workers finish a 20s barracks in under 18s (took %.1fs)" % elapsed)
	assert_eq(completed.size(), 1)
	assert_eq(completed[0], site)
	assert_eq(world.get_population(PLAYER)["cap"], 20, "barracks adds +5 population cap")
	assert_eq(world.get_player_resources(PLAYER), {
		"wood": 200 - int(barracks_cost.get("wood", 0)),
		"stone": 100 - int(barracks_cost.get("stone", 0)),
		"gold": 50 - int(barracks_cost.get("gold", 0)),
		"food": 100 - int(barracks_cost.get("food", 0)),
	}, "no extra cost after placement")
	assert_eq(workers[0].get_worker_task(), &"idle")
	assert_eq(workers[1].get_worker_task(), &"idle")
	world.advance(1.0)
	assert_eq(completed.size(), 1, "building_completed fires once")
	assert_eq(world.can_place_building(PLAYER, &"building.barracks", open_pos)["reason"], &"blocked")


# --- Production -------------------------------------------------------------

func test_production_validation_cost_progress_and_spawn() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var enemy_camp: BuildingEntity = _town_center(world, ENEMY)
	var trained: Array[SkirmishUnitEntity] = []
	world.unit_trained.connect(func(unit: SkirmishUnitEntity) -> void:
		trained.append(unit))
	assert_eq(world.request_train(ENEMY, camp.entity_id, &"unit.worker")["reason"], &"not_owner")
	assert_eq(world.request_train(PLAYER, enemy_camp.entity_id, &"unit.worker")["reason"], &"not_owner")
	assert_eq(world.request_train(PLAYER, 424242, &"unit.worker")["reason"], &"not_owner")
	assert_eq(world.request_train(PLAYER, camp.entity_id, &"unit.militia")["reason"], &"cannot_train")
	assert_eq(world.request_train(PLAYER, camp.entity_id, &"unit.dragon")["reason"], &"cannot_train")
	var result: Dictionary = world.request_train(PLAYER, camp.entity_id, &"unit.worker")
	assert_eq(result, {"ok": true, "reason": &"ok"})
	assert_eq(world.get_player_resources(PLAYER), {"wood": 150, "stone": 100, "gold": 50, "food": 100}, "cost deducted on queue")
	assert_eq(world.get_production_queue(camp.entity_id), [&"unit.worker"] as Array[StringName])
	assert_almost_eq(world.get_production_progress(camp.entity_id), 0.0)
	world.advance(4.0)
	assert_almost_eq(world.get_production_progress(camp.entity_id), 0.5, 0.001)
	assert_eq(world.get_units(PLAYER).size(), 3, "unit spawns only when complete")
	assert_eq(trained.size(), 0)
	world.advance(4.1)
	assert_eq(trained.size(), 1)
	var new_unit: SkirmishUnitEntity = trained[0]
	assert_true(new_unit.is_worker())
	assert_eq(new_unit.owner_player_id, PLAYER)
	assert_eq(world.get_units(PLAYER).size(), 4)
	assert_eq(world.get_population(PLAYER), {"used": 4, "cap": 15})
	assert_true(world.get_production_queue(camp.entity_id).is_empty())
	assert_almost_eq(world.get_production_progress(camp.entity_id), 0.0)
	assert_less_equal(_planar(new_unit.global_position, camp.global_position), 4.0, "spawns adjacent to building")
	assert_true(world.get_bounds().has_point(Vector2(new_unit.global_position.x, new_unit.global_position.z)))
	# Queue limit: five entries allowed, sixth rejected.
	var inventory: ResourceInventory = world.get_economy()[PLAYER] as ResourceInventory
	inventory.add(&"wood", 1000)
	inventory.add(&"gold", 500)
	for index: int in range(5):
		assert_true(bool(world.request_train(PLAYER, camp.entity_id, &"unit.worker")["ok"]))
	assert_eq(world.get_production_queue(camp.entity_id).size(), 5)
	result = world.request_train(PLAYER, camp.entity_id, &"unit.worker")
	assert_eq(result, {"ok": false, "reason": &"queue_full"})
	# Complete the five queued workers (5 * 8s = 40s): used becomes 9.
	_simulate(world, 42.0)
	assert_eq(world.get_population(PLAYER)["used"], 9)
	for index: int in range(5):
		assert_true(bool(world.request_train(PLAYER, camp.entity_id, &"unit.worker")["ok"]))
	_simulate(world, 42.0)
	assert_eq(world.get_population(PLAYER)["used"], 14)
	assert_true(bool(world.request_train(PLAYER, camp.entity_id, &"unit.worker")["ok"]))
	_simulate(world, 9.0)
	assert_eq(world.get_population(PLAYER), {"used": 15, "cap": 15})
	result = world.request_train(PLAYER, camp.entity_id, &"unit.worker")
	assert_eq(result, {"ok": false, "reason": &"population_cap"}, "cap enforced before cost")
	# Population cap frees up after a building adds capacity; affordability still checked.
	inventory.add(&"wood", 500)
	inventory.add(&"stone", 300)
	inventory.add(&"gold", 100)
	var built: BuildingEntity = _complete_building(world, PLAYER, &"building.resource_camp", camp.global_position)
	assert_not_null(built)
	assert_eq(world.get_population(PLAYER)["cap"], 20)
	inventory.spend(inventory.get_snapshot())
	result = world.request_train(PLAYER, camp.entity_id, &"unit.worker")
	assert_eq(result, {"ok": false, "reason": &"not_enough_resources"})
	# Unconstructed buildings reject training.
	inventory.add(&"wood", 500)
	inventory.add(&"stone", 200)
	inventory.add(&"gold", 100)
	var site_pos: Vector3 = _find_open_position(world, PLAYER, &"building.barracks", camp.global_position)
	var site_result: Dictionary = world.request_build(PLAYER, _ids([_workers(world)[0].entity_id]), &"building.barracks", site_pos)
	assert_true(bool(site_result["ok"]))
	var site: BuildingEntity = site_result["building"] as BuildingEntity
	assert_eq(world.request_train(PLAYER, site.entity_id, &"unit.militia")["reason"], &"not_constructed")
	assert_true(world.get_production_queue(site.entity_id).is_empty())


func test_destroyed_building_stops_production_and_clears_queue() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var barracks: BuildingEntity = null
	var built: BuildingEntity = _complete_building(world, PLAYER, &"building.barracks", camp.global_position)
	assert_not_null(built)
	barracks = built
	assert_eq(world.get_population(PLAYER)["cap"], 20)
	var inventory: ResourceInventory = world.get_economy()[PLAYER] as ResourceInventory
	inventory.add(&"wood", 200)
	inventory.add(&"gold", 100)
	inventory.add(&"food", 100)
	for index: int in range(3):
		var queued: Dictionary = world.request_train(PLAYER, barracks.entity_id, &"unit.militia")
		assert_true(bool(queued["ok"]), "militia queued: %s" % String(queued.get("reason", "")))
	assert_eq(world.get_production_queue(barracks.entity_id).size(), 3)
	world.advance(4.0)
	assert_greater(world.get_production_progress(barracks.entity_id), 0.0)
	var removed: Array[int] = []
	world.entity_removed.connect(func(entity_id: int) -> void:
		removed.append(entity_id))
	# Enemy-style lethal damage through the authoritative state triggers cleanup.
	barracks.get_state().apply_damage(barracks.get_max_health())
	assert_true(removed.has(barracks.entity_id))
	assert_null(world.get_entity_by_id(barracks.entity_id))
	assert_eq(world.get_buildings(PLAYER).size(), 1)
	assert_true(world.get_production_queue(barracks.entity_id).is_empty(), "queue cleared on destruction")
	assert_almost_eq(world.get_production_progress(barracks.entity_id), 0.0)
	assert_eq(world.get_population(PLAYER)["cap"], 15, "population bonus removed with building")
	var units_before: int = world.get_units(PLAYER).size()
	_simulate(world, 20.0)
	assert_eq(world.get_units(PLAYER).size(), units_before, "cleared queue never spawns units")
	assert_false(world.is_match_over(), "non-Town-Center destruction does not end the match")


# --- Combat -----------------------------------------------------------------

func test_combat_units_chase_attack_and_die() -> void:
	var world: SkirmishWorld = await _create_world()
	var militia: SkirmishUnitEntity = _floor_units(world, PLAYER)[0]
	var enemy_militia: SkirmishUnitEntity = _floor_units(world, ENEMY)[0]
	var enemy_camp: BuildingEntity = _town_center(world, ENEMY)
	var node: ResourceNodeEntity = world.get_resource_nodes()[0]
	var removed: Array[int] = []
	world.entity_removed.connect(func(entity_id: int) -> void:
		removed.append(entity_id))
	assert_false(world.request_attack(PLAYER, _ids([militia.entity_id]), militia.entity_id), "cannot attack own unit")
	assert_false(world.request_attack(PLAYER, _ids([militia.entity_id]), node.entity_id), "cannot attack resource nodes")
	assert_false(world.request_attack(PLAYER, _ids([enemy_militia.entity_id]), enemy_camp.entity_id), "cannot command enemy units")
	assert_false(world.request_attack(PLAYER, [], enemy_militia.entity_id))
	assert_false(world.request_attack(PLAYER, _ids([enemy_camp.entity_id]), enemy_militia.entity_id), "buildings cannot attack")
	assert_eq(militia.get_worker_task(), &"idle")
	militia.global_position = Vector3(0.0, 0.0, 8.0)
	enemy_militia.global_position = Vector3(0.0, 0.0, 11.5)
	assert_true(world.request_attack(PLAYER, _ids([militia.entity_id]), enemy_militia.entity_id))
	assert_eq(militia.get_worker_task(), &"attack")
	world.advance(0.5)
	var militia_damage: float = militia.get_attack_damage()
	assert_almost_eq(enemy_militia.get_health(), 60.0 - militia_damage, 0.01, "militia lands one hit after closing in")
	world.advance(1.0)
	assert_less_equal(enemy_militia.get_health(), 60.0 - militia_damage, "attack cooldown prevents every-frame damage")
	var elapsed: float = 1.5
	while enemy_militia.is_alive() and elapsed < 12.0:
		world.advance(0.1)
		elapsed += 0.1
	assert_false(enemy_militia.is_alive(), "enemy militia dies after repeated hits")
	assert_true(removed.has(enemy_militia.entity_id))
	assert_null(world.get_entity_by_id(enemy_militia.entity_id))
	assert_eq(world.get_units(ENEMY).size(), 2)
	assert_eq(militia.get_worker_task(), &"idle", "attacker idles when target dies")
	# Buildings are valid targets: finish the enemy Town Center with a final blow.
	var enemy_camp_hp: float = enemy_camp.get_health()
	enemy_camp.get_state().apply_damage(enemy_camp_hp - 6.0)
	militia.global_position = enemy_camp.global_position + Vector3(4.0, 0.0, 0.0)
	assert_true(world.request_attack(PLAYER, _ids([militia.entity_id]), enemy_camp.entity_id))
	var guard: int = 0
	while world.get_building_by_id(enemy_camp.entity_id) != null and guard < 80:
		world.advance(0.1)
		guard += 1
	assert_true(removed.has(enemy_camp.entity_id), "building dies through its UnitState")
	assert_eq(world.get_buildings(ENEMY).size(), 0)
	assert_true(world.is_match_over(), "destroying the enemy Town Center ends the match")
	assert_eq(world.get_winner_player_id(), PLAYER)
	assert_eq(militia.get_worker_task(), &"idle")


func test_watchtower_auto_attacks_and_healing_shrine_heals() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var tower: BuildingEntity = _complete_building(world, PLAYER, &"building.watchtower", camp.global_position)
	assert_not_null(tower)
	assert_true(tower.is_constructed())
	var tower_cost: Dictionary = world.get_building_definition(&"building.watchtower").get_cost()
	assert_eq(world.get_player_resources(PLAYER), {
		"wood": 200 - int(tower_cost.get("wood", 0)),
		"stone": 100 - int(tower_cost.get("stone", 0)),
		"gold": 50 - int(tower_cost.get("gold", 0)),
		"food": 100 - int(tower_cost.get("food", 0)),
	})
	var enemy_militia: SkirmishUnitEntity = _floor_units(world, ENEMY)[0]
	enemy_militia.global_position = tower.global_position + Vector3(4.0, tower.global_position.y, 0.0)
	world.advance(0.1)
	assert_almost_eq(enemy_militia.get_health(), 46.0, 0.01, "watchtower fires 14 damage at enemy inside range")
	world.advance(0.5)
	assert_almost_eq(enemy_militia.get_health(), 46.0, 0.01, "watchtower respects its 1.2s attack interval")
	world.advance(0.8)
	assert_almost_eq(enemy_militia.get_health(), 32.0, 0.01, "watchtower fires again after cooldown")
	var removed: Array[int] = []
	world.entity_removed.connect(func(entity_id: int) -> void:
		removed.append(entity_id))
	_simulate(world, 6.0)
	assert_false(enemy_militia.is_alive(), "watchtower kills a unit that stays in range")
	assert_true(removed.has(enemy_militia.entity_id))
	# Healing shrine heals nearby friendly units up to max health.
	var shrine: BuildingEntity = _complete_building(world, PLAYER, &"building.healing_shrine", camp.global_position)
	assert_not_null(shrine)
	assert_true(shrine.is_constructed())
	var shrine_cost: Dictionary = world.get_building_definition(&"building.healing_shrine").get_cost()
	assert_eq(world.get_player_resources(PLAYER), {
		"wood": 200 - int(tower_cost.get("wood", 0)) - int(shrine_cost.get("wood", 0)),
		"stone": 100 - int(tower_cost.get("stone", 0)) - int(shrine_cost.get("stone", 0)),
		"gold": 50 - int(tower_cost.get("gold", 0)) - int(shrine_cost.get("gold", 0)),
		"food": 100 - int(tower_cost.get("food", 0)) - int(shrine_cost.get("food", 0)),
	})
	var own_militia: SkirmishUnitEntity = _floor_units(world, PLAYER)[0]
	own_militia.global_position = shrine.global_position + Vector3(2.0, shrine.global_position.y, 0.0)
	own_militia.get_state().apply_damage(40.0)
	assert_almost_eq(own_militia.get_health(), 20.0)
	world.advance(1.0)
	assert_almost_eq(own_militia.get_health(), 24.0, 0.01, "shrine heals 4 HP/s to friendly unit in range")
	_simulate(world, 15.0)
	assert_almost_eq(own_militia.get_health(), 60.0, 0.01, "healing never exceeds max health")


# --- Victory ----------------------------------------------------------------

func test_town_center_destruction_emits_match_ended_once() -> void:
	var world: SkirmishWorld = await _create_world()
	var ended: Array[int] = []
	world.match_ended.connect(func(winner_player_id: int) -> void:
		ended.append(winner_player_id))
	var enemy_camp: BuildingEntity = _town_center(world, ENEMY)
	var militia: SkirmishUnitEntity = _floor_units(world, PLAYER)[0]
	enemy_camp.get_state().apply_damage(enemy_camp.get_max_health() - 10.0)
	militia.global_position = enemy_camp.global_position + Vector3(4.0, 0.0, 0.0)
	assert_true(world.request_attack(PLAYER, _ids([militia.entity_id]), enemy_camp.entity_id))
	var guard: int = 0
	while ended.is_empty() and guard < 300:
		world.advance(0.1)
		guard += 1
	assert_eq(ended.size(), 1)
	assert_eq(ended[0], PLAYER)
	assert_true(world.is_match_over())
	assert_eq(world.get_winner_player_id(), PLAYER)
	assert_eq(world.get_buildings(ENEMY).size(), 0)
	# Further ticks and commands do nothing and never re-emit.
	world.advance(1.0)
	world.advance(1.0)
	assert_eq(ended.size(), 1, "match_ended fires exactly once")
	assert_false(world.request_move(PLAYER, _ids([militia.entity_id]), Vector3(-2.0, 0.0, 2.0)))
	assert_false(world.request_attack(PLAYER, _ids([militia.entity_id]), 12345))
	assert_true(PrerequisiteFixture.placement_matches(world.can_place_building(PLAYER, &"building.barracks", Vector3(-2.0, 0.0, 2.0)), false, &"match_over"))
	var build_after: Dictionary = world.request_build(PLAYER, _ids([_workers(world)[0].entity_id]), &"building.barracks", Vector3(-2.0, 0.0, 2.0))
	assert_false(bool(build_after["ok"]))
	assert_eq(world.request_train(PLAYER, _town_center(world, PLAYER).entity_id, &"unit.worker"), {"ok": false, "reason": &"match_over"})
	# Losing side: player Town Center destroyed gives the enemy the win.
	var world2: SkirmishWorld = await _create_world()
	var ended2: Array[int] = []
	world2.match_ended.connect(func(winner_player_id: int) -> void:
		ended2.append(winner_player_id))
	var player_camp: BuildingEntity = _town_center(world2, PLAYER)
	var enemy_militia: SkirmishUnitEntity = _floor_units(world2, ENEMY)[0]
	player_camp.get_state().apply_damage(player_camp.get_max_health() - 1.0)
	enemy_militia.global_position = player_camp.global_position + Vector3(-3.5, 0.0, 0.0)
	assert_true(world2.request_attack(ENEMY, _ids([enemy_militia.entity_id]), player_camp.entity_id))
	guard = 0
	while ended2.is_empty() and guard < 300:
		world2.advance(0.1)
		guard += 1
	assert_eq(ended2.size(), 1)
	assert_eq(ended2[0], ENEMY)
	assert_true(world2.is_match_over())
	assert_eq(world2.get_winner_player_id(), ENEMY)
	assert_eq(ended.size(), 1, "first world is unaffected")


# --- AI ---------------------------------------------------------------------

func test_ai_gathers_builds_trains_and_attacks_through_public_intents() -> void:
	var world: SkirmishWorld = await _create_world(true)
	var ai: SkirmishAiController = world.get_ai_controller()
	assert_not_null(ai)
	assert_true(ai.is_enabled())
	# Opening delay: the AI waits before issuing its first intents.
	_simulate(world, 1.5)
	assert_eq(world.get_units(ENEMY).size(), 3)
	assert_eq(world.get_buildings(ENEMY).size(), 1)
	assert_eq(world.get_player_resources(ENEMY), {"wood": 200, "stone": 100, "gold": 50, "food": 100})
	for worker: SkirmishUnitEntity in _workers(world, ENEMY):
		assert_eq(worker.get_worker_task(), &"idle", "AI does nothing during opening delay")
		assert_eq(worker.get_specialization(), &"", "AI workers are still generic during opening delay")
	var ai_specialized: Array = []
	world.worker_specialized.connect(func(worker: SkirmishUnitEntity, spec_id: StringName) -> void:
		if worker.owner_player_id == ENEMY:
			ai_specialized.append([worker, spec_id]))
	var ai_completed: Array[BuildingEntity] = []
	world.building_completed.connect(func(building: BuildingEntity) -> void:
		if building.owner_player_id == ENEMY:
			ai_completed.append(building))
	var ai_trained: Array[SkirmishUnitEntity] = []
	world.unit_trained.connect(func(unit: SkirmishUnitEntity) -> void:
		if unit.owner_player_id == ENEMY:
			ai_trained.append(unit))
	# Deterministic AI pacing after BUILD_PLAN starts with the Resource Camp.
	# Age-bank food priority leaves the Builder as the early wood gatherer, so
	# wood-only Barracks/Blacksmith and the first drill/units land later than
	# the old 250 s probe (which predated the age-reserve economy fixes).
	_simulate(world, 420.0)
	var busy_workers: int = 0
	for worker: SkirmishUnitEntity in _workers(world, ENEMY):
		var task: StringName = worker.get_worker_task()
		if task == &"gather" or task == &"deliver" or task == &"build":
			busy_workers += 1
	assert_true(busy_workers >= 1, "AI workers gather/build")
	assert_true(ai_completed.size() >= 1, "AI completes a constructed building")
	var completed_ids: Array[StringName] = []
	for building: BuildingEntity in ai_completed:
		completed_ids.append(building.definition.building_id)
	assert_true(completed_ids.has(&"building.barracks"), "AI builds a Barracks, got: %s" % str(completed_ids))
	assert_true(ai_trained.size() >= 1, "AI trains units from constructed buildings")
	var gathered: bool = false
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.get_remaining() < node.get_max_amount():
			gathered = true
	assert_true(gathered, "AI gathers resources from nodes")
	assert_greater(_town_center(world, ENEMY).get_health(), 0.0)
	# AI specializes Workers deterministically, matches nodes to specialties and
	# keeps producing units/buildings.
	assert_true(ai_specialized.size() >= 2, "AI specializes its starting workers within the first decisions")
	if ai_specialized.size() >= 2:
		assert_eq(ai_specialized[0][1], &"worker.miner", "first AI worker becomes a Miner")
		assert_eq(ai_specialized[1][1], &"worker.farmer", "second AI worker becomes a Farmer")
	var saw_miner: bool = false
	var saw_farmer: bool = false
	var ai_workers: Array[SkirmishUnitEntity] = _workers(world, ENEMY)
	assert_true(ai_workers.size() >= 1, "AI keeps workers alive")
	for worker: SkirmishUnitEntity in ai_workers:
		var spec_id: StringName = worker.get_specialization()
		assert_false(spec_id.is_empty(), "every AI Worker is specialized once two exist")
		if spec_id == &"worker.miner":
			saw_miner = true
		elif spec_id == &"worker.farmer":
			saw_farmer = true
		var node: ResourceNodeEntity = world.get_resource_node_by_id(worker.get_task_target_id())
		if node != null and node.is_alive():
			if spec_id == &"worker.miner":
				var miner_kind: StringName = node.get_gathered_kind()
				if miner_kind != &"stone" and miner_kind != &"gold":
					# Saturated gold/stone goals allow an off-role wood/food trip.
					var miner_resources: Dictionary = world.get_player_resources(ENEMY)
					assert_true(
						int(miner_resources.get("gold", 0)) >= int(ai.call("_gold_stock_goal"))
						and int(miner_resources.get("stone", 0)) >= SkirmishAiController.STONE_STOCK_GOAL,
						"Miner off-role (%s) only once gold/stone goals are saturated" % String(miner_kind)
					)
			elif spec_id == &"worker.farmer":
				var farmer_kind: StringName = node.get_gathered_kind()
				var farmer_kinds: Array[StringName] = [&"wood", &"berry", &"sheep", &"deer", &"boar"]
				assert_true(
					farmer_kinds.has(farmer_kind),
					"Farmer gathers wood or food nodes, got %s" % String(node.resource_kind)
				)
			elif spec_id == &"worker.builder":
				assert_false(node.is_naval_kind(), "Builder never gathers fish")
	assert_true(saw_miner, "AI fields a specialized Miner")
	assert_true(saw_farmer, "AI fields a specialized Farmer")
	assert_true(ai_trained.size() >= 1, "AI production continues after specialization")
	# Age-bank policy suppresses Worker-consuming drills while saving for the
	# next age/core structure; drill validation lives in test_skirmish_drill.gd.
	# AI keeps playing until the idle player's Town Center falls.
	var guard: int = 0
	while not world.is_match_over() and guard < 9000:
		world.advance(0.1)
		guard += 1
	assert_true(world.is_match_over(), "AI attacks and finishes an idle player")
	assert_eq(world.get_winner_player_id(), ENEMY)
	assert_null(_town_center(world, PLAYER))


func test_ai_can_be_disabled_and_resumes_when_reenabled() -> void:
	var world: SkirmishWorld = await _create_world(true)
	world.set_ai_enabled(false)
	assert_false(world.get_ai_controller().is_enabled())
	_simulate(world, 25.0)
	assert_eq(world.get_units(ENEMY).size(), 3, "disabled AI trains nothing")
	assert_eq(world.get_buildings(ENEMY).size(), 1, "disabled AI builds nothing")
	assert_eq(world.get_player_resources(ENEMY), {"wood": 200, "stone": 100, "gold": 50, "food": 100})
	for worker: SkirmishUnitEntity in _workers(world, ENEMY):
		assert_eq(worker.get_worker_task(), &"idle")
	assert_almost_eq(_town_center(world, PLAYER).get_health(), 1500.0)
	assert_false(world.is_match_over())
	world.set_ai_enabled(true)
	assert_true(world.get_ai_controller().is_enabled())
	_simulate(world, 22.0)
	var busy: bool = false
	for worker: SkirmishUnitEntity in _workers(world, ENEMY):
		if worker.get_worker_task() != &"idle":
			busy = true
	assert_true(busy, "re-enabled AI resumes gathering")
	assert_false(world.is_match_over())


# --- Battle Realms drill ----------------------------------------------------

func test_drill_validation_rejection_matrix() -> void:
	var world: SkirmishWorld = await _create_world()
	var workers: Array[SkirmishUnitEntity] = _workers(world)
	var worker: SkirmishUnitEntity = workers[0]
	var militia: SkirmishUnitEntity = _floor_units(world)[0]
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var enemy_camp: BuildingEntity = _town_center(world, ENEMY)
	var enemy_worker: SkirmishUnitEntity = _workers(world, ENEMY)[0]
	var swordsman_drill_cost: Dictionary = world.get_drill_cost(&"unit.swordsman")
	assert_eq(swordsman_drill_cost, {"wood": 0, "stone": 0, "gold": 12, "food": 27})
	assert_eq(world.get_drill_cost(&"unit.dragon"), {"wood": 0, "stone": 0, "gold": 0})
	assert_almost_eq(world.get_drill_time(&"unit.swordsman"), 13.0 * 0.7)
	assert_almost_eq(world.get_drill_time(&"unit.dragon"), 0.0)
	var barracks: BuildingEntity = _complete_building(world, PLAYER, &"building.barracks", camp.global_position)
	assert_not_null(barracks)
	# Swordsman drill requires the Veteran Barracks (Tier II, Feudal-unlocked).
	_force_advance_age(world, PLAYER, 2)
	_upgrade_building_to_tier(world, PLAYER, barracks, 2)
	# Unconstructed own site (Archery Range: 90 wood 30 stone; affordable after Barracks).
	var site_pos: Vector3 = _find_open_position(world, PLAYER, &"building.archery_range", camp.global_position)
	var site_result: Dictionary = world.request_build(PLAYER, _ids([workers[1].entity_id]), &"building.archery_range", site_pos)
	assert_true(bool(site_result["ok"]), "archery site placed: %s" % String(site_result["reason"]))
	var site: BuildingEntity = site_result["building"] as BuildingEntity
	var before_res: Dictionary = world.get_player_resources(PLAYER)
	var unit_count_before: int = world.get_units(PLAYER).size()
	# 1) Ownership / existence (step 2 and step 3 both map to not_owner).
	assert_eq(world.can_drill_worker(PLAYER, 999999, barracks.entity_id, &"unit.swordsman"), {"ok": false, "reason": &"not_owner"})
	assert_eq(world.can_drill_worker(PLAYER, enemy_worker.entity_id, barracks.entity_id, &"unit.swordsman"), {"ok": false, "reason": &"not_owner"})
	assert_eq(world.can_drill_worker(PLAYER, barracks.entity_id, barracks.entity_id, &"unit.swordsman"), {"ok": false, "reason": &"not_owner"}, "non-unit worker id")
	assert_eq(world.can_drill_worker(PLAYER, worker.entity_id, 999999, &"unit.swordsman"), {"ok": false, "reason": &"not_owner"})
	assert_eq(world.can_drill_worker(PLAYER, worker.entity_id, enemy_camp.entity_id, &"unit.worker"), {"ok": false, "reason": &"not_owner"}, "enemy building checked before trains")
	assert_eq(world.can_drill_worker(ENEMY, worker.entity_id, barracks.entity_id, &"unit.swordsman"), {"ok": false, "reason": &"not_owner"})
	# 2) Non-worker cannot be drilled (checked before building validation).
	assert_eq(world.can_drill_worker(PLAYER, militia.entity_id, 999999, &"unit.swordsman"), {"ok": false, "reason": &"not_worker"})
	assert_eq(world.can_drill_worker(PLAYER, militia.entity_id, barracks.entity_id, &"unit.swordsman"), {"ok": false, "reason": &"not_worker"})
	# 3) Unconstructed / unit not offered by that building / worker targets.
	assert_eq(world.can_drill_worker(PLAYER, worker.entity_id, site.entity_id, &"unit.archer"), {"ok": false, "reason": &"not_constructed"})
	assert_eq(world.can_drill_worker(PLAYER, worker.entity_id, barracks.entity_id, &"unit.archer"), {"ok": false, "reason": &"cannot_train"})
	assert_eq(world.can_drill_worker(PLAYER, worker.entity_id, barracks.entity_id, &"unit.lancer"), {"ok": false, "reason": &"cannot_train"})
	assert_eq(world.can_drill_worker(PLAYER, worker.entity_id, barracks.entity_id, &"unit.worker"), {"ok": false, "reason": &"cannot_train"})
	assert_eq(world.can_drill_worker(PLAYER, worker.entity_id, barracks.entity_id, &"unit.dragon"), {"ok": false, "reason": &"cannot_train"})
	assert_eq(world.can_drill_worker(PLAYER, worker.entity_id, camp.entity_id, &"unit.swordsman"), {"ok": false, "reason": &"cannot_train"})
	assert_eq(world.can_drill_worker(PLAYER, worker.entity_id, camp.entity_id, &"unit.worker"), {"ok": false, "reason": &"cannot_train"}, "workers cannot be drilled into workers")
	# Rejected requests report the same reason and mutate nothing.
	var rejected: Dictionary = world.request_drill_worker(PLAYER, militia.entity_id, barracks.entity_id, &"unit.swordsman")
	assert_eq(rejected, {"ok": false, "reason": &"not_worker"})
	assert_eq(world.get_units(PLAYER).size(), unit_count_before)
	assert_eq(world.get_player_resources(PLAYER), before_res)
	assert_true(world.get_production_queue_entries(barracks.entity_id).is_empty())
	# 4) Queue full: five direct militia entries fill the Barracks queue.
	var inventory: ResourceInventory = world.get_economy()[PLAYER] as ResourceInventory
	inventory.add(&"wood", 2000)
	inventory.add(&"stone", 500)
	inventory.add(&"gold", 2000)
	inventory.add(&"food", 500)
	for index: int in range(5):
		assert_true(bool(world.request_train(PLAYER, barracks.entity_id, &"unit.militia")["ok"]))
	before_res = world.get_player_resources(PLAYER)
	assert_eq(world.can_drill_worker(PLAYER, worker.entity_id, barracks.entity_id, &"unit.swordsman"), {"ok": false, "reason": &"queue_full"})
	rejected = world.request_drill_worker(PLAYER, worker.entity_id, barracks.entity_id, &"unit.swordsman")
	assert_eq(rejected, {"ok": false, "reason": &"queue_full"})
	assert_eq(world.get_units(PLAYER).size(), unit_count_before, "queue_full must not consume the worker")
	assert_eq(world.get_player_resources(PLAYER), before_res, "queue_full must not spend")
	assert_true(world.get_entity_by_id(worker.entity_id) != null)
	assert_eq(world.get_production_queue_entries(barracks.entity_id).size(), 5)


func test_drill_population_affordability_and_match_over_checks() -> void:
	# Population: pop-2 targets need spare room; pop-1 targets are net zero.
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var barracks: BuildingEntity = _complete_building(world, PLAYER, &"building.barracks", camp.global_position)
	# Man-at-Arms is a Castle Age pop-2 target; advancing sets cap to 15+5+10=30.
	_force_advance_age(world, PLAYER, 3)
	assert_eq(world.get_population(PLAYER), {"used": 3, "cap": 30})
	# Man-at-Arms requires the Elite Barracks (Tier III, Castle-unlocked, same +5 pop).
	_upgrade_building_to_tier(world, PLAYER, barracks, 3)
	assert_eq(world.get_population(PLAYER), {"used": 3, "cap": 30}, "tier upgrades keep the population cap")
	var inventory: ResourceInventory = world.get_economy()[PLAYER] as ResourceInventory
	inventory.add(&"wood", 6000)
	inventory.add(&"stone", 2000)
	inventory.add(&"gold", 3000)
	inventory.add(&"food", 6000)
	for index: int in range(5):
		assert_true(bool(world.request_train(PLAYER, camp.entity_id, &"unit.worker")["ok"]))
		assert_true(bool(world.request_train(PLAYER, barracks.entity_id, &"unit.militia")["ok"]))
	var batch_seconds: float = float(world.get_unit_definition(&"unit.militia").train_time_seconds) * 5.0 + 5.0
	_simulate(world, batch_seconds)
	assert_eq(world.get_population(PLAYER)["used"], 13)
	for index: int in range(5):
		assert_true(bool(world.request_train(PLAYER, camp.entity_id, &"unit.worker")["ok"]))
		assert_true(bool(world.request_train(PLAYER, barracks.entity_id, &"unit.militia")["ok"]))
	_simulate(world, batch_seconds)
	assert_eq(world.get_population(PLAYER)["used"], 23)
	for index: int in range(2):
		assert_true(bool(world.request_train(PLAYER, camp.entity_id, &"unit.worker")["ok"]))
	for index: int in range(5):
		assert_true(bool(world.request_train(PLAYER, barracks.entity_id, &"unit.militia")["ok"]))
	_simulate(world, batch_seconds)
	assert_eq(world.get_population(PLAYER), {"used": 30, "cap": 30})
	var workers: Array[SkirmishUnitEntity] = _workers(world)
	var worker: SkirmishUnitEntity = workers[workers.size() - 1]
	var before_res: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.can_drill_worker(PLAYER, worker.entity_id, barracks.entity_id, &"unit.man_at_arms"), {"ok": false, "reason": &"population_cap"}, "pop-2 target needs spare room")
	var rejected: Dictionary = world.request_drill_worker(PLAYER, worker.entity_id, barracks.entity_id, &"unit.man_at_arms")
	assert_eq(rejected, {"ok": false, "reason": &"population_cap"})
	assert_eq(world.get_player_resources(PLAYER), before_res)
	assert_true(world.get_entity_by_id(worker.entity_id) != null, "pop cap rejection keeps the worker")
	assert_true(world.get_production_queue_entries(barracks.entity_id).is_empty())
	assert_eq(world.can_drill_worker(PLAYER, worker.entity_id, barracks.entity_id, &"unit.militia"), {"ok": true, "reason": &"ok"}, "pop-1 target is net zero")
	# Affordability: drill cost must be fully affordable and never partially spent.
	var world2: SkirmishWorld = await _create_world()
	var camp2: BuildingEntity = _town_center(world2, PLAYER)
	var barracks2: BuildingEntity = _complete_building(world2, PLAYER, &"building.barracks", camp2.global_position)
	var worker2: SkirmishUnitEntity = _workers(world2)[0]
	var inventory2: ResourceInventory = world2.get_economy()[PLAYER] as ResourceInventory
	inventory2.spend(inventory2.get_snapshot())
	assert_eq(world2.can_drill_worker(PLAYER, worker2.entity_id, barracks2.entity_id, &"unit.militia"), {"ok": false, "reason": &"not_enough_resources"})
	assert_eq(world2.request_drill_worker(PLAYER, worker2.entity_id, barracks2.entity_id, &"unit.militia"), {"ok": false, "reason": &"not_enough_resources"})
	assert_true(world2.get_entity_by_id(worker2.entity_id) != null)
	assert_true(world2.get_production_queue_entries(barracks2.entity_id).is_empty())
	# Militia drill includes a food cost: one unit short stays rejected without spending.
	var militia_drill_cost: Dictionary = world2.get_drill_cost(&"unit.militia")
	var short_food: int = int(militia_drill_cost.get("food", 0)) - 1
	assert_greater(float(short_food), 0.0, "Militia drill carries a positive food cost")
	inventory2.add(&"gold", 100)
	inventory2.add(&"food", short_food)
	assert_eq(world2.can_drill_worker(PLAYER, worker2.entity_id, barracks2.entity_id, &"unit.militia"), {"ok": false, "reason": &"not_enough_resources"})
	assert_eq(world2.get_player_resources(PLAYER), {"wood": 0, "stone": 0, "gold": 100, "food": short_food})
	inventory2.add(&"food", 1)
	assert_eq(world2.can_drill_worker(PLAYER, worker2.entity_id, barracks2.entity_id, &"unit.militia"), {"ok": true, "reason": &"ok"})
	# Match over: checked first, before ownership/definition checks.
	var enemy_camp: BuildingEntity = _town_center(world2, ENEMY)
	enemy_camp.get_state().apply_damage(enemy_camp.get_max_health())
	assert_true(world2.is_match_over())
	assert_eq(world2.can_drill_worker(PLAYER, worker2.entity_id, barracks2.entity_id, &"unit.militia"), {"ok": false, "reason": &"match_over"})
	assert_eq(world2.can_drill_worker(PLAYER, 123, 456, &"unit.dragon"), {"ok": false, "reason": &"match_over"})
	assert_eq(world2.request_drill_worker(PLAYER, worker2.entity_id, barracks2.entity_id, &"unit.militia"), {"ok": false, "reason": &"match_over"})
	assert_true(world2.get_production_queue_entries(barracks2.entity_id).is_empty())
	assert_true(world2.get_entity_by_id(worker2.entity_id) != null)


func test_drill_worker_success_consumes_worker_and_completes_faster() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var barracks: BuildingEntity = _complete_building(world, PLAYER, &"building.barracks", camp.global_position)
	assert_not_null(barracks)
	# Swordsman drill requires the Veteran Barracks (Tier II, Feudal-unlocked);
	# cost is neutral to the fixture's resource baseline.
	_force_advance_age(world, PLAYER, 2)
	_upgrade_building_to_tier(world, PLAYER, barracks, 2)
	var workers: Array[SkirmishUnitEntity] = _workers(world)
	var worker: SkirmishUnitEntity = workers[0]
	var enemy_militia: SkirmishUnitEntity = _floor_units(world, ENEMY)[0]
	# Let the worker carry some stone so the return-on-drill rule is exercised.
	var stone_node: ResourceNodeEntity = null
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.resource_kind == &"stone":
			stone_node = node
			break
	assert_not_null(stone_node)
	worker.global_position = stone_node.global_position + Vector3(2.0, 0.0, 0.0)
	assert_true(world.request_gather(PLAYER, _ids([worker.entity_id]), stone_node.entity_id))
	var gather_elapsed: float = 0.0
	while worker.get_carried_amount() < 2 and gather_elapsed < 8.0:
		world.advance(0.1)
		gather_elapsed += 0.1
	var carried: int = worker.get_carried_amount()
	assert_true(carried >= 2, "worker should be carrying stone before drill (got %d)" % carried)
	assert_eq(worker.get_carried_kind(), &"stone")
	# Put an enemy attacker on the worker; drilling must clear that attack order.
	enemy_militia.global_position = worker.global_position + Vector3(6.0, 0.0, 0.0)
	assert_true(world.request_attack(ENEMY, _ids([enemy_militia.entity_id]), worker.entity_id))
	assert_eq(enemy_militia.get_worker_task(), &"attack")
	var removed_ids: Array[int] = []
	world.entity_removed.connect(func(entity_id: int) -> void:
		removed_ids.append(entity_id))
	var trained: Array[SkirmishUnitEntity] = []
	world.unit_trained.connect(func(unit: SkirmishUnitEntity) -> void:
		trained.append(unit))
	var feedbacks: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		if player_id == PLAYER:
			feedbacks.append([message, is_error]))
	var population_events: Array = []
	world.population_changed.connect(func(player_id: int, used: int, cap: int) -> void:
		if player_id == PLAYER:
			population_events.append([used, cap]))
	var worker_died: Array[int] = []
	worker.get_state().died.connect(func() -> void:
		worker_died.append(worker.entity_id))
	var worker_state: UnitState = worker.get_state()
	var swordsman_drill_cost: Dictionary = world.get_drill_cost(&"unit.swordsman")
	var before_res: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(before_res, {"wood": 120, "stone": 100, "gold": 50, "food": 100})
	worker.set_selected(true)
	assert_true(worker.is_selected())
	assert_eq(world.can_drill_worker(PLAYER, worker.entity_id, barracks.entity_id, &"unit.swordsman"), {"ok": true, "reason": &"ok"})
	var worker_id: int = worker.entity_id
	var result: Dictionary = world.request_drill_worker(PLAYER, worker_id, barracks.entity_id, &"unit.swordsman")
	assert_eq(result, {"ok": true, "reason": &"ok"})
	# Discounted cost spent once; carried stone returned to the inventory.
	assert_eq(world.get_player_resources(PLAYER), {
		"wood": 120,
		"stone": 100 + carried,
		"gold": 50 - int(swordsman_drill_cost.get("gold", 0)),
		"food": 100 - int(swordsman_drill_cost.get("food", 0)),
	})
	# Worker consumed without a death event.
	assert_null(world.get_entity_by_id(worker_id))
	assert_true(removed_ids.has(worker_id))
	assert_eq(world.get_units(PLAYER).size(), 2, "worker removed from roster immediately")
	assert_false(world.get_selectables().has(worker))
	assert_false(worker.is_selected(), "worker deselected on drill")
	assert_eq(worker_died.size(), 0, "drill is not a death event")
	assert_true(worker_state.is_alive(), "consumed worker never took lethal damage")
	assert_eq(enemy_militia.get_worker_task(), &"idle", "attackers targeting the worker are cleared")
	# Population drops by one immediately and a population signal fires.
	assert_eq(world.get_population(PLAYER), {"used": 2, "cap": 25})
	assert_true(population_events.size() >= 1)
	assert_eq(population_events[population_events.size() - 1], [2, 25])
	# Queue exposes the drill entry and drill feedback.
	assert_eq(world.get_production_queue_entries(barracks.entity_id), [{"unit_id": &"unit.swordsman", "is_drill": true}])
	assert_eq(world.get_production_queue(barracks.entity_id), [&"unit.swordsman"] as Array[StringName])
	assert_almost_eq(world.get_production_progress(barracks.entity_id), 0.0)
	assert_eq(feedbacks[feedbacks.size() - 1], ["Worker entered Veteran Barracks for drill: Swordsman.", false])
	# Drill finishes after get_drill_time, well before the direct train time.
	var drill_time: float = float(world.get_drill_time(&"unit.swordsman"))
	var before_finish: float = drill_time - 0.3
	world.advance(before_finish)
	assert_true(trained.is_empty(), "drill must not finish before get_drill_time")
	assert_eq(world.get_units(PLAYER).size(), 2)
	assert_almost_eq(world.get_production_progress(barracks.entity_id), before_finish / drill_time, 0.001)
	world.advance(0.4)
	assert_eq(trained.size(), 1, "drill completes after get_drill_time")
	var soldier: SkirmishUnitEntity = trained[0]
	assert_eq(soldier.definition.unit_id, &"unit.swordsman")
	assert_eq(soldier.owner_player_id, PLAYER)
	assert_true(soldier.is_alive())
	assert_almost_eq(soldier.get_max_health(), 110.0)
	assert_less_equal(_planar(soldier.global_position, barracks.global_position), barracks.get_footprint_radius() + 2.0, "spawns at the building exit")
	assert_true(world.get_bounds().has_point(Vector2(soldier.global_position.x, soldier.global_position.z)))
	assert_eq(world.get_units(PLAYER).size(), 3)
	assert_eq(world.get_population(PLAYER), {"used": 3, "cap": 25})
	assert_true(world.get_production_queue_entries(barracks.entity_id).is_empty())
	assert_almost_eq(world.get_production_progress(barracks.entity_id), 0.0)
	assert_eq(feedbacks[feedbacks.size() - 1], ["Drill complete: Swordsman.", false])
	assert_eq(worker_died.size(), 0)


# --- Worker specialization --------------------------------------------------

func _gather_probe(spec_id: StringName, kind: StringName, seconds: float) -> Dictionary:
	var world: SkirmishWorld = await _create_world()
	var worker: SkirmishUnitEntity = _workers(world)[0]
	var node: ResourceNodeEntity = null
	for candidate: ResourceNodeEntity in world.get_resource_nodes():
		if candidate.resource_kind == kind:
			node = candidate
			break
	assert_not_null(node)
	if spec_id != &"":
		assert_eq(world.request_specialize_worker(PLAYER, worker.entity_id, spec_id), {"ok": true, "reason": &"ok"})
	worker.global_position = node.global_position + Vector3(2.0, 0.0, 0.0)
	assert_true(world.request_gather(PLAYER, _ids([worker.entity_id]), node.entity_id))
	var elapsed: float = 0.0
	while elapsed < seconds - 0.0001 and not world.is_match_over():
		var slice: float = minf(0.1, seconds - elapsed)
		world.advance(slice)
		elapsed += slice
	return {
		"carried": worker.get_carried_amount(),
		"carried_kind": worker.get_carried_kind(),
		"rate": worker.get_effective_gather_rate(kind),
		"deposited": int(world.get_player_resources(PLAYER)[String(kind)]),
		"node_remaining": node.get_remaining(),
	}


func test_farmer_and_miner_gather_faster_than_generic() -> void:
	var generic_wood: Dictionary = await _gather_probe(&"", &"wood", 6.0)
	var farmer_wood: Dictionary = await _gather_probe(&"worker.farmer", &"wood", 6.0)
	var miner_wood: Dictionary = await _gather_probe(&"worker.miner", &"wood", 6.0)
	var generic_stone: Dictionary = await _gather_probe(&"", &"stone", 10.0)
	var farmer_stone: Dictionary = await _gather_probe(&"worker.farmer", &"stone", 10.0)
	var miner_stone: Dictionary = await _gather_probe(&"worker.miner", &"stone", 10.0)
	var generic_gold: Dictionary = await _gather_probe(&"", &"gold", 6.0)
	var miner_gold: Dictionary = await _gather_probe(&"worker.miner", &"gold", 6.0)
	var builder_wood: Dictionary = await _gather_probe(&"worker.builder", &"wood", 6.0)
	assert_eq(generic_wood["carried_kind"], &"wood")
	assert_almost_eq(float(generic_wood["rate"]), 0.8, 0.0001)
	assert_almost_eq(float(farmer_wood["rate"]), 1.28, 0.0001)
	assert_almost_eq(float(miner_wood["rate"]), 0.64, 0.0001, "Miner off-role drawback -20%")
	assert_almost_eq(float(miner_stone["rate"]), 1.28, 0.0001)
	assert_almost_eq(float(miner_gold["rate"]), 1.28, 0.0001)
	assert_almost_eq(float(generic_stone["rate"]), 0.8, 0.0001)
	assert_almost_eq(float(farmer_stone["rate"]), 0.64, 0.0001, "Farmer off-role drawback -20%")
	assert_almost_eq(float(builder_wood["rate"]), 0.56, 0.0001, "Builder off-role drawback -30%")
	assert_true(int(farmer_wood["carried"]) > int(generic_wood["carried"]), "Farmer gathers wood faster (%d vs %d)" % [int(farmer_wood["carried"]), int(generic_wood["carried"])])
	assert_true(int(farmer_wood["carried"]) >= int(generic_wood["carried"]) + 2, "Farmer wood advantage is clearly measurable")
	assert_true(int(miner_wood["carried"]) < int(generic_wood["carried"]), "Miner gathers wood slower (%d vs %d)" % [int(miner_wood["carried"]), int(generic_wood["carried"])])
	assert_true(int(farmer_stone["carried"]) < int(generic_stone["carried"]), "Farmer mines stone slower (%d vs %d)" % [int(farmer_stone["carried"]), int(generic_stone["carried"])])
	assert_true(int(builder_wood["carried"]) < int(generic_wood["carried"]), "Builder gathers wood slower (%d vs %d)" % [int(builder_wood["carried"]), int(generic_wood["carried"])])
	assert_true(int(miner_stone["carried"]) > int(generic_stone["carried"]), "Miner gathers stone faster")
	assert_true(int(miner_gold["carried"]) > int(generic_gold["carried"]), "Miner gathers gold faster")
	assert_true(int(farmer_wood["node_remaining"]) < int(generic_wood["node_remaining"]), "faster harvest depletes wood sooner")
	assert_true(int(miner_stone["node_remaining"]) < int(generic_stone["node_remaining"]), "faster harvest depletes stone sooner")


func test_specialize_worker_validation_and_success() -> void:
	var world: SkirmishWorld = await _create_world()
	assert_eq(world.get_worker_specialization_ids(), [&"worker.farmer", &"worker.miner", &"worker.builder", &"worker.lumberjack", &"worker.fisherman", &"worker.trader", &"worker.scholar"] as Array[StringName])
	assert_eq(world.get_worker_specializations().size(), 7)
	assert_not_null(world.get_worker_specialization_definition(&"worker.farmer"))
	assert_not_null(world.get_worker_specialization_definition(&"worker.miner"))
	assert_not_null(world.get_worker_specialization_definition(&"worker.builder"))
	assert_null(world.get_worker_specialization_definition(&"worker.unknown"))
	assert_null(world.get_worker_specialization_definition(&""))
	var workers: Array[SkirmishUnitEntity] = _workers(world)
	var worker: SkirmishUnitEntity = workers[0]
	var other: SkirmishUnitEntity = workers[1]
	var militia: SkirmishUnitEntity = _floor_units(world)[0]
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var enemy_worker: SkirmishUnitEntity = _workers(world, ENEMY)[0]
	var barracks: BuildingEntity = _complete_building(world, PLAYER, &"building.barracks", camp.global_position)
	assert_not_null(barracks)
	var before_res: Dictionary = world.get_player_resources(PLAYER)
	var before_units: int = world.get_units(PLAYER).size()
	var before_pop: Dictionary = world.get_population(PLAYER)
	var feedbacks: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		feedbacks.append([player_id, message, is_error]))
	var events: Array = []
	world.worker_specialized.connect(func(target: SkirmishUnitEntity, spec_id: StringName) -> void:
		events.append([target, spec_id]))
	# Ownership / existence.
	assert_eq(world.can_specialize_worker(PLAYER, 999999, &"worker.farmer"), {"ok": false, "reason": &"not_owner"})
	assert_eq(world.can_specialize_worker(PLAYER, enemy_worker.entity_id, &"worker.farmer"), {"ok": false, "reason": &"not_owner"})
	assert_eq(world.can_specialize_worker(ENEMY, worker.entity_id, &"worker.farmer"), {"ok": false, "reason": &"not_owner"})
	assert_eq(world.can_specialize_worker(PLAYER, camp.entity_id, &"worker.farmer"), {"ok": false, "reason": &"not_owner"}, "building id is not a unit")
	assert_eq(world.can_specialize_worker(PLAYER, barracks.entity_id, &"worker.farmer"), {"ok": false, "reason": &"not_owner"})
	# Role checked before spec id.
	assert_eq(world.can_specialize_worker(PLAYER, militia.entity_id, &"worker.farmer"), {"ok": false, "reason": &"not_worker"})
	assert_eq(world.can_specialize_worker(PLAYER, militia.entity_id, &"worker.unknown"), {"ok": false, "reason": &"not_worker"})
	assert_eq(world.request_specialize_worker(PLAYER, militia.entity_id, &"worker.farmer"), {"ok": false, "reason": &"not_worker"})
	assert_eq(feedbacks[feedbacks.size() - 1], [PLAYER, "Only Workers can be specialized.", true])
	# Unknown / empty specialization ids.
	assert_eq(world.can_specialize_worker(PLAYER, worker.entity_id, &"worker.unknown"), {"ok": false, "reason": &"unknown_specialization"})
	assert_eq(world.can_specialize_worker(PLAYER, worker.entity_id, &""), {"ok": false, "reason": &"unknown_specialization"})
	assert_eq(world.can_specialize_worker(PLAYER, worker.entity_id, &"unit.worker"), {"ok": false, "reason": &"unknown_specialization"})
	assert_eq(world.request_specialize_worker(PLAYER, worker.entity_id, &"worker.unknown"), {"ok": false, "reason": &"unknown_specialization"})
	assert_eq(world.get_player_resources(PLAYER), before_res)
	assert_eq(world.get_units(PLAYER).size(), before_units)
	assert_eq(world.get_population(PLAYER), before_pop)
	assert_true(events.is_empty())
	assert_eq(worker.get_specialization(), &"")
	assert_eq(worker.get_specialization_definition(), null)
	assert_eq(worker.get_display_name(), "Worker")
	assert_false(worker.apply_specialization(null), "null definition rejected")
	# Success is instant, charges the fee once, preserves population and emits once.
	assert_eq(world.can_specialize_worker(PLAYER, worker.entity_id, &"worker.farmer"), {"ok": true, "reason": &"ok"})
	assert_eq(world.request_specialize_worker(PLAYER, worker.entity_id, &"worker.farmer"), {"ok": true, "reason": &"ok"})
	assert_eq(worker.get_specialization(), &"worker.farmer")
	assert_eq(worker.get_specialization_definition(), world.get_worker_specialization_definition(&"worker.farmer"))
	assert_eq(worker.get_display_name(), "Farmer")
	assert_true(worker.is_worker())
	assert_true(worker.is_alive())
	assert_eq(world.get_entity_by_id(worker.entity_id), worker)
	assert_eq(world.get_units(PLAYER).size(), before_units)
	assert_eq(world.get_population(PLAYER), before_pop)
	var after_farmer: Dictionary = {
		"wood": int(before_res["wood"]) - 5,
		"stone": int(before_res["stone"]) - 5,
		"gold": int(before_res["gold"]) - 15,
		"food": int(before_res["food"]),
	}
	assert_eq(world.get_player_resources(PLAYER), after_farmer, "Farmer fee 5 wood + 5 stone + 15 gold spent once")
	assert_eq(events.size(), 1)
	assert_eq(events[0], [worker, &"worker.farmer"])
	assert_eq(feedbacks[feedbacks.size() - 1], [PLAYER, "Worker specialized as Farmer.", false])
	# Already-specialized rejects further specialization; unknown id still wins.
	assert_eq(world.can_specialize_worker(PLAYER, worker.entity_id, &"worker.miner"), {"ok": false, "reason": &"already_specialized"})
	assert_eq(world.request_specialize_worker(PLAYER, worker.entity_id, &"worker.builder"), {"ok": false, "reason": &"already_specialized"})
	assert_eq(feedbacks[feedbacks.size() - 1], [PLAYER, "That Worker is already specialized.", true])
	assert_eq(world.can_specialize_worker(PLAYER, worker.entity_id, &"worker.unknown"), {"ok": false, "reason": &"unknown_specialization"})
	assert_eq(worker.get_specialization(), &"worker.farmer")
	assert_eq(world.get_player_resources(PLAYER), after_farmer, "rejected specialization never refunds or re-charges")
	assert_eq(events.size(), 1)
	# Direct entity rules: repeated apply rejected.
	assert_false(worker.apply_specialization(world.get_worker_specialization_definition(&"worker.builder")))
	assert_eq(worker.get_specialization(), &"worker.farmer")
	assert_false(militia.apply_specialization(world.get_worker_specialization_definition(&"worker.farmer")))
	assert_null(militia.get_specialization_definition())
	assert_eq(militia.get_specialization(), &"")
	# Other workers receive another specialization and pay its own fee.
	assert_eq(world.request_specialize_worker(PLAYER, other.entity_id, &"worker.miner"), {"ok": true, "reason": &"ok"})
	assert_eq(other.get_specialization(), &"worker.miner")
	assert_eq(other.get_display_name(), "Miner")
	assert_eq(world.get_player_resources(PLAYER), {
		"wood": int(after_farmer["wood"]) - 5,
		"stone": int(after_farmer["stone"]) - 15,
		"gold": int(after_farmer["gold"]) - 10,
		"food": int(after_farmer["food"]),
	}, "Miner fee 5 wood + 15 stone + 10 gold spent once")
	assert_eq(worker.get_specialization(), &"worker.farmer", "first worker unchanged")
	assert_eq(worker.get_display_name(), "Farmer")
	assert_eq(events.size(), 2)
	assert_eq(events[1], [other, &"worker.miner"])


func _make_paid_specialization() -> WorkerSpecializationDefinition:
	var definition := WorkerSpecializationDefinition.new()
	definition.specialization_id = &"worker.paid_smith"
	definition.display_name = "Paid Smith"
	definition.description = "Synthetic paid specialization used to test cost handling."
	var bonus: Array[StringName] = [&"gold"]
	definition.bonus_resources = bonus
	definition.gather_rate_multiplier = 2.0
	definition.build_speed_multiplier = 1.0
	definition.wood_cost = 25
	definition.gold_cost = 10
	return definition


func test_specialize_worker_cost_path_and_effective_rates() -> void:
	var world: SkirmishWorld = await _create_world()
	var paid: WorkerSpecializationDefinition = _make_paid_specialization()
	assert_true(paid.is_valid(), "synthetic paid spec must validate: %s" % str(paid.validate()))
	world.get_worker_specializations()[paid.specialization_id] = paid
	var worker: SkirmishUnitEntity = _workers(world)[0]
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var enemy_camp: BuildingEntity = _town_center(world, ENEMY)
	assert_eq(world.get_worker_specialization_definition(&"worker.paid_smith"), paid)
	assert_true(world.get_worker_specialization_ids().has(&"worker.paid_smith"))
	# Generic rates.
	assert_eq(worker.get_specialization(), &"")
	assert_eq(worker.get_display_name(), "Worker")
	assert_almost_eq(worker.get_effective_gather_rate(&"wood"), 0.8, 0.0001)
	assert_almost_eq(worker.get_effective_gather_rate(&"stone"), 0.8, 0.0001)
	assert_almost_eq(worker.get_effective_gather_rate(&"gold"), 0.8, 0.0001)
	assert_almost_eq(worker.get_effective_gather_rate(&"food"), 0.8, 0.0001, "unknown kinds use base rate")
	assert_almost_eq(worker.get_effective_build_power(), 1.0, 0.0001)
	var events: Array = []
	world.worker_specialized.connect(func(target: SkirmishUnitEntity, spec_id: StringName) -> void:
		events.append([target, spec_id]))
	var feedbacks: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		if player_id == PLAYER:
			feedbacks.append([message, is_error]))
	# Not enough resources: drain wood to 24 (cost is 25 wood + 10 gold).
	var inventory: ResourceInventory = world.get_economy()[PLAYER] as ResourceInventory
	inventory.spend({"wood": 176, "stone": 0, "gold": 0})
	assert_eq(world.get_player_resources(PLAYER), {"wood": 24, "stone": 100, "gold": 50, "food": 100})
	assert_eq(world.can_specialize_worker(PLAYER, worker.entity_id, &"worker.paid_smith"), {"ok": false, "reason": &"not_enough_resources"})
	assert_eq(world.request_specialize_worker(PLAYER, worker.entity_id, &"worker.paid_smith"), {"ok": false, "reason": &"not_enough_resources"})
	assert_eq(world.get_player_resources(PLAYER), {"wood": 24, "stone": 100, "gold": 50, "food": 100})
	assert_eq(worker.get_specialization(), &"")
	assert_eq(worker.get_display_name(), "Worker")
	assert_true(events.is_empty())
	assert_eq(feedbacks[feedbacks.size() - 1], ["Not enough resources to specialize.", true])
	# Exactly enough (25 wood, 10 gold) succeeds and spends once.
	inventory.add(&"wood", 1)
	var before_pop: Dictionary = world.get_population(PLAYER)
	assert_eq(world.can_specialize_worker(PLAYER, worker.entity_id, &"worker.paid_smith"), {"ok": true, "reason": &"ok"})
	assert_eq(world.request_specialize_worker(PLAYER, worker.entity_id, &"worker.paid_smith"), {"ok": true, "reason": &"ok"})
	assert_eq(world.get_player_resources(PLAYER), {"wood": 0, "stone": 100, "gold": 40, "food": 100})
	assert_eq(worker.get_specialization(), &"worker.paid_smith")
	assert_eq(worker.get_display_name(), "Paid Smith")
	assert_eq(world.get_population(PLAYER), before_pop)
	assert_eq(events.size(), 1)
	assert_eq(events[0], [worker, &"worker.paid_smith"])
	assert_eq(feedbacks[feedbacks.size() - 1], ["Worker specialized as Paid Smith.", false])
	# already_specialized is checked before affordability.
	assert_eq(world.can_specialize_worker(PLAYER, worker.entity_id, &"worker.paid_smith"), {"ok": false, "reason": &"already_specialized"})
	assert_eq(world.request_specialize_worker(PLAYER, worker.entity_id, &"worker.paid_smith"), {"ok": false, "reason": &"already_specialized"})
	assert_eq(events.size(), 1)
	# Effective rates: paid spec doubles gold only; other kinds stay generic.
	assert_almost_eq(worker.get_effective_gather_rate(&"gold"), 1.6, 0.0001)
	assert_almost_eq(worker.get_effective_gather_rate(&"wood"), 0.8, 0.0001)
	assert_almost_eq(worker.get_effective_gather_rate(&"stone"), 0.8, 0.0001)
	assert_almost_eq(worker.get_effective_build_power(), 1.0, 0.0001)
	# Match over is checked first, before ownership/spec checks, and mutates nothing.
	var generic_other: SkirmishUnitEntity = _workers(world)[1]
	assert_eq(generic_other.get_specialization(), &"")
	enemy_camp.get_state().apply_damage(enemy_camp.get_max_health())
	assert_true(world.is_match_over())
	assert_eq(world.can_specialize_worker(PLAYER, generic_other.entity_id, &"worker.farmer"), {"ok": false, "reason": &"match_over"})
	assert_eq(world.can_specialize_worker(PLAYER, 12345, &"worker.nope"), {"ok": false, "reason": &"match_over"})
	assert_eq(world.can_specialize_worker(ENEMY, generic_other.entity_id, &"worker.farmer"), {"ok": false, "reason": &"match_over"})
	var res_before_over: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.request_specialize_worker(PLAYER, generic_other.entity_id, &"worker.farmer"), {"ok": false, "reason": &"match_over"})
	assert_eq(world.get_player_resources(PLAYER), res_before_over)
	assert_eq(generic_other.get_specialization(), &"")
	assert_eq(generic_other.get_display_name(), "Worker")
	assert_eq(feedbacks[feedbacks.size() - 1], ["The match is over.", true])
	assert_eq(events.size(), 1, "no worker_specialized after match over")
	# Authored Farmer/Builder effective rates and tech hooks on a second world.
	var world2: SkirmishWorld = await _create_world()
	var w0: SkirmishUnitEntity = _workers(world2)[0]
	var w1: SkirmishUnitEntity = _workers(world2)[1]
	assert_eq(world2.request_specialize_worker(PLAYER, w0.entity_id, &"worker.farmer"), {"ok": true, "reason": &"ok"})
	assert_eq(world2.request_specialize_worker(PLAYER, w1.entity_id, &"worker.builder"), {"ok": true, "reason": &"ok"})
	assert_almost_eq(w0.get_effective_gather_rate(&"wood"), 1.28, 0.0001)
	assert_almost_eq(w0.get_effective_gather_rate(&"stone"), 0.64, 0.0001, "Farmer off-role drawback -20%")
	assert_almost_eq(w0.get_effective_gather_rate(&"gold"), 0.64, 0.0001, "Farmer off-role drawback -20%")
	assert_almost_eq(w0.get_effective_build_power(), 0.75, 0.0001, "Farmer build drawback -25%")
	assert_almost_eq(w1.get_effective_build_power(), 1.8, 0.0001)
	assert_almost_eq(w1.get_effective_gather_rate(&"wood"), 0.56, 0.0001, "Builder off-role drawback -30%")
	assert_almost_eq(w1.get_effective_gather_rate(&"stone"), 0.56, 0.0001, "Builder off-role drawback -30%")
	assert_eq(w0.get_display_name(), "Farmer")
	assert_eq(w1.get_display_name(), "Builder")
	w0.set_economy_multipliers(1.25, 1.5)
	assert_almost_eq(w0.get_effective_gather_rate(&"wood"), 0.8 * 1.25 * 1.6, 0.0001)
	assert_almost_eq(w0.get_effective_gather_rate(&"stone"), 0.8 * 1.25 * 0.8, 0.0001)
	assert_almost_eq(w0.get_effective_build_power(), 1.5 * 0.75, 0.0001)
	w1.set_economy_multipliers(1.25, 1.5)
	assert_almost_eq(w1.get_effective_build_power(), 1.5 * 1.8, 0.0001)
	assert_almost_eq(w1.get_effective_gather_rate(&"wood"), 0.8 * 1.25 * 0.7, 0.0001)
	w0.set_economy_multipliers(NAN, -2.0)
	assert_almost_eq(w0.get_effective_gather_rate(&"wood"), 1.28, 0.0001, "invalid tech multipliers fall back to 1.0")
	assert_almost_eq(w0.get_effective_build_power(), 0.75, 0.0001, "invalid tech multipliers fall back to 1.0")
	w0.set_economy_multipliers(1.0, 1.0)
	assert_almost_eq(w0.get_effective_gather_rate(&"wood"), 1.28, 0.0001)
	# Miner effective rates on a third world.
	var world3: SkirmishWorld = await _create_world()
	var miner: SkirmishUnitEntity = _workers(world3)[0]
	assert_eq(world3.request_specialize_worker(PLAYER, miner.entity_id, &"worker.miner"), {"ok": true, "reason": &"ok"})
	assert_almost_eq(miner.get_effective_gather_rate(&"stone"), 1.28, 0.0001)
	assert_almost_eq(miner.get_effective_gather_rate(&"gold"), 1.28, 0.0001)
	assert_almost_eq(miner.get_effective_gather_rate(&"wood"), 0.64, 0.0001, "Miner off-role drawback -20%")
	assert_almost_eq(miner.get_effective_build_power(), 0.8, 0.0001, "Miner off-role build drawback -20%")
	assert_eq(miner.get_display_name(), "Miner")


func _measure_single_worker_build(spec_id: StringName) -> float:
	var world: SkirmishWorld = await _create_world()
	var worker: SkirmishUnitEntity = _workers(world)[0]
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var position: Vector3 = _find_open_position(world, PLAYER, &"building.barracks", camp.global_position)
	assert_true(is_finite(position.x), "open position for barracks")
	if spec_id != &"":
		assert_eq(world.request_specialize_worker(PLAYER, worker.entity_id, spec_id), {"ok": true, "reason": &"ok"})
	var ids: Array[int] = [worker.entity_id]
	var result: Dictionary = world.request_build(PLAYER, ids, &"building.barracks", position)
	assert_true(bool(result["ok"]), "build placed: %s" % String(result["reason"]))
	var building: BuildingEntity = result["building"] as BuildingEntity
	var elapsed: float = 0.0
	var guard: int = 0
	while building != null and is_instance_valid(building) and not building.is_constructed() and guard < 600:
		world.advance(0.1)
		elapsed += 0.1
		guard += 1
	assert_true(building != null and is_instance_valid(building) and building.is_constructed(), "building completed")
	return elapsed


func test_builder_completes_buildings_faster_than_generic() -> void:
	var generic_time: float = await _measure_single_worker_build(&"")
	var builder_time: float = await _measure_single_worker_build(&"worker.builder")
	var farmer_time: float = await _measure_single_worker_build(&"worker.farmer")
	# Barracks build time is 20s at build_power 1.0 (+ a short walk to the site).
	assert_true(generic_time >= 20.0 and generic_time <= 23.0, "generic Barracks ~20s (got %.2f)" % generic_time)
	assert_true(builder_time < generic_time, "Builder finishes faster (%.2f vs %.2f)" % [builder_time, generic_time])
	assert_true(builder_time <= generic_time * 0.68, "Builder ~1.8x build speed (generic %.2f vs builder %.2f)" % [generic_time, builder_time])
	assert_true(farmer_time > generic_time * 1.25, "Farmer builds 25%% slower with the build drawback (generic %.2f vs farmer %.2f)" % [generic_time, farmer_time])


func test_specialization_persists_orders_and_updates_gear() -> void:
	var world: SkirmishWorld = await _create_world()
	var workers: Array[SkirmishUnitEntity] = _workers(world)
	var farmer: SkirmishUnitEntity = workers[0]
	var miner: SkirmishUnitEntity = workers[1]
	var visual_root: Node3D = farmer.get_visual_root()
	assert_not_null(visual_root)
	assert_null(visual_root.get_node_or_null("SpecializationGear"), "generic worker has no gear")
	assert_eq(world.request_specialize_worker(PLAYER, farmer.entity_id, &"worker.farmer"), {"ok": true, "reason": &"ok"})
	assert_eq(world.request_specialize_worker(PLAYER, miner.entity_id, &"worker.miner"), {"ok": true, "reason": &"ok"})
	var farmer_gear: Node3D = visual_root.get_node_or_null("SpecializationGear") as Node3D
	assert_not_null(farmer_gear, "Farmer gear added under VisualRoot")
	if farmer_gear != null:
		assert_eq(farmer_gear.get_parent(), visual_root)
		assert_not_null(farmer_gear.get_node_or_null("StrawHatBrim"))
		assert_not_null(farmer_gear.get_node_or_null("StrawHatCrown"))
	var miner_gear: Node3D = miner.get_visual_root().get_node_or_null("SpecializationGear") as Node3D
	assert_not_null(miner_gear, "Miner gear added under VisualRoot")
	if miner_gear != null:
		assert_not_null(miner_gear.get_node_or_null("MinerHelmet"))
		assert_not_null(miner_gear.get_node_or_null("MinerLamp"))
	var world_builder: SkirmishWorld = await _create_world()
	var builder: SkirmishUnitEntity = _workers(world_builder)[0]
	assert_eq(world_builder.request_specialize_worker(PLAYER, builder.entity_id, &"worker.builder"), {"ok": true, "reason": &"ok"})
	var builder_gear: Node3D = builder.get_visual_root().get_node_or_null("SpecializationGear") as Node3D
	assert_not_null(builder_gear, "Builder gear added under VisualRoot")
	if builder_gear != null:
		assert_not_null(builder_gear.get_node_or_null("MalletHead"))
		assert_not_null(builder_gear.get_node_or_null("MalletHandle"))
		assert_not_null(builder_gear.get_node_or_null("Plank"))
	if farmer_gear != null and miner_gear != null and builder_gear != null:
		assert_true(farmer_gear.get_child_count() > 0 and miner_gear.get_child_count() > 0 and builder_gear.get_child_count() > 0)
		assert_true(str(_child_names(farmer_gear)) != str(_child_names(miner_gear)), "Farmer/Miner gear differ")
		assert_true(str(_child_names(farmer_gear)) != str(_child_names(builder_gear)), "Farmer/Builder gear differ")
		assert_true(str(_child_names(miner_gear)) != str(_child_names(builder_gear)), "Miner/Builder gear differ")
	# Specialization persists through gather, build, move and stop orders.
	var wood_node: ResourceNodeEntity = null
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.resource_kind == &"wood":
			wood_node = node
			break
	assert_true(world.request_gather(PLAYER, _ids([farmer.entity_id]), wood_node.entity_id))
	assert_eq(farmer.get_worker_task(), &"gather")
	assert_eq(farmer.get_specialization(), &"worker.farmer")
	world.advance(1.0)
	assert_eq(farmer.get_specialization(), &"worker.farmer")
	assert_eq(farmer.get_display_name(), "Farmer")
	assert_almost_eq(farmer.get_effective_gather_rate(&"wood"), 1.28, 0.0001)
	var inventory: ResourceInventory = world.get_economy()[PLAYER] as ResourceInventory
	inventory.add(&"wood", 200)
	inventory.add(&"stone", 100)
	var camp: BuildingEntity = _town_center(world, PLAYER)
	PrerequisiteFixture.ensure_prerequisites(world, PLAYER, &"building.archery_range", camp.global_position)
	var position: Vector3 = _find_open_position(world, PLAYER, &"building.archery_range", camp.global_position)
	var build_ids: Array[int] = [farmer.entity_id]
	var placed: Dictionary = world.request_build(PLAYER, build_ids, &"building.archery_range", position)
	assert_true(bool(placed["ok"]), "specialized worker can start construction: %s" % String(placed["reason"]))
	var site: BuildingEntity = placed["building"] as BuildingEntity
	assert_eq(farmer.get_worker_task(), &"build")
	assert_eq(farmer.get_specialization(), &"worker.farmer")
	var build_elapsed: float = 0.0
	while site.get_construction_progress() <= 0.0 and build_elapsed < 20.0:
		world.advance(0.1)
		build_elapsed += 0.1
	assert_true(site.get_construction_progress() > 0.0, "Farmer keeps building after specialization")
	assert_eq(farmer.get_specialization(), &"worker.farmer")
	assert_true(world.request_move(PLAYER, _ids([farmer.entity_id]), camp.global_position + Vector3(3.0, 0.0, 0.0)))
	assert_eq(farmer.get_worker_task(), &"move")
	assert_eq(farmer.get_specialization(), &"worker.farmer")
	assert_true(world.request_stop(PLAYER, _ids([farmer.entity_id])))
	assert_eq(farmer.get_specialization(), &"worker.farmer")
	assert_eq(farmer.get_specialization_definition(), world.get_worker_specialization_definition(&"worker.farmer"))


func _child_names(node: Node) -> Array[String]:
	var names: Array[String] = []
	for child: Node in node.get_children():
		names.append(String(child.name))
	names.sort()
	return names


func test_specialized_worker_drill_and_direct_new_unit_training() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var barracks: BuildingEntity = _complete_building(world, PLAYER, &"building.barracks", camp.global_position)
	assert_not_null(barracks)
	# Man-at-Arms is unlocked in the Castle Age (unit health x1.10, pop cap +10).
	_force_advance_age(world, PLAYER, 3)
	# Man-at-Arms requires the Elite Barracks (Tier III, Castle-unlocked).
	_upgrade_building_to_tier(world, PLAYER, barracks, 3)
	var worker: SkirmishUnitEntity = _workers(world)[0]
	assert_eq(world.request_specialize_worker(PLAYER, worker.entity_id, &"worker.farmer"), {"ok": true, "reason": &"ok"})
	assert_eq(worker.get_display_name(), "Farmer")
	var wood_node: ResourceNodeEntity = null
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.resource_kind == &"wood":
			wood_node = node
			break
	worker.global_position = wood_node.global_position + Vector3(2.0, 0.0, 0.0)
	assert_true(world.request_gather(PLAYER, _ids([worker.entity_id]), wood_node.entity_id))
	var gather_elapsed: float = 0.0
	while worker.get_carried_amount() < 2 and gather_elapsed < 8.0:
		world.advance(0.1)
		gather_elapsed += 0.1
	var carried: int = worker.get_carried_amount()
	assert_true(carried >= 2, "Farmer should carry wood before drill (got %d)" % carried)
	assert_eq(worker.get_carried_kind(), &"wood")
	worker.set_selected(true)
	var removed_ids: Array[int] = []
	world.entity_removed.connect(func(entity_id: int) -> void:
		removed_ids.append(entity_id))
	var trained: Array[SkirmishUnitEntity] = []
	world.unit_trained.connect(func(unit: SkirmishUnitEntity) -> void:
		trained.append(unit))
	var feedbacks: Array = []
	world.feedback.connect(func(player_id: int, message: String, is_error: bool) -> void:
		if player_id == PLAYER:
			feedbacks.append(message))
	var worker_id: int = worker.entity_id
	# Building Barracks (80 wood) leaves 120/100/50; Farmer fee (5/5/15) leaves 115/95/35.
	assert_eq(world.get_player_resources(PLAYER), {"wood": 115, "stone": 95, "gold": 35, "food": 100})
	var man_at_arms_drill_cost: Dictionary = world.get_drill_cost(&"unit.man_at_arms")
	assert_eq(world.request_drill_worker(PLAYER, worker_id, barracks.entity_id, &"unit.man_at_arms"), {"ok": true, "reason": &"ok"})
	# Drill cost is 60% of the Man-at-Arms definition cost; carried wood returned.
	assert_eq(world.get_player_resources(PLAYER), {
		"wood": 115 - int(man_at_arms_drill_cost.get("wood", 0)) + carried,
		"stone": 95 - int(man_at_arms_drill_cost.get("stone", 0)),
		"gold": 35 - int(man_at_arms_drill_cost.get("gold", 0)),
		"food": 100 - int(man_at_arms_drill_cost.get("food", 0)),
	})
	assert_null(world.get_entity_by_id(worker_id))
	assert_true(removed_ids.has(worker_id))
	assert_eq(world.get_population(PLAYER), {"used": 2, "cap": 30})
	assert_false(worker.is_selected())
	assert_eq(world.get_production_queue_entries(barracks.entity_id), [{"unit_id": &"unit.man_at_arms", "is_drill": true}])
	assert_eq(feedbacks[feedbacks.size() - 1], "Farmer entered Elite Barracks for drill: Man-at-Arms.")
	var man_at_arms_drill_time: float = float(world.get_drill_time(&"unit.man_at_arms"))
	world.advance(man_at_arms_drill_time - 0.1)
	assert_true(trained.is_empty(), "drill takes get_drill_time")
	world.advance(0.2)
	assert_eq(trained.size(), 1)
	var man_at_arms: SkirmishUnitEntity = trained[0]
	assert_eq(man_at_arms.definition.unit_id, &"unit.man_at_arms")
	assert_eq(man_at_arms.get_display_name(), "Man-at-Arms")
	assert_almost_eq(man_at_arms.get_max_health(), 165.0)
	assert_eq(man_at_arms.get_specialization(), &"")
	assert_false(man_at_arms.is_worker())
	assert_eq(world.get_population(PLAYER), {"used": 4, "cap": 30})
	assert_eq(feedbacks[feedbacks.size() - 1], "Drill complete: Man-at-Arms.")
	# Direct training at the Barracks stays first-class for the new roster units.
	trained.clear()
	var inventory: ResourceInventory = world.get_economy()[PLAYER] as ResourceInventory
	inventory.add(&"wood", 300)
	inventory.add(&"gold", 200)
	var res_before: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.request_train(PLAYER, barracks.entity_id, &"unit.man_at_arms"), {"ok": true, "reason": &"ok"})
	var man_at_arms_cost: Dictionary = world.get_unit_cost(PLAYER, &"unit.man_at_arms")
	var expected_after_train: Dictionary = {
		"wood": int(res_before["wood"]) - int(man_at_arms_cost.get("wood", 0)),
		"stone": int(res_before["stone"]) - int(man_at_arms_cost.get("stone", 0)),
		"gold": int(res_before["gold"]) - int(man_at_arms_cost.get("gold", 0)),
		"food": int(res_before["food"]) - int(man_at_arms_cost.get("food", 0)),
	}
	assert_eq(world.get_player_resources(PLAYER), expected_after_train)
	assert_eq(world.get_production_queue_entries(barracks.entity_id), [{"unit_id": &"unit.man_at_arms", "is_drill": false}])
	var man_at_arms_train_time: float = float(world.get_unit_definition(&"unit.man_at_arms").train_time_seconds)
	world.advance(man_at_arms_train_time - 0.1)
	assert_true(trained.is_empty(), "direct Man-at-Arms training takes its full train time")
	world.advance(0.2)
	assert_eq(trained.size(), 1)
	assert_eq(trained[0].definition.unit_id, &"unit.man_at_arms")
	assert_almost_eq(trained[0].get_max_health(), 165.0)
	assert_eq(feedbacks[feedbacks.size() - 1], "Man-at-Arms trained.")


func test_ai_specialization_sequence_is_deterministic() -> void:
	var world: SkirmishWorld = await _create_world(true)
	var order: Array[StringName] = []
	world.worker_specialized.connect(func(worker: SkirmishUnitEntity, spec_id: StringName) -> void:
		if worker.owner_player_id == ENEMY:
			order.append(spec_id))
	_simulate(world, 12.0)
	assert_false(world.is_match_over())
	var workers: Array[SkirmishUnitEntity] = _workers(world, ENEMY)
	assert_true(workers.size() >= 3, "AI has at least three Workers by 12s (got %d)" % workers.size())
	if workers.size() >= 3:
		assert_eq(workers[0].get_specialization(), &"worker.miner")
		assert_eq(workers[0].get_display_name(), "Miner")
		assert_eq(workers[1].get_specialization(), &"worker.farmer")
		assert_eq(workers[1].get_display_name(), "Farmer")
		assert_eq(workers[2].get_specialization(), &"worker.builder")
		assert_eq(workers[2].get_display_name(), "Builder")
		assert_eq(workers[2].get_worker_task(), &"build", "Builder takes over the unfinished site")
		# Opening spends: Resource Camp (80 wood) + two queued Workers (50 wood
		# each) + specialization fees (Miner 5w/15s/10g, Farmer 5w/5s/15g,
		# Builder 10w/10s/10g) = 200 wood, 30 stone, 35 gold. First wood deposit
		# lands later than 12s, so at 12s wood is exactly 0 and the Farmer is
		# still on the first trip from the nearest food node (starting food 100).
		assert_eq(world.get_player_resources(ENEMY), {"wood": 0, "stone": 70, "gold": 15, "food": 100})
	# Workers beyond the first three alternate Farmer/Miner; every AI Worker
	# stays specialized and production continues. The 4th Worker's Farmer fee
	# (5 wood / 5 stone / 15 gold) waits for the first wood deposit; the Builder
	# is the early wood gatherer while two Farmers bank food, so allow up to
	# 60 s total (current 4x map travel) before checking the bank and rotation.
	var extra_wait: float = 0.0
	while extra_wait < 48.0 and int(world.get_player_resources(ENEMY)["wood"]) <= 0 and not world.is_match_over():
		_simulate(world, 1.0)
		extra_wait += 1.0
	_simulate(world, 3.0)
	assert_greater(float(int(world.get_player_resources(ENEMY)["wood"])), 0.0, "first log pile deposit banked wood within the extended 60s window")
	var extra: Array[SkirmishUnitEntity] = _workers(world, ENEMY)
	assert_true(extra.size() >= 2, "AI keeps producing Workers")
	for worker: SkirmishUnitEntity in extra:
		assert_false(worker.get_specialization().is_empty(), "new AI Workers are specialized on the next decision")
	assert_true(order.size() >= 3, "AI specialized at least its first three Workers")
	var expected_prefix: Array[StringName] = [
		&"worker.miner", &"worker.farmer", &"worker.builder", &"worker.farmer", &"worker.miner",
	]
	for index: int in range(mini(order.size(), expected_prefix.size())):
		assert_eq(order[index], expected_prefix[index], "specialization #%d" % (index + 1))
	assert_true(extra.size() >= 1, "AI still has Workers after drilling")
	assert_greater(world.get_buildings(ENEMY).size(), 1, "AI construction continues")


# --- Fortifications: upgrades, towers, walls --------------------------------

func test_upgrade_validation_rejection_matrix() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world, PLAYER)
	var enemy_camp: BuildingEntity = _town_center(world, ENEMY)
	# Guard Tower and Wooden Wall are unlocked in the Feudal Age.
	_force_advance_age(world, PLAYER, 2)
	var tower: BuildingEntity = _complete_building(world, PLAYER, &"building.watchtower", camp.global_position)
	assert_not_null(tower)
	assert_eq(world.get_upgrade_target_definition(tower.entity_id).building_id, &"building.guard_tower")
	var guard_def: BuildingDefinition = world.get_building_definition(&"building.guard_tower")
	var guard_cost: Dictionary = world.get_upgrade_cost(tower.entity_id)
	assert_eq(guard_cost, guard_def.get_cost())
	assert_almost_eq(world.get_upgrade_time(tower.entity_id), guard_def.build_time_seconds)
	assert_null(world.get_upgrade_target_definition(camp.entity_id))
	assert_eq(world.get_upgrade_cost(camp.entity_id), {"wood": 0, "stone": 0, "gold": 0})
	assert_almost_eq(world.get_upgrade_time(camp.entity_id), 0.0)
	assert_eq(world.can_upgrade_building(PLAYER, camp.entity_id), {"ok": false, "reason": &"no_upgrade"})
	assert_eq(world.request_upgrade_building(PLAYER, camp.entity_id), {"ok": false, "reason": &"no_upgrade"})
	assert_eq(world.can_upgrade_building(PLAYER, enemy_camp.entity_id), {"ok": false, "reason": &"not_owner"})
	assert_eq(world.can_upgrade_building(ENEMY, tower.entity_id), {"ok": false, "reason": &"not_owner"})
	assert_eq(world.can_upgrade_building(PLAYER, 987654), {"ok": false, "reason": &"not_owner"})
	# Watchtower leaves no stone; the Guard upgrade needs target-definition stone.
	var poor: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.can_upgrade_building(PLAYER, tower.entity_id), {"ok": false, "reason": &"not_enough_resources", "target_id": &"building.guard_tower"})
	assert_eq(world.request_upgrade_building(PLAYER, tower.entity_id), {"ok": false, "reason": &"not_enough_resources"})
	assert_eq(world.get_player_resources(PLAYER), poor, "rejected upgrade spends nothing")
	assert_false(tower.is_upgrading())
	# Unconstructed structures reject before resource checks.
	var site_pos: Vector3 = _find_open_position(world, PLAYER, &"building.wooden_wall", camp.global_position)
	var site_result: Dictionary = world.request_build(PLAYER, _ids([_workers(world)[0].entity_id]), &"building.wooden_wall", site_pos)
	assert_true(bool(site_result["ok"]))
	var site: BuildingEntity = site_result["building"] as BuildingEntity
	assert_eq(world.can_upgrade_building(PLAYER, site.entity_id), {"ok": false, "reason": &"not_constructed"})
	# Fund Guard upgrade, verify single deduction and already-upgrading lockout.
	var inventory: ResourceInventory = world.get_economy()[PLAYER] as ResourceInventory
	inventory.add(&"stone", 100)
	var funded: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.request_upgrade_building(PLAYER, tower.entity_id), {"ok": true, "reason": &"ok"})
	assert_true(tower.is_upgrading())
	assert_eq(tower.get_upgrade_target_definition(), guard_def)
	assert_eq(tower.get_upgrade_target_id(), &"building.guard_tower")
	assert_almost_eq(tower.get_upgrade_progress(), 0.0)
	assert_eq(world.get_player_resources(PLAYER), {
		"wood": int(funded["wood"]) - int(guard_cost.get("wood", 0)),
		"stone": int(funded["stone"]) - int(guard_cost.get("stone", 0)),
		"gold": int(funded["gold"]) - int(guard_cost.get("gold", 0)),
		"food": int(funded["food"]) - int(guard_cost.get("food", 0)),
	}, "upgrade cost deducted once on start")
	var after_start: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.can_upgrade_building(PLAYER, tower.entity_id), {"ok": false, "reason": &"already_upgrading"})
	assert_eq(world.request_upgrade_building(PLAYER, tower.entity_id), {"ok": false, "reason": &"already_upgrading"})
	assert_eq(world.get_player_resources(PLAYER), after_start, "second request spends nothing")
	# Match over rejects before ownership/state checks.
	var world2: SkirmishWorld = await _create_world()
	var camp2: BuildingEntity = _town_center(world2, PLAYER)
	var tower2: BuildingEntity = _complete_building(world2, PLAYER, &"building.watchtower", camp2.global_position)
	var inv2: ResourceInventory = world2.get_economy()[PLAYER] as ResourceInventory
	inv2.add(&"stone", 100)
	var enemy_militia: SkirmishUnitEntity = _floor_units(world2, ENEMY)[0]
	camp2.get_state().apply_damage(camp2.get_max_health() - 5.0)
	enemy_militia.global_position = camp2.global_position + Vector3(-4.0, 0.0, 0.0)
	assert_true(world2.request_attack(ENEMY, _ids([enemy_militia.entity_id]), camp2.entity_id))
	var guard: int = 0
	while not world2.is_match_over() and guard < 100:
		world2.advance(0.1)
		guard += 1
	assert_true(world2.is_match_over())
	var ended_res: Dictionary = world2.get_player_resources(PLAYER)
	assert_eq(world2.can_upgrade_building(PLAYER, tower2.entity_id), {"ok": false, "reason": &"match_over"})
	assert_eq(world2.request_upgrade_building(PLAYER, tower2.entity_id), {"ok": false, "reason": &"match_over"})
	assert_eq(world2.get_player_resources(PLAYER), ended_res)
	assert_false(tower2.is_upgrading())


func test_tower_upgrade_chain_costs_timing_signals_population_and_stats() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world, PLAYER)
	# Guard/Ballista Tower tiers need Feudal/Castle (Castle building health x1.10).
	_force_advance_age(world, PLAYER, 3)
	var tower: BuildingEntity = _complete_building(world, PLAYER, &"building.watchtower", camp.global_position)
	assert_not_null(tower)
	var inventory: ResourceInventory = world.get_economy()[PLAYER] as ResourceInventory
	inventory.add(&"wood", 500)
	inventory.add(&"stone", 500)
	inventory.add(&"gold", 500)
	var pop_before: Dictionary = world.get_population(PLAYER)
	var pop_events: Array[int] = [0]
	world.population_changed.connect(func(player_id: int, _used: int, _cap: int) -> void:
		if player_id == PLAYER:
			pop_events[0] += 1)
	var upgrades: Array = []
	world.building_upgraded.connect(func(building: BuildingEntity, previous_id: StringName, new_id: StringName) -> void:
		upgrades.append([building, previous_id, new_id]))
	var feedbacks: Array[String] = []
	world.feedback.connect(func(player_id: int, message: String, _is_error: bool) -> void:
		if player_id == PLAYER:
			feedbacks.append(message))
	tower.set_selected(true)
	var enemy_militia: SkirmishUnitEntity = _floor_units(world, ENEMY)[0]
	enemy_militia.global_position = Vector3(tower.global_position.x + 5.0, enemy_militia.global_position.y, tower.global_position.z)
	assert_almost_eq(enemy_militia.get_health(), 60.0)
	# --- Watchtower -> Guard Tower (target definition cost + build time) ---
	var guard_upgrade_cost: Dictionary = world.get_upgrade_cost(tower.entity_id)
	var guard_upgrade_time: float = world.get_upgrade_time(tower.entity_id)
	assert_eq(guard_upgrade_cost, world.get_building_definition(&"building.guard_tower").get_cost())
	var start_res: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.request_upgrade_building(PLAYER, tower.entity_id), {"ok": true, "reason": &"ok"})
	assert_true(tower.is_upgrading())
	assert_true(feedbacks.has("Upgrading Watchtower to Guard Tower."), "start feedback: %s" % str(feedbacks))
	assert_eq(world.get_player_resources(PLAYER), {
		"wood": int(start_res["wood"]) - int(guard_upgrade_cost.get("wood", 0)),
		"stone": int(start_res["stone"]) - int(guard_upgrade_cost.get("stone", 0)),
		"gold": int(start_res["gold"]) - int(guard_upgrade_cost.get("gold", 0)),
		"food": int(start_res["food"]) - int(guard_upgrade_cost.get("food", 0)),
	})
	world.advance(guard_upgrade_time * 0.5)
	assert_almost_eq(tower.get_upgrade_progress(), 0.5, 0.001)
	assert_true(tower.is_upgrading())
	assert_almost_eq(enemy_militia.get_health(), 60.0, 0.01, "tower does not fire while upgrading")
	assert_true(upgrades.is_empty())
	world.advance(guard_upgrade_time * 0.5 - 0.1)
	assert_true(tower.is_upgrading(), "not complete before upgrade time")
	assert_almost_eq(enemy_militia.get_health(), 60.0, 0.01)
	world.advance(0.2)
	assert_false(tower.is_upgrading())
	assert_eq(upgrades.size(), 1)
	assert_eq(upgrades[0], [tower, &"building.watchtower", &"building.guard_tower"] as Array)
	assert_eq(tower.get_definition().building_id, &"building.guard_tower")
	assert_eq(tower.get_display_name(), "Guard Tower")
	assert_almost_eq(tower.get_max_health(), 682.0)
	assert_almost_eq(tower.get_health(), 682.0)
	assert_true(tower.is_constructed() and tower.is_alive() and tower.is_selected())
	assert_true(feedbacks.has("Guard Tower completed."), "complete feedback: %s" % str(feedbacks))
	assert_eq(world.get_population(PLAYER), pop_before, "tower population bonus stays +2")
	assert_greater(float(pop_events[0]), 0.0, "population signal pushed on upgrade completion")
	assert_eq(world.get_upgrade_target_definition(tower.entity_id).building_id, &"building.ballista_tower")
	var ballista_upgrade_cost: Dictionary = world.get_upgrade_cost(tower.entity_id)
	var ballista_upgrade_time: float = world.get_upgrade_time(tower.entity_id)
	var ballista_def: BuildingDefinition = world.get_building_definition(&"building.ballista_tower")
	assert_eq(ballista_upgrade_cost, ballista_def.get_cost())
	assert_almost_eq(ballista_upgrade_time, ballista_def.build_time_seconds)
	assert_almost_eq(enemy_militia.get_health(), 38.0, 0.01, "Guard Tower fires 22 damage")
	# Guard range 9.0 cannot reach a unit 9.5 away.
	enemy_militia.global_position = Vector3(tower.global_position.x + 9.5, enemy_militia.global_position.y, tower.global_position.z)
	world.advance(1.2)
	assert_almost_eq(enemy_militia.get_health(), 38.0, 0.01, "Guard Tower range 9.0 respected")
	# --- Guard Tower -> Ballista Tower (target definition cost + build time) ---
	start_res = world.get_player_resources(PLAYER)
	assert_eq(world.request_upgrade_building(PLAYER, tower.entity_id), {"ok": true, "reason": &"ok"})
	assert_true(feedbacks.has("Upgrading Guard Tower to Ballista Tower."))
	assert_eq(world.get_player_resources(PLAYER), {
		"wood": int(start_res["wood"]) - int(ballista_upgrade_cost.get("wood", 0)),
		"stone": int(start_res["stone"]) - int(ballista_upgrade_cost.get("stone", 0)),
		"gold": int(start_res["gold"]) - int(ballista_upgrade_cost.get("gold", 0)),
		"food": int(start_res["food"]) - int(ballista_upgrade_cost.get("food", 0)),
	})
	world.advance(ballista_upgrade_time * 0.25)
	assert_true(tower.is_upgrading())
	assert_almost_eq(tower.get_upgrade_progress(), 0.25, 0.001)
	assert_almost_eq(enemy_militia.get_health(), 38.0, 0.01)
	world.advance(ballista_upgrade_time * 0.75 + 0.1)
	assert_false(tower.is_upgrading())
	assert_eq(upgrades.size(), 2, "building_upgraded emitted once per tier")
	assert_eq(upgrades[1], [tower, &"building.guard_tower", &"building.ballista_tower"] as Array)
	assert_eq(tower.get_definition().building_id, &"building.ballista_tower")
	assert_eq(tower.get_display_name(), "Ballista Tower")
	assert_almost_eq(tower.get_max_health(), 902.0)
	assert_almost_eq(tower.get_health(), 902.0)
	assert_true(tower.is_selected())
	assert_true(feedbacks.has("Ballista Tower completed."))
	assert_eq(world.get_population(PLAYER), pop_before)
	# Fourth tier (Grand Bastion) is unlocked in the Imperial Age; still Castle here.
	assert_eq(world.get_upgrade_target_definition(tower.entity_id).building_id, &"building.grand_bastion")
	var bastion_def: BuildingDefinition = world.get_building_definition(&"building.grand_bastion")
	assert_eq(world.get_upgrade_cost(tower.entity_id), bastion_def.get_cost())
	assert_almost_eq(world.get_upgrade_time(tower.entity_id), bastion_def.build_time_seconds)
	assert_eq(world.can_upgrade_building(PLAYER, tower.entity_id), {"ok": false, "reason": &"age_locked", "target_id": &"building.grand_bastion"})
	assert_almost_eq(enemy_militia.get_health(), 2.0, 0.01, "Ballista Tower fires 36 at 9.5 range")
	world.advance(0.5)
	assert_almost_eq(enemy_militia.get_health(), 2.0, 0.01, "Ballista 0.9s interval respected")
	world.advance(0.5)
	assert_false(enemy_militia.is_alive(), "second Ballista bolt (0.9s interval) kills")
	assert_eq(upgrades.size(), 2)
	assert_eq(world.get_buildings(PLAYER).size(), 2, "upgrade keeps the same building entity")


func test_wall_upgrade_chain_and_upgrade_only_rejected() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world, PLAYER)
	# Wooden/Stone/Reinforced/Great Walls are direct-build; gates and tower tiers
	# are upgrade-only conversions.
	_force_advance_age(world, PLAYER, 3)
	var feedbacks: Array[String] = []
	world.feedback.connect(func(player_id: int, message: String, _is_error: bool) -> void:
		if player_id == PLAYER:
			feedbacks.append(message))
	var buildable: Array[StringName] = world.get_buildable_building_ids()
	assert_eq(buildable, SkirmishContentRegistry.get_buildable_building_ids())
	assert_true(buildable.size() >= 21, "at least 21 buildable buildings, got %d" % buildable.size())
	for wall_id: StringName in [
		&"building.wooden_wall", &"building.stone_wall", &"building.reinforced_wall", &"building.great_wall",
	]:
		assert_true(buildable.has(wall_id), "%s is directly buildable" % String(wall_id))
	for upgrade_only: StringName in [
		&"building.guard_tower", &"building.ballista_tower", &"building.grand_bastion",
		&"building.wooden_gate", &"building.stone_gate", &"building.reinforced_gate", &"building.great_gate",
	]:
		assert_false(buildable.has(upgrade_only), "%s must not be offered for direct build" % String(upgrade_only))
		assert_true(
			PrerequisiteFixture.placement_matches(
				world.can_place_building(PLAYER, upgrade_only, camp.global_position + Vector3(6.0, 0.0, 0.0), false),
				false,
				&"not_buildable"
			)
		)
		var before: Dictionary = world.get_player_resources(PLAYER)
		var entity_count: int = world.get_selectables().size()
		feedbacks.clear()
		var rejected: Dictionary = world.request_build(
			PLAYER,
			_ids([_workers(world)[0].entity_id]),
			upgrade_only,
			camp.global_position + Vector3(6.0, 0.0, 0.0)
		)
		assert_false(bool(rejected["ok"]))
		assert_eq(rejected["reason"], &"not_buildable")
		assert_null(rejected["building"])
		assert_eq(world.get_player_resources(PLAYER), before, "rejected upgrade-only build spends nothing")
		assert_eq(world.get_selectables().size(), entity_count)
		assert_true(feedbacks.size() == 1 and feedbacks[0].contains("upgrade-only"), "feedback explains upgrade-only: %s" % str(feedbacks))
	# Build Wooden Wall directly; its primary conversion is the terminal Wooden Gate.
	var wall_cost: Dictionary = world.get_building_definition(&"building.wooden_wall").get_cost()
	var wall: BuildingEntity = _complete_building(world, PLAYER, &"building.wooden_wall", camp.global_position)
	assert_not_null(wall)
	assert_true(wall.is_constructed())
	assert_eq(wall.get_definition().building_id, &"building.wooden_wall")
	assert_true(wall.get_definition().buildable)
	assert_true(wall.get_definition().blocks_movement)
	assert_eq(world.get_player_resources(PLAYER), {
		"wood": 200 - int(wall_cost.get("wood", 0)),
		"stone": 100 - int(wall_cost.get("stone", 0)),
		"gold": 50 - int(wall_cost.get("gold", 0)),
		"food": 100 - int(wall_cost.get("food", 0)),
	})
	var pop_before: Dictionary = world.get_population(PLAYER)
	var upgrades: Array = []
	world.building_upgraded.connect(func(building: BuildingEntity, previous_id: StringName, new_id: StringName) -> void:
		upgrades.append([building, previous_id, new_id]))
	feedbacks.clear()
	assert_eq(world.get_upgrade_target_definition(wall.entity_id).building_id, &"building.wooden_gate")
	var gate_def: BuildingDefinition = world.get_building_definition(&"building.wooden_gate")
	var gate_cost: Dictionary = world.get_upgrade_cost(wall.entity_id)
	var gate_time: float = world.get_upgrade_time(wall.entity_id)
	assert_eq(gate_cost, gate_def.get_cost())
	assert_almost_eq(gate_time, gate_def.build_time_seconds)
	var before_upgrade: Dictionary = world.get_player_resources(PLAYER)
	assert_eq(world.request_upgrade_building(PLAYER, wall.entity_id), {"ok": true, "reason": &"ok"})
	assert_true(feedbacks.has("Upgrading Wooden Wall to Wooden Gate."))
	assert_eq(world.get_player_resources(PLAYER), {
		"wood": int(before_upgrade["wood"]) - int(gate_cost.get("wood", 0)),
		"stone": int(before_upgrade["stone"]) - int(gate_cost.get("stone", 0)),
		"gold": int(before_upgrade["gold"]) - int(gate_cost.get("gold", 0)),
		"food": int(before_upgrade["food"]) - int(gate_cost.get("food", 0)),
	})
	world.advance(gate_time * 0.5)
	assert_true(wall.is_upgrading(), "gate conversion still in progress at half time")
	world.advance(gate_time * 0.5 + 0.1)
	assert_false(wall.is_upgrading())
	assert_eq(upgrades.size(), 1)
	assert_eq(upgrades[0], [wall, &"building.wooden_wall", &"building.wooden_gate"] as Array)
	assert_eq(wall.get_definition().building_id, &"building.wooden_gate")
	assert_eq(wall.get_display_name(), "Wooden Gate")
	assert_almost_eq(wall.get_max_health(), wall.get_definition().max_health * 1.1)
	assert_almost_eq(wall.get_health(), wall.get_max_health())
	assert_true(wall.get_definition().blocks_movement)
	assert_true(wall.get_definition().is_gate)
	assert_true(feedbacks.has("Wooden Gate completed."))
	assert_eq(world.get_population(PLAYER), pop_before)
	# Gates are terminal; the legacy primary getters report no upgrade.
	assert_null(world.get_upgrade_target_definition(wall.entity_id))
	assert_eq(world.get_upgrade_cost(wall.entity_id), {"wood": 0, "stone": 0, "gold": 0})
	assert_almost_eq(world.get_upgrade_time(wall.entity_id), 0.0)
	assert_eq(world.can_upgrade_building(PLAYER, wall.entity_id), {"ok": false, "reason": &"no_upgrade"})
	assert_eq(world.request_upgrade_building(PLAYER, wall.entity_id), {"ok": false, "reason": &"no_upgrade"})
	# Tiered production buildings now upgrade; non-tier buildings still carry no upgrade.
	for building_id: StringName in [&"building.campfire", &"building.blacksmith", &"building.house"]:
		var definition: BuildingDefinition = world.get_building_definition(building_id)
		assert_eq(definition.upgrades_to, &"")
		assert_true(definition.buildable)
		assert_false(definition.blocks_movement)
	assert_eq(world.get_building_definition(&"building.barracks").upgrades_to, &"building.barracks_veteran")

func test_destroyed_mid_upgrade_loses_upgrade_without_refund_or_signal() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world, PLAYER)
	_force_advance_age(world, PLAYER, 2)
	var tower: BuildingEntity = _complete_building(world, PLAYER, &"building.watchtower", camp.global_position)
	assert_not_null(tower)
	var inventory: ResourceInventory = world.get_economy()[PLAYER] as ResourceInventory
	inventory.add(&"stone", 200)
	inventory.add(&"wood", 200)
	var upgrades: Array = []
	var removed: Array[int] = []
	var feedbacks: Array[String] = []
	world.building_upgraded.connect(func(building: BuildingEntity, previous_id: StringName, new_id: StringName) -> void:
		upgrades.append([building, previous_id, new_id]))
	world.entity_removed.connect(func(entity_id: int) -> void:
		removed.append(entity_id))
	world.feedback.connect(func(player_id: int, message: String, _is_error: bool) -> void:
		if player_id == PLAYER:
			feedbacks.append(message))
	assert_eq(world.request_upgrade_building(PLAYER, tower.entity_id), {"ok": true, "reason": &"ok"})
	var spent_res: Dictionary = world.get_player_resources(PLAYER)
	assert_true(tower.is_upgrading())
	var destroyed_upgrade_time: float = world.get_upgrade_time(tower.entity_id)
	assert_greater(destroyed_upgrade_time, 0.0)
	world.advance(destroyed_upgrade_time * 0.5)
	assert_almost_eq(tower.get_upgrade_progress(), 0.5, 0.001)
	assert_true(removed.is_empty())
	tower.get_state().apply_damage(tower.get_health() + 1000.0)
	assert_false(tower.is_alive())
	assert_false(tower.is_upgrading(), "death cancels the active upgrade")
	assert_almost_eq(tower.get_upgrade_progress(), 0.0)
	assert_eq(tower.get_upgrade_target_id(), &"")
	assert_null(world.get_building_by_id(tower.entity_id), "destroyed building removed immediately")
	assert_true(removed.has(tower.entity_id))
	assert_eq(world.get_player_resources(PLAYER), spent_res, "destroyed mid-upgrade gives no refund")
	world.advance(30.0)
	assert_true(upgrades.is_empty(), "destroyed upgrade never completes or emits building_upgraded")
	assert_eq(removed.size(), 1, "building removed once")
	assert_eq(world.get_player_resources(PLAYER), spent_res)
	for message: String in feedbacks:
		assert_false(message == "Guard Tower completed.", "no completion feedback after destruction")
	assert_eq(world.get_buildings(PLAYER).size(), 1, "only the Town Center remains")
	assert_false(world.is_match_over(), "Town Center still stands")


func test_wall_blocks_movement_and_fades_when_destroyed() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world, PLAYER)
	_force_advance_age(world, PLAYER, 2)
	var wall: BuildingEntity = _complete_building(world, PLAYER, &"building.wooden_wall", camp.global_position)
	assert_not_null(wall)
	var wall_pos: Vector3 = wall.global_position
	assert_true(world.is_position_blocked_by_wall(wall_pos.x, wall_pos.z), "completed wall rectangle blocks bodies")
	assert_false(world.is_position_blocked_by_wall(wall_pos.x + 2.0, wall_pos.z), "clear space is not blocked")
	var militia: SkirmishUnitEntity = _floor_units(world, PLAYER)[0]
	militia.global_position = Vector3(wall_pos.x - 3.0, militia.global_position.y, wall_pos.z)
	var destination := Vector3(wall_pos.x + 3.0, militia.global_position.y, wall_pos.z)
	assert_true(world.request_move(PLAYER, _ids([militia.entity_id]), destination))
	var reached_around: bool = false
	for _i: int in range(60):
		world.advance(0.1)
		assert_false(
			world.is_position_blocked_by_wall(militia.global_position.x, militia.global_position.z, 0.0),
			"unit never overlaps the wall footprint"
		)
		if militia.get_task() == &"idle" and _planar(militia.global_position, destination) <= 0.3:
			reached_around = true
			break
	assert_true(reached_around, "reachability router detours around the standing wall segment")
	assert_greater(militia.global_position.x, wall_pos.x + 1.0, "unit reached the far side via detour")
	# Destroying the wall removes the obstacle; the same order now crosses cleanly.
	wall.get_state().apply_damage(wall.get_health() + 10.0)
	assert_null(world.get_building_by_id(wall.entity_id))
	assert_false(world.is_position_blocked_by_wall(wall_pos.x, wall_pos.z), "destroyed wall no longer blocks")
	militia.global_position = Vector3(wall_pos.x - 3.0, militia.global_position.y, wall_pos.z)
	assert_true(world.request_move(PLAYER, _ids([militia.entity_id]), destination))
	_simulate(world, 4.0)
	assert_less_equal(_planar(militia.global_position, destination), 0.2, "unit passes once wall is destroyed")
	assert_greater(militia.global_position.x, wall_pos.x + 1.0)


func test_unfinished_wall_site_does_not_block_movement() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world, PLAYER)
	_force_advance_age(world, PLAYER, 2)
	var site_pos: Vector3 = _find_open_position(world, PLAYER, &"building.wooden_wall", camp.global_position)
	var builder: SkirmishUnitEntity = _workers(world)[0]
	var result: Dictionary = world.request_build(PLAYER, _ids([builder.entity_id]), &"building.wooden_wall", site_pos)
	assert_true(bool(result["ok"]))
	var site: BuildingEntity = result["building"] as BuildingEntity
	assert_not_null(site)
	assert_false(site.is_constructed())
	# Park the builder far away so the site stays unfinished while the unit walks through.
	builder.global_position = Vector3(-21.0, builder.global_position.y, -18.0)
	var center: Vector3 = site.global_position
	assert_false(world.is_position_blocked_by_wall(center.x, center.z), "unfinished site does not block")
	var militia: SkirmishUnitEntity = _floor_units(world, PLAYER)[0]
	militia.global_position = Vector3(center.x - 3.0, militia.global_position.y, center.z)
	var destination := Vector3(center.x + 3.0, militia.global_position.y, center.z)
	assert_true(world.request_move(PLAYER, _ids([militia.entity_id]), destination))
	_simulate(world, 2.0)
	assert_false(site.is_constructed(), "site is still under construction")
	assert_greater(militia.global_position.x, center.x + 1.0, "unit crosses unfinished wall site freely")
	assert_greater(_planar(militia.global_position, destination), 0.0)
	assert_less_equal(_planar(militia.global_position, destination), 0.3)


func test_blocked_attacker_auto_switches_to_enemy_wall() -> void:
	var world: SkirmishWorld = await _create_world()
	_force_advance_age(world, ENEMY, 2)
	var enemy_camp: BuildingEntity = _town_center(world, ENEMY)
	var enemy_wall: BuildingEntity = _complete_building(world, ENEMY, &"building.wooden_wall", enemy_camp.global_position)
	assert_not_null(enemy_wall)
	assert_true(enemy_wall.is_constructed())
	var wall_pos: Vector3 = enemy_wall.global_position
	var camp_pos: Vector3 = enemy_camp.global_position
	var dir: Vector3 = (wall_pos - camp_pos)
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.001 else Vector3.RIGHT
	var attacker: SkirmishUnitEntity = _floor_units(world, PLAYER)[0]
	var start := wall_pos + dir * 3.0
	start.y = attacker.global_position.y
	attacker.global_position = start
	assert_true(world.request_attack(PLAYER, _ids([attacker.entity_id]), enemy_camp.entity_id))
	assert_eq(attacker.get_task_target_id(), enemy_camp.entity_id)
	var wall_hp_before: float = enemy_wall.get_health()
	var camp_hp_before: float = enemy_camp.get_health()
	var elapsed: float = 0.0
	var switched_at: float = -1.0
	for _i: int in range(25):
		world.advance(0.1)
		elapsed += 0.1
		if switched_at < 0.0 and attacker.get_task_target_id() == enemy_wall.entity_id:
			switched_at = elapsed
	assert_true(switched_at > 0.0, "blocked attacker eventually targets the enemy wall")
	assert_true(switched_at > 0.8, "switch waits for the blocked timer, took %.2fs" % switched_at)
	assert_less_equal(switched_at, 1.6, "switch occurs within about a second of being blocked, took %.2fs" % switched_at)
	assert_eq(attacker.get_task_target_id(), enemy_wall.entity_id)
	assert_almost_eq(enemy_camp.get_health(), camp_hp_before, 0.01, "target behind wall is untouched")
	assert_true(enemy_wall.get_health() < wall_hp_before - 0.01, "attacker damages the blocking wall")


func test_spawn_position_avoids_completed_walls() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world, PLAYER)
	_force_advance_age(world, PLAYER, 2)
	var inventory: ResourceInventory = world.get_economy()[PLAYER] as ResourceInventory
	inventory.add(&"wood", 1000)
	inventory.add(&"stone", 1000)
	inventory.add(&"gold", 500)
	# Authored-layout resources can sit next to the Town Center's first open ring,
	# so search for a barracks spot whose default (+X) spawn point can be
	# blocked by a non-overlapping wall.
	var barracks_definition: BuildingDefinition = world.get_building_definition(&"building.barracks")
	var wall_definition: BuildingDefinition = world.get_building_definition(&"building.wooden_wall")
	var wall_offset: float = (
		barracks_definition.get_footprint_radius() + wall_definition.get_footprint_radius() + 0.65
	)
	var barracks_pos := Vector3(INF, 0.0, 0.0)
	var wall_pos := Vector3(INF, 0.0, 0.0)
	for ring: int in range(1, 12):
		for slot: int in range(12):
			var angle: float = TAU * float(slot) / 12.0
			var candidate := Vector3(
				camp.global_position.x + cos(angle) * 1.5 * float(ring),
				0.0,
				camp.global_position.z + sin(angle) * 1.5 * float(ring)
			)
			var snapped_candidate: Vector3 = BuildGrid.snap_for_definition(barracks_definition, candidate)
			if not bool(world.can_place_building(PLAYER, &"building.barracks", snapped_candidate, false)["ok"]):
				continue
			var wall_guess := Vector3(snapped_candidate.x + wall_offset, 0.0, snapped_candidate.z)
			if not bool(world.can_place_building(PLAYER, &"building.wooden_wall", wall_guess, false)["ok"]):
				continue
			# Sheep wander up to 4 m from home; skip building spots near live
			# sheep so one cannot drift onto the wall site during construction.
			var near_sheep: bool = false
			for node: ResourceNodeEntity in world.get_resource_nodes():
				if not node.is_alive() or node.resource_kind != &"sheep":
					continue
				if (
					_planar(node.global_position, wall_guess) < 5.0
					or _planar(node.global_position, snapped_candidate) < 5.0
				):
					near_sheep = true
					break
			if near_sheep:
				continue
			barracks_pos = snapped_candidate
			wall_pos = wall_guess
			break
		if is_finite(barracks_pos.x):
			break
	assert_true(is_finite(barracks_pos.x), "found barracks spot with a blockable default spawn")
	var barracks: BuildingEntity = _build_at(world, PLAYER, &"building.barracks", barracks_pos)
	assert_not_null(barracks)
	assert_true(barracks.is_constructed())
	var default_spawn_x: float = barracks.global_position.x + barracks.get_footprint_radius() + 1.1
	var default_spawn := Vector3(default_spawn_x, 0.0, barracks.global_position.z)
	var wall: BuildingEntity = _build_at(world, PLAYER, &"building.wooden_wall", wall_pos)
	assert_not_null(wall)
	assert_true(wall.is_constructed())
	assert_true(
		world.is_position_blocked_by_wall(default_spawn.x, default_spawn.z),
		"default spawn side is blocked by the completed wall"
	)
	var trained: Array[SkirmishUnitEntity] = []
	world.unit_trained.connect(func(unit: SkirmishUnitEntity) -> void:
		if unit.owner_player_id == PLAYER:
			trained.append(unit))
	var result: Dictionary = world.request_train(PLAYER, barracks.entity_id, &"unit.militia")
	assert_true(bool(result["ok"]), "train request: %s" % str(result))
	var guard: int = 0
	while trained.is_empty() and guard < 300:
		world.advance(0.1)
		guard += 1
	assert_eq(trained.size(), 1, "trained militia spawned")
	var spawned: SkirmishUnitEntity = trained[0] if not trained.is_empty() else null
	if spawned == null:
		return
	assert_false(
		world.is_position_blocked_by_wall(spawned.global_position.x, spawned.global_position.z, 0.0),
		"spawned unit does not overlap a wall"
	)
	assert_false(
		world.is_position_blocked_by_wall(spawned.global_position.x, spawned.global_position.z),
		"spawned unit body is clear of walls"
	)
	assert_greater(_planar(spawned.global_position, default_spawn), 0.5, "blocked default spawn point was skipped")
	assert_true(world.get_bounds().has_point(Vector2(spawned.global_position.x, spawned.global_position.z)))


func test_ai_builds_and_upgrades_watchtowers_when_affordable() -> void:
	var world: SkirmishWorld = await _create_world(true)
	var inventory: ResourceInventory = world.get_economy()[ENEMY] as ResourceInventory
	inventory.add(&"wood", 20000)
	inventory.add(&"stone", 20000)
	inventory.add(&"gold", 20000)
	inventory.add(&"food", 20000)
	# Keep the idle player's Town Center standing so the simulation can run long enough.
	_town_center(world, PLAYER).get_state().upgrade_max_health(100000.0)
	var completed_towers: Array[StringName] = []
	var upgrades: Array = []
	var tower_ids: Array[StringName] = [
		&"building.watchtower", &"building.guard_tower", &"building.ballista_tower", &"building.grand_bastion",
	]
	world.building_completed.connect(func(building: BuildingEntity) -> void:
		if building.owner_player_id == ENEMY and building.definition != null:
			if tower_ids.has(building.definition.building_id):
				completed_towers.append(building.definition.building_id))
	world.building_upgraded.connect(func(building: BuildingEntity, previous_id: StringName, new_id: StringName) -> void:
		if building.owner_player_id == ENEMY and tower_ids.has(previous_id) and tower_ids.has(new_id):
			upgrades.append([previous_id, new_id]))
	var guard: int = 0
	while upgrades.is_empty() and guard < 2000 and not world.is_match_over():
		world.advance(0.1)
		guard += 1
	assert_true(completed_towers.has(&"building.watchtower"), "AI completed a Watchtower")
	assert_true(upgrades.size() >= 1, "AI upgraded its Watchtower, upgrades=%s" % str(upgrades))
	if not upgrades.is_empty():
		assert_eq(upgrades[0], [&"building.watchtower", &"building.guard_tower"] as Array)
	var tower_count: int = 0
	for building: BuildingEntity in world.get_buildings(ENEMY):
		if building.definition != null and building.definition.building_id in [&"building.watchtower", &"building.guard_tower", &"building.ballista_tower"]:
			tower_count += 1
	assert_true(tower_count >= 1 and tower_count <= 2, "AI tower count stays within 1..2, got %d" % tower_count)
	# AI never builds walls (avoids self-blocking).
	for building: BuildingEntity in world.get_buildings(ENEMY):
		if building.definition != null:
			assert_false(building.definition.blocks_movement, "AI must not build walls")
