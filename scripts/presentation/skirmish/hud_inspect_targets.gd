class_name HudInspectTargets
extends RefCounted
## Pure presentation resolver that turns a command-menu tile or the current
## selection context into the inspect overlay target dictionary.

static func resolve_for_tile(tile_id: String, tile: Dictionary, deps: Dictionary) -> Dictionary:
	var action: StringName = StringName(str(tile.get("action", &"")))
	var raw_meta: Variant = tile.get("meta", {})
	var meta: Dictionary = raw_meta as Dictionary if raw_meta is Dictionary else {}
	var base: Dictionary = {
		"tile_id": tile_id,
		"icon_key": StringName(str(tile.get("icon_key", &""))),
	}
	var state_text: String = str(tile.get("state_text", "")).strip_edges()
	if not state_text.is_empty():
		base["state_text"] = state_text
	if tile.has("state"):
		base["state"] = str(tile.get("state", ""))
	match action:
		&"build":
			var building_id: StringName = StringName(str(meta.get("building_id", tile.get("building_id", tile_id))))
			return _enrich_building(_with_kind(base, &"building", building_id), building_id, deps)
		&"train":
			return _unit_target(base, StringName(str(meta.get("unit_id", tile_id))), deps)
		&"research":
			return _with_kind(base, &"technology", StringName(str(meta.get("tech_id", tile_id))))
		&"age":
			var age_id: StringName = StringName(str(deps.get("next_age_id", &"")))
			if age_id == &"":
				age_id = StringName(str(deps.get("current_age_id", &"")))
			if age_id == &"" and tile_id.begins_with("age:"):
				age_id = StringName(tile_id.trim_prefix("age:"))
			if age_id == &"":
				return resolve_selection(deps)
			if StringName(str(deps.get("next_age_id", &""))) == &"" or not bool(deps.get("age_advance_visible", true)):
				base["final_age"] = true
			return _with_kind(base, &"age", age_id)
		&"upgrade":
			var target_building: StringName = StringName(str(meta.get("building_id", tile.get("building_id", tile.get("target_id", &"")))))
			if target_building == &"":
				var name_resolver: Callable = deps.get("building_id_for_display_name", Callable()) as Callable
				if name_resolver.is_valid():
					target_building = StringName(str(name_resolver.call(str(tile.get("name", "")))))
			var selected_info_raw: Variant = null
			var info_resolver: Callable = deps.get("selected_building_info", Callable()) as Callable
			if info_resolver.is_valid():
				selected_info_raw = info_resolver.call()
			var selected_info: Dictionary = selected_info_raw as Dictionary if selected_info_raw is Dictionary else {}
			var source_id: StringName = StringName(str(selected_info.get("building_id", &"")))
			if source_id != &"":
				base["upgrade_from_id"] = source_id
			var raw_upgrade_cost: Variant = tile.get("cost", {})
			if raw_upgrade_cost is Dictionary and not (raw_upgrade_cost as Dictionary).is_empty():
				base["cost_override"] = (raw_upgrade_cost as Dictionary).duplicate(true)
			if tile.has("time"):
				base["time"] = float(tile.get("time", 0.0))
			if target_building == &"":
				return resolve_selection(deps)
			var upgrade_target: Dictionary = _with_kind(base, &"building", target_building)
			return _enrich_building(
				upgrade_target, target_building, deps, int(selected_info.get("entity_id", 0))
			)
		&"hero_skill":
			var ability_id: StringName = StringName(str(meta.get("ability_id", tile.get("ability_id", &""))))
			if ability_id == &"":
				var ability_resolver: Callable = deps.get("hero_skill_tile_ability_id", Callable()) as Callable
				if ability_resolver.is_valid():
					ability_id = StringName(str(ability_resolver.call(tile_id)))
			if ability_id == &"":
				return {}
			return _with_kind(base, &"ability", ability_id)
		&"recall_hero":
			var hero_id: StringName = StringName(str(meta.get("hero_id", &"")))
			if hero_id == &"":
				var hero_def: HeroDefinition = _local_hero_definition(deps)
				if hero_def != null:
					hero_id = hero_def.hero_id
			var raw_recall_cost: Variant = tile.get("cost", {})
			if raw_recall_cost is Dictionary and not (raw_recall_cost as Dictionary).is_empty():
				base["cost_override"] = (raw_recall_cost as Dictionary).duplicate(true)
			return _with_kind(base, &"recall", hero_id)
		&"specialize":
			var spec_id: StringName = StringName(str(meta.get("specialization_id", "")))
			if spec_id == &"":
				spec_id = StringName(tile_id.trim_prefix("spec:"))
			if spec_id == &"":
				return {}
			var raw_spec_cost: Variant = tile.get("cost", {})
			if raw_spec_cost is Dictionary and not (raw_spec_cost as Dictionary).is_empty():
				base["cost_override"] = (raw_spec_cost as Dictionary).duplicate(true)
			return _with_kind(base, &"specialization", spec_id)
		&"drill":
			var drill_unit: StringName = StringName(str(meta.get("unit_id", &"")))
			if drill_unit == &"":
				return resolve_selection(deps)
			return _drill_target(base, drill_unit, meta, tile, state_text, deps)
	if meta.has("unit_id"):
		var chip_unit: StringName = StringName(str(meta.get("unit_id", &"")))
		if chip_unit != &"":
			return _unit_target(base, chip_unit, deps)
	return resolve_selection(deps)


static func resolve_selection(deps: Dictionary) -> Dictionary:
	if not bool(deps.get("selection_present", false)):
		return {}
	var raw_ctx: Variant = deps.get("selection_ctx", {})
	if not (raw_ctx is Dictionary) or (raw_ctx as Dictionary).is_empty():
		return {}
	var ctx: Dictionary = raw_ctx as Dictionary
	var kind_text: String = str(ctx.get("kind", ""))
	var icon_key: StringName = StringName(str(ctx.get("icon_key", &"")))
	var entity_id: int = int(ctx.get("entity_id", 0))
	var selection_copy: Dictionary = ctx.duplicate(true)
	var raw_chips: Variant = deps.get("selection_chips", [])
	var chips: Array = raw_chips as Array if raw_chips is Array else []
	selection_copy["chips"] = chips.duplicate(true)
	var base: Dictionary = {"icon_key": icon_key, "selection": selection_copy}
	if kind_text == "unit":
		var hero_resolver: Callable = deps.get("selection_hero_entity_id", Callable()) as Callable
		var hero_entity_id: int = int(hero_resolver.call()) if hero_resolver.is_valid() else 0
		if hero_entity_id > 0 and hero_entity_id == entity_id:
			var hero_def: HeroDefinition = _local_hero_definition(deps)
			if hero_def != null:
				return _with_kind(base, &"hero", hero_def.hero_id)
		if NationHeroCatalog.get_hero_definition(icon_key) != null:
			return _with_kind(base, &"hero", icon_key)
		var target: Dictionary = _unit_target(base, icon_key, deps)
		if str(target.get("id", "")).is_empty():
			return _with_kind(base, &"selection", StringName(str(ctx.get("context_key", "selection"))))
		return target
	if kind_text == "building":
		var building_id: StringName = StringName(str(ctx.get("building_id", &"")))
		if building_id == &"":
			building_id = icon_key
		if building_id != &"":
			var building_target: Dictionary = _with_kind(base, &"building", building_id)
			return _enrich_building(
				building_target, building_id, deps, entity_id, float(ctx.get("hp_max", 0.0))
			)
		return _with_kind(base, &"selection", StringName(str(ctx.get("context_key", "selection"))))
	if kind_text == "resource_node":
		return _with_kind(base, &"resource", icon_key)
	if kind_text == "multi":
		if chips.size() == 1 and chips[0] is Dictionary:
			var chip: Dictionary = chips[0] as Dictionary
			var chip_unit: StringName = StringName(str(chip.get("unit_id", &"")))
			if chip_unit != &"":
				return _unit_target(base, chip_unit, deps)
		return _with_kind(base, &"selection", StringName(str(ctx.get("context_key", "selection"))))
	if kind_text.is_empty():
		return {}
	return _with_kind(base, &"selection", StringName(str(ctx.get("context_key", "selection"))))


static func _with_kind(base: Dictionary, kind: StringName, id: StringName) -> Dictionary:
	var target: Dictionary = base.duplicate(true)
	target["kind"] = kind
	target["id"] = String(id)
	return target


static func _local_hero_definition(deps: Dictionary) -> HeroDefinition:
	var world: Variant = deps.get("world")
	var local_player_id: int = int(deps.get("local_player_id", 1))
	var raw: Variant = _world_call(world, &"get_player_hero_definition", [local_player_id])
	if raw is HeroDefinition:
		return raw as HeroDefinition
	var nation_raw: Variant = _world_call(world, &"get_player_nation_id", [local_player_id])
	if nation_raw != null:
		var hero_def: HeroDefinition = NationHeroCatalog.get_nation_hero_definition_by_id(StringName(str(nation_raw)))
		if hero_def != null:
			return hero_def
	return NationHeroCatalog.get_nation_hero_definition_by_id(NationRegistry.get_default_player_nation_id())


static func _enrich_building(
	target: Dictionary,
	building_id: StringName,
	deps: Dictionary,
	entity_id: int = 0,
	effective_hp_max: float = 0.0
) -> Dictionary:
	SkirmishInspectLiveFields.enrich_building_target(
		target, deps.get("world"), int(deps.get("local_player_id", 1)),
		building_id, entity_id, effective_hp_max
	)
	return target


static func _unit_target(base: Dictionary, unit_id: StringName, deps: Dictionary) -> Dictionary:
	var target: Dictionary = base.duplicate(true)
	if unit_id == &"":
		return target
	var hero_def: HeroDefinition = NationHeroCatalog.get_hero_definition(unit_id)
	if hero_def != null:
		target["kind"] = &"hero"
		target["id"] = String(hero_def.hero_id)
		return target
	target["kind"] = &"unit"
	target["id"] = String(unit_id)
	var lookup: Callable = deps.get("lookup_definition", Callable()) as Callable
	var definition: Variant = lookup.call(&"get_unit_definition", unit_id) if lookup.is_valid() else null
	var cost_resolver: Callable = deps.get("effective_unit_cost", Callable()) as Callable
	if cost_resolver.is_valid():
		target["cost_override"] = cost_resolver.call(unit_id, definition)
	else:
		target["cost_override"] = {}
	return target


static func _drill_target(
	base: Dictionary, unit_id: StringName, meta: Dictionary, tile: Dictionary,
	state_text: String, deps: Dictionary
) -> Dictionary:
	var building_entity_id: int = int(meta.get("building_entity_id", 0))
	var building_id: StringName = StringName(str(meta.get("building_definition_id", &"")))
	var drill_time: float = 0.0
	var raw_options: Variant = deps.get("drill_options", [])
	var options: Array = raw_options as Array if raw_options is Array else []
	for raw_option: Variant in options:
		if not (raw_option is Dictionary):
			continue
		var option: Dictionary = raw_option as Dictionary
		if int(option.get("building_entity_id", 0)) != building_entity_id:
			continue
		if StringName(str(option.get("unit_id", &""))) != unit_id:
			continue
		drill_time = float(option.get("time", 0.0))
		if building_id == &"":
			building_id = StringName(str(option.get("building_id", &"")))
		break
	var raw_cost: Variant = tile.get("cost", {})
	var drill_cost: Dictionary = (raw_cost as Dictionary).duplicate(true) if raw_cost is Dictionary else {}
	var target: Dictionary = _unit_target(base, unit_id, deps)
	target["drill"] = {
		"cost": drill_cost, "time": drill_time, "building_id": building_id, "state_text": state_text,
	}
	return target


static func _world_call(world: Variant, method_name: StringName, args: Array = []) -> Variant:
	if world == null or not is_instance_valid(world):
		return null
	if not (world is Object):
		return null
	var object: Object = world as Object
	if not object.has_method(method_name):
		return null
	return object.callv(method_name, args)
