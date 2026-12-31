# Wars of Zurna 1.5.6 — Release Notes

**Release date:** 2026-12-31 · **Version:** `1.5.6` (SemVer patch, build label `release`, menu stamp `RELEASE  ·  v1.5.6`) · **Engine:** Godot 4.8 stable (`4.8.stable.official.6b1d9928d`).

Wars of Zurna is a competitive hybrid **RTS + hero action** game built with typed GDScript and low-poly medieval-fantasy procedural 3D art/audio. 1.5.6 is a **performance patch** on top of 1.5.5 packaging the Rev 112 (`e16bd7f`), Rev 114 (`8cab927`), Rev 115 (`cc633ab`), Rev 116 (`1437eda`) and Rev 117 (`11142b7`) waves: same Skirmish-only modes, content, rules, saves/settings and network protocol; no breaking changes. Server authority, deterministic `RoutePlanner`, 5 AI profiles, `AiRuntimeConfig` time-slicing, fixed manual graphics quality, camera-distance 28/44/56 m animation LOD (2/3/4 frame cadence), full 3D models/limb animations and human fog/HUD behavior remain intact; dynamic graphics quality reduction remains removed.

## What is new in 1.5.6

### Rev 112 — Shared resource index, placement/wildlife/visual spawn cuts

- **Shared incremental resource index (`World3ResourceIndex`):** eligible roots, per-gathered-category lists, 4 m static cell grid and moving-animal list; O(1) spawn/remove/carry/deplete/regrow/ownership/sapling-reclassify updates replace repeated ~1,765-node scans across AI query cache, economy kind cache, wildlife lists, bounds validation, placement validation and AI placement search. `AiResourceSelection` extracted; placement/wildlife/AI query caches reuse world lists.
- **AI/worker + building spawn cuts:** removed per-AI kind-cache rebuilds/resource rescans; building animators skip limb discovery, construction stage geometry is built lazily per stage, ambient static-model merge/decorate waits until constructed; prebatched unit/building visual templates (`UnitModelBatcher`, `BuildingEntity`) avoid rebuilding primitive meshes inside late-game spawn ticks.
- **Evidence:** headless 8p 180 s decision avg **0.347→0.271 ms** (p99 3.385→1.253), burst p99 **4.855→1.939** (>8 ms ticks 15→3), world tick avg 4.593→4.508, fingerprint `910793307` identical; clean X11 8p **16.97→15.99 ms / 73.80→80.68 FPS** (advance 8.84→7.82; AI/frame 1.82→0.66; stage.place max 16.14→6.67); 1000v1000 clean 39.70/39.94 ms / 26.16/25.74 FPS (world_advance 12.34/12.21; state_hash `956699790` identical).

### Rev 114 — 8-player AI late-game world/route/visual-performance wave

- **Incremental obstacles/clear cache:** `SkirmishNaturalObstacleFlat` per-cell flat buckets + `SkirmishLandClearCache` natural coverage counts/OBB overlay split + static prewarm remove recurring ~10.5 ms full 1,440-tree mask rebuilds; route/placement OBB indexes (`SkirmishObbSpatialIndex`), `SkirmishSpacingRectQuery`.
- **Route/world/presentation cuts:** `RouteBlockOverlay`/`RoutePlannerComponents`/`RoutePlannerLine` DDA free-cell line-clear + heuristic 2.0/assume-connected/all-free A* edge fast path + destination route reuse; pushout solid-blocker cell map; tower hostile cache/scratch; wildlife cached callables/result buffers/in-place boar filter; flat worker fatigue; deferred territory view refresh + territory panel spawn-flood filter; lazy Field site model.
- **Evidence:** paired headless 8p 480 s seed 4242 (`rev114_ai8_p7.log` → `rev114_ai8_p12.log`): four 120 s window tick averages **4.639→3.964 / 5.259→4.102 / 7.709→5.189 / 8.084→6.083 ms** (late-game -25%), `world_advance` probe **8.337→6.439 ms**, route avg **5.625→4.278** / max **18.624→14.158**, resolve max **11.39→0.194**, territory probe 2.16→0.27, fingerprint `912750744` stable.

### Rev 115 — Event-driven HUD refresh (minimap cadence unchanged)

- **No unconditional 10 Hz full HUD polling:** `match3_lifecycle.process` now calls only `refresh_selected_entity()` when a selection exists (selection card, order queue, train queue/progress, worker panel, rally, build hint); idle/no-selection runs zero full HUD refreshes. Progression sync is dirty/active-age-research gated (`is_progression_active`, resource/food/population/research/age/building signals mark dirty); event/UI refreshes no longer force minimap, relic 3D layer, territory HUD, combat-log snapshot or world-state reads; carry indicators update at 4 Hz; idle resource-insights fallback slows 1 s→2 s while its event bridge stays live; world signal refreshes coalesce to non-forced `refresh_hud(false)` (own worker-specialized contract kept immediate). Minimap keeps its own event bridge/idle cadence.
- **Evidence:** full suite **89 suites / 723 tests / 723 passed / 23,893 assertions**; idle full HUD polling **10 Hz → 0**, selected-only dynamic path 10 Hz retained.

### Rev 116 — AI seats skip HUD/minimap/fog work

- **Human-only fog grids:** fog viewers are limited to human roster seats (`SkirmishWorld.get_fog_viewer_ids`; legacy fallback seat 1); 1 human + 7 AI rasterises **8→1 grids**, all-AI **0**. AI player ids have no `FogGrid`; all world fog queries (`is_position_visible_to`/`is_position_explored_to`/`get_fog_state_at`/`is_entity_visible_to`) and auto-attack fast path bypass fog and report visible/explored. Roster/AI takeover reconciles viewers via `VisibilityService.set_viewer_ids` (retained human explored grids kept; takeover seat grid dropped; auto-attack visibility caches invalidated). Human fog and network per-human-viewer sync unchanged.
- **All-AI spectator has no HUD/minimap work:** `SkirmishMatch.has_local_human_viewer()` false for all-AI/spectator; `SkirmishHud.set_ai_only_view(true)` hides the HUD root, disables HUD `_process`/resource insights/territory panel/event bridge/thumbnail preload; combat-log and minimap-threat providers are not created; minimap hidden with auto-process/timer/refresh disabled; `match3_lifecycle`/`match2_hud_sync`/`match2_world_signals` skip selected/progression/carry/tutorial/providers/stats/toasts. Static spectator labels/banner, 3D territory/relic visuals, camera/pause and result overlay (HUD restored at match end) remain. Human vs AI matches keep full HUD/minimap/fog.
- **Evidence:** full suite **90 suites / 727 tests / 727 passed / 23,951 assertions**; headless `world_8p` perf run 6.679 ms avg (stored `bench_latest.json` 11.396 ms, different host/run).

### Rev 117 — AI hot-path unnecessary-work cuts

- **World/AI caches:** `is_ai_player` uses an O(1) roster AI bitmask; sorted hostile/allied id lists cached per player and cleared on roster change. AI query cache invalidates with a single flag rather than clearing 12 arrays every 30 Hz tick; hostile id lists and hostile unit/building snapshots load lazily (own-only workers/build/train/upkeep stages never copy enemy lists). AI planner/query/hero/combat code no longer calls fog visibility queries.
- **Scheduler/planner cuts:** `SkirmishAiManager` caches sorted controller ids; controllers with no shared stage budget take an idle-timer fast path preserving elapsed/timers/route stride (`note_idle_tick`) without cache invalidation or route-gate begin/charge. Economy planner builds field slots lazily and validates field buildings directly; colony planner caches the island-map predicate; `stage_naval` exits early on non-island maps; construction planner caches the seeded ordered build plan (reset-invalidated). AI-only spectator connects only result/relic/capture-site 3D visual world signals (human matches keep all 30).
- **Evidence:** sequential same-host headless 8p all-AI 90 s seed 4242: world tick avg **8.209→4.068 ms** (p95 12.099→6.011, p99 20.549→10.686, max 33.523→19.613; wall 22,239→11,007 ms), AI decision avg **0.499→0.266 ms** (p95 1.140→0.584, p99 2.850→1.836), world AI burst avg **0.909→0.386 ms** (p99 4.054→2.249, >8 ms ticks 2→0), fingerprint **`1340097304` identical**; full suite **91 suites / 729 tests / 729 passed / 23,978 assertions**.

## Verification

- Full suite at release tree: **91 suites / 729 tests / 729 passed / 0 failed / 23,978 assertions PASS** (`tests/run_tests.gd`).
- Content validator: **227 `.tres`, 9 registry maps / 182 entries, 0 errors / 0 warnings**. Code hygiene: **4/4 PASS**. `git diff --check` clean; release version strings synced (`project.godot` 1.5.6, Windows preset 1.5.6.0, Android code 14 / name 1.5.6, menu fallback `RELEASE  ·  v1.5.6`, `BuildInfo` examples).
- 8p all-AI 90 s probe: world tick avg **8.209→4.068 ms**, decision **0.499→0.266 ms**, burst p99 **4.054→2.249**, deterministic fingerprint unchanged.
- 1000v1000 X11 60 FPS target remains open (latest clean runs ~39.7–39.9 ms / ~25–26 FPS on the shared host; Rev 110/112 evidence retained). X11 8p/1000v1000 benchmarks were not rerun in Rev 115–117 headless waves; interactive Windows, physical Android device, real WAN soak and hardware-GPU Web profiling remain open/unverified.

## Builds and assets

The GitHub Release for `v1.5.6` publishes fresh builds from the version-bump push via `.github/workflows/release.yml`:

- **Linux x86_64 client:** `WarsOfZurna.x86_64` (embedded PCK)
- **Linux x86_64 dedicated server:** `WarsOfZurnaServer.x86_64` (WebSocket TCP 7000 default, optional ENet)
- **Windows x86_64 client:** `WarsOfZurna.exe` (unsigned portable; advisory Windows runtime smoke)
- **WebGL/Web bundle:** `WarsOfZurna-web.zip` (single-threaded WebGL 2; GitHub Pages `https://sulincix-other.github.io/game-test/`)
- **Android APK:** `WarsOfZurna-debug.apk` (or owner-signed when keystore secrets are configured), arm64-v8a + x86_64, version 1.5.6 / code 14
- **Integrity manifests:** `SHA256SUMS`, `RELEASE_ASSETS_SHA256SUMS`, `BUILD_INFO.txt` (records `version: 1.5.6`)

Hosted release verification (run IDs, target commit, published timestamp, asset sizes, smoke/CI/Pages results) is recorded in `docs/integration/github_release_pages.md` and `docs/RELEASE_CHECKLIST.md`. **Hosted result:** `release.yml` run **52991850661** completed **cancelled** — Resolve release decision, export/GitHub Release publish and Linux/server packaged smoke succeeded; the advisory Windows runtime smoke job was cancelled after ~20 min (unverified). `v1.5.6` is published latest (target `831d2ad`, 2026-12-31T15:37:57Z, 8 assets: x86_64 88,225,768 B, server 88,225,832 B, exe 116,942,568 B, web zip 20,522,573 B, debug APK 66,461,094 B, SHA256SUMS 440 B, RELEASE_ASSETS_SHA256SUMS 432 B, BUILD_INFO 788 B). CI run **52991850580** success; Pages run **52991850599** success; pages deploy **52992002823** success. Post-release visual/batching fixes and behind-building marker removal are in the unreleased Rev 119 commit and require the next patch (1.5.7) to ship.

## Known limitations

Authoritative list: [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md). Highlights: 60 FPS target still open (~25–26 FPS at 1000v1000 on the shared host); render/swap and world-tick residuals; unsigned portable desktop binaries + debug Android APK; LAN/self-hosted trust model; no resource exchange for zero-gold island AIs; AI threat/plan scans still run every 2 s per AI.
