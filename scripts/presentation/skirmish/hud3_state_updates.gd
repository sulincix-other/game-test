extends RefCounted
## Unit/worker/progression/combat-log state snapshot updates for the HUD.
## Presentation only; mutates host HUD snapshot fields via _host.

const MAX_COMBAT_LOG_ENTRIES: int = 8

var _host: Variant = null
var _cached_train_ids: Array[StringName] = []
var _cached_train_names: Dictionary = {}


func _init(host: Variant) -> void:
	_host = host


func _copy_dict_array(raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if raw is Array:
		for option: Variant in raw as Array:
			if option is Dictionary:
				out.append((option as Dictionary).duplicate(true))
	return out


func show_train_options(building: Variant) -> void:
	var trains_list: Array[StringName] = []
	var own_nation_resolved: bool = false
	var own_nation: Variant = null
	if building != null and _host._is_object_alive(building) and bool(building.call("is_constructed")):
		var definition: Variant = building.call("get_definition")
		if definition != null:
			var trains: Variant = definition.get("trains")
			if trains is Array:
				for unit_id: Variant in trains as Array:
					var parsed_id: StringName = StringName(str(unit_id))
					var owner_nation: NationDefinition = NationRegistry.get_item_owner_nation(parsed_id)
					var ownable: bool = true
					if owner_nation != null:
						if not own_nation_resolved:
							own_nation = _host._world_call(&"get_player_nation_id", [_host._local_player_id])
							own_nation_resolved = true
						if own_nation != null:
							ownable = StringName(str(own_nation)) == owner_nation.nation_id
					if ownable:
						trains_list.append(parsed_id)
	var changed: bool = building != _host._train_building or trains_list != _host._train_ids
	_host._train_building = building
	_host._train_ids = trains_list
	if not changed:
		_host._on_menu_dirty()
		return
	_cached_train_ids.clear()
	_cached_train_names.clear()
	_host._train_queue = []
	_host._train_progress = 0.0
	_host._train_queue_text = "Queue empty"
	_host._production_queue_building_id = 0
	if _host._production_queue_strip != null:
		_host._production_queue_strip.set_queue([], 0.0, 0, {})
	_host._on_menu_dirty()


func _train_display_names() -> Dictionary:
	if _cached_train_ids == _host._train_ids:
		return _cached_train_names
	var names: Dictionary = {}
	for unit_id: StringName in _host._train_ids:
		names[unit_id] = _host._unit_display_name(unit_id)
	_cached_train_ids = _host._train_ids.duplicate()
	_cached_train_names = names
	return _cached_train_names


func update_training_queue(queue: Array, progress: float) -> void:
	var next_queue: Array = queue.duplicate(true)
	var next_progress: float = clampf(progress, 0.0, 1.0) if not next_queue.is_empty() else 0.0
	var building_id: int = 0
	if _host._train_building != null and is_instance_valid(_host._train_building):
		var raw_id: Variant = _host._train_building.get("entity_id")
		if raw_id is int or raw_id is float:
			building_id = int(raw_id)
	if building_id <= 0:
		building_id = int(_host._selected_building_info().get("entity_id", 0))
	if (
		next_queue == _host._train_queue
		and is_equal_approx(next_progress, _host._train_progress)
		and building_id == _host._production_queue_building_id
	):
		return
	_host._train_queue = next_queue
	_host._train_progress = next_progress
	var names: Dictionary = _train_display_names()
	_host._train_queue_text = SkirmishHudFormat.format_short_queue_text(
		_host._train_queue, _host._train_progress, names
	)
	_host._production_queue_building_id = building_id
	if _host._production_queue_strip != null:
		_host._production_queue_strip.set_queue(_host._train_queue, _host._train_progress, building_id, names)
	_host._apply_bottom_band_layout()
	_host._on_menu_dirty()


func show_worker_actions(spec_options: Array, drill_options: Array) -> void:
	var next_specs: Array[Dictionary] = _copy_dict_array(spec_options)
	var next_drills: Array[Dictionary] = _copy_dict_array(drill_options)
	if next_specs == _host._spec_options and next_drills == _host._drill_options:
		return
	_host._spec_options = next_specs
	_host._drill_options = next_drills
	_host._on_menu_dirty()


func update_age_status(status: Dictionary) -> void:
	var raw_age_id: Variant = status.get("current_age_id", _host._current_age_id)
	var raw_age_name: String = str(status.get("current_age_name", _host._current_age_name))
	var raw_next_age_id: Variant = status.get("next_age_id", String(_host._next_age_id))
	var raw_next_age_name: String = str(status.get("next_age_name", _host._next_age_name))
	var raw_advancing: Variant = status.get("advancing", _host._age_advancing)
	var raw_progress: Variant = status.get("progress", _host._age_progress)
	var raw_remaining: Variant = status.get("remaining", _host._age_remaining)
	var raw_cost_text: String = str(status.get("cost_text", _host._age_cost_text))
	var raw_can_advance: Variant = status.get("can_advance", _host._age_can_advance)
	var raw_block_text: String = str(status.get("block_reason_text", _host._age_block_text))
	var raw_advance_visible: Variant = status.get("advance_visible", _host._age_advance_visible)
	var raw_cost_sig: Variant = status.get("cost", _host._age_cost)
	var raw_host_building_id: Variant = status.get("host_building_id", "")
	var status_sig: String = "%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s" % [
		str(raw_age_id), raw_age_name, str(raw_next_age_id), raw_next_age_name,
		str(raw_advancing), str(raw_progress), str(raw_remaining), raw_cost_text,
		str(raw_can_advance), raw_block_text, str(raw_advance_visible), str(raw_cost_sig),
		str(raw_host_building_id),
	]
	if status_sig == _host._age_status_signature:
		return
	_host._age_status_signature = status_sig
	if raw_age_id != null and StringName(str(raw_age_id)) != &"":
		_host._current_age_id = StringName(str(raw_age_id))
	var age_name: String = raw_age_name.strip_edges()
	if not age_name.is_empty():
		_host._current_age_name = age_name
	_host._next_age_id = StringName(String(raw_next_age_id))
	_host._next_age_name = raw_next_age_name.strip_edges()
	_host._age_advancing = bool(raw_advancing)
	_host._age_progress = clampf(float(raw_progress), 0.0, 1.0)
	_host._age_remaining = maxf(float(raw_remaining), 0.0)
	_host._age_cost_text = raw_cost_text.strip_edges()
	var raw_cost: Variant = status.get("cost", null)
	if raw_cost is Dictionary:
		_host._age_cost = (raw_cost as Dictionary).duplicate()
	elif _host._age_cost.is_empty() and not _host._age_cost_text.is_empty():
		_host._age_cost = {}
	_host._age_can_advance = bool(raw_can_advance)
	_host._age_block_text = raw_block_text.strip_edges()
	if status.has("advance_visible"):
		_host._age_advance_visible = bool(raw_advance_visible)
	_host._on_menu_dirty()


func current_age_button_text() -> String:
	if _host._age_advancing:
		var target_name: String = _host._next_age_name if not _host._next_age_name.is_empty() else "Advancing"
		return "%s %d%%" % [target_name, int(round(_host._age_progress * 100.0))]
	return _host._current_age_name


func age_tile_id() -> String:
	if _host._next_age_id != &"":
		return "age:%s" % String(_host._next_age_id)
	return "age:max"


func age_icon_key() -> StringName:
	if _host._next_age_id != &"" and SkirmishHudIcons.is_known_key(_host._next_age_id):
		return _host._next_age_id
	if _host._current_age_id != &"" and SkirmishHudIcons.is_known_key(_host._current_age_id):
		return _host._current_age_id
	return &"age.outpost"


func update_research_snapshot(snapshot: Dictionary) -> void:
	var snapshot_sig: String = str(snapshot)
	if snapshot_sig == _host._research_snapshot_signature:
		return
	_host._research_snapshot_signature = snapshot_sig
	_host._research_active_id = StringName(str(snapshot.get("active_id", &"")))
	_host._research_active_name = str(snapshot.get("active_name", "")).strip_edges()
	_host._research_active_progress = clampf(float(snapshot.get("active_progress", 0.0)), 0.0, 1.0)
	_host._research_active_remaining = maxf(float(snapshot.get("active_remaining", 0.0)), 0.0)
	_host._research_entries = _copy_dict_array(snapshot.get("entries", []))
	_host._on_menu_dirty()


func active_research_text() -> String:
	if _host._research_active_id == &"":
		return ""
	return _host._research_active_name


func update_combat_log(entries: Array) -> void:
	var next_texts: Array[String] = []
	var next_categories: Array[StringName] = []
	for raw_entry: Variant in entries:
		if raw_entry is Dictionary:
			var entry: Dictionary = raw_entry as Dictionary
			var text: String = str(entry.get("text", "")).strip_edges()
			if text.is_empty():
				continue
			next_texts.append(text)
			next_categories.append(StringName(str(entry.get("category", &"general"))))
		else:
			var plain: String = str(raw_entry).strip_edges()
			if plain.is_empty():
				continue
			next_texts.append(plain)
			next_categories.append(&"general")
	while next_texts.size() > MAX_COMBAT_LOG_ENTRIES:
		next_texts.pop_front()
		next_categories.pop_front()
	if next_texts == _host._combat_log_entry_texts and next_categories == _host._combat_log_entry_categories:
		return
	_host._combat_log_entry_texts = next_texts
	_host._combat_log_entry_categories = next_categories
	if _host._combat_log_open:
		_host._on_menu_dirty()


func set_combat_log_open(open: bool) -> void:
	if _host._combat_log_open == open:
		return
	_host._combat_log_open = open
	if open:
		_host._controls_visible = false
		_host._close_chat_log(true)
	_host._on_menu_dirty()
	_host.emit_signal(&"combat_log_toggled", _host._combat_log_open)


func toggle_combat_log() -> bool:
	set_combat_log_open(not _host._combat_log_open)
	return _host._combat_log_open


func close_secondary_panel() -> bool:
	if _host.is_inspect_open():
		_host.close_inspect()
		return true
	if _host._is_chat_log_open():
		_host._close_chat_log(true)
		return true
	if _host._combat_log_open:
		set_combat_log_open(false)
		return true
	return false
