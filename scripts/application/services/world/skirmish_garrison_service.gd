class_name SkirmishGarrisonService
extends RefCounted
## Worker garrison alarm runtime for [SkirmishWorld].
##
## Owns per-player alarm states, sheltered worker snapshots and host/worker
## lookup maps; delegates aura/planning rules to GarrisonAlarmRules while the
## owning world handles entity lifecycle, economy and signals.

var _world: SkirmishWorld = null
## Garrison alarm (city raid): player_id -> { host_entity_id -> alarm state }.
var _garrison_alarm_states: Dictionary = {}
## host_entity_id -> Array[Dictionary] saved worker snapshots (off battlefield).
var _garrison_workers: Dictionary = {}
## worker_entity_id (original id) -> host_entity_id.
var _garrison_worker_hosts: Dictionary = {}


func configure(world: SkirmishWorld) -> void:
	_world = world


func reset() -> void:
	_garrison_alarm_states.clear()
	_garrison_workers.clear()
	_garrison_worker_hosts.clear()


## Occupant snapshots for a garrison host building (empty for non-hosts).
func get_garrison_occupants(building_entity_id: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var raw: Variant = _garrison_workers.get(building_entity_id, [])
	if not (raw is Array):
		return result
	for entry: Variant in raw as Array:
		if not (entry is Dictionary):
			continue
		var snapshot: Dictionary = (entry as Dictionary).duplicate(true)
		var unit_id: StringName = StringName(str(snapshot.get("unit_id", &"")))
		var definition: UnitDefinition = _world.get_unit_definition(unit_id)
		snapshot["display_name"] = definition.display_name if definition != null else String(unit_id)
		result.append(snapshot)
	return result


## Releases every occupant from a garrison host into the battlefield (manual
## "Unload"/"Release" button and AoE-style occupant panel).
func request_release_garrison_occupants(player_id: int, building_entity_id: int) -> Dictionary:
	if not _world._is_match_live():
		return {"ok": false, "reason": &"match_over", "released": []}
	if not _world.is_active_player(player_id) or _world._eliminated_players.has(player_id):
		return {"ok": false, "reason": &"invalid_player", "released": []}
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	if (
		building == null or not building.is_alive() or building.owner_player_id != player_id
		or not _is_garrison_host_building(building, player_id)
	):
		_world._emit_feedback(player_id, "Select an own completed garrison building.", true)
		return {"ok": false, "reason": &"no_hosts", "released": []}
	var released: Array[int] = _release_garrison_host(player_id, building_entity_id, &"manual")
	if released.is_empty():
		_world._emit_feedback(player_id, "No occupants inside this building.", true)
		return {"ok": false, "reason": &"empty", "released": released}
	var states: Dictionary = _ensure_garrison_player_states(player_id)
	var current: Dictionary = states.get(building_entity_id, GarrisonAlarmRules.create_alarm_state()) as Dictionary
	if bool(current.get("active", false)):
		states[building_entity_id] = GarrisonAlarmRules.release_alarm(current)
		_garrison_alarm_states[player_id] = states
		_world.garrison_alarm_changed.emit(player_id, [building_entity_id] as Array[int], false)
	_world._emit_feedback(player_id, "Released %d occupant(s)." % released.size(), false)
	return {"ok": true, "reason": &"ok", "released": released}


## Toggles or forces the garrison alarm for [param player_id].
## building_ids empty -> all own valid hosts; otherwise only own alive created
## host buildings among ids. force: -1 toggle, 0 release, 1 activate.
## Returns {ok, active, hosts, garrisoned, released, reason, message}.
func request_garrison_alarm(
	player_id: int, building_ids: Array[int] = [], force: int = -1
) -> Dictionary:
	if not _world._is_match_live():
		_world._emit_feedback(player_id, "The match is over.", true)
		return _garrison_result(false, false, [], 0, 0, &"match_over", "The match is over.")
	if not _world.is_active_player(player_id) or _world._eliminated_players.has(player_id):
		_world._emit_feedback(player_id, "Only an active match player can call the garrison alarm.", true)
		return _garrison_result(false, false, [], 0, 0, &"invalid_player", "Only an active match player can call the garrison alarm.")
	var targets: Array[int] = _resolve_garrison_targets(player_id, building_ids)
	if targets.is_empty():
		var no_host_message: String = "Select your own completed Town Center or defensive tower."
		_world._emit_feedback(player_id, no_host_message, true)
		return _garrison_result(false, false, [], 0, 0, &"no_hosts", no_host_message)
	var states: Dictionary = _ensure_garrison_player_states(player_id)
	var should_activate: bool = false
	if force == 1:
		should_activate = true
	elif force == 0:
		should_activate = false
	else:
		var live_targets: Array[int] = []
		for host_id: int in targets:
			if _is_garrison_host_live(host_id, player_id):
				live_targets.append(host_id)
		should_activate = false
		for host_id: int in live_targets:
			var state: Dictionary = states.get(host_id, GarrisonAlarmRules.create_alarm_state()) as Dictionary
			if not bool(state.get("active", false)):
				should_activate = true
				break
		if live_targets.is_empty():
			should_activate = false
	var garrisoned_total: int = 0
	var released_total: int = 0
	if should_activate:
		for host_id: int in targets:
			if not _is_garrison_host_live(host_id, player_id):
				continue
			var current: Dictionary = states.get(host_id, GarrisonAlarmRules.create_alarm_state()) as Dictionary
			if bool(current.get("active", false)):
				continue
			states[host_id] = GarrisonAlarmRules.activate_alarm(current, _world._world_sim_time)
			_world.garrison_alarm_changed.emit(player_id, [host_id] as Array[int], true)
		_garrison_alarm_states[player_id] = states
		garrisoned_total = _fill_garrison_workers(player_id)
		_tick_garrison_alarm(0.0)
	else:
		for host_id: int in targets:
			var current: Dictionary = states.get(host_id, GarrisonAlarmRules.create_alarm_state()) as Dictionary
			if not bool(current.get("active", false)):
				continue
			var released_ids: Array[int] = _release_garrison_host(player_id, host_id, &"manual")
			released_total += released_ids.size()
			states[host_id] = GarrisonAlarmRules.release_alarm(current)
			_world.garrison_alarm_changed.emit(player_id, [host_id] as Array[int], false)
		_garrison_alarm_states[player_id] = states
	var active_hosts: Array[int] = _active_garrison_host_ids(player_id)
	var active_now: bool = not active_hosts.is_empty()
	var message: String = ""
	if should_activate:
		if garrisoned_total > 0:
			message = GarrisonAlarmRules.format_call_message(targets.size(), garrisoned_total, 0)
		else:
			message = "Garrison alarm active: no Workers inside the aura."
	else:
		message = "Garrison alarm dismissed: %d worker(s) released." % released_total
	_world._emit_feedback(player_id, message, false)
	return _garrison_result(true, active_now, active_hosts, garrisoned_total, released_total, &"", message)


## Side-effect-free gate: live match, active player, at least one own valid host.
func can_call_garrison(player_id: int, building_ids: Array[int] = []) -> bool:
	if not _world._is_match_live() or not _world.is_active_player(player_id) or _world._eliminated_players.has(player_id):
		return false
	return not _resolve_garrison_targets(player_id, building_ids).is_empty()


## Sorted own alive constructed host building entity ids.
func get_garrison_hosts(player_id: int) -> Array[int]:
	var hosts: Array[int] = []
	for building: BuildingEntity in _world.get_buildings(player_id):
		if _is_garrison_host_building(building, player_id):
			hosts.append(building.entity_id)
	hosts.sort()
	return hosts


## Effective aura cluster for [param building_entity_id] (empty-ish for invalid).
func get_garrison_effective_aura(building_entity_id: int) -> Dictionary:
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	if building == null or not _is_garrison_host_building(building, building.owner_player_id):
		return {
			"radius": 0.0, "effective_radius": 0.0, "anchor_radius": 0.0,
			"rings": [], "centers": [], "linked_tower_ids": [], "host_ids": [],
		}
	return GarrisonAlarmRules.resolve_aura_cluster(
		building, _world.get_buildings(building.owner_player_id)
	)


## Full alarm state for one host building (safe defaults for non-hosts).
func get_garrison_state(building_entity_id: int) -> Dictionary:
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	var workers: Array[int] = get_garrisoned_worker_ids(building_entity_id)
	var capacity: int = 0
	var building_id: StringName = &""
	var owner_id: int = 0
	if building != null and building.definition != null:
		building_id = building.definition.building_id
		owner_id = building.owner_player_id
		capacity = GarrisonCatalog.get_capacity(building_id)
	var state: Dictionary = {}
	if owner_id > 0:
		var states: Dictionary = _garrison_alarm_states.get(owner_id, {}) as Dictionary
		state = states.get(building_entity_id, {}) as Dictionary
	var active: bool = bool(state.get("active", false))
	var danger: bool = bool(state.get("danger", false))
	var calm_remaining: float = float(state.get("calm_remaining", 0.0)) if active else 0.0
	var linked: Array[int] = []
	var effective_radius: float = 0.0
	if capacity > 0:
		var cluster: Dictionary = get_garrison_effective_aura(building_entity_id)
		effective_radius = float(cluster.get("radius", 0.0))
		var raw_linked: Variant = cluster.get("linked_tower_ids", [])
		if raw_linked is Array:
			for raw_id: Variant in raw_linked as Array:
				linked.append(int(raw_id))
	return {
		"host": building_entity_id,
		"host_entity_id": building_entity_id,
		"building_id": building_id,
		"owner_player_id": owner_id,
		"active": active,
		"danger": danger,
		"calm_remaining": calm_remaining,
		"capacity": capacity,
		"worker_count": workers.size(),
		"workers": workers,
		"linked_tower_ids": linked,
		"effective_aura_radius": effective_radius,
		"danger_radius": GarrisonAlarmRules.get_danger_radius(effective_radius),
	}


## Sorted original entity ids of workers currently sheltered in the host.
func get_garrisoned_worker_ids(building_entity_id: int) -> Array[int]:
	var ids: Array[int] = []
	var raw: Variant = _garrison_workers.get(building_entity_id, [])
	if not (raw is Array):
		return ids
	for entry: Variant in raw as Array:
		if entry is Dictionary:
			var worker_id: int = int((entry as Dictionary).get("entity_id", 0))
			if worker_id > 0:
				ids.append(worker_id)
	ids.sort()
	return ids


## Host building entity id currently sheltering [param worker_id], or 0.
func get_worker_garrison_host(worker_id: int) -> int:
	return int(_garrison_worker_hosts.get(worker_id, 0))


func _garrison_result(
	ok: bool, active: bool, hosts: Array[int], garrisoned: int, released: int,
	reason: StringName, message: String
) -> Dictionary:
	return {
		"ok": ok, "active": active, "hosts": hosts, "garrisoned": garrisoned,
		"released": released, "reason": reason, "message": message,
	}


func _ensure_garrison_player_states(player_id: int) -> Dictionary:
	if not _garrison_alarm_states.has(player_id):
		_garrison_alarm_states[player_id] = {}
	return _garrison_alarm_states[player_id] as Dictionary


func _is_garrison_host_building(building: BuildingEntity, player_id: int) -> bool:
	if building == null or not is_instance_valid(building) or building.definition == null:
		return false
	if building.owner_player_id != player_id or not building.is_alive() or not building.is_constructed():
		return false
	return GarrisonCatalog.is_host(building.definition.building_id)


func _is_garrison_host_live(building_entity_id: int, player_id: int) -> bool:
	return _is_garrison_host_building(_world.get_building_by_id(building_entity_id), player_id)


func _resolve_garrison_targets(player_id: int, building_ids: Array[int]) -> Array[int]:
	var targets: Array[int] = []
	if building_ids.is_empty():
		return get_garrison_hosts(player_id)
	var seen: Dictionary = {}
	for raw_id: Variant in building_ids:
		var host_id: int = int(raw_id)
		if host_id <= 0 or seen.has(host_id):
			continue
		if not _is_garrison_host_live(host_id, player_id):
			continue
		seen[host_id] = true
		targets.append(host_id)
	targets.sort()
	return targets


func _active_garrison_host_ids(player_id: int) -> Array[int]:
	var result: Array[int] = []
	var states: Dictionary = _garrison_alarm_states.get(player_id, {}) as Dictionary
	for raw_host_id: Variant in states.keys():
		var host_id: int = int(raw_host_id)
		var state: Dictionary = states[raw_host_id] as Dictionary
		if not bool(state.get("active", false)):
			continue
		if _is_garrison_host_live(host_id, player_id):
			result.append(host_id)
	result.sort()
	return result


func _garrison_hostile_threats_for(player_id: int) -> Array:
	var threats: Array = []
	for unit: SkirmishUnitEntity in _world._unit_entities:
		if not is_instance_valid(unit) or not unit.is_alive():
			continue
		var unit_owner: int = unit.owner_player_id
		if unit_owner <= 0 or unit_owner == player_id or not _world.is_hostile(player_id, unit_owner):
			continue
		threats.append(unit)
	for building: BuildingEntity in _world._building_entities:
		if not is_instance_valid(building) or not building.is_alive():
			continue
		var building_owner: int = building.owner_player_id
		if building_owner <= 0 or building_owner == player_id or not _world.is_hostile(player_id, building_owner):
			continue
		threats.append(building)
	return threats


func _fill_garrison_workers(player_id: int) -> int:
	var active_ids: Array[int] = _active_garrison_host_ids(player_id)
	if active_ids.is_empty():
		return 0
	var host_entities: Array = []
	var occupied: Dictionary = {}
	for host_id: int in active_ids:
		var host: BuildingEntity = _world.get_building_by_id(host_id)
		if host == null:
			continue
		host_entities.append(host)
		var existing: Variant = _garrison_workers.get(host_id, [])
		occupied[host_id] = (existing as Array).size() if existing is Array else 0
	if host_entities.is_empty():
		return 0
	var buildings: Array = _world.get_buildings(player_id)
	var plan: Dictionary = GarrisonAlarmRules.plan_garrison_fill(
		host_entities, _world.get_units(player_id), buildings, occupied
	)
	var by_host: Dictionary = plan.get("by_host", {}) as Dictionary
	var total: int = 0
	var host_keys: Array[int] = []
	for raw_key: Variant in by_host.keys():
		host_keys.append(int(raw_key))
	host_keys.sort()
	for host_id: int in host_keys:
		var raw_ids: Variant = by_host.get(host_id, [])
		if not (raw_ids is Array):
			continue
		var added: Array[int] = []
		for raw_worker_id: Variant in raw_ids as Array:
			var worker: SkirmishUnitEntity = _world.get_unit_by_id(int(raw_worker_id))
			if worker == null or not worker.is_alive() or not worker.is_worker():
				continue
			if worker.owner_player_id != player_id or _garrison_worker_hosts.has(worker.entity_id):
				continue
			var snapshot: Dictionary = _capture_garrison_snapshot(worker)
			_remove_worker_for_garrison(worker)
			var stored: Array = _garrison_workers.get(host_id, []) as Array
			if not _garrison_workers.has(host_id):
				stored = []
			stored.append(snapshot)
			_garrison_workers[host_id] = stored
			_garrison_worker_hosts[int(snapshot["entity_id"])] = host_id
			added.append(int(snapshot["entity_id"]))
		if added.is_empty():
			continue
		total += added.size()
		_world.workers_garrisoned.emit(player_id, host_id, added)
	return total


func _capture_garrison_snapshot(worker: SkirmishUnitEntity) -> Dictionary:
	return {
		"entity_id": worker.entity_id,
		"unit_id": worker.definition.unit_id if worker.definition != null else &"",
		"health": worker.get_health(),
		"carried_kind": worker.get_carried_kind(),
		"carried_amount": worker.get_carried_amount(),
		"specialization_id": worker.get_specialization(),
		"task": worker.get_worker_task(),
		"task_target_id": worker.get_task_target_id(),
		"gather_phase": worker.get_gather_phase(),
		"dropoff_id": worker.get_dropoff_id(),
		"move_target": worker.get_move_target(),
		"position": worker.global_position,
	}


func _remove_worker_for_garrison(worker: SkirmishUnitEntity) -> void:
	_world._cancel_conversion_for_order(worker)
	_world._clear_auto_attack(worker.entity_id)
	_world._clear_attackers_of(worker.entity_id)
	_world._drop_carried_sheep(worker)
	_world._blocked_attack_time.erase(worker.entity_id)
	_world._wall_chain_queues.erase(worker.entity_id)
	if _world._conversion_service != null:
		_world._conversion_service.notify_unit_removed(worker.entity_id)
	_world._combat_resolver.remove_unit(worker.entity_id)
	worker.set_selected(false)
	_world._unregister_entity(worker.entity_id, worker)
	_world.entity_removed.emit(worker.entity_id)
	_world._emit_population_changed(worker.owner_player_id)
	worker.queue_free()


func _release_garrison_host(player_id: int, host_id: int, reason: StringName) -> Array[int]:
	var raw: Variant = _garrison_workers.get(host_id, [])
	var snapshots: Array = raw as Array if raw is Array else []
	var released_ids: Array[int] = []
	for entry: Variant in snapshots:
		if not (entry is Dictionary):
			continue
		var worker_id: int = int((entry as Dictionary).get("entity_id", 0))
		if worker_id > 0:
			released_ids.append(worker_id)
		_garrison_worker_hosts.erase(worker_id)
	released_ids.sort()
	_garrison_workers.erase(host_id)
	var host: BuildingEntity = _world.get_building_by_id(host_id)
	var is_live_release: bool = reason == &"manual" or reason == &"calm"
	if is_live_release and host != null and host.is_alive() and is_instance_valid(host):
		for entry: Variant in snapshots:
			if not (entry is Dictionary):
				continue
			var snapshot: Dictionary = entry as Dictionary
			var spawn_pos: Vector3 = _world._find_spawn_position(host)
			if not _restore_garrisoned_worker(player_id, snapshot, spawn_pos):
				continue
	if not released_ids.is_empty():
		_world.workers_released.emit(player_id, host_id, released_ids, reason)
	return released_ids


func _restore_garrisoned_worker(
	player_id: int, snapshot: Dictionary, spawn_position: Vector3
) -> SkirmishUnitEntity:
	var unit_id: StringName = snapshot.get("unit_id", &"") as StringName
	var definition: UnitDefinition = _world.get_unit_definition(unit_id)
	if definition == null:
		return null
	var spawned: SkirmishUnitEntity = _world._spawn_unit(player_id, unit_id, spawn_position)
	if spawned == null:
		return null
	var saved_health: float = float(snapshot.get("health", spawned.get_health()))
	if is_finite(saved_health) and saved_health > 0.0 and saved_health < spawned.get_max_health():
		spawned.get_state().apply_damage(spawned.get_max_health() - saved_health)
	var saved_kind: StringName = snapshot.get("carried_kind", &"") as StringName
	var saved_amount: int = int(snapshot.get("carried_amount", 0))
	if saved_amount > 0 and not String(saved_kind).is_empty():
		spawned.set_carried(saved_kind, saved_amount)
	var spec_id: StringName = snapshot.get("specialization_id", &"") as StringName
	if spec_id != &"":
		var spec_def: WorkerSpecializationDefinition = _world.get_worker_specialization_definition(spec_id)
		if spec_def != null:
			spawned.apply_specialization(spec_def)
			_world._invalidate_passive_income()
	_resume_garrison_worker_task(spawned, snapshot)
	_world._emit_population_changed(player_id)
	return spawned


func _resume_garrison_worker_task(worker: SkirmishUnitEntity, snapshot: Dictionary) -> void:
	var task: StringName = snapshot.get("task", SkirmishUnitEntity.TASK_IDLE) as StringName
	var target_id: int = int(snapshot.get("task_target_id", 0))
	match task:
		SkirmishUnitEntity.TASK_GATHER:
			var node: ResourceNodeEntity = _world.get_resource_node_by_id(target_id)
			if node != null and node.is_alive():
				worker.order_gather(target_id)
				if (snapshot.get("gather_phase", &"") as StringName) == SkirmishUnitEntity.PHASE_HARVEST:
					worker.set_gather_phase(SkirmishUnitEntity.PHASE_HARVEST)
			else:
				worker.order_stop()
		SkirmishUnitEntity.TASK_DELIVER:
			var deliver_node: ResourceNodeEntity = _world.get_resource_node_by_id(target_id)
			var dropoff: BuildingEntity = _world.get_building_by_id(int(snapshot.get("dropoff_id", 0)))
			if (deliver_node != null and deliver_node.is_alive() and dropoff != null
					and dropoff.is_alive() and dropoff.is_constructed()):
				worker.order_deliver(target_id, dropoff.entity_id)
			else:
				worker.order_stop()
		SkirmishUnitEntity.TASK_BUILD:
			var site: BuildingEntity = _world.get_building_by_id(target_id)
			if site != null and site.is_alive() and not site.is_constructed():
				worker.order_build(target_id)
			else:
				worker.order_stop()
		SkirmishUnitEntity.TASK_CARRY:
			var sheep: ResourceNodeEntity = _world.get_resource_node_by_id(target_id)
			if sheep != null and sheep.is_alive() and not sheep.is_carried():
				worker.order_carry_sheep(target_id)
			else:
				worker.order_stop()
		SkirmishUnitEntity.TASK_ATTACK:
			var target: Node3D = _world.get_entity_by_id(target_id)
			if target is SkirmishUnitEntity:
				var target_unit: SkirmishUnitEntity = target as SkirmishUnitEntity
				if target_unit.is_alive() and _world.is_hostile(worker.owner_player_id, target_unit.owner_player_id):
					worker.order_attack(target_id)
				else:
					worker.order_stop()
			else:
				worker.order_stop()
		SkirmishUnitEntity.TASK_MOVE:
			var destination: Variant = snapshot.get("move_target", Vector3.INF)
			if destination is Vector3 and (destination as Vector3).is_finite() and _world.get_bounds().has_point(
				Vector2((destination as Vector3).x, (destination as Vector3).z)
			):
				worker.order_move(_world._clamp_to_bounds(destination as Vector3, SkirmishWorld.MOVE_BOUNDS_INSET))
			else:
				worker.order_stop()
		_:
			worker.order_stop()


func _note_garrison_host_damage(building_entity_id: int, now_seconds: float) -> void:
	var building: BuildingEntity = _world.get_building_by_id(building_entity_id)
	if building == null or not _is_garrison_host_building(building, building.owner_player_id):
		return
	var player_id: int = building.owner_player_id
	var states: Dictionary = _ensure_garrison_player_states(player_id)
	var state: Dictionary = states.get(building_entity_id, GarrisonAlarmRules.create_alarm_state()) as Dictionary
	states[building_entity_id] = GarrisonAlarmRules.note_host_damage(state, now_seconds)
	_garrison_alarm_states[player_id] = states


func _tick_garrison_alarm(delta: float) -> void:
	var now_seconds: float = _world._world_sim_time
	for player_id: int in _world._active_player_ids:
		var states: Dictionary = _garrison_alarm_states.get(player_id, {}) as Dictionary
		if states.is_empty():
			continue
		var buildings: Array = _world.get_buildings(player_id)
		var threats: Array = []
		var threats_built: bool = false
		var host_keys: Array[int] = []
		for raw_host_id: Variant in states.keys():
			host_keys.append(int(raw_host_id))
		host_keys.sort()
		for host_id: int in host_keys:
			var state: Dictionary = states[host_id] as Dictionary
			if not bool(state.get("active", false)):
				continue
			var host: BuildingEntity = _world.get_building_by_id(host_id)
			if host == null or not _is_garrison_host_building(host, player_id):
				_on_garrison_host_destroyed(host_id)
				continue
			if not threats_built:
				threats = _garrison_hostile_threats_for(player_id)
				threats_built = true
			var was_danger: bool = bool(state.get("danger", false))
			var threatened: bool = GarrisonAlarmRules.host_is_threatened(
				host, buildings, threats, now_seconds, float(state.get("last_damage_time", -1.0))
			)
			var step: Dictionary = GarrisonAlarmRules.step_alarm(state, delta, threatened)
			var next_state: Dictionary = step.get("state", state) as Dictionary
			states[host_id] = next_state
			if bool(next_state.get("danger", false)) != was_danger and bool(next_state.get("active", false)):
				_world.garrison_alarm_changed.emit(player_id, [host_id] as Array[int], true)
			if bool(step.get("auto_released", false)):
				var released_ids: Array[int] = _release_garrison_host(player_id, host_id, &"calm")
				states[host_id] = GarrisonAlarmRules.release_alarm(next_state)
				_world.garrison_alarm_changed.emit(player_id, [host_id] as Array[int], false)
				if not released_ids.is_empty():
					_world._emit_feedback(
						player_id,
						"Danger passed: %d worker(s) released from the %s." % [
							released_ids.size(), host.get_display_name(),
						],
						false
					)
		_garrison_alarm_states[player_id] = states


func _on_garrison_host_destroyed(host_id: int) -> void:
	var affected_player: int = 0
	for player_id: int in _world._active_player_ids:
		var states: Dictionary = _garrison_alarm_states.get(player_id, {}) as Dictionary
		if not states.has(host_id):
			continue
		states.erase(host_id)
		_garrison_alarm_states[player_id] = states
		if affected_player == 0:
			affected_player = player_id
	if affected_player > 0:
		# Policy: garrisoned workers are lost with the host building (no respawn).
		_release_garrison_host(affected_player, host_id, &"host_destroyed")
		_world.garrison_alarm_changed.emit(affected_player, [host_id] as Array[int], false)


func _clear_garrisons_for_player(player_id: int, reason: StringName) -> void:
	var states: Dictionary = _garrison_alarm_states.get(player_id, {}) as Dictionary
	var host_ids: Array[int] = []
	for raw_host_id: Variant in states.keys():
		host_ids.append(int(raw_host_id))
	for raw_host_id: Variant in _garrison_workers.keys():
		var host_id: int = int(raw_host_id)
		if not host_ids.has(host_id):
			host_ids.append(host_id)
	host_ids.sort()
	for host_id: int in host_ids:
		_release_garrison_host(player_id, host_id, reason)
	_garrison_alarm_states.erase(player_id)


func _clear_all_garrisons(reason: StringName) -> void:
	for player_id: int in _world._active_player_ids:
		_clear_garrisons_for_player(player_id, reason)
	_garrison_alarm_states.clear()
	_garrison_workers.clear()
	_garrison_worker_hosts.clear()
