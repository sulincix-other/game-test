extends "res://tests/framework/test_case.gd"
## Integration tests for AoE2-like fog exploration on the real TestValley map,
## SkirmishWorld and SkirmishMatch (fog presentation ownership):
## - explored cells keep static scenery + neutral static resources visible
##   (dimmed by the explored veil); unexplored cells stay black/empty;
## - enemy units and live animals stay hidden in explored fog; hostile building
##   ghosts survive while explored scenery/resources remain drawn;
## - unexplored black ground right-clicks issue ground move orders (hidden
##   resource/enemy under the cursor never intercept), movement reveals the
##   path, overlay texture/culling/hidden counts update immediately;
## - camera pan/focus bounds allow the whole map with fog on; far corner orders
##   work; scenery/resources are shown across all explored quadrants;
## - fog off restores everything.

const PLAYER: int = 1
const ENEMY: int = 2
const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const SEED: int = 4242
const FOG_ON: Dictionary = {
	"fog_of_war_enabled": true,
	"fog_start_explored": false,
	"auto_attack_enabled": false,
	"heroes_enabled": false,
}
const FOG_START_EXPLORED: Dictionary = {
	"fog_of_war_enabled": true,
	"fog_start_explored": true,
	"auto_attack_enabled": false,
	"heroes_enabled": false,
}

var _world_serial: int = 0


func before_each() -> void:
	EventBus.reset()


func after_each() -> void:
	EventBus.reset()
	MatchSetupState.reset()


# --- Helpers -----------------------------------------------------------------

func _make_map() -> TestValleyMap:
	var map_scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	return map


func _create_world(map: TestValleyMap, options: Dictionary) -> SkirmishWorld:
	var world := SkirmishWorld.new()
	_world_serial += 1
	world.name = "FogExploreWorld_%d" % _world_serial
	add_root_node(world)
	world.configure(map, {}, options)
	world.set_ai_enabled(false)
	world.set_physics_process(false)
	world.start_match()
	return world


func _make_presenter(world: SkirmishWorld, map: TestValleyMap) -> FogVisibilityPresenter:
	var presenter := FogVisibilityPresenter.new()
	presenter.name = "FogVisibility"
	add_root_node(presenter)
	presenter.configure(world, map, PLAYER)
	presenter.set_auto_process(false)
	presenter.update_now()
	return presenter


func _make_controller(world: SkirmishWorld, map: TestValleyMap) -> FogOfWarController:
	var controller := FogOfWarController.new()
	controller.name = "FogOfWar"
	add_root_node(controller)
	controller.configure(world, map, PLAYER)
	controller.set_auto_process(false)
	controller.update_now()
	return controller


func _make_overhead_camera(focus: Vector3) -> Camera3D:
	var camera := Camera3D.new()
	camera.fov = 75.0
	camera.near = 0.2
	camera.far = 400.0
	add_root_node(camera)
	camera.position = focus + Vector3(0.0, 80.0, 0.5)
	camera.look_at(focus, Vector3.FORWARD)
	camera.current = true
	return camera


func _make_filtered_culler(
	world: SkirmishWorld, map: TestValleyMap, presenter: FogVisibilityPresenter
) -> VisibilityCullingController:
	var camera: Camera3D = _make_overhead_camera(Vector3.ZERO)
	var culler := VisibilityCullingController.new()
	culler.name = "VisibilityCulling"
	add_root_node(culler)
	culler.set_auto_process(false)
	culler.configure(camera, world, map)
	culler.set_visibility_filter(
		func(entity: Node3D) -> bool:
			if not world.is_fog_enabled():
				return true
			return not presenter.is_entity_hidden_by_fog(entity),
		func(position: Vector3) -> bool:
			if not world.is_fog_enabled():
				return true
			return world.is_position_visible_to(PLAYER, position)
	)
	culler.update_now()
	return culler


func _town_center(world: SkirmishWorld, player_id: int) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _first_worker(world: SkirmishWorld) -> SkirmishUnitEntity:
	for unit: SkirmishUnitEntity in world.get_units(PLAYER):
		if unit.definition != null and unit.definition.unit_id == &"unit.worker":
			return unit
	return null


func _advance(world: SkirmishWorld, seconds: float, step: float = 0.1) -> void:
	var remaining: float = seconds
	while remaining > 0.0 and not world.is_match_over():
		var slice: float = minf(step, remaining)
		world.advance(slice)
		remaining -= slice


func _reveal_manual(world: SkirmishWorld, point: Vector3, radius: float) -> void:
	var service: VisibilityService = world.get_visibility_service()
	service.begin_update()
	service.add_vision_source(PLAYER, point, radius)
	service.commit_update()


func _quadrant(point: Vector3, bounds: Rect2) -> int:
	var center: Vector2 = bounds.position + bounds.size * 0.5
	return (1 if point.x >= center.x else 0) + (2 if point.z >= center.y else 0)


func _quadrant_counts(points: Array[Vector3], bounds: Rect2) -> Array[int]:
	var counts: Array[int] = [0, 0, 0, 0]
	for point: Vector3 in points:
		counts[_quadrant(point, bounds)] += 1
	return counts


func _static_resource_positions(world: SkirmishWorld) -> Array[Vector3]:
	var result: Array[Vector3] = []
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if not node.is_live_animal():
			result.append(node.global_position)
	return result


func _static_resource_in_state(world: SkirmishWorld, state: int) -> ResourceNodeEntity:
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.is_live_animal():
			continue
		if world.get_fog_state_at(PLAYER, node.global_position) == state:
			return node
	return null


func _ground(world: SkirmishWorld, point: Vector3) -> Vector3:
	return Vector3(point.x, float(world.call("_ground_height_at", point.x, point.z)), point.z)


## Spawns (or finds) a live animal at an EXPLORED, not currently VISIBLE cell.
func _explored_hidden_animal(world: SkirmishWorld, map: TestValleyMap) -> ResourceNodeEntity:
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.is_live_animal() and world.is_position_explored_to(PLAYER, node.global_position) \
				and not world.is_position_visible_to(PLAYER, node.global_position):
			return node
	var bounds: Rect2 = map.get_playable_bounds()
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var spot := Vector2(center.x - 12.0, center.y - 8.0)
	return world._spawn_resource_node(&"sheep", 1, spot) as ResourceNodeEntity


func _cell_pixel(controller: FogOfWarController, grid: FogGrid, point: Vector3) -> Color:
	var image: Image = controller.get_fog_image()
	if image == null:
		return Color(0.0, 0.0, 0.0, 0.0)
	var bounds: Rect2 = grid.get_bounds()
	var cell_size: float = grid.get_cell_size()
	var cx: int = clampi(int(floor((point.x - bounds.position.x) / cell_size)), 0, grid.get_cols() - 1)
	var cz: int = clampi(int(floor((point.z - bounds.position.y) / cell_size)), 0, grid.get_rows() - 1)
	return image.get_pixel(cx, cz)


## Spawns the real SkirmishMatch scene with MatchSetupState options; returns it.
func _spawn_match(options: Dictionary) -> SkirmishMatch:
	MatchSetupState.reset()
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", SEED, &"duel", options, &"mainland")
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	await wait_physics_frames(5)
	var world: SkirmishWorld = match_scene.get_world()
	if world != null:
		world.set_ai_enabled(false)
		world.set_physics_process(false)
	return match_scene


# --- Tests -------------------------------------------------------------------

func test_start_explored_shows_map_wide_scenery_and_static_resources() -> void:
	var map: TestValleyMap = await _make_map()
	var world: SkirmishWorld = _create_world(map, FOG_START_EXPLORED)
	var presenter: FogVisibilityPresenter = _make_presenter(world, map)
	var controller: FogOfWarController = _make_controller(world, map)
	var culler: VisibilityCullingController = _make_filtered_culler(world, map, presenter)
	var bounds: Rect2 = map.get_playable_bounds()
	assert_true(controller.is_active(), "fog active with start-explored")
	assert_true(controller.is_enabled(), "overlay visible")
	assert_greater(float(presenter.get_scenery_group_count()), 40.0, "scenery groups tracked across the map")
	# Every scenery anchor is explored -> nothing hidden; scenery spans all quadrants.
	assert_eq(presenter.get_hidden_scenery_group_count(), 0, "explored map hides no scenery")
	assert_eq(presenter.get_shown_scenery_group_count(), presenter.get_scenery_group_count(), "all scenery drawn under explored veil")
	assert_greater(float(presenter.get_multimesh_track_count()), 0.0, "decoration multimesh nodes tracked")
	assert_greater(float(presenter.get_total_multimesh_instance_count()), 0.0, "multimesh instances tracked")
	assert_eq(presenter.get_hidden_multimesh_instance_count(), 0, "no multimesh instance hidden when explored")
	assert_eq(presenter.get_shown_multimesh_instance_count(), presenter.get_total_multimesh_instance_count(), "all multimesh instances drawn")
	var anchor_counts: Array[int] = _quadrant_counts(presenter.get_shown_scenery_group_anchors(), bounds)
	for quadrant: int in range(4):
		assert_greater(float(anchor_counts[quadrant]), 0.0, "explored scenery drawn in quadrant %d" % quadrant)
	# Static resources across all quadrants stay rendered even outside current vision.
	var resources: Array[ResourceNodeEntity] = world.get_resource_nodes()
	assert_greater(float(resources.size()), 20.0, "resource layout spawned across the map")
	var static_positions: Array[Vector3] = _static_resource_positions(world)
	assert_greater(float(static_positions.size()), 10.0, "static resource nodes exist")
	var resource_counts: Array[int] = _quadrant_counts(static_positions, bounds)
	for quadrant: int in range(4):
		assert_greater(float(resource_counts[quadrant]), 0.0, "static resources exist in quadrant %d" % quadrant)
	var static_explored_count: int = 0
	var static_visible_count: int = 0
	for node: ResourceNodeEntity in resources:
		if node.is_live_animal():
			continue
		var state: int = world.get_fog_state_at(PLAYER, node.global_position)
		if state == FogGrid.STATE_EXPLORED:
			static_explored_count += 1
			assert_false(culler.is_entity_culled(node.entity_id), "explored static resource %s not culled" % str(node.resource_kind))
			assert_true(node.get_visual_root().visible, "explored static resource visuals drawn")
			assert_false(presenter.is_entity_hidden_by_fog(node), "presenter keeps explored static resource visible")
		elif state == FogGrid.STATE_VISIBLE:
			static_visible_count += 1
			assert_false(culler.is_entity_culled(node.entity_id), "visible static resource not culled")
			assert_true(node.get_visual_root().visible, "visible static resource visuals drawn")
	assert_greater(float(static_explored_count), 5.0, "many static resources are explored-not-visible")
	assert_greater(float(static_visible_count), 0.0, "some static resources are in current vision")
	# Live animals in explored cells outside vision stay hidden (unit rule).
	var hidden_animal: ResourceNodeEntity = _explored_hidden_animal(world, map)
	assert_not_null(hidden_animal, "live animal in explored fog exists")
	if hidden_animal != null:
		assert_false(world.is_position_visible_to(PLAYER, hidden_animal.global_position), "animal cell not visible")
		assert_true(presenter.is_entity_hidden_by_fog(hidden_animal), "presenter hides explored live animal")
		culler.update_now()
		assert_true(culler.is_entity_culled(hidden_animal.entity_id), "culler hides explored live animal")
		assert_false(hidden_animal.get_visual_root().visible, "explored live animal visuals off")
	# Enemy town center + enemy unit outside vision are hidden; own entities drawn.
	var own_tc: BuildingEntity = _town_center(world, PLAYER)
	var enemy_tc: BuildingEntity = _town_center(world, ENEMY)
	assert_false(presenter.is_entity_hidden_by_fog(own_tc), "own town center always visible")
	assert_false(culler.is_entity_culled(own_tc.entity_id), "own town center not culled")
	assert_true(world.is_position_explored_to(PLAYER, enemy_tc.global_position), "enemy town center cell explored")
	assert_false(world.is_position_visible_to(PLAYER, enemy_tc.global_position), "enemy town center outside vision")
	assert_true(presenter.is_entity_hidden_by_fog(enemy_tc), "enemy building hidden in explored fog")
	assert_true(culler.is_entity_culled(enemy_tc.entity_id), "enemy building culled in explored fog")
	assert_false(enemy_tc.get_visual_root().visible, "enemy building visuals off")
	var enemy_spot: Vector3 = Vector3(enemy_tc.global_position.x + 3.0, 0.0, enemy_tc.global_position.z + 3.0)
	var explored_enemy: SkirmishUnitEntity = world._spawn_unit(
		ENEMY, &"unit.militia", _ground(world, enemy_spot)
	) as SkirmishUnitEntity
	var visible_enemy: SkirmishUnitEntity = world._spawn_unit(
		ENEMY, &"unit.militia", _ground(world, own_tc.global_position + Vector3(2.5, 0.0, 2.0))
	) as SkirmishUnitEntity
	culler.update_now()
	assert_true(culler.is_entity_culled(explored_enemy.entity_id), "enemy unit in explored fog culled")
	assert_false(explored_enemy.get_visual_root().visible, "enemy unit in explored fog visuals off")
	assert_false(culler.is_entity_culled(visible_enemy.entity_id), "enemy unit inside own vision rendered")
	assert_true(visible_enemy.get_visual_root().visible, "visible enemy visuals on")
	# Overlay texture pixels: visible cell -> (R=1,G=1); explored cell -> (R=0,G=1).
	var grid: FogGrid = world.get_visibility_service().get_grid(PLAYER)
	var visible_px: Color = _cell_pixel(controller, grid, own_tc.global_position)
	assert_almost_eq(visible_px.r, 1.0, 0.01, "overlay marks visible cell R=1")
	assert_almost_eq(visible_px.g, 1.0, 0.01, "overlay marks visible cell G=1")
	var explored_px: Color = _cell_pixel(controller, grid, enemy_tc.global_position)
	assert_almost_eq(explored_px.r, 0.0, 0.01, "overlay marks explored cell R=0")
	assert_almost_eq(explored_px.g, 1.0, 0.01, "overlay marks explored cell G=1")
	# Fog off control: overlay hides, every resource/animal/enemy is restored.
	world.set_match_options({"fog_of_war_enabled": false})
	presenter.update_now()
	controller.update_now()
	culler.update_now()
	assert_false(controller.is_enabled(), "fog off hides overlay")
	assert_false(presenter.is_active(), "fog off deactivates presenter")
	assert_eq(presenter.get_hidden_scenery_group_count(), 0, "fog off keeps all scenery drawn")
	assert_false(culler.is_entity_culled(enemy_tc.entity_id), "fog off restores enemy building")
	assert_true(enemy_tc.get_visual_root().visible, "fog off enemy building visuals on")
	assert_false(culler.is_entity_culled(explored_enemy.entity_id), "fog off restores enemy unit")
	assert_true(explored_enemy.get_visual_root().visible, "fog off enemy unit visuals on")
	if hidden_animal != null:
		assert_false(culler.is_entity_culled(hidden_animal.entity_id), "fog off restores animal")
		assert_false(presenter.is_entity_hidden_by_fog(hidden_animal), "fog off presenter hides nothing")


func test_scouted_quadrants_show_scenery_and_static_resources_while_enemies_and_ghosts_stay_hidden() -> void:
	var map: TestValleyMap = await _make_map()
	var world: SkirmishWorld = _create_world(map, FOG_ON)
	var presenter: FogVisibilityPresenter = _make_presenter(world, map)
	var controller: FogOfWarController = _make_controller(world, map)
	var culler: VisibilityCullingController = _make_filtered_culler(world, map, presenter)
	var bounds: Rect2 = map.get_playable_bounds()
	var center: Vector2 = bounds.position + bounds.size * 0.5
	# Initial unexplored map: scenery + static resources outside base vision hidden.
	var initial_hidden: int = presenter.get_hidden_scenery_group_count()
	assert_greater(float(initial_hidden), 20.0, "unexplored scenery hidden at start")
	assert_eq(presenter.get_shown_scenery_group_anchors().size(), presenter.get_shown_scenery_group_count(), "shown anchor accessor matches count")
	var unexplored_resource: ResourceNodeEntity = _static_resource_in_state(world, FogGrid.STATE_UNEXPLORED)
	assert_not_null(unexplored_resource, "static resource exists in unexplored fog")
	if unexplored_resource != null:
		assert_true(culler.is_entity_culled(unexplored_resource.entity_id), "unexplored static resource culled")
		assert_false(unexplored_resource.get_visual_root().visible, "unexplored static resource visuals off")
	# Scout the four quadrants, then let vision drop to EXPLORED (simulates units
	# walking through and leaving): discovered areas stay readable map-wide.
	var quadrant_points: Array[Vector3] = [
		_ground(world, Vector3(center.x - 16.0, 0.0, center.y - 15.0)),
		_ground(world, Vector3(center.x + 16.0, 0.0, center.y - 15.0)),
		_ground(world, Vector3(center.x - 16.0, 0.0, center.y + 15.0)),
		_ground(world, Vector3(center.x + 16.0, 0.0, center.y + 15.0)),
	]
	for point: Vector3 in quadrant_points:
		_reveal_manual(world, point, 16.0)
	_advance(world, 0.2)
	presenter.update_now()
	controller.update_now()
	culler.update_now()
	for index: int in range(quadrant_points.size()):
		assert_greater(float(world.get_fog_state_at(PLAYER, quadrant_points[index])), float(FogGrid.STATE_UNEXPLORED), "quadrant %d center discovered" % index)
	# Explored scenery is drawn across the whole map now (much less hidden).
	assert_true(presenter.get_hidden_scenery_group_count() < initial_hidden, "exploring reduces hidden scenery count")
	var anchor_counts: Array[int] = _quadrant_counts(presenter.get_shown_scenery_group_anchors(), bounds)
	for quadrant: int in range(4):
		assert_greater(float(anchor_counts[quadrant]), 0.0, "explored quadrant %d shows scenery under veil" % quadrant)
	var shown_static: int = 0
	var hidden_static: int = 0
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.is_live_animal():
			continue
		var state: int = world.get_fog_state_at(PLAYER, node.global_position)
		if state == FogGrid.STATE_UNEXPLORED:
			hidden_static += 1
			assert_true(culler.is_entity_culled(node.entity_id), "unexplored static resource stays culled")
			assert_false(node.get_visual_root().visible, "unexplored static resource stays hidden")
		else:
			shown_static += 1
			assert_false(culler.is_entity_culled(node.entity_id), "explored/visible static resource %s rendered" % str(node.resource_kind))
			assert_true(node.get_visual_root().visible, "explored/visible static resource visuals on")
	assert_greater(float(shown_static), 10.0, "explored static resources across quadrants shown")
	# Live animals in explored cells outside vision stay hidden.
	var hidden_animal: ResourceNodeEntity = _explored_hidden_animal(world, map)
	if hidden_animal != null:
		culler.update_now()
		assert_true(culler.is_entity_culled(hidden_animal.entity_id), "explored live animal hidden")
		assert_false(hidden_animal.get_visual_root().visible, "explored live animal visuals off")
	# Hostile building ghost lifecycle: scout enemy TC -> leave to explored.
	var enemy_tc: BuildingEntity = _town_center(world, ENEMY)
	var enemy_id: int = enemy_tc.entity_id
	var enemy_pos: Vector3 = enemy_tc.global_position
	_reveal_manual(world, enemy_pos, 16.0)
	presenter.update_now()
	culler.update_now()
	assert_true(presenter.has_snapshot(enemy_id), "enemy town center snapshotted while visible")
	assert_false(presenter.has_ghost(enemy_id), "no ghost while visible")
	assert_false(presenter.is_entity_hidden_by_fog(enemy_tc), "visible enemy building shown")
	_advance(world, 0.2)
	presenter.update_now()
	culler.update_now()
	assert_eq(world.get_fog_state_at(PLAYER, enemy_pos), FogGrid.STATE_EXPLORED, "enemy town center cell explored")
	assert_true(presenter.has_ghost(enemy_id), "last-seen ghost kept in explored cell")
	var ghost: FogBuildingGhost = presenter.get_ghost(enemy_id)
	assert_not_null(ghost, "ghost node exists")
	if ghost != null:
		assert_true(ghost.visible, "ghost node is shown")
	assert_true(presenter.is_entity_hidden_by_fog(enemy_tc), "live enemy building hidden in explored fog")
	assert_true(culler.is_entity_culled(enemy_id), "live enemy building culled in explored fog")
	assert_false(enemy_tc.get_visual_root().visible, "live enemy building visuals off")
	# Overlay texture cache: revision change rebuilds once, pixels map correctly.
	var rebuilds_before: int = controller.get_texture_rebuild_count()
	var grid: FogGrid = world.get_visibility_service().get_grid(PLAYER)
	_reveal_manual(world, quadrant_points[0], 8.0)
	controller.update_now()
	assert_eq(controller.get_texture_rebuild_count(), rebuilds_before + 1, "overlay texture rebuilt on revision change")
	var explored_px: Color = _cell_pixel(controller, grid, enemy_pos)
	assert_almost_eq(explored_px.r, 0.0, 0.01, "explored cell R=0")
	assert_almost_eq(explored_px.g, 1.0, 0.01, "explored cell G=1")
	var visible_px: Color = _cell_pixel(controller, grid, quadrant_points[0])
	assert_almost_eq(visible_px.r, 1.0, 0.01, "re-scouted cell R=1")
	assert_almost_eq(visible_px.g, 1.0, 0.01, "re-scouted cell G=1")
	# Controller reacts immediately to visibility_updated when auto-process is on.
	controller.set_auto_process(true)
	var refresh_before: int = controller.get_refresh_count()
	world.visibility_updated.emit(PLAYER)
	assert_eq(controller.get_refresh_count(), refresh_before + 1, "controller refreshes immediately on visibility_updated")
	world.visibility_updated.emit(ENEMY)
	assert_eq(controller.get_refresh_count(), refresh_before + 1, "controller ignores other viewers' updates")
	controller.set_auto_process(false)
	# Fog disabled: everything restores and overlay hides.
	world.set_match_options({"fog_of_war_enabled": false})
	presenter.update_now()
	controller.update_now()
	culler.update_now()
	assert_false(controller.is_enabled(), "fog off hides overlay")
	assert_eq(presenter.get_hidden_scenery_group_count(), 0, "fog off draws all scenery")
	assert_eq(presenter.get_ghost_count(), 0, "fog off clears ghosts")
	assert_false(culler.is_entity_culled(enemy_id), "fog off restores enemy building")
	assert_false(culler.is_entity_culled(unexplored_resource.entity_id), "fog off restores unexplored resource")


func _far_reachable_unexplored_resource(world: SkirmishWorld, worker: SkirmishUnitEntity, own_tc: BuildingEntity) -> ResourceNodeEntity:
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.is_live_animal() or node.resource_kind == &"fish":
			continue
		if world.get_fog_state_at(PLAYER, node.global_position) != FogGrid.STATE_UNEXPLORED:
			continue
		if Vector2(node.global_position.x - own_tc.global_position.x, node.global_position.z - own_tc.global_position.z).length() < 34.0:
			continue
		var from2 := Vector2(worker.global_position.x, worker.global_position.z)
		var resolved: Variant = world.call(
			"resolve_reachable_destination", from2,
			Vector2(node.global_position.x, node.global_position.z), 0.38, &"land"
		)
		if resolved is Vector3 and (resolved as Vector3).distance_to(node.global_position) < 1.5:
			return node
	return null


func test_match_fog_on_unexplored_ground_order_moves_reveals_fog_and_overlay() -> void:
	var match_scene: SkirmishMatch = await _spawn_match(FOG_ON)
	var world: SkirmishWorld = match_scene.get_world() as SkirmishWorld
	var map: TestValleyMap = match_scene.get_map()
	var rig: RtsCameraController = match_scene.get_camera_rig()
	var camera: Camera3D = rig.get_camera()
	var input: SkirmishInputController = match_scene.get_input_controller()
	var selection: SkirmishSelection = match_scene.get_selection()
	var presenter: FogVisibilityPresenter = match_scene.get_fog_presenter()
	var fog: FogOfWarController = match_scene.get_fog_controller()
	var culler: VisibilityCullingController = match_scene.get_visibility_culler()
	assert_not_null(world, "match world exists")
	assert_not_null(presenter, "match fog presenter exists")
	assert_not_null(fog, "match fog controller exists")
	assert_not_null(culler, "match culling controller exists")
	if world == null or presenter == null or fog == null or culler == null:
		return
	assert_true(world.is_fog_enabled(), "match fog on by default")
	assert_true(fog.is_active() and fog.is_enabled(), "match overlay active and shown")
	var worker: SkirmishUnitEntity = _first_worker(world)
	var own_tc: BuildingEntity = _town_center(world, PLAYER)
	assert_not_null(worker, "own worker exists")
	assert_not_null(own_tc, "own town center exists")
	var target_resource: ResourceNodeEntity = _far_reachable_unexplored_resource(world, worker, own_tc)
	assert_not_null(target_resource, "far reachable unexplored resource target found")
	if target_resource == null:
		return
	var target: Vector3 = target_resource.global_position
	# Hidden enemy under (nearly) the same cursor spot in unexplored fog.
	var hidden_enemy_pos: Vector3 = Vector3(target.x + 0.8, 0.0, target.z + 0.8)
	hidden_enemy_pos.y = float(world.call("_ground_height_at", hidden_enemy_pos.x, hidden_enemy_pos.z))
	var hidden_enemy: SkirmishUnitEntity = world._spawn_unit(ENEMY, &"unit.militia", hidden_enemy_pos) as SkirmishUnitEntity
	presenter.update_now()
	culler.update_now()
	assert_eq(world.get_fog_state_at(PLAYER, target), FogGrid.STATE_UNEXPLORED, "target cell unexplored before order")
	assert_true(presenter.is_entity_hidden_by_fog(target_resource), "unexplored resource hidden before order")
	assert_true(culler.is_entity_culled(target_resource.entity_id), "unexplored resource culled before order")
	assert_true(culler.is_entity_culled(hidden_enemy.entity_id), "hidden enemy culled before order")
	# Camera focus can reach the far unexplored area with fog on.
	rig.edge_pan_enabled = false
	rig.set_focus_immediate(Vector3(target.x, 0.0, target.z))
	rig._apply_transform()
	var focus_at_target: Vector3 = rig.get_focus_point()
	assert_true(absf(focus_at_target.x - target.x) < 0.05 and absf(focus_at_target.z - target.z) < 0.05, "camera focus reaches far unexplored area")
	var viewport_rect: Rect2 = Rect2(Vector2.ZERO, get_scene_tree().root.get_visible_rect().size)
	var screen: Vector2 = input.get_entity_screen_point(target_resource)
	if not viewport_rect.has_point(screen):
		screen = camera.unproject_position(target)
	assert_true(viewport_rect.has_point(screen), "target projects inside the viewport")
	selection.select_only(worker)
	assert_eq(selection.get_primary(), worker, "worker selected")
	assert_null(input.pick_entity(screen), "hidden resource/enemy under cursor cannot be picked")
	var rebuilds_before: int = fog.get_texture_rebuild_count()
	var hidden_groups_before: int = presenter.get_hidden_scenery_group_count()
	var shown_before: int = presenter.get_shown_scenery_group_count()
	var feedback_log: Array[Dictionary] = []
	input.feedback.connect(func(message: String, is_error: bool) -> void:
		feedback_log.append({"message": message, "is_error": is_error})
	)
	var start_pos: Vector3 = worker.global_position
	input.handle_command(screen)
	var move_feedback: bool = false
	for entry: Dictionary in feedback_log:
		var text: String = str(entry.get("message", ""))
		if text == "Moving.":
			move_feedback = true
		assert_false(text.contains("hidden by fog of war"), "ground order never rejected as fog-hidden target")
		assert_false(text.contains("outside the valley") or text.contains("outside the battlefield"), "ground order inside bounds accepted")
		assert_false(text.contains("Cannot move there"), "ground order not rejected")
	assert_true(move_feedback, "right-click on unexplored black ground gives Moving feedback")
	assert_eq(worker.get_worker_task(), &"move", "worker receives a move order (not gather/attack on hidden target)")
	var ordered_target: Vector3 = worker.get_move_target()
	assert_true(Vector2(ordered_target.x - target.x, ordered_target.z - target.z).length() < 2.0, "move target is the clicked unexplored ground")
	# Walk the worker: own unit stays drawn, fog reveals/explores its path.
	var max_ticks: int = 420
	var ticks: int = 0
	var max_dist_from_start: float = 0.0
	var saw_culled_own: bool = false
	var trail_probe: Vector3 = Vector3.ZERO
	var has_trail_probe: bool = false
	for i: int in range(max_ticks):
		# Follow the worker with the RTS camera like a player would: the only
		# reason the culler may hide it is the camera frustum, never fog.
		rig.set_focus_immediate(Vector3(worker.global_position.x, 0.0, worker.global_position.z))
		rig._apply_transform()
		world.advance(0.1)
		ticks += 1
		var moved: float = Vector2(worker.global_position.x - start_pos.x, worker.global_position.z - start_pos.z).length()
		max_dist_from_start = maxf(max_dist_from_start, moved)
		if not has_trail_probe and moved >= 21.0:
			trail_probe = worker.global_position
			has_trail_probe = true
		if presenter.is_entity_hidden_by_fog(worker) or not bool(culler.get_entity_filter().call(worker)):
			saw_culled_own = true
		if culler.is_entity_culled(worker.entity_id) or not worker.get_visual_root().visible:
			saw_culled_own = true
		if i > 4 and worker.get_worker_task() != &"move":
			break
	assert_false(saw_culled_own, "own worker stays visible while crossing fog")
	assert_greater(max_dist_from_start, 20.0, "worker actually travelled out of the starting area")
	assert_greater(float(ticks), 20.0, "travel took multiple visibility ticks")
	assert_true(has_trail_probe, "worker passed an intermediate trail probe")
	var end_dist: float = Vector2(worker.global_position.x - target.x, worker.global_position.z - target.z).length()
	assert_true(end_dist < 3.0, "worker arrived near the far clicked point (dist %.2f)" % end_dist)
	assert_eq(world.get_fog_state_at(PLAYER, target), FogGrid.STATE_VISIBLE, "target cell revealed and currently visible around worker")
	assert_true(world.is_position_explored_to(PLAYER, trail_probe), "trail position explored along the way")
	assert_false(world.is_position_visible_to(PLAYER, trail_probe), "trail position dimmed after worker moved on")
	# Overlay + presenter + culler updated from visibility_updated during advance.
	var grid: FogGrid = world.get_visibility_service().get_grid(PLAYER)
	assert_greater(float(grid.get_explored_cell_count()), 260.0, "movement explored many cells")
	assert_true(fog.is_enabled(), "overlay still active after exploration")
	assert_greater(float(fog.get_texture_rebuild_count()), float(rebuilds_before), "overlay texture rebuilt as path revealed")
	var target_px: Color = _cell_pixel(fog, grid, target)
	assert_almost_eq(target_px.r, 1.0, 0.01, "overlay pixel at discovered target is visible (R=1)")
	assert_almost_eq(target_px.g, 1.0, 0.01, "overlay pixel at discovered target explored flag (G=1)")
	var trail_px: Color = _cell_pixel(fog, grid, trail_probe)
	assert_almost_eq(trail_px.r, 0.0, 0.01, "overlay pixel at abandoned trail is explored-not-visible (R=0)")
	assert_almost_eq(trail_px.g, 1.0, 0.01, "overlay pixel at abandoned trail keeps explored flag (G=1)")
	assert_true(presenter.get_hidden_scenery_group_count() < hidden_groups_before, "exploring un-hides scenery")
	assert_true(presenter.get_shown_scenery_group_count() > shown_before, "explored/visible scenery count grows")
	var target_region_shown: int = 0
	for anchor: Vector3 in presenter.get_shown_scenery_group_anchors():
		if Vector2(anchor.x - target.x, anchor.z - target.z).length() < 12.0:
			target_region_shown += 1
	assert_true(target_region_shown > 0, "scenery drawn near explored target")
	# Target resource now rendered (explored); hidden enemy revealed by worker vision.
	assert_false(presenter.is_entity_hidden_by_fog(target_resource), "explored static resource not fog-hidden")
	assert_false(culler.is_entity_culled(target_resource.entity_id), "explored static resource rendered")
	assert_true(target_resource.get_visual_root().visible, "explored static resource visuals on")
	assert_true(world.is_entity_visible_to(PLAYER, hidden_enemy), "enemy near arrived worker now in vision")
	assert_false(culler.is_entity_culled(hidden_enemy.entity_id), "enemy in vision restored by culler")
	assert_true(hidden_enemy.get_visual_root().visible, "enemy in vision visuals on")
	assert_true(map.get_playable_bounds().has_point(Vector2(target.x, target.z)), "target inside playable bounds")
	assert_not_null(match_scene.get_hud(), "HUD alive during fog exploration")


func _reachable_corner_target(world: SkirmishWorld, worker: SkirmishUnitEntity, desired: Vector3) -> Vector3:
	var from2 := Vector2(worker.global_position.x, worker.global_position.z)
	for inset: float in [5.0, 8.0, 11.0, 14.0]:
		var bounds: Rect2 = world.get_bounds()
		var x: float = clampf(desired.x, bounds.position.x + inset, bounds.end.x - inset)
		var z: float = clampf(desired.z, bounds.position.y + inset, bounds.end.y - inset)
		var resolved: Variant = world.call("resolve_reachable_destination", from2, Vector2(x, z), 0.38, &"land")
		if resolved is Vector3:
			var point: Vector3 = resolved as Vector3
			if bounds.has_point(Vector2(point.x, point.z)) and Vector2(point.x - x, point.z - z).length() < 3.0:
				return point
	return Vector3.INF


func test_match_fog_on_camera_pans_whole_map_and_far_corner_orders_explore() -> void:
	var match_scene: SkirmishMatch = await _spawn_match(FOG_ON)
	var world: SkirmishWorld = match_scene.get_world() as SkirmishWorld
	var map: TestValleyMap = match_scene.get_map()
	var rig: RtsCameraController = match_scene.get_camera_rig()
	var camera: Camera3D = rig.get_camera()
	var input: SkirmishInputController = match_scene.get_input_controller()
	var selection: SkirmishSelection = match_scene.get_selection()
	var presenter: FogVisibilityPresenter = match_scene.get_fog_presenter()
	var fog: FogOfWarController = match_scene.get_fog_controller()
	var culler: VisibilityCullingController = match_scene.get_visibility_culler()
	assert_not_null(world, "match world exists")
	if world == null or presenter == null or fog == null:
		return
	var bounds: Rect2 = map.get_playable_bounds()
	# Camera focus bounds cover the whole playable map, not the starting vision.
	assert_true(rig.focus_bounds.is_equal_approx(bounds), "camera focus bounds equal playable map bounds with fog on")
	var corners: Array[Vector2] = [
		bounds.position,
		Vector2(bounds.end.x, bounds.position.y),
		bounds.end,
		Vector2(bounds.position.x, bounds.end.y),
	]
	for corner: Vector2 in corners:
		rig.set_focus_immediate(Vector3(corner.x * 10.0, 0.0, corner.y * 10.0))
		var focus: Vector3 = rig.get_focus_point()
		assert_true(absf(focus.x - corner.x) < 0.01 and absf(focus.z - corner.y) < 0.01, "camera clamps to playable corner %s" % str(corner))
	rig.set_focus_immediate(Vector3.ZERO)
	rig.pan_by_world_offset(Vector3(-1000.0, 0.0, -1000.0))
	rig._smooth_toward_targets(10.0)
	assert_true(rig.get_focus_point().is_equal_approx(Vector3(bounds.position.x, 0.0, bounds.position.y)), "keyboard/drag pan reaches min map corner")
	rig.pan_by_world_offset(Vector3(2000.0, 0.0, 2000.0))
	rig._smooth_toward_targets(10.0)
	assert_true(rig.get_focus_point().is_equal_approx(Vector3(bounds.end.x, 0.0, bounds.end.y)), "keyboard/drag pan reaches max map corner")
	# Order the worker to far map corners through the real input controller.
	var worker: SkirmishUnitEntity = _first_worker(world)
	assert_not_null(worker, "own worker exists")
	if worker == null:
		return
	rig.edge_pan_enabled = false
	selection.select_only(worker)
	var desired_targets: Array[Vector3] = [
		Vector3(bounds.end.x - 6.0, 0.0, bounds.end.y - 6.0),
		Vector3(bounds.position.x + 6.0, 0.0, bounds.end.y - 8.0),
	]
	var viewport_rect: Rect2 = Rect2(Vector2.ZERO, get_scene_tree().root.get_visible_rect().size)
	var explored_before: int = world.get_visibility_service().get_grid(PLAYER).get_explored_cell_count()
	var rebuilds_before: int = fog.get_texture_rebuild_count()
	var grid: FogGrid = world.get_visibility_service().get_grid(PLAYER)
	for desired: Vector3 in desired_targets:
		var target: Vector3 = _reachable_corner_target(world, worker, desired)
		assert_true(target != Vector3.INF, "reachable corner target exists near %s" % str(desired))
		if target == Vector3.INF:
			continue
		assert_eq(world.get_fog_state_at(PLAYER, target), FogGrid.STATE_UNEXPLORED, "corner target starts unexplored")
		rig.set_focus_immediate(target)
		rig._apply_transform()
		var screen: Vector2 = camera.unproject_position(target)
		assert_true(viewport_rect.has_point(screen), "corner target projects inside viewport")
		var feedback_log: Array[Dictionary] = []
		var on_feedback: Callable = func(message: String, is_error: bool) -> void:
			feedback_log.append({"message": message, "is_error": is_error})
		input.feedback.connect(on_feedback)
		input.handle_command(screen)
		if input.feedback.is_connected(on_feedback):
			input.feedback.disconnect(on_feedback)
		for entry: Dictionary in feedback_log:
			var text: String = str(entry.get("message", ""))
			assert_false(text.contains("hidden by fog of war"), "corner ground order not fog-rejected")
			assert_false(text.contains("outside the valley") or text.contains("outside the battlefield"), "corner ground order inside bounds accepted")
		assert_eq(worker.get_worker_task(), &"move", "worker ordered toward far corner")
		var ordered: Vector3 = worker.get_move_target()
		assert_true(Vector2(ordered.x - target.x, ordered.z - target.z).length() < 6.0, "corner move target near clicked point")
		var ticks: int = 0
		var own_culled: bool = false
		for i: int in range(700):
			rig.set_focus_immediate(Vector3(worker.global_position.x, 0.0, worker.global_position.z))
			rig._apply_transform()
			world.advance(0.1)
			ticks += 1
			if presenter.is_entity_hidden_by_fog(worker):
				own_culled = true
			if culler != null and culler.is_entity_culled(worker.entity_id):
				own_culled = true
			if i > 4 and worker.get_worker_task() != &"move":
				break
		assert_greater(float(ticks), 10.0, "corner travel took time")
		assert_false(own_culled, "own worker never fog-culled while crossing the map")
		assert_true(worker.get_visual_root().visible, "worker visuals still on at corner arrival")
		var end_dist: float = Vector2(worker.global_position.x - ordered.x, worker.global_position.z - ordered.z).length()
		assert_true(end_dist < 2.5, "worker reached far corner order (dist %.2f)" % end_dist)
		assert_greater(float(world.get_fog_state_at(PLAYER, target)), float(FogGrid.STATE_UNEXPLORED), "far corner target revealed")
		assert_true(world.is_position_explored_to(PLAYER, target), "far corner explored")
		assert_true(grid.get_explored_cell_count() > explored_before, "explored cells grew after corner order")
		explored_before = grid.get_explored_cell_count()
	assert_greater(float(fog.get_texture_rebuild_count()), float(rebuilds_before), "overlay texture rebuilt across corner exploration")
	var anchor_counts: Array[int] = _quadrant_counts(presenter.get_shown_scenery_group_anchors(), bounds)
	var shown_quadrants: int = 0
	for quadrant: int in range(4):
		if anchor_counts[quadrant] > 0:
			shown_quadrants += 1
	assert_greater(float(shown_quadrants), 1.0, "explored scenery drawn in multiple quadrants after corner travel")
	var static_fog_shown: int = 0
	var explored_static: int = 0
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.is_live_animal():
			continue
		if world.get_fog_state_at(PLAYER, node.global_position) != FogGrid.STATE_UNEXPLORED:
			explored_static += 1
			if not presenter.is_entity_hidden_by_fog(node) and bool(culler.get_entity_filter().call(node)):
				static_fog_shown += 1
	assert_eq(static_fog_shown, explored_static, "fog filter keeps every explored static resource node rendered")
	assert_greater(float(explored_static), 10.0, "exploration revealed static resources across the map")
