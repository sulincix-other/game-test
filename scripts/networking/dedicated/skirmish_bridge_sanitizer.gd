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


static func sanitize_room_list(rooms: Array) -> Array:
	var safe: Array = []
	var limit: int = mini(rooms.size(), MAX_ROOMS_PAYLOAD)
	for index: int in range(limit):
		var entry: Variant = rooms[index]
		if not (entry is Dictionary):
			continue
		var summary: Dictionary = sanitize_room_summary(entry as Dictionary)
		if String(summary.get("room_id", "")).is_empty():
			continue
		safe.append(summary)
	return safe


static func sanitize_room_summary(source: Dictionary) -> Dictionary:
	var names: Array = []
	var raw_names: Variant = source.get("player_names", [])
	if raw_names is Array:
		for name_value: Variant in raw_names as Array:
			if names.size() >= MAX_PLAYER_SLOTS:
				break
			names.append(RoomRegistry.sanitize_text(_safe_text(name_value, "", "Player"), MAX_DISPLAY_NAME_LENGTH, "Player"))
	var state_name: StringName = _safe_state(source.get("state", RoomRegistry.STATE_WAITING))
	var max_players: int = clampi(_safe_int(source.get("max_players", 2), 2), 1, MAX_PLAYER_SLOTS)
	var room_id: String = _clean_room_id(source.get("room_id", ""))
	var raw_size: String = _safe_text(source.get("size_id", "duel"), "duel", "duel").strip_edges().to_lower()
	var size_id: String = raw_size if MapSizePreset.is_valid_size_id(StringName(raw_size)) else "duel"
	return {
		"room_id": room_id,
		"name": RoomRegistry.sanitize_text(_safe_text(source.get("name", "Room"), "Room", "Room"), 32, "Room"),
		"mode": RoomRegistry.MODE_SKIRMISH,
		"state": state_name,
		"player_count": clampi(_safe_int(source.get("player_count", 0), 0), 0, max_players),
		"max_players": max_players,
		"player_names": names,
		"host_peer_id": maxi(_safe_int(source.get("host_peer_id", 0), 0), 0),
		"size_id": size_id,
		"created_order": maxi(_safe_int(source.get("created_order", 0), 0), 0),
		"starting_age_id": RoomRegistry.sanitize_text(_safe_text(source.get("starting_age_id", "age.outpost"), "age.outpost", "age.outpost"), 32, "age.outpost"),
		"starting_resources_multiplier": float(GameSettings.normalize_starting_resources_multiplier(source.get("starting_resources_multiplier", 1.0))),
		"map_type_id": RoomRegistry.sanitize_text(_safe_text(source.get("map_type_id", "mainland"), "mainland", "mainland"), 32, "mainland"),
		"fog_of_war_enabled": bool(source.get("fog_of_war_enabled", false)),
		"heroes_enabled": bool(source.get("heroes_enabled", false)),
	}


## Wire gate for host room-settings requests; semantic validation stays in
## RoomRosterSupport.apply_settings(). Returns {} when shape/bounds are invalid.
static func sanitize_settings(raw: Dictionary) -> Dictionary:
	if raw.is_empty() or raw.size() > MAX_SETTINGS_KEYS:
		return {}
	var allowed: Array[String] = [
		"map_size", "size_id", "seed", "team_mode", "slots",
		"add_ai", "remove_ai", "cycle_team",
		"starting_age_id", "starting_resources_multiplier", "map_type_id",
		"fog_of_war_enabled", "fog_start_explored",
		"auto_attack_enabled", "heroes_enabled", "combat_morale_enabled",
		"territory_enabled", "territory_time_limit", "territory_score_target",
		"match_time_limit_seconds", "score_target",
	]
	var out: Dictionary = {}
	for raw_key: Variant in raw.keys():
		if not (raw_key is String or raw_key is StringName):
			return {}
		var key: String = String(raw_key)
		if not allowed.has(key) or out.has(key):
			return {}
		out[key] = raw[raw_key]
	for key: String in ["map_size", "size_id", "team_mode", "map_type_id"]:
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
	for key: String in ["fog_of_war_enabled", "fog_start_explored", "auto_attack_enabled", "heroes_enabled", "combat_morale_enabled", "territory_enabled"]:
		if out.has(key) and typeof(out[key]) != TYPE_BOOL:
			return {}
	if out.has("starting_age_id"):
		var age_text: String = _bounded_text(out["starting_age_id"], MAX_SETTINGS_TEXT)
		if age_text.is_empty():
			return {}
		out["starting_age_id"] = age_text
	if out.has("starting_resources_multiplier"):
		if not GameSettings.is_valid_starting_resources_multiplier(out["starting_resources_multiplier"]):
			return {}
		out["starting_resources_multiplier"] = GameSettings.normalize_starting_resources_multiplier(
			out["starting_resources_multiplier"]
		)
	# Compatibility time-limit keys accept finite numerics >= 0 (0 or legacy
	# positive limits); RoomRosterSupport coerces them to unlimited (0.0).
	for key: String in ["territory_time_limit", "match_time_limit_seconds"]:
		if out.has(key):
			if typeof(out[key]) != TYPE_INT and typeof(out[key]) != TYPE_FLOAT:
				return {}
			var limit_value: float = float(out[key])
			if not is_finite(limit_value) or limit_value < 0.0:
				return {}
	for key: String in ["territory_score_target", "score_target"]:
		if out.has(key):
			if typeof(out[key]) != TYPE_INT and typeof(out[key]) != TYPE_FLOAT:
				return {}
			var numeric: float = float(out[key])
			if not is_finite(numeric) or numeric <= 0.0:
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
		if safe_entry.has("team_id") and safe_entry.has("cycle_team"):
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
		if _is_unsafe_display_code(text.unicode_at(index)):
			return ""
	return text


static func _safe_text(raw: Variant, fallback: String, empty_fallback: String) -> String:
	if raw is String or raw is StringName:
		var text: String = String(raw)
		return text if not text.strip_edges().is_empty() else empty_fallback
	return fallback


static func _safe_int(raw: Variant, fallback: int) -> int:
	if typeof(raw) == TYPE_INT:
		return int(raw)
	if typeof(raw) == TYPE_FLOAT:
		var value: float = float(raw)
		if is_finite(value):
			return clampi(int(value), -2147483647, 2147483647)
	return fallback


static func _clean_room_id(raw: Variant) -> String:
	if not (raw is String or raw is StringName):
		return ""
	var text: String = String(raw)
	if text.is_empty() or text.length() > MAX_ROOM_ID_LENGTH:
		return ""
	for index: int in range(text.length()):
		var code: int = text.unicode_at(index)
		var is_lower: bool = code >= 97 and code <= 122
		var is_digit: bool = code >= 48 and code <= 57
		if not (is_lower or is_digit or code == 45 or code == 95):
			return ""
	return text


static func _safe_state(raw: Variant) -> StringName:
	if raw is StringName or raw is String:
		var state: StringName = StringName(String(raw))
		if [RoomRegistry.STATE_WAITING, RoomRegistry.STATE_IN_MATCH, RoomRegistry.STATE_FINISHED].has(state):
			return state
	return RoomRegistry.STATE_WAITING


static func _is_unsafe_display_code(code: int) -> bool:
	if code < 32 or code == 127 or (code >= 128 and code <= 159):
		return true
	if code >= 0x202A and code <= 0x202E:
		return true
	if code >= 0x2066 and code <= 0x2069:
		return true
	return code == 0x200E or code == 0x200F


static func _int_in_range(raw: Variant, minimum: int, maximum: int) -> int:
	if typeof(raw) != TYPE_INT:
		return -1
	var value: int = int(raw)
	return value if value >= minimum and value <= maximum else -1


## Wire gate for skirmish command intents: delegates to the shared strict
## [SkirmishCommandCodec] allowlist (every action) and returns {} when invalid.
static func sanitize_command(raw: Dictionary) -> Dictionary:
	return SkirmishCommandCodec.sanitize(raw)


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