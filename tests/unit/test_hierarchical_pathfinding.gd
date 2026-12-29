extends "res://tests/framework/test_case.gd"
## Tests for hierarchical sector pathfinding.

var hierarchical_path: HierarchicalPathfinding


func before_each() -> void:
	hierarchical_path = HierarchicalPathfinding.new(500.0, 500.0, 50.0)


func test_sector_lookup_and_negative_out_of_bounds() -> void:
	assert_eq(hierarchical_path.get_sector_for_position(Vector3(25, 0, 25)), 0, "sector 0")
	assert_eq(hierarchical_path.get_sector_for_position(Vector3(75, 0, 25)), 1, "sector x=1")
	assert_eq(hierarchical_path.get_sector_for_position(Vector3(25, 0, 75)), 10, "sector z=1")
	assert_eq(hierarchical_path.get_sector_for_position(Vector3(-1, 0, 25)), -1, "negative out of bounds")
	assert_eq(hierarchical_path.get_sector_for_position(Vector3(600, 0, 25)), -1, "right out of bounds")


func test_adjacency_and_stats() -> void:
	assert_eq(hierarchical_path.sectors.size(), 100, "10x10 sectors")
	assert_true(hierarchical_path.sectors[0].adjacent_sectors.has(1), "east neighbor")
	assert_true(hierarchical_path.sectors[0].adjacent_sectors.has(10), "south neighbor")
	hierarchical_path.mark_sector_blocked(0)
	hierarchical_path.mark_sector_blocked(1)
	var stats: Dictionary = hierarchical_path.get_sector_stats()
	assert_eq(int(stats["total_sectors"]), 100, "total sectors")
	assert_eq(int(stats["blocked_sectors"]), 2, "blocked count")
	hierarchical_path.mark_sector_walkable(0)
	assert_true(hierarchical_path.sectors[0].is_walkable, "unblock works")


func test_path_between_sectors_and_cost() -> void:
	var path: Array[int] = hierarchical_path.find_path_between_sectors(0, 11)
	assert_greater(path.size(), 0, "path found")
	assert_eq(path[0], 0, "starts at start sector")
	assert_eq(path[-1], 11, "ends at end sector")
	assert_eq(path.size(), 3, "two-step orthogonal path")


func test_blocked_sector_is_avoided_by_path() -> void:
	hierarchical_path.mark_sector_blocked(1)
	var path: Array[int] = hierarchical_path.find_path_between_sectors(0, 2)
	assert_greater(path.size(), 0, "detour exists")
	assert_false(1 in path, "blocked sector not traversed")
	assert_eq(path[0], 0, "starts correct")
	assert_eq(path[-1], 2, "ends correct")


func test_blocked_start_or_end_has_no_path() -> void:
	hierarchical_path.mark_sector_blocked(0)
	assert_true(hierarchical_path.find_path_between_sectors(0, 5).is_empty(), "blocked start")
	hierarchical_path.mark_sector_walkable(0)
	hierarchical_path.mark_sector_blocked(5)
	assert_true(hierarchical_path.find_path_between_sectors(0, 5).is_empty(), "blocked end")


func test_full_path_waypoints() -> void:
	var start := Vector3(10.0, 0.0, 10.0)
	var end := Vector3(200.0, 0.0, 200.0)
	var waypoints: Array[Vector3] = hierarchical_path.find_full_path(start, end)
	assert_greater(waypoints.size(), 2, "includes sector waypoints")
	assert_eq(waypoints[0], start, "starts at start")
	assert_eq(waypoints[-1], end, "ends at end")


func test_same_sector_path_and_out_of_bounds_fallback() -> void:
	var start := Vector3(10.0, 0.0, 10.0)
	var end := Vector3(20.0, 0.0, 20.0)
	var waypoints: Array[Vector3] = hierarchical_path.find_full_path(start, end)
	assert_eq(waypoints[0], start, "same sector start")
	assert_eq(waypoints[-1], end, "same sector end")
	var outside: Array[Vector3] = hierarchical_path.find_full_path(
		Vector3(-10.0, 0.0, 0.0), Vector3(20.0, 0.0, 20.0)
	)
	assert_eq(outside.size(), 2, "out-of-bounds fallback returns endpoints")
