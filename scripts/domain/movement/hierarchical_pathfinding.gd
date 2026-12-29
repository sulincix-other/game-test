class_name HierarchicalPathfinding
extends RefCounted
## Hierarchical pathfinding for 1000+ units.
## Divides map into sectors, paths between sectors then local within sector.

class PathNode:
	var sector_id: int
	var position: Vector3
	var neighbors: Array[int]  # Adjacent sector IDs
	
	func _init(sector: int, pos: Vector3) -> void:
		sector_id = sector
		position = pos
		neighbors = []

class Sector:
	var id: int
	var bounds: AABB
	var center: Vector3
	var is_walkable: bool
	var adjacent_sectors: Array[int]
	
	func _init(sector_id: int, aabb: AABB) -> void:
		id = sector_id
		bounds = aabb
		center = bounds.get_center()
		is_walkable = true
		adjacent_sectors = []

var sectors: Array[Sector] = []
var sector_graph: Dictionary = {}  # sector_id -> Array[neighbors]
var sector_size: float = 50.0  # 50m x 50m sectors
var map_width: float = 500.0
var map_height: float = 500.0

func _init(width: float = 500.0, height: float = 500.0, sec_size: float = 50.0) -> void:
	map_width = width
	map_height = height
	sector_size = sec_size
	_initialize_sectors()

func _initialize_sectors() -> void:
	var sectors_x = int(map_width / sector_size)
	var sectors_z = int(map_height / sector_size)
	
	for z in range(sectors_z):
		for x in range(sectors_x):
			var sector_id = z * sectors_x + x
			var min_pos = Vector3(x * sector_size, 0.0, z * sector_size)
			var aabb = AABB(min_pos, Vector3(sector_size, 100.0, sector_size))
			
			var sector = Sector.new(sector_id, aabb)
			sectors.append(sector)
			sector_graph[sector_id] = []
	
	# Build adjacency graph
	for sector: Sector in sectors:
		var x = sector.id % int(map_width / sector_size)
		var z = int(sector.id / int(map_width / sector_size))
		
		# Check 4 neighbors
		var neighbors = [
			(z - 1) * int(map_width / sector_size) + x,  # Up
			(z + 1) * int(map_width / sector_size) + x,  # Down
			z * int(map_width / sector_size) + (x - 1),  # Left
			z * int(map_width / sector_size) + (x + 1)   # Right
		]
		
		for neighbor_id: int in neighbors:
			if neighbor_id >= 0 and neighbor_id < sectors.size():
				sector.adjacent_sectors.append(neighbor_id)

func get_sector_for_position(position: Vector3) -> int:
	var x = int(position.x / sector_size)
	var z = int(position.z / sector_size)
	
	var sectors_x = int(map_width / sector_size)
	var sector_id = z * sectors_x + x
	
	if sector_id >= 0 and sector_id < sectors.size():
		return sector_id
	
	return -1

func find_path_between_sectors(start_sector: int, end_sector: int) -> Array[int]:
	# A* search between sectors
	if start_sector == end_sector:
		return [start_sector]
	
	var open_set: Array[int] = [start_sector]
	var came_from: Dictionary = {}
	var g_score: Dictionary = {start_sector: 0}
	var f_score: Dictionary = {start_sector: _heuristic(start_sector, end_sector)}
	
	while not open_set.is_empty():
		# Find lowest f_score
		var current = open_set[0]
		var lowest_idx = 0
		
		for i in range(1, open_set.size()):
			if f_score.get(open_set[i], 999.0) < f_score.get(current, 999.0):
				current = open_set[i]
				lowest_idx = i
		
		if current == end_sector:
			return _reconstruct_path(came_from, current)
		
		open_set.pop_at(lowest_idx)
		
		var neighbors = sectors[current].adjacent_sectors if current < sectors.size() else []
		for neighbor: int in neighbors:
			var tentative_g = g_score.get(current, 999.0) + 1.0
			
			if tentative_g < g_score.get(neighbor, 999.0):
				came_from[neighbor] = current
				g_score[neighbor] = tentative_g
				f_score[neighbor] = tentative_g + _heuristic(neighbor, end_sector)
				
				if neighbor not in open_set:
					open_set.append(neighbor)
	
	return []  # No path found

func find_local_path(start: Vector3, end: Vector3) -> Array[Vector3]:
	# Local pathfinding within a sector
	# Simplified: straight line with simple collision avoidance
	return [start, end]

func find_full_path(start: Vector3, end: Vector3) -> Array[Vector3]:
	var start_sector = get_sector_for_position(start)
	var end_sector = get_sector_for_position(end)
	
	if start_sector == -1 or end_sector == -1:
		return [start, end]  # Fallback
	
	var sector_path = find_path_between_sectors(start_sector, end_sector)
	var waypoints: Array[Vector3] = [start]
	
	# Add sector centers as waypoints
	for sector_id: int in sector_path:
		if sector_id < sectors.size():
			waypoints.append(sectors[sector_id].center)
	
	waypoints.append(end)
	
	return waypoints

func _heuristic(sector_a: int, sector_b: int) -> float:
	if sector_a >= sectors.size() or sector_b >= sectors.size():
		return 0.0
	
	var pos_a = sectors[sector_a].center
	var pos_b = sectors[sector_b].center
	
	return pos_a.distance_to(pos_b)

func _reconstruct_path(came_from: Dictionary, current: int) -> Array[int]:
	var path: Array[int] = [current]
	
	while came_from.has(current):
		current = came_from[current]
		path.insert(0, current)
	
	return path

func mark_sector_blocked(sector_id: int) -> void:
	if sector_id >= 0 and sector_id < sectors.size():
		sectors[sector_id].is_walkable = false

func mark_sector_walkable(sector_id: int) -> void:
	if sector_id >= 0 and sector_id < sectors.size():
		sectors[sector_id].is_walkable = true

func get_sector_stats() -> Dictionary:
	var total_sectors = sectors.size()
	var blocked_sectors = 0
	
	for sector: Sector in sectors:
		if not sector.is_walkable:
			blocked_sectors += 1
	
	return {
		"total_sectors": total_sectors,
		"blocked_sectors": blocked_sectors,
		"sector_size": sector_size,
		"map_dimensions": Vector2(map_width, map_height)
	}
