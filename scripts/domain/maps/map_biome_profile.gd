class_name MapBiomeProfile
extends RefCounted
## Data-driven map style rules shared by the generator, archetype builders,
## validator, world layout and tests.
##
## Two concerns live here:
## 1. Biome tree profiles: how many starting woodline clumps, stragglers and
##    scattered clumps each player gets in `meadow`, `forest`, `desert` and
##    `swamp` (plus archetype overrides such as small sea islets).
## 2. Resource scarcity + buildable-space contract: one single high-value home
##    gold node and one single home stone node per player, a single 6-bush
##    berry patch, 3 near + 1 far sheep, 1 boar, one 3-deer herd, and a small
##    sublinear number of single contested neutral gold/stone nodes on the
##    mid-map ring (AoE2-inspired finite home mines -> expansion/contested
##    gold mid-game). Wood stacks (2 per player) each occupy one 1x1 tile like
##    a standing tree.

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
	},
	&"meadow": {
		"zones": 3, "zone_radius_scale": 1.0, "trees_per_zone": 16,
		"stragglers": 6, "extra_clumps": [], "near_water": false,
	},
	&"forest": {
		"zones": 3, "zone_radius_scale": 1.1, "trees_per_zone": 16,
		"stragglers": 4, "extra_clumps": [10, 10, 10, 10], "near_water": false,
	},
	&"swamp": {
		"zones": 3, "zone_radius_scale": 1.05, "trees_per_zone": 16,
		"stragglers": 4, "extra_clumps": [8, 8, 8, 8, 8, 8], "near_water": true,
	},
}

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

# --- Resource scarcity contract (per player unless noted) -------------------
const BERRY_PATCH_SIZE: int = 6
const SHEEP_NEAR_COUNT: int = 3
const SHEEP_FAR_SINGLES: int = 1
const BOARS_PER_PLAYER: int = 1
const DEER_HERD_SIZE: int = 3
## Gold and stone spawn as SINGLE high-value nodes (one home gold node and one
## home stone node per player, plus single contested neutral nodes on the
## mid-map ring) instead of clusters/piles. Values replace the old 3-node gold
## piles (~1200-1440 home, 1260-1560 contested) and 2-node stone piles
## (~520-640 home, 480-600 contested) with richer single deposits:
##   home gold 1500-1800, contested gold 1300-1700,
##   home stone 950-1250, contested stone 750-1000.
const GOLD_HOME_CLUSTER: int = 1
const STONE_HOME_CLUSTER: int = 1
const CONTESTED_GOLD_CLUSTER: int = 1
const CONTESTED_STONE_CLUSTER: int = 1
const WOOD_STACKS_PER_PLAYER: int = 2

const GOLD_HOME_AMOUNT: Vector2i = Vector2i(1500, 1800)
const GOLD_CONTESTED_AMOUNT: Vector2i = Vector2i(1300, 1700)
const STONE_HOME_AMOUNT: Vector2i = Vector2i(950, 1250)
const STONE_CONTESTED_AMOUNT: Vector2i = Vector2i(750, 1000)
const BERRY_AMOUNT: Vector2i = Vector2i(320, 380)
const SHEEP_AMOUNT: int = 110
const BOAR_AMOUNT: int = 200
const DEER_AMOUNT: int = 150
const WOOD_STACK_AMOUNT: Vector2i = Vector2i(110, 140)
const FISH_AMOUNT: int = 400
## Fish shoal budget: every player gets one home shoal on its dockable
## shore / lake side, plus a shared home-water bonus of 2 shoals, plus a
## sublinear contested share (4 base scaled by resource multiplier + 1 per 3
## extra players); neutral ocean islands add +1 shoal each. Base totals
## (mainland): duel 12, four 12, six 16, eight 21, huge 22; ocean maps add
## their neutral-island shoals. Every authored water body gets >= 1 shoal.
const FISH_HOME_BONUS: int = 2
const FISH_CONTESTED_BASE: int = 2
const FISH_MIN_TOTAL: int = 12
## Minimum fish-to-fish spacing (m) and navigable-water margin (m) used by
## [MapFishLayout]; shared with the capacity estimate below.
const FISH_SPACING: float = 2.3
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
## Absolute anchor-distance band (metres from the spawn camp) for the 3-sheep
## home cluster. The 3-node cluster ring reach (1.305 m) keeps every starter
## sheep center 4.9..8.2 m from its spawn: inside LivestockRules.CLAIM_RADIUS
## (9.0 m) so each nation auto-claims its home cluster at match start. The old
## clearing-relative offset (3.1..4.2 beyond the 9-14.5 m expanded clearings)
## pushed centers to 12.1..18.7 m and out of claim range.
const SHEEP_NEAR_BAND: Vector2 = Vector2(6.2, 6.9)
const SHEEP_NEAR_RING_REACH: float = 1.305
const SHEEP_NEAR_MIN_SPAWN_CLEARANCE: float = 3.2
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
			var wanted_clumps: int = int(round(float(source_clumps.size()) * density))
			for index: int in range(mini(wanted_clumps, source_clumps.size())):
				scaled_clumps.append(int(source_clumps[index]))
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


## Expected stored forest zone count: one woodline set per spawn plus one
## neutral woodline per spawn-less ocean island.
static func expected_forest_zone_count(definition: MapDefinition) -> int:
	if definition == null:
		return 0
	var profile: Dictionary = tree_profile(definition.biome, definition.map_type_id)
	return zones_per_player(profile) * definition.get_spawn_count() + neutral_island_count(definition)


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
	return maxi(1, mini(fish_total(players, multiplier, neutral), fish_capacity(definition)))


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
	return {
		&"tree": (int(profile["zones"]) * players + neutral_zones) * int(profile["trees_per_zone"]) + (int(profile["stragglers"]) + _extra_clump_total(profile)) * players,
		&"wood": WOOD_STACKS_PER_PLAYER * players,
		&"berry": BERRY_PATCH_SIZE * players,
		&"sheep": (SHEEP_NEAR_COUNT + SHEEP_FAR_SINGLES) * players,
		&"boar": BOARS_PER_PLAYER * players,
		&"deer": DEER_HERD_SIZE * players,
		&"gold": GOLD_HOME_CLUSTER * players + CONTESTED_GOLD_CLUSTER * gold_clusters,
		&"stone": STONE_HOME_CLUSTER * players + CONTESTED_STONE_CLUSTER * stone_clusters,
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
	var contested: int = CONTESTED_GOLD_CLUSTER * contested_gold_clusters(players)
	var low: int = home * GOLD_HOME_AMOUNT.x + contested * GOLD_CONTESTED_AMOUNT.x
	var high: int = home * GOLD_HOME_AMOUNT.y + contested * GOLD_CONTESTED_AMOUNT.y
	return Vector2i(low, high)


static func stone_stock_bounds(definition: MapDefinition) -> Vector2i:
	var players: int = maxi(definition.get_spawn_count(), 1)
	var home: int = STONE_HOME_CLUSTER * players
	var contested: int = CONTESTED_STONE_CLUSTER * contested_stone_clusters(players)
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
