extends RefCounted
## Merged command-menu views for a multi-building selection (`kind: "buildings"`).
## Tabs are the union of features across selected constructed own buildings;
## train tiles emit one intent that applies to all matching buildings, research
## dedupes to one order, and every upgrade tile keeps a concrete owner entity id
## so pressing never broadcasts. Presentation only; reads host/world read-only.

const MULTI_RULES: GDScript = preload("res://scripts/presentation/skirmish/hud_multi_building_rules.gd")

var _host: Variant = null


func _init(host: Variant) -> void:
	_host = host


func _fill_multi_building_view(view: Dictionary) -> Dictionary:
	var state: Variant = _host._menu_state()
	var infos: Array[Dictionary] = state.multi_building_infos()
	var tabs: Array[Dictionary] = state.multi_building_tabs(infos)
	var ids: Array[StringName] = _host._tab_ids(tabs)
	var tab: StringName = _host._active_tab
	if not ids.has(tab) or (tab == &"controls" and not _host._controls_visible):
		tab = &"" if ids.is_empty() else ids[0]
	view["tabs"] = tabs
	view["active_tab"] = tab
	view["context_key"] = _host._context_key_for(&"building_multi")
	if tab == &"train":
		return _fill_multi_train_tab(view, infos)
	if tab == &"research":
		return _fill_multi_research_tab(view, infos)
	if tab == &"age":
		return _host._fill_age_tab(view, state.multi_age_host_info(infos))
	if tab == &"upgrade":
		return _fill_multi_upgrade_tab(view, infos)
	if tab == &"hero":
		return _host._fill_hero_recall_tab(view, state.multi_hero_host_info(infos))
	if tab == &"garrison":
		return _host._fill_garrison_tab(view, state.multi_garrison_host_info(infos))
	if tab == &"controls":
		return _host._fill_controls_view(view)
	return _fill_multi_building_card(view, infos)


func _fill_multi_building_card(view: Dictionary, infos: Array[Dictionary]) -> Dictionary:
	var ctx: Dictionary = _host._selection_ctx
	var raw_status: String = str(ctx.get("status", _host._selection_status))
	var lines: Array[String] = _host._card_body_lines(raw_status, str(ctx.get("title", _host._selection_title)))
	var rows: Array[Dictionary] = []
	for index: int in range(lines.size()):
		rows.append({
			"id": "info:%d" % index, "action": &"", "icon_key": &"action.build",
			"text": lines[index], "tooltip": lines[index], "key_text": "",
			"state": "normal", "dim": false, "disabled": false,
		})
	view["mode"] = "list"
	view["tiles"] = rows
	view["list_key"] = "%s|mbcard|%d|%s" % [
		str(view.get("context_key", "")), infos.size(), "|".join(lines),
	]
	view["detail"] = {}
	view["status"] = {"icon_key": &"", "progress": -1.0, "text": "", "tooltip": raw_status}
	return view


func _multi_building_queue(entity_id: int) -> Array:
	var raw: Variant = _host._world_call(&"get_production_queue_entries", [entity_id])
	if not (raw is Array):
		raw = _host._world_call(&"get_production_queue", [entity_id])
	return raw as Array if raw is Array else []


func _multi_building_progress(entity_id: int) -> float:
	var raw: Variant = _host._world_call(&"get_production_progress", [entity_id])
	if raw is float or raw is int:
		return clampf(float(raw), 0.0, 1.0)
	return 0.0


# --- Merged Train tab ---------------------------------------------------------

func _fill_multi_train_tab(view: Dictionary, infos: Array[Dictionary]) -> Dictionary:
	var state: Variant = _host._menu_state()
	var train_ids: Array[StringName] = state.multi_train_unit_ids(infos)
	var queue_limit: int = SkirmishProductionService.MAX_QUEUE_LENGTH
	var owner_entries: Array[Dictionary] = []
	var queues_by_id: Dictionary = {}
	var owner_name_by_id: Dictionary = {}
	for info: Dictionary in infos:
		var info_id: int = int(info.get("entity_id", 0))
		var bid: StringName = StringName(str(info.get("building_id", &"")))
		var definition: Variant = _host._lookup_definition(&"get_building_definition", bid)
		owner_entries.append({
			"entity_id": info_id,
			"constructed": bool(info.get("constructed", false)),
			"unit_ids": state.multi_ownable_train_ids(definition),
		})
		owner_name_by_id[info_id] = str(info.get("display_name", String(bid)))
		if info_id > 0:
			queues_by_id[info_id] = {
				"entity_id": info_id,
				"queue": _multi_building_queue(info_id),
				"progress": _multi_building_progress(info_id),
			}
	var tiles: Array[Dictionary] = []
	var list_parts: Array[String] = []
	for unit_id: StringName in train_ids:
		var owners: Array[int] = MULTI_RULES.train_owner_entity_ids(unit_id, owner_entries)
		if owners.is_empty():
			continue
		var owner_queues: Array = []
		var owner_names: Array[String] = []
		for owner_id: int in owners:
			if queues_by_id.has(owner_id):
				owner_queues.append(queues_by_id[owner_id])
			owner_names.append(str(owner_name_by_id.get(owner_id, "Building")))
		var summary: Dictionary = MULTI_RULES.summarize_train_queues(unit_id, owner_queues, queue_limit)
		var any_room: bool = bool(summary.get("any_room", false))
		var active_entity_id: int = int(summary.get("active_entity_id", 0))
		var active_progress: float = float(summary.get("active_progress", 0.0))
		var queued_count: int = int(summary.get("queued_count", 0))
		var definition: Variant = _host._lookup_definition(&"get_unit_definition", unit_id)
		var unit_name: String = _host._unit_display_name(unit_id)
		var cost: Dictionary = _host._effective_unit_cost(unit_id, definition)
		var description: String = _host._definition_text(definition, "description")
		if not owner_names.is_empty():
			var owners_line: String = "Trains on: %s" % ", ".join(owner_names)
			description = "%s\n%s" % [description, owners_line] if not description.is_empty() else owners_line
		var pop_cost: int = int(definition.get("population_cost")) if definition != null else 1
		var block: String = ""
		if not _host._bool_world_call(&"is_unit_unlocked", [_host._local_player_id, unit_id], true):
			block = _host._unlock_block_text(unit_id)
		elif not _host._can_afford(cost):
			block = _host._not_enough_text(cost)
		elif _host._population_capped_for(pop_cost):
			block = "Population cap reached"
		elif not any_room:
			block = "Queue full"
		var is_active: bool = active_entity_id > 0
		var state_name: String = "normal"
		var dim: bool = false
		var disabled: bool = false
		var progress: float = -1.0
		var badge: String = ""
		var queue_block: String = block
		if is_active:
			state_name = "active"
			progress = active_progress
			badge = "%d%%" % int(round(active_progress * 100.0))
			disabled = not queue_block.is_empty()
			dim = false
			if queue_block.is_empty():
				block = "Training — %s · Click to queue another" % SkirmishHudFormat.format_progress_caption(active_progress)
			else:
				block = queue_block
		elif not block.is_empty():
			dim = true
		elif queued_count > 0:
			badge = "×%d" % queued_count
		var state_text: String = block if not block.is_empty() else "Click to train on all matching buildings"
		list_parts.append(String(unit_id))
		tiles.append({
			"id": String(unit_id), "action": &"train", "icon_key": unit_id, "name": unit_name,
			"meta": {
				"unit_id": unit_id,
				"building_entity_ids": owners.duplicate(),
			},
			"cost": cost, "state": state_name, "dim": dim, "disabled": disabled,
			"progress": progress, "badge": badge,
			"tooltip": SkirmishHudFormat.format_tile_tooltip(unit_name, cost, description, state_text),
			"state_text": state_text,
			"hint": "Trains on %d matching building(s)" % owners.size(),
		})
	var selected_count: int = infos.size()
	view["mode"] = "grid"
	view["tiles"] = tiles
	view["list_key"] = "%s|mtrain|%s|%s" % [
		str(view.get("context_key", "")), ",".join(list_parts), str(queues_by_id),
	]
	view["detail"] = {
		"title": "Train", "cost": {},
		"state": "Selected buildings: %d · %d trainable unit(s)" % [selected_count, tiles.size()],
		"hint": "Selected buildings: %d · Trains on all matching buildings" % selected_count,
	}
	var hint_text: String = "Selected buildings: %d · Trains on all matching buildings" % selected_count
	var active_progress_shown: float = -1.0
	for tile: Dictionary in tiles:
		if String(tile.get("state", "")) == "active":
			active_progress_shown = float(tile.get("progress", -1.0))
			break
	view["status"] = {
		"icon_key": &"action.train", "progress": active_progress_shown,
		"text": hint_text, "tooltip": hint_text, "emphasis": false,
	}
	return view


# --- Merged Research tab ------------------------------------------------------

func _fill_multi_research_tab(view: Dictionary, infos: Array[Dictionary]) -> Dictionary:
	var state: Variant = _host._menu_state()
	var tech_ids: Array[StringName] = state.multi_tech_ids(infos)
	var tiles: Array[Dictionary] = []
	var list_parts: Array[String] = []
	var active_tech_id: StringName = &""
	for tech_id: StringName in tech_ids:
		if tech_id == &"":
			continue
		var entry: Dictionary = _host._find_research_entry(tech_id)
		if entry.is_empty():
			entry = _host._synthesize_research_entry(tech_id)
		if entry.is_empty():
			continue
		var display_name: String = str(entry.get("display_name", String(tech_id))).strip_edges()
		var description: String = str(entry.get("description", "")).strip_edges()
		var raw_cost: Variant = entry.get("cost", {})
		var cost: Dictionary = raw_cost as Dictionary if raw_cost is Dictionary else {}
		var status: StringName = StringName(str(entry.get("status", &"locked")))
		var status_text: String = str(entry.get("status_text", "")).strip_edges()
		var is_active: bool = status == &"active" or tech_id == _host._research_active_id
		var tile_state: String = "normal"
		var dim: bool = false
		var disabled: bool = false
		var progress: float = -1.0
		var badge: String = ""
		var state_text: String = ""
		if status == &"researched":
			tile_state = "researched"
			disabled = true
			badge = "✓"
			state_text = "Researched"
		elif is_active:
			tile_state = "active"
			disabled = true
			active_tech_id = tech_id
			progress = _host._research_active_progress
			var caption: String = SkirmishHudFormat.format_progress_caption(
				_host._research_active_progress, _host._research_active_remaining
			)
			badge = "%d%%" % int(round(_host._research_active_progress * 100.0))
			state_text = "Researching — %s" % caption
		elif status == &"available" and _host._can_afford(cost):
			state_text = "Click to research — one order"
		else:
			dim = true
			if status == &"available":
				state_text = _host._not_enough_text(cost)
			elif not status_text.is_empty():
				state_text = status_text.trim_suffix(".")
			else:
				state_text = "Locked"
		var host_id: StringName = StringName(str(entry.get("host_building_id", &"")))
		if host_id != &"":
			description = "%s\nHost: %s" % [description, _host._building_display_name(host_id)] if not description.is_empty() else "Host: %s" % _host._building_display_name(host_id)
		list_parts.append(String(tech_id))
		tiles.append({
			"id": String(tech_id), "action": &"research", "icon_key": tech_id, "name": display_name,
			"meta": {"tech_id": tech_id},
			"cost": cost, "state": tile_state, "dim": dim, "disabled": disabled,
			"progress": progress, "badge": badge,
			"tooltip": SkirmishHudFormat.format_tile_tooltip(display_name, cost, description, state_text),
			"state_text": state_text, "hint": "One research order",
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
	view["list_key"] = "%s|mresearch|%s" % [str(view.get("context_key", "")), ",".join(list_parts)]
	view["detail"] = {
		"title": "Research", "cost": {},
		"state": "Selected buildings: %d · %d technique(s)" % [infos.size(), tiles.size()],
		"hint": "One research order — starts at the hosting building",
	}
	if active_tech_id != &"":
		var active_name: String = _host._research_active_name
		if active_name.is_empty():
			active_name = str((_host._find_research_entry(active_tech_id) as Dictionary).get("display_name", String(active_tech_id)))
		var caption: String = SkirmishHudFormat.format_progress_caption(
			_host._research_active_progress, _host._research_active_remaining
		)
		view["status"] = {
			"icon_key": active_tech_id, "progress": _host._research_active_progress,
			"text": "Researching %s" % caption,
			"tooltip": "Researching %s — %s" % [active_name, caption], "emphasis": true,
		}
	else:
		view["status"] = {
			"icon_key": &"action.research", "progress": -1.0,
			"text": "One research order — click a technique" if not tiles.is_empty() else "No research here",
			"tooltip": "Merged technologies hosted by the selected buildings; one order per click.",
		}
	return view


# --- Merged Upgrade tab -------------------------------------------------------

func _fill_multi_upgrade_tab(view: Dictionary, infos: Array[Dictionary]) -> Dictionary:
	var state: Variant = _host._menu_state()
	var entries: Array[Dictionary] = state.multi_upgrade_entries(infos)
	_host._upgrade_tile_options.clear()
	if entries.is_empty():
		return _fill_multi_building_card(view, infos)
	var tiles: Array[Dictionary] = []
	var tile_ids: Array[String] = []
	var used_ids: Array[String] = []
	var primary_state_text: String = ""
	var active_state_text: String = ""
	var any_clickable: bool = false
	var any_upgrading: bool = false
	var active_progress: float = -1.0
	for index: int in range(entries.size()):
		var option: Dictionary = entries[index].duplicate(true)
		var tile_id: String = "upgrade"
		if index > 0:
			tile_id = _host._upgrade_option_tile_id(option, index, used_ids)
		used_ids.append(tile_id)
		_host._upgrade_tile_options[tile_id] = option
		var tile: Dictionary = _build_multi_upgrade_tile(option, tile_id)
		if index == 0:
			primary_state_text = str(tile.get("state_text", ""))
		if String(tile.get("state", "")) == "active":
			any_upgrading = true
			active_state_text = str(tile.get("state_text", ""))
			active_progress = float(tile.get("progress", -1.0))
		if not bool(tile.get("dim", false)) and not bool(tile.get("disabled", false)):
			any_clickable = true
		tile_ids.append(tile_id)
		tiles.append(tile)
	var cancel_added: Dictionary = {}
	for option: Dictionary in entries:
		var owner_id: int = int(option.get("building_entity_id", 0))
		if owner_id <= 0 or cancel_added.has(owner_id):
			continue
		if not bool(option.get("owner_upgrading", false)):
			continue
		if not _host._has_world_method(&"get_upgrade_cancel_preview"):
			continue
		var cancel_raw: Variant = _host._world_call(
			&"get_upgrade_cancel_preview", [_host._local_player_id, owner_id]
		)
		if not (cancel_raw is Dictionary) or not bool((cancel_raw as Dictionary).get("ok", false)):
			continue
		cancel_added[owner_id] = true
		var cancel_preview: Dictionary = cancel_raw as Dictionary
		var raw_refund: Variant = cancel_preview.get("cost", {})
		var refund: Dictionary = _host._normalize_cost_entries(raw_refund as Dictionary) if raw_refund is Dictionary else {}
		var refund_text: String = SkirmishHudFormat.format_cost(refund)
		var target_label: String = str(cancel_preview.get("target_name", "upgrade")).strip_edges()
		if target_label.is_empty():
			target_label = "upgrade"
		var owner_label: String = str(option.get("owner_building_name", "Building"))
		var cancel_tile_id: String = "cancel_upgrade:%d" % owner_id
		tile_ids.append(cancel_tile_id)
		tiles.append({
			"id": cancel_tile_id, "action": &"cancel_upgrade", "icon_key": &"action.close",
			"name": "Cancel Upgrade (%s)" % owner_label,
			"meta": {"building_entity_id": owner_id},
			"cost": {}, "state": "normal", "dim": false, "disabled": false,
			"tooltip": "Cancel upgrade to %s on %s — refund %s." % [target_label, owner_label, refund_text],
			"state_text": "Refund %s" % refund_text, "hint": "",
		})
	var primary: Dictionary = entries[0]
	var primary_name: String = str(primary.get("name", "Upgrade"))
	var primary_cost: Dictionary = primary.get("cost", {}) as Dictionary if primary.get("cost", {}) is Dictionary else {}
	var primary_owner: String = str(primary.get("owner_building_name", "Building"))
	var detail_state: String = primary_state_text
	var status_text: String = primary_state_text
	if tiles.size() > 1:
		if any_upgrading:
			if not active_state_text.is_empty():
				detail_state = active_state_text
				status_text = active_state_text
		elif any_clickable:
			detail_state = "Choose an upgrade on its building"
			status_text = "Choose an upgrade on its building"
	view["mode"] = "grid"
	view["tiles"] = tiles
	view["list_key"] = "%s|mupgrade|%s" % [str(view.get("context_key", "")), "|".join(tile_ids)]
	view["detail"] = {
		"title": "Upgrade: %s" % primary_name, "cost": primary_cost,
		"state": detail_state,
		"hint": "Applies to: %s · Each tile upgrades one building" % primary_owner,
	}
	view["status"] = {
		"icon_key": &"action.upgrade",
		"progress": active_progress if any_upgrading else -1.0,
		"text": SkirmishHudFormat.first_line(status_text, 36), "tooltip": status_text,
		"emphasis": any_upgrading,
	}
	return view


func _build_multi_upgrade_tile(option: Dictionary, tile_id: String) -> Dictionary:
	var target_name: String = str(option.get("name", "Upgrade")).strip_edges()
	if target_name.is_empty():
		target_name = "Upgrade"
	var option_id: StringName = StringName(str(option.get("option_id", &"")))
	var target_id: StringName = StringName(str(option.get("target_id", &"")))
	if target_id == &"":
		target_id = _host._building_id_for_display_name(target_name)
	var owner_id: int = int(option.get("building_entity_id", 0))
	var owner_name: String = str(option.get("owner_building_name", "Building")).strip_edges()
	if owner_name.is_empty():
		owner_name = "Building"
	var owner_upgrading: bool = bool(option.get("owner_upgrading", false))
	var owner_target: StringName = StringName(str(option.get("owner_active_target_id", &"")))
	var owner_progress: float = clampf(float(option.get("owner_upgrade_progress", 0.0)), 0.0, 1.0)
	var cost: Dictionary = (option.get("cost", {}) as Dictionary).duplicate(true) if option.get("cost", {}) is Dictionary else {}
	var time_seconds: float = float(option.get("time", 0.0))
	var tile_state: String = "normal"
	var dim: bool = false
	var disabled: bool = false
	var progress: float = -1.0
	var badge: String = ""
	var state_text: String = ""
	if owner_upgrading and owner_target != &"" and target_id == owner_target:
		tile_state = "active"
		disabled = true
		progress = owner_progress
		badge = "%d%%" % int(round(owner_progress * 100.0))
		state_text = "Upgrading — %s" % SkirmishHudFormat.format_progress_caption(owner_progress)
	elif owner_upgrading:
		dim = true
		state_text = "Upgrade in progress"
	else:
		if not bool(option.get("available", true)):
			var reason_code: StringName = StringName(str(option.get("reason", &"")))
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
				state_text = "Click to upgrade %s" % owner_name
	var base_description: String = _host._menu_building_view()._upgrade_option_description(
		option, target_id, target_name, time_seconds
	)
	var description: String = "Applies to: %s" % owner_name
	if not base_description.is_empty():
		description = "%s\n%s" % [description, base_description]
	var icon_key: StringName = _host._upgrade_icon_key(target_id, target_name)
	var tile_hint: String = str(option.get("hint", "")).strip_edges()
	if tile_hint.is_empty():
		tile_hint = "Upgrades %s" % owner_name
	var tooltip_state: String = "On %s: %s" % [owner_name, state_text]
	return {
		"id": tile_id, "action": &"upgrade", "icon_key": icon_key, "name": target_name,
		"building_id": target_id, "target_id": target_id, "option_id": option_id, "time": time_seconds,
		"meta": {
			"building_id": target_id, "building_entity_id": owner_id,
			"target_id": target_id, "option_id": option_id, "upgrade_tile_id": tile_id,
			"owner_building_name": owner_name,
		},
		"cost": cost, "state": tile_state, "dim": dim, "disabled": disabled,
		"progress": progress, "badge": badge,
		"tooltip": SkirmishHudFormat.format_tile_tooltip(
			"Upgrade to %s" % target_name, cost, description, tooltip_state
		),
		"state_text": state_text, "hint": tile_hint,
	}
