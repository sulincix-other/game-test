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
	return create_from_dict(map_data)


## Builds a definition from a parsed JSON map dictionary in either supported
## shape: legacy `generation_config` (procedural seed config) or the explicit
## layout written by [MapDefinitionToJson.definition_to_dict].
static func create_from_dict(map_data: Dictionary) -> MapDefinition:
	if map_data.is_empty():
		push_error("Map dictionary is empty")
		return null
	var mode_value: Variant = map_data.get("mode", "")
	if (mode_value is String or mode_value is StringName) and not String(mode_value).is_empty():
		return _create_mode_definition(map_data, StringName(String(mode_value)))
	var generation_config: Dictionary = map_data.get("generation_config", {}) as Dictionary
	if generation_config.is_empty():
		return _create_from_layout_dict(map_data)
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


static func _create_mode_definition(map_data: Dictionary, mode: StringName) -> MapDefinition:
	if not MapArchetypeRegistry.is_mode_id(mode):
		push_error("Unknown map mode: %s" % String(mode))
		return null
	var seed_value: int = int(map_data.get("seed", 42))
	var size_id: StringName = MapSizePreset.normalize(
		StringName(String(map_data.get("map_size_id", "duel")))
	)
	var capacity: int = int(map_data.get("player_capacity", MapSizePreset.get_capacity(size_id)))
	var definition: MapDefinition = MapGenerator.generate_for_match(
		seed_value, size_id, capacity, null, mode
	)
	if definition == null:
		return null
	definition.map_id = StringName(String(map_data.get("map_id", String(mode))))
	return definition


static func _create_from_layout_dict(map_data: Dictionary) -> MapDefinition:
	var definition := MapDefinition.new()
	definition.map_id = StringName(String(map_data.get("map_id", "")))
	definition.display_name = String(map_data.get("display_name", ""))
	definition.biome = StringName(String(map_data.get("biome", "meadow")))
	definition.player_capacity = clampi(int(map_data.get("player_capacity", 2)), 2, 8)
	definition.map_size_id = MapSizePreset.normalize(StringName(String(map_data.get("map_size_id", "duel"))))
	definition.map_type_id = MapArchetypeRegistry.normalize(StringName(String(map_data.get("archetype_id", "mainland"))))
	definition.terrain_seed = int(map_data.get("terrain_seed", map_data.get("seed", definition.terrain_seed)))
	definition.terrain_subdivisions = clampi(int(map_data.get("terrain_subdivisions", definition.terrain_subdivisions)), 2, 128)
	definition.terrain_hill_height = float(map_data.get("terrain_hill_height", definition.terrain_hill_height))
	var ground: Vector2 = _vec2_from(map_data.get("ground_size"), Vector2(144.0, 132.0))
	definition.ground_size = ground
	definition.playable_bounds = _rect_from(
		map_data.get("playable_bounds"), Rect2(-ground * 0.5, ground)
	)
	var spawns := PackedVector2Array()
	var raw_spawns: Variant = map_data.get("spawn_points", [])
	if raw_spawns is Array:
		for entry: Variant in raw_spawns as Array:
			spawns.append(_vec2_from(entry, Vector2.ZERO))
	definition.spawn_points = spawns
	var spawn_pos: Vector3 = _vec3_from(map_data.get("spawn_position"), Vector3.ZERO)
	var opposing_pos: Vector3 = _vec3_from(map_data.get("opposing_spawn"), Vector3.ZERO)
	if spawns.size() >= 1:
		definition.spawn_position = Vector3(spawns[0].x, 0.0, spawns[0].y)
	elif spawn_pos != Vector3.ZERO:
		definition.spawn_position = spawn_pos
	if spawns.size() >= 2:
		definition.opposing_spawn = Vector3(spawns[1].x, 0.0, spawns[1].y)
	elif opposing_pos != Vector3.ZERO:
		definition.opposing_spawn = opposing_pos
	_apply_layout_water(definition, map_data.get("water", {}) as Dictionary)
	_apply_layout_forests(definition, map_data.get("forests", {}) as Dictionary)
	_apply_layout_terrain(definition, map_data.get("terrain_features", {}) as Dictionary)
	_apply_layout_resources(definition, map_data.get("strategic_resources", {}) as Dictionary)
	return definition


static func _apply_layout_resources(definition: MapDefinition, resources: Dictionary) -> void:
	var gold: Variant = resources.get("gold_clusters", [])
	if gold is Array:
		for raw_cluster: Variant in gold as Array:
			if not (raw_cluster is Dictionary):
				continue
			var cluster: Dictionary = raw_cluster as Dictionary
			definition.gold_cluster_centers.append(_vec2_from(cluster.get("center"), Vector2.ZERO))
			definition.gold_cluster_counts.append(int(cluster.get("count", 1)))
	var stone: Variant = resources.get("stone_clusters", [])
	if stone is Array:
		for raw_cluster: Variant in stone as Array:
			if not (raw_cluster is Dictionary):
				continue
			var cluster: Dictionary = raw_cluster as Dictionary
			definition.stone_cluster_centers.append(_vec2_from(cluster.get("center"), Vector2.ZERO))
			definition.stone_cluster_counts.append(int(cluster.get("count", 1)))


static func _apply_layout_water(definition: MapDefinition, water: Dictionary) -> void:
	definition.water_level = float(water.get("water_level", definition.water_level))
	definition.water_depth = float(water.get("water_depth", definition.water_depth))
	definition.ford_radius = float(water.get("ford_radius", definition.ford_radius))
	if water.get("primary_lake", false):
		definition.water_center = _vec2_from(water.get("lake_center"), Vector2.ZERO)
		definition.water_radius = float(water.get("lake_radius", 0.0))
	if water.get("river_enabled", false):
		definition.river_width = float(water.get("river_width", 3.0))
		definition.river_depth = float(water.get("river_depth", 0.5))
		definition.river_points = _vec2_points_from(water.get("river_points"))
	var fords: PackedVector2Array = _vec2_points_from(water.get("ford_points"))
	if not fords.is_empty():
		definition.ford_points = fords
	var ponds: Variant = water.get("ponds", [])
	if ponds is Array:
		for raw_pond: Variant in ponds as Array:
			if not (raw_pond is Dictionary):
				continue
			var pond: Dictionary = raw_pond as Dictionary
			definition.extra_water_centers.append(_vec2_from(pond.get("center"), Vector2.ZERO))
			definition.extra_water_radii.append(float(pond.get("radius", 0.0)))
	var islands: Variant = water.get("islands", [])
	if islands is Array:
		for raw_island: Variant in islands as Array:
			if not (raw_island is Dictionary):
				continue
			var island: Dictionary = raw_island as Dictionary
			definition.land_centers.append(_vec2_from(island.get("center"), Vector2.ZERO))
			definition.land_radii.append(float(island.get("radius", 0.0)))
		definition.land_elevation = float(water.get("island_elevation", 0.35))


static func _apply_layout_forests(definition: MapDefinition, forests: Dictionary) -> void:
	if not forests.get("enabled", true):
		return
	var zones: Variant = forests.get("zones", [])
	if not (zones is Array):
		return
	var has_types: bool = false
	var has_densities: bool = false
	for raw_zone: Variant in zones as Array:
		if raw_zone is Dictionary:
			has_types = has_types or (raw_zone as Dictionary).has("type")
			has_densities = has_densities or (raw_zone as Dictionary).has("density")
	for raw_zone: Variant in zones as Array:
		if not (raw_zone is Dictionary):
			continue
		var zone: Dictionary = raw_zone as Dictionary
		definition.forest_centers.append(_vec2_from(zone.get("center"), Vector2.ZERO))
		definition.forest_radii.append(float(zone.get("radius", 0.0)))
		definition.forest_themes.append(String(zone.get("theme", "temperate")))
		if has_types:
			definition.forest_types.append(String(zone.get("type", "loose")))
		if has_densities:
			definition.forest_densities.append(float(zone.get("density", 0.5)))


static func _apply_layout_terrain(definition: MapDefinition, terrain: Dictionary) -> void:
	var mountains: Variant = terrain.get("mountains", [])
	if mountains is Array:
		for raw_mountain: Variant in mountains as Array:
			if not (raw_mountain is Dictionary):
				continue
			var mountain: Dictionary = raw_mountain as Dictionary
			definition.mountain_centers.append(_vec2_from(mountain.get("center"), Vector2.ZERO))
			definition.mountain_radii.append(float(mountain.get("radius", 0.0)))
			definition.mountain_heights.append(float(mountain.get("height", 0.0)))
	var hills: Variant = terrain.get("hills", [])
	if hills is Array:
		for raw_hill: Variant in hills as Array:
			if not (raw_hill is Dictionary):
				continue
			var hill: Dictionary = raw_hill as Dictionary
			definition.hill_centers.append(_vec2_from(hill.get("center"), Vector2.ZERO))
			definition.hill_radii.append(float(hill.get("radius", 0.0)))
			definition.hill_heights.append(float(hill.get("height", 0.0)))
	definition.ridge_radius = float(terrain.get("ridge_radius", definition.ridge_radius))
	definition.ridge_height = float(terrain.get("ridge_height", definition.ridge_height))
	var ridges: Variant = terrain.get("ridges", [])
	if ridges is Array:
		for raw_ridge: Variant in ridges as Array:
			if not (raw_ridge is Dictionary):
				continue
			var ridge: Dictionary = raw_ridge as Dictionary
			definition.ridge_centers.append(_vec2_from(ridge.get("center"), Vector2.ZERO))
			definition.ridge_radius = float(ridge.get("radius", definition.ridge_radius))
			definition.ridge_height = float(ridge.get("height", definition.ridge_height))
	definition.pass_points = _vec2_points_from(terrain.get("pass_points"))


static func _vec2_from(raw: Variant, fallback: Vector2) -> Vector2:
	if raw is Vector2:
		return raw as Vector2
	if raw is Array and (raw as Array).size() >= 2:
		var values: Array = raw as Array
		if (values[0] is int or values[0] is float) and (values[1] is int or values[1] is float):
			return Vector2(float(values[0]), float(values[1]))
	return fallback


static func _vec3_from(raw: Variant, fallback: Vector3) -> Vector3:
	if raw is Vector3:
		return raw as Vector3
	if raw is Array and (raw as Array).size() >= 3:
		var values: Array = raw as Array
		if (values[0] is int or values[0] is float) and (values[1] is int or values[1] is float) and (values[2] is int or values[2] is float):
			return Vector3(float(values[0]), float(values[1]), float(values[2]))
	return fallback


static func _rect_from(raw: Variant, fallback: Rect2) -> Rect2:
	if raw is Rect2:
		return raw as Rect2
	if raw is Array and (raw as Array).size() >= 4:
		var values: Array = raw as Array
		if (values[0] is int or values[0] is float) and (values[1] is int or values[1] is float) and (values[2] is int or values[2] is float) and (values[3] is int or values[3] is float):
			return Rect2(float(values[0]), float(values[1]), float(values[2]), float(values[3]))
	return fallback


static func _vec2_points_from(raw: Variant) -> PackedVector2Array:
	var points := PackedVector2Array()
	if raw is PackedVector2Array:
		return raw as PackedVector2Array
	if raw is Array:
		for entry: Variant in raw as Array:
			if entry is Array and (entry as Array).size() >= 2:
				var pair: Array = entry as Array
				if (pair[0] is int or pair[0] is float) and (pair[1] is int or pair[1] is float):
					points.append(Vector2(float(pair[0]), float(pair[1])))
	return points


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
			if not _mountain_spot_ok(definition, center, radius):
				continue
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


## Mirrors MapDefinition mountain clearance: keep JSON-generated mountain
## cores clear of water bodies and spawn flat clearings.
static func _mountain_spot_ok(definition: MapDefinition, center: Vector2, radius: float) -> bool:
	var core_radius: float = radius * MapDefinition.MOUNTAIN_CORE_FRACTION
	for slot: int in range(definition.get_spawn_count()):
		if center.distance_to(definition.get_spawn_xz(slot)) < core_radius + MapDefinition.SPAWN_CLEARING_PAD:
			return false
	if TerrainShape.is_water(definition, center.x, center.y, core_radius):
		return false
	if definition.water_radius > 0.0:
		var lake_gap: float = definition.water_radius * 1.12 + core_radius + 0.5
		if center.distance_to(definition.water_center) < lake_gap:
			return false
	for index: int in range(mini(definition.extra_water_centers.size(), definition.extra_water_radii.size())):
		var pond_gap: float = definition.extra_water_radii[index] * 1.12 + core_radius + 0.5
		if center.distance_to(definition.extra_water_centers[index]) < pond_gap:
			return false
	for ford: Vector2 in definition.ford_points:
		if center.distance_to(ford) < definition.ford_radius + core_radius + 0.5:
			return false
	if definition.river_points.size() >= 2:
		for index: int in range(definition.river_points.size() - 1):
			var a: Vector2 = definition.river_points[index]
			var b: Vector2 = definition.river_points[index + 1]
			var ab: Vector2 = b - a
			var length_sq: float = ab.length_squared()
			var t: float = 0.0 if length_sq <= 0.000001 else clampf((center - a).dot(ab) / length_sq, 0.0, 1.0)
			if center.distance_to(a + ab * t) < definition.river_width * 0.5 + core_radius + 0.5:
				return false
	return true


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
