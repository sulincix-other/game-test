# Roster Expansion Contract — +15 Units, +6 Buildings

User request: increase character and building count as much as possible; audit balance and score; check structure sizes / characters passing through; iterate with screenshots. This contract defines the exact new content IDs/stats/trainers/ages so core, models, HUD icons and balance can proceed in parallel. Initial stats below are balance-audited in a follow-up pass; core must apply them exactly as written.

## New units (15 → 34 total)

Ages: Feudal (5), Castle (8), Imperial (2). Every new unit is unlocked by exactly one age in `data/ages/*.tres` (`unlocked_units`); every building that trains them lists them in `trains`.

| id | display | role | trained at | age | HP | speed | dmg | range | interval | wood | stone | gold | train s | pop |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| unit.rogue | Rogue | infantry | tavern | Feudal | 75 | 6.0 | 15 | 1.5 | 0.85 | 50 | 0 | 25 | 12 | 1 |
| unit.mercenary | Mercenary | infantry | tavern | Feudal | 85 | 4.9 | 14 | 1.7 | 1.05 | 45 | 0 | 15 | 10.5 | 1 |
| unit.slinger | Slinger | ranged | archery_range | Feudal | 45 | 5.0 | 8 | 5.8 | 1.2 | 25 | 0 | 10 | 8.5 | 1 |
| unit.horse_archer | Horse Archer | cavalry | stable | Feudal | 75 | 6.8 | 11 | 5.5 | 1.3 | 65 | 0 | 35 | 17 | 1 |
| unit.pikeman | Pikeman | infantry | barracks | Feudal | 95 | 4.3 | 16 | 3.0 | 1.45 | 55 | 0 | 25 | 14 | 1 |
| unit.marksman | Marksman | ranged | archery_range | Castle | 65 | 4.4 | 30 | 10.0 | 2.1 | 70 | 0 | 55 | 22 | 2 |
| unit.knight | Knight | cavalry | command_post | Castle | 260 | 5.8 | 28 | 1.9 | 1.25 | 100 | 0 | 70 | 27 | 2 |
| unit.royal_guard | Royal Guard | infantry | command_post | Castle | 250 | 4.2 | 24 | 1.9 | 1.4 | 85 | 0 | 60 | 24 | 2 |
| unit.battle_mage | Battle Mage | ranged | university | Castle | 90 | 4.0 | 28 | 8.2 | 2.3 | 90 | 0 | 80 | 26 | 2 |
| unit.alchemist | Alchemist | ranged | university | Castle | 75 | 4.6 | 16 | 6.8 | 1.9 | 70 | 0 | 60 | 21 | 1 |
| unit.trebuchet | Trebuchet | siege | siege_foundry | Castle | 180 | 2.2 | 80 | 12.5 | 4.8 | 140 | 0 | 100 | 34 | 2 |
| unit.battering_ram | Battering Ram | siege | siege_foundry | Castle | 280 | 2.8 | 34 | 1.9 | 1.8 | 110 | 0 | 60 | 26 | 2 |
| unit.fire_thrower | Fire Thrower | siege | siege_foundry | Castle | 140 | 3.4 | 22 | 5.0 | 1.5 | 95 | 0 | 70 | 25 | 2 |
| unit.paladin | Paladin | cavalry | command_post | Imperial | 340 | 5.9 | 36 | 2.0 | 1.2 | 140 | 0 | 100 | 34 | 3 |
| unit.champion | Champion | infantry | command_post | Imperial | 320 | 5.0 | 40 | 1.9 | 1.15 | 130 | 0 | 90 | 32 | 3 |

All new units: `gather_rate = 0.0`, `carry_capacity = 0`, `build_power = 0.0`, `model_key = <unit_id>`. Ranged/cavalry roles as listed; `horse_archer` has role `cavalry` with range 5.5 (mounted skirmisher). `model_key` always equals unit id (e.g. `unit.rogue`).

**Food costs (amendment, see `docs/RESOURCE_VARIETY_CONTRACT.md`):** `UnitDefinition.food_cost` (default 0) for new roster units: mercenary 10, knight 15, royal_guard 15, paladin 30, champion 25; all other roster units 0 food. Buildings above: food_cost 0. If the food resource is not yet implemented when the roster pass runs, add the `food_cost` field to definitions (and cost helpers handling it as 0 when unused) so values can be authored now; full food spending/UI lands with the frontier pass. Roster tests should expect those food_cost values.

## New buildings (6 → 20 total; buildable 11 → 16, upgrade-only 3 → 4)

| id | display | age | footprint | HP | wood | stone | gold | build s | pop | traits / trains |
|---|---|---|---|---|---|---|---|---|---|---|
| building.market | Market | Feudal | 2.6×2.6 | 380 | 90 | 30 | 0 | 18 | 5 | dropoff all 3 kinds; passive gold income `income_gold_per_second = 0.35`; buildable |
| building.tavern | Tavern | Feudal | 2.8×2.8 | 420 | 100 | 30 | 20 | 20 | 8 | trains rogue, mercenary; buildable |
| building.siege_foundry | Siege Foundry | Castle | 3.2×3.2 | 520 | 140 | 70 | 40 | 26 | 5 | trains trebuchet, battering_ram, fire_thrower; buildable |
| building.command_post | Command Post | Castle | 3.0×3.0 | 500 | 130 | 80 | 40 | 24 | 5 | trains knight, royal_guard, paladin, champion; buildable |
| building.university | University | Castle | 3.0×3.0 | 420 | 120 | 70 | 60 | 26 | 2 | trains battle_mage, alchemist; buildable |
| building.grand_bastion | Grand Bastion | Imperial | 2.4×2.4 | 1050 | 100 | 100 | 60 | 24 | 3 | upgrade-only (`buildable = false`), blocks_movement = false, attack_damage 46, attack_range 11.5, attack_interval 0.85, upgrades_to = "" |

- `building.ballista_tower.upgrades_to` becomes `&"building.grand_bastion"` (chain: watchtower → guard_tower → ballista_tower → grand_bastion).
- New BuildingDefinition export `@export_range(0.0, 10.0, 0.05) var income_gold_per_second: float = 0.0`; validate non-negative; default 0 so existing buildings unaffected. World `_tick` accumulates `income_gold_per_second * delta` for each constructed, alive, owned building into a per-player fractional accumulator and adds whole gold (via the same resource-change path that emits `resources_changed`; also replay on `get_player_resources` reads). Market income must scale with age/tech? No — flat 0.35 g/s per constructed Market.
- Building footprint values above are authoritative; models must fit within `footprint` footprint (visual AABB half-extents ≤ `footprint * 0.5 + 0.15` tolerance; towers/walls may be slightly taller/wider decorative eaves ≤ 0.3 overhang). Spatial/collision audit follows in a separate pass.

## Core implementation (roster agent)

Files: `data/units/*.tres` (15 new files named `<name>.tres` without `unit.` prefix, matching existing convention), `data/buildings/*.tres` (6 new files; edit `ballista_tower.tres` `upgrades_to`), `data/ages/{feudal,castle,imperial}.tres` unlock lists, `scripts/domain/content/building_definition.gd` (income field + validation), `scripts/application/services/skirmish_content_registry.gd` (`UNIT_FILES` 19→34, `BUILDING_FILES` 14→20 in sensible order; upgrade-tree validation passes with 4-tier chain), `scripts/application/services/skirmish_world.gd` (Market passive gold income tick + `get_building_income_gold_per_second` optional getter; spawn/train/upgrade flows generic already), `scripts/ai/skirmish_ai_controller.gd` (use new content: build Market/Tavern/Siege Foundry/Command Post/University when economy allows and age unlocked; train new units from existing trainers so games use the expanded roster; upgrade Ballista Tower → Grand Bastion when Imperial; keep AI deterministic and existing AI tests green), and tests that assert exact roster/building counts, age unlock sets, upgrade chains, drill/train matrices, AI behaviors (`tests/unit/test_skirmish_definitions.gd`, `test_ages.gd`, `test_skirmish_ages.gd`, `test_skirmish_drill.gd`, `test_skirmish_fortifications.gd`, `test_skirmish_technology.gd`, `tests/integration/test_skirmish_world.gd`, plus new `tests/unit/test_roster_expansion.gd`).

Age unlocks: Feudal adds units rogue, mercenary, slinger, horse_archer, pikeman + buildings market, tavern. Castle adds units marksman, knight, royal_guard, battle_mage, alchemist, trebuchet, battering_ram, fire_thrower + buildings siege_foundry, command_post, university. Imperial adds units paladin, champion + building grand_bastion. Outpost unchanged (9 units / 9 buildings). Technologies unchanged (15). Registry age coverage validation must pass: every unit (34), building (20), tech (15) unlocked exactly once.

Tests: `test_roster_expansion.gd` (all 15 unit defs load/validate and match table stats-role-cost-trainer; all 6 building defs load/validate; registry lists 34/20; trainers contain new units; age gating: each new unit/building is `age_locked` before its age and trainable/buildable/upgradeable after advancing via `request_advance_age`+advance to Feudal/Castle/Imperial with enough resources; Market income accumulates ~0.35 g/s over 10 s of `advance`, stops when destroyed/unconstructed, two markets stack; Grand Bastion chain upgrade from ballista_tower in Imperial with stats/pop/attack applied; Save no crashes). Update existing tests wherever counts (19 units/14 buildings/11 buildable/14 upgrade etc.) or Outpost/Castle/Imperial unlock assertions changed; keep original semantic checks. AI test: deterministic AI run reaches Feudal and constructs at least one new building/trains a new unit within bounded time (adjust if needed; keep existing AI assertions green). Balance values must match the table exactly; tuning happens in the balance pass afterwards.

## Models & HUD (parallel, by their owners — not the core agent)

- Models agent: 15 new character models (`unit.rogue`, `mercenary`, `slinger`, `horse_archer`, `pikeman`, `marksman`, `knight`, `royal_guard`, `battle_mage`, `alchemist`, `trebuchet`, `battering_ram`, `fire_thrower`, `paladin`, `champion`) + 6 new structure models (`building.market`, `tavern`, `siege_foundry`, `command_post`, `university`, `grand_bastion`) in `PlaceholderModelFactory` keys (34+4 heroes=38 characters, 23 structures, 61 keys), `content_gallery` layout, `test_content_models.gd`; distinct silhouettes, footprint fit per table.
- HUD agent: `SkirmishHudIcons` keys for all 21 new unit/building ids; build bar handles 16 buildable tiles at 1600×900 without overlap (compact 8-column grid or scroll); training panel handles >6 units per building (scrollable 3-column grid or paged); worker drill list still fine; no other HUD change required from this contract.
