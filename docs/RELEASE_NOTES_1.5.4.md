# Wars of Zurna 1.5.4 — Release Notes

**Release date:** 2026-12-30 · **Version:** `1.5.4` (SemVer patch, build label `release`, menu stamp `RELEASE  ·  v1.5.4`) · **Engine:** Godot 4.8 stable (`4.8.stable.official.6b1d9928d`).

Wars of Zurna is a competitive hybrid **RTS + hero action** game built with typed GDScript and low-poly medieval-fantasy procedural 3D art/audio. 1.5.4 is a **performance, AI runtime and graphics-consistency patch** on top of 1.5.3: same Skirmish-only modes, content, rules, saves/settings and network protocol; no breaking changes. Full 3D models and limb/pose animations remain enabled at every quality level.

## What is new in 1.5.4

### Fixed graphics quality — no automatic downscale (Rev 107)

- **Removed `AdaptiveQualityGovernor`.** Slow frames no longer lower 3D render scale/MSAA, shorten or disable sun shadows, disable glow/fog/SSAO/volumetric fog or hide contact shadows. Graphics stay exactly at the player's manually selected Low/Medium/High preset; changing the preset applies it live.
- `test_graphics_settings_low_end.gd` feeds 120 slow synthetic frames and asserts render scale, MSAA, shadow reach/enable, glow and fog stay unchanged.

### AI runtime core (Option A; Rev 107)

- **`AiRuntimeConfig` (`data/ai_runtime/default.tres`)** exposes Inspector-tunable bounds shared by all AI nations: `max_ai_stages_per_tick=3`, `max_ai_route_lanes=1`, `route_budget_per_tick=1`, `max_group_chunk=1`, `max_ai_units_per_frame=128`, decision/attack intervals, optional `attack_army_threshold` (0 = profile/progression default, positive raises the floor) and `target_workers` (0 = profile).
- **Central `SkirmishAiManager`:** every live tick advances all AI timers, but at most 3 decision stages execute across all rivals in deterministic rotating order. Coarse test/fast-forward steps stay synchronous. Route planning is serialized to 1 lane across rivals and threat scans slice by 128 units.
- **`AiSpatialGrid`:** reusable incremental 12 m XZ spatial hash with squared-distance radius queries (used for boar-danger checks).
- Removed unused legacy helpers `SpatialPartition`, `PathfindingOptimizer`, `HierarchicalPathfinding`, `KinematicMovementSystem`, `PathfindingCollisionAvoidance` and obsolete tests.
- **Measured 8p AI bench (120 s, seed 4242):** AI burst p99 **15.672 → 6.317 ms** (repeat 6.324 ms; fingerprint `198068894` identical), AI decision p99 4.284 ms / max 17.104 ms.

### 2,000-unit FPS wave (Rev 106–107)

- **Animation/MultiMesh LOD:** camera-distance tiers (28/44/56 m squared) stagger far-unit pose and MultiMesh transform uploads across 2/3/4 frames; close units stay full-rate, idle LOD stays 4-phase. Full 3D models and limb animations remain on.
- **Health bars:** calm-unit fast path reads typed `SkirmishUnitEntity`/`UnitState` fields directly instead of 4 Callables; existing damaged/selected/combat observation, event wake, 4-phase mass observation and 64-bar ranking cap remain.
- **VFX/culling:** mass VFX state scan spreads over 4 phases above 512 tracked units; culling late-node refresh runs every 16 passes and fog-disabled matches skip the per-entity filter Callable.
- **World tick/spacing/route:** massive-battle spacing (1,024+ units) applies separation 1 of every 3 ticks while rebuilding the grid every tick; solid-building pushout safety net runs every 2nd tick at 1,024+ units; direct `UnitState` alive check; squared attack reach and auto-attack leash. Deterministic `RoutePlanner` (edge-clear skip, pocket-flood cache, inlined sampling) and `SkirmishUnitSpacing` grids preserved; no `NavigationAgent3D/RVO`.
- **Live unit cache (Rev 106):** per-owner alive unit lists update incrementally on spawn/death/conversion; `get_units` no longer scans all units.
- **Measured X11 1000v1000 (RX 7900 XT, 1280×720, 40+10):** same-host clean baseline **112.850 ms / 9.336 FPS** → **91.670 ms / 11.882 FPS** (-18.8% frame, +27.3% FPS), repeat **85.645 ms / 12.849 FPS**; state_hash `1027909240` identical across final repeats (spacing massive-battle cadence intentionally changes positions from `1588333385`). Probe: `animation_advance` 18.14→10.27–12.59 ms, `process_span` 79.0→~52.6–62.2 ms, VFX node 13.25→4.76–12.08 (noise; advance 4.05→3.92), spacing 5.24→3.96–4.36 ms, `world_tick_units` 18.03→15.05 ms.

## Verification

- Targeted suites PASS: AI config/spatial/decision/scan/strength, graphics fixed-quality, animation continuity, presentation event-driven, HUD perf/anchors, building pushout, ditch edge, cannon VFX, local skirmish wiring.
- Full suite run during final helper extraction: **88 suites / 715 tests / 714 passed / 1 failed** (`test_script_size_budget` for transient >1,000-line files before extracting `skirmish_animation_lod.gd`); after extraction code hygiene **4/4** and filtered `test_script_size_budget` / `test_public_functions_are_fully_typed` **2/2 PASS**; full suite was not rerun afterward.
- Content validator: **PASSED** (227 `.tres`, 9 registry maps / 182 entries, 0 errors / 0 warnings). Code hygiene: **4/4 PASS**. `CODEBASE_MAP --check`: clean.
- 60 FPS is **not yet reached** (render/GPU residual, behind-building markers ~5.5–7 ms, cursor pick spikes, visibility cadence spikes, AI `stage.place`/`stage.research` max ~13–17 ms).

## Builds and assets

The GitHub Release for `v1.5.4` publishes fresh builds from the version-bump push via `.github/workflows/release.yml`:

- **Linux x86_64 client:** `WarsOfZurna.x86_64` (embedded PCK)
- **Linux x86_64 dedicated server:** `WarsOfZurnaServer.x86_64` (WebSocket TCP 7000 default, optional ENet)
- **Windows x86_64 client:** `WarsOfZurna.exe` (unsigned portable; advisory Windows runtime smoke)
- **WebGL/Web bundle:** `WarsOfZurna-web.zip` (single-threaded WebGL 2; GitHub Pages `https://sulincix-other.github.io/game-test/`)
- **Android APK:** `WarsOfZurna-debug.apk` (or owner-signed when keystore secrets are configured), arm64-v8a + x86_64, version 1.5.4 / code 12
- **Integrity manifests:** `SHA256SUMS`, `RELEASE_ASSETS_SHA256SUMS`, `BUILD_INFO.txt` (records `version: 1.5.4`)

Hosted release verified: `.github/workflows/release.yml` run 52766538291 published **v1.5.4** (target `2caaa08`, published 2026-12-30T14:10:38Z, 8 assets); export, checksum/manifest and Linux client + dedicated server packaged smoke succeeded; Windows advisory smoke was still in progress at verification time; CI run 52766538234 and Pages run 52766538262 succeeded.

## Known limitations

Authoritative list: [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md). Highlights: 60 FPS target still open (~12–13 FPS at 1000v1000 on the noisy shared host); render/GPU residual, markers, cursor pick spikes, visibility cadence spikes; full suite not rerun after final helper extraction; unsigned portable desktop binaries + debug Android APK; LAN/self-hosted trust model; no resource exchange for zero-gold island AIs.
