extends "res://tests/framework/test_case.gd"
## Unit tests for order queue persistence (save/load) and multi-move ordering.


func test_order_queue_to_dict_preserves_all_fields() -> void:
	var queue: OrderQueue = OrderQueue.new(4)
	
	# Add various order types
	queue.append({"type": &"move", "position": Vector3(10.0, 0.0, 20.0)})
	queue.append({"type": &"attack", "target_id": 42})
	queue.append({"type": &"attack_move", "position": Vector3(5.0, 0.0, 5.0), "formation": &"wedge"})
	queue.append({"type": &"defend"})
	
	var serialized: Dictionary = queue.to_dict()
	assert_eq(serialized.get("max_length"), 4, "max_length preserved")
	var entries: Array = serialized.get("entries", []) as Array
	assert_eq(entries.size(), 4, "all 4 orders serialized")
	
	# Check first entry (move with position)
	var move_entry: Dictionary = entries[0] as Dictionary
	assert_eq(move_entry.get("type"), "move", "move type encoded as string")
	assert_eq(move_entry.get("position"), [10.0, 0.0, 20.0], "position encoded as [x,y,z]")
	
	# Check second entry (attack with target_id)
	var attack_entry: Dictionary = entries[1] as Dictionary
	assert_eq(attack_entry.get("target_id"), 42, "target_id preserved")
	
	# Check third entry (attack_move with formation)
	var attack_move_entry: Dictionary = entries[2] as Dictionary
	assert_eq(attack_move_entry.get("formation"), "wedge", "formation preserved")
	
	# Check fourth entry (defend)
	var defend_entry: Dictionary = entries[3] as Dictionary
	assert_eq(defend_entry.get("type"), "defend", "defend stance type preserved")


func test_order_queue_from_dict_restores_state() -> void:
	# Create original queue with mixed orders
	var original: OrderQueue = OrderQueue.new(5)
	original.append({"type": &"move", "position": Vector3(1.0, 0.0, 2.0)})
	original.append({"type": &"attack", "target_id": 99})
	original.append({"type": &"patrol", "position": Vector3(3.0, 0.0, 4.0)})
	original.append({"type": &"hold"})
	original.append({"type": &"defend"})
	
	# Serialize and deserialize
	var payload: Dictionary = original.to_dict()
	var restored: OrderQueue = OrderQueue.from_dict(payload)
	
	# Verify restoration
	assert_eq(restored.size(), 5, "queue size restored")
	assert_eq(restored.get_max_length(), 5, "max_length restored")
	
	# Verify order types in sequence
	var move_order: Dictionary = restored.pop_next()
	assert_eq(move_order.get("type"), &"move")
	assert_almost_eq((move_order["position"] as Vector3).x, 1.0, 0.001)
	
	var attack_order: Dictionary = restored.pop_next()
	assert_eq(attack_order.get("type"), &"attack")
	assert_eq(attack_order.get("target_id"), 99)
	
	var patrol_order: Dictionary = restored.pop_next()
	assert_eq(patrol_order.get("type"), &"patrol")
	
	var hold_order: Dictionary = restored.pop_next()
	assert_eq(hold_order.get("type"), &"hold")
	
	var defend_order: Dictionary = restored.pop_next()
	assert_eq(defend_order.get("type"), &"defend")
	
	assert_true(restored.is_empty(), "all orders consumed")


func test_multi_move_queue_allows_stacking_moves() -> void:
	var queue: OrderQueue = OrderQueue.new(8)
	var target1: Vector3 = Vector3(10.0, 0.0, 10.0)
	var target2: Vector3 = Vector3(20.0, 0.0, 20.0)
	var target3: Vector3 = Vector3(30.0, 0.0, 30.0)
	
	# Normal (Shift) append should allow stacking multiple move orders
	assert_true(queue.append({"type": &"move", "position": target1}), "first move appends")
	assert_true(queue.append({"type": &"move", "position": target2}), "second move appends")
	assert_true(queue.append({"type": &"move", "position": target3}), "third move appends")
	
	assert_eq(queue.size(), 3, "all three move orders queued")
	
	# Pop in order
	var first: Dictionary = queue.pop_next()
	assert_eq(first.get("type"), &"move")
	assert_almost_eq((first["position"] as Vector3).x, 10.0, 0.001)
	
	var second: Dictionary = queue.pop_next()
	assert_eq(second.get("type"), &"move")
	assert_almost_eq((second["position"] as Vector3).x, 20.0, 0.001)
	
	var third: Dictionary = queue.pop_next()
	assert_eq(third.get("type"), &"move")
	assert_almost_eq((third["position"] as Vector3).x, 30.0, 0.001)


func test_mixed_order_sequence_with_hold_and_defend() -> void:
	var queue: OrderQueue = OrderQueue.new(10)
	
	# Build a realistic sequence: move, attack-move, defend, hold, move again
	queue.append({"type": &"move", "position": Vector3(5.0, 0.0, 5.0)})
	queue.append({"type": &"attack_move", "position": Vector3(10.0, 0.0, 10.0)})
	queue.append({"type": &"defend"})
	queue.append({"type": &"hold"})
	queue.append({"type": &"move", "position": Vector3(0.0, 0.0, 0.0)})
	
	assert_eq(queue.size(), 5, "all 5 mixed orders queued")
	
	# Serialize/deserialize roundtrip
	var payload: Dictionary = queue.to_dict()
	var restored: OrderQueue = OrderQueue.from_dict(payload)
	
	assert_eq(restored.size(), 5, "restored size matches")
	
	# Verify types in sequence
	assert_eq(restored.pop_next().get("type"), &"move")
	assert_eq(restored.pop_next().get("type"), &"attack_move")
	assert_eq(restored.pop_next().get("type"), &"defend")
	assert_eq(restored.pop_next().get("type"), &"hold")
	assert_eq(restored.pop_next().get("type"), &"move")


func test_all_order_types_roundtrip_through_dict() -> void:
	var order_types: Array[StringName] = OrderQueue.KNOWN_TYPES
	var queue: OrderQueue = OrderQueue.new(order_types.size())
	
	# Queue one of each type (with minimal required fields)
	for order_type: StringName in order_types:
		var order: Dictionary = {"type": order_type}
		if order_type in [OrderQueue.ORDER_ATTACK, OrderQueue.ORDER_FOLLOW]:
			order["target_id"] = 123
		elif order_type in [OrderQueue.ORDER_MOVE, OrderQueue.ORDER_ATTACK_MOVE, OrderQueue.ORDER_PATROL]:
			order["position"] = Vector3(5.0, 0.0, 5.0)
		queue.append(order)
	
	assert_eq(queue.size(), order_types.size(), "all order types queued")
	
	# Roundtrip
	var payload: Dictionary = queue.to_dict()
	var restored: OrderQueue = OrderQueue.from_dict(payload)
	
	assert_eq(restored.size(), order_types.size(), "all types survived roundtrip")
	
	# Verify each type survived
	var entries: Array[Dictionary] = restored.get_entries()
	for i: int in range(order_types.size()):
		var expected_type: StringName = order_types[i]
		var actual_type: StringName = entries[i].get("type", &"") as StringName
		assert_eq(actual_type, expected_type, "type %s survived roundtrip at index %d" % [expected_type, i])


func test_order_queue_json_safe_persistence() -> void:
	var queue: OrderQueue = OrderQueue.new(3)
	queue.append({"type": &"move", "position": Vector3(1.5, 0.25, -3.5)})
	queue.append({"type": &"attack", "target_id": 456})
	queue.append({"type": &"defend"})
	
	# Serialize to JSON string
	var payload: Dictionary = queue.to_dict()
	var json_text: String = JSON.stringify(payload)
	
	# Parse JSON back
	var parsed: Variant = JSON.parse_string(json_text)
	assert_true(parsed is Dictionary, "JSON parsed successfully")
	
	# Reconstruct from parsed JSON
	var restored: OrderQueue = OrderQueue.from_dict(parsed as Dictionary)
	assert_eq(restored.size(), 3, "restored from JSON")
	
	# Verify content integrity
	var first: Dictionary = restored.pop_next()
	assert_eq(first.get("type"), &"move")
	assert_almost_eq((first["position"] as Vector3).x, 1.5, 0.001)
	assert_almost_eq((first["position"] as Vector3).z, -3.5, 0.001)
	
	var second: Dictionary = restored.pop_next()
	assert_eq(second.get("target_id"), 456)


func test_order_queue_overflow_during_persist() -> void:
	# Simulate loading too many orders into a queue with smaller max
	var too_many_orders: Dictionary = {
		"max_length": 2,
		"entries": [
			{"type": "move", "position": [1, 0, 1]},
			{"type": "move", "position": [2, 0, 2]},
			{"type": "move", "position": [3, 0, 3]},
			{"type": "move", "position": [4, 0, 4]},
		]
	}
	
	var queue: OrderQueue = OrderQueue.from_dict(too_many_orders)
	
	# Should only load up to max_length
	assert_eq(queue.get_max_length(), 2, "max_length clamped")
	assert_eq(queue.size(), 2, "queue filled only to max")
	
	# Remaining orders should be dropped silently
	var first: Dictionary = queue.pop_next()
	var second: Dictionary = queue.pop_next()
	assert_true(queue.is_empty(), "overflow orders dropped")


func test_hold_stance_in_order_queue() -> void:
	var queue: OrderQueue = OrderQueue.new(4)
	
	queue.append({"type": &"hold"})
	queue.append({"type": &"move", "position": Vector3(1.0, 0.0, 1.0)})
	queue.append({"type": &"hold"})
	queue.append({"type": &"attack", "target_id": 55})
	
	assert_eq(queue.size(), 4)
	
	# Verify hold orders preserve through serialization
	var payload: Dictionary = queue.to_dict()
	var restored: OrderQueue = OrderQueue.from_dict(payload)
	
	var order1: Dictionary = restored.pop_next()
	assert_eq(order1.get("type"), &"hold", "first hold persists")
	
	var order2: Dictionary = restored.pop_next()
	assert_eq(order2.get("type"), &"move")
	
	var order3: Dictionary = restored.pop_next()
	assert_eq(order3.get("type"), &"hold", "second hold persists")
	
	var order4: Dictionary = restored.pop_next()
	assert_eq(order4.get("type"), &"attack")
