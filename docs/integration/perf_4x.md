# PERF-4X: route mask prewarm + network frame sharing

Scope: fix the two 4×-map benchmark failures from `8bf158a` (clean full run
`2026-12-28T10:27:50` UTC) and revalidate world/scene/route/network rows with
COMMAND-LAYER (`c63b690`) included. No map/definition outputs, AI semantics,
balance, HUD or network wire format changed.

## Root causes (measured)

1. **`match_scene_2p` 8.14 s frame-35 spike (FAIL avg 32.05 ms/P95 pass).**
   Focused probe reproduced frame 35 = 8,048–8,128 ms in
   `SkirmishWorld._tick_units`: worker `_plan_route` →
   `SkirmishWorld.plan_land_route` → `RoutePlanner.find_path`. The target cell
   was a 1-cell enclosed pocket (tree target); A* expanded all
   `MAX_EXPANSIONS=60000` cells (238,468 edge checks, 419,094 blocker callback
   evaluations) at ~14 µs/cell on the lazy 0.3 m grid (211k cells on 144×132 m
   2p 4× map). The world blocker callback walked wall/building OBB dictionaries
   (recreated `get_building_obb` per sample), terrain functions and the
   natural-obstacle grid per cell/edge sample.
2. **8p network frame build 54.35 ms keyframe / 56.01 ms delta (FAIL vs 50 ms).**
   `SkirmishViewSync.build_frames` called `SkirmishInterest.build_state` and
   `collect_resource_records` separately for each of 8 viewers: 8× owner entity
   scans + per-building production queries + 8× extraction of 970 resource
   nodes (7,760 fog checks/dicts), `build_state` 31.39 ms +
   `collect_resource_records` 17.94 ms on `8bf158a`.

## Optimizations implemented

### Route planning / world (`scripts/domain/world/route_planner.gd`, new `scripts/domain/world/route_block_mask.gd`, `scripts/application/services/skirmish_world.gd`)

- **Exact precomputed route blocker mask (`RouteBlockMask`, 542 lines):**
  - Static terrain (lake/pond/ocean/river/mountain with exact `TerrainShape`
    predicates and margins) is rasterised once per map/grid and cached across
    blocker versions.
  - Dynamic natural-obstacle discs + building/wall OBBs are rasterised per
    `_route_blocker_version` into the same 0.3 m cell grid and matched against
    `RoutePlanner` access values (1 passable / 2 blocked), including the
    playable inset border.
  - Spatial hash buckets + a bitflag activity grid provide a fast exact point
    query for edge/chord clearance; cells away from static/dynamic blockers
    return early. `RoutePlanner` accepts the precomputed grid via
    `ensure_grid(..., precomputed_blocked)` so A* needs no lazy cell callbacks.
  - Mask cell parity verified against `is_position_blocked_for_unit(...,
    0.38, &"land")` for all 211,200 authored-map cells (0 mismatches) plus
    sampled continuous points; water/mountain/obstacle/OBB and update tests in
    `tests/unit/test_route_block_mask.gd` and
    `tests/integration/test_route_mask_world.gd`.
  - World prewarms land + naval masks once at `start_match` (`_prewarm_route_blockers`)
    so the first route never pays grid construction inside a tick.
- **Unreachable pocket bound:** before A*, a generation-stamped 4-neighbour
  flood (limit 1,024 cells, direct array checks for precomputed grids) detects
  small enclosed goal components. Unreachable pockets run A* with
  `UNREACHABLE_PARTIAL_EXPANSIONS = 512` returning the existing partial
  no-path route; authored failing case 1,147 ms (60,000 expansions) →
  **12–16 ms** (512 expansions).
- **Clearance safety & A* cost:** `LINE_STEP` 0.2 → 0.1 m (tests sampling every
  0.1 m no longer find tangential tree clips; doubles chord/edge samples);
  `HEURISTIC_WEIGHT` 1.2 → 1.4 (pure route avg expansions 1,566.6 → 1,207.4);
  generation-stamped A* scratch arrays remove per-query 0.8 MB array clears;
  path reconstruction appends/reverses instead of `push_front`.
- **Fast world OBB collision cache:** wall/building blocker caches now build
  flattened OBB arrays (stride 8: center, half, cos/sin, AABB extents) shared by
  movement collision, route mask rasterisation and mask point queries. General
  `is_position_blocked_for_unit` dropped ~14 → ~8 µs in focused probe and
  world ticks did not regress.
- `RouteBlockMask` is loaded via `preload` (no new global class cache
  dependency).

### Networking (`scripts/networking/skirmish/skirmish_interest.gd`, `skirmish_view_sync.gd`)

- `SkirmishInterest.build_shared_context(world, roster)` runs once per frame:
  global player/site entries, alive owner entity snapshot with prebuilt
  unit/building entry dictionaries and production queue state, and sorted
  static resource records + positions.
- `build_state(..., shared)` and `collect_resource_records(..., shared)` keep
  exact legacy fallback when no shared context is passed; shared path filters
  per viewer for team/fleet policy, fog visibility (`is_entity_visible_to`,
  `is_position_explored_to`), interest-radius culling and resource anchor
  ranking exactly as before. Wire format/bytes unchanged (1,018 B max frame,
  1,100 B envelope).
- Parity/leak tests: `tests/integration/test_skirmish_interest_shared.gd`
  compares legacy vs shared state/resources for both viewers with fog on/off,
  verifies hidden enemy entities never appear in viewer 1 state, and compares
  keyframe + delta encoded frame bytes per viewer (exact `f` byte equality)
  using two sync instances (legacy per-viewer path vs production `build_frames`).

## Benchmark results (clean worktree `/tmp/opencode/perf_4x_c63` at `c63b690` + patch)

Full run `2026-12-28T11:38:19` UTC; map-only companion `2026-12-28T11:42:08`
UTC. Artifact `docs/performance/bench_latest.json`; full table and setup/map
comparison in `docs/PERFORMANCE_BASELINE.md`.

| Row | Before `8bf158a` | After `c63b690` + patch | Budget | Verdict |
|---|---|---|---|---|
| `world_2p` avg / P95 / max ms | 6.578 / 6.437 / 57.876 | 5.999 / 6.217 / 36.393 | 33.3 | pass |
| `world_4p` avg / P95 / max ms | 11.017 / 13.091 / 13.936 | 10.404 / 10.842 / 13.634 | 33.3 | pass |
| `world_8p` avg / P95 / max ms | 28.507 / 31.883 / 34.570 | 27.839 / 29.511 / 34.485 | 33.3 | pass |
| `match_scene_2p` avg / P95 / max ms | 32.050 / 8.827 / 8,143.009 | 5.103 / 8.985 / 34.101 | 16.667 | **pass (was fail)** |
| `route_planner` avg / P95 / max ms | 32.709 / 153.373 / 545.977 | 33.496 / 163.218 / 455.226 | 250 P95 | pass |
| 8p keyframe / delta / combined avg ms | 54.35 / 56.01 / 55.18 | 29.73 / 31.32 / 30.52 (P95 31.77) | 50 | **pass (was fail)** |
| max compact frame / envelope bytes | 1,018 / 1,100 | 1,018 / 1,100 | 1,064 frame | pass |
| legacy snapshot diagnostic | 49,556 B | 49,556 B | 16,384 B | fail (diagnostic) |
| `map_prewarm_4p` cold / warm ms | 3,328.8 / 51.7 | 3,304.5 / 50.1 | report | unknown |

Map matrix reproduced within variance: 2p mainland 776.3/1,820.5/2,596.8 ms
(gen/rebuild/total), 4p cached 381.5/50.5/432.0, 8p 1,818.3/4,973.6/6,791.9,
4p highlands 601.8/1,990.8/2,592.5. Full-run map prewarm cold=450.16/warm=61.60
was a cache hit from world_4p; canonical map-only values merged into artifact.

One-time route mask prewarm cost (focused probe, 2p authored map): land static
~58 ms + dynamic ~3 ms, naval static ~7 ms + dynamic ~3 ms; world configure
rose 2p 261→336 ms, 4p 445→561 ms, 8p 869→1,112 ms (setup totals include map
generation/rebuild variance: 2p 2,992→3,101, 4p 3,607→3,786, 8p 7,612→7,956 ms).

## Targeted test results

- `tests/unit/test_route_block_mask.gd` — 3/3 PASS.
- `tests/unit/test_route_planner.gd` — 6/6 PASS.
- `tests/integration/test_route_mask_world.gd` — 3/3 PASS (sampled cell + point parity vs authoritative predicate,
  real river/water/mountain/forest route sampled every 0.1 m, dynamic
  obstacle/wall invalidation, 16-wall pocket bounded + no_path, bounds clamp).
- `tests/integration/test_skirmish_interest_shared.gd` — 2/2 PASS (state +
  resource parity fog on/off, hidden enemy non-leak, keyframe/delta bytes
  exactly equal).
- `tests/integration/test_natural_obstacles_world.gd` — 6/6 PASS.
- `tests/integration/test_seeded_maps.gd` — 3/3 PASS.
- `tests/integration/test_fishing_world.gd` (naval/pond/ocean routes) — 6/6 PASS.
- `tests/integration/test_skirmish_net_sync.gd` — 14/14 PASS.
- `tests/integration/test_unit_reachability_world.gd` — 8/10 PASS; 2 failures
  reproduce on clean `f21a1f5` without this patch:
  `test_enclosed_by_walls_reports_no_path_and_waits_outside` and
  `test_group_of_five_units_routes_around_obstacle` (arrival 3.20825 > 3.2).
- `tests/integration/test_buildings_block_units_world.gd` — 7/8 PASS; group
  arrival 3.20641 > 3.2 likewise reproduces on clean `f21a1f5`.
- `tests/unit/test_perf_bench.gd` — PASS; content validator PASSED; code
  hygiene 4/4 PASS (last).

## Remaining limits / next steps

- `world_8p` max tick 34.485 ms is ~1.2 ms over 33.3 ms (avg 27.839/P95 29.511
  pass); 2p has one 36.393 ms warmup/outlier max while P95 is 6.217 ms.
- `match_scene_2p` max frame 34.101 ms is one valid first-route frame; avg
  5.103 / P95 8.985 pass comfortably.
- Enclosed goal-pocket detection is capped at 1,024 cells; a large
  disconnected component (e.g. two big land masses with no path) can still
  fall back to A* up to 60,000 expansions. Raising the probe or adding a
  world-tuned hard expansion cap is the next boundedness step if maps gain
  true multi-component land.
- Precomputed mask prewarm adds ~65–240 ms one-time match configure cost;
  static terrain rasterisation could be packed further if setup latency
  becomes a target.
- Pure `route_planner` runner still uses its own obstacle callback (not the
  world mask); 0.1 m LINE_STEP raises its callbacks to 1.14M (passes 250 ms
  P95; max query 455 ms).
- Legacy full snapshot diagnostic remains 49,556 B (streamed frames stay
  1,018 B max).
