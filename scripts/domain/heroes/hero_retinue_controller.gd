class_name HeroRetinueController
extends RefCounted
## Follow state machine for the Call Retinue hero skill: owns the per-player
## escort roster, deterministic formation slots, throttled follow orders and
## the attack/re-follow loop. Driven by [HeroSkillService] each tick.
##
## Manual-order heuristic: the controller records the task/target/move-target it
## last issued per follower. A follower is released when its live task differs
## from that record (different move target, gather/build/carry, attack while
## moving or on a non-auto target, or a stop far from its slot). Followers that
## reached their slot and are auto-attacking a hostile inside their vision keep
## their membership and resume following once the target dies.

const MODE_FOLLOW: StringName = &"follow"
const MODE_ATTACK: StringName = &"attack"

var _world: Node = null
## player_id -> { hero_entity_id: int, members: Array[Dictionary] }.
var _retinues: Dictionary = {}


## Binds the controller to [param world] (SkirmishWorld or compatible stub).
func configure(world: Node) -> void:
	_world = world
	reset()


## Drops every retinue without touching unit orders.
func reset() -> void:
	_retinues.clear()


## Drops [param player_id]'s retinue (hero death/respawn).
func clear_player(player_id: int) -> void:
	_retinues.erase(player_id)


## True while [param player_id] has at least one registered follower.
func has_retinue(player_id: int) -> bool:
	return _retinues.has(player_id)


## Entity ids currently escorting [param player_id]'s hero, in slot order.
func get_unit_ids(player_id: int) -> Array[int]:
	var ids: Array[int] = []
	var state: Variant = _retinues.get(player_id)
	if not (state is Dictionary):
		return ids
	for raw_member: Variant in (state as Dictionary).get("members", []) as Array:
		if raw_member is Dictionary:
			var entity_id: int = int((raw_member as Dictionary).get("entity_id", 0))
			if entity_id > 0:
				ids.append(entity_id)
	return ids


## Registers [param selected_ids] (already ordered by slot) as the hero's new
## retinue and issues their first follow orders immediately. Replaces any
## previous retinue of the same player without touching the released units.
func begin(player_id: int, hero: SkirmishUnitEntity, selected_ids: Array[int]) -> void:
	if hero == null or selected_ids.is_empty():
		_retinues.erase(player_id)
		return
	var origin: Vector3 = hero.global_position
	var members: Array[Dictionary] = []
	for slot_index: int in range(selected_ids.size()):
		members.append({
			"entity_id": selected_ids[slot_index],
			"slot": slot_index,
			"mode": MODE_FOLLOW,
			"target_id": 0,
			"issued_task": &"",
			"issued_target_id": 0,
			"issued_move_target": Vector3.ZERO,
			"last_issue_hero_pos": origin,
			"last_issue_slot_pos": origin,
			"reissue_timer": 0.0,
			"force_reissue": true,
		})
	_retinues[player_id] = {"hero_entity_id": hero.entity_id, "members": members}
	for member: Dictionary in members:
		var unit: SkirmishUnitEntity = _get_unit_by_id(int(member.get("entity_id", 0)))
		if unit != null:
			_issue_slot_order(member, unit, hero)


## Advances every retinue by [param delta] seconds: drops dead/missing/released
## followers, engages hostiles near the hero and refreshes follow orders.
func tick(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0 or _retinues.is_empty():
		return
	var players: Array[int] = []
	for raw_player: Variant in _retinues.keys():
		players.append(int(raw_player))
	players.sort()
	for player_id: int in players:
		_tick_player(player_id, delta)


func _tick_player(player_id: int, delta: float) -> void:
	if not _retinues.has(player_id):
		return
	var state: Dictionary = _retinues[player_id] as Dictionary
	var hero: SkirmishUnitEntity = _get_live_hero(player_id)
	if hero == null or hero.entity_id != int(state.get("hero_entity_id", 0)):
		_retinues.erase(player_id)
		return
	var kept: Array[Dictionary] = []
	for raw_member: Variant in state.get("members", []) as Array:
		if not (raw_member is Dictionary):
			continue
		var member: Dictionary = raw_member as Dictionary
		member["reissue_timer"] = maxf(float(member.get("reissue_timer", 0.0)) - delta, 0.0)
		var unit: SkirmishUnitEntity = _get_unit_by_id(int(member.get("entity_id", 0)))
		if not _is_member_valid(unit, player_id, hero):
			continue
		if not bool(member.get("force_reissue", false)):
			if not _order_still_ours(member, unit, player_id):
				continue
		kept.append(member)
	state["members"] = kept
	if kept.is_empty():
		_retinues.erase(player_id)
		return
	var engage_target_id: int = _find_engage_target(player_id, hero.global_position)
	for member: Dictionary in kept:
		var unit: SkirmishUnitEntity = _get_unit_by_id(int(member.get("entity_id", 0)))
		if unit == null:
			continue
		if member.get("mode", MODE_FOLLOW) == MODE_ATTACK:
			if _is_valid_hostile(player_id, _get_entity(int(member.get("target_id", 0)))):
				continue
			_resume_follow(member)
		if engage_target_id > 0 and _should_engage(unit, hero):
			unit.order_attack(engage_target_id)
			member["mode"] = MODE_ATTACK
			member["target_id"] = engage_target_id
			member["issued_task"] = SkirmishUnitEntity.TASK_ATTACK
			member["issued_target_id"] = engage_target_id
			member["issued_move_target"] = Vector3.ZERO
			member["force_reissue"] = false
			continue
		_tick_follow_order(player_id, member, unit, hero)


## Resets a member (back) to follow mode; its slot order is reissued next tick.
func _resume_follow(member: Dictionary) -> void:
	member["mode"] = MODE_FOLLOW
	member["target_id"] = 0
	member["issued_task"] = SkirmishUnitEntity.TASK_IDLE
	member["issued_target_id"] = 0
	member["issued_move_target"] = Vector3.ZERO
	member["force_reissue"] = true


## True while [param unit]'s task still matches what the controller last issued
## (or an adopted at-slot auto-attack / arrival). Mutates [param member] on
## arrival/adoption; returns false when the player gave a different order.
func _order_still_ours(member: Dictionary, unit: SkirmishUnitEntity, player_id: int) -> bool:
	var task: StringName = unit.get_task()
	var issued: StringName = member.get("issued_task", &"") as StringName
	if issued == SkirmishUnitEntity.TASK_MOVE:
		var issued_target: Vector3 = member.get("issued_move_target", Vector3.ZERO) as Vector3
		if task == SkirmishUnitEntity.TASK_MOVE:
			return HeroSkillRules.planar_distance(unit.get_move_target(), issued_target) \
				<= HeroSkillRules.RETINUE_ORDER_EPSILON
		if task == SkirmishUnitEntity.TASK_IDLE \
				and HeroSkillRules.planar_distance(unit.global_position, issued_target) \
				<= HeroSkillRules.RETINUE_ARRIVED_TOLERANCE:
			member["issued_task"] = SkirmishUnitEntity.TASK_IDLE
			return true
		return false
	if issued == SkirmishUnitEntity.TASK_IDLE:
		if task == SkirmishUnitEntity.TASK_IDLE:
			return true
		if task == SkirmishUnitEntity.TASK_ATTACK:
			var target_id: int = unit.get_task_target_id()
			if _is_defend_auto_attack(unit, player_id, target_id):
				member["mode"] = MODE_ATTACK
				member["target_id"] = target_id
				member["issued_task"] = SkirmishUnitEntity.TASK_ATTACK
				member["issued_target_id"] = target_id
				member["issued_move_target"] = Vector3.ZERO
				member["force_reissue"] = false
				return true
		return false
	if issued == SkirmishUnitEntity.TASK_ATTACK:
		var attack_target_id: int = int(member.get("issued_target_id", 0))
		if task == SkirmishUnitEntity.TASK_ATTACK and unit.get_task_target_id() == attack_target_id:
			return true
		if task == SkirmishUnitEntity.TASK_IDLE \
				and not _is_valid_hostile(player_id, _get_entity(attack_target_id)):
			_resume_follow(member)
			return true
		return false
	return false


## Settles followers at their slot (order_stop) and reissues order_move only
## when the hero or slot moved more than RETINUE_REISSUE_DISTANCE, throttled by
## RETINUE_REISSUE_INTERVAL.
func _tick_follow_order(
	player_id: int, member: Dictionary, unit: SkirmishUnitEntity, hero: SkirmishUnitEntity
) -> void:
	var hero_pos: Vector3 = hero.global_position
	var slot_pos: Vector3 = _get_slot_position(hero, int(member.get("slot", 0)))
	if member.get("issued_task", &"") == SkirmishUnitEntity.TASK_MOVE \
			and unit.get_task() == SkirmishUnitEntity.TASK_MOVE:
		var issued_target: Vector3 = member.get("issued_move_target", Vector3.ZERO) as Vector3
		if HeroSkillRules.planar_distance(unit.global_position, issued_target) \
				<= HeroSkillRules.RETINUE_SLOT_ARRIVAL_DISTANCE:
			unit.order_stop()
			member["issued_task"] = SkirmishUnitEntity.TASK_IDLE
	if bool(member.get("force_reissue", false)):
		_issue_slot_order(member, unit, hero)
		return
	if float(member.get("reissue_timer", 0.0)) > 0.0:
		return
	var last_hero_pos: Vector3 = member.get("last_issue_hero_pos", hero_pos) as Vector3
	var last_slot_pos: Vector3 = member.get("last_issue_slot_pos", slot_pos) as Vector3
	var hero_moved: bool = HeroSkillRules.planar_distance(hero_pos, last_hero_pos) \
		> HeroSkillRules.RETINUE_REISSUE_DISTANCE
	var slot_moved: bool = HeroSkillRules.planar_distance(slot_pos, last_slot_pos) \
		> HeroSkillRules.RETINUE_REISSUE_DISTANCE
	if hero_moved or slot_moved:
		_issue_slot_order(member, unit, hero)


## Issues the follow order for [param member]'s current slot: order_move when
## outside RETINUE_SLOT_ARRIVAL_DISTANCE, otherwise order_stop and mark settled.
func _issue_slot_order(member: Dictionary, unit: SkirmishUnitEntity, hero: SkirmishUnitEntity) -> void:
	var hero_pos: Vector3 = hero.global_position
	var slot_pos: Vector3 = _get_slot_position(hero, int(member.get("slot", 0)))
	member["mode"] = MODE_FOLLOW
	member["target_id"] = 0
	member["issued_target_id"] = 0
	member["last_issue_hero_pos"] = hero_pos
	member["last_issue_slot_pos"] = slot_pos
	member["issued_move_target"] = slot_pos
	member["reissue_timer"] = HeroSkillRules.RETINUE_REISSUE_INTERVAL
	member["force_reissue"] = false
	if HeroSkillRules.planar_distance(unit.global_position, slot_pos) \
			> HeroSkillRules.RETINUE_SLOT_ARRIVAL_DISTANCE:
		unit.order_move(slot_pos)
		member["issued_task"] = SkirmishUnitEntity.TASK_MOVE
		return
	if unit.get_task() != SkirmishUnitEntity.TASK_IDLE:
		unit.order_stop()
	member["issued_task"] = SkirmishUnitEntity.TASK_IDLE


## Valid member: living owned combat unit, not the hero, still eligible.
func _is_member_valid(
	unit: SkirmishUnitEntity, player_id: int, hero: SkirmishUnitEntity
) -> bool:
	if unit == null or not is_instance_valid(unit) or unit == hero:
		return false
	if unit.owner_player_id != player_id or not unit.is_alive() or _is_hero_unit(unit):
		return false
	return HeroSkillRules.is_retinue_eligible(
		true, unit.is_worker(), unit.is_naval(), false, unit.get_attack_damage()
	)


## Nearest hostile unit/building within RETINUE_ENGAGE_RADIUS of [param origin].
func _find_engage_target(player_id: int, origin: Vector3) -> int:
	var candidates: Array[Dictionary] = []
	for hostile_id: int in _hostile_player_ids(player_id):
		if _world.has_method("get_units"):
			for raw: Variant in _world.call("get_units", hostile_id) as Array:
				if raw is SkirmishUnitEntity and is_instance_valid(raw as SkirmishUnitEntity):
					var unit: SkirmishUnitEntity = raw as SkirmishUnitEntity
					if _is_valid_hostile(player_id, unit):
						candidates.append({"entity_id": unit.entity_id, "position": unit.global_position})
		if _world.has_method("get_buildings"):
			for raw: Variant in _world.call("get_buildings", hostile_id) as Array:
				if raw is Node3D and is_instance_valid(raw as Node3D):
					var building: Node3D = raw as Node3D
					if _is_valid_hostile(player_id, building):
						candidates.append({"entity_id": _get_entity_id(building), "position": building.global_position})
	return HeroSkillRules.select_nearest_candidate(
		candidates, origin, HeroSkillRules.RETINUE_ENGAGE_RADIUS
	)


## Followers that are idle/moving and within the engage leash of the hero engage.
func _should_engage(unit: SkirmishUnitEntity, hero: SkirmishUnitEntity) -> bool:
	var task: StringName = unit.get_task()
	if task != SkirmishUnitEntity.TASK_IDLE and task != SkirmishUnitEntity.TASK_MOVE:
		return false
	return HeroSkillRules.planar_distance(unit.global_position, hero.global_position) \
		<= HeroSkillRules.RETINUE_ENGAGE_MAX_FOLLOWER_DISTANCE


## True when an at-slot attack is a world auto-attack (explicit auto-attack
## target id from the world, or auto-attack enabled + hostile inside unit vision).
func _is_defend_auto_attack(unit: SkirmishUnitEntity, player_id: int, target_id: int) -> bool:
	if target_id <= 0 or unit == null:
		return false
	if _world.has_method("get_auto_attack_target_id") \
			and int(_world.call("get_auto_attack_target_id", unit.entity_id)) == target_id:
		return true
	if not _world.has_method("is_auto_attack_enabled") \
			or not bool(_world.call("is_auto_attack_enabled")):
		return false
	var target: Node3D = _get_entity(target_id)
	if not _is_valid_hostile(player_id, target) or not unit.has_method("get_vision_range"):
		return false
	var vision: float = float(unit.call("get_vision_range"))
	return HeroSkillRules.planar_distance(unit.global_position, target.global_position) <= vision


# --- World accessors --------------------------------------------------------

func _get_live_hero(player_id: int) -> SkirmishUnitEntity:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_hero_unit"):
		return null
	var raw: Variant = _world.call("get_hero_unit", player_id)
	if not (raw is SkirmishUnitEntity):
		return null
	var unit: SkirmishUnitEntity = raw as SkirmishUnitEntity
	if not is_instance_valid(unit) or not unit.is_alive() or unit.owner_player_id != player_id:
		return null
	if not _is_hero_unit(unit):
		return null
	return unit


func _is_hero_unit(unit: SkirmishUnitEntity) -> bool:
	if unit == null or not is_instance_valid(unit):
		return false
	if _world != null and is_instance_valid(_world) and _world.has_method("is_hero_unit"):
		return bool(_world.call("is_hero_unit", unit))
	return unit.has_meta(&"is_hero") and bool(unit.get_meta(&"is_hero"))


func _get_entity(entity_id: int) -> Node3D:
	if _world == null or not is_instance_valid(_world) or entity_id <= 0:
		return null
	if not _world.has_method("get_entity_by_id"):
		return null
	var raw: Variant = _world.call("get_entity_by_id", entity_id)
	if raw is Node3D and is_instance_valid(raw as Node3D):
		return raw as Node3D
	return null


func _get_unit_by_id(entity_id: int) -> SkirmishUnitEntity:
	if _world == null or not is_instance_valid(_world) or entity_id <= 0:
		return null
	if _world.has_method("get_unit_by_id"):
		var raw: Variant = _world.call("get_unit_by_id", entity_id)
		if raw is SkirmishUnitEntity and is_instance_valid(raw as SkirmishUnitEntity):
			return raw as SkirmishUnitEntity
		return null
	var entity: Node3D = _get_entity(entity_id)
	if entity is SkirmishUnitEntity:
		return entity as SkirmishUnitEntity
	return null


func _get_entity_id(entity: Node3D) -> int:
	if entity == null or not is_instance_valid(entity):
		return 0
	var raw_id: Variant = entity.get("entity_id")
	if raw_id is int:
		return raw_id as int
	if raw_id is float:
		return int(raw_id)
	return 0


func _get_bounds() -> Rect2:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_bounds"):
		return Rect2()
	return _world.call("get_bounds") as Rect2


## Formation slot position for [param slot] around [param hero], clamped to bounds.
func _get_slot_position(hero: SkirmishUnitEntity, slot: int) -> Vector3:
	var point: Vector3 = HeroSkillRules.get_retinue_slot_position(
		hero.global_position, hero.rotation.y, slot
	)
	return HeroSkillRules.clamp_position_to_bounds(
		point, _get_bounds(), HeroSkillRules.SLOT_BOUNDS_INSET
	)


## Hostile player ids for [param player_id], sorted ascending.
func _hostile_player_ids(player_id: int) -> Array[int]:
	var ids: Array[int] = []
	if _world == null or not is_instance_valid(_world):
		return ids
	if _world.has_method("get_hostile_player_ids"):
		for raw: Variant in _world.call("get_hostile_player_ids", player_id) as Array:
			var hostile_id: int = int(raw)
			if hostile_id > 0 and hostile_id != player_id and not ids.has(hostile_id):
				ids.append(hostile_id)
	elif _world.has_method("get_active_player_ids"):
		for raw: Variant in _world.call("get_active_player_ids", player_id) as Array:
			var other_id: int = int(raw)
			if other_id <= 0 or other_id == player_id or ids.has(other_id):
				continue
			if _world.has_method("is_hostile") \
					and not bool(_world.call("is_hostile", player_id, other_id)):
				continue
			ids.append(other_id)
	ids.sort()
	return ids


## True when [param entity] is a living, enemy-owned unit/building for [param player_id].
func _is_valid_hostile(player_id: int, entity: Node3D) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	if not (entity is SkirmishUnitEntity) and not entity.has_method("get_state"):
		return false
	if entity.has_method("is_alive") and not bool(entity.call("is_alive")):
		return false
	if _world != null and is_instance_valid(_world) \
			and _world.has_method("_is_enemy_attack_target"):
		return bool(_world.call("_is_enemy_attack_target", entity, player_id))
	var raw_owner: Variant = entity.get("owner_player_id")
	if raw_owner == null or int(raw_owner) <= 0 or int(raw_owner) == player_id:
		return false
	return true
