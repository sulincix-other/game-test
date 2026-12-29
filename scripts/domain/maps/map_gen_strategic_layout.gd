class_name MapGenStrategicLayout
extends RefCounted

const LOADER = preload("res://scripts/domain/maps/map_definition_loader.gd")
const RESOURCES = preload("res://scripts/domain/maps/map_gen_strategic_resources.gd")

static func apply_archetype_strategy(
	definition: MapDefinition,
	archetype_id: StringName,
	rng: RandomNumberGenerator
) -> bool:
	var arch_def = LOADER.get_archetype_definition(archetype_id)
	if arch_def.is_empty():
		return false
	
	var rules = arch_def.get("rules", {})
	
	_apply_water_strategy(definition, rules.get("water", {}), rng)
	_apply_forest_strategy(definition, rules.get("forests", {}), rng)
	_apply_spawn_strategy(definition, rules.get("spawns", {}), rng)
	
	RESOURCES.place_gold_and_stone_clusters(definition, archetype_id, rng)
	
	return true


static func _apply_water_strategy(
	definition: MapDefinition,
	water_rules: Dictionary,
	rng: RandomNumberGenerator
) -> void:
	if water_rules.is_empty():
		return
	
	var has_primary_lake = water_rules.get("primary_lake", false)
	var has_river = water_rules.get("river_enabled", false)
	var ponds_count = water_rules.get("ponds_count_range", [0, 0])
	
	if has_primary_lake and definition.water_radius <= 0.0:
		var lake_radius_range = water_rules.get("lake_radius_range", [4.5, 7.0])
		definition.water_radius = rng.randf_range(lake_radius_range[0], lake_radius_range[1])
		if definition.water_center == Vector2.ZERO:
			definition.water_center = _random_point_in_bounds(definition.playable_bounds, 0.3, rng)
	
	if has_river and definition.river_points.is_empty():
		var width_range = water_rules.get("river_width_range", [2.5, 4.0])
		definition.river_width = rng.randf_range(width_range[0], width_range[1])
		_generate_river_path(definition, water_rules, rng)
		
		var ford_count = water_rules.get("river_fords", 1)
		for ford_idx: int in range(ford_count):
			if definition.river_points.size() >= 2:
				var point_idx = rng.randi_range(1, definition.river_points.size() - 2)
				definition.ford_points.append(definition.river_points[point_idx])
	
	if ponds_count[0] > 0:
		var pond_count = rng.randi_range(ponds_count[0], ponds_count[1])
		var pond_radius_range = water_rules.get("pond_radius_range", [1.5, 3.5])
		for pond_idx: int in range(pond_count):
			var center = _random_point_in_bounds(definition.playable_bounds, 0.2, rng)
			var radius = rng.randf_range(pond_radius_range[0], pond_radius_range[1])
			definition.extra_water_centers.append(center)
			definition.extra_water_radii.append(radius)


static func _generate_river_path(
	definition: MapDefinition,
	water_rules: Dictionary,
	rng: RandomNumberGenerator
) -> void:
	var bounds = definition.playable_bounds
	var inset = 2.0
	var inset_bounds = bounds.grow(-inset)
	
	var start_edge = rng.randi_range(0, 3)
	var start_pos: Vector2
	var end_pos: Vector2
	
	match start_edge:
		0:
			start_pos = Vector2(inset_bounds.position.x, rng.randf_range(inset_bounds.position.y, inset_bounds.position.y + inset_bounds.size.y))
			end_pos = Vector2(inset_bounds.position.x + inset_bounds.size.x, rng.randf_range(inset_bounds.position.y, inset_bounds.position.y + inset_bounds.size.y))
		1:
			start_pos = Vector2(inset_bounds.position.x + inset_bounds.size.x, rng.randf_range(inset_bounds.position.y, inset_bounds.position.y + inset_bounds.size.y))
			end_pos = Vector2(inset_bounds.position.x, rng.randf_range(inset_bounds.position.y, inset_bounds.position.y + inset_bounds.size.y))
		2:
			start_pos = Vector2(rng.randf_range(inset_bounds.position.x, inset_bounds.position.x + inset_bounds.size.x), inset_bounds.position.y)
			end_pos = Vector2(rng.randf_range(inset_bounds.position.x, inset_bounds.position.x + inset_bounds.size.x), inset_bounds.position.y + inset_bounds.size.y)
		3:
			start_pos = Vector2(rng.randf_range(inset_bounds.position.x, inset_bounds.position.x + inset_bounds.size.x), inset_bounds.position.y + inset_bounds.size.y)
			end_pos = Vector2(rng.randf_range(inset_bounds.position.x, inset_bounds.position.x + inset_bounds.size.x), inset_bounds.position.y)
	
	var waypoint_count = rng.randi_range(2, 4)
	var waypoints: PackedVector2Array = [start_pos]
	
	for waypoint_idx: int in range(waypoint_count):
		var t = float(waypoint_idx + 1) / float(waypoint_count + 1)
		var base_waypoint = start_pos.lerp(end_pos, t)
		var variance = rng.randf_range(-inset_bounds.size.x * 0.1, inset_bounds.size.x * 0.1)
		var perpendicular = (end_pos - start_pos).normalized().rotated(PI * 0.5)
		waypoints.append(base_waypoint + perpendicular * variance)
	
	waypoints.append(end_pos)
	definition.river_points = waypoints


static func _apply_forest_strategy(
	definition: MapDefinition,
	forest_rules: Dictionary,
	rng: RandomNumberGenerator
) -> void:
	if forest_rules.is_empty() or not forest_rules.get("enabled", true):
		return
	
	var zones_count = forest_rules.get("zones_count", 3)
	var radius_range = forest_rules.get("forest_radius_range", [3.5, 5.5])
	var placement_strategy = forest_rules.get("placement", "strategic_perimeter")
	var forest_strategy = LOADER.get_forest_strategy()
	var separation = forest_strategy.get("separation_rules", {})
	var min_dist_between = separation.get("minimum_distance_between_zone_centers", 8.0)
	var min_dist_water = separation.get("minimum_distance_from_water", 2.0)
	
	var spawns = PackedVector2Array()
	for slot: int in range(definition.get_spawn_count()):
		spawns.append(definition.get_spawn_xz(slot))
	
	var forest_zones = forest_strategy.get("forest_placement_zones", {})
	
	match placement_strategy:
		"strategic_perimeter":
			_place_home_forests(definition, forest_zones.get("home_forests", {}), spawns, zones_count / 3, rng, min_dist_between, min_dist_water)
			_place_side_forests(definition, forest_zones.get("side_forests", {}), spawns, zones_count / 3, rng, min_dist_between, min_dist_water)
			_place_perimeter_forests(definition, forest_zones.get("perimeter_forests", {}), spawns, zones_count / 3 + 1, rng, min_dist_between, min_dist_water)
		"scattered":
			_place_scattered_forests(definition, forest_zones, zones_count, rng, min_dist_between, min_dist_water)
		"near_water":
			_place_water_adjacent_forests(definition, forest_zones, zones_count, rng, min_dist_between, min_dist_water)


static func _place_home_forests(
	definition: MapDefinition,
	zone_rules: Dictionary,
	spawns: PackedVector2Array,
	count: int,
	rng: RandomNumberGenerator,
	min_dist_between: float,
	min_dist_water: float
) -> void:
	var distance_range = zone_rules.get("distance_from_spawn", [2.0, 5.0])
	var radius_range = zone_rules.get("radius_range", [3.5, 5.5])
	
	for spawn_idx: int in range(spawns.size()):
		for attempt: int in range(count * 3):
			var spawn = spawns[spawn_idx]
			var angle = rng.randf() * TAU
			var distance = rng.randf_range(distance_range[0], distance_range[1])
			var center = spawn + Vector2(cos(angle), sin(angle)) * distance
			
			if _is_valid_forest_position(center, definition, min_dist_between, min_dist_water):
				var radius = rng.randf_range(radius_range[0], radius_range[1])
				definition.forest_centers.append(center)
				definition.forest_radii.append(radius)
				definition.forest_themes.append("temperate")
				break


static func _place_side_forests(
	definition: MapDefinition,
	zone_rules: Dictionary,
	spawns: PackedVector2Array,
	count: int,
	rng: RandomNumberGenerator,
	min_dist_between: float,
	min_dist_water: float
) -> void:
	var distance_range = zone_rules.get("distance_from_spawn", [8.0, 14.0])
	var radius_range = zone_rules.get("radius_range", [4.0, 6.5])
	
	for attempt: int in range(count * 4):
		var spawn = spawns[rng.randi_range(0, spawns.size() - 1)]
		var angle = rng.randf() * TAU
		var distance = rng.randf_range(distance_range[0], distance_range[1])
		var center = spawn + Vector2(cos(angle), sin(angle)) * distance
		
		if definition.playable_bounds.has_point(center) and _is_valid_forest_position(center, definition, min_dist_between, min_dist_water):
			var radius = rng.randf_range(radius_range[0], radius_range[1])
			definition.forest_centers.append(center)
			definition.forest_radii.append(radius)
			definition.forest_themes.append("pine")


static func _place_perimeter_forests(
	definition: MapDefinition,
	zone_rules: Dictionary,
	spawns: PackedVector2Array,
	count: int,
	rng: RandomNumberGenerator,
	min_dist_between: float,
	min_dist_water: float
) -> void:
	var distance_range = zone_rules.get("distance_from_spawn", [15.0, 24.0])
	var radius_range = zone_rules.get("radius_range", [4.5, 7.5])
	
	for attempt: int in range(count * 5):
		var spawn = spawns[rng.randi_range(0, spawns.size() - 1)]
		var angle = rng.randf() * TAU
		var distance = rng.randf_range(distance_range[0], distance_range[1])
		var center = spawn + Vector2(cos(angle), sin(angle)) * distance
		
		if definition.playable_bounds.has_point(center) and _is_valid_forest_position(center, definition, min_dist_between, min_dist_water):
			var radius = rng.randf_range(radius_range[0], radius_range[1])
			definition.forest_centers.append(center)
			definition.forest_radii.append(radius)
			definition.forest_themes.append("sparse")


static func _place_scattered_forests(
	definition: MapDefinition,
	forest_zones: Dictionary,
	count: int,
	rng: RandomNumberGenerator,
	min_dist_between: float,
	min_dist_water: float
) -> void:
	for attempt: int in range(count * 6):
		var center = _random_point_in_bounds(definition.playable_bounds, 0.15, rng)
		if _is_valid_forest_position(center, definition, min_dist_between, min_dist_water):
			var radius = rng.randf_range(3.5, 5.5)
			definition.forest_centers.append(center)
			definition.forest_radii.append(radius)
			definition.forest_themes.append("temperate")


static func _place_water_adjacent_forests(
	definition: MapDefinition,
	forest_zones: Dictionary,
	count: int,
	rng: RandomNumberGenerator,
	min_dist_between: float,
	min_dist_water: float
) -> void:
	var water_points: PackedVector2Array = []
	
	if definition.water_radius > 0.0:
		water_points.append(definition.water_center)
	
	water_points.append_array(definition.extra_water_centers)
	
	if water_points.is_empty():
		_place_scattered_forests(definition, forest_zones, count, rng, min_dist_between, min_dist_water)
		return
	
	for attempt: int in range(count * 5):
		var water_point = water_points[rng.randi_range(0, water_points.size() - 1)]
		var angle = rng.randf() * TAU
		var distance = rng.randf_range(2.0, 6.0)
		var center = water_point + Vector2(cos(angle), sin(angle)) * distance
		
		if definition.playable_bounds.has_point(center) and _is_valid_forest_position(center, definition, min_dist_between, min_dist_water):
			var radius = rng.randf_range(2.0, 4.5)
			definition.forest_centers.append(center)
			definition.forest_radii.append(radius)
			definition.forest_themes.append("temperate")


static func _apply_spawn_strategy(
	definition: MapDefinition,
	spawn_rules: Dictionary,
	_rng: RandomNumberGenerator
) -> void:
	if spawn_rules.is_empty():
		return


static func _is_valid_forest_position(
	center: Vector2,
	definition: MapDefinition,
	min_dist_between: float,
	min_dist_water: float
) -> bool:
	for existing_idx: int in range(definition.forest_centers.size()):
		if center.distance_to(definition.forest_centers[existing_idx]) < min_dist_between:
			return false
	
	if definition.water_radius > 0.0:
		if center.distance_to(definition.water_center) < min_dist_water:
			return false
	
	for water_idx: int in range(definition.extra_water_centers.size()):
		if center.distance_to(definition.extra_water_centers[water_idx]) < min_dist_water:
			return false
	
	return true


static func _random_point_in_bounds(bounds: Rect2, edge_inset: float, rng: RandomNumberGenerator) -> Vector2:
	var inset_bounds = bounds.grow(-edge_inset * bounds.size.x)
	return Vector2(
		rng.randf_range(inset_bounds.position.x, inset_bounds.position.x + inset_bounds.size.x),
		rng.randf_range(inset_bounds.position.y, inset_bounds.position.y + inset_bounds.size.y)
	)
