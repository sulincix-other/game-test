# Testing — Wars of Zurna

> **Rev 76 test pruning (2026-12-29):** per explicit user request, the bloated
> 388-suite headless test tree was reduced to **11 pure-logic unit suites / 60 tests**
> (plus the framework/runners). All integration, scene/UI/visual, content-fanout,
> multiplayer process-runner, and fixture suites were deleted: **377 test suites
> (381 `.gd` files, ~151k lines) removed**. Historical evidence remains in
> `docs/integration/*.md`; those files describe deleted tests and are archival only.
> Active verification = the lean unit core below + `tools/run_content_validation.gd`
> + `tests/unit/test_code_hygiene.gd` (LAST).

Engine binary: `/home/a/test/Godot_v4.8-stable_linux.x86_64` (Godot `4.8.stable.official.6b1d9928d`).

## Policy

- Keep tests small, pure-logic, fast, and high-value. Do not add scene/UI/visual/screenshot fanout or duplicate data assertions (content data is checked by the validator).
- Run targeted suites only; on failure rerun **only** the failing method with `TEST_FILTER`.
- Run the content validator and `test_code_hygiene.gd` last after code edits.
- No automated pixel-diff, real-socket E2E, balance-loop, or perf gate is part of the default gate; run export/smoke scripts (`tools/export_all.sh`, `tools/release_smoke.sh`) or benchmarks manually when releasing.

## Remaining suites (11 suites / 60 tests)

| Suite | Tests | Covers |
|---|---:|---|
| `tests/unit/test_test_runner_filter.gd` | 3 | `SUITES`/`TEST_SUITES` CSV/alias/dedup and `TEST_FILTER` exact/suffix selection + summary |
| `tests/unit/test_combat_rules.gd` | 3 | Hero combat resource stats/validation, flat XZ distance |
| `tests/unit/test_counter_rules.gd` | 7 | Dynamic counter tag bonuses, hint text, counter-unit ranking |
| `tests/unit/test_order_rules.gd` | 8 | Attack-move acquisition/leash/resume, rally validation/slots/arrival |
| `tests/unit/test_order_queue.gd` | 6 | Order queue clamps, append/replace/insert/pop, Shift/full semantics, normalize rejections, JSON round-trip |
| `tests/unit/test_network_protocol.gd` | 3 | Per-peer command rate limiter sliding window, isolation, invalid input/sanitization |
| `tests/unit/test_command_layer_codec.gd` | 4 | 39-action allowlist, sanitize/normalize defaults, invalid payload rejection, intent builders |
| `tests/unit/test_security_fuzz.gd` | 8 | Deterministic negative/fuzz corpus: rate limiter categories, wire/snapshot/event/sanitizer/chat/name/room/config/transport guards |
| `tests/unit/test_harvest_logic.gd` | 8 | Harvest rules/yields, carcass/tree/berry stages, shared-hit credit, retarget/fish/ore rules |
| `tests/unit/test_route_planner.gd` | 6 | Deterministic grid A* routing, barriers, enclosed targets, nearest cell, naval domain |
| `tests/unit/test_code_hygiene.gd` | 4 | No debug/unfinished markers, typed public functions, 1000-line budget, script discoverability |

Support files: `tests/framework/test_case.gd`, `tests/framework/test_selection.gd`, `tests/run_suites.gd`, `tests/run_tests.gd`.

## Commands

```bash
# 1. Import / parse check
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import

# 2. Content validator (all data/*.tres definitions + semantic checks)
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tools/run_content_validation.gd

# 3. Targeted suite(s)
SUITES="res://tests/unit/test_combat_rules.gd,res://tests/unit/test_order_rules.gd" \
  timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd

# 3b. Rerun only one failing method
SUITES="res://tests/unit/test_order_rules.gd" TEST_FILTER="test_leash_defaults_and_helpers" \
  timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd

# 4. All remaining unit suites (discovers tests/unit/test_*.gd)
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_tests.gd

# 5. Local fast gate (import → validator → 10 fast unit suites → hygiene LAST)
bash tools/run_fast_checks.sh

# 6. Hygiene last after code edits
SUITES="res://tests/unit/test_code_hygiene.gd" timeout 120 \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd
```

## Verified status (Rev 76)

- Remaining fast unit suites: **56 tests, 0 failed** (`SUITES: 56 tests, 0 failed`).
- `test_code_hygiene.gd`: **4/4 PASS** (run last).
- Content validator: **PASSED (0 errors, 0 warnings)** — 218 `.tres` loaded, 9 registries / 174 entries.
- Not run (deleted / not automated anymore): integration/scene/HUD/UI tests, real multi-process network E2E runners, content-model/roster/age/tier tests, balance loop, perf benchmark, export/smoke. Use manual checklist entries in `docs/RELEASE_CHECKLIST.md` and `tools/` scripts when releasing.

## Adding a test

Add only a small pure-logic suite under `tests/unit/test_<name>.gd` extending `tests/framework/test_case.gd`. Do not reintroduce integration/visual/E2E bloat or tests that duplicate `tools/run_content_validation.gd`. Keep scripts under the 1000-line hygiene budget and type public functions.
