# Map Island Expansion (4x area + large size-driven islands + open-space guarantee)

Date: 2026-12-28. Scope: `scripts/domain/maps/**`, `scripts/infrastructure/map_type_catalog.gd`,
`data/maps/test_valley.tres`, map tests and map docs.

> **Archetype count update:** this expansion originally shipped 5 archetypes
> (`mainland`, `ponds`, `island`, `sea`, `oasis`). The registry now exposes **10
> config-driven archetypes** (`+ highlands, riverlands, twin_lakes, badlands,
> marshlands`) from `data/maps/archetypes/*.tres`; island/sea size-driven counts,
> open-space thresholds, presets and `test_valley.tres` below are unchanged. See
> [`map_archetypes_config.md`](map_archetypes_config.md) and
> [`map_count_expansion.md`](map_count_expansion.md).

## 1. Expanded map sizes (all presets 2x linear / exact 4x area)

`MapSizePreset` description labels stay `2 Players`, `4 Players`, `6 Players`, `8 Players`, `Huge`
(descriptions now name the expanded dimensions). `ground_size == playable_size` for every preset.

| Preset | Old ground (m) | New ground (m) | Area | Ring radius | Subdiv | Resource mult |
|---|---|---|---|---|---|---|
| duel (2P, default/Test Valley) | 72×66 | **144×132** | 4x (19,008 m²) | 37.0 | 40 | 1.00 |
| four (4P) | 90×82 | **180×164** | 4x (29,520 m²) | 52.0 | 48 | 1.25 |
| six (6P) | 110×100 | **220×200** | 4x (44,000 m²) | 67.0 | 60 | 1.50 |
| eight (8P) | 136×124 | **272×248** | 4x (67,456 m²) | 85.0 | 72 | 1.75 |
| huge (8P) | 176×162 | **352×324** | 4x (114,048 m²) | 112.0 | 84 | 2.00 |

- `feature_scale = 2.0` on every preset scales lake/pond/river/ridge radii (lake 8.4–10.4 m,
  huge 10.4–12.8 m; river width 5.2–6.4 m; ford radius 5.6 m; ridge radius 5.2–6.4 m with low
  0.55–0.75 m height; ponds 5.6–8.0 m radius) while same-shape terrain features stay visible.
- Terrain mesh subdivisions 40/48/60/72/84 (cell ~3.5–3.8 m; feature maps refine 2x to ~1.8 m)
  keep collision/nav bake vertex cost bounded (huge collision grid 252 vs legacy 240, feature grid
  168 vs legacy 160) so `TestValleyMap.rebuild_for_definition` stays under its 15 s budget on
  huge maps. Fog/preview/minimap/terrain grids derive from `ground_size`/`playable_bounds`.
- `data/maps/test_valley.tres` regenerated from `MapGenerator.create_definition(317)` at 144×132
  (`terrain_subdivisions = 40`, 2 peaks + 2 hills, 6 woodline zones, 158 canonical layout nodes).

## 2. Large islands, fixed size-driven counts (independent of player count)

Every ocean map stores all islands in `land_centers`/`land_radii`; geometry depends only on
size preset + seed, never on `player_count`. All habitable islands are large settlement islands
(spawn-island land radius 30–40 m = 60–80 m diameter; satellites/main 26–90 m radius).

| Preset | Sea total islands | Sea primary spawn slots | Sea spawn island r | Sea central island r | Island archetype total | Main island r | Satellite r | Satellite count |
|---|---|---|---|---|---|---|---|---|
| duel | 2 | 2 | 30 m | – | 1 | 54 m | – | 0 |
| four | 4 | 4 | 31 m | – | 2 | 45 m | 26 m | 1 |
| six | 6 | 6 | 30 m | – | 3 | 58 m | 28 m | 2 |
| eight | 8 | 8 | 31 m | – | 4 | 70 m | 28 m | 3 |
| huge | 9 | 8 (+1 central contested) | 40 m | 34 m | 5 | 90 m | 34 m | 4 |

- **Sea (`sea`)**: primary islands sit on an inset ellipse ring (duel/four at 0°, six at 30°,
  eight/huge at 22.5° + ±0.12 rad seeded jitter) sized so `r*1.1 + 0.65 m` stays inside bounds and
  adjacent islands keep a navigable ocean channel (`>= (r1+r2)*1.06`, measured ~4–20 m). Spawn
  slots pick evenly spaced primary indices `floor(slot * P / m)` for `m` players, so opposite
  teams receive opposite islands when possible; unused primary islands and the huge central
  island stay neutral.
- **Island (`island`)**: spawns remain on the shared main island (land-connected ring at
  `0.52 * main_radius`); neutral satellites sit at the inset-rectangle corners (one seeded corner
  for 1, opposite pair for 2, three consecutive corners for 3, all four for 4), separated from
  the main island by ship channels (9.5–61.5 m gap). Mountains/hills stay on the shared main
  island so satellites remain open.
- **Neutral-island content**: every spawn-less island gets its own neutral woodline zone
  (`MapBiomeProfile.expected_forest_zone_count` = spawn zones + neutral islands; 16 trees for
  meadow/forest/swamp, 8 for desert), one offshore fish shoal (`fish_total(..., neutral_islands)`
  +1 per neutral island) and contested gold/stone clusters prefer neutral islands first.
- Archetype descriptions/previews updated: sea = "Size-scaled archipelago of large settlement
  islands, naval crossings." / island = "Large shared island plus size-scaled neutral satellite
  islands."; no "one island per player" wording remains.

## 3. Open-space guarantee (settlement + army combat)

`MapOpenness` exposes `OPEN_SPACE_THRESHOLDS` / `thresholds()`, `island_metrics()`,
`open_space_report()` and `validate_open_space(definition, layout)`. `MultiplayerMapValidator`
(and the duel generator's `_layout_is_valid`) reject candidates that fail these rules, so the
generator's deterministic retry loop never returns a cramped map. Placement rules already keep
spawn clearings free of nodes/trees/mountains/hills and every woodline/mountain check keeps
clearances, so accepted maps keep large open ground.

| Metric (per spawn unless noted) | Threshold | Measured seed 317 samples |
|---|---|---|
| spawn clearing radius | >= 8.0 m | 9.0 / 10.5 / 11.5 / 12.5 / 14.5 m |
| spawn clearing open fraction | >= 0.80 | 0.98–1.00 |
| spawn clearing production build slots | >= 30 | 148–441 |
| land map open area fraction | >= 0.78 | mainland 0.89–0.94, ponds 0.90 |
| land map blocked fraction | <= 0.10 | 0.02–0.04 |
| land map forest coverage fraction | <= 0.22 | 0.03–0.05 |
| land map small/structure/large buildable fraction | >= 0.30 / 0.25 / 0.20 | 0.77–0.93 / 0.73–0.91 / 0.73–0.89 |
| land central plain buildable fraction | >= 0.30 | 0.94–0.99 |
| min spawn-pair open lane width (land) | >= 10.0 m | 17.7–27.7 m |
| ocean island radius (every island) | >= 24.0 m | 26–90 m (sea 30–40, central 34) |
| habitable island open fraction | >= 0.55 | spawn 0.71–0.92; neutral 0.94–0.98 |
| habitable island buildable fraction | >= 0.22 | spawn 0.50–0.79; neutral 0.86–0.92 |
| island blocked fraction | <= 0.12 | 0.00–0.04 |
| island open combat circle diameter | >= 18 m (spawn islands) / 18 m neutral | spawn 20.5–33.6 m; neutral 28–54 m |

## 4. Resource, forest and mountain scaling

- Home resources per spawn stay on the AoE2 scarcity contract (1 gold, 1 stone, 6 berries,
  3 near + 1 far sheep, 1 boar, 3 deer, 2 wood stacks); bands are offsets from the enlarged
  `CLEARING_RADIUS` (9.0/10.5/11.5/12.5/14.5 m) **except the 3-sheep home cluster**: its
  anchor band is absolute from the spawn camp (`SHEEP_NEAR_BAND = 6.2..6.9 m`, cluster ring
  reach 1.305 m => sheep centers 4.9..8.2 m, inside `LivestockRules.CLAIM_RADIUS = 9.0 m`) so
  starter sheep auto-claim at match start (see §5c); the single far sheep stays beyond the
  clearing + 6.6..8.6 m as a wild expansion sheep.
- Tree budgets double per player to keep expanded maps populated: meadow 3×16+6 = 54
  trees/player (108 duel, 432 eight), forest 3×16+4+4×10 = 92, swamp 3×16+4+6×8 = 100, desert
  2×8+6+4 = 26. Ocean archetypes cap extra clumps to 2×5 (forest/swamp 62/player) and add one
  neutral woodline per neutral island. Woodline zones are 16-tree compact 8×2 tile strips inside
  enlarged forest discs (`FOREST_RADIUS_HOME 6.2–7.2`, `SIDE 6.1–6.9`, `EDGE 6.7–7.7`).
- Fish budget scales with map size: contested base doubled (`4`), `FISH_MIN_TOTAL = 12`, plus
  +1 per neutral island (mainland totals duel 12, four 12, six 16, eight 21, huge 22; ocean totals
  add 1–6 neutral-island shoals).
- Mountains/hills: mirrored pairs keep the size ladder (duel 1–2 pairs, four 2–3, six 3–4, eight
  4–5, huge 5–6) with larger footprints (big r 6.8–9.2, small r 4.7–6.4, snow-cap height up to
  9.8), hill pairs 1/2/2/3/4 with radii 5.6–10.0 m and gentle <=0.22 h/r; clearances from
  spawns/water/forests/ridges/fords scale accordingly. Sea keeps one coastal crag + one hill per
  spawn island (scaled 3.0–4.9 m) plus one off-centre peak on the huge central island; neutral
  islands stay open.
- Ridges stay low (h 0.55–0.75 m) with scaled footprint 5.2–6.4 m and gaps 13–17 m.

## 5. Tests & evidence

- New `tests/unit/test_map_island_expansion.gd`: 7 tests — exact 4x area/ring/subdiv/preset
  table; fixed island counts identical for 2..capacity players on same size/seed; every habitable
  island meets radius/open/buildable/blocked/open-combat-diameter/clearing thresholds; neutral
  islands have woodline, forest zone, fish and buildable land; fair team-paired sea spawn slots
  and island ship channels; determinism/seed sensitivity; authored `test_valley.tres` expanded
  features/canonical layout/open-space acceptance.
- Updated: `test_map_size_presets.gd`, `test_map_domain.gd`, `test_map_generation.gd`,
  `test_multiplayer_map_generation.gd`, `test_map_archetypes.gd`, `test_map_mountains.gd`,
  `test_map_mountains_layout.gd`, `test_map_preview_metadata.gd`, `test_map_coverage.gd`,
  `test_resource_scarcity.gd`, `test_forests.gd`, `test_tree_chopping.gd`. Loops were trimmed to
  compact seed/size sets to keep targeted suite runtimes reasonable.
- Rendered overview/near-base screenshots: `/tmp/opencode/map_island_expanded/` (1600×900):
  duel mainland overview, island/duel + island/four overviews + RTS base, sea/duel + sea/four +
  sea/huge overviews, sea spawn RTS base.
- Validator: `tools/run_content_validation.gd` 0 errors / 0 warnings; `test_code_hygiene.gd`
  last.

## 5b. Island edge fixes (follow-up, 2026-12-28)

Two pre-existing island edge failures were fixed in the map domain without
changing preset sizes/island counts/open-space thresholds or tests:

- **Central plain buildable fraction (island/four seed 317):** home resource
  clusters (berries/sheep/wood/deer) and tree cells could spawn inside the
  compact island central plain because 4-player spawns sit close to the
  centre. `MapResourceLayout._node_ok` and `MapTreeLayout._tree_cell_terrain_ok`
  now keep resource nodes / tree cells outside
  `MapOpenness.central_plain_radius() + 0.5 m` on `island` maps. Measured
  `center_buildable_fraction`: **0.130 → 0.935** (threshold 0.15); layout stays
  321/321 nodes with 13 forest zones.
- **Tight 8-player shared island woodlines (island/eight seed 4):** the narrow
  preferred-sector scan in `_find_island_zone` could not fit 3 of 24 spawn
  woodlines around crowded bases, so `_island_forests` failed all retries and
  generation fell back to an empty meadow map (0 forest zones). Added
  deterministic full-circle fallback scans (`_find_island_zone_fallback`,
  `_find_neutral_zone_fallback`) that keep the same zone radius, spacing,
  terrain/water/central-plain clearance and nearest-spawn limit rules; the
  existing scan is still tried first so previously valid maps are unchanged.
  Measured island/eight seed 4: **27 forest zones** (24 spawn + 3 neutral,
  biome forest), layout 717/717, `center_buildable_fraction` 0.913.
- Compact probe: island all 5 sizes × seeds [3,4,5,317] + sea seeds [317,4]
  (capacity and 2-player `four`/`eight`): **0 failures**; validator accepts
  all; `test_map_preview_metadata::test_spawns_have_buildable_base_space_and_fair_positions`,
  `test_resource_scarcity::test_biome_tree_density_and_species_proportions`,
  `test_map_island_expansion`, `test_map_coverage`, `test_map_archetypes`
  all pass.

## 5c. Peak snow-cap + home sheep claim band (follow-up, 2026-12-28)

- **Island/eight peak < 6 m (seed 317, pre-existing 5.37 m):** on crowded
  shared islands the pair-0 snow-cap footprint could be skipped while smaller
  flank pairs still placed, leaving no peak >= 6 m. `MapMountainLayout`
  now tracks whether a snow-cap pair placed and tries snow-cap fallback radii
  5.4/4.8 m (`_snow_mountain_height`: h >= 6.0 m, h/r <= 1.28) for pair 0
  before/after flank pairs, keeping h/r 0.75–1.30 and all clearances. Measured
  island/eight seed 317: **max peak 5.37 → 6.57 m**, 8 peaks (heights
  6.57/5.60/4.75/5.33 per mirrored pair), pairs 4 within 4–10 range; island/six
  seed 5 and island/eight seed 5 now also have snow caps (probe 0 failures
  across island/sea × sizes × seeds [3,4,5,317,4243], sea peak bounds intact).
- **Home sheep claim band:** after the 4× expansion the near-sheep cluster used
  clearing-relative offsets (clearing 9–14.5 m + 3.1..4.2 m) → centers
  11.9–16.9 m from spawn, outside `LivestockRules.CLAIM_RADIUS = 9.0 m`, so no
  starter sheep auto-claimed. `MapBiomeProfile.SHEEP_NEAR_BAND` is now the
  absolute anchor band **6.2..6.9 m**; `MapResourceLayout._place_near_sheep_cluster`
  places the equilateral 3-sheep cluster (2.26 m sides, rng/anchor/spacing
  contract preserved) with a spawn-clearance override (>= 3.2 m from every
  spawn) while still respecting dry land/ford/water/mountain/ridge/pass/forest
  zone/spacing/occupied-node rules. Measured across all 10 archetypes × 5
  presets seed 317: near-sheep center distance **4.93..8.20 m** (max 8.2 m,
  worst `twin_lakes/eight`); all `MapOpenness.validate_open_space` thresholds
  still pass (spawn clearing open/slots unchanged contract). Match-start probe
  (Test Valley, non-AI): owners `{1: 3, 2: 3, 0: 2}` — 3 home sheep auto-claim
  per nation at 5.3–7.9 m from TC, 1 far sheep per base stays wild. Claim
  radius/world rules untouched.

## 6. Known limitations / hand-offs

- `scripts/entities/test_valley_map.gd` and presentation grids derive from `MapDefinition`
  bounds/size; no hardcoded old dimensions remain in map domain. Camera/world/HUD files owned by
  other agents were not edited; any camera max zoom / fog cell budget tuning for 352×324 huge
  maps should be verified in their own passes (see report snippet if applicable).
- `TestValleyMap` world rebuild/nav-bake tests are heavier on huge maps (~200 ms generation,
  multi-second nav bake); runtime budget assertions were kept at 15 s per rebuild.
- Historical docs with old 72×66 tables (`aoe2_visual_layout.md` legacy sections,
  `map_mountains.md` probe tables, `map_bounds_void.md` bounds snippet) were updated for the new
  preset table and cross-reference this file for the expansion; older per-seed measurement tables
  there remain archived baseline snapshots from the pre-expansion map size.
