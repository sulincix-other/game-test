extends RefCounted
## One threat evaluation of a live [SkirmishWorld], split into bounded slices
## so thousands of units never have to be scanned in a single tick. Slices are
## counted in entities, never wall-clock, which keeps decisions deterministic.

const OWN_PER_SLICE: int = 400
const ENEMIES_PER_SLICE: int = 160

enum Stage { OWN, INDEX, ENEMIES, CLUSTER, HOTSPOTS, DONE }

## Evaluation dictionary, valid once [method step] returned true.
var result: Dictionary = {}

var _assessor: ThreatAssessor = null
## Effective per-tick slice sizes (AiRuntimeConfig.max_ai_units_per_frame or
## legacy constants when unset). Threat result is identical either way.
var _own_per_slice: int = OWN_PER_SLICE
var _enemies_per_slice: int = ENEMIES_PER_SLICE
var _stage: Stage = Stage.OWN
var _cursor: int = 0
var _own_units: Array = []
var _own_buildings: Array = []
var _enemies: Array = []
var _own_points: Array[Dictionary] = []
var _index: Dictionary = {}
var _candidates: Array[Dictionary] = []
var _clusters: Array[Dictionary] = []
var _raw_total: float = 0.0
var _min := Vector2(INF, INF)
var _max := Vector2(-INF, -INF)
var _sorted_ok: bool = true
var _previous_id: int = -1


func _init(assessor: ThreatAssessor, world: SkirmishWorld, enemy_player_ids: Array[int]) -> void:
	_assessor = assessor
	var slice_cap: int = assessor.get_units_per_slice()
	if slice_cap > 0:
		_own_per_slice = slice_cap
		_enemies_per_slice = slice_cap
	_own_units = world.get_units(assessor.get_player_id())
	_own_buildings = world.get_buildings(assessor.get_player_id())
	for enemy_player_id: int in enemy_player_ids:
		if enemy_player_id != assessor.get_player_id():
			_enemies.append_array(world.get_units(enemy_player_id))


## Runs one slice; true once [member result] is ready.
func step() -> bool:
	match _stage:
		Stage.OWN:
			_collect_own()
		Stage.INDEX:
			_index = _assessor._build_own_index(_own_points)
			_stage = Stage.ENEMIES
		Stage.ENEMIES:
			_collect_enemies()
		Stage.CLUSTER:
			if not _sorted_ok:
				_candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
					return int(a["id"]) < int(b["id"]))
			_clusters = _assessor._cluster_enemies(_candidates, _own_points)
			_stage = Stage.HOTSPOTS
		Stage.HOTSPOTS:
			result = _assessor._finish_evaluation(
				_clusters, _own_points, _index, _candidates, _raw_total
			)
			_stage = Stage.DONE
	return _stage == Stage.DONE


func _collect_own() -> void:
	var end: int = mini(_cursor + _own_per_slice, _own_units.size())
	while _cursor < end:
		var raw: Variant = _own_units[_cursor]
		_cursor += 1
		if not is_instance_valid(raw) or not (raw as SkirmishUnitEntity).is_alive():
			continue
		var unit: SkirmishUnitEntity = raw as SkirmishUnitEntity
		var value: float = ThreatAssessor.DEFAULT_OWN_UNIT_VALUE
		if unit._is_worker_cached:
			value = _assessor._cached_definition_value(unit.definition) * ThreatAssessor.WORKER_VALUE_FACTOR
		_add_own_point(unit.entity_id, unit.global_position, &"unit", value)
	if _cursor < _own_units.size():
		return
	for raw: Variant in _own_buildings:
		if is_instance_valid(raw):
			var building: BuildingEntity = raw as BuildingEntity
			_add_own_point(
				building.entity_id, building.global_position, &"building",
				ThreatAssessor.DEFAULT_OWN_BUILDING_VALUE
			)
	_cursor = 0
	_stage = Stage.INDEX


func _add_own_point(entity_id: int, position: Vector3, kind: StringName, value: float) -> void:
	_own_points.append({"id": entity_id, "position": position, "kind": kind, "value": value})
	var px: float = position.x
	var pz: float = position.z
	if px < _min.x: _min.x = px
	if px > _max.x: _max.x = px
	if pz < _min.y: _min.y = pz
	if pz > _max.y: _max.y = pz


func _collect_enemies() -> void:
	var radius: float = _assessor.get_threat_radius()
	var radius_sq: float = radius * radius
	var positions: PackedVector3Array = _index["positions"] as PackedVector3Array
	var grid: Dictionary = _index["grid"] as Dictionary
	var bounds: PackedInt32Array = _index["bounds"] as PackedInt32Array
	var inv_cell: float = float(_index["inv_cell"])
	var cell: float = float(_index["cell"])
	var no_tags: Array[StringName] = []
	var end: int = mini(_cursor + _enemies_per_slice, _enemies.size())
	while _cursor < end:
		var raw: Variant = _enemies[_cursor]
		_cursor += 1
		if not is_instance_valid(raw) or not (raw as SkirmishUnitEntity).is_alive():
			continue
		var enemy: SkirmishUnitEntity = raw as SkirmishUnitEntity
		var definition: UnitDefinition = enemy.definition
		var value: float = _assessor._cached_definition_value(definition)
		_raw_total += value
		if _own_points.is_empty():
			continue
		var position: Vector3 = enemy.global_position
		if (
			position.x < _min.x - radius or position.x > _max.x + radius
			or position.z < _min.y - radius or position.z > _max.y + radius
		):
			continue
		var nearest_sq: float = _assessor._query_nearest_sq(
			position.x, position.z, positions, grid, inv_cell, cell, bounds
		)
		if nearest_sq > radius_sq:
			continue
		var distance: float = sqrt(nearest_sq)
		if enemy._is_worker_cached:
			value *= ThreatAssessor.WORKER_VALUE_FACTOR
		if enemy.entity_id < _previous_id:
			_sorted_ok = false
		_previous_id = enemy.entity_id
		_candidates.append({
			"id": enemy.entity_id,
			"unit_id": definition.unit_id if definition != null else &"",
			"role": definition.role if definition != null else &"",
			"tags": definition.tags if definition != null else no_tags,
			"position": position, "value": value,
			"proximity": clampf(1.0 - distance / radius, 0.0, 1.0) if radius > 0.0 else 0.0,
			"nearest_distance": distance,
		})
	if _cursor >= _enemies.size():
		_cursor = 0
		_stage = Stage.CLUSTER
