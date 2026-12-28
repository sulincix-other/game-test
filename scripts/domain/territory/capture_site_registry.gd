class_name CaptureSiteRegistry
extends RefCounted
## Trusted registry of authored [CaptureSiteDefinition] resources (P0-04).
## The server resolves site ids against this table; clients never send paths.

const CAPTURE_SITE_FILES: Dictionary = {
	&"site.crossroads": "res://data/territory/crossroads.tres",
	&"site.river_ford": "res://data/territory/river_ford.tres",
	&"site.old_watch": "res://data/territory/old_watch.tres",
	&"site.gold_pass": "res://data/territory/gold_pass.tres",
}

static var _cache: Dictionary = {}


## All authored site definitions sorted by (order, site_id). Returns copies of
## the array; definitions themselves are shared read-only content resources.
static func get_definitions() -> Array[CaptureSiteDefinition]:
	var result: Array[CaptureSiteDefinition] = []
	for raw_id: Variant in CAPTURE_SITE_FILES.keys():
		var definition: CaptureSiteDefinition = get_definition(raw_id as StringName)
		if definition != null:
			result.append(definition)
	result.sort_custom(
		func(a: CaptureSiteDefinition, b: CaptureSiteDefinition) -> bool:
			if a.order != b.order:
				return a.order < b.order
			return String(a.site_id) < String(b.site_id)
	)
	return result


static func get_definition(site_id: StringName) -> CaptureSiteDefinition:
	if _cache.has(site_id):
		return _cache[site_id] as CaptureSiteDefinition
	var path: String = String(CAPTURE_SITE_FILES.get(site_id, ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var resource: Resource = load(path) as Resource
	var definition: CaptureSiteDefinition = resource as CaptureSiteDefinition
	if definition == null:
		return null
	_cache[site_id] = definition
	return definition


static func get_site_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for definition: CaptureSiteDefinition in get_definitions():
		ids.append(definition.site_id)
	return ids


## Validation of every registered definition; empty means all are safe.
static func validate_all() -> PackedStringArray:
	var errors := PackedStringArray()
	var seen: Dictionary = {}
	for raw_id: Variant in CAPTURE_SITE_FILES.keys():
		var key: StringName = raw_id as StringName
		var definition: CaptureSiteDefinition = get_definition(key)
		if definition == null:
			errors.append("registry entry %s failed to load %s." % [String(key), String(CAPTURE_SITE_FILES[raw_id])])
			continue
		if definition.site_id != key:
			errors.append("registry key %s does not match site_id %s." % [String(key), String(definition.site_id)])
		if seen.has(definition.site_id):
			errors.append("duplicate site_id %s." % String(definition.site_id))
		seen[definition.site_id] = true
		for message: String in definition.validate():
			errors.append("%s: %s" % [String(key), message])
	return errors
