extends RefCounted
## Shared multi-building selection card builder for local (SkirmishWorld +
## BuildingEntity) and network (NetworkHudWorld + NetworkHudEntity) HUDs.
## Presentation only; reads world/entity state and writes the selection context
## and grouped chips through the HUD public API.

const QUERIES: GDScript = preload("res://scripts/presentation/skirmish/match_presentation_queries.gd")
const MULTI_RULES: GDScript = preload("res://scripts/presentation/skirmish/hud_multi_building_rules.gd")


static func apply_local_card(
	hud: Object, world: Object, buildings: Array, local_player_id: int
) -> void:
	if hud == null:
		return
	var descriptors: Array[Dictionary] = []
	for raw: Variant in buildings:
		if raw == null or typeof(raw) != TYPE_OBJECT or not is_instance_valid(raw):
			continue
		descriptors.append(local_descriptor(world, raw, local_player_id))
	_apply_context(hud, descriptors, local_player_id)


static func local_descriptor(
	world: Object, entity: Variant, local_player_id: int
) -> Dictionary:
	var definition: Variant = QUERIES.entity_definition(entity)
	var building_id: StringName = &""
	if definition != null:
		building_id = StringName(str(definition.get("building_id")))
	var entity_id: int = int(entity.get("entity_id"))
	var display_name: String = str(entity.call("get_display_name")).strip_edges()
	if display_name.is_empty():
		display_name = QUERIES.building_display_name(world, building_id)
	var constructed: bool = bool(entity.call("is_constructed"))
	var progress: float = clampf(float(entity.call("get_construction_progress")), 0.0, 1.0)
	var trains_raw: Variant = definition.get("trains") if definition != null else null
	var has_trains: bool = trains_raw is Array and not (trains_raw as Array).is_empty()
	var techs_raw: Variant = QUERIES.world_call(
		world, &"get_technologies_for_building", [building_id]
	)
	var has_techs: bool = techs_raw is Array and not (techs_raw as Array).is_empty()
	var has_upgrade_query: bool = (
		world != null and is_instance_valid(world) and world.has_method(&"get_upgrade_options")
	)
	var options_raw: Variant = QUERIES.world_call(
		world, &"get_upgrade_options", [entity_id, local_player_id]
	)
	var has_upgrades: bool = options_raw is Array and not (options_raw as Array).is_empty()
	if not has_upgrade_query:
		has_upgrades = definition != null and (
			str(definition.get("upgrades_to")).strip_edges() != ""
			or (definition.get("upgrade_options") is Array and not (definition.get("upgrade_options") as Array).is_empty())
		)
	var age_host: StringName = &"building.town_center"
	var age_raw: Variant = QUERIES.world_call(world, &"get_age_host_building_id", [local_player_id])
	if age_raw != null and str(age_raw) != "":
		age_host = StringName(str(age_raw))
	var is_age_host: bool = constructed and building_id != &"" and age_host == building_id
	var has_recall: bool = (
		constructed and building_id == &"building.town_center"
		and world != null and is_instance_valid(world) and world.has_method(&"can_recall_hero")
	)
	var garrison_host: bool = GarrisonCatalog.is_host(building_id)
	var economy: bool = MULTI_RULES.is_economy_definition(definition)
	var features: Array[String] = MULTI_RULES.features_for_descriptor(
		has_trains, has_techs, has_upgrades, is_age_host, has_recall,
		garrison_host, constructed
	)
	return {
		"entity_id": entity_id,
		"building_id": building_id,
		"display_name": display_name,
		"hp_current": float(entity.call("get_health")),
		"hp_max": float(entity.call("get_max_health")),
		"constructed": constructed,
		"build_progress": progress,
		"category": MULTI_RULES.category_for_building(has_trains, has_techs, has_upgrades, economy),
		"features": features,
	}


static func apply_network_card(
	hud: Object, world: Object, buildings: Array, local_slot: int
) -> void:
	if hud == null:
		return
	var descriptors: Array[Dictionary] = []
	for raw: Variant in buildings:
		if raw == null or typeof(raw) != TYPE_OBJECT or not is_instance_valid(raw):
			continue
		descriptors.append(network_descriptor(world, raw, local_slot))
	_apply_context(hud, descriptors, local_slot)


static func network_descriptor(
	world: Object, building: Variant, local_slot: int
) -> Dictionary:
	var definition: Variant = (
		building.call("get_definition") if building.has_method("get_definition") else null
	)
	var building_id: StringName = &""
	if definition != null:
		building_id = StringName(str(definition.get("building_id")))
	var entity_id: int = int(building.get("entity_id"))
	var display_name: String = str(building.call("get_display_name")).strip_edges()
	if display_name.is_empty() and building_id != &"":
		display_name = QUERIES.building_display_name(world, building_id)
	var constructed: bool = bool(building.call("is_constructed"))
	var progress: float = clampf(float(building.call("get_construction_progress")), 0.0, 1.0)
	var trains_raw: Variant = definition.get("trains") if definition != null else null
	var has_trains: bool = trains_raw is Array and not (trains_raw as Array).is_empty()
	var has_techs: bool = false
	if world != null and is_instance_valid(world) and world.has_method(&"get_technologies_for_building"):
		var techs_raw: Variant = world.call("get_technologies_for_building", building_id)
		has_techs = techs_raw is Array and not (techs_raw as Array).is_empty()
	var has_upgrades: bool = false
	if world != null and is_instance_valid(world) and world.has_method(&"get_upgrade_options"):
		var options_raw: Variant = world.call("get_upgrade_options", entity_id, local_slot)
		has_upgrades = options_raw is Array and not (options_raw as Array).is_empty()
	var age_host: StringName = &"building.town_center"
	if world != null and is_instance_valid(world) and world.has_method(&"get_age_host_building_id"):
		var age_raw: Variant = world.call("get_age_host_building_id", local_slot)
		if age_raw != null and str(age_raw) != "":
			age_host = StringName(str(age_raw))
	var is_age_host: bool = constructed and building_id != &"" and age_host == building_id
	var has_recall: bool = (
		constructed and building_id == &"building.town_center"
		and world != null and is_instance_valid(world) and world.has_method(&"can_recall_hero")
	)
	var garrison_host: bool = GarrisonCatalog.is_host(building_id)
	var economy: bool = MULTI_RULES.is_economy_definition(definition)
	var features: Array[String] = MULTI_RULES.features_for_descriptor(
		has_trains, has_techs, has_upgrades, is_age_host, has_recall,
		garrison_host, constructed
	)
	return {
		"entity_id": entity_id,
		"building_id": building_id,
		"display_name": display_name,
		"hp_current": float(building.call("get_health")),
		"hp_max": float(building.call("get_max_health")),
		"constructed": constructed,
		"build_progress": progress,
		"category": MULTI_RULES.category_for_building(has_trains, has_techs, has_upgrades, economy),
		"features": features,
	}


static func _apply_context(
	hud: Object, descriptors: Array[Dictionary], player_id: int
) -> void:
	if descriptors.is_empty():
		hud.set_selection_chips([], 0)
		hud.set_selection_context({"empty": true})
		return
	var built: Dictionary = MULTI_RULES.build_selection_context(descriptors, player_id)
	var context: Dictionary = built.get("context", {}) as Dictionary
	var chips: Array = built.get("chips", []) as Array
	if context.is_empty():
		hud.set_selection_chips([], 0)
		hud.set_selection_context({"empty": true})
		return
	hud.set_selection_chips(chips, int(built.get("overflow", 0)))
	hud.set_selection_context(context)
