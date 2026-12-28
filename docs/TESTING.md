# Testing — Bannerfall

`AGENTS.md` §15 defines the testing strategy and reporting rules; §0.2/§15.3 defines the **test-efficiency rule**. This document explains how to validate the project today, what is covered, and what is not yet testable. Truth reset 2026-12-28 against baseline commit `26a8a8f` / HEAD `f7dad3a`: **296 headless test suites** (187 unit + 109 integration), 5 multi-process E2E shell runners (6 `*_runner.gd` scripts), 360 scripts, 23 scenes, 197 data resources.

Engine binary used in all commands: `/home/a/test/Godot_v4.8-stable_linux.x86_64` (Godot `4.8.stable.official.6b1d9928d`).

## Test-efficiency rule (mandatory)

- Use **targeted** checks first: the single test suite or `SUITES="..."` selection relevant to the change.
- When a test fails, rerun **only the failing test / test method** (or the single small suite containing it when unavoidable). Never rerun the whole batch or already-passing suites just to confirm a fix.
- Do not loop identical failing runs; record the exact failing assertion/line and report it.
- Full-suite runs are for release gates/periodic baselines only (see `docs/RELEASE_CHECKLIST.md`), not after every small edit.
- Current tooling granularity: `tests/run_suites.gd` takes comma-separated `SUITES=` suite paths. There is **no single-method filter in the runner yet** (scorecard #27 gap; TEST-CI workstream may add it) — when one method in a suite fails, use the smallest suite selection available and report the method name.
- Run `tests/unit/test_code_hygiene.gd` **last** after code edits (or as its own targeted run).

## Automated checks

```bash
# 1. Import / parse check (refreshes .godot cache and global class_name cache)
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import

# 2. Targeted suites (checked-in helper; comma-separated res:// paths in SUITES)
SUITES="res://tests/unit/test_release_config.gd,res://tests/unit/test_main_menu.gd" \
  timeout 180 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd

# 3. Full headless unit + integration suite (release gate; exits non-zero on failure; discovers 296 suites)
timeout 600 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tests/run_tests.gd

# 4. Content validator (data integrity incl. building prerequisite graph, AI reachability)
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tools/run_content_validation.gd

# 5. Packaged release smoke (existing binaries; omit SMOKE_REBUILD=0 to re-export Linux client+server)
SMOKE_REBUILD=0 tools/release_smoke.sh

# 6. Real multi-process ENet tests (not discovered by run_tests.gd)
bash /home/a/test/game/tests/multiplayer/run_dedicated_server_test.sh
bash /home/a/test/game/tests/multiplayer/run_dedicated_reconnect_test.sh
bash /home/a/test/game/tests/multiplayer/run_chat_network_test.sh
bash /home/a/test/game/tests/multiplayer/run_skirmish_room_test.sh
bash /home/a/test/game/tests/multiplayer/run_network_skirmish_match_test.sh

# 7. Run the game (interactive)
/home/a/test/Godot_v4.8-stable_linux.x86_64 --path /home/a/test/game
```

- `res://tests/run_tests.gd` runs headless without a window/renderer/audio device. It discovers `tests/unit/test_*.gd` and `tests/integration/test_*.gd` (alphabetical), runs every `test_*` method through `reset_test_state` → `before_each` → test → `after_each` → `cleanup_root_nodes`, prints per-test results and totals, prints `RESULT: PASSED`/`RESULT: FAILED`, and exits non-zero on any failure or load error. It does **not** discover `tests/multiplayer/`.
- `res://tests/run_suites.gd` runs only the `SUITES="res://...,res://..."` suites with the same lifecycle (handy for targeted checks during concurrent work).
- The runners set the root window to the project base viewport (1600×900) so HUD/camera geometry and simulated clicks match desktop coordinates.
- The multiplayer scripts launch real headless Godot processes on localhost, wait for pass markers, and fail on non-zero exit or engine/script errors. Logs go to a fresh `/tmp/opencode/...` directory.
- Run the import check after adding/renaming scripts, scenes or resources so `class_name` types resolve.
- Automated logic tests need no display, GPU or audio device. Visual checks are manual/screenshot based (`DISPLAY=:2` is available on the development machine; e.g. `/tmp/opencode/capture_*` scripts or `tools/capture_screenshots.gd`).

## Current status honesty (read before reporting)

- **Do not assume the full suite passes.** At baseline `f7dad3a` the repository has hundreds of suites added rapidly by parallel workstreams; the last published 28-category scorecard (#27 Testing/CI 66/100) lists **known stale/failing fixtures** (`test_auto_attack_world`, `test_skirmish_world`, `test_fog_exploration_world`, `test_skirmish_hud_resource_panel`, `test_skirmish_match`), heavy suites that time out under ~280 s, and **no automated CI workflow**. TEST-CI workstream owns fixture cleanup/CI; PERF-BASELINE owns fresh performance measurements; HERO-RPG is in progress.
- A full-suite run was **not** performed for this docs truth reset (docs-only change). The docs pass verified: fresh-clone import + headless menu boot (PASS), packaged release smoke with existing artifacts (PASS), see `docs/integration/release_docs_truth.md`. Always re-run and report exact observed numbers (`Suites: N | Tests: N | Passed: N | Failed: N`) rather than copying historical counts.
- Historical snapshots: duel-removal validation (2026-12-27) observed 168 suites / 1214 tests; release-export verification observed targeted `test_release_config` + `test_main_menu` green and `test_code_hygiene` failing only on another agent's in-flight `server_browser.gd` line budget (fixed later). Treat these as historical, not current proof.
- When a suite fails for a file owned by another active agent, report it as a known in-flight failure with file/line; do not weaken assertions or claim completion.
- **Known test-isolation leak (historical):** `test_integrated_command_menu.gd` immediately before `test_nation_select.gd` could leave the root content-scale at 1280×720 and fail the latter's layout assertion; run `test_nation_select` alone/with its own group if triaging. Fix belongs to the owning HUD/test files.
- **Windows runtime** is never exercised by headless Linux checks (`docs/RELEASE_CHECKLIST.md` records this as a release gap, not a pass).

## Headless test coverage today (representative areas)

| Area | Representative suites | What is covered |
|---|---|---|
| Core settings/accessibility/audio | `test_game_settings.gd`, `test_settings_menu.gd`, `test_accessibility_options.gd`, `test_key_binding_service.gd`, `test_key_rebinding_ui.gd`, `test_audio_in_match.gd`, `test_audio_cue_service.gd`, `test_music_director.gd`, `test_ambience_director.gd` | 21 persisted keys/defaults/snapshot/clamping/save-load-invalid fallback/reset; UI scale/text size/colorblind/reduced motion/toast/tooltip; key rebinding/conflicts/swap/persistence; audio buses Master/Music/SFX, live sliders, pause duck/music directors; overlay layout at 1600×900 & 1280×720 |
| Domain content & data | `test_content_models.gd`, `test_hero_domain.gd`, `test_roster_wave2/expansion.gd`, `test_nation_definitions.gd`, `test_skirmish_definitions.gd`, `test_food_resource.gd`, `test_ability_definitions.gd`, `test_relic_definitions.gd`, `test_building_prerequisites.gd`, `test_content_validator.gd`, `test_qa_content_integrity.gd` | Definitions load/validate, 68 units / 40 buildings / 20 techs / 4 ages / 16 abilities / 8 relics / 3 sites counts, roles/models, distinctness, prerequisite graph, validator semantic checks, AI plan reachability |
| Domain combat, orders & rules | `test_combat_rules.gd`, `test_counter_rules.gd`, `test_combat_stance.gd`, `test_formation_rules.gd`, `test_auto_attack_rules.gd`, `test_order_queue.gd`, `test_order_rules.gd`, `test_morale_rout_rules.gd`, `test_siege_amphibious_rules.gd`, `test_damage_matrix.gd`, `test_conversion_rules.gd`, `test_territory_rules.gd`, `test_unlimited_match_rules.gd` | Range/damage/hostility math, counters/damage matrix/armor/tags, stances, formations, auto-attack, attack-move/rally rules, command queue semantics/Shift/JSON round-trip, morale/siege/amphibious/conversion, territory capture/contest/decay/income/score-target/sudden-death, unlimited time-limit coercion |
| Domain world/maps/heroes | `test_map_domain.gd`, `test_map_generation.gd`, `test_map_size_presets.gd`, `test_multiplayer_map_generation.gd`, `test_map_events.gd`, `test_weather_definitions.gd`, `test_diplomacy_state.gd`, `test_trade_network.gd`, `test_hero_progression.gd`, `test_hero_ability_tree.gd`, `test_hero_rpg_service.gd`, `test_relic_gallery_provider.gd` | Terrain height/query fields, deterministic seeded/archetype/size map generation incl. mountains/hills & resource/tree coverage, roster model, weather/events/terrain effects, hero RPG/relic rules in isolation (not live-wired), tech/age trees |
| Application services | `test_hero_command_service.gd`, `test_combat_service.gd`, `test_duel_match_service.gd`, `test_visibility_service.gd`, `test_fog_grid.gd`, `test_technology_service.gd`, `test_technology_graph_v2.gd`, `test_skirmish_ages.gd`, `test_skirmish_technology.gd`, `test_skirmish_tech_bonuses.gd`, `test_skirmish_drill.gd`, `test_skirmish_fortifications.gd`, `test_worker_specialization.gd`, `test_economy_layers.gd`, `test_field_state.gd`, `test_harvest_logic.gd`, `test_territory_world.gd`, `test_hero_skill_rules.gd`, `test_hero_skill_service.gd`, `test_hero_skills_world.gd`, `test_hero_recall_world.gd`, `test_nation_hero_world.gd` | Command validation, combat ticking, worker/production/tech/age rules, visibility/fog, prerequisites, territory world (capture/score/sudden death/teams/TC precedence), hero skills/mount/recall, nation heroes, simulation determinism |
| AI | `test_duel_ai_controller.gd`, `test_strategic_planner.gd`, `test_threat_assessor.gd`, `test_counter_production.gd`, AI scenario suites | Intent-only AI behavior, deterministic build orders/timings, profile-driven planning, counter selection, hero defensive opening |
| Networking & dedicated | `test_network_protocol.gd`, `test_dedicated_*.gd`, `test_room_registry.gd`, `test_room_roster_settings.gd`, `test_skirmish_room_simulation.gd`, `test_skirmish_net_sync.gd`, `test_network_match_mirror.gd`, `test_reconnect_policy.gd`, `test_reconnect_overlay.gd`, `test_chat_policy.gd`, `test_chat_history.gd`, `test_chat_rate_limiter.gd` | Rate limiter, snapshot/wire build/parse/malformed rejection, fog/interest filtering, compact frames ≤1064 B, 28-action codec/executor, request-id dedupe/stale, room registry/roster settings, unlimited match options coercion, reconnect/token policy, chat policy/history/limiter |
| Presentation & menus | `test_main_menu.gd`, `test_nation_select.gd`, `test_game_setup_page.gd`, `test_map_select*.gd`, `test_qa_menu_clicks.gd`, `test_camera_controller.gd`, `test_input_map.gd`, `test_settings_menu.gd`, `test_help_flow.gd`, `test_help_overlay.gd`, `test_hud_inspect_menu.gd`, `test_inspect_content_builder.gd`, `test_ui_copy_hygiene.gd`, `test_network_skirmish_match.gd`, `test_shared_hud_parity.gd` | Menu buttons/focus/navigation/CLI parsing (Skirmish + Multiplayer, removed duel/LAN entries and `--host`/`--join` rejection), 40 InputMap actions, camera rig, setup/seed/map selection, Help/Inspect, copy hygiene, network match scene, local-vs-network HUD parity |
| Skirmish integration | `test_skirmish_world.gd`, `test_skirmish_match.gd`, `test_skirmish_hud_*.gd`, `test_fog_of_war_world.gd`, `test_auto_attack_world.gd`, `test_building_progression.gd`, `test_skirmish_naval.gd`, `test_priest_conversion_world.gd`, `test_harvest_world.gd`, `test_qa_hud_real_clicks.gd`, `test_sheep_domestication_world.gd`, `test_wild_animals*.gd`, `test_territory_world.gd` | World placement/build/train/research/combat/capture, Town Center start, HUD layout/clicks/command menu/result panel, fog/auto-attack, naval/conversion/harvest/livestock/fields, hero mode/ballistics |
| Dedicated rooms, chat & multiplayer E2E | `tests/multiplayer/run_{dedicated_server,dedicated_reconnect,chat_network,skirmish_room,network_skirmish_match}_test.sh`, `test_dedicated_ui_scenes.gd`, `test_dedicated_reconnect_flow.gd`, `test_chat_relay.gd`, `test_chat_ui_wiring.gd` | Real headless server + clients on localhost: duel room flow/reconnect/chat relay, 2–8 seat room simulation with 2 clients + AI seat, lobby handoff + shared-HUD networked match with 2 clients; fail on non-zero exit or engine/script errors |
| Release & performance | `test_release_config.gd`, `test_perf_bench.gd`, `test_onboarding_hints.gd` | Presets/scripts/BuildInfo/.gitignore/README+RELEASE doc needles; perf benchmark percentile/budget/markdown math; onboarding hint cards |
| Hygiene (run last) | `test_code_hygiene.gd` | Typed public functions, no `print(`/TODO/FIXME/HACK under scripts/tests, 1000-line budget for new scripts (grandfathered large files in `LEGACY_LARGE_SCRIPTS`), discoverability |

Exact suite counts and current pass/fail status must be re-observed when running; some suites listed above may be split/renamed by active workstreams.

## Not available yet / not covered

- **CI:** no `.github/` workflow at baseline `f7dad3a`; import/validator/unit/integration/release-smoke automation is owned by TEST-CI (see `docs/RELEASE_CHECKLIST.md`, `docs/RELEASE.md` §11).
- **Windows/macOS/console runtime:** Windows `.exe` export is smoke-untested on Linux (no Wine); macOS/console have no presets.
- **8-seat human E2E / soak:** 2-client match E2E and 3-client sync/reconnect E2E exist; 8 human clients, long soak, latency/jitter/packet-loss injection are not automated.
- **Security fuzz/negative corpus:** individual validation tests exist, but no systematic negative fuzz corpus for wire/snapshot/settings/chat/rate-limit categories.
- **Hero RPG live loop:** XP/levels/relic pickups/effects are not implemented, so only pure domain rules/services are tested.
- **Balance loop freshness:** last complete balance run predates COMBAT/mountains/unlimited changes; rerun pending.
- **Performance:** last published benchmark (`docs/PERFORMANCE_BASELINE.md`, 2026-12-27) passes 2-player scenarios but fails 4p/8p server tick budgets; re-measurement in progress (PERF-BASELINE).
- **Automated visual/audio assertions:** screenshots and audio checks are manual/advisory; tests cover layout geometry, settings/audio-bus state and pure logic (no pixel-diff or waveform/clipping assertions yet).
- **Single-method test filter:** `run_suites.gd` is suite-level only.

## Manual test checklist

### Main menu, settings, nation select, game setup

- [ ] Launch opens main menu with **Skirmish vs AI**, **Multiplayer**, Help, Settings, Quit and version stamp `PROTOTYPE · v0.1.0`; no script errors in output (headless exit logs only the known 2 ObjectDB leaked warning).
- [ ] Help opens over the menu (blocks clicks behind it), has 8 sections + search, controls labels match current bindings, Esc closes.
- [ ] Settings opens over the menu (blocks clicks); Game tab shows display/camera/audio/interface/accessibility controls incl. Master/Music/SFX sliders with `%` labels; changes apply live and persist; Reset Defaults restores 100% and engine/file state; Controls tab lists all 40 actions, rebind/capture/conflict/swap/reset work and key chips update Help; Esc closes.
- [ ] All tabs fit 1600×900 and 1280×720 without clipping or scrolling.
- [ ] Skirmish vs AI → Nation Select (4 nations, Random, strengths/weaknesses, unique roster, nation hero preview, map size/seed summary, Game Setup button); Game Setup changes map type (5 archetypes via Map Select), map size (5 chips), seed (Random/Roll/fixed), Fog of War, Map starts explored, Auto-attack, Starting Age; Start Skirmish uses chosen settings.
- [ ] Passing removed/unknown launch flags (`--host`, `--join=127.0.0.1`, `--port=7000` without `--dedicated-server`) shows an inline error and stays on the menu; Quit exits cleanly.

### Skirmish vs AI (local)

- [ ] Scene loads with Town Center, 2 Workers, 1 Militia, nation hero, enemy base, HUD resources/population/command menu, minimap, territory panel (Elapsed + `No time limit`, score target 600, three sites), no repeated errors.
- [ ] Camera pan/zoom/rotate/drag/focus work; click/box/Shift select own units; control groups 1–5 assign/recall; `.` cycles idle workers; Ctrl+A/F2 selects army; clicking UI never issues world commands.
- [ ] Right-click moves/gathers/attacks/help-builds/sets rally/delivers; workers gather wood/stone/gold/food, hunt/fish/livestock/trade, build from command menu (`B`, ghost preview, invalid red state, cancel Esc/right-click), drill/specialize; invalid requests show feedback and spend nothing.
- [ ] Town Center trains Workers, advances ages, hosts research and paid hero recall; Resource Camp/House/Barracks/etc. respect costs, prerequisites (dimmed tiles with missing reason), population and age; wall drag lines build sequentially; rotated gates/walls work.
- [ ] Hero mode (`T`): third-person camera, WASD/mouse look, Shift sprint, LMB strike / ranged hold-RMB aim reticle + ballistic shot, hero skills 1–4 (Warhorse mount/dismount, Mend, Retinue, nation skill), paid recall after death; `T`/Esc returns to RTS.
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

### CLI and export smoke

- [ ] CLI shortcuts `--skirmish [--nation --enemy-nation]`, `--gallery`, `--dedicated-server [--port --max-rooms --max-players --ready-file --verbose]` work; `--host`/`--join`/bare `--port` rejected; `--max-rooms`/`--ready-file`/`--verbose` require `--dedicated-server`.
- [ ] `SMOKE_REBUILD=0 tools/release_smoke.sh` prints `RELEASE SMOKE PASSED` with exported Linux client menu/skirmish boots and dedicated server ready-file/bind checks (see `docs/RELEASE.md` §7 for expected warnings and exit codes).

## Performance benchmarks and visual screenshot harness

- **Content validator:** `godot --headless --path . --script res://tools/run_content_validation.gd` (exit 0 = pass). Covers all `res://data` folders including semantic checks for abilities, AI profiles, events, heroes, maps, relics, weather, capture sites, building prerequisites and unit/building/AI-plan reachability. The report prints `By kind:` / `By folder:` counts.
- **Performance baseline:** `godot --headless --path . --script res://tools/run_perf_benchmarks.gd` writes `docs/performance/bench_latest.json` and prints a markdown table (`PERF_OUT_JSON`, `PERF_TICK_SCALE`, `PERF_SKIP_SCENE` overrides). Measured numbers, budgets and limitations live in `docs/PERFORMANCE_BASELINE.md`; soft budget misses are reported as verdicts and do not fail the exit code. A fresh re-profile is in progress (PERF-BASELINE workstream); do not treat the 2026-12-27 numbers as current after COMBAT/map/net changes.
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

- **Unit:** single-method runner filter, hero RPG/XP/relics once landed, cancel/refund/repair, command-layer attack-move/queue/formations, expanded territory/result fields.
- **Integration:** live relic/hud/network flow, full 8-seat network match scenarios, result stat completeness, capture-site AI/network parity.
- **Multiplayer:** 8-seat human soak, disconnect/forfeit matrix, cross-player abuse/negative fuzz corpus, latency/jitter/packet-loss simulation, request-id replay/rate-limit matrices.
- **Performance:** fresh 2p/4p/8p server tick + snapshot budgets after COMBAT/map/net changes; map generation/prewarm hitch reduction; A* cost at 100–200 units; CI-friendly perf regression report.
- **CI:** automated workflow (owned by TEST-CI) running import, validator, hygiene, fast unit/integration selection, targeted release smoke, and artifact export — see `docs/RELEASE.md` §11.

## Test reporting

Every implementation summary must list: what was implemented, files created/changed, exact commands run and their results, tests not run and why, known bugs/limitations, and the next smallest logical task. Never claim "all tests pass" if only the editor opened, only the import check ran, or only a targeted subset ran; quote exact suite/test counts. When fixing a failure, state which single test/suite was rerun and its exact result; do not present previously passing tests as freshly rerun.
