class_name SkirmishWireRelics
extends RefCounted
## Optional trailing relic-pickup section for [SkirmishWire] (marker `0xA8`).
## The server filters pickups per viewer (fog/explored) before encoding; this
## codec only bounds/quantizes records and provides the strict wire layout:
##   marker, u8 count (<=16), per record (sorted by entity_id):
##   varint entity_id, u8 relic_id string index, u8 flags (bit0 dropped,
##   bits1..4 dropped_by_player_id), u16 xq+bias, u16 yq+bias, u16 zq+bias.

const RELIC_MARKER: int = 0xA8
const MAX_RELIC_PICKUPS: int = 16
const MAX_COORD: float = 1024.0
const POS_QUANTUM: float = 0.05
const POS_BIAS: int = 32768
const MAX_ID: int = 2147483647
const MAX_PLAYERS: int = 8
const MAX_ID_TEXT: int = 64
const RECORD_KEYS: Array[String] = [
	"entity_id", "relic_id", "x", "y", "z", "dropped", "dropped_by_player_id",
]


static func normalize(raw: Variant) -> Array[Dictionary]:
	var by_id: Dictionary = {}
	var relic_seen: Dictionary = {}
	if not (raw is Array):
		return [] as Array[Dictionary]
	for item: Variant in raw as Array:
		if not (item is Dictionary):
			continue
		var entry: Dictionary = item as Dictionary
		var entity_id: int = int(entry.get("entity_id", 0))
		if entity_id < 1 or entity_id > MAX_ID or by_id.has(entity_id):
			continue
		var relic_id: StringName = StringName(_clean_id(entry.get("relic_id", &"")))
		if relic_id == &"" or relic_seen.has(relic_id):
			continue
		var position: Vector3 = _entry_position(entry)
		if not position.is_finite():
			continue
		var dropped: bool = bool(entry.get("dropped", false))
		var dropped_by: int = clampi(int(entry.get("dropped_by_player_id", 0)), 0, MAX_PLAYERS) if dropped else 0
		relic_seen[relic_id] = true
		by_id[entity_id] = {
			"entity_id": entity_id,
			"relic_id": relic_id,
			"x": quantize_position(position.x),
			"y": quantize_position(position.y),
			"z": quantize_position(position.z),
			"dropped": dropped,
			"dropped_by_player_id": dropped_by,
		}
	var ids: Array = by_id.keys()
	ids.sort()
	var result: Array[Dictionary] = []
	for raw_id: Variant in ids:
		if result.size() >= MAX_RELIC_PICKUPS:
			break
		result.append((by_id[int(raw_id)] as Dictionary).duplicate(true))
	return result


static func lists_equal(a: Variant, b: Variant) -> bool:
	var qa: Array[Dictionary] = normalize(a)
	var qb: Array[Dictionary] = normalize(b)
	if qa.size() != qb.size():
		return false
	for index: int in range(qa.size()):
		for key: String in RECORD_KEYS:
			if qa[index][key] != qb[index][key]:
				return false
	return true


static func collect_strings(records: Array[Dictionary], strings: Dictionary) -> void:
	for record: Dictionary in records:
		var relic_text: String = String(record.get("relic_id", &""))
		if not relic_text.is_empty():
			strings[relic_text] = true


static func write_section(buf: StreamPeerBuffer, records: Array[Dictionary], index_of: Dictionary) -> void:
	buf.put_u8(RELIC_MARKER)
	var count: int = mini(records.size(), MAX_RELIC_PICKUPS)
	buf.put_u8(count)
	for index: int in range(count):
		var record: Dictionary = records[index] as Dictionary
		_write_varint(buf, int(record.get("entity_id", 1)))
		buf.put_u8(clampi(int(index_of.get(String(record.get("relic_id", &"")), 0)), 0, 255))
		var flags: int = (1 if bool(record.get("dropped", false)) else 0) \
			| (clampi(int(record.get("dropped_by_player_id", 0)), 0, MAX_PLAYERS) << 1)
		buf.put_u8(flags)
		buf.put_u16(position_to_q(float(record.get("x", 0.0))) + POS_BIAS)
		buf.put_u16(position_to_q(float(record.get("y", 0.0))) + POS_BIAS)
		buf.put_u16(position_to_q(float(record.get("z", 0.0))) + POS_BIAS)


static func client_records(records: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for record: Dictionary in normalize(records):
		out.append(record.duplicate(true))
	return out


static func quantize_position(value: float) -> float:
	if not is_finite(value):
		return 0.0
	return snappedf(clampf(value, -MAX_COORD, MAX_COORD), POS_QUANTUM)


static func position_to_q(value: float) -> int:
	if not is_finite(value):
		return 0
	return clampi(int(roundf(clampf(value, -MAX_COORD, MAX_COORD) * 20.0)), -32767, 32767)


static func q_to_position(raw: int) -> float:
	return snappedf(clampf(float(raw) * POS_QUANTUM, -MAX_COORD, MAX_COORD), POS_QUANTUM)


static func _entry_position(entry: Dictionary) -> Vector3:
	var raw_pos: Variant = entry.get("position", null)
	if raw_pos is Vector3:
		var pos: Vector3 = raw_pos as Vector3
		return pos if pos.is_finite() else Vector3.INF
	for key: String in ["x", "y", "z"]:
		var value: Variant = entry.get(key, 0.0)
		if not (value is int or value is float) or not is_finite(float(value)):
			return Vector3.INF
	return Vector3(
		float(entry.get("x", 0.0)), float(entry.get("y", 0.0)), float(entry.get("z", 0.0))
	)


static func _clean_id(raw: Variant) -> String:
	var text: String = ""
	if raw is String or raw is StringName:
		text = String(raw).strip_edges().to_lower()
	if text.length() > MAX_ID_TEXT:
		text = text.substr(0, MAX_ID_TEXT)
	var cleaned: String = ""
	for index: int in range(text.length()):
		var code: int = text.unicode_at(index)
		var ok: bool = (code >= 97 and code <= 122) or (code >= 48 and code <= 57) \
			or code == 46 or code == 95 or code == 45
		if ok:
			cleaned += String.chr(code)
	return cleaned


static func _write_varint(buf: StreamPeerBuffer, value: int) -> void:
	var remaining: int = clampi(value, 0, MAX_ID)
	while true:
		var byte: int = remaining & 0x7F
		remaining >>= 7
		if remaining > 0:
			buf.put_u8(byte | 0x80)
		else:
			buf.put_u8(byte)
			return
