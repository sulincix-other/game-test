class_name BuildGrid
extends RefCounted
## Legacy placement lattice helpers kept for compatibility with content
## validation, AI queries and older tests. Building placement is now free for
## every definition: positions stay at the exact cursor point with free yaw and
## are validated by the true rotated OBB instead of tile cells. Footprints keep
## the 1.1 m tile-multiple convention for authored data/validator compatibility.

## One placement tile edge in metres (House footprint 2.2 m / 2).
const TILE_SIZE: float = 1.1
const TILE_EPSILON: float = 0.001


## Legacy exemption classifier for walls/gates
## ([member BuildingDefinition.blocks_movement]), wooden bridges
## ([member BuildingDefinition.is_bridge]) and ditches
## ([member BuildingDefinition.is_ditch]). Placement is exact/free for every
## building now; this remains for validator footprint compatibility and older
## callers. Supports Object definitions and plain Dictionaries.
static func is_free_placement(definition: Variant) -> bool:
	if definition == null:
		return false
	if definition is Object:
		var obj: Object = definition as Object
		return (
			bool(obj.get("blocks_movement"))
			or bool(obj.get("is_bridge"))
			or bool(obj.get("is_ditch"))
		)
	if definition is Dictionary:
		var data: Dictionary = definition as Dictionary
		return (
			bool(data.get("blocks_movement", false))
			or bool(data.get("is_bridge", false))
			or bool(data.get("is_ditch", false))
		)
	return false


## Legacy exemption API kept so validator/callers can query authored wall/gate/
## bridge/ditch definitions.
static func is_exempt(definition: Variant) -> bool:
	return is_free_placement(definition)


## True when both footprint axes are integer multiples of [constant TILE_SIZE].
static func is_tile_multiple(value: float) -> bool:
	if not is_finite(value) or value <= 0.0:
		return false
	var tiles: float = value / TILE_SIZE
	return absf(tiles - roundf(tiles)) <= TILE_EPSILON


## True when [param footprint] is valid for a tile-grid building.
static func is_normalized_footprint(footprint: Vector2) -> bool:
	return is_tile_multiple(footprint.x) and is_tile_multiple(footprint.y)


## Rounds a footprint to the nearest positive tile multiple on both axes.
static func normalize_footprint(footprint: Vector2) -> Vector2:
	var tiles_x: int = maxi(1, int(floor(absf(footprint.x) / TILE_SIZE + 0.5)))
	var tiles_y: int = maxi(1, int(floor(absf(footprint.y) / TILE_SIZE + 0.5)))
	return Vector2(float(tiles_x) * TILE_SIZE, float(tiles_y) * TILE_SIZE)


## Footprint size measured in whole tiles (minimum 1x1).
static func get_footprint_tiles(footprint: Vector2) -> Vector2i:
	return Vector2i(
		maxi(1, int(floor(absf(footprint.x) / TILE_SIZE + 0.5))),
		maxi(1, int(floor(absf(footprint.y) / TILE_SIZE + 0.5)))
	)


## Footprint tiles for [param definition] (Vector2i.ZERO when no footprint).
static func get_definition_tiles(definition: Variant) -> Vector2i:
	if definition == null or not (definition is Object):
		return Vector2i.ZERO
	var raw: Variant = (definition as Object).get("footprint")
	if raw is Vector2:
		return get_footprint_tiles(raw as Vector2)
	return Vector2i.ZERO


## Snaps [param position] so a building with [param footprint] covers whole
## tiles on the world lattice; Y is preserved. A 1x1 footprint snaps to the
## exact center of the nearest tile cell.
static func snap_position(position: Vector3, footprint: Vector2) -> Vector3:
	if not is_finite(position.x) or not is_finite(position.z):
		return position
	var half: Vector2 = footprint * 0.5
	var min_x: float = position.x - half.x
	var min_z: float = position.z - half.y
	var tile_x: float = roundf(min_x / TILE_SIZE)
	var tile_z: float = roundf(min_z / TILE_SIZE)
	return Vector3(
		tile_x * TILE_SIZE + half.x,
		position.y,
		tile_z * TILE_SIZE + half.y
	)


## Returns [param position] unchanged for every definition: placement is free
## (exact cursor position, no tile lattice snap) for all buildings. Kept as the
## shared placement entry point so callers/tests keep one API.
static func snap_for_definition(_definition: Variant, position: Vector3) -> Vector3:
	return position


## Integer tile coordinate containing [param position] (nearest tile cell on
## the lattice; tile (0, 0) spans [0, 1.1) x [0, 1.1) with center 0.55).
static func get_tile_at(position: Vector3) -> Vector2i:
	if not is_finite(position.x) or not is_finite(position.z):
		return Vector2i.ZERO
	return Vector2i(
		int(floor(position.x / TILE_SIZE + 0.000001)),
		int(floor(position.z / TILE_SIZE + 0.000001))
	)


## Integer tile rectangle covered by a building centered at [param position].
static func get_tile_rect(position: Vector3, footprint: Vector2) -> Rect2i:
	var half: Vector2 = footprint * 0.5
	var tiles: Vector2i = get_footprint_tiles(footprint)
	var min_x: int = int(floor((position.x - half.x) / TILE_SIZE + 0.5))
	var min_z: int = int(floor((position.z - half.y) / TILE_SIZE + 0.5))
	return Rect2i(min_x, min_z, tiles.x, tiles.y)


## All tile coordinates covered by a building centered at [param position].
static func get_occupied_tiles(position: Vector3, footprint: Vector2) -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	var rect: Rect2i = get_tile_rect(position, footprint)
	for z: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			tiles.append(Vector2i(x, z))
	return tiles


static func get_tile_center(tile: Vector2i) -> Vector2:
	return Vector2((float(tile.x) + 0.5) * TILE_SIZE, (float(tile.y) + 0.5) * TILE_SIZE)


static func get_tile_bounds(tile: Vector2i) -> Rect2:
	return Rect2(
		float(tile.x) * TILE_SIZE,
		float(tile.y) * TILE_SIZE,
		TILE_SIZE,
		TILE_SIZE
	)
