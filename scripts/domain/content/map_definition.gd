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
## Map archetype id (`mainland`, `ponds`, `island`, `sea`, `oasis`).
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

# --- Spawns & forests -------------------------------------------------------
## Non-zero overrides the legacy mirrored opposing spawn formula (xz is used).
@export var opposing_spawn: Vector3 = Vector3.ZERO
@export var forest_centers: PackedVector2Array = []
@export var forest_radii: PackedFloat32Array = []
@export var forest_themes: PackedStringArray = []

## Ground biome id (`meadow`, `forest`, `desert`, `swamp`); presentation-only.
@export var biome: StringName = &"meadow"

const MIN_FOREST_RADIUS: float = 3.8
const MAX_FOREST_RADIUS: float = 8.0
const BIOME_IDS: Array[StringName] = [&"meadow", &"forest", &"desert", &"swamp"]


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
	_validate_layout_points(ground_rect, errors)
	_validate_forests(errors)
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
		if not ground_rect.has_point(extra_water_centers[index]):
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
	if water_radius > 0.0 and not ground_rect.has_point(water_center):
		errors.append("water_center must be inside ground_size when water_radius is positive.")
	if river_points.size() == 1:
		errors.append("river_points needs at least 2 points when present.")
	for point: Vector2 in river_points:
		if not ground_rect.has_point(point):
			errors.append("river_points must stay inside ground_size.")
			break
	if river_width <= 0.0:
		errors.append("river_width must be positive.")
	if river_depth < 0.0:
		errors.append("river_depth must not be negative.")
	if ford_radius <= 0.0:
		errors.append("ford_radius must be positive.")
	for point: Vector2 in ford_points:
		if not ground_rect.has_point(point):
			errors.append("ford_points must stay inside ground_size.")
			break


func _validate_ridges(ground_rect: Rect2, errors: PackedStringArray) -> void:
	if ridge_radius <= 0.0:
		errors.append("ridge_radius must be positive.")
	if ridge_height < 0.0:
		errors.append("ridge_height must not be negative.")
	for point: Vector2 in ridge_centers:
		if not ground_rect.has_point(point):
			errors.append("ridge_centers must stay inside ground_size.")
			break
	for point: Vector2 in pass_points:
		if not ground_rect.has_point(point):
			errors.append("pass_points must stay inside ground_size.")
			break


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
	for center: Vector2 in forest_centers:
		if not playable_bounds.has_point(center):
			errors.append("forest_centers must stay inside playable_bounds.")
			break
	for radius: float in forest_radii:
		if radius < MIN_FOREST_RADIUS or radius > MAX_FOREST_RADIUS:
			errors.append("forest radius must be within %.1f..%.1f." % [MIN_FOREST_RADIUS, MAX_FOREST_RADIUS])
			break
