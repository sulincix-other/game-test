class_name MapPreviewModel
extends RefCounted
## Pure, deterministic normalization of raw map archetype preview
## dictionaries into draw-ready primitives for [MapPreview]. Every key is
## validated defensively; optional metadata keys are supported and unknown
## keys are ignored.

const DEFAULT_ACCENT: Color = Color(0.86, 0.74, 0.46, 1.0)
const DEFAULT_SURFACE: Color = Color(0.055, 0.08, 0.112, 1.0)
const MAX_CENTER: float = 1.6
const MIN_RADIUS: float = 0.04
const MAX_RADIUS: float = 2.6
## Water shapes at or below this radius are drawn as ponds on top of land;
## larger ones are drawn as water bodies behind land.
const POND_MAX_RADIUS: float = 0.42
const MAX_STARTS: int = 8
const DEFAULT_RECOMMENDED: String = "2-4 players"
const DEFAULT_START_SLOTS: int = 4
const START_RING_RADIUS: float = 0.64
const TEAM_COLORS: Array[Color] = [
	Color(0.29, 0.565, 0.902, 1.0),
	Color(0.82, 0.28, 0.24, 1.0),
	Color(0.45, 0.847, 0.722, 1.0),
	Color(0.95, 0.78, 0.36, 1.0),
	Color(0.74, 0.52, 0.90, 1.0),
	Color(0.94, 0.58, 0.30, 1.0),
	Color(0.56, 0.80, 0.42, 1.0),
	Color(0.88, 0.86, 0.80, 1.0),
]
const FOREST_KINDS: Array[StringName] = [&"forest", &"woods", &"trees", &"woodland", &"grove"]
const RIDGE_KINDS: Array[StringName] = [&"ridge", &"mountain", &"mountains", &"highlands", &"hill", &"hills", &"contour"]
const PATH_KINDS: Array[StringName] = [&"path", &"road", &"trade_route", &"trade"]
const RIVER_KINDS: Array[StringName] = [&"river", &"stream", &"creek"]
const LAKE_KINDS: Array[StringName] = [&"lake", &"pond", &"water"]
const START_KINDS: Array[StringName] = [&"start", &"spawn", &"player_start", &"players"]
const MARSH_KINDS: Array[StringName] = [&"marsh", &"swamp", &"bog"]
const RESOURCE_KINDS: Array[StringName] = [
	&"gold", &"gold_mine", &"goldmine", &"stone", &"stone_outcrop", &"stone_outcrops",
	&"relic", &"shrine", &"iron", &"silver",
]
const BIOME_ALIASES: Dictionary = {
	&"temperate": &"temperate", &"grassland": &"temperate", &"plains": &"temperate", &"meadow": &"temperate",
	&"woodland": &"woodland", &"forest": &"woodland", &"taiga": &"woodland",
	&"marsh": &"marsh", &"swamp": &"marsh", &"wetland": &"marsh",
	&"highlands": &"highlands", &"alpine": &"highlands", &"mountain": &"highlands", &"mountains": &"highlands",
	&"desert": &"desert", &"arid": &"desert", &"sand": &"desert", &"dunes": &"desert",
	&"tundra": &"tundra", &"snow": &"tundra", &"frozen": &"tundra", &"winter": &"tundra",
	&"coastal": &"coastal", &"island": &"coastal", &"shore": &"coastal",
	&"archipelago": &"archipelago", &"sea": &"archipelago", &"ocean": &"archipelago",
	&"savanna": &"savanna", &"steppe": &"savanna",
	&"riverlands": &"riverlands", &"riverland": &"riverlands", &"river_crossing": &"riverlands", &"river": &"riverlands",
	&"volcanic": &"volcanic", &"ash": &"volcanic", &"ashlands": &"volcanic",
}
const BIOME_LABELS: Dictionary = {
	&"temperate": "Temperate", &"woodland": "Woodland", &"marsh": "Marsh", &"highlands": "Highlands",
	&"desert": "Desert", &"tundra": "Tundra", &"coastal": "Coastal", &"archipelago": "Archipelago",
	&"savanna": "Savanna", &"riverlands": "Riverlands", &"volcanic": "Ashlands",
}
const BIOME_PALETTES: Dictionary = {
	&"temperate": {"land": Color(0.36, 0.47, 0.29), "water": Color(0.13, 0.30, 0.45), "accent": DEFAULT_ACCENT},
	&"woodland": {"land": Color(0.27, 0.43, 0.25), "water": Color(0.10, 0.27, 0.39), "accent": DEFAULT_ACCENT},
	&"marsh": {"land": Color(0.33, 0.43, 0.31), "water": Color(0.15, 0.33, 0.35), "accent": Color(0.56, 0.78, 0.66)},
	&"highlands": {"land": Color(0.45, 0.45, 0.37), "water": Color(0.12, 0.29, 0.43), "accent": Color(0.78, 0.82, 0.84)},
	&"desert": {"land": Color(0.68, 0.56, 0.34), "water": Color(0.16, 0.42, 0.52), "accent": Color(0.92, 0.74, 0.38)},
	&"tundra": {"land": Color(0.68, 0.73, 0.76), "water": Color(0.14, 0.32, 0.47), "accent": Color(0.74, 0.87, 0.95)},
	&"coastal": {"land": Color(0.38, 0.50, 0.31), "water": Color(0.09, 0.28, 0.45), "accent": DEFAULT_ACCENT},
	&"archipelago": {"land": Color(0.37, 0.50, 0.33), "water": Color(0.08, 0.26, 0.43), "accent": Color(0.58, 0.80, 0.90)},
	&"savanna": {"land": Color(0.58, 0.53, 0.31), "water": Color(0.14, 0.34, 0.44), "accent": Color(0.92, 0.78, 0.42)},
	&"riverlands": {"land": Color(0.35, 0.48, 0.31), "water": Color(0.12, 0.32, 0.47), "accent": DEFAULT_ACCENT},
	&"volcanic": {"land": Color(0.33, 0.30, 0.30), "water": Color(0.11, 0.22, 0.31), "accent": Color(0.88, 0.54, 0.34)},
}
const KIND_BIOMES: Dictionary = {
	&"mainland": &"temperate", &"ponds": &"marsh", &"island": &"coastal", &"sea": &"archipelago",
	&"oasis": &"desert", &"arabia": &"desert", &"woodland": &"woodland", &"marsh": &"marsh",
	&"highlands": &"highlands", &"river_crossing": &"riverlands", &"archipelago": &"archipelago",
	&"savanna": &"savanna", &"steppe": &"savanna", &"tundra": &"tundra", &"volcanic": &"volcanic",
}


static func recommended_players_text(raw: Variant) -> String:
	if raw is int or raw is float:
		var single: int = int(raw)
		if single >= 1:
			return "%d players" % single
		return DEFAULT_RECOMMENDED
	if raw is String or raw is StringName:
		var text: String = String(raw).strip_edges()
		if text.is_empty():
			return DEFAULT_RECOMMENDED
		var lowered: String = text.to_lower()
		if lowered.contains("player"):
			return text
		return "%s players" % text
	if raw is Array:
		var parts: PackedStringArray = PackedStringArray()
		var numbers: Array[int] = []
		for entry: Variant in (raw as Array):
			if entry is int or entry is float:
				numbers.append(int(entry))
			elif entry is String or entry is StringName:
				var piece: String = String(entry).strip_edges()
				if not piece.is_empty() and not parts.has(piece):
					parts.append(piece)
		if numbers.size() == 2 and parts.is_empty():
			return "%d-%d players" % [mini(numbers[0], numbers[1]), maxi(numbers[0], numbers[1])]
		for number: int in numbers:
			var piece_text: String = str(number)
			if not parts.has(piece_text):
				parts.append(piece_text)
		if parts.is_empty():
			return DEFAULT_RECOMMENDED
		return "%s players" % ", ".join(parts)
	if raw is Dictionary:
		var info: Dictionary = raw as Dictionary
		var low: Variant = info.get("min", null)
		var high: Variant = info.get("max", null)
		if (low is int or low is float) and (high is int or high is float):
			return "%d-%d players" % [mini(int(low), int(high)), maxi(int(low), int(high))]
	return DEFAULT_RECOMMENDED


## Pure, side-effect-free normalization of raw preview data into draw-ready
## primitives. See the class doc for the supported keys.
static func build_draw_model(preview: Dictionary) -> Dictionary:
	var land: Array[Dictionary] = _read_shapes(preview.get("land"))
	var water_all: Array[Dictionary] = _read_shapes(preview.get("water"))
	var water_back: Array[Dictionary] = []
	var ponds: Array[Dictionary] = []
	for shape: Dictionary in water_all:
		if float(shape["radius"]) <= POND_MAX_RADIUS:
			ponds.append(shape)
		else:
			water_back.append(shape)
	var river: PackedVector2Array = _read_river(preview.get("river"))
	var kind: StringName = _read_key(preview.get("kind"))
	var has_data: bool = not land.is_empty() or not water_all.is_empty() or river.size() >= 2
	if land.is_empty() and water_back.is_empty():
		land.append({"center": Vector2.ZERO, "radius": 0.92})
	var biome: StringName = _resolve_biome(_read_key(preview.get("biome")), kind)
	var biome_label: String = ""
	var raw_biome_label: Variant = preview.get("biome_label")
	if raw_biome_label is String or raw_biome_label is StringName:
		biome_label = String(raw_biome_label).strip_edges()
	if biome_label.is_empty():
		biome_label = _biome_label(biome)
	var palette: Dictionary = BIOME_PALETTES.get(biome, BIOME_PALETTES[&"temperate"]) as Dictionary
	var land_color: Color = _read_color(preview.get("land_color"), palette["land"] as Color)
	var water_color: Color = _read_color(preview.get("water_color"), palette["water"] as Color)
	var accent: Color = _read_color(preview.get("accent"), palette["accent"] as Color)
	var features: Array[Dictionary] = _read_features(preview.get("features"))
	var paths: Array[PackedVector2Array] = []
	var rivers: Array[PackedVector2Array] = []
	for feature: Dictionary in features:
		var fkind: StringName = feature["kind"] as StringName
		var points: PackedVector2Array = feature["points"] as PackedVector2Array
		if RIVER_KINDS.has(fkind):
			if points.size() >= 2:
				rivers.append(points)
		elif PATH_KINDS.has(fkind):
			if points.size() >= 2:
				paths.append(points)
		elif LAKE_KINDS.has(fkind):
			if bool(feature["has_center"]):
				ponds.append({
					"center": feature["center"] as Vector2,
					"radius": clampf(float(feature["radius"]), MIN_RADIUS, POND_MAX_RADIUS),
				})
	var extra_forests: Array[Dictionary] = _read_shapes(preview.get("forests"))
	var forests: Array[Dictionary] = _derive_forests(land, extra_forests, features, kind)
	var contours: Array[Dictionary] = _derive_contours(land, features, kind)
	var shoreline: Array[Dictionary] = []
	for shape: Dictionary in land:
		shoreline.append({
			"center": shape["center"] as Vector2,
			"radius": float(shape["radius"]) * 1.12,
		})
	var starts: Array[Dictionary] = _read_starts(preview, features)
	if starts.is_empty():
		starts = _default_starts(land)
	var markers: Array[Dictionary] = [{"kind": &"objective", "center": Vector2.ZERO, "slot": 0}]
	for index: int in range(starts.size()):
		markers.append({
			"kind": &"player",
			"center": starts[index]["center"] as Vector2,
			"slot": index,
		})
	return {
		"kind": kind,
		"biome": biome,
		"biome_label": biome_label,
		"land": land,
		"water": water_back,
		"ponds": ponds,
		"river": river,
		"rivers": rivers,
		"paths": paths,
		"accent": accent,
		"land_color": land_color,
		"water_color": water_color,
		"shoreline": shoreline,
		"forests": forests,
		"contours": contours,
		"features": features,
		"starts": starts,
		"markers": markers,
		"recommended_players": recommended_players_text(preview.get("recommended_players")),
		"has_data": has_data,
	}


static func _read_color(raw: Variant, fallback: Color) -> Color:
	if raw is Color:
		return raw as Color
	return fallback


static func _read_key(raw: Variant) -> StringName:
	if raw is StringName:
		return StringName(String(raw as StringName).strip_edges().to_lower())
	if raw is String:
		return StringName(String(raw).strip_edges().to_lower())
	return &""


static func _resolve_biome(raw_biome: StringName, kind: StringName) -> StringName:
	if not raw_biome.is_empty():
		if BIOME_ALIASES.has(raw_biome):
			return BIOME_ALIASES[raw_biome] as StringName
		return raw_biome
	var candidate: StringName = KIND_BIOMES.get(kind, &"temperate") as StringName
	if BIOME_ALIASES.has(candidate):
		return BIOME_ALIASES[candidate] as StringName
	return candidate if BIOME_PALETTES.has(candidate) else &"temperate"


static func _biome_label(biome: StringName) -> String:
	if BIOME_LABELS.has(biome):
		return BIOME_LABELS[biome] as String
	var parts: PackedStringArray = String(biome).split("_", false)
	var words: PackedStringArray = PackedStringArray()
	for part: String in parts:
		words.append(part.capitalize())
	return " ".join(words) if not words.is_empty() else "Temperate"


static func _read_shapes(raw: Variant) -> Array[Dictionary]:
	var shapes: Array[Dictionary] = []
	if not (raw is Array):
		return shapes
	for entry: Variant in (raw as Array):
		if not (entry is Dictionary):
			continue
		var data: Dictionary = entry as Dictionary
		var center_raw: Variant = data.get("center", null)
		var radius_raw: Variant = data.get("radius", null)
		if not (center_raw is Vector2):
			continue
		if not (radius_raw is float or radius_raw is int):
			continue
		var center: Vector2 = center_raw as Vector2
		shapes.append({
			"center": Vector2(clampf(center.x, -MAX_CENTER, MAX_CENTER), clampf(center.y, -MAX_CENTER, MAX_CENTER)),
			"radius": clampf(float(radius_raw), MIN_RADIUS, MAX_RADIUS),
		})
	return shapes


static func _read_river(raw: Variant) -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	if raw is PackedVector2Array:
		for point: Vector2 in (raw as PackedVector2Array):
			points.append(_clamp_point(point))
	elif raw is Array:
		for entry: Variant in (raw as Array):
			if entry is Vector2:
				points.append(_clamp_point(entry as Vector2))
	if points.size() < 2:
		return PackedVector2Array()
	return points


static func _read_features(raw: Variant) -> Array[Dictionary]:
	var features: Array[Dictionary] = []
	if not (raw is Array):
		return features
	for entry: Variant in (raw as Array):
		if entry is String or entry is StringName:
			features.append(_make_feature(_read_key(entry), Vector2.ZERO, false, 0.16, PackedVector2Array()))
			continue
		if not (entry is Dictionary):
			continue
		var data: Dictionary = entry as Dictionary
		var kind: StringName = &""
		for key: String in ["kind", "type", "feature", "name"]:
			if data.get(key) is String or data.get(key) is StringName:
				kind = _read_key(data.get(key))
				if not kind.is_empty():
					break
		if kind.is_empty():
			continue
		var has_center: bool = false
		var center: Vector2 = Vector2.ZERO
		for key: String in ["center", "position", "at"]:
			if data.get(key) is Vector2:
				center = _clamp_point(data.get(key) as Vector2)
				has_center = true
				break
		var radius: float = 0.16
		for key: String in ["radius", "size"]:
			var raw_radius: Variant = data.get(key, null)
			if raw_radius is float or raw_radius is int:
				radius = clampf(float(raw_radius), MIN_RADIUS, MAX_RADIUS)
				break
		var points: PackedVector2Array = PackedVector2Array()
		for key: String in ["points", "path", "line"]:
			points = _read_river(data.get(key, null))
			if points.size() >= 2:
				break
		features.append(_make_feature(kind, center, has_center, radius, points))
	return features


static func _make_feature(
	kind: StringName, center: Vector2, has_center: bool, radius: float, points: PackedVector2Array
) -> Dictionary:
	return {
		"kind": kind, "center": center, "has_center": has_center,
		"radius": radius, "points": points,
	}


static func _seed_for(kind: StringName, index: int, salt: int) -> int:
	var hashed: int = int(String(kind).hash())
	return absi(hashed ^ (index * 73856093) ^ (salt * 19349663)) + 1


static func _clamp_point(point: Vector2) -> Vector2:
	return Vector2(clampf(point.x, -MAX_CENTER, MAX_CENTER), clampf(point.y, -MAX_CENTER, MAX_CENTER))


static func _read_starts(preview: Dictionary, features: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for key: String in ["starts", "spawns", "player_starts"]:
		var raw: Variant = preview.get(key, null)
		if not (raw is Array):
			continue
		for entry: Variant in (raw as Array):
			var center: Variant = null
			if entry is Vector2:
				center = entry
			elif entry is Dictionary:
				var data: Dictionary = entry as Dictionary
				if data.get("center") is Vector2:
					center = data.get("center")
				elif data.get("position") is Vector2:
					center = data.get("position")
			if center is Vector2 and result.size() < MAX_STARTS:
				result.append({"center": _clamp_point(center as Vector2), "slot": result.size()})
		if not result.is_empty():
			return result
	for feature: Dictionary in features:
		if START_KINDS.has(feature["kind"] as StringName) and bool(feature["has_center"]) and result.size() < MAX_STARTS:
			result.append({"center": feature["center"] as Vector2, "slot": result.size()})
	return result


static func _default_starts(land: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var solid: Array[Dictionary] = []
	for shape: Dictionary in land:
		if float(shape["radius"]) >= 0.18:
			solid.append(shape)
	for slot: int in range(DEFAULT_START_SLOTS):
		var angle: float = -3.0 * PI * 0.25 + float(slot) * PI * 0.5
		var direction := Vector2(cos(angle), sin(angle))
		var candidate: Vector2 = direction * START_RING_RADIUS
		if not solid.is_empty():
			var best: Dictionary = solid[0]
			var best_distance: float = INF
			for shape: Dictionary in solid:
				var distance: float = candidate.distance_to(shape["center"] as Vector2)
				if distance < best_distance:
					best_distance = distance
					best = shape
			var center: Vector2 = best["center"] as Vector2
			var reach: float = float(best["radius"]) * 0.7
			if candidate.distance_to(center) > reach:
				var offset: Vector2 = candidate - center
				if offset.length_squared() < 0.0001:
					offset = direction
				candidate = center + offset.normalized() * float(best["radius"]) * 0.5
		result.append({"center": _clamp_point(candidate), "slot": slot})
	return result


static func _derive_forests(
	land: Array[Dictionary], extra_shapes: Array[Dictionary], features: Array[Dictionary], kind: StringName
) -> Array[Dictionary]:
	var forests: Array[Dictionary] = []
	for index: int in range(extra_shapes.size()):
		var shape: Dictionary = extra_shapes[index]
		forests.append({
			"center": shape["center"] as Vector2,
			"radius": clampf(float(shape["radius"]) * 0.6, 0.05, 0.24),
			"seed": _seed_for(kind, index, 71),
		})
	for index: int in range(features.size()):
		var feature: Dictionary = features[index]
		if not FOREST_KINDS.has(feature["kind"] as StringName):
			continue
		var points: PackedVector2Array = feature["points"] as PackedVector2Array
		var radius: float = clampf(float(feature["radius"]), 0.05, 0.24)
		if points.size() >= 2:
			for point_index: int in range(points.size()):
				forests.append({
					"center": points[point_index],
					"radius": clampf(radius * 0.75, 0.04, 0.22),
					"seed": _seed_for(kind, index * 31 + point_index, 97),
				})
		elif bool(feature["has_center"]):
			forests.append({
				"center": feature["center"] as Vector2,
				"radius": radius,
				"seed": _seed_for(kind, index, 97),
			})
		elif not land.is_empty():
			var host: Dictionary = land[0]
			var host_radius: float = float(host["radius"])
			var host_center: Vector2 = host["center"] as Vector2
			var rng_free := RandomNumberGenerator.new()
			rng_free.seed = _seed_for(kind, index, 131)
			for slot: int in range(2):
				var angle_free: float = rng_free.randf_range(0.0, TAU)
				var distance_free: float = host_radius * rng_free.randf_range(0.42, 0.7)
				forests.append({
					"center": _clamp_point(host_center + Vector2(cos(angle_free), sin(angle_free)) * distance_free),
					"radius": clampf(host_radius * 0.14, 0.04, 0.2),
					"seed": _seed_for(kind, index * 23 + slot, 149),
				})
	for land_index: int in range(land.size()):
		var shape: Dictionary = land[land_index]
		var radius: float = float(shape["radius"])
		var center: Vector2 = shape["center"] as Vector2
		var count: int = 2 if radius < 0.3 else 3
		var rng := RandomNumberGenerator.new()
		rng.seed = _seed_for(kind, land_index, 13)
		for cluster_index: int in range(count):
			var angle: float = rng.randf_range(0.0, TAU)
			var distance: float = radius * rng.randf_range(0.34, 0.72)
			var cluster_radius: float = clampf(radius * rng.randf_range(0.11, 0.17), 0.035, 0.2)
			forests.append({
				"center": _clamp_point(center + Vector2(cos(angle), sin(angle)) * distance),
				"radius": cluster_radius,
				"seed": _seed_for(kind, land_index * 17 + cluster_index, 29),
			})
	return forests


static func _derive_contours(
	land: Array[Dictionary], features: Array[Dictionary], kind: StringName
) -> Array[Dictionary]:
	var contours: Array[Dictionary] = []
	for land_index: int in range(land.size()):
		var shape: Dictionary = land[land_index]
		var radius: float = float(shape["radius"])
		var center: Vector2 = shape["center"] as Vector2
		var rng := RandomNumberGenerator.new()
		rng.seed = _seed_for(kind, land_index, 53)
		var count: int = 3 if radius >= 0.3 else 1
		for index: int in range(count):
			contours.append({
				"center": center,
				"radius": radius * rng.randf_range(0.38, 0.78),
				"start": rng.randf_range(0.0, TAU),
				"span": rng.randf_range(0.9, 2.1),
				"alpha": rng.randf_range(0.22, 0.36),
			})
	for index: int in range(features.size()):
		var feature: Dictionary = features[index]
		if not RIDGE_KINDS.has(feature["kind"] as StringName):
			continue
		if (feature["points"] as PackedVector2Array).size() >= 2:
			continue
		if not bool(feature["has_center"]):
			if land.is_empty():
				continue
			var host: Dictionary = land[0]
			var host_radius: float = float(host["radius"])
			var host_center: Vector2 = host["center"] as Vector2
			for ring_free: int in range(2):
				contours.append({
					"center": host_center,
					"radius": host_radius * (0.42 + 0.22 * float(ring_free)),
					"start": PI * 0.8 + float(index) * 0.6 + float(ring_free) * 0.5,
					"span": 2.2,
					"alpha": 0.34,
				})
			continue
		var center: Vector2 = feature["center"] as Vector2
		var radius: float = float(feature["radius"])
		for ring: int in range(2):
			contours.append({
				"center": center,
				"radius": clampf(radius * (0.55 + float(ring) * 0.35), MIN_RADIUS, MAX_RADIUS),
				"start": PI + float(index) * 0.7,
				"span": 2.4,
				"alpha": 0.32,
			})
	return contours
