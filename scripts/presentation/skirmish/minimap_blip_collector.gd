class_name MinimapBlipCollector
extends RefCounted
## Typed selectable-to-blip collector for [SkirmishMinimap].
##
## Split out to keep the minimap script inside the 1000-line budget and to give
## the 2,000-entity mass-battle refresh a typed fast path (direct unit/building/
## resource field reads, cached palette lookups) while preserving the generic
## duck-typed fallback for tests and networked wrappers.

static func _as_bool(value: Variant, fallback: bool) -> bool:
	return bool(value) if value is bool else fallback


static func collect_blips(minimap: SkirmishMinimap) -> Array[Dictionary]:
	var blips: Array[Dictionary] = []
	minimap._world_unit_count = 0
	if minimap._world == null or not is_instance_valid(minimap._world):
		return blips
	minimap._blip_fog_checked = true
	minimap._blip_fog_enabled = true
	if minimap._world.has_method("is_fog_enabled"):
		var fog_raw: Variant = minimap._world.call("is_fog_enabled")
		if fog_raw is bool:
			minimap._blip_fog_enabled = bool(fog_raw)
	minimap._blip_has_entity_vis = minimap._world.has_method("is_entity_visible_to")
	minimap._blip_has_explored = minimap._world.has_method("is_position_explored_to")
	minimap._blip_has_position_vis = minimap._world.has_method("is_position_visible_to")
	var entity_vis_callable: Callable = Callable(minimap._world, &"is_entity_visible_to") if minimap._blip_has_entity_vis else Callable()
	var pos_exp_callable: Callable = Callable(minimap._world, &"is_position_explored_to") if minimap._blip_has_explored else Callable()
	var pos_vis_callable: Callable = Callable(minimap._world, &"is_position_visible_to") if minimap._blip_has_position_vis else Callable()
	var selectables: Array = []
	if minimap._world.has_method("get_selectables"):
		var raw: Variant = minimap._world.call("get_selectables")
		if raw is Array:
			selectables = raw as Array
	var local_id: int = minimap._local_player_id()
	var bounds: Rect2 = minimap._world_bounds()
	var map: Rect2 = minimap.get_map_rect()
	var bpos_x: float = bounds.position.x
	var bpos_z: float = bounds.position.y
	var bsize_x: float = bounds.size.x
	var bsize_z: float = bounds.size.y
	var mpos_x: float = map.position.x
	var mpos_y: float = map.position.y
	var msize_x: float = map.size.x
	var msize_y: float = map.size.y
	var inv_bsize_x: float = (msize_x / bsize_x) if bsize_x > 0.0 else 0.0
	var inv_bsize_z: float = (msize_y / bsize_z) if bsize_z > 0.0 else 0.0
	var grid: FogGrid = minimap._fog_grid if minimap._fog_grid != null and minimap._fog_grid.is_configured() else null
	var grid_ok: bool = grid != null
	var allied: Array = []
	if local_id > 0 and minimap._world.has_method("get_allied_player_ids"):
		var raw_allied: Variant = minimap._world.call("get_allied_player_ids", local_id)
		if raw_allied is Array:
			allied = raw_allied as Array
	var selection_empty: bool = false
	if minimap._selection != null and typeof(minimap._selection) == TYPE_OBJECT and is_instance_valid(minimap._selection):
		if minimap._selection.has_method("is_empty"):
			selection_empty = bool(minimap._selection.call("is_empty"))
	var fog_rule_active: bool = minimap._blip_fog_enabled and minimap._blip_has_entity_vis
	var shape_unit_f: String = AccessibilityPalette.minimap_blip_shape(&"unit", true)
	var shape_unit_e: String = AccessibilityPalette.minimap_blip_shape(&"unit", false)
	var shape_bld_f: String = AccessibilityPalette.minimap_blip_shape(&"building", true)
	var shape_bld_e: String = AccessibilityPalette.minimap_blip_shape(&"building", false)
	var shape_res: String = AccessibilityPalette.minimap_blip_shape(&"resource", false)
	var color_unit_f: Color = AccessibilityPalette.minimap_blip_color(&"unit", true)
	var color_unit_e: Color = AccessibilityPalette.minimap_blip_color(&"unit", false)
	var color_bld_f: Color = AccessibilityPalette.minimap_blip_color(&"building", true)
	var color_bld_e: Color = AccessibilityPalette.minimap_blip_color(&"building", false)

	for entity: Variant in selectables:
		if not minimap._is_valid_object(entity):
			continue
		var kind: StringName = &""
		var owner_id: int = 0
		var world_pos := Vector3.ZERO
		var resource_kind: StringName = &""
		var selected: bool = false
		var typed: bool = false
		if entity is SkirmishUnitEntity:
			var unit: SkirmishUnitEntity = entity as SkirmishUnitEntity
			var ustate: UnitState = unit._state
			if ustate == null or not ustate._is_alive:
				continue
			kind = &"unit"
			owner_id = unit.owner_player_id
			world_pos = unit.position
			selected = false if selection_empty else unit._selected
			typed = true
			minimap._world_unit_count += 1
		elif entity is ResourceNodeEntity:
			var node: ResourceNodeEntity = entity as ResourceNodeEntity
			if not node.is_alive():
				continue
			kind = &"resource"
			owner_id = node.owner_player_id
			world_pos = node.position
			resource_kind = node.resource_kind
			selected = false if selection_empty else node._selected
			typed = true
		elif entity is BuildingEntity:
			var building: BuildingEntity = entity as BuildingEntity
			if not building.is_alive():
				continue
			kind = &"building"
			owner_id = building.owner_player_id
			world_pos = building.position
			selected = false if selection_empty else building._selected
			typed = true
		if not typed:
			if entity.has_method("is_alive") and not bool(entity.call("is_alive")):
				continue
			var entity_kind: StringName = StringName(entity.get_entity_kind())
			if entity_kind == &"unit":
				kind = &"unit"
				minimap._world_unit_count += 1
			elif entity_kind == &"building":
				kind = &"building"
			elif entity_kind == &"resource_node":
				kind = &"resource"
			else:
				continue
			var owner_value: Variant = entity.get("owner_player_id")
			if owner_value != null:
				owner_id = int(owner_value)
			if entity is Node3D:
				world_pos = (entity as Node3D).position
		if fog_rule_active and local_id > 0 and owner_id != local_id:
			var visible_blip: bool = true
			if owner_id > 0:
				if allied.has(owner_id):
					visible_blip = true
				elif grid_ok:
					visible_blip = grid.is_visible_at(world_pos)
				else:
					visible_blip = _as_bool(entity_vis_callable.call(local_id, entity), true)
			elif grid_ok:
				if FogVisibilityPresenter.is_live_animal_entity(entity):
					visible_blip = grid.is_visible_at(world_pos)
				else:
					visible_blip = grid.is_explored_at(world_pos)
			else:
				if FogVisibilityPresenter.is_live_animal_entity(entity):
					visible_blip = _as_bool(entity_vis_callable.call(local_id, entity), false)
				else:
					var discovered: bool = pos_exp_callable.is_valid() and _as_bool(pos_exp_callable.call(local_id, world_pos), false)
					if not discovered and pos_vis_callable.is_valid():
						discovered = _as_bool(pos_vis_callable.call(local_id, world_pos), false)
					visible_blip = discovered if (pos_exp_callable.is_valid() or pos_vis_callable.is_valid()) else true
			if not visible_blip:
				continue
		elif fog_rule_active and local_id <= 0:
			if not _as_bool(entity_vis_callable.call(local_id, entity), true) if entity_vis_callable.is_valid() else true:
				continue
		var minimap_pos: Vector2
		if bsize_x > 0.0 and bsize_z > 0.0 and is_finite(world_pos.x) and is_finite(world_pos.z):
			minimap_pos = Vector2(
				clampf(mpos_x + (world_pos.x - bpos_x) * inv_bsize_x, mpos_x, map.end.x),
				clampf(mpos_y + (world_pos.z - bpos_z) * inv_bsize_z, mpos_y, map.end.y)
			)
		else:
			minimap_pos = Vector2.ZERO
		if not typed:
			selected = false if selection_empty else minimap._is_blip_selected(entity)
		elif not selection_empty and selected:
			selected = minimap._is_blip_selected(entity) or selected
		var friendly: bool = owner_id == local_id
		if kind == &"unit":
			blips.append({"kind": kind, "owner": owner_id, "world_position": world_pos, "minimap_position": minimap_pos, "selected": selected, "friendly": friendly, "cue_shape": shape_unit_f if friendly else shape_unit_e, "cue_color": color_unit_f if friendly else color_unit_e})
		elif kind == &"building":
			blips.append({"kind": kind, "owner": owner_id, "world_position": world_pos, "minimap_position": minimap_pos, "selected": selected, "friendly": friendly, "cue_shape": shape_bld_f if friendly else shape_bld_e, "cue_color": color_bld_f if friendly else color_bld_e})
		else:
			if not typed:
				var raw_kind: Variant = entity.get("resource_kind")
				resource_kind = StringName(str(raw_kind)) if raw_kind != null else &""
			blips.append({"kind": kind, "owner": owner_id, "world_position": world_pos, "minimap_position": minimap_pos, "selected": selected, "friendly": friendly, "cue_shape": shape_res, "resource_kind": resource_kind})
	blips.append_array(MinimapRelicBlips.collect_blips(minimap._world, local_id, Callable(minimap, "world_to_minimap")))
	return blips
