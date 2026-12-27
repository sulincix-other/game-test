class_name CombatAnimationFeedback
extends Node
## Presentation-only bridge from CombatService signals to animator pulses.
##
## Listens to `attack_order_accepted` and `attack_resolved` on a CombatService
## (or any duck-typed emitter with the same signals) and calls
## [method ProceduralAnimationBinder.notify_attack] / [method notify_hit].
## Building targets never shake: [method ProceduralAnimationBinder.notify_hit]
## returns false for building animators, so [signal hit_pulsed] is not emitted
## for them. It never changes combat state, damage or cooldowns and is not
## wired into any match scene by default; callers opt in with
## [method bind_combat_service].

signal attack_pulsed(entity: Node)
signal hit_pulsed(entity: Node)

var _service: Node = null


## Connects to the service's combat signals. Idempotent; returns false for an
## invalid service. Re-binding detaches from the previous service first.
func bind_combat_service(service: Node) -> bool:
	if service == null or not is_instance_valid(service):
		return false
	if service == _service:
		return true
	unbind_combat_service()
	_service = service
	if service.has_signal(&"attack_order_accepted"):
		service.connect(&"attack_order_accepted", _on_attack_order_accepted)
	if service.has_signal(&"attack_resolved"):
		service.connect(&"attack_resolved", _on_attack_resolved)
	return true


func unbind_combat_service() -> void:
	if _service != null and is_instance_valid(_service):
		if _service.has_signal(&"attack_order_accepted") and _service.is_connected(&"attack_order_accepted", _on_attack_order_accepted):
			_service.disconnect(&"attack_order_accepted", _on_attack_order_accepted)
		if _service.has_signal(&"attack_resolved") and _service.is_connected(&"attack_resolved", _on_attack_resolved):
			_service.disconnect(&"attack_resolved", _on_attack_resolved)
	_service = null


func get_bound_service() -> Node:
	if _service != null and is_instance_valid(_service):
		return _service
	return null


func _exit_tree() -> void:
	unbind_combat_service()


func _on_attack_order_accepted(attacker: Variant, _target: Variant) -> void:
	var node: Node = attacker as Node
	if node != null and ProceduralAnimationBinder.notify_attack(node):
		attack_pulsed.emit(node)


func _on_attack_resolved(attacker: Variant, target: Variant, _damage: float) -> void:
	var attacker_node: Node = attacker as Node
	if attacker_node != null and ProceduralAnimationBinder.notify_attack(attacker_node):
		attack_pulsed.emit(attacker_node)
	var target_node: Node = target as Node
	if target_node != null and ProceduralAnimationBinder.notify_hit(target_node):
		hit_pulsed.emit(target_node)
