extends MapArchetype
## Sea / archipelago: size-scaled fixed island count (never player-count
## driven) with large settlement islands and naval-only crossings.


func get_id() -> StringName:
	return &"sea"


func get_display_name() -> String:
	return "Sea Archipelago"


func get_description() -> String:
	return "Size-scaled archipelago of large settlement islands, naval crossings."


func get_tags() -> PackedStringArray:
	return PackedStringArray(["Sea", "Archipelago", "Navy"])


func get_preview() -> Dictionary:
	return {
		"kind": &"sea",
		"land": [
			{"center": Vector2(0.0, 0.0), "radius": 0.16},
			{"center": Vector2(0.70, 0.0), "radius": 0.24},
			{"center": Vector2(0.0, 0.70), "radius": 0.24},
			{"center": Vector2(-0.70, 0.0), "radius": 0.24},
			{"center": Vector2(0.0, -0.70), "radius": 0.24},
		],
		"water": [{"center": Vector2(0.0, 0.0), "radius": 1.0}],
		"river": PackedVector2Array(),
		"accent": Color(0.16, 0.36, 0.58),
		"biome": &"meadow",
		"biome_label": "Meadow",
		"land_color": Color(0.44, 0.62, 0.40),
		"water_color": Color(0.12, 0.34, 0.60),
		"features": ["Size-scaled archipelago", "Large settlement islands", "Naval crossings", "Neutral islands", "Central contested island", "Fish-rich waters", "Mountains", "Hills"],
		"recommended_players": "2–8",
	}
