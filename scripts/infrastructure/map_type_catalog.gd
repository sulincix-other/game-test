class_name MapTypeCatalog
extends RefCounted
## Lazy adapter over [MapArchetypeRegistry] for the pre-match setup screens.
##
## The registry lives in the domain layer (`res://scripts/domain/maps/
## map_archetype_registry.gd`) and is loaded on first use, so the menus and
## [MatchSetupState] keep parsing and fall back to a single `mainland` entry
## while the registry is unavailable. Once the registry is present every call
## delegates to it (same result contract); unknown/malformed data falls back to
## the default archetype instead of failing.

const REGISTRY_PATH: String = "res://scripts/domain/maps/map_archetype_registry.gd"
const FALLBACK_ID: StringName = &"mainland"
const FALLBACK_LABEL: String = "Mainland"

static var _registry_instance: Object = null
static var _registry_resolved: bool = false


## True when the domain registry script exists and was instantiated.
static func has_registry() -> bool:
	return _registry() != null


## Every selectable archetype id in registry display order.
static func get_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	var registry: Object = _registry()
	if registry != null:
		var raw: Variant = registry.call("get_ids")
		if raw is Array:
			for entry: Variant in (raw as Array):
				if entry is StringName:
					result.append(entry as StringName)
				elif entry is String:
					result.append(StringName(String(entry)))
	if result.is_empty():
		result.append(FALLBACK_ID)
	return result


## Valid archetype id for [param id]; unknown/empty ids normalize to the default.
static func normalize(id: StringName) -> StringName:
	var registry: Object = _registry()
	if registry != null:
		var raw: Variant = registry.call("normalize", id)
		if raw is StringName and not String(raw as StringName).is_empty():
			return raw as StringName
		if raw is String and not String(raw).is_empty():
			return StringName(String(raw))
	var ids: Array[StringName] = get_ids()
	if ids.has(id):
		return id
	return ids[0] if not ids.is_empty() else FALLBACK_ID


static func get_label(id: StringName) -> String:
	var normalized: StringName = normalize(id)
	var registry: Object = _registry()
	if registry != null:
		var raw: Variant = registry.call("get_label", normalized)
		if raw is String or raw is StringName:
			var text: String = String(raw)
			if not text.is_empty():
				return text
	return FALLBACK_LABEL if normalized == FALLBACK_ID else String(normalized).capitalize()


static func get_description(id: StringName) -> String:
	var registry: Object = _registry()
	if registry != null:
		var raw: Variant = registry.call("get_description", normalize(id))
		if raw is String:
			return String(raw)
	return ""


static func get_tags(id: StringName) -> PackedStringArray:
	var result: PackedStringArray = PackedStringArray()
	var registry: Object = _registry()
	if registry == null:
		return result
	var raw: Variant = registry.call("get_tags", normalize(id))
	if raw is PackedStringArray:
		return raw as PackedStringArray
	if raw is Array:
		for entry: Variant in (raw as Array):
			if entry is String or entry is StringName:
				result.append(String(entry))
	return result


## Raw preview dictionary from the registry (empty when missing/malformed);
## [MapPreview] validates every key defensively.
static func get_preview(id: StringName) -> Dictionary:
	var registry: Object = _registry()
	if registry == null:
		return {}
	var raw: Variant = registry.call("get_preview", normalize(id))
	if raw is Dictionary:
		return raw as Dictionary
	return {}


static func _registry() -> Object:
	if not _registry_resolved:
		_registry_resolved = true
		var script: Script = null
		if ResourceLoader.exists(REGISTRY_PATH):
			script = load(REGISTRY_PATH) as Script
		if script != null and script.can_instantiate():
			_registry_instance = script.new()
	return _registry_instance
