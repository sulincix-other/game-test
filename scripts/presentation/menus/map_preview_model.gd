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
const MOUNTAIN_KINDS: Array[StringName] = [&"mountain", &"mountains", &"peak", &"peaks"]
const HILL_KINDS: Array[StringName] = [&"hill", &"hills"]
const SNOW_CAP_MIN_HEIGHT: float = 6.0
const MOUNTAIN_CORE_FRACTION: float = 0.78
const DEFAULT_MOUNTAIN_HEIGHT: float = 7.0
const DEFAULT_HILL_HEIGHT: float = 1.5
const PREVIEW_EXTENT: float = 0.92
const MOUNTAIN_SKIRT_COLOR: Color = Color(0.435, 0.416, 0.373, 0.84)
const MOUNTAIN_CORE_COLOR: Color = Color(0.337, 0.361, 0.4, 0.97)
const MOUNTAIN_RIM_COLOR: Color = Color(0.2, 0.216, 0.239, 0.95)
const MOUNTAIN_LIGHT_FACE_COLOR: Color = Color(0.56, 0.6, 0.65, 0.55)
const MOUNTAIN_DARK_FACE_COLOR: Color = Color(0.2, 0.22, 0.26, 0.5)
const MOUNTAIN_SNOW_COLOR: Color = Color(0.933, 0.949, 0.957, 0.96)
const HILL_FILL_COLOR: Color = Color(0.81, 0.878, 0.627, 0.3)
const HILL_HIGHLIGHT_COLOR: Color = Color(0.93, 0.96, 0.8, 0.24)
const HILL_RIM_COLOR: Color = Color(0.902, 0.925, 0.776, 0.5)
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
	&"unknown": &"temperate", &"random": &"temperate",
	&"woodland": &"woodland", &"black_forest": &"woodland", &"pinewood": &"woodland",
	&"mainland": &"temperate", &"ponds": &"marsh", &"island": &"coastal", &"sea": &"archipelago",
	&"oasis": &"desert", &"highlands": &"highlands", &"riverlands": &"riverlands",
	&"twin_lakes": &"temperate", &"badlands": &"desert", &"marshlands": &"marsh",
	&"arabia": &"desert", &"marsh": &"marsh",
	&"river_crossing": &"riverlands", &"archipelago": &"archipelago",
	&"savanna": &"savanna", &"steppe": &"savanna", &"tundra": &"tundra", &"volcanic": &"volcanic",
}
## Extra schematic forest clusters per land shape for the forest archetypes so
## the 2D/3D previews read as dense woodland compared with open maps.
const FOREST_KIND_DENSITY: Dictionary = {
	&"woodland": 1.4, &"black_forest": 1.8, &"pinewood": 1.6,
}
## Randomized generator modes use a dedicated mystery preview ("?") instead of
## mimicking a concrete map silhouette.
const MYSTERY_KINDS: Array[StringName] = [&"unknown", &"random"]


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
	var is_mystery: bool = MYSTERY_KINDS.has(kind)
	var has_data: bool = not land.is_empty() or not water_all.is_empty() or river.size() >= 2 or is_mystery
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
	var mountains: Array[Dictionary] = _read_terrain_entries(
		preview, "mountain", "mountains", DEFAULT_MOUNTAIN_HEIGHT, true
	)
	var hills: Array[Dictionary] = _read_terrain_entries(
		preview, "hill", "hills", DEFAULT_HILL_HEIGHT, false
	)
	for feature: Dictionary in features:
		if not bool(feature["has_center"]):
			continue
		var fkind_terrain: StringName = feature["kind"] as StringName
		var feature_height: float = float(feature.get("height", 0.0))
		if MOUNTAIN_KINDS.has(fkind_terrain):
			mountains.append(_make_terrain_entry(
				feature["center"] as Vector2, float(feature["radius"]),
				feature_height if feature_height > 0.0 else DEFAULT_MOUNTAIN_HEIGHT, true
			))
		elif HILL_KINDS.has(fkind_terrain):
			hills.append(_make_terrain_entry(
				feature["center"] as Vector2, float(feature["radius"]),
				feature_height if feature_height > 0.0 else DEFAULT_HILL_HEIGHT, false
			))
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
	var sites: Array[Vector2] = _read_sites(preview)
	var raw_site_radius: Variant = preview.get("site_radius", 0.20)
	var site_radius: float = 0.20
	if raw_site_radius is float or raw_site_radius is int:
		site_radius = clampf(float(raw_site_radius), 0.06, 0.45)
	var markers: Array[Dictionary] = [{"kind": &"objective", "center": Vector2.ZERO, "slot": 0}]
	for index: int in range(starts.size()):
		markers.append({
			"kind": &"player",
			"center": starts[index]["center"] as Vector2,
			"slot": index,
		})
	return {
		"kind": kind,
		"mystery": is_mystery,
		"mystery_style": kind if is_mystery else &"",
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
		"mountains": mountains,
		"hills": hills,
		"contours": contours,
		"features": features,
		"starts": starts,
		"sites": sites,
		"site_radius": site_radius,
		"markers": markers,
		"recommended_players": recommended_players_text(preview.get("recommended_players")),
		"has_data": has_data,
	}


## Optional explicit capture-site markers from preview metadata (`sites` as
## normalized Vector2 or `{center: Vector2}` entries); clamped and bounded.
static func _read_sites(preview: Dictionary) -> Array[Vector2]:
	var sites: Array[Vector2] = []
	var raw: Variant = preview.get("sites", null)
	if not (raw is Array):
		return sites
	for entry: Variant in raw as Array:
		if entry is Vector2:
			sites.append(_clamp_point(entry as Vector2))
		elif entry is Dictionary and (entry as Dictionary).get("center") is Vector2:
			sites.append(_clamp_point((entry as Dictionary)["center"] as Vector2))
		if sites.size() >= 8:
			break
	return sites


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


## Reads mountain/hill preview data from parallel `*_centers`/`*_radii`/
## `*_heights` arrays (Array or packed arrays) and from an optional list of
## `{center, radius, height}` dictionaries. Heights fall back to the kind
## default when omitted; entries validate and clamp defensively.
static func _read_terrain_entries(
	preview: Dictionary, prefix: String, list_key: String, default_height: float, is_mountain: bool
) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var centers: Array = _variant_to_array(preview.get(prefix + "_centers", null))
	var radii: Array = _variant_to_array(preview.get(prefix + "_radii", null))
	var heights: Array = _variant_to_array(preview.get(prefix + "_heights", null))
	var count: int = mini(centers.size(), radii.size())
	for index: int in range(count):
		var center_raw: Variant = centers[index]
		var radius_raw: Variant = radii[index]
		if not (center_raw is Vector2):
			continue
		if not (radius_raw is float or radius_raw is int):
			continue
		var height: float = default_height
		if index < heights.size() and (heights[index] is float or heights[index] is int):
			height = float(heights[index])
		entries.append(_make_terrain_entry(center_raw as Vector2, float(radius_raw), height, is_mountain))
	var list_raw: Variant = preview.get(list_key, null)
	if list_raw is Array:
		for entry: Variant in (list_raw as Array):
			if not (entry is Dictionary):
				continue
			var data: Dictionary = entry as Dictionary
			var center_value: Variant = data.get("center", data.get("position", null))
			var radius_value: Variant = data.get("radius", data.get("size", null))
			if not (center_value is Vector2):
				continue
			if not (radius_value is float or radius_value is int):
				continue
			var height_value: Variant = data.get("height", default_height)
			var height: float = float(height_value) if height_value is float or height_value is int else default_height
			entries.append(_make_terrain_entry(center_value as Vector2, float(radius_value), height, is_mountain))
	return entries


static func _make_terrain_entry(
	center: Vector2, radius: float, height: float, is_mountain: bool
) -> Dictionary:
	var clamped_center: Vector2 = _clamp_point(center)
	var clamped_radius: float = clampf(radius, MIN_RADIUS, MAX_RADIUS)
	var clamped_height: float = clampf(height, 0.0, 30.0)
	if is_mountain:
		return {
			"center": clamped_center,
			"radius": clamped_radius,
			"core_radius": clamped_radius * MOUNTAIN_CORE_FRACTION,
			"height": clamped_height,
			"has_snow": clamped_height >= SNOW_CAP_MIN_HEIGHT,
		}
	return {
		"center": clamped_center,
		"radius": clamped_radius,
		"height": clamped_height,
	}


static func _variant_to_array(raw: Variant) -> Array:
	var result: Array = []
	if raw is Array:
		return raw as Array
	if raw is PackedVector2Array:
		for point: Vector2 in (raw as PackedVector2Array):
			result.append(point)
	elif raw is PackedFloat32Array:
		for value: float in (raw as PackedFloat32Array):
			result.append(value)
	elif raw is PackedFloat64Array:
		for value: float in (raw as PackedFloat64Array):
			result.append(value)
	elif raw is PackedInt32Array:
		for value: int in (raw as PackedInt32Array):
			result.append(float(value))
	return result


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
		var height: float = 0.0
		var raw_height: Variant = data.get("height", null)
		if raw_height is float or raw_height is int:
			height = clampf(float(raw_height), 0.0, 30.0)
		features.append(_make_feature(kind, center, has_center, radius, points, height))
	return features


static func _make_feature(
	kind: StringName, center: Vector2, has_center: bool, radius: float,
	points: PackedVector2Array, height: float = 0.0
) -> Dictionary:
	return {
		"kind": kind, "center": center, "has_center": has_center,
		"radius": radius, "points": points, "height": height,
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
			"radius": clampf(float(shape["radius"]), 0.04, 0.26),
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
	var density_scale: float = float(FOREST_KIND_DENSITY.get(kind, 1.0))
	for land_index: int in range(land.size()):
		var shape: Dictionary = land[land_index]
		var radius: float = float(shape["radius"])
		var center: Vector2 = shape["center"] as Vector2
		var count: int = 2 if radius < 0.3 else 3
		if density_scale > 1.0:
			count = maxi(count, int(round(float(count) * density_scale)))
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


## Builds a normalized preview dictionary from a [MapDefinition] so the
## procedural preview can render a concrete map layout (ocean islands, lake,
## ponds, river, starts and mountain/hill fields) without the archetype
## registry. Legacy definitions with empty feature arrays keep the plain look.
static func preview_from_definition(definition: MapDefinition, site_count: int = 3) -> Dictionary:
	if definition == null:
		return {}
	var bounds: Rect2 = _preview_bounds(definition)
	var preview: Dictionary = {
		"kind": definition.map_type_id,
		"biome": definition.biome,
	}
	if definition.has_ocean():
		var islands: Array[Dictionary] = []
		for index: int in range(mini(definition.land_centers.size(), definition.land_radii.size())):
			islands.append({
				"center": _preview_point(definition.land_centers[index], bounds),
				"radius": _preview_radius(definition.land_radii[index], bounds),
			})
		preview["water"] = [{"center": Vector2.ZERO, "radius": 1.35}]
		preview["land"] = islands
	else:
		preview["land"] = [{"center": Vector2.ZERO, "radius": PREVIEW_EXTENT}]
	var water: Array[Dictionary] = []
	if definition.water_radius > 0.0:
		water.append({
			"center": _preview_point(definition.water_center, bounds),
			"radius": _preview_radius(definition.water_radius, bounds),
		})
	for index: int in range(mini(definition.extra_water_centers.size(), definition.extra_water_radii.size())):
		water.append({
			"center": _preview_point(definition.extra_water_centers[index], bounds),
			"radius": _preview_radius(definition.extra_water_radii[index], bounds),
		})
	if not water.is_empty() and not preview.has("water"):
		preview["water"] = water
	if definition.has_river():
		var river := PackedVector2Array()
		for point: Vector2 in definition.river_points:
			river.append(_preview_point(point, bounds))
		preview["river"] = river
	var starts: Array[Vector2] = []
	if definition.spawn_points.size() >= 2:
		for point: Vector2 in definition.spawn_points:
			starts.append(_preview_point(point, bounds))
	else:
		starts.append(_preview_point(Vector2(definition.spawn_position.x, definition.spawn_position.z), bounds))
		if definition.opposing_spawn != Vector3.ZERO:
			starts.append(_preview_point(Vector2(definition.opposing_spawn.x, definition.opposing_spawn.z), bounds))
	if not starts.is_empty():
		preview["starts"] = starts
	var forest_shapes: Array[Dictionary] = []
	for index: int in range(definition.forest_centers.size()):
		if index >= definition.forest_radii.size():
			break
		forest_shapes.append({
			"center": _preview_point(definition.forest_centers[index], bounds),
			"radius": _preview_radius(definition.forest_radii[index], bounds),
		})
	if not forest_shapes.is_empty():
		preview["forests"] = forest_shapes
	var site_spawns: Array[Vector3] = []
	for raw_spawn: Variant in (preview.get("starts", []) as Array):
		if raw_spawn is Vector2:
			site_spawns.append(Vector3((raw_spawn as Vector2).x, 0.0, (raw_spawn as Vector2).y))
	var site_points: Array[Vector2] = []
	for anchor: Vector2 in TerritoryPlacement.compute_anchors(maxi(site_count, 1), site_spawns, bounds):
		site_points.append(_preview_point(anchor, bounds))
	if not site_points.is_empty():
		preview["sites"] = site_points
		preview["site_radius"] = _preview_radius(4.5, bounds)
	var mountain_count: int = TerrainShape.mountain_count(definition)
	if mountain_count > 0:
		var centers := PackedVector2Array()
		var radii := PackedFloat32Array()
		var heights := PackedFloat32Array()
		for index: int in range(mountain_count):
			centers.append(_preview_point(definition.mountain_centers[index], bounds))
			radii.append(_preview_radius(definition.mountain_radii[index], bounds))
			heights.append(definition.mountain_heights[index])
		preview["mountain_centers"] = centers
		preview["mountain_radii"] = radii
		preview["mountain_heights"] = heights
	var hill_count: int = TerrainShape.hill_count(definition)
	if hill_count > 0:
		var hill_centers := PackedVector2Array()
		var hill_radii := PackedFloat32Array()
		var hill_heights := PackedFloat32Array()
		for index: int in range(hill_count):
			hill_centers.append(_preview_point(definition.hill_centers[index], bounds))
			hill_radii.append(_preview_radius(definition.hill_radii[index], bounds))
			hill_heights.append(definition.hill_heights[index])
		preview["hill_centers"] = hill_centers
		preview["hill_radii"] = hill_radii
		preview["hill_heights"] = hill_heights
	return preview


static func _preview_bounds(definition: MapDefinition) -> Rect2:
	var bounds: Rect2 = definition.playable_bounds
	if bounds.size.x > 0.0 and bounds.size.y > 0.0:
		return bounds
	var ground: Vector2 = definition.ground_size
	if ground.x > 0.0 and ground.y > 0.0:
		return Rect2(-ground * 0.5, ground)
	return Rect2(-22.0, -19.0, 44.0, 38.0)


static func _preview_point(world_xz: Vector2, bounds: Rect2) -> Vector2:
	var half: Vector2 = bounds.size * 0.5
	var center: Vector2 = bounds.position + half
	return _clamp_point(Vector2(
		(world_xz.x - center.x) / maxf(half.x, 0.001) * PREVIEW_EXTENT,
		(world_xz.y - center.y) / maxf(half.y, 0.001) * PREVIEW_EXTENT
	))


static func _preview_radius(world_radius: float, bounds: Rect2) -> float:
	var half: Vector2 = bounds.size * 0.5
	var mean_half: float = maxf((half.x + half.y) * 0.5, 0.001)
	return clampf(world_radius / mean_half * PREVIEW_EXTENT, MIN_RADIUS, MAX_RADIUS)
