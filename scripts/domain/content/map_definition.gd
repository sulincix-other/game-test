class_name MapDefinition
extends Resource
## Authored layout and navigation settings for the compact test-valley map.
##
## Explicit layout fields (lake, river, fords, ridges, passes, forest zones and
## opposing spawn) are read by pure domain math ([TerrainShape], [MapGenerator]).
## Empty/zero defaults keep legacy maps without water or forests valid.

@export var map_id: StringName = &""
@export var display_name: String = ""
@export var ground_size: Vector2 = Vector2(48.0, 44.0)
@export_range(2, 128, 1) var terrain_subdivisions: int = 16
@export var terrain_hill_height: float = 1.5
@export var terrain_seed: int = 317
## Logical spawn; its Y component is resolved against the generated terrain.
@export var spawn_position: Vector3 = Vector3(-8.0, 0.0, -6.0)
@export var playable_bounds: Rect2 = Rect2(-22.0, -19.0, 44.0, 38.0)
## Explicit multi-player spawns (xz; index 0 = player 1). Empty keeps legacy
## two-spawn behavior (`spawn_position` + `opposing_spawn`/mirror formula).
@export var spawn_points: PackedVector2Array = []
@export var map_size_id: StringName = &"duel"
## Map archetype id (see [MapArchetypeRegistry.ORDERED_IDS]).
@export var map_type_id: StringName = &"mainland"
@export_range(2, 8, 1) var player_capacity: int = 2
@export_range(0.1, 5.0, 0.05) var nav_agent_radius: float = 0.75
@export_range(0.5, 5.0, 0.1) var nav_agent_height: float = 2.0
@export_range(0.05, 2.0, 0.05) var nav_agent_max_climb: float = 0.5
@export_range(5.0, 60.0, 1.0) var nav_agent_max_slope: float = 30.0
@export_range(0.05, 1.0, 0.05) var nav_cell_size: float = 0.25
@export_range(0.05, 1.0, 0.05) var nav_cell_height: float = 0.25

# --- Water (lake + river + fords) -------------------------------------------
@export var water_center: Vector2 = Vector2.ZERO
@export_range(0.0, 30.0, 0.1) var water_radius: float = 0.0
@export var water_level: float = -0.35
@export_range(0.0, 5.0, 0.05) var water_depth: float = 0.65
@export var river_points: PackedVector2Array = []
@export var river_width: float = 3.0
@export var river_depth: float = 0.5
@export var ford_points: PackedVector2Array = []
@export var ford_radius: float = 1.8

# --- Archetype ponds & ocean islands ----------------------------------------
## Extra ponds (ponds / oasis archetypes); radii parallel to centers.
@export var extra_water_centers: PackedVector2Array = []
@export var extra_water_radii: PackedFloat32Array = []
## Ocean islands: when non-empty, land is the union of these discs and
## everything outside them is ocean flooded to `water_level`.
@export var land_centers: PackedVector2Array = []
@export var land_radii: PackedFloat32Array = []
## Island plateau height above `water_level` (0.35 -> top at y = 0.0).
@export_range(0.05, 3.0, 0.05) var land_elevation: float = 0.35

# --- Ridges and passes ------------------------------------------------------
@export var ridge_centers: PackedVector2Array = []
@export var ridge_radius: float = 3.2
@export var ridge_height: float = 1.9
@export var pass_points: PackedVector2Array = []

# --- Mountains & hills (natural terrain features) ---------------------------
## Impassable rocky mountain peaks. The three arrays are parallel: footprint
## centre (xz, metres), footprint radius (metres, outer skirt edge) and peak
## height (metres added on top of the blended ground). Empty = no mountains,
## so legacy maps keep identical heights. The impassable core is the inner
## `TerrainShape.MOUNTAIN_CORE_FRACTION` (0.78) of `mountain_radii`.
@export var mountain_centers: PackedVector2Array = []
@export var mountain_radii: PackedFloat32Array = []
@export var mountain_heights: PackedFloat32Array = []
## Walkable elevated hills / plateaus. Parallel arrays: centre (xz), footprint
## radius (metres) and peak rise (metres, gentle cosine dome). Empty = none.
@export var hill_centers: PackedVector2Array = []
@export var hill_radii: PackedFloat32Array = []
@export var hill_heights: PackedFloat32Array = []

# --- Spawns & forests -------------------------------------------------------
## Non-zero overrides the legacy mirrored opposing spawn formula (xz is used).
@export var opposing_spawn: Vector3 = Vector3.ZERO
@export var forest_centers: PackedVector2Array = []
@export var forest_radii: PackedFloat32Array = []
@export var forest_themes: PackedStringArray = []
## Forest type per zone: "dense" (impassable), "stealth" (walkable dense), "loose" (sparse).
@export var forest_types: PackedStringArray = []
## Tree density per zone (0.0 = empty to 1.0 = fully packed).
@export var forest_densities: PackedFloat32Array = []

## Strategic resource clusters: gold mine locations.
@export var gold_cluster_centers: PackedVector2Array = []
@export var gold_cluster_counts: PackedInt32Array = []
## Strategic resource clusters: stone mine locations.
@export var stone_cluster_centers: PackedVector2Array = []
@export var stone_cluster_counts: PackedInt32Array = []

## Ground biome id (`meadow`, `forest`, `desert`, `swamp`); presentation-only.
@export var biome: StringName = &"meadow"

const MIN_FOREST_RADIUS: float = 3.8
const MAX_FOREST_RADIUS: float = 8.0
const BIOME_IDS: Array[StringName] = [&"meadow", &"forest", &"desert", &"swamp"]
const MIN_MOUNTAIN_RADIUS: float = 2.5
const MAX_MOUNTAIN_RADIUS: float = 24.0
const MIN_MOUNTAIN_HEIGHT: float = 2.0
const MAX_MOUNTAIN_HEIGHT: float = 18.0
const MAX_MOUNTAINS: int = 12
const MIN_HILL_RADIUS: float = 2.5
const MAX_HILL_RADIUS: float = 30.0
const MIN_HILL_HEIGHT: float = 0.25
const MAX_HILL_HEIGHT: float = 5.0
const MAX_HILLS: int = 16
## Mirrors TerrainShape.MOUNTAIN_CORE_FRACTION (kept local to avoid a cyclic
## MapDefinition -> TerrainShape class dependency during validation).
const MOUNTAIN_CORE_FRACTION: float = 0.78
## Flat spawn clearing radius (mirrors TerrainShape.SPAWN_CLEARING_OUTER_RADIUS).
const SPAWN_CLEARING_PAD: float = 4.8


## Returns human-readable validation errors. Empty means the map is safe to build.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if String(map_id).is_empty():
		errors.append("map_id must not be empty.")
	if display_name.strip_edges().is_empty():
		errors.append("display_name must not be empty.")
	if ground_size.x <= 0.0 or ground_size.y <= 0.0:
		errors.append("ground_size must be positive on both axes.")
	if terrain_subdivisions < 2:
		errors.append("terrain_subdivisions must be at least 2.")
	if terrain_hill_height < 0.0:
		errors.append("terrain_hill_height must not be negative.")
	if playable_bounds.size.x <= 0.0 or playable_bounds.size.y <= 0.0:
		errors.append("playable_bounds must have a positive size.")
	var ground_rect := Rect2(-ground_size * 0.5, ground_size)
	if not ground_rect.encloses(playable_bounds):
		errors.append("playable_bounds must stay inside ground_size.")
	if not playable_bounds.has_point(Vector2(spawn_position.x, spawn_position.z)):
		errors.append("spawn_position must be inside playable_bounds.")
	if not MapSizePreset.is_valid_size_id(map_size_id):
		errors.append("map_size_id must be a known map size preset.")
	if player_capacity < 2 or player_capacity > 8:
		errors.append("player_capacity must be within 2..8.")
	_validate_spawn_points(errors)
	if nav_agent_radius <= 0.0 or nav_agent_height <= 0.0:
		errors.append("navigation agent dimensions must be positive.")
	if nav_cell_size <= 0.0 or nav_cell_height <= 0.0:
		errors.append("navigation cell dimensions must be positive.")
	_validate_water(ground_rect, errors)
	_validate_archetype_water(ground_rect, errors)
	_validate_ridges(ground_rect, errors)
	_validate_terrain_features(ground_rect, errors)
	_validate_layout_points(ground_rect, errors)
	_validate_forests(errors)
	_validate_resource_clusters(errors)
	if not BIOME_IDS.has(biome):
		errors.append("biome must be one of meadow, forest, desert, swamp.")
	return errors


func is_valid() -> bool:
	return validate().is_empty()


func has_water() -> bool:
	return water_radius > 0.0 or river_points.size() >= 2 or has_ponds() or has_ocean()


func has_river() -> bool:
	return river_points.size() >= 2


## True when extra ponds are configured (parallel centers/radii).
func has_ponds() -> bool:
	return extra_water_centers.size() > 0 and extra_water_centers.size() == extra_water_radii.size()


## True when terrain outside `land_centers` discs is ocean.
func has_ocean() -> bool:
	return land_centers.size() > 0 and land_centers.size() == land_radii.size()


## True when this is the default open-field valley archetype.
func is_mainland_type() -> bool:
	return map_type_id == &"" or map_type_id == &"mainland"


## True when at least one mountain is configured (parallel arrays non-empty).
func has_mountains() -> bool:
	return mountain_centers.size() > 0


## True when at least one hill / elevation is configured.
func has_hills() -> bool:
	return hill_centers.size() > 0


## True when any natural terrain feature (mountain or hill) is configured.
func has_terrain_features() -> bool:
	return has_mountains() or has_hills()


## Still water bodies for presentation/query consumers. Main lake = `lake`,
## extra ponds = `pond`, plus one `ocean` entry (with `islands` count) when the
## map has ocean.
func get_water_bodies() -> Array[Dictionary]:
	var bodies: Array[Dictionary] = []
	if water_radius > 0.0:
		bodies.append({"kind": &"lake", "center": water_center, "radius": water_radius})
	if has_ponds():
		for index: int in range(extra_water_centers.size()):
			bodies.append({
				"kind": &"pond",
				"center": extra_water_centers[index],
				"radius": extra_water_radii[index],
			})
	if has_ocean():
		var center: Vector2 = playable_bounds.position + playable_bounds.size * 0.5
		bodies.append({
			"kind": &"ocean",
			"center": center,
			"radius": 0.0,
			"islands": land_centers.size(),
		})
	return bodies


## Land discs (islands) of an ocean map: `{center, radius}` entries.
func get_land_bodies() -> Array[Dictionary]:
	var bodies: Array[Dictionary] = []
	if not has_ocean():
		return bodies
	for index: int in range(land_centers.size()):
		bodies.append({"center": land_centers[index], "radius": land_radii[index]})
	return bodies


## True when [param point] lies on or inside [param ground_rect]. The playable
## battlefield now equals the full terrain ground, so river endpoints, fords
## and layout points on the positive edges sit exactly on the ground boundary
## (Rect2.has_point excludes the far edges).
func _inside_ground(ground_rect: Rect2, point: Vector2) -> bool:
	return ground_rect.grow(0.01).has_point(point)


func _validate_archetype_water(ground_rect: Rect2, errors: PackedStringArray) -> void:
	if not MapArchetypeRegistry.get_ids().has(map_type_id):
		errors.append("map_type_id must be a known map archetype.")
	if extra_water_centers.size() != extra_water_radii.size():
		errors.append("extra_water_radii must match extra_water_centers length.")
	if extra_water_centers.size() > 12:
		errors.append("at most 12 extra ponds are supported.")
	for index: int in range(mini(extra_water_centers.size(), extra_water_radii.size())):
		var radius: float = extra_water_radii[index]
		if radius <= 0.0 or radius > 30.0:
			errors.append("extra_water_radii must be within 0..30.")
			break
		if not _inside_ground(ground_rect, extra_water_centers[index]):
			errors.append("extra_water_centers must stay inside ground_size.")
			break
	if land_centers.size() != land_radii.size():
		errors.append("land_radii must match land_centers length.")
	if land_centers.size() > 16:
		errors.append("at most 16 ocean islands are supported.")
	for index: int in range(mini(land_centers.size(), land_radii.size())):
		var radius: float = land_radii[index]
		if radius < 1.0 or radius > 120.0:
			errors.append("land_radii must be within 1..120.")
			break
		if not playable_bounds.has_point(land_centers[index]):
			errors.append("land_centers must stay inside playable_bounds.")
			break
	if not is_finite(land_elevation) or land_elevation <= 0.0:
		errors.append("land_elevation must be positive.")


func _validate_water(ground_rect: Rect2, errors: PackedStringArray) -> void:
	if water_radius < 0.0:
		errors.append("water_radius must not be negative.")
	if water_depth < 0.0:
		errors.append("water_depth must not be negative.")
	if water_radius > 0.0 and not _inside_ground(ground_rect, water_center):
		errors.append("water_center must be inside ground_size when water_radius is positive.")
	if river_points.size() == 1:
		errors.append("river_points needs at least 2 points when present.")
	for point: Vector2 in river_points:
		if not _inside_ground(ground_rect, point):
			errors.append("river_points must stay inside ground_size.")
			break
	if river_width <= 0.0:
		errors.append("river_width must be positive.")
	if river_depth < 0.0:
		errors.append("river_depth must not be negative.")
	if ford_radius <= 0.0:
		errors.append("ford_radius must be positive.")
	for point: Vector2 in ford_points:
		if not _inside_ground(ground_rect, point):
			errors.append("ford_points must stay inside ground_size.")
			break


func _validate_ridges(ground_rect: Rect2, errors: PackedStringArray) -> void:
	if ridge_radius <= 0.0:
		errors.append("ridge_radius must be positive.")
	if ridge_height < 0.0:
		errors.append("ridge_height must not be negative.")
	for point: Vector2 in ridge_centers:
		if not _inside_ground(ground_rect, point):
			errors.append("ridge_centers must stay inside ground_size.")
			break
	for point: Vector2 in pass_points:
		if not _inside_ground(ground_rect, point):
			errors.append("pass_points must stay inside ground_size.")
			break


func _validate_terrain_features(ground_rect: Rect2, errors: PackedStringArray) -> void:
	_validate_feature_arrays(
		"mountain", mountain_centers, mountain_radii, mountain_heights,
		MIN_MOUNTAIN_RADIUS, MAX_MOUNTAIN_RADIUS, MIN_MOUNTAIN_HEIGHT, MAX_MOUNTAIN_HEIGHT,
		MAX_MOUNTAINS, ground_rect, errors
	)
	_validate_feature_arrays(
		"hill", hill_centers, hill_radii, hill_heights,
		MIN_HILL_RADIUS, MAX_HILL_RADIUS, MIN_HILL_HEIGHT, MAX_HILL_HEIGHT,
		MAX_HILLS, ground_rect, errors
	)
	_validate_mountain_clearance(errors)


func _validate_feature_arrays(
	label: String,
	centers: PackedVector2Array,
	radii: PackedFloat32Array,
	heights: PackedFloat32Array,
	min_radius: float,
	max_radius: float,
	min_height: float,
	max_height: float,
	max_count: int,
	ground_rect: Rect2,
	errors: PackedStringArray
) -> void:
	if centers.is_empty() and radii.is_empty() and heights.is_empty():
		return
	if radii.size() != centers.size() or heights.size() != centers.size():
		errors.append("%s_radii and %s_heights must match %s_centers length." % [label, label, label])
		return
	if centers.size() > max_count:
		errors.append("at most %d %ss are supported." % [max_count, label])
	for index: int in range(centers.size()):
		var center: Vector2 = centers[index]
		var radius: float = radii[index]
		var height: float = heights[index]
		if not is_finite(center.x) or not is_finite(center.y):
			errors.append("%s_centers must be finite." % label)
			break
		if not _inside_ground(ground_rect, center):
			errors.append("%s_centers must stay inside ground_size." % label)
			break
		if not is_finite(radius) or radius < min_radius or radius > max_radius:
			errors.append("%s_radii must be within %.1f..%.1f." % [label, min_radius, max_radius])
			break
		if not is_finite(height) or height < min_height or height > max_height:
			errors.append("%s_heights must be within %.2f..%.2f." % [label, min_height, max_height])
			break


## Mountain cores must stay clear of flat spawn pads and water bodies so the
## height field, the impassable predicate and the water stays consistent.
func _validate_mountain_clearance(errors: PackedStringArray) -> void:
	if mountain_centers.is_empty() or mountain_radii.size() != mountain_centers.size():
		return
	for index: int in range(mountain_centers.size()):
		var center: Vector2 = mountain_centers[index]
		var core_radius: float = mountain_radii[index] * MOUNTAIN_CORE_FRACTION
		for slot: int in range(get_spawn_count()):
			if center.distance_to(get_spawn_xz(slot)) < core_radius + SPAWN_CLEARING_PAD:
				errors.append("mountain_centers[%d] core overlaps a spawn flat clearing." % index)
				return
		if _mountain_core_hits_water(center, core_radius):
			errors.append("mountain_centers[%d] core overlaps water, a ford or a river." % index)
			return


func _mountain_core_hits_water(center: Vector2, core_radius: float) -> bool:
	if water_radius > 0.0 and center.distance_to(water_center) < water_radius * 1.12 + core_radius + 0.5:
		return true
	for index: int in range(mini(extra_water_centers.size(), extra_water_radii.size())):
		if center.distance_to(extra_water_centers[index]) < extra_water_radii[index] * 1.12 + core_radius + 0.5:
			return true
	if land_centers.size() == land_radii.size() and land_centers.size() > 0:
		var island_inland: float = INF
		for index: int in range(land_centers.size()):
			island_inland = maxf(island_inland, land_radii[index] * 0.94 - center.distance_to(land_centers[index]))
		if island_inland < core_radius + 0.5:
			return true
	for ford: Vector2 in ford_points:
		if center.distance_to(ford) < ford_radius + core_radius + 0.5:
			return true
	if river_points.size() >= 2:
		for index: int in range(river_points.size() - 1):
			var a: Vector2 = river_points[index]
			var b: Vector2 = river_points[index + 1]
			var ab: Vector2 = b - a
			var length_sq: float = ab.length_squared()
			var t: float = 0.0 if length_sq <= 0.000001 else clampf((center - a).dot(ab) / length_sq, 0.0, 1.0)
			if center.distance_to(a + ab * t) < river_width * 0.5 + core_radius + 0.5:
				return true
	return false


func _validate_layout_points(_ground_rect: Rect2, errors: PackedStringArray) -> void:
	if opposing_spawn != Vector3.ZERO:
		if not playable_bounds.has_point(Vector2(opposing_spawn.x, opposing_spawn.z)):
			errors.append("opposing_spawn must be inside playable_bounds when set.")


func _validate_spawn_points(errors: PackedStringArray) -> void:
	if spawn_points.is_empty():
		return
	if spawn_points.size() < 2:
		errors.append("spawn_points needs at least 2 entries when present.")
	for index: int in range(spawn_points.size()):
		var point: Vector2 = spawn_points[index]
		if not is_finite(point.x) or not is_finite(point.y):
			errors.append("spawn_points must be finite.")
			break
		if not playable_bounds.has_point(point):
			errors.append("spawn_points must stay inside playable_bounds.")
			break
	for first: int in range(spawn_points.size()):
		for second: int in range(first + 1, spawn_points.size()):
			if spawn_points[first].distance_to(spawn_points[second]) < 8.0 - 0.0001:
				errors.append("spawn_points must be at least 8 m apart.")
				return


## Number of spawn slots: explicit spawn_points, else the legacy two spawns.
func get_spawn_count() -> int:
	if not spawn_points.is_empty():
		return spawn_points.size()
	return 2


## XZ spawn position for zero-based [param slot_index]. Clamps to available
## slots; legacy maps resolve index 0 to `spawn_position` and 1 to
## `opposing_spawn`/the mirror formula.
func get_spawn_xz(slot_index: int) -> Vector2:
	if not spawn_points.is_empty():
		return spawn_points[clampi(slot_index, 0, spawn_points.size() - 1)]
	if slot_index <= 0:
		return Vector2(spawn_position.x, spawn_position.z)
	if opposing_spawn != Vector3.ZERO:
		return Vector2(opposing_spawn.x, opposing_spawn.z)
	var center: Vector2 = playable_bounds.position + playable_bounds.size * 0.5
	var spawn: Vector2 = Vector2(spawn_position.x, spawn_position.z)
	var toward: Vector2 = center - spawn
	var direction: Vector2 = toward.normalized() if toward.length_squared() > 0.0001 else Vector2.RIGHT
	return center + direction * 5.0


func _validate_forests(errors: PackedStringArray) -> void:
	if not forest_radii.is_empty() and forest_radii.size() != forest_centers.size():
		errors.append("forest_radii must be empty or match forest_centers length.")
	if not forest_themes.is_empty() and forest_themes.size() != forest_centers.size():
		errors.append("forest_themes must be empty or match forest_centers length.")
	if not forest_types.is_empty() and forest_types.size() != forest_centers.size():
		errors.append("forest_types must be empty or match forest_centers length.")
	if not forest_densities.is_empty() and forest_densities.size() != forest_centers.size():
		errors.append("forest_densities must be empty or match forest_centers length.")
	for center: Vector2 in forest_centers:
		if not playable_bounds.has_point(center):
			errors.append("forest_centers must stay inside playable_bounds.")
			break
	for radius: float in forest_radii:
		if radius < MIN_FOREST_RADIUS or radius > MAX_FOREST_RADIUS:
			errors.append("forest radius must be within %.1f..%.1f." % [MIN_FOREST_RADIUS, MAX_FOREST_RADIUS])
			break
	for forest_type: String in forest_types:
		if not forest_type in ["dense", "stealth", "loose"]:
			errors.append("forest_types entries must be dense, stealth or loose.")
			break
	for density: float in forest_densities:
		if not is_finite(density) or density < 0.0 or density > 1.0:
			errors.append("forest_densities must be within 0.0..1.0.")
			break


## Validates optional strategic resource clusters (gold/stone) added by the
## JSON map loader: parallel centers/counts, positive counts, centers in bounds.
func _validate_resource_clusters(errors: PackedStringArray) -> void:
	if gold_cluster_centers.size() != gold_cluster_counts.size():
		errors.append("gold_cluster_centers must match gold_cluster_counts length.")
	if stone_cluster_centers.size() != stone_cluster_counts.size():
		errors.append("stone_cluster_centers must match stone_cluster_counts length.")
	for center: Vector2 in gold_cluster_centers:
		if not playable_bounds.has_point(center):
			errors.append("gold cluster centers must stay inside playable_bounds.")
			break
	for count: int in gold_cluster_counts:
		if count <= 0:
			errors.append("gold cluster counts must be positive.")
			break
	for center: Vector2 in stone_cluster_centers:
		if not playable_bounds.has_point(center):
			errors.append("stone cluster centers must stay inside playable_bounds.")
			break
	for count: int in stone_cluster_counts:
		if count <= 0:
			errors.append("stone cluster counts must be positive.")
			break
