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
	if payload.size() > SkirmishWire.MAX_CHUNK_BYTES * SkirmishWire.MAX_CHUNKS:
		return _decode_fail(&"payload_too_large")
	var delta: bool = bool(meta.get("delta", false))
	var reader := SkirmishWire.ByteReader.new(payload)
	var table_result: Variant = _read_string_table(reader)
	if table_result == null:
		return _decode_fail(&"bad_strings")
	var table: Array = table_result as Array
	var extended: bool = bool(meta.get("extended", false))
	if delta and base_state.is_empty():
		return _decode_fail(&"missing_base")
	var base_players: Dictionary = SkirmishWire._normalize_players(base_state.get("players", {})) if delta else {}
	var base_entities: Dictionary = SkirmishWire._normalize_entities(base_state.get("entities", {})) if delta else {}
	var base_sites: Dictionary = SkirmishWire._normalize_sites(base_state.get("sites", {})) if delta else {}
	var relics: Array[Dictionary] = [] as Array[Dictionary]
	if delta:
		relics.assign(SkirmishWireRelics.normalize(base_state.get("relic_pickups", [])))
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
			var entry: Variant = _read_full_entity(reader, table, extended)
			if entry == null:
				return _decode_fail(&"bad_entities")
			added.append(entry as Dictionary)
	else:
		var add_count: int = reader.read_u16()
		if add_count < 0 or add_count > SkirmishWire.MAX_ENTITIES:
			return _decode_fail(&"bad_entities")
		for _index: int in range(add_count):
			var entry: Variant = _read_full_entity(reader, table, extended)
			if entry == null:
				return _decode_fail(&"bad_entities")
			added.append(entry as Dictionary)
		var update_count: int = reader.read_u16()
		if update_count < 0 or update_count > SkirmishWire.MAX_ENTITIES:
			return _decode_fail(&"bad_entities")
		for _index: int in range(update_count):
			var update: Variant = _read_update(reader, table, extended)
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
		if (mask & 16) != 0:
			merged["yaw_q"] = int(update["yaw_q"])
		if (mask & 64) != 0:
			merged["mounted"] = bool(update["mounted"])
		if (mask & 32) != 0:
			if not bool(merged.get("building", false)):
				return _decode_fail(&"bad_entities")
			merged["queue_count"] = int(update["queue_count"])
			merged["queue_unit_id"] = update["queue_unit_id"]
			merged["queue_progress_byte"] = int(update["queue_progress_byte"])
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
	# --- player meta (extended frames only): population, age progress, research ---
	if extended:
		var meta_result: bool = _read_player_meta(reader, table, players)
		if not meta_result:
			return _decode_fail(&"bad_player_meta")
	if bool(meta.get("hero_rpg", false)):
		if not _read_hero_rpg_meta(reader, table, players):
			return _decode_fail(&"bad_hero_rpg")
	if extended and reader.pos >= 0 and reader.remaining() > 0:
		var next_marker: int = reader.data[reader.pos]
		if next_marker == SkirmishWireDetails.DETAIL_MARKER:
			reader.pos += 1
			var detail_error: StringName = _read_details(reader, table, entities, delta)
			if detail_error != &"":
				return _decode_fail(detail_error)
		elif next_marker != SkirmishWireRelics.RELIC_MARKER:
			return _decode_fail(&"trailing_bytes")
		if reader.pos >= 0 and reader.remaining() > 0:
			if reader.data[reader.pos] != SkirmishWireRelics.RELIC_MARKER:
				return _decode_fail(&"trailing_bytes")
			reader.pos += 1
			var relic_result: Dictionary = _read_relic_section(reader, table, delta)
			if not bool(relic_result.get("ok", false)):
				return _decode_fail(relic_result.get("error", &"bad_relics") as StringName)
			relics.assign(relic_result.get("records", []))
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
			"relic_pickups": SkirmishWireRelics.client_records(relics),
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


static func _read_full_entity(reader: SkirmishWire.ByteReader, table: Array, extended: bool) -> Variant:
	var flags: int = reader.read_u8()
	var eid: int = reader.read_varint()
	var owner: int = reader.read_u8()
	var def_index: int = reader.read_u8()
	var state_index: int = reader.read_u8()
	var pos: Vector3i = _read_position_q(reader)
	var hq: int = reader.read_u16()
	var mq: int = reader.read_u16()
	var cbyte: int = reader.read_u8()
	if reader.pos < 0 or flags < 0:
		return null
	var allowed_flags: int = 3 if extended else 1
	if (flags & ~allowed_flags) != 0:
		return null
	var building: bool = (flags & 1) != 0
	var mounted: bool = extended and (flags & 2) != 0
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
	var yaw_q: int = 0
	var queue_count: int = 0
	var queue_unit: StringName = &""
	var queue_progress: int = 0
	if extended:
		yaw_q = reader.read_u8()
		if reader.pos < 0 or yaw_q < 0 or yaw_q > 255:
			return null
		if building:
			var queue_result: Variant = _read_queue_fields(reader, table)
			if queue_result == null:
				return null
			var queue: Dictionary = queue_result as Dictionary
			queue_count = int(queue["count"])
			queue_unit = queue["unit_id"] as StringName
			queue_progress = int(queue["progress_byte"])
	return {
		"id": eid, "building": building, "owner": owner,
		"def_id": StringName(def_id), "state": StringName(state_text),
		"xq": pos.x, "yq": pos.y, "zq": pos.z, "hq": hq, "mq": mq, "cbyte": cbyte,
		"yaw_q": yaw_q, "mounted": mounted, "queue_count": queue_count,
		"queue_unit_id": queue_unit, "queue_progress_byte": queue_progress,
	}


static func _read_queue_fields(reader: SkirmishWire.ByteReader, table: Array) -> Variant:
	var queue_count: int = reader.read_u8()
	var unit_index: int = reader.read_u8()
	var progress_raw: int = reader.read_u8()
	if reader.pos < 0 or queue_count < 0 or queue_count > SkirmishWire.MAX_QUEUE_COUNT:
		return null
	if progress_raw < 0 or progress_raw > 100:
		return null
	if queue_count == 0:
		if unit_index != 0 or progress_raw != 0:
			return null
		return {"count": 0, "unit_id": &"", "progress_byte": 0}
	var unit_text: String = _table_text(table, unit_index)
	if unit_text.is_empty():
		return null
	return {"count": queue_count, "unit_id": StringName(unit_text), "progress_byte": progress_raw}


static func _read_update(reader: SkirmishWire.ByteReader, table: Array, extended: bool) -> Variant:
	var eid: int = reader.read_varint()
	var mask: int = reader.read_u8()
	var max_mask: int = SkirmishWire.MAX_UPDATE_MASK if extended else 15
	if reader.pos < 0 or eid < 1 or eid > SkirmishWire.MAX_ID or mask < 1 or mask > max_mask:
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
	if (mask & 16) != 0:
		var yaw_q: int = reader.read_u8()
		if reader.pos < 0 or yaw_q < 0 or yaw_q > 255:
			return null
		update["yaw_q"] = yaw_q
	if (mask & 64) != 0:
		var mounted_flag: int = reader.read_u8()
		if reader.pos < 0 or mounted_flag < 0 or mounted_flag > 1:
			return null
		update["mounted"] = mounted_flag == 1
	if (mask & 32) != 0:
		var queue_result: Variant = _read_queue_fields(reader, table)
		if queue_result == null:
			return null
		var queue: Dictionary = queue_result as Dictionary
		update["queue_count"] = int(queue["count"])
		update["queue_unit_id"] = queue["unit_id"]
		update["queue_progress_byte"] = int(queue["progress_byte"])
	return update


static func _read_player_meta(reader: SkirmishWire.ByteReader, table: Array, players: Dictionary) -> bool:
	var meta_count: int = reader.read_u8()
	if meta_count < 0 or meta_count > SkirmishWire.MAX_PLAYERS:
		return false
	var seen: Dictionary = {}
	for _index: int in range(meta_count):
		var pid: int = reader.read_u8()
		var pop_used: int = reader.read_varint()
		var pop_cap: int = reader.read_varint()
		var age_flags: int = reader.read_u8()
		if reader.pos < 0 or pid < 1 or pid > SkirmishWire.MAX_PLAYERS or seen.has(pid) or not players.has(pid):
			return false
		if pop_used < 0 or pop_used > SkirmishWire.MAX_STAT or pop_cap < 0 or pop_cap > SkirmishWire.MAX_STAT:
			return false
		if age_flags < 0 or age_flags > 1:
			return false
		var entry: Dictionary = players[pid] as Dictionary
		entry["pop_used"] = pop_used
		entry["pop_cap"] = pop_cap
		entry["age_advancing"] = age_flags == 1
		entry["age_progress"] = 0.0
		entry["age_remaining"] = 0.0
		if age_flags == 1:
			var age_progress_byte: int = reader.read_u8()
			var age_remaining_ds: int = reader.read_u16()
			if reader.pos < 0 or age_progress_byte < 0 or age_progress_byte > 100 or age_remaining_ds < 0:
				return false
			entry["age_progress"] = float(age_progress_byte) / 100.0
			entry["age_remaining"] = float(age_remaining_ds) / 10.0
		var research_flags: int = reader.read_u8()
		if reader.pos < 0 or research_flags < 0 or research_flags > 7:
			return false
		entry["research_id"] = &""
		entry["research_progress"] = 0.0
		entry["research_remaining"] = 0.0
		entry["researched_mask"] = 0
		entry["hero_skill_cooldowns"] = [] as Array[Dictionary]
		if (research_flags & 1) != 0:
			var research_index: int = reader.read_u8()
			var research_progress_byte: int = reader.read_u8()
			var research_remaining_ds: int = reader.read_u16()
			if reader.pos < 0 or research_progress_byte < 0 or research_progress_byte > 100 or research_remaining_ds < 0:
				return false
			var research_text: String = _table_text(table, research_index)
			if research_text.is_empty():
				return false
			entry["research_id"] = StringName(research_text)
			entry["research_progress"] = float(research_progress_byte) / 100.0
			entry["research_remaining"] = float(research_remaining_ds) / 10.0
		if (research_flags & 2) != 0:
			var mask: int = reader.read_u32()
			if reader.pos < 0 or mask < 0:
				return false
			entry["researched_mask"] = mask
		if (research_flags & 4) != 0:
			var skill_count: int = reader.read_u8()
			if reader.pos < 0 or skill_count < 1 or skill_count > SkirmishWireDetails.MAX_HERO_SKILLS:
				return false
			var skill_list: Array[Dictionary] = []
			var seen_skills: Dictionary = {}
			var last_skill_text: String = ""
			for _skill_index: int in range(skill_count):
				var skill_string_index: int = reader.read_u8()
				var skill_ds: int = reader.read_u16()
				if reader.pos < 0 or skill_ds < 1 or skill_ds > 65535:
					return false
				var skill_text: String = _table_text(table, skill_string_index)
				if skill_text.is_empty() or seen_skills.has(skill_text) or skill_text <= last_skill_text:
					return false
				last_skill_text = skill_text
				seen_skills[skill_text] = true
				skill_list.append({
					"ability_id": StringName(skill_text),
					"cooldown_remaining": SkirmishWireDetails.ds_to_cooldown(skill_ds),
				})
			entry["hero_skill_cooldowns"] = skill_list
		seen[pid] = true
	return true


static func _read_hero_rpg_meta(
	reader: SkirmishWire.ByteReader, table: Array, players: Dictionary
) -> bool:
	var count: int = reader.read_u8()
	if count < 0 or count > SkirmishWire.MAX_PLAYERS:
		return false
	var seen: Dictionary = {}
	for _index: int in range(count):
		var pid: int = reader.read_u8()
		var level: int = reader.read_u8()
		var xp: int = reader.read_varint()
		var relic_index: int = reader.read_u8()
		if reader.pos < 0 or pid < 1 or pid > SkirmishWire.MAX_PLAYERS \
				or seen.has(pid) or not players.has(pid):
			return false
		if level < 0 or level > SkirmishWire.MAX_HERO_LEVEL:
			return false
		if xp < 0 or xp > SkirmishWire.MAX_STAT:
			return false
		if relic_index < 0 or relic_index > table.size():
			return false
		var entry: Dictionary = players[pid] as Dictionary
		entry["hero_level"] = level
		entry["hero_xp"] = xp
		entry["hero_relic_id"] = &""
		if relic_index > 0:
			var relic_text: String = _table_text(table, relic_index - 1)
			if relic_text.is_empty():
				return false
			entry["hero_relic_id"] = StringName(relic_text)
		seen[pid] = true
	return true


## Strict detail section decode (trailing optional section, marker already
## consumed). Resets every detail field per entity record before applying the
## record mask so a mask-0 delta record clears stale interior state.
static func _read_details(
	reader: SkirmishWire.ByteReader, table: Array, entities: Dictionary, delta: bool
) -> StringName:
	var count: int = reader.read_u16()
	if reader.pos < 0 or count < 0 or count > SkirmishWire.MAX_ENTITIES:
		return &"bad_details"
	var seen: Dictionary = {}
	for _index: int in range(count):
		var eid: int = reader.read_varint()
		var mask: int = reader.read_u8()
		if reader.pos < 0 or eid < 1 or eid > SkirmishWire.MAX_ID or mask < 0 or mask > SkirmishWireDetails.MASK_ALL:
			return &"bad_details"
		if not entities.has(eid) or seen.has(eid):
			return &"bad_details"
		if mask == 0 and not delta:
			return &"bad_details"
		seen[eid] = true
		var entry: Dictionary = entities[eid] as Dictionary
		var building: bool = bool(entry.get("building", false))
		if (mask & SkirmishWireDetails.MASK_CARGO) != 0 and building:
			return &"bad_details"
		if (mask & (SkirmishWireDetails.MASK_GARRISON | SkirmishWireDetails.MASK_PASSIVE | SkirmishWireDetails.MASK_RALLY)) != 0 and not building:
			return &"bad_details"
		if (mask & (SkirmishWireDetails.MASK_UPGRADE | SkirmishWireDetails.MASK_REPAIR | SkirmishWireDetails.MASK_PRODUCTION)) != 0 and not building:
			return &"bad_details"
		if (mask & SkirmishWireDetails.MASK_ORDER_QUEUE) != 0 and building:
			return &"bad_details"
		var fields: Dictionary = {}
		if (mask & SkirmishWireDetails.MASK_CARGO) != 0:
			var cargo_count: int = reader.read_u8()
			var cargo_cap: int = reader.read_u8()
			if reader.pos < 0 or cargo_count < 0 or cargo_cap < 0 or cargo_count > cargo_cap:
				return &"bad_details"
			fields["cargo_count"] = cargo_count
			fields["cargo_capacity"] = cargo_cap
		if (mask & SkirmishWireDetails.MASK_GARRISON) != 0:
			var gcount: int = reader.read_u8()
			var gcap: int = reader.read_u8()
			var gflags: int = reader.read_u8()
			var gcalm_ds: int = reader.read_u16()
			if reader.pos < 0 or gcount < 0 or gcap < 0 or gcount > gcap:
				return &"bad_details"
			if gflags < 0 or gflags > 3 or gcalm_ds < 0 or gcalm_ds > SkirmishWireDetails.MAX_CALM_DS:
				return &"bad_details"
			var gactive: bool = (gflags & 1) != 0
			var gdanger: bool = (gflags & 2) != 0
			if gdanger and not gactive:
				return &"bad_details"
			if not gactive and gcalm_ds != 0:
				return &"bad_details"
			fields["garrison_count"] = gcount
			fields["garrison_capacity"] = gcap
			fields["garrison_active"] = gactive
			fields["garrison_danger"] = gdanger
			fields["garrison_calm_remaining"] = SkirmishWireDetails.ds_to_remaining(gcalm_ds)
		if (mask & SkirmishWireDetails.MASK_PASSIVE) != 0:
			var pflags: int = reader.read_u8()
			var peff: int = reader.read_u16()
			var pcond: int = reader.read_u16()
			var pfields: int = reader.read_u8()
			if reader.pos < 0 or pflags < 0 or pflags > 1 or peff < 0 or pcond < 0 or pfields < 0:
				return &"bad_details"
			var pactive: bool = pflags == 1
			if not pactive and (peff != 0 or pcond != 0 or pfields != 0):
				return &"bad_details"
			fields["passive_active"] = pactive
			fields["passive_effective_rate"] = SkirmishWireDetails.cs_to_rate(peff)
			fields["passive_condition_rate"] = SkirmishWireDetails.cs_to_rate(pcond)
			fields["passive_field_count"] = pfields
		if (mask & SkirmishWireDetails.MASK_ORDER_QUEUE) != 0:
			var order_count: int = reader.read_u8()
			if reader.pos < 0 or order_count < 0 or order_count > SkirmishWireDetails.MAX_ORDER_QUEUE:
				return &"bad_details"
			var queue: Array[Dictionary] = []
			for _order_index: int in range(order_count):
				var code: int = reader.read_u8()
				if reader.pos < 0 or code < 0 or (code & 0xE0) != 0:
					return &"bad_details"
				var type_index: int = code & 3
				var form_index: int = (code >> 2) & 7
				if form_index >= SkirmishWireDetails.FORMATION_CODES.size():
					return &"bad_details"
				var order_type: StringName = SkirmishWireDetails.ORDER_TYPE_CODES[type_index]
				var target_id: int = 0
				if type_index == 1:
					target_id = reader.read_varint()
					if reader.pos < 0 or target_id < 1 or target_id > SkirmishWireDetails.MAX_ID:
						return &"bad_details"
				queue.append({
					"type": order_type,
					"formation": SkirmishWireDetails.FORMATION_CODES[form_index],
					"target_id": target_id,
				})
			fields["order_queue"] = queue
		if (mask & SkirmishWireDetails.MASK_RALLY) != 0:
			var xq: int = reader.read_u16() - SkirmishWireDetails.POS_BIAS
			var yq: int = reader.read_u16() - SkirmishWireDetails.POS_BIAS
			var zq: int = reader.read_u16() - SkirmishWireDetails.POS_BIAS
			if reader.pos < 0 or absi(xq) > 20480 or absi(yq) > 20480 or absi(zq) > 20480:
				return &"bad_details"
			fields["has_rally"] = true
			fields["rally_x"] = SkirmishWireDetails.q_to_position(xq)
			fields["rally_y"] = SkirmishWireDetails.q_to_position(yq)
			fields["rally_z"] = SkirmishWireDetails.q_to_position(zq)
		if (mask & SkirmishWireDetails.MASK_UPGRADE) != 0:
			var up_flags: int = reader.read_u8()
			var target_index: int = reader.read_u8()
			var up_progress: int = reader.read_u8()
			if reader.pos < 0 or up_flags != 1 or up_progress < 0 or up_progress > 100:
				return &"bad_details"
			var target_text: String = _table_text(table, target_index)
			if target_text.is_empty():
				return &"bad_details"
			fields["upgrading"] = true
			fields["upgrade_target_id"] = StringName(target_text)
			fields["upgrade_progress"] = SkirmishWireDetails.byte_to_fraction(up_progress)
		if (mask & SkirmishWireDetails.MASK_REPAIR) != 0:
			var repair_flags: int = reader.read_u8()
			var repair_hp_q: int = reader.read_u16()
			var repair_workers: int = reader.read_u8()
			if reader.pos < 0 or repair_flags != 1 or repair_hp_q < 1 \
					or repair_workers < 1 or repair_workers > SkirmishWireDetails.MAX_REPAIR_WORKERS:
				return &"bad_details"
			fields["repairing"] = true
			fields["repair_remaining_hp"] = SkirmishWireDetails.q_to_hp(repair_hp_q)
			fields["repair_worker_count"] = repair_workers
		if (mask & SkirmishWireDetails.MASK_PRODUCTION) != 0:
			var prod_count: int = reader.read_u8()
			if reader.pos < 0 or prod_count < 1 or prod_count > SkirmishWireDetails.MAX_PRODUCTION_QUEUE:
				return &"bad_details"
			var prod_queue: Array[Dictionary] = []
			for _prod_index: int in range(prod_count):
				var unit_index: int = reader.read_u8()
				var prod_flags: int = reader.read_u8()
				var cost_mask: int = reader.read_u8()
				if reader.pos < 0 or prod_flags < 0 or prod_flags > 1 \
						or cost_mask < 0 or cost_mask > 63:
					return &"bad_details"
				var unit_text: String = _table_text(table, unit_index)
				if unit_text.is_empty():
					return &"bad_details"
				var cost: Dictionary = {}
				for kind_index: int in range(SkirmishWireDetails.COST_KEYS.size()):
					if (cost_mask & (1 << kind_index)) == 0:
						continue
					var amount: int = reader.read_varint()
					if reader.pos < 0 or amount < 1 or amount > SkirmishWireDetails.MAX_STAT:
						return &"bad_details"
					cost[SkirmishWireDetails.COST_KEYS[kind_index]] = amount
				prod_queue.append({
					"unit_id": StringName(unit_text),
					"is_drill": prod_flags == 1,
					"cost": cost,
				})
			fields["production_queue"] = prod_queue
		SkirmishWireDetails.apply_defaults(entry)
		for key: Variant in fields.keys():
			entry[key] = fields[key]
	return &""


static func _read_relic_section(
	reader: SkirmishWire.ByteReader, table: Array, delta: bool
) -> Dictionary:
	var count: int = reader.read_u8()
	if reader.pos < 0 or count < 0 or count > SkirmishWireRelics.MAX_RELIC_PICKUPS:
		return {"ok": false, "error": &"bad_relics"}
	if count == 0 and not delta:
		return {"ok": false, "error": &"bad_relics"}
	var records: Array[Dictionary] = []
	var seen_ids: Dictionary = {}
	var seen_relics: Dictionary = {}
	var last_id: int = 0
	for _index: int in range(count):
		var entity_id: int = reader.read_varint()
		var relic_index: int = reader.read_u8()
		var flags: int = reader.read_u8()
		var pos: Vector3i = _read_position_q(reader)
		if reader.pos < 0 or entity_id < 1 or entity_id > SkirmishWire.MAX_ID \
				or entity_id <= last_id or seen_ids.has(entity_id):
			return {"ok": false, "error": &"bad_relics"}
		if relic_index < 0 or relic_index >= table.size():
			return {"ok": false, "error": &"bad_relics"}
		if flags < 0 or flags > 17 or (flags & 0xE0) != 0:
			return {"ok": false, "error": &"bad_relics"}
		var dropped: bool = (flags & 1) != 0
		var dropped_by: int = (flags >> 1) & 0x0F
		if dropped_by > SkirmishWireRelics.MAX_PLAYERS or (not dropped and dropped_by != 0):
			return {"ok": false, "error": &"bad_relics"}
		if absi(pos.x) > 20480 or absi(pos.y) > 20480 or absi(pos.z) > 20480:
			return {"ok": false, "error": &"bad_relics"}
		var relic_text: String = _table_text(table, relic_index)
		if relic_text.is_empty() or seen_relics.has(relic_text):
			return {"ok": false, "error": &"bad_relics"}
		seen_ids[entity_id] = true
		seen_relics[relic_text] = true
		last_id = entity_id
		records.append({
			"entity_id": entity_id,
			"relic_id": StringName(relic_text),
			"x": SkirmishWireRelics.q_to_position(pos.x),
			"y": SkirmishWireRelics.q_to_position(pos.y),
			"z": SkirmishWireRelics.q_to_position(pos.z),
			"dropped": dropped,
			"dropped_by_player_id": dropped_by,
		})
	return {"ok": true, "error": &"", "records": records}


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
	var out: Dictionary = {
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
		"yaw": SkirmishWire.q_to_yaw(int(entry.get("yaw_q", 0))),
		"mounted": bool(entry.get("mounted", false)),
		"queue_count": int(entry.get("queue_count", 0)),
		"queue_unit_id": entry.get("queue_unit_id", &"") as StringName,
		"queue_progress": SkirmishWire.byte_to_construction(int(entry.get("queue_progress_byte", 0))),
	}
	out.merge(SkirmishWireDetails.client_fields(entry), true)
	return out


static func _players_to_client(players: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for raw_id: Variant in players.keys():
		var entry: Dictionary = players[raw_id] as Dictionary
		result[int(raw_id)] = {
			"wood": int(entry["wood"]), "stone": int(entry["stone"]),
			"gold": int(entry["gold"]), "food": int(entry["food"]),
			"age": entry["age"] as StringName, "score": int(entry["score"]),
			"eliminated": bool(entry["eliminated"]),
			"pop_used": int(entry.get("pop_used", 0)),
			"pop_cap": int(entry.get("pop_cap", 0)),
			"age_advancing": bool(entry.get("age_advancing", false)),
			"age_progress": float(entry.get("age_progress", 0.0)),
			"age_remaining": float(entry.get("age_remaining", 0.0)),
			"research_id": entry.get("research_id", &"") as StringName,
			"research_progress": float(entry.get("research_progress", 0.0)),
			"research_remaining": float(entry.get("research_remaining", 0.0)),
			"hero_level": int(entry.get("hero_level", 0)),
			"hero_xp": int(entry.get("hero_xp", 0)),
			"hero_relic_id": entry.get("hero_relic_id", &"") as StringName,
			"researched_mask": int(entry.get("researched_mask", 0)),
			"hero_skill_cooldowns": SkirmishWireDetails.normalize_hero_skills(
				entry.get("hero_skill_cooldowns", [])
			),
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

