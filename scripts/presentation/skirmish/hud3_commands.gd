extends RefCounted
## Command-menu probe, label and tile-press glue shared by the HUD API.
## Presentation only; reads host HUD state and emits tile presses via _host.

var _host: Variant = null


func _init(host: Variant) -> void:
	_host = host


func _press_tile(tile_id: String, require_visible: bool = false, check_ready: bool = true) -> bool:
	if check_ready and not _host.is_node_ready():
		return false
	var button: Button = _host._command_menu.get_tile_button(tile_id)
	if button == null or button.disabled:
		return false
	if require_visible and not button.visible:
		return false
	button.pressed.emit()
	return true


func set_build_menu_available(available: bool) -> void:
	if _host._build_menu_available == available:
		return
	_host._build_menu_available = available
	if not available:
		_host._build_mode_id = &""
	_host._on_menu_dirty()


func select_command_tab(tab_id: StringName) -> void:
	_host._active_tab = tab_id
	_host._on_menu_dirty()


func get_build_button_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for tile_id: String in _host._command_menu.get_all_tile_ids():
		if tile_id.begins_with("building."):
			ids.append(StringName(tile_id))
	return ids


func build_button(building_id: StringName) -> Button:
	if not _host.is_node_ready():
		return null
	return _host._command_menu.get_tile_button(String(building_id))


func press_build_button(building_id: StringName) -> bool:
	return _press_tile(String(building_id))


func set_build_mode_active(building_id: StringName) -> void:
	if _host._build_mode_id == building_id:
		return
	_host._build_mode_id = building_id
	_host._on_menu_dirty()


func set_build_hint(text: String) -> void:
	if _host._build_hint_text == text:
		return
	_host._build_hint_text = text
	_host._on_menu_dirty()


func set_context_hint(text: String) -> void:
	var clean: String = text.strip_edges()
	if clean == _host._context_hint_text:
		return
	_host._context_hint_text = clean
	_host._on_menu_dirty()


func detail_hint(fallback: String) -> String:
	if not _host._context_hint_text.is_empty():
		return _host._context_hint_text
	return fallback


func build_button_text(building_id: StringName) -> String:
	return SkirmishHudFormat.format_build_button_text(
		_host._building_display_name(building_id), _host.get_building_cost(building_id)
	)


func train_button_text(unit_id: StringName) -> String:
	var definition: Variant = _host._lookup_definition(&"get_unit_definition", unit_id)
	return SkirmishHudFormat.format_train_button_text(
		_host._unit_display_name(unit_id), _host._effective_unit_cost(unit_id, definition)
	)


func tile_button(tile_id: String) -> Button:
	return _host._command_menu.get_tile_button(tile_id) if _host.is_node_ready() else null


func tile_tooltip(tile_id: String) -> String:
	return _host._command_menu.get_tile_tooltip(tile_id) if _host.is_node_ready() else ""


func tile_data(tile_id: String) -> Dictionary:
	if not _host.is_node_ready() or not is_instance_valid(_host._command_menu):
		return {}
	return _host._command_menu.get_tile_data(tile_id)


func hero_skill_active_tab_id() -> StringName:
	if not _host.is_node_ready() or not is_instance_valid(_host._command_menu):
		return &""
	if _host._command_menu.get_context() != &"hero":
		return &""
	if _host._command_menu.get_tab_ids().has(&"hero"):
		return &"hero"
	return &""


func hero_skill_tile_ids() -> Array[String]:
	var ids: Array[String] = []
	if not _host.is_node_ready() or not is_instance_valid(_host._command_menu):
		return ids
	var tiles_raw: Variant = _host._command_menu.get_view().get("tiles", [])
	if tiles_raw is Array:
		for tile: Variant in tiles_raw as Array:
			if (
				tile is Dictionary
				and StringName(str((tile as Dictionary).get("action", &""))) == &"hero_skill"
			):
				ids.append(str((tile as Dictionary).get("id", "")))
	return ids


func hero_skill_tile_ability_id(tile_id: String) -> StringName:
	if not tile_id.begins_with("hero_skill:"):
		return &""
	var data: Dictionary = tile_data(tile_id)
	if not data.is_empty() and StringName(str(data.get("ability_id", &""))) != &"":
		return StringName(str(data.get("ability_id", &"")))
	return StringName(tile_id.trim_prefix("hero_skill:"))


func hero_recall_tile_id() -> String:
	if not _host.is_node_ready() or not is_instance_valid(_host._command_menu):
		return ""
	if _host._command_menu.get_context() != &"building":
		return ""
	if _host._command_menu.get_tile_button("recall_hero") != null:
		return "recall_hero"
	var tabs: Array[Dictionary] = _host._building_tabs(_host._selected_building_info())
	for tab: Dictionary in tabs:
		if StringName(str(tab.get("id", &""))) == &"hero":
			return "recall_hero"
	return ""


func building_cost(building_id: StringName) -> Dictionary:
	var definition: Variant = _host._lookup_definition(&"get_building_definition", building_id)
	if definition != null and definition.has_method("get_cost"):
		var cost: Variant = definition.call("get_cost")
		if cost is Dictionary:
			return (cost as Dictionary).duplicate()
	return {}


func train_button(unit_id: StringName) -> Button:
	if not _host.is_node_ready():
		return null
	return _host._command_menu.get_tile_button(String(unit_id))


func press_train_button(unit_id: StringName) -> bool:
	return _press_tile(String(unit_id))


func specialize_button_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for option: Dictionary in _host._spec_options:
		ids.append(StringName(str(option.get("spec_id", &""))))
	return ids


func specialize_button(spec_id: StringName) -> Button:
	if not _host.is_node_ready():
		return null
	return _host._command_menu.get_tile_button("spec:%s" % String(spec_id))


func press_specialize_button(spec_id: StringName) -> bool:
	return _press_tile("spec:%s" % String(spec_id))


func specialize_buttons() -> Array[Button]:
	var buttons: Array[Button] = []
	if not _host.is_node_ready():
		return buttons
	for spec_id: StringName in specialize_button_ids():
		var button: Button = specialize_button(spec_id)
		if button != null:
			buttons.append(button)
	return buttons


func specialize_button_text(spec_id: StringName) -> String:
	for option: Dictionary in _host._spec_options:
		if StringName(str(option.get("spec_id", &""))) == spec_id:
			return SkirmishHudFormat.format_specialize_button_text(
				str(option.get("display_name", String(spec_id))),
				str(option.get("bonus_summary", ""))
			)
	return ""


func drill_buttons() -> Array[Button]:
	var buttons: Array[Button] = []
	if not _host.is_node_ready():
		return buttons
	for option: Dictionary in _host._drill_options:
		var button: Button = _host._command_menu.get_tile_button(_drill_tile_id(option))
		if button != null:
			buttons.append(button)
	return buttons


func drill_button_text(building_entity_id: int, unit_id: StringName) -> String:
	for option: Dictionary in _host._drill_options:
		if int(option.get("building_entity_id", 0)) != building_entity_id:
			continue
		if StringName(str(option.get("unit_id", &""))) != unit_id:
			continue
		var raw_cost: Variant = option.get("cost", {})
		var cost: Dictionary = raw_cost as Dictionary if raw_cost is Dictionary else {}
		return SkirmishHudFormat.format_drill_button_text(
			str(option.get("unit_name", String(unit_id))),
			str(option.get("building_name", "")),
			cost
		)
	return ""


func _drill_tile_id(option: Dictionary) -> String:
	return "drill:%d:%s" % [int(option.get("building_entity_id", 0)), String(option.get("unit_id", &""))]


func drill_button(building_entity_id: int, unit_id: StringName) -> Button:
	if not _host.is_node_ready():
		return null
	return _host._command_menu.get_tile_button("drill:%d:%s" % [building_entity_id, String(unit_id)])


func press_drill_button(building_entity_id: int, unit_id: StringName) -> bool:
	return _press_tile("drill:%d:%s" % [building_entity_id, String(unit_id)])


func press_age_button() -> bool:
	if not _host.is_node_ready():
		return false
	return _press_tile(_host._age_tile_id(), false, false)


func press_research_tile(tech_id: StringName) -> bool:
	return _press_tile(String(tech_id))


func upgrade_button() -> Button:
	if not _host.is_node_ready():
		return null
	return _host._command_menu.get_tile_button("upgrade")


func press_upgrade_button() -> bool:
	return _press_tile("upgrade")


func upgrade_tile_ids() -> Array[String]:
	var ids: Array[String] = []
	for tile_id: Variant in _host._upgrade_tile_options.keys():
		ids.append(String(tile_id))
	return ids


func upgrade_tile_target_id(tile_id: String = "upgrade") -> StringName:
	var option: Dictionary = _host._upgrade_tile_options.get(tile_id, {}) as Dictionary
	return option.get("target_id", &"") as StringName


func upgrade_tile_text(tile_id: String = "upgrade") -> String:
	var option: Dictionary = _host._upgrade_tile_options.get(tile_id, {}) as Dictionary
	if option.is_empty():
		return _host._upgrade_text
	if _host._upgrade_upgrading and _host._is_active_upgrade_option(option):
		return "Upgrading → %s  %d%%" % [
			str(option.get("name", "Upgrade")), int(round(_host._upgrade_progress * 100.0)),
		]
	return "Upgrade → %s (%s)" % [
		str(option.get("name", "Upgrade")),
		SkirmishHudFormat.format_compact_cost(option.get("cost", {}) as Dictionary),
	]


func press_plant_sapling_button() -> bool:
	return _press_tile("order:plant_sapling")


func press_demolish_button() -> bool:
	return _press_tile("order:demolish")


func press_garrison_alarm_tile() -> bool:
	return _press_tile(GarrisonAlarmRules.get_tile_id(), false, false)


func garrison_tile_label() -> String:
	var tile: Dictionary = _host.get_tile_data(GarrisonAlarmRules.get_tile_id())
	return String(tile.get("name", "")) if not tile.is_empty() else ""


func garrison_status_text() -> String:
	var tile: Dictionary = _host.get_tile_data(GarrisonAlarmRules.get_tile_id())
	return String(tile.get("state_text", "")) if not tile.is_empty() else ""


func ship_unload_button(ship_entity_id: int) -> Button:
	if not _host.is_node_ready() or ship_entity_id <= 0:
		return null
	return _host._command_menu.get_tile_button("unload_ship:%d" % ship_entity_id)


func press_ship_unload_button(ship_entity_id: int) -> bool:
	if ship_entity_id <= 0:
		return false
	return _press_tile("unload_ship:%d" % ship_entity_id)


func garrison_release_button(building_entity_id: int) -> Button:
	if not _host.is_node_ready() or building_entity_id <= 0:
		return null
	return _host._command_menu.get_tile_button(_host.get_garrison_release_tile_id(building_entity_id))


func press_garrison_release_tile(building_entity_id: int) -> bool:
	if building_entity_id <= 0:
		return false
	return _press_tile(_host.get_garrison_release_tile_id(building_entity_id))


func focus_button() -> Button:
	if not _host.is_node_ready():
		return null
	return _host._command_menu.get_focus_button()


func press_focus_button() -> bool:
	var button: Button = focus_button()
	if button == null or not button.visible or button.disabled:
		return false
	button.pressed.emit()
	return true
