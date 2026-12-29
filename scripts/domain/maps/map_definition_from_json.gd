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
	
	var definition = MapDefinition.new()
	
	definition.map_id = StringName(map_data.get("map_id", ""))
	definition.display_name = map_data.get("display_name", "")
	definition.biome = StringName(map_data.get("biome", "meadow"))
	definition.player_capacity = map_data.get("player_capacity", 2)
	definition.map_type_id = StringName(map_data.get("archetype_id", "mainland_valley"))
	
	var ground_size = map_data.get("ground_size", [80, 72])
	definition.ground_size = Vector2(ground_size[0], ground_size[1])
	
	var bounds = map_data.get("playable_bounds", [-40, -36, 80, 72])
	definition.playable_bounds = Rect2(bounds[0], bounds[1], bounds[2], bounds[3])
	
	var spawn_points_array = map_data.get("spawn_points", [])
	var spawn_points: PackedVector2Array = []
	for spawn_arr: Array in spawn_points_array:
		spawn_points.append(Vector2(spawn_arr[0], spawn_arr[1]))
	
	if spawn_points.size() > 0:
		definition.spawn_position = Vector3(spawn_points[0].x, 0, spawn_points[0].y)
		definition.spawn_points = spawn_points
	
	_load_water(definition, map_data)
	_load_forests(definition, map_data)
	_load_terrain_features(definition, map_data)
	_load_strategic_resources(definition, map_data)
	
	return definition


static func _load_water(definition: MapDefinition, map_data: Dictionary) -> void:
	var water = map_data.get("water", {})
	if water.is_empty():
		return
	
	if water.get("primary_lake", false):
		var lake_center = water.get("lake_center", [0, 0])
		definition.water_center = Vector2(lake_center[0], lake_center[1])
		definition.water_radius = water.get("lake_radius", 5.0)
		definition.water_level = water.get("water_level", -0.35)
		definition.water_depth = water.get("water_depth", 0.65)
	
	if water.get("river_enabled", false):
		var river_points_array = water.get("river_points", [])
		var river_points: PackedVector2Array = []
		for point_arr: Array in river_points_array:
			river_points.append(Vector2(point_arr[0], point_arr[1]))
		definition.river_points = river_points
		definition.river_width = water.get("river_width", 3.0)
		definition.river_depth = water.get("river_depth", 0.5)
	
	var ford_points_array = water.get("ford_points", [])
	var ford_points: PackedVector2Array = []
	for point_arr: Array in ford_points_array:
		ford_points.append(Vector2(point_arr[0], point_arr[1]))
	definition.ford_points = ford_points
	definition.ford_radius = water.get("ford_radius", 1.8)
	
	var ponds = water.get("ponds", [])
	var pond_centers: PackedVector2Array = []
	var pond_radii: PackedFloat32Array = []
	for pond: Dictionary in ponds:
		var center = pond.get("center", [0, 0])
		pond_centers.append(Vector2(center[0], center[1]))
		pond_radii.append(pond.get("radius", 2.0))
	definition.extra_water_centers = pond_centers
	definition.extra_water_radii = pond_radii
	
	var islands = water.get("islands", [])
	var island_centers: PackedVector2Array = []
	var island_radii: PackedFloat32Array = []
	for island: Dictionary in islands:
		var center = island.get("center", [0, 0])
		island_centers.append(Vector2(center[0], center[1]))
		island_radii.append(island.get("radius", 10.0))
	definition.land_centers = island_centers
	definition.land_radii = island_radii
	definition.land_elevation = water.get("island_elevation", 0.35)


static func _load_forests(definition: MapDefinition, map_data: Dictionary) -> void:
	var forests = map_data.get("forests", {})
	if forests.is_empty() or not forests.get("enabled", true):
		return
	
	var zones = forests.get("zones", [])
	var centers: PackedVector2Array = []
	var radii: PackedFloat32Array = []
	var themes: PackedStringArray = []
	
	for zone: Dictionary in zones:
		var center = zone.get("center", [0, 0])
		centers.append(Vector2(center[0], center[1]))
		radii.append(zone.get("radius", 4.0))
		themes.append(zone.get("theme", "temperate"))
	
	definition.forest_centers = centers
	definition.forest_radii = radii
	definition.forest_themes = themes


static func _load_terrain_features(definition: MapDefinition, map_data: Dictionary) -> void:
	var terrain = map_data.get("terrain_features", {})
	if terrain.is_empty():
		return
	
	var mountains = terrain.get("mountains", [])
	var mountain_centers: PackedVector2Array = []
	var mountain_radii: PackedFloat32Array = []
	var mountain_heights: PackedFloat32Array = []
	
	for mountain: Dictionary in mountains:
		var center = mountain.get("center", [0, 0])
		mountain_centers.append(Vector2(center[0], center[1]))
		mountain_radii.append(mountain.get("radius", 8.0))
		mountain_heights.append(mountain.get("height", 5.0))
	
	definition.mountain_centers = mountain_centers
	definition.mountain_radii = mountain_radii
	definition.mountain_heights = mountain_heights
	
	var ridges_array = terrain.get("ridges", [])
	var ridge_centers: PackedVector2Array = []
	
	for ridge: Dictionary in ridges_array:
		var center = ridge.get("center", [0, 0])
		ridge_centers.append(Vector2(center[0], center[1]))
	
	definition.ridge_centers = ridge_centers
	
	var hills = terrain.get("hills", [])
	var hill_centers: PackedVector2Array = []
	var hill_radii: PackedFloat32Array = []
	var hill_heights: PackedFloat32Array = []
	
	for hill: Dictionary in hills:
		var center = hill.get("center", [0, 0])
		hill_centers.append(Vector2(center[0], center[1]))
		hill_radii.append(hill.get("radius", 5.0))
		hill_heights.append(hill.get("height", 2.0))
	
	definition.hill_centers = hill_centers
	definition.hill_radii = hill_radii
	definition.hill_heights = hill_heights


static func _load_strategic_resources(definition: MapDefinition, map_data: Dictionary) -> void:
	pass
