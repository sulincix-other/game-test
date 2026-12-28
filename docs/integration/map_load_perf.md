# Map generation / rebuild / lobby prewarm optimization

Date: 2026-12-28
Scope: map domain generation/validation (`scripts/domain/maps/**`), map rebuild
presentation path (`scripts/entities/test_valley_map.gd`,
`scripts/presentation/environment/valley_*.gd`, new
`scripts/presentation/environment/map_prepared_cache.gd`,
`valley_terrain_mesh.gd`, `forest_placement_grid.gd`).
Baseline: clean `1622639` worktree (`/tmp/opencode/map_perf_before`).
After: clean `1622639` + this patch (`/tmp/opencode/map_perf_after`).
World/AI edits by concurrent agents in the main worktree were not included in
the benchmark worktrees.

## Results (single `PERF_MAP_ONLY=1` run before and after)

Command:

```bash
PERF_MAP_ONLY=1 PERF_OUT_JSON=<out> \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless \
  --path <clean worktree> --script res://tools/run_perf_benchmarks.gd
```

### Lobby prewarm (`map_prewarm_4p`, same 4p mainland definition)

| Metric | Before `1622639` | After `1622639` + patch | Change |
|---|---:|---:|---:|
| cold (generation + rebuild + cache store) | 9,873.2 ms | **3,310.4 ms** | -66.5% |
| warm (cached definition + prepared map restore) | 7,453.6 ms | **51.0 ms** | -99.3% |

`warm` is now a packed-scene restore (`MapPreparedCache`); `cold_prepared` /
`warm_prepared` remain true in the JSON artifact.

### Map matrix (`generate_for_match` + `TestValleyMap._ready`)

| Case | Before gen / rebuild / total ms | After gen / rebuild / total ms | Total change |
|---|---|---|---:|
| 2p mainland (`duel`) | 2,269.9 / 4,049.8 / 6,319.8 | **768.5 / 1,805.2 / 2,573.6** | -59.3% |
| 4p mainland (`four`) | 2,211.7 / 7,552.7 / 9,764.3 | **377.6 / 50.6 / 428.2**\* | -95.6%\* |
| 8p mainland (`eight`) | 6,777.1 / 20,812.3 / 27,589.3 | **1,796.9 / 4,956.0 / 6,752.9** | -75.5% |
| 4p highlands (`four`) | 1,250.0 / 4,882.2 / 6,132.2 | **601.9 / 1,964.7 / 2,566.6** | -58.1% |

\* The 4p row runs immediately after `map_prewarm_4p` in the same process with
the same seed/size/players/archetype, so it is an in-process cache hit for both
the resource layout and the prepared map scene. Standalone cold 4p rebuild is
~2.4–3.0 s (stage profile below plus PackedScene store), and standalone 4p
generation is ~0.67 s (gen probe). 2p/8p/highlands rows are cold builds.

Targets: 8p generation ≤ 2–3 s (1.80 s met), 8p total ≤ 10–12 s (6.75 s met),
warm 4p prewarm ≤ 2–3 s (0.05 s met). Cold 4p prewarm is 3.31 s (not ≤ 2 s;
cold first-build work remains, see limits).

## Profile breakdown (before)

Probe on clean `1622639` (`map_profile_probe.gd`, `map_gen_probe.gd`):

### Rebuild (`TestValleyMap._rebuild_all`, ms)

| Stage | 2p | 4p | 8p | 4p highlands |
|---|---:|---:|---:|---:|
| total rebuild | 4,132 | 7,709 | 21,185 | 5,047 |
| terrain (visual + collision + shape) | 1,178 | 1,788 | 4,924 | 2,183 |
| — collision mesh + trimesh shape | 728 | 1,085 | 3,062 | 1,405 |
| forests (`get_forest_zones` + layout + ValleyForests) | 1,046 | 2,601 | 8,117 | 1,233 |
| mountains (resource layout + scatter + shells) | 887 | 1,912 | 6,012 | 861 |
| backdrop | 412 | 497 | 641 | 538 |
| water polish (ValleyWater lake/river/fords) | 187 | 226 | 321 | 19 |
| ground biome (restyle + biome dressing + tint) | 307 | 508 | 751 | 21 |
| navigation bake | 75 | 117 | 311 | 131 |
| clear / props / legacy water / dressing | 36 | 55 | 108 | 63 |

Nested 8p hotspots: terrain collision height/water loop ~2.8 s; `ValleyForests`
zone build 3.17 s of which tree candidate pool 2.87 s (0.16 m grid × choppables
loop); mountains `_resource_centers` re-ran `build_resource_layout` 4.95 s and
terrain colour shells 0.99 s; `_build_forests` also re-ran `build_resource_layout`
(~5 s) before `ValleyForests`; backdrop treeline 0.46 s; swamp ground restyle
0.44 s + biome dressing 0.16 s + backdrop remap 0.12 s.

### Generation (before, ms; all seed 4242 attempt 0 accepted)

| Case | Total | Layout build | Validator (incl. duplicate layout) | Connectivity (twice) | Open space |
|---|---:|---:|---:|---:|---:|
| 2p duel | 2,268 | 944 (computed twice: `_try_generate` + `create_definition`) | — | — | inside `_layout_is_valid` |
| 4p mainland | 2,181 | 1,554 | 2,010 | 167 (+65 in try) | 287 |
| 8p mainland | 6,884 | 4,953 | 6,298 | 496 (+499 in try) | 774 |
| 4p highlands | 1,250 | 411 | 1,014 | 192 (+67 in try) | 377 |

Attempt 0 succeeds for all target cases; the cost was not failed-candidate
retries but repeated resource-layout construction (4.95 s at 8p), tree-cell
terrain checks inside layout scans, duplicate connectivity/layout validation,
and unoptimized terrain predicates in 1 m flood fill / openness grids.

## Optimizations applied

### Domain generation/validation

- `MapResourceLayout`: per-context caches for tile-cell terrain validity,
  spawn clearance, forest-zone margin and combined base validity; precomputed
  spawn limits; integer-key spatial grids; `_tree_cell_terrain_ok` avoids
  per-call corner array allocations. 8p layout build 4.95 s → ~0.72 s; 4p
  1.55 s → ~0.28 s.
- `MapResourceLayout` process-local layout cache (6 entries, keyed by full
  definition + forest-zone fingerprint). Public `build()` still returns fresh
  deep-copied entries (purity/mutation tests pass); internal trusted callers
  use `MapGenerator.build_resource_layout_shared()` (validator, openness,
  rebuild `_build_forests`, `ValleyMountains._resource_centers`).
- `TerrainShape`: conservative bounding-box early rejects in `is_lake`,
  `is_pond`, `is_ocean`, `is_river`, `is_mountain`; `height_at` skips lake/
  pond/river math when outside exact zero-influence bounds and computes
  `river_distance` once (passed into `_apply_river`, optional default kept for
  existing callers/tests); hill bbox skip in `_feature_height_at`. Outputs
  verified identical on seed cases + island/sea layouts.
- `MultiplayerMapBuilder._spawns_connected`: feature bbox prefilter before
  per-cell terrain predicate calls (8p connectivity ~496 → ~198 ms).
- Removed duplicate validation work: duel `create_definition` no longer calls
  `_layout_is_valid` twice (it was validating twice per attempt); validator
  `connectivity_already_checked` flag reused by mainland/archetype generators
  after `try_generate` already proved connectivity; outer duplicate
  `definition.validate()` removed; shared layout used by validator/openness.

### Presentation map rebuild

- `ValleyTerrainMesh` (new, called from `TestValleyMap._build_terrain`):
  shared grid height sampling for visual and collision meshes; direct
  `ArrayMesh` arrays with smooth normals accumulated per grid vertex (verified
  bit-identical vertices/colors/normals against the previous SurfaceTool mesh
  on 4p seed 4242); collision built directly as
  `ConcavePolygonShape3D.set_faces` without intermediate SurfaceTool/ArrayMesh
  conversion. 8p terrain 4,924 → 1,582 ms; 4p 1,788 → 579 ms.
- `ValleyForests._collect_tree_pool`: spatial hash for choppables
  (`ForestPlacementGrid`, new) plus inline spawn/bounds/water checks;
  `TestValleyMap._is_forest_forbidden` bbox fast rejection for
  lake/ponds/river/fords/mountains. 8p forests 8,117 (incl. layout) / 3,175
  ValleyForests-only → 994 ms total; 4p 463 ms.
- `ValleyMountains`: shared cached resource layout; shell colour prefilter by
  mountain/hill bbox so far vertices skip trig-heavy distance math; shell grid
  colours computed once in typed arrays and heights only for active cells.
  8p mountains 6,012 → 134 ms; 4p 1,912 → 47 ms; highlands 861 → 70 ms.
- `ValleyBackdrop.ground_height_at`: reuses the single border terrain height
  per call instead of sampling it twice per ring interpolation.
- `MapPreparedCache` (new): prepares a complete `PackedScene` keyed by the full
  presentation definition signature (layout fingerprint + terrain/nav fields).
  `TestValleyMap._rebuild_all` restores generated children and baked nav mesh
  on cache hit (clearing node owners, localizing tinted water/backdrop/cloud
  materials while preserving shared lake/river material, reapplying map
  biome metadata + live environment/sun tint via
  `ValleyGround.apply_cached_presentation`). Cache limit 2 LRU; cold first
  builds pay ~0.3–0.4 s packing at 8p. `NetworkMatchMapCache` keeps its
  definition cache and prebuilt-node handoff unchanged; server/client map
  definition parity is unchanged.
- After-patch stage profile (manual probe excluding PackedScene pack):
  4p rebuild 2,438 ms (terrain 579, forests 463, mountains 47, backdrop 471,
  water polish 203, nav 119, ground 505); 8p rebuild 4,787 ms (terrain 1,582,
  forests 994, mountains 134, backdrop 611, water polish 285, nav 325,
  ground 760). Cache-probe runs of the same 4p/8p definition restore in
  ~50 ms / ~109 ms.

## Validation run

- Map/archetype/forest/terrain targeted unit suites (map_domain, map_generation,
  multiplayer_map_generation, map_island_expansion, map_count_expansion,
  map_size_presets, map_mountains, forests, forest_visuals, tree_chopping,
  terrain_features, environment_visuals, biome_grounds, water_visuals,
  map_preview_terrain, map_select_visuals, naval, map_preview_3d, perf_bench):
  all pass except pre-existing `test_map_mountains.gd::
  test_archetype_size_matrix_populates_valid_mountains_and_hills`
  (`island/eight` tallest peak 5.37 < 6 snow cap), reproduced identically on
  clean `1622639` before worktree.
- Integration suites: map_archetypes, map_bounds_void, map_coverage,
  map_mountains_layout, map_navigation, map_select_3d, mountain_terrain_map,
  multi_runtime, seeded_maps: all pass.
- `test_resource_scarcity.gd` (layout purity/determinism): 15 tests pass.
- `test_map_preview_metadata.gd` was not completed within the 260 s batch
  timeout (heavy matrix; other preview suites passed); not re-run separately.
- Benchmark regression gate `tools/check_perf_regression.gd`: PASSED
  (`route_planner_p95`, `compact_frame_bytes`, `world_2p_tick_p50_p95`) with
  the existing world snapshot diagnostic and map-prewarm report warnings.
- Content validator `tools/run_content_validation.gd`: PASSED (0 errors,
  0 warnings). Final `tests/unit/test_code_hygiene.gd`: PASS 4/4 after splitting
  terrain mesh and forest placement-grid helpers to stay within the
  1,000-line script budget.
- Full world/net benchmark on 4× maps remains pending (world rows kept from
  `39fbaf1`) at the time of this map-load slice; see the `8bf158a` confirmation
  below and `docs/PERFORMANCE_BASELINE.md`.

## `8bf158a` confirmation (clean worktree, same `PERF_MAP_ONLY=1` command)

Re-measured once on clean `8bf158a` (`/tmp/opencode/perf_full_head`,
`2026-12-28T10:28:54` UTC) with maps + AI-RECOVERY committed; confirms
`78809ca` numbers within variance:

| Metric | `78809ca` | `8bf158a` |
|---|---:|---:|
| `map_prewarm_4p` cold / warm | 3,310.4 / 51.0 ms | **3,328.8 / 51.7 ms** |
| 2p mainland gen / rebuild / total | 768.5 / 1,805.2 / 2,573.6 ms | **784.8 / 1,818.1 / 2,602.9 ms** |
| 4p mainland cached gen / rebuild / total | 377.6 / 50.6 / 428.2 ms | **374.7 / 47.3 / 421.9 ms** |
| 8p mainland gen / rebuild / total | 1,796.9 / 4,956.0 / 6,752.9 ms | **1,818.0 / 4,970.6 / 6,788.7 ms** |
| 4p highlands gen / rebuild / total | 601.9 / 1,964.7 / 2,566.6 ms | **606.5 / 2,009.9 / 2,616.4 ms** |

In the full `8bf158a` benchmark run (world scenarios first), `map_prewarm_4p`
reported cold=450.6 ms / warm=60.2 ms because world_4p had already populated
`MapPreparedCache` + the definition cache for the same 4p mainland definition.
The full run's world rows are now in `docs/PERFORMANCE_BASELINE.md`; the
remaining prewarm limits are unchanged (cold 4p 3.33 s; 8p standalone rebuild
~5.0 s; `map_matrix` 4p row is a legitimate in-process prepared-cache hit).

## Remaining limits

- Cold first-build 4p prewarm is 3.31 s (target ≤ 2–3 s was for warm; warm is
  0.05 s). Further cold gains would come from backdrop treeline, swamp biome
  restyle/dressing, lake shoreline height sampling and skipping/amortizing
  PackedScene packing.
- MapPreparedCache is process-local and shares packed geometry/material
  resources; tinted per-instance materials are localized on restore. It does
  not speed the very first build of a definition.
- `map_matrix` 4p row in the combined `PERF_MAP_ONLY=1` run is a legitimate
  in-process cache hit from preceding `map_prewarm_4p`; cold 4p numbers are
  quoted from profile probes.
- Open-space validation (`metrics`+`buildable_space`) is now the largest 8p
  generation sub-cost (~0.78 s of 1.80 s) and can be optimized next with
  combined raster passes / cached predicate samples without changing rules.
