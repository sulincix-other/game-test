extends "res://tests/framework/test_case.gd"
## Unit tests for SkirmishMinimap: coordinate mapping, blips, camera footprint,
## left-click/drag focus and right-click move orders (stubbed world/camera).


class StubEntity extends Node3D:
	var entity_id: int = 0
	var owner_player_id: int = 0
	var entity_kind: StringName = &"unit"
	var selected: bool = false
	var resource_kind: StringName = &""

	func get_entity_kind() -> StringName:
		return entity_kind

	func is_alive() -> bool:
		return true

	func is_selected() -> bool:
		return selected


class StubWorld extends Node3D:
	var bounds: Rect2 = Rect2(-20.0, -17.0, 40.0, 34.0)
	var selectables: Array = []
	var moves: Array = []
	var move_ok: bool = true

	func get_bounds() -> Rect2:
		return bounds

	func get_selectables() -> Array:
		return selectables

	func request_move(player_id: int, entity_ids: Array[int], destination: Vector3) -> bool:
		moves.append({"player_id": player_id, "entity_ids": entity_ids, "destination": destination})
		return move_ok


class StubSelection extends RefCounted:
	var selected: Array = []

	func has_entity(entity: Variant) -> bool:
		return selected.has(entity)

	func get_owned_unit_ids(player_id: int) -> Array[int]:
		var ids: Array[int] = []
		for entity: Variant in selected:
			if StringName(entity.get_entity_kind()) == &"unit" and int(entity.owner_player_id) == player_id:
				ids.append(int(entity.entity_id))
		return ids


class StubController extends RefCounted:
	func get_local_owner_id() -> int:
		return 1


class StubRig extends Node:
	var focus_calls: Array[Vector3] = []
	var camera: Camera3D = null

	func set_focus_immediate(point: Vector3) -> void:
		focus_calls.append(point)

	func get_camera() -> Camera3D:
		return camera

	func get_focus_point() -> Vector3:
		return focus_calls[-1] if not focus_calls.is_empty() else Vector3.ZERO


func _spawn_minimap() -> SkirmishMinimap:
	var minimap := SkirmishMinimap.new()
	minimap.name = "Minimap"
	add_root_node(minimap)
	minimap.size = SkirmishMinimap.PANEL_SIZE
	return minimap


func _make_entity(
	parent: Node, id: int, owner_id: int, kind: StringName, pos: Vector3, rkind: StringName = &""
) -> StubEntity:
	var entity := StubEntity.new()
	entity.entity_id = id
	entity.owner_player_id = owner_id
	entity.entity_kind = kind
	entity.resource_kind = rkind
	entity.position = pos
	parent.add_child(entity)
	return entity


func test_null_safe_before_configure_and_coordinate_roundtrip() -> void:
	var minimap: SkirmishMinimap = _spawn_minimap()
	assert_eq(minimap.world_to_minimap(Vector3(1, 0, 2)), Vector2.ZERO, "unconfigured world maps to ZERO")
	assert_eq(minimap.minimap_to_world(Vector2(50, 50)), Vector3.ZERO, "unconfigured minimap maps to ZERO")
	assert_true(minimap.get_last_blips().is_empty())
	assert_eq(minimap.get_view_polygon().size(), 0)
	assert_eq(
		minimap.get_blip_counts(),
		{"own_units": 0, "own_buildings": 0, "enemy_units": 0, "enemy_buildings": 0, "resources": 0}
	)
	assert_false(minimap.handle_minimap_click(minimap.get_map_rect().get_center(), MOUSE_BUTTON_LEFT))
	minimap.refresh()
	assert_true(minimap.get_map_rect().size.x > 150.0 and is_equal_approx(minimap.get_map_rect().size.x, minimap.get_map_rect().size.y), "inner map is a large square")

	var world := StubWorld.new()
	add_root_node(world)
	minimap.configure(world, null)
	var map: Rect2 = minimap.get_map_rect()
	assert_eq(minimap.world_to_minimap(Vector3(-20, 0, -17)), map.position, "min corner")
	assert_eq(minimap.world_to_minimap(Vector3(20, 0, 17)), map.end, "max corner")
	assert_eq(minimap.world_to_minimap(Vector3(0, 5, 0)), map.get_center(), "center maps to center")
	var samples: Array[Vector3] = [
		Vector3(-20, 0, -17), Vector3(20, 0, 17), Vector3(-11.5, 3, 4.25),
		Vector3(7.75, 0, -12.5), Vector3(0, 0, 0),
	]
	for sample: Vector3 in samples:
		var mapped: Vector2 = minimap.world_to_minimap(sample)
		var back: Vector3 = minimap.minimap_to_world(mapped)
		assert_almost_eq(back.x, sample.x, 0.01, "x roundtrip")
		assert_almost_eq(back.z, sample.z, 0.01, "z roundtrip")
		assert_almost_eq(back.y, 0.0, 0.001, "ground plane y")
	# Out-of-bounds world positions clamp to the inner map.
	assert_eq(minimap.world_to_minimap(Vector3(-500, 0, 500)), Vector2(map.position.x, map.end.y), "world clamp")
	# Out-of-bounds minimap clicks clamp to world bounds.
	var low_left: Vector3 = minimap.minimap_to_world(Vector2(-999, -999))
	assert_almost_eq(low_left.x, -20.0, 0.001)
	assert_almost_eq(low_left.z, -17.0, 0.001)
	var far_right: Vector3 = minimap.minimap_to_world(Vector2(999, 999))
	assert_almost_eq(far_right.x, 20.0, 0.001)
	assert_almost_eq(far_right.z, 17.0, 0.001)
	# Invalid bounds and non-finite inputs fail safely.
	world.bounds = Rect2()
	assert_eq(minimap.world_to_minimap(Vector3(1, 0, 1)), Vector2.ZERO)
	assert_eq(minimap.minimap_to_world(map.get_center()), Vector3.ZERO)
	world.bounds = Rect2(-20.0, -17.0, 40.0, 34.0)
	assert_eq(minimap.world_to_minimap(Vector3(NAN, 0, 0)), Vector2.ZERO, "NaN guard")
	assert_eq(minimap.minimap_to_world(Vector2(INF, 0)), Vector3.ZERO, "INF guard")
	# Detached node without world still null-safe after configure(null, null).
	minimap.configure(null, null)
	minimap.refresh()
	assert_true(minimap.get_last_blips().is_empty())


func test_blip_counts_kinds_positions_and_selected_flags() -> void:
	var minimap: SkirmishMinimap = _spawn_minimap()
	var world := StubWorld.new()
	add_root_node(world)
	var own_unit := _make_entity(world, 1, 1, &"unit", Vector3(-5, 0, 2))
	var own_building := _make_entity(world, 2, 1, &"building", Vector3(-8, 0, -4))
	var enemy_unit := _make_entity(world, 3, 2, &"unit", Vector3(9, 0, 5))
	var enemy_building := _make_entity(world, 4, 2, &"building", Vector3(12, 0, -8))
	var wood := _make_entity(world, 5, 0, &"resource_node", Vector3(-14, 0, 0), &"wood")
	var stone := _make_entity(world, 6, 0, &"resource_node", Vector3(2, 0, 10), &"stone")
	var gold := _make_entity(world, 7, 0, &"resource_node", Vector3(15, 0, 12), &"gold")
	world.selectables = [own_unit, own_building, enemy_unit, enemy_building, wood, stone, gold]
	var selection := StubSelection.new()
	selection.selected = [own_unit, own_building]
	minimap.configure(world, null, selection, StubController.new())
	minimap.refresh()
	assert_eq(
		minimap.get_blip_counts(),
		{"own_units": 1, "own_buildings": 1, "enemy_units": 1, "enemy_buildings": 1, "resources": 3},
		"blip counts reflect all categories"
	)
	var blips: Array[Dictionary] = minimap.get_last_blips()
	assert_eq(blips.size(), 7)
	var selected_positions: Array[Vector3] = []
	var resource_kinds: Array[StringName] = []
	for blip: Dictionary in blips:
		assert_true(blip.has("kind") and blip.has("owner") and blip.has("world_position"), "blip contract keys")
		assert_true(blip.has("minimap_position") and blip.has("selected"), "blip contract keys")
		var pos: Vector3 = blip.get("world_position") as Vector3
		assert_true(blip.get("minimap_position") == minimap.world_to_minimap(pos), "minimap position maps world pos")
		if bool(blip.get("selected", false)):
			selected_positions.append(pos)
		if StringName(str(blip.get("kind", &""))) == &"resource":
			resource_kinds.append(StringName(str(blip.get("resource_kind", &""))))
			assert_eq(int(blip.get("owner", -1)), 0, "resources are neutral")
	assert_eq(selected_positions.size(), 2, "only selected own entities are flagged")
	assert_eq(selected_positions[0], Vector3(-5, 0, 2))
	assert_eq(selected_positions[1], Vector3(-8, 0, -4))
	assert_true(resource_kinds.has(&"wood") and resource_kinds.has(&"stone") and resource_kinds.has(&"gold"))
	# advance() refreshes on its 0.1s cadence.
	var extra := _make_entity(world, 8, 1, &"unit", Vector3(0, 0, 0))
	world.selectables.append(extra)
	minimap.advance(0.05)
	assert_eq(minimap.get_last_blips().size(), 7, "not refreshed before interval")
	minimap.advance(0.06)
	assert_eq(int(minimap.get_blip_counts().get("own_units", 0)), 2, "advance refreshes blips")


func test_left_click_drag_focus_camera_and_outside_clicks_ignored() -> void:
	var minimap: SkirmishMinimap = _spawn_minimap()
	var world := StubWorld.new()
	add_root_node(world)
	var rig := StubRig.new()
	add_root_node(rig)
	minimap.configure(world, rig, StubSelection.new(), StubController.new())
	var map: Rect2 = minimap.get_map_rect()
	var center: Vector2 = map.get_center()
	assert_true(minimap.handle_minimap_click(center, MOUSE_BUTTON_LEFT), "left click inside map handled")
	assert_eq(rig.focus_calls.size(), 1)
	assert_almost_eq(rig.focus_calls[0].x, 0.0, 0.01, "center focuses world origin x")
	assert_almost_eq(rig.focus_calls[0].z, 0.0, 0.01, "center focuses world origin z")
	var lower_right: Vector2 = map.position + map.size * Vector2(0.75, 0.75)
	assert_true(minimap.handle_minimap_drag(lower_right), "drag inside map handled")
	assert_eq(rig.focus_calls.size(), 2)
	assert_almost_eq(rig.focus_calls[1].x, 10.0, 0.05, "75% x maps to east quarter")
	assert_almost_eq(rig.focus_calls[1].z, 8.5, 0.05, "75% z maps to south quarter")
	# Clicks outside the inner map rect are ignored (title band / outside panel).
	assert_false(minimap.handle_minimap_click(Vector2(map.position.x + 20.0, 10.0), MOUSE_BUTTON_LEFT), "title band ignored")
	assert_false(minimap.handle_minimap_click(Vector2(500.0, 500.0), MOUSE_BUTTON_LEFT), "outside panel ignored")
	assert_false(minimap.handle_minimap_click(center, MOUSE_BUTTON_MIDDLE), "other buttons ignored")
	assert_false(minimap.handle_minimap_drag(Vector2(1.0, 1.0)))
	assert_eq(rig.focus_calls.size(), 2, "ignored clicks do not move the camera")
	# GUI input path: press, drag, release on the minimap.
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = center
	minimap._gui_input(press)
	assert_eq(rig.focus_calls.size(), 3, "GUI press focuses camera")
	var motion := InputEventMouseMotion.new()
	motion.position = map.position + map.size * Vector2(0.25, 0.25)
	minimap._gui_input(motion)
	assert_eq(rig.focus_calls.size(), 4, "GUI drag pans camera")
	assert_almost_eq(rig.focus_calls[3].x, -10.0, 0.05)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = motion.position
	minimap._gui_input(release)
	minimap._gui_input(motion)
	assert_eq(rig.focus_calls.size(), 4, "drag stops after release")


func test_right_click_orders_selected_units_to_move_with_feedback() -> void:
	var minimap: SkirmishMinimap = _spawn_minimap()
	var world := StubWorld.new()
	add_root_node(world)
	var rig := StubRig.new()
	add_root_node(rig)
	var selection := StubSelection.new()
	var unit_a := _make_entity(world, 11, 1, &"unit", Vector3.ZERO)
	var worker := _make_entity(world, 12, 1, &"unit", Vector3(1, 0, 0))
	var enemy := _make_entity(world, 13, 2, &"unit", Vector3(2, 0, 0))
	selection.selected = [unit_a, worker, enemy]
	minimap.configure(world, rig, selection, StubController.new())
	var feedback_log: Array = []
	minimap.feedback.connect(func(message: String, is_error: bool) -> void:
		feedback_log.append({"message": message, "is_error": is_error})
	)
	var map: Rect2 = minimap.get_map_rect()
	var click_point: Vector2 = map.position + map.size * Vector2(0.25, 0.75)
	assert_true(minimap.handle_minimap_click(click_point, MOUSE_BUTTON_RIGHT), "right click inside map handled")
	assert_eq(world.moves.size(), 1, "world.request_move called once")
	var move: Dictionary = world.moves[0]
	assert_eq(int(move.get("player_id", 0)), 1)
	assert_eq(move.get("entity_ids"), [11, 12], "only selected own units are ordered (no enemy)")
	var destination: Vector3 = move.get("destination") as Vector3
	assert_almost_eq(destination.x, -10.0, 0.05, "destination x matches click")
	assert_almost_eq(destination.z, 8.5, 0.05, "destination z matches click")
	assert_true(feedback_log.is_empty(), "accepted move has no error feedback")
	assert_eq(rig.focus_calls.size(), 0, "right click does not move the camera")
	# Rejected move -> error feedback, click still consumed.
	world.move_ok = false
	assert_true(minimap.handle_minimap_click(map.get_center(), MOUSE_BUTTON_RIGHT))
	assert_eq(world.moves.size(), 2)
	assert_true(not feedback_log.is_empty() and bool((feedback_log[-1] as Dictionary).get("is_error", false)))
	# No selected own units -> feedback error, no world call, still consumed inside map.
	selection.selected = [enemy]
	feedback_log.clear()
	assert_true(minimap.handle_minimap_click(map.get_center(), MOUSE_BUTTON_RIGHT), "inside map still consumed")
	assert_eq(world.moves.size(), 2, "no move request without own units")
	assert_true(not feedback_log.is_empty() and bool((feedback_log[-1] as Dictionary).get("is_error", false)))
	# Outside the inner map is ignored.
	assert_false(minimap.handle_minimap_click(Vector2(2.0, 2.0), MOUSE_BUTTON_RIGHT))
	assert_eq(world.moves.size(), 2)
	# GUI right-click path reaches world too.
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	right.position = map.get_center()
	selection.selected = [unit_a]
	minimap._gui_input(right)
	assert_eq(world.moves.size(), 3, "GUI right-click issues move order")


func test_view_polygon_size_4_with_camera_and_fallback_marker() -> void:
	var minimap: SkirmishMinimap = _spawn_minimap()
	var world := StubWorld.new()
	add_root_node(world)
	var rig := StubRig.new()
	add_root_node(rig)
	minimap.configure(world, rig, StubSelection.new(), StubController.new())
	minimap.refresh()
	assert_eq(minimap.get_view_polygon().size(), 0, "no camera -> no polygon")
	assert_true(minimap.has_camera_marker(), "focus fallback marker shown without camera")
	assert_true(minimap.get_camera_marker().is_equal_approx(minimap.world_to_minimap(Vector3.ZERO)), "fallback uses rig focus")
	# Fallback small marker at camera focus when the camera is unavailable.
	rig.focus_calls.append(Vector3(5.0, 0.0, -5.0))
	minimap.refresh()
	assert_true(minimap.has_camera_marker(), "fallback marker appears with focus point")
	assert_true(minimap.get_camera_marker().is_equal_approx(minimap.world_to_minimap(Vector3(5.0, 0.0, -5.0))))
	# Real camera in the tree -> 4-point footprint inside the inner map rect.
	var camera := Camera3D.new()
	add_root_node(camera)
	camera.position = Vector3(0.0, 26.0, 16.0)
	camera.rotation_degrees = Vector3(-55.0, 0.0, 0.0)
	camera.fov = 45.0
	camera.current = true
	rig.camera = camera
	minimap.refresh()
	var polygon: PackedVector2Array = minimap.get_view_polygon()
	assert_eq(polygon.size(), 4, "camera footprint has four corners")
	var map: Rect2 = minimap.get_map_rect()
	var expanded: Rect2 = map.grow(0.5)
	var area2: float = 0.0
	for index: int in range(4):
		assert_true(expanded.has_point(polygon[index]), "polygon corner %d lies on the minimap" % index)
		var a: Vector2 = polygon[index]
		var b: Vector2 = polygon[(index + 1) % 4]
		area2 += a.x * b.y - b.x * a.y
	assert_greater(absf(area2), 1.0, "view polygon has non-zero area")
	assert_false(minimap.has_camera_marker(), "polygon replaces the fallback marker")
