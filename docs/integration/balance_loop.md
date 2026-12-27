# Integration — Balance Loop, Age/Unit Costs & Town Center Split

Status: landed and measured (2026-12-27). Deterministic headless balance loop with tuned age/unit
costs, AI Town Center migration, and all targets passing on the 64×58 Test Valley loop.
Full round log, evidence and limitations: `docs/BALANCE_LOOP.md`. Latest raw output:
`docs/balance_loop_latest.json` / `docs/balance_loop_latest.md`. Unit report: `docs/BALANCE_REPORT.md`.

## What changed

- `data/ages/feudal.tres`: **170 wood / 30 stone / 0 gold, 42 s** advance (was 190/40/0, 48 s;
  originally 80/40/0, 14 s). Host `building.town_center`.
- `data/ages/castle.tres`: **110 wood / 50 stone / 100 gold, 38 s** (was 130/70/140, 45 s;
  originally 120/80/40, 20 s). Host `building.town_center`.
- `data/ages/imperial.tres`: **180 wood / 90 stone / 180 gold, 50 s** (was 240/130/300, 70 s;
  originally 150/100/80, 28 s). Host `building.town_center`.
- `data/ages/outpost.tres`: free 0/0/0, 5 s (unused); unlock list starts with Town Center + Campfire.
  Weighted age costs (wood×1.0 + stone×1.25 + gold×2.0): 207.5 → 372.5 → 652.5.
- Age unlocks/perks stay data-driven (current lists in `docs/AGES_CONTRACT.md`).
- `data/buildings/town_center.tres` (new): `building.town_center`, 1600 HP, 4.8×4.8 footprint,
  350 wood / 120 stone / 60 s build, +15 pop, wood/stone/gold/food drop-off, trains Workers,
  vision 15; `SkirmishContentRegistry.ROOT_BUILDING_ID = building.town_center`.
- `data/buildings/campfire.tres` (repurposed): Outpost support post (requires completed Town Center),
  260 HP, 50 wood / 12 s, no pop/drop-off/train, heal 3.0/s aura, vision 14.
- World start/victory migration landed by lead in `scripts/application/services/skirmish_world.gd`
  (spawns Town Center as settlement heart; legacy victory checks the Town Center). Also fixed the
  sub-epsilon lethal-damage clamp in `scripts/domain/entities/unit_state.gd` (0-HP targets could
  survive otherwise).
- AI (`scripts/ai/skirmish_ai_controller.gd`): Town Center is the heart for workers, age advances,
  rebuild, assault target and trainer; optional late Campfire post; saves for required buildings and
  next age; one Castle+ research allowed while saving; `TOWN_CENTER_ASSAULT_SECONDS = 420`,
  `MIN_FIGHTERS = 8`; routed land approach/re-route for stalled building attacks; lone-survivor
  endgame commit when the AI has no Town Center or workers.
- Unit costs in `data/units/*.tres` (cost fields only; 15 composite outliers → 0): ram_ship
  150/0/55/25, scout 60/0/20/0, berserker 75/0/45/0, axeman 65/0/20/5, skirmisher 45/0/20/0,
  militia 50/0/15/0, mercenary 50/0/20/15, war_hound 25/0/25/0, bombard 100/0/75/15, longbowman
  35/0/25/0, battle_mage 45/0/45/0, alchemist 40/0/30/0, healer 20/0/15/0, priest 35/0/30/0,
  monk 25/0/20/0 (W/S/G/F; full before → after table in `docs/BALANCE_LOOP.md`).
- Tools/tests: `tools/balance_match_simulator.gd` (targets: Feudal 2:00–5:00, Castle median ≤ 8:00
  and majority ≤ 8:00, Imperial reachable, match median 8:00–12:00 with **all** scenarios finished,
  snowball first Feudal ≥ 2:00), `tools/run_balance_loop.gd`, `tools/balance_simulator.gd`, and
  `tests/unit/test_balance_loop.gd`.
- Docs: `docs/BALANCE_LOOP.md`, this file, `docs/GAME_DESIGN.md` (age/unit-cost/building split rows),
  `docs/AGES_CONTRACT.md` (ages table/notes), `docs/BALANCE_AUDIT_CONTRACT.md` (pacing targets),
  `docs/BALANCE_REPORT.md` (regenerated: 68 units, composite median 0.2187, 0 outliers).
- Not touched: HUD/menus, hero camera/fog, `skirmish_match.gd`, networking/chat/duel, sheep,
  worker specialization, building entity/visual/animation files, `docs/integration/LEAD_CHECKLIST.md`.

## Final measured state (64×58 Test Valley)

5 scenarios, 86.5 s wall, **5/5 finished**, overall target check **PASS**:
Feudal 14/14 median 2:48 (2:00–3:22) PASS; Castle 9/14 median 6:04 (5:01–7:47; all reached within
8:00) PASS; Imperial 2/14 median 7:46 PASS; match median 11:46 (mean 11:59) PASS; snowball first
Feudal 2:00 PASS. Deterministic across fresh processes (JSON match; wall time excluded).

Known limitations: sea-map naval AI is not covered by the Test Valley loop (naval world tests cover
dock/ships/movement/combat); 4-player matches run longer (FFA 14:27, 2v2 11:46) but finish under the
18:00 cap; hero HP changes are outside skirmish balance; any remaining stale exact-cost assertions
in non-owned tests are reported in the final handoff rather than edited here.
