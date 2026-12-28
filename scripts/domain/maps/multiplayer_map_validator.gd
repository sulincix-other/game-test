class_name MultiplayerMapValidator
extends RefCounted
## Invariant validation for N-player generated valley definitions and their
## deterministic multi-spawn resource layout.

const SPAWN_INSET: float = 2.5
const MIN_SPAWN_SPACING: float = 8.0
const SPAWN_WATER_CLEARANCE: float = 2.5
const LAKE_SPAWN_CLEARANCE: float = 8.0
const MIN_RIDGE_GAP: float = 5.0
## River/creek endpoints are inset RIVER_EDGE_INSET (0.6 m) inside the
## playable == ground edge; the tolerance adds 0.15 m on top of that inset.
const EDGE_TOLERANCE: float = MapGenerator.RIVER_EDGE_INSET + 0.15
const SPACING_TOLERANCE: float = 0.02


static func validate(definition: MapDefinition, connectivity_already_checked: bool = false) -> PackedStringArray:
	var errors := PackedStringArray()
	if definition == null:
		errors.append("definition must not be null.")
		return errors
	for message: String in definition.validate():
		errors.append(message)
	if not MultiplayerMapBuilder.is_multi_layout(definition):
		return errors
	var layout: Array[Dictionary] = []
	if errors.is_empty():
		_validate_spawns(definition, errors)
		var type_id: StringName = MapArchetypeRegistry.normalize(definition.map_type_id)
		var config: MapArchetypeConfig = MapArchetypeRegistry.get_config(type_id)
		var ocean: bool = definition.has_ocean()
		if ocean:
			_validate_ocean(definition, type_id, errors)
		elif config != null and config.base_strategy == &"mainland" and not definition.has_ponds():
			_validate_water(definition, errors)
		elif type_id == &"mainland" and not definition.has_ponds():
			_validate_water(definition, errors)
		else:
			_validate_ponds_water(definition, errors, config)
		_validate_ridges(definition, errors)
		_validate_forests(definition, errors)
		if not ocean:
			_validate_open_field(definition, errors)
		layout = MapGenerator.build_resource_layout_shared(definition)
		_validate_layout(definition, errors, layout)
	if errors.is_empty() and not definition.has_ocean() and not connectivity_already_checked:
		if not MultiplayerMapBuilder._spawns_connected(definition):
			errors.append("all spawns must be connected across walkable land and fords.")
	if errors.is_empty():
		for open_error: String in MapOpenness.validate_open_space(definition, layout):
			errors.append(open_error)
	return errors


static func _validate_spawns(definition: MapDefinition, errors: PackedStringArray) -> void:
	var preset: Dictionary = MapSizePreset.get_preset(definition.map_size_id)
	var capacity: int = int(preset["max_players"])
	var count: int = definition.spawn_points.size()
	if definition.player_capacity != capacity:
		errors.append("player_capacity must equal the map size preset capacity %d." % capacity)
	if count < 2 or count > capacity:
		errors.append("spawn_points count must be within 2..%d." % capacity)
		return
	var usable: Rect2 = definition.playable_bounds.grow(-SPAWN_INSET)
	for index: int in range(count):
		var spawn: Vector2 = definition.spawn_points[index]
		if not usable.has_point(spawn):
			errors.append("spawn %d must stay inside playable_bounds inset %.1f m." % [index + 1, SPAWN_INSET])
		if TerrainShape.is_water(definition, spawn.x, spawn.y, 0.0) or TerrainShape.is_ford(definition, spawn.x, spawn.y):
			errors.append("spawn %d must be dry land." % (index + 1))
		if TerrainShape.water_distance(definition, spawn.x, spawn.y) < SPAWN_WATER_CLEARANCE:
			errors.append("spawn %d must stay %.1f m clear of the lake." % [index + 1, SPAWN_WATER_CLEARANCE])
		if TerrainShape.is_terrain_blocked(definition, spawn.x, spawn.y, 0.0):
			errors.append("spawn %d must stay outside mountain cores." % (index + 1))
		if TerrainShape.hill_distance(definition, spawn.x, spawn.y) <= 0.0:
			errors.append("spawn %d must stay outside hill footprints." % (index + 1))
		if definition.river_points.size() >= 2 and TerrainShape.river_distance(definition, spawn.x, spawn.y) < definition.river_width * 0.5 + SPAWN_WATER_CLEARANCE:
			errors.append("spawn %d must stay %.1f m clear of the river." % [index + 1, SPAWN_WATER_CLEARANCE])
		for ridge: Vector2 in definition.ridge_centers:
			if spawn.distance_to(ridge) < definition.ridge_radius * 0.5 + SPAWN_WATER_CLEARANCE:
				errors.append("spawn %d must stay clear of ridge cores." % (index + 1))
				break
		for other: int in range(index + 1, count):
			if spawn.distance_to(definition.spawn_points[other]) < MIN_SPAWN_SPACING - 0.001:
				errors.append("spawns %d and %d must be at least %.1f m apart." % [index + 1, other + 1, MIN_SPAWN_SPACING])
	var first: Vector2 = definition.spawn_points[0]
	var second: Vector2 = definition.spawn_points[1]
	if Vector2(definition.spawn_position.x, definition.spawn_position.z).distance_to(first) > 0.05:
		errors.append("spawn_position must match spawn_points[0].")
	if Vector2(definition.opposing_spawn.x, definition.opposing_spawn.z).distance_to(second) > 0.05:
		errors.append("opposing_spawn must match spawn_points[1].")


static func _validate_water(definition: MapDefinition, errors: PackedStringArray) -> void:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	var lake_range: Vector2 = MultiplayerMapBuilder.lake_radius_range(definition.map_size_id, definition.spawn_points.size())
	var min_radius: float = lake_range.x
	var max_radius: float = lake_range.y
	if definition.water_radius < min_radius - 0.001 or definition.water_radius > max_radius + 0.001:
		errors.append("lake radius must be within %.2f..%.2f." % [min_radius, max_radius])
	if not bounds.grow(-(definition.water_radius + 0.5)).has_point(definition.water_center):
		errors.append("lake must stay inside playable_bounds.")
	if definition.water_center.distance_to(center) < MapOpenness.central_plain_radius(definition) + definition.water_radius:
		errors.append("lake must sit outside the central battle plain.")
	for spawn: Vector2 in definition.spawn_points:
		if definition.water_center.distance_to(spawn) < definition.water_radius + LAKE_SPAWN_CLEARANCE * scale - 0.01:
			errors.append("lake must stay clear of spawn zones.")
			break
	if definition.river_points.size() < 3:
		errors.append("river needs at least 3 polyline points.")
		return
	var start: Vector2 = definition.river_points[0]
	var finish: Vector2 = definition.river_points[definition.river_points.size() - 1]
	if _edge_distance(bounds, start) > EDGE_TOLERANCE or _edge_distance(bounds, finish) > EDGE_TOLERANCE:
		errors.append("river must cross the map edge to edge.")
	if start.distance_to(finish) < minf(bounds.size.x, bounds.size.y) * 0.4:
		errors.append("river must span the playable valley.")
	var half: float = definition.river_width * 0.5
	for spawn: Vector2 in definition.spawn_points:
		if TerrainShape.river_distance(definition, spawn.x, spawn.y) < half + 4.0 * scale - 0.05:
			errors.append("river must stay clear of spawns.")
			break
	if TerrainShape.river_distance(definition, definition.water_center.x, definition.water_center.y) < definition.water_radius + half + 1.4 * scale - 0.1:
		errors.append("river must stay clear of the lake.")
	var fords: PackedVector2Array = definition.ford_points
	if fords.size() < 2 or fords.size() > 4:
		errors.append("river needs 2 to 4 fords.")
	for index: int in range(fords.size()):
		var ford: Vector2 = fords[index]
		if TerrainShape.river_distance(definition, ford.x, ford.y) > 0.05:
			errors.append("ford %d must sit on the river centerline." % (index + 1))
		if not TerrainShape.is_ford(definition, ford.x, ford.y) or TerrainShape.is_water(definition, ford.x, ford.y, 0.0):
			errors.append("ford %d must be walkable land." % (index + 1))
		if not bounds.grow(-2.0 * scale).has_point(ford):
			errors.append("ford %d must stay inside playable_bounds." % (index + 1))
		if ford.distance_to(definition.water_center) < definition.water_radius + 2.0 * scale:
			errors.append("ford %d must stay clear of the lake." % (index + 1))
		for spawn: Vector2 in definition.spawn_points:
			if ford.distance_to(spawn) < half + 4.0 * scale:
				errors.append("ford %d must stay clear of spawn zones." % (index + 1))
				break
		for other: int in range(index + 1, fords.size()):
			if ford.distance_to(fords[other]) < definition.ford_radius * 2.0 - 0.01:
				errors.append("fords must be spaced apart.")


static func _validate_ridges(definition: MapDefinition, errors: PackedStringArray) -> void:
	var ridges: PackedVector2Array = definition.ridge_centers
	var passes: PackedVector2Array = definition.pass_points
	var ocean: bool = definition.has_ocean()
	if ridges.is_empty() and passes.is_empty() and ocean:
		return
	if ridges.size() < 2 or ridges.size() % 2 != 0 or ridges.size() > 4:
		errors.append("ridges must form 1 to 2 low flanking pairs.")
		return
	var ridge_scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	if definition.ridge_radius > MultiplayerMapBuilder.RIDGE_RADIUS_MAX * ridge_scale + 0.01:
		errors.append("ridge radius must stay at or below %.1f m." % (MultiplayerMapBuilder.RIDGE_RADIUS_MAX * ridge_scale))
	if definition.ridge_height > MultiplayerMapBuilder.RIDGE_HEIGHT_MAX + 0.01:
		errors.append("ridge height must stay low (<= %.2f m)." % MultiplayerMapBuilder.RIDGE_HEIGHT_MAX)
	if passes.size() != ridges.size() / 2:
		errors.append("each ridge pair needs one pass point.")
	var map_bounds: Rect2 = definition.playable_bounds
	var map_center: Vector2 = map_bounds.position + map_bounds.size * 0.5
	var plain_radius: float = MapOpenness.central_plain_radius(definition)
	for pair_index: int in range(passes.size()):
		var first: Vector2 = ridges[pair_index * 2]
		var second: Vector2 = ridges[pair_index * 2 + 1]
		var gap: float = first.distance_to(second) - definition.ridge_radius * 2.0
		if gap < MIN_RIDGE_GAP - 0.001:
			errors.append("ridge pair %d pass gap must be at least %.1f m." % [pair_index + 1, MIN_RIDGE_GAP])
		var pass_point: Vector2 = passes[pair_index]
		if not definition.playable_bounds.grow(-2.0).has_point(pass_point):
			errors.append("pass %d must stay inside playable_bounds." % (pair_index + 1))
		if TerrainShape.is_water(definition, pass_point.x, pass_point.y, -0.15) or TerrainShape.is_ford(definition, pass_point.x, pass_point.y):
			errors.append("pass %d must be dry land." % (pair_index + 1))
		for spawn: Vector2 in definition.spawn_points:
			if pass_point.distance_to(spawn) < 4.5 * MapSizePreset.get_feature_scale(definition.map_size_id) - 0.01:
				errors.append("pass %d must stay clear of spawns." % (pair_index + 1))
				break
	for ridge: Vector2 in ridges:
		if not ocean and ridge.distance_to(map_center) < plain_radius + definition.ridge_radius:
			errors.append("ridges must sit off-center, outside the central battle plain.")
			return
		for spawn: Vector2 in definition.spawn_points:
			if ridge.distance_to(spawn) < definition.ridge_radius * 0.5 + 2.5 * ridge_scale - 0.01:
				errors.append("ridge cores must stay clear of spawns.")
				return


static func _validate_forests(definition: MapDefinition, errors: PackedStringArray) -> void:
	if definition.forest_centers.is_empty():
		errors.append("at least one forest zone is required.")
		return
	var profile: Dictionary = MapBiomeProfile.tree_profile(definition.biome, definition.map_type_id)
	var expected_zones: int = MapBiomeProfile.expected_forest_zone_count(definition)
	if definition.forest_centers.size() != expected_zones:
		errors.append("forest zone count must be %d for biome %s, got %d." % [expected_zones, String(definition.biome), definition.forest_centers.size()])
	for spawn: Vector2 in definition.spawn_points:
		var nearest: float = INF
		for center: Vector2 in definition.forest_centers:
			nearest = minf(nearest, spawn.distance_to(center))
		var nearest_limit: float = MapBiomeProfile.clearing_radius(definition) + MapGenerator.FOREST_RADIUS_EDGE.y + 4.0
		if nearest > nearest_limit + 0.01:
			errors.append("every spawn needs a forest zone within %.1f m." % nearest_limit)
			break
	if definition.has_ocean():
		for index: int in range(definition.forest_centers.size()):
			var center: Vector2 = definition.forest_centers[index]
			var radius: float = definition.forest_radii[index] if index < definition.forest_radii.size() else 4.0
			if radius > MapGenerator.FOREST_RADIUS_EDGE.y + 0.01:
				errors.append("forest zone %d radius must stay compact (<= %.1f m)." % [index + 1, MapGenerator.FOREST_RADIUS_EDGE.y])
			if TerrainShape.is_water(definition, center.x, center.y, 0.0):
				errors.append("forest zone %d center must sit on dry land." % (index + 1))
			if TerrainShape.ocean_distance(definition, center.x, center.y) > -1.0:
				errors.append("forest zone %d must sit on an island." % (index + 1))


## Cheap analytic open-field rules: no lake, forest canopy or ridge hill inside
## the central battle plain; forests edge-biased and compact.
static func _validate_open_field(definition: MapDefinition, errors: PackedStringArray) -> void:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var plain_radius: float = MapOpenness.central_plain_radius(definition)
	var edge_band: float = minf(bounds.size.x, bounds.size.y) * (MultiplayerMapBuilder.FOREST_EDGE_BAND_FRACTION + 0.02)
	for index: int in range(definition.forest_centers.size()):
		var forest_center: Vector2 = definition.forest_centers[index]
		var radius: float = definition.forest_radii[index] if index < definition.forest_radii.size() else 5.0
		if radius > MapGenerator.FOREST_RADIUS_EDGE.y + 0.01:
			errors.append("forest zone %d radius must stay compact (<= %.1f m)." % [index + 1, MapGenerator.FOREST_RADIUS_EDGE.y])
		if forest_center.distance_to(center) < plain_radius + radius + 0.4:
			errors.append("forest zone %d must stay outside the central battle plain." % (index + 1))
		if MapGenerator.edge_depth(bounds, forest_center) > edge_band + 0.01:
			errors.append("forest zone %d must be edge-biased." % (index + 1))
		if TerrainShape.is_water(definition, forest_center.x, forest_center.y, 0.0):
			errors.append("forest zone %d center must sit on dry land." % (index + 1))
		if TerrainShape.mountain_distance(definition, forest_center.x, forest_center.y) < radius + 0.2:
			errors.append("forest zone %d must stay outside mountain footprints." % (index + 1))
	for index: int in range(TerrainShape.mountain_count(definition)):
		var core_radius: float = TerrainShape.mountain_core_radius(definition, index)
		if definition.mountain_centers[index].distance_to(center) < plain_radius + core_radius - 0.02:
			errors.append("mountain %d core must sit outside the central battle plain." % (index + 1))


static func _validate_layout(definition: MapDefinition, errors: PackedStringArray, layout: Array[Dictionary]) -> void:
	var preset: Dictionary = MapSizePreset.get_preset(definition.map_size_id)
	var ring_radius: float = float(preset["ring_radius"])
	var expected: Dictionary = MapBiomeProfile.expected_counts(definition)
	var counts: Dictionary = {}
	var positions: Array[Vector2] = []
	var kinds: Array[StringName] = []
	var tree_indices: Array[int] = []
	var usable: Rect2 = definition.playable_bounds.grow(-MultiplayerMapBuilder.LAND_INSET)
	var tree_cells: Dictionary = {}
	for entry: Dictionary in layout:
		var kind: StringName = entry["kind"] as StringName
		var pos: Vector2 = entry["pos"] as Vector2
		var amount: int = int(entry["amount"])
		counts[kind] = int(counts.get(kind, 0)) + 1
		var index: int = positions.size()
		positions.append(pos)
		kinds.append(kind)
		if not usable.has_point(pos):
			errors.append("%s node %d must stay inside playable_bounds inset 1.2 m." % [String(kind), index])
		if kind == &"fish":
			if definition.has_ocean() or definition.has_ponds():
				if not TerrainShape.is_naval_water(definition, pos.x, pos.y) or TerrainShape.is_river(definition, pos.x, pos.y):
					errors.append("fish node %d must sit in navigable still water." % index)
			elif not TerrainShape.is_lake(definition, pos.x, pos.y):
				errors.append("fish node %d must sit in the lake." % index)
		else:
			if TerrainShape.is_water(definition, pos.x, pos.y, 0.0) or TerrainShape.is_ford(definition, pos.x, pos.y):
				errors.append("%s node %d must sit on dry land." % [String(kind), index])
			for ridge: Vector2 in definition.ridge_centers:
				if pos.distance_to(ridge) <= definition.ridge_radius * 0.5:
					errors.append("%s node %d must stay out of ridge cores." % [String(kind), index])
					break
			if kind != &"tree" and kind != &"wood" and TerrainShape.mountain_distance(definition, pos.x, pos.y) < 0.9:
				errors.append("%s node %d must stay outside mountain footprints." % [String(kind), index])
			for pass_point: Vector2 in definition.pass_points:
				if pos.distance_to(pass_point) < 1.2 - 0.01:
					errors.append("%s node %d must stay out of pass pinches." % [String(kind), index])
					break
		for spawn: Vector2 in definition.spawn_points:
			if pos.distance_to(spawn) < 3.0 - 0.01:
				errors.append("%s node %d must stay 3 m clear of spawns." % [String(kind), index])
				break
		if kind == &"tree" or kind == &"wood":
			# Every tree and every wood stack owns one unique 1x1 tile cell.
			if kind == &"tree":
				tree_indices.append(index)
			var occupant: String = String(kind)
			var cell: Vector2i = MapBiomeProfile.tile_cell(pos)
			if pos.distance_to(MapBiomeProfile.tile_center(cell)) > 0.01:
				errors.append("%s node %d must sit on a 1x1 tile cell centre." % [occupant, index])
			if tree_cells.has(cell):
				errors.append("%s node %d shares the 1x1 tile cell %s with another tree/wood stack." % [occupant, index, str(cell)])
			tree_cells[cell] = true
			for corner: Vector2 in MapTreeLayout.tree_cell_corners(pos):
				if not usable.has_point(corner) or TerrainShape.is_water(definition, corner.x, corner.y, 0.0) or TerrainShape.is_ford(definition, corner.x, corner.y) or TerrainShape.mountain_distance(definition, corner.x, corner.y) < 0.25:
					errors.append("%s node %d 1x1 footprint cell must sit on dry land inside playable bounds." % [occupant, index])
					break
		if kind == &"tree":
			var variant: StringName = entry.get("variant", &"") as StringName
			if not MapGenerator.SPECIES_ORDER.has(variant):
				errors.append("tree node %d has an unknown species variant." % index)
			else:
				var amount_range: Vector2i = MapGenerator.SPECIES_AMOUNTS[variant] as Vector2i
				if amount < amount_range.x or amount > amount_range.y:
					errors.append("tree node %d amount out of species range." % index)
		_validate_amount(kind, amount, index, errors)
	for kind: StringName in expected.keys():
		var actual: int = int(counts.get(kind, 0))
		if actual != int(expected[kind]):
			errors.append("%s count must be %d, got %d." % [String(kind), int(expected[kind]), actual])
	_validate_stock(definition, layout, errors)
	_validate_spacing(positions, kinds, tree_indices, errors)
	_validate_clusters(definition, layout, ring_radius, errors)


static func _validate_stock(definition: MapDefinition, layout: Array[Dictionary], errors: PackedStringArray) -> void:
	var gold_total: int = 0
	var stone_total: int = 0
	for entry: Dictionary in layout:
		var kind: StringName = entry["kind"] as StringName
		if kind == &"gold":
			gold_total += int(entry["amount"])
		elif kind == &"stone":
			stone_total += int(entry["amount"])
	var gold_bounds: Vector2i = MapBiomeProfile.gold_stock_bounds(definition)
	if gold_total < gold_bounds.x or gold_total > gold_bounds.y:
		errors.append("gold stock must be within %d..%d, got %d." % [gold_bounds.x, gold_bounds.y, gold_total])
	var stone_bounds: Vector2i = MapBiomeProfile.stone_stock_bounds(definition)
	if stone_total < stone_bounds.x or stone_total > stone_bounds.y:
		errors.append("stone stock must be within %d..%d, got %d." % [stone_bounds.x, stone_bounds.y, stone_total])


static func _validate_amount(kind: StringName, amount: int, index: int, errors: PackedStringArray) -> void:
	var ok: bool = true
	match kind:
		&"wood":
			ok = amount >= MapBiomeProfile.WOOD_STACK_AMOUNT.x and amount <= MapBiomeProfile.WOOD_STACK_AMOUNT.y
		&"sheep":
			ok = amount == MapBiomeProfile.SHEEP_AMOUNT
		&"stone":
			ok = amount >= MapBiomeProfile.STONE_CONTESTED_AMOUNT.x and amount <= MapBiomeProfile.STONE_HOME_AMOUNT.y
		&"gold":
			ok = amount >= mini(MapBiomeProfile.GOLD_HOME_AMOUNT.x, MapBiomeProfile.GOLD_CONTESTED_AMOUNT.x) and amount <= maxi(MapBiomeProfile.GOLD_HOME_AMOUNT.y, MapBiomeProfile.GOLD_CONTESTED_AMOUNT.y)
		&"berry":
			ok = amount >= MapBiomeProfile.BERRY_AMOUNT.x and amount <= MapBiomeProfile.BERRY_AMOUNT.y
		&"deer":
			ok = amount == MapBiomeProfile.DEER_AMOUNT
		&"boar":
			ok = amount == MapBiomeProfile.BOAR_AMOUNT
		&"fish":
			ok = amount == MapBiomeProfile.FISH_AMOUNT
	if not ok:
		errors.append("%s node %d has invalid amount %d." % [String(kind), index, amount])


static func _validate_spacing(
	positions: Array[Vector2], kinds: Array[StringName], tree_indices: Array[int], errors: PackedStringArray
) -> void:
	# Spatial hash (cell = NODE_SPACING) checks only neighbouring buckets instead
	# of the full O(n^2) pair loop on 1000-node layouts.
	var cell_size: float = MultiplayerMapBuilder.NODE_SPACING + 0.01
	var grid: Dictionary = {}
	for first: int in range(positions.size()):
		var point: Vector2 = positions[first]
		var cell := Vector2i(int(floor(point.x / cell_size)), int(floor(point.y / cell_size)))
		for dx: int in range(-1, 2):
			for dy: int in range(-1, 2):
				var bucket: Variant = grid.get(Vector2i(cell.x + dx, cell.y + dy), null)
				if bucket == null:
					continue
				for second: int in (bucket as PackedInt32Array):
					var distance: float = point.distance_to(positions[second])
					var first_tile: bool = kinds[second] == &"tree" or kinds[second] == &"wood"
					var second_tile: bool = kinds[first] == &"tree" or kinds[first] == &"wood"
					if first_tile and second_tile:
						# Trees and wood stacks own adjacent 1x1 tile cells (>= 1.1 m).
						if distance < MapResourceLayout.TREE_SPACING - SPACING_TOLERANCE:
							errors.append("1x1 tile occupants %d (%s) and %d (%s) are closer than one tile (%.1f m)." % [second, String(kinds[second]), first, String(kinds[first]), MapResourceLayout.TREE_SPACING])
							return
					elif distance < MultiplayerMapBuilder.NODE_SPACING - SPACING_TOLERANCE:
						errors.append("resource nodes %d and %d are closer than %.1f m." % [second, first, MultiplayerMapBuilder.NODE_SPACING])
						return
		if not grid.has(cell):
			grid[cell] = PackedInt32Array()
		var own: PackedInt32Array = grid[cell] as PackedInt32Array
		own.append(first)
		grid[cell] = own
	if tree_indices.is_empty():
		errors.append("layout must contain choppable trees.")
		return


static func _validate_clusters(
	definition: MapDefinition, layout: Array[Dictionary], ring_radius: float, errors: PackedStringArray
) -> void:
	var _unused_ring: float = ring_radius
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
			var pos: Vector2 = entry["pos"] as Vector2
			var distance: float = pos.distance_to(spawn)
			if kind == &"wood" and distance >= min_wood and distance <= limit + 0.5:
				wood += 1
			elif kind == &"tree" and distance <= 20.01:
				trees += 1
			elif kind == &"sheep" and distance <= limit + 0.5:
				sheep += 1
			elif kind == &"berry" and distance <= limit + 4.0:
				berries += 1
			elif kind == &"stone" and distance <= limit + 0.5:
				stone += 1
			elif kind == &"gold" and distance <= limit + 0.5:
				gold += 1
		if wood < MapBiomeProfile.WOOD_STACKS_PER_PLAYER:
			errors.append("spawn %d needs %d wood starter stacks near its base." % [spawn_index + 1, MapBiomeProfile.WOOD_STACKS_PER_PLAYER])
		if trees < 4:
			errors.append("spawn %d needs a woodline of at least 4 trees within 20 m." % (spawn_index + 1))
		if sheep < MapBiomeProfile.SHEEP_PER_PLAYER:
			errors.append("spawn %d needs %d sheep near its base." % [spawn_index + 1, MapBiomeProfile.SHEEP_PER_PLAYER])
		if berries < MapBiomeProfile.BERRY_PATCH_SIZE:
			errors.append("spawn %d needs a %d-bush berry patch." % [spawn_index + 1, MapBiomeProfile.BERRY_PATCH_SIZE])
		if stone < MapBiomeProfile.STONE_HOME_CLUSTER or gold < MapBiomeProfile.GOLD_HOME_CLUSTER:
			errors.append("spawn %d needs its home gold and stone piles." % (spawn_index + 1))


static func _edge_distance(rect: Rect2, point: Vector2) -> float:
	return minf(
		minf(absf(point.x - rect.position.x), absf(point.x - rect.end.x)),
		minf(absf(point.y - rect.position.y), absf(point.y - rect.end.y))
	)


# --- Ponds / oasis rules ----------------------------------------------------

static func _validate_ponds_water(definition: MapDefinition, errors: PackedStringArray, config: MapArchetypeConfig = null) -> void:
	var scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	if definition.water_radius > 0.0:
		errors.append("land archetypes must not configure a main lake.")
	var centers: PackedVector2Array = definition.extra_water_centers
	var radii: PackedFloat32Array = definition.extra_water_radii
	var min_count: int = 2
	var max_count: int = 4
	var min_radius: float = 2.6 * scale
	var max_radius: float = 4.4 * scale
	var strategy_name: String = "ponds"
	if config != null:
		strategy_name = String(config.base_strategy)
		var expected_count: int = config.pond_count_for(definition.map_size_id)
		min_count = expected_count
		max_count = expected_count
		min_radius = config.pond_radius_min - 0.001
		max_radius = config.pond_radius_max + 0.001
	if centers.size() < min_count or centers.size() > max_count:
		if min_count == max_count:
			errors.append("%s archetype needs %d ponds, got %d." % [strategy_name, min_count, centers.size()])
		else:
			errors.append("%s archetype needs %d to %d ponds." % [strategy_name, min_count, max_count])
		return
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var plain_radius: float = MapOpenness.central_plain_radius(definition)
	for index: int in range(centers.size()):
		var pond_center: Vector2 = centers[index]
		var radius: float = radii[index]
		if radius < min_radius - 0.001 or radius > max_radius + 0.001:
			errors.append("pond %d radius must be within %.1f..%.1f." % [index + 1, min_radius, max_radius])
		if not bounds.grow(-(radius + 0.6)).has_point(pond_center):
			errors.append("pond %d must stay inside playable_bounds." % (index + 1))
		if pond_center.distance_to(center) < plain_radius + radius + 0.3:
			errors.append("pond %d must sit outside the central battle plain." % (index + 1))
		for spawn: Vector2 in definition.spawn_points:
			if pond_center.distance_to(spawn) < radius + 4.5 * scale:
				errors.append("pond %d must stay clear of spawn zones." % (index + 1))
				break
		for other: int in range(index + 1, centers.size()):
			if pond_center.distance_to(centers[other]) < radius + radii[other] + 0.8 * scale:
				errors.append("ponds must be spaced apart.")
	if definition.river_points.size() >= 2:
		_validate_creek(definition, centers, radii, errors)


static func _validate_creek(
	definition: MapDefinition, centers: PackedVector2Array, radii: PackedFloat32Array, errors: PackedStringArray
) -> void:
	var bounds: Rect2 = definition.playable_bounds
	if definition.river_points.size() < 3:
		errors.append("creek needs at least 3 polyline points.")
		return
	var start: Vector2 = definition.river_points[0]
	var finish: Vector2 = definition.river_points[definition.river_points.size() - 1]
	if _edge_distance(bounds, start) > EDGE_TOLERANCE or _edge_distance(bounds, finish) > EDGE_TOLERANCE:
		errors.append("creek must cross the map edge to edge.")
	var half: float = definition.river_width * 0.5
	var creek_scale: float = MapSizePreset.get_feature_scale(definition.map_size_id)
	for spawn: Vector2 in definition.spawn_points:
		if TerrainShape.river_distance(definition, spawn.x, spawn.y) < half + 4.0 * creek_scale - 0.05:
			errors.append("creek must stay clear of spawns.")
			break
	for index: int in range(centers.size()):
		if TerrainShape.river_distance(definition, centers[index].x, centers[index].y) < half + radii[index] + 1.3 * creek_scale:
			errors.append("creek must stay clear of ponds.")
			break
	var fords: PackedVector2Array = definition.ford_points
	if fords.size() < 2 or fords.size() > 4:
		errors.append("creek needs 2 to 4 fords.")
	for index: int in range(fords.size()):
		var ford: Vector2 = fords[index]
		if TerrainShape.river_distance(definition, ford.x, ford.y) > 0.05:
			errors.append("creek ford %d must sit on the creek centerline." % (index + 1))
		if not TerrainShape.is_ford(definition, ford.x, ford.y) or TerrainShape.is_water(definition, ford.x, ford.y, 0.0):
			errors.append("creek ford %d must be walkable land." % (index + 1))
		if not bounds.grow(-2.0 * creek_scale).has_point(ford):
			errors.append("creek ford %d must stay inside playable_bounds." % (index + 1))
		for pond_index: int in range(centers.size()):
			if ford.distance_to(centers[pond_index]) < radii[pond_index] + 1.9 * creek_scale:
				errors.append("creek ford %d must stay clear of ponds." % (index + 1))
				break
		for spawn: Vector2 in definition.spawn_points:
			if ford.distance_to(spawn) < half + 4.0 * creek_scale:
				errors.append("creek ford %d must stay clear of spawn zones." % (index + 1))
				break
		for other: int in range(index + 1, fords.size()):
			if ford.distance_to(fords[other]) < definition.ford_radius * 2.0 - 0.01:
				errors.append("creek fords must be spaced apart.")


# --- Ocean / island rules ---------------------------------------------------

static func _validate_ocean(definition: MapDefinition, type_id: StringName, errors: PackedStringArray) -> void:
	if definition.water_radius > 0.0:
		errors.append("ocean archetypes must not configure a main lake.")
	if not definition.has_ocean():
		errors.append("ocean archetype requires land_centers and land_radii.")
		return
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var half: Vector2 = bounds.size * 0.5
	var centers: PackedVector2Array = definition.land_centers
	var radii: PackedFloat32Array = definition.land_radii
	for index: int in range(centers.size()):
		var island_center: Vector2 = centers[index]
		var radius: float = radii[index]
		if radius < 3.0 or radius > minf(half.x, half.y) * 0.86:
			errors.append("island %d radius is out of range." % (index + 1))
		if not bounds.grow(-(radius * 1.1 + 0.5)).has_point(island_center):
			errors.append("island %d must stay inside playable_bounds with an ocean rim." % (index + 1))
	for first: int in range(centers.size()):
		for second: int in range(first + 1, centers.size()):
			var gap: float = centers[first].distance_to(centers[second])
			if gap < (radii[first] + radii[second]) * 1.06:
				errors.append("islands %d and %d must stay separated by ocean." % [first + 1, second + 1])
				break
	for corner: Vector2 in _corner_samples(bounds):
		if not TerrainShape.is_ocean(definition, corner.x, corner.y, -0.5):
			errors.append("map edges must open into the ocean.")
			break
	var ocean_samples: int = 0
	var samples: int = 0
	for row: int in range(20):
		for col: int in range(20):
			var point := Vector2(
				bounds.position.x + (float(col) + 0.5) / 20.0 * bounds.size.x,
				bounds.position.y + (float(row) + 0.5) / 20.0 * bounds.size.y
			)
			samples += 1
			if TerrainShape.is_ocean(definition, point.x, point.y, 0.0):
				ocean_samples += 1
	var ocean_fraction: float = float(ocean_samples) / float(maxi(samples, 1))
	var preset: Dictionary = MapSizePreset.get_preset(definition.map_size_id)
	if type_id == &"island":
		var expected_islands: int = int(preset["island_count"])
		if centers.size() != expected_islands:
			errors.append("island archetype needs %d land islands (main + neutral satellites), got %d." % [expected_islands, centers.size()])
		elif centers.size() > 0:
			if centers[0].distance_to(center) > 0.5:
				errors.append("island main island must sit at the map centre.")
			if absf(radii[0] - float(preset["island_main_radius"])) > 0.05:
				errors.append("island main island radius must match the size preset.")
			if expected_islands > 1 and absf(radii[1] - float(preset["island_satellite_radius"])) > 0.05:
				errors.append("island satellite radius must match the size preset.")
			for spawn_index: int in range(definition.spawn_points.size()):
				var spawn: Vector2 = definition.spawn_points[spawn_index]
				if spawn.distance_to(centers[0]) > radii[0] * 0.95:
					errors.append("every island spawn must sit on the shared main island.")
					break
				if TerrainShape.is_ocean(definition, spawn.x, spawn.y, 0.0):
					errors.append("every island spawn must sit on dry land.")
					break
		if ocean_fraction < 0.12:
			errors.append("island archetype needs an ocean ring around the island.")
		if TerrainShape.is_ocean(definition, center.x, center.y, -MapOpenness.central_plain_radius(definition)):
			errors.append("island central battle plain must sit on land.")
	elif type_id == &"sea":
		var expected_sea_islands: int = int(preset["sea_island_count"])
		var primary_count: int = int(preset["sea_spawn_island_count"])
		if centers.size() != expected_sea_islands:
			errors.append("sea archipelago needs %d fixed size-scaled islands, got %d." % [expected_sea_islands, centers.size()])
		if definition.spawn_points.size() > primary_count:
			errors.append("sea spawn count exceeds the fixed spawn-capable island slots.")
		if primary_count > 0 and centers.size() >= primary_count:
			if absf(radii[0] - float(preset["sea_spawn_island_radius"])) > 0.05:
				errors.append("sea spawn island radius must match the size preset.")
			if expected_sea_islands > primary_count and absf(radii[centers.size() - 1] - float(preset["sea_central_island_radius"])) > 0.05:
				errors.append("sea central island radius must match the size preset.")
		if ocean_fraction < 0.25:
			errors.append("sea archetype needs open ocean naval space.")
		var spawn_islands: Array[int] = []
		for spawn: Vector2 in definition.spawn_points:
			var best_index: int = -1
			var best_distance: float = INF
			for index: int in range(centers.size()):
				var d: float = spawn.distance_to(centers[index])
				if d < best_distance:
					best_distance = d
					best_index = index
			if best_index < 0 or best_index >= primary_count or best_distance > 0.5:
				errors.append("every sea spawn must sit at the centre of its own primary island slot.")
			elif spawn_islands.has(best_index):
				errors.append("sea spawns must occupy distinct islands.")
			else:
				spawn_islands.append(best_index)


static func _corner_samples(bounds: Rect2) -> Array[Vector2]:
	var inset: float = 1.0
	return [
		Vector2(bounds.position.x + inset, bounds.position.y + inset),
		Vector2(bounds.end.x - inset, bounds.position.y + inset),
		Vector2(bounds.position.x + inset, bounds.end.y - inset),
		Vector2(bounds.end.x - inset, bounds.end.y - inset),
	]
