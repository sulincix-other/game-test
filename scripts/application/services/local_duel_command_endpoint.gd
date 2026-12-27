class_name LocalDuelCommandEndpoint
extends DuelCommandEndpoint
## Authoritative in-process command endpoint used by local and host sessions.
##
## It orchestrates move/stop validation through [HeroCommandService] and attack
## orders through [CombatService] so that mutually exclusive player intents
## (moving, stopping, attacking) always resolve cleanly. It never trusts UI
## state and never mutates hero runtime state directly.

var _command_service: HeroCommandService = null
var _combat_service: CombatService = null


## Wires the endpoint to the authoritative services. Call before handling input.
func configure(command_service: HeroCommandService, combat_service: CombatService) -> void:
	_command_service = command_service
	_combat_service = combat_service


func request_move(hero: HeroEntity, destination: Vector3) -> bool:
	if not _is_valid_command_service():
		return false
	var accepted: bool = _command_service.request_move(hero, destination)
	if accepted:
		_cancel_attack_safely(hero)
	return accepted


func request_stop(hero: HeroEntity) -> bool:
	if not _is_valid_command_service():
		return false
	_cancel_attack_safely(hero)
	return _command_service.request_stop(hero)


func request_attack(attacker: HeroEntity, target: HeroEntity) -> bool:
	if not _is_valid_command_service() or not _is_valid_combat_service():
		return false
	# Validate the attack intent first so a rejected attack does not interrupt
	# an existing move order. On success the attacker stops walking so the combat
	# service owns chase movement until the target is in range or the order ends.
	var accepted: bool = _combat_service.request_attack(attacker, target)
	if accepted:
		_command_service.request_stop(attacker)
	return accepted


func cancel_attack(hero: HeroEntity) -> void:
	_cancel_attack_safely(hero)


func get_command_service() -> HeroCommandService:
	return _command_service


func get_combat_service() -> CombatService:
	return _combat_service


func _cancel_attack_safely(hero: HeroEntity) -> void:
	if not _is_valid_combat_service():
		return
	_combat_service.cancel_attack(hero)


func _is_valid_command_service() -> bool:
	return _command_service != null and is_instance_valid(_command_service)


func _is_valid_combat_service() -> bool:
	return _combat_service != null and is_instance_valid(_combat_service)
