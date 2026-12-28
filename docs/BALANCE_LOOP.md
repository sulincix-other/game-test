# Balance Loop — 4× Maps, 69-Unit Roster & AI Pacing (baseline `9b09161`)

Deterministic headless balance loop for Bannerfall skirmish. Every round boots the real
`SkirmishWorld` on the expanded 4× battlefield presets with AI controlling every slot, ticks
`world.advance(0.1)` and records age timings, economy flow, army/building/tech counts and
winners. Unit cost-efficiency comes from `tools/balance_simulator.gd`
(`docs/BALANCE_REPORT.md`).

- Baseline commit: **`9b09161`** (includes COMMAND-LAYER, LOBBY/RELEASE/SECURITY,
  VISUAL-FIX-UI/WORLD/HUD, AI-RECOVERY, ECONOMY-TIERS-GARRISON and the 4×/10-map expansion).
- Runner: `tools/run_balance_loop.gd` → `tools/balance_match_simulator.gd`
- Latest raw snapshot: `docs/balance_loop_latest.json` / `docs/balance_loop_latest.md`
- Unit report: `docs/BALANCE_REPORT.md` (69 units, 66-unit combat pool, regenerated with
  `--write-report` on `9b09161`)
- Targets encoded in `BalanceMatchSimulator.evaluate_targets()`, guarded by
  `tests/unit/test_balance_loop.gd`

## Current content / map facts (replaces stale pre-4× numbers)

- **Maps:** expanded presets are `duel` 144×132 m, `four` 180×164 m, `six` 220×200 m,
  `eight` 272×248 m, `huge` 352×324 m (ground = playable; ~4× area over the legacy 64×58
  Test Valley). **10 map archetypes** exist (`mainland`, `ponds`, `island`, `sea`, `oasis`,
  `highlands`, `riverlands`, `twin_lakes`, `badlands`, `marshlands`). The default batch uses
  the authored 144×132 Test Valley and generated `mainland` duel/four layouts only; the
  other 9 archetypes are not covered by this batch yet.
- **Roster:** **69 units** (13 cavalry, 19 infantry, 10 naval, 13 ranged, 7 siege,
  5 support, 2 worker), **46 building definitions** (30 flagged buildable; 16 upgrade-only /
  tier / gate variants), **22 technologies**, 4 ages.
- **Non-combat entries:** `unit.worker` + `unit.fishing_boat` (role `worker`) and the new
  unarmed `unit.transport_ship` (role `naval`, tag `transport`, 0 attack) are listed in
  `BALANCE_REPORT.md` for reference but excluded from the combat median pool → **66-unit
  combat pool** (was 66 of 68 before the transport; the pool size is unchanged).
- **AI constants (current `scripts/ai/skirmish_ai_controller.gd`):** `MAX_WORKERS = 6`,
  `TARGET_WORKERS = 4`, `MIN_ATTACK_ARMY = 5`, `ARMY_GOAL_DURING_SAVE = 6`,
  `ATTACK_INTERVAL_SECONDS = 4.0`, `TOWN_CENTER_ASSAULT_SECONDS = 360`,
  `TOWN_CENTER_ASSAULT_MIN_FIGHTERS = 8`, `DRILL_OPENING_DELAY_SECONDS = 140`,
  hero release at 180 s / Feudal / 3 escorts. Build plan starts Resource Camp → Barracks →
  Blacksmith → Farm → Field → Market → Archery Range → Stable → Workshop → Dock → late tier-2
  structures; production tier upgrades and garrison/command-layer actions exist in world/AI
  hooks.
- **AI roster/tech parity:** `RESEARCH_PRIORITY` covers **15/22 technologies**; 7 are not
  researched by the AI (`tech.armored_transports`, `tech.arms_mastery`, `tech.chain_mail`,
  `tech.engineering_corps`, `tech.hunting_tactics`, `tech.imperial_administration`,
  `tech.reinforced_transports`). `_should_take_saving_research()` is defined but currently
  unused. `unit.transport_ship` is not in `WARSHIP_IDS`/AI embark logic; garrison-alarm and
  command-layer orders (formation/patrol/queued orders) are not exercised by the balance AI.
- **Age costs (current `data/ages/*.tres`, food-priced):**
  weighted = wood ×1.0 + stone ×1.25 + food ×1.25 + gold ×2.0.

| Age | W/S/G/F cost | Research | Weighted |
|---|---|---:|---:|
| Outpost | 0/0/0/0 | 5 s | 0 |
| Feudal | 0/0/0/250 | 45 s | 312.5 |
| Castle | 0/0/70/180 | 48 s | 365.0 |
| Imperial | 0/0/180/240 | 65 s | 660.0 |

  All ages are hosted at a completed `building.town_center`; Castle requires
  `building.barracks` + `building.blacksmith`, Imperial adds `building.workshop`. The old
  wood-priced table (170w/30s, 110w/50g, 180w/90g; weighted 207.5 → 372.5 → 652.5) in the
  previous revision of this document was stale; `tests/unit/test_balance_loop.gd` now
  asserts the current food-priced costs.

## Targets (unchanged, not weakened)

| Target | Window / rule | Evaluation |
|---|---|---|
| Feudal Age | 2:00–5:00 | median of reached player runs must be inside the window (reached count reported; contract asks every player) |
| Castle Age | ≤ 8:00 in most runs | median ≤ 8:00 and strict majority of player runs ≤ 8:00 |
| Imperial Age | reachable | at least one player reaches Imperial |
| Match end | 8:00–12:00 | median of finished matches; **all** scenarios must finish (no 18:00 stalls / wall cap) |
| Snowball guard | first Feudal ≥ 2:00 | plus weighted age costs strictly escalating from free Outpost |
| Unit efficiency | composite within ±40% | zero composite outliers in the 66-unit combat pool |

## Latest measured round (baseline `9b09161`, 4× maps, 69 units)

Command (default per-scenario wall cap 180 s):

```bash
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tools/run_balance_loop.gd -- \
  --write-report --out=res://docs/balance_loop_latest.json --md=res://docs/balance_loop_latest.md
```

Result: **909.3 s batch wall time (912 s shell elapsed)**, 5 scenarios, **0/5 finished** —
every scenario hit the 180 s wall-clock guard (`aborted_wall_cap: true`), so no winner or
match-end duration exists for this round. No script/parse errors or warnings in the log.

| Scenario | Map | Mode | Sim duration | Wall | Ended | Winner | Feudal | Castle | Imperial |
|---|---|---|---:|---:|:--:|---|---|---|---|
| duel_authored_mirror | authored/mainland 144×132 | ffa | 7:05 | 186.6 s | wall cap | — | 4:53–6:20 | — | — |
| duel_seed101_mirror | duel#101/mainland 144×132 | ffa | 8:50 | 180.5 s | wall cap | — | 5:18–6:32 | — | — |
| duel_seed202_nations | duel#202/mainland 144×132 | ffa | 9:10 | 180.6 s | wall cap | — | 5:02–7:10 | — | — |
| four_seed7_ffa | four#7/mainland 180×164 | ffa | 5:45 | 180.4 s | wall cap | — | 3:03–4:03 | — | — |
| four_seed11_2v2 | four#11/mainland 180×164 | two_teams | 10:10 | 180.6 s | wall cap | — | 4:52–5:28 | — | — |

Aggregate (14 player runs): **Feudal 11/14 reached**, median **5:03** (303 s), mean 315 s,
range 3:03–7:10; **Castle 0/14**, **Imperial 0/14**; match duration median 0:00 (0/5
finished); first Feudal **3:03**; age costs escalating; **target check FAIL (1/5)** —
only the Snowball guard passes.

Player/economy observations:

- All 14 player runs completed **0 technologies** and **0 building upgrades**, and only
  3–5 buildings (TC + early core + Farm/Field), with 2–16 units trained and 1–13 lost.
  Peak pop 3–12 / cap 17–39; peak army value 80–480.
- Food is the binding resource: gained wood/stone/gold/food per run up to 480/384/290/610,
  while spent food reached 94–679 (Aurelith Workers cost 15 wood + 35 food; Feudal 250 food;
  Castle 180 food; many army units also cost food). This is consistent with the measured
  Feudal delay and zero Castle progression, not a logging anomaly (starting stock 100
  explains small spent>gained deltas on stone/food).
- A pre-run `--quick` harness check (2 duels, 240 s cap) took 496 s wall and reached 9:00 /
  11:05 simulated with Feudal 4:53–6:32 and 0 Castle, matching the full-run behaviour.

### Timing / timeout note for 4× maps

On clean `9b09161`, the headless balance loop runs at roughly **0.3–0.5 s wall per
simulated second** on the 4× presets (the legacy 64×58 batch took 86.5 s for all 5
scenarios; this batch caps each scenario at 180 s wall and still takes ~15 min). A full
18:00 (1080 s) simulation would need roughly 5–8 minutes wall per scenario at this rate.
`DEFAULT_WALL_CAP_SECONDS = 180.0` and `--wall-cap=<sec>` keep the batch bounded; wall-cap
aborts are recorded as `aborted_wall_cap` and shown as `wall cap` in the report, and count
as unfinished for the match-end target. No gameplay 18:00 stall was observed — the loop
simply cannot reach 18:00 within the bounded wall time on this pre-PERF-4X commit.

## Diagnosis and minimal proposed fixes (not applied)

No data/stat/AI files were changed in this pass (only balance tooling/tests/report/docs).

1. **Feudal too slow (FAIL).** Duels finish Feudal at 4:53–7:10 and the median is 5:03
   (> 5:00); 3 four-player slots never reached Feudal before their truncated run ended.
   Root cause is food stacking in the opening: 250 food Feudal + 45 s research, a 6-worker
   goal with nation food-priced Workers (Aurelith 35 food each), and `AGE_START_SECONDS = 14`
   allowing early Worker/army food spend before age saving starts. Minimal options to test:
   reduce `data/ages/feudal.tres` food cost (e.g. 250 → ~170–180) or research time (45 → ~30 s),
   **or** make the AI start preserving the Feudal food reserve from t=0 and delay the 5th/6th
   food-priced Worker until Feudal is started. Re-run the loop after choosing one.
2. **Castle never reached (FAIL).** 0/14 runs reached Castle even when simulated to
   9:10–11:05 (quick check). Evidence in `skirmish_ai_controller.gd`:
   `_try_train_units()` lets `army_under_goal` (fighters < `ARMY_GOAL_DURING_SAVE = 6`,
   permanently true once `_is_post_outpost()`) bypass `_can_spend_preserving_age()`; every
   combat loss/replacement can therefore drain the 180 food + 70 gold Castle bank. Extra
   Workers (35 food each) and wood-cost units also compete before Barracks+Blacksmith/Workshop
   are secured (`CORE_ECONOMY_GATE_IDS` only gates Workshop/Farm/Field). Minimal proposed AI
   patch: once the next age has required buildings pending/saving, require `reserve_ok` for
   food/gold-cost units (remove the `army_under_goal` bypass beyond Outpost/early Feudal),
   skip extra Workers while saving for the next age, and add Barracks/Blacksmith to the
   wood-gated core set. Verify with a quick duel before a full loop.
3. **Zero techs / tier upgrades / Castle-tier army (parity).** `RESEARCH_PRIORITY` has
   15/22 techs (7 missing listed above) and `_should_take_saving_research()` is dead code;
   the AI also never reached Castle/Feudal tech window in these runs. After fixing (1)/(2),
   wire `_should_take_saving_research()` into `_try_research()` and add the missing 7 techs
   to the priority list; verify at least 1–4 researches and a Veteran tier upgrade in a
   future loop.
4. **Match-end/winners not measurable at bounded wall time.** The pre-PERF-4X world tick is
   too slow on 4× maps to reach 18:00 within 180 s/scenario. Keep 180 s default as a guard;
   rerun after PERF-4X lands (or raise `--wall-cap` for a dedicated long run) to obtain real
   winners and match-end medians. Do not treat the 0/5 finishes as a balance pass.

## Tooling refresh in this pass

- `tools/balance_simulator.gd`: excludes non-combat entries from the combat pool by role
  (`worker`), excluded tags (`transport`) or zero attack damage; report method/summary text
  states 3 excluded entries (69 simulated / 66 combat pool); `BALANCE_REPORT.md` regenerated.
- `tools/balance_match_simulator.gd`: docstring updated to 4× presets/mainland; scenarios
  carry explicit `map_type_id`; map metadata records `map_type_id`, `ground_size`,
  `playable_size`, `spawn_count`; `DEFAULT_WALL_CAP_SECONDS = 180`; per-scenario progress
  line; Markdown overview gains `Wall`, `wall cap` ended state and `map/archetype/size`
  labels. Targets and 18:00 simulation cap unchanged.
- `tools/run_balance_loop.gd`: `--wall-cap=<sec>` option (and usage doc).
- `tests/unit/test_balance_loop.gd`: age-cost fixtures updated to current food-priced
  costs (312.5 / 365 / 660), scenario map-size/archetype checks, map/size/wall-cap
  Markdown metadata test; targets unchanged.
- `tests/unit/test_balance_simulator.gd`: non-combat transport/zero-damage exclusion test
  and real-data pins (69 units / 66 combat pool).
- `docs/BALANCE_REPORT.md` regenerated: 69 units simulated (66 combat pool, 3 non-combat
  excluded), composite median **0.3148**, tiers **S=0 / A=16 / B=23 / C=24 / D=3**, **0
  composite outliers** above +40% or below −40% (secondary DPS/EHP flags remain in the
  report as a review queue).

## Known limitations / docs still owned elsewhere

- Full batch only covers authored Test Valley + generated `mainland`; the other 9 map
  archetypes (including sea/island naval play) are unmeasured by this loop.
- Wall-capped round: no match winner/end timestamp; Castle/Imperial/match-end targets fail
  partly because runs were truncated before completion, though quick duels to 9:00–11:05
  simulated still had 0 Castle.
- Transport, garrison/command-layer actions, nation uniques and tier upgrades are not
  exercised by the balance AI.
- Non-owned contract docs still contain stale 64×58 / old wood-priced-age statements and
  need their owners' refresh: `docs/AGES_CONTRACT.md` (old cost table),
  `docs/BALANCE_AUDIT_CONTRACT.md` (64×58 map / legacy weights), `docs/GAME_DESIGN.md` /
  `docs/KNOWN_LIMITATIONS.md` (historical balance wording), `docs/TECHNICAL_DESIGN.md`.

## Reproduce

```bash
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tools/run_balance_loop.gd -- \
  --write-report --out=res://docs/balance_loop_latest.json --md=res://docs/balance_loop_latest.md
# harness-only two-duel quick batch:
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tools/run_balance_loop.gd -- --quick
# bounded full run with a different wall guard / simulation cap:
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tools/run_balance_loop.gd -- \
  --wall-cap=240 --max-seconds=1080
```
