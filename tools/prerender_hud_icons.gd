extends SceneTree
## Pre-renders command-menu 3D icon thumbnails into
## res://assets/ui/hud_icons/*.png using the real runtime framing/lighting.
##
## Usage (rendered client / Xvfb):
##   DISPLAY=:2 godot --path . --script res://tools/prerender_hud_icons.gd
## Optional filters (after `--` or plain arguments):
##   ... --missing-only                      only keys without a shipped PNG
##   ... --only=building.wooden_bridge       one or more comma-separated keys
##   ... --only building.wooden_bridge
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
	var filter: Dictionary = _parse_args()
	var missing_only: bool = bool(filter["missing_only"])
	var only: Dictionary = filter["only"] as Dictionary
	var out_abs: String = ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(out_abs)
	var cache := IconThumbnailCache.new()
	cache.name = "IconPrerenderCache"
	root.add_child(cache)
	var keys: Array[StringName] = _select_keys(only, missing_only)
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


func _parse_args() -> Dictionary:
	var only: Dictionary = {}
	var missing_only: bool = false
	var args: PackedStringArray = OS.get_cmdline_args() + OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		var arg: String = args[index]
		if arg == "--missing-only":
			missing_only = true
		elif arg.begins_with("--only="):
			_add_only_keys(only, arg.substr("--only=".length()))
		elif arg == "--only" and index + 1 < args.size():
			index += 1
			_add_only_keys(only, args[index])
		index += 1
	return {"only": only, "missing_only": missing_only}


func _add_only_keys(only: Dictionary, raw_csv: String) -> void:
	for raw_key: String in raw_csv.split(",", false):
		var key: String = raw_key.strip_edges()
		if not key.is_empty():
			only[StringName(key)] = true


func _select_keys(only: Dictionary, missing_only: bool) -> Array[StringName]:
	var keys: Array[StringName] = []
	var seen: Dictionary = {}
	var base: Array[StringName] = IconThumbnailCache.collect_icon_keys()
	if not only.is_empty():
		for requested: Variant in only.keys():
			var requested_key: StringName = StringName(str(requested))
			if not seen.has(requested_key):
				seen[requested_key] = true
				keys.append(requested_key)
		for icon_key: StringName in base:
			if only.has(icon_key) and not seen.has(icon_key):
				seen[icon_key] = true
				keys.append(icon_key)
	else:
		for icon_key: StringName in base:
			if not seen.has(icon_key):
				seen[icon_key] = true
				keys.append(icon_key)
	if missing_only:
		var missing: Array[StringName] = []
		for icon_key: StringName in keys:
			if not _prerender_exists(icon_key):
				missing.append(icon_key)
		return missing
	return keys


func _prerender_exists(icon_key: StringName) -> bool:
	var res_path: String = IconThumbnailCache.prerendered_path(icon_key)
	if ResourceLoader.exists(res_path):
		return true
	return FileAccess.file_exists(ProjectSettings.globalize_path(res_path))
