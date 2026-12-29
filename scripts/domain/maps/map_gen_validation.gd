class_name MapGenValidation
extends RefCounted
## Final layout validation for [MapGenerator]'s duel valley generator.

const CORRIDORS = preload("res://scripts/domain/maps/map_gen_corridors.gd")
const FORESTS = preload("res://scripts/domain/maps/map_gen_forests.gd")


static func _layout_is_valid(definition: MapDefinition) -> bool:
	if not definition.validate().is_empty():
		return false
	if not _spawns_valid(definition):
		return false
	if definition.water_radius <= 0.0 or definition.river_points.size() < 3:
		return false
	if definition.ford_points.is_empty() or definition.ford_points.size() > 2:
		return false
	if definition.ridge_centers.size() < 2 or definition.pass_points.is_empty():
		return false
	var expected_zones: int = MapBiomeProfile.expected_forest_zone_count(definition)
	if definition.forest_centers.size() != expected_zones:
		return false
	var expected: Dictionary = MapBiomeProfile.expected_counts(definition)
	var layout: Array[Dictionary] = MapResourceLayout.build_shared(definition, FORESTS.get_forest_zones(definition))
	if layout.size() != MapResourceLayout.expected_total(expected):
		return false
	var counts: Dictionary = {}
	for entry: Dictionary in layout:
		var kind: StringName = entry["kind"] as StringName
		counts[kind] = int(counts.get(kind, 0)) + 1
	for kind: StringName in expected.keys():
		if int(counts.get(kind, 0)) != int(expected[kind]):
			return false
	var spawn: Vector2 = Vector2(definition.spawn_position.x, definition.spawn_position.z)
	var opposing: Vector2 = Vector2(definition.opposing_spawn.x, definition.opposing_spawn.z)
	if not CORRIDORS.corridors_open_pair(definition, spawn, opposing):
		return false
	if not MapOpenness.validate_open_space(definition, layout).is_empty():
		return false
	return true


static func _spawns_valid(definition: MapDefinition) -> bool:
	var spawn := Vector2(definition.spawn_position.x, definition.spawn_position.z)
	var opposing := Vector2(definition.opposing_spawn.x, definition.opposing_spawn.z)
	if definition.opposing_spawn == Vector3.ZERO:
		return false
	if spawn.distance_to(opposing) < 14.0:
		return false
	if not definition.playable_bounds.grow(-1.0).has_point(spawn):
		return false
	if not definition.playable_bounds.grow(-1.0).has_point(opposing):
		return false
	for point: Vector2 in [spawn, opposing]:
		if TerrainShape.is_water(definition, point.x, point.y, 0.0):
			return false
		if TerrainShape.is_ford(definition, point.x, point.y):
			return false
		if TerrainShape.water_distance(definition, point.x, point.y) < 5.8:
			return false
		if TerrainShape.river_distance(definition, point.x, point.y) < definition.river_width * 0.5 + 5.8:
			return false
		for ridge: Vector2 in definition.ridge_centers:
			if point.distance_to(ridge) < definition.ridge_radius + 2.5:
				return false
		for pass_point: Vector2 in definition.pass_points:
			if point.distance_to(pass_point) < 2.6:
				return false
	return true
