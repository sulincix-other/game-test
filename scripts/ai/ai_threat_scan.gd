extends RefCounted
## One threat evaluation of a live [SkirmishWorld], split into bounded slices
## so thousands of units never have to be scanned in a single tick. Slices are
## counted in entities, never wall-clock, which keeps decisions deterministic.

const OWN_PER_SLICE: int = 400
## Enemy slices are costlier than own slices (nearest-own grid query per unit),
## so a configured unit budget is split roughly 2:1 between own and enemy work
## to keep each threat slice bounded in 1000v1000 dense battles.
const ENEMIES_PER_SLICE: int = 32
const CLUSTER_PER_SLICE: int = 128
const HOTSPOT_CLUSTERS_PER_SLICE: int = 1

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
var _cluster_buckets: Dictionary = {}
var _cluster_cursor: int = 0
var _cluster_inv_cell: float = 1.0
var _cluster_radius_sq: float = 49.0
var _cluster_started: bool = false
var _hotspot_started: bool = false
var _hotspot_index: int = 0
var _hotspots: Array[Dictionary] = []
var _hotspot_own_values: PackedFloat32Array = PackedFloat32Array()
var _hotspot_own_ids: PackedInt32Array = PackedInt32Array()
var _hotspot_own_near_radius: float = 0.0
var _hotspot_own_near_radius_sq: float = 0.0
var _hotspot_own_ring_limit: int = 0
var _hotspot_near_indices: Array[int] = []


func _init(assessor: ThreatAssessor, world: SkirmishWorld, enemy_player_ids: Array[int]) -> void:
	_assessor = assessor
	var slice_cap: int = assessor.get_units_per_slice()
	if slice_cap > 0:
		_own_per_slice = slice_cap
		_enemies_per_slice = maxi(slice_cap / 4, 32)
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
			_step_cluster_slice()
		Stage.HOTSPOTS:
			_step_hotspot_slice()
	return _stage == Stage.DONE


## Incremental equivalent of [method ThreatAssessor._cluster_enemies]: same
## anchor/insertion/tie order, spread over deterministic candidate slices.
func _step_cluster_slice() -> void:
	if not _cluster_started:
		if not _sorted_ok:
			_candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return int(a["id"]) < int(b["id"]))
		_clusters = []
		_cluster_buckets = {}
		var cluster_radius: float = (
			_assessor._hotspot_radius if _assessor._hotspot_radius > 0.0
			else ThreatAssessor.DEFAULT_HOTSPOT_RADIUS
		)
		_cluster_inv_cell = 1.0 / cluster_radius
		_cluster_radius_sq = cluster_radius * cluster_radius
		_cluster_cursor = 0
		_cluster_started = true
	var end: int = mini(_cluster_cursor + CLUSTER_PER_SLICE, _candidates.size())
	while _cluster_cursor < end:
		var candidate: Dictionary = _candidates[_cluster_cursor]
		_cluster_cursor += 1
		var position: Vector3 = candidate["position"] as Vector3
		var cell_x: int = floori(position.x * _cluster_inv_cell)
		var cell_z: int = floori(position.z * _cluster_inv_cell)
		var best_index: int = -1
		var best_distance_sq: float = _cluster_radius_sq
		var dx_cell: int = -1
		while dx_cell <= 1:
			var cx: int = cell_x + dx_cell
			dx_cell += 1
			var dz_cell: int = -1
			while dz_cell <= 1:
				var cz: int = cell_z + dz_cell
				dz_cell += 1
				var key: int = (cx & 0xffff) | ((cz & 0xffff) << 16)
				var bucket: Variant = _cluster_buckets.get(key)
				if not (bucket is Array):
					continue
				for cluster_index: int in (bucket as Array):
					var anchor: Vector3 = _clusters[cluster_index]["anchor"] as Vector3
					var dx_anchor: float = position.x - anchor.x
					var dz_anchor: float = position.z - anchor.z
					var distance_sq: float = dx_anchor * dx_anchor + dz_anchor * dz_anchor
					if distance_sq < best_distance_sq or (
						distance_sq == best_distance_sq and cluster_index > best_index
					):
						best_distance_sq = distance_sq
						best_index = cluster_index
		if best_index < 0:
			best_index = _clusters.size()
			_clusters.append({
				"anchor": position, "members": [candidate] as Array[Dictionary],
			})
			var new_key: int = (cell_x & 0xffff) | ((cell_z & 0xffff) << 16)
			var new_bucket: Variant = _cluster_buckets.get(new_key)
			if new_bucket is Array:
				(new_bucket as Array).append(best_index)
			else:
				_cluster_buckets[new_key] = [best_index]
		else:
			(_clusters[best_index]["members"] as Array[Dictionary]).append(candidate)
	if _cluster_cursor < _candidates.size():
		return
	_cluster_cursor = 0
	_stage = Stage.HOTSPOTS


## Incremental equivalent of [method ThreatAssessor._finish_evaluation] /
## [method ThreatAssessor._finalize_hotspots]: one cluster per slice preserves
## exact per-cluster accumulation and final sort/publish order.
func _step_hotspot_slice() -> void:
	var own_count: int = _own_points.size()
	if not _hotspot_started:
		_hotspot_own_values.resize(own_count)
		_hotspot_own_ids.resize(own_count)
		for point_index: int in range(own_count):
			var own_point: Dictionary = _own_points[point_index]
			_hotspot_own_values[point_index] = float(own_point.get("value", 0.0))
			_hotspot_own_ids[point_index] = int(own_point.get("id", 0))
		_hotspot_own_near_radius = _assessor._hotspot_radius * 1.5
		_hotspot_own_near_radius_sq = (
			_hotspot_own_near_radius * _hotspot_own_near_radius
		)
		var inv_cell_init: float = float(_index["inv_cell"])
		_hotspot_own_ring_limit = int(ceil(_hotspot_own_near_radius * inv_cell_init)) + 1
		_assessor._ensure_ring_offsets(_hotspot_own_ring_limit)
		_hotspots = []
		_hotspot_index = 0
		_hotspot_started = true
	var own_positions: PackedVector3Array = _index["positions"] as PackedVector3Array
	var own_grid: Dictionary = _index["grid"] as Dictionary
	var inv_cell: float = float(_index["inv_cell"])
	var cell_size: float = float(_index["cell"])
	var own_bounds: PackedInt32Array = _index["bounds"] as PackedInt32Array
	var end: int = mini(
		_hotspot_index + HOTSPOT_CLUSTERS_PER_SLICE, _clusters.size()
	)
	while _hotspot_index < end:
		var cluster: Dictionary = _clusters[_hotspot_index]
		_hotspot_index += 1
		var members: Array[Dictionary] = cluster["members"] as Array[Dictionary]
		if members.is_empty():
			continue
		var centroid: Vector3 = Vector3.ZERO
		var enemy_value: float = 0.0
		var enemy_ids: Array[int] = []
		var unit_ids: Dictionary = {}
		var roles: Dictionary = {}
		var tags: Dictionary = {}
		for member: Dictionary in members:
			centroid += member["position"] as Vector3
			enemy_value += float(member["value"])
			enemy_ids.append(int(member["id"]))
			var unit_id: StringName = member["unit_id"] as StringName
			unit_ids[unit_id] = int(unit_ids.get(unit_id, 0)) + 1
			var role: StringName = member["role"] as StringName
			if role != &"":
				roles[role] = float(roles.get(role, 0.0)) + float(member["value"])
			for tag: StringName in member["tags"] as Array[StringName]:
				tags[tag] = float(tags.get(tag, 0.0)) + float(member["value"])
		centroid /= float(members.size())
		enemy_ids.sort()
		var nearest_distance: float = INF
		var target_entity_id: int = 0
		var nearest_index: int = _assessor._query_nearest_index(
			centroid.x, centroid.z, own_positions, own_grid, inv_cell, cell_size, own_bounds
		)
		if nearest_index >= 0:
			var nearest_pos: Vector3 = own_positions[nearest_index]
			nearest_distance = _assessor._planar_distance(centroid, nearest_pos)
			target_entity_id = _hotspot_own_ids[nearest_index]
		_hotspot_near_indices.clear()
		if own_count > 0:
			var cx0: int = floori(centroid.x * inv_cell)
			var cz0: int = floori(centroid.z * inv_cell)
			var ring: int = 0
			while ring <= _hotspot_own_ring_limit:
				var dxs: PackedInt32Array = _assessor._ring_dx[ring]
				var dzs: PackedInt32Array = _assessor._ring_dz[ring]
				var offset_index: int = 0
				var offset_count: int = dxs.size()
				while offset_index < offset_count:
					var cell_x: int = cx0 + dxs[offset_index]
					var cell_z: int = cz0 + dzs[offset_index]
					offset_index += 1
					var key: int = (cell_x & 0xffff) | ((cell_z & 0xffff) << 16)
					var bucket: Variant = own_grid.get(key)
					if bucket is Array:
						for idx: int in (bucket as Array):
							_hotspot_near_indices.append(idx)
				ring += 1
		if _hotspot_near_indices.size() > 1:
			_hotspot_near_indices.sort()
		var own_near_value: float = 0.0
		for idx: int in _hotspot_near_indices:
			var own_position: Vector3 = own_positions[idx]
			var own_dx: float = centroid.x - own_position.x
			var own_dz: float = centroid.z - own_position.z
			if (
				absf(own_dx) <= _hotspot_own_near_radius
				and absf(own_dz) <= _hotspot_own_near_radius
				and own_dx * own_dx + own_dz * own_dz <= _hotspot_own_near_radius_sq
			):
				own_near_value += _hotspot_own_values[idx]
		var proximity: float = clampf(
			1.0 - nearest_distance / _assessor._threat_radius, 0.0, 1.0
		)
		var ratio: float = enemy_value / maxf(
			own_near_value + _assessor._reference_army_value, 0.001
		)
		var threat: float = clampf(
			ratio * (ThreatAssessor.PROXIMITY_FLOOR
				+ (1.0 - ThreatAssessor.PROXIMITY_FLOOR) * proximity),
			0.0, 1.0
		)
		_hotspots.append({
			"position": centroid,
			"threat": threat,
			"enemy_value": enemy_value,
			"enemy_count": members.size(),
			"nearest_distance": nearest_distance,
			"target_entity_id": target_entity_id,
			"enemy_ids": enemy_ids,
			"unit_ids": unit_ids,
			"roles": roles,
			"tags": tags,
		})
	if _hotspot_index < _clusters.size():
		return
	_hotspots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var threat_a: float = float(a["threat"])
		var threat_b: float = float(b["threat"])
		if absf(threat_a - threat_b) > 0.0001:
			return threat_a > threat_b
		var value_a: float = float(a["enemy_value"])
		var value_b: float = float(b["enemy_value"])
		if absf(value_a - value_b) > 0.0001:
			return value_a > value_b
		var pos_a: Vector3 = a["position"] as Vector3
		var pos_b: Vector3 = b["position"] as Vector3
		if absf(pos_a.x - pos_b.x) > 0.0001:
			return pos_a.x < pos_b.x
		return pos_a.z < pos_b.z)
	if _hotspots.size() > _assessor._max_hotspots:
		_hotspots.resize(_assessor._max_hotspots)
	_assessor._apply_global_threat(_hotspots)
	_assessor._evaluation_count += 1
	_assessor._publish_if_needed()
	result = {
		"threat_level": _assessor._threat_level,
		"raw_threat_level": _assessor._raw_threat_level,
		"hotspots": _assessor._hotspots.duplicate(true),
		"enemy_value_near": _assessor._sum_enemy_value(_candidates),
		"enemy_value_total": _raw_total,
		"hotspot_count": _assessor._hotspots.size(),
	}
	_stage = Stage.DONE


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
		_add_own_point(unit.entity_id, unit.position, &"unit", value)
	if _cursor < _own_units.size():
		return
	for raw: Variant in _own_buildings:
		if is_instance_valid(raw):
			var building: BuildingEntity = raw as BuildingEntity
			_add_own_point(
				building.entity_id, building.position, &"building",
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
		var position: Vector3 = enemy.position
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
