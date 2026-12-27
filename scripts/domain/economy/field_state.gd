class_name FieldState
extends RefCounted
## Pure, presentation-free runtime rules for a worker-tended Field building.
##
## A Field holds a finite food capacity. Workers harvest food from it (the
## gather-rate kind is [constant WORK_KIND], the deposited kind stays `food`)
## until it is depleted; the owner then pays wood to replant it, and after a
## regrow timer it refills to full capacity. The class never touches the scene
## tree or inventories: SkirmishWorld owns spending, timers and replication.

const WORK_KIND: StringName = &"farm"
const STATE_READY: StringName = &"ready"
const STATE_DEPLETED: StringName = &"depleted"
const STATE_RENEWING: StringName = &"renewing"

var _capacity: int = 0
var _renew_wood_cost: int = 0
var _renew_seconds: float = 0.0
var _remaining: int = 0
var _state: StringName = STATE_DEPLETED
var _renew_elapsed: float = 0.0


## Binds this state to [param definition]'s field tuning. Returns false (and
## resets to an unconfigured depleted state) for null or non-field definitions.
func configure(definition: BuildingDefinition) -> bool:
	_capacity = 0
	_renew_wood_cost = 0
	_renew_seconds = 0.0
	_remaining = 0
	_state = STATE_DEPLETED
	_renew_elapsed = 0.0
	if definition == null or not definition.is_field():
		return false
	_capacity = maxi(definition.field_food_capacity, 0)
	_renew_wood_cost = maxi(definition.field_renew_wood_cost, 0)
	_renew_seconds = _sanitize_non_negative(definition.field_renew_seconds)
	return _capacity > 0


## Pre-completion state: no food and depleted, no renew timer running.
func reset_for_construction() -> void:
	_remaining = 0
	_state = STATE_DEPLETED
	_renew_elapsed = 0.0


## Refills the field to full capacity and marks it ready.
func fill() -> void:
	_remaining = _capacity
	_state = STATE_READY
	_renew_elapsed = 0.0


## Removes up to [param amount] food from a ready field. Returns the amount
## actually taken; reaching zero moves the field into the depleted state.
func take(amount: int) -> int:
	if amount <= 0 or _state != STATE_READY or _remaining <= 0:
		return 0
	var taken: int = mini(amount, _remaining)
	_remaining -= taken
	if _remaining <= 0:
		_remaining = 0
		_state = STATE_DEPLETED
	return taken


## Starts the regrow timer. Only valid while depleted; returns true on success.
func begin_renew() -> bool:
	if _state != STATE_DEPLETED:
		return false
	_state = STATE_RENEWING
	_renew_elapsed = 0.0
	return true


## Advances the regrow timer while renewing. Returns true on the tick that
## completes renewal (the field is refilled to full capacity).
func advance(delta: float) -> bool:
	if _state != STATE_RENEWING or not is_finite(delta) or delta <= 0.0:
		return false
	_renew_elapsed += delta
	if _renew_seconds <= 0.0 or _renew_elapsed >= _renew_seconds - 0.000001:
		fill()
		return true
	return false


func get_state() -> StringName:
	return _state


func get_remaining() -> int:
	return _remaining


func get_capacity() -> int:
	return _capacity


func get_renew_wood_cost() -> int:
	return _renew_wood_cost


## Seconds left until the field finishes replanting (0 when not renewing).
func get_renew_seconds_left() -> float:
	if _state != STATE_RENEWING:
		return 0.0
	return maxf(_renew_seconds - _renew_elapsed, 0.0)


## Regrow progress in 0..1: 0 while depleted, ramping while renewing, 1 ready.
func get_renew_progress() -> float:
	if _state == STATE_READY:
		return 1.0
	if _state != STATE_RENEWING or _renew_seconds <= 0.0:
		return 0.0
	return clampf(_renew_elapsed / _renew_seconds, 0.0, 1.0)


func is_ready() -> bool:
	return _state == STATE_READY


func is_depleted() -> bool:
	return _state == STATE_DEPLETED


func is_renewing() -> bool:
	return _state == STATE_RENEWING


## Plain read-only snapshot for HUD view models, events and tests.
func get_snapshot() -> Dictionary:
	return {
		"state": _state,
		"remaining": _remaining,
		"capacity": _capacity,
		"renew_seconds_left": get_renew_seconds_left(),
		"renew_seconds_total": _renew_seconds,
		"renew_progress": get_renew_progress(),
		"renew_wood_cost": _renew_wood_cost,
	}


static func _sanitize_non_negative(value: float) -> float:
	if not is_finite(value) or value < 0.0:
		return 0.0
	return value
