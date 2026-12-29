class_name BuildingThumbnailCache
extends Node
## Renders each [BuildingDefinition]'s real [PlaceholderModelFactory] model into a
## small transparent 3D thumbnail and caches the resulting [ImageTexture] per
## building id for the HUD command menu.
##
## Presentation only: never mutates gameplay state. Captures are deferred and
## batched (up to [member batch_size] offscreen SubViewports render in the same
## frame, each with its own World3D and a fixed 3/4 framing computed from the
## model AABB). Every SubViewport/model is freed right after its pixels are read.
## When rendering is unavailable (headless tests, dummy renderer, or
## [member render_enabled] disabled) [method get_texture] returns null without
## creating viewports or logging, and tiles fall back to their 2D icon.
##
## Rendered sprites live in memory only: besides the per-instance cache they are
## published to a process-wide in-memory 2D sprite cache shared by every cache
## instance (HUD, menus, inspect overlay, later matches, startup prewarm). A
## process-wide in-flight registry deduplicates capture requests across
## instances, so a HUD or inspect cache asking for a key that background prewarm
## already claimed waits for the shared sprite instead of starting a second 3D
## capture. No disk or res:// icon files are read or written. [method clear]
## only drops the per-instance cache and cancels pending captures; shared
## sprites survive by design.
##
## [signal thumbnail_ready] fires once per captured building so the menu can
## swap the fallback icon for the cached thumbnail without rebuilding tiles.

signal thumbnail_ready(building_id: StringName)

const THUMBNAIL_SIZE: int = 128
const CAMERA_FOV_DEG: float = 30.0
const VIEW_YAW_DEG: float = 35.0
const VIEW_PITCH_DEG: float = 26.0
const FRAME_FILL: float = 0.88
const CONTENT_MARGIN_PX: int = 4
const MAX_BATCH: int = 8
const MIN_USED_PIXELS: int = 4
const MIN_DISTANCE: float = 0.5
const CAMERA_NEAR: float = 0.05
const CAMERA_FAR: float = 240.0
const AMBIENT_COLOR := Color(0.70, 0.76, 0.84)
const AMBIENT_ENERGY: float = 0.55
const KEY_LIGHT_COLOR := Color(1.0, 0.95, 0.86)
const FILL_LIGHT_COLOR := Color(0.72, 0.82, 1.0)
const RIM_LIGHT_COLOR := Color(1.0, 0.90, 0.72)

## Process-wide 2D sprite cache shared by all cache instances. Keys are
## "tag|icon_key" so building (128 px) and icon (160 px) captures never mix.
static var _shared_sprites: Dictionary = {}
## Process-wide in-flight claims: shared key -> WeakRef of the cache instance
## currently rendering it. Prevents duplicate 3D work across instances.
static var _inflight_owners: Dictionary = {}
## Live cache instances (WeakRef) notified when a shared sprite completes.
static var _live_instances: Array[WeakRef] = []

## When false, [method is_available] reports false even on a rendered client.
var render_enabled: bool = true
## Maximum offscreen SubViewports rendered in one batch frame.
var batch_size: int = MAX_BATCH
## Extra process frames yielded between batches (lets menus/HUD stay responsive).
var inter_batch_frame_gap: int = 0
## Background capture caches (startup icon prewarm) suspend their queue while a
## live SkirmishHud match scene is active so offscreen SubViewport lights and
## render targets never compete with battle frames. Resumes after the match.
var suspend_when_live_match: bool = false
## Group that active match HUDs join (see SkirmishHud._enter_tree).
const LIVE_HUD_GROUP: StringName = &"skirmish_hud_active"

var _cache: Dictionary = {}
var _pending: Dictionary = {}
var _failed: Dictionary = {}
var _queue: Array[StringName] = []
var _claims: Dictionary = {}
var _active_viewports: Dictionary = {}
var _batch_running: bool = false
var _generation: int = 0


func _enter_tree() -> void:
	_register_instance(self)


func _exit_tree() -> void:
	# Invalidate in-flight batches and release claims so waiters can recover.
	_generation += 1
	_queue.clear()
	_pending.clear()
	_batch_running = false
	_free_active_viewports()
	_release_all_claims()
	_unregister_instance(self)


## True when offscreen 3D rendering can run on this client (not headless/dummy).
func is_available() -> bool:
	return render_enabled and is_renderer_available()


## Returns the cached thumbnail for [param building_id], or null while the
## capture is still pending, failed, or rendering is unavailable. The first
## call on an available renderer queues a deferred capture (or joins an
## in-flight capture owned by another cache instance such as startup prewarm).
func get_texture(building_id: StringName, definition: Variant = null) -> Texture2D:
	if building_id == &"":
		return null
	if _cache.has(building_id):
		return _cache[building_id] as Texture2D
	var cached: Texture2D = _lookup_sprite(building_id)
	if cached != null:
		_cache[building_id] = cached
		_pending.erase(building_id)
		_failed.erase(building_id)
		return cached
	_request(building_id, definition, true)
	return null


## Queues a capture without waiting for a tile to ask for it (e.g. build page
## buildings at match start, or background icon prewarm). Shared sprites are
## returned immediately; a capture already claimed by another instance (such as
## startup prewarm) is only prioritized, never duplicated.
func preload_building(building_id: StringName, definition: Variant = null) -> void:
	if building_id == &"" or _cache.has(building_id):
		return
	var cached: Texture2D = _lookup_sprite(building_id)
	if cached != null:
		_cache[building_id] = cached
		_pending.erase(building_id)
		return
	_request(building_id, definition, false)


## Drops every per-instance cached texture and cancels pending captures. The
## process-wide shared memory sprite cache is intentionally kept so reopening a
## menu/HUD or starting a new match never re-renders a 3D tile again. Use
## [method clear_shared_sprites] in tests.
func clear() -> void:
	_generation += 1
	_queue.clear()
	_pending.clear()
	_failed.clear()
	_cache.clear()
	_batch_running = false
	_free_active_viewports()
	_release_all_claims()


## True when [param building_id] already has a ready shared sprite for [param tag].
static func has_shared_sprite(tag: StringName, building_id: StringName) -> bool:
	return _shared_sprites.has("%s|%s" % [String(tag), String(building_id)])


## True while some live cache instance is currently rendering the shared key.
static func is_shared_sprite_inflight(tag: StringName, building_id: StringName) -> bool:
	var key: String = "%s|%s" % [String(tag), String(building_id)]
	if not _inflight_owners.has(key):
		return false
	var owner_ref: WeakRef = _inflight_owners[key] as WeakRef
	if owner_ref == null:
		_inflight_owners.erase(key)
		return false
	var owner: Variant = owner_ref.get_ref()
	if owner == null or not is_instance_valid(owner):
		_inflight_owners.erase(key)
		return false
	return true


## Number of entries in the process-wide 2D sprite cache. Pass a tag
## ("building" or "icon") to count one namespace, empty for all.
static func get_shared_sprite_count(tag: StringName = &"") -> int:
	if tag == &"":
		return _shared_sprites.size()
	var prefix: String = "%s|" % String(tag)
	var count: int = 0
	for key: Variant in _shared_sprites.keys():
		if String(key).begins_with(prefix):
			count += 1
	return count


## Clears the process-wide in-memory 2D sprite cache (optionally one tag
## namespace). Intended for tests/tools.
static func clear_shared_sprites(tag: StringName = &"") -> void:
	if tag == &"":
		_shared_sprites.clear()
		return
	var prefix: String = "%s|" % String(tag)
	for key: Variant in _shared_sprites.keys():
		if String(key).begins_with(prefix):
			_shared_sprites.erase(key)


## Cache namespace for the shared sprite caches (subclasses override so
## differently sized renders never collide).
func _sprite_cache_tag() -> StringName:
	return &"building"


func _shared_sprite_key(building_id: StringName) -> String:
	return "%s|%s" % [String(_sprite_cache_tag()), String(building_id)]


func _lookup_sprite(building_id: StringName) -> Texture2D:
	if not is_available():
		return null
	var shared_key: String = _shared_sprite_key(building_id)
	if _shared_sprites.has(shared_key):
		var shared: Texture2D = _shared_sprites[shared_key] as Texture2D
		if shared != null:
			return shared
		_shared_sprites.erase(shared_key)
	return null


## True once [param building_id] has an instance-cached texture.
func has_texture(building_id: StringName) -> bool:
	return _cache.has(building_id)


## True while [param building_id] waits for its capture batch or another owner.
func is_pending(building_id: StringName) -> bool:
	return _pending.has(building_id)


## Number of cached thumbnails held by this instance.
func get_cached_count() -> int:
	return _cache.size()


## Number of queued, in-flight, or awaited captures for this instance.
func get_pending_count() -> int:
	return _pending.size()


## Number of keys this instance failed to resolve or render.
func get_failed_count() -> int:
	return _failed.size()


## Model key used for a building: the definition's model_key, else the building
## id itself when it names a known placeholder structure key; empty when
## neither resolves.
static func resolve_model_key(building_id: StringName, definition: Variant) -> StringName:
	var key: StringName = &""
	if definition is Dictionary:
		key = StringName(str((definition as Dictionary).get("model_key", "")))
	elif definition != null and definition is Object:
		var raw: Variant = (definition as Object).get("model_key")
		if raw != null:
			key = StringName(str(raw))
	if key == &"":
		key = building_id
	# Building cache only accepts building.* structure keys; unit/prop icon keys
	# are resolved by the IconThumbnailCache subclass instead.
	if key == &"" or not String(key).begins_with("building."):
		return &""
	if WallChainGhostPreview.is_ditch_model_key(key):
		return key if WallChainGhostPreview.has_ditch_model() else &""
	if key != &"building.wooden_bridge" and not PlaceholderModelFactory.is_known_key(key):
		return &""
	return key


## True when the offscreen renderer is usable (not the headless display server
## and not Godot's dummy rendering driver).
static func is_renderer_available() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	var driver: String = RenderingServer.get_current_rendering_driver_name()
	return not driver.is_empty() and driver != "dummy"


## Camera basis for the fixed 3/4 view: +Z points from the focus toward the
## camera (so the camera looks along -Z), +X is screen-right, +Y is screen-up.
static func compute_view_basis(yaw_deg: float, pitch_deg: float) -> Basis:
	var yaw: float = deg_to_rad(yaw_deg)
	var pitch: float = deg_to_rad(pitch_deg)
	var z_axis: Vector3 = Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)).normalized()
	var x_axis: Vector3 = Vector3.UP.cross(z_axis)
	if x_axis.length_squared() < 0.000001:
		x_axis = Vector3.RIGHT
	x_axis = x_axis.normalized()
	var y_axis: Vector3 = z_axis.cross(x_axis).normalized()
	return Basis(x_axis, y_axis, z_axis)


## Frames [param bounds] from a fixed 3/4 view: the camera sits along the view
## basis +Z at the smallest distance that keeps every AABB corner inside the
## square FOV cone scaled by [param fill] (1.0 = corners touch the frame edge).
static func compute_framing(bounds: AABB, fov_deg: float, yaw_deg: float, pitch_deg: float, fill: float = FRAME_FILL) -> Dictionary:
	var basis: Basis = compute_view_basis(yaw_deg, pitch_deg)
	var focus: Vector3 = bounds.get_center()
	var tan_half: float = tan(deg_to_rad(fov_deg * 0.5)) * clampf(fill, 0.1, 1.0)
	var distance: float = MIN_DISTANCE
	for corner: Vector3 in aabb_corners(bounds):
		var rel: Vector3 = corner - focus
		var toward_camera: float = rel.dot(basis.z)
		var lateral: float = maxf(absf(rel.dot(basis.x)), absf(rel.dot(basis.y)))
		distance = maxf(distance, toward_camera + lateral / tan_half)
	var camera_position: Vector3 = focus + basis.z * distance
	return {
		"focus": focus,
		"camera_position": camera_position,
		"distance": distance,
		"basis": basis,
		"transform": Transform3D(basis, camera_position),
	}


## Square canvas layout for a cropped render: the visible region is centred on
## a transparent canvas whose side fits the larger region dimension plus
## [param margin] on both sides (no resampling, so no alpha-edge halos).
static func compute_crop_layout(used: Rect2i, margin: int) -> Dictionary:
	var side: int = maxi(maxi(used.size.x, used.size.y) + margin * 2, 1)
	var dst_position := Vector2i((side - used.size.x) / 2, (side - used.size.y) / 2)
	return {"canvas_size": side, "dst_position": dst_position, "source": used}


## A captured frame is usable only when it contains a visible, non-degenerate
## model silhouette (blank/transparent frames fall back to the 2D icon).
static func is_used_rect_valid(used: Rect2i) -> bool:
	return used.size.x >= MIN_USED_PIXELS and used.size.y >= MIN_USED_PIXELS


## World-space AABB of every [VisualInstance3D] in [param model]'s subtree,
## accumulated from local transforms relative to the model root.
static func compute_model_bounds(model: Node3D) -> AABB:
	var state: Array = [AABB(), false]
	if model != null:
		# Include the model root's own transform (some placeholder resource
		# models carry a non-uniform root scale); the thumbnail camera frames
		# the rendered subtree, not just its local-space children.
		_accumulate_bounds(model, model.transform, state)
	if not bool(state[1]):
		return AABB(Vector3(-0.5, 0.0, -0.5), Vector3(1.0, 1.0, 1.0))
	return state[0] as AABB


## Corners of [param box] (static helper shared with tests).
static func aabb_corners(box: AABB) -> Array[Vector3]:
	var corners: Array[Vector3] = []
	for index: int in range(8):
		corners.append(Vector3(
			box.position.x + (box.size.x if (index & 1) != 0 else 0.0),
			box.position.y + (box.size.y if (index & 2) != 0 else 0.0),
			box.position.z + (box.size.z if (index & 4) != 0 else 0.0)
		))
	return corners


## Converts a captured viewport image into a cropped, transparent, square
## RGBA8 [Image] (without mipmaps); null when the frame is blank.
static func cropped_image_from_render(image: Image) -> Image:
	if image == null or image.is_empty():
		return null
	if image.get_format() != Image.FORMAT_RGBA8:
		image.convert(Image.FORMAT_RGBA8)
	var used: Rect2i = image.get_used_rect()
	if not is_used_rect_valid(used):
		return null
	var layout: Dictionary = compute_crop_layout(used, CONTENT_MARGIN_PX)
	var canvas_size: int = int(layout["canvas_size"])
	var canvas: Image = Image.create(canvas_size, canvas_size, false, Image.FORMAT_RGBA8)
	canvas.fill(Color(0.0, 0.0, 0.0, 0.0))
	var region: Image = image.get_region(used)
	canvas.blit_rect(region, Rect2i(Vector2i.ZERO, region.get_size()), layout["dst_position"] as Vector2i)
	return canvas


## Converts a captured viewport image into a cropped, transparent, square
## [ImageTexture] with mipmaps; null when the frame is blank.
static func texture_from_render(image: Image) -> Texture2D:
	var canvas: Image = cropped_image_from_render(image)
	if canvas == null:
		return null
	canvas.generate_mipmaps()
	return ImageTexture.create_from_image(canvas)


## Reads a viewport render target and returns the cropped square sprite image.
func capture_viewport_image(viewport: SubViewport) -> Image:
	if viewport == null:
		return null
	var viewport_texture: ViewportTexture = viewport.get_texture()
	if viewport_texture == null:
		return null
	return cropped_image_from_render(viewport_texture.get_image())


## Reads a viewport render target and converts it to a cacheable texture.
func capture_viewport_texture(viewport: SubViewport) -> Texture2D:
	var canvas: Image = capture_viewport_image(viewport)
	if canvas == null:
		return null
	canvas.generate_mipmaps()
	return ImageTexture.create_from_image(canvas)


## Resolves a request into a capture spec dictionary; empty when the id has no
## 3D source (fails fast, tile keeps its 2D fallback). Subclasses override this
## to support more icon categories.
func _resolve_spec(building_id: StringName, definition: Variant) -> Dictionary:
	var model_key: StringName = resolve_model_key(building_id, definition)
	if model_key == &"":
		return {}
	return {"kind": &"model", "key": model_key, "category": &"building"}


## Builds the capture model for a spec (overridable for procedural icon props).
func _build_model(spec: Dictionary) -> Node3D:
	var model_key: StringName = StringName(str(spec.get("key", &"")))
	if model_key == &"building.wooden_bridge":
		return WoodenBridgeModel.build()
	if WallChainGhostPreview.is_ditch_model_key(model_key):
		return WallChainGhostPreview.build_ditch_model()
	if model_key == &"" or not PlaceholderModelFactory.is_known_key(model_key):
		return null
	return PlaceholderModelFactory.build_model(model_key)


# Capture presentation seams (subclasses tune resolution/framing per category).
func _thumbnail_size() -> int:
	return THUMBNAIL_SIZE


func _view_params(_spec: Dictionary) -> Vector3:
	return Vector3(VIEW_YAW_DEG, VIEW_PITCH_DEG, FRAME_FILL)


func _viewport_node_name() -> String:
	return "BuildingThumbnailViewport"


func _request(building_id: StringName, definition: Variant, wait_for_shared: bool) -> void:
	if not is_available() or not is_inside_tree():
		return
	if _cache.has(building_id) or _pending.has(building_id) or _failed.has(building_id):
		return
	var spec: Dictionary = _resolve_spec(building_id, definition)
	if spec.is_empty():
		_failed[building_id] = true
		return
	_enqueue_spec(building_id, spec, true, wait_for_shared)


## Claims a capture slot and queues [param building_id], or joins a capture
## owned by another cache instance (registering a waiter when this cache needs
## the [signal thumbnail_ready] notification for a visible tile).
func _enqueue_spec(building_id: StringName, spec: Dictionary, auto_start: bool, wait_for_signal: bool = true) -> void:
	if spec.is_empty() or not is_available() or not is_inside_tree():
		return
	if _cache.has(building_id) or _pending.has(building_id) or _failed.has(building_id):
		return
	if not _claim_shared_key(building_id):
		if wait_for_signal:
			_pending[building_id] = spec
			_prioritize_external(building_id)
		return
	_pending[building_id] = spec
	_queue.append(building_id)
	if auto_start and not _batch_running:
		_run_batch()


func _claim_shared_key(building_id: StringName) -> bool:
	var key: String = _shared_sprite_key(building_id)
	if _shared_sprites.has(key):
		return false
	if _inflight_owners.has(key):
		var owner_ref: WeakRef = _inflight_owners[key] as WeakRef
		if owner_ref != null:
			var owner: Variant = owner_ref.get_ref()
			if owner != null and is_instance_valid(owner):
				return false
		_inflight_owners.erase(key)
	_inflight_owners[key] = weakref(self)
	_claims[key] = building_id
	return true


func _owns_claim(building_id: StringName) -> bool:
	return _claims.has(_shared_sprite_key(building_id))


func _inflight_owner(building_id: StringName) -> BuildingThumbnailCache:
	var key: String = _shared_sprite_key(building_id)
	if not _inflight_owners.has(key):
		return null
	var owner_ref: WeakRef = _inflight_owners[key] as WeakRef
	if owner_ref == null:
		_inflight_owners.erase(key)
		return null
	var owner: Variant = owner_ref.get_ref()
	if owner == null or not is_instance_valid(owner) or not (owner is BuildingThumbnailCache):
		_inflight_owners.erase(key)
		return null
	return owner as BuildingThumbnailCache


func _prioritize_external(building_id: StringName) -> void:
	var owner: BuildingThumbnailCache = _inflight_owner(building_id)
	if owner != null and owner != self:
		owner._prioritize_id(building_id)


func _prioritize_id(building_id: StringName) -> void:
	if not _pending.has(building_id) or not _owns_claim(building_id):
		return
	var index: int = _queue.find(building_id)
	if index > 0:
		_queue.remove_at(index)
		_queue.push_front(building_id)


## Reorders this instance's queued captures so [param ids] render next
## (preserving their order); ids not owned/queued here are ignored.
func prioritize_keys(ids: Array[StringName]) -> void:
	if _queue.is_empty() or ids.is_empty():
		return
	var head: Array[StringName] = []
	var chosen: Dictionary = {}
	for id: StringName in ids:
		if id == &"" or chosen.has(id):
			continue
		if _pending.has(id) and _owns_claim(id) and _queue.has(id):
			head.append(id)
			chosen[id] = true
	if head.is_empty():
		return
	var rest: Array[StringName] = []
	for id: StringName in _queue:
		if not chosen.has(id):
			rest.append(id)
	var merged: Array[StringName] = []
	merged.append_array(head)
	merged.append_array(rest)
	_queue = merged


## Asks whichever live cache instances own in-flight captures for [param ids]
## in [param tag] to render them next (used by HUD setup to prioritize startup
## prewarm without duplicating any capture).
static func prioritize_shared_keys(tag: StringName, ids: Array[StringName]) -> void:
	if ids.is_empty():
		return
	var grouped: Dictionary = {}
	for id: StringName in ids:
		if id == &"":
			continue
		var key: String = "%s|%s" % [String(tag), String(id)]
		if not _inflight_owners.has(key):
			continue
		var owner_ref: WeakRef = _inflight_owners[key] as WeakRef
		var owner: Variant = owner_ref.get_ref() if owner_ref != null else null
		if owner == null or not is_instance_valid(owner) or not (owner is BuildingThumbnailCache):
			continue
		var owner_cache: BuildingThumbnailCache = owner as BuildingThumbnailCache
		var owner_id: int = owner_cache.get_instance_id()
		if not grouped.has(owner_id):
			grouped[owner_id] = {"owner": owner_cache, "ids": []}
		var entry: Dictionary = grouped[owner_id] as Dictionary
		var raw_ids: Array = entry["ids"] as Array
		raw_ids.append(id)
	for raw_entry: Variant in grouped.values():
		var entry: Dictionary = raw_entry as Dictionary
		var owner_cache: BuildingThumbnailCache = entry["owner"] as BuildingThumbnailCache
		var raw_ids: Array = entry["ids"] as Array
		var typed_ids: Array[StringName] = []
		for raw_id: Variant in raw_ids:
			typed_ids.append(StringName(str(raw_id)))
		owner_cache.prioritize_keys(typed_ids)


func _release_claim(building_id: StringName, notify_waiters: bool = true) -> void:
	var key: String = _shared_sprite_key(building_id)
	if not _claims.has(key):
		return
	_claims.erase(key)
	var removed: bool = false
	if _inflight_owners.has(key):
		var owner_ref: WeakRef = _inflight_owners[key] as WeakRef
		if owner_ref != null and owner_ref.get_ref() == self:
			_inflight_owners.erase(key)
			removed = true
	if removed and notify_waiters:
		for other: BuildingThumbnailCache in _live_cache_instances():
			if other != self and other._sprite_cache_tag() == _sprite_cache_tag():
				other._receive_claim_released(building_id)


func _release_all_claims() -> void:
	if _claims.is_empty():
		return
	var released: Array[StringName] = []
	for raw_key: Variant in _claims.keys():
		var key: String = String(raw_key)
		var building_id: StringName = _claims[raw_key] as StringName
		if _inflight_owners.has(key):
			var owner_ref: WeakRef = _inflight_owners[key] as WeakRef
			if owner_ref != null and owner_ref.get_ref() == self:
				_inflight_owners.erase(key)
				released.append(building_id)
	_claims.clear()
	if released.is_empty():
		return
	for other: BuildingThumbnailCache in _live_cache_instances():
		if other == self or other._sprite_cache_tag() != _sprite_cache_tag():
			continue
		for building_id: StringName in released:
			other._receive_claim_released(building_id)


## True while a live match HUD exists in the scene tree.
static func live_match_hud_active(tree: SceneTree) -> bool:
	return tree != null and tree.get_first_node_in_group(LIVE_HUD_GROUP) != null


func _should_suspend_for_live_match() -> bool:
	return suspend_when_live_match and is_inside_tree() and live_match_hud_active(get_tree())


func _run_batch() -> void:
	if _batch_running:
		return
	_batch_running = true
	var gen: int = _generation
	while not _queue.is_empty():
		while _should_suspend_for_live_match():
			if gen != _generation or not is_inside_tree():
				return
			await get_tree().process_frame
		if gen != _generation or not is_inside_tree():
			return
		var limit: int = maxi(batch_size, 1)
		var batch: Array[StringName] = []
		while not _queue.is_empty() and batch.size() < limit:
			var next_id: StringName = _queue.pop_front()
			if _pending.has(next_id) and _owns_claim(next_id):
				batch.append(next_id)
		if batch.is_empty():
			continue
		await _render_batch(batch)
		if gen != _generation or not is_inside_tree():
			return
		for id: StringName in batch:
			_pending.erase(id)
			if _cache.has(id):
				_release_claim(id)
				thumbnail_ready.emit(id)
			else:
				_failed[id] = true
				_release_claim(id, false)
				_broadcast_failure(id)
		for _gap: int in range(maxi(inter_batch_frame_gap, 0)):
			if gen != _generation or not is_inside_tree() or _queue.is_empty():
				break
			await get_tree().process_frame
	if gen == _generation:
		_batch_running = false


## Renders one batch in parallel (overridable seam for headless cache tests).
func _render_batch(batch: Array[StringName]) -> void:
	if not is_inside_tree():
		return
	var viewports: Dictionary = {}
	for id: StringName in batch:
		if not _pending.has(id) or not _owns_claim(id):
			continue
		var raw_spec: Variant = _pending.get(id, {})
		var spec: Dictionary = raw_spec as Dictionary if raw_spec is Dictionary else {}
		var viewport: SubViewport = _create_viewport(spec)
		if viewport != null:
			viewports[id] = viewport
			_active_viewports[id] = viewport
	if viewports.is_empty():
		return
	var tree: SceneTree = get_tree()
	await tree.process_frame
	await tree.process_frame
	await RenderingServer.frame_post_draw
	for id: StringName in viewports.keys():
		var viewport: SubViewport = viewports[id] as SubViewport
		_active_viewports.erase(id)
		if viewport == null or not is_instance_valid(viewport):
			continue
		var canvas: Image = capture_viewport_image(viewport)
		_free_viewport(viewport)
		# Only store results for batches that are still wanted and owned:
		# clear()/exit drops pending/claims so late captures are discarded.
		if canvas == null or not _pending.has(id) or _cache.has(id) or not _owns_claim(id):
			continue
		canvas.generate_mipmaps()
		var texture: Texture2D = ImageTexture.create_from_image(canvas)
		if texture == null:
			continue
		_cache[id] = texture
		_publish_shared_sprite(id, texture)


func _publish_shared_sprite(building_id: StringName, texture: Texture2D) -> void:
	if texture == null:
		return
	var key: String = _shared_sprite_key(building_id)
	_shared_sprites[key] = texture
	if _inflight_owners.has(key):
		var owner_ref: WeakRef = _inflight_owners[key] as WeakRef
		if owner_ref != null and owner_ref.get_ref() == self:
			_inflight_owners.erase(key)
	_claims.erase(key)
	for other: BuildingThumbnailCache in _live_cache_instances():
		if other == self or other._sprite_cache_tag() != _sprite_cache_tag():
			continue
		other._receive_shared_sprite(building_id, texture)


func _broadcast_failure(building_id: StringName) -> void:
	for other: BuildingThumbnailCache in _live_cache_instances():
		if other == self or other._sprite_cache_tag() != _sprite_cache_tag():
			continue
		other._receive_remote_failure(building_id)


func _receive_shared_sprite(building_id: StringName, texture: Texture2D) -> void:
	if texture == null or not _pending.has(building_id) or _cache.has(building_id):
		return
	_pending.erase(building_id)
	_failed.erase(building_id)
	_cache[building_id] = texture
	thumbnail_ready.emit(building_id)


func _receive_remote_failure(building_id: StringName) -> void:
	if not _pending.has(building_id):
		return
	_pending.erase(building_id)
	_failed[building_id] = true


func _receive_claim_released(building_id: StringName) -> void:
	if not _pending.has(building_id) or _cache.has(building_id):
		return
	if not is_available() or not is_inside_tree():
		return
	var raw_spec: Variant = _pending[building_id]
	if not (raw_spec is Dictionary):
		return
	var spec: Dictionary = raw_spec as Dictionary
	if spec.is_empty():
		return
	_pending.erase(building_id)
	_enqueue_spec(building_id, spec, true)


func _free_active_viewports() -> void:
	for raw_viewport: Variant in _active_viewports.values():
		var viewport: SubViewport = raw_viewport as SubViewport
		_free_viewport(viewport)
	_active_viewports.clear()


func _create_viewport(spec: Dictionary) -> SubViewport:
	if spec.is_empty():
		return null
	var model: Node3D = _build_model(spec)
	if model == null:
		return null
	var bounds: AABB = compute_model_bounds(model)
	var size_px: int = _thumbnail_size()
	var view_params: Vector3 = _view_params(spec)
	var viewport := SubViewport.new()
	viewport.name = _viewport_node_name()
	viewport.size = Vector2i(size_px, size_px)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.gui_disable_input = true
	viewport.add_child(_create_environment())
	viewport.add_child(_create_light("KeyLight", Vector3(-46.0, 38.0, 0.0), KEY_LIGHT_COLOR, 1.35))
	viewport.add_child(_create_light("FillLight", Vector3(-24.0, -70.0, 0.0), FILL_LIGHT_COLOR, 0.5))
	viewport.add_child(_create_light("RimLight", Vector3(-18.0, 190.0, 0.0), RIM_LIGHT_COLOR, 0.35))
	viewport.add_child(model)
	var camera := Camera3D.new()
	camera.name = "ThumbnailCamera"
	camera.fov = CAMERA_FOV_DEG
	camera.near = CAMERA_NEAR
	camera.far = CAMERA_FAR
	camera.current = true
	var framing: Dictionary = compute_framing(bounds, CAMERA_FOV_DEG, view_params.x, view_params.y, view_params.z)
	camera.transform = framing["transform"] as Transform3D
	viewport.add_child(camera)
	add_child(viewport)
	return viewport


func _create_environment() -> WorldEnvironment:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = AMBIENT_COLOR
	environment.ambient_light_energy = AMBIENT_ENERGY
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.05
	var world_environment := WorldEnvironment.new()
	world_environment.name = "ThumbnailEnvironment"
	world_environment.environment = environment
	return world_environment


func _create_light(light_name: String, rotation_deg: Vector3, color: Color, energy: float) -> DirectionalLight3D:
	var light := DirectionalLight3D.new()
	light.name = light_name
	light.rotation_degrees = rotation_deg
	light.light_color = color
	light.light_energy = energy
	light.shadow_enabled = false
	return light


func _free_viewport(viewport: SubViewport) -> void:
	if viewport == null or not is_instance_valid(viewport):
		return
	if viewport.get_parent() == self:
		remove_child(viewport)
	viewport.queue_free()


static func _register_instance(instance: BuildingThumbnailCache) -> void:
	for raw_ref: Variant in _live_instances:
		var ref: WeakRef = raw_ref as WeakRef
		if ref != null and ref.get_ref() == instance:
			return
	_live_instances.append(weakref(instance))


static func _unregister_instance(instance: BuildingThumbnailCache) -> void:
	var kept: Array[WeakRef] = []
	for raw_ref: Variant in _live_instances:
		var ref: WeakRef = raw_ref as WeakRef
		if ref == null:
			continue
		var target: Variant = ref.get_ref()
		if target == null or not is_instance_valid(target):
			continue
		if target == instance:
			continue
		kept.append(ref)
	_live_instances = kept


static func _live_cache_instances() -> Array[BuildingThumbnailCache]:
	var result: Array[BuildingThumbnailCache] = []
	var kept: Array[WeakRef] = []
	for raw_ref: Variant in _live_instances:
		var ref: WeakRef = raw_ref as WeakRef
		if ref == null:
			continue
		var target: Variant = ref.get_ref()
		if target == null or not is_instance_valid(target) or not (target is BuildingThumbnailCache):
			continue
		result.append(target as BuildingThumbnailCache)
		kept.append(ref)
	_live_instances = kept
	return result


static func _accumulate_bounds(node: Node, parent_xform: Transform3D, state: Array) -> void:
	if node is VisualInstance3D:
		var visual: VisualInstance3D = node as VisualInstance3D
		for corner: Vector3 in aabb_corners(visual.get_aabb()):
			var point: Vector3 = parent_xform * corner
			if bool(state[1]):
				state[0] = (state[0] as AABB).expand(point)
			else:
				state[0] = AABB(point, Vector3.ZERO)
				state[1] = true
	for child: Node in node.get_children():
		var child_xform: Transform3D = parent_xform
		if child is Node3D:
			child_xform = parent_xform * (child as Node3D).transform
		_accumulate_bounds(child, child_xform, state)
