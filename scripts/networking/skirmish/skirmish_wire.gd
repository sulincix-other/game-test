class_name SkirmishWire
extends RefCounted
## Compact binary wire codec for fog-filtered skirmish snapshots.
##
## A snapshot is sent as an envelope `{"kind": "skirmish2", "v": 1, "f": frame}`
## where `f` is a bounded binary chunk. Large frames are split into chunks that
## share one sequence header and are reassembled by the client before applying.
## Full frames (keyframes) describe the whole viewer state; delta frames
## describe changes against `base_seq` (the last snapshot the viewer acked).
## Positions are fixed-point 0.05 m (int16), health 0.25 HP (uint16),
## construction percent (uint8) and ids are indexed through a per-frame string
## table. Every length, index and value is range-checked: malformed payloads
## return error dictionaries and never partially apply.

const ENVELOPE_KIND: String = "skirmish2"
const ENVELOPE_VERSION: int = 1
const ENVELOPE_KEYS: Array[String] = ["kind", "v", "f"]
const MAGIC: int = 0x53
const WIRE_VERSION: int = 1
const HEADER_BYTES: int = 24
const MAX_CHUNK_BYTES: int = 1040
const MAX_FRAME_BYTES: int = HEADER_BYTES + MAX_CHUNK_BYTES
const MAX_CHUNKS: int = 16
const MAX_PLAYERS: int = 8
const MAX_ENTITIES: int = 512
const MAX_STRINGS: int = 128
const MAX_STRING_LENGTH: int = 64
const MAX_RES_UPSERTS: int = 32
const MAX_RES_REMOVALS: int = 32
const MAX_SITES: int = 8
const MAX_ID: int = 2147483647
const MAX_COORD: float = 1024.0
const MAX_HEALTH: float = 16383.75
const MAX_ELAPSED_DS: int = 100000000
const MAX_STAT: int = 100000000
const MAX_REMAINING: int = 65535
const POS_QUANTUM: float = 0.05
const HEALTH_QUANTUM: float = 0.25
const POS_BIAS: int = 32768
const FLAG_DELTA: int = 1
const FLAG_WINNER: int = 2
const FLAG_TERRITORY: int = 4
## Additive semantic fields: entity yaw/mounted/queue summary + player meta
## (population, age-advance progress, active research). Frames without this bit
## remain valid and decode with zero/false/empty defaults.
const FLAG_EXTENDED: int = 8
## Optional hero RPG player section (level/xp/active relic id) follows the
## extended player meta block; frames without this bit decode with 0/empty
## defaults and keep the previous payload layout byte-for-byte.
const FLAG_HERO_RPG: int = 16
const FLAG_RESERVED: int = 0xE0
const MAX_HERO_LEVEL: int = 100
const ENTITY_FLAG_BUILDING: int = 1
const ENTITY_FLAG_MOUNTED: int = 2
const UPDATE_MASK_POS: int = 1
const UPDATE_MASK_HEALTH: int = 2
const UPDATE_MASK_STATE: int = 4
const UPDATE_MASK_CONSTRUCTION: int = 8
const UPDATE_MASK_YAW: int = 16
const UPDATE_MASK_QUEUE: int = 32
const UPDATE_MASK_MOUNTED: int = 64
const MAX_UPDATE_MASK: int = 127
const MAX_REMAINING_DS: int = 65535
const MAX_REMAINING_SECONDS: float = 6553.5
const MAX_QUEUE_COUNT: int = 255
const RESOURCE_KIND_CODES: Array[StringName] = [
	&"tree", &"sapling", &"wood", &"stone", &"gold", &"berry", &"sheep", &"deer", &"boar", &"fish",
]
const ENTITY_KINDS: Array[StringName] = [&"unit", &"building"]


class ByteReader extends RefCounted:
	var data: PackedByteArray
	var pos: int = 0

	func _init(p_data: PackedByteArray) -> void:
		data = p_data

	func remaining() -> int:
		return data.size() - pos

	func read_u8() -> int:
		if pos < 0 or remaining() < 1:
			pos = -1
			return -1
		var value: int = data.decode_u8(pos)
		pos += 1
		return value

	func read_u16() -> int:
		if pos < 0 or remaining() < 2:
			pos = -1
			return -1
		var value: int = data.decode_u16(pos)
		pos += 2
		return value

	func read_u32() -> int:
		if pos < 0 or remaining() < 4:
			pos = -1
			return -1
		var value: int = data.decode_u32(pos)
		pos += 4
		return value

	## ULEB128 up to 31 bits; returns -1 on overflow or overlong input.
	func read_varint() -> int:
		var value: int = 0
		var shift: int = 0
		for _index: int in range(5):
			var byte: int = read_u8()
			if byte < 0:
				return -1
			value |= (byte & 0x7F) << shift
			if (byte & 0x80) == 0:
				if value > MAX_ID:
					return -1
				return value
			shift += 7
		pos = -1
		return -1

	func read_text(length: int) -> String:
		if pos < 0 or length <= 0 or remaining() < length:
			pos = -1
			return ""
		var text: String = ""
		for index: int in range(length):
			var byte_value: int = data.decode_u8(pos + index)
			if byte_value < 32 or byte_value > 126:
				pos = -1
				return ""
			text += String.chr(byte_value)
		pos += length
		return text


static func quantize_position(value: float) -> float:
	if not is_finite(value):
		return 0.0
	return snappedf(clampf(value, -MAX_COORD, MAX_COORD), POS_QUANTUM)


static func position_to_q(value: float) -> int:
	if not is_finite(value):
		return 0
	return clampi(int(roundf(clampf(value, -MAX_COORD, MAX_COORD) * 20.0)), -32767, 32767)


static func q_to_position(raw: int) -> float:
	return float(clampf(float(raw) * POS_QUANTUM, -MAX_COORD, MAX_COORD))


static func health_to_q(value: float) -> int:
	if not is_finite(value):
		return 0
	return clampi(int(roundf(clampf(value, 0.0, MAX_HEALTH) * 4.0)), 0, 65535)


static func q_to_health(raw: int) -> float:
	return snappedf(clampf(float(raw) * HEALTH_QUANTUM, 0.0, MAX_HEALTH), HEALTH_QUANTUM)


static func construction_to_byte(value: float) -> int:
	if not is_finite(value):
		return 0
	return clampi(int(roundf(clampf(value, 0.0, 1.0) * 100.0)), 0, 100)


static func byte_to_construction(raw: int) -> float:
	return snappedf(clampf(float(raw) / 100.0, 0.0, 1.0), 0.01)


## Yaw quantization: uint8 (0..255) covers [0, TAU) at 2*pi/256 rad (~1.4 deg).
static func yaw_to_q(value: float) -> int:
	if not is_finite(value):
		return 0
	var wrapped: float = fposmod(value, TAU)
	return clampi(int(roundf(wrapped / TAU * 256.0)), 0, 255)


static func q_to_yaw(raw: int) -> float:
	return snappedf(clampf(float(raw) / 256.0 * TAU, 0.0, TAU), 0.001)


static func remaining_to_ds(seconds: float) -> int:
	if not is_finite(seconds) or seconds <= 0.0:
		return 0
	return clampi(int(roundf(seconds * 10.0)), 0, MAX_REMAINING_DS)


static func ds_to_remaining(raw: int) -> float:
	return float(clampi(raw, 0, MAX_REMAINING_DS)) / 10.0


static func is_compact_envelope(raw: Variant) -> bool:
	if not (raw is Dictionary):
		return false
	var source: Dictionary = raw as Dictionary
	return typeof(source.get("kind", null)) == TYPE_STRING and String(source["kind"]) == ENVELOPE_KIND


## Strict header/envelope validation without needing a delta baseline. Returns
## the parsed metadata and chunk payload, or `{}` for malformed/oversized input.
static func validate_envelope(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var source: Dictionary = raw as Dictionary
	if source.size() != ENVELOPE_KEYS.size():
		return {}
	for key: String in ENVELOPE_KEYS:
		if not source.has(key):
			return {}
	if typeof(source["kind"]) != TYPE_STRING or String(source["kind"]) != ENVELOPE_KIND:
		return {}
	if typeof(source["v"]) != TYPE_INT or int(source["v"]) != ENVELOPE_VERSION:
		return {}
	if not (source["f"] is PackedByteArray):
		return {}
	var frame: PackedByteArray = source["f"] as PackedByteArray
	if frame.size() < HEADER_BYTES or frame.size() > MAX_FRAME_BYTES:
		return {}
	var meta: Dictionary = _parse_header(frame)
	if meta.is_empty():
		return {}
	var payload: PackedByteArray = frame.slice(HEADER_BYTES)
	meta["payload"] = payload
	meta["frame_bytes"] = frame.size()
	return meta


static func _parse_header(frame: PackedByteArray) -> Dictionary:
	var reader := ByteReader.new(frame)
	if reader.read_u8() != MAGIC or reader.read_u8() != WIRE_VERSION:
		return {}
	var flags: int = reader.read_u8()
	if (flags & FLAG_RESERVED) != 0:
		return {}
	var viewer: int = reader.read_u8()
	var seq: int = reader.read_u32()
	var tick: int = reader.read_u32()
	var elapsed_ds: int = reader.read_u32()
	var base_seq: int = reader.read_u32()
	var chunk_index: int = reader.read_u8()
	var chunk_count: int = reader.read_u8()
	var winner_player: int = reader.read_u8()
	var winner_team: int = reader.read_u8()
	if reader.pos != HEADER_BYTES:
		return {}
	if viewer < 0 or viewer > MAX_PLAYERS or seq < 1 or seq > MAX_ID:
		return {}
	if tick < 0 or tick > MAX_ID or elapsed_ds < 0 or elapsed_ds > MAX_ELAPSED_DS:
		return {}
	if base_seq > MAX_ID or winner_player > MAX_PLAYERS or winner_team > MAX_PLAYERS:
		return {}
	var delta: bool = (flags & FLAG_DELTA) != 0
	if delta and (base_seq < 1 or base_seq >= seq):
		return {}
	if not delta and base_seq != 0:
		return {}
	if chunk_count < 1 or chunk_count > MAX_CHUNKS or chunk_index < 0 or chunk_index >= chunk_count:
		return {}
	var has_winner: bool = (flags & FLAG_WINNER) != 0
	if not has_winner and (winner_player != 0 or winner_team != 0):
		return {}
	if not has_winner:
		winner_player = 0
		winner_team = 0
	return {
		"delta": delta, "viewer": viewer, "seq": seq, "tick": tick,
		"elapsed": float(elapsed_ds) * 0.1, "base_seq": base_seq,
		"chunk_index": chunk_index, "chunk_count": chunk_count,
		"winner_player": winner_player, "winner_team": winner_team,
		"has_winner": has_winner, "territory": (flags & FLAG_TERRITORY) != 0,
		"extended": (flags & FLAG_EXTENDED) != 0,
		"hero_rpg": (flags & FLAG_HERO_RPG) != 0,
	}


## Encodes a full (empty base) or delta viewer state into 1..MAX_CHUNKS
## envelopes. `meta` carries seq, tick, elapsed, viewer, winner ids, territory
## flag, base_seq plus `resource_upserts` / `resource_removals`. Returns [] when
## the frame cannot be represented (oversized).
static func encode(meta: Dictionary, new_state: Dictionary, base_state: Dictionary) -> Array[Dictionary]:
	var delta: bool = not base_state.is_empty()
	var effective_meta: Dictionary = meta.duplicate()
	var hero_rpg: bool = not bool(meta.get("legacy_format", false)) and (
		bool(meta.get("hero_rpg", false)) or _state_has_hero_rpg(new_state)
	)
	effective_meta["hero_rpg"] = hero_rpg
	var payload: PackedByteArray = _encode_payload(effective_meta, new_state, base_state, delta)
	if payload.size() > MAX_CHUNK_BYTES * MAX_CHUNKS:
		return [] as Array[Dictionary]
	var chunk_count: int = maxi(1, ceili(float(payload.size()) / float(MAX_CHUNK_BYTES)))
	var envelopes: Array[Dictionary] = []
	for chunk_index: int in range(chunk_count):
		var start: int = chunk_index * MAX_CHUNK_BYTES
		var end: int = mini(start + MAX_CHUNK_BYTES, payload.size())
		var chunk: PackedByteArray = payload.slice(start, end) if start < end else PackedByteArray()
		var frame: PackedByteArray = _encode_header(effective_meta, delta, chunk_index, chunk_count, chunk)
		envelopes.append({"kind": ENVELOPE_KIND, "v": ENVELOPE_VERSION, "f": frame})
	return envelopes


static func _encode_header(
	meta: Dictionary, delta: bool, chunk_index: int, chunk_count: int, chunk: PackedByteArray
) -> PackedByteArray:
	var flags: int = FLAG_DELTA if delta else 0
	var winner_player: int = clampi(int(meta.get("winner_player", 0)), 0, MAX_PLAYERS)
	var winner_team: int = clampi(int(meta.get("winner_team", 0)), 0, MAX_PLAYERS)
	if bool(meta.get("has_winner", false)) and (winner_player > 0 or winner_team > 0):
		flags |= FLAG_WINNER
	else:
		winner_player = 0
		winner_team = 0
	if bool(meta.get("territory", false)):
		flags |= FLAG_TERRITORY
	# New frames always carry the additive semantic fields; decoders accept old
	# frames without FLAG_EXTENDED and fill defaults. `legacy_format` emits the
	# pre-extension layout (tests/backward compatibility).
	if not bool(meta.get("legacy_format", false)):
		flags |= FLAG_EXTENDED
	if bool(meta.get("hero_rpg", false)) and not bool(meta.get("legacy_format", false)):
		flags |= FLAG_HERO_RPG
	var elapsed: float = float(meta.get("elapsed", 0.0))
	if not is_finite(elapsed) or elapsed < 0.0:
		elapsed = 0.0
	var elapsed_ds: int = clampi(int(roundf(elapsed * 10.0)), 0, MAX_ELAPSED_DS)
	var seq: int = clampi(int(meta.get("seq", 1)), 1, MAX_ID)
	var base_seq: int = int(meta.get("base_seq", 0)) if delta else 0
	if delta:
		base_seq = clampi(base_seq, 1, maxi(seq - 1, 1))
	var buf := StreamPeerBuffer.new()
	buf.put_u8(MAGIC)
	buf.put_u8(WIRE_VERSION)
	buf.put_u8(flags)
	buf.put_u8(clampi(int(meta.get("viewer", 0)), 0, MAX_PLAYERS))
	buf.put_u32(seq)
	buf.put_u32(clampi(int(meta.get("tick", 0)), 0, MAX_ID))
	buf.put_u32(elapsed_ds)
	buf.put_u32(base_seq)
	buf.put_u8(chunk_index)
	buf.put_u8(chunk_count)
	buf.put_u8(winner_player)
	buf.put_u8(winner_team)
	buf.put_data(chunk)
	return buf.data_array


static func _encode_payload(
	meta: Dictionary, new_state: Dictionary, base_state: Dictionary, delta: bool
) -> PackedByteArray:
	var players: Dictionary = _normalize_players(new_state.get("players", {}))
	var base_players: Dictionary = _normalize_players(base_state.get("players", {}))
	var entities: Dictionary = _normalize_entities(new_state.get("entities", {}))
	var base_entities: Dictionary = _normalize_entities(base_state.get("entities", {}))
	var sites: Dictionary = _normalize_sites(new_state.get("sites", {}))
	var base_sites: Dictionary = _normalize_sites(base_state.get("sites", {}))
	var relic_records: Array[Dictionary] = SkirmishWireRelics.normalize(new_state.get("relic_pickups", []))
	var base_relics: Array[Dictionary] = SkirmishWireRelics.normalize(base_state.get("relic_pickups", []))
	var territory: bool = bool(meta.get("territory", false))
	var extended: bool = not bool(meta.get("legacy_format", false))
	var hero_rpg: bool = bool(meta.get("hero_rpg", false)) and extended
	var write_relics: bool = extended and (
		not SkirmishWireRelics.lists_equal(relic_records, base_relics) if delta else not relic_records.is_empty()
	)
	# --- diff plans ---
	var player_ids: Array[int] = []
	var meta_ids: Array[int] = []
	for raw_id: Variant in players.keys():
		var pid: int = int(raw_id)
		var core_same: bool = delta and base_players.has(pid) \
			and _player_equal(players[pid] as Dictionary, base_players[pid] as Dictionary)
		if not core_same:
			player_ids.append(pid)
		if delta and base_players.has(pid) \
				and _player_meta_equal(players[pid] as Dictionary, base_players[pid] as Dictionary):
			continue
		meta_ids.append(pid)
	player_ids.sort()
	meta_ids.sort()
	var full_entities: Array[Dictionary] = []
	var update_ops: Array[Dictionary] = []
	var removed_entities: Array[int] = []
	var entity_ids: Array = entities.keys()
	entity_ids.sort()
	for raw_id: Variant in entity_ids:
		var eid: int = int(raw_id)
		var entry: Dictionary = entities[eid] as Dictionary
		if not delta or not base_entities.has(eid):
			full_entities.append(entry)
			continue
		var base_entry: Dictionary = base_entities[eid] as Dictionary
		if _identity_changed(entry, base_entry):
			full_entities.append(entry)
			continue
		var mask: int = 0
		if (
			int(entry["xq"]) != int(base_entry["xq"]) or int(entry["yq"]) != int(base_entry["yq"])
			or int(entry["zq"]) != int(base_entry["zq"])
		):
			mask |= UPDATE_MASK_POS
		if int(entry["hq"]) != int(base_entry["hq"]) or int(entry["mq"]) != int(base_entry["mq"]):
			mask |= UPDATE_MASK_HEALTH
		if (entry["state"] as StringName) != (base_entry["state"] as StringName):
			mask |= UPDATE_MASK_STATE
		if int(entry["cbyte"]) != int(base_entry["cbyte"]):
			mask |= UPDATE_MASK_CONSTRUCTION
		if extended and int(entry["yaw_q"]) != int(base_entry["yaw_q"]):
			mask |= UPDATE_MASK_YAW
		if extended and bool(entry["mounted"]) != bool(base_entry["mounted"]):
			mask |= UPDATE_MASK_MOUNTED
		if extended and bool(entry["building"]) and _queue_differs(entry, base_entry):
			mask |= UPDATE_MASK_QUEUE
		if mask != 0:
			update_ops.append({"id": eid, "mask": mask, "entry": entry})
	if delta:
		var base_ids: Array = base_entities.keys()
		base_ids.sort()
		for raw_id: Variant in base_ids:
			if not entities.has(int(raw_id)):
				removed_entities.append(int(raw_id))
	var site_ids: Array[String] = []
	for raw_site: Variant in sites.keys():
		var sid: String = String(raw_site)
		if delta and base_sites.has(sid) and _site_equal(sites[sid] as Dictionary, base_sites[sid] as Dictionary):
			continue
		site_ids.append(sid)
	site_ids.sort()
	# --- string table ---
	var strings: Dictionary = {}
	for pid: int in player_ids:
		strings[String((players[pid] as Dictionary)["age"])] = true
	if extended:
		for pid: int in meta_ids:
			strings[String((players[pid] as Dictionary)["research_id"])] = true
			var skill_cds: Variant = (players[pid] as Dictionary).get("hero_skill_cooldowns", [])
			if skill_cds is Array:
				for raw_skill: Variant in skill_cds as Array:
					if raw_skill is Dictionary:
						strings[String((raw_skill as Dictionary).get("ability_id", &""))] = true
	if hero_rpg:
		for raw_id: Variant in players.keys():
			var relic_text: String = _clean_text((players[raw_id] as Dictionary).get("hero_relic_id", &""))
			if not relic_text.is_empty():
				strings[relic_text] = true
	for entry: Dictionary in full_entities:
		strings[String(entry["def_id"])] = true
		strings[String(entry["state"])] = true
		if extended and bool(entry["building"]) and int(entry["queue_count"]) > 0:
			strings[String(entry["queue_unit_id"])] = true
	for op: Dictionary in update_ops:
		var entry: Dictionary = op["entry"] as Dictionary
		var mask: int = int(op["mask"])
		if (mask & UPDATE_MASK_STATE) != 0:
			strings[String(entry["state"])] = true
		if extended and (mask & UPDATE_MASK_QUEUE) != 0 and int(entry["queue_count"]) > 0:
			strings[String(entry["queue_unit_id"])] = true
	for sid: String in site_ids:
		strings[sid] = true
	if extended:
		var detail_entries: Array = entities.values()
		for raw_entry: Variant in detail_entries:
			if raw_entry is Dictionary:
				SkirmishWireDetails.collect_strings(raw_entry as Dictionary, strings)
	if write_relics:
		SkirmishWireRelics.collect_strings(relic_records, strings)
	var table: Array[String] = []
	for key: String in strings.keys():
		if not key.is_empty():
			table.append(key)
	table.sort()
	if table.size() > MAX_STRINGS:
		table.resize(MAX_STRINGS)
	var index_of: Dictionary = {}
	for index: int in range(table.size()):
		index_of[table[index]] = index
	var buf := StreamPeerBuffer.new()
	# 1. string table
	buf.put_u8(table.size())
	for text: String in table:
		var bytes: PackedByteArray = text.to_ascii_buffer()
		buf.put_u8(bytes.size())
		buf.put_data(bytes)
	# 2. players (core economy/age/score; meta lives in section 6)
	buf.put_u8(player_ids.size())
	for pid: int in player_ids:
		var p: Dictionary = players[pid] as Dictionary
		buf.put_u8(pid)
		buf.put_u32(int(p["wood"]))
		buf.put_u32(int(p["stone"]))
		buf.put_u32(int(p["gold"]))
		buf.put_u32(int(p["food"]))
		buf.put_u32(int(p["score"]))
		buf.put_u8(int(index_of.get(String(p["age"]), 0)) if not String(p["age"]).is_empty() else 0)
		buf.put_u8(1 if bool(p["eliminated"]) else 0)
	# 3. entities (extended: yaw, mounted flag, building queue summary)
	if not delta:
		buf.put_u16(full_entities.size())
		for entry: Dictionary in full_entities:
			_write_full_entity(buf, entry, index_of, extended)
	else:
		buf.put_u16(full_entities.size())
		for entry: Dictionary in full_entities:
			_write_full_entity(buf, entry, index_of, extended)
		buf.put_u16(update_ops.size())
		for op: Dictionary in update_ops:
			var entry: Dictionary = op["entry"] as Dictionary
			var mask: int = int(op["mask"])
			_write_varint(buf, int(op["id"]))
			buf.put_u8(mask)
			if (mask & UPDATE_MASK_POS) != 0:
				_write_position(buf, entry)
			if (mask & UPDATE_MASK_HEALTH) != 0:
				buf.put_u16(int(entry["hq"]))
				buf.put_u16(int(entry["mq"]))
			if (mask & UPDATE_MASK_STATE) != 0:
				buf.put_u8(int(index_of.get(String(entry["state"]), 0)))
			if (mask & UPDATE_MASK_CONSTRUCTION) != 0:
				buf.put_u8(int(entry["cbyte"]))
			if extended and (mask & UPDATE_MASK_YAW) != 0:
				buf.put_u8(int(entry["yaw_q"]))
			if extended and (mask & UPDATE_MASK_MOUNTED) != 0:
				buf.put_u8(1 if bool(entry["mounted"]) else 0)
			if extended and (mask & UPDATE_MASK_QUEUE) != 0:
				_write_queue(buf, entry, index_of)
		buf.put_u16(removed_entities.size())
		for eid: int in removed_entities:
			_write_varint(buf, eid)
	# 4. resources (idempotent upserts/removals relative to the viewer's cache)
	var upserts: Array[Dictionary] = _normalize_resources(meta.get("resource_upserts", []))
	buf.put_u8(upserts.size())
	for node: Dictionary in upserts:
		_write_varint(buf, int(node["id"]))
		buf.put_u8(int(node["kind_code"]))
		buf.put_u16(int(node["xq"]) + POS_BIAS)
		buf.put_u16(int(node["yq"]) + POS_BIAS)
		buf.put_u16(int(node["zq"]) + POS_BIAS)
		buf.put_u16(int(node["remaining"]))
		buf.put_u8(int(node["flags"]))
	var removals: Array[int] = _normalize_resource_removals(meta.get("resource_removals", []), upserts)
	buf.put_u8(removals.size())
	for rid: int in removals:
		_write_varint(buf, rid)
	# 5. sites (territory objectives; global, never fog filtered)
	if territory:
		buf.put_u8(site_ids.size())
		for sid: String in site_ids:
			var site: Dictionary = sites[sid] as Dictionary
			buf.put_u8(int(index_of.get(sid, 0)))
			buf.put_u8(int(site["owner_team"]))
			buf.put_u8(int(site["capturing_team"]))
			buf.put_u8(int(site["progress_byte"]))
			buf.put_u8(1 if bool(site["contested"]) else 0)
			buf.put_u16(int(site["xq"]) + POS_BIAS)
			buf.put_u16(int(site["zq"]) + POS_BIAS)
	if extended:
		# 6. player meta: population, age-advance progress/remaining, active research
		buf.put_u8(meta_ids.size())
		for pid: int in meta_ids:
			var p: Dictionary = players[pid] as Dictionary
			buf.put_u8(pid)
			_write_varint(buf, int(p["pop_used"]))
			_write_varint(buf, int(p["pop_cap"]))
			var advancing: bool = bool(p["age_advancing"])
			buf.put_u8(1 if advancing else 0)
			if advancing:
				buf.put_u8(construction_to_byte(float(p["age_progress"])))
				buf.put_u16(remaining_to_ds(float(p["age_remaining"])))
			var research_id: String = String(p["research_id"])
			var researching: bool = not research_id.is_empty()
			var research_mask: int = clampi(int(p.get("researched_mask", 0)), 0, 4294967295)
			var skill_cds: Array = p.get("hero_skill_cooldowns", []) as Array
			buf.put_u8(
				(1 if researching else 0) | (2 if research_mask != 0 else 0)
				| (4 if not skill_cds.is_empty() else 0)
			)
			if researching:
				buf.put_u8(int(index_of.get(research_id, 0)))
				buf.put_u8(construction_to_byte(float(p["research_progress"])))
				buf.put_u16(remaining_to_ds(float(p["research_remaining"])))
			if research_mask != 0:
				buf.put_u32(research_mask)
			if not skill_cds.is_empty():
				buf.put_u8(mini(skill_cds.size(), SkirmishWireDetails.MAX_HERO_SKILLS))
				for raw_skill: Variant in skill_cds:
					var skill: Dictionary = raw_skill as Dictionary
					var skill_id: String = String(skill.get("ability_id", &""))
					buf.put_u8(int(index_of.get(skill_id, 0)))
					buf.put_u16(SkirmishWireDetails.cooldown_to_ds(float(skill.get("cooldown_remaining", 0.0))))
	if hero_rpg:
		# 7. hero RPG per-player compact fields: level, xp into level, active relic.
		var hero_meta_ids: Array[int] = []
		for raw_id: Variant in players.keys():
			hero_meta_ids.append(int(raw_id))
		hero_meta_ids.sort()
		buf.put_u8(hero_meta_ids.size())
		for pid: int in hero_meta_ids:
			var hp: Dictionary = players[pid] as Dictionary
			buf.put_u8(pid)
			buf.put_u8(clampi(int(hp.get("hero_level", 0)), 0, MAX_HERO_LEVEL))
			_write_varint(buf, clampi(int(hp.get("hero_xp", 0)), 0, MAX_STAT))
			var relic_id_text: String = _clean_text(hp.get("hero_relic_id", &""))
			var relic_index: int = 0
			if not relic_id_text.is_empty():
				relic_index = int(index_of.get(relic_id_text, -1)) + 1
			buf.put_u8(clampi(relic_index, 0, 255))
	if extended:
		SkirmishWireDetails.write_section(buf, entities, base_entities, delta, index_of)
	if write_relics:
		SkirmishWireRelics.write_section(buf, relic_records, index_of)
	return buf.data_array


static func _queue_differs(entry: Dictionary, base_entry: Dictionary) -> bool:
	for key: String in ["queue_count", "queue_unit_id", "queue_progress_byte"]:
		if entry[key] != base_entry[key]:
			return true
	return false


static func _write_queue(buf: StreamPeerBuffer, entry: Dictionary, index_of: Dictionary) -> void:
	var count: int = int(entry["queue_count"])
	buf.put_u8(count)
	if count > 0:
		buf.put_u8(int(index_of.get(String(entry["queue_unit_id"]), 0)))
		buf.put_u8(int(entry["queue_progress_byte"]))
	else:
		buf.put_u8(0)
		buf.put_u8(0)


static func _write_full_entity(buf: StreamPeerBuffer, entry: Dictionary, index_of: Dictionary, extended: bool) -> void:
	var flags: int = ENTITY_FLAG_BUILDING if bool(entry["building"]) else 0
	if extended and bool(entry["mounted"]):
		flags |= ENTITY_FLAG_MOUNTED
	var building: bool = bool(entry["building"])
	buf.put_u8(flags)
	_write_varint(buf, int(entry["id"]))
	buf.put_u8(int(entry["owner"]))
	buf.put_u8(int(index_of.get(String(entry["def_id"]), 0)))
	buf.put_u8(int(index_of.get(String(entry["state"]), 0)))
	_write_position(buf, entry)
	buf.put_u16(int(entry["hq"]))
	buf.put_u16(int(entry["mq"]))
	buf.put_u8(int(entry["cbyte"]))
	if extended:
		buf.put_u8(int(entry["yaw_q"]))
		if building:
			_write_queue(buf, entry, index_of)


static func _write_position(buf: StreamPeerBuffer, entry: Dictionary) -> void:
	buf.put_u16(int(entry["xq"]) + POS_BIAS)
	buf.put_u16(int(entry["yq"]) + POS_BIAS)
	buf.put_u16(int(entry["zq"]) + POS_BIAS)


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


static func _clean_text(raw: Variant, max_length: int = MAX_STRING_LENGTH) -> String:
	var text: String = ""
	if raw is String or raw is StringName:
		text = String(raw).strip_edges().to_lower()
	if text.length() > max_length:
		text = text.substr(0, max_length)
	var cleaned: String = ""
	for index: int in range(text.length()):
		var code: int = text.unicode_at(index)
		var ok: bool = (code >= 97 and code <= 122) or (code >= 48 and code <= 57) or code == 46 or code == 95 or code == 45
		if ok:
			cleaned += String.chr(code)
	return cleaned


static func _normalize_players(raw: Variant) -> Dictionary:
	var result: Dictionary = {}
	if not (raw is Dictionary):
		return result
	for raw_key: Variant in (raw as Dictionary).keys():
		var pid: int = int(raw_key)
		if pid < 1 or pid > MAX_PLAYERS or result.has(pid):
			continue
		var entry_value: Variant = (raw as Dictionary)[raw_key]
		if not (entry_value is Dictionary):
			continue
		var entry: Dictionary = entry_value as Dictionary
		var research_id: String = _clean_text(entry.get("research_id", &""))
		var hero_relic_id: String = _clean_text(entry.get("hero_relic_id", &""))
		result[pid] = {
			"wood": clampi(int(entry.get("wood", 0)), 0, MAX_STAT),
			"stone": clampi(int(entry.get("stone", 0)), 0, MAX_STAT),
			"gold": clampi(int(entry.get("gold", 0)), 0, MAX_STAT),
			"food": clampi(int(entry.get("food", 0)), 0, MAX_STAT),
			"age": StringName(_clean_text(entry.get("age", &""))),
			"score": clampi(int(entry.get("score", 0)), 0, MAX_STAT),
			"eliminated": bool(entry.get("eliminated", false)),
			"pop_used": clampi(int(entry.get("pop_used", 0)), 0, MAX_STAT),
			"pop_cap": clampi(int(entry.get("pop_cap", 0)), 0, MAX_STAT),
			"age_advancing": bool(entry.get("age_advancing", false)),
			"age_progress": _fraction(entry.get("age_progress", 0.0)),
			"age_remaining": _remaining(entry.get("age_remaining", 0.0)),
			"research_id": StringName(research_id),
			"research_progress": _fraction(entry.get("research_progress", 0.0)),
			"research_remaining": _remaining(entry.get("research_remaining", 0.0)),
			"hero_level": clampi(int(entry.get("hero_level", 0)), 0, MAX_HERO_LEVEL),
			"hero_xp": clampi(int(entry.get("hero_xp", 0)), 0, MAX_STAT),
			"hero_relic_id": StringName(hero_relic_id),
			"researched_mask": clampi(int(entry.get("researched_mask", 0)), 0, 4294967295),
			"hero_skill_cooldowns": SkirmishWireDetails.normalize_hero_skills(
				entry.get("hero_skill_cooldowns", [])
			),
		}
	return result


static func _state_has_hero_rpg(state: Dictionary) -> bool:
	var players_raw: Variant = state.get("players", {})
	var entries: Array = []
	if players_raw is Dictionary:
		for value: Variant in (players_raw as Dictionary).values():
			entries.append(value)
	elif players_raw is Array:
		entries.assign(players_raw as Array)
	for raw_entry: Variant in entries:
		if not (raw_entry is Dictionary):
			continue
		var entry: Dictionary = raw_entry as Dictionary
		if entry.has("hero_level") or entry.has("hero_xp") or entry.has("hero_relic_id"):
			return true
	return false


static func _fraction(raw: Variant) -> float:
	var value: float = float(raw) if (raw is int or raw is float) else 0.0
	if not is_finite(value):
		return 0.0
	return clampf(value, 0.0, 1.0)


static func _remaining(raw: Variant) -> float:
	var value: float = float(raw) if (raw is int or raw is float) else 0.0
	if not is_finite(value) or value <= 0.0:
		return 0.0
	return minf(value, MAX_REMAINING_SECONDS)


static func _entity_entries(raw: Variant) -> Array:
	var entries: Array = []
	if raw is Dictionary:
		for value: Variant in (raw as Dictionary).values():
			entries.append(value)
	elif raw is Array:
		entries.assign(raw as Array)
	return entries


static func _normalize_entities(raw: Variant) -> Dictionary:
	var result: Dictionary = {}
	for item: Variant in _entity_entries(raw):
		if not (item is Dictionary):
			continue
		var e: Dictionary = item as Dictionary
		var eid: int = int(e.get("id", 0))
		if eid < 1 or eid > MAX_ID or result.has(eid):
			continue
		var def_id: String = _clean_text(e.get("def_id", &""))
		if def_id.is_empty():
			continue
		var state_text: String = _clean_text(e.get("state", &"idle"))
		if state_text.is_empty():
			state_text = "idle"
		var kind_text: String = _clean_text(e.get("kind", &"unit"))
		var owner: int = clampi(int(e.get("owner", 0)), 0, MAX_PLAYERS)
		var mq: int = maxi(1, health_to_q(float(e.get("max_health", 1.0))))
		var hq: int = clampi(health_to_q(float(e.get("health", 0.0))), 0, mq)
		var is_building: bool = kind_text == "building"
		var queue_count: int = 0
		var queue_unit: String = ""
		var queue_progress: int = 0
		if is_building:
			queue_count = clampi(int(e.get("queue_count", 0)), 0, MAX_QUEUE_COUNT)
			if queue_count > 0:
				queue_unit = _clean_text(e.get("queue_unit_id", &""))
				if queue_unit.is_empty():
					queue_count = 0
				else:
					queue_progress = construction_to_byte(float(e.get("queue_progress", 0.0)))
		var normalized: Dictionary = {
			"id": eid, "building": is_building, "owner": owner,
			"def_id": StringName(def_id), "state": StringName(state_text),
			"xq": position_to_q(float(e.get("x", 0.0))),
			"yq": position_to_q(float(e.get("y", 0.0))),
			"zq": position_to_q(float(e.get("z", 0.0))),
			"hq": hq, "mq": mq, "cbyte": construction_to_byte(float(e.get("construction", 1.0))),
			"yaw_q": yaw_to_q(float(e.get("yaw", 0.0))),
			"mounted": bool(e.get("mounted", false)),
			"queue_count": queue_count,
			"queue_unit_id": StringName(queue_unit),
			"queue_progress_byte": queue_progress,
		}
		SkirmishWireDetails.normalize_into(normalized, e)
		result[eid] = normalized
	return result


static func _site_entries(raw: Variant) -> Array:
	var entries: Array = []
	if raw is Dictionary:
		for value: Variant in (raw as Dictionary).values():
			entries.append(value)
	elif raw is Array:
		entries.assign(raw as Array)
	return entries


static func _normalize_sites(raw: Variant) -> Dictionary:
	var result: Dictionary = {}
	for item: Variant in _site_entries(raw):
		if not (item is Dictionary):
			continue
		var s: Dictionary = item as Dictionary
		var sid: String = _clean_text(s.get("site_id", &""))
		if sid.is_empty() or result.has(sid):
			continue
		result[sid] = {
			"site_id": StringName(sid),
			"xq": position_to_q(float(s.get("x", 0.0))),
			"zq": position_to_q(float(s.get("z", 0.0))),
			"owner_team": clampi(int(s.get("owner_team", 0)), 0, MAX_PLAYERS),
			"capturing_team": clampi(int(s.get("capturing_team", 0)), 0, MAX_PLAYERS),
			"progress_byte": clampi(int(roundf(clampf(float(s.get("progress", 0.0)), 0.0, 1.0) * 100.0)), 0, 100),
			"contested": bool(s.get("contested", false)),
		}
	return result


static func _resource_kind_code(kind_value: Variant) -> int:
	var kind: StringName = StringName(_clean_text(kind_value))
	return RESOURCE_KIND_CODES.find(kind)


static func _normalize_resources(raw: Variant) -> Array[Dictionary]:
	var by_id: Dictionary = {}
	if raw is Array:
		for item: Variant in raw as Array:
			if not (item is Dictionary):
				continue
			var node: Dictionary = item as Dictionary
			var nid: int = int(node.get("id", 0))
			if nid < 1 or nid > MAX_ID or by_id.has(nid):
				continue
			var kind_code: int = _resource_kind_code(node.get("kind", &""))
			if kind_code < 0:
				continue
			var flags: int = clampi(int(node.get("owner", 0)), 0, MAX_PLAYERS)
			if bool(node.get("carried", false)):
				flags |= 0x10
			by_id[nid] = {
				"id": nid, "kind_code": kind_code,
				"xq": position_to_q(float(node.get("x", 0.0))),
				"yq": position_to_q(float(node.get("y", 0.0))),
				"zq": position_to_q(float(node.get("z", 0.0))),
				"remaining": clampi(int(node.get("remaining", 0)), 0, MAX_REMAINING),
				"flags": flags,
			}
	var ids: Array = by_id.keys()
	ids.sort()
	var result: Array[Dictionary] = []
	for raw_id: Variant in ids:
		if result.size() >= MAX_RES_UPSERTS:
			break
		result.append(by_id[int(raw_id)] as Dictionary)
	return result


static func _normalize_resource_removals(raw: Variant, upserts: Array[Dictionary]) -> Array[int]:
	var present: Dictionary = {}
	for node: Dictionary in upserts:
		present[int(node["id"])] = true
	var unique: Dictionary = {}
	if raw is Array:
		for item: Variant in raw as Array:
			var rid: int = int(item)
			if rid >= 1 and rid <= MAX_ID and not present.has(rid):
				unique[rid] = true
	var ids: Array = unique.keys()
	ids.sort()
	var result: Array[int] = []
	for raw_id: Variant in ids:
		if result.size() >= MAX_RES_REMOVALS:
			break
		result.append(int(raw_id))
	return result


static func _player_equal(a: Dictionary, b: Dictionary) -> bool:
	for key: String in ["wood", "stone", "gold", "food", "score", "eliminated", "age"]:
		if a[key] != b[key]:
			return false
	return true


static func _player_meta_equal(a: Dictionary, b: Dictionary) -> bool:
	for key: String in ["pop_used", "pop_cap", "age_advancing", "research_id", "researched_mask"]:
		if a[key] != b[key]:
			return false
	if construction_to_byte(float(a["age_progress"])) != construction_to_byte(float(b["age_progress"])):
		return false
	if remaining_to_ds(float(a["age_remaining"])) != remaining_to_ds(float(b["age_remaining"])):
		return false
	if construction_to_byte(float(a["research_progress"])) != construction_to_byte(float(b["research_progress"])):
		return false
	if remaining_to_ds(float(a["research_remaining"])) != remaining_to_ds(float(b["research_remaining"])):
		return false
	return SkirmishWireDetails.hero_skills_equal(
		a.get("hero_skill_cooldowns", []), b.get("hero_skill_cooldowns", [])
	)


static func _identity_changed(a: Dictionary, b: Dictionary) -> bool:
	return (
		bool(a["building"]) != bool(b["building"]) or int(a["owner"]) != int(b["owner"])
		or (a["def_id"] as StringName) != (b["def_id"] as StringName)
	)


static func _site_equal(a: Dictionary, b: Dictionary) -> bool:
	for key: String in ["xq", "zq", "owner_team", "capturing_team", "progress_byte", "contested"]:
		if a[key] != b[key]:
			return false
	return true


## Delegates payload decoding to [SkirmishWireDecode] (keeps files small).
static func decode_payload(meta: Dictionary, payload: PackedByteArray, base_state: Dictionary) -> Dictionary:
	return SkirmishWireDecode.decode_payload(meta, payload, base_state)
