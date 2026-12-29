class_name HierarchicalPathfinding
extends RefCounted
## Hierarchical pathfinding for 1000+ units.
## Divides map into sectors, paths between sectors then local within sector.
## Pure standalone helper; live world routing uses RoutePlanner/RouteBlockMask.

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
		adjacent_sectors = [] as Array[int]


var sectors: Array[Sector] = []
var sector_graph: Dictionary = {}  # sector_id -> Array[neighbors]
var sector_size: float = 50.0
var map_width: float = 500.0
var map_height: float = 500.0
var _sectors_x: int = 0
var _sectors_z: int = 0


func _init(width: float = 500.0, height: float = 500.0, sec_size: float = 50.0) -> void:
	map_width = maxf(width, 0.0)
	map_height = maxf(height, 0.0)
	sector_size = maxf(sec_size, 0.001)
	_initialize_sectors()


func _initialize_sectors() -> void:
	_sectors_x = int(map_width / sector_size)
	_sectors_z = int(map_height / sector_size)
	for z: int in range(_sectors_z):
		for x: int in range(_sectors_x):
			var sector_id: int = z * _sectors_x + x
			var aabb := AABB(
				Vector3(x * sector_size, 0.0, z * sector_size),
				Vector3(sector_size, 100.0, sector_size)
			)
			sectors.append(Sector.new(sector_id, aabb))
			sector_graph[sector_id] = [] as Array[int]
	for sector: Sector in sectors:
		var x: int = sector.id % _sectors_x
		var z: int = int(sector.id / _sectors_x)
		if z > 0:
			sector.adjacent_sectors.append((z - 1) * _sectors_x + x)
		if z + 1 < _sectors_z:
			sector.adjacent_sectors.append((z + 1) * _sectors_x + x)
		if x > 0:
			sector.adjacent_sectors.append(z * _sectors_x + (x - 1))
		if x + 1 < _sectors_x:
			sector.adjacent_sectors.append(z * _sectors_x + (x + 1))


func get_sector_for_position(position: Vector3) -> int:
	if _sectors_x <= 0 or _sectors_z <= 0:
		return -1
	var x: int = floori(position.x / sector_size)
	var z: int = floori(position.z / sector_size)
	if x < 0 or z < 0 or x >= _sectors_x or z >= _sectors_z:
		return -1
	return z * _sectors_x + x


func find_path_between_sectors(start_sector: int, end_sector: int) -> Array[int]:
	if not _is_valid_sector(start_sector) or not _is_valid_sector(end_sector):
		return [] as Array[int]
	if not sectors[start_sector].is_walkable or not sectors[end_sector].is_walkable:
		return [] as Array[int]
	if start_sector == end_sector:
		return [start_sector] as Array[int]
	return _search_sector_path(start_sector, end_sector)


func find_local_path(start: Vector3, end: Vector3) -> Array[Vector3]:
	return [start, end] as Array[Vector3]


func find_full_path(start: Vector3, end: Vector3) -> Array[Vector3]:
	var start_sector: int = get_sector_for_position(start)
	var end_sector: int = get_sector_for_position(end)
	if start_sector == -1 or end_sector == -1:
		return [start, end] as Array[Vector3]
	var sector_path: Array[int] = find_path_between_sectors(start_sector, end_sector)
	if sector_path.is_empty():
		return [] as Array[Vector3]
	var waypoints: Array[Vector3] = [start]
	for sector_id: int in sector_path:
		var center: Vector3 = sectors[sector_id].center
		if waypoints[-1].is_equal_approx(center):
			continue
		waypoints.append(center)
	if not waypoints[-1].is_equal_approx(end):
		waypoints.append(end)
	return waypoints


func _search_sector_path(start_sector: int, end_sector: int) -> Array[int]:
	var open_set: Array[int] = [start_sector]
	var closed_set: Dictionary = {}
	var came_from: Dictionary = {}
	var g_score: Dictionary = {start_sector: 0.0}
	var f_score: Dictionary = {
		start_sector: _heuristic(start_sector, end_sector)
	}
	while not open_set.is_empty():
		var current: int = open_set[0]
		var lowest_idx: int = 0
		for i: int in range(1, open_set.size()):
			var candidate: int = open_set[i]
			if float(f_score.get(candidate, INF)) < float(f_score.get(current, INF)):
				current = candidate
				lowest_idx = i
		if current == end_sector:
			return _reconstruct_path(came_from, current)
		open_set.remove_at(lowest_idx)
		if closed_set.has(current):
			continue
		closed_set[current] = true
		var neighbors: Array[int] = sectors[current].adjacent_sectors
		for neighbor: int in neighbors:
			if closed_set.has(neighbor) or not sectors[neighbor].is_walkable:
				continue
			var tentative_g: float = float(g_score.get(current, INF)) + 1.0
			if tentative_g < float(g_score.get(neighbor, INF)):
				came_from[neighbor] = current
				g_score[neighbor] = tentative_g
				f_score[neighbor] = tentative_g + _heuristic(neighbor, end_sector)
				if neighbor not in open_set:
					open_set.append(neighbor)
	return [] as Array[int]


func _heuristic(sector_a: int, sector_b: int) -> float:
	if not _is_valid_sector(sector_a) or not _is_valid_sector(sector_b):
		return 0.0
	return sectors[sector_a].center.distance_to(sectors[sector_b].center)


func _reconstruct_path(came_from: Dictionary, current: int) -> Array[int]:
	var path: Array[int] = [current]
	while came_from.has(current):
		current = int(came_from[current])
		path.insert(0, current)
	return path


func mark_sector_blocked(sector_id: int) -> void:
	if _is_valid_sector(sector_id):
		sectors[sector_id].is_walkable = false


func mark_sector_walkable(sector_id: int) -> void:
	if _is_valid_sector(sector_id):
		sectors[sector_id].is_walkable = true


func get_sector_stats() -> Dictionary:
	var blocked_sectors: int = 0
	for sector: Sector in sectors:
		if not sector.is_walkable:
			blocked_sectors += 1
	return {
		"total_sectors": sectors.size(),
		"blocked_sectors": blocked_sectors,
		"sector_size": sector_size,
		"map_dimensions": Vector2(map_width, map_height),
	}


func _is_valid_sector(sector_id: int) -> bool:
	return sector_id >= 0 and sector_id < sectors.size()
