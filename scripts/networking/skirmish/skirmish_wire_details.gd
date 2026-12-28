class_name SkirmishWireDetails
extends RefCounted
## Compact trailing entity-detail codec for [SkirmishWire]. Only own/allied
## entities carry these fields (server fog/interest gating): transport cargo,
## building garrison state, passive income summary, own-unit order queue,
## building rally point, upgrade/repair/repair-crew state and exact production
## queue entries/costs, plus own-player hero skill cooldowns. Frames without a
## detail section decode defaults.

const DETAIL_MARKER: int = 0xA7
const MASK_CARGO: int = 1
const MASK_GARRISON: int = 2
const MASK_PASSIVE: int = 4
const MASK_ORDER_QUEUE: int = 8
const MASK_RALLY: int = 16
const MASK_UPGRADE: int = 32
const MASK_REPAIR: int = 64
const MASK_PRODUCTION: int = 128
const MASK_ALL: int = 255
const MAX_ORDER_QUEUE: int = 8
const MAX_PRODUCTION_QUEUE: int = 5
const MAX_REPAIR_WORKERS: int = 64
const MAX_HERO_SKILLS: int = 8
const MAX_ID: int = 2147483647
const MAX_STAT: int = 100000000
const MAX_ID_TEXT: int = 64
const MAX_COORD: float = 1024.0
const POS_QUANTUM: float = 0.05
const POS_BIAS: int = 32768
const RATE_QUANTUM: float = 0.01
const MAX_RATE_CS: int = 65535
const MAX_CALM_DS: int = 600
const MAX_REMAINING_DS: int = 65535
const MAX_HP_Q: float = 16383.75
const COST_KEYS: Array[String] = ["wood", "stone", "gold", "food", "iron", "mana"]
const ORDER_TYPE_CODES: Array[StringName] = [&"move", &"attack", &"attack_move", &"patrol"]
const FORMATION_CODES: Array[StringName] = [&"", &"line", &"column", &"wedge", &"shield_wall", &"loose"]
const DETAIL_KEYS: Array[String] = [
	"cargo_count", "cargo_capacity", "garrison_count", "garrison_capacity",
	"garrison_active", "garrison_danger", "garrison_calm_remaining",
	"passive_active", "passive_effective_rate", "passive_condition_rate",
	"passive_field_count", "has_rally", "rally_x", "rally_y", "rally_z",
	"order_queue", "upgrading", "upgrade_target_id", "upgrade_progress",
	"repairing", "repair_remaining_hp", "repair_worker_count", "production_queue",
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
	target["upgrading"] = false
	target["upgrade_target_id"] = &""
	target["upgrade_progress"] = 0.0
	target["repairing"] = false
	target["repair_remaining_hp"] = 0.0
	target["repair_worker_count"] = 0
	target["production_queue"] = [] as Array[Dictionary]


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
	if bool(target.get("building", false)):
		var upgrading: bool = bool(raw.get("upgrading", false))
		var upgrade_target: StringName = &""
		if upgrading:
			upgrade_target = _clean_id(raw.get("upgrade_target_id", &""))
			if upgrade_target == &"":
				upgrading = false
		target["upgrading"] = upgrading
		target["upgrade_target_id"] = upgrade_target
		target["upgrade_progress"] = fraction_to_byte_value(
			float(raw.get("upgrade_progress", 0.0))
		) if upgrading else 0.0
		var repairing: bool = bool(raw.get("repairing", false))
		var repair_hp: float = q_to_hp(hp_to_q(float(raw.get("repair_remaining_hp", 0.0)))) if repairing else 0.0
		var repair_workers: int = clampi(int(raw.get("repair_worker_count", 0)), 0, MAX_REPAIR_WORKERS) if repairing else 0
		if repair_hp <= 0.0 or repair_workers <= 0:
			repairing = false
			repair_hp = 0.0
			repair_workers = 0
		target["repairing"] = repairing
		target["repair_remaining_hp"] = repair_hp
		target["repair_worker_count"] = repair_workers
		target["production_queue"] = normalize_production_queue(raw.get("production_queue", []))


static func normalize_production_queue(raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not (raw is Array):
		return out
	for raw_entry: Variant in raw as Array:
		if out.size() >= MAX_PRODUCTION_QUEUE:
			break
		if not (raw_entry is Dictionary):
			continue
		var entry: Dictionary = raw_entry as Dictionary
		var unit_id: StringName = _clean_id(entry.get("unit_id", &""))
		if unit_id == &"":
			continue
		var cost: Dictionary = normalize_cost(entry.get("cost", {}))
		out.append({"unit_id": unit_id, "is_drill": bool(entry.get("is_drill", false)), "cost": cost})
	return out


static func normalize_cost(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw is Dictionary):
		return out
	var source: Dictionary = raw as Dictionary
	for index: int in range(COST_KEYS.size()):
		var key: String = COST_KEYS[index]
		var raw_amount: Variant = source.get(key, null)
		if raw_amount == null:
			raw_amount = source.get(StringName(key), null)
		if not (raw_amount is int or raw_amount is float):
			continue
		var amount_value: float = float(raw_amount)
		if not is_finite(amount_value) or amount_value <= 0.0:
			continue
		var amount: int = clampi(int(amount_value), 0, MAX_STAT)
		if amount > 0:
			out[key] = amount
	return out


static func normalize_hero_skills(raw: Variant) -> Array[Dictionary]:
	var best: Dictionary = {}
	if raw is Array:
		for raw_entry: Variant in raw as Array:
			if not (raw_entry is Dictionary):
				continue
			var entry: Dictionary = raw_entry as Dictionary
			var ability_id: StringName = _clean_id(entry.get("ability_id", &""))
			if ability_id == &"":
				continue
			var remaining: float = ds_to_cooldown(cooldown_to_ds(float(entry.get("cooldown_remaining", 0.0))))
			if remaining <= 0.0:
				continue
			var previous: float = float(best.get(ability_id, 0.0))
			if remaining > previous:
				best[ability_id] = remaining
	var ids: Array = best.keys()
	ids.sort_custom(func(a: Variant, b: Variant) -> bool: return String(a) < String(b))
	var out: Array[Dictionary] = []
	for raw_id: Variant in ids:
		if out.size() >= MAX_HERO_SKILLS:
			break
		var skill_id: StringName = StringName(String(raw_id))
		out.append({"ability_id": skill_id, "cooldown_remaining": float(best[skill_id])})
	return out


static func hero_skills_equal(a: Variant, b: Variant) -> bool:
	var qa: Array[Dictionary] = normalize_hero_skills(a)
	var qb: Array[Dictionary] = normalize_hero_skills(b)
	if qa.size() != qb.size():
		return false
	for index: int in range(qa.size()):
		if qa[index]["ability_id"] != qb[index]["ability_id"]:
			return false
		if cooldown_to_ds(float(qa[index]["cooldown_remaining"])) != cooldown_to_ds(float(qb[index]["cooldown_remaining"])):
			return false
	return true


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
	if bool(entry.get("upgrading", false)) and String(entry.get("upgrade_target_id", &"")) != "":
		mask |= MASK_UPGRADE
	if bool(entry.get("repairing", false)) and float(entry.get("repair_remaining_hp", 0.0)) > 0.0 \
			and int(entry.get("repair_worker_count", 0)) > 0:
		mask |= MASK_REPAIR
	var production: Variant = entry.get("production_queue", [])
	if production is Array and not (production as Array).is_empty():
		mask |= MASK_PRODUCTION
	return mask


static func details_equal(a: Dictionary, b: Dictionary) -> bool:
	for key: String in DETAIL_KEYS:
		if key == "order_queue":
			if not _queue_equal(a.get(key, []), b.get(key, [])):
				return false
			continue
		if key == "production_queue":
			if not _production_equal(a.get(key, []), b.get(key, [])):
				return false
			continue
		if a.get(key, null) != b.get(key, null):
			return false
	return true


static func _production_equal(a: Variant, b: Variant) -> bool:
	var qa: Array = a as Array if a is Array else []
	var qb: Array = b as Array if b is Array else []
	if qa.size() != qb.size():
		return false
	for index: int in range(qa.size()):
		var ea: Dictionary = qa[index] as Dictionary
		var eb: Dictionary = qb[index] as Dictionary
		if ea.get("unit_id", &"") != eb.get("unit_id", &"") \
				or bool(ea.get("is_drill", false)) != bool(eb.get("is_drill", false)):
			return false
		if normalize_cost(ea.get("cost", {})) != normalize_cost(eb.get("cost", {})):
			return false
	return true


## Adds string-table entries referenced by new detail fields (upgrade target
## id and exact production queue unit ids).
static func collect_strings(entry: Dictionary, strings: Dictionary) -> void:
	if bool(entry.get("upgrading", false)):
		var target_text: String = String(entry.get("upgrade_target_id", &""))
		if not target_text.is_empty():
			strings[target_text] = true
	var production: Variant = entry.get("production_queue", [])
	if production is Array:
		for raw_entry: Variant in production as Array:
			if not (raw_entry is Dictionary):
				continue
			var unit_text: String = String((raw_entry as Dictionary).get("unit_id", &""))
			if not unit_text.is_empty():
				strings[unit_text] = true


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
	buf: StreamPeerBuffer, entities: Dictionary, base_entities: Dictionary, delta: bool,
	index_of: Dictionary = {}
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
		_write_record(buf, record, index_of)


static func _write_record(buf: StreamPeerBuffer, record: Dictionary, index_of: Dictionary = {}) -> void:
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
	if (mask & MASK_UPGRADE) != 0:
		buf.put_u8(1)
		buf.put_u8(int(index_of.get(String(entry.get("upgrade_target_id", &"")), 0)))
		buf.put_u8(fraction_to_byte(float(entry.get("upgrade_progress", 0.0))))
	if (mask & MASK_REPAIR) != 0:
		buf.put_u8(1)
		buf.put_u16(hp_to_q(float(entry.get("repair_remaining_hp", 0.0))))
		buf.put_u8(clampi(int(entry.get("repair_worker_count", 0)), 0, MAX_REPAIR_WORKERS))
	if (mask & MASK_PRODUCTION) != 0:
		var production: Array = entry.get("production_queue", []) as Array
		var count: int = mini(production.size(), MAX_PRODUCTION_QUEUE)
		buf.put_u8(count)
		for index: int in range(count):
			var prod: Dictionary = production[index] as Dictionary
			buf.put_u8(int(index_of.get(String(prod.get("unit_id", &"")), 0)))
			buf.put_u8(1 if bool(prod.get("is_drill", false)) else 0)
			var cost: Dictionary = normalize_cost(prod.get("cost", {}))
			var cost_mask: int = 0
			for kind_index: int in range(COST_KEYS.size()):
				if int(cost.get(COST_KEYS[kind_index], 0)) > 0:
					cost_mask |= 1 << kind_index
			buf.put_u8(cost_mask)
			for kind_index: int in range(COST_KEYS.size()):
				if (cost_mask & (1 << kind_index)) != 0:
					_write_varint(buf, int(cost.get(COST_KEYS[kind_index], 0)))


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
		"upgrading": bool(entry.get("upgrading", false)),
		"upgrade_target_id": entry.get("upgrade_target_id", &"") as StringName,
		"upgrade_progress": float(entry.get("upgrade_progress", 0.0)),
		"repairing": bool(entry.get("repairing", false)),
		"repair_remaining_hp": float(entry.get("repair_remaining_hp", 0.0)),
		"repair_worker_count": int(entry.get("repair_worker_count", 0)),
		"production_queue": _production_copy(entry.get("production_queue", [])),
	}


static func _production_copy(raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if raw is Array:
		for item: Variant in raw as Array:
			if not (item is Dictionary):
				continue
			var entry: Dictionary = item as Dictionary
			out.append({
				"unit_id": entry.get("unit_id", &"") as StringName,
				"is_drill": bool(entry.get("is_drill", false)),
				"cost": normalize_cost(entry.get("cost", {})),
			})
	return out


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


static func fraction_to_byte(value: float) -> int:
	if not is_finite(value) or value <= 0.0:
		return 0
	return clampi(int(roundf(clampf(value, 0.0, 1.0) * 100.0)), 0, 100)


static func byte_to_fraction(raw: int) -> float:
	return snappedf(clampf(float(clampi(raw, 0, 100)) / 100.0, 0.0, 1.0), 0.01)


static func fraction_to_byte_value(value: float) -> float:
	return byte_to_fraction(fraction_to_byte(value))


static func hp_to_q(value: float) -> int:
	if not is_finite(value) or value <= 0.0:
		return 0
	return clampi(int(roundf(clampf(value, 0.0, MAX_HP_Q) * 4.0)), 0, 65535)


static func q_to_hp(raw: int) -> float:
	return snappedf(clampf(float(clampi(raw, 0, 65535)) * 0.25, 0.0, MAX_HP_Q), 0.25)


static func cooldown_to_ds(seconds: float) -> int:
	if not is_finite(seconds) or seconds <= 0.0:
		return 0
	return clampi(int(roundf(seconds * 10.0)), 0, 65535)


static func ds_to_cooldown(raw: int) -> float:
	return snappedf(float(clampi(raw, 0, 65535)) * 0.1, 0.1)


static func _clean_id(raw: Variant) -> StringName:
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
	return StringName(cleaned)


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
