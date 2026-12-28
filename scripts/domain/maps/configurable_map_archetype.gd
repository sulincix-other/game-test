class_name ConfigurableMapArchetype
extends MapArchetype
## [MapArchetype] implementation backed by a [MapArchetypeConfig] resource.
## All metadata, preview data and generation parameters come from the config;
## no per-map script is required.

var config: MapArchetypeConfig = null


func _init(p_config: MapArchetypeConfig = null) -> void:
	config = p_config


func get_config() -> MapArchetypeConfig:
	return config


func get_id() -> StringName:
	return config.archetype_id if config != null else &"mainland"


func get_display_name() -> String:
	return config.display_name if config != null else "Mainland"


func get_description() -> String:
	return config.description if config != null else ""


func get_tags() -> PackedStringArray:
	return config.tags if config != null else PackedStringArray()


func get_preview() -> Dictionary:
	if config == null:
		return super.get_preview()
	return config.build_preview()


func generate(seed: int, size_id: StringName, player_count: int, base: MapDefinition) -> MapDefinition:
	return MapArchetypeBuilder.generate(self, seed, size_id, player_count, base)
