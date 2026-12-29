class_name NetworkHudWorld
extends NetworkHudWorldRules
## Wrapper lifecycle + duck-typed entity queries for the networked skirmish HUD
## adapter. Creates/updates/frees [NetworkHudEntity] wrappers from the mirrored
## snapshot entries/resources, keeps their positions synced to the interpolated
## presentation for minimap blips and exposes get_units/get_buildings/... .

var _rpg_relic_definitions: Dictionary = {}
var _rpg_ability_library: Dictionary = {}
var _rpg_ability_trees: Dictionary = {}
var _relic_visual_layer: RelicPickupVisualLayer = null


# --- Mirror reconciliation ------------------------------------------------------

## Reconciles wrapper nodes with the latest mirrored entities and resource nodes.
func sync_from_mirror() -> void:
	if _mirror == null:
		return
	var seen_entities: Dictionary = {}
	for entry: Dictionary in _mirror.get_entities():
		var entity_id: int = int(entry.get("id", 0))
		if entity_id <= 0:
			continue
		seen_entities[entity_id] = true
		var definition: Resource = NetworkMatchMirror.definition_for_entity(entry)
		var wrapper: NetworkHudEntity = _find_wrapper(entity_id)
		if wrapper == null:
			wrapper = NetworkHudEntity.new()
			wrapper.setup_entity(entry, definition)
			add_child(wrapper)
			wrapper.sync_position(_entry_position(entry))
			_register_entity_wrapper(wrapper)
		else:
			wrapper.update_entity(entry, definition)
			if wrapper.is_resource_node:
				continue
		if StringName(String(entry.get("kind", &"unit"))) == &"building":
			_units.erase(entity_id)
			_buildings[entity_id] = wrapper
		else:
			_buildings.erase(entity_id)
			_units[entity_id] = wrapper
	# Free entity wrappers that vanished from the viewer's stream (fog/death).
	for raw_id: Variant in _units.keys():
		var unit_id: int = int(raw_id)
		if seen_entities.has(unit_id):
			continue
		var stale: NetworkHudEntity = _units[raw_id] as NetworkHudEntity
		_units.erase(unit_id)
		_free_wrapper(stale)
	for raw_id: Variant in _buildings.keys():
		var building_id: int = int(raw_id)
		if seen_entities.has(building_id):
			continue
		var stale_building: NetworkHudEntity = _buildings[raw_id] as NetworkHudEntity
		_buildings.erase(building_id)
		_free_wrapper(stale_building)
	var seen_resources: Dictionary = {}
	for node: Dictionary in _mirror.get_resources():
		var node_id: int = int(node.get("id", 0))
		if node_id <= 0:
			continue
		seen_resources[node_id] = true
		var kind: StringName = StringName(String(node.get("kind", &"")))
		var max_amount: int = int(_resource_amounts.get(kind, int(node.get("remaining", 0))))
		var existing: NetworkHudEntity = _resources.get(node_id, null) as NetworkHudEntity
		if existing == null:
			var resource_wrapper := NetworkHudEntity.new()
			resource_wrapper.setup_resource(node, max_amount)
			add_child(resource_wrapper)
			resource_wrapper.sync_position(_entry_position(node))
			_resources[node_id] = resource_wrapper
		else:
			existing.update_resource(node, max_amount)
	for raw_id: Variant in _resources.keys():
		var resource_id: int = int(raw_id)
		if seen_resources.has(resource_id):
			continue
		var stale_resource: NetworkHudEntity = _resources[raw_id] as NetworkHudEntity
		_resources.erase(resource_id)
		_free_wrapper(stale_resource)
	_rebuild_selectables()
	_apply_selection_flags()
	_sync_relic_visuals()


## Syncs wrapper positions to the interpolated presentation (minimap blips).
func sync_positions(mirror: NetworkMatchMirror, presenter: NetworkMatchPresenter) -> void:
	if mirror == null:
		return
	for raw_id: Variant in _units.keys():
		var wrapper: NetworkHudEntity = _units[raw_id] as NetworkHudEntity
		if wrapper != null and is_instance_valid(wrapper):
			wrapper.sync_position(_sampled_position(mirror, presenter, int(raw_id)))
	for raw_id: Variant in _buildings.keys():
		var building: NetworkHudEntity = _buildings[raw_id] as NetworkHudEntity
		if building != null and is_instance_valid(building):
			building.sync_position(_sampled_position(mirror, presenter, int(raw_id)))


func set_selected_entity_ids(entity_ids: Array, resource_ids: Array = []) -> void:
	_selected_entity_ids.clear()
	for raw_id: Variant in entity_ids:
		_selected_entity_ids[int(raw_id)] = true
	_apply_selection_flags(resource_ids)


func _apply_selection_flags(resource_ids: Array = []) -> void:
	var resource_selected: Dictionary = {}
	for raw_id: Variant in resource_ids:
		resource_selected[int(raw_id)] = true
	for raw_id: Variant in _units.keys():
		var unit: NetworkHudEntity = _units[raw_id] as NetworkHudEntity
		if unit != null and is_instance_valid(unit):
			unit.set_selected(_selected_entity_ids.has(int(raw_id)))
	for raw_id: Variant in _buildings.keys():
		var building: NetworkHudEntity = _buildings[raw_id] as NetworkHudEntity
		if building != null and is_instance_valid(building):
			building.set_selected(_selected_entity_ids.has(int(raw_id)))
	for raw_id: Variant in _resources.keys():
		var resource: NetworkHudEntity = _resources[raw_id] as NetworkHudEntity
		if resource != null and is_instance_valid(resource):
			resource.set_selected(resource_selected.has(int(raw_id)))


func _sampled_position(mirror: NetworkMatchMirror, presenter: NetworkMatchPresenter, entity_id: int) -> Vector3:
	if presenter != null:
		var view: NetworkEntityView = presenter.get_view(entity_id)
		if view != null and is_instance_valid(view):
			return view.position
	return mirror.sample_position(entity_id)


func _entry_position(entry: Dictionary) -> Vector3:
	return Vector3(float(entry.get("x", 0.0)), float(entry.get("y", 0.0)), float(entry.get("z", 0.0)))


func _find_wrapper(entity_id: int) -> NetworkHudEntity:
	if _units.has(entity_id):
		return _units[entity_id] as NetworkHudEntity
	return _buildings.get(entity_id, null) as NetworkHudEntity


func _register_entity_wrapper(wrapper: NetworkHudEntity) -> void:
	if wrapper.get_entity_kind() == &"building":
		_buildings[wrapper.entity_id] = wrapper
	else:
		_units[wrapper.entity_id] = wrapper


func _free_wrapper(wrapper: NetworkHudEntity) -> void:
	if wrapper == null or not is_instance_valid(wrapper):
		return
	wrapper.queue_free()


func _clear_wrappers() -> void:
	for raw_id: Variant in _units.keys():
		_free_wrapper(_units[raw_id] as NetworkHudEntity)
	for raw_id: Variant in _buildings.keys():
		_free_wrapper(_buildings[raw_id] as NetworkHudEntity)
	for raw_id: Variant in _resources.keys():
		_free_wrapper(_resources[raw_id] as NetworkHudEntity)
	_units.clear()
	_buildings.clear()
	_resources.clear()
	_selectables.clear()
	if _relic_visual_layer != null and is_instance_valid(_relic_visual_layer):
		_relic_visual_layer.clear()


func _rebuild_selectables() -> void:
	_selectables.clear()
	var ids: Array = _units.keys()
	ids.sort()
	for raw_id: Variant in ids:
		_selectables.append(_units[raw_id] as NetworkHudEntity)
	ids = _buildings.keys()
	ids.sort()
	for raw_id: Variant in ids:
		_selectables.append(_buildings[raw_id] as NetworkHudEntity)
	ids = _resources.keys()
	ids.sort()
	for raw_id: Variant in ids:
		var resource: NetworkHudEntity = _resources[raw_id] as NetworkHudEntity
		if resource != null and is_instance_valid(resource) and not bool(resource.entry.get("carried", false)):
			_selectables.append(resource)


# --- Entity queries (SkirmishWorld duck-typed API) ------------------------------

func get_selectables() -> Array:
	return _selectables.duplicate()


func get_units(player_id: int) -> Array:
	var result: Array = []
	for raw_id: Variant in _units.keys():
		var unit: NetworkHudEntity = _units[raw_id] as NetworkHudEntity
		if unit != null and is_instance_valid(unit) and unit.owner_player_id == player_id and unit.is_alive():
			result.append(unit)
	return result


func get_buildings(player_id: int) -> Array:
	var result: Array = []
	for raw_id: Variant in _buildings.keys():
		var building: NetworkHudEntity = _buildings[raw_id] as NetworkHudEntity
		if building != null and is_instance_valid(building) and building.owner_player_id == player_id and building.is_alive():
			result.append(building)
	return result


func get_resource_nodes() -> Array:
	var result: Array = []
	for raw_id: Variant in _resources.keys():
		var node: NetworkHudEntity = _resources[raw_id] as NetworkHudEntity
		if node != null and is_instance_valid(node):
			result.append(node)
	return result


func get_entity_by_id(entity_id: int) -> NetworkHudEntity:
	var wrapper: NetworkHudEntity = _find_wrapper(entity_id)
	if wrapper != null:
		return wrapper
	return _resources.get(entity_id, null) as NetworkHudEntity


func get_building_by_id(entity_id: int) -> NetworkHudEntity:
	return _buildings.get(entity_id, null) as NetworkHudEntity


func get_unit_by_id(entity_id: int) -> NetworkHudEntity:
	return _units.get(entity_id, null) as NetworkHudEntity


func get_resource_node_by_id(entity_id: int) -> NetworkHudEntity:
	return _resources.get(entity_id, null) as NetworkHudEntity


func get_hero_unit(player_id: int) -> NetworkHudEntity:
	var fallback: NetworkHudEntity = null
	for raw_id: Variant in _units.keys():
		var unit: NetworkHudEntity = _units[raw_id] as NetworkHudEntity
		if unit == null or not is_instance_valid(unit) or unit.owner_player_id != player_id:
			continue
		if not unit.is_hero() or not unit.is_alive():
			continue
		if bool(unit.entry.get("mounted", false)):
			return unit
		if fallback == null:
			fallback = unit
	return fallback


func has_entity(entity_id: int) -> bool:
	return _find_wrapper(entity_id) != null or _resources.has(entity_id)


func get_player_entities_with_kind(player_id: int, kind: StringName) -> Array:
	return get_buildings(player_id) if kind == &"building" else get_units(player_id)


# --- Hero skills (own cooldowns replicated) -----------------------------------

func get_hero_skills(player_id: int) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var hero_wrapper: NetworkHudEntity = get_hero_unit(player_id)
	var hero_definition: HeroDefinition = get_player_hero_definition(player_id)
	if hero_wrapper == null or hero_definition == null:
		return entries
	var cooldown_by_id: Dictionary = {}
	var cooldown_raw: Variant = get_player_state(player_id).get("hero_skill_cooldowns", [])
	if cooldown_raw is Array:
		for raw_cd: Variant in cooldown_raw as Array:
			if not (raw_cd is Dictionary):
				continue
			var cd: Dictionary = raw_cd as Dictionary
			var cd_id: StringName = StringName(String(cd.get("ability_id", &"")))
			if cd_id != &"":
				cooldown_by_id[cd_id] = maxf(float(cd.get("cooldown_remaining", 0.0)), 0.0)
	var skill_ids: Array[StringName] = HeroSkillRules.get_skill_ids_for_hero(hero_definition.hero_id)
	for skill_id: StringName in skill_ids:
		var definition: AbilityDefinition = _skill_definitions.get(skill_id, null) as AbilityDefinition
		var remaining: float = float(cooldown_by_id.get(skill_id, 0.0))
		entries.append({
			"ability_id": skill_id,
			"display_name": definition.display_name if definition != null else String(skill_id),
			"description": definition.description if definition != null else "",
			"kind": HeroSkillRules.get_skill_kind(definition),
			"cooldown": definition.cooldown if definition != null else 0.0,
			"cooldown_remaining": remaining,
			"ready": remaining <= 0.0,
			"reason": &"on_cooldown" if remaining > 0.0 else &"",
			"radius": definition.radius if definition != null else 0.0,
			"cast_range": definition.cast_range if definition != null else 0.0,
			"target_type": definition.target_type if definition != null else &"self",
			"icon_key": skill_id,
		})
	return entries


# --- Relic pickups (fog-filtered server replication) --------------------------

## Replicated active neutral relic pickups in the local world record shape.
func get_relic_pickups() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if _mirror == null:
		return result
	for raw: Dictionary in _mirror.get_relic_pickups():
		var relic_id: StringName = raw.get("relic_id", &"") as StringName
		var relic: RelicDefinition = _get_rpg_relic_definition(relic_id)
		var x: float = float(raw.get("x", 0.0))
		var y: float = float(raw.get("y", 0.0))
		var z: float = float(raw.get("z", 0.0))
		result.append({
			"entity_id": int(raw.get("entity_id", 0)),
			"relic_id": relic_id,
			"relic_name": relic.display_name if relic != null else "",
			"relic_summary": HeroRpgRules.summarize_bonuses(relic.get_bonuses()) if relic != null else "",
			"acquisition": relic.acquisition if relic != null else &"",
			"position": Vector3(x, y, z), "x": x, "z": z,
			"dropped": bool(raw.get("dropped", false)),
			"dropped_by_player_id": int(raw.get("dropped_by_player_id", 0)),
		})
	return result


## Presentation-only beacon layer driven by replicated pickups.
func get_relic_visual_layer() -> RelicPickupVisualLayer:
	_ensure_relic_layer()
	return _relic_visual_layer


func _ensure_relic_layer() -> void:
	if _relic_visual_layer != null and is_instance_valid(_relic_visual_layer):
		return
	_relic_visual_layer = RelicPickupVisualLayer.new()
	add_child(_relic_visual_layer)


func _sync_relic_visuals() -> void:
	if _mirror == null:
		if _relic_visual_layer != null and is_instance_valid(_relic_visual_layer):
			_relic_visual_layer.clear()
		return
	_ensure_relic_layer()
	_relic_visual_layer.sync_from_world(self, _local_slot)


func _is_replicated_relic_position(position: Vector3) -> bool:
	if _mirror == null:
		return false
	for raw: Dictionary in _mirror.get_relic_pickups():
		var dx: float = float(raw.get("x", 0.0)) - position.x
		var dz: float = float(raw.get("z", 0.0)) - position.z
		if dx * dx + dz * dz <= 0.0004:
			return true
	return false


## Server already fog-filters pickups before replication; positions matching a
## replicated pickup count as explored/visible for minimap blips and beacons.
func is_position_explored_to(player_id: int, position: Vector3) -> bool:
	if _is_replicated_relic_position(position):
		return true
	return super.is_position_explored_to(player_id, position)


func is_position_visible_to(player_id: int, position: Vector3) -> bool:
	if _is_replicated_relic_position(position):
		return true
	return super.is_position_visible_to(player_id, position)


## Exact replicated production queue entries when present; synthesizes the
## compact summary fallback for legacy snapshots.
func get_production_queue_entries(building_entity_id: int) -> Array[Dictionary]:
	var building: NetworkHudEntity = get_building_by_id(building_entity_id)
	if building == null:
		return [] as Array[Dictionary]
	var exact: Array[Dictionary] = building.get_production_queue()
	if not exact.is_empty():
		var entries: Array[Dictionary] = []
		for item: Dictionary in exact:
			entries.append({"unit_id": item["unit_id"] as StringName, "is_drill": bool(item["is_drill"])})
		return entries
	return super.get_production_queue_entries(building_entity_id)


# --- Hero RPG progression / relics (snapshot-backed) ---------------------------

## Enriched hero progression for HUD/inspect built from the snapshot-backed
## hero fields (`hero_level`, `hero_xp`, `hero_relic_id`) plus authored content.
func get_hero_progression(player_id: int) -> Dictionary:
	if not is_active_player(player_id):
		return {}
	var level: int = 0
	var xp: int = 0
	var relic_id: StringName = &""
	var from_client: bool = false
	if _skirmish != null and _skirmish.has_method("get_hero_progression"):
		var raw_progression: Variant = _skirmish.call("get_hero_progression", player_id)
		if raw_progression is Dictionary and not (raw_progression as Dictionary).is_empty():
			var progression: Dictionary = raw_progression as Dictionary
			level = int(progression.get("level", 0))
			xp = int(progression.get("xp", 0))
			relic_id = progression.get("relic_id", &"") as StringName
			from_client = true
	if not from_client and _mirror != null:
		var state: Dictionary = get_player_state(player_id)
		level = int(state.get("hero_level", 0))
		xp = int(state.get("hero_xp", 0))
		relic_id = state.get("hero_relic_id", &"") as StringName
	if level <= 0 and relic_id == &"":
		return {}
	var safe_level: int = maxi(level, 1)
	var definition: HeroDefinition = get_player_hero_definition(player_id)
	var max_level: int = HeroProgression.get_max_level_for(definition)
	var xp_to_next: int = HeroProgression.get_xp_to_next_for_level(safe_level, definition)
	var is_max: bool = xp_to_next <= 0 or safe_level >= max_level
	var progress: float = 1.0
	if not is_max and xp_to_next > 0:
		progress = clampf(float(xp) / float(xp_to_next), 0.0, 1.0)
	var unlocked: Array[StringName] = []
	var next_unlock: Dictionary = {}
	var class_unlock_entries: Array[Dictionary] = []
	var tree: HeroAbilityTree = _get_hero_ability_tree(definition)
	if tree != null:
		unlocked = tree.get_unlocked_abilities(safe_level)
		for entry: Dictionary in tree.get_entries():
			var unlock_entry: Dictionary = {
				"ability_id": entry.get("ability_id", &"") as StringName,
				"display_name": str(entry.get("display_name", "")),
				"unlock_level": int(entry.get("unlock_level", 0)),
				"category": "class_ability",
				"is_active_skill": false,
			}
			class_unlock_entries.append(unlock_entry)
			if next_unlock.is_empty() and int(entry.get("unlock_level", 0)) > safe_level:
				next_unlock = unlock_entry.duplicate()
	if not next_unlock.is_empty():
		next_unlock["headline"] = "Next class unlock: %s" % HeroSkillRules.format_class_unlock_text(next_unlock)
	var hero_id: StringName = definition.hero_id if definition != null else &""
	var active_skill_ids: Array[StringName] = HeroSkillRules.get_skill_ids_for_hero(hero_id) if hero_id != &"" else [] as Array[StringName]
	var active_skill_names: Array[String] = HeroSkillRules.get_skill_display_names(hero_id) if hero_id != &"" else [] as Array[String]
	var relic: RelicDefinition = _get_rpg_relic_definition(relic_id)
	var relic_name: String = relic.display_name if relic != null else ""
	var relic_summary: String = HeroRpgRules.summarize_bonuses(relic.get_bonuses()) if relic != null else ""
	var equipped: Array[StringName] = []
	var owned: Array[StringName] = []
	if relic_id != &"":
		equipped.append(relic_id)
		owned.append(relic_id)
	var slots: int = definition.relic_slots if definition != null else RelicInventory.DEFAULT_SLOT_COUNT
	var total_xp: int = HeroProgression.get_cumulative_xp_for(safe_level, definition) + xp
	return {
		"player_id": player_id,
		"hero_id": hero_id,
		"level": safe_level, "xp": xp, "xp_to_next": xp_to_next,
		"xp_progress": progress, "max_level": max_level,
		"total_xp": total_xp, "is_max_level": is_max,
		"stat_bonuses": HeroProgression.get_level_bonuses_for(safe_level, definition),
		"unlocked_abilities": unlocked, "next_unlock": next_unlock,
		"class_unlock_entries": class_unlock_entries,
		"active_skill_ids": active_skill_ids, "active_skill_names": active_skill_names,
		"relic_id": relic_id, "relic_name": relic_name,
		"relic_summary": relic_summary, "owned_relic_ids": owned,
		"equipped_relic_ids": equipped, "relic_bonuses": relic.get_bonuses() if relic != null else {},
		"relic_slots": slots, "relic_slots_used": equipped.size(),
	}


func get_hero_level(player_id: int) -> int:
	return int(get_hero_progression(player_id).get("level", 0))


## Relic summary view for [param player_id] from the replicated snapshot fields.
func get_hero_relic(player_id: int) -> Dictionary:
	var progression: Dictionary = get_hero_progression(player_id)
	if progression.is_empty():
		return {}
	var summaries: Array[Dictionary] = []
	var relic_id: StringName = progression.get("relic_id", &"") as StringName
	if relic_id != &"":
		summaries.append({
			"relic_id": relic_id,
			"display_name": str(progression.get("relic_name", "")),
			"summary": str(progression.get("relic_summary", "")),
			"equipped": true,
		})
	return {
		"player_id": player_id,
		"hero_id": progression.get("hero_id", &""),
		"relic_id": relic_id,
		"relic_name": str(progression.get("relic_name", "")),
		"relic_summary": str(progression.get("relic_summary", "")),
		"owned_relic_ids": progression.get("owned_relic_ids", [] as Array[StringName]),
		"equipped_relic_ids": progression.get("equipped_relic_ids", [] as Array[StringName]),
		"bonuses": progression.get("relic_bonuses", {}),
		"slots": int(progression.get("relic_slots", RelicInventory.DEFAULT_SLOT_COUNT)),
		"slots_used": int(progression.get("relic_slots_used", 0)),
		"relics": summaries,
	}


## Human-readable effect summary for relic [param relic_id] ("" when unknown).
func get_relic_effect_summary(relic_id: StringName) -> String:
	var relic: RelicDefinition = _get_rpg_relic_definition(relic_id)
	return HeroRpgRules.summarize_bonuses(relic.get_bonuses()) if relic != null else ""


func _get_rpg_relic_definition(relic_id: StringName) -> RelicDefinition:
	if relic_id == &"":
		return null
	if _rpg_relic_definitions.is_empty():
		_rpg_relic_definitions = HeroRpgService.load_relic_definitions()
	return _rpg_relic_definitions.get(relic_id) as RelicDefinition


func _get_hero_ability_tree(definition: HeroDefinition) -> HeroAbilityTree:
	if definition == null or definition.hero_id == &"":
		return null
	if _rpg_ability_trees.has(definition.hero_id):
		return _rpg_ability_trees[definition.hero_id] as HeroAbilityTree
	if _rpg_ability_library.is_empty():
		_rpg_ability_library = HeroAbilityTree.load_ability_library()
	var tree := HeroAbilityTree.new()
	tree.configure(definition, {}, _rpg_ability_library)
	_rpg_ability_trees[definition.hero_id] = tree
	return tree


# --- Cancel / refund / repair previews (read-only mirrors of SkirmishWorld) --

func _lifecycle_cost(raw: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for raw_kind: Variant in raw.keys():
		var key_type: int = typeof(raw_kind)
		if key_type != TYPE_STRING and key_type != TYPE_STRING_NAME:
			continue
		var raw_amount: Variant = raw[raw_kind]
		if not (raw_amount is int or raw_amount is float):
			continue
		var amount: int = int(raw_amount)
		if amount > 0:
			result[String(raw_kind)] = amount
	return result


## Placement cost preview for an own incomplete site (definition cost; the
## server owns the exact stored paid snapshot and final refund).
func get_construction_refund(building_entity_id: int) -> Dictionary:
	var building: NetworkHudEntity = get_building_by_id(building_entity_id)
	if building == null or not building.is_alive() or building.is_constructed():
		return {}
	if building.definition is BuildingDefinition:
		return _lifecycle_cost((building.definition as BuildingDefinition).get_cost())
	return {}


func can_cancel_construction(player_id: int, building_entity_id: int) -> Dictionary:
	if not _match_live or _match_over:
		return {"ok": false, "reason": &"match_over"}
	if not is_active_player(player_id):
		return {"ok": false, "reason": &"not_owner"}
	var building: NetworkHudEntity = get_building_by_id(building_entity_id)
	if building == null or not building.is_alive() or building.owner_player_id != player_id:
		return {"ok": false, "reason": &"not_owner"}
	if building.is_constructed():
		return {"ok": false, "reason": &"already_constructed"}
	return {"ok": true, "reason": &"ok", "refund": get_construction_refund(building_entity_id)}


## Mirrored production cancel preview. Uses exact replicated queue entries
## (unit id, drill flag, stored paid cost) when available; falls back to the
## compact summary/front-unit definition cost for legacy snapshots.
func get_production_cancel_preview(building_entity_id: int, index: int = -1) -> Dictionary:
	var building: NetworkHudEntity = get_building_by_id(building_entity_id)
	if building == null or not building.is_alive():
		return {"ok": false, "reason": &"not_owner", "cost": {}}
	if not building.is_constructed():
		return {"ok": false, "reason": &"not_constructed", "cost": {}}
	var exact_queue: Array[Dictionary] = building.get_production_queue()
	var has_exact: bool = not exact_queue.is_empty()
	var count: int = exact_queue.size() if has_exact else building.get_queue_count()
	if count <= 0:
		return {"ok": false, "reason": &"empty_queue", "cost": {}, "queue_length": 0}
	var resolved: int = count - 1 if index < 0 else index
	if resolved < 0 or resolved >= count:
		return {"ok": false, "reason": &"invalid_index", "cost": {}, "queue_length": count}
	var unit_id: StringName = &""
	var is_drill: bool = false
	var cost: Dictionary = {}
	if has_exact:
		var queue_entry: Dictionary = exact_queue[resolved]
		unit_id = queue_entry.get("unit_id", &"") as StringName
		is_drill = bool(queue_entry.get("is_drill", false))
		cost = _lifecycle_cost(queue_entry.get("cost", {}) as Dictionary)
	if unit_id == &"":
		unit_id = building.get_queue_unit_id()
	if unit_id == &"":
		return {"ok": false, "reason": &"empty_queue", "cost": {}, "queue_length": count}
	if cost.is_empty():
		if is_drill:
			cost = _lifecycle_cost(get_drill_cost(unit_id))
		else:
			cost = _lifecycle_cost(get_unit_cost(building.owner_player_id, unit_id))
	var definition: UnitDefinition = get_unit_definition(unit_id)
	var unit_name: String = definition.display_name if definition != null else String(unit_id)
	return {
		"ok": true, "reason": &"ok", "building_entity_id": building_entity_id,
		"index": resolved, "queue_length": count, "was_front": resolved == 0,
		"unit_id": unit_id, "unit_name": unit_name, "is_drill": is_drill, "cost": cost,
	}


func can_cancel_production(player_id: int, building_entity_id: int, index: int = -1) -> Dictionary:
	if not _match_live or _match_over:
		return {"ok": false, "reason": &"match_over"}
	if not is_active_player(player_id):
		return {"ok": false, "reason": &"not_owner"}
	var building: NetworkHudEntity = get_building_by_id(building_entity_id)
	if building == null or not building.is_alive() or building.owner_player_id != player_id:
		return {"ok": false, "reason": &"not_owner"}
	if not building.is_constructed():
		return {"ok": false, "reason": &"not_constructed"}
	return get_production_cancel_preview(building_entity_id, index)


func get_research_cancel_preview(player_id: int, tech_id: StringName) -> Dictionary:
	if not is_active_player(player_id):
		return {"ok": false, "reason": &"not_owner", "tech_id": tech_id, "name": "", "cost": {}, "refund": {}}
	if not _match_live or _match_over:
		return {"ok": false, "reason": &"match_over", "tech_id": tech_id, "name": "", "cost": {}, "refund": {}}
	var definition: TechnologyDefinition = get_technology_definition(tech_id)
	if definition == null:
		return {"ok": false, "reason": &"unknown_tech", "tech_id": tech_id, "name": "", "cost": {}, "refund": {}}
	if get_researched_technologies(player_id).has(tech_id):
		return {
			"ok": false, "reason": &"already_researched", "tech_id": tech_id,
			"name": definition.display_name, "cost": {}, "refund": {},
		}
	if get_active_research(player_id) != tech_id:
		return {
			"ok": false, "reason": &"not_in_progress", "tech_id": tech_id,
			"name": definition.display_name, "cost": {}, "refund": {},
		}
	var cost: Dictionary = _lifecycle_cost(definition.get_cost())
	return {
		"ok": true, "reason": &"ok", "tech_id": tech_id,
		"name": definition.display_name, "cost": cost, "refund": cost.duplicate(true),
	}


func can_cancel_research(player_id: int, tech_id: StringName) -> Dictionary:
	var preview: Dictionary = get_research_cancel_preview(player_id, tech_id)
	return {
		"ok": bool(preview.get("ok", false)),
		"reason": preview.get("reason", &"not_in_progress") as StringName,
		"refund": preview.get("refund", {}) as Dictionary,
	}


## Upgrade-in-progress state is not carried by the current snapshot, so this
## preview reports not_upgrading unless a wrapper later exposes live state.
func get_upgrade_cancel_preview(player_id: int, building_entity_id: int) -> Dictionary:
	var building: NetworkHudEntity = get_building_by_id(building_entity_id)
	var reason: StringName = &"not_upgrading"
	if not _match_live or _match_over:
		reason = &"match_over"
	elif building == null or not building.is_alive() or building.owner_player_id != player_id:
		reason = &"not_owner"
	elif not building.is_constructed():
		reason = &"not_constructed"
	elif not building.is_upgrading():
		reason = &"not_upgrading"
	var result: Dictionary = {
		"ok": false, "reason": reason, "building_entity_id": building_entity_id,
		"target_id": &"", "target_name": "", "cost": {}, "refund": {},
	}
	if reason == &"not_upgrading" and building != null and building.is_upgrading():
		var target_id: StringName = building.get_upgrade_target_id()
		var target: BuildingDefinition = get_upgrade_target_definition(building_entity_id, target_id)
		if target != null:
			var source_def: BuildingDefinition = building.definition as BuildingDefinition
			var cost: Dictionary = _lifecycle_cost(BuildingUpgradeRules.get_upgrade_cost(
				source_def, target, target_id
			))
			result["ok"] = true
			result["reason"] = &"ok"
			result["target_id"] = target_id
			result["target_name"] = target.display_name
			result["cost"] = cost
			result["refund"] = cost.duplicate(true)
	return result


func can_cancel_upgrade(player_id: int, building_entity_id: int) -> Dictionary:
	return get_upgrade_cancel_preview(player_id, building_entity_id)


func get_repair_info(building_entity_id: int, player_id: int = 0) -> Dictionary:
	var building: NetworkHudEntity = get_building_by_id(building_entity_id)
	if building == null or not building.is_alive():
		return {"ok": false, "reason": &"not_owner", "cost": {}, "building_entity_id": building_entity_id}
	var owner_id: int = building.owner_player_id
	var viewer: int = player_id if player_id > 0 else owner_id
	var health: float = building.get_health()
	var max_health: float = building.get_max_health()
	var definition: BuildingDefinition = building.definition as BuildingDefinition
	var missing: float = RepairRules.missing_health(health, max_health)
	var cost: Dictionary = (
		_lifecycle_cost(RepairRules.repair_cost(definition.get_cost(), health, max_health))
		if definition != null else {}
	)
	var time_seconds: float = (
		RepairRules.estimate_seconds(max_health, definition.build_time_seconds, missing)
		if definition != null else 0.0
	)
	var repairing: bool = building.is_repairing()
	var reason: StringName = &"ok"
	if not _match_live or _match_over:
		reason = &"match_over"
	elif not is_active_player(viewer) or owner_id != viewer:
		reason = &"not_owner"
	elif not building.is_constructed():
		reason = &"not_constructed"
	elif building.is_upgrading():
		reason = &"already_upgrading"
	elif not RepairRules.is_damaged(health, max_health):
		reason = &"full_health"
	elif repairing:
		reason = &"repair_in_progress"
	return {
		"ok": reason == &"ok", "reason": reason,
		"building_entity_id": building_entity_id,
		"building_id": definition.building_id if definition != null else &"",
		"name": building.get_display_name(), "owner_player_id": owner_id,
		"health": health, "max_health": max_health, "missing_health": missing,
		"cost": cost, "time_seconds": time_seconds,
		"repairing": repairing, "remaining_hp": building.get_repair_remaining_hp(),
		"worker_count": building.get_repair_worker_count(),
	}


func is_building_being_repaired(building_entity_id: int) -> bool:
	var building: NetworkHudEntity = get_building_by_id(building_entity_id)
	return building != null and building.is_alive() and building.is_repairing()


func get_repair_remaining_hp(building_entity_id: int) -> float:
	var building: NetworkHudEntity = get_building_by_id(building_entity_id)
	if building == null or not building.is_alive():
		return 0.0
	return building.get_repair_remaining_hp()


func can_repair_building(player_id: int, building_entity_id: int) -> Dictionary:
	var info: Dictionary = get_repair_info(building_entity_id, player_id)
	return {
		"ok": bool(info.get("ok", false)),
		"reason": info.get("reason", &"not_owner") as StringName,
	}


func _is_demolishable_wrapper(building: NetworkHudEntity) -> bool:
	if building == null or not is_instance_valid(building) or not building.is_alive():
		return false
	if building.owner_player_id != 0 or not building.is_constructed():
		return false
	var definition: Variant = building.get_definition()
	if not (definition is BuildingDefinition):
		return false
	var building_def: BuildingDefinition = definition as BuildingDefinition
	return building_def.is_bridge or building_def.is_ditch


func get_demolishable_building_ids() -> Array[int]:
	var ids: Array[int] = []
	for raw_id: Variant in _buildings.keys():
		var building: NetworkHudEntity = _buildings[raw_id] as NetworkHudEntity
		if _is_demolishable_wrapper(building):
			ids.append(int(raw_id))
	ids.sort()
	return ids


func has_demolishable_buildings() -> bool:
	return not get_demolishable_building_ids().is_empty()


func get_demolish_summary(player_id: int) -> Dictionary:
	if get_demolishable_building_ids().is_empty():
		return {"active": false}
	var worker_count: int = 0
	for raw_id: Variant in _units.keys():
		var unit: NetworkHudEntity = _units[raw_id] as NetworkHudEntity
		if unit == null or not is_instance_valid(unit) or not unit.is_alive():
			continue
		if unit.owner_player_id != player_id:
			continue
		if unit.get_task() == SkirmishUnitEntity.TASK_DEMOLISH:
			worker_count += 1
	if worker_count <= 0:
		return {"active": false}
	return {
		"active": true, "building_entity_id": 0, "building_id": &"",
		"name": "Bridge or ditch", "is_bridge": false, "is_ditch": false,
		"progress": -1.0, "remaining_seconds": 0.0, "worker_count": worker_count,
	}


func get_demolish_info(building_entity_id: int, _player_id: int = 0) -> Dictionary:
	var building: NetworkHudEntity = get_building_by_id(building_entity_id)
	if not _is_demolishable_wrapper(building):
		return {"ok": false, "reason": &"not_demolishable", "building_entity_id": building_entity_id, "building_id": &"", "name": "", "is_bridge": false, "is_ditch": false, "duration_seconds": 0.0, "progress": 0.0, "remaining_seconds": 0.0, "demolishing": false, "worker_count": 0}
	var definition: BuildingDefinition = building.get_definition() as BuildingDefinition
	var live: bool = _match_live and not _match_over
	return {
		"ok": live, "reason": &"ok" if live else &"match_over",
		"building_entity_id": building_entity_id, "building_id": definition.building_id,
		"name": building.get_display_name(),
		"is_bridge": definition.is_bridge, "is_ditch": definition.is_ditch,
		"duration_seconds": definition.build_time_seconds,
		"progress": 0.0, "remaining_seconds": definition.build_time_seconds,
		"demolishing": false, "worker_count": 0,
	}
