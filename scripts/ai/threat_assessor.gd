class_name ThreatAssessor
extends RefCounted

const NearestPointIndexScript = preload("res://scripts/ai/ai_nearest_point_index.gd")
## Real-time threat assessment for one AI player.
##
## Consumes lightweight snapshots (own entities + enemy units) and produces a
## global smoothed threat level in 0..1, clustered hotspots sorted by severity
## and EventBus `threat_updated` publications for HUD/minimap providers.
## Pure rule logic: no scene tree, camera or UI dependencies. Deterministic:
## enemies are clustered by ascending id and hotspots are tie-broken by threat,
## enemy value and position so identical snapshots yield identical results.

const TOPIC_THREAT_UPDATED: StringName = &"threat_updated"
const DEFAULT_THREAT_RADIUS: float = 26.0
const DEFAULT_HOTSPOT_RADIUS: float = 7.0
const DEFAULT_REFERENCE_ARMY_VALUE: float = 120.0
const DEFAULT_SMOOTHING: float = 0.7
const DEFAULT_DECAY_RATE: float = 0.35
const DEFAULT_MAX_HOTSPOTS: int = 6
const DEFAULT_OWN_UNIT_VALUE: float = 30.0
const DEFAULT_OWN_BUILDING_VALUE: float = 60.0
const WORKER_VALUE_FACTOR: float = 0.4
const PROXIMITY_FLOOR: float = 0.45
const MIN_DROP_THRESHOLD: float = 0.005
const COST_VALUE_WEIGHTS: Dictionary = {
	"wood": 1.0, "stone": 1.25, "gold": 2.0, "food": 1.25, "iron": 2.5, "mana": 3.0,
}

var _player_id: int = 0
var _threat_radius: float = DEFAULT_THREAT_RADIUS
var _hotspot_radius: float = DEFAULT_HOTSPOT_RADIUS
var _reference_army_value: float = DEFAULT_REFERENCE_ARMY_VALUE
var _smoothing: float = DEFAULT_SMOOTHING
var _decay_rate: float = DEFAULT_DECAY_RATE
var _max_hotspots: int = DEFAULT_MAX_HOTSPOTS
var _publish_enabled: bool = true
var _publish_only_on_change: bool = false
var _threat_level: float = 0.0
var _raw_threat_level: float = 0.0
var _hotspots: Array[Dictionary] = []
var _evaluation_count: int = 0
var _last_published_level: float = -1.0
## Cached static unit/building definition combat values by definition object.
var _value_cache: Dictionary = {}
var _ring_dx: Array[PackedInt32Array] = []
var _ring_dz: Array[PackedInt32Array] = []


## Configures the assessed player and tuning options. Supported option keys:
## threat_radius, hotspot_radius, reference_army_value, smoothing (0..1),
## decay_rate, max_hotspots, publish_enabled, publish_only_on_change.
func configure(player_id: int, options: Dictionary = {}) -> void:
	_player_id = player_id
	_threat_radius = maxf(float(options.get("threat_radius", DEFAULT_THREAT_RADIUS)), 0.1)
	_hotspot_radius = maxf(float(options.get("hotspot_radius", DEFAULT_HOTSPOT_RADIUS)), 0.1)
	_reference_army_value = maxf(
		float(options.get("reference_army_value", DEFAULT_REFERENCE_ARMY_VALUE)), 0.0
	)
	_smoothing = clampf(float(options.get("smoothing", DEFAULT_SMOOTHING)), 0.0, 1.0)
	_decay_rate = maxf(float(options.get("decay_rate", DEFAULT_DECAY_RATE)), 0.0)
	_max_hotspots = maxi(int(options.get("max_hotspots", DEFAULT_MAX_HOTSPOTS)), 1)
	_publish_enabled = bool(options.get("publish_enabled", true))
	_publish_only_on_change = bool(options.get("publish_only_on_change", false))
	reset()


func get_player_id() -> int:
	return _player_id


func get_threat_level() -> float:
	return _threat_level


func get_raw_threat_level() -> float:
	return _raw_threat_level


func get_hotspots() -> Array[Dictionary]:
	return _hotspots.duplicate(true)


func get_evaluation_count() -> int:
	return _evaluation_count


func set_publish_enabled(enabled: bool) -> void:
	_publish_enabled = enabled


func is_publish_enabled() -> bool:
	return _publish_enabled


func reset() -> void:
	_threat_level = 0.0
	_raw_threat_level = 0.0
	_hotspots.clear()
	_evaluation_count = 0
	_last_published_level = -1.0


## Evaluates [param snapshot] and returns
## `{threat_level, raw_threat_level, hotspots, enemy_value_near, enemy_value_total,
##   hotspot_count, evaluated}`. Snapshot keys:
## - `own_entities`: Array of `{id, position: Vector3, kind, value?, is_worker?}`
## - `enemy_units`: Array of `{id, unit_id, position: Vector3, value?, definition?,
##   role?, tags?, is_worker?}`
## - optional `own_base_position: Vector3` used when no own entities exist.
func _ensure_ring_offsets(max_ring: int) -> void:
	while _ring_dx.size() <= max_ring:
		var ring: int = _ring_dx.size()
		var dxs: PackedInt32Array = PackedInt32Array()
		var dzs: PackedInt32Array = PackedInt32Array()
		if ring == 0:
			dxs.append(0)
			dzs.append(0)
		else:
			for d: int in range(-ring, ring + 1):
				dxs.append(d)
				dzs.append(-ring)
			for d: int in range(-ring, ring + 1):
				dxs.append(d)
				dzs.append(ring)
			for d: int in range(-ring + 1, ring):
				dxs.append(-ring)
				dzs.append(d)
			for d: int in range(-ring + 1, ring):
				dxs.append(ring)
				dzs.append(d)
		_ring_dx.append(dxs)
		_ring_dz.append(dzs)


func _query_nearest_sq(
	qx: float, qz: float, own_positions: PackedVector3Array, own_grid: Dictionary,
	inv_cell: float, cell_size: float, bounds: PackedInt32Array
) -> float:
	if own_positions.is_empty():
		return INF
	var cx0: int = floori(qx * inv_cell)
	var cz0: int = floori(qz * inv_cell)
	var max_ring: int = maxi(
		maxi(absi(cx0 - bounds[0]), absi(cx0 - bounds[1])),
		maxi(absi(cz0 - bounds[2]), absi(cz0 - bounds[3]))
	)
	var best_sq: float = INF
	var ring: int = 0
	while ring <= max_ring:
		if best_sq < INF and ring >= 2:
			var gap: float = float(ring - 1) * cell_size
			if gap * gap > best_sq:
				break
		_ensure_ring_offsets(ring)
		var dxs: PackedInt32Array = _ring_dx[ring]
		var dzs: PackedInt32Array = _ring_dz[ring]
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
					var point: Vector3 = own_positions[idx]
					var dx: float = qx - point.x
					var dz: float = qz - point.z
					var dsq: float = dx * dx + dz * dz
					if dsq < best_sq:
						best_sq = dsq
		ring += 1
	return best_sq


func _query_nearest_index(
	qx: float, qz: float, own_positions: PackedVector3Array, own_grid: Dictionary,
	inv_cell: float, cell_size: float, bounds: PackedInt32Array
) -> int:
	if own_positions.is_empty():
		return -1
	var cx0: int = floori(qx * inv_cell)
	var cz0: int = floori(qz * inv_cell)
	var max_ring: int = maxi(
		maxi(absi(cx0 - bounds[0]), absi(cx0 - bounds[1])),
		maxi(absi(cz0 - bounds[2]), absi(cz0 - bounds[3]))
	)
	var best_sq: float = INF
	var best_index: int = -1
	var ring: int = 0
	while ring <= max_ring:
		if best_index >= 0 and ring >= 2:
			var gap: float = float(ring - 1) * cell_size
			if gap * gap > best_sq:
				break
		_ensure_ring_offsets(ring)
		var dxs: PackedInt32Array = _ring_dx[ring]
		var dzs: PackedInt32Array = _ring_dz[ring]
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
					var point: Vector3 = own_positions[idx]
					var dx: float = qx - point.x
					var dz: float = qz - point.z
					var dsq: float = dx * dx + dz * dz
					if dsq < best_sq or (dsq == best_sq and (best_index < 0 or idx < best_index)):
						best_sq = dsq
						best_index = idx
		ring += 1
	return best_index


func _build_own_index(own_points: Array[Dictionary]) -> Dictionary:
	var own_count: int = own_points.size()
	var own_positions: PackedVector3Array = PackedVector3Array()
	own_positions.resize(own_count)
	var own_grid: Dictionary = {}
	var own_bounds: PackedInt32Array = PackedInt32Array()
	own_bounds.resize(4)
	own_bounds[0] = 2147483647
	own_bounds[1] = -2147483647
	own_bounds[2] = 2147483647
	own_bounds[3] = -2147483647
	# Fine grid (~2-4.5 m cells): dense 1000v1000 formations pack hundreds of
	# units into a coarse hotspot-sized cell, making per-enemy nearest queries
	# quadratic. Nearest queries + hotspot own-value sums both use this grid.
	var own_cell: float = clampf(_hotspot_radius * 0.375, 2.0, 4.5)
	if not is_finite(own_cell) or own_cell <= 0.0:
		own_cell = DEFAULT_HOTSPOT_RADIUS * 0.375
	var own_inv_cell: float = 1.0 / own_cell
	for point_index: int in range(own_count):
		var own_pos: Vector3 = own_points[point_index]["position"] as Vector3
		own_positions[point_index] = own_pos
		var cell_x: int = floori(own_pos.x * own_inv_cell)
		var cell_z: int = floori(own_pos.z * own_inv_cell)
		var key: int = (cell_x & 0xffff) | ((cell_z & 0xffff) << 16)
		var bucket: Variant = own_grid.get(key)
		if bucket is Array:
			(bucket as Array).append(point_index)
		else:
			own_grid[key] = [point_index]
		if cell_x < own_bounds[0]: own_bounds[0] = cell_x
		if cell_x > own_bounds[1]: own_bounds[1] = cell_x
		if cell_z < own_bounds[2]: own_bounds[2] = cell_z
		if cell_z > own_bounds[3]: own_bounds[3] = cell_z
	return {
		"positions": own_positions, "grid": own_grid, "inv_cell": own_inv_cell,
		"cell": own_cell, "bounds": own_bounds,
	}


func _evaluate_prepared(
	own_points: Array[Dictionary], own_positions: PackedVector3Array, own_grid: Dictionary,
	own_inv_cell: float, own_cell: float, own_bounds: PackedInt32Array,
	candidates: Array[Dictionary], raw_total: float
) -> Dictionary:
	var clusters: Array[Dictionary] = _cluster_enemies(candidates, own_points)
	var hotspots: Array[Dictionary] = _finalize_hotspots(
		clusters, own_points, own_positions, own_grid, own_inv_cell, own_cell, own_bounds
	)
	_apply_global_threat(hotspots)
	_evaluation_count += 1
	_publish_if_needed()
	return {
		"threat_level": _threat_level,
		"raw_threat_level": _raw_threat_level,
		"hotspots": _hotspots.duplicate(true),
		"enemy_value_near": _sum_enemy_value(candidates),
		"enemy_value_total": raw_total,
		"hotspot_count": _hotspots.size(),
	}


func evaluate(snapshot: Dictionary) -> Dictionary:
	var own_entities: Array = snapshot.get("own_entities", []) as Array
	var enemy_units: Array = snapshot.get("enemy_units", []) as Array
	var base_position: Variant = snapshot.get("own_base_position", null)
	var own_points: Array[Dictionary] = _collect_own_points(own_entities, base_position)
	var index: Dictionary = _build_own_index(own_points)
	var own_positions: PackedVector3Array = index["positions"] as PackedVector3Array
	var own_grid: Dictionary = index["grid"] as Dictionary
	var own_inv_cell: float = float(index["inv_cell"])
	var own_cell: float = float(index["cell"])
	var own_bounds: PackedInt32Array = index["bounds"] as PackedInt32Array
	var candidates: Array[Dictionary] = _collect_enemy_candidates(
		enemy_units, own_points, own_positions, own_grid, own_inv_cell, own_cell, own_bounds
	)
	var raw_total: float
	if snapshot.has("enemy_value_total"):
		raw_total = float(snapshot["enemy_value_total"])
	else:
		raw_total = _sum_raw_enemy_value(enemy_units)
	return _evaluate_prepared(
		own_points, own_positions, own_grid, own_inv_cell, own_cell, own_bounds,
		candidates, raw_total
	)


## Decays threat toward zero while no fresh evaluation reports enemies.
## Returns the new smoothed threat level.
func advance(delta: float) -> float:
	if delta <= 0.0 or not is_finite(delta):
		return _threat_level
	var drop: float = _decay_rate * delta
	_threat_level = clampf(_threat_level - drop, 0.0, 1.0)
	_raw_threat_level = clampf(_raw_threat_level - drop, 0.0, 1.0)
	if _threat_level <= MIN_DROP_THRESHOLD and _raw_threat_level <= MIN_DROP_THRESHOLD:
		_threat_level = 0.0
		_raw_threat_level = 0.0
	for hotspot: Dictionary in _hotspots:
		hotspot["threat"] = clampf(float(hotspot.get("threat", 0.0)) - drop, 0.0, 1.0)
	_hotspots = _hotspots.filter(func(entry: Dictionary) -> bool:
		return float(entry.get("threat", 0.0)) > MIN_DROP_THRESHOLD)
	return _threat_level


func is_under_threat(threshold: float = 0.5) -> bool:
	return _threat_level >= threshold


## Highest-threat hotspot as a fresh Dictionary, or an empty Dictionary.
func get_highest_threat_hotspot() -> Dictionary:
	if _hotspots.is_empty():
		return {}
	return _hotspots[0].duplicate(true)


## Threat contributed by hotspots within [param radius] of [param position].
func get_threat_at(position: Vector3, radius: float = -1.0) -> float:
	var effective_radius: float = radius if radius > 0.0 else _hotspot_radius
	var combined: float = 0.0
	for hotspot: Dictionary in _hotspots:
		var hotspot_position: Vector3 = hotspot.get("position", Vector3.ZERO) as Vector3
		if _planar_distance(hotspot_position, position) > effective_radius:
			continue
		combined = 1.0 - (1.0 - combined) * (1.0 - clampf(float(hotspot.get("threat", 0.0)), 0.0, 1.0))
	return combined


## Per-assessor cache for static definition combat values (definitions are
## immutable during a match, so repeated per-unit estimates are avoided).
func _cached_definition_value(definition: Variant) -> float:
	if definition == null:
		return estimate_definition_value(null)
	var cached: Variant = _value_cache.get(definition)
	if cached != null:
		return float(cached)
	var value: float = estimate_definition_value(definition)
	_value_cache[definition] = value
	return value


## Estimated combat value of a unit from explicit value, definition stats or
## weighted cost. Works with UnitDefinition duck-typing (`get_cost`, fields).
static func estimate_definition_value(definition: Variant) -> float:
	var weighted: float = 0.0
	var health: float = 0.0
	var damage: float = 0.0
	if definition is UnitDefinition:
		var unit_def: UnitDefinition = definition as UnitDefinition
		weighted = (
			float(unit_def.wood_cost)
			+ float(unit_def.stone_cost) * 1.25
			+ float(unit_def.gold_cost) * 2.0
			+ float(unit_def.food_cost) * 1.25
			+ float(unit_def.iron_cost) * 2.5
			+ float(unit_def.mana_cost) * 3.0
		)
		health = unit_def.max_health
		damage = unit_def.attack_damage
	elif definition is BuildingDefinition:
		var building_def: BuildingDefinition = definition as BuildingDefinition
		weighted = (
			float(building_def.wood_cost)
			+ float(building_def.stone_cost) * 1.25
			+ float(building_def.gold_cost) * 2.0
			+ float(building_def.food_cost) * 1.25
			+ float(building_def.iron_cost) * 2.5
			+ float(building_def.mana_cost) * 3.0
		)
		health = building_def.max_health
		damage = building_def.attack_damage
	elif definition != null and definition is Object:
		var cost: Dictionary = {}
		var cost_value: Variant = (definition as Object).call("get_cost")
		if cost_value is Dictionary:
			cost = cost_value as Dictionary
		for raw_kind: Variant in cost.keys():
			weighted += float(COST_VALUE_WEIGHTS.get(String(raw_kind), 1.0)) * float(cost[raw_kind])
		health = float((definition as Object).get("max_health"))
		damage = float((definition as Object).get("attack_damage"))
	return maxf(15.0, 15.0 + weighted * 0.5 + health * 0.15 + damage * 1.5)


static func estimate_unit_value(entry: Dictionary) -> float:
	var explicit: Variant = entry.get("value", null)
	if explicit != null and float(explicit) > 0.0:
		return float(explicit)
	var definition: Variant = entry.get("definition", null)
	if definition != null:
		return estimate_definition_value(definition)
	var cost: Dictionary = {}
	if entry.get("cost", null) is Dictionary:
		cost = entry.get("cost", {}) as Dictionary
	var weighted: float = 0.0
	for raw_kind: Variant in cost.keys():
		weighted += float(COST_VALUE_WEIGHTS.get(String(raw_kind), 1.0)) * float(cost[raw_kind])
	return maxf(15.0, 15.0 + weighted * 0.5 + 0.0 * 0.15 + 0.0 * 1.5)


## Duck-typed convenience adapter for SkirmishWorld: collects own units and
## buildings plus every enemy unit for [param enemy_player_ids] and evaluates.
## Direct world evaluation for [SkirmishWorld]: own bounding-box pruning skips
## hostile entries that cannot reach any own point before allocating per-enemy
## snapshot dictionaries. Duck-typed worlds fall back to the snapshot adapter.
func evaluate_world(world: Object, enemy_player_ids: Array[int] = []) -> Dictionary:
	if world == null:
		return evaluate({})
	if not (world is SkirmishWorld):
		return _evaluate_world_snapshot(world, enemy_player_ids)
	# Fast path for SkirmishWorld: builds own points and enemy candidates in a
	# single pass each instead of allocating intermediate snapshot dictionaries
	# and re-walking every entity (same ordering/threat math as evaluate()).
	var own_points: Array[Dictionary] = []
	var base_position: Variant = null
	var min_x: float = INF
	var max_x: float = -INF
	var min_z: float = INF
	var max_z: float = -INF
	var has_own: bool = false
	for raw: Variant in _world_list(world, "get_units", _player_id):
		if not (raw is SkirmishUnitEntity):
			continue
		var typed_own: SkirmishUnitEntity = raw as SkirmishUnitEntity
		var own_pos: Vector3 = typed_own.global_position
		var own_value: float = DEFAULT_OWN_UNIT_VALUE
		if typed_own._is_worker_cached:
			own_value = _cached_definition_value(typed_own.definition) * WORKER_VALUE_FACTOR
		own_points.append({
			"id": typed_own.entity_id, "position": own_pos, "kind": &"unit", "value": own_value,
		})
		if own_pos.x < min_x: min_x = own_pos.x
		if own_pos.x > max_x: max_x = own_pos.x
		if own_pos.z < min_z: min_z = own_pos.z
		if own_pos.z > max_z: max_z = own_pos.z
		has_own = true
	for raw_building: Variant in _world_list(world, "get_buildings", _player_id):
		if not (raw_building is BuildingEntity):
			continue
		var typed_building: BuildingEntity = raw_building as BuildingEntity
		var building_pos: Vector3 = typed_building.global_position
		own_points.append({
			"id": typed_building.entity_id, "position": building_pos,
			"kind": &"building", "value": DEFAULT_OWN_BUILDING_VALUE,
		})
		if (
			typed_building.definition != null
			and typed_building.definition.building_id == &"building.campfire"
			and base_position == null
		):
			base_position = building_pos
		if building_pos.x < min_x: min_x = building_pos.x
		if building_pos.x > max_x: max_x = building_pos.x
		if building_pos.z < min_z: min_z = building_pos.z
		if building_pos.z > max_z: max_z = building_pos.z
		has_own = true
	if own_points.is_empty() and base_position is Vector3:
		own_points.append({
			"id": 0, "position": base_position as Vector3, "kind": &"base", "value": 0.0,
		})
	var index: Dictionary = _build_own_index(own_points)
	var own_positions: PackedVector3Array = index["positions"] as PackedVector3Array
	var own_grid: Dictionary = index["grid"] as Dictionary
	var own_inv_cell: float = float(index["inv_cell"])
	var own_cell: float = float(index["cell"])
	var own_bounds: PackedInt32Array = index["bounds"] as PackedInt32Array
	var threat_radius: float = _threat_radius
	if not is_finite(threat_radius) or threat_radius < 0.0:
		threat_radius = DEFAULT_THREAT_RADIUS
	var threat_sq: float = threat_radius * threat_radius
	var reach_min_x: float = min_x - threat_radius
	var reach_max_x: float = max_x + threat_radius
	var reach_min_z: float = min_z - threat_radius
	var reach_max_z: float = max_z + threat_radius
	var candidates: Array[Dictionary] = []
	var raw_total: float = 0.0
	var sorted_ok: bool = true
	var previous_id: int = -1
	var previous_unit_id: StringName = &""
	var empty_tags: Array[StringName] = []
	for enemy_player_id: int in enemy_player_ids:
		if enemy_player_id == _player_id:
			continue
		for raw: Variant in _world_list(world, "get_units", enemy_player_id):
			if not (raw is SkirmishUnitEntity):
				continue
			var typed_enemy: SkirmishUnitEntity = raw as SkirmishUnitEntity
			var enemy_def: UnitDefinition = typed_enemy.definition
			var base_value: float = _cached_definition_value(enemy_def)
			raw_total += base_value
			if not has_own:
				continue
			var enemy_pos: Vector3 = typed_enemy.global_position
			if (
				enemy_pos.x < reach_min_x or enemy_pos.x > reach_max_x
				or enemy_pos.z < reach_min_z or enemy_pos.z > reach_max_z
			):
				continue
			var nearest_sq: float = _query_nearest_sq(
				enemy_pos.x, enemy_pos.z, own_positions, own_grid, own_inv_cell, own_cell,
				own_bounds
			)
			if nearest_sq > threat_sq:
				continue
			var nearest_distance: float = sqrt(nearest_sq)
			var proximity: float = (
				clampf(1.0 - nearest_distance / threat_radius, 0.0, 1.0)
				if threat_radius > 0.0 else 0.0
			)
			var value: float = base_value
			if typed_enemy._is_worker_cached:
				value *= WORKER_VALUE_FACTOR
			var tags: Array[StringName] = empty_tags
			if enemy_def != null and not enemy_def.tags.is_empty():
				tags = enemy_def.tags
			var unit_id: StringName = enemy_def.unit_id if enemy_def != null else &""
			var role: StringName = enemy_def.role if enemy_def != null else &""
			var candidate_id: int = typed_enemy.entity_id
			if candidate_id < previous_id or (
				candidate_id == previous_id and String(unit_id) < String(previous_unit_id)
			):
				sorted_ok = false
			previous_id = candidate_id
			previous_unit_id = unit_id
			candidates.append({
				"id": candidate_id, "unit_id": unit_id, "role": role, "tags": tags,
				"position": enemy_pos, "value": value, "proximity": proximity,
				"nearest_distance": nearest_distance,
			})
	if not sorted_ok:
		candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if int(a["id"]) != int(b["id"]):
				return int(a["id"]) < int(b["id"])
			return String(a["unit_id"]) < String(b["unit_id"]))
	return _evaluate_prepared(
		own_points, own_positions, own_grid, own_inv_cell, own_cell, own_bounds,
		candidates, raw_total
	)


func _evaluate_world_snapshot(world: Object, enemy_player_ids: Array[int] = []) -> Dictionary:
	if world == null:
		return evaluate({})
	var snapshot: Dictionary = {"own_entities": [], "enemy_units": []}
	var own_entities: Array = snapshot["own_entities"] as Array
	var base_position: Variant = null
	for raw: Variant in _world_list(world, "get_units", _player_id):
		if raw is SkirmishUnitEntity:
			var typed_own: SkirmishUnitEntity = raw as SkirmishUnitEntity
			var own_worker: bool = typed_own._is_worker_cached
			var own_value: float = DEFAULT_OWN_UNIT_VALUE
			if own_worker:
				own_value = _cached_definition_value(typed_own.definition) * WORKER_VALUE_FACTOR
			own_entities.append({
				"id": typed_own.entity_id, "position": typed_own.global_position, "kind": &"unit",
				"definition": typed_own.definition, "is_worker": own_worker, "value": own_value,
			})
		elif raw is Object:
			var unit: Object = raw as Object
			var definition: Variant = _entity_definition(unit)
			var is_worker: bool = bool(unit.call("is_worker")) if unit.has_method("is_worker") else false
			own_entities.append({
				"id": _entity_id(unit), "position": _entity_position(unit), "kind": &"unit",
				"definition": definition, "is_worker": is_worker,
			})
	for raw: Variant in _world_list(world, "get_buildings", _player_id):
		if not (raw is Object):
			continue
		if raw is BuildingEntity:
			var typed_building: BuildingEntity = raw as BuildingEntity
			own_entities.append({
				"id": typed_building.entity_id, "position": typed_building.global_position,
				"kind": &"building",
			})
			if (
				typed_building.definition != null
				and typed_building.definition.building_id == &"building.campfire"
				and base_position == null
			):
				base_position = typed_building.global_position
			continue
		var building: Object = raw as Object
		var building_id: StringName = _definition_id(_entity_definition(building))
		own_entities.append({
			"id": _entity_id(building), "position": _entity_position(building),
			"kind": &"building",
		})
		if building_id == &"building.campfire" and base_position == null:
			base_position = _entity_position(building)
	var enemies: Array = snapshot["enemy_units"] as Array
	for enemy_player_id: int in enemy_player_ids:
		if enemy_player_id == _player_id:
			continue
		for raw: Variant in _world_list(world, "get_units", enemy_player_id):
			if not (raw is Object):
				continue
			if raw is SkirmishUnitEntity:
				var typed_enemy: SkirmishUnitEntity = raw as SkirmishUnitEntity
				var enemy_def: UnitDefinition = typed_enemy.definition
				var typed_entry: Dictionary = {
					"id": typed_enemy.entity_id, "position": typed_enemy.global_position,
					"unit_id": enemy_def.unit_id if enemy_def != null else &"",
					"definition": enemy_def,
					"value": _cached_definition_value(enemy_def),
				}
				if enemy_def != null:
					typed_entry["role"] = enemy_def.role
					typed_entry["tags"] = enemy_def.tags
				if typed_enemy._is_worker_cached:
					typed_entry["is_worker"] = true
				enemies.append(typed_entry)
				continue
			var enemy: Object = raw as Object
			var definition: Variant = _entity_definition(enemy)
			var entry: Dictionary = {
				"id": _entity_id(enemy), "position": _entity_position(enemy),
				"unit_id": _definition_id(definition), "definition": definition,
			}
			if definition != null and definition is Object:
				entry["role"] = (definition as Object).get("role")
				entry["tags"] = (definition as Object).get("tags")
			if enemy.has_method("is_worker") and bool(enemy.call("is_worker")):
				entry["is_worker"] = true
			enemies.append(entry)
	if base_position != null:
		snapshot["own_base_position"] = base_position
	return evaluate(snapshot)


func _collect_own_points(own_entities: Array, base_position: Variant) -> Array[Dictionary]:
	var points: Array[Dictionary] = []
	for raw: Variant in own_entities:
		if not (raw is Dictionary):
			continue
		var entry: Dictionary = raw as Dictionary
		var kind: StringName = StringName(String(entry.get("kind", &"unit")))
		var value: float = float(entry.get("value", -1.0))
		if value <= 0.0:
			if kind == &"building":
				value = DEFAULT_OWN_BUILDING_VALUE
			else:
				value = estimate_unit_value(entry) * WORKER_VALUE_FACTOR if bool(
					entry.get("is_worker", false)
				) else DEFAULT_OWN_UNIT_VALUE
		points.append({
			"id": int(entry.get("id", 0)),
			"position": _to_vector3(entry.get("position", Vector3.ZERO)),
			"kind": kind,
			"value": value,
		})
	if points.is_empty() and base_position is Vector3:
		points.append({
			"id": 0, "position": base_position as Vector3, "kind": &"base", "value": 0.0,
		})
	return points


func _collect_enemy_candidates(
	enemy_units: Array, own_points: Array[Dictionary], own_positions: PackedVector3Array,
	own_grid: Dictionary, inv_cell: float, cell_size: float, own_bounds: PackedInt32Array
) -> Array[Dictionary]:
	var candidates: Array[Dictionary] = []
	if own_points.is_empty():
		return candidates
	var threat_radius: float = _threat_radius
	if not is_finite(threat_radius) or threat_radius < 0.0:
		threat_radius = DEFAULT_THREAT_RADIUS
	var threat_sq: float = threat_radius * threat_radius
	var sorted_ok: bool = true
	var previous_id: int = -1
	var previous_unit_id: StringName = &""
	var empty_tags: Array[StringName] = []
	for raw: Variant in enemy_units:
		if not (raw is Dictionary):
			continue
		var entry: Dictionary = raw as Dictionary
		var position: Vector3 = _to_vector3(entry.get("position", Vector3.ZERO))
		var nearest_sq: float = _query_nearest_sq(
			position.x, position.z, own_positions, own_grid, inv_cell, cell_size, own_bounds
		)
		if nearest_sq > threat_sq:
			continue
		var nearest_distance: float = sqrt(nearest_sq)
		var proximity: float = (
			clampf(1.0 - nearest_distance / threat_radius, 0.0, 1.0)
			if threat_radius > 0.0 else 0.0
		)
		var value: float = estimate_unit_value(entry)
		if bool(entry.get("is_worker", false)):
			value *= WORKER_VALUE_FACTOR
		var raw_tags: Variant = entry.get("tags", null)
		var tags: Array[StringName] = empty_tags
		if raw_tags is Array and not (raw_tags as Array).is_empty():
			tags = []
			for tag: Variant in raw_tags as Array:
				tags.append(StringName(String(tag)))
		var unit_id: StringName = StringName(String(entry.get("unit_id", &"")))
		if unit_id == &"" and entry.get("definition", null) != null:
			unit_id = _definition_id(entry.get("definition", null))
		var candidate_id: int = int(entry.get("id", 0))
		if candidate_id < previous_id or (
			candidate_id == previous_id and String(unit_id) < String(previous_unit_id)
		):
			sorted_ok = false
		previous_id = candidate_id
		previous_unit_id = unit_id
		candidates.append({
			"id": candidate_id,
			"unit_id": unit_id,
			"role": StringName(String(entry.get("role", &""))),
			"tags": tags,
			"position": position,
			"value": value,
			"proximity": proximity,
			"nearest_distance": nearest_distance,
		})
	if not sorted_ok:
		candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if int(a["id"]) != int(b["id"]):
				return int(a["id"]) < int(b["id"])
			return String(a["unit_id"]) < String(b["unit_id"]))
	return candidates


func _cluster_enemies(
	candidates: Array[Dictionary], _own_points: Array[Dictionary]
) -> Array[Dictionary]:
	var clusters: Array[Dictionary] = []
	var cell_size: float = _hotspot_radius if _hotspot_radius > 0.0 else DEFAULT_HOTSPOT_RADIUS
	var inv_cell: float = 1.0 / cell_size
	# Cluster anchors bucketed in a hotspot-radius grid: only the 3x3
	# neighbourhood can hold an anchor within hotspot_radius of a candidate.
	# Tie order (later cluster index wins equal distances) matches the former
	# ascending linear scan deterministically.
	var buckets: Dictionary = {}
	for candidate: Dictionary in candidates:
		var position: Vector3 = candidate["position"] as Vector3
		var cell_x: int = floori(position.x * inv_cell)
		var cell_z: int = floori(position.z * inv_cell)
		var best_index: int = -1
		var best_distance: float = _hotspot_radius
		var dx_cell: int = -1
		while dx_cell <= 1:
			var cx: int = cell_x + dx_cell
			dx_cell += 1
			var dz_cell: int = -1
			while dz_cell <= 1:
				var cz: int = cell_z + dz_cell
				dz_cell += 1
				var key: int = (cx & 0xffff) | ((cz & 0xffff) << 16)
				var bucket: Variant = buckets.get(key)
				if not (bucket is Array):
					continue
				for cluster_index: int in (bucket as Array):
					var anchor: Vector3 = clusters[cluster_index]["anchor"] as Vector3
					var distance: float = _planar_distance(position, anchor)
					if distance < best_distance or (
						distance == best_distance and cluster_index > best_index
					):
						best_distance = distance
						best_index = cluster_index
		if best_index < 0:
			best_index = clusters.size()
			clusters.append({"anchor": position, "members": [candidate] as Array[Dictionary]})
			var new_key: int = (cell_x & 0xffff) | ((cell_z & 0xffff) << 16)
			var new_bucket: Variant = buckets.get(new_key)
			if new_bucket is Array:
				(new_bucket as Array).append(best_index)
			else:
				buckets[new_key] = [best_index]
		else:
			(clusters[best_index]["members"] as Array[Dictionary]).append(candidate)
	return clusters


func _finalize_hotspots(
	clusters: Array[Dictionary], own_points: Array[Dictionary],
	own_positions: PackedVector3Array, own_grid: Dictionary,
	inv_cell: float, cell_size: float, own_bounds: PackedInt32Array
) -> Array[Dictionary]:
	var hotspots: Array[Dictionary] = []
	var own_near_radius: float = _hotspot_radius * 1.5
	var own_count: int = own_points.size()
	var near_indices: Array[int] = []
	var own_ring_limit: int = int(ceil(own_near_radius * inv_cell)) + 1
	_ensure_ring_offsets(own_ring_limit)
	for cluster: Dictionary in clusters:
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
		var nearest_index: int = _query_nearest_index(
			centroid.x, centroid.z, own_positions, own_grid, inv_cell, cell_size, own_bounds
		)
		if nearest_index >= 0:
			var nearest_pos: Vector3 = own_positions[nearest_index]
			nearest_distance = _planar_distance(centroid, nearest_pos)
			target_entity_id = int(own_points[nearest_index]["id"])
		# Sum own values within 1.5 * hotspot radius via the coarse own grid,
		# visiting candidate indices in ascending original order so float
		# summation matches the former full ordered scan exactly.
		near_indices.clear()
		if own_count > 0:
			var cx0: int = floori(centroid.x * inv_cell)
			var cz0: int = floori(centroid.z * inv_cell)
			var ring: int = 0
			while ring <= own_ring_limit:
				var dxs: PackedInt32Array = _ring_dx[ring]
				var dzs: PackedInt32Array = _ring_dz[ring]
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
							near_indices.append(idx)
				ring += 1
		if near_indices.size() > 1:
			near_indices.sort()
		var own_near_value: float = 0.0
		for idx: int in near_indices:
			var own_position: Vector3 = own_positions[idx]
			if _planar_distance(centroid, own_position) <= own_near_radius:
				own_near_value += float(own_points[idx]["value"])
		var proximity: float = clampf(1.0 - nearest_distance / _threat_radius, 0.0, 1.0)
		var ratio: float = enemy_value / maxf(own_near_value + _reference_army_value, 0.001)
		var threat: float = clampf(ratio * (PROXIMITY_FLOOR + (1.0 - PROXIMITY_FLOOR) * proximity), 0.0, 1.0)
		hotspots.append({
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
	hotspots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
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
	if hotspots.size() > _max_hotspots:
		hotspots.resize(_max_hotspots)
	return hotspots


func _apply_global_threat(hotspots: Array[Dictionary]) -> void:
	var raw: float = 0.0
	for hotspot: Dictionary in hotspots:
		raw = 1.0 - (1.0 - raw) * (1.0 - clampf(float(hotspot["threat"]), 0.0, 1.0))
	_raw_threat_level = clampf(raw, 0.0, 1.0)
	_threat_level = clampf(lerpf(_threat_level, _raw_threat_level, _smoothing), 0.0, 1.0)
	_hotspots = hotspots


func _publish_if_needed() -> void:
	if not _publish_enabled:
		return
	if _publish_only_on_change and _last_published_level >= 0.0:
		if absf(_threat_level - _last_published_level) < MIN_DROP_THRESHOLD:
			return
	_last_published_level = _threat_level
	EventBus.publish(TOPIC_THREAT_UPDATED, {
		"player_id": _player_id,
		"threat_level": _threat_level,
		"threats": _hotspots.duplicate(true),
		"raw_threat_level": _raw_threat_level,
		"hotspot_count": _hotspots.size(),
	})


func _sum_enemy_value(candidates: Array[Dictionary]) -> float:
	var total: float = 0.0
	for candidate: Dictionary in candidates:
		total += float(candidate["value"])
	return total


func _sum_raw_enemy_value(enemy_units: Array) -> float:
	var total: float = 0.0
	for raw: Variant in enemy_units:
		if raw is Dictionary:
			total += estimate_unit_value(raw as Dictionary)
	return total


func _world_list(world: Object, method: StringName, player_id: int) -> Array:
	if not world.has_method(method):
		return []
	var value: Variant = world.call(method, player_id)
	return value as Array if value is Array else []


func _entity_definition(entity: Object) -> Variant:
	if entity.has_method("get_definition"):
		return entity.call("get_definition")
	var value: Variant = entity.get("definition")
	return value


func _definition_id(definition: Variant) -> StringName:
	if definition == null or not (definition is Object):
		return &""
	var value: Variant = (definition as Object).get("unit_id")
	if value is StringName and String(value) != "":
		return value as StringName
	value = (definition as Object).get("building_id")
	return value as StringName if value is StringName else &""


func _entity_id(entity: Object) -> int:
	var value: Variant = entity.get("entity_id")
	return int(value) if value != null else 0


func _entity_position(entity: Object) -> Vector3:
	if entity is Node3D:
		return (entity as Node3D).global_position
	var value: Variant = entity.get("global_position")
	return value as Vector3 if value is Vector3 else Vector3.ZERO


func _to_vector3(value: Variant) -> Vector3:
	return value as Vector3 if value is Vector3 else Vector3.ZERO


func _planar_distance(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)
