extends RefCounted
## Buildable roster, tile construction, definition lookup and world-facade
## helpers shared by HUD views. Presentation only; reads host HUD state and
## calls read-only world queries through _host.

const HUD_DEFINITION_RULES_SCRIPT = preload("res://scripts/presentation/skirmish/hud_definition_rules.gd")

var _host: Variant = null


func _init(host: Variant) -> void:
	_host = host


func _resolve_buildable_ids() -> Array[StringName]:
	var raw: Variant = _world_call(&"get_buildable_building_ids_for_player", [1])
	if raw is Array and not (raw as Array).is_empty():
		var ids: Array[StringName] = []
		for entry: Variant in raw as Array:
			var building_id: StringName = StringName(str(entry))
			if building_id != &"":
				ids.append(building_id)
		return ids
	var fallback: Array[StringName] = []
	for building_id: StringName in SkirmishHudFormat.BUILDING_ORDER:
		if _bool_world_call(&"is_building_unlocked", [1, building_id], true):
			fallback.append(building_id)
	return fallback

func _make_build_tile(building_id: StringName) -> Dictionary:
	var definition: Variant = _lookup_definition(&"get_building_definition", building_id)
	var display_name: String = _building_display_name(building_id)
	var cost: Dictionary = _host._definition_cost(definition)
	var description: String = _host._definition_text(definition, "description")
	var role_summary: String = _building_role_summary(building_id)
	var selected: bool = _host._build_mode_id == building_id
	var block: String = _build_block_text(building_id, cost)
	var state: String = "selected" if selected else "normal"
	var dim: bool = not block.is_empty() and not selected
	var state_text: String = block if not block.is_empty() else ("Placing — click to cancel" if selected else "Click to place")
	var hint: String = role_summary
	if selected and not _host._build_hint_text.is_empty():
		hint = _host._build_hint_text
	var tooltip_description: String = description
	if not role_summary.is_empty():
		tooltip_description = "%s\n%s" % [description, role_summary] if not description.is_empty() else role_summary
	return {
		"id": String(building_id), "action": &"build", "icon_key": building_id, "name": display_name,
		"building_id": building_id,
		"meta": {"building_id": building_id},
		"cost": cost, "state": state, "dim": dim, "disabled": false,
		"badge": "●" if selected else "",
		"tooltip": SkirmishHudFormat.format_tile_tooltip(display_name, cost, tooltip_description, state_text),
		"state_text": state_text, "hint": hint,
	}

func _build_block_text(building_id: StringName, cost: Dictionary) -> String:
	if not _bool_world_call(&"is_building_unlocked", [1, building_id], true):
		return _unlock_block_text(building_id)
	var gate: Variant = _world_call(&"can_build_building", [1, building_id, true])
	if gate is Dictionary:
		var gate_dict: Dictionary = gate as Dictionary
		if bool(gate_dict.get("ok", true)):
			# World gate accepted (prereqs/age/nation/cost); keep the local
			# affordability guard so HUD totals stay consistent.
			if not _host._can_afford(cost):
				return _host._not_enough_text(cost)
			return ""
		var reason: StringName = StringName(str(gate_dict.get("reason", &"")))
		match reason:
			&"missing_prerequisite":
				var missing_text: String = _missing_prerequisite_text(gate_dict.get("missing_prerequisites", []))
				if not missing_text.is_empty():
					return missing_text
				return "Prerequisites not met"
			&"not_enough_resources":
				return _host._not_enough_text(cost)
			&"age_locked", &"nation_locked":
				return _unlock_block_text(building_id)
			&"unknown_building", &"not_buildable":
				return "Unavailable"
			&"match_over":
				return "Match over"
	if not _host._has_world_method(&"can_build_building"):
		var fallback_missing: Array[StringName] = _fallback_missing_prerequisites(building_id)
		if not fallback_missing.is_empty():
			return _missing_prerequisite_text(fallback_missing)
	if not _host._can_afford(cost):
		return _host._not_enough_text(cost)
	return ""

func _fallback_missing_prerequisites(building_id: StringName) -> Array[StringName]:
	var definition: Variant = _lookup_definition(&"get_building_definition", building_id)
	if definition == null:
		return []
	var raw_prereqs: Variant = _host._def_get(definition, "prerequisite_buildings", [])
	if not (raw_prereqs is Array) or (raw_prereqs as Array).is_empty():
		return []
	var completed: Dictionary = {}
	var raw_buildings: Variant = _world_call(&"get_buildings", [1])
	if raw_buildings is Array:
		for building: Variant in raw_buildings as Array:
			if building == null or typeof(building) != TYPE_OBJECT or not is_instance_valid(building):
				continue
			if building.has_method("is_alive") and not bool(building.call("is_alive")):
				continue
			if building.has_method("is_constructed") and not bool(building.call("is_constructed")):
				continue
			var building_def: Variant = building.call("get_definition") if building.has_method("get_definition") else null
			if building_def != null:
				completed[StringName(str(_host._def_get(building_def, "building_id", &"")))] = true
	var missing: Array[StringName] = []
	for entry: Variant in raw_prereqs as Array:
		var prereq_id: StringName = StringName(str(entry))
		if prereq_id != &"" and not completed.has(prereq_id):
			missing.append(prereq_id)
	return missing

func _missing_prerequisite_text(raw: Variant) -> String:
	var names: Array[String] = []
	if raw is Array:
		for entry: Variant in raw as Array:
			var building_id: StringName = StringName(str(entry))
			if building_id != &"":
				names.append(_building_display_name(building_id))
	if names.is_empty():
		return ""
	return "Requires %s" % ", ".join(names)

func _building_role_summary(building_id: StringName) -> String:
	var raw: Variant = _world_call(&"get_building_role_summary", [building_id])
	if raw is String and not (raw as String).strip_edges().is_empty():
		return SkirmishHudFormat.first_line((raw as String).strip_edges(), 34)
	var definition: Variant = _lookup_definition(&"get_building_definition", building_id)
	if definition != null:
		var summary: String = str(_host._def_get(definition, "role_summary", "")).strip_edges()
		if not summary.is_empty():
			return SkirmishHudFormat.first_line(summary, 34)
	return ""

func _building_display_name(building_id: StringName) -> String:
	var definition: Variant = _lookup_definition(&"get_building_definition", building_id)
	return HUD_DEFINITION_RULES_SCRIPT.building_display_name(building_id, definition)

func _unit_display_name(unit_id: StringName) -> String:
	var definition: Variant = _lookup_definition(&"get_unit_definition", unit_id)
	return HUD_DEFINITION_RULES_SCRIPT.unit_display_name(unit_id, definition)

func _building_id_for_display_name(display_name: String) -> StringName:
	var wanted: String = display_name.strip_edges().to_lower()
	if wanted.is_empty():
		return &""
	for building_id: StringName in SkirmishHudFormat.BUILDING_ORDER:
		if _building_display_name(building_id).to_lower() == wanted:
			return building_id
	for building_id: StringName in SkirmishContentRegistry.get_building_ids():
		if _building_display_name(building_id).to_lower() == wanted:
			return building_id
	return &""

func _lookup_definition(method_name: StringName, content_id: StringName) -> Variant:
	if content_id == &"":
		return null
	var raw: Variant = _world_call(method_name, [content_id])
	if raw != null:
		return raw
	match method_name:
		&"get_building_definition":
			return SkirmishContentRegistry.get_building_definition(content_id)
		&"get_unit_definition":
			return SkirmishContentRegistry.get_unit_definition(content_id)
		&"get_technology_definition":
			return SkirmishContentRegistry.get_technology_definition(content_id)
		&"get_age_definition":
			return SkirmishContentRegistry.get_age_definition(content_id)
	return null

func _effective_unit_cost(unit_id: StringName, definition: Variant) -> Dictionary:
	if unit_id != &"" and _host._has_world_method(&"get_unit_cost"):
		var raw: Variant = _world_call(&"get_unit_cost", [_host._local_player_id, unit_id])
		if raw is Dictionary:
			var normalized: Dictionary = _host._normalize_cost_entries(raw as Dictionary)
			if not normalized.is_empty():
				return normalized
	return _host._definition_cost(definition)

func _unlock_block_text(item_id: StringName) -> String:
	var unlocking_age: Variant = _world_call(&"get_unlocking_age_definition", [item_id])
	if unlocking_age != null:
		var age_name: String = str(unlocking_age.get("display_name")).strip_edges()
		if not age_name.is_empty():
			return "Requires %s" % age_name
	return "Locked"

func _bool_world_call(method_name: StringName, args: Array, fallback: bool) -> bool:
	var raw: Variant = _world_call(method_name, args)
	if raw is bool:
		return raw as bool
	return fallback

func _world_call(method_name: StringName, args: Array = []) -> Variant:
	if _host._world == null or not is_instance_valid(_host._world) or not _host._world.has_method(method_name):
		return null
	return _host._world.callv(method_name, args)

func _is_object_alive(candidate: Variant) -> bool:
	if candidate == null or not (candidate is Object):
		return false
	var object: Object = candidate as Object
	if not is_instance_valid(object):
		return false
	if object.has_method("is_alive"):
		return bool(object.call("is_alive"))
	return true

## Shared ship-cargo probe used by both menu fingerprinting and the selection
## card so transport world queries are not duplicated per refresh.
func ship_transport_state(entity_id: int) -> Dictionary:
	if (
		entity_id <= 0
		or not _host._has_world_method(&"get_ship_transport_capacity")
		or not _host._has_world_method(&"get_ship_passenger_count")
	):
		return {"available": false, "capacity": 0, "passengers": 0, "manifest": ""}
	var capacity: int = int(_host._world_call(&"get_ship_transport_capacity", [entity_id]))
	var passengers: int = int(_host._world_call(&"get_ship_passenger_count", [entity_id]))
	var manifest: String = ""
	if capacity > 0 and passengers > 0:
		manifest = _host._ship_cargo_manifest_text(entity_id)
	return {
		"available": true, "capacity": capacity,
		"passengers": passengers, "manifest": manifest,
	}

## Own living constructed building ids shared by repair probing and the Worker
## tab's repair tile list.
func owned_constructed_building_ids() -> Array[int]:
	var ids: Array[int] = []
	if not _host._has_world_method(&"get_buildings"):
		return ids
	var raw_buildings: Variant = _host._world_call(&"get_buildings", [_host._local_player_id])
	if not (raw_buildings is Array):
		return ids
	for raw_building: Variant in raw_buildings as Array:
		if raw_building == null or not (raw_building is Object):
			continue
		var building_object: Object = raw_building as Object
		if not is_instance_valid(building_object):
			continue
		if building_object.has_method("is_constructed") and not bool(building_object.call("is_constructed")):
			continue
		if int(building_object.get("owner_player_id")) != _host._local_player_id:
			continue
		ids.append(int(building_object.get("entity_id")))
	return ids
