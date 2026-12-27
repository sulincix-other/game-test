class_name StanceController
extends Node
## Tracks per-unit combat stance state and turns it into one deterministic
## movement/attack decision per query.
##
## Presentation-agnostic: callers supply unit positions and candidate
## dictionaries, then apply the returned decision themselves. The controller
## never looks up scene nodes, never mutates candidates and never moves units.

const MODE_RETALIATE: StringName = &"retaliate"
const MODE_ENGAGE: StringName = &"engage"
const MODE_PATROL: StringName = &"patrol"
const MODE_RETURN: StringName = &"return"
const MODE_HOLD: StringName = &"hold"
const MODE_IDLE: StringName = &"idle"


class _UnitState extends RefCounted:
	var stance: StringName = CombatStance.DEFAULT_STANCE
	var anchor: Vector3 = Vector3.ZERO
	var patrol_points: Array[Vector3] = []
	var patrol_index: int = -1
	var forced_target_id: int = 0


var _units: Dictionary = {}


## Registers a unit. Rejects ids <= 0, duplicate ids, unknown stances and
## non-finite anchors. [param anchor] is the guard post used by DEFEND.
func register_unit(unit_id: int, stance: StringName = CombatStance.DEFAULT_STANCE, anchor: Vector3 = Vector3.ZERO) -> bool:
	if unit_id <= 0 or _units.has(unit_id):
		return false
	if not CombatStance.is_valid(stance) or not anchor.is_finite():
		return false
	var state := _UnitState.new()
	state.stance = stance
	state.anchor = anchor
	_units[unit_id] = state
	return true


func unregister_unit(unit_id: int) -> void:
	_units.erase(unit_id)


func has_unit(unit_id: int) -> bool:
	return _units.has(unit_id)


func clear() -> void:
	_units.clear()


## Changes a unit's stance. [param anchor] is a sentinel ([constant Vector3.INF]
## means "not supplied"); any other non-finite anchor is rejected. DEFEND
## captures the supplied anchor or keeps the existing one. Switching to
## AGGRESSIVE/PATROL, or changing stance/anchor at all, clears the forced
## retaliation target; re-setting the identical DEFEND stance and anchor keeps it.
func set_stance(unit_id: int, stance: StringName, anchor: Vector3 = Vector3.INF) -> bool:
	var state: _UnitState = _units.get(unit_id) as _UnitState
	if state == null or not CombatStance.is_valid(stance):
		return false
	var anchor_supplied: bool = anchor != Vector3.INF
	if anchor_supplied and not anchor.is_finite():
		return false
	var new_anchor: Vector3 = state.anchor
	if stance == CombatStance.DEFEND and anchor_supplied:
		new_anchor = anchor
	var changed: bool = state.stance != stance or new_anchor != state.anchor
	state.stance = stance
	state.anchor = new_anchor
	if stance != CombatStance.DEFEND or changed:
		state.forced_target_id = 0
	return true


## Current stance of a registered unit, or &"" when unregistered.
func get_stance(unit_id: int) -> StringName:
	var state: _UnitState = _units.get(unit_id) as _UnitState
	if state == null:
		return &""
	return state.stance


## Advances to the next stance in the cycle and returns it, or &"" on failure.
func cycle_stance(unit_id: int, anchor: Vector3 = Vector3.INF) -> StringName:
	var state: _UnitState = _units.get(unit_id) as _UnitState
	if state == null:
		return &""
	var next_stance: StringName = CombatStance.cycle(state.stance)
	if not set_stance(unit_id, next_stance, anchor):
		return &""
	return next_stance


## Replaces the patrol route. Rejects unregistered units, empty routes and any
## non-finite waypoint (the previous route is kept on rejection). Resets the
## patrol index to the first waypoint.
func set_patrol_points(unit_id: int, points: Array[Vector3]) -> bool:
	var state: _UnitState = _units.get(unit_id) as _UnitState
	if state == null or points.is_empty():
		return false
	var copy: Array[Vector3] = []
	for point: Vector3 in points:
		if not point.is_finite():
			return false
		copy.append(point)
	state.patrol_points = copy
	state.patrol_index = 0
	return true


## Copy of the unit's patrol route (empty when unregistered or unset).
func get_patrol_points(unit_id: int) -> Array[Vector3]:
	var state: _UnitState = _units.get(unit_id) as _UnitState
	if state == null:
		return []
	return state.patrol_points.duplicate()


## Current patrol index, or -1 when unregistered or no route is set.
func get_patrol_index(unit_id: int) -> int:
	var state: _UnitState = _units.get(unit_id) as _UnitState
	if state == null:
		return -1
	return state.patrol_index


## Moves to the next waypoint (wrapping) and returns it, or [constant Vector3.INF]
## when the unit is unregistered or has no finite route. Only this call changes
## the patrol index; [method decide] never advances it.
func advance_patrol(unit_id: int) -> Vector3:
	var state: _UnitState = _units.get(unit_id) as _UnitState
	if state == null or state.patrol_points.is_empty():
		return Vector3.INF
	var next: Dictionary = CombatStanceRules.next_patrol_point(state.patrol_points, state.patrol_index)
	var next_index: int = int(next.get("index", -1))
	if next_index < 0:
		return Vector3.INF
	state.patrol_index = next_index
	return next.get("position", Vector3.INF) as Vector3


## Records [param attacker_id] as the victim's forced retaliation target. All
## stances auto-retaliate. Returns the stored attacker id, or 0 when the victim
## is unregistered or the attacker id is invalid/self.
func notify_attacked(victim_id: int, attacker_id: int) -> int:
	var state: _UnitState = _units.get(victim_id) as _UnitState
	if state == null or attacker_id <= 0 or attacker_id == victim_id:
		return 0
	if not CombatStanceRules.should_retaliate(state.stance, true, true, true):
		return 0
	state.forced_target_id = attacker_id
	return attacker_id


## Clears the forced target when [param target_id] is 0 or matches the stored one.
func clear_retaliation(unit_id: int, target_id: int = 0) -> void:
	var state: _UnitState = _units.get(unit_id) as _UnitState
	if state == null:
		return
	if target_id == 0 or state.forced_target_id == target_id:
		state.forced_target_id = 0


func get_forced_target(unit_id: int) -> int:
	var state: _UnitState = _units.get(unit_id) as _UnitState
	if state == null:
		return 0
	return state.forced_target_id


## Produces one decision for a registered unit:
## `{"mode", "target_id", "has_move", "move_destination", "patrol_index"}`.
##
## Modes: retaliate (live forced target), engage (acquired target), patrol
## (move to current waypoint; advance only via [method advance_patrol]), return
## (DEFEND idle beyond arrival distance), hold (no target, stay) or idle
## (unregistered unit or invalid input). Chase destinations are leashed by
## [method CombatStanceRules.clamp_chase_destination]; PATROL leashes around the
## current waypoint (falling back to the registered anchor without a route).
## The unit itself is never returned as a target even if listed in candidates.
func decide(
		unit_id: int,
		unit_pos: Vector3,
		candidates: Array[Dictionary],
		aggro_radius: float = CombatStanceRules.DEFAULT_AGGRO_RADIUS,
		leash_radius: float = -1.0
) -> Dictionary:
	var state: _UnitState = _units.get(unit_id) as _UnitState
	if state == null or not unit_pos.is_finite():
		return _idle()
	if not is_finite(aggro_radius) or aggro_radius <= 0.0 or not is_finite(leash_radius):
		return _idle()
	var valid_candidates: Array[Dictionary] = []
	for candidate: Dictionary in candidates:
		if not CombatStanceRules.is_valid_hostile_candidate(candidate):
			continue
		if int(candidate["id"]) == unit_id:
			continue
		valid_candidates.append(candidate)
	var patrol_index: int = state.patrol_index
	var chase_anchor: Vector3 = _chase_anchor(state)
	if state.forced_target_id > 0:
		var forced_id: int = state.forced_target_id
		var forced_position: Variant = _find_candidate_position(valid_candidates, forced_id)
		if forced_position != null:
			var forced_destination: Vector3 = CombatStanceRules.clamp_chase_destination(
				state.stance, chase_anchor, forced_position as Vector3, leash_radius
			)
			return _decision(MODE_RETALIATE, forced_id, true, forced_destination, patrol_index)
		state.forced_target_id = 0
	var target_id: int = CombatStanceRules.select_acquire_target(
		state.stance, unit_pos, state.anchor, valid_candidates, aggro_radius, leash_radius
	)
	if target_id != -1:
		var target_position: Vector3 = _find_candidate_position(valid_candidates, target_id) as Vector3
		var destination: Vector3 = CombatStanceRules.clamp_chase_destination(
			state.stance, chase_anchor, target_position, leash_radius
		)
		return _decision(MODE_ENGAGE, target_id, true, destination, patrol_index)
	match state.stance:
		CombatStance.DEFEND:
			if CombatStanceRules.should_return_to_anchor(
				state.stance, unit_pos, state.anchor, CombatStanceRules.DEFAULT_ARRIVAL_DISTANCE
			):
				return _decision(MODE_RETURN, 0, true, state.anchor, patrol_index)
			return _decision(MODE_HOLD, 0, false, Vector3.ZERO, patrol_index)
		CombatStance.PATROL:
			var patrol_point: Variant = _current_patrol_point(state)
			if patrol_point != null:
				return _decision(MODE_PATROL, 0, true, patrol_point as Vector3, patrol_index)
			return _decision(MODE_HOLD, 0, false, Vector3.ZERO, patrol_index)
		_:
			return _decision(MODE_HOLD, 0, false, Vector3.ZERO, patrol_index)


func _chase_anchor(state: _UnitState) -> Vector3:
	if state.stance == CombatStance.PATROL:
		var patrol_point: Variant = _current_patrol_point(state)
		if patrol_point != null:
			return patrol_point as Vector3
	return state.anchor


func _current_patrol_point(state: _UnitState) -> Variant:
	if state.patrol_points.is_empty():
		return null
	if state.patrol_index < 0 or state.patrol_index >= state.patrol_points.size():
		return null
	return state.patrol_points[state.patrol_index]


func _find_candidate_position(candidates: Array[Dictionary], target_id: int) -> Variant:
	for candidate: Dictionary in candidates:
		if int(candidate["id"]) == target_id:
			return candidate["position"]
	return null


func _idle() -> Dictionary:
	return _decision(MODE_IDLE, 0, false, Vector3.ZERO, -1)


func _decision(mode: StringName, target_id: int, has_move: bool, move_destination: Vector3, patrol_index: int) -> Dictionary:
	return {
		"mode": mode,
		"target_id": target_id,
		"has_move": has_move,
		"move_destination": move_destination,
		"patrol_index": patrol_index,
	}
