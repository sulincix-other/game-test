class_name HudIconPrewarm
extends Node
## Background, time-sliced startup warm-up for command-menu 3D icon sprites.
##
## Lives under the persistent [LoadingScreen] autoload so it survives scene
## changes and match loading. On rendered clients it waits a couple of idle
## frames (never blocking main-menu boot), then renders every renderable icon
## key from [method IconThumbnailCache.collect_icon_keys] once offscreen into the
## process-wide in-memory sprite cache (no disk/res:// writes). Batches are small
## with a frame gap so the main menu stays responsive, including on software
## (WebGL SwiftShader) renderers. HUD/inspect caches share these sprites and
## never duplicate an in-flight capture; headless/dummy clients create nothing.

const STARTUP_DELAY_FRAMES: int = 2
const PREWARM_BATCH_SIZE: int = 4
const PREWARM_FRAME_GAP: int = 1

var _cache: IconThumbnailCache = null
var _started: bool = false
var _start_serial: int = 0
var _total_key_count: int = 0
var _renderable_keys: Array[StringName] = []
var _skipped_key_count: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _exit_tree() -> void:
	_start_serial += 1
	if _cache != null and is_instance_valid(_cache):
		_cache.clear()


## Begins the deferred background prewarm. Safe to call more than once and on
## headless/dummy renderers (no-op there).
func start_prewarm() -> void:
	if _started or not IconThumbnailCache.is_renderer_available():
		return
	_started = true
	_start_serial += 1
	_deferred_begin(_start_serial)


func get_cache() -> IconThumbnailCache:
	return _cache if _cache != null and is_instance_valid(_cache) else null


func get_total_key_count() -> int:
	return _total_key_count


func get_renderable_key_count() -> int:
	return _renderable_keys.size()


func get_skipped_key_count() -> int:
	return _skipped_key_count


func get_cached_count() -> int:
	var count: int = 0
	for icon_key: StringName in _renderable_keys:
		if BuildingThumbnailCache.has_shared_sprite(&"icon", icon_key):
			count += 1
	return count


func get_failed_count() -> int:
	var count: int = 0
	for icon_key: StringName in _renderable_keys:
		if BuildingThumbnailCache.has_shared_sprite(&"icon", icon_key):
			continue
		if not BuildingThumbnailCache.is_shared_sprite_inflight(&"icon", icon_key):
			count += 1
	return count


func get_pending_count() -> int:
	var count: int = 0
	for icon_key: StringName in _renderable_keys:
		if BuildingThumbnailCache.has_shared_sprite(&"icon", icon_key):
			continue
		if BuildingThumbnailCache.is_shared_sprite_inflight(&"icon", icon_key):
			count += 1
	return count


func is_started() -> bool:
	return _started


func is_complete() -> bool:
	if not _started or _renderable_keys.is_empty():
		return false
	var cache: IconThumbnailCache = get_cache()
	if cache == null:
		return false
	return get_cached_count() + get_failed_count() >= _renderable_keys.size()


func _deferred_begin(serial: int) -> void:
	for _frame: int in range(STARTUP_DELAY_FRAMES):
		if not is_inside_tree():
			return
		await get_tree().process_frame
		if serial != _start_serial or not is_inside_tree():
			return
	# Never spin up background icon-render SubViewports (and their 3D lights)
	# while a live match HUD is active; resume once the player leaves the match
	# (e.g. back to main menu). Match play uses already-shared sprites plus
	# lazy on-demand tile captures only.
	while is_inside_tree() and BuildingThumbnailCache.live_match_hud_active(get_tree()):
		await get_tree().process_frame
		if serial != _start_serial or not is_inside_tree():
			return
	_begin_prewarm()


func _begin_prewarm() -> void:
	if _cache != null and is_instance_valid(_cache):
		return
	if not is_inside_tree() or not IconThumbnailCache.is_renderer_available():
		return
	_total_key_count = 0
	_renderable_keys.clear()
	_skipped_key_count = 0
	var all_keys: Array[StringName] = IconThumbnailCache.collect_icon_keys()
	_total_key_count = all_keys.size()
	for icon_key: StringName in all_keys:
		var definition: Variant = IconThumbnailCache.definition_for_key(icon_key)
		if IconThumbnailCache.has_3d_source(icon_key, definition):
			_renderable_keys.append(icon_key)
		else:
			_skipped_key_count += 1
	_cache = IconThumbnailCache.new()
	_cache.name = "PrewarmIconCache"
	_cache.process_mode = Node.PROCESS_MODE_ALWAYS
	_cache.batch_size = PREWARM_BATCH_SIZE
	_cache.inter_batch_frame_gap = PREWARM_FRAME_GAP
	_cache.suspend_when_live_match = true
	add_child(_cache)
	_cache.preload_many(_renderable_keys)
