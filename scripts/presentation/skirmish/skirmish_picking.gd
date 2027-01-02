class_name SkirmishPicking
extends RefCounted
## Pure screen-space picking helpers for skirmish entities (presentation only).
##
## Gameplay truth stays on the server; these helpers only project authoritative
## positions to viewport pixels so the input controller can turn clicks into
## entity candidates. No scene-tree lookups, selection or world mutation happen
## here, so the same code path is easy to reuse and reason about.

const PICK_MIN_PIXEL_RADIUS: float = 22.0
const PICK_PADDING_PIXELS: float = 8.0
const PICK_MIN_HEIGHT_OFFSET: float = 0.45
const PICK_MAX_HEIGHT_OFFSET: float = 1.5
const DEFAULT_PICK_RADIUS: float = 0.6
const PICK_HEIGHT_RADIUS_RATIO: float = 0.65


## Reusable projection record for hover picking: exact screen position, radius
## threshold and camera distance for one entity under one camera state. Cached
## per entity instance id and validated against position + selection radius.
class PickProjection:
	extends RefCounted
	var position: Vector3 = Vector3.ZERO
	var radius: float = -1.0
	var usable: bool = false
	var screen: Vector2 = Vector2.ZERO
	var threshold: float = 0.0
	var max_pixel: float = 0.0
	var camera_distance_sq: float = 0.0


## World-space point used to project an entity to the screen.
static func pick_point(entity: Variant) -> Vector3:
	if not _is_valid_object(entity):
		return Vector3.ZERO
	var base: Vector3 = entity.global_position
	var radius: float = 0.6
	if entity.has_method("get_selection_radius"):
		radius = float(entity.call("get_selection_radius"))
	return base + Vector3(
		0.0, clampf(radius * 0.65, PICK_MIN_HEIGHT_OFFSET, PICK_MAX_HEIGHT_OFFSET), 0.0
	)


## Screen position of an entity's pick point.
static func entity_screen_point(camera: Camera3D, entity: Variant) -> Vector2:
	if camera == null or not is_instance_valid(camera) or not camera.is_inside_tree():
		return Vector2.ZERO
	if not _is_valid_object(entity):
		return Vector2.ZERO
	return camera.unproject_position(pick_point(entity))


static func project_radius_pixels(camera: Camera3D, center: Vector3, radius: float) -> float:
	var screen_center: Vector2 = camera.unproject_position(center)
	return _project_radius_pixels_at_screen(camera, center, screen_center, radius)


## Reuses the already-projected [param screen_center] so each candidate needs
## one fewer camera unprojection per pick call.
static func _project_radius_pixels_at_screen(
	camera: Camera3D, center: Vector3, screen_center: Vector2, radius: float
) -> float:
	return _project_radius_pixels_with_right(
		camera, center, screen_center, radius, camera.global_transform.basis.x.normalized()
	)


## Same exact pixel-radius projection as [_project_radius_pixels_at_screen] but
## reuses the call-hoisted camera right axis (one fewer transform/normalize per
## candidate).
static func _project_radius_pixels_with_right(
	camera: Camera3D, center: Vector3, screen_center: Vector2, radius: float,
	right: Vector3
) -> float:
	var edge: Vector3 = center + right * maxf(radius, 0.1)
	if camera.is_position_behind(edge):
		return 0.0
	return absf(camera.unproject_position(edge).x - screen_center.x)


static func _selection_radius(entity: Variant) -> float:
	if entity == null or typeof(entity) != TYPE_OBJECT:
		return DEFAULT_PICK_RADIUS
	if entity is SkirmishUnitEntity:
		return (entity as SkirmishUnitEntity).get_selection_radius()
	if entity is BuildingEntity:
		return (entity as BuildingEntity).get_selection_radius()
	if entity is ResourceNodeEntity:
		return (entity as ResourceNodeEntity).get_selection_radius()
	if not is_instance_valid(entity):
		return DEFAULT_PICK_RADIUS
	if entity.has_method("get_selection_radius"):
		return float(entity.call("get_selection_radius"))
	return DEFAULT_PICK_RADIUS


static func _pick_center_with_radius(entity: Variant, radius: float) -> Vector3:
	var base: Vector3
	if entity is Node3D:
		base = (entity as Node3D).global_position
	else:
		base = entity.global_position
	return base + Vector3(
		0.0,
		clampf(
			radius * PICK_HEIGHT_RADIUS_RATIO, PICK_MIN_HEIGHT_OFFSET, PICK_MAX_HEIGHT_OFFSET
		),
		0.0
	)


## Returns the selectable entity nearest [param screen_position] within a pixel
## threshold derived from its selection radius, or null. [param visible_check]
## receives an entity and returns false when fog of war hides it.
static func pick_entity(
	camera: Camera3D, screen_position: Vector2, selectables: Array, visible_check: Callable,
	require_selectable: bool = true, projection_cache: Variant = null
) -> Variant:
	if camera == null or not is_instance_valid(camera) or not camera.is_inside_tree():
		return null
	var has_cache: bool = projection_cache is Dictionary
	var cache: Dictionary = projection_cache as Dictionary if has_cache else {}
	var best: Variant = null
	var best_score: float = INF
	var best_camera_distance: float = INF
	var camera_origin: Vector3 = camera.global_position
	var cam_xform: Transform3D = camera.global_transform
	var camera_right: Vector3 = cam_xform.basis.x.normalized()
	var camera_forward: Vector3 = (-cam_xform.basis.z).normalized()
	var viewport: Viewport = camera.get_viewport()
	var viewport_size: Vector2 = viewport.get_visible_rect().size if viewport != null else Vector2.ZERO
	var perspective_pixels: float = 0.0
	var use_radius_broadphase: bool = viewport_size.x > 0.0 and viewport_size.y > 0.0
	if use_radius_broadphase:
		if camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
			perspective_pixels = camera.get_camera_projection().x.x * viewport_size.x * 0.5
		elif camera.projection == Camera3D.PROJECTION_PERSPECTIVE:
			perspective_pixels = camera.get_camera_projection().x.x * viewport_size.x * 0.5
		else:
			use_radius_broadphase = false
	for entity: Variant in selectables:
		if not _is_valid_object(entity):
			continue
		var base_pos: Vector3 = (
			(entity as Node3D).global_position if entity is Node3D
			else entity.global_position
		)
		var radius: float = 0.0
		var cache_key: int = 0
		var cache_entry: PickProjection = null
		var pixel_distance: float = INF
		var threshold: float = 1.0
		var max_pixel: float = INF
		var camera_distance: float = INF
		if has_cache:
			cache_key = (entity as Object).get_instance_id()
			var raw_entry: Variant = cache.get(cache_key)
			if raw_entry is PickProjection:
				cache_entry = raw_entry as PickProjection
			if cache_entry == null:
				cache_entry = PickProjection.new()
				cache[cache_key] = cache_entry
				radius = _selection_radius(entity)
			elif entity is SkirmishUnitEntity:
				# Unit selection radius is immutable (definition/model/hero meta).
				radius = cache_entry.radius
			else:
				radius = _selection_radius(entity)
			if cache_entry.position == base_pos \
					and cache_entry.radius == radius and cache_entry.usable:
				pixel_distance = cache_entry.screen.distance_to(screen_position)
				if pixel_distance > cache_entry.max_pixel:
					continue
				threshold = cache_entry.threshold
				if threshold <= 0.0:
					# Lazily compute the exact radius threshold only when the
					# cursor enters this entity's conservative pixel limit.
					var cached_center: Vector3 = _pick_center_with_radius(entity, radius)
					var cached_radius_px: float = _project_radius_pixels_with_right(
						camera, cached_center, cache_entry.screen, radius, camera_right
					)
					threshold = maxf(PICK_MIN_PIXEL_RADIUS, cached_radius_px + PICK_PADDING_PIXELS)
					cache_entry.threshold = threshold
					cache_entry.max_pixel = minf(cache_entry.max_pixel, threshold)
					if pixel_distance > cache_entry.max_pixel:
						continue
				camera_distance = cache_entry.camera_distance_sq
				if require_selectable:
					if not entity.has_method("is_selectable") \
							or not bool(entity.call("is_selectable")):
						continue
				elif not is_attack_targetable_entity(entity):
					continue
				if visible_check.is_valid() and not bool(visible_check.call(entity)):
					continue
				var cached_score: float = pixel_distance / threshold
				if _is_better_pick(
					cached_score, camera_distance, entity,
					best_score, best_camera_distance, best
				):
					best = entity
					best_score = cached_score
					best_camera_distance = camera_distance
				continue
			cache_entry.position = base_pos
			cache_entry.radius = radius
			cache_entry.usable = false
			cache_entry.threshold = 0.0
		# Off-frustum entities are never clickable: reject them before any
		# screen unprojection.
		if not camera.is_position_in_frustum(base_pos) \
				and not camera.is_position_in_frustum(base_pos + Vector3(0.0, PICK_MAX_HEIGHT_OFFSET, 0.0)):
			continue
		# Geometric broadphase runs before the expensive readability/selection/
		# fog callbacks: at 1,000+ units only entities near the cursor pay them.
		# Coordinates use the same pick point/radius formulas as pick_point().
		if not has_cache:
			radius = _selection_radius(entity)
		var center: Vector3 = _pick_center_with_radius(entity, radius)
		if not camera.is_position_in_frustum(center):
			continue
		var screen: Vector2 = camera.unproject_position(center)
		pixel_distance = screen.distance_to(screen_position)
		camera_distance = camera_origin.distance_squared_to(center)
		var pixel_radius: float
		if use_radius_broadphase:
			var depth: float = (center - camera_origin).dot(camera_forward)
			var radius_pixels_est: float = 0.0
			if camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
				radius_pixels_est = maxf(radius, 0.1) * perspective_pixels
			elif depth > 0.0:
				radius_pixels_est = maxf(radius, 0.1) * perspective_pixels / depth
			# Cache the projection immediately (usable) with a conservative pixel
			# limit; exact radius threshold is computed lazily when approached.
			var intermediate_limit: float = maxf(
				PICK_MIN_PIXEL_RADIUS, radius_pixels_est + PICK_PADDING_PIXELS
			) + 0.25
			if has_cache and cache_entry != null:
				cache_entry.usable = true
				cache_entry.screen = screen
				cache_entry.threshold = 0.0
				cache_entry.max_pixel = intermediate_limit
				cache_entry.camera_distance_sq = camera_distance
			if pixel_distance > intermediate_limit:
				continue
			pixel_radius = _project_radius_pixels_with_right(
				camera, center, screen, radius, camera_right
			)
			threshold = maxf(PICK_MIN_PIXEL_RADIUS, pixel_radius + PICK_PADDING_PIXELS)
			max_pixel = minf(intermediate_limit, threshold)
			if has_cache and cache_entry != null:
				cache_entry.threshold = threshold
				cache_entry.max_pixel = max_pixel
			if pixel_distance > threshold:
				continue
		else:
			pixel_radius = _project_radius_pixels_with_right(
				camera, center, screen, radius, camera_right
			)
			threshold = maxf(PICK_MIN_PIXEL_RADIUS, pixel_radius + PICK_PADDING_PIXELS)
			max_pixel = threshold
			if has_cache and cache_entry != null:
				cache_entry.usable = true
				cache_entry.screen = screen
				cache_entry.threshold = threshold
				cache_entry.max_pixel = max_pixel
				cache_entry.camera_distance_sq = camera_distance
			if pixel_distance > threshold:
				continue
		if require_selectable:
			if not entity.has_method("is_selectable") or not bool(entity.call("is_selectable")):
				continue
		elif not is_attack_targetable_entity(entity):
			continue
		if visible_check.is_valid() and not bool(visible_check.call(entity)):
			continue
		# Smallest normalized hit wins (cursor nearest a small entity's centre);
		# ties go to the entity closer to the camera, then lower stable entity id.
		var score: float = pixel_distance / threshold
		if _is_better_pick(
			score, camera_distance, entity,
			best_score, best_camera_distance, best
		):
			best = entity
			best_score = score
			best_camera_distance = camera_distance
	return best


## Deterministic candidate-order-independent tie-break (score, camera distance,
## then lower stable entity id when both candidates expose one).
static func _is_better_pick(
	score: float, camera_distance: float, entity: Variant,
	best_score: float, best_camera_distance: float, best: Variant
) -> bool:
	if score < best_score - 0.0005:
		return true
	if absf(score - best_score) > 0.0005:
		return false
	if camera_distance < best_camera_distance - 0.0005:
		return true
	if absf(camera_distance - best_camera_distance) > 0.0005:
		return false
	if best == null:
		return true
	var entity_id: int = _stable_entity_id(entity)
	var best_id: int = _stable_entity_id(best)
	return entity_id > 0 and best_id > 0 and entity_id < best_id


static func _stable_entity_id(entity: Variant) -> int:
	if not _is_valid_object(entity):
		return 0
	var raw: Variant = entity.get("entity_id")
	if raw is int or raw is float:
		var value: int = int(raw)
		if value > 0:
			return value
	return 0


## True when an entity may be picked as a right-click/attack target: normal
## selectables plus non-selectable destructible natural features (bridges).
static func is_attack_targetable_entity(entity: Variant) -> bool:
	if not _is_valid_object(entity):
		return false
	if entity.has_method("is_natural_feature") and bool(entity.call("is_natural_feature")):
		return false
	if entity.has_method("is_attack_targetable"):
		return bool(entity.call("is_attack_targetable"))
	if entity.has_method("is_selectable"):
		return bool(entity.call("is_selectable"))
	return false


## Right-click/attack target picker: selectables only. Completed natural
## bridges are excluded so clicks over them resolve to ground move orders.
static func pick_attack_target(
	camera: Camera3D, screen_position: Vector2, targets: Array, visible_check: Callable
) -> Variant:
	return pick_entity(camera, screen_position, targets, visible_check, false)


## Right-click/command target picker reading world attack targets when present.
static func pick_command_target(
	camera: Camera3D, screen_position: Vector2, world: Object, selectables: Array,
	visible_check: Callable
) -> Variant:
	var targets: Array = selectables
	if world != null and is_instance_valid(world) and world.has_method("get_attack_targets"):
		var raw: Variant = world.call("get_attack_targets")
		if raw is Array:
			targets = raw as Array
	return pick_attack_target(camera, screen_position, targets, visible_check)


## True for completed neutral natural features (non-selectable, non-targetable).
static func is_natural_feature_target(entity: Variant) -> bool:
	if not _is_valid_object(entity):
		return false
	return entity.has_method("is_natural_feature") and bool(entity.call("is_natural_feature"))


## True for a completed neutral wooden bridge or ditch (worker-demolishable).
static func is_demolishable_neutral_feature(entity: Variant) -> bool:
	if not _is_valid_object(entity):
		return false
	if entity.has_method("is_alive") and not bool(entity.call("is_alive")):
		return false
	if entity.has_method("is_constructed") and not bool(entity.call("is_constructed")):
		return false
	if entity.has_method("is_natural_feature") and not bool(entity.call("is_natural_feature")):
		return false
	var owner: Variant = entity.get("owner_player_id")
	if not (owner is int or owner is float) or int(owner) != 0:
		return false
	var definition: Variant = entity.get("definition")
	if definition == null or typeof(definition) != TYPE_OBJECT or not is_instance_valid(definition as Object):
		return false
	var def_obj: Object = definition as Object
	var is_bridge: bool = bool(def_obj.get("is_bridge")) if def_obj.get("is_bridge") is bool else false
	var is_ditch: bool = bool(def_obj.get("is_ditch")) if def_obj.get("is_ditch") is bool else false
	return is_bridge or is_ditch


## Natural-feature right-click/demolish target picker: unlike pick_entity this
## allows non-selectable completed neutral bridges/ditches. Returns the nearest
## visible demolishable entity to [param screen_position], or null.
static func pick_demolish_target(
	camera: Camera3D, screen_position: Vector2, world: Object, visible_check: Callable
) -> Variant:
	if camera == null or not is_instance_valid(camera) or not camera.is_inside_tree():
		return null
	if world == null or not is_instance_valid(world):
		return null
	var targets: Array = []
	if world.has_method("get_demolish_targets"):
		var raw: Variant = world.call("get_demolish_targets")
		if raw is Array:
			targets = raw as Array
	elif world.has_method("get_buildings"):
		var raw_buildings: Variant = world.call("get_buildings", 0)
		if raw_buildings is Array:
			targets = raw_buildings as Array
	var best: Variant = null
	var best_score: float = INF
	var best_camera_distance: float = INF
	var camera_origin: Vector3 = camera.global_position
	for entity: Variant in targets:
		if not is_demolishable_neutral_feature(entity):
			continue
		if visible_check.is_valid() and not bool(visible_check.call(entity)):
			continue
		var radius: float = _selection_radius(entity)
		var center: Vector3 = _pick_center_with_radius(entity, radius)
		if camera.is_position_behind(center):
			continue
		var screen: Vector2 = camera.unproject_position(center)
		var pixel_distance: float = screen.distance_to(screen_position)
		var pixel_radius: float = _project_radius_pixels_at_screen(camera, center, screen, radius)
		var threshold: float = maxf(PICK_MIN_PIXEL_RADIUS, pixel_radius + PICK_PADDING_PIXELS)
		if pixel_distance > threshold:
			continue
		var score: float = pixel_distance / threshold
		var camera_distance: float = camera_origin.distance_squared_to(center)
		if score < best_score - 0.0005 or (
			absf(score - best_score) <= 0.0005 and camera_distance < best_camera_distance
		):
			best = entity
			best_score = score
			best_camera_distance = camera_distance
	return best


## Own living units sharing [param entity]'s definition type on the visible screen.
static func same_type_on_screen(
	entity: Variant, own_units: Array, camera: Camera3D, viewport_rect: Rect2
) -> Array:
	var result: Array = []
	if not _is_valid_object(entity):
		return result
	var target_type: StringName = unit_type_id(entity)
	var target_name: String = ""
	if target_type == &"" and entity.has_method("get_display_name"):
		target_name = str(entity.call("get_display_name"))
	for unit: Variant in own_units:
		if not _is_valid_object(unit):
			continue
		if unit.has_method("is_alive") and not bool(unit.call("is_alive")):
			continue
		var same: bool = false
		if target_type != &"":
			same = unit_type_id(unit) == target_type
		elif not target_name.is_empty() and unit.has_method("get_display_name"):
			same = str(unit.call("get_display_name")) == target_name
		if not same:
			continue
		if camera == null or not is_instance_valid(camera) or not camera.is_inside_tree():
			continue
		var center: Vector3 = pick_point(unit)
		if camera.is_position_behind(center):
			continue
		if viewport_rect.has_point(camera.unproject_position(center)):
			result.append(unit)
	return result


static func unit_type_id(unit: Variant) -> StringName:
	if not _is_valid_object(unit) or not unit.has_method("get_definition"):
		return &""
	var definition: Variant = unit.call("get_definition")
	if definition == null:
		return &""
	var unit_id: Variant = definition.get("unit_id")
	if unit_id == null:
		return &""
	return StringName(str(unit_id))


## Own living units inside [param rect] in viewport pixels (box selection).
static func units_in_screen_rect(
	rect: Rect2, own_units: Array, camera: Camera3D, visible_check: Callable
) -> Array:
	var units: Array = []
	if camera == null or not is_instance_valid(camera) or not camera.is_inside_tree():
		return units
	for unit: Variant in own_units:
		if not _is_valid_object(unit):
			continue
		var base_pos: Vector3 = (
			(unit as Node3D).global_position if unit is Node3D
			else unit.global_position
		)
		if not camera.is_position_in_frustum(base_pos) \
				and not camera.is_position_in_frustum(base_pos + Vector3(0.0, PICK_MAX_HEIGHT_OFFSET, 0.0)):
			continue
		var radius: float = _selection_radius(unit)
		var center: Vector3 = _pick_center_with_radius(unit, radius)
		if not camera.is_position_in_frustum(center):
			continue
		if not rect.has_point(camera.unproject_position(center)):
			continue
		if unit.has_method("is_alive") and not bool(unit.call("is_alive")):
			continue
		if unit.has_method("is_selectable") and not bool(unit.call("is_selectable")):
			continue
		if visible_check.is_valid() and not bool(visible_check.call(unit)):
			continue
		units.append(unit)
	return units


## Own constructed/selectable buildings inside [param rect] in viewport pixels.
static func buildings_in_screen_rect(
	rect: Rect2, own_buildings: Array, camera: Camera3D, visible_check: Callable
) -> Array:
	var buildings: Array = []
	if camera == null or not is_instance_valid(camera) or not camera.is_inside_tree():
		return buildings
	for building: Variant in own_buildings:
		if not _is_valid_object(building):
			continue
		var base_pos: Vector3 = (
			(building as Node3D).global_position if building is Node3D
			else building.global_position
		)
		if not camera.is_position_in_frustum(base_pos) \
				and not camera.is_position_in_frustum(base_pos + Vector3(0.0, PICK_MAX_HEIGHT_OFFSET, 0.0)):
			continue
		var radius: float = _selection_radius(building)
		var center: Vector3 = _pick_center_with_radius(building, radius)
		if not camera.is_position_in_frustum(center):
			continue
		if not rect.has_point(camera.unproject_position(center)):
			continue
		if building.has_method("is_alive") and not bool(building.call("is_alive")):
			continue
		if building.has_method("is_selectable") and not bool(building.call("is_selectable")):
			continue
		if visible_check.is_valid() and not bool(visible_check.call(building)):
			continue
		buildings.append(building)
	return buildings


## Box-select category rule shared by local and network input: own units win
## when present; buildings are selected when the box holds no own unit, or in
## addition to units for an additive (Shift) box selection.
static func box_selection_candidates(units: Array, buildings: Array, additive: bool) -> Array:
	var result: Array = []
	if units.is_empty():
		result.append_array(buildings)
		return result
	result.append_array(units)
	if additive:
		for building: Variant in buildings:
			if not result.has(building):
				result.append(building)
	return result


## Ground point under [param screen_position]: {hit, position}. Prefers the
## picker raycast when available, then falls back to the y=0 plane, and snaps to
## the map's ground height when the map exposes get_ground_height.
static func pick_ground(
	picker: WorldPicker, map: Node3D, camera: Camera3D, screen_position: Vector2
) -> Dictionary:
	if picker != null and is_instance_valid(picker):
		var pick: WorldPicker.GroundPickResult = picker.pick_ground(screen_position)
		if pick != null and pick.has_hit:
			var hit_position: Vector3 = pick.world_position
			if map != null and is_instance_valid(map) and map.has_method("get_ground_height"):
				hit_position.y = float(map.call("get_ground_height", hit_position))
			return {"hit": true, "position": hit_position}
	if camera == null or not is_instance_valid(camera) or not camera.is_inside_tree():
		return {"hit": false}
	var origin: Vector3 = camera.project_ray_origin(screen_position)
	var direction: Vector3 = camera.project_ray_normal(screen_position)
	if direction.y >= -0.001:
		return {"hit": false}
	var distance: float = -origin.y / direction.y
	if distance <= 0.0:
		return {"hit": false}
	var point: Vector3 = origin + direction * distance
	if map != null and is_instance_valid(map) and map.has_method("get_ground_height"):
		point.y = float(map.call("get_ground_height", point))
	return {"hit": true, "position": point}


static func _is_valid_object(value: Variant) -> bool:
	if value == null:
		return false
	if typeof(value) == TYPE_OBJECT:
		return is_instance_valid(value)
	return false
