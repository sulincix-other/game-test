extends "res://tests/framework/test_case.gd"
## Unit tests for mountain/hill rendering in the procedural map preview:
## MapPreviewModel terrain normalization (`mountain_*`/`hill_*` arrays, dict
## lists, feature entries), MapPreviewModel.preview_from_definition projection
## from a MapDefinition, legacy/malformed safety and MapPreview control draw.


func _make_definition() -> MapDefinition:
	var definition := MapDefinition.new()
	definition.map_type_id = &"highlands"
	definition.biome = &"forest"
	definition.playable_bounds = Rect2(-20.0, -15.0, 40.0, 30.0)
	definition.ground_size = Vector2(40.0, 30.0)
	definition.water_center = Vector2(8.0, -8.0)
	definition.water_radius = 9.0
	definition.river_points = PackedVector2Array([Vector2(-18.0, -12.0), Vector2(-10.0, -8.0)])
	definition.spawn_points = PackedVector2Array([Vector2(-14.0, -10.0), Vector2(14.0, 10.0)])
	definition.mountain_centers = PackedVector2Array([Vector2(-8.0, -5.0), Vector2(10.0, 4.0)])
	definition.mountain_radii = PackedFloat32Array([6.0, 4.0])
	definition.mountain_heights = PackedFloat32Array([8.0, 4.0])
	definition.hill_centers = PackedVector2Array([Vector2(0.0, 10.0), Vector2(-10.0, 6.0)])
	definition.hill_radii = PackedFloat32Array([5.0, 3.0])
	definition.hill_heights = PackedFloat32Array([1.6, 0.8])
	return definition


func test_model_consumes_terrain_arrays_dicts_features_and_legacy() -> void:
	var preview: Dictionary = {
		"kind": &"highlands",
		"biome": &"highlands",
		"land": [{"center": Vector2.ZERO, "radius": 0.82}],
		"starts": [Vector2(-0.5, -0.4), Vector2(0.5, 0.4)],
		"mountain_centers": PackedVector2Array([Vector2(-0.3, -0.2), Vector2(0.35, 0.3)]),
		"mountain_radii": PackedFloat32Array([0.22, 0.14]),
		"mountain_heights": PackedFloat32Array([9.0, 3.5]),
		"hill_centers": PackedVector2Array([Vector2(0.1, -0.45), Vector2(-0.4, 0.4)]),
		"hill_radii": PackedFloat32Array([0.2, 0.12]),
		"hill_heights": PackedFloat32Array([1.8, 1.0]),
	}
	var model: Dictionary = MapPreview.build_draw_model(preview)
	assert_eq(model["has_data"], true, "terrain preview has data")
	assert_eq((model["mountains"] as Array).size(), 2, "two mountains from parallel arrays")
	assert_eq((model["hills"] as Array).size(), 2, "two hills from parallel arrays")
	var first: Dictionary = (model["mountains"] as Array)[0] as Dictionary
	assert_eq(first["center"], Vector2(-0.3, -0.2), "mountain center kept")
	assert_almost_eq(float(first["radius"]), 0.22, 0.0001)
	assert_almost_eq(float(first["core_radius"]), 0.22 * MapPreviewModel.MOUNTAIN_CORE_FRACTION, 0.0001, "core uses blocking fraction")
	assert_almost_eq(float(first["height"]), 9.0, 0.0001)
	assert_true(bool(first["has_snow"]), "height 9 gets a snow cap")
	assert_false(bool(((model["mountains"] as Array)[1] as Dictionary)["has_snow"]), "height 3.5 has no snow cap")
	var hill: Dictionary = (model["hills"] as Array)[0] as Dictionary
	assert_eq(hill["center"], Vector2(0.1, -0.45))
	assert_almost_eq(float(hill["radius"]), 0.2, 0.0001)
	assert_almost_eq(float(hill["height"]), 1.8, 0.0001)
	assert_eq(model, MapPreview.build_draw_model(preview), "terrain model is deterministic")
	var legacy: Dictionary = MapPreview.build_draw_model({"kind": &"mainland", "land": [{"center": Vector2.ZERO, "radius": 0.9}]})
	assert_eq((legacy["mountains"] as Array).size(), 0, "legacy preview has no mountains")
	assert_eq((legacy["hills"] as Array).size(), 0, "legacy preview has no hills")
	var alt: Dictionary = MapPreview.build_draw_model({
		"mountains": [
			{"center": Vector2(0.2, 0.1), "radius": 0.18, "height": 5.0},
			{"position": Vector2(-0.25, 0.3), "size": 0.15},
		],
		"hills": [{"center": Vector2(0.0, -0.2), "radius": 0.2}],
		"features": [
			{"kind": "peak", "center": Vector2(0.4, -0.4), "radius": 0.12, "height": 10.0},
			{"kind": "hill", "center": Vector2(-0.4, -0.3), "radius": 0.16},
			{"kind": "mountain", "radius": 0.2},
		],
		"mountain_centers": [Vector2(9.0, -9.0)],
		"mountain_radii": PackedFloat32Array([0.2]),
		"hill_centers": "bad",
		"hill_radii": [0.2],
	})
	var alt_mountains: Array = alt["mountains"] as Array
	assert_eq(alt_mountains.size(), 4, "array entry, dict list, peak feature and centerless feature handled")
	var clamped: Dictionary = alt_mountains[0] as Dictionary
	assert_eq(clamped["center"], Vector2(1.6, -1.6), "out-of-range center clamped")
	assert_almost_eq(float(clamped["height"]), MapPreviewModel.DEFAULT_MOUNTAIN_HEIGHT, 0.0001)
	assert_true(bool(clamped["has_snow"]), "default mountain height has snow")
	assert_eq((alt_mountains[1] as Dictionary)["height"], 5.0)
	assert_false(bool((alt_mountains[1] as Dictionary)["has_snow"]), "explicit low height has no snow")
	assert_eq((alt_mountains[2] as Dictionary)["center"], Vector2(-0.25, 0.3), "position key accepted")
	assert_almost_eq(float((alt_mountains[2] as Dictionary)["height"]), MapPreviewModel.DEFAULT_MOUNTAIN_HEIGHT, 0.0001)
	assert_true(bool((alt_mountains[2] as Dictionary)["has_snow"]), "default mountain height has snow")
	var peak: Dictionary = alt_mountains[3] as Dictionary
	assert_true(bool(peak["has_snow"]), "peak feature with height 10 has snow")
	var alt_hills: Array = alt["hills"] as Array
	assert_eq(alt_hills.size(), 2, "dict hill plus hill feature")
	assert_almost_eq(float((alt_hills[1] as Dictionary)["height"]), MapPreviewModel.DEFAULT_HILL_HEIGHT, 0.0001)


func test_preview_from_definition_projects_terrain_counts_and_positions() -> void:
	var definition: MapDefinition = _make_definition()
	var preview: Dictionary = MapPreviewModel.preview_from_definition(definition)
	assert_eq((preview["mountain_centers"] as PackedVector2Array).size(), 2, "mountain centers exported")
	assert_eq((preview["mountain_radii"] as PackedFloat32Array).size(), 2, "mountain radii exported")
	assert_eq((preview["mountain_heights"] as PackedFloat32Array).size(), 2, "mountain heights exported")
	assert_eq((preview["hill_centers"] as PackedVector2Array).size(), 2, "hill centers exported")
	assert_eq((preview["river"] as PackedVector2Array).size(), 2, "river exported")
	assert_eq((preview["starts"] as Array).size(), 2, "spawn points exported as starts")
	var model: Dictionary = MapPreview.build_draw_model(preview)
	assert_eq((model["mountains"] as Array).size(), 2)
	assert_eq((model["hills"] as Array).size(), 2)
	var mountain: Dictionary = (model["mountains"] as Array)[0] as Dictionary
	assert_almost_eq((mountain["center"] as Vector2).x, -8.0 / 20.0 * MapPreviewModel.PREVIEW_EXTENT, 0.0001, "mountain x normalized from playable bounds")
	assert_almost_eq((mountain["center"] as Vector2).y, -5.0 / 15.0 * MapPreviewModel.PREVIEW_EXTENT, 0.0001, "mountain y normalized from playable bounds")
	assert_almost_eq(float(mountain["radius"]), 6.0 / 17.5 * MapPreviewModel.PREVIEW_EXTENT, 0.0001, "mountain radius normalized by mean half extent")
	assert_true(bool(mountain["has_snow"]), "8 m mountain has snow cap")
	assert_false(bool(((model["mountains"] as Array)[1] as Dictionary)["has_snow"]), "4 m mountain has no snow cap")
	var hill: Dictionary = (model["hills"] as Array)[0] as Dictionary
	assert_almost_eq((hill["center"] as Vector2).y, 10.0 / 15.0 * MapPreviewModel.PREVIEW_EXTENT, 0.0001, "hill position projected")
	assert_true(((model["land"] as Array).size() >= 1), "fallback landmass present")
	assert_eq((model["ponds"] as Array).size(), 0, "sized lake is not a pond")
	assert_true((model["water"] as Array).size() >= 1, "lake exported as water body")
	var empty_preview: Dictionary = MapPreviewModel.preview_from_definition(MapDefinition.new())
	var empty_model: Dictionary = MapPreview.build_draw_model(empty_preview)
	assert_eq((empty_model["mountains"] as Array).size(), 0, "legacy definition preview has no mountains")
	assert_eq((empty_model["hills"] as Array).size(), 0, "legacy definition preview has no hills")
	assert_eq(MapPreviewModel.preview_from_definition(null), {}, "null definition yields empty preview")
	assert_eq((MapPreview.build_draw_model({})["mountains"] as Array).size(), 0, "empty preview model has no mountains")
	assert_eq((MapPreview.build_draw_model({"mountains": "bad", "hills": [null, 4]})["hills"] as Array).size(), 0, "malformed terrain keys ignored")


func test_map_preview_definition_renders_and_fallback_stays_safe() -> void:
	var preview := MapPreview.new()
	preview.size = Vector2(420.0, 260.0)
	add_root_node(preview)
	await wait_physics_frames(2)
	await get_scene_tree().process_frame
	var definition: MapDefinition = _make_definition()
	preview.set_preview_definition(definition)
	await get_scene_tree().process_frame
	var model: Dictionary = preview.get_model()
	assert_eq(model, MapPreview.build_draw_model(MapPreviewModel.preview_from_definition(definition)), "control model matches pure builder")
	assert_eq((model["mountains"] as Array).size(), 2, "control model reports mountains")
	assert_eq((model["hills"] as Array).size(), 2, "control model reports hills")
	preview.set_interaction_state(true, true, true, false)
	preview.queue_redraw()
	await get_scene_tree().process_frame
	preview.set_preview_definition(null)
	await get_scene_tree().process_frame
	assert_eq(preview.get_model()["has_data"], false, "null definition falls back to generic landmass")
	preview.set_preview({"land": [{"center": Vector2.ZERO, "radius": 0.8}], "mountains": [{"center": Vector2.ZERO, "radius": 0.2, "height": 8.0}]})
	await get_scene_tree().process_frame
	assert_eq((preview.get_model()["mountains"] as Array).size(), 1, "inline terrain preview renders safely")
	preview.queue_free()
	await get_scene_tree().process_frame
