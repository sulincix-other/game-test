extends "res://tests/framework/test_case.gd"
## Tests for command buffering and hierarchical pathfinding.

var command_buffer: CommandBuffer
var hierarchical_path: HierarchicalPathfinding

func before_each() -> void:
	command_buffer = CommandBuffer.new()
	hierarchical_path = HierarchicalPathfinding.new(500.0, 500.0, 50.0)

func test_command_buffer_basic() -> void:
	var seq1 = command_buffer.buffer_command(1, &"move", 100, Vector3(10.0, 0.0, 10.0))
	var seq2 = command_buffer.buffer_command(1, &"attack", 200, Vector3(20.0, 0.0, 20.0))
	
	assert_eq(seq1, 0)
	assert_eq(seq2, 1)
	assert_eq(command_buffer.command_queue.size(), 2)

func test_command_buffer_flush() -> void:
	command_buffer.buffer_command(1, &"move", 100, Vector3(10.0, 0.0, 10.0))
	command_buffer.buffer_command(1, &"move", 101, Vector3(20.0, 0.0, 20.0))
	
	var flushed = command_buffer.flush_commands()
	
	assert_eq(flushed.size(), 2)
	assert_eq(command_buffer.command_queue.size(), 0)

func test_command_buffer_should_flush_timing() -> void:
	var should_flush_1 = command_buffer.should_flush(0.016)  # 16ms
	assert_false(should_flush_1)
	
	var should_flush_2 = command_buffer.should_flush(0.016)  # 32ms total
	assert_false(should_flush_2)
	
	# After ~33ms, should flush
	command_buffer.time_accumulated = 0.033
	var should_flush_3 = command_buffer.should_flush(0.0)
	assert_true(should_flush_3)

func test_command_buffer_by_peer() -> void:
	command_buffer.buffer_command(1, &"move", 100, Vector3(10.0, 0.0, 10.0))
	command_buffer.buffer_command(2, &"move", 200, Vector3(20.0, 0.0, 20.0))
	command_buffer.buffer_command(1, &"attack", 101, Vector3(15.0, 0.0, 15.0))
	
	var peer1_cmds = command_buffer.get_commands_by_peer(1)
	var peer2_cmds = command_buffer.get_commands_by_peer(2)
	
	assert_eq(peer1_cmds.size(), 2)
	assert_eq(peer2_cmds.size(), 1)

func test_command_buffer_stats() -> void:
	command_buffer.buffer_command(1, &"move", 100, Vector3(10.0, 0.0, 10.0))
	command_buffer.buffer_command(1, &"move", 101, Vector3(20.0, 0.0, 20.0))
	command_buffer.buffer_command(1, &"attack", 200, Vector3(30.0, 0.0, 30.0))
	
	var stats = command_buffer.get_buffer_stats()
	
	assert_eq(stats["total_buffered"], 3)
	assert_true(stats["command_types"].has(&"move"))
	assert_true(stats["command_types"].has(&"attack"))

func test_hierarchical_pathfinding_sector_lookup() -> void:
	# Position in sector (0, 0) - center
	var sector1 = hierarchical_path.get_sector_for_position(Vector3(25.0, 0.0, 25.0))
	assert_eq(sector1, 0)
	
	# Position in sector (1, 0)
	var sector2 = hierarchical_path.get_sector_for_position(Vector3(75.0, 0.0, 25.0))
	assert_eq(sector2, 1)
	
	# Position in sector (0, 1)
	var sector3 = hierarchical_path.get_sector_for_position(Vector3(25.0, 0.0, 75.0))
	assert_eq(sector3, 10)  # 1 * 10 + 0 (assuming 10x10 grid)

func test_hierarchical_pathfinding_adjacency() -> void:
	var sector_0 = hierarchical_path.sectors[0]
	
	# Should have neighbors
	assert_greater(sector_0.adjacent_sectors.size(), 0)

func test_hierarchical_pathfinding_path_between_sectors() -> void:
	var start_sector = 0
	var end_sector = 11  # Nearby sector
	
	var path = hierarchical_path.find_path_between_sectors(start_sector, end_sector)
	
	# Should find a path (at least start and end)
	assert_greater(path.size(), 0)
	assert_eq(path[0], start_sector)
	assert_eq(path[-1], end_sector)

func test_hierarchical_pathfinding_full_path() -> void:
	var start = Vector3(10.0, 0.0, 10.0)
	var end = Vector3(200.0, 0.0, 200.0)
	
	var waypoints = hierarchical_path.find_full_path(start, end)
	
	# Should have at least start and end
	assert_greater(waypoints.size(), 1)
	assert_eq(waypoints[0], start)
	assert_eq(waypoints[-1], end)

func test_hierarchical_pathfinding_blocked_sector() -> void:
	hierarchical_path.mark_sector_blocked(0)
	
	assert_false(hierarchical_path.sectors[0].is_walkable)

func test_hierarchical_pathfinding_unblock_sector() -> void:
	hierarchical_path.mark_sector_blocked(0)
	hierarchical_path.mark_sector_walkable(0)
	
	assert_true(hierarchical_path.sectors[0].is_walkable)

func test_hierarchical_pathfinding_stats() -> void:
	hierarchical_path.mark_sector_blocked(0)
	hierarchical_path.mark_sector_blocked(1)
	
	var stats = hierarchical_path.get_sector_stats()
	
	assert_eq(stats["total_sectors"], 100)  # 10x10 grid
	assert_eq(stats["blocked_sectors"], 2)

func test_command_buffer_target_commands() -> void:
	command_buffer.buffer_command(1, &"move", 100, Vector3(10.0, 0.0, 10.0))
	command_buffer.buffer_command(1, &"attack", 100, Vector3(10.0, 0.0, 10.0))
	command_buffer.buffer_command(1, &"move", 200, Vector3(20.0, 0.0, 20.0))
	
	var target_100_cmds = command_buffer.get_pending_commands_for_target(100)
	var target_200_cmds = command_buffer.get_pending_commands_for_target(200)
	
	assert_eq(target_100_cmds.size(), 2)
	assert_eq(target_200_cmds.size(), 1)

func test_command_buffer_overflow_protection() -> void:
	# Buffer 1500 commands (over 1000 max)
	for i in range(1500):
		command_buffer.buffer_command(1, &"move", i, Vector3(0.0, 0.0, 0.0))
	
	# Should keep only last 1000
	assert_eq(command_buffer.command_queue.size(), 1000)

func test_hierarchical_pathfinding_same_sector() -> void:
	var start = Vector3(10.0, 0.0, 10.0)
	var end = Vector3(20.0, 0.0, 20.0)  # Same sector
	
	var waypoints = hierarchical_path.find_full_path(start, end)
	
	# Should still return start and end
	assert_eq(waypoints[0], start)
	assert_eq(waypoints[-1], end)
