extends RefCounted
## Building-upgrade snapshot state, option normalization and reason/icon
## rules. Presentation only; mutates host HUD state via _host.

var _host: Variant = null


func _init(host: Variant) -> void:
	_host = host


func show_upgrade_option(
	building_entity_id: int,
	target_name: String,
	cost: Dictionary,
	upgrading: bool = false,
	progress: float = 0.0,
	reason_text: String = "",
	target_id: StringName = &"",
	time_seconds: float = -1.0
) -> void:
	var cleaned_name: String = target_name.strip_edges()
	if building_entity_id <= 0 or cleaned_name.is_empty() or not _host._selection_present:
		hide_upgrade_option()
		return
	var resolved_target_id: StringName = target_id
	if resolved_target_id == &"":
		resolved_target_id = _host._building_id_for_display_name(cleaned_name)
	var resolved_time: float = time_seconds
	if resolved_time < 0.0:
		resolved_time = _upgrade_time_from_world(building_entity_id)
	var cleaned_reason: String = reason_text.strip_edges()
	var entry: Dictionary = {
		"option_id": resolved_target_id if resolved_target_id != &"" else cleaned_name,
		"target_id": resolved_target_id,
		"name": cleaned_name,
		"cost": cost.duplicate(true),
		"time": maxf(resolved_time, 0.0),
		"available": cleaned_reason.is_empty(),
		"reason": &"",
		"reason_text": cleaned_reason,
		"legacy": true,
	}
	_apply_upgrade_state(building_entity_id, [entry], upgrading, progress, resolved_target_id)

func show_upgrade_options(
	building_entity_id: int,
	options: Array,
	upgrading: bool = false,
	progress: float = 0.0,
	active_target_id: StringName = &""
) -> void:
	if building_entity_id <= 0 or not _host._selection_present:
		hide_upgrade_option()
		return
	var entries: Array[Dictionary] = []
	for raw: Variant in options:
		if not (raw is Dictionary):
			continue
		var entry: Dictionary = _normalize_upgrade_option(raw as Dictionary)
		if not entry.is_empty():
			entries.append(entry)
	if entries.is_empty():
		hide_upgrade_option()
		return
	_apply_upgrade_state(building_entity_id, entries, upgrading, progress, active_target_id)

func hide_upgrade_option() -> void:
	var changed: bool = (
		_host._upgrade_visible or _host._upgrade_entity_id != 0
		or not _host._upgrade_options.is_empty() or not _host._upgrade_tile_options.is_empty()
	)
	_host._upgrade_visible = false
	_host._upgrade_entity_id = 0
	_host._upgrade_options.clear()
	_host._upgrade_tile_options.clear()
	_host._upgrade_active_target_id = &""
	if changed:
		_host._on_menu_dirty()

func _normalize_upgrade_option(raw: Dictionary) -> Dictionary:
	var target_id: StringName = StringName(str(raw.get("target_id", &"")))
	var option_id: StringName = StringName(str(raw.get("option_id", &"")))
	var target_name: String = str(raw.get("name", raw.get("display_name", ""))).strip_edges()
	if target_name.is_empty() and target_id != &"":
		target_name = _host._building_display_name(target_id)
	if target_name.is_empty():
		return {}
	var raw_cost: Variant = raw.get("cost", {})
	var cost: Dictionary = (raw_cost as Dictionary) if raw_cost is Dictionary else {}
	var raw_time: Variant = raw.get("time", raw.get("time_seconds", 0.0))
	var time_seconds: float = 0.0
	if raw_time is float or raw_time is int:
		time_seconds = maxf(float(raw_time), 0.0)
	var raw_reason: Variant = raw.get("reason", &"")
	var reason_code: StringName = StringName(str(raw_reason)) if raw_reason != null else &""
	if reason_code == &"ok":
		reason_code = &""
	var normalized: Dictionary = {
		"option_id": option_id if option_id != &"" else target_id,
		"target_id": target_id,
		"name": target_name,
		"cost": cost.duplicate(true),
		"time": time_seconds,
		"available": bool(raw.get("available", true)),
		"reason": reason_code,
		"reason_text": str(raw.get("reason_text", "")).strip_edges(),
		"legacy": false,
	}
	# Preserve optional pack-upgrade metadata (e.g. 2-wall gate pair wording)
	# supplied by the authoritative world query so tile tooltips stay accurate.
	for key: String in [
		"description", "hint", "tooltip", "width_segments", "consumes_pair",
		"consumes_adjacent_wall", "pair_entity_id", "pair_wall_id",
		"requires_adjacent_pair",
	]:
		if raw.has(key):
			normalized[key] = raw[key]
	return normalized

func _apply_upgrade_state(
	building_entity_id: int,
	entries: Array[Dictionary],
	upgrading: bool,
	progress: float,
	active_target_id: StringName
) -> void:
	var next_progress: float = clampf(progress, 0.0, 1.0)
	if (
		_host._upgrade_visible and _host._upgrade_entity_id == building_entity_id
		and _host._upgrade_upgrading == upgrading
		and is_equal_approx(_host._upgrade_progress, next_progress)
		and _host._upgrade_active_target_id == active_target_id
		and _host._upgrade_options == entries
	):
		return
	_host._upgrade_visible = true
	_host._upgrade_entity_id = building_entity_id
	_host._upgrade_options = entries.duplicate(true)
	_host._upgrade_upgrading = upgrading
	_host._upgrade_progress = next_progress
	_host._upgrade_active_target_id = active_target_id
	var primary: Dictionary = _host._upgrade_options[0]
	_host._upgrade_target_name = str(primary.get("name", "Upgrade"))
	_host._upgrade_cost = (primary.get("cost", {}) as Dictionary).duplicate(true)
	var primary_reason: String = str(primary.get("reason_text", "")).strip_edges()
	if primary_reason.is_empty() and not bool(primary.get("available", true)):
		primary_reason = _upgrade_reason_text(
			primary.get("reason", &"") as StringName, ""
		).trim_suffix(".")
	_host._upgrade_reason = primary_reason
	if upgrading:
		_host._upgrade_text = "Upgrading → %s  %d%%" % [
			_host._upgrade_target_name, int(round(_host._upgrade_progress * 100.0)),
		]
		_host._upgrade_tooltip = "Upgrade to %s in progress." % _host._upgrade_target_name
	else:
		_host._upgrade_text = "Upgrade → %s (%s)" % [
			_host._upgrade_target_name, SkirmishHudFormat.format_compact_cost(_host._upgrade_cost),
		]
		_host._upgrade_tooltip = "Upgrade to %s — %s" % [
			_host._upgrade_target_name, SkirmishHudFormat.format_cost(_host._upgrade_cost),
		]
		if not _host._upgrade_reason.is_empty():
			_host._upgrade_tooltip = "%s  ·  %s" % [_host._upgrade_tooltip, _host._upgrade_reason]
	_host._on_menu_dirty()

func _upgrade_time_from_world(building_entity_id: int) -> float:
	var raw_time: Variant = _host._world_call(&"get_upgrade_time", [building_entity_id])
	if raw_time is float or raw_time is int:
		return maxf(float(raw_time), 0.0)
	return 0.0

func _resolve_upgrade_entries(info: Dictionary) -> Array[Dictionary]:
	var entity_id: int = int(info.get("entity_id", 0))
	if entity_id <= 0:
		entity_id = _host._upgrade_entity_id
	if not _host._upgrade_options.is_empty():
		var entries: Array[Dictionary] = _host._upgrade_options.duplicate(true)
		var legacy_single: bool = entries.size() == 1 and bool(entries[0].get("legacy", false))
		if legacy_single and _host._world_has_upgrade_options() and entity_id > 0:
			var live_options: Array[Dictionary] = _fetch_world_upgrade_options(entity_id)
			if not live_options.is_empty():
				return live_options
		return entries
	if _host._world_has_upgrade_options() and entity_id > 0:
		return _fetch_world_upgrade_options(entity_id)
	return []

func _fetch_world_upgrade_options(entity_id: int) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var raw_options: Variant = _host._world_call(&"get_upgrade_options", [entity_id, _host._local_player_id])
	if not (raw_options is Array):
		return entries
	for raw: Variant in raw_options as Array:
		if not (raw is Dictionary):
			continue
		var entry: Dictionary = _normalize_upgrade_option(raw as Dictionary)
		if not entry.is_empty():
			entries.append(entry)
	return entries

func _upgrade_option_tile_id(option: Dictionary, index: int, used_ids: Array[String]) -> String:
	var key: String = str(option.get("option_id", "")).strip_edges()
	if key.is_empty():
		key = str(option.get("target_id", "")).strip_edges()
	key = key.trim_prefix("building.")
	key = SkirmishCommandMenuTiles.sanitize_id(key)
	if key.is_empty():
		key = str(index)
	var candidate: String = "upgrade:%s" % key
	var suffix: int = 2
	while used_ids.has(candidate) or candidate == "upgrade":
		candidate = "upgrade:%s_%d" % [key, suffix]
		suffix += 1
	return candidate

func _is_active_upgrade_option(option: Dictionary) -> bool:
	if _host._upgrade_options.is_empty():
		return false
	var target_id: StringName = option.get("target_id", &"") as StringName
	if _host._upgrade_active_target_id != &"":
		return target_id == _host._upgrade_active_target_id
	var primary: Dictionary = _host._upgrade_options[0]
	if target_id != (primary.get("target_id", &"") as StringName):
		return false
	return str(option.get("option_id", "")) == str(primary.get("option_id", ""))

func _lifecycle_block_text(reason: StringName) -> String:
	match reason:
		&"wall_endpoint":
			return "Wall line endpoints cannot become a gate"
		&"wall_pair_not_collinear":
			return "Gate needs an adjacent wall in the same line"
		&"wall_neighbor_missing":
			return "Gate needs a completed adjacent wall of the same type"
		&"wall_pair_not_owned":
			return "Both walls in the gate pair must be yours"
		&"wall_pair_not_same_tier":
			return "Both walls in the gate pair must be the same wall tier"
		&"wall_pair_incomplete":
			return "Both walls in the gate pair must be completed"
		&"wall_pair_busy":
			return "That wall is already part of another upgrade"
		&"match_over":
			return "Match over"
		&"not_owner":
			return "Not your building"
		&"already_constructed":
			return "Already completed"
		&"not_constructed":
			return "Still under construction"
		&"already_upgrading":
			return "Upgrade in progress"
		&"not_upgrading":
			return "Not upgrading"
		&"empty_queue":
			return "Queue empty"
		&"invalid_index":
			return "Invalid queue slot"
		&"unknown_tech":
			return "Unknown technology"
		&"not_in_progress":
			return "Not being researched"
		&"already_researched":
			return "Already researched"
		&"full_health":
			return "Full health"
		&"repair_in_progress":
			return "Already repairing"
		&"no_worker":
			return "Select a Worker"
		&"not_enough_resources":
			return "Not enough resources"
		&"not_demolishable":
			return "Not a neutral bridge or ditch"
		&"target_lost":
			return "Target is gone"
		&"no_land_worker":
			return "Land Workers only"
		&"invalid_worker":
			return "Select your own living Workers"
	return "Unavailable"

func _upgrade_reason_text(reason_code: StringName, fallback_text: String = "") -> String:
	if reason_code == &"not_constructed":
		return "Finish construction first"
	if reason_code == &"not_enough_resources":
		return "Not enough resources"
	if reason_code in [
		&"wall_endpoint", &"wall_pair_not_collinear", &"wall_neighbor_missing",
		&"wall_pair_not_owned", &"wall_pair_not_same_tier", &"wall_pair_incomplete",
		&"wall_pair_busy",
	]:
		if not fallback_text.is_empty():
			return fallback_text
		return _lifecycle_block_text(reason_code)
	if reason_code == &"":
		return fallback_text
	var described: String = SkirmishHudFormat.describe_reason(reason_code)
	if described.begins_with("Order rejected"):
		if not fallback_text.is_empty():
			return fallback_text
		return String(reason_code).capitalize().replace("_", " ")
	if not fallback_text.is_empty() and described == "OK":
		return fallback_text
	return described

func _upgrade_icon_key(target_id: StringName, target_name: String) -> StringName:
	if target_id != &"" and SkirmishHudIcons.is_known_key(target_id):
		return target_id
	var lowered: String = target_name.to_lower()
	if lowered.contains("gate"):
		return &"action.upgrade_gate"
	if lowered.contains("tower") or lowered.contains("bastion"):
		return &"action.upgrade_tower"
	return &"action.upgrade"
