class_name BridgeTransportGuard
extends RefCounted
## Transport-side precondition checks for [DedicatedServerBridge] outbound RPCs:
## server side, live transport, registered peer and connected ENet peer id.
## Pure helpers kept out of the RPC node so the bridge stays within budget.


## Returns OK when [param peer_id] may receive an RPC through [param node].
static func check_outbound(node: Node, known_peers: Dictionary, peer_id: int) -> Error:
	if node == null or not node.is_inside_tree():
		return ERR_UNCONFIGURED
	if not node.multiplayer.has_multiplayer_peer() or node.multiplayer.multiplayer_peer == null:
		return ERR_UNCONFIGURED
	if not node.multiplayer.is_server():
		return ERR_UNCONFIGURED
	if peer_id <= 0 or peer_id == DedicatedServerBridge.SERVER_PEER_ID:
		return ERR_INVALID_PARAMETER
	if not known_peers.has(peer_id):
		return ERR_UNAUTHORIZED
	# Never call rpc_id for a peer that is not on the live transport: Godot
	# logs an engine error for unknown peer ids.
	if node.multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return ERR_UNCONFIGURED
	var connected_peers: PackedInt32Array = node.multiplayer.get_peers()
	if not connected_peers.has(peer_id):
		return ERR_UNAUTHORIZED
	return OK


## Returns true when [param room_state] carries the minimum lobby fields a
## bridge client needs before accepting a room state snapshot.
static func is_room_state(room_state: Dictionary) -> bool:
	if not room_state.has("room_id") or not room_state.has("players") or not room_state.has("state"):
		return false
	if typeof(room_state["room_id"]) != TYPE_STRING:
		return false
	return room_state["players"] is Array
