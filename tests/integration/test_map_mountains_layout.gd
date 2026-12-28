extends "res://tests/framework/test_case.gd"
## Integration tests for generated mountains & hills across the map pipeline:
## generator/archetype output, layout avoidance, validator, buildable-space
## metrics, preview/select metadata and partial player counts.

const ARCHETYPES: Array[StringName] = [&"mainland", &"ponds", &"island", &"sea", &"oasis"]
const SIZES: Array[StringName] = [&"duel", &"four", &"six", &"eight", &"huge"]


static var _generate_cache: Dictionary = {}


func _generate(type_id: StringName, size_id: StringName, seed_value: int, players: int = 0) -> MapDefinition:
	var count: int = MapSizePreset.get_capacity(size_id) if players <= 0 else players
	var key: String = "%s|%s|%d|%d" % [String(type_id), String(size_id), seed_value, count]
	if not _generate_cache.has(key):
		_generate_cache[key] = MapGenerator.generate_for_match(seed_value, size_id, count, null, type_id)
	return _generate_cache[key] as MapDefinition


func _center(definition: MapDefinition) -> Vector2:
	return definition.playable_bounds.position + definition.playable_bounds.size * 0.5


func test_archetype_preset_matrix_generates_valid_maps_with_mountains_and_hills() -> void:
	for type_id: StringName in ARCHETYPES:
		for size_id: StringName in SIZES:
			var label: String = "%s/%s" % [String(type_id), String(size_id)]
			var definition: MapDefinition = _generate(type_id, size_id, 5)
			assert_eq(definition.validate(), PackedStringArray(), "%s MapDefinition.validate clean" % label)
			assert_eq(MapGenerator.validate_multiplayer_definition(definition), PackedStringArray(), "%s MultiplayerMapValidator clean" % label)
			assert_true(definition.has_mountains() and definition.has_hills(), "%s populated mountains & hills" % label)
			assert_true(definition.has_terrain_features(), "%s has_terrain_features()" % label)
			assert_eq(TerrainShape.mountain_count(definition), definition.mountain_centers.size(), "%s every peak usable" % label)
			assert_eq(TerrainShape.hill_count(definition), definition.hill_centers.size(), "%s every hill usable" % label)
			var expected: Dictionary = MapBiomeProfile.expected_counts(definition)
			var layout: Array[Dictionary] = MapGenerator.build_resource_layout(definition)
			assert_eq(layout.size(), MapResourceLayout.expected_total(expected), "%s full resource layout with terrain features" % label)
			for spawn_index: int in range(definition.get_spawn_count()):
				var spawn: Vector2 = definition.get_spawn_xz(spawn_index)
				assert_false(TerrainShape.is_terrain_blocked(definition, spawn.x, spawn.y, 0.0), "%s spawn %d outside mountain cores" % [label, spawn_index])
				assert_true(TerrainShape.hill_distance(definition, spawn.x, spawn.y) > 0.0, "%s spawn %d outside hill footprints" % [label, spawn_index])
	# Additional seeds on the tightest presets (duel/four) keep populating both features.
	for type_id: StringName in [&"island", &"sea"]:
		for seed_value: int in [317]:
			for size_id: StringName in [&"duel", &"four"]:
				var definition: MapDefinition = _generate(type_id, size_id, seed_value)
				var label: String = "%s/%s/s%d" % [String(type_id), String(size_id), seed_value]
				assert_eq(MapGenerator.validate_multiplayer_definition(definition), PackedStringArray(), "%s validates" % label)
				assert_true(definition.has_mountains() and definition.has_hills(), "%s populated mountains & hills" % label)


func test_generated_layouts_avoid_mountain_footprints_and_keep_fish_in_water() -> void:
	for type_id: StringName in ARCHETYPES:
		for size_id: StringName in [&"duel", &"four", &"eight"]:
			for seed_value: int in [5]:
				var definition: MapDefinition = _generate(type_id, size_id, seed_value)
				var label: String = "%s/%s/s%d" % [String(type_id), String(size_id), seed_value]
				var layout: Array[Dictionary] = MapGenerator.build_resource_layout(definition)
				assert_true(layout.size() > 0, "%s layout non-empty" % label)
				var expected: Dictionary = MapBiomeProfile.expected_counts(definition)
				var counts: Dictionary = {}
				for entry: Dictionary in layout:
					var kind: StringName = entry["kind"] as StringName
					var pos: Vector2 = entry["pos"] as Vector2
					counts[kind] = int(counts.get(kind, 0)) + 1
					assert_true(definition.playable_bounds.grow(-1.2).has_point(pos), "%s %s inside playable inset" % [label, String(kind)])
					if kind == &"fish":
						assert_true(TerrainShape.is_naval_water(definition, pos.x, pos.y, 0.0), "%s fish in navigable water" % label)
						assert_false(TerrainShape.is_river(definition, pos.x, pos.y), "%s fish never in river" % label)
						assert_false(TerrainShape.is_terrain_blocked(definition, pos.x, pos.y, 0.0), "%s fish never over a mountain" % label)
					else:
						assert_false(TerrainShape.is_water(definition, pos.x, pos.y, 0.0), "%s %s on dry land" % [label, String(kind)])
						assert_false(TerrainShape.is_ford(definition, pos.x, pos.y), "%s %s not on a ford" % [label, String(kind)])
						if kind == &"tree" or kind == &"wood":
							for corner: Vector2 in MapTreeLayout.tree_cell_corners(pos):
								assert_true(TerrainShape.mountain_distance(definition, corner.x, corner.y) >= 0.25, "%s %s 1x1 cell outside mountain footprint" % [label, String(kind)])
						else:
							assert_true(TerrainShape.mountain_distance(definition, pos.x, pos.y) >= 0.9, "%s %s node outside mountain footprint" % [label, String(kind)])
				for kind: StringName in expected.keys():
					assert_eq(int(counts.get(kind, 0)), int(expected[kind]), "%s %s count matches expected with mountains" % [label, String(kind)])
				if not definition.has_ocean():
					assert_true(MultiplayerMapBuilder._spawns_connected(definition), "%s land-connected spawns with mountains" % label)
				else:
					for index: int in range(definition.forest_centers.size()):
						var forest_center: Vector2 = definition.forest_centers[index]
						assert_true(TerrainShape.mountain_distance(definition, forest_center.x, forest_center.y) >= 0.5, "%s forest %d centre outside mountain footprint" % [label, index])
						assert_false(TerrainShape.is_water(definition, forest_center.x, forest_center.y, 0.0), "%s forest %d centre dry land" % [label, index])


func test_preview_draw_model_and_select_metadata_show_generated_mountains_and_hills() -> void:
	for type_id: StringName in ARCHETYPES:
		var definition: MapDefinition = _generate(type_id, &"four", 5)
		var preview: Dictionary = MapPreviewModel.preview_from_definition(definition)
		var draw: Dictionary = MapPreviewModel.build_draw_model(preview)
		var label: String = String(type_id)
		assert_eq((draw["mountains"] as Array).size(), TerrainShape.mountain_count(definition), "%s preview draws all peaks" % label)
		assert_eq((draw["hills"] as Array).size(), TerrainShape.hill_count(definition), "%s preview draws all hills" % label)
		var bound_scale: float = maxf(definition.playable_bounds.size.x, definition.playable_bounds.size.y)
		for entry: Dictionary in (draw["mountains"] as Array):
			var center: Vector2 = entry["center"] as Vector2
			assert_true(absf(center.x) <= 1.2 and absf(center.y) <= 1.2, "%s preview peak normalized" % label)
			assert_true(float(entry["radius"]) > 0.0 and float(entry["radius"]) <= 1.2, "%s preview peak radius normalized" % label)
			assert_true(float(entry["core_radius"]) < float(entry["radius"]), "%s preview peak core smaller than footprint" % label)
			assert_true(bool(entry["has_snow"]) == (float(entry["height"]) >= 6.0), "%s preview snow cap threshold" % label)
		for entry: Dictionary in (draw["hills"] as Array):
			assert_true(float(entry["radius"]) > 0.0 and float(entry["radius"]) <= 1.2, "%s preview hill radius normalized" % label)
			var matched_height: bool = false
			for source_height: float in definition.hill_heights:
				if absf(float(entry["height"]) - source_height) <= 0.001:
					matched_height = true
					break
			assert_true(matched_height, "%s preview hill height matches definition" % label)
		assert_true(bound_scale > 0.0, "%s playable bounds positive" % label)
		var chips: PackedStringArray = MapTypeCatalog.get_features(type_id)
		assert_true(chips.has("Mountains") and chips.has("Hills"), "%s map-select chips advertise Mountains and Hills" % label)
		var static_preview: Dictionary = MapTypeCatalog.get_preview(type_id)
		var static_draw: Dictionary = MapPreviewModel.build_draw_model(static_preview)
		assert_true((static_draw["features"] as Array).size() >= 5, "%s static archetype preview still draws" % label)
	var valley: MapDefinition = load("res://data/maps/test_valley.tres") as MapDefinition
	var valley_draw: Dictionary = MapPreviewModel.build_draw_model(MapPreviewModel.preview_from_definition(valley))
	assert_true((valley_draw["mountains"] as Array).size() == 2 and (valley_draw["hills"] as Array).size() == 2, "authored Test Valley preview shows 2 peaks + 2 hills")


func test_buildable_space_and_openness_survive_generated_mountains() -> void:
	for type_id: StringName in ARCHETYPES:
		for size_id: StringName in [&"duel", &"four", &"eight"]:
			var definition: MapDefinition = _generate(type_id, size_id, 5)
			var label: String = "%s/%s" % [String(type_id), String(size_id)]
			var layout: Array[Dictionary] = MapGenerator.build_resource_layout(definition)
			var build: Dictionary = MapOpenness.buildable_space(definition, layout)
			var metrics: Dictionary = MapOpenness.metrics(definition)
			var sea: bool = type_id == &"sea"
			assert_true(int(build["min_clearing_build_slots"]) >= 8, "%s keeps >= 8 production build slots in every clearing (got %d)" % [label, int(build["min_clearing_build_slots"])])
			assert_true(float(build["min_clearing_open_fraction"]) >= 0.50, "%s keeps >= 0.50 open clearing fraction" % label)
			assert_true(float(build["buildable_area_fraction"]) >= (0.025 if sea else 0.10), "%s whole-map small buildable fraction %.3f" % [label, float(build["buildable_area_fraction"])])
			assert_true(float(build["structure_buildable_area_fraction"]) >= (0.015 if sea else 0.10), "%s whole-map structure buildable fraction %.3f" % [label, float(build["structure_buildable_area_fraction"])])
			assert_true(float(build["large_buildable_area_fraction"]) >= (0.005 if sea else 0.08), "%s whole-map large buildable fraction %.3f" % [label, float(build["large_buildable_area_fraction"])])
			if not sea:
				assert_true(float(build["center_buildable_fraction"]) >= 0.15, "%s central plain buildable fraction %.2f" % [label, float(build["center_buildable_fraction"])])
				assert_greater(float(metrics["central_plain_open_fraction"]), 0.995, "%s central plain open with peaks on flanks" % label)
				assert_true(MapOpenness.is_site_buildable(definition, layout, definition.get_spawn_xz(0), MapOpenness.LARGE_FOOTPRINT_HALF), "%s Town Center footprint buildable at spawn" % label)
			match type_id:
				&"mainland":
					var min_open: Dictionary = {&"duel": 0.83, &"four": 0.82, &"eight": 0.86}
					assert_greater(float(metrics["open_area_fraction"]), float(min_open[size_id]), "%s open area above re-baselined threshold" % label)
					assert_true(float(metrics["blocked_fraction"]) < 0.075, "%s blocked water + mountain cores small" % label)
					assert_greater(float(metrics["min_spawn_lane_width"]), 6.0, "%s wide spawn lanes around peaks" % label)
				&"ponds", &"oasis":
					assert_greater(float(metrics["open_area_fraction"]), 0.80, "%s mostly open with peaks + ponds" % label)
					assert_greater(float(metrics["min_spawn_lane_width"]), 6.0, "%s wide spawn lanes" % label)
				&"island":
					assert_true(float(metrics["blocked_fraction"]) > 0.15, "%s ocean ring still blocks outer area" % label)
					var island_rows: Array[Dictionary] = MapOpenness.island_metrics(definition, layout)
					for island_row: Dictionary in island_rows:
						assert_true(float(island_row["open_fraction"]) >= 0.55, "%s island %d interior open with peaks (%.2f)" % [label, int(island_row["index"]), float(island_row["open_fraction"])])
					assert_true(float(build["buildable_area_fraction"]) >= 0.10, "%s island whole-map buildable area >= 0.10" % label)
			for index: int in range(TerrainShape.mountain_count(definition)):
				var center: Vector2 = definition.mountain_centers[index]
				assert_false(MapOpenness.is_site_buildable(definition, layout, center, MapOpenness.BUILDABLE_FOOTPRINT_HALF), "%s peak %d never buildable" % [label, index])


func test_partial_player_counts_generate_mirrored_terrain_features_and_valid_layouts() -> void:
	var matrix: Array = [
		[&"mainland", &"four", 2], [&"mainland", &"four", 3], [&"mainland", &"four", 4],
		[&"mainland", &"six", 4], [&"mainland", &"eight", 5], [&"mainland", &"huge", 6],
		[&"ponds", &"six", 3], [&"oasis", &"eight", 3], [&"island", &"six", 4],
		[&"island", &"eight", 5], [&"sea", &"four", 3], [&"sea", &"huge", 5],
	]
	for entry: Array in matrix:
		var type_id: StringName = entry[0] as StringName
		var size_id: StringName = entry[1] as StringName
		var players: int = int(entry[2])
		var definition: MapDefinition = _generate(type_id, size_id, 4242, players)
		var label: String = "%s/%s/%dp" % [String(type_id), String(size_id), players]
		assert_eq(definition.get_spawn_count(), players, "%s spawn count" % label)
		assert_eq(MapGenerator.validate_multiplayer_definition(definition), PackedStringArray(), "%s validates" % label)
		var m_count: int = TerrainShape.mountain_count(definition)
		var h_count: int = TerrainShape.hill_count(definition)
		assert_true(m_count > 0 and h_count > 0, "%s has mountains (%d) and hills (%d)" % [label, m_count, h_count])
		if type_id == &"sea":
			assert_true(m_count == players or m_count == players + 1, "%s sea peaks match spawn islands (+ central)" % label)
			assert_eq(h_count, players, "%s sea hills match spawn islands" % label)
		else:
			assert_true(m_count % 2 == 0, "%s mirrored mountain pairs" % label)
			assert_true(h_count >= 1 and h_count <= 8, "%s hills within 1..8" % label)
			var center: Vector2 = _center(definition)
			for index: int in range(m_count):
				var mirror: Vector2 = center * 2.0 - definition.mountain_centers[index]
				var matched: bool = false
				for other: int in range(m_count):
					if definition.mountain_centers[other].distance_to(mirror) <= 0.01:
						matched = true
						break
				assert_true(matched, "%s peak %d mirrored for %d players" % [label, index, players])
		var expected: Dictionary = MapBiomeProfile.expected_counts(definition)
		var layout: Array[Dictionary] = MapGenerator.build_resource_layout(definition)
		assert_eq(layout.size(), MapResourceLayout.expected_total(expected), "%s full layout total" % label)
		for spawn_index: int in range(players):
			var spawn: Vector2 = definition.get_spawn_xz(spawn_index)
			assert_false(TerrainShape.is_terrain_blocked(definition, spawn.x, spawn.y, 0.0), "%s spawn %d outside peaks" % [label, spawn_index])
		if not definition.has_ocean():
			assert_true(MultiplayerMapBuilder._spawns_connected(definition), "%s spawns land-connected" % label)
