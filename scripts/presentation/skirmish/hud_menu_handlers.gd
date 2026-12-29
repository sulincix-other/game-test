extends RefCounted
## Command-menu tile action routing plus ship-cargo and garrison occupant
## manifest queries. Presentation only; emits authoritative intent signals
## through the bound host HUD and reads read-only world queries.

var _host: Variant = null


func _init(host: Variant) -> void:
	_host = host


func _on_menu_tile_pressed(action: StringName, tile_id: String) -> void:
	match action:
		&"build":
			_host.emit_signal(&"build_button_pressed", StringName(tile_id))
		&"train":
			_host.emit_signal(&"train_button_pressed", StringName(tile_id))
		&"drill":
			var parts: PackedStringArray = tile_id.split(":")
			if parts.size() >= 3:
				_host.emit_signal(&"drill_button_pressed", int(parts[1]), StringName(parts[2]))
		&"specialize":
			var spec_id: String = tile_id.trim_prefix("spec:")
			_host.emit_signal(&"specialize_button_pressed", StringName(spec_id))
		&"research":
			_host.emit_signal(&"research_requested", StringName(tile_id))
		&"age":
			_host.emit_signal(&"age_advance_requested")
		&"recall_hero":
			_host.emit_signal(&"hero_recall_requested")
		&"garrison_alarm":
			var garrison_tile: Dictionary = _host.get_tile_data(tile_id)
			var garrison_meta: Dictionary = garrison_tile.get("meta", {}) as Dictionary
			var host_id: int = int(garrison_meta.get("host_entity_id", 0))
			var host_ids: Array[int] = []
			if host_id > 0:
				host_ids.append(host_id)
			_host.emit_signal(&"garrison_alarm_requested", host_ids)
		&"hero_skill":
			var ability_id: StringName = _host.get_hero_skill_tile_ability_id(tile_id)
			if ability_id != &"":
				_host.emit_signal(&"hero_skill_requested", ability_id)
		&"order_mode":
			var order_tile: Dictionary = _host.get_tile_data(tile_id)
			var order_meta: Dictionary = order_tile.get("meta", {}) as Dictionary
			var mode: StringName = order_meta.get("mode", &"") as StringName
			if mode != &"":
				_host.emit_signal(&"order_mode_requested", mode)
		&"order_stop":
			_host.emit_signal(&"order_stop_requested")
		&"formation":
			var formation_tile: Dictionary = _host.get_tile_data(tile_id)
			var formation_meta: Dictionary = formation_tile.get("meta", {}) as Dictionary
			var formation: StringName = formation_meta.get("formation", &"") as StringName
			if formation != &"":
				_host.emit_signal(&"formation_selected", formation)
		&"stance":
			var stance_tile: Dictionary = _host.get_tile_data(tile_id)
			var stance_meta: Dictionary = stance_tile.get("meta", {}) as Dictionary
			var stance: StringName = stance_meta.get("stance", &"") as StringName
			if CombatStance.is_valid(stance):
				_host.emit_signal(&"stance_selected", stance)
		&"upgrade":
			var upgrade_tile: Dictionary = _host.get_tile_data(tile_id)
			var upgrade_meta: Dictionary = upgrade_tile.get("meta", {}) as Dictionary
			var upgrade_entity_id: int = int(
				upgrade_meta.get("building_entity_id", _host._upgrade_entity_id)
			)
			if upgrade_entity_id <= 0:
				upgrade_entity_id = int(_host._upgrade_entity_id)
			if upgrade_entity_id > 0:
				var option: Dictionary = _host._upgrade_tile_options.get(tile_id, {}) as Dictionary
				var target_id: StringName = option.get("target_id", &"") as StringName
				if target_id == &"":
					target_id = StringName(str(upgrade_meta.get("target_id", &"")))
				if target_id == &"" and tile_id == "upgrade":
					var primary: Dictionary = _host._upgrade_tile_options.get("upgrade", {}) as Dictionary
					target_id = primary.get("target_id", &"") as StringName
				_host.emit_signal(&"upgrade_requested", upgrade_entity_id)
				_host.emit_signal(&"upgrade_option_requested", upgrade_entity_id, target_id)
		&"unload_ship":
			var unload_tile: Dictionary = _host.get_tile_data(tile_id)
			var unload_meta: Dictionary = unload_tile.get("meta", {}) as Dictionary
			var unload_ship_id: int = int(unload_meta.get("ship_entity_id", _host._selection_ctx.get("entity_id", 0)))
			if unload_ship_id > 0:
				_host.emit_signal(&"ship_unload_requested", unload_ship_id)
		&"release_garrison":
			var release_tile: Dictionary = _host.get_tile_data(tile_id)
			var release_meta: Dictionary = release_tile.get("meta", {}) as Dictionary
			var release_host_id: int = int(release_meta.get("host_entity_id", _host._selection_ctx.get("building_entity_id", 0)))
			if release_host_id > 0:
				_host.emit_signal(&"garrison_release_requested", release_host_id)
		&"cancel_construction":
			var cancel_tile: Dictionary = _host.get_tile_data(tile_id)
			var cancel_meta: Dictionary = cancel_tile.get("meta", {}) as Dictionary
			var cancel_entity_id: int = int(cancel_meta.get("building_entity_id", _host._selection_ctx.get("building_entity_id", 0)))
			if cancel_entity_id > 0:
				_host.emit_signal(&"cancel_construction_requested", cancel_entity_id)
		&"cancel_production":
			var prod_tile: Dictionary = _host.get_tile_data(tile_id)
			var prod_meta: Dictionary = prod_tile.get("meta", {}) as Dictionary
			var prod_entity_id: int = int(prod_meta.get("building_entity_id", _host._selection_ctx.get("building_entity_id", 0)))
			if prod_entity_id > 0:
				_host.emit_signal(&"cancel_production_requested", prod_entity_id, int(prod_meta.get("index", -1)))
		&"cancel_research":
			var research_tile: Dictionary = _host.get_tile_data(tile_id)
			var research_meta: Dictionary = research_tile.get("meta", {}) as Dictionary
			var cancel_tech_id: StringName = StringName(str(research_meta.get("tech_id", _host._research_active_id)))
			if cancel_tech_id != &"":
				_host.emit_signal(&"cancel_research_requested", cancel_tech_id)
		&"cancel_upgrade":
			var upgrade_tile: Dictionary = _host.get_tile_data(tile_id)
			var upgrade_meta: Dictionary = upgrade_tile.get("meta", {}) as Dictionary
			var cancel_upgrade_entity_id: int = int(upgrade_meta.get("building_entity_id", _host._upgrade_entity_id))
			if cancel_upgrade_entity_id > 0:
				_host.emit_signal(&"cancel_upgrade_requested", cancel_upgrade_entity_id)
		&"repair":
			var repair_tile: Dictionary = _host.get_tile_data(tile_id)
			var repair_meta: Dictionary = repair_tile.get("meta", {}) as Dictionary
			var repair_entity_id: int = int(repair_meta.get("building_entity_id", 0))
			if repair_entity_id > 0:
				_host.emit_signal(&"repair_requested", repair_entity_id)

func _on_menu_tab_selected(tab_id: StringName) -> void:
	if tab_id == &"":
		return
	_host._active_tab = tab_id
	_host._on_menu_dirty()

func _ship_cargo_manifest_text(ship_entity_id: int) -> String:
	if ship_entity_id <= 0 or not _host._has_world_method(&"get_ship_cargo"):
		return ""
	var raw: Variant = _host._world_call(&"get_ship_cargo", [ship_entity_id])
	if not (raw is Array):
		return ""
	var counts: Dictionary = {}
	var order: Array[StringName] = []
	for entry: Variant in raw as Array:
		if not (entry is Dictionary):
			continue
		var unit_id: StringName = StringName(str((entry as Dictionary).get("unit_id", &"")))
		if unit_id == &"":
			continue
		if not counts.has(unit_id):
			counts[unit_id] = 0
			order.append(unit_id)
		counts[unit_id] = int(counts[unit_id]) + 1
	if order.is_empty():
		return ""
	var parts: Array[String] = []
	for unit_id: StringName in order:
		parts.append("%d × %s" % [int(counts[unit_id]), _host._unit_display_name(unit_id)])
	return "Inside: %s" % ", ".join(parts)

func _garrison_occupant_rows(entity_id: int) -> Array[Dictionary]:
	if entity_id <= 0 or not _host._has_world_method(&"get_garrison_occupants"):
		return []
	var raw: Variant = _host._world_call(&"get_garrison_occupants", [entity_id])
	if not (raw is Array):
		return []
	var counts: Dictionary = {}
	var order: Array[StringName] = []
	for entry: Variant in raw as Array:
		if not (entry is Dictionary):
			continue
		var unit_id: StringName = StringName(str((entry as Dictionary).get("unit_id", &"")))
		if unit_id == &"":
			continue
		if not counts.has(unit_id):
			counts[unit_id] = 0
			order.append(unit_id)
		counts[unit_id] = int(counts[unit_id]) + 1
	var rows: Array[Dictionary] = []
	for unit_id: StringName in order:
		rows.append({"unit_id": unit_id, "name": _host._unit_display_name(unit_id), "count": int(counts[unit_id])})
	return rows

func get_garrison_occupant_summary(building_entity_id: int) -> String:
	var rows: Array[Dictionary] = _garrison_occupant_rows(building_entity_id)
	var parts: Array[String] = []
	for row: Dictionary in rows:
		parts.append("%d × %s" % [int(row.get("count", 1)), str(row.get("name", "Unit"))])
	return ", ".join(parts)
