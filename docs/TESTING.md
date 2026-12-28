# Testing — Bannerfall

`AGENTS.md` §15 defines the testing strategy and reporting rules; §0.2/§15.3 defines the **test-efficiency rule**. This document explains how to validate the project today, what is covered, and what is not yet testable. Truth reset 2026-12-28 against HEAD `5aa0160` (scorecard rev 50, 88.0/100): **333 headless test suites** (207 unit + 126 integration), 5 multi-process E2E shell runners (6 `*_runner.gd` scripts), 389 scripts, 23 scenes, 216 data resources, 43 InputMap entries (41 managed game actions + built-in `ui_accept`/`ui_cancel`).

Engine binary used in all commands: `/home/a/test/Godot_v4.8-stable_linux.x86_64` (Godot `4.8.stable.official.6b1d9928d`).

## Test-efficiency rule (mandatory)

- Use **targeted** checks first: the single test suite or `SUITES="..."` selection relevant to the change.
- When a test fails, rerun **only the failing test / test method** (or the single small suite containing it when unavoidable). Never rerun the whole batch or already-passing suites just to confirm a fix.
- Do not loop identical failing runs; record the exact failing assertion/line and report it.
- Full-suite runs are for release gates/periodic baselines only (see `docs/RELEASE_CHECKLIST.md`), not after every small edit.
- Current tooling granularity: `tests/run_suites.gd` takes comma-separated `SUITES=` (or `TEST_SUITES=`) suite paths and supports **single-method reruns** via `TEST_FILTER=` (exact name or suffix, comma-separated; selection helper `tests/framework/test_selection.gd`, tested by `test_test_runner_filter.gd`). If no method matches, the runner prints `RESULT: NO TESTS MATCHED TEST_FILTER` and exits 1.
- Run `tests/unit/test_code_hygiene.gd` **last** after code edits (or as its own targeted run).

## Automated checks

```bash
# 1. Import / parse check (refreshes .godot cache and global class_name cache)
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import

# 2. Targeted suites (checked-in helper; comma-separated res:// paths in SUITES)
SUITES="res://tests/unit/test_release_config.gd,res://tests/unit/test_main_menu.gd" \
  timeout 180 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd

# 2b. Rerun ONLY one failing method (exact name or suffix; never whole batch on a fix)
SUITES="res://tests/unit/test_release_config.gd" \
TEST_FILTER="test_release_manifest_script_is_executable_and_checksum_ready" \
  timeout 180 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd

# 3. Full headless unit + integration suite (release gate; exits non-zero on failure; discovers 333 suites at HEAD)
timeout 600 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tests/run_tests.gd

# 4. Content validator (data integrity incl. building prerequisite graph, AI reachability)
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tools/run_content_validation.gd

# 5. Local fast gate (import, validator, 12 fast unit suites, shared-HUD parity, hygiene LAST)
bash tools/run_fast_checks.sh

# 6. Release export + checksums + packaged smoke (existing binaries: SMOKE_REBUILD=0)
tools/export_all.sh
tools/release_manifest.sh
(cd build && sha256sum -c release/SHA256SUMS)
SMOKE_REBUILD=0 tools/release_smoke.sh

# 7. Real multi-process ENet tests (not discovered by run_tests.gd)
bash /home/a/test/game/tests/multiplayer/run_dedicated_server_test.sh
bash /home/a/test/game/tests/multiplayer/run_dedicated_reconnect_test.sh
bash /home/a/test/game/tests/multiplayer/run_chat_network_test.sh
bash /home/a/test/game/tests/multiplayer/run_skirmish_room_test.sh
bash /home/a/test/game/tests/multiplayer/run_network_skirmish_match_test.sh

# 8. Run the game (interactive)
/home/a/test/Godot_v4.8-stable_linux.x86_64 --path /home/a/test/game
```

- `res://tests/run_tests.gd` runs headless without a window/renderer/audio device. It discovers `tests/unit/test_*.gd` and `tests/integration/test_*.gd` (alphabetical), runs every `test_*` method through `reset_test_state` → `before_each` → test → `after_each` → `cleanup_root_nodes`, prints per-test results and totals, prints `RESULT: PASSED`/`RESULT: FAILED`, and exits non-zero on any failure or load error. It does **not** discover `tests/multiplayer/`.
- `res://tests/run_suites.gd` runs only the `SUITES="res://...,res://..."` suites (or `TEST_SUITES`) with the same lifecycle and optional `TEST_FILTER` method selection (handy for targeted checks during concurrent work).
- The runners set the root window to the project base viewport (1600×900) so HUD/camera geometry and simulated clicks match desktop coordinates.
- The multiplayer scripts launch real headless Godot processes on localhost, wait for pass markers, and fail on non-zero exit or engine/script errors. Logs go to a fresh `/tmp/opencode/...` directory.
- Run the import check after adding/renaming scripts, scenes or resources so `class_name` types resolve.
- Automated logic tests need no display, GPU or audio device. Visual checks are manual/screenshot based (`DISPLAY=:2` is available on the development machine; e.g. `/tmp/opencode/capture_*` scripts or `tools/capture_screenshots.gd`).

## Current status honesty (read before reporting)

- **Do not assume the full suite passes.** At HEAD `5aa0160` the repository has 333 suites added rapidly by parallel workstreams. Historical stale fixtures (`test_auto_attack_world`, `test_skirmish_world`, `test_fog_exploration_world`, `test_skirmish_hud_resource_panel`, `test_skirmish_match` and others) were fixed via targeted reruns or verified passing as recorded in `docs/integration/testing_ci.md` §8, followed by AI/map/perf follow-up slices whose owned suites passed per scorecard rev 49/50. A fresh **full-suite green run at HEAD has not been demonstrated** and was not performed for this release/docs pass; heavy suites can still take minutes.
- A full-suite run was **not** performed for this release/docs truth reset. Verified in this pass: fresh-clone import + headless menu boot (PASS), content validator PASS, targeted `test_release_config.gd`, clean-clone export/checksum/smoke PASS (`docs/integration/release_readiness.md`). Always re-run and report exact observed numbers rather than copying historical counts.
- Historical snapshots: duel-removal validation (2026-12-27) observed 168 suites / 1214 tests; TEST-CI fast gate observed `SUITES: 102 tests, 0 failed` on its fast unit subset (final hygiene blocked then by another in-flight file); release-export verification observed targeted `test_release_config` + `test_main_menu` green. Treat these as historical, not current proof.
- When a suite fails for a file owned by another active agent, report it as a known in-flight failure with file/line; do not weaken assertions or claim completion.
- **Known test-isolation leak (historical):** `test_integrated_command_menu.gd` immediately before `test_nation_select.gd` could leave the root content-scale at 1280×720 and fail the latter's layout assertion; run `test_nation_select` alone/with its own group if triaging. Fix belongs to the owning HUD/test files.
- **Windows runtime** is never exercised by headless Linux checks (`docs/RELEASE_CHECKLIST.md` records this as a release gap, not a pass). `.github/workflows/release.yml` contains an advisory `windows-latest` runtime smoke job (`continue-on-error`, untested locally).

## Headless test coverage today (representative areas)

| Area | Representative suites | What is covered |
|---|---|---|
| Core settings/accessibility/audio | `test_game_settings.gd`, `test_settings_menu.gd`, `test_accessibility_options.gd`, `test_key_binding_service.gd`, `test_key_rebinding_ui.gd`, `test_audio_in_match.gd`, `test_audio_cue_service.gd`, `test_music_director.gd`, `test_ambience_director.gd` | 21 persisted keys/defaults/snapshot/clamping/save-load-invalid fallback/reset; UI scale/text size/colorblind/reduced motion/toast/tooltip; key rebinding/conflicts/swap/persistence; audio buses Master/Music/SFX, live sliders, pause duck/music directors; overlay layout at 1600×900 & 1280×720 |
| Domain content & data | `test_content_models.gd`, `test_hero_domain.gd`, `test_roster_wave2/expansion.gd`, `test_nation_definitions.gd`, `test_skirmish_definitions.gd`, `test_food_resource.gd`, `test_ability_definitions.gd`, `test_relic_definitions.gd`, `test_building_prerequisites.gd`, `test_building_tiers.gd`, `test_map_archetypes_config.gd`, `test_map_count_expansion.gd`, `test_content_validator.gd`, `test_qa_content_integrity.gd` | Definitions load/validate, **69 units / 46 buildings / 22 techs / 4 ages / 16 abilities / 8 relics / 3 sites / 10 archetype configs (216 `.tres`)**, roles/models (126 keys), distinctness, prerequisite graph, tier gating, validator semantic checks, AI plan reachability |
| Domain combat, orders & rules | `test_combat_rules.gd`, `test_counter_rules.gd`, `test_combat_stance.gd`, `test_formation_rules.gd`, `test_auto_attack_rules.gd`, `test_order_queue.gd`, `test_order_rules.gd`, `test_morale_rout_rules.gd`, `test_siege_amphibious_rules.gd`, `test_transport_rules.gd`, `test_damage_matrix.gd`, `test_conversion_rules.gd`, `test_territory_rules.gd`, `test_unlimited_match_rules.gd`, `test_passive_income_rules.gd` | Range/damage/hostility math, counters/damage matrix/armor/tags, stances, formations, auto-attack, attack-move/rally rules (pure), command queue semantics/Shift/JSON round-trip (pure; wiring pending), transport capacity/cargo rules, morale/siege/amphibious/conversion, territory rules, unlimited time-limit coercion, conditioned passive income/Field aura math |
| Domain world/maps/heroes | `test_map_domain.gd`, `test_map_generation.gd`, `test_map_size_presets.gd`, `test_multiplayer_map_generation.gd`, `test_map_archetypes.gd`, `test_map_island_expansion.gd`, `test_map_events.gd`, `test_weather_definitions.gd`, `test_diplomacy_state.gd`, `test_trade_network.gd`, `test_hero_progression.gd`, `test_hero_ability_tree.gd`, `test_hero_rpg_rules.gd`, `test_hero_rpg_service.gd`, `test_relic_gallery_provider.gd`, `test_guided_tutorial_model.gd` | Terrain height/query fields, deterministic seeded/archetype/size map generation incl. 10 archetypes/mountains/hills/open-space/resource/tree coverage, weather/events/terrain effects, hero RPG/relic/XP rules, guided tutorial model, tech/age trees |
| Application services | `test_hero_command_service.gd`, `test_combat_service.gd`, `test_duel_match_service.gd`, `test_visibility_service.gd`, `test_fog_grid.gd`, `test_technology_service.gd`, `test_technology_graph_v2.gd`, `test_skirmish_ages.gd`, `test_skirmish_technology.gd`, `test_skirmish_tech_bonuses.gd`, `test_skirmish_drill.gd`, `test_skirmish_fortifications.gd`, `test_building_tiers_world.gd`, `test_garrison_alarm_world.gd`, `test_passive_income_world.gd`, `test_worker_specialization.gd`, `test_economy_layers.gd`, `test_field_state.gd`, `test_harvest_logic.gd`, `test_territory_world.gd`, `test_hero_skill_rules.gd`, `test_hero_skill_service.gd`, `test_hero_skills_world.gd`, `test_hero_recall_world.gd`, `test_hero_rpg_world.gd`, `test_nation_hero_world.gd` | Command validation, combat ticking, worker/production/tech/age/tier rules, visibility/fog, prerequisites, territory world, hero skills/mount/recall, **live hero XP/levels/relics**, garrison alarm, passive income conditions, nation heroes, simulation determinism |
| AI | `test_duel_ai_controller.gd`, `test_strategic_planner.gd`, `test_threat_assessor.gd`, `test_counter_production.gd`, AI scenario suites | Intent-only AI behavior, deterministic build orders/timings (AI-RECOVERY Feudal/Castle pacing, Field/trade/tier plan), counter selection, hero defensive opening, relic policy |
| Networking & dedicated | `test_network_protocol.gd`, `test_dedicated_*.gd`, `test_room_registry.gd`, `test_room_roster_settings.gd`, `test_skirmish_room_simulation.gd`, `test_skirmish_net_sync.gd`, `test_network_match_mirror.gd`, `test_hero_rpg_network.gd`, `test_garrison_alarm_network.gd`, `test_reconnect_policy.gd`, `test_reconnect_overlay.gd`, `test_chat_policy.gd`, `test_chat_history.gd`, `test_chat_rate_limiter.gd` | Rate limiter, snapshot/wire build/parse/malformed rejection, fog/interest filtering, compact frames ≤1064 B, **29-action** codec/executor, `FLAG_HERO_RPG` wire + events, request-id dedupe/stale, room registry/roster settings, unlimited match options coercion, reconnect/token policy, chat policy/history/limiter |
| Presentation & menus | `test_main_menu.gd`, `test_nation_select.gd`, `test_game_setup_page.gd`, `test_map_select*.gd`, `test_qa_menu_clicks.gd`, `test_camera_controller.gd`, `test_input_map.gd`, `test_key_binding_service.gd`, `test_settings_menu.gd`, `test_accessibility_options.gd`, `test_accessibility_world_cues.gd`, `test_help_flow.gd`, `test_help_overlay.gd`, `test_hud_inspect_menu.gd`, `test_inspect_content_builder.gd`, `test_guided_tutorial_match.gd`, `test_ui_copy_hygiene.gd`, `test_network_skirmish_match.gd`, `test_shared_hud_parity.gd`, `test_hero_rpg_hud.gd` | Menu buttons/focus/navigation/CLI parsing, **43 InputMap entries** (41 managed + ui_accept/ui_cancel), camera rig, setup/seed/10-map selection, Help/Inspect (character guide, relic pages, tiers), guided tutorial, accessibility cues/settings, copy hygiene, network match scene, local-vs-network HUD parity |
| Skirmish integration | `test_skirmish_world.gd`, `test_skirmish_match.gd`, `test_skirmish_hud_*.gd`, `test_fog_of_war_world.gd`, `test_auto_attack_world.gd`, `test_building_progression.gd`, `test_building_tiers_world.gd`, `test_skirmish_naval.gd`, `test_priest_conversion_world.gd`, `test_harvest_world.gd`, `test_qa_hud_real_clicks.gd`, `test_sheep_domestication_world.gd`, `test_wild_animals*.gd`, `test_garrison_alarm_world.gd`, `test_hero_rpg_world.gd`, `test_territory_world.gd` | World placement/build/train/research/combat/capture, Town Center start, HUD layout/clicks/command menu/result panel, fog/auto-attack, naval/conversion/harvest/livestock/fields, hero mode/ballistics/RPG, building tiers, garrison alarm, transport |
| Dedicated rooms, chat & multiplayer E2E | `tests/multiplayer/run_{dedicated_server,dedicated_reconnect,chat_network,skirmish_room,network_skirmish_match}_test.sh`, `test_dedicated_ui_scenes.gd`, `test_dedicated_reconnect_flow.gd`, `test_chat_relay.gd`, `test_chat_ui_wiring.gd` | Real headless server + clients on localhost: duel room flow/reconnect/chat relay, 2–8 seat room simulation with 2 clients + AI seat, lobby handoff + shared-HUD networked match with 2 clients; fail on non-zero exit or engine/script errors |
| Release & performance | `test_release_config.gd`, `test_perf_bench.gd`, `test_onboarding_hints.gd`, `test_test_runner_filter.gd` | Presets/scripts/BuildInfo/.gitignore/README+RELEASE docs; **release.yml/manifest/artifacts docs checks**; perf benchmark percentile/budget/markdown math; onboarding hints; single-method filter |
| Hygiene (run last) | `test_code_hygiene.gd` | Typed public functions, no `print(`/TODO/FIXME/HACK under scripts/tests, 1000-line budget for new scripts (grandfathered large files in `LEGACY_LARGE_SCRIPTS`), discoverability |

Exact suite counts and current pass/fail status must be re-observed when running; some suites listed above may be split/renamed by active workstreams.

## Not available yet / not covered

- **CI hosted runs:** `.github/workflows/ci.yml` (fast-checks + manual release-smoke) and `.github/workflows/release.yml` (artifacts/checksums/Linux-server smoke + advisory Windows smoke) exist and parse as YAML locally, but no hosted GitHub run is recorded as verified in repo evidence; the `windows-smoke` job is advisory (`continue-on-error`) and untested locally.
- **Windows/macOS/console runtime:** Windows `.exe` export is **not executed** on Linux (no Wine); `.github/workflows/release.yml` provides an advisory Windows runtime job path that awaits its first verified green run. macOS/console have no presets.
- **8-seat human E2E / soak:** 2-client match E2E and 3-client sync/reconnect E2E exist; 8 human clients, long soak, latency/jitter/packet-loss injection are not automated.
- **Security fuzz/negative corpus:** individual validation tests exist, but no systematic negative fuzz corpus for wire/snapshot/settings/chat/rate-limit categories was verified at HEAD.
- **Hero RPG remaining:** live XP/levels/relics are covered by unit/world/network/HUD tests; multi-relic snapshot, 3D pickup markers, morale aura resolver and 2-client relic E2E remain open.
- **Balance loop freshness:** last complete balance run predates COMBAT/mountains/HERO-RPG/AI/unlimited changes; rerun pending.
- **Performance:** latest full 4×/10-map baseline (`docs/PERFORMANCE_BASELINE.md`, clean `8bf158a`, doc commit `f112d35`) passes world ticks 2p/4p/8p avg/P95 (8p 28.51/31.88 ms, max 34.57 slightly over 33.3), route P95 153 ms and compact 1018 B, but **fails** `match_scene_2p` (avg 32.05 ms; deterministic 8.14 s first-route frame-35 spike) and 8p net frame build (keyframe 54.35/delta 56.01 ms > 50 ms); map prewarm cold 3.31 s/warm 51.7 ms (cold > 2 s target). PERF-4X fix queued after command-layer; app CIs do not enforce the perf gate.
- **Automated visual/audio assertions:** screenshots and audio checks are manual/advisory; audio PCM integrity is measured by `tools/verify_audio_integrity.gd`/tests, but there are no pixel-diff assertions or human listening/network audio parity verification.
- **Command layer live wiring:** attack-move/Shift queue/patrol/formations are tested as pure modules only; live world/input/HUD behavior is not tested because wiring is pending at HEAD.
- **Single-method test filter:** available via `TEST_FILTER` + `TEST_SUITES`/`SUITES` in `run_suites.gd` and targeted mode of `tools/run_fast_checks.sh`.

## Manual test checklist

### Main menu, settings, nation select, game setup

- [ ] Launch opens main menu with **Skirmish vs AI**, **Multiplayer**, Help, Settings, Quit and version stamp `PROTOTYPE · v0.1.0`; no script errors in output (headless exit logs only the known 2 ObjectDB leaked warning).
- [ ] Help opens over the menu (blocks clicks behind it), has 8 sections + search, controls labels match current bindings, Esc closes.
- [ ] Settings opens over the menu (blocks clicks); Game tab shows display/camera/audio/interface/accessibility controls incl. Master/Music/SFX sliders with `%` labels; changes apply live and persist; Reset Defaults restores 100% and engine/file state; Controls tab lists all 41 managed game actions, rebind/capture/conflict/swap/reset work and key chips update Help; Esc closes.
- [ ] All tabs fit 1600×900 and 1280×720 without clipping or scrolling.
- [ ] Skirmish vs AI → Nation Select (4 nations, Random, strengths/weaknesses, unique roster, nation hero preview, map size/seed summary, Game Setup button); Game Setup changes map type (10 archetypes via Map Select with 3D previews), map size (5 chips: duel/four/six/eight/huge), seed (Random/Roll/fixed), Fog of War, Map starts explored, Auto-attack, Starting Age; Start Skirmish uses chosen settings.
- [ ] Passing removed/unknown launch flags (`--host`, `--join=127.0.0.1`, `--port=7000` without `--dedicated-server`) shows an inline error and stays on the menu; Quit exits cleanly.

### Skirmish vs AI (local)

- [ ] Scene loads with Town Center, 2 Workers, 1 Militia, nation hero, enemy base, HUD resources/population/command menu, minimap, territory panel (Elapsed + `No time limit`, score target 600, three sites), no repeated errors.
- [ ] Camera pan/zoom/rotate/drag/focus work; click/box/Shift select own units; control groups 1–5 assign/recall; `.` cycles idle workers; Ctrl+A/F2 selects army; clicking UI never issues world commands.
- [ ] Right-click moves/gathers/attacks/help-builds/sets rally/delivers; workers gather wood/stone/gold/food, hunt/fish/livestock/trade, build from command menu (`B`, ghost preview, invalid red state, cancel Esc/right-click), drill/specialize; invalid requests show feedback and spend nothing.
- [ ] Town Center trains Workers, advances ages, hosts research and paid hero recall; Resource Camp/House/Barracks/etc. respect costs, prerequisites (dimmed tiles with missing reason), population and age; wall drag lines build sequentially; rotated gates/walls work.
- [ ] Hero mode (`T`): third-person camera, WASD/mouse look, Shift sprint, LMB strike / ranged hold-RMB aim reticle + ballistic shot, hero skills 1–4 (Warhorse mount/dismount, Mend, Retinue, nation skill), paid recall after death; `T`/Esc returns to RTS. Hero XP/levels 1–10, relic pickup/drop/effects, HUD level/XP/relic line and Inspect relic pages work; level-up preserves damage taken.
- [ ] Guided tutorial panel shows option-adaptive 10-step objectives, can hide/skip/reopen/complete and persists in `user://guided_tutorial.cfg` without affecting balance/rewards.
- [ ] Building tiers: Barracks/Archery Range/Stable upgrade per-instance to Veteran (Feudal) / Elite (Castle), family-aware tech/age checks and Inspect tier rows work; 1×1-tile wall drag builds a contiguous line and stops before gaps; transport ships embark non-siege land units by right-click and land them at shore/dock/ford, capacity scales 5→8→12 with Dock techs, Cargo X/Y shown.
- [ ] Garrison alarm (`G`) shelters eligible workers inside Town Center/defensive tower aura, releases them safely after calm, and is available as the 29th network action.
- [ ] Combat: soft counters, stances (`V`), auto-retaliation, towers, naval, conversion, healing; fog/auto-attack match rules only change at match start (not from in-match Settings).
- [ ] Unlimited match: HUD shows elapsed time and `No time limit`, never a countdown/time warning; victory by destroying enemy Town Center, or first team strictly reaching score target, or sudden death on a tie; result overlay shows reason/mini-stats/Duration, Rematch (Enter) and Return to Menu (Esc) work; Pause → Surrender confirms and shows resign result.
- [ ] Help (`F1`) pauses and closes with Esc; combat log (`L`) shows enemy-filtered entries; right-click HUD tiles/selection card opens InspectOverlay and blocks world input; H toggles HUD.
- [ ] Known mapped-only actions (`R` attack-move, Shift queue) do not corrupt state.

### Multiplayer (dedicated server, skirmish rooms)

- [ ] Start dedicated server (`tools/start_dedicated_server.sh 7000 16`) or exported `build/BannerfallServer.x86_64 --headless -- --port=7000 --ready-file=...`; main menu **Multiplayer** opens server browser; connect to `127.0.0.1:7000`, create skirmish room; lobby shows 8 seats, host controls (map size/type/seed, teams, nations, AI/open/closed seats, starting age, rules, territory score target; no match-clock option), embedded 5-line chat, Ready/Start/Leave.
- [ ] Add AI / close seats; second client joins; non-host sees read-only settings; ready-up starts when all humans ready and roster valid; both clients hand off peer-preservingly to `network_skirmish_match.tscn` with the same `SkirmishHud` as local play.
- [ ] In match: resources/pop/age/research/queue/selection/build/train/research/upgrade/hero skills/recall/minimap/territory/result work through the shared HUD; both clients see identical authoritative outcomes; hidden enemies absent under fog; invalid/forged/duplicate commands rejected; chat works (ALL/TEAM, rate-limit notice, history on join/resume).
- [ ] Disconnect mid-match: remaining client sees paused countdown; reconnect within grace resumes with fresh snapshot; grace expiry converts seat to `AI · <name>` and unpauses; explicit leave forfeits with result to remaining humans; rematch readiness/return flow works.
- [ ] Legacy duel room path (`Create Room` / 1v1 compatibility) still connects/plays/rematches/reconnects per `docs/DEDICATED_SERVER.md`; 3-client/8-seat scenarios remain manual/soak targets.

### CLI, export & release

- [ ] CLI shortcuts `--skirmish [--nation --enemy-nation]`, `--gallery`, `--dedicated-server [--port --max-rooms --max-players --ready-file --verbose]` work; `--host`/`--join`/bare `--port` rejected; `--max-rooms`/`--ready-file`/`--verbose` require `--dedicated-server`.
- [ ] `tools/export_all.sh` writes Linux client, Windows client, Linux dedicated server; `tools/release_manifest.sh` writes `build/release/SHA256SUMS` + `BUILD_INFO.txt`; `(cd build && sha256sum -c release/SHA256SUMS)` reports 3× OK.
- [ ] `SMOKE_REBUILD=0 tools/release_smoke.sh` prints `RELEASE SMOKE PASSED` with exported Linux client menu/skirmish boots and dedicated server ready-file/bind checks (see `docs/RELEASE.md` §7 for expected warnings and exit codes).
- [ ] Windows runtime smoke (manual or `.github/workflows/release.yml` advisory `windows-smoke` job): on a Windows 10/11 x86_64 host run `Bannerfall.exe --headless --quit-after 45` and `Bannerfall.exe --headless --quit-after 180 -- --skirmish --nation=aurelith --enemy-nation=ironvale`, check exit 0 and no engine/script error lines; record result in `docs/RELEASE_CHECKLIST.md`. **Not run locally at HEAD (no Wine/Windows host).**

## Performance benchmarks and visual screenshot harness

- **Content validator:** `godot --headless --path . --script res://tools/run_content_validation.gd` (exit 0 = pass). Covers all `res://data` folders including semantic checks for abilities, AI profiles, events, heroes, maps, relics, weather, capture sites, building prerequisites and unit/building/AI-plan reachability. The report prints `By kind:` / `By folder:` counts.
- **Performance baseline:** `godot --headless --path . --script res://tools/run_perf_benchmarks.gd` writes `docs/performance/bench_latest.json` and prints a markdown table (`PERF_OUT_JSON`, `PERF_TICK_SCALE`, `PERF_SKIP_SCENE`, `PERF_FAST`, `PERF_MAP_ONLY` overrides); `tools/check_perf_regression.gd` is the CI-friendly opt-in gate. Latest full 4×/10-map baseline (`docs/PERFORMANCE_BASELINE.md`, clean `8bf158a`): `world_2p` 6.58/`world_4p` 11.02/`world_8p` 28.51 ms avg PASS (8p P95 31.88, max 34.57 slight over 33.3), route P95 153 ms PASS, compact max 1018 B PASS; **open FAIL rows:** `match_scene_2p` avg 32.05 ms with deterministic 8.14 s frame-35 first-route spike, 8p net keyframe 54.35/delta 56.01 ms > 50 ms. Map prewarm cold 3.31 s / warm 51.7 ms, 2p total 2.60 s, 4p cached 422 ms, 8p 6.79 s, highlands 2.62 s. Soft misses do not fail the benchmark exit code; gate `passed=true` does not gate scene/net build. PERF-4X fix queued after command-layer; do not treat older 2026-12-27 numbers as current.
- **Visual screenshots:** with a display, `DISPLAY=:2 godot --path . --script res://tools/capture_screenshots.gd` captures main menu, nation select, game setup, settings overlay, content gallery and skirmish HUD to `/tmp/opencode/bannerfall_screens` (`BANNERFALL_SHOT_DIR` overrides). Headless runs print `SCREENSHOTS_SKIPPED` and exit 0. Captures are advisory artifacts for manual visual review; there are no pixel-diff assertions.
- **Related headless suites:** `tests/unit/test_content_validator.gd`, `tests/unit/test_qa_content_integrity.gd`, `tests/unit/test_perf_bench.gd`, plus model/icon/gallery coverage (`test_content_models.gd`, `test_all_icon_thumbnails.gd`, `test_relic_gallery_provider.gd`).

## Adding tests

- Put pure domain/application/networking tests in `tests/unit/test_<name>.gd` and scene-level interaction tests in `tests/integration/test_<name>.gd`. Suites extend `tests/framework/test_case.gd`, expose `test_*` methods, and are picked up automatically by `run_tests.gd` (no registration). Use `reset_test_state` to clear static caches (e.g. `GameSettings` save-path override / buses / `BuildInfo.reset_cache()`).
- Multiplayer/transport tests that need real sockets belong in `tests/multiplayer/` and must be wired into a runner script that exits non-zero on failure.
- Keep tests deterministic (fixed ticks/steps, injected clocks, no real-time sleeps where avoidable) and headless-safe; shared helpers belong in `tests/fixtures/`.
- For rules that also run on a server, prefer domain/application API tests without scene nodes plus targeted adapter tests.
- When fixing a bug, add the regression at the lowest layer that reproduces it.
- Keep new scripts under the 1000-line hygiene budget and type public functions.

## Future test pyramid (planned)

Per `AGENTS.md` §15.1 and scorecard #27/#11/#14/#25:

- **Unit:** command-layer attack-move/queue/patrol/formations once wired, cancel/refund/repair, expanded territory/result fields, multi-relic snapshot, threat-model/fuzz sanitizers.
- **Integration:** 2-client relic E2E, full 8-seat network match scenarios, result stat completeness, capture-site AI/network parity, hosted CI verification of `release.yml`/`windows-smoke`.
- **Multiplayer:** 8-seat human soak, disconnect/forfeit matrix, cross-player abuse/negative fuzz corpus, latency/jitter/packet-loss simulation, request-id replay/rate-limit matrices.
- **Performance:** PERF-4X fixes for `match_scene_2p` first-route spike and 8p net frame-build budget; cold map prewarm ≤2 s target; A* cost at 100–200 units; perf regression gate enforcement in CI.
- **CI:** verify hosted `ci.yml` fast gate and `release.yml` artifact/checksum/smoke jobs once on GitHub; add balance-loop freshness gate.

## Test reporting

Every implementation summary must list: what was implemented, files created/changed, exact commands run and their results, tests not run and why, known bugs/limitations, and the next smallest logical task. Never claim "all tests pass" if only the editor opened, only the import check ran, or only a targeted subset ran; quote exact suite/test counts. When fixing a failure, state which single test/suite was rerun and its exact result; do not present previously passing tests as freshly rerun.
