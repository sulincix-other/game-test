class_name RoomRosterSupport
extends RefCounted
## Pure roster/lobby helpers used by [RoomRegistry] for skirmish rooms.
##
## Keeps MatchRoster slot state in sync with the registry's human player seats,
## validates host-only room settings atomically against MatchRoster bounds and
## adapts roster team ids for the chat relay. Holds no state of its own.

const ERROR_INVALID_SETTINGS: StringName = &"invalid_settings"
const ERROR_NOT_HOST: StringName = &"not_host"
const ERROR_ROOM_IN_MATCH: StringName = &"room_in_match"
const ERROR_SLOT_OCCUPIED: StringName = &"slot_occupied"
const ERROR_CAPACITY_EXCEEDED: StringName = &"capacity_exceeded"
const MAX_SETTINGS_KEYS: int = 32
const OPTION_DEFAULTS: Dictionary = {
	"starting_age_id": "age.outpost",
	"map_type_id": "mainland",
	"fog_of_war_enabled": false,
	"fog_start_explored": false,
	"auto_attack_enabled": false,
	"heroes_enabled": false,
	"combat_morale_enabled": false,
	"territory_enabled": false,
	"match_time_limit_seconds": 0.0,
	"score_target": 600.0,
}
const SETTING_BOOL_OPTIONS: Dictionary = {
	"fog_of_war_enabled": "fog_of_war_enabled",
	"fog_start_explored": "fog_start_explored",
	"auto_attack_enabled": "auto_attack_enabled",
	"heroes_enabled": "heroes_enabled",
	"combat_morale_enabled": "combat_morale_enabled",
	"territory_enabled": "territory_enabled",
}
const SETTING_NUMBER_OPTIONS: Dictionary = {
	"territory_time_limit": "match_time_limit_seconds",
	"territory_score_target": "score_target",
	"match_time_limit_seconds": "match_time_limit_seconds",
	"score_target": "score_target",
}
const OPTION_SETTING_KEYS: Array[String] = [
	"starting_age_id", "map_type_id", "fog_of_war_enabled", "fog_start_explored",
	"auto_attack_enabled", "heroes_enabled", "combat_morale_enabled",
	"territory_enabled", "territory_time_limit", "territory_score_target",
	"match_time_limit_seconds", "score_target",
]


## Effective room match options (defaults merged with host choices); keys match
## SkirmishWorld.configure(match_options). Matches are unlimited, so the time
## limit is always reported as the 0.0 sentinel even for legacy stored rooms.
static func public_match_options(room: Dictionary) -> Dictionary:
	var result: Dictionary = OPTION_DEFAULTS.duplicate(true)
	var stored: Variant = room.get("match_options", {})
	if stored is Dictionary:
		for raw_key: Variant in (stored as Dictionary).keys():
			var key: String = String(raw_key)
			if result.has(key):
				result[key] = (stored as Dictionary)[raw_key]
	result["match_time_limit_seconds"] = TerritoryVictoryRules.UNLIMITED_TIME_LIMIT
	return result


## Validates the match-option subset of a settings patch. Returns
## {ok: true, options: {world_key: value}} or {ok: false}.
static func sanitize_option_patch(fields: Dictionary) -> Dictionary:
	var options: Dictionary = {}
	for setting_key: String in OPTION_SETTING_KEYS:
		if not fields.has(setting_key):
			continue
		var raw: Variant = fields[setting_key]
		if setting_key == "map_type_id":
			if not (raw is String or raw is StringName):
				return {"ok": false}
			var archetype_id: StringName = StringName(String(raw).strip_edges().to_lower())
			if not MapArchetypeRegistry.is_valid_id(archetype_id):
				return {"ok": false}
			options["map_type_id"] = String(archetype_id)
			continue
		if setting_key == "starting_age_id":
			if not (raw is String or raw is StringName):
				return {"ok": false}
			var age_id: StringName = StringName(String(raw).strip_edges().to_lower())
			if SkirmishContentRegistry.get_age_definition(age_id) == null:
				return {"ok": false}
			options["starting_age_id"] = String(age_id)
			continue
		if SETTING_BOOL_OPTIONS.has(setting_key):
			if typeof(raw) != TYPE_BOOL:
				return {"ok": false}
			options[String(SETTING_BOOL_OPTIONS[setting_key])] = bool(raw)
			continue
		if SETTING_NUMBER_OPTIONS.has(setting_key):
			if typeof(raw) != TYPE_INT and typeof(raw) != TYPE_FLOAT:
				return {"ok": false}
			var numeric: float = float(raw)
			if not is_finite(numeric):
				return {"ok": false}
			var option_key: String = String(SETTING_NUMBER_OPTIONS[setting_key])
			if option_key == "match_time_limit_seconds":
				# Compatibility keys territory_time_limit / match_time_limit_seconds
				# accept 0 or legacy positive limits and are always coerced to the
				# unlimited 0.0 sentinel; negative values stay invalid.
				if numeric < 0.0:
					return {"ok": false}
				options[option_key] = TerritoryVictoryRules.sanitize_time_limit(numeric)
			else:
				options[option_key] = TerritoryVictoryRules.sanitize_score_target(numeric)
	return {"ok": true, "options": options}


static func make_slot(kind: StringName) -> Dictionary:
	return {
		"kind": kind, "peer_id": 0, "name": "", "nation_id": &"",
		"team_id": 1, "ready": false,
	}


## Default lobby roster: human host in slot 1 + one open slot (duel size).
static func create_initial_roster(host_peer_id: int, host_name: String) -> MatchRoster:
	return MatchRoster.create_lobby(host_peer_id, host_name, MapSizePreset.ID_DUEL)


## Fills [param slot] with a human seat (join/resume). Returns false if invalid.
static func place_human(room: Dictionary, slot: int, peer_id: int, display_name: String) -> bool:
	var roster: MatchRoster = room.get("roster", null) as MatchRoster
	if roster == null or slot < 1 or slot > roster.get_capacity() or peer_id <= 0:
		return false
	var index: int = slot - 1
	var current: Dictionary = roster.slots[index]
	var team_id: int = int(current.get("team_id", 1))
	var nation_id: StringName = current.get("nation_id", &"") as StringName
	var name_clean: String = display_name.strip_edges().substr(0, MatchRoster.MAX_NAME_LENGTH)
	roster.slots[index] = {
		"kind": MatchRoster.KIND_HUMAN, "peer_id": peer_id, "name": name_clean,
		"nation_id": nation_id, "team_id": team_id, "ready": false,
	}
	roster.set_slot_team(slot, team_id)
	roster.apply_team_mode(roster.team_mode)
	return true


## Releases a seat back to open (or closed beyond capacity); clears readiness.
static func release_slot(room: Dictionary, slot: int) -> void:
	var roster: MatchRoster = room.get("roster", null) as MatchRoster
	if roster == null or slot < 1 or slot > MatchRoster.MAX_SLOTS:
		return
	var kind: StringName = MatchRoster.KIND_OPEN if slot <= roster.get_capacity() else MatchRoster.KIND_CLOSED
	roster.slots[slot - 1] = make_slot(kind)
	roster.apply_team_mode(roster.team_mode)


## Converts a disconnected human's roster seat into an AI seat, preserving
## team and nation. Slot 1 bypasses MatchRoster's host-human guard.
static func takeover_slot(room: Dictionary, slot: int, ai_name: String) -> void:
	var roster: MatchRoster = room.get("roster", null) as MatchRoster
	if roster == null or slot < 1 or slot > roster.get_capacity():
		return
	var index: int = slot - 1
	var current: Dictionary = roster.slots[index]
	var team_id: int = int(current.get("team_id", 1))
	var nation_id: StringName = current.get("nation_id", &"") as StringName
	roster.slots[index] = {
		"kind": MatchRoster.KIND_AI, "peer_id": 0, "name": ai_name.substr(0, MatchRoster.MAX_NAME_LENGTH),
		"nation_id": nation_id, "team_id": team_id, "ready": false,
	}
	roster.apply_team_mode(roster.team_mode)
	roster.set_slot_team(slot, team_id)


## Mirrors room["players"] human/takeover seats into roster kinds/names/peers
## and releases human roster slots whose player left.
static func sync_from_players(room: Dictionary) -> void:
	var roster: MatchRoster = room.get("roster", null) as MatchRoster
	if roster == null:
		return
	var by_slot: Dictionary = {}
	for entry: Variant in room.get("players", []) as Array:
		var player: Dictionary = entry as Dictionary
		by_slot[int(player.get("slot", 0))] = player
	for index: int in range(MatchRoster.MAX_SLOTS):
		var slot_number: int = index + 1
		var slot: Dictionary = roster.slots[index]
		var kind: StringName = slot["kind"] as StringName
		var player: Dictionary = by_slot.get(slot_number, {}) as Dictionary
		if player.is_empty():
			if (kind == MatchRoster.KIND_HUMAN or kind == MatchRoster.KIND_AI) and index < roster.get_capacity():
				if kind == MatchRoster.KIND_HUMAN:
					roster.slots[index] = make_slot(MatchRoster.KIND_OPEN)
			continue
		if bool(player.get("is_ai", false)):
			var takeover_name: String = String(player.get("name", "")).substr(0, MatchRoster.MAX_NAME_LENGTH)
			if kind != MatchRoster.KIND_AI or String(slot["name"]) != takeover_name:
				takeover_slot(room, slot_number, takeover_name)
			continue
		if index >= roster.get_capacity():
			continue
		slot["kind"] = MatchRoster.KIND_HUMAN
		slot["peer_id"] = int(player.get("peer_id", 0))
		slot["name"] = String(player.get("name", "")).substr(0, MatchRoster.MAX_NAME_LENGTH)
		slot["ready"] = bool(player.get("ready", false))


## Public room-state roster dict (MatchRoster.to_dict shape) with takeover AI
## seats reflected; chat-only overrides are never included.
static func public_roster_dict(room: Dictionary) -> Dictionary:
	sync_from_players(room)
	var roster: MatchRoster = room.get("roster", null) as MatchRoster
	if roster == null:
		return {}
	return roster.to_dict()


## Rebinds an existing human roster slot to a resumed peer id/name.
static func set_slot_identity(room: Dictionary, slot: int, peer_id: int, display_name: String) -> void:
	var roster: MatchRoster = room.get("roster", null) as MatchRoster
	if roster == null or slot < 1 or slot > roster.get_capacity():
		return
	var index: int = slot - 1
	var slot_data: Dictionary = roster.slots[index]
	slot_data["kind"] = MatchRoster.KIND_HUMAN
	slot_data["peer_id"] = peer_id
	slot_data["name"] = display_name.strip_edges().substr(0, MatchRoster.MAX_NAME_LENGTH)
	slot_data["ready"] = false


static func set_ready(room: Dictionary, slot: int, ready: bool) -> void:
	var roster: MatchRoster = room.get("roster", null) as MatchRoster
	if roster == null or slot < 1 or slot > MatchRoster.MAX_SLOTS:
		return
	if slot <= roster.get_capacity():
		roster.slots[slot - 1]["ready"] = ready


static func clear_ready(room: Dictionary) -> void:
	var roster: MatchRoster = room.get("roster", null) as MatchRoster
	if roster == null:
		return
	for index: int in range(MatchRoster.MAX_SLOTS):
		roster.slots[index]["ready"] = false


## True when the roster needs SkirmishRoomSimulation instead of the duel sim:
## AI slots, more than two active players, or team play.
static func needs_skirmish(roster: MatchRoster) -> bool:
	if roster == null:
		return false
	if roster.get_ai_count() > 0 or roster.get_player_count() > 2:
		return true
	if roster.team_mode != MatchRoster.TEAM_MODE_AUTO and roster.team_mode != MatchRoster.TEAM_MODE_FFA:
		return true
	var counts: Dictionary = {}
	for player_id: int in roster.get_active_player_ids():
		var team_id: int = roster.get_team_id(player_id)
		counts[team_id] = int(counts.get(team_id, 0)) + 1
		if int(counts[team_id]) >= 2:
			return true
	return false


## Roster structure is startable ignoring readiness (direct start_match path).
static func is_startable(room: Dictionary) -> bool:
	var roster: MatchRoster = room.get("roster", null) as MatchRoster
	if roster == null:
		return false
	sync_from_players(room)
	if not roster.validate().is_empty():
		return false
	var capacity: int = roster.get_capacity()
	for index: int in range(capacity, MatchRoster.MAX_SLOTS):
		if (roster.slots[index]["kind"] as StringName) != MatchRoster.KIND_CLOSED:
			return false
	for index: int in range(capacity):
		if (roster.slots[index]["kind"] as StringName) == MatchRoster.KIND_OPEN:
			return false
	if roster.get_human_count() < 1 or roster.get_player_count() < MatchRoster.MIN_PLAYERS:
		return false
	for entry: Variant in room.get("players", []) as Array:
		var player: Dictionary = entry as Dictionary
		if bool(player.get("is_ai", false)):
			continue
		if not bool(player.get("connected", false)):
			return false
	return true


## Strict start validation: structure + all humans ready (set_ready path).
static func is_ready_to_start(room: Dictionary) -> bool:
	if not is_startable(room):
		return false
	var roster: MatchRoster = room.get("roster", null) as MatchRoster
	for entry: Variant in room.get("players", []) as Array:
		var player: Dictionary = entry as Dictionary
		if bool(player.get("is_ai", false)):
			continue
		if not bool(player.get("ready", false)):
			return false
	return roster != null and roster.validate_for_start().is_empty()


## Team id for a seat: legacy chat override first, then roster slot team_id.
static func team_for_slot(room: Dictionary, slot: int) -> int:
	if slot <= 0:
		return 0
	var override_value: Variant = room.get("chat_roster", null)
	if override_value is Dictionary:
		var override: Dictionary = override_value as Dictionary
		for raw_map: Variant in [override.get("team_by_slot", null), override.get("teams", null)]:
			if not (raw_map is Dictionary):
				continue
			var team_map: Dictionary = raw_map as Dictionary
			for key: Variant in [slot, String.num_int64(slot), str(slot)]:
				if team_map.has(key):
					var value: Variant = team_map[key]
					if value is int or value is float:
						return maxi(int(value), 0)
	var roster: MatchRoster = room.get("roster", null) as MatchRoster
	if roster == null:
		return 0
	return roster.get_team_id(slot)


static func has_legacy_chat_roster(room: Dictionary) -> bool:
	if not (room.get("chat_roster", null) is Dictionary):
		return false
	var override: Dictionary = room.get("chat_roster", {}) as Dictionary
	for raw_map: Variant in [override.get("team_by_slot", null), override.get("teams", null)]:
		if raw_map is Dictionary and not (raw_map as Dictionary).is_empty():
			return true
	return false


## Team room for chat/result wording: legacy override or a shared team.
static func is_team_room(room: Dictionary) -> bool:
	if has_legacy_chat_roster(room):
		return true
	var roster: MatchRoster = room.get("roster", null) as MatchRoster
	if roster == null:
		return false
	var counts: Dictionary = {}
	for player_id: int in roster.get_active_player_ids():
		var team_id: int = roster.get_team_id(player_id)
		if team_id <= 0:
			continue
		counts[team_id] = int(counts.get(team_id, 0)) + 1
		if int(counts[team_id]) >= 2:
			return true
	return false


## True when [param peer_id]'s team has at least two active members.
static func has_team_ally(room: Dictionary, peer_id: int, slot: int) -> bool:
	if slot <= 0 or peer_id <= 0:
		return false
	var team_id: int = team_for_slot(room, slot)
	if team_id <= 0:
		return false
	if has_legacy_chat_roster(room):
		var members: int = 0
		for entry: Variant in room.get("players", []) as Array:
			var player: Dictionary = entry as Dictionary
			if not bool(player.get("connected", false)) and not bool(player.get("is_ai", false)):
				continue
			if team_for_slot(room, int(player.get("slot", 0))) == team_id:
				members += 1
		return members >= 2
	var roster: MatchRoster = room.get("roster", null) as MatchRoster
	if roster == null:
		return false
	return roster.get_team_members(team_id).size() >= 2


## Public lobby-list summary for one room: roster names/count/size, derived
## mode (duel vs skirmish) and host peer. Never includes tokens or chat data.
static func build_summary(room: Dictionary) -> Dictionary:
	var players: Array = room.get("players", []) as Array
	var roster: MatchRoster = room.get("roster", null) as MatchRoster
	var player_names: Array = []
	var player_count: int = players.size()
	var by_slot: Dictionary = {}
	for player_entry: Variant in players:
		var player: Dictionary = player_entry as Dictionary
		by_slot[int(player.get("slot", 0))] = String(player.get("name", ""))
	if roster != null:
		sync_from_players(room)
		player_count = roster.get_player_count()
		for player_id: int in roster.get_active_player_ids():
			if by_slot.has(player_id):
				player_names.append(String(by_slot[player_id]))
			else:
				player_names.append(roster.get_player_name(player_id))
	else:
		for player_entry: Variant in players:
			player_names.append(String((player_entry as Dictionary)["name"]))
	var options: Dictionary = public_match_options(room)
	return {
		"room_id": String(room.get("room_id", "")),
		"name": String(room.get("name", "")),
		"mode": &"skirmish" if needs_skirmish(roster) else &"duel",
		"state": room.get("state", &"waiting") as StringName,
		"player_count": player_count,
		"max_players": roster.get_capacity() if roster != null else int(room.get("max_players", 2)),
		"player_names": player_names,
		"host_peer_id": int(room.get("host_peer_id", room.get("owner_peer_id", 0))),
		"size_id": String(roster.size_id) if roster != null else "duel",
		"created_order": int(room.get("created_order", 0)),
		"starting_age_id": String(options.get("starting_age_id", "age.outpost")),
		"map_type_id": String(options.get("map_type_id", "mainland")),
		"fog_of_war_enabled": bool(options.get("fog_of_war_enabled", false)),
		"heroes_enabled": bool(options.get("heroes_enabled", false)),
	}


static func _fail(code: StringName) -> Dictionary:
	return {"ok": false, "error": code}


static func _norm_text_name(raw: Variant) -> StringName:
	if not (raw is String or raw is StringName):
		return &""
	return StringName(String(raw).strip_edges().to_lower())


static func _read_int_strict(raw: Variant, minimum: int, maximum: int) -> int:
	if typeof(raw) != TYPE_INT:
		return -1
	var value: int = int(raw)
	return value if value >= minimum and value <= maximum else -1


static func _slot_index(raw_key: Variant) -> int:
	if typeof(raw_key) == TYPE_INT:
		return int(raw_key)
	if raw_key is String or raw_key is StringName:
		var text: String = String(raw_key).strip_edges()
		if text.is_valid_int():
			return text.to_int()
	return -1


## Validates and atomically applies a host room settings request to the room's
## roster. Rejects unknown keys/values without partially mutating the room.
static func apply_settings(room: Dictionary, max_players_cap: int, settings: Dictionary) -> Dictionary:
	if room.is_empty():
		return _fail(ERROR_INVALID_SETTINGS)
	if room.get("state", &"") == &"in_match":
		return _fail(ERROR_ROOM_IN_MATCH)
	var roster: MatchRoster = room.get("roster", null) as MatchRoster
	if roster == null or settings.is_empty() or settings.size() > MAX_SETTINGS_KEYS:
		return _fail(ERROR_INVALID_SETTINGS)
	var cap: int = clampi(max_players_cap, MatchRoster.MIN_PLAYERS, MatchRoster.MAX_SLOTS)
	var candidate: MatchRoster = roster.duplicate_roster()
	var fields: Dictionary = {}
	for raw_key: Variant in settings.keys():
		if not (raw_key is String or raw_key is StringName):
			return _fail(ERROR_INVALID_SETTINGS)
		var key: String = String(raw_key)
		if fields.has(key):
			return _fail(ERROR_INVALID_SETTINGS)
		fields[key] = settings[raw_key]
	var allowed_keys: Array[String] = [
		"map_size", "size_id", "seed", "team_mode", "slots",
		"add_ai", "remove_ai", "cycle_team",
	]
	allowed_keys.append_array(OPTION_SETTING_KEYS)
	for key: String in fields.keys():
		if not allowed_keys.has(key):
			return _fail(ERROR_INVALID_SETTINGS)
	var option_patch: Dictionary = sanitize_option_patch(fields)
	if not bool(option_patch.get("ok", false)):
		return _fail(ERROR_INVALID_SETTINGS)
	var size_value: Variant = fields.get("map_size", fields.get("size_id", null))
	if size_value != null:
		var size_id: StringName = _norm_text_name(size_value)
		if not MapSizePreset.is_valid_size_id(size_id):
			return _fail(ERROR_INVALID_SETTINGS)
		var new_capacity: int = MapSizePreset.get_capacity(size_id)
		if new_capacity > cap:
			return _fail(ERROR_CAPACITY_EXCEEDED)
		for entry: Variant in room.get("players", []) as Array:
			var player: Dictionary = entry as Dictionary
			if not bool(player.get("is_ai", false)) and int(player.get("slot", 0)) > new_capacity:
				return _fail(ERROR_SLOT_OCCUPIED)
		var old_capacity: int = candidate.get_capacity()
		if not candidate.set_map_size(size_id):
			return _fail(ERROR_INVALID_SETTINGS)
		for index: int in range(old_capacity, new_capacity):
			if (candidate.slots[index]["kind"] as StringName) == MatchRoster.KIND_CLOSED:
				candidate.slots[index] = make_slot(MatchRoster.KIND_OPEN)
		candidate.apply_team_mode(candidate.team_mode)
	if fields.has("seed"):
		var seed_value: int = _read_int_strict(fields["seed"], 0, MatchRoster.MAX_SEED)
		if seed_value < 0:
			return _fail(ERROR_INVALID_SETTINGS)
		candidate.set_seed(seed_value)
	if fields.has("team_mode"):
		var mode: StringName = _norm_text_name(fields["team_mode"])
		if not MatchRoster.TEAM_MODES.has(mode):
			return _fail(ERROR_INVALID_SETTINGS)
		candidate.apply_team_mode(mode)
	var team_requests: Dictionary = {}
	if fields.has("slots"):
		var slots_result: Dictionary = _apply_slot_settings(candidate, fields["slots"])
		if not bool(slots_result.get("ok", false)):
			return slots_result
		team_requests = slots_result.get("team_requests", {}) as Dictionary
	if fields.has("add_ai"):
		if typeof(fields["add_ai"]) != TYPE_BOOL:
			return _fail(ERROR_INVALID_SETTINGS)
		if bool(fields["add_ai"]):
			if candidate.add_ai_slot() <= 0:
				return _fail(ERROR_INVALID_SETTINGS)
	if fields.has("remove_ai"):
		var remove_slot: int = _slot_index(fields["remove_ai"])
		if remove_slot < 1 or remove_slot > MatchRoster.MAX_SLOTS or not candidate.remove_ai_slot(remove_slot):
			return _fail(ERROR_INVALID_SETTINGS)
	# Explicit per-slot team choices are applied after every structural change
	# (kind/add_ai/remove_ai re-derive teams) so a combined request is honored.
	for raw_team_slot: Variant in team_requests.keys():
		var team_request: Dictionary = team_requests[raw_team_slot] as Dictionary
		var team_slot: int = int(raw_team_slot)
		if team_request.has("team_id"):
			var team_id: int = int(team_request["team_id"])
			if not candidate.set_slot_team(team_slot, team_id):
				return _fail(ERROR_INVALID_SETTINGS)
		elif candidate.cycle_slot_team(team_slot) <= 0:
			return _fail(ERROR_INVALID_SETTINGS)
	if fields.has("cycle_team"):
		var cycle_slot: int = _slot_index(fields["cycle_team"])
		if cycle_slot < 1 or cycle_slot > MatchRoster.MAX_SLOTS or candidate.cycle_slot_team(cycle_slot) <= 0:
			return _fail(ERROR_INVALID_SETTINGS)
	room["roster"] = candidate
	room["max_players"] = candidate.get_capacity()
	var merged_options: Dictionary = public_match_options(room)
	var patch: Dictionary = option_patch.get("options", {}) as Dictionary
	for raw_option: Variant in patch.keys():
		merged_options[String(raw_option)] = patch[raw_option]
	room["match_options"] = merged_options
	sync_from_players(room)
	return {"ok": true, "error": &""}


static func _apply_slot_settings(candidate: MatchRoster, raw_slots: Variant) -> Dictionary:
	if not (raw_slots is Dictionary) or (raw_slots as Dictionary).is_empty():
		return _fail(ERROR_INVALID_SETTINGS)
	var slot_requests: Dictionary = raw_slots as Dictionary
	if slot_requests.size() > MatchRoster.MAX_SLOTS:
		return _fail(ERROR_INVALID_SETTINGS)
	var pending_teams: Dictionary = {}
	for raw_key: Variant in slot_requests.keys():
		var slot: int = _slot_index(raw_key)
		if slot < 1 or slot > candidate.get_capacity():
			return _fail(ERROR_INVALID_SETTINGS)
		var request_value: Variant = slot_requests[raw_key]
		if not (request_value is Dictionary):
			return _fail(ERROR_INVALID_SETTINGS)
		var request: Dictionary = request_value as Dictionary
		if request.is_empty() or request.size() > 4:
			return _fail(ERROR_INVALID_SETTINGS)
		var current_kind: StringName = candidate.get_slot_kind(slot)
		if request.has("kind"):
			var raw_kind: Variant = request["kind"]
			if not (raw_kind is String or raw_kind is StringName):
				return _fail(ERROR_INVALID_SETTINGS)
			var kind: StringName = _norm_text_name(raw_kind)
			if not MatchRoster.VALID_KINDS.has(kind) or kind == MatchRoster.KIND_HUMAN:
				return _fail(ERROR_INVALID_SETTINGS)
			if kind != current_kind:
				if current_kind == MatchRoster.KIND_HUMAN:
					return _fail(ERROR_SLOT_OCCUPIED)
				if not candidate.set_player_kind(slot, kind):
					return _fail(ERROR_INVALID_SETTINGS)
		if request.has("nation_id"):
			var nation: StringName = NationRegistry.normalize_choice(request["nation_id"])
			if nation == &"" or not candidate.set_slot_nation(slot, nation):
				return _fail(ERROR_INVALID_SETTINGS)
		if request.has("team_id") and request.has("cycle_team"):
			return _fail(ERROR_INVALID_SETTINGS)
		if request.has("team_id"):
			var team_id: int = _read_int_strict(request["team_id"], MatchRoster.MIN_TEAM_ID, MatchRoster.MAX_TEAM_ID)
			if team_id < 0:
				return _fail(ERROR_INVALID_SETTINGS)
			pending_teams[slot] = request
		if request.has("cycle_team"):
			if typeof(request["cycle_team"]) != TYPE_BOOL or not bool(request["cycle_team"]):
				return _fail(ERROR_INVALID_SETTINGS)
			pending_teams[slot] = request
		for raw_field: Variant in request.keys():
			var field: String = String(raw_field)
			if not ["kind", "nation_id", "team_id", "cycle_team"].has(field):
				return _fail(ERROR_INVALID_SETTINGS)
	return {"ok": true, "error": &"", "team_requests": pending_teams}

## Human-readable lobby/registry rejection text for [param code].
static func registry_error_message(code: StringName) -> String:
	match code:
		RoomRegistry.ERROR_ALREADY_IN_ROOM:
			return "You are already in a room."
		RoomRegistry.ERROR_MAX_ROOMS:
			return "Server is full - too many rooms."
		RoomRegistry.ERROR_INVALID_NAME:
			return "Invalid room name."
		RoomRegistry.ERROR_INVALID_PEER:
			return "Invalid player."
		RoomRegistry.ERROR_NOT_FOUND:
			return "Room not found."
		RoomRegistry.ERROR_FULL:
			return "Room is full."
		RoomRegistry.ERROR_ROOM_IN_MATCH:
			return "Room is already in a match."
		RoomRegistry.ERROR_NOT_IN_ROOM:
			return "You are not in a room."
		RoomRegistry.ERROR_NOT_IN_MATCH, RoomRegistry.ERROR_NOT_READY:
			return "Match is not running."
		RoomRegistry.ERROR_NOT_HOST:
			return "Only the room host can change settings."
		RoomRegistry.ERROR_INVALID_SETTINGS:
			return "Invalid room settings."
		RoomRegistry.ERROR_CAPACITY_EXCEEDED:
			return "Map size exceeds the server player limit."
		RoomRegistry.ERROR_SLOT_OCCUPIED:
			return "A human seat occupies that slot."
		RoomRegistry.ERROR_INVALID_TARGET:
			return "That player cannot be selected for this action."
		RoomRegistry.ERROR_CANNOT_KICK_SELF:
			return "You cannot remove yourself from the room."
		RoomRegistry.ERROR_INVALID_STATE:
			return "That action is not available in the current room state."
		&"rate_limited":
			return "Too many requests - slow down."
		&"invalid_payload":
			return "Invalid request."
	return "Request rejected."


## Result chat line for a finished/forfeited match (duel names or team win).
static func match_result_chat_text(registry: RoomRegistry, room_id: String, winner_slot: int) -> String:
	var team_room: bool = registry.is_team_room(room_id)
	if winner_slot <= 0:
		return "The match ended in a draw." if team_room else "The duel ended in a draw."
	if team_room:
		return "Team %d wins the match." % registry.get_slot_team_id(room_id, winner_slot)
	var winner_name: String = ""
	var room: Dictionary = registry.get_room_state(room_id)
	for entry: Variant in room.get("players", []) as Array:
		var player: Dictionary = entry as Dictionary
		if int(player.get("slot", 0)) == winner_slot:
			winner_name = String(player.get("name", ""))
			break
	if ReconnectPolicy.is_ai_name(winner_name):
		var base_name: String = winner_name.substr(ReconnectPolicy.AI_NAME_PREFIX.length()).strip_edges()
		return "AI (%s) wins the duel." % base_name
	if winner_name.is_empty():
		winner_name = "Player"
	return "%s wins the duel." % winner_name
