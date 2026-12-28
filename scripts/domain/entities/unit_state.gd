class_name UnitState
extends RefCounted
## Pure authoritative runtime health state for one skirmish unit or building.
##
## Presentation and AI code only read this state or listen to its signals; the
## SkirmishWorld simulation is the only writer of damage and healing.

signal health_changed(current_health: float, max_health: float)
signal died()

var owner_player_id: int = 0
var max_health: float = 100.0

var _current_health: float = 100.0
var _is_alive: bool = true


func _init(p_owner_player_id: int = 0, p_max_health: float = 100.0) -> void:
	owner_player_id = p_owner_player_id
	max_health = maxf(p_max_health, 0.0)
	_current_health = max_health
	_is_alive = _current_health > 0.0


## Applies authoritative damage. Non-positive amounts and dead states are ignored.
func apply_damage(amount: float) -> void:
	if amount <= 0.0 or not is_finite(amount) or not _is_alive:
		return
	var previous_health: float = _current_health
	_current_health = maxf(_current_health - amount, 0.0)
	# Death must resolve before the approximate-equality early-out: a lethal hit
	# that leaves only sub-epsilon health would otherwise clamp to zero while the
	# state stays alive and never emits died, becoming an unkillable target.
	if _current_health <= 0.0:
		if previous_health > 0.0:
			health_changed.emit(_current_health, max_health)
		_is_alive = false
		died.emit()
		return
	if is_equal_approx(previous_health, _current_health):
		return
	health_changed.emit(_current_health, max_health)


## Restores health up to the maximum. Dead states are not revived here.
func heal(amount: float) -> void:
	if amount <= 0.0 or not is_finite(amount) or not _is_alive:
		return
	var previous_health: float = _current_health
	_current_health = minf(_current_health + amount, max_health)
	if not is_equal_approx(previous_health, _current_health):
		health_changed.emit(_current_health, max_health)


## Updates the health ceiling, e.g. when a building completes an in-place
## upgrade. Heals to the new maximum by default; otherwise preserves the
## current health ratio. Never kills or revives the state.
func upgrade_max_health(new_max: float, heal_to_full: bool = true) -> void:
	if not is_finite(new_max) or new_max <= 0.0 or not _is_alive:
		return
	var ratio: float = get_health_ratio()
	max_health = new_max
	if heal_to_full:
		_current_health = max_health
	else:
		_current_health = clampf(ratio * max_health, 0.0, max_health)
	health_changed.emit(_current_health, max_health)


## Rescales the health ceiling when technology or age effects change
## [member max_health]. With [param preserve_ratio] the current health keeps its
## fraction of the ceiling (clamped to [1.0, max_health] while alive, so a
## living state never drops to zero); otherwise current health is clamped to the
## new ceiling. Dead states are never revived or modified. Emits
## [signal health_changed] when the ceiling or current health changed and never
## emits [signal died].
func rescale_max_health(new_max: float, preserve_ratio: bool = true) -> void:
	if not is_finite(new_max) or new_max <= 0.0 or not _is_alive:
		return
	var previous_max: float = max_health
	var previous_health: float = _current_health
	var ratio: float = get_health_ratio()
	max_health = new_max
	if preserve_ratio:
		_current_health = clampf(ratio * max_health, 0.0, max_health)
		if _current_health < 1.0:
			_current_health = minf(1.0, max_health)
	else:
		_current_health = minf(_current_health, max_health)
	if is_equal_approx(previous_max, max_health) and is_equal_approx(previous_health, _current_health):
		return
	health_changed.emit(_current_health, max_health)


## Changes the health ceiling to [param new_max]. When the ceiling grows and
## [param add_delta_to_current] is true (hero level-up), the same delta is
## added to current health so damage already taken is preserved without
## healing to full. Shrinking clamps current health; dead states are untouched.
func apply_max_health_change(new_max: float, add_delta_to_current: bool = true) -> void:
	if not is_finite(new_max) or new_max <= 0.0 or not _is_alive:
		return
	var previous_max: float = max_health
	var previous_health: float = _current_health
	var delta: float = new_max - previous_max
	max_health = new_max
	if add_delta_to_current and delta > 0.0:
		_current_health = minf(_current_health + delta, max_health)
	else:
		_current_health = clampf(_current_health, 1.0, max_health) if _current_health > 0.0 else _current_health
	if is_equal_approx(previous_max, max_health) and is_equal_approx(previous_health, _current_health):
		return
	health_changed.emit(_current_health, max_health)


func get_current_health() -> float:
	return _current_health


func get_max_health() -> float:
	return max_health


func get_health_ratio() -> float:
	return _current_health / max_health if max_health > 0.0 else 0.0


func is_alive() -> bool:
	return _is_alive
