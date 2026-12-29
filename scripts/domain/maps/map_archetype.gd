class_name MapArchetype
extends RefCounted
## Base contract for a modular battlefield archetype (map generation type).
##
## Concrete map types are data-driven [MapArchetypeConfig] resources loaded by
## [MapArchetypeRegistry] and wrapped in [ConfigurableMapArchetype]. UI and
## selection only need the registry + preview data.

const PREVIEW_KINDS: Array[StringName] = [
	&"unknown", &"random", &"woodland", &"black_forest", &"pinewood",
	&"mainland", &"ponds", &"island", &"sea", &"oasis",
	&"highlands", &"riverlands", &"twin_lakes", &"badlands", &"marshlands",
]


## Optional [MapArchetypeConfig] backing this archetype (null for legacy
## script-only implementations).
func get_config() -> MapArchetypeConfig:
	return null


## Stable archetype id (e.g. &"mainland").
func get_id() -> StringName:
	return &"mainland"


## Localized display name for the selection screen.
func get_display_name() -> String:
	return "Mainland"


## One-line description shown in the map type picker.
func get_description() -> String:
	return ""


## Short Turkish/English feature tags for chips/badges in the UI.
func get_tags() -> PackedStringArray:
	return PackedStringArray()


## Schematic preview for the UI. Contract:
## `{kind: StringName, land: Array[{center: Vector2, radius: float}],
##   water: Array[{center: Vector2, radius: float}],
##   river: PackedVector2Array, accent: Color, biome: StringName,
##   biome_label: String, land_color: Color, water_color: Color,
##   features: Array[String], recommended_players: String}`. All centers are
## normalized to [-1, 1] (x, y), radii are fractions of the preview half-size,
## `river` is a normalized polyline. The extra metadata keys are optional and
## backwards compatible.
func get_preview() -> Dictionary:
	return {
		"kind": &"mainland",
		"land": [],
		"water": [],
		"river": PackedVector2Array(),
		"accent": Color(0.45, 0.72, 0.55),
		"biome": &"meadow",
		"biome_label": "Meadow",
		"land_color": Color(0.45, 0.66, 0.38),
		"water_color": Color(0.27, 0.52, 0.72),
		"features": [],
		"recommended_players": "2–8",
	}


## Deterministically builds a validated map definition for this archetype.
## [param base] may be null (default template) or an authored definition.
func generate(seed: int, size_id: StringName, player_count: int, base: MapDefinition) -> MapDefinition:
	return MapArchetypeBuilder.generate(self, seed, size_id, player_count, base)
