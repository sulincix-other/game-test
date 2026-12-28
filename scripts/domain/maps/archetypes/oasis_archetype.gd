extends MapArchetype
## Desert oasis variant: dry dunes, 2-3 oasis ponds and sparse edge woods.
## Proves extensibility of the archetype registry with a cheap reskin/ruleset.


func get_id() -> StringName:
	return &"oasis"


func get_display_name() -> String:
	return "Desert Oasis"


func get_description() -> String:
	return "Dry desert plain with oasis ponds and sparse scrub."


func get_tags() -> PackedStringArray:
	return PackedStringArray(["Desert", "Oasis", "Ponds"])


func get_preview() -> Dictionary:
	return {
		"kind": &"oasis",
		"land": [],
		"water": [
			{"center": Vector2(-0.34, 0.3), "radius": 0.16},
			{"center": Vector2(0.4, -0.28), "radius": 0.14},
			{"center": Vector2(0.26, 0.48), "radius": 0.1},
		],
		"river": PackedVector2Array(),
		"accent": Color(0.82, 0.66, 0.36),
		"biome": &"desert",
		"biome_label": "Desert",
		"land_color": Color(0.80, 0.69, 0.44),
		"water_color": Color(0.24, 0.58, 0.66),
		"features": ["Desert dunes", "Oasis ponds", "Single woodline clump per base", "Scarce gold", "Contested center", "Mountains", "Hills"],
		"recommended_players": "2–8",
	}
