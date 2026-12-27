class_name SkirmishWireDecode
extends RefCounted
## Binary snapshot payload decoder for [SkirmishWire]. Validates every length,
## index and value and rebuilds client-shaped state (entities, players, sites,
## resource upserts/removals) from a full payload or from a delta payload plus
## the decoded state of its acknowledged base sequence.

static func _decode_fail(error: StringName) -> Dictionary:
	return {"ok": false, "error": error}


## Decodes one assembled payload (all chunks concatenated). Full payloads need
## no base; delta payloads require [param base_state] (the decoded state of
## [param meta]["base_seq"]). Returns {ok: true, state} with client-shaped
## entries or {ok: false, error}.
static func decode_payload(meta: Dictionary, payload: PackedByteArray, base_state: Dictionary) -> Dictionary:
	var delta: bool = bool(meta.get("delta", false))
	var reader := SkirmishWire.ByteReader.new(payload)
	var table_result: Variant = _read_string_table(reader)
	if table_result == null:
		return _decode_fail(&"bad_strings")
	var table: Array = table_result as Array
	if delta and base_state.is_empty():
		return _decode_fail(&"missing_base")
	var base_players: Dictionary = SkirmishWire._normalize_players(base_state.get("players", {})) if delta else {}
	var base_entities: Dictionary = SkirmishWire._normalize_entities(base_state.get("entities", {})) if delta else {}
	var base_sites: Dictionary = SkirmishWire._normalize_sites(base_state.get("sites", {})) if delta else {}
	if delta and base_players.is_empty():
		return _decode_fail(&"missing_base")
	# --- players ---
	var players: Dictionary = base_players.duplicate(true) if delta else {}
	var player_count: int = reader.read_u8()
	if player_count < 0 or player_count > SkirmishWire.MAX_PLAYERS or (not delta and player_count < 1):
		return _decode_fail(&"bad_players")
	var seen_players: Dictionary = {}
	for _index: int in range(player_count):
		var parsed_player: Variant = _read_player(reader, table)
		if parsed_player == null:
			return _decode_fail(&"bad_players")
		var pid: int = int((parsed_player as Dictionary)["id"])
		if seen_players.has(pid):
			return _decode_fail(&"bad_players")
		seen_players[pid] = true
		players[pid] = (parsed_player as Dictionary)["entry"]
	if players.is_empty() or players.size() > SkirmishWire.MAX_PLAYERS:
		return _decode_fail(&"bad_players")
	# --- entities ---
	var added: Array[Dictionary] = []
	var updates: Array[Dictionary] = []
	var removed: Array[int] = []
	if not delta:
		var count: int = reader.read_u16()
		if count < 0 or count > SkirmishWire.MAX_ENTITIES:
			return _decode_fail(&"bad_entities")
		for _index: int in range(count):
			var entry: Variant = _read_full_entity(reader, table)
			if entry == null:
				return _decode_fail(&"bad_entities")
			added.append(entry as Dictionary)
	else:
		var add_count: int = reader.read_u16()
		if add_count < 0 or add_count > SkirmishWire.MAX_ENTITIES:
			return _decode_fail(&"bad_entities")
		for _index: int in range(add_count):
			var entry: Variant = _read_full_entity(reader, table)
			if entry == null:
				return _decode_fail(&"bad_entities")
			added.append(entry as Dictionary)
		var update_count: int = reader.read_u16()
		if update_count < 0 or update_count > SkirmishWire.MAX_ENTITIES:
			return _decode_fail(&"bad_entities")
		for _index: int in range(update_count):
			var update: Variant = _read_update(reader, table)
			if update == null:
				return _decode_fail(&"bad_entities")
			updates.append(update as Dictionary)
		var remove_count: int = reader.read_u16()
		if remove_count < 0 or remove_count > SkirmishWire.MAX_ENTITIES:
			return _decode_fail(&"bad_entities")
		for _index: int in range(remove_count):
			var rid: int = reader.read_varint()
			if rid < 1 or rid > SkirmishWire.MAX_ID:
				return _decode_fail(&"bad_entities")
			removed.append(rid)
	var entities: Dictionary = base_entities.duplicate(true) if delta else {}
	var touched: Dictionary = {}
	for eid: int in removed:
		if not base_entities.has(eid) or touched.has(eid):
			return _decode_fail(&"bad_entities")
		touched[eid] = true
		entities.erase(eid)
	for entry: Dictionary in added:
		var eid: int = int(entry["id"])
		if touched.has(eid) or (delta and base_entities.has(eid)):
			return _decode_fail(&"bad_entities")
		touched[eid] = true
		entities[eid] = entry
	for update: Dictionary in updates:
		var eid: int = int(update["id"])
		if not entities.has(eid) or touched.has(eid):
			return _decode_fail(&"bad_entities")
		touched[eid] = true
		var merged: Dictionary = (entities[eid] as Dictionary).duplicate(true)
		var mask: int = int(update["mask"])
		if (mask & 1) != 0:
			merged["xq"] = int(update["xq"])
			merged["yq"] = int(update["yq"])
			merged["zq"] = int(update["zq"])
		if (mask & 2) != 0:
			merged["hq"] = int(update["hq"])
			merged["mq"] = int(update["mq"])
		if (mask & 4) != 0:
			merged["state"] = update["state"]
		if (mask & 8) != 0:
			merged["cbyte"] = int(update["cbyte"])
		entities[eid] = merged
	if entities.size() > SkirmishWire.MAX_ENTITIES:
		return _decode_fail(&"bad_entities")
	# --- resources ---
	var upserts: Array[Dictionary] = []
	var upsert_count: int = reader.read_u8()
	if upsert_count < 0 or upsert_count > SkirmishWire.MAX_RES_UPSERTS:
		return _decode_fail(&"bad_resources")
	var seen_res: Dictionary = {}
	for _index: int in range(upsert_count):
		var node: Variant = _read_resource(reader)
		if node == null:
			return _decode_fail(&"bad_resources")
		var nid: int = int((node as Dictionary)["id"])
		if seen_res.has(nid):
			return _decode_fail(&"bad_resources")
		seen_res[nid] = true
		upserts.append(node as Dictionary)
	var resource_removals: Array[int] = []
	var removal_count: int = reader.read_u8()
	if removal_count < 0 or removal_count > SkirmishWire.MAX_RES_REMOVALS:
		return _decode_fail(&"bad_resources")
	for _index: int in range(removal_count):
		var rid: int = reader.read_varint()
		if rid < 1 or rid > SkirmishWire.MAX_ID or seen_res.has(rid) or resource_removals.has(rid):
			return _decode_fail(&"bad_resources")
		resource_removals.append(rid)
	# --- sites ---
	var sites: Dictionary = base_sites.duplicate(true) if delta else {}
	if bool(meta.get("territory", false)):
		var site_count: int = reader.read_u8()
		if site_count < 0 or site_count > SkirmishWire.MAX_SITES:
			return _decode_fail(&"bad_sites")
		var seen_sites: Dictionary = {}
		for _index: int in range(site_count):
			var site: Variant = _read_site(reader, table)
			if site == null:
				return _decode_fail(&"bad_sites")
			var sid: String = String((site as Dictionary)["site_id"])
			if sid.is_empty() or seen_sites.has(sid):
				return _decode_fail(&"bad_sites")
			seen_sites[sid] = true
			sites[sid] = site
	if reader.pos < 0 or reader.remaining() != 0:
		return _decode_fail(&"trailing_bytes")
	var client_entities: Dictionary = {}
	for raw_id: Variant in entities.keys():
		var normalized: Dictionary = entities[raw_id] as Dictionary
		client_entities[int(raw_id)] = _entity_to_client(normalized)
	return {
		"ok": true,
		"state": {
			"players": _players_to_client(players),
			"entities": client_entities,
			"sites": _sites_to_client(sites),
			"resource_upserts": upserts,
			"resource_removals": resource_removals,
		},
	}


static func _read_string_table(reader: SkirmishWire.ByteReader) -> Variant:
	var count: int = reader.read_u8()
	if count < 0 or count > SkirmishWire.MAX_STRINGS:
		return null
	var table: Array[String] = []
	for _index: int in range(count):
		var length: int = reader.read_u8()
		if length < 1 or length > SkirmishWire.MAX_STRING_LENGTH:
			return null
		var text: String = reader.read_text(length)
		if reader.pos < 0 or SkirmishWire._clean_text(text) != text:
			return null
		table.append(text)
	return table


static func _table_text(table: Array, index: int) -> String:
	if index < 0 or index >= table.size():
		return ""
	return String(table[index])


static func _read_player(reader: SkirmishWire.ByteReader, table: Array) -> Variant:
	var pid: int = reader.read_u8()
	var wood: int = reader.read_u32()
	var stone: int = reader.read_u32()
	var gold: int = reader.read_u32()
	var food: int = reader.read_u32()
	var score: int = reader.read_u32()
	var age_index: int = reader.read_u8()
	var flags: int = reader.read_u8()
	if reader.pos < 0 or pid < 1 or pid > SkirmishWire.MAX_PLAYERS:
		return null
	if wood < 0 or wood > SkirmishWire.MAX_STAT or stone < 0 or stone > SkirmishWire.MAX_STAT or gold < 0 or gold > SkirmishWire.MAX_STAT:
		return null
	if food < 0 or food > SkirmishWire.MAX_STAT or score < 0 or score > SkirmishWire.MAX_STAT:
		return null
	if age_index < 0 or age_index >= table.size() or flags < 0 or flags > 1:
		return null
	return {
		"id": pid,
		"entry": {
			"wood": wood, "stone": stone, "gold": gold, "food": food,
			"age": StringName(_table_text(table, age_index)), "score": score,
			"eliminated": flags == 1,
		},
	}


static func _read_position_q(reader: SkirmishWire.ByteReader) -> Vector3i:
	var xq: int = reader.read_u16() - SkirmishWire.POS_BIAS
	var yq: int = reader.read_u16() - SkirmishWire.POS_BIAS
	var zq: int = reader.read_u16() - SkirmishWire.POS_BIAS
	if reader.pos < 0:
		return Vector3i(999999, 0, 0)
	if absi(xq) > 20480 or absi(yq) > 20480 or absi(zq) > 20480:
		return Vector3i(999999, 0, 0)
	return Vector3i(xq, yq, zq)


static func _read_full_entity(reader: SkirmishWire.ByteReader, table: Array) -> Variant:
	var flags: int = reader.read_u8()
	var eid: int = reader.read_varint()
	var owner: int = reader.read_u8()
	var def_index: int = reader.read_u8()
	var state_index: int = reader.read_u8()
	var pos: Vector3i = _read_position_q(reader)
	var hq: int = reader.read_u16()
	var mq: int = reader.read_u16()
	var cbyte: int = reader.read_u8()
	if reader.pos < 0 or flags < 0 or flags > 1:
		return null
	if eid < 1 or eid > SkirmishWire.MAX_ID or owner < 0 or owner > SkirmishWire.MAX_PLAYERS:
		return null
	if absi(pos.x) > 20480:
		return null
	var def_id: String = _table_text(table, def_index)
	var state_text: String = _table_text(table, state_index)
	if def_id.is_empty() or state_text.is_empty():
		return null
	if mq < 1 or hq < 0 or hq > mq or cbyte < 0 or cbyte > 100:
		return null
	return {
		"id": eid, "building": flags == 1, "owner": owner,
		"def_id": StringName(def_id), "state": StringName(state_text),
		"xq": pos.x, "yq": pos.y, "zq": pos.z, "hq": hq, "mq": mq, "cbyte": cbyte,
	}


static func _read_update(reader: SkirmishWire.ByteReader, table: Array) -> Variant:
	var eid: int = reader.read_varint()
	var mask: int = reader.read_u8()
	if reader.pos < 0 or eid < 1 or eid > SkirmishWire.MAX_ID or mask < 1 or mask > 15:
		return null
	var update: Dictionary = {"id": eid, "mask": mask}
	if (mask & 1) != 0:
		var pos: Vector3i = _read_position_q(reader)
		if absi(pos.x) > 20480:
			return null
		update["xq"] = pos.x
		update["yq"] = pos.y
		update["zq"] = pos.z
	if (mask & 2) != 0:
		var hq: int = reader.read_u16()
		var mq: int = reader.read_u16()
		if reader.pos < 0 or mq < 1 or hq < 0 or hq > mq:
			return null
		update["hq"] = hq
		update["mq"] = mq
	if (mask & 4) != 0:
		var state_index: int = reader.read_u8()
		var state_text: String = _table_text(table, state_index)
		if reader.pos < 0 or state_text.is_empty():
			return null
		update["state"] = StringName(state_text)
	if (mask & 8) != 0:
		var cbyte: int = reader.read_u8()
		if reader.pos < 0 or cbyte < 0 or cbyte > 100:
			return null
		update["cbyte"] = cbyte
	return update


static func _read_resource(reader: SkirmishWire.ByteReader) -> Variant:
	var nid: int = reader.read_varint()
	var kind_code: int = reader.read_u8()
	var pos: Vector3i = _read_position_q(reader)
	var remaining: int = reader.read_u16()
	var flags: int = reader.read_u8()
	if reader.pos < 0 or nid < 1 or nid > SkirmishWire.MAX_ID:
		return null
	if kind_code < 0 or kind_code >= SkirmishWire.RESOURCE_KIND_CODES.size() or absi(pos.x) > 20480:
		return null
	if remaining < 0 or remaining > SkirmishWire.MAX_REMAINING or flags < 0 or (flags & 0xE0) != 0:
		return null
	var owner: int = flags & 0x0F
	if owner > SkirmishWire.MAX_PLAYERS:
		return null
	return {
		"id": nid, "kind": SkirmishWire.RESOURCE_KIND_CODES[kind_code],
		"x": SkirmishWire.q_to_position(pos.x), "y": SkirmishWire.q_to_position(pos.y), "z": SkirmishWire.q_to_position(pos.z),
		"remaining": remaining, "owner": owner, "carried": (flags & 0x10) != 0,
	}


static func _read_site(reader: SkirmishWire.ByteReader, table: Array) -> Variant:
	var id_index: int = reader.read_u8()
	var owner_team: int = reader.read_u8()
	var capturing_team: int = reader.read_u8()
	var progress_byte: int = reader.read_u8()
	var flags: int = reader.read_u8()
	var xq_raw: int = reader.read_u16() - SkirmishWire.POS_BIAS
	var zq_raw: int = reader.read_u16() - SkirmishWire.POS_BIAS
	if reader.pos < 0:
		return null
	var site_id: String = _table_text(table, id_index)
	if site_id.is_empty() or owner_team < 0 or owner_team > SkirmishWire.MAX_PLAYERS:
		return null
	if capturing_team < 0 or capturing_team > SkirmishWire.MAX_PLAYERS or progress_byte < 0 or progress_byte > 100:
		return null
	if flags < 0 or flags > 1 or absi(xq_raw) > 20480 or absi(zq_raw) > 20480:
		return null
	return {
		"site_id": StringName(site_id),
		"xq": xq_raw, "zq": zq_raw,
		"owner_team": owner_team, "capturing_team": capturing_team,
		"progress_byte": progress_byte, "contested": flags == 1,
	}


static func _entity_to_client(entry: Dictionary) -> Dictionary:
	return {
		"id": int(entry["id"]),
		"kind": &"building" if bool(entry["building"]) else &"unit",
		"owner": int(entry["owner"]),
		"def_id": entry["def_id"] as StringName,
		"x": SkirmishWire.q_to_position(int(entry["xq"])),
		"y": SkirmishWire.q_to_position(int(entry["yq"])),
		"z": SkirmishWire.q_to_position(int(entry["zq"])),
		"health": SkirmishWire.q_to_health(int(entry["hq"])),
		"max_health": SkirmishWire.q_to_health(int(entry["mq"])),
		"state": entry["state"] as StringName,
		"construction": SkirmishWire.byte_to_construction(int(entry["cbyte"])),
	}


static func _players_to_client(players: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for raw_id: Variant in players.keys():
		var entry: Dictionary = players[raw_id] as Dictionary
		result[int(raw_id)] = {
			"wood": int(entry["wood"]), "stone": int(entry["stone"]),
			"gold": int(entry["gold"]), "food": int(entry["food"]),
			"age": entry["age"] as StringName, "score": int(entry["score"]),
			"eliminated": bool(entry["eliminated"]),
		}
	return result


static func _sites_to_client(sites: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for raw_id: Variant in sites.keys():
		var entry: Dictionary = sites[raw_id] as Dictionary
		result[StringName(String(raw_id))] = {
			"site_id": StringName(String(raw_id)),
			"x": SkirmishWire.q_to_position(int(entry["xq"])), "z": SkirmishWire.q_to_position(int(entry["zq"])),
			"owner_team": int(entry["owner_team"]), "capturing_team": int(entry["capturing_team"]),
			"progress": float(int(entry["progress_byte"])) / 100.0,
			"contested": bool(entry["contested"]),
		}
	return result

