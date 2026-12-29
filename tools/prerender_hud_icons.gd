extends SceneTree
## Memory-only diagnostic for dynamic HUD icon rendering.
##
## Icons are no longer written into the project or persisted to disk: rendered
## clients render all HUD tile sprites at startup into the process-wide in-memory
## sprite cache ([HudIconPrewarm] / [IconThumbnailCache]). This tool exercises the
## same runtime path and reports rendered/skipped/failed counts without writing
## any file.
##
## Usage (rendered client / Xvfb):
##   DISPLAY=:2 godot --path . --script res://tools/prerender_hud_icons.gd
## Optional filter (after `--` or plain arguments):
##   ... --only=building.wooden_bridge       one or more comma-separated keys
##   ... --only building.wooden_bridge


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if not BuildingThumbnailCache.is_renderer_available():
		push_error("prerender_hud_icons: no renderer available (run windowed/Xvfb).")
		quit(1)
		return
	var only: Dictionary = _parse_args()
	var keys: Array[StringName] = _select_keys(only)
	var renderable: Array[StringName] = []
	var skipped: int = 0
	for icon_key: StringName in keys:
		var definition: Variant = IconThumbnailCache.definition_for_key(icon_key)
		if IconThumbnailCache.resolve_icon_spec(icon_key, definition).is_empty():
			skipped += 1
			continue
		renderable.append(icon_key)
	BuildingThumbnailCache.clear_shared_sprites(&"icon")
	var cache := IconThumbnailCache.new()
	cache.name = "IconMemoryDiagnosticCache"
	cache.batch_size = BuildingThumbnailCache.MAX_BATCH
	cache.inter_batch_frame_gap = 0
	root.add_child(cache)
	var started_ms: int = Time.get_ticks_msec()
	cache.preload_many(renderable)
	while cache.get_pending_count() > 0:
		await process_frame
	var elapsed_ms: int = Time.get_ticks_msec() - started_ms
	var rendered: int = cache.get_cached_count()
	var failed: int = cache.get_failed_count()
	var shared_count: int = BuildingThumbnailCache.get_shared_sprite_count(&"icon")
	var bridge_ok: bool = true
	if only.is_empty() or only.has(&"building.wooden_bridge"):
		bridge_ok = cache.get_texture(&"building.wooden_bridge", IconThumbnailCache.definition_for_key(&"building.wooden_bridge")) != null
	print("DIAGNOSTIC_DONE rendered=", rendered, " skipped=", skipped, " failed=", failed, " shared=", shared_count, " bridge_ok=", bridge_ok, " elapsed_ms=", elapsed_ms)
	cache.clear()
	root.remove_child(cache)
	cache.queue_free()
	quit(0 if failed == 0 and rendered == renderable.size() and bridge_ok else 1)


func _parse_args() -> Dictionary:
	var only: Dictionary = {}
	var args: PackedStringArray = OS.get_cmdline_args() + OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		var arg: String = args[index]
		if arg.begins_with("--only="):
			_add_only_keys(only, arg.substr("--only=".length()))
		elif arg == "--only" and index + 1 < args.size():
			index += 1
			_add_only_keys(only, args[index])
		index += 1
	return only


func _add_only_keys(only: Dictionary, raw_csv: String) -> void:
	for raw_key: String in raw_csv.split(",", false):
		var key: String = raw_key.strip_edges()
		if not key.is_empty():
			only[StringName(key)] = true


func _select_keys(only: Dictionary) -> Array[StringName]:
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
	return keys
