extends RefCounted
## Merged Worker command-menu tab (formerly separate Worker + Plant tabs).
## Tiles are ordered in readable groups: field actions (Plant Sapling, Carry
## Sheep, Dismantle) -> Repair entries -> Specializations -> Drill. Overflow
## beyond one 2-row page is reachable through the section pager. Every tile
## uses a dedicated glyph-only pictogram so actions never look alike.
## Presentation only; reads host HUD state and world read-only queries.

const GROUP_FIELD: StringName = &"field"
const GROUP_REPAIR: StringName = &"repair"
const GROUP_SPECIALIZE: StringName = &"specialize"
const GROUP_DRILL: StringName = &"drill"
const GROUP_ORDER: Array[StringName] = [GROUP_FIELD, GROUP_REPAIR, GROUP_SPECIALIZE, GROUP_DRILL]
const TAB_HINT: String = "Field actions · Repair · Specialize · Drill"

var _host: Variant = null


func _init(host: Variant) -> void:
	_host = host


func fill_worker_tab(view: Dictionary) -> Dictionary:
	var tiles: Array[Dictionary] = []
	tiles.append(make_plant_sapling_tile())
	tiles.append(make_carry_sheep_tile())
	# Dismantle is always listed: the target mode needs no selected building
	# and the server validates the clicked bridge/ditch.
	var demolish_tile: Dictionary = make_demolish_tile()
	tiles.append(demolish_tile)
	tiles.append_array(_repair_tiles())
	tiles.append_array(_specialization_tiles())
	tiles.append_array(_drill_tiles())
	var tile_ids: Array[String] = []
	for tile: Dictionary in tiles:
		tile_ids.append(str(tile.get("id", "")))
	view["mode"] = "grid"
	view["tiles"] = tiles
	view["list_key"] = "%s|worker|%s" % [str(view.get("context_key", "")), ",".join(tile_ids)]
	view["detail"] = {
		"title": "Worker", "cost": {},
		"state": "Plant, carry sheep, dismantle, repair, specialize or drill",
		"hint": TAB_HINT,
	}
	if str(demolish_tile.get("state", "")) == "active":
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
			"icon_key": &"action.worker_menu", "progress": -1.0,
			"text": "Worker actions — %s" % TAB_HINT,
			"tooltip": "Plant saplings, carry sheep (%s), dismantle bridges/ditches (Delete), repair damaged buildings, specialize the Worker or drill it into a soldier." % carry_key_text(),
		}
	return view


static func carry_key_text() -> String:
	return HelpContentBuilder.get_action_keys_text(&"carry_sheep", "C")


func make_plant_sapling_tile() -> Dictionary:
	var cost: Dictionary = TreePlantingRules.get_cost()
	var can_afford: bool = _host._can_afford(cost)
	var state_text: String = "%d food  ·  grows in %s" % [TreePlantingRules.FOOD_COST, TreePlantingRules.format_grow_time()]
	if not can_afford:
		state_text = _host._not_enough_text(cost)
	return {
		"id": "order:plant_sapling", "action": &"order_mode", "icon_key": &"action.plant",
		"name": "Plant Sapling", "meta": {"mode": &"plant_sapling"}, "cost": cost, "group": GROUP_FIELD,
		"state": "normal", "dim": not can_afford, "disabled": false, "badge": "",
		"tooltip": SkirmishHudFormat.format_tile_tooltip(
			"Plant Sapling", cost,
			"Send a selected Worker to plant a neutral, walk-through sapling that grows into a harvestable tree after %s. Left-click valid ground; right-click/Esc cancels." % TreePlantingRules.format_grow_time(),
			state_text
		),
		"state_text": state_text,
		"hint": "Worker walks to site · neutral tree in %s" % TreePlantingRules.format_grow_time(),
	}


func make_carry_sheep_tile() -> Dictionary:
	var key: String = carry_key_text()
	return {
		"id": "order:carry_sheep", "action": &"order_mode", "icon_key": &"action.carry_sheep",
		"name": "Carry Sheep", "meta": {"mode": &"carry_sheep"}, "cost": {}, "group": GROUP_FIELD,
		"state": "normal", "dim": false, "disabled": false, "badge": "", "key_text": key,
		"tooltip": (
			"Carry Sheep (%s)\nThe nearest selected Worker picks up a live sheep and carries it; move him and he sets it down on arrival."
			+ " Left-click a sheep; right-click / Esc cancels. Right-clicking a sheep slaughters it instead. Sheep cannot be ordered directly."
		) % key,
		"state_text": "Click a live sheep",
		"hint": "Worker carries it · move him to set it down",
	}


func make_demolish_tile() -> Dictionary:
	# Worlds without the read-only target query keep the tile enabled.
	var has_targets: bool = _host._bool_world_call(&"has_demolishable_buildings", [], true)
	var summary_raw: Variant = _host._world_call(&"get_demolish_summary", [_host._local_player_id])
	var summary: Dictionary = summary_raw as Dictionary if summary_raw is Dictionary else {}
	var active: bool = bool(summary.get("active", false))
	var progress: float = float(summary.get("progress", -1.0))
	var state_text: String = "Click a bridge or ditch"
	if active:
		var target_name: String = str(summary.get("name", "Bridge or ditch")).strip_edges()
		if target_name.is_empty():
			target_name = "Bridge or ditch"
		if progress >= 0.0:
			state_text = "Dismantling %s — %d%%" % [target_name, int(round(clampf(progress, 0.0, 1.0) * 100.0))]
		else:
			state_text = "Dismantling %s…" % target_name
	elif not has_targets:
		state_text = "No bridge or ditch to dismantle"
	var enabled: bool = has_targets or active
	var tooltip: String = (
		"Dismantle\nSend selected Workers to take apart a completed neutral wooden bridge or ditch."
		+ " Left-click the target; right-click / Esc cancels. (Delete)"
	)
	if not enabled:
		tooltip = "Dismantle\nNo completed neutral bridge or ditch exists on the map yet."
	return {
		"id": "order:demolish", "action": &"order_mode", "icon_key": &"action.demolish",
		"name": "Dismantle", "meta": {"mode": &"demolish"}, "cost": {}, "group": GROUP_FIELD,
		"state": "active" if active else "normal", "dim": not enabled, "disabled": not enabled,
		"badge": "", "key_text": "Del", "tooltip": tooltip, "state_text": state_text,
		"hint": "Workers walk to the edge and dismantle it",
	}


func _repair_tiles() -> Array[Dictionary]:
	var tiles: Array[Dictionary] = []
	if not _host._has_world_method(&"get_repair_info") or not bool(_host._selection_ctx.get("has_own_worker", false)):
		return tiles
	for entity_id: int in _host._definition_glue().owned_constructed_building_ids():
		var raw: Variant = _host._world_call(&"get_repair_info", [entity_id, _host._local_player_id])
		if not (raw is Dictionary):
			continue
		var info: Dictionary = raw as Dictionary
		if not RepairRules.is_damaged(float(info.get("health", 0.0)), float(info.get("max_health", 0.0))):
			continue
		var building_name: String = str(info.get("name", "Building")).strip_edges()
		if building_name.is_empty():
			building_name = "Building"
		var raw_cost: Variant = info.get("cost", {})
		var cost: Dictionary = _host._normalize_cost_entries(raw_cost as Dictionary) if raw_cost is Dictionary else {}
		var reason: StringName = StringName(str(info.get("reason", &"")))
		var block: String = ""
		if reason == &"repair_in_progress":
			block = "Repairing — %d HP left" % int(ceilf(float(info.get("remaining_hp", 0.0))))
		elif not bool(info.get("ok", false)):
			block = _host._lifecycle_block_text(reason)
		elif not _host._can_afford(cost):
			block = _host._not_enough_text(cost)
		var missing: int = int(ceilf(float(info.get("missing_health", 0.0))))
		var state_text: String = block if not block.is_empty() else "Repair %d HP — %s" % [missing, SkirmishHudFormat.format_cost(cost)]
		var title: String = "Repair %s" % building_name
		tiles.append({
			"id": "repair:%d" % entity_id, "action": &"repair", "icon_key": &"action.repair",
			"name": title, "group": GROUP_REPAIR,
			"meta": {"building_entity_id": entity_id, "building_id": StringName(str(info.get("building_id", &"")))},
			"cost": cost, "state": "normal", "dim": not block.is_empty(), "disabled": false,
			"tooltip": SkirmishHudFormat.format_tile_tooltip(
				title, cost, "Restores up to %d HP over time using the selected Workers' build power." % missing, state_text
			),
			"state_text": state_text, "hint": "",
		})
	return tiles


func _specialization_tiles() -> Array[Dictionary]:
	var tiles: Array[Dictionary] = []
	for option: Dictionary in _host._spec_options:
		var spec_id: StringName = StringName(str(option.get("spec_id", &"")))
		if spec_id == &"":
			continue
		var display_name: String = str(option.get("display_name", String(spec_id))).strip_edges()
		var description: String = str(option.get("description", "")).strip_edges()
		var terms: String = SkirmishHudFormat.format_specialization_terms(
			str(option.get("bonus_summary", "")).strip_edges(), str(option.get("drawback_summary", "")).strip_edges()
		)
		var raw_cost: Variant = option.get("cost", {})
		var cost: Dictionary = raw_cost as Dictionary if raw_cost is Dictionary else {}
		var block: String = "" if _host._can_afford(cost) else _host._not_enough_text(cost)
		var state_text: String = block if not block.is_empty() else (terms if not terms.is_empty() else "Click to specialize")
		var tooltip_state: String = state_text if block.is_empty() else ("%s\n%s" % [terms, block] if not terms.is_empty() else block)
		tiles.append({
			"id": "spec:%s" % String(spec_id), "action": &"specialize",
			"icon_key": StringName("specialization.%s" % String(spec_id)), "name": display_name,
			"meta": {"specialization_id": spec_id}, "group": GROUP_SPECIALIZE,
			"cost": cost, "state": "normal", "dim": not block.is_empty(), "disabled": false,
			"tooltip": SkirmishHudFormat.format_tile_tooltip(display_name, cost, description, tooltip_state),
			"state_text": state_text, "hint": terms if not block.is_empty() else "",
		})
	return tiles


func _drill_tiles() -> Array[Dictionary]:
	var tiles: Array[Dictionary] = []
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
		if not _host._bool_world_call(&"is_unit_unlocked", [_host._local_player_id, unit_id], true):
			block = _host._unlock_block_text(unit_id)
		elif not _host._can_afford(cost):
			block = _host._not_enough_text(cost)
		var state_text: String = block if not block.is_empty() else "Drill at %s (%.1fs)" % [building_name, float(option.get("time", 0.0))]
		var title: String = "Drill %s" % unit_name
		tiles.append({
			"id": "drill:%d:%s" % [building_entity_id, String(unit_id)], "action": &"drill",
			"icon_key": &"action.drill", "name": title, "group": GROUP_DRILL,
			"meta": {
				"unit_id": unit_id, "building_id": building_entity_id, "building_entity_id": building_entity_id,
				"building_definition_id": StringName(str(option.get("building_id", &""))),
			},
			"cost": cost, "state": "normal", "dim": not block.is_empty(), "disabled": false,
			"tooltip": SkirmishHudFormat.format_tile_tooltip(
				title, cost, "Turn this Worker into a %s at %s." % [unit_name, building_name], state_text
			),
			"state_text": state_text, "hint": "",
		})
	return tiles
