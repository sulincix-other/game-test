extends "res://tests/framework/test_case.gd"
## Seeded multi-spawn generation, layout and validation sweep for the
## four/six/eight/huge map presets.

const SWEEP_PRESETS: Array[StringName] = [&"four", &"six", &"eight", &"huge"]
const SWEEP_SEEDS: Array[int] = [1, 2, 3, 7, 24, 317, 9001]
const LAYOUT_FIELDS: Array[StringName] = [
	&"spawn_points", &"spawn_position", &"opposing_spawn", &"water_center",
	&"water_radius", &"river_points", &"river_width", &"ford_points",
	&"ridge_centers", &"ridge_radius", &"ridge_height", &"pass_points",
	&"forest_centers", &"forest_radii", &"forest_themes", &"terrain_seed",
	&"biome", &"map_size_id", &"player_capacity", &"ground_size", &"playable_bounds",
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
		assert_eq(layout_first.size(), _expected_total(size_id, count), "%s layout size" % String(size_id))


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
		var clamped_high: MapDefinition = MapGenerator.generate_for_match(9, size_id, 99)
		assert_eq(clamped_high.spawn_points.size(), capacity, "%s clamps high count" % String(size_id))
		var clamped_low: MapDefinition = MapGenerator.generate_for_match(9, size_id, 1)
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
	assert_true(generated.water_radius >= 5.2 and generated.water_radius <= 6.4, "huge lake radius 5.2..6.4")
	assert_eq(generated.nav_cell_size, base.nav_cell_size, "nav settings inherited from base")
	assert_eq(base.spawn_points.size(), 0, "base definition untouched")


func test_generation_and_layout_sweep_all_presets_seeds_and_counts() -> void:
	for seed_value: int in SWEEP_SEEDS:
		for size_id: StringName in SWEEP_PRESETS:
			var capacity: int = MapSizePreset.get_capacity(size_id)
			for count: int in range(2, capacity + 1):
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
	var huge: bool = size_id == &"huge"
	if huge:
		assert_true(definition.water_radius >= 5.2 and definition.water_radius <= 6.4, "%s huge lake radius" % label)
	else:
		assert_true(definition.water_radius >= 4.2 and definition.water_radius <= 5.2, "%s lake radius" % label)
	assert_true(bounds.grow(-(definition.water_radius + 0.5)).has_point(definition.water_center), "%s lake inside bounds" % label)
	for spawn: Vector2 in spawns:
		assert_greater(definition.water_center.distance_to(spawn), definition.water_radius + 8.0, "%s lake avoids spawn zone" % label)
	assert_true(definition.river_points.size() >= 3, "%s river polyline" % label)
	var river_start: Vector2 = definition.river_points[0]
	var river_end: Vector2 = definition.river_points[definition.river_points.size() - 1]
	assert_less_equal(_edge_distance(bounds, river_start), 0.1, "%s river starts on edge" % label)
	assert_less_equal(_edge_distance(bounds, river_end), 0.1, "%s river ends on edge" % label)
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
	assert_true(definition.ridge_radius >= 2.6 - 0.001 and definition.ridge_radius <= 3.2 + 0.001, "%s ridge radius compact" % label)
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
	assert_eq(definition.forest_centers.size(), spawns.size(), "%s one edge forest per spawn" % label)
	var edge_band: float = minf(bounds.size.x, bounds.size.y) * 0.36
	for index: int in range(definition.forest_centers.size()):
		var forest_center: Vector2 = definition.forest_centers[index]
		var forest_radius: float = definition.forest_radii[index]
		assert_true(forest_radius <= 4.8 + 0.001, "%s forest %d compact radius" % [label, index])
		assert_greater(forest_center.distance_to(center), plain_radius + forest_radius, "%s forest %d outside central plain" % [label, index])
		assert_less_equal(_edge_distance(bounds, forest_center), edge_band + 0.01, "%s forest %d edge-biased" % [label, index])
	for spawn: Vector2 in spawns:
		var nearest_forest: float = INF
		for forest_center: Vector2 in definition.forest_centers:
			nearest_forest = minf(nearest_forest, spawn.distance_to(forest_center))
		assert_less_equal(nearest_forest, 20.0, "%s forest zone near every spawn" % label)


func _assert_layout(definition: MapDefinition, layout: Array[Dictionary], label: String) -> void:
	var size_id: StringName = definition.map_size_id
	var preset: Dictionary = MapSizePreset.get_preset(size_id)
	var multiplier: float = float(preset["resource_multiplier"])
	var ring_radius: float = float(preset["ring_radius"])
	var count: int = definition.spawn_points.size()
	var expected: Dictionary = {
		&"tree": int(ceil(8.0 * float(count) * multiplier)),
		&"wood": 2 * count,
		&"stone": int(ceil(2.0 * float(count) * multiplier)),
		&"gold": int(ceil(2.0 * float(count) * multiplier)),
		&"berry": int(ceil(2.0 * float(count) * multiplier)),
		&"sheep": 3 * count,
		&"deer": int(ceil(float(count) * multiplier)),
		&"boar": int(ceil(float(count) * multiplier)),
		&"fish": MultiplayerMapBuilder.fish_total(multiplier),
	}
	var counts: Dictionary = {}
	var positions: Array[Vector2] = []
	var kinds: Array[StringName] = []
	var usable: Rect2 = definition.playable_bounds.grow(-1.2)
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
			assert_true(amount >= 110 and amount <= 140, "%s wood amount" % label)
	for kind: StringName in KIND_ORDER:
		assert_eq(int(counts.get(kind, 0)), int(expected[kind]), "%s count %s" % [label, String(kind)])
	var min_spacing: float = INF
	for first: int in range(positions.size()):
		for second: int in range(first + 1, positions.size()):
			var distance: float = positions[first].distance_to(positions[second])
			min_spacing = minf(min_spacing, distance)
			assert_greater(distance, 2.2 - 0.02, "%s node spacing %d/%d" % [label, first, second])
			if kinds[first] == &"tree" and kinds[second] == &"tree":
				assert_greater(distance, 2.4 - 0.02, "%s grove tree spacing %d/%d" % [label, first, second])
	var near_limit: float = maxf(12.0, ring_radius * 0.8) + 0.5
	for spawn_index: int in range(definition.spawn_points.size()):
		var spawn: Vector2 = definition.spawn_points[spawn_index]
		var wood: int = 0
		var trees: int = 0
		var sheep: int = 0
		var berries: int = 0
		var stone: int = 0
		var gold: int = 0
		for entry: Dictionary in layout:
			var kind: StringName = entry["kind"] as StringName
			var distance: float = (entry["pos"] as Vector2).distance_to(spawn)
			if kind == &"wood" and distance >= 4.5 - 0.05 and distance <= 8.5 + 0.05:
				wood += 1
				assert_true(int(entry["amount"]) >= 110 and int(entry["amount"]) <= 140, "%s starter stack amount" % label)
			elif kind == &"tree" and distance <= 20.0:
				trees += 1
			elif kind == &"sheep" and distance >= 4.0 and distance <= 7.5:
				sheep += 1
			elif kind == &"berry" and distance <= near_limit:
				berries += 1
			elif kind == &"stone" and distance <= near_limit:
				stone += 1
			elif kind == &"gold" and distance <= near_limit:
				gold += 1
		assert_true(wood >= 2, "%s spawn %d 2 starter wood stacks" % [label, spawn_index + 1])
		assert_true(trees >= 4, "%s spawn %d grove of 4 trees within 20 m" % [label, spawn_index + 1])
		assert_true(sheep >= 3, "%s spawn %d 3 sheep" % [label, spawn_index + 1])
		assert_true(berries >= 1 and stone >= 1 and gold >= 1, "%s spawn %d cluster berry/stone/gold" % [label, spawn_index + 1])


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


func _expected_total(size_id: StringName, count: int) -> int:
	var mult: float = float(MapSizePreset.get_preset(size_id)["resource_multiplier"])
	var total: int = int(ceil(8.0 * float(count) * mult)) + 2 * count + 3 * count
	total += int(ceil(float(count) * mult)) * 2
	total += int(ceil(2.0 * float(count) * mult)) * 3
	total += MultiplayerMapBuilder.fish_total(mult)
	return total


## Open-field pass: per-preset openness thresholds over full-capacity maps.
func test_open_field_metrics_meet_preset_thresholds() -> void:
	var min_open: Dictionary = {
		&"four": 0.90, &"six": 0.91, &"eight": 0.92, &"huge": 0.94,
	}
	for size_id: StringName in SWEEP_PRESETS:
		var capacity: int = MapSizePreset.get_capacity(size_id)
		for seed_value: int in [1, 317, 9001]:
			var definition: MapDefinition = MapGenerator.generate_for_match(seed_value, size_id, capacity)
			var label: String = "%s seed %d" % [String(size_id), seed_value]
			var metrics: Dictionary = MapOpenness.metrics(definition)
			assert_greater(float(metrics["open_area_fraction"]), float(min_open[size_id]), "%s open area" % label)
			assert_greater(float(metrics["central_plain_open_fraction"]), 0.999, "%s central plain open" % label)
			assert_greater(float(metrics["min_spawn_lane_width"]), 6.0, "%s spawn lane width" % label)
			assert_true(float(metrics["forest_coverage_fraction"]) < 0.05, "%s forest coverage" % label)
			assert_true(float(metrics["constricted_fraction"]) < 0.15, "%s constricted area small" % label)
			assert_true(float(metrics["blocked_fraction"]) < 0.06, "%s blocked water small" % label)
			assert_true(float(metrics["cover_fraction"]) < 0.08, "%s cover small" % label)
			assert_eq(int(metrics["ford_count"]), MapGenerator.ford_count_for_preset(size_id), "%s metric ford count" % label)
			assert_greater(float(metrics["min_ford_width"]), 5.0, "%s wide fords" % label)
			assert_eq(int(metrics["forest_zone_count"]), capacity, "%s one zone per spawn" % label)
			var pairs: Array = metrics["pair_lane_widths"] as Array
			assert_eq(pairs.size(), capacity * (capacity - 1) / 2, "%s every spawn pair measured" % label)


## Every preset keeps at least the legacy resource counts and scales up with size.
func test_resource_multipliers_never_reduce_counts() -> void:
	var legacy_multiplier: float = 1.0
	for size_id: StringName in SWEEP_PRESETS:
		var preset: Dictionary = MapSizePreset.get_preset(size_id)
		var mult: float = float(preset["resource_multiplier"])
		assert_greater(mult, legacy_multiplier, "%s multiplier above legacy" % String(size_id))
		var capacity: int = MapSizePreset.get_capacity(size_id)
		for kind: StringName in [&"tree", &"stone", &"gold", &"berry", &"deer", &"boar"]:
			var base: int = capacity * 8 if kind == &"tree" else (capacity * 2 if kind in [&"stone", &"gold", &"berry"] else capacity)
			assert_true(
				MultiplayerMapBuilder._scaled(base, mult) >= MultiplayerMapBuilder._scaled(base, legacy_multiplier),
				"%s %s count not reduced" % [String(size_id), String(kind)]
			)
	var duel: MapDefinition = MapGenerator.create_definition(317)
	var layout: Array[Dictionary] = MapGenerator.build_resource_layout(duel)
	assert_eq(layout.size(), MapGenerator.NODE_TOTAL, "duel keeps full legacy node total (55)")
	var trees: int = 0
	for entry: Dictionary in layout:
		if entry["kind"] as StringName == &"tree":
			trees += 1
	assert_eq(trees, 24, "duel keeps 24 trees (8 per zone)")
	assert_eq(duel.forest_centers.size(), 3, "duel keeps 3 forest zones")


func _edge_distance(rect: Rect2, point: Vector2) -> float:
	return minf(
		minf(absf(point.x - rect.position.x), absf(point.x - rect.end.x)),
		minf(absf(point.y - rect.position.y), absf(point.y - rect.end.y))
	)
