> **Archival note (Rev 76):** the test tree described below was pruned on
> 2026-12-29 to 11 pure-logic unit suites / 60 tests. Integration/multiplayer/
> fixture suites and `tests/multiplayer/` runners referenced here no longer
> exist; active testing truth is [`docs/TESTING.md`](../../TESTING.md).

# Testing, CI & Verification Discipline (#27)

Truth record for the TEST-CI workstream (2026-12-28, baseline `f7dad3a` + active Wave A agents).
Scope: single-test method filtering, targeted stale-fixture cleanup, GitHub Actions CI,
local fast-check gate, and documented deferrals. Lead-owned scorecard/next-todo docs were
not edited by this workstream; use this file for testing/CI details and align `docs/TESTING.md`
and `docs/RELEASE*.md` in the docs pass.

## 1. Single-test method filter

`tests/run_suites.gd` now supports:

| Env var | Meaning |
|---|---|
| `SUITES` | Comma-separated `res://tests/...gd` suites (legacy behavior preserved). |
| `TEST_SUITES` | Alias used when `SUITES` is empty; `SUITES` takes precedence. |
| `TEST_FILTER` | Comma-separated test-method names; matches by exact name or suffix (`test_beta_run` or `gamma_run`). Only matching methods run and count. |

Examples:

```bash
# Rerun only one failing method (never the whole suite)
SUITES="res://tests/integration/test_skirmish_match.gd" \
TEST_FILTER="test_result_overlay_blocks_input_and_enter_restarts_skirmish" \
  timeout 180 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . \
    --script res://tests/run_suites.gd

# Comma list of exact/suffix methods in one or more suites
TEST_SUITES="res://tests/integration/test_skirmish_world.gd" \
TEST_FILTER="test_wall_upgrade_chain,test_spawn_position_avoids_completed_walls" \
  timeout 200 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . \
    --script res://tests/run_suites.gd

# Local fast-check targeted mode (uses the same runner filter)
SUITES="res://tests/integration/test_auto_attack_world.gd" \
TEST_FILTER="test_disabled_option_is_legacy_neutral" \
  bash tools/run_fast_checks.sh
```

Behavior details:

- Selection logic lives in pure helper `tests/framework/test_selection.gd` (parsing,
  alias resolution, exact/suffix matching, summary formatting) and is unit tested by
  `tests/unit/test_test_runner_filter.gd` (3 tests: CSV/alias/dedup, exact+suffix
  filtering, filtered summary counts).
- Filtered runs print both:
  `FILTERED: <selected>/<discovered> tests in <n> suite(s) (<skipped> skipped) | TEST_FILTER=<patterns>`
  and the legacy `SUITES: <tests> tests, <failed> failed` line.
- If `TEST_FILTER` matches no tests the runner prints
  `RESULT: NO TESTS MATCHED TEST_FILTER` and exits `1` (never a false green).
- A suite with no matching method prints `SKIP  no test_* methods match TEST_FILTER`.
- Scripts that fail to parse/instantiate print `LOAD FAILED` (uses `can_instantiate()`).
- `/tmp/opencode/run_suite.gd` is not present in this environment; use the repo runner
  above (or `tools/run_fast_checks.sh` targeted mode). No private `/tmp` script is needed.

## 2. Known stale/failing fixture status

Initial full-suite runs were captured once per listed suite, then only failing methods
were rerun after fixes (AGENTS.md section 0.2 / 15.3). Logs from the workstream were
written under `/tmp/opencode/testci/` (ephemeral).

| Suite / test | Initial observation | Resolution | Status |
|---|---|---|---|
| `tests/integration/test_auto_attack_world.gd` (8 tests, 23 s) | 1 fail: `test_disabled_option_is_legacy_neutral` expected enemy HP 60, got 48. Cause: the starting Town Center now has data-driven defensive fire (6 dmg, 7.5 m range); the fixture spawned the enemy 4 m from the Town Center. | Fixture now spawns the disabled-auto-attack enemy just outside the Town Center's `attack_range` (`_outside_tc_range_spot`) while staying inside militia vision. Intent (no auto-acquire, enemy untouched) preserved. | **FIXED** (failing method rerun PASS; other 7 passed in the initial run) |
| `tests/integration/test_fog_exploration_world.gd` (4 tests, 28 s) | Previously reported stale; current run 4/4 PASS. | No edit needed. | **VERIFIED PASS** |
| `tests/integration/test_skirmish_hud_resource_panel.gd` (7 tests, 44 s) | Previously reported stale; current run 7/7 PASS. Map/seed assertion is MAP-wave owned. | No edit (per lead note not to touch map/seed-sensitive fixtures during MAP-ISLAND-EXPAND). | **VERIFIED PASS, recheck after MAP wave** |
| `tests/integration/test_skirmish_match.gd` (23 tests, 70 s initial) | 17 failed: stale Campfire-start assumptions, fog-on enemy picking, old 72x80 tile size, old unit/building costs and pop caps (15/20), removed `%WoodIcon`/`%FoodLabel` nodes, legacy result prompt/draw copy, food-priced age cost, enemy box under docked menu. | Fixed fixtures/tests: start building/hall helper now returns `building.town_center`; `_spawn_match` disables fog after scene start for deterministic UI picking; `SkirmishCommandMenuTiles` 76-80 x 84 contract used; costs/train/drill texts and timings derived from world definitions; nation-aware Worker cost; HUD resource column icons/values via `get_resource_row`/`get_column_value_text`; `MatchResultModel` prompt/draw message; age advance funded from `get_age_advance_cost`; two-worker/hero unit-count expectations; box-select clears selection before enemy box check; Town Center tabs include `hero`. | **22/23 PASS via targeted reruns**; remaining below |
| `test_skirmish_match.gd::test_minimap_wired_blips_clicks_drag_polygon_and_blocks_world_clicks` | Map/resource blip counts and map bounds mismatch (`98` resources vs expected legacy `14`; fog hid enemies) plus map boundary assertions. | Not edited: map/resource-layout and seed/bounds sensitive, owned by MAP-ISLAND-EXPAND. | **REMAINING — deferred to MAP wave** |
| `tests/integration/test_skirmish_world.gd` (33 tests, 194 s initial) | 20 failed: stale Town Center HP 1500, militia damage 11, Barracks/Food costs, militia 11 s train time, drill food costs/9.1 s times, old linear wall-upgrade contract, old `can_upgrade_building` dict shape (`target_id`), Farmer build drawback, HUD-free world fixtures. | Fixed 17 tests (see list below) to current data-driven definitions/contracts: TC health 1500, attack damage from `get_attack_damage()`, Barracks/shrine/upgrade costs and times from definitions, rice/worker/militia food costs & longer queues, drill cost/time/pop changes, wall->gate conversion + upgrade-only gates, `target_id` in `can_upgrade_building` for locked/affordable failures, Farmer build timing, snapped Barracks position for wall-spawn fixture, watchtower AI test food stock (Feudal now costs 250 food). | **17 fixed, 14/14 fixed methods rerun PASS groups + 4 rerun PASS + 2 wall rerun PASS + 1 AI watchtower rerun PASS**; 3 remaining below |
| `test_skirmish_world.gd::test_scenario_setup_players_resources_and_nodes` | Bounds `64x58` -> `72x66`, TC HP 1600 -> 1500, resource counts/amounts (55 nodes -> 98, gold/stone ranges, forest tree count). | Not edited: map baseline/seed/layout sensitive; deferred to MAP wave (re-baseline from generator metadata). | **REMAINING — deferred to MAP wave** |
| `test_skirmish_world.gd::test_ai_gathers_builds_trains_and_attacks_through_public_intents` | At 250 s AI completed Resource Camp + Farm but no Barracks/drill/attack finish (post-map-expansion travel/economy pacing drift). | Not edited: timing depends on current map resource distances/economy; re-baseline after MAP and AI/world workstreams settle. | **REMAINING — deferred (MAP/AI timing)** |
| `test_skirmish_world.gd::test_ai_specialization_sequence_is_deterministic` | 36 s wood bank check stayed 0 and newly trained Workers not yet specialized (timing shifted with map distances). | Not edited: map-distance/timing sensitive. | **REMAINING — deferred (MAP timing)** |

World tests fixed to current data/contracts (all rerun individually/filtered PASS):
`test_ai_can_be_disabled_and_resumes_when_reenabled`, `test_combat_units_chase_attack_and_die`,
`test_construction_completes_with_workers_and_unlocks_population`,
`test_destroyed_building_stops_production_and_clears_queue`,
`test_destroyed_mid_upgrade_loses_upgrade_without_refund_or_signal`,
`test_drill_population_affordability_and_match_over_checks`,
`test_drill_validation_rejection_matrix`,
`test_drill_worker_success_consumes_worker_and_completes_faster`,
`test_selectable_api_definitions_visuals_and_selection`,
`test_specialization_persists_orders_and_updates_gear`,
`test_specialized_worker_drill_and_direct_new_unit_training`,
`test_tower_upgrade_chain_costs_timing_signals_population_and_stats`,
`test_upgrade_validation_rejection_matrix`,
`test_watchtower_auto_attacks_and_healing_shrine_heals`,
`test_wall_upgrade_chain_and_upgrade_only_rejected`,
`test_spawn_position_avoids_completed_walls`,
`test_ai_builds_and_upgrades_watchtowers_when_affordable`.

No world/HUD/AI/map production scripts were edited by TEST-CI. Failures traced to in-flight
world/HUD/map behavior (for example map-expanded bounds/resource layouts and AI pacing)
are left failing and reported above rather than weakened.

## 3. Automated CI workflow

New file `.github/workflows/ci.yml`:

- **Triggers:** `push`, `pull_request`, `workflow_dispatch` (manual input `run_release_smoke`).
- **`fast-checks` job (every push/PR):** `ubuntu-latest`, timeout 20 min, minimal
  `contents: read` permission, concurrency cancellation per ref.
  1. Checkout (`actions/checkout@v4`).
  2. Install pinned official Godot `4.8-stable` Linux binary from
     `godotengine/godot-builds` (`Godot_v4.8-stable_linux.x86_64.zip`), exported as `GODOT_BIN`.
  3. Cache `.godot` import cache (`actions/cache@v4`).
  4. `bash -n` syntax check for CI/export/server shell scripts.
  5. Run `bash tools/run_fast_checks.sh` (import, content validator, fast unit subset,
     parity integration smoke, hygiene last).
  6. Upload fast-check logs as artifact (`if: always()`).
- **`release-smoke` job (manual `workflow_dispatch` only, `run_release_smoke=true`):**
  timeout 45 min, installs pinned Godot + attempts pinned
  `Godot_v4.8-stable_export_templates.tpz` (only required Linux template files, optional
  step `continue-on-error`). Runs `tools/release_smoke.sh` with
  `WARS_OF_ZURNA_BUILD_COMMIT=$GITHUB_SHA`; exit `0` is full smoke PASS, exit `3`
  (templates missing) is accepted as the documented PCK/project fallback PASS with a
  GitHub notice; other exits fail. Uploads `build/logs` artifact.
- Multiplayer E2E shell runners and Windows runtime smoke remain manual/future jobs;
  the fast gate does not include heavy suites.

## 4. Local fast-check gate

New executable script `tools/run_fast_checks.sh` (bash `set -euo pipefail`):

| Step | Default timeout | Contents |
|---|---|---|
| `import` | 240 s | `godot --headless --path . --import` |
| `validator` | 180 s | `tools/run_content_validation.gd` (0 errors/warnings expected) |
| `unit_fast` | 180 s | Explicit fast unit list: `test_test_runner_filter`, `test_game_settings`, `test_match_setup_state`, `test_order_queue`, `test_order_rules`, `test_combat_rules`, `test_counter_rules`, `test_auto_attack_rules`, `test_network_protocol`, `test_skirmish_definitions`, `test_content_models`, `test_building_prerequisites` (102 tests total observed on the final run). |
| `integration_smoke` | 180 s | `tests/integration/test_shared_hud_parity.gd` (1 scene-level parity test). |
| `hygiene` | 180 s | `tests/unit/test_code_hygiene.gd` LAST (typed markers/size/discoverability). |

- Configurable: `GODOT_BIN` (default `/home/a/test/Godot_v4.8-stable_linux.x86_64`),
  `PROJECT_DIR`, `FAST_UNIT_SUITES`, `FAST_INTEGRATION_SUITES`, `FAST_CHECK_LOG_DIR`
  (default `/tmp/opencode/wars_of_zurna_fast_checks`), `STEP_TIMEOUT`.
- Targeted mode: setting `TEST_FILTER` runs only `tests/run_suites.gd` with
  `SUITES` (or `TEST_SUITES`/`FAST_UNIT_SUITES`) and `TEST_FILTER`; no batch rerun.
- Each step logs to its own file, prints `[PASS]`/`[FAIL] label elapsed log`, and the
  script exits non-zero on any failure with a final `FAST CHECKS: PASSED/FAILED (...)`.
- Measured local runtimes (this host, 2026-12-28): see section 6.
- Heavy suites are intentionally excluded: `test_skirmish_world.gd` took ~194 s and
  `test_skirmish_match.gd` ~70 s on first capture; CI uses explicit fast files only.

## 5. Test-efficiency policy

- Run only targeted suites/methods for files you change; when a test fails, rerun ONLY
  that failing test method (`TEST_FILTER=...`) never a whole passing batch/suite.
- Use `tools/run_fast_checks.sh` for the local gate; run `test_code_hygiene.gd` and the
  content validator LAST (the fast script orders hygiene last).
- Do not run repeated E2E/balance loops during small fixture fixes. The balance loop
  (`tools/run_balance_loop.gd` / `docs/BALANCE_REPORT.md`) is **deferred** for #27 until
  HERO-RPG world edits land; the lead runs it once after Wave A (see `docs/NEXT_TODO.md`).
- Report exact commands/counts and distinguish targeted reruns from full-suite runs.

## 6. Validation evidence (TEST-CI workstream)

- `tests/unit/test_test_runner_filter.gd`: 3/3 PASS (full suite targeted run).
- `test_auto_attack_world.gd::test_disabled_option_is_legacy_neutral`: PASS after fix
  (`FILTERED: 1/8 tests ...`).
- `test_skirmish_match.gd` fixed methods: batches of 16, then 7, then 3, then 1 method
  rerun; 22/23 methods PASS (1 minimap method deferred map-sensitive). Also 3 helper-
  affected previously-passing methods rerun PASS. No full 23-test rerun was performed
  after the initial capture (per rerun-only-failing rule).
- `test_skirmish_world.gd` fixed methods: 14-method batch (10 PASS, 4 re-fixed), then
  4/4 PASS, then 2/2 PASS, then AI watchtower 1/1 PASS; 17/20 initial failures fixed;
  3 remaining map/timing tests documented above. No full 33-test rerun was performed.
- `test_fog_exploration_world.gd`: 4/4 PASS (single capture run).
- `test_skirmish_hud_resource_panel.gd`: 7/7 PASS (single capture run).
- `bash -n tools/run_fast_checks.sh`: PASS.
- Content validator: `RESULT: PASSED (0 error(s), 0 warning(s))`.
- `tools/run_fast_checks.sh` final local run (exit `1`, wall 69 s):
  - `[PASS] import 7s` (`import.log`)
  - `[PASS] validator 4s` (`RESULT: PASSED (0 error(s), 0 warning(s))`)
  - `[PASS] unit_fast 23s` (`SUITES: 102 tests, 0 failed`)
  - `[PASS] integration_smoke 33s` (`test_shared_hud_parity.gd`: 1 test, 0 failed)
  - `[FAIL] hygiene 2s`: 3/4 methods pass; `test_script_size_budget` fails on a
    concurrent-workstream file not touched by TEST-CI:
    `res://scripts/networking/skirmish/skirmish_room_simulation.gd: 1014 lines (budget 1000)`
    (measured 1013 lines shortly after; still over budget). TEST-CI's new files pass
    typing/marker/discoverability checks; no production scripts were edited here.
  - `FAST CHECKS: FAILED (4 passed, 1 failed, 69s)`.

## 7. Known follow-ups for the lead

1. Split `scripts/networking/skirmish/skirmish_room_simulation.gd` below 1000 lines (owned
   by the networking/PERF workstream) so the hygiene step/fast gate is green.
2. MAP-ISLAND-EXPAND: re-baseline map-sensitive fixtures after map expansion:
   `test_skirmish_match.gd::test_minimap_wired_blips_clicks_drag_polygon_and_blocks_world_clicks`,
   `test_skirmish_world.gd::test_scenario_setup_players_resources_and_nodes`,
   plus AI timing tests (`test_ai_gathers_builds_trains_and_attacks_through_public_intents`,
   `test_ai_specialization_sequence_is_deterministic`) and recheck
   `test_skirmish_hud_resource_panel.gd` seed/map assertion.
3. Align `docs/TESTING.md`, `docs/RELEASE.md`/`docs/RELEASE_CHECKLIST.md` and
   `docs/KNOWN_LIMITATIONS.md` with this landed CI workflow, fast-check script, runner
   filter, and the deferred balance loop (run once after HERO-RPG lands).
4. Optionally run the manual `release-smoke` workflow dispatch once on GitHub to verify
   template download/fallback behavior in the hosted runner (not runnable locally as CI).

## 8. Stale-fixture cleanup wave (2026-12-28, non-map suites)

Every listed suite was captured ONCE in a baseline batch; only failing methods were rerun
with `SUITES=... TEST_FILTER=... godot --headless --path . --script res://tests/run_suites.gd`.
No map files/data/tests owned by `MAP-ARCHETYPES-CONFIG` were touched.

| Suite / method | Initial failure (baseline) | Cause / fix | Status |
|---|---|---|---|
| `tests/unit/test_roster_expansion.gd::test_age_gating_matrix_for_new_roster` | Imperial unlocked units 60 vs 61 | Derive shared roster counts from registry minus nation-unique ids (61 units / 42 buildings). | **FIXED** (targeted rerun PASS) |
| `tests/unit/test_roster_expansion.gd::test_grand_bastion_upgrade_chain_stats_and_gating` | Target HP 46.8 instead of 60 before range shot | Fixture placed target at tower +X, which could land inside Town Center defensive range on the expanded map. Target now placed outward along camp->tower axis using the definition's `attack_range` +/-0.5. | **FIXED** (targeted rerun PASS) |
| `tests/unit/test_roster_wave2.gd` (11 tests) | None in baseline | Already fixed by earlier ECONOMY/roster work; no edit. | **VERIFIED PASS** (baseline only) |
| `tests/unit/test_ages.gd` (5 methods) | Age costs/times 42/38/50, old wood/stone costs, missing gates in unlocked buildings | `EXPECTED_AGES` updated to current food-priced costs (`{food:250}`, `{gold:70,food:180}`, `{gold:180,food:240}`), times 45/48/65, Gate unlocks added; service timing tests derive `research_time` from definitions; checked helper grep count comment corrected. | **FIXED** (5/5 targeted rerun PASS) |
| `tests/unit/test_skirmish_ages.gd::test_feudal_advance...`, `::test_castle_advance...`, `::test_imperial_advance...` | Counts 26/12, 52/17, 60/20 | Updated cumulative counts to 27/13, 53/19, 61/22; unlock checks include transport ship, expansion ships, gates, `tech.reinforced_transports`/`tech.armored_transports`. | **FIXED** (3/3 targeted rerun PASS) |
| `tests/unit/test_skirmish_ages.gd::test_ai_reaches_feudal_deterministically_and_keeps_playing` | No research/Castle within 720 s | AI economy pacing/host plan issue; not weakened by lowering assertions. Deferred (see below). | **DEFERRED (AI/economy pacing)** |
| `tests/unit/test_ship_expansion.gd::test_new_ship_definitions_match_contract_table` | Stale expansion ship costs/train times/trade | Table updated to current authored data (40/15/11s etc.; cog trade 0.35). | **FIXED** (targeted rerun PASS) |
| `tests/unit/test_ship_expansion.gd::test_dock_cannot_train_bombard_galleon_but_shipyard_accepts_it` | `no_spawn_space` for dock/shipyard training | Fixed dry coordinates (1,1)/(4,1) replaced by valid shoreline sites found via `_find_shore_dock_site` (player-aware, avoids overlap). | **FIXED** (targeted rerun PASS) |
| `tests/unit/test_naval.gd::test_ship_definitions_load_validate_and_match_contract_table` | Stale base/ship costs, flagship HP 480, iron/food columns | Expected table updated to current data (fishing boat 50w, war galley 70/35, ram 90/40, fire 65/40, flagship 560 HP/110/70/30s, expansion hulls). | **FIXED** (targeted rerun PASS) |
| `tests/unit/test_naval.gd::test_dock_definition_requires_water_trains_ships_and_drops_food` | Dock HP 520 -> 480, footprint 2.8x2.0 -> 3.3x2.2, cost 120/30 -> 100/0, time 20 -> 22 | Expectations updated to current `data/buildings/dock.tres`; train list contract unchanged. | **FIXED** (targeted rerun PASS) |
| `tests/unit/test_skirmish_hud_icons.gd::test_registry_content_keys_are_known_and_have_distinct_dedicated_icons` | 6 tier building keys + 4 gate keys missing/fallback-duplicate | **Production gap** in `scripts/presentation/skirmish/skirmish_hud_icons.gd`: added KNOWN_KEYS entries and dedicated procedural glyphs for Veteran/Elite Barracks/Archery Range/Stable and Wooden/Stone/Reinforced/Great Gates (test contract not weakened). | **FIXED (production presentation fix)** (targeted rerun PASS) |
| `tests/unit/test_skirmish_drill.gd` (2 methods) | Old wood/gold drill costs, missing food keys, old train durations, food-only cheaper check | Cost/time expectations updated to current definitions; `get_drill_cost` checks all 4 resource kinds and food-only units for discount; production-service test derives militia duration from definition. | **FIXED** (2/2 targeted rerun PASS) |
| `tests/integration/test_livestock_control.gd::test_request_move_livestock_validation_and_feedback` | Worker did not reach sheep within 8 s | Arena on expanded map is far from player spawn; fixture teleports the carrier worker next to the target sheep before the carry order. | **FIXED** (targeted rerun PASS) |
| `tests/integration/test_skirmish_field.gd` (2 methods) | Field wood 50 vs 40 (and follow-on wood math) | Derived build/replant wood from `BuildingDefinition` and Farmer fee from specialization definition. | **FIXED** (2/2 targeted rerun PASS) |
| `tests/integration/test_hero_rpg_world.gd::test_kill_building_site_xp_levelup_stats_and_award_gates` | Player 99 expected `no_hero`, got `eliminated` | Current gate precedence rejects inactive/unknown players as `eliminated` before hero lookup; expectation/message updated. | **FIXED** (targeted rerun PASS) |
| `tests/integration/test_network_skirmish_match.gd::test_shared_hud_selection_commands_inspect_and_intents` | Wall line positions size 2 vs 3 | Tile-wall planner emits all cells between endpoints; assertion now compares sent positions to `input.get_wall_points()` (>2). | **FIXED** (targeted rerun PASS) |
| `tests/integration/test_skirmish_net_sync.gd::test_extended_command_codec_matrix` | Matrix missing 29th action `garrison_alarm` | Added valid `garrison_alarm` request entry; codec unchanged. | **FIXED** (targeted rerun PASS) |
| `tests/integration/test_skirmish_net_sync.gd::test_fog_interest_hides_enemy_bytes_and_reveals_scout` | Resource node not explored; scout reveals no enemy entity | Map/fog layout dependent; deferred to MAP wave. | **DEFERRED (map/fog)** |
| `tests/integration/test_skirmish_world.gd::test_farmer_and_miner_gather_faster_than_generic` | 6 s stone probe rounded 3 vs 3 | Extended stone probe window to 10 s so the authored 0.8 vs 0.64 rate difference is measurable. | **FIXED** (targeted rerun PASS) |
| `tests/integration/test_skirmish_world.gd::test_request_move_and_stop_validate_and_spread_units` | Units still moving after 8 s (expanded map distance) | Wait loop now advances until all units arrive (max 30 s) instead of fixed 8 s; arrival/spread assertions unchanged. | **FIXED** (targeted rerun PASS) |
| `tests/integration/test_skirmish_world.gd::test_wall_upgrade_chain_and_upgrade_only_rejected` | Barracks expected `upgrades_to == ""` | Tiered Barracks now upgrades to `building.barracks_veteran`; non-tier examples switched to campfire/blacksmith/house and explicit Barracks tier assertion added. | **FIXED** (targeted rerun PASS) |
| `tests/integration/test_nation_world.gd` (6 methods) | Stale building HP bases (500/520/unique), gathered stone exact counts, agriculture food cost, research timings, counter-tag damage on archer vs swordsman, Feudal sanctum probe position | HP derived from current building definitions; stone gather checks relative + cargo; research funding includes food and finish times derive from `research_time`; ranged damage derives from `CounterRules.get_counter_multiplier`; Feudal positions re-probed with actual 3.3 footprint sanctum. Also fixed `%` formatting typo in assertion message. | **FIXED** (6/6 targeted rerun PASS, no ERROR lines) |
| `tests/integration/test_skirmish_world.gd::test_ai_gathers_builds_trains_and_attacks_through_public_intents` | AI completed only Resource Camp + Farm by 250 s; no Barracks/drill/attack | Map/economy/AI pacing dependent; no assertion weakening. Deferred to MAP/AI. | **DEFERRED (map/AI pacing)** |
| `tests/integration/test_skirmish_world.gd::test_ai_specialization_sequence_is_deterministic` | 12 s resource snapshot mismatch (food 100 vs 110) | Map-distance/resource timing dependent. Deferred. | **DEFERRED (map/AI pacing)** |
| `tests/integration/test_skirmish_world.gd::test_scenario_setup_players_resources_and_nodes` | Old 64x58 bounds, 1600 HP, 55 nodes, forest/tree counts | Map baseline/layout owned by MAP wave. Deferred. | **DEFERRED (map)** |
| `tests/integration/test_skirmish_hud_contextual.gd`, `test_field_state.gd`, worker specialization suites, `test_skirmish_hud_roster.gd` | None in baseline | No edits needed. | **VERIFIED PASS (baseline only)** |

Not rerun in this wave (map-owned/deferred; baseline not recaptured here):
`test_skirmish_hud_resource_panel.gd` (seed/map name), `test_skirmish_match.gd` (minimap
blip/bounds), `test_trader_delivery_world.gd` (worker stuck on map node/nav), plus all
MAP-ARCHETYPES-CONFIG map suites. Exact baseline suite runs executed once this wave:
unit group (14 declared paths, 13 loaded + 1 non-existent path in wrong folder) `92 tests,
19 failed`; integration group A `40 tests, 7 failed`; integration group B `46 tests, 12 failed`.
End-of-wave `tools/run_content_validation.gd` and `tests/unit/test_code_hygiene.gd` run once
(last) — see handoff report for exact results.

## 9. Deferred map-dependent fixture cleanup wave (2026-12-28, after MAP/ECONOMY/GARRISON/TIERS)

Baseline captured ONCE per candidate suite before edits:
- Batch A (`test_skirmish_hud_resource_panel.gd`, `test_trader_delivery_world.gd`,
  `test_battlefield_visuals.gd`, `test_match_flow_hud.gd`, `test_resign_and_gathered_world.gd`):
  `26 tests, 5 failed`.
- Batch B (`test_skirmish_net_sync.gd`, `test_skirmish_match.gd`): `37 tests, 2 failed`.
- Only the 7 failing methods were rerun afterward in one filtered invocation
  (`SUITES=... TEST_FILTER=...`): `FILTERED: 7/54 tests in 5 suite(s) (47 skipped)`,
  `SUITES: 7 tests, 0 failed`. Passing suites/methods were not rerun.

| Suite / method | Initial failure (baseline, once) | Cause / fix | Status |
|---|---|---|---|
| `tests/integration/test_skirmish_hud_resource_panel.gd::test_idle_workers_button_states_selection_and_fallback` | `disabled idle button text is dimmed` (expected `font_disabled_color.a < 0.9`) | Accessibility high-contrast theme intentionally raised disabled text alpha to 0.95. Fixture now checks a distinct disabled color, lower luminance than enabled text, and accessible opacity (`>= 0.9`); production theme untouched. Other 6 methods (map name `Test Valley #4242`, resource column/tooltip/chat) passed baseline. | **FIXED** (targeted rerun PASS) |
| `tests/integration/test_skirmish_match.gd::test_minimap_wired_blips_clicks_drag_polygon_and_blocks_world_clicks` | Hardcoded 3 units/side, 14 resources, old `-22..22 / -19..19` bounds; minimap 56/158 resource blips (`blip counts match` failed) | Scenario now has 4 units/side (2 Workers + Militia + hero) and 158 nodes on expanded 144x132 Test Valley. Test derives unit counts from `world.get_units`, resource/count expectations from live selectables, and bounds from `world.get_bounds()`. **Minimal presentation fix** in `scripts/presentation/skirmish/skirmish_minimap.gd::_is_blip_visible`: return visible when `world.is_fog_enabled()` is false (runtime fog-off toggle previously still filtered neutral resources by stale explored grid). | **FIXED (presentation fix + targeted rerun PASS)** |
| `tests/integration/test_skirmish_net_sync.gd::test_fog_interest_hides_enemy_bytes_and_reveals_scout` | `streamed resource node must be explored or visible`; `scout reveals at least one enemy entity` | (1) Wire coordinates quantize at 0.05 m; deer id 74 mirror x `-30.0` crossed a fog-cell boundary from true `-30.007`. Test now checks the live world node resolved by id at its true position. (2) Expanded duel spawns are ~110 m apart; fixed 14 s scout loop was too short. Loop bound now derives from planar distance, `fighter.definition.move_speed` (1.8x detour slack + 8 s). No sync/fog production code changed. | **FIXED** (targeted rerun PASS) |
| `tests/integration/test_trader_delivery_world.gd::test_trader_without_market_waits_throttled_and_resumes_when_market_built` | `SCRIPT ERROR: Out of bounds get index '0'`; `trader filled cargo without a Market` expected 10 got 0; no missing-market feedback | Fixture placed trader at fixed `nearest_node + (2.2,0,0)`, which is blocked on the expanded map, so it stuck in `to_node`. Added `_open_spot_near_node` ring search over unblocked dry land (radius 1.8–3.4 m) and guarded `messages[0]` after the non-empty assertion. Other 5 suite methods passed baseline. | **FIXED** (targeted rerun PASS) |
| `tests/integration/test_battlefield_visuals.gd::test_building_damage_stages_burning_and_rubble_through_world`, `::test_upgrade_reapplies_team_visuals_and_refreshes_damage_visual` | `advance to Feudal requested: not_enough_resources`, downstream `open placement for building.wooden_wall` / `watchtower upgrade available: age_locked` | `_advance_player_to_feudal` topped up wood/stone/gold but not food; Feudal now costs 250 food. Added `"food": 100` to fixture reserve so all cost kinds are covered. | **FIXED** (3/3 targeted rerun PASS) |
| `tests/integration/test_battlefield_visuals.gd::test_starting_forces_have_team_colors_and_resource_nodes_stay_neutral` | `sheep near camps are claimed by their nearest nation` (owned sheep count 0) | Expanded-map sheep spawn bands place sheep 11.9–16.9 m from camp, outside `LivestockRules.CLAIM_RADIUS` (9 m), so none auto-claim at start. Fixture relocates one sheep within claim radius before the ownership tick (same approach as `test_sheep_domestication_world`); claim rule unchanged. **Map/economy follow-up note:** starter sheep bands now exceed claim radius; lead/map owner should decide whether to tune bands/radius without weakening the rule. | **FIXED fixture (targeted rerun PASS); map/economy note deferred** |
| `tests/integration/test_match_flow_hud.gd` (5 methods), `tests/integration/test_resign_and_gathered_world.gd` (4 methods) | None in baseline (regression check after accessibility/economy waves) | No edit needed. | **VERIFIED PASS** (baseline only, not rerun) |

Deferred / not run:
- `tests/integration/test_skirmish_world.gd::test_scenario_setup_players_resources_and_nodes`
  (old 64x58 bounds, 1600 HP, 55 nodes) — **DEFERRED (AI-owned concurrent file)**: file and
  `scripts/ai/skirmish_ai_controller.gd` were actively modified by AI-RECOVERY during this
  wave (`git status` showed `M tests/integration/test_skirmish_world.gd`); not run or edited.
  AI pacing methods in the same file (`test_ai_gathers_builds_trains_and_attacks_through_public_intents`,
  `test_ai_specialization_sequence_is_deterministic`) remain with AI-RECOVERY.
- Optional candidate suites not known failing (`test_hero_rpg_hud.gd`,
  `test_worker_nation_cost_hud.gd`, `test_skirmish_hud_contextual.gd`,
  `test_hud_inspect_menu.gd`, `test_passive_income_world.gd`,
  `test_garrison_alarm_world.gd`) were **NOT RUN** in this wave (no known failure evidence;
  avoiding unnecessary suite runs per AGENTS §0.2).

End-of-wave checks (run once, last): `tools/run_content_validation.gd` → `RESULT: PASSED
(0 error(s), 0 warning(s))`, 216 resources loaded, 9 registries (172 entries);
`tests/unit/test_code_hygiene.gd` → `SUITES: 4 tests, 0 failed`.

## 10. Map-generation sweep fixture decision (2026-12-31)

`tests/unit/test_multiplayer_map_generation.gd` was carried uncommitted from the map-load
performance wave. After MAP-ISLAND-EXPAND (4× area), the original all-presets × 7-seeds ×
all-counts sweep became impractical (even the reduced single-seed/capacity version takes ~54 s;
full sweep would take minutes per changed run). Decision: keep this suite as a fast
representative sweep (one production seed 317 at capacity per preset + determinism, sanitize,
authored-base, open-field and resource-multiplier checks), rename its sweep method honestly,
update stale lake-radius comment (duel 8.4–10.4, huge 10.4–12.8), and rely on
`test_map_count_expansion.gd` + `tests/integration/test_map_coverage.gd` for broad
archetype/preset/count coverage. Targeted run of this suite once after comment/method-name
update: **6/6 PASS in ~54 s**.

## 11. Post-repair/balance fixture sweep (2026-12-28, after REPAIR-CANCEL / BALANCE-FIX-AI)

Map sweep §10 is unchanged; no map files, production scripts, data, or core docs were edited
in this wave (tests + this doc only). Baselines were captured once per candidate suite before
edits:
- Unit batch (`test_skirmish_technology.gd`, `test_hud_upgrade_options.gd`,
  `test_skirmish_hud_visibility.gd`): **28 tests, 3 failed** (one method each).
- `test_skirmish_hud_pass3b.gd`: **7 tests, 4 failed**.
- `test_skirmish_world.gd` targeted baseline (`TEST_FILTER=test_scenario_setup_players_resources_and_nodes`):
  **1/33 selected, 1 failed** (other 32 methods not run in this wave).

Only the eight failing methods were rerun after fixes in one filtered invocation
(`SUITES=<5 suites> TEST_FILTER=<8 methods>`): `FILTERED: 8/68 tests in 5 suite(s) (60 skipped)`,
`SUITES: 8 tests, 0 failed`.

| Suite / method | Initial failure (baseline, once) | Cause / fix | Status |
|---|---|---|---|
| `tests/unit/test_skirmish_technology.gd::test_masonry_building_health_ratio_tower_damage_and_no_kill_on_refresh` | Expected enemy militia HP `43.9` (`60 - 16.1`), got `37.0` (23 damage) | Town Center now authors defensive fire (`6.0` damage, `7.5 m`), and Masonry's `tower_damage_multiplier` scaled its hit too (`6.9`), so the target placed 4 m from the watchtower took both hits (`16.1 + 6.9 = 23`). Test now derives base building HP/attack from `BuildingDefinition` × `get_nation_building_hp_multiplier`, keeps the x1.25 health / x1.15 tower-damage / 1-HP clamp / refresh assertions, and places the target inside watchtower range while clear of every other armed owned building so the applied hit equals the resolved `16.1` watchtower damage alone. | **FIXED** (filtered rerun PASS) |
| `tests/unit/test_hud_upgrade_options.gd::test_stone_wall_renders_gate_and_tower_tiles_with_payloads` | Gate `icon_key` expected `action.upgrade_gate`, got `building.stone_gate`; gate render fallback assertion failed | `building.stone_gate` is now a known HUD icon key (dedicated Stone Gate glyph from the tier/gate icon wave); `building.wall_tower` remains a fallback conversion (`action.upgrade_tower`). Updated icon-key/render expectations while preserving target_id/meta/cost/time/tooltip/click payload and distinct-glyph assertions. | **FIXED** (filtered rerun PASS) |
| `tests/unit/test_skirmish_hud_visibility.gd::test_building_hosted_progression_and_upgrade_tiles` | Town Center tabs expected `[train, age]`, got `[train, age, garrison]` | Town Center is a `GarrisonCatalog` host and now exposes its Garrison tab; expectation updated to `[train, age, garrison]`. | **FIXED** (filtered rerun PASS) |
| `tests/integration/test_skirmish_hud_pass3b.gd::test_match_wires_seed_subtitle_nations_minimap_water_audio_and_providers` | Town Center tabs expected `[train, age, hero]`, got `[train, age, hero, garrison]` | Same Garrison tab addition; expectation updated to include `garrison`. | **FIXED** (filtered rerun PASS) |
| `tests/integration/test_skirmish_hud_pass3b.gd::test_research_flow_hosted_real_clicks_progress_completion_and_esc` | Tooltip expected `50 wood, 20 gold`; spend expected 50 wood / 20 gold | Agriculture is authored as `20 wood + 50 food` now (`research_time 16s`). Tooltip and per-resource spend assertions derive from `get_technology_definition(&"tech.agriculture").resource_cost`; partial progress and completion wait derive from `research_time / get_nation_research_speed_multiplier` and `world.get_research_progress`. Real click/feedback/combat log/Esc flow unchanged. | **FIXED** (filtered rerun PASS) |
| `tests/integration/test_skirmish_hud_pass3b.gd::test_age_advance_real_click_progress_completion_and_icon` | Tooltip expected `0 wood, 0 stone`; click showed no feedback/advancing, then 17 downstream state/progress/icon/castle assertions failed | Feudal Age now costs `250 food` (not wood/stone) and the 100 starting food could not afford it, so the dimmed click correctly started nothing. Test now derives cost text from `resource_cost`, funds any authored cost deficit before the real click, asserts all authored resource spends (250 food), and derives effective duration (`research_time / nation research speed`), completion age id/names, icon key and required-building tooltip from definitions. Real click/advance/progress/feedback/log/blocked-click assertions preserved. | **FIXED** (filtered rerun PASS) |
| `tests/integration/test_skirmish_hud_pass3b.gd::test_building_upgrade_tab_real_click_dim_gate_and_world_feedback` | Watchtower tabs expected `[upgrade]`, got `[upgrade, garrison]`; upgrade text expected `70w 70s`, got `25w 100s`; progress expected `50%`, got `44%` after 7s | Watchtower is a garrison host too; Guard Tower authored cost is `25w 100s` and build/upgrade time is `16s` (so 7s = 44%). Expected tab list, button text/compact cost, start/completion feedback, upgrade duration, mid-progress percentage and next-tier name now derive from definitions/world (`get_building_definition`, `get_upgrade_time`, `get_upgrade_progress`). Real click/dim gate/affordability/resource spend/log/next-tier assertions preserved. | **FIXED** (filtered rerun PASS) |
| `tests/integration/test_skirmish_world.gd::test_scenario_setup_players_resources_and_nodes` | Old 64x58 bounds, 1600 TC HP, old counts (55 nodes/trees 24/wood 4/stone 4/gold 4/berry 4/sheep 6/deer 4/boar 2/fish 3) and gold/stone amount ranges | Re-baselined dynamically after map expansion/balance: bounds from `world.get_map_definition().playable_bounds` (144x132), TC HP from definition × nation building-HP modifier, expected resource counts/amount ranges from `MapGenerator.build_resource_layout(map_definition)` (158 nodes), and selectable count from live resources + units + buildings. Per-node validity/dryness/water/building-clearance/selectability checks preserved. | **FIXED** (filtered rerun PASS) |

Deferred / not rerun:
- Passing methods in the baseline runs were not rerun: 25/28 unit tests, 3/7 pass3b tests
  (`test_audio_pause_and_threat_markers_are_pause_aware`,
  `test_combat_log_paged_toggle_wheel_and_world_feedback`,
  `test_enemy_selection_counter_hints_and_safe_fallback`).
- Remaining 32 methods of `tests/integration/test_skirmish_world.gd` were not run in this
  wave: AI/economy pacing methods were recently updated by BALANCE-FIX-AI and the other
  methods passed/had targeted fixes in earlier waves; no non-AI failure evidence.
- No full-suite/fast-gate run; no content validator or `test_code_hygiene.gd` run because no
  production scripts, data, or tools changed. `git diff --check` passed (test/doc edits only).
