class_name CounterHintProvider
extends RefCounted
## Produces "unit X counters unit Y" hint data for HUD tooltips.
##
## Prefers the optional CounterRules / DamageMatrix domain helpers when those
## scripts exist (resolved lazily, duck-typed, never preloaded), then layers
## registry tags / roles / bonus_damage_by_tag as a deterministic fallback.
## Presentation only: it never changes combat outcomes.

const COUNTER_RULES_PATH: String = "res://scripts/domain/combat/counter_rules.gd"
const DAMAGE_MATRIX_PATH: String = "res://scripts/domain/combat/damage_matrix.gd"
const TOPIC_COUNTER_HINT: StringName = &"counter_hint"
const DEFAULT_TAG_MULTIPLIER: float = 1.4
const BONUS_TAG_MULTIPLIER: float = 1.35
const ANTI_CAVALRY_MULTIPLIER: float = 1.5
const CAVALRY_VS_RANGED_MULTIPLIER: float = 1.35
const CAVALRY_VS_SIEGE_MULTIPLIER: float = 1.4
const RANGED_VS_INFANTRY_MULTIPLIER: float = 1.25
const SIEGE_VS_FORTIFIED_MULTIPLIER: float = 1.5
const INFANTRY_VS_SIEGE_MULTIPLIER: float = 1.3
const RAM_SHIP_VS_NAVAL_MULTIPLIER: float = 1.35
const ANTI_CAVALRY_TOKENS: Array[String] = ["spearman", "pikeman", "halberdier", "war_hound"]
const CAVALRY_TOKENS: Array[String] = ["cavalry", "knight", "lancer", "scout", "horse", "paladin"]

static var _rules_script: Script = null
static var _matrix_script: Script = null


## Drops lazily resolved optional domain scripts (tests / hot reload).
static func clear_caches() -> void:
	_rules_script = null
	_matrix_script = null


func has_counter_rules() -> bool:
	return _get_rules_script() != null


func has_damage_matrix() -> bool:
	return _get_matrix_script() != null


## Computes a counter hint between two subjects (definition, entity with
## get_definition(), content id, or profile Dictionary). Never fails hard:
## returns `{ok: false, multiplier: 1.0, ...}` when a subject cannot resolve.
func get_hint(attacker: Variant, target: Variant) -> Dictionary:
	var attacker_profile: Dictionary = _resolve_profile(attacker)
	var target_profile: Dictionary = _resolve_profile(target)
	if not bool(attacker_profile.get("valid", false)) or not bool(target_profile.get("valid", false)):
		return {
			"ok": false, "attacker_id": attacker_profile.get("id", &""), "target_id": target_profile.get("id", &""),
			"attacker_name": attacker_profile.get("display_name", ""), "target_name": target_profile.get("display_name", ""),
			"multiplier": 1.0, "text": "", "source": &"none", "reason": &"unknown_subject",
		}
	var rule_hint: Dictionary = _try_counter_rules(attacker_profile, target_profile)
	var matrix_multiplier: float = _try_damage_matrix(attacker_profile, target_profile)
	var fallback: Dictionary = _fallback_multiplier(attacker_profile, target_profile)
	var rules_multiplier: float = float(rule_hint.get("multiplier", 1.0))
	var fallback_multiplier: float = float(fallback.get("multiplier", 1.0))
	var multiplier: float = maxf(1.0, maxf(rules_multiplier, maxf(matrix_multiplier, fallback_multiplier)))
	var source: StringName = &"none"
	var reason: StringName = &"neutral"
	if multiplier <= 1.0 + 0.0001:
		multiplier = 1.0
	elif rules_multiplier >= matrix_multiplier - 0.0001 and rules_multiplier >= fallback_multiplier - 0.0001:
		source = &"counter_rules"
		reason = StringName(rule_hint.get("reason", &"rule"))
	elif matrix_multiplier >= fallback_multiplier - 0.0001:
		source = &"damage_matrix"
		reason = &"damage_type_matrix"
	else:
		source = &"tag_role_fallback"
		reason = StringName(fallback.get("reason", &"tag_role"))
	var attacker_name: String = String(attacker_profile["display_name"])
	var target_name: String = String(target_profile["display_name"])
	var text: String = ""
	if multiplier <= 1.0:
		text = "%s has no counter bonus against %s (x1.00)" % [attacker_name, target_name]
	elif source == &"counter_rules" and String(rule_hint.get("text", "")).strip_edges() != "":
		text = String(rule_hint["text"])
	elif source == &"damage_matrix":
		text = "%s exploits %s armor (x%.2f)" % [attacker_name, target_name, multiplier]
	else:
		text = "%s counters %s (x%.2f)" % [attacker_name, target_name, multiplier]
	return {
		"ok": true, "attacker_id": attacker_profile["id"], "target_id": target_profile["id"],
		"attacker_name": attacker_name, "target_name": target_name, "multiplier": multiplier, "text": text,
		"source": source, "reason": reason, "attacker_role": attacker_profile["role"], "target_role": target_profile["role"],
		"rules_multiplier": rules_multiplier, "rules_text": String(rule_hint.get("text", "")),
	}


## Convenience numeric multiplier (1.0 when either subject is unknown).
func get_multiplier(attacker: Variant, target: Variant) -> float:
	return float(get_hint(attacker, target).get("multiplier", 1.0))


## Ranked units that counter [param target]. Uses CounterRules.get_counter_units
## when callable, otherwise scores registry units with the fallback rules.
func get_counter_units(target: Variant, available_ids: Array[StringName] = []) -> Array[Dictionary]:
	var target_profile: Dictionary = _resolve_profile(target)
	if not bool(target_profile.get("valid", false)):
		return []
	var from_rules: Array[Dictionary] = _try_counter_rules_units(target_profile, available_ids)
	if not from_rules.is_empty():
		return from_rules
	var pool: Array[StringName] = available_ids
	if pool.is_empty():
		pool = _registry_unit_ids()
	var results: Array[Dictionary] = []
	var seen: Dictionary = {}
	for unit_id: StringName in pool:
		if seen.has(unit_id):
			continue
		seen[unit_id] = true
		var definition: Variant = _get_registry_unit(unit_id)
		if definition == null:
			continue
		var hint: Dictionary = get_hint(definition, target_profile)
		if not bool(hint.get("ok", false)) or float(hint.get("multiplier", 1.0)) <= 1.0 + 0.0001:
			continue
		results.append({
			"unit_id": unit_id, "display_name": hint["attacker_name"], "multiplier": hint["multiplier"],
			"text": hint["text"], "source": hint["source"], "reason": hint["reason"],
		})
	results.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var am: float = float(a["multiplier"])
		var bm: float = float(b["multiplier"])
		if not is_equal_approx(am, bm):
			return am > bm
		return String(a["unit_id"]) < String(b["unit_id"])
	)
	return results


## Publishes `counter_hint` on the EventBus when the hint resolved.
func publish_hint(attacker: Variant, target: Variant) -> int:
	var hint: Dictionary = get_hint(attacker, target)
	if not bool(hint.get("ok", false)):
		return 0
	return EventBus.publish(TOPIC_COUNTER_HINT, {
		"attacker_id": hint["attacker_id"], "target_id": hint["target_id"],
		"multiplier": hint["multiplier"], "text": hint["text"], "source": hint["source"],
	})


# --- Optional domain adapters (duck-typed, never preloaded). ---

func _get_rules_script() -> Script:
	if _rules_script == null and ResourceLoader.exists(COUNTER_RULES_PATH):
		_rules_script = load(COUNTER_RULES_PATH) as Script
	return _rules_script


func _get_matrix_script() -> Script:
	if _matrix_script == null and ResourceLoader.exists(DAMAGE_MATRIX_PATH):
		_matrix_script = load(DAMAGE_MATRIX_PATH) as Script
	return _matrix_script


func _static_signature(script: Script, method_name: String) -> Dictionary:
	if script == null:
		return {}
	for info: Dictionary in script.get_script_method_list():
		if String(info.get("name", "")) != method_name:
			continue
		if (int(info.get("flags", 0)) & METHOD_FLAG_STATIC) == 0:
			return {}
		var total_args: int = (info.get("args", []) as Array).size()
		var defaults: int = (info.get("default_args", []) as Array).size()
		return {"min_args": maxi(total_args - defaults, 0), "max_args": total_args}
	return {}


func _try_counter_rules(attacker: Dictionary, target: Dictionary) -> Dictionary:
	var script: Script = _get_rules_script()
	var signature: Dictionary = _static_signature(script, "get_counter_hint")
	if signature.is_empty() or int(signature["min_args"]) > 2 or int(signature["max_args"]) < 2:
		return {}
	var raw: Variant = script.call("get_counter_hint", attacker.get("definition", attacker), target.get("definition", target))
	if raw is Dictionary:
		var data: Dictionary = raw as Dictionary
		var multiplier: float = float(data.get("multiplier", data.get("bonus_multiplier", data.get("bonus", 1.0))))
		var text: String = String(data.get("text", data.get("hint", "")))
		if not _valid_multiplier(multiplier):
			return {}
		return {"multiplier": multiplier, "text": text, "reason": StringName(data.get("advantage", data.get("reason", &"rule")))}
	if raw is float or raw is int:
		var numeric: float = float(raw)
		return {"multiplier": numeric, "text": "", "reason": &"rule"} if _valid_multiplier(numeric) else {}
	if raw is String:
		return {"multiplier": 1.0, "text": raw as String, "reason": &"rule"} if not (raw as String).is_empty() else {}
	return {}


func _try_counter_rules_units(target: Dictionary, available_ids: Array[StringName]) -> Array[Dictionary]:
	var script: Script = _get_rules_script()
	var signature: Dictionary = _static_signature(script, "get_counter_units")
	if signature.is_empty() or int(signature["min_args"]) > 2 or int(signature["max_args"]) < 2:
		return []
	var candidate_ids: Array[StringName] = available_ids
	if candidate_ids.is_empty():
		candidate_ids = _registry_unit_ids()
	var candidates: Array = []
	for unit_id: StringName in candidate_ids:
		var candidate_def: Variant = _get_registry_unit(unit_id)
		if candidate_def != null:
			candidates.append(candidate_def)
	if candidates.is_empty():
		return []
	var raw: Variant = script.call("get_counter_units", target.get("definition", target), candidates)
	if not (raw is Array) or (raw as Array).is_empty():
		return []
	var allowed: Dictionary = {}
	for unit_id: StringName in available_ids:
		allowed[unit_id] = true
	var results: Array[Dictionary] = []
	for entry: Variant in (raw as Array):
		if not (entry is Dictionary):
			continue
		var data: Dictionary = entry as Dictionary
		var unit_id: StringName = StringName(data.get("unit_id", data.get("id", &"")))
		if unit_id == &"" and data.get("definition") is Object:
			unit_id = StringName(_profile_from_object(data["definition"] as Object).get("id", &""))
		var multiplier: float = float(data.get("multiplier", 1.0))
		if unit_id == &"" or (not allowed.is_empty() and not allowed.has(unit_id)):
			continue
		if not _valid_multiplier(multiplier) or multiplier <= 1.0 + 0.0001:
			continue
		var display_name: String = String(data.get("display_name", ""))
		var unit_def: Variant = _get_registry_unit(unit_id)
		if display_name.strip_edges().is_empty() and unit_def != null:
			display_name = String(_get_display_name(unit_def, unit_id))
		if display_name.strip_edges().is_empty():
			display_name = String(unit_id)
		var text: String = String(data.get("text", "")).strip_edges()
		if text.is_empty():
			text = "%s counters %s (x%.2f)" % [display_name, String(target["display_name"]), multiplier]
		results.append({
			"unit_id": unit_id, "display_name": display_name, "multiplier": multiplier,
			"text": text, "source": &"counter_rules", "reason": &"counter_rules",
		})
	results.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var am: float = float(a["multiplier"])
		var bm: float = float(b["multiplier"])
		if not is_equal_approx(am, bm):
			return am > bm
		return String(a["unit_id"]) < String(b["unit_id"])
	)
	return results


func _try_damage_matrix(attacker: Dictionary, target: Dictionary) -> float:
	var script: Script = _get_matrix_script()
	var signature: Dictionary = _static_signature(script, "get_multiplier")
	if signature.is_empty() or int(signature["min_args"]) > 2 or int(signature["max_args"]) < 2:
		return 1.0
	var damage_type: StringName = StringName(attacker.get("damage_type", &""))
	var armor_type: StringName = StringName(target.get("armor_type", &""))
	if damage_type == &"" or armor_type == &"":
		return 1.0
	var raw: Variant = script.call("get_multiplier", damage_type, armor_type)
	if raw is float or raw is int:
		var numeric: float = float(raw)
		if _valid_multiplier(numeric):
			return maxf(numeric, 1.0)
	return 1.0


static func _valid_multiplier(value: float) -> bool:
	return not is_nan(value) and not is_inf(value) and value > 0.0 and value <= 100.0


# --- Registry tag / role fallback rules. ---

func _fallback_multiplier(attacker: Dictionary, target: Dictionary) -> Dictionary:
	var best: Dictionary = {"multiplier": 1.0, "reason": &"neutral", "tag": &""}
	var attacker_tags: Array[StringName] = _to_sname_array(attacker.get("tags", []))
	var target_tags: Array[StringName] = _to_sname_array(target.get("tags", []))
	var bonus_by_tag: Dictionary = attacker.get("bonus_damage_by_tag", {}) as Dictionary
	for raw_tag: Variant in bonus_by_tag.keys():
		var tag: StringName = StringName(raw_tag)
		if not target_tags.has(tag):
			continue
		var value: Variant = bonus_by_tag[raw_tag]
		if (value is float or value is int) and float(value) > float(best["multiplier"]) and _valid_multiplier(float(value)):
			best = {"multiplier": float(value), "reason": &"bonus_damage_by_tag", "tag": tag}
	for tag: StringName in attacker_tags:
		var text_tag: String = String(tag)
		var key: String = ""
		var value_multiplier: float = 1.0
		if text_tag.begins_with("anti_"):
			key = text_tag.substr(5)
			value_multiplier = DEFAULT_TAG_MULTIPLIER
		elif text_tag.begins_with("counter_"):
			key = text_tag.substr(8)
			value_multiplier = DEFAULT_TAG_MULTIPLIER
		elif text_tag.begins_with("bonus_vs_"):
			key = text_tag.substr(9)
			value_multiplier = BONUS_TAG_MULTIPLIER
		else:
			continue
		if key.is_empty():
			continue
		var target_key: StringName = StringName(key)
		var matches: bool = target_tags.has(target_key) or String(target.get("role", &"")) == key or String(target.get("kind", &"")) == key
		if matches and value_multiplier > float(best["multiplier"]):
			best = {"multiplier": value_multiplier, "reason": &"tag_counter", "tag": tag}
	var attacker_role: StringName = StringName(attacker.get("role", &""))
	var target_role: StringName = StringName(target.get("role", &""))
	var attacker_id: String = String(attacker.get("id", &"")).to_lower()
	var target_is_cavalry: bool = target_role == &"cavalry" or _has_any_token(_id_string(target), CAVALRY_TOKENS)
	var attacker_support: bool = attacker_role == &"worker" or attacker_role == &"support"
	if not attacker_support and _has_any_token(attacker_id, ANTI_CAVALRY_TOKENS) and target_is_cavalry:
		best = _pick_higher(best, ANTI_CAVALRY_MULTIPLIER, &"anti_cavalry")
	if attacker_role == &"cavalry" and target_role == &"ranged":
		best = _pick_higher(best, CAVALRY_VS_RANGED_MULTIPLIER, &"cavalry_vs_ranged")
	if attacker_role == &"cavalry" and target_role == &"siege":
		best = _pick_higher(best, CAVALRY_VS_SIEGE_MULTIPLIER, &"cavalry_vs_siege")
	if attacker_role == &"ranged" and target_role == &"infantry":
		best = _pick_higher(best, RANGED_VS_INFANTRY_MULTIPLIER, &"ranged_vs_infantry")
	var target_armor: StringName = StringName(target.get("armor_type", &""))
	if attacker_role == &"siege" and (target_armor == &"fortified" or target.get("kind", &"") == &"building"):
		best = _pick_higher(best, SIEGE_VS_FORTIFIED_MULTIPLIER, &"siege_vs_fortified")
	if attacker_role == &"infantry" and target_role == &"siege":
		best = _pick_higher(best, INFANTRY_VS_SIEGE_MULTIPLIER, &"infantry_vs_siege")
	if attacker_id.contains("ram_ship") and target_role == &"naval":
		best = _pick_higher(best, RAM_SHIP_VS_NAVAL_MULTIPLIER, &"ram_ship_vs_naval")
	return best


static func _id_string(target: Dictionary) -> String:
	return String(target.get("id", &"")).to_lower()


static func _pick_higher(current: Dictionary, multiplier: float, reason: StringName) -> Dictionary:
	if multiplier > float(current.get("multiplier", 1.0)):
		return {"multiplier": multiplier, "reason": reason, "tag": current.get("tag", &"")}
	return current


static func _has_any_token(text: String, tokens: Array[String]) -> bool:
	for token: String in tokens:
		if text.contains(token):
			return true
	return false


# --- Duck-typed subject resolution. ---

func _resolve_profile(subject: Variant) -> Dictionary:
	if subject == null:
		return {"valid": false}
	if subject is StringName or subject is String:
		var raw_id: String = String(subject).strip_edges()
		if raw_id.is_empty():
			return {"valid": false}
		var id: StringName = StringName(raw_id)
		var definition: Variant = _lookup_definition(id)
		if definition == null:
			return {"valid": false, "id": id}
		return _profile_from_object(definition)
	if subject is Dictionary:
		return _profile_from_dictionary(subject as Dictionary)
	if subject is Object:
		var target: Object = subject as Object
		if target.has_method("get_definition"):
			var entity_def: Variant = target.call("get_definition")
			if entity_def is Object:
				return _profile_from_object(entity_def as Object)
		return _profile_from_object(target)
	return {"valid": false}


func _lookup_definition(id: StringName) -> Variant:
	var unit_def: Variant = SkirmishContentRegistry.get_unit_definition(id)
	if unit_def != null:
		return unit_def
	var building_def: Variant = SkirmishContentRegistry.get_building_definition(id)
	if building_def != null:
		return building_def
	return null


func _profile_from_object(definition: Object) -> Dictionary:
	var id: StringName = &""
	if definition.has_method("get_resource_id"):
		id = StringName(definition.call("get_resource_id"))
	if id == &"":
		for key: String in ["unit_id", "building_id", "hero_id", "ability_id", "relic_id"]:
			var value: Variant = definition.get(key)
			if value is StringName and value != &"":
				id = value as StringName
				break
		if id == &"":
			return {"valid": false}
	var kind: StringName = &"unknown"
	var kind_field: Variant = definition.get("kind")
	if kind_field is StringName and kind_field != &"":
		kind = kind_field as StringName
	elif definition.get("building_id") != null or String(id).begins_with("building."):
		kind = &"building"
	elif definition.get("hero_id") != null or String(id).begins_with("hero."):
		kind = &"hero"
	elif definition.get("role") != null or String(id).begins_with("unit."):
		kind = &"unit"
	var role: StringName = &""
	var role_field: Variant = definition.get("role")
	if role_field is StringName or role_field is String:
		role = StringName(role_field)
	var tags: Array[StringName] = _to_sname_array(definition.get("tags"))
	var damage_type: StringName = &""
	var armor_type: StringName = &""
	var damage_field: Variant = definition.get("damage_type")
	if damage_field is StringName or damage_field is String:
		damage_type = StringName(damage_field)
	var armor_field: Variant = definition.get("armor_type")
	if armor_field is StringName or armor_field is String:
		armor_type = StringName(armor_field)
	if damage_type == &"" and (kind == &"unit" or kind == &"hero"):
		damage_type = &"slash"
	if armor_type == &"":
		if kind == &"building":
			armor_type = &"fortified"
		elif kind == &"hero":
			armor_type = &"heavy"
		elif kind == &"unit":
			armor_type = &"light"
	var bonus_field: Variant = definition.get("bonus_damage_by_tag")
	var bonus_by_tag: Dictionary = (bonus_field as Dictionary).duplicate(true) if bonus_field is Dictionary else {}
	return {
		"valid": true, "id": id, "display_name": _get_display_name(definition, id), "kind": kind, "role": role,
		"tags": tags, "damage_type": damage_type, "armor_type": armor_type, "bonus_damage_by_tag": bonus_by_tag,
		"definition": definition,
	}


func _profile_from_dictionary(data: Dictionary) -> Dictionary:
	var id: StringName = &""
	for key: String in ["id", "unit_id", "building_id", "hero_id", "target_id"]:
		var value: Variant = data.get(key, null)
		if (value is StringName or value is String) and String(value).strip_edges() != "":
			id = StringName(value)
			break
	var display_name: String = String(data.get("display_name", data.get("name", String(id))))
	var kind: StringName = StringName(data.get("kind", &"unknown"))
	var role: StringName = StringName(data.get("role", &""))
	var tags: Array[StringName] = _to_sname_array(data.get("tags", []))
	var damage_type: StringName = StringName(data.get("damage_type", &""))
	var armor_type: StringName = StringName(data.get("armor_type", &""))
	var bonus_field: Variant = data.get("bonus_damage_by_tag", data.get("bonus_by_tag", {}))
	var bonus_by_tag: Dictionary = (bonus_field as Dictionary).duplicate(true) if bonus_field is Dictionary else {}
	var definition: Variant = data.get("definition", null)
	if id == &"" and definition is Object:
		var from_def: Dictionary = _profile_from_object(definition as Object)
		if bool(from_def.get("valid", false)):
			return from_def
	if id == &"" and role == &"" and tags.is_empty() and definition == null:
		return {"valid": false}
	return {
		"valid": true, "id": id, "display_name": display_name, "kind": kind, "role": role, "tags": tags,
		"damage_type": damage_type, "armor_type": armor_type, "bonus_damage_by_tag": bonus_by_tag, "definition": definition,
	}


static func _registry_unit_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	var definitions: Dictionary = SkirmishContentRegistry.get_unit_definitions()
	for raw_id: Variant in definitions.keys():
		ids.append(StringName(raw_id))
	return ids


static func _get_registry_unit(unit_id: StringName) -> Variant:
	return SkirmishContentRegistry.get_unit_definition(unit_id)


static func _get_display_name(definition: Object, fallback_id: StringName) -> String:
	if definition.has_method("get_display_name"):
		var resolved: String = String(definition.call("get_display_name")).strip_edges()
		if not resolved.is_empty():
			return resolved
	var value: Variant = definition.get("display_name")
	if value is String and not (value as String).strip_edges().is_empty():
		return value as String
	return String(fallback_id)


static func _to_sname_array(value: Variant) -> Array[StringName]:
	var result: Array[StringName] = []
	if value is Array:
		for item: Variant in (value as Array):
			var text: String = String(item).strip_edges()
			if not text.is_empty():
				result.append(StringName(text))
	elif value is PackedStringArray:
		for item: String in (value as PackedStringArray):
			var text2: String = item.strip_edges()
			if not text2.is_empty():
				result.append(StringName(text2))
	return result
