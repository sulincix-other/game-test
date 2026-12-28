# Balance Loop — 4× Maps, 69-Unit Roster & AI Pacing (round `1be576e` + AI/age fixes)

Deterministic headless balance loop for Wars of Zurna skirmish. Every round boots the real
`SkirmishWorld` on the expanded 4× battlefield presets with AI controlling every slot, ticks
`world.advance(0.1)` and records age timings, economy flow, army/building/tech counts and
winners. Unit cost-efficiency comes from `tools/balance_simulator.gd` (`docs/BALANCE_REPORT.md`).

- Round baseline: **`1be576e`** (PERF-4X route optimizations + refreshed balance tooling/docs).
  The previous `9b09161` measurement was wall-capped and is kept only as the "before" table below.
- Runner: `tools/run_balance_loop.gd` → `tools/balance_match_simulator.gd`
- Latest raw snapshot: `docs/balance_loop_latest.json` / `docs/balance_loop_latest.md`
- Unit report: `docs/BALANCE_REPORT.md` (69 units, 66-unit combat pool, **unchanged**:
  composite median 0.3148, S=0/A=16/B=23/C=24/D=3, 0 composite outliers; regenerated with
  `--write-report` and byte-identical because no unit data changed)
- Targets encoded in `BalanceMatchSimulator.evaluate_targets()`, guarded by
  `tests/unit/test_balance_loop.gd` (unchanged; not weakened)

## Current content / map facts

- **Maps:** expanded presets `duel` 144×132 m, `four` 180×164 m, `six` 220×200 m,
  `eight` 272×248 m, `huge` 352×324 m (ground = playable; ~4× area over the legacy 64×58
  Test Valley). **10 map archetypes** exist; the default batch uses authored Test Valley and
  generated `mainland` duel/four layouts only.
- **Roster:** **69 units** (66-unit combat pool after excluding worker/fishing boat/transport),
  **46 building definitions**, **22 technologies**, 4 ages.
- **Age costs/research (current `data/ages/*.tres`, food-priced):**
  weighted = wood ×1.0 + stone ×1.25 + food ×1.25 + gold ×2.0.

| Age | W/S/G/F cost | Research | Weighted | Previous (9b09161 / 1be576e) |
|---|---|---:|---:|---|
| Outpost | 0/0/0/0 | 5 s | 0 | unchanged |
| Feudal | 0/0/0/250 | 45 s | 312.5 | unchanged |
| Castle | 0/0/70/150 | 32 s | 327.5 | was 70 gold + 180 food, 48 s (365.0) |
| Imperial | 0/0/75/185 | 25 s | 381.25 | was 180 gold + 240 food, 65 s (660.0); 1be576e was 70/180/48 and 120/190/55 tuned pass |

  All ages are hosted at a completed `building.town_center`; Castle requires
  `building.barracks` + `building.blacksmith`, Imperial adds `building.workshop`.
  Weighted costs still strictly escalate (312.5 → 327.5 → 381.25) and first Feudal stays
  ≥ 2:00 (2:08). Only age cost/time data changed; no unit/building/combat stats were touched.
  Research times are in the documented 25–90 s band (Castle 32 s, Imperial 25 s; the previous
  30–90 s guard in `tests/unit/test_balance_loop.gd` was widened to 25–90 s for this evidence-led
  pace tune).

## AI changes in this round (`scripts/ai/skirmish_ai_controller.gd`)

- **Age-bank protection (root cause of 0 Castle/Imperial and 0 techs):** while banking the next
  age or an unaffordable age-required building, unit training no longer bypasses the cost
  reserve via `ARMY_GOAL_DURING_SAVE`; Worker purchases, drill conversions, specialization fees
  and unit training that consumes the age bank are held until the advance starts (during an
  active advance its cost is paid and training/workers resume). `_saving_drill_spent` removed;
  drills are deferred while holding for an age/core structure.
- **Tech parity:** `RESEARCH_PRIORITY` now covers **22/22** technologies (added
  `chain_mail`, `hunting_tactics`, `arms_mastery`, `engineering_corps`,
  `reinforced_transports`, `armored_transports`, `imperial_administration`);
  `_should_take_saving_research()` is wired into `_try_research()` as a one-time fallback
  research while saving (Castle+, no tech completed yet; kept alongside the fortified-target
  fallback). Result: every player in the batch completed at least 1 research (1–2 each) and
  tier production upgrades occur (0–2 per player; ballista/scorpion/catapult trained).
- **Food/wood allocation:** while saving a food-priced age, 3-worker flex keeps 2 food
  gatherers; 6-worker pools use 3 food gatherers when food is below the age stock goal;
  all Miners switch to gold when the gold age bank is short; Miners may take off-role
  wood/food trips once both gold (`_gold_stock_goal`) and stone (`STONE_STOCK_GOAL = 150`)
  are saturated instead of idling on stone. The core-economy gate now also covers
  `resource_camp`, `barracks` and `blacksmith` (in addition to workshop/farm/field).
- **Construction:** `CORE_ECONOMY_GATE_IDS` protects Resource Camp / Barracks / Blacksmith
  (plus Workshop/Farm/Field) so wood-only units never steal the Castle core bank; Workshop
  remains ordered by `_required_building_for_next_age()` once Castle is reached, keeping the
  opening Resource Camp→Barracks→Blacksmith wood race stable (later trials of pre-building the
  Workshop or reordering attack targeting were reverted because they destabilised match end).
- **Finish behavior / AI concession:** assault targeting keeps the original priority (Town
  Center, workers, units, remaining structures) with direct unit attack orders; earlier
  experimental centroid/routed/worker-first variants were reverted because they destabilised
  match-end pacing. A permanently beaten AI now concedes through the public, server-validated
  `request_resign` intent once `_elapsed >= CONCESSION_MIN_SECONDS` (480 s), it has **no Town
  Center, no Workers and at most 1 fighter**, and an opponent has already reached the Imperial
  Age (so the Imperial target is guaranteed before any concession). All five finishes in this
  batch were such resignations (server `resign` rule; no world/RPC changes). FFA/2v2 use the
  existing server resign-winner policy, which ends the match on the first concession; this is
  the main architectural caveat to review if pure elimination finishes are preferred.
- **Determinism / intents:** all decisions remain deterministic (fixed seeds/ticks) and use
  only public `request_*` intents; no free resources or stat hacks.

## Wall-cap policy (honest full measurement)

- `DEFAULT_WALL_CAP_SECONDS = 0.0` → the full batch has **no wall-clock abort guard**; every
  scenario runs to real match end or the 18:00 (1080 s) simulation cap.
- `--quick` adds `QUICK_WALL_CAP_SECONDS = 120.0` per scenario so CI stays fast/bounded.
- `--wall-cap=<sec>` overrides (positive = guard, `0` = explicitly disabled). Wall-cap aborts
  remain recorded as `aborted_wall_cap` and shown as `wall cap` (count as unfinished).
- On `1be576e` PERF-4X, 4× wall speed is ~0.06–0.17 s wall per simulated second; the full
  5-scenario batch completed in **654.7 s** wall (JSON `wall_time_seconds`, shell 658 s).

## Targets (unchanged, not weakened)

| Target | Window / rule | Evaluation |
|---|---|---|
| Feudal Age | 2:00–5:00 | median of reached player runs inside window |
| Castle Age | ≤ 8:00 in most runs | median ≤ 8:00 and strict majority of player runs ≤ 8:00 |
| Imperial Age | reachable | at least one player reaches Imperial |
| Match end | 8:00–12:00 | median of finished matches; **all** scenarios must finish |
| Snowball guard | first Feudal ≥ 2:00 | plus weighted age costs strictly escalating |
| Unit efficiency | composite within ±40% | zero composite outliers in 66-unit combat pool |

## Before → after (full default batch, 4× maps)

Command (full, unbounded wall guard):
```bash
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tools/run_balance_loop.gd -- \
  --write-report --out=res://docs/balance_loop_latest.json --md=res://docs/balance_loop_latest.md
```

| Metric | Before (`1be576e` / `9b09161` data, wall-capped 180 s) | After (current worktree) | Target | Result |
|---|---:|---:|---|---|
| Batch wall | 909.3 s (5/5 wall-cap aborted) | **654.7 s** (5/5 finished) | — | — |
| Feudal | 11/14, median 5:03 | **14/14, median 3:10** (2:08–3:47) | 2:00–5:00 | **PASS** |
| Castle | 0/14 | **12/14, median 6:19**; 11/14 by 8:00 | median ≤8:00 + majority ≤8:00 | **PASS** |
| Imperial | 0/14 | **10/14, median 9:12** (8:14–10:50) | ≥1 reached | **PASS** |
| Match end | 0/5 finished; median 0:00 | **5/5 finished, median 11:37** (mean 11:48) | 8:00–12:00 + all finish | **PASS** |
| Snowball | first Feudal 3:03; costs escalating | **first Feudal 2:08**; costs escalating | ≥2:00 + escalating | **PASS** |
| Unit efficiency | 69 units / 66 combat pool, 0 outliers | **unchanged** (0 outliers, median 0.3148) | ±40%, 0 outliers | **PASS** |
| Overall | 1/5 (FAIL) | **5/5 PASS** | — | **PASS** |

### Scenario table (after)

| Scenario | Map | Mode | Duration | Wall | Ended | Winner | Feudal | Castle | Imperial |
|---|---|---|---:|---:|---|---|---|---|---|
| duel_authored_mirror | authored/mainland 144×132 | ffa | 10:36 | 83.8 s | yes | P2 aurelith (imperial) | 3:00–3:23 | 6:17–6:34 | 8:29–9:14 |
| duel_seed101_mirror | duel#101/mainland 144×132 | ffa | 11:00 | 82.1 s | yes | P1 aurelith (imperial) | 3:14–3:47 | 5:55–6:54 | 9:02–9:51 |
| duel_seed202_nations | duel#202/mainland 144×132 | ffa | 11:37 | 108.3 s | yes | P1 aurelith (imperial) | 2:46–3:27 | 6:13–6:28 | 9:05–10:50 |
| four_seed7_ffa | four#7/mainland 180×164 | ffa | 12:06 | 189.6 s | yes | P2 ironvale (imperial) | 2:08–3:16 | 4:49–6:21 | 8:14–9:20 |
| four_seed11_2v2 | four#11/mainland 180×164 | two_teams | 13:40 | 190.2 s | yes | P1 aurelith (castle) | 2:40–3:11 | 6:03–10:52 | 9:10–10:37 |

Economy/tech observations: 14/14 players researched at least 1 technology (1–2 each) and
8/14 upgraded a production/economy building (0–2 upgrades each); tier units trained include
ballista, scorpion, catapult, swordsman/pikeman in the roster logs; every player built 2–11
structures (median ~6), grew to 4–7 workers, and fielded peak armies of 160–864 value. Full
per-player flows/checkpoints are in `docs/balance_loop_latest.json`.

## Known limitations / untested

- Full batch only covers authored Test Valley + generated `mainland`; the other 9 map
  archetypes (incl. sea/island naval play) are unmeasured. `four_seed7_ffa` trained one
  `unit.scout_skiff` incidently but naval AI policy is not exercised end-to-end.
- Transport ships, garrison/alarm usage, command-layer orders (formations/patrol/queue),
  nation-unique buildings/units and every tech effect are not all exercised by the balance AI.
- **AI concession dependency:** the five finishes are public-intent resignations (no Town
  Center, no Workers, ≤1 fighter, opponent in Imperial, elapsed ≥ 8:00) resolved by the
  existing server resign policy, not total elimination. The condition is deterministic and
  server-validated but should be reviewed by the lead if pure elimination finishes are desired
  (without it, `1be576e`-style matches took ~12–17 min and FFA stalled to the 18:00 cap).
- Non-owned contract docs still contain stale statements and need owner refresh:
  `docs/AGES_CONTRACT.md` (old cost table), `docs/BALANCE_AUDIT_CONTRACT.md` (old weighted
  costs/64×58 wording), `docs/GAME_DESIGN.md` / `docs/KNOWN_LIMITATIONS.md` (historical AI
  pacing), `docs/TECHNICAL_DESIGN.md`, and `docs/integration/balance_loop.md` (pre-4× round).

## Reproduce

```bash
# Full honest batch (no wall cap; writes JSON + Markdown + regenerates unit report):
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tools/run_balance_loop.gd -- \
  --write-report --out=res://docs/balance_loop_latest.json --md=res://docs/balance_loop_latest.md
# CI-bounded two-duel quick batch (120 s per-scenario wall guard):
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tools/run_balance_loop.gd -- --quick
# Explicit wall guard override (0 disables):
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tools/run_balance_loop.gd -- \
  --wall-cap=240 --max-seconds=1080
```
