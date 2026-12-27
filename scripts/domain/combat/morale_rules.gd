class_name MoraleRules
extends RefCounted
## Pure, renderer-free morale rules: 0..100 morale, steady/shaken/routed states,
## rout threshold with hysteresis recovery, passive out-of-combat recovery and
## speed/attack penalties while shaken or routed.

const MIN_MORALE: float = 0.0
const MAX_MORALE: float = 100.0
const DEFAULT_MORALE: float = 70.0
const ROUT_THRESHOLD: float = 20.0
const SHAKEN_THRESHOLD: float = 45.0
const RECOVERY_THRESHOLD: float = 50.0
const RECOVERY_RATE_PER_SECOND: float = 2.0
const ROUT_RECOVERY_RATE_PER_SECOND: float = 3.0

const STATE_STEADY: StringName = &"steady"
const STATE_SHAKEN: StringName = &"shaken"
const STATE_ROUTED: StringName = &"routed"
const STATES: Array[StringName] = [STATE_STEADY, STATE_SHAKEN, STATE_ROUTED]

## Modifiers per morale state. Routed units move slower and hit far weaker.
const STATE_MODIFIERS: Dictionary = {
	&"steady": {"move_speed_multiplier": 1.0, "damage_multiplier": 1.0, "can_act": true},
	&"shaken": {"move_speed_multiplier": 0.95, "damage_multiplier": 0.9, "can_act": true},
	&"routed": {"move_speed_multiplier": 0.8, "damage_multiplier": 0.5, "can_act": false},
}

## Default morale deltas for battlefield events (positive = rally, negative = shock).
const EVENT_DELTAS: Dictionary = {
	&"ally_died": -10.0,
	&"leader_died": -20.0,
	&"heavy_casualties": -12.0,
	&"outnumbered": -8.0,
	&"flanked": -8.0,
	&"enemy_died": 6.0,
	&"objective_captured": 10.0,
	&"routed_ally": -5.0,
	&"victory": 15.0,
}


static func clamp_morale(morale: float) -> float:
	if not is_finite(morale):
		return DEFAULT_MORALE
	return clampf(morale, MIN_MORALE, MAX_MORALE)


## Raw state for a morale value (ignores routed hysteresis).
static func get_state(morale: float) -> StringName:
	var value: float = clamp_morale(morale)
	if value <= ROUT_THRESHOLD:
		return STATE_ROUTED
	if value < SHAKEN_THRESHOLD:
		return STATE_SHAKEN
	return STATE_STEADY


## State transition with rout hysteresis: a routed unit stays routed until its
## morale climbs back to [constant RECOVERY_THRESHOLD].
static func resolve_state_transition(current_state: StringName, new_morale: float) -> Dictionary:
	var value: float = clamp_morale(new_morale)
	var previous: StringName = current_state if STATES.has(current_state) else get_state(value)
	var next_state: StringName = previous
	var became_routed: bool = false
	var recovered: bool = false
	if previous == STATE_ROUTED:
		if value < RECOVERY_THRESHOLD:
			next_state = STATE_ROUTED
		else:
			next_state = get_state(value)
			recovered = true
	else:
		next_state = get_state(value)
		if next_state == STATE_ROUTED:
			became_routed = true
	return {
		"state": next_state,
		"previous_state": previous,
		"morale": value,
		"changed": next_state != previous,
		"routed": next_state == STATE_ROUTED,
		"became_routed": became_routed,
		"recovered": recovered,
	}


static func apply_change(current_morale: float, delta: float) -> float:
	if not is_finite(delta):
		return clamp_morale(current_morale)
	return clamp_morale(clamp_morale(current_morale) + delta)


## Default morale delta for an event id. Explicit [param amount] overrides the
## table when non-zero; unknown events default to 0.0.
static func get_event_delta(event_id: StringName, amount: float = 0.0) -> float:
	if is_finite(amount) and not is_zero_approx(amount):
		return amount
	var raw: Variant = EVENT_DELTAS.get(event_id, 0.0)
	return float(raw) if raw is float or raw is int else 0.0


## Applies a morale delta and returns the full transition result.
static func apply_delta(current_morale: float, current_state: StringName, delta: float) -> Dictionary:
	var new_morale: float = apply_change(current_morale, delta)
	var transition: Dictionary = resolve_state_transition(current_state, new_morale)
	transition["delta"] = delta
	return transition


## Passive tick: out-of-combat units regenerate morale up to the default value
## (routed units recover faster so they can reach the recovery threshold).
## In-combat units do not regenerate; state transitions still apply.
static func tick_morale(
	current_morale: float,
	current_state: StringName,
	delta: float,
	in_combat: bool = false
) -> Dictionary:
	var value: float = clamp_morale(current_morale)
	var state: StringName = current_state if STATES.has(current_state) else get_state(value)
	var step: float = delta if is_finite(delta) and delta > 0.0 else 0.0
	var applied: float = 0.0
	if not in_combat and value < DEFAULT_MORALE and step > 0.0:
		var rate: float = RECOVERY_RATE_PER_SECOND
		if state == STATE_ROUTED:
			rate = ROUT_RECOVERY_RATE_PER_SECOND
		# Routed units only auto-recover up to DEFAULT_MORALE; never overshoot.
		var gain: float = minf(rate * step, DEFAULT_MORALE - value)
		applied = gain
		value = clamp_morale(value + gain)
	var transition: Dictionary = resolve_state_transition(state, value)
	transition["delta"] = applied
	transition["regen"] = applied
	return transition


static func get_move_speed_multiplier(state: StringName) -> float:
	return float(_modifier(state, "move_speed_multiplier"))


static func get_damage_multiplier(state: StringName) -> float:
	return float(_modifier(state, "damage_multiplier"))


static func can_act(state: StringName) -> bool:
	return bool(_modifier(state, "can_act"))


## Combined morale view for a unit: state, penalties and thresholds. When
## [param state] is empty the raw state for [param morale] is derived.
static func get_unit_modifiers(morale: float, state: StringName = &"") -> Dictionary:
	var value: float = clamp_morale(morale)
	var resolved_state: StringName = state if STATES.has(state) else get_state(value)
	if resolved_state == STATE_ROUTED and value >= RECOVERY_THRESHOLD:
		resolved_state = get_state(value)
	var speed: float = get_move_speed_multiplier(resolved_state)
	var damage: float = get_damage_multiplier(resolved_state)
	return {
		"morale": value,
		"state": resolved_state,
		"move_speed_multiplier": speed,
		"damage_multiplier": damage,
		"attack_damage_multiplier": damage,
		"can_act": can_act(resolved_state),
		"is_routed": resolved_state == STATE_ROUTED,
		"rout_threshold": ROUT_THRESHOLD,
		"recovery_threshold": RECOVERY_THRESHOLD,
	}


static func _modifier(state: StringName, key: String) -> Variant:
	var entry: Dictionary = STATE_MODIFIERS.get(state, STATE_MODIFIERS[STATE_STEADY]) as Dictionary
	return entry.get(key, 0.0)
