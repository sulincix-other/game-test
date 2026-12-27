# Testing — Bannerfall

`AGENTS.md` §15 defines the testing strategy and reporting rules. This document explains how to validate the project today, what is covered, and what is not yet testable. Truth reset 2026-12-27 after the local/LAN duel removal: 174 headless test scripts at time of writing (131 unit, 43 integration; other agents are still adding suites) plus 4 multiplayer runners and 3 shell scripts. The duel-removal validation run observed 168 suites / 1214 tests — see `docs/integration/duel_removal.md`.

Engine binary used in all commands: `/home/a/test/Godot_v4.8-stable_linux.x86_64` (Godot `4.8.stable.official.6b1d9928d`).

## Automated checks

```bash
# 1. Import / parse check (refreshes .godot cache and global class_name cache)
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import

# 2. Full headless unit + integration suite (exits non-zero on any failure; discovers all 168 suites)
timeout 600 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tests/run_tests.gd

# 3. Targeted suites (checked-in helper; comma-separated res:// paths in SUITES)
SUITES="res://tests/unit/test_order_queue.gd,res://tests/unit/test_order_rules.gd" \
  timeout 240 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tests/run_suites.gd

# 4. Content validator (JSON/report on data integrity, incl. building prerequisite graph)
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tools/run_content_validation.gd

# 5. Real multi-process ENet tests
bash /home/a/test/game/tests/multiplayer/run_dedicated_server_test.sh
bash /home/a/test/game/tests/multiplayer/run_dedicated_reconnect_test.sh
bash /home/a/test/game/tests/multiplayer/run_chat_network_test.sh

# 6. Run the game (interactive)
/home/a/test/Godot_v4.8-stable_linux.x86_64 --path /home/a/test/game
```

- `res://tests/run_tests.gd` runs headless without a window/renderer/audio device. It discovers `tests/unit/test_*.gd` and `tests/integration/test_*.gd`, runs every `test_*` method through `reset_test_state` → `before_each` → test → `after_each` → `cleanup_root_nodes`, prints per-test results and totals, prints `RESULT: PASSED`/`RESULT: FAILED`, and exits non-zero on any failure or load error. It does **not** discover `tests/multiplayer/`.
- `res://tests/run_suites.gd` runs only the `SUITES="res://...,res://..."` suites with the same lifecycle (handy for targeted checks during concurrent work). Remember: run `test_code_hygiene.gd` **last** after code edits.
- The unit/integration runner sets the root window to the project's base viewport (1600×900) so HUD/camera geometry and simulated clicks match desktop coordinates.
- The multiplayer scripts launch real headless Godot processes on localhost, wait for pass markers, and fail on non-zero exit or engine/script errors. Logs go to a fresh `/tmp/opencode/...` directory.
- Run the import check after adding/renaming scripts, scenes or resources so `class_name` types resolve.
- Automated logic tests need no display, GPU or audio device. Visual checks are manual/screenshot based (`DISPLAY=:2` is available on the development machine; e.g. `/tmp/opencode/capture_*` scripts).

## Current status honesty (read before reporting)

- Do **not** assume the full suite passes. Multiple agents edit gameplay/presentation concurrently. Latest full run in Batch 1 (2026-12-27 ~19:48): **150 suites / 1020 tests / 994 passed / 26 failed** (log `/tmp/opencode/b1_full_suite.log`), vs the phase-1 audit snapshot **138 suites / 946 tests / 917 passed / 29 failed**. Remaining failures are in in-flight agent territory: age-gating/prerequisite world rejections (`test_roster_expansion`, `test_roster_wave2`, `test_skirmish_ages`, `test_nation_world`, `test_skirmish_naval`, `test_skirmish_world` placement/campfire/wall tests — world still being edited by Agents B/V/M/W) and 15 HUD/command-menu/real-click/layout suites in `test_skirmish_match.gd` (HUD 3e/rework in progress). Re-run and report the exact numbers you observe.
- **Known test-isolation leak (not audio/docs/orders):** running `res://tests/integration/test_integrated_command_menu.gd` immediately before `res://tests/integration/test_nation_select.gd` makes the latter's 1280×720 layout test fail (root content-scale state not restored after the 1280×720 check). Reproduce:
  `SUITES="res://tests/integration/test_integrated_command_menu.gd,res://tests/integration/test_nation_select.gd" ... --script res://tests/run_suites.gd`.
  `test_nation_select` passes alone and alongside `test_main_menu` + `test_qa_menu_clicks` (28/28). Fix belongs to the owning in-flight HUD/test file.
- Batch 1 added `test_order_queue.gd`, `test_order_rules.gd`, `test_control_groups.gd`, `tests/run_suites.gd` and extended `test_game_settings.gd` + `test_settings_menu.gd` (43/43 passing in the combined new/updated targeted run; menu subset 28/28; hygiene 4/4 at 19:47; validator PASS 0 errors / 7 warnings).
- **Hygiene transient (19:50):** while Batch 1 finished, a concurrent agent added `scripts/presentation/hud/chat_panel.gd` at **1005 lines** (>1000 budget; not part of Batch 1 — Batch 1's largest new script is `order_queue.gd` at 287 lines). Hygiene `test_script_size_budget` fails only on that file until its owner splits it or adds it to `LEGACY_LARGE_SCRIPTS`; typed/markers checks still pass.
- When a suite fails for a file owned by another active agent, report it as a known in-flight failure with the file/line; do not weaken assertions or claim completion.
- **Duel removal (2026-12-27):** the local/LAN duel scenes, their integration tests (`test_prototype_match.gd`, `test_prototype_duel.gd`, `test_qa_hero_arrival.gd`, `test_hero_animations.gd`) and the LAN ENet test (`run_duel_network_test.sh` + `duel_network_runner.gd`) were deleted. `test_main_menu.gd`, `test_qa_menu_clicks.gd`, `test_menu_and_duel_hud_visuals.gd`, `test_environment_visuals.gd`, `test_hero_team_visuals.gd` and `test_code_hygiene.gd` were updated; exact targeted/full counts from that change are recorded in `docs/integration/duel_removal.md`.

## Headless test coverage today

| Area | Representative suites | What is covered |
|---|---|---|
| Core settings/audio | `test_game_settings.gd`, `test_settings_menu.gd` | 14 keys/defaults/snapshot, clamping/rounding/fallback, save/load/invalid-file handling, reset restores memory+file+buses, audio buses created/routed/muted/volume-dB + live slider persistence, overlay layout fits 1600×900 & 1280×720, tabs/escape/click blocking |
| Domain content | `test_content_models.gd`, `test_hero_domain.gd`, `test_roster_wave2.gd`, `test_roster_expansion.gd`, `test_nation_definitions.gd`, `test_skirmish_definitions.gd`, `test_food_resource.gd`, `test_ability_definitions.gd`, `test_relic_definitions.gd`, ... | Definitions load/validate, 68 units / 34 buildings / counts, roles/models, distinctness, balance sanity |
| Domain combat & orders | `test_combat_rules.gd`, `test_counter_rules.gd`, `test_combat_stance.gd`, `test_formation_rules.gd`, `test_auto_attack_rules.gd`, `test_order_queue.gd`, `test_order_rules.gd`, `test_morale_rout_rules.gd`, `test_siege_amphibious_rules.gd`, `test_damage_matrix.gd`, `test_conversion_rules.gd`, ... | Range/damage/hostility math, counters/damage matrix, stances, formations, auto-attack, attack-move/rally rules, command queue semantics/Shift/full/invalid/JSON round-trip |
| Domain world/maps/heroes | `test_map_domain.gd`, `test_map_generation.gd`, `test_map_size_presets.gd`, `test_multiplayer_map_generation.gd`, `test_match_roster.gd`, `test_map_events.gd`, `test_weather_definitions.gd`, `test_diplomacy_state.gd`, `test_trade_network.gd`, `test_hero_progression.gd`, `test_hero_ability_tree.gd`, ... | Terrain height field, seeded/multiplayer map generation, size presets, roster model, weather/events/terrain effects, hero progression trees/relics |
| Application services | `test_hero_command_service.gd`, `test_local_duel_command_endpoint.gd`, `test_combat_service.gd`, `test_duel_match_service.gd`, `test_visibility_service.gd`, `test_fog_grid.gd`, `test_technology_service.gd`, `test_technology_graph_v2.gd`, `test_skirmish_ages.gd`, `test_skirmish_technology.gd`, `test_skirmish_tech_bonuses.gd`, `test_skirmish_drill.gd`, `test_skirmish_fortifications.gd`, `test_worker_specialization.gd`, `test_economy_layers.gd`, `test_field_state.gd`, `test_harvest_logic.gd`, `test_building_prerequisites.gd`, ... | Command validation, combat ticking, worker/production/tech/age rules, visibility/fog, building prerequisites data/validation, expansion service rules |
| AI | `test_duel_ai_controller.gd`, `test_strategic_planner.gd`, `test_threat_assessor.gd`, `test_counter_production.gd` | Intent-only AI behavior, deterministic build orders/timings, counter selection |
| Networking & dedicated | `test_network_protocol.gd`, `test_dedicated_*.gd`, `test_room_registry.gd`, `test_duel_room_simulation.gd` | Rate limiter, snapshot build/parse/malformed rejection, retained launch-config/bridge helpers, client endpoint guards, server config, room registry, room simulation |
| Presentation & menus | `test_main_menu.gd`, `test_nation_select.gd`, `test_qa_menu_clicks.gd`, `test_camera_controller.gd`, `test_input_map.gd`, `test_match_hud.gd`, `test_settings_menu.gd`, ... | Menu widgets/focus/navigation/CLI parsing (Skirmish/Online Rooms/Settings/Quit; removed duel/LAN entries and `--host`/`--join` rejection), InputMap action set, camera rig, dedicated-room HUD |
| Skirmish integration | `test_skirmish_world.gd`, `test_skirmish_match.gd`, `test_skirmish_hud_*.gd`, `test_fog_of_war_world.gd`, `test_auto_attack_world.gd`, `test_building_progression.gd`, `test_skirmish_naval.gd`, `test_priest_conversion_world.gd`, `test_harvest_world.gd`, `test_qa_hud_real_clicks.gd`, ... | World placement/build/train/research/combat/territory-of-units, HUD layout/clicks/command menu, fog/auto-attack, naval/conversion/harvest, field/progression |
| Dedicated rooms, chat & multiplayer | `test_dedicated_ui_scenes.gd`, `test_dedicated_reconnect_flow.gd`, `test_chat_relay.gd`, `test_chat_ui_wiring.gd`, `test_hero_team_visuals.gd`, `tests/multiplayer/*` | Dedicated scene/state wiring, reconnect/AI takeover flow, chat relay/UI, hero team markers/animators, real multi-process ENet dedicated server/reconnect/chat tests. (Local/LAN duel integration tests were removed with their modes on 2026-12-27.) |
| Hygiene | `test_code_hygiene.gd` | Typed public functions, no `print(`/TODO/FIXME/HACK under scripts/tests, 1000-line budget for new scripts, discoverability — run last |

## Not available yet

- **Skirmish multiplayer tests:** dedicated skirmish rooms/teams/lobby/seed sync (Agent M/W/U/N contract) are not implemented; no cross-player RTS command/replication/latency tests exist yet.
- **Dedicated-server export:** the headless server runs from the project scene/`tools/start_dedicated_server.sh`; there is no exported server binary/preset test.
- **Late-join/>2 players:** duel rooms are 1v1 (reconnect/resume with token + AI takeover is covered by `test_dedicated_reconnect_flow.gd` and `run_dedicated_reconnect_test.sh`); no spectators, latency/jitter/packet-loss injection, or load/performance benchmarks.
- **Territory/score/timer, skirmish hero, matchmaking, accounts/auth:** systems not implemented.
- **Automated visual/audio assertions:** screenshots and audio checks are manual; tests cover layout geometry, settings/audio-bus state and pure logic.

## Manual test checklist

### Main menu, settings, nation select

- [ ] Launch opens main menu with Skirmish vs AI, Online Rooms — Dedicated Server, Settings, Quit (no Duel vs Computer or LAN host/join fields); no script errors in output.
- [ ] Settings opens over the menu (blocks clicks behind it); Game tab shows display/camera/audio/match-rule controls including Master/Music/SFX sliders with `%` labels; changing volumes updates immediately and persists after reopening; Reset Defaults restores 100% and engine/file state; Esc closes.
- [ ] All tabs fit 1600×900 and 1280×720 without clipping or scrolling; Controls tab lists all 26 InputMap actions.
- [ ] Skirmish vs AI opens nation select (4 nations, random option, strengths/weaknesses); confirming starts skirmish with chosen nations.
- [ ] Passing removed/unknown launch flags (`--host`, `--join=127.0.0.1`, `--port=7000` without `--dedicated-server`) shows an inline red error and stays on the menu; Quit exits cleanly.

### Skirmish vs AI

- [ ] Scene loads on Test Valley with your Campfire, starting worker/militia, enemy Campfire, HUD resources/population/command card, minimap, and no repeated errors.
- [ ] Camera pan/zoom/rotate/drag and focus-selection work; left-click/drag select own units, Shift adds, clicking UI never issues world commands.
- [ ] Right-click moves; workers gather wood/stone/gold/food, deliver, build from the command menu (`B`/buttons, ghost preview, cancel with Esc/right-click), repair/drill/specialize; invalid placements/requests show error feedback and spend nothing.
- [ ] Campfire trains workers, advances ages (Outpost→Feudal→Castle→Imperial), hosts research; Barracks/towers/other buildings produce correct units and respect costs, population and prerequisites (when P0-01 lands: locked tiles show missing building reason).
- [ ] Combat: units attack on right-click, fight with counter/stance behavior, cycle stance with `V`, heal/convert/naval/field/trade features behave as documented in their contracts; optional fog/auto-attack match settings take effect when passed at match start (P0-02).
- [ ] Destroying the enemy Campfire ends the match with the result overlay; pause menu (`Esc`), Settings from pause, rematch/return work; `H` hides/shows HUD.
- [ ] Mapped-only actions (`R` attack-move, Shift queue, `1`–`5`) do not corrupt state until P0-03/P1-07 wiring lands.

### Online Rooms (dedicated server)

- [ ] Dedicated server (`tools/start_dedicated_server.sh 7000 16`) appears in server browser; create/join room, lobby ready-up, match start, result, rematch; both clients leave cleanly; server stays up for a second room.
- [ ] In a room, each client selects/moves/attacks only its own Knight/Crimson Knight; clicking HUD/chat/overlay never selects or orders; out-of-bounds rejected with feedback; damage/death/result replicate; reconnect-resume and AI takeover behave as documented in `MULTIPLAYER_RECONNECT.md`.
- [ ] CLI shortcuts `--skirmish`, `--gallery`, `--dedicated-server [--port --max-rooms --ready-file --verbose]` work as documented; `--host`/`--join` and bare `--port` are rejected with an error.

## Performance benchmarks and visual screenshot harness

- **Content validator:** `godot --headless --path . --script res://tools/run_content_validation.gd` (exit 0 = pass). Covers all `res://data` folders including semantic checks for abilities, AI profiles, events, heroes, maps, relics and weather plus unit/building/AI-plan reachability. The report prints `By kind:` / `By folder:` counts.
- **Performance baseline (P2-06):** `godot --headless --path . --script res://tools/run_perf_benchmarks.gd` writes `docs/performance/bench_latest.json` and prints a markdown table (`PERF_OUT_JSON`, `PERF_TICK_SCALE`, `PERF_SKIP_SCENE` override defaults). Measured numbers, budgets and limitations live in `docs/PERFORMANCE_BASELINE.md`; soft budget misses are reported as verdicts and do not fail the exit code.
- **Visual screenshots (P2-07):** with a display, `DISPLAY=:0 godot --path . --script res://tools/capture_screenshots.gd` captures main menu, nation select, game setup, settings overlay, content gallery and skirmish HUD to `/tmp/opencode/bannerfall_screens` (`BANNERFALL_SHOT_DIR` overrides). Headless runs print `SCREENSHOTS_SKIPPED` and exit 0. Captures are advisory artifacts for the manual visual checklist in `docs/integration/validator_perf.md`; there are no pixel-diff assertions.
- **Related headless suites:** `tests/unit/test_content_validator.gd`, `tests/unit/test_qa_content_integrity.gd`, `tests/unit/test_perf_bench.gd`, plus existing model/icon/gallery coverage (`test_content_models.gd`, `test_all_icon_thumbnails.gd`, `test_relic_gallery_provider.gd`).

## Adding tests

- Put pure domain/application/networking tests in `tests/unit/test_<name>.gd` and scene-level interaction tests in `tests/integration/test_<name>.gd`. Suites extend `tests/framework/test_case.gd`, expose `test_*` methods, and are picked up automatically by `run_tests.gd` (no registration). Use `reset_test_state` to clear static caches (e.g. `GameSettings` save-path override / buses).
- Multiplayer/transport tests that need real sockets belong in `tests/multiplayer/` and must be wired into a runner script that exits non-zero on failure.
- Keep tests deterministic (fixed ticks/steps, injected clocks, no real-time sleeps where avoidable) and headless-safe; shared helpers belong in `tests/fixtures/`.
- For rules that also run on a server, prefer domain/application API tests without scene nodes plus targeted adapter tests.
- When fixing a bug, add the regression at the lowest layer that reproduces it.

## Future test pyramid (planned)

Per `AGENTS.md` §15.1, coverage should grow with the checklist (`docs/RTS_GAP_CHECKLIST.md`):

- **Unit:** order queue/attack-move/rally, prerequisite enforcement, territory capture, victory score/timer, visibility/auto-attack integration options, control groups.
- **Integration:** skirmish command queue + rally end-to-end, skirmish fog/auto-attack with match options, building prerequisite reject/accept in world+AI+HUD, territory/score match end, hero in skirmish.
- **Multiplayer (P0-05):** dedicated skirmish rooms with 2–4 clients, cross-player control rejection, duplicate economic request/idempotency, disconnect policy, client convergence under simulated latency/jitter/packet loss.
- **Performance:** maximum intended players/units/buildings/nodes/path requests; server tick budget.

## Test reporting

Every implementation summary must list: what was implemented, files created/changed, exact commands run and their results, tests not run and why, known bugs/limitations, and the next smallest logical task. Never claim "all tests pass" if only the editor opened, only the import check ran, or only a targeted subset ran; quote the exact suite/test counts.
