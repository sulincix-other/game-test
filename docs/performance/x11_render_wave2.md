# X11 Render Wave 2 — Cross-unit MultiMesh unit instancing (`llvmpipe`)

Presentation-only wave following `docs/performance/bench_100v100_x11.md`.
No simulation, HUD facade, release, project, preset, world or asset files were
modified. No 2D/billboard/impostor/quad replacements, no hidden 3D roots, no
disabled limb/procedural animations, no shadow/fog/quality reductions.

## Environment / command

- Host: AMD Ryzen 9 5900X, Linux, Godot `4.8.stable.official.6b1d9928d`.
- Display: `DISPLAY=:99`, `XAUTHORITY=/tmp/xvfb-run.uXKWpY/Xauthority`, X11
  window `1280x720`, llvmpipe OpenGL 4.6 (Mesa 26.3.1 software rasterizer).
- Preset: Medium, render scale 1.00, MSAA 0, shadows on (65 m), fog/glow on,
  V-Sync off (benchmark harness unchanged apart from additive diagnostics).
- Bench command:
  `DISPLAY=:99 XAUTHORITY=/tmp/xvfb-run.uXKWpY/Xauthority BENCH_FRAMES=60 BENCH_WARMUP=20 BENCH_LABEL=wave2_final_mm timeout 300 /home/a/test/Godot_v4.8-stable_linux.x86_64 --path . --resolution 1280x720 --script res://tools/bench_100v100_x11.gd`
- Same-tree A/B: `UnitModelBatcher.multimesh_enabled=false` (legacy per-unit
  merged meshes, label `wave2_final_legacy`) vs default `true`
  (`wave2_final_mm`). The shared host had concurrent subagent simulation edits;
  both final runs were taken back-to-back on the same tree.

## Measurements

### Short 30/20 comparison (structural counters)

| Metric | Pre-wave `wave2_base` (30f/20w) | Legacy same tree `wave2_ab_legacy` | MultiMesh `wave2_ab_mm` |
|---|---:|---:|---:|
| Avg frame ms | 200.770 | 196.746 | **171.950** |
| FPS avg | 5.056 | 5.147 | **5.907** |
| Render CPU avg ms | 117.320 | 118.171 | **92.485** |
| Draw calls avg / max | 12,424.1 / 13,160 | 12,426.2 / 13,160 | **2,134.6 / 2,392** |
| Primitives avg / max | 551,252 / 577,004 | 551,273 / 577,004 | 562,494 / 588,172 |
| Objects avg / max | 13,124 / 13,827 | 13,128 / 13,827 | **2,841 / 3,078** |
| Visible unit meshes (end) | 5,456 (194 units) | 5,456 (194 units) | **186 markers**; bodies in 269 MultiMeshes |
| Mesh instances (start→end) | 16,849→16,603 | 16,603 | **11,106** |
| Nodes (start→end) | 23,539→23,009 | 23,009 | **16,309** |
| Unique meshes (end) | 2,013 | 2,013 | **1,745** |
| Static memory MB (end) | 352.0 | 353.1 | **327.4** |
| World advance avg ms | 25.810 | 22.343 | 21.351 |

### Final 60/20 same-tree A/B

| Metric | Legacy `wave2_final_legacy` | MultiMesh `wave2_final_mm` | Delta |
|---|---:|---:|---:|
| Frame avg ms | 192.920 | **167.081** | **-13.4%** |
| Frame P50 / P95 ms | 185.808 / 234.981 | **158.681 / 207.999** | -14.6% / -11.5% |
| FPS avg / P50 / P95 | 5.239 / 5.382 / 5.832 | **6.068 / 6.302 / 6.655** | **+15.8%** |
| Low FPS (1000/P95) | 4.256 | **4.808** | +13.0% |
| Render CPU avg ms | 115.509 | **91.364** | **-20.9%** |
| Frame setup CPU avg ms | 2.146 | **0.259** | — |
| `world.advance` avg ms | 22.120 | 21.540 | unchanged (sim) |
| Draw calls avg / max | 11,968.1 / 13,160 | **2,108.6 / 2,392** | **-82.4% avg** |
| Primitives avg / max | 534,830 / 577,004 | 546,066 / 588,642 | +2.1% (see risks) |
| Objects avg / max | 12,670.5 / 13,827 | **2,814.9 / 3,078** | -77.8% |
| Mesh instances start→end | 16,849→16,023 | **10,858→11,064** | -31% end |
| Nodes start→end | 23,539→22,087 | **16,218→16,039** | -27% end |
| Unique meshes (end) | 1,975 | **1,706** | -13.6% |
| Static memory MB (end) | 350.4 | **326.6** | -6.8% |
| Visible units (end) | 175 | 175 | identical |
| MultiMesh stats (end) | 0 groups | 269 groups / 269 active / 4,959 live instances / 7,000 capacity / 175 bindings | — |
| Sim elapsed / hash | 3.633 s / 1713017060 | 3.733 s / 835407433 | wall-clock drift, see note |

Sim hash note: `SkirmishMatch._process` advances match elapsed from real frame
delta, so runs with different frame times land on different tick counts
(3.633 s vs 3.733 s). Earlier 30/20 runs confirm the batching path itself is
sim-neutral: `wave2_base` (pre-batching) and `wave2_ab_mm` both reported
`elapsed_s=2.733 state_hash=1750692073 units=194`; two MultiMesh runs reported
the identical `elapsed_s=2.7 state_hash=1705510255 units=194`. No simulation
code was touched.

### CPU probes (BENCH_CPU_PROBES=1, post-run, before → after)

| Probe | Prior wave (`after_cpu_final`) | Wave 2 (`wave2_final_cpu`) | Note |
|---|---:|---:|---|
| `animation_advance` | 6.49 ms | 6.27 ms | pose writer skips redundant Node3D writes, cached limb list |
| `health_bars_advance` | 4.93 ms | 4.93 ms | unchanged (attempted caching reverted: no gain) |
| `vfx_advance` | 2.27 ms | **1.57 ms** | world reconcile throttled to 0.5 s (spawn/remove signals stay immediate) |
| `culling_update` | 2.89 ms | **2.20 ms** | entity reconcile interval 0.5 s; visibility/frustum pass unchanged |
| `contact_shadow_process` | 2.43 ms | **2.00 ms** | cached unit radius, typed arrays, precomputed flat basis, direct RS writes |
| `match_process` | 1.15 ms | 1.38 ms | shared-host noise |
| `unit_multimesh_tick` (new) | — | 3.78 ms | 5,991 instance transforms written per frame in GDScript/RS |
| `animation_refresh` (new) | — | 1.88 ms | every 0.2 s (~0.31 ms/frame amortized) |
| `world_advance` | 24.50 ms | 20.15 ms | simulation owned elsewhere, unchanged by this wave |

## Changes (owned files only)

- **`scripts/presentation/performance/unit_multimesh_batch.gd`** (new, 577 lines):
  cross-unit MultiMesh manager. Groups instances by `(model key, pivot domain,
  material)`; keeps every real `Node3D` animation pivot (`Arm*`, `Leg*`,
  `Head*`, `Tool*`, `Quad*`, `Rider*`) intact for `ProceduralAnimator`. Every
  frame (processor priority 1000, after animation ticks) composes the model
  root `global_transform` with the live pivot chain transforms and writes the
  world transform into each bucket slot. Hidden/culled/freed units get zero
  transforms / slot recycling; groups keep a dormant MultiMesh for reuse.
  Per-unit albedo differences (team tint, `UnitVariation` tint) are preserved
  via exact per-instance colors: the palette material is duplicated with
  `vertex_color_use_as_albedo=true`, merged geometry carries white vertex
  colors, and instance color = `target_albedo / base_albedo` computed from the
  same cached tinted materials `TeamColorApplier` / `UnitVariation` use.
- **`scripts/presentation/performance/unit_model_batcher.gd`**: after static
  per-domain merging, converts each domain's `StaticBatch` buckets into
  `UnitMultiMeshBatch` registration and removes the per-unit merged proxy
  nodes. Legacy per-unit path stays available via `multimesh_enabled=false`.
  `get_stats()` adds MultiMesh/bucket counters.
- **`scripts/presentation/performance/static_model_batcher.gd`**: optional
  `white_vertex_colors` mode (cached separately) re-emits identical geometry
  arrays with a white `ARRAY_COLOR`; `count_triangles()` accounts for geometry
  held by MultiMesh bindings so triangle-preservation checks still pass.
- **`scripts/presentation/effects/team_color_applier.gd`**: notifies
  `UnitMultiMeshBatch.apply_team_color()` (both model/hero paths), counts
  team-tinted MultiMesh buckets in `get_recolored_mesh_count()`, exposes
  cached `get_tinted_material()`.
- **`scripts/presentation/animation/procedural_animator.gd`** +
  **`procedural_pose_writer.gd`** (new helper, 68 lines): extracted hot pose
  writer; caches limb list/slot names, skips redundant position/rotation/scale
  assignments, same pose math. Animator 999→988 lines.
- **`scripts/presentation/animation/battlefield_vfx_controller.gd`**:
  periodic world reconcile throttled to 0.5 s; `entity_spawned` /
  `entity_removed` signals still update tracking immediately.
- **`scripts/presentation/performance/visibility_culling_controller.gd`**:
  selectable reconcile safety scan throttled to 0.5 s (signals + initial
  configure still track immediately); frustum/visibility updates unchanged.
  997→995 lines.
- **`scripts/presentation/effects/contact_shadow_field.gd`**: cached unit
  radii, parallel typed arrays instead of per-refresh dictionaries,
  precomputed flat basis, direct `RenderingServer` MultiMesh writes. Identical
  blob transforms (verified basis equality).
- **`tools/bench_100v100_x11.gd`**: additive diagnostics only
  (`X11_BENCH_BATCH` counters, `unit_multimesh_tick`, `animation_refresh` CPU
  probes). No framing/resolution/frames/preset changes.

## Visual validation

- **Deterministic side-by-side pixel test** (`/tmp/opencode/mm_visual_check.gd`,
  640×480 X11, 8 models incl. heroes/unit types, both teams, variation seeds,
  posed animators, directional shadows): off vs on diff
  **mean 0.057/255**, 99.965% pixels within 8/255, max 127 on 109 pixels
  (0.035%, thin-edge subpixel/rounding). Images visually identical:
  `/tmp/opencode/mm_visual_mm_off.png`, `/tmp/opencode/mm_visual_mm_on.png`.
- **Strict X11 animation probe** (`/tmp/opencode/visual_anim_probe.gd`):
  `ANIM_PROBE checked=4 limbs_total=16 pose_changed=true hidden_meta=0
  impostor=false unit_meshes=8 shot_err=0` exit 0. `unit_meshes` is 8 because
  body geometry renders through shared 3D `MultiMeshInstance3D` buckets instead
  of per-unit `MeshInstance3D` proxies; team discs/emblems/selection indicators
  remain per-unit meshes and all 16 limb pivots are still real nodes.
- **Old batching validator** (`/tmp/opencode/validate_x11_opt.gd`):
  `X11_OPT_VALIDATE PASS` (mesh cache, triangle preservation incl. MultiMesh
  accounting, pivots kept, team color applies, variation applies).
- **Bench screenshots inspected** (1280×720, framing/HUD/fog/shadows/models/
  projectiles intact):
  - Before (60/20 legacy): `/tmp/opencode/bench_100v100_x11_wave2_final_legacy.png`
  - After (60/20 MultiMesh): `/tmp/opencode/bench_100v100_x11_wave2_final_mm.png`
  - Pre-wave original: `/tmp/opencode/bench_100v100_x11_wave2_base.png`
  - Raw A/B pixel diff: mean 1.566/255, 2.31% pixels >24 — expected because
    real-time match elapsed differs (3.633 s vs 3.733 s), so units stand in
    slightly different poses/positions; no visual-style difference observed.
- **Validation checks run**:
  - `timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tools/run_content_validation.gd`
    → `RESULT: PASSED (0 error(s), 0 warning(s))`, exit 0.
  - `SUITES="res://tests/unit/test_code_hygiene.gd" timeout 180 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tests/run_suites.gd`
    → 4 tests, 0 failed, exit 0.
  - `git diff --check` on owned files → clean.
  - Class cache refresh (`--editor --quit`) exit 0.
  - Not run: full 60-test suite / exports (per instruction to avoid heavy
    suites); concurrent simulation edits by other agents were present in the
    worktree and left untouched.

## Remaining blockers toward 60 FPS (honest)

- llvmpipe is still the dominant cost: ~91 ms render CPU / ~167 ms wall per
  frame (~6.1 FPS). After batching, remaining render work is rasterization, not
  draw-call overhead: 2D HUD ≈ 12 ms render CPU (985 canvas draws, outside
  ownership except minimap), directional shadows ≈ 24 ms (same shadow quality,
  ~208k primitives / ~588 draws), main 3D pass ≈ 50 ms (unchanged 3D geometry,
  ~354k primitives incl. ~1,200 draws), plus `world.advance` ≈ 20 ms and
  presentation CPU ≈ 18 ms (health bars 4.9, animation 6.3, MultiMesh tick 3.8,
  culling 2.2, contact shadows 2.0, VFX 1.6).
- Reaching 60 FPS (16.6 ms) on this software rasterizer with full 3D geometry,
  shadows, fog and 200 units is not achievable through draw-call batching alone;
  it needs hardware GPU measurement and/or further HUD/static-world batching
  and shadow/raster budget work outside this ownership (no quality reduction
  was attempted).
- Singleton/per-unit-type fragmentation: 208 units produce 269 active
  MultiMesh groups because hero/worker/militia types each own their buckets;
  mass armies share buckets (e.g. 5 clash types → 146 groups for 200 units).
- Primitive count is ~2.1% higher than legacy in the same window: per-unit
  meshes are shadow/frustum culled individually while each shared bucket has a
  cluster-wide AABB; per-instance geometry/triangles are identical (validator
  checks preserved triangle counts; screenshots/shadows unchanged).
- `unit_multimesh_tick` costs ~3.8 ms/frame in GDScript for 5,991 instance
  writes; moving the transform sync into engine code or a compute path would
  recover a few ms.
- Unit team base discs/emblems remain individual `MeshInstance3D` (~194 draws);
  batching them across units is a possible follow-up.
