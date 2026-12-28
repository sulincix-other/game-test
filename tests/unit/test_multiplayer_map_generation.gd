extends "res://tests/framework/test_case.gd"
## Representative seeded multi-spawn generation, layout and validation sweep
## for four/six/eight/huge presets. 4x maps make the historical all-seeds/all-counts
## sweep (~54 s for this reduced sweep, minutes for full) impractical in fast checks;
## broad archetype/count coverage lives in test_map_count_expansion and
## test_map_coverage, while this suite keeps one production seed (317) at capacity
## plus sanitize/determinism/authorship/open-field/resource-multiplier checks.

const SWEEP_PRESETS: Array[StringName] = [&"four", &"six", &"eight", &"huge"]
const SWEEP_SEEDS: Array[int] = [317]
const LAYOUT_FIELDS: Array[StringName] = [
	&"spawn_points", &"spawn_position", &"opposing_spawn", &"water_center",
	&"water_radius", &"river_points", &"river_width", &"ford_points",
	&"ridge_centers", &"ridge_radius", &"ridge_height", &"pass_points",
	&"forest_centers", &"forest_radii", &"forest_themes", &"terrain_seed",
	&"biome", &"map_size_id", &"player_capacity", &"ground_size", &"playable_bounds",
	&"mountain_centers", &"mountain_radii", &"mountain_heights",
	&"hill_centers", &"hill_radii", &"hill_heights",
]
const KIND_ORDER: Array[StringName] = [
	&"tree", &"wood", &"stone", &"gold", &"berry", &"sheep", &"deer", &"boar", &"fish",
]


func test_generate_for_match_is_deterministic_and_seed_sensitive() -> void:
	for size_id: StringName in SWEEP_PRESETS:
		var count: int = 4 if size_id != &"huge" else 8
		var first: MapDefinition = MapGenerator.generate_for_match(4242, size_id, count)
		var second: MapDefinition = MapGenerator.generate_for_match(4242, size_id, count)
		assert_eq(MapGenerator.validate_multiplayer_definition(first), PackedStringArray(), "%s validates" % String(size_id))
		for field: StringName in LAYOUT_FIELDS:
			assert_eq(first.get(field), second.get(field), "%s deterministic %s" % [String(size_id), String(field)])
		var layout_first: Array[Dictionary] = MapGenerator.build_resource_layout(first)
		var layout_second: Array[Dictionary] = MapGenerator.build_resource_layout(second)
		assert_eq(layout_first, layout_second, "%s deterministic layout" % String(size_id))
		var other: MapDefinition = MapGenerator.generate_for_match(4243, size_id, count)
		var differing: int = 0
		for field: StringName in [&"spawn_points", &"water_center", &"river_points", &"ford_points", &"ridge_centers", &"pass_points", &"forest_centers"]:
			if first.get(field) != other.get(field):
				differing += 1
		assert_true(differing >= 2, "%s different seeds differ in >= 2 layout aspects" % String(size_id))
		assert_eq(first.map_id, StringName("generated_%s" % String(size_id)), "map id stamped")
		assert_eq(first.display_name, "Test Valley")
		assert_eq(first.terrain_seed, 4242)
		assert_eq(layout_first.size(), MapResourceLayout.expected_total(MapBiomeProfile.expected_counts(first)), "%s layout size" % String(size_id))


func test_generate_for_match_sanitizes_size_and_player_count() -> void:
	var duel: MapDefinition = MapGenerator.generate_for_match(317, &"duel", 5)
	assert_eq(duel.map_size_id, &"duel")
	assert_eq(duel.player_capacity, 2)
	assert_eq(duel.spawn_points.size(), 2)
	assert_true(duel.validate().is_empty(), "duel validates")
	var legacy: MapDefinition = MapGenerator.create_definition(317)
	assert_eq(legacy.spawn_points.size(), 0, "legacy create_definition keeps empty spawn_points")
	assert_eq(legacy.map_size_id, &"duel")
	assert_eq(duel.spawn_points[0], legacy.get_spawn_xz(0))
	assert_eq(duel.spawn_points[1], legacy.get_spawn_xz(1))
	assert_eq(MapGenerator.build_resource_layout(duel), MapGenerator.build_resource_layout(legacy), "duel layout identical to legacy")
	assert_eq(MapGenerator.build_resource_layout(legacy).size(), MapGenerator.NODE_TOTAL)
	var unknown: MapDefinition = MapGenerator.generate_for_match(55, &"gigantic", 6)
	assert_eq(unknown.map_size_id, &"duel")
	assert_eq(unknown.spawn_points.size(), 2)
	for size_id: StringName in SWEEP_PRESETS:
		var capacity: int = MapSizePreset.get_capacity(size_id)
		var full: MapDefinition = MapGenerator.generate_for_match(9, size_id, 0)
		assert_eq(full.spawn_points.size(), capacity, "%s default count = capacity" % String(size_id))
		assert_eq(full.player_capacity, capacity)
		if size_id == &"four":
			var clamped_high: MapDefinition = MapGenerator.generate_for_match(9, size_id, 99)
			assert_eq(clamped_high.spawn_points.size(), capacity, "%s clamps high count" % String(size_id))
		var clamped_low: MapDefinition = MapGenerator.generate_for_match(7, size_id, 1)
		assert_eq(clamped_low.spawn_points.size(), 2, "%s clamps low count" % String(size_id))
		var preset: Dictionary = MapSizePreset.get_preset(size_id)
		var playable: Vector2 = preset["playable_size"] as Vector2
		assert_eq(clamped_low.ground_size, preset["ground_size"] as Vector2, "%s ground size" % String(size_id))
		assert_eq(clamped_low.playable_bounds, Rect2(-playable * 0.5, playable), "%s playable bounds" % String(size_id))
		assert_eq(clamped_low.terrain_subdivisions, int(preset["subdivisions"]), "%s subdivisions" % String(size_id))
		assert_eq(clamped_low.spawn_position, Vector3(clamped_low.spawn_points[0].x, 0.0, clamped_low.spawn_points[0].y))
		assert_eq(clamped_low.opposing_spawn, Vector3(clamped_low.spawn_points[1].x, 0.0, clamped_low.spawn_points[1].y))


func test_generate_for_match_works_with_authored_base() -> void:
	var base: MapDefinition = load("res://data/maps/test_valley.tres") as MapDefinition
	assert_not_null(base)
	if base == null:
		return
	var generated: MapDefinition = MapGenerator.generate_for_match(9001, &"huge", 8, base)
	assert_eq(MapGenerator.validate_multiplayer_definition(generated), PackedStringArray(), "huge from authored base validates")
	assert_eq(generated.spawn_points.size(), 8)
	assert_true(generated.water_radius >= 10.4 and generated.water_radius <= 12.8, "huge lake radius 10.4..12.8")
	assert_eq(generated.nav_cell_size, base.nav_cell_size, "nav settings inherited from base")
	assert_eq(base.spawn_points.size(), 0, "base definition untouched")


func test_generation_and_layout_sweep_representative_presets_seed_and_capacity() -> void:
	for seed_value: int in SWEEP_SEEDS:
		for size_id: StringName in SWEEP_PRESETS:
			var capacity: int = MapSizePreset.get_capacity(size_id)
			var counts: Array[int] = [capacity]
			for count: int in counts:
				var label: String = "%s seed %d count %d" % [String(size_id), seed_value, count]
				var definition: MapDefinition = MapGenerator.generate_for_match(seed_value, size_id, count)
				assert_eq(definition.validate(), PackedStringArray(), "%s definition validate" % label)
				var errors: PackedStringArray = MapGenerator.validate_multiplayer_definition(definition)
				assert_eq(errors, PackedStringArray(), "%s multi validate: %s" % [label, str(errors)])
				_assert_map_invariants(definition, label)
				var layout: Array[Dictionary] = MapGenerator.build_resource_layout(definition)
				_assert_layout(definition, layout, label)
				assert_true(_all_spawns_connected(definition), "%s land-connected spawns" % label)


func _assert_map_invariants(definition: MapDefinition, label: String) -> void:
	var size_id: StringName = definition.map_size_id
	var preset: Dictionary = MapSizePreset.get_preset(size_id)
	var ring_radius: float = float(preset["ring_radius"])
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var spawns: PackedVector2Array = definition.spawn_points
	assert_eq(spawns.size(), definition.get_spawn_count())
	assert_eq(definition.player_capacity, int(preset["max_players"]))
	assert_true(definition.has_mountains() and definition.has_hills(), "%s carries mountains and hills" % label)
	assert_true(definition.mountain_centers.size() >= 2 and definition.mountain_centers.size() % 2 == 0, "%s mountains are mirrored pairs" % label)
	var usable: Rect2 = bounds.grow(-2.5)
	for index: int in range(spawns.size()):
		var spawn: Vector2 = spawns[index]
		assert_eq(definition.get_spawn_xz(index), spawn, "%s get_spawn_xz %d" % [label, index])
		assert_true(usable.has_point(spawn), "%s spawn %d inside inset" % [label, index])
		assert_false(TerrainShape.is_water(definition, spawn.x, spawn.y, 0.0), "%s spawn %d dry" % [label, index])
		assert_false(TerrainShape.is_ford(definition, spawn.x, spawn.y), "%s spawn %d not ford" % [label, index])
		assert_greater(TerrainShape.water_distance(definition, spawn.x, spawn.y), 2.5, "%s spawn %d clear of lake" % [label, index])
		for other: int in range(index + 1, spawns.size()):
			assert_greater(spawn.distance_to(spawns[other]), 8.0, "%s spawns %d/%d >= 8 m" % [label, index, other])
		for ridge: Vector2 in definition.ridge_centers:
			assert_greater(spawn.distance_to(ridge), definition.ridge_radius * 0.5 + 2.5, "%s spawn %d clear of ridge core" % [label, index])
	var plain_radius: float = MapOpenness.central_plain_radius(definition)
	var off_center: float = definition.water_center.distance_to(center)
	assert_greater(off_center, plain_radius + definition.water_radius, "%s lake outside central plain" % label)
	# Lake radius range scales with player count/4x area (duel 8.4..10.4, huge 10.4..12.8)
	# so every lake can host its fish shoal budget at the 5.0 m shoal spacing.
	var lake_range: Vector2 = MultiplayerMapBuilder.lake_radius_range(size_id, spawns.size())
	assert_true(definition.water_radius >= lake_range.x - 0.001 and definition.water_radius <= lake_range.y + 0.001, "%s lake radius %.2f within %.2f..%.2f" % [label, definition.water_radius, lake_range.x, lake_range.y])
	assert_true(bounds.grow(-(definition.water_radius + 0.5)).has_point(definition.water_center), "%s lake inside bounds" % label)
	for spawn: Vector2 in spawns:
		assert_greater(definition.water_center.distance_to(spawn), definition.water_radius + 8.0, "%s lake avoids spawn zone" % label)
	assert_true(definition.river_points.size() >= 3, "%s river polyline" % label)
	var river_start: Vector2 = definition.river_points[0]
	var river_end: Vector2 = definition.river_points[definition.river_points.size() - 1]
	assert_less_equal(_edge_distance(bounds, river_start), MapGenerator.RIVER_EDGE_INSET + 0.05, "%s river starts %.1f m inside the full-ground edge" % [label, MapGenerator.RIVER_EDGE_INSET])
	assert_less_equal(_edge_distance(bounds, river_end), MapGenerator.RIVER_EDGE_INSET + 0.05, "%s river ends %.1f m inside the full-ground edge" % [label, MapGenerator.RIVER_EDGE_INSET])
	assert_greater(river_start.distance_to(river_end), minf(bounds.size.x, bounds.size.y) * 0.4, "%s river spans map" % label)
	assert_eq(definition.ford_points.size(), MapGenerator.ford_count_for_preset(size_id), "%s ford count" % label)
	assert_true(definition.ford_radius >= 2.6, "%s fords widened" % label)
	var min_ford_gap: float = definition.ford_radius * 2.0
	for ford_index: int in range(definition.ford_points.size()):
		var ford: Vector2 = definition.ford_points[ford_index]
		assert_less_equal(TerrainShape.river_distance(definition, ford.x, ford.y), 0.05, "%s ford on centerline" % label)
		assert_true(TerrainShape.is_ford(definition, ford.x, ford.y), "%s ford flag" % label)
		assert_false(TerrainShape.is_water(definition, ford.x, ford.y, 0.0), "%s ford walkable" % label)
		assert_true(bounds.grow(-2.0).has_point(ford), "%s ford inside bounds" % label)
		for other_index: int in range(ford_index + 1, definition.ford_points.size()):
			assert_true(ford.distance_to(definition.ford_points[other_index]) >= min_ford_gap - 0.01, "%s fords spaced apart" % label)
	assert_true(definition.ridge_centers.size() >= 2 and definition.ridge_centers.size() <= 4, "%s 1-2 ridge pairs" % label)
	assert_true(definition.ridge_centers.size() % 2 == 0, "%s ridge pairs even" % label)
	var ridge_scale: float = MapSizePreset.get_feature_scale(size_id)
	assert_true(definition.ridge_radius >= 2.6 * ridge_scale - 0.001 and definition.ridge_radius <= 3.2 * ridge_scale + 0.001, "%s ridge radius scaled" % label)
	assert_true(definition.ridge_height >= 0.55 - 0.001 and definition.ridge_height <= 0.75 + 0.001, "%s ridge height low" % label)
	for ridge: Vector2 in definition.ridge_centers:
		assert_greater(ridge.distance_to(center), plain_radius + definition.ridge_radius, "%s ridge outside central plain" % label)
	assert_eq(definition.pass_points.size(), definition.ridge_centers.size() / 2, "%s one pass per pair" % label)
	for pair_index: int in range(definition.pass_points.size()):
		var c1: Vector2 = definition.ridge_centers[pair_index * 2]
		var c2: Vector2 = definition.ridge_centers[pair_index * 2 + 1]
		var gap: float = c1.distance_to(c2) - definition.ridge_radius * 2.0
		assert_true(gap >= 5.0 - 0.001, "%s ridge pair %d gap %.2f" % [label, pair_index, gap])
		var pass_point: Vector2 = definition.pass_points[pair_index]
		assert_false(TerrainShape.is_water(definition, pass_point.x, pass_point.y, 0.0), "%s pass dry" % label)
		for spawn: Vector2 in spawns:
			assert_greater(pass_point.distance_to(spawn), 4.4, "%s pass clear of spawns" % label)
	var profile: Dictionary = MapBiomeProfile.tree_profile(definition.biome, definition.map_type_id)
	var expected_zones: int = MapBiomeProfile.expected_forest_zone_count(definition)
	assert_eq(definition.forest_centers.size(), expected_zones, "%s forest zone count follows biome profile" % label)
	var edge_band: float = minf(bounds.size.x, bounds.size.y) * 0.36
	for index: int in range(definition.forest_centers.size()):
		var forest_center: Vector2 = definition.forest_centers[index]
		var forest_radius: float = definition.forest_radii[index]
		assert_true(forest_radius <= MapGenerator.FOREST_RADIUS_EDGE.y + 0.001, "%s forest %d compact radius" % [label, index])
		assert_true(forest_radius >= MapDefinition.MIN_FOREST_RADIUS - 0.001, "%s forest %d min radius" % [label, index])
		assert_greater(forest_center.distance_to(center), plain_radius, "%s forest %d outside central plain" % [label, index])
		assert_less_equal(_edge_distance(bounds, forest_center), edge_band + 0.01, "%s forest %d edge-biased" % [label, index])
	var nearest_limit: float = MapBiomeProfile.clearing_radius(definition) + MapGenerator.FOREST_RADIUS_EDGE.y + 4.0
	for spawn: Vector2 in spawns:
		var nearest_forest: float = INF
		for forest_center: Vector2 in definition.forest_centers:
			nearest_forest = minf(nearest_forest, spawn.distance_to(forest_center))
		assert_less_equal(nearest_forest, nearest_limit, "%s forest zone near every spawn" % label)


func _assert_layout(definition: MapDefinition, layout: Array[Dictionary], label: String) -> void:
	var expected: Dictionary = MapBiomeProfile.expected_counts(definition)
	var counts: Dictionary = {}
	var positions: Array[Vector2] = []
	var kinds: Array[StringName] = []
	var usable: Rect2 = definition.playable_bounds.grow(-1.2)
	var gold_total: int = 0
	var stone_total: int = 0
	for entry: Dictionary in layout:
		var kind: StringName = entry["kind"] as StringName
		var pos: Vector2 = entry["pos"] as Vector2
		var amount: int = int(entry["amount"])
		counts[kind] = int(counts.get(kind, 0)) + 1
		positions.append(pos)
		kinds.append(kind)
		assert_true(usable.has_point(pos), "%s %s inside inset 1.2" % [label, String(kind)])
		if kind == &"fish":
			assert_true(TerrainShape.is_lake(definition, pos.x, pos.y), "%s fish in lake" % label)
		else:
			assert_false(TerrainShape.is_water(definition, pos.x, pos.y, 0.0), "%s %s dry" % [label, String(kind)])
			assert_false(TerrainShape.is_ford(definition, pos.x, pos.y), "%s %s not on ford" % [label, String(kind)])
			for ridge: Vector2 in definition.ridge_centers:
				assert_greater(pos.distance_to(ridge), definition.ridge_radius * 0.5, "%s %s outside ridge core" % [label, String(kind)])
		for spawn: Vector2 in definition.spawn_points:
			assert_greater(pos.distance_to(spawn), 3.0 - 0.02, "%s %s 3 m from spawns" % [label, String(kind)])
		if kind == &"tree":
			var variant: StringName = entry.get("variant", &"") as StringName
			assert_true(MapGenerator.SPECIES_ORDER.has(variant), "%s tree variant valid" % label)
			var amount_range: Vector2i = MapGenerator.SPECIES_AMOUNTS[variant] as Vector2i
			assert_true(amount >= amount_range.x and amount <= amount_range.y, "%s tree amount range" % label)
		elif kind == &"wood":
			assert_true(amount >= MapBiomeProfile.WOOD_STACK_AMOUNT.x and amount <= MapBiomeProfile.WOOD_STACK_AMOUNT.y, "%s wood amount" % label)
		elif kind == &"gold":
			gold_total += amount
		elif kind == &"stone":
			stone_total += amount
	for kind: StringName in KIND_ORDER:
		assert_eq(int(counts.get(kind, 0)), int(expected[kind]), "%s count %s" % [label, String(kind)])
	assert_eq(layout.size(), MapResourceLayout.expected_total(expected), "%s layout total matches expected counts" % label)
	var gold_bounds: Vector2i = MapBiomeProfile.gold_stock_bounds(definition)
	assert_true(gold_total >= gold_bounds.x and gold_total <= gold_bounds.y, "%s finite gold stock %d within %d..%d" % [label, gold_total, gold_bounds.x, gold_bounds.y])
	var stone_bounds: Vector2i = MapBiomeProfile.stone_stock_bounds(definition)
	assert_true(stone_total >= stone_bounds.x and stone_total <= stone_bounds.y, "%s finite stone stock %d within %d..%d" % [label, stone_total, stone_bounds.x, stone_bounds.y])
	assert_true(stone_total < gold_total, "%s stone scarcer than gold" % label)
	for first: int in range(positions.size()):
		for second: int in range(first + 1, positions.size()):
			var distance: float = positions[first].distance_to(positions[second])
			var first_tile: bool = kinds[first] == &"tree" or kinds[first] == &"wood"
			var second_tile: bool = kinds[second] == &"tree" or kinds[second] == &"wood"
			if first_tile and second_tile:
				# Trees and wood stacks sit on adjacent 1x1 tile cells (1.1 m apart).
				assert_greater(distance, MapResourceLayout.TREE_SPACING - 0.02, "%s 1x1 tile occupant spacing %d/%d" % [label, first, second])
				assert_false(
					MapBiomeProfile.tile_cell(positions[first]) == MapBiomeProfile.tile_cell(positions[second]),
					"%s tile occupants %d/%d own distinct 1x1 tile cells" % [label, first, second]
				)
			else:
				assert_greater(distance, MapResourceLayout.NODE_SPACING - 0.02, "%s non-tile node spacing %d/%d" % [label, first, second])
			if first_tile:
				var cell: Vector2i = MapBiomeProfile.tile_cell(positions[first])
				assert_true(positions[first].distance_to(MapBiomeProfile.tile_center(cell)) <= 0.001, "%s %s %d sits on a tile cell centre" % [label, String(kinds[first]), first])
	for spawn_index: int in range(definition.spawn_points.size()):
		var spawn: Vector2 = definition.spawn_points[spawn_index]
		var wood: int = 0
		var trees: int = 0
		var sheep: int = 0
		var berries: int = 0
		var stone: int = 0
		var gold: int = 0
		var limit: float = MapBiomeProfile.spawn_home_limit(definition, spawn)
		var min_wood: float = minf(4.5, limit * 0.5)
		for entry: Dictionary in layout:
			var kind: StringName = entry["kind"] as StringName
			var distance: float = (entry["pos"] as Vector2).distance_to(spawn)
			if kind == &"wood" and distance >= min_wood and distance <= limit + 0.5:
				wood += 1
				assert_true(int(entry["amount"]) >= MapBiomeProfile.WOOD_STACK_AMOUNT.x and int(entry["amount"]) <= MapBiomeProfile.WOOD_STACK_AMOUNT.y, "%s starter stack amount" % label)
			elif kind == &"tree" and distance <= 20.0:
				trees += 1
			elif kind == &"sheep" and distance <= limit + 0.5:
				sheep += 1
			elif kind == &"berry" and distance <= limit + 4.0:
				berries += 1
			elif kind == &"stone" and distance <= limit + 0.5:
				stone += 1
			elif kind == &"gold" and distance <= limit + 0.5:
				gold += 1
		assert_true(wood >= MapBiomeProfile.WOOD_STACKS_PER_PLAYER, "%s spawn %d 2 starter wood stacks" % [label, spawn_index + 1])
		assert_true(trees >= 4, "%s spawn %d grove of 4 trees within 20 m" % [label, spawn_index + 1])
		assert_true(sheep >= MapBiomeProfile.SHEEP_PER_PLAYER, "%s spawn %d 8 sheep near base" % [label, spawn_index + 1])
		assert_true(berries >= MapBiomeProfile.BERRY_PATCH_SIZE, "%s spawn %d 6-bush berry patch" % [label, spawn_index + 1])
		assert_true(stone >= MapBiomeProfile.STONE_HOME_CLUSTER, "%s spawn %d home stone pile" % [label, spawn_index + 1])
		assert_true(gold >= MapBiomeProfile.GOLD_HOME_CLUSTER, "%s spawn %d home gold pile" % [label, spawn_index + 1])


## Independent land-sample flood fill (dry land or ford samples only).
func _all_spawns_connected(definition: MapDefinition) -> bool:
	var usable: Rect2 = definition.playable_bounds.grow(-1.0)
	var step: float = 1.0
	var cols: int = int(floor(usable.size.x / step)) + 1
	var rows: int = int(floor(usable.size.y / step)) + 1
	var blocked: PackedByteArray = PackedByteArray()
	blocked.resize(cols * rows)
	for row: int in range(rows):
		var z: float = usable.position.y + float(row) * step
		for col: int in range(cols):
			var x: float = usable.position.x + float(col) * step
			var walkable: bool = TerrainShape.is_ford(definition, x, z) or not TerrainShape.is_water(definition, x, z, 0.0)
			blocked[row * cols + col] = 0 if walkable else 1
	var starts: Array[int] = []
	for index: int in range(definition.spawn_points.size()):
		var spawn: Vector2 = definition.spawn_points[index]
		var cell: int = _open_cell_near(blocked, cols, rows, usable, spawn, step)
		if cell < 0:
			return false
		starts.append(cell)
	var visited: PackedByteArray = PackedByteArray()
	visited.resize(cols * rows)
	var queue: PackedInt32Array = PackedInt32Array()
	visited[starts[0]] = 1
	queue.append(starts[0])
	var head: int = 0
	while head < queue.size():
		var idx: int = queue[head]
		head += 1
		var row: int = idx / cols
		var col: int = idx % cols
		for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nc: int = col + offset.x
			var nr: int = row + offset.y
			if nc < 0 or nr < 0 or nc >= cols or nr >= rows:
				continue
			var nidx: int = nr * cols + nc
			if visited[nidx] == 0 and blocked[nidx] == 0:
				visited[nidx] = 1
				queue.append(nidx)
	for cell: int in starts:
		if visited[cell] == 0:
			return false
	return true


func _open_cell_near(
	blocked: PackedByteArray, cols: int, rows: int, usable: Rect2, point: Vector2, step: float
) -> int:
	var base_col: int = clampi(int(round((point.x - usable.position.x) / step)), 0, cols - 1)
	var base_row: int = clampi(int(round((point.y - usable.position.y) / step)), 0, rows - 1)
	for radius: int in range(0, 5):
		for row: int in range(maxi(base_row - radius, 0), mini(base_row + radius + 1, rows)):
			for col: int in range(maxi(base_col - radius, 0), mini(base_col + radius + 1, cols)):
				if blocked[row * cols + col] == 0:
					return row * cols + col
	return -1


## Open-field pass: per-preset openness thresholds over full-capacity maps.
## Thresholds reflect AoE2-style biome woodlines (3 compact zones per spawn).
func test_open_field_metrics_meet_preset_thresholds() -> void:
	# Re-baselined for generated mountains/hills (MAP-MOUNTAINS): peak cores are
	# blocked, cliff skirts count as cover and hills stay open ground. Measured
	# minima over seeds 1/317/9001: open 0.835 / 0.842 / 0.869 / 0.917 and
	# blocked 0.055 / 0.050 / 0.039 / 0.028.
	var min_open: Dictionary = {
		&"four": 0.82, &"six": 0.83, &"eight": 0.86, &"huge": 0.90,
	}
	for size_id: StringName in SWEEP_PRESETS:
		var capacity: int = MapSizePreset.get_capacity(size_id)
		for seed_value: int in [317]:
			var definition: MapDefinition = MapGenerator.generate_for_match(seed_value, size_id, capacity)
			var label: String = "%s seed %d" % [String(size_id), seed_value]
			var metrics: Dictionary = MapOpenness.metrics(definition)
			assert_greater(float(metrics["open_area_fraction"]), float(min_open[size_id]), "%s open area" % label)
			assert_greater(float(metrics["central_plain_open_fraction"]), 0.999, "%s central plain open" % label)
			assert_greater(float(metrics["min_spawn_lane_width"]), 12.0, "%s spawn lane width" % label)
			assert_true(float(metrics["forest_coverage_fraction"]) < 0.14, "%s forest coverage" % label)
			assert_true(float(metrics["constricted_fraction"]) < 0.24, "%s constricted area small" % label)
			assert_true(float(metrics["blocked_fraction"]) < 0.07, "%s blocked water + mountain cores small" % label)
			assert_true(float(metrics["cover_fraction"]) < 0.16, "%s cover small" % label)
			assert_eq(int(metrics["ford_count"]), MapGenerator.ford_count_for_preset(size_id), "%s metric ford count" % label)
			assert_greater(float(metrics["min_ford_width"]), 5.0, "%s wide fords" % label)
			var profile: Dictionary = MapBiomeProfile.tree_profile(definition.biome, definition.map_type_id)
			assert_eq(int(metrics["forest_zone_count"]), MapBiomeProfile.expected_forest_zone_count(definition), "%s woodline zones per spawn + wild zones" % label)
			assert_eq(MapBiomeProfile.expected_forest_zone_count(definition), MapBiomeProfile.zones_per_player(profile) * capacity + MapBiomeProfile.wild_forest_zone_count(definition, profile), "%s wild zone count formula" % label)
			var pairs: Array = metrics["pair_lane_widths"] as Array
			assert_eq(pairs.size(), capacity * (capacity - 1) / 2, "%s every spawn pair measured" % label)
			var open_errors: PackedStringArray = MapOpenness.validate_open_space(definition)
			assert_eq(open_errors, PackedStringArray(), "%s open-space thresholds: %s" % [label, str(open_errors)])


## Resource contract: fixed per-player finite clusters + sublinear contested
## neutral clusters; the preset multiplier only scales fish.
func test_resource_multipliers_never_reduce_counts() -> void:
	var legacy_multiplier: float = 1.0
	for size_id: StringName in SWEEP_PRESETS:
		var preset: Dictionary = MapSizePreset.get_preset(size_id)
		var mult: float = float(preset["resource_multiplier"])
		assert_greater(mult, legacy_multiplier, "%s multiplier above legacy" % String(size_id))
		legacy_multiplier = mult
		var capacity: int = MapSizePreset.get_capacity(size_id)
		var definition: MapDefinition = MapGenerator.generate_for_match(1, size_id, capacity)
		var expected: Dictionary = MapBiomeProfile.expected_counts(definition)
		assert_eq(int(expected[&"wood"]), MapBiomeProfile.WOOD_STACKS_PER_PLAYER * capacity)
		assert_eq(int(expected[&"berry"]), MapBiomeProfile.BERRY_PATCH_SIZE * capacity)
		assert_eq(int(expected[&"sheep"]), MapBiomeProfile.SHEEP_PER_PLAYER * capacity)
		assert_eq(int(expected[&"boar"]), MapBiomeProfile.BOARS_PER_PLAYER * capacity)
		assert_eq(int(expected[&"deer"]), MapBiomeProfile.DEER_HERD_SIZE * capacity)
		assert_eq(int(expected[&"gold"]), MapBiomeProfile.GOLD_HOME_CLUSTER * capacity + MapBiomeProfile.CONTESTED_GOLD_CLUSTER * MapBiomeProfile.contested_gold_clusters(capacity))
		assert_eq(int(expected[&"stone"]), MapBiomeProfile.STONE_HOME_CLUSTER * capacity + MapBiomeProfile.CONTESTED_STONE_CLUSTER * MapBiomeProfile.contested_stone_clusters(capacity))
		# Fish shoals scale with players + contested share (capped by water
		# capacity for lakes) and never shrink as the preset multiplier rises.
		assert_true(int(expected[&"fish"]) >= MapBiomeProfile.FISH_MIN_TOTAL, "%s fish budget >= %d" % [String(size_id), MapBiomeProfile.FISH_MIN_TOTAL])
		assert_true(int(expected[&"fish"]) >= capacity + MapBiomeProfile.FISH_HOME_BONUS, "%s fish budget covers home shoals per player + bonus" % String(size_id))
		assert_less_equal(int(expected[&"fish"]), MapBiomeProfile.fish_total(capacity, mult), "%s fish budget never exceeds the player/multiplier formula" % String(size_id))
		assert_true(int(expected[&"fish"]) <= MapBiomeProfile.fish_capacity(definition) or definition.has_ocean(), "%s fish budget fits water capacity" % String(size_id))
		assert_less_equal(MapBiomeProfile.contested_gold_clusters(capacity), int(ceil(float(capacity) / 2.0)) + 1, "%s contested gold sublinear" % String(size_id))
		assert_less_equal(MapBiomeProfile.contested_stone_clusters(capacity), MapBiomeProfile.contested_gold_clusters(capacity), "%s contested stone <= gold" % String(size_id))
	var duel: MapDefinition = MapGenerator.create_definition(317)
	var layout: Array[Dictionary] = MapGenerator.build_resource_layout(duel)
	assert_eq(layout.size(), MapGenerator.NODE_TOTAL, "duel meadow total matches NODE_TOTAL")
	assert_eq(layout.size(), MapResourceLayout.expected_total(MapBiomeProfile.expected_counts(duel)))
	var trees: int = 0
	for entry: Dictionary in layout:
		if entry["kind"] as StringName == &"tree":
			trees += 1
	var profile: Dictionary = MapBiomeProfile.tree_profile(duel.biome, duel.map_type_id)
	assert_eq(trees, MapBiomeProfile.tree_budget(duel), "duel trees follow meadow profile + wild zones/groves")
	assert_eq(duel.forest_centers.size(), MapBiomeProfile.expected_forest_zone_count(duel), "duel keeps 3 woodlines per spawn + wild zones")
	assert_eq(MapBiomeProfile.zones_per_player(profile) * duel.get_spawn_count(), 6, "duel keeps 3 woodlines per spawn (6 base zones)")


func _edge_distance(rect: Rect2, point: Vector2) -> float:
	return minf(
		minf(absf(point.x - rect.position.x), absf(point.x - rect.end.x)),
		minf(absf(point.y - rect.position.y), absf(point.y - rect.end.y))
	)
