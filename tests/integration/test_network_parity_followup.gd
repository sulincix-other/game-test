extends "res://tests/framework/test_case.gd"
## Follow-up network parity tests: upgrade/repair/production queue/hero skill
## cooldown details, fog-filtered relic pickup replication, strict canonical
## rejection/fuzz corpus and byte-budget checks with the new sections enabled.

const ROOM_ID: String = "room-followup"
const NEW_SECTIONS_LIMIT_2P: int = 1200
const NEW_SECTIONS_LIMIT_8P: int = 1400


func _meta(seq: int, base_seq: int = 0, viewer: int = 1) -> Dictionary:
	return {
		"seq": seq, "tick": seq, "elapsed": float(seq) * 0.05, "viewer": viewer,
		"has_winner": false, "winner_player": 0, "winner_team": 0, "territory": false,
		"base_seq": base_seq, "resource_upserts": [], "resource_removals": [],
	}


func _player(wood: int = 100, mask: int = 0) -> Dictionary:
	return {
		"wood": wood, "stone": 50, "gold": 20, "food": 60, "age": &"age.outpost",
		"score": 0, "eliminated": false, "pop_used": 1, "pop_cap": 10,
		"age_advancing": false, "age_progress": 0.0, "age_remaining": 0.0,
		"research_id": &"", "research_progress": 0.0, "research_remaining": 0.0,
		"researched_mask": mask,
	}


func _lifecycle_detail_state() -> Dictionary:
	var p1: Dictionary = _player(100, 0)
	p1["hero_skill_cooldowns"] = [
		{"ability_id": &"ability.warhorse", "cooldown_remaining": 12.34},
		{"ability_id": &"ability.mend_allies", "cooldown_remaining": 3.24},
	]
	var p2: Dictionary = _player(200, 0)
	return {
		"players": {1: p1, 2: p2},
		"entities": {
			10: {
				"id": 10, "kind": &"building", "owner": 1, "def_id": &"building.watchtower",
				"x": 1.0, "y": 0.0, "z": 2.0, "health": 300.0, "max_health": 520.0,
				"state": &"complete", "construction": 1.0, "yaw": 0.0,
				"upgrading": true, "upgrade_target_id": &"building.guard_tower",
				"upgrade_progress": 0.424,
				"repairing": true, "repair_remaining_hp": 123.4, "repair_worker_count": 2,
				"production_queue": [
					{"unit_id": &"unit.militia", "is_drill": false, "cost": {"wood": 50, "food": 10}},
					{"unit_id": &"unit.spearman", "is_drill": true, "cost": {"wood": 30, "gold": 12}},
					{"unit_id": &"unit.axeman", "is_drill": false, "cost": {}},
				],
			},
			11: {
				"id": 11, "kind": &"unit", "owner": 1, "def_id": &"unit.worker",
				"x": 2.0, "y": 0.0, "z": 2.0, "health": 45.0, "max_health": 45.0,
				"state": &"idle", "construction": 1.0, "yaw": 0.0,
			},
		},
		"sites": {},
		"relic_pickups": [
			{"entity_id": 50, "relic_id": &"relic.sunstone", "x": 1.23, "y": 0.0, "z": -2.34,
				"dropped": false, "dropped_by_player_id": 0},
			{"entity_id": 51, "relic_id": &"relic.ancient_crown", "x": -3.0, "y": 0.0, "z": 4.0,
				"dropped": true, "dropped_by_player_id": 2},
		],
	}


func test_detail_upgrade_repair_production_hero_skills_relic_wire_and_fuzz() -> void:
	var state: Dictionary = _lifecycle_detail_state()
	var envs: Array[Dictionary] = SkirmishWire.encode(_meta(1), state, {})
	assert_eq(envs.size(), 1, "new detail keyframe fits one chunk")
	var header: Dictionary = SkirmishWire.validate_envelope(envs[0])
	assert_true(bool(header["extended"]))
	var decoded: Dictionary = SkirmishWire.decode_payload(header, header["payload"] as PackedByteArray, {})
	assert_true(bool(decoded.get("ok", false)), "keyframe decodes: %s" % str(decoded.get("error", &"")))
	if not bool(decoded.get("ok", false)):
		return
	var out: Dictionary = decoded["state"] as Dictionary
	var building: Dictionary = (out["entities"] as Dictionary)[10] as Dictionary
	assert_true(bool(building["upgrading"]), "upgrading replicated")
	assert_eq(building["upgrade_target_id"], &"building.guard_tower")
	assert_almost_eq(float(building["upgrade_progress"]), 0.42, 0.006, "1% upgrade progress quantum")
	assert_true(bool(building["repairing"]), "repairing replicated")
	assert_almost_eq(float(building["repair_remaining_hp"]), 123.5, 0.26, "0.25 HP quantum")
	assert_eq(int(building["repair_worker_count"]), 2)
	var queue: Array = building["production_queue"] as Array
	assert_eq(queue.size(), 3, "exact production queue replicated")
	assert_eq((queue[0] as Dictionary)["unit_id"], &"unit.militia")
	assert_eq((queue[0] as Dictionary)["cost"], {"wood": 50, "food": 10})
	assert_true(bool((queue[1] as Dictionary)["is_drill"]), "drill flag preserved")
	assert_eq((queue[1] as Dictionary)["cost"], {"wood": 30, "gold": 12})
	assert_true(((queue[2] as Dictionary)["cost"] as Dictionary).is_empty(), "empty legacy cost preserved")
	var unit: Dictionary = (out["entities"] as Dictionary)[11] as Dictionary
	assert_false(bool(unit["upgrading"]), "units keep detail defaults")
	assert_true((unit["production_queue"] as Array).is_empty())
	var p1: Dictionary = (out["players"] as Dictionary)[1] as Dictionary
	var skills: Array = p1["hero_skill_cooldowns"] as Array
	assert_eq(skills.size(), 2, "own hero skill cooldowns replicated")
	assert_eq((skills[0] as Dictionary)["ability_id"], &"ability.mend_allies", "canonical skill order")
	assert_almost_eq(float((skills[0] as Dictionary)["cooldown_remaining"]), 3.2, 0.06)
	assert_almost_eq(float((skills[1] as Dictionary)["cooldown_remaining"]), 12.3, 0.06, "0.1 s cooldown quantum")
	assert_true(((out["players"] as Dictionary)[2] as Dictionary)["hero_skill_cooldowns"].is_empty())
	var relics: Array = out["relic_pickups"] as Array
	assert_eq(relics.size(), 2, "relic pickups replicated")
	assert_eq((relics[0] as Dictionary)["relic_id"], &"relic.sunstone")
	assert_almost_eq(float((relics[0] as Dictionary)["x"]), 1.25, 0.026, "0.05 m relic position quantum")
	assert_false(bool((relics[0] as Dictionary)["dropped"]))
	assert_true(bool((relics[1] as Dictionary)["dropped"]))
	assert_eq(int((relics[1] as Dictionary)["dropped_by_player_id"]), 2)
	# Delta mutation/clear lifecycle.
	var next: Dictionary = state.duplicate(true)
	var next_b: Dictionary = (next["entities"] as Dictionary)[10]
	next_b["upgrading"] = false
	next_b["upgrade_target_id"] = &""
	next_b["upgrade_progress"] = 0.0
	next_b["repair_remaining_hp"] = 80.24
	next_b["repair_worker_count"] = 1
	(next_b["production_queue"] as Array).pop_back()
	((next["players"] as Dictionary)[1]["hero_skill_cooldowns"] as Array).remove_at(0)
	(next["relic_pickups"] as Array).pop_front()
	var d_envs: Array[Dictionary] = SkirmishWire.encode(_meta(2, 1), next, out)
	assert_eq(d_envs.size(), 1, "new detail delta single chunk")
	var d_header: Dictionary = SkirmishWire.validate_envelope(d_envs[0])
	var d_decoded: Dictionary = SkirmishWire.decode_payload(d_header, d_header["payload"] as PackedByteArray, out)
	assert_true(bool(d_decoded.get("ok", false)), "delta decodes: %s" % str(d_decoded.get("error", &"")))
	if not bool(d_decoded.get("ok", false)):
		return
	var merged: Dictionary = d_decoded["state"] as Dictionary
	var mb: Dictionary = (merged["entities"] as Dictionary)[10] as Dictionary
	assert_false(bool(mb["upgrading"]), "cleared upgrade applied")
	assert_eq(mb["upgrade_target_id"], &"")
	assert_almost_eq(float(mb["upgrade_progress"]), 0.0, 0.001)
	assert_almost_eq(float(mb["repair_remaining_hp"]), 80.25, 0.26)
	assert_eq(int(mb["repair_worker_count"]), 1)
	assert_eq((mb["production_queue"] as Array).size(), 2, "panic production entry removed")
	var m_skills: Array = ((merged["players"] as Dictionary)[1] as Dictionary)["hero_skill_cooldowns"] as Array
	assert_eq(m_skills.size(), 1, "expired cooldown removed")
	assert_eq((m_skills[0] as Dictionary)["ability_id"], &"ability.mend_allies")
	assert_almost_eq(float((m_skills[0] as Dictionary)["cooldown_remaining"]), 3.2, 0.06)
	var m_relics: Array = merged["relic_pickups"] as Array
	assert_eq(m_relics.size(), 1)
	assert_eq((m_relics[0] as Dictionary)["entity_id"], 51)
	# Final clear: empty relics (marker count 0), no repair/production/cooldowns.
	var cleared: Dictionary = next.duplicate(true)
	var cb: Dictionary = (cleared["entities"] as Dictionary)[10]
	cb["repairing"] = false
	cb["repair_remaining_hp"] = 0.0
	cb["repair_worker_count"] = 0
	cb["production_queue"] = [] as Array
	(cleared["players"] as Dictionary)[1]["hero_skill_cooldowns"] = [] as Array
	cleared["relic_pickups"] = [] as Array
	var c_envs: Array[Dictionary] = SkirmishWire.encode(_meta(3, 2), cleared, merged)
	var c_header: Dictionary = SkirmishWire.validate_envelope(c_envs[0])
	var c_payload: PackedByteArray = c_header["payload"] as PackedByteArray
	assert_true(c_payload.has(SkirmishWireRelics.RELIC_MARKER), "delta clearing relics writes marker")
	var c_decoded: Dictionary = SkirmishWire.decode_payload(
		c_header, c_payload, merged
	)
	assert_true(bool(c_decoded.get("ok", false)), "clear delta decodes: %s" % str(c_decoded.get("error", &"")))
	if bool(c_decoded.get("ok", false)):
		var c_state: Dictionary = c_decoded["state"] as Dictionary
		var c_b: Dictionary = (c_state["entities"] as Dictionary)[10] as Dictionary
		assert_false(bool(c_b["repairing"]))
		assert_eq(int(c_b["repair_worker_count"]), 0)
		assert_true((c_b["production_queue"] as Array).is_empty())
		assert_true((((c_state["players"] as Dictionary)[1] as Dictionary)["hero_skill_cooldowns"] as Array).is_empty())
		assert_true((c_state["relic_pickups"] as Array).is_empty(), "relic clear empties list")
	# Malformed detail records: production cost mask / count, repair, upgrade.
	var prod_state: Dictionary = {"players": {1: _player()}, "entities": {
		10: {"id": 10, "kind": &"building", "owner": 1, "def_id": &"building.barracks",
			"x": 0.0, "y": 0.0, "z": 0.0, "health": 400.0, "max_health": 520.0,
			"state": &"complete", "construction": 1.0,
			"production_queue": [{"unit_id": &"unit.militia", "is_drill": false, "cost": {"wood": 50}}]},
	}, "sites": {}}
	var p_envs: Array[Dictionary] = SkirmishWire.encode(_meta(4), prod_state, {})
	var p_header: Dictionary = SkirmishWire.validate_envelope(p_envs[0])
	var p_payload: PackedByteArray = p_header["payload"] as PackedByteArray
	var p_marker: int = p_payload.rfind(SkirmishWireDetails.DETAIL_MARKER)
	assert_greater(float(p_marker), -1.0)
	assert_true(bool(SkirmishWire.decode_payload(p_header, p_payload, {}).get("ok", false)))
	var bad_cost_mask: PackedByteArray = p_payload.duplicate()
	bad_cost_mask[p_marker + 8] = 0x40
	assert_eq(SkirmishWire.decode_payload(p_header, bad_cost_mask, {}).get("error"), &"bad_details", "unknown cost bit rejected")
	var bad_prod_count: PackedByteArray = p_payload.duplicate()
	bad_prod_count[p_marker + 5] = 0
	assert_eq(SkirmishWire.decode_payload(p_header, bad_prod_count, {}).get("error"), &"bad_details", "empty production mask rejected")
	assert_eq(SkirmishWire.decode_payload(p_header, p_payload.slice(0, p_payload.size() - 1), {}).get("error"), &"bad_details", "truncated production record rejected")
	var repair_state: Dictionary = prod_state.duplicate(true)
	var r_ent: Dictionary = (repair_state["entities"] as Dictionary)[10]
	r_ent.erase("production_queue")
	r_ent["repairing"] = true
	r_ent["repair_remaining_hp"] = 100.0
	r_ent["repair_worker_count"] = 2
	var r_envs: Array[Dictionary] = SkirmishWire.encode(_meta(5), repair_state, {})
	var r_header: Dictionary = SkirmishWire.validate_envelope(r_envs[0])
	var r_payload: PackedByteArray = r_header["payload"] as PackedByteArray
	var r_marker: int = r_payload.rfind(SkirmishWireDetails.DETAIL_MARKER)
	var bad_repair_workers: PackedByteArray = r_payload.duplicate()
	bad_repair_workers[r_marker + 8] = 0
	assert_eq(SkirmishWire.decode_payload(r_header, bad_repair_workers, {}).get("error"), &"bad_details", "zero repair crew rejected")
	var bad_repair_flag: PackedByteArray = r_payload.duplicate()
	bad_repair_flag[r_marker + 5] = 0
	assert_eq(SkirmishWire.decode_payload(r_header, bad_repair_flag, {}).get("error"), &"bad_details", "inactive repair flag rejected")
	var upgrade_state: Dictionary = repair_state.duplicate(true)
	var u_ent: Dictionary = (upgrade_state["entities"] as Dictionary)[10]
	u_ent.erase("repairing")
	u_ent.erase("repair_remaining_hp")
	u_ent.erase("repair_worker_count")
	u_ent["upgrading"] = true
	u_ent["upgrade_target_id"] = &"building.barracks_veteran"
	u_ent["upgrade_progress"] = 0.4
	var u_envs: Array[Dictionary] = SkirmishWire.encode(_meta(6), upgrade_state, {})
	var u_header: Dictionary = SkirmishWire.validate_envelope(u_envs[0])
	var u_payload: PackedByteArray = u_header["payload"] as PackedByteArray
	var u_marker: int = u_payload.rfind(SkirmishWireDetails.DETAIL_MARKER)
	var bad_upgrade_progress: PackedByteArray = u_payload.duplicate()
	bad_upgrade_progress[u_marker + 7] = 101
	assert_eq(SkirmishWire.decode_payload(u_header, bad_upgrade_progress, {}).get("error"), &"bad_details", "upgrade progress >100 rejected")
	var bad_upgrade_flag: PackedByteArray = u_payload.duplicate()
	bad_upgrade_flag[u_marker + 5] = 0
	assert_eq(SkirmishWire.decode_payload(u_header, bad_upgrade_flag, {}).get("error"), &"bad_details", "inactive upgrade flag rejected")
	# Detail mask on the wrong entity kind.
	var wrong_kind_state: Dictionary = {"players": {1: _player()}, "entities": {
		11: {"id": 11, "kind": &"unit", "owner": 1, "def_id": &"unit.worker",
			"x": 0.0, "y": 0.0, "z": 0.0, "health": 45.0, "max_health": 45.0,
			"state": &"idle", "construction": 1.0, "order_queue": [{"type": &"move"}]},
	}, "sites": {}}
	var w_envs: Array[Dictionary] = SkirmishWire.encode(_meta(7), wrong_kind_state, {})
	var w_header: Dictionary = SkirmishWire.validate_envelope(w_envs[0])
	var w_payload: PackedByteArray = w_header["payload"] as PackedByteArray
	var w_marker: int = w_payload.rfind(SkirmishWireDetails.DETAIL_MARKER)
	var wrong_mask: PackedByteArray = w_payload.duplicate()
	wrong_mask[w_marker + 4] = SkirmishWireDetails.MASK_UPGRADE
	assert_eq(SkirmishWire.decode_payload(w_header, wrong_mask, {}).get("error"), &"bad_details", "building-only detail mask on unit rejected")
	# Malformed relic sections.
	var relic_state: Dictionary = {"players": {1: _player()}, "entities": {}, "sites": {},
		"relic_pickups": _lifecycle_detail_state()["relic_pickups"]}
	var rel_envs: Array[Dictionary] = SkirmishWire.encode(_meta(8), relic_state, {})
	var rel_header: Dictionary = SkirmishWire.validate_envelope(rel_envs[0])
	var rel_payload: PackedByteArray = rel_header["payload"] as PackedByteArray
	var rel_marker: int = rel_payload.rfind(SkirmishWireRelics.RELIC_MARKER)
	assert_greater(float(rel_marker), -1.0, "relic marker present")
	assert_true(bool(SkirmishWire.decode_payload(rel_header, rel_payload, {}).get("ok", false)))
	var bad_relic_flags: PackedByteArray = rel_payload.duplicate()
	bad_relic_flags[rel_marker + 4] = 0x20
	assert_eq(SkirmishWire.decode_payload(rel_header, bad_relic_flags, {}).get("error"), &"bad_relics", "reserved relic flag rejected")
	var bad_relic_zero: PackedByteArray = rel_payload.duplicate()
	bad_relic_zero[rel_marker + 1] = 0
	assert_eq(SkirmishWire.decode_payload(rel_header, bad_relic_zero, {}).get("error"), &"bad_relics", "empty relic keyframe rejected")
	assert_eq(SkirmishWire.decode_payload(rel_header, rel_payload.slice(0, rel_payload.size() - 1), {}).get("error"), &"bad_relics", "truncated relic record rejected")
	var trailing_relic: PackedByteArray = rel_payload.duplicate()
	trailing_relic.append(0)
	assert_eq(SkirmishWire.decode_payload(rel_header, trailing_relic, {}).get("error"), &"trailing_bytes")
	var duplicate_relic: PackedByteArray = rel_payload.duplicate()
	var second_start: int = rel_payload.size() - 9
	duplicate_relic[second_start + 1] = rel_payload[rel_marker + 3]
	assert_eq(SkirmishWire.decode_payload(rel_header, duplicate_relic, {}).get("error"), &"bad_relics", "duplicate relic id rejected")
	var unsorted_relic: PackedByteArray = rel_payload.duplicate()
	unsorted_relic[rel_marker + 2] = 99
	assert_eq(SkirmishWire.decode_payload(rel_header, unsorted_relic, {}).get("error"), &"bad_relics", "unsorted relic ids rejected")
	# Malformed hero skill cooldown player-meta block.
	var skill_state: Dictionary = {"players": {1: _player()}, "entities": {}, "sites": {}}
	(skill_state["players"] as Dictionary)[1]["hero_skill_cooldowns"] = [
		{"ability_id": &"ability.warhorse", "cooldown_remaining": 5.0},
	]
	var s_envs: Array[Dictionary] = SkirmishWire.encode(_meta(9), skill_state, {})
	var s_header: Dictionary = SkirmishWire.validate_envelope(s_envs[0])
	var s_payload: PackedByteArray = s_header["payload"] as PackedByteArray
	var meta_start: int = s_payload.size() - 10
	var bad_skill_flags: PackedByteArray = s_payload.duplicate()
	bad_skill_flags[meta_start + 5] = 8
	assert_eq(SkirmishWire.decode_payload(s_header, bad_skill_flags, {}).get("error"), &"bad_player_meta", "reserved player-meta flag rejected")
	var bad_skill_count: PackedByteArray = s_payload.duplicate()
	bad_skill_count[meta_start + 6] = 0
	assert_eq(SkirmishWire.decode_payload(s_header, bad_skill_count, {}).get("error"), &"bad_player_meta", "zero skill count rejected")
	var bad_skill_ds: PackedByteArray = s_payload.duplicate()
	bad_skill_ds[meta_start + 8] = 0
	bad_skill_ds[meta_start + 9] = 0
	assert_eq(SkirmishWire.decode_payload(s_header, bad_skill_ds, {}).get("error"), &"bad_player_meta", "zero cooldown rejected")
	# Snapshot relic sanitizer: strict canonical acceptance/rejection.
	var good_relics: Array[Dictionary] = SkirmishSnapshot.sanitize_relic_pickups(relic_state["relic_pickups"])
	assert_eq(good_relics.size(), 2, "canonical relic list accepted")
	assert_eq(good_relics[0]["relic_id"], &"relic.sunstone")
	var canonical_record: Dictionary = (relic_state["relic_pickups"] as Array)[0] as Dictionary
	assert_true(SkirmishSnapshot.sanitize_relic_pickups("bad").is_empty())
	assert_true(SkirmishSnapshot.sanitize_relic_pickups({"x": 1}).is_empty())
	var bad_unknown: Dictionary = canonical_record.duplicate(true)
	bad_unknown["extra"] = 1
	assert_true(SkirmishSnapshot.sanitize_relic_pickups([bad_unknown]).is_empty(), "unknown relic key rejected")
	var bad_nan: Dictionary = canonical_record.duplicate(true)
	bad_nan["x"] = NAN
	assert_true(SkirmishSnapshot.sanitize_relic_pickups([bad_nan]).is_empty(), "non-finite relic position rejected")
	var bad_inf: Dictionary = canonical_record.duplicate(true)
	bad_inf["z"] = INF
	assert_true(SkirmishSnapshot.sanitize_relic_pickups([bad_inf]).is_empty(), "infinite relic position rejected")
	var bad_dropped: Dictionary = canonical_record.duplicate(true)
	bad_dropped["dropped"] = 1
	assert_true(SkirmishSnapshot.sanitize_relic_pickups([bad_dropped]).is_empty(), "non-bool dropped rejected")
	var bad_dropped_by: Dictionary = canonical_record.duplicate(true)
	bad_dropped_by["dropped_by_player_id"] = 2
	assert_true(SkirmishSnapshot.sanitize_relic_pickups([bad_dropped_by]).is_empty(), "dropped_by on non-dropped rejected")
	var bad_dup_relic: Dictionary = canonical_record.duplicate(true)
	bad_dup_relic["entity_id"] = 51
	assert_true(SkirmishSnapshot.sanitize_relic_pickups([canonical_record, bad_dup_relic]).is_empty(), "duplicate relic id rejected")
	var reversed: Array = [relic_state["relic_pickups"][1], relic_state["relic_pickups"][0]]
	assert_true(SkirmishSnapshot.sanitize_relic_pickups(reversed).is_empty(), "unsorted records rejected")
	var too_many: Array = []
	for index: int in range(SkirmishSnapshot.MAX_RELIC_PICKUPS + 1):
		too_many.append({"entity_id": index + 1, "relic_id": &"relic.sunstone", "x": 0.0, "y": 0.0, "z": 0.0,
			"dropped": false, "dropped_by_player_id": 0})
	assert_true(SkirmishSnapshot.sanitize_relic_pickups(too_many).is_empty(), "oversized relic list rejected")


func _new_sections_budget_state(player_count: int, entities_per_player: int) -> Dictionary:
	var players: Dictionary = {}
	var entities: Dictionary = {}
	var next_id: int = 1
	for pid: int in range(1, player_count + 1):
		var player: Dictionary = _player(200 + pid)
		player["hero_skill_cooldowns"] = [
			{"ability_id": &"ability.warhorse", "cooldown_remaining": 1.9},
		]
		players[pid] = player
		for index: int in range(entities_per_player):
			var is_building: bool = index == 0
			var entry: Dictionary = {
				"id": next_id, "kind": &"building" if is_building else &"unit",
				"owner": pid,
				"def_id": &"building.barracks" if is_building else (&"unit.worker" if index % 2 == 0 else &"unit.militia"),
				"x": float(pid * 10) + float(index) * 0.75, "y": 0.0, "z": -float(pid * 7) + float(index) * 0.5,
				"health": 400.0 if is_building else 40.0 + float(index),
				"max_health": 520.0 if is_building else 100.0,
				"state": &"complete" if is_building else &"idle", "construction": 1.0,
			}
			if is_building:
				entry["upgrading"] = true
				entry["upgrade_target_id"] = &"building.barracks_veteran"
				entry["upgrade_progress"] = 0.5
				entry["repairing"] = true
				entry["repair_remaining_hp"] = 100.0
				entry["repair_worker_count"] = 2
				entry["production_queue"] = [
					{"unit_id": &"unit.militia", "is_drill": false, "cost": {"wood": 50, "food": 10}},
					{"unit_id": &"unit.spearman", "is_drill": false, "cost": {"wood": 30, "gold": 15}},
				]
			entities[next_id] = entry
			next_id += 1
	var relics: Array[Dictionary] = []
	var relic_ids: Array[StringName] = [
		&"relic.sunstone", &"relic.mana_crystal", &"relic.ancient_crown",
		&"relic.aegis_shard", &"relic.blood_chalice", &"relic.iron_seal",
	]
	for index: int in range(relic_ids.size()):
		relics.append({
			"entity_id": 9000 + index + 1, "relic_id": relic_ids[index],
			"x": float(index * 3) - 6.0, "y": 0.0, "z": float(index * 2.5) - 4.0,
			"dropped": false, "dropped_by_player_id": 0,
		})
	return {"players": players, "entities": entities, "sites": {}, "relic_pickups": relics}


func _decode_envelopes(envs: Array[Dictionary], base_state: Dictionary = {}) -> Dictionary:
	var header: Dictionary = SkirmishWire.validate_envelope(envs[0])
	if header.is_empty():
		return {}
	if int(header["chunk_count"]) <= 1:
		return SkirmishWire.decode_payload(header, header["payload"] as PackedByteArray, base_state)
	var parts: Array = []
	parts.resize(int(header["chunk_count"]))
	for raw: Variant in envs:
		var frame: Dictionary = SkirmishWire.validate_envelope(raw)
		if frame.is_empty() or int(frame["seq"]) != int(header["seq"]) \
				or int(frame["chunk_count"]) != int(header["chunk_count"]):
			return {}
		parts[int(frame["chunk_index"])] = frame["payload"]
	var payload := PackedByteArray()
	for part: Variant in parts:
		if part == null:
			return {}
		payload.append_array(part as PackedByteArray)
	return SkirmishWire.decode_payload(header, payload, base_state)


func test_new_sections_budget_keyframe_delta_and_envelope_limits() -> void:
	for case: Dictionary in [
		{"players": 2, "entities": 4, "limit": NEW_SECTIONS_LIMIT_2P, "label": "2p"},
		{"players": 8, "entities": 14, "limit": NEW_SECTIONS_LIMIT_8P, "label": "8p_112"},
	]:
		var player_count: int = int(case["players"])
		var state: Dictionary = _new_sections_budget_state(player_count, int(case["entities"]))
		var key_envs: Array[Dictionary] = SkirmishWire.encode(_meta(1), state, {})
		var key_max: int = 0
		for env: Dictionary in key_envs:
			var frame_bytes: PackedByteArray = env["f"] as PackedByteArray
			assert_less_equal(float(frame_bytes.size()), float(SkirmishWire.MAX_FRAME_BYTES), "frame <=1064 B")
			key_max = maxi(key_max, var_to_bytes(["room-1", env]).size())
		assert_less_equal(float(key_max), float(case["limit"]), "%s keyframe RPC <= limit" % String(case["label"]))
		var key_decoded: Dictionary = _decode_envelopes(key_envs)
		assert_true(bool(key_decoded.get("ok", false)), "budget keyframe decodes: %s" % str(key_decoded.get("error", &"")))
		if not bool(key_decoded.get("ok", false)):
			continue
		var base: Dictionary = key_decoded["state"] as Dictionary
		var next: Dictionary = state.duplicate(true)
		var first_building: Dictionary = (next["entities"] as Dictionary)[1]
		first_building["repair_remaining_hp"] = 60.0
		first_building["upgrade_progress"] = 0.6
		((next["relic_pickups"] as Array)[0] as Dictionary)["x"] = 5.0
		var delta_envs: Array[Dictionary] = SkirmishWire.encode(_meta(2, 1), next, base)
		var delta_max: int = 0
		for env: Dictionary in delta_envs:
			var frame_bytes: PackedByteArray = env["f"] as PackedByteArray
			assert_less_equal(float(frame_bytes.size()), float(SkirmishWire.MAX_FRAME_BYTES), "delta frame <=1064 B")
			delta_max = maxi(delta_max, var_to_bytes(["room-1", env]).size())
		assert_less_equal(float(delta_max), float(case["limit"]), "%s delta RPC <= limit" % String(case["label"]))
		var d_decoded: Dictionary = _decode_envelopes(delta_envs, base)
		assert_true(bool(d_decoded.get("ok", false)), "budget delta decodes: %s" % str(d_decoded.get("error", &"")))
		if not bool(d_decoded.get("ok", false)):
			continue
		var d_state: Dictionary = d_decoded["state"] as Dictionary
		assert_almost_eq(float(((d_state["entities"] as Dictionary)[1] as Dictionary)["repair_remaining_hp"]), 60.0, 0.26)
		assert_almost_eq(float(((d_state["relic_pickups"] as Array)[0] as Dictionary)["x"]), 5.0, 0.026)
		var payload_bytes: int = key_envs.size() * SkirmishWire.HEADER_BYTES
		print("FOLLOWUP_BUDGET %s key_chunks=%d key_rpc_max=%dB delta_chunks=%d delta_rpc_max=%dB key_payload~%dB" % [
			String(case["label"]), key_envs.size(), key_max, delta_envs.size(), delta_max, payload_bytes,
		])


func _create_world(fog_enabled: bool, extra: Dictionary = {}) -> SkirmishWorld:
	var map_scene: PackedScene = load("res://scenes/maps/test_valley.tscn") as PackedScene
	var map: TestValleyMap = map_scene.instantiate() as TestValleyMap
	add_root_node(map)
	await get_scene_tree().process_frame
	var world := SkirmishWorld.new()
	world.name = "FollowupParityWorld"
	add_root_node(world)
	var roster: MatchRoster = MatchRoster.create_default(2, &"duel", 4242, MatchRoster.TEAM_MODE_FFA)
	var options: Dictionary = {"fog_of_war_enabled": fog_enabled, "auto_attack_enabled": false}
	for key: Variant in extra.keys():
		options[key] = extra[key]
	world.configure(map, {}, options, roster)
	world.set_ai_enabled(false)
	world.start_match()
	world.set_physics_process(false)
	return world


func _tc(world: SkirmishWorld, player_id: int = 1) -> BuildingEntity:
	for building: BuildingEntity in world.get_buildings(player_id):
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building
	return null


func _stock(world: SkirmishWorld, player_id: int = 1, amount: int = 5000) -> void:
	var inventory: ResourceInventory = world.get_economy()[player_id] as ResourceInventory
	if inventory == null:
		return
	for kind: StringName in [&"wood", &"stone", &"gold", &"food"]:
		inventory.add(kind, amount)


func _decode_slot(frames: Dictionary, slot: int) -> Dictionary:
	var envs: Array = frames[slot] as Array
	var header: Dictionary = SkirmishWire.validate_envelope(envs[0])
	return SkirmishWire.decode_payload(header, header["payload"] as PackedByteArray, {})


func test_interest_extracts_upgrade_repair_production_hero_skills_and_gates_enemies() -> void:
	var world: SkirmishWorld = await _create_world(false, {"heroes_enabled": true})
	_stock(world)
	var roster: MatchRoster = world.get_roster()
	var tc: BuildingEntity = _tc(world, 1)
	assert_not_null(tc)
	if tc == null:
		return
	var origin: Vector3 = tc.global_position
	var upgrade_b: BuildingEntity = world.call(
		"_spawn_building", 1, &"building.watchtower", origin + Vector3(9.0, 0.0, 0.0), true
	) as BuildingEntity
	var repair_b: BuildingEntity = world.call(
		"_spawn_building", 1, &"building.barracks", origin + Vector3(-9.0, 0.0, 0.0), true
	) as BuildingEntity
	var train_b: BuildingEntity = world.call(
		"_spawn_building", 1, &"building.barracks", origin + Vector3(0.0, 0.0, 9.0), true
	) as BuildingEntity
	assert_not_null(upgrade_b)
	assert_not_null(repair_b)
	assert_not_null(train_b)
	if upgrade_b == null or repair_b == null or train_b == null:
		return
	var target_def: BuildingDefinition = world.get_upgrade_target_definition(upgrade_b.entity_id)
	assert_not_null(target_def, "watchtower has an upgrade target")
	if target_def != null:
		assert_true(upgrade_b.begin_upgrade(target_def), "upgrade started")
		upgrade_b.advance_upgrade(0.25)
	repair_b.get_state().apply_damage(120.0)
	var worker_ids: Array[int] = []
	for unit: SkirmishUnitEntity in world.get_units(1):
		if unit != null and unit.is_alive() and unit.is_worker():
			worker_ids.append(unit.entity_id)
	assert_greater(float(worker_ids.size()), 0.0)
	var repair_workers: int = mini(worker_ids.size(), 2)
	var repair_slice: Array[int] = worker_ids.slice(0, repair_workers)
	var repair_started: Dictionary = world.request_repair(1, repair_slice, repair_b.entity_id)
	assert_true(bool(repair_started.get("ok", false)), "repair started: %s" % str(repair_started))
	assert_true(bool(world.request_train(1, train_b.entity_id, &"unit.militia").get("ok", false)), "militia queued")
	assert_true(bool(world.request_train(1, train_b.entity_id, &"unit.spearman").get("ok", false)), "spearman queued")
	var hero: SkirmishUnitEntity = world.get_hero_unit(1)
	assert_not_null(hero)
	var skill_result: Dictionary = world.request_hero_skill(1, &"ability.warhorse")
	assert_true(bool(skill_result.get("ok", false)), "hero skill cast: %s" % str(skill_result))
	var shared: Dictionary = SkirmishInterest.build_shared_context(world, roster)
	var own_state: Dictionary = SkirmishInterest.build_state(world, roster, 1, shared)
	var own_entities: Dictionary = own_state["entities"] as Dictionary
	var own_upgrade: Dictionary = own_entities[upgrade_b.entity_id] as Dictionary
	assert_true(bool(own_upgrade.get("upgrading", false)), "owner receives upgrading detail")
	assert_eq(own_upgrade.get("upgrade_target_id"), target_def.building_id if target_def != null else &"")
	assert_almost_eq(float(own_upgrade.get("upgrade_progress", 0.0)), 0.25, 0.02)
	var own_repair: Dictionary = own_entities[repair_b.entity_id] as Dictionary
	assert_true(bool(own_repair.get("repairing", false)), "owner receives repair detail")
	assert_almost_eq(float(own_repair.get("repair_remaining_hp", 0.0)), 120.0, 0.5)
	assert_eq(int(own_repair.get("repair_worker_count", 0)), repair_workers)
	var own_train: Dictionary = own_entities[train_b.entity_id] as Dictionary
	var exact_queue: Array = own_train.get("production_queue", []) as Array
	assert_eq(exact_queue.size(), 2, "owner receives exact production queue entries")
	assert_eq((exact_queue[0] as Dictionary).get("unit_id"), &"unit.militia")
	assert_eq((exact_queue[1] as Dictionary).get("unit_id"), &"unit.spearman")
	for index: int in range(exact_queue.size()):
		var preview: Dictionary = world.get_production_cancel_preview(train_b.entity_id, index)
		assert_eq((exact_queue[index] as Dictionary).get("cost"), preview.get("cost"), "queued paid cost matches server preview")
	var own_player: Dictionary = (own_state["players"] as Dictionary)[1] as Dictionary
	var own_skills: Array = own_player.get("hero_skill_cooldowns", []) as Array
	assert_eq(own_skills.size(), 1, "own hero cooldown replicated")
	assert_eq((own_skills[0] as Dictionary)["ability_id"], &"ability.warhorse")
	assert_greater(float((own_skills[0] as Dictionary)["cooldown_remaining"]), 0.0)
	assert_greater((own_state["relic_pickups"] as Array).size(), 0.0, "fog-off world replicates relic pickups")
	# Enemy viewer near the base (fog off) gets public fields only.
	var spotter: SkirmishUnitEntity = world._spawn_unit(2, &"unit.worker", origin + Vector3(3.0, 0.0, 0.0)) as SkirmishUnitEntity
	assert_not_null(spotter)
	var shared_enemy: Dictionary = SkirmishInterest.build_shared_context(world, roster)
	var enemy_state: Dictionary = SkirmishInterest.build_state(world, roster, 2, shared_enemy)
	var enemy_entities: Dictionary = enemy_state["entities"] as Dictionary
	if enemy_entities.has(upgrade_b.entity_id):
		var enemy_upgrade: Dictionary = enemy_entities[upgrade_b.entity_id] as Dictionary
		assert_false(enemy_upgrade.has("upgrading"), "enemy never receives upgrade detail keys")
		assert_false(enemy_upgrade.has("repairing"), "enemy never receives repair detail keys")
		assert_false(enemy_upgrade.has("production_queue"), "enemy never receives production queue entries")
		assert_eq(int(enemy_upgrade.get("queue_count", -1)), 0, "enemy queue summary gated")
	var enemy_player1: Dictionary = (enemy_state["players"] as Dictionary)[1] as Dictionary
	assert_false(enemy_player1.has("hero_skill_cooldowns"), "enemy viewer never receives another player's cooldowns")
	var frames: Dictionary = SkirmishViewSync.new().build_frames(
		1, 1, 0.1, world, roster, [1, 2], 0, 0, false
	)
	var owner_decoded: Dictionary = _decode_slot(frames, 1)
	var enemy_decoded: Dictionary = _decode_slot(frames, 2)
	assert_true(bool(owner_decoded.get("ok", false)))
	assert_true(bool(enemy_decoded.get("ok", false)))
	var owner_wire: Dictionary = owner_decoded["state"] as Dictionary
	var owner_wire_b: Dictionary = (owner_wire["entities"] as Dictionary)[upgrade_b.entity_id] as Dictionary
	assert_true(bool(owner_wire_b["upgrading"]), "owner wire carries upgrade detail")
	assert_eq((owner_wire_b["production_queue"] as Array).size(), 0, "upgrade-only building has no queue")
	var owner_repair_b: Dictionary = (owner_wire["entities"] as Dictionary)[repair_b.entity_id] as Dictionary
	assert_true(bool(owner_repair_b["repairing"]))
	assert_eq(int(owner_repair_b["repair_worker_count"]), repair_workers)
	var owner_train_b: Dictionary = (owner_wire["entities"] as Dictionary)[train_b.entity_id] as Dictionary
	assert_eq((owner_train_b["production_queue"] as Array).size(), 2)
	assert_eq((((owner_wire["players"] as Dictionary)[1] as Dictionary)["hero_skill_cooldowns"] as Array).size(), 1)
	assert_eq((owner_wire["relic_pickups"] as Array).size(), world.get_relic_pickups().size())
	var enemy_wire: Dictionary = enemy_decoded["state"] as Dictionary
	var enemy_wire_b: Dictionary = (enemy_wire["entities"] as Dictionary)[upgrade_b.entity_id] as Dictionary
	assert_false(bool(enemy_wire_b["upgrading"]), "enemy wire upgrade default")
	assert_false(bool(enemy_wire_b["repairing"]), "enemy wire repair default")
	assert_true((enemy_wire_b["production_queue"] as Array).is_empty(), "enemy wire queue empty")
	assert_false((enemy_wire_b["upgrade_target_id"] as StringName) != &"", "enemy wire target empty")
	var enemy_wire_train: Dictionary = (enemy_wire["entities"] as Dictionary)[train_b.entity_id] as Dictionary
	assert_true((enemy_wire_train["production_queue"] as Array).is_empty(), "enemy wire train queue empty")
	assert_true((((enemy_wire["players"] as Dictionary)[1] as Dictionary)["hero_skill_cooldowns"] as Array).is_empty(), "enemy wire player1 cooldown empty")
	world.queue_free()


func test_relic_pickups_replicate_with_fog_reveal_pickup_and_drop() -> void:
	var world: SkirmishWorld = await _create_world(
		true, {"heroes_enabled": true, "fog_start_explored": false}
	)
	var roster: MatchRoster = world.get_roster()
	var pickups: Array[Dictionary] = world.get_relic_pickups()
	assert_greater(float(pickups.size()), 1.0, "heroes world spawns relic pickups")
	if pickups.is_empty():
		return
	var enemy_tc: BuildingEntity = _tc(world, 2)
	assert_not_null(enemy_tc)
	if enemy_tc == null:
		return
	var watched: Dictionary = pickups[0]
	var watched_id: int = int(watched.get("entity_id", 0))
	var watched_relic: StringName = watched.get("relic_id", &"") as StringName
	var hidden_spot: Vector3 = enemy_tc.global_position
	assert_true(world._hero_rpg_service.move_relic_pickup(watched_id, hidden_spot), "pickup moved to enemy camp")
	assert_false(world.is_position_explored_to(1, hidden_spot), "enemy camp unexplored for slot 1")
	assert_true(world.is_position_explored_to(2, hidden_spot), "enemy camp explored for slot 2")
	var shared: Dictionary = SkirmishInterest.build_shared_context(world, roster)
	var state1: Dictionary = SkirmishInterest.build_state(world, roster, 1, shared)
	var state2: Dictionary = SkirmishInterest.build_state(world, roster, 2, shared)
	assert_false(_has_relic(state1, watched_id), "unexplored pickup hidden from slot 1 state")
	assert_true(_has_relic(state2, watched_id), "enemy sees own-camp pickup")
	var frames: Dictionary = SkirmishViewSync.new().build_frames(
		1, 1, 0.1, world, roster, [1, 2], 0, 0, false
	)
	var d1: Dictionary = _decode_slot(frames, 1)
	var d2: Dictionary = _decode_slot(frames, 2)
	assert_true(bool(d1.get("ok", false)) and bool(d2.get("ok", false)))
	var wire1: Dictionary = d1["state"] as Dictionary
	var wire2: Dictionary = d2["state"] as Dictionary
	assert_false(_has_relic(wire1, watched_id), "unexplored pickup absent from slot 1 wire frame")
	assert_true(_has_relic(wire2, watched_id), "slot 2 wire frame includes camp pickup")
	if not _has_relic(wire1, watched_id):
		var slot1_payload: PackedByteArray = (SkirmishWire.validate_envelope((frames[1] as Array)[0]))["payload"] as PackedByteArray
		var slot1_text: String = slot1_payload.get_string_from_ascii()
		assert_false(slot1_text.contains(String(watched_relic)), "hidden pickup relic id string not in slot 1 frame")
	# Reveal the enemy camp for slot 1 -> pickup appears without server state change.
	var grid: FogGrid = world.get_visibility_service().get_grid(1) as FogGrid
	assert_not_null(grid)
	if grid != null:
		grid.begin_visibility_pass()
		grid.reveal_circle(hidden_spot, 6.0)
		grid.commit_visibility_pass()
	var state1_revealed: Dictionary = SkirmishInterest.build_state(world, roster, 1, shared)
	assert_true(_has_relic(state1_revealed, watched_id), "revealed pickup appears for slot 1")
	var frames2: Dictionary = SkirmishViewSync.new().build_frames(
		2, 2, 0.2, world, roster, [1, 2], 0, 0, false
	)
	var d1b: Dictionary = _decode_slot(frames2, 1)
	assert_true(bool(d1b.get("ok", false)))
	assert_true(_has_relic(d1b["state"] as Dictionary, watched_id), "revealed pickup in slot 1 wire frame")
	# Pickup: artifact disappears from replicated state.
	var hero1: SkirmishUnitEntity = world.get_hero_unit(1)
	assert_not_null(hero1)
	if hero1 == null:
		return
	hero1.global_position = (world._hero_rpg_service.get_relic_pickup(watched_id).get("position", Vector3.ZERO) as Vector3)
	var picked: Dictionary = world.request_pickup_relic(1, watched_id, hero1.entity_id)
	assert_true(bool(picked.get("ok", false)), "pickup succeeds: %s" % str(picked))
	shared = SkirmishInterest.build_shared_context(world, roster)
	var state1_picked: Dictionary = SkirmishInterest.build_state(world, roster, 1, shared)
	assert_false(_has_relic(state1_picked, watched_id), "picked pickup removed from state")
	var frames3: Dictionary = SkirmishViewSync.new().build_frames(
		3, 3, 0.3, world, roster, [1, 2], 0, 0, false
	)
	var d1c: Dictionary = _decode_slot(frames3, 1)
	assert_true(bool(d1c.get("ok", false)))
	assert_false(_has_relic(d1c["state"] as Dictionary, watched_id), "picked pickup removed from wire frame")
	# Drop via hero death: dropped pickup appears (explored camp) flagged dropped.
	world._apply_damage_to_entity(hero1, 100000.0, null)
	var dropped_id: int = 0
	for raw: Dictionary in world.get_relic_pickups():
		if raw.get("relic_id") == watched_relic and bool(raw.get("dropped", false)):
			dropped_id = int(raw.get("entity_id", 0))
			break
	assert_greater(float(dropped_id), 0.0, "hero death drops a neutral pickup")
	shared = SkirmishInterest.build_shared_context(world, roster)
	var state1_dropped: Dictionary = SkirmishInterest.build_state(world, roster, 1, shared)
	assert_true(_has_relic(state1_dropped, dropped_id), "dropped pickup replicated to viewer")
	for raw: Dictionary in state1_dropped["relic_pickups"] as Array:
		if int((raw as Dictionary).get("entity_id", 0)) == dropped_id:
			assert_true(bool((raw as Dictionary).get("dropped", false)), "dropped flag carried")
			assert_eq(int((raw as Dictionary).get("dropped_by_player_id", 0)), 1, "dropped_by player carried")
	world.queue_free()


func _has_relic(state: Dictionary, entity_id: int) -> bool:
	for raw: Variant in state.get("relic_pickups", []) as Array:
		if raw is Dictionary and int((raw as Dictionary).get("entity_id", 0)) == entity_id:
			return true
	return false
