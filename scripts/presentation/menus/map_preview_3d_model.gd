class_name MapPreview3DModel
extends RefCounted
## Pure, deterministic spec builder for the 3D bird's-eye map diorama.
##
## Consumes the same preview dictionaries as [MapPreview] (validated through
## [MapPreviewModel.build_draw_model]) or a draw model produced by
## [method MapPreviewModel.preview_from_definition], and emits a flat "diorama
## spec" in diorama world units (y up, +Z = front/south):
##   land / water / ponds / rivers / paths / mountains / hills / patches /
##   trees / starts / sites + palette + framing metadata.
## The spec is render-agnostic and deterministic, so [MapPreview3D] only has
## to turn primitives into meshes and tests can validate layout, spacing and
## determinism without a GPU.

## Diorama units per normalized preview unit (preview extent ~1.0 -> 10 units).
const WORLD_SCALE: float = 10.0
const HALF_EXTENT: float = 10.0
const BOARD_HALF_EXTENT: float = 11.4
const WATER_LEVEL: float = -0.30
const LAND_THICKNESS: float = 0.86
const DEFAULT_SITE_COUNT: int = 3
const DEFAULT_SITE_RADIUS: float = 0.20
const SITE_RADIUS_MIN: float = 1.5
const SITE_RADIUS_MAX: float = 2.6
const MAX_TREES: int = 72
const MAX_SITES: int = 6
## Preview anchors are computed in a synthetic 100x100 "metre" space (so the
## 28 m absolute spacing floor does not distort the normalized layout, while
## the 0.40 x short-edge fraction and anchor ring fractions still apply),
## then converted back to normalized preview units.
const ANCHOR_BOUNDS: Rect2 = Rect2(-50.0, -50.0, 100.0, 100.0)
const ANCHOR_SPACE_SCALE: float = 50.0
const CACHE_LIMIT: int = 32
const TREE_HEIGHT: Vector2 = Vector2(0.98, 1.5)
const TREE_RADIUS: Vector2 = Vector2(0.28, 0.42)
const MOUNTAIN_HEIGHT_FACTOR: float = 0.24
const HILL_HEIGHT_FACTOR: float = 0.28
const TREE_KINDS: Array[StringName] = [&"forest"]
## Generator-mode preview kinds: rendered through the same deterministic
## diorama pipeline as concrete archetypes (kind only seeds preview variation).
const MODE_PREVIEW_KINDS: Array[StringName] = [&"unknown", &"random"]
## Forest archetypes render denser tree clusters than open maps.
const FOREST_TREE_DENSITY: Dictionary = {
	&"woodland": 1.3, &"black_forest": 1.55, &"pinewood": 1.45,
}

static var _cache: Dictionary = {}


## Builds the deterministic diorama spec directly from a raw preview dictionary.
static func build_diorama(preview: Dictionary, site_count: int = DEFAULT_SITE_COUNT) -> Dictionary:
	var key: String = _cache_key(preview, site_count)
	if _cache.has(key):
		return (_cache[key] as Dictionary).duplicate(true)
	var spec: Dictionary = build_from_draw_model(
		MapPreviewModel.build_draw_model(preview), site_count
	)
	_store_cache(key, spec)
	return spec.duplicate(true)


## Builds the diorama spec from an already validated draw model.
static func build_from_draw_model(model: Dictionary, site_count: int = DEFAULT_SITE_COUNT) -> Dictionary:
	var land: Array[Dictionary] = []
	for entry: Dictionary in (model.get("land", []) as Array):
		land.append({
			"center": _scale_point(entry["center"] as Vector2),
			"radius": maxf(float(entry["radius"]) * WORLD_SCALE, 0.45),
		})
	if land.is_empty():
		land.append({"center": Vector2.ZERO, "radius": 9.2})
	var water: Array[Dictionary] = []
	for entry: Dictionary in (model.get("water", []) as Array):
		water.append({
			"center": _scale_point(entry["center"] as Vector2),
			"radius": maxf(float(entry["radius"]) * WORLD_SCALE, 0.6),
		})
	var ponds: Array[Dictionary] = []
	for entry: Dictionary in (model.get("ponds", []) as Array):
		ponds.append({
			"center": _scale_point(entry["center"] as Vector2),
			"radius": maxf(float(entry["radius"]) * WORLD_SCALE, 0.4),
		})
	var rivers: Array[PackedVector2Array] = []
	var main_river: PackedVector2Array = model.get("river", PackedVector2Array()) as PackedVector2Array
	if main_river.size() >= 2:
		rivers.append(_scale_polyline(main_river))
	for raw_river: Variant in (model.get("rivers", []) as Array):
		var extra: PackedVector2Array = raw_river as PackedVector2Array
		if extra.size() >= 2:
			rivers.append(_scale_polyline(extra))
	var paths: Array[PackedVector2Array] = []
	for raw_path: Variant in (model.get("paths", []) as Array):
		var path: PackedVector2Array = raw_path as PackedVector2Array
		if path.size() >= 2:
			paths.append(_scale_polyline(path))
	var mountains: Array[Dictionary] = []
	for entry: Dictionary in (model.get("mountains", []) as Array):
		var radius: float = clampf(float(entry["radius"]) * WORLD_SCALE * 1.15, 0.7, 3.4)
		mountains.append({
			"center": _scale_point(entry["center"] as Vector2),
			"radius": radius,
			"height": clampf(float(entry.get("height", 7.0)) * MOUNTAIN_HEIGHT_FACTOR, 0.8, 3.2),
			"has_snow": bool(entry.get("has_snow", false)),
		})
	var hills: Array[Dictionary] = []
	for entry: Dictionary in (model.get("hills", []) as Array):
		hills.append({
			"center": _scale_point(entry["center"] as Vector2),
			"radius": clampf(float(entry["radius"]) * WORLD_SCALE * 1.05, 0.5, 3.2),
			"height": clampf(float(entry.get("height", 1.5)) * HILL_HEIGHT_FACTOR, 0.22, 1.05),
		})
	var starts: Array[Dictionary] = []
	var team_colors: Array[Color] = MapPreviewModel.TEAM_COLORS
	for entry: Dictionary in (model.get("starts", []) as Array):
		var slot: int = int(entry.get("slot", starts.size()))
		starts.append({
			"position": _scale_point(entry["center"] as Vector2),
			"slot": slot,
			"color": team_colors[posmod(slot, team_colors.size())],
		})
	var sites: Array[Dictionary] = _build_sites(model, starts, site_count, land)
	var site_radius: float = clampf(
		float(model.get("site_radius", DEFAULT_SITE_RADIUS)) * WORLD_SCALE,
		SITE_RADIUS_MIN, SITE_RADIUS_MAX
	)
	for site: Dictionary in sites:
		site["ring_radius"] = site_radius
		site["landmark_scale"] = clampf(site_radius * 0.34, 0.48, 0.72)
	var trees: Array[Dictionary] = _build_trees(model, land, starts, sites)
	var patches: Array[Dictionary] = _build_patches(land, model)
	var primary_land_radius: float = float((land[0] as Dictionary)["radius"])
	var kind: StringName = model.get("kind", &"") as StringName
	return {
		"kind": kind,
		"is_generator_mode": MODE_PREVIEW_KINDS.has(kind),
		"mystery": bool(model.get("mystery", false)),
		"mystery_style": model.get("mystery_style", &"") as StringName,
		"is_forest_map": FOREST_TREE_DENSITY.has(kind),
		"forest_density_scale": float(FOREST_TREE_DENSITY.get(kind, 1.0)),
		"biome": model.get("biome", &"temperate") as StringName,
		"biome_label": model.get("biome_label", "Temperate") as String,
		"land_color": model.get("land_color", Color(0.36, 0.47, 0.29)) as Color,
		"water_color": model.get("water_color", Color(0.13, 0.30, 0.45)) as Color,
		"accent": model.get("accent", MapPreviewModel.DEFAULT_ACCENT) as Color,
		"has_data": bool(model.get("has_data", false)),
		"has_ocean": primary_land_radius < 8.0,
		"land": land,
		"water": water,
		"ponds": ponds,
		"rivers": rivers,
		"paths": paths,
		"mountains": mountains,
		"hills": hills,
		"patches": patches,
		"trees": trees,
		"starts": starts,
		"sites": sites,
		"site_radius": site_radius,
		"half_extent": HALF_EXTENT,
		"board_half_extent": BOARD_HALF_EXTENT,
		"water_level": WATER_LEVEL,
	}


static func _build_sites(
	model: Dictionary, starts: Array[Dictionary], site_count: int, land: Array[Dictionary]
) -> Array[Dictionary]:
	var sites: Array[Dictionary] = []
	var raw_sites: Variant = model.get("sites", [])
	var normalized_sites: Array[Vector2] = []
	if raw_sites is Array:
		for entry: Variant in raw_sites as Array:
			if entry is Vector2:
				normalized_sites.append(entry as Vector2)
			elif entry is Dictionary and (entry as Dictionary).get("center") is Vector2:
				normalized_sites.append((entry as Dictionary)["center"] as Vector2)
	if normalized_sites.is_empty():
		var primary_radius: float = 1.0
		for shape: Dictionary in land:
			primary_radius = maxf(primary_radius, float(shape["radius"]) / WORLD_SCALE)
		var anchor_scale: float = clampf(primary_radius, 0.2, 1.0)
		var anchor_space: Rect2 = Rect2(
			ANCHOR_BOUNDS.position * anchor_scale, ANCHOR_BOUNDS.size * anchor_scale
		)
		var spawns: Array[Vector3] = []
		for start: Dictionary in starts:
			var point: Vector2 = (start["position"] as Vector2) / WORLD_SCALE
			spawns.append(Vector3(
				point.x * ANCHOR_SPACE_SCALE * anchor_scale, 0.0,
				point.y * ANCHOR_SPACE_SCALE * anchor_scale
			))
		var count: int = clampi(site_count, 1, MAX_SITES)
		for anchor: Vector2 in TerritoryPlacement.compute_anchors(count, spawns, anchor_space):
			normalized_sites.append(anchor / (ANCHOR_SPACE_SCALE * anchor_scale))
	var occupied_land: Dictionary = {}
	for raw_point: Vector2 in normalized_sites:
		var point: Vector2 = _scale_point(raw_point)
		var host_index: int = _host_land_index(point, land)
		if host_index < 0:
			point = _pick_land_site(point, land, occupied_land, host_index)
		else:
			occupied_land[host_index] = true
		if not _is_on_land(point, land, 1.02):
			point = _nearest_land_point(point, land)
		sites.append({"position": point})
		if sites.size() >= MAX_SITES:
			break
	return sites


static func _host_land_index(point: Vector2, land: Array[Dictionary]) -> int:
	var best_index: int = -1
	var best_distance: float = INF
	for index: int in range(land.size()):
		var shape: Dictionary = land[index]
		var center: Vector2 = shape["center"] as Vector2
		var radius: float = float(shape["radius"])
		if point.distance_to(center) <= radius * 0.9:
			var distance: float = point.distance_to(center)
			if distance < best_distance:
				best_distance = distance
				best_index = index
	return best_index


static func _pick_land_site(
	point: Vector2, land: Array[Dictionary], occupied_land: Dictionary, _host_index: int
) -> Vector2:
	var order: Array[Dictionary] = []
	for index: int in range(land.size()):
		var shape: Dictionary = land[index]
		var distance: float = point.distance_to(shape["center"] as Vector2)
		order.append({"index": index, "distance": distance})
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if absf(float(a["distance"]) - float(b["distance"])) < 0.0001:
			return int(a["index"]) < int(b["index"])
		return float(a["distance"]) < float(b["distance"])
	)
	var chosen: Dictionary = order[0]
	for candidate: Dictionary in order:
		if not occupied_land.has(int(candidate["index"])):
			chosen = candidate
			break
	var chosen_index: int = int(chosen["index"])
	occupied_land[chosen_index] = true
	var shape: Dictionary = land[chosen_index]
	var center: Vector2 = shape["center"] as Vector2
	var radius: float = float(shape["radius"])
	var direction: Vector2 = point - center
	if direction.length_squared() < 0.0001:
		direction = Vector2(cos(float(chosen_index) * 2.1), sin(float(chosen_index) * 2.1))
	return center + direction.normalized() * minf(point.distance_to(center), radius * 0.68)


static func _build_trees(
	model: Dictionary, land: Array[Dictionary], starts: Array[Dictionary], sites: Array[Dictionary]
) -> Array[Dictionary]:
	var trees: Array[Dictionary] = []
	var clusters: Array[Dictionary] = []
	var forest_entries: Array = model.get("forests", []) as Array
	for cluster_index: int in range(forest_entries.size()):
		var cluster: Dictionary = forest_entries[cluster_index] as Dictionary
		clusters.append({
			"center": _scale_point(cluster["center"] as Vector2),
			"radius": clampf(float(cluster["radius"]) * WORLD_SCALE, 0.45, 2.6),
			"seed": int(cluster.get("seed", 1)) + cluster_index * 17 + 5,
		})
	# Sparse schematic previews (only a few forest blobs) get extra deterministic
	# edge-biased wood clusters so the 3D diorama reads as a forested landscape.
	var kind: StringName = model.get("kind", &"") as StringName
	var density_scale: float = float(FOREST_TREE_DENSITY.get(kind, 1.0))
	if clusters.size() < int(round(8.0 * density_scale)):
		for land_index: int in range(land.size()):
			var shape: Dictionary = land[land_index]
			var shape_radius: float = float(shape["radius"])
			if shape_radius < 5.0:
				continue
			var shape_center: Vector2 = shape["center"] as Vector2
			for extra_index: int in range(4):
				var rng_extra := RandomNumberGenerator.new()
				rng_extra.seed = absi(int(String(kind).hash()) + land_index * 613 + extra_index * 97) + 11
				var angle: float = TAU * (float(extra_index) + 0.35) / 4.0 + rng_extra.randf_range(-0.35, 0.35)
				var offset: float = shape_radius * rng_extra.randf_range(0.58, 0.8)
				clusters.append({
					"center": shape_center + Vector2(cos(angle), sin(angle)) * offset,
					"radius": rng_extra.randf_range(0.85, 1.25),
					"seed": rng_extra.randi_range(1, 99991),
				})
	for cluster_index: int in range(clusters.size()):
		if trees.size() >= MAX_TREES:
			break
		var cluster: Dictionary = clusters[cluster_index]
		var center: Vector2 = cluster["center"] as Vector2
		var radius: float = float(cluster["radius"])
		var rng := RandomNumberGenerator.new()
		rng.seed = int(cluster.get("seed", 1))
		var count: int = clampi(int(round(float(2 + int(round(radius * 2.6))) * density_scale)), 2, 10)
		for _tree_index: int in range(count):
			if trees.size() >= MAX_TREES:
				break
			var angle: float = rng.randf_range(0.0, TAU)
			var distance: float = sqrt(rng.randf()) * radius
			var point: Vector2 = center + Vector2(cos(angle), sin(angle)) * distance
			if not _is_on_land(point, land, 0.93):
				continue
			if _too_close_to_markers(point, starts, sites, 1.05):
				continue
			if _in_water(point, model, land):
				continue
			var duplicate: bool = false
			for existing: Dictionary in trees:
				if point.distance_squared_to(existing["position"] as Vector2) < 0.2:
					duplicate = true
					break
			if duplicate:
				continue
			var roll: float = rng.randf()
			var tone: int = 0
			if roll > 0.88:
				tone = 2
			elif roll > 0.58:
				tone = 1
			trees.append({
				"position": point,
				"height": rng.randf_range(TREE_HEIGHT.x, TREE_HEIGHT.y) * clampf(radius * 0.5 + 0.62, 0.75, 1.15),
				"radius": rng.randf_range(TREE_RADIUS.x, TREE_RADIUS.y),
				"tone": tone,
			})
	return trees


static func _in_water(point: Vector2, model: Dictionary, land: Array[Dictionary]) -> bool:
	for entry: Dictionary in (model.get("ponds", []) as Array):
		var pond_center: Vector2 = _scale_point(entry["center"] as Vector2)
		if point.distance_to(pond_center) < float(entry["radius"]) * WORLD_SCALE + 0.4:
			return true
	for entry: Dictionary in (model.get("water", []) as Array):
		var water_center: Vector2 = _scale_point(entry["center"] as Vector2)
		var water_radius: float = float(entry["radius"]) * WORLD_SCALE
		if water_radius < 6.0 and point.distance_to(water_center) < water_radius + 0.4:
			return true
	for raw_river: Variant in (model.get("rivers", []) as Array):
		var river: PackedVector2Array = _scale_polyline(raw_river as PackedVector2Array)
		for index: int in range(river.size() - 1):
			var closest: Vector2 = Geometry2D.get_closest_point_to_segment(point, river[index], river[index + 1])
			if point.distance_to(closest) < 0.62:
				return true
	var main_river: PackedVector2Array = model.get("river", PackedVector2Array()) as PackedVector2Array
	if main_river.size() >= 2:
		var scaled_river: PackedVector2Array = _scale_polyline(main_river)
		for index: int in range(scaled_river.size() - 1):
			var closest: Vector2 = Geometry2D.get_closest_point_to_segment(point, scaled_river[index], scaled_river[index + 1])
			if point.distance_to(closest) < 0.62:
				return true
	return false


static func _too_close_to_markers(
	point: Vector2, starts: Array[Dictionary], sites: Array[Dictionary], min_distance: float
) -> bool:
	for start: Dictionary in starts:
		if point.distance_to(start["position"] as Vector2) < min_distance + 0.35:
			return true
	for site: Dictionary in sites:
		if point.distance_to(site["position"] as Vector2) < min_distance + 0.5:
			return true
	return false


static func _build_patches(land: Array[Dictionary], model: Dictionary) -> Array[Dictionary]:
	var patches: Array[Dictionary] = []
	var kind: StringName = model.get("kind", &"") as StringName
	for index: int in range(land.size()):
		var shape: Dictionary = land[index]
		var radius: float = float(shape["radius"])
		if radius < 2.5:
			continue
		var center: Vector2 = shape["center"] as Vector2
		var rng := RandomNumberGenerator.new()
		rng.seed = absi(int(String(kind).hash()) + index * 977 + 31) + 1
		var count: int = 3 if radius >= 6.0 else 1
		for patch_index: int in range(count):
			var angle: float = rng.randf_range(0.0, TAU)
			var offset: float = radius * rng.randf_range(0.2, 0.58)
			var patch_radius: float = radius * rng.randf_range(0.22, 0.38)
			var shade: float = rng.randf_range(-0.09, 0.11)
			var position: Vector2 = center + Vector2(cos(angle), sin(angle)) * offset
			if not _is_on_land(position, land, 0.9):
				continue
			patches.append({
				"center": position,
				"radius": clampf(patch_radius, 0.6, radius * 0.42),
				"shade": shade,
			})
	return patches


static func _is_on_land(point: Vector2, land: Array[Dictionary], margin: float) -> bool:
	for shape: Dictionary in land:
		var center: Vector2 = shape["center"] as Vector2
		if point.distance_to(center) <= float(shape["radius"]) * margin:
			return true
	return false


static func _nearest_land_point(point: Vector2, land: Array[Dictionary]) -> Vector2:
	var best: Vector2 = Vector2.ZERO
	var best_distance: float = INF
	for shape: Dictionary in land:
		var center: Vector2 = shape["center"] as Vector2
		var radius: float = float(shape["radius"])
		var distance: float = point.distance_to(center)
		if distance < best_distance:
			best_distance = distance
			var direction: Vector2 = point - center
			if direction.length_squared() < 0.0001:
				direction = Vector2.RIGHT
			var reach: float = radius * 0.72
			best = center + direction.normalized() * minf(distance, reach)
	return best


static func _scale_point(point: Vector2) -> Vector2:
	return point * WORLD_SCALE


static func _scale_polyline(points: PackedVector2Array) -> PackedVector2Array:
	var scaled := PackedVector2Array()
	for point: Vector2 in points:
		scaled.append(point * WORLD_SCALE)
	return scaled


static func _cache_key(preview: Dictionary, site_count: int) -> String:
	return "%s|%d|%d" % [String(preview.get("kind", "")), preview.hash(), site_count]


static func _store_cache(key: String, spec: Dictionary) -> void:
	if _cache.size() >= CACHE_LIMIT and not _cache.has(key):
		_cache.clear()
	_cache[key] = spec.duplicate(true)


## Number of cached diorama specs (diagnostics/tests).
static func cache_size() -> int:
	return _cache.size()


static func clear_cache() -> void:
	_cache.clear()
