class_name MapDefinitionFromJson
extends RefCounted

static func load_maps_library(from_assets: bool = true) -> Dictionary:
	var path = "res://assets/maps/maps_library.json" if from_assets else "res://data/maps/maps_library.json"
	var file = FileAccess.open(path, FileAccess.READ)

	if file == null and from_assets:
		path = "res://data/maps/maps_library.json"
		file = FileAccess.open(path, FileAccess.READ)

	if file == null:
		push_error("Failed to load maps library from %s" % path)
		return {}

	var json = JSON.new()
	var error = json.parse(file.get_as_text())
	if error != OK:
		push_error("JSON parse error in %s: %s" % [path, json.get_error_message()])
		return {}
	return json.data as Dictionary


static func get_all_map_ids() -> PackedStringArray:
	var library = load_maps_library()
	var maps = library.get("maps", [])
	var ids: PackedStringArray = []
	for map_data: Dictionary in maps:
		var map_id = map_data.get("map_id", "")
		if not map_id.is_empty():
			ids.append(map_id)
	return ids


static func get_map_by_id(map_id: String) -> Dictionary:
	var library = load_maps_library()
	var maps = library.get("maps", [])
	for map_data: Dictionary in maps:
		if map_data.get("map_id", "") == map_id:
			return map_data

	var individual_path = "res://assets/maps/%s.json" % map_id.to_lower().replace(".", "_")
	var file = FileAccess.open(individual_path, FileAccess.READ)
	if file != null:
		var json = JSON.new()
		if json.parse(file.get_as_text()) == OK:
			var data = json.data as Dictionary
			if data.has("map_id"):
				return data

	return {}


static func create_map_definition(map_id: String) -> MapDefinition:
	var map_data = get_map_by_id(map_id)
	if map_data.is_empty():
		push_error("Map not found: %s" % map_id)
		return null

	# JSON artık generation_config içerir, seed ile procedural generation yapacağız
	var generation_config = map_data.get("generation_config", {})

	if generation_config.is_empty():
		push_error("Map %s has no generation_config" % map_id)
		return null

	# MapGenerator kullanarak harita oluştur
	var seed_value = map_data.get("seed", 42)
	var archetype_id = StringName(map_data.get("archetype_id", "mainland"))

	var rng = RandomNumberGenerator.new()
	rng.seed = seed_value

	var definition = MapDefinition.new()

	# Temel bilgiler
	definition.map_id = StringName(map_data.get("map_id", ""))
	definition.display_name = map_data.get("display_name", "")
	definition.biome = StringName(generation_config.get("biome", "meadow"))
	definition.player_capacity = map_data.get("player_capacity", 2)
	definition.map_type_id = archetype_id

	# Ground size
	var ground_size = generation_config.get("ground_size", [80, 72])
	definition.ground_size = Vector2(ground_size[0], ground_size[1])

	# Playable bounds (ground_size'ı kullanarak hesapla)
	var size_x = ground_size[0] as float
	var size_y = ground_size[1] as float
	definition.playable_bounds = Rect2(-size_x / 2.0, -size_y / 2.0, size_x, size_y)

	# Spawn points (player_capacity'e göre yerleştir)
	_generate_spawn_points(definition, rng)

	# JSON generation_config kullanarak harita öğelerini oluştur
	_apply_generation_config(definition, generation_config, rng)

	# Stratejik kaynakları oluştur
	_generate_strategic_resources(definition, generation_config, rng)

	return definition


static func _apply_generation_config(definition: MapDefinition, config: Dictionary, rng: RandomNumberGenerator) -> void:
	var water_config = config.get("water", {})
	var forest_config = config.get("forests", {})
	var terrain_config = config.get("terrain_features", {})

	# Su oluştur
	_generate_water(definition, water_config, rng)

	# Ormanlar oluştur
	_generate_forests(definition, forest_config, rng)

	# Arazi öğeleri oluştur
	_generate_terrain(definition, terrain_config, rng)


static func _generate_water(definition: MapDefinition, water_config: Dictionary, rng: RandomNumberGenerator) -> void:
	# Birincil göl
	if water_config.get("primary_lake", false):
		var radius_range = water_config.get("lake_radius_range", [4.5, 7.0])
		definition.water_radius = rng.randf_range(radius_range[0], radius_range[1])
		definition.water_center = _random_point_in_bounds(definition.playable_bounds, 0.3, rng)
		definition.water_level = water_config.get("water_level", -0.35)
		definition.water_depth = water_config.get("water_depth", 0.65)

	# Nehir
	if water_config.get("river_enabled", false):
		var width_range = water_config.get("river_width_range", [2.5, 4.0])
		definition.river_width = rng.randf_range(width_range[0], width_range[1])
		definition.river_depth = water_config.get("river_depth", 0.5)
		_generate_river_path(definition, water_config, rng)

		# Geçitler
		var ford_count = water_config.get("ford_count", 1)
		for ford_idx in range(ford_count):
			if definition.river_points.size() >= 2:
				var point_idx = rng.randi_range(1, definition.river_points.size() - 2)
				definition.ford_points.append(definition.river_points[point_idx])
		definition.ford_radius = water_config.get("ford_radius", 1.8)

	# Göletler
	var ponds_count_range = water_config.get("ponds_count_range", [0, 0])
	if ponds_count_range[0] > 0:
		var pond_count = rng.randi_range(ponds_count_range[0], ponds_count_range[1])
		var pond_radius_range = water_config.get("pond_radius_range", [1.5, 3.5])
		for pond_idx in range(pond_count):
			var center = _random_point_in_bounds(definition.playable_bounds, 0.2, rng)
			var radius = rng.randf_range(pond_radius_range[0], pond_radius_range[1])
			definition.extra_water_centers.append(center)
			definition.extra_water_radii.append(radius)

	# Adalar
	var islands_count_range = water_config.get("islands_count_range", [0, 0])
	if islands_count_range[0] > 0:
		var island_count = rng.randi_range(islands_count_range[0], islands_count_range[1])
		var island_radius_range = water_config.get("island_radius_range", [8.0, 18.0])
		for island_idx in range(island_count):
			var center = _random_point_in_bounds(definition.playable_bounds, 0.2, rng)
			var radius = rng.randf_range(island_radius_range[0], island_radius_range[1])
			definition.land_centers.append(center)
			definition.land_radii.append(radius)
		definition.land_elevation = water_config.get("island_elevation", 0.35)


static func _generate_river_path(definition: MapDefinition, water_config: Dictionary, rng: RandomNumberGenerator) -> void:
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

	for waypoint_idx in range(waypoint_count):
		var t = float(waypoint_idx + 1) / float(waypoint_count + 1)
		var base_waypoint = start_pos.lerp(end_pos, t)
		var variance = rng.randf_range(-inset_bounds.size.x * 0.1, inset_bounds.size.x * 0.1)
		var perpendicular = (end_pos - start_pos).normalized().rotated(PI * 0.5)
		waypoints.append(base_waypoint + perpendicular * variance)

	waypoints.append(end_pos)
	definition.river_points = waypoints


static func _generate_forests(definition: MapDefinition, forest_config: Dictionary, rng: RandomNumberGenerator) -> void:
	if not forest_config.get("enabled", true):
		return

	# Age of Empires inspired forest system
	var forest_gen = preload("res://scripts/domain/maps/map_gen_forest_system.gd")
	forest_gen.generate_forests(definition, forest_config, rng)


static func _generate_terrain(definition: MapDefinition, terrain_config: Dictionary, rng: RandomNumberGenerator) -> void:
	# Dağlar
	var mountains_count_range = terrain_config.get("mountains_count_range", [0, 0])
	if mountains_count_range[0] > 0:
		var mountain_count = rng.randi_range(mountains_count_range[0], mountains_count_range[1])
		var radius_range = terrain_config.get("mountain_radius_range", [5.0, 10.0])
		var height_range = terrain_config.get("mountain_height_range", [4.0, 8.0])

		for mountain_idx in range(mountain_count):
			var center = _random_point_in_bounds(definition.playable_bounds, 0.2, rng)
			var radius = rng.randf_range(radius_range[0], radius_range[1])
			var height = rng.randf_range(height_range[0], height_range[1])
			definition.mountain_centers.append(center)
			definition.mountain_radii.append(radius)
			definition.mountain_heights.append(height)

	# Tepeler
	var hills_count_range = terrain_config.get("hills_count_range", [0, 0])
	if hills_count_range[0] > 0:
		var hill_count = rng.randi_range(hills_count_range[0], hills_count_range[1])
		var radius_range = terrain_config.get("hill_radius_range", [5.0, 8.0])
		var height_range = terrain_config.get("hill_height_range", [2.0, 4.0])

		for hill_idx in range(hill_count):
			var center = _random_point_in_bounds(definition.playable_bounds, 0.15, rng)
			var radius = rng.randf_range(radius_range[0], radius_range[1])
			var height = rng.randf_range(height_range[0], height_range[1])
			definition.hill_centers.append(center)
			definition.hill_radii.append(radius)
			definition.hill_heights.append(height)

	# Caddeler
	var ridges_count = terrain_config.get("ridges_count", 0)
	for ridge_idx in range(ridges_count):
		var center = _random_point_in_bounds(definition.playable_bounds, 0.2, rng)
		definition.ridge_centers.append(center)


static func _random_point_in_bounds(bounds: Rect2, edge_inset: float, rng: RandomNumberGenerator) -> Vector2:
	var inset_bounds = bounds.grow(-edge_inset * bounds.size.x)
	return Vector2(
		rng.randf_range(inset_bounds.position.x, inset_bounds.position.x + inset_bounds.size.x),
		rng.randf_range(inset_bounds.position.y, inset_bounds.position.y + inset_bounds.size.y)
	)


static func _generate_strategic_resources(definition: MapDefinition, config: Dictionary, rng: RandomNumberGenerator) -> void:
	var resource_config: Dictionary = config.get("strategic_resources", {}) as Dictionary
	if resource_config.is_empty():
		return

	var bounds: Rect2 = definition.playable_bounds
	var spawn_points: PackedVector2Array = []
	for slot: int in range(definition.player_capacity):
		spawn_points.append(definition.get_spawn_xz(slot))
	var center_point: Vector2 = bounds.position + bounds.size * 0.5
	var occupied: Array[Vector2] = []

	var gold_centers: PackedVector2Array = []
	var gold_counts: PackedInt32Array = []
	var stone_centers: PackedVector2Array = []
	var stone_counts: PackedInt32Array = []

	var gold_home_count: int = int(resource_config.get("gold_clusters_home", 3))
	for spawn: Vector2 in spawn_points:
		for _cluster_idx: int in range(gold_home_count):
			var site: Vector2 = _find_cluster_site(definition, spawn, 5.0, 8.0, occupied, rng)
			if site != Vector2.INF:
				occupied.append(site)
				gold_centers.append(site)
				gold_counts.append(rng.randi_range(2, 3))

	var gold_contested_count: int = int(resource_config.get("gold_clusters_contested", 2))
	for _cluster_idx: int in range(gold_contested_count):
		var site: Vector2 = _find_cluster_site(definition, center_point, 15.0, 25.0, occupied, rng)
		if site != Vector2.INF:
			occupied.append(site)
			gold_centers.append(site)
			gold_counts.append(rng.randi_range(1, 2))

	var stone_home_count: int = int(resource_config.get("stone_clusters_home", 2))
	for spawn: Vector2 in spawn_points:
		for _cluster_idx: int in range(stone_home_count):
			var site: Vector2 = _find_cluster_site(definition, spawn, 6.0, 9.0, occupied, rng)
			if site != Vector2.INF:
				occupied.append(site)
				stone_centers.append(site)
				stone_counts.append(rng.randi_range(1, 2))

	var stone_contested_count: int = int(resource_config.get("stone_clusters_contested", 2))
	for _cluster_idx: int in range(stone_contested_count):
		var site: Vector2 = _find_cluster_site(definition, center_point, 14.0, 24.0, occupied, rng)
		if site != Vector2.INF:
			occupied.append(site)
			stone_centers.append(site)
			stone_counts.append(rng.randi_range(1, 2))

	definition.gold_cluster_centers = gold_centers
	definition.gold_cluster_counts = gold_counts
	definition.stone_cluster_centers = stone_centers
	definition.stone_cluster_counts = stone_counts


static func _find_cluster_site(
	definition: MapDefinition,
	origin: Vector2,
	min_distance: float,
	max_distance: float,
	occupied: Array[Vector2],
	rng: RandomNumberGenerator
) -> Vector2:
	var bounds: Rect2 = definition.playable_bounds.grow(-2.0)
	for _attempt: int in range(48):
		var angle: float = rng.randf() * TAU
		var distance: float = rng.randf_range(min_distance, max_distance)
		var candidate: Vector2 = origin + Vector2(cos(angle), sin(angle)) * distance
		if not bounds.has_point(candidate):
			continue
		if _near_forest(candidate, definition, 3.0):
			continue
		if TerrainShape.is_water(definition, candidate.x, candidate.y, 1.0):
			continue
		if TerrainShape.water_distance(definition, candidate.x, candidate.y) < 1.0:
			continue
		var overlaps: bool = false
		for other: Vector2 in occupied:
			if candidate.distance_to(other) < 6.0:
				overlaps = true
				break
		if overlaps:
			continue
		return candidate
	return Vector2.INF

static func _near_forest(point: Vector2, definition: MapDefinition, min_distance: float) -> bool:
	for forest_idx in range(definition.forest_centers.size()):
		var center = definition.forest_centers[forest_idx]
		var radius = definition.forest_radii[forest_idx]
		if point.distance_to(center) < radius + min_distance:
			return true
	return false


static func _generate_spawn_points(definition: MapDefinition, rng: RandomNumberGenerator) -> void:
	var player_capacity = definition.player_capacity
	var bounds = definition.playable_bounds
	var center = bounds.position + bounds.size * 0.5
	var spawn_points: PackedVector2Array = []

	match player_capacity:
		2:
			# 1v1: karşı köşelerde
			var distance = minf(bounds.size.x, bounds.size.y) * 0.3
			spawn_points.append(center - Vector2(distance, distance))
			spawn_points.append(center + Vector2(distance, distance))

		4:
			# 2v2 veya FFA: 4 köşede
			var dx = bounds.size.x * 0.25
			var dy = bounds.size.y * 0.25
			spawn_points.append(center + Vector2(-dx, -dy))
			spawn_points.append(center + Vector2(dx, dy))
			spawn_points.append(center + Vector2(-dx, dy))
			spawn_points.append(center + Vector2(dx, -dy))

		_:
			# Default: merkez çevresinde daire
			var angle_step = TAU / player_capacity
			var radius = minf(bounds.size.x, bounds.size.y) * 0.3
			for i in range(player_capacity):
				var angle = angle_step * i
				spawn_points.append(center + Vector2(cos(angle), sin(angle)) * radius)

	definition.spawn_points = spawn_points
	if spawn_points.size() > 0:
		definition.spawn_position = Vector3(spawn_points[0].x, 0, spawn_points[0].y)

	if spawn_points.size() > 1:
		definition.opposing_spawn = Vector3(spawn_points[1].x, 0, spawn_points[1].y)
