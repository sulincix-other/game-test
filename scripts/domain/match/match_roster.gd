class_name MatchRoster
extends RefCounted
## Serializable lobby / skirmish roster shared by offline setup, lobby UI,
## room registry, dedicated server and world. Fixed 8 slots; player id = slot
## index + 1. Active slots (human/ai) within the map size capacity are players.

const MAX_SLOTS: int = 8
const MIN_PLAYERS: int = 2
const KIND_HUMAN: StringName = &"human"
const KIND_AI: StringName = &"ai"
const KIND_OPEN: StringName = &"open"
const KIND_CLOSED: StringName = &"closed"
const VALID_KINDS: Array[StringName] = [KIND_HUMAN, KIND_AI, KIND_OPEN, KIND_CLOSED]
const TEAM_MODE_AUTO: StringName = &"auto"
const TEAM_MODE_FFA: StringName = &"ffa"
const TEAM_MODE_TWO: StringName = &"two_teams"
const TEAM_MODE_THREE: StringName = &"three_teams"
const TEAM_MODE_FOUR: StringName = &"four_teams"
const TEAM_MODES: Array[StringName] = [
	TEAM_MODE_AUTO, TEAM_MODE_FFA, TEAM_MODE_TWO, TEAM_MODE_THREE, TEAM_MODE_FOUR,
]
const SELECTABLE_TEAM_MODES: Array[StringName] = [
	TEAM_MODE_FFA, TEAM_MODE_TWO, TEAM_MODE_THREE, TEAM_MODE_FOUR,
]
const MAX_SEED: int = 2147483647
const MAX_NAME_LENGTH: int = 32
const MIN_TEAM_ID: int = 1
const MAX_TEAM_ID: int = 8

var size_id: StringName = &"duel"
var seed: int = 0
var team_mode: StringName = &"auto"
var slots: Array[Dictionary] = []
## Offline spectator roster: every active seat is AI, slot 1 included, and no
## human peer is required. Online lobbies always keep this false.
var all_ai_mode: bool = false


func _init() -> void:
	slots = _empty_slots()


static func _empty_slots() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for _index: int in range(MAX_SLOTS):
		result.append(_closed_slot())
	return result


static func _closed_slot() -> Dictionary:
	return {"kind": KIND_CLOSED, "peer_id": 0, "name": "", "nation_id": &"", "team_id": 1, "ready": false}


static func _open_slot() -> Dictionary:
	return {"kind": KIND_OPEN, "peer_id": 0, "name": "", "nation_id": &"", "team_id": 1, "ready": false}


static func _ai_slot() -> Dictionary:
	return {"kind": KIND_AI, "peer_id": 0, "name": "", "nation_id": &"", "team_id": 1, "ready": false}


static func _human_slot(peer_id: int, display_name: String) -> Dictionary:
	return {
		"kind": KIND_HUMAN, "peer_id": peer_id, "name": _sanitize_name(display_name),
		"nation_id": &"", "team_id": 1, "ready": false,
	}


## Offline skirmish roster: player 1 human (local peer 1) + AI slots 2..N.
static func create_default(
	player_count: int = 2, map_size_id: StringName = &"duel", seed: int = 0, team_mode: StringName = &"ffa"
) -> MatchRoster:
	var roster := MatchRoster.new()
	roster.size_id = MapSizePreset.normalize(map_size_id)
	roster.seed = clampi(seed, 0, MAX_SEED)
	var capacity: int = roster.get_capacity()
	var count: int = clampi(player_count, MIN_PLAYERS, capacity)
	roster.slots = _empty_slots()
	roster.slots[0] = _human_slot(1, "")
	for index: int in range(1, count):
		roster.slots[index] = _ai_slot()
	roster.apply_team_mode(team_mode if TEAM_MODES.has(team_mode) else TEAM_MODE_FFA)
	return roster


## Offline spectator roster: player_count AI slots (seat 1 included), no human.
static func create_ai_spectator(
	player_count: int = 2, map_size_id: StringName = &"duel", seed: int = 0, team_mode: StringName = &"ffa"
) -> MatchRoster:
	var roster := MatchRoster.new()
	roster.size_id = MapSizePreset.normalize(map_size_id)
	roster.seed = clampi(seed, 0, MAX_SEED)
	roster.all_ai_mode = true
	var capacity: int = roster.get_capacity()
	var count: int = clampi(player_count, MIN_PLAYERS, capacity)
	roster.slots = _empty_slots()
	for index: int in range(count):
		roster.slots[index] = _ai_slot()
	roster.apply_team_mode(team_mode if TEAM_MODES.has(team_mode) else TEAM_MODE_FFA)
	return roster


## Multiplayer lobby roster: slot 1 human host, open slots up to capacity.
static func create_lobby(
	host_peer_id: int, host_name: String, map_size_id: StringName = &"duel"
) -> MatchRoster:
	var roster := MatchRoster.new()
	roster.size_id = MapSizePreset.normalize(map_size_id)
	var capacity: int = roster.get_capacity()
	roster.slots = _empty_slots()
	roster.slots[0] = _human_slot(maxi(host_peer_id, 1), host_name)
	for index: int in range(1, capacity):
		roster.slots[index] = _open_slot()
	roster.apply_team_mode(TEAM_MODE_AUTO)
	return roster


static func from_dict(raw: Dictionary) -> MatchRoster:
	var roster := MatchRoster.new()
	roster.size_id = MapSizePreset.normalize(_to_string_name(raw.get("size_id", &"duel")))
	roster.seed = clampi(_to_int(raw.get("seed", 0)), 0, MAX_SEED)
	roster.all_ai_mode = _to_bool(raw.get("all_ai_mode", false))
	var mode: StringName = _to_string_name(raw.get("team_mode", &"auto"))
	roster.team_mode = mode if TEAM_MODES.has(mode) else TEAM_MODE_AUTO
	var capacity: int = roster.get_capacity()
	var raw_slots: Variant = raw.get("slots", [])
	var used_peers: Dictionary = {}
	if raw_slots is Array:
		var list: Array = raw_slots as Array
		for index: int in range(mini(list.size(), MAX_SLOTS)):
			var entry: Variant = list[index]
			if not (entry is Dictionary):
				continue
			roster.slots[index] = _sanitize_slot(entry as Dictionary, index < capacity, used_peers)
	return roster


static func _sanitize_slot(raw: Dictionary, within_capacity: bool, used_peers: Dictionary) -> Dictionary:
	var kind: StringName = _to_string_name(raw.get("kind", &"closed"))
	if not VALID_KINDS.has(kind):
		kind = KIND_CLOSED
	if not within_capacity:
		return _closed_slot()
	var slot: Dictionary = _closed_slot()
	slot["kind"] = kind
	slot["nation_id"] = _sanitize_nation(raw.get("nation_id", &""))
	slot["team_id"] = clampi(_to_int(raw.get("team_id", 1)), MIN_TEAM_ID, MAX_TEAM_ID)
	if kind == KIND_HUMAN:
		var peer: int = _to_int(raw.get("peer_id", 0))
		if peer <= 0 or used_peers.has(peer):
			slot["kind"] = KIND_OPEN
			return slot
		used_peers[peer] = true
		slot["peer_id"] = peer
		slot["name"] = _sanitize_name(_to_text(raw.get("name", "")))
		slot["ready"] = _to_bool(raw.get("ready", false))
	return slot


func to_dict() -> Dictionary:
	var slot_list: Array = []
	for slot: Dictionary in slots:
		slot_list.append({
			"kind": String(slot["kind"] as StringName),
			"peer_id": int(slot["peer_id"]),
			"name": String(slot["name"]),
			"nation_id": String(slot["nation_id"] as StringName),
			"team_id": int(slot["team_id"]),
			"ready": bool(slot["ready"]),
		})
	var result: Dictionary = {
		"size_id": String(size_id),
		"seed": seed,
		"team_mode": String(team_mode),
		"slots": slot_list,
	}
	if all_ai_mode:
		result["all_ai_mode"] = true
	return result


func duplicate_roster() -> MatchRoster:
	var copy := MatchRoster.new()
	copy.size_id = size_id
	copy.seed = seed
	copy.team_mode = team_mode
	copy.all_ai_mode = all_ai_mode
	copy.slots = []
	for slot: Dictionary in slots:
		copy.slots.append(slot.duplicate(true))
	return copy


# --- Capacity and active slots ---------------------------------------------

func get_capacity() -> int:
	return MapSizePreset.get_capacity(size_id)


func get_active_slot_indices() -> Array[int]:
	var result: Array[int] = []
	var capacity: int = get_capacity()
	for index: int in range(capacity):
		var kind: StringName = slots[index]["kind"] as StringName
		if kind == KIND_HUMAN or kind == KIND_AI:
			result.append(index)
	return result


func get_active_player_ids() -> Array[int]:
	var result: Array[int] = []
	for index: int in get_active_slot_indices():
		result.append(index + 1)
	return result


func get_human_player_ids() -> Array[int]:
	var result: Array[int] = []
	for index: int in get_active_slot_indices():
		if (slots[index]["kind"] as StringName) == KIND_HUMAN:
			result.append(index + 1)
	return result


func get_ai_player_ids() -> Array[int]:
	var result: Array[int] = []
	for index: int in get_active_slot_indices():
		if (slots[index]["kind"] as StringName) == KIND_AI:
			result.append(index + 1)
	return result


func get_human_count() -> int:
	return get_human_player_ids().size()


func get_ai_count() -> int:
	return get_ai_player_ids().size()


func get_player_count() -> int:
	return get_active_slot_indices().size()


func get_open_slot_indices() -> Array[int]:
	var result: Array[int] = []
	for index: int in range(MAX_SLOTS):
		if (slots[index]["kind"] as StringName) == KIND_OPEN:
			result.append(index)
	return result


func get_closed_slot_indices() -> Array[int]:
	var result: Array[int] = []
	for index: int in range(MAX_SLOTS):
		if (slots[index]["kind"] as StringName) == KIND_CLOSED:
			result.append(index)
	return result


func is_active(player_id: int) -> bool:
	if player_id < 1 or player_id > MAX_SLOTS:
		return false
	if player_id > get_capacity():
		return false
	var kind: StringName = slots[player_id - 1]["kind"] as StringName
	return kind == KIND_HUMAN or kind == KIND_AI


func get_slot(player_id: int) -> Dictionary:
	if player_id < 1 or player_id > MAX_SLOTS:
		return {}
	return (slots[player_id - 1] as Dictionary).duplicate(true)


func get_slot_kind(player_id: int) -> StringName:
	if player_id < 1 or player_id > MAX_SLOTS:
		return &""
	return slots[player_id - 1]["kind"] as StringName


func get_slot_name(player_id: int) -> String:
	if player_id < 1 or player_id > MAX_SLOTS:
		return ""
	return String(slots[player_id - 1]["name"])


func get_slot_nation(player_id: int) -> StringName:
	if player_id < 1 or player_id > MAX_SLOTS:
		return &""
	return slots[player_id - 1]["nation_id"] as StringName


func get_slot_team(player_id: int) -> int:
	if player_id < 1 or player_id > MAX_SLOTS:
		return 0
	return int(slots[player_id - 1]["team_id"])


func get_player_name(player_id: int) -> String:
	if player_id < 1 or player_id > MAX_SLOTS:
		return ""
	var slot: Dictionary = slots[player_id - 1]
	var stored: String = String(slot["name"]).strip_edges()
	if not stored.is_empty():
		return stored
	var kind: StringName = slot["kind"] as StringName
	if kind == KIND_AI:
		return "AI %d" % player_id
	if kind == KIND_HUMAN:
		return "Player %d" % player_id
	return ""


# --- Team helpers -----------------------------------------------------------

func get_team_id(player_id: int) -> int:
	if not is_active(player_id):
		return 0
	return int(slots[player_id - 1]["team_id"])


func get_team_ids() -> Array[int]:
	var seen: Array[int] = []
	for player_id: int in get_active_player_ids():
		var team_id: int = int(slots[player_id - 1]["team_id"])
		if not seen.has(team_id):
			seen.append(team_id)
	seen.sort()
	return seen


func get_team_members(team_id: int) -> Array[int]:
	var result: Array[int] = []
	for player_id: int in get_active_player_ids():
		if int(slots[player_id - 1]["team_id"]) == team_id:
			result.append(player_id)
	return result


func is_hostile(first: int, second: int) -> bool:
	if not is_active(first) or not is_active(second):
		return false
	return get_team_id(first) != get_team_id(second)


func get_hostile_player_ids(player_id: int) -> Array[int]:
	var result: Array[int] = []
	if not is_active(player_id):
		return result
	var own_team: int = get_team_id(player_id)
	for other: int in get_active_player_ids():
		if other != player_id and get_team_id(other) != own_team:
			result.append(other)
	return result


func get_host_player_id() -> int:
	var humans: Array[int] = get_human_player_ids()
	return humans[0] if not humans.is_empty() else 0


static func get_team_mode_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for mode: StringName in SELECTABLE_TEAM_MODES:
		result.append(mode)
	return result


static func is_valid_team_mode(mode: StringName) -> bool:
	return TEAM_MODES.has(mode)


static func is_team_mode_valid_for_count(mode: StringName, player_count: int) -> bool:
	match mode:
		TEAM_MODE_AUTO, TEAM_MODE_FFA:
			return player_count >= 2
		TEAM_MODE_TWO:
			return player_count >= 2
		TEAM_MODE_THREE:
			return player_count >= 3
		TEAM_MODE_FOUR:
			return player_count >= 4
	return false


func get_team_mode_label(mode: StringName) -> String:
	match mode:
		TEAM_MODE_FFA:
			return "FFA"
		TEAM_MODE_TWO:
			return "2 Teams"
		TEAM_MODE_THREE:
			return "3 Teams"
		TEAM_MODE_FOUR:
			return "4 Teams"
	return "Auto"


func apply_team_mode(mode: StringName) -> void:
	team_mode = mode if TEAM_MODES.has(mode) else TEAM_MODE_AUTO
	_reapply_teams()


## Auto table: <=3 players FFA, 4-6 Two Teams, 7 FFA, 8 Two Teams (4v4).
static func resolve_effective_team_mode(mode: StringName, player_count: int) -> StringName:
	var chosen: StringName = mode if TEAM_MODES.has(mode) else TEAM_MODE_AUTO
	if chosen != TEAM_MODE_AUTO:
		return chosen
	if player_count <= 3:
		return TEAM_MODE_FFA
	if player_count <= 6:
		return TEAM_MODE_TWO
	if player_count == 7:
		return TEAM_MODE_FFA
	return TEAM_MODE_TWO


func _reapply_teams() -> void:
	var active: Array[int] = get_active_player_ids()
	var effective: StringName = resolve_effective_team_mode(team_mode, active.size())
	var team_count: int = 2
	if effective == TEAM_MODE_THREE:
		team_count = 3
	elif effective == TEAM_MODE_FOUR:
		team_count = 4
	for order: int in range(active.size()):
		var player_id: int = active[order]
		var team_id: int = player_id if effective == TEAM_MODE_FFA else (order % team_count) + 1
		slots[player_id - 1]["team_id"] = clampi(team_id, MIN_TEAM_ID, MAX_TEAM_ID)


# --- Mutations --------------------------------------------------------------

func set_map_size(map_size_id: StringName) -> bool:
	if not MapSizePreset.is_valid_size_id(map_size_id):
		return false
	size_id = map_size_id
	var capacity: int = get_capacity()
	for index: int in range(capacity, MAX_SLOTS):
		slots[index] = _closed_slot()
	if get_player_count() < MIN_PLAYERS:
		for index: int in range(1, capacity):
			if (slots[index]["kind"] as StringName) == KIND_CLOSED:
				slots[index] = _open_slot()
				break
	_reapply_teams()
	return true


func set_seed(value: int) -> void:
	seed = clampi(value, 0, MAX_SEED)


func set_player_kind(player_id: int, kind: StringName, peer_id: int = 0, display_name: String = "") -> bool:
	if player_id < 1 or player_id > MAX_SLOTS:
		return false
	var index: int = player_id - 1
	if index >= get_capacity():
		return false
	if not VALID_KINDS.has(kind):
		return false
	if player_id == 1 and kind != KIND_HUMAN and not all_ai_mode:
		return false
	var current: Dictionary = slots[index]
	var old_kind: StringName = current["kind"] as StringName
	if kind == KIND_HUMAN:
		if peer_id <= 0:
			return false
		for other: int in range(MAX_SLOTS):
			if other == index:
				continue
			if (slots[other]["kind"] as StringName) == KIND_HUMAN and int(slots[other]["peer_id"]) == peer_id:
				return false
		var same_human: bool = old_kind == KIND_HUMAN and int(current["peer_id"]) == peer_id
		current["kind"] = KIND_HUMAN
		current["peer_id"] = peer_id
		var cleaned: String = _sanitize_name(display_name)
		if not cleaned.is_empty():
			current["name"] = cleaned
		elif not same_human:
			current["name"] = ""
		if not same_human:
			current["ready"] = false
	else:
		if old_kind == KIND_HUMAN and get_human_count() <= 1 and not all_ai_mode:
			return false
		current["kind"] = kind
		current["peer_id"] = 0
		current["ready"] = false
		current["name"] = ""
	slots[index] = current
	_reapply_teams()
	return true


## Offline helper: toggles the whole roster between human-seat-1 and all-AI
## spectator mode while keeping active seats, nations and teams intact.
func set_all_ai_mode(enabled: bool) -> bool:
	if enabled:
		all_ai_mode = true
		for player_id: int in get_active_player_ids():
			if get_slot_kind(player_id) != KIND_AI:
				if not set_player_kind(player_id, KIND_AI):
					return false
		return true
	all_ai_mode = false
	if get_active_player_ids().has(1) and get_slot_kind(1) != KIND_HUMAN:
		return set_player_kind(1, KIND_HUMAN, 1, "")
	return true


func set_slot_nation(player_id: int, nation_id: StringName) -> bool:
	if player_id < 1 or player_id > MAX_SLOTS or player_id > get_capacity():
		return false
	var choice: StringName = NationRegistry.normalize_choice(nation_id)
	if choice == &"":
		return false
	slots[player_id - 1]["nation_id"] = &"" if choice == NationRegistry.RANDOM_CHOICE else choice
	return true


func set_slot_team(player_id: int, team_id: int) -> bool:
	if not is_active(player_id):
		return false
	if team_id < MIN_TEAM_ID or team_id > MAX_TEAM_ID:
		return false
	slots[player_id - 1]["team_id"] = team_id
	return true


## Host UI helper: advances to the next team in 1..max(2, team count)+1.
func cycle_slot_team(player_id: int) -> int:
	if not is_active(player_id):
		return 0
	var current: int = get_team_id(player_id)
	var max_team: int = mini(MAX_TEAM_ID, maxi(2, get_team_ids().size()) + 1)
	var next_team: int = current + 1
	if next_team > max_team:
		next_team = MIN_TEAM_ID
	set_slot_team(player_id, next_team)
	return next_team


func set_slot_ready(player_id: int, ready: bool) -> bool:
	if not is_active(player_id) or get_slot_kind(player_id) != KIND_HUMAN:
		return false
	slots[player_id - 1]["ready"] = ready
	return true


func set_slot_name(player_id: int, name: String) -> bool:
	if player_id < 1 or player_id > MAX_SLOTS or player_id > get_capacity():
		return false
	slots[player_id - 1]["name"] = _sanitize_name(name)
	return true


func add_ai_slot(map_size_id: StringName = &"") -> int:
	if map_size_id != &"":
		if not MapSizePreset.is_valid_size_id(map_size_id):
			return 0
		if map_size_id != size_id:
			set_map_size(map_size_id)
	var capacity: int = get_capacity()
	for index: int in range(capacity):
		var kind: StringName = slots[index]["kind"] as StringName
		if kind == KIND_OPEN or kind == KIND_CLOSED:
			slots[index] = _ai_slot()
			_reapply_teams()
			return index + 1
	return 0


func remove_ai_slot(player_id: int) -> bool:
	if not is_active(player_id) or get_slot_kind(player_id) != KIND_AI:
		return false
	slots[player_id - 1] = _open_slot()
	_reapply_teams()
	return true


func set_host_peer(peer_id: int, display_name: String) -> void:
	var host_peer: int = maxi(peer_id, 1)
	for index: int in range(1, MAX_SLOTS):
		if (slots[index]["kind"] as StringName) == KIND_HUMAN and int(slots[index]["peer_id"]) == host_peer:
			slots[index] = _open_slot()
	var previous: Dictionary = slots[0]
	var same_host: bool = (previous["kind"] as StringName) == KIND_HUMAN and int(previous["peer_id"]) == host_peer
	var slot: Dictionary = _human_slot(host_peer, display_name)
	if same_host and _sanitize_name(display_name).is_empty():
		slot["name"] = String(previous["name"])
		slot["ready"] = bool(previous["ready"])
	slot["nation_id"] = previous["nation_id"] if previous.has("nation_id") else &""
	slots[0] = slot
	_reapply_teams()


# --- Validation and naming --------------------------------------------------

func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if not MapSizePreset.is_valid_size_id(size_id):
		errors.append("size_id must be a valid map size preset.")
		return errors
	var capacity: int = get_capacity()
	var active: Array[int] = get_active_player_ids()
	if active.size() < MIN_PLAYERS:
		errors.append("roster needs at least %d active players." % MIN_PLAYERS)
	if active.size() > capacity:
		errors.append("active player count must not exceed capacity %d." % capacity)
	if all_ai_mode:
		if get_human_count() > 0:
			errors.append("all-AI spectator roster must not contain human slots.")
		if active.size() > 0 and not get_ai_player_ids().has(1):
			errors.append("all-AI spectator roster needs seat 1 as AI.")
	elif get_slot_kind(1) != KIND_HUMAN:
		errors.append("player 1 must be an active human slot.")
	for index: int in range(MAX_SLOTS):
		var slot: Dictionary = slots[index]
		var kind: StringName = slot["kind"] as StringName
		if not VALID_KINDS.has(kind):
			errors.append("slot %d has an invalid kind." % (index + 1))
			continue
		var is_player: bool = (kind == KIND_HUMAN or kind == KIND_AI) and index < capacity
		if index >= capacity and (kind == KIND_HUMAN or kind == KIND_AI):
			errors.append("slot %d is active beyond capacity." % (index + 1))
		var peer_id: int = int(slot["peer_id"])
		if kind == KIND_HUMAN and index < capacity:
			if peer_id <= 0:
				errors.append("human slot %d needs a positive peer id." % (index + 1))
			for other: int in range(index + 1, MAX_SLOTS):
				if (slots[other]["kind"] as StringName) == KIND_HUMAN and int(slots[other]["peer_id"]) == peer_id and peer_id > 0:
					errors.append("human peer ids must be unique.")
		elif kind == KIND_AI and peer_id != 0:
			errors.append("AI slot %d must not carry a peer id." % (index + 1))
		var nation: StringName = slot["nation_id"] as StringName
		if nation != &"" and NationRegistry.get_nation_definition(nation) == null:
			errors.append("slot %d has an unknown nation id." % (index + 1))
		var team_id: int = int(slot["team_id"])
		if team_id < MIN_TEAM_ID or team_id > MAX_TEAM_ID:
			errors.append("slot %d team id must be within 1..8." % (index + 1))
		if is_player and team_id < MIN_TEAM_ID:
			errors.append("active slot %d needs a valid team id." % (index + 1))
	if not all_ai_mode and get_human_count() < 1:
		errors.append("roster needs at least one human player.")
	return errors


func validate_for_start() -> PackedStringArray:
	var errors: PackedStringArray = validate()
	var capacity: int = get_capacity()
	for index: int in range(capacity):
		if (slots[index]["kind"] as StringName) == KIND_OPEN:
			errors.append("slot %d is still open." % (index + 1))
	for player_id: int in get_human_player_ids():
		if not bool(slots[player_id - 1]["ready"]):
			errors.append("human player %d is not ready." % player_id)
	if team_mode != TEAM_MODE_AUTO and not is_team_mode_valid_for_count(team_mode, get_player_count()):
		errors.append("team mode %s is not valid for %d players." % [String(team_mode), get_player_count()])
	return errors


## Fills empty names and gives AI slots deterministic distinct random nations.
func resolve_names(rng_seed: int = 0) -> void:
	var rng := RandomNumberGenerator.new()
	if rng_seed > 0:
		rng.seed = rng_seed
	else:
		rng.randomize()
	var used_nations: Dictionary = {}
	for player_id: int in get_active_player_ids():
		var index: int = player_id - 1
		var slot: Dictionary = slots[index]
		if String(slot["name"]).strip_edges().is_empty():
			slot["name"] = "AI %d" % player_id if (slot["kind"] as StringName) == KIND_AI else "Player %d" % player_id
		var nation: StringName = slot["nation_id"] as StringName
		if nation != &"":
			used_nations[nation] = true
	var all_nations: Array[StringName] = NationRegistry.get_nation_ids()
	for player_id: int in get_ai_player_ids():
		var index: int = player_id - 1
		var slot: Dictionary = slots[index]
		if (slot["nation_id"] as StringName) != &"":
			continue
		var available: Array[StringName] = []
		for nation_id: StringName in all_nations:
			if not used_nations.has(nation_id):
				available.append(nation_id)
		var pool: Array[StringName] = available if not available.is_empty() else all_nations
		if pool.is_empty():
			continue
		var picked: StringName = pool[rng.randi_range(0, pool.size() - 1)]
		slot["nation_id"] = picked
		used_nations[picked] = true


# --- Sanitize helpers -------------------------------------------------------

static func _to_string_name(raw: Variant) -> StringName:
	var raw_type: int = typeof(raw)
	if raw_type != TYPE_STRING and raw_type != TYPE_STRING_NAME:
		return &""
	return StringName(String(raw).strip_edges().to_lower())


static func _to_int(raw: Variant) -> int:
	var raw_type: int = typeof(raw)
	if raw_type == TYPE_INT:
		return int(raw)
	if raw_type == TYPE_FLOAT:
		var value: float = float(raw)
		if is_nan(value) or is_inf(value):
			return 0
		return int(clampf(value, -2147483648.0, 2147483647.0))
	if raw_type == TYPE_BOOL:
		return 1 if bool(raw) else 0
	if raw_type == TYPE_STRING or raw_type == TYPE_STRING_NAME:
		var text: String = String(raw).strip_edges()
		if text.is_valid_int():
			return clampi(text.to_int(), 0, MAX_SEED)
	return 0


static func _to_bool(raw: Variant) -> bool:
	var raw_type: int = typeof(raw)
	if raw_type == TYPE_BOOL:
		return bool(raw)
	if raw_type == TYPE_INT:
		return int(raw) != 0
	if raw_type == TYPE_STRING or raw_type == TYPE_STRING_NAME:
		var text: String = String(raw).strip_edges().to_lower()
		return text == "true" or text == "1"
	return false


static func _to_text(raw: Variant) -> String:
	var raw_type: int = typeof(raw)
	if raw_type == TYPE_STRING or raw_type == TYPE_STRING_NAME:
		return String(raw)
	return ""


static func _sanitize_name(text: String) -> String:
	var cleaned: String = text.strip_edges()
	if cleaned.length() > MAX_NAME_LENGTH:
		cleaned = cleaned.substr(0, MAX_NAME_LENGTH)
	return cleaned


static func _sanitize_nation(raw: Variant) -> StringName:
	var choice: StringName = NationRegistry.normalize_choice(raw)
	if choice == &"" or choice == NationRegistry.RANDOM_CHOICE:
		return &""
	return choice
