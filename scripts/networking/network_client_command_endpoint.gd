class_name NetworkClientCommandEndpoint
extends DuelCommandEndpoint
## Client-side duel intent endpoint.
##
## The guest never mutates hero state locally. Each request is forwarded to the
## authoritative host (peer 1) through [DuelNetworkBridge] RPCs; acceptance is
## observed later via replicated snapshots and feedback. Requests fail (return
## false) while disconnected, before the session starts, or for heroes the
## local slot does not own.

const SERVER_PEER_ID: int = 1
const CLIENT_SLOT: int = 2

var _bridge: DuelNetworkBridge = null
var _local_slot: int = CLIENT_SLOT
var _session_active: bool = false


## Wires the endpoint to the RPC bridge. The session starts inactive.
func configure(bridge: DuelNetworkBridge, local_slot: int = CLIENT_SLOT) -> void:
	_bridge = bridge
	_local_slot = local_slot
	_session_active = false


## Enabled by NetworkDuel once the host's `session_started` arrives; disabled
## when the match ends or the connection drops.
func set_session_active(active: bool) -> void:
	_session_active = active


func is_session_active() -> bool:
	return _session_active


## True only when the session is live and the transport is connected to the host.
func can_submit() -> bool:
	if not _session_active:
		return false
	if _bridge == null or not is_instance_valid(_bridge):
		return false
	return _bridge.is_connected_client()


func request_move(hero: HeroEntity, destination: Vector3) -> bool:
	if not can_submit() or not _can_control(hero):
		return false
	if not destination.is_finite():
		return false
	return _bridge.request_move(destination) == OK


func request_stop(hero: HeroEntity) -> bool:
	if not can_submit() or not _can_control(hero):
		return false
	return _bridge.request_stop() == OK


func request_attack(attacker: HeroEntity, target: HeroEntity) -> bool:
	if not can_submit() or not _can_control(attacker):
		return false
	if target == null or not is_instance_valid(target):
		return false
	var target_slot: int = target.owner_peer_id
	if target_slot == 0 or target_slot == _local_slot:
		return false
	return _bridge.request_attack(target_slot) == OK


## No-op on the wire: the host cancels any active attack when a move or stop
## intent for the same hero is accepted.
func cancel_attack(_hero: HeroEntity) -> void:
	pass


func get_bridge() -> DuelNetworkBridge:
	return _bridge


func get_local_slot() -> int:
	return _local_slot


func _can_control(hero: HeroEntity) -> bool:
	return hero != null and is_instance_valid(hero) and hero.owner_peer_id == _local_slot
