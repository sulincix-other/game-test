extends "res://tests/framework/test_case.gd"
## Unit tests for the behind-building character markers: pure occlusion/projection
## math plus the screen-space layer with a stub world and camera.

const MarkerMath: Script = preload("res://scripts/presentation/skirmish/behind_building_marker_math.gd")


class StubBuilding:
	extends Node3D
	var entity_id: int = 10
	var owner_player_id: int = 1
	var footprint: Vector2 = Vector2(4.0, 4.0)
	var yaw: float = 0.0
	var alive: bool = true
	var constructed: bool = true
	var visual_root: Node3D = null

	func get_entity_kind() -> StringName:
		return &"building"

	func is_alive() -> bool:
		return alive

	func is_constructed() -> bool:
		return constructed

	func get_footprint_half_extents() -> Vector2:
		return footprint * 0.5

	func get_yaw() -> float:
		return yaw

	func get_visual_root() -> Node3D:
		return visual_root

	func get_selection_radius() -> float:
		return maxf(footprint.x, footprint.y) * 0.5


class StubUnit:
	extends Node3D
	var entity_id: int = 20
	var owner_player_id: int = 1
	var alive: bool = true
	var selected: bool = false
	var hero: bool = false
	var radius: float = 0.45

	func get_entity_kind() -> StringName:
		return &"unit"

	func is_alive() -> bool:
		return alive

	func is_selected() -> bool:
		return selected

	func is_hero() -> bool:
		return hero

	func is_naval() -> bool:
		return false

	func get_selection_radius() -> float:
		return radius


class StubWorld:
	extends Node3D
	var entities: Array = []
	var hidden_ids: Dictionary = {}

	func get_selectables() -> Array:
		return entities

	func is_entity_visible_to(_player_id: int, entity: Variant) -> bool:
		var node: Node = entity as Node
		if node == null:
			return true
		var raw: Variant = node.get("entity_id")
		return not hidden_ids.has(int(raw)) if raw is int else true

	func is_hostile(first: int, second: int) -> bool:
		return first > 0 and second > 0 and first != second


func _make_building(entity_id: int, position: Vector3, height: float = 10.0) -> StubBuilding:
	var building := StubBuilding.new()
	building.entity_id = entity_id
	building.position = position
	var visual := Node3D.new()
	visual.name = "VisualRoot"
	building.add_child(visual)
	var mesh_instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(4.0, height, 4.0)
	mesh_instance.mesh = box
	mesh_instance.position = Vector3(0.0, height * 0.5, 0.0)
	visual.add_child(mesh_instance)
	building.visual_root = visual
	add_root_node(building)
	return building


func _make_unit(entity_id: int, position: Vector3, owner_id: int = 1, hero: bool = false) -> StubUnit:
	var unit := StubUnit.new()
	unit.entity_id = entity_id
	unit.owner_player_id = owner_id
	unit.hero = hero
	unit.position = position
	add_root_node(unit)
	return unit


func test_segment_intersects_building_prism_with_rotation_and_height() -> void:
	var camera := Vector3(0.0, 20.0, 20.0)
	var target := Vector3(0.0, 0.9, 0.0)
	# Building between camera and target: ray descends through its prism.
	assert_true(
		MarkerMath.segment_intersects_building(
			camera, target, Vector3(0.0, 0.0, 2.0), Vector2(2.0, 2.0), 0.0, 0.0, 10.0
		),
		"building between camera and unit occludes"
	)
	assert_false(
		MarkerMath.segment_intersects_building(
			camera, target, Vector3(0.0, 0.0, 4.0), Vector2(1.0, 1.0), 0.0, 0.0, 1.0
		),
		"roof below the camera-to-unit ray does not occlude"
	)
	assert_false(
		MarkerMath.segment_intersects_building(
			camera, target, Vector3(0.0, 0.0, -8.0), Vector2(2.0, 2.0), 0.0, 0.0, 10.0
		),
		"building behind the unit never occludes"
	)
	# Rotated OBB: half extents (0.6, 3.0) miss the off-centre ray at yaw 0
	# but hit once rotated 90 degrees.
	var offset_target := Vector3(0.5, 0.9, 0.0)
	assert_false(
		MarkerMath.segment_intersects_building(
			camera, offset_target, Vector3(1.8, 0.0, 2.0), Vector2(0.6, 3.0), 0.0, 0.0, 10.0
		),
		"yaw 0 narrow box misses the ray"
	)
	assert_true(
		MarkerMath.segment_intersects_building(
			camera, offset_target, Vector3(1.8, 0.0, 2.0), Vector2(0.6, 3.0), PI * 0.5, 0.0, 10.0
		),
		"yaw 90 long box crosses the ray"
	)
	assert_false(
		MarkerMath.segment_intersects_building(
			camera, target, Vector3(0.0, 0.0, 2.0), Vector2.ZERO, 0.0, 0.0, 10.0
		),
		"invalid zero footprint never occludes"
	)


func test_marker_metrics_clamp_and_screen_bounds() -> void:
	var near_height: float = MarkerMath.marker_height_px(5.0, 45.0, 900.0)
	var far_height: float = MarkerMath.marker_height_px(200.0, 45.0, 900.0)
	assert_eq(near_height, MarkerMath.HEIGHT_MAX_PX, "near camera clamps to max silhouette height")
	assert_eq(far_height, MarkerMath.HEIGHT_MIN_PX, "far camera clamps to min silhouette height")
	var normal_height: float = MarkerMath.marker_height_px(100.0, 45.0, 900.0)
	var hero_height: float = MarkerMath.marker_height_px(100.0, 45.0, 900.0, true)
	assert_greater(hero_height, normal_height, "hero silhouette scales slightly larger")
	assert_eq(MarkerMath.marker_height_px(30.0, 45.0, 0.0), 0.0, "zero viewport height yields no marker")
	assert_true(MarkerMath.is_on_screen(Vector2(100.0, 100.0), Vector2(800.0, 600.0)), "inside viewport")
	assert_true(MarkerMath.is_on_screen(Vector2(-5.0, 10.0), Vector2(800.0, 600.0)), "margin keeps edge markers")
	assert_false(MarkerMath.is_on_screen(Vector2(-50.0, 10.0), Vector2(800.0, 600.0)), "outside margin rejected")
	assert_false(MarkerMath.is_on_screen(Vector2(NAN, 0.0), Vector2(800.0, 600.0)), "non-finite rejected")


func test_layer_marks_only_visible_units_occluded_by_visible_buildings() -> void:
	var world := StubWorld.new()
	add_root_node(world)
	var camera := Camera3D.new()
	camera.position = Vector3(0.0, 20.0, 20.0)
	add_root_node(camera)
	camera.look_at(Vector3(0.0, 0.9, 0.0), Vector3.UP)
	camera.current = true
	var building: StubBuilding = _make_building(10, Vector3(0.0, 0.0, 2.0))
	var hidden_behind: StubUnit = _make_unit(20, Vector3(0.0, 0.0, 0.0))
	var in_front: StubUnit = _make_unit(21, Vector3(0.0, 0.0, 8.0), 1, true)
	var fogged: StubUnit = _make_unit(22, Vector3(0.5, 0.0, 0.0), 2)
	var enemy_behind: StubUnit = _make_unit(23, Vector3(-0.5, 0.0, 0.0), 2)
	hidden_behind.selected = true
	world.entities = [building, hidden_behind, in_front, fogged, enemy_behind]
	world.hidden_ids[22] = true
	var layer := BehindBuildingMarkerLayer.new()
	add_root_node(layer)
	layer.configure(world, func() -> Camera3D: return camera, 1)
	layer.set_auto_process(false)
	layer.advance(0.1)
	assert_eq(layer.get_layer_index(), BehindBuildingMarkerLayer.LAYER_INDEX)
	assert_true(layer.get_paint_canvas() != null, "paint canvas exists")
	assert_true(layer.is_canvas_visible(), "canvas visible while enabled")
	assert_eq(layer.get_occluder_count(), 1, "one visible building occluder")
	assert_eq(layer.get_marked_ids(), [20, 23] as Array[int], "only visible units behind the building are marked")
	assert_true(layer.has_mark(20) and layer.has_mark(23), "own and enemy behind units marked")
	assert_false(layer.has_mark(21), "unit in front of the building is not marked")
	assert_false(layer.has_mark(22), "fog-hidden unit is never marked")
	assert_true(layer.is_mark_selected(20), "selected state carried to the marker")
	assert_false(layer.is_mark_selected(23), "unselected enemy marker stays unselected")
	assert_greater(layer.get_mark_height_px(20), 0.0, "marker has readable pixel height")
	assert_true(layer.get_mark_screen_position(20).is_finite(), "marker projects to screen")
	var own_color: Color = layer.get_mark_color(20)
	var enemy_color: Color = layer.get_mark_color(23)
	assert_true(own_color != enemy_color, "enemy marker uses distinct hostile color")
	# Moving the building behind the unit clears every mark.
	building.position = Vector3(0.0, 0.0, -8.0)
	layer.advance(0.1)
	assert_eq(layer.get_mark_count(), 0, "no marks when buildings no longer occlude")
	# Restoring it and hiding the building in fog also clears occluders/marks.
	building.position = Vector3(0.0, 0.0, 2.0)
	world.hidden_ids[10] = true
	layer.advance(0.1)
	assert_eq(layer.get_occluder_count(), 0, "fog-hidden building does not occlude")
	assert_eq(layer.get_mark_count(), 0, "no marks behind an invisible building")
	world.hidden_ids.erase(10)
	layer.advance(0.1)
	assert_eq(layer.get_marked_ids(), [20, 23] as Array[int], "marks return once the building is visible")
	# Display disable clears markers and hides the canvas.
	layer.set_display_enabled(false)
	assert_false(layer.is_canvas_visible(), "canvas hidden when disabled")
	assert_eq(layer.get_mark_count(), 0, "disabled layer drops marks")
	layer.set_display_enabled(true)
	layer.advance(0.1)
	assert_eq(layer.get_mark_count(), 2, "re-enabled layer repaints marks")
	layer.clear_all()
	assert_eq(layer.get_mark_count(), 0, "clear_all drops marks")
	assert_eq(layer.get_clock(), 0.0, "clear_all resets clock")
