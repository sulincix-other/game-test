class_name World3NationTechService
extends RefCounted
## Extracted behavior module for [SkirmishWorld] (nation_tech_service).
## Owns no state; all authoritative state stays on the world facade.

var _world: SkirmishWorld = null
## NationDefinition instance_id -> validation result; definitions are immutable
## content resources, so validation only runs once per definition load.
var _assignable_cache: Dictionary = {}
## NationDefinition instance_id -> cached get_modifiers() payload (read-only).
var _modifier_cache: Dictionary = {}
var _neutral_modifiers: Dictionary = {}
## NationDefinition instance_id -> {gathered_kind -> gather multiplier}.
var _gather_multiplier_cache: Dictionary = {}


func configure(world: SkirmishWorld) -> void:
	_world = world
	_assignable_cache.clear()
	_modifier_cache.clear()
	_neutral_modifiers.clear()
	_gather_multiplier_cache.clear()


func set_player_nation(player_id: int, nation_id: StringName) -> bool:
	if not _world.is_active_player(player_id):
		return false
	var normalized: StringName = NationRegistry.normalize_choice(nation_id)
	if normalized == NationRegistry.RANDOM_CHOICE or String(normalized).is_empty():
		return false
	var definition: NationDefinition = NationRegistry.get_nation_definition(normalized)
	if not _is_assignable_nation(definition):
		return false
	_world._player_nations[player_id] = definition
	_world._nations_active = true
	_world._invalidate_passive_income()
	_world._visibility.mark_dirty()
	return true


func get_player_nation(player_id: int) -> NationDefinition:
	var assigned: NationDefinition = _world._player_nations.get(player_id) as NationDefinition
	if _is_assignable_nation(assigned):
		return assigned
	if player_id == SkirmishWorld.PLAYER_ID:
		return NationRegistry.get_nation_definition(NationRegistry.get_default_player_nation_id())
	if _world.is_active_player(player_id):
		return NationRegistry.get_nation_definition(NationRegistry.get_default_enemy_nation_id())
	return null


func get_player_nation_id(player_id: int) -> StringName:
	var definition: NationDefinition = get_player_nation(player_id)
	return definition.nation_id if definition != null else &""


## Read-only cached modifier payload for [param player_id] (shared internal
## dictionary; callers must not mutate it). Public get_nation_modifiers returns
## a defensive duplicate instead.
func _cached_nation_modifiers(player_id: int) -> Dictionary:
	var definition: NationDefinition = get_player_nation(player_id) if _world._nations_active else null
	if definition != null:
		var key: int = definition.get_instance_id()
		var cached: Variant = _modifier_cache.get(key)
		if cached is Dictionary:
			return cached as Dictionary
		var payload: Dictionary = definition.get_modifiers()
		_modifier_cache[key] = payload
		return payload
	if _neutral_modifiers.is_empty():
		for key: String in NationDefinition.MULTIPLIER_KEYS:
			_neutral_modifiers[key] = 1.0
		_neutral_modifiers["starting_resources"] = {}
	return _neutral_modifiers


func get_nation_modifiers(player_id: int) -> Dictionary:
	return _cached_nation_modifiers(player_id).duplicate(true)


func get_nation_unit_max_health(player_id: int, definition: UnitDefinition) -> float:
	if definition == null:
		return 0.0
	var modifiers: Dictionary = _cached_nation_modifiers(player_id)
	return maxf(definition.max_health * float(modifiers["unit_hp_multiplier"]), SkirmishTechBonuses.MIN_HEALTH)


func get_nation_unit_damage_multiplier(player_id: int, definition: UnitDefinition) -> float:
	if definition == null:
		return 1.0
	var modifiers: Dictionary = _cached_nation_modifiers(player_id)
	match _unit_damage_role(definition):
		&"ranged":
			return float(modifiers["ranged_damage_multiplier"])
		&"melee":
			return float(modifiers["melee_damage_multiplier"])
	return 1.0


func get_nation_unit_speed_multiplier(player_id: int, definition: UnitDefinition) -> float:
	if definition == null:
		return 1.0
	var modifiers: Dictionary = _cached_nation_modifiers(player_id)
	var multiplier: float = float(modifiers["unit_speed_multiplier"])
	if definition.role == &"cavalry":
		multiplier *= float(modifiers["cavalry_speed_multiplier"])
	return multiplier


func get_nation_gather_multiplier(player_id: int, gathered_kind: StringName) -> float:
	var definition: NationDefinition = get_player_nation(player_id) if _world._nations_active else null
	if definition == null:
		return 1.0
	var cache_key: int = definition.get_instance_id()
	var cached_variant: Variant = _gather_multiplier_cache.get(cache_key)
	var per_nation: Dictionary
	if cached_variant is Dictionary:
		per_nation = cached_variant as Dictionary
	else:
		per_nation = {}
		_gather_multiplier_cache[cache_key] = per_nation
	var cached: Variant = per_nation.get(gathered_kind)
	if cached != null:
		return float(cached)
	# Food-yield nodes report raw kinds (berry/sheep/deer/boar/fish); normalize
	# them (plus "meat") to the food axis so food_gather_multiplier applies.
	var normalized: StringName = StringName(HarvestState.get_deposit_kind(gathered_kind))
	if gathered_kind == &"meat":
		normalized = &"food"
	var multiplier: float = definition.get_gather_multiplier(normalized)
	per_nation[gathered_kind] = multiplier
	per_nation[normalized] = multiplier
	return multiplier


func get_nation_gold_income_multiplier(player_id: int) -> float:
	return float(_cached_nation_modifiers(player_id)["gold_income_multiplier"])


func get_nation_food_income_multiplier(player_id: int) -> float:
	return float(_cached_nation_modifiers(player_id)["food_income_multiplier"])


func get_nation_research_speed_multiplier(player_id: int) -> float:
	return float(_cached_nation_modifiers(player_id)["research_speed_multiplier"])


func get_nation_building_hp_multiplier(player_id: int) -> float:
	return float(_cached_nation_modifiers(player_id)["building_hp_multiplier"])


func _is_assignable_nation(definition: NationDefinition) -> bool:
	if definition == null:
		return false
	var key: int = definition.get_instance_id()
	var cached: Variant = _assignable_cache.get(key)
	if cached != null:
		return bool(cached)
	var valid: bool = definition.validate().is_empty()
	_assignable_cache[key] = valid
	return valid


func _ensure_player_nations() -> void:
	_world._invalidate_passive_income()
	for player_id: int in _world._active_player_ids:
		if _is_assignable_nation(_world._player_nations.get(player_id) as NationDefinition):
			continue
		var default_id: StringName = (
			NationRegistry.get_default_player_nation_id()
			if player_id == SkirmishWorld.PLAYER_ID
			else NationRegistry.get_default_enemy_nation_id()
		)
		_world._player_nations[player_id] = NationRegistry.get_nation_definition(default_id)


func _player_owns_nation(player_id: int, nation: NationDefinition) -> bool:
	if nation == null or not _world.is_active_player(player_id):
		return false
	return get_player_nation_id(player_id) == nation.nation_id


func _nation_lock_reason(player_id: int, item_id: StringName) -> StringName:
	var owner_nation: NationDefinition = NationRegistry.get_item_owner_nation(item_id)
	if owner_nation == null or _player_owns_nation(player_id, owner_nation):
		return &""
	return &"nation_locked"


func _unit_damage_role(definition: UnitDefinition) -> StringName:
	if definition == null:
		return &""
	match definition.role:
		&"ranged":
			return &"ranged"
		&"infantry", &"cavalry", &"support":
			return &"melee"
		&"naval":
			return &"ranged" if definition.attack_range > 3.0 else &"melee"
	return &""


func _resolve_unit_stats_for(player_id: int, definition: UnitDefinition) -> Dictionary:
	var stats: Dictionary = SkirmishTechBonuses.resolve_unit_stats(definition, get_effects(player_id))
	if definition == null:
		return stats
	var modifiers: Dictionary = _cached_nation_modifiers(player_id)
	stats["max_health"] = maxf(
		float(stats.get("max_health", 0.0)) * float(modifiers["unit_hp_multiplier"]),
		SkirmishTechBonuses.MIN_HEALTH
	)
	var speed_multiplier: float = float(modifiers["unit_speed_multiplier"])
	if definition.role == &"cavalry":
		speed_multiplier *= float(modifiers["cavalry_speed_multiplier"])
	stats["move_speed"] = float(stats.get("move_speed", 0.0)) * speed_multiplier
	return stats


func _resolve_building_stats_for(player_id: int, definition: BuildingDefinition) -> Dictionary:
	var stats: Dictionary = SkirmishTechBonuses.resolve_building_stats(definition, get_effects(player_id))
	if definition == null:
		return stats
	var relic_building_multiplier: float = 1.0
	if _world._hero_rpg_service != null and _world._hero_rpg_service.has_player(player_id):
		relic_building_multiplier = _world._hero_rpg_service.get_relic_multiplier(player_id, "building_health_multiplier")
	stats["max_health"] = maxf(
		float(stats.get("max_health", 0.0)) * get_nation_building_hp_multiplier(player_id) * relic_building_multiplier,
		SkirmishTechBonuses.MIN_HEALTH
	)
	return stats


func _on_research_started(player_id: int, tech_id: StringName) -> void:
	_world.research_started.emit(player_id, tech_id)
	var definition: TechnologyDefinition = get_technology_definition(tech_id)
	if definition != null:
		_world._emit_feedback(player_id, "Researching %s." % definition.display_name, false)


func _on_research_completed(player_id: int, tech_id: StringName) -> void:
	_world._research_paid_costs.erase(player_id)
	refresh_player_effects(player_id)
	_world.research_completed.emit(player_id, tech_id)
	var definition: TechnologyDefinition = get_technology_definition(tech_id)
	if definition != null:
		_world._emit_feedback(player_id, "%s research complete." % definition.display_name, false)


func _on_age_advance_started(player_id: int, target_age_id: StringName) -> void:
	_world.age_advance_started.emit(player_id, target_age_id)
	var target: AgeDefinition = SkirmishContentRegistry.get_age_definition(target_age_id)
	if target != null:
		_world._emit_feedback(player_id, "Advancing to %s." % target.display_name, false)


func _on_age_advanced(player_id: int, previous_age_id: StringName, new_age_id: StringName) -> void:
	refresh_player_effects(player_id)
	_world.age_advanced.emit(player_id, previous_age_id, new_age_id)
	var new_age: AgeDefinition = SkirmishContentRegistry.get_age_definition(new_age_id)
	if new_age != null:
		_world._emit_feedback(player_id, "%s reached!" % new_age.display_name, false)
	_world._emit_population_changed(player_id)


func refresh_player_effects(player_id: int) -> void:
	_world._invalidate_passive_income()
	_world._visibility.mark_dirty()
	var effects: Dictionary = get_effects(player_id)
	var gather_multiplier: float = SkirmishTechBonuses.get_multiplier(effects, "gather_rate_multiplier")
	var build_multiplier: float = SkirmishTechBonuses.get_multiplier(effects, "build_speed_multiplier")
	for unit: SkirmishUnitEntity in _world._unit_entities:
		if unit.owner_player_id != player_id or not unit.is_alive() or unit.definition == null:
			continue
		unit.apply_resolved_stats(_resolve_unit_stats_for(player_id, unit.definition))
		unit.set_economy_multipliers(gather_multiplier, build_multiplier)
	for building: BuildingEntity in _world._building_entities:
		if building.owner_player_id != player_id or not building.is_alive() or building.definition == null:
			continue
		var building_stats: Dictionary = _resolve_building_stats_for(player_id, building.definition)
		building.apply_resolved_stats(building_stats)


func get_age_service() -> AgeService:
	return _world._age_service


func get_technology_service() -> TechnologyService:
	return _world._technology_service


func get_technology_definition(tech_id: StringName) -> TechnologyDefinition:
	return _world._technology_definitions.get(tech_id) as TechnologyDefinition


func get_technology_ids() -> Array[StringName]:
	return SkirmishContentRegistry.get_technology_ids()


func get_technologies_for_building(building_id: StringName) -> Array[StringName]:
	var result: Array[StringName] = []
	if String(building_id).strip_edges().is_empty():
		return result
	# Tiered buildings (Veteran/Elite Barracks, Archery Range, Stable) host the
	# same technologies as their base family building.
	var family_ids: Array[StringName] = SkirmishContentRegistry.get_building_family_ids(building_id)
	if family_ids.is_empty():
		family_ids.append(building_id)
	for tech_id: StringName in get_technology_ids():
		var definition: TechnologyDefinition = get_technology_definition(tech_id)
		if definition != null and family_ids.has(definition.required_building):
			result.append(tech_id)
	result.sort_custom(func(a: StringName, b: StringName) -> bool:
		var age_a: AgeDefinition = get_unlocking_age_definition(a)
		var age_b: AgeDefinition = get_unlocking_age_definition(b)
		var order_a: int = age_a.order if age_a != null else 999999
		var order_b: int = age_b.order if age_b != null else 999999
		if order_a != order_b:
			return order_a < order_b
		var tier_a: int = int((get_technology_definition(a) as TechnologyDefinition).tier)
		var tier_b: int = int((get_technology_definition(b) as TechnologyDefinition).tier)
		if tier_a != tier_b:
			return tier_a < tier_b
		return String(a) < String(b)
	)
	return result


func get_technology_host_building_id(tech_id: StringName) -> StringName:
	var definition: TechnologyDefinition = get_technology_definition(tech_id)
	if definition == null:
		return &""
	return definition.required_building


func get_effects(player_id: int) -> Dictionary:
	var tech_effects: Dictionary = {}
	if _world._technology_service != null:
		tech_effects = _world._technology_service.get_effects(player_id)
	var age_perks: Dictionary = {}
	if _world._age_service != null:
		age_perks = _world._age_service.get_perk_effects(player_id)
	return SkirmishTechBonuses.combine_effects(tech_effects, age_perks)


func get_researched_technologies(player_id: int) -> Array[StringName]:
	if _world._technology_service == null:
		return []
	return _world._technology_service.get_researched(player_id)


func get_active_research(player_id: int) -> StringName:
	if _world._technology_service == null:
		return &""
	return _world._technology_service.get_active_research(player_id)


func get_research_progress(player_id: int) -> float:
	if _world._technology_service == null:
		return 0.0
	return _world._technology_service.get_active_progress(player_id)


func get_research_remaining(player_id: int) -> float:
	if _world._technology_service == null:
		return 0.0
	return _world._technology_service.get_active_remaining(player_id)


func get_available_research_ids(player_id: int) -> Array[StringName]:
	var available: Array[StringName] = []
	if _world._technology_service == null or _world._technology_service.get_technology_tree() == null:
		return available
	var tree: TechnologyTree = _world._technology_service.get_technology_tree()
	var candidates: Array[StringName] = tree.get_available_ids(
		get_researched_technologies(player_id), _completed_building_ids(player_id)
	)
	for tech_id: StringName in candidates:
		if is_technology_unlocked(player_id, tech_id):
			available.append(tech_id)
	return available


func get_current_age(player_id: int) -> StringName:
	if _world._age_service == null:
		return &""
	return _world._age_service.get_current_age(player_id)


func get_current_age_definition(player_id: int) -> AgeDefinition:
	if _world._age_service == null:
		return null
	return _world._age_service.get_current_age_definition(player_id)


func get_next_age_definition(player_id: int) -> AgeDefinition:
	if _world._age_service == null:
		return null
	return _world._age_service.get_next_age_definition(player_id)


func get_age_host_building_id(player_id: int) -> StringName:
	var next_definition: AgeDefinition = get_next_age_definition(player_id)
	if next_definition == null:
		return &""
	return next_definition.host_building_id


func is_advancing_age(player_id: int) -> bool:
	return _world._age_service != null and _world._age_service.is_advancing(player_id)


func get_age_advance_progress(player_id: int) -> float:
	if _world._age_service == null:
		return 0.0
	return _world._age_service.get_advance_progress(player_id)


func get_age_advance_remaining(player_id: int) -> float:
	if _world._age_service == null:
		return 0.0
	return _world._age_service.get_advance_remaining(player_id)


func get_age_advance_cost(player_id: int) -> Dictionary:
	var next_definition: AgeDefinition = get_next_age_definition(player_id)
	if next_definition == null:
		return {"wood": 0, "stone": 0, "gold": 0}
	return next_definition.get_advance_cost()


func get_age_perk_effects(player_id: int) -> Dictionary:
	if _world._age_service == null:
		return SkirmishTechBonuses.combine_effects({}, {})
	return _world._age_service.get_perk_effects(player_id)


func get_age_population_bonus(player_id: int) -> int:
	if _world._age_service == null:
		return 0
	return _world._age_service.get_population_bonus(player_id)


func get_unlocked_unit_ids(player_id: int) -> Array[StringName]:
	return _unlocked_list(player_id, "units")


func get_unlocked_building_ids(player_id: int) -> Array[StringName]:
	return _unlocked_list(player_id, "buildings")


func get_unlocked_technology_ids(player_id: int) -> Array[StringName]:
	return _unlocked_list(player_id, "technologies")


func is_unit_unlocked(player_id: int, unit_id: StringName) -> bool:
	return _is_unlocked_item(player_id, unit_id, "units")


func is_building_unlocked(player_id: int, building_id: StringName) -> bool:
	return _is_unlocked_item(player_id, building_id, "buildings")


func is_technology_unlocked(player_id: int, tech_id: StringName) -> bool:
	return _is_unlocked_item(player_id, tech_id, "technologies")


func get_unlocking_age_definition(item_id: StringName) -> AgeDefinition:
	return SkirmishContentRegistry.get_unlocking_age_definition(item_id)


func _unlocked_list(player_id: int, key: String) -> Array[StringName]:
	var result: Array[StringName] = []
	if _world._age_service == null:
		return result
	var current_order: int = _world._age_service.get_current_age_order(player_id)
	var nation: NationDefinition = get_player_nation(player_id) if _world._nations_active else null
	var nation_id: StringName = nation.nation_id if nation != null else &""
	var cache_key: String = "%d|%s|%d|%d|%s" % [
		player_id, key, current_order, 1 if _world._nations_active else 0, String(nation_id)
	]
	var cached: Variant = _world._unlocked_list_cache.get(cache_key)
	if cached is Array:
		return cached as Array[StringName]
	var unlocked: Dictionary = SkirmishContentRegistry.get_unlocked_ids_up_to(current_order)
	var source: Array = unlocked.get(key, []) as Array
	for item: Variant in source:
		result.append(StringName(item))
	# Shared content is always included above; once nations are assigned, add
	# this player's own nation uniques whose unlock age order is at or below the
	# current age. Other nations' uniques are never added (_nation_lock_reason).
	if _world._nations_active and nation != null and (key == "units" or key == "buildings"):
		var unique_ids: Array[StringName] = nation.unique_units if key == "units" else nation.unique_buildings
		for item_id: StringName in unique_ids:
			if result.has(item_id):
				continue
			var unlock_age: AgeDefinition = SkirmishContentRegistry.get_unlocking_age_definition(item_id)
			if unlock_age != null and unlock_age.order <= current_order:
				result.append(item_id)
	_world._unlocked_list_cache[cache_key] = result
	return result


func _is_unlocked_item(player_id: int, item_id: StringName, key: String) -> bool:
	if String(item_id).strip_edges().is_empty():
		return false
	return _unlocked_list(player_id, key).has(item_id)


func _completed_building_ids(player_id: int) -> Array[StringName]:
	var ids: Array[StringName] = []
	for building: BuildingEntity in _world.get_buildings(player_id):
		if building.is_constructed() and building.definition != null:
			for family_id: StringName in SkirmishContentRegistry.get_building_family_ids(building.definition.building_id):
				if not ids.has(family_id):
					ids.append(family_id)
			if not ids.has(building.definition.building_id):
				ids.append(building.definition.building_id)
	return ids


func _has_completed_building(player_id: int, building_id: StringName) -> bool:
	if String(building_id).strip_edges().is_empty():
		return true
	var family: Array[StringName] = SkirmishContentRegistry.get_building_family_ids(building_id)
	if family.is_empty():
		family.append(building_id)
	for building: BuildingEntity in _world._building_entities:
		if (
			building != null and is_instance_valid(building)
			and building.owner_player_id == player_id
			and building.is_alive() and building.is_constructed()
			and building.definition != null
			and family.has(building.definition.building_id)
		):
			return true
	return false


func can_research(player_id: int, tech_id: StringName) -> Dictionary:
	if not _world.is_active_player(player_id):
		return {"ok": false, "reason": &"not_owner"}
	if not _world._is_match_live():
		return {"ok": false, "reason": &"match_over"}
	var definition: TechnologyDefinition = get_technology_definition(tech_id)
	if definition == null:
		return {"ok": false, "reason": &"unknown_tech"}
	if not is_technology_unlocked(player_id, tech_id):
		return {"ok": false, "reason": &"age_locked"}
	var service_check: Dictionary = _world._technology_service.can_start_research(
		player_id, tech_id, _completed_building_ids(player_id)
	)
	if not bool(service_check.get("ok", false)):
		return {
			"ok": false,
			"reason": StringName(service_check.get("reason", &"unknown_tech")),
		}
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	if inventory == null or not inventory.can_afford_cost(definition.get_cost()):
		return {"ok": false, "reason": &"not_enough_resources"}
	return {"ok": true, "reason": &"ok"}


func request_research(player_id: int, tech_id: StringName) -> Dictionary:
	var validation: Dictionary = can_research(player_id, tech_id)
	if not bool(validation["ok"]):
		var reason: StringName = validation["reason"] as StringName
		_world._emit_feedback(player_id, _world._research_error_message(reason, tech_id), true)
		return {"ok": false, "reason": reason}
	var definition: TechnologyDefinition = get_technology_definition(tech_id)
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	var research_cost: Dictionary = _world._cost_snapshot(definition.get_cost()) if definition != null else {}
	if definition == null or inventory == null or not inventory.spend_cost(research_cost):
		return {"ok": false, "reason": &"not_enough_resources"}
	var start_result: Dictionary = _world._technology_service.start_research(
		player_id, tech_id, _completed_building_ids(player_id)
	)
	if not bool(start_result.get("ok", false)):
		inventory.refund_cost(research_cost)
		return {"ok": false, "reason": StringName(start_result.get("reason", &"unknown_tech"))}
	_world._research_paid_costs[player_id] = {"tech_id": tech_id, "cost": research_cost.duplicate(true)}
	return {"ok": true, "reason": &"ok"}


func can_advance_age(player_id: int) -> Dictionary:
	if not _world.is_active_player(player_id):
		return {"ok": false, "reason": &"not_owner"}
	if not _world._is_match_live():
		return {"ok": false, "reason": &"match_over"}
	var completed_buildings: Array[StringName] = _completed_building_ids(player_id)
	var service_check: Dictionary = _world._age_service.can_start_advance(
		player_id, completed_buildings
	)
	if not bool(service_check.get("ok", false)):
		return {
			"ok": false,
			"reason": StringName(service_check.get("reason", &"max_age")),
		}
	var next_definition: AgeDefinition = get_next_age_definition(player_id)
	if next_definition == null:
		return {"ok": false, "reason": &"max_age"}
	var host_building_id: StringName = next_definition.host_building_id
	if (
		not String(host_building_id).strip_edges().is_empty()
		and not completed_buildings.has(host_building_id)
	):
		return {"ok": false, "reason": &"missing_building"}
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	if inventory == null or not inventory.can_afford_cost(next_definition.get_advance_cost()):
		return {"ok": false, "reason": &"not_enough_resources"}
	return {"ok": true, "reason": &"ok"}


func request_advance_age(player_id: int) -> Dictionary:
	var validation: Dictionary = can_advance_age(player_id)
	if not bool(validation["ok"]):
		var reason: StringName = validation["reason"] as StringName
		_world._emit_feedback(player_id, _world._age_error_message(reason, player_id), true)
		return {"ok": false, "reason": reason}
	var next_definition: AgeDefinition = get_next_age_definition(player_id)
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	if next_definition == null or inventory == null or not inventory.spend_cost(next_definition.get_advance_cost()):
		return {"ok": false, "reason": &"not_enough_resources"}
	var start_result: Dictionary = _world._age_service.start_advance(
		player_id, _completed_building_ids(player_id)
	)
	if not bool(start_result.get("ok", false)):
		inventory.refund_cost(next_definition.get_advance_cost())
		return {"ok": false, "reason": StringName(start_result.get("reason", &"max_age"))}
	return {"ok": true, "reason": &"ok"}


func get_age_advance_block_reason(player_id: int) -> StringName:
	return StringName(can_advance_age(player_id).get("reason", &"ok"))
