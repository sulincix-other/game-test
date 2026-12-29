class_name MapArchetypeConfig
extends Resource
## Data-driven definition of a selectable map archetype.
##
## Every map type (metadata, preview dictionary and generation parameters) is
## authored as a `.tres` resource under `data/maps/archetypes/`. The generator,
## validator and UI dispatch on [member base_strategy] plus these parameters,
## so a new map entry needs no new script. See
## `docs/integration/map_archetypes_config.md`.

const VALID_STRATEGIES: Array[StringName] = [
	&"unknown", &"random",
	&"mainland", &"ponds", &"oasis", &"island", &"sea",
	&"highlands", &"riverlands", &"twin_lakes", &"badlands", &"marshlands",
	&"woodland", &"black_forest", &"pinewood",
]
const OCEAN_STRATEGIES: Array[StringName] = [&"island", &"sea"]
const LAND_STRATEGIES: Array[StringName] = [
	&"ponds", &"oasis", &"highlands", &"riverlands", &"twin_lakes", &"badlands", &"marshlands",
	&"woodland", &"black_forest", &"pinewood",
]
const VALID_BIOMES: Array[StringName] = [&"meadow", &"forest", &"desert", &"swamp"]
const RIVER_STRATEGIES: Array[StringName] = [&"corner", &"central_crossing", &"winding_creek"]
const POND_LAYOUTS: Array[StringName] = [&"scattered", &"ring"]
const RIDGE_LAYOUTS: Array[StringName] = [&"flanking", &"diagonal_chain"]
const MOUNTAIN_LAYOUTS: Array[StringName] = [&"mirrored", &"perimeter_ring"]
const PRESET_COUNT: int = 5

# --- Identity / selection UI ------------------------------------------------
@export var archetype_id: StringName = &""
@export var display_name: String = ""
@export var description: String = ""
@export var tags: PackedStringArray = PackedStringArray()
@export var recommended_players: String = "2–8"

# --- Preview dictionary (same shape as MapArchetype.get_preview) ------------
@export var preview_kind: StringName = &""
@export var preview_land_centers: PackedVector2Array = PackedVector2Array()
@export var preview_land_radii: PackedFloat32Array = PackedFloat32Array()
@export var preview_water_centers: PackedVector2Array = PackedVector2Array()
@export var preview_water_radii: PackedFloat32Array = PackedFloat32Array()
@export var preview_river: PackedVector2Array = PackedVector2Array()
@export var preview_accent: Color = Color(0.45, 0.72, 0.55, 1.0)
@export var preview_land_color: Color = Color(0.45, 0.66, 0.38, 1.0)
@export var preview_water_color: Color = Color(0.27, 0.52, 0.72, 1.0)
@export var preview_biome: StringName = &"meadow"
@export var preview_biome_label: String = "Meadow"
@export var preview_features: PackedStringArray = PackedStringArray()
@export var preview_mountain_centers: PackedVector2Array = PackedVector2Array()
@export var preview_mountain_radii: PackedFloat32Array = PackedFloat32Array()
@export var preview_mountain_heights: PackedFloat32Array = PackedFloat32Array()
@export var preview_hill_centers: PackedVector2Array = PackedVector2Array()
@export var preview_hill_radii: PackedFloat32Array = PackedFloat32Array()
@export var preview_hill_heights: PackedFloat32Array = PackedFloat32Array()

# --- Generation strategy / parameters ---------------------------------------
@export var base_strategy: StringName = &"ponds"
## Forced ground biome; empty keeps the seed-driven biome.
@export var biome_id: StringName = &""
## Pond count per preset in [constant MapSizePreset.PRESET_ORDER] order
## (duel, four, six, eight, huge).
@export var pond_counts: PackedInt32Array = PackedInt32Array([2, 3, 3, 4, 4])
@export var pond_radius_min: float = 5.6
@export var pond_radius_max: float = 7.6
@export var opposite_ponds: bool = false
## Corner river / creek feature (mainland-style fords included).
@export var river_enabled: bool = true
@export var river_required: bool = false
@export var river_skip_duel: bool = true
## River geography: `corner` cuts a corner arc (ponds/creeks); `central_crossing`
## runs edge-to-edge through the central battlefield with mid-map fords.
@export var river_strategy: StringName = &"corner"
## Number of fords placed on curved/crossing rivers (2..4).
@export_range(2, 4, 1) var river_fords: int = 2
## Ponds layout: scattered random pools or a symmetric ring around the centre.
@export var pond_layout: StringName = &"scattered"
## Ridges layout: random flanking pairs or a diagonal ridge chain with passes.
@export var ridge_layout: StringName = &"flanking"
## Mountain layout: mirrored flank pairs or a perimeter mesa ring.
@export var mountain_layout: StringName = &"mirrored"
@export var river_width_min: float = 4.0
@export var river_width_max: float = 4.8
@export var river_leg_fraction_min: float = 0.32
@export var river_leg_fraction_max: float = 0.46
@export var river_min_span_fraction: float = 0.34
@export var river_attempts: int = 72
@export_range(1, 2, 1) var ridge_pairs: int = 1
@export_range(0, 2, 1) var mountain_pair_bonus: int = 0
@export_range(0, 4, 1) var hill_pair_bonus: int = 0
@export var mountain_radius_scale: float = 1.0
@export var hill_radius_scale: float = 1.0
@export var forest_radius_scale: float = 1.0
@export var forest_density_multiplier: float = 1.0
@export var water_biased_forests: bool = false
## -1 keeps the biome/legacy extra clump budget; >= 0 caps the array length.
@export var extra_clump_cap: int = -1
## Multiplier on the fish shoal budget (resource richness).
@export var resource_multiplier: float = 1.0


## True when this config describes an ocean map strategy.
func is_ocean() -> bool:
	return OCEAN_STRATEGIES.has(base_strategy)


## True when this config uses the land-with-ponds builder family.
func is_land_family() -> bool:
	return LAND_STRATEGIES.has(base_strategy)


## Expected pond count for [param size_id] from [member pond_counts].
func pond_count_for(size_id: StringName) -> int:
	if pond_counts.is_empty():
		return 0
	var index: int = MapSizePreset.PRESET_ORDER.find(MapSizePreset.normalize(size_id))
	if index < 0:
		index = 0
	return int(pond_counts[clampi(index, 0, pond_counts.size() - 1)])


## Builds the registry preview dictionary with the existing contract keys.
func build_preview() -> Dictionary:
	var land: Array = []
	for index: int in range(mini(preview_land_centers.size(), preview_land_radii.size())):
		land.append({"center": preview_land_centers[index], "radius": preview_land_radii[index]})
	var water: Array = []
	for index: int in range(mini(preview_water_centers.size(), preview_water_radii.size())):
		water.append({"center": preview_water_centers[index], "radius": preview_water_radii[index]})
	var features: Array = []
	for feature: String in preview_features:
		features.append(feature)
	var preview: Dictionary = {
		"kind": preview_kind if not String(preview_kind).is_empty() else archetype_id,
		"land": land,
		"water": water,
		"river": preview_river,
		"accent": preview_accent,
		"biome": preview_biome,
		"biome_label": preview_biome_label,
		"land_color": preview_land_color,
		"water_color": preview_water_color,
		"features": features,
		"recommended_players": recommended_players,
	}
	if not preview_mountain_centers.is_empty():
		preview["mountain_centers"] = preview_mountain_centers
		preview["mountain_radii"] = preview_mountain_radii
		preview["mountain_heights"] = preview_mountain_heights
	if not preview_hill_centers.is_empty():
		preview["hill_centers"] = preview_hill_centers
		preview["hill_radii"] = preview_hill_radii
		preview["hill_heights"] = preview_hill_heights
	return preview


## Validation errors for this config (empty = valid). Registry checks unique
## ids and file mapping separately.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if String(archetype_id).strip_edges().is_empty():
		errors.append("archetype_id must not be empty.")
	if display_name.strip_edges().is_empty():
		errors.append("display_name must not be empty.")
	if description.strip_edges().is_empty():
		errors.append("description must not be empty.")
	if tags.is_empty():
		errors.append("tags must not be empty.")
	for tag: String in tags:
		if tag.strip_edges().is_empty():
			errors.append("tags must not contain empty entries.")
			break
	if recommended_players.strip_edges().is_empty():
		errors.append("recommended_players must not be empty.")
	if not VALID_STRATEGIES.has(base_strategy):
		errors.append("base_strategy '%s' is not one of %s." % [String(base_strategy), str(VALID_STRATEGIES)])
	if not biome_id.is_empty() and not VALID_BIOMES.has(biome_id):
		errors.append("biome_id '%s' is not a valid biome." % String(biome_id))
	if preview_kind != archetype_id:
		errors.append("preview_kind must equal archetype_id.")
	if not VALID_BIOMES.has(preview_biome):
		errors.append("preview_biome '%s' is not a valid biome." % String(preview_biome))
	if preview_biome_label.strip_edges().is_empty():
		errors.append("preview_biome_label must not be empty.")
	for color_name: String in ["preview_accent", "preview_land_color", "preview_water_color"]:
		var color: Color = get(color_name) as Color
		if not _color_valid(color):
			errors.append("%s must be a finite opaque color." % color_name)
	if preview_land_color == preview_water_color:
		errors.append("preview_land_color and preview_water_color must differ.")
	_validate_preview_shapes(errors)
	_validate_preview_features(errors)
	_validate_generation_params(errors)
	return errors


func _color_valid(color: Color) -> bool:
	return (
		is_finite(color.r) and is_finite(color.g) and is_finite(color.b) and is_finite(color.a)
		and color.r >= 0.0 and color.r <= 1.0 and color.g >= 0.0 and color.g <= 1.0
		and color.b >= 0.0 and color.b <= 1.0 and color.a >= 0.99
	)


func _validate_preview_shapes(errors: PackedStringArray) -> void:
	for pair: Array in [
		["preview_land_centers", "preview_land_radii"],
		["preview_water_centers", "preview_water_radii"],
	]:
		var centers: PackedVector2Array = get(pair[0] as String) as PackedVector2Array
		var radii: PackedFloat32Array = get(pair[1] as String) as PackedFloat32Array
		if centers.size() != radii.size():
			errors.append("%s must match %s length." % [pair[1], pair[0]])
		for index: int in range(mini(centers.size(), radii.size())):
			var center: Vector2 = centers[index]
			var radius: float = radii[index]
			if absf(center.x) > 1.0 + 0.001 or absf(center.y) > 1.0 + 0.001:
				errors.append("%s[%d] must be normalized within [-1, 1]." % [pair[0], index])
			if not is_finite(radius) or radius <= 0.0 or radius > 1.2:
				errors.append("%s[%d] must be within 0..1.2." % [pair[1], index])
	var river: PackedVector2Array = preview_river
	if river.size() == 1:
		errors.append("preview_river needs at least 2 points when present.")
	for point: Vector2 in river:
		if absf(point.x) > 1.0 + 0.001 or absf(point.y) > 1.0 + 0.001:
			errors.append("preview_river points must be normalized within [-1, 1].")
			break
	_validate_preview_terrain(errors, "preview_mountain")
	_validate_preview_terrain(errors, "preview_hill")


func _validate_preview_terrain(errors: PackedStringArray, prefix: String) -> void:
	var centers: PackedVector2Array = get(prefix + "_centers") as PackedVector2Array
	var radii: PackedFloat32Array = get(prefix + "_radii") as PackedFloat32Array
	var heights: PackedFloat32Array = get(prefix + "_heights") as PackedFloat32Array
	if centers.is_empty() and radii.is_empty() and heights.is_empty():
		return
	if radii.size() != centers.size() or heights.size() != centers.size():
		errors.append("%s arrays must be parallel." % prefix)
	for point: Vector2 in centers:
		if absf(point.x) > 1.0 + 0.001 or absf(point.y) > 1.0 + 0.001:
			errors.append("%s_centers must be normalized within [-1, 1]." % prefix)
			break
	for radius: float in radii:
		if not is_finite(radius) or radius <= 0.0 or radius > 1.2:
			errors.append("%s_radii must be within 0..1.2." % prefix)
			break
	for height: float in heights:
		if not is_finite(height) or height <= 0.0 or height > 30.0:
			errors.append("%s_heights must be within 0..30." % prefix)
			break


func _validate_preview_features(errors: PackedStringArray) -> void:
	if preview_features.is_empty():
		errors.append("preview_features must not be empty.")
	var seen: Dictionary = {}
	for feature: String in preview_features:
		var text: String = feature.strip_edges()
		if text.is_empty():
			errors.append("preview_features must not contain empty entries.")
		elif seen.has(text):
			errors.append("preview_features lists '%s' more than once." % text)
		seen[text] = true


func _validate_generation_params(errors: PackedStringArray) -> void:
	if base_strategy == &"unknown" or base_strategy == &"random":
		if archetype_id != base_strategy:
			errors.append("base_strategy %s is reserved for the %s generator mode." % [String(base_strategy), String(base_strategy)])
		return
	if base_strategy == &"mainland":
		if archetype_id != &"mainland":
			errors.append("base_strategy mainland is reserved for the default mainland archetype.")
		return
	if base_strategy == &"island" or base_strategy == &"sea":
		if preview_land_centers.is_empty():
			errors.append("%s strategy needs preview land shapes." % String(base_strategy))
		return
	if not LAND_STRATEGIES.has(base_strategy):
		return
	if pond_counts.size() != PRESET_COUNT:
		errors.append("pond_counts must have %d entries (duel..huge)." % PRESET_COUNT)
	for count: int in pond_counts:
		if count < 2 or count > 8:
			errors.append("pond_counts entries must be within 2..8.")
			break
	if not is_finite(pond_radius_min) or not is_finite(pond_radius_max):
		errors.append("pond radius range must be finite.")
	else:
		if pond_radius_min < 4.0 or pond_radius_max > 14.0 or pond_radius_min >= pond_radius_max:
			errors.append("pond radius range must be within 4..14 and min < max.")
	if not is_finite(river_width_min) or not is_finite(river_width_max):
		errors.append("river width range must be finite.")
	elif river_width_min < 2.0 or river_width_max > 10.0 or river_width_min > river_width_max:
		errors.append("river width range must be within 2..10 and min <= max.")
	if river_leg_fraction_min < 0.2 or river_leg_fraction_max > 0.6 or river_leg_fraction_min > river_leg_fraction_max:
		errors.append("river leg fractions must be within 0.2..0.6 and min <= max.")
	if river_min_span_fraction < 0.2 or river_min_span_fraction > 0.6:
		errors.append("river_min_span_fraction must be within 0.2..0.6.")
	if river_attempts < 16 or river_attempts > 512:
		errors.append("river_attempts must be within 16..512.")
	if river_required and not river_enabled:
		errors.append("river_required needs river_enabled.")
	if not RIVER_STRATEGIES.has(river_strategy):
		errors.append("river_strategy '%s' is not one of %s." % [String(river_strategy), str(RIVER_STRATEGIES)])
	if river_fords < 2 or river_fords > 4:
		errors.append("river_fords must be within 2..4.")
	if not POND_LAYOUTS.has(pond_layout):
		errors.append("pond_layout '%s' is not one of %s." % [String(pond_layout), str(POND_LAYOUTS)])
	if not RIDGE_LAYOUTS.has(ridge_layout):
		errors.append("ridge_layout '%s' is not one of %s." % [String(ridge_layout), str(RIDGE_LAYOUTS)])
	if not MOUNTAIN_LAYOUTS.has(mountain_layout):
		errors.append("mountain_layout '%s' is not one of %s." % [String(mountain_layout), str(MOUNTAIN_LAYOUTS)])
	if ridge_pairs < 1 or ridge_pairs > 2:
		errors.append("ridge_pairs must be 1 or 2.")
	if mountain_pair_bonus < 0 or mountain_pair_bonus > 2:
		errors.append("mountain_pair_bonus must be within 0..2.")
	if hill_pair_bonus < 0 or hill_pair_bonus > 4:
		errors.append("hill_pair_bonus must be within 0..4.")
	for scale_name: String in ["mountain_radius_scale", "hill_radius_scale", "forest_radius_scale"]:
		var scale: float = float(get(scale_name))
		if not is_finite(scale) or scale < 0.5 or scale > 1.2:
			errors.append("%s must be within 0.5..1.2." % scale_name)
	if not is_finite(forest_density_multiplier) or forest_density_multiplier < 0.5 or forest_density_multiplier > 1.5:
		errors.append("forest_density_multiplier must be within 0.5..1.5.")
	if extra_clump_cap < -1 or extra_clump_cap > 8:
		errors.append("extra_clump_cap must be -1 or within 0..8.")
	if not is_finite(resource_multiplier) or resource_multiplier < 0.5 or resource_multiplier > 2.5:
		errors.append("resource_multiplier must be within 0.5..2.5.")
