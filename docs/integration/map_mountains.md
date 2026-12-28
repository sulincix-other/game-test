# Map Mountains & Hills — Generated Terrain Features (MAP-FINISH Part 3)

Date: 2026-12-28
Scope: populate `mountain_*` / `hill_*` fields on **every** generated map (all 5 archetypes ×
5 presets × player counts), archetype-appropriate placement, deterministic mirror fairness,
clearance/avoidance integration (`MapOpenness`, resource/tree/forest/fish layout, validator),

> **2026-12-28 expansion:** presets doubled to 144×132 / 180×164 / 220×200 / 272×248 / 352×324. Mountain footprints scale to big r 6.8–9.2 m, small r 4.7–6.4 m (h/r 0.75–1.30, snow cap ≥ 6 m), hill pairs 1/2/2/3/4 with radii 5.6–10.0 m; clearances (spawn core+14 / tier core+10, lake/river shoulder 22, pond 10, ford 13, pass 7) were raised for the larger clearings. Sea keeps 1 crag (r 2.8–5.0 m) + 1 hill (r 2.7–4.9 m) per spawn island plus 1 central peak on huge. Tables below are legacy pre-expansion probe baselines unless updated; see [`map_island_expansion.md`](map_island_expansion.md).
>
> **Snow-cap follow-up (crowded shared islands):** when pair 0's snow-cap footprint is squeezed out while smaller flank pairs still fit, `MapMountainLayout._populate_land` now guarantees one snow-cap pair via fallback radii 5.4/4.8 m (`_snow_mountain_height`, h ≥ 6.0 m, h/r ≤ 1.28) and still enforces the 0.75–1.30 h/r band, mirrored fairness and clearances. Measured island/eight seed 317 max peak **5.37 → 6.57 m** (8 peaks: 6.57/5.60/4.75/5.33 per mirrored pair); island/six & island/eight seed 5 now also carry snow caps; sea crag bounds (h ≤ 5.9 m) unchanged.

authored `data/maps/test_valley.tres` sample, preview/select `Mountains`/`Hills` feature chips,
new/updated tests, rendered QA shots. No edits to `terrain_shape.gd`, `valley_mountains.gd`,
`test_valley_map.gd`, `skirmish_world.gd`, UI/menu files or MAP-VERIFY test files. No git
commit/push.

User request: *"haritaya doğal engebeler dağlar ve yükseltiler ekle. dağlardan geçilemesin."*
(continued from TERRAIN-FEATURES `docs/integration/terrain_features.md` §2–§9: MapDefinition
fields + validation, `TerrainShape` height/predicates, `ValleyMountains` rendering, minimap /
preview draw model).

## 1. Files

| File | Role |
|---|---|
| `scripts/domain/maps/map_mountain_layout.gd` (new) | `MapMountainLayout`: deterministic planner (`populate`, `clear`, `target_pairs`, height/clearance helpers, mirrored pairs + sea island planner, jittered grid fallback, hill slope guard) |
| `scripts/domain/maps/map_generator.gd` | `_clear_layout` clears features; `_try_generate` populates after forests/ridges; `_corridor_blocked` counts mountain cores (+2.5 m); `_is_dry_land` / `_forest_zone_ok` / `_forest_feature_clearance` avoid peaks & hills |
| `scripts/domain/maps/multiplayer_map_builder.gd` | `prepare_template` clears features; `try_generate` populates after forests; `_connect_blocked` blocks mountain cores (+0.75 m); forest checks avoid features |
| `scripts/domain/maps/map_archetype_builder.gd` | ponds/oasis/island populate after forests (before connectivity); sea populates before sea woodlines (each island uses the same local offset) |
| `scripts/domain/maps/archetypes/*.gd` | preview `features` add `"Mountains"`, `"Hills"` (all five archetypes) |
| `scripts/domain/maps/map_openness.gd` | `is_hard_blocked` adds mountain cores; `is_under_cover` adds mountain skirts (hills stay open); `obstacle_clearance` / `building_obstacle_clearance` min with `mountain_distance`; `is_site_buildable` rejects footprint/skirt and steep shoulders (>22°) |
| `scripts/domain/maps/map_resource_layout.gd` | `_node_ok` rejects `mountain_distance < 1.0` (on top of core+1.2) |
| `scripts/domain/maps/map_tree_layout.gd` | 1×1 tree/wood cell corners reject `mountain_distance < 0.3` |
| `scripts/domain/maps/multiplayer_map_validator.gd` | spawns outside cores/hill footprints; non-tile nodes `mountain_distance >= 0.9`; tree cell corners `>= 0.25`; forests outside footprints; open-field mountains outside central plain; layout loops unchanged |
| `data/maps/test_valley.tres` | authored seed-317 sample: 2 snow-capped peaks + 2 gentle hills (matches `MapGenerator.create_definition(317)` exactly) |
| `tests/unit/test_map_mountains.gd` (new) | 8 domain tests (matrix, clearances, fairness, sea, openness, preview/catalog, reachability, determinism/authored/perf) |
| `tests/integration/test_map_mountains_layout.gd` (new) | 5 integration tests (archetype×preset matrix, layout avoidance/fish, preview/select pipeline, buildable/openness thresholds, partial player counts) |
| `tests/unit/test_map_generation.gd`, `test_map_domain.gd`, `test_multiplayer_map_generation.gd`, `tests/integration/test_map_archetypes.gd` | existing tests updated for populated features + re-baselined thresholds |
| `docs/integration/map_mountains.md` (new), `docs/integration/aoe2_visual_layout.md` (§9b) | this contract + pointer/numbers |

Untouched by contract: `scripts/domain/maps/terrain_shape.gd`, `scripts/presentation/environment/valley_mountains.gd`,
`scripts/entities/test_valley_map.gd`, `scripts/application/services/skirmish_world.gd` (COMBAT already
blocks `is_terrain_blocked(..., -radius)`; building-placement slope rule remains the COMBAT follow-up
in `terrain_features.md` §7).

## 2. Planner pipeline (`MapMountainLayout`)

`MapMountainLayout.populate(definition, archetype_id, rng)` is called once per generation attempt after
spawns, water, fords, ridges and forests are placed (sea: after sea islands/ridges, **before** sea
woodlines so every spawn island can reuse the same local peak/hill offset):

1. `clear(definition)` empties all six arrays.
2. `_populate_land` (mainland/ponds/oasis/island):
   - draws `target_pairs(size, archetype, rng)`: `mountain_pairs = rand(min..max)` from `SIZE_CONFIG`
     (oasis places one fewer pair, minimum 1), `hill_pairs = 1` (duel) or `2` (four..huge);
   - per mountain pair: draws radius/height (first pair = big range + guaranteed `h >= 6.2` snow cap,
     later pairs = small range), tries random candidates (`_propose_candidate`: 1/4 uniform rect, 3/4
     centre-polar ring so single-island annuli are sampled), validates candidate **and** its central
     inversion `2*centre - c` (`_mountain_spot_ok`, `_pair_spacing_ok`) across tiers 0→3; if the pair
     fails, retries smaller fallback radii; failed pairs are skipped (count stays inside the range);
   - if no pair placed: rescue compact mirrored pair (r 3.9 / 3.2) scanned on a jittered grid;
   - hills: same mirrored pair flow over tiers 0→2, small-pair fallback (4.4 / 4.0), then a single
     self-mirrored hill at the exact playable centre if no pair fits;
   - every helper (`_try_place_mirror_*`) ends with `_scan_mirror_candidate`, a jittered grid scan
     (step `>= 1.2 m`, `<= ~34` cells per axis, shuffled rows, first hit) so small duel/island pockets
     are never missed by random rejection sampling;
   - `populate` returns true even when counts fall back (never fails generation; empty template
     fallbacks are impossible due to feature placement).
3. `_populate_sea`: every spawn island gets one compact coastal crag (inward rim) and one gentle hill
   (`inward ± 0.92 rad`, shared jitter); the offset found on island 0 is cached and applied to every
   spawn island (wobble-independent safe-circle checks + 0.01 m tolerance) so opposite/nearby islands
   are locally identical; a central (spawn-less) island gets one off-centre peak leaving
   `1.11*r + 0.8 m` clear around its middle for contested resources.

All randomness comes from the caller's seeded `rng` (after all existing feature draws, so seed-317
legacy fields are bit-identical to MAP-FINISH Part 1); same seed → identical arrays, different seeds →
different centres/radii.

## 3. Counts, radii, heights (observed probe: 5 archetypes × 5 sizes × 8 seeds = 200 maps, 0 failures)

`SIZE_CONFIG` (`map_mountain_layout.gd`):

| Preset (expanded 2x maps, 2026-12-28) | Mountain pairs (mainland/ponds) | Big radius / first pair | Small radius / later pairs | Hill pairs | Hill radius range |
|---|---|---|---|---|---|
| `duel` | 1–2 (2–4 peaks) | 6.8–7.8 m, h 6.2–9.8 m | 4.7–5.7 m, h 4.4–6.0 m | 1 (2 hills) | 5.6–8.2 m |
| `four` | 2–3 (4–6) | 7.0–8.2 m | 4.8–5.9 m | 2 (4 hills) | 5.8–8.8 m |
| `six` | 3–4 (6–8) | 7.3–8.5 m | 5.0–6.1 m | 2 | 6.0–9.2 m |
| `eight` | 4–5 (8–10) | 7.5–8.8 m | 5.0–6.2 m | 3 (6 hills) | 6.2–9.6 m |
| `huge` | 5–6 (10–12) | 7.8–9.2 m | 5.2–6.4 m | 4 (8 hills) | 6.4–10.0 m |

- Mountain height `h = clamp(r * rand(1.02..1.25), min, max)` capped at `1.28*r`; first pair `min 6.2 m`
  (snow cap ≥ 6 m in `ValleyMountains`), later pairs `min 4.4 m`, max 9.8 m; **h/r 0.75–1.30**.
  Oasis caps big radius at 6.0 m; `target_pairs` removes one pair for oasis (measured: duel 2, four
  2–4, six 4–6, eight 6–8, huge 8–10 peaks).
- Hills: `h = clamp(r * rand(0.12..0.19), 0.8..1.8)` then `<= 0.22*r`; measured heights 0.80–1.12 m on
  standard radii, **h/r <= 0.22**; every placed hill passes `_hill_slope_ok` (real combined slope at
  centre + 8 mid-slope samples with the dome added `<= 22°`).
- Island archetype (shared main island + neutral satellites, ocean): `MOUNTAIN_RANGE` bounds duel
  2–4, four 2–6, six 2–8, eight 4–10, huge 8–12; hills 1–8 (hill pairs 1/2/2/3/4). Mountains/hills
  stay on the shared main island; satellites stay open. Measured seed-317 probe: duel 2/2, four 6/2,
  six 6/4, eight 8/4, huge 10/4.
- Sea archetype: `mountains = players (+1 when the huge central island exists)`, `hills = players`
  (measured full capacity duel 2/2, four 4/4, six 6/6, eight 8/8, huge 9/8). Sea crag radius
  `clamp(SEA_PEAK_RADIUS * island_r/30, 2.8..4.6) * 1.0..` (3.2–3.6 m at 30 m islands, ~4.3–4.8 m on
  40 m huge islands), nominal height `clamp(r * 1.6..2.1, 3.8..5.8)` (kept below the 6 m snow line;
  h/r 0.8–2.3); sea hill radius `3.0–3.5 m * island_r/30` (2.7–4.9 m), ratio 0.17–0.21, height
  0.25–1.0 m (`>= 0.25` validation floor). Neutral primary islands carry no peaks/hills.
- Observed probe count ranges (expanded map contract, full capacity): mainland/ponds follow the table
  bounds; hills duel 2, four 2–4, six 4, eight 4–6, huge 4–8 (single central hill fallback keeps
  >= 1 on tight islands).

## 4. Clearances (terrain_features.md §6 contract + fallback tiers)

Tier 0 = full contract recommendation; tiers 1–3 are only tried after tier 0 fails on crowded maps
(never modify water shoulders below 5 m, never enter the central plain footprint, never enter water):

| Against | Tier 0 | Tiers 1–3 relaxation |
|---|---|---|
| Spawn slot 0 | `core + 9.8 m` | `>= max(core + 9.8, 14.0)` (keeps legacy spawn damping at 1.0) |
| Spawn slots 1..N-1 | `core + 9.8 m` | tier 1+: `core + 7.0 m` (2.2 m above validation floor `core + 4.8`) |
| Lake | `1.12*R + 1.11*r + 16.0` | tiers 0–2 keep 16; tier 3 (squeezed duel): `+ 5.0` bank gap |
| River | `w/2 + 1.11*r + 16.0` | tiers 0–2 keep 16; tier 3: `+ 5.0` bank gap |
| Pond | `1.12*R + 1.11*r + 7.0` | tiers 0–2 keep 7; tier 3: `+ 3.0` |
| Ford | `ford_r + 1.11*r + 9.6` | `+ 7.0` (still outside the 5.6 m ford shoulder) |
| `pass_points` | `1.11*r + 5.0` | `+ 3.5` |
| Forests | `forest_r + 1.11*r + 1.0` | tier 1 `+0.3`, tier 2/3 `-1.8` (skirt grazes outer canopy ring; forest centre stays > footprint, validator nodes/trees avoid footprint) |
| Ridges | `ridge_r + 1.11*r + 2.0` | `+ 1.0` |
| Other mountains | `1.11*(r1 + r2) + 1.0` | same (cores never overlap) |
| Central plain (non-sea) | `plain_radius + 1.11*r + 0.5` | gap `0.2` (footprint still fully outside) |
| Bounds | `1.11*r + 1.2` | `0.6` |
| Ocean inland | `land_r*0.94 - dist >= 1.11*r + 2.0` | `1.0` / `0.5`; sea crags: `>= 1.11*r + 0.2` |
| Sea spawn clearance | — | `core + 6.2 m`; central island `keep_center 1.11*r + 0.8` |

Hills (tiers 0→2): centre inside `bounds.grow(-(r + 1.2))` (tier 1+ `0.6`); spawn
`clearing + r + 1.0` (tier 1+ `0.7`; sea `clearing + r + 0.8`); lake/river `1.12*R + r + 1.5 + 16`
(pond `+ 7.0`; tier 2 relaxes shoulder to 5.0 / 2.5 on squeezed maps); forest centre
`>= 4.0 + 0.35*r` (tier 1+ `3.4 + 0.22*r`; sea `forest_r + 0.75*r + 0.8`); ridge
`ridge_r + r + 1.5` (tier 1+ `0.8`); mountain `1.11*rm + 0.4*r + 2.0` (tier 1+ `0.2*r + 1.5`); other
hills `r1 + r2 + 1.5`; island/ocean `0.94*R - dist >= r + 0.6`; slope guard `<= 22°`.

## 5. Avoidance, validator, openness and resource layout

- `MapResourceLayout._node_ok`: rejects `mountain_distance < 1.0` (skirt + 1 m) in addition to
  `is_terrain_blocked(..., -1.2)`; fish placement already rejects `is_terrain_blocked` and mountains
  are never in water.
- `MapTreeLayout._tree_cell_terrain_ok`: all four corners of a 1×1 tree/wood cell keep
  `mountain_distance >= 0.3`.
- Forest placement (`MapGenerator._forest_zone_ok`, `MultiplayerMapBuilder._forest_zone_ok`,
  `MapArchetypeBuilder._zone_cheap_ok`/`_forest_zone_land_ok`): `_forest_feature_clearance` keeps zone
  centres `mountain_r*1.11 + zone_r + 0.8` from peaks and `hill_r*0.75 + zone_r + 0.8` from hills;
  inner sample rings reject `mountain_distance < 0.8` and hill footprints (`hill_distance < -0.2`);
  `_is_dry_land` rejects `is_terrain_blocked(..., -0.75)`.
- Connectivity/corridors: `MultiplayerMapBuilder._connect_blocked` blocks `is_terrain_blocked(..., -0.75)`;
  `MapGenerator._corridor_blocked` blocks `is_terrain_blocked(..., -2.5)` (keeps the 5 m corridor rule).
- `MultiplayerMapValidator`: spawns reject mountain cores + hill footprints; non-tile nodes
  `mountain_distance >= 0.9`; tree/wood cell corners `>= 0.25`; forests outside mountain footprints;
  open-field maps keep every mountain **core** outside the central battle plain. `MapDefinition.validate()`
  already enforced array/range/water/spawn rules (unchanged).
- `MapOpenness`:
  - `is_hard_blocked` = water **or** mountain core (`is_terrain_blocked` 0 margin);
  - `is_under_cover` = forest canopy, ridge hill **or** mountain footprint (core+skirt); hills are
    never cover and never blocked (open ground);
  - `obstacle_clearance` and `building_obstacle_clearance` min with `mountain_distance` (skirt = negative);
  - `is_site_buildable` rejects any centre inside a mountain footprint, and within 4 m of a footprint
    also rejects `get_slope_degrees > 22°` (steep rock shoulders); hills stay buildable (slope guard
    at placement keeps hill ground <= 22°).
- `MapPreviewModel.preview_from_definition` + `build_draw_model` already draw `mountain_*`/`hill_*`
  fields (snow cap when `height >= 6 m`) and minimap helpers read them; archetype preview `features`
  now list `"Mountains"` and `"Hills"` (catalog/registry chips via `MapTypeCatalog.get_features`).

## 6. Observed metrics & thresholds (probe: seeds 1 / 317 / 9001, full capacity)

`MapOpenness.metrics` + `buildable_space` (full resource layout) after mountain/hill generation:

| Archetype/size | open | blocked | cover | constr. | central plain open | buildable H/P/TC | center P | min slots | min lane |
|---|---:|---:|---:|---:|---:|---|---:|---:|---:|
| mainland/duel | 0.847–0.849 | 0.056 | 0.095–0.097 | 0.176–0.188 | 1.000 | 0.648–0.651 / 0.551–0.558 / 0.435–0.446 | 0.82–0.90 | 82–89 | 11.3–14.7 |
| mainland/four | 0.835–0.845 | 0.050–0.055 | 0.104–0.110 | 0.196–0.215 | 1.000 | 0.615–0.649 / 0.503–0.548 / 0.394–0.416 | 0.47–0.62 | 134–137 | 15.1–16.6 |
| mainland/six | 0.842–0.853 | 0.042–0.050 | 0.105–0.110 | 0.185–0.188 | 1.000 | 0.637–0.669 / 0.516–0.569 / 0.433–0.505 | 0.75–0.80 | 143–166 | 8.0–15.2 |
| mainland/eight | 0.869–0.878 | 0.034–0.039 | 0.086–0.097 | 0.160–0.165 | 1.000 | 0.688–0.691 / 0.615–0.621 / 0.536–0.545 | 0.92–0.96 | 184–219 | 11.9–16.0 |
| mainland/huge | 0.917–0.920 | 0.024–0.028 | 0.054–0.057 | 0.100–0.113 | 1.000 | 0.827–0.838 / 0.718–0.734 / 0.662–0.675 | 0.98–0.99 | 311–319 | 14.4–22.7 |
| ponds/duel..huge (open) | 0.870 / 0.823 / 0.842 / 0.872 / 0.913 (min) | 0.029–0.064 | 0.054–0.108 | 0.113–0.220 | 1.000 | ≥ 0.604 / 0.482 / 0.363 | 0.16–0.98 | 72–276 | 7.8–11.9 |
| island/duel..huge (open) | 0.378 / 0.367 / 0.375 / 0.397 / 0.433 | 0.509–0.529 | 0.052–0.094 | 0.131–0.185 | 1.000 | ≥ 0.195 / 0.138 / 0.089 | 0.19–0.43 | 80–238 | 10.1–12.2 |
| sea/duel..huge (open) | 0.158 / 0.228 / 0.240 / 0.190 / 0.230 | 0.678–0.777 | 0.043–0.081 | 0.126–0.183 | — | 0.052–0.120 / 0.027–0.074 / 0.018–0.039 | — | 16–29 | — |
| oasis/duel..huge (open) | 0.890 / 0.881 / 0.893 / 0.916 / 0.941 | 0.020–0.039 | 0.036–0.072 | 0.084–0.162 | 1.000 | ≥ 0.669 / 0.552 / 0.449 | 0.30–0.98 | 76–277 | 10.2–16.3 |

Re-baselined assertions:
- `tests/unit/test_multiplayer_map_generation.gd::test_open_field_metrics_meet_preset_thresholds`:
  open `four > 0.82`, `six > 0.83`, `eight > 0.86`, `huge > 0.90`; blocked `< 0.07`; central plain
  `> 0.999`, lane `> 6.0`, forest `< 0.14`, constricted `< 0.24`, cover `< 0.16` unchanged.
- `tests/unit/test_map_domain.gd::test_test_valley_is_open_field`: open area threshold `> 0.85 → > 0.83`
  (seed-317 valley now measures **0.849** with its 2 peaks + 2 hills); central plain, lane, forest,
  fords unchanged. Height bound adds `sum(mountain_heights) + sum(hill_heights)`; slope test skips
  samples `mountain_distance < 1.5` (cliff skirts).
- `tests/integration/test_map_archetypes.gd::test_ponds_and_oasis_and_island_stay_open_field` thresholds
  unchanged (all pass: ponds/oasis open min 0.823 > 0.80, island open 0.367 > 0.25, blocked > 0.15,
  lane min 7.8 > 6.0, central plain 1.0 > 0.995).
- `MapOpenness.buildable_space` on non-sea maps stays well above MAP-VERIFY floors (buildable ≥ 0.10,
  structure ≥ 0.10, TC ≥ 0.08, center ≥ 0.15, 8+ clearing slots); sea islets keep ≥ 16 slots,
  buildable 0.052–0.120, structure 0.027–0.074, TC 0.018–0.039.

## 7. Authored `test_valley.tres` sample & previews

Seed-317 generated output copied into `data/maps/test_valley.tres` (validated, outside central plain,
clear of spawns/lake/river/fords/forests/ridges/resources; peak/hill rise ratios 0.96–1.00):

| Field | Values |
|---|---|
| `mountain_centers` | `(-4.445049, -24.03109)`, `(4.445049, 24.03109)` |
| `mountain_radii` / `heights` | `5.5490913` / `6.2` each (snow caps) |
| `hill_centers` | `(6.215747, 10.95304)`, `(-6.215747, -10.95304)` |
| `hill_radii` / `heights` | `6.409221` / `0.98537624` each (h/r 0.154) |

`MapGenerator.create_definition(317)` produces identical water/river/forest/ridge fields plus these
features; `test_map_generation::test_authored_test_valley_matches_seed_317_and_terrain_depths` checks
mountains/hills and the deterministic resource layout (98 nodes) match. `MapPreviewModel.preview_from_definition`
+ `build_draw_model` yields 2 peaks (both `has_snow = true`) and 2 hills for the authored valley and
exact generated counts for every archetype; `MapTypeCatalog.get_features` / registry previews include
`"Mountains"` and `"Hills"`.

## 8. Rendered QA shots — `/tmp/opencode/map_mountains/`

1600×900, real `skirmish_match.tscn` (HUD + minimap on, fog off, AI off), maps generated by
`MapGenerator.generate_for_match` and rebuilt in-script via `TestValleyMap.rebuild_for_definition`
(script `/tmp/opencode/map_mountains/map_mountain_shots.gd`, log `shots.log`). All validate `[]`;
nav polygons: mainland/four 481? (see log), oasis/four 481, island/four 377; `Mountains` container
scree/crags/pines created (oasis 28/12/20, island 56/24/10).

| Shot | Content |
|---|---|
| `01_overview_mainland_duel.png` | Generated seed-317 mainland duel (matches authored valley): 2 snow-capped rocky peaks (upper-right, lower-left), 2 gentle hills, lake/river/fords, minimap markers |
| `01_mainland_duel_rts_peak_hill.png` | RTS view near peak/hill |
| `03_overview_mainland_four.png` | Mainland four overview: 4–6 peaks (2 snow caps) + 4 hills, lake/river, forests, minimap markers |
| `03_mainland_four_rts_peak_hill.png` | In-game RTS near big snow-capped peak + second peak + hill slope, camp/TC, lake, minimap |
| `03_mainland_four_close_peak.png` | Close-up of rock dome, crags, snow cap, scree |
| `03_mainland_four_hill.png` | Walkable sunlit hill with extra pines and nearby peak |
| `06_overview_oasis_four.png` | Desert oasis overview: 2 snow-capped rocky mesas between ponds + 4 sand hills |
| `06_oasis_four_rts_peak_hill.png`, `_close_peak.png`, `_hill.png` | Oasis RTS/close-up/hill |
| `08_overview_island_four.png` | Shared island in ocean ring: 4 coastal peaks (2 snow caps) + 2 hills, dockable shoreline clear |
| `08_island_four_rts_peak_hill.png` | In-game RTS: coastal crag on island rim next to camp/trees, hill shoulder with pines, ocean behind |
| `08_island_four_close_peak.png`, `08_island_four_hill.png` | Island peak close-up / hill near camp |

Inspection notes: peaks read clearly as slate/brown low-poly rock domes with dark crag shards, scree
boulders and white snow caps on ≥ 6 m peaks at RTS zoom; hills read as soft sunlit rises with extra
pines; oasis mesas show snow caps on the tall desert rocks; island crags keep shoreline and dock water
open; minimap (bottom-left) draws peak cores/rims/snow dots and hill discs; the tutorial tip card sits
over the lower-centre HUD in these first-match shots (does not hide the peaks).

## 9. Tests & validation (exact commands/results)

Run with `SUITES="..." /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tests/run_suites.gd`;
logs under `/tmp/opencode/map_mountains/`.

| Suite | Result |
|---|---|
| `tests/unit/test_map_mountains.gd` (new, 8) | **8/8 PASS** — matrix valid/populated/counts/h/r/snow/non-overlap; clearances vs spawns/water/forests/ridges/passes/fords/bounds; mirror fairness + sea island local symmetry; sea land/central island; openness core/skirt/cover/hill open/slope ≤22°; preview/catalog/draw model; land+sea reachability; determinism/seeds/authored valley/populate cost |
| `tests/integration/test_map_mountains_layout.gd` (new, 5) | **5/5 PASS** — archetype×preset matrix + extra seeds; layout avoidance/fish/counts; preview/select pipeline; buildable/openness thresholds; partial player counts |
| `tests/unit/test_map_domain.gd` | **7/7 PASS** |
| `tests/unit/test_map_generation.gd` | **4/4 PASS** |
| `tests/unit/test_multiplayer_map_generation.gd`, `test_map_size_presets.gd`, `tests/integration/test_map_archetypes.gd` | **21/21 PASS** (batch1) |
| `test_forests.gd`, `test_tree_chopping.gd`, `test_seeded_maps.gd`, `test_multiplayer_map_runtime.gd`, `test_resource_variety.gd` | **14/14 PASS** (batch2) |
| MAP-VERIFY read-only (`test_resource_scarcity.gd` 12, `test_map_preview_metadata.gd` 4, `test_map_coverage.gd` 4) | **20/20 PASS** — resource_scarcity 12/12 (incl. `test_generation_performance_and_repeat_determinism`), preview_metadata 4/4, coverage 4/4 (mountains/hills spread, buildable thresholds, reachability). preview_metadata logs 180 `SCRIPT ERROR` lines without failing assertions — its own helper still indexes the pre-single-node layout (see §9.1) |
| TERRAIN-FEATURES / ENV / preview (`test_map_bounds_void.gd` 8, `test_map_preview_terrain.gd` 3, `test_minimap_terrain.gd` 3) | **14/14 PASS** |
| `test_terrain_features.gd` (7), `test_mountain_terrain_map.gd` (5), `test_environment_visuals.gd` (3) | 6/7 + 4/5 + 2/3 PASS; **3 failures in TERRAIN-FEATURES/ENV-owned tests that assume `test_valley.tres` has no features** (see §9.1 for exact snippets; not edited by MAP-MOUNTAINS) |
| `tools/run_content_validation.gd` | `RESULT: PASSED (0 error(s), 0 warning(s))`, 197 `.tres` scanned, 8 registry maps / 153 entries |
| `tests/unit/test_code_hygiene.gd` (last) | **4/4 PASS** (`map_mountain_layout.gd` 788 lines, `test_map_mountains.gd` 550, `test_map_mountains_layout.gd` 194; typed public functions, no print/TODO/FIXME/HACK) |

### 9.1 Failures in read-only TERRAIN-FEATURES / ENV tests caused by the authored valley sample

`data/maps/test_valley.tres` now carries the seed-317 2-peak + 2-hill sample, so three tests that used
the authored valley as a *legacy (empty feature arrays)* fixture fail and need a cleared copy as their
legacy baseline (not edited here — TERRAIN-FEATURES/ENV own these files):

- `tests/unit/test_terrain_features.gd::test_empty_feature_fields_keep_legacy_heights_bit_identical`
  lines 10–14: `var map = load(MAP_PATH) as MapDefinition` then asserts `not map.has_mountains()` /
  `not map.has_hills()` and 0-length arrays; later compares `height_at(map, ...)` against the cleared
  copy. Fix snippet: load the authored map, take `var legacy := authored.duplicate(true)` and
  `MapMountainLayout.clear(legacy)` (or clear the feature arrays manually) and run the legacy checks
  on `legacy`; keep a separate authored-sample assertion if desired.
- `tests/integration/test_mountain_terrain_map.gd::test_legacy_map_without_features_builds_no_mountains_container`:
  builds `TestValleyMap` from `test_valley.tres` and expects `get_node_or_null("Mountains") == null`;
  the authored map now renders a `Mountains` container (scree 28 / crags 12 / pines 10). Fix: build
  the legacy case from a copy with `mountain_*`/`hill_*` arrays cleared (or `MapMountainLayout.clear`).
- `tests/unit/test_environment_visuals.gd::test_valley_map_keeps_gameplay_geometry_and_adds_dressing_and_backdrop`:
  `Expected 6144, got 24576. terrain vertex count unchanged` — feature maps render the terrain mesh at
  `ValleyMountains.terrain_grid_subdivisions` (2× subdivisions), so authored Test Valley now has
  24,576 vertices instead of the legacy 6,144. Fix: accept the refined grid for feature maps
  (`terrain_subdivisions * 2`) or run the legacy vertex-count check on a cleared copy.

MAP-VERIFY helper bug (read-only, tests still PASS but log 180 script errors):
`tests/integration/test_map_preview_metadata.gd::_home_and_contested_positions` lines 546–552 still
assumes the old 3-gold / 2-stone piles per player:

```gdscript
for offset: int in range(3):
    nodes.append((home_gold[si * 3 + offset] as Dictionary)["pos"] as Vector2)
for offset: int in range(2):
    nodes.append((home_stone[si * 2 + offset] as Dictionary)["pos"] as Vector2)
```

Single-node contract (`aoe2_visual_layout.md` §6) has one home gold and one home stone per player, so
these should be `home_gold[si]` / `home_stone[si]` (and `gold_count`/`stone_count` counts without the
×3 / ×2 slices). Out-of-bounds aborts the helper and produces the `'home'` key errors; assertions do
not fail only because the helper errors are swallowed.

## 10. Known limitations

- Ocean maps scale base relief by `TerrainShape.ISLAND_LAND_HEIGHT_SCALE = 0.55` plus the 6 m coastal
  blend: measured peak rise at centres is 0.55h far inland (island archetype 0.33–0.55h) and only
  0.14–0.35h on compact sea islets; sea crag nominal heights are boosted (3.8–5.8 m, still below the
  6 m snow line) so they read as rock crags, and sea-island hills keep h/r <= 0.22 (walkable) so their
  effective rise on 13 m islets is small (0.0–0.2h). Terrain shape changes would be TERRAIN-FEATURES'
  call.
- Duel maps (72×66) are squeezed by lake/river 16 m shoulders + 6 forest zones + ridge + 2 spawns:
  tier-3 placement keeps the rock footprint dry and outside the central plain but lake/river shoulder
  blending can reduce peak rise to ~0.56–0.90h on some seeds (peak floors asserted: land ≥ 0.50h,
  island ≥ 0.30h, sea ≥ 0.14h).
- Island 4p can land 1–3 peak pairs (2–6 peaks) and 6p/8p 2–5 pairs depending on woodline gaps (bounds
  in unit test: 2–6 / 2–8 / 4–10).
- `MapMountainLayout` does not add `pass_points` for peaks (isolated paired peaks keep wide lanes and
  existing ridge/pass validation expects exactly one pass per ridge pair); ridge passes remain open and
  all land spawns reach centre/nodes/other spawns (unit reachability test).
- Building-placement slope/terrain rejection in `skirmish_world.gd` is still the COMBAT follow-up from
  `terrain_features.md` §7 (movement blocking & route blocker support already live there); `MapOpenness`
  buildable predicate now rejects mountain footprints and steep shoulders > 22° within 4 m.
- Sea hill local symmetry relies on features being placed before sea woodlines; sea woodlines then
  avoid peaks/hills through `_forest_feature_clearance` (zone counts still match the biome profile).
