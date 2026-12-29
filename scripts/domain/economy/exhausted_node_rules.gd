class_name ExhaustedNodeRules
extends RefCounted
## Exhausted resource node transition and auto-retargeting rules.
##
## Handles the state machine when a resource node is fully depleted:
## removal, worker auto-retarget to nearest same-kind node, feedback messages,
## and scarcity-based resource generation adjustments.

## Time (seconds) after a node depletion to suppress repeated "node empty" feedback
## for the same player/resource combination.
const RETARGET_FEEDBACK_COOLDOWN: float = 2.0

## Minimum distance (meters) for auto-retarget to find a new node.
const AUTO_RETARGET_RANGE: float = 60.0


## Checks if a resource node is fully exhausted (remaining <= 0).
static func is_exhausted(node: ResourceNodeEntity) -> bool:
	if node == null:
		return true
	return node.get_remaining() <= 0 and not node.is_sapling()


## Returns the feedback message when a node is exhausted.
static func get_exhausted_feedback(resource_kind: StringName, is_retarget: bool = false) -> String:
	var base_msg: String = "No more %s here." % String(resource_kind)
	if is_retarget:
		return base_msg + " Looking for another nearby source..."
	return base_msg


## Finds the nearest same-kind resource node to [param worker_position],
## excluding nodes that are occupied or owned by enemies.
##
## Returns the best ResourceNodeEntity or null if none found.
static func find_nearest_retarget_node(
	all_nodes: Array,
	resource_kind: StringName,
	worker_position: Vector3,
	worker_player_id: int,
	max_range: float = AUTO_RETARGET_RANGE,
	occupied_node_ids: Array[int] = [],
) -> ResourceNodeEntity:
	var best_node: ResourceNodeEntity = null
	var best_distance: float = max_range

	for raw_node: Variant in all_nodes:
		if not (raw_node is ResourceNodeEntity):
			continue
		var node: ResourceNodeEntity = raw_node as ResourceNodeEntity
		if not node.is_alive():
			continue
		if node.get_remaining() <= 0:
			continue
		if node.resource_kind != resource_kind:
			continue
		if node.entity_id in occupied_node_ids:
			continue

		# Skip enemy-owned resources (sheep, etc.).
		if node.get_owner_player_id() != 0 and node.get_owner_player_id() != worker_player_id:
			continue

		var distance: float = worker_position.distance_to(node.global_position)
		if distance < best_distance:
			best_distance = distance
			best_node = node

	return best_node


## Validates that a node can transition from "alive/working" to "exhausted".
static func can_exhaust_node(node: ResourceNodeEntity) -> bool:
	if node == null:
		return false
	return node.is_alive() and node.get_remaining() > 0


## Formats the exhaustion reason for network/replication purposes.
static func get_exhaustion_reason() -> StringName:
	return &"node_exhausted"


## Returns telemetry data for resource scarcity tracking.
static func get_scarcity_telemetry(
	all_nodes: Array,
	player_id: int,
) -> Dictionary:
	var counts: Dictionary = {}
	var total_resources: Dictionary = {}

	for raw_node: Variant in all_nodes:
		if not (raw_node is ResourceNodeEntity):
			continue
		var node: ResourceNodeEntity = raw_node as ResourceNodeEntity
		if not node.is_alive() or node.is_sapling():
			continue

		var kind: StringName = node.resource_kind
		if not kind in counts:
			counts[kind] = 0
			total_resources[kind] = 0

		counts[kind] += 1
		total_resources[kind] += node.get_remaining()

	return {
		"node_counts": counts,
		"total_resources": total_resources,
	}
