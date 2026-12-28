extends "res://tests/framework/test_case.gd"
## Focused regression tests for the latest gameplay/map requests: worker-only
## drill targets, one chopper per tree, soldier/ship spacing, nearest-water
## ship moves, approach-then-embark, cargo unload, garrison release, ghost
## resources, bridge rules, shoreline colors, wall skipping, open-gate routes,
## passive HUD rate and ship animation.

const PLAYER: int = 1
const ENEMY: int = 2
const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"


func _create_world(def_override: MapDefinition = null) -> SkirmishWorld:
	var map_scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	if def_override != null:
		map.rebuild_for_definition(def_override)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "RulesWaveWorld"
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _ids(values: Array) -> Array[int]:
	var out: Array[int] = []
	for value: Variant in values:
		out.append(int(value))
	return out


func _workers(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker():
			result.append(unit)
	return result


func _town_center(world: SkirmishWorld, player_id: int = PLAYER) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _planar(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _simulate(world: SkirmishWorld, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		world.advance(minf(step, remaining))
		remaining -= step


func _find_shore_pair(world: SkirmishWorld) -> Array[Vector3]:
	var definition: MapDefinition = world.get_map_definition()
	var bounds: Rect2 = world.get_bounds()
	for step: int in range(64):
		var angle: float = TAU * float(step) / 64.0
		var edge: float = TerrainShape.water_edge_radius(definition, angle)
		for land_outset: float in [0.9, 1.2, 1.5, 1.8]:
			var lx: float = definition.water_center.x + cos(angle) * (edge + land_outset)
			var lz: float = definition.water_center.y + sin(angle) * (edge + land_outset)
			if not bounds.has_point(Vector2(lx, lz)) or world.is_water_position(lx, lz):
				continue
			if world.is_position_blocked_by_wall(lx, lz):
				continue
			var land_pos := Vector3(lx, 0.0, lz)
			for inset: float in [1.9, 1.5, 1.1, 0.7]:
				var sx: float = definition.water_center.x + cos(angle) * (edge - inset)
				var sz: float = definition.water_center.y + sin(angle) * (edge - inset)
				if not world.is_naval_water_position(sx, sz, 0.1):
					continue
				var ship_pos := Vector3(sx, 0.0, sz)
				if _planar(ship_pos, land_pos) <= 2.2:
					return [ship_pos, land_pos]
	return []


func test_worker_drill_targets_only_worker_types() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world)
	var worker: SkirmishUnitEntity = _workers(world)[0]
	var barracks: BuildingEntity = world._spawn_building(
		PLAYER, &"building.barracks", camp.global_position + Vector3(7.0, 0.0, 0.0), true
	)
	assert_not_null(barracks)
	if barracks == null:
		return
	assert_eq(world.can_drill_worker(PLAYER, worker.entity_id, barracks.entity_id, &"unit.swordsman"),
		{"ok": false, "reason": &"cannot_train"}, "soldier drill target rejected")
	assert_eq(world.request_drill_worker(PLAYER, worker.entity_id, barracks.entity_id, &"unit.militia"),
		{"ok": false, "reason": &"cannot_train"}, "worker cannot become a soldier")
	assert_not_null(world.get_unit_by_id(worker.entity_id), "rejected drill keeps the worker")
	assert_true(world.get_production_queue_entries(barracks.entity_id).is_empty(), "no drill queue entry")
	# Worker-type target (Town Center trains the generic Worker) is allowed by rule.
	var worker_target: Dictionary = world.can_drill_worker(
		PLAYER, worker.entity_id, camp.entity_id, &"unit.worker"
	)
	assert_true(bool(worker_target.get("ok", false)), "worker-type drill target is legal")


func test_one_worker_per_tree_and_retarget_skips_occupied_trees() -> void:
	var world: SkirmishWorld = await _create_world()
	var workers: Array[SkirmishUnitEntity] = _workers(world)
	var tree: ResourceNodeEntity = null
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.resource_kind == &"tree":
			tree = node
			break
	assert_not_null(tree)
	if tree == null or workers.size() < 2:
		return
	world.request_gather(PLAYER, _ids([workers[0].entity_id, workers[1].entity_id]), tree.entity_id)
	var chopping: int = 0
	for worker: SkirmishUnitEntity in workers:
		if worker.get_worker_task() == SkirmishUnitEntity.TASK_GATHER \
				and worker.get_task_target_id() == tree.entity_id:
			chopping += 1
	assert_eq(chopping, 1, "only one worker is assigned to the tree")
	var idle_worker: SkirmishUnitEntity = null
	for worker: SkirmishUnitEntity in workers:
		if worker.get_worker_task() != SkirmishUnitEntity.TASK_GATHER \
				or worker.get_task_target_id() != tree.entity_id:
			idle_worker = worker
			break
	assert_not_null(idle_worker, "one worker remains available")
	if idle_worker != null:
		assert_false(world.request_gather(PLAYER, _ids([idle_worker.entity_id]), tree.entity_id),
			"second worker rejected while tree occupied")
	assert_true(world.is_tree_work_occupied(tree.entity_id, 0), "tree occupancy reports true")


func test_soldiers_and_ships_separate_and_never_stack() -> void:
	var world: SkirmishWorld = await _create_world()
	var bounds: Rect2 = world.get_bounds()
	var arena := Vector3.ZERO
	for gx: int in range(1, 30):
		for gz: int in range(1, 30):
			var p := Vector3(bounds.position.x + float(gx) * 1.5, 0.0, bounds.position.y + float(gz) * 1.5)
			if not world.is_position_blocked_for_unit(p.x, p.z, 1.2, &"land"):
				arena = p
				break
		if arena != Vector3.ZERO:
			break
	var a: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.swordsman", arena)
	var b: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.swordsman", arena)
	assert_not_null(a)
	assert_not_null(b)
	_simulate(world, 1.0, 0.05)
	var min_land: float = UnitSpacingRules.minimum_distance(
		a.definition, false, b.definition, false
	)
	assert_greater(_planar(a.global_position, b.global_position), min_land - 0.05,
		"soldiers separate instead of overlapping")
	var shore: Array[Vector3] = _find_shore_pair(world)
	assert_eq(shore.size(), 2, "lake shore pair exists")
	if shore.size() < 2:
		return
	var center: Vector2 = world.get_map_definition().water_center
	var water := Vector3(center.x, 0.0, center.y)
	var s1: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.transport_ship", water)
	var s2: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.transport_ship", water)
	assert_not_null(s1)
	assert_not_null(s2)
	_simulate(world, 1.5, 0.05)
	var min_naval: float = UnitSpacingRules.minimum_distance(
		s1.definition, false, s2.definition, false
	)
	assert_greater(_planar(s1.global_position, s2.global_position), min_naval - 0.12,
		"ships separate instead of stacking")


func test_ship_click_on_land_resolves_to_nearest_water() -> void:
	var world: SkirmishWorld = await _create_world()
	var shore: Array[Vector3] = _find_shore_pair(world)
	assert_eq(shore.size(), 2, "shore pair")
	if shore.size() < 2:
		return
	var ship: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.transport_ship", shore[0])
	assert_not_null(ship)
	var camp: BuildingEntity = _town_center(world)
	assert_true(world.request_move(PLAYER, _ids([ship.entity_id]), camp.global_position),
		"ship move onto land accepted")
	var target: Vector3 = ship.get_move_target()
	assert_true(world.is_naval_water_position(target.x, target.z, SkirmishWorld.SHIP_WATER_MARGIN),
		"ship move target snapped to navigable water")
	var expected: Vector3 = world.find_nearest_naval_water_point(camp.global_position)
	assert_less_equal(_planar(target, expected), 3.5, "target is the nearest reachable water area")


func test_embark_approaches_then_boards_and_unloads() -> void:
	var world: SkirmishWorld = await _create_world()
	var shore: Array[Vector3] = _find_shore_pair(world)
	assert_eq(shore.size(), 2, "shore pair")
	if shore.size() < 2:
		return
	var definition: MapDefinition = world.get_map_definition()
	var outward: Vector3 = shore[1] - shore[0]
	outward.y = 0.0
	outward = outward.normalized()
	var far_land: Vector3 = shore[1] + outward * 9.0
	var unit: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.militia", far_land)
	var ship: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.transport_ship", shore[0])
	assert_not_null(unit)
	assert_not_null(ship)
	var start_dist: float = _planar(unit.global_position, ship.global_position)
	assert_greater(start_dist, AmphibiousRules.DEFAULT_DOCK_INTERACTION_RADIUS, "starts apart")
	assert_true(world.request_embark_unit(PLAYER, ship.entity_id, unit.entity_id),
		"far embark schedules approach")
	assert_eq(world.get_ship_passenger_count(ship.entity_id), 0, "not boarded instantly")
	_simulate(world, 25.0, 0.1)
	assert_eq(world.get_ship_passenger_count(ship.entity_id), 1, "boards after approaching")
	assert_null(world.get_unit_by_id(unit.entity_id), "passenger leaves battlefield")
	var unload: Dictionary = world.request_ship_unload(PLAYER, ship.entity_id)
	assert_true(bool(unload.get("ok", false)), "Unload All succeeds: %s" % str(unload))
	assert_eq(int(unload.get("landed", 0)), 1, "one passenger landed")
	assert_eq(world.get_ship_passenger_count(ship.entity_id), 0, "cargo empty after unload")


func test_garrison_occupants_and_release() -> void:
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world)
	assert_not_null(camp)
	var result: Dictionary = world.request_garrison_alarm(PLAYER, _ids([camp.entity_id]), 1)
	assert_true(bool(result.get("ok", false)), "garrison alarm called")
	var occupants: Array[Dictionary] = world.get_garrison_occupants(camp.entity_id)
	assert_greater(float(occupants.size()), 0.0, "garrison exposes occupant snapshots")
	var released: Dictionary = world.request_release_garrison_occupants(PLAYER, camp.entity_id)
	assert_true(bool(released.get("ok", false)), "manual release succeeds")
	assert_eq(world.get_garrisoned_worker_ids(camp.entity_id).size(), 0, "occupants released")


func test_ghost_resources_spawn_in_empty_player_slots() -> void:
	var map_definition: MapDefinition = MapGenerator.generate_for_match(731, &"four", 2)
	assert_not_null(map_definition)
	if map_definition == null:
		return
	assert_true(map_definition.player_capacity > map_definition.get_spawn_count(), "oversized map has empty slots")
	var world: SkirmishWorld = await _create_world(map_definition)
	var anchors: Array[Vector3] = world.get_ghost_resource_anchors()
	assert_greater(float(anchors.size()), 0.0, "ghost resource anchors created")
	for anchor: Vector3 in anchors:
		var nearby: int = 0
		for node: ResourceNodeEntity in world.get_resource_nodes():
			if _planar(node.global_position, anchor) <= 9.0:
				nearby += 1
		assert_greater(float(nearby), 4.0, "ghost base placed resources near %s" % str(anchor))


func test_map_removes_non_resource_props() -> void:
	var map_scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	for prefix: String in ["Pine_", "Rock_", "DecoTree_", "Sapling_", "Broadleaf_", "FallenLog_", "RuinStones_", "RidgeRock_"]:
		var found: Array[Node] = []
		for node: Node in map.find_children(prefix + "*", "", true, false):
			found.append(node)
		assert_true(found.is_empty(), "non-resource prop %s removed" % prefix)
	var forests: Node = map.get_node_or_null("Forests")
	var dressing: Node = map.get_node_or_null("Dressing")
	assert_true(forests == null or forests.get_child_count() == 0, "no decorative forest trees")
	assert_true(dressing == null or dressing.get_child_count() == 0, "no non-resource dressing")
	var backdrop: Node = map.get_node_or_null("Backdrop")
	if backdrop != null:
		assert_null(backdrop.get_node_or_null("BackdropTreeLine"), "no backdrop treeline")
		assert_null(backdrop.get_node_or_null("BackdropForestWall"), "no backdrop forest wall")


func test_wooden_bridge_water_only_neutral_blocks_ships_destructible() -> void:
	var world: SkirmishWorld = await _create_world()
	var definition: BuildingDefinition = world.get_building_definition(&"building.wooden_bridge")
	assert_not_null(definition, "wooden bridge definition registered")
	if definition == null:
		return
	assert_true(definition.validate().is_empty(), "bridge definition validates")
	assert_true(definition.is_bridge and definition.buildable, "bridge flags")
	var water_point := Vector3.INF
	for step: int in range(48):
		var angle: float = TAU * float(step) / 48.0
		var center: Vector2 = world.get_map_definition().water_center
		var candidate := Vector3(center.x + cos(angle) * 2.0, 0.0, center.y + sin(angle) * 2.0)
		if world.can_place_building(PLAYER, &"building.wooden_bridge", candidate, true).get("ok", false):
			water_point = candidate
			break
	assert_true(water_point.is_finite(), "bridge has a valid water placement")
	if not water_point.is_finite():
		return
	var bridge: BuildingEntity = world._spawn_building(PLAYER, &"building.wooden_bridge", water_point, true)
	assert_not_null(bridge, "bridge spawns on water")
	if bridge == null:
		return
	assert_eq(bridge.owner_player_id, 0, "built bridge is ownerless")
	assert_almost_eq(bridge.global_position.y, world.get_water_level(), 0.01, "bridge sits on water level")
	assert_true(world.is_position_blocked_for_unit(bridge.global_position.x, bridge.global_position.z, 0.38, &"naval"),
		"bridge blocks ships")
	var visual_root: Node3D = bridge.get_visual_root()
	assert_not_null(visual_root, "bridge visual root exists")
	if visual_root != null:
		assert_greater(float(visual_root.get_child_count()), 0.0, "bridge model instantiated")
	var bridge_id: int = bridge.entity_id
	# Neutral bridges are valid combat targets and can be destroyed by ships.
	var attacker_pos: Vector3 = bridge.global_position + Vector3(0.0, 0.0, 2.4)
	if world.is_naval_water_position(attacker_pos.x, attacker_pos.z, 0.5):
		var attacker: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.war_galley", attacker_pos)
		if attacker != null:
			assert_true(world.request_attack(PLAYER, _ids([attacker.entity_id]), bridge_id),
				"attack order against neutral bridge accepted")
			_simulate(world, 2.0, 0.1)
			assert_true(bridge.get_health() < bridge.get_max_health(), "ship damages the neutral bridge")
	bridge.get_state().apply_damage(bridge.get_max_health() + 50.0)
	world.advance(0.1)
	assert_null(world.get_building_by_id(bridge_id), "bridge can be destroyed")
	assert_false(world.is_position_blocked_for_unit(water_point.x, water_point.z, 0.38, &"naval"),
		"ships can pass after bridge destruction")


func test_ship_attack_animation_has_no_fore_aft_rocking() -> void:
	var root := Node3D.new()
	add_root_node(root)
	var visual := Node3D.new()
	visual.name = "VisualRoot"
	root.add_child(visual)
	var sail := Node3D.new()
	sail.name = "Sail"
	visual.add_child(sail)
	var oars := Node3D.new()
	oars.name = "Oars"
	visual.add_child(oars)
	var flag := Node3D.new()
	flag.name = "Banner"
	visual.add_child(flag)
	var crew := Node3D.new()
	crew.name = "Crew"
	visual.add_child(crew)
	var animator := ProceduralAnimator.new()
	root.add_child(animator)
	animator.set_ship_mode(true)
	animator.configure(root)
	animator.set_auto_process(false)
	assert_true(animator.is_ship_mode(), "ship mode enabled")
	assert_greater(float(animator.get_ship_part_counts().get("sails", 0)), 0.0, "sail pivot discovered")
	animator.set_mode(ProceduralAnimator.Mode.ATTACK)
	var sail_base: Vector3 = sail.rotation
	var oar_base: Vector3 = oars.rotation
	for step: int in range(20):
		animator.advance(0.05)
		assert_almost_eq(animator.get_root_rotation_offset().x, 0.0, 0.00001, "no fore-aft rocking")
		assert_almost_eq(animator.get_root_position_offset().z, 0.0, 0.00001, "no fore-aft lunge")
	assert_true(sail.rotation != sail_base or oars.rotation != oar_base, "sails/oars drive realistic motion")


func test_wall_line_skips_blocked_segments_and_builds_valid_ones() -> void:
	var world: SkirmishWorld = await _create_world()
	# Feudal unlocks wooden walls; find an open contiguous 5-tile line on grid.
	var age_service: AgeService = world.get_age_service()
	var next_age: AgeDefinition = age_service.get_next_age_definition(PLAYER)
	assert_not_null(next_age, "next age exists")
	if next_age != null:
		var completed: Array[StringName] = []
		for required_id: StringName in next_age.required_buildings:
			completed.append(required_id)
		assert_true(bool(age_service.start_advance(PLAYER, completed).get("ok", false)), "advance to Feudal")
		_simulate(world, next_age.advance_time_seconds + 0.3)
	var bounds: Rect2 = world.get_bounds()
	var first_cell: Vector2i = BuildGrid.get_tile_at(Vector3(bounds.position.x, 0.0, bounds.position.y)) + Vector2i(1, 1)
	var last_cell: Vector2i = BuildGrid.get_tile_at(Vector3(bounds.end.x, 0.0, bounds.end.y)) - Vector2i(1, 1)
	var line: Array[Vector3] = []
	for cell_z: int in range(first_cell.y, last_cell.y + 1):
		for cell_x: int in range(first_cell.x, last_cell.x + 1):
			var candidate_line: Array[Vector3] = []
			var ok_all: bool = true
			for i: int in range(5):
				var cell := Vector2i(cell_x + i, cell_z)
				if cell.x > last_cell.x:
					ok_all = false
					break
				var center: Vector3 = WallLinePlanner.get_cell_center(cell, 0.0)
				if not bool(world.can_place_building(PLAYER, &"building.wooden_wall", center, false).get("ok", false)):
					ok_all = false
					break
				candidate_line.append(center)
			if ok_all:
				line = candidate_line
				break
		if not line.is_empty():
			break
	assert_eq(line.size(), 5, "found open 5-tile wall strip")
	if line.size() != 5:
		return
	assert_true(bool(world.request_build(PLAYER, _ids([_workers(world)[0].entity_id]), &"building.wooden_wall", line[1]).get("ok", false)),
		"blocked middle cell occupied")
	var worker_ids: Array[int] = []
	for worker: SkirmishUnitEntity in _workers(world):
		worker_ids.append(worker.entity_id)
	var result: Dictionary = world.request_build_wall_line(
		PLAYER, worker_ids, &"building.wooden_wall", line
	)
	assert_true(bool(result.get("ok", false)), "wall line succeeds with skips")
	assert_eq(int(result.get("placed_count", 0)), 4, "four buildable segments placed past the blocked one")
	assert_eq(int(result.get("skipped", 0)), 1, "blocked segment skipped")


func test_shoreline_beach_vertex_colors_and_passive_rate_text() -> void:
	var mesh: ArrayMesh = ValleyTerrainMesh.build_visual_mesh(load("res://data/maps/test_valley.tres") as MapDefinition)
	var arrays: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var sandy: int = 0
	for i: int in range(vertices.size()):
		var c: Color = colors[i].linear_to_srgb()
		if c.r > 0.55 and c.g > 0.48 and c.b < c.g * 0.85 and c.r > c.b * 1.25:
			sandy += 1
	assert_greater(float(sandy), 20.0, "shoreline vertices use sandy beach colors")
	var world: SkirmishWorld = await _create_world()
	var camp: BuildingEntity = _town_center(world)
	var farm: BuildingEntity = world._spawn_building(
		PLAYER, &"building.farm", camp.global_position + Vector3(8.0, 0.0, 0.0), true
	)
	assert_not_null(farm)
	if farm != null:
		var breakdown: Dictionary = world.get_passive_income_breakdown(PLAYER)
		var row: Dictionary = PassiveIncomeRules.find_breakdown_row(
			breakdown.get("rows", []) as Array, PassiveIncomeRules.SOURCE_KIND_BUILDING,
			&"building.farm", PassiveIncomeRules.RESOURCE_FOOD, farm.entity_id
		)
		assert_false(row.is_empty(), "farm appears in passive income breakdown")
		if not row.is_empty():
			assert_true(PassiveIncomeRules.format_rate_line(PassiveIncomeRules.RESOURCE_FOOD, row).contains("food /s"),
				"passive rate formatted for HUD")


func test_hud_shows_cargo_garrison_occupants_and_passive_rate() -> void:
	MatchSetupState.reset()
	var packed: PackedScene = load("res://scenes/match/skirmish_match.tscn") as PackedScene
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: SkirmishWorld = match_scene.get_world()
	world.set_ai_enabled(false)
	world.set_physics_process(false)
	await wait_physics_frames(4)
	var hud: SkirmishHud = match_scene.get_hud()
	var shore: Array[Vector3] = _find_shore_pair(world)
	assert_eq(shore.size(), 2, "shore pair for HUD cargo")
	if shore.size() >= 2:
		var ship: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.transport_ship", shore[0])
		var soldier: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.militia", shore[1])
		assert_true(world.request_embark_unit(PLAYER, ship.entity_id, soldier.entity_id), "passenger boards")
		match_scene.get_selection().select_only(ship)
		match_scene.refresh_hud()
		await get_scene_tree().process_frame
		var manifest: String = hud.get_ship_cargo_manifest_text(ship.entity_id)
		assert_true(manifest.contains("Militia"), "HUD manifests ship occupants: %s" % manifest)
		var unload_button: Button = hud.get_ship_unload_button(ship.entity_id)
		assert_not_null(unload_button, "HUD shows Unload All button")
		if unload_button != null:
			assert_true(hud.press_ship_unload_button(ship.entity_id), "Unload button pressed")
			await get_scene_tree().process_frame
			assert_eq(world.get_ship_passenger_count(ship.entity_id), 0, "unload button empties cargo")
	# Passive production building HUD rate.
	var camp: BuildingEntity = _town_center(world)
	var farm: BuildingEntity = world._spawn_building(
		PLAYER, &"building.farm", camp.global_position + Vector3(8.0, 0.0, 0.0), true
	)
	if farm != null:
		match_scene.get_selection().select_only(farm)
		match_scene.refresh_hud()
		await get_scene_tree().process_frame
		assert_true(hud.get_selection_status_text().contains("Production:"),
			"passive building HUD shows production rate: %s" % hud.get_selection_status_text())
		assert_true(hud.get_selection_status_text().contains("food /s"), "rate includes food/s")
	# Garrison occupants + release button.
	var alert: Dictionary = world.request_garrison_alarm(PLAYER, _ids([camp.entity_id]), 1)
	assert_true(bool(alert.get("ok", false)), "garrison alarm activated for HUD")
	match_scene.get_selection().select_only(camp)
	match_scene.refresh_hud()
	hud.select_command_tab(&"garrison")
	await get_scene_tree().process_frame
	assert_greater(float(world.get_garrison_occupants(camp.entity_id).size()), 0.0, "occupants present")
	assert_true(hud.get_garrison_occupant_summary(camp.entity_id).contains("Worker"),
		"HUD lists garrison occupants")
	var release_button: Button = hud.get_garrison_release_button(camp.entity_id)
	assert_not_null(release_button, "HUD shows garrison release/unload button")
	if release_button != null:
		assert_true(hud.press_garrison_release_tile(camp.entity_id), "release tile pressed")
		await get_scene_tree().process_frame
		assert_eq(world.get_garrisoned_worker_ids(camp.entity_id).size(), 0, "occupants released by HUD")


func test_open_gate_pathfinding_replans_through_gateway() -> void:
	var world: SkirmishWorld = await _create_world()
	var bounds: Rect2 = world.get_bounds()
	var gate_pos := Vector3.INF
	for gx: int in range(8, 44):
		for gz: int in range(8, 44):
			var center := Vector3(bounds.position.x + float(gx) * 1.1, 0.0, bounds.position.y + float(gz) * 1.1)
			var ok: bool = true
			for dx: float in [-3.3, -2.2, -1.1, 0.0, 1.1, 2.2, 3.3, -4.5, 4.5]:
				var p := center + Vector3(dx, 0.0, 0.0)
				if not bounds.grow(-2.0).has_point(Vector2(p.x, p.z)) \
						or world.is_position_blocked_for_unit(p.x, p.z, 0.7, &"land"):
					ok = false
					break
			if ok:
				gate_pos = center
				break
		if gate_pos.is_finite():
			break
	assert_true(gate_pos.is_finite(), "found open wall+gate wall segment")
	if not gate_pos.is_finite():
		return
	for dx: float in [-2.2, -1.1, 1.1, 2.2]:
		world._spawn_building(PLAYER, &"building.wooden_wall", gate_pos + Vector3(dx, 0.0, 0.0), true)
	var gate: BuildingEntity = world._spawn_building(PLAYER, &"building.wooden_gate", gate_pos, true)
	assert_not_null(gate)
	var mover: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.militia", gate_pos + Vector3(-4.5, 0.0, 0.0))
	assert_not_null(mover)
	# Closed gate: order move across wall; path initially detours around the segment.
	assert_true(world.request_move(PLAYER, _ids([mover.entity_id]), gate_pos + Vector3(4.5, 0.0, 0.0)))
	var friend: SkirmishUnitEntity = world._spawn_unit(PLAYER, &"unit.worker", gate_pos + Vector3(0.0, 0.0, 1.2))
	assert_not_null(friend)
	# Advance until gate opens, then route should cross through gateway.
	for _step: int in range(60):
		world.advance(0.1)
		if world.is_gate_open(gate.entity_id):
			break
	assert_true(world.is_gate_open(gate.entity_id), "gate opens for friendly unit")
	for _step: int in range(80):
		world.advance(0.1)
		if mover.global_position.x > gate_pos.x + 3.0:
			break
	assert_greater(mover.global_position.x, gate_pos.x + 2.8, "mover crosses wall line")
	assert_less_equal(absf(mover.global_position.z - gate_pos.z), 1.4,
		"mover passes through the open gateway instead of around the wall")
