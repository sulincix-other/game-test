extends "res://tests/framework/test_case.gd"
## Unit tests for the visible queue strip widget (formatting, cancel/clear
## signals, hidden-when-empty state).


func _strip() -> OrderQueueStrip:
	var strip := OrderQueueStrip.new()
	add_root_node(strip)
	return strip


func test_describe_order_formats_type_target_formation() -> void:
	assert_eq(OrderQueueStrip.describe_order({"type": &"move"}), "Move")
	assert_eq(OrderQueueStrip.describe_order({"type": &"attack", "target_id": 7, "target_label": "Barracks"}), "Attack Barracks")
	assert_eq(OrderQueueStrip.describe_order({"type": &"attack", "target_id": 7}), "Attack #7")
	assert_eq(OrderQueueStrip.describe_order({"type": &"attack"}), "Attack")
	assert_eq(OrderQueueStrip.describe_order({"type": &"attack_move", "formation": &"wedge"}), "Attack-move · Wedge")
	assert_eq(OrderQueueStrip.describe_order({"type": &"patrol"}), "Patrol")
	assert_eq(OrderQueueStrip.describe_order({"type": &"patrol", "formation": &"bogus"}), "Patrol", "unknown formation omitted")
	assert_eq(OrderQueueStrip.describe_order({"type": &"move", "formation": &""}), "Move")


func test_strip_visibility_chips_and_cancel_clear_signals() -> void:
	var strip: OrderQueueStrip = _strip()
	await get_scene_tree().process_frame
	assert_false(strip.is_showing(), "strip starts hidden")
	assert_false(strip.visible, "hidden when empty")
	assert_eq(strip.get_chip_texts(), [] as Array[String])
	strip.set_entries([
		{"type": &"move", "position": Vector3(1, 0, 1)},
		{"type": &"attack", "target_id": 9, "target_label": "Barracks"},
		{"type": &"patrol"},
	], "Militia")
	assert_true(strip.is_showing(), "strip visible with pending orders")
	assert_eq(strip.get_title_text(), "Queue · Militia")
	assert_eq(strip.get_chip_texts(), ["1 Move", "2 Attack Barracks", "3 Patrol"] as Array[String])
	var events: Array[String] = []
	strip.cancel_index_requested.connect(func(index: int) -> void: events.append("index:%d" % index))
	strip.cancel_last_requested.connect(func() -> void: events.append("last"))
	strip.clear_requested.connect(func() -> void: events.append("clear"))
	var chip: Button = strip.get_chip_button(1)
	assert_not_null(chip, "chip 1 exists")
	chip.pressed.emit()
	strip.get_cancel_button().pressed.emit()
	strip.get_clear_button().pressed.emit()
	assert_eq(events, ["index:1", "last", "clear"] as Array[String])
	# Overflow chips beyond five collapse into a "+N more" label.
	var many: Array[Dictionary] = []
	for _i: int in range(7):
		many.append({"type": &"move"})
	strip.set_entries(many, "")
	assert_eq(strip.get_chip_texts().size(), OrderQueueStrip.MAX_VISIBLE_CHIPS, "only five chips rendered")
	assert_eq(strip.get_chip_button(4).text, "5 Move")
	assert_eq(strip.get_chip_button(5), null, "overflow chips have no buttons")
	# Emptying hides the strip and clears stale rows.
	strip.set_entries([], "")
	assert_false(strip.is_showing(), "empty entries hide the strip")
	assert_false(strip.visible)
	assert_eq(strip.get_chip_texts(), [] as Array[String])
	# Entries are defensive copies.
	strip.set_entries([{"type": &"move"}], "Scout")
	var copy: Array[Dictionary] = strip.get_entries()
	copy[0]["type"] = &"patrol"
	assert_eq(strip.get_entries()[0].get("type"), &"move", "stored entries cannot be mutated by callers")
