# Natural Terrain Features — Mountains & Hills (Hand-Off)

Date: 2026-12-28
Scope: `MapDefinition` (additive fields + validation), `TerrainShape` (pure height field,
predicates, slope helper), new presentation helper `ValleyMountains`, small hooks in
`TestValleyMap`, new tests + rendered QA shots. No edits to `skirmish_world.gd`,
`data/**`, map generator/archetypes, minimap/preview, HUD or env-owned files.
No git commit/push.

Request (Turkish): "haritaya doğal engebeler dağlar ve yükseltiler ekle. dağlardan geçilemesin."
= add natural terrain features (mountains + hills/elevations) to the map; mountains must be
impassable.

## 1. Files

| File | Role |
|---|---|
| `scripts/domain/content/map_definition.gd` | `mountain_*` / `hill_*` fields, `has_mountains()`, `has_hills()`, `has_terrain_features()`, range/array/clearance validation |
| `scripts/domain/maps/terrain_shape.gd` | Hill + mountain height profiles, block/slope/distance predicates, blockers, slope helper |
| `scripts/presentation/environment/valley_mountains.gd` (new) | Vertex-colour blend, rock/snow/hill colour shells, crag/scree/pine dressing, nav polygon filter |
| `scripts/entities/test_valley_map.gd` | Terrain grid refinement for feature maps, colour hook, `ValleyMountains.build`, nav filter, prop/forest avoidance |
| `tests/unit/test_terrain_features.gd` (new) | Pure math/validation tests (7) |
| `tests/integration/test_mountain_terrain_map.gd` (new) | Real `TestValleyMap` rebuild with 2 mountains + 2 hills (5 tests) |
| `docs/integration/terrain_features.md` (new) | This contract |

Legacy maps (all new arrays empty) keep **bit-identical** heights, vertex grid size, colours,
node tree and navigation bake (`test_empty_feature_fields_keep_legacy_heights_bit_identical`).

## 2. MapDefinition data (additive)

```gdscript
@export var mountain_centers: PackedVector2Array = []   # xz footprint centre, metres
@export var mountain_radii: PackedFloat32Array = []     # footprint radius (outer skirt), 2.5..24
@export var mountain_heights: PackedFloat32Array = []   # peak rise above blended ground, 2.0..18
@export var hill_centers: PackedVector2Array = []
@export var hill_radii: PackedFloat32Array = []         # 2.5..30
@export var hill_heights: PackedFloat32Array = []       # 0.25..5.0
```

Constants: `MIN/MAX_MOUNTAIN_RADIUS` 2.5/24, `MIN/MAX_MOUNTAIN_HEIGHT` 2.0/18, `MAX_MOUNTAINS` 12,
`MIN/MAX_HILL_RADIUS` 2.5/30, `MIN/MAX_HILL_HEIGHT` 0.25/5.0, `MAX_HILLS` 16.
All three arrays per feature are parallel (`centers`, `radii`, `heights`); empty means none.

`validate()` (called by `MapGenerator.validate_multiplayer_definition`, `TestValleyMap` and the
content validator) rejects:

- mismatched `*_radii` / `*_heights` length against `*_centers`, or radii/heights without centres;
- more than 12 mountains / 16 hills; non-finite values; centres outside `ground_size`;
- `mountain_radii` outside 2.5..24, `mountain_heights` outside 2.0..18;
- `hill_radii` outside 2.5..30, `hill_heights` outside 0.25..5.0;
- mountain core overlapping a spawn flat clearing (`distance(centre, spawn) < blocking_radius + 4.8`);
- mountain core overlapping water: lake (`water_radius * 1.12 + blocking_radius + 0.5`), extra ponds
  (`extra_water_radii * 1.12 + blocking_radius + 0.5`), ocean islands (inland depth
  `land_radii * 0.94 - distance` must be `>= blocking_radius + 0.5`), fords
  (`ford_radius + blocking_radius + 0.5`) or the river polyline (`river_width * 0.5 + blocking_radius + 0.5`).

Hills are not clearance-validated: the height pipeline already flattens them near spawns and water.

## 3. Height formulas and pipeline order

`TerrainShape.height_at` computes the legacy relief
`rolling * terrain_hill_height * edge_damping + central_hill + ridges`, then — only when
`has_terrain_features()` — adds `_feature_height_at(x, z)` (hills + mountains, overlapping features
sum) **before** `spawn_damping` and every water/pass/clearing blend:

```
relief = rolling_hills + central_hill + ridges + hills + mountains   (features skipped when empty)
base   = relief * spawn_damping(2.6 .. 14 m from spawn)
base  *= pass_factor(2.2 .. 10 m around each pass_point)             (if pass_points)
base   = _apply_ocean(base)                                          (if ocean)
base   = lake shoulder → lake basin blend                            (if water_radius > 0)
base   = pond shoulder → pond basin blend                            (if ponds)
base   = river shoulder → river bed/ford blend                       (if river)
base   = _apply_ford_shoulders(...)                                  (if fords)
base   = lerp(clearing_target, base, clearing_weight(2.6 .. 4.8 m))  (flat spawn pad re-asserted)
```

Consequences (the safe authoring rules):

- Water stays water (lake/pond/river beds and ford targets always win), the spawn pad stays exactly
  flat, and passes stay navigable — a mountain placed inside those zones is silently squashed, which
  is why validation rejects core overlap with spawn clearings and water.
- **Suppression radius (soft, height squashed, not an error):** lake shoulder 16 m from lake edge,
  river shoulder `river_width/2 + 16 m` from centreline, ponds 7 m from pond edge, spawn damping
  2.6–14 m from `spawn_position` (legacy spawn only; `spawn_points` slots are not damped — keep
  features clear of every spawn yourself, validation only guards mountain cores + 4.8 m).
- To keep a peak at ≥ 90 % of `mountain_heights[i]`, keep its centre ≥ lake edge + 13 m, ≥ river
  centreline + 14 m, ≥ pond edge + 6 m, ≥ 14 m from the primary spawn.

### Hill profile (walkable cosine dome)

For `d < r`: `rise = h * 0.5 * (1 + cos(PI * d / r))` (0 outside, peak `h` at centre, zero slope at
the rim). Max slope `= atan(1.5708 * h / r)` at `d = r/2`. Keep `h / r <= 0.22` so the hill adds at
most ~19° on top of the rolling base and stays under `nav_agent_max_slope` (30°).

### Mountain profile (tall rocky peak, steep cliff skirt)

Per mountain `i` (`c = mountain_centers[i]`, `r = mountain_radii[i]`, `h = mountain_heights[i]`,
`core = 0.78 * r`, signed offset `d = |p - c|`, angle `a = atan2(dz, dx)`):

```
phase  = (terrain_seed % 997) * 0.013 + (i + 1) * 1.93
edge   = r * (1 + 0.07 * sin(3a + phase) + 0.04 * cos(5a - 0.7 * phase))     # wobbled footprint 0.89r..1.11r
d <= core:     rise = h * (1 - (1 - 0.46) * d / core)                        # linear rocky cone: h at centre, 0.46h at core edge
core < d < edge: v = (edge - d) / (edge - core)
                 rise = h * 0.46 * (v*v*(3 - 2v))                            # steep S-curve cliff skirt to 0 at edge
d >= edge:     rise = 0
```

- Peak rise at the centre is exactly `h`; `height_at(centre)` = local base + `h`.
- Core slope is `atan(0.692 * h / r)` (35–40° for the recommended `h/r ≈ 0.8–1.0`); the skirt is
  much steeper (typically 55–70°), well above the 30° nav slope limit.
- The **blocking core is an exact circle** of radius `blocking_radius = 0.78 * r` (only the walkable
  skirt edge wobbles), so `get_mountain_blockers` radii are exact for routing/placements.
- `snapped_height_at` and every existing water/ford/land query keep working unchanged.

## 4. TerrainShape API (pure, static, deterministic, headless)

| API | Returns |
|---|---|
| `mountain_count(def) -> int` | Usable mountain entries (parallel arrays truncated to shortest) |
| `hill_count(def) -> int` | Usable hill entries |
| `mountain_core_radius(def, index) -> float` | `mountain_radii[index] * 0.78` (impassable core radius) |
| `mountain_edge_radius(def, index, angle) -> float` | Wobbled outer footprint radius at `angle` (radians) |
| `mountain_core_distance(def, x, z) -> float` | Signed distance to nearest core edge (negative inside); `NO_MOUNTAIN_DISTANCE` (999) when none |
| `mountain_distance(def, x, z) -> float` | Signed distance to nearest footprint edge (negative inside footprint, incl. skirt); 999 when none |
| `is_mountain(def, x, z, margin := 0.0) -> bool` | **True inside the impassable core.** Intersection of the core disc with `distance <= blocking_radius - margin`: positive `margin` shrinks the blocked region, negative expands it by that clearance in metres (same sign convention as `is_water`) |
| `is_mountain_cell(def, x, z, margin := 0.0) -> bool` | True inside the full footprint (core + skirt) for mesh/preview cell shading |
| `is_terrain_blocked(def, x, z, margin := 0.0) -> bool` | Natural-terrain blocker (mountains only for now; water stays in `is_water`). Same margin semantics as `is_mountain` |
| `get_mountain_blockers(def) -> Array[Dictionary]` | `{center: Vector2, radius: float, blocking_radius: float, height: float}` per mountain |
| `hill_distance(def, x, z) -> float` | Signed distance to nearest hill footprint edge; `NO_HILL_DISTANCE` (999) when none |
| `is_hill(def, x, z, margin := 0.0) -> bool` | True inside a hill footprint (`hill_distance <= -margin`) |
| `get_slope_degrees(def, x, z, step := 0.5) -> float` | Central-difference slope magnitude in degrees `[0, 90)` |

Margin examples: unit body radius 0.75 → `TerrainShape.is_terrain_blocked(def, x, z, -0.75)` (core
grown by 0.75 m). Mirrors `TerrainShape.is_water(def, x, z, -0.25)`.

## 5. Suggested mountain / hill ranges per map size

Sizes from `MapSizePreset` (ground / playable). Counts are per whole map, mirrored across teams.

| Preset | Ground | Mountains | Mountain r / h | Hills | Hill r / h |
|---|---|---|---|---|---|
| `duel` (2P) | 72×66 | 1–3 | 5.5–8.5 / 6.0–9.0 | 1–3 | 5.0–7.0 / 1.0–1.6 |
| `four` (4P) | 90×82 | 2–4 | 6.0–10.0 / 6.5–10.0 | 2–4 | 5.5–8.0 / 1.0–1.8 |
| `six` (6P) | 110×100 | 3–5 | 7.0–11.0 / 7.0–11.0 | 3–5 | 6.0–9.0 / 1.1–2.0 |
| `eight` (8P) | 136×124 | 4–6 | 7.0–12.0 / 7.5–12.0 | 4–6 | 6.5–10.0 / 1.2–2.2 |
| `huge` | 176×162 | 5–8 | 8.0–14.0 / 8.0–14.0 | 5–8 | 7.0–12.0 / 1.2–2.4 |

Ratios: mountains `h / r` between 0.75 and 1.1 (steep core ≥ 27°, skirt ≥ 45°); mountains with
`h >= 6.0` get snow caps on their top ~25 %. Hills `h / r <= 0.22`. Keep total mountain footprint
area ≤ ~10 % of `playable_bounds` (duel: 2 peaks at r 7.5 ≈ 8 %).

## 6. Integration contract — MAP-RECOVERY (generator / archetypes)

Fields to clear/populate: `mountain_centers/radii/heights`, `hill_centers/radii/heights`
(clear them in `MapGenerator._clear_layout`; `_default_template()` inherits empty defaults).
`MapGenerator.validate_multiplayer_definition` already runs `MapDefinition.validate()`, so the hard
rules in §2 apply automatically.

**Placement clearances (checked before appending each feature):**

| Against | Minimum centre distance (recommended) | Hard validation |
|---|---|---|
| Spawn `s` | `blocking_radius + 4.8 + 5.0` (keeps full peak + pad) | `blocking_radius + 4.8` |
| Lake | `water_radius * 1.12 + 1.11*r + 16.0` (beyond shoulder) | `water_radius * 1.12 + blocking_radius + 0.5` |
| Extra pond | `extra_water_radii * 1.12 + 1.11*r + 7.0` | `... + blocking_radius + 0.5` |
| River polyline | `river_width * 0.5 + 1.11*r + 16.0` | `river_width * 0.5 + blocking_radius + 0.5` |
| Ford | `ford_radius + 5.6 + 1.11*r + 4.0` (flank pass outside ford shoulder) | `ford_radius + blocking_radius + 0.5` |
| `pass_points` | `1.11*r + 5.0` (keep ridge passes open, ≥ 8 m wide lane) | — |
| Other mountains | `1.11 * (r1 + r2) + 1.0` (avoid overlapping cores/skirts) | — |
| Forests | `forest_radius + 1.11*r + 1.0` | — |
| Resource layout entries | `1.11*r + 1.5` for every kind except `fish` | — |
| Ridges | `ridge_radius + 1.11*r + 2.0` | — |
| Ocean coast (island/sea) | inland depth `land_radii*0.94 - distance >= 1.11*r + 2.0` | `>= blocking_radius + 0.5` |

**Hills:** centre at least `10 m` from every spawn (spawn damping flattens 2.6–14 m), at least
`4 m` from resource nodes/forest centres, not inside a mountain footprint (`11.1 %` of r + 2 m), may
sit on lake/river shoulders only if the squashed rise is acceptable (check
`height_at(centre) - height_at_without_hills > 0.6 * h`). Hills are walkable and buildable; prefer
them as scenic/strategic high ground near contested resources or map flanks, never sealing a lane.

**Composition & fairness:**

- Mirror features across the playable centre (duel: `c -> 2*center - c`) or rotate by `TAU/N` around
  the centre matching the spawn ring, so every team gets identical peaks/hills; use the same
  `(r, h)` for mirrored copies. Rotate only hill/peak placement, not the wobble phase (already seeded
  per index).
- Mountains act as natural barriers/flanks: place pairs/arcs with an 8–11 m walkable flank pass
  between the footprint edge and the map edge/water/another obstacle; never wall off a spawn or all
  approaches to a resource cluster; keep the straight spawn-to-spawn lane passing beside (not
  through) peaks.
- Duel seed 317 sample that validates and renders well on the authored valley (used in QA shots):
  mountains `(-24, 22) r 8.5 h 8.6`, `(6, -6) r 7.0 h 8.2`, `(-1, 26) r 6.2 h 6.6`; hills
  `(10, 4) r 6.8 h 1.55`, `(-8, -4) r 5.8 h 1.3` (all validation rules, water shoulders, resource and
  forest clearances pass; peak rises 89–95 % of `h`).
- Archetypes: `island`/`sea` only place mountains on land discs (validated); `oasis` may use taller
  rocky mesas (h 5–8, same rules); `ponds` must respect pond clearance; `mainland` gets 1–3 mirrored
  flank peaks as above.

**Buildable-space metric / openness (follow-up in `MapOpenness`):**

- `MapOpenness.is_hard_blocked` should also return `TerrainShape.is_terrain_blocked(definition, x, y)`.
- `MapOpenness.obstacle_clearance` should `minf` with `TerrainShape.mountain_distance(definition, x, y)`.
- Hills stay open/buildable (`is_under_cover` false), optionally counted as soft cover.
- Per-preset `MapOpenness` thresholds in `test_multiplayer_map_generation.gd` must be re-baselined
  after mountains are generated (blocked fraction rises, open area drops).

**Existing tests that assume flat/gentle `test_valley` once mountains populate it:**

- `tests/unit/test_map_domain.gd::test_heights_stay_bounded_inside_playable_bounds`: add
  `+ sum(mountain_heights) + sum(hill_heights)` to `maximum_allowed`.
- `tests/unit/test_map_domain.gd::test_terrain_slopes_stay_navigable`: skip samples where
  `TerrainShape.mountain_distance(map, x, z) < 1.5` (cliff skirts intentionally exceed 30°);
  walkable ground (hills included) stays within `nav_agent_max_slope`.
- `test_map_domain.gd::test_test_valley_is_open_field`, `test_seeded_maps` / navigation tests do not
  inspect feature fields, but any generated mountains near resource nodes or fords can change
  straight-line route assumptions; re-run after populating.

## 7. Integration contract — COMBAT-TACTICS (world)

**Already live in `skirmish_world.gd` (verified, no change needed):**
`_is_mountain_blocked(x, z, radius)` calls `TerrainShape.is_terrain_blocked(definition, x, z, -maxf(radius, 0.0))`
and is used by `is_position_blocked_for_unit` (land domain), `_is_resource_position_dry`, and the
reachable-point search behind `resolve_reachable_destination`. Keep the negative-margin expansion.

**Still recommended (building placement):** `_validate_building_terrain` currently only rejects water
for land buildings. Add after the water check:

```gdscript
	# Reject mountain cores / skirts and steep slopes for every land footprint sample.
	if map_definition != null and map_definition.has_terrain_features():
		var center_slope: float = TerrainShape.get_slope_degrees(map_definition, x, z)
		if center_slope > 22.0:
			return &"invalid_terrain"
		var footprint: Vector2 = definition.footprint
		for sample: int in range(9):
			var sx: float = x
			var sz: float = z
			if sample > 0:
				var angle: float = TAU * float(sample - 1) / 8.0
				sx = x + cos(angle) * footprint.x * 0.5
				sz = z + sin(angle) * footprint.y * 0.5
			if TerrainShape.is_terrain_blocked(map_definition, sx, sz, -0.75):
				return &"invalid_terrain"
			if TerrainShape.get_slope_degrees(map_definition, sx, sz) > 22.0:
				return &"invalid_terrain"
```

Hills with the recommended `h / r <= 0.22` stay below 22° and remain buildable; steep hills or
mountain skirts are rejected.

**Route planner / detours:** treat each `TerrainShape.get_mountain_blockers(definition)` entry as a
circular obstacle with effective radius `blocking_radius + unit_radius` (exact, core is circular);
steer move-via waypoints around the circle tangent (or reuse the existing natural-obstacle detour
helper), and keep `is_terrain_blocked(def, x, z, -radius)` as the final per-step validator.
Spawn/free-spot ring searches should include `is_terrain_blocked` (the existing
`is_position_blocked_for_unit` path already covers land units; add it to any sheep/wildlife/landing
free-spot finder that only checks water). Hero third-person movement uses
`advance_towards` + bounds clamp; if it can cross a core in a single long step, clamp with
`is_terrain_blocked` or reuse `resolve_reachable_destination`.

## 8. Integration snippet — UI-POLISH (minimap / preview)

`get_mountain_blockers(definition)` gives exact world-space circles (`radius` = full footprint,
`blocking_radius` = impassable core, `height`); hills are `hill_centers/hill_radii/hill_heights`.
Project world xz through the minimap's existing world→map transform (`to_map` below is a placeholder
for the local helper):

```gdscript
func _draw_terrain_features(canvas: CanvasItem, definition: MapDefinition, to_map: Callable, scale: float) -> void:
	for blocker: Dictionary in TerrainShape.get_mountain_blockers(definition):
		var c: Vector2 = to_map.call(blocker["center"] as Vector2)
		var outer: float = float(blocker["radius"]) * scale
		var core: float = float(blocker["blocking_radius"]) * scale
		canvas.draw_circle(c, outer * 1.08, Color("#6f6a5f", 0.55))        # skirt / talus
		canvas.draw_circle(c, core, Color("#565c66", 0.95))               # impassable core
		canvas.draw_arc(c, core, 0.0, TAU, 20, Color("#33373d"), 1.5)     # cliff rim
		if float(blocker["height"]) >= 6.0:
			canvas.draw_circle(c, maxf(core * 0.34, 1.5), Color("#eef2f4", 0.95))  # snow cap
	for index: int in range(TerrainShape.hill_count(definition)):
		var hc: Vector2 = to_map.call(definition.hill_centers[index])
		var hr: float = definition.hill_radii[index] * scale
		canvas.draw_circle(hc, hr, Color("#cfe0a0", 0.28))                # soft sunlit elevation
		canvas.draw_arc(hc, hr, 0.0, TAU, 18, Color("#e6ecc6", 0.45), 1.0)
```

Also: `map_preview_model.gd` already recognises feature kind `&"mountain"` / `&"hill"` as ridge
contours; feed it `get_mountain_blockers` / `hill_centers` when a preview needs terrain features
(not edited here). Minimap fog/visibility and map-edge void are unaffected.

## 9. Presentation details (`ValleyMountains` + `TestValleyMap`)

- **Terrain grid:** feature maps render the visual terrain mesh at
  `ValleyMountains.terrain_grid_subdivisions(def) = terrain_subdivisions * 2` (e.g. 64 on duel), so
  cone peaks and steep skirts stay crisp; legacy maps keep `terrain_subdivisions` (64→32). Collision
  stays the finer trimesh (`terrain_subdivisions * 3`, water cells skipped as before).
- **Vertex colours:** `_terrain_color` / `_face_color` delegate to
  `ValleyMountains.blend_terrain_color` / `slope_tint_color` for feature maps: hills get a sunlit
  grass/earth highlight, mountains foot talus earth → banded slate rock (`#4e535c`..`#8a939d`, warm
  foot `#867a6a`) → snow cap `#eef2f4` on peaks `>= 6 m` (top ~25 %). `MountainRockShell` and
  `HillSunlitShell` replay those colours as alpha-blended vertex-colour shells lifted `0.04 m` over
  the exact terrain triangles, because the env-owned `ValleyGround` shader repaints the terrain
  surface from its own palette and ignores authored rock vertex colours (meadow and other biomes).
  Shells cast no shadows (base terrain keeps shadows) and add no physics/navigation nodes.
- **`Mountains` container** (only when `has_terrain_features()`; `presentation_only` meta, no
  collision objects): `MountainScree` (14 boulders per mountain around the cliff foot, always fully
  outside the impassable core), `MountainCrags` (6 faceted crag shards per mountain on the cone,
  snow-tinted only near the top), `HillPines` (5 pines per hill on lower shoulders, ≥ 2 m from any
  mountain footprint), `HillSunlitShell`, `MountainRockShell`. All props avoid water/fords/river
  shoulders (1.2 m), pass pinches (2.2 m), playable-bounds inset (1.4 m), spawn clearances (4.8 m),
  forest discs, resource nodes (1.8 m) and mountains. Deterministic seed `hash("bannerfall.mountains" + terrain_seed)`.
- **Default props/forests:** `TestValleyMap._prop_spot_ok` and `_is_forest_forbidden` reject spots
  inside a mountain footprint (+1.0 / +0.8 m), so legacy rocks/pines/banner/forest trees never sit
  inside a mountain core or on its cliff face.
- **Navigation:** terrain trimesh collision is kept (real shape for units/projectiles). After the
  normal bake, `ValleyMountains.strip_blocked_navigation(nav_mesh, definition)` removes any baked
  polygon whose centroid lies inside an impassable core (`is_terrain_blocked`) — 337 polygons remain
  on the QA map with 0 blocked centroids. World movement uses `TerrainShape` blockers directly, so
  nav mesh and blocker agree. Legacy maps skip the filter.

## 10. Tests — exact results

Godot 4.8 stable (`/home/a/test/Godot_v4.8-stable_linux.x86_64`), run with
`SUITES="..." godot --headless --path . --script res://tests/run_suites.gd`:

| Suite | Result |
|---|---|
| `tests/unit/test_terrain_features.gd` (new) | **7/7 PASS** — legacy bit-identical heights; peak = `height`, monotonic falloff, core/skirt slopes, determinism; blocking predicate/margins/blockers; hills walkable + slope ≤ 30°; suppression near spawn/lake; validation rejects 15 bad-array/clearance cases; finite heights/slope grid + `snapped_height_at` |
| `tests/integration/test_mountain_terrain_map.gd` (new) | **5/5 PASS** — real `TestValleyMap` rebuilt with 2 mountains + 2 hills (+ ridge pair): refined mesh matches `height_at`, core vertices ≥ shoulder thresholds, rock palette ≥ 12 slate colours, snow-cap vertices, hill top, collision trimesh climbs peak, 0 nav polygons in cores + walkable spawn/hill polygons, `Mountains` container (scree/crags/pines/shells) valid + no colliders, props/scree/pines/trees outside cores/footprints, `RidgeRocks` intact, shells hug terrain + fade at rim, legacy map builds no `Mountains` container and keeps 18 static bodies |
| `tests/unit/test_map_domain.gd` | **7/7 PASS** |
| `tests/unit/test_map_generation.gd` | **4/4 PASS**; `tests/unit/test_multiplayer_map_generation.gd` **6/6 PASS** (`suite_a` with the two new suites + `test_map_domain.gd`: 29 tests, 0 failed) |
| `tests/integration/test_map_archetypes.gd`, `tests/unit/test_environment_visuals.gd`, `tests/integration/test_seeded_maps.gd`, `tests/integration/test_map_navigation.gd` | **20/20 PASS** |
| `tools/run_content_validation.gd` | `RESULT: PASSED (0 error(s), 0 warning(s))`, 193 `.tres` scanned |
| `tests/unit/test_content_validator.gd` | **24/24 PASS** |
| `tests/unit/test_code_hygiene.gd` (run last) | **4/4 PASS** — typed public functions, size budget (`test_valley_map.gd` 992 lines, `valley_mountains.gd` 575, `terrain_shape.gd` 613, `map_definition.gd` 451), no print/TODO/FIXME/HACK |

No script errors in any run (`grep "SCRIPT ERROR"` empty). Not run: full `tests/run_tests.gd` sweep
(concurrent agents editing unrelated files), two-client multiplayer run (feature fields are pure
map data, no RPC/protocol changes).

## 11. Rendered QA shots — `/tmp/opencode/terrain_features/`

1600×900, real `skirmish_match.tscn` (seed 317, golden-hour lighting, HUD on), authored
`test_valley.tres` duplicated in-script + 3 mountains + 2 hills (see §6 sample), map rebuilt via
`TestValleyMap.rebuild_for_definition` (same mechanism as menu/seed switching). Script:
`/tmp/opencode/terrain_features/mountain_shots.gd`. Output: `VALIDATE []`, `MOUNTAINS scree=42
crags=18 pines=10`, nav polygons 337.

| Shot | Content |
|---|---|
| `01_rts_default_start.png` | Default RTS start view (camp clearing, HUD, minimap) |
| `01_rts_start_skyline.png` | RTS start pulled back: snow-capped central peak + crags right of the player camp, lake and trail |
| `02_rts_zoomed_out.png` | Zoomed-out RTS view (dist 58): three rocky peaks with crags/snow at left, centre-right and bottom, hills, lake/river |
| `03_overview_high.png` | High overview (pitch 64, dist 74) |
| `04_closeup_cliff.png` | Close-up of the central peak dome, slate/talus rock, snow cap, dark crag pinnacles |
| `05_closeup_peak.png` | Peak from the opposite side |
| `06_north_peaks_lake.png` | Three peaks + scree around the lake, snow-capped back peak, water/lake/reeds still intact |
| `07a_hill_central.png`, `07b_hill_west.png`, `07c_hill_and_peak.png` | Walkable hills: raised trail high ground, soft sunlit tint, pines, central peak behind |
| `08_low_golden_peak.png`, `09_low_golden_west.png` | Low golden-hour angles: mountain silhouette against the sky with crag rocks, snow cap, river/lake and forest wall |

Review notes: mountains read clearly at RTS zoom (dist 40–58) as grey-brown rock domes with dark
crags and white snow caps against the green valley; water, lake shore and fords are untouched; hills
read as gentle sunlit rises with extra pines. The env shader still drives the surrounding grass
pattern; rock/snow/hill tints come from the shells.

## 12. Known limitations / notes

- `ValleyGround` (env-owned) ignores authored terrain vertex colours in the live shader; the shells
  cover this for mountains/hills. If the ground shader is later changed to honour vertex colours
  (e.g. skip pattern repaint when `COLOR` is slate), the shells can be removed — tests on terrain
  vertex colours stay valid either way.
- `spawn_points` slots (multiplayer) are not covered by `spawn_damping`; only `spawn_position`
  (legacy primary spawn) has the flat clearing. Map generation must keep mountains/hills clear of
  every spawn slot (validation enforces mountain cores only).
- Mountain height is squashed (not rejected) inside lake/river/pond/spawn shoulders (§3); validated
  centres can still lose height if placed right at a shoulder edge — use the recommended clearances.
- Nav filtering removes whole polygons by centroid; a polygon straddling the core edge could keep a
  sliver inside the core, but steep skirt triangles normally prevent this and world movement uses
  `is_terrain_blocked` regardless.
- `MapOpenness` does not yet know about mountains (MAP-RECOVERY follow-up in §6).
- `MapGenerator` / archetypes / `data/maps/test_valley.tres` do not populate mountains yet
  (MAP-RECOVERY follow-up); QA shots inject a test definition in-script.
- Crag/scree/hill-pine counts are presentation-only constants (no collision, no gameplay effect).
- `test_valley_map.gd` is at 992 lines (budget 1000); future additions there should move logic into
  `valley_mountains.gd` or another helper.
