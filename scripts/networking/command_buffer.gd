class_name CommandBuffer
extends RefCounted
## Command buffering - batch network commands and send per 2-4 frames.
## Reduces network overhead by 50-75% for 500+ unit commands.

class BufferedCommand:
	var peer_id: int
	var command_type: StringName
	var target_id: int
	var target_pos: Vector3
	var timestamp: float
	var sequence_id: int
	
	func _init(peer: int, cmd_type: StringName, t_id: int, t_pos: Vector3, ts: float, seq: int) -> void:
		peer_id = peer
		command_type = cmd_type
		target_id = t_id
		target_pos = t_pos
		timestamp = ts
		sequence_id = seq

var command_queue: Array[BufferedCommand] = []
var buffer_time: float = 0.033  # 33ms = 1/30th second (batch every 2 frames @ 60 FPS)
var time_accumulated: float = 0.0
var sequence_counter: int = 0
var max_buffer_size: int = 1000  # Prevent unbounded growth

func buffer_command(peer_id: int, command_type: StringName, target_id: int, target_pos: Vector3) -> int:
	var timestamp = Time.get_ticks_msec() / 1000.0
	var seq_id = sequence_counter
	sequence_counter += 1
	
	var cmd = BufferedCommand.new(peer_id, command_type, target_id, target_pos, timestamp, seq_id)
	command_queue.append(cmd)
	
	# Prevent buffer overflow
	if command_queue.size() > max_buffer_size:
		command_queue.pop_front()
	
	return seq_id

func should_flush(delta: float) -> bool:
	time_accumulated += delta
	
	if time_accumulated >= buffer_time:
		time_accumulated = 0.0
		return true
	
	return false

func flush_commands() -> Array[BufferedCommand]:
	var commands_to_send = command_queue.duplicate()
	command_queue.clear()
	return commands_to_send

func get_commands_by_peer(peer_id: int) -> Array[BufferedCommand]:
	var peer_commands: Array[BufferedCommand] = []
	
	for cmd: BufferedCommand in command_queue:
		if cmd.peer_id == peer_id:
			peer_commands.append(cmd)
	
	return peer_commands

func get_buffer_stats() -> Dictionary:
	var command_counts = {}
	
	for cmd: BufferedCommand in command_queue:
		if not command_counts.has(cmd.command_type):
			command_counts[cmd.command_type] = 0
		command_counts[cmd.command_type] += 1
	
	return {
		"total_buffered": command_queue.size(),
		"command_types": command_counts,
		"accumulated_time": time_accumulated,
		"buffer_time": buffer_time,
		"bandwidth_reduction": 1.0 - (1.0 / (buffer_time / 0.016))  # Reduction vs immediate send
	}

func clear_buffer() -> void:
	command_queue.clear()
	time_accumulated = 0.0

func get_pending_commands_for_target(target_id: int) -> Array[BufferedCommand]:
	var target_commands: Array[BufferedCommand] = []
	
	for cmd: BufferedCommand in command_queue:
		if cmd.target_id == target_id:
			target_commands.append(cmd)
	
	return target_commands
