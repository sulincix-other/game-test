class_name HeroRecallNotice
extends RefCounted
## Presentation-only recall notice text builder extracted from [HeroModeOverlay].
##
## Reads the authoritative world's recall eligibility (duck-typed, read-only)
## and formats the bottom-centre "hero has fallen — recall at the Town Center"
## copy. Degrades cleanly when an API is absent; never mutates gameplay.

const RECALL_TEXT_FORMAT: String = "%s has fallen — recall at the Town Center"
const RECALL_NO_TC_TEXT_FORMAT: String = "%s has fallen — build a Town Center to recall"
const RECALL_COST_ORDER: Array[StringName] = [&"gold", &"food", &"wood", &"stone"]


## Returns {"text": String, "hero_name": String}. Empty text when no notice
## should be shown (hero alive, heroes disabled, match over, eliminated, ...).
static func build_text(world: Node, player_id: int, fallback_name: String) -> Dictionary:
	var recall: Dictionary = _can_recall_hero(world, player_id)
	var reason: StringName = _recall_reason(recall)
	if reason == &"hero_alive" or reason == &"no_fallen_hero" or reason == &"heroes_disabled" \
			or reason == &"match_over" or reason == &"eliminated":
		return {"text": "", "hero_name": ""}
	var hero_name: String = resolve_fallen_hero_name(world, player_id, fallback_name)
	if reason == &"town_center_required":
		return {"text": RECALL_NO_TC_TEXT_FORMAT % hero_name, "hero_name": hero_name}
	var text: String = RECALL_TEXT_FORMAT % hero_name
	var cost_text: String = format_recall_cost(_recall_cost(world, player_id, recall))
	if not cost_text.is_empty():
		text += " (%s)" % cost_text
	if reason == &"not_enough_resources":
		var missing_text: String = format_recall_cost(_recall_missing(recall))
		if missing_text.is_empty():
			text += " — not enough resources"
		else:
			text += " — need %s" % missing_text
	return {"text": text, "hero_name": hero_name}


## Name of the fallen hero from the recall payload or hero definition, falling
## back to [param fallback_name] (then "Hero").
static func resolve_fallen_hero_name(world: Node, player_id: int, fallback_name: String) -> String:
	var recall: Dictionary = _can_recall_hero(world, player_id)
	var recall_name: String = String(recall.get("hero_name", ""))
	if not recall_name.is_empty():
		return recall_name
	var definition_name: String = _hero_definition_name(world, player_id)
	if not definition_name.is_empty():
		return definition_name
	return fallback_name if not fallback_name.is_empty() else "Hero"


## Compact cost text in a fixed order, omitting zero/negative amounts.
static func format_recall_cost(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for key: StringName in RECALL_COST_ORDER:
		var raw: Variant = cost.get(key, null)
		if raw == null:
			raw = cost.get(String(key), null)
		if raw == null:
			continue
		var amount: int = roundi(float(raw))
		if amount > 0:
			parts.append("%d %s" % [amount, String(key)])
	return ", ".join(parts)


static func _can_recall_hero(world: Node, player_id: int) -> Dictionary:
	if world == null or not is_instance_valid(world) or not world.has_method("can_recall_hero"):
		return {}
	var raw: Variant = world.call("can_recall_hero", player_id)
	if raw is Dictionary:
		return raw as Dictionary
	return {}


static func _recall_reason(recall: Dictionary) -> StringName:
	var raw: Variant = recall.get("reason", &"")
	if raw is StringName:
		return raw as StringName
	if raw is String:
		return StringName(raw as String)
	return &""


static func _recall_cost(world: Node, player_id: int, recall: Dictionary) -> Dictionary:
	var raw: Variant = recall.get("cost", null)
	if raw is Dictionary and not (raw as Dictionary).is_empty():
		return raw as Dictionary
	if world != null and is_instance_valid(world) and world.has_method("get_hero_recall_cost"):
		var world_cost: Variant = world.call("get_hero_recall_cost", player_id)
		if world_cost is Dictionary:
			return world_cost as Dictionary
	return {}


static func _recall_missing(recall: Dictionary) -> Dictionary:
	var raw: Variant = recall.get("missing", null)
	if raw is Dictionary:
		return raw as Dictionary
	return {}


static func _hero_definition_name(world: Node, player_id: int) -> String:
	if world != null and is_instance_valid(world) and world.has_method("get_player_hero_definition"):
		var definition: HeroDefinition = world.call("get_player_hero_definition", player_id) as HeroDefinition
		if definition != null:
			return definition.display_name
	return ""
