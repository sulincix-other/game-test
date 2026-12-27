class_name SkirmishBridgeSanitizer
extends RefCounted
## Bounded payload sanitizers for the dedicated-server bridge: room summaries
## (up to 8 seats), host room-settings requests, skirmish command intents and
## reliable skirmish event batches. Every helper builds a whitelisted copy and
## returns {} / [] for malformed, oversized or non-finite input.

const MAX_PLAYER_SLOTS: int = 8
const MAX_ROOMS_PAYLOAD: int = 64
const MAX_DISPLAY_NAME_LENGTH: int = 24
const MAX_ROOM_ID_LENGTH: int = 32
const MAX_SETTINGS_KEYS: int = 16
const MAX_SETTINGS_TEXT: int = 32
const MAX_SLOTS_KEYS: int = 8
const MAX_SLOT_FIELDS: int = 8
const MAX_ENTITY_IDS: int = 64
const MAX_ID_TEXT: int = 64
const MAX_COMMAND_KEYS: int = 8
const MAX_COORD: float = 1024.0
const MAX_ID: int = 2147483647
const ACTION_FIELDS: Dictionary = {
	"move": ["entity_ids", "destination"],
	"stop": ["entity_ids"],
	"attack": ["unit_ids", "target_entity_id"],
	"gather": ["worker_ids", "node_entity_id"],
	"build": ["worker_ids", "building_id", "position"],
	"train": ["building_entity_id", "unit_id"],
	"research": ["tech_id"],
	"advance_age": [],
}


static func sanitize_room_list(rooms: Array) -> Array:
	var safe: Array = []
	var limit: int = mini(rooms.size(), MAX_ROOMS_PAYLOAD)
	for index: int in range(limit):
		var entry: Variant = rooms[index]
		if not (entry is Dictionary):
			continue
		safe.append(sanitize_room_summary(entry as Dictionary))
	return safe


static func sanitize_room_summary(source: Dictionary) -> Dictionary:
	var names: Array = []
	var raw_names: Variant = source.get("player_names", [])
	if raw_names is Array:
		for name_value: Variant in raw_names as Array:
			if names.size() >= MAX_PLAYER_SLOTS:
				break
			names.append(RoomRegistry.sanitize_text(str(name_value), MAX_DISPLAY_NAME_LENGTH, "Player"))
	var state_value: Variant = source.get("state", RoomRegistry.STATE_WAITING)
	var state_name: StringName = state_value if state_value is StringName else StringName(str(state_value))
	var mode_value: Variant = source.get("mode", RoomRegistry.MODE_DUEL)
	var mode_name: StringName = &"duel"
	if mode_value is StringName or mode_value is String:
		mode_name = StringName(String(mode_value))
	if mode_name != &"skirmish":
		mode_name = &"duel"
	var max_players: int = clampi(int(source.get("max_players", 2)), 1, MAX_PLAYER_SLOTS)
	return {
		"room_id": str(source.get("room_id", "")).substr(0, MAX_ROOM_ID_LENGTH),
		"name": RoomRegistry.sanitize_text(str(source.get("name", "Room")), 32, "Room"),
		"mode": mode_name,
		"state": state_name,
		"player_count": clampi(int(source.get("player_count", 0)), 0, max_players),
		"max_players": max_players,
		"player_names": names,
		"host_peer_id": maxi(int(source.get("host_peer_id", 0)), 0),
		"size_id": RoomRegistry.sanitize_text(str(source.get("size_id", "duel")), 16, "duel"),
		"created_order": int(source.get("created_order", 0)),
	}


## Wire gate for host room-settings requests; semantic validation stays in
## RoomRosterSupport.apply_settings(). Returns {} when shape/bounds are invalid.
static func sanitize_settings(raw: Dictionary) -> Dictionary:
	if raw.is_empty() or raw.size() > MAX_SETTINGS_KEYS:
		return {}
	var allowed: Array[String] = [
		"map_size", "size_id", "seed", "team_mode", "slots",
		"add_ai", "remove_ai", "cycle_team",
	]
	var out: Dictionary = {}
	for raw_key: Variant in raw.keys():
		if not (raw_key is String or raw_key is StringName):
			return {}
		var key: String = String(raw_key)
		if not allowed.has(key) or out.has(key):
			return {}
		out[key] = raw[raw_key]
	for key: String in ["map_size", "size_id", "team_mode"]:
		if out.has(key):
			var text: String = _bounded_text(out[key], MAX_SETTINGS_TEXT)
			if text.is_empty():
				return {}
			out[key] = text
	if out.has("seed"):
		if typeof(out["seed"]) != TYPE_INT:
			return {}
		var seed_value: int = int(out["seed"])
		if seed_value < 0 or seed_value > MatchRoster.MAX_SEED:
			return {}
	if out.has("add_ai") and typeof(out["add_ai"]) != TYPE_BOOL:
		return {}
	for key: String in ["remove_ai", "cycle_team"]:
		if out.has(key):
			var slot: int = _slot_number(out[key])
			if slot < 1 or slot > MAX_PLAYER_SLOTS:
				return {}
			out[key] = slot
	if out.has("slots"):
		var slots_safe: Variant = _sanitize_settings_slots(out["slots"])
		if slots_safe == null:
			return {}
		out["slots"] = slots_safe
	return out


static func _sanitize_settings_slots(raw: Variant) -> Variant:
	if not (raw is Dictionary):
		return null
	var source: Dictionary = raw as Dictionary
	if source.is_empty() or source.size() > MAX_SLOTS_KEYS:
		return null
	var out: Dictionary = {}
	var allowed: Array[String] = ["kind", "nation_id", "team_id", "cycle_team"]
	for raw_key: Variant in source.keys():
		var slot: int = _slot_number(raw_key)
		if slot < 1 or slot > MAX_PLAYER_SLOTS or out.has(slot):
			return null
		var entry_value: Variant = source[raw_key]
		if not (entry_value is Dictionary):
			return null
		var entry: Dictionary = entry_value as Dictionary
		if entry.is_empty() or entry.size() > MAX_SLOT_FIELDS:
			return null
		var safe_entry: Dictionary = {}
		for raw_field: Variant in entry.keys():
			if not (raw_field is String or raw_field is StringName):
				return null
			var field: String = String(raw_field)
			if not allowed.has(field) or safe_entry.has(field):
				return null
			safe_entry[field] = entry[raw_field]
		if safe_entry.has("kind"):
			var kind_text: String = _bounded_text(safe_entry["kind"], 16)
			if kind_text.is_empty():
				return null
			safe_entry["kind"] = kind_text
		if safe_entry.has("nation_id"):
			var nation_text: String = _bounded_text(safe_entry["nation_id"], MAX_SETTINGS_TEXT)
			if nation_text.is_empty():
				return null
			safe_entry["nation_id"] = nation_text
		if safe_entry.has("team_id"):
			var team_id: int = _int_in_range(safe_entry["team_id"], 1, 8)
			if team_id < 0:
				return null
			safe_entry["team_id"] = team_id
		if safe_entry.has("cycle_team") and typeof(safe_entry["cycle_team"]) != TYPE_BOOL:
			return null
		out[slot] = safe_entry
	return out


static func _slot_number(raw: Variant) -> int:
	if typeof(raw) == TYPE_INT:
		return int(raw)
	if raw is String or raw is StringName:
		var text: String = String(raw).strip_edges()
		if text.is_valid_int():
			return text.to_int()
	return -1


static func _bounded_text(raw: Variant, max_length: int) -> String:
	if not (raw is String or raw is StringName):
		return ""
	var text: String = String(raw).strip_edges()
	if text.is_empty() or text.length() > max_length:
		return ""
	for index: int in range(text.length()):
		var code: int = text.unicode_at(index)
		if code < 32 or code == 127:
			return ""
	return text


static func _int_in_range(raw: Variant, minimum: int, maximum: int) -> int:
	if typeof(raw) != TYPE_INT:
		return -1
	var value: int = int(raw)
	return value if value >= minimum and value <= maximum else -1


## Wire gate for skirmish command intents: builds a normalized copy or {}.
static func sanitize_command(raw: Dictionary) -> Dictionary:
	if raw.is_empty() or raw.size() > MAX_COMMAND_KEYS:
		return {}
	var fields: Dictionary = {}
	for raw_key: Variant in raw.keys():
		if not (raw_key is String or raw_key is StringName):
			return {}
		var key: String = String(raw_key)
		if fields.has(key):
			return {}
		fields[key] = raw[raw_key]
	var request_id: int = _int_in_range(fields.get("request_id", null), 1, MAX_ID)
	if request_id <= 0:
		return {}
	var action_text: String = _bounded_text(fields.get("action", null), 32).to_lower()
	if action_text.is_empty() or not ACTION_FIELDS.has(action_text):
		return {}
	var expected: Array = ACTION_FIELDS[action_text] as Array
	var allowed: Array = ["request_id", "action"]
	allowed.append_array(expected)
	for key: String in fields.keys():
		if not allowed.has(key):
			return {}
	var out: Dictionary = {"request_id": request_id, "action": StringName(action_text)}
	match action_text:
		"move":
			var ids: Variant = _ids_array(fields.get("entity_ids", null))
			if ids == null:
				return {}
			var destination: Variant = _bounded_vector(fields.get("destination", null))
			if destination == null:
				return {}
			out["entity_ids"] = ids
			out["destination"] = destination
		"stop":
			var stop_ids: Variant = _ids_array(fields.get("entity_ids", null))
			if stop_ids == null:
				return {}
			out["entity_ids"] = stop_ids
		"attack":
			var attack_ids: Variant = _ids_array(fields.get("unit_ids", null))
			var target_id: int = _int_in_range(fields.get("target_entity_id", null), 1, MAX_ID)
			if attack_ids == null or target_id <= 0:
				return {}
			out["unit_ids"] = attack_ids
			out["target_entity_id"] = target_id
		"gather":
			var gather_ids: Variant = _ids_array(fields.get("worker_ids", null))
			var node_id: int = _int_in_range(fields.get("node_entity_id", null), 1, MAX_ID)
			if gather_ids == null or node_id <= 0:
				return {}
			out["worker_ids"] = gather_ids
			out["node_entity_id"] = node_id
		"build":
			var build_ids: Variant = _ids_array(fields.get("worker_ids", null))
			var building_id: StringName = _clean_id(fields.get("building_id", null))
			var position: Variant = _bounded_vector(fields.get("position", null))
			if build_ids == null or String(building_id).is_empty() or position == null:
				return {}
			out["worker_ids"] = build_ids
			out["building_id"] = building_id
			out["position"] = position
		"train":
			var building_entity_id: int = _int_in_range(fields.get("building_entity_id", null), 1, MAX_ID)
			var unit_id: StringName = _clean_id(fields.get("unit_id", null))
			if building_entity_id <= 0 or String(unit_id).is_empty():
				return {}
			out["building_entity_id"] = building_entity_id
			out["unit_id"] = unit_id
		"research":
			var tech_id: StringName = _clean_id(fields.get("tech_id", null))
			if String(tech_id).is_empty():
				return {}
			out["tech_id"] = tech_id
		"advance_age":
			pass
	return out


static func _ids_array(raw: Variant) -> Variant:
	if not (raw is Array):
		return null
	var source: Array = raw as Array
	if source.is_empty() or source.size() > MAX_ENTITY_IDS:
		return null
	var ids: Array[int] = []
	for item: Variant in source:
		var entity_id: int = _int_in_range(item, 1, MAX_ID)
		if entity_id <= 0:
			return null
		ids.append(entity_id)
	return ids


static func _bounded_vector(raw: Variant) -> Variant:
	if not (raw is Vector3):
		return null
	var value: Vector3 = raw as Vector3
	if not value.is_finite():
		return null
	if absf(value.x) > MAX_COORD or absf(value.y) > MAX_COORD or absf(value.z) > MAX_COORD:
		return null
	return value


static func _clean_id(raw: Variant) -> StringName:
	if not (raw is String or raw is StringName):
		return &""
	var text: String = String(raw).strip_edges().to_lower()
	if text.is_empty() or text.length() > MAX_ID_TEXT:
		return &""
	for index: int in range(text.length()):
		var code: int = text.unicode_at(index)
		var ok: bool = (code >= 97 and code <= 122) or (code >= 48 and code <= 57) or code == 46 or code == 95 or code == 45
		if not ok:
			return &""
	return StringName(text)


## Sanitizes chat entries: non-dictionaries and malformed entries are skipped,
## duplicates by positive id dropped and the list capped at the ring size.
static func sanitize_chat_entries(entries: Array) -> Array:
	var safe: Array = []
	var seen: Dictionary = {}
	var limit: int = mini(entries.size(), ChatHistory.MAX_RAW_ENTRIES)
	for index: int in range(limit):
		var item: Variant = entries[index]
		if not (item is Dictionary):
			continue
		var entry: Dictionary = ChatPolicy.sanitize_entry(item as Dictionary)
		if entry.is_empty() or not ChatPolicy.is_valid_entry(entry):
			continue
		var entry_id: int = int(entry["id"])
		if entry_id > 0:
			if seen.has(entry_id):
				continue
			seen[entry_id] = true
		if safe.size() >= ChatPolicy.MAX_HISTORY_ENTRIES:
			break
		safe.append(entry)
	return safe


static func sanitize_chat_code(code: Variant) -> StringName:
	var raw: String = ""
	if code is StringName or code is String:
		raw = String(code).strip_edges().to_lower().substr(0, 32)
	var clean: String = ""
	for index: int in range(raw.length()):
		var value: int = raw.unicode_at(index)
		if (value >= 97 and value <= 122) or value == 95:
			clean += String.chr(value)
	return StringName(clean)


## Returns true for a non-empty sanitized batch (empty when nothing survives).
static func sanitize_events(events: Array) -> Array:
	var safe: Array = []
	var limit: int = mini(events.size(), SkirmishSnapshot.MAX_EVENTS_PER_PACKET * 2)
	for index: int in range(limit):
		if safe.size() >= SkirmishSnapshot.MAX_EVENTS_PER_PACKET:
			break
		var entry: Dictionary = SkirmishSnapshot.sanitize_event(events[index])
		if not entry.is_empty():
			safe.append(entry)
	return safe