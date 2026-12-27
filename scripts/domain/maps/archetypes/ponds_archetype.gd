extends MapArchetype
## Open plain with 2-4 ponds and an optional corner creek with wide fords.


func get_id() -> StringName:
	return &"ponds"


func get_display_name() -> String:
	return "Ponds Plain"


func get_description() -> String:
	return "Wide meadow dotted with ponds and an optional corner creek."


func get_tags() -> PackedStringArray:
	return PackedStringArray(["Ova", "Göletler", "Dere"])


func get_preview() -> Dictionary:
	return {
		"kind": &"ponds",
		"land": [],
		"water": [
			{"center": Vector2(-0.52, 0.42), "radius": 0.15},
			{"center": Vector2(0.5, -0.4), "radius": 0.17},
			{"center": Vector2(0.42, 0.52), "radius": 0.12},
			{"center": Vector2(-0.46, -0.5), "radius": 0.11},
		],
		"river": PackedVector2Array([
			Vector2(-0.86, 0.34), Vector2(-0.62, 0.48), Vector2(-0.68, 0.66), Vector2(-0.86, 0.76),
		]),
		"accent": Color(0.36, 0.62, 0.6),
	}
