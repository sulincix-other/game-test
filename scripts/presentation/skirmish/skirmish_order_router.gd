class_name SkirmishOrderRouter
extends RefCounted
## Pure, duck-typed helpers shared by the contextual right-click router, the
## match selection card and the world-space worker inventory badges.
##
## Presentation only: every function reads entity/definition state without
## mutating it, so gameplay authority stays in SkirmishWorld.

const RESOURCE_LABELS: Dictionary = {
	&"wood": "wood", &"stone": "stone", &"gold": "gold", &"food": "food",
	&"fish": "fish", &"iron": "iron", &"mana": "mana",
}
## Stable display order for cargo summaries.
const RESOURCE_ORDER: Array[StringName] = [
	&"wood", &"stone", &"gold", &"food", &"fish", &"iron", &"mana",
]


## True when [param entity] is a building whose definition accepts drop-offs.
static func is_dropoff_building(entity: Variant) -> bool:
	return _definition_list_non_empty(entity, &"dropoff_kinds")


## True when [param entity] is a building whose definition trains any unit.
static func is_production_building(entity: Variant) -> bool:
	return _definition_list_non_empty(entity, &"trains")


## "Carrying: 7 wood" for a loaded worker, "" when nothing is carried.
static func format_carrying_line(carried_kind: StringName, carried_amount: int) -> String:
	if carried_amount <= 0 or carried_kind == &"":
		return ""
	return "Carrying: %d %s" % [carried_amount, resource_kind_label(carried_kind)]


## Compact badge text above a loaded worker ("7 wood"), "" when empty.
static func format_carrying_badge(carried_kind: StringName, carried_amount: int) -> String:
	if carried_amount <= 0 or carried_kind == &"":
		return ""
	return "%d %s" % [carried_amount, resource_kind_label(carried_kind)]


## "7 wood, 3 stone" summary of a `{kind: amount}` cargo table ("" when empty).
static func format_cargo_summary(cargo: Dictionary) -> String:
	var parts: Array[String] = []
	for kind: StringName in RESOURCE_ORDER:
		var amount: int = int(cargo.get(kind, cargo.get(String(kind), 0)))
		if amount > 0:
			parts.append("%d %s" % [amount, resource_kind_label(kind)])
	return ", ".join(parts)


## Lower-case resource label ("wood", "food"); unknown kinds pass through.
static func resource_kind_label(kind: StringName) -> String:
	return str(RESOURCE_LABELS.get(kind, String(kind)))


## Tint for the world-space inventory crate of [param kind].
static func resource_kind_color(kind: StringName) -> Color:
	match kind:
		&"wood":
			return Color(0.66, 0.44, 0.22)
		&"stone":
			return Color(0.66, 0.68, 0.72)
		&"gold":
			return Color(0.96, 0.78, 0.24)
		&"food":
			return Color(0.45, 0.78, 0.35)
		&"fish":
			return Color(0.35, 0.68, 0.90)
		&"iron":
			return Color(0.55, 0.60, 0.70)
		&"mana":
			return Color(0.62, 0.45, 0.95)
	return Color(0.85, 0.85, 0.85)


static func _definition_list_non_empty(entity: Variant, key: StringName) -> bool:
	if entity == null or typeof(entity) != TYPE_OBJECT or not is_instance_valid(entity):
		return false
	if not entity.has_method("get_definition"):
		return false
	var definition: Variant = entity.call("get_definition")
	if definition == null or typeof(definition) != TYPE_OBJECT:
		return false
	var raw: Variant = definition.get(key)
	return raw is Array and not (raw as Array).is_empty()
