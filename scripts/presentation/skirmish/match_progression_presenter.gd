class_name MatchProgressionPresenter
extends RefCounted
## Projects authoritative age/research state into [SkirmishHud] view models.
## Presentation-only: reads duck-typed world getters and keeps the last
## rendered research signature so unchanged HUD refreshes stay cheap.

const QUERIES: GDScript = preload("res://scripts/presentation/skirmish/match_presentation_queries.gd")

var _research_snapshot_signature: String = ""
var _age_snapshot_signature: String = ""


func sync(
	hud: SkirmishHud,
	world: Object,
	local_player_id: int,
	resources: Dictionary,
	population: Dictionary,
	force: bool = false
) -> void:
	if hud == null:
		return
	var current_age: Variant = QUERIES.world_call(world, &"get_current_age_definition", [local_player_id])
	var next_age: Variant = QUERIES.world_call(world, &"get_next_age_definition", [local_player_id])
	var current_age_id: StringName = &"age.outpost"
	var current_age_name: String = "Outpost Age"
	if current_age != null:
		current_age_id = StringName(str(current_age.get("age_id")))
		var parsed_name: String = str(current_age.get("display_name")).strip_edges()
		if not parsed_name.is_empty():
			current_age_name = parsed_name
	var next_age_name: String = ""
	var next_age_id: StringName = &""
	if next_age != null:
		next_age_name = str(next_age.get("display_name")).strip_edges()
		next_age_id = StringName(str(next_age.get("age_id")))
	var advancing_raw: Variant = QUERIES.world_call(world, &"is_advancing_age", [local_player_id])
	var age_advancing: bool = advancing_raw is bool and bool(advancing_raw)
	var progress_raw: Variant = QUERIES.world_call(world, &"get_age_advance_progress", [local_player_id])
	var age_progress: float = 0.0
	if progress_raw is float or progress_raw is int:
		age_progress = clampf(float(progress_raw), 0.0, 1.0)
	var remaining_raw: Variant = QUERIES.world_call(world, &"get_age_advance_remaining", [local_player_id])
	var age_remaining: float = 0.0
	if remaining_raw is float or remaining_raw is int:
		age_remaining = maxf(float(remaining_raw), 0.0)
	var cost_raw: Variant = QUERIES.world_call(world, &"get_age_advance_cost", [local_player_id])
	var age_cost: Dictionary = cost_raw as Dictionary if cost_raw is Dictionary else {}
	var cost_text: String = ""
	if next_age != null:
		cost_text = SkirmishHudFormat.format_cost(age_cost)
	var can_raw: Variant = QUERIES.world_call(world, &"can_advance_age", [local_player_id])
	var can_advance: bool = can_raw is Dictionary and bool((can_raw as Dictionary).get("ok", false))
	var reason: StringName = &"ok"
	if can_raw is Dictionary:
		reason = StringName(str((can_raw as Dictionary).get("reason", &"ok")))
	var age_block: String = ""
	if not can_advance and next_age != null:
		age_block = _age_block_text(world, reason, next_age as Variant)
	var age_host_raw: Variant = QUERIES.world_call(world, &"get_age_host_building_id", [local_player_id])
	var age_signature: String = "%s|%s|%s|%s|%s|%s|%.3f|%.1f|%s|%s|%s|%s|%s" % [
		current_age_id, current_age_name, next_age_id, next_age_name,
		str(age_advancing), str(age_cost), age_progress, age_remaining,
		cost_text, str(can_advance), age_block, str(age_host_raw), str(next_age != null),
	]
	if force or age_signature != _age_snapshot_signature:
		_age_snapshot_signature = age_signature
		hud.update_age_status({
			"current_age_id": current_age_id,
			"current_age_name": current_age_name,
			"next_age_id": next_age_id,
			"next_age_name": next_age_name,
			"advancing": age_advancing,
			"progress": age_progress,
			"remaining": age_remaining,
			"cost": age_cost,
			"cost_text": cost_text,
			"can_advance": can_advance,
			"block_reason_text": age_block,
			"advance_visible": next_age != null,
			"host_building_id": StringName(str(age_host_raw)) if age_host_raw != null else &"",
		})
	_sync_research_snapshot(
		hud, world, local_player_id, resources, population, current_age_name, next_age_name,
		age_advancing, age_progress, age_remaining, cost_text, can_advance,
		age_block, force
	)


static func _age_block_text(world: Object, reason: StringName, next_age: Variant) -> String:
	match reason:
		&"not_enough_resources":
			return "Not enough resources"
		&"missing_building":
			if next_age != null:
				var required_raw: Variant = next_age.get("required_buildings")
				if required_raw is Array and not (required_raw as Array).is_empty():
					var names: Array[String] = []
					for building_id: Variant in required_raw as Array:
						names.append(
							QUERIES.building_display_name(world, StringName(str(building_id)))
						)
					return "Requires %s" % ", ".join(names)
				var min_buildings: int = int(next_age.get("min_buildings"))
				if min_buildings > 0:
					return "Requires %d completed buildings" % min_buildings
			return SkirmishHudFormat.describe_reason(reason).trim_suffix(".")
	return SkirmishHudFormat.describe_reason(reason).trim_suffix(".")


static func _research_block_text(
	world: Object, reason: StringName, tech_id: StringName, definition: Variant
) -> String:
	match reason:
		&"missing_building":
			if definition != null:
				var required_raw: Variant = definition.get("required_building")
				var required_id: StringName = (
					StringName(str(required_raw)) if required_raw != null else &""
				)
				if required_id != &"":
					return "Requires %s" % QUERIES.building_display_name(world, required_id)
			return "Required building missing"
		&"missing_prerequisite":
			if definition != null:
				var prerequisites: Variant = definition.get("prerequisite_techs")
				if prerequisites is Array and not (prerequisites as Array).is_empty():
					var names: Array[String] = []
					for prereq: Variant in prerequisites as Array:
						var prereq_id: StringName = StringName(str(prereq))
						var prereq_def: Variant = QUERIES.world_call(
							world, &"get_technology_definition", [prereq_id]
						)
						if prereq_def != null:
							var prereq_name: String = str(
								prereq_def.get("display_name")
							).strip_edges()
							names.append(
								prereq_name if not prereq_name.is_empty() else String(prereq_id)
							)
						else:
							names.append(String(prereq_id))
					return "Requires %s" % ", ".join(names)
			return "Prerequisites not met"
		&"age_locked":
			var unlocking_age: Variant = QUERIES.world_call(
				world, &"get_unlocking_age_definition", [tech_id]
			)
			if unlocking_age != null:
				var age_name: String = str(unlocking_age.get("display_name")).strip_edges()
				if not age_name.is_empty():
					return "Requires %s" % age_name
			return "Requires a later age"
	return SkirmishHudFormat.describe_reason(reason).trim_suffix(".")


func _sync_research_snapshot(
	hud: SkirmishHud,
	world: Object,
	local_player_id: int,
	resources: Dictionary,
	population: Dictionary,
	current_age_name: String,
	next_age_name: String,
	age_advancing: bool,
	age_progress: float,
	age_remaining: float,
	cost_text: String,
	can_advance: bool,
	age_block: String,
	force: bool = false
) -> void:
	var age_status: String = "Current age: %s" % current_age_name
	if age_advancing:
		age_status += "  ·  Advancing to %s — %d%% (%ds left)" % [
			next_age_name if not next_age_name.is_empty() else "next age",
			int(round(age_progress * 100.0)), int(ceil(age_remaining)),
		]
	elif next_age_name.is_empty():
		age_status += "  ·  Highest age reached."
	else:
		age_status += "  ·  Next: %s (%s)" % [
			next_age_name, cost_text if not cost_text.is_empty() else "free",
		]
		if not can_advance and not age_block.is_empty():
			age_status += "  ·  %s" % age_block
	var tech_ids_raw: Variant = QUERIES.world_call(world, &"get_technology_ids", [])
	var tech_ids: Array = tech_ids_raw as Array if tech_ids_raw is Array else []
	var researched_raw: Variant = QUERIES.world_call(
		world, &"get_researched_technologies", [local_player_id]
	)
	var researched: Array = researched_raw as Array if researched_raw is Array else []
	var active_raw: Variant = QUERIES.world_call(world, &"get_active_research", [local_player_id])
	var active_id: StringName = StringName(str(active_raw)) if active_raw != null else &""
	var active_progress_raw: Variant = QUERIES.world_call(
		world, &"get_research_progress", [local_player_id]
	)
	var active_progress: float = (
		clampf(float(active_progress_raw), 0.0, 1.0)
		if (active_progress_raw is float or active_progress_raw is int) else 0.0
	)
	var active_remaining_raw: Variant = QUERIES.world_call(
		world, &"get_research_remaining", [local_player_id]
	)
	var active_remaining: float = (
		maxf(float(active_remaining_raw), 0.0)
		if (active_remaining_raw is float or active_remaining_raw is int) else 0.0
	)
	var building_sig_parts: Array[String] = []
	var buildings_raw: Variant = QUERIES.world_call(world, &"get_buildings", [local_player_id])
	if buildings_raw is Array:
		for raw_b: Variant in buildings_raw as Array:
			if raw_b != null and (raw_b is Object) and is_instance_valid(raw_b as Object):
				var b_obj: Object = raw_b as Object
				var b_status: String = ""
				if b_obj.has_method("is_constructed"):
					b_status = "1" if bool(b_obj.call("is_constructed")) else "0"
				var b_def: Variant = b_obj.get("definition")
				var b_id: String = (
					str(b_def.get("building_id"))
					if b_def != null and (b_def is Object) else "?"
				)
				building_sig_parts.append("%d:%s:%s" % [
					int(b_obj.get("entity_id")), b_id, b_status,
				])
	var research_sig: String = "%s|%s|%s|%s|%s|%s|%s|%s|%s" % [
		age_status, str(tech_ids), str(researched), str(active_id),
		"%.3f" % active_progress, "%.1f" % active_remaining,
		str(resources), str(population), ",".join(building_sig_parts),
	]
	if not force and research_sig == _research_snapshot_signature:
		return
	_research_snapshot_signature = research_sig
	var active_name: String = ""
	var entries: Array[Dictionary] = []
	for raw_tech_id: Variant in tech_ids:
		var tech_id: StringName = StringName(str(raw_tech_id))
		var definition: Variant = QUERIES.world_call(
			world, &"get_technology_definition", [tech_id]
		)
		if definition == null:
			continue
		var display_name: String = str(definition.get("display_name")).strip_edges()
		if display_name.is_empty():
			display_name = String(tech_id)
		var description: String = str(definition.get("description")).strip_edges()
		var age_def: Variant = QUERIES.world_call(
			world, &"get_unlocking_age_definition", [tech_id]
		)
		var entry_age_name: String = "Other"
		var age_order: int = 99
		if age_def != null:
			var parsed_age_name: String = str(age_def.get("display_name")).strip_edges()
			if not parsed_age_name.is_empty():
				entry_age_name = parsed_age_name
			age_order = int(age_def.get("order"))
		var cost_raw: Variant = (
			definition.call("get_cost") if definition.has_method("get_cost") else {}
		)
		var cost_dict: Dictionary = cost_raw as Dictionary if cost_raw is Dictionary else {}
		var cost_label: String = SkirmishHudFormat.format_compact_cost(cost_dict)
		var status: StringName = &"locked"
		var status_text: String = ""
		if researched.has(raw_tech_id) or researched.has(tech_id) or researched.has(String(tech_id)):
			status = &"researched"
			status_text = "Researched"
		elif tech_id == active_id:
			status = &"active"
			status_text = "Researching — %d%% (%ds left)" % [
				int(round(active_progress * 100.0)), int(ceil(active_remaining)),
			]
			active_name = display_name
		else:
			var can_raw: Variant = QUERIES.world_call(world, &"can_research", [local_player_id, tech_id])
			var can_research: bool = (
				can_raw is Dictionary and bool((can_raw as Dictionary).get("ok", false))
			)
			if can_research:
				status = &"available"
				status_text = "Available — click to research"
			else:
				status = &"locked"
				var reason: StringName = &"locked"
				if can_raw is Dictionary:
					reason = StringName(str((can_raw as Dictionary).get("reason", &"locked")))
				status_text = _research_block_text(world, reason, tech_id, definition)
		var host_raw: Variant = QUERIES.world_call(
			world, &"get_technology_host_building_id", [tech_id]
		)
		var host_building_id: StringName = (
			StringName(str(host_raw)) if host_raw != null else &""
		)
		if host_building_id == &"":
			var required_raw: Variant = definition.get("required_building")
			host_building_id = (
				StringName(str(required_raw)) if required_raw != null else &""
			)
		entries.append({
			"tech_id": tech_id,
			"display_name": display_name,
			"description": description,
			"cost": cost_dict.duplicate(),
			"cost_text": cost_label,
			"status": status,
			"status_text": status_text,
			"host_building_id": host_building_id,
			"age_name": entry_age_name,
			"age_order": age_order,
			"tier": int(definition.get("tier")),
			"icon_key": tech_id,
		})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ah: String = str(a.get("host_building_id", &""))
		var bh: String = str(b.get("host_building_id", &""))
		if ah != bh:
			return ah < bh
		var aa: int = int(a.get("age_order", 99))
		var ba: int = int(b.get("age_order", 99))
		if aa != ba:
			return aa < ba
		var at: int = int(a.get("tier", 1))
		var bt: int = int(b.get("tier", 1))
		if at != bt:
			return at < bt
		return String(a.get("tech_id", &"")) < String(b.get("tech_id", &""))
	)
	hud.update_research_snapshot({
		"age_status_text": age_status,
		"active_id": active_id,
		"active_name": active_name,
		"active_progress": active_progress,
		"active_remaining": active_remaining,
		"entries": entries,
	})
