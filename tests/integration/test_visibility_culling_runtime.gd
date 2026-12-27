extends "res://tests/framework/test_case.gd"
## Headless integration tests for VisibilityCullingController on the real
## SkirmishWorld + TestValley map. Verifies that off-screen visuals (entity
## VisualRoot, selection rings, forest zones, distant MultiMesh scenery and the
## animation/VFX hooks) are culled while authoritative simulation continues
## exactly as in a control world without any culler.

const PLAYER: int = 1
const ENEMY: int = 2
const MAP_SCENE_PATH: String = "res://scenes/maps/test_valley.tscn"
const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const DEFAULT_CAM_OFFSET: Vector3 = Vector3(0.0, 24.0, 18.0)
## Camera parked at the far corner looking outward: spawn-side objects are off-screen.
const OUTWARD_CAM_OFFSET: Vector3 = Vector3(0.0, 24.0, -18.0)
const CAM_FOV: float = 45.0
const CAM_NEAR: float = 0.2
const CAM_FAR: float = 150.0

var _world_serial: int = 0
var _last_map: TestValleyMap = null


func _create_world() -> SkirmishWorld:
	var map_scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	_world_serial += 1
	world.name = "CullingWorld_%d" % _world_serial
	add_root_node(world)
	world.configure(map)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	_last_map = map
	return world


func _make_camera(focus: Vector3, offset: Vector3 = DEFAULT_CAM_OFFSET) -> Camera3D:
	var camera := Camera3D.new()
	camera.fov = CAM_FOV
	camera.near = CAM_NEAR
	camera.far = CAM_FAR
	camera.current = true
	add_root_node(camera)
	_focus_camera(camera, focus, offset)
	return camera


func _focus_camera(camera: Camera3D, focus: Vector3, offset: Vector3 = DEFAULT_CAM_OFFSET) -> void:
	camera.position = focus + offset
	camera.look_at(focus + Vector3(0.0, 1.0, 0.0), Vector3.UP)


func _make_culler(camera: Camera3D, world: Node3D, map: Node3D = null) -> VisibilityCullingController:
	var culler := VisibilityCullingController.new()
	culler.name = "VisibilityCulling"
	add_root_node(culler)
	culler.set_auto_process(false)
	culler.configure(camera, world, map)
	return culler


func _make_animations(world: SkirmishWorld) -> SkirmishAnimationController:
	var controller := SkirmishAnimationController.new()
	controller.name = "SkirmishAnimations"
	controller.set_auto_process(false)
	add_root_node(controller)
	controller.configure(world)
	return controller


func _make_vfx(world: SkirmishWorld) -> BattlefieldVfxController:
	var vfx := BattlefieldVfxController.new()
	vfx.name = "BattlefieldVfx"
	vfx.set_auto_process(false)
	add_root_node(vfx)
	vfx.configure(world)
	return vfx


func _ground(map: TestValleyMap, x: float, z: float) -> Vector3:
	return Vector3(x, map.get_ground_height(Vector3(x, 0.0, z)), z)


func _anchor(entity: Node3D) -> Vector3:
	return entity.global_position + Vector3(0.0, 1.4, 0.0)


func _workers(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker():
			result.append(unit)
	return result


func _soldiers(world: SkirmishWorld, player_id: int = PLAYER) -> Array[SkirmishUnitEntity]:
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


func _sorted_resource_nodes(world: SkirmishWorld, kind: StringName) -> Array[ResourceNodeEntity]:
	var nodes: Array[ResourceNodeEntity] = []
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.is_alive() and node.resource_kind == kind:
			nodes.append(node)
	nodes.sort_custom(func(a: ResourceNodeEntity, b: ResourceNodeEntity) -> bool:
		return a.entity_id < b.entity_id
	)
	return nodes


func _camera_focus(world: SkirmishWorld) -> Vector3:
	var camp: BuildingEntity = _town_center(world, PLAYER)
	if camp != null and is_instance_valid(camp):
		return camp.global_position
	var buildings: Array[BuildingEntity] = world.get_buildings(PLAYER)
	if not buildings.is_empty():
		return buildings[0].global_position
	return Vector3.ZERO


func _steps(
	count: int,
	step: float,
	world: SkirmishWorld,
	culler: VisibilityCullingController = null,
	animations: SkirmishAnimationController = null,
	vfx: BattlefieldVfxController = null
) -> void:
	for _index: int in range(count):
		world.advance(step)
		if animations != null:
			animations.advance(step)
		if vfx != null:
			vfx.advance(step)
		if culler != null:
			culler.update_now()


func _visible_tree(node: Node3D) -> bool:
	return node.visible and node.is_visible_in_tree()


# --- Entity culling with real world -------------------------------------------

func test_offscreen_units_hidden_while_spawn_units_visible_and_pan_reveals() -> void:
	var world: SkirmishWorld = await _create_world()
	var map: TestValleyMap = _last_map
	var focus: Vector3 = _camera_focus(world)
	var camera: Camera3D = _make_camera(focus)
	var culler: VisibilityCullingController = _make_culler(camera, world, map)
	var on_screen: Array[SkirmishUnitEntity] = _workers(world, PLAYER)
	var player_militia: SkirmishUnitEntity = _soldiers(world, PLAYER)[0]
	on_screen.append(player_militia)
	var enemy_militia: SkirmishUnitEntity = _soldiers(world, ENEMY)[0]
	var enemy_worker: SkirmishUnitEntity = _workers(world, ENEMY)[0]
	var far_spot: Vector3 = _ground(map, 18.0, 15.0)
	var far_worker_spot: Vector3 = _ground(map, 16.0, 16.0)
	enemy_militia.global_position = far_spot
	enemy_worker.global_position = far_worker_spot
	for unit: SkirmishUnitEntity in on_screen:
		assert_true(culler.is_position_visible(_anchor(unit), 2.0), "fixture on-screen unit visible")
	assert_false(culler.is_position_visible(_anchor(enemy_militia), 2.0), "fixture far position off-screen")
	assert_false(culler.is_position_visible(_anchor(enemy_worker), 2.0), "fixture far worker position off-screen")
	var enemy_pos_before: Vector3 = enemy_militia.global_position
	var enemy_health_before: float = enemy_militia.get_health()
	var enemy_id_before: int = enemy_militia.entity_id
	culler.update_now()
	assert_eq(culler.get_tracked_count(), world.get_selectables().size(), "tracks every selectable")
	assert_eq(culler.get_visible_count() + culler.get_culled_count(), culler.get_tracked_count())
	for unit: SkirmishUnitEntity in on_screen:
		assert_false(culler.is_entity_culled(unit.entity_id), "on-screen unit not culled")
		assert_true(_visible_tree(unit.get_visual_root()), "on-screen VisualRoot stays visible")
	assert_true(culler.is_entity_culled(enemy_militia.entity_id), "off-screen enemy militia culled")
	assert_true(culler.is_entity_culled(enemy_worker.entity_id), "off-screen enemy worker culled")
	assert_false(enemy_militia.get_visual_root().visible, "culled VisualRoot flag false")
	assert_false(enemy_militia.get_visual_root().is_visible_in_tree(), "culled VisualRoot not visible in tree")
	assert_false(enemy_worker.get_visual_root().is_visible_in_tree())
	assert_true(culler.get_culled_ids().has(enemy_id_before))
	assert_true(culler.get_culled_count() >= 2)
	# Presentation-only: culling never mutates transforms, health or ids.
	assert_eq(enemy_militia.global_position, enemy_pos_before, "culling leaves transform untouched")
	assert_almost_eq(enemy_militia.get_health(), enemy_health_before, 0.0001, "culling leaves health untouched")
	assert_eq(enemy_militia.entity_id, enemy_id_before)
	assert_true(world.get_selectables().has(enemy_militia), "entity stays a selectable")
	# Pan the camera to the far corner looking outward: the culled unit becomes
	# visible while the spawn-side units leave the view.
	_focus_camera(camera, far_spot, OUTWARD_CAM_OFFSET)
	culler.update_now()
	assert_false(culler.is_entity_culled(enemy_militia.entity_id), "panned camera reveals enemy militia")
	assert_true(_visible_tree(enemy_militia.get_visual_root()), "revealed VisualRoot visible in tree")
	assert_true(culler.is_entity_culled(player_militia.entity_id), "spawn unit now off-screen is culled")
	assert_false(player_militia.get_visual_root().is_visible_in_tree())
	assert_eq(enemy_militia.global_position, enemy_pos_before, "revealed position unchanged")


func test_offscreen_unit_continues_moving_and_selected_ring_returns_on_reveal() -> void:
	var world: SkirmishWorld = await _create_world()
	var map: TestValleyMap = _last_map
	var focus: Vector3 = _camera_focus(world)
	var camera: Camera3D = _make_camera(focus)
	var culler: VisibilityCullingController = _make_culler(camera, world, map)
	var militia: SkirmishUnitEntity = _soldiers(world, PLAYER)[0]
	militia.set_selected(true)
	var indicator: Node3D = militia.get_node("SelectionIndicator") as Node3D
	assert_true(indicator != null and indicator.visible, "selected ring visible before culling")
	culler.update_now()
	assert_false(culler.is_entity_culled(militia.entity_id))
	var start_pos: Vector3 = militia.global_position
	var destination: Vector3 = _ground(map, 18.0, 15.0)
	assert_true(world.request_move(PLAYER, [militia.entity_id], destination), "move order accepted")
	var culled_seen: bool = false
	var culled_pos_a: Vector3 = Vector3.ZERO
	var moved_while_culled: float = 0.0
	for _i: int in range(400):
		_steps(1, 0.1, world, culler)
		if culler.is_entity_culled(militia.entity_id):
			if not culled_seen:
				culled_seen = true
				culled_pos_a = militia.global_position
				assert_false(militia.get_visual_root().is_visible_in_tree(), "VisualRoot hidden while culled")
				assert_false(indicator.visible, "selected ring hidden while culled")
			else:
				moved_while_culled = maxf(moved_while_culled, militia.global_position.distance_to(culled_pos_a))
				assert_false(indicator.visible, "ring stays hidden while culled")
				assert_true(militia.is_selected(), "selection state preserved while culled")
			if militia.global_position.distance_to(destination) < 0.35:
				break
		elif culled_seen:
			break
	assert_true(culled_seen, "unit walked out of the frustum and became culled")
	assert_greater(moved_while_culled, 0.5, "unit kept moving while VisualRoot was hidden")
	assert_true(militia.global_position.distance_to(start_pos) > 8.0, "unit travelled far off-screen")
	assert_true(militia.is_selected(), "selection never changed by culling")
	assert_true(world.get_selectables().has(militia), "culled unit remains selectable")
	# Pan to the culled unit: ring and visuals return at the authoritative position.
	_focus_camera(camera, militia.global_position)
	culler.update_now()
	assert_false(culler.is_entity_culled(militia.entity_id), "unit revealed after pan")
	assert_true(_visible_tree(militia.get_visual_root()), "VisualRoot visible again")
	assert_true(indicator.visible, "selected ring restored after pan")
	assert_true(militia.is_selected(), "still selected")
	_steps(3, 0.1, world, culler)
	assert_false(culler.is_entity_culled(militia.entity_id), "revealed unit keeps simulating on-screen")


# --- Control-world parity -------------------------------------------------------

## Deterministic far-corner spot used when the authored layout keeps every
## standing tree inside the camp-side view (mirrors the unit teleports below).
const OFFSCREEN_HARVEST_SPOT: Vector2 = Vector2(19.0, 16.0)


func _first_offscreen_wood_node(
	world: SkirmishWorld,
	culler: VisibilityCullingController,
	map: TestValleyMap
) -> ResourceNodeEntity:
	var trees: Array[ResourceNodeEntity] = _sorted_resource_nodes(world, &"tree")
	for node: ResourceNodeEntity in trees:
		if node.is_fellable() and not culler.is_position_visible(_anchor(node), 4.5):
			return node
	if trees.is_empty():
		return null
	var relocated: ResourceNodeEntity = trees[0]
	relocated.global_position = _ground(map, OFFSCREEN_HARVEST_SPOT.x, OFFSCREEN_HARVEST_SPOT.y)
	relocated.set_home_position(relocated.global_position)
	return relocated


func _setup_offscreen_scenario(world: SkirmishWorld, map: TestValleyMap, wood_node: ResourceNodeEntity) -> Dictionary:
	var gather_worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	var player_militia: SkirmishUnitEntity = _soldiers(world, PLAYER)[0]
	var enemy_militia: SkirmishUnitEntity = _soldiers(world, ENEMY)[0]
	gather_worker.global_position = wood_node.global_position + Vector3(2.0, 0.0, 0.0)
	var fight_a: Vector3 = _ground(map, 16.0, 16.0)
	var fight_b: Vector3 = _ground(map, 17.5, 16.0)
	player_militia.global_position = fight_a
	enemy_militia.global_position = fight_b
	var gather_ok: bool = world.request_gather(PLAYER, [gather_worker.entity_id], wood_node.entity_id)
	var attack_ok: bool = world.request_attack(PLAYER, [player_militia.entity_id], enemy_militia.entity_id)
	return {
		"gather_worker": gather_worker,
		"player_militia": player_militia,
		"enemy_militia": enemy_militia,
		"gather_ok": gather_ok,
		"attack_ok": attack_ok,
	}


func _unit_snapshot(world: SkirmishWorld) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for player_id: int in [PLAYER, ENEMY]:
		var units: Array[SkirmishUnitEntity] = world.get_units(player_id)
		units.sort_custom(func(a: SkirmishUnitEntity, b: SkirmishUnitEntity) -> bool:
			return a.entity_id < b.entity_id
		)
		for unit: SkirmishUnitEntity in units:
			rows.append({
				"id": unit.entity_id,
				"pos": unit.global_position,
				"health": unit.get_health(),
				"task": unit.get_worker_task(),
				"carried": unit.get_carried_amount(),
				"selected": unit.is_selected(),
			})
	return rows


func test_control_world_parity_offscreen_gather_and_combat_identical() -> void:
	var world_a: SkirmishWorld = await _create_world()
	var map_a: TestValleyMap = _last_map
	var world_b: SkirmishWorld = await _create_world()
	var map_b: TestValleyMap = _last_map
	var camera: Camera3D = _make_camera(_camera_focus(world_a))
	var culler: VisibilityCullingController = _make_culler(camera, world_a, map_a)
	culler.update_now()
	var wood_node: ResourceNodeEntity = _first_offscreen_wood_node(world_a, culler, map_a)
	assert_not_null(wood_node, "found an off-screen standing wood node")
	if wood_node == null:
		return
	assert_false(culler.is_position_visible(_anchor(wood_node), 4.5), "wood node starts off-screen")
	var node_b: ResourceNodeEntity = world_b.get_resource_node_by_id(wood_node.entity_id)
	assert_not_null(node_b)
	if node_b == null:
		return
	node_b.global_position = wood_node.global_position
	node_b.set_home_position(wood_node.get_home_position())
	var scenario_a: Dictionary = _setup_offscreen_scenario(world_a, map_a, wood_node)
	var scenario_b: Dictionary = _setup_offscreen_scenario(world_b, map_b, node_b)
	assert_true(bool(scenario_a["gather_ok"]), "gather order accepted")
	assert_true(bool(scenario_a["attack_ok"]), "attack order accepted")
	assert_true(bool(scenario_b["gather_ok"]) and bool(scenario_b["attack_ok"]))
	var enemy_a: SkirmishUnitEntity = scenario_a["enemy_militia"] as SkirmishUnitEntity
	var enemy_b: SkirmishUnitEntity = scenario_b["enemy_militia"] as SkirmishUnitEntity
	var worker_a: SkirmishUnitEntity = scenario_a["gather_worker"] as SkirmishUnitEntity
	var worker_b: SkirmishUnitEntity = scenario_b["gather_worker"] as SkirmishUnitEntity
	var player_a: SkirmishUnitEntity = scenario_a["player_militia"] as SkirmishUnitEntity
	assert_false(culler.is_position_visible(_anchor(enemy_a), 3.0), "enemy fighter off-screen")
	assert_false(culler.is_position_visible(_anchor(worker_a), 3.0), "gatherer off-screen")
	var enemy_health_start: float = enemy_a.get_health()
	var wood_start: int = int(world_a.get_player_resources(PLAYER)["wood"])
	var culled_steps: int = 0
	var gathered_or_delivered: bool = false
	# Standing trees must first be chopped down into a log pile and only then
	# yield wood, so the run lasts until both the off-screen fight resolves and
	# the off-screen chopper carries wood (previously 6 s was enough to gather).
	for _i: int in range(400):
		world_a.advance(0.05)
		world_b.advance(0.05)
		culler.update_now()
		if culler.is_entity_culled(enemy_a.entity_id) and culler.is_entity_culled(player_a.entity_id) \
				and culler.is_entity_culled(worker_a.entity_id):
			culled_steps += 1
		gathered_or_delivered = worker_a.get_carried_amount() > 0 \
				or int(world_a.get_player_resources(PLAYER)["wood"]) != wood_start
		if not enemy_a.is_alive() and gathered_or_delivered:
			break
	assert_greater(float(culled_steps), 20.0, "off-screen actors stayed culled across simulation")
	assert_eq(enemy_a.is_alive(), enemy_b.is_alive(), "fighter alive state identical in both worlds")
	assert_true(enemy_a.get_health() < enemy_health_start, "off-screen combat dealt damage while culled")
	assert_false(player_a.get_visual_root().visible, "fighter VisualRoot hidden while fighting off-screen")
	assert_false(worker_a.get_visual_root().visible, "gatherer VisualRoot hidden while gathering off-screen")
	assert_true(worker_a.get_worker_task() == &"gather" or worker_a.get_worker_task() == &"deliver", "worker still gathering/delivering")
	assert_true(gathered_or_delivered, "off-screen gathering progressed (chopped and collected wood)")
	var rows_a: Array[Dictionary] = _unit_snapshot(world_a)
	var rows_b: Array[Dictionary] = _unit_snapshot(world_b)
	assert_eq(rows_a.size(), rows_b.size(), "same unit count in both worlds")
	for index: int in range(mini(rows_a.size(), rows_b.size())):
		var row_a: Dictionary = rows_a[index]
		var row_b: Dictionary = rows_b[index]
		assert_eq(int(row_a["id"]), int(row_b["id"]), "same entity order")
		var pos_a: Vector3 = row_a["pos"] as Vector3
		var pos_b: Vector3 = row_b["pos"] as Vector3
		assert_almost_eq(pos_a.x, pos_b.x, 0.0001, "identical x for unit %d" % int(row_a["id"]))
		assert_almost_eq(pos_a.y, pos_b.y, 0.0001, "identical y for unit %d" % int(row_a["id"]))
		assert_almost_eq(pos_a.z, pos_b.z, 0.0001, "identical z for unit %d" % int(row_a["id"]))
		assert_almost_eq(float(row_a["health"]), float(row_b["health"]), 0.0001, "identical health")
		assert_eq(row_a["task"], row_b["task"], "identical task")
		assert_eq(int(row_a["carried"]), int(row_b["carried"]), "identical carried amount")
		assert_eq(bool(row_a["selected"]), bool(row_b["selected"]))
	assert_eq(
		world_a.get_player_resources(PLAYER).keys(), world_b.get_player_resources(PLAYER).keys(),
		"same resource keys"
	)
	for key: Variant in world_a.get_player_resources(PLAYER).keys():
		assert_eq(
			int(world_a.get_player_resources(PLAYER)[key]), int(world_b.get_player_resources(PLAYER)[key]),
			"identical resource %s" % str(key)
		)
	assert_eq(world_a.get_population(PLAYER), world_b.get_population(PLAYER), "identical population")


# --- Animation hook -------------------------------------------------------------

func test_animation_hook_freezes_culled_animator_and_resumes_without_catchup() -> void:
	var world: SkirmishWorld = await _create_world()
	var map: TestValleyMap = _last_map
	var focus: Vector3 = _camera_focus(world)
	var camera: Camera3D = _make_camera(focus)
	var culler: VisibilityCullingController = _make_culler(camera, world, map)
	var animations: SkirmishAnimationController = _make_animations(world)
	assert_false(animations.has_visibility_provider(), "provider unset by default")
	animations.set_visibility_provider(culler.is_position_visible)
	assert_true(animations.has_visibility_provider(), "provider accepted by animation controller")
	var worker: SkirmishUnitEntity = _workers(world, PLAYER)[0]
	var destination: Vector3 = _ground(map, 0.0, 6.0)
	assert_true(culler.is_position_visible(_anchor(worker), 2.0), "worker starts on-screen")
	assert_true(world.request_move(PLAYER, [worker.entity_id], destination), "move order accepted")
	_steps(3, 0.1, world, culler, animations)
	var animator: ProceduralAnimator = animations.get_animator_for(worker.entity_id)
	assert_not_null(animator, "animator attached")
	if animator == null:
		return
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.MOVE, "on-screen worker animates MOVE")
	assert_greater(animator.get_mode_time(), 0.05, "animator advanced while visible")
	var pose_before: Vector3 = animator.get_root_position_offset()
	# Camera pans to the far corner looking outward: the moving worker is culled.
	# Focus well past the camp-side edge: the culler keeps a conservative
	# bounding sphere (radius 3.28 m + 2.5 m margin) around every unit, so the
	# outward corner must leave clear room for it to count as off-screen.
	_focus_camera(camera, _ground(map, 22.0, 18.0), OUTWARD_CAM_OFFSET)
	culler.update_now()
	assert_true(culler.is_entity_culled(worker.entity_id), "worker culled after camera pan")
	assert_false(worker.get_visual_root().visible, "culled worker VisualRoot hidden")
	var frozen_mode: int = animator.get_mode()
	var frozen_time: float = animator.get_mode_time()
	var frozen_root: Vector3 = animator.get_root_position_offset()
	var frozen_arm: Vector3 = animator.get_limb_rotation_offset(&"arm_r")
	var pos_a: Vector3 = worker.global_position
	_steps(6, 0.1, world, culler, animations)
	assert_true(worker.global_position.distance_to(pos_a) > 0.1, "world simulation kept moving culled worker")
	assert_eq(animator.get_mode(), frozen_mode, "mode frozen while culled")
	assert_almost_eq(animator.get_mode_time(), frozen_time, 0.0001, "mode_time frozen while culled")
	assert_eq(animator.get_root_position_offset(), frozen_root, "root pose frozen while culled")
	assert_eq(animator.get_limb_rotation_offset(&"arm_r"), frozen_arm, "limb pose frozen while culled")
	assert_true(animations.get_tracked_ids().has(worker.entity_id), "record stays tracked while culled")
	# Reveal while still moving: resumes from current pose with exactly one step.
	_focus_camera(camera, worker.global_position)
	culler.update_now()
	assert_false(culler.is_entity_culled(worker.entity_id), "worker visible again")
	animations.advance(0.1)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.MOVE, "still MOVE")
	assert_almost_eq(animator.get_mode_time(), frozen_time + 0.1, 0.02, "single step resume, no catch-up jump")
	assert_true(animator.get_root_position_offset() != frozen_root or animator.get_root_rotation_offset() != Vector3.ZERO,
		"pose updates again after reveal")
	assert_true(pose_before != Vector3.ZERO or animator.is_animating(), "animator animating while visible")
	# Cull again, change the world task while hidden: mode switch waits for reveal.
	_focus_camera(camera, _ground(map, 22.0, 18.0), OUTWARD_CAM_OFFSET)
	culler.update_now()
	assert_true(culler.is_entity_culled(worker.entity_id),
		"worker culled again at %s (visible query=%s)" % [
			str(worker.global_position), str(culler.is_position_visible(_anchor(worker), 2.0))])
	var mode_before_stop: int = animator.get_mode()
	var time_before_stop: float = animator.get_mode_time()
	assert_true(world.request_stop(PLAYER, [worker.entity_id]), "stop order accepted")
	_steps(3, 0.1, world, culler, animations)
	assert_eq(worker.get_worker_task(), &"idle", "world task changed while culled")
	assert_eq(animator.get_mode(), mode_before_stop, "mode transition deferred while culled")
	assert_almost_eq(animator.get_mode_time(), time_before_stop, 0.0001, "still frozen while culled")
	_focus_camera(camera, worker.global_position)
	culler.update_now()
	animations.advance(0.1)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.IDLE, "mode transition applied when visible again")
	assert_less_equal(animator.get_mode_time(), 0.11, "no accumulated delta after reveal")
	# Provider unset restores the original behavior: animators advance even if hidden.
	animations.clear_visibility_provider()
	assert_false(animations.has_visibility_provider())
	_focus_camera(camera, _ground(map, 22.0, 18.0), OUTWARD_CAM_OFFSET)
	culler.update_now()
	assert_true(culler.is_entity_culled(worker.entity_id), "worker hidden by culler")
	var time_unhooked: float = animator.get_mode_time()
	animations.advance(0.1)
	assert_almost_eq(animator.get_mode_time(), time_unhooked + 0.1, 0.0001, "default unset provider advances normally")


# --- Production while culled ------------------------------------------------------

func test_offscreen_building_production_continues_while_culled() -> void:
	var world: SkirmishWorld = await _create_world()
	var map: TestValleyMap = _last_map
	var focus: Vector3 = _camera_focus(world)
	var camera: Camera3D = _make_camera(focus)
	var culler: VisibilityCullingController = _make_culler(camera, world, map)
	var animations: SkirmishAnimationController = _make_animations(world)
	animations.set_visibility_provider(culler.is_position_visible)
	var camp: BuildingEntity = _town_center(world, PLAYER)
	assert_not_null(camp, "player town center exists")
	if camp == null:
		return
	var far_spot: Vector3 = _ground(map, 18.0, 15.0)
	camp.global_position = far_spot
	var units_before: int = world.get_units(PLAYER).size()
	var pop_before: int = int(world.get_population(PLAYER)["used"])
	var wood_before: int = int(world.get_player_resources(PLAYER)["wood"])
	culler.update_now()
	assert_true(culler.is_entity_culled(camp.entity_id), "off-screen town center culled")
	assert_false(camp.get_visual_root().is_visible_in_tree(), "town center VisualRoot hidden")
	var train_result: Dictionary = world.request_train(PLAYER, camp.entity_id, &"unit.worker")
	assert_true(bool(train_result["ok"]), "train request accepted while building is culled")
	var produced: Array[SkirmishUnitEntity] = []
	var on_trained: Callable = func(unit: SkirmishUnitEntity) -> void:
		produced.append(unit)
	world.unit_trained.connect(on_trained)
	var culled_ticks: int = 0
	for _i: int in range(240):
		world.advance(0.1)
		animations.advance(0.1)
		culler.update_now()
		if culler.is_entity_culled(camp.entity_id):
			culled_ticks += 1
		if not produced.is_empty():
			break
	if world.unit_trained.is_connected(on_trained):
		world.unit_trained.disconnect(on_trained)
	assert_greater(float(culled_ticks), 5.0, "production ran while the building stayed culled")
	assert_false(produced.is_empty(), "unit finished training off-screen")
	if produced.is_empty():
		return
	var trained: SkirmishUnitEntity = produced[0]
	assert_eq(world.get_units(PLAYER).size(), units_before + 1, "new unit registered in world")
	assert_eq(int(world.get_population(PLAYER)["used"]), pop_before + 1, "population updated off-screen")
	assert_true(trained.is_alive(), "trained unit alive")
	assert_true(int(world.get_player_resources(PLAYER)["wood"]) < wood_before, "training cost deducted")
	culler.update_now()
	assert_true(culler.is_entity_culled(trained.entity_id), "unit spawned off-screen is culled")
	assert_false(trained.get_visual_root().is_visible_in_tree(), "new off-screen unit VisualRoot hidden immediately")
	# Pan to the off-screen camp: building and fresh unit become visible with real state.
	_focus_camera(camera, far_spot)
	culler.update_now()
	assert_false(culler.is_entity_culled(camp.entity_id), "campfire visible after pan")
	assert_true(_visible_tree(camp.get_visual_root()), "campfire VisualRoot restored")
	assert_false(culler.is_entity_culled(trained.entity_id), "trained unit visible after pan")
	assert_true(_visible_tree(trained.get_visual_root()), "trained unit VisualRoot visible")
	assert_true(world.get_units(PLAYER).has(trained))


# --- VFX hook -------------------------------------------------------------------

func test_vfx_hook_skips_offscreen_spawns_and_advances_existing_effects() -> void:
	var world: SkirmishWorld = await _create_world()
	var map: TestValleyMap = _last_map
	var focus: Vector3 = _camera_focus(world)
	var camera: Camera3D = _make_camera(focus)
	var culler: VisibilityCullingController = _make_culler(camera, world, map)
	var vfx: BattlefieldVfxController = _make_vfx(world)
	# Starters are Town Centers; spawn a forward Campfire beside it for embers.
	var starter_tc: BuildingEntity = _town_center(world, PLAYER)
	assert_not_null(starter_tc, "player town center exists")
	if starter_tc == null:
		return
	var campfire_pos: Vector3 = starter_tc.global_position + Vector3(5.0, 0.0, 2.0)
	campfire_pos.y = map.get_ground_height(campfire_pos)
	var player_camp: BuildingEntity = world._spawn_building(PLAYER, &"building.campfire", campfire_pos, true) as BuildingEntity
	assert_not_null(player_camp, "forward campfire spawned")
	if player_camp == null:
		return
	assert_false(vfx.has_visibility_provider(), "provider unset by default")
	vfx.set_visibility_provider(culler.is_position_visible)
	culler.update_now()
	for _i: int in range(14):
		vfx.advance(0.1)
		culler.update_now()
	var embers_visible: int = vfx.get_total_spawned(&"campfire_ember")
	assert_greater(float(embers_visible), 0.0, "on-screen campfire embers still spawn with hook set")
	# Off-screen only combat: both fighters are culled while they trade blows.
	var player_militia: SkirmishUnitEntity = _soldiers(world, PLAYER)[0]
	var enemy_militia: SkirmishUnitEntity = _soldiers(world, ENEMY)[0]
	var fight_a: Vector3 = _ground(map, 16.0, 16.0)
	var fight_b: Vector3 = _ground(map, 17.5, 16.0)
	player_militia.global_position = fight_a
	enemy_militia.global_position = fight_b
	assert_true(world.request_attack(PLAYER, [player_militia.entity_id], enemy_militia.entity_id), "attack order accepted")
	culler.update_now()
	assert_true(culler.is_entity_culled(player_militia.entity_id), "attacker off-screen")
	assert_true(culler.is_entity_culled(enemy_militia.entity_id), "defender off-screen")
	var sparks_before: int = vfx.get_total_spawned(&"hit_spark")
	var puffs_before: int = vfx.get_total_spawned(&"death_puff")
	var projectiles_before: int = vfx.get_total_spawned(&"projectile")
	var health_start: float = enemy_militia.get_health()
	var damage_ticks: int = 0
	for _i: int in range(100):
		world.advance(0.05)
		vfx.advance(0.05)
		culler.update_now()
		if culler.is_entity_culled(enemy_militia.entity_id) and culler.is_entity_culled(player_militia.entity_id):
			damage_ticks += 1
		if enemy_militia.get_health() < health_start - 0.5 or not enemy_militia.is_alive():
			break
	assert_greater(float(damage_ticks), 0.0, "combat stayed off-screen")
	assert_true(enemy_militia.get_health() < health_start or not enemy_militia.is_alive(), "off-screen combat damaged defender")
	assert_eq(vfx.get_total_spawned(&"hit_spark"), sparks_before, "no hit sparks spawned for culled combat")
	assert_eq(vfx.get_total_spawned(&"death_puff"), puffs_before, "no death puff spawned for culled entities")
	assert_eq(vfx.get_total_spawned(&"projectile"), projectiles_before, "no projectile spawned for culled combat")
	# Pan camera to the fight: now VFX spawns for the visible combat, while the
	# campfire (now off-screen) stops emitting and its existing embers fade out.
	var embers_before_pan: int = vfx.get_total_spawned(&"campfire_ember")
	_focus_camera(camera, fight_a, OUTWARD_CAM_OFFSET)
	culler.update_now()
	assert_true(culler.is_entity_culled(player_camp.entity_id), "campfire culled after pan")
	for _i: int in range(40):
		world.advance(0.05)
		vfx.advance(0.05)
		culler.update_now()
		if vfx.get_total_spawned(&"hit_spark") > sparks_before:
			break
	assert_true(
		vfx.get_total_spawned(&"hit_spark") > sparks_before
			or vfx.get_total_spawned(&"death_puff") > puffs_before,
		"visible combat spawns VFX again after camera pans to it"
	)
	assert_eq(vfx.get_total_spawned(&"campfire_ember"), embers_before_pan, "culled campfire stops spawning embers")
	for _i: int in range(8):
		vfx.advance(0.5)
	assert_eq(vfx.get_effect_count(), 0, "existing effects keep advancing and expire normally while culled")
	vfx.clear_visibility_provider()
	assert_false(vfx.has_visibility_provider())


# --- Environment volumes + MultiMesh ranges -------------------------------------

func test_forest_zones_culled_when_camera_looks_away_and_scenery_ranges_applied() -> void:
	var world: SkirmishWorld = await _create_world()
	var map: TestValleyMap = _last_map
	var camera: Camera3D = _make_camera(_camera_focus(world))
	var culler: VisibilityCullingController = _make_culler(camera, world, map)
	var zones: Array[Dictionary] = map.get_forest_zones()
	assert_greater(float(zones.size()), 0.0, "map has forest zones")
	assert_eq(culler.get_volume_count(), zones.size(), "one culling volume per forest zone")
	# Frame each forest zone directly (zones spread across the whole 64x58 map).
	for index: int in range(zones.size()):
		var zone_center: Vector2 = zones[index]["center"] as Vector2
		_focus_camera(camera, _ground(map, zone_center.x, zone_center.y))
		culler.update_now()
		var framed_zone: Node3D = map.get_node("Forests/Forest_%d" % index) as Node3D
		assert_true(framed_zone.visible, "zone %d visible when camera frames it" % index)
	# Look away from the map (camera parked past the +Z edge pointing outward): zones hidden.
	camera.position = Vector3(0.0, 24.0, 60.0)
	camera.look_at(Vector3(0.0, 6.0, 90.0), Vector3.UP)
	culler.update_now()
	assert_eq(culler.get_culled_volume_count(), zones.size(), "every forest zone culled when looking away")
	for index: int in range(zones.size()):
		var zone_node: Node3D = map.get_node("Forests/Forest_%d" % index) as Node3D
		assert_false(zone_node.visible, "zone %d container hidden when off-screen" % index)
	# Pan back to each zone: zone containers restored.
	for index: int in range(zones.size()):
		var zone_center_back: Vector2 = zones[index]["center"] as Vector2
		_focus_camera(camera, _ground(map, zone_center_back.x, zone_center_back.y))
		culler.update_now()
		var restored_zone: Node3D = map.get_node("Forests/Forest_%d" % index) as Node3D
		assert_true(restored_zone.visible, "zone %d restored when panned back" % index)
	# Runtime MultiMesh distance cutoffs (no env file edits).
	assert_null(map.get_node_or_null("Dressing/GrassMultiMesh"), "removed default grass layer absent")
	assert_null(map.get_node_or_null("BiomeDressing/GrassTuftsMultiMesh"), "removed biome grass layer absent")
	assert_null(map.get_node_or_null("BiomeDressing/DuneGrassMultiMesh"), "removed dune grass layer absent")
	# Ranges clear the RTS camera max_distance (60 m) so max-zoom cover remains visible.
	var expected_ranges: Dictionary = {
		"Dressing/FlowerMultiMesh": 90.0,
		"Dressing/PebbleMultiMesh": 90.0,
		"Dressing/BushMultiMesh": 95.0,
		"Dressing/EdgePineMultiMesh": 110.0,
	}
	for path: String in expected_ranges.keys():
		var mm: MultiMeshInstance3D = map.get_node_or_null(path) as MultiMeshInstance3D
		assert_not_null(mm, "scenery MultiMesh %s exists" % path)
		if mm == null:
			continue
		assert_almost_eq(mm.visibility_range_end, float(expected_ranges[path]), 0.001, "%s range end" % path)
		assert_almost_eq(mm.visibility_range_end_margin, 2.0, 0.001, "%s range margin" % path)
	var allowed_names: Array[String] = []
	for path: String in expected_ranges.keys():
		allowed_names.append(path.get_file())
	for node: Node in map.find_children("*", "MultiMeshInstance3D", true, false):
		var mm: MultiMeshInstance3D = node as MultiMeshInstance3D
		if mm != null and not allowed_names.has(String(mm.name)):
			assert_less_equal(mm.visibility_range_end, 0.0, "unrelated MultiMesh %s untouched" % mm.name)


# --- SkirmishMatch wiring -------------------------------------------------------

func test_skirmish_match_culler_is_wired_and_culls_while_simulating() -> void:
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	assert_not_null(packed, "skirmish match scene loads")
	if packed == null:
		return
	var match_scene: Node = packed.instantiate()
	add_root_node(match_scene)
	await wait_physics_frames(3)
	assert_true(match_scene.has_method("get_visibility_culler"), "SkirmishMatch exposes get_visibility_culler()")
	if not match_scene.has_method("get_visibility_culler"):
		return
	var culler: VisibilityCullingController = match_scene.call("get_visibility_culler") as VisibilityCullingController
	assert_not_null(culler, "SkirmishMatch exposes get_visibility_culler()")
	if culler == null:
		return
	var world: SkirmishWorld = match_scene.call("get_world") as SkirmishWorld
	var map: TestValleyMap = match_scene.call("get_map") as TestValleyMap
	var rig: RtsCameraController = match_scene.call("get_camera_rig") as RtsCameraController
	var animations: SkirmishAnimationController = match_scene.call("get_animation_controller") as SkirmishAnimationController
	var vfx: BattlefieldVfxController = match_scene.call("get_vfx_controller") as BattlefieldVfxController
	assert_not_null(world)
	assert_not_null(rig)
	assert_not_null(animations)
	assert_not_null(vfx)
	if world == null or rig == null or animations == null or vfx == null:
		return
	world.set_ai_enabled(false)
	world.set_physics_process(false)
	# Fog of war is its own visibility layer (see fog presentation tests);
	# disable it here so the camera frustum is the only culling input.
	world.set_match_options({"fog_of_war_enabled": false})
	culler.set_auto_process(false)
	animations.set_auto_process(false)
	vfx.set_auto_process(false)
	assert_true(culler.is_auto_processing() == false)
	assert_eq(culler.get_world(), world, "culler bound to the match world")
	assert_eq(culler.get_map(), map, "culler bound to the match map")
	assert_true(animations.has_visibility_provider(), "animation hook wired by SkirmishMatch")
	assert_true(vfx.has_visibility_provider(), "VFX hook wired by SkirmishMatch")
	assert_true(culler.get_parent() == match_scene, "culler is a child of the match")
	assert_eq(culler.get_volume_count(), map.get_forest_zones().size(), "forest volumes auto-registered")
	# Own unit: the match runs with fog of war, so an enemy outside vision would
	# stay hidden by the fog visibility filter even after the camera pans to it.
	var enemy_militia: SkirmishUnitEntity = _soldiers(world, PLAYER)[0]
	var far_spot: Vector3 = _ground(map, 18.0, 15.0)
	enemy_militia.global_position = far_spot
	assert_true(world.request_move(PLAYER, [enemy_militia.entity_id], _ground(map, 6.0, 15.0)), "move order accepted")
	culler.update_now()
	assert_true(culler.is_entity_culled(enemy_militia.entity_id), "far unit culled by match culler")
	assert_false(enemy_militia.get_visual_root().is_visible_in_tree(), "far VisualRoot hidden")
	var animator: ProceduralAnimator = animations.get_animator_for(enemy_militia.entity_id)
	assert_not_null(animator, "animator tracked for far unit")
	if animator == null:
		return
	var frozen_time: float = animator.get_mode_time()
	var start_pos: Vector3 = enemy_militia.global_position
	_steps(10, 0.1, world, culler, animations, vfx)
	assert_true(culler.is_entity_culled(enemy_militia.entity_id), "unit stays culled while moving off-screen")
	assert_true(enemy_militia.global_position.distance_to(start_pos) > 0.15, "culled unit still simulates")
	assert_almost_eq(animator.get_mode_time(), frozen_time, 0.0001, "culled animator frozen via match hook")
	rig.set_focus_immediate(enemy_militia.global_position)
	culler.update_now()
	assert_false(culler.is_entity_culled(enemy_militia.entity_id), "RTS camera pan reveals the unit")
	assert_true(_visible_tree(enemy_militia.get_visual_root()), "VisualRoot restored after RTS pan")
	animations.advance(0.1)
	assert_eq(animator.get_mode(), ProceduralAnimator.Mode.MOVE, "animator resumes in the current world mode")
	assert_almost_eq(animator.get_mode_time(), 0.1, 0.03, "resumed animator advances from current pose")
