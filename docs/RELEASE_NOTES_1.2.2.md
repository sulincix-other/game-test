# Wars of Zurna 1.2.2 — Release Notes

**Release date:** 2026-12-29 · **Version:** `1.2.2` (SemVer patch, build label `release`, menu stamp `RELEASE  ·  v1.2.2`) · **Engine:** Godot 4.8 stable (`4.8.stable.official.6b1d9928d`).

Wars of Zurna is a competitive hybrid **RTS + hero action** game: build a settlement from a minimal Town Center foothold, gather and manage an economy, raise counter-based armies, capture territory sites, and directly control a nation hero in third-person hero mode. It is a Skirmish-only product (local **Skirmish vs AI** plus dedicated-server **2–8 seat skirmish rooms** in **Multiplayer**) built with typed GDScript, low-poly medieval-fantasy procedural art/audio and no third-party assets/addons.

## What is new in 1.2.2

This patch packages the verified post-1.2.1 refactor and WebGL optimization waves:

- **Second long-file refactor wave:** HUD `skirmish_hud.gd` 6,048→3,106 lines (-48.6%, 13 `hud_*.gd` helpers), match `skirmish_match.gd` 2,651→1,323 (-50%, 7 `match2_*.gd` helpers), AI `skirmish_ai_controller.gd` 2,060→992 (-51.8%, 6 `ai2_*.gd` helpers; now under the 1,000-line budget and removed from `LEGACY_LARGE_SCRIPTS`). Behavior, boot order and signals preserved; dedupe caches for worker/TC lookups, research/repair and HUD state.
- **Third long-file refactor wave:** world `skirmish_world.gd` 10,068→5,685 lines (-43.5%, 12 typed `world3_*.gd` helpers, max 748 lines; all 608 original function signatures/signals/constants/state preserved), HUD 3,106→1,150 (-63.0%, 7 `hud3_*.gd` helpers), match 1,323→935 (-29.3%, under budget, 2 `match3_*.gd` helpers, removed from `LEGACY_LARGE_SCRIPTS`); AI remains compliant at 992 lines. Only two grandfathered facades remain above 1,000 lines: world 5,685 and HUD 1,150.
- **Visual regression rollback + strict 3D rule:** the FPS-60 experiment that introduced 2D impostor billboards and skipped animations was rejected and fully reverted; no broken visual code was committed. Going forward, performance work must preserve full 3D models and limb/pose animations — **no 2D/billboard/static-impostor rendering or animation-disabling shortcuts**. X11 strict-3D verification passed with full 3D unit meshes and animated limbs.
- **WebGL benchmark + safe optimizations:** new stdlib `tools/webgl_bench.py` harness (local HTTP + headless Chromium SwiftShader WebGL2 + CDP/WebSocket client, console/error capture, probe/readiness, screenshots, rAF FPS) and report `docs/performance/webgl_report.md`. Safe presentation/startup optimizations: Web/mobile first-run **Low** graphics default only when no `graphics_quality` is saved (manual Low/Medium/High choice always wins and persists), early `GraphicsSettingsApplier.apply_startup_defaults()`, lazy loading-overlay UI, hidden isolated `ShaderWarmupService` (4 materials/frame, 2.5 ms budget, 21 variants / 11 batches / 0 dropped, skipped headless), and web-only read-only `WebglDebugProbe`. Full 3D models, shadows and fog are preserved; Low is the existing 0.75 render-scale/no-shadows preset.
- **WebGL measured result (final export):** skirmish load **19.9 s** wall (19,783.1 ms probe) / **4.66 FPS** under headless Chrome 127 SwiftShader WebGL2 1600×900, with **0 console/exception/log/network errors**; menu ready 2,991.1 ms / 13.41 FPS. Baseline at Medium was 25.375 s load / 1.96 FPS; PCK grew by 91,708 B (+0.70%, total 43.48 MiB). Manual Medium override persisted with no regression and a screenshot confirming full 3D/shadows/fog.

## Builds and assets

The GitHub Release for `v1.2.2` publishes fresh builds of this version:

- **Linux x86_64 client:** `WarsOfZurna.x86_64` (embedded PCK)
- **Linux x86_64 dedicated server:** `WarsOfZurnaServer.x86_64` (WebSocket TCP 7000 default, optional ENet)
- **Windows x86_64 client:** `WarsOfZurna.exe` (unsigned portable; advisory Windows runtime smoke)
- **WebGL/Web bundle:** `WarsOfZurna-web.zip` (single-threaded WebGL 2; also served at `https://sulincix-other.github.io/game-test/`)
- **Android APK:** `WarsOfZurna-debug.apk` (or owner-signed `WarsOfZurna.apk` when release keystore secrets are configured); version `1.2.2`, version code `5`, arm64-v8a + x86_64
- **Integrity manifests:** `SHA256SUMS`, `RELEASE_ASSETS_SHA256SUMS`, `BUILD_INFO.txt` (records `version: 1.2.2`)

Metadata updated for this release: `project.godot` `config/version="1.2.2"`, Windows preset `file_version`/`product_version="1.2.2.0"`, Android `version/code=5` / `version/name="1.2.2"`, main menu `RELEASE  ·  v1.2.2` / `Release 1.2`, and release notes selected dynamically from `docs/RELEASE_NOTES_<version>.md`.

## Known limitations

The authoritative list is [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md); highlights:

- **Performance evidence limits:** WebGL measurements are **SwiftShader software-only** (no hardware-GPU FPS claim, shared-worktree noise); the **X11 60 FPS target remains unresolved** with strict 3D fidelity (~5.6 FPS under llvmpipe), and hardware-GPU profiling is pending. Fast headless `route_planner` 25-sample tail noise remains (Rev 83 run 250.536 ms vs 250 ms P95; full 100-sample baseline PASS).
- **Architecture residual:** two grandfathered facades remain above 1,000 lines (world 5,685 / HUD 1,150); match 935 and AI 992 are compliant. `docs/TECHNICAL_DESIGN.md` exact-count refresh remains pending.
- **Distribution/product boundaries:** Linux/self-hosted LAN trust model, unsigned portable desktop binaries, debug/test-signed Android APK only (no physical ARM64 device/release signing/AAB), Windows interactive runtime unverified, no accounts/TLS-inside-server/matchmaking, and lean unit-only automated test gate (11 pure-logic suites / 60 tests) remain as documented in `KNOWN_LIMITATIONS.md`.

## Verification summary

Parent validation recorded for the included Rev 82/83 waves:

- Fast gate `bash tools/run_fast_checks.sh`: **4/4 PASS** (import / content validator / fast unit subset / hygiene).
- Full lean suite `tests/run_tests.gd`: **11 suites / 60 tests / 60 passed / 5,410 assertions PASSED**.
- Content validator: **PASSED** — 218 `.tres`, 0 errors / 0 warnings.
- Code hygiene (last): **4/4 PASS**.
- X11 strict-3D visual probe: **PASS** — `ANIM_PROBE checked=4 limbs_total=16 pose_changed=true hidden_meta=0 impostor=false unit_meshes=35 shot_err=0` (only XIM/V-Sync warnings).
- Fast headless perf (`bench_fast_rev83.json`): world_2p 2.618/2.878, world_4p 4.783/5.069, world_8p 11.986/12.634, world_100v100 19.593/29.727, match_scene_2p 3.102/4.803 avg/P95 all PASS; route_planner tail noise noted above.
- WebGL final export + bench: 0 console/exception/log/network errors; manual Medium override persisted; report in `docs/performance/webgl_report.md`.
- Release-metadata bump validated by version-string grep on `project.godot`, `export_presets.cfg`, `scenes/menus/main_menu.tscn`, `BuildInfo` doc examples and release docs; `docs/CODEBASE_MAP.md` regenerated deterministically (`--date 2026-12-29 --revision d9bb152-rev84`, `--check` clean). Push to `master` triggers `release.yml` auto-tag/release `v1.2.2` and `pages.yml` WebGL refresh; hosted result is recorded in `docs/integration/github_release_pages.md` after push.
