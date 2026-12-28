class_name BaseResource
extends Resource
## Root of every authored Wars of Zurna data resource (units, buildings, techs,
## ages, heroes, abilities, relics, weather, events, AI profiles, maps).
##
## Subclasses keep their domain-specific id field (`unit_id`, `tech_id`, ...)
## and override [method get_resource_id]. BaseResource adds the cross-content
## metadata used by validators, UI providers and the @tool editor validator.

@export var icon_path: String = ""
@export var tags: Array[StringName] = []


## Stable content id (&"" when the subclass does not override it).
func get_resource_id() -> StringName:
	return &""


## Human-readable label; falls back to the resource id when no display_name.
func get_display_name() -> String:
	var value: Variant = get("display_name")
	if value is String and not (value as String).strip_edges().is_empty():
		return value as String
	return String(get_resource_id())


## Optional description; empty when the subclass has no description field.
func get_description() -> String:
	var value: Variant = get("description")
	return value as String if value is String else ""


## Returns human-readable validation errors. Empty means the resource is safe.
func validate() -> PackedStringArray:
	return PackedStringArray()


func is_valid() -> bool:
	return validate().is_empty()


func has_tag(tag: StringName) -> bool:
	return tags.has(tag)


## True when the resource declares an existing icon file (or no icon at all).
func has_valid_icon() -> bool:
	if icon_path.strip_edges().is_empty():
		return true
	return ResourceLoader.exists(icon_path)
