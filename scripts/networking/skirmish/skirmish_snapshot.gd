class_name SkirmishSnapshot
extends RefCounted
## Bounded, validated wire codec for skirmish room snapshots and reliable events.
##
## Pure static helpers shared by [SkirmishRoomSimulation] (server builder),
## [DedicatedServerBridge] (envelope validation) and [SkirmishRoomClient]
## (client mirror). Nothing here trusts the sender: [method parse] and
## [method sanitize_event] rebuild whitelisted copies and return `{}` for any
## malformed, oversized, non-finite or unexpected payload.

const KIND: String = "skirmish"
const MAX_PLAYERS: int = 8
const MAX_ENTITIES: int = 512
const MAX_EVENTS_PER_PACKET: int = 16
const MAX_COORD: float = 1024.0
const MAX_HEALTH: float = 100000.0
const MAX_ELAPSED: float = 10000000.0
const MAX_STAT: int = 100000000
const MAX_ID: int = 2147483647
const POS_QUANTUM: float = 0.05
const ELAPSED_QUANTUM: float = 0.1
const MAX_ID_TEXT: int = 64
const SNAPSHOT_KEYS: Array[String] = [
	"kind", "seq", "tick", "elapsed", "players", "entities",
	"winner_player_id", "winner_team_id",
]
const PLAYER_KEYS: Array[String] = ["wood", "stone", "gold", "food", "age", "score", "eliminated"]
const ENTITY_KEYS: Array[String] = [
	"id", "kind", "owner", "def_id", "x", "y", "z", "health", "max_health", "state", "construction",
]
const ENTITY_KINDS: Array[StringName] = [&"unit", &"building"]
const EVENT_TYPES: Array[StringName] = [
	&"building_placed", &"building_completed", &"unit_trained", &"entity_removed",
	&"research_started", &"research_completed", &"age_advance_started", &"age_advanced",
	&"player_eliminated", &"match_ended", &"capture",
]
const EVENT_MAX_KEYS: int = 10


static func quantize_position(value: float) -> float:
	if not is_finite(value):
		return 0.0
	return snappedf(clampf(value, -MAX_COORD, MAX_COORD), POS_QUANTUM)


static func quantize_elapsed(seconds: float) -> float:
	if not is_finite(seconds) or seconds < 0.0:
		return 0.0
	return snappedf(minf(seconds, MAX_ELAPSED), ELAPSED_QUANTUM)


## Builds one player economy/age/score entry.
static func make_player_entry(
	wood: int, stone: int, gold: int, food: int, age: StringName,
	score: int = 0, eliminated: bool = false
) -> Dictionary:
	return {
		"wood": clampi(wood, 0, MAX_STAT),
		"stone": clampi(stone, 0, MAX_STAT),
		"gold": clampi(gold, 0, MAX_STAT),
		"food": clampi(food, 0, MAX_STAT),
		"age": _clean_id(age),
		"score": clampi(score, 0, MAX_STAT),
		"eliminated": eliminated,
	}


## Builds one entity entry (positions quantized, health/construction bounded).
static func make_entity_entry(
	entity_id: int, kind: StringName, owner: int, def_id: StringName,
	position: Vector3, health: float, max_health: float,
	state: StringName, construction: float
) -> Dictionary:
	var safe_max: float = _clamp_health(max_health)
	var safe_health: float = clampf(_clamp_health(health), 0.0, safe_max)
	return {
		"id": clampi(entity_id, 0, MAX_ID),
		"kind": kind if ENTITY_KINDS.has(kind) else &"unit",
		"owner": clampi(owner, 0, MAX_PLAYERS),
		"def_id": _clean_id(def_id),
		"x": quantize_position(position.x),
		"y": quantize_position(position.y),
		"z": quantize_position(position.z),
		"health": snappedf(safe_health, 0.1),
		"max_health": snappedf(safe_max, 0.1),
		"state": _clean_id(state),
		"construction": snappedf(clampf(construction, 0.0, 1.0), 0.05),
	}


## Builds a complete snapshot envelope. Entities beyond [constant MAX_ENTITIES]
## are dropped in iteration order (server sorts by id before calling).
static func build(
	seq: int, tick: int, elapsed: float, players: Dictionary,
	entities: Array, winner_player_id: int = 0, winner_team_id: int = 0
) -> Dictionary:
	var safe_players: Dictionary = {}
	for raw_key: Variant in players.keys():
		var player_id: int = int(raw_key)
		if player_id < 1 or player_id > MAX_PLAYERS:
			continue
		var raw: Variant = players[raw_key]
		if not (raw is Dictionary):
			continue
		var entry: Dictionary = raw as Dictionary
		safe_players[player_id] = make_player_entry(
			int(entry.get("wood", 0)), int(entry.get("stone", 0)),
			int(entry.get("gold", 0)), int(entry.get("food", 0)),
			StringName(String(entry.get("age", &""))),
			int(entry.get("score", 0)), bool(entry.get("eliminated", false))
		)
	var safe_entities: Array = []
	for raw_entity: Variant in entities:
		if safe_entities.size() >= MAX_ENTITIES:
			break
		if not (raw_entity is Dictionary):
			continue
		var e: Dictionary = raw_entity as Dictionary
		safe_entities.append(make_entity_entry(
			int(e.get("id", 0)), StringName(String(e.get("kind", &"unit"))),
			int(e.get("owner", 0)), StringName(String(e.get("def_id", &""))),
			Vector3(float(e.get("x", 0.0)), float(e.get("y", 0.0)), float(e.get("z", 0.0))),
			float(e.get("health", 0.0)), float(e.get("max_health", 0.0)),
			StringName(String(e.get("state", &""))), float(e.get("construction", 1.0))
		))
	return {
		"kind": KIND,
		"seq": clampi(seq, 1, MAX_ID),
		"tick": clampi(tick, 0, MAX_ID),
		"elapsed": quantize_elapsed(elapsed),
		"players": safe_players,
		"entities": safe_entities,
		"winner_player_id": clampi(winner_player_id, 0, MAX_PLAYERS),
		"winner_team_id": clampi(winner_team_id, 0, MAX_PLAYERS),
	}


## True when [param raw] looks like a skirmish snapshot envelope.
static func is_skirmish_snapshot(raw: Dictionary) -> bool:
	return String(raw.get("kind", "")) == KIND


## Strict validation. Returns a normalized copy (canonical types) or `{}`.
static func parse(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var source: Dictionary = raw as Dictionary
	if source.size() != SNAPSHOT_KEYS.size():
		return {}
	for key: String in SNAPSHOT_KEYS:
		if not source.has(key):
			return {}
	if String(source["kind"]) != KIND:
		return {}
	var seq: int = _read_int(source["seq"], 1, MAX_ID)
	var tick: int = _read_int(source["tick"], 0, MAX_ID)
	if seq <= 0 or tick < 0:
		return {}
	var elapsed: float = _read_float(source["elapsed"], 0.0, MAX_ELAPSED)
	var winner_player: int = _read_int(source["winner_player_id"], 0, MAX_PLAYERS)
	var winner_team: int = _read_int(source["winner_team_id"], 0, MAX_PLAYERS)
	if is_nan(elapsed) or winner_player < 0 or winner_team < 0:
		return {}
	var players: Dictionary = _parse_players(source["players"])
	if players.is_empty():
		return {}
	var entities_raw: Variant = _parse_entities(source["entities"])
	if entities_raw == null:
		return {}
	var entities: Array = entities_raw as Array
	return {
		"kind": KIND, "seq": seq, "tick": tick, "elapsed": quantize_elapsed(elapsed),
		"players": players, "entities": entities,
		"winner_player_id": winner_player, "winner_team_id": winner_team,
	}


## Sanitizes a reliable skirmish event. Returns `{}` when malformed/unknown.
static func sanitize_event(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var source: Dictionary = raw as Dictionary
	if source.size() > EVENT_MAX_KEYS:
		return {}
	var seq: int = _read_int(source.get("seq", -1), 0, MAX_ID)
	var tick: int = _read_int(source.get("tick", -1), 0, MAX_ID)
	if seq <= 0 or tick < 0:
		return {}
	var kind_value: Variant = source.get("type", &"")
	if not (kind_value is StringName or kind_value is String):
		return {}
	var event_type: StringName = StringName(String(kind_value))
	if not EVENT_TYPES.has(event_type):
		return {}
	var out: Dictionary = {"seq": seq, "tick": tick, "type": event_type}
	match event_type:
		&"building_placed":
			if not _copy_entity_event(source, out, true):
				return {}
		&"building_completed", &"unit_trained":
			if not _copy_entity_event(source, out, false):
				return {}
		&"entity_removed":
			var removed_id: int = _read_int(source.get("entity_id", 0), 1, MAX_ID)
			if removed_id <= 0 or not _only_keys(source, ["seq", "tick", "type", "entity_id"]):
				return {}
			out["entity_id"] = removed_id
		&"research_started", &"research_completed":
			var tech: StringName = _read_id(source.get("tech_id", &""))
			if String(tech).is_empty() or not _only_keys(source, ["seq", "tick", "type", "owner", "tech_id"]):
				return {}
			var owner_id: int = _read_int(source.get("owner", 0), 1, MAX_PLAYERS)
			if owner_id <= 0:
				return {}
			out["owner"] = owner_id
			out["tech_id"] = tech
		&"age_advance_started":
			var target_age: StringName = _read_id(source.get("target_age_id", &""))
			if String(target_age).is_empty() or not _only_keys(source, ["seq", "tick", "type", "owner", "target_age_id"]):
				return {}
			var owner_a: int = _read_int(source.get("owner", 0), 1, MAX_PLAYERS)
			if owner_a <= 0:
				return {}
			out["owner"] = owner_a
			out["target_age_id"] = target_age
		&"age_advanced":
			if not _only_keys(source, ["seq", "tick", "type", "owner", "previous_age_id", "new_age_id"]):
				return {}
			var owner_b: int = _read_int(source.get("owner", 0), 1, MAX_PLAYERS)
			var previous_age: StringName = _read_id(source.get("previous_age_id", &""))
			var new_age: StringName = _read_id(source.get("new_age_id", &""))
			if owner_b <= 0 or String(new_age).is_empty():
				return {}
			out["owner"] = owner_b
			out["previous_age_id"] = previous_age
			out["new_age_id"] = new_age
		&"player_eliminated":
			var eliminated_id: int = _read_int(source.get("player_id", 0), 1, MAX_PLAYERS)
			if eliminated_id <= 0 or not _only_keys(source, ["seq", "tick", "type", "player_id"]):
				return {}
			out["player_id"] = eliminated_id
		&"match_ended":
			if not _only_keys(source, ["seq", "tick", "type", "winner_player_id", "winner_team_id"]):
				return {}
			var wp: int = _read_int(source.get("winner_player_id", 0), 0, MAX_PLAYERS)
			var wt: int = _read_int(source.get("winner_team_id", 0), 0, MAX_PLAYERS)
			if wp < 0 or wt < 0:
				return {}
			out["winner_player_id"] = wp
			out["winner_team_id"] = wt
		&"capture":
			if not _only_keys(source, ["seq", "tick", "type", "player_id", "zone_id", "team_id"]):
				return {}
			var capturer: int = _read_int(source.get("player_id", 0), 0, MAX_PLAYERS)
			var zone_text: StringName = _read_id(source.get("zone_id", &""))
			if capturer < 0 or String(zone_text).is_empty():
				return {}
			out["player_id"] = capturer
			out["zone_id"] = zone_text
			out["team_id"] = _read_int(source.get("team_id", 0), 0, MAX_PLAYERS)
	return out


# --- Internals -----------------------------------------------------------------

static func _parse_players(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var source: Dictionary = raw as Dictionary
	if source.is_empty() or source.size() > MAX_PLAYERS:
		return {}
	var result: Dictionary = {}
	for key: Variant in source.keys():
		var player_id: int = int(key)
		if player_id < 1 or player_id > MAX_PLAYERS or result.has(player_id):
			return {}
		var entry_value: Variant = source[key]
		if not (entry_value is Dictionary):
			return {}
		var entry: Dictionary = entry_value as Dictionary
		if entry.size() != PLAYER_KEYS.size():
			return {}
		for field: String in PLAYER_KEYS:
			if not entry.has(field):
				return {}
		var age: StringName = _read_id(entry["age"])
		var eliminated_value: Variant = entry["eliminated"]
		if not (eliminated_value is bool):
			return {}
		var wood: int = _read_int(entry["wood"], 0, MAX_STAT)
		var stone: int = _read_int(entry["stone"], 0, MAX_STAT)
		var gold: int = _read_int(entry["gold"], 0, MAX_STAT)
		var food: int = _read_int(entry["food"], 0, MAX_STAT)
		var score: int = _read_int(entry["score"], 0, MAX_STAT)
		if wood < 0 or stone < 0 or gold < 0 or food < 0 or score < 0:
			return {}
		result[player_id] = {
			"wood": wood, "stone": stone, "gold": gold, "food": food,
			"age": age, "score": score, "eliminated": bool(eliminated_value),
		}
	return result


## Returns [] for a valid empty list, null for malformed input.
static func _parse_entities(raw: Variant) -> Variant:
	if not (raw is Array):
		return null
	var source: Array = raw as Array
	if source.size() > MAX_ENTITIES:
		return null
	var result: Array = []
	var seen: Dictionary = {}
	for item: Variant in source:
		if not (item is Dictionary):
			return null
		var entry: Dictionary = item as Dictionary
		if entry.size() != ENTITY_KEYS.size() or not _only_keys(entry, ENTITY_KEYS):
			return null
		var entity_id: int = _read_int(entry["id"], 1, MAX_ID)
		if entity_id <= 0 or seen.has(entity_id):
			return null
		seen[entity_id] = true
		var kind_text: String = String(entry["kind"]) if (entry["kind"] is String or entry["kind"] is StringName) else ""
		var kind: StringName = StringName(kind_text)
		if not ENTITY_KINDS.has(kind):
			return null
		var def_id: StringName = _read_id(entry["def_id"])
		var state: StringName = _read_id(entry["state"])
		var owner: int = _read_int(entry["owner"], 0, MAX_PLAYERS)
		if owner < 0 or String(def_id).is_empty():
			return null
		var x: float = _read_float(entry["x"], -MAX_COORD, MAX_COORD)
		var y: float = _read_float(entry["y"], -MAX_COORD, MAX_COORD)
		var z: float = _read_float(entry["z"], -MAX_COORD, MAX_COORD)
		var max_health: float = _read_float(entry["max_health"], 0.0, MAX_HEALTH)
		var health: float = _read_float(entry["health"], 0.0, MAX_HEALTH)
		var construction: float = _read_float(entry["construction"], 0.0, 1.0)
		if is_nan(x) or is_nan(y) or is_nan(z) or is_nan(max_health) or is_nan(health):
			return null
		if max_health <= 0.0 or health < 0.0 or health > max_health:
			return null
		if is_nan(construction) or construction < 0.0 or construction > 1.0:
			return null
		result.append({
			"id": entity_id, "kind": kind, "owner": owner, "def_id": def_id,
			"x": quantize_position(x), "y": quantize_position(y), "z": quantize_position(z),
			"health": snappedf(health, 0.1), "max_health": snappedf(max_health, 0.1),
			"state": state, "construction": snappedf(construction, 0.05),
		})
	return result


static func _copy_entity_event(source: Dictionary, out: Dictionary, with_position: bool) -> bool:
	var allowed: Array[String] = ["seq", "tick", "type", "entity_id", "owner", "def_id"]
	if with_position:
		allowed.append_array(["x", "y", "z"])
	if not _only_keys(source, allowed):
		return false
	var entity_id: int = _read_int(source.get("entity_id", 0), 1, MAX_ID)
	var owner: int = _read_int(source.get("owner", 0), 1, MAX_PLAYERS)
	var def_id: StringName = _read_id(source.get("def_id", &""))
	if entity_id <= 0 or owner <= 0 or String(def_id).is_empty():
		return false
	out["entity_id"] = entity_id
	out["owner"] = owner
	out["def_id"] = def_id
	if with_position:
		var x: float = _read_float(source.get("x", NAN), -MAX_COORD, MAX_COORD)
		var y: float = _read_float(source.get("y", NAN), -MAX_COORD, MAX_COORD)
		var z: float = _read_float(source.get("z", NAN), -MAX_COORD, MAX_COORD)
		if is_nan(x) or is_nan(y) or is_nan(z):
			return false
		out["x"] = quantize_position(x)
		out["y"] = quantize_position(y)
		out["z"] = quantize_position(z)
	return true


static func _only_keys(source: Dictionary, allowed: Array[String]) -> bool:
	for key: Variant in source.keys():
		if not allowed.has(String(key)):
			return false
	return true


static func _clean_id(raw: StringName) -> StringName:
	var text: String = String(raw).strip_edges().to_lower()
	if text.length() > MAX_ID_TEXT:
		text = text.substr(0, MAX_ID_TEXT)
	var cleaned: String = ""
	for index: int in range(text.length()):
		var code: int = text.unicode_at(index)
		var ok: bool = (code >= 97 and code <= 122) or (code >= 48 and code <= 57) or code == 46 or code == 95 or code == 45
		if ok:
			cleaned += String.chr(code)
	return StringName(cleaned)


static func _read_id(raw: Variant) -> StringName:
	if raw is StringName or raw is String:
		return _clean_id(StringName(String(raw)))
	return &""


static func _read_int(raw: Variant, minimum: int, maximum: int) -> int:
	match typeof(raw):
		TYPE_INT:
			return int(raw) if int(raw) >= minimum and int(raw) <= maximum else -1
		TYPE_FLOAT:
			var value: float = float(raw)
			if not is_finite(value) or value != floor(value):
				return -1
			return int(value) if value >= float(minimum) and value <= float(maximum) else -1
	return -1


static func _read_float(raw: Variant, minimum: float, maximum: float) -> float:
	if typeof(raw) != TYPE_FLOAT and typeof(raw) != TYPE_INT:
		return NAN
	var value: float = float(raw)
	if not is_finite(value) or value < minimum or value > maximum:
		return NAN
	return value


static func _clamp_health(value: float) -> float:
	if not is_finite(value):
		return 0.0
	return clampf(value, 0.0, MAX_HEALTH)
