class_name MapDefinitionToJson
extends RefCounted

static func definition_to_dict(definition: MapDefinition, description: String = "") -> Dictionary:
	if definition == null:
		return {}
	
	var map_dict: Dictionary = {}
	var resolved_description: String = description
	if resolved_description.is_empty():
		resolved_description = MapArchetypeRegistry.get_description(definition.map_type_id)
	
	map_dict["map_id"] = str(definition.map_id)
	map_dict["display_name"] = definition.display_name
	map_dict["description"] = resolved_description
	map_dict["biome"] = str(definition.biome)
	map_dict["player_capacity"] = definition.player_capacity
	map_dict["archetype_id"] = str(definition.map_type_id)
	map_dict["map_size_id"] = str(definition.map_size_id)
	map_dict["seed"] = definition.terrain_seed
	map_dict["terrain_seed"] = definition.terrain_seed
	map_dict["terrain_subdivisions"] = definition.terrain_subdivisions
	map_dict["terrain_hill_height"] = definition.terrain_hill_height
	map_dict["spawn_position"] = [definition.spawn_position.x, definition.spawn_position.y, definition.spawn_position.z]
	map_dict["opposing_spawn"] = [definition.opposing_spawn.x, definition.opposing_spawn.y, definition.opposing_spawn.z]
	
	map_dict["ground_size"] = [definition.ground_size.x, definition.ground_size.y]
	map_dict["playable_bounds"] = [
		definition.playable_bounds.position.x,
		definition.playable_bounds.position.y,
		definition.playable_bounds.size.x,
		definition.playable_bounds.size.y
	]
	
	var spawn_points_array: Array = []
	for spawn: Vector2 in definition.spawn_points:
		spawn_points_array.append([spawn.x, spawn.y])
	map_dict["spawn_points"] = spawn_points_array
	
	map_dict["water"] = _water_to_dict(definition)
	map_dict["forests"] = _forests_to_dict(definition)
	map_dict["strategic_resources"] = _resources_to_dict(definition)
	
	var terrain = _terrain_to_dict(definition)
	if not terrain.is_empty():
		map_dict["terrain_features"] = terrain
	
	return map_dict


static func _resources_to_dict(definition: MapDefinition) -> Dictionary:
	var gold_array: Array = []
	for index: int in range(mini(definition.gold_cluster_centers.size(), definition.gold_cluster_counts.size())):
		var center: Vector2 = definition.gold_cluster_centers[index]
		gold_array.append({
			"center": [center.x, center.y],
			"count": definition.gold_cluster_counts[index],
		})
	var stone_array: Array = []
	for index: int in range(mini(definition.stone_cluster_centers.size(), definition.stone_cluster_counts.size())):
		var center: Vector2 = definition.stone_cluster_centers[index]
		stone_array.append({
			"center": [center.x, center.y],
			"count": definition.stone_cluster_counts[index],
		})
	return {"gold_clusters": gold_array, "stone_clusters": stone_array}


static func _water_to_dict(definition: MapDefinition) -> Dictionary:
	var water: Dictionary = {}
	
	water["water_level"] = definition.water_level
	water["water_depth"] = definition.water_depth
	water["ford_radius"] = definition.ford_radius
	if definition.water_radius > 0.0:
		water["primary_lake"] = true
		water["lake_center"] = [definition.water_center.x, definition.water_center.y]
		water["lake_radius"] = definition.water_radius
	else:
		water["primary_lake"] = false
	
	if definition.has_river():
		water["river_enabled"] = true
		var river_points_array: Array = []
		for point: Vector2 in definition.river_points:
			river_points_array.append([point.x, point.y])
		water["river_points"] = river_points_array
		water["river_width"] = definition.river_width
		water["river_depth"] = definition.river_depth
	else:
		water["river_enabled"] = false
	
	var ford_points_array: Array = []
	for ford: Vector2 in definition.ford_points:
		ford_points_array.append([ford.x, ford.y])
	if not ford_points_array.is_empty():
		water["ford_points"] = ford_points_array
		water["ford_radius"] = definition.ford_radius
	
	if definition.has_ponds():
		var ponds_array: Array = []
		for idx: int in range(definition.extra_water_centers.size()):
			var pond: Dictionary = {}
			var center = definition.extra_water_centers[idx]
			pond["center"] = [center.x, center.y]
			pond["radius"] = definition.extra_water_radii[idx]
			ponds_array.append(pond)
		water["ponds"] = ponds_array
	
	if definition.has_ocean():
		var islands_array: Array = []
		for idx: int in range(definition.land_centers.size()):
			var island: Dictionary = {}
			var center = definition.land_centers[idx]
			island["center"] = [center.x, center.y]
			island["radius"] = definition.land_radii[idx]
			islands_array.append(island)
		water["islands"] = islands_array
		water["island_elevation"] = definition.land_elevation
	
	return water


static func _forests_to_dict(definition: MapDefinition) -> Dictionary:
	var forests: Dictionary = {}
	forests["enabled"] = definition.forest_centers.size() > 0
	
	if forests["enabled"]:
		var zones_array: Array = []
		for idx: int in range(definition.forest_centers.size()):
			var zone: Dictionary = {}
			var center = definition.forest_centers[idx]
			zone["center"] = [center.x, center.y]
			zone["radius"] = definition.forest_radii[idx]
			if idx < definition.forest_themes.size():
				zone["theme"] = definition.forest_themes[idx]
			else:
				zone["theme"] = "temperate"
			if idx < definition.forest_types.size():
				zone["type"] = definition.forest_types[idx]
			if idx < definition.forest_densities.size():
				zone["density"] = definition.forest_densities[idx]
			zones_array.append(zone)
		forests["zones"] = zones_array
	
	return forests


static func _terrain_to_dict(definition: MapDefinition) -> Dictionary:
	var terrain: Dictionary = {}
	terrain["ridge_radius"] = definition.ridge_radius
	terrain["ridge_height"] = definition.ridge_height
	if definition.pass_points.size() > 0:
		var passes_array: Array = []
		for point: Vector2 in definition.pass_points:
			passes_array.append([point.x, point.y])
		terrain["pass_points"] = passes_array
	
	if definition.has_mountains():
		var mountains_array: Array = []
		for idx: int in range(definition.mountain_centers.size()):
			var mountain: Dictionary = {}
			var center = definition.mountain_centers[idx]
			mountain["center"] = [center.x, center.y]
			mountain["radius"] = definition.mountain_radii[idx]
			mountain["height"] = definition.mountain_heights[idx]
			mountains_array.append(mountain)
		terrain["mountains"] = mountains_array
	
	if definition.ridge_centers.size() > 0:
		var ridges_array: Array = []
		for center: Vector2 in definition.ridge_centers:
			var ridge: Dictionary = {}
			ridge["center"] = [center.x, center.y]
			ridge["radius"] = definition.ridge_radius
			ridge["height"] = definition.ridge_height
			ridges_array.append(ridge)
		terrain["ridges"] = ridges_array
	
	if definition.has_hills():
		var hills_array: Array = []
		for idx: int in range(definition.hill_centers.size()):
			var hill: Dictionary = {}
			var center = definition.hill_centers[idx]
			hill["center"] = [center.x, center.y]
			hill["radius"] = definition.hill_radii[idx]
			hill["height"] = definition.hill_heights[idx]
			hills_array.append(hill)
		terrain["hills"] = hills_array
	
	return terrain


static func save_to_json_file(definition: MapDefinition, file_path: String = "") -> bool:
	var map_dict = definition_to_dict(definition)
	
	var output_path = file_path
	if output_path.is_empty():
		var map_id_safe = str(definition.map_id).to_lower().replace(".", "_")
		output_path = "res://assets/maps/%s.json" % map_id_safe
	
	var json_string = JSON.stringify(map_dict, "\t")
	var file = FileAccess.open(output_path, FileAccess.WRITE)
	if file == null:
		push_error("Failed to open file for writing: %s" % output_path)
		return false
	
	file.store_string(json_string)
	return true


static func append_to_library(definition: MapDefinition, library_path: String = "res://assets/maps/maps_library.json") -> bool:
	var file = FileAccess.open(library_path, FileAccess.READ)
	if file == null:
		push_error("Failed to open library: %s" % library_path)
		return false
	
	var json = JSON.new()
	var error = json.parse(file.get_as_text())
	if error != OK:
		push_error("Failed to parse library JSON: %s" % json.get_error_message())
		return false
	
	var library = json.data as Dictionary
	var maps = library.get("maps", []) as Array
	
	var new_map = definition_to_dict(definition)
	maps.append(new_map)
	
	library["maps"] = maps
	var json_string = JSON.stringify(library, "\t")
	
	var write_file = FileAccess.open(library_path, FileAccess.WRITE)
	if write_file == null:
		push_error("Failed to open library for writing: %s" % library_path)
		return false
	
	write_file.store_string(json_string)
	return true
