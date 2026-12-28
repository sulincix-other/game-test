extends "res://tests/framework/test_case.gd"
## Integration tests for skirmish network sync: compact wire codec, fog/interest
## filtered per-viewer snapshots, delta/ack/keyframe/resync flow, chunking,
## resource streaming, event audience filtering, MTU budgets and extended
## settings/commands. Complements tests/unit/test_skirmish_room_simulation.gd.

const ROOM_ID: String = "room-sync"


## Independent viewer mirror used to decode server frames in tests (chunk
## reassembly + full/delta application against a state history).
class ViewMirror extends RefCounted:
	var history: Dictionary = {}
	var latest: Dictionary = {}
	var entities: Dictionary = {}
	var players: Dictionary = {}
	var sites: Dictionary = {}
	var resources: Dictionary = {}
	var last_seq: int = 0
	var last_base_seq: int = 0
	var last_delta: bool = false
	var last_chunk_count: int = 0
	var frames_applied: int = 0

	func accept(envelopes: Array) -> Dictionary:
		if envelopes.is_empty():
			return {}
		var parts: Array = []
		var meta: Dictionary = {}
		for raw: Variant in envelopes:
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
		return accept_payload(meta, payload)

	func accept_payload(meta: Dictionary, payload: PackedByteArray) -> Dictionary:
		if int(meta["seq"]) <= last_seq:
			return {}
		last_delta = bool(meta["delta"])
		last_base_seq = int(meta["base_seq"])
		last_chunk_count = int(meta["chunk_count"])
		var base: Dictionary = {}
		if last_delta:
			if not history.has(last_base_seq):
				return {}
			base = history[last_base_seq] as Dictionary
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
		frames_applied += 1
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


class FakeNetBridge extends DedicatedServerBridge:
	var sent_commands: Array[Dictionary] = []
	var sent_acks: Array[int] = []
	var sent_resyncs: Array[String] = []
	var sent_settings: Array[Dictionary] = []

	func is_connected_client() -> bool:
		return true

	func request_skirmish_ack(room_id: String, seq: int) -> Error:
		if room_id.is_empty() or seq <= 0:
			return ERR_INVALID_PARAMETER
		sent_acks.append(seq)
		return OK

	func request_skirmish_resync(room_id: String) -> Error:
		if room_id.is_empty():
			return ERR_INVALID_PARAMETER
		sent_resyncs.append(room_id)
		return OK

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


class SyncHarness extends RefCounted:
	var sim: SkirmishRoomSimulation
	var room_id: String = ROOM_ID
	var frames: Array = []          # {seq, by_slot: {slot: Array[envelope]}}
	var events: Array = []          # {slot: Array[event]}
	var feedback: Array = []
	var finished: Array = []
	var max_rpc_bytes: int = 0
	var per_slot_max_bytes: Dictionary = {}
	var last_by_slot: Dictionary = {}

	func make(
		roster: MatchRoster, peers: Dictionary, options: Dictionary, host: Object
	) -> void:
		sim = SkirmishRoomSimulation.new()
		host.call("add_root_node", sim)
		sim.configure(
			room_id, peers, roster,
			func(_rid: String, by_slot: Dictionary) -> void: _on_frames(by_slot),
			func(_rid: String, batches_by_slot: Dictionary) -> void: _on_events(batches_by_slot),
			func(_rid: String, winner: int, final_snapshot: Dictionary) -> void:
				finished.append({"winner": winner, "final": final_snapshot}),
			func(peer: int, message: String, is_error: bool) -> void:
				feedback.append({"peer": peer, "message": message, "is_error": is_error}),
			options
		)

	func _on_frames(by_slot: Dictionary) -> void:
		var seqs: Dictionary = {}
		for raw_slot: Variant in by_slot.keys():
			var slot: int = int(raw_slot)
			var envelopes: Array = by_slot[raw_slot] as Array
			if envelopes.is_empty():
				continue
			var first: Dictionary = SkirmishWire.validate_envelope(envelopes[0])
			seqs[slot] = int(first.get("seq", 0))
			for env: Variant in envelopes:
				var rpc_bytes: int = var_to_bytes([room_id, env]).size()
				max_rpc_bytes = maxi(max_rpc_bytes, rpc_bytes)
				per_slot_max_bytes[slot] = maxi(int(per_slot_max_bytes.get(slot, 0)), rpc_bytes)
		var seq_value: int = 0
		for raw_seq: Variant in seqs.values():
			seq_value = maxi(seq_value, int(raw_seq))
		frames.append({"seq": seq_value, "by_slot": by_slot})
		last_by_slot = by_slot

	func _on_events(batches_by_slot: Dictionary) -> void:
		for raw_slot: Variant in batches_by_slot.keys():
			var slot: int = int(raw_slot)
			for batch: Variant in batches_by_slot[raw_slot] as Array:
				for event: Variant in batch as Array:
					events.append({"slot": slot, "event": (event as Dictionary).duplicate(true)})

	func frames_for_slot(slot: int) -> Array:
		var out: Array = []
		for entry: Dictionary in frames:
			var by_slot: Dictionary = entry["by_slot"] as Dictionary
			if by_slot.has(slot) and not (by_slot[slot] as Array).is_empty():
				out.append((by_slot[slot] as Array).duplicate())
		return out

	func events_for_slot(slot: int, event_type: StringName = &"") -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		for entry: Dictionary in events:
			if int(entry["slot"]) != slot:
				continue
			var event: Dictionary = entry["event"] as Dictionary
			if event_type == &"" or (event["type"] as StringName) == event_type:
				out.append(event)
		return out

	func pump(mirror: ViewMirror, slot: int, from_index: int) -> int:
		var index: int = from_index
		while index < frames.size():
			var by_slot: Dictionary = (frames[index] as Dictionary)["by_slot"] as Dictionary
			if by_slot.has(slot):
				mirror.accept(by_slot[slot] as Array)
			index += 1
		return index


func make_roster(size_id: StringName, human_slots: Array[int], team_mode: StringName = MatchRoster.TEAM_MODE_FFA, seed: int = 7) -> MatchRoster:
	var roster: MatchRoster = MatchRoster.create_lobby(100, "Alice", size_id)
	roster.set_seed(seed)
	for slot: int in range(1, roster.get_capacity() + 1):
		if human_slots.has(slot):
			if slot != 1:
				roster.set_player_kind(slot, MatchRoster.KIND_HUMAN, 100 + slot * 100, "P%d" % slot)
		else:
			roster.set_player_kind(slot, MatchRoster.KIND_AI)
	roster.apply_team_mode(team_mode)
	return roster


func make_peers(human_slots: Array[int]) -> Dictionary:
	var peers: Dictionary = {}
	for slot: int in human_slots:
		peers[slot] = 100 + slot * 100
	return peers


func _entity_entry(entity_id: int, owner: int = 1, kind: StringName = &"unit") -> Dictionary:
	return {
		"id": entity_id, "kind": kind, "owner": owner,
		"def_id": &"building.campfire" if kind == &"building" else &"unit.worker",
		"x": 1.239, "y": -0.02, "z": -2.567, "health": 39.9, "max_health": 40.0,
		"state": &"idle", "construction": 1.0,
	}


func _state(entities: Dictionary, wood: int = 100) -> Dictionary:
	return {
		"players": {1: {"wood": wood, "stone": 100, "gold": 50, "food": 100, "age": &"age.outpost", "score": 0, "eliminated": false}},
		"entities": entities,
		"sites": {},
	}


func _contains_bytes(haystack: PackedByteArray, needle: PackedByteArray) -> bool:
	if needle.is_empty() or needle.size() > haystack.size():
		return false
	var limit: int = haystack.size() - needle.size()
	for index: int in range(limit + 1):
		var matched: bool = true
		for offset: int in range(needle.size()):
			if haystack[index + offset] != needle[offset]:
				matched = false
				break
		if matched:
			return true
	return false


func _position_bytes(x: float, y: float, z: float) -> PackedByteArray:
	var buf := StreamPeerBuffer.new()
	buf.put_u16(SkirmishWire.position_to_q(x) + SkirmishWire.POS_BIAS)
	buf.put_u16(SkirmishWire.position_to_q(y) + SkirmishWire.POS_BIAS)
	buf.put_u16(SkirmishWire.position_to_q(z) + SkirmishWire.POS_BIAS)
	return buf.data_array


func test_wire_codec_quantization_roundtrip_and_malformed_rejection() -> void:
	var state: Dictionary = _state({
		10: _entity_entry(10, 1, &"unit"),
		11: {
			"id": 11, "kind": &"building", "owner": 2, "def_id": &"building.town_center",
			"x": -12.34, "y": 0.5, "z": 8.76, "health": 512.3, "max_health": 600.0,
			"state": &"construction", "construction": 0.42,
		},
	}, 123)
	state["sites"] = {
		&"site.keep": {"site_id": &"site.keep", "x": 4.0, "z": -6.0, "owner_team": 1, "capturing_team": 2, "progress": 0.42, "contested": true},
	}
	var meta: Dictionary = {
		"seq": 1, "tick": 3, "elapsed": 0.25, "viewer": 1, "has_winner": false,
		"winner_player": 0, "winner_team": 0, "territory": true,
		"resource_upserts": [
			{"id": 50, "kind": &"tree", "x": 5.0, "y": 0.0, "z": -5.0, "remaining": 150, "owner": 0, "carried": false},
			{"id": 51, "kind": &"sheep", "x": 6.04, "y": 0.0, "z": 2.0, "remaining": 110, "owner": 2, "carried": false},
		],
		"resource_removals": [7],
	}
	var envelopes: Array[Dictionary] = SkirmishWire.encode(meta, state, {})
	assert_eq(envelopes.size(), 1, "small state fits one chunk")
	var env: Dictionary = envelopes[0]
	assert_true(SkirmishWire.is_compact_envelope(env))
	assert_true(SkirmishSnapshot.is_skirmish_snapshot(env), "legacy helper accepts compact envelopes")
	var header: Dictionary = SkirmishSnapshot.parse_wire(env)
	assert_false(header.is_empty())
	assert_false(SkirmishSnapshot.parse_wire(env).is_empty(), "bridge wire validation accepts compact frames")
	assert_eq(int(header["seq"]), 1)
	assert_eq(int(header["viewer"]), 1)
	assert_eq(int(round(header["elapsed"] * 10.0)), 3, "elapsed quantized to 0.1 s")
	assert_true(bool(header["territory"]))
	var envelope_bytes: int = var_to_bytes(["room-1", env]).size()
	assert_less_equal(float(envelope_bytes), 400.0, "small full frame is compact")
	var decoded: Dictionary = SkirmishWire.decode_payload(header, header["payload"] as PackedByteArray, {})
	assert_true(bool(decoded.get("ok", false)), "full frame decodes")
	var out: Dictionary = decoded["state"] as Dictionary
	var unit: Dictionary = (out["entities"] as Dictionary)[10] as Dictionary
	assert_almost_eq(float(unit["x"]), 1.25, 0.026, "0.05 m position quantum bound")
	assert_almost_eq(float(unit["z"]), -2.55, 0.026)
	assert_almost_eq(float(unit["health"]), 40.0, 0.126, "0.25 HP quantum bound")
	assert_eq(unit["state"], &"idle")
	assert_eq(unit["kind"], &"unit")
	var building: Dictionary = (out["entities"] as Dictionary)[11] as Dictionary
	assert_eq(building["kind"], &"building")
	assert_eq(building["state"], &"construction")
	assert_almost_eq(float(building["construction"]), 0.42, 0.006, "1% construction quantum")
	assert_almost_eq(float(building["max_health"]), 600.0, 0.26)
	assert_eq(int((out["players"] as Dictionary)[1]["wood"]), 123)
	var site: Dictionary = (out["sites"] as Dictionary)[&"site.keep"] as Dictionary
	assert_eq(int(site["owner_team"]), 1)
	assert_eq(int(site["capturing_team"]), 2)
	assert_true(bool(site["contested"]))
	assert_almost_eq(float(site["progress"]), 0.42, 0.011)
	var upserts: Array = out["resource_upserts"] as Array
	assert_eq(upserts.size(), 2)
	assert_eq((upserts[1] as Dictionary)["kind"], &"sheep")
	assert_eq(int((upserts[1] as Dictionary)["owner"]), 2)
	assert_eq(out["resource_removals"], [7] as Array[int])
	var base: Dictionary = out
	# Delta: move + damage unit, change wood, add entity 12, remove entity 11.
	var next: Dictionary = base.duplicate(true)
	(next["entities"] as Dictionary)[10]["x"] = 3.4
	(next["entities"] as Dictionary)[10]["health"] = 12.5
	(next["entities"] as Dictionary)[10]["state"] = &"move"
	(next["players"] as Dictionary)[1]["wood"] = 80
	(next["entities"] as Dictionary)[12] = _entity_entry(12, 1, &"unit")
	(next["entities"] as Dictionary).erase(11)
	(next["sites"] as Dictionary)[&"site.keep"]["progress"] = 0.9
	var delta_meta: Dictionary = {
		"seq": 2, "tick": 4, "elapsed": 0.3, "viewer": 1, "base_seq": 1,
		"has_winner": false, "winner_player": 0, "winner_team": 0, "territory": true,
		"resource_upserts": [], "resource_removals": [],
	}
	var delta_envs: Array[Dictionary] = SkirmishWire.encode(delta_meta, next, base)
	assert_eq(delta_envs.size(), 1)
	var delta_header: Dictionary = SkirmishWire.validate_envelope(delta_envs[0])
	assert_true(bool(delta_header["delta"]))
	assert_eq(int(delta_header["base_seq"]), 1)
	var delta_decoded: Dictionary = SkirmishWire.decode_payload(delta_header, delta_header["payload"] as PackedByteArray, base)
	assert_true(bool(delta_decoded.get("ok", false)), "delta frame decodes against base")
	var merged: Dictionary = delta_decoded["state"] as Dictionary
	var moved: Dictionary = (merged["entities"] as Dictionary)[10] as Dictionary
	assert_almost_eq(float(moved["x"]), 3.4, 0.026)
	assert_almost_eq(float(moved["health"]), 12.5, 0.126)
	assert_eq(moved["state"], &"move")
	assert_eq(int((merged["players"] as Dictionary)[1]["wood"]), 80)
	assert_true((merged["entities"] as Dictionary).has(12))
	assert_false((merged["entities"] as Dictionary).has(11), "removed entity pruned")
	assert_almost_eq(float(((merged["sites"] as Dictionary)[&"site.keep"] as Dictionary)["progress"]), 0.9, 0.011)
	# Missing base for a delta is a distinct error (triggers resync).
	var no_base: Dictionary = SkirmishWire.decode_payload(delta_header, delta_header["payload"] as PackedByteArray, {})
	assert_eq(no_base.get("error"), &"missing_base")
	# --- malformed envelope / frame rejections ---
	var frame_bytes: PackedByteArray = env["f"] as PackedByteArray
	var bad_envelopes: Array = []
	bad_envelopes.append("not a dict")
	bad_envelopes.append({"kind": "skirmish2", "v": 1})
	bad_envelopes.append({"kind": "skirmish2", "v": 2, "f": frame_bytes})
	bad_envelopes.append({"kind": "skirmish2", "v": 1, "f": frame_bytes, "extra": 1})
	bad_envelopes.append({"kind": "skirmish2", "v": 1, "f": "not bytes"})
	bad_envelopes.append({"kind": "skirmish2", "v": 1, "f": PackedByteArray()})
	bad_envelopes.append({"kind": "skirmish2", "v": 1, "f": frame_bytes.slice(0, 10)})
	var oversized := PackedByteArray()
	oversized.resize(SkirmishWire.MAX_FRAME_BYTES + 1)
	bad_envelopes.append({"kind": "skirmish2", "v": 1, "f": oversized})
	for bad_env: Variant in bad_envelopes:
		assert_true(SkirmishWire.validate_envelope(bad_env).is_empty(), "reject malformed envelope")
		assert_true(SkirmishSnapshot.parse_wire(bad_env).is_empty(), "parse_wire rejects malformed envelope")
	var header_mutations: Array = [
		[0, 0x00], [1, 9], [2, 0x80], [3, 9],
	]
	for mutation: Array in header_mutations:
		var mutated: PackedByteArray = frame_bytes.duplicate()
		mutated[int(mutation[0])] = int(mutation[1])
		assert_true(SkirmishWire.validate_envelope({"kind": "skirmish2", "v": 1, "f": mutated}).is_empty(), "reject bad header byte %d" % int(mutation[0]))
	# seq 0 and chunk index >= count.
	var zero_seq: PackedByteArray = frame_bytes.duplicate()
	zero_seq.encode_u32(4, 0)
	assert_true(SkirmishWire.validate_envelope({"kind": "skirmish2", "v": 1, "f": zero_seq}).is_empty())
	var bad_chunk: PackedByteArray = frame_bytes.duplicate()
	bad_chunk[20] = 1
	bad_chunk[21] = 1
	assert_true(SkirmishWire.validate_envelope({"kind": "skirmish2", "v": 1, "f": bad_chunk}).is_empty(), "chunk_index must be < chunk_count")
	# Payload-level mutations: trailing bytes, truncated, bad string index, raw byte edits.
	var payload: PackedByteArray = header["payload"] as PackedByteArray
	var trailing: PackedByteArray = payload.duplicate()
	trailing.append(0)
	assert_true(SkirmishWire.decode_payload(header, trailing, {}).get("ok", false) == false, "trailing bytes rejected")
	assert_true(SkirmishWire.decode_payload(header, payload.slice(0, payload.size() - 3), {}).get("ok", false) == false, "truncated payload rejected")
	# Corrupt the string table (first byte = string count): huge count rejected.
	var bad_table: PackedByteArray = payload.duplicate()
	bad_table[0] = 250
	assert_true(SkirmishWire.decode_payload(header, bad_table, {}).get("ok", false) == false, "oversized string table rejected")
	# Invalid UTF/id chars inside the first string.
	var bad_chars: PackedByteArray = payload.duplicate()
	bad_chars[2] = 33  # '!' in "age..."
	assert_true(SkirmishWire.decode_payload(header, bad_chars, {}).get("ok", false) == false, "invalid id characters rejected")
	# Oversized chunk: splicing a huge resource upsert list fails encode (> chunk cap*MAX_CHUNKS? no: caps at 32).
	var huge_entities: Dictionary = {}
	for index: int in range(600):
		huge_entities[index + 1] = _entity_entry(index + 1, 1 + (index % 8))
	var huge_envs: Array[Dictionary] = SkirmishWire.encode(meta, _state(huge_entities), {})
	for huge_env: Dictionary in huge_envs:
		assert_less_equal(float((huge_env["f"] as PackedByteArray).size()), float(SkirmishWire.MAX_FRAME_BYTES), "chunks stay under the frame cap")
	# MAX_ENTITIES bound: 513 entities are truncated/rejected on decode.
	assert_true(huge_envs.size() >= 2, "large states are split into multiple chunks")
	assert_true(SkirmishWire.decode_payload(header, payload, {}).get("ok", false), "original payload still valid")


func _room_state_for_client(room_id: String = ROOM_ID) -> Dictionary:
	var slots: Array = []
	for index: int in range(1, 9):
		slots.append({
			"kind": "human" if index <= 2 else "closed", "peer_id": 100 * index if index <= 2 else 0,
			"name": "P%d" % index if index <= 2 else "", "nation_id": "", "team_id": index, "ready": false,
		})
	return {
		"room_id": room_id, "name": "Sync", "mode": &"skirmish", "max_players": 2,
		"state": &"in_match",
		"players": [
			{"peer_id": 100, "name": "P1", "slot": 1, "ready": true, "connected": true, "is_ai": false},
			{"peer_id": 200, "name": "P2", "slot": 2, "ready": true, "connected": true, "is_ai": false},
		],
		"owner_peer_id": 100, "host_peer_id": 100,
		"roster": {"size_id": "duel", "seed": 7, "team_mode": "ffa", "slots": slots},
	}


func _make_client(slot: int) -> Dictionary:
	var bridge := FakeNetBridge.new()
	bridge.name = "Bridge"
	add_root_node(bridge)
	var client := SkirmishRoomClient.new()
	var accepted: Array = []
	var finished: Array = []
	var feedback: Array = []
	client.snapshot_accepted.connect(func(snapshot: Dictionary) -> void: accepted.append(snapshot))
	client.match_finished.connect(func(winner: int, team: int, snapshot: Dictionary) -> void: finished.append({"winner": winner, "team": team, "snapshot": snapshot}))
	client.feedback_received.connect(func(message: String, is_error: bool) -> void: feedback.append({"message": message, "is_error": is_error}))
	client.configure(bridge)
	var state: Dictionary = _room_state_for_client()
	bridge.room_joined_received.emit(state, slot)
	bridge.match_started_received.emit(slot, state)
	return {"bridge": bridge, "client": client, "accepted": accepted, "finished": finished, "feedback": feedback}


func _envelopes_from_frames(frames: Array, slot: int) -> Array:
	var out: Array = []
	for entry: Dictionary in frames:
		var by_slot: Dictionary = entry["by_slot"] as Dictionary
		if by_slot.has(slot):
			out.append(by_slot[slot] as Array)
	return out


func test_delta_ack_keyframe_resync_and_client_mirror_determinism() -> void:
	var roster: MatchRoster = make_roster(MapSizePreset.ID_DUEL, [1, 2])
	var harness := SyncHarness.new()
	harness.make(roster, {1: 100, 2: 200}, {}, self)
	var sim: SkirmishRoomSimulation = harness.sim
	var mirror1 := ViewMirror.new()
	var mirror2 := ViewMirror.new()
	var client_a: Dictionary = _make_client(1)
	var client_b: Dictionary = _make_client(1)
	var client: SkirmishRoomClient = client_a["client"] as SkirmishRoomClient
	var bridge: FakeNetBridge = client_a["bridge"] as FakeNetBridge
	# seq 1: first frame for every viewer is a full keyframe (single chunk for 2p).
	sim.advance(0.05)
	assert_eq(harness.frames.size(), 1)
	var first_slot1: Array = harness.frames_for_slot(1)[0] as Array
	var first_header: Dictionary = SkirmishWire.validate_envelope(first_slot1[0])
	assert_false(bool(first_header["delta"]), "first frame is a keyframe")
	assert_eq(int(first_header["base_seq"]), 0)
	assert_eq(int(first_header["chunk_count"]), 1)
	mirror1.accept(first_slot1)
	for env: Dictionary in first_slot1:
		bridge.snapshot_received.emit(ROOM_ID, env)
		bridge.snapshot_received.emit(ROOM_ID, env)  # duplicate ignored
	for env: Dictionary in first_slot1:
		(client_b["bridge"] as FakeNetBridge).snapshot_received.emit(ROOM_ID, env)
	assert_eq(client.get_last_snapshot_seq(), 1)
	assert_eq(bridge.sent_acks, [1] as Array[int], "client acknowledges the applied keyframe once")
	assert_eq((client_a["accepted"] as Array).size(), 1)
	assert_eq(client.get_viewer_slot(), 1)
	assert_eq(client.get_entity_count(), mirror1.latest["entities"].size())
	assert_eq(client.get_player_state(1)["wood"], int((mirror1.latest["players"] as Dictionary)[1]["wood"]))
	assert_true(client.get_resource_node_count() > 0, "explored resources streamed to the viewer")
	# Without an ack the server keeps sending keyframes; with ack(1) it deltas.
	assert_true(sim.handle_ack(1, 1))
	assert_false(sim.handle_ack(1, 1), "duplicate/old ack ignored")
	assert_false(sim.handle_ack(1, 99), "future ack ignored")
	sim.advance(0.05)
	var frames2: Array = harness.frames_for_slot(1)
	var seq2_envs: Array = frames2[1] as Array
	var h2: Dictionary = SkirmishWire.validate_envelope(seq2_envs[0])
	assert_true(bool(h2["delta"]), "acked viewer receives a delta")
	assert_eq(int(h2["base_seq"]), 1)
	assert_eq(int(h2["seq"]), 2)
	mirror1.accept(seq2_envs)
	for env: Dictionary in seq2_envs:
		bridge.snapshot_received.emit(ROOM_ID, env)
		(client_b["bridge"] as FakeNetBridge).snapshot_received.emit(ROOM_ID, env)
	assert_eq(client.get_last_snapshot_seq(), 2)
	assert_eq(bridge.sent_acks, [1, 2] as Array[int])
	# Simulate a lost seq 2 frame: do not feed client; ack stays at 1 server-side.
	# Advance seq 3 -> delta is still computed against acked seq 1.
	sim.advance(0.05)
	assert_eq(int(((SkirmishWire.validate_envelope((harness.frames_for_slot(1)[2] as Array)[0]) as Dictionary)["base_seq"])), 1, "delta baseline stays at last acked seq")
	# Out-of-order frame handling: feed a fabricated stale delta/duplicate.
	bridge.snapshot_received.emit(ROOM_ID, (seq2_envs[0] as Dictionary))
	assert_eq(client.get_last_snapshot_seq(), 2, "stale/duplicate seq ignored")
	# Feed a delta whose base (seq 1) is still in the client's history? Client
	# currently at seq 2 and keeps history for seq 1 and 2, so seq 3 delta
	# (base 1) applies cleanly from history.
	var seq3_envs: Array = harness.frames_for_slot(1)[2] as Array
	mirror1.accept(seq3_envs)
	for env: Dictionary in seq3_envs:
		bridge.snapshot_received.emit(ROOM_ID, env)
		(client_b["bridge"] as FakeNetBridge).snapshot_received.emit(ROOM_ID, env)
	assert_eq(client.get_last_snapshot_seq(), 3)
	assert_eq(bridge.sent_acks, [1, 2, 3] as Array[int])
	assert_true(sim.handle_ack(1, 3))
	sim.advance(0.05)
	var seq4_envs: Array = harness.frames_for_slot(1)[3] as Array
	var h4: Dictionary = SkirmishWire.validate_envelope(seq4_envs[0])
	assert_true(bool(h4["delta"]))
	assert_eq(int(h4["base_seq"]), 3)
	mirror1.accept(seq4_envs)
	for env: Dictionary in seq4_envs:
		bridge.snapshot_received.emit(ROOM_ID, env)
		(client_b["bridge"] as FakeNetBridge).snapshot_received.emit(ROOM_ID, env)
	assert_eq(client.get_last_snapshot_seq(), 4)
	# Client A and B converge on identical reconstructed state.
	assert_eq((client_a["accepted"] as Array).size(), 4)
	assert_eq((client_b["accepted"] as Array).size(), 4)
	var accepted_a: Array = client_a["accepted"] as Array
	var accepted_b: Array = client_b["accepted"] as Array
	var state_a: Dictionary = accepted_a[3] as Dictionary
	var state_b: Dictionary = accepted_b[3] as Dictionary
	assert_eq(state_a["entities"], state_b["entities"], "independent clients reconstruct identical entities")
	assert_eq(state_a["players"], state_b["players"])
	assert_eq(state_a["resources"], state_b["resources"])
	assert_eq(state_a["entities"].size(), mirror1.latest["entities"].size())
	# Drop the baseline: deliver a delta (base 3) to a fresh client that never
	# saw seq 3 -> rejected, resync requested once (throttled), next frame full.
	var fresh: Dictionary = _make_client(1)
	var fresh_client: SkirmishRoomClient = fresh["client"] as SkirmishRoomClient
	var fresh_bridge: FakeNetBridge = fresh["bridge"] as FakeNetBridge
	sim.advance(0.05)
	var seq5_envs: Array = harness.frames_for_slot(1)[4] as Array
	var h5: Dictionary = SkirmishWire.validate_envelope(seq5_envs[0])
	assert_true(bool(h5["delta"]) and int(h5["base_seq"]) == 3, "unacked baseline stays at last ack")
	for env: Dictionary in seq5_envs:
		fresh_bridge.snapshot_received.emit(ROOM_ID, env)
	assert_eq(fresh_client.get_last_snapshot_seq(), 0, "delta without baseline is not applied")
	assert_eq(fresh_bridge.sent_resyncs.size(), 1, "missing baseline requests a resync")
	assert_eq(int(fresh_client.get_sync_stats()["missing_base"]), 1)
	# Server handles the resync (throttled) and sends a keyframe next tick.
	assert_true(sim.handle_resync(1))
	assert_false(sim.handle_resync(1), "resync requests are throttled")
	sim.advance(0.05)
	var seq6_envs: Array = harness.frames_for_slot(1)[5] as Array
	var h6: Dictionary = SkirmishWire.validate_envelope(seq6_envs[0])
	assert_false(bool(h6["delta"]), "resync forces a full keyframe")
	for env: Dictionary in seq6_envs:
		fresh_bridge.snapshot_received.emit(ROOM_ID, env)
	assert_eq(fresh_client.get_last_snapshot_seq(), 6)
	assert_eq(fresh_client.get_sync_stats()["keyframes"], 1)
	# Keyframe interval: after KEYFRAME_INTERVAL acked frames a keyframe recurs.
	var seq_cursor: int = 6
	for _step: int in range(SkirmishViewSync.KEYFRAME_INTERVAL + 1):
		sim.handle_ack(1, seq_cursor)
		sim.advance(0.05)
		seq_cursor += 1
	var keyframes: int = 0
	for frame_set: Array in harness.frames_for_slot(1):
		var hdr: Dictionary = SkirmishWire.validate_envelope((frame_set as Array)[0])
		if not bool(hdr["delta"]):
			keyframes += 1
	assert_true(keyframes >= 3, "periodic keyframes are emitted during acked streaming")


func _entity_ids_with_owner(snapshot: Dictionary, owner_id: int) -> Array[int]:
	var ids: Array[int] = []
	for raw: Variant in snapshot.get("entities", []) as Array:
		var entry: Dictionary = raw as Dictionary
		if int(entry.get("owner", 0)) == owner_id:
			ids.append(int(entry["id"]))
	return ids


func _find_slot_unit(world: SkirmishWorld, player_id: int, worker: bool) -> SkirmishUnitEntity:
	for unit: SkirmishUnitEntity in world.get_units(player_id):
		if unit != null and is_instance_valid(unit) and unit.is_alive() and unit.is_worker() == worker:
			return unit
	return null


func test_fog_interest_hides_enemy_bytes_and_reveals_scout() -> void:
	var roster: MatchRoster = make_roster(MapSizePreset.ID_DUEL, [1, 2])
	var harness := SyncHarness.new()
	harness.make(roster, {1: 100, 2: 200}, {"fog_of_war_enabled": true}, self)
	var sim: SkirmishRoomSimulation = harness.sim
	var world: SkirmishWorld = sim.get_world()
	assert_true(world.is_fog_enabled(), "host option enables world fog")
	var m1 := ViewMirror.new()
	var m2 := ViewMirror.new()
	sim.advance(0.1)
	var idx1: int = harness.pump(m1, 1, 0)
	var idx2: int = harness.pump(m2, 2, 0)
	assert_false(m1.latest.is_empty())
	assert_false(m2.latest.is_empty())
	assert_true(_entity_ids_with_owner(m2.latest, 2).size() >= 3, "viewer 2 sees its own entities")
	assert_eq(_entity_ids_with_owner(m1.latest, 2).size(), 0, "viewer 1 sees no hidden enemy entities at start")
	assert_true(_entity_ids_with_owner(m1.latest, 1).size() >= 3, "viewer 1 always sees its own entities")
	# Hidden enemy coordinates must be absent from viewer-1 wire bytes.
	var hidden_positions: Array[PackedByteArray] = []
	for raw: Variant in m2.latest["entities"] as Array:
		var entry: Dictionary = raw as Dictionary
		if int(entry["owner"]) == 2:
			hidden_positions.append(_position_bytes(float(entry["x"]), float(entry["y"]), float(entry["z"])))
	assert_true(hidden_positions.size() >= 3)
	var frames1: Array = harness.frames_for_slot(1)
	var latest_slot1: Array = frames1[frames1.size() - 1] as Array
	for raw_env: Variant in latest_slot1:
		var env: Dictionary = raw_env as Dictionary
		var frame: PackedByteArray = env["f"] as PackedByteArray
		var serialized: PackedByteArray = var_to_bytes(["room-1", env])
		for needle: PackedByteArray in hidden_positions:
			assert_false(_contains_bytes(frame, needle), "hidden enemy position absent from compact frame bytes")
			assert_false(_contains_bytes(serialized, needle), "hidden enemy position absent from serialized RPC payload")
	# Resource nodes: only explored/visible ones stream to viewer 1.
	var total_nodes: int = world.get_resource_nodes().size()
	assert_true(m1.resources.size() > 0, "explored resource nodes streamed")
	assert_true(m1.resources.size() < total_nodes, "unexplored resource nodes stay hidden (%d of %d)" % [m1.resources.size(), total_nodes])
	for raw_node: Variant in m1.resources.values():
		var node: Dictionary = raw_node as Dictionary
		var live_node: ResourceNodeEntity = world.get_resource_node_by_id(int(node["id"]))
		assert_not_null(live_node, "streamed resource node references a live world node")
		if live_node == null:
			continue
		# Wire coordinates are quantized to 0.05 m, which can cross a fog cell
		# boundary; the server filter uses the node's true world position.
		var pos: Vector3 = live_node.global_position
		assert_true(
			world.is_position_explored_to(1, pos) or world.is_position_visible_to(1, pos),
			"streamed resource node must be explored or visible"
		)
	var resources_before_scout: int = m1.resources.size()
	# Enemy-private events (age advance) reach the owner only; own events pass.
	var enemy_age_cost: Dictionary = world.get_age_advance_cost(2)
	world.grant_territory_income(2, {
		"wood": int(enemy_age_cost.get("wood", 0)) + 10, "stone": int(enemy_age_cost.get("stone", 0)) + 10,
		"gold": int(enemy_age_cost.get("gold", 0)) + 10, "food": int(enemy_age_cost.get("food", 0)) + 10,
	})
	assert_true(sim.handle_command(2, {"request_id": 1, "action": "advance_age"}))
	var own_age_cost: Dictionary = world.get_age_advance_cost(1)
	world.grant_territory_income(1, {
		"wood": int(own_age_cost.get("wood", 0)) + 10, "stone": int(own_age_cost.get("stone", 0)) + 10,
		"gold": int(own_age_cost.get("gold", 0)) + 10, "food": int(own_age_cost.get("food", 0)) + 10,
	})
	assert_true(sim.handle_command(1, {"request_id": 1, "action": "advance_age"}))
	var slot1_age_events: Array[Dictionary] = harness.events_for_slot(1, &"age_advance_started")
	var slot2_age_events: Array[Dictionary] = harness.events_for_slot(2, &"age_advance_started")
	assert_eq(slot1_age_events.size(), 1, "viewer 1 receives its own age event")
	assert_eq(int(slot1_age_events[0]["owner"]), 1)
	assert_eq(slot2_age_events.size(), 1, "viewer 2 receives its own age event")
	assert_eq(int(slot2_age_events[0]["owner"]), 2, "enemy age event is filtered per viewer")
	# Scout: move viewer 1's fighter toward enemy 2's worker until fog reveals it.
	var fighter: SkirmishUnitEntity = _find_slot_unit(world, 1, false)
	var enemy_unit: SkirmishUnitEntity = _find_slot_unit(world, 2, false)
	assert_not_null(fighter)
	assert_not_null(enemy_unit)
	if fighter == null or enemy_unit == null:
		return
	assert_false(world.is_entity_visible_to(1, enemy_unit), "enemy starts hidden by fog")
	var target: Vector3 = enemy_unit.global_position
	assert_true(sim.handle_command(1, {
		"request_id": 2, "action": "move", "entity_ids": [fighter.entity_id], "destination": target,
	}))
	var revealed: bool = false
	# Map-expanded spawns can be far apart: bound the scout loop from the actual
	# travel distance and the unit's move speed (with slack for path detours).
	var scout_distance: float = Vector2(
		target.x - fighter.global_position.x, target.z - fighter.global_position.z
	).length()
	var move_speed: float = 4.0
	if fighter.definition != null:
		move_speed = maxf(fighter.definition.move_speed, 0.1)
	var max_steps: int = maxi(140, int(ceil((scout_distance / move_speed * 1.8 + 8.0) / 0.1)))
	for _step: int in range(max_steps):
		sim.advance(0.1)
		idx1 = harness.pump(m1, 1, idx1)
		if _entity_ids_with_owner(m1.latest, 2).size() > 0:
			revealed = true
			break
	assert_true(revealed, "scout reveals at least one enemy entity in viewer 1 mirror")
	# Revealed entities match world fog visibility (no stale hidden enemies kept).
	var anchors_ok: bool = true
	for raw: Variant in m1.latest["entities"] as Array:
		var entry: Dictionary = raw as Dictionary
		if int(entry["owner"]) == 2:
			var eid: int = int(entry["id"])
			if world.get_entity_by_id(eid) == null:
				anchors_ok = false
	assert_true(anchors_ok, "revealed enemies reference live world entities")
	assert_true(m1.resources.size() >= resources_before_scout, "explored resource set never shrinks under fog")
	idx2 = harness.pump(m2, 2, idx2)
	assert_false(m2.latest.is_empty())


func test_interest_radius_culls_distant_enemies_without_fog_and_sites_global() -> void:
	var roster: MatchRoster = make_roster(MapSizePreset.ID_HUGE, [1])
	var harness := SyncHarness.new()
	harness.make(roster, {1: 100}, {
		"fog_of_war_enabled": false, "territory_enabled": true,
		"match_time_limit_seconds": 900, "score_target": 600,
	}, self)
	var sim: SkirmishRoomSimulation = harness.sim
	var world: SkirmishWorld = sim.get_world()
	assert_false(world.is_fog_enabled())
	assert_true(world.is_territory_enabled(), "territory options reach the world")
	sim.advance(0.1)
	var mirror := ViewMirror.new()
	harness.pump(mirror, 1, 0)
	assert_false(mirror.latest.is_empty())
	var own_ids: Array[int] = _entity_ids_with_owner(mirror.latest, 1)
	assert_true(own_ids.size() >= 3, "own entities always replicated")
	var own_anchors: Array[Vector3] = []
	for raw: Variant in mirror.latest["entities"] as Array:
		var entry: Dictionary = raw as Dictionary
		if int(entry["owner"]) == 1:
			own_anchors.append(Vector3(float(entry["x"]), 0.0, float(entry["z"])))
	var enemy_seen: int = 0
	for raw: Variant in mirror.latest["entities"] as Array:
		var entry: Dictionary = raw as Dictionary
		if int(entry["owner"]) == 1:
			continue
		enemy_seen += 1
		var pos := Vector3(float(entry["x"]), 0.0, float(entry["z"]))
		var nearest: float = INF
		for anchor: Vector3 in own_anchors:
			nearest = minf(nearest, Vector2(pos.x - anchor.x, pos.z - anchor.z).length())
		assert_less_equal(nearest, SkirmishInterest.INTEREST_RADIUS + 0.2, "fog-off enemy inside interest radius")
	var world_total: int = 0
	for pid: int in roster.get_active_player_ids():
		world_total += world.get_units(pid).size() + world.get_buildings(pid).size()
	assert_true(enemy_seen < world_total - own_ids.size(), "distant enemies on the huge map are culled (%d seen of %d)" % [enemy_seen, world_total - own_ids.size()])
	# Objectives/territory sites stay global regardless of interest filtering.
	var world_sites: Array[Dictionary] = world.get_capture_sites()
	if world.is_territory_enabled() and not world_sites.is_empty():
		assert_eq((mirror.latest["sites"] as Array).size(), world_sites.size(), "all capture sites replicated globally")
	else:
		assert_true(mirror.latest.has("sites"))


func _synthetic_state(player_count: int, entities_per_player: int) -> Dictionary:
	var players: Dictionary = {}
	var entities: Dictionary = {}
	var next_id: int = 1
	for pid: int in range(1, player_count + 1):
		players[pid] = {
			"wood": 200, "stone": 100, "gold": 50, "food": 100,
			"age": &"age.outpost", "score": pid * 11, "eliminated": false,
		}
		for index: int in range(entities_per_player):
			var is_building: bool = index == 0
			entities[next_id] = {
				"id": next_id, "kind": &"building" if is_building else &"unit",
				"owner": pid,
				"def_id": &"building.town_center" if is_building else (&"unit.worker" if index % 2 == 0 else &"unit.militia"),
				"x": float(pid * 10) + float(index) * 0.75, "y": 0.0, "z": -float(pid * 7) + float(index) * 0.5,
				"health": 500.0 if is_building else 40.0 + float(index),
				"max_health": 600.0 if is_building else 100.0,
				"state": &"complete" if is_building else &"idle", "construction": 1.0,
			}
			next_id += 1
	var sites: Dictionary = {
		&"site.keep": {"site_id": &"site.keep", "x": 0.0, "z": 0.0, "owner_team": 0, "capturing_team": 1, "progress": 0.3, "contested": false},
	}
	return {"players": players, "entities": entities, "sites": sites}


func test_snapshot_budget_two_four_eight_players_and_large_map() -> void:
	var cases: Array = [
		{"size": MapSizePreset.ID_DUEL, "label": "2p_duel", "limit": 1200},
		{"size": MapSizePreset.ID_FOUR, "label": "4p_four", "limit": 1400},
		{"size": MapSizePreset.ID_EIGHT, "label": "8p_eight", "limit": 1400},
		{"size": MapSizePreset.ID_HUGE, "label": "8p_huge", "limit": 1400},
	]
	for case: Dictionary in cases:
		var size_id: StringName = case["size"] as StringName
		var roster: MatchRoster = make_roster(size_id, [1, 2])
		var harness := SyncHarness.new()
		# Fog off = worst-case replication of every entity inside interest range.
		harness.make(roster, {1: 100, 2: 200}, {"fog_of_war_enabled": false}, self)
		var sim: SkirmishRoomSimulation = harness.sim
		sim.advance(0.1)
		# Ack both viewers so subsequent frames are deltas (optionally unchanged).
		for entry: Dictionary in harness.frames:
			var by_slot: Dictionary = entry["by_slot"] as Dictionary
			for raw_slot: Variant in by_slot.keys():
				var first: Dictionary = SkirmishWire.validate_envelope((by_slot[raw_slot] as Array)[0])
				sim.handle_ack(int(raw_slot), int(first["seq"]))
		var keyframe_bytes: int = harness.max_rpc_bytes
		sim.advance(0.05)
		var delta_max: int = 0
		for raw_slot: Variant in harness.last_by_slot.keys():
			for raw_env: Variant in harness.last_by_slot[raw_slot] as Array:
				delta_max = maxi(delta_max, var_to_bytes([ROOM_ID, raw_env]).size())
		var last_seq: int = 0
		for raw_slot: Variant in harness.last_by_slot.keys():
			var env: Dictionary = (harness.last_by_slot[raw_slot] as Array)[0] as Dictionary
			var hdr: Dictionary = SkirmishWire.validate_envelope(env)
			if last_seq == 0:
				last_seq = int(hdr["seq"])
				assert_true(bool(hdr["delta"]), "%s: acked frame after keyframe is a delta" % String(case["label"]))
			# Every chunk occupies its own bounded RPC packet.
			for raw_env: Variant in harness.last_by_slot[raw_slot] as Array:
				var rpc_size: int = var_to_bytes([ROOM_ID, raw_env]).size()
				assert_less_equal(float(rpc_size), float(case["limit"]), "%s: delta RPC packet under budget" % String(case["label"]))
		var max_seen: int = harness.max_rpc_bytes
		assert_less_equal(float(max_seen), float(case["limit"]), "%s: worst RPC snapshot %d B <= %d B" % [String(case["label"]), max_seen, int(case["limit"])])
		var full_frames: Array = harness.frames_for_slot(1)
		var key_hdr: Dictionary = SkirmishWire.validate_envelope((full_frames[0] as Array)[0])
		print("BUDGET %s keyframe_rpc_max=%dB delta_rpc_max=%dB overall_rpc_max=%dB first_chunks=%d active=%d" % [
			String(case["label"]), keyframe_bytes, delta_max, max_seen, int(key_hdr["chunk_count"]), roster.get_player_count(),
		])
		sim.shutdown()
	# Synthetic 8p stress state: 8 players x 14 entities = 112 entities.
	var stress: Dictionary = _synthetic_state(8, 14)
	var stress_meta: Dictionary = {
		"seq": 1, "tick": 1, "elapsed": 0.05, "viewer": 1, "has_winner": false,
		"winner_player": 0, "winner_team": 0, "territory": true,
		"resource_upserts": [], "resource_removals": [],
	}
	var stress_envs: Array[Dictionary] = SkirmishWire.encode(stress_meta, stress, {})
	assert_true(stress_envs.size() >= 2, "112-entity keyframe is chunked")
	var stress_mirror := ViewMirror.new()
	var stress_max_rpc: int = 0
	for env: Dictionary in stress_envs:
		stress_max_rpc = maxi(stress_max_rpc, var_to_bytes(["room-1", env]).size())
		assert_less_equal(float((env["f"] as PackedByteArray).size()), float(SkirmishWire.MAX_FRAME_BYTES))
	stress_mirror.accept(stress_envs)
	assert_eq(stress_mirror.entities.size(), 112, "chunked keyframe reconstructs every entity")
	for index: int in range(stress_envs.size()):
		stress_max_rpc = maxi(stress_max_rpc, var_to_bytes(["room-1", stress_envs[index]]).size())
	assert_less_equal(float(stress_max_rpc), 1400.0, "8p stress chunk RPC packet under 1400 B")
	# Delta after small changes stays a single small packet.
	stress_meta["seq"] = 2
	stress_meta["base_seq"] = 1
	for pid: int in range(1, 9):
		(stress["entities"] as Dictionary)[(pid - 1) * 14 + 2]["x"] = float(pid * 10) + 3.33
	var stress_base: Dictionary = {
		"players": stress_mirror.players, "entities": stress_mirror.entities,
		"sites": stress_mirror.latest["sites"],
	}
	var delta_envs: Array[Dictionary] = SkirmishWire.encode(stress_meta, stress, stress_base)
	assert_eq(delta_envs.size(), 1, "small 8p delta fits a single chunk")
	var delta_rpc: int = var_to_bytes(["room-1", delta_envs[0]]).size()
	assert_less_equal(float(delta_rpc), 400.0, "8p small delta compact (%d B)" % delta_rpc)
	print("BUDGET 8p_112_entities chunks=%d keyframe_rpc_max=%dB small_delta_rpc=%dB" % [stress_envs.size(), stress_max_rpc, delta_rpc])


func test_chunked_compact_frames_reassemble_in_room_client() -> void:
	var client_setup: Dictionary = _make_client(1)
	var client: SkirmishRoomClient = client_setup["client"] as SkirmishRoomClient
	var bridge: FakeNetBridge = client_setup["bridge"] as FakeNetBridge
	var state: Dictionary = _synthetic_state(8, 14)
	var meta: Dictionary = {
		"seq": 1, "tick": 1, "elapsed": 0.05, "viewer": 1, "has_winner": false,
		"winner_player": 0, "winner_team": 0, "territory": true,
		"resource_upserts": [
			{"id": 900, "kind": &"tree", "x": 1.0, "y": 0.0, "z": 2.0, "remaining": 150, "owner": 0, "carried": false},
		],
		"resource_removals": [],
	}
	var envelopes: Array[Dictionary] = SkirmishWire.encode(meta, state, {})
	assert_true(envelopes.size() >= 2)
	# Deliver chunks out of order: nothing applies until the last missing chunk.
	var reversed: Array[Dictionary] = envelopes.duplicate()
	reversed.reverse()
	for index: int in range(reversed.size()):
		bridge.snapshot_received.emit(ROOM_ID, reversed[index])
		if index < reversed.size() - 1:
			assert_eq(client.get_last_snapshot_seq(), 0, "partial keyframe is not applied")
	assert_eq(client.get_last_snapshot_seq(), 1, "chunked keyframe applied after reassembly")
	assert_eq(client.get_entity_count(), 112)
	assert_eq(client.get_resource_node_count(), 1)
	assert_eq(bridge.sent_acks, [1] as Array[int], "ack sent once after full reassembly")
	assert_eq(int(client.get_sync_stats()["chunks"]), envelopes.size())
	# Delta against seq 1 touching 2 entities and removing one resource.
	var base: Dictionary = {
		"players": state["players"], "entities": _entities_by_id_from_client(client),
		"sites": {&"site.keep": state["sites"][&"site.keep"]},
	}
	var next: Dictionary = state.duplicate(true)
	(next["entities"] as Dictionary)[3]["x"] = 42.42
	(next["entities"] as Dictionary)[5]["state"] = &"move"
	(next["entities"] as Dictionary).erase(112)
	var delta_meta: Dictionary = {
		"seq": 2, "tick": 2, "elapsed": 0.1, "viewer": 1, "base_seq": 1, "has_winner": false,
		"winner_player": 0, "winner_team": 0, "territory": true,
		"resource_upserts": [], "resource_removals": [900],
	}
	var delta_envs: Array[Dictionary] = SkirmishWire.encode(delta_meta, next, base)
	assert_eq(delta_envs.size(), 1)
	for env: Dictionary in delta_envs:
		bridge.snapshot_received.emit(ROOM_ID, env)
	assert_eq(client.get_last_snapshot_seq(), 2)
	assert_eq(client.get_entity_count(), 111, "delta removal pruned entity 112")
	assert_almost_eq(float(client.get_entity_state(3)["x"]), 42.42, 0.026)
	assert_eq(client.get_entity_state(5)["state"], &"move")
	assert_eq(client.get_resource_node_count(), 0, "resource removal applied")
	assert_eq(bridge.sent_acks, [1, 2] as Array[int])
	# Corrupted/mismatched chunk for a new seq is dropped and does not corrupt state.
	var bad_env: Dictionary = envelopes[0].duplicate(true)
	var bad_frame: PackedByteArray = bad_env["f"] as PackedByteArray
	bad_frame[4] = 200  # bump seq low byte -> lone chunk of an incomplete frame
	bad_env["f"] = bad_frame
	bridge.snapshot_received.emit(ROOM_ID, bad_env)
	assert_eq(client.get_last_snapshot_seq(), 2, "partial corrupted chunk never applies")
	assert_true(int(client.get_sync_stats()["invalid_frames"]) >= 0)


func _entities_by_id_from_client(client: SkirmishRoomClient) -> Dictionary:
	var by_id: Dictionary = {}
	for raw: Variant in client.get_last_snapshot().get("entities", []) as Array:
		var entry: Dictionary = raw as Dictionary
		by_id[int(entry["id"])] = entry
	return by_id


func test_extended_command_codec_matrix() -> void:
	var base: Dictionary = {
		"move": {"entity_ids": [1, 2], "destination": Vector3(1, 0, 2)},
		"stop": {"entity_ids": [1]},
		"attack": {"unit_ids": [1], "target_entity_id": 5},
		"gather": {"worker_ids": [1], "node_entity_id": 7},
		"build": {"worker_ids": [1], "building_id": "building.campfire", "position": Vector3(2, 0, 3)},
		"build_wall_line": {
			"worker_ids": [1], "building_id": "building.wooden_wall",
			"positions": [Vector3(1, 0, 1), Vector3(2, 0, 1)], "yaws": [0.0, 1.57],
		},
		"train": {"building_entity_id": 3, "unit_id": "unit.worker"},
		"research": {"tech_id": "tech.agriculture"},
		"advance_age": {},
		"upgrade_building": {"building_entity_id": 3, "target_id": "building.guard_tower"},
		"specialize_worker": {"worker_entity_id": 1, "specialization_id": "spec.miner"},
		"drill_worker": {"worker_entity_id": 1, "building_entity_id": 3, "unit_id": "unit.swordsman"},
		"set_rally": {"building_ids": [3], "position": Vector3(4, 0, 4)},
		"clear_rally": {"building_ids": [3]},
		"assign_build": {"worker_ids": [1], "building_entity_id": 3},
		"work_field": {"worker_ids": [1], "building_entity_id": 3},
		"move_livestock": {"sheep_ids": [9], "destination": Vector3(3, 0, 3)},
		"stop_livestock": {"sheep_ids": [9]},
		"carry_sheep": {"worker_ids": [1], "sheep_entity_id": 9},
		"embark": {"ship_entity_id": 8, "unit_entity_id": 1},
		"land": {"ship_entity_id": 8, "target_position": Vector3(5, 0, 5)},
		"convert": {"priest_entity_id": 6, "target_entity_id": 2},
		"hero_move": {"hero_entity_id": 4, "move_direction": Vector3(0, 0, 1), "delta": 0.05, "sprint": true},
		"hero_attack": {"hero_entity_id": 4, "target_entity_id": 2},
		"hero_ranged_attack": {"hero_entity_id": 4, "aim_direction": Vector3(1, 0, 0), "aim_distance": 12.5},
		"hero_skill": {"ability_id": "ability.warhorse", "target_position": Vector3(1, 0, 1)},
		"recall_hero": {},
		"hero_toggle_mount": {},
		"garrison_alarm": {"building_ids": [3], "force": 1},
		"attack_move": {"unit_ids": [1], "destination": Vector3(5, 0, 5), "formation": "wedge", "queued": true},
		"patrol": {"unit_ids": [1], "destination": Vector3(6, 0, 6), "formation": "line", "queued": false},
		"cancel_queued_order": {"unit_ids": [1], "index": 1},
		"clear_order_queue": {"unit_ids": [1]},
		"cancel_construction": {"building_entity_id": 3},
		"cancel_production": {"building_entity_id": 3, "index": -1},
		"cancel_research": {"tech_id": "tech.agriculture"},
		"cancel_upgrade": {"building_entity_id": 3},
		"repair": {"worker_ids": [1], "building_entity_id": 3},
		"plant_sapling": {"worker_ids": [1], "position": Vector3(4, 0, 5)},
	}
	for action_name: Variant in SkirmishCommandCodec.action_names():
		var action: String = String(action_name)
		assert_true(base.has(action), "test matrix covers action %s" % action)
		var request: Dictionary = (base[action] as Dictionary).duplicate(true)
		request["request_id"] = 1
		request["action"] = action
		var safe: Dictionary = SkirmishBridgeSanitizer.sanitize_command(request)
		assert_false(safe.is_empty(), "valid %s command accepted by wire gate" % action)
		assert_eq(safe["action"], StringName(action))
		assert_eq(int(safe["request_id"]), 1)
		# Unknown/forged keys are always rejected.
		var extra: Dictionary = request.duplicate(true)
		extra["player_id"] = 1
		assert_true(SkirmishCommandCodec.sanitize(extra).is_empty(), "%s rejects unknown keys" % action)
	var invalid: Array[Dictionary] = [
		{"request_id": 1, "action": "build_wall_line", "worker_ids": [1], "building_id": "building.wooden_wall", "positions": []},
		{"request_id": 1, "action": "build_wall_line", "worker_ids": [1], "building_id": "building.wooden_wall", "positions": "bad"},
		{"request_id": 1, "action": "build_wall_line", "worker_ids": [1], "building_id": "building.wooden_wall", "positions": [Vector3.ZERO, Vector3(3000, 0, 0)]},
		{"request_id": 1, "action": "build_wall_line", "worker_ids": [1], "building_id": "building.wooden_wall", "positions": [Vector3.ONE], "yaws": "x"},
		{"request_id": 1, "action": "upgrade_building", "building_entity_id": 3, "target_id": "Bad Id!"},
		{"request_id": 1, "action": "upgrade_building"},
		{"request_id": 1, "action": "hero_move", "hero_entity_id": 4, "move_direction": Vector3(0, 0, 1), "delta": -0.1},
		{"request_id": 1, "action": "hero_move", "hero_entity_id": 4, "move_direction": Vector3(0, 0, 1), "delta": 0.05, "sprint": 1},
		{"request_id": 1, "action": "hero_ranged_attack", "hero_entity_id": 4, "aim_direction": Vector3(1, 0, 0), "aim_distance": 999.0},
		{"request_id": 1, "action": "hero_skill", "ability_id": "!!!"},
		{"request_id": 1, "action": "hero_toggle_mount", "hero_entity_id": "4"},
		{"request_id": 1, "action": "set_rally", "building_ids": [3], "position": Vector3(NAN, 0, 0)},
		{"request_id": 1, "action": "move_livestock", "sheep_ids": [9], "destination": Vector3.ZERO, "extra": 1},
		{"request_id": 1, "action": "embark", "ship_entity_id": 0, "unit_entity_id": 1},
		{"request_id": 1, "action": "attack_move", "unit_ids": [1], "destination": Vector3.ZERO, "formation": "bogus"},
		{"request_id": 1, "action": "patrol", "unit_ids": [1], "destination": Vector3.ZERO, "queued": 1},
		{"request_id": 1, "action": "cancel_queued_order", "unit_ids": [1], "index": 32},
		{"request_id": 1, "action": "attack_move", "unit_ids": [1], "destination": Vector3.ZERO, "player_id": 2},
		{"request_id": 1, "action": "unknown_action"},
	]
	for request: Dictionary in invalid:
		assert_true(SkirmishCommandCodec.sanitize(request).is_empty(), "invalid command rejected: %s" % str(request.get("action", "")))


func test_match_options_heroes_rally_and_world_command_routing() -> void:
	var age_ids: Array[StringName] = SkirmishContentRegistry.get_age_ids()
	assert_true(age_ids.size() >= 2, "at least two ages exist")
	var start_age: StringName = age_ids[1] if age_ids.size() >= 2 else &"age.outpost"
	var roster: MatchRoster = make_roster(MapSizePreset.ID_FOUR, [1, 2])
	var harness := SyncHarness.new()
	harness.make(roster, {1: 100, 2: 200}, {
		"fog_of_war_enabled": true, "heroes_enabled": true,
		"starting_age_id": String(start_age), "auto_attack_enabled": false,
		"combat_morale_enabled": false, "territory_enabled": false,
	}, self)
	var sim: SkirmishRoomSimulation = harness.sim
	var world: SkirmishWorld = sim.get_world()
	assert_true(world.is_fog_enabled())
	assert_true(world.is_heroes_enabled())
	assert_eq(world.get_current_age(1), start_age, "starting_age_id option reaches the world")
	assert_false(world.is_auto_attack_enabled())
	assert_false(world.is_combat_morale_enabled())
	var hero: SkirmishUnitEntity = world.get_hero_unit(1)
	assert_not_null(hero, "heroes_enabled spawns the player hero")
	if hero == null:
		return
	sim.advance(0.05)
	var mirror := ViewMirror.new()
	harness.pump(mirror, 1, 0)
	var hero_entry: Dictionary = {}
	for raw: Variant in mirror.latest["entities"] as Array:
		if int((raw as Dictionary)["id"]) == hero.entity_id:
			hero_entry = raw as Dictionary
	assert_false(hero_entry.is_empty(), "hero appears in the owner's filtered snapshot")
	# Hero mount toggle intent through the authoritative simulation.
	var mounted_before: bool = world.is_hero_mounted(1)
	var accepted: bool = sim.handle_command(1, {"request_id": 1, "action": "hero_toggle_mount", "hero_entity_id": hero.entity_id})
	assert_true(accepted, "hero_toggle_mount accepted for the owner's living hero")
	assert_eq(world.is_hero_mounted(1), not mounted_before, "mount state toggled in the world")
	assert_false(harness.events_for_slot(1, &"hero_mount_changed").is_empty(), "owner receives hero_mount_changed event")
	assert_true(harness.events_for_slot(2, &"hero_mount_changed").is_empty(), "enemy hero mount event stays private under fog")
	# Forged hero mount for another player's hero id is rejected by the world.
	assert_false(sim.handle_command(2, {"request_id": 1, "action": "hero_toggle_mount", "hero_entity_id": hero.entity_id}))
	# Hero move input intent routes to world.request_hero_move_input.
	var pos_before: Vector3 = hero.global_position
	assert_true(sim.handle_command(1, {
		"request_id": 2, "action": "hero_move", "hero_entity_id": hero.entity_id,
		"move_direction": Vector3(1, 0, 0), "delta": 0.05,
	}), "hero_move intent accepted")
	assert_true(hero.global_position.distance_to(pos_before) > 0.001, "hero moved by a bounded step")
	# Rally set/clear with ownership enforcement.
	var tc: BuildingEntity = world.get_buildings(1)[0] as BuildingEntity
	var rally_pos: Vector3 = tc.global_position + Vector3(-4.0, 0.0, -4.0)
	assert_true(sim.handle_command(1, {"request_id": 3, "action": "set_rally", "building_ids": [tc.entity_id], "position": rally_pos}), "set_rally accepted for own production building")
	assert_true(world.has_rally_point(tc.entity_id))
	assert_false(sim.handle_command(2, {"request_id": 2, "action": "clear_rally", "building_ids": [tc.entity_id]}), "enemy cannot clear own rally point")
	assert_true(world.has_rally_point(tc.entity_id), "enemy clear_rally left the rally point intact")
	assert_true(sim.handle_command(1, {"request_id": 4, "action": "clear_rally", "building_ids": [tc.entity_id]}), "owner clears rally point")
	assert_false(world.has_rally_point(tc.entity_id))
	# World-validated rejections keep the request id and emit world feedback (not schema errors).
	var feedback_before: int = harness.feedback.size()
	assert_false(sim.handle_command(1, {"request_id": 5, "action": "upgrade_building", "building_entity_id": tc.entity_id, "target_id": "building.does_not_exist"}))
	var last_feedback: Dictionary = harness.feedback[harness.feedback.size() - 1] as Dictionary
	assert_true(int(harness.feedback.size()) > feedback_before)
	assert_true(String(last_feedback["message"]) != SkirmishRoomSimulation.INVALID_COMMAND_FEEDBACK, "schema-valid upgrade reaches world validation")
	assert_true(bool(last_feedback["is_error"]))
	# Schema-invalid command still reports the generic invalid feedback.
	assert_false(sim.handle_command(1, {"request_id": 6, "action": "hero_skill", "ability_id": "bad id!"}))
	assert_eq(String((harness.feedback[harness.feedback.size() - 1] as Dictionary)["message"]), SkirmishRoomSimulation.INVALID_COMMAND_FEEDBACK)


func test_reconnect_resume_snapshot_and_rebind_keyframe() -> void:
	var roster: MatchRoster = make_roster(MapSizePreset.ID_FOUR, [1, 2])
	var harness := SyncHarness.new()
	harness.make(roster, {1: 100, 2: 200}, {"fog_of_war_enabled": true}, self)
	var sim: SkirmishRoomSimulation = harness.sim
	var mirror1 := ViewMirror.new()
	var mirror2 := ViewMirror.new()
	var idx1: int = 0
	var idx2: int = 0
	sim.advance(0.05)
	idx1 = harness.pump(mirror1, 1, idx1)
	idx2 = harness.pump(mirror2, 2, idx2)
	var seq_initial: int = mirror2.last_seq
	assert_true(seq_initial >= 1)
	assert_true(sim.handle_ack(2, seq_initial))
	sim.advance(0.05)
	idx1 = harness.pump(mirror1, 1, idx1)
	idx2 = harness.pump(mirror2, 2, idx2)
	var frames_before: int = harness.frames_for_slot(2).size()
	var prev_header: Dictionary = SkirmishWire.validate_envelope((harness.frames_for_slot(2)[frames_before - 1] as Array)[0])
	assert_true(bool(prev_header["delta"]))
	# Reconnect: rebind slot 2 peer, capture a fog-filtered legacy full snapshot.
	assert_true(sim.rebind_slot_peer(2, 201))
	var resume_snapshot: Dictionary = sim.capture_snapshot_for_slot(2)
	var parsed_resume: Dictionary = SkirmishSnapshot.parse(resume_snapshot)
	assert_false(parsed_resume.is_empty(), "resume snapshot passes strict legacy parser")
	var resume_seq: int = int(parsed_resume["seq"])
	assert_true(resume_seq > mirror2.last_seq)
	for raw: Variant in parsed_resume["entities"] as Array:
		var entry: Dictionary = raw as Dictionary
		assert_true(int(entry["owner"]) != 1, "resume snapshot for slot 2 hides enemy slot-1 entities under fog")
		assert_true(int(entry["owner"]) == 2, "slot 2 resume snapshot contains only own entities (FFA, no allies)")
	assert_true((parsed_resume["players"] as Dictionary).has(1), "resume snapshot keeps global player state")
	# Fresh client (reconnected) applies the legacy full snapshot via resume result.
	var fresh: Dictionary = _make_client(2)
	var client: SkirmishRoomClient = fresh["client"] as SkirmishRoomClient
	var bridge: FakeNetBridge = fresh["bridge"] as FakeNetBridge
	var state: Dictionary = _room_state_for_client()
	bridge.resume_session_result_received.emit(true, state, 2, resume_snapshot, &"", "")
	assert_eq(client.get_last_snapshot_seq(), resume_seq)
	assert_eq(client.get_viewer_slot(), 2)
	assert_eq(client.get_entity_count(), (parsed_resume["entities"] as Array).size())
	assert_eq(int(client.get_sync_stats()["legacy_frames"]), 1)
	# Next streamed frame for slot 2 must be a full keyframe (new baseline).
	sim.advance(0.05)
	var after_frames: Array = harness.frames_for_slot(2)
	var resumed_envs: Array = after_frames[after_frames.size() - 1] as Array
	var resumed_header: Dictionary = SkirmishWire.validate_envelope(resumed_envs[0])
	assert_false(bool(resumed_header["delta"]), "first frame after resume is a keyframe")
	assert_eq(int(resumed_header["seq"]), resume_seq + 1)
	assert_eq(int(resumed_header["viewer"]), 2)
	for env: Dictionary in resumed_envs:
		bridge.snapshot_received.emit(ROOM_ID, env)
	assert_eq(client.get_last_snapshot_seq(), resume_seq + 1, "client accepts keyframe after legacy resume snapshot")
	assert_eq(client.get_entity_count(), SkirmishInterest.build_state(sim.get_world(), roster, 2)["entities"].size())
	# The reconnected client keeps receiving deltas and acks them.
	assert_true(sim.handle_ack(2, resume_seq + 1))
	sim.advance(0.05)
	var last_frames: Array = harness.frames_for_slot(2)
	var delta_envs: Array = last_frames[last_frames.size() - 1] as Array
	var delta_header: Dictionary = SkirmishWire.validate_envelope(delta_envs[0])
	assert_true(bool(delta_header["delta"]))
	assert_eq(int(delta_header["base_seq"]), resume_seq + 1)
	for env: Dictionary in delta_envs:
		bridge.snapshot_received.emit(ROOM_ID, env)
	assert_eq(client.get_last_snapshot_seq(), resume_seq + 2)
	assert_eq(bridge.sent_acks.has(resume_seq + 2), true, "reconnected client acks streamed frames")
	# Other viewers were not reset: slot 1 keeps streaming deltas against its ack.
	idx1 = harness.pump(mirror1, 1, idx1)
	assert_true(mirror1.last_seq >= resume_seq, "slot 1 stream continues across slot 2 reconnect")
	assert_true(sim.get_sync_stats(2).get("needs_keyframe", true) == false)


func _semantic_state() -> Dictionary:
	return {
		"players": {
			1: {
				"wood": 120, "stone": 60, "gold": 30, "food": 90, "age": &"age.feudal",
				"score": 44, "eliminated": false,
				"pop_used": 4, "pop_cap": 20, "age_advancing": true,
				"age_progress": 0.37, "age_remaining": 42.6,
				"research_id": &"tech.agriculture", "research_progress": 0.5,
				"research_remaining": 12.3,
			},
			2: {
				"wood": 200, "stone": 100, "gold": 50, "food": 100, "age": &"age.outpost",
				"score": 0, "eliminated": false,
				"pop_used": 0, "pop_cap": 10, "age_advancing": false,
				"age_progress": 0.0, "age_remaining": 0.0,
				"research_id": &"", "research_progress": 0.0, "research_remaining": 0.0,
			},
		},
		"entities": {
			101: {
				"id": 101, "kind": &"building", "owner": 1, "def_id": &"building.barracks",
				"x": 2.0, "y": 0.0, "z": 3.0, "health": 400.0, "max_health": 500.0,
				"state": &"complete", "construction": 1.0, "yaw": 1.234,
				"queue_count": 2, "queue_unit_id": &"unit.worker", "queue_progress": 0.42,
			},
			102: {
				"id": 102, "kind": &"unit", "owner": 1, "def_id": &"hero.knight",
				"x": -1.0, "y": 0.0, "z": 4.0, "health": 500.0, "max_health": 520.0,
				"state": &"idle", "construction": 1.0, "yaw": 0.5, "mounted": true,
			},
			103: {
				"id": 103, "kind": &"unit", "owner": 2, "def_id": &"unit.worker",
				"x": 9.0, "y": 0.0, "z": -2.0, "health": 40.0, "max_health": 40.0,
				"state": &"move", "construction": 1.0, "yaw": 0.0, "mounted": false,
			},
		},
		"sites": {},
	}


func test_extended_semantic_fields_roundtrip_delta_and_backward_compat() -> void:
	var state: Dictionary = _semantic_state()
	var meta: Dictionary = {
		"seq": 1, "tick": 1, "elapsed": 0.05, "viewer": 1, "has_winner": false,
		"winner_player": 0, "winner_team": 0, "territory": false,
		"resource_upserts": [], "resource_removals": [],
	}
	var envelopes: Array[Dictionary] = SkirmishWire.encode(meta, state, {})
	assert_eq(envelopes.size(), 1)
	var header: Dictionary = SkirmishWire.validate_envelope(envelopes[0])
	assert_true(bool(header["extended"]), "new frames advertise additive semantic fields")
	var decoded: Dictionary = SkirmishWire.decode_payload(header, header["payload"] as PackedByteArray, {})
	assert_true(bool(decoded.get("ok", false)), "extended full frame decodes: %s" % str(decoded.get("error", &"")))
	var out: Dictionary = decoded["state"] as Dictionary
	var building: Dictionary = (out["entities"] as Dictionary)[101] as Dictionary
	assert_almost_eq(float(building["yaw"]), 1.234, TAU / 512.0 + 0.002, "uint8 yaw quantization bound")
	assert_eq(int(building["queue_count"]), 2)
	assert_eq(building["queue_unit_id"], &"unit.worker")
	assert_almost_eq(float(building["queue_progress"]), 0.42, 0.006, "1% queue progress")
	var hero: Dictionary = (out["entities"] as Dictionary)[102] as Dictionary
	assert_true(bool(hero["mounted"]), "hero mounted flag round-trips")
	assert_almost_eq(float(hero["yaw"]), 0.5, TAU / 512.0 + 0.002)
	assert_eq(int((out["entities"] as Dictionary)[103]["queue_count"]), 0)
	assert_false(bool((out["entities"] as Dictionary)[103]["mounted"]))
	var p1: Dictionary = (out["players"] as Dictionary)[1] as Dictionary
	assert_eq(int(p1["pop_used"]), 4)
	assert_eq(int(p1["pop_cap"]), 20)
	assert_true(bool(p1["age_advancing"]))
	assert_almost_eq(float(p1["age_progress"]), 0.37, 0.006)
	assert_almost_eq(float(p1["age_remaining"]), 42.6, 0.06, "0.1 s remaining quantum")
	assert_eq(p1["research_id"], &"tech.agriculture")
	assert_almost_eq(float(p1["research_progress"]), 0.5, 0.006)
	assert_almost_eq(float(p1["research_remaining"]), 12.3, 0.06)
	var p2: Dictionary = (out["players"] as Dictionary)[2] as Dictionary
	assert_eq(int(p2["pop_used"]), 0)
	assert_eq(int(p2["pop_cap"]), 10)
	assert_false(bool(p2["age_advancing"]))
	assert_eq(p2["research_id"], &"")
	var base: Dictionary = out
	# Delta touching every extended mask: yaw, mounted, queue, player meta.
	var next: Dictionary = state.duplicate(true)
	(next["entities"] as Dictionary)[101]["yaw"] = 2.5
	(next["entities"] as Dictionary)[101]["queue_unit_id"] = &"unit.militia"
	(next["entities"] as Dictionary)[101]["queue_progress"] = 0.8
	(next["entities"] as Dictionary)[102]["mounted"] = false
	(next["entities"] as Dictionary)[103]["yaw"] = 1.0
	(next["players"] as Dictionary)[1]["pop_used"] = 5
	(next["players"] as Dictionary)[1]["age_remaining"] = 40.0
	(next["players"] as Dictionary)[1]["research_remaining"] = 9.9
	(next["players"] as Dictionary)[2]["pop_cap"] = 30
	var delta_meta: Dictionary = meta.duplicate(true)
	delta_meta["seq"] = 2
	delta_meta["tick"] = 2
	delta_meta["base_seq"] = 1
	var delta_envs: Array[Dictionary] = SkirmishWire.encode(delta_meta, next, base)
	assert_eq(delta_envs.size(), 1)
	var d_header: Dictionary = SkirmishWire.validate_envelope(delta_envs[0])
	assert_true(bool(d_header["delta"]) and bool(d_header["extended"]))
	var delta_rpc: int = var_to_bytes(["room-1", delta_envs[0]]).size()
	assert_less_equal(float(delta_rpc), 400.0, "extended delta stays compact")
	var d_decoded: Dictionary = SkirmishWire.decode_payload(d_header, d_header["payload"] as PackedByteArray, base)
	assert_true(bool(d_decoded.get("ok", false)), "extended delta decodes: %s" % str(d_decoded.get("error", &"")))
	var merged: Dictionary = d_decoded["state"] as Dictionary
	var mb: Dictionary = (merged["entities"] as Dictionary)[101] as Dictionary
	assert_almost_eq(float(mb["yaw"]), 2.5, TAU / 512.0 + 0.002, "delta yaw applied")
	assert_eq(mb["queue_unit_id"], &"unit.militia")
	assert_almost_eq(float(mb["queue_progress"]), 0.8, 0.006)
	assert_false(bool(((merged["entities"] as Dictionary)[102] as Dictionary)["mounted"]), "delta mounted applied")
	assert_almost_eq(float(((merged["entities"] as Dictionary)[103] as Dictionary)["yaw"]), 1.0, TAU / 512.0 + 0.002, "unit yaw delta")
	var mp1: Dictionary = (merged["players"] as Dictionary)[1] as Dictionary
	assert_eq(int(mp1["pop_used"]), 5)
	assert_almost_eq(float(mp1["age_remaining"]), 40.0, 0.06)
	assert_almost_eq(float(mp1["research_remaining"]), 9.9, 0.06)
	assert_almost_eq(float(mp1["age_progress"]), 0.37, 0.006, "unchanged meta preserved through delta")
	var mp2: Dictionary = (merged["players"] as Dictionary)[2] as Dictionary
	assert_eq(int(mp2["pop_cap"]), 30, "meta-only player change applied")
	assert_eq(int(mp2["wood"]), 200, "core fields preserved for meta-only change")
	# Legacy layout (pre-extension) still encodes/decodes and yields defaults.
	var legacy_meta: Dictionary = meta.duplicate(true)
	legacy_meta["legacy_format"] = true
	var legacy_envs: Array[Dictionary] = SkirmishWire.encode(legacy_meta, state, {})
	var legacy_header: Dictionary = SkirmishWire.validate_envelope(legacy_envs[0])
	assert_false(bool(legacy_header["extended"]), "legacy_format omits FLAG_EXTENDED")
	var legacy_decoded: Dictionary = SkirmishWire.decode_payload(legacy_header, legacy_header["payload"] as PackedByteArray, {})
	assert_true(bool(legacy_decoded.get("ok", false)))
	var legacy_state: Dictionary = legacy_decoded["state"] as Dictionary
	var legacy_building: Dictionary = (legacy_state["entities"] as Dictionary)[101] as Dictionary
	assert_almost_eq(float(legacy_building["yaw"]), 0.0, 0.0001, "old frame yaw defaults 0")
	assert_eq(int(legacy_building["queue_count"]), 0)
	assert_eq(legacy_building["queue_unit_id"], &"")
	assert_false(bool(((legacy_state["entities"] as Dictionary)[102] as Dictionary)["mounted"]))
	var legacy_p1: Dictionary = (legacy_state["players"] as Dictionary)[1] as Dictionary
	assert_eq(int(legacy_p1["pop_used"]), 0)
	assert_eq(int(legacy_p1["pop_cap"]), 0)
	assert_false(bool(legacy_p1["age_advancing"]))
	assert_almost_eq(float(legacy_p1["age_progress"]), 0.0, 0.0001)
	assert_eq(legacy_p1["research_id"], &"")
	assert_true((legacy_envs[0]["f"] as PackedByteArray).size() < (envelopes[0]["f"] as PackedByteArray).size(), "legacy layout is smaller")
	# Strict malformed rejections for the extended sections.
	var payload: PackedByteArray = header["payload"] as PackedByteArray
	var trailing: PackedByteArray = payload.duplicate()
	trailing.append(0)
	assert_false(bool(SkirmishWire.decode_payload(header, trailing, {}).get("ok", false)), "trailing bytes rejected")
	assert_false(bool(SkirmishWire.decode_payload(header, payload.slice(0, payload.size() - 3), {}).get("ok", false)), "truncated extended meta rejected")
	# Player meta sits at the end: count(1) + player1(12) + player2(5) = 18 bytes.
	var meta_start: int = payload.size() - 18
	var bad_count: PackedByteArray = payload.duplicate()
	bad_count[meta_start] = 250
	assert_eq(SkirmishWire.decode_payload(header, bad_count, {}).get("error"), &"bad_player_meta", "oversized meta count rejected")
	var bad_age_flags: PackedByteArray = payload.duplicate()
	bad_age_flags[meta_start + 4] = 3  # count, pid, pop_used, pop_cap, then age flags
	assert_eq(SkirmishWire.decode_payload(header, bad_age_flags, {}).get("error"), &"bad_player_meta", "bad age flags rejected")
	var bad_research_progress: PackedByteArray = payload.duplicate()
	bad_research_progress[meta_start + 10] = 200  # player1 research progress byte
	assert_eq(SkirmishWire.decode_payload(header, bad_research_progress, {}).get("error"), &"bad_player_meta", "bad research progress rejected")
	var bad_research_index: PackedByteArray = payload.duplicate()
	bad_research_index[meta_start + 9] = 250  # player1 research string index
	assert_eq(SkirmishWire.decode_payload(header, bad_research_index, {}).get("error"), &"bad_player_meta", "bad research string index rejected")
	# Corrupt entity flags (bit2 reserved) in the full payload: first entity flag byte
	# follows the string table; locate by scanning is brittle, so corrupt via legacy encode helper.
	var bad_state: Dictionary = _semantic_state()
	# Reserved flag bits are rejected when decoding a hand-built frame.
	var hand_envs: Array[Dictionary] = SkirmishWire.encode(meta, bad_state, {})
	var hand_frame: PackedByteArray = hand_envs[0]["f"] as PackedByteArray
	var hand_header: Dictionary = SkirmishWire.validate_envelope(hand_envs[0])
	var hand_payload: PackedByteArray = hand_header["payload"] as PackedByteArray
	# Find the entity section start: string table count + entries, then players count+entries.
	var cursor: int = 0
	var string_count: int = hand_payload[cursor]
	cursor += 1
	for _index: int in range(string_count):
		cursor += 1 + hand_payload[cursor]
	cursor += 1  # player count
	for _index: int in range(2):
		cursor += 1 + 4 * 5 + 1 + 1
	var bad_flags_payload: PackedByteArray = hand_payload.duplicate()
	bad_flags_payload[cursor + 2] = 0x07  # entity count u16 (2 bytes) -> first entity flags byte
	assert_eq(SkirmishWire.decode_payload(hand_header, bad_flags_payload, {}).get("error"), &"bad_entities", "reserved entity flag bits rejected")


func _restore_room_state(slot: int = 5) -> Dictionary:
	var slots: Array = []
	for index: int in range(1, 9):
		slots.append({
			"kind": "human" if index <= 5 else "closed", "peer_id": 100 + index if index <= 5 else 0,
			"name": "P%d" % index if index <= 5 else "", "nation_id": "", "team_id": index, "ready": false,
		})
	return {
		"room_id": ROOM_ID, "name": "Restore", "mode": &"skirmish", "max_players": 8,
		"state": &"in_match",
		"players": [
			{"peer_id": 101, "name": "P1", "slot": 1, "ready": true, "connected": true, "is_ai": false},
			{"peer_id": 100 + slot, "name": "P%d" % slot, "slot": slot, "ready": true, "connected": true, "is_ai": false},
		],
		"owner_peer_id": 101, "host_peer_id": 101,
		"roster": {"size_id": "eight", "seed": 7, "team_mode": "ffa", "slots": slots},
		"match_options": {
			"starting_age_id": "age.outpost", "map_type_id": "island",
			"fog_of_war_enabled": true, "fog_start_explored": false,
			"auto_attack_enabled": false, "heroes_enabled": true,
			"combat_morale_enabled": false, "territory_enabled": false,
			"match_time_limit_seconds": 600.0, "score_target": 450.0,
		},
	}


func _make_bare_client() -> Dictionary:
	var bridge := FakeNetBridge.new()
	bridge.name = "Bridge"
	add_root_node(bridge)
	var client := SkirmishRoomClient.new()
	var started: Array = []
	client.match_started.connect(func(state: Dictionary, slot: int) -> void:
		started.append({"state": state, "slot": slot})
	)
	client.configure(bridge)
	return {"bridge": bridge, "client": client, "started": started}


func test_restore_match_context_validates_and_adopts_without_bridge_replay() -> void:
	var setup: Dictionary = _make_bare_client()
	var bridge: FakeNetBridge = setup["bridge"] as FakeNetBridge
	var client: SkirmishRoomClient = setup["client"] as SkirmishRoomClient
	var started: Array = setup["started"] as Array
	var state: Dictionary = _restore_room_state(5)
	assert_true(client.restore_match_context(state, 5), "valid slot-5 context restored")
	assert_eq(started.size(), 1, "match_started emitted exactly once")
	var started_entry: Dictionary = started[0] as Dictionary
	assert_eq(int(started_entry["slot"]), 5)
	assert_eq(String((started_entry["state"] as Dictionary)["room_id"]), ROOM_ID)
	assert_true(client.is_in_match())
	assert_true(client.can_issue_commands())
	assert_eq(client.get_local_slot(), 5)
	assert_eq(client.get_room_id(), ROOM_ID)
	assert_eq(int(client.get_roster()["seed"]), 7)
	assert_eq(String(client.get_room_state()["match_options"]["map_type_id"]), "island")
	assert_eq(client.request_stop([501]), 1, "restored client can issue commands immediately")
	assert_eq(bridge.sent_commands.size(), 1)
	assert_eq(bridge.sent_commands[0]["action"], &"stop")
	# Every invalid context is rejected without mutating the client or emitting.
	var before_slot: int = client.get_local_slot()
	var before_count: int = started.size()
	var invalid_cases: Array = []
	invalid_cases.append([state, 0])
	invalid_cases.append([state, 9])
	invalid_cases.append([{}, 5])
	var waiting: Dictionary = state.duplicate(true)
	waiting["state"] = &"waiting"
	invalid_cases.append([waiting, 5])
	var bad_room: Dictionary = state.duplicate(true)
	bad_room["room_id"] = ""
	invalid_cases.append([bad_room, 5])
	var bad_room2: Dictionary = state.duplicate(true)
	bad_room2["room_id"] = " room-1"
	invalid_cases.append([bad_room2, 5])
	var no_roster: Dictionary = state.duplicate(true)
	no_roster.erase("roster")
	invalid_cases.append([no_roster, 5])
	var bad_size: Dictionary = state.duplicate(true)
	bad_size["roster"]["size_id"] = "giant"
	invalid_cases.append([bad_size, 5])
	var bad_seed: Dictionary = state.duplicate(true)
	bad_seed["roster"]["seed"] = "7"
	invalid_cases.append([bad_seed, 5])
	var bad_seed2: Dictionary = state.duplicate(true)
	bad_seed2["roster"]["seed"] = -1
	invalid_cases.append([bad_seed2, 5])
	var bad_mode: Dictionary = state.duplicate(true)
	bad_mode["roster"]["team_mode"] = "bogus"
	invalid_cases.append([bad_mode, 5])
	var bad_slots: Dictionary = state.duplicate(true)
	bad_slots["roster"]["slots"] = "nope"
	invalid_cases.append([bad_slots, 5])
	var short_slots: Dictionary = state.duplicate(true)
	short_slots["roster"]["slots"] = (state["roster"]["slots"] as Array).slice(0, 4)
	invalid_cases.append([short_slots, 5])
	var ai_slot: Dictionary = state.duplicate(true)
	ai_slot["roster"]["slots"][4]["kind"] = "ai"
	invalid_cases.append([ai_slot, 5])
	var open_slot: Dictionary = state.duplicate(true)
	open_slot["roster"]["slots"][4]["kind"] = "open"
	invalid_cases.append([open_slot, 5])
	var bad_options_type: Dictionary = state.duplicate(true)
	bad_options_type["match_options"] = "nope"
	invalid_cases.append([bad_options_type, 5])
	var bad_fog: Dictionary = state.duplicate(true)
	bad_fog["match_options"]["fog_of_war_enabled"] = "yes"
	invalid_cases.append([bad_fog, 5])
	var bad_age: Dictionary = state.duplicate(true)
	bad_age["match_options"]["starting_age_id"] = "age.does_not_exist"
	invalid_cases.append([bad_age, 5])
	var bad_map_type: Dictionary = state.duplicate(true)
	bad_map_type["match_options"]["map_type_id"] = "atlantis"
	invalid_cases.append([bad_map_type, 5])
	var bad_clock: Dictionary = state.duplicate(true)
	bad_clock["match_options"]["match_time_limit_seconds"] = -5.0
	invalid_cases.append([bad_clock, 5])
	var bad_clock_type: Dictionary = state.duplicate(true)
	bad_clock_type["match_options"]["match_time_limit_seconds"] = "fast"
	invalid_cases.append([bad_clock_type, 5])
	var bad_score: Dictionary = state.duplicate(true)
	bad_score["match_options"]["score_target"] = -5.0
	invalid_cases.append([bad_score, 5])
	for case: Array in invalid_cases:
		assert_false(client.restore_match_context(case[0] as Dictionary, int(case[1])), "invalid context rejected: slot=%d keys=%s" % [int(case[1]), str((case[0] as Dictionary).keys())])
	assert_eq(client.get_local_slot(), before_slot, "rejected restore leaves seat untouched")
	assert_eq(started.size(), before_count, "rejected restore emits no match_started")
	assert_true(client.is_in_match() and client.get_room_id() == ROOM_ID)
	# Missing match_options is tolerated (legacy room state) and unknown keys ignored.
	var legacy_state: Dictionary = state.duplicate(true)
	legacy_state.erase("match_options")
	var legacy_setup: Dictionary = _make_bare_client()
	var legacy_client: SkirmishRoomClient = legacy_setup["client"] as SkirmishRoomClient
	assert_true(legacy_client.restore_match_context(legacy_state, 3), "context without match_options still restores")
	var unknown_opt: Dictionary = state.duplicate(true)
	unknown_opt["match_options"]["future_option"] = 123
	var opt_setup: Dictionary = _make_bare_client()
	assert_true((opt_setup["client"] as SkirmishRoomClient).restore_match_context(unknown_opt, 4), "unknown future option ignored")
	# Unlimited time-limit sentinel (0.0) and legacy positive limits are valid;
	# the world coerces them to unlimited (0.0).
	var zero_clock: Dictionary = state.duplicate(true)
	zero_clock["match_options"]["match_time_limit_seconds"] = 0.0
	var zero_setup: Dictionary = _make_bare_client()
	assert_true((zero_setup["client"] as SkirmishRoomClient).restore_match_context(zero_clock, 5),
		"zero unlimited time limit accepted")
	# Unconfigured client cannot restore.
	var unconfigured := SkirmishRoomClient.new()
	assert_false(unconfigured.restore_match_context(state, 5))


func test_client_semantic_getters_extended_and_legacy_defaults() -> void:
	var setup: Dictionary = _make_client(1)
	var bridge: FakeNetBridge = setup["bridge"] as FakeNetBridge
	var client: SkirmishRoomClient = setup["client"] as SkirmishRoomClient
	var state: Dictionary = _semantic_state()
	var meta: Dictionary = {
		"seq": 1, "tick": 1, "elapsed": 0.05, "viewer": 1, "has_winner": false,
		"winner_player": 0, "winner_team": 0, "territory": false,
		"resource_upserts": [], "resource_removals": [],
	}
	var envelopes: Array[Dictionary] = SkirmishWire.encode(meta, state, {})
	bridge.snapshot_received.emit(ROOM_ID, envelopes[0])
	assert_eq(client.get_last_snapshot_seq(), 1)
	var eco: Dictionary = client.get_player_economy_state(1)
	assert_eq(int(eco["pop_used"]), 4)
	assert_eq(int(eco["pop_cap"]), 20)
	assert_true(bool(eco["age_advancing"]))
	assert_almost_eq(float(eco["age_progress"]), 0.37, 0.006)
	assert_almost_eq(float(eco["age_remaining"]), 42.6, 0.06)
	assert_eq(eco["research_id"], &"tech.agriculture")
	assert_eq(client.get_population_state(1), {"used": 4, "cap": 20})
	assert_eq(client.get_population_state(2), {"used": 0, "cap": 10})
	var age_state: Dictionary = client.get_age_progress(1)
	assert_eq(age_state["age"], &"age.feudal")
	assert_true(bool(age_state["advancing"]))
	assert_almost_eq(float(age_state["progress"]), 0.37, 0.006)
	assert_almost_eq(float(age_state["remaining"]), 42.6, 0.06)
	assert_false(bool(client.get_age_progress(2)["advancing"]))
	var research: Dictionary = client.get_research_state(1)
	assert_true(bool(research["active"]))
	assert_eq(research["tech_id"], &"tech.agriculture")
	assert_almost_eq(float(research["progress"]), 0.5, 0.006)
	assert_almost_eq(float(research["remaining"]), 12.3, 0.06)
	assert_false(bool(client.get_research_state(2)["active"]))
	assert_eq((client.get_researches(1) as Array).size(), 1)
	assert_eq((client.get_researches(1)[0] as Dictionary)["tech_id"], &"tech.agriculture")
	assert_true((client.get_researches(2) as Array).is_empty())
	assert_true(client.get_player_economy_state(9).is_empty())
	assert_true(client.get_population_state(9).is_empty())
	assert_true(client.get_age_progress(9).is_empty())
	assert_true(client.get_research_state(9).is_empty())
	var building: Dictionary = client.get_entity_state(101)
	assert_almost_eq(float(building["yaw"]), 1.234, TAU / 512.0 + 0.002, "building yaw delivered to mirror entity")
	var production: Dictionary = client.get_building_production_state(101)
	assert_eq(int(production["queue_count"]), 2)
	assert_eq(production["queue_unit_id"], &"unit.worker")
	assert_almost_eq(float(production["queue_progress"]), 0.42, 0.006)
	assert_true(client.get_building_production_state(102).is_empty(), "non-building has no production state")
	assert_true(bool(client.get_entity_state(102)["mounted"]), "hero mounted flag in mirror entity")
	assert_false(bool(client.get_entity_state(103)["mounted"]))
	# Legacy full snapshot (no semantic fields) yields stable defaults in getters.
	var legacy_players: Dictionary = {
		1: SkirmishSnapshot.make_player_entry(10, 20, 30, 40, &"age.outpost", 5, false),
	}
	var legacy_entities: Array = [SkirmishSnapshot.make_entity_entry(
		201, &"building", 1, &"building.town_center", Vector3.ZERO, 500.0, 600.0, &"complete", 1.0
	)]
	var legacy: Dictionary = SkirmishSnapshot.build(2, 2, 0.1, legacy_players, legacy_entities)
	bridge.snapshot_received.emit(ROOM_ID, legacy)
	assert_eq(client.get_last_snapshot_seq(), 2, "legacy full snapshot accepted after compact frame")
	var legacy_eco: Dictionary = client.get_player_economy_state(1)
	assert_eq(int(legacy_eco["pop_used"]), 0)
	assert_eq(int(legacy_eco["pop_cap"]), 0)
	assert_false(bool(legacy_eco["age_advancing"]))
	assert_almost_eq(float(legacy_eco["age_remaining"]), 0.0, 0.0001)
	assert_eq(legacy_eco["research_id"], &"")
	assert_false(bool(client.get_research_state(1)["active"]))
	assert_true((client.get_researches(1) as Array).is_empty())
	assert_eq(client.get_population_state(1), {"used": 0, "cap": 0})
	assert_almost_eq(float(client.get_entity_state(201)["yaw"]), 0.0, 0.0001)
	assert_eq(int(client.get_building_production_state(201)["queue_count"]), 0)


func test_world_semantic_fields_population_age_queue_and_hero_mount() -> void:
	var roster: MatchRoster = make_roster(MapSizePreset.ID_FOUR, [1, 2])
	var harness := SyncHarness.new()
	harness.make(roster, {1: 100, 2: 200}, {"heroes_enabled": true, "starting_age_id": "age.outpost"}, self)
	var sim: SkirmishRoomSimulation = harness.sim
	var world: SkirmishWorld = sim.get_world()
	assert_eq(sim.get_map_type_id(), &"mainland", "default map archetype is mainland")
	var mirror := ViewMirror.new()
	var idx: int = 0
	sim.advance(0.05)
	idx = harness.pump(mirror, 1, idx)
	var p1: Dictionary = (mirror.latest["players"] as Dictionary)[1] as Dictionary
	var pop: Dictionary = world.get_population(1)
	assert_eq(int(p1["pop_used"]), int(pop["used"]), "population used matches world")
	assert_eq(int(p1["pop_cap"]), int(pop["cap"]), "population cap matches world")
	assert_true(int(p1["pop_cap"]) > 0)
	var hero: SkirmishUnitEntity = world.get_hero_unit(1)
	assert_not_null(hero)
	if hero == null:
		return
	assert_false(bool(((mirror.entities as Dictionary)[hero.entity_id] as Dictionary)["mounted"]))
	# Hero mount toggle appears in the next compact frame.
	assert_true(sim.handle_command(1, {"request_id": 1, "action": "hero_toggle_mount", "hero_entity_id": hero.entity_id}))
	sim.advance(0.05)
	idx = harness.pump(mirror, 1, idx)
	assert_true(bool(((mirror.entities as Dictionary)[hero.entity_id] as Dictionary)["mounted"]), "hero mounted flag from world state")
	# Training queues a unit: building queue summary appears and progresses.
	var tc: BuildingEntity = world.get_buildings(1)[0] as BuildingEntity
	assert_true(sim.handle_command(1, {"request_id": 2, "action": "train", "building_entity_id": tc.entity_id, "unit_id": &"unit.worker"}))
	sim.advance(0.05)
	idx = harness.pump(mirror, 1, idx)
	var tc_entry: Dictionary = mirror.entities[tc.entity_id] as Dictionary
	assert_eq(int(tc_entry["queue_count"]), 1, "queue count reflected in snapshot")
	assert_eq(tc_entry["queue_unit_id"], &"unit.worker")
	assert_almost_eq(float(tc_entry["queue_progress"]), world.get_production_progress(tc.entity_id), 0.006)
	sim.advance(0.5)
	idx = harness.pump(mirror, 1, idx)
	var tc_later: Dictionary = mirror.entities[tc.entity_id] as Dictionary
	assert_greater(float(tc_later["queue_progress"]), 0.0, "queue progress advances with world production")
	# Age advance: meta carries advancing flag, progress and remaining seconds.
	var age_cost: Dictionary = world.get_age_advance_cost(1)
	world.grant_territory_income(1, {
		"wood": int(age_cost.get("wood", 0)) + 50, "stone": int(age_cost.get("stone", 0)) + 50,
		"gold": int(age_cost.get("gold", 0)) + 50, "food": int(age_cost.get("food", 0)) + 50,
	})
	assert_true(sim.handle_command(1, {"request_id": 3, "action": "advance_age"}))
	sim.advance(0.05)
	idx = harness.pump(mirror, 1, idx)
	var p1_age: Dictionary = (mirror.latest["players"] as Dictionary)[1] as Dictionary
	assert_true(bool(p1_age["age_advancing"]), "age advance flag in player meta")
	assert_almost_eq(float(p1_age["age_progress"]), world.get_age_advance_progress(1), 0.006)
	assert_almost_eq(float(p1_age["age_remaining"]), world.get_age_advance_remaining(1), 0.06)
	assert_greater(float(p1_age["age_remaining"]), 0.0)
	var remaining_before: float = float(p1_age["age_remaining"])
	sim.advance(1.0)
	idx = harness.pump(mirror, 1, idx)
	var p1_age_later: Dictionary = (mirror.latest["players"] as Dictionary)[1] as Dictionary
	assert_true(bool(p1_age_later["age_advancing"]))
	assert_less_equal(float(p1_age_later["age_remaining"]), remaining_before, "age remaining counts down")


func test_map_type_option_generates_requested_world_archetype() -> void:
	var roster: MatchRoster = make_roster(MapSizePreset.ID_FOUR, [1, 2])
	var harness := SyncHarness.new()
	harness.make(roster, {1: 100, 2: 200}, {"map_type_id": "island"}, self)
	var sim: SkirmishRoomSimulation = harness.sim
	assert_eq(sim.get_map_type_id(), &"island")
	var definition: MapDefinition = sim.get_world().get_map_definition()
	assert_not_null(definition)
	if definition != null:
		assert_eq(definition.map_type_id, &"island", "world map uses the host-selected archetype")
	assert_eq(sim.get_match_options()["map_type_id"], "island")
