extends "res://tests/framework/test_case.gd"
## Unit tests for minimap mountain/hill rendering data: pure shape projection
## (`MinimapTerrainLayer.build_shapes` via `SkirmishMinimap.get_terrain_feature_shapes`),
## palette, snow threshold, counts, legacy empty definitions and world-bounds
## projection consistency.


class StubWorld extends Node3D:
	var bounds: Rect2 = Rect2(-20.0, -17.0, 40.0, 34.0)
	var definition: MapDefinition = null

	func get_bounds() -> Rect2:
		return bounds

	func get_selectables() -> Array:
		return []

	func get_map_definition() -> MapDefinition:
		return definition


func _spawn_minimap() -> SkirmishMinimap:
	var minimap := SkirmishMinimap.new()
	minimap.name = "Minimap"
	add_root_node(minimap)
	minimap.size = SkirmishMinimap.PANEL_SIZE
	return minimap


func _make_definition() -> MapDefinition:
	var definition := MapDefinition.new()
	definition.terrain_seed = 317
	definition.mountain_centers = PackedVector2Array([Vector2(-8.0, -4.0), Vector2(10.0, 6.0)])
	definition.mountain_radii = PackedFloat32Array([6.0, 4.0])
	definition.mountain_heights = PackedFloat32Array([8.0, 4.0])
	definition.hill_centers = PackedVector2Array([Vector2(2.0, -10.0), Vector2(-12.0, 8.0)])
	definition.hill_radii = PackedFloat32Array([5.0, 3.0])
	definition.hill_heights = PackedFloat32Array([1.5, 1.0])
	return definition


func _expected_point(world: Vector2, bounds: Rect2, map: Rect2) -> Vector2:
	var nx: float = (world.x - bounds.position.x) / bounds.size.x
	var nz: float = (world.y - bounds.position.y) / bounds.size.y
	return Vector2(map.position.x + nx * map.size.x, map.position.y + nz * map.size.y)


func test_shapes_project_mountains_and_hills_with_counts_colors_and_snow() -> void:
	var minimap: SkirmishMinimap = _spawn_minimap()
	var definition: MapDefinition = _make_definition()
	minimap.set_map_definition(definition)
	assert_true(minimap.has_terrain_feature_rendering(), "definition with features reports rendering")
	assert_eq(
		minimap.get_terrain_feature_counts(),
		{"mountains": 2, "hills": 2, "snow_caps": 1},
		"counts reflect two mountains, one tall enough for snow, and two hills"
	)
	var shapes: Array[Dictionary] = minimap.get_terrain_feature_shapes()
	assert_eq(shapes.size(), 4, "two hills plus two mountains")
	assert_eq(StringName(shapes[0]["kind"]), &"hill", "hills are listed first")
	assert_eq(StringName(shapes[1]["kind"]), &"hill", "second hill follows")
	assert_eq(StringName(shapes[2]["kind"]), &"mountain", "mountain follows hills")
	assert_eq(StringName(shapes[3]["kind"]), &"mountain", "second mountain follows")
	var bounds: Rect2 = Rect2(-22.0, -19.0, 44.0, 38.0)
	var map: Rect2 = minimap.get_map_rect()
	var hill: Dictionary = shapes[0]
	assert_eq(hill["world_center"], Vector2(2.0, -10.0), "hill world center kept")
	var expected_hill_center: Vector2 = _expected_point(Vector2(2.0, -10.0), bounds, map)
	assert_true((hill["center"] as Vector2).is_equal_approx(expected_hill_center), "hill projects through minimap bounds")
	assert_almost_eq(float(hill["radius"]), 5.0 * ((map.size.x / bounds.size.x) + (map.size.y / bounds.size.y)) * 0.5, 0.001)
	assert_almost_eq(float(hill["height"]), 1.5, 0.0001)
	assert_eq(hill["fill_color"], Color(MinimapTerrainLayer.COLOR_HILL_FILL, MinimapTerrainLayer.COLOR_HILL_FILL_ALPHA))
	assert_eq(hill["rim_color"], Color(MinimapTerrainLayer.COLOR_HILL_RIM, MinimapTerrainLayer.COLOR_HILL_RIM_ALPHA))
	var snowy: Dictionary = shapes[2]
	assert_eq(snowy["world_center"], Vector2(-8.0, -4.0), "mountain world center kept")
	var expected_mountain_center: Vector2 = _expected_point(Vector2(-8.0, -4.0), bounds, map)
	assert_true((snowy["center"] as Vector2).is_equal_approx(expected_mountain_center), "mountain projects through minimap bounds")
	assert_almost_eq(float(snowy["height"]), 8.0, 0.0001)
	assert_true(bool(snowy["has_snow"]), "height 8 reaches snow threshold")
	assert_almost_eq(float(snowy["core_radius"]), float(snowy["radius"]) * TerrainShape.MOUNTAIN_CORE_FRACTION, 0.001, "core radius uses blocking fraction")
	assert_eq(snowy["skirt_color"], Color(MinimapTerrainLayer.COLOR_MOUNTAIN_SKIRT, MinimapTerrainLayer.COLOR_MOUNTAIN_SKIRT_ALPHA))
	assert_eq(snowy["core_color"], Color(MinimapTerrainLayer.COLOR_MOUNTAIN_CORE, MinimapTerrainLayer.COLOR_MOUNTAIN_CORE_ALPHA))
	assert_eq(snowy["rim_color"], MinimapTerrainLayer.COLOR_MOUNTAIN_RIM)
	assert_eq(snowy["snow_color"], MinimapTerrainLayer.COLOR_MOUNTAIN_SNOW)
	var low: Dictionary = shapes[3]
	assert_eq(low["world_center"], Vector2(10.0, 6.0))
	assert_false(bool(low["has_snow"]), "height 4 stays below snow threshold")
	assert_true((low["center"] as Vector2).is_equal_approx(_expected_point(Vector2(10.0, 6.0), bounds, map)))


func test_legacy_null_and_mismatched_definitions_are_safe() -> void:
	var minimap: SkirmishMinimap = _spawn_minimap()
	assert_false(minimap.has_terrain_feature_rendering(), "unconfigured minimap draws no terrain features")
	assert_true(minimap.get_terrain_feature_shapes().is_empty(), "no definition yields no shapes")
	assert_eq(minimap.get_terrain_feature_counts(), {"mountains": 0, "hills": 0, "snow_caps": 0})
	var legacy := MapDefinition.new()
	minimap.set_map_definition(legacy)
	assert_false(minimap.has_terrain_feature_rendering(), "legacy definition with empty fields stays plain")
	assert_true(minimap.get_terrain_feature_shapes(legacy).is_empty(), "explicit legacy definition is empty")
	var mismatched := MapDefinition.new()
	mismatched.mountain_centers = PackedVector2Array([Vector2(-5.0, 0.0), Vector2(5.0, 0.0)])
	mismatched.mountain_radii = PackedFloat32Array([4.0])
	mismatched.mountain_heights = PackedFloat32Array([7.0, 9.0, 3.0])
	mismatched.hill_centers = PackedVector2Array([Vector2(0.0, 4.0)])
	mismatched.hill_radii = PackedFloat32Array([3.0])
	mismatched.hill_heights = PackedFloat32Array()
	var shapes: Array[Dictionary] = minimap.get_terrain_feature_shapes(mismatched)
	assert_eq(shapes.size(), 1, "parallel arrays truncate to the shortest usable entry")
	assert_eq(StringName(shapes[0]["kind"]), &"mountain", "only the complete mountain entry survives")
	assert_true(bool(shapes[0]["has_snow"]), "valid height preserved")
	assert_eq(minimap.get_terrain_feature_counts().get("mountains", -1), 0, "counts read the active minimap definition")


func test_world_bounds_projection_and_painter_smoke() -> void:
	var minimap: SkirmishMinimap = _spawn_minimap()
	var definition: MapDefinition = _make_definition()
	var world := StubWorld.new()
	world.bounds = Rect2(-10.0, -10.0, 20.0, 20.0)
	world.definition = definition
	add_root_node(world)
	minimap.configure(world, null)
	assert_eq(minimap.get_map_definition(), definition, "world definition resolves lazily")
	var shapes: Array[Dictionary] = minimap.get_terrain_feature_shapes()
	assert_eq(shapes.size(), 4, "resolved world definition yields shapes")
	var map: Rect2 = minimap.get_map_rect()
	assert_true(
		(shapes[0]["center"] as Vector2).is_equal_approx(_expected_point(Vector2(2.0, -10.0), world.bounds, map)),
		"shapes use the world bounds transform"
	)
	minimap.set_map_definition(definition)
	await wait_physics_frames(2)
	await get_scene_tree().process_frame
	minimap.queue_redraw()
	await get_scene_tree().process_frame
	assert_eq(minimap.get_terrain_feature_counts().get("snow_caps", -1), 1, "redraw completes with snow-capped mountain")
