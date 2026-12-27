# Roster Expansion Wave 2 Contract — +15 Soldiers, +8 Buildings (54 units / 29 buildings)

User request (TR): "oyun asker çeşitlerini ve bina çeşitlerini arttır." Executes AFTER the frontier core pass (naval/water + resource variety + trees/forests + map generation). Same conventions as `docs/ROSTER_EXPANSION_CONTRACT.md`/`docs/NAVAL_AND_WATER_CONTRACT.md` (typed GDScript, server authority, data-driven, no new mechanics beyond `income_food_per_second`). Final totals: **54 units** (4 heroes excluded: 34 land + 5 ships + 15 new), **29 buildings** (21 buildable, 8 upgrade-only), 100 model keys.

## New BuildingDefinition field

`@export_range(0.0, 10.0, 0.05) var income_food_per_second: float = 0.0` (validate ≥ 0). World: same fractional-accumulator tick as `income_gold_per_second` for constructed alive buildings, adds to food (`food_changed` + `resources_changed` emission semantics), stops on destroy/unconstructed, stacks; `get_building_income_food_per_second(building_id) -> float`. Existing gold income unchanged.

## 15 new units (all `movement_domain = &"land"`, `gather_rate = 0`, `carry_capacity = 0`, `build_power = 0`, `model_key = unit_id`)

| id | name | role | trainer | age | w/s/g/food | HP | speed | dmg | range | interval | train s | pop |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| unit.hunter | Hunter | ranged | hunting_lodge | Feudal | 35/0/15/0 | 65 | 5.4 | 11 | 5.5 | 1.15 | 14 | 1 |
| unit.axeman | Axeman | infantry | barracks | Feudal | 45/0/15/5 | 95 | 5.0 | 15 | 1.7 | 1.15 | 13 | 1 |
| unit.outrider | Outrider | cavalry | stable | Feudal | 55/0/25/10 | 105 | 7.4 | 12 | 1.8 | 1.1 | 15 | 1 |
| unit.foot_knight | Foot Knight | infantry | grand_armory | Castle | 90/0/50/15 | 195 | 4.6 | 21 | 1.8 | 1.3 | 22 | 2 |
| unit.templar | Templar | cavalry | command_post | Castle | 100/0/60/15 | 215 | 6.3 | 21 | 1.9 | 1.25 | 24 | 2 |
| unit.cataphract | Cataphract | cavalry | command_post | Castle | 120/0/75/20 | 265 | 5.7 | 25 | 2.0 | 1.4 | 28 | 2 |
| unit.monk | Monk | support | monastery | Castle | 60/0/50/0 | 75 | 4.8 | 5 | 1.5 | 1.6 | 18 | 1 |
| unit.war_priest | War Priest | support | monastery | Castle | 70/0/60/0 | 110 | 4.6 | 12 | 1.9 | 1.3 | 21 | 1 |
| unit.scorpion | Scorpion | siege | workshop | Castle | 85/0/55/0 | 100 | 3.4 | 19 | 7.5 | 0.95 | 24 | 2 |
| unit.bombard | Bombard | siege | siege_foundry | Castle | 150/0/115/20 | 155 | 2.7 | 72 | 9.5 | 3.4 | 36 | 3 |
| unit.assassin | Assassin | infantry | tavern | Castle | 70/0/55/0 | 70 | 6.6 | 24 | 1.6 | 0.85 | 18 | 1 |
| unit.archmage | Archmage | ranged | university | Imperial | 110/0/120/20 | 115 | 4.1 | 34 | 7.0 | 1.6 | 32 | 2 |
| unit.dragoon | Dragoon | cavalry | stable | Imperial | 110/0/85/25 | 235 | 6.2 | 24 | 5.5 | 1.3 | 30 | 2 |
| unit.legionnaire | Legionnaire | infantry | grand_armory | Imperial | 110/0/70/25 | 235 | 4.5 | 27 | 1.8 | 1.25 | 28 | 2 |
| unit.warlord | Warlord | cavalry | command_post | Imperial | 160/0/120/40 | 420 | 5.5 | 42 | 2.1 | 1.4 | 40 | 4 |

Trainer `trains` additions: barracks += [unit.axeman]; stable += [unit.outrider, unit.dragoon]; workshop += [unit.scorpion]; siege_foundry += [unit.bombard]; tavern += [unit.assassin]; command_post += [unit.templar, unit.cataphract, unit.warlord]; university += [unit.archmage]; hunting_lodge = [unit.hunter]; grand_armory = [unit.foot_knight, unit.legionnaire]; monastery = [unit.monk, unit.war_priest].

## 8 new buildings (footprints are visual XZ size; models must fit footprint*0.5+0.25)

| id | name | age | buildable | footprint | HP | w/s/g/food | build s | pop | special |
|---|---|---|---|---|---|---|---|---|---|
| building.farm | Farm | Feudal | yes | 2.4×2.4 | 300 | 60/0/0/0 | 12 | +2 | income_food 0.6/s; upgrades_to building.mill |
| building.mill | Mill | Castle | no (upgrade of farm) | 2.6×2.6 | 520 | 80/40/20/0 | 18 | +4 | income_food 1.0/s; dropoff_kinds [food] |
| building.hunting_lodge | Hunting Lodge | Feudal | yes | 2.6×2.6 | 420 | 70/20/0/0 | 16 | +2 | trains [unit.hunter]; dropoff_kinds [food] |
| building.grand_armory | Grand Armory | Castle | yes | 3.0×3.0 | 720 | 120/60/30/0 | 26 | +4 | trains [unit.foot_knight, unit.legionnaire] |
| building.monastery | Monastery | Castle | yes | 2.8×2.8 | 560 | 100/60/40/0 | 24 | +3 | heal_per_second 3.0; trains [unit.monk, unit.war_priest] |
| building.bazaar | Bazaar | Imperial | no (upgrade of market) | 2.6×2.6 | 600 | 100/50/60/0 | 20 | +4 | income_gold 0.8/s; `market.upgrades_to = building.bazaar` |
| building.great_wall | Great Wall | Imperial | no (upgrade of reinforced_wall) | copy reinforced_wall | 1.6× reinforced_wall HP (round 50) | 60/60/30/0 | 16 | copy | blocks_movement true; copy wall fields; `reinforced_wall.upgrades_to = building.great_wall` |
| building.shipyard | Shipyard | Castle | no (upgrade of dock) | 3.0×2.2 | 820 | 100/40/40/0 | 22 | +6 | requires_water true; income_food 0.3/s; dropoff_kinds [food]; trains [fishing_boat, war_galley, ram_ship, fire_ship, flagship]; `dock.upgrades_to = building.shipyard` |

All other building fields default (attack 0 for non-towers, cost food 0, dropoff_kinds [] unless listed, trains [] unless listed, model_key = id). Upgrade-only buildings have buildable=false and their costs are the upgrade cost (upgrade duration = target build_time_seconds, existing logic).

## Age unlocks (each unit/building in exactly one age; coverage validation must stay clean)

- Feudal adds units [hunter, axeman, outrider], buildings [hunting_lodge, farm].
- Castle adds units [foot_knight, templar, cataphract, monk, war_priest, scorpion, bombard, assassin], buildings [grand_armory, monastery, mill, shipyard].
- Imperial adds units [archmage, dragoon, legionnaire, warlord], buildings [bazaar, great_wall].
- Outpost unchanged. Registry: UNIT_FILES 39→54 (incl. 5 ships), BUILDING_FILES 21→29; `get_buildable_building_ids()` 17→21. Upgrade chain validation must accept farm→mill, market→bazaar, reinforced_wall→great_wall, dock→shipyard.

## AI

Extend deterministic AI: build farm (Feudal, food economy), hunting_lodge (Feudal military), grand_armory + monastery (Castle) when resources/age allow without starving core economy; prefer upgrading farm→mill, market→bazaar, reinforced_wall→great_wall, dock→shipyard when affordable and target age allows; train new units from their trainers with food-aware cost checks (keep <= 2 new-building types per decision cycle; deterministic priorities); include `income_food_per_second` in affordability/pacing assumptions. Existing AI tests stay green (adjust semantic assertions where roster grew). Add a deterministic AI run assertion: reaches Feudal → builds farm or hunting_lodge and trains at least one wave-2 unit within bounded simulated time (generous).

## Tests (`tests/unit/test_roster_wave2.gd` + existing updates)

- All 15 unit defs + 8 building defs load, validate, exact table values (stats/role/costs/food/trainer/age), model_key = id, registry counts 54/29 (buildable 21), age coverage 0 errors, upgrade chains (farm→mill→? none; market→bazaar; reinforced_wall→great_wall; dock→shipyard; each target buildable=false, upgrade allowed only in target age, upgrade cost/time/pop/income applied after completion, e.g., mill income 1.0/s, bazaar 0.8/s, great_wall HP boost, shipyard requires_water preserved on upgraded entity).
- Gating matrix: each new unit/building `age_locked` before age; allowed after advancing with resources; trainer `trains` lists include new units; `get_units_for_building` etc. work.
- `income_food_per_second`: Farm 0.6/s accumulates over advance ticks (+30 food after 50 s), Mill 1.0/s, Shipyard 0.3/s; destroyed/unconstructed stops; two farms stack; `food_changed` emitted; `get_building_income_food_per_second` values.
- Food-cost training: bombard/warlord/etc. reject with `not_enough_resources` when food short (nothing spent), succeed when enough (all 4 resources deducted).
- AI deterministic run as above.
- Update earlier exact-count tests (registry 54/29, buildable 21, model keys 100 total? core tests only content counts; `test_roster_expansion.gd` totals), age coverage tests, HUD tests updated separately by HUD owner.
- Full suite + `--import` green.

## Ownership

Core (roster wave 2 agent): `data/units/*.tres` (15 new + trainer `trains` edits), `data/buildings/*.tres` (8 new + upgrade_to edits), `data/ages/*.tres`, `scripts/domain/content/building_definition.gd`, `scripts/application/services/{skirmish_content_registry,skirmish_world}.gd` (food income tick + totals), `scripts/ai/skirmish_ai_controller.gd`, tests new/updates. Models follow-up: 23 new models (15 units + 8 buildings) same detail level, gallery 100 keys, tests. HUD follow-up: 23 new icons, build bar 21 tiles, train panel >6 units scroll. Balance pass tunes numbers later.
