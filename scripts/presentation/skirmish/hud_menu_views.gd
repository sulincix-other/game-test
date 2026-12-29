extends RefCounted
## Command-menu view builders: top-level context routing, sectioned tab
## assembly, worker/build/multi/card/log/stance/controls views. Presentation
## only; reads host HUD state and world read-only queries through _host.

const MULTI_BUILDING_VIEW: GDScript = preload("res://scripts/presentation/skirmish/hud_multi_building_view.gd")

const COMBAT_LOG_CATEGORY_COLORS: Dictionary = {
	&"combat": Color(0.95, 0.62, 0.45, 1.0),
	&"building": Color(0.86, 0.82, 0.58, 1.0),
	&"economy": Color(0.72, 0.86, 0.55, 1.0),
	&"age": Color(0.72, 0.74, 0.95, 1.0),
	&"research": Color(0.66, 0.82, 0.95, 1.0),
	&"general": Color(0.80, 0.84, 0.88, 1.0),
}

const COMBAT_LOG_CATEGORY_ICONS: Dictionary = {
	&"combat": &"action.stop",
	&"building": &"action.build",
	&"economy": &"resource.wood",
	&"age": &"age.outpost",
	&"research": &"action.research",
	&"general": &"action.log",
}

const CONTROLS_HELP_ROWS: Array[Dictionary] = [
	{"key": "LMB", "icon": &"action.focus", "text": "Select / command", "tooltip": "Left-click: select a unit, building or resource node. Right-click: move, attack, or dismantle neutral bridges/ditches with Workers."},
	{"key": "Del", "icon": &"action.demolish", "text": "Dismantle", "tooltip": "With Workers selected: target a completed neutral wooden bridge or ditch to dismantle it."},
	{"key": "Shift", "icon": &"action.train", "text": "Add / queue", "tooltip": "Shift+click or Shift+drag adds to the selection and queues orders."},
	{"key": "A", "icon": &"action.stop", "text": "Attack-move", "tooltip": "Attack-move: advance and engage enemies on the way."},
	{"key": "S", "icon": &"action.stop", "text": "Stop", "tooltip": "Stop the current order."},
	{"key": "Esc", "icon": &"action.close", "text": "Cancel / Esc — Menu", "tooltip": "Cancel placement or close the open panel; otherwise opens the pause menu."},
	{"key": "R", "icon": &"action.prev", "text": "Restart match", "tooltip": "Restart the skirmish after the match ends."},
	{"key": "Drag", "icon": &"action.focus", "text": "Box select", "tooltip": "Drag a box to select your units."},
	{"key": "Space", "icon": &"action.focus", "text": "Focus selection", "tooltip": "Center the camera on the current selection."},
	{"key": "H / F10", "icon": &"action.hud_toggle", "text": "Toggle HUD", "tooltip": "Hide or restore the HUD (H or F10)."},
	{"key": "Wheel", "icon": &"action.next", "text": "Menu pages / zoom", "tooltip": "Mouse wheel over the command menu flips pages; over the world it zooms the camera."},
]

var _host: Variant = null


func _init(host: Variant) -> void:
	_host = host


func _build_menu_view(context: StringName = &"") -> Dictionary:
	if context == &"":
		context = _host._resolve_context()
	var view: Dictionary = {
		"visible": context != &"hidden",
		"context": context,
		"context_key": _host._context_key_for(context),
		"mode": "grid",
		"header": {},
		"tabs": [],
		"active_tab": &"",
		"tiles": [],
		"list_key": "",
		"detail": {},
		"status": {},
	}
	if context == &"hidden":
		view["header"] = {"icon_key": &"", "kicker": "", "name": "", "hp_text": "", "show_hp": false, "status": "", "show_focus": false}
		return view
	view["header"] = _host._build_header()
	if context == &"log":
		if not _host._selection_present:
			view["header"] = _host._build_mode_header(&"action.log", "Skirmish", "Combat Log", "Newest first · Esc closes")
		return _fill_log_view(view)
	if context == &"controls":
		if not _host._selection_present:
			view["header"] = _host._build_mode_header(&"action.help", "Help", "Controls", "Keys and mouse shortcuts")
		return _fill_controls_view(view)
	if context == &"worker" or context == &"building" or context == &"building_multi" or context == &"multi":
		return _build_sectioned_view(context, view)
	if context == &"hero":
		if _host._is_own_hero_selected() and not _host._hero_skill_entries().is_empty():
			return _build_sectioned_view(context, view)
		return _fill_card_view(view)
	if context == &"building_progress":
		return _host._fill_building_progress_view(view)
	if bool(_host._stance_context().get("supported", false)):
		return _build_sectioned_view(context, view)
	return _fill_card_view(view)

func _build_sectioned_view(context: StringName, view: Dictionary) -> Dictionary:
	var tabs: Array[Dictionary] = []
	var info: Dictionary = {}
	match context:
		&"worker":
			tabs = _host._worker_tabs()
		&"building":
			info = _host._selected_building_info()
			tabs = _host._building_tabs(info)
		&"building_multi":
			tabs = _host._menu_state().multi_building_tabs(_host._menu_state().multi_building_infos())
		&"multi":
			tabs = [
				_host._make_tab(&"units", &"action.focus", "Units"),
				_host._make_tab(&"orders", &"action.stop", "Orders"),
			]
		&"hero":
			tabs = _host._hero_tabs()
		_:
			var icon_key: StringName = StringName(str((_host._selection_ctx as Dictionary).get("icon_key", &"action.help")))
			tabs = [
				_host._make_tab(&"info", icon_key if icon_key != &"" else &"action.focus", "Info"),
				_host._make_tab(&"orders", &"action.stop", "Orders"),
			]
	if tabs.is_empty():
		return _fill_card_view(view) if context == &"card" else view
	var ids: Array[StringName] = _tab_ids(tabs)
	var active: StringName = _host._active_tab
	if context == &"multi":
		active = &"orders" if _host._active_tab == &"orders" else &"units"
	elif context == &"card":
		active = &"orders" if _host._active_tab == &"orders" else &"info"
	elif not ids.has(active) or (active == &"controls" and not _host._controls_visible):
		active = &"" if ids.is_empty() else ids[0]
	var saved_tab: StringName = _host._active_tab
	var all_sections: Array[Dictionary] = []
	var visible_sections: Array[Dictionary] = []
	var visible_tabs: Array[Dictionary] = []
	for tab: Dictionary in tabs:
		var tab_id: StringName = StringName(str(tab.get("id", &"")))
		_host._active_tab = tab_id
		var section_view: Dictionary = {
			"visible": bool(view.get("visible", true)),
			"context": context,
			"context_key": str(view.get("context_key", "")),
			"mode": "grid",
			"header": view.get("header", {}),
			"tabs": tabs,
			"active_tab": tab_id,
			"tiles": [],
			"list_key": "",
			"detail": {},
			"status": {},
		}
		var filled: Dictionary = {}
		match context:
			&"worker":
				filled = _fill_worker_view(section_view)
			&"building":
				filled = _host._fill_building_view(section_view)
			&"building_multi":
				filled = MULTI_BUILDING_VIEW.new(_host)._fill_multi_building_view(section_view)
			&"multi":
				filled = _fill_multi_view(section_view)
			&"hero":
				filled = _host._fill_hero_view(section_view)
			_:
				filled = _fill_card_view(section_view)
		var section: Dictionary = {
			"id": tab_id,
			"title": str(tab.get("tooltip", String(tab_id))),
			"icon_key": StringName(str(tab.get("icon_key", &"action.help"))),
			"has_tab": false,
			"tab": true,
			"mode": str(filled.get("mode", "grid")),
			"tiles": filled.get("tiles", []),
			"list_key": str(filled.get("list_key", "")),
			"detail": filled.get("detail", {}),
			"status": filled.get("status", {}),
		}
		all_sections.append(section)
		var raw_tiles: Variant = section.get("tiles", [])
		var has_tiles: bool = raw_tiles is Array and not (raw_tiles as Array).is_empty()
		if has_tiles:
			visible_tabs.append(tab)
			visible_sections.append(section)
	_host._active_tab = saved_tab
	# Empty categories are hidden from the HUD entirely (no blank frames).
	if visible_sections.is_empty():
		view["tabs"] = []
		view["active_tab"] = &""
		view["sections"] = []
		view["mode"] = str(view.get("mode", "list"))
		view["tiles"] = []
		return view
	var visible_ids: Array[StringName] = _tab_ids(visible_tabs)
	if not visible_ids.has(active):
		active = visible_ids[0]
	var has_multiple: bool = visible_sections.size() > 1
	for section: Dictionary in visible_sections:
		section["has_tab"] = has_multiple
	view["tabs"] = visible_tabs
	view["active_tab"] = active
	view["sections"] = visible_sections
	for section: Dictionary in visible_sections:
		if StringName(str(section.get("id", &""))) == active:
			for field: String in ["mode", "tiles", "list_key", "detail", "status"]:
				view[field] = section.get(field, view.get(field))
			break
	return view

func _tab_ids(tabs: Array[Dictionary]) -> Array[StringName]:
	var ids: Array[StringName] = []
	for tab: Dictionary in tabs:
		ids.append(StringName(str(tab.get("id", &""))))
	return ids

func _fill_worker_view(view: Dictionary) -> Dictionary:
	var tabs: Array[Dictionary] = _host._worker_tabs()
	var ids: Array[StringName] = _tab_ids(tabs)
	var tab: StringName = _host._active_tab
	if not ids.has(tab) or (tab == &"controls" and not _host._controls_visible):
		tab = &"build"
	view["tabs"] = tabs
	view["active_tab"] = tab
	if tab == &"worker":
		return _fill_worker_tab(view)
	if tab == &"plant":
		return _fill_plant_tab(view)
	if tab == &"controls":
		return _fill_controls_view(view)
	return _fill_build_tab(view)

func _make_plant_sapling_tile() -> Dictionary:
	var cost: Dictionary = TreePlantingRules.get_cost()
	var can_afford: bool = _host._can_afford(cost)
	var state_text: String = "%d food  ·  grows in %s" % [TreePlantingRules.FOOD_COST, TreePlantingRules.format_grow_time()]
	if not can_afford:
		state_text = _host._not_enough_text(cost)
	return {
		"id": "order:plant_sapling", "action": &"order_mode", "icon_key": &"action.plant",
		"name": "Plant Sapling", "meta": {"mode": &"plant_sapling"}, "cost": cost,
		"state": "normal", "dim": not can_afford, "disabled": false, "badge": "",
		"tooltip": SkirmishHudFormat.format_tile_tooltip(
			"Plant Sapling", cost,
			"Send a selected Worker to plant a neutral, walk-through sapling that grows into a harvestable tree after %s. Left-click valid ground; right-click/Esc cancels." % TreePlantingRules.format_grow_time(),
			state_text
		),
		"state_text": state_text,
		"hint": "Worker walks to site · neutral tree in %s" % TreePlantingRules.format_grow_time(),
	}

func _fill_plant_tab(view: Dictionary) -> Dictionary:
	var tile: Dictionary = _make_plant_sapling_tile()
	if not _host._can_afford(TreePlantingRules.get_cost()):
		view["mode"] = "grid"
		view["tiles"] = [tile]
		view["list_key"] = "%s|plant|blocked" % str(view.get("context_key", ""))
		view["detail"] = {
			"title": "Plant", "cost": TreePlantingRules.get_cost(),
			"state": _host._not_enough_text(TreePlantingRules.get_cost()),
			"hint": "Saplings are walk-through and need %s to grow." % TreePlantingRules.format_grow_time(),
		}
		view["status"] = {
			"icon_key": &"action.plant", "progress": -1.0,
			"text": "Not enough food to plant a sapling",
			"tooltip": TreePlantingRules.get_not_enough_feedback(),
		}
		return view
	view["mode"] = "grid"
	view["tiles"] = [tile]
	view["list_key"] = "%s|plant|ready" % str(view.get("context_key", ""))
	view["detail"] = {
		"title": "Plant Sapling", "cost": TreePlantingRules.get_cost(),
		"state": "Click ground to send a Worker — grows in %s" % TreePlantingRules.format_grow_time(),
		"hint": "Worker walks to the spot; the sapling is neutral; mature trees block movement and give wood",
	}
	view["status"] = {
		"icon_key": &"action.plant", "progress": -1.0,
		"text": "Send a Worker to plant a neutral sapling (%d food, %s to grow)" % [TreePlantingRules.FOOD_COST, TreePlantingRules.format_grow_time()],
		"tooltip": "Sends the nearest selected Worker to the spot. On arrival %d food is spent, a neutral walk-through sapling grows into a standing tree after %s." % [
			TreePlantingRules.FOOD_COST, TreePlantingRules.format_grow_time()
		],
	}
	return view

func _fill_build_tab(view: Dictionary) -> Dictionary:
	var tiles: Array[Dictionary] = []
	var ids: Array[StringName] = _host._resolve_buildable_ids()
	for building_id: StringName in ids:
		tiles.append(_host._make_build_tile(building_id))
	view["mode"] = "grid"
	view["tiles"] = tiles
	view["list_key"] = "%s|build|%s" % [str(view.get("context_key", "")), ",".join(_string_ids(ids))]
	var active_name: String = ""
	if _host._build_mode_id != &"":
		active_name = _host._building_display_name(_host._build_mode_id)
	var hint_line: String = SkirmishHudFormat.first_line(_host._build_hint_text, 44)
	if _host._build_mode_id != &"":
		view["detail"] = {
			"title": active_name, "cost": _host.get_building_cost(_host._build_mode_id),
			"state": "Placing — click to cancel", "hint": "LMB place · Esc cancel",
		}
		view["status"] = {
			"icon_key": _host._build_mode_id, "progress": -1.0,
			"text": hint_line if not hint_line.is_empty() else "Placing %s" % active_name,
			"tooltip": _host._build_hint_text, "emphasis": true,
		}
	else:
		view["detail"] = {
			"title": "Build", "cost": {}, "state": "Pick a building to place",
			"hint": "Dimmed tiles need resources or an age",
		}
		view["status"] = {
			"icon_key": &"action.build", "progress": -1.0,
			"text": hint_line if not hint_line.is_empty() else "Pick a building to place",
			"tooltip": _host._build_hint_text if not _host._build_hint_text.is_empty() else "Pick a building to place",
		}
	return view

func _make_demolish_tile() -> Dictionary:
	var has_targets: bool = _host._bool_world_call(&"has_demolishable_buildings", [], false)
	var summary_raw: Variant = _host._world_call(&"get_demolish_summary", [_host._local_player_id])
	var summary: Dictionary = summary_raw as Dictionary if summary_raw is Dictionary else {}
	var active: bool = bool(summary.get("active", false))
	var progress: float = float(summary.get("progress", -1.0))
	var state_text: String = ""
	if active:
		var target_name: String = str(summary.get("name", "Bridge or ditch")).strip_edges()
		if target_name.is_empty():
			target_name = "Bridge or ditch"
		if progress >= 0.0:
			state_text = "Dismantling %s — %d%%" % [
				target_name, int(round(clampf(progress, 0.0, 1.0) * 100.0)),
			]
		else:
			state_text = "Dismantling %s…" % target_name
	elif not has_targets:
		state_text = "No bridge or ditch to dismantle"
	else:
		state_text = "Click a bridge or ditch"
	var enabled: bool = has_targets or active
	var tooltip: String = (
		"Dismantle\nSend selected Workers to take apart a completed neutral wooden bridge or ditch."
		+ " Left-click the target; right-click / Esc cancels. (Delete)"
	)
	if not enabled:
		tooltip = "Dismantle\nNo completed neutral bridge or ditch exists on the map yet."
	return {
		"id": "order:demolish", "action": &"order_mode", "icon_key": &"action.demolish",
		"name": "Dismantle", "meta": {"mode": &"demolish"}, "cost": {},
		"state": "active" if active else "normal", "dim": not enabled, "disabled": not enabled,
		"badge": "", "tooltip": tooltip, "state_text": state_text,
		"hint": "Workers walk to the edge and dismantle it",
	}


func _fill_worker_tab(view: Dictionary) -> Dictionary:
	var tiles: Array[Dictionary] = []
	var tile_ids: Array[String] = []
	var demolish_tile: Dictionary = {}
	for option: Dictionary in _host._spec_options:
		var spec_id: StringName = StringName(str(option.get("spec_id", &"")))
		if spec_id == &"":
			continue
		var display_name: String = str(option.get("display_name", String(spec_id))).strip_edges()
		var description: String = str(option.get("description", "")).strip_edges()
		var bonus: String = str(option.get("bonus_summary", "")).strip_edges()
		var drawback: String = str(option.get("drawback_summary", "")).strip_edges()
		var terms: String = SkirmishHudFormat.format_specialization_terms(bonus, drawback)
		var icon_key: StringName = spec_id if SkirmishHudIcons.is_known_key(spec_id) else StringName("specialization.%s" % String(spec_id))
		var raw_cost: Variant = option.get("cost", {})
		var cost: Dictionary = raw_cost as Dictionary if raw_cost is Dictionary else {}
		var block: String = "" if _host._can_afford(cost) else _host._not_enough_text(cost)
		var state_text: String = block if not block.is_empty() else (terms if not terms.is_empty() else "Click to specialize")
		var tooltip_state: String = state_text if block.is_empty() else ("%s\n%s" % [terms, block] if not terms.is_empty() else block)
		var tile_id: String = "spec:%s" % String(spec_id)
		tile_ids.append(tile_id)
		tiles.append({
			"id": tile_id, "action": &"specialize", "icon_key": icon_key, "name": display_name,
			"meta": {"specialization_id": spec_id},
			"cost": cost, "state": "normal", "dim": not block.is_empty(), "disabled": false,
			"tooltip": SkirmishHudFormat.format_tile_tooltip(display_name, cost, description, tooltip_state),
			"state_text": state_text, "hint": terms if not block.is_empty() else "",
		})
	for option: Dictionary in _host._drill_options:
		var building_entity_id: int = int(option.get("building_entity_id", 0))
		var unit_id: StringName = StringName(str(option.get("unit_id", &"")))
		if building_entity_id <= 0 or unit_id == &"":
			continue
		var unit_name: String = str(option.get("unit_name", String(unit_id))).strip_edges()
		var building_name: String = str(option.get("building_name", str(option.get("building_id", "")))).strip_edges()
		var raw_cost: Variant = option.get("cost", {})
		var cost: Dictionary = raw_cost as Dictionary if raw_cost is Dictionary else {}
		var block: String = ""
		if not _host._bool_world_call(&"is_unit_unlocked", [1, unit_id], true):
			block = _host._unlock_block_text(unit_id)
		elif not _host._can_afford(cost):
			block = _host._not_enough_text(cost)
		var state_text: String = block if not block.is_empty() else "Drill at %s (%.1fs)" % [building_name, float(option.get("time", 0.0))]
		var tile_id: String = "drill:%d:%s" % [building_entity_id, String(unit_id)]
		tile_ids.append(tile_id)
		tiles.append({
			"id": tile_id, "action": &"drill", "icon_key": unit_id, "name": unit_name,
			"meta": {"unit_id": unit_id, "building_id": building_entity_id, "building_entity_id": building_entity_id, "building_definition_id": StringName(str(option.get("building_id", &"")))},
			"cost": cost, "state": "normal", "dim": not block.is_empty(), "disabled": false,
			"tooltip": SkirmishHudFormat.format_tile_tooltip(unit_name, cost, "Drill at %s" % building_name, state_text),
			"state_text": state_text, "hint": "",
		})
	if (
		_host._has_world_method(&"get_repair_info")
		and bool(_host._selection_ctx.get("has_own_worker", false))
	):
		for repair_entity_id: int in _host._definition_glue().owned_constructed_building_ids():
			var repair_raw: Variant = _host._world_call(&"get_repair_info", [repair_entity_id, _host._local_player_id])
			if not (repair_raw is Dictionary):
				continue
			var repair_info: Dictionary = repair_raw as Dictionary
			var repair_health: float = float(repair_info.get("health", 0.0))
			var repair_max: float = float(repair_info.get("max_health", 0.0))
			if not RepairRules.is_damaged(repair_health, repair_max):
				continue
			var repair_name: String = str(repair_info.get("name", "Building")).strip_edges()
			if repair_name.is_empty():
				repair_name = "Building"
			var repair_building_id: StringName = StringName(str(repair_info.get("building_id", &"")))
			var raw_repair_cost: Variant = repair_info.get("cost", {})
			var repair_cost: Dictionary = _host._normalize_cost_entries(raw_repair_cost as Dictionary) if raw_repair_cost is Dictionary else {}
			var repair_reason: StringName = StringName(str(repair_info.get("reason", &"")))
			var repair_ok: bool = bool(repair_info.get("ok", false))
			var repair_block: String = ""
			if repair_reason == &"repair_in_progress":
				repair_block = "Repairing — %d HP left" % int(ceilf(float(repair_info.get("remaining_hp", 0.0))))
			elif not repair_ok:
				repair_block = _host._lifecycle_block_text(repair_reason)
			elif not _host._can_afford(repair_cost):
				repair_block = _host._not_enough_text(repair_cost)
			var repair_missing: int = int(ceilf(float(repair_info.get("missing_health", 0.0))))
			var repair_state_text: String = repair_block
			if repair_state_text.is_empty():
				repair_state_text = "Repair %d HP — %s" % [repair_missing, SkirmishHudFormat.format_cost(repair_cost)]
			var repair_tile_id: String = "repair:%d" % repair_entity_id
			tile_ids.append(repair_tile_id)
			tiles.append({
				"id": repair_tile_id, "action": &"repair",
				"icon_key": repair_building_id if repair_building_id != &"" else &"action.build",
				"name": "Repair %s" % repair_name,
				"meta": {"building_entity_id": repair_entity_id, "building_id": repair_building_id},
				"cost": repair_cost, "state": "normal", "dim": not repair_block.is_empty(),
				"disabled": false,
				"tooltip": SkirmishHudFormat.format_tile_tooltip(
					"Repair %s" % repair_name, repair_cost,
					"Restores up to %d HP over time using the selected Workers' build power." % repair_missing,
					repair_state_text
				),
				"state_text": repair_state_text, "hint": "",
			})
	if _host._has_world_method(&"get_demolishable_building_ids"):
		demolish_tile = _make_demolish_tile()
		tiles.append(demolish_tile)
		tile_ids.append(str(demolish_tile.get("id", "")))
	view["mode"] = "grid"
	view["tiles"] = tiles
	view["list_key"] = "%s|worker|%s" % [str(view.get("context_key", "")), ",".join(tile_ids)]
	view["detail"] = {
		"title": "Worker", "cost": {},
		"state": "Specialize or worker conversion" if not tiles.is_empty() else "No worker actions",
		"hint": "Workers only convert into worker types",
	}
	var demolish_active: bool = (
		not demolish_tile.is_empty()
		and StringName(str((demolish_tile.get("meta", {}) as Dictionary).get("mode", &""))) == &"demolish"
		and str(demolish_tile.get("state", "")) == "active"
	)
	if demolish_active:
		var summary_raw: Variant = _host._world_call(&"get_demolish_summary", [_host._local_player_id])
		var summary: Dictionary = summary_raw as Dictionary if summary_raw is Dictionary else {}
		var progress: float = float(summary.get("progress", -1.0))
		view["status"] = {
			"icon_key": &"action.demolish",
			"progress": clampf(progress, 0.0, 1.0) if progress >= 0.0 else -1.0,
			"text": str(demolish_tile.get("state_text", "Dismantling…")),
			"tooltip": str(demolish_tile.get("tooltip", "")),
		}
	else:
		view["status"] = {
			"icon_key": &"action.specialize", "progress": -1.0,
			"text": "Specialize / worker conversion" if not tiles.is_empty() else "No worker actions yet",
			"tooltip": "Specialize this Worker or convert it into a worker type (never a soldier).",
		}
	return view

func _string_ids(ids: Array) -> Array[String]:
	var out: Array[String] = []
	for entry: Variant in ids:
		out.append(str(entry))
	return out

func _fill_multi_view(view: Dictionary) -> Dictionary:
	var tabs: Array[Dictionary] = [
		_host._make_tab(&"units", &"action.focus", "Units"),
		_host._make_tab(&"orders", &"action.stop", "Orders"),
	]
	var tab: StringName = _host._active_tab if _host._active_tab == &"orders" else &"units"
	view["tabs"] = tabs
	view["active_tab"] = tab
	if tab == &"orders":
		return _fill_multi_orders_tab(view)
	var tiles: Array[Dictionary] = []
	var list_parts: Array[String] = []
	var max_tiles: int = 16
	var chip_type_count: int = _host._selection_chips.size()
	var total_units: int = 0
	var team_glyph: String = AccessibilityPalette.team_glyph(1)
	var team_cue_color: Color = AccessibilityPalette.team_color(1)
	for index: int in range(chip_type_count):
		var raw_chip: Variant = _host._selection_chips[index]
		var chip: Dictionary = raw_chip as Dictionary if raw_chip is Dictionary else {}
		var unit_id: StringName = StringName(str(chip.get("unit_id", &"")))
		var label: String = str(chip.get("label", _host._unit_display_name(unit_id))).strip_edges()
		var count: int = maxi(int(chip.get("count", 1)), 1)
		total_units += count
		var icon_key: StringName = StringName(str(chip.get("icon_key", unit_id)))
		var tile_id: String = "multi:%d" % index
		var badge: String = "×%d" % count if count > 1 else ""
		var state_text: String = "%s ×%d" % [label, count] if count > 1 else label
		if not team_glyph.is_empty():
			state_text = "%s %s" % [team_glyph, state_text]
		list_parts.append("%s:%d" % [String(unit_id), count])
		tiles.append({
			"id": tile_id, "action": &"", "icon_key": icon_key, "name": label,
			"meta": {"unit_id": unit_id, "count": count},
			"cost": {}, "state": "selected", "dim": false, "disabled": true,
			"badge": badge, "tooltip": "%s (%s)" % [state_text, "in selection"],
			"state_text": state_text, "hint": "", "text": state_text,
			"cue_color": team_cue_color,
		})
	var overflow: int = maxi(_host._selection_overflow, maxi(total_units - max_tiles, 0))
	if overflow > 0:
		list_parts.append("overflow:%d" % overflow)
	view["mode"] = "grid"
	view["tiles"] = tiles
	view["list_key"] = "%s|multi|%s|%d" % [str(view.get("context_key", "")), ",".join(list_parts), overflow]
	var count_text: String = "%d selected" % total_units
	if overflow > 0:
		count_text = "%d selected (+%d more)" % [total_units, overflow]
	view["detail"] = {
		"title": "Selection", "cost": {}, "state": count_text,
		"hint": _host._detail_hint("Right-click to order the whole group"),
	}
	var status_line: String = str(_host._selection_ctx.get("status", _host._selection_status)).strip_edges()
	if status_line.is_empty():
		status_line = count_text
	view["status"] = {
		"icon_key": &"action.focus", "progress": -1.0,
		"text": SkirmishHudFormat.first_line(status_line, 64),
		"tooltip": str(_host._selection_ctx.get("status_tooltip", status_line)),
	}
	return view

func _order_mode_tile(
	tile_id: String, icon_key: StringName, display_name: String, mode: StringName,
	badge: String, effect_text: String
) -> Dictionary:
	return {
		"id": tile_id, "action": &"order_mode", "icon_key": icon_key,
		"name": display_name, "meta": {"mode": mode}, "cost": {},
		"state": "normal", "dim": false, "disabled": false, "badge": badge,
		"tooltip": "%s (%s): %s Hold Shift to queue." % [display_name, badge, effect_text],
		"state_text": "%s — left-click ground" % badge, "hint": "Shift queues",
	}

func _fill_multi_orders_tab(view: Dictionary) -> Dictionary:
	var tiles: Array[Dictionary] = []
	var tile_ids: Array[String] = []
	tiles.append(_order_mode_tile(
		"order:attack_move", &"stance.aggressive", "Attack-move", &"attack_move", "R",
		"advance in formation and engage enemies on the way."
	))
	tile_ids.append("order:attack_move")
	tiles.append(_order_mode_tile(
		"order:patrol", &"stance.patrol", "Patrol", &"patrol", "P",
		"alternate between here and a target point, engaging enemies on the way."
	))
	tile_ids.append("order:patrol")
	tiles.append({
		"id": "order:stop", "action": &"order_stop", "icon_key": &"action.stop",
		"name": "Stop", "meta": {}, "cost": {},
		"state": "normal", "dim": false, "disabled": false, "badge": "X",
		"tooltip": "Stop (X): halt the current order and clear queued orders.",
		"state_text": "X — clear current + queue", "hint": "",
	})
	tile_ids.append("order:stop")
	for formation: StringName in FormationRules.get_command_formation_ids():
		var display_name: String = FormationRules.get_display_name(formation)
		var active: bool = _host._current_formation == formation
		var tile_id: String = "formation:%s" % String(formation)
		tile_ids.append(tile_id)
		tiles.append({
			"id": tile_id, "action": &"formation", "icon_key": &"stance.defend",
			"name": display_name, "meta": {"formation": formation}, "cost": {},
			"state": "selected" if active else "normal", "dim": false, "disabled": false,
			"badge": "●" if active else "",
			"tooltip": "Set group formation: %s. Applies to the next move, attack-move and patrol orders." % display_name,
			"state_text": "Active formation" if active else "Click to set formation", "hint": "",
		})
	var formation_label: String = (
		FormationRules.get_display_name(_host._current_formation) if _host._current_formation != &"" else "Default"
	)
	var stance_ctx: Dictionary = _host._stance_context()
	var stance_supported: bool = bool(stance_ctx.get("supported", false))
	var stance_id: StringName = stance_ctx.get("stance", &"") as StringName
	var stance_hint: String = ""
	if stance_supported:
		var cycle_key: String = _host.get_stance_cycle_key()
		for stance_tile: Dictionary in SkirmishStanceUi.build_stance_tiles(
			stance_id, cycle_key, not cycle_key.is_empty()
		):
			tiles.append(stance_tile)
			tile_ids.append(str(stance_tile.get("id", "")))
		if not cycle_key.is_empty():
			stance_hint = "%s cycles stance" % cycle_key
	view["mode"] = "grid"
	view["tiles"] = tiles
	view["list_key"] = "%s|orders|%s|%s|%s" % [
		str(view.get("context_key", "")), ",".join(tile_ids), String(_host._current_formation),
		String(stance_id),
	]
	var orders_hint: String = "R attack-move · P patrol · Shift queues · X stop"
	if not stance_hint.is_empty():
		orders_hint = "%s · %s" % [orders_hint, stance_hint]
	orders_hint = _host._detail_hint(orders_hint)
	var state_text: String = "Formation: %s" % formation_label
	if stance_supported:
		state_text = "%s  ·  %s" % [state_text, SkirmishStanceUi.format_stance_caption(stance_id)]
	view["detail"] = {
		"title": "Orders", "cost": {},
		"state": state_text,
		"hint": orders_hint,
	}
	view["status"] = {
		"icon_key": &"action.stop", "progress": -1.0,
		"text": "Orders — formation %s" % formation_label,
		"tooltip": "Attack-move/patrol enter a cursor mode: left-click ground to issue, right-click or Esc cancels. Shift appends to the unit's order queue. Stance tiles set Aggressive/Defend/Patrol for the selected military units.",
	}
	return view

func _card_body_lines(raw_status: String, fallback: String) -> Array[String]:
	var lines: Array[String] = []
	for raw_line: String in raw_status.split("\n"):
		var line: String = raw_line.strip_edges()
		if not line.is_empty():
			lines.append(line)
	if lines.is_empty():
		lines.append(fallback)
	if lines.size() > 1:
		lines.remove_at(0)
	return lines

func _fill_card_view(view: Dictionary) -> Dictionary:
	var ctx: Dictionary = _host._selection_ctx
	var icon_key: StringName = StringName(str(ctx.get("icon_key", &"")))
	if bool(_host._stance_context().get("supported", false)):
		var tabs: Array[Dictionary] = [
			_host._make_tab(&"info", icon_key if icon_key != &"" else &"action.focus", "Info"),
			_host._make_tab(&"orders", &"action.stop", "Orders"),
		]
		var tab: StringName = _host._active_tab if _host._active_tab == &"orders" else &"info"
		view["tabs"] = tabs
		view["active_tab"] = tab
		if tab == &"orders":
			return _fill_stance_tab(view)
	var raw_status: String = str(ctx.get("status", _host._selection_status))
	var lines: Array[String] = _card_body_lines(raw_status, _host._selection_title)
	var rows: Array[Dictionary] = []
	# Own ship carrying passengers: show an AoE-style cargo manifest and an
	# explicit "Unload All" action tile.
	var selected_entity_id: int = int(ctx.get("entity_id", 0))
	var cargo_count: int = 0
	if str(ctx.get("kind", "")) == "unit" and str(ctx.get("owner", "")) == "own" and selected_entity_id > 0:
		var ship_state: Dictionary = _host._definition_glue().ship_transport_state(selected_entity_id)
		if int(ship_state.get("capacity", 0)) > 0:
			cargo_count = int(ship_state.get("passengers", 0))
			if cargo_count > 0:
				var manifest_text: String = str(ship_state.get("manifest", ""))
				rows.append({
					"id": "cargo_manifest", "action": &"",
					"icon_key": icon_key if icon_key != &"" else &"action.focus",
					"text": manifest_text if not manifest_text.is_empty() else "Inside: %d unit(s)" % cargo_count,
					"tooltip": "Units currently aboard this ship (%d)." % cargo_count,
					"key_text": "", "state": "normal", "dim": false, "disabled": true,
				})
				if _host._has_world_method(&"request_ship_unload"):
					rows.append({
						"id": "unload_ship:%d" % selected_entity_id, "action": &"unload_ship",
						"icon_key": icon_key if icon_key != &"" else &"action.focus",
						"name": "Unload All", "meta": {"ship_entity_id": selected_entity_id},
						"text": "Unload All (%d)" % cargo_count,
						"tooltip": "Unload every passenger at the nearest safe shore, dock or ford.",
						"key_text": "", "state": "normal", "dim": false, "disabled": false,
					})
	# Context-cursor hints (transport embark/land/full) are list rows in card
	# mode because the detail panel is hidden for list views.
	var max_body: int = 4
	if not _host._context_hint_text.is_empty():
		max_body = 3
		rows.append({
			"id": "context_hint", "action": &"",
			"icon_key": icon_key if icon_key != &"" else &"action.focus",
			"text": _host._context_hint_text, "tooltip": _host._context_hint_text, "key_text": "",
			"state": "normal", "dim": false, "disabled": false,
			"text_color": Color(0.98, 0.89, 0.62, 1.0),
		})
	for index: int in range(mini(lines.size(), max_body)):
		rows.append({
			"id": "info:%d" % index, "action": &"",
			"icon_key": icon_key if icon_key != &"" else &"action.help",
			"text": lines[index], "tooltip": lines[index], "key_text": "",
			"state": "normal", "dim": false, "disabled": false,
		})
	view["mode"] = "list"
	view["tiles"] = rows
	view["list_key"] = "%s|card|%s|%s|%d" % [str(view.get("context_key", "")), "|".join(lines), _host._context_hint_text, cargo_count]
	view["detail"] = {}
	view["status"] = {"icon_key": &"", "progress": -1.0, "text": "", "tooltip": raw_status}
	return view

func _fill_stance_tab(view: Dictionary) -> Dictionary:
	var stance_ctx: Dictionary = _host._stance_context()
	var current: StringName = stance_ctx.get("stance", &"") as StringName
	var cycle_key: String = _host.get_stance_cycle_key()
	var tiles: Array[Dictionary] = SkirmishStanceUi.build_stance_tiles(
		current, cycle_key, not cycle_key.is_empty()
	)
	var tile_ids: Array[String] = []
	for tile: Dictionary in tiles:
		tile_ids.append(str(tile.get("id", "")))
	view["mode"] = "grid"
	view["tiles"] = tiles
	view["list_key"] = "%s|stances|%s|%s" % [
		str(view.get("context_key", "")), ",".join(tile_ids), String(current),
	]
	var hint: String = "Applies to the selected military unit"
	if not cycle_key.is_empty():
		hint = "%s cycles stance  ·  %s" % [cycle_key, hint]
	hint = _host._detail_hint(hint)
	view["detail"] = {
		"title": "Stance", "cost": {},
		"state": SkirmishStanceUi.format_stance_caption(current),
		"hint": hint,
	}
	view["status"] = {
		"icon_key": &"action.stop", "progress": -1.0,
		"text": SkirmishStanceUi.format_stance_caption(current),
		"tooltip": "Combat stance controls auto-attack acquisition, chase leash and patrol. Units always auto-retaliate when attacked; explicit orders take priority while active.",
	}
	return view

func _fill_log_view(view: Dictionary) -> Dictionary:
	var tiles: Array[Dictionary] = []
	var parts: Array[String] = []
	var display_index: int = 0
	for index: int in range(_host._combat_log_entry_texts.size() - 1, -1, -1):
		var text: String = SkirmishHudFormat.first_line(_host._combat_log_entry_texts[index], 48)
		var category: StringName = _host._combat_log_entry_categories[index]
		var icon_key: StringName = StringName(str(COMBAT_LOG_CATEGORY_ICONS.get(category, &"action.log")))
		var color: Color = COMBAT_LOG_CATEGORY_COLORS.get(category, Color(0.85, 0.87, 0.90, 1.0)) as Color
		parts.append(text)
		tiles.append({
			"id": "log:%d" % display_index, "action": &"", "icon_key": icon_key,
			"text": text, "tooltip": text, "key_text": "",
			"state": "normal", "dim": false, "disabled": false,
			"text_color": color,
		})
		display_index += 1
	view["mode"] = "list"
	view["tiles"] = tiles
	view["list_key"] = "%s|log|%d|%s" % [
		str(view.get("context_key", "")), tiles.size(), "|".join(parts),
	]
	view["detail"] = {}
	view["status"] = {
		"icon_key": &"action.log", "progress": -1.0,
		"text": "%d entries (newest first)" % tiles.size() if not tiles.is_empty() else "No combat log entries yet",
		"tooltip": "Combat log — click the log button again or press Esc to close.",
	}
	return view

func _fill_controls_view(view: Dictionary) -> Dictionary:
	var tiles: Array[Dictionary] = []
	var keys: Array[String] = []
	for index: int in range(CONTROLS_HELP_ROWS.size()):
		var row: Dictionary = CONTROLS_HELP_ROWS[index]
		keys.append(str(row.get("key", "")))
		tiles.append({
			"id": "help:%d" % index, "action": &"",
			"icon_key": StringName(str(row.get("icon", &"action.help"))),
			"text": str(row.get("text", "")),
			"tooltip": str(row.get("tooltip", row.get("text", ""))),
			"key_text": str(row.get("key", "")),
			"state": "normal", "dim": false, "disabled": false,
		})
	view["mode"] = "list"
	view["tiles"] = tiles
	view["list_key"] = "%s|controls|%s" % [str(view.get("context_key", "")), ",".join(keys)]
	view["detail"] = {}
	view["status"] = {
		"icon_key": &"action.help", "progress": -1.0,
		"text": "Controls help", "tooltip": "Controls and shortcuts. Toggle via the ? button.",
	}
	return view
