class_name MatchOrderPresenter
extends RefCounted
## Presentation-side RTS command layer: order queue strip projection, local
## formation/stance/queue forwarding, under-attack alerts and rally flag sync.
## Presentation-only: world requests validate ownership and state authoritatively.


static func selected_own_unit_ids(
	selection: SkirmishSelection, local_player_id: int
) -> Array[int]:
	var ids: Array[int] = []
	if selection == null:
		return ids
	for value: Variant in selection.get_owned_unit_ids(local_player_id):
		ids.append(int(value))
	ids.sort()
	return ids


## Pushes the first non-empty pending order queue among the selected own units
## to the HUD strip and highlights the current group formation.
static func refresh_order_queue_strip(
	hud: SkirmishHud,
	world: Object,
	selection: SkirmishSelection,
	match_over: bool,
	local_player_id: int
) -> void:
	if hud == null or world == null or not is_instance_valid(world):
		return
	if match_over or selection == null:
		hud.set_order_queue_entries([], "")
		return
	var ids: Array[int] = selected_own_unit_ids(selection, local_player_id)
	if ids.is_empty():
		hud.set_order_queue_entries([], "")
		return
	if world.has_method("get_formation_for_units"):
		var formation_raw: Variant = world.call("get_formation_for_units", ids)
		if formation_raw is StringName or formation_raw is String:
			hud.set_current_formation(StringName(str(formation_raw)))
	if not world.has_method("get_order_queue"):
		hud.set_order_queue_entries([], "")
		return
	for unit_id: int in ids:
		var raw_entries: Variant = world.call("get_order_queue", unit_id)
		if not (raw_entries is Array) or (raw_entries as Array).is_empty():
			continue
		var enriched: Array[Dictionary] = []
		for raw_entry: Variant in raw_entries as Array:
			if not (raw_entry is Dictionary):
				continue
			var entry: Dictionary = (raw_entry as Dictionary).duplicate(true)
			if StringName(str(entry.get("type", &""))) == &"attack":
				var target_id: int = int(entry.get("target_id", 0))
				var target: Variant = (
					world.call("get_entity_by_id", target_id)
					if world.has_method("get_entity_by_id") else null
				)
				if target != null and is_instance_valid(target) and target.has_method("get_display_name"):
					entry["target_label"] = str(target.call("get_display_name"))
			enriched.append(entry)
		var unit_label: String = ""
		var unit: Variant = (
			world.call("get_unit_by_id", unit_id)
			if world.has_method("get_unit_by_id") else null
		)
		if unit != null and is_instance_valid(unit) and unit.has_method("get_display_name"):
			unit_label = str(unit.call("get_display_name"))
		hud.set_order_queue_entries(enriched, unit_label)
		return
	hud.set_order_queue_entries([], "")


## Forwards a formation preference request; returns true when the HUD should refresh.
static func apply_formation(
	world: Object,
	selection: SkirmishSelection,
	hud: SkirmishHud,
	match_over: bool,
	local_player_id: int,
	formation: StringName
) -> bool:
	if match_over or world == null or not is_instance_valid(world):
		return false
	if not world.has_method("set_formation_preference"):
		return false
	var ids: Array[int] = selected_own_unit_ids(selection, local_player_id)
	if ids.is_empty():
		if hud != null:
			hud.show_feedback("Select your own units first.", true)
		return false
	if bool(world.call("set_formation_preference", local_player_id, ids, formation)):
		if hud != null:
			hud.set_current_formation(formation)
	return true


## Forwards a stance request; returns true when the HUD should refresh.
static func apply_stance(
	world: Object,
	selection: SkirmishSelection,
	hud: SkirmishHud,
	match_over: bool,
	local_player_id: int,
	stance: StringName
) -> bool:
	if match_over or world == null or not is_instance_valid(world):
		return false
	if not CombatStance.is_valid(stance):
		return false
	if not world.has_method("request_set_stance"):
		if hud != null:
			hud.show_feedback("Stances are not available in this match.", true)
		return false
	var ids: Array[int] = selected_own_unit_ids(selection, local_player_id)
	if ids.is_empty():
		if hud != null:
			hud.show_feedback("Select your own units first.", true)
		return false
	var ok: bool = bool(world.call("request_set_stance", local_player_id, ids, stance))
	if hud != null:
		if ok:
			hud.show_feedback(
				"Stance: %s." % CombatStance.get_display_name(stance), false
			)
		else:
			hud.show_feedback("Stance could not be changed.", true)
	return true


## Cancels one queued order or clears the whole queue; returns true to refresh.
static func cancel_or_clear_queue(
	world: Object,
	selection: SkirmishSelection,
	match_over: bool,
	local_player_id: int,
	clear_all: bool,
	index: int
) -> bool:
	if match_over or world == null or not is_instance_valid(world):
		return false
	var ids: Array[int] = selected_own_unit_ids(selection, local_player_id)
	if ids.is_empty():
		return false
	if clear_all:
		if world.has_method("clear_order_queue"):
			world.call("clear_order_queue", local_player_id, ids)
	elif world.has_method("cancel_queued_order"):
		world.call("cancel_queued_order", local_player_id, ids, index)
	return true


static func show_under_attack_alert(
	world: Object,
	hud: SkirmishHud,
	match_over: bool,
	local_player_id: int,
	player_id: int,
	entity_id: int,
	position: Vector3,
	severity: StringName
) -> void:
	if player_id != local_player_id or match_over or hud == null:
		return
	var entity_name: String = ""
	var entity: Variant = null
	if world != null and world.has_method("get_entity_by_id"):
		entity = world.call("get_entity_by_id", entity_id)
	if entity != null and is_instance_valid(entity) and entity.has_method("get_display_name"):
		entity_name = str(entity.call("get_display_name"))
	hud.show_under_attack_alert(position, severity, entity_name)
	var minimap: SkirmishMinimap = hud.get_minimap()
	if minimap != null:
		var color: Color = (
			SkirmishMinimap.COLOR_PING_BUILDING if severity == &"building"
			else SkirmishMinimap.COLOR_PING_UNIT
		)
		minimap.add_ping(position, color, SkirmishMinimap.PING_DEFAULT_DURATION, severity)


static func refresh_rally_marker(
	rally_marker: SkirmishRallyMarker,
	world: Object,
	selection: SkirmishSelection,
	match_over: bool,
	local_player_id: int
) -> void:
	if rally_marker == null:
		return
	if match_over or selection == null or world == null or not is_instance_valid(world):
		rally_marker.hide_marker()
		return
	if not world.has_method("has_rally_point") or not world.has_method("get_rally_point"):
		rally_marker.hide_marker()
		return
	var team_color: Color = TeamColors.get_team_color(local_player_id)
	for building: Variant in selection.get_owned_buildings(local_player_id):
		if (
			building == null or typeof(building) != TYPE_OBJECT
			or not is_instance_valid(building)
		):
			continue
		if not bool(building.call("is_alive")) or not bool(building.call("is_constructed")):
			continue
		if not SkirmishOrderRouter.is_production_building(building):
			continue
		var entity_id: int = int(building.get("entity_id"))
		if not bool(world.call("has_rally_point", entity_id)):
			continue
		var raw: Variant = world.call("get_rally_point", entity_id)
		if raw is Vector3 and (raw as Vector3).is_finite():
			rally_marker.show_at(raw as Vector3, team_color, entity_id)
			return
	rally_marker.hide_marker()
