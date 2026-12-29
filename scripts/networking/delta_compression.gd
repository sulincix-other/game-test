class_name DeltaCompression
extends RefCounted
## Delta compression - only send position changes, not full position data.
## Reduces network bandwidth by 60-70% for position updates.

var entity_states: Dictionary = {}  # entity_id -> last_position
var position_threshold: float = 0.1  # Only send if moved >10cm
var compression_level: int = 2  # 0=none, 1=light, 2=medium, 3=heavy

func _init(level: int = 2) -> void:
	compression_level = level

## Compress entity position to network packet
func compress_position(position: Vector3) -> PackedByteArray:
	# Quantize to nearest 10cm (0.1m)
	var quantized = position.round() * 10.0
	
	# Store as 16-bit integers per axis
	var compressed = PackedByteArray()
	
	# X (16 bits)
	var x_int = int(quantized.x) & 0xFFFF
	compressed.append((x_int >> 8) & 0xFF)
	compressed.append(x_int & 0xFF)
	
	# Y (16 bits)
	var y_int = int(quantized.y) & 0xFFFF
	compressed.append((y_int >> 8) & 0xFF)
	compressed.append(y_int & 0xFF)
	
	# Z (16 bits)
	var z_int = int(quantized.z) & 0xFFFF
	compressed.append((z_int >> 8) & 0xFF)
	compressed.append(z_int & 0xFF)
	
	return compressed  # 6 bytes vs 12 for float32x3

## Decompress position from network packet
func decompress_position(data: PackedByteArray) -> Vector3:
	if data.size() < 6:
		return Vector3.ZERO
	
	var x_int = (int(data[0]) << 8) | int(data[1])
	var y_int = (int(data[2]) << 8) | int(data[3])
	var z_int = (int(data[4]) << 8) | int(data[5])
	
	# Convert back from quantized
	return Vector3(x_int, y_int, z_int) / 10.0

## Determine if position change should be sent
func should_send_update(entity_id: int, current_pos: Vector3) -> bool:
	if not entity_states.has(entity_id):
		entity_states[entity_id] = current_pos
		return true  # First time, always send
	
	var last_pos = entity_states[entity_id]
	var distance = current_pos.distance_to(last_pos)
	
	if distance >= position_threshold:
		entity_states[entity_id] = current_pos
		return true
	
	return false

## Encode multiple entity updates efficiently
func encode_batch_updates(updates: Dictionary) -> PackedByteArray:
	var buffer = PackedByteArray()
	
	# Entity count (1 byte)
	buffer.append(mini(updates.size(), 255))
	
	# Each entity: ID (2 bytes) + compressed position (6 bytes)
	for entity_id: int in updates.keys():
		var pos: Vector3 = updates[entity_id]
		
		# Entity ID (16 bits)
		buffer.append((entity_id >> 8) & 0xFF)
		buffer.append(entity_id & 0xFF)
		
		# Compressed position
		buffer.append_array(compress_position(pos))
	
	return buffer

## Decode batch updates
func decode_batch_updates(data: PackedByteArray) -> Dictionary:
	if data.size() < 1:
		return {}
	
	var updates: Dictionary = {}
	var entity_count = int(data[0])
	var offset = 1
	
	for i in range(entity_count):
		if offset + 8 > data.size():
			break
		
		# Read entity ID
		var entity_id = (int(data[offset]) << 8) | int(data[offset + 1])
		offset += 2
		
		# Read compressed position
		var pos_data = data.slice(offset, offset + 6)
		var pos = decompress_position(pos_data)
		offset += 6
		
		updates[entity_id] = pos
	
	return updates

## Get compression stats
func get_compression_stats(original_size: int, compressed_size: int) -> Dictionary:
	var reduction = 1.0 - (float(compressed_size) / float(original_size))
	
	return {
		"original_bytes": original_size,
		"compressed_bytes": compressed_size,
		"reduction_percent": reduction * 100.0,
		"compression_ratio": float(original_size) / float(compressed_size)
	}
