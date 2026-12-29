# Wars of Zurna performance baseline (P2-06 / scorecard #25)

Measured headless simulation, networking, pathfinding, map-prewarm and
presentation baseline for the reference host below.

> **Snapshot basis (latest — `c63b690` + PERF-4X patch, clean worktree):**
> `docs/performance/bench_latest.json` and the "Latest baseline — `c63b690` +
> PERF-4X patch" section below were measured on clean detached worktree
> `/tmp/opencode/perf_4x_c63` at commit `c63b690` (COMMAND-LAYER included,
> maps/definitions untouched) with the PERF-4X working patch copied in. One
> full benchmark run (`2026-12-28T11:38:19` UTC) produced world tick / route /
> network / match-scene rows; a companion `PERF_MAP_ONLY=1` run on the same
> clean worktree (`2026-12-28T11:42:08` UTC) produced canonical map
> prewarm/matrix rows merged into the artifact. The `8bf158a` pre-command-layer
> 4×/10-map baseline follows as the before-comparison; older rows are retained
> as history.
> **Follow-up (route connectivity robustness + mask prewarm + gate
> coverage):** run-length connected components now reject large disconnected
> pockets/islands in ≤512 A* expansions, and `RouteBlockMask` static prewarm
> dropped from 57.9→18.7 ms (2p mainland), 170.4→46.6 ms (8p), 1,850→70 ms
> (8p sea land) and 1,433→73 ms (8p sea naval) with full 211,200-cell parity
> (0 mismatches). `tools/check_perf_regression.gd` now also gates
> `match_scene_2p` (avg 5.10 / P95 8.98 ms) and 8p net combined frame build
> (avg 30.52 / P95 31.77 ms); current artifact passes all 5 gates. Details and
> focused probe numbers: `docs/integration/route_perf_robustness.md`.
>
> **Historical rows retained for comparison:** `8bf158a` pre-command-layer
> full baseline (`/tmp/opencode/perf_full_head`), `39fbaf1` pre-4×-map world
> pass (`/tmp/opencode/perf_world_head`), `26a8a8f` PERF baseline
> (`/tmp/opencode/perf_head`), `544bcc7` pre-map-load 4× map remeasure
> (`/tmp/opencode/perf_map_head`), and `1622639` + MAP-LOAD-PERF
> (`/tmp/opencode/map_perf_after`; details in `docs/integration/map_load_perf.md`).

- Artifact: `docs/performance/bench_latest.json`
- Runner: `tools/run_perf_benchmarks.gd` (SceneTree script)
- Pure helpers/config/regression math: `tools/bench_lib.gd`
- CI-friendly gate: `tools/check_perf_regression.gd`
- Unit tests: `tests/unit/test_perf_bench.gd` (pure math/config/gate, no scene boot)
- Related probes kept in `/tmp/opencode` during the run: `probe2.gd` (map/route
  breakdown), `probe_net.gd` (network split), `probe_attrib.gd` (8p option
  attribution). They are not committed game files.

## Reference host

| Field | Value |
|---|---|
| CPU | AMD Ryzen 9 5900X 12-Core Processor (24 logical CPUs) |
| OS / display driver | Linux / `headless` |
| Engine | Godot 4.8-stable (official), hash `6b1d9928daae3867beddb1110a99468b4b09cf34` |
| Measured at (UTC) | 2026-12-28T11:38:19 (full `c63b690`+PERF-4X patch run); 2026-12-28T11:42:08 (map-only confirmation, same clean worktree); 2026-12-28T10:27:50 (full `8bf158a` 4×/10-map before-comparison); 2026-12-28T10:28:54 (map-only confirmation `8bf158a`); 2026-12-28T09:01:18 (map remeasure `544bcc7`); 2026-12-28T07:42:26 (world-pass `39fbaf1`); 2026-12-28T05:37:09 (`26a8a8f` PERF baseline) |
| Tick scale | 1.0 (full matrix, no scaling) |
| Host note | Other agents were active in the main worktree; all published numbers were captured in separate clean worktrees (`/tmp/opencode/perf_4x_c63` at `c63b690`+PERF-4X patch, `/tmp/opencode/perf_full_head` at `8bf158a`, `/tmp/opencode/perf_map_head` at `544bcc7`, `/tmp/opencode/perf_world_head` at `39fbaf1`, `/tmp/opencode/perf_head` at `26a8a8f`) to avoid mid-run edits. Expect ±10–15% variance under shared load. |

## Commands

```bash
# Full matrix on clean 8bf158a (4x maps + 10 archetypes; all scenarios)
PERF_OUT_JSON=/tmp/opencode/perf_full_8bf158a.json \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /tmp/opencode/perf_full_head \
  --script res://tools/run_perf_benchmarks.gd

# Compact map-only confirmation on the same clean 8bf158a (map_prewarm_4p + map_matrix 2p/4p/8p/highlands)
PERF_MAP_ONLY=1 PERF_OUT_JSON=/tmp/opencode/perf_map_8bf158a.json \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /tmp/opencode/perf_full_head \
  --script res://tools/run_perf_benchmarks.gd

# Fast smoke mode (~20 s: 0.25× ticks/frames, 25 route queries, skips map prewarm)
PERF_FAST=1 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /tmp/opencode/perf_head \
  --script res://tools/run_perf_benchmarks.gd

# CI-friendly regression gate over the JSON artifact (exits 0 pass / 1 gate fail / 2 malformed)
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /tmp/opencode/perf_head \
  --script res://tools/check_perf_regression.gd
```

Env overrides: `PERF_OUT_JSON=<path>` (default `res://docs/performance/bench_latest.json`),
`PERF_TICK_SCALE=<float>` (clamped 0.05..4.0), `PERF_FAST=1` (fast matrix),
`PERF_MAP_ONLY=1` (map prewarm + map matrix only), `PERF_SKIP_SCENE=1` (skips
`match_scene_2p`), `PERF_JSON=<path>` for the gate.
Soft budget misses do **not** fail the benchmark exit code; the gate is a
separate opt-in command with explicit gates below.

## Budgets and verdict rules

| Budget | Threshold | Applies to | Source |
|---|---|---|---|
| Server simulation tick (avg and P95) | 33.3 ms | `world_2p/4p/8p` — one `SkirmishWorld.advance(1/30)` | 30 Hz server tick target (`AGENTS.md` §7.4) |
| Client frame (avg and P95) | 16.667 ms | `match_scene_2p` — `advance(1/30) + SkirmishMatch._process(1/30)`, headless | 60 FPS client target (informational; no GPU raster headless) |
| Legacy full snapshot wire size | 16,384 bytes | `world_8p` diagnostic (`var_to_bytes(SkirmishSnapshot.build(...))`) | Legacy diagnostic only; rooms stream compact frames |
| Compact wire frame | 1,064 bytes | max `SkirmishWire` frame (`HEADER_BYTES 24 + MAX_CHUNK_BYTES 1040`) per viewer envelope | `SkirmishWire.MAX_FRAME_BYTES` |
| Route planner query | 250 ms (avg + P95) | `route_planner` — 100 deterministic 136×124 m queries at 0.3 m cells | Gate threshold for broad river/forest detours; worst case reported |
| Net frame build (8p, 20 Hz) | 50 ms (avg + P95) | `world_8p.net_sync` keyframe + delta frame build across 8 viewers | 1 / 20 Hz snapshot interval |
| Map prewarm | report-only | `map_prewarm_4p` cold vs cached-definition/prepared-scene warm | `1622639` + map-load patch: cold 3,310.4 ms / warm 51.0 ms |
| Map matrix | report-only | `map_matrix` 2p/4p/8p mainland + 4p highlands generation/rebuild | Measured on `1622639` + map-load patch (4p row is an in-process cache hit) |

Verdicts: `pass` only when both avg and P95 are within budget; `fail` when
either exceeds; `unknown` for unavailable/zero-sample/report-only rows.

## Latest baseline — `c63b690` + PERF-4X patch (clean worktree)

Clean detached worktree `/tmp/opencode/perf_4x_c63` at commit `c63b690`
(COMMAND-LAYER included; no map/definition changes) with the PERF-4X working
files copied in: `route_planner.gd`, new `route_block_mask.gd`,
`skirmish_world.gd`, `skirmish_interest.gd`, `skirmish_view_sync.gd`. Full run
`2026-12-28T11:38:19` UTC; companion `PERF_MAP_ONLY=1` confirmation
`2026-12-28T11:42:08` UTC. Detailed change notes are in
`docs/integration/perf_4x.md`.

```bash
# Full matrix on clean c63b690 + PERF-4X patch worktree
PERF_OUT_JSON=/tmp/opencode/perf_4x_c63_patch.json \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /tmp/opencode/perf_4x_c63 \
  --script res://tools/run_perf_benchmarks.gd

# Companion canonical map prewarm/matrix rows (same clean worktree)
PERF_MAP_ONLY=1 PERF_OUT_JSON=/tmp/opencode/perf_4x_c63_map.json \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /tmp/opencode/perf_4x_c63 \
  --script res://tools/run_perf_benchmarks.gd

# Regression gate over the updated artifact
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tools/check_perf_regression.gd
```

### Server tick and scene frame (before `8bf158a` → after `c63b690` + patch)

| Scenario | Entities | Before avg / P50 / P95 / max ms | After avg / P50 / P95 / max ms | After verdict | Budget |
|---|---|---|---|---|---|
| `world_2p` | 316 | 6.578 / 5.444 / 6.437 / 57.876 | **5.999 / 5.240 / 6.217 / 36.393** | **pass** | 33.3 |
| `world_4p` | 584 | 11.017 / 10.672 / 13.091 / 13.936 | **10.404 / 10.245 / 10.842 / 13.634** | **pass** | 33.3 |
| `world_8p` | 1,130 | 28.507 / 27.718 / 31.883 / 34.570 | **27.839 / 27.122 / 29.511 / 34.485** | **pass** | 33.3 |
| `match_scene_2p` | 170 | 32.050 / 3.048 / 8.827 / 8,143.009 | **5.103 / 3.073 / 8.985 / 34.101** | **pass** | 16.667 |

- **`match_scene_2p` 8.14 s frame-35 spike fixed:** the first worker gather
  route that used to build the 0.3 m route grid synchronously inside
  `_tick_units` now uses an exact precomputed blocker mask built once at match
  start (one-time configure cost; see setup note below) plus a bounded
  unreachable-pocket partial search (`≤512` expansions, ~12–16 ms) and 0.1 m
  chord/edge clearance sampling. Avg 32.050 → **5.103 ms**, P95 8.827 →
  **8.985 ms**; one residual WORST frame is 34.101 ms (a valid first-route
  frame), P95/avg remain under the 16.667 ms client budget.
- **8p tick headroom slightly improved:** avg 28.507 → 27.839 ms, P95 31.883 →
  **29.511 ms** (< 33.3); max 34.485 ms is still ~1.2 ms over budget for one
  tick. 2p/4p ticks improved modestly (flat cached building OBB collision
  checks). World setup/configure grew by the route-mask prewarm: 2p
  setup 2,992 → 3,101 ms / configure 261 → 336 ms; 4p 3,607 → 3,786 ms /
  configure 445 → 561 ms; 8p 7,612 → 7,956 ms / configure 869 → 1,112 ms
  (map generation/rebuild variance contributes; 2p land mask static build
  ~58 ms + dynamic ~3 ms, naval static ~7 ms + dynamic ~3 ms in focused probe).

### Route planner, networking 8p and map rows

| Metric | Before `8bf158a` | After `c63b690` + patch | Budget | Verdict |
|---|---|---|---|---|
| `route_planner` avg / P50 / P95 / max | 32.709 / 8.025 / 153.373 / 545.977 | **33.496 / 12.474 / 163.218 / 455.226** | 250 ms P95 | **pass** |
| `route_planner` avg expansions / callbacks | 1,566.6 / 647,692 | **1,207.4 / 1,135,654** | — | — |
| 8p keyframe build (all viewers) | 54.35 ms | **29.73 ms** (P95 30.11 max 30.15) | 50 ms | **pass** |
| 8p delta build | 56.01 ms | **31.32 ms** (P95 31.92 max 32.03) | 50 ms | **pass** |
| 8p combined frame build avg / P95 | 55.18 / 56.11 | **30.52 / 31.77** (max 32.03) | 50 ms | **pass** |
| Max compact wire frame bytes | 1,018 B | **1,018 B** (max envelope 1,100 B; keyframe total 8,143 B) | 1,064 B | **pass** |
| Legacy full snapshot diagnostic | 49,556 B | **49,556 B** (JSON 26,767 B; build 1.306 ms) | 16,384 B | fail (diagnostic) |
| `map_prewarm_4p` cold / warm (map-only run) | 3,328.8 / 51.7 ms | **3,304.5 / 50.1 ms** | report-only | unknown |
| `map_2p_mainland` gen / rebuild / total | 784.8 / 1,818.1 / 2,602.9 | **776.3 / 1,820.5 / 2,596.8 ms** | report-only | unknown |
| `map_4p_mainland` (cached) gen / rebuild / total | 374.7 / 47.3 / 421.9 | **381.5 / 50.5 / 432.0 ms** | report-only | unknown |
| `map_8p_mainland` gen / rebuild / total | 1,818.0 / 4,970.6 / 6,788.7 | **1,818.3 / 4,973.6 / 6,791.9 ms** | report-only | unknown |
| `map_4p_highlands` gen / rebuild / total | 606.5 / 2,009.9 / 2,616.4 | **601.8 / 1,990.8 / 2,592.5 ms** | report-only | unknown |

- **8p network build fail fixed (sharing per-frame extraction):** the runner's
  legacy diagnostic rows `state_build_ms` (31.76 ms) and
  `resource_collect_ms` (18.68 ms) still call the per-viewer APIs directly;
  production `SkirmishViewSync.build_frames` now builds one shared frame
  context (`SkirmishInterest.build_shared_context`: player/site entries, alive
  entity records + production queues, static resource records/positions) and
  filters per viewer for fog visibility/interest only, preserving exact
  per-viewer state/resource records and encoded frame bytes (parity + hidden
  enemy leak tests in `tests/integration/test_skirmish_interest_shared.gd`).
  Keyframe/delta 54.35/56.01 → **29.73/31.32 ms**, with unchanged 1,018 B max
  frame bytes (1,100 B envelope adds RPC variant overhead and is diagnostic;
  the 1,064 B budget applies to compact frame bytes).
- **Route mask exactness/quality:** `RouteBlockMask` matches
  `is_position_blocked_for_unit(..., 0.38, &"land")` at all 211,200 authored-map
  cell centres (focused probe) and sampled continuous points; pure planner
  uses 0.1 m line/edge clearance now (more callbacks, max query 546 → 455 ms)
  and a deterministic 1.4 heuristic weight (avg expansions 1,567 → 1,207).
- **Map generation untouched:** map prewarm/matrix rows reproduced within
  variance; canonical cold/warm rows come from the companion map-only run and
  are merged in `docs/performance/bench_latest.json` (full-run prewarm
  cold=450.16/warm=61.60 ms was a cache hit from world_4p).
- **Verdicts:** all bench budgets **pass** (`world_2p/4p/8p`,
  `match_scene_2p`, `route_planner`, compact frame bytes, 8p frame build);
  legacy full snapshot remains an honest diagnostic fail (49,556 B vs 16 KiB).
- **Remaining limits:** `world_8p` max tick 34.485 ms still slightly over
  33.3 ms (P95 29.511 passes); `match_scene_2p` has one residual 34.101 ms
  frame (P95 8.985 passes); route mask only detects enclosed goal pockets up to
  1,024 cells (larger disconnected components can still fall back to full A*
  up to 60,000 expansions); precomputed route prewarm adds one-time match
  start/configure cost noted above; pre-existing unrelated failures in
  `tests/integration/test_unit_reachability_world.gd` (`enclosed_by_walls`,
  group arrival 3.208 > 3.2) and `test_buildings_block_units_world.gd` (group
  arrival 3.206 > 3.2) reproduce on clean `f21a1f5` before this patch.

## Historical full baseline — `8bf158a` (4× maps + 10 archetypes, pre-COMMAND-LAYER before-comparison)

Clean worktree `/tmp/opencode/perf_full_head` at `8bf158a` (MAP-LOAD-PERF
`78809ca` + AI-RECOVERY + map sheep/peak fixes committed; Command-agent main
edits excluded). Full run timestamp `2026-12-28T10:27:50` UTC; map-only
confirmation `2026-12-28T10:28:54` UTC. Host CPU/RAM context is unchanged.

### Server tick and scene frame (before `39fbaf1` small maps → after `8bf158a` 4× maps)

| Scenario | Entities `39fbaf1` → `8bf158a` | Before avg / P50 / P95 / max ms | After avg / P50 / P95 / max ms | Verdict | Budget |
|---|---|---|---|---|---|
| `world_2p` | 210 → **316** (54u/12b/250 nodes) | 5.797 / 4.512 / 5.448 / 60.844 | **6.578 / 5.444 / 6.437 / 57.876** | **pass** | 33.3 |
| `world_4p` | 381 → **584** (76u/20b/488 nodes) | 9.150 / 8.841 / 10.333 / 12.883 | **11.017 / 10.672 / 13.091 / 13.936** | **pass** | 33.3 |
| `world_8p` | 726 → **1130** (120u/40b/970 nodes) | 22.723 / 22.195 / 24.727 / 28.837 | **28.507 / 27.718 / 31.883 / 34.570** | **pass** (P95 31.88 < 33.3; max 34.57 slightly over) | 33.3 |
| `match_scene_2p` | 110 → **170** (9u/3b/158 nodes, 16,857 tree nodes) | 4.273 / 2.765 / 7.270 / 36.953 | **32.050 / 3.048 / 8.827 / 8,143.009** | **fail** (avg/P95 budget; single 8.14 s spike) | 16.667 |

- World tick pass despite 4× resources/entities and AI changes; 8p headroom
  narrowed (avg 22.72 → 28.51 ms, P95 24.73 → 31.88 ms, max 34.57 ms).
- **`match_scene_2p` failure is a real deterministic production spike, not
  noise:** P50 is 3.048 ms and P95 is 8.827 ms, but frame 35 spends
  **8,139.9 ms inside `SkirmishWorld._tick_units`** (reproduced in a focused
  probe: `_tick_units` 8,074 ms; tick 34 AI 28.7 ms then tick 35 worker
  `_plan_route` → `SkirmishWorld.plan_land_route` → `RoutePlanner.find_path`).
  On the 144×132 m 2p 4× map the lazy route grid has ~0.3 m cells (≈211k
  cells); a first worker gather/build route evaluates most cells through the
  world blocker callback (`is_position_blocked_for_unit`, ~40 µs/cell),
  costing ~8 s in one tick. **Suggested patch for Command/world owner:** in
  `SkirmishWorld._is_route_point_blocked` / RoutePlanner grid population use a
  spatially indexed blocker check (terrain water/mountain mask precomputed
  once per map, buildings/natural obstacles via spatial grid instead of
  per-cell full predicates), or prebuild the route grid in loading/chunked
  frames / use a coarser `ROUTE_CELL_SIZE` (0.45–0.5 m cuts cells ~2.3–2.8×),
  and/or resolve worker gather target cells to reachable passable cells before
  A* explores the whole component. Verified numbers are in this table; world
  files were not edited by PERF.
- Setup breakdown on `8bf158a` (to contrast with pre-4× `39fbaf1`):
  - 2p: `map_generation_ms` 648→774, `map_rebuild_ms` 1921→1957,
    `world_configure_ms` 325→261, setup 2894→2992 ms.
  - 4p: 2768→672, 3180→2490, 603→445, setup 6550→3607 ms.
  - 8p: 1195→1805, 7391→4938, 1492→869, setup 10078→7612 ms.
  - `match_scene_2p` boot 5222→5633 ms; tree nodes 16,857.

### Route planner and network 8p (`39fbaf1` → `8bf158a`)

| Metric | `39fbaf1` | `8bf158a` | Budget | Verdict |
|---|---|---|---|---|
| `route_planner` avg / P50 / P95 / max | 31.281 / 7.710 / 146.552 / 511.944 | **32.709 / 8.025 / 153.373 / 545.977** | 250 ms P95 | **pass** |
| 8p keyframe build (all viewers) | 40.95 ms | **54.35 ms** (P95 54.37) | 50 ms | **fail** |
| 8p delta build | 42.81 ms | **56.01 ms** (P95 56.14) | 50 ms | **fail** |
| 8p combined frame build avg / P95 | 41.88 / 43.13 | **55.18 / 56.11** | 50 ms | **fail** |
| `build_state` all viewers | 23.20 ms | **31.39 ms** | — | — |
| `collect_resource_records` all viewers | 11.36 ms | **17.94 ms** | — | — |
| Max compact wire frame bytes | 1,018 B | **1,018 B** (total keyframe 8,143 B; envelope 1,100 B) | 1,064 B | **pass** |
| Legacy full snapshot diagnostic | 49,500 B | **49,556 B** (JSON 26,767 B) | 16,384 B | fail (diagnostic) |

- **Net frame budget fail attribution:** the 4× 8p map has 970 resource nodes
  (vs 566) and `SkirmishViewSync.build_frames` calls `build_state` +
  `collect_resource_records` once per viewer (8×): resource fog filtering scans
  970 nodes × 8 viewers = 7,760 checks (11.36 → 17.94 ms directly) and
  `get_alive_entities_by_owner()`/entity extraction runs per viewer (state
  23.20 → 31.39 ms). **Suggested patch for world/network owner:** build one
  owner entity snapshot and one `get_resource_nodes()` array per frame in
  `SkirmishViewSync.build_frames`, pass them into `build_state` /
  `collect_resource_records`, and hoist per-viewer resource fog queries or
  cache explored-cell lookups; this should recover ~10–15 ms and bring 8p
  frames under 50 ms without changing protocol bytes. Compact frames and
  budget gate remain passing.

### Map prewarm / matrix confirmation (`8bf158a` map-only vs `78809ca` / `544bcc7`)

Companion `PERF_MAP_ONLY=1` on clean `8bf158a` confirms the MAP-LOAD-PERF
(`78809ca`) numbers within run variance:

| Metric | `544bcc7` pre-load-opt | `78809ca` | `8bf158a` confirmation |
|---|---|---|---|
| `map_prewarm_4p` cold | 9,893.4 ms | 3,310.4 ms | **3,328.8 ms** |
| `map_prewarm_4p` warm | 7,496.6 ms | 51.0 ms | **51.7 ms** |
| 2p mainland gen / rebuild / total | 2,280.6 / 4,056.8 / 6,337.4 | 768.5 / 1,805.2 / 2,573.6 | **784.8 / 1,818.1 / 2,602.9** |
| 4p mainland (cached) gen / rebuild / total | 2,205.6 / 7,499.5 / 9,705.0 | 377.6 / 50.6 / 428.2* | **374.7 / 47.3 / 421.9*** |
| 8p mainland gen / rebuild / total | 6,789.5 / 20,945.8 / 27,735.3 | 1,796.9 / 4,956.0 / 6,752.9 | **1,818.0 / 4,970.6 / 6,788.7** |
| 4p highlands gen / rebuild / total | 1,264.5 / 4,938.4 / 6,202.9 | 601.9 / 1,964.7 / 2,566.6 | **606.5 / 2,009.9 / 2,616.4** |

\* 4p matrix row immediately follows `map_prewarm_4p` with the same
seed/size/players/archetype, so it is an in-process `MapPreparedCache` hit;
standalone cold 4p remains ~2.4–3.0 s (see `docs/integration/map_load_perf.md`).
In the full run itself, `map_prewarm_4p` cold=450.58 ms / warm=60.16 ms because
world_4p had already prepared the same 4p mainland definition earlier in the
process; canonical cold is the map-only 3,328.8 ms above with
`cold_prepared/warm_prepared=true`.

### Latest verdicts and remaining hot spots

- **Pass:** `world_2p`, `world_4p`, `world_8p` ticks; `route_planner` P95;
  compact frame bytes (1,018 B); map prewarm/matrix cache and generation
  targets; regression gate `PERF_GATE_RESULT passed=true` (warnings only
  legacy snapshot diagnostic + map prewarm report-only).
- **Fail (honest, not waived):** `match_scene_2p` avg 32.05 ms/max 8,143 ms
  (single deterministic 8.14 s `_tick_units` route-grid spike on 4× maps);
  8p net frame build 55.18 ms avg vs 50 ms (resource/entity snapshot per
  viewer with 970 nodes). Both have exact hotspot attribution and suggested
  patches above; world/network production files were not edited by PERF.
- **Unchanged diagnostic:** legacy full snapshot 49,556 B vs 16 KiB
  (streamed frames stay ≤1,018 B).
- **Remaining:** 8p tick headroom is narrow (P95 31.88/33.3, max 34.57); route
  worst-case detour max 546 ms; full benchmark matrix runtime now includes
  4× map world/net load; Command-agent world edits should re-check these rows
  after landing.

## World-bound optimization pass — historical baseline (`39fbaf1` + PERF-WORLD)

Applied in this pass (all behaviour-preserving; targeted tests below):

- **Fog/visibility:** `FogGrid.begin_visibility_pass/reveal_circle/commit_visibility_pass`
  track only pass/visible cells (no full-grid scan per viewer per tick);
  `VisibilityService.update_from_world` caches each viewer's source
  `(entity_id, XZ, radius)` list and skips the grid commit when unchanged;
  manual `begin_update/add_vision_source/commit_update` passes invalidate the
  cache so manual reveals still work; discrete spawn/death/construction/vision
  changes alter the source list and apply immediately on the same tick.
- **Auto-attack:** `_tick_auto_attack` builds one hostile/visible candidate
  list per owner per tick, caches per-(owner,target) visibility once, filters
  targets farther than every asking unit's max vision before any fog lookup,
  caches hostile-owner sets, and uses direct position visibility for hostile
  unit targets (exactly equivalent to `is_entity_visible_to` there). Every-tick
  acquisition timing and deterministic target selection are unchanged.
- **Income:** `_tick_income` reuses one `get_passive_income_breakdown` per
  player for both passive and trade passes (exact same accumulator/signal
  order), halving snapshot work.
- **Resource nodes:** static trees/wood/stone/gold/fish/intact bushes skip
  `advance_behavior` (no-op for them); animal/berry/tree events keep entity
  order; livestock tick receives only sheep; deer startle uses squared
  distances; livestock ownership snapshots owned entity positions once per
  0.5 s ownership tick instead of scanning all entities per (sheep × player)
  (removes the periodic ~45 ms spike).
- **Towers/blockers:** `_tick_towers` snapshots alive units per owner once per
  tick (still filters dead targets after each shot); unit push-out builds
  blocker OBB/AABB once per tick with a conservative AABB prefilter.
- **Network interest:** `SkirmishInterest.build_state` uses a new
  `SkirmishWorld.get_alive_entities_by_owner()` single-pass owner snapshot;
  `collect_resource_records` skips `sort_custom` when ids arrive sorted and
  uses one explored lookup per node (explored includes VISIBLE).

### Server tick (tick_scale = 1.0, same runner)

| Scenario | Before: `26a8a8f` avg / P50 / P95 / max ms | Before verdict | After: `39fbaf1` avg / P50 / P95 / max ms | After verdict | Budget |
|---|---|---|---|---|---|
| `world_2p` (210 entities) | 23.838 / 22.781 / 23.895 / 77.722 | pass | **5.797 / 4.512 / 5.448 / 60.844** | **pass** | 33.3 |
| `world_4p` (381 entities) | 59.877 / 59.769 / 64.068 / 67.540 | fail | **9.150 / 8.841 / 10.333 / 12.883** | **pass** | 33.3 |
| `world_8p` (726 entities) | 169.201 / 166.385 / 190.551 / 211.063 | fail | **22.723 / 22.195 / 24.727 / 28.837** | **pass** | 33.3 |
| `match_scene_2p` (headless frame) | 3.926 / 2.504 / 6.662 / 36.512 | pass | 4.273 / 2.765 / 7.270 / 36.953 | pass | 16.667 |

Mid-pass checkpoints (same worktree, before remaining base-world/tower/resource
fixes): 8p went 169.2 → 50.5 ms after fog/auto owner-cache, → 36.9 ms after
blocker/income/resource fixes, → 22.7 ms after tower/auto-prefilter/livestock
fixes. All three tick budgets now **PASS** (avg and P95).

### Attribution after world pass (`probe_attrib.gd`, 8p eight, 20 ticks)

| Variant | Before `26a8a8f` avg / P50 / P95 ms | Mid `39fbaf1` avg / P50 / P95 ms | Final avg / P50 / P95 / max ms |
|---|---|---|---|
| all on (fog + auto + AI) | 165.82 / 163.34 / 172.76 | 49.07 / 46.84 / 47.53 | **22.12 / 21.71 / 22.25 / 28.55** |
| AI off | 167.79 / 164.92 / 168.06 | 48.98 / 46.63 / 47.49 | 22.32 / 21.87 / 22.54 / 28.69 |
| Fog off | 97.45 / 94.75 / 101.47 | 47.87 / 45.56 / 46.36 | 20.03 / 19.65 / 20.20 / 26.40 |
| Fog + auto off | 29.19 / 26.98 / 27.63 | 37.12 / 34.83 / 35.24 | 17.30 / 16.90 / 17.56 / 23.76 |
| All off | 28.74 / 26.42 / 27.00 | 36.88 / 34.60 / 35.50 | 17.70 / 17.58 / 18.79 / 23.73 |

Final 8p phase profile (`probe_phases.gd`, 30 ticks): `_tick_resource_nodes`
~10.2 ms (live animal behaviour ~7 ms, livestock ~2.7 ms), `_tick_units`
~5.4 ms, `_tick_income` ~4.65 ms, `_update_visibility` ~2.2 ms, final bound
sweep ~1.2 ms, `_tick_towers` ~0.94 ms, all other phases <0.2 ms. AI is ~0 ms
in this window. Remaining cost is now mostly live-animal behaviour and passive
income snapshot construction, not fog/auto-attack.

### Network frame build after world pass (`world_8p`)

| Metric | Before `26a8a8f` | Final `39fbaf1` | Budget | Verdict |
|---|---|---|---|---|
| Keyframe build, all 8 viewers | 57.05 ms | **40.95 ms** (P95 41.14, max 41.16) | 50 ms | **pass** |
| Delta build, all 8 viewers | 58.65 ms | **42.81 ms** (P95 43.24, max 43.31) | 50 ms | **pass** |
| Combined frame build avg / P95 | 57.85 / 59.05 ms | **41.88 / 43.13 ms** | 50 ms | **pass** |
| `build_state` all viewers | 33.43 ms | **23.20 ms** | — | — |
| `collect_resource_records` all viewers | 16.97 ms | **11.36 ms** | — | — |
| Max compact wire frame | 1,018 B | **1,018 B** | 1,064 B | **pass** |
| Legacy full snapshot diagnostic | 49,500 B | 49,500 B | 16,384 B | fail (diagnostic only) |

### Remaining limits / follow-ups after world pass

- **Map prewarm/rebuild after map-load patch (`1622639` + patch):**
  `map_prewarm_4p` cold is 3,310 ms and warm 51 ms (was 9,893 / 7,497 ms);
  8p total is 6,753 ms (gen 1,797 + rebuild 4,956, was 27,735 ms); 2p total
  2,574 ms; 4p highlands 2,567 ms. Cold 4p standalone rebuild is ~2.4–3.0 s
  (the `map_matrix` 4p row is an in-process prepared-scene cache hit from the
  preceding prewarm). See `docs/integration/map_load_perf.md`; re-baselining
  world tick/net load on the larger maps is still pending.
- **Live animal behaviour** is the largest remaining tick phase (~7 ms at 8p).
  Further optimization belongs in `ResourceNodeEntity`/behavior lambdas or
  spatial staggering; not changed here to avoid altering animal timing.
- **Long-run probe observation (outside the 30-tick benchmark window):** an
  extended 60-tick 8p probe showed a 236 ms AI tick at tick 54 and a ~40 s
  `_tick_units` spike at tick 55 (likely a mass order/route or AI wave event).
  This is not in the measured 30-tick budget matrix and needs a dedicated
  follow-up profile before release claims for longer matches.
- Legacy full-snapshot diagnostic remains 3× over the old 16 KiB budget (rooms
  stream compact chunks ≤1,064 B; we did not hide/remove the diagnostic).
- `test_livestock_control.gd::test_request_move_livestock_validation_and_feedback`
  and `test_skirmish_net_sync.gd::test_extended_command_codec_matrix` fail
  identically on clean `39fbaf1` (pre-existing stale fixtures; verified with
  single-method reruns on a clean worktree; not caused by this pass).

## Historical `26a8a8f` baseline: server tick before vs after (tick_scale = 1.0)

"Before" = clean `26a8a8f` with the previous runner (same host, baseline
re-run). "After" = `26a8a8f` + PERF-BASELINE patch with the new runner.
The previous published 2026-12-27 baseline (20.971 / 22.224 ms for 2p) is
superseded by this re-run.

| Scenario | Entities | Before avg / P50 / P95 / max ms | Before verdict | After avg / P50 / P95 / max ms | After verdict | Budget |
|---|---|---|---|---|---|---|
| `world_2p` (duel, 54u/12b/144 nodes) | 210 | 46.833 / 23.004 / 25.194 / 2135.961 | fail (one 2.14 s spike) | 23.838 / 22.781 / 23.895 / 77.722 | **pass** | 33.3 |
| `world_4p` (four, 76u/20b/285 nodes) | 381 | 61.505 / 60.688 / 66.697 / 70.129 | fail | 59.877 / 59.769 / 64.068 / 67.540 | **fail** | 33.3 |
| `world_8p` (eight, 120u/40b/566 nodes) | 726 | 169.224 / 166.730 / 189.648 / 210.309 | fail | 169.201 / 166.385 / 190.551 / 211.063 | **fail** | 33.3 |
| `match_scene_2p` (headless frame) | 110 | 6.844 / 2.487 / 6.422 / 935.219 | pass | 3.926 / 2.504 / 6.662 / 36.512 | **pass** | 16.667 |

- The `26a8a8f` 2p spike (2,136 ms, and 935 ms in the scene) was the first
  `RoutePlanner.ensure_grid` eager sweep (52,884 blocker callbacks at 0.3 m
  cells). It is gone after the lazy grid change (after max tick 77.7 ms).
- **4p/8p tick budgets remain FAIL and are not waived.** They are dominated by
  world-owned fog/auto-attack work (attribution below). `world_4p`/`world_8p`
  do not improve from the route/net/map changes.

### Fresh option attribution (`probe_attrib.gd`, 8p eight map, 20 ticks, same host)

| Variant | Avg ms | P50 ms | P95 ms | Max ms |
|---|---|---|---|---|
| fog + auto-attack + AI on (`all_on`) | 165.82 | 163.34 | 172.76 | 208.19 |
| AI off (`ai_off`) | 167.79 | 164.92 | 168.06 | 215.22 |
| Fog off (`fog_off`, auto+AI on) | 97.45 | 94.75 | 101.47 | 141.35 |
| Fog + auto-attack off (`fog_auto_off`, AI on) | 29.19 | 26.98 | 27.63 | 72.58 |
| All off (`all_off`, AI off) | 28.74 | 26.42 | 27.00 | 71.96 |

Attribution at 8p: **fog ~68 ms (~41%)**, **auto-attack ~68 ms (~41%)**,
base world simulation ~29 ms (~18%); **AI is ~0 ms** in this measurement.
Dominant hot spots at `26a8a8f` (read-only for PERF-BASELINE):
`SkirmishWorld.advance()` → `_update_visibility()` (lines 938–950, 4363–4365)
calls `VisibilityService.update_from_world()` (8 viewer fog grids rebuilt every
tick), and `_tick_auto_attack()` (lines 4692–4757) builds an O(N²) candidate
Dictionary list and calls `is_entity_visible_to()` per candidate pair.

Suggested minimal follow-up in `skirmish_world.gd` (HERO-RPG/lead to apply
after world edits settle; **not applied here** because the file is owned by
another active agent):

1. `_tick_auto_attack`: collect each owner's visible hostile units once per
   tick (or reuse `get_visible_enemy_unit_ids(player_id)`), filter candidates
   by `vision^2` squared distance before building dictionaries, and stagger
   idle acquisition to every 3rd tick (`unit.entity_id % 3 == tick % 3`).
2. `_update_visibility`: skip per-viewer fog-grid rebuilds when no vision
   source of that viewer moved/mutated since last revision (source fingerprint
   cache), or update fairly at 10–15 Hz and force an update on spawn/death/
   building completion; keep the current immediate update for discrete events.

## Snapshot and compact network frames (`world_8p`)

Legacy full-snapshot diagnostic (kept honest; rooms do not send this format):

| Metric | Before (`26a8a8f`) | After | Budget | Verdict |
|---|---|---|---|---|
| `SkirmishSnapshot.build` (20 runs) | avg 1.276 ms | avg 1.288 ms, P95 1.402 ms, max 1.404 ms | none | — |
| Legacy `var_to_bytes(snapshot)` | 49,500 B | 49,500 B | 16,384 B | **fail** (diagnostic) |
| Legacy `JSON.stringify(snapshot)` | 26,573 B | 26,573 B | 16,384 B | fail (diagnostic) |

Actual streamed room protocol (`SkirmishViewSync.build_frames` +
`SkirmishWire.encode`, 8 viewers, keyframe then delta):

| Metric | Before (`probe_net.gd`) | After (`bench_latest.json`) | Budget | Verdict |
|---|---|---|---|---|
| Keyframe build, all 8 viewers | 68.2 ms | **57.05 ms** (P95 57.45, max 57.51) | 50 ms | fail at 8p |
| Delta build, all 8 viewers | 67.4 ms | **58.65 ms** (P95 59.16, max 59.24) | 50 ms | fail at 8p |
| Combined frame build avg / P95 | — | 57.848 / 59.054 ms | 50 ms | fail at 8p |
| `SkirmishInterest.build_state` all 8 viewers | 31.8 ms | 33.43 ms | — | — |
| `collect_resource_records` all 8 viewers | 17.1 ms | 16.97 ms | — | — |
| `_fill_resource_ops` all 8 viewers | 32.1 ms | **19.1 ms** (`probe_net.gd`) | — | improved |
| Keyframe envelopes / keyframe bytes (all viewers) | — | 8 (1/viewer) / 8,140 B | — | — |
| **Max wire frame bytes** (`env.f` header+chunk) | — | **1,018 B** | 1,064 B | **pass** |
| Max RPC envelope variant bytes (`var_to_bytes(env)`) | — | 1,100 B | — | transport overhead only |
| Delta envelopes | — | 8 (1/viewer) | — | — |

Optimization applied: `skirmish_view_sync.gd::_fill_resource_ops` now computes
nearest-anchor distance once per changed resource (decorate/sort) instead of
rescanning all anchors inside every sort comparison, avoids a redundant
record `duplicate()`, and defers `allowed_by_id` construction until removal
checks are needed. **Superseded by the world pass above:** final
`build_state` is 23.20 ms and `collect_resource_records` 11.36 ms (owner
snapshot + sort skip), bringing the 8-viewer frame build to 40.95 / 42.81 ms
under the 50 ms budget. Historical proposed patch kept for reference:

```gdscript
# collect_resource_records: skip the lambda sort when nodes already arrive in
# ascending id order (world entity list is creation/id ordered); sort only on
# fallback. Also hoist is_fog_enabled()/viewer_slot checks out of the loop.
var last_id: int = -1
var sorted: bool = true
for node in world.get_resource_nodes():
    ... # existing filters + append
    if node.entity_id < last_id: sorted = false
    last_id = node.entity_id
if not sorted:
    result.sort_custom(...)
```

(Keep the fallback so any non-id-ordered source stays deterministic.)

## Route planner / A* (100–200 unit pathfinding cost)

Optimizations applied to `scripts/domain/world/route_planner.gd` (deterministic,
all continuous edge/line clearance checks preserved):

- **Lazy tri-state grid**: `ensure_grid` no longer invokes the world blocker
  callback for every 0.3 m cell up front; cells are evaluated on first use and
  cached (grid 453×413 = 187,089 cells at 8p). Grid "build" is now ~0.1 ms
  instead of 1.0–6.0 s.
- **Compact edge cache**: continuous edge-clearance results are stored in a
  2-bit-per-direction `PackedByteArray` (4 directions/cell) instead of a
  Dictionary, with inline index math in A*.
- **Flat-index A* + inline binary heap**: removed per-neighbour `Vector2i`
  allocations, inlined heap sift/tie-break (`f`, then `h`, then flat index),
  reused heap storage; exact same deterministic tie-break order.
- **Bounded suboptimal heuristic** (`HEURISTIC_WEIGHT = 1.2`): all emitted
  chords/edges are still continuous-clear verified; routes stay near-shortest
  while obstacle-dense/detour queries expand fewer nodes. `line_clear` drops
  the redundant per-sample convex-safe-rect test and dedupes `is_clear_at`
  calls for `from`/`to`.

| Measurement | Before (`26a8a8f`) | After |
|---|---|---|
| `probe2.gd` 2p grid build | 995.2 ms | 0.0 ms (lazy) |
| `probe2.gd` 2p 30 world routes avg | 308.5 ms (7036 exp avg) | 107.4 ms (1399 exp avg) |
| `probe2.gd` 4p grid build / 30 routes avg | 1992.1 ms / 121.4 ms | 0.1 ms / 88.5 ms |
| `probe2.gd` 8p grid build / 30 routes avg | 6016.4 ms / 90.8 ms | 0.2 ms / 68.9 ms |
| `route_planner` scenario (100 queries, 136×124 m, 0.3 m cells, 12 forest discs + 2 broad-opening barriers) | old planner was not benchmarked as a scenario; eager grid 52,800+ cells + 30-query probe above | grid_build **0.145 ms**; avg **31.967 ms**, P50 **7.796 ms**, P95 **149.482 ms**, max **532.335 ms**; avg expansions 1566.6, avg edge checks 2865.0, avg waypoints 1.74, 100/100 ok |
| `route_planner` verdict vs 250 ms budget | — | **pass** (P95 149.5, avg 32.0) |

Worst-case note: a long detour around a narrow gap on a 136×124 m map can still
expand ~25–40k cells and take ~0.5 s in GDScript (max 532 ms above; ad-hoc
narrow-gap stress probe reached 722 ms at weight 1.2 vs 1,481 ms on the old
planner). Real units also benefit from the world route cache; further gains
would need a hierarchical/coarse-to-fine or JPS-class planner (not done here
because of continuous edge-blocker correctness and scope).

## Map generation, rebuild and lobby prewarm (map-load optimization pass)

Measured once before on clean `1622639` (`/tmp/opencode/map_perf_before`) and
once after on clean `1622639` + map-load patch (`/tmp/opencode/map_perf_after`)
with `PERF_MAP_ONLY=1`. Full breakdown, profiling and optimization notes:
`docs/integration/map_load_perf.md`. `map_matrix` uses seed 4242 and default
template (`base = null`); the world scenarios above passed the authored base
definition, which produces the same default mainland template.

### Prewarm (`map_prewarm_4p`, same 4p mainland definition)

| Metric | Before `1622639` | After `1622639` + patch | Change |
|---|---:|---:|---:|
| cold (generation + rebuild + cache store) | 9,873.2 ms | **3,310.4 ms** | -66.5% |
| warm (cached definition + prepared-scene restore) | 7,453.6 ms | **51.0 ms** | -99.3% |
| cold / warm prepared | true / true | true / true | handoff intact |

### Map matrix (`generate_for_match` + `TestValleyMap._ready`)

| Case | Before gen / rebuild / total ms | After gen / rebuild / total ms | Total change |
|---|---|---|---:|
| 2p mainland (`duel`, 144×132 m) | 2,269.9 / 4,049.8 / 6,319.8 | **768.5 / 1,805.2 / 2,573.6** | -59.3% |
| 4p mainland (`four`, 180×164 m) | 2,211.7 / 7,552.7 / 9,764.3 | **377.6 / 50.6 / 428.2**\* | -95.6%\* |
| 8p mainland (`eight`, 272×248 m) | 6,777.1 / 20,812.3 / 27,589.3 | **1,796.9 / 4,956.0 / 6,752.9** | -75.5% |
| 4p highlands (`four`, new archetype) | 1,250.0 / 4,882.2 / 6,132.2 | **601.9 / 1,964.7 / 2,566.6** | -58.1% |

\* In-process cache hit from preceding `map_prewarm_4p` (same definition);
standalone cold 4p rebuild is ~2.4–3.0 s (profile probe + PackedScene pack) and
standalone 4p generation ~0.67 s.

- **Root causes found:** `MapResourceLayout` tree-cell terrain checks + repeated
  layout builds (4.95 s at 8p, called twice in rebuild), duplicate duel/validator
  validation and connectivity checks, 4-per-cell terrain height sampling +
  SurfaceTool collision mesh, per-candidate full `choppables` scan in
  `ValleyForests` pool (2.87 s 8p), trig-heavy mountain shell colours, and no
  prepared-scene reuse (warm rebuilt everything).
- **Optimizations:** tile-cell/spawn/zone caches + spatial grids + layout cache
  (fresh copies for public API, shared read-only for internal callers);
  TerrainShape bbox early rejects + single river sample; connectivity feature
  bbox prefilter; duplicate validation removal; shared height grids + direct
  ArrayMesh/collision faces (bit-identical terrain arrays); choppable spatial
  hash + forbidden-feature bbox rejects; mountain shell bbox prefilter + lazy
  active heights; backdrop single border-height sample; new
  `MapPreparedCache` PackedScene keyed by full definition signature (LRU 2,
  localizes tinted materials, reapplies env/metadata; `NetworkMatchMapCache`
  definition cache/handoff unchanged).
- **After profile (manual stages, excluding pack):** 4p rebuild 2,438 ms
  (terrain 579, forests 463, mountains 47, backdrop 471, water 203, nav 119,
  ground 505); 8p rebuild 4,787 ms (terrain 1,582, forests 994, mountains 134,
  backdrop 611, water 285, nav 325, ground 760). Prepared-scene restore probe:
  4p ~50 ms / 8p ~109 ms.
- **Scope note:** clean `1622639` worktrees (main worktree AI edits untouched).
  World tick/net/route/scene rows in this document and `bench_latest.json`
  remain the `39fbaf1` pre-4×-map baseline; a full benchmark run on the larger
  maps is still needed to re-baseline simulation load.

### Prewarm: before (`39fbaf1` small maps) → after (`544bcc7` 4× maps)

| Metric | `39fbaf1` (pre-4×) | `544bcc7` (4× maps) | Change |
|---|---|---|---|
| `map_prewarm_4p` cold (generation + TestValley rebuild) | 5,921.2 ms | **9,893.4 ms** | +67% (1.67×) |
| `map_prewarm_4p` warm (cached definition + rebuild) | 3,196.5 ms | **7,496.6 ms** | +135% (2.35×) |
| Definition cache saving (cold − warm) | 2,724.7 ms | **2,396.8 ms** | generation cache still saves ~24% of cold |
| `map_prewarm_4p` cold prepared / warm prepared | true / true | true / true | cache handoff intact |

### Map matrix (`544bcc7` vs `39fbaf1` world-scenario breakdown)

| Case | `39fbaf1` gen / rebuild / total ms | `544bcc7` gen / rebuild / total ms | Total change |
|---|---|---|---|
| 2p mainland (`duel`, 144×132 m) | 648.1 / 1,920.7 / 2,568.8 | **2,280.6 / 4,056.8 / 6,337.4** | 2.47× |
| 4p mainland (`four`, 180×164 m) | 2,767.7 / 3,180.0 / 5,947.7 | **2,205.6 / 7,499.5 / 9,705.0** | 1.63× |
| 8p mainland (`eight`, 272×248 m) | 1,195.0 / 7,391.0 / 8,586.0 | **6,789.5 / 20,945.8 / 27,735.3** | 3.23× |
| 4p highlands (`four`, new archetype) | n/a | **1,264.5 / 4,938.4 / 6,202.9** | new row |

- **TestValley rebuild is the dominant prewarm cost:** warm 4p is 7.50 s
  (same as the standalone 4p rebuild 7.50 s); 8p rebuild is 20.95 s. Terrain,
  forest, mountain and dressing mesh/node construction scales roughly with the
  4× area (`_rebuild_all` in `test_valley_map.gd`).
- **Generation:** 4p mainland generation dropped on this seed (2.77 s → 2.21 s,
  validation retry variance); 8p mainland generation rose to 6.79 s (worst
  row), while new 4p highlands generation is 1.26 s. `NetworkMatchMapCache`
  definition cache avoids repeating this on same-signature rematch/lobby
  re-entry (saves 2.40 s at 4p), but cannot hide the 7.50 s rebuild.
- **Low-hanging cache/tooling result:** no further safe change was made in
  `NetworkMatchMapCache` this pass — cold/warm cache paths already work
  (`cold_prepared`/`warm_prepared` true) and the remaining cost is the
  presentation map rebuild (outside perf/map ownership). Candidate map/entity
  follow-ups: split or defer non-collider dressing/forest/mountain mesh
  construction, and cut repeated validation retries for 8p generation.
- **Scope note:** these numbers are tied to `544bcc7` clean worktree (maps
  committed; main worktree AI-RECOVERY edits untouched). World tick/net/route/
  scene rows in this document and `bench_latest.json` remain the `39fbaf1`
  pre-4×-map baseline; a full benchmark run on the larger maps is still needed
  to re-baseline simulation load (entities/resource nodes also scale with the
  4× maps).

## Memory monitors (after run, same process)

| Point | Static memory | Peak static | Nodes | Objects |
|---|---|---|---|---|
| Process baseline (before scenarios) | 111.14 MB | 224.35 MB | 1 | 1,752 |
| After `world_2p` | 245.95 MB (+134.81) | 246.40 MB | 18,105 | 35,966 |
| After `world_4p` | 339.54 MB (+208.28) | 339.68 MB | 32,126 | 62,511 |
| After `world_8p` | 544.55 MB (+403.33) | 545.49 MB | 61,971 | 118,795 |
| After `match_scene_2p` | 306.73 MB (+143.51) | 546.99 MB | 11,850 | 29,604 |

Static memory excludes GPU/VRAM and external allocations. These memory rows
are from the `39fbaf1` pre-4×-map run; expect higher peaks on `544bcc7` maps
(roughly 4× resource nodes/terrain) until a full benchmark re-run replaces
them alongside the world tick/net rows.

## CI-friendly regression gate

Command above (`tools/check_perf_regression.gd`). Gates are deliberately
low-noise; known open world-bound misses are printed as warns, not hidden:

| Gate | Rule | Latest artifact (`8bf158a`) |
|---|---|---|
| `route_planner_p95` | status ok and P95 <= 250 ms | PASS (p95 153.37) |
| `compact_frame_bytes` | 8p max compact wire frame <= 1,064 B | PASS (1,018 B) |
| `world_2p_tick_p50_p95` | 2p P50 <= 33.3 ms and P95 <= 49.9 ms (1.5× graceful CI allowance) | PASS (p50 5.44, p95 6.44) |
| Warnings (report-only) | legacy full snapshot >16 KiB diagnostic, map prewarm cold/warm (`8bf158a`: cold 3,329 ms / warm 52 ms; gate wording still mentions definition cache only — MapPreparedCache handles warm restore) | emitted |
| Map rows | `map_prewarm_4p` / `map_matrix` from companion `PERF_MAP_ONLY=1` on clean `8bf158a` | merged into `bench_latest.json` with `map_remeasure` metadata; gate `PERF_GATE_RESULT passed=true` |

Follow-up: the gate now also includes `match_scene_2p_frame_avg_p95`
(avg ≤ 16.667 ms, P95 ≤ 33.3 ms) and `world_8p_net_frame_build` (combined
keyframe+delta avg/P95 ≤ 50 ms). On the current
`docs/performance/bench_latest.json` both PASS (5.10 / 8.98 ms and
30.52 / 31.77 ms); see `docs/integration/route_perf_robustness.md`.

Gate logic is pure in `BenchLib.evaluate_regression` and unit-tested in
`tests/unit/test_perf_bench.gd` (pass/fail/warnings synthetic reports).

## Findings, remaining hot spots and limitations

- **Latest (`8bf158a` full 4×/10-map):** 2p/4p/8p tick and route/compact-frame
  budgets pass; **open failures** are `match_scene_2p` (deterministic 8.14 s
  spike at frame 35 in `_tick_units` → worker `_plan_route` → RoutePlanner
  lazy grid on the ~211k-cell 2p 4× map) and 8p net frame build 55.18 ms vs
  50 ms (970 resource nodes × 8 viewers + per-viewer entity snapshot).
  Suggested patches and exact attribution are in the latest section; world/
  network production was not edited by PERF.
- **Historical (`39fbaf1` pre-4× maps):** **Resolved in the world pass:** 2p/4p/8p tick budgets all pass
  (8p 22.72 ms avg / 24.73 ms P95 vs 33.3 ms); 8p net compact frame build
  41.88 ms avg / 43.13 ms P95 vs 50 ms; fog visibility update 68 ms → ~2.2 ms;
  auto-attack 68 ms → ~2.7 ms; periodic 0.5 s livestock ownership spike ~45 ms
  removed; tower scan 5.3 ms → <1 ms; income 9.3 ms → 4.65 ms. Earlier
  PERF-BASELINE resolved lazy route grid (grid build 1.0–6.0 s → ~0.1 ms),
  route query ~2–3× faster, view-sync resource sort, benchmark map double-build,
  and definition regeneration on rematch (~2.8 s saved).
- **Previously failing, now passing:** the historical 4p/8p tick failures
  (59.9 / 169.2 ms) and the 8p 57.8 ms net frame build were fixed in the world
  pass above; numbers are kept in the historical tables for traceability.
- **Remaining:** map prewarm cold 4p is 3.31 s (warm 51 ms) and cold 8p
  rebuild ~4.8–5.0 s; legacy full-snapshot diagnostic 49,500 B vs 16 KiB
  (rooms use ≤1,064 B compact chunks); live-animal behaviour ~7 ms/8p tick on
  the old map baseline; income breakdown ~4.65 ms; long-run extended-probe
  spike (tick 54/55 beyond the 30-tick matrix) needs dedicated follow-up; full
  world tick/net re-baseline on the 4× maps is still pending (world/AI were out
  of scope for this map optimization pass).
- **Map prewarm/build:** solved dominant rebuild/generation costs; warm 4p
  prewarm 7.50 s → 51 ms, 8p total 27.74 s → 6.75 s, 8p generation 6.79 s →
  1.80 s; remaining cold cost is mostly backdrop, swamp ground restyle, water
  lake sampling, nav bake and PackedScene packing. Pre-existing map test
  failure `test_map_mountains::test_archetype_size_matrix_populates_valid_mountains_and_hills`
  (`island/eight` snow cap 5.37 < 6) reproduced on clean `1622639` before this
  patch; `test_map_preview_metadata` was not completed in a 260 s batch run.
- **Headless limitation:** client frame numbers exclude GPU rasterization,
  audio mixing and window presentation; they are simulation/presentation-node
  load indicators only. Memory metrics are Godot static memory only.
- **Scope/measurement:** one host, one process per run; concurrent agents in
  the main worktree were avoided by using `/tmp/opencode/perf_head` at
  `26a8a8f` + PERF patch (historical) and `/tmp/opencode/perf_world_head` at
  `39fbaf1` + PERF-WORLD patch (final). Full matrix ~60 s; `PERF_FAST=1` ~20 s
  for quick developer checks.

## Rev 80 — `world_100v100` clash scenario + optimization wave (2026-12-29)

> **Artifact change:** `docs/performance/bench_latest.json` now contains the
> **Rev 80 full run** (`2026-12-29T06:09:28` UTC) with the new `world_100v100`
> row. All older baseline sections above are retained as historical text; the
> previous `c63b690`+PERF-4X JSON was replaced as the live latest artifact.
> Companion artifacts: `docs/performance/bench_fast_rev80.json` (fast after),
> `docs/performance/bench_100v100_baseline_fast.json` (fast before).
> Full notes: `docs/performance/bench_100v100_rev80.md`.

New scenario `world_100v100` (`tools/bench_lib.gd`,
`tools/run_perf_benchmarks.gd`): 2 players on `duel`, 100 mixed soldiers each
(5×20 = 60 melee + 20 archers + 20 crossbowmen) spawned mirrored around map
centre at 0.95 m spacing with AI, auto-attack and fog enabled; 10 warmup + 90
measured ticks, budget 33.3 ms avg/P95 (fast: 3 warmup + 23 ticks).

### Fast before / after (`PERF_FAST=1`)

| Scenario | Before (`bench_100v100_baseline_fast`) avg / P50 / P95 / max ms | After (`bench_fast_rev80`) avg / P50 / P95 / max ms | Verdict |
|---|---|---|---|
| `world_2p` | 4.498 / 4.281 / 4.512 / 8.811 | **2.532 / 2.328 / 2.666 / 6.092** | pass |
| `world_4p` | 8.631 / 8.603 / 8.910 / 8.967 | **4.641 / 4.619 / 4.941 / 5.013** | pass |
| `world_8p` | 19.787 / 19.737 / 20.035 / 20.056 | **11.098 / 10.985 / 11.636 / 11.760** | pass |
| `world_100v100` (23) | 32.687 / 31.289 / 38.469 / 42.379 | **18.473 / 16.792 / 28.128 / 32.736** | **pass** (was fail) |
| `route_planner` (25) | 56.299 / 15.153 / 245.383 / 355.916 | 55.420 / 15.170 / 240.777 / 351.844 | pass |
| `match_scene_2p` (75) | 4.080 / 2.679 / 5.232 / 64.139 | **2.820 / 1.753 / 4.097 / 32.523** | pass |

### Full Rev 80 (`bench_latest.json`, 100 route queries, 90 measured 100v100 ticks)

| Scenario | Samples | Avg ms | P50 ms | P95 ms | Max ms | Budget ms | Verdict |
|---|---:|---:|---:|---:|---:|---:|---|
| `world_2p` | 90 | 3.654 | 2.828 | 4.190 | 50.927 | 33.3 | pass |
| `world_4p` | 45 | 5.093 | 4.963 | 5.914 | 9.698 | 33.3 | pass |
| `world_8p` | 30 | 11.396 | 10.998 | 12.915 | 19.988 | 33.3 | pass |
| `world_100v100` | 90 | **17.188** | 14.843 | **25.534** | 60.950 | 33.3 | **pass** |
| `route_planner` | 100 | 33.581 | 12.374 | 171.214 | 459.184 | 250 P95 | pass |
| `map_prewarm_4p` | 2 | 1126.345 | — | — | — | report-only | unknown |
| `match_scene_2p` | 300 | 2.227 | 1.578 | 3.947 | 32.434 | 16.667 | pass |

- `map_prewarm_4p`: cold **2,250.11 ms** / warm **2.58 ms** (prepared cache hit).
- `world_8p` net frame build avg/P95 **36.846 / 38.832 ms** (pass, ≤50 ms); max
  compact frame 1,029 B (pass, ≤1,064 B); legacy full snapshot 49,560 B still
  fails the 16,384 B diagnostic.
- **Key changes:** 1.5 m land spacing cells + packed id buffer + reduced ground
  snapping; combined OBB blocker check with cached map definition; cached
  formation/auto-attack caches; visibility source-dict reuse + 5 Hz fog cadence;
  animal/resource callable and proximity-scan cuts; AI capability hoist,
  persistent valid-placement/terrain caches and `can_place_building`
  `skip_capability_check` internal path.
- **100v100 profile:** 31.128 avg / 29.209 P50 / 36.414 P95 before →
  ~17.0–17.6 avg / ~25 P95 after; remaining unit loop ~6.3–7 ms, resource nodes
  ~2.6–3.1 ms, spacing ~2.4 ms, auto-attack ~2.1 ms, visibility ~1.7 ms avg.
- **Validation:** `tools/run_fast_checks.sh` PASS 4/4 (19 s: import, validator,
  unit_fast, hygiene); headless fast checks PASS 4/4; X11 smoke `DISPLAY=:99`
  passed (menu + skirmish); all budgeted rows in fast and full artifacts pass.
- **Residual limits:** full `world_100v100` max tick 60.950 ms (single outlier;
  avg/P95 pass); ~43 ms spike at first AI decision (tick 49, first building
  placement/plan + `request_build`); `route_planner` fast 25-sample P95
  240.777 ms is close to the 250 ms tail (full 100-sample 171.214 ms); headless
  numbers exclude GPU rasterization/audio.

## Rev 81 — X11 rendered 100v100 render optimization wave (2026-12-29)

> **Scope:** rendered (X11) 100v100 benchmark on the real `skirmish_match` scene,
> 1280×720 at `DISPLAY=:99` with llvmpipe software OpenGL 4.6 Compatibility
> (not a hardware GPU). Full report: `docs/performance/bench_100v100_x11.md`.
> Headless simulation baseline above is unchanged; simulation fingerprint
> **1684493161** is identical before and after.

Benchmark tool: new `tools/bench_100v100_x11.gd` (537 lines; `BENCH_LABEL`,
`BENCH_FRAMES/WARMUP/CPU_PROBES`) — deterministic rendered benchmark with
120 measured frames / 45 warmup, actual `match_options`/`ai_enabled`/spawn
counts, fixed clash camera, AI enabled, world physics driven at 1/30 s per
rendered frame.

### Before → after (`baseline_clean` → `after`, X11 llvmpipe)

| Metric | Before | After | Change |
|---|---:|---:|---:|
| Avg frame | 258.239 ms | **179.964 ms** | **-30.3%** |
| P50 / P95 frame | 252.447 / 310.037 ms | **175.794 / 216.600 ms** | -30.4% / -30.1% |
| FPS avg | 3.912 | **5.613** | **+43.5%** |
| FPS P50 / P95 | 3.961 / 4.402 | **5.688 / 6.320** | +43.6% / +43.6% |
| Render CPU | 169.146 ms | **104.730 ms** | **-38.1%** |
| Draw calls avg (max) | 20,690 (24,088) | **10,637 (12,602)** | **-48.6%** |
| Primitives | ~487k | ~487k | preserved |
| Visible meshes | 9,374 | **4,786** | -48.9% |
| Unique meshes (end) | 20,062 | **1,927** | **-90.4%** |
| Static memory | 419.2 MB | **339.0 MB** | -19% |
| Simulation fingerprint | 1684493161 | 1684493161 | unchanged |

**Optimizations landed (presentation-only, no gameplay/authority change):**
new `unit_model_batcher.gd` (115 lines) batches static unit geometry per
animation-pivot domain preserving limbs/tools/triangles/materials/team tint/
`UnitVariation`, meshes cached by model key; `PlaceholderPalette` shared
primitive mesh cache (unique mesh resources 20,062→1,927); `ProceduralAnimator`
idle facing early-out + reused limb offset dict; `SkirmishAnimationController`
cached is_worker/single task read/skip worker sync; `WorldHealthBarLayer`
hostility/method caches + priority in observation + skip fade projections at
cap. Screenshots: `/tmp/opencode/bench_100v100_x11_baseline_clean.png`,
`/tmp/opencode/bench_100v100_x11_after.png`.

### Final verification (`final_rev81`)

- X11 final benchmark exit 0: FPS avg **5.623** (P50 5.730 / P95 6.309), frame
  avg **179.634 ms**, draw calls avg **10,635.9** / max **12,587**, primitives
  **487,499**, unique meshes **1871/1927**, simulation hash **1684493161**,
  screenshot `/tmp/opencode/bench_100v100_x11_final_rev81.png` — matches the
  after run within noise (no regression).
- `bash tools/run_fast_checks.sh` PASS 4/4 (19 s); `tests/run_tests.gd` 11
  suites / 60 tests / 60 passed / 5,312 assertions PASS; X11 menu + skirmish
  smoke PASS (only XIM/V-Sync warnings); `git diff --check` clean.
- **Residual limits:** llvmpipe dominates (~105 ms render CPU, ~5.6 FPS
  software — no hardware GPU claim; hardware GPU/Web/Android profiling
  pending); remaining ~10.6k draws are mostly per-unit merged material meshes
  plus shadow pass and need MultiMesh/vertex-color/material-bucket batching,
  shadow-distance/cascade or caster LOD, HUD/minimap draw reduction and static
  batching for resource-node/map props; CPU residuals include world.advance
  ~24 ms/frame, animation ~6.5 ms, health bars ~4.9 ms, VFX ~2.3 ms, culling
  ~2.9 ms, contact shadows ~2.4 ms; presentation throttles fire nearly every
  frame at 5 FPS, inflating per-frame cost vs a 60 FPS run; benchmark uses
  fixed TestValley clash camera, HUD + tutorial visible, fixed 1/30 s frame
  stepping and includes shared-host contention.
