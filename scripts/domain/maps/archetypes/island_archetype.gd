extends MapArchetype
## Large shared main island (all spawns land-connected) plus size-scaled
## neutral satellite islands reachable by ship.


func get_id() -> StringName:
	return &"island"


func get_display_name() -> String:
	return "Island"


func get_description() -> String:
	return "Large shared island plus size-scaled neutral satellite islands."


func get_tags() -> PackedStringArray:
	return PackedStringArray(["Island", "Ocean", "Land"])


func get_preview() -> Dictionary:
	return {
		"kind": &"island",
		"land": [
			{"center": Vector2(0.0, 0.0), "radius": 0.56},
			{"center": Vector2(0.78, 0.7), "radius": 0.18},
			{"center": Vector2(-0.78, -0.7), "radius": 0.18},
		],
		"water": [{"center": Vector2(0.0, 0.0), "radius": 0.98}],
		"river": PackedVector2Array(),
		"accent": Color(0.24, 0.5, 0.66),
		"biome": &"meadow",
		"biome_label": "Meadow",
		"land_color": Color(0.40, 0.64, 0.36),
		"water_color": Color(0.17, 0.42, 0.66),
		"features": ["Size-scaled large islands", "Shared main island", "Neutral satellite islands", "Land-connected bases", "Three woodlines per base", "Contested center", "Mountains", "Hills"],
		"recommended_players": "2–8",
	}
