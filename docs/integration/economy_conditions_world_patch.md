# Economy Conditions — World / UI / AI Patch Plan (apply after WALL frees `skirmish_world.gd`)

Prerequisite: `scripts/domain/economy/passive_income_rules.gd` (`PassiveIncomeRules`) is already in tree.
`skirmish_world.gd` must NOT be edited while the WALL continuity follow-up is active. Apply these exact snippets when
the world file is free, then add integration tests and update the listed stale world expectations.

## 1. `scripts/application/services/skirmish_world.gd`

### 1.1 Replace HUD/economy getters (currently lines ~2110-2265)

Keep `get_building_income_gold_per_second(building_id)` / `get_building_income_food_per_second(building_id)` returning
the **authored base** rates (UI/inspect show base + condition); add effective/breakdown APIs:

```gdscript
## Authored base income unchanged (0.0 for unknown buildings).
## Effective building rate after passive condition and Field-aura scaling, before
## nation/trader/relic player multipliers. 0.0 when inactive or unknown.
func get_building_effective_food_income(building: BuildingEntity) -> float:
	return _get_effective_building_income(building, PassiveIncomeRules.RESOURCE_FOOD)


func get_building_effective_gold_income(building: BuildingEntity) -> float:
	return _get_effective_building_income(building, PassiveIncomeRules.RESOURCE_GOLD)


## Number of own completed living Fields inside [param building]'s Field aura
## (0 when the building has no field_aura passive income or is not built/alive).
func get_farm_field_count(building: BuildingEntity) -> int:
	if building == null or building.definition == null:
		return 0
	if not building.is_alive() or not building.is_constructed():
		return 0
	var breakdown: Dictionary = get_passive_income_breakdown(building.owner_player_id)
	for raw_row: Variant in breakdown.get("rows", []) as Array:
		var row: Dictionary = raw_row as Dictionary
		if row.get("source_kind") != PassiveIncomeRules.SOURCE_KIND_BUILDING:
			continue
		if int(row.get("entity_id", 0)) != building.entity_id:
			continue
		if row.get("condition_kind") == PassiveIncomeRules.KIND_FIELD_AURA:
			return int(row.get("field_count", 0))
	return 0


func _get_effective_building_income(building: BuildingEntity, resource_kind: StringName) -> float:
	if building == null or building.definition == null:
		return 0.0
	if not building.is_alive() or not building.is_constructed():
		return 0.0
	var breakdown: Dictionary = get_passive_income_breakdown(building.owner_player_id)
	for raw_row: Variant in breakdown.get("rows", []) as Array:
		var row: Dictionary = raw_row as Dictionary
		if row.get("source_kind") != PassiveIncomeRules.SOURCE_KIND_BUILDING:
			continue
		if int(row.get("entity_id", 0)) != building.entity_id:
			continue
		if row.get("resource_kind") != resource_kind:
			continue
		return float(row.get("condition_rate", 0.0))
	return 0.0


## Full conditional passive-income breakdown for [param player_id]:
## {player_id, rows: Array[Dictionary], food_per_second, gold_per_second,
##  trade_gold_per_second, mana_per_second, site_wood_per_second,
##  site_gold_per_second, site_food_per_second, gold_income_multiplier,
##  food_income_multiplier, active_source_count, inactive_source_count}.
## Each row carries source_kind, entity_id, source_id, name, resource_kind,
## base_rate, condition_rate, effective_rate, multiplier, player_multiplier,
## active, reason, condition_kind, condition_text, message, field_count,
## counted_fields, max_fields, aura_radius, field_bonus_per_extra.
## Totals equal the matching get_player_*_income_per_second() getters; site
## totals are raw per-second equivalents paid by TerritoryService every interval.
func get_passive_income_breakdown(player_id: int) -> Dictionary:
	var buildings_snapshot: Array[Dictionary] = []
	for building: BuildingEntity in get_buildings(player_id):
		if building == null or building.definition == null:
			continue
		buildings_snapshot.append({
			"entity_id": building.entity_id,
			"owner_id": building.owner_player_id,
			"position": Vector2(building.global_position.x, building.global_position.z),
			"constructed": building.is_constructed(),
			"alive": building.is_alive(),
			"definition": building.definition,
		})
	var units_snapshot: Array[Dictionary] = []
	for unit: SkirmishUnitEntity in get_units(player_id):
		if unit == null or unit.definition == null:
			continue
		units_snapshot.append({
			"entity_id": unit.entity_id,
			"owner_id": unit.owner_player_id,
			"alive": unit.is_alive(),
			"definition": unit.definition,
			"specialization_id": unit.get_specialization(),
		})
	var hero_snapshot: Dictionary = {"alive": false, "equipped_relic_ids": [] as Array[StringName]}
	var hero_unit: SkirmishUnitEntity = get_hero_unit(player_id)
	if hero_unit != null and hero_unit.is_alive():
		hero_snapshot["alive"] = true
		var relic_view: Dictionary = get_hero_relic(player_id)
		var equipped_raw: Variant = relic_view.get("equipped_relic_ids", [])
		var equipped_ids: Array[StringName] = []
		if equipped_raw is Array:
			for raw_id: Variant in equipped_raw as Array:
				equipped_ids.append(StringName(str(raw_id)))
		hero_snapshot["equipped_relic_ids"] = equipped_ids
	var sites_snapshot: Array[Dictionary] = []
	var player_team: int = get_player_team(player_id)
	for raw_site: Variant in get_capture_sites():
		if not (raw_site is Dictionary):
			continue
		var site: Dictionary = raw_site as Dictionary
		var site_def: CaptureSiteDefinition = site.get("definition") as CaptureSiteDefinition
		if site_def == null:
			continue
		var owner_team: int = int(site.get("owner_team", 0))
		sites_snapshot.append({
			"site_id": site.get("site_id", &""),
			"name": site_def.display_name,
			"owner_team": owner_team,
			"player_team": player_team,
			"owner_team_alive": _is_team_alive_for_passive_income(owner_team),
			"contested": bool(site.get("contested", false)),
			"definition": site_def,
		})
	var relic_specs: Array[Dictionary] = []
	for relic_id: StringName in [&"relic.sunstone", &"relic.mana_crystal"]:
		if _hero_rpg_service == null:
			break
		var relic: RelicDefinition = _hero_rpg_service.get_relic_definition(relic_id)
		if relic == null:
			continue
		var bonuses: Dictionary = relic.get_bonuses()
		if relic_id == &"relic.sunstone":
			relic_specs.append({
				"relic_id": relic_id, "display_name": relic.display_name,
				"resource_kind": PassiveIncomeRules.RESOURCE_GOLD, "base_rate": 0.0,
				"modifier_bonus": float(bonuses.get("gold_income_multiplier", 0.0)),
				"bonus_key": "gold_income_multiplier",
			})
		elif relic_id == &"relic.mana_crystal":
			relic_specs.append({
				"relic_id": relic_id, "display_name": relic.display_name,
				"resource_kind": PassiveIncomeRules.RESOURCE_MANA,
				"base_rate": float(bonuses.get("mana_per_second", 0.0)),
				"modifier_bonus": 0.0, "bonus_key": "mana_per_second",
			})
	var multipliers: Dictionary = {
		"gold_income_multiplier": _get_player_gold_income_multiplier(player_id),
		"food_income_multiplier": get_nation_food_income_multiplier(player_id),
	}
	return PassiveIncomeRules.build_player_breakdown(
		player_id, buildings_snapshot, units_snapshot, hero_snapshot,
		sites_snapshot, relic_specs, multipliers
	)


func _is_team_alive_for_passive_income(team_id: int) -> bool:
	if team_id <= 0:
		return false
	for player_id: int in _active_player_ids:
		if get_player_team(player_id) == team_id and not is_player_eliminated(player_id):
			return true
	return false


## Effective passive food income per second: sum of condition-active building
## food rates (Field aura included; 0 without an own Field in aura), scaled by
## the nation food income multiplier.
func get_player_food_income_per_second(player_id: int) -> float:
	return float(get_passive_income_breakdown(player_id).get("food_per_second", 0.0))


## Effective passive gold income per second from buildings: Market/Bazaar/
## Caravanserai pay only with an active trade network (own living Trader or
## Merchant Cog); scaled by the gold-income multiplier chain when active.
func get_player_gold_income_per_second(player_id: int) -> float:
	return float(get_passive_income_breakdown(player_id).get("gold_per_second", 0.0))


## Effective passive trade gold per second: Merchant Cog pays only with an own
## completed Market/Bazaar/Caravanserai trade hub; scaled by the same gold chain.
func get_player_trade_gold_per_second(player_id: int) -> float:
	return float(get_passive_income_breakdown(player_id).get("trade_gold_per_second", 0.0))
```

`get_unit_trade_gold_per_second(definition)` can stay as the authored base sanitizer;
`get_economy_layers` needs no API change (it calls the getters above). Update its doc comment to mention conditions.
`_get_player_gold_income_multiplier(player_id)` stays unchanged: best Trader × nation × Sunstone; Sunstone is dropped
with hero death so it only multiplies active gold sources.

### 1.2 Replace `_tick_income` (currently lines ~4528-4563)

Use the breakdown totals (already condition-filtered and multiplied) so ticking, getters and UI can never disagree:

```gdscript
func _tick_income(delta: float) -> void:
	if delta <= 0.0:
		return
	for player_id: int in _active_player_ids:
		var breakdown: Dictionary = get_passive_income_breakdown(player_id)
		var gold_rate: float = float(breakdown.get("gold_per_second", 0.0))
		if gold_rate > 0.0:
			var gold_total: float = float(_income_accumulators.get(player_id, 0.0)) + gold_rate * delta
			var gold_whole: int = int(floor(gold_total))
			if gold_whole > 0:
				_income_accumulators[player_id] = gold_total - float(gold_whole)
				var gold_inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
				if gold_inventory != null:
					gold_inventory.add(ResourceInventory.GOLD, gold_whole)
					_record_resources_gathered(player_id, ResourceInventory.GOLD, gold_whole)
			else:
				_income_accumulators[player_id] = gold_total
		var food_rate: float = float(breakdown.get("food_per_second", 0.0))
		if food_rate > 0.0:
			var food_total: float = float(_food_income_accumulators.get(player_id, 0.0)) + food_rate * delta
			var food_whole: int = int(floor(food_total))
			if food_whole > 0:
				_food_income_accumulators[player_id] = food_total - float(food_whole)
				var food_inventory: ResourceInventory = _economies.get(player_id) as ResourceInventory
				if food_inventory != null:
					food_inventory.add(ResourceInventory.FOOD, food_whole)
					_record_resources_gathered(player_id, ResourceInventory.FOOD, food_whole)
			else:
				_food_income_accumulators[player_id] = food_total
	_tick_trade_income(delta)
```

Notes: inactive sources leave accumulators untouched (no payout, fractional remainder preserved); `_tick_trade_income`
stays as-is because `get_player_trade_gold_per_second` now enforces the trade-hub condition; `_tick_fields` and relic
mana tick stay unchanged (Field replant already requires affordable wood; relic mana already drops with hero death).

## 2. Test updates required together with the world patch

World-dependent expectations that currently assume unconditional income (update when applying §1):
- `tests/unit/test_roster_wave2.gd`: Farm/Mill food tests need own completed Fields within 8 m (0 fields -> 0/s;
  1 field -> 0.35 / 0.6; two Farms stack only when each has a Field in aura); Shipyard test needs a living Fishing Boat
  (own); Market/Bazaar gold tests need a living Trader or Merchant Cog (and expected Market base 0.25, Bazaar 0.5).
- `tests/unit/test_economy_layers.gd` `test_world_income_layer_applies_trader_specialization_hook`: with a Market and
  no trade network gold is 0.0; after the Trader specializes, gold becomes 0.25 × 1.1 (data Market base is 0.25, not
  the stale 0.35 in that test).
- `tests/integration/test_nation_world.gd`: Market gold tests require a trade network (Trader/Cog); Mill food test
  requires own Fields in aura; Caravanserai gold test requires Trader/Cog; stale 0.35 Market base -> 0.25.
- `tests/unit/test_worker_specialization_costs.gd` `test_world_economy_hooks_combine_with_drawbacks`: before Trader
  gold is 0.0 (Market has no network); after Trader 0.25 × 1.1.
- `tests/unit/test_ship_expansion.gd` trade world tests: Merchant Cog needs an own completed Market/Bazaar/Caravanserai
  hub; cog base is 0.35 (tests currently expect stale 0.5); add a hub building in setup and assert 0/s without hub.
- `tests/unit/test_roster_expansion.gd` `test_market_passive_income_stops_and_stacks`: add a living Trader worker (or
  Cog + hub) to activate Market gold; verify inactive Market 0/s.
- NEW `tests/integration/test_passive_income_world.gd`: matrix through `SkirmishWorld`:
  - Farm 0 Fields -> 0; place 1 owned completed Field within 8 m -> 0.35; 2 -> 0.525; 3 -> 0.7; 4 -> 0.875; 5 -> 0.875
    cap; enemy/unconstructed/destroyed/out-of-aura Field excluded; Mill same with 0.6 base and its own aura; nation
    food multiplier applies on top (Dunescar 1.15) only when active.
  - Market/Bazaar/Caravanserai 0 gold without own living Trader or Cog; Trader specialized -> active × Trader/nation
    gold multiplier; dead Trader deactivates; Cog activates network and pays 0.35 only with own completed hub.
  - Shipyard 0 food without own living Fishing Boat; boat -> 0.3 × nation; dead/enemy boat -> 0.
  - Territory site owned/uncontested pays; contested pauses payout (accumulator frozen) and resumes; unowned/eliminated
    pays nothing.
  - Sunstone/Mana Crystal: alive hero equipped pays; dead/dropped hero (relic dropped) pays nothing; unequipped pays nothing.
  - `get_passive_income_breakdown(player).rows` totals equal `get_player_*_income_per_second`; `_tick_income` banks exactly
    the effective rates (no income while inactive).
- Staged docs: update `docs/integration/hero_rpg.md` relic row with the hero-alive condition; `territory_victory.md`
  already notes uncontested trickle in this repo pass.

## 3. UI / Inspect / Help snippets (avoid editing while INSPECT-GUIDE owns inspect files)

### 3.1 `scripts/presentation/ui/inspect_content_builder.gd` `_building_function_rows` (lines ~478-481)

Keep the main row value unchanged (`+0.35 food /s`) so existing inspect tests stay green; add the condition sentence
as the row detail (third argument):

```gdscript
	if definition.income_food_per_second > 0.0:
		rows.append(_row(
			"Passive income",
			"+%s food /s" % InspectContentFormat.fmt(definition.income_food_per_second),
			PassiveIncomeRules.describe_condition(definition.income_condition_kind, {
				"aura_radius": definition.income_field_aura_radius,
				"bonus_per_extra": definition.income_field_bonus_per_extra,
				"max_fields": definition.income_field_max_fields,
			})
		))
	if definition.income_gold_per_second > 0.0:
		rows.append(_row(
			"Passive income",
			"+%s gold /s" % InspectContentFormat.fmt(definition.income_gold_per_second),
			PassiveIncomeRules.describe_condition(definition.income_condition_kind)
		))
	if definition.requires_field_aura():
		var max_mult: float = 1.0 + definition.income_field_bonus_per_extra * float(maxi(definition.income_field_max_fields, 1) - 1)
		rows.append(_row(
			"Field aura",
			"%s m · +%d%% per extra Field (cap %d, max ×%s)" % [
				InspectContentFormat.fmt(definition.income_field_aura_radius),
				roundi(definition.income_field_bonus_per_extra * 100.0),
				definition.income_field_max_fields,
				PassiveIncomeRules.format_multiplier(max_mult),
			]
		))
```

Also for unit pages (`unit.merchant_cog` trade gold row if present): add detail
`PassiveIncomeRules.describe_condition(definition.trade_income_condition)` next to `trade_gold_per_second`.
Optional live-state detail: HUD already has `_world`; pass `state_text` showing active/inactive + current rate from
`_world.get_passive_income_breakdown(_local_player_id)` in `set_selection_context`/`inspect` target (`state_text`).

### 3.2 `scripts/presentation/ui/help_content_sections.gd` `_economy_building_rows` (lines ~163-188)

```gdscript
	var farm_condition: String = PassiveIncomeRules.describe_condition(
		farm.income_condition_kind if farm != null else PassiveIncomeRules.KIND_FIELD_AURA,
		{
			"aura_radius": farm.income_field_aura_radius if farm != null else PassiveIncomeRules.DEFAULT_FIELD_AURA_RADIUS,
			"bonus_per_extra": farm.income_field_bonus_per_extra if farm != null else PassiveIncomeRules.DEFAULT_FIELD_BONUS_PER_EXTRA,
			"max_fields": farm.income_field_max_fields if farm != null else PassiveIncomeRules.DEFAULT_FIELD_MAX_FIELDS,
		}
	)
```
Use `farm_condition` as the detail of the Farm row; change Market row detail to
`PassiveIncomeRules.describe_condition(market.income_condition_kind) + " " + market.role_summary`; Bazaar detail same
with bazaar condition; Merchant Cog row detail: `"Each living Merchant Cog adds %s gold per second only while you own a completed Market, Bazaar or Caravanserai. " % ... + PassiveIncomeRules.describe_condition(cog.trade_income_condition)`.
Add one card `"Passive income conditions"` inside `_section_economy()` listing:
- Farm & Mill — *needs ≥1 own completed Field within 8 m; 2 Fields ×1.5, 3 ×2.0, 4+ ×2.5; 0 Fields = 0 food/s.*
- Market / Bazaar / Caravanserai — *needs a living Trader worker or Merchant Cog.*
- Merchant Cog — *needs a completed Market, Bazaar or Caravanserai.*
- Shipyard — *needs a living Fishing Boat.*
- Captured sites — *pay only while owned by your team and not contested.*
- Sunstone / Mana Crystal — *work only while carried by a living hero (dropped on death).*

### 3.3 `scripts/presentation/skirmish/skirmish_hud.gd` resource tooltip (lines ~4024-4026 and ~4091-4093)

```gdscript
func _passive_tooltip_lines(kind: StringName) -> Array[String]:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_passive_income_breakdown"):
		return [] as Array[String]
	var breakdown: Variant = _world.call("get_passive_income_breakdown", _local_player_id)
	if not (breakdown is Dictionary):
		return [] as Array[String]
	return PassiveIncomeRules.format_hud_passive_lines(breakdown as Dictionary, kind)
```
Call `ResourceHudRates.format_tooltip(_hovered_resource_kind, rate, _worker_counts_cache, _passive_tooltip_lines(_hovered_resource_kind))`
and similarly `format_tooltip(kind, rate, _compute_worker_counts(), _passive_tooltip_lines(kind))` in
`get_resource_tooltip_text`. Existing 3-arg unit-test expectations remain valid when no passive lines are supplied.

## 4. AI patch (`scripts/ai/skirmish_ai_controller.gd`)

AI already builds one Field (plan + `_ai_wants_field_now`) and one/two Farms; with aura scaling + conditions it must
place Fields inside Farm/Mill auras, keep up to 4 Fields per Farm/Mill for food scaling, and secure a trade network
(living Trader) for its Market/Bazaar/Caravanserai gold. Shipyard food already needs a Fishing Boat, which AI trains
first from Dock/Shipyard (`_try_train_ships`), so no change there.

Constants near `FARM_BUILDING_ID` / `FIELD_BUILDING_ID` (~lines 103-105):

```gdscript
const TRADE_HUB_BUILDING_IDS: Array[StringName] = [
	&"building.market", &"building.bazaar", &"building.caravanserai",
]
const TRADER_SPECIALIZATION_ID: StringName = &"worker.trader"
const FARM_FIELD_AURA_MARGIN: float = 1.2
const AI_FIELDS_PER_FARM_GOAL: int = 4
```

Allow early Fields when a Farm/Mill needs one (`_ai_wants_field_now`, lines ~1209-1218):

```gdscript
func _ai_wants_field_now() -> bool:
	if _count_own_income_farms() > _count_own_fields_in_income_auras():
		var resources_now: Dictionary = _world.get_player_resources(_player_id)
		if int(resources_now.get("wood", 0)) >= 40:
			return true
	if not _is_post_outpost():
		return false
	if _world.get_researched_technologies(_player_id).is_empty():
		return false
	var resources: Dictionary = _world.get_player_resources(_player_id)
	var field_goal: int = mini(
		AI_FIELDS_PER_FARM_GOAL * maxi(_count_own_income_farms(), 1),
		AI_FIELDS_PER_FARM_GOAL * 2
	)
	if _count_own_buildings(FIELD_BUILDING_ID) >= field_goal:
		return false
	return int(resources.get("wood", 0)) >= 110
```

Helpers:

```gdscript
func _count_own_income_farms() -> int:
	return _count_own_buildings(FARM_BUILDING_ID) + _count_own_buildings(&"building.mill")


func _count_own_fields_in_income_auras() -> int:
	var fields: Array[Dictionary] = _own_field_snapshots()
	var count: int = 0
	for building: BuildingEntity in _world.get_buildings(_player_id):
		if building == null or not building.is_alive() or not building.is_constructed() or building.definition == null:
			continue
		if not building.definition.requires_field_aura():
			continue
		count += PassiveIncomeRules.count_aura_fields(
			_player_id, Vector2(building.global_position.x, building.global_position.z),
			building.definition.income_field_aura_radius, fields
		)
	return count


func _own_field_snapshots() -> Array[Dictionary]:
	var fields: Array[Dictionary] = []
	for building: BuildingEntity in _world.get_buildings(_player_id):
		if building == null or building.definition == null:
			continue
		if not building.definition.is_field() or not building.is_alive() or not building.is_constructed():
			continue
		fields.append({
			"owner_id": _player_id,
			"position": Vector2(building.global_position.x, building.global_position.z),
			"constructed": true, "alive": true, "definition": building.definition,
		})
	return fields
```

Placement (`_find_placement`, lines ~1927-1950): before the generic ring around the Town Center, place Fields inside
an existing Farm/Mill aura and place Farms/Mills inside an existing own Field aura:

```gdscript
	if building_id == FIELD_BUILDING_ID:
		var near_farm: BuildingEntity = _first_own_field_aura_building()
		if near_farm != null:
			var field_spot: Vector3 = _find_placement_in_aura(near_farm.global_position, definition, near_farm.definition.income_field_aura_radius)
			if is_finite(field_spot.x):
				return field_spot
	if definition.requires_field_aura():
		for field_building: BuildingEntity in _world.get_buildings(_player_id):
			if (
				field_building != null and field_building.is_alive() and field_building.is_constructed()
				and field_building.definition != null and field_building.definition.is_field()
			):
				var farm_spot: Vector3 = _find_placement_in_aura(
					field_building.global_position, definition, definition.income_field_aura_radius
				)
				if is_finite(farm_spot.x):
					return farm_spot
```

Helpers (ring search within aura radius minus footprint margin, full server placement validation via
`can_place_building`, deterministic angle order):

```gdscript
func _first_own_field_aura_building() -> BuildingEntity:
	for building: BuildingEntity in _world.get_buildings(_player_id):
		if (
			building != null and building.is_alive() and building.is_constructed()
			and building.definition != null and building.definition.requires_field_aura()
		):
			return building
	return null


func _find_placement_in_aura(anchor: Vector3, definition: BuildingDefinition, aura_radius: float) -> Vector3:
	var bounds: Rect2 = _world.get_bounds()
	var step_angle: float = TAU / 16.0
	for ring_distance: float in [3.0, 4.5, 6.0]:
		var max_distance: float = aura_radius - FARM_FIELD_AURA_MARGIN - definition.get_footprint_radius()
		if ring_distance > max_distance:
			continue
		for step: int in range(16):
			var angle: float = step_angle * float(step)
			var candidate := Vector3(
				anchor.x + cos(angle) * ring_distance, 0.0, anchor.z + sin(angle) * ring_distance
			)
			if not bounds.has_point(Vector2(candidate.x, candidate.z)):
				continue
			var check: Dictionary = _world.can_place_building(_player_id, String(definition.building_id), candidate, false)
			if bool(check.get("ok", false)):
				return candidate
	return Vector3(INF, 0.0, 0.0)
```

(Tune ring distances to the map/building footprints if needed; `3.0/4.5/6.0` keeps a 2.2 m building center well inside
an 8 m aura around a 2.2-3.3 m Field.) Also call `_try_build_early_farms()` / field plan so the first Field is started
immediately after the first Farm when `_ai_wants_field_now()` is true, before banking for the next age.

Trade network for AI gold (`_next_specialization_id`, lines ~1086-1098): after the core Miner/Farmer/Builder picks and
when the AI owns a completed trade hub but no living Trader/Cog, dedicate one extra worker as Trader:

```gdscript
	if _count_own_trade_hubs() > 0 and _count_own_traders() == 0 and _count_own_trade_cogs() == 0 \
			and (miner_count + farmer_count + builder_count) >= 4:
		return TRADER_SPECIALIZATION_ID
```
Add matching counters (`_count_own_trade_hubs` via `_world.get_buildings(_player_id)` + `TRADE_HUB_BUILDING_IDS`,
`_count_own_traders` via `_own_workers()` + `worker.get_specialization() == TRADER_SPECIALIZATION_ID`,
`_count_own_trade_cogs` via `_count_merchant_cogs()`); `_assign_worker_specializations` already handles the fee via
`_should_defer_specialization_fee` and generic request result, so no extra fee code is required. On water maps with a
Dock/Shipyard the existing Merchant Cog trainer also forms a trade network once a Market is built; the Trader fallback
covers landlocked maps. If a Market is built before either network piece, its gold is simply 0 until the network exists.
