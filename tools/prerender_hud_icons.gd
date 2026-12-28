extends SceneTree
## Pre-renders every command-menu 3D icon thumbnail into
## res://assets/ui/hud_icons/*.png using the real runtime framing/lighting.
##
## Usage (rendered client / Xvfb):
##   DISPLAY=:2 godot --path . --script res://tools/prerender_hud_icons.gd
##
## The shipped PNGs are loaded instantly by IconThumbnailCache so gameplay
## never builds hundreds of temporary placeholder meshes on the main thread.

const OUT_DIR: String = "res://assets/ui/hud_icons/"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if not BuildingThumbnailCache.is_renderer_available():
		push_error("prerender_hud_icons: no renderer available (run windowed/Xvfb).")
		quit(1)
		return
	var out_abs: String = ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(out_abs)
	var cache := IconThumbnailCache.new()
	cache.name = "IconPrerenderCache"
	root.add_child(cache)
	var keys: Array[StringName] = IconThumbnailCache.collect_icon_keys()
	var rendered: int = 0
	var skipped: int = 0
	var failed: int = 0
	for icon_key: StringName in keys:
		var definition: Variant = IconThumbnailCache.definition_for_key(icon_key)
		var spec: Dictionary = IconThumbnailCache.resolve_icon_spec(icon_key, definition)
		if spec.is_empty():
			skipped += 1
			continue
		var viewport: SubViewport = cache._create_viewport(spec)
		if viewport == null:
			failed += 1
			continue
		await process_frame
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var texture: Texture2D = cache.capture_viewport_texture(viewport)
		cache._free_viewport(viewport)
		if texture == null:
			failed += 1
			print("PRERENDER_FAIL ", icon_key)
			continue
		var image: Image = texture.get_image()
		if image == null or image.is_empty():
			failed += 1
			print("PRERENDER_EMPTY ", icon_key)
			continue
		var path: String = ProjectSettings.globalize_path(IconThumbnailCache.prerendered_path(icon_key))
		var err: Error = image.save_png(path)
		if err != OK:
			failed += 1
			print("PRERENDER_SAVE_FAIL ", icon_key, " err=", err)
			continue
		rendered += 1
	print("PRERENDER_DONE rendered=", rendered, " skipped=", skipped, " failed=", failed, " dir=", out_abs)
	quit(0 if failed == 0 else 1)
