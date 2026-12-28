extends "res://tests/framework/test_case.gd"
## Integration tests for the minimap-side resource column, hover tooltips
## (production rate + worker breakdown) and idle-worker button on the real
## SkirmishMatch composition at 1600x900 and 1280x720.

const MATCH_SCENE_PATH: String = "res://scenes/match/skirmish_match.tscn"
const PLAYER: int = 1


func after_each() -> void:
	var window: Window = get_scene_tree().root
	if window.content_scale_size != Vector2i(1600, 900):
		window.content_scale_size = Vector2i(1600, 900)
	if window.size != Vector2i(1600, 900):
		window.size = Vector2i(1600, 900)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame


func _spawn_match() -> SkirmishMatch:
	MatchSetupState.reset()
	MatchSetupState.configure(&"nation.aurelith", &"nation.ironvale", 4242, &"duel", {
		"fog_of_war_enabled": false,
	})
	var packed: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	assert_not_null(packed, "skirmish_match.tscn loads")
	var match_scene: SkirmishMatch = packed.instantiate() as SkirmishMatch
	add_root_node(match_scene)
	var world: Variant = match_scene.get_world()
	if world != null and world.has_method("set_ai_enabled"):
		world.call("set_ai_enabled", false)
	if world != null and world.has_method("set_physics_process"):
		world.call("set_physics_process", false)
	match_scene.get_camera_rig().edge_pan_enabled = false
	await wait_physics_frames(6)
	match_scene.get_hud().refresh_resource_insights()
	match_scene.refresh_hud()
	await wait_physics_frames(2)
	return match_scene


func _workers(world: Variant, player_id: int = PLAYER) -> Array:
	var result: Array = []
	for unit: Variant in world.call("get_units", player_id):
		if unit != null and is_instance_valid(unit) and bool(unit.call("is_worker")):
			result.append(unit)
	return result


func _wood_node(world: Variant) -> Variant:
	var fallback: Variant = null
	for node: Variant in world.call("get_resource_nodes"):
		if node == null or not is_instance_valid(node):
			continue
		if not node.has_method("get_gathered_kind"):
			continue
		if StringName(node.call("get_gathered_kind")) != &"wood":
			continue
		if node.has_method("get_resource_kind") and StringName(node.call("get_resource_kind")) == &"logs":
			return node
		if fallback == null:
			fallback = node
	return fallback


func _set_viewport_size(size: Vector2i) -> void:
	var window: Window = get_scene_tree().root
	if window.content_scale_size != size:
		window.content_scale_size = size
	if window.size != size:
		window.size = size
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	await wait_physics_frames(2)


func _push_mouse_button(position: Vector2, pressed: bool, shift: bool = false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = position
	event.global_position = position
	event.shift_pressed = shift
	if pressed:
		event.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_scene_tree().root.push_input(event)


func _real_click(position: Vector2, shift: bool = false) -> void:
	var window: Window = get_scene_tree().root
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	window.push_input(motion)
	await get_scene_tree().process_frame
	_push_mouse_button(position, true, shift)
	await get_scene_tree().process_frame
	_push_mouse_button(position, false, shift)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame


func _label_fits(label: Label, container_rect: Rect2, tag: String) -> void:
	assert_true(label != null, "%s label exists" % tag)
	if label == null:
		return
	assert_true(label.visible and not label.text.strip_edges().is_empty(), "%s label carries text" % tag)
	assert_true(container_rect.encloses(label.get_global_rect()), "%s stays inside its row (%s in %s)" % [tag, label.get_global_rect(), container_rect])
	assert_true(label.get_minimum_size().x <= label.size.x + 0.5, "%s text is not clipped (%s > %s)" % [tag, label.get_minimum_size().x, label.size.x])
	assert_true(label.get_minimum_size().y <= label.size.y + 0.5, "%s line height fits" % tag)
	assert_false(label.text.contains("…") or label.text.contains("..."), "%s has no ellipsis" % tag)
	assert_true(label.get_theme_font_size(&"font_size") >= 12, "%s stays readable" % tag)


func test_resource_column_structure_values_and_layout_at_two_resolutions() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var hud: SkirmishHud = match_scene.get_hud()
	var world: Variant = match_scene.get_world()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var column: Control = hud.get_resource_column()
	var idle_button: Button = hud.get_idle_workers_button()
	var tooltip: Control = hud.get_resource_tooltip()
	assert_not_null(column, "resource column exists")
	assert_not_null(idle_button, "idle workers button exists")
	assert_not_null(tooltip, "resource tooltip exists")
	assert_false(tooltip.visible, "tooltip starts hidden")
	assert_true(column.is_visible_in_tree(), "resource column visible in normal play")
	assert_true(idle_button.is_visible_in_tree(), "idle workers button visible in normal play")

	# Four stacked resource rows in fixed wood/stone/gold/food order.
	var expected_order: Array[StringName] = [&"wood", &"stone", &"gold", &"food"]
	var rows: Array[Control] = []
	for kind: StringName in expected_order:
		var row: Control = hud.get_resource_row(kind)
		assert_not_null(row, "%s row exists" % String(kind))
		if row != null:
			rows.append(row)
	assert_eq(rows.size(), 4, "four resource rows")
	var previous_bottom: float = -1.0
	for index: int in range(rows.size()):
		var row: Control = rows[index]
		var rect: Rect2 = row.get_global_rect()
		assert_true(rect.size.x > 0.0 and rect.size.y > 0.0, "row %d has size" % index)
		assert_true(rect.position.y > previous_bottom - 0.5, "row %d stacks below the previous row" % index)
		previous_bottom = rect.end.y
		assert_almost_eq(rect.position.x, rows[0].get_global_rect().position.x, 0.5, "row %d shares the column left edge" % index)
		var icon: TextureRect = row.find_child("*Icon", true, false) as TextureRect
		assert_true(icon != null and icon.texture != null, "row %d carries a resource icon" % index)

	# Column values mirror update_resources/update_food.
	hud.update_resources(200, 100, 50, 75)
	assert_eq(hud.get_column_value_text(&"wood"), "200", "wood column value")
	assert_eq(hud.get_column_value_text(&"stone"), "100", "stone column value")
	assert_eq(hud.get_column_value_text(&"gold"), "50", "gold column value")
	assert_eq(hud.get_column_value_text(&"food"), "75", "food column value")
	hud.update_food(90)
	assert_eq(hud.get_column_value_text(&"food"), "90", "food column follows update_food")
	hud.update_resources(1234, 987, 654, 321)
	assert_eq(hud.get_column_value_text(&"wood"), "1234", "large wood value")
	assert_eq(hud.get_column_value_text(&"stone"), "987", "large stone value")
	assert_eq(hud.get_column_value_text(&"gold"), "654", "large gold value")
	assert_eq(hud.get_column_value_text(&"food"), "321", "large food value")

	# Select a worker so the CommandMenu is docked during the layout checks.
	var workers: Array = _workers(world)
	assert_greater(float(workers.size()), 0.0, "own workers exist")
	if not workers.is_empty():
		match_scene.get_selection().select_only(workers[0])
		match_scene.refresh_hud()
		await get_scene_tree().process_frame

	for target: Vector2i in [Vector2i(1600, 900), Vector2i(1280, 720)]:
		await _set_viewport_size(target)
		match_scene.refresh_hud()
		await get_scene_tree().process_frame
		await get_scene_tree().process_frame
		var viewport_rect := Rect2(Vector2.ZERO, Vector2(target))
		var tag: String = "hud@%dx%d" % [target.x, target.y]
		var column_rect: Rect2 = column.get_global_rect()
		var button_rect: Rect2 = idle_button.get_global_rect()
		var minimap: Control = hud.get_minimap()
		var minimap_rect: Rect2 = minimap.get_global_rect()
		var menu: Control = hud.get_command_menu()
		var menu_rect: Rect2 = menu.get_global_rect()
		assert_true(viewport_rect.encloses(column_rect), "%s: column inside viewport (%s)" % [tag, column_rect])
		assert_true(viewport_rect.encloses(button_rect), "%s: idle button inside viewport (%s)" % [tag, button_rect])
		assert_greater(column_rect.size.x, 150.0, "%s: column is wide enough for labels" % tag)
		assert_almost_eq(column_rect.position.x, minimap_rect.position.x, 1.0, "%s: column hugs the minimap left edge" % tag)
		assert_almost_eq(button_rect.position.x, column_rect.position.x, 1.0, "%s: idle button shares the column left edge" % tag)
		assert_almost_eq(button_rect.size.x, column_rect.size.x, 1.0, "%s: idle button matches column width" % tag)
		assert_less_equal(column_rect.end.y + 4.0, button_rect.position.y, "%s: column sits above the idle button" % tag)
		assert_less_equal(button_rect.end.y + 8.0, minimap_rect.position.y, "%s: idle button sits above the minimap" % tag)
		for card_name: String in ["MatchStrip", "TopRightBar", "Minimap", "CommandMenu"]:
			var card: Control = hud.get_node("Root/%s" % card_name) as Control
			if card != null and card.is_visible_in_tree():
				var card_rect: Rect2 = card.get_global_rect()
				assert_false(column_rect.intersects(card_rect), "%s: column never overlaps %s" % [tag, card_name])
				assert_false(button_rect.intersects(card_rect), "%s: idle button never overlaps %s" % [tag, card_name])
		for removed_name: String in ["CombatLogButton", "HelpToggleTile", "HudToggleTile"]:
			assert_null(hud.find_child(removed_name, true, false), "%s: bottom-right button %s is absent" % [tag, removed_name])
		assert_false(column_rect.intersects(button_rect), "%s: column and idle button do not overlap" % tag)
		# Existing minimap band contract stays intact.
		assert_almost_eq(minimap_rect.end.y, float(target.y) - 20.0, 1.0, "%s: minimap stays 20 px from bottom" % tag)
		assert_almost_eq(menu_rect.position.x, minimap_rect.end.x + 10.0, 0.6, "%s: menu stays 10 px right of minimap" % tag)
		assert_almost_eq(menu_rect.end.x, float(target.x) - 20.0, 0.6, "%s: menu reaches the 20 px right margin" % tag)
		assert_false(hud._is_point_over_visible_card(Vector2(float(target.x) - 6.0, float(target.y) - 10.0)), "%s: bottom-right corner stays clean" % tag)
		# Row labels and values fit without ellipsis; the idle caption fits too.
		for index: int in range(expected_order.size()):
			var kind: StringName = expected_order[index]
			var row: Control = hud.get_resource_row(kind)
			var row_rect: Rect2 = row.get_global_rect()
			assert_true(column_rect.encloses(row_rect), "%s: %s row inside column" % [tag, String(kind)])
			var name_label: Label = row.get_node_or_null(NodePath("Column%sName" % String(kind).capitalize())) as Label
			var value_label: Label = row.get_node_or_null(NodePath("Column%sValue" % String(kind).capitalize())) as Label
			_label_fits(name_label, row_rect, "%s: %s name" % [tag, String(kind)])
			_label_fits(value_label, row_rect, "%s: %s value" % [tag, String(kind)])
			assert_eq(value_label.text, hud.get_column_value_text(kind), "%s: %s value label matches" % [tag, String(kind)])
		var button_font: Font = idle_button.get_theme_font(&"font")
		var button_font_size: int = idle_button.get_theme_font_size(&"font_size")
		var text_width: float = button_font.get_string_size(idle_button.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, button_font_size).x
		assert_true(text_width <= button_rect.size.x - 8.0, "%s: idle button text fits (%s <= %s)" % [tag, text_width, button_rect.size.x])
		assert_false(idle_button.text.contains("…") or idle_button.text.contains("..."), "%s: idle button has no ellipsis" % tag)
		assert_true(idle_button.get_theme_font_size(&"font_size") >= 12, "%s: idle button text is readable" % tag)
		# The new controls consume world clicks through the HUD card guard.
		assert_true(hud._is_point_over_visible_card(column_rect.get_center()), "%s: column blocks world clicks" % tag)
		assert_true(hud._is_point_over_visible_card(button_rect.get_center()), "%s: idle button blocks world clicks" % tag)
	assert_eq(controller.get_idle_worker_count(), 2, "two starting workers stay idle for the idle button")


func test_resource_tooltip_hover_rate_and_worker_breakdown() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var hud: SkirmishHud = match_scene.get_hud()
	var world: Variant = match_scene.get_world()
	var column: Control = hud.get_resource_column()
	var minimap_rect: Rect2 = hud.get_minimap().get_global_rect()
	var wood_row: Control = hud.get_resource_row(&"wood")
	var stone_row: Control = hud.get_resource_row(&"stone")
	var idle_button: Button = hud.get_idle_workers_button()
	var tooltip: Control = hud.get_resource_tooltip()
	var tooltip_label: Label = hud.get_resource_tooltip_label()
	assert_not_null(wood_row, "wood row exists")
	assert_not_null(stone_row, "stone row exists")
	assert_not_null(tooltip_label, "tooltip label exists")

	# Baseline wallet snapshot, then one +10 wood delivery.
	var res: Dictionary = world.call("get_player_resources", PLAYER) as Dictionary
	hud.update_resources(int(res.wood), int(res.stone), int(res.gold), int(res.food))
	world.call("deposit_resource", PLAYER, &"wood", 10)
	hud.update_resources(int(res.wood) + 10, int(res.stone), int(res.gold), int(res.food))
	hud.refresh_resource_insights()
	assert_almost_eq(hud.get_resource_rate_per_minute(&"wood"), 120.0, 0.5, "+10 wood inside the 5 s floor span = +120/min")
	assert_almost_eq(hud.get_resource_rate_per_minute(&"stone"), 0.0, 0.001, "untouched stone rate stays zero")

	# Hover Wood: tooltip opens with rate + worker breakdown, styled and clear of HUD cards.
	wood_row.mouse_entered.emit()
	assert_true(hud.is_resource_tooltip_visible(), "hovering a resource row opens the tooltip")
	await get_scene_tree().process_frame
	var expected_wood: String = ResourceHudRates.format_tooltip(
		&"wood", hud.get_resource_rate_per_minute(&"wood"), ResourceHudRates.collect_worker_counts(world, PLAYER)
	)
	assert_eq(tooltip_label.text, expected_wood, "tooltip label matches the pure formatter")
	assert_true(tooltip_label.text.begins_with("Wood — +"), "tooltip starts with resource + rate (%s)" % tooltip_label.text)
	assert_true(tooltip_label.text.contains("/ min ·"), "tooltip separates rate and workers (%s)" % tooltip_label.text)
	assert_true(tooltip_label.text.ends_with("no workers gathering"), "idle workers report no workers gathering (%s)" % tooltip_label.text)
	var tooltip_rect: Rect2 = tooltip.get_global_rect()
	var viewport_rect := Rect2(Vector2.ZERO, hud.get_viewport_size())
	assert_true(viewport_rect.encloses(tooltip_rect), "tooltip stays inside the viewport (%s)" % tooltip_rect)
	assert_greater(tooltip_rect.position.x, column.get_global_rect().end.x, "tooltip opens to the right of the column")
	assert_false(tooltip_rect.intersects(minimap_rect), "tooltip never covers the minimap")
	assert_false(tooltip_label.text.contains("…") or tooltip_label.text.contains("..."), "tooltip copy has no ellipsis")
	assert_eq(tooltip_label.autowrap_mode, TextServer.AUTOWRAP_OFF, "tooltip copy stays on one readable line")
	assert_true(tooltip_label.get_minimum_size().x <= tooltip_label.size.x + 0.5, "tooltip label is not clipped")

	# Live refresh while hovering: another +20 wood raises the shown rate in place.
	world.call("deposit_resource", PLAYER, &"wood", 20)
	hud.update_resources(int(res.wood) + 30, int(res.stone), int(res.gold), int(res.food))
	hud.refresh_resource_insights()
	var refreshed_expected: String = ResourceHudRates.format_tooltip(
		&"wood", hud.get_resource_rate_per_minute(&"wood"), ResourceHudRates.collect_worker_counts(world, PLAYER)
	)
	assert_eq(tooltip_label.text, refreshed_expected, "tooltip refreshes while hovered")
	assert_true(hud.get_resource_rate_per_minute(&"wood") > 120.0, "rate climbs with the new delivery")
	assert_true(tooltip_label.text.begins_with("Wood — +3"), "refreshed rate shows +30 over the floor span (%s)" % tooltip_label.text)
	assert_true(hud.is_resource_tooltip_visible(), "tooltip stays open across the refresh")

	# Switching rows swaps resource + copy; leaving hides the tooltip.
	stone_row.mouse_entered.emit()
	assert_true(hud.is_resource_tooltip_visible(), "hovering stone keeps the tooltip open")
	assert_true(tooltip_label.text.begins_with("Stone — +0 / min · no workers gathering"), "stone tooltip copy (%s)" % tooltip_label.text)
	wood_row.mouse_entered.emit()
	stone_row.mouse_exited.emit()
	assert_true(tooltip_label.text.begins_with("Wood — +"), "exiting the old row never hides the new row hover")
	wood_row.mouse_exited.emit()
	assert_false(hud.is_resource_tooltip_visible(), "mouse exit hides the tooltip")
	assert_true(tooltip_label.text.is_empty(), "hidden tooltip clears its label")

	# Worker breakdown from live world tasks: one worker sent to chop a tree.
	var workers: Array = _workers(world)
	var tree: Variant = _wood_node(world)
	assert_not_null(tree, "a wood node exists")
	assert_greater(float(workers.size()), 0.0, "own workers exist")
	if tree != null and not workers.is_empty():
		var worker_id: int = int(workers[0].get("entity_id"))
		var single_ids: Array[int] = [worker_id]
		assert_true(bool(world.call("request_gather", PLAYER, single_ids, int(tree.get("entity_id")))), "gather order accepted")
		wood_row.mouse_entered.emit()
		hud.refresh_resource_insights()
		assert_true(tooltip_label.text.contains("· 1 worker (1 gathering, 0 delivering)"), "wood tooltip counts the gatherer (%s)" % tooltip_label.text)
		# Advance until the worker hauls cargo back: delivering count appears.
		var unit: Variant = workers[0]
		var elapsed: float = 0.0
		while elapsed < 40.0 and StringName(unit.call("get_task")) != &"deliver":
			world.call("advance", 0.1)
			elapsed += 0.1
		assert_eq(StringName(unit.call("get_task")), &"deliver", "worker enters the deliver task")
		hud.refresh_resource_insights()
		assert_true(tooltip_label.text.contains("1 delivering"), "delivering worker is counted (%s)" % tooltip_label.text)
		assert_true(tooltip_label.text.begins_with("Wood — +"), "tooltip keeps rate and worker copy together")

	# Idle button hover uses the shared tooltip panel with the contract copy.
	wood_row.mouse_exited.emit()
	idle_button.mouse_entered.emit()
	assert_true(hud.is_resource_tooltip_visible(), "hovering the idle button opens the tooltip")
	assert_eq(tooltip_label.text, "Select idle worker (.) — Shift+click selects all idle workers", "idle button tooltip copy")
	var idle_tip_rect: Rect2 = tooltip.get_global_rect()
	assert_true(viewport_rect.encloses(idle_tip_rect), "idle tooltip stays inside the viewport")
	assert_false(idle_tip_rect.intersects(minimap_rect), "idle tooltip never covers the minimap")
	idle_button.mouse_exited.emit()
	assert_false(hud.is_resource_tooltip_visible(), "leaving the idle button hides the tooltip")

	# Tooltip hides on HUD hide, pause/input block and result overlay.
	wood_row.mouse_entered.emit()
	assert_true(hud.is_resource_tooltip_visible(), "tooltip open before hide check")
	hud.set_hud_visible(false)
	assert_false(hud.is_resource_tooltip_visible(), "hiding the HUD hides the tooltip")
	wood_row.mouse_exited.emit()
	hud.set_hud_visible(true)
	wood_row.mouse_entered.emit()
	assert_true(hud.is_resource_tooltip_visible(), "tooltip open after HUD restore")
	hud.set_input_blocked(true)
	assert_false(hud.is_resource_tooltip_visible(), "pause/input block hides the tooltip")
	hud.set_input_blocked(false)
	wood_row.mouse_entered.emit()
	assert_true(hud.is_resource_tooltip_visible(), "tooltip reopens when unpaused")
	hud.show_result("VICTORY", "Test result")
	assert_false(hud.is_resource_tooltip_visible(), "result overlay hides the tooltip")
	hud.hide_result()
	wood_row.mouse_exited.emit()
	assert_false(hud.is_resource_tooltip_visible(), "tooltip hidden after cleanup")


func test_resource_tooltip_layout_at_1280x720() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var hud: SkirmishHud = match_scene.get_hud()
	await _set_viewport_size(Vector2i(1280, 720))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	var viewport_rect := Rect2(Vector2.ZERO, hud.get_viewport_size())
	for kind: StringName in ResourceHudRates.RESOURCE_ORDER:
		var row: Control = hud.get_resource_row(kind)
		assert_not_null(row, "%s row exists" % String(kind))
		if row == null:
			continue
		row.mouse_entered.emit()
		await get_scene_tree().process_frame
		var tooltip: Control = hud.get_resource_tooltip()
		assert_true(hud.is_resource_tooltip_visible(), "%s tooltip opens" % String(kind))
		var rect: Rect2 = tooltip.get_global_rect()
		assert_true(viewport_rect.encloses(rect), "%s tooltip fits at 1280x720 (%s)" % [String(kind), rect])
		for card_name: String in ["Minimap", "CommandMenu", "MatchStrip", "TopRightBar"]:
			var card: Control = hud.get_node("Root/%s" % card_name) as Control
			if card != null and card.is_visible_in_tree():
				assert_false(rect.intersects(card.get_global_rect()), "%s tooltip clear of %s" % [String(kind), card_name])
		row.mouse_exited.emit()
		assert_false(hud.is_resource_tooltip_visible(), "%s tooltip hides on exit" % String(kind))


func test_idle_workers_button_states_selection_and_fallback() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var hud: SkirmishHud = match_scene.get_hud()
	var world: Variant = match_scene.get_world()
	var controller: SkirmishInputController = match_scene.get_input_controller()
	var selection: SkirmishSelection = match_scene.get_selection()
	var button: Button = hud.get_idle_workers_button()
	var workers: Array = _workers(world)
	assert_eq(workers.size(), 2, "two starting workers")
	var worker_ids: Array[int] = []
	for worker: Variant in workers:
		worker_ids.append(int(worker.get("entity_id")))

	# Starting state: both workers idle -> enabled button with live count.
	hud.refresh_resource_insights()
	assert_eq(controller.get_idle_worker_count(), 2, "controller reports two idle workers")
	assert_eq(hud.get_idle_worker_count(), 2, "HUD mirrors the controller idle count")
	assert_eq(button.text, "Idle workers: 2", "idle button text")
	assert_eq(hud.get_idle_workers_text(), "Idle workers: 2", "idle button text getter")
	assert_false(button.disabled, "idle button enabled with idle workers")
	assert_eq(hud.get_idle_workers_tooltip_text(), "Select idle worker (.) — Shift+click selects all idle workers", "idle tooltip contract")
	assert_true(button.get_theme_font_size(&"font_size") >= 12, "idle button text is readable")

	# Busy workers: dimmed/disabled at 0 and the button ignores presses.
	var tree: Variant = _wood_node(world)
	assert_not_null(tree, "a wood node exists for busy orders")
	if tree != null:
		assert_true(bool(world.call("request_gather", PLAYER, worker_ids, int(tree.get("entity_id")))), "both workers sent gathering")
	selection.clear()
	hud.refresh_resource_insights()
	assert_eq(hud.get_idle_worker_count(), 0, "no idle workers while gathering")
	assert_eq(button.text, "Idle workers: 0", "zero idle copy")
	assert_true(button.disabled, "idle button disabled at zero")
	var enabled_color: Color = button.get_theme_color(&"font_color")
	var disabled_color: Color = button.get_theme_color(&"font_disabled_color")
	assert_true(disabled_color != enabled_color, "disabled idle button text uses a distinct disabled color")
	assert_true(
		disabled_color.get_luminance() < enabled_color.get_luminance(),
		"disabled idle button text is dimmed relative to enabled"
	)
	assert_true(disabled_color.a >= 0.9, "disabled idle button text keeps accessible opacity")
	assert_false(hud.press_idle_workers_button(false), "disabled button rejects presses")
	assert_eq(selection.get_count(), 0, "rejected press leaves selection empty")

	# Live refresh: stopping the workers restores the count through _process.
	assert_true(bool(world.call("request_stop", PLAYER, worker_ids)), "workers stopped")
	hud._process(0.6)
	assert_eq(hud.get_idle_worker_count(), 2, "live timer refresh picks up idle workers")
	assert_eq(button.text, "Idle workers: 2", "idle copy refreshes live")
	assert_false(button.disabled, "idle button re-enables after the refresh")

	# Click selects the next idle worker; Shift+click selects all idle workers.
	selection.clear()
	assert_true(hud.press_idle_workers_button(false), "plain press selects an idle worker")
	assert_eq(selection.get_count(), 1, "plain press selects one worker")
	var primary: Variant = selection.get_primary()
	assert_not_null(primary, "selected worker exists")
	if primary != null:
		assert_true(worker_ids.has(int(primary.get("entity_id"))), "plain press selected an idle worker")
	selection.clear()
	assert_true(hud.press_idle_workers_button(true), "additive press selects all idle workers")
	assert_eq(selection.get_count(), 2, "additive press selects every idle worker")

	# Real mouse clicks on the button: plain then Shift+click.
	selection.clear()
	var center: Vector2 = button.get_global_rect().get_center()
	await _real_click(center, false)
	assert_eq(selection.get_count(), 1, "real click selects one idle worker")
	selection.clear()
	await _real_click(center, true)
	assert_eq(selection.get_count(), 2, "real Shift+click selects all idle workers")

	# Defensive has_method wiring: a controller without idle APIs falls back to
	# the world-derived count and never crashes on press.
	var fake_controller := RefCounted.new()
	hud.set_input_controller(fake_controller)
	hud.refresh_resource_insights()
	assert_eq(hud.get_idle_worker_count(), 2, "fallback count derives idle workers from the world")
	assert_eq(button.text, "Idle workers: 2", "fallback keeps the idle copy current")
	selection.clear()
	assert_false(hud.press_idle_workers_button(false), "missing controller methods fail safely")
	assert_eq(selection.get_count(), 0, "failed controller call selects nothing")
	hud.set_input_controller(null)
	hud.refresh_resource_insights()
	assert_eq(hud.get_idle_worker_count(), 2, "null controller still uses the world fallback")

	# Restored controller drives selection again.
	hud.set_input_controller(controller)
	hud.refresh_resource_insights()
	selection.clear()
	assert_true(hud.press_idle_workers_button(false), "restored controller selects an idle worker")
	assert_eq(selection.get_count(), 1, "restored controller selects one worker")


func _labels_in(node: Node) -> Array[Label]:
	var result: Array[Label] = []
	if node == null:
		return result
	for child: Node in node.find_children("*", "Label", true, false):
		if child is Label:
			result.append(child as Label)
	return result


func test_single_resource_readout_objective_strip_and_no_title_card() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var hud: SkirmishHud = match_scene.get_hud()
	match_scene.refresh_hud()
	await get_scene_tree().process_frame

	# Title card, map subtitle and top resource bar are gone from scene and tree.
	var scene_file: FileAccess = FileAccess.open("res://scenes/ui/skirmish_hud.tscn", FileAccess.READ)
	assert_not_null(scene_file, "HUD scene readable")
	if scene_file != null:
		var scene_text: String = scene_file.get_as_text()
		for removed_name: String in ["TitleCard", "ResourceBar", "GameTitleLabel", "MapSubtitleLabel", "ResourceSubLabel", "PopulationLabel"]:
			assert_false(scene_text.contains("name=\"%s\"" % removed_name), "%s stays removed from the scene" % removed_name)
	for removed_path: String in [
		"Root/TitleCard", "Root/ResourceBar", "Root/TitleCard/TitleMargin/TitleColumn/GameTitleLabel",
		"Root/TitleCard/TitleMargin/TitleColumn/MapSubtitleLabel",
	]:
		assert_null(hud.get_node_or_null(NodePath(removed_path)), "removed HUD node %s" % removed_path)
	assert_null(hud.find_child("ResourceSubLabel", true, false), "old objective sub-label removed")
	assert_eq(hud.get_map_name(), "Test Valley #4242 | Aurelith Compact vs Ironvale Clans | Skirmish", "map metadata stays available as data")
	hud.set_map_subtitle("Renamed metadata")
	assert_eq(hud.get_map_name(), "Renamed metadata", "set_map_subtitle compatibility alias stores data only")
	assert_null(hud.find_child("MapSubtitleLabel", true, false), "subtitle text is not rendered")

	# Only one visible readout per resource + population in the whole HUD tree.
	hud.update_resources(4321, 987, 654, 321)
	hud.update_population(7, 20)
	await get_scene_tree().process_frame
	var resource_bar_nodes: Array[Node] = hud.find_children("ResourceBar", "", true, false)
	assert_true(resource_bar_nodes.is_empty(), "no ResourceBar node anywhere in the HUD tree")
	var expected_values: Dictionary = {
		"Wood": "4321", "Stone": "987", "Gold": "654", "Food": "321", "Pop": "7 / 20",
	}
	for word: String in expected_values.keys():
		var value_text: String = str(expected_values[word])
		var name_labels: int = 0
		var value_labels: int = 0
		for label: Label in _labels_in(hud.get_hud_root()):
			if not label.is_visible_in_tree():
				continue
			if label.text == word:
				name_labels += 1
			if label.text == value_text:
				value_labels += 1
			assert_false(label.text.contains(word + " " + value_text), "no combined duplicate readout (%s)" % label.text)
		assert_eq(name_labels, 1, "exactly one visible %s column label" % word)
		assert_eq(value_labels, 1, "exactly one visible %s value readout (%s)" % [word, value_text])
	assert_eq(hud.get_column_value_text(&"wood"), "4321", "wood column remains the single readout")
	assert_eq(hud.get_column_value_text(&"stone"), "987", "stone column remains the single readout")
	assert_eq(hud.get_column_value_text(&"gold"), "654", "gold column remains the single readout")
	assert_eq(hud.get_column_value_text(&"food"), "321", "food column remains the single readout")
	var population_value: Label = hud.get_node(^"%ColumnPopulationValue") as Label
	assert_not_null(population_value, "population row lives inside the minimap column")
	assert_eq(population_value.text, "7 / 20", "population row shows used / cap")
	var column_rect: Rect2 = hud.get_resource_column().get_global_rect()
	assert_true(column_rect.encloses(population_value.get_global_rect()), "population row sits inside the resource column")
	assert_true(column_rect.encloses((hud.get_resource_row(&"food") as Control).get_global_rect()), "food row sits above population")
	var pop_row: Control = hud.get_node(^"%ResourceRowPopulation") as Control
	assert_not_null(pop_row, "population row node exists")
	assert_true(pop_row.get_global_rect().position.y > (hud.get_resource_row(&"food") as Control).get_global_rect().position.y, "population row stacks under food")

	# Old title/resource text never appears in the top band of the HUD tree.
	for label: Label in _labels_in(hud.get_hud_root()):
		if not label.is_visible_in_tree():
			continue
		assert_false(label.text.contains("WARS OF ZURNA"), "game title no longer rendered (%s)" % label.text)
		assert_false(label.text.contains("Skirmish") and label.text.contains("vs"), "nation/map subtitle no longer rendered (%s)" % label.text)
		for forbidden: String in ["Wood ", "Stone ", "Gold ", "Food ", "Population "]:
			assert_false(label.text.begins_with(forbidden), "no duplicate top-bar readout (%s)" % label.text)

	# Objective moved into a slim top-centre strip, not a title card.
	var strip: Control = hud.get_match_strip()
	var strip_rect: Rect2 = strip.get_global_rect()
	assert_not_null(strip, "match objective strip exists")
	assert_true(strip.is_visible_in_tree(), "objective strip visible")
	assert_true(strip_rect.size.y <= 40.0, "objective strip stays slim (%s)" % strip_rect)
	assert_almost_eq(strip_rect.position.y, 16.0, 0.5, "objective strip pinned near the top")
	assert_almost_eq(strip_rect.get_center().x, hud.get_viewport_size().x * 0.5, 1.0, "objective strip centred")
	assert_eq(hud.get_objective_label().text, hud.get_objective_text(), "objective label carries the objective copy")
	assert_false(hud.get_objective_label().text.is_empty(), "objective copy is present")
	assert_true(strip_rect.size.x >= hud.get_objective_label().get_minimum_size().x, "objective copy is not clipped")
	assert_false(hud.get_objective_label().text.contains("…") or hud.get_objective_label().text.contains("..."), "objective copy has no ellipsis")


func _push_key(keycode: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = pressed
	if keycode == KEY_H:
		event.unicode = 104
	get_scene_tree().root.push_input(event)


func test_top_right_menu_button_chat_box_layout_and_pause_flow() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var hud: SkirmishHud = match_scene.get_hud()
	var menu_button: Button = hud.get_menu_button()
	var chat_box: Control = hud.get_chat_box()
	var chat_input: LineEdit = hud.get_chat_input()
	var send_button: Button = hud.get_chat_send_button()
	var log_button: Button = hud.get_chat_log_button()
	var glyph: TextureRect = hud.get_node(^"%ChatGlyph") as TextureRect
	var top_bar: Control = hud.get_top_right_bar()
	var strip: Control = hud.get_match_strip()
	assert_not_null(menu_button, "menu button exists")
	assert_not_null(chat_box, "chat box exists")
	assert_not_null(chat_input, "chat input exists")
	assert_not_null(send_button, "chat send button exists")
	assert_not_null(log_button, "chat log button exists")
	assert_eq(menu_button.text, hud.get_menu_button_text(), "menu button text")
	assert_eq(menu_button.text, "Menu", "menu button labelled Menu")
	assert_eq(menu_button.tooltip_text, "Menu (Esc)", "menu button tooltip contract")
	assert_eq(hud.get_menu_button_tooltip(), "Menu (Esc)")
	assert_eq(menu_button.focus_mode, Control.FOCUS_ALL, "menu button accepts keyboard focus")
	assert_true(menu_button.is_visible_in_tree(), "menu button visible in normal play")
	assert_true(chat_box.is_visible_in_tree(), "chat box visible in normal play")
	assert_true(glyph != null and glyph.texture != null, "chat glyph texture assigned")
	assert_eq(chat_input.placeholder_text, "Message all", "chat placeholder")
	assert_eq(chat_input.tooltip_text, "Message all — Enter to send, Esc to cancel", "chat input tooltip")
	assert_eq(chat_input.max_length, ChatPolicy.MAX_MESSAGE_LENGTH, "chat input respects policy cap")
	assert_true(chat_input.editable, "offline chat input starts editable")
	assert_false(send_button.disabled, "offline send button starts enabled")
	assert_true(send_button.is_visible_in_tree() and log_button.is_visible_in_tree(), "chat controls visible")
	assert_false(hud.get_chat_unread_badge().visible, "unread badge hidden at zero")
	assert_true(hud.find_child("TitleCard", true, false) == null, "no title card in HUD")

	for target: Vector2i in [Vector2i(1600, 900), Vector2i(1280, 720)]:
		await _set_viewport_size(target)
		match_scene.refresh_hud()
		await get_scene_tree().process_frame
		await get_scene_tree().process_frame
		var tag: String = "top@%dx%d" % [target.x, target.y]
		var viewport_rect := Rect2(Vector2.ZERO, Vector2(target))
		var bar_rect: Rect2 = top_bar.get_global_rect()
		var box_rect: Rect2 = chat_box.get_global_rect()
		var button_rect: Rect2 = menu_button.get_global_rect()
		var strip_rect: Rect2 = strip.get_global_rect()
		assert_true(viewport_rect.encloses(bar_rect), "%s: top-right bar inside viewport (%s)" % [tag, bar_rect])
		assert_almost_eq(bar_rect.end.x, float(target.x) - 20.0, 0.6, "%s: top-right bar hugs 20 px margin" % tag)
		assert_almost_eq(bar_rect.position.y, 16.0, 0.6, "%s: top-right bar sits near the top" % tag)
		assert_true(bar_rect.encloses(box_rect), "%s: chat box inside the top-right bar" % tag)
		assert_true(bar_rect.encloses(button_rect), "%s: menu button inside the top-right bar" % tag)
		assert_false(box_rect.intersects(button_rect), "%s: chat box and menu button do not overlap" % tag)
		assert_true(box_rect.position.x < button_rect.position.x, "%s: chat box sits left of the menu button" % tag)
		assert_almost_eq(button_rect.end.x, float(target.x) - 20.0, 0.6, "%s: menu button hugs the right margin" % tag)
		assert_almost_eq(button_rect.size.y, box_rect.size.y, 1.0, "%s: chat box and menu button share height" % tag)
		assert_true(viewport_rect.encloses(strip_rect), "%s: objective strip inside viewport" % tag)
		assert_false(strip_rect.intersects(bar_rect), "%s: objective strip clear of top-right bar" % tag)
		assert_true(strip_rect.end.x + 8.0 <= bar_rect.position.x, "%s: objective strip keeps a gap to the top-right bar (%s vs %s)" % [tag, strip_rect, bar_rect])
		for other: Control in [
			hud.get_minimap(), hud.get_command_menu(), hud.get_resource_column(),
			hud.get_idle_workers_button(),
		]:
			assert_not_null(other, "%s: HUD card exists" % tag)
			if other != null:
				assert_false(bar_rect.intersects(other.get_global_rect()), "%s: top-right bar clear of %s" % [tag, other.name])
				assert_false(strip_rect.intersects(other.get_global_rect()), "%s: objective strip clear of %s" % [tag, other.name])
		for control: Control in [chat_input, send_button, log_button]:
			assert_true(box_rect.encloses(control.get_global_rect()), "%s: %s stays inside the chat box" % [tag, control.name])
			assert_true(control.get_theme_font_size(&"font_size") >= 12, "%s: %s text stays readable" % [tag, control.name])
		var send_font: Font = send_button.get_theme_font(&"font")
		var send_size: int = send_button.get_theme_font_size(&"font_size")
		assert_true(send_font.get_string_size(send_button.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, send_size).x <= send_button.size.x, "%s: Send label fits" % tag)
		assert_true(chat_input.get_minimum_size().x + 24.0 <= chat_input.size.x, "%s: chat input keeps a usable text width (%s)" % [tag, chat_input.size.x])
		assert_true(menu_button.get_theme_font_size(&"font_size") >= 13, "%s: menu button text readable" % tag)
		assert_false(menu_button.text.contains("…") or menu_button.text.contains("..."), "%s: menu label has no ellipsis" % tag)
		assert_true(hud._is_point_over_visible_card(box_rect.get_center()), "%s: chat box blocks world clicks" % tag)
		assert_true(hud._is_point_over_visible_card(button_rect.get_center()), "%s: menu button blocks world clicks" % tag)

	# Toast/banner never collides with the top-right bar or objective strip.
	hud.show_feedback("Feedback banner geometry check", false)
	await get_scene_tree().process_frame
	var toast: Control = hud.get_node(^"%FeedbackToast") as Control
	assert_true(toast.visible, "toast visible for overlap check")
	var toast_rect: Rect2 = toast.get_global_rect()
	assert_false(toast_rect.intersects(hud.get_top_right_bar().get_global_rect()), "toast clear of top-right bar")
	assert_false(toast_rect.intersects(hud.get_match_strip().get_global_rect()), "toast clear of objective strip")
	hud.show_feedback("", false)
	await get_scene_tree().process_frame

	# Menu button: keyboard focus + real mouse click route into SkirmishMatch's pause API.
	await _set_viewport_size(Vector2i(1600, 900))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	var requested: Array[int] = [0]
	hud.menu_requested.connect(func() -> void: requested[0] += 1)
	menu_button.grab_focus()
	await get_scene_tree().process_frame
	assert_true(menu_button.has_focus(), "menu button takes keyboard focus")
	assert_false(match_scene.is_pause_menu_open(), "pause closed before click")
	await _real_click(menu_button.get_global_rect().get_center())
	assert_true(match_scene.is_pause_menu_open(), "real click on Menu opens the pause menu")
	assert_eq(requested[0], 1, "menu_requested emitted once")
	assert_false(hud.get_chat_input().editable, "chat input locks while paused")
	match_scene.close_pause_menu()
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_false(match_scene.is_pause_menu_open(), "pause closes again")
	assert_true(hud.get_chat_input().editable, "chat input unlocks after pause closes")
	# Keyboard activation (Enter on focused Menu button).
	menu_button.grab_focus()
	await get_scene_tree().process_frame
	assert_true(menu_button.has_focus(), "menu button focused for keyboard activation")
	_push_key(KEY_ENTER, true)
	await get_scene_tree().process_frame
	_push_key(KEY_ENTER, false)
	await get_scene_tree().process_frame
	assert_true(match_scene.is_pause_menu_open(), "keyboard activation opens the pause menu")
	assert_eq(requested[0], 2, "keyboard activation emits menu_requested once")
	match_scene.close_pause_menu()
	await get_scene_tree().process_frame


func test_top_right_chat_box_enter_sends_esc_cancels_focus_hide_and_relay() -> void:
	var match_scene: SkirmishMatch = await _spawn_match()
	var hud: SkirmishHud = match_scene.get_hud()
	await _set_viewport_size(Vector2i(1600, 900))
	match_scene.refresh_hud()
	await get_scene_tree().process_frame
	var chat_input: LineEdit = hud.get_chat_input()
	var send_button: Button = hud.get_chat_send_button()
	var log_button: Button = hud.get_chat_log_button()
	var chat_panel: ChatPanel = hud.get_chat_panel()
	assert_not_null(chat_panel, "chat log panel exists")
	assert_true(chat_panel.is_log_only(), "chat log panel runs in log-only companion mode")
	assert_false(chat_panel.get_input_line_edit().is_visible_in_tree(), "panel hides its duplicate input row")
	assert_false(chat_panel.get_channel_button(&"global").is_visible_in_tree(), "log-only panel hides ALL channel chip")
	assert_false(chat_panel.get_channel_button(&"team").is_visible_in_tree(), "log-only panel hides TEAM channel chip")
	assert_false(chat_panel.is_open(), "chat log starts closed")
	assert_true(hud.get_chat_rendered_lines().size() >= 1, "offline chat starts with a system line")

	# Real click focuses the compact box and opens the log dock under the bar.
	await _real_click(chat_input.get_global_rect().get_center())
	assert_true(hud.is_chat_input_focused(), "clicking the chat box focuses it")
	assert_true(hud.is_chat_log_open(), "focusing the chat box opens the chat log")
	assert_true(chat_panel.is_open(), "ChatPanel reports open")
	var panel_rect: Rect2 = chat_panel.get_panel_rect()
	var viewport_rect: Rect2 = Rect2(Vector2.ZERO, hud.get_viewport_size())
	var bar_rect: Rect2 = hud.get_top_right_bar().get_global_rect()
	assert_true(viewport_rect.encloses(panel_rect), "chat log fits inside the viewport (%s)" % panel_rect)
	assert_almost_eq(panel_rect.end.x, bar_rect.end.x, 1.0, "chat log right edge aligns with the top bar")
	assert_true(panel_rect.position.y >= bar_rect.end.y + 4.0, "chat log docks below the top bar")
	assert_true(panel_rect.size.y >= 100.0 and panel_rect.size.y <= 150.0, "chat log stays compact for a short history (%s)" % panel_rect.size.y)
	for card_name: String in ["MatchStrip", "TopRightBar", "Minimap", "CommandMenu", "ResourceColumn", "IdleWorkersButton"]:
		var card: Control = hud.get_node_or_null(NodePath("Root/%s" % card_name)) as Control
		if card != null and card.is_visible_in_tree():
			assert_false(panel_rect.intersects(card.get_global_rect()), "open chat log clear of %s" % card_name)
	hud.show_feedback("Toast clear of chat log", false)
	await get_scene_tree().process_frame
	assert_false(panel_rect.intersects((hud.get_node(^"%FeedbackToast") as Control).get_global_rect()), "open chat log clear of the feedback toast")
	hud.show_feedback("", false)
	assert_true(hud._is_point_over_visible_card(panel_rect.get_center()), "open chat log blocks world clicks")

	# Typing a HUD hotkey letter while focused stays in chat and never hides the HUD.
	_push_key(KEY_H, true)
	await get_scene_tree().process_frame
	_push_key(KEY_H, false)
	await get_scene_tree().process_frame
	assert_true(hud.is_hud_visible(), "typing in chat never triggers hide-HUD")
	assert_true(hud.is_chat_input_focused(), "chat keeps focus after typing")

	# Enter sends through the ChatPanel validation + offline local echo.
	hud.set_chat_input_text("hello realm")
	var before_count: int = hud.get_chat_rendered_lines().size()
	_push_key(KEY_ENTER, true)
	await get_scene_tree().process_frame
	_push_key(KEY_ENTER, false)
	await get_scene_tree().process_frame
	var lines: Array[String] = hud.get_chat_rendered_lines()
	assert_eq(lines.size(), before_count + 1, "Enter appends one local echo line")
	assert_true(lines[lines.size() - 1].contains("Player") and lines[lines.size() - 1].contains("hello realm"), "local echo carries sender and text (%s)" % lines[lines.size() - 1])
	assert_eq(hud.get_chat_input_text(), "", "accepted message clears the compact input")
	assert_true(hud.is_chat_input_focused(), "Enter keeps focus for follow-up messages")
	assert_true(hud.is_chat_log_open(), "chat log stays open after sending")
	assert_eq(hud.get_chat_unread_count(), 0, "own local echo is never unread")

	# Esc leaves chat focus and closes the log without opening the pause menu.
	_push_key(KEY_ESCAPE, true)
	await get_scene_tree().process_frame
	_push_key(KEY_ESCAPE, false)
	await get_scene_tree().process_frame
	assert_false(hud.is_chat_input_focused(), "Esc releases chat focus")
	assert_false(hud.is_chat_log_open(), "Esc closes the chat log")
	assert_false(match_scene.is_pause_menu_open(), "Esc in chat does not open the pause menu")
	assert_true(hud.is_hud_visible(), "Esc in chat does not hide the HUD")

	# Clicking the world while typing releases chat focus and closes the log.
	await _real_click(chat_input.get_global_rect().get_center())
	assert_true(hud.is_chat_input_focused() and hud.is_chat_log_open(), "chat focused before world click")
	var world_point: Vector2 = Vector2(hud.get_viewport_size().x * 0.5, hud.get_viewport_size().y * 0.42)
	await _real_click(world_point)
	assert_false(hud.is_chat_input_focused(), "clicking the world releases chat focus")
	assert_false(hud.is_chat_log_open(), "clicking the world closes the chat log")
	assert_false(match_scene.is_pause_menu_open(), "world click never opens the pause menu")
	assert_true(hud.is_hud_visible(), "world click keeps the HUD visible")

	# Send button and validation notices.
	hud.set_chat_input_text("second line")
	await _real_click(send_button.get_global_rect().get_center())
	lines = hud.get_chat_rendered_lines()
	assert_eq(lines.size(), before_count + 2, "Send button appends a second line")
	assert_true(lines[lines.size() - 1].contains("second line"), "Send button submits the box text")
	assert_true(hud.is_chat_log_open(), "Send opens the log to show the notice/echo")
	hud.set_chat_input_text("   ")
	assert_true(hud.press_chat_send_button(), "Send button press is accepted")
	await get_scene_tree().process_frame
	assert_eq(hud.get_chat_rendered_lines().size(), before_count + 2, "blank message is not echoed")
	assert_eq(chat_panel.get_notice_label().text, ChatPanel.NOTICE_EMPTY, "blank message surfaces the notice")
	assert_true(chat_panel.get_notice_label().is_visible_in_tree(), "notice is visible in the open log")
	hud.set_chat_input_text("/t secret plan")
	assert_true(hud.press_chat_send_button(), "team prefix submit runs validation")
	await get_scene_tree().process_frame
	assert_eq(hud.get_chat_rendered_lines().size(), before_count + 2, "team line without allies is rejected")
	assert_eq(chat_panel.get_notice_label().text, ChatPanel.NOTICE_NO_TEAM, "no-ally notice shown")

	# Chat log toggle button flips the log and clears focus when closing.
	assert_true(hud.is_chat_log_open(), "log open before toggle")
	await _real_click(log_button.get_global_rect().get_center())
	assert_false(hud.is_chat_log_open(), "Chat toggle closes the log")
	await _real_click(log_button.get_global_rect().get_center())
	assert_true(hud.is_chat_log_open(), "Chat toggle reopens the log")
	assert_false(hud.get_chat_unread_badge().visible, "no unread badge offline")

	# HUD hide (H), pause input block and result overlay close and lock chat.
	await _real_click(chat_input.get_global_rect().get_center())
	assert_true(hud.is_chat_input_focused() and hud.is_chat_log_open(), "chat focused before HUD hide")
	hud.set_hud_visible(false)
	assert_false(hud.is_chat_input_focused(), "hiding the HUD drops chat focus")
	assert_false(hud.is_chat_log_open(), "hiding the HUD closes the chat log")
	assert_false(hud.is_chat_input_editable(), "hidden HUD locks the chat input")
	assert_false(hud.get_chat_box().is_visible_in_tree(), "chat box hidden with the HUD")
	hud.set_hud_visible(true)
	await get_scene_tree().process_frame
	assert_true(hud.get_chat_box().is_visible_in_tree(), "chat box returns with the HUD")
	assert_true(hud.is_chat_input_editable(), "restored HUD unlocks the chat input")
	await _real_click(chat_input.get_global_rect().get_center())
	assert_true(hud.is_chat_input_focused() and hud.is_chat_log_open(), "chat focused before pause")
	hud.set_input_blocked(true)
	assert_false(hud.is_chat_input_focused(), "pause drops chat focus")
	assert_false(hud.is_chat_log_open(), "pause closes the chat log")
	assert_false(hud.is_chat_input_editable(), "pause locks the chat input")
	hud.set_input_blocked(false)
	assert_true(hud.is_chat_input_editable(), "unpause unlocks the chat input")
	await _real_click(chat_input.get_global_rect().get_center())
	assert_true(hud.is_chat_log_open(), "chat open before result overlay")
	hud.show_result("VICTORY", "Test result")
	assert_false(hud.is_chat_log_open(), "result overlay closes the chat log")
	assert_false(hud.is_chat_input_focused(), "result overlay drops chat focus")
	assert_false(hud.is_chat_input_editable(), "result overlay locks the chat input")
	hud.hide_result()
	assert_true(hud.is_chat_input_editable(), "hiding the result unlocks the chat input")

	# Multiplayer relay shape: DedicatedRoomClient-style binding routes sends,
	# entries, unread badge, notices and availability through the client.
	var fake := FakeChatClient.new()
	fake.entries.append(ChatPolicy.make_entry(1, &"global", 2, "Bob", 0, "ready?", 1000))
	hud.configure_chat(fake, 2, 3, "Alice")
	await get_scene_tree().process_frame
	assert_true(hud.is_chat_input_editable(), "relay client with room access keeps chat editable")
	var relay_lines: Array[String] = hud.get_chat_rendered_lines()
	assert_true(relay_lines.size() >= 1 and relay_lines[relay_lines.size() - 1].contains("Bob") and relay_lines[relay_lines.size() - 1].contains("ready?"), "relay history loads into the log")
	assert_false(hud.get_chat_unread_badge().visible, "badge hidden while log closed? entry has no unread yet")
	hud.set_chat_input_text("hello relay")
	assert_true(hud.press_chat_send_button(), "relay submit accepted")
	await get_scene_tree().process_frame
	assert_eq(fake.sent.size(), 1, "relay client received one send")
	assert_eq(fake.sent[0], [&"global", "hello relay"], "relay send routed channel + text")
	assert_true(hud.is_chat_log_open(), "relay send keeps the log open")
	assert_eq(fake.marked_read, 1, "opening/sending marks the relay chat read")
	# New relay entry while the log is closed raises the unread badge.
	await _real_click(log_button.get_global_rect().get_center())
	assert_false(hud.is_chat_log_open(), "log closed before relay entry")
	fake.push_entry(ChatPolicy.make_entry(2, &"global", 2, "Bob", 0, "incoming", 1001), 2)
	await get_scene_tree().process_frame
	assert_eq(hud.get_chat_unread_count(), 2, "relay unread mirrors the client count")
	assert_true(hud.get_chat_unread_badge().visible, "unread badge visible while log closed")
	assert_eq(hud.get_chat_unread_badge().text, "2", "unread badge shows the count")
	assert_true(hud.get_chat_rendered_lines().size() >= 3, "relay entry appears in the log")
	await _real_click(log_button.get_global_rect().get_center())
	assert_true(hud.is_chat_log_open(), "log reopens for unread entry")
	assert_eq(fake.marked_read, 2, "opening the log marks relay chat read")
	assert_eq(hud.get_chat_unread_count(), 0, "opening clears the unread count")
	assert_false(hud.get_chat_unread_badge().visible, "unread badge hides after read")
	fake.emit_notice("You are sending messages too fast.")
	assert_eq(chat_panel.get_notice_label().text, "You are sending messages too fast.", "relay notices surface in the log")
	fake.can_use = false
	fake.chat_changed.emit()
	await get_scene_tree().process_frame
	assert_false(hud.is_chat_input_editable(), "chat locks when the relay reports unavailable")
	assert_eq(hud.get_chat_input().placeholder_text, "Chat unavailable", "unavailable placeholder shown")
	assert_true(send_button.disabled, "send button disabled while relay unavailable")
	# Offline restore clears the relay and returns to local echo.
	hud.configure_chat(null, 1, 0, "Player")
	await get_scene_tree().process_frame
	assert_true(hud.is_chat_input_editable(), "clearing the relay restores offline editing")
	assert_eq(hud.get_chat_input().placeholder_text, "Message all", "offline placeholder restored")
	hud.set_chat_input_text("offline again")
	assert_true(hud.press_chat_send_button(), "offline send works after unbinding relay")
	await get_scene_tree().process_frame
	lines = hud.get_chat_rendered_lines()
	assert_true(lines[lines.size() - 1].contains("offline again"), "offline echo restored")
	assert_eq(fake.sent.size(), 1, "unbound relay receives nothing more")


class FakeChatClient:
	extends RefCounted
	signal chat_changed()
	signal chat_notice(message: String)

	var sent: Array = []
	var entries: Array[Dictionary] = []
	var can_use: bool = true
	var has_ally: bool = false
	var team_id: int = 3
	var unread: int = 0
	var marked_read: int = 0

	func can_use_chat() -> bool:
		return can_use

	func has_team_ally() -> bool:
		return has_ally

	func get_local_team_id() -> int:
		return team_id

	func get_chat_entries() -> Array:
		return entries

	func get_unread_chat_count() -> int:
		return unread

	func mark_chat_read() -> void:
		marked_read += 1
		unread = 0

	func send_chat(channel_or_text: Variant, text: Variant = null) -> Error:
		var channel: StringName = ChatPolicy.CHANNEL_GLOBAL
		var body: String = ""
		if text == null:
			var parsed: Dictionary = ChatPolicy.parse_input(String(channel_or_text), ChatPolicy.CHANNEL_GLOBAL)
			channel = parsed["channel"] as StringName
			body = String(parsed["text"])
		else:
			channel = ChatPolicy.normalize_channel(channel_or_text)
			body = String(text)
		var validated: Dictionary = ChatPolicy.validate_message(channel, body, has_ally)
		if not bool(validated["ok"]):
			chat_notice.emit(ChatPanel.NOTICE_EMPTY if validated["reason"] == &"empty" else ChatPanel.NOTICE_NO_TEAM)
			return ERR_INVALID_PARAMETER
		if not can_use:
			chat_notice.emit("Chat is not available right now.")
			return ERR_UNAVAILABLE
		sent.append([channel, String(validated["text"])])
		entries.append(ChatPolicy.make_entry(entries.size() + 10, channel, 2, "Alice", team_id, String(validated["text"]), 2000))
		chat_changed.emit()
		return OK

	func push_entry(entry: Dictionary, unread_delta: int = 0) -> void:
		entries.append(entry)
		if ChatPolicy.normalize_channel(entry.get("channel", &"")) != ChatPolicy.CHANNEL_SYSTEM:
			unread += unread_delta
		chat_changed.emit()

	func emit_notice(message: String) -> void:
		chat_notice.emit(message)
