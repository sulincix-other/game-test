class_name DuelCommandEndpoint
extends RefCounted
## Transport-independent boundary through which a player's duel intents travel.
##
## The input controller only knows this interface. Local and host-authoritative
## sessions call validation services directly ([LocalDuelCommandEndpoint]); a
## network client sends command requests to the server and never mutates
## authoritative hero state itself.

## Requests a ground move for [param hero]. Returns true when the intent was
## accepted locally (or handed to the transport for a network client).
func request_move(_hero: HeroEntity, _destination: Vector3) -> bool:
	return false


## Requests that [param hero] stop its current order.
func request_stop(_hero: HeroEntity) -> bool:
	return false


## Requests that [param attacker] attack [param target].
func request_attack(_attacker: HeroEntity, _target: HeroEntity) -> bool:
	return false


## Cancels any active attack order for [param hero] without touching movement.
func cancel_attack(_hero: HeroEntity) -> void:
	pass
