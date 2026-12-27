class_name CombatService
extends Node
## Local-host authoritative melee combat coordinator.
##
## Callers submit attack intents ([method request_attack]); the service validates
## registration, ownership, liveness and targeting before storing an active
## target. Every simulation tick ([method advance], also driven by
## [method _physics_process]) resolves cooldowns, range checks, chase move orders
## and damage through [CombatRules] and [HeroState]. Presentation (HUD, VFX,
## animation) only listens to the emitted signals and never computes damage.
## The service is transport-agnostic: in multiplayer only the host runs it, and
## [DuelNetworkBridge] derives the acting player from the transport peer before
## submitted intents reach this service. Payload ownership fields are never trusted.

signal attack_order_accepted(attacker: HeroEntity, target: HeroEntity)
signal attack_order_rejected(attacker: HeroEntity, reason: StringName)
signal attack_resolved(attacker: HeroEntity, target: HeroEntity, damage: float)
## Emitted once when an active attack stops. [param target_died] is true when the
## target died or was freed; it is false when the attacker died, the attack was
## cancelled, or the attacker was unregistered. A freed target is passed as null.
signal attack_ended(attacker: HeroEntity, target: HeroEntity, target_died: bool)

const REASON_INVALID_ATTACKER: StringName = &"invalid_attacker"
const REASON_INVALID_TARGET: StringName = &"invalid_target"
const REASON_NOT_REGISTERED: StringName = &"not_registered"
const REASON_ATTACKER_DEAD: StringName = &"attacker_dead"
const REASON_TARGET_DEAD: StringName = &"target_dead"
const REASON_SAME_TEAM: StringName = &"same_team"
const REASON_SELF_TARGET: StringName = &"self_target"

## Seconds between chase move-order refreshes while closing on a target.
const CHASE_REPATH_INTERVAL: float = 0.3
## Target displacement (metres, XZ) that forces an immediate chase refresh.
const CHASE_TARGET_MOVE_THRESHOLD: float = 0.75
## Float residue absorbed when decrementing cooldowns so exact interval steps land.
const COOLDOWN_EPSILON: float = 0.0001


## Per-hero bookkeeping. Cooldown persists across target switches and cancels so
## re-targeting cannot be used to swing faster than the attack interval.
class HeroRecord:
	extends RefCounted
	var hero: HeroEntity
	var attack_target: HeroEntity = null
	# Freed objects compare equal to null, so an explicit flag distinguishes
	# "no active target" from "target was freed while active".
	var has_attack_target: bool = false
	var cooldown_remaining: float = 0.0
	var chase_elapsed: float = 0.0
	var chase_target_position: Vector3 = Vector3.ZERO
	var has_chase_order: bool = false


var _records: Dictionary = {}          # int (instance id) -> HeroRecord
var _registered_ids: Array[int] = []   # registration order for deterministic ticks


func _physics_process(delta: float) -> void:
	advance(delta)


## Adds [param hero] to the combat roster. Idempotent; freed heroes are ignored.
func register_hero(hero: HeroEntity) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	var id: int = hero.get_instance_id()
	if _records.has(id):
		return
	var record: HeroRecord = HeroRecord.new()
	record.hero = hero
	_records[id] = record
	_registered_ids.append(id)


## Removes [param hero]. An active attack is ended once so listeners can clear
## their attack presentation.
func unregister_hero(hero: HeroEntity) -> void:
	var record: HeroRecord = _get_record(hero)
	if record == null:
		return
	var target: HeroEntity = record.attack_target
	_records.erase(hero.get_instance_id())
	_registered_ids.erase(hero.get_instance_id())
	if not record.has_attack_target:
		return
	if is_instance_valid(target):
		attack_ended.emit(hero, target, not _is_alive(target))
	else:
		attack_ended.emit(hero, null, true)


## Returns a copy of the registered heroes in registration order.
func get_registered_heroes() -> Array[HeroEntity]:
	var heroes: Array[HeroEntity] = []
	for id: int in _registered_ids:
		var record: HeroRecord = _records.get(id) as HeroRecord
		if record != null and is_instance_valid(record.hero):
			heroes.append(record.hero)
	return heroes


## Validates and applies an attack intent. Returns true when [param attacker] is
## (already or newly) attacking [param target]; otherwise emits
## [signal attack_order_rejected] with one of the REASON_* constants.
func request_attack(attacker: HeroEntity, target: HeroEntity) -> bool:
	var reason: StringName = _validate_attack_request(attacker, target)
	if reason != &"":
		attack_order_rejected.emit(attacker, reason)
		return false
	var record: HeroRecord = _records[attacker.get_instance_id()] as HeroRecord
	if record.has_attack_target and record.attack_target == target:
		return true
	record.attack_target = target
	record.has_attack_target = true
	_reset_chase(record)
	attack_order_accepted.emit(attacker, target)
	return true


## Drops [param attacker]'s active target and chase state without stopping its
## movement or dealing damage. Emits [signal attack_ended] only if a target was
## active. Cooldown is preserved.
func cancel_attack(attacker: HeroEntity) -> void:
	var record: HeroRecord = _get_record(attacker)
	if record == null:
		return
	var target: HeroEntity = record.attack_target
	var had_target: bool = record.has_attack_target
	record.attack_target = null
	record.has_attack_target = false
	_reset_chase(record)
	if not had_target:
		return
	if is_instance_valid(target):
		attack_ended.emit(attacker, target, false)
	else:
		attack_ended.emit(attacker, null, true)


## Returns the active target, or null when there is none, it is dead/freed, or
## the attacker itself is dead/freed.
func get_attack_target(attacker: HeroEntity) -> HeroEntity:
	var record: HeroRecord = _get_record(attacker)
	if record == null or not record.has_attack_target:
		return null
	var target: HeroEntity = record.attack_target
	if target == null or not is_instance_valid(target):
		return null
	if not _is_alive(target) or not _is_alive(attacker):
		return null
	return target


func is_attacking(attacker: HeroEntity) -> bool:
	return get_attack_target(attacker) != null


## Seconds until [param attacker] may swing again. Zero when ready or unknown.
func get_cooldown_remaining(attacker: HeroEntity) -> float:
	var record: HeroRecord = _get_record(attacker)
	if record == null:
		return 0.0
	return maxf(record.cooldown_remaining, 0.0)


## Advances combat by [param delta] seconds. Public so tests and a future fixed
## tick loop can drive combat deterministically; [_physics_process] also calls it.
func advance(delta: float) -> void:
	if not is_finite(delta) or delta < 0.0:
		return
	# Iterate a snapshot: signal listeners may register or unregister heroes.
	var ids: Array[int] = _registered_ids.duplicate()
	for id: int in ids:
		var record: HeroRecord = _records.get(id) as HeroRecord
		if record == null:
			continue
		record.cooldown_remaining = maxf(record.cooldown_remaining - delta, 0.0)
		if record.cooldown_remaining <= COOLDOWN_EPSILON:
			record.cooldown_remaining = 0.0
		_tick_record(record, delta)
	_prune_freed_records()


func _tick_record(record: HeroRecord, delta: float) -> void:
	var attacker: HeroEntity = record.hero
	if attacker == null or not is_instance_valid(attacker):
		return
	if not record.has_attack_target:
		return
	var target: HeroEntity = record.attack_target
	if target == null or not is_instance_valid(target):
		# Freed target: release the order once; nothing left to chase or damage.
		attacker.stop_movement()
		_finish_order(record, null, true)
		return
	if not _is_alive(attacker):
		# Dead attackers never swing or chase; HeroEntity already stopped them.
		_finish_order(record, target, not _is_alive(target))
		return
	if not _is_alive(target):
		attacker.stop_movement()
		_finish_order(record, target, true)
		return
	var definition: HeroDefinition = attacker.definition
	var target_state: HeroState = target.get_hero_state()
	if definition == null or target_state == null:
		_finish_order(record, target, false)
		return
	if CombatRules.is_in_attack_range(attacker.global_position, target.global_position, definition.attack_range):
		if attacker.is_moving():
			attacker.stop_movement()
		_reset_chase(record)
		_try_swing(record, attacker, target, definition, target_state)
		return
	_update_chase(record, attacker, target, delta)


func _try_swing(record: HeroRecord, attacker: HeroEntity, target: HeroEntity, definition: HeroDefinition, target_state: HeroState) -> void:
	if record.cooldown_remaining > 0.0:
		return
	var interval: float = definition.attack_interval
	if not is_finite(interval) or interval <= 0.0:
		return
	var damage: float = CombatRules.compute_damage(definition)
	if damage <= 0.0:
		return
	record.cooldown_remaining = interval
	target_state.apply_damage(damage)
	attack_resolved.emit(attacker, target, damage)
	if not target_state.is_alive() and _is_active_order(record, attacker, target):
		attacker.stop_movement()
		_finish_order(record, target, true)


## Out of range: keep a chase move order pointed at the target, refreshing it
## when the attacker stalled, the target moved far enough, or the interval elapsed.
func _update_chase(record: HeroRecord, attacker: HeroEntity, target: HeroEntity, delta: float) -> void:
	record.chase_elapsed += delta
	var target_position: Vector3 = target.global_position
	var needs_refresh: bool = not record.has_chase_order
	if not needs_refresh:
		needs_refresh = not attacker.is_moving()
	if not needs_refresh:
		needs_refresh = record.chase_elapsed >= CHASE_REPATH_INTERVAL
	if not needs_refresh:
		needs_refresh = CombatRules.flat_distance(record.chase_target_position, target_position) > CHASE_TARGET_MOVE_THRESHOLD
	if not needs_refresh:
		return
	record.has_chase_order = true
	record.chase_elapsed = 0.0
	record.chase_target_position = target_position
	attacker.apply_move_order(target_position)


func _validate_attack_request(attacker: HeroEntity, target: HeroEntity) -> StringName:
	if attacker == null or not is_instance_valid(attacker) or not attacker.is_inside_tree():
		return REASON_INVALID_ATTACKER
	if attacker.get_hero_state() == null:
		return REASON_INVALID_ATTACKER
	if not _records.has(attacker.get_instance_id()):
		return REASON_NOT_REGISTERED
	if target == null or not is_instance_valid(target) or not target.is_inside_tree():
		return REASON_INVALID_TARGET
	if target.get_hero_state() == null:
		return REASON_INVALID_TARGET
	if not _records.has(target.get_instance_id()):
		return REASON_NOT_REGISTERED
	if attacker == target:
		return REASON_SELF_TARGET
	if not _is_alive(attacker):
		return REASON_ATTACKER_DEAD
	if not _is_alive(target):
		return REASON_TARGET_DEAD
	if not CombatRules.is_hostile(attacker.owner_peer_id, target.owner_peer_id):
		return REASON_SAME_TEAM
	return &""


func _finish_order(record: HeroRecord, target: HeroEntity, target_died: bool) -> void:
	record.attack_target = null
	record.has_attack_target = false
	_reset_chase(record)
	var attacker: HeroEntity = record.hero
	if attacker == null or not is_instance_valid(attacker):
		return
	var safe_target: HeroEntity = null
	if target != null and is_instance_valid(target):
		safe_target = target
	attack_ended.emit(attacker, safe_target, target_died or safe_target == null)


func _is_active_order(record: HeroRecord, attacker: HeroEntity, target: HeroEntity) -> bool:
	if not is_instance_valid(attacker) or not is_instance_valid(target):
		return false
	var current: HeroRecord = _records.get(attacker.get_instance_id()) as HeroRecord
	return current == record and record.has_attack_target and record.attack_target == target


func _reset_chase(record: HeroRecord) -> void:
	record.chase_elapsed = 0.0
	record.chase_target_position = Vector3.ZERO
	record.has_chase_order = false


func _prune_freed_records() -> void:
	var stale_ids: Array[int] = []
	for id: int in _registered_ids:
		var record: HeroRecord = _records.get(id) as HeroRecord
		if record == null or not is_instance_valid(record.hero):
			stale_ids.append(id)
	for id: int in stale_ids:
		_records.erase(id)
		_registered_ids.erase(id)


func _get_record(hero: HeroEntity) -> HeroRecord:
	if hero == null or not is_instance_valid(hero):
		return null
	return _records.get(hero.get_instance_id()) as HeroRecord


func _is_alive(hero: HeroEntity) -> bool:
	if hero == null or not is_instance_valid(hero):
		return false
	var hero_state: HeroState = hero.get_hero_state()
	return hero_state != null and hero_state.is_alive()
