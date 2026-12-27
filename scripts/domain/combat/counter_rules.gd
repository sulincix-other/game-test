class_name CounterRules
extends RefCounted
## Pure, renderer-free counter rules: data-driven tag bonuses
## (`bonus_damage_by_tag` on the attacker definition keyed by defender tags)
## plus human-readable counter hints for UI/AI providers.
##
## Legacy parity: an empty/missing `bonus_damage_by_tag` table always yields a
## neutral 1.0 tag bonus, so existing unit/hero numbers stay identical.

const STRONG_THRESHOLD: float = 1.15
const WEAK_THRESHOLD: float = 0.9
const NEUTRAL_MULTIPLIER: float = 1.0


## Multiplies every `bonus_damage_by_tag` entry whose tag is present on the
## defender (definition tags merged with context `target_tags`). Keys may be
## String or StringName; invalid/non-positive multipliers are ignored.
static func compute_tag_bonus(attacker_def: Variant, target_def: Variant, context: Dictionary = {}) -> float:
	var typed_context: Dictionary = context if context != null else {}
	var bonus_table: Variant = _read_field(attacker_def, "bonus_damage_by_tag", {})
	if not (bonus_table is Dictionary) or (bonus_table as Dictionary).is_empty():
		return NEUTRAL_MULTIPLIER
	var defender_tags: Array[StringName] = get_target_tags(target_def, typed_context)
	if defender_tags.is_empty():
		return NEUTRAL_MULTIPLIER
	var multiplier: float = 1.0
	for raw_tag: Variant in (bonus_table as Dictionary).keys():
		var tag: StringName = _to_string_name(raw_tag)
		if tag == &"" or not defender_tags.has(tag):
			continue
		var raw_value: Variant = (bonus_table as Dictionary)[raw_tag]
		if not (raw_value is float or raw_value is int):
			continue
		var value: float = float(raw_value)
		if not is_finite(value) or value <= 0.0:
			continue
		multiplier *= value
	return multiplier


## Tags considered on the defender: its own `tags` plus context `target_tags`.
static func get_target_tags(target_def: Variant, context: Dictionary = {}) -> Array[StringName]:
	var result: Array[StringName] = []
	var own: Variant = _read_field(target_def, "tags", [])
	if own is Array:
		for raw: Variant in (own as Array):
			var tag: StringName = _to_string_name(raw)
			if tag != &"" and not result.has(tag):
				result.append(tag)
	var extra: Variant = context.get("target_tags", [])
	if extra is Array:
		for raw: Variant in (extra as Array):
			var tag: StringName = _to_string_name(raw)
			if tag != &"" and not result.has(tag):
				result.append(tag)
	return result


## Matching tag bonus entries for a given attacker/target pair.
static func get_matched_tags(attacker_def: Variant, target_def: Variant, context: Dictionary = {}) -> Array[StringName]:
	var matched: Array[StringName] = []
	var bonus_table: Variant = _read_field(attacker_def, "bonus_damage_by_tag", {})
	if not (bonus_table is Dictionary):
		return matched
	var defender_tags: Array[StringName] = get_target_tags(target_def, context)
	for raw_tag: Variant in (bonus_table as Dictionary).keys():
		var tag: StringName = _to_string_name(raw_tag)
		if tag != &"" and defender_tags.has(tag) and not matched.has(tag):
			matched.append(tag)
	matched.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return matched


## Combined matrix × tag multiplier used for counter hints and AI ranking.
## Accepts optional context `attacker_damage_type` / `target_armor_type` overrides.
static func get_counter_multiplier(attacker_def: Variant, target_def: Variant, context: Dictionary = {}) -> Dictionary:
	var typed_context: Dictionary = context if context != null else {}
	var damage_type: StringName = DamageMatrix.read_damage_type(attacker_def)
	var armor_type: StringName = DamageMatrix.read_armor_type(target_def)
	var damage_override: Variant = typed_context.get("attacker_damage_type", null)
	if damage_override != null and DamageMatrix.is_valid_damage_type(_to_string_name(damage_override)):
		damage_type = _to_string_name(damage_override)
	var armor_override: Variant = typed_context.get("target_armor_type", null)
	if armor_override != null and DamageMatrix.is_valid_armor_type(_to_string_name(armor_override)):
		armor_type = _to_string_name(armor_override)
	var matrix_multiplier: float = DamageMatrix.get_multiplier(damage_type, armor_type)
	var tag_multiplier: float = compute_tag_bonus(attacker_def, target_def, typed_context)
	return {
		"multiplier": matrix_multiplier * tag_multiplier,
		"matrix_multiplier": matrix_multiplier,
		"tag_multiplier": tag_multiplier,
		"damage_type": damage_type,
		"armor_type": armor_type,
	}


## Human-readable counter hint matching the EventBus `counter_hint` payload
## shape: `{attacker_id, target_id, multiplier, text}` plus diagnostics.
static func get_counter_hint(attacker_def: Variant, target_def: Variant, context: Dictionary = {}) -> Dictionary:
	var typed_context: Dictionary = context if context != null else {}
	var breakdown: Dictionary = get_counter_multiplier(attacker_def, target_def, typed_context)
	var multiplier: float = float(breakdown.get("multiplier", 1.0))
	var matrix_multiplier: float = float(breakdown.get("matrix_multiplier", 1.0))
	var tag_multiplier: float = float(breakdown.get("tag_multiplier", 1.0))
	var matched: Array[StringName] = get_matched_tags(attacker_def, target_def, typed_context)
	var attacker_name: String = _display_name(attacker_def, "Attacker")
	var target_name: String = _display_name(target_def, "Target")
	var advantage: StringName = &"even"
	if multiplier >= STRONG_THRESHOLD:
		advantage = &"strong"
	elif multiplier <= WEAK_THRESHOLD:
		advantage = &"weak"
	var text: String = ""
	var matched_text: String = ""
	for tag: StringName in matched:
		if not matched_text.is_empty():
			matched_text += ", "
		matched_text += String(tag)
	if advantage == &"strong":
		if not matched.is_empty():
			text = "%s counters %s (%s bonus, %.2fx damage)." % [
				attacker_name, target_name, matched_text, multiplier,
			]
		else:
			text = "%s counters %s (%.2fx damage)." % [attacker_name, target_name, multiplier]
	elif advantage == &"weak":
		text = "%s is ineffective against %s (%.2fx damage)." % [attacker_name, target_name, multiplier]
	elif not matched.is_empty():
		text = "%s has a tag bonus against %s (%.2fx damage)." % [attacker_name, target_name, multiplier]
	else:
		text = "%s vs %s is an even matchup (%.2fx damage)." % [attacker_name, target_name, multiplier]
	return {
		"attacker_id": int(typed_context.get("attacker_id", 0)),
		"target_id": int(typed_context.get("target_id", 0)),
		"attacker_def_id": get_definition_id(attacker_def),
		"target_def_id": get_definition_id(target_def),
		"multiplier": multiplier,
		"matrix_multiplier": matrix_multiplier,
		"tag_multiplier": tag_multiplier,
		"advantage": advantage,
		"matched_tags": matched,
		"damage_type": StringName(breakdown.get("damage_type", DamageMatrix.DEFAULT_DAMAGE_TYPE)),
		"armor_type": StringName(breakdown.get("armor_type", DamageMatrix.DEFAULT_ARMOR_TYPE)),
		"text": text,
	}


## Ranks candidate attacker definitions against [param target_def] by combined
## multiplier (descending, id tie-break) for AI counter-production and hints.
## Returns an Array[Dictionary] of `{definition, id, multiplier, matrix_multiplier,
## tag_multiplier, advantage, text, hint}`.
static func get_counter_units(target_def: Variant, attacker_defs: Array, context: Dictionary = {}) -> Array[Dictionary]:
	var ranked: Array[Dictionary] = []
	for candidate: Variant in attacker_defs:
		if candidate == null:
			continue
		var hint: Dictionary = get_counter_hint(candidate, target_def, context)
		ranked.append({
			"definition": candidate,
			"id": get_definition_id(candidate),
			"multiplier": float(hint.get("multiplier", 1.0)),
			"matrix_multiplier": float(hint.get("matrix_multiplier", 1.0)),
			"tag_multiplier": float(hint.get("tag_multiplier", 1.0)),
			"advantage": StringName(hint.get("advantage", &"even")),
			"text": String(hint.get("text", "")),
			"hint": hint,
		})
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ma: float = float(a.get("multiplier", 1.0))
		var mb: float = float(b.get("multiplier", 1.0))
		if not is_equal_approx(ma, mb):
			return ma > mb
		return String(a.get("id", &"")) < String(b.get("id", &""))
	)
	return ranked


## Stable content id of a definition (`unit_id`, `hero_id`, `building_id`, ...).
static func get_definition_id(definition: Variant) -> StringName:
	if definition == null:
		return &""
	if definition is Object and (definition as Object).has_method("get_resource_id"):
		var resource_id: Variant = (definition as Object).call("get_resource_id")
		if resource_id is StringName and resource_id != &"":
			return resource_id as StringName
	for key: String in ["unit_id", "hero_id", "building_id", "ability_id", "tech_id", "spec_id", "relic_id"]:
		var raw: Variant = _read_field(definition, key, null)
		if raw is StringName and raw != &"":
			return raw as StringName
		if raw is String and not (raw as String).strip_edges().is_empty():
			return StringName(raw as String)
	return &""


static func _display_name(definition: Variant, fallback: String) -> String:
	var raw: Variant = _read_field(definition, "display_name", null)
	if raw is String and not (raw as String).strip_edges().is_empty():
		return raw as String
	var id: StringName = get_definition_id(definition)
	if id != &"":
		return String(id)
	return fallback


static func _read_field(definition: Variant, key: String, fallback: Variant) -> Variant:
	if definition == null:
		return fallback
	if definition is Dictionary:
		var dict: Dictionary = definition as Dictionary
		if dict.has(key):
			return dict[key]
		if dict.has(StringName(key)):
			return dict[StringName(key)]
		return fallback
	if definition is Object:
		var value: Variant = (definition as Object).get(key)
		if value != null:
			return value
	return fallback


static func _to_string_name(value: Variant) -> StringName:
	if value is StringName:
		return value as StringName
	if value is String:
		return StringName((value as String).strip_edges().to_lower())
	return &""
