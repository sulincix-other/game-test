class_name AbilityService
extends RefCounted
## Server-authoritative ability engine: active casts, auras, cooldowns, DoTs,
## heals-over-time, morale swings, slows, buffs and shield wall modifiers.
##
## Renderer-free and deterministic. Combatants come from an optional target
## provider returning live Dictionaries: `{unit_id: int, player_id: int,
## position: Vector3, health: float, max_health: float, alive: bool,
## armor_type: StringName, morale: float, is_building: bool, tags: Array}`.
## Health/alive/morale fields are updated in place; an optional effect handler
## receives every applied effect for world/entity integration. Outcomes are
## published on EventBus (`ability_cast`, `ability_effect`, `combat_hit`,
## `morale_changed`, `unit_routed`, `unit_died`).

const REASON_OK: StringName = &"ok"
const REASON_UNKNOWN_ABILITY: StringName = &"unknown_ability"
const REASON_DISABLED: StringName = &"disabled"
const REASON_NOT_ACTIVE: StringName = &"not_active"
const REASON_ON_COOLDOWN: StringName = &"on_cooldown"
const REASON_CASTER_DEAD: StringName = &"caster_dead"
const REASON_OUT_OF_RANGE: StringName = &"out_of_range"
const REASON_INVALID_POSITION: StringName = &"invalid_position"

const EPSILON: float = 0.00001

var _definitions: Dictionary = {}
var _cooldowns: Dictionary = {}
var _casts: Array[Dictionary] = []
var _auras: Array[Dictionary] = []
var _unit_effects: Dictionary = {}
var _caster_positions: Dictionary = {}
var _dead_announced: Dictionary = {}
var _target_provider: Callable = Callable()
var _effect_handler: Callable = Callable()
var _cast_count: int = 0
var _effect_count: int = 0


## Replaces known ability definitions. Accepts a Dictionary keyed by ability_id
## or an Array of AbilityDefinition resources.
func configure(definitions: Variant) -> void:
	_definitions.clear()
	if definitions is Dictionary:
		for key: Variant in (definitions as Dictionary).keys():
			_register_definition((definitions as Dictionary)[key])
	elif definitions is Array:
		for item: Variant in (definitions as Array):
			_register_definition(item)


## Returns the loaded definition for [param ability_id] (null when unknown).
func get_definition(ability_id: StringName) -> AbilityDefinition:
	return _definitions.get(ability_id) as AbilityDefinition


## Sorted ids of all configured ability definitions.
func get_ability_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for key: Variant in _definitions.keys():
		ids.append(StringName(key))
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return ids


func get_definition_count() -> int:
	return _definitions.size()


## Optional provider returning the current live combatant Dictionaries.
func set_target_provider(provider: Callable) -> void:
	_target_provider = provider if provider.is_valid() else Callable()


func clear_target_provider() -> void:
	_target_provider = Callable()


## Optional handler invoked with every applied effect Dictionary (for world HP,
## morale and status application when the provider returns snapshots).
func set_effect_handler(handler: Callable) -> void:
	_effect_handler = handler if handler.is_valid() else Callable()


func clear_effect_handler() -> void:
	_effect_handler = Callable()


func get_total_casts() -> int:
	return _cast_count


func get_total_effects_applied() -> int:
	return _effect_count


## Records the caster position used for self/ally/area casts and aura origins.
func set_caster_position(caster_id: int, position: Vector3) -> void:
	if position.is_finite():
		_caster_positions[caster_id] = position
		for aura: Dictionary in _auras:
			if int(aura.get("caster_id", 0)) == caster_id:
				aura["position"] = position


func get_cooldown_remaining(caster_id: int, ability_id: StringName) -> float:
	var bucket: Dictionary = _cooldowns.get(caster_id, {}) as Dictionary
	return float(bucket.get(ability_id, 0.0))


func is_on_cooldown(caster_id: int, ability_id: StringName) -> bool:
	return get_cooldown_remaining(caster_id, ability_id) > EPSILON


func reset_cooldown(caster_id: int, ability_id: StringName) -> void:
	var bucket: Dictionary = _cooldowns.get(caster_id, {}) as Dictionary
	bucket.erase(ability_id)
	_cooldowns[caster_id] = bucket


## Validates whether [param caster_id] may cast [param ability_id] right now.
## Returns `{ok: bool, reason: StringName, remaining: float}`.
func can_cast(caster_id: int, ability_id: StringName) -> Dictionary:
	var def: AbilityDefinition = get_definition(ability_id)
	var result: Dictionary = {"ok": false, "reason": REASON_UNKNOWN_ABILITY, "remaining": 0.0}
	if def == null:
		return result
	if not def.enabled:
		result["reason"] = REASON_DISABLED
		return result
	if def.kind != &"active" and def.kind != &"aura":
		result["reason"] = REASON_NOT_ACTIVE
		return result
	var remaining: float = get_cooldown_remaining(caster_id, ability_id)
	result["remaining"] = remaining
	if remaining > EPSILON:
		result["reason"] = REASON_ON_COOLDOWN
		return result
	var caster: Dictionary = _find_target(caster_id)
	if not caster.is_empty() and not _is_alive(caster):
		result["reason"] = REASON_CASTER_DEAD
		return result
	result["ok"] = true
	result["reason"] = REASON_OK
	return result


## Requests a cast. For active abilities runs immediate effects and starts a
## ticking ground cast when the definition has duration + tick_interval. For
## aura abilities activates (or refreshes) the caster's aura source.
## Returns `{ok, reason, ability_id, caster_id, kind, position, targets}`.
func cast_ability(
	caster_id: int,
	player_id: int,
	ability_id: StringName,
	target_position: Vector3 = Vector3.ZERO,
	target_id: int = 0
) -> Dictionary:
	var def: AbilityDefinition = get_definition(ability_id)
	var verdict: Dictionary = can_cast(caster_id, ability_id)
	var result: Dictionary = {
		"ok": false,
		"reason": StringName(verdict.get("reason", REASON_UNKNOWN_ABILITY)),
		"ability_id": ability_id,
		"caster_id": caster_id,
		"kind": def.kind if def != null else &"",
		"position": Vector3.ZERO,
		"targets": [],
	}
	if not bool(verdict.get("ok", false)) or def == null:
		return result
	if not target_position.is_finite():
		result["reason"] = REASON_INVALID_POSITION
		return result
	var caster_record: Dictionary = _find_target(caster_id)
	var origin: Vector3 = _resolve_origin(def, caster_id, player_id, target_position, target_id, caster_record)
	if def.cast_range > 0.0 and not caster_record.is_empty():
		var caster_position: Vector3 = _record_position(caster_record)
		if _flat_distance(caster_position, origin) > def.cast_range + EPSILON:
			result["reason"] = REASON_OUT_OF_RANGE
			return result
	if def.kind == &"aura":
		return _activate_aura_internal(def, caster_id, player_id, origin, target_id, result)
	if def.cooldown > 0.0:
		var bucket: Dictionary = _cooldowns.get(caster_id, {}) as Dictionary
		bucket[ability_id] = def.cooldown
		_cooldowns[caster_id] = bucket
	_caster_positions[caster_id] = origin if def.cast_range <= 0.0 else _caster_positions.get(caster_id, origin)
	_cast_count += 1
	result["ok"] = true
	result["reason"] = REASON_OK
	result["position"] = origin
	EventBus.publish(&"ability_cast", {
		"caster_id": caster_id,
		"ability_id": ability_id,
		"target_id": target_id,
		"position": origin,
		"kind": def.kind,
	})
	if not def.is_ticking():
		return _run_instant_cast(def, caster_id, player_id, origin, target_id, result)
	var ticks: int = maxi(1, int(round(def.duration / def.tick_interval)))
	_casts.append({
		"ability_id": ability_id,
		"caster_id": caster_id,
		"player_id": player_id,
		"position": origin,
		"target_id": target_id,
		"def": def,
		"radius": def.radius,
		"tick_interval": def.tick_interval,
		"tick_timer": 0.0,
		"ticks_remaining": ticks,
		"status_emitted": {},
	})
	# One-shot on-cast riders (siege sunder damage, on-cast heals with no ticks).
	if def.siege_damage > 0.0:
		_apply_siege_damage(def, caster_id, player_id, origin, result)
	return result


## Activates or refreshes an aura source for the caster. Cooldown is ignored.
func activate_aura(caster_id: int, player_id: int, ability_id: StringName, position: Vector3 = Vector3.ZERO) -> Dictionary:
	var def: AbilityDefinition = get_definition(ability_id)
	var result: Dictionary = {
		"ok": false,
		"reason": REASON_UNKNOWN_ABILITY,
		"ability_id": ability_id,
		"caster_id": caster_id,
		"kind": &"aura",
		"position": Vector3.ZERO,
		"targets": [],
	}
	if def == null:
		return result
	if not def.enabled:
		result["reason"] = REASON_DISABLED
		return result
	if def.kind != &"aura":
		result["reason"] = REASON_NOT_ACTIVE
		return result
	if not position.is_finite():
		result["reason"] = REASON_INVALID_POSITION
		return result
	var origin: Vector3 = position
	if origin == Vector3.ZERO:
		origin = _record_position(_find_target(caster_id))
	if origin == Vector3.ZERO:
		origin = _caster_positions.get(caster_id, Vector3.ZERO) as Vector3
	return _activate_aura_internal(def, caster_id, player_id, origin, 0, result)


## Removes a caster's aura(s): all auras when [param ability_id] is empty.
func deactivate_aura(caster_id: int, ability_id: StringName = &"") -> bool:
	var removed: bool = false
	for index: int in range(_auras.size() - 1, -1, -1):
		var aura: Dictionary = _auras[index]
		if int(aura.get("caster_id", 0)) != caster_id:
			continue
		if ability_id != &"" and StringName(aura.get("ability_id", &"")) != ability_id:
			continue
		_auras.remove_at(index)
		removed = true
	return removed


## Advances cooldowns, timed casts, aura ticks and timed unit modifiers.
func advance(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	_advance_cooldowns(delta)
	_advance_unit_effects(delta)
	_advance_casts(delta)
	_advance_auras(delta)


## Active ground casts (copies safe for UI/tests).
func get_active_casts() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for cast: Dictionary in _casts:
		result.append({
			"ability_id": StringName(cast.get("ability_id", &"")),
			"caster_id": int(cast.get("caster_id", 0)),
			"position": cast.get("position", Vector3.ZERO) as Vector3,
			"radius": float(cast.get("radius", 0.0)),
			"ticks_remaining": int(cast.get("ticks_remaining", 0)),
			"tick_interval": float(cast.get("tick_interval", 0.0)),
		})
	return result


## Active aura sources (copies safe for UI/tests).
func get_active_auras() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for aura: Dictionary in _auras:
		result.append({
			"ability_id": StringName(aura.get("ability_id", &"")),
			"caster_id": int(aura.get("caster_id", 0)),
			"player_id": int(aura.get("player_id", 0)),
			"position": aura.get("position", Vector3.ZERO) as Vector3,
			"radius": float(aura.get("radius", 0.0)),
		})
	return result


## Aggregated timed modifiers applied to [param unit_id] (slows, shield wall,
## rally cry, command aura). Unknown units return neutral multipliers.
func get_unit_modifiers(unit_id: int) -> Dictionary:
	var damage_multiplier: float = 1.0
	var damage_taken_multiplier: float = 1.0
	var move_speed_multiplier: float = 1.0
	var range_bonus: float = 0.0
	var effects: Array[StringName] = []
	var entries: Array = _unit_effects.get(unit_id, []) as Array
	for raw_entry: Variant in entries:
		if not (raw_entry is Dictionary):
			continue
		var def: AbilityDefinition = (raw_entry as Dictionary).get("def") as AbilityDefinition
		if def == null:
			continue
		damage_multiplier *= def.damage_multiplier
		damage_taken_multiplier *= def.damage_taken_multiplier
		move_speed_multiplier *= def.move_speed_multiplier
		range_bonus += def.range_bonus
		if def.effect_id != &"none" and not effects.has(def.effect_id):
			effects.append(def.effect_id)
	return {
		"damage_multiplier": damage_multiplier,
		"damage_taken_multiplier": damage_taken_multiplier,
		"move_speed_multiplier": move_speed_multiplier,
		"range_bonus": range_bonus,
		"effects": effects,
	}


## Copies of active timed effect entries for [param unit_id].
func get_unit_effects(unit_id: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var entries: Array = _unit_effects.get(unit_id, []) as Array
	for raw_entry: Variant in entries:
		if raw_entry is Dictionary:
			var entry: Dictionary = raw_entry as Dictionary
			result.append({
				"ability_id": StringName(entry.get("ability_id", &"")),
				"caster_id": int(entry.get("caster_id", 0)),
				"remaining": float(entry.get("remaining", 0.0)),
			})
	return result


## Clears every cooldown, cast, aura and timed modifier sourced from a caster
## (call on death/despawn). Returns the number of removed entries.
func remove_caster(caster_id: int) -> int:
	var removed: int = _cooldowns.erase(caster_id) if _cooldowns.has(caster_id) else 0
	_caster_positions.erase(caster_id)
	for index: int in range(_casts.size() - 1, -1, -1):
		if int(_casts[index].get("caster_id", 0)) == caster_id:
			_casts.remove_at(index)
			removed += 1
	for index: int in range(_auras.size() - 1, -1, -1):
		if int(_auras[index].get("caster_id", 0)) == caster_id:
			_auras.remove_at(index)
			removed += 1
	for unit_key: Variant in _unit_effects.keys():
		var entries: Array = _unit_effects[unit_key] as Array
		for index: int in range(entries.size() - 1, -1, -1):
			var entry: Variant = entries[index]
			if entry is Dictionary and int((entry as Dictionary).get("caster_id", 0)) == caster_id:
				entries.remove_at(index)
				removed += 1
		if entries.is_empty():
			_unit_effects.erase(unit_key)
	return removed


## Clears all runtime state (definitions, provider and handler stay configured).
func reset() -> void:
	_cooldowns.clear()
	_casts.clear()
	_auras.clear()
	_unit_effects.clear()
	_caster_positions.clear()
	_dead_announced.clear()
	_cast_count = 0
	_effect_count = 0


# --- Internal helpers -------------------------------------------------------

func _register_definition(raw: Variant) -> void:
	if not (raw is AbilityDefinition):
		return
	var def: AbilityDefinition = raw as AbilityDefinition
	if def.ability_id != &"":
		_definitions[def.ability_id] = def


func _resolve_origin(
	def: AbilityDefinition,
	caster_id: int,
	_player_id: int,
	target_position: Vector3,
	target_id: int,
	caster_record: Dictionary
) -> Vector3:
	if def.target_type == &"ground":
		if target_position != Vector3.ZERO:
			return target_position
		var target: Dictionary = _find_target(target_id)
		if not target.is_empty():
			return _record_position(target)
		return _caster_positions.get(caster_id, Vector3.ZERO) as Vector3
	if target_position != Vector3.ZERO and def.cast_range > 0.0:
		return target_position
	if not caster_record.is_empty():
		return _record_position(caster_record)
	if _caster_positions.has(caster_id):
		return _caster_positions[caster_id] as Vector3
	if target_position != Vector3.ZERO:
		return target_position
	var target_record: Dictionary = _find_target(target_id)
	if not target_record.is_empty():
		return _record_position(target_record)
	return Vector3.ZERO


func _activate_aura_internal(
	def: AbilityDefinition,
	caster_id: int,
	player_id: int,
	origin: Vector3,
	target_id: int,
	result: Dictionary
) -> Dictionary:
	_caster_positions[caster_id] = origin
	for aura: Dictionary in _auras:
		if int(aura.get("caster_id", 0)) == caster_id and StringName(aura.get("ability_id", &"")) == def.ability_id:
			aura["position"] = origin
			aura["player_id"] = player_id
			result["ok"] = true
			result["reason"] = REASON_OK
			result["position"] = origin
			return result
	_auras.append({
		"ability_id": def.ability_id,
		"caster_id": caster_id,
		"player_id": player_id,
		"position": origin,
		"def": def,
		"tick_timer": 0.0,
		"status_emitted": {},
	})
	_cast_count += 1
	EventBus.publish(&"ability_cast", {
		"caster_id": caster_id,
		"ability_id": def.ability_id,
		"target_id": target_id,
		"position": origin,
		"kind": def.kind,
	})
	result["ok"] = true
	result["reason"] = REASON_OK
	result["position"] = origin
	return result


func _run_instant_cast(
	def: AbilityDefinition,
	caster_id: int,
	player_id: int,
	origin: Vector3,
	target_id: int,
	result: Dictionary
) -> Dictionary:
	var targets: Array[Dictionary] = _select_targets(def, caster_id, player_id, origin, target_id, def.radius)
	var target_ids: Array = []
	for target: Dictionary in targets:
		target_ids.append(int(target.get("unit_id", 0)))
	result["targets"] = target_ids
	if def.siege_damage > 0.0:
		_apply_siege_damage(def, caster_id, player_id, origin, result)
	for target: Dictionary in targets:
		_apply_instant_target(def, caster_id, player_id, target)
	return result


func _apply_instant_target(def: AbilityDefinition, caster_id: int, _player_id: int, target: Dictionary) -> void:
	if not _is_alive(target):
		return
	var target_id: int = int(target.get("unit_id", 0))
	var is_building: bool = _is_building(target)
	if not is_zero_approx(def.morale_delta) and not is_building:
		_apply_morale(def, caster_id, target, def.morale_delta)
	if def.heal_per_tick > 0.0 and def.tick_interval <= 0.0:
		_apply_heal(def, caster_id, target, def.heal_per_tick)
	if def.damage_per_tick > 0.0 and def.tick_interval <= 0.0:
		_apply_ability_damage(def, caster_id, target, def.damage_per_tick, def.damage_type, def.effect_id)
	if def.has_stat_modifiers() and def.duration > 0.0:
		_attach_unit_effect(target_id, def, caster_id, def.duration)
		_emit_status(def, caster_id, target_id)


func _apply_periodic_target(def: AbilityDefinition, caster_id: int, target: Dictionary, status_emitted: Dictionary) -> void:
	if not _is_alive(target):
		return
	var target_id: int = int(target.get("unit_id", 0))
	var is_building: bool = _is_building(target)
	if def.damage_per_tick > 0.0:
		_apply_ability_damage(def, caster_id, target, def.damage_per_tick, def.damage_type, def.effect_id)
	if not _is_alive(target):
		return
	if def.heal_per_tick > 0.0:
		_apply_heal(def, caster_id, target, def.heal_per_tick)
	if not is_zero_approx(def.morale_per_tick) and not is_building:
		_apply_morale(def, caster_id, target, def.morale_per_tick)
	if def.has_stat_modifiers():
		var linger: float = maxf(def.tick_interval * 1.25, 0.25)
		_attach_unit_effect(target_id, def, caster_id, linger)
		if not status_emitted.has(target_id):
			status_emitted[target_id] = true
			_emit_status(def, caster_id, target_id)


func _apply_siege_damage(def: AbilityDefinition, caster_id: int, player_id: int, origin: Vector3, result: Dictionary) -> void:
	var targets: Array[Dictionary] = _select_targets(def, caster_id, player_id, origin, 0, def.radius)
	var target_ids: Array = result.get("targets", []) as Array
	for target: Dictionary in targets:
		if not _is_alive(target):
			continue
		var is_fortified: bool = _is_building(target) or _target_armor_type(target) == &"fortified"
		if not is_fortified:
			continue
		var target_id: int = int(target.get("unit_id", 0))
		var target_proxy: Dictionary = {
			"armor_type": _target_armor_type(target),
			"tags": target.get("tags", []),
			"building_id": &"building.target" if _is_building(target) else &"",
		}
		var resolution: Dictionary = SiegeRules.compute_wall_damage(def, target_proxy, def.siege_damage, {
			"attacker_id": caster_id,
			"target_id": target_id,
			"ability_id": def.ability_id,
			"target_tags": target.get("tags", []),
		})
		var damage: float = float(resolution.get("damage", 0.0))
		if damage <= 0.0:
			continue
		_apply_health_loss(target, damage)
		EventBus.publish(&"combat_hit", DamageMatrix.to_hit_payload(resolution))
		_emit_effect({
			"ability_id": def.ability_id,
			"target_id": target_id,
			"effect": &"siege",
			"amount": damage,
			"kind": &"damage",
			"caster_id": caster_id,
			"damage_type": &"siege",
			"armor_type": _target_armor_type(target),
			"is_building": _is_building(target),
		})
		if not target_ids.has(target_id):
			target_ids.append(target_id)
	result["targets"] = target_ids


func _apply_ability_damage(
	def: AbilityDefinition,
	caster_id: int,
	target: Dictionary,
	base_amount: float,
	damage_type: StringName,
	effect_id: StringName
) -> float:
	var target_id: int = int(target.get("unit_id", 0))
	var attacker_proxy: Dictionary = {"damage_type": damage_type, "bonus_damage_by_tag": {}}
	var target_proxy: Dictionary = {
		"armor_type": _target_armor_type(target),
		"tags": target.get("tags", []),
	}
	var resolution: Dictionary = DamageMatrix.resolve(attacker_proxy, target_proxy, base_amount, {
		"attacker_id": caster_id,
		"target_id": target_id,
		"ability_id": def.ability_id,
	})
	var damage: float = float(resolution.get("damage", 0.0))
	if damage <= 0.0:
		return 0.0
	_apply_health_loss(target, damage)
	EventBus.publish(&"combat_hit", DamageMatrix.to_hit_payload(resolution))
	_emit_effect({
		"ability_id": def.ability_id,
		"target_id": target_id,
		"effect": effect_id if effect_id != &"none" else &"damage",
		"amount": damage,
		"kind": &"damage",
		"caster_id": caster_id,
		"damage_type": damage_type,
		"armor_type": _target_armor_type(target),
		"is_building": _is_building(target),
	})
	return damage


func _apply_heal(def: AbilityDefinition, caster_id: int, target: Dictionary, amount: float) -> float:
	if amount <= 0.0:
		return 0.0
	var target_id: int = int(target.get("unit_id", 0))
	var healed: float = amount
	if target.has("health") and target.has("max_health"):
		var health: float = float(target.get("health", 0.0))
		var max_health: float = float(target.get("max_health", 0.0))
		healed = minf(amount, maxf(max_health - health, 0.0))
		if healed <= EPSILON:
			return 0.0
		target["health"] = health + healed
	if healed <= 0.0:
		return 0.0
	_emit_effect({
		"ability_id": def.ability_id,
		"target_id": target_id,
		"effect": &"heal",
		"amount": healed,
		"kind": &"heal",
		"caster_id": caster_id,
	})
	return healed


func _apply_morale(def: AbilityDefinition, caster_id: int, target: Dictionary, delta: float) -> Dictionary:
	var target_id: int = int(target.get("unit_id", 0))
	var old_morale: float = float(target.get("morale", MoraleRules.DEFAULT_MORALE))
	var old_state: StringName = StringName(target.get("morale_state", MoraleRules.get_state(old_morale)))
	var transition: Dictionary = MoraleRules.apply_delta(old_morale, old_state, delta)
	target["morale"] = transition.get("morale", old_morale)
	target["morale_state"] = transition.get("state", old_state)
	var owner_id: int = int(target.get("player_id", 0))
	EventBus.publish(&"morale_changed", {
		"unit_id": target_id,
		"morale": float(transition.get("morale", old_morale)),
		"state": StringName(transition.get("state", &"steady")),
		"owner_player_id": owner_id,
		"delta": delta,
		"ability_id": def.ability_id,
	})
	if bool(transition.get("became_routed", false)):
		EventBus.publish(&"unit_routed", {
			"unit_id": target_id,
			"owner_player_id": owner_id,
			"morale": float(transition.get("morale", old_morale)),
			"state": StringName(transition.get("state", &"routed")),
			"ability_id": def.ability_id,
		})
	_emit_effect({
		"ability_id": def.ability_id,
		"target_id": target_id,
		"effect": &"morale",
		"amount": delta,
		"kind": &"morale",
		"caster_id": caster_id,
		"morale": float(transition.get("morale", old_morale)),
		"state": StringName(transition.get("state", &"steady")),
	})
	return transition


func _emit_status(def: AbilityDefinition, caster_id: int, target_id: int) -> void:
	_emit_effect({
		"ability_id": def.ability_id,
		"target_id": target_id,
		"effect": def.effect_id,
		"amount": 1.0,
		"kind": &"status",
		"caster_id": caster_id,
		"damage_multiplier": def.damage_multiplier,
		"damage_taken_multiplier": def.damage_taken_multiplier,
		"move_speed_multiplier": def.move_speed_multiplier,
		"range_bonus": def.range_bonus,
	})


func _emit_effect(payload: Dictionary) -> void:
	_effect_count += 1
	EventBus.publish(&"ability_effect", payload)
	if _effect_handler.is_valid():
		_effect_handler.call(payload)


func _attach_unit_effect(target_id: int, def: AbilityDefinition, caster_id: int, duration: float) -> void:
	if target_id <= 0 or duration <= 0.0:
		return
	var entries: Array = _unit_effects.get(target_id, []) as Array
	for entry: Variant in entries:
		if not (entry is Dictionary):
			continue
		var existing: Dictionary = entry as Dictionary
		if StringName(existing.get("ability_id", &"")) == def.ability_id and int(existing.get("caster_id", 0)) == caster_id:
			existing["remaining"] = duration
			existing["def"] = def
			_unit_effects[target_id] = entries
			return
	entries.append({"ability_id": def.ability_id, "caster_id": caster_id, "def": def, "remaining": duration})
	_unit_effects[target_id] = entries


func _advance_cooldowns(delta: float) -> void:
	for caster_key: Variant in _cooldowns.keys():
		var bucket: Dictionary = _cooldowns[caster_key] as Dictionary
		for ability_key: Variant in bucket.keys():
			var remaining: float = float(bucket[ability_key]) - delta
			if remaining <= EPSILON:
				bucket.erase(ability_key)
			else:
				bucket[ability_key] = remaining
		if bucket.is_empty():
			_cooldowns.erase(caster_key)


func _advance_unit_effects(delta: float) -> void:
	for unit_key: Variant in _unit_effects.keys():
		var entries: Array = _unit_effects[unit_key] as Array
		for index: int in range(entries.size() - 1, -1, -1):
			var entry: Variant = entries[index]
			if not (entry is Dictionary):
				entries.remove_at(index)
				continue
			var remaining: float = float((entry as Dictionary).get("remaining", 0.0)) - delta
			if remaining <= EPSILON:
				entries.remove_at(index)
			else:
				(entry as Dictionary)["remaining"] = remaining
		if entries.is_empty():
			_unit_effects.erase(unit_key)


func _advance_casts(delta: float) -> void:
	for index: int in range(_casts.size() - 1, -1, -1):
		var cast: Dictionary = _casts[index]
		var def: AbilityDefinition = cast.get("def") as AbilityDefinition
		if def == null:
			_casts.remove_at(index)
			continue
		var interval: float = float(cast.get("tick_interval", def.tick_interval))
		cast["tick_timer"] = float(cast.get("tick_timer", 0.0)) + delta
		var status_emitted: Dictionary = cast.get("status_emitted", {}) as Dictionary
		while float(cast["tick_timer"]) >= interval - EPSILON and int(cast.get("ticks_remaining", 0)) > 0:
			cast["tick_timer"] = float(cast["tick_timer"]) - interval
			cast["ticks_remaining"] = int(cast.get("ticks_remaining", 0)) - 1
			_tick_periodic(def, int(cast.get("caster_id", 0)), int(cast.get("player_id", 0)), cast.get("position", Vector3.ZERO) as Vector3, int(cast.get("target_id", 0)), float(cast.get("radius", def.radius)), status_emitted)
		if int(cast.get("ticks_remaining", 0)) <= 0:
			_casts.remove_at(index)


func _advance_auras(delta: float) -> void:
	for index: int in range(_auras.size() - 1, -1, -1):
		var aura: Dictionary = _auras[index]
		var def: AbilityDefinition = aura.get("def") as AbilityDefinition
		if def == null:
			_auras.remove_at(index)
			continue
		var caster_id: int = int(aura.get("caster_id", 0))
		var caster: Dictionary = _find_target(caster_id)
		if not caster.is_empty():
			if not _is_alive(caster):
				_auras.remove_at(index)
				continue
			aura["position"] = _record_position(caster)
		aura["tick_timer"] = float(aura.get("tick_timer", 0.0)) + delta
		var interval: float = maxf(def.tick_interval, EPSILON)
		var status_emitted: Dictionary = aura.get("status_emitted", {}) as Dictionary
		while float(aura["tick_timer"]) >= interval - EPSILON:
			aura["tick_timer"] = float(aura["tick_timer"]) - interval
			_tick_periodic(def, caster_id, int(aura.get("player_id", 0)), aura.get("position", Vector3.ZERO) as Vector3, 0, def.radius, status_emitted)


func _tick_periodic(
	def: AbilityDefinition,
	caster_id: int,
	player_id: int,
	origin: Vector3,
	target_id: int,
	radius: float,
	status_emitted: Dictionary
) -> void:
	var targets: Array[Dictionary] = _select_targets(def, caster_id, player_id, origin, target_id, radius)
	for target: Dictionary in targets:
		_apply_periodic_target(def, caster_id, target, status_emitted)


func _select_targets(
	def: AbilityDefinition, caster_id: int, player_id: int, origin: Vector3, target_id: int, radius: float
) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for target: Dictionary in _get_targets():
		if not _is_alive(target):
			continue
		var uid: int = int(target.get("unit_id", 0))
		var owner_id: int = int(target.get("player_id", 0))
		if uid <= 0:
			continue
		match def.target_filter:
			&"self":
				if uid != caster_id:
					continue
			&"allies":
				if owner_id != player_id:
					continue
			&"enemies":
				if owner_id == player_id:
					continue
		if target_id > 0 and def.target_type != &"ground" and def.target_type != &"area":
			if uid != target_id:
				continue
		elif def.target_type == &"self" and radius <= 0.0 and uid != caster_id:
			continue
		elif radius > 0.0 and _flat_distance(_record_position(target), origin) > radius + EPSILON:
			if not (target_id > 0 and uid == target_id):
				continue
		elif radius <= 0.0 and (target_id > 0 and uid != target_id):
			continue
		result.append(target)
	return result


func _get_targets() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not _target_provider.is_valid():
		return result
	var raw: Variant = _target_provider.call()
	if not (raw is Array):
		return result
	for item: Variant in (raw as Array):
		if item is Dictionary:
			result.append(item as Dictionary)
	return result


func _find_target(unit_id: int) -> Dictionary:
	if unit_id <= 0:
		return {}
	for target: Dictionary in _get_targets():
		if int(target.get("unit_id", 0)) == unit_id:
			return target
	return {}


func _is_alive(target: Dictionary) -> bool:
	if target.is_empty():
		return false
	if target.has("alive") and not bool(target.get("alive", true)):
		return false
	if target.has("health") and float(target.get("health", 0.0)) <= 0.0:
		return false
	return true


func _is_building(target: Dictionary) -> bool:
	return bool(target.get("is_building", false))


func _target_armor_type(target: Dictionary) -> StringName:
	var raw: Variant = target.get("armor_type", &"light")
	if raw is StringName and DamageMatrix.is_valid_armor_type(raw as StringName):
		return raw as StringName
	if raw is String and DamageMatrix.is_valid_armor_type(StringName(raw as String)):
		return StringName(raw as String)
	if _is_building(target):
		return &"fortified"
	return &"light"


func _record_position(target: Dictionary) -> Vector3:
	var raw: Variant = target.get("position", Vector3.ZERO)
	return raw as Vector3 if raw is Vector3 else Vector3.ZERO


func _apply_health_loss(target: Dictionary, damage: float) -> void:
	if not target.has("health"):
		return
	var health: float = float(target.get("health", 0.0)) - damage
	if health <= 0.0:
		health = 0.0
		target["alive"] = false
	target["health"] = health
	if health <= 0.0:
		_announce_death_if_needed(target)


func _announce_death_if_needed(target: Dictionary) -> void:
	var uid: int = int(target.get("unit_id", 0))
	if uid <= 0 or _dead_announced.has(uid):
		return
	_dead_announced[uid] = true
	EventBus.publish(&"unit_died", {
		"entity_id": uid,
		"owner_player_id": int(target.get("player_id", 0)),
		"kind": &"building" if _is_building(target) else &"unit",
	})


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
