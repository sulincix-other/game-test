class_name MapGenerator
extends RefCounted
## Pure, deterministic seeded map generator + resource layout builder.
##
## No nodes, renderer or global RNG: only RandomNumberGenerator seeded from the
## integer seed (with an attempt salt for deterministic retries). Every integer
## seed yields a valid map with a lake, river + fords, ridge pairs + passes,
## 3 forest zones and explicit spawns.

const GEN_CONFIG = preload("res://scripts/domain/maps/map_gen_config.gd")
const GEN_LAYOUT = preload("res://scripts/domain/maps/map_gen_layout.gd")
const GEN_TERRAIN = preload("res://scripts/domain/maps/map_gen_terrain_features.gd")
const GEN_FORESTS = preload("res://scripts/domain/maps/map_gen_forests.gd")
const GEN_CORRIDORS = preload("res://scripts/domain/maps/map_gen_corridors.gd")
const GEN_VALIDATION = preload("res://scripts/domain/maps/map_gen_validation.gd")

const SPECIES_ORDER: Array[StringName] = GEN_CONFIG.SPECIES_ORDER
const BIOME_ORDER: Array[StringName] = GEN_CONFIG.BIOME_ORDER
## AoE2-like per-tree wood yields (AoE2 trees carry 100 wood; compact range
## 95-135 keeps species identity while roughly matching the AoE2 tree budget).
const SPECIES_AMOUNTS: Dictionary = GEN_CONFIG.SPECIES_AMOUNTS
const TREE_SPECIES_COUNTS: Dictionary = GEN_CONFIG.TREE_SPECIES_COUNTS
const MAX_ATTEMPTS: int = GEN_CONFIG.MAX_ATTEMPTS
const LAND_INSET: float = GEN_CONFIG.LAND_INSET
const NODE_SPACING: float = GEN_CONFIG.NODE_SPACING
const TREE_NODE_SPACING: float = GEN_CONFIG.TREE_NODE_SPACING
const SPAWN_NODE_CLEARANCE: float = GEN_CONFIG.SPAWN_NODE_CLEARANCE
const TREE_SPAWN_CLEARANCE: float = GEN_CONFIG.TREE_SPAWN_CLEARANCE
# --- AoE2 Arabia-inspired starting layout (see MapBiomeProfile) -------------
# Tree counts and clump sizes vary per biome (desert << meadow < forest <
# swamp); home resources mirror AoE2 Arabia density: 8 sheep (4 close + 2 far
# pairs), 2 boars, one 6-bush berry patch, one 3-deer herd, 2 wood stacks,
# 3-node home gold + 2-node home stone mine clusters, plus sublinear contested
# neutral gold/stone mine clusters (2 nodes each) on the mid-map ring (Wars of
# Zurna has no relic kind; contested mines take that role).
const WOODLINE_ZONES_PER_PLAYER: int = GEN_CONFIG.WOODLINE_ZONES_PER_PLAYER
const TREE_ZONE_COUNT: int = GEN_CONFIG.TREE_ZONE_COUNT
const TREES_PER_ZONE: int = GEN_CONFIG.TREES_PER_ZONE
const TREE_INNER_INSET: float = GEN_CONFIG.TREE_INNER_INSET
const ZONE_RADIUS_MIN_SPACING: float = GEN_CONFIG.ZONE_RADIUS_MIN_SPACING
const STRAGGLERS_PER_PLAYER: int = GEN_CONFIG.STRAGGLERS_PER_PLAYER
const STRAGGLER_ZONE_MARGIN: float = GEN_CONFIG.STRAGGLER_ZONE_MARGIN
const BERRY_PATCH_SIZE: int = GEN_CONFIG.BERRY_PATCH_SIZE
const SHEEP_NEAR_COUNT: int = GEN_CONFIG.SHEEP_NEAR_COUNT
const BOARS_PER_PLAYER: int = GEN_CONFIG.BOARS_PER_PLAYER
const DEER_HERD_SIZE: int = GEN_CONFIG.DEER_HERD_SIZE
const CLUSTER_LINK_SPACING: float = GEN_CONFIG.CLUSTER_LINK_SPACING
const CLUSTER_MAX_SPACING: float = GEN_CONFIG.CLUSTER_MAX_SPACING
const FISH_COUNT: int = GEN_CONFIG.FISH_COUNT
# Legacy pre-density-wave meadow duel total (kept as a compatibility alias;
# live animated counts come from MapBiomeProfile.expected_counts).
const NODE_TOTAL: int = GEN_CONFIG.NODE_TOTAL
const EXTRA_CLUMP_NEAR_WATER_MAX: float = GEN_CONFIG.EXTRA_CLUMP_NEAR_WATER_MAX
const EXTRA_CLUMP_NEAR_WATER_MIN: float = GEN_CONFIG.EXTRA_CLUMP_NEAR_WATER_MIN
const LAKE_MIN_RADIUS: float = GEN_CONFIG.LAKE_MIN_RADIUS
const LAKE_MAX_RADIUS: float = GEN_CONFIG.LAKE_MAX_RADIUS
const RIVER_WIDTH_MIN: float = GEN_CONFIG.RIVER_WIDTH_MIN
const RIVER_WIDTH_MAX: float = GEN_CONFIG.RIVER_WIDTH_MAX
const FORD_RADIUS: float = GEN_CONFIG.FORD_RADIUS
## River/creek endpoints stop this far inside the playable (== ground) edge
## so they never sit exactly on the black-void boundary while still reading as
## crossing the map edge to edge (validators allow inset + 0.15 m tolerance).
const RIVER_EDGE_INSET: float = GEN_CONFIG.RIVER_EDGE_INSET
const RIDGE_RADIUS_MIN: float = GEN_CONFIG.RIDGE_RADIUS_MIN
const RIDGE_RADIUS_MAX: float = GEN_CONFIG.RIDGE_RADIUS_MAX
const RIDGE_HEIGHT_MIN: float = GEN_CONFIG.RIDGE_HEIGHT_MIN
const RIDGE_HEIGHT_MAX: float = GEN_CONFIG.RIDGE_HEIGHT_MAX
const RIDGE_GAP_MIN: float = GEN_CONFIG.RIDGE_GAP_MIN
const RIDGE_GAP_MAX: float = GEN_CONFIG.RIDGE_GAP_MAX
const FOREST_RADIUS_HOME: Vector2 = GEN_CONFIG.FOREST_RADIUS_HOME
const FOREST_RADIUS_SIDE: Vector2 = GEN_CONFIG.FOREST_RADIUS_SIDE
const FOREST_RADIUS_EDGE: Vector2 = GEN_CONFIG.FOREST_RADIUS_EDGE
const FOREST_EDGE_BAND_FRACTION: float = GEN_CONFIG.FOREST_EDGE_BAND_FRACTION
const SPAWN_LAKE_CLEARANCE: float = GEN_CONFIG.SPAWN_LAKE_CLEARANCE


## Builds a fresh, validated MapDefinition for [param seed]. [param base] is
## duplicated (or a test-valley template is used) and all layout fields are
## derived deterministically from the seed. [param biome_override] forces one
## of the four biome profiles when non-empty (used by the unknown mode).
static func create_definition(
	seed: int, base: MapDefinition = null, biome_override: StringName = &""
) -> MapDefinition:
	var template: MapDefinition = base.duplicate(true) if base != null else _default_template()
	var last_candidate: MapDefinition = null
	for attempt: int in range(MAX_ATTEMPTS):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("bannerfall.map.%d.%d" % [seed, attempt])
		var candidate: MapDefinition = _try_generate(template, seed, rng, biome_override)
		if candidate == null:
			continue
		last_candidate = candidate
		# _try_generate already validated the candidate via _layout_is_valid.
		return candidate
	if last_candidate != null:
		return last_candidate
	# Extremely defensive fallback: first attempt without extra constraints.
	var fallback_rng := RandomNumberGenerator.new()
	fallback_rng.seed = hash("bannerfall.map.%d.fallback" % seed)
	var fallback: MapDefinition = _try_generate(template, seed, fallback_rng, biome_override)
	return fallback if fallback != null else template


## Deterministic biome choice for [param seed], honoring [param biome_override]
## when it is one of [constant MapBiomeProfile.BIOME_ORDER].
static func resolve_biome_for_seed(seed: int, biome_override: StringName = &"") -> StringName:
	if BIOME_ORDER.has(biome_override):
		return biome_override
	return BIOME_ORDER[absi(seed * 3 + 1) % BIOME_ORDER.size()]


## Resolves a generator mode (`unknown` / `random`) to its concrete base
## archetype deterministically from [param seed]. Concrete ids pass through
## unchanged (normalized); unknown/malformed ids normalize to `mainland`.
static func resolve_mode_archetype(seed: int, map_type_id: StringName) -> StringName:
	var requested: StringName = MapArchetypeRegistry.normalize(map_type_id)
	if not MapArchetypeRegistry.is_mode_id(requested):
		return requested
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("bannerfall.map.mode.base.%d.%s" % [seed, String(requested)])
	var concrete: Array[StringName] = MapArchetypeRegistry.CONCRETE_IDS
	return concrete[rng.randi_range(0, concrete.size() - 1)]


## Deterministic biome roll for the `unknown` generator mode.
static func resolve_unknown_biome(seed: int) -> StringName:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("bannerfall.map.unknown.biome.%d" % seed)
	return BIOME_ORDER[rng.randi_range(0, BIOME_ORDER.size() - 1)]


## Generates a validated match map for [param size_id] and [param player_count]
## (0 = preset capacity) for the requested map archetype/mode [param map_type_id].
## `random` rolls one of the ten concrete archetypes and returns that concrete
## map; `unknown` rolls a concrete base archetype, biome and derived layout seed,
## always returning the concrete base id in `map_type_id`. Both are pure
## functions of the seed and inputs, so server/clients stay in sync.
static func generate_for_match(
	seed: int,
	size_id: StringName,
	player_count: int = 0,
	base: MapDefinition = null,
	map_type_id: StringName = &""
) -> MapDefinition:
	var requested: StringName = MapArchetypeRegistry.normalize(map_type_id)
	if requested == &"random":
		return generate_random(seed, size_id, player_count, base)
	if requested == &"unknown":
		return generate_unknown(seed, size_id, player_count, base)
	return _generate_concrete(seed, size_id, player_count, base, requested, &"")


## Concrete archetype generation with an optional forced biome.
static func _generate_concrete(
	seed: int,
	size_id: StringName,
	player_count: int,
	base: MapDefinition,
	concrete_id: StringName,
	biome_override: StringName
) -> MapDefinition:
	var archetype: MapArchetype = MapArchetypeRegistry.get_archetype(concrete_id)
	if archetype == null:
		return generate_mainland(seed, size_id, player_count, base, biome_override)
	return MapArchetypeBuilder.generate(archetype, seed, size_id, player_count, base, biome_override)


## `random` mode: picks one concrete archetype from the match seed and generates
## it normally; the returned definition carries the concrete id and label.
static func generate_random(
	seed: int, size_id: StringName, player_count: int = 0, base: MapDefinition = null
) -> MapDefinition:
	var chosen: StringName = resolve_mode_archetype(seed, &"random")
	var result: MapDefinition = _generate_concrete(seed, size_id, player_count, base, chosen, &"")
	if result == null:
		return null
	result.map_type_id = chosen
	result.display_name = MapArchetypeRegistry.get_label(chosen)
	return result


## `unknown` mode: random concrete base archetype + random biome override +
## seed-derived layout seed (water, forests, mountains and resources). The
## returned definition uses the concrete base id so all validators work lookups
## pass; its display name marks it as Unknown plus the concrete label.
static func generate_unknown(
	seed: int, size_id: StringName, player_count: int = 0, base: MapDefinition = null
) -> MapDefinition:
	var resolved_base: StringName = resolve_mode_archetype(seed, &"unknown")
	if not MapArchetypeRegistry.CONCRETE_IDS.has(resolved_base):
		resolved_base = MapArchetypeRegistry.DEFAULT_ID
	var biome: StringName = resolve_unknown_biome(seed)
	var layout_seed: int = hash("bannerfall.map.unknown.layout.%d" % seed) & 0x7fffffff
	if layout_seed == 0:
		layout_seed = 1
	var result: MapDefinition = _generate_concrete(layout_seed, size_id, player_count, base, resolved_base, biome)
	if result == null:
		resolved_base = MapArchetypeRegistry.DEFAULT_ID
		result = _generate_concrete(layout_seed, size_id, player_count, base, resolved_base, biome)
	if result == null:
		return null
	result.map_type_id = resolved_base
	result.display_name = "Unknown %s" % MapArchetypeRegistry.get_label(resolved_base)
	return result


## Default `mainland` archetype generator: one lake, corner-cut river with wide
## fords, one low ridge pair and edge-biased compact forests. Duel size
## delegates to [method create_definition] and stamps explicit spawn data.
static func generate_mainland(
	seed: int,
	size_id: StringName,
	player_count: int = 0,
	base: MapDefinition = null,
	biome_override: StringName = &""
) -> MapDefinition:
	var normalized: StringName = MapSizePreset.normalize(size_id)
	var capacity: int = MapSizePreset.get_capacity(normalized)
	var desired: int = capacity if player_count <= 0 else player_count
	var count: int = clampi(desired, 2, capacity)
	if normalized == MapSizePreset.ID_DUEL:
		var duel: MapDefinition = create_definition(seed, base, biome_override)
		duel.map_size_id = MapSizePreset.ID_DUEL
		duel.player_capacity = 2
		duel.map_type_id = MapArchetypeRegistry.DEFAULT_ID
		duel.spawn_points = PackedVector2Array([duel.get_spawn_xz(0), duel.get_spawn_xz(1)])
		return duel
	var template: MapDefinition = base.duplicate(true) if base != null else _default_template()
	MultiplayerMapBuilder.prepare_template(template, normalized, seed)
	var last_candidate: MapDefinition = null
	for attempt: int in range(MultiplayerMapBuilder.MAX_ATTEMPTS):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("bannerfall.map.multi.%d.%s.%d.%d" % [seed, String(normalized), count, attempt])
		var candidate: MapDefinition = MultiplayerMapBuilder.try_generate(template, seed, normalized, count, rng, biome_override)
		if candidate == null:
			continue
		last_candidate = candidate
		if MultiplayerMapValidator.validate(candidate, true).is_empty():
			return candidate
	if last_candidate != null:
		return last_candidate
	var fallback_rng := RandomNumberGenerator.new()
	fallback_rng.seed = hash("bannerfall.map.multi.%d.%s.%d.fallback" % [seed, String(normalized), count])
	var fallback: MapDefinition = MultiplayerMapBuilder.try_generate(template, seed, normalized, count, fallback_rng, biome_override)
	return fallback if fallback != null else template


## Validates all multi-spawn invariants (spawns, water, ridges, forests,
## resource layout counts/clusters and land connectivity).
static func validate_multiplayer_definition(definition: MapDefinition) -> PackedStringArray:
	return MultiplayerMapValidator.validate(definition)


static func derive_seed_from_text(text: String) -> int:
	return hash(text.strip_edges()) & 0x7fffffff


## Non-deterministic helper for menus/UI only (never used by domain tests).
static func random_seed() -> int:
	return int(Time.get_unix_time_from_system() * 1000.0) ^ randi() ^ (hash(str(Time.get_ticks_usec())) & 0x7fffffff)


static func _try_generate(
	template: MapDefinition, seed: int, rng: RandomNumberGenerator, biome_override: StringName = &""
) -> MapDefinition:
	var definition: MapDefinition = template.duplicate(true)
	definition.terrain_seed = seed
	definition.terrain_hill_height = 0.9
	var feature_scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	definition.ford_radius = FORD_RADIUS * feature_scale
	definition.biome = resolve_biome_for_seed(seed, biome_override)
	_clear_layout(definition)
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var base_spawn := Vector2(template.spawn_position.x, template.spawn_position.z)
	var spawn: Vector2 = _pick_spawn(definition, base_spawn, rng)
	if spawn == Vector2.INF:
		return null
	var opposing: Vector2 = _pick_opposing_spawn(bounds, center, spawn, rng)
	if opposing == Vector2.INF:
		return null
	definition.spawn_position = Vector3(spawn.x, 0.0, spawn.y)
	definition.opposing_spawn = Vector3(opposing.x, 0.0, opposing.y)
	definition.water_level = template.water_level if template.water_level != 0.0 else -0.35
	definition.water_depth = 0.65
	if not _generate_lake(definition, spawn, opposing, rng):
		return null
	if not _generate_river(definition, spawn, opposing, rng):
		return null
	if not _generate_fords(definition, spawn, opposing, rng):
		return null
	if not _generate_ridges(definition, spawn, opposing, rng):
		return null
	if not _generate_forests(definition, spawn, opposing, rng):
		return null
	if not MapMountainLayout.populate(definition, &"mainland", rng):
		return null
	if not _layout_is_valid(definition):
		return null
	return definition


## Deterministic node layout derived from the definition alone. Always returns
## fresh dictionaries/arrays (safe for callers to mutate). Schema:
## `{kind: StringName, pos: Vector2, amount: int}` (+ `variant` for trees).
static func build_resource_layout(definition: MapDefinition) -> Array[Dictionary]:
	if definition == null:
		return []
	return MapResourceLayout.build(definition, get_forest_zones(definition))


## Read-only cached layout for trusted internal callers (validator, rebuild,
## openness). Never mutate the returned entries.
static func build_resource_layout_shared(definition: MapDefinition) -> Array[Dictionary]:
	if definition == null:
		return []
	return MapResourceLayout.build_shared(definition, get_forest_zones(definition))


static func _default_template() -> MapDefinition:
	return GEN_LAYOUT._default_template()


static func _clear_layout(definition: MapDefinition) -> void:
	GEN_LAYOUT._clear_layout(definition)


static func _pick_spawn(definition: MapDefinition, base_spawn: Vector2, rng: RandomNumberGenerator) -> Vector2:
	return GEN_LAYOUT._pick_spawn(definition, base_spawn, rng)


static func _pick_opposing_spawn(bounds: Rect2, center: Vector2, spawn: Vector2, rng: RandomNumberGenerator) -> Vector2:
	return GEN_LAYOUT._pick_opposing_spawn(bounds, center, spawn, rng)


static func _generate_lake(definition: MapDefinition, spawn: Vector2, opposing: Vector2, rng: RandomNumberGenerator) -> bool:
	return GEN_TERRAIN._generate_lake(definition, spawn, opposing, rng)


static func corner_river_points(bounds: Rect2, corner: int, leg_a: float, leg_b: float, rng: RandomNumberGenerator) -> PackedVector2Array:
	return GEN_TERRAIN.corner_river_points(bounds, corner, leg_a, leg_b, rng)


static func edge_depth(bounds: Rect2, point: Vector2) -> float:
	return GEN_TERRAIN.edge_depth(bounds, point)


static func ford_count_for_preset(size_id: StringName) -> int:
	return GEN_TERRAIN.ford_count_for_preset(size_id)


static func _generate_river(definition: MapDefinition, spawn: Vector2, opposing: Vector2, rng: RandomNumberGenerator) -> bool:
	return GEN_TERRAIN._generate_river(definition, spawn, opposing, rng)


static func _edge_point(bounds: Rect2, side: int, t: float) -> Vector2:
	return GEN_TERRAIN._edge_point(bounds, side, t)


static func _generate_fords(definition: MapDefinition, spawn: Vector2, opposing: Vector2, rng: RandomNumberGenerator) -> bool:
	return GEN_TERRAIN._generate_fords(definition, spawn, opposing, rng)


static func _ford_spot_ok(definition: MapDefinition, point: Vector2, spawn: Vector2, opposing: Vector2, half: float) -> bool:
	return GEN_TERRAIN._ford_spot_ok(definition, point, spawn, opposing, half)


static func _polyline_point(points: PackedVector2Array, t: float) -> Vector2:
	return GEN_TERRAIN._polyline_point(points, t)


static func _clamp_inside(point: Vector2, rect: Rect2) -> Vector2:
	return GEN_TERRAIN._clamp_inside(point, rect)


static func _generate_ridges(definition: MapDefinition, spawn: Vector2, opposing: Vector2, rng: RandomNumberGenerator) -> bool:
	return GEN_TERRAIN._generate_ridges(definition, spawn, opposing, rng)


static func _ridge_pair_ok(
	definition: MapDefinition,
	pass_point: Vector2,
	c1: Vector2,
	c2: Vector2,
	spawn: Vector2,
	opposing: Vector2
) -> bool:
	return GEN_TERRAIN._ridge_pair_ok(definition, pass_point, c1, c2, spawn, opposing)


static func woodline_side_fan(player_count: int) -> float:
	return GEN_FORESTS.woodline_side_fan(player_count)


static func woodline_side_distance(player_count: int, radius: float) -> Vector2:
	return GEN_FORESTS.woodline_side_distance(player_count, radius)


static func woodline_sector_offsets(player_count: int) -> Array[float]:
	return GEN_FORESTS.woodline_sector_offsets(player_count)


static func _try_place_woodline(
	origin: Vector2,
	outward_angle: float,
	sector_offset: float,
	radius: float,
	is_main: bool,
	player_count: int,
	check: Callable,
	rng: RandomNumberGenerator,
	spawn_clearance: float = 4.8,
	min_dist_offset: float = 4.8,
	max_dist_offset: float = 6.6
) -> Vector2:
	return GEN_FORESTS._try_place_woodline(origin, outward_angle, sector_offset, radius, is_main, player_count, check, rng, spawn_clearance, min_dist_offset, max_dist_offset)


static func _generate_forests(definition: MapDefinition, spawn: Vector2, opposing: Vector2, rng: RandomNumberGenerator) -> bool:
	return GEN_FORESTS._generate_forests(definition, spawn, opposing, rng)


static func _try_place_wild_zone_pair(
	definition: MapDefinition,
	centers: Array[Vector2],
	radii: Array[float],
	center: Vector2,
	limits: Rect2,
	edge_band: float,
	clearing: float,
	rng: RandomNumberGenerator,
	check: Callable
) -> bool:
	return GEN_FORESTS._try_place_wild_zone_pair(definition, centers, radii, center, limits, edge_band, clearing, rng, check)


static func _wild_zone_quick_ok(
	definition: MapDefinition,
	point: Vector2,
	radius: float,
	center: Vector2,
	limits: Rect2,
	edge_band: float,
	clearing: float,
	centers: Array[Vector2],
	radii: Array[float],
	plain_radius: float
) -> bool:
	return GEN_FORESTS._wild_zone_quick_ok(definition, point, radius, center, limits, edge_band, clearing, centers, radii, plain_radius)


static func _wild_zone_spread_score(candidate: Vector2, mirror: Vector2, centers: Array[Vector2]) -> float:
	return GEN_FORESTS._wild_zone_spread_score(candidate, mirror, centers)


static func quadrant_of(point: Vector2, center: Vector2) -> int:
	return GEN_FORESTS.quadrant_of(point, center)


static func quadrant_dir(quadrant: int) -> Vector2:
	return GEN_FORESTS.quadrant_dir(quadrant)


static func uncovered_quadrants(centers: Array[Vector2], center: Vector2) -> Array[int]:
	return GEN_FORESTS.uncovered_quadrants(centers, center)


static func _try_cover_uncovered_quadrant(
	definition: MapDefinition, centers: Array[Vector2], center: Vector2, edge_band: float, radius: float, check: Callable
) -> Vector2:
	return GEN_FORESTS._try_cover_uncovered_quadrant(definition, centers, center, edge_band, radius, check)


static func _forest_zone_ok(
	definition: MapDefinition,
	candidate: Vector2,
	radius: float,
	spawn: Vector2,
	opposing: Vector2,
	existing_centers: Array[Vector2],
	existing_radii: Array[float],
	limits: Rect2,
	edge_band: float,
	min_zone_spacing: float = 9.0,
	spawn_clearance: float = 4.8
) -> bool:
	return GEN_FORESTS._forest_zone_ok(definition, candidate, radius, spawn, opposing, existing_centers, existing_radii, limits, edge_band, min_zone_spacing, spawn_clearance)


static func _is_dry_land(definition: MapDefinition, point: Vector2) -> bool:
	return GEN_FORESTS._is_dry_land(definition, point)


static func _forest_feature_clearance(definition: MapDefinition, candidate: Vector2, radius: float) -> bool:
	return GEN_FORESTS._forest_feature_clearance(definition, candidate, radius)


static func _pick_forest_themes(seed_value: int) -> Array[String]:
	return GEN_FORESTS._pick_forest_themes(seed_value)


static func get_forest_zones(definition: MapDefinition) -> Array[Dictionary]:
	return GEN_FORESTS.get_forest_zones(definition)


static func _forest_zone_dict(definition: MapDefinition, index: int, center: Vector2, radius: float, theme: StringName) -> Dictionary:
	return GEN_FORESTS._forest_zone_dict(definition, index, center, radius, theme)


static func _synthesize_woodline_zones(
	definition: MapDefinition, existing: Array[Dictionary], required: int, zones_per_player: int = WOODLINE_ZONES_PER_PLAYER
) -> Array[Dictionary]:
	return GEN_FORESTS._synthesize_woodline_zones(definition, existing, required, zones_per_player)


static func _sector_gap(sector_angle: float, existing_angles: Array[float]) -> float:
	return GEN_FORESTS._sector_gap(sector_angle, existing_angles)


static func _opposing_xz(definition: MapDefinition) -> Vector2:
	return GEN_LAYOUT._opposing_xz(definition)


static func _tree_species_sequence(species: Array, rng: RandomNumberGenerator) -> Array[StringName]:
	return GEN_FORESTS._tree_species_sequence(species, rng)


static func _corridors_open(definition: MapDefinition, origin: Vector2) -> bool:
	return GEN_CORRIDORS._corridors_open(definition, origin)


static func _corridor_blocked(definition: MapDefinition, x: float, z: float) -> bool:
	return GEN_CORRIDORS._corridor_blocked(definition, x, z)


static func _layout_is_valid(definition: MapDefinition) -> bool:
	return GEN_VALIDATION._layout_is_valid(definition)


static func _spawns_valid(definition: MapDefinition) -> bool:
	return GEN_VALIDATION._spawns_valid(definition)
