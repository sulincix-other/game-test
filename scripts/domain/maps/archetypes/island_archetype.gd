extends MapArchetype
## Single large island surrounded by an ocean ring; every spawn sits on the
## island (fully land-connected).


func get_id() -> StringName:
	return &"island"


func get_display_name() -> String:
	return "Island"


func get_description() -> String:
	return "One large island inside an ocean ring, land-connected."


func get_tags() -> PackedStringArray:
	return PackedStringArray(["Ada", "Okyanus", "Karasal"])


func get_preview() -> Dictionary:
	return {
		"kind": &"island",
		"land": [{"center": Vector2(0.0, 0.0), "radius": 0.64}],
		"water": [{"center": Vector2(0.0, 0.0), "radius": 0.98}],
		"river": PackedVector2Array(),
		"accent": Color(0.24, 0.5, 0.66),
	}
