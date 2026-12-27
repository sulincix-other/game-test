# Roster Wave 2 — integration status (core complete)

Core roster wave 2 is implemented per `docs/ROSTER_WAVE_2_CONTRACT.md`. Note: other agents
(nations, priest conversion) merged content into shared files/registries while this pass was
finishing; see "Concurrent state" below for handoffs.

## Delivered

- Data: 15 new `data/units/*.tres` (hunter, axeman, outrider, foot_knight, templar, cataphract,
  monk, war_priest, scorpion, bombard, assassin, archmage, dragoon, legionnaire, warlord) and 8
  new `data/buildings/*.tres` (farm, mill, hunting_lodge, grand_armory, monastery, bazaar,
  great_wall, shipyard). Trainer `trains` additions on barracks/stable/workshop/siege_foundry/
  tavern/command_post/university; `upgrades_to`: farm→mill, market→bazaar,
  reinforced_wall→great_wall, dock→shipyard. Ages: Feudal +3 units/+2 buildings, Castle +8/+4,
  Imperial +4/+2. `skirmish_content_registry.gd`: UNIT_FILES/BUILDING_FILES include all 23 ids.
- `scripts/domain/content/building_definition.gd`: `income_food_per_second` export + validation.
- `scripts/application/services/skirmish_world.gd`:
  - `_food_income_accumulators` cleared in `start_match`, ticked in `_tick_income`, flushed in
    `_flush_income` (constructed+alive only, stacks across buildings, banks whole food via
    `ResourceInventory.FOOD` → `food_changed` + `resources_changed`).
  - `get_building_income_food_per_second(building_id)`, `get_player_food_income_per_second(player_id)`,
    `get_units_for_building(building_entity_id)` (owner-age filtered), and
    `get_economy_layers(...).income.food_per_second` now returns the real player food rate.
- `scripts/ai/skirmish_ai_controller.gd` (later merged with priest AI logic; wave-2 code intact):
  farm/hunting_lodge/grand_armory/monastery appended to `BUILD_PLAN`, deterministic
  `_try_upgrade_economy_buildings()` (farm→mill, market→bazaar, dock→shipyard,
  reinforced_wall→great_wall), food-aware cost checks in unit/ship training, shipyard treated as
  dock for ship production/plan counting.
- Tests: new `tests/unit/test_roster_wave2.gd` (11 tests: exact 15+8 tables, upgrade chains and
  effects, gating matrix, food income ticks/stacks/stop/layer rate, food-cost spend atomicity,
  deterministic AI milestones). Updated wave-2 expectations in `test_ages.gd`,
  `test_roster_expansion.gd`, `test_skirmish_ages.gd`, `test_skirmish_definitions.gd`,
  `test_progression_conditions.gd`, and `tests/integration/test_skirmish_world.gd`
  (`test_wall_upgrade_chain_and_upgrade_only_rejected`: buildable >= 21; Reinforced Wall→Great
  Wall at Castle now reports `age_locked` until Imperial).

## Verification (latest runs in merged tree)

- `tests/unit/test_roster_wave2.gd`: 11/11 PASS (tolerant of later roster additions: global
  registry totals use floors, trainer checks are subset + duplicate-free, cumulative age counts
  use floors with exact wave-2 per-age membership).
- `tests/unit/test_economy_layers.gd`: 4/4 PASS. `tests/unit/test_naval.gd`: 5/5 PASS.
- AI tests: `test_roster_expansion::test_ai_deterministically...`,
  `test_skirmish_ages::test_ai_reaches_feudal...`,
  `test_skirmish_naval::test_ai_builds_dock...` PASS.
- `tests/integration/test_skirmish_world.gd::test_wall_upgrade_chain...` PASS.
- `tests/unit/test_code_hygiene.gd`: 4/4 PASS. `--import`: exit 0.
- `tools/run_content_validation.gd`: 1 error left, owned by priest agent:
  `data/units/priest.tres` not yet registered in `UNIT_FILES` (nation coverage already clean).

## Concurrent state / handoffs

- **Nations agent** appended 8 unique units + 4 unique buildings to the registry (now 62 units /
  33 buildings / 25 buildable). `docs/NATIONS_CONTRACT.md` assigns updating shared count tests to
  62/33/25 and extending `SkirmishContentRegistry.get_age_validation_errors()` to ignore
  nation-unique items; currently that function still flags the 12 nation-unique items as
  "not unlocked by any age" (causing `test_ages`, `test_roster_expansion`,
  `test_skirmish_ages`, `test_progression_conditions` failures beyond wave-2 counts).
- **Priest agent** added `unit.priest` to `data/ages/castle.tres` (after `unit.war_priest`) and
  to `data/buildings/monastery.tres` `trains`, and merged conversion AI into
  `skirmish_ai_controller.gd`. Shared tests need `unit.priest` in the Castle list and +1
  Castle/Imperial unit count; AI conversion logs `get_conversion_service` errors until the
  world hook lands (does not affect wave-2 results).
- `data/buildings/monastery.tres` now trains `[monk, war_priest, priest]`; wave-2 test asserts
  wave-2 entries are present and duplicate-free rather than an exact list.
