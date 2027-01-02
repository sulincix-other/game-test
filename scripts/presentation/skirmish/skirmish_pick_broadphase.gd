extends RefCounted
## Presentation-only spatial-hash broadphase for hover picking.
##
## Converts the cursor pixel neighbourhood into a conservative world XZ rect
## around the ground hit and asks [SkirmishWorld.collect_pick_candidates_in_rect]
## for nearby selectables. The exact [SkirmishPicking] geometric picker still
## decides the winner on this small candidate list, so fog, selection rules and
## tie-breaking stay unchanged. Falls back (returns false) when there is no
## ground hit, no world broadphase, or a non-perspective/orthographic camera.

const SCREEN_PROBE_MARGIN_PIXELS: float = 16.0
const WORLD_PAD_MIN: float = 1.5
const WORLD_PAD_PIXELS: float = 6.0
## Fallback rect margins when a corner ground ray misses (sky/horizon).
const PICK_MARGIN_PIXELS: float = 40.0
const PIXEL_SLOPE_FACTOR: float = 1.2
const TERRAIN_RELIEF_MARGIN: float = 6.0
const MIN_HALF_WORLD: float = 6.0

var _world: SkirmishWorld = null
var _picker: WorldPicker = null
var _provider: Callable = Callable()
var _last_ground_y: float = 0.0


func configure(world: Node3D, picker: WorldPicker) -> void:
	_world = world as SkirmishWorld if world is SkirmishWorld else null
	_picker = picker
	_provider = Callable(self, "_collect") if _world != null else Callable()


func provider() -> Callable:
	return _provider


func is_usable() -> bool:
	return _provider.is_valid() and _world != null and is_instance_valid(_world)


func state_version() -> int:
	if _world == null or not is_instance_valid(_world):
		return 0
	return _world.get_pick_state_version()


func _collect(camera: Camera3D, screen_position: Vector2, out_candidates: Array) -> bool:
	if not is_usable() or _picker == null or not is_instance_valid(_picker):
		return false
	if camera == null or not is_instance_valid(camera) or not camera.is_inside_tree():
		return false
	var ground: WorldPicker.GroundPickResult = _picker.pick_ground(screen_position)
	var rect: Rect2 = Rect2()
	if ground != null and ground.has_hit:
		_last_ground_y = ground.world_position.y
		rect = collect_world_rect(_picker, camera, screen_position, ground.world_position)
	else:
		# Camera edge-pan can point past the terrain edge: intersect the cursor
		# ray with the last valid ground-height plane and use the conservative
		# fallback rect so hovering outside terrain never triggers a full scan.
		var ray_origin: Vector3 = camera.project_ray_origin(screen_position)
		var ray_dir: Vector3 = camera.project_ray_normal(screen_position)
		if ray_dir.y >= -0.0001:
			out_candidates.clear()
			return true
		var hit_t: float = (_last_ground_y - ray_origin.y) / ray_dir.y
		rect = pick_world_rect(camera, ray_origin + ray_dir * hit_t)
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		out_candidates.clear()
		return true
	out_candidates.clear()
	return _world.collect_pick_candidates_in_rect(rect, out_candidates)


## Bounds the on-screen terrain footprint around the cursor (centre + four
## corner rays) so slopes/hills are covered without an oversized flat margin.
static func collect_world_rect(
	picker: WorldPicker, camera: Camera3D, screen_position: Vector2, center_world: Vector3
) -> Rect2:
	var min_x: float = center_world.x
	var max_x: float = center_world.x
	var min_z: float = center_world.z
	var max_z: float = center_world.z
	var offsets: Array[Vector2] = [
		Vector2(-SCREEN_PROBE_MARGIN_PIXELS, -SCREEN_PROBE_MARGIN_PIXELS),
		Vector2(SCREEN_PROBE_MARGIN_PIXELS, -SCREEN_PROBE_MARGIN_PIXELS),
		Vector2(SCREEN_PROBE_MARGIN_PIXELS, SCREEN_PROBE_MARGIN_PIXELS),
		Vector2(-SCREEN_PROBE_MARGIN_PIXELS, SCREEN_PROBE_MARGIN_PIXELS),
	]
	for offset: Vector2 in offsets:
		var pick: WorldPicker.GroundPickResult = picker.pick_ground(screen_position + offset)
		if pick == null or not pick.has_hit:
			return pick_world_rect(camera, center_world)
		var pos: Vector3 = pick.world_position
		min_x = minf(min_x, pos.x)
		max_x = maxf(max_x, pos.x)
		min_z = minf(min_z, pos.z)
		max_z = maxf(max_z, pos.z)
	var pad: float = WORLD_PAD_MIN
	var viewport: Viewport = camera.get_viewport()
	if viewport != null:
		var viewport_size: Vector2 = viewport.get_visible_rect().size
		var camera_xform: Transform3D = camera.global_transform
		var forward: Vector3 = (-camera_xform.basis.z).normalized()
		var depth: float = maxf((center_world - camera.global_position).dot(forward), 1.0)
		var px_per_world: float = 0.0
		if camera.projection == Camera3D.PROJECTION_PERSPECTIVE and viewport_size.x > 0.0:
			px_per_world = camera.get_camera_projection().x.x * viewport_size.x * 0.5 / depth
		elif camera.projection == Camera3D.PROJECTION_ORTHOGONAL and viewport_size.x > 0.0:
			px_per_world = camera.get_camera_projection().x.x * viewport_size.x * 0.5
		if px_per_world > 0.0001:
			pad = maxf(WORLD_PAD_MIN, WORLD_PAD_PIXELS / px_per_world)
	return Rect2(
		min_x - pad, min_z - pad,
		max_x - min_x + pad * 2.0, max_z - min_z + pad * 2.0
	)


## Conservative world XZ rectangle covering selectable centres whose screen
## projection can fall inside the pick pixel threshold near the cursor.
static func pick_world_rect(camera: Camera3D, ground_pos: Vector3) -> Rect2:
	if camera == null or not is_instance_valid(camera) or not camera.is_inside_tree():
		return Rect2()
	var viewport: Viewport = camera.get_viewport()
	if viewport == null:
		return Rect2()
	var viewport_size: Vector2 = viewport.get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return Rect2()
	var camera_xform: Transform3D = camera.global_transform
	var forward: Vector3 = (-camera_xform.basis.z).normalized()
	var depth: float = maxf((ground_pos - camera.global_position).dot(forward), 1.0)
	var px_per_world: float = 0.0
	if camera.projection == Camera3D.PROJECTION_PERSPECTIVE:
		px_per_world = camera.get_camera_projection().x.x * viewport_size.x * 0.5 / depth
	elif camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
		px_per_world = camera.get_camera_projection().x.x * viewport_size.x * 0.5
	else:
		return Rect2()
	if px_per_world <= 0.0001:
		return Rect2()
	var half_world: float = maxf(
		MIN_HALF_WORLD,
		PICK_MARGIN_PIXELS / px_per_world * PIXEL_SLOPE_FACTOR + TERRAIN_RELIEF_MARGIN
	)
	return Rect2(
		ground_pos.x - half_world, ground_pos.z - half_world,
		half_world * 2.0, half_world * 2.0
	)
