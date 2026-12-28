# Wars of Zurna 1.2.0 — Release Notes

**Release date:** 2026-12-29 · **Version:** `1.2.0` (SemVer, build label `release`, menu stamp `RELEASE  ·  v1.2.0`) · **Engine:** Godot 4.8 stable (`4.8.stable.official.6b1d9928d`).

Wars of Zurna is a competitive hybrid **RTS + hero action** game: build a settlement from a minimal Town Center foothold, gather and manage an economy, raise counter-based armies, capture territory sites, and directly control a nation hero in third-person hero mode. It is a Skirmish-only product (local **Skirmish vs AI** plus dedicated-server **2–8 seat skirmish rooms** in **Multiplayer**) built with typed GDScript, low-poly medieval-fantasy procedural art/audio and no third-party assets/addons.

## What is new in 1.2.0

This release packages the post-1.1.0 runtime optimization wave (commit `a5d8b40`) and the lean test-suite pruning (commit `7ccaeec`):

- **Graphics quality presets:** new persisted **Low / Medium / High** `graphics_quality` setting (Medium default) in **Settings → Display**, applied live by the new `GraphicsSettingsApplier` (MSAA, 3D resolution scale, shadow atlas/filter quality, glow/fog, and sun shadow reach; headless-guarded and restoration-safe).
- **Simulation hot paths:** per-kind world entity lists and reusable tick buffers replace per-tick scans/allocations; spatial-hash spacing uses reusable buffers and deterministic ordering; auto-attack uses typed candidate lists with allocation-free target selection; passive-income breakdown is version-cached with full invalidation; land/naval routes use quantized caches and direct hot-route planner handles; worker route planning uses typed state keys.
- **AI:** catch-up is capped at 2 decisions with stale backlog dropped, deterministic 8-slot phase staggering, per-tick world query caching, fewer deep copies and hoisted scans/precomputed placement OBBs.
- **Presentation:** animation reconciliation (0.2 s), fog grid-revision/snapshot caching, contact-shadow static/unit cadence and diff writes, throttled/cached minimap, health bars, behind-building markers, hero occluder raycasts, world picking, build preview and ranged aim solving.
- **HUD and networking:** command-menu input/world fingerprint early-out and guarded label writes; queue/territory/carry/tutorial signature guards and chip reuse; network HUD position sync at 20 Hz; local territory visual sync at 5 Hz; shared per-frame interest context, cached lookups, shallow relic copies, fused resource scan, and dedicated-server loading-screen release.
- **Map and audio:** prepared-map LRU cache APIs and reused cache keys; MultiMesh batching for valley biome scatter props; incremental 2.5 ms/frame audio/music prewarming and shared stream builders.
- **Lean verification gate:** test tree pruned from 388 headless suites to **11 pure-logic unit suites / 60 tests** (`7ccaeec`); fast gate is import → content validator → unit tests → hygiene.

## Builds and assets

The GitHub Release for `v1.2.0` publishes fresh builds of this version:

- **Linux x86_64 client:** `WarsOfZurna.x86_64` (embedded PCK)
- **Linux x86_64 dedicated server:** `WarsOfZurnaServer.x86_64` (WebSocket TCP 7000 default, optional ENet)
- **Windows x86_64 client:** `WarsOfZurna.exe` (unsigned portable; advisory Windows runtime smoke)
- **WebGL/Web bundle:** `WarsOfZurna-web.zip` (single-threaded WebGL 2; also served at `https://sulincix-other.github.io/game-test/`)
- **Android APK:** `WarsOfZurna-debug.apk` (or owner-signed `WarsOfZurna.apk` when release keystore secrets are configured); version `1.2.0`, version code `3`, arm64-v8a + x86_64
- **Integrity manifests:** `SHA256SUMS`, `RELEASE_ASSETS_SHA256SUMS`, `BUILD_INFO.txt` (records `version: 1.2.0`)

Metadata updated for this release: `project.godot` `config/version="1.2.0"`, Windows preset `file_version`/`product_version="1.2.0.0"`, Android `version/code=3` / `version/name="1.2.0"`, main menu `RELEASE  ·  v1.2.0` / `Release 1.2`, and release notes selected dynamically from `docs/RELEASE_NOTES_<version>.md`.

## Controls and modes summary

- **Skirmish vs AI:** choose nation, map type (10 archetypes × 5 sizes), seed, starting age, fog/auto-attack options; start with Town Center, Workers, Militia and your nation hero; unlimited combat-only matches end by elimination/Town Center destruction/resign; Pause/Help/Inspect/Settings/result/rematch/guided tutorial.
- **Multiplayer:** server browser → 8-slot lobby → networked skirmish match sharing the single-player `SkirmishHud` with fog-filtered compact snapshots, reconnect/resume + AI takeover, forfeit, in-place rematch, room/lobby chat, host moderation, optional join password and audit logging. Intended for LAN/self-hosted trusted communities (no accounts/TLS-in-server/NAT traversal).
- **Controls:** WASD/edge/middle-drag/wheel camera (fixed yaw), select LMB/drag/Shift, command RMB, stop `X`, attack-move `R`, patrol `P`, Shift queue, formations/Orders tab, control groups 1–5, build `B`, pause/cancel `Esc`, idle worker `.`, all army Ctrl+A/F2, stance `V`, garrison alarm `G`, hero mode `T`, hero skills 1–4, combat log `L`, Help `F1`, HUD `H`/F10. Inputs are rebindable in Settings → Controls; graphics quality is in Settings → Display.

## Known limitations

The authoritative list is [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md); highlights:

- **Security/distribution:** self-hosted/LAN trust model, optional join password but no accounts/TLS-inside-server/matchmaking/NAT traversal/anti-cheat/per-IP limits; unsigned portable desktop binaries (no installer/code signing/auto-updater/crash reporter/storefront); Android APK is debug-signed unless owner signing secrets are configured; Windows interactive runtime remains advisory/unverified locally; macOS/consoles out of scope.
- **Optimization residuals:** fast benchmark (`docs/performance/bench_fast_rev77.json`) shows world_2p/4p/8p and match_scene_2p within budget, but the untouched `route_planner` 25-sample fast run reported P95 251.976 ms vs 250 ms (full 100-sample Rev 70 baseline 163.2 ms PASS); full slow benchmark was not rerun. Presentation throttles add bounded latency (threat overlay ≤0.2 s, health bars ≤0.1 s, build preview ≤0.05 s, picking cache ≤100 ms, hero boom ≤2 physics frames). No visual screenshots were captured for MultiMesh dressing/shadow presets.
- **Gameplay/content residuals:** manual gate control and unit repair absent; some worker/economy QoL, command-layer, hero RPG, AI archetype coverage, audio listening/accessibility and network-parity residuals remain tracked in the scorecard; lean unit suite no longer has integration/scene/UI/network E2E regression coverage.

## Verification summary

- Regression tests: `tests/run_tests.gd` — **11 suites / 60 tests / 5174 assertions PASSED**.
- Content validator: **PASSED** — 218 `.tres`, 9 registry maps / 174 entries, 0 errors / 0 warnings.
- Code hygiene (last): **4/4 PASS** — typed public APIs, script size budget, discoverable scripts, no debug/TODO markers.
- Editor/class-cache import: exit 0, no script/parse errors. Headless settings/map/audio smoke: `SMOKE_OK`; RenderingServer/Viewport preset API probe: `GFX_API_OK`; `git diff --check` clean.
- Hosted `release.yml` on the version-bump push builds Linux/Windows/server/Web/Android artifacts, verifies checksums, runs Linux/server packaged smoke + advisory Windows smoke, and publishes/updates the latest GitHub Release (`v1.2.0`); `pages.yml` rebuilds GitHub Pages WebGL from the same commit.
