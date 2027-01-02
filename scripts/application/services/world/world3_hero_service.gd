class_name World3HeroService
extends RefCounted
## Extracted behavior module for [SkirmishWorld] (hero_service).
## Owns no state; all authoritative state stays on the world facade.

var _world: SkirmishWorld = null
## Per-tick command-aura cache: player_id -> Vector2(radius, damage_multiplier).
var _aura_cache_tick: float = -1.0
var _aura_cache: Dictionary = {}
## player_id -> resolved living hero entity (validated on every read).
var _hero_unit_cache: Dictionary = {}
## player_id -> active paid recall cast:
## {remaining, total, cost, hero_id, town_center_id, spot}
var _pending_recalls: Dictionary = {}


func configure(world: SkirmishWorld) -> void:
	_world = world


func reset() -> void:
	_pending_recalls.clear()
	_hero_unit_cache.clear()


func is_heroes_enabled() -> bool:
	return bool(_world._match_options.get("heroes_enabled", false))


func is_hero_unit(unit: SkirmishUnitEntity) -> bool:
	return unit != null and is_instance_valid(unit) and unit.has_meta(&"is_hero")


## Validated player-1 hero override configured through match options, or &""
## (enemy/AI slots and network seats keep their nation's own hero).
func get_player_hero_choice_id(player_id: int) -> StringName:
	if player_id != SkirmishWorld.PLAYER_ID:
		return &""
	return NationHeroCatalog.sanitize_hero_id(_world._match_options.get("player_hero_id", ""))

## Authoritative hero definition for [param player_id]: validated pre-match
## player-1 pick when configured, otherwise the player's nation hero.
func get_player_hero_definition(player_id: int) -> HeroDefinition:
	var choice_id: StringName = get_player_hero_choice_id(player_id)
	if choice_id != &"":
		var chosen: HeroDefinition = NationHeroCatalog.get_hero_definition(choice_id)
		if chosen != null:
			return chosen
	return NationHeroCatalog.get_nation_hero_definition(_world.get_player_nation(player_id))


## Sets the local player's hero choice (validated against [NationHeroCatalog]).
## Only player 1 may override; enemy/AI slots always use their nation hero.
## Empty hero_id clears the override back to the nation hero.
func set_player_hero_choice(player_id: int, hero_id: StringName) -> bool:
	if player_id != SkirmishWorld.PLAYER_ID or not _world.is_active_player(player_id):
		return false
	if String(hero_id).strip_edges().is_empty():
		_world._match_options["player_hero_id"] = ""
		return true
	var cleaned: StringName = NationHeroCatalog.sanitize_hero_id(hero_id)
	if cleaned == &"":
		return false
	_world._match_options["player_hero_id"] = String(cleaned)
	return true


func get_hero_unit(player_id: int) -> SkirmishUnitEntity:
	# Hot path: hero queries run every tick (hero RPG, HUD, targeting). Cache
	# the resolved living hero per player and validate cheaply instead of
	# scanning every unit entity on each call. Ownership, death, removal from
	# the world registry or loss of the hero meta all invalidate the entry.
	var cached: SkirmishUnitEntity = _hero_unit_cache.get(player_id) as SkirmishUnitEntity
	if cached != null and is_instance_valid(cached) and cached.owner_player_id == player_id \
			and cached._state != null and cached._state._is_alive and is_hero_unit(cached) \
			and _world.get_unit_by_id(cached.entity_id) == cached:
		return cached
	var best_id: int = 0
	for unit: SkirmishUnitEntity in _world._unit_entities:
		if unit.owner_player_id != player_id or not is_hero_unit(unit):
			continue
		var unit_state: UnitState = unit._state
		if unit_state == null or not unit_state._is_alive:
			continue
		if best_id == 0 or unit.entity_id < best_id:
			best_id = unit.entity_id
	var resolved: SkirmishUnitEntity = _world.get_unit_by_id(best_id) if best_id > 0 else null
	if resolved != null:
		_hero_unit_cache[player_id] = resolved
	else:
		_hero_unit_cache.erase(player_id)
	return resolved


func get_hero_respawn_remaining(player_id: int) -> float:
	return get_hero_recall_remaining(player_id)


func get_hero_recall_remaining(player_id: int) -> float:
	var pending: Dictionary = _pending_recalls.get(player_id, {}) as Dictionary
	if pending.is_empty():
		return 0.0
	return maxf(float(pending.get("remaining", 0.0)), 0.0)


func is_hero_recall_pending(player_id: int) -> bool:
	return _pending_recalls.has(player_id)


func get_pending_hero_recall(player_id: int) -> Dictionary:
	var pending: Dictionary = _pending_recalls.get(player_id, {}) as Dictionary
	if pending.is_empty():
		return {}
	return {
		"player_id": player_id,
		"hero_id": pending.get("hero_id", &"") as StringName,
		"remaining_seconds": maxf(float(pending.get("remaining", 0.0)), 0.0),
		"total_seconds": maxf(float(pending.get("total", 0.0)), 0.0),
		"progress": HeroRecallRules.recall_progress(
			float(pending.get("total", 0.0)), float(pending.get("remaining", 0.0))
		),
		"town_center_id": int(pending.get("town_center_id", 0)),
	}


func get_hero_recall_level(player_id: int) -> int:
	if _world != null and _world._hero_rpg_service != null \
			and _world._hero_rpg_service.has_player(player_id):
		return maxi(_world._hero_rpg_service.get_hero_level(player_id), 1)
	return 1


func has_fallen_hero(player_id: int) -> bool:
	if not is_heroes_enabled() or not _world.is_active_player(player_id):
		return false
	if _world.is_player_eliminated(player_id) or not _world._is_match_live():
		return false
	if not _world._fallen_heroes.has(player_id):
		return false
	return get_hero_unit(player_id) == null


func get_fallen_hero_id(player_id: int) -> StringName:
	if not has_fallen_hero(player_id):
		return &""
	var raw_id: Variant = _world._fallen_heroes.get(player_id, &"")
	if raw_id is StringName:
		return raw_id as StringName
	if raw_id is String:
		return StringName(raw_id as String)
	return &""


func get_hero_recall_cost(player_id: int) -> Dictionary:
	if get_player_hero_definition(player_id) == null:
		return {}
	return HeroRecallRules.recall_cost(get_hero_recall_level(player_id))


func get_hero_recall_duration(player_id: int) -> float:
	if get_player_hero_definition(player_id) == null:
		return 0.0
	return HeroRecallRules.recall_seconds(get_hero_recall_level(player_id))


func can_recall_hero(player_id: int) -> Dictionary:
	var definition: HeroDefinition = get_player_hero_definition(player_id)
	var hero_level: int = get_hero_recall_level(player_id)
	var result: Dictionary = {
		"ok": false,
		"reason": &"heroes_disabled",
		"cost": get_hero_recall_cost(player_id),
		"missing": {},
		"hero_id": definition.hero_id if definition != null else &"",
		"hero_name": definition.display_name if definition != null else "",
		"hero_level": hero_level,
		"recall_seconds": get_hero_recall_duration(player_id),
		"recall_remaining": get_hero_recall_remaining(player_id),
		"recall_progress": 0.0,
		"pending": is_hero_recall_pending(player_id),
		"town_center_id": 0,
	}
	if not is_heroes_enabled():
		return result
	if not _world._is_match_live():
		result["reason"] = &"match_over"
		return result
	if not _world.is_active_player(player_id) or _world.is_player_eliminated(player_id):
		result["reason"] = &"eliminated"
		return result
	if get_hero_unit(player_id) != null:
		result["reason"] = &"hero_alive"
		return result
	if is_hero_recall_pending(player_id):
		result["reason"] = &"recall_in_progress"
		result["hero_id"] = get_fallen_hero_id(player_id)
		result["town_center_id"] = int(
			(_pending_recalls.get(player_id, {}) as Dictionary).get("town_center_id", 0)
		)
		result["recall_progress"] = HeroRecallRules.recall_progress(
			float((_pending_recalls.get(player_id, {}) as Dictionary).get("total", 0.0)),
			get_hero_recall_remaining(player_id)
		)
		return result
	if definition == null or not _world._fallen_heroes.has(player_id):
		result["reason"] = &"no_fallen_hero"
		return result
	var fallen_id: StringName = get_fallen_hero_id(player_id)
	if String(fallen_id).is_empty():
		result["reason"] = &"no_fallen_hero"
		return result
	result["hero_id"] = fallen_id
	var town_center: BuildingEntity = _find_completed_town_center(player_id)
	if town_center == null:
		result["reason"] = &"town_center_required"
		return result
	result["town_center_id"] = town_center.entity_id
	var cost: Dictionary = get_hero_recall_cost(player_id)
	var missing: Dictionary = {}
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	if inventory == null:
		missing = cost.duplicate()
	else:
		for kind: String in ["gold", "food"]:
			var amount: int = int(cost.get(kind, 0))
			if amount <= 0:
				continue
			var have: int = inventory.get_amount(StringName(kind))
			if have < amount:
				missing[kind] = amount - have
	if not missing.is_empty():
		result["reason"] = &"not_enough_resources"
		result["missing"] = missing
		return result
	if _find_hero_recall_position(town_center) == Vector3.INF:
		result["reason"] = &"no_space"
		return result
	result["ok"] = true
	result["reason"] = &""
	return result


func request_recall_hero(player_id: int) -> Dictionary:
	var validation: Dictionary = can_recall_hero(player_id)
	var result: Dictionary = validation.duplicate(true)
	result["entity_id"] = 0
	result["deducted"] = {}
	result["state"] = &"rejected"
	if not bool(validation.get("ok", false)):
		var reason: StringName = validation.get("reason", &"") as StringName
		_world._emit_feedback(player_id, _world._hero_recall_error_message(reason), true)
		return result
	var town_center: BuildingEntity = _find_completed_town_center(player_id)
	var spot: Vector3 = Vector3.INF
	if town_center != null:
		spot = _find_hero_recall_position(town_center)
	if town_center == null or spot == Vector3.INF:
		result["ok"] = false
		result["reason"] = &"no_space"
		result["recall_remaining"] = 0.0
		result["pending"] = false
		_world._emit_feedback(player_id, _world._hero_recall_error_message(&"no_space"), true)
		return result
	var cost: Dictionary = get_hero_recall_cost(player_id)
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	if inventory == null or not inventory.spend_cost(cost):
		result["ok"] = false
		result["reason"] = &"not_enough_resources"
		result["missing"] = cost.duplicate()
		result["recall_remaining"] = 0.0
		result["pending"] = false
		_world._emit_feedback(player_id, _world._hero_recall_error_message(&"not_enough_resources"), true)
		return result
	var duration: float = get_hero_recall_duration(player_id)
	var fallen_id: StringName = get_fallen_hero_id(player_id)
	_pending_recalls[player_id] = {
		"remaining": duration,
		"total": duration,
		"cost": cost.duplicate(),
		"hero_id": fallen_id,
		"town_center_id": town_center.entity_id,
		"spot": spot,
	}
	result["ok"] = true
	result["reason"] = &""
	result["state"] = &"recalling"
	result["deducted"] = cost.duplicate()
	result["town_center_id"] = town_center.entity_id
	result["recall_seconds"] = duration
	result["recall_remaining"] = duration
	result["recall_progress"] = 0.0
	result["pending"] = true
	_world._emit_feedback(
		player_id,
		"Recalling hero at the Town Center in %s." % HeroRecallRules.format_seconds(duration),
		false
	)
	_world.hero_recall_started.emit(player_id, fallen_id, duration, spot)
	return result


## Advances active paid recalls and spawns the hero when the cast completes.
## A destroyed/removed Town Center cancels the cast and refunds its cost.
func tick(delta: float) -> void:
	if _pending_recalls.is_empty() or not is_finite(delta) or delta <= 0.0:
		return
	if not _world._is_match_live():
		return
	var ids: Array[int] = []
	for raw_id: Variant in _pending_recalls.keys():
		ids.append(int(raw_id))
	ids.sort()
	for player_id: int in ids:
		if not _pending_recalls.has(player_id):
			continue
		var pending: Dictionary = _pending_recalls[player_id] as Dictionary
		if _world.is_player_eliminated(player_id) or not _world.is_active_player(player_id):
			_pending_recalls.erase(player_id)
			continue
		if get_hero_unit(player_id) != null:
			_pending_recalls.erase(player_id)
			continue
		pending["remaining"] = maxf(float(pending.get("remaining", 0.0)) - delta, 0.0)
		if float(pending["remaining"]) > 0.0:
			continue
		var town_center: BuildingEntity = _world.get_building_by_id(
			int(pending.get("town_center_id", 0))
		) as BuildingEntity
		if town_center == null or not town_center.is_alive() or not town_center.is_constructed() \
				or town_center.owner_player_id != player_id:
			_cancel_pending_recall(player_id, &"town_center_required")
			continue
		var spot: Vector3 = _find_hero_recall_position(town_center)
		if spot == Vector3.INF:
			spot = pending.get("spot", Vector3.INF) as Vector3
		if spot == Vector3.INF or not _world._is_spawn_candidate_free(spot):
			_cancel_pending_recall(player_id, &"no_space")
			continue
		_pending_recalls.erase(player_id)
		var hero: SkirmishUnitEntity = _world._spawn_nation_hero_at(player_id, spot)
		if hero == null:
			_refund_recall(player_id, pending)
			_world._emit_feedback(player_id, _world._hero_recall_error_message(&"no_space"), true)
			continue
		_world._emit_feedback(
			player_id, "%s recalled at the Town Center." % hero.get_display_name(), false
		)


func _cancel_pending_recall(player_id: int, reason: StringName) -> void:
	var pending: Dictionary = _pending_recalls.get(player_id, {}) as Dictionary
	_pending_recalls.erase(player_id)
	if not pending.is_empty():
		_refund_recall(player_id, pending)
	_world._emit_feedback(player_id, _world._hero_recall_error_message(reason), true)


func _refund_recall(player_id: int, pending: Dictionary) -> void:
	var cost_raw: Variant = pending.get("cost", {})
	if not (cost_raw is Dictionary):
		return
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	if inventory != null:
		inventory.refund_cost(cost_raw as Dictionary)


func _find_completed_town_center(player_id: int) -> BuildingEntity:
	for building: BuildingEntity in _world._building_entities:
		if not is_instance_valid(building):
			continue
		if building.owner_player_id != player_id or not building.is_alive():
			continue
		if not building.is_constructed() or building.definition == null:
			continue
		if building.definition.building_id != &"building.town_center":
			continue
		return building
	return null


func _find_hero_recall_position(town_center: BuildingEntity) -> Vector3:
	if town_center == null or not is_instance_valid(town_center):
		return Vector3.INF
	var center: Vector3 = town_center.position
	var half: Vector2 = town_center.get_footprint_half_extents()
	var base_distance: float = maxf(half.x, half.y) + 1.1
	for ring: float in [1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0]:
		for step: int in range(16):
			var angle: float = TAU * float(step) / 16.0
			var offset_distance: float = base_distance * ring
			var candidate := Vector3(
				center.x + cos(angle) * offset_distance,
				center.y,
				center.z + sin(angle) * offset_distance
			)
			if _world._is_spawn_candidate_free(candidate):
				return Vector3(candidate.x, _world._ground_height_at(candidate.x, candidate.z), candidate.z)
	return Vector3.INF


func request_hero_move_input(
	player_id: int,
	hero_entity_id: int,
	move_direction: Vector3,
	look_direction: Vector3,
	delta: float,
	sprint: bool = false
) -> bool:
	if not _world._is_match_live():
		return false
	var hero: SkirmishUnitEntity = _owned_hero_unit(player_id, hero_entity_id)
	if hero == null:
		return false
	var step_delta: float = SkirmishHeroRules.sanitize_input_delta(delta)
	if step_delta <= 0.0:
		return false
	var input_direction: Vector3 = SkirmishHeroRules.sanitize_move_direction(move_direction)
	var look: Vector3 = SkirmishHeroRules.sanitize_look_direction(look_direction)
	if input_direction == Vector3.ZERO:
		if hero.get_task() == SkirmishUnitEntity.TASK_MOVE:
			hero.order_stop()
		elif hero.get_task() == SkirmishUnitEntity.TASK_IDLE and hero.is_moving():
			hero.order_stop()
		if look != Vector3.ZERO and hero.get_task() != SkirmishUnitEntity.TASK_ATTACK:
			hero.rotation.y = SkirmishHeroRules.get_facing_yaw(look)
		return true
	_world._clear_auto_attack(hero.entity_id)
	_world._clear_command_layer(hero.entity_id)
	_world._blocked_attack_time.erase(hero.entity_id)
	if hero.get_task() != SkirmishUnitEntity.TASK_IDLE:
		hero.order_stop()
	_world._ensure_building_blocker_caches()
	if _world._navigation.has_building_blockers():
		if _world._push_unit_out_of_solid_buildings(hero, _world._collect_solid_blockers()):
			_world.snap_unit_to_ground(hero)
	var speed_multiplier: float = SkirmishHeroRules.get_sprint_multiplier(sprint)
	var step: float = hero.get_move_speed() * speed_multiplier * step_delta
	var destination: Vector3 = _world._clamp_to_bounds(
		hero.position + input_direction * maxf(step, 0.0001), SkirmishWorld.MOVE_BOUNDS_INSET
	)
	hero.advance_towards(destination, 0.0, step_delta * speed_multiplier)
	_world.clamp_entity_to_bounds(hero, SkirmishWorld.MOVE_BOUNDS_INSET)
	_world.snap_unit_to_ground(hero)
	if look != Vector3.ZERO:
		hero.rotation.y = SkirmishHeroRules.get_facing_yaw(look)
	return true


func find_hero_attack_target(
	player_id: int,
	hero_entity_id: int,
	aim_direction: Vector3,
	max_distance: float = SkirmishHeroRules.HERO_ATTACK_REACH
) -> int:
	if not _world._is_match_live():
		return 0
	var hero: SkirmishUnitEntity = _owned_hero_unit(player_id, hero_entity_id)
	if hero == null:
		return 0
	var candidates: Array[Dictionary] = []
	for entity: Node3D in _world._entities.values():
		if entity == null or not is_instance_valid(entity) or entity == hero:
			continue
		if not _world._is_enemy_attack_target(entity, player_id):
			continue
		if _world.is_fog_enabled() and not _world.is_entity_visible_to(player_id, entity):
			continue
		var raw_id: Variant = entity.get("entity_id")
		if raw_id == null:
			continue
		candidates.append({
			"entity_id": int(raw_id),
			"position": entity.position,
			"radius": _world._get_target_body_radius(entity),
		})
	var reach: float = max_distance
	if not is_finite(reach) or reach <= 0.0:
		reach = SkirmishHeroRules.HERO_ATTACK_REACH
	return SkirmishHeroRules.select_attack_target(candidates, hero.position, aim_direction, reach)


func request_hero_attack(player_id: int, hero_entity_id: int, target_entity_id: int) -> bool:
	if _owned_hero_unit(player_id, hero_entity_id) == null:
		return false
	var ids: Array[int] = [hero_entity_id]
	return _world.request_attack(player_id, ids, target_entity_id)


func _owned_hero_unit(player_id: int, hero_entity_id: int) -> SkirmishUnitEntity:
	var hero: SkirmishUnitEntity = _world.get_unit_by_id(hero_entity_id)
	if hero == null or not hero.is_alive() or hero.owner_player_id != player_id:
		return null
	if not is_hero_unit(hero):
		return null
	return hero


func is_match_live() -> bool:
	return _world._is_match_live()


func get_hero_ranged_service() -> HeroRangedAttackService:
	return _world._hero_ranged_service


func request_hero_ranged_attack(
	player_id: int,
	hero_entity_id: int,
	aim_direction: Vector3,
	aim_distance: float = -1.0
) -> Dictionary:
	if _world._hero_ranged_service == null:
		return HeroRangedAttackService.build_failure_result(
			SkirmishHeroRangedRules.REASON_MATCH_INACTIVE
		)
	# Aimed shots must also respect siege-only walls/gates: report needs_siege
	# up-front (no cooldown spent) instead of firing a harmless projectile.
	var hero: SkirmishUnitEntity = _world.get_unit_by_id(hero_entity_id)
	if hero != null and hero.is_alive() and hero.owner_player_id == player_id and is_hero_unit(hero):
		var hero_def: HeroDefinition = get_player_hero_definition(player_id)
		var aim: Vector3 = SkirmishHeroRangedRules.sanitize_aim_direction(aim_direction)
		if (
			hero_def != null and aim != Vector3.ZERO
			and SkirmishHeroRangedRules.is_ready(
				_world._hero_ranged_service.get_cooldown_remaining(hero_entity_id)
			)
		):
			var target_id: int = _world._hero_ranged_service._select_target(
				player_id, hero, hero.position, aim, hero_def, aim_distance
			)
			var target: Node3D = _world.get_entity_by_id(target_id)
			if target != null and _world._attack_blocked_by_siege_requirement(hero.definition, target):
				_world._emit_feedback(player_id, SkirmishWorld.SIEGE_REQUIRED_MESSAGE, true)
				return HeroRangedAttackService.build_failure_result(&"needs_siege")
	return _world._hero_ranged_service.request_fire(player_id, hero_entity_id, aim_direction, aim_distance)


func _on_hero_ranged_shot_fired(shot: Dictionary) -> void:
	_world.hero_ranged_shot_fired.emit(shot)


func _on_hero_ranged_shot_resolved(shot: Dictionary) -> void:
	_world.hero_ranged_shot_resolved.emit(shot)


func get_hero_skill_service() -> HeroSkillService:
	return _world._hero_skill_service


func get_hero_skills(player_id: int) -> Array[Dictionary]:
	if _world._hero_skill_service == null:
		return []
	return _world._hero_skill_service.get_hero_skill_info(player_id)


func can_use_hero_skill(player_id: int, ability_id: StringName) -> Dictionary:
	if _world._hero_skill_service == null:
		return {
			"ok": false,
			"reason": HeroSkillRules.REASON_UNKNOWN_SKILL,
			"cooldown_remaining": 0.0,
		}
	return _world._hero_skill_service.can_use(player_id, ability_id)


func request_hero_skill(
	player_id: int,
	ability_id: StringName,
	target_position: Vector3 = Vector3.ZERO,
	aim_direction: Vector3 = Vector3.ZERO
) -> Dictionary:
	if _world._hero_skill_service == null:
		return HeroSkillService.build_failure_result(
			ability_id, HeroSkillRules.REASON_UNKNOWN_SKILL
		)
	return _world._hero_skill_service.request_skill(
		player_id, ability_id, target_position, aim_direction
	)


func is_hero_mounted(player_id: int) -> bool:
	return _world._hero_skill_service != null and _world._hero_skill_service.is_hero_mounted(player_id)


func request_hero_toggle_mount(player_id: int, hero_entity_id: int = 0) -> Dictionary:
	if hero_entity_id > 0:
		var hero: SkirmishUnitEntity = get_hero_unit(player_id)
		if hero == null or hero.entity_id != hero_entity_id:
			return HeroSkillService.build_failure_result(
				HeroSkillRules.ABILITY_WARHORSE, HeroSkillRules.REASON_NO_HERO
			)
	return request_hero_skill(player_id, HeroSkillRules.ABILITY_WARHORSE)


func _on_hero_skill_used(payload: Dictionary) -> void:
	_world.hero_skill_used.emit(payload)


func _on_hero_mount_changed(player_id: int, mounted: bool) -> void:
	_world.hero_mount_changed.emit(player_id, mounted)


func get_hero_rpg_service() -> SkirmishHeroRpgService:
	return _world._hero_rpg_service


func get_hero_progression(player_id: int) -> Dictionary:
	if _world._hero_rpg_service == null:
		return {}
	return _world._hero_rpg_service.get_hero_progression(player_id)


func get_hero_level(player_id: int) -> int:
	if _world._hero_rpg_service == null:
		return 0
	return _world._hero_rpg_service.get_hero_level(player_id)


func get_hero_relic(player_id: int) -> Dictionary:
	if _world._hero_rpg_service == null:
		return {}
	return _world._hero_rpg_service.get_hero_relic(player_id)


func get_relic_effect_summary(relic_id: StringName) -> String:
	if _world._hero_rpg_service == null:
		return ""
	return _world._hero_rpg_service.get_relic_effect_summary(relic_id)


func get_hero_relic_effect_summary(player_id: int) -> String:
	var relic_view: Dictionary = get_hero_relic(player_id)
	return str(relic_view.get("relic_summary", ""))


func get_relic_pickups() -> Array[Dictionary]:
	if _world._hero_rpg_service == null:
		return []
	return _world._hero_rpg_service.get_relic_pickups()


func request_pickup_relic(player_id: int, entity_id: int, hero_id: int = 0) -> Dictionary:
	if _world._hero_rpg_service == null:
		return {
			"ok": false, "reason": HeroRpgRules.REASON_HEROES_DISABLED,
			"entity_id": entity_id, "relic_id": &"", "relic_name": "",
			"relic_summary": "", "equipped": false, "slot_index": -1,
			"position": Vector3.ZERO,
		}
	return _world._hero_rpg_service.request_pickup_relic(player_id, entity_id, hero_id)


func award_hero_xp(player_id: int, amount: int, source: StringName) -> Dictionary:
	if _world._hero_rpg_service == null:
		return {
			"ok": false, "reason": HeroRpgRules.REASON_HEROES_DISABLED,
			"player_id": player_id, "hero_id": &"", "source": source,
			"requested": amount, "gained": 0, "previous_level": 0, "level": 0,
			"levels_gained": 0, "xp": 0, "xp_to_next": 0, "total_xp": 0,
			"unlocked_abilities": [] as Array[StringName],
		}
	return _world._hero_rpg_service.award_hero_xp(player_id, amount, source)


func award_objective_xp(player_id: int, amount: int = -1) -> Dictionary:
	if _world._hero_rpg_service == null:
		return {
			"ok": false, "reason": HeroRpgRules.REASON_HEROES_DISABLED,
			"player_id": player_id, "hero_id": &"", "source": HeroRpgRules.SOURCE_OBJECTIVE,
			"requested": amount, "gained": 0, "previous_level": 0, "level": 0,
			"levels_gained": 0, "xp": 0, "xp_to_next": 0, "total_xp": 0,
			"unlocked_abilities": [] as Array[StringName],
		}
	return _world._hero_rpg_service.award_objective_xp(player_id, amount)


func get_hero_command_aura(player_id: int) -> Dictionary:
	if _world._hero_rpg_service == null or not _world._hero_rpg_service.has_player(player_id):
		return {}
	var modifiers: Dictionary = _world._hero_rpg_service.get_player_modifiers(player_id)
	return {
		"player_id": player_id,
		"radius": float(modifiers.get("command_aura_radius", 0.0)),
		"damage_multiplier": float(modifiers.get("command_aura_damage_multiplier", 1.0)),
		"morale_bonus": float(modifiers.get("command_aura_morale_bonus", 0.0)),
	}


func get_hero_effective_ranged_range(player_id: int, definition: HeroDefinition) -> float:
	if definition == null:
		return 0.0
	var base_range: float = maxf(definition.ranged_range, 0.0)
	if _world._hero_rpg_service == null or not _world._hero_rpg_service.has_player(player_id):
		return base_range
	return maxf(base_range + _world._hero_rpg_service.get_relic_bonus(player_id, "ranged_range_bonus"), 0.0)


func _allocate_pickup_entity_id() -> int:
	var entity_id: int = _world._next_entity_id
	_world._next_entity_id += 1
	return entity_id


func _on_hero_rpg_xp_changed(player_id: int, progression: Dictionary) -> void:
	_world.hero_xp_changed.emit(player_id, progression)


func _on_hero_rpg_leveled_up(
	player_id: int, level: int, unlocked_abilities: Array[StringName]
) -> void:
	var hero: SkirmishUnitEntity = get_hero_unit(player_id)
	if hero != null:
		_apply_hero_progression_to_unit(player_id, hero)
	var hero_name: String = "Hero"
	if hero != null:
		hero_name = hero.get_display_name()
	else:
		var definition: HeroDefinition = get_player_hero_definition(player_id)
		if definition != null and not definition.display_name.strip_edges().is_empty():
			hero_name = definition.display_name
	var message: String = "%s reached level %d." % [hero_name, level]
	if not unlocked_abilities.is_empty():
		var ability_names: Array[String] = []
		for ability_id: StringName in unlocked_abilities:
			ability_names.append(_world._hero_rpg_service.get_ability_display_name(ability_id))
		if not ability_names.is_empty():
			message += " Unlocked: %s." % ", ".join(ability_names)
	_world._emit_feedback(player_id, message, false)
	_world.hero_leveled_up.emit(player_id, level, unlocked_abilities)


func _on_hero_rpg_relic_picked_up(player_id: int, relic_id: StringName, _entity_id: int) -> void:
	var relic: RelicDefinition = (
		_world._hero_rpg_service.get_relic_definition(relic_id) if _world._hero_rpg_service != null else null
	)
	var relic_name: String = relic.display_name if relic != null else String(relic_id)
	var summary: String = HeroRpgRules.summarize_bonuses(relic.get_bonuses()) if relic != null else ""
	var message: String = "Relic equipped: %s." % relic_name
	if not summary.is_empty():
		message += " %s." % summary
	_world._emit_feedback(player_id, message, false)
	var position: Vector3 = Vector3.ZERO
	var hero: SkirmishUnitEntity = get_hero_unit(player_id)
	if hero != null:
		position = hero.position
	_world._invalidate_passive_income()
	_world.hero_relic_picked_up.emit(player_id, relic_id, position)


func _on_hero_rpg_relic_dropped(
	player_id: int, relic_id: StringName, _entity_id: int, position: Vector3
) -> void:
	var relic: RelicDefinition = (
		_world._hero_rpg_service.get_relic_definition(relic_id) if _world._hero_rpg_service != null else null
	)
	var relic_name: String = relic.display_name if relic != null else String(relic_id)
	_world._emit_feedback(player_id, "Relic dropped: %s." % relic_name, false)
	_world._invalidate_passive_income()
	_world.hero_relic_dropped.emit(player_id, relic_id, position)


func _on_hero_rpg_relic_drop_ping(
	player_id: int, relic_id: StringName, position: Vector3
) -> void:
	_world.relic_drop_ping.emit(player_id, relic_id, position)
	EventBus.publish(&"relic_drop_ping", {
		"owner": player_id, "relic_id": relic_id,
		"x": position.x, "y": position.y, "z": position.z,
	})


func _on_hero_rpg_relic_effects_changed(player_id: int) -> void:
	_refresh_player_relic_effects(player_id)


func _refresh_player_relic_effects(player_id: int) -> void:
	if _world._hero_rpg_service == null or not _world._hero_rpg_service.has_player(player_id):
		return
	_world._invalidate_passive_income()
	_world._visibility.mark_dirty()
	var move_multiplier: float = _world._hero_rpg_service.get_relic_multiplier(player_id, "move_speed_multiplier")
	for unit: SkirmishUnitEntity in _world.get_units(player_id):
		if unit == null or not is_instance_valid(unit):
			continue
		if unit.has_method("set_relic_move_speed_multiplier"):
			unit.set_relic_move_speed_multiplier(move_multiplier)
	var hero: SkirmishUnitEntity = get_hero_unit(player_id)
	if hero != null:
		_apply_hero_progression_to_unit(player_id, hero)
	for building: BuildingEntity in _world.get_buildings(player_id):
		if building == null or not is_instance_valid(building) or building.definition == null:
			continue
		building.apply_resolved_stats(_world._resolve_building_stats_for(player_id, building.definition))


func _apply_hero_progression_to_unit(player_id: int, unit: SkirmishUnitEntity) -> void:
	if _world._hero_rpg_service == null or unit == null or not is_instance_valid(unit) or not unit.is_alive():
		return
	_world._visibility.mark_dirty()
	var progression: Dictionary = _world._hero_rpg_service.get_hero_progression(player_id)
	if progression.is_empty():
		return
	var bonuses: Dictionary = progression.get("stat_bonuses", {}) as Dictionary
	unit.set_hero_level_bonuses(
		float(bonuses.get("max_health_bonus", 0.0)),
		float(bonuses.get("attack_damage_bonus", 0.0)),
		float(bonuses.get("armor_bonus", 0.0))
	)


func _spawn_relic_pickups() -> void:
	if not is_heroes_enabled() or _world._hero_rpg_service == null:
		return
	var spawn_points: Array[Vector3] = []
	for player_id: int in _world._active_player_ids:
		var spawn: Vector3 = _world._spawn_position_for_player(player_id)
		spawn_points.append(spawn)
		spawn_points.append(spawn + SkirmishWorld.HERO_SPAWN_OFFSET)
	var used_positions: Array[Vector3] = []
	var index: int = 0
	for relic_id: StringName in _world._hero_rpg_service.get_unowned_relic_ids():
		var spot: Vector3 = _find_relic_pickup_position(index, spawn_points, used_positions)
		if spot == Vector3.INF:
			continue
		var pickup_id: int = _world._hero_rpg_service.spawn_relic_pickup(relic_id, spot)
		if pickup_id > 0:
			used_positions.append(spot)
			index += 1


func _find_relic_pickup_position(
	index: int, spawn_points: Array[Vector3], used_positions: Array[Vector3]
) -> Vector3:
	var bounds: Rect2 = _world.get_bounds()
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return Vector3.INF
	var center: Vector2 = bounds.get_center()
	var half: Vector2 = bounds.size * 0.5
	var inner: Rect2 = bounds.grow(-1.5)
	var ring_fractions: Array[float] = [0.42, 0.58, 0.28, 0.70, 0.20, 0.50, 0.34, 0.64, 0.76, 0.14]
	for fraction: float in ring_fractions:
		for step: int in range(24):
			var angle: float = TAU * (float(step) / 24.0 + float(index) * 0.137)
			var x: float = center.x + cos(angle) * half.x * fraction
			var z: float = center.y + sin(angle) * half.y * fraction
			if _is_relic_spot_free(Vector2(x, z), inner, spawn_points, used_positions):
				return Vector3(x, _world._ground_height_at(x, z), z)
	for attempt: int in range(160):
		var grid_index: int = (attempt + index * 17) % 160
		var gx: float = bounds.position.x + (float(grid_index % 16) + 0.5) / 16.0 * bounds.size.x
		var gz: float = bounds.position.y + (float(grid_index / 16) + 0.5) / 10.0 * bounds.size.y
		if _is_relic_spot_free(Vector2(gx, gz), inner, spawn_points, used_positions):
			return Vector3(gx, _world._ground_height_at(gx, gz), gz)
	return Vector3.INF


func _is_relic_spot_free(
	point: Vector2, inner: Rect2, spawn_points: Array[Vector3], used_positions: Array[Vector3]
) -> bool:
	if not inner.has_point(point):
		return false
	if _world.is_water_position(point.x, point.y, 0.45):
		return false
	if _world.is_position_blocked_for_unit(point.x, point.y, 1.1, &"land"):
		return false
	for spawn: Vector3 in spawn_points:
		if Vector2(spawn.x - point.x, spawn.z - point.y).length() < HeroRpgRules.PICKUP_MIN_SPAWN_DISTANCE:
			return false
	for used: Vector3 in used_positions:
		if Vector2(used.x - point.x, used.z - point.y).length() < HeroRpgRules.PICKUP_MIN_SPACING:
			return false
	return true


func _get_hero_command_aura_damage_multiplier(
	player_id: int, source_unit: SkirmishUnitEntity
) -> float:
	if _world._hero_rpg_service == null or not _world._hero_rpg_service.has_player(player_id):
		return 1.0
	if source_unit == null or not is_instance_valid(source_unit):
		return 1.0
	var hero: SkirmishUnitEntity = get_hero_unit(player_id)
	if hero == null or hero.entity_id == source_unit.entity_id:
		return 1.0
	var tick: float = _world._world_sim_time
	if _aura_cache_tick != tick:
		_aura_cache_tick = tick
		_aura_cache.clear()
	var cached: Variant = _aura_cache.get(player_id)
	var radius: float
	var multiplier: float
	if cached is Vector2:
		radius = (cached as Vector2).x
		multiplier = (cached as Vector2).y
	else:
		var modifiers: Dictionary = _world._hero_rpg_service.get_player_modifiers(player_id)
		radius = float(modifiers.get("command_aura_radius", 0.0))
		multiplier = float(modifiers.get("command_aura_damage_multiplier", 1.0))
		if not is_finite(radius) or radius < 0.0:
			radius = 0.0
		if not is_finite(multiplier) or multiplier <= 0.0:
			multiplier = 1.0
		_aura_cache[player_id] = Vector2(radius, multiplier)
	if radius <= 0.0:
		return 1.0
	if _world._planar_distance_xz(source_unit.position, hero.position) > radius:
		return 1.0
	return multiplier


func _apply_hero_lifesteal(source_unit: SkirmishUnitEntity, applied_damage: float) -> void:
	if source_unit == null or not is_instance_valid(source_unit) or not source_unit.is_alive():
		return
	if not is_hero_unit(source_unit) or _world._hero_rpg_service == null:
		return
	var owner_id: int = source_unit.owner_player_id
	if not _world._hero_rpg_service.has_player(owner_id):
		return
	var fraction: float = _world._hero_rpg_service.get_relic_bonus(owner_id, "lifesteal_fraction")
	if fraction <= 0.0 or not is_finite(fraction):
		return
	var state: UnitState = source_unit.get_state()
	if state != null and state.is_alive():
		state.heal(applied_damage * fraction)


func _award_hero_kill_xp(attacker_owner: int, target_owner: int, target_kind: StringName) -> void:
	if _world._hero_rpg_service == null or attacker_owner <= 0 or target_owner <= 0:
		return
	if attacker_owner == target_owner or not _world.is_hostile(attacker_owner, target_owner):
		return
	if target_kind == &"unit":
		_world._hero_rpg_service.award_hero_xp(
			attacker_owner, HeroRpgRules.XP_KILL_UNIT, HeroRpgRules.SOURCE_KILL_UNIT
		)
	elif target_kind == &"building":
		_world._hero_rpg_service.award_hero_xp(
			attacker_owner, HeroRpgRules.XP_KILL_BUILDING, HeroRpgRules.SOURCE_KILL_BUILDING
		)
