class_name MapGenForestSystem
extends RefCounted
## Age of Empires-inspired forest generation system.
## Forests come in types: dense (impassable, resource-rich), stealth (walkable, dense),
## and loose (scattered, sparse). Distribution follows player strategy patterns.

const LOADER = preload("res://scripts/domain/maps/map_definition_loader.gd")

# Forest type constants
const FOREST_DENSE = "dense"          # Impassable, >70% density, resource-rich
const FOREST_STEALTH = "stealth"      # Walkable, 40-60% density, hidden units
const FOREST_LOOSE = "loose"          # Very sparse, <30% density, individual trees

# Theme constants
const THEME_TEMPERATE = "temperate"   # Oak, beech, birch
const THEME_PINE = "pine"             # Spruce, fir, pine
const THEME_SPARSE = "sparse"         # Acacia, palm, desert


static func generate_forests(
	definition: MapDefinition,
	forest_config: Dictionary,
	rng: RandomNumberGenerator
) -> void:
	if not forest_config.get("enabled", true):
		return

	var bounds = definition.playable_bounds
	var spawn_points = PackedVector2Array()
	for slot in range(definition.player_capacity):
		spawn_points.append(definition.get_spawn_xz(slot))

	var home_forests: Array[Dictionary] = []
	var side_forests: Array[Dictionary] = []
	var perimeter_forests: Array[Dictionary] = []

	# Home forests - dense, strategically placed near spawn
	_generate_home_forests(definition, home_forests, spawn_points, rng)

	# Side forests - medium density, mid-distance from spawn
	_generate_side_forests(definition, side_forests, spawn_points, rng)

	# Perimeter forests - sparse/loose, map edges
	_generate_perimeter_forests(definition, perimeter_forests, spawn_points, rng)

	# Compile into definition arrays
	var all_forests: Array[Dictionary] = []
	all_forests.append_array(home_forests)
	all_forests.append_array(side_forests)
	all_forests.append_array(perimeter_forests)

	# Apply to definition
	var centers: PackedVector2Array = []
	var radii: PackedFloat32Array = []
	var themes: PackedStringArray = []
	var forest_types: PackedStringArray = []
	var densities: PackedFloat32Array = []

	for forest: Dictionary in all_forests:
		centers.append(forest.center)
		radii.append(forest.radius)
		themes.append(forest.theme)
		forest_types.append(forest.forest_type)
		densities.append(forest.density)

	definition.forest_centers = centers
	definition.forest_radii = radii
	definition.forest_themes = themes
	definition.forest_types = forest_types
	definition.forest_densities = densities


static func _generate_home_forests(
	definition: MapDefinition,
	forests: Array[Dictionary],
	spawn_points: PackedVector2Array,
	rng: RandomNumberGenerator
) -> void:
	# 2-3 dense home woodlines per spawn, kept outside the spawn clearing so
	# the starting resource ring stays reachable.
	var forest_config: Dictionary = LOADER.get_forest_strategy()
	var home_rules: Dictionary = forest_config.get("forest_placement_zones", {}).get("home_forests", {})
	var distance_range: Array = home_rules.get("distance_from_spawn", [2.0, 5.0]) as Array
	var radius_range: Array = (home_rules.get("radius_range", [3.8, 8.0]) as Array).duplicate()
	radius_range[0] = maxf(float(radius_range[0]), MapDefinition.MIN_FOREST_RADIUS)
	radius_range[1] = minf(float(radius_range[1]), MapDefinition.MAX_FOREST_RADIUS)

	for spawn_idx: int in range(spawn_points.size()):
		var spawn: Vector2 = spawn_points[spawn_idx]
		var forests_per_spawn: int = rng.randi_range(1, 2)
		for _attempt: int in range(forests_per_spawn * 8):
			if forests.size() >= spawn_points.size() * 2:
				break
			var radius: float = rng.randf_range(float(radius_range[0]), float(radius_range[1]))
			var min_distance: float = maxf(float(distance_range[0]), radius + 8.0)
			var max_distance: float = maxf(float(distance_range[1]), min_distance + 4.0)
			var angle: float = rng.randf() * TAU
			var distance: float = rng.randf_range(min_distance, max_distance)
			var center: Vector2 = spawn + Vector2(cos(angle), sin(angle)) * distance
			if not _is_valid_forest_position(center, radius, forests, spawn_points, definition):
				continue
			var theme: String = [THEME_TEMPERATE, THEME_PINE][rng.randi() % 2]
			forests.append({
				"center": center,
				"radius": radius,
				"theme": theme,
				"forest_type": FOREST_DENSE,
				"density": rng.randf_range(0.70, 0.85),
				"purpose": "home_economy"
			})


static func _generate_side_forests(
	definition: MapDefinition,
	forests: Array[Dictionary],
	spawn_points: PackedVector2Array,
	rng: RandomNumberGenerator
) -> void:
	# 2-3 contested woodlines per spawn, mid-distance.
	var forest_config: Dictionary = LOADER.get_forest_strategy()
	var side_rules: Dictionary = forest_config.get("forest_placement_zones", {}).get("side_forests", {})
	var distance_range: Array = side_rules.get("distance_from_spawn", [8.0, 14.0]) as Array
	var radius_range: Array = (side_rules.get("radius_range", [3.8, 8.0]) as Array).duplicate()
	radius_range[0] = maxf(float(radius_range[0]), MapDefinition.MIN_FOREST_RADIUS)
	radius_range[1] = minf(float(radius_range[1]), MapDefinition.MAX_FOREST_RADIUS)

	for spawn_idx: int in range(spawn_points.size()):
		var spawn: Vector2 = spawn_points[spawn_idx]
		var forests_per_spawn: int = rng.randi_range(1, 2)
		for _attempt: int in range(forests_per_spawn * 10):
			if forests.size() >= spawn_points.size() * 2:
				break
			var radius: float = rng.randf_range(float(radius_range[0]), float(radius_range[1]))
			var min_distance: float = maxf(float(distance_range[0]), radius + 8.0)
			var max_distance: float = maxf(float(distance_range[1]), min_distance + 4.0)
			var angle: float = rng.randf() * TAU
			var distance: float = rng.randf_range(min_distance, max_distance)
			var center: Vector2 = spawn + Vector2(cos(angle), sin(angle)) * distance
			if not _is_valid_forest_position(center, radius, forests, spawn_points, definition):
				continue
			var forest_type: String = [FOREST_DENSE, FOREST_STEALTH][rng.randi() % 2]
			var density: float = 0.60 if forest_type == FOREST_STEALTH else 0.75
			forests.append({
				"center": center,
				"radius": radius,
				"theme": THEME_PINE,
				"forest_type": forest_type,
				"density": rng.randf_range(density - 0.05, density + 0.05),
				"purpose": "contested_expansion"
			})


static func _generate_perimeter_forests(
	definition: MapDefinition,
	forests: Array[Dictionary],
	spawn_points: PackedVector2Array,
	rng: RandomNumberGenerator
) -> void:
	# 1-2 sparse edge woodlands per spawn, far distance.
	var forest_config: Dictionary = LOADER.get_forest_strategy()
	var perimeter_rules: Dictionary = forest_config.get("forest_placement_zones", {}).get("perimeter_forests", {})
	var distance_range: Array = perimeter_rules.get("distance_from_spawn", [15.0, 24.0]) as Array
	var radius_range: Array = (perimeter_rules.get("radius_range", [3.8, 8.0]) as Array).duplicate()
	radius_range[0] = maxf(float(radius_range[0]), MapDefinition.MIN_FOREST_RADIUS)
	radius_range[1] = minf(float(radius_range[1]), MapDefinition.MAX_FOREST_RADIUS)

	for spawn_idx: int in range(spawn_points.size()):
		var spawn: Vector2 = spawn_points[spawn_idx]
		var forests_per_spawn: int = 1
		for _attempt: int in range(forests_per_spawn * 12):
			if forests.size() >= spawn_points.size():
				break
			var radius: float = rng.randf_range(float(radius_range[0]), float(radius_range[1]))
			var min_distance: float = maxf(float(distance_range[0]), radius + 8.0)
			var max_distance: float = maxf(float(distance_range[1]), min_distance + 4.0)
			var angle: float = rng.randf() * TAU
			var distance: float = rng.randf_range(min_distance, max_distance)
			var center: Vector2 = spawn + Vector2(cos(angle), sin(angle)) * distance
			if not _is_valid_forest_position(center, radius, forests, spawn_points, definition):
				continue
			var forest_type: String = [FOREST_LOOSE, FOREST_STEALTH][rng.randi() % 2]
			var density: float = 0.30 if forest_type == FOREST_LOOSE else 0.50
			forests.append({
				"center": center,
				"radius": radius,
				"theme": THEME_SPARSE,
				"forest_type": forest_type,
				"density": rng.randf_range(density - 0.05, density + 0.05),
				"purpose": "map_edge_defense"
			})


static func _is_valid_forest_position(
	center: Vector2,
	radius: float,
	existing_forests: Array[Dictionary],
	spawn_points: PackedVector2Array,
	definition: MapDefinition
) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	if not bounds.has_point(center):
		return false
	if TerrainShape.is_water(definition, center.x, center.y, 1.0):
		return false
	if TerrainShape.water_distance(definition, center.x, center.y) < 2.0:
		return false
	for spawn: Vector2 in spawn_points:
		if center.distance_to(spawn) < radius + 8.0:
			return false
	for forest: Dictionary in existing_forests:
		if center.distance_to(forest.center as Vector2) < maxf(8.0, radius + float(forest.radius) + 1.0):
			return false
	return true
