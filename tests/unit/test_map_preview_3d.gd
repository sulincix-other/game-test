extends "res://tests/framework/test_case.gd"
## Unit tests for the 3D bird's-eye map preview: deterministic [MapPreview3DModel]
## specs for every registered archetype (and definition-backed previews), plus
## [MapPreview] hosting a live [MapPreview3D] SubViewport scene with Camera3D,
## lights, diorama geometry, clean rebuilds, reduced-motion handling and no
## pointer/input capture.

const RECT_SIZE: Vector2 = Vector2(460.0, 300.0)

var _previous_reduced_motion: bool = false


func before_each() -> void:
	_previous_reduced_motion = bool(GameSettings.get_value(&"reduced_motion"))
	GameSettings.set_value(&"reduced_motion", false)


func after_each() -> void:
	GameSettings.set_value(&"reduced_motion", _previous_reduced_motion)


func _spawn_preview() -> MapPreview:
	var preview := MapPreview.new()
	preview.size = RECT_SIZE
	add_root_node(preview)
	await wait_physics_frames(2)
	await get_scene_tree().process_frame
	return preview


func test_diorama_spec_is_deterministic_and_adapts_to_every_archetype() -> void:
	var ids: Array[StringName] = MapTypeCatalog.get_ids()
	assert_true(ids.size() >= 1, "at least one archetype is registered")
	var signatures: Dictionary = {}
	for map_type_id: StringName in ids:
		var preview: Dictionary = MapTypeCatalog.get_preview(map_type_id)
		var spec_a: Dictionary = MapPreview3DModel.build_diorama(preview)
		var spec_b: Dictionary = MapPreview3DModel.build_diorama(preview)
		var tag: String = String(map_type_id)
		assert_eq(spec_a, spec_b, "%s diorama spec is deterministic" % tag)
		assert_true(spec_a["has_data"] as bool, "%s diorama uses real preview data" % tag)
		assert_true((spec_a["land"] as Array).size() >= 1, "%s has land geometry" % tag)
		assert_true((spec_a["starts"] as Array).size() >= 2, "%s has spawn base camps" % tag)
		assert_true((spec_a["trees"] as Array).size() >= 6, "%s has forest clusters" % tag)
		assert_true((spec_a["sites"] as Array).size() == MapPreview3DModel.DEFAULT_SITE_COUNT,
			"%s shows three capture sites" % tag)
		var sites: Array = spec_a["sites"] as Array
		var land: Array = spec_a["land"] as Array
		var max_land_radius: float = 0.0
		for shape_entry: Variant in land:
			max_land_radius = maxf(max_land_radius, float((shape_entry as Dictionary)["radius"]))
		var expected_spacing: float = 0.40 * 2.0 * max_land_radius * 0.92
		for index: int in range(sites.size()):
			var site: Dictionary = sites[index] as Dictionary
			var point: Vector2 = site["position"] as Vector2
			assert_true(absf(point.x) <= MapPreview3DModel.HALF_EXTENT + 0.01, "%s site %d inside X extent" % [tag, index])
			assert_true(absf(point.y) <= MapPreview3DModel.HALF_EXTENT + 0.01, "%s site %d inside Z extent" % [tag, index])
			assert_true(float(site["ring_radius"]) >= MapPreview3DModel.SITE_RADIUS_MIN, "%s site %d ring radius" % [tag, index])
			assert_true(float(site["landmark_scale"]) > 0.3, "%s site %d landmark scale" % [tag, index])
			var on_land: bool = false
			for shape_entry: Variant in land:
				var shape: Dictionary = shape_entry as Dictionary
				if point.distance_to(shape["center"] as Vector2) <= float(shape["radius"]) + 0.05:
					on_land = true
					break
			assert_true(on_land, "%s site %d sits on land" % [tag, index])
			for other_index: int in range(index + 1, sites.size()):
				var other_point: Vector2 = (sites[other_index] as Dictionary)["position"] as Vector2
				assert_true(point.distance_to(other_point) >= expected_spacing,
					"%s sites %d/%d spread far apart (%.1f >= %.1f)" % [tag, index, other_index, point.distance_to(other_point), expected_spacing])
		for index: int in range((spec_a["starts"] as Array).size()):
			var start: Dictionary = spec_a["starts"][index] as Dictionary
			assert_true(start["color"] is Color, "%s start %d has a team color" % [tag, index])
		var signature: String = "%s|%d|%d|%s|%s" % [
			tag, (spec_a["land"] as Array).size(), (spec_a["trees"] as Array).size(),
			str(spec_a["sites"]), str(spec_a["land_color"]),
		]
		signatures[signature] = true
		# Pooled cache returns defensive copies (mutating one does not poison it).
		var cached: Dictionary = MapPreview3DModel.build_diorama(preview)
		(cached["sites"] as Array).clear()
		var fresh: Dictionary = MapPreview3DModel.build_diorama(preview)
		assert_eq((fresh["sites"] as Array).size(), MapPreview3DModel.DEFAULT_SITE_COUNT,
			"%s cache copy is isolated" % tag)
	assert_eq(signatures.size(), ids.size(), "every archetype produces a distinct diorama")
	assert_true(MapPreview3DModel.cache_size() <= MapPreview3DModel.CACHE_LIMIT, "spec cache stays bounded")
	# Explicit preview sites + site radius metadata are honoured.
	var explicit: Dictionary = MapPreviewModel.build_draw_model({
		"land": [{"center": Vector2.ZERO, "radius": 0.9}],
		"starts": [Vector2(-0.5, 0.0), Vector2(0.5, 0.0)],
		"sites": [Vector2(-0.4, 0.2), {"center": Vector2(0.45, -0.25)}],
		"site_radius": 0.24,
	})
	var explicit_spec: Dictionary = MapPreview3DModel.build_from_draw_model(explicit)
	assert_eq((explicit_spec["sites"] as Array).size(), 2, "explicit sites honoured")
	assert_almost_eq(float(explicit_spec["site_radius"]), 2.4, 0.001, "explicit site radius scaled")


func test_diorama_from_real_definition_shows_forests_mountains_sites() -> void:
	var valley: MapDefinition = load("res://data/maps/test_valley.tres") as MapDefinition
	assert_not_null(valley, "authored valley definition loads")
	if valley == null:
		return
	var preview: Dictionary = MapPreviewModel.preview_from_definition(valley)
	assert_true((preview.get("forests", []) as Array).size() >= 1, "definition preview exports forests")
	assert_true((preview.get("sites", []) as Array).size() >= 2, "definition preview exports capture sites")
	var spec: Dictionary = MapPreview3DModel.build_diorama(preview)
	assert_eq((spec["sites"] as Array).size(), (preview["sites"] as Array).size(), "definition sites reach diorama")
	assert_true((spec["trees"] as Array).size() >= 10, "definition forests become trees")
	assert_true((spec["mountains"] as Array).size() >= 1, "definition mountains reach diorama")
	assert_true((spec["hills"] as Array).size() >= 1, "definition hills reach diorama")
	assert_eq(spec, MapPreview3DModel.build_diorama(preview), "definition diorama deterministic")
	valley = null


func test_preview_control_hosts_active_3d_viewport_and_rebuilds_cleanly() -> void:
	var preview: MapPreview = await _spawn_preview()
	var view: MapPreview3D = preview.get_3d_preview()
	assert_not_null(view, "MapPreview embeds a MapPreview3D view")
	if view == null:
		return
	assert_true(preview.is_3d_active(), "3D diorama is active")
	assert_eq(view.get_parent(), preview, "3D view is a child of MapPreview")
	assert_true(preview.find_child("MapPreview3D", true, false) == view, "3D node is discoverable by name")
	assert_eq(view.mouse_filter, Control.MOUSE_FILTER_IGNORE, "3D view ignores pointer input")
	assert_eq(view.focus_mode, Control.FOCUS_NONE, "3D view is not keyboard focusable")
	assert_eq(preview.mouse_filter, Control.MOUSE_FILTER_IGNORE, "preview control still ignores pointer input")
	var sub: SubViewport = view.get_sub_viewport()
	assert_not_null(sub, "3D view owns a SubViewport")
	if sub != null:
		assert_true(sub.own_world_3d, "SubViewport renders its own World3D")
		assert_true(sub.gui_disable_input, "SubViewport never captures GUI input")
		if DisplayServer.get_name() != "headless":
			assert_not_null(sub.world_3d, "own World3D exists with a real renderer")
		assert_not_null(sub.get_camera_3d(), "SubViewport has a current Camera3D")
	var camera: Camera3D = view.get_camera()
	assert_not_null(camera, "diorama camera exists")
	if camera != null:
		assert_true(camera.current, "diorama camera is current")
		assert_true(camera.fov > 10.0 and camera.fov < 70.0, "camera uses a diorama FOV")
		assert_true(camera.position.y > 5.0, "camera looks down from above (bird's-eye)")
	assert_not_null(view.get_sun(), "directional golden-hour sun exists")
	assert_true(view.get_sun().shadow_enabled, "sun casts diorama shadows")
	assert_true(view.find_children("*", "WorldEnvironment", true, false).size() == 1, "one WorldEnvironment in viewport")
	var ids: Array[StringName] = MapTypeCatalog.get_ids()
	var first_id: StringName = ids[0]
	preview.set_preview_for_type(first_id)
	await wait_physics_frames(2)
	await get_scene_tree().process_frame
	var first_spec: Dictionary = preview.get_diorama_spec()
	assert_eq(first_spec, MapPreview3DModel.build_diorama(MapTypeCatalog.get_preview(first_id)),
		"diorama spec matches the pure model")
	assert_eq(view.get_landmark_count(), (first_spec["sites"] as Array).size(), "one landmark per capture site")
	assert_eq(view.get_spawn_camp_count(), (first_spec["starts"] as Array).size(), "one camp per spawn")
	assert_true(view.get_diorama_node_count() > 20, "diorama contains real 3D geometry")
	assert_true(view.get_last_build_ms() < 500.0, "diorama build stays fast (%.2f ms)" % view.get_last_build_ms())
	var viewport_children: int = sub.get_child_count() if sub != null else 0
	var first_nodes: int = view.get_diorama_node_count()
	var rebuilds_before: int = view.get_rebuild_count()
	for map_type_id: StringName in ids:
		preview.set_preview_for_type(map_type_id)
		await get_scene_tree().process_frame
		assert_eq(view.get_landmark_count(), (preview.get_diorama_spec()["sites"] as Array).size(),
			"%s landmark count follows spec" % String(map_type_id))
	preview.set_preview_for_type(first_id)
	await wait_physics_frames(2)
	await get_scene_tree().process_frame
	assert_eq(preview.get_diorama_spec(), first_spec, "switching back restores the deterministic diorama")
	assert_eq(view.get_diorama_node_count(), first_nodes, "node count returns to baseline (no leaked geometry)")
	if sub != null:
		assert_eq(sub.get_child_count(), viewport_children, "viewport child list stays fixed (no leaked viewports)")
	assert_true(view.get_rebuild_count() > rebuilds_before, "selection changes rebuild the diorama")
	# Empty/malformed preview data still yields a clean fallback diorama.
	preview.set_preview({})
	await get_scene_tree().process_frame
	assert_true(preview.is_3d_active(), "3D preview stays active on fallback data")
	assert_eq((preview.get_diorama_spec()["sites"] as Array).size(), MapPreview3DModel.DEFAULT_SITE_COUNT,
		"fallback diorama still shows capture sites")
	assert_eq((preview.get_diorama_spec()["land"] as Array).size(), 1, "fallback diorama has one landmass")
	# Interaction state machine keeps working alongside the 3D layer.
	preview.set_interaction_state(true, true, true, false)
	await get_scene_tree().process_frame
	assert_true(preview.is_selected_state() and preview.is_hover_state(), "interaction flags still work")


func test_preview_3d_respects_reduced_motion() -> void:
	var preview: MapPreview = await _spawn_preview()
	var view: MapPreview3D = preview.get_3d_preview()
	if view == null:
		return
	preview.set_preview_for_type(MapTypeCatalog.get_ids()[0])
	await get_scene_tree().process_frame
	preview.ambient_motion = false
	assert_false(view.is_animating(), "static card previews do not animate")
	GameSettings.set_value(&"reduced_motion", true)
	preview.ambient_motion = true
	assert_false(view.is_animating(), "hero preview does not animate with reduced motion")
	GameSettings.set_value(&"reduced_motion", false)
	preview.ambient_motion = false
	preview.ambient_motion = true
	assert_true(view.is_animating(), "hero preview animates when motion is allowed")
	var yaw_before: float = view.get_camera().rotation.y
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(absf(view.get_camera().rotation.y - yaw_before) > 0.00001, "camera slow orbit advances while animating")
	preview.ambient_motion = false
	assert_false(view.is_animating(), "disabling ambient motion stops the orbit")
	preview.queue_free()
	await get_scene_tree().process_frame


func test_shared_caches_stay_bounded_and_preview_frees_cleanly() -> void:
	var preview: MapPreview = await _spawn_preview()
	var view: MapPreview3D = preview.get_3d_preview()
	var ids: Array[StringName] = MapTypeCatalog.get_ids()
	for map_type_id: StringName in ids:
		preview.set_preview_for_type(map_type_id)
		await get_scene_tree().process_frame
	var cache_size: int = MapPreview3D.shared_cache_size()
	assert_true(cache_size > 0, "shared mesh/material caches populated")
	# Ten registry archetypes (up from five) populate shared mesh/material caches;
	# the bound scales with the archetype list instead of silently growing.
	assert_true(cache_size < 220, "shared caches stay bounded (%d entries)" % cache_size)
	var diorama_before: int = view.get_diorama_root().get_child_count() if view != null else 0
	for map_type_id: StringName in ids:
		preview.set_preview_for_type(map_type_id)
	preview.set_preview_for_type(ids[0])
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	if view != null:
		assert_eq(view.get_diorama_root().get_child_count(), diorama_before, "rebuilds replace diorama groups without piling up")
	var node_ref: WeakRef = weakref(preview)
	preview.queue_free()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_null(node_ref.get_ref(), "preview and its viewport are freed")
	assert_true(MapPreview3D.shared_cache_size() <= cache_size + 32, "caches remain bounded after free")
