class_name NetworkHudWorld
extends NetworkHudWorldRules
## Wrapper lifecycle + duck-typed entity queries for the networked skirmish HUD
## adapter. Creates/updates/frees [NetworkHudEntity] wrappers from the mirrored
## snapshot entries/resources, keeps their positions synced to the interpolated
## presentation for minimap blips and exposes get_units/get_buildings/... .

var _rpg_relic_definitions: Dictionary = {}
var _rpg_ability_library: Dictionary = {}
var _rpg_ability_trees: Dictionary = {}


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
