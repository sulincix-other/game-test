extends RefCounted
## Candidate scanning and calm-unit fast-poll helpers for [WorldHealthBarLayer].
##
## Split out to keep the layer inside the 1000-line budget. Pure presentation:
## caches per-node kind/id metadata, sorts candidates with a packed int64 key
## (C++ sort) and skips full observation bookkeeping for calm full-health units.

const KIND_UNIT: StringName = &"unit"
const KIND_BUILDING: StringName = &"building"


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
## this tick (updates its cached health baselines in place).
static func try_skip_calm_unit(entry: Variant, entity: Node3D, clock: float) -> bool:
	var h_now: float = float(entry.last_health)
	if entry.health_callable.is_valid():
		var raw_health: Variant = entry.health_callable.call()
		if raw_health is float or raw_health is int:
			h_now = float(raw_health)
	var max_hp: float = float(entry.last_max_health)
	var ratio_now: float = clampf(h_now / max_hp, 0.0, 1.0) if max_hp > 0.0 else 0.0
	var selected: bool = false
	if entry.selected_callable.is_valid() and bool(entry.selected_callable.call()):
		selected = true
	var task_now: StringName = &""
	if entry.task_callable.is_valid():
		var raw_task: Variant = entry.task_callable.call()
		if raw_task is StringName:
			task_now = raw_task as StringName
		elif raw_task is String:
			task_now = StringName(raw_task)
	var cooldown_now: float = 0.0
	if entry.cooldown_callable.is_valid():
		var raw_cd: Variant = entry.cooldown_callable.call()
		if raw_cd is float or raw_cd is int:
			cooldown_now = float(raw_cd)
	var in_combat: bool = task_now == HealthBarRules.ATTACK_TASK_ID \
		or cooldown_now > HealthBarRules.ATTACK_COOLDOWN_EPSILON
	var recently_hurt: bool = (
		clock - float(entry.last_damage_time) <= HealthBarRules.UNIT_COMBAT_LINGER + 0.0001
		or clock - float(entry.last_combat_time) <= HealthBarRules.UNIT_COMBAT_LINGER + 0.0001
	)
	if selected or in_combat or recently_hurt:
		return false
	if ratio_now < 1.0 - HealthBarRules.DAMAGED_EPSILON:
		return false
	if ratio_now < float(entry.last_ratio) - HealthBarRules.HEALTH_DROP_EPSILON:
		entry.last_damage_time = clock
		entry.last_combat_time = clock
	entry.last_ratio = ratio_now
	entry.last_health = h_now
	entry.needed = false
	return true


static func _entity_id(entity: Node3D) -> int:
	var raw: Variant = entity.get("entity_id")
	if raw is int or raw is float:
		return int(raw)
	return entity.get_instance_id()


static func _entity_kind(entity: Node3D) -> StringName:
	if not entity.has_method("get_entity_kind"):
		return &""
	return StringName(str(entity.call("get_entity_kind")))
