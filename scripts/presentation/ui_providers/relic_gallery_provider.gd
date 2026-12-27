class_name RelicGalleryProvider
extends RefCounted
## Optional relic gallery data provider for collection/codex panels.
##
## Scans `res://data/relics` for `.tres` definitions and reads them through
## duck-typed property/method access, so it works whether or not the relic
## domain class (and its canonical fields) exist yet. Missing directory or
## unloadable resources simply yield an empty gallery.

const RELIC_DIRECTORY: String = "res://data/relics"
const MAX_FILES: int = 256
const MODIFIER_KEYS: Array[String] = ["stat_modifiers", "effects", "bonuses", "global_bonuses", "modifiers"]
const ID_KEYS: Array[String] = ["relic_id", "resource_id", "id"]

var _directory: String = RELIC_DIRECTORY
var _entries: Array[Dictionary] = []
var _by_id: Dictionary = {}
var _loaded: bool = false


func _init(directory_path: String = RELIC_DIRECTORY) -> void:
	if not directory_path.strip_edges().is_empty():
		_directory = directory_path


## Re-scans the relic directory. Safe to call after content hot reloads.
func refresh() -> void:
	_entries.clear()
	_by_id.clear()
	_loaded = true
	var dir: DirAccess = DirAccess.open(_directory)
	if dir == null:
		return
	var filenames: Array[String] = []
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while entry != "" and filenames.size() < MAX_FILES:
		if not dir.current_is_dir() and entry.ends_with(".tres"):
			filenames.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	filenames.sort()
	for filename: String in filenames:
		var path: String = "%s/%s" % [_directory, filename]
		if not ResourceLoader.exists(path):
			continue
		var resource: Resource = load(path) as Resource
		if resource == null:
			continue
		var parsed: Dictionary = _parse_relic(resource, filename)
		var relic_id: StringName = parsed["id"] as StringName
		if relic_id == &"" or _by_id.has(relic_id):
			continue
		_entries.append(parsed)
		_by_id[relic_id] = parsed
	_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return String(a["id"]) < String(b["id"])
	)


func is_available() -> bool:
	return DirAccess.open(_directory) != null


func get_count() -> int:
	_ensure_loaded()
	return _entries.size()


func has_relic(relic_id: StringName) -> bool:
	_ensure_loaded()
	return _by_id.has(relic_id)


## Gallery entries sorted by id; each entry reports `owned` for [param owned_ids].
func get_relics(owned_ids: Array[StringName] = []) -> Array[Dictionary]:
	_ensure_loaded()
	var owned: Dictionary = {}
	for relic_id: StringName in owned_ids:
		owned[relic_id] = true
	var result: Array[Dictionary] = []
	for entry: Dictionary in _entries:
		var copy: Dictionary = entry.duplicate(true)
		copy["owned"] = owned.has(entry["id"] as StringName)
		result.append(copy)
	return result


## Single gallery entry (with `owned`), or an empty Dictionary when unknown.
func get_relic(relic_id: StringName, owned_ids: Array[StringName] = []) -> Dictionary:
	_ensure_loaded()
	if not _by_id.has(relic_id):
		return {}
	var copy: Dictionary = (_by_id[relic_id] as Dictionary).duplicate(true)
	copy["owned"] = owned_ids.has(relic_id)
	return copy


func _ensure_loaded() -> void:
	if not _loaded:
		refresh()


func _parse_relic(resource: Resource, filename: String) -> Dictionary:
	var id: StringName = &""
	if resource.has_method("get_resource_id"):
		id = StringName(resource.call("get_resource_id"))
	if id == &"":
		for key: String in ID_KEYS:
			var value: Variant = resource.get(key)
			if (value is StringName or value is String) and String(value).strip_edges() != "":
				id = StringName(value)
				break
	if id == &"":
		id = StringName(filename.get_basename())
	var display_name: String = String(id)
	if resource.has_method("get_display_name"):
		var resolved_name: String = String(resource.call("get_display_name")).strip_edges()
		if not resolved_name.is_empty():
			display_name = resolved_name
	else:
		var raw_name: Variant = resource.get("display_name")
		if raw_name is String and not (raw_name as String).strip_edges().is_empty():
			display_name = (raw_name as String).strip_edges()
	var description: String = ""
	if resource.has_method("get_description"):
		var resolved_description: Variant = resource.call("get_description")
		if resolved_description is String:
			description = resolved_description as String
	else:
		var raw_description: Variant = resource.get("description")
		if raw_description is String:
			description = raw_description as String
	var modifiers: Dictionary = {}
	for key: String in MODIFIER_KEYS:
		var value: Variant = resource.get(key)
		if value is Dictionary and not (value as Dictionary).is_empty():
			modifiers = (value as Dictionary).duplicate(true)
			break
	var rarity: String = ""
	var raw_rarity: Variant = resource.get("rarity")
	if raw_rarity is StringName or raw_rarity is String:
		rarity = String(raw_rarity)
	return {
		"id": id,
		"display_name": display_name,
		"description": description,
		"icon_path": _string_field(resource, "icon_path", ""),
		"tags": _string_name_array(resource.get("tags")),
		"stat_modifiers": modifiers,
		"rarity": rarity,
		"source_path": resource.resource_path,
		"definition": resource,
	}


static func _string_field(resource: Resource, key: String, fallback: String) -> String:
	var value: Variant = resource.get(key)
	if value is String:
		return value as String
	return fallback


static func _string_name_array(value: Variant) -> Array[StringName]:
	var result: Array[StringName] = []
	if value is Array:
		for item: Variant in (value as Array):
			var text: String = String(item).strip_edges()
			if not text.is_empty():
				result.append(StringName(text))
	return result
