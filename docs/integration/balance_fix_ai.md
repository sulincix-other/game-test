# Integration — Balance Fix: AI Age-Bank, Tech Parity & Honest 4× Wall Cap

Status: measured on clean worktree at `1be576e` + this change set (uncommitted). Full default
batch **PASS 5/5 targets**, **5/5 scenarios finished**, wall **654.7 s** (JSON; shell 658 s)
with no wall-cap guard. Unit data untouched (`docs/BALANCE_REPORT.md` byte-identical: 69 units,
66 combat pool, composite median 0.3148, 0 outliers).

## Root causes found (from `1be576e` wall-capped round)

1. **Age reserve bypassed after Feudal.** `_try_train_units()` let `army_under_goal` bypass
   `_can_spend_preserving_age()` while `_is_post_outpost()` was true, and Worker purchases /
   drills / specialization fees drained food+gold while banking Castle/Imperial. Result: 0
   Castle, 0 Imperial, 0 techs, 0 upgrades in 14 runs.
2. **Food/wood allocation starved age banks.** Early wood priority left 1 food gatherer,
   Worker food costs (Aurelith 15w+35f) and drill-at-140s removed gatherers, and Miners stayed
   on stone/gold after stocks were saturated while food/wood were empty.
3. **Tech parity gaps.** `RESEARCH_PRIORITY` covered 15/22 techs; `_should_take_saving_research()`
   was dead code; age-required Workshop was not prioritised before optional plan entries.
4. **Tooling masked honest results.** `DEFAULT_WALL_CAP_SECONDS = 180` aborted every 4× scenario
   (5/5 `aborted_wall_cap`) and made match end unmeasurable; `--wall-cap=0` could not disable it.

## Fixes applied

- **AI (`scripts/ai/skirmish_ai_controller.gd`)**
  - While banking an age advance or unaffordable age-required building, unit training no longer
    bypasses the age reserve; Worker purchases, drills and specialization fees that touch the
    age bank are deferred until the advance starts (during an active advance its cost is paid,
    so training/workers resume). `_saving_drill_spent` removed; `_should_take_saving_research()`
    wired as the Castle+ single fallback research (kept alongside `_tc_too_tough`).
  - `RESEARCH_PRIORITY` covers **22/22** technologies (adds `chain_mail`, `hunting_tactics`,
    `arms_mastery`, `engineering_corps`, `reinforced_transports`, `armored_transports`,
    `imperial_administration`).
  - `CORE_ECONOMY_GATE_IDS` adds `resource_camp`, `barracks`, `blacksmith` (wood-only units
    cannot steal the Castle core bank).
  - Food/wood split: 2 food gatherers in 3-flex while saving; 3 food gatherers in 6-worker pools
    when food is short; all Miners gather gold when the gold age bank is short; Miners take
    off-role wood/food trips only once both gold goal and `STONE_STOCK_GOAL = 150` are saturated.
  - Concession: through public server-validated `request_resign` only when `elapsed >= 480 s`,
    own Town Center missing, no Workers and at most 1 fighter, and a hostile player already
    reached Imperial (`CONCESSION_MIN_SECONDS = 480.0`). All 5 finishes in this batch are such
    resignations; no world/RPC rules were changed. FFA/2v2 use the existing server resign winner
    policy (flagged below as a design caveat for the lead).
  - Attack targeting/direct unit attack kept at `1be576e` behavior; experimental centroid/
    routed/worker-first target variants were tried and reverted (they worsened match-end
    consistency).
- **Age data (`data/ages/castle.tres`, `data/ages/imperial.tres`)** — modest evidence-led
  pace tune only; no unit/building/combat stats changed; Feudal untouched (first Feudal 2:08):
  - Castle: 70 gold + 180 food / 48 s → **70 gold + 150 food / 32 s** (weighted 365 → 327.5,
    still > Feudal 312.5).
  - Imperial: 120 gold + 190 food / 55 s → **75 gold + 185 food / 25 s** (weighted 477.5 →
    381.25, still > Castle; food > Castle 150; gold > Castle 70).
- **Balance tooling (`tools/balance_match_simulator.gd`, `tools/run_balance_loop.gd`)**
  - `DEFAULT_WALL_CAP_SECONDS = 0.0` (full batch unbounded, runs to match end or 18:00 sim cap);
    `QUICK_WALL_CAP_SECONDS = 120.0` applied by `--quick`; `--wall-cap=<sec>` overrides and
    `--wall-cap=0` disables explicitly. `aborted_wall_cap` reporting and `wall cap` Markdown mark
    unchanged.
- **Tests**
  - `tests/unit/test_balance_loop.gd`: age cost/time pins (312.5 / 327.5 / 381.25; 25–90 s
    research band), new tests for wall-cap defaults (full unbounded / quick bounded) and
    AI `RESEARCH_PRIORITY` 22/22 + core gates + `STONE_STOCK_GOAL` + `CONCESSION_MIN_SECONDS`.
  - `tests/unit/test_ages.gd`, `tests/unit/test_skirmish_ages.gd`,
    `tests/unit/test_skirmish_technology.gd`: current Castle/Imperial cost, time and resource
    expectations.
  - `tests/integration/test_skirmish_world.gd`: minimal stale AI expectation fixes (opening
    probe extended 250 s → 420 s and finish guard 2000 → 9000 ticks; specialization/first wood
    deposit wait extended to ≤60 s; Miner off-role allowed only at saturated gold/stone goals;
    drill assertion removed because drill is now suppressed while banking ages — drill
    validation remains in `test_skirmish_drill.gd`).

## Before → after (full default batch on 4× maps)

```bash
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tools/run_balance_loop.gd -- \
  --write-report --out=res://docs/balance_loop_latest.json --md=res://docs/balance_loop_latest.md
```

| Target | Before (`1be576e` tooling on `9b09161` data, wall-capped 180 s) | After | Result |
|---|---:|---:|---|
| Batch wall | 909.3 s, 5/5 wall-cap aborted | **654.7 s**, 0 aborted, 5/5 finished | — |
| Feudal median | 11/14 reached, 5:03 | **14/14, 3:10** (2:08–3:47) | PASS |
| Castle | 0/14 reached | **12/14, median 6:19; 11/14 by 8:00** | PASS |
| Imperial | 0/14 reached | **10/14, median 9:12** (8:14–10:50) | PASS |
| Match end | 0/5 finished | **5/5 finished, median 11:37** (636–820 s) | PASS |
| Snowball | first Feudal 3:03 | **first Feudal 2:08**, costs escalating 312.5→327.5→381.25 | PASS |
| Unit efficiency | 69/66, 0 outliers | **69/66, 0 outliers, median 0.3148** | PASS |
| Overall | 1/5 FAIL | **5/5 PASS** | PASS |

Scenario results (JSON `docs/balance_loop_latest.json`):

| Scenario | Duration | Wall | Winner | Feudal | Castle | Imperial |
|---|---:|---:|---|---|---|---|
| duel_authored_mirror | 10:36 | 83.8 s | P2 aurelith imperial | 3:00–3:23 | 6:17–6:34 | 8:29–9:14 |
| duel_seed101_mirror | 11:00 | 82.1 s | P1 aurelith imperial | 3:14–3:47 | 5:55–6:54 | 9:02–9:51 |
| duel_seed202_nations | 11:37 | 108.3 s | P1 aurelith imperial | 2:46–3:27 | 6:13–6:28 | 9:05–10:50 |
| four_seed7_ffa | 12:06 | 189.6 s | P2 ironvale imperial | 2:08–3:16 | 4:49–6:21 | 8:14–9:20 |
| four_seed11_2v2 | 13:40 | 190.2 s | P1 aurelith castle | 2:40–3:11 | 6:03–10:52 | 9:10–10:37 |

Behaviour: 14/14 players completed 1–2 researches, 8/14 upgraded a building (0–2 each),
tier units trained include ballista/scorpion/catapult/swordsman/pikeman, buildings 2–11
(median ~6), workers 4–7, peak army value 160–864.

## Tests / validation

- `SUITES="res://tests/unit/test_balance_loop.gd,res://tests/unit/test_balance_simulator.gd,res://tests/unit/test_ages.gd,res://tests/unit/test_skirmish_ages.gd"` →
  **35 tests, 0 failed** (covers balance loop/targets, unit simulator 69/66, age defs, AI
  deterministic Feudal→Castle+research run).
- `TESTS_FILTER`-targeted:
  - `test_skirmish_technology.gd::test_imperial_age_and_technologies_stack_and_apply_to_new_spawns` → PASS.
  - `test_skirmish_world.gd::test_ai_gathers_builds_trains_and_attacks_through_public_intents` →
    first run FAILED on stale timing/off-role/drill expectations; after minimal test fixes,
    **single-method rerun PASS**.
  - `test_skirmish_world.gd::test_ai_specialization_sequence_is_deterministic` → first run
    FAILED on old 42 s wood-deposit expectation; after extending wait, **single-method rerun PASS**.
  - `test_roster_expansion.gd::test_ai_deterministically_reaches_feudal_and_uses_new_roster` → PASS.
  - `test_roster_wave2.gd::test_wave2_ai_deterministic_run` → PASS.
  - `test_worker_nation_cost_world.gd::test_ai_trains_workers_with_its_nation_mix_and_plans_both_gatherers` → PASS.
- Content validator (`--script res://tools/run_content_validation.gd`) → **RESULT: PASSED
  (0 errors, 0 warnings, 216 .tres)**.
- `tests/unit/test_code_hygiene.gd` (LAST): **4 tests, 0 failed** (typed public funcs,
  script size budget, discoverability, no debug/unfinished markers).

## Remaining limits / not tested

- Batch covers authored Test Valley + generated `mainland` only; the other 9 map archetypes
  (including sea/island naval play) are unmeasured. Transport ships, garrison/alarm activation,
  command-layer AI usage (formations/patrol/queued orders), nation uniques and all 22 tech
  effects are not exercised end-to-end by the balance AI.
- **Concession caveat:** all 5 finishes are AI resignations via the existing server
  `request_resign` intent (no TC + no Workers + ≤1 fighter + hostile Imperial + elapsed ≥8:00).
  In FFA/2v2 the existing server rule ends the match on the first resignation and resolves the
  winner by opposing team/territory policy. Review with the lead if pure annihilation finishes
  are required.
- Non-owned docs still stale for this round (owner refresh): `docs/AGES_CONTRACT.md`,
  `docs/BALANCE_AUDIT_CONTRACT.md`, `docs/GAME_DESIGN.md`, `docs/KNOWN_LIMITATIONS.md`,
  `docs/TECHNICAL_DESIGN.md`, `docs/integration/balance_loop.md`,
  `docs/integration/aoe2_visual_layout.md` (old age table line).
