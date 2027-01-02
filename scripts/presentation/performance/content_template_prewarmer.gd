extends RefCounted
## Time-sliced match-load prewarmer for presentation model templates.
##
## First-time model construction (PlaceholderModelFactory raw templates,
## UnitModelBatcher batched PackedScenes and BuildingEntity primary model
## templates) used to happen inside simulation ticks on first spawn/upgrade,
## producing 10-30 ms advance spikes in 8p AI vs AI matches. Warming them while
## the loading overlay is visible moves that work out of gameplay frames while
## preserving identical full 3D models and procedural limb animation.

var _tasks: Array[Dictionary] = []
var _cursor: int = 0
var _built: bool = false


func _build_tasks() -> void:
	if _built:
		return
	_built = true
	_tasks.clear()
	var seen_units: Dictionary = {}
	var unit_map: Dictionary = SkirmishContentRegistry.get_unit_definitions()
	var unit_ids: Array = unit_map.keys()
	unit_ids.sort()
	for raw_id: Variant in unit_ids:
		var def: UnitDefinition = SkirmishContentRegistry.get_unit_definition(raw_id as StringName)
		if def == null:
			continue
		var key_text: String = String(def.model_key)
		if key_text.is_empty() or seen_units.has(key_text):
			continue
		seen_units[key_text] = true
		_tasks.append({"kind": &"unit", "key": def.model_key, "cache": key_text})
	var seen_buildings: Dictionary = {}
	var building_map: Dictionary = SkirmishContentRegistry.get_building_definitions()
	var building_ids: Array = building_map.keys()
	building_ids.sort()
	for raw_id: Variant in building_ids:
		var def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(raw_id as StringName)
		if def == null or def.is_ditch or def.is_bridge:
			continue
		var key_text: String = String(def.model_key)
		if key_text.is_empty():
			continue
		seen_buildings[key_text] = true
		_tasks.append({"kind": &"building", "def": def})
	for raw_id: Variant in building_ids:
		var stage_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(raw_id as StringName)
		if stage_def == null or stage_def.is_ditch or stage_def.is_bridge:
			continue
		_tasks.append({"kind": &"stage", "def": stage_def})
	for raw_key: StringName in PlaceholderModelFactory.STRUCTURE_KEYS:
		_tasks.append({"kind": &"raw", "key": raw_key})
	for raw_key: StringName in PlaceholderModelFactory.BESPOKE_KEYS:
		_tasks.append({"kind": &"raw", "key": raw_key})


func _run_next() -> void:
	if _cursor >= _tasks.size():
		return
	var task: Dictionary = _tasks[_cursor]
	_cursor += 1
	match task.get("kind", &""):
		&"unit":
			UnitModelBatcher.prewarm_visual_template(
				task.get("key") as StringName, String(task.get("cache", ""))
			)
		&"building":
			var building_def: BuildingDefinition = task.get("def") as BuildingDefinition
			BuildingEntity.prewarm_primary_template(building_def)
			BuildingEntity.prewarm_batched_model(building_def)
		&"stage":
			BuildingConstructionVisual.prewarm_templates(task.get("def") as BuildingDefinition)
		&"raw":
			PlaceholderModelFactory.prewarm_model_template(task.get("key") as StringName)


## Warms every template synchronously (direct scene boot / tests). Returns the
## number of templates processed.
func prewarm_all_sync() -> int:
	_build_tasks()
	var before: int = _cursor
	while _cursor < _tasks.size():
		_run_next()
	return _cursor - before


## Warms templates until [param budget_usec] elapsed. Returns true when done.
func prewarm_slice(budget_usec: int) -> bool:
	_build_tasks()
	var start: int = Time.get_ticks_usec()
	while _cursor < _tasks.size():
		_run_next()
		if Time.get_ticks_usec() - start >= budget_usec:
			break
	return _cursor >= _tasks.size()


func get_progress() -> float:
	if _tasks.is_empty():
		return 1.0
	return clampf(float(_cursor) / float(_tasks.size()), 0.0, 1.0)
