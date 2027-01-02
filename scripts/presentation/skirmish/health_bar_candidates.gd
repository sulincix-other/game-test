extends RefCounted
## Candidate scanning and calm-unit fast-poll helpers for [WorldHealthBarLayer].
##
## Split out to keep the layer inside the 1000-line budget. Pure presentation:
## caches per-node kind/id metadata, sorts candidates with a packed int64 key
## (C++ sort) and skips full observation bookkeeping for calm full-health units.

const KIND_UNIT: StringName = &"unit"
const KIND_BUILDING: StringName = &"building"


## Deterministic per-entry visibility query schedule: spreads mass-battle fog
## checks across the interval instead of querying every entity on one frame.
## [param was_checked] is the entry's state before this check (true after the
## first check in the caller); the first next time adds a per-id phase offset.
static func staggered_visibility_next(
	entity_id: int, clock: float, interval: float, was_checked: bool
) -> float:
	var base: float = clock + interval
	if was_checked:
		return base
	return base + interval * float(posmod(entity_id * 37 + 11, 64)) / 64.0


static func collect_candidates(
	world: Object, entries: Dictionary, meta: Dictionary
) -> Dictionary:
	var result: Array[Node3D] = []
	var ids := PackedInt64Array()
	if world == null or not is_instance_valid(world) or not world.has_method("get_selectables"):
		return {"nodes": result, "ids": ids}
	var raw: Variant = world.call("get_selectables")
	if not (raw is Array):
		return {"nodes": result, "ids": ids}
	var nodes: Array[Node3D] = []
	var encoded := PackedInt64Array()
	for item: Variant in raw as Array:
		if not (item is Node3D) or not is_instance_valid(item as Node3D):
			continue
		var node: Node3D = item as Node3D
		# Resource nodes never render health bars; skip thousands of them before
		# the instance-id/meta dictionary lookup.
		if node is ResourceNodeEntity:
			continue
		var instance_key: int = node.get_instance_id()
		var node_meta: Variant = meta.get(instance_key)
		var node_id: int = 0
		var kind_code: int = 0
		if node_meta is Array and (node_meta as Array).size() == 2:
			node_id = int((node_meta as Array)[0])
			kind_code = int((node_meta as Array)[1])
		else:
			node_id = _entity_id(node)
			var kind: StringName = _entity_kind(node)
			if kind == KIND_UNIT:
				kind_code = 1
			elif kind == KIND_BUILDING:
				kind_code = 2
			if meta.size() > 8192:
				meta.clear()
			meta[instance_key] = [node_id, kind_code]
		if kind_code == 0:
			continue
		var slot_index: int = nodes.size()
		if slot_index >= 1048575 or node_id < 0:
			continue
		nodes.append(node)
		encoded.append((node_id << 20) | slot_index)
	encoded.sort()
	var count: int = encoded.size()
	result.resize(count)
	ids.resize(count)
	for index: int in range(count):
		var key: int = encoded[index]
		var slot_index: int = key & 0xFFFFF
		ids[index] = key >> 20
		result[index] = nodes[slot_index]
	return {"nodes": result, "ids": ids}


## Returns true when a calm full-health unit needed no observation bookkeeping
## this tick (updates its cached health baselines in place). Typed hot path:
## damaged/attacking/selected units exit early before polling extra callables.
## True for a calm unselected unit outside the camera frustum or draw range:
## it needs no observation or projection this pass.
static func is_offscreen_calm_unit(
	entry: WorldHealthBarLayer.Entry, entity: Node3D, layer: WorldHealthBarLayer
) -> bool:
	var camera: Camera3D = layer._last_camera
	if camera == null or not is_instance_valid(camera):
		return false
	if entry.needed or entry.alpha > 0.0 or entry.unit_entity == null or entry.unit_entity._selected:
		return false
	var unit_pos: Vector3 = entity.position
	if camera.is_position_behind(unit_pos):
		return true
	var max_draw: float = WorldHealthBarLayer.MAX_DRAW_DISTANCE
	return camera.global_position.distance_squared_to(unit_pos) > max_draw * max_draw


static func _entity_id(entity: Node3D) -> int:
	var raw: Variant = entity.get("entity_id")
	if raw is int or raw is float:
		return int(raw)
	return entity.get_instance_id()


static func _entity_kind(entity: Node3D) -> StringName:
	if not entity.has_method("get_entity_kind"):
		return &""
	return StringName(str(entity.call("get_entity_kind")))


## Rebuilds the layer's candidate node/id arrays in place (reused buffers, no
## intermediate sort/array allocations). Kind/id lookup results are cached per
## node instance id so repeated refreshes only touch the selectables list.
static func refresh_candidates(layer: WorldHealthBarLayer) -> void:
	layer._candidate_cache.clear()
	layer._candidate_ids.clear()
	var world: Node3D = layer._world
	if world == null or not is_instance_valid(world):
		return
	if world is SkirmishWorld:
		# Typed mass fast path: iterate maintained live lists directly instead of
		# building a selectables array + per-node metadata dictionary lookups.
		var skirmish: SkirmishWorld = world as SkirmishWorld
		var nodes_t: Array[Node3D] = layer._candidate_cache
		var ids_t: PackedInt64Array = layer._candidate_ids
		for unit: SkirmishUnitEntity in skirmish._unit_entities:
			if not is_instance_valid(unit) or unit._state == null or not unit._state._is_alive:
				continue
			nodes_t.append(unit)
			ids_t.append(unit.entity_id)
		for building: BuildingEntity in skirmish._building_entities:
			if not is_instance_valid(building) or not building.is_alive() or building.is_natural_feature():
				continue
			nodes_t.append(building)
			ids_t.append(building.entity_id)
		layer._candidate_ids = ids_t
		return
	if not world.has_method("get_selectables"):
		return
	var raw: Variant = world.call("get_selectables")
	if not (raw is Array):
		return
	var meta: Dictionary = layer._candidate_meta
	var ids: PackedInt64Array = layer._candidate_ids
	var nodes: Array[Node3D] = layer._candidate_cache
	for item: Variant in raw as Array:
		if not (item is Node3D):
			continue
		var node: Node3D = item as Node3D
		if not is_instance_valid(node):
			continue
		if node is ResourceNodeEntity:
			continue
		var instance_key: int = node.get_instance_id()
		var node_meta: Variant = meta.get(instance_key)
		var node_id: int = 0
		var kind_code: int = 0
		if node_meta is Array and (node_meta as Array).size() == 2:
			node_id = int((node_meta as Array)[0])
			kind_code = int((node_meta as Array)[1])
		else:
			node_id = _entity_id(node)
			var kind: StringName = _entity_kind(node)
			if kind == HealthBarRules.KIND_UNIT:
				kind_code = 1
			elif kind == HealthBarRules.KIND_BUILDING:
				kind_code = 2
			if meta.size() > 8192:
				meta.clear()
			meta[instance_key] = [node_id, kind_code]
		if kind_code == 0:
			continue
		nodes.append(node)
		ids.append(node_id)
	layer._candidate_ids = ids


## Exact top-K priority ranking (priority desc, entity id asc). Uses a
## linear top-K selection pass when observations exceed the visible bar limit
## so mass battles avoid a full GDScript custom-comparator sort.
static func rank_observations(
	observations: Array[HealthBarRules.Observation]
) -> Array[HealthBarRules.Observation]:
	var limit: int = maxi(HealthBarRules.MAX_VISIBLE_BARS, 0)
	if limit == 0:
		return [] as Array[HealthBarRules.Observation]
	for obs_item: HealthBarRules.Observation in observations:
		if obs_item == null:
			continue
		if not obs_item.priority_ready:
			obs_item.priority = HealthBarRules.priority(obs_item)
	if observations.size() > limit:
		# Exact top-K selection before sorting: avoids a full O(n log n)
		# custom-comparator sort of all 2,000 observations every cycle.
		var selected: Array[HealthBarRules.Observation] = []
		selected.resize(limit)
		var count: int = 0
		var worst_index: int = -1
		var worst_priority: float = INF
		var worst_id: int = 2147483647
		for obs_item: HealthBarRules.Observation in observations:
			if obs_item == null:
				continue
			if count < limit:
				selected[count] = obs_item
				count += 1
				if count == limit:
					for scan_index: int in range(limit):
						var cand: HealthBarRules.Observation = selected[scan_index]
						if (
							cand.priority < worst_priority
							or (
								is_equal_approx(cand.priority, worst_priority)
								and cand.entity_id > worst_id
							)
						):
							worst_priority = cand.priority
							worst_id = cand.entity_id
							worst_index = scan_index
				continue
			if (
				obs_item.priority > worst_priority
				or (
					is_equal_approx(obs_item.priority, worst_priority)
					and obs_item.entity_id < worst_id
				)
			):
				selected[worst_index] = obs_item
				worst_priority = INF
				worst_id = 2147483647
				worst_index = 0
				for scan_index: int in range(limit):
					var cand: HealthBarRules.Observation = selected[scan_index]
					if (
						cand.priority < worst_priority
						or (
							is_equal_approx(cand.priority, worst_priority)
							and cand.entity_id > worst_id
						)
					):
						worst_priority = cand.priority
						worst_id = cand.entity_id
						worst_index = scan_index
		if count < limit:
			selected.resize(count)
		selected.sort_custom(func(a: HealthBarRules.Observation, b: HealthBarRules.Observation) -> bool:
			if not is_equal_approx(a.priority, b.priority):
				return a.priority > b.priority
			return a.entity_id < b.entity_id
		)
		_clear_priority_ready(observations)
		return selected
	observations.sort_custom(func(a: HealthBarRules.Observation, b: HealthBarRules.Observation) -> bool:
		if not is_equal_approx(a.priority, b.priority):
			return a.priority > b.priority
		return a.entity_id < b.entity_id
	)
	var kept: Array[HealthBarRules.Observation] = []
	kept.assign(observations)
	_clear_priority_ready(observations)
	return kept


static func _clear_priority_ready(observations: Array[HealthBarRules.Observation]) -> void:
	for obs_item: HealthBarRules.Observation in observations:
		if obs_item != null:
			obs_item.priority_ready = false

## Mass-battle observation fast path for existing non-hero, non-worker military
## unit entries: merges the calm-unit skip with direct-field observation so each
## candidate reads its health/task/cooldown once, and computes the exact unit
## priority score while the values are already in locals.
static func observe_mass_unit(
	layer: WorldHealthBarLayer, entry: WorldHealthBarLayer.Entry,
	observations: Array[HealthBarRules.Observation], token: int
) -> bool:
	var unit: SkirmishUnitEntity = entry.unit_entity
	if unit == null:
		return false
	var ustate: UnitState = unit._state
	if ustate == null:
		return false
	var health: float = ustate._current_health
	var max_health: float = ustate.max_health
	var ratio: float = clampf(health / max_health, 0.0, 1.0) if max_health > 0.0 else 0.0
	var task: StringName = unit._task
	var selected: bool = false if layer._selection_empty else unit._selected
	var cooldown_active: bool = unit._attack_cooldown > HealthBarRules.ATTACK_COOLDOWN_EPSILON
	var clock: float = layer._clock
	var combat_recent: bool = (
		clock - entry.last_damage_time <= HealthBarRules.UNIT_COMBAT_LINGER + 0.0001
		or clock - entry.last_combat_time <= HealthBarRules.UNIT_COMBAT_LINGER + 0.0001
	)
	if not entry.needed and entry.alpha <= 0.0 \
			and ratio >= 1.0 - HealthBarRules.DAMAGED_EPSILON \
			and task != HealthBarRules.ATTACK_TASK_ID and not selected \
			and not cooldown_active and not combat_recent:
		entry.last_ratio = ratio
		entry.last_health = health
		entry.last_max_health = max_health
		entry.needed = false
		entry.seen_token = token
		return true
	var obs: HealthBarRules.Observation = entry.observation
	var owner_id: int = unit.owner_player_id
	if entry.hostile_owner != owner_id:
		entry.hostile_owner = owner_id
		entry.hostile_cached = layer._is_hostile(owner_id)
	obs.owner_player_id = owner_id
	obs.hostile = entry.hostile_cached
	obs.alive = true
	obs.visible_to_local = true
	obs.health = health
	obs.max_health = max_health
	obs.health_ratio = ratio
	obs.selected = selected
	obs.hero_mode_active = layer._hero_mode_active
	obs.in_attack_task = task == HealthBarRules.ATTACK_TASK_ID
	obs.attack_cooldown_active = cooldown_active
	entry.seen_token = token
	if ratio < entry.last_ratio - HealthBarRules.HEALTH_DROP_EPSILON:
		entry.last_damage_time = clock
		entry.last_combat_time = clock
	if obs.in_attack_task or cooldown_active:
		entry.last_combat_time = clock
	entry.last_ratio = ratio
	entry.last_health = health
	entry.last_max_health = max_health
	entry.last_constructed = true
	var elapsed_damage: float = HealthBarRules.UNIT_COMBAT_LINGER + 1000.0
	if entry.last_damage_time > -500000.0:
		elapsed_damage = maxf(clock - entry.last_damage_time, 0.0)
	var elapsed_combat: float = HealthBarRules.UNIT_COMBAT_LINGER + 1000.0
	if entry.last_combat_time > -500000.0:
		elapsed_combat = maxf(clock - entry.last_combat_time, 0.0)
	obs.elapsed_since_damage = elapsed_damage
	obs.elapsed_since_combat = elapsed_combat
	var needed: bool = (
		selected or obs.in_attack_task or cooldown_active
		or elapsed_combat <= HealthBarRules.UNIT_COMBAT_LINGER + 0.0001
		or elapsed_damage <= HealthBarRules.UNIT_COMBAT_LINGER + 0.0001
		or ratio < 1.0 - HealthBarRules.DAMAGED_EPSILON
	)
	entry.needed = needed
	if not needed:
		obs.priority_ready = false
		return true
	# Exact HealthBarRules.priority() unit score (non-hero mass combat units).
	var linger: float = HealthBarRules.UNIT_COMBAT_LINGER
	var damage: float = clampf(1.0 - ratio, 0.0, 1.0)
	var score: float = 0.0
	if selected:
		score += 25.0
	if obs.in_attack_task or cooldown_active:
		score += 30.0
	if damage > 0.0:
		score += 12.0 + damage * 28.0
	if elapsed_combat <= linger + 0.0001:
		score += 6.0 * clampf(1.0 - elapsed_combat / linger, 0.0, 1.0)
	if elapsed_damage <= linger + 0.0001:
		score += 4.0 * clampf(1.0 - elapsed_damage / linger, 0.0, 1.0)
	obs.priority = score
	obs.priority_ready = true
	observations.append(obs)
	return true
