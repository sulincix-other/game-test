# Wars of Zurna 1.5.2 — Release Notes

**Release date:** 2026-12-30 · **Version:** `1.5.2` (SemVer patch, build label `release`, menu stamp `RELEASE  ·  v1.5.2`) · **Engine:** Godot 4.8 stable (`4.8.stable.official.6b1d9928d`).

Wars of Zurna is a competitive hybrid **RTS + hero action** game built with typed GDScript, low-poly medieval-fantasy procedural 3D art/audio and no third-party assets/addons. 1.5.2 is a **loading-responsiveness / freeze-prevention patch** on top of 1.5.1: same Skirmish-only modes, content, rules, saves/settings and network protocol; no new content or breaking changes. Full 3D models and limb/pose animations remain enabled at every quality level (no 2D/impostor/animation-disable shortcuts).

## What is new in 1.5.2

### Async/thread loading — no more multi-second map-generation freezes

- **`AsyncJob` worker runner (`scripts/infrastructure/async_job.gd`):** pure compute jobs run on a worker `Thread` on native platforms while the main thread keeps painting the loading overlay and processing frames. The API covers `start`/`poll`/`wait`/`cancel`/restart, `completed`, elapsed/thread diagnostics and defensive join on teardown. Single-threaded Web builds fall back to a deferred main-thread path (no unsupported-thread calls).
- **Map generation off the main thread:** the staged match loader runs deterministic `MapGenerator.generate_for_match` in `AsyncJob` (synchronous fallback retained). On a 4-player `riverlands` seed 4242 probe, the 1123 ms main-thread block became 309 frames / 2123 ms wall with a **6.9 ms max single-frame gap**; the first-call 12.3 s `black_forest` generation no longer freezes the UI.
- **Terrain mesh + collision arrays on a worker:** pure `ValleyTerrainMesh.build_visual_arrays` and `build_collision_faces` compute on a worker, then the main thread creates the exact same `TerrainBody`/`TerrainMesh`/`TerrainCollision` nodes (780 ms frame → 104 frames / 773 ms, **6.9 ms max gap**).
- **Threaded navigation bake:** staged loading uses `NavigationRegion3D.bake_navigation_mesh(true)` and awaits `bake_finished` across frames (25 frames / 162 ms, **10.2 ms max gap**), with mountain polygon stripping and validation after completion.
- **Time-sliced world start:** `SkirmishWorld.start_match_staged` splits `start_match` into begin / resource-spawn / finish without changing behavior; resource-node spawning runs with an ~8 ms per-frame budget while physics is paused, then the finish phase runs atomically and restores physics (1590 ms single frame → 138 frames / 1964 ms).
- **Whole staged load:** max single-frame gap **1751.5 → 649.4 ms** on the probe; the remaining largest stage is the first fog-of-war configure (~669 ms) and is documented with the rest of the roadmap in [`ASYNC_AND_THREADING.md`](ASYNC_AND_THREADING.md).
- **Determinism/parity:** worker vs sync map key identical (`4289475639`), staged vs sync world snapshots identical (units/resources/buildings ids, types, amounts, positions), server authority and single-threaded authoritative simulation unchanged.
- **Strategy/roadmap:** [`ASYNC_AND_THREADING.md`](ASYNC_AND_THREADING.md) defines freeze taxonomy, purity/authority rules, `AsyncJob` contract, Web fallback, measurements and ordered next slices (fog configure, dressing stages, menu/prewarm, runtime AI/fog time-slicing, fog union worker, presentation heavy passes, Web cooperative chunking).

### Verification

- Full suite `tests/run_tests.gd`: **83 suites / 719 tests / 719 passed / 0 failed / 18,867 assertions PASS**.
- New tests: `test_async_job.gd` (4: worker result, Web-style fallback deferral, cancel/restart/wait lifecycle, MapGenerator worker/sync parity) and `test_async_loading_paths.gd` (staged vs sync world snapshots).
- Content validator: **PASSED** — 226 `.tres`, 9 registry maps / 182 entries, 0 errors / 0 warnings.
- Code hygiene: **4/4 PASS**.
- Deterministic hashes unchanged for gameplay waves: X11 1000v1000 `1588333385`, AI bench `855348440`.
- Staged-load probe (4p riverlands seed 4242): max single-frame gap 1751.5→649.4 ms; map key 4289475639; 1077 nav polygons; 16 units / 1014 resources.

## Builds and assets

The GitHub Release for `v1.5.2` publishes fresh builds from the version-bump push via `.github/workflows/release.yml`:

- **Linux x86_64 client:** `WarsOfZurna.x86_64` (embedded PCK)
- **Linux x86_64 dedicated server:** `WarsOfZurnaServer.x86_64` (WebSocket TCP 7000 default, optional ENet)
- **Windows x86_64 client:** `WarsOfZurna.exe` (unsigned portable; advisory Windows runtime smoke)
- **WebGL/Web bundle:** `WarsOfZurna-web.zip` (single-threaded WebGL 2; GitHub Pages target `https://sulincix-other.github.io/game-test/`)
- **Android APK:** `WarsOfZurna-debug.apk` (or owner-signed `WarsOfZurna.apk` when release keystore secrets are configured), arm64-v8a + x86_64, version 1.5.2 / code 10
- **Integrity manifests:** `SHA256SUMS`, `RELEASE_ASSETS_SHA256SUMS`, `BUILD_INFO.txt` (records `version: 1.5.2`)

Release metadata (version strings in `project.godot`, export presets, main-menu stamp `RELEASE  ·  v1.5.2`) is updated in the version-bump commit. Hosted release verified: `.github/workflows/release.yml` run 52718020417 **success** published `v1.5.2` (target `9f3d973`, published 2026-12-30T09:10:25Z, 8 assets); Linux/server packaged smoke + advisory Windows smoke PASS; CI run 52718020221 success; Pages run 52718020203 success + deploy 52718198735 success.

## Known limitations

The authoritative list is [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md); highlights:

- **60 FPS target still open:** 1000v1000 X11 GUI remains far from 60 FPS (~7–9 FPS on the noisy shared host); optimization continues under the strict full-3D/limb-animation rule.
- **Remaining loading hitches:** first fog-of-war configure ~669 ms, dressing stages 77–116 ms, menu/prewarm ~160/115 ms, prepared-cache pack ~48 ms (roadmap in `ASYNC_AND_THREADING.md`).
- **Web single-threaded:** job fallback is deferred main-thread execution; full cooperative chunking for Web map/terrain generation remains future work.
- **Gameplay/distribution boundaries from 1.5.1/1.5.0:** wooden walls have no gate; one Blacksmith takes one conversion; network HUD does not pre-check footprint-growing conversions; carried sheep are not auto-delivered; AI builds no walls; enemy health bars combat-only filtering; unsigned portable desktop binaries + debug Android APK; LAN/self-hosted trust model (no accounts/TLS/anti-cheat).
