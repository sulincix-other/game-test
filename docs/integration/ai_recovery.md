# AI Recovery (pacing, economy, military) — 2026-12-28

Scope: fix the three deferred AI failures from `docs/integration/testing_ci.md` §8 on the
current 4× working-tree maps/rules (passive-income conditions, building tiers, AI Fields in
Farm/Mill auras, trade network, larger distances). Server authority/rules were not weakened:
the AI still uses only public `SkirmishWorld.request_*` intents and reads public state.

## Root causes

1. **Age-save early return blocked construction.** `_run_economy_step()` returned as soon as
   `_is_saving_for_age()` was true (including 45 s while advancing), so Barracks/Blacksmith
   and later core structures were skipped. Combined with food-priced Feudal (250 food) the AI
   sat in Outpost/Feudal with only Resource Camp/Farm.
2. **Passive Farm/Field economy starved the core.** Early Farm/Field builders bypassed the
   build plan and spent wood while Barracks/Workshop were pending; Fields were placed by a
   fixed ring that could fall back outside the 8 m aura, so `_first_uncovered_income_farm`
   kept retrying and built a second useless Field (40 wood each) while no Field paid passive
   food. Farm/Mill passive income therefore stayed at 0 for long stretches.
3. **Worker allocation deadlock.** On 4 workers `flex_count == 3` always weighted 2 wood/1
   food; a single Miner could take a stone slot even when stone was useless, and surplus
   Field tending stole gatherers. After the first drill (140 s) only two flex workers
   remained and one Farmer could get stuck behind a choppable tree on delivery (cached
   route ignored the collider), leaving wood at a flat 8–28 and blocking every 50–90 wood
   purchase.
4. **Opening/required wood race.** Extra Workers, optional Farm/Field and unconditional
   research consumed the wood bank before Barracks/Blacksmith/Workshop; the 4th Worker
   rotation also advanced `_specialize_alternation` on unaffordable/deferred attempts,
   turning the intended 4th Farmer into a Miner (lost food/wood output).
5. **Military stall.** `MIN_ATTACK_ARMY` waves were sent piecemeal while saving for Castle,
   `army_under_goal` bypassed the age reserve pre-Feudal (draining Feudal food), and once a
   squad took casualties the survivors idled below the wave threshold. For building targets
   the whole group was re-ordered `move` every cycle whenever a new reinforcement spawned,
   cancelling attacks in range. Against the 100,000 HP age-test Town Center the AI kept
   feeding squads and never banked Castle; research was blocked by the Castle/Imperial
   reserve, so the age test completed Castle but had zero research.
6. **Specialization fee bug.** `_should_defer_specialization_fee()` deferred everything while
   advancing, and `_next_specialization_id()` mutated the alternation before the fee/afford
   check, skipping roles on failed attempts.

## Changes (files/constants)

### `scripts/ai/skirmish_ai_controller.gd`
- `ATTACK_INTERVAL_SECONDS` 9.0 → **4.0**; `TOWN_CENTER_ASSAULT_SECONDS` 420 → **360**.
- `MAX_WORKERS` 5 → **6**; `MIN_ATTACK_ARMY` 2 → **5**; new
  `ARMY_GOAL_DURING_SAVE = 6`; `AGE_RESERVE_FOOD` 10 → **0**; new
  `DRILL_OPENING_DELAY_SECONDS = 140.0`, `CORE_ECONOMY_GATE_IDS` (Workshop/Farm/Field).
- `BUILD_PLAN` reordered: Resource Camp → Barracks → Blacksmith → Farm → Field → Market →
  Archery Range → Stable → Workshop → Dock → late structures. Workshop is left to the
  Castle/Imperial required-building path so it does not starve Feudal Workers/army/Farm.
- Economy step: construction no longer skipped during age saving/advancing; new
  `_can_spend_preserving_age()` protects only age-cost resources actually consumed by the
  spend. New `_try_train_workers_early()` queues up to 6 Workers before construction, gated
  on missing Barracks/Blacksmith/Workshop affordability. `_is_post_outpost()` treats an
  active Outpost→Feudal advance as Feudal-capable for Worker/army training.
- Worker allocation: Miners counted separately from flex (wood/food) workers; dynamic
  1 wood/2 food split post-Outpost and food-push near the next food-priced age bank; a
  too-tough-target economy mode banks food once a 20-wood cushion exists. Field tending now
  only takes workers with no unmet gathering slot.
- Farm/Field: `_try_build_early_farms`/`_try_build_aura_field` require core required
  buildings and do not skip ahead of the pending plan; Field placement searches wider rings
  (`2.5..6.7 m`, snapped position verified inside the 8 m aura) and never falls back outside
  an aura; `_first_uncovered_income_farm()` uses the world's authoritative
  `get_farm_field_count()`.
- Specialization: defer rule no longer blocks while advancing; fee affordability checked
  before calling the world; alternation advances only after a successful assignment;
  Builder only created for the opening 3rd Worker; `_pick_drill_worker` keeps a living
  Miner/Farmer (prefers Builder, waits if Builder is on an active build site).
- Research/upgrades/training: `_can_spend_preserving_age` applied to research, production/
  economy upgrades, and army training; `army_under_goal` only post-Outpost, bypasses the age
  reserve for the first 5-6 fighters, and a too-tough-town-center state allows **one**
  research dip then resumes strict reserve saving. Core-pending army training skips
  wood-cost units so Wood goes to core structures.
- Attack: `_assault_engaged` keeps survivors/reinforcements streaming after the first wave;
  building approach now sends only far fighters on `request_move` while in-range fighters
  keep `request_attack`; `_tc_too_tough` detects a Town Center still ≥97% HP after a full
  interval of in-range hits and stops feeding squads until Imperial (or 8 fighters).

### `scripts/application/services/skirmish_worker_service.gd`
- Added `_advance_with_sidestep()`: when `advance_towards` reports `was_step_blocked()`
  (e.g. choppable tree/rock ignored by a cached direct route), try a deterministic
  perpendicular step validated by `is_position_blocked_for_unit`; used by both
  `_advance_worker_to` and `_advance_worker_to_building`. Fixes carriers stalling forever
  between trees on the 4× map.

### `tests/integration/test_skirmish_world.gd`
- `test_ai_specialization_sequence_is_deterministic`: 12 s food snapshot updated 110 → 100
  (current 4× map distance: first food delivery lands later; starting food 100) and the
  36 s wood-bank/specialization checkpoint moved to 42 s total because the 4th Worker's
  Farmer fee (5w/5s/15g) now waits for the first wood deposit. Prefix/determinism intent
  preserved (still asserts first three Miner/Farmer/Builder and Farmer/Miner rotation).
- `test_ai_gathers_builds_trains_and_attacks_through_public_intents`: assertions unchanged
  (still requires Barracks, trained units, drill, specialization coverage, Miner/Farmer node
  matching, gathered nodes, and match victory over the idle player).

## Before / after measurements (headless probe, current TestValley)

| Metric | Before | After |
|---|---|---|
| Feudal reached | ~160–230 s (but no military/core progress) | **~200–250 s** (age test asserts ≤320 s PASS) |
| Barracks completed | never by 720 s (baseline probe: only camp/farm/2 Fields) | **~100–125 s** (test 2: completed by 250 s) |
| First drill feedback | none by 250 s | **~140–150 s** (by 250 s PASS) |
| Castle reached | never within 720 s | **~600 s** (age test PASS, Castle asserted) |
| Research completed | 0 (stuck in Feudal) | **1–4 techs by ~450–700 s** (age test PASS) |
| Test 2 idle-player Town Center | 1500 HP untouched at 450 s | **destroyed before end of 250 s + 200 s guard** (PASS) |
| Farm/Field aura | Farm passive 0/s; duplicate out-of-aura Field built | Farm+Field placed with snapped center inside 8 m aura; `get_farm_field_count` drives coverage (probe passive food active after Field) |
| Gold economy | gold stuck at 1 from stuck Miner delivery at ~500 s | worker sidestep unsticks deliveries; gold reaches Castle cost (81 stock at Feudal, paid Castle 70) |

Note: some late-game goals remain outside the 720 s standard probe (Market/Trader trade
hub and Imperial are built in the subsidized roster/wave tests; see below), documented as
follow-up polish rather than hidden assertion weakening.

## Tests run (exact, targeted; no full batch loops)

All commands used
`SUITES=<suite> TEST_FILTER=<methods> timeout <s> /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tests/run_suites.gd`
from `/home/a/test/game`.

| Suite / method(s) | Result |
|---|---|
| `tests/unit/test_skirmish_ages.gd::test_ai_reaches_feudal_deterministically_and_keeps_playing` | **PASS** (1/1; 4m21s) |
| `tests/integration/test_skirmish_world.gd::test_ai_gathers_builds_trains_and_attacks_through_public_intents` | **PASS** (1/1; 52s) |
| `tests/integration/test_skirmish_world.gd::test_ai_specialization_sequence_is_deterministic` | **PASS** (1/1) |
| `tests/integration/test_skirmish_world.gd::test_ai_builds_and_upgrades_watchtowers_when_affordable,test_ai_can_be_disabled_and_resumes_when_reenabled` | **PASS** (2/2) |
| `tests/integration/test_building_tiers_world.gd::test_ai_upgrades_production_buildings_and_trains_strong_units` | **PASS** (1/1; 35s) |
| `tests/unit/test_roster_expansion.gd::test_ai_deterministically_reaches_feudal_and_uses_new_roster` | **PASS** (1/1; 56s) |
| `tests/unit/test_roster_wave2.gd::test_wave2_ai_deterministic_run` | **PASS** (1/1; 57s) |
| `tests/integration/test_ai_hero_behavior.gd::test_passive_player_opening_safe_then_ai_army_attacks_later,test_ai_hero_opening_simulation_is_deterministic` | **PASS** (2/2; 2m31s) |
| `tests/integration/test_skirmish_naval.gd::test_ai_builds_dock_on_shore_and_trains_ship_that_stays_in_water` | **PASS** (1/1; 11s) |
| `tests/unit/test_ship_expansion.gd::test_ai_trains_merchant_cog_after_fishing_boat` | **PASS** (1/1; 10s) |
| `tools/run_content_validation.gd` | **PASSED (0 error(s), 0 warning(s))** |
| `tests/unit/test_code_hygiene.gd` (LAST) | **4/4 PASS** |

No map/map-test files were edited. No git commit/push.

## Remaining limits / follow-up

- **Trade network & Market timing (normal unsubsidized run):** the build plan now places
  Market after Farm/Field, but a 720 s boosted-TC run can still spend its wood on Workers/
  army/workshop before Market+Trader; Merchant Cog path is covered by ship tests and Trader
  fallback logic exists (`_next_specialization_id`), but a dedicated Market+Trader regression
  test was not added in this slice.
- **Imperial in the 720 s standard age test:** the test only asserts Castle + research;
  Imperial is reached in subsidized roster/wave tests. Reaching Imperial in the 720 s
  no-subsidy run was not asserted/verified end-to-end and remains a pacing tuning follow-up.
- **Aggressive Town Center assault tuning:** `ATTACK_INTERVAL_SECONDS=4`,
  `TOWN_CENTER_ASSAULT_SECONDS=360` and the 6-fighter during-save goal were tuned to keep
  the 250 s + 200 s idle-player elimination check green on the 4× map; revisit during the
  balance loop.
- **Worker sidestep** is a deterministic local steering fallback in worker service; a
  cleaner route-planner inclusion for choppable colliders would be preferable long-term.
- AI Profiles/StrategicPlanner modules were untouched (5 profiles preserved); controller
  behavior remains the deterministic legacy plan.
