# WebGL Export Benchmark & Optimization Report

**Date:** 2026-12-29
**Scope:** Real export from `tools/export_web.sh` (preset `Web`, single-threaded,
`variant/thread_support=false` unchanged), measured in headless Chromium with
SwiftShader WebGL2 at 1600x900.
**Environment:** Godot `4.8.stable.official.6b1d9928d`
(`/home/a/test/Godot_v4.8-stable_linux.x86_64`), ungoogled Chromium 127
(`/usr/bin/ungoogled-chromium`), flags
`--headless=new --no-sandbox --disable-gpu-sandbox --use-gl=angle --use-angle=swiftshader --enable-unsafe-swiftshader --disable-dev-shm-usage --mute-audio`.
Console reports `WebGL 2.0 (OpenGL ES 3.0 Chromium)` / `WebKit WebGL`
(software SwiftShader rasterizer; **no hardware-GPU FPS claims**).

> **Worktree note:** the repository had concurrent uncommitted work from other
> agents (e.g. `skirmish_world.gd`, `skirmish_hud.gd`, `skirmish_match.gd`,
> `world3_*`/`hud3_*`/`match3_*` splits). Both baseline and optimized web
> exports were built from this shared worktree at different times, so
> load/boot deltas include normal host/worktree noise; the preset/FPS delta is
> directly verified via the `window.__zurnaProbe` quality/render-scale fields
> and the unchanged Medium run. No unrelated files were edited by this task.

## Repeatable benchmark tool

`tools/webgl_bench.py` (Python 3 stdlib only, no third-party packages):

- Serves the export directory over localhost with WebGL-friendly headers/MIME
  types (`application/wasm`, COOP/COEP/CORP, no-store).
- Launches Chromium headless with SwiftShader WebGL2 and attaches over a
  minimal RFC 6455 WebSocket + CDP client implemented in stdlib.
- Captures raw `console.*`, `Runtime.exceptionThrown`, `Log.entryAdded`,
  `Network.responseReceived/loadingFinished/loadingFailed`, and
  `Performance.getMetrics`; computes rAF FPS/frame-time/long-task metrics.
- Detects menu paint with downscaled screenshot polling (warm-gold UI pixel
  ratio avoids full-resolution PNG decodes); new builds additionally expose
  `window.__zurnaProbe` boot/loading milestones and are detected exactly via
  `loadingFinishAtMs >= loadingStartAtMs` (pixel fallback remains for older
  exports).
- Writes `result.json`, `menu.png`, `skirmish_ready.png`, `final.png`,
  `after_quality_choice.png` (when used), `browser.log`; prints a summary and
  exits non-zero on harness failures, JS exceptions, unclassified console
  errors, network failures, or missing menu/load readiness. Godot
  `push_warning()` blocks sent through `printErr` (`WARNING:` plus same-timestamp
  continuation lines) are recorded separately as
  `godot_console_warnings` / `godot_warning_blocks` and do not mask real
  JS/WASM/WebGL/script errors.

### Exact commands

```bash
# Fresh export (also refreshes import/class cache)
timeout 900 bash tools/export_web.sh

# Main menu boot + FPS + screenshot
timeout 120 python3 tools/webgl_bench.py --label final_menu \
  --out /tmp/opencode/webgl_bench/final_menu --fps-seconds 3 --boot-timeout 120

# Main menu -> Skirmish vs AI -> Start Skirmish (probe-detected load + FPS)
timeout 300 python3 tools/webgl_bench.py --label final_skirmish_low \
  --scenario skirmish --out /tmp/opencode/webgl_bench/final_skirmish_low \
  --fps-seconds 5 --boot-timeout 120

# Same skirmish flow after selecting Medium in Settings (persisted UI choice)
timeout 300 python3 tools/webgl_bench.py --label final_skirmish_medium \
  --scenario skirmish --quality-choice medium \
  --out /tmp/opencode/webgl_bench/final_skirmish_medium \
  --fps-seconds 4 --boot-timeout 120
```

Baseline was measured with the same tool before the changes
(`/tmp/opencode/webgl_bench/baseline`, `.../baseline_skirmish_scn`), using the
pixel classifier because that export predates the debug probe. `--quality-choice`
clicks the 1600x900 Settings overlay controls (coordinates scale with
`--width/--height`); the skirmish flow clicks `Skirmish vs AI` (800,655) then
`Start Skirmish` (1477,855).

## Baseline (before changes)

Fresh export from shared worktree at commit `891aa86` + existing WIP:
`index.html 5,444 B`, `index.js 282,807 B`, `index.wasm 32,012,415 B`,
`index.pck 13,138,256 B`, directory total 45,505,425 B (43.40 MiB),
`WarsOfZurna-web.zip 21,492,060 B` (20.50 MiB).

| Metric | Baseline result |
|---|---|
| Menu: HTML status overlay hidden | ~253–275 ms perf |
| Menu: ready-to-menu (external screenshot poll) | 3,035–3,062 ms wall (perf 3,574–3,636 ms; 4 runs) |
| Main menu FPS (1600x900, 2D, SwiftShader) | 13.00–13.68 FPS (avg frame 73–77 ms, p95 83 ms) |
| Default quality on Web first run | Medium (render scale 1.0, shadows on) |
| Skirmish load after Start click | 25,375 ms wall (screenshot/pixel detection) |
| Skirmish FPS (Medium, 1600x900) | 1.96 FPS (8 frames / 4.0 s, avg frame 509.5 ms, p95 516.6 ms) |
| Console/JS/WebGL/script/network errors | 0 |

Baseline screenshots inspected: `/tmp/opencode/webgl_bench/baseline/final.png`
(main menu), `/tmp/opencode/webgl_bench/baseline_skirmish2/final.png`
(Medium skirmish, full 3D valley/models/shadows/fog).

## Changes (owned files only)

1. **`scripts/infrastructure/game_settings.gd`**
   - Added `GRAPHICS_QUALITY_WEB_DEFAULT = LOW`,
     `get_recommended_graphics_quality()` and pure
     `compute_recommended_graphics_quality(is_web, is_mobile)`: Web / mobile
     capabilities recommend Low; desktop keeps Medium.
   - `load_settings()` applies the recommended preset only when no
     `graphics_quality` key was saved in `settings.cfg`. Manual Low/Medium/High
     choices always win; no file write side effect on load.
2. **`scripts/infrastructure/graphics_settings_applier.gd`**
   - Added `apply_startup_defaults()`: resolves active preset, applies shadow
     atlas size/filter, root viewport MSAA 3D and 3D render scale, and mirrors
     MSAA/scale into runtime ProjectSettings before the first 3D frame.
3. **`scripts/presentation/ui/loading_screen.gd`**
   - Loading overlay UI is built lazily on first `show_loading()` instead of
     autoload `_ready()`, removing loading-card/theme construction from
     main-menu boot.
   - Non-headless startup calls `GameSettings.ensure_loaded()` +
     `GraphicsSettingsApplier.apply_startup_defaults()` so Web default Low
     (0.75 render scale, MSAA off, shadows off, shadow atlas 2048) is active
     before the first 3D frame; headless dedicated-server path unchanged.
   - Starts/scans/finishes `ShaderWarmupService` around loading
     (`show_loading` / `set_stage` / `finish_loading`) and emits read-only
     `WebglDebugProbe` milestones (quality, loading start/stage/finish, warmup
     stats).
4. **`scripts/presentation/performance/shader_warmup_service.gd`** (new, 342 lines)
   - Presentation-only loading-phase shader/material warmup: isolated hidden
     8x8 `SubViewport` with own `World3D`, camera/light, 4 small quads +
     1 instanced quad; warms at most 4 materials per frame with a 2.5 ms budget.
   - Deduplicates by compiled-variant signature (ShaderMaterial → shader id;
     BaseMaterial3D → shading/transparency/emission/billboard/vertex-color/cull
     flags) so repeated palette instances do not bloat the queue.
   - Catalog warms known custom shaders (`vfx_particle`, `contact_shadow`,
     `puddle_water`, `fog_of_war_overlay`), shared water material and
     representative opaque/emissive palette materials before incrementally
     scanning active scene meshes/multimeshes. Queue capped at 320; viewport is
     freed on `finish()`; skipped entirely on headless.
5. **`scripts/presentation/performance/webgl_debug_probe.gd`** (new, 61 lines)
   - Web-only read-only `window.__zurnaProbe` (boot/first-frame/loading
     start/stage/finish/warmup stats/applied quality); no-op on native/headless,
     never read by gameplay code.
6. **`tools/webgl_bench.py`** (new, stdlib benchmark harness).
7. **`docs/performance/webgl_report.md`** (this report). No other docs/tests
   edited; `export_presets.cfg`/`tools/export_web.sh` single-thread settings
   untouched.

No changes were made to 3D model factories, procedural limb animations,
shaders, `StaticModelBatcher`/`UnitModelBatcher`, fog/void shaders, water, or
shadow/VFX visuals. Fog/contact-shadow/visibility-culling cadences were already
throttled by prior work and were left unchanged.

## After changes (fresh `tools/export_web.sh`, final build)

Payload: `index.html 5,444 B` (same), `index.js 282,807 B` (same),
`index.wasm 32,012,415 B` (same), `index.pck 13,229,964 B` (+91,708 B / +0.70%
from new scripts; 12.62 MiB), total 45,597,133 B (43.48 MiB),
`WarsOfZurna-web.zip 21,572,304 B` (20.57 MiB).

### Main menu

| Run | status hidden (perf) | ready-to-menu wall | ready-to-menu perf | FPS (avg frame) | Errors |
|---|---:|---:|---:|---:|---|
| `final_menu` | 166.9 ms | 2,586.8 ms | 3,098.4 ms | 13.98 (71.5 ms) | 0 |
| `final_menu_b` | 254.7 ms | 2,946.3 ms | 3,461.9 ms | 13.50 (74.1 ms) | 0 |
| `final_menu_c` | 262.9 ms | 2,986.3 ms | 3,502.7 ms | 13.97 (71.6 ms) | 0 |

Earlier optimized runs on this build family ranged 2,506–3,030 ms wall
(perf 2,943–3,617 ms), median ~2,790 ms vs baseline median ~3,052 ms wall
(~8–15% faster boot; noisy shared host). Menu FPS ~13.5–14.0 vs baseline
13.0–13.7 (2D full-screen SwiftShader raster dominates; ~+3–4%, effectively
unchanged). Probe confirms Web first-run applied `quality=low`,
`renderScale=0.75`, `msaa3d=0`, `shadowsEnabled=false`,
`loadingOverlayLazy=true`.

### Skirmish — default Web first-run (Low)

`/tmp/opencode/webgl_bench/final_skirmish_low/result.json` + `final.png`:

- Probe: `quality=low`, `renderScale=0.75`, `msaa3d=0`, `shadowsEnabled=false`.
- Load after Start click: **20,832 ms wall**, **20,766 ms probe**
  (`loadingStartAtMs` → `loadingFinishAtMs`). Earlier optimized Low run:
  19,309 ms probe / 19,402 ms wall. Baseline: 25,375 ms wall
  (**~18–24% faster load**; attributed mainly to 0.75 3D render scale/shadows
  off making loading-phase frames cheaper, plus lazy overlay UI; shared-worktree
  noise caveat applies).
- FPS after load: **4.18 FPS** (21 frames / 4.98 s, avg frame 239.2 ms, p95
  250.0 ms); earlier Low run 4.60–4.62 FPS. Baseline Medium 1.96 FPS →
  **~2.1–2.36x** on SwiftShader (software fill-rate/shadow pass reduction from
  the existing Low profile; no hardware claim).
- Shader warmup: `warmed_materials=20`, `batches=10`, `queued=0`,
  `dropped=0`, `scanned_nodes=20558`, `active=false` after finish, hidden
  viewport freed; no console/JS/WebGL/network errors.
- Load-phase timeline (probe `loadingStages`, ms from `loadingStartAtMs`):
  scene transition 0; Reading war council 8,804; Shaping land 9,177; Checking
  prepared battlefields 11,125; Raising terrain 11,132; Filling rivers/fords
  11,785; Scattering rocks/timber 11,927; Planting forests 12,218; Sculpting
  ridges 12,399; Raising mountains 12,528; Painting horizon 13,069; Dressing
  valley 13,337; Polishing water 13,538; Charting paths 14,150; Tinting ground
  14,330; Caching battlefield 14,708; Battlefield ready 15,268; Mustering
  armies 15,269; Summoning chroniclers 16,894; Waking world 17,688; Kindling
  effects 18,531; Binding timber/steel 18,614; Charting lines of sight 18,935;
  Raising fog of war 19,326; Lighting beacons 20,022; Finalising field 20,151;
  Finish 20,766 ms. (Main costs: map build/generation ~6.3 s, scene
  instantiate/first frames ~8.8 s, world/HUD/presentation groups ~5 s,
  finalise 0.6 s; SwiftShader frames inflate waiting steps.)

### Manual Medium override (visual preservation check)

`/tmp/opencode/webgl_bench/final_skirmish_medium/` (via
`--quality-choice medium`) and earlier UI-reload probe
(`/tmp/opencode/webgl_bench/medium_skirmish/medium_skirmish.png`):

- Settings UI selected Medium (Low→Medium dropdown, Done); after page reload
  probe reported `qualityName=medium`, `renderScale=1`, `msaa3d=0`,
  `shadowsEnabled=true` — manual choice persists and overrides the Web default.
- Skirmish load: 24,676 ms probe / 24,758 ms wall (comparable to baseline
  25,375 ms; Medium still rasterizes 1600x900 with shadows).
- FPS: 1.94 FPS (8 frames / 4.12 s, avg 514.3 ms, p95 516.7 ms); baseline
  Medium 1.96 FPS — no regression (difference within SwiftShader noise).
- Warmup: 21 unique variants, 10 batches, 0 dropped, 0 errors.
- Screenshot inspection: full 3D terrain, trees, Town Center, hero, workers,
  animals, directional sun shadows, fog-of-war veil, 3D HUD world markers remain
  intact; no billboard/impostor/quad replacements, no hidden 3D visuals, no
  disabled animations.

### One-off engine warning observed

On one Medium run with a different generated map seed, Godot emitted a single
pre-existing navigation bake warning block through `console.error` (`WARNING:
Navigation region synchronization had 2 edge error(s)...` from
`nav_region_builder_3d.cpp`). It is not a JS/WASM/WebGL/script error; the
harness now records such `WARNING:` blocks separately. The rerun and all other
runs had 0 warnings/errors.

## Visual-preservation validation

- Strict rule honored: no 2D/billboard/impostor/quad replacements, no
  hidden/static real 3D visuals, no animation skipping, no fog/void/shadow
  quality reduction at Medium. Low preset uses only the existing
  `GraphicsSettingsApplier` profile (0.75 3D scale, MSAA off, glow/env fog/sun
  shadows off, 2048 shadow atlas) and is applied by default only on Web/mobile
  with no saved choice.
- Screenshots inspected:
  - baseline menu: `/tmp/opencode/webgl_bench/baseline/final.png`
  - optimized menu: `/tmp/opencode/webgl_bench/final_menu/final.png` (matches)
  - baseline Medium skirmish: `/tmp/opencode/webgl_bench/baseline_skirmish2/final.png`
  - optimized Low skirmish: `/tmp/opencode/webgl_bench/final_skirmish_low/final.png`
  - optimized Medium skirmish: `/tmp/opencode/webgl_bench/final_skirmish_medium/final.png`
    and `/tmp/opencode/webgl_bench/medium_skirmish/medium_skirmish.png`
  - Settings overlay showing auto-selected Low + description:
    `/tmp/opencode/webgl_bench/settings_probe/final.png`,
    `/tmp/opencode/webgl_bench/medium_probe/dropdown.png`
- Low screenshot differences (no sun shadows/env fog) are expected existing Low
  profile behavior; Medium screenshot retains shadows/fog/full 3D look. Match
  timers differ between screenshots (fog-of-war reveal radius grows with match
  time), not a rendering regression.
- Shader warmup renders only into an isolated hidden 8x8 `SubViewport` with its
  own `World3D`; it adds no nodes/materials to the game scene and is freed on
  `finish_loading()`.

## Validation performed / not performed

- Performed: `tools/export_web.sh` (exit 0, import log clean), multiple real
  Chromium headless SwiftShader WebGL2 runs of menu + skirmish Low/Medium with
  0 JS/WASM/WebGL/script/network errors; manual Medium UI selection + reload
  persistence; screenshot review; payload size comparison.
- Not performed (per subagent constraints): editor class-cache refresh, full
  suites, content validation, native/headless tests, hardware GPU profiling,
  mobile device/browser run, High preset benchmark, multiplayer/WebSocket
  match. Parent should refresh class cache (`--editor --quit` for new
  `class_name`s `ShaderWarmupService`, `WebglDebugProbe`) and run repo checks.

## Risks / follow-ups

- **Web SwiftShader load overhead:** warmup compiles ~20 unique variants
  hidden under the overlay; on SwiftShader it adds a small loading cost
  (bounded 4/frame/2.5 ms; 0 dropped). On real GPUs compile is faster, but
  measure on hardware; if load regresses, reduce catalog/scene queue further.
- **Web first-run visual default:** new Web/mobile players with no saved
  setting start on Low (darker/less shadowed look); Settings immediately shows
  Low and manual Medium/High works and persists. Existing saved choices are
  untouched.
- **Boot timing noise:** shared host/other agents' concurrent work makes menu
  boot comparisons noisy; median improvement is modest (~8–15%) and comes from
  moving loading-card/theme construction off the menu boot path plus early
  settings apply.
- **Tool coupling:** `--quality-choice` and `--scenario skirmish` click fixed
  scaled coordinates for the current 1600x900 menu/settings layout; update
  coordinates if those layouts change. Probe-free builds fall back to warm-gold
  pixel readiness (works for menu/Medium; Low default requires the probe, which
  ships in this change).
- **Follow-up candidates:** profile remaining loading CPU (map generation ~1.9
  s is outside presentation ownership; HUD thumbnail prewarm in `skirmish_hud`
  owned elsewhere); consider hardware-GPU WebGL benchmark to validate warmup
  stutter reduction on real drivers.

## Final integrated verification (parent)

Integrated re-export and final bench reruns after merging the third refactor and
WebGL wave (commit base `891aa86`):

- **Final re-export:** `bash tools/export_web.sh` exit 0; payload bytes identical
  to the final report build above (`index.wasm 32,012,415 B`,
  `index.pck 13,229,964 B`, total 45,597,133 B = 43.48 MiB,
  `WarsOfZurna-web.zip 21,572,304 B` = 20.57 MiB; pck +91,708 B / +0.70% vs
  baseline).
- **`final_rev83_menu`** (`/tmp/opencode/webgl_bench/final_rev83_menu`): ready
  2,991.1 ms wall / 3,588.7 ms perf, menu FPS 13.41, 0 console/exception/log/
  network errors; probe `quality=low`, `renderScale=0.75`, `msaa3d=0`,
  `shadowsEnabled=false`, `loadingOverlayLazy=true`.
- **`final_rev83_skirmish_low`** (`/tmp/opencode/webgl_bench/final_rev83_skirmish_low`):
  load 19,904.6 ms wall / 19,783.1 ms probe; FPS **4.66** (24 frames / 4.93 s,
  avg frame 214.5 ms, P95 216.7 ms); shader warmup 21 variants / 11 batches /
  0 dropped / `scanned_nodes=10,467`; 0 console/exception/log/network errors.
  Baseline Medium remains 25,375 ms wall load / 1.96 FPS from the tables above.
- **Manual Medium override:** selection persisted across reload; FPS 1.94–2.18
  vs baseline 1.96 (no regression); screenshots confirm full 3D models, sun
  shadows, fog and HUD world markers remain intact (no billboards/impostors/
  animation disabling).
- **X11 strict-3D visual probe (parent):**
  `ANIM_PROBE checked=4 limbs_total=16 pose_changed=true hidden_meta=0 impostor=false unit_meshes=35 shot_err=0`
  (only XIM/V-Sync warnings), screenshot `/tmp/opencode/visual_anim_probe.png`.
- **Parent validation:** editor class-cache refresh exit 0 (14 new
  `class_name`s); `bash tools/run_fast_checks.sh` PASS 4/4 (20 s; import /
  content validator 218 `.tres` 0 errors 0 warnings / unit_fast 56 tests /
  hygiene 4/4 after removing `skirmish_match.gd` from
  `LEGACY_LARGE_SCRIPTS`); `tests/run_tests.gd` 11 suites / 60 tests / 60 passed
  / 5,410 assertions PASS; fast headless perf (`PERF_FAST=1`,
  `/tmp/opencode/bench_fast_rev83.json`): world_2p 2.618/2.878, world_4p
  4.783/5.069, world_8p 11.986/12.634, world_100v100 19.593/29.727,
  match_scene_2p 3.102/4.803 avg/P95 all PASS; route_planner 25-sample tail
  250.536/250 FAIL by 0.536 ms (known tail noise); `git diff --check` clean.
- **Caveats unchanged:** SwiftShader software rasterizer only (no hardware-GPU
  FPS claim), shared-worktree noise; hardware-GPU WebGL/mobile profiling remains
  a follow-up.
