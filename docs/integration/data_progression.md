# Agent 1 — Data & Progression integration note

Status: field manifest, canonical progression schema, tech graph v2, economy
extension and expansion content are implemented and tested. World hooks were
wired directly into `scripts/application/services/skirmish_world.gd` while it
was stale (>8 min); all changes are additive and keep the legacy contracts.

## Wired into SkirmishWorld (additive)

- Signals: `iron_changed(player_id: int, iron: int)`, `mana_changed(player_id: int, mana: int)`
  (emitted from `_emit_resources_changed` and `_on_inventory_changed`).
- Getters:
  - `get_player_extended_resources(player_id: int) -> Dictionary` — 6 String keys
    (`wood, stone, gold, food, iron, mana`).
  - `get_player_iron(player_id: int) -> int`, `get_player_mana(player_id: int) -> int`.
  - `get_economy_layers(player_id: int) -> Dictionary` —
    `{resources: {...6...}, population: {used, cap}, income: {gold_per_second, food_per_second}}`.
  - `get_player_gold_income_per_second(player_id: int) -> float` — sums constructed
    buildings' `income_gold_per_second` and applies the highest owned `worker.trader`
    multiplier (non-stacking). `_tick_income` uses the same multiplier.
- `get_player_resources(player_id)` still returns the legacy 4-key dict.
- `ResourceInventory.get_snapshot()` still returns the legacy 4-key dict; the new
  6-key view is `get_extended_snapshot()`. `changed(wood, stone, gold)` unchanged.

## Wiring notes for other owners (optional follow-ups)

- Age `required_techs`: authored ages currently leave it empty. If a future age
  authors tech requirements, call
  `age_service.start_advance(player_id, completed_buildings, researched_techs)`
  (also accepted by `can_start_advance`); the legacy two-argument call still works.
- AI (`skirmish_ai_controller.gd` `RESEARCH_PRIORITY`) only lists the 15 legacy
  tech ids; the five expansion techs are optional additions:
  `tech.chain_mail`, `tech.hunting_tactics`, `tech.arms_mastery`,
  `tech.engineering_corps`, `tech.imperial_administration`.
- HUD/UI can consume `TechnologyTree` (via registry definitions) helpers:
  `get_unlocks(tech_id) -> {units, buildings, stat_modifiers}`,
  `get_unlocked_unit_ids(researched)`, `get_unlocked_building_ids(researched)`,
  `get_direct_dependents(tech_id)`, plus `SkirmishContentRegistry.validate_technology_graph()`.
- Economy/UI display: use `world.get_economy_layers(player_id)` and
  `ResourceInventory.get_extended_snapshot()`; iron/mana start at 0. Deposits via
  `world.deposit_resource(player_id, &"iron" | &"mana", amount)` already work.

## Authored expansion data

- Worker specializations (7 total): `worker.lumberjack`, `worker.fisherman`,
  `worker.trader`, `worker.scholar` (legacy farmer/miner/builder unchanged).
- Technologies (20 total, legacy 15 behavior unchanged):
  - Feudal: `tech.chain_mail`, `tech.hunting_tactics`
  - Castle: `tech.arms_mastery`, `tech.engineering_corps`
  - Imperial: `tech.imperial_administration`
  These demonstrate `unlocked_units`, `unlocked_buildings`, `stat_modifiers` and
  `prerequisite_techs` + `required_techs` chains.
- `data/technologies/*.tres` and `data/ages/*.tres` migrated to canonical fields
  (`resource_cost`, `research_time`, `prerequisite_techs`, `required_techs`,
  `unlocked_units`, `unlocked_buildings`, `stat_modifiers`, `min_buildings`).
- Legacy test expectations updated only for the new counts/ids:
  `test_ages.gd`, `test_skirmish_ages.gd`, `test_roster_expansion.gd`,
  `test_technology_tree.gd`, `test_skirmish_technology.gd`,
  `test_worker_specialization.gd`; legacy assertions preserved and extended.
