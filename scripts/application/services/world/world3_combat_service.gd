class_name World3CombatService
extends RefCounted
## Extracted behavior module for [SkirmishWorld] (combat_service).
## Owns no state; all authoritative state stays on the world facade.

var _world: SkirmishWorld = null
## Per-tick player armor relic multiplier cache for incoming unit hits.
var _armor_cache_tick: float = -1.0
var _armor_cache: Dictionary = {}
var _definition_id_cache: Dictionary = {}
## Cached ford discs + union bounding box per map definition.
var _ford_definition: MapDefinition = null
var _ford_points: PackedVector2Array = PackedVector2Array()
var _ford_radius_sq: float = 0.0
var _ford_min_x: float = 0.0
var _ford_max_x: float = 0.0
var _ford_min_z: float = 0.0
var _ford_max_z: float = 0.0
var _ford_bounds_valid: bool = false


func configure(world: SkirmishWorld) -> void:
	_world = world


func _apply_damage_to_entity(target: Node3D, amount: float, source: Node3D = null) -> void:
	if target == null or not is_instance_valid(target) or not is_finite(amount) or amount <= 0.0:
		return
	var target_unit: SkirmishUnitEntity = target as SkirmishUnitEntity
	var target_building: BuildingEntity = target as BuildingEntity
	var target_animal: ResourceNodeEntity = target as ResourceNodeEntity
	var source_unit: SkirmishUnitEntity = source as SkirmishUnitEntity
	var source_building: BuildingEntity = source as BuildingEntity
	if target_building != null:
		if target_building.definition != null and SiegeRules.requires_siege_attacker(target_building.definition):
			var incoming_def: Variant = null
			if source_unit != null:
				incoming_def = source_unit.definition
			elif source_building != null:
				incoming_def = source_building.definition
			if not SiegeRules.is_siege_attacker(incoming_def):
				if source_unit != null:
					_world._emit_feedback(source_unit.owner_player_id, SkirmishWorld.SIEGE_REQUIRED_MESSAGE, true)
				return
	var attacker_def: Variant = null
	var attacker_id: int = 0
	var attacker_owner: int = 0
	if source_unit != null:
		attacker_def = source_unit.definition
		attacker_id = source_unit.entity_id
		attacker_owner = source_unit.owner_player_id
	elif source_building != null:
		attacker_def = source_building.definition
		attacker_id = source_building.entity_id
		attacker_owner = source_building.owner_player_id
	var final_amount: float = amount
	if source_unit != null:
		# Formation damage modifier scales outgoing unit damage once per hit.
		var attacker_multipliers: Vector4 = _world._formation_multipliers_for(source_unit)
		final_amount = _world._formation_scaled_value(final_amount, attacker_multipliers.z)
		if attacker_def is UnitDefinition:
			# Nation melee/ranged damage multipliers scale outgoing unit damage.
			final_amount *= _world.get_nation_unit_damage_multiplier(
				attacker_owner, attacker_def as UnitDefinition
			)
	if target_unit != null and source_unit != null:
		if (
			target_unit.definition != null and target_unit.definition.is_naval()
			and source_unit.definition != null
			and source_unit.definition.damage_multiplier_vs_naval > 1.0
		):
			final_amount *= source_unit.definition.damage_multiplier_vs_naval
	if source_unit != null and attacker_owner > 0:
		final_amount *= _world._get_hero_command_aura_damage_multiplier(
			attacker_owner, source_unit
		)
	var target_def: Variant = null
	var target_id: int = 0
	var target_kind: StringName = &"entity"
	if target_unit != null:
		target_def = target_unit.definition
		target_id = target_unit.entity_id
		target_kind = &"unit"
	elif target_building != null:
		target_def = target_building.definition
		target_id = target_building.entity_id
		target_kind = &"building"
	elif target_animal != null:
		target_id = target_animal.entity_id
		target_kind = &"animal"
	var context: Dictionary = {"attacker_id": attacker_id, "target_id": target_id}
	if _world._combat_resolver.is_morale_enabled() and attacker_id > 0 and attacker_def is UnitDefinition:
		var morale_multiplier: float = _world._combat_resolver.get_damage_multiplier(attacker_id)
		if is_finite(morale_multiplier) and morale_multiplier > 0.0 and not is_equal_approx(morale_multiplier, 1.0):
			context["bonus_multiplier"] = morale_multiplier
	var resolution: Dictionary = _world._combat_resolver.resolve_damage(attacker_def, target_def, final_amount, context)
	var applied_amount: float = float(resolution.get("damage", 0.0))
	if target_unit != null:
		if _world._hero_rpg_service != null:
			var armor_owner: int = target_unit.owner_player_id
			var tick: float = _world._world_sim_time
			if _armor_cache_tick != tick:
				_armor_cache_tick = tick
				_armor_cache.clear()
			var armor_bonus: float
			if _armor_cache.has(armor_owner):
				armor_bonus = float(_armor_cache[armor_owner])
			elif _world._hero_rpg_service.has_player(armor_owner):
				armor_bonus = _world._hero_rpg_service.get_relic_bonus(armor_owner, "armor_multiplier")
				_armor_cache[armor_owner] = armor_bonus
			else:
				_armor_cache[armor_owner] = 0.0
				armor_bonus = 0.0
			if armor_bonus > 0.0:
				applied_amount = HeroRpgRules.apply_relic_armor(applied_amount, armor_bonus)
		var hero_armor_bonus: float = target_unit.get_hero_armor_bonus()
		if hero_armor_bonus > 0.0:
			applied_amount = HeroRpgRules.apply_hero_armor_bonus(
				applied_amount, hero_armor_bonus
			)
		var mount_vulnerability: float = target_unit.get_mount_damage_taken_multiplier()
		if is_finite(mount_vulnerability) and mount_vulnerability > 0.0:
			applied_amount *= mount_vulnerability
		# Formation damage-taken modifier scales incoming unit damage. Loose
		# formation distinguishes siege/AoE (0.65x) from melee (1.15x).
		var target_formation: StringName = target_unit.get_formation_id()
		var damage_type: StringName = StringName(
			resolution.get("damage_type", DamageMatrix.DEFAULT_DAMAGE_TYPE)
		)
		var taken_multiplier: float = FormationEffectsRules.get_damage_taken_multiplier(
			target_formation, attacker_def, damage_type
		)
		applied_amount = _world._formation_scaled_value(applied_amount, taken_multiplier)
	if applied_amount <= 0.0 or not is_finite(applied_amount):
		return
	if target_animal != null:
		# Living game animals take combat damage; the killing hit turns them
		# into a harvestable carcass and stops their attackers.
		if source != null and target_animal.is_live_animal():
			target_animal.note_threat(source.position, attacker_id)
		var killed: bool = target_animal.apply_damage(applied_amount)
		_emit_combat_hit(resolution, applied_amount, attacker_def, target_def, attacker_id, target_id, target_kind, 0, not killed)
		if killed:
			var killer_player_id: int = source_unit.owner_player_id if source_unit != null else 0
			_world.handle_game_killed(target_animal, true, killer_player_id)
		return
	var state: UnitState = null
	var target_owner: int = 0
	if target_unit != null:
		state = target_unit.get_state()
		target_owner = target_unit.owner_player_id
	elif target_building != null:
		state = target_building.get_state()
		target_owner = target_building.owner_player_id
	if state == null:
		return
	if target_building != null and target_owner > 0:
		if _world.is_pure_combat_reveal_active():
			applied_amount *= PureCombatRevealRules.building_damage_multiplier(true)
		elif _world.is_player_exposed(target_owner):
			applied_amount = CollapseRules.apply_building_damage(applied_amount, true)
		var closure_multiplier: float = LargeMatchClosureRules.building_damage_multiplier(
			_world.get_active_player_count(),
			_world._territory_service.is_enabled(),
			_world._match_elapsed_seconds
		)
		if closure_multiplier > 1.0:
			applied_amount *= closure_multiplier
	if applied_amount <= 0.0 or not is_finite(applied_amount):
		return
	var morale_enabled: bool = _world._combat_resolver.is_morale_enabled()
	var health_before: float = state.get_current_health()
	var max_health: float = state.get_max_health()
	if morale_enabled:
		if attacker_id > 0:
			_world._combat_resolver.mark_in_combat(attacker_id)
		if target_kind == &"unit":
			_world._combat_resolver.mark_in_combat(target_id)
	var target_was_alive: bool = state.is_alive()
	state.apply_damage(applied_amount)
	var still_alive: bool = state.is_alive()
	var health_after: float = state.get_current_health() if still_alive else 0.0
	var hostile_hit: bool = (
		attacker_owner > 0 and target_owner > 0 and attacker_owner != target_owner
		and _world.is_hostile(attacker_owner, target_owner)
	)
	if hostile_hit and source_unit != null:
		_world._apply_hero_lifesteal(source_unit, applied_amount)
	if hostile_hit and target_was_alive and not still_alive:
		_world._award_hero_kill_xp(attacker_owner, target_owner, target_kind)
	_emit_combat_hit(resolution, applied_amount, attacker_def, target_def, attacker_id, target_id, target_kind, target_owner, still_alive)
	if hostile_hit and target_kind == &"building" and still_alive:
		_world._note_garrison_host_damage(target_id, _world._world_sim_time)
	if hostile_hit and target_owner > 0 and (target_kind == &"unit" or target_kind == &"building"):
		_world._maybe_emit_under_attack_alert(target_owner, target_id, target.position, target_kind)
	if target_building != null:
		_update_wall_breach_state(target_building, attacker_def)
	if morale_enabled and target_kind == &"unit" and still_alive and health_before > health_after:
		var shock: float = _world._combat_resolver.compute_damage_shock(health_before, health_after, max_health)
		if not is_zero_approx(shock):
			_apply_morale_delta_and_emit(target_id, shock, &"damage")


func _emit_combat_hit(
	resolution: Dictionary,
	applied_damage: float,
	attacker_def: Variant,
	target_def: Variant,
	attacker_id: int,
	target_id: int,
	target_kind: StringName,
	target_owner: int,
	target_alive: bool
) -> void:
	var payload: Dictionary = {
		"attacker_id": attacker_id,
		"target_id": target_id,
		"damage": applied_damage,
		"raw_damage": float(resolution.get("raw_damage", 0.0)),
		"damage_type": StringName(resolution.get("damage_type", DamageMatrix.DEFAULT_DAMAGE_TYPE)),
		"armor_type": StringName(resolution.get("armor_type", DamageMatrix.DEFAULT_ARMOR_TYPE)),
		"matrix_multiplier": float(resolution.get("matrix_multiplier", 1.0)),
		"tag_multiplier": float(resolution.get("tag_multiplier", 1.0)),
		"ability_id": StringName(resolution.get("ability_id", &"")),
		"total_multiplier": float(resolution.get("total_multiplier", 1.0)),
		"bonus_multiplier": float(resolution.get("bonus_multiplier", 1.0)),
		"wall_multiplier": float(resolution.get("wall_multiplier", 1.0)),
		"siege_keyword": StringName(resolution.get("siege_keyword", &"none")),
		"target_kind": target_kind,
		"target_owner_player_id": target_owner,
		"target_alive": target_alive,
		"attacker_def_id": _cached_definition_id(attacker_def),
		"target_def_id": _cached_definition_id(target_def),
	}
	_world.combat_hit_resolved.emit(payload)
	EventBus.publish(&"combat_hit", payload)


func _cached_definition_id(definition: Variant) -> StringName:
	if definition is Object:
		var instance_id: int = (definition as Object).get_instance_id()
		if _definition_id_cache.has(instance_id):
			return _definition_id_cache[instance_id] as StringName
		var resolved: StringName = CounterRules.get_definition_id(definition)
		_definition_id_cache[instance_id] = resolved
		return resolved
	return CounterRules.get_definition_id(definition)


func _refresh_ford_cache(definition: MapDefinition) -> void:
	_ford_definition = definition
	_ford_points = definition.ford_points if definition != null else PackedVector2Array()
	_ford_bounds_valid = false
	_ford_radius_sq = 0.0
	if definition == null or _ford_points.is_empty() or definition.ford_radius <= 0.0:
		return
	var radius: float = definition.ford_radius
	_ford_radius_sq = radius * radius
	var min_x: float = _ford_points[0].x - radius
	var max_x: float = _ford_points[0].x + radius
	var min_z: float = _ford_points[0].y - radius
	var max_z: float = _ford_points[0].y + radius
	for index: int in range(1, _ford_points.size()):
		var point: Vector2 = _ford_points[index]
		if point.x - radius < min_x: min_x = point.x - radius
		if point.x + radius > max_x: max_x = point.x + radius
		if point.y - radius < min_z: min_z = point.y - radius
		if point.y + radius > max_z: max_z = point.y + radius
	_ford_min_x = min_x
	_ford_max_x = max_x
	_ford_min_z = min_z
	_ford_max_z = max_z
	_ford_bounds_valid = true


func is_ford_at(x: float, z: float) -> bool:
	# Cached ford discs + union bbox; avoids per-call map definition and
	# reflective property lookups.
	var definition: MapDefinition = _world._cached_map_definition
	if definition != _ford_definition:
		_refresh_ford_cache(_world.get_map_definition())
	if not _ford_bounds_valid:
		return false
	if not is_finite(x) or not is_finite(z):
		return false
	if x < _ford_min_x or x > _ford_max_x or z < _ford_min_z or z > _ford_max_z:
		return false
	var points: PackedVector2Array = _ford_points
	var radius_sq: float = _ford_radius_sq
	for point: Vector2 in points:
		var dx: float = x - point.x
		var dz: float = z - point.y
		if dx * dx + dz * dz <= radius_sq:
			return true
	return false


func _is_unit_in_ford(unit: SkirmishUnitEntity) -> bool:
	if unit == null or unit._is_naval_cached:
		return false
	if not _ford_bounds_valid:
		if _world._cached_map_definition != _ford_definition:
			_refresh_ford_cache(_world.get_map_definition())
		if not _ford_bounds_valid:
			return false
	var pos: Vector3 = unit.position
	if (
		pos.x < _ford_min_x or pos.x > _ford_max_x
		or pos.z < _ford_min_z or pos.z > _ford_max_z
	):
		return false
	return is_ford_at(pos.x, pos.z)


func _get_retreat_point_for(player_id: int) -> Vector3:
	var fallback: BuildingEntity = null
	for building: BuildingEntity in _world.get_buildings(player_id):
		if not is_instance_valid(building) or not building.is_alive() or not building.is_constructed():
			continue
		if building.definition != null and building.definition.building_id == &"building.town_center":
			return building.position
		if fallback == null:
			fallback = building
	if fallback != null:
		return fallback.position
	if _world._map == null:
		return Vector3.INF
	return _world._spawn_position_for_player(player_id)


func _tick_routed_unit(unit: SkirmishUnitEntity, delta: float) -> void:
	var retreat: Vector3 = _get_retreat_point_for(unit.owner_player_id)
	if not is_finite(retreat.x) or not is_finite(retreat.z):
		unit.order_stop()
		return
	if _world._planar_distance_xz(unit.position, retreat) <= SkirmishWorld.ARRIVAL_DISTANCE:
		unit.order_stop()
		return
	if unit.get_task() != SkirmishUnitEntity.TASK_MOVE or unit.get_move_target().distance_squared_to(retreat) > 0.01:
		unit.order_move(retreat)
	var speed: float = _world._combat_resolver.get_move_speed_multiplier(unit.entity_id)
	unit.advance_towards(retreat, SkirmishWorld.ARRIVAL_DISTANCE, delta * speed)
	_world.snap_unit_to_ground(unit)


func _on_unit_routed(unit_id: int) -> void:
	var unit: SkirmishUnitEntity = _world.get_unit_by_id(unit_id)
	if unit == null or not unit.is_alive():
		return
	_world._clear_auto_attack(unit_id)
	unit.order_stop()


func _on_unit_recovered(unit_id: int) -> void:
	var unit: SkirmishUnitEntity = _world.get_unit_by_id(unit_id)
	if unit == null or not unit.is_alive():
		return
	if unit.get_task() != SkirmishUnitEntity.TASK_MOVE:
		return
	var retreat: Vector3 = _get_retreat_point_for(unit.owner_player_id)
	if is_finite(retreat.x) and unit.get_move_target().distance_squared_to(retreat) <= 0.05:
		unit.order_stop()


func _tick_combat_morale(delta: float) -> void:
	if not _world._combat_resolver.is_morale_enabled():
		return
	var transitions: Array[Dictionary] = _world._combat_resolver.tick(delta)
	for transition: Dictionary in transitions:
		var changed: bool = bool(transition.get("changed", false))
		var routed: bool = bool(transition.get("became_routed", false))
		var recovered: bool = bool(transition.get("recovered", false))
		if not changed and not routed and not recovered:
			continue
		var unit_id: int = int(transition.get("unit_id", 0))
		var unit: SkirmishUnitEntity = _world.get_unit_by_id(unit_id)
		transition["owner_player_id"] = unit.owner_player_id if unit != null else 0
		_emit_morale_transition(transition)


func _emit_morale_transition(transition: Dictionary) -> void:
	var payload: Dictionary = transition.duplicate()
	var unit_id: int = int(payload.get("unit_id", 0))
	payload["entity_id"] = unit_id
	payload["morale"] = float(payload.get("morale", MoraleRules.DEFAULT_MORALE))
	payload["state"] = payload.get("state", MoraleRules.STATE_STEADY)
	payload["recovered"] = bool(payload.get("recovered", false))
	_world.unit_morale_changed.emit(payload)
	EventBus.publish(&"morale_changed", payload)
	if bool(payload.get("became_routed", false)) or bool(payload.get("recovered", false)):
		EventBus.publish(&"unit_routed", payload)
	if bool(payload.get("became_routed", false)):
		_on_unit_routed(unit_id)
	elif bool(payload.get("recovered", false)):
		_on_unit_recovered(unit_id)


func _apply_morale_delta_and_emit(unit_id: int, delta: float, reason: StringName) -> Dictionary:
	if not _world._combat_resolver.is_morale_enabled():
		return {"ok": false, "unit_id": unit_id, "reason": &"morale_disabled"}
	var transition: Dictionary = _world._combat_resolver.apply_morale_delta(unit_id, delta, reason)
	if not bool(transition.get("ok", false)):
		return transition
	var unit: SkirmishUnitEntity = _world.get_unit_by_id(unit_id)
	transition["owner_player_id"] = unit.owner_player_id if unit != null else 0
	_emit_morale_transition(transition)
	return transition


func _apply_death_morale_shock(
	owner_player_id: int, world_position: Vector3, dead_entity_id: int, is_hero: bool
) -> void:
	if not _world._combat_resolver.is_morale_enabled():
		return
	var delta: float = MoraleRules.get_event_delta(&"leader_died" if is_hero else &"ally_died")
	if is_zero_approx(delta):
		return
	var shock_radius_sq: float = SkirmishCombatResolver.MORALE_SHOCK_RADIUS * SkirmishCombatResolver.MORALE_SHOCK_RADIUS
	for ally: SkirmishUnitEntity in _world._unit_entities:
		if not is_instance_valid(ally) or ally.entity_id == dead_entity_id:
			continue
		var ally_state: UnitState = ally._state
		if ally_state == null or not ally_state._is_alive:
			continue
		if ally.owner_player_id != owner_player_id:
			continue
		var dx: float = ally.position.x - world_position.x
		var dz: float = ally.position.z - world_position.z
		if dx * dx + dz * dz > shock_radius_sq:
			continue
		_apply_morale_delta_and_emit(ally.entity_id, delta, &"death_shock")


func _update_wall_breach_state(building: BuildingEntity, attacker_def: Variant = null) -> void:
	if building == null or not is_instance_valid(building):
		return
	if _world._entities.get(building.entity_id) != building or not building.is_alive():
		return
	var definition: BuildingDefinition = building.definition
	if definition == null or not definition.blocks_movement:
		return
	if _world._wall_breach_states.has(building.entity_id):
		return
	var breach: Dictionary = SiegeRules.get_breach_state(definition, building.get_health(), building.get_max_health())
	if not bool(breach.get("is_breached", false)):
		return
	_world._wall_breach_states[building.entity_id] = true
	_world._invalidate_routes()
	building.set_meta(&"wall_breached", true)
	building.set_meta(&"wall_breach_visual", &"breached")
	if building.has_method("get_damage_visual"):
		var visual: Variant = building.call("get_damage_visual")
		if visual != null and visual.has_method("advance"):
			visual.call("advance", 0.0)
	var payload: Dictionary = breach.duplicate()
	payload["entity_id"] = building.entity_id
	payload["owner_player_id"] = building.owner_player_id
	payload["building_id"] = definition.building_id
	payload["position"] = building.position
	payload["health"] = building.get_health()
	payload["max_health"] = building.get_max_health()
	payload["siege_keyword"] = SiegeRules.get_siege_keyword(attacker_def)
	payload["attacker_def_id"] = CounterRules.get_definition_id(attacker_def)
	_world.wall_breached.emit(payload)
	EventBus.publish(&"wall_breached", payload)
	_world._emit_feedback(building.owner_player_id, "%s breached!" % building.get_display_name(), true)
	for hostile_id: int in _world.get_hostile_player_ids(building.owner_player_id):
		_world._emit_feedback(hostile_id, "Enemy %s breached!" % building.get_display_name(), false)


func _resolve_counter_subject(subject: Variant) -> Variant:
	if subject is StringName or subject is String:
		var content_id: StringName = StringName(subject)
		var unit_definition: UnitDefinition = _world.get_unit_definition(content_id)
		if unit_definition != null:
			return unit_definition
		var building_definition: BuildingDefinition = _world.get_building_definition(content_id)
		if building_definition != null:
			return building_definition
		return subject
	if subject is int or subject is float:
		var entity: Node3D = _world.get_entity_by_id(int(subject))
		if entity == null:
			return subject
		var entity_definition: Variant = entity.get("definition")
		return entity_definition if entity_definition != null else subject
	return subject


func get_counter_hint(
	attacker_def: Variant, target_def: Variant, context: Dictionary = {}
) -> Dictionary:
	return CounterRules.get_counter_hint(
		_resolve_counter_subject(attacker_def),
		_resolve_counter_subject(target_def),
		context
	)


func get_counter_hint_for_entities(
	attacker_entity_id: int, target_entity_id: int, context: Dictionary = {}
) -> Dictionary:
	var attacker: Node3D = _world.get_entity_by_id(attacker_entity_id)
	var target: Node3D = _world.get_entity_by_id(target_entity_id)
	if attacker == null or target == null:
		return {
			"attacker_id": attacker_entity_id,
			"target_id": target_entity_id,
			"attacker_def_id": &"",
			"target_def_id": &"",
			"multiplier": 1.0,
			"matrix_multiplier": 1.0,
			"tag_multiplier": 1.0,
			"advantage": &"even",
			"matched_tags": [] as Array[StringName],
			"damage_type": DamageMatrix.DEFAULT_DAMAGE_TYPE,
			"armor_type": DamageMatrix.DEFAULT_ARMOR_TYPE,
			"text": "",
		}
	var typed_context: Dictionary = context.duplicate()
	if not typed_context.has("attacker_id"):
		typed_context["attacker_id"] = attacker_entity_id
	if not typed_context.has("target_id"):
		typed_context["target_id"] = target_entity_id
	return CounterRules.get_counter_hint(
		attacker.get("definition"), target.get("definition"), typed_context
	)


func get_counter_hints_for_target(
	target_def: Variant, candidate_defs: Array = [], context: Dictionary = {}
) -> Array[Dictionary]:
	var resolved_target: Variant = _resolve_counter_subject(target_def)
	var candidates: Array = candidate_defs
	if candidates.is_empty():
		var registry_defs: Array[UnitDefinition] = []
		for raw_id: Variant in _world._unit_definitions.keys():
			var definition: UnitDefinition = _world._unit_definitions[raw_id] as UnitDefinition
			if definition != null:
				registry_defs.append(definition)
		registry_defs.sort_custom(func(a: UnitDefinition, b: UnitDefinition) -> bool:
			return String(CounterRules.get_definition_id(a)) < String(CounterRules.get_definition_id(b))
		)
		for definition: UnitDefinition in registry_defs:
			candidates.append(definition)
	return CounterRules.get_counter_units(resolved_target, candidates, context)


func get_counter_advice_for_target(
	target_type: Variant, candidate_defs: Array = [], context: Dictionary = {}
) -> Array[Dictionary]:
	return get_counter_hints_for_target(target_type, candidate_defs, context)
