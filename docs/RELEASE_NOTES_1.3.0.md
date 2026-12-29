# Wars of Zurna 1.3.0 — Release Notes

**Release date:** 2026-12-29 · **Version:** `1.3.0` (SemVer minor, build label `release`, menu stamp `RELEASE  ·  v1.3.0`) · **Engine:** Godot 4.8 stable (`4.8.stable.official.6b1d9928d`).

Wars of Zurna is a competitive hybrid **RTS + hero action** game: build a settlement from a minimal Town Center foothold, gather and manage an economy, raise counter-based armies, capture territory sites, and directly control a nation hero in third-person hero mode. It is a Skirmish-only product (local **Skirmish vs AI** plus dedicated-server **2–8 seat skirmish rooms** in **Multiplayer**) built with typed GDScript, low-poly medieval-fantasy procedural art/audio and no third-party assets/addons.

## What is new in 1.3.0

This release packages the large-battle performance, rendering, HUD, map-data consistency and usability wave. Full 3D unit models and limb/pose animations are preserved throughout — no 2D/billboard/static-impostor rendering or animation-disabling shortcuts were used.

### Large-battle rendering and HUD optimization

- **Real GUI 500-vs-500 benchmark:** new `tools/bench_500v500_x11.gd` boots the normal skirmish match on a real X11 window, spawns 2 mirrored sides × 500 mixed 3D units (25 rows × 20 columns: swordsman/spearman/cavalry/archer/crossbowman), focuses the RTS camera on the clash, advances the deterministic 1/30 s simulation, measures frame/render/world CPU metrics and writes a screenshot. Its `no_grass`/`no_ground_cover` diagnostic probes remain optional.
- **500v500 X11 benchmark (AMD Radeon RX 7900 XT, OpenGL Compatibility, 1280×720, 60 measured frames + 10 warmup):**
  - Before: **3.41 FPS** average (301.9 ms/frame), draw calls 4,170.9, primitives 2,299,786, nodes 45,638, mesh instances 28,020, shadow casters 15,856, lights 25, world_advance 70.0 ms avg.
  - After 1.3.0: **7.43 FPS** average (144.6 ms/frame; p50 134.3 ms, p95 269.6 ms), draw calls **701.5** (−83%), primitives **225,762** (−90%), nodes **19,216**, mesh instances **4,016**, shadow casters **1,543**, lights **1**, `render_cpu_ms` 2.1 ms, `world_advance` 38.8 ms avg / 23.6 ms p50 (includes one-time AI decision spike). This is a **2.18× FPS improvement** over the 500v500 baseline, but **60 FPS at 500v500 is not yet reached**; continued 1000v1000+ / low-end optimization is the next wave.
- **Simulation hot paths (server-authoritative):** spatial-grid spacing with tight dynamic cell size and ring-2 large-body pass; spatial per-owner auto-attack grid with squared-distance pruning and 2-tick idle acquisition batching (every-tick collision/fog validation stays); visibility grid/rasterization/cache swap optimizations with 5 Hz staggered cadence; terrain-height bilinear cache, conservative land-clear cache, cached unit stats/cooldowns/range/move/vision, attack route state, solid-blocker OBB cache, spatial tower/livestock queries, typed damage fast path and per-tick aura/relic caches; AI KD-tree nearest-point index, exact resource-grid prefilter and faster threat/economy scoring.
  - Headless scratch profile (1000 units / 500v500 + starting forces): `world.advance` **37.25 → 15.65 ms avg** (p50 15.60, p95 21.60; one-time 2 s AI first decision spike remains ~50–73 ms). 100v100 (206 units): **10.35 → 6.09 ms avg** (p95 9.40 ms).
- **Unit 3D rendering:** `UnitMultiMeshBatch` now writes packed per-group float buffers with one `multimesh_set_buffer` per dirty group instead of 29k per-instance setters, merges non-team palette materials per animation domain and uses `domain_root.global_transform`; for 1008 units instances dropped **29,271 → 10,710** and groups **271 → 96**. Steady idle breathing transforms flush staggered at ~20 Hz while moving/attacking/hit/death/spawn frames stay full-rate; idle animation fast path preserves exact formulas and all limb/pose animation remains 3D.
- **Animation / health bars / VFX / minimap:** cached callables and gait/stance/wrist data, allocation-free pose math, sheep tracking extracted; health-bar observation/candidates/painter split and throttled in mass battles (`health_bars_advance` p50 1.13 ms, was 18–27 ms); VFX visibility/scan throttles for >64 entities (`vfx_advance` p50 2.38 ms); minimap blips batched into 2D MultiMeshes with baked static panel/terrain/grid texture (`skirmish_minimap` 947 lines; total draw calls in controlled runs dropped toward ~700–1,480 depending on probe).
- **Environment detail reduction (user-approved):** removed non-gameplay grass tufts, flowers, pebbles, mushrooms, roots/undergrowth and small decorative clutter (`grass_total = rock_total = 0`); merged biome props and cloud puffs; batched static resource-node models (trees/stone/gold/wood/berry/sapling) through new `EnvironmentResourceBatcher`; merged mountain/backdrop surfaces and disabled shadows on distant decorative scree/crag/pine surfaces; active fire OmniLights capped at 6. Headless map probe: nodes **30,199 → 5,923**, `MeshInstance3D` **25,005 → 3,034**, shadow casters **14,832 → 1,543**. Gameplay trees/resources/structures, 3D silhouettes, colliders and moving animated animals/fish remain intact.
- **HUD draw-call reduction:** live-match icon-thumbnail SubViewports/lights are suspended/removed (lights 25 → 1); inner-frame overlays draw through one decor item; hidden command-menu refresh uses a constant fast path; command-menu cost strips and lock icons batch into overlay passes; minimap blips batch. HUD subtree draw calls **2,566 → 271** (minimap 188 + non-minimap 83); command-menu draws **199 → 135** after cost-strip/lock follow-up; hidden-context menu refresh 1.38 ms → 0.0013 ms; resource insight refresh ≤1 Hz during no-selection battles.
- **Minimap refresh cadence:** periodic minimap refresh interval is now unit-scaled — update frequency is inversely proportional to unit count with a **300 ms minimum**: `interval = max(300 ms, 0.5 ms × unit_count)` (600 units or fewer → 300 ms; 1000 units → 500 ms; 2000 units → 1 s). Event-driven refreshes (selection/commands/match events) remain immediate.

### Gameplay, UI and data fixes

- **Selection rings:** removed the team-colored ground disc/ring under every soldier/hero (`TeamBaseDisc`); units and heroes only show the gold selection ring when selected, and `SkirmishSelectionIndicator` now starts hidden by default. Building team markers and accessibility colorblind cue styles are preserved.
- **Map selector / map data consistency:** `assets/maps/maps_library.json` incorrectly carried **16** entries: 10 real archetypes + authored `map.test_valley` + 5 non-playable legacy entries (`black_forest`, `nomad`, `arena`, `migration`, `michi`) that failed `MapDefinition.validate()` and were never loaded by any menu. Removed the 5 invalid entries, unified `data/maps/maps_library.json` + `assets/maps/*.json` (11 playable library entries including authored `map.test_valley`), renamed the authored JSON to `map_test_valley.json`, fixed `MapDefinitionToJson`/`MapDefinitionFromJson` real round-trip and mountain-water placement, and added `tests/unit/test_map_menu_consistency.gd` cross-checking registry, catalog, real `MapSelect`/`GameSetup`/`NationSelect` scenes, lobby OptionButton, JSON libraries and preview models. The map selector continues to show the 10 authoritative `.tres` archetypes (`mainland`, `ponds`, `island`, `sea`, `oasis`, `highlands`, `riverlands`, `twin_lakes`, `badlands`, `marshlands`); the 6 extra "maps" were bogus legacy data, not playable maps.
- **Related consistency fixes:** `NationSelect` player/enemy cards now derive from `NationRegistry` instead of a hardcoded 4-nation list; preview biome lookup covers all 10 archetype ids; `MapTypeCatalog` normalizes biome/biome labels through `MapBiomeProfile`; stale AI-profile-selector claims corrected in docs.
- **Ditch / bridge placement and visual hooks (prior worktree wave included):** ditch placement is allowed unless the footprint is entirely water (`DitchRules.footprint_has_land`); land samples still reject mountains/steep slopes; ditch/bridge footprints are skipped by terrain ground patches so they no longer erase/cover ditch water; ditch water plane/color tuned and network natural-feature views compute/apply filled water state. (Worker demolition of completed bridges/ditches and AI capture-site hold behavior remain future work — see limitations.)

## Builds and assets

The GitHub Release for `v1.3.0` publishes fresh builds from the version-bump push via `.github/workflows/release.yml`:

- **Linux x86_64 client:** `WarsOfZurna.x86_64` (embedded PCK)
- **Linux x86_64 dedicated server:** `WarsOfZurnaServer.x86_64` (WebSocket TCP 7000 default, optional ENet)
- **Windows x86_64 client:** `WarsOfZurna.exe` (unsigned portable; advisory Windows runtime smoke)
- **WebGL/Web bundle:** `WarsOfZurna-web.zip` (single-threaded WebGL 2; GitHub Pages target `https://sulincix-other.github.io/game-test/`)
- **Android APK:** `WarsOfZurna-debug.apk` (or owner-signed `WarsOfZurna.apk` when release keystore secrets are configured); version `1.3.0`, version code `6`, arm64-v8a + x86_64
- **Integrity manifests:** `SHA256SUMS`, `RELEASE_ASSETS_SHA256SUMS`, `BUILD_INFO.txt` (records `version: 1.3.0`)

Metadata updated for this release: `project.godot` `config/version="1.3.0"`, Windows preset `file_version`/`product_version="1.3.0.0"`, Android `version/code=6` / `version/name="1.3.0"`, main menu `RELEASE  ·  v1.3.0` / `Release 1.3`, release notes selected dynamically from `docs/RELEASE_NOTES_<version>.md`.

## Known limitations

The authoritative list is [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md); highlights for this release:

- **Performance target still open:** 500v500 GUI is **7.43 FPS** on RX 7900 XT OpenGL Compatibility, not the requested 60+ FPS, and 1000v1000+ / worst-hardware optimization continues after this release. Main-thread CPU dominates (animation, world tick, shadows, pick/render submission); strict 3D/animation fidelity stays mandatory.
- **Ditch/bridge residuals:** completed bridge/ditch worker demolition, enemy health-bar combat-only filtering, and AI captured-site hold/attack behavior are not part of this release.
- **Architecture residual:** two grandfathered facades remain above 1,000 lines (world 6,364 / HUD 1,177); all other owned scripts are ≤1,000 lines.
- **Distribution/product boundaries unchanged:** Linux/self-hosted LAN trust model, unsigned portable desktop binaries, debug/test-signed Android APK only, Windows interactive runtime unverified, no accounts/TLS-inside-server/matchmaking, Web browser click-through/3-surface soak unverified, and hardware-GPU Web/mobile profiling pending.
- **Windows/Android/Web validation:** hosted `release.yml` builds and packaged smoke will run for this version; local validation covers the full 52-suite headless test gate, content validator, hygiene, X11 500v500 benchmark/screenshot and editor import.

## Verification summary

- Full suite `tests/run_tests.gd`: **52 suites / 541 tests / 541 passed / 0 failed / 11,078 assertions PASSED**.
- Content validator: **PASSED** — 220 `.tres`, 0 errors / 0 warnings.
- Code hygiene (last): **4/4 PASS**.
- Editor class-cache/import refresh: exit 0.
- 500v500 X11 GUI benchmark: `tools/bench_500v500_x11.gd` exit 0, `ok=true`, screenshot `/tmp/opencode/bench_500v500_release.png` inspected (1000 full 3D units clashing, no ground rings under unselected units, clean terrain with grass removed, HUD/minimap intact); 60 measured frames + 10 warmup.
- Sim headless profile: 1000 units `world.advance` 15.65 ms avg (was 37.25 ms); 100v100 6.09 ms avg (was 10.35 ms).
- `git diff --check` clean; `docs/CODEBASE_MAP.md` regenerated and `--check` clean.
- Release push to `master` triggers `.github/workflows/release.yml` auto-tag/release `v1.3.0` (and Pages WebGL refresh); hosted run result is recorded in `docs/integration/github_release_pages.md` after completion.
