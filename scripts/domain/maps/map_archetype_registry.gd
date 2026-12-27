class_name MapArchetypeRegistry
extends RefCounted
## Ordered registry of modular map generation types (archetypes).
##
## The single place the UI, generator and validators look up map types.
## Unknown ids normalize to [constant DEFAULT_ID] (`mainland`).

const DEFAULT_ID: StringName = &"mainland"
const ARCHETYPE_SCRIPT_PATHS: Dictionary = {
	&"mainland": "res://scripts/domain/maps/archetypes/mainland_archetype.gd",
	&"ponds": "res://scripts/domain/maps/archetypes/ponds_archetype.gd",
	&"island": "res://scripts/domain/maps/archetypes/island_archetype.gd",
	&"sea": "res://scripts/domain/maps/archetypes/sea_archetype.gd",
	&"oasis": "res://scripts/domain/maps/archetypes/oasis_archetype.gd",
}
const ORDERED_IDS: Array[StringName] = [&"mainland", &"ponds", &"island", &"sea", &"oasis"]

static var _cache: Dictionary = {}


static func get_ids() -> Array[StringName]:
	return ORDERED_IDS.duplicate()


static func is_valid_id(id: StringName) -> bool:
	return ORDERED_IDS.has(id)


static func normalize(id: StringName) -> StringName:
	if String(id).is_empty():
		return DEFAULT_ID
	return id if ORDERED_IDS.has(id) else DEFAULT_ID


## Returns the shared archetype instance for [param id] (unknown -> mainland).
static func get_archetype(id: StringName) -> MapArchetype:
	var resolved: StringName = normalize(id)
	if _cache.has(resolved):
		return _cache[resolved] as MapArchetype
	var path: String = ARCHETYPE_SCRIPT_PATHS.get(resolved, ARCHETYPE_SCRIPT_PATHS[DEFAULT_ID]) as String
	var loaded: Script = load(path) as Script
	var instance: MapArchetype = loaded.new() as MapArchetype if loaded != null else null
	if instance == null:
		return null
	_cache[resolved] = instance
	return instance


static func get_label(id: StringName) -> String:
	var archetype: MapArchetype = get_archetype(id)
	return archetype.get_display_name() if archetype != null else ""


static func get_description(id: StringName) -> String:
	var archetype: MapArchetype = get_archetype(id)
	return archetype.get_description() if archetype != null else ""


static func get_tags(id: StringName) -> PackedStringArray:
	var archetype: MapArchetype = get_archetype(id)
	return archetype.get_tags() if archetype != null else PackedStringArray()


static func get_preview(id: StringName) -> Dictionary:
	var archetype: MapArchetype = get_archetype(id)
	if archetype == null:
		return {}
	return archetype.get_preview()
