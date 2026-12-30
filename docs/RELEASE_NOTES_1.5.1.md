# Wars of Zurna 1.5.1 — Release Notes

**Release date:** 2026-12-30 · **Version:** `1.5.1` (SemVer patch, build label `release`, menu stamp `RELEASE  ·  v1.5.1`) · **Engine:** Godot 4.8 stable (`4.8.stable.official.6b1d9928d`).

Wars of Zurna is a competitive hybrid **RTS + hero action** game built with typed GDScript, low-poly medieval-fantasy procedural 3D art/audio and no third-party assets/addons. 1.5.1 is a **performance and stability patch** on top of 1.5.0: same Skirmish-only game modes, content, rules, saves/settings and network protocol; no new content or breaking changes. Full 3D models and limb/pose animations remain enabled at every quality level (no 2D/impostor/animation-disable shortcuts).

## What is new in 1.5.1

### AI and simulation performance (Rev 96 / Rev 98)

- **AI scan request cooldowns:** deterministic simulation-time minimum intervals for repeated AI scans — home threat scan 2 s, strategic plan refresh 2 s, placement ring/dock/aura scans 0.5 s (failed searches keep the existing 5 s retry), cached water revalidation 2 s, repair and cancel-safety scans 2 s. Results are reused between scans and remain deterministic (same seed → same state hash).
- **ThreatAssessor fine query grid:** own spatial query cells shrunk from hotspot-sized buckets to `clamp(hotspot * 0.375, 2.0, 4.5)` with exact own-near ring limits; 1000v1000 AI bench `threat_phase` avg **50.56 → 13.65 ms**, AI decision avg **11.22 → 8.26 ms**, p99 **72.60 → 33.99 ms** (hash `855348440` unchanged).
- **Mass-death HUD storm fix:** generic minion deaths no longer trigger a full train/menu HUD rebuild; forced refresh only when the selection count changes. Death cleanup (`_clear_attackers_of`, morale shock) iterates `_unit_entities` directly without per-death `.duplicate()`. 2000-unit tick with 4 deaths **92 → 33 ms**.
- **World tick cuts:** large-battle spacing alternates full separation and bounds-only passes (grid/scatter skipped; live-list rect fallback); solid-building pushout uses typed unit state and packed int cell keys; spacing grid reset uses native `PackedInt32Array.fill(-1)`. X11 1000v1000 `world_tick_units` probe avg **41.25 → 18.49 ms**, p95 **98.85 → 24.79 ms** (hash `1588333385` unchanged).

### Presentation frame-pipeline cuts (Rev 97 / Rev 99)

- **Fog-of-war grid:** row-major visible bitset with word-level commit diff and fast clear (only changed visible cells demote/promote); exact out-of-grid/edge clamping now matches `FogGrid.reveal_circle` (fixes latent edge false-reveal; new multiword/out-of-grid/shrink parity test).
- **Animation:** per-entity staggered fog visibility checks; steady-idle and idle-settle fast paths; 4-phase MultiMesh idle LOD (~15 Hz while breathing, full rate in small battles and all moving/attacking/death/hit poses); verified idle/blend advance helper and cached attack pose model/equipment keys (no per-frame string formatting). X11 probe `animation_advance` avg **20.38 → 17.19 ms**, controller overhead **3.88 → 2.42 ms**. Strict full-3D limb poses are preserved.
- **Markers / health bars / VFX:** behind-building markers use parallel id/kind and sorted unit caches; VFX and health-bar fog visibility queries are staggered; health-bar mass candidate refresh interval is 1.0 s with immediate signal wakeups.
- **Hover pick and picking:** stationary hover reuses its pick across fog visibility updates with a single cached-target visibility check; `SkirmishPicking.pick_entity` hoists camera/viewport/projection data and rejects far candidates with an estimated pixel-radius broadphase before exact second unprojection. 2000-selectable one-shot scan max **7.24 → 5.97 ms**.
- **Culling:** RTS 6-plane fast path now covers fog-filtered matches; filter callable is called only after frustum tests; no-filter path reuses cached frustum results by frustum version + entity position. `unit_multimesh_tick` probe 4.95 → 4.33 ms.

### Verification

- Full suite `tests/run_tests.gd`: **81 suites / 714 tests / 714 passed / 0 failed / 18,819 assertions PASS**.
- Content validator: **PASSED** — 226 `.tres`, 9 registry maps / 182 entries, 0 errors / 0 warnings.
- Code hygiene: **4/4 PASS**.
- Deterministic hashes unchanged: X11 1000v1000 `1588333385`, AI bench 1000v1000 `855348440`.
- New/updated tests: `test_ai_scan_cooldown.gd` (6), `test_frame_pipeline_optimizations.gd` (5 incl. hover-pick visibility revalidation + multiword/out-of-grid fog parity), plus existing picking/animation/presentation/world suites.
- Screenshots inspected during optimization waves: `/tmp/opencode/rev97_1000_after2.png`, `/tmp/opencode/rev98_1000_after2.png`, `/tmp/opencode/rev99_1000_after1.png` (full 3D units/limb poses/HUD intact).

## Builds and assets

The GitHub Release for `v1.5.1` publishes fresh builds from the version-bump push via `.github/workflows/release.yml`:

- **Linux x86_64 client:** `WarsOfZurna.x86_64` (embedded PCK)
- **Linux x86_64 dedicated server:** `WarsOfZurnaServer.x86_64` (WebSocket TCP 7000 default, optional ENet)
- **Windows x86_64 client:** `WarsOfZurna.exe` (unsigned portable; advisory Windows runtime smoke)
- **WebGL/Web bundle:** `WarsOfZurna-web.zip` (single-threaded WebGL 2; GitHub Pages target `https://sulincix-other.github.io/game-test/`)
- **Android APK:** `WarsOfZurna-debug.apk` (or owner-signed `WarsOfZurna.apk` when release keystore secrets are configured), arm64-v8a + x86_64, version 1.5.1 / code 9
- **Integrity manifests:** `SHA256SUMS`, `RELEASE_ASSETS_SHA256SUMS`, `BUILD_INFO.txt` (records `version: 1.5.1`)

Release metadata (version strings in `project.godot`, export presets, main-menu stamp `RELEASE  ·  v1.5.1`) is updated in the version-bump commit.

## Known limitations

The authoritative list is [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md); highlights unchanged from 1.5.0:

- **60 FPS target still open:** 1000v1000 X11 GUI remains far from 60 FPS (~7–9 FPS on the noisy shared host); optimization continues under the strict full-3D/limb-animation rule.
- **AI/route spikes:** a single long 8-player navigation route search can still reach ~117 ms; 1000v1000 threat evaluation is ~38–44 ms every 2 s per AI.
- **Gameplay boundaries from 1.5.0:** wooden walls have no gate; one Blacksmith takes one conversion; network HUD does not pre-check footprint-growing conversions; carried sheep are not auto-delivered; AI builds no walls; enemy health bars combat-only filtering; distribution is unsigned desktop binaries + debug Android APK (no installer, signing, stores); LAN/self-hosted trust model (no accounts/TLS/anti-cheat).

- Hosted release: `.github/workflows/release.yml` run 52713225660 **success** published `v1.5.1` (target `c5fb509`, 2026-12-30T08:38:57Z, 8 assets); Linux/server packaged smoke and advisory Windows smoke passed. CI run 52713225757 success; Pages run 52713225772 success + deploy 52713394129 success.
