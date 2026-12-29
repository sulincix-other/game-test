extends "res://tests/framework/test_case.gd"
## Deterministic negative/fuzz corpus for Wars of Zurna's security validation
## surfaces: wire decoder, snapshot codecs, bridge sanitizers, chat/name/room
## sanitizers, reconnect tokens/pause state, rate-limit categories, server
## config and transport guards. Every case asserts strict rejection or a
## bounded canonical result without crashing.

const VALID_TOKEN: String = "0123456789abcdef0123456789abcdef"


func _valid_player_entry(wood: int = 200) -> Dictionary:
	return {
		"wood": wood, "stone": 100, "gold": 50, "food": 100,
		"age": &"age.outpost", "score": 10, "eliminated": false,
	}


func _valid_entity_entry(entity_id: int = 101) -> Dictionary:
	return SkirmishSnapshot.make_entity_entry(
		entity_id, &"unit", 1, &"unit.worker", Vector3(1.0, 0.0, -2.0),
		80.0, 100.0, &"idle", 1.0
	)


func _valid_snapshot(seq: int = 1) -> Dictionary:
	return SkirmishSnapshot.build(
		seq, seq, 0.1,
		{1: _valid_player_entry(), 2: _valid_player_entry(150)},
		[_valid_entity_entry(101), _valid_entity_entry(102)]
	)


func _wire_meta() -> Dictionary:
	return {
		"seq": 1, "tick": 1, "elapsed": 0.1, "viewer": 1, "base_seq": 0,
		"has_winner": false, "winner_player": 0, "winner_team": 0,
		"territory": false, "resource_upserts": [], "resource_removals": [],
	}


func _wire_state() -> Dictionary:
	return {
		"players": {
			1: {
				"wood": 120, "stone": 80, "gold": 40, "food": 90,
				"age": &"age.outpost", "score": 0, "eliminated": false,
				"pop_used": 2, "pop_cap": 10, "age_advancing": false,
				"age_progress": 0.0, "age_remaining": 0.0,
				"research_id": &"", "research_progress": 0.0, "research_remaining": 0.0,
			},
		},
		"entities": {
			101: {
				"id": 101, "kind": &"unit", "owner": 1, "def_id": &"unit.worker",
				"x": 1.0, "y": 0.0, "z": -2.0, "health": 80.0, "max_health": 100.0,
				"state": &"idle", "construction": 1.0, "yaw": 0.5, "mounted": false,
			},
			102: {
				"id": 102, "kind": &"building", "owner": 1, "def_id": &"building.campfire",
				"x": 2.0, "y": 0.0, "z": 3.0, "health": 100.0, "max_health": 100.0,
				"state": &"complete", "construction": 1.0, "yaw": 0.0,
				"queue_count": 1, "queue_unit_id": &"unit.worker", "queue_progress": 0.25,
			},
		},
		"sites": {},
	}


func _valid_wire_frame() -> Dictionary:
	var envelopes: Array[Dictionary] = SkirmishWire.encode(_wire_meta(), _wire_state(), {})
	assert_true(not envelopes.is_empty(), "fixture wire frame encodes")
	return envelopes[0]


func _valid_wire_header_payload() -> Dictionary:
	var header: Dictionary = SkirmishWire.validate_envelope(_valid_wire_frame())
	assert_false(header.is_empty(), "fixture wire header validates")
	return header


func _mutate_byte(data: PackedByteArray, index: int, value: int) -> PackedByteArray:
	var copy: PackedByteArray = data.duplicate()
	copy[index] = value
	return copy


func _assert_snapshot_rejected(raw: Variant, label: String) -> void:
	var parsed: Dictionary = SkirmishSnapshot.parse(raw)
	assert_true(parsed.is_empty(), "snapshot must reject: " + label)


func _assert_settings_rejected(raw: Dictionary, label: String) -> void:
	var safe: Dictionary = SkirmishBridgeSanitizer.sanitize_settings(raw)
	assert_true(safe.is_empty(), "settings must reject: " + label)


func _assert_event_rejected(raw: Variant, label: String) -> void:
	var safe: Dictionary = SkirmishSnapshot.sanitize_event(raw)
	assert_true(safe.is_empty(), "event must reject: " + label)


func _assert_wire_decode_rejected(
	meta: Dictionary, payload: PackedByteArray, base_state: Dictionary, label: String
) -> void:
	var result: Dictionary = SkirmishWire.decode_payload(meta, payload, base_state)
	assert_false(bool(result.get("ok", false)), "wire decode must reject: " + label)
	assert_true(result.get("error", null) is StringName, "wire rejection carries StringName error: " + label)


# --- Rate limiter matrix -------------------------------------------------------

func test_command_rate_limiter_category_matrix_bounds_and_validation() -> void:
	var limiter := CommandRateLimiter.new(2, 1.0)
	assert_eq(limiter.get_tracked_key_count(), 0)
	assert_true(limiter.allow_in_category(7, &"lobby", 10.0))
	assert_true(limiter.allow_in_category(7, &"lobby", 10.1))
	assert_false(limiter.allow_in_category(7, &"lobby", 10.2), "lobby budget exhausted for peer 7")
	assert_true(limiter.allow_in_category(7, &"match", 10.2), "match category keeps its own budget")
	assert_true(limiter.allow_in_category(7, &"match", 10.2))
	assert_false(limiter.allow_in_category(7, &"match", 10.2))
	assert_true(limiter.allow_in_category(8, &"lobby", 10.2), "peer 8 has an independent budget")
	assert_eq(limiter.get_recent_count_in_category(7, &"lobby", 10.2), 2)
	assert_eq(limiter.get_recent_count_in_category(7, &"match", 10.2), 2)
	assert_eq(limiter.get_recent_count(7, 10.2), 0, "default category stays isolated")
	# Non-finite clocks are rejected without creating/recording state.
	assert_false(limiter.allow_in_category(9, &"lobby", NAN))
	assert_false(limiter.allow_in_category(9, &"lobby", INF))
	assert_false(limiter.allow_in_category(9, &"lobby", -INF))
	assert_eq(limiter.get_recent_count_in_category(9, &"lobby", 0.0), 0)
	assert_false(limiter.allow_in_category(9, &"lobby", -INF), "still no state after invalid clocks")
	# Reset scopes: category-only reset and full peer reset.
	limiter.reset_category(7, &"lobby")
	assert_true(limiter.allow_in_category(7, &"lobby", 10.3), "category reset frees only that category")
	assert_false(limiter.allow_in_category(7, &"match", 10.3), "other categories stay exhausted")
	limiter.reset(7)
	assert_true(limiter.allow_in_category(7, &"match", 10.3))
	assert_true(limiter.allow_in_category(7, &"lobby", 10.3))
	limiter.clear_category(&"lobby")
	assert_eq(limiter.get_recent_count_in_category(7, &"lobby", 10.3), 0)
	assert_eq(limiter.get_recent_count_in_category(7, &"match", 10.3), 1)
	limiter.clear()
	assert_eq(limiter.get_recent_count_in_category(7, &"match", 10.3), 0)
	# Window refill and default alias category.
	var strict := CommandRateLimiter.new(1, 0.5)
	assert_true(strict.allow(3, 1.5))
	assert_false(strict.allow_in_category(3, CommandRateLimiter.DEFAULT_CATEGORY, 1.9))
	assert_true(strict.allow(3, 2.0), "window slides at the boundary")
	# Bounded key table per category: oldest key evicted first.
	var bounded := CommandRateLimiter.new(1, 10.0)
	for key: int in range(1, CommandRateLimiter.MAX_TRACKED_KEYS + 1):
		assert_true(bounded.allow(key, 0.0))
	assert_eq(bounded.get_tracked_key_count(), CommandRateLimiter.MAX_TRACKED_KEYS)
	assert_true(bounded.allow(10001, 0.0))
	assert_eq(bounded.get_tracked_key_count(), CommandRateLimiter.MAX_TRACKED_KEYS)
	assert_eq(bounded.get_recent_count(1, 0.0), 0, "oldest key evicted")
	assert_eq(bounded.get_recent_count(2, 0.0), 1, "newer key retained")
	for index: int in range(CommandRateLimiter.MAX_TRACKED_KEYS + 10):
		assert_true(bounded.allow_in_category(20000 + index, &"ack", 0.0))
	assert_eq(bounded.get_tracked_key_count(&"ack"), CommandRateLimiter.MAX_TRACKED_KEYS)
	# Constructor clamps invalid budgets/windows.
	var clamped := CommandRateLimiter.new(-5, NAN)
	assert_eq(clamped.get_max_requests_per_second(), 1)
	assert_eq(clamped.get_window_seconds(), CommandRateLimiter.DEFAULT_WINDOW_SECONDS)
	assert_true(clamped.allow(1, 0.0))
	assert_false(clamped.allow(1, 0.0))
	assert_eq(clamped.get_recent_count(1, NAN), 0)


# --- Wire decoder --------------------------------------------------------------

func test_skirmish_wire_envelope_and_decode_negative_corpus() -> void:
	var frame: Dictionary = _valid_wire_frame()
	var bytes: PackedByteArray = frame["f"] as PackedByteArray
	var header: Dictionary = _valid_wire_header_payload()
	var payload: PackedByteArray = header["payload"] as PackedByteArray
	var valid_decode: Dictionary = SkirmishWire.decode_payload(header, payload, {})
	assert_true(bool(valid_decode.get("ok", false)), "fixture payload decodes")

	# Envelope shape/type rejection.
	var bad_envelopes: Array = [
		null, "skirmish2", [], {}, {"kind": "skirmish2", "v": 1},
		{"kind": "skirmish2", "v": 1, "f": bytes, "extra": 1},
		{"kind": "other", "v": 1, "f": bytes},
		{"kind": 2, "v": 1, "f": bytes},
		{"kind": "skirmish2", "v": 0, "f": bytes},
		{"kind": "skirmish2", "v": 2, "f": bytes},
		{"kind": "skirmish2", "v": "1", "f": bytes},
		{"kind": "skirmish2", "v": 1, "f": "not-bytes"},
		{"kind": "skirmish2", "v": 1, "f": PackedByteArray()},
		{"kind": "skirmish2", "v": 1, "f": bytes.slice(0, SkirmishWire.HEADER_BYTES - 1)},
		{"kind": "skirmish2", "v": 1, "f": PackedByteArray()},
	]
	var oversized_frame: PackedByteArray = bytes.duplicate()
	oversized_frame.resize(SkirmishWire.MAX_FRAME_BYTES + 1)
	bad_envelopes.append({"kind": "skirmish2", "v": 1, "f": oversized_frame})
	for index: int in range(bad_envelopes.size()):
		assert_true(SkirmishWire.validate_envelope(bad_envelopes[index]).is_empty(), "envelope case %d rejected" % index)
	assert_eq(SkirmishWire.validate_envelope({"kind": "skirmish2", "v": 1, "f": bytes}).get("viewer"), 1)

	# Header field rejection: magic, version, reserved flags, viewer, seq,
	# chunk bounds, delta/base consistency and winner fields.
	var bad_headers: Array[PackedByteArray] = []
	bad_headers.append(_mutate_byte(bytes, 0, 0x00))
	bad_headers.append(_mutate_byte(bytes, 1, 2))
	bad_headers.append(_mutate_byte(bytes, 2, 0x20))
	bad_headers.append(_mutate_byte(bytes, 2, SkirmishWire.FLAG_DELTA))
	bad_headers.append(_mutate_byte(bytes, 3, 9))
	bad_headers.append(_mutate_byte(bytes, 20, 1))
	bad_headers.append(_mutate_byte(bytes, 21, 0))
	bad_headers.append(_mutate_byte(bytes, 21, SkirmishWire.MAX_CHUNKS + 1))
	bad_headers.append(_mutate_byte(bytes, 22, 1))
	bad_headers.append(_mutate_byte(bytes, 22, 2))
	bad_headers.append(_mutate_byte(bytes, 23, 9))
	var zero_seq: PackedByteArray = bytes.duplicate()
	zero_seq.fill(0)
	# Build explicit zero-seq header directly.
	zero_seq = bytes.duplicate()
	zero_seq[4] = 0
	zero_seq[5] = 0
	zero_seq[6] = 0
	zero_seq[7] = 0
	bad_headers.append(zero_seq)
	var bad_winner_flag: PackedByteArray = _mutate_byte(bytes, 22, 9)
	bad_winner_flag[2] = SkirmishWire.FLAG_WINNER
	bad_headers.append(bad_winner_flag)
	var delta_no_base: PackedByteArray = bytes.duplicate()
	delta_no_base[2] = SkirmishWire.FLAG_DELTA
	bad_headers.append(delta_no_base)
	for index: int in range(bad_headers.size()):
		var raw: Dictionary = {"kind": "skirmish2", "v": 1, "f": bad_headers[index]}
		assert_true(SkirmishWire.validate_envelope(raw).is_empty(), "header case %d rejected" % index)

	# Payload decoding failures: empty/truncated/trailing/oversized/table junk.
	_assert_wire_decode_rejected(header, PackedByteArray(), {}, "empty payload")
	_assert_wire_decode_rejected(header, payload.slice(0, 0), {}, "zero payload")
	_assert_wire_decode_rejected(header, payload.slice(0, payload.size() - 1), {}, "truncated payload")
	var trailing: PackedByteArray = payload.duplicate()
	trailing.append(0)
	_assert_wire_decode_rejected(header, trailing, {}, "trailing byte")
	var huge_payload: PackedByteArray = PackedByteArray()
	huge_payload.resize(SkirmishWire.MAX_CHUNK_BYTES * SkirmishWire.MAX_CHUNKS + 1)
	assert_eq(
		SkirmishWire.decode_payload(header, huge_payload, {})["error"],
		&"payload_too_large",
		"payload over chunk-cap budget rejected"
	)
	_assert_wire_decode_rejected({}, PackedByteArray([0xFF, 0xFF, 0xFF]), {}, "garbage bytes")
	_assert_wire_decode_rejected(
		header, PackedByteArray([SkirmishWire.MAX_STRINGS + 1]), {}, "oversized string table count"
	)
	_assert_wire_decode_rejected(header, PackedByteArray([1, 0]), {}, "zero-length string entry")
	_assert_wire_decode_rejected(header, PackedByteArray([1, 65]), {}, "string entry over 64 bytes")
	_assert_wire_decode_rejected(header, PackedByteArray([1, 1, 0x41]), {}, "non-canonical uppercase string")
	_assert_wire_decode_rejected(header, PackedByteArray([1, 1, 0x21]), {}, "control char string entry")
	_assert_wire_decode_rejected(header, PackedByteArray([1, 1, 0x61]), {}, "missing player section")
	var delta_meta: Dictionary = header.duplicate(true)
	delta_meta["delta"] = true
	_assert_wire_decode_rejected(delta_meta, payload, {}, "delta without base state")
	_assert_wire_decode_rejected(
		{"delta": true, "extended": true}, payload,
		{"players": {1: _valid_player_entry()}}, "delta payload against malformed frame"
	)

	# Deterministic byte-mutation sweep over the header and payload: every
	# result is a valid rejection or a bounded canonical state.
	for index: int in range(bytes.size()):
		for value: int in [0x00, 0x7F, 0x80, 0xFF]:
			var mutated: PackedByteArray = _mutate_byte(bytes, index, value)
			var result: Dictionary = SkirmishWire.validate_envelope({"kind": "skirmish2", "v": 1, "f": mutated})
			if not result.is_empty():
				assert_true(int(result["seq"]) >= 1, "mutated header seq bounded")
				assert_true(int(result["viewer"]) <= SkirmishWire.MAX_PLAYERS, "mutated viewer bounded")
	for index: int in range(payload.size()):
		for value: int in [0x00, 0xFF]:
			var mutated_payload: PackedByteArray = _mutate_byte(payload, index, value)
			var decoded: Dictionary = SkirmishWire.decode_payload(header, mutated_payload, {})
			assert_true(decoded.has("ok"), "payload mutation %d/%d returns result" % [index, value])
			if bool(decoded.get("ok", false)):
				var state: Dictionary = decoded["state"] as Dictionary
				assert_true((state["players"] as Dictionary).size() <= SkirmishWire.MAX_PLAYERS)
				assert_true((state["entities"] as Dictionary).size() <= SkirmishWire.MAX_ENTITIES)

	# Delta decode with non-finite base fields must not crash or emit non-finite
	# canonical state values.
	var base_state: Dictionary = valid_decode["state"] as Dictionary
	var next_state: Dictionary = _wire_state().duplicate(true)
	(next_state["players"] as Dictionary)[1]["wood"] = 140
	var delta_envs: Array[Dictionary] = SkirmishWire.encode(
		{"seq": 2, "tick": 2, "elapsed": 0.2, "viewer": 1, "base_seq": 1, "has_winner": false,
		 "winner_player": 0, "winner_team": 0, "territory": false,
		 "resource_upserts": [], "resource_removals": []},
		next_state, base_state
	)
	assert_true(not delta_envs.is_empty())
	var delta_header: Dictionary = SkirmishWire.validate_envelope(delta_envs[0])
	var hostile_base: Dictionary = {
		"players": {1: {"wood": NAN, "stone": INF, "gold": -INF, "food": 1e300, "age": 42, "score": NAN, "eliminated": true}},
		"entities": {101: {"id": 101, "kind": &"unit", "owner": 1, "def_id": &"unit.worker",
			"x": NAN, "y": INF, "z": -INF, "health": NAN, "max_health": INF,
			"state": &"idle", "construction": NAN}},
		"sites": {},
	}
	var delta_decoded: Dictionary = SkirmishWire.decode_payload(
		delta_header, delta_header["payload"] as PackedByteArray, hostile_base
	)
	assert_true(delta_decoded.has("ok"), "hostile base state decode returns structured result")
	if bool(delta_decoded.get("ok", false)):
		var merged: Dictionary = delta_decoded["state"] as Dictionary
		for raw_pid: Variant in (merged["players"] as Dictionary).keys():
			var p: Dictionary = (merged["players"] as Dictionary)[raw_pid] as Dictionary
			assert_true(is_finite(float(p["wood"])), "merged wood stays finite")


# --- Legacy snapshot + event codecs -------------------------------------------

func test_skirmish_snapshot_strict_rejection_matrix() -> void:
	var base: Dictionary = _valid_snapshot()
	assert_false(SkirmishSnapshot.parse(base).is_empty(), "fixture snapshot parses")
	assert_true(SkirmishSnapshot.parse(null).is_empty())
	assert_true(SkirmishSnapshot.parse("snapshot").is_empty())
	assert_true(SkirmishSnapshot.parse([]).is_empty())
	assert_true(SkirmishSnapshot.parse({}).is_empty())

	var bad: Dictionary = base.duplicate(true)
	bad["kind"] = &"skirmish"
	_assert_snapshot_rejected(bad, "StringName kind is not a canonical String")
	bad = base.duplicate(true)
	bad["kind"] = 7
	_assert_snapshot_rejected(bad, "integer kind")
	bad = base.duplicate(true)
	bad["extra"] = 1
	_assert_snapshot_rejected(bad, "extra top-level key")
	bad = base.duplicate(true)
	bad.erase("players")
	_assert_snapshot_rejected(bad, "missing top-level key")
	for mutation: Array in [
		["seq", 0], ["seq", -1], ["seq", SkirmishSnapshot.MAX_ID + 1], ["seq", 1.5],
		["seq", "1"], ["seq", true],
		["tick", -1], ["tick", SkirmishSnapshot.MAX_ID + 1], ["tick", 1.5],
		["elapsed", NAN], ["elapsed", INF], ["elapsed", -0.1], ["elapsed", "0.1"],
		["winner_player_id", -1], ["winner_player_id", 9], ["winner_player_id", "1"],
		["winner_team_id", -1], ["winner_team_id", 9], ["winner_team_id", 1.5],
		["players", []], ["players", "bad"], ["players", {}],
		["entities", "bad"], ["entities", {}],
	]:
		bad = base.duplicate(true)
		bad[String(mutation[0])] = mutation[1]
		_assert_snapshot_rejected(bad, "top-level %s=%s" % [String(mutation[0]), str(mutation[1])])
	bad = base.duplicate(true)
	(bad["players"] as Dictionary)["1"] = _valid_player_entry()
	_assert_snapshot_rejected(bad, "string player key")
	bad = base.duplicate(true)
	(bad["players"] as Dictionary)[1.0] = _valid_player_entry()
	_assert_snapshot_rejected(bad, "float player key")
	bad = base.duplicate(true)
	(bad["players"] as Dictionary)[true] = _valid_player_entry()
	_assert_snapshot_rejected(bad, "bool player key")
	var too_many_players: Dictionary = {}
	for pid: int in range(1, SkirmishSnapshot.MAX_PLAYERS + 2):
		too_many_players[pid] = _valid_player_entry()
	bad = base.duplicate(true)
	bad["players"] = too_many_players
	_assert_snapshot_rejected(bad, "oversized player table")
	for pid: int in [0, 9]:
		bad = base.duplicate(true)
		(bad["players"] as Dictionary)[pid] = _valid_player_entry()
		_assert_snapshot_rejected(bad, "player id %d out of range" % pid)
	bad = base.duplicate(true)
	(bad["players"] as Dictionary)[1]["extra"] = 1
	_assert_snapshot_rejected(bad, "player extra key")
	bad = base.duplicate(true)
	(bad["players"] as Dictionary)[1].erase("wood")
	_assert_snapshot_rejected(bad, "player missing key")
	for field_mutation: Array in [
		["wood", -1], ["wood", 1.5], ["wood", "10"], ["wood", NAN], ["wood", INF],
		["wood", SkirmishSnapshot.MAX_STAT + 1],
		["stone", &"1"], ["gold", true], ["food", []],
		["age", ""], ["age", "!!!"], ["age", 42], ["age", "A".repeat(70)],
		["score", -1], ["score", NAN], ["score", SkirmishSnapshot.MAX_STAT + 1],
		["eliminated", 1], ["eliminated", "false"],
	]:
		bad = base.duplicate(true)
		(bad["players"] as Dictionary)[1][String(field_mutation[0])] = field_mutation[1]
		_assert_snapshot_rejected(bad, "player field %s=%s" % [String(field_mutation[0]), str(field_mutation[1])])

	var over_entities: Array = []
	for index: int in range(SkirmishSnapshot.MAX_ENTITIES + 1):
		over_entities.append(_valid_entity_entry(1000 + index))
	bad = base.duplicate(true)
	bad["entities"] = over_entities
	_assert_snapshot_rejected(bad, "oversized entity array")
	bad = base.duplicate(true)
	(bad["entities"] as Array).append("not-a-dict")
	_assert_snapshot_rejected(bad, "non-dictionary entity")
	for field_mutation: Array in [
		["extra", 1], ["id", 0], ["id", -1], ["id", 102], ["id", 1.5], ["id", "101"],
		["id", SkirmishSnapshot.MAX_ID + 1],
		["kind", "hero"], ["kind", 42], ["owner", -1], ["owner", 9], ["owner", "1"],
		["def_id", ""], ["def_id", "!!!"], ["def_id", 42], ["def_id", "a".repeat(SkirmishSnapshot.MAX_ID_TEXT + 1)],
		["x", NAN], ["x", INF], ["x", 1024.1], ["x", "1"], ["y", -INF], ["z", NAN],
		["max_health", 0.0], ["max_health", -1.0], ["max_health", NAN],
		["max_health", INF], ["max_health", SkirmishSnapshot.MAX_HEALTH + 1.0],
		["health", -0.1], ["health", NAN], ["health", 101.0], ["health", "50"],
		["construction", -0.1], ["construction", 1.1], ["construction", NAN],
		["state", 42], ["state", "bad id!"],
	]:
		bad = base.duplicate(true)
		(bad["entities"] as Array)[0][String(field_mutation[0])] = field_mutation[1]
		_assert_snapshot_rejected(bad, "entity field %s=%s" % [String(field_mutation[0]), str(field_mutation[1])])
	# Borderline valid values still parse (no accidental over-tightening).
	var edge: Dictionary = base.duplicate(true)
	(edge["players"] as Dictionary)[1]["wood"] = 0
	(edge["players"] as Dictionary)[1]["score"] = SkirmishSnapshot.MAX_STAT
	(edge["entities"] as Array)[0]["x"] = -SkirmishSnapshot.MAX_COORD
	(edge["entities"] as Array)[0]["health"] = 0.0
	(edge["entities"] as Array)[0]["construction"] = 0.0
	var parsed_edge: Dictionary = SkirmishSnapshot.parse(edge)
	assert_false(parsed_edge.is_empty(), "boundary snapshot parses")
	# parse_wire rejects malformed legacy and malformed compact envelopes.
	assert_true(SkirmishSnapshot.parse_wire({"kind": "skirmish"}).is_empty())
	assert_true(SkirmishSnapshot.parse_wire({"kind": "skirmish2", "v": 1, "f": "bad"}).is_empty())
	assert_true(SkirmishSnapshot.parse_wire(42).is_empty())


func test_skirmish_event_and_bridge_event_batch_rejections() -> void:
	_assert_event_rejected(null, "null event")
	_assert_event_rejected("event", "string event")
	_assert_event_rejected([], "array event")
	_assert_event_rejected({}, "empty event")
	var valid: Dictionary = {"seq": 1, "tick": 1, "type": &"unit_trained", "entity_id": 5, "owner": 1, "def_id": &"unit.worker"}
	assert_false(SkirmishSnapshot.sanitize_event(valid).is_empty(), "fixture event valid")
	for bad_event: Dictionary in [
		{"seq": 0, "tick": 1, "type": &"unit_trained", "entity_id": 5, "owner": 1, "def_id": &"unit.worker"},
		{"seq": -1, "tick": 1, "type": &"unit_trained", "entity_id": 5, "owner": 1, "def_id": &"unit.worker"},
		{"seq": 1.5, "tick": 1, "type": &"unit_trained", "entity_id": 5, "owner": 1, "def_id": &"unit.worker"},
		{"seq": 1, "tick": -1, "type": &"unit_trained", "entity_id": 5, "owner": 1, "def_id": &"unit.worker"},
		{"seq": 1, "tick": NAN, "type": &"unit_trained", "entity_id": 5, "owner": 1, "def_id": &"unit.worker"},
		{"seq": 1, "tick": 1, "type": 5, "entity_id": 5, "owner": 1, "def_id": &"unit.worker"},
		{"seq": 1, "tick": 1, "type": "unknown_event", "entity_id": 5},
		{"seq": 1, "tick": 1, "type": &"unit_trained", "entity_id": 5, "owner": 1, "def_id": &"unit.worker", "extra": 1},
		{"seq": 1, "tick": 1, "type": &"unit_trained", "entity_id": 0, "owner": 1, "def_id": &"unit.worker"},
		{"seq": 1, "tick": 1, "type": &"unit_trained", "entity_id": 5, "owner": 0, "def_id": &"unit.worker"},
		{"seq": 1, "tick": 1, "type": &"unit_trained", "entity_id": 5, "owner": 9, "def_id": &"unit.worker"},
		{"seq": 1, "tick": 1, "type": &"unit_trained", "entity_id": 5, "owner": 1, "def_id": &"!!!"},
		{"seq": 1, "tick": 1, "type": &"unit_trained", "entity_id": 5, "owner": 1, "def_id": "x".repeat(SkirmishSnapshot.MAX_ID_TEXT + 1)},
		{"seq": 1, "tick": 1, "type": &"building_placed", "entity_id": 5, "owner": 1, "def_id": &"building.campfire", "x": NAN, "y": 0.0, "z": 0.0},
		{"seq": 1, "tick": 1, "type": &"building_placed", "entity_id": 5, "owner": 1, "def_id": &"building.campfire", "x": 0.0, "y": INF, "z": 0.0},
		{"seq": 1, "tick": 1, "type": &"building_placed", "entity_id": 5, "owner": 1, "def_id": &"building.campfire"},
		{"seq": 1, "tick": 1, "type": &"match_ended", "winner_player_id": 9, "winner_team_id": 0},
		{"seq": 1, "tick": 1, "type": &"match_ended", "winner_player_id": -1, "winner_team_id": 0},
		{"seq": 1, "tick": 1, "type": &"hero_mount_changed", "owner": 1, "mounted": 1},
		{"seq": 1, "tick": 1, "type": &"hero_leveled_up", "owner": 1, "level": 0},
		{"seq": 1, "tick": 1, "type": &"tree_felled", "node_id": 9, "x": NAN, "y": 0.0, "z": 0.0},
		{"seq": 1, "tick": 1, "type": &"animal_killed", "node_id": 9, "x": 0.0, "y": 0.0, "z": 0.0},
		{"seq": 1, "tick": 1, "type": &"site_captured", "site_id": "", "owner_team": 0, "capturing_team": 0},
		{"seq": 1, "tick": 1, "type": &"unit_converted", "entity_id": 1, "from_owner": 0, "to_owner": 1},
	]:
		_assert_event_rejected(bad_event, "event %s" % str(bad_event.get("type", &"")))
	# Oversized event key count rejected before per-type checks.
	var bloated: Dictionary = valid.duplicate(true)
	for index: int in range(SkirmishSnapshot.EVENT_MAX_KEYS):
		bloated["extra_%d" % index] = index
	_assert_event_rejected(bloated, "event exceeding max keys")
	# Wire batch sanitizer: skips malformed entries, caps at 16 per packet.
	var batch: Array = ["bad", 42, {}, valid]
	for index: int in range(40):
		var extra: Dictionary = valid.duplicate(true)
		extra["seq"] = 100 + index
		batch.append(extra)
	var safe_batch: Array = SkirmishBridgeSanitizer.sanitize_events(batch)
	assert_eq(safe_batch.size(), SkirmishSnapshot.MAX_EVENTS_PER_PACKET, "event batch capped at 16")
	for entry: Variant in safe_batch:
		assert_false(SkirmishSnapshot.sanitize_event(entry).is_empty(), "batch entries sanitized")
	assert_eq(SkirmishBridgeSanitizer.sanitize_events(["bad", {}, null]).size(), 0)


# --- Bridge sanitizers: settings, summaries, chat entries ---------------------

func test_bridge_sanitizer_settings_room_summary_and_chat_entries() -> void:
	_assert_settings_rejected({}, "empty settings")
	_assert_settings_rejected({"bogus": 1}, "unknown key")
	_assert_settings_rejected({1: "seed"}, "non-string key")
	_assert_settings_rejected({true: 1}, "bool key")
	var over_keys: Dictionary = {
		"map_size": "four", "seed": 42, "team_mode": "ffa", "add_ai": false,
		"starting_age_id": "age.outpost", "map_type_id": "mainland",
		"fog_of_war_enabled": true, "fog_start_explored": false,
		"auto_attack_enabled": true, "heroes_enabled": false,
		"combat_morale_enabled": false, "territory_enabled": false,
		"territory_time_limit": 600, "territory_score_target": 100,
		"match_time_limit_seconds": 0, "score_target": 50, "remove_ai": 2,
	}
	assert_true(over_keys.size() > SkirmishBridgeSanitizer.MAX_SETTINGS_KEYS)
	_assert_settings_rejected(over_keys, "more than max settings keys")
	for text_case: Array in [
		["map_size", ""], ["map_size", "   "], ["map_size", "\u0001"], ["map_size", "a".repeat(33)],
		["map_size", 42], ["size_id", "x\u0085y"], ["size_id", "x\u202ey"],
		["team_mode", "bad\nvalue"], ["team_mode", null], ["map_type_id", "x".repeat(33)],
		["starting_age_id", ""], ["starting_age_id", "A".repeat(33)],
	]:
		_assert_settings_rejected({String(text_case[0]): text_case[1]}, "settings text %s" % String(text_case[0]))
	for seed_case: Variant in [NAN, INF, -INF, -1, MatchRoster.MAX_SEED + 1, 1.5, "42", true, null]:
		_assert_settings_rejected({"seed": seed_case}, "seed value %s" % str(seed_case))
	for bool_key: String in [
		"add_ai", "fog_of_war_enabled", "fog_start_explored", "auto_attack_enabled",
		"heroes_enabled", "combat_morale_enabled", "territory_enabled",
	]:
		_assert_settings_rejected({bool_key: 1}, "%s non-bool" % bool_key)
	for limit_key: String in ["territory_time_limit", "match_time_limit_seconds"]:
		for value: Variant in [NAN, INF, -INF, -1, "600", true, null]:
			_assert_settings_rejected({limit_key: value}, "%s=%s" % [limit_key, str(value)])
	for score_key: String in ["territory_score_target", "score_target"]:
		for value: Variant in [NAN, INF, -INF, -1, 0, "5", true, null]:
			_assert_settings_rejected({score_key: value}, "%s=%s" % [score_key, str(value)])
	for value: Variant in [-1, 2, 3.5, 0.25, 501, NAN, INF, -INF, "5", "5x", true, null]:
		_assert_settings_rejected({"starting_resources_multiplier": value}, "starting_resources_multiplier=%s" % str(value))
	for value: Variant in [0, 0.5, 1, 5, 50, 500]:
		var mult_clean: Dictionary = SkirmishBridgeSanitizer.sanitize_settings({"starting_resources_multiplier": value})
		assert_almost_eq(float(mult_clean.get("starting_resources_multiplier", -1.0)), float(value), 0.000001)
	for slot_key: String in ["remove_ai", "cycle_team"]:
		for slot_value: Variant in [0, 9, -1, "abc", "1.5", 1.0, true, null]:
			_assert_settings_rejected({slot_key: slot_value}, "%s=%s" % [slot_key, str(slot_value)])
	for slots: Variant in [
		{}, [], "bad", null,
		{1: "bad"}, {0: {"kind": "ai"}}, {9: {"kind": "ai"}}, {true: {"kind": "ai"}},
		{1: {}}, {1: {"unknown": 1}}, {1: {"kind": "ai", "kind_extra": 1, "x": 1, "y": 1, "z": 1, "w": 1}},
		{1: {"kind": ""}}, {1: {"kind": "bad\nkind"}}, {1: {"kind": "a".repeat(17)}},
		{1: {"nation_id": ""}}, {1: {"nation_id": 5}}, {1: {"nation_id": "x".repeat(33)}},
		{1: {"team_id": 0}}, {1: {"team_id": 9}}, {1: {"team_id": "1"}}, {1: {"team_id": 1.0}},
		{1: {"cycle_team": 1}}, {1: {"team_id": 1, "cycle_team": true}},
	]:
		_assert_settings_rejected({"slots": slots}, "slots %s" % str(slots))
	var many_slots: Dictionary = {}
	for slot: int in range(9):
		many_slots[slot] = {"kind": "ai"}
	_assert_settings_rejected({"slots": many_slots}, "slots exceeding MAX_SLOTS_KEYS")
	var valid_settings: Dictionary = SkirmishBridgeSanitizer.sanitize_settings({
		"map_size": "  four  ", "seed": 42, "team_mode": "ffa",
		"slots": {"2": {"kind": "ai", "nation_id": "nation.aurelith", "team_id": 1}},
		"remove_ai": "3", "territory_time_limit": 0, "score_target": 100,
	})
	assert_eq(valid_settings["map_size"], "four")
	assert_eq(int(valid_settings["seed"]), 42)
	assert_true((valid_settings["slots"] as Dictionary).has(2))
	var unknown_keys_settings: Dictionary = SkirmishBridgeSanitizer.sanitize_settings({"bogus": 1, "seed": 7})
	assert_true(unknown_keys_settings.is_empty(), "unknown key never silently dropped")

	# Room summary/list: strict room id, whitelisted state, safe numeric/text
	# coercion, bounded names and list length.
	var dirty_list: Array = [
		{"room_id": "room-1", "name": "  Bad\u0001\u0085\u202eName  ", "state": &"in_match",
		 "mode": "skirmish", "max_players": NAN, "player_count": INF, "host_peer_id": NAN,
		 "created_order": "bad", "player_names": ["A".repeat(40), 5, "B\u0085C", "D\u202eE"],
		 "size_id": 5, "starting_age_id": "\u0001bad", "map_type_id": "x".repeat(80),
		 "extra": "drop-me"},
		{"room_id": "Room-2", "name": "Upper"}, {"room_id": "room 3"}, {"room_id": "a".repeat(33)},
		{"room_id": 9}, {"room_id": "room-4", "state": "bogus_state"},
		{"room_id": "room-5", "state": 7, "players": "ignored"},
		"not-a-dict", 42,
	]
	var cleaned_list: Array = SkirmishBridgeSanitizer.sanitize_room_list(dirty_list)
	assert_eq(cleaned_list.size(), 3, "invalid room summaries skipped")
	var first: Dictionary = cleaned_list[0] as Dictionary
	assert_eq(first["room_id"], "room-1")
	assert_eq(first["name"], "Bad Name")
	assert_false(first.has("extra"))
	assert_eq(first["mode"], &"skirmish")
	assert_eq(first["state"], &"in_match")
	assert_eq(first["max_players"], 2)
	assert_eq(first["player_count"], 0)
	assert_eq(first["host_peer_id"], 0)
	assert_eq(first["created_order"], 0)
	assert_eq(first["size_id"], "duel", "invalid size falls back to valid 2-player map size")
	assert_eq(first["starting_age_id"], "bad")
	assert_almost_eq(float(first.get("starting_resources_multiplier", -1.0)), 1.0, 0.000001)
	assert_eq(first["map_type_id"], "x".repeat(32))
	assert_almost_eq(float(SkirmishBridgeSanitizer.sanitize_room_summary(
		{"room_id": "room-7", "starting_resources_multiplier": 5})["starting_resources_multiplier"]), 5.0, 0.000001)
	assert_almost_eq(float(SkirmishBridgeSanitizer.sanitize_room_summary(
		{"room_id": "room-8", "starting_resources_multiplier": 7})["starting_resources_multiplier"]), 1.0, 0.000001)
	assert_eq(first["player_names"], ["A".repeat(24), "Player", "B C", "D E"] as Array)
	var second: Dictionary = cleaned_list[1] as Dictionary
	assert_eq(second["room_id"], "room-4")
	assert_eq(second["state"], &"waiting")
	assert_eq(second["mode"], &"skirmish")
	var third: Dictionary = cleaned_list[2] as Dictionary
	assert_eq(third["room_id"], "room-5")
	assert_eq(third["state"], &"waiting")
	var big_list: Array = []
	for index: int in range(SkirmishBridgeSanitizer.MAX_ROOMS_PAYLOAD + 20):
		big_list.append({"room_id": "room-%d" % index})
	assert_eq(SkirmishBridgeSanitizer.sanitize_room_list(big_list).size(), SkirmishBridgeSanitizer.MAX_ROOMS_PAYLOAD)
	assert_true(String(SkirmishBridgeSanitizer.sanitize_room_summary({})["room_id"]).is_empty())

	# Chat entries/code sanitizer matrix.
	var valid_entry: Dictionary = ChatPolicy.make_entry(1, &"global", 1, "Alice", 1, "hello", 100)
	var entries: Array = [
		"bad", 42, {}, {"channel": &"global", "text": 5},
		valid_entry.duplicate(true),
		valid_entry.duplicate(true),
		{"id": 0, "channel": &"global", "sender_slot": 1, "sender_name": "A", "team_id": 0, "text": "zero", "timestamp_ms": 0},
	]
	for index: int in range(80):
		entries.append(ChatPolicy.make_entry(10 + index, &"global", 1, "A", 0, "line %d" % index, index))
		entries.append(ChatPolicy.make_entry(10 + index, &"global", 1, "A", 0, "dupe %d" % index, index))
	var safe_entries: Array = SkirmishBridgeSanitizer.sanitize_chat_entries(entries)
	assert_eq(safe_entries.size(), ChatPolicy.MAX_HISTORY_ENTRIES)
	var seen_ids: Dictionary = {}
	for raw_entry: Variant in safe_entries:
		var entry: Dictionary = raw_entry as Dictionary
		var entry_id: int = int(entry["id"])
		if entry_id > 0:
			assert_false(seen_ids.has(entry_id), "duplicate positive chat ids dropped")
			seen_ids[entry_id] = true
		assert_true(ChatPolicy.is_valid_entry(entry), "sanitized chat entries valid")
	assert_eq(SkirmishBridgeSanitizer.sanitize_chat_entries([]).size(), 0)
	assert_eq(SkirmishBridgeSanitizer.sanitize_chat_code("Rate Limited!"), &"ratelimited")
	assert_eq(SkirmishBridgeSanitizer.sanitize_chat_code("  TOO_LONG_! \u0001"), &"too_long_")
	assert_eq(SkirmishBridgeSanitizer.sanitize_chat_code("x".repeat(80)).length(), 32)
	assert_eq(SkirmishBridgeSanitizer.sanitize_chat_code(42), &"")
	assert_eq(SkirmishBridgeSanitizer.sanitize_chat_code(null), &"")


# --- Chat policies, history and relay -----------------------------------------

func test_chat_policy_history_and_relay_negative_corpus() -> void:
	assert_true(ChatPolicy.sanitize_entry(null).is_empty())
	assert_true(ChatPolicy.sanitize_entry("x").is_empty())
	assert_true(ChatPolicy.sanitize_entry([]).is_empty())
	for bad_entry: Dictionary in [
		{"channel": &"trade", "text": "hi"},
		{"channel": &"", "text": "hi"},
		{"channel": 5, "text": "hi"},
		{"channel": &"global", "text": 42},
		{"channel": &"global", "text": null},
		{"channel": &"global", "text": " \n\t "},
		{"channel": &"team", "text": "hi", "team_id": 0},
		{"channel": &"system", "text": " "},
	]:
		assert_true(ChatPolicy.sanitize_entry(bad_entry).is_empty(), "malformed chat entry rejected: %s" % str(bad_entry))
	var sanitized: Dictionary = ChatPolicy.sanitize_entry({
		"id": NAN, "channel": " GLOBAL ", "sender_slot": INF, "sender_name": "Al\u0085\u202eice\u0007",
		"team_id": -INF, "text": "hi\u0085there\u202eok", "timestamp_ms": -5, "extra": "drop",
	})
	assert_eq(sanitized["id"], 0)
	assert_eq(sanitized["channel"], &"global")
	assert_eq(sanitized["sender_slot"], 0)
	assert_eq(sanitized["team_id"], 0)
	assert_eq(sanitized["text"], "hi there ok")
	assert_eq(sanitized["sender_name"], "Al ice")
	assert_eq(sanitized["timestamp_ms"], 0)
	assert_false(sanitized.has("extra"))
	assert_true(ChatPolicy.is_valid_entry(sanitized))
	assert_true(ChatPolicy.sanitize_entry({"channel": &"team", "text": "plan", "team_id": -2}).is_empty())
	assert_true(ChatPolicy.sanitize_entry({"channel": &"team", "text": "plan", "team_id": 0}).is_empty())
	assert_eq(ChatPolicy.sanitize_entry({"channel": &"global", "text": "plan", "team_id": -2})["team_id"], 0)
	assert_true(ChatPolicy.sanitize_entry({"channel": &"global", "text": "ok", "id": INF})["id"] == 0)
	assert_true(ChatPolicy.sanitize_entry({"channel": &"global", "text": "ok", "id": 1e300})["id"] == 0)
	assert_true(ChatPolicy.sanitize_entry({"channel": &"global", "text": "ok", "id": -3.0})["id"] == 0)
	var long_clean: Dictionary = ChatPolicy.sanitize_entry({
		"id": 1, "channel": &"global", "sender_name": "N".repeat(500), "text": "T".repeat(500),
	})
	assert_eq(String(long_clean["sender_name"]).length(), ChatPolicy.MAX_NAME_LENGTH)
	assert_eq(String(long_clean["text"]).length(), ChatPolicy.MAX_MESSAGE_LENGTH)
	assert_true(long_clean["text"] == ChatPolicy.sanitize_text(long_clean["text"]))
	# Tampering with a valid entry is rejected by is_valid_entry.
	var valid_entry: Dictionary = ChatPolicy.make_entry(1, &"global", 1, "Alice", 0, "hello", 5)
	for tamper: Array in [
		["text", "hello  world"], ["text", "hello\nworld"], ["channel", &"trade"],
		["sender_name", ""], ["sender_name", "A".repeat(25)], ["id", -1],
		["timestamp_ms", -1], ["sender_slot", -1], ["team_id", -1],
	]:
		var tampered: Dictionary = valid_entry.duplicate(true)
		tampered[String(tamper[0])] = tamper[1]
		assert_false(ChatPolicy.is_valid_entry(tampered), "tampered entry rejected: %s" % String(tamper[0]))
	# History rebuild tolerates junk and stays bounded.
	var raw_history: Dictionary = {"next_id": 1e300, "entries": []}
	var junk_entries: Array = []
	for index: int in range(ChatHistory.MAX_RAW_ENTRIES + 50):
		junk_entries.append("junk" if index % 3 == 0 else {"id": index, "channel": &"global", "sender_name": "A", "text": "line %d" % index})
	raw_history["entries"] = junk_entries
	var rebuilt: ChatHistory = ChatHistory.from_dict(raw_history)
	assert_less_equal(float(rebuilt.get_count()), float(ChatPolicy.MAX_HISTORY_ENTRIES), "history ring capped")
	assert_true(rebuilt.get_entries().size() <= ChatPolicy.MAX_HISTORY_ENTRIES)
	for next_case: Variant in [NAN, INF, -INF, -100, "bad", 0, ChatHistory.MAX_NEXT_ID * 10]:
		var built: ChatHistory = ChatHistory.from_dict({"next_id": next_case, "entries": [valid_entry]})
		assert_less_equal(float(built.get_count()), 1.0)
		assert_eq(built.to_dict().size(), 2)
	# Relay: oversized raw text rejected fast at the registry boundary.
	var registry := RoomRegistry.new(4, 4)
	assert_true(registry.create_room(10, "Alice", "Chat").get("ok", false))
	registry.join_room(20, "Bob", "room-1")
	assert_eq(
		registry.add_chat_message("room-1", 10, &"global", "x".repeat(ChatPolicy.MAX_RAW_LENGTH + 1), 1)["error"],
		RoomChatRelay.ERROR_TOO_LONG,
		"oversized chat raw rejected by relay"
	)
	assert_eq(
		registry.add_chat_message("room-1", 10, &"global", " ".repeat(100000), 1)["error"],
		RoomChatRelay.ERROR_TOO_LONG,
		"large whitespace raw rejected before sanitizing"
	)
	assert_true(registry.add_chat_message("room-1", 10, &"global", "ok", 1)["ok"])
	assert_true(registry.add_chat_message("room-1", 10, &"global", "ok", 2)["ok"])
	var max_raw_result: Dictionary = registry.add_chat_message(
		"room-1", 10, &"global", "x".repeat(ChatPolicy.MAX_RAW_LENGTH), 3
	)
	assert_true(bool(max_raw_result["ok"]))
	assert_eq(
		String((max_raw_result["entry"] as Dictionary)["text"]),
		"x".repeat(ChatPolicy.MAX_MESSAGE_LENGTH),
		"max raw length accepted and truncated to message cap"
	)
	assert_eq(registry.add_chat_message("room-1", 10, &"team", "secret", 2)["error"], ChatPolicy.ERROR_NO_TEAM)
	assert_eq(registry.add_chat_message("room-1", 10, &"system", "forged", 3)["error"], ChatPolicy.ERROR_INVALID_CHANNEL)
	assert_false(registry.add_chat_message("room-1", 99, &"global", "hi", 4)["ok"])
	assert_false(registry.add_chat_message("missing", 10, &"global", "hi", 5)["ok"])
	assert_eq(registry.get_chat_history_for_peer(10, 0).size(), 1, "chat history limit clamps to >=1")
	assert_false(str(registry.get_room_state("room-1")).contains("reconnect_token"))
	assert_false(str(registry.get_room_summaries()).contains("reconnect"))


# --- Names, room lifecycle, reconnect tokens, pause state, transport guard ----

func test_names_rooms_reconnect_pause_and_transport_guard_hardening() -> void:
	var hostile_name: String = "  Al\u0007\u0085\u202eice\u2066   Smith\u007f  "
	assert_eq(RoomRegistry.sanitize_text(hostile_name, 24, "Player"), "Al ice Smith")
	assert_eq(DedicatedServerConfig.sanitize_label(hostile_name, "Fallback"), "Al ice Smith")
	assert_eq(ReconnectPolicy.takeover_name(hostile_name), "AI \u00b7 Al ice Smith")
	assert_eq(ChatPolicy.sanitize_limited(hostile_name, 160), "Al ice Smith")
	assert_eq(DedicatedServerConfig.sanitize_label(" \u0085\u202e\u0001 ", "Fallback"), "Fallback")
	assert_eq(RoomRegistry.sanitize_text("A".repeat(90), 24, "Player"), "A".repeat(24))
	# Room/player names with only control/C1/bidi characters are rejected or
	# defaulted, and hostile display controls never survive storage.
	var registry := RoomRegistry.new(4, 4)
	assert_false(registry.create_room(10, "Alice", "\u0085\u202e").get("ok", false))
	var created: Dictionary = registry.create_room(11, hostile_name, "  My\u0085 Room\u202e ")
	assert_true(bool(created.get("ok", false)), "hostile room controls sanitized not fatal")
	var room: Dictionary = created["room"] as Dictionary
	assert_eq(room["name"], "My Room")
	var room_state: Dictionary = registry.get_room_state(String(room["room_id"]))
	var host_row: Dictionary = (room_state["players"] as Array)[0] as Dictionary
	assert_true(String(host_row["name"]).length() <= RoomRegistry.MAX_PLAYER_NAME_LENGTH)
	for index: int in range(String(host_row["name"]).length()):
		var code: int = String(host_row["name"]).unicode_at(index)
		assert_true(code >= 32 and code != 127 and not (code >= 128 and code <= 159))

	# Token validation matrix and reconnect takeover semantics.
	for bad_token: String in [
		"", "short", VALID_TOKEN.to_upper(), VALID_TOKEN + "0",
		"g".repeat(32), " ".repeat(32), VALID_TOKEN.substr(0, 31) + "\n",
		VALID_TOKEN.substr(0, 31) + "\u0001", VALID_TOKEN.substr(0, 31) + "A",
	]:
		assert_false(ReconnectPolicy.is_valid_token(bad_token), "bad token rejected")
		assert_eq(registry.resume_session(bad_token, 30, "Mallory")["error"], RoomRegistry.ERROR_INVALID_TOKEN)
	assert_eq(registry.resume_session(VALID_TOKEN, 0, "Mallory")["error"], RoomRegistry.ERROR_INVALID_PEER)
	assert_eq(registry.resume_session(VALID_TOKEN, -1, "Mallory")["error"], RoomRegistry.ERROR_INVALID_PEER)
	assert_true(ReconnectPolicy.tokens_equal(VALID_TOKEN, VALID_TOKEN))
	assert_false(ReconnectPolicy.tokens_equal(VALID_TOKEN, ""))
	assert_false(ReconnectPolicy.tokens_equal(VALID_TOKEN, VALID_TOKEN.substr(0, 31)))
	for index: int in range(VALID_TOKEN.length()):
		var replacement: String = "0" if VALID_TOKEN[index] != "0" else "1"
		var variant: String = VALID_TOKEN.substr(0, index) + replacement + VALID_TOKEN.substr(index + 1)
		assert_true(ReconnectPolicy.is_valid_token(variant))
		assert_false(ReconnectPolicy.tokens_equal(VALID_TOKEN, variant), "token diff at index %d detected" % index)
	var host_id: int = 11
	var guest_join: Dictionary = registry.join_room(20, "Bob", String(room["room_id"]))
	assert_true(bool(guest_join["ok"]))
	var token_b: String = String(guest_join["reconnect_token"])
	assert_true(ReconnectPolicy.is_valid_token(token_b))
	registry.set_ready(host_id, true)
	registry.set_ready(20, true)
	var disc: Dictionary = registry.handle_disconnect(20)
	assert_true(bool(disc.get("ok", false)), "in-match disconnect pauses seat")
	var resume_bad_name: Dictionary = registry.resume_session(token_b, 30, hostile_name)
	assert_true(bool(resume_bad_name.get("ok", false)))
	assert_eq(registry.get_room_id_for_peer(30), String(room["room_id"]))
	assert_eq(registry.resume_session(token_b, 40, "Replay")["error"], RoomRegistry.ERROR_INVALID_TOKEN, "connected seat token replay fails")
	assert_eq(registry.resume_session(token_b, 30, "AlreadySeated")["error"], RoomRegistry.ERROR_ALREADY_IN_ROOM)
	assert_eq(registry.resume_session(token_b, host_id, "OtherRoomPeer")["error"], RoomRegistry.ERROR_ALREADY_IN_ROOM)
	var resumed_name: String = ""
	for player: Variant in (registry.get_room_state(String(room["room_id"]))["players"] as Array):
		if int((player as Dictionary)["slot"]) == 2:
			resumed_name = String((player as Dictionary)["name"])
	assert_true(resumed_name.length() <= 24 and not resumed_name.contains("\u0085"))
	# Expired token after AI takeover reports reconnect_expired while in match.
	registry.mark_disconnected(30)
	var takeover: Dictionary = registry.apply_ai_takeover(30)
	assert_true(bool(takeover.get("ok", false)))
	assert_eq(registry.resume_session(token_b, 50, "Late")["error"], RoomRegistry.ERROR_RECONNECT_EXPIRED)
	assert_false(registry.apply_ai_takeover(30).get("ok", false), "takeover cannot fire twice")
	assert_eq(registry.resume_session(token_b, 50, "Late")["error"], RoomRegistry.ERROR_RECONNECT_EXPIRED)
	# Expired tokens are cleared when the room finishes/closes (no room leak).
	assert_true(registry.finish_match(String(room["room_id"]), host_id)["ok"])
	assert_eq(registry.resume_session(token_b, 60, "AfterFinish")["error"], RoomRegistry.ERROR_INVALID_TOKEN)

	# Pause-state defensive sanitizing: wrong types, non-finite clocks, control
	# labels and oversized lists all truncate/clamp safely.
	var pause: Dictionary = ReconnectPolicy.sanitize_pause_state({
		"paused": true, "label": "  Wait\u0085\u202ehere  ",
		"min_remaining_ms": NAN, "players": [
			{"slot": NAN, "name": "Ev\u0085e\u202e", "remaining_ms": NAN,
			 "deadline_ms": INF, "grace_seconds": NAN},
			"junk", {"slot": 2, "name": "B", "remaining_ms": -5, "deadline_ms": -1, "grace_seconds": -2.0},
		],
	})
	assert_true(bool(pause["paused"]))
	assert_eq(String(pause["label"]), "Wait here")
	assert_eq((pause["players"] as Array).size(), 2)
	var first_paused: Dictionary = (pause["players"] as Array)[0] as Dictionary
	assert_eq(int(first_paused["slot"]), 0)
	assert_true(int(first_paused["remaining_ms"]) >= 0)
	assert_almost_eq(float(first_paused["grace_seconds"]), ReconnectPolicy.DEFAULT_GRACE_SECONDS)
	assert_false(String(first_paused["name"]).contains("\u0085"))
	assert_eq(int(pause["min_remaining_ms"]), 0)
	var wrong_pause: Dictionary = ReconnectPolicy.sanitize_pause_state({
		"paused": true, "players": "not-array", "min_remaining_ms": "bad", "label": 42,
	})
	assert_false(bool(wrong_pause["paused"]))
	assert_eq(int(wrong_pause["min_remaining_ms"]), 0)
	assert_eq(String(wrong_pause["label"]), "")
	var many_pause: Array = []
	for index: int in range(ReconnectPolicy.MAX_PAUSE_PLAYERS + 5):
		many_pause.append({"slot": index, "name": "P%d" % index, "remaining_ms": 100})
	var bounded_pause: Dictionary = ReconnectPolicy.sanitize_pause_state({"paused": true, "players": many_pause})
	assert_eq((bounded_pause["players"] as Array).size(), ReconnectPolicy.MAX_PAUSE_PLAYERS)

	# Transport guard preconditions and room-state shape validation.
	assert_eq(BridgeTransportGuard.check_outbound(null, {7: true}, 7), ERR_UNCONFIGURED)
	var detached := Node.new()
	assert_eq(BridgeTransportGuard.check_outbound(detached, {7: true}, 7), ERR_UNCONFIGURED)
	detached.free()
	var valid_room_state: Dictionary = {
		"room_id": "room-1", "state": &"in_match",
		"players": [{"peer_id": 1, "name": "A", "slot": 1}],
	}
	assert_true(BridgeTransportGuard.is_room_state(valid_room_state))
	var eight_players: Array = []
	for slot: int in range(1, 9):
		eight_players.append({"slot": slot})
	var max_room: Dictionary = {"room_id": "room-8", "state": &"waiting", "players": eight_players}
	assert_true(BridgeTransportGuard.is_room_state(max_room))
	var bad_room_states: Array = [
		{}, {"room_id": "room-1", "state": &"waiting"},
		{"room_id": "room-1", "players": []},
		{"room_id": 1, "state": &"waiting", "players": []},
		{"room_id": "", "state": &"waiting", "players": []},
		{"room_id": "Room-1", "state": &"waiting", "players": []},
		{"room_id": "room 1", "state": &"waiting", "players": []},
		{"room_id": "a".repeat(33), "state": &"waiting", "players": []},
		{"room_id": "room-1", "state": 5, "players": []},
		{"room_id": "room-1", "state": &"", "players": []},
		{"room_id": "room-1", "state": "bad state", "players": []},
		{"room_id": "room-1", "state": &"waiting", "players": "bad"},
		{"room_id": "room-1", "state": &"waiting", "players": ["bad"]},
		{"room_id": "room-1", "state": &"waiting", "players": [{}, {}, {}, {}, {}, {}, {}, {}, {}]},
	]
	for index: int in range(bad_room_states.size()):
		assert_false(
			BridgeTransportGuard.is_room_state(bad_room_states[index] as Dictionary),
			"bad room state %d rejected" % index
		)


# --- Dedicated config, ack limiter, random wire mutations ----------------------

func test_dedicated_config_ack_limiter_and_random_corpus() -> void:
	var defaults := DedicatedServerConfig.from_user_args(PackedStringArray([
		"--port=0", "--max-rooms=-1", "--max-players=999", "--ready-file=",
		"--reconnect-timeout=nan", "--server-name=\u0085\u202e",
	]))
	assert_eq(defaults.port, DedicatedServerConfig.MIN_PORT)
	assert_eq(defaults.max_rooms, DedicatedServerConfig.DEFAULT_MAX_ROOMS)
	assert_eq(defaults.max_players_per_room, DedicatedServerConfig.MAX_PLAYERS_PER_ROOM)
	assert_eq(defaults.ready_file, "")
	assert_almost_eq(defaults.reconnect_grace_seconds, ReconnectPolicy.DEFAULT_GRACE_SECONDS)
	assert_eq(defaults.server_name, DedicatedServerConfig.DEFAULT_SERVER_NAME)
	var weird := DedicatedServerConfig.from_user_args(PackedStringArray([
		"--port=99999", "--max-rooms=1e9", "--reconnect-timeout=inf",
		"--server-name=  Alpha\u0085  Beta\u202e  ", "--ready-file=" + "/tmp/" + "p".repeat(400),
	]))
	assert_eq(weird.port, DedicatedServerConfig.MAX_PORT)
	assert_eq(weird.max_rooms, DedicatedServerConfig.DEFAULT_MAX_ROOMS)
	assert_almost_eq(weird.reconnect_grace_seconds, ReconnectPolicy.DEFAULT_GRACE_SECONDS)
	assert_eq(weird.server_name, "Alpha Beta")
	assert_less_equal(float(weird.ready_file.length()), float(DedicatedServerConfig.MAX_ARG_LENGTH))
	var direct := DedicatedServerConfig.new()
	direct.port = -50
	direct.max_rooms = 10000
	direct.max_players_per_room = 0
	direct.default_room_name = "\u0001\u0085 "
	direct.server_name = "S".repeat(200)
	direct.ready_file = "/tmp/" + "r".repeat(400)
	direct.reconnect_grace_seconds = NAN
	direct.sanitize()
	assert_eq(direct.port, DedicatedServerConfig.MIN_PORT)
	assert_eq(direct.max_rooms, DedicatedServerConfig.MAX_ROOMS)
	assert_eq(direct.max_players_per_room, DedicatedServerConfig.MIN_PLAYERS_PER_ROOM)
	assert_eq(direct.default_room_name, DedicatedServerConfig.DEFAULT_ROOM_NAME)
	assert_eq(direct.server_name.length(), DedicatedServerConfig.MAX_NAME_LENGTH)
	assert_eq(direct.ready_file.length(), DedicatedServerConfig.MAX_ARG_LENGTH)
	assert_almost_eq(direct.reconnect_grace_seconds, ReconnectPolicy.DEFAULT_GRACE_SECONDS)
	assert_false(DedicatedServerConfig.is_dedicated_server_requested(PackedStringArray(["--dedicated"])))
	assert_eq(DedicatedServerReadiness.write_ready_file("", 7000, 16), OK, "empty ready path is no-op")
	var ready_path: String = "/tmp/opencode/security_ready_selftest.txt"
	assert_eq(DedicatedServerReadiness.write_ready_file(ready_path, 7123, 8), OK)
	var ready_file: FileAccess = FileAccess.open(ready_path, FileAccess.READ)
	assert_not_null(ready_file, "ready file readable")
	if ready_file != null:
		assert_eq(ready_file.get_as_text(), "ready port=7123 max_rooms=8\n")
		ready_file.close()
	DirAccess.remove_absolute(ready_path)

	# Dedicated server acks are throttled at ACK_REQUESTS_PER_SECOND per peer
	# and refill after the 1s window; unknown/invalid acks fail closed.
	var server := DedicatedServer.new()
	server.auto_start_network = false
	var bridge := DedicatedServerBridge.new()
	bridge.name = "Bridge"
	server.add_child(bridge)
	add_root_node(server)
	var ack_limiter: CommandRateLimiter = server.get_ack_rate_limiter()
	assert_eq(ack_limiter.get_max_requests_per_second(), DedicatedServer.ACK_REQUESTS_PER_SECOND)
	bridge.register_peer(7)
	for index: int in range(DedicatedServer.ACK_REQUESTS_PER_SECOND + 10):
		server._on_skirmish_ack_requested(7, "room-1", index + 1)
	assert_eq(ack_limiter.get_recent_count(7, 0.0), DedicatedServer.ACK_REQUESTS_PER_SECOND)
	server._on_skirmish_ack_requested(0, "room-1", 1)
	assert_eq(ack_limiter.get_recent_count(0, 0.0), 0, "invalid peer never tracked")
	server._on_skirmish_ack_requested(8, "room-1", 1)
	assert_eq(ack_limiter.get_recent_count(8, 0.0), 0, "unknown peer never tracked")
	server.advance_server_time(1.01)
	server._on_skirmish_ack_requested(7, "room-1", 1000)
	assert_true(ack_limiter.get_recent_count(7, 1.01) >= 1, "ack budget refills after window")
	server.stop_server()

	# Deterministic pseudo-random wire/snapshot/event corpus: no crash, bounded output.
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	var header: Dictionary = _valid_wire_header_payload()
	for iteration: int in range(128):
		var length: int = rng.randi_range(0, 128)
		var data: PackedByteArray = PackedByteArray()
		data.resize(length)
		for index: int in range(length):
			data[index] = rng.randi_range(0, 255)
		var decoded: Dictionary = SkirmishWire.decode_payload(header, data, {})
		assert_true(decoded.has("ok"), "random payload %d returns structured result" % iteration)
		if bool(decoded.get("ok", false)):
			var state: Dictionary = decoded["state"] as Dictionary
			assert_true((state["players"] as Dictionary).size() <= SkirmishWire.MAX_PLAYERS)
			assert_true((state["entities"] as Dictionary).size() <= SkirmishWire.MAX_ENTITIES)
			assert_true((state["resource_upserts"] as Array).size() <= SkirmishWire.MAX_RES_UPSERTS)
			assert_true((state["resource_removals"] as Array).size() <= SkirmishWire.MAX_RES_REMOVALS)
			assert_true((state["sites"] as Dictionary).size() <= SkirmishWire.MAX_SITES)
		var mutated_snapshot: Dictionary = _valid_snapshot().duplicate(true)
		var keys: Array = mutated_snapshot.keys()
		var key: String = String(keys[rng.randi_range(0, keys.size() - 1)])
		var garbage: Array = [NAN, INF, -INF, "bad", -1, 999999999, [], {}, true, null, 1.5]
		mutated_snapshot[key] = garbage[rng.randi_range(0, garbage.size() - 1)]
		var parsed_snapshot: Dictionary = SkirmishSnapshot.parse(mutated_snapshot)
		assert_true(parsed_snapshot.has("seq") or parsed_snapshot.is_empty(), "random snapshot result bounded")
		var random_event: Dictionary = {"seq": rng.randi_range(-5, 100), "tick": rng.randi_range(-5, 100),
			"type": SkirmishSnapshot.EVENT_TYPES[rng.randi_range(0, SkirmishSnapshot.EVENT_TYPES.size() - 1)],
			"owner": rng.randi_range(-2, 12), "entity_id": rng.randi_range(-2, 1000),
			"def_id": "x".repeat(rng.randi_range(0, 90)), "extra": garbage[iteration % garbage.size()]}
		var sanitized_event: Dictionary = SkirmishSnapshot.sanitize_event(random_event)
		assert_true(sanitized_event.is_empty() or sanitized_event.size() <= SkirmishSnapshot.EVENT_MAX_KEYS)
		var chat_payload: Dictionary = {"id": rng.randi_range(-5, 100), "channel": "global",
			"sender_name": "N".repeat(rng.randi_range(0, 60)),
			"text": "T".repeat(rng.randi_range(0, 300)), "sender_slot": rng.randi_range(-2, 12)}
		var chat_entry: Dictionary = ChatPolicy.sanitize_entry(chat_payload)
		assert_true(chat_entry.is_empty() or ChatPolicy.is_valid_entry(chat_entry))
		assert_less_equal(float(String(chat_entry.get("text", "")).length()), float(ChatPolicy.MAX_MESSAGE_LENGTH))
