extends "res://tests/framework/test_case.gd"
## Unit tests for the selectable map size preset table.

const EXPECTED_ORDER: Array[StringName] = [&"duel", &"four", &"six", &"eight", &"huge"]
const REQUIRED_KEYS: Array[String] = [
	"id", "label", "short_label", "description", "max_players", "ground_size",
	"playable_size", "ring_radius", "subdivisions", "resource_multiplier", "map_name_suffix",
]


func test_preset_ids_order_and_copies() -> void:
	var ids: Array[StringName] = MapSizePreset.all_ids()
	assert_eq(ids.size(), 5)
	for index: int in range(EXPECTED_ORDER.size()):
		assert_eq(ids[index], EXPECTED_ORDER[index], "preset order %d" % index)
	ids.clear()
	assert_eq(MapSizePreset.all_ids().size(), 5, "all_ids returns a fresh copy")
	assert_eq(MapSizePreset.PRESET_ORDER.size(), 5)
	for size_id: StringName in EXPECTED_ORDER:
		assert_true(MapSizePreset.is_valid_size_id(size_id), "valid id %s" % String(size_id))
		assert_true(MapSizePreset.isValid_size_id(size_id), "camel alias accepts %s" % String(size_id))
	assert_false(MapSizePreset.is_valid_size_id(&"triple"))
	assert_false(MapSizePreset.is_valid_size_id(&""))
	assert_eq(MapSizePreset.normalize(&"huge"), &"huge")
	assert_eq(MapSizePreset.normalize(&"unknown"), &"duel")
	assert_eq(MapSizePreset.normalize(&""), &"duel")


func test_preset_table_matches_contract() -> void:
	var expected: Dictionary = {
		&"duel": {
			"label": "2 Players", "short": "2P", "max": 2, "ground": Vector2(48.0, 44.0),
			"playable": Vector2(44.0, 38.0), "ring": 11.5, "subdiv": 24, "mult": 1.0,
		},
		&"four": {
			"label": "4 Players", "short": "4P", "max": 4, "ground": Vector2(68.0, 64.0),
			"playable": Vector2(64.0, 58.0), "ring": 19.0, "subdiv": 32, "mult": 1.0,
		},
		&"six": {
			"label": "6 Players", "short": "6P", "max": 6, "ground": Vector2(84.0, 78.0),
			"playable": Vector2(78.0, 72.0), "ring": 24.5, "subdiv": 40, "mult": 1.0,
		},
		&"eight": {
			"label": "8 Players", "short": "8P", "max": 8, "ground": Vector2(100.0, 92.0),
			"playable": Vector2(94.0, 86.0), "ring": 31.0, "subdiv": 48, "mult": 1.0,
		},
		&"huge": {
			"label": "Huge (Devasa)", "short": "HUGE", "max": 8, "ground": Vector2(132.0, 124.0),
			"playable": Vector2(124.0, 116.0), "ring": 42.0, "subdiv": 64, "mult": 1.5,
		},
	}
	var suffixes: Dictionary = {}
	for size_id: StringName in EXPECTED_ORDER:
		var row: Dictionary = expected[size_id] as Dictionary
		var preset: Dictionary = MapSizePreset.get_preset(size_id)
		for key: String in REQUIRED_KEYS:
			assert_true(preset.has(key), "%s preset has key %s" % [String(size_id), key])
		assert_eq(preset["id"], size_id)
		assert_eq(preset["label"], row["label"], "%s label" % String(size_id))
		assert_eq(preset["short_label"], row["short"], "%s short label" % String(size_id))
		assert_eq(preset["max_players"], int(row["max"]), "%s max players" % String(size_id))
		assert_eq(preset["ground_size"], row["ground"] as Vector2, "%s ground size" % String(size_id))
		assert_eq(preset["playable_size"], row["playable"] as Vector2, "%s playable size" % String(size_id))
		assert_almost_eq(float(preset["ring_radius"]), float(row["ring"]), 0.0001, "%s ring radius" % String(size_id))
		assert_eq(preset["subdivisions"], int(row["subdiv"]), "%s subdivisions" % String(size_id))
		assert_almost_eq(float(preset["resource_multiplier"]), float(row["mult"]), 0.0001, "%s multiplier" % String(size_id))
		assert_false(String(preset["description"]).strip_edges().is_empty(), "%s description" % String(size_id))
		var suffix: String = String(preset["map_name_suffix"])
		assert_false(suffix.strip_edges().is_empty(), "%s map suffix" % String(size_id))
		suffixes[suffix] = true
		assert_eq(MapSizePreset.get_label(size_id), String(row["label"]))
		assert_eq(MapSizePreset.get_capacity(size_id), int(row["max"]))
		var playable: Vector2 = preset["playable_size"] as Vector2
		var ground: Vector2 = preset["ground_size"] as Vector2
		assert_true(playable.x <= ground.x and playable.y <= ground.y, "%s playable fits ground" % String(size_id))
	assert_eq(suffixes.size(), 5, "map name suffixes are unique")
	# Returned preset dictionaries are defensive copies.
	var copy: Dictionary = MapSizePreset.get_preset(&"huge")
	copy["max_players"] = 99
	assert_eq(MapSizePreset.get_capacity(&"huge"), 8, "mutating preset copy does not leak")
	assert_eq(MapSizePreset.get_label(&"missing"), "2 Players", "unknown label falls back to duel")
	assert_eq(MapSizePreset.get_capacity(&"missing"), 2, "unknown capacity falls back to duel")


func test_player_count_validation_bounds() -> void:
	for size_id: StringName in EXPECTED_ORDER:
		var capacity: int = MapSizePreset.get_capacity(size_id)
		assert_false(MapSizePreset.is_valid_player_count(size_id, 1), "%s rejects 1" % String(size_id))
		assert_false(MapSizePreset.is_valid_player_count(size_id, 0), "%s rejects 0" % String(size_id))
		assert_false(MapSizePreset.is_valid_player_count(size_id, -2), "%s rejects negatives" % String(size_id))
		assert_true(MapSizePreset.is_valid_player_count(size_id, 2), "%s accepts 2" % String(size_id))
		for count: int in range(2, capacity + 1):
			assert_true(MapSizePreset.is_valid_player_count(size_id, count), "%s accepts %d" % [String(size_id), count])
		assert_false(MapSizePreset.is_valid_player_count(size_id, capacity + 1), "%s rejects capacity+1" % String(size_id))
	assert_true(MapSizePreset.is_valid_player_count(&"unknown", 2), "unknown normalizes to duel")
	assert_false(MapSizePreset.is_valid_player_count(&"unknown", 3), "unknown duel capacity is 2")
