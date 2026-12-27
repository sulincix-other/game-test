class_name DuelMatchService
extends Node
## Authoritative match-result owner for a 1v1 duel.
##
## It watches the two heroes' [HeroState] death signals and decides the outcome
## exactly once. Presentation nodes only react to [signal match_ended] to show
## the result overlay; they never compare health or declare a winner themselves.

signal match_ended(outcome: StringName)

const OUTCOME_PLAYER_WON: StringName = &"player_won"
const OUTCOME_PLAYER_LOST: StringName = &"player_lost"
const OUTCOME_DRAW: StringName = &"draw"

var _player_hero: HeroEntity = null
var _enemy_hero: HeroEntity = null
var _finished: bool = false
var _outcome: StringName = &""


## Binds the service to the two duel heroes. Reconfiguring resets the result.
func configure(player_hero: HeroEntity, enemy_hero: HeroEntity) -> void:
	_disconnect_states()
	_player_hero = player_hero
	_enemy_hero = enemy_hero
	_finished = false
	_outcome = &""
	_connect_state(_player_hero)
	_connect_state(_enemy_hero)


func is_finished() -> bool:
	return _finished


## Empty until the duel has ended, then one of the OUTCOME_* constants.
func get_outcome() -> StringName:
	return _outcome


func get_player_hero() -> HeroEntity:
	return _player_hero


func get_enemy_hero() -> HeroEntity:
	return _enemy_hero


func _connect_state(hero: HeroEntity) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	var state: HeroState = hero.get_hero_state()
	if state != null and not state.died.is_connected(_on_hero_died):
		state.died.connect(_on_hero_died)


func _disconnect_states() -> void:
	for hero: HeroEntity in [_player_hero, _enemy_hero]:
		if hero == null or not is_instance_valid(hero):
			continue
		var state: HeroState = hero.get_hero_state()
		if state != null and state.died.is_connected(_on_hero_died):
			state.died.disconnect(_on_hero_died)


func _on_hero_died() -> void:
	if _finished:
		return
	var player_alive: bool = _is_alive(_player_hero)
	var enemy_alive: bool = _is_alive(_enemy_hero)
	if player_alive and enemy_alive:
		return
	if not player_alive and not enemy_alive:
		_finish(OUTCOME_DRAW)
	elif enemy_alive:
		_finish(OUTCOME_PLAYER_LOST)
	else:
		_finish(OUTCOME_PLAYER_WON)


func _finish(outcome: StringName) -> void:
	_finished = true
	_outcome = outcome
	_disconnect_states()
	match_ended.emit(outcome)


func _is_alive(hero: HeroEntity) -> bool:
	if hero == null or not is_instance_valid(hero):
		return false
	var state: HeroState = hero.get_hero_state()
	return state != null and state.is_alive()


func _exit_tree() -> void:
	_disconnect_states()
