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
		"description": "Expanded 144x132 m open duel plain for two rival camps with wide flanking lanes.",
		"max_players": 2,
		"ground_size": Vector2(144.0, 132.0),
		"playable_size": Vector2(144.0, 132.0),
		"ring_radius": 37.0,
		"subdivisions": 40,
		"feature_scale": 2.0,
		"resource_multiplier": 1.0,
		"map_name_suffix": "duel",
		"sea_island_count": 2,
		"sea_spawn_island_count": 2,
		"sea_spawn_island_radius": 30.0,
		"sea_central_island_radius": 0.0,
		"island_count": 1,
		"island_main_radius": 54.0,
		"island_satellite_radius": 0.0,
	},
	ID_FOUR: {
		"id": ID_FOUR,
		"label": "4 Players",
		"short_label": "4P",
		"description": "Expanded 180x164 m broad open valley with room for four camps and wide fords.",
		"max_players": 4,
		"ground_size": Vector2(180.0, 164.0),
		"playable_size": Vector2(180.0, 164.0),
		"ring_radius": 52.0,
		"subdivisions": 48,
		"feature_scale": 2.0,
		"resource_multiplier": 1.25,
		"map_name_suffix": "four",
		"sea_island_count": 4,
		"sea_spawn_island_count": 4,
		"sea_spawn_island_radius": 31.0,
		"sea_central_island_radius": 0.0,
		"island_count": 2,
		"island_main_radius": 45.0,
		"island_satellite_radius": 26.0,
	},
	ID_SIX: {
		"id": ID_SIX,
		"label": "6 Players",
		"short_label": "6P",
		"description": "Expanded 220x200 m sprawling open valley for six camps and multi-front warfare.",
		"max_players": 6,
		"ground_size": Vector2(220.0, 200.0),
		"playable_size": Vector2(220.0, 200.0),
		"ring_radius": 67.0,
		"subdivisions": 60,
		"feature_scale": 2.0,
		"resource_multiplier": 1.5,
		"map_name_suffix": "six",
		"sea_island_count": 6,
		"sea_spawn_island_count": 6,
		"sea_spawn_island_radius": 30.0,
		"sea_central_island_radius": 0.0,
		"island_count": 3,
		"island_main_radius": 58.0,
		"island_satellite_radius": 28.0,
	},
	ID_EIGHT: {
		"id": ID_EIGHT,
		"label": "8 Players",
		"short_label": "8P",
		"description": "Expanded 272x248 m large open plain for eight camps and sweeping team battles.",
		"max_players": 8,
		"ground_size": Vector2(272.0, 248.0),
		"playable_size": Vector2(272.0, 248.0),
		"ring_radius": 85.0,
		"subdivisions": 72,
		"feature_scale": 2.0,
		"resource_multiplier": 1.75,
		"map_name_suffix": "eight",
		"sea_island_count": 8,
		"sea_spawn_island_count": 8,
		"sea_spawn_island_radius": 31.0,
		"sea_central_island_radius": 0.0,
		"island_count": 4,
		"island_main_radius": 70.0,
		"island_satellite_radius": 28.0,
	},
	ID_HUGE: {
		"id": ID_HUGE,
		"label": "Huge",
		"short_label": "HUGE",
		"description": "Expanded 352x324 m massive open plain for up to eight players with 2.0x resources.",
		"max_players": 8,
		"ground_size": Vector2(352.0, 324.0),
		"playable_size": Vector2(352.0, 324.0),
		"ring_radius": 112.0,
		"subdivisions": 84,
		"feature_scale": 2.0,
		"resource_multiplier": 2.0,
		"map_name_suffix": "huge",
		"sea_island_count": 9,
		"sea_spawn_island_count": 8,
		"sea_spawn_island_radius": 40.0,
		"sea_central_island_radius": 34.0,
		"island_count": 5,
		"island_main_radius": 90.0,
		"island_satellite_radius": 34.0,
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


## Fixed sea-archipelago island count for [param size_id] (never player-count driven).
static func get_sea_island_count(size_id: StringName) -> int:
	return int((PRESETS[normalize(size_id)] as Dictionary)["sea_island_count"])


## Spawn-capable primary sea island slots for [param size_id].
static func get_sea_spawn_island_count(size_id: StringName) -> int:
	return int((PRESETS[normalize(size_id)] as Dictionary)["sea_spawn_island_count"])


## Fixed island-archetype total island count (1 main + neutral satellites).
static func get_island_count(size_id: StringName) -> int:
	return int((PRESETS[normalize(size_id)] as Dictionary)["island_count"])


## Target land radius for sea spawn-capable islands (metres).
static func get_sea_spawn_island_radius(size_id: StringName) -> float:
	return float((PRESETS[normalize(size_id)] as Dictionary)["sea_spawn_island_radius"])


## Target land radius for the sea central contested island (0 = none).
static func get_sea_central_island_radius(size_id: StringName) -> float:
	return float((PRESETS[normalize(size_id)] as Dictionary)["sea_central_island_radius"])


## Target land radius for the shared island-archetype main island.
static func get_island_main_radius(size_id: StringName) -> float:
	return float((PRESETS[normalize(size_id)] as Dictionary)["island_main_radius"])


## Target land radius for neutral island satellites (0 = none).
static func get_island_satellite_radius(size_id: StringName) -> float:
	return float((PRESETS[normalize(size_id)] as Dictionary)["island_satellite_radius"])


## Linear feature scale (lake/pond/river/ridge radii) relative to the legacy
## 72x66 baseline; every expanded preset uses the same 2.0x scale.
static func get_feature_scale(size_id: StringName) -> float:
	return float((PRESETS[normalize(size_id)] as Dictionary).get("feature_scale", 2.0))
