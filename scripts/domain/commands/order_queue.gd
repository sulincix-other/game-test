class_name OrderQueue
extends RefCounted
## Pure, renderer-free per-unit command queue for RTS orders.
##
## Store order dictionaries with a required `type` [StringName] from
## [constant KNOWN_TYPES] and optional typed fields: `target_id` (int > 0),
## `position` (finite Vector3) and `formation` (non-empty StringName). Unknown
## fields are dropped by [method normalize_order]; invalid orders are rejected
## without changing the queue.
##
## Semantics:
## - A normal (non-Shift) order replaces the whole queue via [method replace_with].
## - Shift-appended orders use [method append] (or [method submit_order] with
##   `shift_append = true`) and never evict existing entries when full.
## - [method insert_at_front] adds a priority order without clearing the queue.
## - [method to_dict] / [method from_dict] use plain JSON/ENet-safe values.

const ORDER_MOVE: StringName = &"move"
const ORDER_ATTACK: StringName = &"attack"
const ORDER_ATTACK_MOVE: StringName = &"attack_move"
const ORDER_STOP: StringName = &"stop"
const ORDER_GATHER: StringName = &"gather"
const ORDER_DELIVER: StringName = &"deliver"
const ORDER_BUILD: StringName = &"build"
const ORDER_REPAIR: StringName = &"repair"
const ORDER_PATROL: StringName = &"patrol"
const ORDER_DEFEND: StringName = &"defend"
const ORDER_FOLLOW: StringName = &"follow"
const ORDER_RETREAT: StringName = &"retreat"
const ORDER_HOLD: StringName = &"hold"
const KNOWN_TYPES: Array[StringName] = [
	ORDER_MOVE, ORDER_ATTACK, ORDER_ATTACK_MOVE, ORDER_STOP, ORDER_GATHER,
	ORDER_DELIVER, ORDER_BUILD, ORDER_REPAIR, ORDER_PATROL, ORDER_DEFEND,
	ORDER_FOLLOW, ORDER_RETREAT, ORDER_HOLD,
]

const RESULT_REPLACED: StringName = &"replaced"
const RESULT_APPENDED: StringName = &"appended"
const RESULT_FULL: StringName = &"full"
const RESULT_INVALID: StringName = &"invalid"

const DEFAULT_MAX_LENGTH: int = 16
const HARD_MAX_LENGTH: int = 32
const MAX_FORMATION_LENGTH: int = 32

var _entries: Array[Dictionary] = []
var _max_length: int = DEFAULT_MAX_LENGTH


func _init(p_max_length: int = DEFAULT_MAX_LENGTH) -> void:
	_max_length = clampi(p_max_length, 1, HARD_MAX_LENGTH)


func get_max_length() -> int:
	return _max_length


func size() -> int:
	return _entries.size()


func is_empty() -> bool:
	return _entries.is_empty()


func is_full() -> bool:
	return _entries.size() >= _max_length


func clear() -> void:
	_entries.clear()


## Appends [param order] behind existing orders (Shift-append). Returns false
## for an invalid order or a full queue; the existing queue is kept.
func append(order: Dictionary) -> bool:
	var normalized: Dictionary = normalize_order(order)
	if normalized.is_empty() or is_full():
		return false
	_entries.append(normalized)
	return true


## Replaces the entire queue with [param order] (normal non-Shift command).
## Invalid orders leave the queue unchanged.
func replace_with(order: Dictionary) -> bool:
	var normalized: Dictionary = normalize_order(order)
	if normalized.is_empty():
		return false
	_entries.clear()
	_entries.append(normalized)
	return true


## Inserts [param order] at the front (next order to execute). Fails when full.
func insert_at_front(order: Dictionary) -> bool:
	var normalized: Dictionary = normalize_order(order)
	if normalized.is_empty() or is_full():
		return false
	_entries.push_front(normalized)
	return true


## Unified shift semantics helper. Returns &"replaced", &"appended", &"full"
## or &"invalid". Invalid/full submissions never mutate the queue.
func submit_order(order: Dictionary, shift_append: bool = false) -> StringName:
	var normalized: Dictionary = normalize_order(order)
	if normalized.is_empty():
		return RESULT_INVALID
	if not shift_append:
		_entries.clear()
		_entries.append(normalized)
		return RESULT_REPLACED
	if is_full():
		return RESULT_FULL
	_entries.append(normalized)
	return RESULT_APPENDED


## Returns a defensive copy of the next order without removing it ({} if empty).
func peek() -> Dictionary:
	if _entries.is_empty():
		return {}
	return _entries[0].duplicate(true)


## Removes and returns the next order ({} if empty).
func pop_next() -> Dictionary:
	if _entries.is_empty():
		return {}
	return (_entries.pop_front() as Dictionary).duplicate(true)


## Removes the newest queued order (HUD cancel-last). False when empty.
func cancel_last() -> bool:
	if _entries.is_empty():
		return false
	_entries.pop_back()
	return true


## Removes the entry at [param index]. False when out of range.
func remove_at(index: int) -> bool:
	if index < 0 or index >= _entries.size():
		return false
	_entries.remove_at(index)
	return true


## Defensive copy of every queued order in execution order.
func get_entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: Dictionary in _entries:
		result.append(entry.duplicate(true))
	return result


func duplicate_queue() -> OrderQueue:
	var copy: OrderQueue = OrderQueue.new(_max_length)
	copy._entries = get_entries()
	return copy


## Returns a canonical order dictionary, or {} when [param raw] is invalid.
## Accepts an order already wrapped as `{"order": {...}}` from network payloads.
static func normalize_order(raw: Dictionary) -> Dictionary:
	var source: Dictionary = raw
	if raw.has("order") and typeof(raw["order"]) == TYPE_DICTIONARY and not raw.has("type"):
		source = raw["order"] as Dictionary
	var normalized: Dictionary = {}
	var raw_type: Variant = source.get("type", null)
	if not (raw_type is StringName or raw_type is String):
		return {}
	var type_name: StringName = StringName(str(raw_type).strip_edges())
	if not KNOWN_TYPES.has(type_name):
		return {}
	normalized["type"] = type_name
	if source.has("target_id"):
		var target_id: Variant = source["target_id"]
		var parsed_target: int = _as_int(target_id, 0)
		if parsed_target <= 0:
			return {}
		normalized["target_id"] = parsed_target
	if source.has("position"):
		var raw_position: Variant = source["position"]
		if not (raw_position is Vector3):
			return {}
		var position: Vector3 = raw_position as Vector3
		if not position.is_finite():
			return {}
		normalized["position"] = position
	if source.has("formation"):
		var raw_formation: Variant = source["formation"]
		if not (raw_formation is StringName or raw_formation is String):
			return {}
		var formation_text: String = str(raw_formation).strip_edges()
		if formation_text.is_empty() or formation_text.length() > MAX_FORMATION_LENGTH:
			return {}
		normalized["formation"] = StringName(formation_text)
	return normalized


## Serializes the queue (including [member _max_length]) to plain JSON-safe data.
func to_dict() -> Dictionary:
	var encoded_entries: Array[Dictionary] = []
	for entry: Dictionary in _entries:
		encoded_entries.append(encode_order(entry))
	return {"max_length": _max_length, "entries": encoded_entries}


## Encodes one canonical order with Vector3 positions as [x, y, z] arrays.
static func encode_order(order: Dictionary) -> Dictionary:
	var normalized: Dictionary = normalize_order(order)
	var encoded: Dictionary = {}
	if normalized.is_empty():
		return encoded
	encoded["type"] = String(normalized["type"] as StringName)
	if normalized.has("target_id"):
		encoded["target_id"] = int(normalized["target_id"])
	if normalized.has("position"):
		var position: Vector3 = normalized["position"] as Vector3
		encoded["position"] = [position.x, position.y, position.z]
	if normalized.has("formation"):
		encoded["formation"] = String(normalized["formation"] as StringName)
	return encoded


## Rebuilds a bounded queue from untrusted dictionary data. Invalid entries are
## skipped, overflow entries are dropped and malformed fields fall back safely.
static func from_dict(raw: Dictionary) -> OrderQueue:
	var max_length_value: int = _as_int(raw.get("max_length", DEFAULT_MAX_LENGTH), DEFAULT_MAX_LENGTH)
	var queue: OrderQueue = OrderQueue.new(max_length_value)
	var raw_entries: Variant = raw.get("entries", [])
	if not (raw_entries is Array):
		return queue
	for raw_entry: Variant in raw_entries as Array:
		if not (raw_entry is Dictionary):
			continue
		if queue.is_full():
			break
		var decoded: Dictionary = decode_order(raw_entry as Dictionary)
		queue.append(decoded)
	return queue


## Decodes one wire-format order dictionary back to canonical form ({} invalid).
static func decode_order(raw: Dictionary) -> Dictionary:
	var decoded: Dictionary = {}
	if raw.has("type"):
		decoded["type"] = raw["type"]
	if raw.has("target_id"):
		var target_id: Variant = raw["target_id"]
		if target_id is float and not is_equal_approx(target_id as float, roundf(target_id as float)):
			return {}
		decoded["target_id"] = _as_int(target_id, 0)
	if raw.has("position"):
		var raw_position: Variant = raw["position"]
		if raw_position is Vector3:
			decoded["position"] = raw_position
		elif raw_position is Array:
			var coords: Array = raw_position as Array
			if coords.size() != 3:
				return {}
			var values: Array[float] = []
			for coord: Variant in coords:
				if typeof(coord) != TYPE_INT and typeof(coord) != TYPE_FLOAT:
					return {}
				var number: float = float(coord)
				if not is_finite(number):
					return {}
				values.append(number)
			decoded["position"] = Vector3(values[0], values[1], values[2])
		else:
			return {}
	if raw.has("formation"):
		decoded["formation"] = raw["formation"]
	return normalize_order(decoded)


static func _as_int(value: Variant, fallback: int) -> int:
	if typeof(value) == TYPE_INT:
		return int(value)
	if typeof(value) == TYPE_FLOAT:
		var number: float = float(value)
		if is_finite(number) and is_equal_approx(number, roundf(number)):
			return int(roundf(number))
	return fallback
