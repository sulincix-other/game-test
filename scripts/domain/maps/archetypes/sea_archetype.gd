extends MapArchetype
## Sea / archipelago: open ocean with one island per spawn plus a central
## island when space allows. Crossing between spawn islands is naval-only.


func get_id() -> StringName:
	return &"sea"


func get_display_name() -> String:
	return "Sea Archipelago"


func get_description() -> String:
	return "Ocean archipelago: one island per player, naval crossings."


func get_tags() -> PackedStringArray:
	return PackedStringArray(["Sea", "Archipelago", "Navy"])


func get_preview() -> Dictionary:
	return {
		"kind": &"sea",
		"land": [
			{"center": Vector2(0.0, 0.0), "radius": 0.22},
			{"center": Vector2(0.58, 0.0), "radius": 0.24},
			{"center": Vector2(0.0, 0.58), "radius": 0.24},
			{"center": Vector2(-0.58, 0.0), "radius": 0.24},
			{"center": Vector2(0.0, -0.58), "radius": 0.24},
		],
		"water": [{"center": Vector2(0.0, 0.0), "radius": 1.0}],
		"river": PackedVector2Array(),
		"accent": Color(0.16, 0.36, 0.58),
		"biome": &"meadow",
		"biome_label": "Meadow",
		"land_color": Color(0.44, 0.62, 0.40),
		"water_color": Color(0.12, 0.34, 0.60),
		"features": ["One island per player", "Naval crossings", "Compact woodline rings", "Central island", "Fish-rich waters", "Mountains", "Hills"],
		"recommended_players": "2–8",
	}
