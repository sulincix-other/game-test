class_name BuildingUpgradeRules
extends RefCounted
## Pure source-aware upgrade pricing/duration rules for BuildingDefinition.
##
## Defaults stay the target definition's own [method BuildingDefinition.get_cost]
## and build_time_seconds. A source definition may override one offered upgrade
## target (for example a wall->gate pair crediting the absorbed neighbor wall,
## or a wall->tower foundation path). Both server simulation and HUD/mirror
## previews call these helpers so displayed, charged and refunded values match.

const LEGACY_COST_KINDS: Array[String] = ["wood", "stone", "gold"]
const EXTRA_COST_KINDS: Array[String] = ["food", "iron", "mana"]
const VALID_COST_KINDS: Array[String] = ["wood", "stone", "gold", "food", "iron", "mana"]


## Source-aware upgrade cost. Uses a valid override authored on [param source_def]
## for [param target_id], otherwise [param target_def]'s standalone cost. Returns
## a canonical String-key Dictionary: wood/stone/gold always present, extra kinds
## only when positive (matching BuildingDefinition.get_cost).
static func get_upgrade_cost(
	source_def: BuildingDefinition, target_def: BuildingDefinition, target_id: StringName = &""
) -> Dictionary:
	var resolved_id: StringName = target_id
	if resolved_id == &"" and target_def != null:
		resolved_id = target_def.building_id
	if source_def != null and resolved_id != &"":
		var raw_override: Variant = _lookup_override(
			source_def.upgrade_cost_overrides, resolved_id
		)
		if raw_override is Dictionary and is_valid_cost_override(raw_override):
			return canonical_cost(raw_override as Dictionary)
	if target_def != null:
		return canonical_cost(target_def.get_cost())
	return canonical_cost({})


## Source-aware upgrade duration in seconds. Uses a valid override authored on
## [param source_def] for [param target_id], otherwise the target's build time.
static func get_upgrade_time(
	source_def: BuildingDefinition, target_def: BuildingDefinition, target_id: StringName = &""
) -> float:
	var resolved_id: StringName = target_id
	if resolved_id == &"" and target_def != null:
		resolved_id = target_def.building_id
	if source_def != null and resolved_id != &"":
		var raw_override: Variant = _lookup_override(
			source_def.upgrade_time_overrides, resolved_id
		)
		if _is_valid_time_override(raw_override):
			return float(raw_override)
	if target_def != null:
		return target_def.build_time_seconds
	return 0.0


## Returns a canonical String-key cost Dictionary: legacy wood/stone/gold keys
## are always present (including zero); extra resource kinds only when positive.
static func canonical_cost(cost: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for kind: String in LEGACY_COST_KINDS:
		result[kind] = _cost_amount(cost, kind)
	for kind: String in EXTRA_COST_KINDS:
		var amount: int = _cost_amount(cost, kind)
		if amount > 0:
			result[kind] = amount
	return result


## True when [param cost_override] is a non-empty Dictionary of recognized
## resource kinds mapped to non-negative integers.
static func is_valid_cost_override(cost_override: Variant) -> bool:
	if not (cost_override is Dictionary):
		return false
	var entries: Dictionary = cost_override as Dictionary
	if entries.is_empty():
		return false
	var seen: Dictionary = {}
	for raw_kind: Variant in entries.keys():
		var kind: String = _normalized_resource_kind(raw_kind)
		if kind.is_empty() or not VALID_COST_KINDS.has(kind) or seen.has(kind):
			return false
		seen[kind] = true
		var raw_amount: Variant = entries[raw_kind]
		if typeof(raw_amount) != TYPE_INT or int(raw_amount) < 0:
			return false
	return true


## Validates both override maps on [param source_def]. Keys must name an offered
## upgrade target; costs must use recognized nonnegative integer resource kinds;
## times must be finite numbers greater than zero.
static func validate_overrides(source_def: BuildingDefinition) -> PackedStringArray:
	var errors := PackedStringArray()
	if source_def == null:
		return errors
	var offered: Dictionary = {}
	for target_id: StringName in source_def.get_upgrade_target_ids():
		offered[String(target_id)] = true
	_validate_override_map(
		&"upgrade_cost_overrides", source_def.upgrade_cost_overrides, offered, true, errors
	)
	_validate_override_map(
		&"upgrade_time_overrides", source_def.upgrade_time_overrides, offered, false, errors
	)
	return errors


static func _lookup_override(overrides: Dictionary, target_id: StringName) -> Variant:
	if target_id == &"" or overrides.is_empty():
		return null
	if overrides.has(target_id):
		return overrides[target_id]
	var text_id: String = String(target_id)
	if overrides.has(text_id):
		return overrides[text_id]
	return null


static func _cost_amount(cost: Dictionary, kind: String) -> int:
	var raw_amount: Variant = null
	if cost.has(kind):
		raw_amount = cost[kind]
	elif cost.has(StringName(kind)):
		raw_amount = cost[StringName(kind)]
	else:
		return 0
	if not (raw_amount is int or raw_amount is float):
		return 0
	return maxi(int(raw_amount), 0)


static func _normalized_resource_kind(raw_kind: Variant) -> String:
	var key_type: int = typeof(raw_kind)
	if key_type != TYPE_STRING and key_type != TYPE_STRING_NAME:
		return ""
	return String(raw_kind).strip_edges()


static func _is_valid_time_override(raw_value: Variant) -> bool:
	var value_type: int = typeof(raw_value)
	if value_type != TYPE_INT and value_type != TYPE_FLOAT:
		return false
	var seconds: float = float(raw_value)
	return is_finite(seconds) and seconds > 0.0


static func _validate_override_map(
	field_name: StringName,
	overrides: Dictionary,
	offered: Dictionary,
	is_cost: bool,
	errors: PackedStringArray
) -> void:
	if overrides.is_empty():
		return
	var seen_targets: Dictionary = {}
	for raw_key: Variant in overrides.keys():
		var key_type: int = typeof(raw_key)
		if key_type != TYPE_STRING and key_type != TYPE_STRING_NAME:
			errors.append("%s contains a non-string target id." % String(field_name))
			continue
		var key_text: String = String(raw_key).strip_edges()
		if key_text.is_empty():
			errors.append("%s contains an empty target id." % String(field_name))
			continue
		if seen_targets.has(key_text):
			errors.append("%s contains duplicate override for '%s'." % [String(field_name), key_text])
			continue
		seen_targets[key_text] = true
		if not offered.has(key_text):
			errors.append("%s target '%s' is not an offered upgrade target." % [
				String(field_name), key_text,
			])
		var raw_value: Variant = overrides[raw_key]
		if is_cost:
			if not (raw_value is Dictionary):
				errors.append("%s['%s'] must be a cost Dictionary." % [
					String(field_name), key_text,
				])
				continue
			_validate_cost_override(field_name, key_text, raw_value as Dictionary, errors)
		elif not _is_valid_time_override(raw_value):
			errors.append("%s['%s'] must be a finite number greater than zero." % [
				String(field_name), key_text,
			])


static func _validate_cost_override(
	field_name: StringName,
	target_key: String,
	cost: Dictionary,
	errors: PackedStringArray
) -> void:
	if cost.is_empty():
		errors.append("%s['%s'] must not be empty." % [String(field_name), target_key])
		return
	var seen_kinds: Dictionary = {}
	for raw_kind: Variant in cost.keys():
		var kind: String = _normalized_resource_kind(raw_kind)
		if kind.is_empty():
			errors.append("%s['%s'] contains a non-string resource kind." % [
				String(field_name), target_key,
			])
			continue
		if not VALID_COST_KINDS.has(kind):
			errors.append("%s['%s'] has unsupported resource kind '%s'." % [
				String(field_name), target_key, kind,
			])
			continue
		if seen_kinds.has(kind):
			errors.append("%s['%s'] contains duplicate resource kind '%s'." % [
				String(field_name), target_key, kind,
			])
			continue
		seen_kinds[kind] = true
		var raw_amount: Variant = cost[raw_kind]
		if typeof(raw_amount) != TYPE_INT or int(raw_amount) < 0:
			errors.append("%s['%s'] resource '%s' must be a non-negative integer." % [
				String(field_name), target_key, kind,
			])
