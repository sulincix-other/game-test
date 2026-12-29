class_name World3EconomyService
extends RefCounted
## Extracted behavior module for [SkirmishWorld] (economy_service).
## Owns no state; all authoritative state stays on the world facade.

var _world: SkirmishWorld = null


func configure(world: SkirmishWorld) -> void:
	_world = world


func get_player_resources(player_id: int) -> Dictionary:
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	if inventory == null:
		return {"wood": 0, "stone": 0, "gold": 0, "food": 0}
	_world._flush_income(player_id)
	return inventory.get_snapshot()


func get_player_extended_resources(player_id: int) -> Dictionary:
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	if inventory == null:
		return {"wood": 0, "stone": 0, "gold": 0, "food": 0, "iron": 0, "mana": 0}
	_world._flush_income(player_id)
	return inventory.get_extended_snapshot()


func get_player_iron(player_id: int) -> int:
	return int(get_player_extended_resources(player_id).get("iron", 0))


func get_player_mana(player_id: int) -> int:
	return int(get_player_extended_resources(player_id).get("mana", 0))


func get_economy_layers(player_id: int) -> Dictionary:
	var resources: Dictionary = get_player_extended_resources(player_id)
	var population: Dictionary = get_population(player_id)
	return {
		"resources": resources,
		"population": {"used": int(population["used"]), "cap": int(population["cap"])},
		"income": {
			"gold_per_second": get_player_gold_income_per_second(player_id),
			"food_per_second": get_player_food_income_per_second(player_id),
			"trade_gold_per_second": get_player_trade_gold_per_second(player_id),
		},
	}


func get_building_effective_food_income(building: BuildingEntity) -> float:
	return _get_effective_building_income(building, PassiveIncomeRules.RESOURCE_FOOD)


func get_building_effective_gold_income(building: BuildingEntity) -> float:
	return _get_effective_building_income(building, PassiveIncomeRules.RESOURCE_GOLD)


func get_farm_field_count(building: BuildingEntity) -> int:
	if building == null or building.definition == null:
		return 0
	if not building.is_alive() or not building.is_constructed():
		return 0
	var breakdown: Dictionary = _get_passive_income_breakdown_cached(building.owner_player_id)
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
	var breakdown: Dictionary = _get_passive_income_breakdown_cached(building.owner_player_id)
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


func get_passive_income_breakdown(player_id: int) -> Dictionary:
	return _get_passive_income_breakdown_cached(player_id)


func _get_passive_income_breakdown_cached(player_id: int) -> Dictionary:
	var cached_variant: Variant = _world._passive_income_cache.get(player_id)
	if cached_variant is Dictionary:
		var cached: Dictionary = cached_variant as Dictionary
		if int(cached.get("version", -1)) == _world._passive_income_version:
			return cached["breakdown"] as Dictionary
	var buildings_snapshot: Array[Dictionary] = []
	for building: BuildingEntity in _world.get_buildings(player_id):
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
	for unit: SkirmishUnitEntity in _world.get_units(player_id):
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
	var hero_unit: SkirmishUnitEntity = _world.get_hero_unit(player_id)
	if hero_unit != null and hero_unit.is_alive():
		hero_snapshot["alive"] = true
		var relic_view: Dictionary = _world.get_hero_relic(player_id)
		var equipped_raw: Variant = relic_view.get("equipped_relic_ids", [])
		var equipped_ids: Array[StringName] = []
		if equipped_raw is Array:
			for raw_id: Variant in equipped_raw as Array:
				equipped_ids.append(StringName(str(raw_id)))
		hero_snapshot["equipped_relic_ids"] = equipped_ids
	var sites_snapshot: Array[Dictionary] = []
	var player_team: int = _world.get_player_team(player_id)
	for raw_site: Variant in _world.get_capture_sites():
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
	if _world._hero_rpg_service != null:
		for relic_id: StringName in [&"relic.sunstone", &"relic.mana_crystal"]:
			var relic: RelicDefinition = _world._hero_rpg_service.get_relic_definition(relic_id)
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
		"food_income_multiplier": _world.get_nation_food_income_multiplier(player_id),
	}
	var breakdown: Dictionary = PassiveIncomeRules.build_player_breakdown(
		player_id, buildings_snapshot, units_snapshot, hero_snapshot,
		sites_snapshot, relic_specs, multipliers
	)
	_world._passive_income_cache[player_id] = {
		"version": _world._passive_income_version,
		"breakdown": breakdown,
	}
	return breakdown


func _is_team_alive_for_passive_income(team_id: int) -> bool:
	if team_id <= 0:
		return false
	for player_id: int in _world._active_player_ids:
		if _world.get_player_team(player_id) == team_id and not _world.is_player_eliminated(player_id):
			return true
	return false


func get_player_food_income_per_second(player_id: int) -> float:
	return float(_get_passive_income_breakdown_cached(player_id).get("food_per_second", 0.0))


func get_player_gold_income_per_second(player_id: int) -> float:
	return float(_get_passive_income_breakdown_cached(player_id).get("gold_per_second", 0.0))


func get_player_trade_gold_per_second(player_id: int) -> float:
	return float(_get_passive_income_breakdown_cached(player_id).get("trade_gold_per_second", 0.0))


func get_unit_trade_gold_per_second(definition: UnitDefinition) -> float:
	if definition == null or not is_finite(definition.trade_gold_per_second):
		return 0.0
	return maxf(definition.trade_gold_per_second, 0.0)


func _get_player_gold_income_multiplier(player_id: int) -> float:
	var best: float = 1.0
	for unit: SkirmishUnitEntity in _world.get_units(player_id):
		var definition: WorkerSpecializationDefinition = unit.get_specialization_definition()
		if definition == null:
			continue
		best = maxf(best, SkirmishTechBonuses.get_gold_income_multiplier(definition))
	# Sunstone (and any future gold-income relic) applies only while a living
	# hero carries it; hero death drops relics, and the live-hero check is an
	# explicit second guard for the HERO_RELIC passive condition.
	var relic_multiplier: float = 1.0
	if _world._hero_rpg_service != null and _world._hero_rpg_service.has_player(player_id) and _world.get_hero_unit(player_id) != null:
		relic_multiplier = _world._hero_rpg_service.get_relic_multiplier(player_id, "gold_income_multiplier")
	return best * _world.get_nation_gold_income_multiplier(player_id) * relic_multiplier


func get_population(player_id: int) -> Dictionary:
	var used: int = 0
	for unit: SkirmishUnitEntity in _world._unit_entities:
		if unit.owner_player_id == player_id and unit.is_alive() and unit.definition != null:
			used += unit.definition.population_cost
	var cap: int = 0
	for building: BuildingEntity in _world._building_entities:
		if (
			building.owner_player_id == player_id and building.is_alive()
			and building.is_constructed() and building.definition != null
		):
			cap += building.definition.population_bonus
	if _world._age_service != null:
		cap += _world._age_service.get_population_bonus(player_id)
	return {"used": used, "cap": cap}


func get_field_state(building_entity_id: int) -> Dictionary:
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	if building == null or not is_instance_valid(building) or not building.is_field():
		return {}
	var field_state: FieldState = building.get_field_state()
	if field_state == null:
		return {}
	var snapshot: Dictionary = field_state.get_snapshot()
	snapshot["entity_id"] = building.entity_id
	snapshot["player_id"] = building.owner_player_id
	return snapshot


func deposit_resource(player_id: int, kind: StringName, amount: int) -> void:
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	if inventory == null or amount <= 0:
		return
	inventory.add(kind, amount)


func deposit_gathered_resource(player_id: int, kind: StringName, amount: int) -> void:
	if amount <= 0:
		return
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	if inventory == null:
		return
	inventory.add(kind, amount)
	_world._record_resources_gathered(player_id, kind, amount)


func can_trader_deliver_to(building: BuildingEntity) -> bool:
	if building == null or not is_instance_valid(building):
		return false
	if not building.is_alive() or not building.is_constructed() or building.definition == null:
		return false
	return SkirmishWorld.TRADER_DROPOFF_BUILDING_IDS.has(building.definition.building_id)


func get_trader_dropoff_ids(player_id: int) -> Array[int]:
	var ids: Array[int] = []
	for building: BuildingEntity in _world.get_buildings(player_id):
		if can_trader_deliver_to(building):
			ids.append(building.entity_id)
	ids.sort()
	return ids


func notify_trader_missing_dropoff(player_id: int, worker_id: int = 0) -> void:
	var now: float = _world._world_sim_time
	var last: float = float(_world._trader_dropoff_feedback_times.get(player_id, -INF))
	if last > -INF and now - last < SkirmishWorld.TRADER_DROPOFF_FEEDBACK_INTERVAL_SECONDS:
		return
	_world._trader_dropoff_feedback_times[player_id] = now
	_world._emit_feedback(player_id, SkirmishWorld.TRADER_MISSING_DROPOFF_MESSAGE, true)


func deposit_trader_cargo(worker: SkirmishUnitEntity, building: BuildingEntity) -> Dictionary:
	var rejected: Dictionary = {
		"ok": false, "reason": &"trader_requires_market",
		"resource_kind": &"", "resource_amount": 0, "gold_amount": 0,
	}
	if (
		worker == null or not is_instance_valid(worker) or not worker.is_alive()
		or not worker.is_worker() or not worker.is_trader_worker()
	):
		rejected["reason"] = &"not_trader"
		return rejected
	if (
		building == null or not is_instance_valid(building) or not building.is_alive()
		or not building.is_constructed() or building.owner_player_id != worker.owner_player_id
		or not can_trader_deliver_to(building)
	):
		return rejected
	var kind: StringName = worker.get_carried_kind()
	var amount: int = worker.get_carried_amount()
	if amount <= 0 or kind == &"":
		rejected["reason"] = &"nothing_carried"
		return rejected
	if building.definition == null or not building.definition.accepts_dropoff(kind):
		rejected["reason"] = &"incompatible_cargo"
		return rejected
	var inventory: ResourceInventory = _world._economies.get(worker.owner_player_id) as ResourceInventory
	if inventory == null:
		rejected["reason"] = &"no_economy"
		return rejected
	var kept_kind: StringName = kind
	var kept_amount: int = 0
	var gold_added: int = 0
	if kind == ResourceInventory.GOLD:
		# Gold cargo stays gold 1:1: it is reported entirely as gold_amount so
		# resource_amount + gold_amount always equals the total banked value.
		kept_amount = 0
		gold_added = amount
		inventory.add(ResourceInventory.GOLD, gold_added)
		_world._record_resources_gathered(worker.owner_player_id, ResourceInventory.GOLD, gold_added)
	else:
		var gold_base: int = int(floor(float(amount) * 0.5))
		kept_amount = amount - gold_base
		var trade_bonus: float = 1.0
		var spec: WorkerSpecializationDefinition = worker.get_specialization_definition()
		if spec != null:
			trade_bonus = SkirmishTechBonuses.get_trade_bonus_multiplier(spec)
		gold_added = maxi(0, roundi(float(gold_base) * trade_bonus))
		if kept_amount > 0:
			inventory.add(kept_kind, kept_amount)
			_world._record_resources_gathered(worker.owner_player_id, kept_kind, kept_amount)
		if gold_added > 0:
			inventory.add(ResourceInventory.GOLD, gold_added)
			_world._record_resources_gathered(worker.owner_player_id, ResourceInventory.GOLD, gold_added)
	if gold_added > 0:
		_world.gold_changed.emit(worker.owner_player_id, inventory.get_amount(ResourceInventory.GOLD))
	worker.clear_carried()
	var building_name: String = building.get_display_name()
	if kind == ResourceInventory.GOLD:
		_world._emit_feedback(
			worker.owner_player_id,
			"Trader delivered %d gold at the %s." % [gold_added, building_name],
			false
		)
	elif gold_added > 0:
		_world._emit_feedback(
			worker.owner_player_id,
			"Trader delivered %d %s and %d gold at the %s." % [
				kept_amount, _world._resource_kind_label(kept_kind), gold_added, building_name,
			],
			false
		)
	else:
		_world._emit_feedback(
			worker.owner_player_id,
			"Trader delivered %d %s at the %s." % [
				kept_amount, _world._resource_kind_label(kept_kind), building_name,
			],
			false
		)
	_world.trader_cargo_deposited.emit(
		worker.owner_player_id, worker.entity_id, building.entity_id,
		kept_kind, kept_amount, gold_added
	)
	return {
		"ok": true, "reason": &"",
		"resource_kind": kept_kind, "resource_amount": kept_amount,
		"gold_amount": gold_added,
	}


func handle_field_depleted(building: BuildingEntity, _player_id: int) -> void:
	if building == null or not is_instance_valid(building):
		return
	if _world._entities.get(building.entity_id) != building:
		return
	if not building.is_alive() or not building.is_field():
		return
	var field_state: FieldState = building.get_field_state()
	if field_state == null or not field_state.is_depleted():
		return
	if _world._field_depletion_notified.has(building.entity_id):
		return
	_world._field_depletion_notified[building.entity_id] = true
	var owner_id: int = building.owner_player_id
	var cost: int = field_state.get_renew_wood_cost()
	building.apply_field_visual(field_state.get_state())
	_world.field_depleted.emit(building)
	EventBus.publish(&"field_depleted", {
		"building_id": building.definition.building_id,
		"entity_id": building.entity_id,
		"player_id": owner_id,
		"position": _world._ground_position(building.global_position),
		"capacity": field_state.get_capacity(),
		"renew_wood_cost": cost,
	})
	var inventory: ResourceInventory = _world._economies.get(owner_id) as ResourceInventory
	var affordable: bool = inventory != null and inventory.can_afford_cost({"wood": cost})
	if affordable:
		_world._emit_feedback(owner_id, "Field harvested clean. Replanting for %d wood" % cost, false)
	else:
		_world._emit_feedback(owner_id, "Field exhausted. Not enough wood to replant (needs %d wood)." % cost, true)
	_world._try_start_field_renew(building, field_state)
