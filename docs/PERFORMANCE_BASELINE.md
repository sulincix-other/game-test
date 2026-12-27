# Bannerfall performance baseline (P2-06)

Measured headless simulation/presentation baseline for the reference host below.
Numbers are **measured on one machine** and are a starting point for profiling,
not proof that the 30 Hz server budget is met at every player count.

- Artifact: `docs/performance/bench_latest.json` (machine-readable, same run as the tables below)
- Runner: `tools/run_perf_benchmarks.gd` (SceneTree script)
- Pure helpers/config: `tools/bench_lib.gd`
- Unit tests for percentile/budget/markdown/config math: `tests/unit/test_perf_bench.gd`

## Reference host

| Field | Value |
|---|---|
| CPU | AMD Ryzen 9 5900X 12-Core Processor (24 logical CPUs) |
| OS / display driver | Linux / `headless` |
| Engine | Godot 4.8-stable (official), hash `6b1d9928daae3867beddb1110a99468b4b09cf34` |
| Measured at (UTC) | 2026-12-27T19:38:29 |
| Tick scale | 1.0 (full matrix, no scaling) |

## Command

```bash
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tools/run_perf_benchmarks.gd
```

Write permissions are needed for the JSON target; override the defaults with:

- `PERF_OUT_JSON=<path>` — JSON artifact path (default `res://docs/performance/bench_latest.json`)
- `PERF_TICK_SCALE=<float>` — scales tick/frame counts (clamped 0.05..4.0) for quick smoke runs
- `PERF_SKIP_SCENE=1` — skip the `skirmish_match` scene scenario

The runner prints one `PERF_RESULT <id> status=<ok|unavailable> verdict=<pass|fail|unknown>`
line per scenario, a markdown summary table, and `PERF_DONE json=<path> written=<bool>`.
It exits 0 when the JSON was written (failing a soft performance budget does **not**
fail the process).

## Budgets and verdict rules

| Budget | Threshold | Applies to | Source |
|---|---|---|---|
| Server simulation tick (avg and P95) | 33.3 ms | `world_*` scenarios, one `SkirmishWorld.advance(1/30)` call | 30 Hz server tick target (`AGENTS.md` §7.4) |
| Client frame (avg and P95) | 16.667 ms | `match_scene_2p`, `advance(1/30) + SkirmishMatch._process(1/30)`, headless | 60 FPS client target (informational: no GPU raster in headless) |
| Snapshot wire size | 16,384 bytes | `world_8p` snapshot (`var_to_bytes(snapshot)` RPC variant estimate) | JSON diagnostic encoding reported separately |

Verdicts are `pass` only when both avg and P95 are within budget, `fail` when
either exceeds it, and `unknown` when there are zero samples, a scenario is
unavailable, or a threshold/value is invalid. Empty/failed scenarios never
report `pass`.

## Measured baseline (tick_scale = 1.0)

| Scenario | Status | Samples | Avg ms | P50 ms | P95 ms | Max ms | Budget ms | Verdict |
|---|---|---|---|---|---|---|---|---|
| world_2p | ok | 90 | 20.971 | 20.550 | 22.224 | 39.632 | 33.300 | pass |
| world_4p | ok | 45 | 54.975 | 54.365 | 57.472 | 64.221 | 33.300 | fail |
| world_8p | ok | 30 | 152.665 | 151.153 | 168.457 | 179.906 | 33.300 | fail |
| match_scene_2p | ok | 300 | 2.376 | 1.348 | 4.613 | 20.031 | 16.667 | pass |

### Scenario details

| Scenario | Setup / boot | World entities | Match options | Notes |
|---|---|---|---|---|
| `world_2p` | 1,943.6 ms setup | 54 units, 12 buildings, 55 resource nodes (121 total) | fog on, auto-attack on, AI on | 2 players, `duel` map (72×66), 24 extra units + 5 extra buildings per player, 10 warmup ticks |
| `world_4p` | 2,139.1 ms setup | 76 units, 20 buildings, 104 resource nodes (200 total) | fog on, auto-attack on, AI on | 4 players, `four` map (90×82), 16 extra units + 4 extra buildings per player, 5 warmup ticks |
| `world_8p` | 3,817.8 ms setup | 120 units, 40 buildings, 270 resource nodes (430 total) | fog on, auto-attack on, AI on | 8 players, `eight` map (136×124), 12 extra units + 4 extra buildings per player, 5 warmup ticks |
| `match_scene_2p` | 3,919.5 ms boot (instantiate + 2 frames) | 9 units, 3 buildings, 55 resource nodes; 5,942 tree nodes | AI on | `skirmish_match.tscn` booted with 2 players, 300 simulated frames at 1/30 s + 10 warmup frames |

Each world scenario resets `EventBus`, instantiates `TestValleyMap`, applies
`MapGenerator.generate_for_match(seed=4242, roster.size_id, players)`,
configures `SkirmishWorld` with a `MatchRoster.create_default(...)` roster, starts
the match with AI enabled and then spawns the extra load through the world's
existing `_spawn_unit` / `_spawn_building` helpers. The world node's own
`_physics_process` is disabled so ticks are sampled synchronously via
`Time.get_ticks_usec()` around `SkirmishWorld.advance(1/30)`.

### Snapshot encoding (`world_8p`)

| Metric | Measured | Budget | Verdict |
|---|---|---|---|
| `SkirmishSnapshot.build` (20 runs) | avg 1.310 ms, P95 1.458 ms, max 1.639 ms | none | — |
| Input / encoded entities | 160 / 160 (cap `MAX_ENTITIES = 512`) | — | — |
| `var_to_bytes(snapshot)` wire estimate | 49,472 bytes | 16,384 bytes | fail |
| `JSON.stringify(snapshot)` diagnostic | 26,560 bytes | 16,384 bytes | fail |

`SkirmishSnapshot.build` is cheap (about a millisecond for 160 entities and 8
players), but the full 8-player snapshot is roughly 3× the current 16 KiB wire
budget. Transport framing (ENet) is excluded. Candidate future reductions:
replicate with interest management / delta snapshots or raise the documented
budget after profiling real room traffic; this baseline records the gap rather
than hiding it.

### Memory monitors

| Point | Static memory | Peak static | Nodes | Objects |
|---|---|---|---|---|
| Process baseline (before scenarios) | 89.62 MB | 174.08 MB | 1 | 1,699 |
| After `world_2p` | 176.27 MB (+86.65) | 176.29 MB | 11,037 | 22,782 |
| After `world_4p` | 225.18 MB (+120.85) | 225.41 MB | 18,014 | 36,185 |
| After `world_8p` | 357.99 MB (+248.08) | 358.54 MB | 36,799 | 71,982 |
| After `match_scene_2p` | 204.93 MB (+80.68) | 359.45 MB | 5,952 | 16,603 |

Memory is read from `OS.get_static_memory_usage()`, `OS.get_static_memory_peak_usage()`
and `Performance.MEMORY_STATIC` / `OBJECT_NODE_COUNT` / `OBJECT_COUNT`; deltas are
against the baseline taken at runner start in the same process. Static memory
does not include GPU/VRAM or external (non-Godot) allocations.

## Findings and bottleneck notes

- **2 players is within the 30 Hz tick budget but not by a wide margin**
  (20.97 ms avg / 22.22 ms P95 against 33.3 ms) with fog-of-war and
  auto-attack enabled at 121 world entities. Max tick (39.6 ms) already exceeds
  one tick budget on a spike.
- **4 players and 8 players exceed the server tick budget** (55.0 ms and
  152.7 ms avg) at 200 and 430 world entities respectively. These are reported
  as `fail`, not waived.
- **Diagnostic attribution (ad-hoc probe, not part of the committed matrix):**
  on the same host and 8-player `eight` map with 96 spawned units (12/player),
  `advance(1/30)` averaged ~155 ms with fog + auto-attack + AI, ~147 ms with AI
  disabled, ~75 ms with fog disabled (AI on, auto-attack on), and ~5.8 ms with
  fog, auto-attack and AI all disabled. This points at fog-of-war visibility
  processing as the dominant per-tick cost at 8 players, followed by
  auto-attack/target scanning; AI is a minor share in this measurement.
  Profiling/optimization of those systems is tracked as follow-up work, not
  done by this benchmark task.
- **Client scene frame cost is small headless** (2.38 ms avg / 4.61 ms P95 for
  `advance + SkirmishMatch._process`), but headless rendering does no GPU
  rasterization or window presentation, so this is **not** a real frame-time
  measurement. Use the scene boot timing (3.92 s incl. map rebuild and HUD
  construction) and node counts as load-time indicators only.
- **No network latency/packet-loss simulation** is included yet. Snapshot size
  and encode cost are measured standalone; real room traffic, jitter and loss
  need the dedicated-server harness (remaining work under P2-06).

## Known limitations

- One host only (single CPU model); no variance study across machines or
  background load. Re-run the command on target hardware before treating any
  number as a release budget.
- Tick scale other than 1.0 is for smoke runs only; do not compare scaled runs
  to this baseline.
- `world_*` scenarios measure the world simulation path directly with the map
  and scene nodes in the same process; separate-process server export timing
  (headless dedicated export) is not measured here.
- Benchmark results are printed and written to JSON but not enforced as a CI
  gate; pass/fail verdicts are advisory and intentionally do not fail the exit
  code.
