# Balance Loop — Age Costs & Cyclical AI Match Tuning

Deterministic headless balance loop for Bannerfall skirmish: every round boots the real
`SkirmishWorld` on Test Valley (authored and seeded maps) with AI controlling every slot, ticks
`world.advance(dt)` at a fixed 0.1 s step and records age timings, economy flow, army/building/tech
counts and winners. Unit cost-efficiency comes from `tools/balance_simulator.gd`
(`docs/BALANCE_REPORT.md`).

- Runner: `tools/run_balance_loop.gd` → `tools/balance_match_simulator.gd` (`BalanceMatchSimulator`)
- Unit report: `docs/BALANCE_REPORT.md` (68 units; regenerated in the final round)
- Latest raw snapshot: `docs/balance_loop_latest.json` / `docs/balance_loop_latest.md`
- Targets encoded in `BalanceMatchSimulator.evaluate_targets()` and guarded by
  `tests/unit/test_balance_loop.gd`

## Targets

| Target | Window | Evaluation |
|---|---|---|
| Feudal Age | 3:00–4:00 | median across player runs (must be reached) |
| Castle Age | 7:00–8:00 | median across player runs |
| Imperial Age | 11:00–13:00 | median across player runs |
| Match end | 10:00–15:00 | median of finished matches; at least half of scenarios must finish |
| Snowball guard | first Feudal ≥ 2:00 | plus authored age weighted costs strictly escalating from a free first age |
| Unit efficiency | composite within ±40% of combat median | `docs/BALANCE_REPORT.md` outlier sections (±40% threshold, 66-unit combat pool) |

## Age cost rework (`data/ages/*.tres`)

Costs are W/S/G (weighted = wood 1.0 + stone 1.25 + gold 2.0). Required buildings, unlock lists,
perks and population bonuses are unchanged; `outpost` stays free (5 s, unused). Descriptions were
rewritten to match the new resource outlay.

| Age | Before | Round 2 | Round 3 | Final (Round 4) | Weighted before → final |
|---|---|---|---|---|---|
| Outpost | 0/0/0, 5 s | unchanged | unchanged | 0/0/0, 5 s | 0 → 0 |
| Feudal | 80/40/0, 14 s | 180/40/0, 45 s | 190/40/0, 48 s | **190/40/0, 48 s** | 130 → 240 |
| Castle | 120/80/40, 20 s | 180/90/150, 55 s | 150/90/200, 55 s | **130/70/140, 45 s** | 300 → 497.5 |
| Imperial | 150/100/80, 28 s | 240/130/300, 70 s | 240/130/300, 70 s | **240/130/300, 70 s** | 435 → 1002.5 |

Why these shapes:

- **Escalation:** weighted cost 0 → 240 → 498 → 1002 (each step ~2×); gold is introduced at Castle
  (Feudal stays payable without gold so the early game is wood/stone only).
- **Feudal stone ≤ 70:** the AI starts with 100 stone and can spend up to ~30 stone on early worker
  specializations before saving for an age (current fees: miner 5w/15s/10g, builder 10w/10s/10g,
  farmer 5w/5s/15g, fisherman 5w/10s/20g, lumberjack 10w/5s/20g, scholar 5w/15s/15g, trader
  5w/0s/25g). Higher Feudal stone deadlocked the AI forever in calibration. Feudal wood (190) is
  the pacing lever against pre-Feudal wood income (~1.05/s with 3–4 workers).
- **Castle gold-heavy:** post-Feudal wood is the scarce bottleneck (~1.8–2.2/s vs gold ~1.5/s
  piling up), so Castle takes 140 gold and only 130 wood; Round 4 trimmed the outlay from
  150/90/200 and time from 55 s to 45 s so a completed Blacksmith can pay it immediately.
- **Imperial costliest:** 240/130/300 and 70 s is the largest single outlay and is meant to be a
  late-game commitment.

## Round history

All rounds use the same 5-scenario batch: `duel_authored_mirror`, `duel_seed101_mirror`,
`duel_seed202_nations` (Aurelith vs Ironvale), `four_seed7_ffa` (all four nations),
`four_seed11_2v2` (4 players); 18:00 simulation cap; identical seeds/nations across rounds.

| Round (local time) | Age data | External worker-spec baseline | Wall | Feudal median | Castle | Imperial | Match end | Finished | Targets |
|---|---|---|---:|---|---|---|---|---:|---:|
| R1 baseline (~20:43) | original 80/40/0 14 s; 120/80/40 20 s; 150/100/80 28 s | pre-change | 72.1 s | 14/14, 1:26 (1:12–1:33) | 0/14 | 0/14 | 6:03 (median of 2) | 2/5 | 0/5 |
| R2 (~20:51) | 180/40/0 45 s; 180/90/150 55 s; 240/130/300 70 s | pre-change | 99.0 s | 14/14, 3:11 (2:49–4:10) | 1/14, 13:44 | 1/14, 17:15 | 7:24 | 2/5 | 2/5 |
| R3 (~20:54) | 190/40/0 48 s; 150/90/200 55 s; 240/130/300 70 s | **changed mid-run at 20:53:44** | 85.1 s | 14/14, 3:21 (3:01–4:34) | 0/14 | 0/14 | 7:24 | 2/5 | — (contaminated) |
| R3b/R3c clean (~20:59–21:01) | same as R3 | post-change | 55.4 / 56.2 s | 13/14, 3:15 (2:30–3:28) | 1/14, 9:26 | 0/14 | 7:15 | 4/5 | 2/5 |
| R4 final (~21:05) | 190/40/0 48 s; **130/70/140 45 s**; 240/130/300 70 s | post-change | 66.2 s | 13/14, 3:15 (2:30–3:28) | 1/14, 8:48 | 0/14 | 6:03 | 3/5 | 2/5 |
| R4 confirm (~21:10) | same as R4 | post-change | 66.3 s | identical to R4 | identical | identical | identical | 3/5 | 2/5 |

### Round 1 — baseline (original age costs)

- Feudal: 14/14, median **1:26**, mean 86 s, range 1:12–1:33. Matches were decided before any
  meaningful age investment; Feudal arrived about 2× faster than the 3:00 lower bound of the target.
- Castle 0/14, Imperial 0/14. Finished 2/5 (5:43, 6:24; median 6:03); three scenarios stalled to
  the 18:00 cap. 101 units trained (worker 50, militia 30, spearman 7, axeman 5, swordsman 4,
  hunter 3, pikeman 2); average per player gained 601w/240s/429g/48f, spent 780w/131s/143g/1f.
- Diagnosis: raise age outlays substantially, especially wood, and push Feudal into the 3–4 min
  band while preserving a zero-gold Feudal path.

### Round 2 — first escalation (old worker-spec baseline)

- Feudal 14/14, median **3:11**, mean 195 s, range 2:49–4:10 → target band reached.
- Castle 1/14 at **13:44** and Imperial 1/14 at **17:15** (both `four_seed7_ffa` P4 Thornwood,
  the only run whose Campfire survived long enough). Finished 2/5 (7:13, 7:34; median 7:24);
  three scenarios stalled. 106 units trained (worker 61, militia 19, spearman 11, axeman 5,
  pikeman 3, skirmisher 3).
- Diagnosis: Feudal good, but Castle/Imperial way too slow and unreachable for 13/14 players;
  Castle cost/time was reduced next round. Investigation found the Campfire-rush blocker
  (below) and that the AI builds a Blacksmith late in its build order.

### Round 3 — Castle cheaper, Feudal 190 wood, and the mid-run data change

- The R3 batch started ~20:53:15 and another agent saved new `data/worker_specializations/*.tres`
  at 20:53:44 while the batch was running (e.g., builder 20/20/5 → 10/10/10, farmer 30/0/10 →
  5/5/15, miner 10/10/15 → 5/15/10). Scenarios already running used the old fees and later ones
  the new fees, producing the mixed R3 numbers (wall 85.1 s; Feudal median 3:21, 2/5 finished).
  R3 is kept only as evidence and is not used for tuning decisions.
- Clean repeats under fixed files (`r3b`, `r3c`, and a run under 4 busy-loop CPU hogs) produced
  **byte-identical scenario metrics** (wall 55.4 / 56.2 / 55.6 s), confirming the simulator is
  deterministic and order-independent once data files stop changing. See "Determinism" below.
- Clean R3 (post-change baseline): Feudal 13/14, median **3:15**, mean 192 s, range 2:30–3:28
  (one duel player killed before Feudal). Castle 1/14 at **9:26** (`duel_seed202_nations` P1
  Aurelith; that match ended 11:11). Imperial 0/14. Finished 4/5: 5:26, 6:03, 11:11, 8:26; median
  7:15; `four_seed7_ffa` stalled at 18:00. 91 units trained.
- Diagnosis: new worker fees sped up the economy and moved the surviving Castle run from 13:44
  to 9:26; still above the 7–8 min window, no Imperial, and median match end still short of
  10 min. Round 4 trims Castle to 130/70/140 and 45 s.

### Round 4 — final data (Castle 130/70/140, 45 s)

- Feudal 13/14, median **3:15**, mean 192 s, range 2:30–3:28 → **PASS** (one duel player died
  before Feudal; fastest run is Thornwood +60 wood / ×1.2 wood gather at 2:30).
- Castle 1/14 at **8:48** (`duel_seed202_nations` P1 Aurelith) → **FAIL** (window ends 8:00, only
  one player reached). Imperial 0/14 → **FAIL**.
- Match end: 3/5 finished (5:26, 6:03, 8:26; median **6:03**, mean 6:38); `duel_seed202_nations`
  and `four_seed7_ffa` hit the 18:00 cap → **FAIL** (10:00–15:00; 3/5 finished).
- Snowball guard: PASS (first Feudal 2:30 ≥ 2:00; weighted costs 240 → 498 → 1002 strictly
  escalating, first age free).
- Volume: 97 units trained (worker 54, militia 17, axeman 7, spearman 5, merchant_cog 4,
  scout_skiff 3, halberdier 2, fishing_boat 2, hunter 2, archer 1); average per player gained
  779w/164s/508g/86f, spent 856w/130s/183g/9f.
- Confirm run with the updated tooling (`evaluate_targets` / target-check Markdown / regenerated
  `BALANCE_REPORT.md`) reproduced every metric at wall 66.3 s.

## Diagnosis & open blockers (Castle, Imperial, match end)

These targets cannot be reached by age cost/time tuning alone with the current read-only AI/world:

1. **Campfire rush + no Campfire rebuild (structural).** `SkirmishAiController._pick_attack_target`
   sends fighters at the enemy Campfire first; the Campfire has 600 HP and 0 attack damage. The
   first attack wave (~5–6 min) razes Campfires: losers are stuck in Feudal/Outpost with 1 building
   and 60 army value (deadlock), or the match ends at 5–6 min before anyone can reach Castle.
   `_try_start_construction` returns immediately when the AI has no Campfire and the Campfire is
   not in `BUILD_PLAN`, so it cannot rebuild; age advances require a completed Campfire. In-memory
   experiments with Campfire HP 2400 / 6000 / 9000 (`--campfire-hp=` in a throwaway harness, not
   committed) still ended with razed Campfires by ~8–10 min or deadlocks, so moving HP alone is not
   a fix. `data/buildings/campfire.tres` remains 600.0.
2. **Castle requires a completed Blacksmith, and the AI builds it late.** `BUILD_PLAN` order is
   resource_camp → barracks → market → dock → archery_range → blacksmith; when the Blacksmith is
   unaffordable the required-building fallthrough can spend on Market / Hunting Lodge instead.
   In the R4 seed202 trace the Blacksmith completed by ~480 s (P1 stock 129w/74s/386g); Castle was
   affordable moments later and finished at 528 s (8:48). In the pre-change economy the Blacksmith
   finished ~700 s → Castle 13:44. Even at zero cost/instant time Castle could not precede the
   Blacksmith (~8 min), so the 7–8 min target is blocked by the building gate and AI order, not by
   the 130/70/140 price. Dropping Blacksmith from Castle `required_buildings` was considered
   (predicted Castle ~6:10–7:30, Imperial ~11:00) but rejected this cycle because
   `docs/AGES_CONTRACT.md` and AI comments assume Barracks + Blacksmith; it needs a lead/design
   decision.
3. **Imperial needs Castle + Workshop + 70 s.** No R4 run reached Imperial: only seed202 P1 reached
   Castle, and the match stalled to the 18:00 cap while fights consumed resources; Workshop comes
   after Castle and then 240w/130s/300g must be banked. The 11–13 min target is unreachable until
   Castle arrives near 7 min and the AI survives long enough to tech.
4. **Match length is bimodal.** Aggressive duels end at 5:26–6:03 (Feudal-era all-ins that raze a
   Campfire), while 4-player games stall to 18:00, so the median finished match is 6:03 instead of
   10–15 min. This is AI attack/rebuild pacing, not an age-cost problem.

## Unit cost-efficiency (current data, `docs/BALANCE_REPORT.md`)

68 units (66-unit combat pool; workers excluded), composite median **0.2187**, tiers S=11 A=12
B=18 C=15 D=10. Composite outliers beyond ±40%:

- Above (+40%): `unit.ram_ship` (+97.7%), `unit.scout` (+59.4%), `unit.berserker` (+58.8%),
  `unit.axeman` (+54.2%), `unit.skirmisher` (+53.1%), `unit.militia` (+51.7%),
  `unit.mercenary` (+42.6%), `unit.war_hound` (+40.5%).
- Below (−40%): `unit.bombard` (−41.3%), `unit.longbowman` (−44.4%), `unit.battle_mage` (−50.2%),
  `unit.alchemist` (−50.6%), `unit.healer` (−57.5%), `unit.priest` (−58.2%), `unit.monk` (−61.3%).

No unit/building/tech `.tres` was changed this cycle: unit stats are pinned by exact-stat tables
in `test_roster_expansion.gd`, `test_ship_expansion.gd` and others, so a unit pass is a separate
large change. Flagged as the next balance task (tune the 15 outliers and update those tables).
Only age data was edited by this agent; worker specialization files were edited by another agent
at 20:53:44 (not touched here).

## Determinism & reproducibility

- Fixed map seed + roster + tick delta + data files gives identical scenario metrics across fresh
  processes, batch order and CPU load (`r3b`/`r3c`/load run identical; R4/R4-confirm identical).
- The earlier apparent order dependence was traced to the concurrent `data/worker_specializations`
  save mid-R3 (20:53:44), not state leakage between scenarios.
- Batch wall time is 55–66 s for the 5 scenarios (under the 90 s target); single duels ~4 s,
  4-player scenarios ~12–27 s.
- `docs/BALANCE_LOOP.md` is the human log; `docs/balance_loop_latest.*` is the latest raw round
  snapshot; `docs/BALANCE_REPORT.md` is the unit report.

```bash
# Full batch + target check + regenerate docs/BALANCE_REPORT.md and latest snapshot (~66 s):
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tools/run_balance_loop.gd -- \
  --write-report --out=res://docs/balance_loop_latest.json --md=res://docs/balance_loop_latest.md
# Fast two-duel iteration (~10 s):
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tools/run_balance_loop.gd -- --quick
# One scenario, e.g. the only Castle-reaching setup:
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tools/run_balance_loop.gd -- --scenario=duel_seed202_nations
```

## Next cycle (smallest logical steps)

1. Lead/design decision on the Campfire/AI blockers: allow AI Campfire rebuilding or change
   `_pick_attack_target` priority, and decide whether Castle should drop the Blacksmith requirement
   (or move Blacksmith earlier in `BUILD_PLAN`). Re-measure with the same seeds and rounds.
2. Once matches reliably reach 10+ min, re-check Imperial 240/130/300 + 70 s and Castle 45 s.
3. Unit-efficiency pass for the 15 flagged outliers (±40%) with test-table updates.
4. Re-baseline after the worker-specialization agent finishes (its 20:53:44 change shifted the
   economy; every round after it was measured on the new fees).
