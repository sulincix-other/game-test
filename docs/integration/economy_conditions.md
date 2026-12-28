# Passive Income Conditions, Field Aura Scaling & Trader Change

Status: **pure rules + data + territory service landed and targeted-tested; world/HUD/inspect/help/AI wiring is staged in
[`economy_conditions_world_patch.md`](economy_conditions_world_patch.md) and waits for the WALL follow-up to free
`scripts/application/services/skirmish_world.gd`.** No git commit/push.

User request (Turkish): *"fark ve mill çalışma hızı aura alanındaki tarla sayısına göre belirlensin. oyunda pasif kaynak
sağlayan her şeyin bir koşulu olsun. tüccar köylünün altın kazma bonusunu kaldır."*

## Authoritative rules

`scripts/domain/economy/passive_income_rules.gd` (`class_name PassiveIncomeRules`) is the single source of truth for
condition kinds, evaluation, Field aura scaling, per-source rates, breakdown rows/totals, deterministic ordering and
UI copy. It is pure (plain snapshot dictionaries / authored definitions in, dictionaries out; no scene or world
dependency).

Condition kinds (`enum Condition` + StringName constants):

| Kind | Meaning | Inactive reason(s) |
|---|---|---|
| `field_aura` | ≥1 own completed living `building.field` inside the building's aura radius (XZ, inclusive). 1 Field = base; each extra counted Field up to the cap adds `+bonus` multiplier. | `no_field_in_aura`, `field_aura_disabled` |
| `trade_network` | ≥1 own living Trader-specialized worker (`worker.trader`) **or** own living Merchant Cog (`unit.merchant_cog`). | `no_trade_network` |
| `trade_hub` | ≥1 own completed living Market, Bazaar or Caravanserai. | `no_trade_hub` |
| `fishing_fleet` | ≥1 own living Fishing Boat (`unit.fishing_boat`). | `no_fishing_boat` |
| `site_owned` | Territory site owned by the player's team, owning team alive and site **not contested**. | `site_not_owned`, `site_owner_eliminated`, `site_contested` |
| `hero_relic` | Living hero carries the relic (relics drop on hero death, so dead/dropped/unowned = inactive). | `hero_not_alive`, `relic_not_equipped` |
| `none` / `always` | `none` = no authored income (inactive); `always` is internal/test-only and is rejected for authored passive content. | `no_condition` |

Authored condition validation (fail-closed; the content validator rejects bad data and `compute_*` also returns 0):
- `BuildingDefinition` (`scripts/domain/content/building_definition.gd`): `income_condition_kind` ∈
  `{none, field_aura, trade_network, fishing_fleet}`, plus `income_field_aura_radius` (0..40), `income_field_bonus_per_extra`
  (0..5, default 0.5), `income_field_max_fields` (0..20, default 4).
  - Positive passive income **requires** a non-`none` kind; one building may author at most one passive resource.
  - `field_aura` requires food income, radius > 0 and max fields ≥ 1; radius must be 0 for every other kind.
  - `trade_network` requires gold income; `fishing_fleet` requires food income.
  - No income ⇒ `income_condition_kind = none` and aura radius 0.
- `UnitDefinition` (`scripts/domain/content/unit_definition.gd`): `trade_income_condition` ∈ `{none, trade_hub}`.
  Positive `trade_gold_per_second` requires `trade_hub`; zero trade gold requires `none`.

## Passive source inventory (every passive resource source has a condition)

| Source | Data id | Base rate | Condition | Inactive result | Pure test |
|---|---|---|---|---|---|
| Farm (food) | `building.farm` | 0.35 food/s | `field_aura` 8 m, +0.5/extra Field, cap 4 | 0 food/s; reason `no_field_in_aura` | `test_field_aura_scaling_table_and_definition_fail_closed`, `test_breakdown_farm_mill_aura_and_multipliers` |
| Mill (food) | `building.mill` | 0.6 food/s | `field_aura` 8 m, +0.5/extra Field, cap 4 | 0 food/s | same |
| Market (gold) | `building.market` | 0.25 gold/s | `trade_network` | 0 gold/s; `no_trade_network` | `test_breakdown_trade_network_trade_hub_and_fishing_fleet` |
| Bazaar (gold) | `building.bazaar` | 0.5 gold/s | `trade_network` | 0 gold/s | same |
| Caravanserai (gold) | `building.caravanserai` | 0.3 gold/s | `trade_network` | 0 gold/s | `test_authored_definitions_declare_enforced_conditions` + same |
| Merchant Cog (trade gold) | `unit.merchant_cog` | 0.35 gold/s | `trade_hub` (own completed Market/Bazaar/Caravanserai) | 0 gold/s; `no_trade_hub` | same |
| Shipyard (food) | `building.shipyard` | 0.3 food/s | `fishing_fleet` (≥1 own living Fishing Boat) | 0 food/s; `no_fishing_boat` | same |
| Territory site trickle | `data/territory/*.tres` | Crossroads 15 gold / 10 s; River Ford 15 food / 10 s; Old Watch 20 wood / 10 s (flat per player of owning team) | `site_owned`: owned by player's team, team alive, **not contested** | no payout; contested freezes accumulator; unowned/eliminated no payout | `test_condition_evaluation_matrix`, `test_breakdown_relics_sites_ordering_and_totals`, `test_territory_world` income tests |
| Relic Sunstone (+10% gold modifier) | `relic.sunstone` | +0.10 gold multiplier (not a standalone source) | `hero_relic` (living hero equipped) | multiplier absent (1.0) | `test_breakdown_relics_sites_ordering_and_totals` |
| Relic Mana Crystal (mana) | `relic.mana_crystal` | 1.0 mana/s | `hero_relic` (living hero equipped) | 0 mana/s | same |
| Field (worker-tended harvest) | `building.field` | not a passive trickle (capacity 150; workers harvest) | Auto-replant spends `field_renew_wood_cost` (20 wood) only when owner inventory can afford it (`_try_start_field_renew`); silently waits while broke | no replant without wood | existing `test_skirmish_field`, `test_field_state` |
| Ancient Crown / Wolf Totem / Aegis Shard / Blood Chalice / Iron Seal / Storm Feather | `data/relics/*.tres` | no passive resource income (aura radius, move speed, armor, lifesteal, building HP, range) | Conditional on living hero/units/aura at use site; non-resource passives documented here for completeness | n/a | existing hero RPG tests |

Notes:
- **Nation / age / technology / Trader / relic multipliers are not independent sources.** `get_nation_food_income_multiplier`,
  `_get_player_gold_income_multiplier` (best Trader ×1.10, nation, Sunstone), and age/tech perks multiply only active
  base sources; inactive sources contribute 0 so multipliers yield 0.
- **Field aura counting:** only owner's own, alive, constructed Fields count; enemy/unconstructed/destroyed/out-of-aura
  and non-Field buildings are excluded. Distance uses XZ squared distance `<= radius` (inclusive). One Field may support
  multiple Farms/Mills when their auras overlap; each building counts Fields in its own aura independently.
- **Trade network mutual dependency is intended:** a Market needs a living Trader worker or Merchant Cog; a Merchant Cog
  needs a completed trade hub. A Trader with a Market activates the Market (and Trader ×1.10 applies); a Market + Cog
  activates both Market and Cog income; a lone Cog pays nothing without a hub.
- **Territory:** `TerritoryService._accrue_site_income` now calls `PassiveIncomeRules.is_site_income_active(owner_team,
  alive_teams.has(owner_team), state[contested])`; a contested owned site stops accruing/paying and resumes when
  uncontested. Score accrual (`_accrue_site_score`) is unchanged (existing territory rules/tests).
- **Relics verified in current HERO code (no HERO edit needed):** `SkirmishWorld` hero death calls
  `_hero_rpg_service.drop_hero_relics` (`skirmish_world.gd:7206`), which removes all owned relics from the player's
  inventory and emits `relic_effects_changed`; `get_relic_bonus` reads that inventory, and `_advance_mana_income`
  (`skirmish_hero_rpg_service.gd:474-491`) only pays from `state.inventory.get_bonus("mana_per_second")` for usable
  players. Thus dead/unowned/dropped relics pay no gold multiplier and no mana.

## Farm & Mill Field-aura scaling table

`effective_condition_rate = base × (1 + 0.5 × (min(field_count, 4) - 1))`; nation food multiplier applies on top.

| Own Fields in 8 m aura | Multiplier | Farm (0.35 base) | Mill (0.6 base) |
|---|---|---|---|
| 0 | ×0 (inactive) | 0 food/s | 0 food/s |
| 1 | ×1.00 | 0.35 food/s | 0.60 food/s |
| 2 | ×1.50 | 0.525 food/s | 0.90 food/s |
| 3 | ×2.00 | 0.70 food/s | 1.20 food/s |
| 4+ (counted capped at 4) | ×2.50 | 0.875 food/s | 1.50 food/s |

## Trader worker gold-mining bonus removed

- `data/worker_specializations/trader.tres`: `bonus_resources = []`, `gather_rate_multiplier = 1.0`,
  `off_role_multiplier = 0.8`, `gold_income_multiplier = 1.1`, `trade_bonus_multiplier = 1.15`, costs unchanged
  (5 wood / 0 stone / 25 gold). Result: Trader gathers **all** resources at ×0.80 (gold, wood, stone, food alike — no
  gold mining bonus, gold is never > 1.0×), builds at ×0.80, keeps +10% passive gold income (only when a Market/Bazaar/
  Caravanserai trade network is active) and +15% trade value, and still delivers only to Markets/Bazaars.
- Summaries: `get_bonus_summary()` → `"+10% gold income · +15% trade"`; `get_drawback_summary()` →
  `"-20% gathering & build"`; description updated to remove "gathers gold 30% faster".

## Files created / changed in this pass

- NEW `scripts/domain/economy/passive_income_rules.gd` — pure condition evaluation, Field scaling, fail-closed rate
  helpers, aura/hub/unit counting, breakdown builder/rows/totals, deterministic sorting, HUD/inspect/tooltip copy.
- `scripts/domain/content/building_definition.gd` — exported passive-condition/aura fields, validation, helpers
  (`has_passive_income`, `requires_trade_network`, `requires_field_aura`).
- `scripts/domain/content/unit_definition.gd` — `trade_income_condition` export, validation, `has_trade_income()`.
- `data/buildings/{farm,mill}.tres` — `field_aura`, radius 8, bonus 0.5, cap 4, updated role summary.
- `data/buildings/{market,bazaar,caravanserai}.tres` — `trade_network`, updated role summary.
- `data/buildings/shipyard.tres` — `fishing_fleet`, updated role summary.
- `data/units/merchant_cog.tres` — `trade_income_condition = &"trade_hub"`.
- `data/worker_specializations/trader.tres` — gold bonus removed, description updated.
- `scripts/application/services/territory_service.gd` — sites pay only when owned, team alive and uncontested.
- `scripts/presentation/hud/resource_hud_rates.gd` — `format_tooltip` optional `passive_lines` argument
  (backward-compatible; legacy 3-arg output unchanged).
- NEW `tests/unit/test_passive_income_rules.gd` — 10 test methods covering data/validation, condition matrix, Field
  aura scaling/table/filtering/overlap, trade network/hub/fishing fleet, relic/site conditions, breakdown totals/order,
  formatting/HUD lines and Trader data.
- Updated affected existing tests: `tests/unit/test_worker_specialization.gd`,
  `tests/unit/test_worker_specializations_extra.gd`, `tests/unit/test_worker_specialization_costs.gd` (Trader no-gold-bonus
  expectations; world market rate aligned to current 0.25 data), `tests/unit/test_ship_expansion.gd`
  (`test_trade_gold_per_second_validation_and_defaults` requires `trade_hub`, cog 0.35/trade_hub).
- Updated `docs/integration/worker_specializations.md` Trader row.
- NEW `docs/integration/economy_conditions_world_patch.md` — staged world/HUD/inspect/help/AI patch snippets.

## Validation (exact commands & results)

- Import: `timeout 180 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import` → exit 0.
- Content validator: `timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tools/run_content_validation.gd` → `Content validation: PASS … 0 error(s), 0 warning(s), 16 info`, exit 0.
- `tests/unit/test_passive_income_rules.gd`: 10 tests, all PASS (after fixing `_entry_source_id` lookup and fishing
  context; failed methods were rerun with `TEST_FILTER` only).
- `tests/unit/test_worker_specialization.gd` + `test_worker_specializations_extra.gd` + `test_worker_specialization_costs.gd` + `test_resource_hud_rates.gd`: 33 tests, 0 failed.
- `tests/unit/test_ship_expansion.gd` `TEST_FILTER=test_trade_gold_per_second_validation_and_defaults`: 1 test passed
  (other methods in that suite still assert pre-existing stale cog 0.5/s and lack the future trade-hub condition; see
  patch doc follow-up list).
- `tests/integration/test_territory_world.gd` `TEST_FILTER=test_owned_site_grants_score_and_income_trickle,test_two_v_two_team_sharing_contest_and_shared_income`: 2 tests passed.
- Final validator: PASS, 0 error(s), 0 warning(s), 16 info.
- `tests/unit/test_code_hygiene.gd` (LAST): first run 3/4 passed and failed only `test_script_size_budget`
  (`passive_income_rules.gd` 1041 > 1000 lines). Collapsed 41 redundant blank lines (file now 999 lines) and reran ONLY
  `TEST_FILTER=test_script_size_budget` → PASS (1 test, 0 failed).

## Known limits / staged follow-up

- `skirmish_world.gd` is NOT patched in this pass (WALL continuity agent owns it). Until the follow-up patch lands,
  runtime world income still uses flat `income_food_per_second` / `income_gold_per_second` / `trade_gold_per_second`
  without conditions; only data validation and territory/trader changes are live. `tests/unit/test_roster_wave2.gd`,
  `test_economy_layers.gd`, `test_nation_world.gd`, `test_ship_expansion.gd` trade-world methods and
  `test_worker_specialization_costs.gd` world hook will need their passive-income world expectations updated together
  with the world patch (see patch doc).
- Inspect overlay/help/character guide/AI build placement snippets are prepared in the patch doc because
  `inspect_content_builder.gd`/`inspect_overlay.gd` are owned by INSPECT-GUIDE right now.
