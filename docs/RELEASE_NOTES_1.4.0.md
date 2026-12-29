# Wars of Zurna 1.4.0 — Release Notes

**Release date:** 2026-12-29 · **Version:** `1.4.0` (SemVer minor, build label `release`, menu stamp `RELEASE  ·  v1.4.0`) · **Engine:** Godot 4.8 stable (`4.8.stable.official.6b1d9928d`).

Wars of Zurna is a competitive hybrid **RTS + hero action** game: build a settlement from a minimal Town Center foothold, gather and manage an economy, raise counter-based armies, capture territory sites, and directly control a nation hero in third-person hero mode. It is a Skirmish-only product (local **Skirmish** plus dedicated-server **2–8 seat skirmish rooms** in **Multiplayer**) built with typed GDScript, low-poly medieval-fantasy procedural art/audio and no third-party assets/addons.

## What is new in 1.4.0

### Maps: 15 selectable types, distinct topologies and full JSON definitions

- **15 selectable map types = 13 concrete archetypes + `unknown`/`random` generator modes**, inspired by the layout variety of Age of Empires III official map previews so maps no longer feel like copies of each other:
  - New forest archetypes: **Woodland** (winding S-shaped edge-to-edge creek + 2 ponds, mixed groves), **Black Forest** (dense dark conifer biome, high-density forest/choke budgets, twin ridges/peaks + hidden tarns, scarce resources), **Pinewood** (rolling hill country with many hills/ridges + hill tarns, forests on slopes).
  - Reworked land/ocean identities: **Mainland Valley** (central lake + corner creek + fords), **Ponds Plain** (4-pond diamond ring, no river), **Twin Lakes** (two huge opposing lakes, wide central land corridor), **River Delta / Riverlands** (broad S-curved river cutting the map into two banks with 4 wide fords + oxbow ponds), **Highlands** (diagonal ridge chain with 2 passes + 2 tarns, no full river), **Badlands** (perimeter mesa ring + interior hills + small waterholes), **Desert Oasis** (mirrored twin pools/palm belt), **Marshlands** (bayou pools/channels leaving dry causeways, no river), **Island** (shared large central island + satellite islets), **Sea Archipelago** (4-island ocean layout requiring naval crossings).
  - **Unknown** (“?”) and **Random** (“?!”) mystery preview cards in the map selector; deterministic resolution from the match seed.
- **Distinct map-generation helpers** (`MapArchetypeLayouts`) and data-driven config fields (`river_fords`, `river_strategy`, `pond_layout`, `ridge_layout`, `mountain_layout`) with full validation.
- **Full `MapDefinition` JSON round-trip:** 16 synced records under `assets/maps/*.json` + `maps_library.json` (13 concrete layouts + authored `map.test_valley` + `unknown`/`random` mode JSON), including terrain seed/subdivisions, ridge passes, ford radius and strategic gold/stone clusters.
- 2D/3D map selection previews synced with the new silhouettes and mystery cards; new tests `test_map_forests`, `test_map_strategic_distinctness` (4/4, pairwise topology distance guard + unique identities + preview consistency), `test_map_generation_modes`, `test_map_json_loader`.

### 8th hero and start hero picker

- New hero **Stormcaller** (`hero.stormcaller`, ranger, `hero.ranger` model, four class abilities, starting relic `relic.mana_crystal`) — **8 hero definitions** total.
- `NationHeroCatalog` validates authored hero ids; `NationSelect` adds an **8-hero “Your Hero” picker** with nation-default automatic behavior, explicit selection persistence and a reset-to-default button.
- Local matches server-validate and spawn player 1's chosen hero; enemies keep their nation hero; invalid or forged option values fall back safely. Network per-seat hero selection remains a documented future item.
- Hero visual scale is now **0.80, equal to normal human units** (health-bar anchor 2.10 m, selection radius 0.55 m); mounted/siege/beast/ship/building scales unchanged.
- Test `test_hero_selection.gd` (4/4) and updated content validation (8 heroes).

### Single-player lobby with teams and Watch AI vs AI

- New **Local Skirmish** lobby (`scenes/menus/local_skirmish_lobby.tscn`) reached from the main-menu Skirmish card, visually and functionally aligned with the multiplayer lobby:
  - Player count **2 up to map-size capacity** (2/4/6/8), per-slot **human or AI** type, nation and team assignment, team modes **Free-for-all / 2 Teams / 3 Teams / 4 Teams**.
  - Map size, map type, seed (or Random), starting age (Outpost/Feudal/Castle/Imperial), starting resources multiplier, Fog of War / Map Explored / Auto-attack / Territory rules, and AI profile.
  - Full `MatchRoster` + all active nations + AI profile + map-size/active-player-count map generation wiring; rematch plan re-arm.
- **Watch AI vs AI (Spectate):** turns every active seat into AI (including player 1) and starts the match in spectator mode:
  - AI controllers run for every seat; local commands/selection issuance are locked, with a clear spectator banner, spectator result view (`AI 2 WINS`, draw, etc.) and camera pan/zoom/pause available.
  - Fog is intentionally locked to full visibility in all-AI view.
- Main-menu **Skirmish** now routes to this local lobby. CLI `--skirmish` direct launch and the online multiplayer lobby/server browser remain intact.
- Tests `test_local_skirmish_lobby.gd` and `test_local_skirmish_match_wiring.gd` cover UI, roster/team/player count, main-menu routing, map generation/spawns, AI controllers for every seat, and input locking.

### AI: diversified production/planning, immediate retarget, site hold

- New `AiArmyComposition` pure helper: seeded **combined-arms army patterns** (`cavalry_archer`, `spearman_siege`, `infantry_archer`, `cavalry_spearman`, `mixed_balanced`, `balanced_support`), resolved against currently trainable units with graceful fallback, enemy-role weighting from observed rosters, and deterministic per-wave variation. Production now cycles through composition members instead of repeatedly queueing a single top counter pick.
- Seeded per-match/profile/map planning: build-order permutation keeping core anchors first, role/map boosts (Stable/Archery Range/Workshop/Siege Foundry/support buildings, Dock on water maps), and seeded base placement angle offset.
- **Immediate retarget:** when an AI attack target/building is destroyed, the AI immediately acquires the next valid target on the same tick instead of waiting for the up-to-4 s attack timer; retreat, home-defense and site-guard cases remain protected.
- **Captured-site guard-post/hysteresis** and home-defense latch prevent AI home ping-pong; combined-arms waves are weighted by observed enemy roles.
- Tests: `test_ai_production_planning_diversity` (pure + real headless world mixed production, single-building cycling and wave variety), `test_ai_attack_retarget`, `test_ai_site_hold`, plus existing AI/strength/counter suites.

### Ditches, buildings, sheep and worker demolition

- **Ditch-edge stuck fix:** root cause was push-out using `body radius + 0.05 m` while movement collision blocks at exact `0.38 m`, plus route waypoints sitting at the exact collision radius of rotated corners. Push-out now uses exact movement-radius overlap/ejection; route waypoints are deterministically relaxed by `+0.16 m` around ditch OBBs while preserving bridge-deck waypoints and final destinations. Rotated-corner and close-edge probes pass 480/480; new `test_ditch_edge_navigation.gd` (6 tests).
- **New `World3BuildingPushoutService`:** live units are safely pushed out of buildings during placement/completion/upgrade with per-tick safety net; `test_building_unit_pushout.gd` (8/8).
- **Sheep owner ribbon:** removed the blue team-base disc ring under sheep; replaced with a 3D owner-color neck ribbon under `NeckPivot` that follows equipment/owner changes and animated-resource batching; `test_sheep_owner_ribbon.gd` (5/5).
- **Worker demolition of completed neutral wooden bridges and ditches (server-authoritative):**
  - New `World3DemolitionService` + `TASK_DEMOLISH` / `request_demolish(player_id, worker_ids, target_building_entity_id)`: validates target is an alive completed neutral ditch/wooden bridge, own living land workers, reach/edge distance, match live state, duplicates/rate limits; deterministic multi-worker progress (hammer tool animation); completion removes target through existing building-death cleanup path (route invalidation, ditch water recompute, bridge relocation, selection/removal events, natural flags freed); interruption/death/target loss resets cleanly.
  - **UI:** Worker tab **Dismantle** tile (hammer icon, disabled reason tooltip), `MODE_DEMOLISH` target mode with hammer cursor/hints, direct right-click on neutral bridge/ditch, `Delete` shortcut, live progress/percent/ETA and feedback, Help row.
  - **Network:** strict **40th action `demolish`** (`worker_ids` + `building_entity_id`) through codec/executor/intents/input/client/room simulation; neutral natural bridges/ditches mirrored in interest snapshots and removal events. Network HUD shows mirrored “Dismantling…” status (exact percent/ETA remains local-only).
  - Tests `test_worker_demolition_world.gd` (6/6), `test_worker_demolition_ui.gd` (4/4), updated codec 40-action tests.

### UI/UX: icon-first, less text, language-independent play

- Shared procedural, cached **icon glyph system** (`UiGlyphCatalog`, `UiGlyphIcons`, `UiIconHelper`) covering universal glyphs (play, spectator eye, AI/robot, human, players, team shield, nation flag, map/compass, dice/random, seed, age progression, resources, settings gear, help, quit, back, close, check/on, cross/off, swords, territory, sound/music, accessibility, controls, restart, surrender, lock, chat, hero classes) with forwarding to existing HUD icon keys. No binary icon assets added.
- **Main menu:** icon top-bar buttons, large Skirmish/Multiplayer icons, long feature paragraphs replaced with compact 3-column icon tiles with 2–4 word captions + tooltips, shortened hero copy.
- **Local Skirmish lobby:** player/AI/spectator-eye/team-shield/nation/map/compass/dice/age/resource/AI-profile icons, rule toggles with clear on/off/lock icon + color state, shortened hints.
- **Nation select:** hero-class icons on the 8-hero picker, nation emblems, trait icons, Default dice/random/reset, start/back icons.
- **Pause / Settings / Help:** icon-led chrome and tabs; Help Codex gains an **Icon Legend / Quick Reference** section teaching resources, unit roles, commands, map/rules cues, stances and ages purely with icon + short label.
- **In-game HUD:** icon-dominant resource/objective/idle-worker/command tile/cost/lock/chat/under-attack/tutorial/controller hint keycap badges with short captions, tooltips and accessible names; Dismantle tile preserved.
- Tests `test_ui_icon_ux.gd` (10 tests); X11 screenshots captured and inspected for clipping/overflow at 1600×900.

### Performance: Rev 90–92 post-1.3.0 optimization waves

Full 3D unit models and limb/pose animations remain enabled at every quality/adaptive level — no 2D/billboard/static-impostor rendering or animation-disabling shortcuts.

- **1000v1000 X11 (2008 mixed 3D units, RX 7900 XT, OpenGL Compatibility, 1280×720):**
  - Rev 91: 162.6 ms avg / 6.41 FPS (draw calls 1,301→539, shadow casters 1,543→109, processing nodes 2,576→30).
  - Rev 92: baseline 182.3 ms / 5.69 FPS → **125.6 ms avg / 8.53 FPS** (p50 114.4, p95 190.3; `world_advance` 43.2→32.4 avg/25.2 p50; identical deterministic state hash `1588333385`).
  - 500v500 X11: baseline 114.2 ms / 9.67 FPS → **88.6 ms avg / 12.81 FPS** (p50 76.8, p95 174.6).
- **Rev 90–92 key cuts:** event-driven presentation/HUDs & processing-node census; collapsed static resource surfaces + animated resource MultiMesh (shadow casters 1,543→109); adaptive low-end quality governor (presentation-only; restores >45 FPS; manual choice wins; full 3D/animations always on) + low-end hardware detector; benchmark frame-breakdown/node/world probes; animation direct entity field fast path + idle-blend/attack pose caches + `SkirmishAnimationReaders` (22.1→20.2 ms); health bars one quarter-pass/frame (node 18.1→4.1 ms); behind-building markers conservative prism AABB prefilter (19.9→6.3–6.9 ms); VFX pooling; culling packed planes/camera cache/0.25 s mass refresh; MultiMesh `set_instance_transform/color` writes 8.4× faster per write; validated hero cache (2.77→0.05 ms/tick); territory per-team snapshot (2.78→2.05 ms/tick); headless 2000-unit tick ~20.3 ms.
- **60 FPS target is still open:** 1000v1000 at 8.53 FPS is ~7.5× over the 16.67 ms budget. Remaining costs are documented in `docs/performance/post_1_3_0_optimization.md` (animation ~17–20 ms, unit MultiMesh ~9–12 ms, world tick ~25 ms p50 with AI/fog spikes, health bars ~4 ms, markers ~6 ms, culling ~4–7 ms, HUD/engine residual, render/swap ~7.4 ms).

## Builds and assets

The GitHub Release for `v1.4.0` publishes fresh builds from the version-bump push via `.github/workflows/release.yml`:

- **Linux x86_64 client:** `WarsOfZurna.x86_64` (embedded PCK)
- **Linux x86_64 dedicated server:** `WarsOfZurnaServer.x86_64` (WebSocket TCP 7000 default, optional ENet)
- **Windows x86_64 client:** `WarsOfZurna.exe` (unsigned portable; advisory Windows runtime smoke)
- **WebGL/Web bundle:** `WarsOfZurna-web.zip` (single-threaded WebGL 2; GitHub Pages target `https://sulincix-other.github.io/game-test/`)
- **Android APK:** `WarsOfZurna-debug.apk` (or owner-signed `WarsOfZurna.apk` when release keystore secrets are configured); version `1.4.0`, version code `7`, arm64-v8a + x86_64
- **Integrity manifests:** `SHA256SUMS`, `RELEASE_ASSETS_SHA256SUMS`, `BUILD_INFO.txt` (records `version: 1.4.0`)

Metadata updated for this release: `project.godot` `config/version="1.4.0"`, Windows preset `file_version`/`product_version="1.4.0.0"`, Android `version/code=7` / `version/name="1.4.0"`, main menu `RELEASE  ·  v1.4.0` / `Release 1.4`, release notes selected dynamically from `docs/RELEASE_NOTES_<version>.md`.

## Known limitations

The authoritative list is [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md); highlights for this release:

- **Performance target still open:** 1000v1000 X11 GUI is **8.53 FPS / 125.6 ms** and 500v500 is **12.81 FPS / 88.6 ms** — not the requested 60 FPS; optimization continues under the strict full-3D/animation rule.
- **Gameplay/network residuals:** enemy health bars combat-only filtering still open; network per-seat hero selection not replicated; network demolition HUD lacks exact per-target percent/ETA; spectator AI-vs-AI intentionally uses full visibility; local lobby full scene-reload rematch is code-wired but visually only embedded-restart tested.
- **Map generation:** heaviest layouts (`black_forest`, `riverlands`, `badlands`) can take several seconds per map in headless 4-player generation; the multiplayer validator’s central-open-plain rule prevents literal central forest walls/butte in `black_forest`/`badlands`.
- **UI residuals:** online lobby/server-browser icon pass not applied; nation roster B/U badges remain text; screen-reader/virtual-keyboard and 1280×720 physical minimum-text/contrast audit remain open.
- **Architecture:** two grandfathered facades remain above 1,000 lines (`skirmish_world.gd` 6,547 / `skirmish_hud.gd` 1,197); all other scripts ≤1,000 lines (`main_menu.gd` 999).
- **Distribution/product boundaries unchanged:** Linux/self-hosted LAN trust model, unsigned portable desktop binaries, debug/test-signed Android APK only, Windows interactive runtime unverified locally, no accounts/TLS-inside-server/matchmaking, Web browser click-through/3-surface soak unverified, hardware-GPU Web/mobile profiling pending.

## Verification summary

- Full suite `tests/run_tests.gd`: **70 suites / 655 tests / 655 passed / 0 failed / 17,296 assertions PASSED**.
- Content validator: **PASSED** — 226 `.tres`, 9 registry maps / 182 entries, 0 errors / 0 warnings.
- Code hygiene (last): **4/4 PASS**.
- Editor class-cache/import refresh: exit 0.
- Release-specific validation: version strings across `project.godot`, `export_presets.cfg`, `BuildInfo`, main-menu scene; `git diff --check` clean; `docs/CODEBASE_MAP.md` regenerated and `--check` clean.
- X11 screenshots inspected: `/tmp/opencode/icon_main_menu.png`, `icon_local_lobby_watch_ai.png`, `icon_nation_select.png`, `icon_pause_menu.png`, `icon_help_legend.png`, `icon_skirmish_hud_worker.png`, `map_select_12.png` (15 cards + mystery cards), `maps_render/all_maps.png`, `rev92/bench_1000_rev92_final2.png`, `rev92/bench_500_rev92_final2.png`.
- Hosted release verified: `.github/workflows/release.yml` run [52607971457](https://github.com/sulincix-other/game-test/actions/runs/52607971457) success — `v1.4.0` published latest at https://github.com/sulincix-other/game-test/releases/tag/v1.4.0 with 8 assets, Linux client + dedicated server packaged smoke PASS and advisory Windows runtime smoke PASS; CI run [52607971505](https://github.com/sulincix-other/game-test/actions/runs/52607971505) success; Pages (WebGL) run [52607971465](https://github.com/sulincix-other/game-test/actions/runs/52607971465) + pages deployment [52608168537](https://github.com/sulincix-other/game-test/actions/runs/52608168537) success (Pages URL HTTP 200).
