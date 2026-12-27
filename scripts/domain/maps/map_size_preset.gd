class_name MapSizePreset
extends RefCounted
## Authored selectable match map sizes: 2/4/6/8 player valleys plus huge.
##
## Pure data table shared by the generator, offline setup UI, lobby, world and
## tests. Every preset centers the ground at the origin; playable bounds are
## `Rect2(-playable_size * 0.5, playable_size)`.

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
		"description": "Compact duel valley for two rival camps.",
		"max_players": 2,
		"ground_size": Vector2(48.0, 44.0),
		"playable_size": Vector2(44.0, 38.0),
		"ring_radius": 11.5,
		"subdivisions": 24,
		"resource_multiplier": 1.0,
		"map_name_suffix": "duel",
	},
	ID_FOUR: {
		"id": ID_FOUR,
		"label": "4 Players",
		"short_label": "4P",
		"description": "Wide valley with room for four camps and contested fords.",
		"max_players": 4,
		"ground_size": Vector2(68.0, 64.0),
		"playable_size": Vector2(64.0, 58.0),
		"ring_radius": 19.0,
		"subdivisions": 32,
		"resource_multiplier": 1.0,
		"map_name_suffix": "four",
	},
	ID_SIX: {
		"id": ID_SIX,
		"label": "6 Players",
		"short_label": "6P",
		"description": "Broad valley for six camps and multi-front warfare.",
		"max_players": 6,
		"ground_size": Vector2(84.0, 78.0),
		"playable_size": Vector2(78.0, 72.0),
		"ring_radius": 24.5,
		"subdivisions": 40,
		"resource_multiplier": 1.0,
		"map_name_suffix": "six",
	},
	ID_EIGHT: {
		"id": ID_EIGHT,
		"label": "8 Players",
		"short_label": "8P",
		"description": "Large valley for eight camps and sprawling team battles.",
		"max_players": 8,
		"ground_size": Vector2(100.0, 92.0),
		"playable_size": Vector2(94.0, 86.0),
		"ring_radius": 31.0,
		"subdivisions": 48,
		"resource_multiplier": 1.0,
		"map_name_suffix": "eight",
	},
	ID_HUGE: {
		"id": ID_HUGE,
		"label": "Huge (Devasa)",
		"short_label": "HUGE",
		"description": "Massive valley for up to eight players with 1.5x resources.",
		"max_players": 8,
		"ground_size": Vector2(132.0, 124.0),
		"playable_size": Vector2(124.0, 116.0),
		"ring_radius": 42.0,
		"subdivisions": 64,
		"resource_multiplier": 1.5,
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
