extends MapArchetype
## Default open-field mainland valley: one lake, corner-cut river with wide
## fords, one low ridge pair and compact edge-biased forests.


func get_id() -> StringName:
	return &"mainland"


func get_display_name() -> String:
	return "Mainland Valley"


func get_description() -> String:
	return "Open central plain with a lake, corner river and wide fords."


func get_tags() -> PackedStringArray:
	return PackedStringArray(["Plains", "Lake", "River", "Wide fords"])


func get_preview() -> Dictionary:
	return {
		"kind": &"mainland",
		"land": [],
		"water": [{"center": Vector2(-0.38, 0.36), "radius": 0.22}],
		"river": PackedVector2Array([
			Vector2(0.86, -0.22), Vector2(0.62, -0.42), Vector2(0.74, -0.72), Vector2(0.5, -0.9),
		]),
		"accent": Color(0.42, 0.68, 0.44),
		"biome": &"meadow",
		"biome_label": "Meadow",
		"land_color": Color(0.45, 0.66, 0.38),
		"water_color": Color(0.27, 0.52, 0.72),
		"features": ["Open central plain", "Lake and corner river", "Wide fords", "Three woodlines per base", "Contested mid-map gold", "Mountains", "Hills"],
		"recommended_players": "2–8",
	}


func generate(seed: int, size_id: StringName, player_count: int, base: MapDefinition) -> MapDefinition:
	return MapGenerator.generate_mainland(seed, size_id, player_count, base)
