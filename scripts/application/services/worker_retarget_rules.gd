class_name WorkerRetargetRules
extends RefCounted
## Pure, deterministic selection of a replacement resource node for a Worker
## whose gather target just depleted. Read-only over world queries: the Worker
## service still owns the authoritative order change.

## Minimum milliseconds between identical depletion notices per player/kind.
const NOTICE_THROTTLE_MS: int = 2500
## Depleted-node auto-retarget searches only this planar radius (metres).
const RETARGET_RADIUS: float = 12.0
const RETARGET_RADIUS_SQ: float = RETARGET_RADIUS * RETARGET_RADIUS


## Display label for a banked resource kind ("Wood", "Stone", "Gold", "Food").
static func deposit_kind_label(kind: StringName) -> String:
	match kind:
		&"wood":
			return "Wood"
		&"stone":
			return "Stone"
		&"gold":
			return "Gold"
		&"food":
			return "Food"
		&"iron":
			return "Iron"
		&"mana":
			return "Mana"
	return String(kind).capitalize() if kind != &"" else "Resource"


## Banked resource kind of [param node] ("wood"/"stone"/"gold"/"food"/...).
static func node_deposit_kind(node: ResourceNodeEntity) -> StringName:
	if node == null or not is_instance_valid(node):
		return &""
	var gathered: StringName = node.get_gathered_kind()
	if gathered == &"":
		return &""
	return HarvestState.get_deposit_kind(gathered)


## True when [param node] is a living, reachable, visible same-kind replacement
## for [param worker] (domain, yield, fog and animal ownership respected).
static func is_valid_retarget_node(
	world: Object, worker: SkirmishUnitEntity, node: ResourceNodeEntity,
	deposit_kind: StringName
) -> bool:
	if world == null or not is_instance_valid(world) or worker == null or not is_instance_valid(worker):
		return false
	if node == null or not is_instance_valid(node) or deposit_kind == &"":
		return false
	if not node.is_alive() or node.get_remaining() <= 0 or node.is_carried():
		return false
	if node_deposit_kind(node) != deposit_kind:
		return false
	var player_id: int = worker.owner_player_id
	if not ResourceAgeRules.is_unlocked(world, player_id, node.get_gathered_kind()):
		return false
	var naval_worker: bool = worker.definition != null and worker.definition.is_naval()
	if node.is_naval_kind() != naval_worker:
		return false
	if world.has_method("is_entity_visible_to"):
		if not bool(world.call("is_entity_visible_to", player_id, node)):
			return false
	if node.resource_kind == &"tree" and world.has_method("is_tree_work_occupied"):
		if bool(world.call("is_tree_work_occupied", node.entity_id, worker.entity_id)):
			return false
	if node.resource_kind == &"sheep" and node.get_stage() == ResourceNodeEntity.STAGE_ALIVE:
		var sheep_owner: int = node.get_owner_player_id()
		if sheep_owner != 0 and sheep_owner != player_id and not _same_team(world, player_id, sheep_owner):
			return false
	if naval_worker:
		if not world.has_method("can_naval_reach"):
			return false
		var from2 := Vector2(worker.global_position.x, worker.global_position.z)
		var to2 := Vector2(node.global_position.x, node.global_position.z)
		if not bool(world.call("can_naval_reach", from2, to2)):
			return false
	return true


## Nearest deterministic valid same-kind node (planar distance, ties by lowest
## entity_id). [param exclude_ids] skips the just-depleted/regrowing target.
static func find_nearest(
	world: Object, worker: SkirmishUnitEntity, deposit_kind: StringName,
	exclude_ids: Array[int] = []
) -> ResourceNodeEntity:
	if world == null or not is_instance_valid(world) or worker == null or not is_instance_valid(worker):
		return null
	if deposit_kind == &"" or not world.has_method("get_resource_nodes"):
		return null
	if world.has_method("collect_resource_nodes_in_rect"):
		return _find_nearest_spatial(world, worker, deposit_kind, exclude_ids)
	var raw: Variant = world.call("get_resource_nodes")
	if not (raw is Array):
		return null
	var best: ResourceNodeEntity = null
	var best_distance: float = INF
	var best_id: int = 0
	for entry: Variant in raw as Array:
		if not (entry is ResourceNodeEntity):
			continue
		var node: ResourceNodeEntity = entry as ResourceNodeEntity
		if exclude_ids.has(node.entity_id):
			continue
		if not is_valid_retarget_node(world, worker, node, deposit_kind):
			continue
		var dx: float = node.global_position.x - worker.global_position.x
		var dz: float = node.global_position.z - worker.global_position.z
		var distance: float = dx * dx + dz * dz
		if distance > RETARGET_RADIUS_SQ:
			continue
		var closer: bool = distance < best_distance - 0.000001
		var tie: bool = absf(distance - best_distance) <= 0.000001 and node.entity_id < best_id
		if best == null or closer or tie:
			best = node
			best_distance = distance
			best_id = node.entity_id
	return best


## Radius-bounded spatial query over the shared World3ResourceIndex 4 m cells.
## Deterministic result equals the full eligible-node scan: nearest planar
## squared distance, ties broken by lowest entity_id, within RETARGET_RADIUS.
static func _find_nearest_spatial(
	world: Object, worker: SkirmishUnitEntity, deposit_kind: StringName,
	exclude_ids: Array[int]
) -> ResourceNodeEntity:
	var origin: Vector3 = worker.global_position
	var rect := Rect2(
		origin.x - RETARGET_RADIUS, origin.z - RETARGET_RADIUS,
		RETARGET_RADIUS * 2.0, RETARGET_RADIUS * 2.0
	)
	var candidates: Array[ResourceNodeEntity] = []
	world.call("collect_resource_nodes_in_rect", rect, candidates, false)
	var best: ResourceNodeEntity = null
	var best_distance: float = INF
	var best_id: int = 0
	for node: ResourceNodeEntity in candidates:
		if node == null or not is_instance_valid(node) or exclude_ids.has(node.entity_id):
			continue
		var dx: float = node.global_position.x - origin.x
		var dz: float = node.global_position.z - origin.z
		var distance: float = dx * dx + dz * dz
		if distance > RETARGET_RADIUS_SQ:
			continue
		if not is_valid_retarget_node(world, worker, node, deposit_kind):
			continue
		var closer: bool = distance < best_distance - 0.000001
		var tie: bool = absf(distance - best_distance) <= 0.000001 and node.entity_id < best_id
		if best == null or closer or tie:
			best = node
			best_distance = distance
			best_id = node.entity_id
	if best != null:
		return best
	# Fallback for worlds whose spatial index is not populated in fixtures.
	if not world.has_method("get_resource_nodes"):
		return null
	var raw: Variant = world.call("get_resource_nodes")
	if not (raw is Array):
		return null
	for entry: Variant in raw as Array:
		if not (entry is ResourceNodeEntity):
			continue
		var node: ResourceNodeEntity = entry as ResourceNodeEntity
		if exclude_ids.has(node.entity_id):
			continue
		var dx2: float = node.global_position.x - origin.x
		var dz2: float = node.global_position.z - origin.z
		var distance2: float = dx2 * dx2 + dz2 * dz2
		if distance2 > RETARGET_RADIUS_SQ:
			continue
		if not is_valid_retarget_node(world, worker, node, deposit_kind):
			continue
		var closer2: bool = distance2 < best_distance - 0.000001
		var tie2: bool = absf(distance2 - best_distance) <= 0.000001 and node.entity_id < best_id
		if best == null or closer2 or tie2:
			best = node
			best_distance = distance2
			best_id = node.entity_id
	return best


static func _same_team(world: Object, first: int, second: int) -> bool:
	if world == null or not is_instance_valid(world) or not world.has_method("get_player_team"):
		return false
	return int(world.call("get_player_team", first)) == int(world.call("get_player_team", second))
