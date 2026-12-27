extends "res://tests/framework/test_case.gd"
## Unit tests for the pure OrderQueue command queue (P0-03 prep).


func _move(x: float, z: float) -> Dictionary:
	return {"type": &"move", "position": Vector3(x, 0.0, z)}


func _attack(target_id: int) -> Dictionary:
	return {"type": &"attack", "target_id": target_id}


func test_constants_and_constructor_clamp() -> void:
	assert_eq(OrderQueue.DEFAULT_MAX_LENGTH, 16)
	assert_eq(OrderQueue.HARD_MAX_LENGTH, 32)
	assert_true(OrderQueue.KNOWN_TYPES.has(&"attack_move"), "attack_move is a known order type")
	assert_true(OrderQueue.KNOWN_TYPES.has(&"move"), "move is a known order type")
	assert_eq(OrderQueue.new().get_max_length(), 16, "default max length")
	assert_eq(OrderQueue.new(4).size(), 0, "starts empty")
	assert_true(OrderQueue.new(4).is_empty())
	assert_false(OrderQueue.new(4).is_full())
	assert_eq(OrderQueue.new(0).get_max_length(), 1, "min max length clamps to 1")
	assert_eq(OrderQueue.new(-5).get_max_length(), 1, "negative clamps to 1")
	assert_eq(OrderQueue.new(999).get_max_length(), 32, "max length clamps to hard cap")


func test_append_replace_insert_and_peek_pop() -> void:
	var queue: OrderQueue = OrderQueue.new(4)
	var first: Dictionary = _move(1.0, 2.0)
	var second: Dictionary = _attack(42)
	var third: Dictionary = {"type": &"attack_move", "position": Vector3(5.0, 0.0, -3.0)}
	assert_true(queue.append(first), "append first")
	assert_true(queue.append(second), "append second")
	assert_eq(queue.size(), 2)
	assert_eq(queue.peek().get("type"), &"move", "peek returns front without removing")
	assert_eq(queue.size(), 2, "peek does not pop")
	assert_true(queue.insert_at_front(third), "insert_at_front inserts priority order")
	assert_eq(queue.peek().get("type"), &"attack_move", "front is now attack_move")
	var popped: Dictionary = queue.pop_next()
	assert_eq(popped.get("type"), &"attack_move", "pop_next returns front")
	assert_eq(queue.size(), 2, "pop reduces size")
	assert_eq(queue.peek().get("type"), &"move")
	assert_true(queue.replace_with(second), "replace_with clears and inserts")
	assert_eq(queue.size(), 1, "replace leaves one order")
	assert_eq(queue.peek().get("target_id"), 42)
	assert_eq(queue.pop_next().get("target_id"), 42)
	assert_true(queue.is_empty(), "popping last makes queue empty")
	assert_eq(queue.pop_next(), {}, "pop_next on empty returns {}")
	assert_eq(queue.peek(), {}, "peek on empty returns {}")


func test_shift_semantics_and_full_behavior() -> void:
	var queue: OrderQueue = OrderQueue.new(2)
	assert_eq(queue.submit_order(_move(1.0, 0.0), false), &"replaced", "normal order replaces")
	assert_eq(queue.submit_order(_attack(7), true), &"appended", "shift order appends")
	assert_eq(queue.size(), 2)
	assert_true(queue.is_full(), "queue is full at max length")
	assert_eq(queue.submit_order(_move(2.0, 0.0), true), &"full", "shift append fails when full")
	assert_eq(queue.size(), 2, "full append does not evict")
	assert_eq(queue.peek().get("type"), &"move", "existing front preserved")
	assert_false(queue.append(_move(3.0, 0.0)), "append returns false when full")
	assert_false(queue.insert_at_front(_move(4.0, 0.0)), "insert_at_front false when full")
	assert_eq(queue.size(), 2, "failed insert keeps queue")
	assert_eq(queue.submit_order(_move(9.0, 9.0), false), &"replaced", "normal order replaces even when full")
	assert_eq(queue.size(), 1, "replaced queue has only the new order")
	assert_eq(queue.submit_order(_move(8.0, 8.0), true), &"appended", "shift append works again")
	assert_eq(queue.submit_order({"type": &"bogus"}, false), &"invalid", "unknown type rejected")
	assert_eq(queue.size(), 2, "invalid submit leaves queue untouched")
	assert_eq(queue.submit_order({"type": &"bogus"}, true), &"invalid")
	assert_eq(queue.peek().get("type"), &"move", "invalid submit did not replace front")


func test_remove_cancel_clear_and_defensive_copies() -> void:
	var queue: OrderQueue = OrderQueue.new(5)
	queue.append(_move(1.0, 1.0))
	queue.append(_attack(10))
	queue.append(_move(3.0, 3.0))
	var entries: Array[Dictionary] = queue.get_entries()
	assert_eq(entries.size(), 3)
	entries[0]["type"] = &"stop"
	entries.clear()
	assert_eq(queue.size(), 3, "get_entries copy cannot shrink queue")
	assert_eq(queue.peek().get("type"), &"move", "get_entries copy cannot mutate stored order")
	var peeked: Dictionary = queue.peek()
	peeked["type"] = &"stop"
	assert_eq(queue.peek().get("type"), &"move", "peek returns a defensive copy")
	assert_true(queue.remove_at(1), "remove middle entry")
	assert_eq(queue.pop_next().get("type"), &"move", "pop original front")
	assert_eq(queue.peek().get("type"), &"move", "last order remains")
	assert_false(queue.remove_at(-1), "negative index rejected")
	assert_false(queue.remove_at(99), "out-of-range index rejected")
	assert_true(queue.cancel_last(), "cancel_last removes newest")
	assert_true(queue.is_empty())
	assert_false(queue.cancel_last(), "cancel_last false when empty")
	queue.append(_move(4.0, 4.0))
	var copy: OrderQueue = queue.duplicate_queue()
	copy.append(_attack(5))
	assert_eq(queue.size(), 1, "duplicate_queue is independent")
	assert_eq(copy.size(), 2)
	queue.clear()
	assert_true(queue.is_empty(), "clear empties queue")
	assert_eq(copy.size(), 2, "duplicate unaffected by clear")


func test_normalize_validation_rejections() -> void:
	assert_false(OrderQueue.normalize_order({}).has("type"), "missing type invalid")
	assert_true(OrderQueue.normalize_order({"type": &"bogus"}).is_empty(), "unknown type invalid")
	assert_true(OrderQueue.normalize_order({"type": 5}).is_empty(), "non-string type invalid")
	var normalized: Dictionary = OrderQueue.normalize_order({
		"type": "move", "position": Vector3(1.0, 2.0, 3.0), "extra": "drop me",
	})
	assert_eq(normalized.get("type"), &"move", "String type normalized to StringName")
	assert_false(normalized.has("extra"), "unknown fields dropped")
	assert_true(OrderQueue.normalize_order({"type": &"move", "position": Vector3(INF, 0.0, 0.0)}).is_empty(), "non-finite position rejected")
	assert_true(OrderQueue.normalize_order({"type": &"move", "position": "far"}).is_empty(), "non-Vector3 position rejected")
	assert_true(OrderQueue.normalize_order({"type": &"attack", "target_id": 0}).is_empty(), "zero target_id rejected")
	assert_true(OrderQueue.normalize_order({"type": &"attack", "target_id": -3}).is_empty(), "negative target_id rejected")
	assert_true(OrderQueue.normalize_order({"type": &"attack", "target_id": 1.5}).is_empty(), "fractional target_id rejected")
	assert_true(OrderQueue.normalize_order({"type": &"attack", "target_id": "x"}).is_empty(), "string target_id rejected")
	assert_true(OrderQueue.normalize_order({"type": &"attack_move", "formation": ""}).is_empty(), "empty formation rejected")
	assert_true(OrderQueue.normalize_order({"type": &"attack_move", "formation": "x".repeat(40)}).is_empty(), "overlong formation rejected")
	var wrapped: Dictionary = OrderQueue.normalize_order({"order": {"type": &"stop"}})
	assert_eq(wrapped.get("type"), &"stop", "wrapped order payload accepted")
	var queue: OrderQueue = OrderQueue.new(2)
	assert_false(queue.replace_with({"type": &"bogus"}), "invalid replace returns false")
	assert_true(queue.is_empty(), "invalid replace keeps empty queue")
	queue.append(_attack(4))
	assert_false(queue.replace_with({"type": &"move", "position": Vector3(NAN, 0.0, 0.0)}))
	assert_eq(queue.size(), 1, "invalid replace keeps existing queue")
	assert_eq(queue.peek().get("target_id"), 4)


func test_serialization_roundtrip_json_and_malformed() -> void:
	var queue: OrderQueue = OrderQueue.new(3)
	queue.append({"type": &"attack_move", "position": Vector3(1.5, 0.25, -2.0), "formation": &"wedge"})
	queue.append(_attack(9))
	queue.append({"type": &"stop"})
	var payload: Dictionary = queue.to_dict()
	assert_eq(payload.get("max_length"), 3)
	var raw_entries: Array = payload.get("entries") as Array
	assert_eq(raw_entries.size(), 3)
	var first: Dictionary = raw_entries[0] as Dictionary
	assert_eq(first.get("type"), "attack_move", "wire type is plain String")
	assert_eq(first.get("position"), [1.5, 0.25, -2.0] as Array, "Vector3 encoded as [x,y,z]")
	assert_eq(first.get("formation"), "wedge")
	# JSON round-trip turns ints into floats; decoder must still accept it.
	var json_text: String = JSON.stringify(payload)
	var parsed: Variant = JSON.parse_string(json_text)
	assert_true(parsed is Dictionary, "to_dict is JSON serializable")
	var restored: OrderQueue = OrderQueue.from_dict(parsed as Dictionary)
	assert_eq(restored.size(), 3, "all orders survive JSON round-trip")
	assert_eq(restored.get_max_length(), 3)
	var first_restored: Dictionary = restored.pop_next()
	assert_eq(first_restored.get("type"), &"attack_move")
	assert_almost_eq((first_restored["position"] as Vector3).x, 1.5, 0.001)
	assert_almost_eq((first_restored["position"] as Vector3).z, -2.0, 0.001)
	assert_eq(first_restored.get("formation"), &"wedge")
	assert_eq(restored.pop_next().get("target_id"), 9, "float target_id decoded to int")
	assert_eq(restored.pop_next().get("type"), &"stop")
	# Malformed payloads are bounded and never throw.
	var malformed: OrderQueue = OrderQueue.from_dict({
		"max_length": 999, "entries": "not-an-array",
	})
	assert_true(malformed.is_empty(), "non-array entries yields empty queue")
	assert_eq(malformed.get_max_length(), 32, "max_length clamped")
	var messy: Dictionary = {
		"max_length": 2.0,
		"entries": [
			"junk",
			{"type": "bogus"},
			{"type": "move", "position": [1, 2]},
			{"type": "move", "position": [1.0, 2.0, 3.0]},
			{"type": "attack", "target_id": 5.0},
			{"type": "stop"},
		],
	}
	var bounded: OrderQueue = OrderQueue.from_dict(messy)
	assert_eq(bounded.size(), 2, "invalid entries skipped and overflow dropped")
	assert_eq(bounded.peek().get("type"), &"move")
	assert_eq(bounded.peek().get("position"), Vector3(1.0, 2.0, 3.0))
	assert_eq(bounded.pop_next().get("type"), &"move")
	assert_eq(bounded.pop_next().get("target_id"), 5)
	assert_eq(OrderQueue.decode_order({"type": "attack", "target_id": 1.5}), {}, "fractional wire target rejected")
	assert_eq(OrderQueue.decode_order({"type": "move", "position": [1.0, "x", 3.0]}), {}, "malformed coords rejected")
	assert_eq(OrderQueue.encode_order({"type": &"bogus"}), {}, "invalid encode returns {}")
