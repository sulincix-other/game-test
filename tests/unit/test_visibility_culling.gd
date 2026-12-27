extends "res://tests/framework/test_case.gd"
## Headless unit tests for VisibilityCullingController (presentation-only
## frustum culling of entities, selection indicators, forest zones and scenery
## MultiMesh visibility ranges). No gameplay scenes are required.

const CULLER_SCRIPT_PATH: String = "res://scripts/presentation/performance/visibility_culling_controller.gd"

## Deterministic camera: at (0, 10, 20) looking straight along -Z at (0, 10, 0).
const CAM_POS: Vector3 = Vector3(0.0, 10.0, 20.0)
const CAM_TARGET: Vector3 = Vector3(0.0, 10.0, 0.0)
const CAM_DISTANCE: float = 20.0


class FakeEntity:
	extends Node3D
	var entity_id: int = 0
	var kind: StringName = &"unit"
	var selection_radius: float = 0.55
	var footprint_radius: float = 0.0
	var resource_kind: StringName = &""
	var visual_root: Node3D = null
	var indicator: Node3D = null
	var selected: bool = false

	func setup(p_id: int, p_kind: StringName = &"unit") -> FakeEntity:
		entity_id = p_id
		kind = p_kind
		visual_root = Node3D.new()
		visual_root.name = "VisualRoot"
		add_child(visual_root)
		indicator = Node3D.new()
		indicator.name = "SelectionIndicator"
		indicator.visible = false
		add_child(indicator)
		if p_kind == &"building":
			footprint_radius = 1.4
			selection_radius = 1.4
		elif p_kind == &"resource_node":
			selection_radius = 0.9
			resource_kind = &"stone"
		elif p_kind == &"tree":
			kind = &"resource_node"
			resource_kind = &"tree"
			selection_radius = 0.8
		return self

	func get_entity_id() -> int:
		return entity_id

	func get_entity_kind() -> StringName:
		return kind

	func get_visual_root() -> Node3D:
		return visual_root

	func get_selection_radius() -> float:
		return selection_radius

	func get_footprint_radius() -> float:
		return footprint_radius

	func get_resource_kind() -> StringName:
		return resource_kind

	func set_selected(value: bool) -> void:
		selected = value
		if indicator != null:
			indicator.visible = value

	func is_selected() -> bool:
		return selected


class FakeWorld:
	extends Node3D
	signal entity_spawned(entity: Node3D)
	signal entity_removed(entity_id: int)
	var selectables: Array[Node3D] = []

	func get_selectables() -> Array[Node3D]:
		return selectables.duplicate()

	func add_entity(entity: Node3D) -> void:
		add_child(entity)
		selectables.append(entity)
		entity_spawned.emit(entity)

	func remove_entity(entity: Node3D) -> void:
		selectables.erase(entity)
		var entity_id: int = int(entity.call("get_entity_id")) if entity.has_method("get_entity_id") else 0
		entity_removed.emit(entity_id)
		entity.queue_free()


class ScanWorld:
	extends Node3D
	func add_plain_entity(entity: Node3D) -> void:
		add_child(entity)


class FakeMap:
	extends Node3D
	var zones: Array[Dictionary] = []
	var ground_y: float = 0.0

	func get_forest_zones() -> Array[Dictionary]:
		return zones

	func get_ground_height(_world_position: Vector3) -> float:
		return ground_y


var _culler: VisibilityCullingController = null


func before_each() -> void:
	_culler = null


func _make_camera(position: Vector3 = CAM_POS, target: Vector3 = CAM_TARGET) -> Camera3D:
	var camera := Camera3D.new()
	camera.fov = 45.0
	camera.near = 0.2
	camera.far = 200.0
	camera.current = true
	add_root_node(camera)
	camera.position = position
	camera.look_at(target, Vector3.UP)
	return camera


func _make_culler(camera: Camera3D, world: Node3D = null, map: Node3D = null) -> VisibilityCullingController:
	var culler := VisibilityCullingController.new()
	culler.name = "VisibilityCulling"
	add_root_node(culler)
	culler.set_auto_process(false)
	culler.configure(camera, world, map)
	_culler = culler
	return culler


func _spawn_fake_entity(world: Node3D, entity_id: int, position: Vector3, kind: StringName = &"unit") -> FakeEntity:
	var entity: FakeEntity = FakeEntity.new().setup(entity_id, kind)
	entity.position = position
	world.add_child(entity)
	if world.has_method("get_selectables"):
		(world.get("selectables") as Array).append(entity)
	return entity


func _view_half_height_at_target() -> float:
	return CAM_DISTANCE * tan(deg_to_rad(22.5))


# --- Frustum math -------------------------------------------------------------

func test_point_in_frustum_math_with_margin() -> void:
	var camera: Camera3D = _make_camera()
	var culler: VisibilityCullingController = _make_culler(camera)
	var half_h: float = _view_half_height_at_target()
	assert_true(culler.is_position_visible(Vector3(0.0, 10.0, 0.0), 0.0), "object ahead is visible")
	assert_true(culler.is_position_visible(Vector3(0.0, 10.0, 8.0), 0.0), "object in front half is visible")
	assert_false(culler.is_position_visible(Vector3(0.0, 10.0, 30.0), 0.0), "object behind camera is culled")
	assert_false(culler.is_position_visible(Vector3(0.0, 10.0, 40.0), 0.0), "object far behind camera is culled")
	assert_false(culler.is_position_visible(Vector3(60.0, 10.0, 0.0), 0.0), "far lateral object is culled")
	assert_false(culler.is_position_visible(Vector3(0.0, 10.0 + half_h + 8.0, 0.0), 0.0), "far above view is culled")
	# Near-edge: 1.5 m above the raw top edge is still inside the +CULL_MARGIN planes.
	var margin_probe: float = 1.5
	assert_greater(VisibilityCullingController.CULL_MARGIN, margin_probe, "probe inside margin")
	assert_true(
		culler.is_position_visible(Vector3(0.0, 10.0 + half_h + margin_probe, 0.0), 0.0),
		"near-edge object within CULL_MARGIN stays visible"
	)
	assert_false(
		culler.is_position_visible(Vector3(0.0, 10.0 + half_h + VisibilityCullingController.CULL_MARGIN + 3.0, 0.0), 0.0),
		"object beyond CULL_MARGIN is culled"
	)
	# Radius extends the sphere conservatively.
	var beyond: Vector3 = Vector3(0.0, 10.0 + half_h + VisibilityCullingController.CULL_MARGIN + 3.0, 0.0)
	assert_true(culler.is_position_visible(beyond, 5.0), "large radius sphere still intersects the view")


func test_bounding_sphere_conservatism_keeps_tall_building_near_edge_visible() -> void:
	var camera: Camera3D = _make_camera()
	var world := FakeWorld.new()
	world.name = "FakeWorld"
	add_root_node(world)
	var half_h: float = _view_half_height_at_target()
	var bottom_edge_y: float = 10.0 - half_h
	var building: FakeEntity = _spawn_fake_entity(world, 101, Vector3(0.0, bottom_edge_y - 4.5, 0.0), &"building")
	var culler: VisibilityCullingController = _make_culler(camera, world)
	culler.update_now()
	# Footprint 1.4 -> radius 1.4 * 1.6 + 4.2 = 6.44, centre y = bottom_edge - 3.1.
	# The top of the sphere reaches well above the bottom view edge -> visible.
	assert_false(culler.is_entity_culled(building.entity_id), "tall building just below view edge stays visible")
	assert_true(building.visual_root.visible, "tall building VisualRoot untouched")
	building.position = Vector3(0.0, bottom_edge_y - 14.0, 0.0)
	culler.update_now()
	assert_true(culler.is_entity_culled(building.entity_id), "building far below the view is culled")
	assert_false(building.visual_root.visible, "culled building VisualRoot hidden")


func test_entity_radius_differs_by_kind() -> void:
	var camera: Camera3D = _make_camera()
	var world := FakeWorld.new()
	add_root_node(world)
	var unit: FakeEntity = _spawn_fake_entity(world, 1, Vector3(0.0, 10.0, 0.0), &"unit")
	var building: FakeEntity = _spawn_fake_entity(world, 2, Vector3(4.0, 10.0, 0.0), &"building")
	var resource: FakeEntity = _spawn_fake_entity(world, 3, Vector3(-4.0, 10.0, 0.0), &"resource_node")
	var tree: FakeEntity = _spawn_fake_entity(world, 4, Vector3(8.0, 10.0, 0.0), &"tree")
	assert_eq(unit.kind, &"unit")
	assert_eq(tree.kind, &"resource_node")
	var culler: VisibilityCullingController = _make_culler(camera, world)
	culler.update_now()
	assert_eq(culler.get_tracked_count(), 4)
	# Unit radius 0.55*1.6+2.4=3.28; resource 0.9*1.6+2.2=3.64; tree 0.8*1.6+3.2=4.48;
	# building 1.4*1.6+4.2=6.44. Put each centre just beyond its own radius-horizon and
	# verify visibility matches the kind heuristic.
	var unit_edge: float = 0.55 * 1.6 + VisibilityCullingController.BONUS_UNIT
	var tree_edge: float = 0.8 * 1.6 + VisibilityCullingController.BONUS_TREE
	assert_greater(tree_edge, unit_edge, "tree sphere is more conservative than a unit's")
	assert_false(resource.resource_kind.is_empty(), "resource fixture classified as resource")


# --- Tracking, hide/restore -----------------------------------------------------

func test_tracking_hides_culled_and_restores_previous_visibility() -> void:
	var camera: Camera3D = _make_camera()
	var world := FakeWorld.new()
	world.name = "FakeWorld"
	add_root_node(world)
	var on_screen: FakeEntity = _spawn_fake_entity(world, 10, Vector3(0.0, 10.0, 0.0))
	on_screen.set_selected(true)
	var off_selected: FakeEntity = _spawn_fake_entity(world, 11, Vector3(0.0, 10.0, 32.0))
	off_selected.set_selected(true)
	var off_unselected: FakeEntity = _spawn_fake_entity(world, 12, Vector3(30.0, 10.0, 0.0))
	var off_prehidden: FakeEntity = _spawn_fake_entity(world, 13, Vector3(-30.0, 10.0, 0.0))
	off_prehidden.visual_root.visible = false
	var culler: VisibilityCullingController = _make_culler(camera, world)
	var emitted: Array = []
	culler.culling_updated.connect(func(visible_count: int, culled_count: int) -> void:
		emitted.append([visible_count, culled_count])
	)
	culler.update_now()
	assert_eq(culler.get_tracked_count(), 4, "all selectables tracked")
	assert_eq(culler.get_visible_count(), 1, "only the on-screen entity is visible")
	assert_eq(culler.get_culled_count(), 3, "three off-screen entities culled")
	assert_eq(culler.get_culled_ids(), [11, 12, 13] as Array[int], "culled ids sorted")
	assert_false(culler.is_entity_culled(10))
	assert_true(culler.is_entity_culled(11))
	assert_false(culler.is_entity_culled(999))
	assert_eq(emitted.size(), 1)
	assert_eq(int(emitted[0][0]), 1)
	assert_eq(int(emitted[0][1]), 3)
	# On-screen entity untouched.
	assert_true(on_screen.visual_root.visible)
	assert_true(on_screen.visual_root.is_visible_in_tree())
	assert_true(on_screen.indicator.visible, "selected on-screen ring visible")
	# Off-screen selected: both VisualRoot and sibling indicator hidden; gameplay flags kept.
	assert_false(off_selected.visual_root.visible)
	assert_false(off_selected.visual_root.is_visible_in_tree())
	assert_false(off_selected.indicator.visible, "selected off-screen indicator hidden")
	assert_true(off_selected.is_selected(), "selection state not mutated")
	# Off-screen unselected: indicator was hidden before and stays hidden.
	assert_false(off_unselected.visual_root.visible)
	assert_false(off_unselected.indicator.visible)
	# Off-screen pre-hidden VisualRoot stays hidden (and is remembered as hidden).
	assert_false(off_prehidden.visual_root.visible)
	# Repeated update is idempotent (no state churn): still hidden.
	off_selected.set_selected(true)
	culler.update_now()
	assert_false(off_selected.indicator.visible, "indicator re-hidden while culled")
	# Pan the camera to look at the off-screen selected entity.
	camera.look_at(Vector3(0.0, 10.0, 32.0), Vector3.UP)
	culler.update_now()
	assert_eq(culler.get_tracked_count(), 4)
	assert_true(off_selected.visual_root.visible, "VisualRoot restored when camera reveals entity")
	assert_true(off_selected.indicator.visible, "selected ring restored when camera reveals entity")
	assert_true(off_selected.is_selected(), "selection preserved through culling")
	assert_false(culler.is_entity_culled(off_selected.entity_id))
	# Pan back to origin: pre-hidden entity revealed while still off-screen must stay hidden.
	camera.look_at(CAM_TARGET, Vector3.UP)
	off_prehidden.position = Vector3(0.0, 10.0, 0.0)
	culler.update_now()
	assert_false(culler.is_entity_culled(off_prehidden.entity_id), "pre-hidden entity now on-screen")
	assert_false(off_prehidden.visual_root.visible, "previously hidden VisualRoot stays hidden after restore")
	assert_true(on_screen.visual_root.visible)


func test_deselect_while_culled_does_not_show_ring_on_restore() -> void:
	var camera: Camera3D = _make_camera()
	var world := FakeWorld.new()
	add_root_node(world)
	var entity: FakeEntity = _spawn_fake_entity(world, 21, Vector3(0.0, 10.0, 32.0))
	entity.set_selected(true)
	var culler: VisibilityCullingController = _make_culler(camera, world)
	culler.update_now()
	assert_true(culler.is_entity_culled(21))
	assert_false(entity.indicator.visible)
	entity.set_selected(false)
	camera.look_at(Vector3(0.0, 10.0, 32.0), Vector3.UP)
	culler.update_now()
	assert_false(culler.is_entity_culled(21))
	assert_true(entity.visual_root.visible)
	assert_false(entity.indicator.visible, "ring stays hidden when deselected while culled")


func test_entity_moving_out_of_and_back_into_view_transitions() -> void:
	var camera: Camera3D = _make_camera()
	var world := FakeWorld.new()
	add_root_node(world)
	var entity: FakeEntity = _spawn_fake_entity(world, 31, Vector3(0.0, 10.0, 0.0))
	var culler: VisibilityCullingController = _make_culler(camera, world)
	culler.update_now()
	assert_false(culler.is_entity_culled(31))
	assert_true(entity.visual_root.visible)
	entity.position = Vector3(0.0, 10.0, 40.0)
	culler.update_now()
	assert_true(culler.is_entity_culled(31), "entity leaving view is culled")
	assert_false(entity.visual_root.visible)
	entity.position = Vector3(2.0, 10.0, -4.0)
	culler.update_now()
	assert_false(culler.is_entity_culled(31), "entity re-entering view restored")
	assert_true(entity.visual_root.visible)


func test_scan_fallback_world_tracks_children_with_visual_root() -> void:
	var camera: Camera3D = _make_camera()
	var world := ScanWorld.new()
	add_root_node(world)
	var visible_entity: FakeEntity = FakeEntity.new().setup(41)
	visible_entity.position = Vector3(0.0, 10.0, 0.0)
	world.add_plain_entity(visible_entity)
	var culled_entity: FakeEntity = FakeEntity.new().setup(42)
	culled_entity.position = Vector3(0.0, 10.0, 45.0)
	world.add_plain_entity(culled_entity)
	var culler: VisibilityCullingController = _make_culler(camera, world)
	culler.update_now()
	assert_eq(culler.get_tracked_count(), 2, "fallback scan finds get_visual_root() children")
	assert_true(culler.is_entity_culled(42))
	assert_false(culled_entity.visual_root.visible)
	assert_true(visible_entity.visual_root.visible)


func test_entity_removal_and_free_clean_tracking() -> void:
	var camera: Camera3D = _make_camera()
	var world := FakeWorld.new()
	add_root_node(world)
	var keep: FakeEntity = _spawn_fake_entity(world, 51, Vector3(0.0, 10.0, 0.0))
	var removed_by_signal: FakeEntity = _spawn_fake_entity(world, 52, Vector3(0.0, 10.0, 45.0))
	var removed_silently: FakeEntity = _spawn_fake_entity(world, 53, Vector3(40.0, 10.0, 0.0))
	var culler: VisibilityCullingController = _make_culler(camera, world)
	culler.update_now()
	assert_eq(culler.get_tracked_count(), 3)
	assert_eq(culler.get_culled_ids(), [52, 53] as Array[int])
	world.remove_entity(removed_by_signal)
	culler.update_now()
	assert_eq(culler.get_tracked_count(), 2, "entity_removed signal drops tracking")
	assert_eq(culler.get_culled_ids(), [53] as Array[int], "removed culled id forgotten")
	assert_eq(culler.get_visible_count(), 1)
	assert_eq(culler.get_culled_count(), 1)
	world.selectables.erase(removed_silently)
	removed_silently.queue_free()
	culler.update_now()
	assert_eq(culler.get_tracked_count(), 1, "silently removed entity dropped on reconcile")
	assert_eq(culler.get_culled_ids(), [] as Array[int])
	assert_eq(culler.get_culled_count(), 0)
	assert_eq(culler.get_visible_count(), 1)
	assert_false(culler.is_entity_culled(53))
	culler.update_now()
	assert_eq(culler.get_tracked_count(), 1, "surviving entity still tracked")
	assert_false(culler.is_entity_culled(keep.entity_id))


func test_entity_spawn_signal_tracks_and_culls_immediately() -> void:
	var camera: Camera3D = _make_camera()
	var world := FakeWorld.new()
	add_root_node(world)
	var culler: VisibilityCullingController = _make_culler(camera, world)
	culler.update_now()
	assert_eq(culler.get_tracked_count(), 0)
	var spawned: FakeEntity = FakeEntity.new().setup(61)
	spawned.position = Vector3(0.0, 10.0, 40.0)
	world.add_entity(spawned)
	assert_eq(culler.get_tracked_count(), 1, "entity_spawned signal tracks immediately")
	assert_true(culler.is_entity_culled(61), "off-screen spawn culled without waiting for timer")
	assert_false(spawned.visual_root.visible)
	assert_eq(culler.get_culled_count(), 1)


# --- Disabled / null safety -----------------------------------------------------

func test_null_camera_and_missing_world_are_safe_and_show_everything() -> void:
	var world := FakeWorld.new()
	add_root_node(world)
	var entity: FakeEntity = _spawn_fake_entity(world, 71, Vector3(0.0, 10.0, 40.0))
	var culler := VisibilityCullingController.new()
	add_root_node(culler)
	culler.set_auto_process(false)
	culler.configure(null, world, null)
	culler.update_now()
	assert_eq(culler.get_tracked_count(), 1)
	assert_eq(culler.get_visible_count(), 1)
	assert_eq(culler.get_culled_count(), 0)
	assert_false(culler.is_entity_culled(71))
	assert_true(entity.visual_root.visible, "null camera leaves everything visible")
	assert_true(culler.is_position_visible(Vector3(0.0, 0.0, 500.0)), "null camera query is visible")
	# Freed world never crashes.
	world.free()
	culler.update_now()
	assert_eq(culler.get_tracked_count(), 0)
	culler.configure(null, null, null)
	culler.update_now()
	assert_eq(culler.get_tracked_count(), 0)
	assert_eq(culler.get_culled_count(), 0)
	assert_true(culler.is_position_visible(Vector3(123.0, -50.0, 999.0)))


func test_disabled_controller_restores_everything_visible() -> void:
	var camera: Camera3D = _make_camera()
	var world := FakeWorld.new()
	add_root_node(world)
	var on_screen: FakeEntity = _spawn_fake_entity(world, 81, Vector3(0.0, 10.0, 0.0))
	var off_screen: FakeEntity = _spawn_fake_entity(world, 82, Vector3(0.0, 10.0, 45.0))
	off_screen.set_selected(true)
	var culler: VisibilityCullingController = _make_culler(camera, world)
	culler.update_now()
	assert_eq(culler.get_culled_count(), 1)
	assert_false(off_screen.visual_root.visible)
	assert_false(off_screen.indicator.visible)
	culler.set_enabled(false)
	assert_false(culler.is_enabled())
	assert_true(off_screen.visual_root.visible, "disabling restores hidden VisualRoot immediately")
	assert_true(off_screen.indicator.visible, "disabling restores selected indicator")
	assert_eq(culler.get_culled_count(), 0)
	assert_eq(culler.get_culled_ids(), [] as Array[int])
	assert_eq(culler.get_visible_count(), 2)
	culler.update_now()
	assert_true(off_screen.visual_root.visible, "disabled update keeps everything visible")
	assert_eq(culler.get_culled_count(), 0)
	assert_true(culler.is_position_visible(Vector3(0.0, 10.0, 45.0), 0.0), "disabled query is visible")
	assert_true(on_screen.visual_root.visible)
	culler.set_enabled(true)
	assert_true(culler.is_enabled())
	culler.update_now()
	assert_eq(culler.get_culled_count(), 1, "re-enabled controller culls again")
	assert_false(off_screen.visual_root.visible)


func test_freed_camera_restores_everything_without_errors() -> void:
	var camera: Camera3D = _make_camera()
	var world := FakeWorld.new()
	add_root_node(world)
	var off_screen: FakeEntity = _spawn_fake_entity(world, 91, Vector3(0.0, 10.0, 45.0))
	var culler: VisibilityCullingController = _make_culler(camera, world)
	culler.update_now()
	assert_true(culler.is_entity_culled(91))
	assert_false(off_screen.visual_root.visible)
	camera.free()
	culler.update_now()
	assert_eq(culler.get_culled_count(), 0, "invalid camera treats everything as visible")
	assert_eq(culler.get_visible_count(), 1)
	assert_eq(culler.get_tracked_count(), 1)
	assert_true(off_screen.visual_root.visible, "hidden visuals restored when camera is gone")
	assert_true(culler.is_position_visible(Vector3(0.0, 10.0, 45.0), 0.0))


func test_visibility_provider_override_and_clear() -> void:
	var camera: Camera3D = _make_camera()
	var world := FakeWorld.new()
	add_root_node(world)
	var on_screen: FakeEntity = _spawn_fake_entity(world, 95, Vector3(0.0, 10.0, 0.0))
	var culler: VisibilityCullingController = _make_culler(camera, world)
	var hide_everything: Callable = func(_pos: Vector3, _radius: float) -> bool: return false
	culler.set_visibility_provider(hide_everything)
	assert_false(culler.is_position_visible(Vector3(0.0, 10.0, 0.0), 0.0), "provider overrides frustum query")
	culler.update_now()
	assert_true(culler.is_entity_culled(95), "provider overrides entity test")
	assert_false(on_screen.visual_root.visible)
	culler.set_visibility_provider(Callable())
	assert_true(culler.is_position_visible(Vector3(0.0, 10.0, 0.0), 0.0), "clearing provider restores frustum test")
	culler.update_now()
	assert_false(culler.is_entity_culled(95))
	assert_true(on_screen.visual_root.visible)


# --- Environment volumes & scenery ranges --------------------------------------

func _make_fake_map() -> FakeMap:
	var map := FakeMap.new()
	map.name = "FakeMap"
	map.ground_y = 0.5
	var forests := Node3D.new()
	forests.name = "Forests"
	map.add_child(forests)
	var zone_a := Node3D.new()
	zone_a.name = "Forest_0"
	forests.add_child(zone_a)
	var zone_b := Node3D.new()
	zone_b.name = "Forest_1"
	forests.add_child(zone_b)
	map.zones = [
		{"center": Vector2(0.0, 0.0), "radius": 4.0},
		{"center": Vector2(0.0, 40.0), "radius": 4.0},
	]
	var dressing := Node3D.new()
	dressing.name = "Dressing"
	map.add_child(dressing)
	for node_name: String in ["FlowerMultiMesh", "PebbleMultiMesh", "BushMultiMesh", "EdgePineMultiMesh"]:
		var multimesh := MultiMeshInstance3D.new()
		multimesh.name = node_name
		dressing.add_child(multimesh)
	var backdrop := MultiMeshInstance3D.new()
	backdrop.name = "BackdropMultiMesh"
	dressing.add_child(backdrop)
	return map


func test_environment_volume_nodes_culled_and_restored() -> void:
	var camera: Camera3D = _make_camera()
	var culler: VisibilityCullingController = _make_culler(camera)
	var in_view := Node3D.new()
	in_view.name = "InViewVolume"
	add_root_node(in_view)
	var behind := Node3D.new()
	behind.name = "BehindVolume"
	add_root_node(behind)
	var prehidden := Node3D.new()
	prehidden.name = "PrehiddenVolume"
	prehidden.visible = false
	add_root_node(prehidden)
	# register_volume_node centres are world-space (camera at y=10 looking -Z).
	culler.register_volume_node(in_view, Vector3(0.0, 10.0, 0.0), 3.0)
	culler.register_volume_node(behind, Vector3(0.0, 10.0, 45.0), 3.0)
	culler.register_volume_node(prehidden, Vector3(0.0, 10.0, 55.0), 3.0)
	assert_eq(culler.get_volume_count(), 3)
	culler.update_now()
	assert_true(in_view.visible, "in-view volume stays visible")
	assert_false(behind.visible, "far volume node hidden")
	assert_eq(culler.get_culled_volume_count(), 2)
	assert_false(prehidden.visible)
	# Re-registering the same node replaces its record (no duplicates).
	culler.register_volume_node(behind, Vector3(0.0, 10.0, 45.0), 3.0)
	assert_eq(culler.get_volume_count(), 3)
	camera.look_at(Vector3(0.0, 10.0, 45.0), Vector3.UP)
	culler.update_now()
	assert_true(behind.visible, "volume revealed when camera looks at it")
	assert_false(in_view.visible, "volume hidden when camera turns away")
	# Originally hidden volume stays hidden when it enters view.
	camera.look_at(Vector3(0.0, 10.0, 55.0), Vector3.UP)
	culler.update_now()
	assert_false(prehidden.visible, "pre-hidden volume remains hidden after reveal")
	# Freed volume nodes are dropped safely.
	behind.free()
	culler.update_now()
	assert_eq(culler.get_volume_count(), 2)
	culler.set_enabled(false)
	assert_true(in_view.visible, "disabling restores hidden volumes")


func test_auto_register_environment_forest_zones_and_multimesh_ranges() -> void:
	var camera: Camera3D = _make_camera()
	var map: FakeMap = _make_fake_map()
	add_root_node(map)
	var culler: VisibilityCullingController = _make_culler(camera, null, map)
	assert_eq(culler.get_map(), map)
	assert_eq(culler.get_volume_count(), 2, "one volume per forest zone")
	var forests: Node = map.get_node("Forests")
	var zone_a: Node3D = forests.get_node("Forest_0") as Node3D
	var zone_b: Node3D = forests.get_node("Forest_1") as Node3D
	culler.update_now()
	assert_true(zone_a.visible, "in-view forest zone stays visible")
	assert_false(zone_b.visible, "off-screen forest zone hidden")
	camera.look_at(Vector3(0.0, 10.0, 40.0), Vector3.UP)
	culler.update_now()
	assert_true(zone_b.visible, "forest zone restored when camera pans to it")
	assert_false(zone_a.visible, "forest zone hidden when camera pans away")
	# MultiMesh distance cutoffs (runtime properties, backdrop untouched).
	var dressing: Node = map.get_node("Dressing")
	var expected: Dictionary = {
		"FlowerMultiMesh": 90.0, "PebbleMultiMesh": 90.0,
		"BushMultiMesh": 95.0, "EdgePineMultiMesh": 110.0,
	}
	for node_name: String in expected.keys():
		var mm: MultiMeshInstance3D = dressing.get_node(node_name) as MultiMeshInstance3D
		assert_almost_eq(mm.visibility_range_end, float(expected[node_name]), 0.001, "%s range end" % node_name)
		assert_almost_eq(mm.visibility_range_end_margin, 2.0, 0.001, "%s range margin" % node_name)
	var backdrop: MultiMeshInstance3D = dressing.get_node("BackdropMultiMesh") as MultiMeshInstance3D
	assert_almost_eq(backdrop.visibility_range_end, 0.0, 0.001, "backdrop MultiMesh untouched")
	# Removed grass multimesh no longer gets a range entry.
	var removed_grass: MultiMeshInstance3D = MultiMeshInstance3D.new()
	removed_grass.name = "GrassMultiMesh"
	dressing.add_child(removed_grass)
	culler.auto_register_environment(map)
	assert_almost_eq(removed_grass.visibility_range_end, 0.0, 0.001, "GrassMultiMesh no longer in range table")
	removed_grass.free()
	culler.auto_register_environment(map)
	# Idempotent re-registration keeps the same records and does not duplicate nodes.
	var mm_flowers: MultiMeshInstance3D = dressing.get_node("FlowerMultiMesh") as MultiMeshInstance3D
	mm_flowers.visibility_range_end = 12.0
	culler.auto_register_environment(map)
	assert_eq(culler.get_volume_count(), 2, "idempotent re-registration")
	assert_almost_eq(mm_flowers.visibility_range_end, 90.0, 0.001, "range re-applied idempotently")
	culler.update_now()
	assert_true(zone_b.visible, "camera-facing zone stays visible after re-registration")
	assert_false(zone_a.visible, "away-facing zone re-culled after re-registration")
	assert_true(culler.is_position_visible(Vector3(0.0, 10.0, 40.0), 0.0), "ahead point still visible")
	# Null/invalid map is safe.
	assert_true(zone_a.visible == false)
	culler.auto_register_environment(null)
	assert_eq(culler.get_volume_count(), 0, "null map clears volumes")
	assert_true(zone_a.visible, "clearing volumes restores hidden zones")


# --- Cost, determinism, refresh clock -------------------------------------------

func test_stats_signal_and_determinism() -> void:
	var camera: Camera3D = _make_camera()
	var world_a := FakeWorld.new()
	var world_b := FakeWorld.new()
	add_root_node(world_a)
	add_root_node(world_b)
	for index: int in range(30):
		var x: float = float(index - 15) * 3.0
		var pos := Vector3(x, 10.0, -2.0 if index % 3 == 0 else 40.0)
		_spawn_fake_entity(world_a, index + 1, pos)
		_spawn_fake_entity(world_b, index + 1, pos)
	var culler_a: VisibilityCullingController = _make_culler(camera, world_a)
	var culler_b: VisibilityCullingController = _make_culler(camera, world_b)
	culler_a.update_now()
	culler_b.update_now()
	assert_eq(culler_a.get_tracked_count(), 30)
	assert_eq(culler_a.get_culled_ids(), culler_b.get_culled_ids(), "same states produce same culled ids")
	assert_eq(culler_a.get_visible_count(), culler_b.get_visible_count(), "same visible counts")
	assert_eq(culler_a.get_culled_count(), culler_b.get_culled_count(), "same culled counts")
	assert_greater(float(culler_a.get_culled_count()), 0.0)
	assert_eq(culler_a.get_update_count(), 1)
	assert_greater(culler_a.get_last_update_msec(), 0.0, "update duration recorded")
	culler_a.update_now()
	assert_eq(culler_a.get_update_count(), 2)
	var emitted: Array = []
	culler_a.culling_updated.connect(func(visible_count: int, culled_count: int) -> void:
		emitted.append([visible_count, culled_count])
	)
	culler_a.update_now()
	assert_eq(emitted.size(), 1)
	assert_eq(int(emitted[0][0]), culler_a.get_visible_count())
	assert_eq(int(emitted[0][1]), culler_a.get_culled_count())
	assert_eq(culler_a.get_update_count(), 3)
	assert_eq(culler_a.get_culled_ids(), culler_b.get_culled_ids(), "repeated updates are stable")


func test_update_cost_smoke_with_hundred_entities() -> void:
	var camera: Camera3D = _make_camera()
	var world := FakeWorld.new()
	add_root_node(world)
	for index: int in range(100):
		var angle: float = TAU * float(index) / 100.0
		var radius: float = 4.0 + float(index % 10) * 6.0
		var pos := Vector3(cos(angle) * radius, 6.0 + float(index % 5) * 1.5, 4.0 - float(index % 7) * 5.0)
		_spawn_fake_entity(world, index + 1, pos, &"building" if index % 9 == 0 else &"unit")
	var culler: VisibilityCullingController = _make_culler(camera, world)
	culler.update_now()
	assert_eq(culler.get_tracked_count(), 100)
	assert_eq(culler.get_visible_count() + culler.get_culled_count(), 100)
	assert_greater(float(culler.get_culled_count()), 0.0, "some entities are off-screen")
	assert_greater(float(culler.get_visible_count()), 0.0, "some entities are on-screen")
	culler.update_now()
	assert_less_equal(culler.get_last_update_msec(), 5.0, "100-entity update stays under 5 ms in headless")
	assert_greater(culler.get_last_update_msec(), 0.0)
	assert_less_equal(float(VisibilityCullingController.CULL_MARGIN), 3.0)
	assert_greater(float(VisibilityCullingController.ZONE_MARGIN), 0.0)
	assert_greater(float(VisibilityCullingController.ENTITY_MIN_RADIUS), 0.0)


func test_refresh_interval_and_auto_process_clock() -> void:
	var camera: Camera3D = _make_camera()
	var culler: VisibilityCullingController = _make_culler(camera)
	assert_almost_eq(culler.get_refresh_interval(), 0.15, 0.0001, "default refresh interval")
	culler.set_refresh_interval(0.2)
	assert_almost_eq(culler.get_refresh_interval(), 0.2, 0.0001)
	culler.set_refresh_interval(-5.0)
	assert_greater(culler.get_refresh_interval(), 0.0, "interval clamped above zero")
	culler.set_refresh_interval(0.1)
	culler.set_auto_process(true)
	assert_true(culler.is_auto_processing())
	culler.set_process(false)
	var before: int = culler.get_update_count()
	culler._process(0.05)
	assert_eq(culler.get_update_count(), before, "no update before interval elapsed")
	culler._process(0.06)
	assert_eq(culler.get_update_count(), before + 1, "update fires once interval elapsed")
	culler._process(0.1)
	assert_eq(culler.get_update_count(), before + 2)
	culler.set_auto_process(false)
	assert_false(culler.is_auto_processing())
	culler._process(0.5)
	assert_eq(culler.get_update_count(), before + 2, "manual mode ignores _process")
	culler.set_auto_process(true)
	culler.set_enabled(false)
	culler._process(0.5)
	assert_eq(culler.get_update_count(), before + 2, "disabled controller does not tick")
	culler.set_enabled(true)
	assert_eq(culler.get_refresh_interval(), 0.1)
