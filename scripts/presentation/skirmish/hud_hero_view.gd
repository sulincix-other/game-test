extends RefCounted
## Hero ability selection helpers and command-menu Hero Skills tab view.
## Presentation only; reads host HUD state and world queries via _host.

var _host: Variant = null


func _init(host: Variant) -> void:
	_host = host


func _hero_skills_supported() -> bool:
	return _host._world != null and is_instance_valid(_host._world) and _host._world.has_method(&"get_hero_skills")

func _selection_hero_entity_id() -> int:
	if not _hero_skills_supported():
		return 0
	var ctx: Dictionary = _host._selection_ctx
	if ctx.is_empty():
		return 0
	if str(ctx.get("kind", "")) != "unit" or str(ctx.get("owner", "")) != "own":
		return 0
	if bool(ctx.get("has_own_worker", false)):
		return 0
	var selected_id: int = int(ctx.get("entity_id", 0))
	if selected_id <= 0:
		return 0
	var hero_raw: Variant = _host._world_call(&"get_hero_unit", [_host._local_player_id])
	if hero_raw == null or not (hero_raw is Object) or not is_instance_valid(hero_raw as Object):
		return 0
	if int((hero_raw as Object).get("entity_id")) != selected_id:
		return 0
	return selected_id

func _hero_skill_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var raw: Variant = _host._world_call(&"get_hero_skills", [_host._local_player_id])
	if raw is Array:
		for entry: Variant in raw as Array:
			if entry is Dictionary:
				entries.append((entry as Dictionary).duplicate(true))
	return entries

func _hero_mounted() -> bool:
	var raw: Variant = _host._world_call(&"is_hero_mounted", [_host._local_player_id])
	return raw is bool and bool(raw)

func _hero_skill_signature(entries: Array[Dictionary], mounted: bool) -> String:
	var parts: Array[String] = []
	for entry: Dictionary in entries:
		parts.append("%s|%s|%s|%s|%s" % [
			str(entry.get("ability_id", &"")),
			"1" if bool(entry.get("ready", false)) else "0",
			str(maxi(1, int(ceilf(float(entry.get("cooldown_remaining", 0.0)))))),
			str(entry.get("reason", &"")),
			str(entry.get("display_name", "")),
		])
	parts.append("mounted:1" if mounted else "mounted:0")
	return ";".join(parts)

func _hero_tabs() -> Array[Dictionary]:
	var tabs: Array[Dictionary] = [_host._make_tab(&"hero", &"action.hero", "Hero")]
	if _host._controls_visible:
		tabs.append(_host._make_tab(&"controls", &"action.help", "Controls"))
	return tabs

func _fill_hero_view(view: Dictionary) -> Dictionary:
	var skills: Array[Dictionary] = _hero_skill_entries()
	if skills.is_empty():
		return _host._fill_card_view(view)
	var tabs: Array[Dictionary] = _hero_tabs()
	var ids: Array[StringName] = _host._tab_ids(tabs)
	var tab: StringName = _host._active_tab
	if not ids.has(tab) or (tab == &"controls" and not _host._controls_visible):
		tab = &"hero"
	view["tabs"] = tabs
	view["active_tab"] = tab
	view["context_key"] = _host._context_key_for(&"hero")
	if tab == &"controls":
		return _host._fill_controls_view(view)
	return _fill_hero_skills_tab(view, skills)

func _build_hero_skill_tile(entry: Dictionary, mounted: bool) -> Dictionary:
	var ability_id: StringName = StringName(str(entry.get("ability_id", &"")))
	var display_name: String = str(entry.get("display_name", "")).strip_edges()
	if display_name.is_empty():
		display_name = String(ability_id)
	var description: String = str(entry.get("description", "")).strip_edges()
	var kind: String = str(entry.get("kind", "active"))
	var cooldown: float = maxf(float(entry.get("cooldown", 0.0)), 0.0)
	var remaining: float = maxf(float(entry.get("cooldown_remaining", 0.0)), 0.0)
	var ready: bool = bool(entry.get("ready", false))
	var reason: StringName = StringName(str(entry.get("reason", &"")))
	var icon_raw: StringName = StringName(str(entry.get("icon_key", &"")))
	var icon_key: StringName = icon_raw if icon_raw != &"" else ability_id
	var is_warhorse: bool = ability_id == &"ability.warhorse" or kind == "toggle"
	var tile_id: String = "hero_skill:%s" % String(ability_id)
	var tile_name: String = "Dismount" if (is_warhorse and mounted) else display_name
	var dim: bool = false
	var disabled: bool = false
	var badge: String = ""
	var state_text: String = ""
	if remaining > 0.0:
		var seconds: int = maxi(1, int(ceilf(remaining)))
		dim = true
		disabled = true
		badge = "%ds" % seconds
		state_text = "On cooldown — %ds" % seconds
	elif not ready:
		dim = true
		disabled = true
		state_text = SkirmishHudFormat.describe_reason(reason).trim_suffix(".")
		if state_text.is_empty():
			state_text = "Unavailable"
	elif is_warhorse:
		state_text = "Mounted — click to dismount" if mounted else "Click to ride"
	else:
		state_text = "Ready"
	var tip_lines: Array[String] = [display_name]
	if not description.is_empty():
		tip_lines.append(description)
	if cooldown > 0.0:
		tip_lines.append("Cooldown: %ds" % maxi(1, int(ceilf(cooldown))))
	if not state_text.is_empty():
		tip_lines.append(state_text)
	return {
		"id": tile_id, "action": &"hero_skill", "icon_key": icon_key, "name": tile_name,
		"ability_id": ability_id, "cost": {}, "state": "normal",
		"dim": dim, "disabled": disabled, "progress": -1.0, "badge": badge,
		"meta": {"ability_id": ability_id, "tile_id": tile_id},
		"tooltip": "\n".join(tip_lines), "state_text": state_text, "hint": "",
	}

func _fill_hero_skills_tab(view: Dictionary, skills: Array[Dictionary]) -> Dictionary:
	var mounted: bool = _hero_mounted()
	var tiles: Array[Dictionary] = []
	var tile_ids: Array[String] = []
	var ready_count: int = 0
	for entry: Dictionary in skills:
		var tile: Dictionary = _build_hero_skill_tile(entry, mounted)
		if bool(entry.get("ready", false)):
			ready_count += 1
		tiles.append(tile)
		tile_ids.append(str(tile.get("id", "")))
	var summary: String = "%d/%d usable now" % [ready_count, skills.size()]
	if mounted:
		summary += " · Mounted"
	var ctx: Dictionary = _host._selection_ctx
	var rpg_compact: String = str(ctx.get("hero_rpg_compact", "")).strip_edges()
	var relic_text: String = str(ctx.get("hero_relic_text", "")).strip_edges()
	var rpg_text: String = str(ctx.get("hero_rpg_text", "")).strip_edges()
	var hint_text: String = "Nation hero abilities"
	var status_text: String = summary
	var status_tooltip: String = summary
	if not rpg_compact.is_empty():
		status_text = "%s · %s" % [summary, rpg_compact]
		status_tooltip = status_text
		hint_text = rpg_compact
		if not relic_text.is_empty():
			hint_text = "%s\n%s" % [rpg_compact, relic_text]
			status_tooltip = "%s\n%s" % [status_text, relic_text]
		if not rpg_text.is_empty():
			hint_text = rpg_text
			status_tooltip = "%s\n%s" % [status_text, rpg_text]
	_host._hero_skill_refresh_signature = _hero_skill_signature(skills, mounted)
	view["mode"] = "grid"
	view["tiles"] = tiles
	view["list_key"] = "%s|hero_skills|%s|%s" % [
		str(view.get("context_key", "")), "|".join(tile_ids),
		"mounted" if mounted else "foot",
	]
	view["detail"] = {
		"title": "Hero Skills", "cost": {}, "state": summary,
		"hint": hint_text,
	}
	view["status"] = {
		"icon_key": &"action.hero", "progress": -1.0,
		"text": SkirmishHudFormat.first_line(status_text, 36),
		"tooltip": status_tooltip,
		"emphasis": ready_count > 0,
	}
	return view

func _refresh_hero_skill_tiles_if_changed() -> void:
	if not _host.is_node_ready() or not is_instance_valid(_host._command_menu):
		return
	if not _host._is_own_hero_selected():
		_host._hero_skill_refresh_signature = ""
		return
	var entries: Array[Dictionary] = _hero_skill_entries()
	var mounted: bool = _hero_mounted()
	var signature: String = _hero_skill_signature(entries, mounted)
	if signature == _host._hero_skill_refresh_signature:
		return
	_host._hero_skill_refresh_signature = signature
	_host._on_menu_dirty()
