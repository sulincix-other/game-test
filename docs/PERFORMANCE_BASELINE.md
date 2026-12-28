# Bannerfall performance baseline (P2-06 / scorecard #25)

Measured headless simulation, networking, pathfinding, map-prewarm and
presentation baseline for the reference host below.

> **Snapshot basis:** baseline/probe numbers below were measured on a clean
> worktree at commit `26a8a8f` (`/tmp/opencode/perf_head`) with only the
> PERF-BASELINE patch applied (route planner, `SkirmishViewSync` resource-op
> ordering, `NetworkMatchMapCache` definition cache, benchmark harness).
> `docs/performance/bench_latest.json` is the machine-readable artifact from
> the final full run (`2026-12-28T05:37:09` UTC).
> **MAP-ISLAND-EXPAND follow-up:** `scripts/domain/maps/**` is being changed by
> the map agent (2× linear sizes / 4× area, islands). Map generation and
> prewarm numbers here are for `26a8a8f` only and **must be re-measured once**
> that work lands (same command, compare `map_generation_ms`,
> `map_rebuild_ms`, `map_prewarm_4p`).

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
| Measured at (UTC) | 2026-12-28T05:37:09 (after run); 2026-12-28T05:18 baseline re-run |
| Tick scale | 1.0 (full matrix, no scaling) |
| Host note | Other agents were active in the main worktree; all published numbers were captured in the separate clean worktree `/tmp/opencode/perf_head` to avoid mid-run edits. Expect ±10–15% variance under shared load. |

## Commands

```bash
# Full matrix (~60 s on the reference host; all scenarios below)
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /tmp/opencode/perf_head \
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
`PERF_SKIP_SCENE=1` (skips `match_scene_2p`), `PERF_JSON=<path>` for the gate.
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
| Map prewarm | report-only | `map_prewarm_4p` cold vs cached-definition warm | Needs TestValleyMap/map work |

Verdicts: `pass` only when both avg and P95 are within budget; `fail` when
either exceeds; `unknown` for unavailable/zero-sample/report-only rows.

## Server tick: before vs after (tick_scale = 1.0)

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
checks are needed. Remaining ~50 ms is in `skirmish_interest.gd` (owned by the
active HERO-RPG agent): `build_state` ~33 ms and `collect_resource_records`
~17 ms. Proposed patch for that file after HERO-RPG settles:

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

## Map generation, rebuild and lobby prewarm (commit `26a8a8f`, MAP follow-up pending)

New runner breakdown (`map_generation_ms`, `map_rebuild_ms`,
`world_configure_ms`; runner now assigns the generated definition before
`add_child`, matching `NetworkMatchMapCache`, so the authored template is not
built and thrown away first):

| Scenario | `map_generation_ms` | `map_rebuild_ms` | `world_configure_ms` | `setup_ms` (new runner) | old-runner setup |
|---|---|---|---|---|---|
| `world_2p` | 632.1 | 1902.0 | 320.1 | 2854.6 | 4374.9 |
| `world_4p` | 2779.8 | 3169.2 | 595.7 | 6545.0 | 8333.2 |
| `world_8p` | 1221.1 | 7371.0 | 1477.7 | 10070.6 | 11804.3 |
| `map_prewarm_4p` cold | included (generation + rebuild) = **5985.0 ms** | | | | |
| `map_prewarm_4p` warm (cached definition) | **3190.6 ms** (rebuild only) | | | | |

- `NetworkMatchMapCache.prepare_for_room` now caches up to 4 deterministic
  generated `MapDefinition`s by room signature (and the authored base template)
  so rematch/lobby re-entry with the same settings skips generation
  (**~2.8 s saved** for four-seat cold vs warm). The `TestValleyMap` node is
  still rebuilt fresh.
- Remaining prewarm hitch is outside PERF-BASELINE ownership:
  `NetworkMatchMapCache` cannot make `TestValleyMap.rebuild_for_definition`
  non-blocking. `probe2.gd` rebuild sections at 8p: `_build_terrain` 3113 ms,
  `_build_forests` 1644 ms, `ValleyMountains.build` 1543 ms, `_apply_biome_ground`
  412 ms, `ValleyBackdrop.build` 425 ms, `_bake_navigation` 77 ms. 4p
  `generate_for_match` took 6 attempts × `MultiplayerMapValidator.validate`
  (~280–426 ms each) = 2.78 s.
- **MAP-ISLAND-EXPAND owns `scripts/domain/maps/**` and map tests**: do not
  treat these numbers as current after that work lands; re-run the benchmark
  once and refresh this table. Candidate map-side follow-ups for that owner:
  cache/short-circuit repeated validation work inside `try_generate` retries,
  reduce generation attempt count with deterministic early checks, and defer
  non-collider presentation rebuild work (forest/mountain dressing) where
  safe.

## Memory monitors (after run, same process)

| Point | Static memory | Peak static | Nodes | Objects |
|---|---|---|---|---|
| Process baseline (before scenarios) | 104.21 MB | 218.85 MB | 1 | 1,737 |
| After `world_2p` | 239.06 MB (+134.85) | 239.51 MB | 18,105 | 35,924 |
| After `world_4p` | 332.63 MB (+208.17) | 332.82 MB | 32,126 | 62,469 |
| After `world_8p` | 537.59 MB (+403.17) | 538.53 MB | 61,971 | 118,753 |
| After `match_scene_2p` | 296.86 MB (+140.44) | 540.03 MB | 11,711 | 29,278 |

Static memory excludes GPU/VRAM and external allocations. Keep an eye on the
8p ~538 MB peak as map sizes grow via MAP-ISLAND-EXPAND.

## CI-friendly regression gate

Command above (`tools/check_perf_regression.gd`). Gates are deliberately
low-noise; known open world-bound misses are printed as warns, not hidden:

| Gate | Rule | Latest artifact |
|---|---|---|
| `route_planner_p95` | status ok and P95 <= 250 ms | PASS (p95 149.48) |
| `compact_frame_bytes` | 8p max compact wire frame <= 1,064 B | PASS (1,018 B) |
| `world_2p_tick_p50_p95` | 2p P50 <= 33.3 ms and P95 <= 49.9 ms (1.5× graceful CI allowance) | PASS (p50 22.78, p95 23.90) |
| Warnings (report-only) | 4p/8p tick over budget, legacy full snapshot >16 KiB diagnostic, map prewarm cold/warm | emitted |

Gate logic is pure in `BenchLib.evaluate_regression` and unit-tested in
`tests/unit/test_perf_bench.gd` (pass/fail/warnings synthetic reports).

## Findings, remaining hot spots and limitations

- **Resolved:** 2p world tick spike (lazy route grid) and 2p tick verdict;
  route grid build 1.0–6.0 s; route query cost ~2–3×; view-sync resource sort
  ~13 ms at 8p; legacy prebuilt map double-build in the benchmark; definition
  regeneration on rematch/lobby re-entry (~2.8 s).
- **Still failing (world-owned, measured honestly):** 4p tick 59.9 ms and 8p
  tick 169.2 ms vs 33.3 ms; 8p compact net frame build ~57.8 ms vs 50 ms
  (interest state extraction + resource collection in `skirmish_interest.gd`).
  Fog ~41% and auto-attack ~41% of 8p tick; AI ~0%. Patch directions and
  snippets are above; `skirmish_world.gd`/`skirmish_interest.gd` were not edited
  by PERF-BASELINE because other agents own them actively.
- **Map prewarm/build:** 3–7 s `TestValleyMap` rebuild and multi-attempt map
  validation remain; owned by map workstream / MAP-ISLAND-EXPAND follow-up.
- **Headless limitation:** client frame numbers exclude GPU rasterization,
  audio mixing and window presentation; they are simulation/presentation-node
  load indicators only. Memory metrics are Godot static memory only.
- **Scope/measurement:** one host, one process per run; concurrent agents in
  the main worktree were avoided by using `/tmp/opencode/perf_head` at
  `26a8a8f` + PERF patch. Full matrix ~60 s; `PERF_FAST=1` ~20 s for quick
  developer checks.
