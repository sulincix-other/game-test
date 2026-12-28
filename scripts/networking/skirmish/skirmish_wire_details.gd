class_name SkirmishWireDetails
extends RefCounted
## Compact trailing entity-detail codec for [SkirmishWire]. Only own/allied
## entities carry these fields (server fog/interest gating): transport cargo,
## building garrison state, passive income summary, own-unit order queue and
## building rally point. Frames without a detail section decode defaults.

const DETAIL_MARKER: int = 0xA7
const MASK_CARGO: int = 1
const MASK_GARRISON: int = 2
const MASK_PASSIVE: int = 4
const MASK_ORDER_QUEUE: int = 8
const MASK_RALLY: int = 16
const MASK_ALL: int = 31
const MAX_ORDER_QUEUE: int = 8
const MAX_ID: int = 2147483647
const MAX_COORD: float = 1024.0
const POS_QUANTUM: float = 0.05
const POS_BIAS: int = 32768
const RATE_QUANTUM: float = 0.01
const MAX_RATE_CS: int = 65535
const MAX_CALM_DS: int = 600
const MAX_REMAINING_DS: int = 65535
const ORDER_TYPE_CODES: Array[StringName] = [&"move", &"attack", &"attack_move", &"patrol"]
const FORMATION_CODES: Array[StringName] = [&"", &"line", &"column", &"wedge", &"shield_wall", &"loose"]
const DETAIL_KEYS: Array[String] = [
	"cargo_count", "cargo_capacity", "garrison_count", "garrison_capacity",
	"garrison_active", "garrison_danger", "garrison_calm_remaining",
	"passive_active", "passive_effective_rate", "passive_condition_rate",
	"passive_field_count", "has_rally", "rally_x", "rally_y", "rally_z",
	"order_queue",
]


static func apply_defaults(target: Dictionary) -> void:
	target["cargo_count"] = 0
	target["cargo_capacity"] = 0
	target["garrison_count"] = 0
	target["garrison_capacity"] = 0
	target["garrison_active"] = false
	target["garrison_danger"] = false
	target["garrison_calm_remaining"] = 0.0
	target["passive_active"] = false
	target["passive_effective_rate"] = 0.0
	target["passive_condition_rate"] = 0.0
	target["passive_field_count"] = 0
	target["has_rally"] = false
	target["rally_x"] = 0.0
	target["rally_y"] = 0.0
	target["rally_z"] = 0.0
	target["order_queue"] = [] as Array[Dictionary]


static func normalize_into(target: Dictionary, raw: Dictionary) -> void:
	apply_defaults(target)
	var cargo_cap: int = clampi(int(raw.get("cargo_capacity", 0)), 0, 255)
	target["cargo_capacity"] = cargo_cap
	target["cargo_count"] = clampi(int(raw.get("cargo_count", 0)), 0, cargo_cap)
	var gcap: int = clampi(int(raw.get("garrison_capacity", 0)), 0, 255)
	var gcount: int = clampi(int(raw.get("garrison_count", 0)), 0, gcap)
	var gactive: bool = bool(raw.get("garrison_active", false)) and gcap > 0
	var gdanger: bool = bool(raw.get("garrison_danger", false)) and gactive
	var gcalm: float = 0.0
	if gactive:
		gcalm = ds_to_remaining(remaining_to_ds(float(raw.get("garrison_calm_remaining", 0.0))))
	target["garrison_capacity"] = gcap
	target["garrison_count"] = gcount
	target["garrison_active"] = gactive
	target["garrison_danger"] = gdanger
	target["garrison_calm_remaining"] = gcalm
	var pactive: bool = bool(raw.get("passive_active", false))
	var peff: int = rate_to_cs(float(raw.get("passive_effective_rate", 0.0))) if pactive else 0
	var pcond: int = rate_to_cs(float(raw.get("passive_condition_rate", 0.0))) if pactive else 0
	var pfields: int = clampi(int(raw.get("passive_field_count", 0)), 0, 255) if pactive else 0
	target["passive_active"] = pactive
	target["passive_effective_rate"] = cs_to_rate(peff)
	target["passive_condition_rate"] = cs_to_rate(pcond)
	target["passive_field_count"] = pfields
	var has_rally: bool = bool(raw.get("has_rally", false))
	target["has_rally"] = has_rally
	if has_rally:
		target["rally_x"] = quantize_position(float(raw.get("rally_x", 0.0)))
		target["rally_y"] = quantize_position(float(raw.get("rally_y", 0.0)))
		target["rally_z"] = quantize_position(float(raw.get("rally_z", 0.0)))
	var queue: Array[Dictionary] = []
	var raw_queue: Variant = raw.get("order_queue", [])
	if raw_queue is Array:
		for raw_entry: Variant in raw_queue as Array:
			if queue.size() >= MAX_ORDER_QUEUE:
				break
			if not (raw_entry is Dictionary):
				continue
			var normalized: Dictionary = normalize_order_entry(raw_entry as Dictionary)
			if not normalized.is_empty():
				queue.append(normalized)
	target["order_queue"] = queue


static func normalize_order_entry(raw: Dictionary) -> Dictionary:
	var raw_type: Variant = raw.get("type", null)
	if not (raw_type is StringName or raw_type is String):
		return {}
	var type_name: StringName = StringName(String(raw_type))
	var type_index: int = ORDER_TYPE_CODES.find(type_name)
	if type_index < 0:
		return {}
	var formation: StringName = &""
	var raw_formation: Variant = raw.get("formation", &"")
	if raw_formation is StringName or raw_formation is String:
		var candidate: StringName = StringName(String(raw_formation))
		if FORMATION_CODES.has(candidate):
			formation = candidate
	var target_id: int = 0
	if type_name == &"attack":
		target_id = int(raw.get("target_id", 0))
		if target_id <= 0 or target_id > MAX_ID:
			return {}
	return {"type": type_name, "formation": formation, "target_id": target_id}


static func detail_mask(entry: Dictionary) -> int:
	var mask: int = 0
	if int(entry.get("cargo_capacity", 0)) > 0 or int(entry.get("cargo_count", 0)) > 0:
		mask |= MASK_CARGO
	if int(entry.get("garrison_capacity", 0)) > 0 or int(entry.get("garrison_count", 0)) > 0 \
			or bool(entry.get("garrison_active", false)) or bool(entry.get("garrison_danger", false)) \
			or float(entry.get("garrison_calm_remaining", 0.0)) > 0.0:
		mask |= MASK_GARRISON
	if bool(entry.get("passive_active", false)) \
			or float(entry.get("passive_effective_rate", 0.0)) > 0.0 \
			or float(entry.get("passive_condition_rate", 0.0)) > 0.0 \
			or int(entry.get("passive_field_count", 0)) > 0:
		mask |= MASK_PASSIVE
	var queue: Variant = entry.get("order_queue", [])
	if queue is Array and not (queue as Array).is_empty():
		mask |= MASK_ORDER_QUEUE
	if bool(entry.get("has_rally", false)):
		mask |= MASK_RALLY
	return mask


static func details_equal(a: Dictionary, b: Dictionary) -> bool:
	for key: String in DETAIL_KEYS:
		if key == "order_queue":
			if not _queue_equal(a.get(key, []), b.get(key, [])):
				return false
			continue
		if a.get(key, null) != b.get(key, null):
			return false
	return true


static func _queue_equal(a: Variant, b: Variant) -> bool:
	var qa: Array = a as Array if a is Array else []
	var qb: Array = b as Array if b is Array else []
	if qa.size() != qb.size():
		return false
	for index: int in range(qa.size()):
		var ea: Dictionary = qa[index] as Dictionary
		var eb: Dictionary = qb[index] as Dictionary
		if ea.get("type", &"") != eb.get("type", &"") \
				or ea.get("formation", &"") != eb.get("formation", &"") \
				or int(ea.get("target_id", 0)) != int(eb.get("target_id", 0)):
			return false
	return true


## Appends the optional detail section when any entity carries or clears detail
## fields. No marker/bytes are written for detail-free frames (payload layout
## stays byte-identical to pre-detail frames).
static func write_section(
	buf: StreamPeerBuffer, entities: Dictionary, base_entities: Dictionary, delta: bool
) -> void:
	var ids: Array = entities.keys()
	ids.sort()
	var records: Array[Dictionary] = []
	for raw_id: Variant in ids:
		var eid: int = int(raw_id)
		var entry: Dictionary = entities[eid] as Dictionary
		var mask: int = detail_mask(entry)
		if delta:
			if base_entities.has(eid):
				if details_equal(entry, base_entities[eid] as Dictionary):
					continue
			elif mask == 0:
				continue
		elif mask == 0:
			continue
		records.append({"id": eid, "mask": mask, "entry": entry})
	if records.is_empty():
		return
	buf.put_u8(DETAIL_MARKER)
	buf.put_u16(records.size())
	for record: Dictionary in records:
		_write_record(buf, record)


static func _write_record(buf: StreamPeerBuffer, record: Dictionary) -> void:
	var entry: Dictionary = record["entry"] as Dictionary
	var mask: int = int(record["mask"])
	_write_varint(buf, int(record["id"]))
	buf.put_u8(mask)
	if (mask & MASK_CARGO) != 0:
		buf.put_u8(clampi(int(entry.get("cargo_count", 0)), 0, 255))
		buf.put_u8(clampi(int(entry.get("cargo_capacity", 0)), 0, 255))
	if (mask & MASK_GARRISON) != 0:
		buf.put_u8(clampi(int(entry.get("garrison_count", 0)), 0, 255))
		buf.put_u8(clampi(int(entry.get("garrison_capacity", 0)), 0, 255))
		var flags: int = (1 if bool(entry.get("garrison_active", false)) else 0) \
			| (2 if bool(entry.get("garrison_danger", false)) else 0)
		buf.put_u8(flags)
		buf.put_u16(remaining_to_ds(float(entry.get("garrison_calm_remaining", 0.0))))
	if (mask & MASK_PASSIVE) != 0:
		buf.put_u8(1 if bool(entry.get("passive_active", false)) else 0)
		buf.put_u16(rate_to_cs(float(entry.get("passive_effective_rate", 0.0))))
		buf.put_u16(rate_to_cs(float(entry.get("passive_condition_rate", 0.0))))
		buf.put_u8(clampi(int(entry.get("passive_field_count", 0)), 0, 255))
	if (mask & MASK_ORDER_QUEUE) != 0:
		var queue: Array = entry.get("order_queue", []) as Array
		var count: int = mini(queue.size(), MAX_ORDER_QUEUE)
		buf.put_u8(count)
		for index: int in range(count):
			var order: Dictionary = queue[index] as Dictionary
			var type_index: int = ORDER_TYPE_CODES.find(order.get("type", &"") as StringName)
			if type_index < 0:
				type_index = 0
			var form_index: int = FORMATION_CODES.find(order.get("formation", &"") as StringName)
			if form_index < 0:
				form_index = 0
			buf.put_u8(type_index | (form_index << 2))
			if type_index == 1:
				_write_varint(buf, clampi(int(order.get("target_id", 0)), 1, MAX_ID))
	if (mask & MASK_RALLY) != 0:
		buf.put_u16(position_to_q(float(entry.get("rally_x", 0.0))) + POS_BIAS)
		buf.put_u16(position_to_q(float(entry.get("rally_y", 0.0))) + POS_BIAS)
		buf.put_u16(position_to_q(float(entry.get("rally_z", 0.0))) + POS_BIAS)


static func client_fields(entry: Dictionary) -> Dictionary:
	return {
		"cargo_count": int(entry.get("cargo_count", 0)),
		"cargo_capacity": int(entry.get("cargo_capacity", 0)),
		"garrison_count": int(entry.get("garrison_count", 0)),
		"garrison_capacity": int(entry.get("garrison_capacity", 0)),
		"garrison_active": bool(entry.get("garrison_active", false)),
		"garrison_danger": bool(entry.get("garrison_danger", false)),
		"garrison_calm_remaining": float(entry.get("garrison_calm_remaining", 0.0)),
		"passive_active": bool(entry.get("passive_active", false)),
		"passive_effective_rate": float(entry.get("passive_effective_rate", 0.0)),
		"passive_condition_rate": float(entry.get("passive_condition_rate", 0.0)),
		"passive_field_count": int(entry.get("passive_field_count", 0)),
		"has_rally": bool(entry.get("has_rally", false)),
		"rally_x": float(entry.get("rally_x", 0.0)),
		"rally_y": float(entry.get("rally_y", 0.0)),
		"rally_z": float(entry.get("rally_z", 0.0)),
		"order_queue": _queue_copy(entry.get("order_queue", [])),
	}


static func _queue_copy(raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if raw is Array:
		for item: Variant in raw as Array:
			if item is Dictionary:
				var entry: Dictionary = item as Dictionary
				out.append({
					"type": entry.get("type", &"") as StringName,
					"formation": entry.get("formation", &"") as StringName,
					"target_id": int(entry.get("target_id", 0)),
				})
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


static func rate_to_cs(value: float) -> int:
	if not is_finite(value) or value <= 0.0:
		return 0
	return clampi(int(roundf(value * 100.0)), 0, MAX_RATE_CS)


static func cs_to_rate(value: int) -> float:
	return snappedf(float(clampi(value, 0, MAX_RATE_CS)) * RATE_QUANTUM, RATE_QUANTUM)


static func remaining_to_ds(seconds: float) -> int:
	if not is_finite(seconds) or seconds <= 0.0:
		return 0
	return clampi(int(roundf(seconds * 10.0)), 0, MAX_CALM_DS)


static func ds_to_remaining(raw: int) -> float:
	return snappedf(float(clampi(raw, 0, MAX_REMAINING_DS)) * 0.1, 0.1)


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
