extends RefCounted
## Resource column / population display updates and idle-worker insights glue.
## Presentation only; mutates host HUD nodes and insights helper via _host.

var _host: Variant = null


func _init(host: Variant) -> void:
	_host = host


func _setup_resource_column() -> void:
	_host._column_wood_icon.texture = SkirmishHudIcons.get_icon(&"resource.wood")
	_host._column_stone_icon.texture = SkirmishHudIcons.get_icon(&"resource.stone")
	_host._column_gold_icon.texture = SkirmishHudIcons.get_icon(&"resource.gold")
	_host._column_food_icon.texture = SkirmishHudIcons.get_icon(&"resource.food")
	_host._column_population_icon.texture = SkirmishHudIcons.get_icon(&"resource.population")
	_attach_resource_badges()
	_host._resource_rows = {
		&"wood": {"row": _host._resource_row_wood, "value": _host._column_wood_value},
		&"stone": {"row": _host._resource_row_stone, "value": _host._column_stone_value},
		&"gold": {"row": _host._resource_row_gold, "value": _host._column_gold_value},
		&"food": {"row": _host._resource_row_food, "value": _host._column_food_value},
	}
	for kind: StringName in ResourceHudRates.RESOURCE_ORDER:
		var entry: Dictionary = _host._resource_rows[kind] as Dictionary
		var row: Control = entry["row"] as Control
		row.set_meta(&"accessible_name", String(ResourceHudRates.RESOURCE_LABELS.get(kind, String(kind))))
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.mouse_default_cursor_shape = Control.CURSOR_HELP
		row.mouse_entered.connect(_on_resource_row_mouse_entered.bind(kind))
		row.mouse_exited.connect(_on_resource_row_mouse_exited.bind(kind))
	_host._idle_workers_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_host._idle_workers_button.pressed.connect(_on_idle_workers_button_pressed)
	_host._idle_workers_button.gui_input.connect(_on_idle_workers_button_gui_input)
	_host._idle_workers_button.mouse_entered.connect(_on_idle_workers_button_mouse_entered)
	_host._idle_workers_button.mouse_exited.connect(_on_idle_workers_button_mouse_exited)
	_host._resource_tooltip.visible = false
	_host._resource_tooltip_label.text = ""
	_host._resource_insights.bind(
		_host, _host._resource_rows, _host._resource_column, _host._idle_workers_button,
		_host._resource_tooltip, _host._resource_tooltip_label, _host._world, _host._input_controller,
		_host._local_player_id, Callable(_host, "_can_show_resource_tooltips"),
		Callable(_host, "get_viewport_size")
	)

func _attach_resource_badges() -> void:
	var badges: Array[Array] = [
		[_host._resource_row_wood, _host._column_wood_icon, "ColumnWoodBadge"],
		[_host._resource_row_stone, _host._column_stone_icon, "ColumnStoneBadge"],
		[_host._resource_row_gold, _host._column_gold_icon, "ColumnGoldBadge"],
		[_host._resource_row_food, _host._column_food_icon, "ColumnFoodBadge"],
		[_host._column_population_icon.get_parent() as Control, _host._column_population_icon, "ColumnPopulationBadge"],
	]
	for entry: Array in badges:
		HudThemeResourceBadge.attach_to_row(entry[0] as Control, entry[1] as TextureRect, str(entry[2]))


func update_resources(wood: int, stone: int, gold: int, food: int = -1) -> void:
	var next_wood: int = maxi(wood, 0)
	var next_stone: int = maxi(stone, 0)
	var next_gold: int = maxi(gold, 0)
	var next_food: int = maxi(food, 0) if food >= 0 else _host._food_value
	if next_wood == _host._wood_value and next_stone == _host._stone_value and next_gold == _host._gold_value and next_food == _host._food_value:
		return
	_host._wood_value = next_wood
	_host._stone_value = next_stone
	_host._gold_value = next_gold
	_host._food_value = next_food
	_host._resource_text = SkirmishHudFormat.format_resources(_host._wood_value, _host._stone_value, _host._gold_value, food)
	var wallet: Dictionary = {
		&"wood": _host._wood_value, &"stone": _host._stone_value, &"gold": _host._gold_value,
	}
	if food >= 0:
		wallet[&"food"] = _host._food_value
	_host._resource_insights.sample_wallet(wallet)
	_apply_resource_view()
	_host._on_menu_dirty()

func update_food(food: int) -> void:
	var next_food: int = maxi(food, 0)
	if next_food == _host._food_value:
		return
	_host._food_value = next_food
	_host._resource_text = SkirmishHudFormat.format_resources(_host._wood_value, _host._stone_value, _host._gold_value, _host._food_value)
	_host._resource_insights.sample_food(_host._food_value)
	_apply_resource_view()
	_host._on_menu_dirty()

func update_population(used: int, cap: int) -> void:
	_host._population_used = maxi(used, 0)
	_host._population_cap = maxi(cap, 0)
	_host._population_text = SkirmishHudFormat.format_population(_host._population_used, _host._population_cap)
	_apply_population_view()
	# Always refresh the menu: this is also the lightweight HUD refresh hook
	# used after world-side unlock/prerequisite changes (tests + match sync).
	_host._on_menu_dirty()

func _apply_resource_view() -> void:
	for kind: StringName in ResourceHudRates.RESOURCE_ORDER:
		if not _host._resource_rows.has(kind):
			continue
		var entry: Dictionary = _host._resource_rows[kind] as Dictionary
		var value_label: Label = entry.get("value") as Label
		if value_label != null:
			var text: String = str(_resource_value_for(kind))
			if value_label.text != text:
				value_label.text = text

func _resource_value_for(kind: StringName) -> int:
	match kind:
		&"wood":
			return _host._wood_value
		&"stone":
			return _host._stone_value
		&"gold":
			return _host._gold_value
		&"food":
			return _host._food_value
		_:
			return 0

func _apply_population_view() -> void:
	if _host._column_population_value != null:
		var text: String = "%d / %d" % [_host._population_used, _host._population_cap]
		if _host._column_population_value.text != text:
			_host._column_population_value.text = text

func set_input_controller(controller: Object) -> void:
	_host._input_controller = controller
	_host._resource_insights.set_input_controller(controller)
	refresh_resource_insights()

func set_local_player_id(player_id: int) -> void:
	_host._local_player_id = player_id
	_host._resource_insights.set_local_player_id(player_id)
	if _host.is_node_ready():
		_host._territory_panel.set_local_player_id(player_id)
	refresh_resource_insights()
	_host._on_menu_dirty()

func reset_resource_rates() -> void:
	_host._resource_insights.reset_rates()
	refresh_resource_insights()

func refresh_resource_insights() -> void:
	if not _host.is_node_ready() or _host._idle_workers_button == null:
		return
	_host._resource_insights.refresh(_can_show_resource_tooltips())
	_host._refresh_hero_skill_tiles_if_changed()

func _can_show_resource_tooltips() -> bool:
	return (
		_host._hud_visible and not _host._input_blocked and not _host._result_visible
		and not _host.is_inspect_open() and _host._root != null and _host._root.visible
	)

func _on_resource_row_mouse_entered(kind: StringName) -> void:
	if _host._resource_insights.on_row_mouse_entered(kind):
		refresh_resource_insights()

func _on_resource_row_mouse_exited(kind: StringName) -> void:
	_host._resource_insights.on_row_mouse_exited(kind)

func _on_idle_workers_button_mouse_entered() -> void:
	if _host._resource_insights.on_idle_button_mouse_entered():
		refresh_resource_insights()

func _on_idle_workers_button_mouse_exited() -> void:
	_host._resource_insights.on_idle_button_mouse_exited()

func _on_idle_workers_button_gui_input(event: InputEvent) -> void:
	_host._resource_insights.on_idle_button_gui_input(event)

func _on_idle_workers_button_pressed() -> void:
	press_idle_workers_button(_host._resource_insights.consume_idle_click_additive())

func press_idle_workers_button(additive: bool = false) -> bool:
	if not _host.is_node_ready() or _host._idle_workers_button == null:
		return false
	_host._resource_insights.refresh_idle_worker_button()
	if _host._resource_insights.get_idle_worker_count() <= 0:
		return false
	var selected: bool = _host._resource_insights.select_idle_workers_via_controller(additive)
	refresh_resource_insights()
	return selected
