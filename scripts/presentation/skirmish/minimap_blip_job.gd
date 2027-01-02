extends RefCounted
## Incremental blip collection job for [SkirmishMinimap].
##
## Periodic 1 Hz minimap refreshes on 2,000+ entity mass battles are sliced
## across frames by [method step] so visible blips update without one large
## main-thread spike. [MinimapBlipCollector.collect_blips] runs the same job
## to completion synchronously for initial refreshes and tests.

var blips: Array[Dictionary] = []
var unit_count: int = 0
var finished: bool = false

var _minimap: SkirmishMinimap = null
var _selectables: Array = []
var _cursor: int = 0
var _relics_appended: bool = false
var _local_id: int = 0
var _map: Rect2 = Rect2()
var _bpos_x: float = 0.0
var _bpos_z: float = 0.0
var _bsize_x: float = 0.0
var _bsize_z: float = 0.0
var _mpos_x: float = 0.0
var _mpos_y: float = 0.0
var _inv_bsize_x: float = 0.0
var _inv_bsize_z: float = 0.0
var _grid: FogGrid = null
var _grid_ok: bool = false
var _allied: Array = []
var _selection_empty: bool = false
var _fog_rule_active: bool = false
var _entity_vis_callable: Callable = Callable()
var _exposed_callable: Callable = Callable()
var _pure_reveal_callable: Callable = Callable()
var _pos_exp_callable: Callable = Callable()
var _pos_vis_callable: Callable = Callable()
var _shape_unit_f: String = ""
var _shape_unit_e: String = ""
var _shape_bld_f: String = ""
var _shape_bld_e: String = ""
var _shape_res: String = ""
var _color_unit_f: Color = Color.WHITE
var _color_unit_e: Color = Color.WHITE
var _color_bld_f: Color = Color.WHITE
var _color_bld_e: Color = Color.WHITE


static func _as_bool(value: Variant, fallback: bool) -> bool:
	return bool(value) if value is bool else fallback


func _init(minimap: SkirmishMinimap) -> void:
	_minimap = minimap
	_setup()


func _setup() -> void:
	var minimap: SkirmishMinimap = _minimap
	if minimap._world == null or not is_instance_valid(minimap._world):
		finished = true
		return
	minimap._blip_fog_checked = true
	minimap._blip_fog_enabled = true
	if minimap._world.has_method("is_fog_enabled"):
		var fog_raw: Variant = minimap._world.call("is_fog_enabled")
		if fog_raw is bool:
			minimap._blip_fog_enabled = bool(fog_raw)
	minimap._blip_has_entity_vis = minimap._world.has_method("is_entity_visible_to")
	minimap._blip_has_explored = minimap._world.has_method("is_position_explored_to")
	minimap._blip_has_position_vis = minimap._world.has_method("is_position_visible_to")
	_entity_vis_callable = Callable(minimap._world, &"is_entity_visible_to") if minimap._blip_has_entity_vis else Callable()
	_exposed_callable = Callable(minimap._world, &"is_player_exposed") if minimap._world.has_method("is_player_exposed") else Callable()
	_pure_reveal_callable = Callable(minimap._world, &"is_pure_combat_reveal_active") if minimap._world.has_method("is_pure_combat_reveal_active") else Callable()
	_pos_exp_callable = Callable(minimap._world, &"is_position_explored_to") if minimap._blip_has_explored else Callable()
	_pos_vis_callable = Callable(minimap._world, &"is_position_visible_to") if minimap._blip_has_position_vis else Callable()
	if minimap._world.has_method("get_selectables"):
		var raw: Variant = minimap._world.call("get_selectables")
		if raw is Array:
			_selectables = raw as Array
	_local_id = minimap._local_player_id()
	var bounds: Rect2 = minimap._world_bounds()
	_map = minimap.get_map_rect()
	_bpos_x = bounds.position.x
	_bpos_z = bounds.position.y
	_bsize_x = bounds.size.x
	_bsize_z = bounds.size.y
	_mpos_x = _map.position.x
	_mpos_y = _map.position.y
	_inv_bsize_x = (_map.size.x / _bsize_x) if _bsize_x > 0.0 else 0.0
	_inv_bsize_z = (_map.size.y / _bsize_z) if _bsize_z > 0.0 else 0.0
	_grid = minimap._fog_grid if minimap._fog_grid != null and minimap._fog_grid.is_configured() else null
	_grid_ok = _grid != null
	if _local_id > 0 and minimap._world.has_method("get_allied_player_ids"):
		var raw_allied: Variant = minimap._world.call("get_allied_player_ids", _local_id)
		if raw_allied is Array:
			_allied = raw_allied as Array
	if minimap._selection != null and typeof(minimap._selection) == TYPE_OBJECT and is_instance_valid(minimap._selection):
		if minimap._selection.has_method("is_empty"):
			_selection_empty = bool(minimap._selection.call("is_empty"))
	_fog_rule_active = minimap._blip_fog_enabled and minimap._blip_has_entity_vis
	_shape_unit_f = AccessibilityPalette.minimap_blip_shape(&"unit", true)
	_shape_unit_e = AccessibilityPalette.minimap_blip_shape(&"unit", false)
	_shape_bld_f = AccessibilityPalette.minimap_blip_shape(&"building", true)
	_shape_bld_e = AccessibilityPalette.minimap_blip_shape(&"building", false)
	_shape_res = AccessibilityPalette.minimap_blip_shape(&"resource", false)
	_color_unit_f = AccessibilityPalette.minimap_blip_color(&"unit", true)
	_color_unit_e = AccessibilityPalette.minimap_blip_color(&"unit", false)
	_color_bld_f = AccessibilityPalette.minimap_blip_color(&"building", true)
	_color_bld_e = AccessibilityPalette.minimap_blip_color(&"building", false)


## Collects up to [param budget] selectables (<= 0 = all remaining). Returns
## true once the job has appended relics and finished.
func step(budget: int) -> bool:
	if finished:
		return true
	var total: int = _selectables.size()
	var end: int = total if budget <= 0 else mini(total, _cursor + budget)
	while _cursor < end:
		var entity: Variant = _selectables[_cursor]
		_cursor += 1
		_process_entity(entity)
	if _cursor < total:
		return false
	if not _relics_appended:
		_relics_appended = true
		blips.append_array(MinimapRelicBlips.collect_blips(
			_minimap._world, _local_id, Callable(_minimap, "world_to_minimap")
		))
	finished = true
	return true


func _process_entity(entity: Variant) -> void:
	if not _minimap._is_valid_object(entity):
		return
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
			return
		kind = &"unit"
		owner_id = unit.owner_player_id
		world_pos = unit.position
		selected = false if _selection_empty else unit._selected
		typed = true
		unit_count += 1
	elif entity is ResourceNodeEntity:
		var node: ResourceNodeEntity = entity as ResourceNodeEntity
		if not node.is_alive():
			return
		kind = &"resource"
		owner_id = node.owner_player_id
		world_pos = node.position
		resource_kind = node.resource_kind
		selected = false if _selection_empty else node._selected
		typed = true
	elif entity is BuildingEntity:
		var building: BuildingEntity = entity as BuildingEntity
		if not building.is_alive():
			return
		kind = &"building"
		owner_id = building.owner_player_id
		world_pos = building.position
		selected = false if _selection_empty else building._selected
		typed = true
	if not typed:
		if entity.has_method("is_alive") and not bool(entity.call("is_alive")):
			return
		var entity_kind: StringName = StringName(entity.get_entity_kind())
		if entity_kind == &"unit":
			kind = &"unit"
			unit_count += 1
		elif entity_kind == &"building":
			kind = &"building"
		elif entity_kind == &"resource_node":
			kind = &"resource"
		else:
			return
		var owner_value: Variant = entity.get("owner_player_id")
		if owner_value != null:
			owner_id = int(owner_value)
		if entity is Node3D:
			world_pos = (entity as Node3D).position
	if _fog_rule_active and _local_id > 0 and owner_id != _local_id:
		var visible_blip: bool = true
		if owner_id > 0:
			if _allied.has(owner_id):
				visible_blip = true
			elif kind == &"building" and (
				(
					_exposed_callable.is_valid()
					and bool(_exposed_callable.call(owner_id))
				) or (
					_pure_reveal_callable.is_valid()
					and bool(_pure_reveal_callable.call())
				)
			):
				visible_blip = true
			elif _grid_ok:
				visible_blip = _grid.is_visible_at(world_pos)
			else:
				visible_blip = _as_bool(_entity_vis_callable.call(_local_id, entity), true)
		elif _grid_ok:
			if FogVisibilityPresenter.is_live_animal_entity(entity):
				visible_blip = _grid.is_visible_at(world_pos)
			else:
				visible_blip = _grid.is_explored_at(world_pos)
		else:
			if FogVisibilityPresenter.is_live_animal_entity(entity):
				visible_blip = _as_bool(_entity_vis_callable.call(_local_id, entity), false)
			else:
				var discovered: bool = _pos_exp_callable.is_valid() and _as_bool(_pos_exp_callable.call(_local_id, world_pos), false)
				if not discovered and _pos_vis_callable.is_valid():
					discovered = _as_bool(_pos_vis_callable.call(_local_id, world_pos), false)
				visible_blip = discovered if (_pos_exp_callable.is_valid() or _pos_vis_callable.is_valid()) else true
		if not visible_blip:
			return
	elif _fog_rule_active and _local_id <= 0:
		if _entity_vis_callable.is_valid() and not _as_bool(_entity_vis_callable.call(_local_id, entity), true):
			return
	var minimap_pos: Vector2
	if _bsize_x > 0.0 and _bsize_z > 0.0 and is_finite(world_pos.x) and is_finite(world_pos.z):
		minimap_pos = Vector2(
			clampf(_mpos_x + (world_pos.x - _bpos_x) * _inv_bsize_x, _mpos_x, _map.end.x),
			clampf(_mpos_y + (world_pos.z - _bpos_z) * _inv_bsize_z, _mpos_y, _map.end.y)
		)
	else:
		minimap_pos = Vector2.ZERO
	if not typed:
		selected = false if _selection_empty else _minimap._is_blip_selected(entity)
	elif not _selection_empty and selected:
		selected = _minimap._is_blip_selected(entity) or selected
	var friendly: bool = owner_id == _local_id
	if kind == &"unit":
		blips.append({"kind": kind, "owner": owner_id, "world_position": world_pos, "minimap_position": minimap_pos, "selected": selected, "friendly": friendly, "cue_shape": _shape_unit_f if friendly else _shape_unit_e, "cue_color": _color_unit_f if friendly else _color_unit_e})
	elif kind == &"building":
		blips.append({"kind": kind, "owner": owner_id, "world_position": world_pos, "minimap_position": minimap_pos, "selected": selected, "friendly": friendly, "cue_shape": _shape_bld_f if friendly else _shape_bld_e, "cue_color": _color_bld_f if friendly else _color_bld_e})
	else:
		if not typed:
			var raw_kind: Variant = entity.get("resource_kind")
			resource_kind = StringName(str(raw_kind)) if raw_kind != null else &""
		blips.append({"kind": kind, "owner": owner_id, "world_position": world_pos, "minimap_position": minimap_pos, "selected": selected, "friendly": friendly, "cue_shape": _shape_res, "resource_kind": resource_kind})
