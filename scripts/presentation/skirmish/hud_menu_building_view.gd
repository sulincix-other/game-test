extends RefCounted
## Building-hosted command-menu views: garrison, hero recall, upgrade, train,
## research, age and construction-progress tabs/cards. Presentation only;
## reads host HUD state and world read-only queries through _host.

var _host: Variant = null


func _init(host: Variant) -> void:
	_host = host


func _fill_building_view(view: Dictionary) -> Dictionary:
	var info: Dictionary = _host._selected_building_info()
	var tabs: Array[Dictionary] = _host._building_tabs(info)
	var ids: Array[StringName] = _host._tab_ids(tabs)
	var tab: StringName = _host._active_tab
	if not ids.has(tab) or (tab == &"controls" and not _host._controls_visible):
		tab = &"" if ids.is_empty() else ids[0]
	view["tabs"] = tabs
	view["active_tab"] = tab
	view["context_key"] = _host._context_key_for(&"building")
	if tab == &"train":
		return _fill_train_tab(view, info)
	if tab == &"research":
		return _fill_research_tab(view, info)
	if tab == &"age":
		return _fill_age_tab(view, info)
	if tab == &"upgrade":
		return _fill_upgrade_tab(view, info)
	if tab == &"hero":
		return _fill_hero_recall_tab(view, info)
	if tab == &"garrison":
		return _fill_garrison_tab(view, info)
	if tab == &"controls":
		return _host._fill_controls_view(view)
	return _fill_building_card(view, info)

func _garrison_state_for_host(entity_id: int, building_id: StringName = &"") -> Dictionary:
	var raw: Variant = _host._world_call(&"get_garrison_state", [entity_id])
	if raw is Dictionary and not (raw as Dictionary).is_empty():
		return raw as Dictionary
	return {
		"host": entity_id, "host_entity_id": entity_id, "active": false,
		"danger": false, "calm_remaining": 0.0,
		"capacity": GarrisonCatalog.get_capacity(building_id),
		"worker_count": 0, "workers": [],
	}

func _fill_garrison_tab(view: Dictionary, info: Dictionary) -> Dictionary:
	var entity_id: int = int(info.get("entity_id", 0))
	var garrison_building_id: StringName = StringName(str(info.get("building_id", &"")))
	var state: Dictionary = _garrison_state_for_host(entity_id, garrison_building_id)
	var tile_id: String = GarrisonAlarmRules.get_tile_id()
	var label: String = GarrisonAlarmRules.format_tile_label(state)
	var hotkey: String = KeyBindingService.get_primary_key_label(&"garrison_alarm")
	var tooltip: String = GarrisonAlarmRules.format_tooltip(state, hotkey)
	var status_text: String = GarrisonAlarmRules.format_hud_status(state)
	var worker_count: int = int(state.get("worker_count", 0))
	var occupant_rows: Array[Dictionary] = _host._garrison_occupant_rows(entity_id)
	var occupant_summary: String = _host.get_garrison_occupant_summary(entity_id)
	if worker_count > 0 and not occupant_summary.is_empty():
		status_text = "%s  ·  Inside: %s" % [status_text, occupant_summary]
	var tiles: Array[Dictionary] = [{
		"id": tile_id, "action": &"garrison_alarm", "icon_key": &"action.hud",
		"name": label, "meta": {"host_entity_id": entity_id},
		"cost": {}, "state": "normal", "dim": false, "disabled": false,
		"tooltip": tooltip, "state_text": status_text, "hint": "", "key_text": hotkey,
	}]
	for occupant_row: Dictionary in occupant_rows:
		var occ_unit_id: StringName = occupant_row.get("unit_id", &"") as StringName
		var occ_count: int = int(occupant_row.get("count", 1))
		var occ_name: String = str(occupant_row.get("name", "Unit"))
		tiles.append({
			"id": "garrison_occupant:%s" % String(occ_unit_id), "action": &"",
			"icon_key": occ_unit_id if occ_unit_id != &"" else &"action.focus",
			"name": occ_name, "meta": {"unit_id": occ_unit_id, "count": occ_count},
			"cost": {}, "state": "selected", "dim": false, "disabled": true,
			"badge": "×%d" % occ_count if occ_count > 1 else "",
			"tooltip": "%s inside this building." % occ_name,
			"state_text": "%d inside" % occ_count, "hint": "", "text": occ_name,
		})
	if worker_count > 0 and _host._has_world_method(&"request_release_garrison_occupants"):
		var release_id: String = _host.get_garrison_release_tile_id(entity_id)
		tiles.append({
			"id": release_id, "action": &"release_garrison", "icon_key": &"action.focus",
			"name": "Release Occupants", "meta": {"host_entity_id": entity_id},
			"cost": {}, "state": "normal", "dim": false, "disabled": false,
			"badge": "×%d" % worker_count,
			"tooltip": "Unload all %d occupant(s) from this building onto the battlefield." % worker_count,
			"state_text": "Unload %d occupant(s)" % worker_count, "hint": "", "key_text": "",
		})
	view["mode"] = "grid"
	view["tiles"] = tiles
	view["list_key"] = "%s|garrison|%d|%s|%d|%s|%s" % [
		str(view.get("context_key", "")), entity_id, label,
		worker_count, status_text, occupant_summary,
	]
	view["detail"] = {
		"title": "Garrison", "cost": {},
		"state": status_text,
		"hint": "Shelters own Workers inside the effective aura (linked tower auras included). Release Occupants unloads them on demand.",
	}
	view["status"] = {
		"icon_key": &"action.hud", "progress": -1.0,
		"text": status_text, "tooltip": tooltip,
	}
	return view

func _hero_recall_supported() -> bool:
	return _host._world != null and is_instance_valid(_host._world) and _host._world.has_method(&"can_recall_hero")

func _hero_recall_snapshot() -> Dictionary:
	var raw: Variant = _host._world_call(&"can_recall_hero", [_host._local_player_id])
	if raw is Dictionary:
		return raw as Dictionary
	return {}

func _hero_recall_cost(raw: Variant) -> Dictionary:
	var cost: Dictionary = {}
	if raw is Dictionary:
		for kind: String in ["gold", "food"]:
			var amount: int = int((raw as Dictionary).get(kind, 0))
			if amount > 0:
				cost[kind] = amount
	return cost

func _hero_recall_missing_text(missing: Variant, cost: Dictionary) -> String:
	var parts: Array[String] = []
	if missing is Dictionary:
		for kind: String in ["gold", "food"]:
			var amount: int = int((missing as Dictionary).get(kind, 0))
			if amount > 0:
				parts.append("%d %s" % [amount, kind])
	if parts.is_empty():
		return _host._not_enough_text(cost)
	return "Need %s" % ", ".join(parts)

func _fill_hero_recall_tab(view: Dictionary, info: Dictionary) -> Dictionary:
	var snapshot: Dictionary = _hero_recall_snapshot()
	if snapshot.is_empty():
		return _fill_building_card(view, info)
	var tile_id: String = "recall_hero"
	var ok: bool = bool(snapshot.get("ok", false))
	var reason: StringName = StringName(str(snapshot.get("reason", &"")))
	var hero_name: String = str(snapshot.get("hero_name", "")).strip_edges()
	if hero_name.is_empty():
		hero_name = "Hero"
	var cost: Dictionary = _hero_recall_cost(snapshot.get("cost", {}))
	var missing: Variant = snapshot.get("missing", {})
	var title: String = "%s Recall" % hero_name
	var state_text: String = ""
	var progress: float = float(snapshot.get("recall_progress", 0.0))
	var badge: String = ""
	if ok:
		var seconds_text: String = HeroRecallRules.format_seconds(
			float(snapshot.get("recall_seconds", 0.0))
		)
		state_text = "Recall to Town Center (%s)" % seconds_text
	else:
		match reason:
			&"hero_alive":
				state_text = "Hero is alive"
			&"no_fallen_hero":
				state_text = "No fallen hero"
			&"not_enough_resources":
				state_text = _hero_recall_missing_text(missing, cost)
			&"recall_in_progress":
				var remaining_text: String = HeroRecallRules.format_seconds(
					float(snapshot.get("recall_remaining", 0.0))
				)
				state_text = "Recalling — %s" % remaining_text
				badge = remaining_text
				progress = clampf(progress, 0.0, 1.0)
			_:
				state_text = SkirmishHudFormat.describe_reason(reason).trim_suffix(".")
				if state_text.is_empty():
					state_text = "Unavailable"
	var dim: bool = not ok
	var description: String = "Recall your fallen hero beside your Town Center."
	var tooltip: String = SkirmishHudFormat.format_tile_tooltip(title, cost, description, state_text)
	var tile: Dictionary = {
		"id": tile_id, "action": &"recall_hero", "icon_key": &"action.recall_hero",
		"name": title, "cost": cost, "cost_text": SkirmishHudFormat.format_compact_cost(cost),
		"meta": {
			"hero_id": snapshot.get("hero_id", &""),
			"town_center_id": int(snapshot.get("town_center_id", 0)),
			"entity_id": int(info.get("entity_id", 0)),
			"hero_level": int(snapshot.get("hero_level", 1)),
			"recall_seconds": float(snapshot.get("recall_seconds", 0.0)),
		},
		"state": "normal", "dim": dim, "disabled": dim, "progress": progress, "badge": badge,
		"tooltip": tooltip, "state_text": state_text, "hint": "",
	}
	view["mode"] = "grid"
	view["tiles"] = [tile]
	view["list_key"] = "%s|hero|%s" % [str(view.get("context_key", "")), tile_id]
	view["detail"] = {
		"title": title, "cost": cost, "state": state_text,
		"hint": "Recalls your fallen hero at the Town Center",
	}
	view["status"] = {
		"icon_key": &"action.recall_hero", "progress": -1.0,
		"text": SkirmishHudFormat.first_line(state_text, 36), "tooltip": state_text,
		"emphasis": ok,
	}
	return view

func _fill_building_card(view: Dictionary, info: Dictionary) -> Dictionary:
	var ctx: Dictionary = _host._selection_ctx
	var icon_key: StringName = StringName(str(ctx.get("icon_key", &"")))
	var raw_status: String = str(ctx.get("status", _host._selection_status))
	if raw_status.strip_edges().is_empty():
		raw_status = _host._selection_status
	var lines: Array[String] = _host._card_body_lines(raw_status, str(info.get("name", _host._selection_title)))
	var rows: Array[Dictionary] = []
	for index: int in range(lines.size()):
		rows.append({
			"id": "info:%d" % index, "action": &"", "icon_key": icon_key if icon_key != &"" else &"action.help",
			"text": lines[index], "tooltip": lines[index], "key_text": "",
			"state": "normal", "dim": false, "disabled": false,
		})
	view["mode"] = "list"
	view["tiles"] = rows
	view["list_key"] = "%s|card|%s|%s" % [str(view.get("context_key", "")), "|".join(lines), _host._context_hint_text]
	if _host._context_hint_text.is_empty():
		view["detail"] = {}
	else:
		view["detail"] = {
			"title": "Context order", "cost": {}, "state": "Cursor action",
			"hint": _host._context_hint_text,
		}
	view["status"] = {"icon_key": &"", "progress": -1.0, "text": "", "tooltip": raw_status}
	return view

func _fill_building_progress_view(view: Dictionary) -> Dictionary:
	var ctx: Dictionary = _host._selection_ctx
	var progress: float = clampf(float(ctx.get("build_progress", 0.0)), 0.0, 1.0)
	var caption: String = "Under construction %s" % SkirmishHudFormat.format_progress_caption(progress)
	var icon_key: StringName = StringName(str(ctx.get("icon_key", &"")))
	var rows: Array[Dictionary] = [{
		"id": "info:0", "action": &"", "icon_key": &"action.build",
		"text": caption, "tooltip": caption, "key_text": "",
		"state": "normal", "dim": false, "disabled": false,
	}]
	var hint_row: String = "Right-click with Workers to help build"
	rows.append({
		"id": "info:1", "action": &"", "icon_key": icon_key if icon_key != &"" else &"action.build",
		"text": hint_row, "tooltip": hint_row, "key_text": "",
		"state": "normal", "dim": false, "disabled": false,
	})
	var cancel_entity_id: int = int(ctx.get("building_entity_id", 0))
	if (
		cancel_entity_id > 0 and str(ctx.get("owner", "")) == "own"
		and _host._has_world_method(&"get_construction_refund")
		and _host._has_world_method(&"can_cancel_construction")
	):
		var refund_raw: Variant = _host._world_call(&"get_construction_refund", [cancel_entity_id])
		var refund: Dictionary = _host._normalize_cost_entries(refund_raw as Dictionary) if refund_raw is Dictionary else {}
		var check_raw: Variant = _host._world_call(&"can_cancel_construction", [_host._local_player_id, cancel_entity_id])
		var can_cancel: bool = true
		if check_raw is Dictionary:
			can_cancel = bool((check_raw as Dictionary).get("ok", false))
		var refund_text: String = SkirmishHudFormat.format_cost(refund)
		var cancel_text: String = "Cancel construction (refund %s)" % refund_text
		rows.append({
			"id": "cancel_construction", "action": &"cancel_construction", "icon_key": &"action.close",
			"text": cancel_text,
			"tooltip": "Cancel this construction site and refund %s." % refund_text,
			"key_text": "", "state": "normal", "dim": not can_cancel, "disabled": false,
			"meta": {"building_entity_id": cancel_entity_id},
		})
	view["mode"] = "list"
	view["tiles"] = rows
	view["list_key"] = "%s|build_progress" % str(view.get("context_key", ""))
	view["detail"] = {}
	view["status"] = {
		"icon_key": &"action.build", "progress": progress, "text": caption,
		"tooltip": caption, "emphasis": true,
	}
	return view

func _fill_train_tab(view: Dictionary, info: Dictionary) -> Dictionary:
	var tiles: Array[Dictionary] = []
	var queue_ids: Array[StringName] = []
	for raw_entry: Variant in _host._train_queue:
		if raw_entry is Dictionary:
			queue_ids.append(StringName(str((raw_entry as Dictionary).get("unit_id", &""))))
		else:
			queue_ids.append(StringName(str(raw_entry)))
	var queue_limit: int = SkirmishProductionService.MAX_QUEUE_LENGTH
	var queue_full: bool = _host._train_queue.size() >= queue_limit
	var list_parts: Array[String] = []
	var unit_names: Dictionary = {}
	for unit_id: StringName in _host._train_ids:
		var definition: Variant = _host._lookup_definition(&"get_unit_definition", unit_id)
		var unit_name: String = _host._unit_display_name(unit_id)
		unit_names[unit_id] = unit_name
		var cost: Dictionary = _host._effective_unit_cost(unit_id, definition)
		var description: String = _host._definition_text(definition, "description")
		var pop_cost: int = int(definition.get("population_cost")) if definition != null else 1
		var block: String = ""
		if not _host._bool_world_call(&"is_unit_unlocked", [_host._local_player_id, unit_id], true):
			block = _host._unlock_block_text(unit_id)
		elif not _host._can_afford(cost):
			block = _host._not_enough_text(cost)
		elif _host._population_capped_for(pop_cost):
			block = "Population cap reached"
		elif queue_full:
			block = "Queue full"
		var is_active: bool = not queue_ids.is_empty() and queue_ids[0] == unit_id
		var queued_count: int = queue_ids.count(unit_id)
		var state: String = "normal"
		var dim: bool = false
		var disabled: bool = false
		var progress: float = -1.0
		var badge: String = ""
		var queue_block: String = block
		if is_active:
			state = "active"
			progress = _host._train_progress
			badge = "%d%%" % int(round(_host._train_progress * 100.0))
			# An active training tile stays clickable while another unit can be
			# queued behind it (repeat clicks fill the queue); only hard blocks
			# (queue full / cost / population / lock) disable it.
			disabled = not queue_block.is_empty()
			dim = false
			if queue_block.is_empty():
				block = "Training — %s · Click to queue another" % SkirmishHudFormat.format_progress_caption(_host._train_progress)
			else:
				block = queue_block
		elif not block.is_empty():
			dim = true
		elif queued_count > 0:
			badge = "×%d" % queued_count
		var state_text: String = block if not block.is_empty() else "Click to train"
		list_parts.append(String(unit_id))
		tiles.append({
			"id": String(unit_id), "action": &"train", "icon_key": unit_id, "name": unit_name,
			"meta": {"unit_id": unit_id},
			"cost": cost, "state": state, "dim": dim, "disabled": disabled, "progress": progress,
			"badge": badge,
			"tooltip": SkirmishHudFormat.format_tile_tooltip(unit_name, cost, description, state_text),
			"state_text": state_text, "hint": "",
		})
	var train_entity_id: int = int(info.get("entity_id", 0))
	if not _host._train_queue.is_empty() and train_entity_id > 0 and _host._has_world_method(&"get_production_cancel_preview"):
		var preview_raw: Variant = _host._world_call(&"get_production_cancel_preview", [train_entity_id, -1])
		if preview_raw is Dictionary and bool((preview_raw as Dictionary).get("ok", false)):
			var preview: Dictionary = preview_raw as Dictionary
			var raw_refund: Variant = preview.get("cost", {})
			var refund: Dictionary = _host._normalize_cost_entries(raw_refund as Dictionary) if raw_refund is Dictionary else {}
			var cancel_unit_name: String = str(preview.get("unit_name", "unit")).strip_edges()
			if cancel_unit_name.is_empty():
				cancel_unit_name = "unit"
			var refund_text: String = SkirmishHudFormat.format_cost(refund)
			var was_front: bool = bool(preview.get("was_front", false))
			var cancel_title: String = "Cancel Active" if was_front else "Cancel Last"
			# Always request index -1 (last at execution time) so a stale snapshot
			# cannot target the wrong slot after the queue progressed.
			var cancel_index: int = -1
			var cancel_tile_id: String = "cancel_production"
			list_parts.append(cancel_tile_id)
			tiles.append({
				"id": cancel_tile_id, "action": &"cancel_production", "icon_key": &"action.close",
				"name": cancel_title,
				"meta": {
					"building_entity_id": train_entity_id, "index": cancel_index,
					"unit_id": preview.get("unit_id", &""),
				},
				"cost": {}, "state": "normal", "dim": false, "disabled": false,
				"tooltip": "Cancel %s — refund %s." % [cancel_unit_name, refund_text],
				"state_text": "Refund %s" % refund_text, "hint": "",
			})
	_host._train_queue_text = SkirmishHudFormat.format_short_queue_text(_host._train_queue, _host._train_progress, unit_names)
	view["mode"] = "grid"
	view["tiles"] = tiles
	view["list_key"] = "%s|train|%s" % [str(view.get("context_key", "")), ",".join(list_parts)]
	view["detail"] = {
		"title": "Train", "cost": {}, "state": "Queue %d/%d" % [_host._train_queue.size(), queue_limit],
		"hint": "Dimmed tiles need resources, housing or queue space",
	}
	view["status"] = {
		"icon_key": &"action.train",
		"progress": _host._train_progress if not _host._train_queue.is_empty() else -1.0,
		"text": _host._train_queue_text, "tooltip": _host._train_queue_text,
		"emphasis": not _host._train_queue.is_empty(),
	}
	return view

func _find_research_entry(tech_id: StringName) -> Dictionary:
	for entry: Dictionary in _host._research_entries:
		if StringName(str(entry.get("tech_id", &""))) == tech_id:
			return entry
	return {}

func _synthesize_research_entry(tech_id: StringName) -> Dictionary:
	var definition: Variant = _host._lookup_definition(&"get_technology_definition", tech_id)
	if definition == null:
		return {}
	var display_name: String = str(_host._def_get(definition, "display_name", "")).strip_edges()
	if display_name.is_empty():
		display_name = String(tech_id)
	var cost: Dictionary = _host._definition_cost(definition)
	return {
		"tech_id": tech_id, "display_name": display_name,
		"description": str(_host._def_get(definition, "description", "")),
		"cost": cost, "cost_text": SkirmishHudFormat.format_compact_cost(cost),
		"status": &"locked", "status_text": "Unavailable", "host_building_id": tech_id,
		"icon_key": tech_id,
	}

func _fill_research_tab(view: Dictionary, info: Dictionary) -> Dictionary:
	var building_id: StringName = StringName(str(info.get("building_id", &"")))
	var tech_ids: Array[StringName] = _host._host_building_tech_ids(building_id)
	var tiles: Array[Dictionary] = []
	var list_parts: Array[String] = []
	var active_tech_id: StringName = &""
	for tech_id: StringName in tech_ids:
		if tech_id == &"":
			continue
		var entry: Dictionary = _find_research_entry(tech_id)
		if entry.is_empty():
			entry = _synthesize_research_entry(tech_id)
		if entry.is_empty():
			continue
		var display_name: String = str(entry.get("display_name", String(tech_id))).strip_edges()
		var description: String = str(entry.get("description", "")).strip_edges()
		var raw_cost: Variant = entry.get("cost", {})
		var cost: Dictionary = raw_cost as Dictionary if raw_cost is Dictionary else {}
		var status: StringName = StringName(str(entry.get("status", &"locked")))
		var status_text: String = str(entry.get("status_text", "")).strip_edges()
		var is_active: bool = status == &"active" or tech_id == _host._research_active_id
		var state: String = "normal"
		var dim: bool = false
		var disabled: bool = false
		var progress: float = -1.0
		var badge: String = ""
		var state_text: String = ""
		if status == &"researched":
			state = "researched"
			disabled = true
			badge = "✓"
			state_text = "Researched"
		elif is_active:
			state = "active"
			disabled = true
			active_tech_id = tech_id
			progress = _host._research_active_progress
			var caption: String = SkirmishHudFormat.format_progress_caption(_host._research_active_progress, _host._research_active_remaining)
			badge = "%d%%" % int(round(_host._research_active_progress * 100.0))
			state_text = "Researching — %s" % caption
		elif status == &"available" and _host._can_afford(cost):
			state_text = "Click to research"
		else:
			dim = true
			if status == &"available":
				state_text = _host._not_enough_text(cost)
			elif not status_text.is_empty():
				state_text = status_text.trim_suffix(".")
			else:
				state_text = "Locked"
		list_parts.append(String(tech_id))
		tiles.append({
			"id": String(tech_id), "action": &"research", "icon_key": tech_id, "name": display_name,
			"meta": {"tech_id": tech_id},
			"cost": cost, "state": state, "dim": dim, "disabled": disabled, "progress": progress,
			"badge": badge,
			"tooltip": SkirmishHudFormat.format_tile_tooltip(display_name, cost, description, state_text),
			"state_text": state_text, "hint": "",
		})
	if active_tech_id != &"" and _host._has_world_method(&"get_research_cancel_preview"):
		var cancel_preview_raw: Variant = _host._world_call(
			&"get_research_cancel_preview", [_host._local_player_id, active_tech_id]
		)
		if cancel_preview_raw is Dictionary and bool((cancel_preview_raw as Dictionary).get("ok", false)):
			var cancel_preview: Dictionary = cancel_preview_raw as Dictionary
			var raw_refund: Variant = cancel_preview.get("cost", {})
			var refund: Dictionary = _host._normalize_cost_entries(raw_refund as Dictionary) if raw_refund is Dictionary else {}
			var refund_text: String = SkirmishHudFormat.format_cost(refund)
			var research_name: String = str(cancel_preview.get("name", active_tech_id)).strip_edges()
			if research_name.is_empty():
				research_name = String(active_tech_id)
			list_parts.append("cancel_research")
			tiles.append({
				"id": "cancel_research", "action": &"cancel_research", "icon_key": &"action.close",
				"name": "Cancel Research", "meta": {"tech_id": active_tech_id},
				"cost": {}, "state": "normal", "dim": false, "disabled": false,
				"tooltip": "Cancel research on %s — refund %s." % [research_name, refund_text],
				"state_text": "Refund %s" % refund_text, "hint": "",
			})
	view["mode"] = "grid"
	view["tiles"] = tiles
	view["list_key"] = "%s|research|%s" % [str(view.get("context_key", "")), ",".join(list_parts)]
	var building_name: String = str(info.get("name", "Building"))
	view["detail"] = {
		"title": "Research", "cost": {},
		"state": SkirmishHudFormat.first_line("Host: %s" % building_name, 26),
		"hint": "Only this building's technologies appear here",
	}
	if active_tech_id != &"":
		var active_name: String = _host._research_active_name
		if active_name.is_empty():
			active_name = str((_find_research_entry(active_tech_id) as Dictionary).get("display_name", String(active_tech_id)))
		var caption: String = SkirmishHudFormat.format_progress_caption(_host._research_active_progress, _host._research_active_remaining)
		view["status"] = {
			"icon_key": active_tech_id, "progress": _host._research_active_progress,
			"text": "Researching %s" % caption,
			"tooltip": "Researching %s — %s" % [active_name, caption], "emphasis": true,
		}
	else:
		view["status"] = {
			"icon_key": &"action.research", "progress": -1.0,
			"text": "No active research" if not tiles.is_empty() else "No research here",
			"tooltip": "Start a technology hosted by this building.",
		}
	return view

func _fill_age_tab(view: Dictionary, info: Dictionary) -> Dictionary:
	var max_age: bool = _host._next_age_name.is_empty() or not _host._age_advance_visible
	var tile_id: String = _host._age_tile_id()
	var age_name: String = _host._next_age_name if not _host._next_age_name.is_empty() else _host._current_age_name
	var icon_key: StringName = _host._next_age_id if _host._next_age_id != &"" and SkirmishHudIcons.is_known_key(_host._next_age_id) else _host.get_age_icon_key()
	var state: String = "normal"
	var dim: bool = false
	var disabled: bool = false
	var progress: float = -1.0
	var badge: String = ""
	var state_text: String = ""
	if max_age:
		state = "researched"
		disabled = true
		badge = "MAX"
		state_text = "Highest age reached"
	elif _host._age_advancing:
		state = "active"
		disabled = true
		progress = _host._age_progress
		badge = "%d%%" % int(round(_host._age_progress * 100.0))
		state_text = "Advancing — %s" % SkirmishHudFormat.format_progress_caption(_host._age_progress, _host._age_remaining)
	elif _host._age_can_advance:
		state_text = "Click to advance"
	else:
		dim = true
		state_text = _host._age_block_text if not _host._age_block_text.is_empty() else "Cannot advance yet"
	var cost: Dictionary = {} if max_age else _host._age_cost
	var title: String = "Final age: %s" % _host._current_age_name if max_age else "Advance to %s" % age_name
	var description: String = "%s is the final age" % _host._current_age_name if max_age else "Leads to the next age with new unlocks."
	var tile: Dictionary = {
		"id": tile_id, "action": &"age", "icon_key": icon_key, "name": age_name,
		"cost": cost, "state": state, "dim": dim, "disabled": disabled, "progress": progress,
		"badge": badge,
		"tooltip": SkirmishHudFormat.format_tile_tooltip(title, cost, description, state_text),
		"state_text": state_text, "hint": "",
	}
	view["mode"] = "grid"
	view["tiles"] = [tile]
	view["list_key"] = "%s|age|%s" % [str(view.get("context_key", "")), tile_id]
	view["detail"] = {
		"title": age_name, "cost": cost,
		"state": SkirmishHudFormat.first_line("Current: %s" % _host._current_age_name, 26),
		"hint": "Town Center hosts age advance",
	}
	if max_age:
		view["status"] = {
			"icon_key": _host.get_age_icon_key(), "progress": -1.0,
			"text": "Highest age reached", "tooltip": _host._current_age_name,
		}
	elif _host._age_advancing:
		var caption: String = SkirmishHudFormat.format_progress_caption(_host._age_progress, _host._age_remaining)
		view["status"] = {
			"icon_key": icon_key, "progress": _host._age_progress,
			"text": "Advancing %s" % caption,
			"tooltip": "Advancing to %s — %s" % [age_name, caption], "emphasis": true,
		}
	elif dim:
		var reason: String = state_text
		view["status"] = {
			"icon_key": &"action.lock", "progress": -1.0,
			"text": SkirmishHudFormat.first_line(reason, 34), "tooltip": reason,
		}
	else:
		view["status"] = {
			"icon_key": icon_key, "progress": -1.0,
			"text": SkirmishHudFormat.first_line("Ready: %s" % age_name, 30),
			"tooltip": "Advance to %s." % age_name, "emphasis": true,
		}
	return view

func _fill_upgrade_tab(view: Dictionary, info: Dictionary) -> Dictionary:
	var entries: Array[Dictionary] = _host._resolve_upgrade_entries(info)
	if entries.is_empty():
		var fallback_name: String = _host._upgrade_target_name.strip_edges()
		if not fallback_name.is_empty():
			var fallback_target: StringName = _host._building_id_for_display_name(fallback_name)
			entries.append({
				"option_id": fallback_target if fallback_target != &"" else fallback_name,
				"target_id": fallback_target, "name": fallback_name,
				"cost": _host._upgrade_cost.duplicate(true), "time": 0.0,
				"available": _host._upgrade_reason.is_empty(), "reason": &"",
				"reason_text": _host._upgrade_reason, "legacy": true,
			})
	var entity_id: int = int(info.get("entity_id", 0))
	if entity_id <= 0:
		entity_id = _host._upgrade_entity_id
	_host._upgrade_tile_options.clear()
	var tiles: Array[Dictionary] = []
	var tile_ids: Array[String] = []
	var tile_names: Array[String] = []
	var used_ids: Array[String] = []
	var primary_state_text: String = ""
	var active_state_text: String = ""
	var any_clickable: bool = false
	for index: int in range(entries.size()):
		var option: Dictionary = entries[index].duplicate(true)
		var tile_id: String = "upgrade"
		if index > 0:
			tile_id = _host._upgrade_option_tile_id(option, index, used_ids)
		used_ids.append(tile_id)
		_host._upgrade_tile_options[tile_id] = option
		var tile: Dictionary = _build_upgrade_tile(option, tile_id, entity_id)
		if index == 0:
			primary_state_text = str(tile.get("state_text", ""))
		if _host._upgrade_upgrading and _host._is_active_upgrade_option(option):
			active_state_text = str(tile.get("state_text", ""))
		if not bool(tile.get("dim", false)) and not bool(tile.get("disabled", false)):
			any_clickable = true
		tile_ids.append(tile_id)
		tile_names.append(str(option.get("name", "Upgrade")))
		tiles.append(tile)
	if (
		_host._upgrade_upgrading and entity_id > 0
		and _host._has_world_method(&"get_upgrade_cancel_preview")
	):
		var cancel_raw: Variant = _host._world_call(
			&"get_upgrade_cancel_preview", [_host._local_player_id, entity_id]
		)
		if cancel_raw is Dictionary and bool((cancel_raw as Dictionary).get("ok", false)):
			var cancel_preview: Dictionary = cancel_raw as Dictionary
			var raw_refund: Variant = cancel_preview.get("cost", {})
			var refund: Dictionary = _host._normalize_cost_entries(raw_refund as Dictionary) if raw_refund is Dictionary else {}
			var refund_text: String = SkirmishHudFormat.format_cost(refund)
			var target_label: String = str(cancel_preview.get("target_name", "upgrade")).strip_edges()
			if target_label.is_empty():
				target_label = "upgrade"
			var cancel_upgrade_id: String = "cancel_upgrade"
			tile_ids.append(cancel_upgrade_id)
			tiles.append({
				"id": cancel_upgrade_id, "action": &"cancel_upgrade", "icon_key": &"action.close",
				"name": "Cancel Upgrade", "meta": {"building_entity_id": entity_id},
				"cost": {}, "state": "normal", "dim": false, "disabled": false,
				"tooltip": "Cancel upgrade to %s — refund %s." % [target_label, refund_text],
				"state_text": "Refund %s" % refund_text, "hint": "",
			})
	var primary: Dictionary = entries[0] if not entries.is_empty() else {}
	var primary_name: String = str(primary.get("name", _host._upgrade_target_name))
	var primary_cost: Dictionary = (primary.get("cost", _host._upgrade_cost) as Dictionary)
	var primary_target_id: StringName = primary.get("target_id", &"") as StringName
	if primary_target_id == &"":
		primary_target_id = _host._building_id_for_display_name(primary_name)
	var detail_state: String = primary_state_text
	var status_text: String = primary_state_text
	if tiles.size() > 1:
		if _host._upgrade_upgrading:
			if not active_state_text.is_empty():
				detail_state = active_state_text
				status_text = active_state_text
		elif any_clickable:
			detail_state = "Choose an upgrade"
			status_text = "Choose an upgrade"
	view["mode"] = "grid"
	view["tiles"] = tiles
	view["list_key"] = "%s|upgrade|%s" % [str(view.get("context_key", "")), "|".join(tile_ids)]
	var primary_hint: String = "Upgrades this building in place"
	var primary_description: String = _upgrade_option_description(primary, primary_target_id, primary_name, 0.0)
	if not primary_description.is_empty():
		primary_hint = primary_description
	view["detail"] = {
		"title": "Upgrade: %s" % primary_name, "cost": primary_cost,
		"state": detail_state, "hint": primary_hint,
	}
	view["status"] = {
		"icon_key": &"action.upgrade",
		"progress": _host._upgrade_progress if _host._upgrade_upgrading else -1.0,
		"text": SkirmishHudFormat.first_line(status_text, 36), "tooltip": status_text,
		"emphasis": _host._upgrade_upgrading,
	}
	return view

func _build_upgrade_tile(option: Dictionary, tile_id: String, entity_id: int) -> Dictionary:
	var target_name: String = str(option.get("name", "Upgrade")).strip_edges()
	if target_name.is_empty():
		target_name = "Upgrade"
	var option_id: StringName = option.get("option_id", &"") as StringName
	var target_id: StringName = option.get("target_id", &"") as StringName
	if target_id == &"":
		target_id = _host._building_id_for_display_name(target_name)
	var cost: Dictionary = (option.get("cost", {}) as Dictionary).duplicate(true)
	var time_seconds: float = float(option.get("time", 0.0))
	var state: String = "normal"
	var dim: bool = false
	var disabled: bool = false
	var progress: float = -1.0
	var badge: String = ""
	var state_text: String = ""
	if _host._upgrade_upgrading and _host._is_active_upgrade_option(option):
		state = "active"
		disabled = true
		progress = _host._upgrade_progress
		badge = "%d%%" % int(round(_host._upgrade_progress * 100.0))
		state_text = "Upgrading — %s" % SkirmishHudFormat.format_progress_caption(_host._upgrade_progress)
	elif _host._upgrade_upgrading:
		dim = true
		state_text = "Upgrade in progress"
	else:
		if not bool(option.get("available", true)):
			var reason_code: StringName = option.get("reason", &"") as StringName
			var reason_text: String = str(option.get("reason_text", "")).strip_edges()
			if not (reason_code == &"not_enough_resources" and _host._can_afford(cost)):
				dim = true
				state_text = _host._upgrade_reason_text(reason_code, reason_text).trim_suffix(".")
				if state_text.is_empty():
					state_text = "Unavailable"
		if state_text.is_empty():
			if not _host._can_afford(cost):
				dim = true
				state_text = _host._not_enough_text(cost)
			else:
				state_text = "Click to upgrade"
	var description: String = _upgrade_option_description(option, target_id, target_name, time_seconds)
	var icon_key: StringName = _host._upgrade_icon_key(target_id, target_name)
	var tile_hint: String = str(option.get("hint", "")).strip_edges()
	if tile_hint.is_empty() and _upgrade_is_wide_gate_pair(option, target_id):
		tile_hint = "Uses this wall + adjacent wall (%d segments)" % int(option.get("width_segments", 2))
	return {
		"id": tile_id, "action": &"upgrade", "icon_key": icon_key, "name": target_name,
		"building_id": target_id, "target_id": target_id, "option_id": option_id, "time": time_seconds,
		"meta": {
			"building_id": target_id, "building_entity_id": entity_id,
			"target_id": target_id, "option_id": option_id, "upgrade_tile_id": tile_id,
		},
		"cost": cost, "state": state, "dim": dim, "disabled": disabled, "progress": progress,
		"badge": badge,
		"tooltip": SkirmishHudFormat.format_tile_tooltip(
			"Upgrade to %s" % target_name, cost, description, state_text
		),
		"state_text": state_text, "hint": tile_hint,
	}


## True when [param option] upgrades a wall into a multi-segment (2-wall wide)
## gate pair, based on world metadata or the target definition's gate footprint.
func _upgrade_is_wide_gate_pair(option: Dictionary, target_id: StringName) -> bool:
	if bool(option.get("consumes_pair", false)) or bool(option.get("consumes_adjacent_wall", false)):
		return true
	if int(option.get("width_segments", 0)) >= 2:
		return true
	if target_id == &"":
		return false
	var target_def: Variant = _host._lookup_definition(&"get_building_definition", target_id)
	if target_def == null:
		return false
	if not bool(_host._def_get(target_def, "is_gate", false)):
		return false
	var footprint: Variant = _host._def_get(target_def, "footprint", Vector2.ZERO)
	return footprint is Vector2 and absf((footprint as Vector2).x) >= 4.0


## Tooltip description for an upgrade option: world-supplied description/hint
## first, then generated gate-pair wording, else default upgrade text.
func _upgrade_option_description(
	option: Dictionary, target_id: StringName, _target_name: String, time_seconds: float
) -> String:
	var custom: String = str(option.get("description", "")).strip_edges()
	if custom.is_empty():
		custom = str(option.get("hint", "")).strip_edges()
	if not custom.is_empty():
		return custom
	if _upgrade_is_wide_gate_pair(option, target_id):
		var target_def: Variant = _host._lookup_definition(&"get_building_definition", target_id)
		var width_text: String = ""
		if target_def != null:
			var footprint: Variant = _host._def_get(target_def, "footprint", Vector2.ZERO)
			if footprint is Vector2 and (footprint as Vector2).x > 0.0:
				width_text = "%.1f m wide, " % (footprint as Vector2).x
		return "Consumes this interior wall and its adjacent wall into one gate (%s2 wall segments)." % width_text
	if time_seconds > 0.0:
		return "Upgrade this building in %ds." % int(ceilf(time_seconds))
	return "Upgrade this building."
