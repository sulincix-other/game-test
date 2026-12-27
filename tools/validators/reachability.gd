extends RefCounted
## Content reachability checks (P1-11): every shared unit must be trainable
## through an obtainable building, every shared building must be buildable
## (unlocked by an age) or reachable through an upgrades_to chain from one,
## and AI build-plan ids must exist in the trusted building registry.
##
## Read-only over loaded records; never edits data or AI scripts.

const AI_CONTROLLER_PATH: String = "res://scripts/ai/skirmish_ai_controller.gd"


## Reads the AI controller's BUILD_PLAN constant (read-only) so reachability can
## verify every planned building id exists in the registry. A missing or
## temporarily unloadable controller yields a null id list (warning, not error).
static func collect_ai_plan_options(controller_path: String = AI_CONTROLLER_PATH) -> Dictionary:
	if not FileAccess.file_exists(controller_path):
		return {"ai_build_plan_ids": null, "ai_source": controller_path}
	var script: Script = load(controller_path) as Script
	if script == null:
		return {"ai_build_plan_ids": null, "ai_source": controller_path}
	var constants: Dictionary = script.get_script_constant_map()
	if not constants.has("BUILD_PLAN"):
		return {"ai_build_plan_ids": null, "ai_source": controller_path}
	var raw_plan: Variant = constants.get("BUILD_PLAN")
	var ids: Array = []
	if raw_plan is Array:
		for raw_entry: Variant in raw_plan:
			if raw_entry is Dictionary and (raw_entry as Dictionary).has("id"):
				ids.append(String((raw_entry as Dictionary)["id"]))
			elif raw_entry is String or raw_entry is StringName:
				ids.append(String(raw_entry))
	elif raw_plan is Dictionary:
		for raw_key: Variant in (raw_plan as Dictionary).keys():
			ids.append(String(raw_key))
	return {"ai_build_plan_ids": ids, "ai_source": controller_path}


## Validates nation unique unit/building claims and returns an item_id -> nation_id
## map used by age-unlock and reachability checks.
func report_nation_references(validator: Object, report: Dictionary, records: Array, ids_by_kind: Dictionary) -> Dictionary:
	var unit_ids: Dictionary = ids_by_kind.get("unit", {})
	var building_ids: Dictionary = ids_by_kind.get("building", {})
	var age_ids: Dictionary = ids_by_kind.get("age", {})
	var nation_item_owner: Dictionary = {}
	for raw_record: Variant in records:
		var record: Dictionary = raw_record
		if String(record["kind"]) != "nation" or String(record["id"]) == "":
			continue
		var nation_id: String = String(record["id"])
		var nation_path: String = String(record["path"])
		var hero_value: Variant = _field(record, "hero_id")
		if hero_value != null and not String(hero_value).strip_edges().is_empty():
			var hero_text: String = String(hero_value).strip_edges()
			var hero_ids: Dictionary = ids_by_kind.get("hero", {})
			if not hero_ids.has(hero_text):
				_add(validator, report, "error", "unknown_nation_hero", "nation '%s' hero_id references unknown hero '%s'" % [nation_id, hero_text], nation_path)
		var unlock_raw: Variant = _field(record, "unique_unlock_ages")
		var unlock_map: Dictionary = unlock_raw if unlock_raw is Dictionary else {}
		if unlock_raw != null and not (unlock_raw is Dictionary):
			_add(validator, report, "error", "nation_unlock_ages_invalid", "nation '%s' unique_unlock_ages must be a Dictionary" % nation_id, nation_path)
		var declared: Dictionary = {}
		for field_name: String in ["unique_units", "unique_buildings"]:
			var is_unit: bool = field_name == "unique_units"
			var known: Dictionary = unit_ids if is_unit else building_ids
			var label: String = "unit" if is_unit else "building"
			for item_id: String in _id_list(record, field_name):
				declared[item_id] = true
				if not known.has(item_id):
					_add(validator, report, "error", "unknown_nation_item", "nation '%s' %s references unknown %s '%s'" % [nation_id, field_name, label, item_id], nation_path)
				if not _dictionary_has_key_text(unlock_map, item_id):
					_add(validator, report, "error", "nation_unlock_age_missing", "nation '%s' %s '%s' has no unique_unlock_ages entry" % [nation_id, label, item_id], nation_path)
				if nation_item_owner.has(item_id) and String(nation_item_owner[item_id]) != nation_id:
					_add(validator, report, "error", "nation_item_duplicate", "%s '%s' is claimed by both nation '%s' and '%s'" % [label, item_id, String(nation_item_owner[item_id]), nation_id], nation_path)
				else:
					nation_item_owner[item_id] = nation_id
		for raw_key: Variant in unlock_map.keys():
			var item_key: String = String(raw_key).strip_edges()
			var age_key: String = String(unlock_map[raw_key]).strip_edges()
			var item_is_unit: bool = unit_ids.has(item_key)
			var item_known: bool = item_is_unit or building_ids.has(item_key)
			var label_text: String = "unit" if item_is_unit else "building"
			if not item_known:
				_add(validator, report, "error", "unknown_nation_item", "nation '%s' unique_unlock_ages references unknown item '%s'" % [nation_id, item_key], nation_path)
			elif not declared.has(item_key):
				_add(validator, report, "error", "nation_unlock_item_undeclared", "nation '%s' unique_unlock_ages lists '%s' which is missing from its unique lists" % [nation_id, item_key], nation_path)
			if not age_ids.has(age_key):
				_add(validator, report, "error", "unknown_nation_unlock_age", "nation '%s' unique_unlock_ages['%s'] references unknown age '%s'" % [nation_id, item_key, age_key], nation_path)
			if item_known and not nation_item_owner.has(item_key):
				nation_item_owner[item_key] = nation_id
			elif item_known and String(nation_item_owner[item_key]) != nation_id:
				_add(validator, report, "error", "nation_item_duplicate", "%s '%s' is claimed by both nation '%s' and '%s'" % [label_text, item_key, String(nation_item_owner[item_key]), nation_id], nation_path)
	return nation_item_owner


func _dictionary_has_key_text(table: Dictionary, key_text: String) -> bool:
	for raw_key: Variant in table.keys():
		if String(raw_key) == key_text:
			return true
	return false


func validate(validator: Object, report: Dictionary, records: Array, ids_by_kind: Dictionary, options: Dictionary = {}) -> void:
	var unit_ids: Dictionary = ids_by_kind.get("unit", {})
	var building_ids: Dictionary = ids_by_kind.get("building", {})
	var age_ids: Dictionary = ids_by_kind.get("age", {})
	var nation_marks: Dictionary = _collect_nation_marks(records)
	var nation_units: Dictionary = nation_marks["units"]
	var nation_buildings: Dictionary = nation_marks["buildings"]
	var age_unlocked_buildings: Dictionary = _collect_age_unlocked_buildings(records)
	var obtainable_buildings: Dictionary = _collect_obtainable_buildings(records, age_ids, age_unlocked_buildings, nation_buildings)
	_check_units(validator, report, records, unit_ids, building_ids, obtainable_buildings, nation_units)
	_check_buildings(validator, report, records, building_ids, age_ids, age_unlocked_buildings, obtainable_buildings, nation_buildings)
	_check_ai_plan(validator, report, options, building_ids)


func _add(validator: Object, report: Dictionary, severity: String, code: String, message: String, path: String) -> void:
	validator.call("_add", report, severity, code, message, path)


func _field(record: Dictionary, field_name: String) -> Variant:
	var target: Variant = record["target"]
	if target is Dictionary:
		return (target as Dictionary).get(field_name)
	if target is Object:
		return (target as Object).get(field_name)
	return null


func _id_list(record: Dictionary, field_name: String) -> Array[String]:
	var result: Array[String] = []
	var value: Variant = _field(record, field_name)
	if value is Array or value is PackedStringArray:
		for raw_item: Variant in value:
			if raw_item == null:
				continue
			var text: String = String(raw_item).strip_edges()
			if not text.is_empty():
				result.append(text)
	return result


func _collect_nation_marks(records: Array) -> Dictionary:
	var units: Dictionary = {}
	var buildings: Dictionary = {}
	for raw_record: Variant in records:
		var record: Dictionary = raw_record
		if String(record["kind"]) != "nation":
			continue
		for item_id: String in _id_list(record, "unique_units"):
			units[item_id] = String(record["id"])
		for item_id: String in _id_list(record, "unique_buildings"):
			buildings[item_id] = String(record["id"])
		var unlock_value: Variant = _field(record, "unique_unlock_ages")
		if unlock_value is Dictionary:
			for raw_key: Variant in (unlock_value as Dictionary).keys():
				var key: String = String(raw_key).strip_edges()
				if units.has(key) or buildings.has(key):
					continue
				if key.begins_with("unit."):
					units[key] = String(record["id"])
				elif key.begins_with("building."):
					buildings[key] = String(record["id"])
	return {"units": units, "buildings": buildings}


func _collect_age_unlocked_buildings(records: Array) -> Dictionary:
	var unlocked: Dictionary = {}
	for raw_record: Variant in records:
		var record: Dictionary = raw_record
		if String(record["kind"]) != "age":
			continue
		for item_id: String in _id_list(record, "unlocked_buildings"):
			unlocked[item_id] = true
	return unlocked


## Buildings obtainable by a player: age-unlocked shared buildings, anything
## reachable from them through upgrades_to chains, and nation-unique buildings.
func _collect_obtainable_buildings(records: Array, age_ids: Dictionary, age_unlocked: Dictionary, nation_buildings: Dictionary) -> Dictionary:
	var obtainable: Dictionary = {}
	if not age_ids.is_empty():
		for raw_id: Variant in age_unlocked.keys():
			obtainable[String(raw_id)] = true
		var upgrades: Dictionary = {}
		for raw_record: Variant in records:
			var record: Dictionary = raw_record
			if String(record["kind"]) != "building":
				continue
			var upgrades_to: Variant = _field(record, "upgrades_to")
			if upgrades_to != null and not String(upgrades_to).strip_edges().is_empty():
				upgrades[String(record["id"])] = String(upgrades_to).strip_edges()
		var changed: bool = true
		while changed:
			changed = false
			for raw_id: Variant in obtainable.keys():
				var target_id: String = String(upgrades.get(String(raw_id), ""))
				if target_id != "" and not obtainable.has(target_id):
					obtainable[target_id] = true
					changed = true
	for raw_id: Variant in nation_buildings.keys():
		obtainable[String(raw_id)] = true
	return obtainable


func _check_units(
	validator: Object, report: Dictionary, records: Array, unit_ids: Dictionary,
	building_ids: Dictionary, obtainable_buildings: Dictionary, nation_units: Dictionary
) -> void:
	if building_ids.is_empty() or unit_ids.is_empty():
		return
	var trainers: Dictionary = {}
	for raw_record: Variant in records:
		var record: Dictionary = raw_record
		if String(record["kind"]) != "building":
			continue
		var building_id: String = String(record["id"])
		for unit_id: String in _id_list(record, "trains"):
			if not trainers.has(unit_id):
				trainers[unit_id] = []
			(trainers[unit_id] as Array).append(building_id)
	var unit_keys: Array = unit_ids.keys()
	unit_keys.sort()
	for raw_unit_id: Variant in unit_keys:
		var unit_id: String = String(raw_unit_id)
		var path: String = String((unit_ids[unit_id] as Dictionary).get("path", ""))
		var unit_trainers: Array = trainers.get(unit_id, [])
		if unit_trainers.is_empty():
			var owner_note: String = " (nation-unique '%s')" % String(nation_units[unit_id]) if nation_units.has(unit_id) else ""
			_add(validator, report, "error", "unit_untrainable", "unit '%s' is not trained by any building%s" % [unit_id, owner_note], path)
			continue
		var trainer_ok: bool = false
		for raw_trainer: Variant in unit_trainers:
			if obtainable_buildings.has(String(raw_trainer)):
				trainer_ok = true
				break
		if not trainer_ok:
			_add(validator, report, "error", "unit_trainer_unobtainable", "unit '%s' is only trained by unobtainable building(s): %s" % [unit_id, ", ".join(PackedStringArray(unit_trainers.map(func(item: Variant) -> String: return String(item))))], path)


func _check_buildings(
	validator: Object, report: Dictionary, _records: Array, building_ids: Dictionary,
	age_ids: Dictionary, age_unlocked_buildings: Dictionary, obtainable_buildings: Dictionary,
	nation_buildings: Dictionary
) -> void:
	if age_ids.is_empty():
		return
	var building_keys: Array = building_ids.keys()
	building_keys.sort()
	for raw_building_id: Variant in building_keys:
		var building_id: String = String(raw_building_id)
		if obtainable_buildings.has(building_id):
			continue
		var path: String = String((building_ids[building_id] as Dictionary).get("path", ""))
		if nation_buildings.has(building_id):
			_add(validator, report, "error", "building_nation_unreachable", "nation-unique building '%s' is claimed by nation '%s' but has no unlock path" % [building_id, String(nation_buildings[building_id])], path)
		else:
			_add(validator, report, "error", "building_unobtainable", "building '%s' is neither unlocked by any age nor reachable through an upgrades_to chain" % building_id, path)
	if age_unlocked_buildings.is_empty():
		_add(validator, report, "warning", "no_age_unlocked_buildings", "no age unlocks any building; buildability graph cannot be rooted", "")


func _check_ai_plan(validator: Object, report: Dictionary, options: Dictionary, building_ids: Dictionary) -> void:
	if not options.has("ai_build_plan_ids"):
		return
	var raw_ids: Variant = options.get("ai_build_plan_ids")
	if not (raw_ids is Array or raw_ids is PackedStringArray):
		_add(validator, report, "warning", "ai_plan_unavailable", "AI build-plan ids could not be discovered; AI plan reachability check skipped", AI_CONTROLLER_PATH)
		return
	var source: String = String(options.get("ai_source", AI_CONTROLLER_PATH))
	var checked: int = 0
	for raw_id: Variant in raw_ids:
		var id_text: String = String(raw_id).strip_edges()
		if id_text.is_empty():
			continue
		checked += 1
		if not building_ids.has(id_text):
			_add(validator, report, "error", "ai_plan_unknown_id", "AI build plan references unknown building '%s'" % id_text, source)
	_add(validator, report, "info", "ai_plan_coverage", "AI build plan checked %d building id(s) against the registry" % checked, "")
