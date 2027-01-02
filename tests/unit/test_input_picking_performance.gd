extends "res://tests/framework/test_case.gd"
## Picking broadphase, hover-pick cache, box-select filtering, camera rig
## dirty-check behaviour and WorldPicker ground-pick cache guardrails.

const VIEWPORT_SIZE: Vector2 = Vector2(1600.0, 900.0)


class FakeEntity extends Node3D:
	var owner_player_id: int = 2
	var visible_to_player: bool = true
	var selectable: bool = true
	var alive: bool = true
	var attack_targetable: bool = true
	var natural_feature: bool = false
	var radius: float = 0.6
	var radius_calls: int = 0
	var visible_calls: int = 0

	func is_selectable() -> bool:
		return selectable and alive

	func is_alive() -> bool:
		return alive

	func is_attack_targetable() -> bool:
		return attack_targetable and alive

	func is_natural_feature() -> bool:
		return natural_feature

	func get_selection_radius() -> float:
		radius_calls += 1
		return radius

	func get_entity_kind() -> StringName:
		return &"unit"


class FakeWorld extends Node3D:
	var entities: Array = []
	var selectable_queries: int = 0
	var visibility_queries: int = 0

	func get_selectables() -> Array:
		selectable_queries += 1
		return entities

	func is_entity_visible_to(_player_id: int, entity: Variant) -> bool:
		visibility_queries += 1
		if entity == null or typeof(entity) != TYPE_OBJECT or not is_instance_valid(entity):
			return false
		if entity.has_method("is_alive") and not bool(entity.call("is_alive")):
			return false
		return bool((entity as FakeEntity).visible_to_player) if entity is FakeEntity else false


func _make_rig(position: Vector3 = Vector3.ZERO) -> RtsCameraController:
	var rig := RtsCameraController.new()
	add_root_node(rig)
	rig.position = position
	return rig


func _make_controller(world: Node3D, camera: Camera3D) -> SkirmishInputController:
	var controller := SkirmishInputController.new()
	add_root_node(controller)
	controller.configure(world, camera, null, null, null, null, 1)
	return controller


func _spawn_army(world: FakeWorld, count: int) -> Array:
	var entities: Array = []
	var columns: int = 20
	for index: int in range(count):
		var entity := FakeEntity.new()
		var col: int = index % columns
		var row: int = index / columns
		var x: float = float(col) * 4.0 - 40.0
		var z: float = float(row) * 4.0 - 30.0
		if absf(x) < 5.0 and absf(z) < 5.0:
			x += 10.0
		entity.position = Vector3(x, 0.0, z)
		world.add_child(entity)
		world.entities.append(entity)
		entities.append(entity)
	return entities


func _setup_pick_scene(entity_count: int = 400) -> Dictionary:
	var world := FakeWorld.new()
	add_root_node(world)
	var entities: Array = _spawn_army(world, entity_count)
	var target := FakeEntity.new()
	target.name = "PickTarget"
	target.position = Vector3.ZERO
	world.add_child(target)
	world.entities.append(target)
	entities.append(target)
	var rig := _make_rig()
	var camera: Camera3D = rig.get_camera()
	rig.set_focus_immediate(Vector3.ZERO)
	await get_scene_tree().process_frame
	var controller := _make_controller(world, camera)
	var screen: Vector2 = SkirmishPicking.entity_screen_point(camera, target)
	return {
		"world": world, "entities": entities, "target": target, "camera": camera,
		"controller": controller, "screen": screen,
	}


func test_pick_broadphase_skips_far_visibility_and_radius_duplicate() -> void:
	var scene: Dictionary = await _setup_pick_scene(400)
	var world: FakeWorld = scene["world"] as FakeWorld
	var target: FakeEntity = scene["target"] as FakeEntity
	var controller: SkirmishInputController = scene["controller"] as SkirmishInputController
	var entities: Array = scene["entities"] as Array
	var screen: Vector2 = scene["screen"] as Vector2
	for entity: Variant in entities:
		(entity as FakeEntity).radius_calls = 0
	world.visibility_queries = 0
	var picked: Variant = controller.pick_entity(screen, true)
	assert_eq(picked, target, "fresh pick returns entity under cursor")
	assert_eq(target.radius_calls, 1, "radius fetched once per candidate (no duplicate pick_point call)")
	assert_true(world.visibility_queries < 15,
		"visibility callback only runs for entities inside the geometric threshold (got %d)" % world.visibility_queries)
	assert_true(world.visibility_queries >= 1, "candidate near cursor is visibility-checked")


func test_pick_respects_fog_natural_features_and_attack_targets() -> void:
	var scene: Dictionary = await _setup_pick_scene(40)
	var world: FakeWorld = scene["world"] as FakeWorld
	var target: FakeEntity = scene["target"] as FakeEntity
	var controller: SkirmishInputController = scene["controller"] as SkirmishInputController
	var camera: Camera3D = scene["camera"] as Camera3D
	var screen: Vector2 = scene["screen"] as Vector2
	target.visible_to_player = false
	assert_null(controller.pick_entity(screen, true), "hidden enemy cannot be picked")
	target.owner_player_id = 1
	assert_eq(controller.pick_entity(screen, true), target, "own entity always visible")
	target.natural_feature = true
	assert_null(
		SkirmishPicking.pick_attack_target(camera, screen, world.get_selectables(),
			Callable(controller, "_is_entity_visible")),
		"natural feature excluded from right-click targets"
	)
	target.natural_feature = false
	target.selectable = false
	assert_null(controller.pick_entity(screen, true), "non-selectable target skipped for select")
	target.attack_targetable = true
	assert_eq(
		SkirmishPicking.pick_attack_target(camera, screen, world.get_selectables(),
			Callable(controller, "_is_entity_visible")),
		target, "attack target picker uses attackable flag"
	)
	target.alive = false
	assert_null(controller.pick_entity(screen, true), "dead unit cannot be picked")


func test_box_select_filters_outside_before_visibility_checks() -> void:
	var scene: Dictionary = await _setup_pick_scene(300)
	var world: FakeWorld = scene["world"] as FakeWorld
	var target: FakeEntity = scene["target"] as FakeEntity
	var controller: SkirmishInputController = scene["controller"] as SkirmishInputController
	var camera: Camera3D = scene["camera"] as Camera3D
	var screen: Vector2 = scene["screen"] as Vector2
	var rect := Rect2(screen - Vector2(30.0, 30.0), Vector2(60.0, 60.0))
	var entities: Array = scene["entities"] as Array
	world.visibility_queries = 0
	var boxed_units: Array = SkirmishPicking.units_in_screen_rect(
		rect, entities, camera, Callable(controller, "_is_entity_visible")
	)
	assert_eq(boxed_units, [target], "only entity inside the small box is selected")
	assert_true(world.visibility_queries < 15,
		"box select skips visibility callbacks for entities outside the box (got %d)" % world.visibility_queries)
	var buildings: Array = SkirmishPicking.buildings_in_screen_rect(
		rect, entities, camera, Callable(controller, "_is_entity_visible")
	)
	assert_eq(buildings, [target], "building box path uses same projection")
	var empty: Array = SkirmishPicking.units_in_screen_rect(
		Rect2(0.0, 0.0, 1.0, 1.0), entities, camera, Callable(controller, "_is_entity_visible")
	)
	assert_eq(empty.size(), 0, "corner box without entities returns empty")


func test_hover_pick_cache_throttles_identical_polls_and_fresh_bypasses() -> void:
	var scene: Dictionary = await _setup_pick_scene(120)
	var world: FakeWorld = scene["world"] as FakeWorld
	var target: FakeEntity = scene["target"] as FakeEntity
	var controller: SkirmishInputController = scene["controller"] as SkirmishInputController
	var camera: Camera3D = scene["camera"] as Camera3D
	var screen: Vector2 = scene["screen"] as Vector2
	world.selectable_queries = 0
	assert_eq(controller.pick_entity(screen), target, "first hover pick scans selectables")
	assert_eq(world.selectable_queries, 1)
	assert_eq(controller.pick_entity(screen), target, "second identical poll hits cache")
	assert_eq(world.selectable_queries, 1, "hover cache avoids repeat selectable query")
	var moved_screen: Vector2 = screen + Vector2(300.0, 200.0)
	controller.pick_entity(moved_screen)
	assert_eq(world.selectable_queries, 2, "moved cursor re-picks")
	assert_eq(controller.pick_entity(screen, true), target, "fresh click bypasses cache")
	assert_eq(world.selectable_queries, 3, "fresh pick queries selectables")
	# Projection change invalidates the cache.
	controller.pick_entity(screen)
	var cached_screen_queries: int = world.selectable_queries
	camera.fov = 60.0
	controller.pick_entity(screen)
	assert_eq(world.selectable_queries, cached_screen_queries + 1, "fov change invalidates cached hover")
	camera.fov = 45.0
	# Freed cached result clears itself on the next poll.
	controller.pick_entity(screen)
	target.owner_player_id = 2
	world.entities.erase(target)
	target.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	var after_free: Variant = controller.pick_entity(screen)
	assert_false(is_instance_valid(target), "target freed")
	assert_true(after_free == null, "freed cached entity is discarded")
	# Direct cache TTL/clear contract.
	var cache := SkirmishHoverPickCache.new()
	var provider_calls: Array[int] = [0]
	var provider := func() -> Array:
		provider_calls[0] += 1
		return world.entities
	var visible := func(_entity: Variant) -> bool: return true
	var first: Variant = cache.pick(camera, moved_screen, provider, visible)
	assert_eq(provider_calls[0], 1, "cache miss calls provider")
	cache.pick(camera, moved_screen, provider, visible)
	assert_eq(provider_calls[0], 1, "cache hit within TTL")
	cache.set("_msec", Time.get_ticks_msec() - SkirmishHoverPickCache.HOVER_CACHE_TTL_MSEC - 1)
	cache.pick(camera, moved_screen, provider, visible)
	assert_eq(provider_calls[0], 2, "expired TTL refreshes")
	cache.clear()
	cache.pick(camera, moved_screen, provider, visible)
	assert_eq(provider_calls[0], 3, "clear forces refresh")
	assert_true(first == null or first is FakeEntity, "cache returns entity or null")


func test_hover_projection_cache_matches_uncached_and_invalidates() -> void:
	var scene: Dictionary = await _setup_pick_scene(160)
	var world: FakeWorld = scene["world"] as FakeWorld
	var target: FakeEntity = scene["target"] as FakeEntity
	var camera: Camera3D = scene["camera"] as Camera3D
	var screen: Vector2 = scene["screen"] as Vector2
	var raw_entities: Array = world.entities
	var visible := func(_entity: Variant) -> bool: return true
	var provider := func() -> Array: return raw_entities
	var cache := SkirmishHoverPickCache.new()
	var positions: Array[Vector2] = [
		screen, screen + Vector2(90.0, -50.0), screen + Vector2(-140.0, 110.0), Vector2(5.0, 5.0),
	]
	for position: Vector2 in positions:
		var expected: Variant = SkirmishPicking.pick_entity(camera, position, raw_entities, visible)
		var actual: Variant = cache.pick(camera, position, provider, visible)
		assert_eq(actual, expected, "cached hover matches uncached at %s" % str(position))
	target.position = Vector3(3.0, 0.0, -2.0)
	var moved_screen: Vector2 = SkirmishPicking.entity_screen_point(camera, target)
	assert_eq(
		cache.pick(camera, moved_screen, provider, visible),
		SkirmishPicking.pick_entity(camera, moved_screen, raw_entities, visible),
		"moved entity invalidates projection cache and matches uncached"
	)
	camera.position = camera.position + Vector3(3.0, 0.0, 1.0)
	await get_scene_tree().process_frame
	var camera_screen: Vector2 = SkirmishPicking.entity_screen_point(camera, target)
	assert_eq(
		cache.pick(camera, camera_screen, provider, visible),
		SkirmishPicking.pick_entity(camera, camera_screen, raw_entities, visible),
		"camera move clears projection cache and matches uncached"
	)
	camera.fov = 60.0
	await get_scene_tree().process_frame
	var fov_screen: Vector2 = SkirmishPicking.entity_screen_point(camera, target)
	assert_eq(
		cache.pick(camera, fov_screen, provider, visible),
		SkirmishPicking.pick_entity(camera, fov_screen, raw_entities, visible),
		"fov change clears projection cache and matches uncached"
	)


func test_world_picker_ground_cache_and_invalidation() -> void:
	var rig := _make_rig()
	var camera: Camera3D = rig.get_camera()
	var picker := WorldPicker.new()
	add_root_node(picker)
	await get_scene_tree().process_frame
	picker.set_camera(camera)
	var first: WorldPicker.GroundPickResult = picker.pick_ground(VIEWPORT_SIZE * 0.5)
	var second: WorldPicker.GroundPickResult = picker.pick_ground(VIEWPORT_SIZE * 0.5)
	assert_not_null(first)
	assert_true(first == second, "same-screen ground pick returns cached result")
	var third: WorldPicker.GroundPickResult = picker.pick_ground(VIEWPORT_SIZE * 0.5 + Vector2(40.0, 20.0))
	assert_true(third != first, "different screen position performs a fresh pick")
	picker.set_camera(null)
	assert_null(picker.pick_ground(VIEWPORT_SIZE * 0.5).collider, "no camera yields safe empty pick")


func test_camera_rig_at_rest_dirty_check_and_controls_preserved() -> void:
	GameSettings.set_save_path_override("/tmp/opencode/test_camera_settings.cfg")
	GameSettings.reset_defaults("/tmp/opencode/test_camera_settings.cfg")
	var rig := _make_rig(Vector3(2.0, 0.0, -1.0))
	await get_scene_tree().process_frame
	var camera: Camera3D = rig.get_camera()
	assert_not_null(camera)
	assert_almost_eq(camera.fov, RtsCameraController.CAMERA_FOV_DEGREES, 0.001)
	assert_almost_eq(camera.near, RtsCameraController.CAMERA_NEAR, 0.001)
	assert_almost_eq(camera.far, RtsCameraController.CAMERA_FAR, 0.001)
	assert_true(bool(rig.get("_applied_valid")), "initial transform applied")
	var rest_rig_pos: Vector3 = rig.position
	var rest_cam_pos: Vector3 = camera.position
	var focus_before: Vector3 = rig.get_focus_point()
	for _i: int in range(5):
		rig._process(1.0 / 60.0)
	assert_eq(rig.get_focus_point(), focus_before, "at-rest focus unchanged")
	assert_eq(rig.position, rest_rig_pos, "at-rest rig position untouched")
	assert_eq(camera.position, rest_cam_pos, "at-rest camera position untouched")
	# Immediate focus/zoom/rotate APIs still apply immediately or smooth correctly.
	rig.set_focus_immediate(Vector3(4.0, 0.0, -3.0))
	assert_eq(rig.get_focus_point(), Vector3(4.0, 0.0, -3.0))
	assert_almost_eq(camera.position.y, 32.0 * sin(deg_to_rad(52.0)), 0.01)
	rig.zoom_by(1.0)
	for _i: int in range(240):
		rig._process(1.0 / 60.0)
	assert_true(bool(rig.get("_applied_valid")))
	var distance_after_zoom: float = float(rig.get("_distance_current"))
	assert_true(distance_after_zoom < 32.0, "zoom in reduces distance")
	rig.rotate_by(0.5)
	assert_almost_eq(rig.get_yaw_radians(), wrapf(deg_to_rad(35.0) + 0.5, -PI, PI), 0.001)
	rig.configure_bounds(Rect2(-10.0, -10.0, 20.0, 20.0))
	rig.pan_by_world_offset(Vector3(100.0, 0.0, 100.0))
	for _i: int in range(240):
		rig._process(1.0 / 60.0)
	var clamped: Vector3 = rig.get_focus_point()
	assert_less_equal(clamped.x, 10.001, "focus clamped to configured bounds X")
	assert_less_equal(clamped.z, 10.001, "focus clamped to configured bounds Z")
	GameSettings.set_save_path_override("")
