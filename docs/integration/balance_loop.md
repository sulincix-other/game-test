# Integration — Balance Loop & Age Cost Rework

Status: landed (2026-12-27). Deterministic headless balance loop + AoE-style escalating age costs.
Full round log, evidence and blockers: `docs/BALANCE_LOOP.md`. Latest raw output:
`docs/balance_loop_latest.json` / `docs/balance_loop_latest.md`. Unit report: `docs/BALANCE_REPORT.md`.

## What changed

- `data/ages/feudal.tres`: 190 wood / 40 stone / 0 gold, 48 s advance (was 80/40/0, 14 s).
- `data/ages/castle.tres`: 130 wood / 70 stone / 140 gold, 45 s advance (was 120/80/40, 20 s).
- `data/ages/imperial.tres`: 240 wood / 130 stone / 300 gold, 70 s advance (was 150/100/80, 28 s).
- `data/ages/outpost.tres`: unchanged (0/0/0, 5 s free first age).
- Age `description` strings rewritten for the new outlay; unlock lists, required buildings, perks and
  pop bonuses unchanged. `data/ages/*.tres` are the only data files changed by this pass.
- New `tools/balance_match_simulator.gd` (`BalanceMatchSimulator`): boots real `SkirmishWorld` on
  Test Valley (authored/seeded maps) with AI on every slot, fixed dt 0.1, 5 default scenarios
  (3 duels + 4p FFA + 4p 2v2; fixed seeds/nations), per-player age timestamps, gained/spent flow,
  trained/lost units, buildings, techs, peaks, checkpoints, `aggregate_results()`,
  `weighted_cost()`, `format_time()`, `build_markdown()`, `evaluate_targets()`.
- New `tools/run_balance_loop.gd` (SceneTree runner): `--quick`, `--scenario=`, `--max-seconds=`,
  `--dt=`, `--out=`, `--md=`, `--write-report`, `--json`; prints Markdown + target check + unit
  efficiency summary + age costs; exit 1 on scenario error.
- New `tests/unit/test_balance_loop.gd` (7 tests): age cost escalation/guards, Feudal stone ≤ 70 /
  no-gold guard, weighted-cost/format helpers, scenario batch sanity, aggregate stats,
  target evaluation, target-check Markdown.
- Updated tests for the new age values (permission: age-cost assertions only):
  `tests/unit/test_ages.gd`, `tests/unit/test_skirmish_ages.gd` (costs/timings + AI Feudal bound
  120 → 320 s; loop 3200 ticks), `tests/unit/test_skirmish_tech_bonuses.gd`,
  `tests/unit/test_skirmish_technology.gd`, `tests/integration/test_building_progression.gd`.
- Docs: `docs/BALANCE_LOOP.md` (new), `docs/integration/balance_loop.md` (new),
  `docs/GAME_DESIGN.md` (ages row), `docs/AGES_CONTRACT.md` (age table + targets/tests text),
  `docs/BALANCE_AUDIT_CONTRACT.md` (pacing windows/bands), `docs/BALANCE_REPORT.md` (regenerated:
  68 units, composite median 0.2187, 8 above / 7 below ±40%).
- Not touched: `skirmish_world.gd`, `skirmish_ai_controller.gd`, `skirmish_build_placer.gd`,
  HUD/match/command-menu, networking/duel, sheep, animation/model factory/building entities,
  worker specialization files/tests, `skirmish_unit_entity.gd`.

## Final measured state (Round 4, current worker-spec data)

5 scenarios, 66.3 s wall, 3/5 finished; Feudal 13/14 median 3:15 PASS; Castle 1/14 at 8:48 FAIL;
Imperial 0/14 FAIL; match end median 6:03 FAIL; snowball guard PASS → 2/5 targets.

Open blockers (details/evidence in `docs/BALANCE_LOOP.md`): AI Campfire rush + no Campfire
rebuild, Castle Blacksmith gate with late AI build order, Imperial unreachable, bimodal match
length (5–6 min duels vs 18 min stalls), 15 unit-efficiency outliers untuned.

Note: another agent changed `data/worker_specializations/*.tres` at 20:53:44 during the R3 run
(not this pass); rounds after that use the new fees and are not directly comparable to R1/R2.
