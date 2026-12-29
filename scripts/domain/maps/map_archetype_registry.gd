class_name MapArchetypeRegistry
extends RefCounted
## Ordered registry of modular map generation types (archetypes).
##
## The single place the UI, generator and validators look up map types.
## Every archetype is loaded from a data-driven [MapArchetypeConfig] resource
## under `data/maps/archetypes/`. Unknown ids normalize to [constant DEFAULT_ID].
## [constant ARCHETYPE_CONFIG_PATHS] also acts as the registry map discovered by
## the content validator.

const DEFAULT_ID: StringName = &"mainland"
## Generator mode ids (not authored JSON maps): resolved deterministically from
## the match seed by [MapGenerator.generate_for_match].
const MODE_IDS: Array[StringName] = [&"unknown", &"random"]
const CONCRETE_IDS: Array[StringName] = [
	&"woodland", &"black_forest", &"pinewood",
	&"mainland", &"ponds", &"island", &"sea", &"oasis",
	&"highlands", &"riverlands", &"twin_lakes", &"badlands", &"marshlands",
]
const ARCHETYPE_CONFIG_PATHS: Dictionary = {
	&"unknown": "res://data/maps/archetypes/unknown.tres",
	&"random": "res://data/maps/archetypes/random.tres",
	&"woodland": "res://data/maps/archetypes/woodland.tres",
	&"black_forest": "res://data/maps/archetypes/black_forest.tres",
	&"pinewood": "res://data/maps/archetypes/pinewood.tres",
	&"mainland": "res://data/maps/archetypes/mainland.tres",
	&"ponds": "res://data/maps/archetypes/ponds.tres",
	&"island": "res://data/maps/archetypes/island.tres",
	&"sea": "res://data/maps/archetypes/sea.tres",
	&"oasis": "res://data/maps/archetypes/oasis.tres",
	&"highlands": "res://data/maps/archetypes/highlands.tres",
	&"riverlands": "res://data/maps/archetypes/riverlands.tres",
	&"twin_lakes": "res://data/maps/archetypes/twin_lakes.tres",
	&"badlands": "res://data/maps/archetypes/badlands.tres",
	&"marshlands": "res://data/maps/archetypes/marshlands.tres",
}
const ORDERED_IDS: Array[StringName] = [
	&"unknown", &"random", &"woodland", &"black_forest", &"pinewood",
	&"mainland", &"ponds", &"island", &"sea", &"oasis",
	&"highlands", &"riverlands", &"twin_lakes", &"badlands", &"marshlands",
]

static var _config_cache: Dictionary = {}
static var _cache: Dictionary = {}


static func get_ids() -> Array[StringName]:
	return ORDERED_IDS.duplicate()


static func is_valid_id(id: StringName) -> bool:
	return ORDERED_IDS.has(id)


## True when [param id] is a generator mode (unknown / random) rather than a
## concrete authored archetype.
static func is_mode_id(id: StringName) -> bool:
	return MODE_IDS.has(id)


## Concrete authored archetype ids (never includes generator modes).
static func get_concrete_ids() -> Array[StringName]:
	return CONCRETE_IDS.duplicate()


static func normalize(id: StringName) -> StringName:
	if String(id).is_empty():
		return DEFAULT_ID
	return id if ORDERED_IDS.has(id) else DEFAULT_ID


## Returns the shared [MapArchetypeConfig] for [param id] (unknown -> mainland).
static func get_config(id: StringName) -> MapArchetypeConfig:
	var resolved: StringName = normalize(id)
	if _config_cache.has(resolved):
		return _config_cache[resolved] as MapArchetypeConfig
	var path: String = ARCHETYPE_CONFIG_PATHS.get(resolved, ARCHETYPE_CONFIG_PATHS[DEFAULT_ID]) as String
	var loaded: Resource = ResourceLoader.load(path) if ResourceLoader.exists(path) else load(path)
	var config: MapArchetypeConfig = loaded as MapArchetypeConfig
	if config == null:
		return null
	_config_cache[resolved] = config
	return config


## Returns the shared archetype wrapper for [param id] (unknown -> mainland).
static func get_archetype(id: StringName) -> MapArchetype:
	var resolved: StringName = normalize(id)
	if _cache.has(resolved):
		return _cache[resolved] as MapArchetype
	var config: MapArchetypeConfig = get_config(resolved)
	if config == null:
		return null
	var instance := ConfigurableMapArchetype.new(config)
	_cache[resolved] = instance
	return instance


## Validates every registered config and the registry mapping itself.
static func validate_configs() -> PackedStringArray:
	var errors := PackedStringArray()
	var seen_ids: Dictionary = {}
	for raw_key: Variant in ARCHETYPE_CONFIG_PATHS.keys():
		var key: StringName = StringName(String(raw_key))
		var path: String = String(ARCHETYPE_CONFIG_PATHS[raw_key])
		var loaded: Resource = ResourceLoader.load(path) if ResourceLoader.exists(path) else load(path)
		var config: MapArchetypeConfig = loaded as MapArchetypeConfig
		if config == null:
			errors.append("config '%s' failed to load from %s." % [String(key), path])
			continue
		if config.archetype_id != key:
			errors.append("config %s declares archetype_id '%s' (expected '%s')." % [path, String(config.archetype_id), String(key)])
		if seen_ids.has(config.archetype_id):
			errors.append("duplicate config archetype_id '%s'." % String(config.archetype_id))
		seen_ids[config.archetype_id] = true
		for message: String in config.validate():
			errors.append("config '%s': %s" % [String(key), message])
	if ORDERED_IDS.size() != ARCHETYPE_CONFIG_PATHS.size():
		errors.append("ORDERED_IDS and ARCHETYPE_CONFIG_PATHS must list the same map count.")
	for id: StringName in ORDERED_IDS:
		if not ARCHETYPE_CONFIG_PATHS.has(id):
			errors.append("ORDERED_IDS entry '%s' has no config path." % String(id))
		else:
			var ordered_config: MapArchetypeConfig = get_config(id)
			if ordered_config == null or ordered_config.archetype_id != id:
				errors.append("ORDERED_IDS entry '%s' does not resolve to its config." % String(id))
	return errors


static func get_label(id: StringName) -> String:
	var config: MapArchetypeConfig = get_config(id)
	return config.display_name if config != null else ""


static func get_description(id: StringName) -> String:
	var config: MapArchetypeConfig = get_config(id)
	return config.description if config != null else ""


static func get_tags(id: StringName) -> PackedStringArray:
	var config: MapArchetypeConfig = get_config(id)
	return config.tags if config != null else PackedStringArray()


static func get_preview(id: StringName) -> Dictionary:
	var config: MapArchetypeConfig = get_config(id)
	if config == null:
		return {}
	return config.build_preview()


static func get_base_strategy(id: StringName) -> StringName:
	var config: MapArchetypeConfig = get_config(id)
	return config.base_strategy if config != null else &"mainland"


## Preview metadata accessors (backwards compatible optional keys).
static func get_biome(id: StringName) -> StringName:
	var preview: Dictionary = get_preview(id)
	var raw: Variant = preview.get("biome", &"meadow")
	if raw is StringName:
		return MapBiomeProfile.normalize_biome(raw as StringName)
	return MapBiomeProfile.normalize_biome(StringName(String(raw)))


static func get_biome_label(id: StringName) -> String:
	var preview: Dictionary = get_preview(id)
	var raw: Variant = preview.get("biome_label", "")
	if raw is String or raw is StringName:
		var text: String = String(raw)
		if not text.is_empty():
			return text
	return String(MapBiomeProfile.BIOME_LABELS.get(get_biome(id), "Meadow"))


static func get_features(id: StringName) -> PackedStringArray:
	var preview: Dictionary = get_preview(id)
	var raw: Variant = preview.get("features", [])
	if raw is PackedStringArray:
		return raw as PackedStringArray
	var result := PackedStringArray()
	if raw is Array:
		for entry: Variant in (raw as Array):
			if entry is String or entry is StringName:
				result.append(String(entry))
	return result


static func get_recommended_players(id: StringName) -> String:
	var preview: Dictionary = get_preview(id)
	var raw: Variant = preview.get("recommended_players", "2–8")
	return String(raw) if raw is String or raw is StringName else "2–8"


static func get_land_color(id: StringName) -> Color:
	var config: MapArchetypeConfig = get_config(id)
	return config.preview_land_color if config != null else Color(0.45, 0.66, 0.38)


static func get_water_color(id: StringName) -> Color:
	var config: MapArchetypeConfig = get_config(id)
	return config.preview_water_color if config != null else Color(0.27, 0.52, 0.72)
