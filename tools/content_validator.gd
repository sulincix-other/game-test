class_name ContentValidator
extends RefCounted
## Content integrity validator for every authored data resource under res://data.
##
## Two entry points:
## - [method validate_loaded]: pure validation of already-loaded resources
##   (Resource instances, {"path","resource"} wrappers or flat field fixtures)
##   plus optional registry maps. No filesystem access except icon existence.
## - [method validate_all]: full scan of res://data/**/*.tres, raw ext_resource
##   path checks, load checks, registry discovery (any `const *_FILES = {id: path}`
##   style dictionary in res://scripts) and [method validate_loaded].
##
## Field access is duck-typed so canonical and legacy field names both work
## while content definitions migrate (prerequisite_techs / prerequisites,
## resource_cost / wood_cost...). New data folders referenced by new registries
## are validated normally; folders no registry references produce warnings,
## never crashes.

const DEFAULT_DATA_ROOT: String = "res://data"
const REGISTRY_SCAN_ROOT: String = "res://scripts"
const MODEL_FACTORY_PATH: String = "res://scripts/presentation/content/placeholder_model_factory.gd"

const KIND_ID_FIELDS: Dictionary = {
	"unit": "unit_id",
	"building": "building_id",
	"hero": "hero_id",
	"technology": "tech_id",
	"age": "age_id",
	"worker_specialization": "specialization_id",
	"map": "map_id",
	"ability": "ability_id",
	"relic": "relic_id",
	"weather": "weather_id",
	"event": "event_id",
	"ai_profile": "profile_id",
	"nation": "nation_id",
}

const FOLDER_KINDS: Dictionary = {
	"units": "unit",
	"buildings": "building",
	"heroes": "hero",
	"worker_specializations": "worker_specialization",
	"ages": "age",
	"technologies": "technology",
	"maps": "map",
	"abilities": "ability",
	"relics": "relic",
	"weather": "weather",
	"events": "event",
	"ai_profiles": "ai_profile",
	"nations": "nation",
}

const ID_FIELD_TO_KIND: Dictionary = {
	# Nation first: a nation with a hero_id must still resolve as "nation".
	"nation_id": "nation",
	"unit_id": "unit",
	"building_id": "building",
	"hero_id": "hero",
	"tech_id": "technology",
	"age_id": "age",
	"specialization_id": "worker_specialization",
	"map_id": "map",
	"ability_id": "ability",
	"relic_id": "relic",
	"weather_id": "weather",
	"event_id": "event",
	"profile_id": "ai_profile",
	"ai_profile_id": "ai_profile",
}

const PREFIX_KINDS: Dictionary = {
	"unit": "unit",
	"building": "building",
	"hero": "hero",
	"tech": "technology",
	"technology": "technology",
	"age": "age",
	"worker": "worker_specialization",
	"spec": "worker_specialization",
	"map": "map",
	"ability": "ability",
	"relic": "relic",
	"weather": "weather",
	"event": "event",
	"ai_profile": "ai_profile",
	"profile": "ai_profile",
	"nation": "nation",
}

const SCRIPT_KINDS: Dictionary = {
	"unit": "unit",
	"building": "building",
	"hero": "hero",
	"technology": "technology",
	"age": "age",
	"worker_specialization": "worker_specialization",
	"map": "map",
	"ability": "ability",
	"relic": "relic",
	"weather": "weather",
	"map_event": "event",
	"event": "event",
	"ai_profile": "ai_profile",
	"nation": "nation",
}

var _model_keys: Dictionary = {}
var _model_keys_loaded: bool = false


## Full scan of [param data_root]: raw ext_resource checks, load checks, registry
## discovery and [method validate_loaded]. Returns the report Dictionary.
func validate_all(data_root: String = DEFAULT_DATA_ROOT) -> Dictionary:
	var files: Array[String] = _collect_files(data_root, ".tres")
	var raw_findings: Array[Dictionary] = []
	var records: Array = []
	var seen_paths: Dictionary = {}
	for path: String in files:
		for finding: Dictionary in _scan_tres_text(path):
			raw_findings.append(finding)
		if not ResourceLoader.exists(path):
			raw_findings.append(_finding("error", "missing_resource", "file is not importable (ResourceLoader.exists is false)", path))
			continue
		var resource: Resource = load(path) as Resource
		if resource == null:
			raw_findings.append(_finding("error", "load_failed", "load() returned null", path))
			continue
		seen_paths[path] = true
		records.append({"path": path, "resource": resource})

	var registry_maps: Array = _filter_registry_maps(_collect_registry_maps(), data_root)
	var report: Dictionary = validate_loaded(records, registry_maps)
	# Merge raw text findings ahead of the semantic findings.
	for finding: Dictionary in raw_findings:
		_add_finding(report, finding.severity, finding.code, finding.message, finding.path)
	report["counts"]["files"] = files.size()
	report["counts"]["loaded"] = records.size()
	report["counts"]["registries"] = registry_maps.size()
	var registry_entry_count: int = 0
	for registry_map: Dictionary in registry_maps:
		registry_entry_count += (registry_map.get("entries", {}) as Dictionary).size()
	report["counts"]["registry_entries"] = registry_entry_count
	report["counts"]["errors"] = (report["errors"] as Array).size()
	report["counts"]["warnings"] = (report["warnings"] as Array).size()
	report["counts"]["info"] = (report["info"] as Array).size()
	report["ok"] = (report["errors"] as Array).is_empty()
	_add_finding(
		report,
		"info",
		"scan_summary",
		"scanned %d .tres file(s) (%d loaded), %d registry map(s) with %d entry/entries" % [
			files.size(), records.size(), registry_maps.size(), registry_entry_count,
		],
		""
	)
	return report


## Recursively collects files ending with [param extension] under [param root], sorted.
func _collect_files(root: String, extension: String) -> Array[String]:
	var found: Array[String] = []
	_collect_files_recursive(root, extension, found)
	found.sort()
	return found


func _collect_files_recursive(directory_path: String, extension: String, found: Array[String]) -> void:
	var directory: DirAccess = DirAccess.open(directory_path)
	if directory == null:
		return
	directory.list_dir_begin()
	var entry: String = directory.get_next()
	while entry != "":
		if entry.begins_with("."):
			entry = directory.get_next()
			continue
		var full_path: String = "%s/%s" % [directory_path, entry]
		if directory.current_is_dir():
			_collect_files_recursive(full_path, extension, found)
		elif entry.ends_with(extension):
			found.append(full_path)
		entry = directory.get_next()
	directory.list_dir_end()


## Raw text scan: every [ext_resource ... path="res://..."] must exist on disk.
func _scan_tres_text(path: String) -> Array[Dictionary]:
	var findings: Array[Dictionary] = []
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		findings.append(_finding("error", "unreadable_file", "could not open file for reading", path))
		return findings
	var text: String = file.get_as_text()
	file.close()
	if text.strip_edges().is_empty():
		findings.append(_finding("error", "empty_file", "resource file is empty", path))
		return findings
	var pattern: RegEx = RegEx.new()
	pattern.compile("\\[ext_resource[^\\]]*?\\bpath=\"([^\"]+)\"")
	for match_result: RegExMatch in pattern.search_all(text):
		var ext_path: String = match_result.get_string(1)
		if ext_path.begins_with("res://") and not FileAccess.file_exists(ext_path) and not ResourceLoader.exists(ext_path):
			findings.append(_finding("error", "broken_ext_resource", "ext_resource path does not exist: %s" % ext_path, path))
	return findings


## Discovers registry dictionaries: any script constant Dictionary whose values are
## all `res://data/...tres` paths (e.g. UNIT_FILES, TECHNOLOGY_FILES, RELIC_FILES).
func _collect_registry_maps() -> Array:
	var maps: Array = []
	for script_path: String in _collect_files(REGISTRY_SCAN_ROOT, ".gd"):
		var file: FileAccess = FileAccess.open(script_path, FileAccess.READ)
		if file == null:
			continue
		var text: String = file.get_as_text()
		file.close()
		if not (text.contains("const ") and text.contains("res://data/") and text.contains(".tres")):
			continue
		var script: Script = load(script_path) as Script
		if script == null:
			continue
		var constants: Dictionary = script.get_script_constant_map()
		for raw_name: Variant in constants.keys():
			var entry_value: Variant = constants[raw_name]
			if not (entry_value is Dictionary):
				continue
			var entries: Dictionary = entry_value
			if entries.is_empty() or not _is_data_path_map(entries):
				continue
			var map_name: String = String(raw_name)
			maps.append({
				"name": map_name,
				"source": script_path,
				"kind": _registry_expected_kind(map_name),
				"entries": entries,
			})
	return maps


## Keeps only registry entries whose file lives under [param data_root], so a
## scan of an alternate fixture root is not polluted by real project registries.
func _filter_registry_maps(maps: Array, data_root: String) -> Array:
	var prefix: String = data_root if data_root.ends_with("/") else "%s/" % data_root
	var filtered: Array = []
	for raw_map: Variant in maps:
		var registry_map: Dictionary = raw_map
		var entries: Dictionary = registry_map.get("entries", {})
		var kept: Dictionary = {}
		for raw_key: Variant in entries.keys():
			if String(entries[raw_key]).begins_with(prefix):
				kept[raw_key] = entries[raw_key]
		if kept.is_empty():
			continue
		var copy: Dictionary = registry_map.duplicate()
		copy["entries"] = kept
		filtered.append(copy)
	return filtered


func _is_data_path_map(entries: Dictionary) -> bool:
	for raw_key: Variant in entries.keys():
		var value: Variant = entries[raw_key]
		if not (value is String):
			return false
		var text: String = value
		if not text.begins_with("res://") or not text.ends_with(".tres"):
			return false
	return true


func _registry_expected_kind(constant_name: String) -> String:
	var base: String = constant_name.to_upper()
	for suffix: String in ["_FILES", "_PATHS", "_REGISTRY", "_DEFINITIONS", "_LIST"]:
		if base.ends_with(suffix):
			base = base.substr(0, base.length() - suffix.length())
	if base.contains("SPECIALIZATION"):
		return "worker_specialization"
	if base.contains("AI_PROFILE") or base == "AI_PROFILES":
		return "ai_profile"
	if base.contains("UNIT"):
		return "unit"
	if base.contains("BUILDING"):
		return "building"
	if base.contains("AGE"):
		return "age"
	if base.contains("TECH"):
		return "technology"
	if base.contains("ABILITY"):
		return "ability"
	if base.contains("RELIC"):
		return "relic"
	if base.contains("WEATHER"):
		return "weather"
	if base.contains("EVENT"):
		return "event"
	if base.contains("HERO"):
		return "hero"
	if base.contains("MAP"):
		return "map"
	if base.contains("NATION"):
		return "nation"
	return ""


## Pure validation of already-loaded resources. Each array element may be:
## - a Resource instance (its resource_path is used when present),
## - a wrapper {"path": String, "resource": Resource, "kind": String (optional)},
## - a flat fixture Dictionary mirroring resource fields plus optional
##   "path"/"source", "kind" and "validate_errors" (Array of simulated validate() errors).
## [param registry_maps] mirrors [method _collect_registry_maps] entries:
## {"name", "source", "kind", "entries": {id: "res://data/...tres"}}.
func validate_loaded(resources: Array, registry_maps: Array = []) -> Dictionary:
	var report: Dictionary = _new_report()
	var records: Array = []
	for index: int in range(resources.size()):
		records.append(_make_record(resources[index], index))
	var by_id: Dictionary = {}
	var ids_by_kind: Dictionary = {}
	var model_factory_warned: bool = false
	for record: Dictionary in records:
		var target: Variant = record["target"]
		var kind: String = record["kind"]
		var path: String = record["path"]
		var id_text: String = record["id"]
		_report_validate_errors(report, target, path)
		if kind == "unknown":
			_add(report, "warning", "unknown_kind", "resource kind not recognised; basic checks only", path)
		elif id_text == "":
			_add(report, "error", "missing_id", "%s resource has an empty id" % kind, path)
		else:
			if by_id.has(id_text):
				_add(report, "error", "duplicate_id", "duplicate id '%s' (first defined at %s)" % [id_text, String((by_id[id_text] as Dictionary)["path"])], path)
			else:
				by_id[id_text] = record
			if not ids_by_kind.has(kind):
				ids_by_kind[kind] = {}
			(ids_by_kind[kind] as Dictionary)[id_text] = record
		if path.begins_with("res://data/"):
			var folder: String = path.get_base_dir().get_file()
			if FOLDER_KINDS.has(folder) and kind != "unknown" and kind != String(FOLDER_KINDS[folder]):
				_add(report, "error", "kind_folder_mismatch", "resource kind '%s' stored in folder '%s' (expected '%s')" % [kind, folder, String(FOLDER_KINDS[folder])], path)
		var icon_value: Variant = _field(record, "icon_path")
		if icon_value is String and not (icon_value as String).strip_edges().is_empty():
			var icon_text: String = (icon_value as String).strip_edges()
			if not FileAccess.file_exists(icon_text) and not ResourceLoader.exists(icon_text):
				_add(report, "error", "missing_icon", "icon_path points to missing file: %s" % icon_text, path)
		var model_value: Variant = _field(record, "model_key")
		if model_value != null and not String(model_value).strip_edges().is_empty():
			var model_key: String = String(model_value).strip_edges()
			if not _load_model_keys():
				if not model_factory_warned:
					model_factory_warned = true
					_add(report, "warning", "model_factory_unavailable", "PlaceholderModelFactory not loadable; model_key checks skipped", "")
			elif not _model_keys.has(model_key):
				_add(report, "error", "unknown_model_key", "model_key '%s' is unknown to PlaceholderModelFactory" % model_key, path)
	_report_references(report, records, ids_by_kind)
	_report_registries(report, records, registry_maps)
	_finalize_report(report, records)
	return report


func _report_validate_errors(report: Dictionary, target: Variant, path: String) -> void:
	if target is Object:
		var obj: Object = target
		if obj.has_method("validate"):
			var raw_errors: Variant = obj.call("validate")
			if raw_errors is PackedStringArray or raw_errors is Array:
				for message: Variant in raw_errors:
					_add(report, "error", "validation_failed", "validate(): %s" % String(message), path)
		else:
			_add(report, "warning", "no_validate", "resource has no validate() method; only structural checks applied", path)
	elif target is Dictionary:
		var fixture_errors: Variant = (target as Dictionary).get("validate_errors")
		if fixture_errors is PackedStringArray or fixture_errors is Array:
			for message: Variant in fixture_errors:
				_add(report, "error", "validation_failed", "validate(): %s" % String(message), path)


func _new_report() -> Dictionary:
	return {
		"ok": true,
		"errors": [],
		"warnings": [],
		"info": [],
		"findings": [],
		"counts": {"errors": 0, "warnings": 0, "info": 0, "resources": 0},
		"by_kind": {},
		"folders": {},
	}


func _finding(severity: String, code: String, message: String, path: String = "") -> Dictionary:
	return {"severity": severity, "code": code, "message": message, "path": path}


func _add(report: Dictionary, severity: String, code: String, message: String, path: String = "") -> void:
	_add_finding(report, severity, code, message, path)


func _add_finding(report: Dictionary, severity: String, code: String, message: String, path: String = "") -> void:
	var formatted: String = message if path.is_empty() else "%s: %s" % [path, message]
	(report["findings"] as Array).append({"severity": severity, "code": code, "message": message, "path": path, "text": formatted})
	match severity:
		"error":
			(report["errors"] as Array).append(formatted)
		"warning":
			(report["warnings"] as Array).append(formatted)
		_:
			(report["info"] as Array).append(formatted)


func _finalize_report(report: Dictionary, records: Array) -> void:
	var by_kind: Dictionary = {}
	var folders: Dictionary = {}
	for record: Dictionary in records:
		var kind: String = record["kind"]
		by_kind[kind] = int(by_kind.get(kind, 0)) + 1
		var path: String = record["path"]
		if path.begins_with("res://data/"):
			var folder: String = path.get_base_dir()
			if not folders.has(folder):
				folders[folder] = {"count": 0, "kinds": {}}
			var folder_info: Dictionary = folders[folder]
			folder_info["count"] = int(folder_info["count"]) + 1
			(folder_info["kinds"] as Dictionary)[kind] = int((folder_info["kinds"] as Dictionary).get(kind, 0)) + 1
	report["by_kind"] = by_kind
	report["folders"] = folders
	report["counts"]["resources"] = records.size()
	report["counts"]["errors"] = (report["errors"] as Array).size()
	report["counts"]["warnings"] = (report["warnings"] as Array).size()
	report["counts"]["info"] = (report["info"] as Array).size()
	report["ok"] = (report["errors"] as Array).is_empty()


func _make_record(item: Variant, index: int) -> Dictionary:
	var target: Variant = item
	var path: String = ""
	var explicit_kind: String = ""
	if item is Dictionary:
		var item_dict: Dictionary = item
		if item_dict.has("resource") and (item_dict["resource"] is Object or item_dict["resource"] is Dictionary):
			target = item_dict["resource"]
			path = String(item_dict.get("path", item_dict.get("source", "")))
			explicit_kind = String(item_dict.get("kind", ""))
		else:
			path = String(item_dict.get("path", item_dict.get("source", "fixture://%d" % index)))
			explicit_kind = String(item_dict.get("kind", ""))
	elif item is Object:
		if item is Resource:
			path = (item as Resource).resource_path
		if path.is_empty():
			path = "fixture://%d" % index
	var kind: String = _resolve_kind(target, explicit_kind, path)
	var id_text: String = _resolve_id(target, kind)
	return {"target": target, "path": path, "kind": kind, "id": id_text}


func _resolve_kind(target: Variant, explicit_kind: String, path: String) -> String:
	if explicit_kind != "":
		return explicit_kind
	for field_name: String in ID_FIELD_TO_KIND.keys():
		var value: Variant = _target_field(target, field_name)
		if value != null and not String(value).strip_edges().is_empty():
			return String(ID_FIELD_TO_KIND[field_name])
	var generic_field: String = _find_generic_id_field(target)
	if generic_field != "":
		var prefix: String = generic_field.substr(0, generic_field.length() - 3)
		return String(PREFIX_KINDS.get(prefix, prefix))
	var raw_id: String = _resolve_id(target, "")
	if raw_id.contains("."):
		var id_prefix: String = raw_id.get_slice(".", 0)
		if PREFIX_KINDS.has(id_prefix):
			return String(PREFIX_KINDS[id_prefix])
	if target is Object:
		var script: Variant = (target as Object).get_script()
		if script is Script:
			var base: String = String((script as Script).resource_path).get_file().get_basename()
			if base.ends_with("_definition"):
				base = base.substr(0, base.length() - "_definition".length())
			if SCRIPT_KINDS.has(base):
				return String(SCRIPT_KINDS[base])
			if base != "":
				return base
	if path.begins_with("res://data/"):
		var folder: String = path.get_base_dir().get_file()
		if FOLDER_KINDS.has(folder):
			return String(FOLDER_KINDS[folder])
	return "unknown"


func _resolve_id(target: Variant, kind: String) -> String:
	if kind != "" and KIND_ID_FIELDS.has(kind):
		var typed_value: Variant = _target_field(target, String(KIND_ID_FIELDS[kind]))
		if typed_value != null and not String(typed_value).strip_edges().is_empty():
			return String(typed_value).strip_edges()
	if target is Object and (target as Object).has_method("get_resource_id"):
		var resource_id: Variant = (target as Object).call("get_resource_id")
		if resource_id != null and not String(resource_id).strip_edges().is_empty():
			return String(resource_id).strip_edges()
	for field_name: String in ID_FIELD_TO_KIND.keys():
		var value: Variant = _target_field(target, field_name)
		if value != null and not String(value).strip_edges().is_empty():
			return String(value).strip_edges()
	var generic_field: String = _find_generic_id_field(target)
	if generic_field != "":
		return String(_target_field(target, generic_field)).strip_edges()
	if target is Dictionary:
		var id_value: Variant = (target as Dictionary).get("id")
		if id_value != null:
			return String(id_value).strip_edges()
	return ""


func _find_generic_id_field(target: Variant) -> String:
	var candidates: Array[String] = []
	if target is Dictionary:
		for raw_key: Variant in (target as Dictionary).keys():
			var key: String = String(raw_key)
			if key.ends_with("_id") and not candidates.has(key):
				candidates.append(key)
	elif target is Object:
		for property_info: Dictionary in (target as Object).get_property_list():
			var property_name: String = String(property_info.get("name", ""))
			if property_name.ends_with("_id") and not candidates.has(property_name):
				candidates.append(property_name)
	candidates.sort()
	for field_name: String in candidates:
		var value: Variant = _target_field(target, field_name)
		if value is StringName or value is String:
			if not String(value).strip_edges().is_empty():
				return field_name
	return ""


func _target_field(target: Variant, field_name: String) -> Variant:
	if target is Dictionary:
		return (target as Dictionary).get(field_name)
	if target is Object:
		return (target as Object).get(field_name)
	return null


func _field(record: Dictionary, field_name: String) -> Variant:
	return _target_field(record["target"], field_name)


func _id_list(record: Dictionary, field_name: String) -> Array[String]:
	var result: Array[String] = []
	var value: Variant = _field(record, field_name)
	if value is Array or value is PackedStringArray:
		for raw_item: Variant in value:
			if raw_item == null:
				continue
			var text: String = String(raw_item).strip_edges()
			if text != "":
				result.append(text)
	return result


func _requirement_list(record: Dictionary, canonical: String, legacy: String) -> Array[String]:
	var result: Array[String] = []
	for field_name: String in [canonical, legacy]:
		for item: String in _id_list(record, field_name):
			if not result.has(item):
				result.append(item)
	return result


func _report_references(report: Dictionary, records: Array, ids_by_kind: Dictionary) -> void:
	var unit_ids: Dictionary = ids_by_kind.get("unit", {})
	var building_ids: Dictionary = ids_by_kind.get("building", {})
	var tech_ids: Dictionary = ids_by_kind.get("technology", {})
	var ability_ids: Dictionary = ids_by_kind.get("ability", {})
	var relic_ids: Dictionary = ids_by_kind.get("relic", {})
	var age_ids: Dictionary = ids_by_kind.get("age", {})
	var tech_graph: Dictionary = {}
	for tech_id: String in tech_ids.keys():
		tech_graph[tech_id] = []
	var upgrade_graph: Dictionary = {}
	for record: Dictionary in records:
		var kind: String = record["kind"]
		var id_text: String = record["id"]
		var path: String = record["path"]
		for required_tech: String in _id_list(record, "required_techs"):
			if not tech_ids.has(required_tech):
				_add(report, "error", "unknown_required_tech", "%s '%s' requires unknown tech '%s'" % [kind, id_text, required_tech], path)
		var required_building: Variant = _field(record, "required_building")
		if required_building != null and not String(required_building).strip_edges().is_empty():
			var building_text: String = String(required_building).strip_edges()
			if not building_ids.has(building_text):
				_add(report, "error", "unknown_required_building", "%s '%s' requires unknown building '%s'" % [kind, id_text, building_text], path)
		if kind == "technology" and id_text != "":
			var deps: Array[String] = _requirement_list(record, "prerequisite_techs", "prerequisites")
			for extra_requirement: String in _id_list(record, "required_techs"):
				if tech_ids.has(extra_requirement) and not deps.has(extra_requirement):
					deps.append(extra_requirement)
			for dependency: String in deps:
				if not tech_ids.has(dependency):
					_add(report, "error", "unknown_prerequisite", "tech '%s' requires unknown tech '%s'" % [id_text, dependency], path)
				else:
					(tech_graph[id_text] as Array).append(dependency)
		if kind == "building" and id_text != "":
			for trained_unit: String in _id_list(record, "trains"):
				if not unit_ids.has(trained_unit):
					_add(report, "error", "unknown_trained_unit", "building '%s' trains unknown unit '%s'" % [id_text, trained_unit], path)
			var upgrades_to: Variant = _field(record, "upgrades_to")
			if upgrades_to != null and not String(upgrades_to).strip_edges().is_empty():
				var target_text: String = String(upgrades_to).strip_edges()
				if not building_ids.has(target_text):
					_add(report, "error", "unknown_upgrade_target", "building '%s' upgrades_to unknown building '%s'" % [id_text, target_text], path)
				else:
					upgrade_graph[id_text] = [target_text]
		for ability_id: String in _id_list(record, "ability_ids"):
			_check_optional_reference(report, record, "ability", ability_id, ability_ids, "ability_ids")
		var aura_id: Variant = _field(record, "aura_ability_id")
		if aura_id != null and not String(aura_id).strip_edges().is_empty():
			_check_optional_reference(report, record, "ability", String(aura_id).strip_edges(), ability_ids, "aura_ability_id")
		for relic_id: String in _id_list(record, "starting_relic_ids"):
			_check_optional_reference(report, record, "relic", relic_id, relic_ids, "starting_relic_ids")
		for profile_field: String in ["preferred_units", "train_priorities"]:
			for referenced_unit: String in _id_list(record, profile_field):
				if referenced_unit.begins_with("unit.") and not unit_ids.has(referenced_unit):
					_add(report, "error", "unknown_reference", "%s '%s' %s references unknown unit '%s'" % [kind, id_text, profile_field, referenced_unit], path)
		for profile_field: String in ["preferred_buildings", "build_priorities"]:
			for referenced_building: String in _id_list(record, profile_field):
				if referenced_building.begins_with("building.") and not building_ids.has(referenced_building):
					_add(report, "error", "unknown_reference", "%s '%s' %s references unknown building '%s'" % [kind, id_text, profile_field, referenced_building], path)
	_report_cycles(report, tech_graph, "tech_cycle", "cyclic tech prerequisites", tech_ids)
	_report_cycles(report, upgrade_graph, "building_upgrade_cycle", "cyclic building upgrade chain", building_ids)
	_report_building_prerequisites(report, building_ids)
	var nation_item_owner: Dictionary = _report_nation_references(report, records, ids_by_kind)
	if age_ids.is_empty():
		return
	var unlock_owner: Dictionary = {}
	var age_order_by_id: Dictionary = {}
	for record: Dictionary in records:
		if record["kind"] != "age" or record["id"] == "":
			continue
		var age_id: String = record["id"]
		var path: String = record["path"]
		var order_raw: Variant = _field(record, "order")
		age_order_by_id[age_id] = int(order_raw) if (order_raw is int or order_raw is float) else 0
		for required: String in _id_list(record, "required_buildings"):
			if not building_ids.has(required):
				_add(report, "error", "unknown_required_building", "age '%s' requires unknown building '%s'" % [age_id, required], path)
		var host_raw: Variant = _field(record, "host_building_id")
		if host_raw != null and not String(host_raw).strip_edges().is_empty():
			var host_text: String = String(host_raw).strip_edges()
			if not building_ids.has(host_text):
				_add(report, "error", "unknown_host_building", "age '%s' host_building_id requires unknown building '%s'" % [age_id, host_text], path)
		_check_age_unlocks(report, age_id, path, "unit", _id_list(record, "unlocked_units"), unit_ids, unlock_owner)
		_check_age_unlocks(report, age_id, path, "building", _id_list(record, "unlocked_buildings"), building_ids, unlock_owner)
		_check_age_unlocks(report, age_id, path, "technology", _id_list(record, "unlocked_technologies"), tech_ids, unlock_owner)
	# Host building of a technology must unlock no later than the technology's age.
	for record: Dictionary in records:
		if record["kind"] != "technology" or record["id"] == "":
			continue
		var required_host: Variant = _field(record, "required_building")
		if required_host == null or String(required_host).strip_edges().is_empty():
			continue
		var tech_id: String = record["id"]
		var host_building: String = String(required_host).strip_edges()
		if not unlock_owner.has(tech_id) or not unlock_owner.has(host_building):
			continue
		var tech_age: String = String(unlock_owner[tech_id])
		var host_age: String = String(unlock_owner[host_building])
		if tech_age == host_age:
			continue
		if int(age_order_by_id.get(host_age, 0)) > int(age_order_by_id.get(tech_age, 0)):
			_add(report, "error", "host_building_unlocks_late", "technology '%s' host building '%s' unlocks in age '%s' later than the technology's age '%s'" % [tech_id, host_building, host_age, tech_age], record["path"])
	var coverage: Array = [
		["unit", unit_ids], ["building", building_ids], ["technology", tech_ids],
	]
	for pair: Array in coverage:
		var label: String = String(pair[0])
		var known: Dictionary = pair[1]
		for item_id: String in known.keys():
			if unlock_owner.has(item_id):
				if nation_item_owner.has(item_id):
					_add(report, "error", "nation_item_in_age_list", "%s '%s' is nation-unique (nation '%s') and must not be unlocked by age '%s'" % [
						label, item_id, String(nation_item_owner[item_id]), String(unlock_owner[item_id]),
					], String((known[item_id] as Dictionary).get("path", "")))
			elif not nation_item_owner.has(item_id):
				var owner_path: String = String((known[item_id] as Dictionary).get("path", ""))
				_add(report, "error", "age_unlock_missing", "%s '%s' is not unlocked by any age" % [label, item_id], owner_path)


func _report_nation_references(report: Dictionary, records: Array, ids_by_kind: Dictionary) -> Dictionary:
	var unit_ids: Dictionary = ids_by_kind.get("unit", {})
	var building_ids: Dictionary = ids_by_kind.get("building", {})
	var age_ids: Dictionary = ids_by_kind.get("age", {})
	var nation_item_owner: Dictionary = {}
	for record: Dictionary in records:
		if record["kind"] != "nation" or record["id"] == "":
			continue
		var nation_id: String = record["id"]
		var nation_path: String = record["path"]
		var hero_value: Variant = _field(record, "hero_id")
		if hero_value != null and not String(hero_value).strip_edges().is_empty():
			var hero_text: String = String(hero_value).strip_edges()
			var hero_ids: Dictionary = ids_by_kind.get("hero", {})
			if not hero_ids.has(hero_text):
				_add(report, "error", "unknown_nation_hero", "nation '%s' hero_id references unknown hero '%s'" % [nation_id, hero_text], nation_path)
		var unlock_raw: Variant = _field(record, "unique_unlock_ages")
		var unlock_map: Dictionary = unlock_raw if unlock_raw is Dictionary else {}
		if unlock_raw != null and not (unlock_raw is Dictionary):
			_add(report, "error", "nation_unlock_ages_invalid", "nation '%s' unique_unlock_ages must be a Dictionary" % nation_id, nation_path)
		var declared: Dictionary = {}
		for field_name: String in ["unique_units", "unique_buildings"]:
			var is_unit: bool = field_name == "unique_units"
			var known: Dictionary = unit_ids if is_unit else building_ids
			var label: String = "unit" if is_unit else "building"
			for item_id: String in _id_list(record, field_name):
				declared[item_id] = true
				if not known.has(item_id):
					_add(report, "error", "unknown_nation_item", "nation '%s' %s references unknown %s '%s'" % [nation_id, field_name, label, item_id], nation_path)
				if not _dictionary_has_key_text(unlock_map, item_id):
					_add(report, "error", "nation_unlock_age_missing", "nation '%s' %s '%s' has no unique_unlock_ages entry" % [nation_id, label, item_id], nation_path)
				if nation_item_owner.has(item_id) and String(nation_item_owner[item_id]) != nation_id:
					_add(report, "error", "nation_item_duplicate", "%s '%s' is claimed by both nation '%s' and '%s'" % [label, item_id, String(nation_item_owner[item_id]), nation_id], nation_path)
				else:
					nation_item_owner[item_id] = nation_id
		for raw_key: Variant in unlock_map.keys():
			var item_key: String = String(raw_key)
			var age_key: String = String(unlock_map[raw_key]).strip_edges()
			var item_is_unit: bool = unit_ids.has(item_key)
			var item_known: bool = item_is_unit or building_ids.has(item_key)
			var label_text: String = "unit" if item_is_unit else "building"
			if not item_known:
				_add(report, "error", "unknown_nation_item", "nation '%s' unique_unlock_ages references unknown item '%s'" % [nation_id, item_key], nation_path)
			elif not declared.has(item_key):
				_add(report, "error", "nation_unlock_item_undeclared", "nation '%s' unique_unlock_ages lists '%s' which is missing from its unique lists" % [nation_id, item_key], nation_path)
			if not age_ids.has(age_key):
				_add(report, "error", "unknown_nation_unlock_age", "nation '%s' unique_unlock_ages['%s'] references unknown age '%s'" % [nation_id, item_key, age_key], nation_path)
			if item_known and not nation_item_owner.has(item_key):
				nation_item_owner[item_key] = nation_id
			elif item_known and String(nation_item_owner[item_key]) != nation_id:
				_add(report, "error", "nation_item_duplicate", "%s '%s' is claimed by both nation '%s' and '%s'" % [label_text, item_key, String(nation_item_owner[item_key]), nation_id], nation_path)
	return nation_item_owner


func _dictionary_has_key_text(table: Dictionary, key_text: String) -> bool:
	if table.has(key_text):
		return true
	for raw_key: Variant in table.keys():
		if String(raw_key) == key_text:
			return true
	return false


func _check_optional_reference(report: Dictionary, record: Dictionary, label: String, ref_id: String, known: Dictionary, field_name: String) -> void:
	if known.is_empty():
		_add(report, "warning", "unresolved_reference_pending", "%s '%s' %s references %s '%s' but no %s definitions are loaded" % [
			record["kind"], record["id"], field_name, label, ref_id, label,
		], record["path"])
	elif not known.has(ref_id):
		_add(report, "error", "unknown_reference", "%s '%s' %s references unknown %s '%s'" % [
			record["kind"], record["id"], field_name, label, ref_id,
		], record["path"])


func _check_age_unlocks(report: Dictionary, age_id: String, path: String, label: String, item_ids: Array[String], known: Dictionary, unlock_owner: Dictionary) -> void:
	for item_id: String in item_ids:
		if unlock_owner.has(item_id):
			if String(unlock_owner[item_id]) != age_id:
				_add(report, "error", "age_unlock_duplicate", "%s '%s' is unlocked by both '%s' and '%s'" % [
					label, item_id, String(unlock_owner[item_id]), age_id,
				], path)
		else:
			unlock_owner[item_id] = age_id
		if not known.has(item_id):
			_add(report, "error", "age_unlock_unknown", "age '%s' unlocks unknown %s '%s'" % [age_id, label, item_id], path)


## Runs the registry building prerequisite/role-summary graph validation over
## loaded BuildingDefinition records. Partial fixtures without the registry
## root building are skipped because they do not describe a complete graph.
func _report_building_prerequisites(report: Dictionary, building_ids: Dictionary) -> void:
	if not building_ids.has(String(SkirmishContentRegistry.ROOT_BUILDING_ID)):
		return
	var definitions: Dictionary = {}
	for raw_id: Variant in building_ids.keys():
		var record: Dictionary = building_ids[raw_id] as Dictionary
		var target: Variant = record.get("target")
		if target is BuildingDefinition:
			definitions[StringName(String(raw_id))] = target
	for message: String in SkirmishContentRegistry.get_building_prerequisite_errors(definitions):
		_add(report, "error", "building_prerequisite", message, _prerequisite_error_path(message, building_ids))


## Attributes a prerequisite error to the building mentioned first (deepest id
## on ties) because registry messages always name the offending building first.
func _prerequisite_error_path(message: String, building_ids: Dictionary) -> String:
	var keys: Array = building_ids.keys()
	keys.sort()
	var best_id: String = ""
	var best_index: int = -1
	for raw_id: Variant in keys:
		var id_text: String = String(raw_id)
		var found: int = message.find(id_text)
		if found < 0:
			continue
		if best_index < 0 or found < best_index or (found == best_index and id_text.length() > best_id.length()):
			best_index = found
			best_id = id_text
	if best_id.is_empty():
		return ""
	return String((building_ids[best_id] as Dictionary).get("path", ""))


func _report_cycles(report: Dictionary, graph: Dictionary, code: String, label: String, known: Dictionary) -> void:
	var seen_cycles: Dictionary = {}
	for cycle: Array in _find_cycles(graph):
		var nodes: Array[String] = []
		for raw_node: Variant in cycle:
			var node: String = String(raw_node)
			if not nodes.has(node):
				nodes.append(node)
		nodes.sort()
		var key: String = ",".join(PackedStringArray(nodes))
		if seen_cycles.has(key):
			continue
		seen_cycles[key] = true
		var first_node: String = String(cycle[0])
		var path: String = String((known.get(first_node, {}) as Dictionary).get("path", ""))
		_add(report, "error", code, "%s: %s" % [label, " -> ".join(PackedStringArray(cycle))], path)


# DFS with three-colour marking; returns every back-edge cycle as [a, b, ..., a].
func _find_cycles(graph: Dictionary) -> Array:
	var state: Dictionary = {}
	var stack: Array[String] = []
	var cycles: Array = []
	var nodes: Array = graph.keys()
	nodes.sort()
	for raw_node: Variant in nodes:
		var node: String = String(raw_node)
		if int(state.get(node, 0)) == 0:
			_dfs_cycles(node, graph, state, stack, cycles)
	return cycles


func _dfs_cycles(node: String, graph: Dictionary, state: Dictionary, stack: Array[String], cycles: Array) -> void:
	state[node] = 1
	stack.append(node)
	var dependencies: Array = graph.get(node, [])
	for raw_dependency: Variant in dependencies:
		var dependency: String = String(raw_dependency)
		if not graph.has(dependency):
			continue
		var dependency_state: int = int(state.get(dependency, 0))
		if dependency_state == 0:
			_dfs_cycles(dependency, graph, state, stack, cycles)
		elif dependency_state == 1:
			var start_index: int = stack.find(dependency)
			if start_index >= 0:
				var cycle: Array = stack.slice(start_index)
				cycle.append(dependency)
				cycles.append(cycle)
	stack.pop_back()
	state[node] = 2


func _report_registries(report: Dictionary, records: Array, registry_maps: Array) -> void:
	if registry_maps.is_empty():
		_add(report, "info", "no_registries", "no registry maps supplied; registry coverage checks skipped", "")
		return
	var by_path: Dictionary = {}
	for record: Dictionary in records:
		var record_path: String = record["path"]
		if record_path.begins_with("res://"):
			by_path[record_path] = record
	var covered_folders: Dictionary = {}
	var registered_paths: Dictionary = {}
	var path_owner: Dictionary = {}
	for raw_map: Variant in registry_maps:
		if not (raw_map is Dictionary):
			continue
		var registry_map: Dictionary = raw_map
		var map_name: String = String(registry_map.get("name", "REGISTRY"))
		var source: String = String(registry_map.get("source", ""))
		var expected_kind: String = String(registry_map.get("kind", ""))
		var entries: Dictionary = registry_map.get("entries", {})
		for raw_key: Variant in entries.keys():
			var key: String = String(raw_key)
			var target_path: String = String(entries[raw_key])
			registered_paths[target_path] = true
			var folder: String = target_path.get_base_dir()
			if not covered_folders.has(folder):
				covered_folders[folder] = []
			var names: Array = covered_folders[folder]
			if not names.has(map_name):
				names.append(map_name)
			if path_owner.has(target_path) and String(path_owner[target_path]) != "%s:%s" % [map_name, key]:
				_add(report, "error", "registry_duplicate_path", "registry %s registers %s more than once (also as %s)" % [target_path, "%s:%s" % [map_name, key], String(path_owner[target_path])], source)
			else:
				path_owner[target_path] = "%s:%s" % [map_name, key]
			if not by_path.has(target_path):
				_add(report, "error", "registry_missing_file", "registry %s key '%s' points to missing or unloadable file %s" % [map_name, key, target_path], source)
				continue
			var record: Dictionary = by_path[target_path]
			if String(record["id"]) != key:
				_add(report, "error", "registry_id_mismatch", "registry %s key '%s' points to %s whose declared id is '%s'" % [map_name, key, target_path, String(record["id"])], source)
			if expected_kind != "" and String(record["kind"]) != expected_kind:
				_add(report, "error", "registry_kind_mismatch", "registry %s key '%s' expects kind '%s' but %s is '%s'" % [map_name, key, expected_kind, target_path, String(record["kind"])], source)
	var covered_keys: Array = covered_folders.keys()
	covered_keys.sort()
	for folder: String in covered_keys:
		var map_names: Array = covered_folders[folder]
		_add(report, "info", "registry_coverage", "folder %s is covered by registry map(s): %s" % [folder, ", ".join(PackedStringArray(map_names))], "")
	var folder_counts: Dictionary = {}
	for record: Dictionary in records:
		var record_path: String = record["path"]
		if not record_path.begins_with("res://data/"):
			continue
		var folder: String = record_path.get_base_dir()
		if covered_folders.has(folder):
			if not registered_paths.has(record_path):
				_add(report, "error", "registry_unregistered_file", "data file is not registered in any registry covering %s (%s)" % [folder, ", ".join(PackedStringArray(covered_folders[folder]))], record_path)
		else:
			folder_counts[folder] = int(folder_counts.get(folder, 0)) + 1
	var uncovered_keys: Array = folder_counts.keys()
	uncovered_keys.sort()
	for folder: String in uncovered_keys:
		_add(report, "warning", "uncovered_folder", "content folder %s is not covered by any registry (%d resource(s) validated with basic checks)" % [folder, int(folder_counts[folder])], folder)


func _load_model_keys() -> bool:
	if _model_keys_loaded:
		return not _model_keys.is_empty()
	_model_keys_loaded = true
	if not FileAccess.file_exists(MODEL_FACTORY_PATH):
		return false
	var script: Script = load(MODEL_FACTORY_PATH) as Script
	if script == null:
		return false
	var constants: Dictionary = script.get_script_constant_map()
	for list_name: String in ["CHARACTER_KEYS", "STRUCTURE_KEYS", "RESOURCE_KEYS"]:
		var values: Variant = constants.get(list_name)
		if values is Array:
			for raw_key: Variant in values:
				_model_keys[String(raw_key)] = true
	return not _model_keys.is_empty()


## Formats a report as human-readable multi-line text.
func format_report(report: Dictionary) -> String:
	var lines: PackedStringArray = PackedStringArray()
	var counts: Dictionary = report.get("counts", {})
	lines.append("Content validation: %s" % ("PASS" if bool(report.get("ok", false)) else "FAIL"))
	lines.append("Resources: %d | files: %d | loaded: %d | registries: %d (%d entries)" % [
		int(counts.get("resources", 0)), int(counts.get("files", 0)), int(counts.get("loaded", 0)),
		int(counts.get("registries", 0)), int(counts.get("registry_entries", 0)),
	])
	var by_kind: Dictionary = report.get("by_kind", {})
	var kind_keys: Array = by_kind.keys()
	kind_keys.sort()
	var kind_parts: PackedStringArray = PackedStringArray()
	for kind: Variant in kind_keys:
		kind_parts.append("%s=%d" % [String(kind), int(by_kind[kind])])
	lines.append("By kind: %s" % ", ".join(kind_parts))
	var findings: Array = report.get("findings", [])
	var error_count: int = 0
	var warning_count: int = 0
	var info_count: int = 0
	for raw_finding: Variant in findings:
		var finding: Dictionary = raw_finding
		match String(finding.get("severity", "")):
			"error":
				error_count += 1
			"warning":
				warning_count += 1
			_:
				info_count += 1
	lines.append("Findings: %d error(s), %d warning(s), %d info" % [error_count, warning_count, info_count])
	for severity: String in ["error", "warning", "info"]:
		var heading: String = "%sS:" % severity.to_upper() if severity != "info" else "INFO:"
		lines.append(heading)
		var printed: int = 0
		for raw_finding: Variant in findings:
			var finding: Dictionary = raw_finding
			if String(finding.get("severity", "")) != severity:
				continue
			var text: String = String(finding.get("text", finding.get("message", "")))
			lines.append("  [%s] %s" % [String(finding.get("code", "")), text])
			printed += 1
		if printed == 0:
			lines.append("  (none)")
	return "\n".join(lines)
