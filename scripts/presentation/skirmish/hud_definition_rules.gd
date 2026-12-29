class_name HudDefinitionRules
extends RefCounted
## Pure helper rules for HUD definition lookups, costs and affordability.
## Presentation only: callers pass current wallet values explicitly.

const RESOURCE_KINDS: Array[StringName] = [&"wood", &"stone", &"gold", &"food"]
const RESOURCE_LABELS: Dictionary = {
	&"wood": "wood",
	&"stone": "stone",
	&"gold": "gold",
	&"food": "food",
}


static func def_get(definition: Variant, key: String, fallback: Variant = null) -> Variant:
	if definition == null:
		return fallback
	if definition is Dictionary:
		return (definition as Dictionary).get(key, fallback)
	var value: Variant = definition.get(key)
	return value if value != null else fallback


static func normalize_cost_entries(raw: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for raw_kind: Variant in raw.keys():
		var kind: StringName = StringName(str(raw_kind))
		if kind == &"":
			continue
		var raw_amount: Variant = raw[raw_kind]
		if not (raw_amount is int or raw_amount is float):
			continue
		var amount: int = int(raw_amount)
		if amount > 0:
			out[kind] = amount
	return out


static func definition_cost(definition: Variant) -> Dictionary:
	if definition == null:
		return {}
	if definition is Dictionary:
		var dict: Dictionary = definition as Dictionary
		var raw_dict_cost: Variant = dict.get("cost", null)
		if raw_dict_cost is Dictionary:
			return (raw_dict_cost as Dictionary).duplicate()
		var built: Dictionary = {}
		for kind: String in ["wood", "stone", "gold", "food"]:
			var amount: int = int(dict.get("%s_cost" % kind, 0))
			if amount > 0:
				built[StringName(kind)] = amount
		return built
	if definition.has_method("get_cost"):
		var raw: Variant = definition.call("get_cost")
		if raw is Dictionary:
			return (raw as Dictionary).duplicate()
	var merged: Dictionary = {}
	for prop: String in ["wood_cost", "stone_cost", "gold_cost", "food_cost"]:
		var value: Variant = definition.get(prop)
		if value is int or value is float:
			if int(value) > 0:
				merged[StringName(prop.trim_suffix("_cost"))] = int(value)
	if not merged.is_empty():
		return merged
	var direct: Variant = definition.get("cost")
	return (direct as Dictionary).duplicate() if direct is Dictionary else {}


static func definition_text(definition: Variant, key: String) -> String:
	var value: Variant = def_get(definition, key, null)
	return str(value).strip_edges() if value != null else ""


static func owned_resource(kind: StringName, wood: int, stone: int, gold: int, food: int) -> int:
	match kind:
		&"wood":
			return wood
		&"stone":
			return stone
		&"gold":
			return gold
		&"food":
			return food
	return 0


static func can_afford(cost: Dictionary, wood: int, stone: int, gold: int, food: int) -> bool:
	for raw_kind: Variant in cost.keys():
		var kind: StringName = StringName(str(raw_kind))
		var amount: int = int(cost[raw_kind])
		if amount <= 0:
			continue
		if kind == &"wood" or kind == &"stone" or kind == &"gold" or kind == &"food":
			if amount > owned_resource(kind, wood, stone, gold, food):
				return false
		else:
			# Unknown resource kinds (e.g. iron/mana) are never shown as dim
			# unless the HUD tracks them; defer to the world gate.
			continue
	return true


static func not_enough_text(cost: Dictionary, wood: int, stone: int, gold: int, food: int) -> String:
	var missing: Array[String] = []
	for kind: StringName in RESOURCE_KINDS:
		if not cost.has(kind):
			continue
		var need: int = int(cost[kind])
		var have: int = owned_resource(kind, wood, stone, gold, food)
		if need > have:
			missing.append("%d %s" % [need - have, str(RESOURCE_LABELS.get(kind, String(kind)))])
	if missing.is_empty():
		return "Not enough resources"
	return "Need %s" % ", ".join(missing)


static func population_capped(pop_used: int, pop_cap: int, pop_cost: int) -> bool:
	if pop_cap <= 0 and pop_used <= 0:
		return false
	return pop_used + maxi(pop_cost, 0) > pop_cap


static func building_display_name(building_id: StringName, definition: Variant) -> String:
	if definition != null:
		var display_name: String = str(definition.get("display_name")).strip_edges()
		if not display_name.is_empty():
			return display_name
	if SkirmishHudFormat.BUILDING_DISPLAY_NAMES.has(building_id):
		return str(SkirmishHudFormat.BUILDING_DISPLAY_NAMES[building_id])
	return String(building_id)


static func unit_display_name(unit_id: StringName, definition: Variant) -> String:
	if definition != null:
		var display_name: String = str(definition.get("display_name")).strip_edges()
		if not display_name.is_empty():
			return display_name
	return SkirmishHudFormat.humanize_unit_id(unit_id)
