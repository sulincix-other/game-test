extends "res://tests/framework/test_case.gd"
## Unit tests for command-layer wire schema (attack-move, patrol, queue ops,
## formation enum + queued flag) and the owning executor mapping.


func _req(fields: Dictionary) -> Dictionary:
	var request: Dictionary = fields.duplicate(true)
	request["request_id"] = 1
	return request


func test_allowlist_contains_command_layer_actions() -> void:
	var actions: Array = SkirmishCommandCodec.action_names()
	for action: StringName in [&"attack_move", &"patrol", &"cancel_queued_order", &"clear_order_queue", &"plant_sapling", &"demolish"]:
		assert_true(actions.has(action), "codec allowlists %s" % String(action))
	assert_eq(actions.size(), 38, "33 previous + 5 lifecycle + plant_sapling + demolish - move/stop_livestock (sheep cannot be ordered)")
	for removed: StringName in [&"move_livestock", &"stop_livestock"]:
		assert_false(actions.has(removed), "codec no longer allowlists %s" % String(removed))
	var demolish: Dictionary = SkirmishCommandCodec.sanitize(_req({
		"action": "demolish", "worker_ids": [7, 8], "building_entity_id": 42,
	}))
	assert_false(demolish.is_empty(), "demolish safe command sanitizes")
	assert_eq(demolish.get("action"), &"demolish")
	assert_eq(demolish.get("worker_ids"), [7, 8] as Array[int])
	assert_eq(int(demolish.get("building_entity_id", 0)), 42)
	for bad_demolish: Dictionary in [
		{"action": "demolish", "building_entity_id": 42},
		{"action": "demolish", "worker_ids": [7]},
		{"action": "demolish", "worker_ids": [], "building_entity_id": 42},
		{"action": "demolish", "worker_ids": [0], "building_entity_id": 42},
		{"action": "demolish", "worker_ids": ["7"], "building_entity_id": 42},
		{"action": "demolish", "worker_ids": [7], "building_entity_id": 0},
		{"action": "demolish", "worker_ids": [7], "building_entity_id": -1},
		{"action": "demolish", "worker_ids": [7], "building_entity_id": 42, "player_id": 1},
		{"action": "demolish", "worker_ids": [7], "building_entity_id": 42, "extra": true},
	]:
		assert_true(
			SkirmishCommandCodec.sanitize(_req(bad_demolish)).is_empty(),
			"demolish rejects: %s" % str(bad_demolish)
		)
	var plant: Dictionary = SkirmishCommandCodec.sanitize(_req({
		"action": "plant_sapling", "worker_ids": [7], "position": Vector3(4, 0, 5),
	}))
	assert_false(plant.is_empty(), "plant_sapling safe command sanitizes")
	assert_eq(plant.get("action"), &"plant_sapling")
	assert_eq(plant.get("worker_ids"), [7] as Array[int])
	assert_eq(plant.get("position"), Vector3(4, 0, 5))
	assert_true(SkirmishCommandCodec.sanitize(_req({"action": "plant_sapling", "position": Vector3(4, 0, 5)})).is_empty(), "plant_sapling requires worker_ids")
	assert_true(SkirmishCommandCodec.sanitize(_req({"action": "plant_sapling", "worker_ids": [7], "position": Vector3(NAN, 0, 0)})).is_empty(), "non-finite plant position rejected")
	assert_true(SkirmishCommandCodec.sanitize(_req({"action": "plant_sapling", "worker_ids": [7], "position": Vector3(4, 0, 5), "player_id": 1})).is_empty(), "forged identity rejected")


func test_new_actions_sanitize_and_normalize_defaults() -> void:
	var move: Dictionary = SkirmishCommandCodec.sanitize(_req({
		"action": "move", "entity_ids": [3, 4], "destination": Vector3(1, 2, 3),
		"formation": "Wedge", "queued": true,
	}))
	assert_false(move.is_empty())
	assert_eq(move.get("formation"), &"wedge", "formation normalized to lower-case StringName")
	assert_true(bool(move.get("queued", false)), "queued flag preserved")
	var plain_move: Dictionary = SkirmishCommandCodec.sanitize(_req({
		"action": "move", "entity_ids": [3], "destination": Vector3(1, 0, 3),
	}))
	assert_eq(plain_move.get("formation", &""), &"", "omitted formation defaults to empty (world preference)")
	assert_false(plain_move.has("formation"), "default formation key is omitted canonically")
	assert_false(bool(plain_move.get("queued", true)), "omitted queued defaults to false")
	var attack: Dictionary = SkirmishCommandCodec.sanitize(_req({
		"action": "attack", "unit_ids": [3], "target_entity_id": 9, "queued": true,
	}))
	assert_true(bool(attack.get("queued", false)), "attack accepts queued flag")
	var attack_move: Dictionary = SkirmishCommandCodec.sanitize(_req({
		"action": "attack_move", "unit_ids": [3], "destination": Vector3(4, 0, 5),
		"formation": "column", "queued": true,
	}))
	assert_eq(attack_move.get("formation"), &"column")
	assert_true(bool(attack_move.get("queued", false)))
	var patrol: Dictionary = SkirmishCommandCodec.sanitize(_req({
		"action": "patrol", "unit_ids": [3], "destination": Vector3(4, 0, 5), "formation": "loose",
	}))
	assert_eq(patrol.get("formation"), &"loose")
	for formation: StringName in FormationRules.VALID_FORMATIONS:
		var it: Dictionary = SkirmishCommandCodec.sanitize(_req({
			"action": "attack_move", "unit_ids": [1], "destination": Vector3.ZERO, "formation": formation,
		}))
		assert_false(it.is_empty(), "formation %s accepted" % String(formation))
	var cancel: Dictionary = SkirmishCommandCodec.sanitize(_req({
		"action": "cancel_queued_order", "unit_ids": [3],
	}))
	assert_eq(int(cancel.get("index", 99)), -1, "default cancel index is -1 (last)")
	var cancel_indexed: Dictionary = SkirmishCommandCodec.sanitize(_req({
		"action": "cancel_queued_order", "unit_ids": [3], "index": 2,
	}))
	assert_eq(int(cancel_indexed.get("index", -1)), 2)
	var clear: Dictionary = SkirmishCommandCodec.sanitize(_req({
		"action": "clear_order_queue", "unit_ids": [3],
	}))
	assert_false(clear.is_empty())


func test_invalid_command_layer_payloads_rejected() -> void:
	var invalid: Array[Dictionary] = [
		{"action": "move", "entity_ids": [1], "destination": Vector3.ZERO, "formation": "bogus"},
		{"action": "move", "entity_ids": [1], "destination": Vector3.ZERO, "formation": 5},
		{"action": "move", "entity_ids": [1], "destination": Vector3.ZERO, "queued": 1},
		{"action": "attack", "unit_ids": [1], "target_entity_id": 2, "queued": "yes"},
		{"action": "attack_move", "unit_ids": [1]},
		{"action": "attack_move", "unit_ids": [], "destination": Vector3.ZERO},
		{"action": "attack_move", "unit_ids": [1], "destination": Vector3(INF, 0, 0)},
		{"action": "patrol", "unit_ids": [1], "destination": Vector3(3000, 0, 0)},
		{"action": "patrol", "unit_ids": [1], "destination": Vector3.ZERO, "formation": ""},
		{"action": "patrol", "unit_ids": [1], "destination": Vector3.ZERO, "player_id": 1},
		{"action": "cancel_queued_order", "unit_ids": [1], "index": -2},
		{"action": "cancel_queued_order", "unit_ids": [1], "index": 1.5},
		{"action": "cancel_queued_order", "unit_ids": [1], "index": 32},
		{"action": "cancel_queued_order"},
		{"action": "clear_order_queue", "unit_ids": []},
		{"action": "clear_order_queue", "unit_ids": [1], "formation": "line"},
	]
	for fields: Dictionary in invalid:
		var sanitized: Dictionary = SkirmishCommandCodec.sanitize(_req(fields))
		assert_true(sanitized.is_empty(), "rejected: %s" % str(fields))


func test_intent_builders_emit_codec_valid_requests() -> void:
	var cases: Array[Dictionary] = [
		NetworkMatchIntents.build_move([1, 2], Vector3(1, 0, 2), &"column", true),
		NetworkMatchIntents.build_attack([1], 9, true),
		NetworkMatchIntents.build_attack_move([1, 2], Vector3(3, 0, 4), &"wedge", true),
		NetworkMatchIntents.build_patrol([1], Vector3(5, 0, 6), &"loose"),
		NetworkMatchIntents.build_cancel_queued_order([1], -1),
		NetworkMatchIntents.build_cancel_queued_order([1], 3),
		NetworkMatchIntents.build_clear_order_queue([1, 2]),
		NetworkMatchIntents.build_demolish([1, 2], 77),
	]
	for intent: Dictionary in cases:
		var request: Dictionary = NetworkMatchIntents.to_request(intent, 11)
		assert_false(request.is_empty(), "builder intent passes codec: %s" % str(intent))
		assert_eq(SkirmishCommandCodec.sanitize(request), request, "request is canonical")
	# Invalid formation in a builder is rejected by the codec, not sent.
	var bad: Dictionary = NetworkMatchIntents.to_request(
		NetworkMatchIntents.build_attack_move([1], Vector3.ZERO, &"bogus"), 12
	)
	assert_true(bad.is_empty(), "unknown formation rejected at request boundary")
