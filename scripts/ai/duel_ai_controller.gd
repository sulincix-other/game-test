class_name DuelAiController
extends Node
## Small AI opponent controller for the 1v1 duel vertical slice.
##
## The controller only submits attack intents through the authoritative
## [CombatService]; it never writes health, positions, cooldowns, or match
## results directly. Chase movement and damage resolution belong to the combat
## service, so the AI plays by the same rules as a human player.
##
## Decisions are made on a slow periodic tick instead of every frame. The
## controller waits [member initial_delay_seconds] before its first engage and
## retries an idle or rejected attack order every [member retarget_interval_seconds].

signal attack_requested(attacker: HeroEntity, target: HeroEntity)

@export_range(0.0, 10.0, 0.05) var initial_delay_seconds: float = 0.75
@export_range(0.05, 5.0, 0.05) var retarget_interval_seconds: float = 0.4

var _ai_hero: HeroEntity = null
var _opponent: HeroEntity = null
var _combat_service: CombatService = null
var _enabled: bool = false
var _elapsed: float = 0.0
var _retry_cooldown: float = 0.0


## Wires the AI to its hero, the opponent, and the authoritative combat service.
## Starts disabled until [method set_enabled] is called.
func configure(ai_hero: HeroEntity, opponent: HeroEntity, combat_service: CombatService) -> void:
	_cancel_active_order()
	_ai_hero = ai_hero
	_opponent = opponent
	_combat_service = combat_service
	_enabled = false
	reset_timers()


## Enables or disables AI decision making. Disabling cancels its attack order.
func set_enabled(enabled: bool) -> void:
	if _enabled == enabled:
		return
	_enabled = enabled
	if _enabled:
		_retry_cooldown = 0.0
	else:
		_cancel_active_order()


func is_enabled() -> bool:
	return _enabled


## Restarts the opening hesitation timer (used when a duel starts).
func reset_timers() -> void:
	_elapsed = 0.0
	_retry_cooldown = 0.0


## Advances AI decision making by [param delta] seconds. Public so tests can
## drive the controller deterministically without waiting real physics frames.
func advance(delta: float) -> void:
	if not _enabled or not is_finite(delta) or delta <= 0.0:
		return
	if not _has_valid_collaborators():
		return
	if not _is_alive(_ai_hero) or not _is_alive(_opponent):
		return

	_elapsed += delta
	_retry_cooldown = maxf(_retry_cooldown - delta, 0.0)
	if _elapsed < initial_delay_seconds:
		return

	# Already attacking the opponent: CombatService owns chase and swings.
	if _combat_service.is_attacking(_ai_hero):
		var current_target: HeroEntity = _combat_service.get_attack_target(_ai_hero)
		if current_target == _opponent:
			return
		_combat_service.cancel_attack(_ai_hero)

	if _retry_cooldown > 0.0:
		return
	_retry_cooldown = retarget_interval_seconds

	if _combat_service.request_attack(_ai_hero, _opponent):
		attack_requested.emit(_ai_hero, _opponent)


func _physics_process(delta: float) -> void:
	advance(delta)


func _cancel_active_order() -> void:
	if _has_valid_combat_service() and _ai_hero != null and is_instance_valid(_ai_hero):
		_combat_service.cancel_attack(_ai_hero)


func _has_valid_collaborators() -> bool:
	return (
		_ai_hero != null and is_instance_valid(_ai_hero)
		and _opponent != null and is_instance_valid(_opponent)
		and _has_valid_combat_service()
	)


func _has_valid_combat_service() -> bool:
	return _combat_service != null and is_instance_valid(_combat_service)


func _is_alive(hero: HeroEntity) -> bool:
	if hero == null or not is_instance_valid(hero):
		return false
	var state: HeroState = hero.get_hero_state()
	return state != null and state.is_alive()
