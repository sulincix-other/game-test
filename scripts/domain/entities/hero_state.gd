class_name HeroState
extends RefCounted
## Authoritative runtime state for one hero: owner, health and life state.
##
## This object is pure domain data. UI panels only read it and listen to its
## signals; they never write health. The authoritative host (local process or
## multiplayer listen server) keeps this state and replicates results to guests.

signal health_changed(current_health: float, max_health: float)
signal died()

var definition: HeroDefinition
var owner_peer_id: int = 1

var _current_health: float = 0.0
var _is_alive: bool = true


func _init(p_definition: HeroDefinition, p_owner_peer_id: int) -> void:
	assert(p_definition != null, "HeroState requires a HeroDefinition.")
	definition = p_definition
	owner_peer_id = p_owner_peer_id
	_current_health = definition.max_health
	_is_alive = _current_health > 0.0


## Applies authoritative damage. Non-positive amounts and dead heroes are ignored.
func apply_damage(amount: float) -> void:
	if amount <= 0.0 or not _is_alive:
		return
	var previous_health: float = _current_health
	_current_health = maxf(_current_health - amount, 0.0)
	if is_equal_approx(previous_health, _current_health):
		return
	health_changed.emit(_current_health, definition.max_health)
	if _current_health <= 0.0:
		_is_alive = false
		died.emit()


## Restores health up to the definition maximum. Dead heroes are not revived here.
func heal(amount: float) -> void:
	if amount <= 0.0 or not _is_alive:
		return
	var previous_health: float = _current_health
	_current_health = minf(_current_health + amount, definition.max_health)
	if not is_equal_approx(previous_health, _current_health):
		health_changed.emit(_current_health, definition.max_health)


func get_current_health() -> float:
	return _current_health


func get_max_health() -> float:
	return definition.max_health


func is_alive() -> bool:
	return _is_alive
