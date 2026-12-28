extends "res://tests/framework/test_case.gd"
## Unit tests for the skirmish room server core: SkirmishSnapshot codec,
## SkirmishRoomSimulation (authoritative commands, dedupe, rate limit, pause,
## rebind, AI takeover, snapshots/events, single result) and SkirmishRoomClient
## (validated mirror state, monotonic command ids, snapshots/events, reconnect).

const ROOM_ID: String = "room-1"


class FakeSkirmishBridge extends DedicatedServerBridge:
	var sent_commands: Array[Dictionary] = []
	var sent_settings: Array[Dictionary] = []
	var sent_ready: Array[bool] = []
	var sent_leave: int = 0
	var sent_acks: Array[int] = []
	var sent_resyncs: int = 0

	func is_connected_client() -> bool:
		return true

	func request_skirmish_command(request: Dictionary) -> Error:
		var safe: Dictionary = SkirmishBridgeSanitizer.sanitize_command(request)
		if safe.is_empty():
			return ERR_INVALID_PARAMETER
		sent_commands.append(safe)
		return OK

	func request_room_settings(settings: Dictionary) -> Error:
		var safe: Dictionary = SkirmishBridgeSanitizer.sanitize_settings(settings)
		if safe.is_empty():
			return ERR_INVALID_PARAMETER
		sent_settings.append(safe)
		return OK

	func request_set_ready(ready: bool) -> Error:
		sent_ready.append(ready)
		return OK

	func request_leave_room() -> Error:
		sent_leave += 1
		return OK

	func request_skirmish_ack(room_id: String, seq: int) -> Error:
		if room_id.is_empty() or seq <= 0:
			return ERR_INVALID_PARAMETER
		sent_acks.append(seq)
		return OK

	func request_skirmish_resync(room_id: String) -> Error:
		if room_id.is_empty():
			return ERR_INVALID_PARAMETER
		sent_resyncs += 1
		return OK


func _roster() -> MatchRoster:
	var roster: MatchRoster = MatchRoster.create_lobby(100, "Alice", MapSizePreset.ID_FOUR)
	roster.set_player_kind(2, MatchRoster.KIND_HUMAN, 200, "Bob")
	roster.add_ai_slot()
	roster.set_player_kind(4, MatchRoster.KIND_CLOSED)
	roster.apply_team_mode(MatchRoster.TEAM_MODE_FFA)
	return roster


## Minimal in-test viewer mirror: reassembles chunks and applies compact
## full/delta frames for one slot (independent of SkirmishRoomClient).
class TestMirror extends RefCounted:
	var history: Dictionary = {}
	var latest: Dictionary = {}
	var players: Dictionary = {}
	var entities: Dictionary = {}
	var sites: Dictionary = {}
	var resources: Dictionary = {}
	var last_seq: int = 0

	func accept(frames_by_slot: Dictionary, slot: int) -> Dictionary:
		var envelopes: Variant = frames_by_slot.get(slot, null)
		if not (envelopes is Array) or (envelopes as Array).is_empty():
			return {}
		var parts: Array = []
		var meta: Dictionary = {}
		for raw: Variant in envelopes as Array:
			var frame: Dictionary = SkirmishWire.validate_envelope(raw)
			if frame.is_empty():
				return {}
			if meta.is_empty():
				meta = frame
				parts.resize(int(frame["chunk_count"]))
			parts[int(frame["chunk_index"])] = frame["payload"]
		var payload := PackedByteArray()
		for part: Variant in parts:
			if part == null:
				return {}
			payload.append_array(part as PackedByteArray)
		if int(meta["seq"]) <= last_seq:
			return {}
		var delta: bool = bool(meta["delta"])
		var base: Dictionary = {}
		if delta:
			var base_seq: int = int(meta["base_seq"])
			if not history.has(base_seq):
				return {}
			base = history[base_seq] as Dictionary
		var decoded: Dictionary = SkirmishWire.decode_payload(meta, payload, base)
		if not bool(decoded.get("ok", false)):
			return {}
		var state: Dictionary = decoded["state"] as Dictionary
		players = state["players"] as Dictionary
		entities = state["entities"] as Dictionary
		sites = state["sites"] as Dictionary
		for raw_node: Variant in state["resource_upserts"] as Array:
			var node: Dictionary = raw_node as Dictionary
			resources[int(node["id"])] = node.duplicate(true)
		for raw_id: Variant in state["resource_removals"] as Array:
			resources.erase(int(raw_id))
		last_seq = int(meta["seq"])
		history[last_seq] = {"players": players, "entities": entities, "sites": sites}
		var list: Array = []
		for raw_entity: Variant in entities.values():
			list.append((raw_entity as Dictionary).duplicate(true))
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["id"]) < int(b["id"]))
		var resource_list: Array = []
		for raw_node: Variant in resources.values():
			resource_list.append((raw_node as Dictionary).duplicate(true))
		resource_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["id"]) < int(b["id"]))
		var site_list: Array = []
		for raw_site: Variant in sites.values():
			site_list.append((raw_site as Dictionary).duplicate(true))
		latest = {
			"kind": "skirmish", "seq": last_seq, "tick": int(meta["tick"]),
			"elapsed": float(meta["elapsed"]), "players": players.duplicate(true),
			"entities": list, "resources": resource_list, "sites": site_list,
			"winner_player_id": int(meta["winner_player"]),
			"winner_team_id": int(meta["winner_team"]), "you_slot": int(meta["viewer"]),
		}
		return latest


func _make_sim(roster: MatchRoster = null, match_options: Dictionary = {}, slot_peers: Dictionary = {}) -> Dictionary:
	var sim := SkirmishRoomSimulation.new()
	add_root_node(sim)
	var log: Dictionary = {
		"snapshots": [], "frames": [], "events": [], "finished": [], "feedback": [],
	}
	var mirror := TestMirror.new()
	log["mirror"] = mirror
	var used_roster: MatchRoster = roster if roster != null else _roster()
	var used_peers: Dictionary = slot_peers if not slot_peers.is_empty() else {1: 100, 2: 200}
	sim.configure(
		ROOM_ID, used_peers, used_roster,
		func(rid: String, frames_by_slot: Dictionary) -> void:
			log["frames"].append({"room": rid, "frames": frames_by_slot})
			var decoded: Dictionary = mirror.accept(frames_by_slot, 1)
			if not decoded.is_empty():
				log["snapshots"].append({"room": rid, "snapshot": decoded}),
		func(rid: String, batches_by_slot: Dictionary) -> void:
			for batch: Variant in batches_by_slot.get(1, []) as Array:
				log["events"].append({"room": rid, "events": batch}),
		func(rid: String, winner: int, final_snapshot: Dictionary) -> void: log["finished"].append({"room": rid, "winner": winner, "final": final_snapshot}),
		func(peer: int, message: String, is_error: bool) -> void: log["feedback"].append({"peer": peer, "message": message, "is_error": is_error}),
		match_options
	)
	# Decode the initial frames only when tests advance the simulation.
	return {"sim": sim, "log": log}


func _feedback(log: Dictionary, peer_id: int = -1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Variant in log["feedback"] as Array:
		var item: Dictionary = entry as Dictionary
		if peer_id < 0 or int(item["peer"]) == peer_id:
			out.append(item)
	return out


func _feedback_messages(log: Dictionary, peer_id: int = -1) -> Array[String]:
	var out: Array[String] = []
	for item: Dictionary in _feedback(log, peer_id):
		out.append(String(item["message"]))
	return out


func _all_events(log: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for batch_entry: Variant in log["events"] as Array:
		var batch: Dictionary = batch_entry as Dictionary
		for event: Variant in batch["events"] as Array:
			out.append((event as Dictionary).duplicate(true))
	return out


func _event_types(log: Dictionary) -> Array[StringName]:
	var out: Array[StringName] = []
	for event: Dictionary in _all_events(log):
		out.append(event["type"] as StringName)
	return out


func _player_entry() -> Dictionary:
	return SkirmishSnapshot.make_player_entry(200, 100, 100, 100, &"age.outpost", 25, false)


func _entity_entry(entity_id: int = 101) -> Dictionary:
	return SkirmishSnapshot.make_entity_entry(
		entity_id, &"unit", 1, &"unit.worker", Vector3(1.234, 0.0, -2.567),
		80.0, 100.0, &"idle", 1.0
	)


func _snapshot(seq: int, elapsed: float = 0.1, players: Dictionary = {}) -> Dictionary:
	var snapshot_players: Dictionary = players if not players.is_empty() else {1: _player_entry()}
	return SkirmishSnapshot.build(seq, seq, elapsed, snapshot_players, [_entity_entry()])


func test_snapshot_codec_roundtrip_bounds_and_rejections() -> void:
	var raw: Dictionary = SkirmishSnapshot.build(1, 5, 0.333, {1: _player_entry(), 2: _player_entry()}, [
		_entity_entry(101),
		SkirmishSnapshot.make_entity_entry(102, &"building", 2, &"building.town_center", Vector3(-3.0, 0.1, 4.0), 500.0, 600.0, &"construction", 0.42),
	])
	assert_true(SkirmishSnapshot.is_skirmish_snapshot(raw))
	var parsed: Dictionary = SkirmishSnapshot.parse(raw)
	assert_false(parsed.is_empty())
	assert_eq(parsed["kind"], "skirmish")
	assert_eq(parsed["seq"], 1)
	assert_eq(parsed["tick"], 5)
	assert_almost_eq(float(parsed["elapsed"]), 0.3)
	assert_eq((parsed["players"] as Dictionary).keys().size(), 2)
	assert_eq(int((parsed["players"] as Dictionary)[1]["wood"]), 200)
	assert_eq(int((parsed["players"] as Dictionary)[1]["score"]), 25)
	assert_eq((parsed["entities"] as Array).size(), 2)
	var ent: Dictionary = (parsed["entities"] as Array)[0] as Dictionary
	assert_eq(int(ent["id"]), 101)
	assert_eq(ent["kind"], &"unit")
	assert_eq(ent["def_id"], &"unit.worker")
	assert_eq(float(ent["x"]), float(_entity_entry(101)["x"]))
	assert_eq((parsed["entities"] as Array)[1]["state"], &"construction")
	assert_eq(int(parsed["winner_player_id"]), 0)
	# build() clamps and drops invalid entries.
	var clamped: Dictionary = SkirmishSnapshot.build(0, -4, -1.0, {9: _player_entry()}, [])
	assert_eq(int(clamped["seq"]), 1)
	assert_eq(int(clamped["tick"]), 0)
	assert_almost_eq(float(clamped["elapsed"]), 0.0)
	assert_true(SkirmishSnapshot.parse(clamped).is_empty(), "empty players snapshot is rejected")
	# Strict rejections: extra/missing keys, wrong types, non-finite values.
	var base: Dictionary = parsed.duplicate(true)
	var bad_payloads: Array = []
	var p: Dictionary = base.duplicate(true)
	p["extra"] = 1
	bad_payloads.append(p)
	p = base.duplicate(true)
	p.erase("players")
	bad_payloads.append(p)
	p = base.duplicate(true)
	p["kind"] = "bogus"
	bad_payloads.append(p)
	for mutation: Array in [
		["seq", 0], ["seq", 1.5], ["tick", -1], ["elapsed", NAN], ["elapsed", INF],
		["winner_player_id", -1], ["winner_player_id", 9], ["winner_team_id", 9],
		["players", {}], ["entities", "bad"],
	]:
		p = base.duplicate(true)
		p[String(mutation[0])] = mutation[1]
		bad_payloads.append(p)
	p = base.duplicate(true)
	(p["players"] as Dictionary)[1]["bogus"] = 1
	bad_payloads.append(p)
	p = base.duplicate(true)
	(p["players"] as Dictionary)[1]["wood"] = -5
	bad_payloads.append(p)
	p = base.duplicate(true)
	(p["players"] as Dictionary)[1]["eliminated"] = 1
	bad_payloads.append(p)
	p = base.duplicate(true)
	(p["players"] as Dictionary)[9] = _player_entry()
	bad_payloads.append(p)
	for mutation: Array in [
		["extra", 1], ["id", 0], ["id", 102], ["kind", "hero"], ["owner", -1],
		["def_id", "!!!"], ["max_health", 0.0], ["health", 999.0], ["health", NAN],
		["x", INF], ["construction", 1.5],
	]:
		p = base.duplicate(true)
		(p["entities"] as Array)[0][String(mutation[0])] = mutation[1]
		bad_payloads.append(p)
	for bad: Variant in bad_payloads:
		assert_true(SkirmishSnapshot.parse(bad).is_empty(), "should reject snapshot payload")
	assert_true(SkirmishSnapshot.parse("not a dict").is_empty())
	assert_true(SkirmishSnapshot.parse(null).is_empty())


func _event(seq: int, event_type: StringName, fields: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {"seq": seq, "tick": seq, "type": event_type}
	for key: Variant in fields.keys():
		out[key] = fields[key]
	return out


func test_event_codec_covers_every_type_and_rejects_malformed() -> void:
	var placed := _event(1, &"building_placed", {"entity_id": 5, "owner": 1, "def_id": &"building.campfire", "x": 1.004, "y": 0.0, "z": -2.0})
	var valid: Array[Dictionary] = [
		placed,
		_event(2, &"building_completed", {"entity_id": 5, "owner": 1, "def_id": &"building.campfire"}),
		_event(3, &"unit_trained", {"entity_id": 6, "owner": 2, "def_id": &"unit.worker"}),
		_event(4, &"entity_removed", {"entity_id": 5}),
		_event(5, &"research_started", {"owner": 1, "tech_id": &"tech.agriculture"}),
		_event(6, &"research_completed", {"owner": 1, "tech_id": &"tech.agriculture"}),
		_event(7, &"age_advance_started", {"owner": 1, "target_age_id": &"age.feudal"}),
		_event(8, &"age_advanced", {"owner": 1, "previous_age_id": &"age.outpost", "new_age_id": &"age.feudal"}),
		_event(9, &"player_eliminated", {"player_id": 3}),
		_event(10, &"match_ended", {"winner_player_id": 1, "winner_team_id": 2}),
		_event(11, &"capture", {"player_id": 2, "zone_id": &"site.keep", "team_id": 2}),
		_event(12, &"building_upgraded", {"entity_id": 5, "owner": 1, "previous_id": &"building.tower", "new_id": &"building.guard_tower"}),
		_event(13, &"worker_specialized", {"entity_id": 6, "owner": 1, "specialization_id": &"spec.miner"}),
		_event(14, &"hero_spawned", {"entity_id": 7, "owner": 1, "hero_id": &"hero.knight"}),
		_event(15, &"hero_died", {"owner": 1, "hero_id": &"hero.knight"}),
		_event(16, &"hero_skill_used", {"owner": 1, "ability_id": &"ability.warhorse"}),
		_event(17, &"hero_mount_changed", {"owner": 1, "mounted": true}),
		_event(18, &"wall_breached", {"entity_id": 8, "owner": 2}),
		_event(19, &"tree_felled", {"node_id": 9, "x": 1.004, "y": 0.0, "z": -2.0}),
		_event(20, &"animal_killed", {"node_id": 10, "kind": &"deer", "x": 2.0, "y": 0.0, "z": 3.0}),
		_event(21, &"livestock_owner_changed", {"sheep_id": 11, "previous_owner": 0, "new_owner": 2}),
		_event(22, &"site_captured", {"site_id": &"site.keep", "owner_team": 2, "capturing_team": 2}),
		_event(23, &"unit_converted", {"entity_id": 12, "from_owner": 2, "to_owner": 1}),
		_event(24, &"hero_leveled_up", {"owner": 1, "level": 2}),
		_event(25, &"relic_picked_up", {"owner": 1, "relic_id": &"relic.sunstone"}),
		_event(26, &"relic_dropped", {"owner": 1, "relic_id": &"relic.sunstone"}),
		_event(27, &"under_attack_alert", {"owner": 1, "entity_id": 13, "def_id": &"unit.militia", "severity": &"unit", "x": 2.0, "y": 0.0, "z": -3.0}),
	]
	var seen_types: Array[StringName] = []
	for raw: Dictionary in valid:
		var safe: Dictionary = SkirmishSnapshot.sanitize_event(raw)
		assert_false(safe.is_empty(), "valid event should sanitize: %s" % str(raw["type"]))
		assert_eq(safe.get("seq"), raw["seq"])
		assert_eq(safe.get("type"), raw["type"])
		seen_types.append(safe["type"] as StringName)
	for expected: StringName in SkirmishSnapshot.EVENT_TYPES:
		assert_true(seen_types.has(expected), "codec covers %s" % expected)
	var placed_safe: Dictionary = SkirmishSnapshot.sanitize_event(placed)
	assert_eq(placed_safe["entity_id"], 5)
	assert_eq(placed_safe["def_id"], &"building.campfire")
	assert_almost_eq(float(placed_safe["x"]), 1.0)
	# Draw result (winner 0) is valid.
	var draw: Dictionary = SkirmishSnapshot.sanitize_event(_event(1, &"match_ended", {"winner_player_id": 0, "winner_team_id": 0}))
	assert_false(draw.is_empty())
	assert_eq(draw["winner_player_id"], 0)
	var bad: Array = [
		"not a dict",
		_event(1, &"unknown_event", {"owner": 1}),
		_event(0, &"entity_removed", {"entity_id": 1}),
		_event(1, &"entity_removed", {"entity_id": 1, "tick": -1}),
		_event(1, &"entity_removed", {"entity_id": 0}),
		_event(1, &"entity_removed", {"entity_id": 1, "extra": 1}),
		_event(1, &"building_placed", {"entity_id": 5, "owner": 1, "def_id": &"building.campfire"}),
		_event(1, &"building_placed", {"entity_id": 5, "owner": 1, "def_id": &"building.campfire", "x": NAN, "y": 0.0, "z": 0.0}),
		_event(1, &"unit_trained", {"entity_id": 5, "owner": 0, "def_id": &"unit.worker"}),
		_event(1, &"unit_trained", {"entity_id": 5, "owner": 1, "def_id": &"!!!"}),
		_event(1, &"research_started", {"owner": 1}),
		_event(1, &"age_advance_started", {"owner": 1, "target_age_id": &""}),
		_event(1, &"age_advanced", {"owner": 1, "previous_age_id": &"age.outpost"}),
		_event(1, &"match_ended", {"winner_player_id": 9, "winner_team_id": 0}),
		_event(1, &"capture", {"player_id": 1, "zone_id": &"site.keep", "team_id": 1, "extra": 1}),
		_event(1, &"building_upgraded", {"entity_id": 5, "owner": 1, "previous_id": &"building.tower"}),
		_event(1, &"hero_spawned", {"entity_id": 0, "owner": 1, "hero_id": &"hero.knight"}),
		_event(1, &"hero_mount_changed", {"owner": 1, "mounted": 1}),
		_event(1, &"tree_felled", {"node_id": 9, "x": NAN, "y": 0.0, "z": 0.0}),
		_event(1, &"animal_killed", {"node_id": 9, "kind": &"deer", "x": 0.0, "y": 0.0, "z": 0.0, "extra": 1}),
		_event(1, &"livestock_owner_changed", {"sheep_id": 11, "previous_owner": 0, "new_owner": 9}),
		_event(1, &"site_captured", {"site_id": &"", "owner_team": 0, "capturing_team": 0}),
		_event(1, &"unit_converted", {"entity_id": 12, "from_owner": 0, "to_owner": 1}),
		_event(1, &"hero_leveled_up", {"owner": 1, "level": 0}),
		_event(1, &"relic_picked_up", {"owner": 1, "relic_id": &""}),
		_event(1, &"relic_dropped", {"owner": 0, "relic_id": &"relic.sunstone"}),
		_event(1, &"under_attack_alert", {"owner": 0, "entity_id": 13, "def_id": &"unit.militia", "severity": &"unit", "x": 0.0, "y": 0.0, "z": 0.0}),
		_event(1, &"under_attack_alert", {"owner": 1, "entity_id": 13, "def_id": &"unit.militia", "severity": &"bogus", "x": 0.0, "y": 0.0, "z": 0.0}),
		_event(1, &"under_attack_alert", {"owner": 1, "entity_id": 13, "def_id": &"unit.militia", "severity": &"unit", "x": NAN, "y": 0.0, "z": 0.0}),
	]
	for raw: Variant in bad:
		assert_true(SkirmishSnapshot.sanitize_event(raw).is_empty(), "should reject event %s" % str(raw))
	var oversized: Dictionary = _event(1, &"entity_removed", {"entity_id": 1})
	for index: int in range(8):
		oversized["extra_%d" % index] = 1
	assert_true(SkirmishSnapshot.sanitize_event(oversized).is_empty())


func test_configure_slots_snapshots_pause_and_shutdown() -> void:
	var unconfigured := SkirmishRoomSimulation.new()
	add_root_node(unconfigured)
	var noop := func(_a: Variant = null, _b: Variant = null, _c: Variant = null, _d: Variant = null) -> void: pass
	unconfigured.configure(ROOM_ID, {1: 100}, null, noop, noop, noop, noop)
	assert_false(unconfigured.is_configured())
	unconfigured.shutdown()
	var built: Dictionary = _make_sim()
	var sim: SkirmishRoomSimulation = built["sim"] as SkirmishRoomSimulation
	var log: Dictionary = built["log"] as Dictionary
	assert_true(sim.is_configured())
	assert_eq(sim.get_room_id(), ROOM_ID)
	assert_eq(sim.get_active_player_ids(), [1, 2, 3] as Array[int])
	assert_eq(sim.get_slot_for_peer(100), 1)
	assert_eq(sim.get_slot_for_peer(200), 2)
	assert_eq(sim.get_slot_for_peer(300), 0, "AI/non-human slots are not bound to peers")
	assert_eq(sim.get_peer_for_slot(2), 200)
	assert_eq(sim.get_peer_for_slot(3), 0)
	assert_true(sim.is_ai_slot(3))
	assert_false(sim.is_ai_slot(1))
	assert_false(sim.is_ai_slot(4))
	assert_eq(sim.get_winner_slot(), -1)
	assert_false(sim.is_finished())
	assert_false(sim.is_paused())
	assert_not_null(sim.get_map())
	assert_not_null(sim.get_world())
	# Second configure is ignored.
	sim.configure("room-x", {1: 999}, _roster(), noop, noop, noop, noop)
	assert_eq(sim.get_room_id(), ROOM_ID)
	assert_eq(sim.get_slot_for_peer(999), 0)
	# First 0.05s tick emits exactly one snapshot at tick 1.
	sim.advance(0.05)
	var snapshots: Array = log["snapshots"] as Array
	assert_eq(snapshots.size(), 1)
	assert_eq(sim.get_elapsed_seconds() > 0.0, true)
	var first: Dictionary = snapshots[0] as Dictionary
	assert_eq(first["room"], ROOM_ID)
	var snap: Dictionary = first["snapshot"] as Dictionary
	# Slot-1 compact frame decoded by the in-test mirror (fog off here, so
	# enemies inside the interest radius are included).
	var parsed: Dictionary = snap
	assert_false(parsed.is_empty(), "server compact frame must decode cleanly")
	assert_eq(parsed["seq"], 1)
	assert_eq(parsed["tick"], 1)
	assert_false((parsed["players"] as Dictionary).has(4))
	assert_true((parsed["players"] as Dictionary).has(1) and (parsed["players"] as Dictionary).has(2) and (parsed["players"] as Dictionary).has(3))
	var entities: Array = parsed["entities"] as Array
	assert_true(entities.size() >= 4, "viewer always receives own units + town center")
	assert_eq(parsed["you_slot"], 1, "frame carries the viewer slot")
	var last_id: int = 0
	for raw: Variant in entities:
		var entity: Dictionary = raw as Dictionary
		assert_true(int(entity["id"]) > last_id, "entities sorted by id")
		last_id = int(entity["id"])
		assert_true(int(entity["owner"]) >= 1 and int(entity["owner"]) <= 3)
		assert_true(String(entity["def_id"]).length() > 0)
	assert_eq(parsed["winner_player_id"], 0)
	assert_eq(parsed["winner_team_id"], 0)
	# 0.2s step = 4 snapshots max per step, seq strictly increasing.
	var before_sec: float = sim.get_elapsed_seconds()
	sim.advance(0.2)
	snapshots = log["snapshots"] as Array
	assert_eq(snapshots.size(), 5)
	var prev_seq: int = 0
	for index: int in range(snapshots.size()):
		var item: Dictionary = (snapshots[index] as Dictionary)["snapshot"] as Dictionary
		var item_seq: int = int(item["seq"])
		assert_true(item_seq > prev_seq)
		prev_seq = item_seq
	assert_almost_eq(sim.get_elapsed_seconds(), before_sec + 0.2, 0.0001)
	# Huge delta is capped at 4 snapshots and drops the backlog.
	sim.advance(1.0)
	assert_eq((log["snapshots"] as Array).size(), 9)
	sim.advance(0.05)
	assert_eq((log["snapshots"] as Array).size(), 10)
	# Pause: no ticks, no snapshots, capture_snapshot still works.
	var elapsed_paused: float = sim.get_elapsed_seconds()
	sim.set_paused(true)
	assert_true(sim.is_paused())
	sim.advance(0.5)
	assert_eq((log["snapshots"] as Array).size(), 10)
	assert_almost_eq(sim.get_elapsed_seconds(), elapsed_paused, 0.0001)
	var captured: Dictionary = SkirmishSnapshot.parse(sim.capture_snapshot())
	assert_false(captured.is_empty())
	assert_true(int(captured["seq"]) > prev_seq)
	assert_eq(int(captured["seq"]), 11)
	sim.set_paused(false)
	assert_false(sim.is_paused())
	sim.advance(0.05)
	assert_eq((log["snapshots"] as Array).size(), 11)
	var resumed: Dictionary = ((log["snapshots"] as Array)[10] as Dictionary)["snapshot"] as Dictionary
	assert_eq(int(resumed["seq"]), 12, "capture_snapshot consumed a sequence number")
	# Invalid deltas and post-shutdown calls are ignored.
	var count_before: int = (log["snapshots"] as Array).size()
	sim.advance(0.0)
	sim.advance(-1.0)
	sim.advance(NAN)
	assert_eq((log["snapshots"] as Array).size(), count_before)
	sim.shutdown()
	sim.shutdown()
	sim.advance(0.5)
	assert_eq((log["snapshots"] as Array).size(), count_before)
	assert_false(sim.handle_command(1, {"request_id": 1, "action": "stop", "entity_ids": [1]}))


func _find_worker(world: SkirmishWorld, player_id: int) -> int:
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit.is_worker():
			return unit.entity_id
	return 0


func _find_non_worker(world: SkirmishWorld, player_id: int) -> int:
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if not unit.is_worker():
			return unit.entity_id
	return 0


func _find_placement(world: SkirmishWorld, player_id: int, building_id: StringName, origin: Vector3) -> Vector3:
	for radius: float in [3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0]:
		for angle_deg: int in range(0, 360, 30):
			var angle: float = deg_to_rad(float(angle_deg))
			var candidate: Vector3 = origin + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
			if bool(world.can_place_building(player_id, building_id, candidate, false).get("ok", false)):
				return candidate
	return Vector3.INF


func test_commands_move_stop_attack_gather_and_ownership() -> void:
	var built: Dictionary = _make_sim()
	var sim: SkirmishRoomSimulation = built["sim"] as SkirmishRoomSimulation
	var log: Dictionary = built["log"] as Dictionary
	var world: SkirmishWorld = sim.get_world()
	var worker_id: int = _find_worker(world, 1)
	var fighter_id: int = _find_non_worker(world, 1)
	var worker: SkirmishUnitEntity = world.get_unit_by_id(worker_id)
	var tc: BuildingEntity = world.get_buildings(1)[0]
	assert_true(worker_id > 0 and fighter_id > 0)
	var dest: Vector3 = tc.global_position + Vector3(3.0, 0.0, 3.0)
	# Move then stop.
	assert_true(sim.handle_command(1, {"request_id": 1, "action": "move", "entity_ids": [worker_id], "destination": dest}))
	assert_eq(worker.get_task(), &"move")
	assert_true(sim.handle_command(1, {"request_id": 2, "action": "stop", "entity_ids": [worker_id]}))
	assert_eq(worker.get_task(), &"idle")
	# Gather a nearby land wood node with the worker.
	var node_id: int = 0
	for node: ResourceNodeEntity in world.get_resource_nodes():
		if node.is_alive() and not node.is_carried() and not node.is_naval_kind() and node.get_remaining() > 0:
			if node.resource_kind == &"wood" or node.resource_kind == &"stone" or node.resource_kind == &"gold" or node.resource_kind == &"tree":
				node_id = node.entity_id
				break
	assert_true(node_id > 0, "a land resource node should exist")
	assert_true(sim.handle_command(1, {"request_id": 3, "action": "gather", "worker_ids": [worker_id], "node_entity_id": node_id}))
	assert_true(worker.get_task() != &"idle", "gather assigns a worker task")
	# Attack an enemy unit with the fighter.
	var enemy_id: int = world.get_units(2)[0].entity_id
	assert_true(sim.handle_command(1, {"request_id": 4, "action": "attack", "unit_ids": [fighter_id], "target_entity_id": enemy_id}))
	assert_eq(world.get_unit_by_id(fighter_id).get_task(), &"attack")
	# Wrong owner: slot 2 cannot command slot 1's units or building.
	var enemy_worker: SkirmishUnitEntity = world.get_unit_by_id(world.get_units(2)[0].entity_id)
	assert_false(sim.handle_command(2, {"request_id": 1, "action": "move", "entity_ids": [worker_id], "destination": dest}))
	assert_true(enemy_worker.get_task() != &"move")
	assert_false(sim.handle_command(2, {"request_id": 2, "action": "attack", "unit_ids": [world.get_units(2)[0].entity_id], "target_entity_id": world.get_units(2)[1].entity_id}))
	assert_false(sim.handle_command(2, {"request_id": 3, "action": "gather", "worker_ids": [worker_id], "node_entity_id": node_id}))
	# Invalid/non-human slots and AI slots cannot issue commands.
	assert_false(sim.handle_command(0, {"request_id": 1, "action": "stop", "entity_ids": [worker_id]}))
	assert_false(sim.handle_command(9, {"request_id": 1, "action": "stop", "entity_ids": [worker_id]}))
	assert_false(sim.handle_command(3, {"request_id": 1, "action": "stop", "entity_ids": [world.get_units(3)[0].entity_id]}))
	# Slot 3 has no bound peer so no AI-controlled feedback is emitted.
	assert_false(_feedback_messages(log).has(SkirmishRoomSimulation.AI_CONTROLLED_FEEDBACK))


func test_invalid_command_payloads_are_rejected() -> void:
	var built: Dictionary = _make_sim()
	var sim: SkirmishRoomSimulation = built["sim"] as SkirmishRoomSimulation
	var log: Dictionary = built["log"] as Dictionary
	var world: SkirmishWorld = sim.get_world()
	var worker_id: int = _find_worker(world, 1)
	var tc_id: int = world.get_buildings(1)[0].entity_id
	var wood_before: int = int(world.get_player_resources(1)["wood"])
	var too_many_ids: Array = []
	for index: int in range(SkirmishRoomSimulation.MAX_ENTITY_IDS_PER_COMMAND + 1):
		too_many_ids.append(worker_id)
	var invalid: Array[Dictionary] = [
		{},
		{"action": "stop", "entity_ids": [worker_id]},
		{"request_id": "1", "action": "stop", "entity_ids": [worker_id]},
		{"request_id": 0, "action": "stop", "entity_ids": [worker_id]},
		{"request_id": -3, "action": "stop", "entity_ids": [worker_id]},
		{"request_id": 1, "action": "nuke", "entity_ids": [worker_id]},
		{"request_id": 1, "action": 5, "entity_ids": [worker_id]},
		{"request_id": 1, "action": "stop", "entity_ids": [worker_id], "player_id": 2},
		{"request_id": 1, "action": "move", "entity_ids": [worker_id], "destination": Vector3.ZERO, "slot": 1},
		{"request_id": 1, "action": "stop", "entity_ids": []},
		{"request_id": 1, "action": "stop", "entity_ids": [0]},
		{"request_id": 1, "action": "stop", "entity_ids": too_many_ids},
		{"request_id": 1, "action": "move", "entity_ids": [worker_id], "destination": Vector2(1.0, 2.0)},
		{"request_id": 1, "action": "move", "entity_ids": [worker_id], "destination": Vector3(NAN, 0.0, 0.0)},
		{"request_id": 1, "action": "move", "entity_ids": [worker_id], "destination": Vector3(2000.0, 0.0, 0.0)},
		{"request_id": 1, "action": "build", "worker_ids": [worker_id], "building_id": "Bad Id!", "position": Vector3.ZERO},
		{"request_id": 1, "action": "build", "worker_ids": [worker_id], "building_id": "building.campfire", "position": Vector3.INF},
		{"request_id": 1, "action": "train", "building_entity_id": tc_id, "unit_id": ""},
		{"request_id": 1, "action": "train", "building_entity_id": 0, "unit_id": "unit.worker"},
		{"request_id": 1, "action": "research", "tech_id": "!!!"},
		{"request_id": 1, "action": "advance_age", "extra": 1},
		{"request_id": 1, "action": "stop", "entity_ids": "not-an-array"},
	]
	for request: Dictionary in invalid:
		assert_false(sim.handle_command(1, request), "should reject %s" % str(request))
	assert_eq(int(world.get_player_resources(1)["wood"]), wood_before)
	var messages: Array[String] = _feedback_messages(log, 100)
	assert_true(messages.has(SkirmishRoomSimulation.INVALID_COMMAND_FEEDBACK))
	# Let the per-slot command budget refill; invalid attempts did not record
	# request ids, so id 1 is still accepted by the authoritative sim.
	sim.advance(1.0)
	assert_true(sim.handle_command(1, {"request_id": 1, "action": "stop", "entity_ids": [worker_id]}))


func test_command_rate_limit_dedupe_and_stale() -> void:
	var built: Dictionary = _make_sim()
	var sim: SkirmishRoomSimulation = built["sim"] as SkirmishRoomSimulation
	var log: Dictionary = built["log"] as Dictionary
	var world: SkirmishWorld = sim.get_world()
	var worker_id: int = _find_worker(world, 1)
	# 20 stop commands per second succeed; the rest are rejected silently after
	# one throttled "slow down" feedback while the 1s throttle window holds.
	var accepted: int = 0
	for index: int in range(SkirmishRoomSimulation.COMMANDS_PER_SECOND + 10):
		var request_id: int = 1 + index
		if sim.handle_command(1, {"request_id": request_id, "action": "stop", "entity_ids": [worker_id]}):
			accepted += 1
	assert_eq(accepted, SkirmishRoomSimulation.COMMANDS_PER_SECOND)
	var messages: Array[String] = _feedback_messages(log, 100)
	var slow_count: int = 0
	for message: String in messages:
		if message == SkirmishRoomSimulation.TOO_MANY_COMMANDS_FEEDBACK:
			slow_count += 1
	assert_eq(slow_count, 1, "rate-limit feedback is throttled to one per second")
	# A duplicate of an accepted id is ignored without feedback and without
	# consuming budget; a lower unseen id reports stale.
	var feedback_before: int = _feedback(log, 100).size()
	assert_false(sim.handle_command(1, {"request_id": 3, "action": "stop", "entity_ids": [worker_id]}))
	assert_eq(_feedback(log, 100).size(), feedback_before)
	sim.advance(1.0)
	assert_true(sim.handle_command(1, {"request_id": 100, "action": "stop", "entity_ids": [worker_id]}))
	assert_false(sim.handle_command(1, {"request_id": 50, "action": "stop", "entity_ids": [worker_id]}))
	assert_true(_feedback_messages(log, 100).has(SkirmishRoomSimulation.STALE_COMMAND_FEEDBACK))
	# Slot 2 has its own budget and request-id sequence.
	var unit2: int = _find_worker(world, 2)
	assert_true(sim.handle_command(2, {"request_id": 1, "action": "stop", "entity_ids": [unit2]}))


func test_commands_build_train_research_and_advance_age() -> void:
	var built: Dictionary = _make_sim()
	var sim: SkirmishRoomSimulation = built["sim"] as SkirmishRoomSimulation
	var log: Dictionary = built["log"] as Dictionary
	var world: SkirmishWorld = sim.get_world()
	var worker_id: int = _find_worker(world, 1)
	var tc: BuildingEntity = world.get_buildings(1)[0]
	var placement: Vector3 = _find_placement(world, 1, &"building.campfire", tc.global_position)
	assert_true(placement.is_finite(), "a campfire spot exists near the town center")
	# Build: one cost deduction, building_placed event, construction snapshot.
	var buildings_before: int = world.get_buildings(1).size()
	var campfire_cost: Dictionary = world.get_building_definition(&"building.campfire").get_cost()
	var campfire_wood: int = int(campfire_cost.get("wood", 0))
	var wood_start: int = int(world.get_player_resources(1)["wood"])
	assert_true(sim.handle_command(1, {
		"request_id": 1, "action": "build", "worker_ids": [worker_id],
		"building_id": &"building.campfire", "position": placement,
	}))
	assert_eq(world.get_buildings(1).size(), buildings_before + 1)
	assert_eq(int(world.get_player_resources(1)["wood"]), wood_start - campfire_wood)
	assert_eq(_event_types(log), [&"building_placed"] as Array[StringName])
	var placed_event: Dictionary = _all_events(log)[0]
	assert_eq(placed_event["owner"], 1)
	assert_eq(placed_event["def_id"], &"building.campfire")
	var placed_id: int = int(placed_event["entity_id"])
	var snap: Dictionary = sim.capture_snapshot()
	var found_entry: Dictionary = {}
	for raw: Variant in snap["entities"] as Array:
		if int((raw as Dictionary)["id"]) == placed_id:
			found_entry = raw as Dictionary
	assert_false(found_entry.is_empty(), "construction site appears in snapshots")
	assert_eq(found_entry["state"], &"construction")
	assert_true(float(found_entry["construction"]) < 1.0)
	# Duplicate request id does not double-spend or duplicate the event.
	var events_before: int = (log["events"] as Array).size()
	assert_false(sim.handle_command(1, {
		"request_id": 1, "action": "build", "worker_ids": [worker_id],
		"building_id": &"building.campfire", "position": placement,
	}))
	assert_eq(world.get_buildings(1).size(), buildings_before + 1)
	assert_eq(int(world.get_player_resources(1)["wood"]), wood_start - campfire_wood)
	assert_eq((log["events"] as Array).size(), events_before)
	# Train: accepted once; slot 2 cannot train from slot 1's town center.
	assert_false(sim.handle_command(2, {
		"request_id": 1, "action": "train", "building_entity_id": tc.entity_id, "unit_id": &"unit.worker",
	}))
	var units_before: int = world.get_units(1).size()
	# Worker cost is nation-dependent (get_unit_cost), so compare every wallet key.
	var worker_cost: Dictionary = world.get_unit_cost(1, &"unit.worker")
	var res_before_train: Dictionary = world.get_player_resources(1).duplicate(true)
	assert_true(sim.handle_command(1, {
		"request_id": 2, "action": "train", "building_entity_id": tc.entity_id, "unit_id": &"unit.worker",
	}))
	var res_after_train: Dictionary = world.get_player_resources(1)
	for key: String in ["wood", "stone", "gold", "food"]:
		assert_eq(
			int(res_after_train[key]), int(res_before_train[key]) - int(worker_cost.get(key, 0)),
			"%s deducted by worker cost" % key
		)
	assert_eq(world.get_production_queue(tc.entity_id).size(), 1)
	assert_false(sim.handle_command(1, {
		"request_id": 2, "action": "train", "building_entity_id": tc.entity_id, "unit_id": &"unit.worker",
	}))
	assert_eq(world.get_production_queue(tc.entity_id).size(), 1)
	assert_eq(world.get_player_resources(1), res_after_train, "duplicate request id does not spend again")
	# Advance time in small steps: training completes and queues unit_trained.
	for _step: int in range(45):
		sim.advance(0.2)
	assert_eq(world.get_units(1).size(), units_before + 1)
	assert_true(_event_types(log).has(&"unit_trained"))
	# Research reaches the world rules (missing prerequisite building reported,
	# not a schema rejection).
	var tech_id: StringName = world.get_technology_ids()[0]
	assert_false(sim.handle_command(1, {"request_id": 3, "action": "research", "tech_id": tech_id}))
	var last_feedback: Dictionary = _feedback(log, 100).back() as Dictionary
	assert_true(bool(last_feedback["is_error"]))
	assert_true(String(last_feedback["message"]) != SkirmishRoomSimulation.INVALID_COMMAND_FEEDBACK)
	# Advance age (grant enough of every resource for the current age cost).
	var age_cost: Dictionary = world.get_age_advance_cost(1)
	world.grant_territory_income(1, {
		"wood": int(age_cost.get("wood", 0)) + 50, "stone": int(age_cost.get("stone", 0)) + 50,
		"gold": int(age_cost.get("gold", 0)) + 50, "food": int(age_cost.get("food", 0)) + 50,
	})
	var res_before: Dictionary = world.get_player_resources(1).duplicate()
	assert_true(sim.handle_command(1, {"request_id": 4, "action": "advance_age"}))
	var res_after: Dictionary = world.get_player_resources(1)
	var cost_spent: bool = false
	for key: String in ["wood", "stone", "gold", "food"]:
		if int(age_cost.get(key, 0)) > 0:
			assert_true(int(res_after.get(key, 0)) < int(res_before.get(key, 0)), "%s spent on age advance" % key)
			cost_spent = true
	assert_true(cost_spent, "age advance has a positive cost")
	assert_true(_event_types(log).has(&"age_advance_started"))
	var age_event: Dictionary = {}
	for event: Dictionary in _all_events(log):
		if (event["type"] as StringName) == &"age_advance_started":
			age_event = event
	assert_eq(age_event["owner"], 1)
	assert_eq(age_event["target_age_id"], &"age.feudal")
	assert_true(sim.handle_command(1, {"request_id": 5, "action": "stop", "entity_ids": [worker_id]}))


func test_pause_blocks_commands_and_capture_still_works() -> void:
	var built: Dictionary = _make_sim()
	var sim: SkirmishRoomSimulation = built["sim"] as SkirmishRoomSimulation
	var log: Dictionary = built["log"] as Dictionary
	var worker_id: int = _find_worker(sim.get_world(), 1)
	sim.set_paused(true)
	assert_false(sim.handle_command(1, {"request_id": 1, "action": "stop", "entity_ids": [worker_id]}))
	assert_true(_feedback_messages(log, 100).has(SkirmishRoomSimulation.MATCH_PAUSED_FEEDBACK))
	sim.advance(0.25)
	assert_eq((log["snapshots"] as Array).size(), 0)
	assert_false(SkirmishSnapshot.parse(sim.capture_snapshot()).is_empty(), "capture_snapshot works while paused")
	sim.set_paused(false)
	assert_true(sim.handle_command(1, {"request_id": 1, "action": "stop", "entity_ids": [worker_id]}))
	sim.advance(0.05)
	assert_eq((log["snapshots"] as Array).size(), 1)


func test_rebind_peer_and_ai_takeover_for_any_slot() -> void:
	var built: Dictionary = _make_sim()
	var sim: SkirmishRoomSimulation = built["sim"] as SkirmishRoomSimulation
	var log: Dictionary = built["log"] as Dictionary
	# Rebind slot 2 from peer 200 to 201.
	assert_true(sim.rebind_slot_peer(2, 201))
	assert_eq(sim.get_peer_for_slot(2), 201)
	assert_eq(sim.get_slot_for_peer(201), 2)
	assert_eq(sim.get_slot_for_peer(200), 0)
	assert_true(sim.rebind_slot_peer(2, 201), "idempotent rebind")
	assert_false(sim.rebind_slot_peer(2, 100), "peer already seated in slot 1")
	assert_false(sim.rebind_slot_peer(1, 201), "peer already seated in slot 2")
	assert_false(sim.rebind_slot_peer(1, 0))
	assert_false(sim.rebind_slot_peer(0, 202))
	assert_false(sim.rebind_slot_peer(9, 202))
	assert_false(sim.rebind_slot_peer(3, 202), "AI slot cannot be rebound")
	var unit2: int = _find_worker(sim.get_world(), 2)
	assert_true(sim.handle_command(2, {"request_id": 1, "action": "stop", "entity_ids": [unit2]}))
	# Feedback from slot 2 is now addressed to the rebound peer 201, never 200.
	sim.report_feedback(2, "rebound", false)
	assert_true(_feedback_messages(log, 201).has("rebound"))
	assert_false(_feedback_messages(log, 200).has("rebound"))
	# AI takeover of a regular human slot (slot 2): roster becomes AI, peer
	# mapping clears, further commands/rebinds are rejected.
	assert_true(sim.enable_ai_for_slot(2))
	assert_true(sim.is_ai_slot(2))
	assert_eq(sim.get_slot_for_peer(201), 0)
	assert_eq(sim.get_peer_for_slot(2), 0)
	assert_false(sim.rebind_slot_peer(2, 202))
	assert_true(sim.enable_ai_for_slot(2), "repeat takeover is a no-op success")
	assert_false(sim.handle_command(2, {"request_id": 2, "action": "stop", "entity_ids": [unit2]}))
	assert_false(sim.enable_ai_for_slot(4), "closed slot is not active")
	assert_false(sim.enable_ai_for_slot(0))
	assert_false(sim.enable_ai_for_slot(9))
	# Slot 1 (host) is protected in MatchRoster; takeover keeps a local AI.
	assert_true(sim.enable_ai_for_slot(1))
	assert_true(sim.is_ai_slot(1))
	assert_eq(sim.get_slot_for_peer(100), 0)
	assert_eq(sim.get_peer_for_slot(1), 0)
	assert_false(sim.rebind_slot_peer(1, 203))
	assert_false(sim.handle_command(1, {"request_id": 1, "action": "stop", "entity_ids": [_find_worker(sim.get_world(), 1)]}))
	# Advancing with takeover AI controllers stays stable; with every seat AI
	# there is no human viewer left, so no streamed frames are emitted.
	sim.advance(0.1)
	assert_eq((log["snapshots"] as Array).size(), 0)
	assert_false(sim.is_finished())


func test_finish_broadcasts_result_once_and_blocks_commands() -> void:
	var built: Dictionary = _make_sim()
	var sim: SkirmishRoomSimulation = built["sim"] as SkirmishRoomSimulation
	var log: Dictionary = built["log"] as Dictionary
	var world: SkirmishWorld = sim.get_world()
	sim.advance(0.05)
	assert_eq((log["snapshots"] as Array).size(), 1)
	world._end_match(1, &"conquest")
	assert_true(sim.is_finished())
	assert_eq(sim.get_winner_slot(), 1)
	assert_eq(sim.get_winner_team_id(), 1)
	var finished: Array = log["finished"] as Array
	assert_eq(finished.size(), 1, "result is broadcast exactly once")
	var result: Dictionary = finished[0] as Dictionary
	assert_eq(result["room"], ROOM_ID)
	assert_eq(result["winner"], 1)
	var final_snapshot: Dictionary = SkirmishSnapshot.parse(result["final"] as Dictionary)
	assert_false(final_snapshot.is_empty())
	assert_eq(final_snapshot["winner_player_id"], 1)
	assert_eq(final_snapshot["winner_team_id"], 1)
	assert_true(_event_types(log).has(&"match_ended"))
	# Repeated world/sim finish notifications are ignored.
	world._end_match(2, &"again")
	sim._on_world_match_ended(2)
	assert_eq((log["finished"] as Array).size(), 1)
	assert_eq(sim.get_winner_slot(), 1)
	# No further snapshots or commands after finish.
	var snapshot_count: int = (log["snapshots"] as Array).size()
	sim.advance(0.5)
	assert_eq((log["snapshots"] as Array).size(), snapshot_count)
	assert_false(sim.handle_command(2, {"request_id": 1, "action": "stop", "entity_ids": [_find_worker(world, 2)]}))
	assert_true(_feedback_messages(log, 200).has(SkirmishRoomSimulation.MATCH_OVER_FEEDBACK))
	var post: Dictionary = SkirmishSnapshot.parse(sim.capture_snapshot())
	assert_false(post.is_empty())
	assert_eq(post["winner_player_id"], 1)
	assert_eq(post["winner_team_id"], 1)


func _client_room_state(host_peer_id: int, state: StringName = &"waiting") -> Dictionary:
	var slots: Array = []
	for index: int in range(1, 9):
		var kind: String = "closed"
		var peer_id: int = 0
		var name: String = ""
		var team_id: int = 1
		if index == 1:
			kind = "human"
			peer_id = 1
			name = "Alice"
			team_id = 1
		elif index == 2:
			kind = "human"
			peer_id = 2
			name = "Bob"
			team_id = 2
		elif index <= 4:
			kind = "open"
		slots.append({
			"kind": kind, "peer_id": peer_id, "name": name, "nation_id": "",
			"team_id": team_id, "ready": false,
		})
	return {
		"room_id": ROOM_ID, "name": "Skirmish", "mode": &"skirmish", "max_players": 4,
		"state": state,
		"players": [
			{"peer_id": 1, "name": "Alice", "slot": 1, "ready": false, "connected": true, "is_ai": false},
			{"peer_id": 2, "name": "Bob", "slot": 2, "ready": false, "connected": true, "is_ai": false},
		],
		"owner_peer_id": host_peer_id, "host_peer_id": host_peer_id,
		"roster": {"size_id": "four", "seed": 7, "team_mode": "two_teams", "slots": slots},
	}


func _client_setup() -> Dictionary:
	var bridge := FakeSkirmishBridge.new()
	bridge.name = "Bridge"
	add_root_node(bridge)
	var client := SkirmishRoomClient.new()
	var log: Dictionary = {
		"room_changed": 0, "roster_changed": 0, "match_started": [], "snapshots": [],
		"events": [], "feedback": [], "finished": [], "pauses": [], "resumes": [],
		"resume_results": [], "takeovers": [],
	}
	client.room_changed.connect(func(_state: Dictionary) -> void: log["room_changed"] += 1)
	client.roster_changed.connect(func(_roster: Dictionary) -> void: log["roster_changed"] += 1)
	client.match_started.connect(func(state: Dictionary, slot: int) -> void: log["match_started"].append({"state": state, "slot": slot}))
	client.snapshot_accepted.connect(func(snapshot: Dictionary) -> void: log["snapshots"].append(snapshot))
	client.event_received.connect(func(event: Dictionary) -> void: log["events"].append(event))
	client.feedback_received.connect(func(message: String, is_error: bool) -> void: log["feedback"].append({"message": message, "is_error": is_error}))
	client.match_finished.connect(func(winner: int, team: int, snapshot: Dictionary) -> void: log["finished"].append({"winner": winner, "team": team, "snapshot": snapshot}))
	client.pause_changed.connect(func(paused: bool, pause_state: Dictionary) -> void: log["pauses"].append({"paused": paused, "state": pause_state}))
	client.resumed.connect(func(state: Dictionary) -> void: log["resumes"].append(state))
	client.resume_result.connect(func(ok: bool, code: StringName, message: String) -> void: log["resume_results"].append({"ok": ok, "code": code, "message": message}))
	client.local_ai_takeover.connect(func(slot: int, ai_name: String) -> void: log["takeovers"].append({"slot": slot, "name": ai_name}))
	client.configure(bridge)
	return {"bridge": bridge, "client": client, "log": log}


func test_room_client_lobby_settings_and_command_ids() -> void:
	var setup: Dictionary = _client_setup()
	var bridge: FakeSkirmishBridge = setup["bridge"] as FakeSkirmishBridge
	var client: SkirmishRoomClient = setup["client"] as SkirmishRoomClient
	var log: Dictionary = setup["log"] as Dictionary
	assert_true(client.is_configured())
	assert_eq(client.request_settings({}), ERR_INVALID_PARAMETER)
	assert_eq(client.request_settings({"map_size": "four", "seed": 9}), OK)
	assert_eq(bridge.sent_settings.size(), 1)
	assert_eq(bridge.sent_settings[0]["map_size"], "four")
	assert_eq(client.request_ready(true), OK)
	assert_eq(bridge.sent_ready, [true] as Array[bool])
	assert_eq(client.request_leave(), OK)
	assert_eq(bridge.sent_leave, 1)
	assert_false(client.is_in_match())
	assert_eq(client.request_move([501], Vector3.ZERO), 0)
	# Lobby state from the server drives the mirror.
	var waiting: Dictionary = _client_room_state(1, &"waiting")
	bridge.room_joined_received.emit(waiting, 1)
	assert_eq(client.get_local_slot(), 1)
	assert_eq(client.get_room_id(), ROOM_ID)
	assert_eq(client.get_local_peer_id(), 1)
	assert_true(client.is_host(), "offline tree peer id is 1 and matches host")
	assert_eq(client.get_roster()["seed"], 7)
	assert_true((log["room_changed"] as int) >= 1)
	assert_true((log["roster_changed"] as int) >= 1)
	var copied: Dictionary = client.get_room_state()
	copied["room_id"] = "mutated"
	assert_eq(client.get_room_id(), ROOM_ID, "getters return copies")
	var updated: Dictionary = _client_room_state(1, &"waiting").duplicate(true)
	updated["roster"]["seed"] = 11
	updated["host_peer_id"] = 2
	bridge.room_updated_received.emit(updated)
	assert_eq(client.get_roster()["seed"], 11)
	assert_false(client.is_host())
	bridge.match_starting_received.emit(_client_room_state(2, &"waiting"))
	bridge.match_started_received.emit(1, _client_room_state(2, &"in_match"))
	assert_true(client.is_in_match())
	assert_true(client.can_issue_commands())
	assert_eq((log["match_started"] as Array).size(), 1)
	assert_eq(client.get_next_request_id(), 1)
	# Commands get strictly monotonic request ids; invalid payloads consume
	# neither a request id nor a slot.
	assert_eq(client.request_move([501, 502], Vector3(1.0, 0.0, 2.0)), 1)
	assert_eq(client.get_next_request_id(), 2)
	assert_eq(client.send_action(&"bogus"), 0)
	assert_eq(client.get_next_request_id(), 2)
	assert_eq(client.request_move([], Vector3.ZERO), 0)
	assert_eq(client.get_next_request_id(), 2)
	assert_eq(client.request_stop([501]), 2)
	assert_eq(client.request_attack([501], 601), 3)
	assert_eq(client.request_gather([501], 701), 4)
	assert_eq(client.request_build([501], &"building.campfire", Vector3(2.0, 0.0, 2.0)), 5)
	assert_eq(client.request_train(801, &"unit.worker"), 6)
	assert_eq(client.request_research(&"tech.agriculture"), 7)
	assert_eq(client.request_advance_age(), 8)
	assert_eq(client.get_next_request_id(), 9)
	var sent: Array[Dictionary] = bridge.sent_commands
	assert_eq(sent.size(), 8)
	var expected_actions: Array[StringName] = [&"move", &"stop", &"attack", &"gather", &"build", &"train", &"research", &"advance_age"]
	for index: int in range(sent.size()):
		assert_eq(sent[index]["request_id"], index + 1)
		assert_eq(sent[index]["action"], expected_actions[index])
	assert_eq(sent[0]["destination"], Vector3(1.0, 0.0, 2.0))
	assert_eq(sent[4]["building_id"], &"building.campfire")
	assert_eq(sent[6]["tech_id"], &"tech.agriculture")
	# Unconfigured helpers return ERR_UNCONFIGURED and detach is idempotent.
	client.detach()
	client.detach()
	assert_false(client.is_configured())
	assert_eq(client.request_settings({"seed": 1}), ERR_UNCONFIGURED)
	assert_eq(client.request_ready(true), ERR_UNCONFIGURED)
	assert_eq(client.request_leave(), ERR_UNCONFIGURED)
	assert_eq(client.send_action(&"stop", {"entity_ids": [501]}), 0)
	bridge.room_left_received.emit(&"left")
	assert_eq(client.get_local_slot(), 1, "detached client ignores further signals")


func test_room_client_snapshots_events_pause_finish_and_resume() -> void:
	var setup: Dictionary = _client_setup()
	var bridge: FakeSkirmishBridge = setup["bridge"] as FakeSkirmishBridge
	var client: SkirmishRoomClient = setup["client"] as SkirmishRoomClient
	var log: Dictionary = setup["log"] as Dictionary
	var room_state: Dictionary = _client_room_state(2, &"in_match")
	bridge.room_joined_received.emit(room_state, 1)
	bridge.match_started_received.emit(1, room_state)
	assert_true(client.can_issue_commands())
	# Snapshot stream: reported room id, strict parse, strictly increasing seq.
	var snap1: Dictionary = _snapshot(1)
	bridge.snapshot_received.emit("other-room", snap1)
	bridge.snapshot_received.emit(ROOM_ID, {"kind": "skirmish", "seq": 1})
	assert_eq((log["snapshots"] as Array).size(), 0)
	bridge.snapshot_received.emit(ROOM_ID, snap1)
	assert_eq((log["snapshots"] as Array).size(), 1)
	assert_eq(client.get_last_snapshot_seq(), 1)
	assert_eq(client.get_last_snapshot_tick(), 1)
	assert_almost_eq(client.get_last_snapshot_elapsed(), 0.1)
	assert_eq(client.get_entity_count(), 1)
	assert_eq(client.get_entity_state(101)["def_id"], &"unit.worker")
	assert_true(client.get_entity_state(999).is_empty())
	assert_eq(int(client.get_player_state(1)["wood"]), 200)
	assert_true(client.get_player_state(2).is_empty())
	bridge.snapshot_received.emit(ROOM_ID, snap1)
	assert_eq((log["snapshots"] as Array).size(), 1, "duplicate seq ignored")
	var snap3: Dictionary = _snapshot(3, 0.3)
	bridge.snapshot_received.emit(ROOM_ID, snap3)
	assert_eq(client.get_last_snapshot_seq(), 3)
	var stale: Dictionary = _snapshot(2, 0.2)
	bridge.snapshot_received.emit(ROOM_ID, stale)
	assert_eq(client.get_last_snapshot_seq(), 3, "out-of-order seq ignored")
	var malformed: Dictionary = _snapshot(4, 0.4)
	(malformed["entities"] as Array)[0]["health"] = -1.0
	bridge.snapshot_received.emit(ROOM_ID, malformed)
	assert_eq(client.get_last_snapshot_seq(), 3, "malformed snapshot ignored")
	# Reliable event batches: sanitized, deduped by seq, queued for draining.
	var ev1: Dictionary = _event(1, &"unit_trained", {"entity_id": 501, "owner": 1, "def_id": &"unit.worker"})
	var ev2: Dictionary = _event(2, &"building_placed", {"entity_id": 601, "owner": 1, "def_id": &"building.campfire", "x": 1.0, "y": 0.0, "z": 2.0})
	var ev2_dup: Dictionary = _event(2, &"entity_removed", {"entity_id": 501})
	var ev3: Dictionary = _event(3, &"age_advance_started", {"owner": 1, "target_age_id": &"age.feudal"})
	bridge.skirmish_events_received.emit(["bad", {"seq": 0}, ev1, ev2, ev2_dup, ev3])
	assert_eq(client.get_queued_event_count(), 3)
	assert_eq((log["events"] as Array).size(), 3)
	assert_eq(client.take_events().size(), 3)
	assert_eq(client.get_queued_event_count(), 0)
	bridge.skirmish_events_received.emit([ev1, ev2])
	assert_eq(client.get_queued_event_count(), 0, "replayed event seqs are dropped")
	# Feedback.
	bridge.feedback_received.emit("Invalid command.", true)
	bridge.feedback_received.emit("Training Worker.", false)
	assert_eq(client.get_last_feedback()["message"], "Training Worker.")
	assert_eq(client.get_last_feedback()["is_error"], false)
	assert_eq(client.get_last_feedback()["count"], 2)
	# Pause blocks command sends until resumed.
	bridge.match_paused_received.emit({"paused": true, "players": [{"slot": 2, "name": "Bob", "remaining_ms": 5000}], "min_remaining_ms": 5000, "label": "Waiting for Bob"})
	assert_true(client.is_paused())
	assert_false(client.can_issue_commands())
	assert_eq(client.request_stop([501]), 0)
	assert_eq(client.get_next_request_id(), 1, "blocked local command keeps its id")
	assert_eq((log["pauses"] as Array).size(), 1)
	bridge.match_resumed_received.emit(room_state)
	assert_false(client.is_paused())
	assert_true(client.can_issue_commands())
	assert_eq((log["resumes"] as Array).size(), 1)
	assert_eq((log["pauses"] as Array).size(), 2)
	# AI takeover of the local slot blocks commands and records the AI name.
	bridge.player_replaced_by_ai_received.emit(2, "AI Bob")
	bridge.player_replaced_by_ai_received.emit(1, "AI Alice")
	assert_true(client.is_local_ai_taken_over())
	assert_eq(client.get_ai_takeover_name(), "AI Alice")
	assert_false(client.can_issue_commands())
	assert_eq(client.request_stop([501]), 0)
	assert_eq((log["takeovers"] as Array).size(), 2)
	# Match result: winner/team resolved from the final snapshot when valid.
	var final_snapshot: Dictionary = SkirmishSnapshot.build(
		9, 9, 12.5, {1: _player_entry(), 2: _player_entry()}, [_entity_entry(501)], 1, 1
	)
	bridge.match_ended_received.emit(1, final_snapshot)
	assert_true(client.is_match_over())
	assert_false(client.is_in_match())
	assert_eq(client.get_winner_player_id(), 1)
	assert_eq(client.get_winner_team_id(), 1)
	assert_false(client.get_final_snapshot().is_empty())
	assert_eq((log["finished"] as Array).size(), 1)
	var result: Dictionary = (log["finished"] as Array)[0] as Dictionary
	assert_eq(result["winner"], 1)
	assert_eq(result["team"], 1)
	assert_eq(client.request_stop([501]), 0)
	# Failed resume reports its error code; successful resume restores state.
	bridge.resume_session_result_received.emit(false, {}, 0, {}, &"reconnect_expired", "Reconnect window expired.")
	assert_eq((log["resume_results"] as Array).size(), 1)
	var failed: Dictionary = (log["resume_results"] as Array)[0] as Dictionary
	assert_eq(failed["ok"], false)
	assert_eq(failed["code"], &"reconnect_expired")
	assert_eq(client.get_local_slot(), 1)
	bridge.match_started_received.emit(2, room_state)
	var resume_snapshot: Dictionary = _snapshot(20, 1.0)
	bridge.resume_session_result_received.emit(true, room_state, 2, resume_snapshot, &"", "")
	assert_eq(client.get_local_slot(), 2)
	assert_true(client.is_in_match())
	assert_true(client.can_issue_commands())
	assert_eq(client.get_last_snapshot_seq(), 20)
	assert_eq(client.get_last_snapshot()["seq"], 20)
	var ok_result: Dictionary = (log["resume_results"] as Array)[1] as Dictionary
	assert_eq(ok_result["ok"], true)
	assert_eq(ok_result["code"], &"")
	# Leaving clears every mirror field.
	bridge.room_left_received.emit(&"left")
	assert_eq(client.get_room_id(), "")
	assert_eq(client.get_local_slot(), 0)
	assert_false(client.is_in_match())
	assert_true(client.get_room_state().is_empty())
	bridge.room_joined_received.emit(_client_room_state(1, &"waiting"), 2)
	bridge.room_closed_received.emit(&"closed")
	assert_eq(client.get_room_id(), "")
	bridge.room_joined_received.emit(_client_room_state(1, &"waiting"), 1)
	bridge.match_started_received.emit(1, _client_room_state(1, &"in_match"))
	bridge.match_ended_received.emit(0, {"kind": "skirmish"})
	assert_true(client.is_match_over())
	assert_eq(client.get_winner_player_id(), 0)
	assert_eq(client.get_winner_team_id(), 0)
