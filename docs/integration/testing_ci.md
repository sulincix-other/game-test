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
  `BANNERFALL_BUILD_COMMIT=$GITHUB_SHA`; exit `0` is full smoke PASS, exit `3`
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
  (default `/tmp/opencode/bannerfall_fast_checks`), `STEP_TIMEOUT`.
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
