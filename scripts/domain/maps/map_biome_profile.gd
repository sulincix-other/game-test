class_name MapBiomeProfile
extends RefCounted
## Data-driven map style rules shared by the generator, archetype builders,
## validator, world layout and tests.
##
## Two concerns live here:
## 1. Biome tree profiles: how many starting woodline clumps, stragglers and
##    scattered clumps each player gets in `meadow`, `forest`, `desert` and
##    `swamp` (plus archetype overrides such as small sea islets).
## 2. Resource density + amounts referenced to Age of Empires II: Arabia
##    (DE) starting bases, scaled to our compact maps and AoE-like costs:
##    - 8 sheep per player: 4 close in a square cluster (inside the 9 m
##      livestock claim radius) + 2 pairs beyond the clearing, 100 food each
##      (AoE2: 4 close sheep + 2 distant pairs, 100 food each).
##    - 2 boars per player, 340 food each (AoE2 boar).
##    - One 6-bush hexagon berry patch per player, 120-130 food per bush
##      (AoE2 forage bush 125).
##    - One 3-deer herd per player, 140 food each (AoE2 Arabia herds are 3-4
##      deer; kept at 3 for the equilateral herd shape and compact ring fit).
##    - Multi-node mine clusters like AoE2 Arabia gold/stone piles: 3-node
##      home gold (700-900 per node -> 2100-2700 total), 2-node home stone
##      (550-700 per node -> 1100-1400 total), 2-node contested neutral gold
##      clusters (500-700 per node) and 2-node contested stone clusters
##      (320-450 per node) on the sublinear mid-map ring. Stone stays scarcer
##      than gold and all mine stock is finite (no regrow; expansion/contested
##      mines drive the mid-game like AoE2 Arabia).
##    - 2 compact starter wood stacks per player on 1x1 tiles (80-110 wood
##      each, roughly 1.5-2 AoE2 tree yields); standing trees yield 95-135 by
##      species. The home opening (3 woodlines + stragglers + home piles)
##      stays AoE2-like; mirrored neutral field extras, coverage gap-fill
##      copses and tree-barrier chokepoints (density wave) populate the rest.
##    - Fish shoals yield 300 food each (down from 400) with a modestly
##      reduced shoal budget (see FISH_* below).

const BIOME_ORDER: Array[StringName] = [&"meadow", &"forest", &"desert", &"swamp"]

const BIOME_LABELS: Dictionary = {
	&"meadow": "Meadow",
	&"forest": "Forest",
	&"desert": "Desert",
	&"swamp": "Swamp",
}

const BIOME_DESCRIPTIONS: Dictionary = {
	&"meadow": "Balanced grassland: compact starting woodlines, open buildable ground and scattered rim clumps.",
	&"forest": "Dense woodland: larger woodline clumps and extra scattered groves carve the rim into forest pockets.",
	&"desert": "Arid plain: two small oasis clumps per player, sparse stragglers and rare tree pairs near water.",
	&"swamp": "Wetland: the densest tree cover, packed along wet margins as small bushy clumps around dry clearings.",
}

## Per-player tree profile before archetype overrides. `extra_clumps` lists the
## node count of each scattered clump (shared budget per player).
const TREE_PROFILES: Dictionary = {
	&"desert": {
		# Two 8-tree oasis clumps per player (26 trees/player: 2*8 + 6
		# stragglers + 1 four-tree clump) scaled to the 2x expanded maps.
		"zones": 2, "zone_radius_scale": 0.96, "trees_per_zone": 8,
		"stragglers": 6, "extra_clumps": [4], "near_water": true,
		"wild_zone_scale": 0.75, "wild_grove_scale": 0.75, "wild_grove_size": 4,
	},
	&"meadow": {
		"zones": 3, "zone_radius_scale": 1.0, "trees_per_zone": 16,
		"stragglers": 6, "extra_clumps": [], "near_water": false,
		"wild_zone_scale": 1.0, "wild_grove_scale": 1.0, "wild_grove_size": 6,
	},
	&"forest": {
		"zones": 3, "zone_radius_scale": 1.1, "trees_per_zone": 16,
		"stragglers": 4, "extra_clumps": [10, 10, 10, 10], "near_water": false,
		"wild_zone_scale": 1.5, "wild_grove_scale": 1.5, "wild_grove_size": 8,
	},
	&"swamp": {
		"zones": 3, "zone_radius_scale": 1.05, "trees_per_zone": 16,
		"stragglers": 4, "extra_clumps": [8, 8, 8, 8, 8, 8], "near_water": true,
		"wild_zone_scale": 1.5, "wild_grove_scale": 1.5, "wild_grove_size": 8,
	},
}

## Map-wide neutral wild woodland pairs (mirrored about the map centre) and
## scattered neutral grove pairs that fill outer/mid map regions with
## purposeful, choppable terrain instead of barren plains. Ocean archetypes
## keep their compact island layout (0 wild features); scales live in
## TREE_PROFILES so desert stays sparser than meadow < forest <= swamp.
const WILD_ZONE_PAIR_BASE: Dictionary = {
	&"duel": 1, &"four": 2, &"six": 3, &"eight": 5, &"huge": 8,
}
const WILD_GROVE_PAIR_BASE: Dictionary = {
	&"duel": 1, &"four": 2, &"six": 3, &"eight": 5, &"huge": 8,
}
const WILD_ZONE_RADIUS_RANGE: Vector2 = Vector2(5.2, 6.2)

# --- Density wave: adaptive extra resources, gap-fill and tree barriers ------
## Field extras scale with map size preset bases, archetype resource_multiplier,
## biome, available dry land and player count. Counts are pair-even so land-map
## extras can be mirrored about the map centre for spawn fairness.
const NEUTRAL_BERRY_PATCH_SIZE: int = 4
const EXTRA_GOLD_CLUSTER_BASE: Dictionary = {
	&"duel": 2, &"four": 2, &"six": 4, &"eight": 6, &"huge": 8,
}
const EXTRA_STONE_CLUSTER_BASE: Dictionary = {
	&"duel": 2, &"four": 2, &"six": 4, &"eight": 4, &"huge": 6,
}
const EXTRA_BERRY_PATCH_BASE: Dictionary = {
	&"duel": 2, &"four": 2, &"six": 4, &"eight": 6, &"huge": 8,
}
const EXTRA_DEER_HERD_BASE: Dictionary = {
	&"duel": 2, &"four": 2, &"six": 4, &"eight": 4, &"huge": 6,
}
const EXTRA_BOAR_BASE: Dictionary = {
	&"duel": 0, &"four": 2, &"six": 2, &"eight": 4, &"huge": 4,
}
const EXTRA_WOOD_STACK_BASE: Dictionary = {
	&"duel": 2, &"four": 2, &"six": 4, &"eight": 4, &"huge": 6,
}
const GAP_FILL_TREE_BASE: Dictionary = {
	&"duel": 64, &"four": 104, &"six": 160, &"eight": 216, &"huge": 288,
}
const BARRIER_TREE_BASE: Dictionary = {
	&"duel": 28, &"four": 44, &"six": 64, &"eight": 88, &"huge": 128,
}
## Thick 2D forest blob budgets. Base woodlines reuse the biome home-tree
## budget (zones * trees_per_zone + extra clumps) as 1-2 dense blobs per spawn;
## edge forests are large blocks hugging map edges / wild forest zones; choke
## forests are paired thick islands with deliberate pass corridors.
const EDGE_FOREST_TREE_BASE: Dictionary = {
	&"duel": 160, &"four": 260, &"six": 360, &"eight": 480, &"huge": 640,
}
const CHOKE_FOREST_TREE_BASE: Dictionary = {
	&"duel": 96, &"four": 144, &"six": 224, &"eight": 288, &"huge": 384,
}
const EDGE_OCEAN_TREES_PER_ISLAND: int = 18
const EDGE_BLOB_COUNT_BY_SIZE: Dictionary = {
	&"duel": 4, &"four": 4, &"six": 6, &"eight": 6, &"huge": 8,
}
const FISH_FIELD_BONUS_BASE: Dictionary = {
	&"duel": 2, &"four": 3, &"six": 5, &"eight": 7, &"huge": 10,
}
const BIOME_RESOURCE_SCALE: Dictionary = {
	&"meadow": 1.0, &"forest": 1.12, &"swamp": 1.18, &"desert": 0.84,
}
const BIOME_TREE_SCALE: Dictionary = {
	&"meadow": 1.0, &"forest": 1.12, &"swamp": 1.18, &"desert": 0.78,
}
const EXTRA_SPAWN_CLEARANCE_MARGIN: float = 10.5
const BARRIER_PASS_GAP_MIN: float = 5.0
const BARRIER_PASS_GAP_MAX: float = 9.5
const BARRIER_SEGMENT_MIN_TREES: int = 4

## Archetype overrides for the extra scattered clumps (ocean land is crowded:
## sea and the shared island keep at most one clump so home resource rings stay
## buildable; ponds/oasis/marsh always bias clumps toward water margins).
const ARCHETYPE_MAX_EXTRA_CLUMPS: Dictionary = {
	&"sea": 2,
	&"island": 2,
}
## Ocean clump size caps: islets fit a 2-tree copse, the shared island 4 trees
## (forest 5 -> 4, swamp/grove 4, desert 2). Keeps sea forests denser than
## meadows (desert 13 << meadow 27 < forest 28 <= swamp 28 trees/player).
const SEA_CLUMP_SIZE_CAP: int = 5
const ISLAND_CLUMP_SIZE_CAP: int = 5
const WATER_BIASED_ARCHETYPES: Array[StringName] = [&"ponds", &"oasis", &"marsh"]

## Buildable base clearing radius (metres around each spawn kept free of
## trees, resource nodes, water, ridges and forest canopies).
const CLEARING_RADIUS: Dictionary = {
	&"duel": 9.0,
	&"four": 10.5,
	&"six": 11.5,
	&"eight": 12.5,
	&"huge": 14.5,
}

## Gap between the clearing rim and resource node origins.
const NODE_CLEARING_MARGIN: float = 0.45

# --- 1x1 tile grid (tree occupancy) -----------------------------------------
## Smallest gameplay tile in metres. Derived from the data-driven House
## footprint: `data/buildings/house.tres` footprint = 2.2 m = 2x2 tiles, so one
## tile is 1.1 m. Mirrors the construction tile grid (`BuildGrid.TILE_SIZE`)
## once it lands; every tree occupies exactly one 1x1 tile cell (footprint
## 1.1 x 1.1 m) centred on the lattice below.
const TILE_SIZE: float = 1.1
## Explicit tree-occupancy alias (same value as [constant TILE_SIZE]).
const TREE_TILE_SIZE: float = TILE_SIZE
## Half diagonal of a tile cell (0.778 m); used to keep whole cells in bounds.
const TILE_HALF_DIAGONAL: float = TILE_SIZE * 0.70710678

# --- Resource density contract (AoE2 Arabia reference; per player) ----------
const BERRY_PATCH_SIZE: int = 6
const SHEEP_NEAR_COUNT: int = 4
const SHEEP_FAR_PAIRS: int = 2
const SHEEP_FAR_PAIR_SIZE: int = 2
const SHEEP_PER_PLAYER: int = SHEEP_NEAR_COUNT + SHEEP_FAR_PAIRS * SHEEP_FAR_PAIR_SIZE
const BOARS_PER_PLAYER: int = 2
const DEER_HERD_SIZE: int = 3
## Gold and stone spawn as compact multi-node mine clusters (AoE2 Arabia piles)
## instead of single high-value nodes: 3-node home gold (700-900/node ->
## 2100-2700 home), 2-node home stone (550-700/node -> 1100-1400 home),
## 2-node contested gold (500-700/node) and 2-node contested stone
## (320-450/node). All mines are finite and never regrow; stone total stays
## strictly below gold total on every map size.
const GOLD_HOME_CLUSTER: int = 3
const STONE_HOME_CLUSTER: int = 2
const CONTESTED_GOLD_CLUSTER: int = 2
const CONTESTED_STONE_CLUSTER: int = 2
const WOOD_STACKS_PER_PLAYER: int = 2

const GOLD_HOME_AMOUNT: Vector2i = Vector2i(700, 900)
const GOLD_CONTESTED_AMOUNT: Vector2i = Vector2i(500, 700)
const STONE_HOME_AMOUNT: Vector2i = Vector2i(550, 700)
const STONE_CONTESTED_AMOUNT: Vector2i = Vector2i(320, 450)
## Berry bushes yield 120-130 food (AoE2 forage bush 125) with the existing
## harvest regrow timer as the forage-bush exception to finite nodes.
const BERRY_AMOUNT: Vector2i = Vector2i(120, 130)
const SHEEP_AMOUNT: int = 100
const BOAR_AMOUNT: int = 340
const DEER_AMOUNT: int = 140
const WOOD_STACK_AMOUNT: Vector2i = Vector2i(80, 110)
const FISH_AMOUNT: int = 300
## Fish shoal budget (AoE2-style modest water food, reduced from the old dense
## 12+ shoals @ 400): every player gets one home shoal on its dockable shore /
## lake side, plus FISH_HOME_BONUS=1 shared home-water shoal, plus a sublinear
## contested share ceil((FISH_CONTESTED_BASE*2 + (players-1)/3) * multiplier)
## = ceil((2 + (players-1)/3) * mult); neutral ocean islands add +1 shoal each.
## Raw totals without neutral islands: duel 6 (min), four 9, six 12, eight 16,
## huge 17; capacity may cap small lakes/ponds. Every authored water body
## still gets >= 1 shoal.
const FISH_HOME_BONUS: int = 1
const FISH_CONTESTED_BASE: int = 1
const FISH_MIN_TOTAL: int = 6
## Minimum fish-to-fish spacing (m) and navigable-water margin (m) used by
## [MapFishLayout]; shared with the capacity estimate below. Raised from 2.3 m
## to 4.5 m (2x wider) so shoals never spawn in tight overlapping packets
## (user report); ponds >= 5.2 m radius still fit 5 spaced shoals and
## lakes/ponds are capped by fish_capacity when the budget exceeds their
## navigable area.
const FISH_SPACING: float = 4.5
const FISH_NAV_MARGIN: float = 0.75
## Worst-case shoreline wobble factor (1 - 0.07 - 0.04) for capacity estimates.
const FISH_WOBBLE_MIN: float = 0.89
## Extra safety kept beyond FISH_NAV_MARGIN when estimating water capacity.
const FISH_CAPACITY_MARGIN: float = FISH_NAV_MARGIN + 0.05
## Ocean maps never cap the fish budget (open water always hosts enough).
const OCEAN_FISH_CAPACITY: int = 999

## Distance bands measured from the base clearing radius C: [from C, to C]
## (except SHEEP_NEAR_BAND below, which is an absolute spawn-anchor distance).
const WOOD_STACK_BAND: Vector2 = Vector2(2.6, 4.8)
const BERRY_BAND: Vector2 = Vector2(3.7, 5.6)
## Absolute anchor-distance band (metres from the spawn camp) for the 4-sheep
## close cluster (AoE2 Arabia's 4 starting sheep). The 4-node square ring
## reach (CLUSTER_LINK_SPACING / sqrt(2) ~= 1.598 m; max anchor 8.3 - ring)
## keeps every starter sheep center 4.6..8.3 m from its spawn: inside
## LivestockRules.CLAIM_RADIUS (9.0 m) so each nation auto-claims its home
## cluster at match start, while the hard >= 3.2 m spawn clearance still holds.
const SHEEP_NEAR_BAND: Vector2 = Vector2(6.2, 6.9)
const SHEEP_NEAR_RING_REACH: float = 1.598
const SHEEP_NEAR_MIN_SPAWN_CLEARANCE: float = 3.2
## Clearing-relative bands for the 2 far sheep pairs, 2 boars, 1 deer herd and
## the home gold/stone mine clusters.
const SHEEP_FAR_BAND: Vector2 = Vector2(6.6, 8.6)
const GOLD_HOME_BAND: Vector2 = Vector2(3.0, 5.2)
const STONE_HOME_BAND: Vector2 = Vector2(2.9, 4.8)
const BOAR_BAND: Vector2 = Vector2(5.0, 8.6)
const DEER_BAND: Vector2 = Vector2(6.2, 8.8)

## Base-contested ring (fraction of preset ring_radius) for neutral clusters.
const CONTESTED_RING_FRACTION: float = 0.5


static func normalize_biome(biome: StringName) -> StringName:
	return biome if TREE_PROFILES.has(biome) else &"meadow"


## Tile cell coordinate containing world XZ [param point] on the 1.1 m lattice.
static func tile_cell(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x / TILE_SIZE), floori(point.y / TILE_SIZE))


## World XZ centre of tile [param cell].
static func tile_center(cell: Vector2i) -> Vector2:
	return Vector2((float(cell.x) + 0.5) * TILE_SIZE, (float(cell.y) + 0.5) * TILE_SIZE)


static func biome_for_seed(seed_value: int) -> StringName:
	return BIOME_ORDER[absi(seed_value * 3 + 1) % BIOME_ORDER.size()]


static func clearing_radius(definition: MapDefinition) -> float:
	if definition == null:
		return 7.0
	var size_id: StringName = MapSizePreset.normalize(definition.map_size_id)
	return float(CLEARING_RADIUS.get(size_id, 7.0))


## True when [param spawn] sits at the centre of its own compact ocean island
## (sea archetype): home resources must fit inside that island.
static func is_small_island_spawn(definition: MapDefinition, spawn: Vector2) -> bool:
	# Expanded presets guarantee large settlement islands (radius >= 26 m), so
	# the legacy compressed home ring applies only to genuinely small islets
	# authored outside the size presets.
	if definition == null or not definition.has_ocean():
		return false
	if definition.land_centers.size() < definition.get_spawn_count():
		return false
	for index: int in range(mini(definition.land_centers.size(), definition.land_radii.size())):
		if definition.land_centers[index].distance_to(spawn) <= 0.25 and definition.land_radii[index] < 16.0:
			return true
	return false


## Coast margin kept clear of home nodes on compact ocean spawn islands.
const COAST_MARGIN: float = 1.5


## Land reach for home placement: INF on open maps, coast distance minus
## [constant COAST_MARGIN] on compact ocean spawn islands.
static func clearing_reach(definition: MapDefinition, spawn: Vector2) -> float:
	if is_small_island_spawn(definition, spawn):
		return maxf(-TerrainShape.ocean_distance(definition, spawn.x, spawn.y) - COAST_MARGIN, 4.0)
	return INF


## Effective base clearing radius: the preset clearing radius on open maps,
## compressed into the available island radius on compact ocean spawn islands.
static func effective_clearing_radius(definition: MapDefinition, spawn: Vector2) -> float:
	var clearing: float = clearing_radius(definition)
	var reach: float = clearing_reach(definition, spawn)
	if reach == INF:
		return clearing
	return clampf(reach * 0.40, 3.8, minf(clearing, 4.8))


## Maximum distance from [param spawn] where home nodes may be placed. Open
## maps use the clearing radius plus fallback slack; small islands use the
## distance to their coast.
static func spawn_home_limit(definition: MapDefinition, spawn: Vector2) -> float:
	if is_small_island_spawn(definition, spawn):
		return maxf(-TerrainShape.ocean_distance(definition, spawn.x, spawn.y) - 1.2, 4.0)
	return clearing_radius(definition) + 15.0


## Tree profile for a biome on an archetype (returns a copy; safe to mutate).
## Archetype-specific treeline overrides come from the [MapArchetypeConfig]
## (water bias, extra clump cap, radius scale, density multiplier).
static func tree_profile(biome: StringName, archetype_id: StringName = &"mainland") -> Dictionary:
	var normalized: StringName = normalize_biome(biome)
	var profile: Dictionary = (TREE_PROFILES[normalized] as Dictionary).duplicate(true)
	var type_id: StringName = MapArchetypeRegistry.normalize(archetype_id)
	var config: MapArchetypeConfig = MapArchetypeRegistry.get_config(type_id)
	var clump_cap: int = int(ARCHETYPE_MAX_EXTRA_CLUMPS[type_id]) if ARCHETYPE_MAX_EXTRA_CLUMPS.has(type_id) else -1
	if config != null and config.extra_clump_cap >= 0:
		clump_cap = config.extra_clump_cap
	if clump_cap >= 0:
		var clumps: Array = profile["extra_clumps"] as Array
		if type_id == &"island" or type_id == &"sea":
			var size_cap: int = ISLAND_CLUMP_SIZE_CAP if type_id == &"island" else SEA_CLUMP_SIZE_CAP
			var capped: Array = []
			for size: Variant in clumps:
				capped.append(mini(int(size), size_cap))
			profile["extra_clumps"] = capped.slice(0, mini(clump_cap, capped.size()))
		else:
			profile["extra_clumps"] = clumps.slice(0, mini(clump_cap, clumps.size()))
	if config != null:
		profile["near_water"] = config.water_biased_forests
		profile["zone_radius_scale"] = float(profile["zone_radius_scale"]) * config.forest_radius_scale
		var density: float = config.forest_density_multiplier
		if not is_equal_approx(density, 1.0):
			profile["stragglers"] = maxi(int(round(float(profile["stragglers"]) * density)), 0)
			var scaled_clumps: Array = []
			var source_clumps: Array = profile["extra_clumps"] as Array
			var wanted_clumps: int = maxi(int(round(float(source_clumps.size()) * density)), 0)
			if wanted_clumps <= source_clumps.size():
				for index: int in range(wanted_clumps):
					var raw_size: int = int(source_clumps[index])
					if density < 0.95:
						raw_size = maxi(2, int(round(float(raw_size) * maxf(density, 0.5))))
					scaled_clumps.append(raw_size)
			else:
				var cap_count: int = mini(wanted_clumps, 8)
				for index: int in range(cap_count):
					scaled_clumps.append(int(source_clumps[index % source_clumps.size()]))
			profile["extra_clumps"] = scaled_clumps
	else:
		if WATER_BIASED_ARCHETYPES.has(type_id):
			profile["near_water"] = true
	return profile


static func zones_per_player(profile: Dictionary) -> int:
	return int(profile["zones"])


static func _extra_clump_total(profile: Dictionary) -> int:
	var total: int = 0
	for size: int in (profile["extra_clumps"] as Array):
		total += int(size)
	return total


static func trees_per_player(profile: Dictionary) -> int:
	var total: int = int(profile["zones"]) * int(profile["trees_per_zone"]) + int(profile["stragglers"])
	for size: int in (profile["extra_clumps"] as Array):
		total += int(size)
	return total


## Contested neutral gold clusters (shared, sublinear in player count).
static func contested_gold_clusters(player_count: int) -> int:
	return 1 + maxi(player_count - 1, 0) / 3


## Contested neutral stone clusters (always <= contested gold clusters).
static func contested_stone_clusters(player_count: int) -> int:
	return 1 + maxi(player_count - 1, 0) / 5


## Home fish shoals: one per player plus [constant FISH_HOME_BONUS] shared
## home-water shoals near the spawn side of the lake / spawn islands' coast.
static func fish_home_shoals(players: int) -> int:
	return maxi(players, 1) + FISH_HOME_BONUS


## Contested fish shoals in central/strategic water (sublinear in players,
## scaled by the preset resource multiplier; never below 1).
static func fish_contested_shoals(players: int, multiplier: float = 1.0) -> int:
	var base: float = float(FISH_CONTESTED_BASE * 2 + maxi(players - 1, 0) / 3)
	return maxi(1, int(ceil(base * maxf(multiplier, 0.1) - 0.0001)))


## Total fish shoals for a match: home shoals + contested shoals + one shoal
## per neutral island (>= FISH_MIN_TOTAL).
static func fish_total(players: int, multiplier: float = 1.0, neutral_islands: int = 0) -> int:
	return maxi(FISH_MIN_TOTAL, fish_home_shoals(players) + fish_contested_shoals(players, multiplier) + fish_neutral_shoals(neutral_islands))


## Conservative shoal packing capacity of a disc of [param usable_radius]
## metres: concentric rings one FISH_SPACING apart, each ring holding as many
## equally spaced points as its chord allows (plus a final centre point).
static func fish_ring_capacity(usable_radius: float) -> int:
	var spacing: float = FISH_SPACING
	var total: int = 0
	var radius: float = usable_radius
	while radius >= 0.05:
		if radius < spacing * 0.5:
			total += 1
			break
		var ratio: float = clampf(spacing / (2.0 * radius), 0.0, 1.0)
		total += maxi(int(floor(PI / asin(ratio))), 1)
		radius -= spacing
	return total


## Minimum navigable still-water area (lake + ponds, m²) for AI naval play.
## Small incidental ponds/lakes are skipped so the AI does not spend wood on
## Docks or ships where naval combat has no meaningful space. Ocean maps
## always qualify.
const MIN_NAVAL_WATER_AREA: float = 450.0


## Approximate navigable still-water area (lake + ponds; rivers are too narrow
## for ships and ocean maps are treated as unlimited by the predicate).
static func navigable_water_area(definition: MapDefinition) -> float:
	if definition == null:
		return 0.0
	if definition.has_ocean():
		var bounds: Rect2 = definition.playable_bounds
		return maxf(bounds.size.x * bounds.size.y - _ocean_land_area(definition), 0.0)
	var total: float = 0.0
	if definition.water_radius > 0.0:
		total += PI * definition.water_radius * definition.water_radius
	if definition.has_ponds():
		for radius: float in definition.extra_water_radii:
			if radius > 0.0:
				total += PI * radius * radius
	return total


static func _ocean_land_area(definition: MapDefinition) -> float:
	var land_area: float = 0.0
	for index: int in range(mini(definition.land_centers.size(), definition.land_radii.size())):
		var radius: float = definition.land_radii[index]
		if radius > 0.0:
			land_area += PI * radius * radius
	return land_area


## True when the map offers enough navigable still water for meaningful AI
## naval play (Dock, fishing boats, warships, transports). Ocean maps always
## qualify; lake/pond maps need at least [constant MIN_NAVAL_WATER_AREA] m².
static func has_meaningful_naval_water(definition: MapDefinition) -> bool:
	if definition == null:
		return false
	if definition.has_ocean():
		return true
	return navigable_water_area(definition) >= MIN_NAVAL_WATER_AREA


## Maximum fish shoals the authored water bodies of [param definition] can
## host at the 0.75 m navigable margin and 2.3 m spacing (ocean is uncapped).
static func fish_capacity(definition: MapDefinition) -> int:
	if definition == null:
		return 0
	if definition.has_ocean():
		return OCEAN_FISH_CAPACITY
	var total: int = 0
	if definition.water_radius > 0.0:
		total += fish_ring_capacity(definition.water_radius * FISH_WOBBLE_MIN - FISH_CAPACITY_MARGIN)
	if definition.has_ponds():
		for radius: float in definition.extra_water_radii:
			total += fish_ring_capacity(radius * FISH_WOBBLE_MIN - FISH_CAPACITY_MARGIN)
	return total


## Extra fish shoals: one per neutral (spawn-less) ocean island.
static func fish_neutral_shoals(neutral_islands: int) -> int:
	return maxi(neutral_islands, 0)


## Indices of ocean land bodies that contain no spawn (neutral islands).
static func neutral_island_indices(definition: MapDefinition) -> Array[int]:
	var result: Array[int] = []
	if definition == null or not definition.has_ocean():
		return result
	for index: int in range(mini(definition.land_centers.size(), definition.land_radii.size())):
		var center: Vector2 = definition.land_centers[index]
		var radius: float = definition.land_radii[index]
		var has_spawn: bool = false
		for spawn_index: int in range(definition.get_spawn_count()):
			if definition.get_spawn_xz(spawn_index).distance_to(center) <= radius:
				has_spawn = true
				break
		if not has_spawn:
			result.append(index)
	return result


static func neutral_island_count(definition: MapDefinition) -> int:
	return neutral_island_indices(definition).size()


static func _wild_pair_count(definition: MapDefinition, profile: Dictionary, scale_key: String, base: Dictionary) -> int:
	if definition == null or definition.has_ocean():
		return 0
	var size_id: StringName = MapSizePreset.normalize(definition.map_size_id)
	var pair_base: int = int(base.get(size_id, 1))
	var scale: float = float(profile.get(scale_key, 1.0))
	return maxi(1, int(round(float(pair_base) * scale)))


## Mirrored neutral wild woodland zone pairs on land maps (0 on ocean maps).
static func wild_forest_zone_pair_count(definition: MapDefinition, profile: Dictionary = {}) -> int:
	var resolved: Dictionary = profile if not profile.is_empty() else tree_profile(definition.biome, definition.map_type_id)
	return _wild_pair_count(definition, resolved, "wild_zone_scale", WILD_ZONE_PAIR_BASE)


static func wild_forest_zone_count(definition: MapDefinition, profile: Dictionary = {}) -> int:
	return wild_forest_zone_pair_count(definition, profile) * 2


## Mirrored neutral scatter-grove pairs on land maps (0 on ocean maps).
static func wild_grove_pair_count(definition: MapDefinition, profile: Dictionary = {}) -> int:
	var resolved: Dictionary = profile if not profile.is_empty() else tree_profile(definition.biome, definition.map_type_id)
	return _wild_pair_count(definition, resolved, "wild_grove_scale", WILD_GROVE_PAIR_BASE)


static func wild_grove_count(definition: MapDefinition, profile: Dictionary = {}) -> int:
	return wild_grove_pair_count(definition, profile) * 2


static func wild_grove_size(profile: Dictionary) -> int:
	return maxi(int(profile.get("wild_grove_size", 4)), 2)


## Expected stored forest zone count: one woodline set per spawn, one neutral
## woodline per spawn-less ocean island, plus mirrored wild woodland zones on
## land maps.
static func expected_forest_zone_count(definition: MapDefinition) -> int:
	if definition == null:
		return 0
	var profile: Dictionary = tree_profile(definition.biome, definition.map_type_id)
	return zones_per_player(profile) * definition.get_spawn_count() + neutral_island_count(definition) + wild_forest_zone_count(definition, profile)


## Fish shoals a map layout places: the player/multiplier/neutral-island budget
## capped by the real navigable-water capacity (at least 1 whenever the map has
## water).
static func fish_budget(definition: MapDefinition) -> int:
	if definition == null or not definition.has_water():
		return 0
	var players: int = maxi(definition.get_spawn_count(), 1)
	var multiplier: float = float(MapSizePreset.get_preset(definition.map_size_id)["resource_multiplier"])
	var config: MapArchetypeConfig = MapArchetypeRegistry.get_config(definition.map_type_id)
	if config != null:
		multiplier *= config.resource_multiplier
	var neutral: int = neutral_island_count(definition)
	var raw_total: int = fish_total(players, multiplier, neutral) + fish_field_bonus(definition)
	return maxi(1, mini(raw_total, fish_capacity(definition)))


## Approximate dry-land fraction of the playable bounds derived purely from
## authored water/land fields (no sampling): ocean land-disc area, or bounds
## minus lake/ponds/river. Deterministic and identical across layout, validator
## and tests.
static func land_area_factor(definition: MapDefinition) -> float:
	if definition == null:
		return 1.0
	var bounds: Rect2 = definition.playable_bounds
	var total_area: float = maxf(bounds.size.x * bounds.size.y, 0.001)
	if definition.has_ocean():
		var land_area: float = 0.0
		for index: int in range(mini(definition.land_centers.size(), definition.land_radii.size())):
			var r: float = definition.land_radii[index] * 0.93
			land_area += PI * r * r
		return clampf(land_area / total_area, 0.02, 1.0)
	var water: float = 0.0
	if definition.water_radius > 0.0:
		water += PI * definition.water_radius * definition.water_radius * 0.93
	for r2: float in definition.extra_water_radii:
		water += PI * r2 * r2 * 0.93
	if definition.river_points.size() >= 2:
		var length: float = 0.0
		for index: int in range(definition.river_points.size() - 1):
			length += definition.river_points[index].distance_to(definition.river_points[index + 1])
		water += length * definition.river_width * 0.85
	return clampf(1.0 - water / total_area, 0.45, 1.0)


static func _land_scale(definition: MapDefinition) -> float:
	return sqrt(clampf(land_area_factor(definition) / 0.85, 0.02, 1.15))


static func _config_multiplier(definition: MapDefinition) -> float:
	var config: MapArchetypeConfig = MapArchetypeRegistry.get_config(definition.map_type_id)
	return maxf(config.resource_multiplier, 0.1) if config != null else 1.0


static func _config_forest_density(definition: MapDefinition) -> float:
	var config: MapArchetypeConfig = MapArchetypeRegistry.get_config(definition.map_type_id)
	return clampf(config.forest_density_multiplier, 0.5, 1.5) if config != null else 1.0


## Scale for neutral field resource clusters: archetype resource_multiplier x
## biome richness x dry-land availability x mild player factor.
static func extra_resource_scale(definition: MapDefinition) -> float:
	if definition == null:
		return 1.0
	var biome: StringName = normalize_biome(definition.biome)
	var preset: Dictionary = MapSizePreset.get_preset(definition.map_size_id)
	var capacity: int = maxi(int(preset["max_players"]), 2)
	var players: int = clampi(definition.get_spawn_count(), 1, capacity)
	var player_factor: float = 0.6 + 0.4 * float(players) / float(capacity)
	var biome_scale: float = float(BIOME_RESOURCE_SCALE.get(biome, 1.0))
	return _config_multiplier(definition) * biome_scale * _land_scale(definition) * player_factor


## Scale for gap-fill and barrier tree budgets: biome tree richness x
## archetype forest_density_multiplier x dry-land availability x area focus.
static func tree_feature_scale(definition: MapDefinition) -> float:
	if definition == null:
		return 1.0
	var biome: StringName = normalize_biome(definition.biome)
	var preset: Dictionary = MapSizePreset.get_preset(definition.map_size_id)
	var capacity: int = maxi(int(preset["max_players"]), 2)
	var players: int = clampi(definition.get_spawn_count(), 1, capacity)
	var player_factor: float = 0.75 + 0.25 * float(players) / float(capacity)
	var biome_scale: float = float(BIOME_TREE_SCALE.get(biome, 1.0))
	return biome_scale * _config_forest_density(definition) * _land_scale(definition) * player_factor


static func _pair_even(value: float) -> int:
	if value <= 1.0:
		return 0 if value < 0.75 else 2
	return maxi(2, int(round(value * 0.5)) * 2)


static func _base_for(definition: MapDefinition, table: Dictionary) -> int:
	var size_id: StringName = MapSizePreset.normalize(definition.map_size_id)
	return int(table.get(size_id, 0))


static func extra_gold_clusters(definition: MapDefinition) -> int:
	return _pair_even(float(_base_for(definition, EXTRA_GOLD_CLUSTER_BASE)) * extra_resource_scale(definition))


static func extra_stone_clusters(definition: MapDefinition) -> int:
	return _pair_even(float(_base_for(definition, EXTRA_STONE_CLUSTER_BASE)) * extra_resource_scale(definition))


static func extra_berry_patches(definition: MapDefinition) -> int:
	return _pair_even(float(_base_for(definition, EXTRA_BERRY_PATCH_BASE)) * extra_resource_scale(definition))


static func extra_deer_herds(definition: MapDefinition) -> int:
	return _pair_even(float(_base_for(definition, EXTRA_DEER_HERD_BASE)) * extra_resource_scale(definition))


static func extra_boars(definition: MapDefinition) -> int:
	return _pair_even(float(_base_for(definition, EXTRA_BOAR_BASE)) * extra_resource_scale(definition))


static func extra_wood_stacks(definition: MapDefinition) -> int:
	return _pair_even(float(_base_for(definition, EXTRA_WOOD_STACK_BASE)) * extra_resource_scale(definition))


static func gap_fill_tree_budget(definition: MapDefinition) -> int:
	if definition == null:
		return 0
	var raw: float = float(_base_for(definition, GAP_FILL_TREE_BASE)) * tree_feature_scale(definition)
	if raw < 10.0:
		return 0
	return maxi(12, int(round(raw / 2.0)) * 2)


static func barrier_tree_budget(definition: MapDefinition) -> int:
	# Legacy alias: thin barrier chains were replaced by thick choke forest
	# island pairs; the choke budget is the validated strategic-forest budget.
	return choke_forest_tree_budget(definition)


static func fish_field_bonus(definition: MapDefinition) -> int:
	if definition == null:
		return 0
	var raw: float = float(_base_for(definition, FISH_FIELD_BONUS_BASE)) * extra_resource_scale(definition)
	return maxi(0, int(round(raw)))


## Minimum spawn distance for neutral field extras so the AoE2-like home
## opening ring stays untouched.
static func extra_spawn_clearance(definition: MapDefinition, spawn: Vector2) -> float:
	var margin: float = 8.0 if definition != null and definition.has_ocean() else EXTRA_SPAWN_CLEARANCE_MARGIN
	var base_clear: float = effective_clearing_radius(definition, spawn) + margin
	if definition != null and definition.has_ocean() and not is_small_island_spawn(definition, spawn):
		return base_clear
	return minf(base_clear, maxf(spawn_home_limit(definition, spawn) - 1.0, 0.0))


## Base woodline blob tree budget: 1-2 thick medium blobs per spawn (biome
## home-tree budget) plus one woodline blob per neutral ocean island.
static func woodline_tree_budget(definition: MapDefinition) -> int:
	if definition == null:
		return 0
	var profile: Dictionary = tree_profile(definition.biome, definition.map_type_id)
	var players: int = maxi(definition.get_spawn_count(), 1)
	var base_per_spawn: int = int(profile["zones"]) * int(profile["trees_per_zone"]) + _extra_clump_total(profile)
	return base_per_spawn * players + int(profile["trees_per_zone"]) * neutral_island_count(definition)


## Sparse deliberate straggler mini-copse budget (2-3 tree clumps near bases).
static func straggler_tree_budget(definition: MapDefinition) -> int:
	if definition == null:
		return 0
	var profile: Dictionary = tree_profile(definition.biome, definition.map_type_id)
	var players: int = maxi(definition.get_spawn_count(), 1)
	return maxi(int(profile["stragglers"]), 0) * players


## Edge-anchored large forest block budget. Land maps scale with the existing
## tree feature scale (biome x archetype density x land x player factor);
## ocean maps place one coastal forest blob per island.
static func edge_forest_tree_budget(definition: MapDefinition) -> int:
	if definition == null:
		return 0
	if definition.has_ocean():
		var islands: int = maxi(mini(definition.land_centers.size(), definition.land_radii.size()), 1)
		var raw_ocean: float = float(islands * EDGE_OCEAN_TREES_PER_ISLAND) * tree_feature_scale(definition)
		return maxi(islands * 8, int(round(raw_ocean)))
	var raw: float = float(_base_for(definition, EDGE_FOREST_TREE_BASE)) * tree_feature_scale(definition)
	if raw < 16.0:
		return 0
	return maxi(16, int(round(raw / 2.0)) * 2)


## Mid-map choke forest budget: pairs of thick forest islands separated by a
## deliberate pass corridor (land maps; ocean islands already act as chokes).
static func choke_forest_tree_budget(definition: MapDefinition) -> int:
	if definition == null or definition.has_ocean():
		return 0
	var raw: float = float(_base_for(definition, CHOKE_FOREST_TREE_BASE)) * tree_feature_scale(definition)
	if raw < 32.0:
		return 0
	return maxi(32, int(round(raw / 2.0)) * 2)


## Number of edge forest blocks to distribute the edge budget across.
static func edge_forest_blob_count(definition: MapDefinition) -> int:
	if definition == null:
		return 0
	if definition.has_ocean():
		return maxi(mini(definition.land_centers.size(), definition.land_radii.size()), 1)
	var size_id: StringName = MapSizePreset.normalize(definition.map_size_id)
	var desired: int = int(EDGE_BLOB_COUNT_BY_SIZE.get(size_id, 4))
	var budget: int = edge_forest_tree_budget(definition)
	var max_blobs: int = maxi(1, budget / 12)
	return maxi(1, mini(desired, max_blobs))


## Number of choke forest groups (each group = two thick blobs + pass corridor).
static func choke_group_count(definition: MapDefinition) -> int:
	var budget: int = choke_forest_tree_budget(definition)
	if budget <= 0:
		return 0
	var size_id: StringName = MapSizePreset.normalize(definition.map_size_id)
	var desired: int = 2
	if (size_id == &"six" or size_id == &"eight" or size_id == &"huge") and budget >= 160:
		desired = 4
	var max_groups: int = maxi(1, budget / 24)
	return maxi(1, mini(desired, max_groups))


## Expected node counts for a definition (single source of truth for the
## generator, validator and tests).
static func expected_counts(definition: MapDefinition) -> Dictionary:
	var preset: Dictionary = MapSizePreset.get_preset(definition.map_size_id)
	var multiplier: float = float(preset["resource_multiplier"])
	var players: int = maxi(definition.get_spawn_count(), 1)
	var biome: StringName = normalize_biome(definition.biome)
	var profile: Dictionary = tree_profile(biome, definition.map_type_id)
	var gold_clusters: int = contested_gold_clusters(players)
	var stone_clusters: int = contested_stone_clusters(players)
	var neutral_zones: int = neutral_island_count(definition)
	var extra_trees: int = gap_fill_tree_budget(definition) + choke_forest_tree_budget(definition)
	return {
		&"tree": woodline_tree_budget(definition) + straggler_tree_budget(definition) + edge_forest_tree_budget(definition) + extra_trees,
		&"wood": WOOD_STACKS_PER_PLAYER * players + extra_wood_stacks(definition),
		&"berry": BERRY_PATCH_SIZE * players + NEUTRAL_BERRY_PATCH_SIZE * extra_berry_patches(definition),
		&"sheep": SHEEP_PER_PLAYER * players,
		&"boar": BOARS_PER_PLAYER * players + extra_boars(definition),
		&"deer": DEER_HERD_SIZE * players + DEER_HERD_SIZE * extra_deer_herds(definition),
		&"gold": GOLD_HOME_CLUSTER * players + CONTESTED_GOLD_CLUSTER * (gold_clusters + extra_gold_clusters(definition)),
		&"stone": STONE_HOME_CLUSTER * players + CONTESTED_STONE_CLUSTER * (stone_clusters + extra_stone_clusters(definition)),
		&"fish": fish_budget(definition),
	}


## Total choppable tree nodes a layout should place for a definition.
static func tree_budget(definition: MapDefinition) -> int:
	return int(expected_counts(definition)[&"tree"])


## Finite gold stock bounds for a definition (home + contested), used by
## scarcity tests and docs.
static func gold_stock_bounds(definition: MapDefinition) -> Vector2i:
	var players: int = maxi(definition.get_spawn_count(), 1)
	var home: int = GOLD_HOME_CLUSTER * players
	var contested: int = CONTESTED_GOLD_CLUSTER * (contested_gold_clusters(players) + extra_gold_clusters(definition))
	var low: int = home * GOLD_HOME_AMOUNT.x + contested * GOLD_CONTESTED_AMOUNT.x
	var high: int = home * GOLD_HOME_AMOUNT.y + contested * GOLD_CONTESTED_AMOUNT.y
	return Vector2i(low, high)


static func stone_stock_bounds(definition: MapDefinition) -> Vector2i:
	var players: int = maxi(definition.get_spawn_count(), 1)
	var home: int = STONE_HOME_CLUSTER * players
	var contested: int = CONTESTED_STONE_CLUSTER * (contested_stone_clusters(players) + extra_stone_clusters(definition))
	var low: int = home * STONE_HOME_AMOUNT.x + contested * STONE_CONTESTED_AMOUNT.x
	var high: int = home * STONE_HOME_AMOUNT.y + contested * STONE_CONTESTED_AMOUNT.y
	return Vector2i(low, high)


## Default biome for an archetype when the caller does not override it
## (empty StringName = seed-driven biome). Driven by the registered config.
static func default_biome(archetype_id: StringName) -> StringName:
	var config: MapArchetypeConfig = MapArchetypeRegistry.get_config(archetype_id)
	if config != null:
		return config.biome_id
	match MapArchetypeRegistry.normalize(archetype_id):
		&"marsh":
			return &"swamp"
		&"black_forest":
			return &"forest"
		_:
			return &""
