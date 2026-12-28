class_name BuildGrid
extends RefCounted
## AoE2-style placement tile grid shared by the server, validator and ghost UI.
##
## The smallest tile is half the House footprint: House is 2.2 m wide, so one
## tile is 1.1 m and House occupies 2x2 tiles. Every building footprint must
## be an integer tile multiple, and its placement center snaps so the occupied
## tiles line up with the world tile lattice. Walls and gates are 1x1 tile
## cells (1.1 x 1.1 m) on the same lattice, so adjacent wall cells share full
## edges with zero gap.

## One placement tile edge in metres (House footprint 2.2 m / 2).
const TILE_SIZE: float = 1.1
const TILE_EPSILON: float = 0.001


## Legacy API kept so callers/tests can query the old wall/gate exemption.
## Walls and gates are now regular 1x1 tile buildings, so nothing is exempt.
static func is_exempt(_definition: Variant) -> bool:
	return false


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
## tiles on the world lattice; Y is preserved. A 1x1 footprint (walls/gates)
## snaps to the exact center of the nearest tile cell.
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


## Snaps a placement for [param definition] (all buildings, including the
## 1x1 tile walls and gates, snap to the 1.1 m lattice).
static func snap_for_definition(definition: Variant, position: Vector3) -> Vector3:
	if definition == null:
		return position
	var footprint := Vector2(2.2, 2.2)
	if definition is Object:
		var raw: Variant = (definition as Object).get("footprint")
		if raw is Vector2:
			footprint = raw as Vector2
	return snap_position(position, footprint)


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
