class_name SkirmishCombatResolver
extends RefCounted
## Server-side combat rules helper for [SkirmishWorld].
##
## Routes live hits through [DamageMatrix], [CounterRules] and [SiegeRules],
## keeps optional per-unit [MoraleRules] state (rout/recovery/penalties) and
## exposes [CounterRules] advice for UI/AI. Pure logic with no scene tree
## dependency so every rule stays deterministic and testable headless.
##
## Legacy defaults: morale tracking is off unless the world's non-persisted
## `combat_morale_enabled` option is set; while disabled every query returns
## neutral values and no rout can trigger.

## Same-owner units within this planar radius feel an ally/leader death shock.
const MORALE_SHOCK_RADIUS: float = 8.0
## A unit counts as in combat for this long after attacking or taking damage.
const COMBAT_LINGER_SECONDS: float = 3.0
## Fraction of max health lost in one hit that applies the full
## [constant MoraleRules.EVENT_DELTAS] heavy-casualties shock.
const FULL_DAMAGE_SHOCK_RATIO: float = 0.25

var _morale_enabled: bool = false
var _morale: Dictionary = {}
var _morale_states: Dictionary = {}
var _combat_linger: Dictionary = {}


## Enables or disables morale tracking. Disabling clears transient state.
func set_morale_enabled(enabled: bool) -> void:
	_morale_enabled = enabled
	if not enabled:
		_morale.clear()
		_morale_states.clear()
		_combat_linger.clear()


func is_morale_enabled() -> bool:
	return _morale_enabled


## Clears all tracked units (called at match start).
func reset() -> void:
	_morale.clear()
	_morale_states.clear()
	_combat_linger.clear()


## Resolves one hit through the damage pipeline. Fortified/wall/building
## targets additionally pass through [SiegeRules.compute_wall_damage].
## Returns a DamageMatrix-shaped Dictionary extended with `wall_multiplier`,
## `pre_siege_damage`, `siege_keyword` and `total_multiplier`.
func resolve_damage(
	attacker_def: Variant,
	target_def: Variant,
	base_damage: float,
	context: Dictionary = {}
) -> Dictionary:
	var typed_context: Dictionary = context if context != null else {}
	if attacker_def != null and target_def != null and SiegeRules.is_fortification(target_def):
		return SiegeRules.compute_wall_damage(attacker_def, target_def, base_damage, typed_context)
	var result: Dictionary = DamageMatrix.resolve(attacker_def, target_def, base_damage, typed_context)
	if not result.has("wall_multiplier"):
		result["wall_multiplier"] = 1.0
	if not result.has("pre_siege_damage"):
		result["pre_siege_damage"] = float(result.get("damage", 0.0))
	if not result.has("siege_keyword"):
		result["siege_keyword"] = SiegeRules.get_siege_keyword(attacker_def)
	return result


## Read-only counter advice for one attacker/target pair (UI/AI hints).
func get_counter_hint(
	attacker_def: Variant, target_def: Variant, context: Dictionary = {}
) -> Dictionary:
	return CounterRules.get_counter_hint(attacker_def, target_def, context)


## Morale shock delta for losing health in one hit: scales the table-driven
## `heavy_casualties` event delta up to 100% at [constant FULL_DAMAGE_SHOCK_RATIO].
func compute_damage_shock(health_before: float, health_after: float, max_health: float) -> float:
	if not is_finite(health_before) or not is_finite(health_after) or not is_finite(max_health):
		return 0.0
	if max_health <= 0.0 or health_before <= health_after:
		return 0.0
	var loss_ratio: float = clampf((health_before - health_after) / max_health, 0.0, 1.0)
	if loss_ratio <= 0.0:
		return 0.0
	var scale: float = clampf(loss_ratio / FULL_DAMAGE_SHOCK_RATIO, 0.0, 1.0)
	return MoraleRules.get_event_delta(&"heavy_casualties") * scale


## Registers a unit for morale tracking at its starting morale.
func register_unit(unit_id: int, initial_morale: float = MoraleRules.DEFAULT_MORALE) -> void:
	if unit_id <= 0 or not _morale_enabled:
		return
	var value: float = MoraleRules.clamp_morale(initial_morale)
	_morale[unit_id] = value
	_morale_states[unit_id] = MoraleRules.get_state(value)
	_combat_linger[unit_id] = 0.0


## Removes a dead/despawned unit from morale tracking.
func remove_unit(unit_id: int) -> void:
	_morale.erase(unit_id)
	_morale_states.erase(unit_id)
	_combat_linger.erase(unit_id)


func has_unit(unit_id: int) -> bool:
	return _morale.has(unit_id)


## Sorted tracked unit ids (deterministic iteration order).
func get_tracked_unit_ids() -> Array[int]:
	var ids: Array[int] = []
	for raw_id: Variant in _morale.keys():
		ids.append(int(raw_id))
	ids.sort()
	return ids


func get_morale(unit_id: int) -> float:
	if not _morale_enabled or not _morale.has(unit_id):
		return MoraleRules.DEFAULT_MORALE
	return float(_morale[unit_id])


func get_morale_state(unit_id: int) -> StringName:
	if not _morale_enabled or not _morale_states.has(unit_id):
		return MoraleRules.STATE_STEADY
	return _morale_states[unit_id] as StringName


func is_routed(unit_id: int) -> bool:
	return get_morale_state(unit_id) == MoraleRules.STATE_ROUTED


## Full [MoraleRules.get_unit_modifiers] view (neutral when disabled/unknown).
func get_modifiers(unit_id: int) -> Dictionary:
	if not _morale_enabled or not _morale.has(unit_id):
		return MoraleRules.get_unit_modifiers(MoraleRules.DEFAULT_MORALE, MoraleRules.STATE_STEADY)
	return MoraleRules.get_unit_modifiers(get_morale(unit_id), get_morale_state(unit_id))


func get_move_speed_multiplier(unit_id: int) -> float:
	if not _morale_enabled or not _morale.has(unit_id):
		return 1.0
	return float(get_modifiers(unit_id).get("move_speed_multiplier", 1.0))


func get_damage_multiplier(unit_id: int) -> float:
	if not _morale_enabled or not _morale.has(unit_id):
		return 1.0
	return float(get_modifiers(unit_id).get("damage_multiplier", 1.0))


func can_unit_act(unit_id: int) -> bool:
	if not _morale_enabled or not _morale.has(unit_id):
		return true
	return bool(get_modifiers(unit_id).get("can_act", true))


## Marks a unit as in combat for [param linger_seconds] (blocks morale regen).
func mark_in_combat(unit_id: int, linger_seconds: float = COMBAT_LINGER_SECONDS) -> void:
	if not _morale_enabled or not _morale.has(unit_id):
		return
	var linger: float = linger_seconds if is_finite(linger_seconds) and linger_seconds > 0.0 else 0.0
	var current: float = float(_combat_linger.get(unit_id, 0.0))
	_combat_linger[unit_id] = maxf(current, linger)


func is_in_combat(unit_id: int) -> bool:
	if not _morale_enabled or not _morale.has(unit_id):
		return false
	return float(_combat_linger.get(unit_id, 0.0)) > 0.0


## Applies a morale delta through [MoraleRules.apply_delta]. Returns the
## transition Dictionary extended with `ok`, `unit_id` and `reason`.
func apply_morale_delta(unit_id: int, delta: float, reason: StringName = &"manual") -> Dictionary:
	if not _morale_enabled:
		return _failure(&"morale_disabled")
	if not _morale.has(unit_id):
		return _failure(&"unknown_unit")
	var current_morale: float = float(_morale[unit_id])
	var current_state: StringName = _morale_states[unit_id] as StringName
	var transition: Dictionary = MoraleRules.apply_delta(current_morale, current_state, delta)
	_morale[unit_id] = float(transition.get("morale", current_morale))
	_morale_states[unit_id] = transition.get("state", current_state) as StringName
	var result: Dictionary = transition.duplicate()
	result["ok"] = true
	result["unit_id"] = unit_id
	result["reason"] = reason
	return result


## Advances in-combat linger and out-of-combat morale recovery for [param delta].
## Returns one transition per tracked unit whose state or morale changed, in
## ascending unit-id order, with `ok`, `unit_id` and `reason = &"recovery"`.
func tick(delta: float) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	if not _morale_enabled or not is_finite(delta) or delta <= 0.0:
		return results
	for unit_id: int in get_tracked_unit_ids():
		var linger: float = maxf(float(_combat_linger.get(unit_id, 0.0)) - delta, 0.0)
		_combat_linger[unit_id] = linger
		var current_morale: float = float(_morale[unit_id])
		var current_state: StringName = _morale_states[unit_id] as StringName
		var transition: Dictionary = MoraleRules.tick_morale(
			current_morale, current_state, delta, linger > 0.0
		)
		_morale[unit_id] = float(transition.get("morale", current_morale))
		_morale_states[unit_id] = transition.get("state", current_state) as StringName
		var regenerated: float = float(transition.get("regen", 0.0))
		var changed_state: bool = bool(transition.get("changed", false))
		if regenerated <= 0.0 and not changed_state:
			continue
		var result: Dictionary = transition.duplicate()
		result["ok"] = true
		result["unit_id"] = unit_id
		result["reason"] = &"recovery"
		results.append(result)
	return results


func _failure(reason: StringName) -> Dictionary:
	return {
		"ok": false,
		"unit_id": 0,
		"reason": reason,
		"morale": MoraleRules.DEFAULT_MORALE,
		"state": MoraleRules.STATE_STEADY,
		"previous_state": MoraleRules.STATE_STEADY,
		"changed": false,
		"routed": false,
		"became_routed": false,
		"recovered": false,
		"delta": 0.0,
	}
