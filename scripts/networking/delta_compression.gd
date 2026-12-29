class_name DeltaCompression
extends RefCounted
## Delta position encoding helper: signed 16-bit fixed-point at 0.1 m precision.
## 6 bytes per position versus 12 bytes for float32 x3. Standalone utility;
## the live wire protocol uses [SkirmishWire]/[SkirmishViewSync].

const POSITION_SCALE: float = 10.0
const MAX_BATCH_ENTRIES: int = 255
const MIN_I16: int = -32768
const MAX_I16: int = 32767

var entity_states: Dictionary = {}  # entity_id -> last_position
var position_threshold: float = 0.1  # Only send if moved >10cm
var compression_level: int = 2  # 0=none, 1=light, 2=medium, 3=heavy


func _init(level: int = 2) -> void:
	compression_level = clampi(level, 0, 3)


## Compress entity position to 6 network bytes (0.1 m signed quantization).
func compress_position(position: Vector3) -> PackedByteArray:
	var compressed := PackedByteArray()
	for axis: float in [position.x, position.y, position.z]:
		var quantized: int = clampi(
			roundi(axis * POSITION_SCALE), MIN_I16, MAX_I16
		) & 0xFFFF
		compressed.append((quantized >> 8) & 0xFF)
		compressed.append(quantized & 0xFF)
	return compressed


## Decompress position from 6 network bytes.
func decompress_position(data: PackedByteArray) -> Vector3:
	if data.size() < 6:
		return Vector3.ZERO
	return Vector3(
		_decode_axis(int(data[0]), int(data[1])),
		_decode_axis(int(data[2]), int(data[3])),
		_decode_axis(int(data[4]), int(data[5]))
	)


## Determine if position change should be sent.
func should_send_update(entity_id: int, current_pos: Vector3) -> bool:
	if not entity_states.has(entity_id):
		entity_states[entity_id] = current_pos
		return true
	var last_pos: Vector3 = entity_states[entity_id] as Vector3
	if current_pos.distance_to(last_pos) >= position_threshold:
		entity_states[entity_id] = current_pos
		return true
	return false


## Encode up to 255 entity updates: count byte + (uint16 id + 6-byte pos).
func encode_batch_updates(updates: Dictionary) -> PackedByteArray:
	var valid_ids: Array[int] = []
	for raw_id: Variant in updates.keys():
		var entity_id: int = int(raw_id)
		if entity_id < 0 or entity_id > 0xFFFF:
			continue
		valid_ids.append(entity_id)
		if valid_ids.size() >= MAX_BATCH_ENTRIES:
			break
	var buffer := PackedByteArray()
	buffer.append(valid_ids.size())
	for entity_id: int in valid_ids:
		buffer.append((entity_id >> 8) & 0xFF)
		buffer.append(entity_id & 0xFF)
		buffer.append_array(compress_position(updates[entity_id] as Vector3))
	return buffer


## Decode batch updates emitted by [method encode_batch_updates].
func decode_batch_updates(data: PackedByteArray) -> Dictionary:
	var updates: Dictionary = {}
	if data.is_empty():
		return updates
	var entity_count: int = int(data[0])
	var offset: int = 1
	for _i: int in range(entity_count):
		if offset + 8 > data.size():
			break
		var entity_id: int = (int(data[offset]) << 8) | int(data[offset + 1])
		offset += 2
		updates[entity_id] = decompress_position(data.slice(offset, offset + 6))
		offset += 6
	return updates


## Get compression stats (guards zero/negative sizes).
func get_compression_stats(original_size: int, compressed_size: int) -> Dictionary:
	if original_size <= 0:
		return {
			"original_bytes": original_size,
			"compressed_bytes": compressed_size,
			"reduction_percent": 0.0,
			"compression_ratio": 0.0,
		}
	var ratio: float = float(compressed_size) / float(original_size)
	return {
		"original_bytes": original_size,
		"compressed_bytes": compressed_size,
		"reduction_percent": (1.0 - ratio) * 100.0,
		"compression_ratio": float(original_size) / float(maxi(compressed_size, 1)),
	}


func _decode_axis(high: int, low: int) -> float:
	var raw: int = (high << 8) | low
	if raw >= 0x8000:
		raw -= 0x10000
	return float(raw) / POSITION_SCALE
