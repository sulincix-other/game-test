class_name DuelSnapshot
extends RefCounted
## Pure wire-contract helpers for the authoritative duel state snapshot.
##
## Layout:
##   { "seq": int, "heroes": [
##       { "slot": 1, "position": Vector3, "yaw": float, "health": float },
##       { "slot": 2, "position": Vector3, "yaw": float, "health": float },
##   ] }
## The host builds snapshots from authoritative state; the client parses and
## validates them with [method parse] before touching any presentation state.

const MIN_SLOT: int = 1
const MAX_SLOT: int = 2
const REQUIRED_SLOTS: int = 2
const MAX_POSITION_ABS: float = 1024.0
const MAX_YAW_ABS: float = 1024.0
const MAX_HEALTH_ABS: float = 100000.0
const MAX_SEQ: int = 2147483647


## Builds one hero entry for [method build].
static func make_hero_entry(slot: int, position: Vector3, yaw: float, health: float) -> Dictionary:
	return {"slot": slot, "position": position, "yaw": yaw, "health": health}


## Builds a snapshot dictionary from hero entries made by [method make_hero_entry].
static func build(seq: int, hero_entries: Array) -> Dictionary:
	var heroes: Array = []
	for entry: Variant in hero_entries:
		if not (entry is Dictionary):
			continue
		var source: Dictionary = entry
		heroes.append({
			"slot": int(source.get("slot", 0)),
			"position": source.get("position", Vector3.ZERO),
			"yaw": float(source.get("yaw", 0.0)),
			"health": float(source.get("health", 0.0)),
		})
	return {"seq": seq, "heroes": heroes}


## Validates [param snapshot] and returns normalized data:
##   { "seq": int, "heroes": { slot(int): { "position": Vector3, "yaw": float, "health": float } } }
## Returns an empty Dictionary when the payload is malformed, oversized,
## non-finite, out of range, or missing/duplicating a slot.
## [param max_health_by_slot] maps slot -> max health; when an entry exists,
## the hero's health must lie within `[0, max]`.
static func parse(snapshot: Variant, max_health_by_slot: Dictionary = {}) -> Dictionary:
	if not (snapshot is Dictionary):
		return {}
	var data: Dictionary = snapshot
	# Wire dictionaries are tiny: reject anything padded with extra keys.
	if data.size() != 2 or not data.has("seq") or not data.has("heroes"):
		return {}
	var seq_value: Variant = data["seq"]
	if typeof(seq_value) != TYPE_INT:
		return {}
	var seq: int = int(seq_value)
	if seq < 0 or seq > MAX_SEQ:
		return {}
	var raw_heroes: Variant = data["heroes"]
	if not (raw_heroes is Array):
		return {}
	var raw_list: Array = raw_heroes
	if raw_list.size() != REQUIRED_SLOTS:
		return {}
	var heroes: Dictionary = {}
	for item: Variant in raw_list:
		var parsed_entry: Dictionary = _parse_hero_entry(item, max_health_by_slot)
		if parsed_entry.is_empty():
			return {}
		var slot: int = int(parsed_entry["slot"])
		if heroes.has(slot):
			return {}
		heroes[slot] = {
			"position": parsed_entry["position"],
			"yaw": parsed_entry["yaw"],
			"health": parsed_entry["health"],
		}
	if heroes.size() != REQUIRED_SLOTS:
		return {}
	return {"seq": seq, "heroes": heroes}


## Reads a snapshot entry straight from an RPC payload without full validation.
## Returns an empty Dictionary unless the entry is structurally sound.
static func _parse_hero_entry(item: Variant, max_health_by_slot: Dictionary) -> Dictionary:
	if not (item is Dictionary):
		return {}
	var entry: Dictionary = item
	if entry.size() != 4:
		return {}
	if not (entry.has("slot") and entry.has("position") and entry.has("yaw") and entry.has("health")):
		return {}
	var slot_value: Variant = entry["slot"]
	if typeof(slot_value) != TYPE_INT:
		return {}
	var slot: int = int(slot_value)
	if slot < MIN_SLOT or slot > MAX_SLOT:
		return {}
	var position_value: Variant = entry["position"]
	if not (position_value is Vector3):
		return {}
	var position: Vector3 = position_value
	if not is_valid_position(position):
		return {}
	var yaw: float = _read_finite_number(entry["yaw"], MAX_YAW_ABS)
	if is_nan(yaw):
		return {}
	var health: float = _read_finite_number(entry["health"], MAX_HEALTH_ABS)
	if is_nan(health) or health < 0.0:
		return {}
	if max_health_by_slot.has(slot):
		var max_health: float = _read_finite_number(max_health_by_slot[slot], MAX_HEALTH_ABS)
		if is_nan(max_health) or max_health <= 0.0 or health > max_health:
			return {}
	return {"slot": slot, "position": position, "yaw": yaw, "health": health}


## True when [param position] is finite and within the accepted world envelope.
static func is_valid_position(position: Vector3) -> bool:
	if not position.is_finite():
		return false
	return absf(position.x) <= MAX_POSITION_ABS \
		and absf(position.y) <= MAX_POSITION_ABS \
		and absf(position.z) <= MAX_POSITION_ABS


## Accepts int or float wire numbers; returns NAN for wrong types, non-finite
## values or magnitudes beyond [param abs_limit].
static func _read_finite_number(value: Variant, abs_limit: float) -> float:
	var value_type: int = typeof(value)
	if value_type != TYPE_FLOAT and value_type != TYPE_INT:
		return NAN
	var number: float = float(value)
	if not is_finite(number) or absf(number) > abs_limit:
		return NAN
	return number
