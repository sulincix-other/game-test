# Route connectivity robustness + mask prewarm + perf gate coverage

Scope: scorecard #19 (map navigation/reachability/playability), #37
(runtime/network/map performance), #39 (testing/CI). No map generation output,
resource layout or determinism changed; `docs/performance/bench_latest.json`
was not regenerated (focused probes only).

## Root causes

1. **Large disconnected regions fell back to full 60k-expansion A*.**
   `RoutePlanner._goal_in_tiny_closed_pocket` only detected goal components
   up to 1,024 cells. A walled arena or separated island larger than that ran
   the full weighted A* (`MAX_EXPANSIONS=60000`) and returned a partial route
   only after ~60k pops / ~240k edge checks (probe: 1,329 ms walled pocket,
   1,214 ms split islands on the 136×124 m / 453×413 grid).
2. **Static terrain rasterisation evaluated exact `TerrainShape` predicates
   per cell for every box.** Mainland lake/river/mountain boxes cost 58 ms on
   2p, 170 ms on 8p and 245 ms on huge; sea maps re-ran the all-island ocean
   check per cell inside every land box (1,850 ms land + 1,433 ms naval on 8p).
3. **Regression gate skipped two existing budgets.** `match_scene_2p` frame
   timing and `world_8p.net_sync` keyframe+delta build were present in the
   artifact but only route/compact/world-2p tick were gated.
4. **Preview metadata integration test re-ran heavy validation/open-space
   work on cached definitions.** Baseline suite runtime was 84.2 s (mostly
   48 distinct deterministic map generations; repeated `validate` and
   `buildable_space` calls for the same `_entry` plus rebuilt layout grids
   and duplicate alt-seed layout builds added avoidable overhead).

## RoutePlanner: run-length connected components

`scripts/domain/world/route_planner.gd` now caches exact 4-connected passable
components once per grid version, lazily:

- `ensure_grid` resets the component cache. On the first query that is not
  answered by direct line-of-sight, the 1,024-cell goal-pocket probe or a
  `CONNECTIVITY_PROBE_EXPANSIONS = 512` A* probe:
  - precomputed world grids are already fully classified (no callbacks);
  - lazy grids are evaluated once (`_evaluate_all_cells`) with the existing
    exact safe-rect + blocker callback.
- Components are built as contiguous passable row runs found with
  `PackedByteArray.find` (C++ scan) and unioned across vertical overlaps;
  queries binary-search the row run and compare roots. Diagnostic
  `last_component_build_ms` is exposed.
- Once components exist, disconnected start/goal pairs run bounded partial A*
  (`<= UNREACHABLE_PARTIAL_EXPANSIONS = 512` expansions) and return the
  existing `ok=true, no_path=true, adjusted=true` partial approach; connected
  pairs run the full deterministic A* unchanged, so long detours still route.
- If the initial 512-expansion probe exhausts its heap it is already proof of
  disconnection; no component build is needed.

Measured component build (run-length pass, real 2p/4p/8p/sea/huge mask grids
with resource obstacles): **0.81 ms** (211k cells), **1.25 ms** (328k),
**2.34 ms** (748k mainland), **2.43 ms** (748k sea), **2.74 ms** (1.27M huge).
Naive per-cell BFS/union-find measured 73/40 ms, 119/62 ms, 263/144 ms and
459/244 ms respectively, which is why the run-length pass was chosen.

Focused probe before → after:

| Case | Before | After |
|---|---|---|
| Large walled arena, lazy grid 453×413 | 1,329.2 ms, 60,000 expansions, 239,028 edge checks | **~97–101 ms** (includes one-time lazy full-grid callback sweep), **512 expansions**, 2,322 edge checks |
| Two separated half-map islands, lazy grid | 1,213.7 ms, 60,000 expansions, 240,281 edge checks | **~79–80 ms**, **512 expansions**, 2,586 edge checks |
| Huge 352×324 precomputed separated islands | (would hit 60k / full slow search) | bounded `<=512` expansions, component build **<250 ms** asserted (actual ~3 ms component pass) |
| Long reachable detour around walled arena (453×413) | 198.3 ms, 18,592 expansions | reachable, **18,592 expansions**, unchanged waypoints; first lazy query pays the one-time ~170 ms sweep, precomputed world grids pay only ~1–3 ms |
| Benchmark-style 100-query route probe | avg 33.49 / P95 175.67 / max 453.40 ms, callbacks 1,273,102 | **avg 30.36 / P95 174.61 / max 410.82 ms**, callbacks 1,348,379 (one-time sweep) |

New deterministic unit tests in `tests/unit/test_route_robustness.gd` cover
the large walled arena (bounded expansions/time + partial target clear +
repeat/fresh-planner determinism), separated islands on the 1.27M-cell huge
grid, and a long reachable detour around the walled arena with clear legs and
deterministic repeat. Existing tiny-pocket, route block mask and reachability
tests remain green.

## RouteBlockMask: exact static prewarm optimisation

`scripts/domain/world/route_block_mask.gd`:

- Precomputes cell-centre coordinates (`_col_x`, `_row_z`) and exact shape
  parameters (lake/pond phases, land island phases/radii, mountain reach²,
  river polyline/half-width/ford core) once per `prepare_static`.
- Specialises static rasterisation per feature instead of calling generic
  `terrain_blocked_at` for every box cell. Exact predicates are inlined for
  lakes, ponds, mountains and rivers while keeping the same formulas/margins
  (`-0.25` land, `naval_margin` naval) as `TerrainShape`.
- River candidates are scanned as row-slice capsules around each polyline
  segment instead of allocating a 211k–1.27M `seen` grid and sampling square
  boxes (active coverage stays a conservative superset of river-blocked
  cells; exact point parity preserved).
- Ocean islands use the angular wobble bound (`0.905r..1.095r`): inner cells
  are classified without `atan2/sin/cos`, only the boundary annulus evaluates
  the exact organic edge. Land maps with ocean mark island interiors passable
  and then apply the specialised land feature passes; naval maps mark island
  interiors blocked and overlay lake/pond water passability.

Focused probe (`RouteBlockMask.get_cells` static build, 0.3 m cells; dynamic
120 discs ~1.9–2.6 ms unchanged before/after):

| Map / domain | Before `mask.static` | After `mask.static` | Speed-up |
|---|---|---|---|
| 2p mainland land (480×440 = 211,200) | 57.90 ms | **18.68 ms** | 3.1× |
| 2p mainland naval | 7.10 ms | **3.20 ms** | 2.2× |
| 4p mainland land (600×546) | 72.21 ms | **24.08 ms** | 3.0× |
| 8p mainland land (906×826 = 748,356) | 170.41 ms | **46.60 ms** | 3.7× |
| 8p mainland naval | 14.06 ms | **6.92 ms** | 2.0× |
| 8p sea land | 1,850.35 ms | **70.30 ms** | 26.3× |
| 8p sea naval | 1,433.35 ms | **72.71 ms** | 19.7× |
| huge mainland land (1173×1080 = 1,266,840) | 245.42 ms | **58.27 ms** | 4.2× |
| huge mainland naval | 13.72 ms | **7.00 ms** | 2.0× |

Parity verification:

- `tests/integration/test_route_mask_world.gd` now checks **all 211,200**
  2p cells (not every 41st) against
  `world.is_position_blocked_for_unit(x, z, 0.38, &"land")` plus point probes:
  0 mismatches, single-method run PASS (7.2 s including world boot).
- Focused full-grid parity probe against `TerrainShape` for 2p/4p/8p/huge
  mainland + 4p ponds/island/oasis + 8p sea/highlands, land and naval domains:
  **0 mismatches** on all 18 grids (including 1,266,840-cell huge land/naval).

## Perf regression gate coverage

`tools/bench_lib.gd` adds two gates over the existing artifact schema:

- `match_scene_2p_frame_avg_p95`: status ok, count ≥ 10, avg ≤ 16.667 ms
  (`CLIENT_FRAME_BUDGET_MS`, 60 FPS), P95 ≤ 33.3 ms
  (`MATCH_SCENE_FRAME_P95_BUDGET_MS`, one 30 Hz tick of scheduling jitter).
- `world_8p_net_frame_build`: combined keyframe+delta build avg and P95
  ≤ 50 ms using `world_8p.net_sync.frame_build_ms`, falling back to
  `keyframe_ms.avg_ms + delta_ms.avg_ms` if the combined summary is absent.

Run on current `docs/performance/bench_latest.json` → `PERF_GATE_RESULT passed=true`:

- `route_planner_p95` PASS (p95 163.22 / 250 ms)
- `compact_frame_bytes` PASS (1018 / 1064 B)
- `world_2p_tick_p50_p95` PASS (p50 5.24, p95 6.22)
- `match_scene_2p_frame_avg_p95` PASS (avg 5.10, p95 8.98; avg≤16.67, p95≤33.3)
- `world_8p_net_frame_build` PASS (avg 30.52, p95 31.77 / 50 ms)

Warnings unchanged (legacy 8p full snapshot diagnostic, map prewarm
report-only). `tests/unit/test_perf_bench.gd` updated with pass/fail/fallback
coverage for both new gates (missing `match_scene_2p` fails closed).

## Map preview metadata suite speed

`tests/integration/test_map_preview_metadata.gd` now caches deterministic
derived results per `_entry`: one validator result (`_validated`), one
`buildable_space` report (`_buildable`) and one layout node grid
(`_node_grid`, reused by `_count_tc_slots`), and builds alt-seed resource
layouts once per comparison. Test coverage/assertions are unchanged.

- Baseline (before fixture cache): **84,167 ms** (`SUITES=...`, 4 tests PASS).
- After fixture cache: **62,000 ms** (same 4 tests PASS, 1 suite, 0 failed;
  ~26% faster; measured on the shared host with other agents active, so
  wall-clock varies, but repeated hidden validations are removed). Remaining
  runtime is dominated by the 48 distinct deterministic
  `MapGenerator.generate_for_match` calls required to cover every
  archetype × size × seed (± fallback ids), which are real preview checks and
  were not skipped.

## Remaining limits

- Lazy grids without precomputed cells pay a one-time full-grid blocker
  callback sweep when the first long/unreachable query needs components
  (~170 ms on the 136×124 m benchmark callable; ~100 ms simple test callback).
  World grids are always precomputed (`RouteBlockMask`) so they pay only the
  ~1–3 ms run-length pass per version, and only when a query exceeds 512
  expansions.
- Reachable routes that need more than `MAX_EXPANSIONS` (60,000) still return
  a bounded partial route as before; the heuristic/weight was not changed.
- 8p world max tick 34.485 ms (artifact) remains an open world/AI-owned
  outlier (~1.2 ms over 33.3 ms one tick); avg/P95 pass and no route/cache
  change here affects it. Full benchmark rerun was intentionally skipped.
- `docs/performance/bench_latest.json` still reflects the earlier clean
  worktree run; the gate passes on it. Route/mask improvements above are from
  focused probes, not a full benchmark rerun.
