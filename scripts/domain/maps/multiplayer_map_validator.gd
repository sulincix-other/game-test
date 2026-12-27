class_name MultiplayerMapValidator
extends RefCounted
## Invariant validation for N-player generated valley definitions and their
## deterministic multi-spawn resource layout.

const SPAWN_INSET: float = 2.5
const MIN_SPAWN_SPACING: float = 8.0
const SPAWN_WATER_CLEARANCE: float = 2.5
const LAKE_SPAWN_CLEARANCE: float = 8.0
const MIN_RIDGE_GAP: float = 5.0
const EDGE_TOLERANCE: float = 0.15
const SPACING_TOLERANCE: float = 0.02


static func validate(definition: MapDefinition) -> PackedStringArray:
	var errors := PackedStringArray()
	if definition == null:
		errors.append("definition must not be null.")
		return errors
	for message: String in definition.validate():
		errors.append(message)
	if not MultiplayerMapBuilder.is_multi_layout(definition):
		return errors
	if errors.is_empty():
		_validate_spawns(definition, errors)
		_validate_water(definition, errors)
		_validate_ridges(definition, errors)
		_validate_forests(definition, errors)
		_validate_open_field(definition, errors)
		_validate_layout(definition, errors)
	if errors.is_empty() and not MultiplayerMapBuilder._spawns_connected(definition):
		errors.append("all spawns must be connected across walkable land and fords.")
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
	var preset: Dictionary = MapSizePreset.get_preset(definition.map_size_id)
	var ring_radius: float = float(preset["ring_radius"])
	var huge: bool = definition.map_size_id == MapSizePreset.ID_HUGE
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var min_radius: float = MultiplayerMapBuilder.HUGE_LAKE_MIN if huge else MultiplayerMapBuilder.LAKE_MIN_RADIUS
	var max_radius: float = MultiplayerMapBuilder.HUGE_LAKE_MAX if huge else MultiplayerMapBuilder.LAKE_MAX_RADIUS
	if definition.water_radius < min_radius - 0.001 or definition.water_radius > max_radius + 0.001:
		errors.append("lake radius must be within %.1f..%.1f." % [min_radius, max_radius])
	if not bounds.grow(-(definition.water_radius + 0.5)).has_point(definition.water_center):
		errors.append("lake must stay inside playable_bounds.")
	if definition.water_center.distance_to(center) < MapOpenness.central_plain_radius(definition) + definition.water_radius:
		errors.append("lake must sit outside the central battle plain.")
	for spawn: Vector2 in definition.spawn_points:
		if definition.water_center.distance_to(spawn) < definition.water_radius + LAKE_SPAWN_CLEARANCE - 0.01:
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
		if TerrainShape.river_distance(definition, spawn.x, spawn.y) < half + 4.0 - 0.05:
			errors.append("river must stay clear of spawns.")
			break
	if TerrainShape.river_distance(definition, definition.water_center.x, definition.water_center.y) < definition.water_radius + half + 1.4 - 0.1:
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
		if not bounds.grow(-2.0).has_point(ford):
			errors.append("ford %d must stay inside playable_bounds." % (index + 1))
		if ford.distance_to(definition.water_center) < definition.water_radius + 2.0:
			errors.append("ford %d must stay clear of the lake." % (index + 1))
		for spawn: Vector2 in definition.spawn_points:
			if ford.distance_to(spawn) < half + 4.0:
				errors.append("ford %d must stay clear of spawn zones." % (index + 1))
				break
		for other: int in range(index + 1, fords.size()):
			if ford.distance_to(fords[other]) < definition.ford_radius * 2.0 - 0.01:
				errors.append("fords must be spaced apart.")


static func _validate_ridges(definition: MapDefinition, errors: PackedStringArray) -> void:
	var ridges: PackedVector2Array = definition.ridge_centers
	var passes: PackedVector2Array = definition.pass_points
	if ridges.size() < 2 or ridges.size() % 2 != 0 or ridges.size() > 4:
		errors.append("ridges must form 1 to 2 low flanking pairs.")
		return
	if definition.ridge_radius > MultiplayerMapBuilder.RIDGE_RADIUS_MAX + 0.01:
		errors.append("ridge radius must stay at or below %.1f m." % MultiplayerMapBuilder.RIDGE_RADIUS_MAX)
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
			if pass_point.distance_to(spawn) < 4.5 - 0.01:
				errors.append("pass %d must stay clear of spawns." % (pair_index + 1))
				break
	for ridge: Vector2 in ridges:
		if ridge.distance_to(map_center) < plain_radius + definition.ridge_radius:
			errors.append("ridges must sit off-center, outside the central battle plain.")
			return
		for spawn: Vector2 in definition.spawn_points:
			if ridge.distance_to(spawn) < definition.ridge_radius * 0.5 + 2.5 - 0.01:
				errors.append("ridge cores must stay clear of spawns.")
				return


static func _validate_forests(definition: MapDefinition, errors: PackedStringArray) -> void:
	if definition.forest_centers.is_empty():
		errors.append("at least one forest zone is required.")
		return
	for spawn: Vector2 in definition.spawn_points:
		var nearest: float = INF
		for center: Vector2 in definition.forest_centers:
			nearest = minf(nearest, spawn.distance_to(center))
		if nearest > 20.0 + 0.01:
			errors.append("every spawn needs a forest zone within 20 m.")
			break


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
		if definition.water_radius > 0.0 and definition.forest_centers.size() > 0:
			if TerrainShape.is_water(definition, forest_center.x, forest_center.y, 0.0):
				errors.append("forest zone %d center must sit on dry land." % (index + 1))


static func _validate_layout(definition: MapDefinition, errors: PackedStringArray) -> void:
	var preset: Dictionary = MapSizePreset.get_preset(definition.map_size_id)
	var multiplier: float = float(preset["resource_multiplier"])
	var ring_radius: float = float(preset["ring_radius"])
	var count: int = definition.spawn_points.size()
	var expected: Dictionary = {
		&"tree": MultiplayerMapBuilder._scaled(8 * count, multiplier),
		&"wood": 2 * count,
		&"stone": MultiplayerMapBuilder._scaled(2 * count, multiplier),
		&"gold": MultiplayerMapBuilder._scaled(2 * count, multiplier),
		&"berry": MultiplayerMapBuilder._scaled(2 * count, multiplier),
		&"sheep": 3 * count,
		&"deer": MultiplayerMapBuilder._scaled(count, multiplier),
		&"boar": MultiplayerMapBuilder._scaled(count, multiplier),
		&"fish": MultiplayerMapBuilder.fish_total(multiplier),
	}
	var layout: Array[Dictionary] = MultiplayerMapBuilder.build_resource_layout(definition)
	var counts: Dictionary = {}
	var positions: Array[Vector2] = []
	var kinds: Array[StringName] = []
	var tree_indices: Array[int] = []
	var usable: Rect2 = definition.playable_bounds.grow(-MultiplayerMapBuilder.LAND_INSET)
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
			if not TerrainShape.is_lake(definition, pos.x, pos.y):
				errors.append("fish node %d must sit in the lake." % index)
		else:
			if TerrainShape.is_water(definition, pos.x, pos.y, 0.0) or TerrainShape.is_ford(definition, pos.x, pos.y):
				errors.append("%s node %d must sit on dry land." % [String(kind), index])
			for ridge: Vector2 in definition.ridge_centers:
				if pos.distance_to(ridge) <= definition.ridge_radius * 0.5:
					errors.append("%s node %d must stay out of ridge cores." % [String(kind), index])
					break
			for pass_point: Vector2 in definition.pass_points:
				if pos.distance_to(pass_point) < 1.2 - 0.01:
					errors.append("%s node %d must stay out of pass pinches." % [String(kind), index])
					break
		for spawn: Vector2 in definition.spawn_points:
			if pos.distance_to(spawn) < 3.0 - 0.01:
				errors.append("%s node %d must stay 3 m clear of spawns." % [String(kind), index])
				break
		if kind == &"tree":
			tree_indices.append(index)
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
	_validate_spacing(positions, kinds, tree_indices, errors)
	_validate_clusters(definition, layout, ring_radius, errors)


static func _validate_amount(kind: StringName, amount: int, index: int, errors: PackedStringArray) -> void:
	var ok: bool = true
	match kind:
		&"wood":
			ok = amount >= 110 and amount <= 140
		&"sheep":
			ok = amount == 110
		&"stone":
			ok = amount >= 450 and amount <= 550
		&"gold":
			ok = amount >= 500 and amount <= 650
		&"berry":
			ok = amount >= 320 and amount <= 380
		&"deer":
			ok = amount == 150
		&"boar":
			ok = amount == 200
		&"fish":
			ok = amount == 400
	if not ok:
		errors.append("%s node %d has invalid amount %d." % [String(kind), index, amount])


static func _validate_spacing(
	positions: Array[Vector2], kinds: Array[StringName], tree_indices: Array[int], errors: PackedStringArray
) -> void:
	for first: int in range(positions.size()):
		for second: int in range(first + 1, positions.size()):
			var distance: float = positions[first].distance_to(positions[second])
			if distance < MultiplayerMapBuilder.NODE_SPACING - SPACING_TOLERANCE:
				errors.append("resource nodes %d and %d are closer than 2.2 m." % [first, second])
				return
			var both_trees: bool = kinds[first] == &"tree" and kinds[second] == &"tree"
			if both_trees and distance < 2.4 - SPACING_TOLERANCE:
				errors.append("grove trees %d and %d are closer than 2.4 m." % [first, second])
				return
	for tree_index: int in tree_indices:
		var nearest: float = INF
		for other: int in tree_indices:
			if other == tree_index:
				continue
			nearest = minf(nearest, positions[tree_index].distance_to(positions[other]))
		if nearest > 3.05:
			errors.append("tree node %d must sit in a compact grove (nearest tree > 3.0 m)." % tree_index)
			return


static func _validate_clusters(
	definition: MapDefinition, layout: Array[Dictionary], ring_radius: float, errors: PackedStringArray
) -> void:
	for spawn_index: int in range(definition.spawn_points.size()):
		var spawn: Vector2 = definition.spawn_points[spawn_index]
		var wood: int = 0
		var trees: int = 0
		var sheep: int = 0
		var berries: int = 0
		var stone: int = 0
		var gold: int = 0
		var nearby_limit: float = maxf(12.0, ring_radius * 0.8) + 0.5
		for entry: Dictionary in layout:
			var kind: StringName = entry["kind"] as StringName
			var pos: Vector2 = entry["pos"] as Vector2
			var distance: float = pos.distance_to(spawn)
			if kind == &"wood" and distance >= 4.45 and distance <= 8.55:
				wood += 1
			elif kind == &"tree" and distance <= 20.01:
				trees += 1
			elif kind == &"sheep" and distance >= 4.0 and distance <= 7.5:
				sheep += 1
			elif kind == &"berry" and distance <= nearby_limit:
				berries += 1
			elif kind == &"stone" and distance <= nearby_limit:
				stone += 1
			elif kind == &"gold" and distance <= nearby_limit:
				gold += 1
		if wood < 2:
			errors.append("spawn %d needs 2 wood starter stacks within 4.5..8.5 m." % (spawn_index + 1))
		if trees < 4:
			errors.append("spawn %d needs a grove of at least 4 trees within 20 m." % (spawn_index + 1))
		if sheep < 3:
			errors.append("spawn %d needs 3 sheep nearby." % (spawn_index + 1))
		if berries < 1 or stone < 1 or gold < 1:
			errors.append("spawn %d needs berry, stone and gold in its fair cluster." % (spawn_index + 1))


static func _edge_distance(rect: Rect2, point: Vector2) -> float:
	return minf(
		minf(absf(point.x - rect.position.x), absf(point.x - rect.end.x)),
		minf(absf(point.y - rect.position.y), absf(point.y - rect.end.y))
	)
