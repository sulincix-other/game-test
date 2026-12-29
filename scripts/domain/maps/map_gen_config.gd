class_name MapGenConfig
extends RefCounted
## Shared deterministic constants for [MapGenerator] and its map_gen_* phase
## helpers. The public constant surface stays re-exported on [MapGenerator].

const SPECIES_ORDER: Array[StringName] = [&"pine", &"oak", &"birch", &"maple"]
const BIOME_ORDER: Array[StringName] = [&"meadow", &"forest", &"desert", &"swamp"]
## AoE2-like per-tree wood yields (AoE2 trees carry 100 wood; compact range
## 95-135 keeps species identity while roughly matching the AoE2 tree budget).
const SPECIES_AMOUNTS: Dictionary = {
	&"pine": Vector2i(100, 120),
	&"oak": Vector2i(110, 135),
	&"birch": Vector2i(95, 115),
	&"maple": Vector2i(110, 130),
}
const TREE_SPECIES_COUNTS: Dictionary = {&"pine": 5, &"oak": 5, &"birch": 5, &"maple": 4}
const MAX_ATTEMPTS: int = 8
const LAND_INSET: float = 1.2
const NODE_SPACING: float = 2.0
const TREE_NODE_SPACING: float = 2.2
const SPAWN_NODE_CLEARANCE: float = 3.0
const TREE_SPAWN_CLEARANCE: float = 4.6
# --- AoE2 Arabia-inspired starting layout (see MapBiomeProfile) -------------
# Tree counts and clump sizes vary per biome (desert << meadow < forest <
# swamp); home resources mirror AoE2 Arabia density: 8 sheep (4 close + 2 far
# pairs), 2 boars, one 6-bush berry patch, one 3-deer herd, 2 wood stacks,
# 3-node home gold + 2-node home stone mine clusters, plus sublinear contested
# neutral gold/stone mine clusters (2 nodes each) on the mid-map ring (Wars of
# Zurna has no relic kind; contested mines take that role).
const WOODLINE_ZONES_PER_PLAYER: int = 3
const TREE_ZONE_COUNT: int = 6  # legacy alias: meadow duel = 3 zones x 2 spawns
const TREES_PER_ZONE: int = 8
const TREE_INNER_INSET: float = 1.0
const ZONE_RADIUS_MIN_SPACING: float = 8.8
const STRAGGLERS_PER_PLAYER: int = 3
const STRAGGLER_ZONE_MARGIN: float = 0.8
const BERRY_PATCH_SIZE: int = MapBiomeProfile.BERRY_PATCH_SIZE
const SHEEP_NEAR_COUNT: int = MapBiomeProfile.SHEEP_NEAR_COUNT
const BOARS_PER_PLAYER: int = MapBiomeProfile.BOARS_PER_PLAYER
const DEER_HERD_SIZE: int = MapBiomeProfile.DEER_HERD_SIZE
const CLUSTER_LINK_SPACING: float = 2.26
const CLUSTER_MAX_SPACING: float = 2.8
const FISH_COUNT: int = MapBiomeProfile.FISH_MIN_TOTAL
# Meadow duel total (2 players): trees 152 (6 base woodlines + 2 wild
# woodland zones = 8 zones x 16 + 12 stragglers + 2 wild grove pairs x 6),
# wood 4 (2 per spawn on 1x1 tiles), berry 12, sheep 16, boar 4, deer 6,
# gold 8 (2x3 home + 1x2 contested nodes), stone 6 (2x2 home + 1x2 contested
# nodes), fish 6.
const NODE_TOTAL: int = 214
const EXTRA_CLUMP_NEAR_WATER_MAX: float = 7.0
const EXTRA_CLUMP_NEAR_WATER_MIN: float = 0.7
const LAKE_MIN_RADIUS: float = 4.2
const LAKE_MAX_RADIUS: float = 5.2
const RIVER_WIDTH_MIN: float = 2.6
const RIVER_WIDTH_MAX: float = 3.2
const FORD_RADIUS: float = 2.8
## River/creek endpoints stop this far inside the playable (== ground) edge
## so they never sit exactly on the black-void boundary while still reading as
## crossing the map edge to edge (validators allow inset + 0.15 m tolerance).
const RIVER_EDGE_INSET: float = 0.6
const RIDGE_RADIUS_MIN: float = 2.6
const RIDGE_RADIUS_MAX: float = 3.2
const RIDGE_HEIGHT_MIN: float = 0.55
const RIDGE_HEIGHT_MAX: float = 0.75
const RIDGE_GAP_MIN: float = 6.5
const RIDGE_GAP_MAX: float = 8.5
const FOREST_RADIUS_HOME: Vector2 = Vector2(6.2, 7.2)
const FOREST_RADIUS_SIDE: Vector2 = Vector2(6.1, 6.9)
const FOREST_RADIUS_EDGE: Vector2 = Vector2(6.7, 7.7)
const FOREST_EDGE_BAND_FRACTION: float = 0.34
const SPAWN_LAKE_CLEARANCE: float = 7.5
