# Post-1.3.0 large-battle optimization (Rev 90, 2026-12-29)

Follow-up wave after the 1.3.0 release, targeting 1000v1000 (2000 units) and denser crowds plus worst-hardware play. Full 3D models and limb/pose animations remain enabled at every quality/adaptive level (no 2D/billboard/static-impostor/animation-disabling shortcuts). No version bump in this wave.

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
