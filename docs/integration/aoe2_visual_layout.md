# AoE2-Inspired Map Pass — Implementation Layout (MAP-FINISH / MAP-DOCS)

Status: implementation-truth snapshot of the AoE2-style map pass, written by MAP-DOCS (Part 4)
on **2026-12-28 00:19–02:10 (UTC+3)**, **revised through four late changes**: tree-sizing
correction (00:37–00:58: AoE2 tile-scale trees, one tree per 1×1 tile, §8), map-edge flush
(`playable == ground`, §3.1), fish shoals + fishing boats (§6.3), and single-node gold/stone
with 1×1-tile wood stacks (§6). Reference research (AoE2 numbers, sources, decisions) lives
in [`docs/AOE2_VISUAL_REFERENCE.md`](../AOE2_VISUAL_REFERENCE.md).

Every number in this document is marked as one of:

- **Observed** — read from the working tree or dumped by the read-only probe
  `/tmp/opencode/aoe2_docs_probe.gd` (JSON snapshots: `aoe2_docs_probe.json` 00:19:33 and
  `aoe2_docs_probe2.json` 00:34:00, identical non-timing values = pre-tree-sizing;
  `aoe2_docs_probe3.json` 00:46:22 mid-edit; `aoe2_docs_probe4.json` 00:58:29, post-tree-grid;
  `aoe2_docs_probe9.json` 01:27:24, post edge/fish; **`aoe2_docs_probe10.json` 01:52:15 =
  final contract used in every table unless noted**: single-node gold/stone, 1×1-tile wood
  stacks, 98/193/382 nodes) and the capture index `/tmp/opencode/aoe2_maps/capture_index.json`
  (`generated_at` 02:00:59, final 30 shots from `aoe2_maps_capture5.log`) plus
  `/tmp/opencode/aoe2_fish_probe.json` (01:27:12, 25 rows + 50 sweep runs) and
  `/tmp/opencode/aoe2_docs_probe[0-9]*.json`.
- **Pending** — not implemented in the tree at snapshot time (owned by another part/agent).
- **Tested** — guarded by named tests that were run (exact counts in §13).

Working-tree caveat: this snapshot was taken while other agents were active. `map_resource_layout.gd`
changed at 00:29:52 (mountain-avoidance guard added; generated maps carry zero mountains, so the
probe diff is empty), `skirmish_world.gd` at 00:26, `test_valley_map.gd` 00:18,
`docs/integration/terrain_features.md` 00:27. The lead's tree-sizing correction then landed
in the working tree (00:37–00:58): `forest_model_factory.gd` + `test_content_models.gd`
(00:37–00:38), `map_biome_profile.gd` + new `map_tree_layout.gd` + `map_resource_layout.gd` +
`multiplayer_map_validator.gd` + updated tests (00:43–00:58). In parallel COMBAT-TACTICS
landed its tile-grid pass on the same 1.1 m tile (data/buildings `*.tres` normalized 00:41:49,
new `scripts/domain/construction/build_grid.gd` and `footprint_collision.gd`,
`test_build_grid.gd`, 4 new gate buildings/models). Later waves before close: fish shoals
(01:11–01:26), map-edge flush `playable == ground` (01:17–01:26, `test_valley.tres` 01:43:44),
single-node gold/stone + tile-bound wood stacks (01:43–01:52, `map_generator.gd` 01:49:41,
`test_resource_scarcity.gd` 01:52:16). **Every table and number in §3–§9 reflects the final
`aoe2_docs_probe10.json` (01:52:15) + final `capture5` shots (01:53:49–02:00:59)**;
earlier probes are named only where they are compared explicitly. Final tests: batch X
(51/51) and batch Y (multiplayer 6/6, scarcity 12/12, preview metadata 2/4 then timeout;
batch C 3/4 with one open island-six buildable failure) — see §13.

---

## 1. Files that implement the map pass

| File | Role in current pass |
|---|---|
| `scripts/domain/maps/map_biome_profile.gd` | Single source of truth: biome tree profiles (`TREE_PROFILES`, archetype overrides), base `CLEARING_RADIUS`, resource scarcity contract constants, `expected_counts`, stock bounds, contested cluster counts, compact-ocean-island clearing compression |
| `scripts/domain/maps/map_generator.gd` | Duel mainlands generator (`create_definition`), multi dispatch (`generate_for_match`), `generate_mainland`, corner river/fords/ridges/forest placement, woodline sector helpers, forest zone dicts + legacy woodline synthesis, corridor BFS, layout validation |
| `scripts/domain/maps/multiplayer_map_builder.gd` | N-player presets (4/6/8/huge): spawn ring, lake, river + 2–4 fords, optional ridge pair, biome woodlines, land connectivity flood-fill |
| `scripts/domain/maps/map_archetype_builder.gd` | Config-driven land-family builder (ponds, oasis, highlands, riverlands, twin lakes, badlands, marshlands) + island/sea builders (land discs, ponds, creeks, ridge pairs, island woodline search, sea islands + central islet) |
| `scripts/domain/maps/map_resource_layout.gd` | Deterministic shared resource placement (delegates all standing-tree placement to `MapTreeLayout`; berries, sheep, home gold/stone, wood stacks, deer/boar, contested ring clusters, fish); `TREE_SPACING = MapBiomeProfile.TILE_SIZE = 1.1 m`; returns empty on any placement failure so callers retry |
| `scripts/domain/maps/map_tree_layout.gd` (new, 00:45:06 / 00:52:50) | Deterministic 1×1-tile tree placement: tile-cell woodline shapes (8 = 4×2 block, 5, 4, 2), zone anchor search, straggler cell scan, clump anchors, per-cell terrain checks, unique `tree_cells` registry |
| `scripts/domain/maps/map_openness.gd` | Pure openness metrics (open/blocked/cover/constricted fractions, central plain, lane widths, ford width) and the new `buildable_space()` metric |
| `scripts/domain/maps/map_archetype.gd`, `map_archetype_config.gd`, `configurable_map_archetype.gd`, `map_archetype_registry.gd`, `data/maps/archetypes/*.tres` | Config-driven archetype contract (10 map types: `mainland`, `ponds`, `island`, `sea`, `oasis`, `highlands`, `riverlands`, `twin_lakes`, `badlands`, `marshlands`), metadata + preview dicts + generation params per `.tres` config (see [`map_archetypes_config.md`](map_archetypes_config.md)) |
| `scripts/infrastructure/map_type_catalog.gd` | Lazy adapter over the registry for setup screens; adds metadata accessors (`get_biome`, `get_biome_label`, `get_features`, `get_recommended_players`, `get_land_color`, `get_water_color`, `has_registry`) |
| `scripts/presentation/menus/map_preview_model.gd`, `map_preview.gd` | Pure draw-model normalisation of preview dictionaries (validates every key, supports optional metadata keys) |
| `scripts/domain/content/map_definition.gd` | Layout fields incl. archetype water, spawn points, biome, **and** TERRAIN-FEATURES `mountain_*`/`hill_*` fields + validation (landed) |
| `scripts/domain/maps/terrain_shape.gd` | Pure height field + water/pond/ocean queries + **mountain/hill height, blockers, slope** (TERRAIN-FEATURES, landed) |
| `scripts/presentation/content/forest_model_factory.gd` | Tile-scale tree species targets: heights 4.4 / 3.6 / 4.2 / 3.9 m, canopy widths 2.1 / 2.6 / 1.8 / 2.3 m, trunk/root inside the 1.1 m tile (§8) |
| `scripts/domain/construction/build_grid.gd`, `footprint_collision.gd` (COMBAT-TACTICS, 00:41) | Landed tile-grid placement helper (`TILE_SIZE = 1.1 m`, wall/gate exempt, position snapping) + square/OBB footprint collision; `data/buildings/*.tres` footprints normalized to tile multiples (40 files incl. 4 gates) |
| `scripts/presentation/menus/map_select.gd`, `game_setup.gd` | Consume catalog/registry (owned by UI-POLISH; unchanged by this snapshot's map pass) |
| `data/maps/test_valley.tres` | Authored Test Valley = `MapGenerator.create_definition(317)` with authored id/name (mainland, seed 317, meadow) |

Existing docs for neighbouring slices (not rewritten here):
`docs/integration/open_field_maps.md` (preset footprints, older numbers),
`docs/integration/map_archetypes.md` (archetype contract; its `island radius = 0.74 * half` and
`sea radius 0.36 * ring` figures predate the current `0.83` and `0.42` constants — trust this
document/current code), `docs/integration/terrain_features.md` (mountains/hills contract),
`docs/integration/aoe2_environment.md` (presentation-only AoE2 environment pass).

---

## 2. Determinism and seeds

All domain generation is pure (no nodes, no global RNG) and uses `RandomNumberGenerator` seeded
with stable string hashes:

| Path | RNG seed string | Attempts / fallback |
|---|---|---|
| Duel mainland (`create_definition`) | `bannerfall.map.<seed>.<attempt>` | `MAX_ATTEMPTS = 8`, fallback `bannerfall.map.<seed>.fallback` |
| Multi mainland (`generate_for_match` → `MultiplayerMapBuilder.try_generate`) | `bannerfall.map.multi.<seed>.<size>.<players>.<attempt>` | `MAX_ATTEMPTS = 12`, fallback `...<players>.fallback` |
| Archetypes (`MapArchetypeBuilder.generate`) | `bannerfall.archetype.<type>.<seed>.<size>.<players>.<attempt>` | `MAX_ATTEMPTS = 16`, fallback `...<players>.fallback` |
| Resource layout (`MapResourceLayout.build`) | `bannerfall.layout.<terrain_seed>.<size>.<players>.<type>` | one pass; any placement failure returns `[]` and the generator retries a new attempt salt |
| Forest themes / legacy woodline supplement | `bannerfall.forest_themes.<seed>` / `bannerfall.woodline_supplement.<seed>` | deterministic |

- Unknown/empty `map_type_id` normalises to `mainland`; unknown `size_id` normalises to `duel`;
  `player_count <= 0` = preset capacity, clamped to `2..capacity`.
- `MapGenerator.derive_seed_from_text(text)` = `hash(trimmed) & 0x7fffffff`; `random_seed()` is
  menu/UI only and never used by domain tests.
- Seed → biome (non-forced archetypes): `BIOME_ORDER[(seed * 3 + 1) % 4]` with
  `[meadow, forest, desert, swamp]` → seed 317 = meadow, 1 = meadow, 4 = forest, 3 = desert,
  2 = swamp. Forced biomes: `oasis` → desert; `marsh` → swamp, `black_forest`/`highlands` →
  forest (future archetypes, `MapBiomeProfile.default_biome`).
- Tested determinism: `test_map_generation::test_create_definition_is_deterministic_and_seed_sensitive`,
  `test_map_archetypes::test_all_archetypes_are_deterministic_and_seed_sensitive`,
  `test_multiplayer_map_generation::test_generate_for_match_is_deterministic_and_seed_sensitive`
  (layout equality, ≥ 2 differing layout aspects across seeds).

---

## 3. Size presets (observed, `map_size_preset.gd`)

| Preset | Capacity | Ground (m) | Playable (m) | Ring radius | Subdiv | Resource mult | Base clearing radius (`CLEARING_RADIUS`) | Fords (mainland) | Ponds count ponds / oasis | Contested gold / stone clusters |
|---|---:|---|---|---:|---:|---:|---:|---:|---|---|
| `duel` | 2 | **144×132** | **144×132** | 37.0 | 40 | 1.00 | 9.0 m | 2 | 2 / 2 | 1 / 1 |
| `four` | 4 | **180×164** | **180×164** | 52.0 | 48 | 1.25 | 10.5 m | 3 | 3 / 2 | 2 / 1 |
| `six` | 6 | **220×200** | **220×200** | 67.0 | 60 | 1.50 | 11.5 m | 3 | 3 / 3 | 2 / 2 |
| `eight` | 8 | **272×248** | **272×248** | 85.0 | 72 | 1.75 | 12.5 m | 4 | 4 / 3 | 3 / 2 |
| `huge` | 8 | **352×324** | **352×324** | 112.0 | 84 | 2.00 | 14.5 m | 4 | 4 / 3 | 3 / 2 |

> **2026-12-28 expansion:** every preset doubled linearly (2x width/depth, exact 4x area):
> old 72×66/90×82/110×100/136×124/176×162 → 144×132/180×164/220×200/272×248/352×324; ring
> 37/52/67/85/112; subdivisions 56/70/84/105/140; lake/river/ridge/pond radii scale 2x
> (`feature_scale = 2.0`), CLEARING_RADIUS 9.0/10.5/11.5/12.5/14.5 m, forest zones 16 trees
> (desert 8), fish budget 12+ and neutral-island woodline/fish. See
> [`map_island_expansion.md`](map_island_expansion.md) for the full expansion contract; rows
> below marked legacy baseline describe pre-expansion measurements.

`Playable (m)` equals `Ground (m)` for every preset since 01:17:24 (`playable_bounds =
Rect2(-ground/2, ground)`, no hidden terrain rim — see §3.1). `CLEARING_RADIUS` is the
tree/node-free buildable circle around each spawn on open maps; on compact ocean spawn islands
it is compressed (see §4.5). Preset `resource_multiplier` now scales **only** the contested
fish shoals (`fish_total = max(6, (players + 2) + contested)` → 6 / 10 / 13 / 17 / 18 for
duel / four / six / eight / huge; see §6.3); every other resource count is fixed per player
plus sublinear contested clusters.

---

### 3.1 Map edge & black void (landed 01:17–01:18)

User request: *"haritanın en dışında siyahlığa kadarki offseti kaldır; siyahlık haritanın
gerçek sonu olsun"* — remove the offset between the map's outer edge and the black void; the
blackness must start at the real map edge. Two coordinated changes:

1. **Map domain (MAP-FINISH, `map_size_preset.gd` 01:17:24): `playable_size == ground_size`**
   for every preset — there is no hidden 4–6 m terrain rim outside playable bounds any more.
   `playable_bounds = Rect2(-ground_size × 0.5, ground_size)`; all placement, sampling,
   openness and validation now run to the true terrain edge.
2. **Presentation (ENV-AOE2, `scripts/presentation/bounds/map_edge_void.gd` 01:18:08):
   `MapEdgeVoid` flush** — the black void mesh's inner loop sits directly on the terrain edge
   at the playable-bounds perimeter (`EDGE_SAMPLE_SPACING = 0.75 m`, `EDGE_EPSILON = 0.045 m`
   lift, margin cover rings `MARGIN_RING_STEP = 1.0 m`, `MARGIN_COVER_PAD = 0.75 m`, outer
   rings up to 3,200 m with `OUTER_RISE_SLOPE = 0.015`), hiding the backdrop and scenery
   outside bounds. With `playable_bounds == ground_size` the old ground-margin ring no longer
   covers a playable rim, so the blackness begins exactly at the terrain edge.

Old vs new bounds:

| Preset | Ground (m) | Old playable (m) | Hidden rim per side | New playable = ground (m) | Playable area change |
|---|---|---|---|---:|---:|
| `duel` (2P) | 72 × 66 | 64 × 58 | 4 m | **72 × 66** (`Rect2(-36, -33, 72, 66)`) | +28.0 % |
| `four` (4P) | 90 × 82 | 82 × 74 | 4 m | **90 × 82** | +21.6 % |
| `six` (6P) | 110 × 100 | 102 × 92 | 4 m | **110 × 100** | +17.2 % |
| `eight` (8P) | 136 × 124 | 126 × 114 | 5 m | **136 × 124** | +17.4 % |
| `huge` (8P) | 176 × 162 | 164 × 150 | 6 m | **176 × 162** | +15.9 % |
| authored `test_valley.tres` | 72 × 66 | 64 × 58 (`Rect2(-32, -29, 64, 58)`) | 4 m | **72 × 66** (`Rect2(-36, -33, 72, 66)`, regenerated by Part 1) | +28.0 % |

Observed landing state (final at 01:27:24):

- `map_size_preset.gd` (01:17:24) has `"playable_size"` equal to `"ground_size"` for all five
  presets; `tests/unit/test_map_size_presets.gd` and `test_map_domain.gd` were updated at
  01:17:33. `data/maps/test_valley.tres` was regenerated by MAP-FINISH at **01:26:10**:
  `ground_size = 144×132`, `playable_bounds = Rect2(-72, -66, 144, 132)` (±72 × ±66), no hidden rim (expanded 2026-12-28; legacy 72×66 baseline).
- Side effects handled by MAP-FINISH: river start/finish points lie on the map edge, which is
  now also the `ground_size` boundary — `MapDefinition.validate()` requires every
  `river_points` entry to be inside `ground_size`, so edge points are clamped/wobbled just
  inside the terrain edge; spawn/lake/forest/resource clearances use the larger bounds after
  an intermediate probe (01:23) where the multi-preset rows were valid while the duel
  `create_definition` path still failed (no fish/layout). Probes 01:27:24 and 01:52:15:
  **15/15 rows valid, 0 validator errors, 0 layout mismatches**; fish probe 01:27:12:
  **25/25 rows + 50/50 seed-sweep runs valid**; `MapOpenness` samples the full ground rect
  (openness/lane/buildable values in §7.2 reflect the enlarged bounds + final contract).
- `MapEdgeVoid` stays presentation-only (unshaded black, no collision), listens to
  `map_ready`, rebuilds on definition changes and re-hides out-of-bounds scenery/backdrop.
- Screenshots from ENV-AOE2's flush check: `/tmp/opencode/map_void_flush/` (01:19–01:24):
  `01_rts_wide_overview.png` (whole map small inside pure black void), corner/edge RTS views
  `02_rts_corner_nw.png` … `06_rts_corner_sw.png`, `04_rts_edge_{north,south,east,west}.png`,
  and hero third-person outward views `07_hero_north_outward.png`, `08_hero_east_outward.png`.
  Inspected `01_rts_wide_overview.png`: the terrain is surrounded immediately by pure black;
  no terrain rim or backdrop strip remains visible at distance. The `aoe2_maps/` overviews
  (re-rendered 01:27–01:31) also show the terrain diamond ending directly in black with the
  full 144×132 / 180×164 / 272×248 footprint visible (legacy 72×66 / 90×82 / 136×124 before expansion).
- Tests covering this: `tests/integration/test_map_bounds_void.gd` (world clamping at all
  edges, black unshaded void geometry surrounds the full perimeter, rebuild on definition
  change, cameras valid at edges), plus the map suites `test_map_size_presets`,
  `test_map_domain`, `test_map_generation`, `test_multiplayer_map_generation`,
  `test_map_archetypes`, `test_seeded_maps` — final run results in §13.

---

## 4. Archetype layouts (observed)

Shared format: all maps validate via `MapDefinition.validate()` + `MultiplayerMapValidator.validate()`
(probe: 15/15 rows valid, 0 validator errors, 0 layout mismatches).

### 4.1 `mainland` — Mainland Valley ("Open central plain with a lake, corner river and wide fords")

- Default archetype; biome seed-driven (seed 317: meadow). Duel delegates to
  `MapGenerator.create_definition`; N-player to `MultiplayerMapBuilder`.
- **Lake**: one disc outside the central plain. Radius = `MultiplayerMapBuilder.lake_radius_range(size, players)`:
  non-huge `4.2–5.2 m + 0.28 × (players − 2)` (duel 4.2–5.2, four 4.76–5.76, six 5.32–6.32,
  eight 5.88–6.88 m); huge keeps 5.2–6.4 m (01:20:46 change so the lake can host the fish budget
  at 2.3 m shoal spacing). Clear of spawns (duel: ≥ 7.5 m water distance; multi: lake centre ≥
  radius + 9.5 m from every spawn).
- **River**: corner-cut polyline joining two adjacent edges, width 2.6–3.2 m, legs 0.34–0.52 ×
  short side, 4 points with ±3 m midpoint jitter; minimum 0.4 × short side separation.
- **Fords**: 2 (duel) / 3 (four, six) / 4 (eight, huge), radius `FORD_RADIUS = 2.8` (6.7 m wide
  at duel, observed min ford width 5.60 m in metrics = 2 × 2.8), on the river centreline.
- **Ridges**: exactly 1 ridge pair, radius 2.6–3.2 m, height 0.55–0.75 m, pass gap 6.5–8.5 m,
  outside the central plain; 1 `pass_point` per pair.
- **Forests**: compact edge-biased woodline discs (edge band 34 % of short side), radii
  `home 3.9–4.5 / side 3.8–4.3` × biome `zone_radius_scale`, clamped to 3.81–4.78 m; count per
  spawn = biome `zones` (3 for meadow/forest/swamp, 1 for desert).
- **Fish**: lake shoals `6 / 10 / 13 / 17 / 18` (duel/four/six/eight/huge; see §6.3).
- Observed seed 317 (probe 01:27:24): lake radius 4.23 m (duel) / 5.38 m (four) / 6.62 m
  (eight); river width 2.67 / 2.93 / 2.61 m; lake fish 6 / 10 / 17; 6 / 12 / 24 zones.

### 4.2 `ponds` — Ponds Plain ("Wide meadow dotted with ponds and an optional corner creek")

- Biome seed-driven (meadow at seed 317). No main lake, no ocean.
- **Ponds**: 2 (duel) / 3 (four) / 3 (six) / 4 (eight, huge), radius 2.8–3.8 m, outside the
  central plain (`plain_radius + radius + 0.6`), ≥ radius + 5.5 m from every spawn, inter-pond
  gap ≥ 1.6 m.
- **Creek**: optional corner creek (width 2.0–2.4 m) with 2 fords at 32 % / 68 % length — only
  for **non-duel** maps and only if a spot fits (`_try_place_creek`); observed (probe 01:27):
  duel 0 fords, four/eight 2 fords (widths 2.30 / 2.13 m).
- **Ridges**: best-effort 1 pair (same limits as mainland; falls back to none when no spot fits);
  observed 2 ridges (1 pair) at seed 317 for all three sizes.
- **Forests**: same biome woodline rule as mainland (3 zones/spawn for meadow/forest/swamp).
- **Fish**: in ponds (6 / 10 / 17 observed for duel/four/eight; never the creek), see §6.3.

### 4.3 `oasis` — Desert Oasis ("Dry desert plain with oasis ponds and sparse scrub")

- **Forced biome `desert`**, no main lake, no ocean, **no creek**.
- **Ponds**: 2 (duel, four) / 3 (six, eight, huge), radius 2.8–4.0 m, same spacing rules as ponds.
- **Ridges**: best-effort pair (observed 1 pair in all seed-317 sizes).
- **Forests**: 1 "oasis clump" per spawn × 8 trees + 3 stragglers + 2-tree near-water clump =
  **13 trees/player** (observed zones: 2 / 4 / 8 for duel / four / eight).
- **Fish**: ponds (6 / 10 / 17 observed for duel/four/eight), see §6.3.
- Observed node totals (seed 317, probe 01:52:15): duel 70, four 137, eight 270 (vs 98 / 193 /
  382 for mainland/ponds/island/sea meadow).

### 4.4 `island` — Island ("One large island inside an ocean ring, land-connected")

- Biome seed-driven. Ocean = everything outside `land_centers` discs.
- **Land**: exactly 1 disc, radius `0.83 × min(playable half-extents)`. Observed seed 317
  (expanded playable = ground 144×132 / 180×164 / 272×248; legacy 72×66 / 90×82 / 136×124): island main radius preset 54 / 45 / 70 m (duel/four/eight), neutral satellite 26 / 28 m. `land_elevation = 0.35` (plateau top =
  `water_level + 0.35`), seabed to `water_level - water_depth`.
- **Spawns**: on a ring at `0.52 × land_radius`, jittered ±6 % angle / ±4 % radius, ≥ 8.4 m
  apart, ≥ 4.0 m inland from the coast.
- **Ridges**: best-effort pair, optional (observed in probe 01:27: 1 pair on duel/four/eight;
  earlier probes had 0 pairs on duel).
- **Forests**: per spawn `zone_count` discs (radius 3.85–4.05 × `zone_radius_scale`) on the
  coastal band, preferred direction = radial outward + woodline sector offsets
  (`woodline_sector_offsets(N)`), distance band `radius + C + 0.2 … min(C + radius + 8.0, land_radius - 1.5)`,
  found by deterministic polar best-candidate search (`_find_island_zone`).
- **Connectivity**: all spawns land-connected (`_spawns_connected` required).
- **Fish**: ocean fish (outside the island).
- Observed (probe 01:27): ocean blocks 0.493–0.501 of playable area; open area 0.410–0.431.

### 4.5 `sea` — Sea Archipelago ("Size-scaled archipelago of large settlement islands, naval crossings")

> **2026-12-28 expansion:** island count is fixed by size preset (sea: duel 2, four 4, six 6,
> eight 8, huge 9 = 8 primary + 1 central; island: 1/2/3/4/5 including neutral satellites), never
> by player count. Spawn-capable islands are large (r 30/31/30/31/40 m) and every neutral island
> carries a woodline, fish shoal and contested-resource preference. The legacy islet description
> below is superseded; see [`map_island_expansion.md`](map_island_expansion.md).

- Biome seed-driven. No main lake, no river, no fords, no ridges (0 pairs).
- **Spawn islands**: one island per spawn centred on the spawn, radius
  `clamp(ring_radius × 0.42, 13.0, 18.5)` further clamped by edge room `/ 1.095` and half the
  closest spawn pair distance minus channel `1.3 m`. Observed seed 317: 13.0 m (duel, four),
  13.14 m (eight).
- **Central island**: added when `ring_radius − spawn_radius − 3.0 ≥ 4.8`; radius
  `min(room − 0.8, 9.0, …)` and ≥ 3.5 m. Observed (probe 01:27): duel 2 islands (central room
  too small), four 5 islands (4 × 13.0 m + 1 central 8.53 m), eight 9 islands (8 × 13.14 m +
  1 central 9.0 m).
- **Spawns & clearing**: spawn sits at the island centre; compact ocean spawn islands compress
  the home clearing: `reach = −ocean_distance − 1.5`; `effective_clearing = clamp(reach × 0.40, 3.8, min(C, 4.8))`.
  Observed effective clearing radius 4.60 m (duel) / 4.31 m (four, eight) — the binding value in
  `buildable_space().min_clearing_radius`.
- **Forests**: per spawn `zone_count` discs of radius `3.85 m` clustered on one coastal arc
  (offsets 0, ±1.26 rad from the outward direction), distance band
  `max(6.0, radius + 2.2) … island_radius × 0.99 − 4.7`; with `SEA_CLUMP_SIZE_CAP = 2` and
  `ARCHETYPE_MAX_EXTRA_CLUMPS[sea] = 1`.
- **Connectivity**: **naval only** — no land path between islands; `_spawns_connected` is
  intentionally false; any land-connectivity validator branch is skipped for ocean maps.
- **Contested clusters**: staked on islands *before* home resources on ocean maps
  (`_place_sea_contested`: spawn islands first, then the central island).
- **Fish**: ocean shoals (6 / 10 / 17 observed for duel/four/eight), see §6.3.
- Observed ocean coverage (probe 01:27): blocked 0.678–0.772; open area 0.168–0.248.

---

## 5. Biome tree densities (observed)

`TREE_PROFILES` in `map_biome_profile.gd`; trees/player = `zones × trees_per_zone + stragglers +
sum(extra_clumps)`.

| Biome | Zones | Trees/zone | `zone_radius_scale` | Stragglers | Extra clumps (mainland) | Near water | Trees/player mainland | island | sea |
|---|---:|---:|---:|---:|---|---:|---:|---:|---:|
| `desert` | 1 | 8 | 0.96 | 3 | `[2]` | yes | **13** | 13 | 13 |
| `meadow` | 3 | 8 | 1.00 | 3 | `[]` | no | **27** | 27 | 27 |
| `forest` | 3 | 8 | 1.10 | 2 | `[5, 5, 5, 5]` | no | **46** | 30 | 28 |
| `swamp` | 3 | 8 | 1.05 | 2 | `[4, 4, 4, 4, 4, 4]` | yes (mainland/swamp; water-biased on ponds/oasis/marsh) | **50** | 30 | 28 |

- Archetype overrides: `ARCHETYPE_MAX_EXTRA_CLUMPS = {sea: 1, island: 1}`;
  `SEA_CLUMP_SIZE_CAP = 2`; `ISLAND_CLUMP_SIZE_CAP = 4`; `WATER_BIASED_ARCHETYPES = [ponds, oasis, marsh]`.
- Ordering invariant `desert ≪ meadow < forest ≤ swamp` holds for every archetype.
- Woods scatter (tile-grid layout, observed 00:58): each zone woodline is a compact **4×2-tile
  block** of 8 trees on the 1.1 m lattice (4.4 × 2.2 m; alternate zones rotated 90° → 2×4),
  fully inside the zone disc; stragglers sit on free 1×1 tile cells 1.8–4.8 m beyond the
  clearing rim; extra clumps are 1×2 (size 2), 2×2 (size 4) or 3+2 (size 5) tile shapes
  3.4–8.6 m out (plus 2.4 m fallback), water-biased when `near_water`. See §8.2.
- Tree species rotation: primary/secondary/accent sequence from zone theme; tree node amounts
  `SPECIES_AMOUNTS`: pine 150–180, oak 180–210, birch 130–155, maple 160–190.

---

## 6. Resource scarcity contract (observed 01:52:15)

Constants (`MapBiomeProfile`, final state after the user request *"taş ve altın kaynaklarının
değerini arttırıp grup yerine tekil şekilde çıkmasını sağla; wood stack tile boyutunu ağaçla
aynı yap"*): gold and stone spawn as **single high-value nodes** (one home gold node + one
home stone node per player, plus single contested neutral nodes on the mid-map ring); wood
stacks sit on **unique 1×1 tile cells** like trees.

| Kind | Nodes per cluster | Amount per node | Per player (expected) | Placement band (offset beyond effective clearing radius) |
|---|---|---|---|---|
| Home gold | **1** (single node) | **1,500–1,800** | 1,500–1,800 | 3.0–5.2 (sideways biased `inward ± 0.9–1.5 rad`) |
| Home stone | **1** (single node) | **950–1,250** | 950–1,250 | 2.9–4.8 (opposite side bias) |
| Berries | 6 (one patch, hexagon side 2.26 m) | 320–380 | 1,920–2,280 | 3.7–5.6, biased inward ± 0.85 rad |
| Sheep (near) | 3 (cluster) | 110 | 330 | 3.1–4.2 |
| Sheep (far) | 1 (single) | 110 | 110 | 6.6–8.6 |
| Boar | 1 (single) | 200 | 200 | 5.0–8.6 (woodline bias 50 % of the time) |
| Deer | 3 (herd) | 150 | 450 | 6.2–8.8, inward ± 1.1 rad |
| Wood stacks | 2 (single each) | 110–140 | 220–280 | 2.6–4.8 beyond clearing; **snapped to unique 1×1 tile cells**, ≥ 1.1 m from trees/stacks, ≥ 2.0 m from every other node |
| Trees | biome-dependent (13–50) | species 130–210 | biome wood stock | compact 4×2 / 2×4 tile blocks + straggler/clump tile shapes on the 1.1 m lattice |
| Contested gold | **1 per cluster** (single node) | **1,300–1,700** | shared | mid-map ring at `ring_radius × 0.5` (fallback factors 0.75–1.25, then 0.3–1.55) |
| Contested stone | **1 per cluster** (single node) | **750–1,000** | shared | same ring |
| Fish | 1 per shoal (home + contested) | 400 | shared | water bodies (lake / ponds / ocean), see §6.3 |

Wood stack model (COMBAT/presentation, `placeholder_model_factory.gd` 01:43:59):
`WoodResourceModel` is fitted to one 1×1 tile — `WOOD_STACK_FIT_EXTENT = 1.06 m` wide/deep,
`WOOD_STACK_FIT_HEIGHT = 0.72 m`, outer root at unit scale with artwork under `Layout`.

Depletion / regrowth (world side, observed + Part 2 test): gold, stone, trees, wood stacks,
sheep, boar, deer and fish have **zero** regrow seconds (`HarvestState.get_regrow_seconds(kind) == 0.0`);
a felled tree turns into a logs node with the species wood yield and never respawns.
**Berry bushes alone regrow after `HarvestState.REGROW_SECONDS = 45.0 s`** (forage-patch
exception asserted by `test_resource_scarcity.gd`). Layout placement itself is static.
The earlier 3-node gold piles (400–480 each) and 2-node stone piles (260–320 each) are
superseded; total home stock is similar in magnitude (home gold 1,500–1,800 vs 1,200–1,440
before; home stone 950–1,250 vs 520–640) but concentrated in one node each so the resource
reads as a single landmark and depletes in one place.

### 6.1 Per-player-count counts (expected, observed in probe 01:52:15)

| Players | Contested gold nodes | Contested stone nodes | Gold nodes total | Stone nodes total | Gold stock bounds | Stone stock bounds | Berries / sheep / boar / deer / wood stacks | Fish (size preset) |
|---:|---:|---:|---:|---:|---|---|---|---|
| 2 | 1 | 1 | 3 | 3 | 4,300–5,300 | 2,650–3,500 | 12 / 8 / 2 / 6 / 4 | 6 (duel) |
| 4 | 2 | 1 | 6 | 5 | 8,600–10,600 | 4,550–6,000 | 24 / 16 / 4 / 12 / 8 | 10 (four) |
| 6 | 2 | 2 | 8 | 8 | 11,600–14,200 | 7,200–9,500 | 36 / 24 / 6 / 18 / 12 | 13 (six) |
| 8 | 3 | 2 | 11 | 10 | 15,900–19,500 | 9,100–12,000 | 48 / 32 / 8 / 24 / 16 | 17 (eight) / 18 (huge) |

Formulas: `contested_gold_clusters(p) = 1 + (p−1)//3`; `contested_stone_clusters(p) = 1 + (p−1)//5`;
`gold_nodes = p × GOLD_HOME_CLUSTER(1) + contested_gold_clusters(p) × CONTESTED_GOLD_CLUSTER(1)`;
`gold_stock_bounds = home_nodes × (1,500..1,800) + contested_nodes × (1,300..1,700)`;
`stone_stock_bounds = home_nodes × (950..1,250) + contested_nodes × (750..1,000)`.
Stone stock < gold stock holds for every required layout (`test_resource_scarcity`).
Home stones are now **richer than home gold nodes are risky** — stone stock bounds start at
2,650 on duel, still far below gold 4,300–5,300.

### 6.2 Seed 317 matrix — 5 archetypes × duel/four/eight, full capacity (observed 01:52:15)

`nodes` = placed / expected (all equal). Meat = berry/sheep/boar/deer counts. `Gold`/`Stone`
columns are node counts (now single nodes). Gold/stone stock = actual integer sum from node
amounts, bounds in parentheses.

| Type | Size | P | Biome | Nodes | Zones | Trees | Wood | Gold | Stone | Berry/Sheep/Boar/Deer | Fish | Gold stock | Stone stock |
|---|---|---:|---|---:|---:|---:|---:|---:|---:|---|---:|---|---|
| mainland | duel | 2 | meadow | 98 | 6 | 54 | 4 | 3 | 3 | 12/8/2/6 | 6 | 4670 (4300–5300) | 2803 (2650–3500) |
| mainland | four | 4 | meadow | 193 | 12 | 108 | 8 | 6 | 5 | 24/16/4/12 | 10 | 9465 (8600–10600) | 5155 (4550–6000) |
| mainland | eight | 8 | meadow | 382 | 24 | 216 | 16 | 11 | 10 | 48/32/8/24 | 17 | 17758 (15900–19500) | 10305 (9100–12000) |
| ponds | duel | 2 | meadow | 98 | 6 | 54 | 4 | 3 | 3 | 12/8/2/6 | 6 | 4569 (4300–5300) | 2980 (2650–3500) |
| ponds | four | 4 | meadow | 193 | 12 | 108 | 8 | 6 | 5 | 24/16/4/12 | 10 | 9340 (8600–10600) | 5530 (4550–6000) |
| ponds | eight | 8 | meadow | 382 | 24 | 216 | 16 | 11 | 10 | 48/32/8/24 | 17 | 17654 (15900–19500) | 10558 (9100–12000) |
| island | duel | 2 | meadow | 98 | 6 | 54 | 4 | 3 | 3 | 12/8/2/6 | 6 | 4606 (4300–5300) | 3142 (2650–3500) |
| island | four | 4 | meadow | 193 | 12 | 108 | 8 | 6 | 5 | 24/16/4/12 | 10 | 9900 (8600–10600) | 5134 (4550–6000) |
| island | eight | 8 | meadow | 382 | 24 | 216 | 16 | 11 | 10 | 48/32/8/24 | 17 | 17899 (15900–19500) | 10128 (9100–12000) |
| sea | duel | 2 | meadow | 98 | 6 | 54 | 4 | 3 | 3 | 12/8/2/6 | 6 | 4902 (4300–5300) | 2985 (2650–3500) |
| sea | four | 4 | meadow | 193 | 12 | 108 | 8 | 6 | 5 | 24/16/4/12 | 10 | 9322 (8600–10600) | 5206 (4550–6000) |
| sea | eight | 8 | meadow | 382 | 24 | 216 | 16 | 11 | 10 | 48/32/8/24 | 17 | 17597 (15900–19500) | 10291 (9100–12000) |
| oasis | duel | 2 | desert | 70 | 2 | 26 | 4 | 3 | 3 | 12/8/2/6 | 6 | 4797 (4300–5300) | 2930 (2650–3500) |
| oasis | four | 4 | desert | 137 | 4 | 52 | 8 | 6 | 5 | 24/16/4/12 | 10 | 9929 (8600–10600) | 5599 (4550–6000) |
| oasis | eight | 8 | desert | 270 | 8 | 104 | 16 | 11 | 10 | 48/32/8/24 | 17 | 17688 (15900–19500) | 10797 (9100–12000) |
Actual gold/stone stock is the integer sum of rolled single-node amounts (probe 01:52:15;
e.g. mainland duel 4,670 gold within 4,300–5,300 and 2,803 stone within 2,650–3,500) while
totals and bounds hold. Wood stock (wood stack + tree nodes) and food stock
(berry+sheep+boar+deer+fish) for seed 317 (probe 01:52): mainland duel 9,403 wood / 8,861 food;
mainland four 18,844 / 16,713; mainland eight 37,482 / 32,421; oasis duel 4,502 / 8,881; oasis
four 9,297 / 16,859; oasis eight 18,844 / 32,397; sea eight 37,485 / 32,270; ponds eight
37,316 / 32,355; island eight 37,736 / 32,267 (non-oasis archetypes within ±1 % of mainland).

`MapGenerator.NODE_TOTAL = 98` is the meadow duel total (107 before the single-node change,
104 before fish grew); authored `data/maps/test_valley.tres` (regenerated by MAP-FINISH at
01:43:44: 72×66 ground = playable, `Rect2(-36, -33, 72, 66)`) matches the seed-317 duel
definition. Probe history: 00:19/00:34 (pre-tree-grid), 00:58 (tile-grid trees), 01:27 (edge
flush + fish budget), **01:52:15 (single-node gold/stone + tile-bound wood stacks = current)**.

---

## 6.3 Fish & fishing boats (landed 01:11–01:23)

User request: *"denizlerde ve göllerde balıkçı teknesi ile tutulabilen balıklar olsun"* —
fish catchable with fishing boats in seas and lakes. MAP-FINISH owns the shoal layout
(`map_fish_layout.gd`, new 01:14:14, updated 01:22:29; `map_biome_profile.gd` fish budget),
COMBAT-TACTICS owns the fishing-boat Dock/training/naval movement/gather/delivery loop.

### Budget formula (`MapBiomeProfile`, observed 01:22)

| Constant / function | Value |
|---|---|
| `FISH_AMOUNT` | 400 food per shoal node (unchanged) |
| `FISH_HOME_BONUS` / `FISH_CONTESTED_BASE` / `FISH_MIN_TOTAL` | 2 / 2 / 6 |
| `fish_home_shoals(players)` | `players + 2` (one home shoal per spawn on its dockable water side + 2 shared home-water shoals) |
| `fish_contested_shoals(players, mult)` | `max(1, ceil((2 + (players−1)//3) × resource_multiplier − 0.0001))` (central/strategic water) |
| `fish_total(players, mult)` | `max(6, home + contested)` — **2p duel 6, 4p four 10, 6p six 13, 8p eight 17, 8p huge 18** |
| `fish_budget(definition)` | `max(1, min(fish_total, fish_capacity(definition)))` — capped by real navigable-water capacity; 0 when the map has no water |
| `fish_capacity(definition)` | ocean → `OCEAN_FISH_CAPACITY = 999` (uncapped); else sum of lake/pond ring-packing capacity (`fish_ring_capacity(radius × FISH_WOBBLE_MIN(0.89) − (0.75 + 0.05))`, rings 2.3 m apart) |

Note: the code comment in `map_biome_profile.gd` says "4p four 9", but the formula and the
probe both give **10** (home 6 + contested `ceil(3 × 1.25) = 4`); the comment is stale by 1.

Per-preset, full capacity (formula; observed probe values in §6.2 / probe JSON):

| Preset | Players | Multiplier | Home shoals | Contested shoals | Total budget | Observed placed (probe 01:27:24) |
|---|---:|---:|---:|---:|---:|---:|
| duel | 2 | 1.00 | 4 | 2 | **6** | 6 |
| four | 4 | 1.25 | 6 | 4 | **10** | 10 |
| six | 6 | 1.50 | 8 | 5 | **13** | 13 |
| eight | 8 | 1.75 | 10 | 7 | **17** | 17 |
| huge | 8 | 2.00 | 10 | 8 | **18** | 18 |

Fish are now a large share of the node budget: final totals (probe 01:52:15, single-node
gold/stone) are meadow duel **98** nodes, four **193**, eight **382**; oasis duel **70**,
four **137**, eight **270**; `MapGenerator.NODE_TOTAL = 98` (meadow duel). Fish counts:
6 / 10 / 13 / 17 / 18 for duel / four / six / eight / huge.

### Placement rules (`scripts/domain/maps/map_fish_layout.gd`, observed)

- Every authored water body gets at least one shoal where it can host navigable water:
  **mainland** → lake; **ponds / oasis** → ponds; **island / sea** → ocean around the
  islands (+ central islet waters). **Rivers never hold fish** (`TerrainShape.is_river`
  excluded).
- Roles recorded per layout entry: `role = &"home"` or `&"contested"` and `spawn` = home slot
  index (`-1` for shared/contested shoals).
  - **Home**: one shoal per spawn on the spawn-facing side of the lake / nearest pond /
    off its island coast (dockable shore), plus 2 shared home-water shoals (lake mid-ring /
    pond nearest spawns / ocean flanks near dockable coast).
  - **Contested**: central or strategic water (lake centre ring, ocean central/ring water,
    pond with largest capacity/remaining budget), sublinear in player count and scaled by
    the preset resource multiplier.
- A shoal position must pass: inside `playable_bounds.grow(-3.0)`, `is_naval_water(def, x, y,
  0.75)` (0.75 m navigable-water margin), not river, not mountain-blocked
  (`is_terrain_blocked`), ≥ `NODE_SPACING` (2.0 m) from land nodes and trees, ≥
  `FISH_SPACING` (2.3 m) from other shoals, and on water connected to a **dockable shore**
  (Part 1's validation probe checks shore reach within 5 m; lake 0.45 m scan step, ocean
  1.1 m step, deterministic row-major scans + lowest-score pick).
- Placement order in `MapResourceLayout.build`: trees → stragglers → (contested on ocean
  first) → berries → sheep → home piles → wood stacks → deer/boar → contested (non-ocean) →
  extra clumps → **fish last** (`MapFishLayout.place_fish` replaces the old `_place_fish`).
- Validator: fish must sit in navigable still water, never rivers, inside bounds inset 1.2 m;
  count must equal `expected_counts.fish`.

### Archetype water coverage (seed 317, full capacity)

| Archetype | Water bodies | Fish shoals (duel / four / eight) | Notes |
|---|---|---|---|
| mainland | 1 lake (no fish in river) | 6 / 10 / 17 | home shoals on the spawn-facing lake side, contested in lake centre |
| ponds | 2 / 3 / 4 ponds (+ creek on non-duel; creek excluded) | 6 / 10 / 17 | home shoal in nearest pond per spawn, shared/contested fill remaining pond capacity |
| oasis | 2 / 2 / 3 ponds | 6 / 10 / 17 | same as ponds, desert biome |
| island | ocean ring around 1 island | 6 / 10 / 17 | home shoals just off the coast near each spawn, contested in open ocean |
| sea | ocean around N spawn islands (+ central islet) | 6 / 10 / 17 | home shoal off each spawn island coast, shared/contested in flanks/central channels |

### Catch flow (COMBAT-TACTICS, observed in tree / external log)

- `data/buildings/dock.tres` (`requires_water = true`, footprint 3.3×2.2 = 3×2 tiles) trains
  `unit.fishing_boat` (first entry in `trains`, cost 50 wood, pop 1, `gather_rate = 0.8` in
  `data/units/fishing_boat.tres`) alongside the warships; Dock placement is validated on all
  water types (lake/ocean/pond).
- Fishing boat: naval worker that travels on naval water to fish shoals, gathers food and
  delivers to a Dock; `test_fishing_world.gd` (COMBAT-TACTICS, 6 tests) seen passing 6/6 in
  `/tmp/opencode/fishing_test.log` (01:17–01:22): `test_fish_shoals_exist_in_lake_ocean_and_pond_water`,
  `test_dock_shore_placement_validation_on_all_water_types`, `test_fishing_full_loop_on_lake`,
  `test_fishing_full_loop_on_ocean_maps`, `test_fishing_full_loop_on_ponds_and_oasis`,
  `test_naval_route_around_island_and_disconnected_pond_guard`. (External log, not re-run by
  MAP-DOCS; `test_skirmish_naval.gd` is the pre-existing naval suite owned by COMBAT.)
- Layout-side tests: `test_resource_scarcity.gd` (fish counts/positions within navigable
  water, spacing, expected totals), `test_map_archetypes.gd::test_spawns_and_resources_respect_land_and_water`
  (fish in naval water, never river), `test_multiplayer_map_generation.gd` (fish count =
  `expected_counts`).

Limitations (fish):

- Sea islets are cramped: capacity capping (`fish_budget`) exists so small ponds/islets
  never demand more shoals than navigable water can space at 2.3 m; if the cap binds on a
  layout, total fish can be below the table budget (the probe shows the cap not binding at
  seed 317 full capacity; low-water custom maps are capped).
- Full-capacity `six` (13) and `huge` (18) values were confirmed by the 01:27:12 fish probe
  (25/25 archetype × preset rows valid, fish placed == budget for every row; 50/50 extra
  seed-sweep runs with seeds 1 and 317 also matched). Non-capacity player counts use the same
  formula and are covered by Part 2 tests rather than this probe.
- Fishing-boat balance/pathing is COMBAT-TACTICS territory; MAP-DOCS only verified the test
  log and the presence of Dock → Fishing Boat data.

---

## 7. Buildable-space metric and openness (observed)

### 7.1 `MapOpenness.buildable_space(definition, layout = [])`

Constants (`map_openness.gd`):

| Constant | Value | Meaning |
|---|---:|---|
| `BUILDABLE_FOOTPRINT_HALF` | 1.1 m | House probe (2.2×2.2 m) |
| `STRUCTURE_FOOTPRINT_HALF` | 1.65 m | Production probe (3.3×3.3 m) |
| `LARGE_FOOTPRINT_HALF` | 2.2 m | Town Center probe (4.4×4.4 m) |
| `BUILDING_OBSTACLE_MARGIN` | 0.25 m | hard-obstacle clearance beyond footprint diagonal |
| `BUILDING_NODE_CLEARANCE` | 0.8 m | extra reach around non-fish resource nodes |
| `BUILDABLE_NODE_GRID` | 4.0 m | spatial hash cell for node queries |
| `CLEARING_SAMPLE_STEP` / `CLEARING_SLOT_STEP` | 1.1 / 1.3 m | base-clearing sample grid / slot inset |
| `CENTRAL_PLAIN_FRACTION` | 0.16 | central plain radius = 16 % of short playable side |
| `OPEN_SAMPLE_TARGET` / `MIN_SAMPLE_STEP` | 52 / 1.25 m | whole-map sample grid density |
| `LANE_STEP` / `LANE_BOUNDS_INSET` | 2.0 / 1.0 m | maximin lane-width grid |
| `CONSTRICTED_CLEARANCE` | 2.5 m | open cell counts as constricted below this clearance |

`is_site_buildable(def, layout, center, half_extent, node_grid)` accepts a square footprint
when it stays inside `playable_bounds.grow(-(half_extent + 0.4))`, clears water / river (not on a
ford) / ridge hills (sample fallback when centre clearance < diagonal + 0.25), and has no
non-fish resource node within `half_extent + 0.8` on either axis. Forest canopies are not
blocked as discs — the tree nodes themselves block, so pockets inside the woodline halo count as
buildable. Note: the probe footprints (2.2 / 3.3 / 4.4 m) **now equal the landed tile-grid
`.tres` values** (House 2.2, 3×3 buildings 3.3, Town Center 4.4; normalized by
COMBAT-TACTICS at 00:41:49 together with `BuildGrid.TILE_SIZE = 1.1 m`). `MapOpenness.is_site_buildable`
still checks resource nodes / water / ridges only; mountain cores/skirts are not yet part of
the buildable predicate (pending MAP-MOUNTAINS + world placement).

Report keys: `clearing_radii`, `clearing_open_fractions`, `min_clearing_radius`,
`min_clearing_open_fraction`, `clearing_build_slots`, `min_clearing_build_slots`,
`buildable_area_fraction` (house probe), `structure_buildable_area_fraction`,
`large_buildable_area_fraction`, `center_buildable_fraction` (production probe inside central
plain).

### 7.2 Observed metrics — seed 317, full capacity (probe 01:52:15)

Columns: base-clearing radius `R` (effective, m) · worst clearing open fraction (house probe) ·
per-spawn 3.3 m build slots inside `R − 1.3` · whole-map fractions house / production / TC ·
central-plain production-buildable fraction; then `MapOpenness.metrics`: open area, blocked,
cover, constricted, forest coverage, min spawn-lane width, min ford width.

| Type | Size | Biome | R | Clearing open | Build slots | Buildable area H/P/TC | Center P | Open | Blocked | Cover | Constr. | Forest cov. | Lane | Ford |
|---|---|---:|---:|---:|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| mainland | duel | meadow | 7.00 | 0.98 | [89, 89] | 0.721 / 0.631 / 0.535 | 0.907 | 0.890 | 0.031 | 0.079 | 0.136 | 0.066 | 8.12 | 5.60 |
| mainland | four | meadow | 8.50 | 0.99 | [137, 137, 137, 137] | 0.692 / 0.597 / 0.466 | 0.472 | 0.878 | 0.027 | 0.094 | 0.143 | 0.086 | 17.30 | 5.60 |
| mainland | eight | meadow | 10.50 | 0.96 | [216, 221, 221, 221, 221, 221, 221, 219] | 0.745 / 0.687 / 0.600 | 0.933 | 0.901 | 0.018 | 0.081 | 0.121 | 0.077 | 14.07 | 5.60 |
| ponds | duel | meadow | 7.00 | 0.84 | [89, 72] | 0.755 / 0.669 / 0.568 | 0.352 | 0.910 | 0.012 | 0.077 | 0.149 | 0.067 | 7.75 | 0.00 |
| ponds | four | meadow | 8.50 | 0.90 | [125, 135, 130, 130] | 0.695 / 0.585 / 0.476 | 0.528 | 0.885 | 0.028 | 0.087 | 0.167 | 0.083 | 12.66 | 5.60 |
| ponds | eight | meadow | 10.50 | 0.88 | [221, 212, 221, 221, 221, 195, 221, 221] | 0.740 / 0.680 / 0.596 | 0.944 | 0.904 | 0.017 | 0.079 | 0.130 | 0.073 | 14.92 | 5.60 |
| island | duel | meadow | 7.00 | 0.98 | [86, 89] | 0.281 / 0.223 / 0.170 | 0.236 | 0.431 | 0.493 | 0.076 | 0.177 | 0.062 | 14.26 | 0.00 |
| island | four | meadow | 8.50 | 0.84 | [116, 137, 137, 136] | 0.276 / 0.216 / 0.167 | 0.317 | 0.410 | 0.501 | 0.088 | 0.154 | 0.079 | 12.16 | 0.00 |
| island | eight | meadow | 10.50 | 0.88 | [214, 217, 219, 217, 216, 218, 215, 192] | 0.316 / 0.268 / 0.219 | 0.256 | 0.427 | 0.500 | 0.073 | 0.155 | 0.070 | 12.23 | 0.00 |
| sea | duel | meadow | 4.60 | 0.89 | [28, 28] | 0.061 / 0.034 / 0.021 | 0.005 | 0.168 | 0.772 | 0.060 | 0.115 | 0.059 | 0.00 | 0.00 |
| sea | four | meadow | 4.31 | 0.84 | [28, 37, 20, 28] | 0.106 / 0.059 / 0.031 | 0.200 | 0.248 | 0.678 | 0.075 | 0.163 | 0.076 | 0.00 | 0.00 |
| sea | eight | meadow | 4.31 | 0.84 | [28, 31, 19, 28, 26, 21, 30, 21] | 0.091 / 0.048 / 0.029 | 0.100 | 0.207 | 0.726 | 0.067 | 0.139 | 0.066 | 0.00 | 0.00 |
| oasis | duel | desert | 7.00 | 0.99 | [89, 89] | 0.764 / 0.682 / 0.561 | 0.346 | 0.951 | 0.016 | 0.033 | 0.099 | 0.021 | 16.72 | 0.00 |
| oasis | four | desert | 8.50 | 0.99 | [137, 137, 137, 137] | 0.745 / 0.664 / 0.538 | 0.483 | 0.954 | 0.011 | 0.035 | 0.083 | 0.028 | 18.01 | 0.00 |
| oasis | eight | desert | 10.50 | 0.84 | [221, 221, 221, 221, 211, 190, 221, 181] | 0.792 / 0.726 / 0.658 | 0.956 | 0.963 | 0.007 | 0.030 | 0.062 | 0.026 | 12.01 | 0.00 |

Reading the table (values from **probe 01:52:15**, final contract: playable = ground bounds,
1×1 tile-grid trees + tile-bound wood stacks, single-node gold/stone, fish 6/10/17 for
duel/four/eight; earlier probes 00:34 / 00:58 / 01:27 differed as the map changed — the
single-node change removed 9/16/31 gold+stone nodes and nudged open area +0.001–0.004):
every open-map spawn keeps **72–137** verified 3.3 m production slots inside its clearing
(duel/four) and **181–221** at eight; whole-map 4.4 m Town-Center-buildable area is
**46.6–65.8 %** of the playable field on open maps. **Sea islets are the tight case**: 19–37
slots per spawn (3.3 m production probe), 84–89 % clearing open fraction (house probe),
TC-buildable area only 2.1–3.1 % of the map, because the compress-to-island clearing rule caps
`R` at 4.31–4.60 m — expected for one-island-per-player naval maps, and the first place to
re-tune if playtests need more island room (raise `SEA_ISLAND_MIN_RADIUS` or relax
`effective_clearing_radius`). Island (one large island) has ample spawn-level room (86–219
slots) but only 16.7–21.9 % TC-buildable area because ocean covers ~50 % of the playable rect.
Openness thresholds in `test_multiplayer_map_generation` pass (see §13).

### 7.3 Thresholds currently asserted by tests (tested)

- `test_multiplayer_map_generation::test_open_field_metrics_meet_preset_thresholds`
  (mainland, full capacity, seeds 1/317/9001): open area > 0.84 (four), 0.85 (six), 0.87
  (eight), 0.91 (huge); central plain open > 0.999; min spawn lane > 6.0 m; forest coverage
  < 0.14; constricted < 0.24; blocked < 0.06; cover < 0.16; ford count = preset ford count;
  min ford width > 5.0 m; zone count = zones/player × capacity; every spawn pair has a lane row.
- `test_map_archetypes::test_ponds_and_oasis_and_island_stay_open_field` (presets, seed 5):
  ponds/oasis/island central plain > 0.995; zone count follows biome profile; island blocked
  > 0.15 and open > 0.25; ponds/oasis open > 0.80, lane > 6.0 m, blocked > 0.0.
- `test_multiplayer_map_generation::test_generation_and_layout_sweep_all_presets_seeds_and_counts`
  asserts per-spawn starter kit: ≥ 2 wood stacks, ≥ 4 trees within 20 m, ≥ 4 sheep, ≥ 6 berries,
  ≥ 2 home stone, ≥ 3 home gold; fish in lake; nodes inside inset 1.2 m; spacing > 2.0 m
  (tree–tree pairs > 1.1 m tile spacing on distinct tile cells at cell centres, any pair
  with a non-tree node > 2.0 m); stone stock < gold stock; layout counts match `expected_counts`.
- `buildable_space()` thresholds: **not yet asserted in the checked-in tests** (grep over
  `tests/**` finds no `buildable_space`/`buildable_area_fraction` assertion at 00:35). The
  read-only probe values above are the baseline; Part 1/Part 2 tests covering buildable space
  were not present at snapshot time (**pending**).

---

## 8. Tree sizing & 1×1 tile occupancy (corrected 2026-12-28)

Lead correction (verbatim user request): *"ağaçların boyutları hatalı. aoe2 referans alarak
ağaçları boyutlandır. her ağaç 1x1 alan kaplamalı"* — tree sizes were wrong; size them using
AoE2 reference and make every tree occupy a 1×1 tile. This **supersedes** the earlier pass in
this document's first revision (8.5–9.1 m tall trees, 6.0–7.0 m crowns, 2.2 m centre spacing,
"3.1–4.1× soldier height" ratios). Those values are wrong because AoE2 trees are 1×1-tile
objects (see `AOE2_VISUAL_REFERENCE.md` §3).

**Status (observed 00:58:29, probe `aoe2_docs_probe4.json`):** landed by Part 1.
Model sizing: `forest_model_factory.gd` 00:37:45, `test_content_models.gd` 00:38:13.
Tile grid: `MapBiomeProfile.TILE_SIZE` / `TREE_TILE_SIZE` / `tile_cell()` / `tile_center()`
(00:43:43), new `scripts/domain/maps/map_tree_layout.gd` (00:45:06, last edit 00:52:50),
`map_resource_layout.gd` (00:45:06), validator tree-cell rules (00:52:50). Probe: **15/15
maps valid, 0 validator errors, layout totals unchanged**; tree counts per biome unchanged
(§5); per-node gold/stone actual stock values shifted within bounds (§6.2).

### 8.1 Tile & model targets (observed in working tree 00:37:45)

Tile: `TILE_SIZE = 1.1 m` = House footprint 2.2 m ÷ 2 → a 1×1 tree tile is 1.1 × 1.1 m
(1.21 m²); a House footprint covers 4 tree tiles, the current 4.8 m Town Center 19 tiles
(planned 4.4 m TC = 16 tiles).

| Key (`ForestModelFactory`) | Target height | Target canopy width | Height / 1.1 m tile | Canopy / tile | Height / soldier (2.24–2.46 m) | Canopy / soldier | Height vs House 2.2 m / TC 4.8 m | Guarded range in `test_content_models.gd` (height / canopy, m) |
|---|---:|---:|---:|---:|---|---|---|---|
| `resource.tree_pine` | **4.4 m** | **2.1 m** | 4.0 | 1.9 | 1.79–1.96× | 0.85–0.94× | 2.0× / 0.92× | 4.20–4.50 / 1.90–2.25 |
| `resource.tree_oak` | **3.6 m** | **2.6 m** | 3.3 | 2.4 | 1.46–1.61× | 1.06–1.16× | 1.6× / 0.75× | 3.40–3.80 / 2.40–2.75 |
| `resource.tree_birch` | **4.2 m** | **1.8 m** | 3.8 | 1.6 | 1.71–1.88× | 0.73–0.80× | 1.9× / 0.88× | 3.95–4.35 / 1.65–1.95 |
| `resource.tree_maple` | **3.9 m** | **2.3 m** | 3.6 | 2.1 | 1.59–1.74× | 0.93–1.03× | 1.8× / 0.81× | 3.75–4.10 / 2.05–2.40 |
| `resource.stump` | 0.55 m | 0.60–0.70 m | — | — | — | — | — | 0.45–0.60 / 0.60–0.70 |

Model constraints (from `test_content_models.gd` tree assertions):

- Overall height 3.0–4.5 m (2.7–4.1 tiles); canopy 1.6–2.6 m (1.45–2.4 tiles) — canopy
  overhangs the 1.1 m trunk tile by ~0.35–0.75 tile per side, like AoE2 sprites overhanging
  their tile while occupancy stays 1×1.
- Ground footprint (trunk, root flare, ground chips) stays inside the 1×1 tile:
  `TREE_BASE_FOOTPRINT_MAX = 1.1 m` (half-extent ≤ 0.55 m); root flare radius ≤ 0.30 m and > 0.10 m.
- `ForestModelFactory._apply_proportions` keeps the raw species builders untouched and wraps
  them: outer node at unit scale, inner `Shape` scaled by `height_scale = target / raw_height`,
  crown group (`BoughTiers` / `Crown` / `Canopy` / `AutumnCrown`) widened horizontally by
  `target_width / (raw_width × height_scale)`. Raw reference height/width: pine 6.22/1.32,
  oak 5.31/1.545, birch 5.22/1.10, maple 5.33/1.52.
- Guard bands in `test_resource_scarcity.gd::test_tree_model_proportions_stay_aoe2_like`
  (Part 2, present 00:39): heights within 3.0–4.5 m, canopies 1.6–2.6 m, height > canopy,
  height/tile 2.5–4.2, canopy/tile 1.4–2.5, height/soldier 1.2–2.0×, canopy/soldier 0.6–1.2×,
  4 species targets, and `MapBiomeProfile.TILE_SIZE == 1.1`.

### 8.2 Layout placement on the 1×1 tile grid (observed 00:58)

Constants & helpers (in tree):

- `MapBiomeProfile.TILE_SIZE = 1.1 m`, `TREE_TILE_SIZE = TILE_SIZE`,
  `TILE_HALF_DIAGONAL = 1.1 × 0.7071 = 0.778 m`; `tile_cell(point) = Vector2i(floori(x/1.1),
  floori(y/1.1))`; `tile_center(cell) = ((cx + 0.5) × 1.1, (cz + 0.5) × 1.1)`.
- `MapResourceLayout.TREE_SPACING = MapBiomeProfile.TILE_SIZE = 1.1 m` (was 2.2 m),
  `TREE_CELL_HALF = 0.55 m`, `ZONE_ANCHOR_SEARCH = 2` tile cells; non-tree resources keep
  `NODE_SPACING = 2.0 m` from every tree (separate spatial hash `ctx.tree_grid` vs
  `ctx.grid`, plus a `ctx.tree_cells` set of occupied cells).
- New `scripts/domain/maps/map_tree_layout.gd` (`class_name MapTreeLayout`, 372 lines)
  owns all standing-tree placement; `MapResourceLayout.build` calls it for zone trees,
  stragglers and extra clumps; `MapTreeLayout.append_tree` stamps the tree node (variant +
  amount) and registers its cell.

Woodline shapes (`MapTreeLayout.tree_shape_offsets(count, variant)` — tile offsets from an
anchor cell; `variant % 2 == 1` rotates 90°):

| Trees in shape | Tile offsets | Block size | Used for |
|---:|---|---|---|
| 8 | `(0,0) (1,0) (2,0) (3,0) (0,1) (1,1) (2,1) (3,1)` | **4×2 tiles** (4.4 × 2.2 m) | forest zone woodline (`trees_per_zone = 8`, alternate zones rotated → 2×4) |
| 5 | `(0,0) (1,0) (2,0) (0,1) (1,1)` | 3+2 tiles | forest extra clumps (size 5) |
| 4 | `(0,0) (1,0) (0,1) (1,1)` | 2×2 tiles | swamp clumps / island-capped clumps (size 4) |
| 2 | `(0,0) (1,0)` | 1×2 tiles | desert near-water clump / sea islet copse (size 2) |
| other `n` | 2-row snake of `ceil(n/2)` columns | — | generic fallback |

Shapes never enclose a tree on all four orthogonal sides, so every trunk keeps at least one
reachable edge for workers (comment in `tree_shape_offsets`).

Placement rules (observed):

- **Forest zones**: each zone places one `trees_per_zone`-tree block (8 → 4×2 tiles) fully
  inside the zone disc — `_zone_cell_inside` requires all four corners of every 1×1 cell
  ≤ zone radius − 0.01 m. Anchor candidates = tile cells within ±2 cells (`ZONE_ANCHOR_SEARCH`)
  of the zone centre, sorted by distance of the block centre to the zone centre (deterministic
  tie-break `x*1000+y`); first fully valid block wins. Zone radii/zone counts are unchanged
  (3.81–4.49 m across the 15 seed-317 probe rows; 3.8–4.8 m limits). Species sequence per zone stays
  the authored 5 primary / 2 secondary / 1 accent mix.
- **Stragglers**: random free tile cell (`ctx.rng.randi_range`) from the deterministic cell
  scan in the 1.8–4.8 m annulus beyond the clearing rim, widening to +2.6 m then from the
  clearing + 0.5 m as fallback; `stragglers` per player unchanged (3 meadow/desert,
  2 forest/swamp).
- **Extra clumps**: biome clump sizes (forest `[5,5,5,5]`, swamp `[4×6]`, desert `[2]`,
  ocean capped to `[4]` island / `[2]` sea, max 1 clump) placed as tile shapes in the
  3.4–8.6 m band (+2.4 m, +5.0 m fallbacks, then map-wide deterministic scan); water-biased
  archetypes and ocean maps restrict anchors to a ±0.75–0.9 rad sector around the nearest
  water/zone angle.
- **Wood stacks on 1×1 tiles** (landed 01:43, `MapTreeLayout.place_wood_stacks`): the
  `WOOD_STACKS_PER_PLAYER = 2` starter stacks per spawn are placed like trees — random free
  tile cell from the deterministic scan in the 2.6–4.8 m band beyond the clearing (+2.6 m /
  clearing + 0.5 m fallbacks), registered in `ctx.tree_cells` + `ctx.tree_grid`, so each
  stack owns a unique 1×1 cell, is ≥ 1.1 m from trees/other stacks and ≥ 2.0 m from every
  non-tree node; amount 110–140 unchanged. Model: `WoodResourceModel` fitted to
  `WOOD_STACK_FIT_EXTENT = 1.06 m` wide/deep and `WOOD_STACK_FIT_HEIGHT = 0.72 m`
  (`placeholder_model_factory.gd` 01:43:59, unit-scale outer root with artwork under
  `Layout`).
- **Validity of a tree cell** (`tree_cell_ok`): unique 1×1 cell; all four cell corners inside
  `playable_bounds.grow(-1.2)`, dry (not water/ford), outside ridge cores and pass pinches
  (< 1.2 m); spawn clearing limit; optional zone margin; ≥ `TREE_SPACING` (1.1 m) from every
  other tree centre (adjacent tile cells allowed → 1.1 m apart) and ≥ `NODE_SPACING` (2.0 m)
  from every non-tree node (vertical/horizontal axis check).
- **Validator** (`MultiplayerMapValidator`, 00:52:50): every tree node must sit on a tile cell
  centre (±0.01 m), no two trees may share a tile cell, all four footprint-cell corners must
  be dry land inside playable bounds and clear of ridge/pass pinches; tree–tree pairs must be
  ≥ `TREE_SPACING` (1.1 m) apart; any pair involving a non-tree node must be ≥ 2.0 m apart.
  Gold and stone are single nodes (cluster size 1, no pile geometry). Remaining clusters
  (6-bush berry patch, 3-sheep cluster, 3-deer herd) use `CLUSTER_LINK_SPACING = 2.26 m`
  (`test_resource_scarcity.gd`); trees and wood stacks sit on unique 1×1 tile cells
  (≥ 1.1 m apart, cell centres).
- **Counts**: unchanged per biome — trees/player 13 / 27 / 46 / 50 (desert / meadow / forest /
  swamp) on mainland, 13 / 27 / 30 / 30 island, 13 / 27 / 28 / 28 sea; zones/player 1 / 3 / 3 / 3.
- **World companion** (COMBAT-TACTICS, observed in `/tmp/opencode/t_tree2.txt`): the natural
  obstacle grid treats a standing tree node as radius 0.55 m (one 1×1 tile half-width);
  `test_natural_obstacles_world.gd::test_one_tile_tree_footprints_and_aisle_pathing` seen
  passing in that external log (not re-run by MAP-DOCS).

### 8.3 Shots

Comparison shots rendered by `/tmp/opencode/aoe2_tree_compare_capture.gd` (real skirmish
match environment, HUD hidden, translucent 1.1 m tile cells: green = tree cell, yellow =
soldier cell, blue = 2×2 House footprint) into `/tmp/opencode/aoe2_maps/`:

- `tree_scale_comparison.png` — wide view: real Town Center behind, pine/oak/birch/maple on
  adjacent tile centres next to militia/swordsman/archer models and a House model on a 2×2
  tile block.
- `tree_scale_comparison_close.png` — close-up of the same row.
- `tree_tile_grid_topdown.png` — near top-down view of the row and tile lattice.

Measured model heights printed by the harness (`_model_aabb` of the built nodes): pine
**4.40 m**, oak **3.60 m**, birch **4.20 m**, maple **3.90 m**; soldier models militia
**2.46 m**, swordsman **2.26 m**, archer **2.24 m**; House model **3.94 m**; real Town Center
in frame is 4.8 m footprint. Visual reading: trees are now ~1.5–2× a soldier, similar in
height to the House roof and clearly below the Town Center; the background woodline reads as
compact 4×2-tile blocks with adjacent 1.1 m trunks instead of giant 8–9 m trees.

---

## 9. Preview metadata keys (observed)

Base contract (required, checked for every archetype in `test_map_archetypes`):
`kind: StringName`, `land: Array[{center: Vector2 (-1..1), radius: float}]`,
`water: Array[{center, radius}]`, `river: PackedVector2Array`, `accent: Color`.

AoE2-referenced optional metadata keys added by this pass (all validated as required-present in
`test_map_archetypes::_assert_preview_contract` and consumed by `MapTypeCatalog` / `MapPreviewModel`):

| Key | Type | Consumer / meaning |
|---|---|---|
| `biome` | `StringName` (`meadow`/`forest`/`desert`/`swamp`) | chip label + palette fallback; `MapTypeCatalog.get_biome` |
| `biome_label` | `String` | display label ("Meadow", …); `get_biome_label` |
| `land_color` | `Color` (hex in probe dump) | preview land colour; `get_land_color` |
| `water_color` | `Color` | preview water colour; `get_water_color` |
| `accent` | `Color` (base key) | chip/badge accent |
| `features` | `Array[String]` non-empty | feature chips in picker; `get_features`. `MapPreviewModel._read_features` also accepts plain strings (wraps each as a feature of kind = lower-cased text; feature kinds it does not draw, e.g. "open central plain", are no-ops) and feature dictionaries `{kind, center/points, radius}` for generated/drawn features |
| `recommended_players` | `String` ("2–8") | player-count badge; `get_recommended_players` |

`MapPreviewModel.build_draw_model(preview)` additionally supports optional draw-only keys
`forests` and `starts` (shapes) and ignores unknown keys; it resolves `biome` through
`BIOME_ALIASES` into 11 palette families (`meadow` → `temperate`, `forest` → `woodland`,
`swamp` → `marsh`, `desert` → `desert`; the explicit `biome` wins over kind-based fallbacks
such as `island` → `coastal` or `sea` → `archipelago`).

Per-archetype preview data (observed via registry):

| Archetype | kind | biome / label | land entries | water entries | river pts | land_color | water_color | accent | features | recommended_players |
|---|---|---|---|---|---:|---|---|---|---|---|---|
| mainland | `mainland` | meadow / Meadow | 0 | 1 lake (r 0.22) | 4 | `73a861` | `4585b8` | `6bad70` | Open central plain · Lake and corner river · Wide fords · Three woodlines per base · Contested mid-map gold | 2–8 |
| ponds | `ponds` | meadow / Meadow | 0 | 4 ponds | 4 | `6bab6b` | `4a8fbd` | `5c9e99` | Open meadow · Two to four ponds · Optional creek and fords · Three woodlines per base · Fish shoals | 2–8 |
| island | `island` | meadow / Meadow | 3 discs (main r 0.56 + neutral satellites r 0.18; preset 1–5 islands) | 1 ocean (r 0.98) | 0 | `66a35c` | `2b6ba8` | `3d80a8` | Size-scaled large islands · Shared main island · Neutral satellite islands · Land-connected bases · Three woodlines per base · Contested center | 2–8 |
| sea | `sea` | meadow / Meadow | 5 discs (central + 4 spawn, r 0.16–0.24; preset 2–9 islands) | 1 ocean (r 1.0) | 0 | `709e66` | `1f5799` | `295c94` | Size-scaled archipelago · Large settlement islands · Naval crossings · Neutral islands · Central contested island · Fish-rich waters | 2–8 |
| oasis | `oasis` | desert / Desert | 0 | 3 ponds | 0 | `ccb070` | `3d94a8` | `d1a85c` | Desert dunes · Oasis ponds · Single woodline clump per base · Scarce gold · Contested center | 2–8 |

Registry/catalog accessors verified by tests: `MapArchetypeRegistry.get_ids()` =
`[mainland, ponds, island, sea, oasis, highlands, riverlands, twin_lakes, badlands, marshlands]`
in display order (10 configs since the map-count expansion); `MapTypeCatalog.has_registry()` true;
catalog biome/biome_label/land_color/water_color/features/recommended_players equal the preview
values (`test_map_archetypes`, and `test_map_select` 12/12 pass).

Note: preview shapes are **schematic** static compositions per archetype, not derived from the
seed-317 definitions (e.g. mainland preview draws 1 lake + 1 river; ponds preview draws 4 ponds;
sea preview draws 5 land discs). `MapPreviewModel` knows nothing about `mountain_*`/`hill_*`
fields yet (**pending** UI-POLISH follow-up noted in `terrain_features.md` §8).

---

## 10. Mountains & elevations — integration status

Landed by TERRAIN-FEATURES (`docs/integration/terrain_features.md`, 27 KB, mtime 00:27):

- `MapDefinition` fields (additive): `mountain_centers/radii/heights` (max 12; radius 2.5–24 m,
  height 2.0–18 m), `hill_centers/radii/heights` (max 16; radius 2.5–30 m, height 0.25–5.0 m);
  helpers `has_mountains()`, `has_hills()`, `has_terrain_features()`; `validate()` rejects
  mismatched arrays, out-of-range values, centres outside `ground_size`, and mountain cores
  overlapping a spawn flat clearing (`blocking_radius + 4.8 m`) or water/ford/river/island coast.
- `TerrainShape`: `_feature_height_at` (cosine-dome hills; mountain cone `h` at centre → `0.46 h`
  at core edge → S-curve skirt to 0 at wobbled edge `r × (1 ± 0.07 ± 0.04)`), core fraction
  `0.78`, `mountain_count`, `hill_count`, `mountain_core_radius`, `mountain_edge_radius`,
  `mountain_core_distance`, `mountain_distance`, `is_mountain`, `is_mountain_cell`,
  `is_terrain_blocked`, `get_mountain_blockers`, `hill_distance`, `is_hill`,
  `get_slope_degrees`. Legacy maps (empty arrays) keep bit-identical heights.
- Presentation/world: `ValleyMountains` helper, `TestValleyMap` terrain colouring/nav filtering,
  world `_is_mountain_blocked` via `TerrainShape.is_terrain_blocked`; tests
  `tests/unit/test_terrain_features.gd` (7) and `tests/integration/test_mountain_terrain_map.gd`
  (5) pass. A `tests/integration/test_mountain_world.gd` appeared during this session (not run
  by MAP-DOCS).

Current map-pass state (observed):

- **No generated map contains mountains or hills yet**: probe rows 15/15 show
  `mountain_centers.size() == 0` and `hill_centers.size() == 0`; capture index confirms
  `mountains: 0, hills: 0` on all 30 shots. Placement in the generator/archetypes is **pending**
  (MAP-MOUNTAINS, Part 3, after Part 1).
- Partial preparation already in tree: `map_resource_layout.gd` `_node_ok` rejects points with
  `TerrainShape.is_terrain_blocked(definition, x, y, -1.2)` (added 00:29:52; no effect while no
  map has terrain features — probe diff 0); `TerrainShape.is_water` / ford / ocean queries and
  `MapDefinition.validate()` run through `MultiplayerMapValidator.validate()`.
- Not yet updated for mountains: `MapOpenness.is_hard_blocked` / `obstacle_clearance` /
  `building_obstacle_clearance` ignore mountains/hills (grep finds no `mountain` in
  `map_openness.gd`), so `open_area_fraction`, `blocked_fraction`, buildable-space fractions
  will drop once peaks are placed and the per-preset thresholds in
  `test_multiplayer_map_generation.gd` must be re-baselined; `MapGenerator._clear_layout` does
  not clear `mountain_*`/`hill_*` yet (inherited template values would persist if a base with
  features is passed).

Planned placement contract (from `terrain_features.md` §5–6; to be implemented by MAP-MOUNTAINS):

| Preset | Mountains | Mountain r / h | Hills | Hill r / h |
|---|---|---|---|---|
| duel | 1–3 | 5.5–8.5 / 6.0–9.0 | 1–3 | 5.0–7.0 / 1.0–1.6 |
| four | 2–4 | 6.0–10.0 / 6.5–10.0 | 2–4 | 5.5–8.0 / 1.0–1.8 |
| six | 3–5 | 7.0–11.0 / 7.0–11.0 | 3–5 | 6.0–9.0 / 1.1–2.0 |
| eight | 4–6 | 7.0–12.0 / 7.5–12.0 | 4–6 | 6.5–10.0 / 1.2–2.2 |
| huge | 5–8 | 8.0–14.0 / 8.0–14.0 | 5–8 | 7.0–12.0 / 1.2–2.4 |

Clearances (recommended before appending; hard limits in §2 of `terrain_features.md`): spawn
`blocking_radius + 4.8 + 5.0`; lake `water_radius × 1.12 + 1.11 r + 16`; pond
`extra_water_radii × 1.12 + 1.11 r + 7`; river `river_width/2 + 1.11 r + 16`; ford
`ford_radius + 5.6 + 1.11 r + 4`; pass points `1.11 r + 5`; other mountains
`1.11 (r1 + r2) + 1`; forest `forest_radius + 1.11 r + 1`; resource nodes `1.11 r + 1.5`; ridges
`ridge_radius + 1.11 r + 2`; ocean coast inland depth ≥ `1.11 r + 2`. Hills ≥ 10 m from spawns,
≥ 4 m from nodes/forest centres, `h / r ≤ 0.22`. Features mirrored across the centre (duel) or
rotated by `TAU / N` with the spawn ring; mountain cores never seal a spawn or lane; at least
8–11 m flank pass beside peaks. Tests to add/re-baseline when that lands: `test_map_terrain_features.gd`,
`test_map_domain::test_heights_stay_bounded_inside_playable_bounds` (+ Σ mountain/hill heights),
`test_map_domain::test_terrain_slopes_stay_navigable` (skip cliff skirts), `MapOpenness`
thresholds, `test_seeded_maps`/navigation ford routes.

---

## 11. Rendered shots — `/tmp/opencode/aoe2_maps/` (33 PNG, 1600×900)

Harnesses (both read-only on the project, run with `DISPLAY=:2 godot --path /home/a/test/game
--script /tmp/opencode/<script>.gd`, seed 317):

- `/tmp/opencode/aoe2_maps_capture.gd` — 30 map shots (15 overview + 15 RTS). Logs:
  `aoe2_maps_capture.log` (pre-tree-sizing), `aoe2_maps_capture2.log` (00:58–01:09, post
  tree-sizing), `aoe2_maps_capture3_rts.log` (RTS re-run with tips dismissed),
  `aoe2_maps_capture4.log` (01:27–01:30: playable == ground flush edge, fish budget 6/10/17),
  **`aoe2_maps_capture5.log` (final 30 shots, 01:53:49–02:00:59: single-node gold/stone,
  98/193/382 nodes, tile-bound wood stacks 1.06 m model, fish 6/10/17, edge flush, tile-scale
  trees, onboarding tips dismissed)**. Index with per-shot definitions + node counts:
  `/tmp/opencode/aoe2_maps/capture_index.json` (`generated_at` 02:00:59). Contact sheets: `/tmp/opencode/aoe2_docs_sheet_overview.png`,
  `/tmp/opencode/aoe2_docs_sheet_rts.png`.
- `/tmp/opencode/aoe2_tree_compare_capture.gd` — 3 tree-scale comparison shots (log
  `aoe2_tree_compare.log`, rendered 00:48–00:49 with the same final tree models), §8.3.

Shot types:

- **`<type>_<size>_overview.png` (15)** — full-capacity definition from
  `MapGenerator.generate_for_match(317, size, capacity, null, type)` rebuilt into
  `TestValleyMap`, world + HUD + hidden-HUD hint hidden, angled top-down RTS camera (yaw 35°,
  pitch 60°, distance `half_long × 1.68 + 17 m`), whole playable footprint framed as a diamond
  on black. Since playable == ground, the terrain diamond now ends **directly in black** (edge
  flush, no rim gap).
- **`<type>_<size>_rts.png` (15)** — genuine `skirmish_match.tscn` boot through
  `MatchSetupState.configure(aurelith, ironvale, 317, size, {auto_attack: false,
  fog_of_war: false, fog_start_explored: true}, type)`: `SkirmishMatch` generates the map via
  `MapGenerator.generate_for_match(seed, size, 2, authored_base, type)` (`skirmish_match.gd`
  wires **2 players** for vs-AI matches, so RTS maps at `four`/`eight` have 2 spawns, ~98–101
  nodes, 6 zones — see index), AI disabled, HUD visible, first-match onboarding tips dismissed
  (`hud.dismiss_onboarding_hints()`), camera yaw 35° / pitch 47° / 23 m focused 2.4 m inward
  from spawn 0.

| Archetype | Duel (2P) | Four (4P) | Eight (8P) |
|---|---|---|---|
| mainland | lake 4.23 m, river + 2 fords, 6 zones, 98 nodes (3 gold / 3 stone / 6 fish) | lake 5.38 m, 3 fords, 12 zones, 193 nodes (6 / 5 / 10) | lake 6.62 m, 4 fords, 24 zones, 382 nodes (11 / 10 / 17) |
| ponds | 2 ponds, no creek/ford, 98 nodes, fish 6 | 3 ponds + creek 2 fords, 193 nodes, fish 10 | 4 ponds + creek 2 fords, 382 nodes, fish 17 |
| island | 1 island r 27.39 m, ocean ring, 98 nodes, blocked 0.493, fish 6 | 1 island r 34.03 m, 193 nodes, blocked 0.501, fish 10 | 1 island r 51.46 m, 24 zones, 382 nodes, blocked 0.500, fish 17 |
| sea | 2 spawn islands r 13.0 m, 98 nodes, blocked 0.772, fish 6 | 4 spawn islands r 13.0 m + central islet 8.53 m, 193 nodes, blocked 0.678, fish 10 | 8 spawn islands r 13.14 m + central islet 9.0 m, 382 nodes, blocked 0.726, fish 17 |
| oasis | desert, 2 ponds, 2 zones, 70 nodes, fish 6 | desert, 2 ponds, 4 zones, 137 nodes, fish 10 | desert, 3 ponds, 8 zones, 270 nodes, fish 17 |

File names follow `<type>_<size>_overview.png` and `<type>_<size>_rts.png` for each cell
(e.g. `sea_eight_overview.png`, `sea_eight_rts.png`).

Tree-scale comparison shots (not in `capture_index.json`; details §8.3):
`tree_scale_comparison.png`, `tree_scale_comparison_close.png`, `tree_tile_grid_topdown.png`.

Inspection notes (all 33 PNGs opened as individual files/contact sheets, 1600×900 confirmed;
final 30 re-inspected after the 01:53–02:00 re-render with single-node gold/stone + tile-bound
wood stacks):

- **Overviews (final, capture5)** are clean (no HUD/toast). The terrain diamond fills
  edge-to-edge and ends directly in pure black — no terrain rim, backdrop strip or margin ring.
  Mainland shows the lake (bigger on four/eight per the fish-budget lake range) and corner-cut
  river with pale fords; ponds shows 2/3/4 ponds and the corner creek only on four/eight;
  island shows one round green island (27–51 m radius on the larger ground) inside the
  pale-blue ocean ring with woodline copses on the coast; sea shows separated spawn islands
  (+ central islet on four/eight, 5 and 9 islands); oasis is sand-yellow with 2/2/3 oasis
  ponds, cacti and sparse 8-tree clumps. Open maps keep the centre plain empty around beige
  dirt marks; around each spawn there is now **one single gold node and one single stone node**
  (rather than 3-node gold / 2-node stone triangles of the earlier capture) plus berries,
  sheep, wood stacks and compact 8-tree 4×2-tile woodline copses; fish shoals appear as tiny
  light specks in lake/pond/ocean water.
- **Overviews are slightly washed / bright** at the far camera distance (existing golden-hour
  lighting + distance); colours read better in the RTS views. Not a map-pass regression.
- **Ocean maps** render the ocean pale / milky at far zoom (island/sea overviews), while at
  RTS distance the water reads blue with white shore foam. Existing water shader behaviour.
- **RTS views (final, capture5)** show the real in-game HUD: STOCKPILE card (Wood 200, Stone
  100, Gold 100, Food 100, Pop 3/15), “Idle workers: 2”, minimap labelled e.g. `Test Valley
  #317` / `Ponds Plain #317` / `Sea Archipelago #317`, objective strip `OBJECTIVE Destroy the
  enemy Town Center (red)`, chat/menu top-right; Town Center, workers and hero at spawn;
  berries, **one single gold node + one single stone node**, a compact 1.06 m wood stack model
  on its 1×1 tile and tile-scale woodlines. Trees read ~1.5–2× unit height (House/Town-Center
  roof band), clearly smaller than the TC tower. On water maps multiple **fish shoals** are
  visible as bright splashes in the water near the spawn coast / ponds (island, sea, ponds and
  oasis RTS views), matching the 6/10/17 fish budget; a transient claim/hint toast may appear
  at the top of some shots (real HUD state), no onboarding modal.
- **The `four`/`eight` RTS shots show the 2-player match-boot map** (see harness note), not
  the full 4P/8P layout — use the overviews for full-capacity layout.
- **No mountains or hills** appear in any shot (`mountains: 0, hills: 0` in the index) —
  pending MAP-MOUNTAINS.
- **Tree comparison shots** (00:48–00:49, same final tree models): pine (4.4 m), oak (3.6 m,
  broadest 2.6 m), birch (4.2 m), maple (3.9 m) on adjacent 1.1 m tile cells beside
  militia/swordsman/archer (2.24–2.46 m) and a House model (3.94 m tall, 2×2 tile blue block)
  in front of the real Town Center; `tree_tile_grid_topdown.png` shows the 1.1 m translucent
  tile lattice (green tree cells, yellow soldier cells, blue 2×2 House cells). Trees are
  ~1.5–2× soldier height and about House-roof height — the intended AoE2 tile scale.

---

## 12. Temp balance check — `/tmp/opencode/aoe2_maps_balance.*`

Command (run 2026-12-28 00:21–00:26, tree compiling, exit 0):

```
timeout 900 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tools/run_balance_loop.gd -- \
  --out=/tmp/opencode/aoe2_maps_balance.json --md=/tmp/opencode/aoe2_maps_balance.md
```

Outputs: `/tmp/opencode/aoe2_maps_balance.json`, `/tmp/opencode/aoe2_maps_balance.md`,
console log `/tmp/opencode/aoe2_maps_balance_run.log`. No project docs were written.

Timing note: this run (01:21–01:26) happened **before** the tree-sizing pass (00:37–00:58),
the map-edge flush (01:17–01:26), fish budget expansion (01:11–01:26) and single-node
gold/stone + tile-bound wood stacks (01:43–01:52). Tree models are presentation-only and
tree counts per biome/player did not change, but the economy map did change afterwards:
fish shoals 6/10/17 (duel/four/eight; AIs may or may not fish), single high-value gold/stone
nodes (same order of home stock, fewer nodes to walk between) and larger playable bounds
(+16–28 % area). The balance numbers below should therefore be read as a **pre-final-map
snapshot**, on top of the concurrent COMBAT-TACTICS data/world edits noted at the end of
this section; re-run `tools/run_balance_loop.gd` after the map pass settles.

Batch result (exact): **5 scenarios, 1 finished, wall time 278.3 s**, 14 player runs.

| Target | Window / rule | Measured | Result |
|---|---|---|---|
| Feudal | 2:00–5:00 | 3:27 median (mean 207 s, range 2:28–5:00, 14/14 reached) | PASS |
| Castle | ≤ 8:00 most runs | 10:29 median (5/14 reached, 2/14 by 8:00) | **FAIL** |
| Imperial | reachable | 15:36 median (2/14 reached: 14:20, 16:52) | PASS |
| Match end | 8:00–12:00, all finish | 11:20 (only **1/5** finished; 4 hit the 18:00 simulation cap) | **FAIL** |
| Snowball guard | first Feudal ≥ 2:00 | first Feudal 2:28; costs escalating | PASS |

Targets passed **3/5**, overall FAIL. Unit efficiency: 68 units, composite median 0.3148,
tiers S=0 / A=16 / B=23 / C=24 / D=3, **0 outliers** above +40 % or below −40 %.
Age line printed by the runner: `feudal=0w/0s/0g 45s (weighted 312) | castle=0w/0s/70g 48s
(weighted 365) | imperial=0w/0s/180g 65s (weighted 660)` (gold shown; food column not printed
by that helper).

> **Superseded historical snapshot:** current age data (`data/ages/*.tres`, `docs/AGES_CONTRACT.md`) is
> Feudal 250 food/45 s (weighted 312.5), Castle 70 gold + 150 food/32 s (327.5), Imperial 75 gold +
> 185 food/25 s (381.25). Latest 4× full balance batch after `66650da` is **5/5 PASS** with AI
> resign-concession caveat (`docs/BALANCE_LOOP.md`, `docs/integration/balance_fix_ai.md`); the table
> and comparisons below are a pre-final-map historical snapshot, not current verdict.

| Scenario | Map / mode | Duration | Ended | Winner | Feudal | Castle | Imperial | Notes / outliers |
|---|---|---:|---|---|---|---|---|---|
| `duel_authored_mirror` | authored Test Valley, ffa | 18:00 | no | — | 3:25–3:26 | — | — | Both players stuck at 4/3 trained units, 2/1 buildings, peak army 80 |
| `duel_seed101_mirror` | duel #101 (meadow), ffa | 11:20 | yes | P1 aurelith (castle) | 3:22–3:28 | 7:49 (P1) | — | only finished match; P1 12 trained / P2 3 |
| `duel_seed202_nations` | duel #202 (swamp), ffa | 18:00 | no | — | 3:28–3:38 | 10:29–11:16 | 14:20 (P1) | long game; both reached Castle, P1 Imperial, no kill |
| `four_seed7_ffa` | four #7 (desert), ffa | 18:00 | no | — | 2:28–**5:00** | — | — | outlier: P2 Feudal exactly at 5:00 cap; 3 of 4 players trained ≤ 3 units, 1 building |
| `four_seed11_2v2` | four #11 (desert), two teams | 18:00 | no | — | 2:29–4:37 | 7:46–15:31 | 16:52 (P3) | only P2/P3 developed (15/21 trained); P1/P4 stalled at 2 units |

Biomes per scenario (computed from `BIOME_ORDER[(seed*3+1)%4]`): authored meadow, #101 meadow,
#202 swamp, #7 desert, #11 desert — **forest biome and non-mainland archetypes are not exercised
by the default balance batch**. All five scenarios use the default `mainland` archetype.

Noise warning: this run is **not** a clean map-pass balance verdict. During 00:21–00:26 other
agents were editing balance-relevant data and code: `data/ages/*`, `data/units/*`,
`data/buildings/*` (COMBAT-TACTICS AoE2 balance pass, mtimes 23:31–23:53),
`scripts/ai/skirmish_ai_controller.gd` (23:51) and `scripts/application/services/skirmish_world.gd`
(00:26, i.e. **during** the run). For contrast, the committed snapshot
`docs/balance_loop_latest.md` (22:29, before those edits) recorded 5/5 finished, median 11:46,
Castle 6:04, wall time 86.5 s. The observed regression (4/5 stalls, Castle/Imperial slipping,
age times 45/48/65 s vs 42/38/50 s in `BALANCE_LOOP.md`, unit-efficiency median 0.3148 vs
0.2187) coincides with the concurrent balance/world edits rather than with map-domain changes
(map layout counts and stocks match `MapBiomeProfile.expected_counts` in all probe rows). Re-run
the loop after COMBAT-TACTICS settles before drawing balance conclusions; consider adding
archetype/biome scenarios (e.g. forest, oasis, island/sea) to the default batch.

---

## 13. Tests run by MAP-DOCS (read-only) and exact results

Engine: `/home/a/test/Godot_v4.8-stable_linux.x86_64`, Godot `4.8.stable.official.6b1d9928d`.
Commands: helper `tests/run_suites.gd` with `SUITES="res://tests/...,..."`. All runs are
read-only; MAP-DOCS edited no test or source file.

The working tree changed several times while this document was being written (tree sizing
00:37–00:58, tile-grid buildings 00:41, edge flush 01:17–01:26, fish 01:11–01:26, single-node
gold/stone + tile-bound wood stacks 01:43–01:52). Test runs therefore exist in two tiers:
**final-state runs** (current files, after 01:52:16) and **earlier/transient runs** kept for
honest history.

### 13.1 Final-state runs (current files, 01:54:54–02:06:34)

| Run (log) | Suites | Result |
|---|---|---|
| **Batch X** — 01:54:54–01:57:5x (`aoe2_docs_final_X.log`) | 9 suites: `test_map_generation`, `test_map_size_presets`, `test_map_domain`, `test_map_archetypes`, `test_seeded_maps`, `test_forests`, `test_map_bounds_void`, `test_fishing_world`, `test_build_grid` | **51 tests, 0 failed** |
| **Batch Y** — 01:54:54–02:06:34 (`aoe2_docs_final_Y.log`), stopped by its own 700 s timeout during `test_map_preview_metadata` test 3/4 | `test_multiplayer_map_generation`, `test_resource_scarcity`, `test_map_preview_metadata` | `test_multiplayer_map_generation` **6/6 PASS**; `test_resource_scarcity` **12/12 PASS**; `test_map_preview_metadata` 2/4 PASS then killed by timeout (no failures in the completed tests) |
| **Batch C** — 01:41:41 (`aoe2_docs_final_batchC.log`), same `test_map_preview_metadata.gd` (mtime 01:33:14, unchanged since) | `test_map_preview_metadata`, `test_map_bounds_void`, `test_seeded_maps`, `test_forests` | **17 tests, 16 passed, 1 failed**: `test_map_preview_metadata::test_spawns_have_buildable_base_space_and_fair_positions` — `island/six/p6/seed=1 central plain buildable fraction 0.16 >= 0.20` |

Per-suite final counts (X + Y):

| Suite | Pass | Fail | Log |
|---|---:|---:|---|
| `test_map_generation` | 4 | 0 | X |
| `test_map_size_presets` | 4 | 0 | X |
| `test_map_domain` | 7 | 0 | X |
| `test_map_archetypes` | 11 | 0 | X |
| `test_seeded_maps` | 3 | 0 | X |
| `test_forests` | 2 | 0 | X |
| `test_map_bounds_void` | 8 | 0 | X |
| `test_fishing_world` (COMBAT) | 6 | 0 | X |
| `test_build_grid` (COMBAT) | 6 | 0 | X |
| `test_multiplayer_map_generation` (mtime 01:43:36) | 6 | 0 | Y |
| `test_resource_scarcity` (mtime 01:52:16, incl. `test_fish_counts_scale_with_players_and_home_shoals_are_fair`, `test_fish_shoals_populate_every_water_body_and_are_reachable_by_water`, `test_wood_stacks_are_1x1_tile_objects_like_trees`, `test_tree_model_proportions_stay_aoe2_like`) | 12 | 0 | Y |
| `test_map_preview_metadata` (mtime 01:33:14) | 3 | **1** | C (Y timed out after 2 passes) |

**Totals for current files: 70 observed passes across 12 suites; 1 open failure**
(`test_map_preview_metadata::test_spawns_have_buildable_base_space_and_fair_positions`,
island six central-plain buildable fraction 0.16 vs ≥ 0.20 threshold — a Part 2 fairness
assertion vs Part 1 island generation, not yet reconciled at 02:08; the other 3 tests of that
suite pass). All map-domain, resource-scarcity/fish, tree-tile, edge-void, fishing and
tile-grid suites pass on the final files.

### 13.2 Earlier / transient runs (superseded by file edits)

| Run (log) | When / suites | Result |
|---|---|---|
| Import checks (`aoe2_docs_import1.log` 00:19, `import2.log` 00:46) | `--headless --import` | exit 0, no parse errors |
| Run 1 (`aoe2_docs_suites1.log`) | 00:19, 6 map suites, pre-tree-sizing | 35 tests, 1 failed (`test_seeded_maps` ford routing, world/nav transient — gone in run 2) |
| Run 2 (`aoe2_docs_suites2.log`) | 00:33, 10 map/terrain suites | 62/62 pass |
| Run 2b (`aoe2_docs_suites_scarcity.log`) | 00:39, `test_resource_scarcity` | 9/9 pass (file edited again later) |
| Run 3 (`aoe2_docs_suites3.log`) | 00:49–00:58, mid tree-layout edit | timed out (500 s); stale-validator errors `resource nodes 0 and 1 are closer than 2.0 m` while Part 1 edited `map_tree_layout.gd` / validator |
| Run 4 (`aoe2_docs_suites_final.log`) | 01:01–01:10, 13 suites, post tree-sizing | 93 tests, 89 pass, **4 fail** — all in `test_content_models.gd` (121→125 keys after 4 gate models landed; old footprint expectations vs COMBAT's new tile-grid `.tres`; TC/Campfire model overhang checks). Not re-run after COMBAT's 01:31 `test_content_models.gd` edit — status unknown |
| Pre-fix runs (`aoe2_docs_suites_final2.log` 01:27–01:36, `final_batchB.log` 01:45–01:51) | loaded stale test files during the 01:31 / 01:43 / 01:52 edits | failures: lake-radius expectations, old fish formula, and resource-pile geometry tests after gold/stone became single nodes — all superseded by the updated tests in §13.1 |

Not run by MAP-DOCS: the full `tests/run_tests.gd` discovery suite, `test_code_hygiene`,
content validator, multiplayer ENet scripts, `test_footprint_collision`,
`test_building_collision_world`, `test_wall_gate`, `test_natural_obstacles_world`,
`test_mountain_world`, `test_skirmish_naval` (all owned by other parts/agents and still being
edited while this snapshot closed). No claim is made about them.

---

## 14. Performance notes (observed, headless probe timings)

`aoe2_docs_probe.gd` timings (ms) for `generate_for_match` + `build_resource_layout` +
`MapOpenness.metrics` + `buildable_space`, seed 317 full capacity, headless. **Current values
are probe 01:52:15** (final contract, single run, includes per-process warm-up; other agents'
test suites were running on the same machine):

| Type | Size | Generate (ms) | Layout (ms) | Openness (ms) | Buildable (ms) |
|---|---|---:|---:|---:|---:|
| mainland | duel | 222 | 40 | 28 | 42 |
| mainland | four | 199 | 109 | 39 | 44 |
| mainland | eight | 582 | 313 | 82 | 60 |
| ponds | duel | 73 | 34 | 30 | 36 |
| ponds | four | 226 | 123 | 55 | 64 |
| ponds | eight | 675 | 389 | 115 | 84 |
| island | duel | 217 | 49 | 19 | 26 |
| island | four | 467 | 135 | 28 | 28 |
| island | eight | 1579 | 538 | 63 | 41 |
| sea | duel | 116 | 84 | 20 | 24 |
| sea | four | 349 | 221 | 40 | 39 |
| sea | eight | 1359 | 1013 | 107 | 56 |
| oasis | duel | 79 | 42 | 27 | 37 |
| oasis | four | 303 | 111 | 36 | 39 |
| oasis | eight | 1335 | 339 | 74 | 61 |


**Probe history:** pre-tile-grid (00:19/00:34) mainland eight 183–185 / 25–26 ms, island
eight 2,904–2,912 / 433–450 ms, sea eight 1,309–1,326 / 950–975 ms, oasis eight 154–156 /
16–17 ms; 01:27 (post edge/fish) island eight 1,648 / 588 ms, sea eight 1,420 / 1,050 ms,
oasis eight 1,078 / 259 ms. Tile-grid tree placement + fish layout roughly doubled generation
and tripled–10× layout time on large presets vs the old polar tree placement.

- Open maps (mainland/ponds/oasis) generate in ~0.07–1.3 s and layout in ~0.03–0.39 s.
- **Island eight / sea eight are the outliers** (island eight ~1.6–3.0 s generate + ~0.54 s
layout; sea eight ~1.4 s + ~1.0 s layout; sea four 0.35 s + 0.22 s; island huge ~2.0 s;
oasis eight 1.3 s + 0.34 s): woodline best-candidate scans (`_find_island_zone`, 0.11 rad /
0.38 m grid, full-circle fallback), fish shoal scans over ocean points (1.1 m step) and
`MAX_ATTEMPTS = 16` validation loops dominate. This happens once at match load / preview
rebuild, not per frame; `test_resource_scarcity::test_generation_performance_and_repeat_determinism`
enforces a 20 s per-generation budget. First optimisation targets if load time matters: cache
zone anchor candidates, prune fish scan candidate sets, memoise definitions per
`(type, seed, size, players)`.
- `MapOpenness.metrics` and `buildable_space` (test/probe only) are 19–115 ms.
- Generation is deterministic and node-free, so results can be memoised safely.

---

## 15. Known limitations and pending work

1. **Mountains/hills placement pending** (MAP-MOUNTAINS, Part 3): zero generated maps carry
   terrain features (probe 01:27: `mountains = 0, hills = 0` on all 15 rows; shots index too);
   `MapOpenness` (`is_hard_blocked`, `obstacle_clearance`, `building_obstacle_clearance`,
   `is_site_buildable`) does not yet count mountain cores/skirts; `MapGenerator._clear_layout`
   does not clear `mountain_*`/`hill_*`; openness/buildable thresholds need re-baselining after
   peaks land. `TerrainShape` + `MapDefinition` fields and `map_resource_layout` mountain
   avoidance guard are already in tree (§10).
2. **New archetypes (superseded)**: this 01:52 snapshot predates the map-count expansion. The
   registry now ships 10 configs (`mainland`, `ponds`, `island`, `sea`, `oasis`, `highlands`,
   `riverlands`, `twin_lakes`, `badlands`, `marshlands`) driven by `MapArchetypeConfig`
   `.tres` files; see [`map_archetypes_config.md`](map_archetypes_config.md) and
   [`map_count_expansion.md`](map_count_expansion.md) for the current contract, schema and
   test results.
3. **Tile-grid building placement landed** (COMBAT-TACTICS, 00:41–01:05, concurrently with
   this snapshot): `scripts/domain/construction/build_grid.gd` (`BuildGrid.TILE_SIZE = 1.1 m`),
   `footprint_collision.gd`, all 40 `data/buildings/*.tres` footprints normalized to whole tile
   multiples (TC 4.4 = 4×4, House 2.2 = 2×2, 3×3 = 3.3 for Stable/Monastery/Siege Foundry/
   University/Workshop/nation halls, 2×2 = 2.2 for Barracks/Archery Range/Blacksmith/Market/
   Mill/Farm/Resource Camp/towers/Campfire, 3×2 for Dock/Shipyard/Field, walls + 4 gate
   variants 2.0×2.0 exempt), `tests/unit/test_build_grid.gd` and `test_footprint_collision.gd`
   present. `MapOpenness` probes (2.2 / 3.3 / 4.4 m) now match real data. Not verified by
   MAP-DOCS: COMBAT's `build_grid.md` / collision / gate docs (not yet in `docs/integration/`
   at 01:33), wall-gate state-machine world wiring, and `test_content_models.gd` expectations
   (see §13). Wars of Zurna's tile classes differ from AoE2 for several buildings — see
   `AOE2_VISUAL_REFERENCE.md` §2.1.
4. **Sea home build space is tight** by design: 19–37 verified 3.3 m slots per spawn (probe
   01:27; range grew with the larger ground and 1×1 trees), TC-buildable area 1.6–2.9 % of the
   map; watch playtests on sea duels. Sea is naval-only (no land path); AI/balance loop does
   not yet exercise sea/island/ponds/oasis at all.
5. **Large-map generation time**: island eight ~1.6–3.0 s generate + ~0.59 s layout; sea eight
   ~1.4 s + ~1.05 s layout; island huge ~2.0 s; sea huge ~2.2 s (probe 01:27 under load).
   Tile-grid tree placement + fish layout roughly doubled generation / tripled–10× layout time
   on large presets vs the old polar tree placement (§14). `test_resource_scarcity` enforces a
   20 s per-generation budget.
6. **Skirmish vs-AI boot passes `player_count = 2`** even for `four`/`eight` map sizes
   (`skirmish_match.gd`), so RTS captures for larger presets show 2-spawn maps; full-capacity
   layouts are shown in the overviews and in `generate_for_match(..., capacity, ...)` tests.
   Multi-human skirmish wiring for 4/6/8 spawns is outside the map-domain pass.
7. **Preview metadata is schematic**, not derived from generated definitions; `MapPreviewModel`
   does not visualise mountains/hills or the live fish/edge changes. Preview `features` strings
   are wrapped by `MapPreviewModel._read_features` as non-drawable feature kinds (shown as text
   chips via `MapTypeCatalog.get_features`).
8. **MAP-VERIFY tests**: both `tests/unit/test_resource_scarcity.gd` (12/12 pass in batch Y,
   incl. fish shoal counts/water coverage, wood stacks as 1×1 tiles, tree tile-scale bands)
   and `tests/integration/test_map_preview_metadata.gd` are in tree and were run. **Open
   failure (1)**: `test_map_preview_metadata::test_spawns_have_buildable_base_space_and_fair_positions`
   fails on `island/six/p6/seed=1` (`central plain buildable fraction 0.16 >= 0.20`); the other
   3 tests of that suite pass. Part 2 assertions include buildable-space thresholds
   (`MIN_CLEARING_BUILD_SLOTS = 8` production slots per spawn, `MIN_TC_SLOTS_PER_SPAWN = 4`,
   `FAIR_LANE_MIN_WIDTH = 6.0`) and the tile-scale tree guard bands.
9. **Balance loop noisy / pre-final-map**: the 5-scenario run (01:21–01:26, 3/5 targets,
   1/5 finished) predates the fish budget expansion, map-edge flush (+16–28 % playable area)
   and single-node gold/stone + tile-bound wood stacks, and coincides with COMBAT-TACTICS
   data/world edits; default batch covers mainland meadow/swamp/desert only. Re-run after the
   map pass settles.
10. **Source-data caveats** (AoE2): 7-vs-8-tile home gold, per-node food amounts and the
    withdrawn tree ratio bands — see `AOE2_VISUAL_REFERENCE.md` §9.
11. **Tree sizing is landed for models + map layout** (3.0–4.5 m tall, 1.6–2.6 m canopy, one
    tree per 1.1 m tile cell): final values pine 4.4 m / 2.1 m, oak 3.6 m / 2.6 m, birch 4.2 m
    / 1.8 m, maple 3.9 m / 2.3 m; biome tree counts/player desert 13, meadow 27, forest 46,
    swamp 50 (mainland; island/sea capped 30/28); zone woodline = 8 tile cells (4×2 or 2×4).
    Outside this pass: `valley_forests.gd` (unchanged) reuses the same species models for
    decorative ring trees at 0.84–1.08× (saplings 0.42–0.56×) — consistent — while its
    non-placeholder fallback merged meshes still document native heights ~5.0–5.8 m; the
    backdrop forest wall silhouette (7–15.5 m rows) is a separate distant backdrop layer and
    was not resized.
12. **Late landings (01:11–01:52)**: `map_fish_layout.gd` (01:26:03), `map_size_preset.gd`
    (01:17:24), `map_edge_void.gd` (01:18:08), `test_valley.tres` (final regen 01:43:44),
    `map_generator.gd` (01:49:41), `map_biome_profile.gd` + `map_resource_layout.gd` +
    `map_tree_layout.gd` + validator (01:43:29), `placeholder_model_factory.gd` wood stack fit
    (01:43:59). `test_fishing_world` (COMBAT) passed 6/6 in batch X at 01:57; an external log
    at 01:24 still showed 2 failing checks while COMBAT iterated, so fishing balance/edge cases
    beyond those 6 tests were not re-verified by MAP-DOCS. Map-preview thumbnails, minimap
    edge handling, wild-animal/fog interplay and the queued MAP-MOUNTAINS placement were not
    re-inspected against the final contract. `docs/integration/build_grid.md` /
    collision / gate docs from COMBAT-TACTICS were still absent at 02:08.


---

## 9b. Mountains & hills on generated maps — MAP-FINISH Part 3 (2026-12-28)

Full contract, probe tables, test results and QA shots: **`docs/integration/map_mountains.md`**.
Summary of what changed after the snapshot above (supersedes "generated maps carry zero mountains"
in the opening caveat and the "pending MAP-MOUNTAINS" notes):

- **Generator/archetypes now populate `mountain_*` + `hill_*` on every map** (5 archetypes × 5 presets
  × player counts, 200-map probe = 0 failures): `scripts/domain/maps/map_mountain_layout.gd` (new)
  runs after ridges/forests (sea: before sea woodlines) with the caller's seeded RNG. Features are
  placed as central-inversion mirrored pairs (`2*centre - c`, equal radius/height), outside the
  central plain, dry, with tiered terrain-features §6 clearances + jittered grid fallback and compact
  rescue pair / central self-mirrored hill. Never fails generation.
- **Counts (measured):** mainland/ponds peaks `2–4 / 4–6 / 6–8 / 8–10 / 10–12` for duel/four/six/
  eight/huge (first pair r 5.0–6.8 m, h 6.2–9.8 m with snow caps ≥ 6 m; later pairs r 3.5–4.8 m);
  hills 2 (duel) or 2–4, r 4.4–8.0 m, heights 0.8–1.8 m, `h/r <= 0.22` + sampled slope ≤ 22°. Oasis
  removes one peak pair (2 / 2–4 / 4–6 / 6–8 / 8–10 peaks). Island: 2–4 / 2–6 / 2–8 / 4–10 / 8–12
  peaks (measured seed 317: 2/6/6/8/10), hills 1–4. Sea: one compact crag + one gentle hill per spawn
  island (`inward` rim, same local offset on every island) + one off-centre central-island peak:
  peaks 2/5/7/9/9, hills 2/4/6/8/8 for duel/four/six/eight/huge; sea crag heights 3.8–5.8 m (no snow).
- **Avoidance/validation:** resource nodes keep `mountain_distance >= 1.0` (validator 0.9), 1×1
  tree/wood cell corners `>= 0.3` (validator 0.25), forest centres stay outside peak footprints and
  woodline zones avoid peaks/hills, connectivity/corridors block mountain cores, validator rejects
  spawns in cores/hill footprints, nodes/tree cells/forests on footprints and non-sea peak cores in
  the central plain. `MapDefinition.validate()` unchanged.
- **`MapOpenness`:** `is_hard_blocked` = water or mountain core; `is_under_cover` = forest/ridge or
  mountain skirt (hills are never blocked or cover); `obstacle_clearance` / `building_obstacle_clearance`
  min with `mountain_distance`; `is_site_buildable` rejects footprints and steep shoulders (>22°).
  Re-baselined mainland thresholds (seeds 1/317/9001): open `four > 0.82` (min 0.835), `six > 0.83`
  (0.842), `eight > 0.86` (0.869), `huge > 0.90` (0.917), blocked `< 0.07` (max 0.055); measured
  metrics: mainland/four open 0.835–0.845, blocked 0.050–0.055, cover 0.104–0.110, constricted
  0.196–0.215, central plain 1.000; island open 0.367–0.433, blocked 0.509–0.529; sea open 0.158–0.240.
  Buildable-space floors still pass (non-sea small buildable ≥ 0.195, sea 0.052–0.120; sea clearing
  slots ≥ 16; central plain buildable ≥ 0.16 non-sea).
- **`data/maps/test_valley.tres`:** authored seed-317 sample = 2 snow-capped peaks
  `(-4.445049, -24.03109)` / `(4.445049, 24.03109)` r 5.549 h 6.2 + 2 hills `(±6.215747, ±10.95304)`
  r 6.409 h 0.985; open area 0.849, central plain 1.000, peak/hill rise 0.96–1.00; matches
  `create_definition(317)` layout (98 nodes); `test_map_domain` height bound adds feature heights and
  slope test skips `mountain_distance < 1.5`.
- **Preview/select:** all five archetype previews add `"Mountains"`, `"Hills"` feature strings
  (catalog/registry chips); `MapPreviewModel.preview_from_definition` + `build_draw_model` draw exact
  generated counts (snow flag for `height >= 6 m`), minimap draws cores/rims/snow dots + hill discs.
- **QA shots:** `/tmp/opencode/map_mountains/` (`01_overview_mainland_duel.png`,
  `03_overview_mainland_four.png` + RTS/close/hill, `06_overview_oasis_four.png` + RTS/close/hill,
  `08_overview_island_four.png` + RTS/close/hill; script `map_mountain_shots.gd`).
- **Tests:** new `tests/unit/test_map_mountains.gd` (8/8) and
  `tests/integration/test_map_mountains_layout.gd` (5/5); updated `test_map_domain.gd` (7/7),
  `test_map_generation.gd` (4/4), `test_multiplayer_map_generation.gd`, `test_map_size_presets.gd`,
  `test_map_archetypes.gd` (batch 21/21), plus forests/tree-chopping/seeded/runtime/resource-variety
  (14/14). Read-only MAP-VERIFY suites pass 20/20 (`test_resource_scarcity` 12/12,
  `test_map_preview_metadata` 4/4 with 180 non-fatal helper script errors from its stale 3-gold/2-stone
  home indexing, `test_map_coverage` 4/4); bounds-void 8/8, preview-terrain 3/3, minimap-terrain 3/3;
  content validator 0 errors/warnings over 197 `.tres`; hygiene 4/4. Three TERRAIN-FEATURES/ENV tests
  that treat `test_valley.tres` as an empty-feature legacy fixture fail because the authored valley
  now carries the sample features (exact snippets/fixes in `map_mountains.md` §9.1).
