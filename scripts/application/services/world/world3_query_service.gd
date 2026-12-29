class_name World3QueryService
extends RefCounted
## Extracted behavior module for [SkirmishWorld] (query_service).
## Owns no state; all authoritative state stays on the world facade.

var _world: SkirmishWorld = null


func configure(world: SkirmishWorld) -> void:
	_world = world


func get_building_prerequisites(building_id: StringName) -> Array[StringName]:
	var definition: BuildingDefinition = _world.get_building_definition(building_id)
	if definition == null:
		return []
	return definition.get_prerequisites()


func get_missing_prerequisites(player_id: int, building_id: StringName) -> Array[StringName]:
	var missing: Array[StringName] = []
	var definition: BuildingDefinition = _world.get_building_definition(building_id)
	if definition == null:
		return missing
	for prerequisite_id: StringName in definition.prerequisite_buildings:
		if not _world._has_completed_building(player_id, prerequisite_id):
			missing.append(prerequisite_id)
	return missing


func has_building_prerequisites(player_id: int, building_id: StringName) -> bool:
	return get_missing_prerequisites(player_id, building_id).is_empty()


func get_building_role_summary(building_id: StringName) -> String:
	var definition: BuildingDefinition = _world.get_building_definition(building_id)
	return definition.role_summary if definition != null else ""


func can_build_building(player_id: int, building_id: StringName, include_cost: bool = true) -> Dictionary:
	var missing: Array[StringName] = []
	if not _world._is_match_live():
		return {"ok": false, "reason": &"match_over", "missing_prerequisites": missing}
	var definition: BuildingDefinition = _world.get_building_definition(building_id)
	if definition == null:
		return {"ok": false, "reason": &"unknown_building", "missing_prerequisites": missing}
	if not definition.buildable:
		return {"ok": false, "reason": &"not_buildable", "missing_prerequisites": missing}
	if not _world.is_building_unlocked(player_id, building_id):
		var lock_reason: StringName = _world._nation_lock_reason(player_id, building_id)
		return {
			"ok": false,
			"reason": lock_reason if lock_reason != &"" else &"age_locked",
			"missing_prerequisites": missing,
		}
	missing = get_missing_prerequisites(player_id, building_id)
	if not missing.is_empty():
		return {"ok": false, "reason": &"missing_prerequisite", "missing_prerequisites": missing}
	if include_cost:
		var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
		if inventory == null or not inventory.can_afford_cost(definition.get_cost()):
			return {"ok": false, "reason": &"not_enough_resources", "missing_prerequisites": missing}
	return {"ok": true, "reason": &"ok", "missing_prerequisites": missing}


func get_buildable_building_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for building_id: StringName in _world._building_definitions.keys():
		var definition: BuildingDefinition = _world._building_definitions[building_id] as BuildingDefinition
		if definition != null and definition.buildable:
			ids.append(building_id)
	return ids


func get_buildable_building_ids_for_player(player_id: int) -> Array[StringName]:
	var ids: Array[StringName] = []
	if not _world.is_active_player(player_id):
		return ids
	for building_id: StringName in get_buildable_building_ids():
		var owner_nation: NationDefinition = NationRegistry.get_item_owner_nation(building_id)
		if owner_nation == null or _world._player_owns_nation(player_id, owner_nation):
			ids.append(building_id)
	return ids


func get_trainable_unit_ids_for_player(player_id: int, trainer_building_id: StringName) -> Array[StringName]:
	var ids: Array[StringName] = []
	if not _world.is_active_player(player_id):
		return ids
	var definition: BuildingDefinition = _world.get_building_definition(trainer_building_id)
	if definition == null:
		return ids
	for unit_id: StringName in definition.trains:
		if _world.is_unit_unlocked(player_id, unit_id):
			ids.append(unit_id)
	return ids


func get_upgrade_target_definition(building_entity_id: int, target_id: StringName = &"") -> BuildingDefinition:
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	if building == null or building.definition == null:
		return null
	var wanted: StringName = target_id
	if wanted == &"":
		var options: Array[StringName] = building.definition.get_upgrade_target_ids()
		if options.is_empty():
			return null
		wanted = options[0]
	elif not building.definition.get_upgrade_target_ids().has(wanted):
		return null
	return _world.get_building_definition(wanted)


func get_upgrade_cost(building_entity_id: int, target_id: StringName = &"") -> Dictionary:
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	var target: BuildingDefinition = get_upgrade_target_definition(building_entity_id, target_id)
	if building == null or building.definition == null or target == null:
		return BuildingUpgradeRules.canonical_cost({})
	return BuildingUpgradeRules.get_upgrade_cost(building.definition, target, target.building_id)


func get_building_income_gold_per_second(building_id: StringName) -> float:
	var definition: BuildingDefinition = _world.get_building_definition(building_id)
	if definition == null:
		return 0.0
	return definition.income_gold_per_second


func get_building_income_food_per_second(building_id: StringName) -> float:
	var definition: BuildingDefinition = _world.get_building_definition(building_id)
	if definition == null:
		return 0.0
	return definition.income_food_per_second


func get_units_for_building(building_entity_id: int) -> Array[StringName]:
	var ids: Array[StringName] = []
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	if (
		building == null or building.definition == null
		or not building.is_alive() or not building.is_constructed()
	):
		return ids
	for unit_id: StringName in building.definition.trains:
		if _world.is_unit_unlocked(building.owner_player_id, unit_id):
			ids.append(unit_id)
	return ids


func get_upgrade_time(building_entity_id: int, target_id: StringName = &"") -> float:
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	var target: BuildingDefinition = get_upgrade_target_definition(building_entity_id, target_id)
	if building == null or building.definition == null or target == null:
		return 0.0
	return BuildingUpgradeRules.get_upgrade_time(building.definition, target, target.building_id)
