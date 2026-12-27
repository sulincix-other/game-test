class_name DedicatedClientCommandEndpoint
extends DuelCommandEndpoint
## Client-side duel intent endpoint for dedicated-server rooms.
##
## The input controller only knows [DuelCommandEndpoint]; this adapter forwards
## validated move/stop/attack intents of the local player's hero to
## [DedicatedRoomClient] (which sends `submit_*` RPCs to the dedicated server).
## It never mutates hero state locally: acceptance is observed via snapshots.

var _client: DedicatedRoomClient = null
var _local_slot: int = 1


## Wires the endpoint to the room client and the local player's room slot.
func configure(client: DedicatedRoomClient, local_slot: int) -> void:
	_client = client
	_local_slot = clampi(local_slot, 1, 2)


func request_move(hero: HeroEntity, destination: Vector3) -> bool:
	if not _can_control(hero) or not destination.is_finite():
		return false
	return _client.request_move(destination) == OK


func request_stop(hero: HeroEntity) -> bool:
	if not _can_control(hero):
		return false
	return _client.request_stop() == OK


func request_attack(attacker: HeroEntity, target: HeroEntity) -> bool:
	if not _can_control(attacker) or target == null or not is_instance_valid(target):
		return false
	var target_slot: int = target.owner_peer_id
	if target_slot == 0 or target_slot == _local_slot:
		return false
	return _client.request_attack(target_slot) == OK


## No-op on the wire: the server cancels an active attack when a move/stop
## intent for the same hero is accepted.
func cancel_attack(_hero: HeroEntity) -> void:
	pass


func get_client() -> DedicatedRoomClient:
	return _client


func get_local_slot() -> int:
	return _local_slot


func _can_control(hero: HeroEntity) -> bool:
	if _client == null or hero == null or not is_instance_valid(hero):
		return false
	if not _client.can_issue_commands():
		return false
	return hero.owner_peer_id == _local_slot
