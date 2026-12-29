# Map Density & Natural Tree Barriers Wave (2026-12-29)

Map-domain-only wave (scripts/domain/maps/*.gd + data/maps/archetypes/*.tres).
No application, presentation, entity, test-config or docs outside this report
were changed. No commit/push was performed by this subagent.

## What changed

- **Adaptive field extras** (`MapBiomeProfile` + new `MapDensityResources`):
  neutral outer/mid-map gold clusters, stone clusters, wild 4-bush berry
  patches, deer herds, neutral boar pairs and wild timber stacks. Counts are
  pair-even and scale with size-preset base table × archetype
  `resource_multiplier` × biome factor (meadow 1.0, forest 1.12, swamp 1.18,
  desert 0.84) × dry-land fraction (`land_area_factor`, ocean/island limited
  land) × mild player factor. Extras are placed on centre-mirrored emptiest dry
  land cells (independent-anchor fallback for asymmetric ocean islands), keep
  the extra spawn clearance ring and never touch the AoE2-like home opening.
- **Fish budget**: added adaptive `fish_field_bonus` on top of the existing
  home/contested/neutral-island budget, still capacity-capped by real navigable
  water. Home fish/contested formulas and shoal spacing are unchanged.
- **Deterministic coverage gap-fill**: `gap_fill_tree_budget` copses (2–6 tree
  1x1-tile shapes) placed at the emptiest dry-land coverage cells (chamfer
  density field over all non-fish nodes). Can lightly seed the previously empty
  central plain; buildable/open-space validator gates still decide acceptance.
- **Natural tree barriers / passes** (`MapTreeBarriers`): dominant 2 or 4
  two-segment gentle tree-line arcs on the 1.1 m lattice attaching to forest
  rims, lake/pond/ocean shores, mountain/ridge skirts or map edges, extending
  across the emptiest outer/mid land and staying outside the central battle
  plain. Each barrier carries a deliberate **5.0–9.5 m clear pass gap**
  (builder targets 5.5–8.5 m); separate barrier chains must keep >= 5.0 m
  clear. Barrier trees are tagged `feature=&"barrier"`, `barrier_id`,
  `segment_id`; a chain is 24..194 trees depending on size/biome/archetype
  (small ocean maps below 16 barrier trees get none).
- **Validator upgrades** (`MultiplayerMapValidator` + new
  `MapCoverageMetrics`): barrier budget/tag/segment-connectivity/pass-gap audit,
  chain separation pass gap, and a tree-aware 1.1 m tile-grid connectivity
  audit (water/mountains/ridges + all tree/wood tiles block). Land maps require
  all spawns, the central plain and every non-tree land resource node in the
  spawn network and >= 55% of terrain walkable area remaining; ocean maps
  require viable spawn/resource free components (no sealed pockets).
- **Tree density contract fix** (`MapBiomeProfile.tree_profile`): archetype
  `forest_density_multiplier` now genuinely scales extra clumps (repeats up to
  8 clumps when >1, shrinks clump/stragglers when <1) instead of only capping
  the existing array. Trees per player still follow biome profiles
  (desert << meadow < forest <= swamp).
- **Cache/fingerprint**: `MapResourceLayout.LAYOUT_SCHEMA_VERSION = 2` added to
  `_definition_fingerprint` so prepared-map caches invalidate; `last_failure`
  strings stay stage-level (`extra_resources`, `gap_fill_groves`, `barriers`).
- **Archetype `.tres` tuning**: resource_multiplier / forest_radius_scale /
  forest_density_multiplier now explicit on all 10 archetypes:

| Archetype | resource_mult | forest_radius_scale | forest_density_mult |
|---|---:|---:|---:|
| mainland | 1.0 | 1.0 | 1.0 |
| ponds | 1.15 | 1.0 | 1.05 |
| island | 1.1 | 1.05 | 1.05 |
| sea | 1.15 | 1.0 | 1.0 |
| oasis (desert) | 0.85 | 0.95 | 0.85 |
| highlands | 1.05 | 1.03 | 1.08 |
| riverlands | 1.5 | 1.04 | 1.15 |
| twin_lakes | 1.4 | 1.04 | 1.12 |
| badlands (desert) | 0.9 | 0.95 | 0.8 |
| marshlands (swamp) | 1.3 | 1.05 | 1.2 |

## Metrics definition

- **largest empty gap** (`gap_max`): over dry-land samples inside
  `playable_bounds` (grid step `max(3, max_extent/44)` m), the maximum distance
  from a sample to its nearest non-fish layout node (tree/wood/berry/sheep/boar/
  deer/gold/stone). `gap_outer` excludes the central battle plain.
- **cover12 / cover8**: fraction of dry-land samples within 12 m / 8 m of a
  non-fish node. `open_fraction` / `forest_coverage` = existing `MapOpenness`
  metrics (forest coverage = zone disc area / bounds area).
- **barrier pass gap**: nearest tree-cell centre distance between a barrier's
  two segments (or two chains) minus tile size 1.1 m (clear walking width).
- **buildable / structure / center**: existing `MapOpenness.buildable_space`
  fractions for house/structure/large footprints and central-plain structure
  buildable fraction.

## Before / after (seed 11, capacity player count, 10 archetypes × 5 sizes)

Baseline was captured from unmodified HEAD (`fb96e79`) using the same
sweep/harness script; after rows are the same maps after this wave.

| Archetype | Duel | Four | Six | Eight | Huge |
|---|---|---|---|---|---|
| mainland | 138→208 n / 38→22 g | 271→370 / 39→19 | 380→538 / 45→21 | 538→752 / 48→22 | 587→889 / 49→27 |
| ponds | 138→210 / 52→20 | 271→375 / 52→23 | 380→544 / 45→21 | 538→763 / 47→24 | 587→905 / 64→26 |
| island | 114→169 / 43→17 | 232→298 / 35→17 | 350→441 / 38→17 | 469→594 / 37→19 | 479→656 / 50→23 |
| sea | 114→149 / 18→15 | 223→294 / 20→15 | 332→424 / 18→15 | 442→568 / 17→17 | 452→630 / 35→21 |
| oasis | 138→198 / 50→21 | 271→351 / 43→22 | 380→509 / 42→21 | 538→700 / 46→22 | 587→819 / 52→27 |
| highlands | 214→300 / 53→20 | 423→548 / 41→20 | 632→832 / 42→20 | 886→1154 / 42→19 | 1019→1407 / 47→24 |
| riverlands | 214→331 / 40→16 | 425→590 / 40→17 | 634→876 / 42→16 | 890→1220 / 46→18 | 1023→1485 / 44→20 |
| twin_lakes | 214→305 / 40→22 | 425→586 / 28→16 | 634→872 / 37→17 | 889→1213 / 45→18 | 1023→1474 / 48→20 |
| badlands | 138→194 / 49→23 | 271→347 / 40→21 | 380→504 / 46→21 | 538→693 / 49→24 | 587→802 / 53→27 |
| marshlands | 358→505 / 34→16 | 664→883 / 32→17 | 1017→1345 / 36→15 | 1420→1868 / 37→16 | 1613→2228 / 48→18 |

`n` = total layout nodes before→after, `g` = largest empty gap (m) before→after.

### Aggregate 50-map before→after

| Metric | Before | After |
|---|---:|---:|
| Avg total nodes | 509.6 | 698.3 (+37%) |
| Avg trees | 343.6 | 472.0 (+37%) |
| Avg largest empty gap | 41.7 m | 19.9 m |
| Max largest empty gap | 63.7 m | 27.0 m |
| Avg outer gap | 40.9 m | 19.7 m |
| Dry-land cover within 12 m | 0.53 | 0.84 |
| Dry-land cover within 8 m | 0.37 | 0.58 |
| Avg open area fraction | 0.791 | 0.789 |
| Avg forest zone coverage | 0.046 | 0.048 |
| Avg buildable fraction | 0.68 | 0.66 |
| Avg structure-buildable fraction | 0.65 | 0.62 |
| Avg center-buildable fraction | 0.77 | 0.74 |
| Total finite/forage yield | 4,131,884 | 5,637,500 (+36%) |

Node count / yield by kind (50 matched maps):

| Kind | Count before→after | Yield before→after |
|---|---|---|
| tree | 17,180→23,600 (+37%) | 1,930,605→2,651,247 (+37%) |
| wood stack | 560→758 (+35%) | 53,168→71,861 (+35%) |
| berry | 1,680→2,640 (+57%) | 209,880→329,956 (+57%) |
| sheep | 2,240→2,240 (home only) | 224,000→224,000 |
| boar | 560→696 (+24%) | 190,400→236,640 (+24%) |
| deer | 840→1,434 (+71%) | 117,600→200,760 (+71%) |
| gold | 1,060→1,540 (+45%) | 800,551→1,090,213 (+36%) |
| stone | 720→1,116 (+55%) | 413,680→565,223 (+37%) |
| fish | 640→892 (+39%) | 192,000→267,600 (+39%) |

Home opening composition per spawn (sheep 8, boar 2, 6-bush berries, 3-deer
herd, 3 home gold, 2 home stone, 2 wood stacks, biome woodlines) is unchanged;
all listed gains are neutral field extras, gap-fill copses/barriers and fish/
tree density tuning.

## Full headless sweep (final code)

Matrix: all 10 archetypes × 5 sizes (duel, four, six, eight, huge) × 4 seeds
(11, 12, 13, 14) × every applicable player count 2/4/6/8 (duel 2; four 2,4;
six 2,4,6; eight 2,4,6,8; huge 2,4,6,8) = **560 maps**.

- **0 failures / 560 valid definitions + resource layouts** (`MultiplayerMapValidator.validate(def, true)` empty).
- Largest gap across all 560: avg **21.7 m**, max **33.1 m** (baseline matched
  avg 41.7 / max 63.7); outer gap avg dropped from 40.9 to 19.7 m.
- Worst remaining safety margins across all 560:
  land buildable **0.71** (min 0.30), structure **0.64** (min 0.25), large
  **0.57** (min 0.20), center buildable **0.75** (min 0.30), spawn clearing
  open **0.80** (min 0.80), clearing build slots **115** (min 30), min spawn
  lane **11.4 m** (min 10.0), forest coverage max **0.092** (max 0.22), land
  open fraction min **0.86** (min 0.78).
- Ocean maps: min island open fraction **0.66** (min 0.55), min island
  structure-buildable **0.34** (min 0.22), min island open combat diameter
  **19.3 m** (min 18.0 / 18.0).
- Tree barriers: placed on 558/560 maps (2 small sea duel maps below min
  budget); chains are 2 or 4 (avg 3.37), avg 76.5 barrier trees when present;
  pass gaps min **5.50 m**, avg **6.79 m**, max **9.28 m** (contract 5.0–9.5 m).
- Generation time (4 parallel sweep workers + other agents on shared CPU):
  avg 3.13 s, p95 7.71 s, max 18.84 s (marshlands huge 8p). Baseline avg on
  the same 50-map subset was roughly 1.6 s; added cost is field/grove/barrier
  placement plus tree-aware connectivity validation.

## Validation commands & results

- `for f in map_density_resources map_tree_barriers map_coverage_metrics map_biome_profile map_resource_layout multiplayer_map_validator; do godot --headless --path . --check-only --script res://scripts/domain/maps/$f.gd; done` → **all rc=0**.
- `godot --headless --path . --script res://tools/run_content_validation.gd` → **PASSED (0 errors, 0 warnings), 218 `.tres`, 9 registries/174 entries**.
- `SUITES="res://tests/unit/test_code_hygiene.gd" godot --headless --path . --script res://tests/run_suites.gd` → **4/4 PASS** (typed public APIs, size budget, discoverability, no debug/TODO/FIXME/HACK).
- `git diff --check -- scripts/domain/maps data/maps/archetypes` → clean.
- Full 560-map sweep (above) → **0 failures**. No full test suites/export run (deleted/out of scope per task).

## Preview screenshots

Not captured: the supplied X11 display check
`DISPLAY=:99 XAUTHORITY=/tmp/xvfb-run.uXKWpY/Xauthority xdpyinfo` failed
(X11 unavailable during this run; concurrent agents were also loading CPU).
Headless metrics/validation above are the evidence.

## Risks / notes

- Huge marshlands/forest/swamp layouts are much denser (up to ~2.2k nodes,
  1.8k trees) and generation can reach ~8–19 s on shared CPU; runtime entity
  counts and world-build cost on lowest-end targets should be watched.
- Gap-fill copses can place sparse cover inside the central plain (island
  archetype keeps its central plain blocked by existing rule); validator
  center-buildable/open-space gates keep it comfortably above thresholds.
- Ocean maps scale extras by `land_area_factor`, so sea/island get fewer field
  clusters than land maps (neutral islands are used when spawn islands are
  crowded); the 2 small sea duel cases intentionally skip barriers.
- Baseline measurements exist only for seed 11 at capacity player count (50
  maps); the full 4-seed/multi-player sweep covers after-state validation.
