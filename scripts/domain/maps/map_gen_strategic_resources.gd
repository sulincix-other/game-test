class_name MapGenStrategicResources
extends RefCounted

const LOADER = preload("res://scripts/domain/maps/map_definition_loader.gd")
const CONFIG = preload("res://scripts/domain/maps/map_gen_config.gd")

static func place_gold_and_stone_clusters(
	definition: MapDefinition,
	archetype_id: StringName,
	rng: RandomNumberGenerator
) -> void:
	var rules = LOADER.get_archetype_rules(archetype_id)
	var resource_placement = LOADER.get_resource_placement()
	
	if rules.is_empty() or resource_placement.is_empty():
		return
	
	var gold_rules = resource_placement.get("gold_mines", {})
	var stone_rules = resource_placement.get("stone_mines", {})
	var constraints = resource_placement.get("placement_constraints", {})
	
	var gold_centers: PackedVector2Array = []
	var stone_centers: PackedVector2Array = []
	
	var spawn_points = _get_spawn_positions(definition)
	
	for spawn_idx: int in range(spawn_points.size()):
		var spawn: Vector2 = spawn_points[spawn_idx]
		
		_place_home_resource_cluster(
			spawn, spawn_idx, definition, gold_rules.get("home_cluster", {}),
			gold_centers, true, constraints, rng
		)
		
		_place_home_resource_cluster(
			spawn, spawn_idx, definition, stone_rules.get("home_cluster", {}),
			stone_centers, false, constraints, rng
		)
	
	_place_contested_clusters(
		spawn_points, definition, gold_rules.get("forward_clusters", {}),
		gold_centers, true, constraints, rng
	)
	
	_place_contested_clusters(
		spawn_points, definition, stone_rules.get("forward_clusters", {}),
		stone_centers, false, constraints, rng
	)


static func _get_spawn_positions(definition: MapDefinition) -> Array[Vector2]:
	var spawns: Array[Vector2] = []
	for slot: int in range(definition.get_spawn_count()):
		spawns.append(definition.get_spawn_xz(slot))
	return spawns


static func _place_home_resource_cluster(
	spawn: Vector2,
	spawn_idx: int,
	definition: MapDefinition,
	cluster_rules: Dictionary,
	target_centers: PackedVector2Array,
	is_gold: bool,
	constraints: Dictionary,
	rng: RandomNumberGenerator
) -> void:
	if cluster_rules.is_empty():
		return
	
	var count = cluster_rules.get("count", 0)
	var distance_range = cluster_rules.get("distance_from_spawn", [5.0, 8.0])
	var nodes_per_cluster = cluster_rules.get("nodes_per_cluster", 1)
	
	for attempt: int in range(count * 3):
		var angle: float = rng.randf() * TAU
		var distance: float = rng.randf_range(distance_range[0], distance_range[1])
		var center: Vector2 = spawn + Vector2(cos(angle), sin(angle)) * distance
		
		if _is_valid_cluster_position(center, definition, constraints, target_centers):
			target_centers.append(center)
			if target_centers.size() >= count:
				break


static func _place_contested_clusters(
	spawn_points: Array[Vector2],
	definition: MapDefinition,
	cluster_rules: Dictionary,
	target_centers: PackedVector2Array,
	is_gold: bool,
	constraints: Dictionary,
	rng: RandomNumberGenerator
) -> void:
	if cluster_rules.is_empty() or spawn_points.is_empty():
		return
	
	var count = cluster_rules.get("count", 0)
	var distance_range = cluster_rules.get("distance_from_spawn", [15.0, 25.0])
	var playable_bounds = definition.playable_bounds
	var center: Vector2 = playable_bounds.position + playable_bounds.size * 0.5
	
	for attempt: int in range(count * 5):
		var angle: float = rng.randf() * TAU
		var distance: float = rng.randf_range(distance_range[0], distance_range[1])
		var candidate: Vector2 = center + Vector2(cos(angle), sin(angle)) * distance
		
		if not playable_bounds.has_point(candidate):
			continue
		
		var far_from_all_spawns: bool = true
		for spawn: Vector2 in spawn_points:
			if spawn.distance_to(candidate) < 8.0:
				far_from_all_spawns = false
				break
		
		if far_from_all_spawns and _is_valid_cluster_position(candidate, definition, constraints, target_centers):
			target_centers.append(candidate)
			if target_centers.size() >= count:
				break


static func _is_valid_cluster_position(
	center: Vector2,
	definition: MapDefinition,
	constraints: Dictionary,
	existing_centers: PackedVector2Array
) -> bool:
	var min_dist_between = constraints.get("minimum_distance_between_clusters", 6.0)
	var min_dist_water = constraints.get("minimum_distance_from_water", 1.0)
	var avoid_spawn_clearance = constraints.get("avoid_spawn_clearance_radius", 4.8)
	var avoid_forest = constraints.get("avoid_forest_centers", 3.0)
	
	for existing: Vector2 in existing_centers:
		if center.distance_to(existing) < min_dist_between:
			return false
	
	if _near_water(center, definition, min_dist_water):
		return false
	
	var spawn_points = _get_spawn_positions(definition)
	for spawn: Vector2 in spawn_points:
		if center.distance_to(spawn) < avoid_spawn_clearance:
			return false
	
	for forest_idx: int in range(definition.forest_centers.size()):
		if center.distance_to(definition.forest_centers[forest_idx]) < avoid_forest:
			return false
	
	return true


static func _near_water(center: Vector2, definition: MapDefinition, min_distance: float) -> bool:
	if definition.water_radius > 0.0:
		if center.distance_to(definition.water_center) < definition.water_radius + min_distance:
			return true
	
	for pond_idx: int in range(definition.extra_water_centers.size()):
		if center.distance_to(definition.extra_water_centers[pond_idx]) < definition.extra_water_radii[pond_idx] + min_distance:
			return true
	
	return false
