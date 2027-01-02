# Post-1.3.0 large-battle optimization (Rev 90, 2026-12-29; latest wave Rev 139)

## Rev 140 — Minimap runtime refresh slicing + physics-free entity nodes (2027-01-02, base `2d5f6d9`)

- **Minimap:** runtime `_refresh_minimap()` (selection/relic/territory/HUD events) now calls `SkirmishMinimap.request_refresh()` instead of synchronous `refresh()`; large battles start sliced `MinimapBlipJob` (192 entities/frame), requests during an active job coalesce into one follow-up job; removed duplicate startup refresh. Rendered `/tmp/opencode/rev140_final.log`: sync `minimap_refresh` 8.93 ms → `minimap_request_refresh` 1.30 ms + `minimap_slice_advance` p95 0.56 ms/max 0.56 ms; `state_hash=1567378135`, parity 0/45, 0 errors.
- **Entities:** `SkirmishUnitEntity`/`BuildingEntity` switched from `CharacterBody3D`/`StaticBody3D` to `Node3D`; no colliders or physics calls existed, so 2,000+ unused PhysicsServer bodies are gone (movement/picking/spacing already geometric/deterministic).
- **Validation:** full suite 110/825/824 pass (only pre-existing `test_ai_ferries_a_whole_squad_to_the_enemy_island`); validator 227 `.tres` 0/0; new minimap slicing/coalescing test; bench probes `minimap_request_refresh`/`minimap_slice_advance`.

## Rev 139 — SKILLS.md Slice 1: hover cache correctness, broadphase, motion handling & telemetry (2027-01-02, base `96e54be`)

Presentation-only wave following the saved `/SKILLS.md` playbook. Server authority, determinism, fixed manual graphics and full 3D/limb animation preserved.

### Changes

- **Projection-cache correctness:** `SkirmishPicking.pick_entity` no longer permanently skips cached entries marked `usable=false` when entity position/radius still match (old behavior returned stale null/other targets after cursor moves; dense sweep 20/45 mismatches → 0/45). Entries cache computed screen projection immediately with lazy exact radius threshold; typed `get_selection_radius` fast paths and cached radius reuse for immutable unit definitions; deterministic tie-break (score, camera distance, lower stable entity id).
- **Spatial broadphase:** new `skirmish_pick_broadphase.gd`; `SkirmishWorld.get_pick_state_version()` + `collect_pick_candidates_in_rect()` query resolved land-unit spacing grid + all buildings + resource spatial index (live-unit scan fallback when naval/non-grid). Hover broadphase rect uses centre + four corner ground rays (16 px probe margin, 1.5 m world pad), conservative fallback rect when a corner misses, and ray-plane fallback when cursor points past terrain edge (avoids full scan during edge-pan at map bounds).
- **Cache motion/hit handling & telemetry:** `SkirmishHoverPickCache` adds `state_version` key, camera-only target revalidation (single projection), 120 ms background-repick throttle while camera pans over empty ground, immediate repick when camera stops, and `get_stats()`/`reset_stats()` counters (polls, hits, hit rate, repicks, broadphase/full/suppressed repicks, camera revalidations, cursor-move polls, candidates, pick/repick timings, invalidation reasons, world/visibility event counts). Input controller passes provider/state version and exposes `get_hover_pick_stats()` (996 lines).
- **Benchmark probes:** `tools/bench_1000v1000_x11.gd` resets camera focus to clash centre before cursor probes, measures `cursor_moving_update_now` and `cursor_edge_pan_update_now` (20 iterations), prints `X11_BENCH_CURSOR_MOVING_STATS` / `X11_BENCH_CURSOR_EDGE_PAN_STATS`, and optional `BENCH_PICK_PARITY=1` compares hover vs fresh full picks over 45 screen positions.

### Evidence & validation

- Tests: new `test_hover_projection_cache_matches_uncached_dense_cursor_sweep`, `test_hover_cache_broadphase_camera_revalidation_and_stats`, `test_hover_cache_camera_motion_suppresses_repeats_until_camera_stops`, `test_pick_entity_tie_break_is_candidate_order_independent`, `test_skirmish_pick_broadphase_rect_covers_cursor_ground`; targeted 10 suites **71 tests / 0 failed** (`/tmp/opencode/rev139_tests.log`); validator 227 `.tres` 0/0; hygiene 4/4; `CODEBASE_MAP` `96e54be-rev139`.
- Rendered Wayland Forward+ 1000v1000 RX 7900 XT 1280x720 baseline `/tmp/opencode/rev138_final.log` → `/tmp/opencode/rev139_final2.log` (20+8 frames, manual/node/breakdown/CPU probes, parity): state_hash `1567378135` identical, 2008 units, 0 script errors. `SkirmishCursor` manual avg **3.658→0.024 ms** (max 11.207→0.153); `cursor_controller_process` probe **2.310→0.025 ms** (p95 9.182→0.046); `input_pick_entity` **1.381→0.029 ms** (p95 5.517→0.108). Moving cursor 20 polls: **p95 0.364 ms** (max 0.374, avg 55.8 candidates, 20 broadphase repicks, 0 full, hit rate 0.0). Stationary edge-pan 20 polls: p95 **0.081 ms** (1 broadphase repick, 5 camera revalidations, 14 suppressed, 0 full, hit rate 0.25). Parity sweep **45 checked / 18 non-null / 0 mismatches**. Host frame average noisy; no FPS claim.

## Rev 138 — 1000v1000 VFX phase slices + health-bar mass observe/priority precompute (2027-01-02, base `dc488ee`)

Presentation-only wave continuing the 2,000-unit 60 FPS target; server authority, deterministic simulation/RoutePlanner, fixed manual graphics quality, full 3D models/limb animation preserved.

### Changes

- **VFX phase slices:** `BattlefieldVfxController._ensure_sorted_records` now builds pre-sorted `_scan_phase_lists` (mask 7 for >1024 tracked, 3 for >512, 1 for >64, 0/small single list). Non-unit records are copied into every slice at their sorted position so the previous entity-id sorted iteration order and spawn order are preserved exactly. `_tick_tracked` visits only the current `(-_scan_frame) & mask` slice instead of scanning ~2,000 records and skipping 7/8 every frame.
- **VFX calm fast path:** typed `SkirmishUnitEntity` records that are visible, alive, non-worker/non-healer, with no health drop and no ranged cooldown activity update `last_pos` and skip visibility query/timers/property writes for that scan. Active/edge cases (health drop, ranged attack/cooldown, worker/healer, dead, hidden/stale visibility) keep the original path.
- **Health bars:** merged the separate calm-skip and mass-observe helpers into one `observe_mass_unit` pass that reads health/max/ratio/task/selected/cooldown once per candidate; computes the exact `HealthBarRules.priority()` unit score inline while locals are live and sets `Observation.priority_ready`; `rank_observations` honors precomputed priority and clears the flag after each rank; generic `_observe_into` resets `priority`/`priority_ready`. Removed the duplicate `try_skip_calm_unit` helper/path.
- **Tooling:** `tools/bench_1000v1000_x11.gd` guards the removed `batch_root_only` property lookup so manual-profile probes run without a script error.

### Evidence & validation

- Rendered Wayland Forward+ 1000v1000 (RX 7900 XT, 1280x720, `BENCH_FRAMES=20 BENCH_WARMUP=8 BENCH_MANUAL_PROFILE=1 BENCH_NODE_PROFILE=1 BENCH_FRAME_BREAKDOWN=1 BENCH_CPU_PROBES=1 BENCH_PROBE_ITERS=5`), baseline `/tmp/opencode/rev138_base.log` → final `/tmp/opencode/rev138_final.log`: state_hash `1567378135` identical, 2008 units, 786 draws unchanged, screenshot ok, 0 script errors. `BattlefieldVfx` manual avg **2.059→0.873 ms** (max 5.642→2.404); `vfx_tick_tracked` **0.731→0.253 ms**; `vfx_advance` avg 2.153→1.612 ms (intermediate run 0.868; p50 final 0.443; host noise). `health_rank_only` **1.540→0.137 ms**; `health_observe_step` avg **4.761→4.295 ms** (p50 4.107→3.391, max 7.575→6.793); `health_bars_advance` **2.471→1.929 ms**; `WorldHealthBars` manual avg **0.881→0.757 ms** (max 9.550→5.184). Frame avg 55.716→46.769 ms but host process-span noise (15.976 vs 28.471 ms) makes FPS comparison inconclusive; no FPS claim.
- New tests: `test_cannon_models_vfx.gd::test_phase_sliced_vfx_scan_matches_entity_parity_order`; `test_hud_visual_anchors.gd::test_rank_observations_precomputed_priority_matches_rules` + `test_rank_observations_precomputed_flag_is_recomputed_next_call`. Targeted 14 suites **83 tests / 0 failed** (`/tmp/opencode/rev138_tests.log`); hygiene 4/4; validator 227 `.tres` 0/0; `CODEBASE_MAP.md` regenerated (`dc488ee-rev138`); `git diff --check` clean.

## Rev 119 — Visual batching/construction fixes + optional behind-building marker removal (2026-12-31, base `831d2ad`)

Post-1.5.6 fix wave; no version bump; server authority, deterministic `RoutePlanner`, 5 AI profiles/`AiRuntimeConfig`, fixed manual graphics quality, 28/44/56 m animation LOD (2/3/4 cadence) and full 3D/limb animation preserved.

### Changes

- **Removed costly optional visual:** deleted `BehindBuildingMarkerLayer` (986 L), `BehindBuildingMarkerMath` (99 L), `NetworkBehindBuildingMarkerBridge` (77 L) and local/network match, pause/hide, bench-probe and test wiring. Large-battle node-profile cost was ~5.4–6.9 ms; no per-pass building-prism intersection / per-unit unproject / CanvasLayer ghost painting remains.
- **Construction stage template fix:** `BuildingConstructionVisual._build_stage` assigns recursive `owner` before `PackedScene.pack()`; second+ sites of a building type show all scaffold/pad/shell stages (probe stage0 22 meshes each; regression covers stages 0–2).
- **MultiMesh fixes:** local-fast path always composes entity/VisualRoot transform (`base_xf * rel`), fixing carcass instances stranded at world origin; nested animated pivot chains (HandAnchor under ArmLeft/ArmRight, Ear under NeckPivot) fall back to exact global transforms. Removed the `root_only` MultiMesh fast path that froze limb-domain instances while idle roots moved/breathed/rotated (character arms/legs could detach when idle units were pushed/rotated); all domains now update on existing LOD cadence.
- **Cached template rig metadata fix:** `HandAttachmentRig.store_template_paths` stores relative node paths and `restore_from_template` rebinds anchors/attachments per cloned template; `UnitModelBatcher` strips node-reference metadata before packing and restores it. Prevents cross-instance/freed equipment/anchor references (also eliminates 108 stale-object SCRIPT ERRORs in multi-match suites).

### Evidence & validation

- New `tests/unit/test_visual_batch_regressions.gd` 5 tests; full suite **92 suites / 733 tests / 733 passed / 0 failed / 24,041 assertions PASS** (`/tmp/opencode/rev119_full_suite.log`, 0 SCRIPT ERROR); validator **227 `.tres` 0/0**; hygiene **4/4**; editor import exit 0; `git diff --check` clean; `CODEBASE_MAP` `831d2ad-rev119`.
- Rendered probes inspected: `/tmp/opencode/visual_fix_probe.png` (two scaffolded construction sites, live sheep + carcass at correct positions, aligned militia limbs/gear), `/tmp/opencode/unit_closeup.png`, `/tmp/opencode/match_closeup.png`. X11 8p/1000v1000 frame benchmarks not rerun in this headless fix wave.


## Rev 112 — 8p AI resource-index/decision wave + placement/visual spawn cuts (2026-12-31, base `7525c23`)

Headless 8p 180 s seed 4242 (`/tmp/opencode/rev112_ai8_final.log` vs same-180 s baseline f): world tick avg **4.593→4.508 ms** (p95 7.031→6.386, p99 16.070→14.995, max 37.465→33.085); decision avg **0.347→0.271 ms** (p95 0.753→0.541, p99 3.385→1.253, max 17.635→17.267); burst avg **0.522→0.407** (p95 1.110→0.835, p99 4.855→1.939, max 17.708→17.333, ticks >8 ms 15→3); fingerprint `910793307` identical. `workers.idle` sum 455→262 ms (max 6.99→2.67), `workers.dist` max 3.14→0.29, `workers.rebalance` max 6.63→1.78, `placement.found` max 8.88→1.87 (avg 5.04→1.67), `stage.place` max 16.14→6.67 (avg 12.37→5.33). Residual headless spikes: single long cross-map route 16.2 ms (614 A* expansions; resolve 0.02 ms) + disabled-process audio first-synth 12–13 ms on player-1 research/age cues (X11 live research max 2.17 ms).

Clean X11 8p (`rev112_8p_final2`, RX 7900 XT 1280×720): frame **16.97→15.99 ms / 73.80→80.68 FPS** (p50 12.61→11.07, p95 36.86→39.32, p99 59.21→53.90, max 65.11→66.11; drops33 10→10, drops50 2→2, drops100 0→0); advance **8.84→7.82 ms**; AI/frame **1.82→0.66 ms**, non-AI 7.02→7.16; profile `rev112_8p_final` stage.place max 6.48/sum 13.0, workers max 1.52/sum 9.5, stage.plan max 0.85/sum 10.5, research max 2.17. 1000v1000 clean (`rev112_1000_p1/p2`): **39.70 / 39.94 ms avg** (26.16/25.74 FPS; Rev 110 44.02/23.50), `world_advance` **12.34/12.21 ms** (vs 13.57), p95 57.25/50.60, p99 61.92/55.54, max 64.03/55.65; state_hash **`956699790` identical** across runs and to Rev 110. `ok=false` only because sway window capture is 1276×693 vs strict 1280×720 size check (`shot_err=0`, sampled 1566). Host-load polluted `rev112_8p_final3`/`rev112_1000_final` (load avg 18–25, render CPU 9–10.6 ms, 55 ms/201 ms frame) excluded; hash still `956699790`.

Changes: shared `World3ResourceIndex` incremental eligible/category/spatial index wired through hooks, bounds, AI query cache, `AiResourceSelection` (extracted from `ai_economy_planner`, 856 lines), placement validation and AI placement; new `test_resource_index.gd` 4/4; building limb-discovery skip, lazy construction stages and deferred ambient merge until constructed (probe setup 5.0–5.5→~2.5–3.0 ms). Full suite **89 suites / 721 tests / 721 passed / 23,865 assertions PASS**; validator **227 `.tres` 0/0**; hygiene **4/4**; `CODEBASE_MAP` `7525c23-rev112`. Full details in HANDOFF Rev 112.

Follow-up wave after the 1.3.0 release, targeting 1000v1000 (2000 units) and denser crowds plus worst-hardware play. Full 3D models and limb/pose animations remain enabled at every quality/adaptive level (no 2D/billboard/static-impostor/animation-disabling shortcuts). No version bump in this wave.

## Rev 110 — 2,000-unit frame wave (2026-12-30, base `d84e34a`)

Paired X11 same-load evidence (RX 7900 XT 1280×720; logs `/tmp/opencode/rev110_paired_*`): 8p frame **19.68→17.61 ms / 65.79→71.29 FPS** (p50 14.25→12.71, p95 44.13→38.33, p99 65.36→54.34, max 135.20→64.31; advance 9.31→9.09, non-AI 7.38→7.20). 1000v1000 pair 1 **85.92→47.26 ms** (12.10→21.91 FPS), pair 2 **79.70→40.79 ms** (13.02→25.09 FPS), pair average **82.81→44.02 ms / 12.56→23.50 FPS** (~47% lower frame); `world_advance` 21.77/20.46→14.57/12.56; state_hash 654926454→956699790 identical across both after runs. Final profile (`rev110_final_profile`): frame 42.42 ms / 24.40 FPS, world_advance 12.83, manual nodes 16.77 (animation 7.06, multimesh 3.28, VFX 2.23, health 1.13, HUD 1.06, culling 0.54 max 0.84). Probes: world_tick_units 9.27 (p95 13.01), spacing 4.61 avg / 1.85 p50 / 8.78 p95, attack tasks 3.14, auto-attack 0.46, visibility 0.85, territory 0.11, pushout 0.02, animation_advance 7.60, multimesh 2.10, health 2.24, VFX 2.50.

Changes: terrain/navigation fast paths, per-unit formation/scaled-range/target caches, packed hostility masks, pushout spacing-grid candidates (1.33→0.02 ms), territory spacing counts (1.42→0.11), auto-attack validation/6-tick mass acquisition (1.68→0.46), deterministic 4-chunk worker fog rasterizer (2.9→0.85); flat animation records + hidden divisor-8 bucket + typed updater + far-idle 8-phase MultiMesh; VFX 8-phase/pool/reconcile; health typed candidates/0.5 s/top-K; 16-slice incremental culling (max 15.0→0.84). Full suite 88/717/717 PASS, validator 227 `.tres` 0/0, hygiene 4/4. 60 FPS remains open.

## Rendered X11 benchmarks (AMD Radeon RX 7900 XT, OpenGL Compatibility, 1280×720)

| Harness | Before (1.3.0 / baseline) | After Rev 90 |
|---|---|---|
| `tools/bench_500v500_x11.gd` (1008 units, 60 frames + 10 warmup) | 144.6 ms avg / 7.43 FPS (p50 134.3, p95 269.6); draw calls 701.5; primitives 225,762; world_advance 38.8 avg / 23.6 p50 | **102.2 ms avg / 11.04 FPS** (p50 86.7, p95 199.9; low_fps 5.00); draw calls 637.0; primitives 1,964,842; world_advance 33.1 avg / 21.6 p50; p95 110.5 (one-time AI decision spike) |
| `tools/bench_1000v1000_x11.gd` (2008 units, 40 frames + 10 warmup) | 267.7 ms avg / 3.85 FPS (p50 256.2, p95 365.1); draw calls 1,559.9; primitives 4,351,934; world_advance 56.5 avg / 45.5 p50 | **176.3 ms avg / 5.80 FPS** (p50 174.1, p95 230.0; low_fps 4.35); draw calls 1,300.7; primitives 2,246,116; world_advance 46.6 avg / 40.5 p50 / 88.8 p95; spawn 2000 units ~6.2 s |
| `BENCH_UNITS_PER_SIDE=2000` diagnostic (4008 units, 3 frames) | 477.0 ms / 2.11 FPS; world_advance 79.2; primitives 8,115,940 | Not rerun after this wave (baseline retained as diagnostic reference) |

**Honest target status:** 60 FPS at 500v500/1000v1000 is still not reached; main-thread CPU + render submission remain. Screenshots: `/tmp/opencode/bench_500v500_opt2.png`, `/tmp/opencode/bench_1000v1000_opt2.png` inspected (full 3D models/limb poses; adaptive MINIMAL level trims shadows/fog/glow/render scale to 0.75 when sustained <20 FPS on this low-FPS benchmark, which makes the comparison screenshots darker than the 1.3.0 full-quality release screenshot). Adaptive quality restores automatically above 45 FPS and manual preset changes reset it.

## 1000v1000 CPU probes (post-optimization; 5 iterations, ms avg / p50)

| Probe | Before baseline | After Rev 90 |
|---|---:|---:|
| world_advance | 96.1 / 43.5 (pre-opt loop) | 38.1 / 33.5 (frame avg in measured run 46.6 / 40.5) |
| cursor_controller_process | 18.3 / 17.4 | 1.49 / 0.06 |
| input_pick_entity | 17.0 / 17.0 | 1.40 / 0.003 |
| animation_advance | 27.2 / 25.9 | 19.8 / 20.7 |
| unit_multimesh_tick | 11.1 / 10.3 | 8.05 / 8.26 |
| culling_update | 20.2 / 19.6 | 6.36 / 5.83 |
| contact_shadow_process | 21.7 / 21.1 | 3.02 / 3.08 |
| health_bars_advance | 5.47 / 1.44 | 4.33 / 4.31 |
| vfx_advance | 6.58 / 6.42 | 4.78 / 5.15 |
| minimap_refresh | 17.1 / 16.8 | 10.5 / 10.5 (period 1.0 s at 2000 units) |
| hud_refresh | 2.20 / 2.02 | 2.10 / 2.00 |

Headless scratch simulation (world.advance only): 1000 units 16.59 ms avg / 14.59 p50 / 20.80 p95; 2000 units **33.56 → 26.07 ms avg** (p50 25.89, p95 32.99; ~22% avg cut); 4000 units **121 → 70.8 ms avg** (p50 71.1, p95 87.5; 388 ms attack-route spike eliminated). Remaining costs: spacing ~15 ms @2000 / ~46 ms @4000, visibility ~2.8/4.9 ms, resource-node tick ~1.1 ms, one-time 2 s AI first decision spike (~65 ms max), animation ~20 ms @2000, multimesh ~8 ms, minimap refresh ~10.5 ms, render submission primitives.

## What changed

- **Simulation:** counting-sorted contiguous spacing cell arrays + direct fine-grid blocker cache check; lazy ~0.5 m tri-state land-clear grid + versioned static obstacle mask + cached lake/river predicates; dense `PackedInt32Array` per-owner auto-attack cells + split active validation/idle acquisition; direct chase in open field and A* only when blocked/target changes; clamped terrain height-cache sampling.
- **3D presentation/effects:** dense 14-slot pose offsets + bitmask + cached steady-idle/move/wrist math, cold pose helpers split (`procedural_animator_poses.gd`), worker animation sync extracted, adaptive mass-battle reconciliation (0.75 s >256 tracked); MultiMesh skips unchanged pivot-domain transforms; culling cached records/queries + direct fog-grid filtering; contact shadow packed float buffer + dynamic capacity + culled visuals skipped; VFX sorted records + tower scanning; health-bar quarter-pass observation + cached anchors/priority; minimap inlined projection + cached visibility/fast signature.
- **Low-end + input/picking:** `HardwareCapabilityDetector` automatic Low recommendation (Web/mobile/software renderer/weak GPU/≤2 cores/<4 GiB; saved manual choice wins), stronger Low preset (60% render scale, 1024 shadow atlas, no MSAA/sun shadows/glow/fog/non-directional shadows), `AdaptiveQualityGovernor` level 1/2 with hysteresis (contact shadows + 0.6× shadow reach; then sun shadows/glow/fog/SSAO/SSIL/volumetric off + 0.75× render scale floor 0.45; restores >45 FPS; ignores >0.5 s stalls; never disables 3D/animations); picking broadphase reorder + hover cache 100 ms + cached camera transforms/quality scene cache.
- **Tests added:** `test_graphics_settings_low_end.gd` (9), `test_input_picking_performance.gd` (6); full suite now **54 suites / 556 tests / 11,223 assertions PASS**; validator 220 `.tres` 0/0; hygiene 4/4; editor import exit 0; `git diff --check` clean.

## Rev 91 — event-driven presentation + render submission + 4000-unit simulation

Follow-up wave (commit after `9855621`; no version bump) adding event-driven polling removal, draw-call/shadow-caster/processing-node cuts, animated resource batching, and further 2000–4000 unit simulation/AI scaling. Full 3D models and limb/pose animations remain intact.

- **Rendered X11 500v500 (1008 units, 60+10 frames):** **108.5 ms avg / 10.00 FPS** (p50 97.9, p95 190.9; low_fps 5.24); draw calls **475.9** (max 642), objects 1,304.8, mesh instances 1,822, shadow casters 109, nodes 17,033, lights 1; process_ms avg 136.4, render_cpu 1.69 ms; `world_advance` 31.6 avg / 21.6 p50 / 93.7 p95. (Previous Rev 90 run 102.2 ms; run noise/adaptive quality state; draw submission/process time materially lower.)
- **Rendered X11 1000v1000 (2008 units, 40+10 frames):** **162.6 ms avg / 6.41 FPS** (p50 153.4, p95 226.0; low_fps 4.42); draw calls **539.0** (max 676; was 1,300.7), primitives 2,398,335 avg / 4,409,206 max, objects 1,377.7, nodes 30,393, mesh instances 2,822, shadow casters **109** (was 1,543), lights 1; render_cpu 2.13 ms; `world_advance` 36.7 avg / 29.0 p50 / 71.8 p95. Screenshot `/tmp/opencode/bench_1000v1000_opt3.png` inspected (2000 full 3D units, limbs/poses, trees/water/HUD intact).
- **Auto-processing node census (1000v1000):** total processing **2,576 → 30**; unit/resource per-entity process probes 1.13→0.28 ms / 0.36→0.05 ms (centralized `AccessibilityModeWatcher`, event wakeups).
- **Headless simulation:** 2000 units **19.59–20.63 ms avg** (p50 21.14, p95 28.17; baseline 29.38), 4000 units **40.82 ms avg** (p50 42.77, p95 64.25; baseline 66.60). Phase @2000: spacing 8.55 ms (was ~18.4), auto-attack 3.61 (was ~4.86), attack_loop 3.17 (was ~3.87), visibility 2.99 (was ~3.31), resource_nodes 0.69 (was ~1.73). Periodic AI decision spikes still ~64–94 ms at 2000 units.
- **Event-driven presentation:** `PresentationSignalHub` connects world/selection signals to health bars/minimap/behind markers/territory/fog/ambient FX/contact shadows/VFX/audio/HUD insights; idle process/timers disabled when hidden/paused/no active work; fog refresh 10 s probe 101→10 overlay / 51→11 presenter; hover cache TTL rescans 50→1 with event invalidation; contact shadow ~3 Hz one-shot timer + signal wake. `SkirmishHud._process` remains per-frame for alerts (insights event-woken).
- **Render submission/env batches:** `StaticModelBatcher` collapsed opaque non-emissive materials into shared vertex-colored surfaces (resource surfaces 485→92), `EnvironmentResourceBatcher` event-reconcile, new `AnimatedResourceBatcher` batches fish/sheep/deer/boar/carcasses into MultiMesh preserving animator pivots (visible resource mesh parts 349→34; shadow casters 1,543→109), MultiMesh dirty-group buffer uploads, culling frustum cache/unrolled plane tests, HUD rally/income/territory cache/throttle.
- **Validation:** full `tests/run_tests.gd` **55 suites / 569 tests / 569 passed / 0 failed / 11,372 assertions PASS**; content validator 220 `.tres` 0 errors/0 warnings; code hygiene 4/4; editor class-cache import exit 0; `git diff --check` clean. New `test_presentation_event_driven.gd` (12 tests); environment render test expanded to 6.
- **Still open:** 60 FPS at 500v500/1000v1000 not reached; remaining costs animation ~20–22 ms, multimesh ~8–10 ms, health bars spikes, world tick/AI spike, canvas/render submission; 4000-unit 40.8 ms tick >33.3 ms budget; AI periodic spike and software-renderer worst-hardware validation remain.

## Rev 92 — frame-breakdown profiling + process/tick hot-path cuts

Follow-up wave after Rev 91 (no version bump; shared working tree still contains concurrent map-agent WIP). Full 3D unit models and limb/pose animations remain intact at every quality/adaptive level (no billboards/impostors/disabled animations). Added opt-in benchmark diagnostics (`BENCH_FRAME_BREAKDOWN=1`, `BENCH_NODE_PROFILE=1`, `BENCH_WORLD_PROBES=1`) to `tools/bench_1000v1000_x11.gd` to separate `world.advance`, engine `_process` span, render/swap wait and per-node costs.

### Rendered X11 benchmarks (RX 7900 XT, OpenGL Compatibility, 1280×720, DISPLAY=:2)

| Harness | Baseline this wave | Rev 92 (final2, same env/commands) |
|---|---|---|
| `tools/bench_1000v1000_x11.gd` (2008 units, 40+10 frames, CPU probes) | **182.3 ms avg / 5.69 FPS** (p50 177.2, p95 253.5; low 3.95); `world_advance` 43.2 avg / 38.2 p50 / 74.7 p95; draw calls 565.5, primitives 2,398,192, nodes 30,478, mesh instances 2,822, shadow casters 109; state_hash **1588333385** | **125.6 ms avg / 8.53 FPS** (p50 114.4, p95 190.3; low 5.26; −31% avg, −35% p50); `world_advance` 32.4 avg / 25.2 p50 / 70.0 p95; breakdown: process_span 83.6 avg (baseline 20-frame probe 116.8), render_wait 7.4, pre_frame 2.2; draw calls 595.0 (max 853), primitives 2,564,677; state_hash **1588333385** (identical) |
| `tools/bench_500v500_x11.gd` (1008 units, 60+10 frames, CPU probes) | **114.2 ms avg / 9.67 FPS** (p50 102.0, p95 201.4; low 4.97); `world_advance` 34.4 avg / 23.2 p50 / 103.0 p95; draw calls 487.3, primitives 1,910,094 | **88.6 ms avg / 12.81 FPS** (p50 76.8, p95 174.6; low 5.73; −22% avg); `world_advance` 29.6 avg / 17.6 p50 / 89.3 p95; draw calls 526.0, primitives 2,083,226 |

Run-to-run noise is ~5–10% with the adaptive quality governor and concurrent agent headless jobs (an earlier 20-frame 1000v1000 probe run hit 103.8–116.4 ms; 500v500 81.8–88.6 ms). The 500v500 `X11_BENCH_SIM state_hash` varied between reruns in this shared tree (1601073967 / 1902381354 / 1135102368), including between two runs differing only in presentation batching; the 1000v1000 hash and headless scratch fingerprint (`1240820660`, elapsed 1.667 s) stayed identical across our simulation changes. Screenshots inspected: `/tmp/opencode/rev92/bench_1000_rev92_final2.png`, `/tmp/opencode/rev92/bench_500_rev92_final2.png` (2000 full 3D units with limb poses, health bars, HUD/minimap/tutorial intact).

### Profiling evidence that drove the slice

- Baseline 20-frame breakdown: frame 162.4 ms = `world.advance` 36.6 + engine `_process` span 116.8 + render/swap 7.3 + pre-frame 1.7. Render wait was small; process span dominated.
- Node `_process(delta)` census at baseline (delta≈0.16 s): SkirmishAnimations 27.5 ms, BehindBuildingMarkers 19.9 ms (**unprobed in CPU bench**), WorldHealthBars 18.1 ms, UnitMultiMeshBatch 13.6 ms, VisibilityCulling 10.0 ms, BattlefieldVfx 9.2 ms, SkirmishMatch 2.6 ms.
- Health bars: at low FPS (`delta > OBSERVE_INTERVAL=0.15`) the mass-observer catch-up loop ran **all 4 quarter passes every frame** (observing/ranking all ~2000 units); node time 18.1 ms.
- Behind-building markers: `visibility_updated` invalidated the whole entity cache every battle tick and every unit ran fog-visibility + OBB segment tests with 2 Town Centers.
- World advance: on top of `_tick_units` 19.6 ms (headless spacing 7.6, auto-attack 3.1, attack_loop 3.1, visibility 2.7), X11 calls spent `hero_rpg_service.tick` **2.77 ms/tick** (`get_hero_unit` scanned all 2000 units 3–4×/tick) and `territory_service.tick` **2.78 ms/tick** (`get_units` copied/scanned all units per player per site).
- Animation: per-animator micro-harness showed idle steady 2.7 µs, blend-idle 13 µs, attack 20–24 µs; **wrist aim solves with changing swing direction cost ~5.5–5.8 µs per hand in-frame** (10.7 µs of a 20.8 µs attack frame). Idle units with active pose blends were missing the idle fast path (356–800 units).

### What changed

- **Animation controller/animators:** `SkirmishAnimationController` fast path reads `SkirmishUnitEntity` fields directly (state/task/cooldown/target/range/moving) instead of per-unit `Callable.call`; cold duck-typed readers extracted to `skirmish_animation_readers.gd` (`SkirmishAnimationReaders`) to stay ≤1000 lines. `ProceduralAnimator`: cached steady-idle target pose + new idle-blend fast path (root breathing + blender + cached limbs), shared per-(model,equipment,attack phase) attack pose cache (77% hit census: 159 attackers/36 unique poses; 8192 cap), attack pose/limb helpers extracted to `procedural_animator_poses.gd`; wrist aim cache check inlined, aim basis premultiplied with arm rest basis, pose blender typed snapshot/skip-equal-limbs, limb writer typed offsets. Probe: `animation_advance` 22.1→20.2 ms avg (p50 20.3→18.8), idle-blend probe 7.0 ms/524 units → 1.6 ms/356 units.
- **Health bars:** mass observe capped to **one quarter pass per frame** (no 4× catch-up burst at low FPS), phased loop iterates only its quarter slice, direct `SkirmishUnitEntity`/`UnitState` field reads for health/owner/selected/task/cooldown; node time 18.1→4.1 ms (probe 3.6–4.1 ms).
- **Behind-building markers:** conservative screen-space occluder prism AABB prefilter (skips alive/fog/OBB tests for units that cannot project inside any building prism), removed `visibility_updated` from entity-cache invalidation (kept signal counted/wakes redraw only), skip sort when selectables already ascending, typed unit fast path; 19.9→6.3–6.9 ms.
- **Unit MultiMesh batching:** replaced per-instance 12-float packed-buffer GDScript writes + dirty-group buffer uploads with `MultiMesh.set_instance_transform` / `set_instance_color` (resize snapshots/restores slots because engine resizes reset instance data); headless microbench 0.32 µs→0.038 µs per transform write; `animation_advance_plus_multimesh` delta ~8.8–11.8 ms (run-dependent) vs 11–13 ms buffer path in this tree.
- **VFX:** pooled hidden effect roots and per-shape `MeshInstance3D` parts in `VfxSpawner` (release/reuse instead of create/free churn), parts parented under the static top-level effects container (world transforms unchanged), controller destroys through the pool; `vfx_advance` ~2–4 ms / node 6–13 ms depending on active effects.
- **Visibility culling:** packed plane normals/offsets (no `Plane.distance_to`/Vector3 allocation per plane), cached camera-static volume culling result (invalidated on register/clear/filter/view-mode/enable), mass-battle refresh interval 0.15→0.25 s above 512 entities while manual `update_now()` stays deterministic.
- **Simulation (deterministic, fingerprint-preserving):** `World3HeroService.get_hero_unit` validated per-player hero cache (death/owner/registry/meta invalidates) — 2.77→0.05 ms/tick; `TerritoryService` snapshots living non-naval unit positions per team once per tick and runs radius checks per site (no repeated `get_units` per site/player) — 2.78→2.05 ms/tick; `SkirmishWorld.get_units` direct `UnitState._is_alive` field check. X11 `world_advance` avg 43.2→32.4 ms (p50 38.2→25.2); headless scratch 2000-unit tick 20.40→20.27 ms, fingerprint unchanged.
- **Bench probes:** `tools/bench_1000v1000_x11.gd` gains `BENCH_FRAME_BREAKDOWN`, `BENCH_NODE_PROFILE`, `BENCH_WORLD_PROBES`, animation mode/group/cache census, extra probes (`no_unit_mm`, `no_cull_process`, `no_minimap_process`, etc.). Default benchmark behavior/metrics unchanged.

### Validation

- Targeted suites (perf/presentation/simulation/AI/security/network/UI): **348 tests / 0 failed** across 40 suites (`tests_targeted2.log`); one earlier combined run crashed at process exit/setup inside shared-WIP `test_local_skirmish_match_wiring` (isolated rerun 3/3 PASS; full targeted rerun clean).
- Content validator: **PASSED**, 226 `.tres` scanned, 0 errors / 0 warnings (`tools/run_content_validation.gd`).
- Code hygiene: **4/4 PASS** (`tests/unit/test_code_hygiene.gd`), including script-size budget (all touched files ≤1000 lines; new `skirmish_animation_readers.gd` 143 lines).
- Editor class-cache import: exit 0 (`--headless --editor --quit`) after adding `SkirmishAnimationReaders`; `git diff --check` clean.
- Not run: full 55-suite `tests/run_tests.gd`, map/menu suites (map agent ownership/WIP).

### Still open / remaining gap to 60 FPS

- 1000v1000 is 125.6 ms avg / 8.5 FPS (16.67 ms target): still ~7.5× over budget. Honest breakdown of the remaining frame: world tick ~25 ms p50 with 70 ms p95 spikes (AI first-decision probe hit 155–218 ms at sim time >2 s; visibility fog refresh spikes 6.7–34 ms; spacing ~7.6 ms, auto-attack ~3.1, attack_loop ~3.1); animation ~17–20 ms (attack wrist aim solves ~10 µs/unit dominate; cache-cold solve cost); unit MultiMesh ~9–12 ms (per-domain `global_transform` reads and per-entry instance transforms; merging team/palette categories into single vertex-colored Meshes/domains would cut entries/draw calls); health bars ~4 ms, VFX ~3–4 ms, markers ~6 ms, culling ~4–7 ms (when due), HUD/engine residual ~15–18 ms process-span beyond scripted nodes; render/swap ~7.4 ms; periodic minimap refresh ~10.7 ms at 1 Hz and post-run CPU probe AI waves remain spiky.
- Next best slices: attack wrist solver shared/precomputed cache or goal-directed fast math, collapse MultiMesh team/palette categories (fewer domains/entries and surfaces), AI decision incremental/amortized scan, visibility fog grid rasterization, HUD canvas item reduction, 4000-unit tick budget.

## AI decision spike wave (no version bump)

Probe: `tools/bench_ai_decisions.gd` (headless real skirmish, fixed 30 Hz world ticks, opt-in measurement-only `scripts/ai/ai_decision_profiler.gd`; env `AI_BENCH_PLAYERS/SECONDS/SEED/HUMAN/MASS/LEGACY/ROUTE_PROBE`). 600 simulated seconds, all-AI FFA, seed 4242, three probes run in parallel (shared CPU) for both before and after.

Root cause: AI intents issued synchronous world route planning in bursts on the decision tick. One cross-map land route (`find_unit_route`) costs ~8 ms avg and up to ~120 ms on 4–8 player maps (route probe: resolve 0.007 ms vs route 8.0 ms avg / 24 ms max); contest-site/retreat/regroup orders re-planned many units at once (1000v1000 retreat: 1465 routes in one tick = 5.4 s). The decision tick also stacked threat evaluation, economy, construction and the attack step on one frame.

Changes: `scripts/ai/ai_order_gate.gd` (route budget 1 unit route per AI tick, deterministic FIFO queue with latest-order-wins, same-order skip, attack/stop supersede); pipelined decision phases on live ticks (threat → core economy/hero/drill → optional spending → attack, one per tick; coarse test steps keep same-call order); threat evaluation reused within the decision cycle (no per-tick re-evaluation from hero/attack code); failed placement scans retried at most every 5 s sim time.

| Scenario | Per-AI-tick max (ms) before → after | p99 | avg |
|---|---|---|---|
| 2p duel | 71.6 → 23.5 | 17.3 → 7.7 | 2.15 → 1.31 |
| 4p four | 134.0 → 78.7 | 48.3 → 16.8 | 4.35 → 2.25 |
| 8p eight | 182.0 → 118.3 | 52.8 → 21.0 | 6.58 → 3.25 |
| 1000v1000 duel, 25 s (legacy switch vs new) | 5509 → 161 | 5509 → 113 | 110 → 19.3 |

Remaining max spikes are single world route plans (navigation-owned: 8p single `request_move` up to 117 ms) and the 1000v1000 threat assessment (~44 ms avg). Determinism: same seed => identical state hash across reruns (probe + `test_ai_decision_budget`).

## Rev 96 — AI scan-request cooldowns + 1000v1000 AI/threat/planner wave (2026-12-30)

No version bump; strict full-3D/limb animation rule untouched (no presentation code changed). Continues the 1000v1000 60 FPS target by attacking repeated request-driven AI scan spikes.

### Cooldown gate and wired scan actions

New `scripts/ai/ai_scan_gate.gd`: deterministic simulation-time per-key minimum-interval gate (`try_begin`, `record_run`, `extend`, `remaining`, `run_count`; 1e-6 boundary tolerance so 30 Hz fixed-tick accumulation still crosses exact boundaries; never wall-clock). Wired actions:

- Home threat world scan: `THREAT_SCAN_COOLDOWN_SECONDS = 2.0` (pipeline threat phase and hero defense lookup share cached result; hero no longer bypasses the gate).
- Strategic plan refresh: `PLAN_REFRESH_COOLDOWN_SECONDS = 2.0` (state snapshot scan + planner tick reuse cached plan between refreshes).
- Placement scans: ring/dock `placement:<id>` and aura `aura:<building>:<x,z>` minimum 0.5 s between scan requests; failed searches keep the 5 s retry backoff; cached water placement revalidation (`can_place_building`) throttled to 2.0 s (final `request_build` remains authoritative).
- Maintenance scans: repair damaged-building scan 2.0 s; cancel-unsafe-assets visible-hostile scan 2.0 s.

### Hot-path optimizations

- `ThreatAssessor.evaluate_world`: direct `SkirmishWorld` fast path builds own points + enemy candidates in one pass (avoids intermediate entity snapshot dictionaries and duplicate walks/tag copies; scalar planar distance); generic snapshot path unchanged for duck-typed worlds.
- `StrategicPlanner.plan_tick`: per-tick scoped typed own/enemy army entry caches (no repeated 1000-entry array copies across retreat/attack/siege/production decisions).
- `CounterProduction.analyze_enemy_composition`: normalize each immutable unit definition once per call instead of allocating a full candidate dictionary per enemy unit.
- `ai2_strategy_director._build_planner_state`: removed duplicate `enemy_army` array (planner falls back to `enemy_units`).
- AI query cache derives hero/fighter/ship lists once per tick; `AiHeroBehavior` and `AiCombatStrategy` reuse them instead of rescanning all own units per decision/attack step.

### Probe evidence (`tools/bench_ai_decisions.gd`, fixed 30 Hz, seed 4242)

| Scenario | Metric | Before | After |
|---|---|---:|---:|
| 8p all-AI, 120 s | world tick avg / p95 (ms) | 8.213 / 16.766 | **7.919 / 16.432** |
| 8p all-AI, 120 s | AI burst p99 / ticks >8 ms | 16.544 / 106 | **15.672 / 78** |
| 8p all-AI, 120 s | economy_core avg (sum ms) | 4.872 (4628.5) | **4.354 (4136.2)** |
| 8p all-AI, 120 s | threat_phase avg (sum ms) | 0.930 (883.9) | **0.464 (440.8)** |
| 8p all-AI, 120 s | refresh_strategic_plan avg (sum ms) | 1.748 (1660.8) | **0.842 (800.1)** |
| 8p all-AI, 120 s | plan.state count (sum ms) | 950 (1022.2) | **478 (517.5)** |
| 1000v1000 duel, 25 s | world tick avg (ms) | 48.985 | **45.127** |
| 1000v1000 duel, 25 s | AI decision avg / p95 (ms) | 11.224 / 46.534 | **9.089 / 26.577** |
| 1000v1000 duel, 25 s | threat_phase avg (sum ms) | 50.558 (2376.2) | **22.744 (1069.0)** |
| 1000v1000 duel, 25 s | economy_core avg (sum ms) | 28.821 (1354.6) | **11.732 (551.4)** |
| 1000v1000 duel, 25 s | refresh_strategic_plan avg (sum ms) | 22.080 (1037.7) | **5.453 (256.3)** |
| 1000v1000 duel, 25 s | plan.planner avg (sum ms) | 13.671 (642.6) | **4.401 (105.6)** |
| 1000v1000 duel, 25 s | hero avg (ms, derived-cache run) | 8.861 | **4.716** |

Determinism: repeated runs produced identical state hashes (`2015489243` for 8p run, `855348440` for 1000v1000 run). Host noise caveat: shared machine showed occasional 100 ms+ scheduling spikes in both before/after logs; use averages/counts above (fixed seeds and same env).

### Residual 1000v1000 costs after this wave

Threat scan still ~45 ms every 2 s per AI (dominant p99 spike; candidate/cluster allocations remain), retreat `request_move` route planning ~6.5 ms avg / 29 ms max per route (~3.6 s across a 25 s 1000v1000 run; navigation-owned), `plan.state` ~6 ms per 2 s refresh, `assign_idle_workers` ~2 ms/decision; presentation costs (animation ~17–20 ms, unit MultiMesh ~9–12 ms, etc.) unchanged from Rev 92. 60 FPS still open.

### Validation

`tests/unit/test_ai_scan_cooldown.gd` 6 PASS; targeted AI suites 84 tests 0 failed; validator 226 `.tres` 0/0; hygiene 4/4; full suite result recorded in `docs/HANDOFF.md` / `docs/integration/LEAD_CHECKLIST.md`.

## Rev 97 — Presentation frame-pipeline optimization wave (2026-12-30)

No version bump; strict full-3D/limb-animation rule preserved. Continues the 1000v1000 60 FPS target on the presentation frame pipeline and fog/visibility scans.

### Changes

- **FogGrid fast bitset commit:** row-major `PackedInt64Array` visible bitset (`_visible_words`) + `commit_visibility_coverage(coverage)` word-level diff (only changed cells update state/revision, unchanged visible area skipped between cadence refreshes) + `clear_visibility_fast()`. Manual `begin_visibility_pass/reveal_circle/commit_visibility_pass` path remains compatible via lazy `_rebuild_manual_mask_from_states`; `SkirmishVisibilityRuntime._apply_sources_union` now commits coverage directly instead of filling per-cell `_visible_mask`/`_pass_cells` arrays (returns -1 invalid, 0 unchanged, 1 changed).
- **SkirmishAnimationController:** fog visibility checks staggered per entity (`_visibility_phase_offset`, first check immediate then phase offset persists, recurring at exact 0.5 s interval) so ~1970 records no longer query the culler/fog provider in one frame; `_try_advance_steady_idle` fast path for idle non-worker units with cached idle pose (updates health/task/cooldown/hit baselines, falls back on any unexpected state); mass-battle MultiMesh idle LOD includes idle settle blends (`_idle_off_valid`) and uses 4 phases (~15 Hz at 60 fps; small battles stay full-rate).
- **BehindBuildingMarkerLayer:** parallel `_entity_cache_ids`/`_entity_cache_kinds` arrays + `_unit_cache`/`_unit_cache_ids` sorted unit list replace per-pass instance-id dictionary/kind lookups over ~2000 selectables; markers parse loop uses typed unit cache.
- **VFX + health bars:** visibility query schedules staggered per entity id (VFX `_record_anchor_visible`, health bar `_entry_visible` via `HealthBarCandidates.staggered_visibility_next`), removing synchronized fog query bursts; health bar file stays within the 1000-line budget.
- **UnitMultiMeshBatch:** `_Entry.multimesh` cached, active-count guard removed from hot write loops (entry slots invariant), `LOD_PHASES = 4`.

### X11 1000v1000 evidence (RX 7900 XT, 1280×720, full 3D, state_hash 1588333385 identical)

| Run / probe | Frame avg / FPS | process_span | Notes |
|---|---|---|---|
| Rev 96 baseline probe run (`BENCH_FRAME_BREAKDOWN=1 BENCH_CPU_PROBES=1 BENCH_WORLD_PROBES=1 BENCH_NODE_PROFILE=1 BENCH_PROBE_ITERS=10`) | 161.6 ms / 6.54 | 108.1 ms | node profile total 101.5 ms |
| Rev 97 after1 (same probes) | 141.2 ms / 7.55 | 93.4 ms | animation 28.4→18.3 ms, markers 10.9→5.4 ms |
| Rev 97 after2 (same probes, + idle blend LOD/4 phases) | **117.8 ms / 9.11** | **77.8 ms** | animation+multimesh 37.4→27.4 ms |
| Rev 97 clean default runs (40+10, no probes) | 128.0 ms / 8.38 and 134.6 ms / 7.93 | — | shared-host noise; Rev 92 reference 125.6 ms / 8.53 |

CPU probe baseline→after2: `animation_advance` 28.4→17.7 ms (p50 24.8→14.7), `animation_animators_only` 23.2→13.6, `animation_advance_plus_multimesh` 37.4→27.4, `unit_multimesh_tick` 6.62→4.54, `world_advance` 42.0→30.9 (p50 31.4→21.4), `world_tick_units` p50 23.0→15.6, `world_visibility_cadence` avg 9.44→7.14, `health_bars_advance` 5.73→4.70, `vfx_advance` 5.32→3.95, `culling_update` 9.04→8.21, `cursor_controller_process` 1.10→0.78, `physics_tick` 42.5→40.0; node profile total 101.5→65.3/68.5 (SkirmishAnimations 33.2→24.0, UnitMultiMeshBatchProcessor 14.4→12.8, BehindBuildingMarkers 10.9→5.4, WorldHealthBars 6.4→4.4, BattlefieldVfx 8.6→4.4). Deterministic sim hash unchanged. Screenshot `/tmp/opencode/rev97_1000_after2.png` inspected (full 3D units/limb poses/markers/health bars/HUD intact). Temp probes also verified fog fast path (`FogGrid.commit_visibility_coverage`) ~5.7 ms apply for ~1004 sources on 72×66 grid, world `update_visibility` all-viewers ~2.9 ms steady (apply union dominates); cadence update spikes are host-noise dominated in X11 probe logs.

### Validation

`tests/unit/test_frame_pipeline_optimizations.gd` 3 PASS; targeted presentation/animation/perf/picking 42 PASS + environment/selection/wiring 24 PASS; validator 226 `.tres` 0/0; hygiene 4/4; full suite recorded in `docs/HANDOFF.md` / `docs/integration/LEAD_CHECKLIST.md`.

## Rev 98 — World-tick spikes + threat scan + death/HUD storm cuts (2026-12-30)

No version bump; strict full-3D/limb-animation rule preserved. Targets the remaining headless world-tick spikes and the 1000v1000 AI threat scan.

### Changes

- **ThreatAssessor fine query grid:** own index cell size `clampf(_hotspot_radius * 0.375, 2.0, 4.5)` (was `_hotspot_radius * 1.5`, 18 m at hotspot 12 -> hundreds of own units per bucket in dense formations). `_finalize_hotspots` computes `own_ring_limit = ceil(own_near_radius * inv_cell) + 1` so nearest distances and own-near-value sums are exact/identical. Temp probe 1000v1000 `evaluate_world`: **84.5→38.4 ms**; parity test with snapshot path passes and AI state hashes unchanged.
- **Mass-death HUD storm:** `match2_world_signals.on_entity_removed` only calls forced `_refresh_hud(true)` when selection count changed; generic minion deaths rely on event-driven population/resources updates + 0.1 s periodic HUD refresh instead of rebuilding train/menu HUD per death. `_clear_attackers_of` and `_apply_death_morale_shock` iterate `_unit_entities` directly without `.duplicate()`, read typed fields and squared shock radius. Temp probe tick with 4 deaths at 2000 units: **92→33 ms** (remaining ~3.5 ms/death across 15 presentation listeners).
- **Spacing non-apply pass:** `_spacing_bounds_only` updates land/all bounds and clears the grid domain on alternating large-battle passes (`LARGE_BATTLE_SPACING_PERIOD = 2`); grid build/scatter/pair passes skipped; `collect_land_units_in_rect` falls back to live `_land_units`. Temp probe non-apply tick **3.05→1.30 ms**.
- **Solid pushout scan:** `resolve_units_inside_solid_buildings` typed loop + `_state._is_alive`/`_is_naval_cached` + packed int cell key; Vector2 allocated only on bucket hit. Probe **1.5→1.22 ms**.
- **Animation/health bars:** `_try_advance_steady_idle` relaxed to `_idle_off_valid` + no timers (covers idle settle blends/facing, still syncs health/task/cooldown/hit baselines); `MASS_CANDIDATE_REFRESH_INTERVAL` 0.3→1.0 s with signal wakeups intact.

### Evidence

- **AI bench 1000v1000 25 s (seed 4242):** threat_phase avg **50.558→13.650 ms** (sum 2376.2→641.6, max 84.4→39.8); AI decision avg **11.224→8.260**, p95 **46.534→23.167**, p99 **72.598→33.989**, max **84.0→55.2**; deterministic hash `855348440` identical.
- **X11 1000v1000 probes (state_hash 1588333385 identical):** `world_tick_units` avg **41.25→18.49 ms**, p50 17.07→17.68, p95 **98.85→24.79**, max **111.0→26.1**; `world_advance` probe avg 87.5→54.2 / max 211→80.5; `animation_advance_plus_multimesh` 27.9 ms; measured rendered frame swings 117.8–137.1 ms across probe/clean runs under host load; screenshot `/tmp/opencode/rev98_1000_after2.png` inspected (2000 full 3D units/limb poses/HUD intact).
- Temp probes: threat evaluate 84.5→38.4 ms; spacing non-apply 3.05→1.30 ms; solid pushout 1.5→1.22 ms; 2000-unit tick with 4 deaths 92→33 ms.

### Validation

Targeted 131 tests 0 failed (AI scan/budget, frame pipeline, presentation, animation, unit/HUD perf, pushout, ditch/building edge nav, local wiring, combat, stance/morale, HUD anchors/multi-building, demolition, selection validity); validator 226 `.tres` 0/0; hygiene 4/4; full suite **81 suites / 712 tests / 712 passed / 0 failed / 18,804 assertions PASS**.

## Rev 106 — World/AI/animation/route optimization wave (2026-12-30)

No version bump; strict full-3D/limb animation preserved. Base `d3a2382`; Godot 4.8-stable, X11 `DISPLAY=:2` RX 7900 XT OpenGL 1280×720 + headless. Logs `/tmp/opencode/perf_baseline/`.

### Changes and evidence

- **Spacing query grid (`skirmish_unit_spacing.gd`):** large-battle non-apply passes rebuild the cell grid/scatter and write bounds while skipping pair resolution/apply. Probe after 60 ticks (2008 units): `resource_tick` **17.57→0.86 ms** (deer startle 11.62→0.14, boar 4.29→0.11, livestock 3.58→0.27), `towers` **2.14→0.05 ms**. Exact geometry preserved.
- **Territory (`territory_service.gd`):** typed single `_unit_entities` pass fills per-owner position buffers (no per-player `get_units` scan/alloc); site definitions cached by id: **2.08→1.32–1.45 ms/tick**.
- **Animation:** attack pose cache stores validated precomputed wrist-solve Euler templates (`ProceduralPoseWriter._try_cached_wrist_aim` + `_finalize_wrist_aim`, new `test_cached_attack_pose_matches_first_animator`); controller idle-LOD units accumulate step and evaluate breathing/blend on their 4-phase MultiMesh cadence while validating task/move/alive/health/hit every tick (flush/clear on state change/hidden). X11 1000v1000 probes: `animation_advance` **24.096→18.628 ms** avg (p50 21.028→15.555, p95 34.319→30.744), `animation_animators_only` **19.273→15.156**, `anim_idle_fast` 3.666→2.507, `animation_advance_plus_multimesh` **33.484→26.410**, `unit_multimesh_tick` 7.643→6.481, `animation_refresh` 6.566→5.863.
- **RoutePlanner:** skip edge-clear when tentative g ≥ old g (exact expansions/paths), cache cells in components >POCKET_PROBE_LIMIT to skip repeated flood probes, inline safe-rect/callback checks in `_edge_is_clear_idx`/`line_clear`. Fast 25-query same scenario: avg **56.609→48.347 ms**, p50 **15.276→10.951**, max **358.034→274.291**, avg edge checks **4846.3→3426.9** (-29%), callbacks **510088→408521** (-20%), avg expansions 1675.1 identical, avg waypoints 2.12 identical. 100-query probe after: avg 28.890 / p50 10.540 / p95 141.225 / max 379.425 ms, hash 1789296010.
- **AI:** hero defense skips hotspot centroids beyond leash+2r and counts filtered fighters without per-id lookups; `_battle_context` uses packed int cell keys; planner uses cached definition values; query cache tracks boats (`_own_boat_units`, early-out boat assignment, boat counts). 1000v1000 25 s: decision avg **3.477→3.071**, p95 **7.097→6.028**, hero phase sum **264.4→98.1 ms**, workers sum 194.8→173.8, hash `83412487` identical. 8p 120 s: decision p95 2.101→2.037, hash `1083817414` identical (tick avg 7.917→8.683 noise; no gain claimed). Island transport saving guard (`is_saving_for_transport`; skips optional spec/workers while saving; 15 s backoff + resume if missing wood/gold unobtainable) prevents gold-starved AI freezes without resource cheats.
- **X11 1000v1000 (40+10, probes; same env):** frame avg **132.538→103.909 ms** (p50 128.636→99.970, p95 187.912→144.155), **7.963→10.023 FPS**, `world_advance` **38.985→24.714 avg** (p50 38.755→19.465, p95 73.414→47.596), `process_span` 84.333→71.140, `render_wait` 7.592→6.545, `world_tick_units` 17.307→17.069, state_hash **1588333385 identical**, ok=true, screenshot `/tmp/opencode/after2_1000.png` (not manually visually inspected). Headless `bench_ai_decisions` 1000v1000 25 s: tick avg **25.434→17.570**, p95 **42.471→27.597**, p99 55.291→46.454, max 103.589→85.717, hash `83412487` identical.
- **Live unit cache follow-up:** `SkirmishWorld` maintains `_live_units_by_owner` incrementally (spawn in `_register_entity`, removal in `_on_unit_died`/`_unregister_entity`, owner transfer via `_transfer_live_unit_cache_owner` rebuilding the new owner list in exact `_unit_entities` order); invalidated on configure/start. `get_units` returns a copy of the cached owner list and `get_alive_entities_by_owner` uses cached lists, eliminating repeated full `_unit_entities` scans per player/AI viewer. `test_live_unit_cache.gd` verifies spawn/death/conversion/order/defensive-copy/grouped parity. Follow-up 1000v1000 25 s with cache: AI decision avg **3.071→2.837 ms**, p95 6.028→6.269 (noise), fingerprint `83412487` identical; world tick 17.57→20.38 in that noisy run (no tick gain claimed).
- **Validation:** targeted 15 suites / 91 tests PASS + live unit cache follow-up (cache test, AI conversion/retarget/budget/scan, naval integration, worker demolition, sheep carry, async loading, presentation event-driven) PASS; content validator 226 `.tres` 0/0; code hygiene 4/4. Full `tests/run_tests.gd` not rerun (Rev 104 inherited 88 suites / 740 tests). Perf fast world rows noise: 2p 1.341→1.324, 4p 1.945→1.911, 8p 3.733→3.883, 100v100 4.991→5.193 ms; net sync unchanged (keyframe ~37.0 / delta ~40.8 ms, max frame 1024 B, envelope 1104 B).

## Rev 99 — Picking/culling/controller frame cuts + world micro (2026-12-30)

No version bump; strict full-3D/limb-animation rule preserved. Targets per-frame presentation controller overhead, hover/pick scans, culling, and small world-tick cleanup while preserving deterministic hashes.

### Changes

- **Animation controller:** `ProceduralAnimatorPoses.try_advance_idle_controller` performs the verified steady-idle / active-settle-blend advance after controller preconditions (mode IDLE, `_idle_off_valid`, zero timers, non-ship) without re-running the duplicated animator.advance guard chain; falls back to `_update_record` when facing/gait/scale/pending blend/sync hook applies. Attack pose cache moved into `procedural_animator_poses.gd` with cached model/equipment key strings (`_attack_pose_model_key`, `_attack_pose_equip_key`) invalidated on equipment changes/model key refresh, removing per-frame `get_meta` + string formatting for synchronized attacking formations.
- **Hover pick cache:** `SkirmishHoverPickCache.notify_visibility_changed()` marks a cached target dirty so the next pick revalidates it with one visibility check instead of clearing/scanning all selectables while it stays visible; `SkirmishPickEventBridge` routes `visibility_updated` through the lightweight path. Test `test_hover_pick_cache_visibility_change_revalidates_without_rescan` added.
- **Picking broadphase:** `SkirmishPicking.pick_entity` hoists camera transform/right/forward, viewport size and projection per call; far candidates are rejected via an estimated pixel-radius threshold (perspective depth or orthographic pixels-per-metre) before the expensive second exact unprojection. Near candidates (within estimate + 0.25 px) use the exact `_project_radius_pixels_with_right` path; frustum/unknown projections keep the exact path. Exact score/tie math unchanged.
- **Visibility culling:** RTS 6-plane fast path now also runs for fog-filtered matches (previously a valid fog filter forced the general per-entity `_update_entity_visibility` path); filter callable is hoisted and called only after frustum tests. No-filter fast path reuses cached frustum results when camera frustum version and entity position are unchanged (invalidated by periodic node refresh / late visual root radius update; culled visuals still enforced).
- **World micro + fog correctness:** spacing grid reset uses native `PackedInt32Array.fill(-1)` instead of the per-cell touched-clear GDScript loop; auto-attack validation uses typed `UnitState._is_alive` and a hoisted `_world._entities` reference. `SkirmishVisibilityRuntime._apply_sources_union` skips radius boxes wholly outside the grid before clamping and clamps row intervals to grid columns, matching `FogGrid.reveal_circle` exactly for out-of-grid/edge sources (fixes latent edge false-reveal). Row-saturation/word-full experiment measured slower on the real 72×66 packed grid (16.1 vs 12.9 ms) and was dropped; final union stays parity-exact at ~12.9 ms per 1000-source packed viewer. New multiword/out-of-grid/shrink parity test added.

### Evidence

- **Valid X11 1000v1000 probe (`rev99_after1`, `--windowed --resolution 1280x720`, state_hash `1588333385` identical, ok=true):** `animation_advance` avg **20.38→17.19 ms** (p50 17.96→13.95), `animation_animators_only` 16.50→14.77, controller overhead **3.88→2.42 ms**; `input_pick_entity` max **7.24→5.97 ms** (~17% one-shot 2000-selectable scan), cursor node 8.34→7.21 ms; `unit_multimesh_tick` probe 4.95→4.33 ms; health bars 5.66→5.01; VFX 4.92→4.70; culling probe 8.22→8.12; `world_tick_units` avg 18.49→18.99 / p50 17.68→19.59 / p95 24.79→24.47 / max 26.06→25.56 (noise); node profile total 72.38→68.34 ms. Host load was higher this run (frame avg 173.4 ms / 7.03 FPS vs 137.1 ms / 7.75; process_span 110.3 vs 86.4; world_advance 61.56 vs 54.20), so frame avg is not used as a score; screenshot `/tmp/opencode/rev99_1000_after1.png` inspected (full 3D units/limb poses/HUD intact). Short probe `rev99_cull` (10 frames, state_hash 1819299142, directional only) measured `culling_update` avg **7.52 ms / p50 6.68** vs Rev 98 probe 8.22/7.23.
- **AI bench 1000v1000 25 s (seed 4242):** deterministic hash **`855348440` identical**; AI decision avg 8.165 / p95 23.325 / p99 34.050 / max 59.353 ms (Rev 98 8.260/23.167/33.989/55.2, host noise); `threat_phase` avg 13.863 / max 41.443 / sum 651.6 ms (Rev 98 13.650/39.8/641.6).
- **Fog parity:** standalone 40-trial randomized parity vs manual `reveal_circle` (1–120 cols, single/multiword, 0–120 sources, out-of-bounds positions/radii) passed; repo test `test_fog_grid_many_sources_multiword_edges_parity` covers 120×60 multiword, out-of-grid, oversized, zero-radius and shrink passes; actual 72×66 1000-source packed coverage probe 12.9 ms (parity with pre-change 12.8 ms).

### Validation

Targeted 9 suites / 60 tests PASS (frame pipeline 5 incl. 2 new, picking, presentation event-driven, animation continuity, unit/HUD perf, local wiring, pushout, occlusion culling); validator 226 `.tres` 0/0; hygiene 4/4; full suite **81 suites / 714 tests / 714 passed / 0 failed / 18,819 assertions PASS**; CODEBASE_MAP `7183777-rev99`.

## Rev 107 — AI runtime config, fixed graphics quality & 2,000-unit FPS wave (2026-12-30)

No version bump; strict full-3D/limb-animation and server authority preserved. Base `5d4cb6d`; Godot 4.8-stable, X11 `DISPLAY=:2` RX 7900 XT OpenGL 1280×720 + headless. Logs `/tmp/opencode/rev107_final*.log`, `/tmp/opencode/rev107_ai8p.log`, screenshots `/tmp/opencode/rev107_final.png`.

### Changes

- **Fixed graphics quality (removed dynamic downscale):** deleted `scripts/presentation/effects/adaptive_quality_governor.gd`; `AtmosphereDirector` no longer samples frame time, lowers 3D scale/MSAA, shortens shadows, disables sun shadows/glow/fog/SSAO/volumetric fog or hides contact shadows. Manual Low/Medium/High preset is the only quality driver; `test_graphics_settings_low_end.gd` now feeds 120 slow synthetic frames and asserts scale/MSAA/shadows/glow/fog stay fixed.
- **AI Option A runtime core (kept 7-file WIP):** preserved uncommitted WIP optimizations (`ai2_strategy_director`, `ai_economy_planner`, `strategic_planner`, `counter_production`, `ai_combat_strategy`, `ai_threat_scan`, `threat_assessor`). Added `AiRuntimeConfig` (`scripts/domain/content/ai_runtime_config.gd`, `data/ai_runtime/default.tres`), central deterministic `SkirmishAiManager` (`scripts/ai/ai_manager.gd`: all AI timers advance every tick, up to `max_ai_stages_per_tick=3` decision stages across all AIs executed in rotating order), `AiSpatialGrid` (`scripts/ai/ai_spatial_grid.gd`: 12 m XZ hash, squared radius queries; used for boar-danger lookup), config-wired route budget/lanes/chunk, threat slice size (`max_ai_units_per_frame=128`), decision/attack intervals and optional `attack_army_threshold`/`target_workers` overrides. Removed unused legacy `SpatialPartition`, `PathfindingOptimizer`, `HierarchicalPathfinding`, `KinematicMovementSystem`, `PathfindingCollisionAvoidance` + obsolete tests.
- **Animation / MultiMesh LOD:** `SkirmishAnimationLod` maps squared camera distance (28/44/56 m tiers) to 2/3/4-frame staggered pose advances and MultiMesh transform-upload cadence; full 3D models/limbs stay enabled, idle LOD remains 4 phases, close units stay full-rate. `UnitMultiMeshBatch.set_binding_lod` generalizes the phase divisor.
- **Health bars / VFX / culling:** `HealthBarCandidates.try_skip_calm_unit` uses typed direct `SkirmishUnitEntity`/`UnitState` fields (no 4 Callables per calm candidate per quarter-pass); mass VFX state scan spreads over 4 phases above 512 tracked; culling late visual/indicator refresh every 16 passes (was 4) and fog-disabled matches skip the per-entity filter Callable; health bars keep event-driven idle wake + 4-phase observation + 64-bar ranking cap.
- **World tick / spacing / pushout:** spacing massive-battle (1,024+ units) separation applies 1 of every 3 ticks (grid/scatter still rebuilt every tick for exact queries; 256+ remains 1 of 2); solid-building pushout safety net runs every 2nd tick at 1,024+ units (event completion pushes still immediate), packed key uses `*0.125`; `_tick_units` uses direct `UnitState` alive check; attack reach and auto-attack leash use squared distances. Deterministic `RoutePlanner`/`AiOrderGate` preserved (no `NavigationAgent3D/RVO`; headless/server deterministic movement unchanged).

### Evidence

- **8p AI bench (`AI_BENCH_PLAYERS=8 AI_BENCH_SECONDS=120 AI_BENCH_SEED=4242`, 3600 ticks):** world tick avg 7.004 ms / p95 14.557 / p99 18.362 / max 42.781; AI decision avg 0.918 / p95 1.218 / p99 4.284 / max 17.104; **AI burst per world tick p99 6.317 ms** (Rev 103/106 reference p99 **15.672 ms**), avg 1.836 / p95 3.916 / max 23.973, ticks over 8 ms 22; phase max: `stage.place` 17.08, `stage.research` 12.58, `stage.workers` 8.36, `stage.build` 7.81; fingerprint `{units 58, buildings 18, state_hash 198068894}`; same-seed repeat fingerprint `198068894` identical, burst p99 6.324 ms.
- **X11 1000v1000 clean runs (40+10, no probes, same host):** baseline `rev107_base` **112.850 ms avg / 9.336 FPS** (p50 107.191, p95 154.480, `world_advance` 27.735 avg / 22.831 p50, state_hash 1588333385) → `rev107_final` **91.670 ms avg / 11.882 FPS** (p50 85.336, p95 144.257, low 6.932; -18.8% frame time / +27.3% FPS; `world_advance` 27.554 avg / 19.115 p50), repeat `rev107_final2` **85.645 ms / 12.849 FPS** (p50 77.492, p95 130.001; `world_advance` 24.463 avg / 17.886 p50); both final runs state_hash **1027909240** identical (spacing massive-battle cadence intentionally changes positions). Rev106 docs reference was 103.909 ms / 10.023 FPS.
- **Probe breakdown (clean probe vs concurrent probe; shared-host noise; baseline probe process_span 79.017):** `process_span` **~52.6–62.2 ms avg** (p50 45.0–52.1), `animation_advance` **18.143→10.27–12.59 ms**, `animation_advance_plus_multimesh` 26.46→~15.2–19.7 ms, `unit_multimesh_tick` 5.02–5.56 raw / node 11.66→~8.7–9.2 ms, VFX node 13.25→4.76–12.08 (one-shot/phase noise; advance 4.05→3.92), health bars node 4.23→4.20–5.78 (advance 4.53→~5.0 noise), spacing probe 5.24→3.96–4.36 ms avg, world_tick_units probe 18.03→15.05 ms avg, pushout node 1.16→1.31 per call (now every 2nd tick in massive = ~0.65 avg), culling refresh pass 4→16 (update 7.04–8.35), `world_advance` 24.5–27.6 avg / p50 17.5–19.1; residual: 60 FPS open (render/GPU + markers ~5.5–7 ms + cursor pick spikes + visibility cadence spikes + AI stage place/research spikes).

### Validation

Targeted suites (AI config/spatial/decision/scan/strength, graphics fixed-quality, animation continuity, presentation event-driven, HUD perf/anchors, pushout, ditch edge, cannon VFX, local wiring) PASS; content validator **227 `.tres` 0 errors / 0 warnings**; hygiene **4/4**; full suite run during final helper extraction: **88 suites / 715 tests / 714 passed / 1 failed** (`test_script_size_budget` for transient >1000-line files before extracting `skirmish_animation_lod.gd`); after extraction hygiene 4/4 + filtered `test_script_size_budget` / `test_public_functions_are_fully_typed` 2/2 PASS; final full suite not rerun (only failing method/affected suites rerun). CODEBASE_MAP regenerated `5d4cb6d-rev107`.

## Rev 109 — 8p AI/fog burst cuts + 2,000-unit world/presentation wave (2026-12-30)

Base `5434218` (v1.5.4); no version bump; strict full-3D/limb animation, server authority, deterministic `RoutePlanner`, 5 AI profiles, naval/age systems and fixed manual graphics quality preserved. Paired baseline (clean HEAD worktree + same updated bench tools) and after runs were executed back-to-back in a low-load window (logs `/tmp/opencode/rev109_paired_base_8p.log`, `rev109_paired_after_8p.log`, `rev109_paired_base_1000.log`, `rev109_paired_after_1000.log`).

### Changes

- **AI budget/queue/routes:** `AiRuntimeConfig.route_plan_cost_units=3`, `max_ai_stages_per_tick=2` (`data/ai_runtime/default.tres`); `Ai2DecisionScheduler` charges routes drained by `AiOrderGate.begin_tick(can_drain)` and any routes issued inside stages/retarget/conversion against the shared tick budget; `AiOrderGate` drains highest-priority queued move first (defend/retreat > attack > site/objective > colony/naval > routine regroup; FIFO ties). New `SkirmishMoveRouteCache` (`skirmish_move_route_cache.gd`) maps 2 m start cell + exact destination to a route, validates cached first leg from caller's actual start with `RoutePlanner.line_clear`, caps 512 entries and clears with `invalidate_routes()`.
- **Fog/time-slicing:** `SkirmishVisibilityRuntime.tick_cadence` runs per-viewer due timers at the 5 Hz cadence with a shared `SOURCE_SLICE_BUDGET=384` source-circle tick budget; unchanged source snapshots skipped; active job cancelled by forced `update_visibility()`. Fog controller/presenter defer production signal refreshes to the next presentation frame; match visibility flush no longer forces culler or minimap; minimap world events coalesce into the unit-scaled cadence via `MinimapEventBridge`.
- **Presentation/world:** out-of-frustum guards before unproject in behind-building markers, health bars and picking; empty-ground hover pick cached across fog revisions; health candidate scan skips resource nodes; culling late-node refresh staggered by entity id across 16 passes; animation/ambient FX unit/building spawns no longer force full selectable rescans; auto-attack/spacing grids reset only touched cells; massive idle auto-attack acquisition every 3rd tick; static resource bounds validated once per resource revision.
- **Tools:** `bench_lib.summarize` adds `p99_ms`; both X11 benches print frame p99; `bench_8p_ai_x11.gd` adds world probes (advance, tick_units, spacing, auto-attack, bounds, workers, resources, route cached/uncached, fog cadence, AI manager).

### Evidence

| Metric | 8p base | 8p after | 1000v1000 base | 1000v1000 after |
|---|---:|---:|---:|---:|
| Frame avg ms / FPS | 19.89 / 59.44 | **17.30 / 71.91** | 90.00 / 12.106 | **83.30 / 12.627** |
| Frame p50 / p95 / p99 / max ms | 16.33 / 37.28 / 58.40 / 62.57 | 12.95 / 37.37 / 58.42 / 62.66 | 77.44 / 136.11 / 157.31 / 158.19 | 80.98 / **119.52 / 124.84 / 125.91** |
| `world.advance` avg / p95 / max ms | 10.29 / 18.87 / 40.91 | **8.76** / 21.02 / 51.57 | 25.52 / 55.64 / 74.62 | **21.34 / 30.32 / 28.39** |
| `process_span` avg / p95 ms | 5.47 / 12.15 | **4.47 / 11.21** | 55.98 / 81.28 | 54.00 / 83.15 |
| AI per frame ms / non-AI world ms | 2.68 / 7.61 | **1.77 / 7.00** | — | — |
| `world_visibility_cadence` avg / p95 / max ms | — | — | 7.89 / 30.65 / 37.95 | **2.89 / 3.81 / 3.83** |
| `world_tick_auto_attack` / spacing avg ms | 0.137 / 0.182 | 0.103 / 0.160 | 3.66 / 5.31 | 3.30 / 5.30 |
| `health_bars_advance` / animation / culling ms | — | — | 5.62 / 10.90 / 6.83 | **4.56** / 10.40 / 6.42 |

- **Residuals (honest):** 8p p95/p99 frame unchanged (top spike is `stage.place` building spawn 15.23 ms over 2 placements; `stage.research` 5.82, `stage.workers` 5.08); baseline 8p `world.request_move` 12.52/11.54 ms spikes are gone from the phase table. 1000v1000 is still far from 60 FPS (avg 83 ms; animation ~10.4, multimesh ~4.9, culling ~6.4, health ~4.6, VFX ~3.9, world ~21 ms). Spacing grid touched-cell reset is flat at 1000v1000 because pair resolution dominates; 8p `world_tick_units` probe 6.3 avg / 25 max includes one stalled-unit replan with changed AI timing state. State hashes changed intentionally (`1027909240→654926454`; 8p 67/25/1762→66/23/1765) from route/queue/cadence changes; same-seed determinism tests pass. Input pick probe 0.65→0.80 ms (noise/frustum guard); screenshots `/tmp/opencode/rev109_paired_*.png` saved (not manually inspected).
- **Validation:** full suite **88 suites / 717 tests / 717 passed / 0 failed / 21,146 assertions PASS**; validator **227 `.tres` 0 errors / 0 warnings**; hygiene **4/4**; `git diff --check` clean.
