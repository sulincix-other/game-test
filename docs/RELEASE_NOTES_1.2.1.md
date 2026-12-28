# Wars of Zurna 1.2.1 — Release Notes

**Release date:** 2026-12-29 · **Version:** `1.2.1` (SemVer patch, build label `release`, menu stamp `RELEASE  ·  v1.2.1`) · **Engine:** Godot 4.8 stable (`4.8.stable.official.6b1d9928d`).

Wars of Zurna is a competitive hybrid **RTS + hero action** game: build a settlement from a minimal Town Center foothold, gather and manage an economy, raise counter-based armies, capture territory sites, and directly control a nation hero in third-person hero mode. It is a Skirmish-only product (local **Skirmish vs AI** plus dedicated-server **2–8 seat skirmish rooms** in **Multiplayer**) built with typed GDScript, low-poly medieval-fantasy procedural art/audio and no third-party assets/addons.

## What is fixed in 1.2.1

- **Headless music playback teardown leak:** `MusicDirector` now skips `AudioStreamPlayer.play()` calls when running headless (no audio device), while keeping mode/state bookkeeping intact. Previously, dummy-driver OGG playback objects could survive abrupt `--quit-after` scene-tree teardown, logging `ERROR: 2 resources still in use at exit` in exported Linux menu/skirmish smoke runs. Desktop/mobile presentation audio is unchanged.
- **Release 1.2.0 content included:** persisted **Low / Medium / High** graphics quality presets (Settings → Display), full lag/stutter optimization wave across simulation, AI, presentation, HUD, networking, map loading, rendering quality and audio (`a5d8b40`), and the lean 11-suite / 60-test verification gate (`7ccaeec`).

## Builds and assets

The GitHub Release for `v1.2.1` publishes fresh builds of this version:

- **Linux x86_64 client:** `WarsOfZurna.x86_64` (embedded PCK)
- **Linux x86_64 dedicated server:** `WarsOfZurnaServer.x86_64` (WebSocket TCP 7000 default, optional ENet)
- **Windows x86_64 client:** `WarsOfZurna.exe` (unsigned portable; advisory Windows runtime smoke)
- **WebGL/Web bundle:** `WarsOfZurna-web.zip` (single-threaded WebGL 2; also served at `https://sulincix-other.github.io/game-test/`)
- **Android APK:** `WarsOfZurna-debug.apk` (or owner-signed `WarsOfZurna.apk` when release keystore secrets are configured); version `1.2.1`, version code `4`, arm64-v8a + x86_64
- **Integrity manifests:** `SHA256SUMS`, `RELEASE_ASSETS_SHA256SUMS`, `BUILD_INFO.txt` (records `version: 1.2.1`)

Metadata updated for this release: `project.godot` `config/version="1.2.1"`, Windows preset `file_version`/`product_version="1.2.1.0"`, Android `version/code=4` / `version/name="1.2.1"`, main menu `RELEASE  ·  v1.2.1` / `Release 1.2`, and release notes selected dynamically from `docs/RELEASE_NOTES_<version>.md`.

## Known limitations

The authoritative list is [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md); highlights:

- **Security/distribution:** self-hosted/LAN trust model, optional join password but no accounts/TLS-inside-server/matchmaking/NAT traversal/anti-cheat/per-IP limits; unsigned portable desktop binaries (no installer/code signing/auto-updater/crash reporter/storefront); Android APK is debug-signed unless owner signing secrets are configured; Windows interactive runtime remains advisory/unverified locally; macOS/consoles out of scope.
- **Optimization residuals:** fast benchmark (`docs/performance/bench_fast_rev77.json`) shows world_2p/4p/8p and match_scene_2p within budget, but the untouched `route_planner` 25-sample fast run reported P95 251.976 ms vs 250 ms (full 100-sample Rev 70 baseline 163.2 ms PASS); full slow benchmark was not rerun. Presentation throttles add bounded latency (threat overlay ≤0.2 s, health bars ≤0.1 s, build preview ≤0.05 s, picking cache ≤100 ms, hero boom ≤2 physics frames). No visual screenshots were captured for MultiMesh dressing/shadow presets.
- **Lean test gate:** 11 pure-logic unit suites / 60 tests; integration/scene/UI/network E2E regression suites were removed in `7ccaeec`, so those paths rely on content validator, release smoke and manual checks.

## Verification summary

- Regression tests: `tests/run_tests.gd` — **11 suites / 60 tests / 5174 assertions PASSED**.
- Content validator: **PASSED** — 218 `.tres`, 9 registry maps / 174 entries, 0 errors / 0 warnings.
- Code hygiene (last): **4/4 PASS** — typed public APIs, script size budget, discoverable scripts, no debug/TODO markers.
- Editor/class-cache import: exit 0, no script/parse errors; `tools/release_smoke.sh` local rebuild: exported Linux client menu/skirmish and dedicated server **PASSED** with 0 errors after the headless audio fix; `git diff --check` clean.
- Hosted `release.yml` on the version-bump push builds Linux/Windows/server/Web/Android artifacts, verifies checksums, runs Linux/server packaged smoke + advisory Windows smoke, and publishes/updates the latest GitHub Release (`v1.2.1`); `pages.yml` rebuilds GitHub Pages WebGL from the same commit.
