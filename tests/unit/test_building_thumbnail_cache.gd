extends "res://tests/framework/test_case.gd"
## Unit tests for the HUD 3D building thumbnail cache: pure framing/crop/model
## helpers, headless fallback (no viewports, no pending captures), cache hits,
## batched deferred captures, thumbnail_ready signalling and clear().

const BARRACKS_ID: StringName = &"building.barracks"
const CAMPFIRE_ID: StringName = &"building.campfire"


## Test double: pretends the renderer is available and writes synthetic
## textures instead of driving offscreen SubViewports, so batching, the ready
## signal, cache hits and clear() are testable in headless CI.
class FakeThumbnailCache extends BuildingThumbnailCache:
	var render_calls: Array = []
	var largest_batch: int = 0
	var blank_ids: Array[StringName] = []

	func is_available() -> bool:
		return true

	func _render_batch(batch: Array[StringName]) -> void:
		render_calls.append(batch.duplicate())
		largest_batch = maxi(largest_batch, batch.size())
		await get_tree().process_frame
		for id: StringName in batch:
			if blank_ids.has(id) or not _pending.has(id):
				continue
			var image: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
			image.fill(Color(0.25, 0.45, 0.65, 1.0))
			_cache[id] = ImageTexture.create_from_image(image)


func _definition(building_id: StringName) -> BuildingDefinition:
	return SkirmishContentRegistry.get_building_definition(building_id)


func _wait_frames(count: int = 3) -> void:
	for _index: int in range(count):
		await get_scene_tree().process_frame


func _wait_until_idle(cache: BuildingThumbnailCache, max_frames: int = 30) -> void:
	var frames: int = 0
	while cache.get_pending_count() > 0 and frames < max_frames:
		await get_scene_tree().process_frame
		frames += 1


func test_headless_cache_falls_back_without_viewports() -> void:
	var cache := BuildingThumbnailCache.new()
	cache.name = "HeadlessCache"
	add_root_node(cache)
	if DisplayServer.get_name() == "headless":
		assert_false(BuildingThumbnailCache.is_renderer_available(), "headless display server reports no renderer")
		assert_false(cache.is_available(), "cache is unavailable in headless mode")
	assert_null(cache.get_texture(&"", _definition(BARRACKS_ID)), "empty id has no thumbnail")
	assert_null(cache.get_texture(BARRACKS_ID, _definition(BARRACKS_ID)), "unavailable cache returns null (2D fallback)")
	assert_null(cache.get_texture(CAMPFIRE_ID, _definition(CAMPFIRE_ID)), "unavailable cache never captures")
	assert_eq(cache.get_pending_count(), 0, "unavailable cache queues no captures")
	assert_eq(cache.get_cached_count(), 0, "unavailable cache caches nothing")
	cache.preload_building(BARRACKS_ID, _definition(BARRACKS_ID))
	assert_eq(cache.get_pending_count(), 0, "preload is a no-op while unavailable")
	assert_eq(cache.get_children().size(), 0, "no SubViewport nodes are created while unavailable")
	assert_false(cache.has_texture(BARRACKS_ID), "no texture is stored while unavailable")
	assert_false(cache.is_pending(BARRACKS_ID), "nothing is left pending while unavailable")
	cache.render_enabled = false
	assert_false(cache.is_available(), "render_enabled=false disables captures even on a rendered client")


func test_pure_helpers_model_key_framing_and_crop() -> void:
	assert_eq(
		BuildingThumbnailCache.resolve_model_key(BARRACKS_ID, _definition(BARRACKS_ID)),
		&"building.barracks", "definition model_key is resolved")
	assert_eq(BuildingThumbnailCache.resolve_model_key(BARRACKS_ID, {"model_key": "building.campfire"}),
		&"building.campfire", "dictionary model_key override wins")
	assert_eq(BuildingThumbnailCache.resolve_model_key(&"building.unknown_thing", null), &"",
		"unknown building with no definition yields no model key")
	assert_eq(BuildingThumbnailCache.resolve_model_key(&"", null), &"", "empty id yields no model key")
	assert_eq(BuildingThumbnailCache.resolve_model_key(CAMPFIRE_ID, null), &"building.campfire",
		"known building id doubles as its own placeholder model key")

	# View basis: orthonormal, camera above the focus looking down, +X screen-right.
	var basis: Basis = BuildingThumbnailCache.compute_view_basis(35.0, 26.0)
	assert_almost_eq(basis.x.length(), 1.0, 0.0001, "view x axis is unit length")
	assert_almost_eq(basis.y.length(), 1.0, 0.0001, "view y axis is unit length")
	assert_almost_eq(basis.z.length(), 1.0, 0.0001, "view z axis is unit length")
	assert_almost_eq(basis.x.dot(basis.y), 0.0, 0.0001, "view x/y axes are orthogonal")
	assert_almost_eq(basis.x.dot(basis.z), 0.0, 0.0001, "view x/z axes are orthogonal")
	assert_almost_eq(basis.y.dot(basis.z), 0.0, 0.0001, "view y/z axes are orthogonal")
	assert_greater(basis.y.y, 0.5, "view keeps world up as screen up")
	assert_greater(basis.z.y, 0.0, "camera sits above the focus looking down")
	assert_greater(basis.x.x, 0.0, "view x axis points screen-right")

	# Framing: every AABB corner fits inside the square FOV cone scaled by fill.
	var bounds := AABB(Vector3(-1.5, 0.0, -1.0), Vector3(3.0, 4.0, 2.0))
	var framing: Dictionary = BuildingThumbnailCache.compute_framing(bounds, 30.0, 35.0, 26.0, 0.88)
	var focus: Vector3 = framing["focus"] as Vector3
	var camera_position: Vector3 = framing["camera_position"] as Vector3
	var distance: float = float(framing["distance"])
	assert_almost_eq(focus.x, 0.0, 0.001, "focus is AABB centre x")
	assert_almost_eq(focus.y, 2.0, 0.001, "focus is AABB centre y")
	assert_almost_eq(focus.z, 0.0, 0.001, "focus is AABB centre z")
	assert_almost_eq(camera_position.distance_to(focus), distance, 0.001, "camera sits at the framing distance")
	assert_greater(distance, 0.5, "framing distance clears the minimum")
	var camera_xform: Transform3D = framing["transform"] as Transform3D
	assert_almost_eq(camera_xform.basis.z.length(), 1.0, 0.0001, "camera basis stays orthonormal")
	assert_almost_eq(camera_xform.origin.distance_to(camera_position), 0.0, 0.001, "transform carries the camera position")
	var tan_half: float = tan(deg_to_rad(30.0 * 0.5)) * 0.88
	for corner: Vector3 in BuildingThumbnailCache.aabb_corners(bounds):
		var relative: Vector3 = corner - camera_position
		var depth: float = -relative.dot(basis.z)
		assert_greater(depth, 0.05, "corner stays in front of the near plane")
		assert_less_equal(absf(relative.dot(basis.x)), depth * tan_half + 0.001, "corner fits inside horizontal FOV")
		assert_less_equal(absf(relative.dot(basis.y)), depth * tan_half + 0.001, "corner fits inside vertical FOV")
	assert_eq(BuildingThumbnailCache.aabb_corners(bounds).size(), 8, "AABB yields eight corners")

	# Crop layout: square transparent canvas around the visible region.
	var used := Rect2i(10, 20, 60, 40)
	var layout: Dictionary = BuildingThumbnailCache.compute_crop_layout(used, 4)
	assert_eq(int(layout["canvas_size"]), 68, "canvas side is the largest region dimension plus margins")
	assert_eq(layout["dst_position"] as Vector2i, Vector2i(4, 14), "region is centred on the canvas")
	assert_eq(layout["source"] as Rect2i, used, "layout keeps the source rect")
	assert_false(BuildingThumbnailCache.is_used_rect_valid(Rect2i(0, 0, 0, 0)), "blank frame is invalid")
	assert_false(BuildingThumbnailCache.is_used_rect_valid(Rect2i(0, 0, 3, 50)), "degenerate 3 px frame is invalid")
	assert_true(BuildingThumbnailCache.is_used_rect_valid(Rect2i(4, 4, 64, 48)), "real silhouette is valid")

	# Image conversion: blank frames yield null; silhouettes crop to square mips.
	assert_null(BuildingThumbnailCache.texture_from_render(null), "null image yields no texture")
	var blank := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	blank.fill(Color(0.0, 0.0, 0.0, 0.0))
	assert_null(BuildingThumbnailCache.texture_from_render(blank), "fully transparent frame yields no texture")
	var render := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	render.fill(Color(0.0, 0.0, 0.0, 0.0))
	for y: int in range(6, 14):
		for x: int in range(5, 15):
			render.set_pixel(x, y, Color(0.8, 0.5, 0.2, 1.0))
	var texture: Texture2D = BuildingThumbnailCache.texture_from_render(render)
	assert_not_null(texture, "opaque silhouette converts to a texture")
	if texture != null:
		var out: Image = texture.get_image()
		assert_eq(out.get_width(), out.get_height(), "cropped thumbnail is square")
		assert_eq(out.get_width(), 18, "canvas is 10 px silhouette + 4 px margin each side")
		assert_true(out.has_mipmaps(), "thumbnail carries mipmaps for downscaled tile rendering")
		assert_almost_eq(float(out.get_pixel(0, 0).a), 0.0, 0.001, "canvas corners stay transparent")
		assert_almost_eq(float(out.get_pixel(8, 8).a), 1.0, 0.001, "silhouette pixels survive the blit")

	# Model bounds accumulate child transforms relative to the model root.
	var model := Node3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1.0, 1.0, 1.0)
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.position = Vector3(2.0, 0.0, 0.0)
	model.add_child(visual)
	var model_bounds: AABB = BuildingThumbnailCache.compute_model_bounds(model)
	assert_almost_eq(model_bounds.position.x, 1.5, 0.001, "bounds include child translation")
	assert_almost_eq(model_bounds.size.x, 1.0, 0.001, "bounds size follows mesh extents")
	assert_almost_eq(model_bounds.get_center().x, 2.0, 0.001, "bounds centre matches the shifted mesh")
	model.free()
	var real_model: Node3D = PlaceholderModelFactory.build_model(&"building.barracks")
	assert_not_null(real_model, "barracks placeholder model builds")
	if real_model != null:
		var real_bounds: AABB = BuildingThumbnailCache.compute_model_bounds(real_model)
		assert_greater(real_bounds.size.y, 1.0, "real building model has vertical extent")
		assert_greater(real_bounds.size.x, 1.0, "real building model has width")
		real_model.free()
	assert_eq(BuildingThumbnailCache.compute_model_bounds(null).size, Vector3(1.0, 1.0, 1.0), "null model falls back to unit bounds")


func test_deferred_batch_cache_hit_and_ready_signal() -> void:
	var cache := FakeThumbnailCache.new()
	cache.name = "FakeCache"
	add_root_node(cache)
	var ready_ids: Array[StringName] = []
	cache.thumbnail_ready.connect(func(id: StringName) -> void: ready_ids.append(id))
	assert_true(cache.is_available(), "fake cache reports available")
	assert_null(cache.get_texture(BARRACKS_ID, _definition(BARRACKS_ID)), "first request is deferred (no texture yet)")
	assert_true(cache.is_pending(BARRACKS_ID), "request is tracked as pending")
	assert_eq(cache.get_pending_count(), 1, "one pending capture")
	cache.preload_building(BARRACKS_ID, _definition(BARRACKS_ID))
	assert_eq(cache.get_pending_count(), 1, "duplicate preload while pending is ignored")
	assert_eq(cache.get_cached_count(), 0, "no texture is cached before the batch completes")
	await _wait_until_idle(cache)
	assert_eq(cache.get_cached_count(), 1, "batch stores one texture")
	assert_false(cache.is_pending(BARRACKS_ID), "pending flag clears after capture")
	assert_eq(ready_ids, [BARRACKS_ID], "thumbnail_ready fires once with the building id")
	var first: Texture2D = cache.get_texture(BARRACKS_ID, _definition(BARRACKS_ID))
	var second: Texture2D = cache.get_texture(BARRACKS_ID, _definition(BARRACKS_ID))
	assert_not_null(first, "cached texture is returned")
	assert_true(first == second, "cache hit returns the same texture instance")
	assert_true(cache.has_texture(BARRACKS_ID), "has_texture reports the cached id")
	assert_eq(cache.render_calls.size(), 1, "cache hit does not queue another render")
	await _wait_frames(2)
	assert_eq(ready_ids.size(), 1, "no duplicate ready signal for a cache hit")

	# Unknown model keys fail fast without queueing a render.
	assert_null(cache.get_texture(&"building.unknown_thing", null), "unknown building returns null")
	assert_eq(cache.get_pending_count(), 0, "unknown building is not queued")
	assert_eq(cache.get_cached_count(), 1, "unknown building stores nothing")
	assert_eq(cache.render_calls.size(), 1, "unknown building triggers no render batch")


func test_batches_are_bounded_and_blank_frames_are_not_cached() -> void:
	var cache := FakeThumbnailCache.new()
	cache.name = "BatchCache"
	add_root_node(cache)
	var ready_ids: Array[StringName] = []
	cache.thumbnail_ready.connect(func(id: StringName) -> void: ready_ids.append(id))
	var ids: Array[StringName] = []
	for building_id: StringName in SkirmishContentRegistry.get_building_ids():
		if ids.size() >= 10:
			break
		ids.append(building_id)
	for building_id: StringName in ids:
		cache.preload_building(building_id, _definition(building_id))
	assert_eq(cache.get_pending_count(), ids.size(), "all requested captures are queued")
	await _wait_until_idle(cache, 60)
	assert_eq(cache.get_cached_count(), ids.size(), "every queued building captures")
	assert_eq(cache.get_pending_count(), 0, "queue drains completely")
	assert_less_equal(float(cache.largest_batch), float(BuildingThumbnailCache.MAX_BATCH), "batch size is capped at MAX_BATCH")
	assert_true(cache.render_calls.size() >= 2, "ten captures span at least two batches")
	assert_eq(ready_ids.size(), ids.size(), "one ready signal per captured building")

	# Blank frames are remembered as failures (2D fallback, no retry spam).
	var blank_cache := FakeThumbnailCache.new()
	blank_cache.name = "BlankCache"
	add_root_node(blank_cache)
	blank_cache.blank_ids.append(BARRACKS_ID)
	blank_cache.preload_building(BARRACKS_ID, _definition(BARRACKS_ID))
	await _wait_until_idle(blank_cache)
	assert_eq(blank_cache.get_cached_count(), 0, "blank render stores no texture")
	assert_false(blank_cache.has_texture(BARRACKS_ID), "blank render has no cached texture")
	assert_eq(blank_cache.get_pending_count(), 0, "blank render clears its pending flag")
	blank_cache.get_texture(BARRACKS_ID, _definition(BARRACKS_ID))
	await _wait_frames(2)
	assert_eq(blank_cache.render_calls.size(), 1, "failed building is not retried on every refresh")


func test_clear_drops_cache_cancels_pending_and_allows_recapture() -> void:
	var cache := FakeThumbnailCache.new()
	cache.name = "ClearCache"
	add_root_node(cache)
	cache.preload_building(BARRACKS_ID, _definition(BARRACKS_ID))
	cache.preload_building(CAMPFIRE_ID, _definition(CAMPFIRE_ID))
	cache.clear()
	assert_eq(cache.get_pending_count(), 0, "clear drops pending captures")
	assert_eq(cache.get_cached_count(), 0, "clear drops cached textures")
	assert_false(cache.has_texture(BARRACKS_ID), "cleared building has no texture")
	await _wait_frames(3)
	assert_eq(cache.get_cached_count(), 0, "in-flight captures finishing after clear are discarded")
	assert_eq(cache.get_pending_count(), 0, "nothing becomes pending again after clear")
	# Recapture works after clear() bumped the generation.
	cache.preload_building(BARRACKS_ID, _definition(BARRACKS_ID))
	assert_true(cache.is_pending(BARRACKS_ID), "recapture queues after clear")
	await _wait_until_idle(cache)
	assert_true(cache.has_texture(BARRACKS_ID), "recapture stores the texture")
	assert_eq(cache.get_cached_count(), 1, "only the recaptured building is cached")
