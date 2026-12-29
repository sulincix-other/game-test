extends RefCounted
## Command-menu state fingerprints, world probes, context resolution and shared
## tab/header builders. Presentation only; reads host HUD state and world
## read-only queries through the bound SkirmishHud instance.

const MULTI_RULES: GDScript = preload("res://scripts/presentation/skirmish/hud_multi_building_rules.gd")

var _host: Variant = null


func _init(host: Variant) -> void:
	_host = host


func refresh_command_menu() -> void:
	if not _host.is_node_ready() or not is_instance_valid(_host._command_menu):
		return
	if _host._menu_batch_depth > 0:
		_host._menu_batch_dirty = true
		return
	var context: StringName = _host._resolve_context()
	if context == &"hidden":
		# Hidden-context view is constant; skip the full state/world signature
		# string build on every refresh while nothing is selected.
		if _host._command_menu.visible:
			_host._command_menu.visible = false
		if _host._menu_has_applied and _host._menu_applied_signature == "hidden":
			return
		_host._menu_has_applied = true
		_host._menu_applied_signature = "hidden"
		_host._command_menu.set_view({
			"visible": false,
			"context": &"hidden",
			"context_key": _host._context_key_for(&"hidden"),
			"mode": "grid",
			"header": {
				"icon_key": &"", "kicker": "", "name": "", "hp_text": "",
				"show_hp": false, "status": "", "show_focus": false,
			},
			"tabs": [],
			"active_tab": &"",
			"tiles": [],
			"list_key": "",
			"detail": {},
			"status": {},
		})
		return
	var signature: String = _host._menu_input_signature(context)
	if _host._menu_has_applied and signature == _host._menu_applied_signature:
		return
	var view: Dictionary = _host._build_menu_view(context)
	_host._menu_has_applied = true
	_host._menu_applied_signature = signature
	_host._command_menu.visible = bool(view.get("visible", false)) and not bool(_host._hero_mode_hud_active)
	_host._command_menu.set_view(view)


func menu_state_signature() -> String:
	var stance_supported: bool = bool(_host._selection_ctx.get("stance_supported", false))
	var parts: Array[String] = [
		"sel=%s|%s|%s|%s" % [
			str(_host._selection_present), _host._selection_title, _host._selection_health, _host._selection_status,
		],
		"ctx=%s" % str(_host._selection_ctx),
		"chips=%s|%d" % [str(_host._selection_chips), _host._selection_overflow],
		"toggles=%s|%s|%s|%s|%s|%s|%s|hero=%s" % [
			str(_host._controls_visible), str(_host._combat_log_open), String(_host._active_tab),
			String(_host._build_mode_id), str(_host._build_menu_available), str(_host._hud_visible),
			String(_host._current_formation), str(_host._hero_mode_hud_active),
		],
		"stance=%s|%s" % [
			_host.get_stance_cycle_key() if stance_supported else "",
			"%s:%s" % [AccessibilityPalette.team_glyph(1), str(AccessibilityPalette.team_color(1))],
		],
		"hints=%s~%s" % [_host._build_hint_text, _host._context_hint_text],
		"wallet=%d,%d,%d,%d|pop=%d,%d" % [
			_host._wood_value, _host._stone_value, _host._gold_value, _host._food_value,
			_host._population_used, _host._population_cap,
		],
		"train=%s|%s|%s|%.4f|%s" % [
			train_building_signature(), str(_host._train_ids), str(_host._train_queue),
			_host._train_progress, _host._train_queue_text,
		],
		"worker=%s|%s" % [str(_host._spec_options), str(_host._drill_options)],
		"age=%s|%s|%s|%s|%s|%s|%.4f|%.2f|%s|%s|%s|%s" % [
			String(_host._current_age_id), _host._current_age_name, String(_host._next_age_id),
			_host._next_age_name, str(_host._age_advancing), str(_host._age_can_advance),
			_host._age_progress, _host._age_remaining, _host._age_cost_text, str(_host._age_cost),
			_host._age_block_text, str(_host._age_advance_visible),
		],
		"research=%s|%s|%.4f|%.2f|%s" % [
			String(_host._research_active_id), _host._research_active_name, _host._research_active_progress,
			_host._research_active_remaining, str(_host._research_entries),
		],
		"upgrade=%s|%d|%s|%s|%.4f|%s|%s|%s|%s|%s" % [
			str(_host._upgrade_visible), _host._upgrade_entity_id, str(_host._upgrade_options),
			str(_host._upgrade_upgrading), _host._upgrade_progress, String(_host._upgrade_active_target_id),
			_host._upgrade_target_name, str(_host._upgrade_cost), _host._upgrade_reason, _host._upgrade_tooltip,
		],
		"log=%s|%s" % [str(_host._combat_log_entry_texts), str(_host._combat_log_entry_categories)],
		"local=%d" % _host._local_player_id,
	]
	return "\n".join(parts)


func train_building_signature() -> String:
	if _host._train_building == null:
		return "none"
	if not (_host._train_building is Object) or not is_instance_valid(_host._train_building as Object):
		return "freed"
	var building_object: Object = _host._train_building as Object
	var definition: Variant = (
		building_object.call("get_definition") if building_object.has_method("get_definition") else null
	)
	return "v:%d:%s:%s:%s" % [
		building_object.get_instance_id(),
		str(_host._def_get(definition, "building_id", "")),
		str(_host._def_get(definition, "display_name", "")),
		str(_host._is_object_alive(_host._train_building)),
	]


func hero_skills_probe_signature(entries: Array[Dictionary], mounted: bool) -> String:
	var parts: Array[String] = []
	for entry: Dictionary in entries:
		var keys: Array[String] = []
		var values: Dictionary = {}
		for raw_key: Variant in entry.keys():
			var key: String = str(raw_key)
			keys.append(key)
			values[key] = entry[raw_key]
		keys.sort()
		var fields: Array[String] = []
		for key: String in keys:
			var value: Variant = values[key]
			if key == "cooldown_remaining":
				fields.append("%s=%d" % [key, int(ceilf(maxf(float(value), 0.0)))])
			else:
				fields.append("%s=%s" % [key, str(value)])
		parts.append(",".join(fields))
	parts.append("mounted:1" if mounted else "mounted:0")
	return ";".join(parts)


## World-side reads that affect command-menu tiles but do not flow through a
## HUD setter (unlock gates, prerequisites, dynamic costs, cancel previews).
func menu_world_probe(context: StringName) -> String:
	if _host._world == null or not is_instance_valid(_host._world):
		return "world=0"
	var parts: Array[String] = []
	match context:
		&"worker":
			var ids: Array[StringName] = _host._resolve_buildable_ids()
			parts.append("ids=%s" % str(ids))
			for building_id: StringName in ids:
				var unlocked: bool = _host._bool_world_call(&"is_building_unlocked", [1, building_id], true)
				var gate: Variant = _host._world_call(&"can_build_building", [1, building_id, true])
				parts.append("%s:%s:%s:%s" % [
					String(building_id), str(unlocked), str(gate), _host._building_role_summary(building_id),
				])
				var gate_reason: String = str((gate as Dictionary).get("reason", &"")) if gate is Dictionary else ""
				if not unlocked or gate_reason == "age_locked" or gate_reason == "nation_locked":
					parts.append(str(_host._world_call(&"get_unlocking_age_definition", [building_id])))
			if not _host._has_world_method(&"can_build_building"):
				parts.append("fallback=%s" % world_owned_buildings_digest([1]))
			for option: Dictionary in _host._drill_options:
				var unit_id: StringName = StringName(str(option.get("unit_id", &"")))
				if unit_id == &"":
					continue
				var unit_unlocked: bool = _host._bool_world_call(&"is_unit_unlocked", [1, unit_id], true)
				parts.append("d:%s:%s" % [String(unit_id), str(unit_unlocked)])
				if not unit_unlocked:
					parts.append(str(_host._world_call(&"get_unlocking_age_definition", [unit_id])))
			if (
				_host._has_world_method(&"get_repair_info")
				and bool(_host._selection_ctx.get("has_own_worker", false))
			):
				for repair_entity_id: int in _host._definition_glue().owned_constructed_building_ids():
					parts.append("r%d:%s" % [
						repair_entity_id,
						str(_host._world_call(&"get_repair_info", [repair_entity_id, _host._local_player_id])),
					])
			if _host._has_world_method(&"get_demolishable_building_ids"):
				parts.append("demolish=%s|%s" % [
					str(_host._world_call(&"has_demolishable_buildings", [])),
					str(_host._world_call(&"get_demolish_summary", [_host._local_player_id])),
				])
			if _host._build_mode_id != &"":
				parts.append("bm=%s|%s" % [
					_host._building_display_name(_host._build_mode_id), str(_host.get_building_cost(_host._build_mode_id)),
				])
		&"building":
			var info: Dictionary = _host._selected_building_info()
			var building_id: StringName = StringName(str(info.get("building_id", &"")))
			var entity_id: int = int(info.get("entity_id", 0))
			parts.append("info=%s" % str(info))
			parts.append("tabs=%s" % str(_host._building_tabs(info)))
			parts.append("techs=%s" % str(_host._host_building_tech_ids(building_id)))
			if building_id == &"building.town_center" and _host._hero_recall_supported():
				parts.append("recall=%s" % str(_host._hero_recall_snapshot()))
			if GarrisonCatalog.is_host(building_id) and entity_id > 0:
				parts.append("garrison=%s|%s|%s" % [
					str(_host._garrison_state_for_host(entity_id, building_id)),
					str(_host._garrison_occupant_rows(entity_id)),
					KeyBindingService.get_primary_key_label(&"garrison_alarm"),
				])
			for unit_id: StringName in _host._train_ids:
				var unit_unlocked: bool = _host._bool_world_call(&"is_unit_unlocked", [_host._local_player_id, unit_id], true)
				var definition: Variant = _host._lookup_definition(&"get_unit_definition", unit_id)
				parts.append("t:%s:%s:%s" % [
					String(unit_id), str(unit_unlocked), str(_host._effective_unit_cost(unit_id, definition)),
				])
				if not unit_unlocked:
					parts.append(str(_host._world_call(&"get_unlocking_age_definition", [unit_id])))
			if not _host._train_queue.is_empty() and entity_id > 0:
				parts.append("pcancel=%s" % str(_host._world_call(&"get_production_cancel_preview", [entity_id, -1])))
			var research_active_tech: StringName = _host._research_active_id
			if research_active_tech == &"":
				for entry: Dictionary in _host._research_entries:
					if StringName(str(entry.get("status", &""))) == &"active":
						research_active_tech = StringName(str(entry.get("tech_id", &"")))
						break
			if research_active_tech != &"":
				parts.append("rcancel=%s" % str(_host._world_call(
					&"get_research_cancel_preview", [_host._local_player_id, research_active_tech]
				)))
			if _host._world_has_upgrade_options() and entity_id > 0:
				parts.append("uopts=%s" % str(_host._world_call(&"get_upgrade_options", [entity_id, 1])))
				if _host._upgrade_upgrading:
					parts.append("ucancel=%s" % str(_host._world_call(
						&"get_upgrade_cancel_preview", [_host._local_player_id, entity_id]
					)))
		&"building_multi":
			var infos: Array[Dictionary] = multi_building_infos()
			parts.append("ids=%s" % str(_host._selection_ctx.get("building_ids", [])))
			for info: Dictionary in infos:
				var info_id: int = int(info.get("entity_id", 0))
				var info_bid: StringName = StringName(str(info.get("building_id", &"")))
				parts.append("b:%d:%s:%s:%s:%s:%.4f" % [
					info_id, String(info_bid), str(bool(info.get("constructed", false))),
					str(bool(info.get("upgrading", false))),
					String(StringName(str(info.get("active_target_id", &"")))),
					float(info.get("upgrade_progress", 0.0)),
				])
				var queue_raw: Variant = _host._world_call(&"get_production_queue_entries", [info_id])
				var queue_entries: Array = queue_raw as Array if queue_raw is Array else []
				parts.append("q:%d:%s|%s" % [
					info_id, str(queue_entries),
					str(_host._world_call(&"get_production_progress", [info_id])),
				])
				if not queue_entries.is_empty():
					parts.append("pcancel=%s" % str(_host._world_call(
						&"get_production_cancel_preview", [info_id, -1]
					)))
				if _host._world_has_upgrade_options() and info_id > 0:
					parts.append("uopts:%d:%s" % [
						info_id, str(_host._world_call(&"get_upgrade_options", [info_id, _host._local_player_id])),
					])
				if bool(info.get("upgrading", false)):
					parts.append("ucancel=%s" % str(_host._world_call(
						&"get_upgrade_cancel_preview", [_host._local_player_id, info_id]
					)))
				parts.append("techs:%s" % str(_host._host_building_tech_ids(info_bid)))
			for unit_id: StringName in multi_train_unit_ids(infos):
				var unit_unlocked: bool = _host._bool_world_call(
					&"is_unit_unlocked", [_host._local_player_id, unit_id], true
				)
				var unit_definition: Variant = _host._lookup_definition(&"get_unit_definition", unit_id)
				parts.append("t:%s:%s:%s" % [
					String(unit_id), str(unit_unlocked),
					str(_host._effective_unit_cost(unit_id, unit_definition)),
				])
				if not unit_unlocked:
					parts.append(str(_host._world_call(&"get_unlocking_age_definition", [unit_id])))
			parts.append("tabs=%s" % str(multi_building_tabs(infos)))
			var age_host: Dictionary = multi_age_host_info(infos)
			if not age_host.is_empty():
				parts.append("agehost=%d" % int(age_host.get("entity_id", 0)))
			var hero_host: Dictionary = multi_hero_host_info(infos)
			if not hero_host.is_empty() and _host._hero_recall_supported():
				parts.append("recall=%s" % str(_host._hero_recall_snapshot()))
			var garrison_host: Dictionary = multi_garrison_host_info(infos)
			if not garrison_host.is_empty():
				var host_entity_id: int = int(garrison_host.get("entity_id", 0))
				parts.append("garrison=%s|%s|%s" % [
					str(_host._garrison_state_for_host(host_entity_id, StringName(str(garrison_host.get("building_id", &""))))),
					str(_host._garrison_occupant_rows(host_entity_id)),
					KeyBindingService.get_primary_key_label(&"garrison_alarm"),
				])
			var research_active_tech: StringName = _host._research_active_id
			if research_active_tech == &"":
				for entry: Dictionary in _host._research_entries:
					if StringName(str(entry.get("status", &""))) == &"active":
						research_active_tech = StringName(str(entry.get("tech_id", &"")))
						break
			if research_active_tech != &"":
				parts.append("rcancel=%s" % str(_host._world_call(
					&"get_research_cancel_preview", [_host._local_player_id, research_active_tech]
				)))
		&"hero":
			var hero_entries: Array[Dictionary] = _host._hero_skill_entries()
			var hero_mounted: bool = _host._hero_mounted()
			parts.append("skills=%s|%d" % [
				hero_skills_probe_signature(hero_entries, hero_mounted),
				_host._selection_hero_entity_id(),
			])
		&"card":
			var ctx: Dictionary = _host._selection_ctx
			if str(ctx.get("kind", "")) == "unit" and str(ctx.get("owner", "")) == "own":
				var selected_entity_id: int = int(ctx.get("entity_id", 0))
				var ship_state: Dictionary = _host._definition_glue().ship_transport_state(selected_entity_id)
				if bool(ship_state.get("available", false)):
					parts.append("ship=%d|%d|%s" % [
						int(ship_state.get("capacity", 0)),
						int(ship_state.get("passengers", 0)),
						str(ship_state.get("manifest", "")),
					])
		&"building_progress":
			var progress_ctx: Dictionary = _host._selection_ctx
			var cancel_entity_id: int = int(progress_ctx.get("building_entity_id", 0))
			if (
				cancel_entity_id > 0 and str(progress_ctx.get("owner", "")) == "own"
				and _host._has_world_method(&"get_construction_refund")
				and _host._has_world_method(&"can_cancel_construction")
			):
				parts.append("crefund=%s|%s" % [
					str(_host._world_call(&"get_construction_refund", [cancel_entity_id])),
					str(_host._world_call(&"can_cancel_construction", [_host._local_player_id, cancel_entity_id])),
				])
		_:
			pass
	return "probe:" + "|".join(parts)


func world_owned_buildings_digest(args: Array) -> String:
	var raw: Variant = _host._world_call(&"get_buildings", args)
	if not (raw is Array):
		return ""
	var parts: Array[String] = []
	for raw_building: Variant in raw as Array:
		if raw_building == null or not (raw_building is Object) or not is_instance_valid(raw_building as Object):
			continue
		var building_object: Object = raw_building as Object
		var constructed: String = ""
		if building_object.has_method("is_constructed"):
			constructed = "1" if bool(building_object.call("is_constructed")) else "0"
		var alive: String = ""
		if building_object.has_method("is_alive"):
			alive = "1" if bool(building_object.call("is_alive")) else "0"
		var definition: Variant = (
			building_object.call("get_definition") if building_object.has_method("get_definition") else null
		)
		var building_id: String = str(_host._def_get(definition, "building_id", ""))
		parts.append("%d:%s:%s:%s" % [int(building_object.get("entity_id")), building_id, constructed, alive])
	return ",".join(parts)


func menu_input_signature(context: StringName) -> String:
	return "%s\n%s\n%s" % [
		String(context), _host._context_key_for(context),
		menu_state_signature() + "\n" + menu_world_probe(context),
	]


func resolve_context() -> StringName:
	if _host._combat_log_open:
		return &"log"
	if not _host._selection_present:
		return &"controls" if _host._controls_visible else &"hidden"
	var ctx: Dictionary = _host._selection_ctx
	var has_own_worker: bool = bool(ctx.get("has_own_worker", false))
	if not ctx.has("has_own_worker") and _host._build_menu_available:
		has_own_worker = _host._selection_ctx.is_empty()
	if has_own_worker:
		return &"worker"
	var kind: String = str(ctx.get("kind", ""))
	var owner: String = str(ctx.get("owner", ""))
	if kind == "buildings":
		return &"building_multi"
	if kind == "building" or (kind.is_empty() and not _host._train_ids.is_empty()):
		if owner == "own" or (owner.is_empty() and ctx.is_empty()):
			var constructed: bool = bool(ctx.get("constructed", true))
			if not constructed:
				return &"building_progress"
			return &"building"
		return &"card"
	if kind == "multi":
		return &"multi"
	if _host._is_own_hero_selected() and not _host._hero_skill_entries().is_empty():
		return &"hero"
	if not ctx.is_empty():
		return &"card"
	if _host._build_menu_available:
		return &"worker"
	if not _host._train_ids.is_empty():
		return &"building"
	return &"card"


func context_key_for(context: StringName) -> String:
	var base: String = str(_host._selection_ctx.get("context_key", ""))
	if base.is_empty():
		base = "%s|%s|%s" % [String(context), _host._selection_title, String(_host._active_tab)]
	return "%s|%s" % [String(context), base]


func selected_building_info() -> Dictionary:
	var ctx: Dictionary = _host._selection_ctx
	var info: Dictionary = {
		"building_id": StringName(str(ctx.get("building_id", &""))),
		"entity_id": int(ctx.get("building_entity_id", 0)),
		"constructed": bool(ctx.get("constructed", true)),
		"name": str(ctx.get("title", _host._selection_title)),
	}
	if info["building_id"] == &"" and _host._train_building != null and _host._is_object_alive(_host._train_building):
		var definition: Variant = _host._train_building.call("get_definition")
		if definition != null:
			info["building_id"] = StringName(str(_host._def_get(definition, "building_id", &"")))
			var parsed_name: String = str(_host._def_get(definition, "display_name", "")).strip_edges()
			if not parsed_name.is_empty():
				info["name"] = parsed_name
		if info["entity_id"] == 0 and _host._train_building is Object:
			var raw_id: Variant = _host._train_building.get("entity_id")
			if raw_id is int or raw_id is float:
				info["entity_id"] = int(raw_id)
	return info


func compact_garrison_header_status(status: String) -> String:
	for raw_line: String in status.split("\n"):
		var line: String = raw_line.strip_edges()
		var marker_at: int = line.find("Garrison ")
		if marker_at < 0:
			continue
		var compact: String = line.substr(marker_at)
		var calm_at: int = compact.find(" · Calm")
		if calm_at > 0:
			compact = compact.substr(0, calm_at)
		return compact
	return ""


func parse_health_numbers(text: String) -> Array[float]:
	var out: Array[float] = []
	var current: String = ""
	for index: int in range(text.length()):
		var ch: String = text.substr(index, 1)
		if ch == "." or ch.is_valid_int():
			current += ch
		elif not current.is_empty():
			out.append(float(current))
			current = ""
	if not current.is_empty():
		out.append(float(current))
	return out


func build_mode_header(icon_key: StringName, kicker: String, title: String, status: String) -> Dictionary:
	return {
		"icon_key": icon_key, "kicker": kicker, "name": title,
		"hp_current": 0.0, "hp_max": 0.0, "hp_text": "", "show_hp": false,
		"status": status, "status_tooltip": status, "show_focus": false,
	}


func make_tab(tab_id: StringName, icon_key: StringName, tooltip: String) -> Dictionary:
	return {"id": tab_id, "icon_key": icon_key, "tooltip": tooltip}


func controls_tab_button() -> Button:
	return _host._command_menu.get_tab_button(&"controls")


func host_building_tech_ids(building_id: StringName) -> Array[StringName]:
	var result: Array[StringName] = []
	if building_id == &"":
		return result
	var raw: Variant = _host._world_call(&"get_technologies_for_building", [building_id])
	if raw is Array:
		for entry: Variant in raw as Array:
			result.append(StringName(str(entry)))
		return result
	for entry: Dictionary in _host._research_entries:
		var entry_host: StringName = StringName(str(entry.get("host_building_id", &"")))
		if entry_host == building_id:
			result.append(StringName(str(entry.get("tech_id", &""))))
	return result


func age_host_building_id() -> StringName:
	var raw: Variant = _host._world_call(&"get_age_host_building_id", [1])
	if raw != null:
		var host: StringName = StringName(str(raw))
		if host != &"":
			return host
		if _host._next_age_name.is_empty() or not _host._age_advance_visible:
			return &"building.town_center"
		return &""
	if _host._world == null:
		return &"building.town_center"
	return &"building.town_center"


func building_tabs(info: Dictionary) -> Array[Dictionary]:
	var tabs: Array[Dictionary] = []
	var building_id: StringName = StringName(str(info.get("building_id", &"")))
	if not _host._train_ids.is_empty():
		tabs.append(make_tab(&"train", &"action.train", "Train"))
	if not host_building_tech_ids(building_id).is_empty():
		tabs.append(make_tab(&"research", &"action.research", "Research"))
	if building_id != &"" and age_host_building_id() == building_id:
		tabs.append(make_tab(&"age", _host.get_age_icon_key(), "Age"))
	var entity_id: int = int(info.get("entity_id", 0))
	if _host._upgrade_visible and (_host._upgrade_entity_id == entity_id or entity_id <= 0):
		tabs.append(make_tab(&"upgrade", &"action.upgrade", "Upgrade"))
	if building_id == &"building.town_center" and _host._hero_recall_supported():
		tabs.append(make_tab(&"hero", &"action.recall_hero", "Hero"))
	if (
		GarrisonCatalog.is_host(building_id) and entity_id > 0
		and bool(info.get("constructed", true))
		and str(_host._selection_ctx.get("owner", "")) == "own"
	):
		tabs.append(make_tab(&"garrison", &"action.hud", "Garrison"))
	if _host._controls_visible:
		tabs.append(make_tab(&"controls", &"action.help", "Controls"))
	return tabs


func worker_tabs() -> Array[Dictionary]:
	var tabs: Array[Dictionary] = [
		make_tab(&"build", &"action.build", "Build"),
		make_tab(&"worker", &"action.specialize", "Worker"),
		make_tab(&"plant", &"action.plant", "Plant"),
	]
	if _host._controls_visible:
		tabs.append(make_tab(&"controls", &"action.help", "Controls"))
	return tabs


# --- Multi-building selection / merged menu ----------------------------------

func _resolve_building_entity(entity_id: int) -> Variant:
	if entity_id <= 0:
		return null
	var raw: Variant = _host._world_call(&"get_entity_by_id", [entity_id])
	if raw != null and raw is Object and is_instance_valid(raw as Object):
		if not (raw as Object).has_method("get_entity_kind") or StringName(str((raw as Object).call("get_entity_kind"))) == &"building":
			return raw
	var fallback: Variant = _host._world_call(&"get_building_by_id", [entity_id])
	if fallback != null and fallback is Object and is_instance_valid(fallback as Object):
		return fallback
	return null


func multi_building_infos() -> Array[Dictionary]:
	var infos: Array[Dictionary] = []
	var ctx: Dictionary = _host._selection_ctx
	var raw_ids: Variant = ctx.get("building_ids", [])
	var raw_types: Variant = ctx.get("building_types", [])
	var raw_constructed: Variant = ctx.get("constructed_building_ids", [])
	var ids: Array = raw_ids as Array if raw_ids is Array else []
	var types: Array = raw_types as Array if raw_types is Array else []
	var constructed_ids: Array = raw_constructed as Array if raw_constructed is Array else []
	for index: int in range(ids.size()):
		var entity_id: int = int(ids[index])
		if entity_id <= 0:
			continue
		var entity: Variant = _resolve_building_entity(entity_id)
		var building_id: StringName = &""
		if entity != null and entity.has_method("get_definition"):
			var definition: Variant = entity.call("get_definition")
			if definition != null:
				building_id = StringName(str(_host._def_get(definition, "building_id", &"")))
		if building_id == &"" and index < types.size():
			building_id = StringName(str(types[index]))
		var display_name: String = ""
		if entity != null and entity.has_method("get_display_name"):
			display_name = str(entity.call("get_display_name")).strip_edges()
		if display_name.is_empty() and building_id != &"":
			display_name = _host._building_display_name(building_id)
		if display_name.is_empty():
			display_name = "Building"
		var constructed: bool = false
		if entity != null and entity.has_method("is_constructed"):
			constructed = bool(entity.call("is_constructed"))
		elif constructed_ids.has(entity_id):
			constructed = true
		var upgrading: bool = false
		var upgrade_progress: float = 0.0
		var active_target_id: StringName = &""
		if entity != null:
			if entity.has_method("is_upgrading"):
				upgrading = bool(entity.call("is_upgrading"))
			if entity.has_method("get_upgrade_progress"):
				upgrade_progress = clampf(float(entity.call("get_upgrade_progress")), 0.0, 1.0)
			if entity.has_method("get_upgrade_target_id"):
				active_target_id = StringName(str(entity.call("get_upgrade_target_id")))
		infos.append({
			"entity_id": entity_id,
			"building_id": building_id,
			"display_name": display_name,
			"constructed": constructed,
			"upgrading": upgrading,
			"upgrade_progress": upgrade_progress,
			"active_target_id": active_target_id,
		})
	infos.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("entity_id", 0)) < int(b.get("entity_id", 0))
	)
	return infos


## Trainable unit ids for one definition filtered exactly like the single
## building train panel (nation-owned units only, definition order).
func multi_ownable_train_ids(definition: Variant) -> Array[StringName]:
	var result: Array[StringName] = []
	if definition == null:
		return result
	var trains: Variant = definition.get("trains")
	if not (trains is Array):
		return result
	var own_nation_resolved: bool = false
	var own_nation: Variant = null
	for raw_unit: Variant in trains as Array:
		var parsed_id: StringName = StringName(str(raw_unit))
		if parsed_id == &"":
			continue
		var owner_nation: NationDefinition = NationRegistry.get_item_owner_nation(parsed_id)
		var ownable: bool = true
		if owner_nation != null:
			if not own_nation_resolved:
				own_nation = _host._world_call(&"get_player_nation_id", [_host._local_player_id])
				own_nation_resolved = true
			if own_nation != null:
				ownable = StringName(str(own_nation)) == owner_nation.nation_id
		if ownable:
			result.append(parsed_id)
	return result


func multi_train_unit_ids(infos: Array[Dictionary]) -> Array[StringName]:
	var entries: Array[Dictionary] = []
	for info: Dictionary in infos:
		var building_id: StringName = StringName(str(info.get("building_id", &"")))
		var definition: Variant = _host._lookup_definition(&"get_building_definition", building_id)
		entries.append({
			"entity_id": int(info.get("entity_id", 0)),
			"constructed": bool(info.get("constructed", false)),
			"unit_ids": multi_ownable_train_ids(definition),
		})
	return MULTI_RULES.merge_train_unit_ids(entries)


func multi_tech_ids(infos: Array[Dictionary]) -> Array[StringName]:
	var entries: Array[Dictionary] = []
	for info: Dictionary in infos:
		var building_id: StringName = StringName(str(info.get("building_id", &"")))
		entries.append({
			"entity_id": int(info.get("entity_id", 0)),
			"constructed": bool(info.get("constructed", false)),
			"tech_ids": host_building_tech_ids(building_id),
		})
	return MULTI_RULES.merge_tech_ids(entries)


func _multi_fallback_upgrade_options(building_id: StringName) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	var definition: Variant = _host._lookup_definition(&"get_building_definition", building_id)
	if definition == null or not definition.has_method("get_upgrade_target_ids"):
		return options
	var raw_targets: Variant = definition.call("get_upgrade_target_ids")
	if not (raw_targets is Array):
		return options
	for raw_target: Variant in raw_targets as Array:
		var target_id: StringName = StringName(str(raw_target))
		if target_id == &"":
			continue
		var target: Variant = _host._lookup_definition(&"get_building_definition", target_id)
		if target == null:
			continue
		options.append({
			"option_id": target_id, "target_id": target_id,
			"name": str(_host._def_get(target, "display_name", String(target_id))),
			"cost": _host._definition_cost(target),
			"time": float(_host._def_get(target, "build_time_seconds", 0.0)),
			"available": true, "reason": &"", "reason_text": "",
		})
	return options


func multi_upgrade_entries(infos: Array[Dictionary]) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for info: Dictionary in infos:
		var entity_id: int = int(info.get("entity_id", 0))
		var building_id: StringName = StringName(str(info.get("building_id", &"")))
		var options: Array[Dictionary] = []
		if _host._world_has_upgrade_options() and entity_id > 0:
			var raw_options: Variant = _host._world_call(
				&"get_upgrade_options", [entity_id, _host._local_player_id]
			)
			if raw_options is Array:
				for raw_option: Variant in raw_options as Array:
					if not (raw_option is Dictionary):
						continue
					var normalized: Dictionary = _host._normalize_upgrade_option(raw_option as Dictionary)
					if not normalized.is_empty():
						options.append(normalized)
		else:
			options = _multi_fallback_upgrade_options(building_id)
		entries.append({
			"entity_id": entity_id,
			"building_id": building_id,
			"display_name": str(info.get("display_name", String(building_id))),
			"constructed": bool(info.get("constructed", false)),
			"upgrading": bool(info.get("upgrading", false)),
			"upgrade_progress": float(info.get("upgrade_progress", 0.0)),
			"active_target_id": StringName(str(info.get("active_target_id", &""))),
			"options": options,
		})
	return MULTI_RULES.merge_upgrade_entries(entries)


func multi_age_host_info(infos: Array[Dictionary]) -> Dictionary:
	var host_id: StringName = age_host_building_id()
	if host_id == &"":
		return {}
	for info: Dictionary in infos:
		if not bool(info.get("constructed", false)):
			continue
		if StringName(str(info.get("building_id", &""))) == host_id:
			return info
	return {}


func multi_hero_host_info(infos: Array[Dictionary]) -> Dictionary:
	for info: Dictionary in infos:
		if not bool(info.get("constructed", false)):
			continue
		if StringName(str(info.get("building_id", &""))) == &"building.town_center":
			return info
	return {}


func multi_garrison_host_info(infos: Array[Dictionary]) -> Dictionary:
	var found: Dictionary = {}
	for info: Dictionary in infos:
		if not bool(info.get("constructed", false)):
			continue
		if not GarrisonCatalog.is_host(StringName(str(info.get("building_id", &"")))):
			continue
		if not found.is_empty():
			# Multiple garrison hosts cannot share one unambiguous alarm order.
			return {}
		found = info
	return found


func multi_building_tabs(infos: Array[Dictionary]) -> Array[Dictionary]:
	var tabs: Array[Dictionary] = []
	if not multi_train_unit_ids(infos).is_empty():
		tabs.append(make_tab(&"train", &"action.train", "Train"))
	if not multi_tech_ids(infos).is_empty():
		tabs.append(make_tab(&"research", &"action.research", "Research"))
	if not multi_age_host_info(infos).is_empty():
		tabs.append(make_tab(&"age", _host.get_age_icon_key(), "Age"))
	if not multi_upgrade_entries(infos).is_empty():
		tabs.append(make_tab(&"upgrade", &"action.upgrade", "Upgrade"))
	if not multi_hero_host_info(infos).is_empty() and _host._hero_recall_supported():
		tabs.append(make_tab(&"hero", &"action.recall_hero", "Hero"))
	if not multi_garrison_host_info(infos).is_empty():
		tabs.append(make_tab(&"garrison", &"action.hud", "Garrison"))
	if _host._controls_visible:
		tabs.append(make_tab(&"controls", &"action.help", "Controls"))
	return tabs
