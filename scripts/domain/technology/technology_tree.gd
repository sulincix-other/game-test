class_name TechnologyTree
extends RefCounted
## Validated lookup, prerequisite gating and effect aggregation for technologies.
##
## Pure domain object: no scene-tree, UI or networking dependencies. Definitions
## are keyed by their declared [member TechnologyDefinition.tech_id]; when a
## duplicate id is configured the first definition wins and [method validate_tree]
## reports the duplicate.

const REASON_OK: StringName = &"ok"
const REASON_UNKNOWN_TECH: StringName = &"unknown_tech"
const REASON_ALREADY_RESEARCHED: StringName = &"already_researched"
const REASON_MISSING_PREREQUISITE: StringName = &"missing_prerequisite"
const REASON_MISSING_BUILDING: StringName = &"missing_building"

var _definitions: Dictionary = {}          # StringName -> TechnologyDefinition (first wins)
var _entries: Array[TechnologyDefinition] = []
var _configure_errors: PackedStringArray = PackedStringArray()


## Accepts either an Array of [TechnologyDefinition] or a Dictionary id -> definition.
func _init(definitions: Variant = null) -> void:
	if definitions != null:
		configure(definitions)


## Replaces all configured definitions. Invalid entries are retained as tree
## validation errors rather than silently discarded.
func configure(definitions: Variant) -> void:
	_definitions.clear()
	_entries.clear()
	_configure_errors = PackedStringArray()
	if definitions == null:
		return
	if definitions is Dictionary:
		var dictionary: Dictionary = definitions as Dictionary
		for raw_key: Variant in dictionary.keys():
			var key_type: int = typeof(raw_key)
			if key_type != TYPE_STRING and key_type != TYPE_STRING_NAME:
				_configure_errors.append("definition key '%s' must be a String." % str(raw_key))
			var definition: TechnologyDefinition = _coerce_definition(dictionary[raw_key])
			if definition == null:
				_configure_errors.append("definition for key '%s' is not a TechnologyDefinition." % str(raw_key))
				continue
			if (key_type == TYPE_STRING or key_type == TYPE_STRING_NAME) and String(raw_key) != String(definition.tech_id):
				_configure_errors.append("definition key '%s' does not match tech_id '%s'." % [
					String(raw_key), String(definition.tech_id),
				])
			_add_entry(definition)
	elif definitions is Array:
		for item: Variant in definitions as Array:
			var definition: TechnologyDefinition = _coerce_definition(item)
			if definition == null:
				_configure_errors.append("definitions array contains an entry that is not a TechnologyDefinition.")
				continue
			_add_entry(definition)
	else:
		_configure_errors.append("definitions must be an Array or Dictionary.")


## Returns human-readable tree errors: structure, duplicate/empty ids, invalid
## definitions, unknown/self prerequisites, tier ordering and dependency cycles.
## Optional [param references] (`{"units": ..., "buildings": ...}` as Dictionary
## or Array of ids) additionally validates unlocked/required id references.
func validate_tree(references: Dictionary = {}) -> PackedStringArray:
	var errors: PackedStringArray = _configure_errors.duplicate()
	var seen_ids: Dictionary = {}
	for definition: TechnologyDefinition in _entries:
		var tech_id: StringName = definition.tech_id
		var id_text: String = String(tech_id)
		var is_first: bool = not seen_ids.has(tech_id)
		if is_first:
			seen_ids[tech_id] = true
		else:
			errors.append("duplicate technology id '%s'." % id_text)
		for message: String in definition.validate():
			errors.append("technology '%s': %s" % [id_text, message])
		if is_first:
			_validate_prerequisite_edges(definition, errors)
			_validate_references(definition, references, errors)
	_validate_cycles(errors)
	return errors


func is_valid() -> bool:
	return validate_tree().is_empty()


func get_definition(tech_id: StringName) -> TechnologyDefinition:
	return _definitions.get(tech_id) as TechnologyDefinition


func has_definition(tech_id: StringName) -> bool:
	return not String(tech_id).strip_edges().is_empty() and _definitions.has(tech_id)


## All registered ids in deterministic sorted order (empty ids are omitted).
func get_all_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for raw_id: Variant in _definitions.keys():
		var tech_id: StringName = raw_id as StringName
		if not String(tech_id).strip_edges().is_empty():
			ids.append(tech_id)
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return ids


## Copy of the direct prerequisites of [param tech_id]; empty when unknown.
func get_prerequisites(tech_id: StringName) -> Array[StringName]:
	var result: Array[StringName] = []
	var definition: TechnologyDefinition = get_definition(tech_id)
	if definition == null:
		return result
	for prerequisite: StringName in definition.get_all_prerequisite_ids():
		result.append(prerequisite)
	return result


## Direct prerequisites of [param tech_id] that are not yet in [param researched].
func get_missing_prerequisites(tech_id: StringName, researched: Array[StringName]) -> Array[StringName]:
	var missing: Array[StringName] = []
	for prerequisite: StringName in get_prerequisites(tech_id):
		if not researched.has(prerequisite) and not missing.has(prerequisite):
			missing.append(prerequisite)
	return missing


## Gate for starting research. Check order: unknown, already researched,
## missing prerequisite, missing building. Empty required_building is always met.
func can_research(
	tech_id: StringName,
	researched: Array[StringName],
	completed_buildings: Array[StringName]
) -> Dictionary:
	var definition: TechnologyDefinition = get_definition(tech_id)
	if definition == null or String(tech_id).strip_edges().is_empty():
		return {"ok": false, "reason": REASON_UNKNOWN_TECH}
	if researched.has(tech_id):
		return {"ok": false, "reason": REASON_ALREADY_RESEARCHED}
	if not get_missing_prerequisites(tech_id, researched).is_empty():
		return {"ok": false, "reason": REASON_MISSING_PREREQUISITE}
	var required: StringName = definition.required_building
	if not String(required).strip_edges().is_empty() and not completed_buildings.has(required):
		return {"ok": false, "reason": REASON_MISSING_BUILDING}
	return {"ok": true, "reason": REASON_OK}


## Ids that currently pass [method can_research], in sorted order.
func get_available_ids(
	researched: Array[StringName],
	completed_buildings: Array[StringName]
) -> Array[StringName]:
	var available: Array[StringName] = []
	for tech_id: StringName in get_all_ids():
		var result: Dictionary = can_research(tech_id, researched, completed_buildings)
		if bool(result.get("ok", false)):
			available.append(tech_id)
	return available


## Aggregated effects of [param researched]. Unknown ids and duplicate entries are
## ignored. Multipliers start at 1.0 and multiply together; additive keys start
## at 0.0 and sum. Every known effect key is present in the returned Dictionary.
func aggregate_effects(researched: Array[StringName]) -> Dictionary:
	var result: Dictionary = {}
	for key: String in TechnologyDefinition.MULTIPLIER_EFFECT_KEYS:
		result[key] = 1.0
	for key: String in TechnologyDefinition.ADDITIVE_EFFECT_KEYS:
		result[key] = 0.0
	var applied: Dictionary = {}
	for tech_id: StringName in researched:
		if applied.has(tech_id):
			continue
		applied[tech_id] = true
		var definition: TechnologyDefinition = get_definition(tech_id)
		if definition == null:
			continue
		for raw_key: Variant in definition.effects.keys():
			var key_type: int = typeof(raw_key)
			if key_type != TYPE_STRING and key_type != TYPE_STRING_NAME:
				continue
			var key: String = String(raw_key)
			if not result.has(key):
				continue
			var value: Variant = definition.effects[raw_key]
			if not TechnologyDefinition.is_effect_value_valid(key, value):
				continue
			if TechnologyDefinition.is_multiplier_key(key):
				result[key] = float(result[key]) * float(value)
			else:
				result[key] = float(result[key]) + float(value)
	return result


## Units unlocked by the researched technologies, sorted and unique.
func get_unlocked_unit_ids(researched: Array[StringName]) -> Array[StringName]:
	return _collect_unlocks(researched, true)


## Buildings unlocked by the researched technologies, sorted and unique.
func get_unlocked_building_ids(researched: Array[StringName]) -> Array[StringName]:
	return _collect_unlocks(researched, false)


## Unlock payload of a single technology: units, buildings and effect dictionary.
## Unknown ids yield empty unlocks and the neutral effect defaults.
func get_unlocks(tech_id: StringName) -> Dictionary:
	var units: Array[StringName] = []
	var buildings: Array[StringName] = []
	var effects: Dictionary = {}
	for key: String in TechnologyDefinition.MULTIPLIER_EFFECT_KEYS:
		effects[key] = 1.0
	for key: String in TechnologyDefinition.ADDITIVE_EFFECT_KEYS:
		effects[key] = 0.0
	var definition: TechnologyDefinition = get_definition(tech_id)
	if definition == null:
		return {"units": units, "buildings": buildings, "stat_modifiers": effects}
	for unit_id: StringName in definition.unlocked_units:
		if not units.has(unit_id):
			units.append(unit_id)
	for building_id: StringName in definition.unlocked_buildings:
		if not buildings.has(building_id):
			buildings.append(building_id)
	for key: String in definition.get_effect_keys():
		effects[key] = definition.get_effect_value(key)
	return {"units": units, "buildings": buildings, "stat_modifiers": effects}


## Sorted ids of technologies listing [param tech_id] as a prerequisite.
func get_direct_dependents(tech_id: StringName) -> Array[StringName]:
	var result: Array[StringName] = []
	if not has_definition(tech_id):
		return result
	for candidate_id: StringName in get_all_ids():
		if candidate_id == tech_id:
			continue
		var definition: TechnologyDefinition = get_definition(candidate_id)
		if definition != null and definition.get_all_prerequisite_ids().has(tech_id):
			result.append(candidate_id)
	return result


func _collect_unlocks(researched: Array[StringName], units: bool) -> Array[StringName]:
	var result: Array[StringName] = []
	for tech_id: StringName in researched:
		var definition: TechnologyDefinition = get_definition(tech_id)
		if definition == null:
			continue
		var ids: Array[StringName] = definition.unlocked_units if units else definition.unlocked_buildings
		for item_id: StringName in ids:
			if not String(item_id).strip_edges().is_empty() and not result.has(item_id):
				result.append(item_id)
	result.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return result


func _validate_references(definition: TechnologyDefinition, references: Dictionary, errors: PackedStringArray) -> void:
	var tech_id: StringName = definition.tech_id
	if String(tech_id).strip_edges().is_empty():
		return
	var building_refs: Variant = references.get("buildings", null)
	if building_refs != null:
		var required: StringName = definition.required_building
		if not String(required).strip_edges().is_empty() and not _reference_has(building_refs, required):
			errors.append("technology '%s' requires unknown building '%s'." % [String(tech_id), String(required)])
		for building_id: StringName in definition.unlocked_buildings:
			if not String(building_id).strip_edges().is_empty() and not _reference_has(building_refs, building_id):
				errors.append("technology '%s' unlocks unknown building '%s'." % [String(tech_id), String(building_id)])
	var unit_refs: Variant = references.get("units", null)
	if unit_refs != null:
		for unit_id: StringName in definition.unlocked_units:
			if not String(unit_id).strip_edges().is_empty() and not _reference_has(unit_refs, unit_id):
				errors.append("technology '%s' unlocks unknown unit '%s'." % [String(tech_id), String(unit_id)])


func _reference_has(reference_set: Variant, id: StringName) -> bool:
	if reference_set is Dictionary:
		return (reference_set as Dictionary).has(id)
	if reference_set is Array:
		return (reference_set as Array).has(id)
	return false


func _coerce_definition(value: Variant) -> TechnologyDefinition:
	if value is TechnologyDefinition:
		return value as TechnologyDefinition
	return null


func _add_entry(definition: TechnologyDefinition) -> void:
	_entries.append(definition)
	if not _definitions.has(definition.tech_id):
		_definitions[definition.tech_id] = definition


func _validate_prerequisite_edges(definition: TechnologyDefinition, errors: PackedStringArray) -> void:
	var tech_id: StringName = definition.tech_id
	if String(tech_id).strip_edges().is_empty():
		return
	var max_prerequisite_tier: int = 0
	var has_known_prerequisite: bool = false
	for prerequisite: StringName in definition.get_all_prerequisite_ids():
		if prerequisite == tech_id:
			errors.append("technology '%s' must not list itself as a prerequisite." % String(tech_id))
			continue
		var prerequisite_definition: TechnologyDefinition = get_definition(prerequisite)
		if prerequisite_definition == null:
			errors.append("technology '%s' has unknown prerequisite '%s'." % [
				String(tech_id), String(prerequisite),
			])
			continue
		has_known_prerequisite = true
		max_prerequisite_tier = maxi(max_prerequisite_tier, prerequisite_definition.tier)
	if has_known_prerequisite and definition.tier <= max_prerequisite_tier:
		errors.append("technology '%s' tier %d must be greater than prerequisite tier %d." % [
			String(tech_id), definition.tier, max_prerequisite_tier,
		])


func _validate_cycles(errors: PackedStringArray) -> void:
	# 1 = on the current DFS stack, 2 = fully explored.
	var colors: Dictionary = {}
	for tech_id: StringName in get_all_ids():
		if int(colors.get(tech_id, 0)) == 0:
			_visit_for_cycles(tech_id, colors, errors)


func _visit_for_cycles(tech_id: StringName, colors: Dictionary, errors: PackedStringArray) -> void:
	colors[tech_id] = 1
	var definition: TechnologyDefinition = get_definition(tech_id)
	if definition != null:
		for prerequisite: StringName in definition.get_all_prerequisite_ids():
			# Self-dependencies and unknown prerequisites are reported separately.
			if prerequisite == tech_id or get_definition(prerequisite) == null:
				continue
			var color: int = int(colors.get(prerequisite, 0))
			if color == 1:
				errors.append("technology prerequisite cycle detected involving '%s' and '%s'." % [
					String(tech_id), String(prerequisite),
				])
			elif color == 0:
				_visit_for_cycles(prerequisite, colors, errors)
	colors[tech_id] = 2
