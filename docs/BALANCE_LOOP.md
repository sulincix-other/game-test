# Balance Loop — Age Costs, Unit Cost Outliers, AI Pacing & Town Center

Deterministic headless balance loop for Bannerfall skirmish: every round boots the real
`SkirmishWorld` on the 64×58 Test Valley map (authored and seeded layouts) with AI controlling
every slot, ticks `world.advance(0.1)` and records age timings, economy flow, army/building/tech
counts and winners. Unit cost-efficiency comes from `tools/balance_simulator.gd`
(`docs/BALANCE_REPORT.md`).

- Runner: `tools/run_balance_loop.gd` → `tools/balance_match_simulator.gd`
- Latest raw snapshot: `docs/balance_loop_latest.json` / `docs/balance_loop_latest.md`
- Unit report: `docs/BALANCE_REPORT.md` (68 units, regenerated with `--write-report`)
- Targets encoded in `BalanceMatchSimulator.evaluate_targets()`, guarded by
  `tests/unit/test_balance_loop.gd`

## Targets (current)

| Target | Window / rule | Evaluation |
|---|---|---|
| Feudal Age | 2:00–5:00 | median across all player runs (must be reached) |
| Castle Age | ≤ 8:00 in most runs | median ≤ 8:00 and strict majority of player runs ≤ 8:00 |
| Imperial Age | reachable | at least one player reaches Imperial |
| Match end | 8:00–12:00 | median of finished matches; **all** scenarios must finish (no 18:00 stalls) |
| Snowball guard | first Feudal ≥ 2:00 | plus weighted age costs strictly escalating from free Outpost |
| Unit efficiency | composite within ±40% | zero composite outliers in the 66-unit combat pool |

## Ages (`data/ages/*.tres`)

Costs are W/S/G (weighted = wood ×1.0 + stone ×1.25 + gold ×2.0). Every age now has
`host_building_id = building.town_center`; the Campfire is a separate Outpost structure
(prerequisite: completed Town Center) and is no longer an age host.

| Age | Before (W/S/G, time) | Final (W/S/G, time) | Weighted before → final |
|---|---|---|---:|
| Outpost | 0/0/0, 5 s (unused) | 0/0/0, 5 s | 0 → 0 |
| Feudal | 80/40/0, 14 s | **170/30/0, 42 s** | 130 → 207.5 |
| Castle | 120/80/40, 20 s | **110/50/100, 38 s** | 300 → 372.5 |
| Imperial | 150/100/80, 28 s | **180/90/180, 50 s** | 435 → 652.5 |

Required buildings, unlock lists, perks and population bonuses were preserved (Outpost now also
unlocks `building.town_center` first in its building list). Ages were tuned together with AI pacing
so Feudal stays gold-free, Castle's Blacksmith gate arrives before 8:00, and Imperial is reachable
in long matches.

## Unit cost tuning (15 composite outliers → 0)

Only `wood/stone/gold/food` costs in `data/units/*.tres` changed; combat stats and IDs untouched.
Costs are W/S/G/F (before → after):

| Unit | Before | After | Unit | Before | After |
|---|---|---|---|---|---|
| `unit.ram_ship` | 80/0/30/15 | 150/0/55/25 | `unit.longbowman` | 55/0/40/0 | 35/0/25/0 |
| `unit.scout` | 40/0/15/0 | 60/0/20/0 | `unit.battle_mage` | 90/0/80/0 | 45/0/45/0 |
| `unit.berserker` | 55/0/30/0 | 75/0/45/0 | `unit.alchemist` | 70/0/60/0 | 40/0/30/0 |
| `unit.axeman` | 45/0/15/5 | 65/0/20/5 | `unit.healer` | 40/0/40/0 | 20/0/15/0 |
| `unit.skirmisher` | 30/0/15/0 | 45/0/20/0 | `unit.priest` | 80/0/70/0 | 35/0/30/0 |
| `unit.militia` | 40/0/10/0 | 50/0/15/0 | `unit.monk` | 60/0/50/0 | 25/0/20/0 |
| `unit.mercenary` | 45/0/15/10 | 50/0/20/15 | `unit.bombard` | 150/0/115/20 | 100/0/75/15 |
| `unit.war_hound` | 20/0/20/0 | 25/0/25/0 | | | |

`docs/BALANCE_REPORT.md`: 68 units simulated (66-unit combat pool), composite median **0.2187**,
tiers S=3 / A=20 / B=18 / C=22 / D=3, **0 composite outliers** above +40% or below −40%.

## Town Center / Campfire split & AI migration

Data/registry:
- New `data/buildings/town_center.tres`: `building.town_center`, Town Center, 1600 HP, 4.8×4.8
  footprint, 350w/120s, +15 pop, wood/stone/gold/food drop-off, trains Workers, vision 15;
  `SkirmishContentRegistry.ROOT_BUILDING_ID = building.town_center` (36 registry buildings,
  28 directly buildable).
- `data/buildings/campfire.tres` repurposed: Outpost support post (requires completed Town Center),
  260 HP, 50w/12s, no pop/drop-off/train, heal 3.0/s aura, vision 14.
- World start/victory patch landed by lead in `skirmish_world.gd` (spawns Town Center as heart and
  legacy victory building); repairs the `UnitState.apply_damage` sub-epsilon clamp bug that could
  leave 0-HP targets alive (fixed in `scripts/domain/entities/unit_state.gd`).

AI (`scripts/ai/skirmish_ai_controller.gd`) now treats the Town Center as its heart:
- `_get_own_town_center`, `_try_rebuild_town_center`, `_get_own_town_center_position`,
  `_can_assault_town_center`; all heart checks use `building.town_center`; workers train from TC.
- `BUILD_PLAN`: Resource Camp → Barracks → Blacksmith/Workshop early; optional single late Campfire
  after Monastery (healing/vision post) never blocks required buildings.
- Saves for required buildings and next age (holds optional spending/worker-spec fees/drills/ships);
  rebuilds a lost Town Center before any optional spend; campfire/TC rebuild hold.
- Assault gate: `TOWN_CENTER_ASSAULT_SECONDS = 420`, `TOWN_CENTER_ASSAULT_MIN_FIGHTERS = 8`;
  post-gate targets workers → military → buildings; naval ships avoid early TC rush.
- Attack execution: land fighters farther than 8 m from a building target receive a routed
  `request_move` first; a stalled target (no movement and no damage between attack steps) is
  re-routed with the land-route planner (fixes lake/river stalemates); a single surviving fighter
  still commits when the AI has no Town Center or no workers (endgame cleanup).
- One Castle-or-later research is allowed while saving for the next age (avoids tech starvation).

## Final measured round (64×58 Test Valley, 5 scenarios)

Command: `tools/run_balance_loop.gd --write-report --out=res://docs/balance_loop_latest.json --md=res://docs/balance_loop_latest.md`.
Wall time 86.5 s; **5/5 scenarios finished**.

| Scenario | Duration | Winner | Feudal | Castle | Imperial |
|---|---|---:|---|---|---|
| duel_authored_mirror | 11:01 | P2 Aurelith (T2, castle) | 2:45–3:19 | 6:50 | — |
| duel_seed101_mirror | 10:17 | P1 Aurelith (T1, imperial) | 2:45–3:22 | 5:25 | 7:51 |
| duel_seed202_nations | 12:24 | P2 Ironvale (T2, feudal) | 2:46–3:07 | 6:01 | — |
| four_seed7_ffa | 14:27 | P2 Ironvale (T2, castle) | 2:00–3:04 | 5:01–6:50 | 7:42 |
| four_seed11_2v2 | 11:46 | P2 Ironvale (T2, feudal) | 2:40–3:17 | 5:35–7:47 | — |

Aggregate: Feudal 14/14, median **2:48** (167.8 s), range 2:00–3:22; Castle 9/14 (median **6:04**,
range 5:01–7:47, all 9 reached within 8:00); Imperial 2/14 (median **7:46**); match duration median
**11:46** (706 s), mean 11:59; first Feudal **2:00**; overall target check **PASS (5/5)**.

Determinism: a separate full-batch run (`/tmp/opencode/r13.json`) produced identical scenario and
aggregate metrics to `docs/balance_loop_latest.json` (only wall time differs); fixed seeds, roster,
tick delta and data yield identical results across fresh processes.

## Known limitations / not measured

- Sea-map naval AI is not covered by this Test Valley loop; `tests/integration/test_skirmish_naval.gd`
  exercises dock building, ship training and naval movement/combat, but full sea-map AI balance is
  not re-baselined here.
- Unit cost changes left stale pinned HUD/cost strings in **non-owned** `tests/integration/test_skirmish_match.gd`
  (militia 40w/10g → 50w/15g, axeman 45w/15g/5f → 65w/20g/5f, berserker 55w/30g → 75w/45g,
  mercenary 45w/15g/10f → 50w/20g/15f, militia drill 24w/6g → 30w/9g; e.g. lines ~569, 1177,
  1206–1213, 1588–1592, 2799). Owned cost assertions were updated; that test file was not re-run
  or edited here. Building-role contract docs (`BUILDING_ROLES_AND_PREREQUISITES*.md`) also still
  describe Campfire as the starter root and need an owner update.
- Hero max-health changes (`data/heroes/*.tres`, lead) are outside skirmish balance (heroes are not
  spawned in skirmish) and are not part of this loop's metrics.
- Four-player matches run longer than duels (14:27 FFA, 11:46 2v2); all finish inside the 18:00 cap
  and the median stays in the 8–12 min window.
- `docs/GAME_DESIGN.md` building/age rows and the contract docs were updated only for the owned
  age/unit-cost/building-split facts; unrelated sections may still be owned by other passes.

## Reproduce

```bash
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tools/run_balance_loop.gd -- \
  --write-report --out=res://docs/balance_loop_latest.json --md=res://docs/balance_loop_latest.md
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tools/run_balance_loop.gd -- --quick
```
