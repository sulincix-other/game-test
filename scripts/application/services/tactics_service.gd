class_name TacticsService
extends RefCounted
## Server-authoritative tactical state engine: per-unit morale (0..100 with
## rout and recovery), formation assignments/modifiers, death-shock morale and
## combat resolution helpers combining morale, formations, DamageMatrix and
## SiegeRules. Publishes EventBus topics `morale_changed`, `unit_routed`,
## `formation_changed`, `unit_died` and (via [method emit_combat_hit])
## `combat_hit`.

const REASON_OK: StringName = &"ok"
const REASON_INVALID_UNIT: StringName = &"invalid_unit"
const REASON_INVALID_FORMATION: StringName = &"invalid_formation"
const REASON_NO_OWNED_UNITS: StringName = &"no_owned_units"

const KIND_UNIT: StringName = &"unit"
const KIND_HERO: StringName = &"hero"
const KIND_BUILDING: StringName = &"building"

const MORALE_SHOCK_RADIUS: float = 8.0
const DEFAULT_COMBAT_LINGER_SECONDS: float = 3.0
const LEADER_EVENT_MORALE: float = 20.0
const ALLY_DEATH_EVENT_MORALE: float = 10.0

var _units: Dictionary = {}
var _retreat_points: Dictionary = {}


## Registers a unit for morale/formation tracking. Returns false for invalid
## ids or already-registered units.
func register_unit(
	unit_id: int,
	owner_player_id: int,
	formation: StringName = FormationRules.DEFAULT_FORMATION,
	morale: float = MoraleRules.DEFAULT_MORALE
) -> bool:
	if unit_id <= 0 or owner_player_id <= 0 or _units.has(unit_id):
		return false
	var normalized: StringName = FormationRules.normalize(formation)
	var value: float = MoraleRules.clamp_morale(morale)
	_units[unit_id] = {
		"unit_id": unit_id,
		"owner_player_id": owner_player_id,
		"formation": normalized,
		"morale": value,
		"state": MoraleRules.get_state(value),
		"in_combat_remaining": 0.0,
		"position": Vector3.ZERO,
	}
	return true


## Removes a unit from tracking without publishing death events.
func remove_unit(unit_id: int) -> bool:
	return _units.erase(unit_id)


func has_unit(unit_id: int) -> bool:
	return _units.has(unit_id)


func get_unit_count() -> int:
	return _units.size()


func get_registered_unit_ids() -> Array[int]:
	var ids: Array[int] = []
	for key: Variant in _units.keys():
		ids.append(int(key))
	ids.sort()
	return ids


func set_unit_position(unit_id: int, position: Vector3) -> void:
	if not _units.has(unit_id) or not position.is_finite():
		return
	(_units[unit_id] as Dictionary)["position"] = position


func set_retreat_point(player_id: int, position: Vector3) -> bool:
	if player_id <= 0 or not position.is_finite():
		return false
	_retreat_points[player_id] = position
	return true


func get_retreat_point(player_id: int) -> Vector3:
	if not _retreat_points.has(player_id):
		return Vector3.ZERO
	return _retreat_points[player_id] as Vector3


func get_morale(unit_id: int) -> float:
	if not _units.has(unit_id):
		return MoraleRules.DEFAULT_MORALE
	return float((_units[unit_id] as Dictionary).get("morale", MoraleRules.DEFAULT_MORALE))


func get_morale_state(unit_id: int) -> StringName:
	if not _units.has(unit_id):
		return MoraleRules.STATE_STEADY
	return StringName((_units[unit_id] as Dictionary).get("state", MoraleRules.STATE_STEADY))


func is_routed(unit_id: int) -> bool:
	return get_morale_state(unit_id) == MoraleRules.STATE_ROUTED


## True when the unit is allowed to attack (routed units cannot).
func can_unit_attack(unit_id: int) -> bool:
	return MoraleRules.can_act(get_morale_state(unit_id))


## Snapshot copy of a unit's tactical state (empty when unregistered).
func get_unit_state(unit_id: int) -> Dictionary:
	if not _units.has(unit_id):
		return {}
	return (_units[unit_id] as Dictionary).duplicate(true)


## Ids of routed units (optionally filtered by owner player id > 0).
func get_routed_units(owner_player_id: int = -1) -> Array[int]:
	var ids: Array[int] = []
	var keys: Array = _units.keys()
	keys.sort()
	for key: Variant in keys:
		var record: Dictionary = _units[key] as Dictionary
		if StringName(record.get("state", &"")) != MoraleRules.STATE_ROUTED:
			continue
		if owner_player_id > 0 and int(record.get("owner_player_id", 0)) != owner_player_id:
			continue
		ids.append(int(record.get("unit_id", 0)))
	return ids


## Marks a unit as in combat for [param seconds]; passive morale recovery only
## resumes once the linger timer expires.
func mark_in_combat(unit_id: int, seconds: float = DEFAULT_COMBAT_LINGER_SECONDS) -> void:
	if not _units.has(unit_id):
		return
	var duration: float = seconds if is_finite(seconds) and seconds > 0.0 else DEFAULT_COMBAT_LINGER_SECONDS
	var record: Dictionary = _units[unit_id] as Dictionary
	record["in_combat_remaining"] = maxf(float(record.get("in_combat_remaining", 0.0)), duration)


func is_in_combat(unit_id: int) -> bool:
	if not _units.has(unit_id):
		return false
	return float((_units[unit_id] as Dictionary).get("in_combat_remaining", 0.0)) > 0.00001


## Applies a raw morale delta with rout/recovery transitions and publishes
## `morale_changed` / `unit_routed`. Returns the transition Dictionary or
## `{ok: false, reason: &"invalid_unit"}`.
func apply_morale_delta(unit_id: int, delta: float, reason: StringName = &"", ability_id: StringName = &"") -> Dictionary:
	if not _units.has(unit_id):
		return {"ok": false, "reason": REASON_INVALID_UNIT, "unit_id": unit_id}
	var record: Dictionary = _units[unit_id] as Dictionary
	var old_morale: float = float(record.get("morale", MoraleRules.DEFAULT_MORALE))
	var old_state: StringName = StringName(record.get("state", MoraleRules.get_state(old_morale)))
	var transition: Dictionary = MoraleRules.apply_delta(old_morale, old_state, delta)
	record["morale"] = transition.get("morale", old_morale)
	record["state"] = transition.get("state", old_state)
	var owner_id: int = int(record.get("owner_player_id", 0))
	var payload: Dictionary = {
		"unit_id": unit_id,
		"morale": float(transition.get("morale", old_morale)),
		"state": StringName(transition.get("state", old_state)),
		"owner_player_id": owner_id,
		"delta": delta,
		"reason": reason,
		"ability_id": ability_id,
	}
	EventBus.publish(&"morale_changed", payload)
	if bool(transition.get("became_routed", false)) or bool(transition.get("recovered", false)):
		EventBus.publish(&"unit_routed", {
			"unit_id": unit_id,
			"owner_player_id": owner_id,
			"morale": float(transition.get("morale", old_morale)),
			"state": StringName(transition.get("state", MoraleRules.STATE_ROUTED)),
			"recovered": bool(transition.get("recovered", false)),
			"reason": reason,
			"ability_id": ability_id,
		})
	var result: Dictionary = transition.duplicate(true)
	result["ok"] = true
	result["reason"] = REASON_OK
	result["unit_id"] = unit_id
	result["owner_player_id"] = owner_id
	return result


## Applies a named morale event (see [constant MoraleRules.EVENT_DELTAS]).
func apply_morale_event(unit_id: int, event_id: StringName, amount: float = 0.0) -> Dictionary:
	var delta: float = MoraleRules.get_event_delta(event_id, amount)
	return apply_morale_delta(unit_id, delta, event_id)


## Sets morale directly (clamped 0..100) with rout/recovery transitions.
func set_morale(unit_id: int, morale: float) -> Dictionary:
	if not _units.has(unit_id):
		return {"ok": false, "reason": REASON_INVALID_UNIT, "unit_id": unit_id}
	var target: float = MoraleRules.clamp_morale(morale)
	var delta: float = target - get_morale(unit_id)
	return apply_morale_delta(unit_id, delta, &"set_morale")


## Assigns a formation to owned units. When [param unit_ids] is empty the
## formation applies to every registered unit of [param player_id]. Unknown or
## foreign ids are ignored; returns `{ok, reason, formation, unit_ids}` and
## publishes `formation_changed` when at least one unit changed.
func set_formation(player_id: int, formation: StringName, unit_ids: Array[int] = []) -> Dictionary:
	var result: Dictionary = {
		"ok": false,
		"reason": REASON_INVALID_FORMATION,
		"formation": formation,
		"unit_ids": [],
	}
	if not FormationRules.is_valid(formation):
		return result
	var normalized: StringName = FormationRules.normalize(formation)
	result["formation"] = normalized
	var candidates: Array[int] = []
	if unit_ids.is_empty():
		for key: Variant in _units.keys():
			var record: Dictionary = _units[key] as Dictionary
			if int(record.get("owner_player_id", 0)) == player_id:
				candidates.append(int(record.get("unit_id", 0)))
	else:
		for raw_id: int in unit_ids:
			if not candidates.has(raw_id):
				candidates.append(raw_id)
	var applied: Array = []
	for unit_id: int in candidates:
		if not _units.has(unit_id):
			continue
		var record: Dictionary = _units[unit_id] as Dictionary
		if int(record.get("owner_player_id", 0)) != player_id:
			continue
		record["formation"] = normalized
		applied.append(unit_id)
	applied.sort()
	if applied.is_empty():
		result["reason"] = REASON_NO_OWNED_UNITS
		return result
	result["ok"] = true
	result["reason"] = REASON_OK
	result["unit_ids"] = applied
	EventBus.publish(&"formation_changed", {
		"player_id": player_id,
		"formation": normalized,
		"unit_ids": applied,
	})
	return result


func get_formation(unit_id: int) -> StringName:
	if not _units.has(unit_id):
		return FormationRules.DEFAULT_FORMATION
	return FormationRules.normalize(StringName((_units[unit_id] as Dictionary).get("formation", FormationRules.DEFAULT_FORMATION)))


func get_formation_modifiers(formation: StringName) -> Dictionary:
	return FormationRules.get_modifiers(formation)


## Aggregated morale + formation modifiers for a unit. Unregistered units get
## neutral multipliers and derived raw state for [param fallback_morale].
func get_attack_modifiers(unit_id: int, fallback_morale: float = MoraleRules.DEFAULT_MORALE) -> Dictionary:
	var state: StringName = MoraleRules.get_state(fallback_morale)
	var formation: StringName = FormationRules.DEFAULT_FORMATION
	if _units.has(unit_id):
		state = get_morale_state(unit_id)
		formation = get_formation(unit_id)
	var morale_view: Dictionary = MoraleRules.get_unit_modifiers(get_morale(unit_id) if _units.has(unit_id) else fallback_morale, state)
	var formation_view: Dictionary = FormationRules.get_modifiers(formation)
	var damage_multiplier: float = float(morale_view.get("damage_multiplier", 1.0)) * float(formation_view.get("damage_multiplier", 1.0))
	var move_speed_multiplier: float = float(morale_view.get("move_speed_multiplier", 1.0)) * float(formation_view.get("move_speed_multiplier", 1.0))
	return {
		"unit_id": unit_id,
		"state": state,
		"formation": formation,
		"morale": float(morale_view.get("morale", fallback_morale)),
		"damage_multiplier": damage_multiplier,
		"move_speed_multiplier": move_speed_multiplier,
		"range_multiplier": float(formation_view.get("range_multiplier", 1.0)),
		"armor_multiplier": float(formation_view.get("armor_multiplier", 1.0)),
		"can_attack": bool(morale_view.get("can_act", true)),
		"can_act": bool(morale_view.get("can_act", true)),
		"is_routed": state == MoraleRules.STATE_ROUTED,
	}


## Rout behaviour: routed units fall back toward their owner's retreat point
## with speed/attack penalties. Non-routed units return `{routed: false}`.
func get_rout_move(unit_id: int) -> Dictionary:
	if not _units.has(unit_id):
		return {"routed": false, "unit_id": unit_id, "destination": Vector3.ZERO, "move_speed_multiplier": 1.0, "damage_multiplier": 1.0, "can_attack": true}
	var record: Dictionary = _units[unit_id] as Dictionary
	var modifiers: Dictionary = get_attack_modifiers(unit_id)
	var routed: bool = StringName(record.get("state", &"")) == MoraleRules.STATE_ROUTED
	var destination: Vector3 = record.get("position", Vector3.ZERO) as Vector3
	if routed and _retreat_points.has(int(record.get("owner_player_id", 0))):
		destination = _retreat_points[int(record.get("owner_player_id", 0))] as Vector3
	return {
		"routed": routed,
		"unit_id": unit_id,
		"destination": destination,
		"move_speed_multiplier": float(modifiers.get("move_speed_multiplier", 1.0)),
		"damage_multiplier": float(modifiers.get("damage_multiplier", 1.0)),
		"can_attack": bool(modifiers.get("can_attack", true)),
	}


## Deterministic world-space formation slots for [param unit_ids] moving toward
## [param destination], using the first registered unit's formation.
func compute_group_slots(unit_ids: Array[int], destination: Vector3, facing: Vector3 = Vector3.FORWARD) -> Dictionary:
	var result: Dictionary = {}
	if unit_ids.is_empty() or not destination.is_finite():
		return result
	var formation: StringName = get_formation(unit_ids[0])
	var offsets: Array[Vector3] = FormationRules.compute_slots(formation, unit_ids.size(), facing)
	for index: int in range(unit_ids.size()):
		if index < offsets.size():
			result[unit_ids[index]] = destination + offsets[index]
	return result


## Resolves a hit using attacker/target registered morale + formation
## modifiers, DamageMatrix and (for fortifications) SiegeRules. Context is
## forwarded; `bonus_multiplier` is multiplied with tactical modifiers.
func resolve_attack(
	attacker_id: int,
	target_id: int,
	attacker_def: Variant,
	target_def: Variant,
	base_damage: float,
	context: Dictionary = {}
) -> Dictionary:
	var typed_context: Dictionary = context if context != null else {}
	var attacker_mods: Dictionary = get_attack_modifiers(attacker_id)
	var target_mods: Dictionary = get_attack_modifiers(target_id)
	var merged: Dictionary = typed_context.duplicate(true)
	var incoming_bonus: float = 1.0
	var raw_bonus: Variant = merged.get("bonus_multiplier", 1.0)
	if raw_bonus is float or raw_bonus is int:
		if is_finite(float(raw_bonus)) and float(raw_bonus) > 0.0:
			incoming_bonus = float(raw_bonus)
	var attack_multiplier: float = float(attacker_mods.get("damage_multiplier", 1.0))
	var target_formation: StringName = StringName(target_mods.get("formation", FormationRules.DEFAULT_FORMATION))
	var damage_type: StringName = DamageMatrix.read_damage_type(attacker_def)
	var target_armor_multiplier: float = FormationEffectsRules.get_damage_taken_multiplier(
		target_formation, attacker_def, damage_type
	)
	merged["bonus_multiplier"] = incoming_bonus * attack_multiplier * target_armor_multiplier
	if not merged.has("attacker_id"):
		merged["attacker_id"] = attacker_id
	if not merged.has("target_id"):
		merged["target_id"] = target_id
	var result: Dictionary
	if SiegeRules.is_fortification(target_def):
		result = SiegeRules.compute_wall_damage(attacker_def, target_def, base_damage, merged)
	else:
		result = DamageMatrix.resolve(attacker_def, target_def, base_damage, merged)
	result["attacker_morale_state"] = StringName(attacker_mods.get("state", MoraleRules.STATE_STEADY))
	result["attacker_formation"] = StringName(attacker_mods.get("formation", FormationRules.DEFAULT_FORMATION))
	result["target_formation"] = StringName(target_mods.get("formation", FormationRules.DEFAULT_FORMATION))
	result["attacker_morale_multiplier"] = MoraleRules.get_damage_multiplier(StringName(attacker_mods.get("state", MoraleRules.STATE_STEADY)))
	result["attacker_formation_multiplier"] = FormationRules.get_damage_multiplier(StringName(attacker_mods.get("formation", FormationRules.DEFAULT_FORMATION)))
	result["target_formation_armor_multiplier"] = target_armor_multiplier
	result["can_attack"] = bool(attacker_mods.get("can_attack", true))
	return result


## Convenience helper: resolves an attack and publishes the `combat_hit`
## EventBus payload. Returns `{resolution, listeners}`.
func emit_combat_hit(
	attacker_id: int,
	target_id: int,
	attacker_def: Variant,
	target_def: Variant,
	base_damage: float,
	context: Dictionary = {}
) -> Dictionary:
	var resolution: Dictionary = resolve_attack(attacker_id, target_id, attacker_def, target_def, base_damage, context)
	var delivered: int = EventBus.publish(&"combat_hit", DamageMatrix.to_hit_payload(resolution))
	return {"resolution": resolution, "listeners": delivered}


## Handles a battlefield death: unregisters the unit, publishes `unit_died`
## and applies morale shock to nearby allies of the same owner.
## Returns `{ok, entity_id, shocked_unit_ids}`.
func notify_unit_died(entity_id: int, owner_player_id: int = -1, kind: StringName = KIND_UNIT) -> Dictionary:
	var shock_origin: Vector3 = Vector3.ZERO
	var have_origin: bool = false
	if _units.has(entity_id):
		var dead_record: Dictionary = _units[entity_id] as Dictionary
		if owner_player_id <= 0:
			owner_player_id = int(dead_record.get("owner_player_id", 0))
		shock_origin = dead_record.get("position", Vector3.ZERO) as Vector3
		have_origin = true
		_units.erase(entity_id)
	if owner_player_id <= 0:
		owner_player_id = 0
	EventBus.publish(&"unit_died", {
		"entity_id": entity_id,
		"owner_player_id": owner_player_id,
		"kind": kind,
	})
	var shocked: Array = []
	if not have_origin or owner_player_id <= 0:
		return {"ok": true, "entity_id": entity_id, "shocked_unit_ids": shocked}
	var keys: Array = _units.keys()
	keys.sort()
	for key: Variant in keys:
		var record: Dictionary = _units[key] as Dictionary
		if int(record.get("owner_player_id", 0)) != owner_player_id:
			continue
		var ally_position: Vector3 = record.get("position", Vector3.ZERO) as Vector3
		if _flat_distance(shock_origin, ally_position) > MORALE_SHOCK_RADIUS + 0.000001:
			continue
		var ally_id: int = int(record.get("unit_id", 0))
		var shock: float = ALLY_DEATH_EVENT_MORALE
		var event_id: StringName = &"ally_died"
		if kind == KIND_HERO:
			shock = LEADER_EVENT_MORALE
			event_id = &"leader_died"
		elif kind == KIND_BUILDING:
			shock = 0.0
		if shock > 0.0:
			apply_morale_delta(ally_id, -shock, event_id)
			shocked.append(ally_id)
	return {"ok": true, "entity_id": entity_id, "shocked_unit_ids": shocked}


## Ticks combat-linger timers and passive out-of-combat morale recovery.
## Publishes `morale_changed` on change and `unit_routed` on recovery/rout.
func advance(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var keys: Array = _units.keys()
	keys.sort()
	for key: Variant in keys:
		var record: Dictionary = _units[key] as Dictionary
		var unit_id: int = int(record.get("unit_id", 0))
		var linger: float = float(record.get("in_combat_remaining", 0.0))
		var in_combat: bool = linger > 0.0
		if in_combat:
			linger = maxf(linger - delta, 0.0)
			record["in_combat_remaining"] = linger
		var old_morale: float = float(record.get("morale", MoraleRules.DEFAULT_MORALE))
		var old_state: StringName = StringName(record.get("state", MoraleRules.get_state(old_morale)))
		var transition: Dictionary = MoraleRules.tick_morale(old_morale, old_state, delta, in_combat)
		var new_morale: float = float(transition.get("morale", old_morale))
		var new_state: StringName = StringName(transition.get("state", old_state))
		var regen: float = float(transition.get("regen", 0.0))
		if regen <= 0.00001 and new_state == old_state:
			continue
		record["morale"] = new_morale
		record["state"] = new_state
		var owner_id: int = int(record.get("owner_player_id", 0))
		EventBus.publish(&"morale_changed", {
			"unit_id": unit_id,
			"morale": new_morale,
			"state": new_state,
			"owner_player_id": owner_id,
			"delta": regen,
			"reason": &"recovery",
		})
		if bool(transition.get("became_routed", false)) or bool(transition.get("recovered", false)):
			EventBus.publish(&"unit_routed", {
				"unit_id": unit_id,
				"owner_player_id": owner_id,
				"morale": new_morale,
				"state": new_state,
				"reason": &"recovery",
				"recovered": bool(transition.get("recovered", false)),
			})


## Builds a CounterRules hint for an attacker/target pair, publishes the
## `counter_hint` EventBus payload (`attacker_id, target_id, multiplier, text`)
## and returns the full hint plus `listeners`.
func publish_counter_hint(attacker_def: Variant, target_def: Variant, context: Dictionary = {}) -> Dictionary:
	var hint: Dictionary = CounterRules.get_counter_hint(attacker_def, target_def, context)
	var payload: Dictionary = {
		"attacker_id": int(hint.get("attacker_id", 0)),
		"target_id": int(hint.get("target_id", 0)),
		"multiplier": float(hint.get("multiplier", 1.0)),
		"text": String(hint.get("text", "")),
		"advantage": StringName(hint.get("advantage", &"even")),
		"matched_tags": hint.get("matched_tags", []),
	}
	var listeners: int = EventBus.publish(&"counter_hint", payload)
	var result: Dictionary = hint.duplicate(true)
	result["listeners"] = listeners
	return result


## Wall breach state for a fortification at [param current_health] /
## [param max_health] (see [method SiegeRules.get_breach_state]).
func get_wall_breach_state(target_def: Variant, current_health: float, max_health: float) -> Dictionary:
	return SiegeRules.get_breach_state(target_def, current_health, max_health)


## Validates a ship-to-shore/dock/ford landing request via [AmphibiousRules].
func validate_landing(ship_position: Vector3, target_position: Vector3, context: Dictionary = {}) -> Dictionary:
	return AmphibiousRules.validate_landing(ship_position, target_position, context)


## Validates a ford crossing and returns the wading speed multiplier.
func validate_ford_crossing(
	from_position: Vector3, to_position: Vector3, ford_center: Vector3, ford_radius: float
) -> Dictionary:
	return AmphibiousRules.validate_ford_crossing(from_position, to_position, ford_center, ford_radius)


## Clears all tactical state (registered units and retreat points).
func reset() -> void:
	_units.clear()
	_retreat_points.clear()


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
