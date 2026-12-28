extends "res://tests/framework/test_case.gd"
## Clickable training-queue strip: chips show the queue and clicking a chip
## emits its queue index; empty queues hide the strip; HUD wiring forwards the
## selected building entity id to cancel_production_requested.


func test_strip_shows_chips_and_emits_cancel_index() -> void:
	var strip := ProductionQueueStrip.new()
	add_root_node(strip)
	var cancelled: Array[int] = []
	strip.cancel_index_requested.connect(func(index: int) -> void: cancelled.append(index))
	strip.set_queue(
		[
			{"unit_id": &"unit.swordsman", "is_drill": false},
			{"unit_id": &"unit.spearman", "is_drill": true},
		],
		0.5, 42, {&"unit.swordsman": "Swordsman", &"unit.spearman": "Spearman"}
	)
	assert_true(strip.is_showing(), "strip visible when the queue has entries")
	assert_eq(strip.get_building_entity_id(), 42, "building entity id stored")
	assert_eq(strip.get_chip_texts(), ["✕ 1 Swordsman 50%", "✕ 2 Spearman drill"], "chip labels carry order, progress and drill")
	var second: Button = strip.get_chip_button(1)
	assert_not_null(second, "second queue chip exists")
	if second != null:
		second.pressed.emit()
	assert_eq(cancelled, [1], "clicking a chip emits its queue index")
	strip.set_queue([], 0.0, 0, {})
	assert_false(strip.is_showing(), "empty queue hides the strip")
	assert_false(strip.visible, "strip node hidden when empty")


func test_hud_queue_strip_forwards_cancel_with_building_id() -> void:
	var packed: PackedScene = load("res://scenes/ui/skirmish_hud.tscn") as PackedScene
	var hud: SkirmishHud = packed.instantiate() as SkirmishHud
	add_root_node(hud)
	await wait_physics_frames(2)
	var cancel_events: Array = []
	hud.cancel_production_requested.connect(func(building_id: int, index: int) -> void:
		cancel_events.append([building_id, index])
	)
	hud.set_selection_context({
		"empty": false, "kind": "building", "owner": "own", "context_key": "building:5:1",
		"icon_key": &"building.barracks", "kicker": "Your Building", "title": "Barracks",
		"hp_current": 400.0, "hp_max": 400.0, "health_text": "HP 400 / 400",
		"status": "Constructed", "has_own_worker": false, "building_id": &"building.barracks",
		"building_entity_id": 5, "constructed": true, "build_progress": 1.0, "show_focus": true,
	})
	hud.update_training_queue([
		{"unit_id": &"unit.swordsman", "is_drill": false},
		{"unit_id": &"unit.swordsman", "is_drill": false},
	], 0.25)
	var strip: ProductionQueueStrip = hud.get_production_queue_strip()
	assert_not_null(strip, "HUD owns a production queue strip")
	if strip == null:
		return
	assert_true(strip.is_showing(), "strip shows the selected building queue")
	var chip: Button = strip.get_chip_button(1)
	assert_not_null(chip, "queue chip exists")
	if chip != null:
		chip.pressed.emit()
	assert_eq(cancel_events, [[5, 1]], "chip click forwards building entity id and queue index")
	hud.update_training_queue([], 0.0)
	assert_false(strip.is_showing(), "emptying the queue hides the strip")
