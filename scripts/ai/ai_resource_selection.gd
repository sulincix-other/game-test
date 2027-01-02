class_name AiResourceSelection
extends RefCounted
## Resource-node cache and selection helper extracted from [AiEconomyPlanner].
##
## When the world provides its shared incremental resource index, the per-kind
## cache reuses the world-maintained category arrays (food is filtered for
## hostile-owned live sheep) instead of rescanning every resource node whenever
## the resource revision changes. Deterministic ordering and tie-breaking stay
## identical to the previous full-scan implementation.

const INDEXED_KINDS: Array[StringName] = [
	&"wood", &"stone", &"gold", &"iron", &"fish", &"food",
]

var _ai: SkirmishAiController = null
var _kind_nodes_revision: int = -1
var _kind_nodes_home_island: int = -2
var _kind_nodes_cache: Dictionary = {}
var _kind_cache_valid: bool = false
var _world_index_backed: bool = false


func _init(ai: SkirmishAiController) -> void:
	_ai = ai


func nodes_of_kind(nodes: Array[ResourceNodeEntity], kind: StringName) -> Array[ResourceNodeEntity]:
	_ensure_kind_cache(nodes)
	var cached_variant: Variant = _kind_nodes_cache.get(kind)
	if cached_variant is Array:
		return cached_variant as Array[ResourceNodeEntity]
	return [] as Array[ResourceNodeEntity]


func has_node_of_kind(nodes: Array[ResourceNodeEntity], kind: StringName) -> bool:
	return not nodes_of_kind(nodes, kind).is_empty()


func _ensure_kind_cache(nodes: Array[ResourceNodeEntity]) -> void:
	var world: SkirmishWorld = _ai._world
	var revision: int = world._resource_node_revision if world != null else 0
	var is_island: bool = _ai._colony_planner.is_island_map()
	var home_island: int = _ai._naval_crossing.home_island() if is_island else -1
	if (
		_kind_cache_valid and _kind_nodes_revision == revision
		and _kind_nodes_home_island == home_island
	):
		return
	_kind_cache_valid = true
	_kind_nodes_revision = revision
	_kind_nodes_home_island = home_island
	_kind_nodes_cache.clear()
	_world_index_backed = false
	if world != null and world.has_method("get_resource_nodes_by_category"):
		_world_index_backed = true
		_fill_from_world_index(world, is_island, home_island)
		return
	_fill_from_nodes(nodes, is_island, home_island)


func _fill_from_world_index(
	world: SkirmishWorld, is_island: bool, home_island: int
) -> void:
	if not is_island:
		for kind: StringName in INDEXED_KINDS:
			if kind == &"food":
				continue
			_kind_nodes_cache[kind] = _filter_unlocked_nodes(
				world, world.get_resource_nodes_by_category(kind), kind
			)
		var food: Array[ResourceNodeEntity] = []
		for node: ResourceNodeEntity in world.get_resource_nodes_by_category(&"food"):
			if _ai._economy_planner._is_hostile_owned_live_sheep(node):
				continue
			food.append(node)
		_kind_nodes_cache[&"food"] = food
		return
	for kind: StringName in INDEXED_KINDS:
		var filtered: Array[ResourceNodeEntity] = []
		for node: ResourceNodeEntity in world.get_resource_nodes_by_category(kind):
			if not ResourceAgeRules.is_unlocked(world, _ai._player_id, kind):
				continue
			if kind == &"food" and _ai._economy_planner._is_hostile_owned_live_sheep(node):
				continue
			if (
				kind != &"fish"
				and _ai._naval_crossing.island_of(node.position) != home_island
			):
				continue
			filtered.append(node)
		_kind_nodes_cache[kind] = filtered


func _filter_unlocked_nodes(
	world: SkirmishWorld, nodes: Array[ResourceNodeEntity], kind: StringName
) -> Array[ResourceNodeEntity]:
	if ResourceAgeRules.is_unlocked(world, _ai._player_id, kind):
		return nodes
	return [] as Array[ResourceNodeEntity]


func _fill_from_nodes(
	nodes: Array[ResourceNodeEntity], is_island: bool, home_island: int
) -> void:
	for node: ResourceNodeEntity in nodes:
		if node == null or not is_instance_valid(node):
			continue
		if not node.is_alive() or node.get_remaining() <= 0 or node.is_carried():
			continue
		var kind: StringName
		if node.is_naval_kind():
			kind = &"fish"
		else:
			if _ai._economy_planner._is_hostile_owned_live_sheep(node):
				continue
			var gathered: StringName = node.get_gathered_kind()
			match gathered:
				&"berry", &"sheep", &"deer", &"boar":
					kind = &"food"
				_:
					kind = gathered
		if kind == &"":
			continue
		if not ResourceAgeRules.is_unlocked(_ai._world, _ai._player_id, kind):
			continue
		if (
			kind != &"fish" and is_island
			and _ai._naval_crossing.island_of(node.position) != home_island
		):
			continue
		var list_variant: Variant = _kind_nodes_cache.get(kind)
		var result: Array[ResourceNodeEntity]
		if list_variant is Array:
			result = list_variant as Array[ResourceNodeEntity]
		else:
			result = [] as Array[ResourceNodeEntity]
			_kind_nodes_cache[kind] = result
		result.append(node)


## Picks the nearest matching node skipping nodes blocked for this worker,
## boar-danger nodes and nodes already occupied by another gatherer. Falls back
## to occupied nodes (but never blocked/dangerous ones) when all are busy.
func pick_safe_node_of_kind(
	nodes: Array[ResourceNodeEntity], kind: StringName, from: Vector3, occupied: Dictionary,
	boar_positions: Array[Vector3], worker_id: int, allow_danger_fallback: bool = false
) -> ResourceNodeEntity:
	var kind_nodes: Array[ResourceNodeEntity] = nodes_of_kind(nodes, kind)
	var has_boars: bool = not boar_positions.is_empty()
	if kind == &"food":
		var best_docile_free: ResourceNodeEntity = null
		var best_docile_busy: ResourceNodeEntity = null
		var best_deer_free: ResourceNodeEntity = null
		var best_deer_busy: ResourceNodeEntity = null
		var best_boar_free: ResourceNodeEntity = null
		var best_boar_busy: ResourceNodeEntity = null
		var docile_free_sq: float = INF
		var docile_busy_sq: float = INF
		var deer_free_sq: float = INF
		var deer_busy_sq: float = INF
		var boar_free_sq: float = INF
		var boar_busy_sq: float = INF
		for node: ResourceNodeEntity in kind_nodes:
			if not _world_index_backed and (
				not node.is_alive() or node.get_remaining() <= 0 or node.is_carried()
			):
				continue
			if _ai._economy_planner._is_hostile_owned_live_sheep(node):
				continue
			if _ai._economy_planner._is_worker_node_blocked(worker_id, node.entity_id):
				continue
			var pos: Vector3 = node.position
			if has_boars and _ai._economy_planner._is_near_boar(pos, boar_positions):
				continue
			var dx: float = pos.x - from.x
			var dz: float = pos.z - from.z
			var dsq: float = dx * dx + dz * dz
			var busy: bool = int(occupied.get(node.entity_id, 0)) > 0
			var node_kind: StringName = node.resource_kind
			if node_kind == &"sheep" or node_kind == &"berry":
				if busy:
					if dsq < docile_busy_sq:
						docile_busy_sq = dsq
						best_docile_busy = node
				elif dsq < docile_free_sq:
					docile_free_sq = dsq
					best_docile_free = node
			elif node_kind == &"deer":
				if busy:
					if dsq < deer_busy_sq:
						deer_busy_sq = dsq
						best_deer_busy = node
				elif dsq < deer_free_sq:
					deer_free_sq = dsq
					best_deer_free = node
			elif node_kind == &"boar":
				if busy:
					if dsq < boar_busy_sq:
						boar_busy_sq = dsq
						best_boar_busy = node
				elif dsq < boar_free_sq:
					boar_free_sq = dsq
					best_boar_free = node
		if best_docile_free != null:
			return best_docile_free
		if best_docile_busy != null:
			return best_docile_busy
		if best_deer_free != null:
			return best_deer_free
		if best_deer_busy != null:
			return best_deer_busy
		if best_boar_free != null:
			return best_boar_free
		if best_boar_busy != null:
			return best_boar_busy
		if allow_danger_fallback:
			return pick_node_of_kind(nodes, kind, from)
		return null
	var best_free: ResourceNodeEntity = null
	var best_busy: ResourceNodeEntity = null
	var best_free_sq: float = INF
	var best_busy_sq: float = INF
	for node: ResourceNodeEntity in kind_nodes:
		if not _world_index_backed and (
			not node.is_alive() or node.get_remaining() <= 0 or node.is_carried()
		):
			continue
		if _ai._economy_planner._is_worker_node_blocked(worker_id, node.entity_id):
			continue
		var pos: Vector3 = node.position
		# On cramped shared-home island maps (island8) calm boars strike any
		# land unit in melee range, so wood/gold/stone nodes beside a boar are
		# as dangerous as food nodes. Open-sea/mainland maps keep the original
		# non-food selection behavior so their gold/wood economy is unchanged.
		if (
			has_boars and _ai._colony_planner.is_island_map()
			and _ai._naval_crossing._hostile_islands().has(
				_ai._naval_crossing.home_island()
			)
			and _ai._economy_planner._is_near_boar(pos, boar_positions)
		):
			continue
		var dx: float = pos.x - from.x
		var dz: float = pos.z - from.z
		var dsq: float = dx * dx + dz * dz
		if int(occupied.get(node.entity_id, 0)) > 0:
			if dsq < best_busy_sq:
				best_busy_sq = dsq
				best_busy = node
		elif dsq < best_free_sq:
			best_free_sq = dsq
			best_free = node
	if best_free != null:
		return best_free
	if best_busy != null:
		return best_busy
	if allow_danger_fallback:
		return pick_node_of_kind(nodes, kind, from)
	return null


func pick_node_of_kind(
	nodes: Array[ResourceNodeEntity], kind: StringName, from: Vector3
) -> ResourceNodeEntity:
	# Food-gatherers prefer docile sheep/berry bushes, then deer, then boar.
	if kind == &"food":
		for allowed: Array[StringName] in [
			[&"sheep", &"berry"] as Array[StringName],
			[&"deer"] as Array[StringName],
			[&"boar"] as Array[StringName],
		]:
			var pick: ResourceNodeEntity = nearest_node_matching(nodes, allowed, from)
			if pick != null:
				return pick
		return null
	var best: ResourceNodeEntity = null
	var best_distance: float = INF
	for node: ResourceNodeEntity in nodes_of_kind(nodes, kind):
		if not _world_index_backed and (
			not node.is_alive() or node.get_remaining() <= 0 or node.is_carried()
		):
			continue
		var distance: float = _ai._planar_distance(node.position, from)
		if distance < best_distance:
			best_distance = distance
			best = node
	return best


func nearest_node_matching(
	nodes: Array[ResourceNodeEntity], kinds: Array[StringName], from: Vector3
) -> ResourceNodeEntity:
	var best: ResourceNodeEntity = null
	var best_distance: float = INF
	for node: ResourceNodeEntity in nodes:
		if not node.is_alive() or node.get_remaining() <= 0 or node.is_naval_kind() or node.is_carried():
			continue
		if _ai._economy_planner._is_hostile_owned_live_sheep(node):
			continue
		if not kinds.has(node.resource_kind) or not _ai._query_cache._on_home_island(node.position):
			continue
		var distance: float = _ai._planar_distance(node.position, from)
		if distance < best_distance:
			best_distance = distance
			best = node
	return best
