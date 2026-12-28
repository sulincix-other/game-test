class_name NaturalObstacleRules
extends RefCounted
## Pure, data-driven footprint rules for static natural resource features
## (trees, stone/gold/iron clusters, berry bushes, wood stacks and log piles).
##
## Land units may never walk through these obstacles. Living animals (sheep,
## deer, boar), fish shoals, carcasses, carried sheep and depleted/regrowing
## nodes never block movement. Every radius is in metres and derived from the
## visual footprint of the low-poly model; the world stores nodes in a spatial
## grid keyed by [constant GRID_CELL_SIZE] so a blocker query never scans every
## node on the map.

const GRID_CELL_SIZE: float = 4.0
const MAX_BLOCKING_RADIUS: float = 1.2

## AoE2-style tile footprint: every standing tree occupies one 1x1 tile
## (BuildGrid.TILE_SIZE = 1.1 m = House 2.2 m / 2). Its circular land blocker
## is inscribed in that tile (radius 0.55 m), so adjacent tree tiles touch and
## form a continuous forest wall while a 1-tile aisle between rows stays open.
const TREE_TILE_SIZE: float = 1.1
const TREE_BLOCKING_RADIUS: float = TREE_TILE_SIZE * 0.5
## Trunk radii for standing trees, per species (all 1x1 tile footprints).
const TREE_TRUNK_RADII: Dictionary = {
	&"pine": 0.55,
	&"oak": 0.55,
	&"birch": 0.55,
	&"maple": 0.55,
}
const DEFAULT_TREE_RADIUS: float = 0.55
const STONE_RADIUS: float = 1.10
const GOLD_RADIUS: float = 1.00
const IRON_RADIUS: float = 1.10
const BERRY_RADIUS: float = 0.70
## Wood stacks match a 1x1 tree tile (same 0.55 m blocking radius as trunks)
## so stacked wood footprints tile and path like trees.
const WOOD_RADIUS: float = TREE_BLOCKING_RADIUS
const LOGS_RADIUS: float = 0.90

const STAGE_INTACT: StringName = &"intact"
const STAGE_ALIVE: StringName = &"alive"
const STAGE_STANDING: StringName = &"standing"
const STAGE_SAPLING: StringName = &"sapling"
const STAGE_CARCASS: StringName = &"carcass"
const STAGE_REGROWING: StringName = &"regrowing"
const STAGE_FELLED: StringName = &"felled"

## Saplings are deliberately walk-through (planted seedlings do not block land
## units or route planning until they mature into standing trees).
const SAPLING_RADIUS: float = 0.0


## True when a node with this state is a static obstacle for land units.
static func blocks_movement(
	kind: StringName,
	stage: StringName,
	remaining: int,
	carried: bool
) -> bool:
	if carried or remaining <= 0:
		return false
	if get_blocking_radius(kind, &"", stage) <= 0.0:
		return false
	match kind:
		&"tree":
			return stage == STAGE_STANDING
		&"sapling":
			return false
		&"berry":
			return stage == STAGE_INTACT
		&"stone", &"gold", &"iron", &"wood", &"logs":
			return stage == STAGE_INTACT
	return false


## Blocking radius in metres for [param kind]/[param variant] at [param stage].
## Returns 0.0 for non-obstacles (animals, fish, dead/depleted nodes).
static func get_blocking_radius(
	kind: StringName, variant: StringName = &"", stage: StringName = &"intact"
) -> float:
	match kind:
		&"tree":
			if stage != STAGE_STANDING:
				return 0.0
			var trunk: Variant = TREE_TRUNK_RADII.get(variant)
			return float(trunk) if trunk != null else DEFAULT_TREE_RADIUS
		&"sapling":
			return SAPLING_RADIUS
		&"stone":
			return STONE_RADIUS
		&"gold":
			return GOLD_RADIUS
		&"iron":
			return IRON_RADIUS
		&"berry":
			return BERRY_RADIUS if stage == STAGE_INTACT else 0.0
		&"wood":
			return WOOD_RADIUS
		&"logs":
			return LOGS_RADIUS
	return 0.0


## Grid cell coordinate for a world (x, z) position.
static func cell_for(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / GRID_CELL_SIZE), floori(z / GRID_CELL_SIZE))


## Inclusive cell range that can contain an obstacle overlapping a circle of
## [param radius] centred at (x, z).
static func cell_range_for(x: float, z: float, radius: float) -> Rect2i:
	var reach: float = maxf(radius, 0.0) + MAX_BLOCKING_RADIUS
	var min_cell: Vector2i = cell_for(x - reach, z - reach)
	var max_cell: Vector2i = cell_for(x + reach, z + reach)
	return Rect2i(min_cell, max_cell - min_cell + Vector2i.ONE)


## Circle-vs-obstacle overlap test using squared planar distance.
static func circle_overlaps(
	circle_x: float,
	circle_z: float,
	circle_radius: float,
	obstacle_x: float,
	obstacle_z: float,
	obstacle_radius: float
) -> bool:
	var combined: float = maxf(circle_radius, 0.0) + maxf(obstacle_radius, 0.0)
	if combined <= 0.0:
		return false
	var dx: float = circle_x - obstacle_x
	var dz: float = circle_z - obstacle_z
	return dx * dx + dz * dz < combined * combined
