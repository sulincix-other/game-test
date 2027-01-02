class_name ResourceAgeRules
extends RefCounted
## Age gating for extended resource kinds. Iron requires Feudal (age order 2)
## and Mana requires Castle (age order 3); all classic resources are unlocked
## from the start. World-less fixtures default to unlocked so pure tests and
## stub worlds keep working.

const MIN_AGE_ORDER: Dictionary = {
	&"iron": 2,
	&"mana": 3,
}
const AGE_NAMES: Dictionary = {
	1: "Outpost Age",
	2: "Feudal Age",
	3: "Castle Age",
	4: "Imperial Age",
}
const RESOURCE_LABELS: Dictionary = {
	&"iron": "Iron",
	&"mana": "Mana",
}


static func required_age_order(kind: StringName) -> int:
	return int(MIN_AGE_ORDER.get(kind, 1))


static func is_age_locked_kind(kind: StringName) -> bool:
	return MIN_AGE_ORDER.has(kind)


## Authoritative current age order for [param player_id] (1..4). Falls back to
## 4 (all unlocked) when the world/age service is unavailable.
static func current_age_order(world: Object, player_id: int) -> int:
	if world == null or not is_instance_valid(world):
		return 4
	if not world.has_method("get_current_age_definition"):
		return 4
	var definition: Variant = world.call("get_current_age_definition", player_id)
	if definition == null:
		return 4
	var raw_order: Variant = null
	if definition is Dictionary:
		raw_order = (definition as Dictionary).get("order", null)
	elif definition is Object:
		raw_order = (definition as Object).get("order")
	if raw_order is int or raw_order is float:
		return maxi(int(raw_order), 1)
	return 4


static func is_unlocked(world: Object, player_id: int, kind: StringName) -> bool:
	if not is_age_locked_kind(kind):
		return true
	return current_age_order(world, player_id) >= required_age_order(kind)


static func locked_feedback(kind: StringName) -> String:
	var label: String = String(RESOURCE_LABELS.get(kind, String(kind).capitalize()))
	var required: int = required_age_order(kind)
	match required:
		2:
			return "%s requires the Feudal Age." % label
		3:
			return "%s requires the Castle Age." % label
	return "%s requires a later Age." % label
