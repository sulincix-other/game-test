class_name MapSizePreset
extends RefCounted
## Authored selectable match map sizes: 2/4/6/8 player valleys plus huge.
##
## Pure data table shared by the generator, offline setup UI, lobby, world and
## tests. Every preset centers the ground at the origin; the playable battlefield
## is the full terrain ground (`playable_size == ground_size`, no hidden rim) so
## playable bounds are `Rect2(-ground_size * 0.5, ground_size)` and the black
## map void begins directly at the ground edge.

const ID_DUEL: StringName = &"duel"
const ID_FOUR: StringName = &"four"
const ID_SIX: StringName = &"six"
const ID_EIGHT: StringName = &"eight"
const ID_HUGE: StringName = &"huge"
const PRESET_ORDER: Array[StringName] = [ID_DUEL, ID_FOUR, ID_SIX, ID_EIGHT, ID_HUGE]

const PRESETS: Dictionary = {
	ID_DUEL: {
		"id": ID_DUEL,
		"label": "2 Players",
		"short_label": "2P",
		"description": "Open duel plain for two rival camps with wide flanking lanes.",
		"max_players": 2,
		"ground_size": Vector2(72.0, 66.0),
		"playable_size": Vector2(72.0, 66.0),
		"ring_radius": 18.5,
		"subdivisions": 32,
		"resource_multiplier": 1.0,
		"map_name_suffix": "duel",
	},
	ID_FOUR: {
		"id": ID_FOUR,
		"label": "4 Players",
		"short_label": "4P",
		"description": "Broad open valley with room for four camps and wide fords.",
		"max_players": 4,
		"ground_size": Vector2(90.0, 82.0),
		"playable_size": Vector2(90.0, 82.0),
		"ring_radius": 26.0,
		"subdivisions": 40,
		"resource_multiplier": 1.25,
		"map_name_suffix": "four",
	},
	ID_SIX: {
		"id": ID_SIX,
		"label": "6 Players",
		"short_label": "6P",
		"description": "Sprawling open valley for six camps and multi-front warfare.",
		"max_players": 6,
		"ground_size": Vector2(110.0, 100.0),
		"playable_size": Vector2(110.0, 100.0),
		"ring_radius": 33.5,
		"subdivisions": 48,
		"resource_multiplier": 1.5,
		"map_name_suffix": "six",
	},
	ID_EIGHT: {
		"id": ID_EIGHT,
		"label": "8 Players",
		"short_label": "8P",
		"description": "Large open plain for eight camps and sweeping team battles.",
		"max_players": 8,
		"ground_size": Vector2(136.0, 124.0),
		"playable_size": Vector2(136.0, 124.0),
		"ring_radius": 42.5,
		"subdivisions": 60,
		"resource_multiplier": 1.75,
		"map_name_suffix": "eight",
	},
	ID_HUGE: {
		"id": ID_HUGE,
		"label": "Huge",
		"short_label": "HUGE",
		"description": "Massive open plain for up to eight players with 2.0x resources.",
		"max_players": 8,
		"ground_size": Vector2(176.0, 162.0),
		"playable_size": Vector2(176.0, 162.0),
		"ring_radius": 56.0,
		"subdivisions": 80,
		"resource_multiplier": 2.0,
		"map_name_suffix": "huge",
	},
}


static func all_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for size_id: StringName in PRESET_ORDER:
		ids.append(size_id)
	return ids


static func normalize(size_id: StringName) -> StringName:
	if PRESETS.has(size_id):
		return size_id
	return ID_DUEL


static func get_preset(size_id: StringName) -> Dictionary:
	var preset: Dictionary = PRESETS[normalize(size_id)] as Dictionary
	return preset.duplicate(true)


static func get_label(size_id: StringName) -> String:
	return String((PRESETS[normalize(size_id)] as Dictionary)["label"])


static func get_short_label(size_id: StringName) -> String:
	return String((PRESETS[normalize(size_id)] as Dictionary)["short_label"])


static func get_capacity(size_id: StringName) -> int:
	return int((PRESETS[normalize(size_id)] as Dictionary)["max_players"])


static func is_valid_size_id(size_id: StringName) -> bool:
	return PRESETS.has(size_id)


## Compatibility alias for callers using the camelCase spelling in the contract.
static func isValid_size_id(size_id: StringName) -> bool:
	return is_valid_size_id(size_id)


static func is_valid_player_count(size_id: StringName, count: int) -> bool:
	if count < 2:
		return false
	return count <= get_capacity(size_id)
