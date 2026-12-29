# Rev 80 — `world_100v100` clash benchmark and optimization wave

New worst-case scenario plus before/after benchmark artifacts for the Rev 80
optimization wave. Docs/artifacts only; this note records already-landed
runtime changes and measured outputs.

## Methodology

- **Scenario (`world_100v100`)** added to `tools/bench_lib.gd` and
  `tools/run_perf_benchmarks.gd`: 2 players on the `duel` map, 100 mixed
  soldiers each — 5 rows × 20 columns = **60 melee** (swordsman / spearman /
  cavalry mix) + **20 archers** + **20 crossbowmen**. The two armies spawn
  mirrored around the map centre at 0.95 m spacing, facing each other inside
  mutual vision, with AI, auto-attack and fog of war enabled. Combat engages on
  the first auto-attack tick without a setup order step.
- **Full mode:** 10 warmup + 90 measured ticks of `SkirmishWorld.advance(1/30)`;
  budget **33.3 ms** avg and P95.
- **Fast mode (`PERF_FAST=1`, tick_scale 0.25):** 3 warmup + 23 measured ticks
  (25 route queries, 75 scene frames, no map-prewarm row).
- **Host:** AMD Ryzen 9 5900X (24 logical CPUs), Linux `headless`, Godot
  4.8-stable (`6b1d9928daae3867beddb1110a99468b4b09cf34`).

Artifacts:

| Artifact | Run | Timestamp (UTC) |
|---|---|---|
| `docs/performance/bench_100v100_baseline_fast.json` | fast, before optimization | `2026-12-29T05:42:02` |
| `docs/performance/bench_fast_rev80.json` | fast, after optimization | `2026-12-29T06:08:51` |
| `docs/performance/bench_latest.json` | full, after optimization | `2026-12-29T06:09:28` |

## Fast before / after (`PERF_FAST=1`, tick_scale 0.25)

| Scenario | Before avg / P50 / P95 / max ms | After avg / P50 / P95 / max ms | Verdict after | Budget |
|---|---|---|---|---:|
| `world_2p` | 4.498 / 4.281 / 4.512 / 8.811 | **2.532 / 2.328 / 2.666 / 6.092** | pass | 33.3 |
| `world_4p` | 8.631 / 8.603 / 8.910 / 8.967 | **4.641 / 4.619 / 4.941 / 5.013** | pass | 33.3 |
| `world_8p` | 19.787 / 19.737 / 20.035 / 20.056 | **11.098 / 10.985 / 11.636 / 11.760** | pass | 33.3 |
| `world_100v100` (23 samples) | 32.687 / 31.289 / 38.469 / 42.379 | **18.473 / 16.792 / 28.128 / 32.736** | **pass** (was fail) | 33.3 |
| `route_planner` (25 samples) | 56.299 / 15.153 / 245.383 / 355.916 | 55.420 / 15.170 / 240.777 / 351.844 | pass | 250 P95 |
| `match_scene_2p` (75 frames) | 4.080 / 2.679 / 5.232 / 64.139 | **2.820 / 1.753 / 4.097 / 32.523** | pass | 16.667 |

- `world_100v100` fast avg **−43.5%** (32.687 → 18.473 ms), P95 **−26.9%**
  (38.469 → 28.128 ms), now within the 33.3 ms budget on avg and P95.
- 8p compact net frame build: 38.075 / 40.960 avg / P95 before → **37.567 /
  39.666 ms** after (max 39.694; budget 50 ms, pass); max compact frame 1,029 B
  (budget 1,064 B, pass).

## Full Rev 80 (`docs/performance/bench_latest.json`)

| Scenario | Samples | Avg ms | P50 ms | P95 ms | Max ms | Budget ms | Verdict |
|---|---:|---:|---:|---:|---:|---:|---|
| `world_2p` | 90 | 3.654 | 2.828 | 4.190 | 50.927 | 33.3 | pass |
| `world_4p` | 45 | 5.093 | 4.963 | 5.914 | 9.698 | 33.3 | pass |
| `world_8p` | 30 | 11.396 | 10.998 | 12.915 | 19.988 | 33.3 | pass |
| `world_100v100` | 90 | **17.188** | 14.843 | **25.534** | 60.950 | 33.3 | **pass** |
| `route_planner` | 100 | 33.581 | 12.374 | 171.214 | 459.184 | 250 P95 | pass |
| `map_prewarm_4p` | 2 | 1126.345 | — | — | — | report-only | unknown |
| `match_scene_2p` | 300 | 2.227 | 1.578 | 3.947 | 32.434 | 16.667 | pass |

- `map_prewarm_4p`: cold **2,250.11 ms** / warm **2.58 ms**
  (`cold_prepared`/`warm_prepared` true; warm is a prepared-scene cache hit).
- `world_8p` net sync: frame build avg **36.846 ms** / P95 **38.832 ms** (max
  38.925; keyframe 35.045, delta 38.647) vs 50 ms budget — pass; max compact
  frame 1,029 B (max envelope 1,112 B); legacy full-snapshot diagnostic 49,560 B
  vs 16,384 B remains an honest fail (rooms stream compact frames).
- `world_2p` full max 50.927 ms and `world_100v100` full max 60.950 ms are
  single-tick outliers; budgets are evaluated on avg/P95, both pass.

## Phase profile (`world_100v100`, 90-tick temporary instrumentation)

| Metric | Before optimization | After optimization |
|---|---|---|
| Avg / P50 / P95 / max ms | 31.128 / 29.209 / 36.414 / 107.4 | ~17.0–17.6 avg / ~25 P95 |
| `_tick_units` total | ~19.36 | — |
| — unit loop | 10.39 | ~6.3–7 |
| — spacing | 5.18 | ~2.4 (`blocked_check` ~1.35) |
| — auto-attack | 2.24 | ~2.1 |
| — bounds | 0.97 | — |
| visibility | 4.90 | ~1.7 avg (5 Hz cadence) |
| resource nodes | 4.09 | ~2.6–3.1 |
| AI | 1.24 | spikes to ~43 ms at first AI decision (tick 49) |

Remaining profile costs are documented in the "Residual limits" section; the
first-AI-decision spike comes from the first building placement/plan +
`request_build` and is a known residual, not part of the steady-state average.

## Changes in this wave

- **Spacing / movement:** land spacing cell size 3.0 → **1.5 m** (naval stays
  3.0 m) + packed id buffer; snap-to-ground only after movement or ≥0.3 m
  spacing-push drift (unit ground anchor).
- **Blockers:** combined OBB blocker check + cached map definition in
  `is_position_blocked_for_unit`.
- **Attack/auto-attack:** attack task formation lookup cached once per
  unit/tick; removed duplicate bounds clamp and auto-attack record class; idle
  auto-attack list early-out + reusable visibility caches.
- **Visibility:** source dict cache/reuse + **5 Hz (6-tick) fog cadence** +
  dirty-on-spawn/remove.
- **Resource nodes / animals:** cached callables; deer duplicate proximity scan
  skipped after herd pass; calm-boar nearby typed-unit filter; cached resource
  map context.
- **AI / placement:** capabilities check hoisted out of placement ring scan;
  persistent valid-placement cache; terrain validation result/sample/offset
  caches + resource broadphase; speculative registry family/unlock caches;
  completed-prerequisite direct scan; `can_place_building` optional
  `skip_capability_check` internal path.

## Validation

- `tools/run_fast_checks.sh`: **PASS 4/4** in 19 s (import, content validator,
  unit_fast, hygiene).
- Headless fast checks: **PASS 4/4**.
- X11 smoke under `DISPLAY=:99`: passed (menu + skirmish screenshots
  `/tmp/opencode/x11_smoke_menu.png`, `/tmp/opencode/x11_smoke_match.png`).
- Benchmark artifacts above: fast and full runs both **pass** all budgeted
  tick/scene/route/net-frame rows; `world_100v100` moves fail → pass in both.
- Legacy full-snapshot diagnostic remains fail (49,560 B vs 16,384 B); compact
  frame bytes 1,029 B ≤ 1,064 B.

## Residual limits

- `world_100v100` full max tick 60.950 ms (fast max 32.736 ms) — single-tick
  outlier; avg/P95 pass with P95 headroom (~25.5 ms vs 33.3 ms full).
- First-AI-decision spike (~43 ms at tick 49, first building placement/plan +
  `request_build`) remains; steady-state average excludes it.
- Remaining steady-state 100v100 hotspots: unit loop ~6.3–7 ms, resource nodes
  ~2.6–3.1 ms, spacing ~2.4 ms, auto-attack ~2.1 ms, visibility ~1.7 ms avg.
- `route_planner` fast 25-sample P95 240.777 ms passes but sits close to the
  250 ms tail; full 100-sample P95 is 171.214 ms (max single query 459.184 ms).
- Headless measurements exclude GPU rasterization and audio; X11 smoke verifies
  screens render, not frame-rate profiling.
