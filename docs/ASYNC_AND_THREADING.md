# Async Jobs, Threads & Freeze Prevention Strategy

This document is the working strategy for removing main-thread freezes/hitches in Wars of Zurna without weakening server authority, deterministic simulation, or strict full-3D/limb-animation fidelity. It records the rules, current implementation, measurements, and the ordered roadmap for the remaining heavy work.

## 1. Goals and non-negotiable rules

- **No visible freeze:** loading screens must keep animating and input/responsiveness must not stall for seconds while maps, terrain, navigation or world setup are built.
- **Server authority and determinism untouched:** authoritative gameplay remains single-threaded in `SkirmishWorld.advance()`/physics ticks. Worker threads only compute pure data for the main thread to validate and commit in deterministic order. Never mutate `SkirmishWorld`, `Node3D`, `SceneTree`, `RenderingServer`, `PhysicsServer`, `Input` or autoloads from a worker.
- **Strict 3D/limb animation rule:** no 2D/billboard/impostor or animation-disabling shortcuts; threading must not change visual model/pose output.
- **Web single-threaded fallback:** `export_presets.cfg` ships Web with `variant/thread_support=false`; jobs fall back to a deferred main-thread execution path so Web builds never call unavailable threads. Web still needs cooperative time-slicing for long work.
- **Safe teardown:** every worker thread is joined by `wait()`/`cancel()` or on object destruction; scene transitions/cancel never leave orphan workers touching freed resources.
- **Measured work only:** optimize/profile the actual main-thread stall; report deterministic parity and before/after frame-gap evidence.

## 2. Freeze taxonomy and tool choice

| Work type | Tool | Why |
|---|---|---|
| Pure CPU computation returning plain data/resources (map generation, terrain mesh arrays/collision faces, pure solvers) | `AsyncJob` worker `Thread` | Main loop keeps painting; result validated/committed on main thread |
| Engine-owned background work (navigation mesh bake) | `NavigationRegion3D.bake_navigation_mesh(true)` + `bake_finished` | NavigationServer bakes on its own thread; main awaits signal across frames |
| Node/scene-tree mutation that cannot leave main thread (spawning world entities, mesh/node creation) | Cooperative time-slicing (`await process_frame` when a ~8 ms budget expires) | Preserves node/API safety and spawn order while bounding per-frame work |
| Tiny periodic UI/presentation scans | Existing event-driven/staggered cadences and incremental caches | Avoids creating threads for micro-work |
| Single-threaded Web / no-threads build | Deferred main-thread job path + cooperative chunking | `Thread` is unavailable; loading overlay paints first, then work runs in slices |

## 3. `AsyncJob` contract (`scripts/infrastructure/async_job.gd`)

`AsyncJob` is a typed `RefCounted` one-shot job runner with a main-thread polling API:

```gdscript
var job := AsyncJob.new()
if job.start(Callable(self, "_compute_pure"), "label"):
    while not job.poll():
        if not is_instance_valid(owner) or not owner.is_inside_tree():
            job.cancel()
            return
        await get_tree().process_frame
    var result: Variant = job.get_result()   # validate type/result before commit
```

- `start(callable, label)` starts a worker `Thread` when `threads_supported()` (`OS.has_feature("threads") and not OS.has_feature("web")`) is true; otherwise it sets a pending fallback that executes on the first `poll()` (so the loading UI paints at least one frame first).
- `poll()` never blocks; returns `true` once `COMPLETED` or `CANCELLED`. `wait()` joins synchronously and returns the result. `cancel()` joins any running worker and discards the result. `get_elapsed_ms()`/`used_thread()`/`get_label()` provide diagnostics.
- `_notification(NOTIFICATION_PREDELETE)` defensively joins a leaked worker.
- `completed(result)` signal emits once on completion.
- Worker callables must be pure and read-only over inputs. Do not share mutable static caches concurrently: `MapGenerator`/`MapResourceLayout` still use bounded static caches, so run **one map-generation job at a time**; UI reads completed definitions after the job finishes. Add snapshot copies before parallelizing more jobs.
- Test hook `AsyncJob.set_force_main_thread_for_tests(true)` forces the Web-style deferred fallback path in headless tests.

## 4. Applied wave (Rev 101, 1.5.1 post-release)

### 4.1 Staged local match loading

- **Map generation (`match3_lifecycle.stage_build_map_staged`):** `MapGenerator.generate_for_match(...)` runs in `AsyncJob` off the main thread while `LoadingScreen` animates; the result is type-checked as `MapDefinition`, with a synchronous fallback if the job fails. Deterministic seed/inputs unchanged (`MapPreparedCache.key_for` identical between sync/worker).
- **Terrain mesh + collision faces (`ValleyTerrainMesh`):** split pure `build_visual_arrays()` and pure `build_collision_faces()` from main-thread `ArrayMesh`/`CollisionShape3D` creation; `build_terrain_staged()` computes arrays/faces on a worker and creates `TerrainBody`/`TerrainMesh`/`TerrainCollision` on the main thread (exact same nodes/arrays as sync `build_visual_mesh`). Falls back synchronously if needed.
- **Navigation bake (`TestValleyMap._bake_navigation_async`):** staged load uses `NavigationRegion3D.bake_navigation_mesh(true)` and awaits `bake_finished` across frames (with mountain polygon stripping/validation after completion); sync `_bake_navigation()` remains for immediate paths/tests.
- **Resource-node spawning (`SkirmishWorld.start_match_staged`):** `start_match` split into `_begin_start_match()` / resource layout spawn / `_finish_start_match()` without behavior change. The staged variant pauses physics processing, spawns layout entries with an ~8 ms per-frame budget (progress callback every ~10%), then runs the finish phase atomically and restores physics processing. Spawn order/entities/positions are identical to sync `start_match()`.
- **Held across frames:** map build steps already yielded between stages; presentation setup stages remain staged.

### 4.2 Measured evidence (headless probe, 4-player `riverlands` seed 4242)

| Phase before Rev 101 | Before | After Rev 101 |
|---|---:|---:|
| `MapGenerator.generate_for_match` (map stage) | 1123 ms single main-thread block (black_forest 4p first call 12.3 s sync) | 309 frames / 2123 ms wall, **max main-thread gap 6.9 ms** (`Shaping the land…`) |
| Terrain visual+collision build | 343+383 ms pure compute in one 780 ms frame | 104 frames / 773 ms wall, **max gap 6.9 ms**; main-thread mesh/shape upload ~62 ms gap |
| Navigation bake | synchronous bake inside terrain/load frame | 25 frames / 162 ms, **max gap 10.2 ms** (`bake_navigation_mesh(true)`) |
| `SkirmishWorld.start_match` resource spawn | 1590 ms single frame (resource layout 1332 ms) | 138 frames / 1964 ms, ~8 ms budget chunks; finish/prewarm/setup hiccups remain |
| Whole staged load max single-frame gap | **1751.5 ms** | **649.4 ms** (remaining largest: first fog-of-war configure ~669 ms stage; next slice) |

Determinism/parity: worker map key `4289475639` == sync; staged world start matches sync unit/resource/building ids, owners, types, amounts and positions exactly (probe + `test_async_loading_paths.gd`); staged map has `1077` nav polygons, `16` starting units, `1014` resource nodes. Tests: `test_async_job.gd` (4) + `test_async_loading_paths.gd` (1) PASS; full suite **83 suites / 719 tests / 719 passed / 0 failed / 18,867 assertions PASS**; validator 226 `.tres` 0/0; hygiene 4/4.

## 5. Remaining freeze/hitch inventory & roadmap

Ordered by measured/expected impact; each item must keep deterministic parity and be verified by the same max-gap + parity probes.

| Priority | Item | Current cost | Proposed strategy |
|---:|---|---:|---|
| 1 | First `_configure_fog_of_war` on staged load | ~669 ms one frame | Profile `FogVisibilityPresenter`/`FogOfWarController` configure + shader warmup scan; defer non-essential fog mesh/texture build across frames or worker-compute fog textures/arrays + main commit; keep fog grid sync behavior exact |
| 2 | Terrain/view dressing stages (`ValleyMountains.build` 77 ms, `ValleyBackdrop.build` 116 ms, `ValleyGround.apply_to_map` 92 ms, `ValleyWater` polish 87 ms) | 77–116 ms each | Move pure mesh/array builders to `AsyncJob` + main-thread node creation; split remaining node-heavy builders into time-sliced batches |
| 3 | `_setup_menus` + `_finish_start_match` prewarm | ~162 ms + ~115 ms | Time-slice menu/icon construction; prewarm route blockers on a worker from immutable map/blocker snapshot or split into background chunks after match starts (must preserve first-route availability) |
| 4 | Map prepared-cache packing (`_store_prepared_step`, ~48 ms) | ~48 ms | Main-thread only (`PackedScene.pack`); schedule as idle/background frame chunk or defer until post-load idle; cache hit path already avoids rebuilding |
| 5 | Runtime AI/world spikes. Rev 103: threat scan sliced (~8 ms max per slice), decisions staged one per tick, incremental route mask; remaining: single long routes 25-45 ms | periodic | Keep authoritative tick deterministic: time-slice/incrementalize scans on main thread or compute read-only candidate snapshots on worker with next-tick deterministic commit order; never move world mutation to worker; route planning could use budgeted incremental A* / worker candidate evaluation with tick-ordered commit (requires protocol/tests) |
| 6 | Fog coverage union ~12.9 ms/viewer at 1000v1000 | cadence spikes | Pure row-major coverage computation can move to worker from source snapshot; main commits `commit_visibility_coverage` next tick with revision guard/stale cancellation |
| 7 | Presentation heavy passes (animation ~15–21 ms, MultiMesh ~4–12 ms, culling ~7.5 ms, health ~5 ms, VFX ~4.7 ms, minimap ~10.6 ms/1 s) | every frame/cadence | Main-thread SceneTree/MultiMesh writes; optimize data/math/caches, stagger and time-slice; worker only for pure pose/coverage array math if later justified by profiling (respect strict 3D/limb fidelity) |
| 8 | Web single-threaded builds | no `Thread` | Deferred fallback prevents thread errors; add cooperative progress chunking for map generation/terrain arrays (row/tile batches) or Web Worker/WASM thread build if COOP/COEP hosting becomes available |

## 6. Verification checklist for async work

- Add/extend headless tests for: worker result parity with sync, fallback path (`set_force_main_thread_for_tests`), cancel/restart/teardown, staged vs sync world spawn parity.
- Probe staged loading with `LoadingScreen.show_loading()` + match scene: record wall time, frame count, max single-frame gap, map key/nav polygon/unit/resource counts, and compare sync/worker outputs.
- Keep deterministic `state_hash` probes unchanged for any simulation-adjacent change.
- Run targeted suites, content validator, hygiene last, and full suite; update `docs/performance/post_1_3_0_optimization.md` / `KNOWN_LIMITATIONS.md` / `TECHNICAL_DESIGN.md`.
- Never add `print()` to production scripts (use diagnostics/services/probes only).
