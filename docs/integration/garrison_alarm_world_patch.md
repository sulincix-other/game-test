# Garrison Alarm — World / HUD / Input / Network Integration Patch Snippets

Prepared by the GARRISON-ALARM subagent while ECONOMY-CONDITIONS owned those
files, and **applied in the lead follow-up** after ECONOMY-CONDITIONS `133b6b1`
(world, HUD, match, input controller, network codec/executor/intents/input/HUD
glue, inspect/help). This document is kept as the reviewed patch reference;
applied-code deltas from the snippets: typed `Array[int]` signal emissions in
world/HUD, `GarrisonAlarmInput` helper file for input controller 1000-line
budget, `_on_world_garrison_alarm_changed` match handler, executor typed-array
conversion, and helper capacity fallback in HUD. Remaining optional items:
BuildingDefinition override fields (BUILDING-TIERS), AI auto-alarm,
emergency-eject release alternative, future host aura gating.

Original preparation note: nothing in those files was edited in the first
slice; snippets below are historical reference.
Owned code already in tree: `scripts/domain/defense/garrison_catalog.gd`,
`scripts/domain/defense/garrison_alarm_rules.gd`,
`scripts/presentation/skirmish/garrison_aura_visual_layer.gd`,
`project.godot` action `garrison_alarm` (G), `key_binding_service.gd` (41
actions), tests listed in `docs/integration/garrison_alarm.md`.

Rule: server authority — clients only send `request_garrison_alarm`; world owns
aura cluster, eligibility, capacity, timer, release positions and outcomes.
Keep `skirmish_world.gd` additions as one compact contiguous helper block.

---

## 1. `scripts/application/services/skirmish_world.gd`

### 1.1 Signals (after `signal building_completed(building: BuildingEntity)`)

```gdscript
signal garrison_alarm_changed(player_id: int, host_ids: Array[int], active: bool)
signal workers_garrisoned(player_id: int, host_entity_id: int, worker_ids: Array[int])
signal workers_released(player_id: int, host_entity_id: int, worker_ids: Array[int], reason: StringName)
```

### 1.2 State variables (near `var _ship_passengers: Dictionary = {}`)

```gdscript
## Garrison alarm (city raid): player_id -> { host_entity_id -> alarm state }.
var _garrison_alarm_states: Dictionary = {}
## host_entity_id -> Array[Dictionary] saved worker snapshots (off battlefield).
var _garrison_workers: Dictionary = {}
## worker_entity_id (original id) -> host_entity_id.
var _garrison_worker_hosts: Dictionary = {}
```

Reset in `configure()` and `start_match()` next to `_ship_passengers.clear()`:

```gdscript
	_garrison_alarm_states.clear()
	_garrison_workers.clear()
	_garrison_worker_hosts.clear()
```

### 1.3 `advance(delta)` hook (after `_tick_units(delta)`)

```gdscript
	_tick_garrison_alarm(delta)
```

### 1.4 Hostile damage memory hook in `_apply_damage_to_entity`

After `var still_alive: bool = state.is_alive()` / `hostile_hit` is computed,
just after `_emit_combat_hit(...)` (or next to `_update_wall_breach_state`):

```gdscript
	if hostile_hit and target_kind == &"building" and still_alive:
		_note_garrison_host_damage(target_id, _world_sim_time)
```

### 1.5 `_on_building_died(building)` hook

After `_production_service.clear(building.entity_id)`:

```gdscript
	_on_garrison_host_destroyed(building.entity_id)
```

### 1.6 Elimination and match-end hooks

In `_refresh_eliminations_and_victory()` right after
`_eliminated_players[player_id] = true`:

```gdscript
		_clear_garrisons_for_player(player_id, &"owner_eliminated")
```

In `_end_match(...)` right before `_drop_all_carried_sheep()`:

```gdscript
	_clear_all_garrisons(&"match_ended")
```

### 1.7 Core garrison helpers (append as one block near other request APIs)

```gdscript
# --- Garrison alarm (city raid: call workers into TC / defensive towers) ----

## Toggles or forces the garrison alarm for [param player_id].
## building_ids empty -> all own valid hosts; otherwise only own alive created
## host buildings among ids. force: -1 toggle, 0 release, 1 activate.
## Returns {ok, active, hosts, garrisoned, released, reason, message}.
func request_garrison_alarm(
	player_id: int, building_ids: Array[int] = [], force: int = -1
) -> Dictionary:
	if not _is_match_live():
		_emit_feedback(player_id, "The match is over.", true)
		return _garrison_result(false, false, [], 0, 0, &"match_over", "The match is over.")
	if not is_active_player(player_id) or _eliminated_players.has(player_id):
		_emit_feedback(player_id, "Only an active match player can call the garrison alarm.", true)
		return _garrison_result(false, false, [], 0, 0, &"invalid_player", "Only an active match player can call the garrison alarm.")
	var targets: Array[int] = _resolve_garrison_targets(player_id, building_ids)
	if targets.is_empty():
		var no_host_message: String = "Select your own completed Town Center or defensive tower."
		_emit_feedback(player_id, no_host_message, true)
		return _garrison_result(false, false, [], 0, 0, &"no_hosts", no_host_message)
	var states: Dictionary = _ensure_garrison_player_states(player_id)
	var should_activate: bool = false
	if force == 1:
		should_activate = true
	elif force == 0:
		should_activate = false
	else:
		# Toggle: every live target already active -> release; otherwise activate.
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
			states[host_id] = GarrisonAlarmRules.activate_alarm(current, _world_sim_time)
			garrison_alarm_changed.emit(player_id, [host_id], true)
		_garrison_alarm_states[player_id] = states
		garrisoned_total = _fill_garrison_workers(player_id)
		_tick_garrison_alarm(0.0)
	else:
		var released_hosts: Array[int] = []
		for host_id: int in targets:
			var current: Dictionary = states.get(host_id, GarrisonAlarmRules.create_alarm_state()) as Dictionary
			if not bool(current.get("active", false)):
				continue
			var released_ids: Array[int] = _release_garrison_host(player_id, host_id, &"manual")
			released_total += released_ids.size()
			released_hosts.append(host_id)
			states[host_id] = GarrisonAlarmRules.release_alarm(states.get(host_id, current) as Dictionary)
			garrison_alarm_changed.emit(player_id, [host_id], false)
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
	_emit_feedback(player_id, message, false)
	return _garrison_result(true, active_now, active_hosts, garrisoned_total, released_total, &"", message)


## Side-effect-free gate: live match, active player, at least one own valid host.
func can_call_garrison(player_id: int, building_ids: Array[int] = []) -> bool:
	if not _is_match_live() or not is_active_player(player_id) or _eliminated_players.has(player_id):
		return false
	return not _resolve_garrison_targets(player_id, building_ids).is_empty()


## Sorted own alive constructed host building entity ids.
func get_garrison_hosts(player_id: int) -> Array[int]:
	var hosts: Array[int] = []
	for building: BuildingEntity in get_buildings(player_id):
		if _is_garrison_host_building(building, player_id):
			hosts.append(building.entity_id)
	hosts.sort()
	return hosts


## Effective aura cluster for [param building_entity_id] (empty-ish for invalid).
func get_garrison_effective_aura(building_entity_id: int) -> Dictionary:
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	if building == null or not _is_garrison_host_building(building, building.owner_player_id):
		return {
			"radius": 0.0, "effective_radius": 0.0, "anchor_radius": 0.0,
			"rings": [], "centers": [], "linked_tower_ids": [], "host_ids": [],
		}
	return GarrisonAlarmRules.resolve_aura_cluster(
		building, get_buildings(building.owner_player_id)
	)


## Full alarm state for one host building (safe defaults for non-hosts).
func get_garrison_state(building_entity_id: int) -> Dictionary:
	var building: BuildingEntity = get_building_by_id(building_entity_id)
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
	return _is_garrison_host_building(get_building_by_id(building_entity_id), player_id)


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
	for entity: Node3D in _entities.values():
		if entity == null or not is_instance_valid(entity):
			continue
		if not (entity is SkirmishUnitEntity or entity is BuildingEntity):
			continue
		var owner_id: int = int(entity.get("owner_player_id"))
		if owner_id <= 0 or owner_id == player_id:
			continue
		if not is_hostile(player_id, owner_id):
			continue
		if not bool(entity.call("is_alive")):
			continue
		threats.append(entity)
	return threats


func _fill_garrison_workers(player_id: int) -> int:
	var active_ids: Array[int] = _active_garrison_host_ids(player_id)
	if active_ids.is_empty():
		return 0
	var host_entities: Array = []
	var occupied: Dictionary = {}
	for host_id: int in active_ids:
		var host: BuildingEntity = get_building_by_id(host_id)
		if host == null:
			continue
		host_entities.append(host)
		var existing: Variant = _garrison_workers.get(host_id, [])
		occupied[host_id] = (existing as Array).size() if existing is Array else 0
	if host_entities.is_empty():
		return 0
	var buildings: Array = get_buildings(player_id)
	var plan: Dictionary = GarrisonAlarmRules.plan_garrison_fill(
		host_entities, get_units(player_id), buildings, occupied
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
			var worker: SkirmishUnitEntity = get_unit_by_id(int(raw_worker_id))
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
		workers_garrisoned.emit(player_id, host_id, added)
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
	_cancel_conversion_for_order(worker)
	_clear_auto_attack(worker.entity_id)
	_clear_attackers_of(worker.entity_id)
	_drop_carried_sheep(worker)
	_blocked_attack_time.erase(worker.entity_id)
	_wall_chain_queues.erase(worker.entity_id)
	if _conversion_service != null:
		_conversion_service.notify_unit_removed(worker.entity_id)
	_combat_resolver.remove_unit(worker.entity_id)
	worker.set_selected(false)
	_entities.erase(worker.entity_id)
	entity_removed.emit(worker.entity_id)
	_emit_population_changed(worker.owner_player_id)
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
	var host: BuildingEntity = get_building_by_id(host_id)
	var is_live_release: bool = reason == &"manual" or reason == &"calm"
	if is_live_release and host != null and host.is_alive() and is_instance_valid(host):
		for entry: Variant in snapshots:
			if not (entry is Dictionary):
				continue
			var snapshot: Dictionary = entry as Dictionary
			var spawn_pos: Vector3 = _find_spawn_position(host)
			if not _restore_garrisoned_worker(player_id, snapshot, spawn_pos):
				continue
	if not released_ids.is_empty():
		workers_released.emit(player_id, host_id, released_ids, reason)
	return released_ids


func _restore_garrisoned_worker(
	player_id: int, snapshot: Dictionary, spawn_position: Vector3
) -> SkirmishUnitEntity:
	var unit_id: StringName = snapshot.get("unit_id", &"") as StringName
	var definition: UnitDefinition = get_unit_definition(unit_id)
	if definition == null:
		return null
	var spawned: SkirmishUnitEntity = _spawn_unit(player_id, unit_id, spawn_position)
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
		var spec_def: WorkerSpecializationDefinition = get_worker_specialization_definition(spec_id)
		if spec_def != null:
			spawned.apply_specialization(spec_def)
	_resume_garrison_worker_task(spawned, snapshot)
	_emit_population_changed(player_id)
	return spawned


func _resume_garrison_worker_task(worker: SkirmishUnitEntity, snapshot: Dictionary) -> void:
	var task: StringName = snapshot.get("task", SkirmishUnitEntity.TASK_IDLE) as StringName
	var target_id: int = int(snapshot.get("task_target_id", 0))
	match task:
		SkirmishUnitEntity.TASK_GATHER:
			var node: ResourceNodeEntity = get_resource_node_by_id(target_id)
			if node != null and node.is_alive():
				worker.order_gather(target_id)
				if (snapshot.get("gather_phase", &"") as StringName) == SkirmishUnitEntity.PHASE_HARVEST:
					worker.set_gather_phase(SkirmishUnitEntity.PHASE_HARVEST)
			else:
				worker.order_stop()
		SkirmishUnitEntity.TASK_DELIVER:
			var deliver_node: ResourceNodeEntity = get_resource_node_by_id(target_id)
			var dropoff: BuildingEntity = get_building_by_id(int(snapshot.get("dropoff_id", 0)))
			if (deliver_node != null and deliver_node.is_alive() and dropoff != null
					and dropoff.is_alive() and dropoff.is_constructed()):
				worker.order_deliver(target_id, dropoff.entity_id)
			else:
				worker.order_stop()
		SkirmishUnitEntity.TASK_BUILD:
			var site: BuildingEntity = get_building_by_id(target_id)
			if site != null and site.is_alive() and not site.is_constructed():
				worker.order_build(target_id)
			else:
				worker.order_stop()
		SkirmishUnitEntity.TASK_CARRY:
			var sheep: ResourceNodeEntity = get_resource_node_by_id(target_id)
			if sheep != null and sheep.is_alive() and not sheep.is_carried():
				worker.order_carry_sheep(target_id)
			else:
				worker.order_stop()
		SkirmishUnitEntity.TASK_ATTACK:
			var target: Node3D = get_entity_by_id(target_id)
			if target is SkirmishUnitEntity:
				var target_unit: SkirmishUnitEntity = target as SkirmishUnitEntity
				if target_unit.is_alive() and is_hostile(worker.owner_player_id, target_unit.owner_player_id):
					worker.order_attack(target_id)
				else:
					worker.order_stop()
			else:
				worker.order_stop()
		SkirmishUnitEntity.TASK_MOVE:
			var destination: Variant = snapshot.get("move_target", Vector3.INF)
			if destination is Vector3 and (destination as Vector3).is_finite() and get_bounds().has_point(
				Vector2((destination as Vector3).x, (destination as Vector3).z)
			):
				worker.order_move(_clamp_to_bounds(destination as Vector3, MOVE_BOUNDS_INSET))
			else:
				worker.order_stop()
		_:
			worker.order_stop()


func _note_garrison_host_damage(building_entity_id: int, now_seconds: float) -> void:
	var building: BuildingEntity = get_building_by_id(building_entity_id)
	if building == null or not _is_garrison_host_building(building, building.owner_player_id):
		return
	var player_id: int = building.owner_player_id
	var states: Dictionary = _ensure_garrison_player_states(player_id)
	var state: Dictionary = states.get(building_entity_id, GarrisonAlarmRules.create_alarm_state()) as Dictionary
	states[building_entity_id] = GarrisonAlarmRules.note_host_damage(state, now_seconds)
	_garrison_alarm_states[player_id] = states


func _tick_garrison_alarm(delta: float) -> void:
	var now_seconds: float = _world_sim_time
	for player_id: int in _active_player_ids:
		var states: Dictionary = _garrison_alarm_states.get(player_id, {}) as Dictionary
		if states.is_empty():
			continue
		var buildings: Array = get_buildings(player_id)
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
			var host: BuildingEntity = get_building_by_id(host_id)
			if host == null or not _is_garrison_host_building(host, player_id):
				_on_garrison_host_destroyed(host_id)
				continue
			if not threats_built:
				threats = _garrison_hostile_threats_for(player_id)
				threats_built = true
			var was_danger: bool = bool(state.get("danger", false))
			var was_active: bool = bool(state.get("active", false))
			var threatened: bool = GarrisonAlarmRules.host_is_threatened(
				host, buildings, threats, now_seconds, float(state.get("last_damage_time", -1.0))
			)
			var step: Dictionary = GarrisonAlarmRules.step_alarm(state, delta, threatened)
			var next_state: Dictionary = step.get("state", state) as Dictionary
			states[host_id] = next_state
			if bool(next_state.get("danger", false)) != was_danger and bool(next_state.get("active", false)):
				garrison_alarm_changed.emit(player_id, [host_id], true)
			if bool(step.get("auto_released", false)):
				var released_ids: Array[int] = _release_garrison_host(player_id, host_id, &"calm")
				states[host_id] = GarrisonAlarmRules.release_alarm(next_state)
				garrison_alarm_changed.emit(player_id, [host_id], false)
				if not released_ids.is_empty() and was_active:
					_emit_feedback(
						player_id,
						"Danger passed: %d worker(s) released from the %s." % [
							released_ids.size(), host.get_display_name(),
						],
						false
					)
		_garrison_alarm_states[player_id] = states


func _on_garrison_host_destroyed(host_id: int) -> void:
	var affected_player: int = 0
	var had_workers: bool = false
	for player_id: int in _active_player_ids:
		var states: Dictionary = _garrison_alarm_states.get(player_id, {}) as Dictionary
		if not states.has(host_id):
			continue
		var state: Dictionary = states[host_id] as Dictionary
		if affected_player == 0:
			affected_player = player_id
		states.erase(host_id)
		_garrison_alarm_states[player_id] = states
	var raw: Variant = _garrison_workers.get(host_id, [])
	if raw is Array and not (raw as Array).is_empty():
		had_workers = true
	if affected_player > 0:
		# Policy: garrisoned workers are lost with the host building (no respawn).
		_release_garrison_host(affected_player, host_id, &"host_destroyed")
		if had_workers:
			garrison_alarm_changed.emit(affected_player, [host_id], false)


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
	for player_id: int in _active_player_ids:
		_clear_garrisons_for_player(player_id, reason)
	_garrison_alarm_states.clear()
	_garrison_workers.clear()
	_garrison_worker_hosts.clear()
```

Notes for the implementer:
- `_find_spawn_position(host)` already returns a deterministic free spot around
  the host footprint (avoids units/resources/buildings/water/blockers); called
  per worker it naturally spreads releases across the ring. If it ever returns
  an unusable spot, `_spawn_unit` still runs `_resolve_unit_spawn_position`.
- Worker entity ids are reassigned on respawn (same pattern as
  `request_ship_landing`); saved `unit_id` (definition id), health, cargo,
  specialization, task and target are restored. Signals/tests use the original
  ids from the snapshots (`get_garrisoned_worker_ids` before release).
- Host upgrade in place keeps entity id; state/keys stay valid and catalogue
  values follow the new definition id automatically.
- Optional improvement (not required): call `_fill_garrison_workers(player_id)`
  at the end of `_tick_production` when the player has active alarm hosts so
  freshly trained workers inside an aura are sheltered without another press.

---

## 2. Network command action (29th action)

### 2.1 `scripts/networking/skirmish/skirmish_command_codec.gd`

Add to `ACTION_FIELDS`:

```gdscript
	&"garrison_alarm": [],
```

Add to `ACTION_OPTIONAL`:

```gdscript
	&"garrison_alarm": ["building_ids", "force"],
```

Add a `_fill_fields` branch (before `return false`):

```gdscript
		&"garrison_alarm":
			return _fill_garrison_alarm(fields, out)
```

Add helpers:

```gdscript
static func _fill_garrison_alarm(fields: Dictionary, out: Dictionary) -> bool:
	var ids: Array[int] = []
	if fields.has("building_ids"):
		var raw: Variant = fields["building_ids"]
		if not (raw is Array):
			return false
		var source: Array = raw as Array
		if source.size() > MAX_ENTITY_IDS:
			return false
		for item: Variant in source:
			var entity_id: int = _int_in_range(item, 1, MAX_ID)
			if entity_id <= 0:
				return false
			ids.append(entity_id)
	out["building_ids"] = ids
	var force: int = -1
	if fields.has("force"):
		if typeof(fields["force"]) != TYPE_INT:
			return false
		force = int(fields["force"])
		if force < -1 or force > 1:
			return false
	out["force"] = force
	return true
```

(Empty/missing `building_ids` = toggle all own valid hosts server-side; array
bounded to 64 ids; no forged owner/outcome fields accepted.)

### 2.2 `scripts/networking/skirmish/skirmish_command_executor.gd`

Add to `execute()` match:

```gdscript
		&"garrison_alarm":
			var garrison: Dictionary = world.request_garrison_alarm(
				slot, params.get("building_ids", [] as Array[int]) as Array[int],
				int(params.get("force", -1))
			)
			return bool(garrison.get("ok", false))
```

Rate limiting: the existing per-sender `CommandRateLimiter` applies to all
actions including `garrison_alarm`; no extra window needed (toggle is cheap and
idempotent per target list). World ownership/validity is final.

Optional AI snippet (not required): in `skirmish_ai_controller.gd`, when an AI
host is threatened (`GarrisonAlarmRules.host_is_threatened`), call
`world.request_garrison_alarm(ai_player_id, [host_id], 1)` at most once every
2.0 s; release with `force = 0` when calm. AI does not need it for the feature
to work.

---

## 3. Input controller (`scripts/presentation/skirmish/skirmish_input_controller.gd`)

In `_unhandled_input` right after the `stop` branch (before
`_handle_selection_hotkey`):

```gdscript
	if event.is_action_pressed("garrison_alarm"):
		if handle_garrison_alarm():
			_consume_event()
		return
```

Add public method (near `handle_stop`):

```gdscript
## G / garrison_alarm: selected own valid host buildings toggle an alarm; with
## no selected host, toggles all own Town Centers / defensive towers.
func handle_garrison_alarm() -> bool:
	if not _commands_enabled or _world == null or not is_instance_valid(_world):
		return false
	if not _world.has_method("request_garrison_alarm"):
		feedback.emit("Garrison alarm is unavailable.", true)
		return false
	var host_ids: Array[int] = []
	if _selection != null:
		for entity: Variant in _selection.get_owned_buildings(_local_player_id):
			if not (entity is Object) or not is_instance_valid(entity):
				continue
			if not entity.has_method("get_definition") or not entity.has_method("is_constructed"):
				continue
			if not bool(entity.call("is_alive")) or not bool(entity.call("is_constructed")):
				continue
			var definition: Variant = entity.call("get_definition")
			if definition == null:
				continue
			var building_id: StringName = StringName(str(definition.get("building_id")))
			if not GarrisonCatalog.is_host(building_id):
				continue
			var entity_id: int = int(entity.get("entity_id"))
			if entity_id > 0 and not host_ids.has(entity_id):
				host_ids.append(entity_id)
	host_ids.sort()
	var raw: Variant = _world.call("request_garrison_alarm", _local_player_id, host_ids, -1)
	if not (raw is Dictionary):
		return false
	var result: Dictionary = raw as Dictionary
	var message: String = String(result.get("message", ""))
	if not message.is_empty():
		feedback.emit(message, not bool(result.get("ok", false)))
	return bool(result.get("ok", false))
```

Input gating: `_unhandled_input` already returns when commands are disabled or
`TextFocusGuard.is_text_input_focused(get_viewport())` (chat/help/inspect
search), and HUD Controls consume mouse input; pause/help overlays consume
input before unhandled. No extra gate needed; verify existing gates in the
post-ECONOMY file and keep the branch below them.

Network client input: `scripts/presentation/match/network_match_intents.gd`
should expose an optional helper mirroring the same selection filter and
sending `{action: &"garrison_alarm", building_ids: host_ids, force: -1}` via
the existing client endpoint; `skirmish_command_codec.sanitize` validates it.
Until that wiring lands, network matches show a disabled/unavailable toast for
G and the HUD tile (document limitation).

---

## 4. HUD (`scripts/presentation/skirmish/skirmish_hud.gd`) — "Garrison" tab tile

Add signal near `signal hero_recall_requested()`:

```gdscript
signal garrison_alarm_requested(building_ids: Array[int])
```

In `_building_tabs(info)` after the Hero tab block:

```gdscript
	var host_building_id: StringName = StringName(str(info.get("building_id", &"")))
	if GarrisonCatalog.is_host(host_building_id) and int(info.get("entity_id", 0)) > 0:
		tabs.append(_make_tab(&"garrison", &"action.hud", "Garrison"))
```

In `_fill_building_view(view)` before the final `return _fill_building_card`:

```gdscript
	if tab == &"garrison":
		return _fill_garrison_tab(view, info)
```

Add tab view + tile handler + glue:

```gdscript
func _garrison_state_for_host(entity_id: int) -> Dictionary:
	var raw: Variant = _world_call(&"get_garrison_state", [entity_id])
	if raw is Dictionary and not (raw as Dictionary).is_empty():
		return raw as Dictionary
	return {
		"host": entity_id, "host_entity_id": entity_id, "active": false,
		"danger": false, "calm_remaining": 0.0, "capacity": 0,
		"worker_count": 0, "workers": [],
	}


func _fill_garrison_tab(view: Dictionary, info: Dictionary) -> Dictionary:
	var entity_id: int = int(info.get("entity_id", 0))
	var state: Dictionary = _garrison_state_for_host(entity_id)
	var tile_id: String = GarrisonAlarmRules.get_tile_id()
	var label: String = GarrisonAlarmRules.format_tile_label(state)
	var hotkey: String = KeyBindingService.get_primary_key_label(&"garrison_alarm")
	var tooltip: String = GarrisonAlarmRules.format_tooltip(state, hotkey)
	var tiles: Array[Dictionary] = [{
		"id": tile_id, "action": &"garrison_alarm", "icon_key": &"action.hud",
		"name": label, "meta": {"host_entity_id": entity_id},
		"cost": {}, "state": "normal", "dim": false, "disabled": false,
		"tooltip": tooltip, "state_text": GarrisonAlarmRules.format_hud_status(state),
		"hint": "",
	}]
	view["mode"] = "grid"
	view["tiles"] = tiles
	view["list_key"] = "%s|garrison|%d|%s|%d" % [
		str(view.get("context_key", "")), entity_id, label, int(state.get("worker_count", 0)),
	]
	view["detail"] = {
		"title": "Garrison", "cost": {},
		"state": GarrisonAlarmRules.format_hud_status(state),
		"hint": "Shelters own Workers inside the effective aura (linked tower auras included).",
	}
	view["status"] = {
		"icon_key": &"action.hud", "progress": -1.0,
		"text": GarrisonAlarmRules.format_hud_status(state), "tooltip": tooltip,
	}
	return view
```

In `_on_menu_tile_pressed(action, tile_id)` match add:

```gdscript
		&"garrison_alarm":
			var tile: Dictionary = get_tile_data(tile_id)
			var meta: Dictionary = tile.get("meta", {}) as Dictionary
			var host_id: int = int(meta.get("host_entity_id", 0))
			garrison_alarm_requested.emit([host_id] if host_id > 0 else ([] as Array[int]))
```

HUD convenience getters/tests (optional but recommended):

```gdscript
func press_garrison_alarm_tile(host_entity_id: int = 0) -> bool:
	var button: Button = _command_menu.get_tile_button(GarrisonAlarmRules.get_tile_id())
	if button == null or button.disabled:
		return false
	button.pressed.emit()
	return true

func get_garrison_tile_label() -> String:
	var button: Button = _command_menu.get_tile_button(GarrisonAlarmRules.get_tile_id())
	if button == null:
		return ""
	var tile: Dictionary = get_tile_data(GarrisonAlarmRules.get_tile_id())
	return String(tile.get("name", "")) if not tile.is_empty() else button.text
```

In `skirmish_match.gd` wiring (where `hero_recall_requested` is connected):

```gdscript
	_hud.garrison_alarm_requested.connect(_on_garrison_alarm_requested)
```

```gdscript
func _on_garrison_alarm_requested(building_ids: Array[int]) -> void:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("request_garrison_alarm"):
		return
	var raw: Variant = _world.call("request_garrison_alarm", LOCAL_PLAYER_ID, building_ids, -1)
	if raw is Dictionary:
		var result: Dictionary = raw as Dictionary
		var message: String = String(result.get("message", ""))
		if not message.is_empty():
			_hud.show_feedback(message, not bool(result.get("ok", false)))
	refresh_hud()
```

Tile visibility contract: the Garrison tab exists only for own constructed
Town Center / defensive tower selections (selection context from HUD); no tile
for enemy, unbuilt, dead, non-host, worker or hero selections; no aura shown
unless selected (visual layer below).

---

## 5. Selection-only aura layer glue (`skirmish_match.gd`)

Attach once next to the territory/minimap visual layers:

```gdscript
var _garrison_aura_layer: GarrisonAuraVisualLayer = null
```

```gdscript
	_garrison_aura_layer = GarrisonAuraVisualLayer.new()
	add_child(_garrison_aura_layer)
```

In `_on_selection_changed()` (after existing HUD refresh logic) call:

```gdscript
	if _garrison_aura_layer != null and _selection != null and _world != null:
		_garrison_aura_layer.sync_from_world(_world, _selection.get_selected(), LOCAL_PLAYER_ID)
```

Also call the same line on building removed/destroyed and after `_on_selection_changed`
when a selected host dies (`_selection.prune_invalid()` triggers
`selection_changed`; verify in `_on_entity_removed` glue). The layer filters
own/alive/constructed hosts internally, so enemy/unit/other-building selections
hide everything; `sync_from_world(..., [], LOCAL_PLAYER_ID)` clears on deselect.

Network match glue: mirror selection can call
`_garrison_aura_layer.sync_selection(selected_entities, LOCAL_PLAYER_ID, [])`
with local mirror building rows adapted to `{entity_id, owner_player_id,
building_id, position, constructed, alive}` dictionaries (only when the mirror
exposes own hosts; otherwise the layer stays hidden). No visuals are ever
always-on.

---

## 6. Inspect / Help / Controls wording snippets

- `scripts/presentation/ui/inspect_content_builder.gd` (building rows): after
  the existing role/aura rows add:

```gdscript
	var garrison_summary: String = GarrisonAlarmRules.format_inspect_summary(definition.building_id)
	if not garrison_summary.is_empty():
		rows.append(_row("Garrison alarm", garrison_summary,
			"When a city raid threatens this building, press G (Garrison alarm) or use the Garrison tab: own Workers inside the effective aura are sheltered up to capacity (nearest first). A defensive tower inside the aura adds its own aura and capacity chain. Workers return automatically after 5.0 s without danger or when dismissed; a destroyed host loses its sheltered Workers."))
```

- `scripts/presentation/ui/help_content_sections.gd` (skirmish controls/help
  rows): add a row using the live key label helper (existing pattern
  `HelpContentBuilder.get_action_keys_text(&"garrison_alarm", "G")`):

```gdscript
	rows.append(HelpContentBuilder._row("Garrison alarm", HelpContentBuilder.get_action_keys_text(&"garrison_alarm", "G"),
		"Call own Workers inside a Town Center / defensive tower effective aura into shelter; press again to dismiss. Linked defensive tower auras inside the aura are included; auto-release after 5.0 s calm. Auras are shown only while a host is selected."))
```

- Docs text (lead/release docs follow-up): `README.md` controls table add
  `| Garrison alarm | G | garrison_alarm | Implemented |`; `docs/GAME_DESIGN.md`
  controls table same row; action count references 40 → 41 in
  `release_docs_truth.md` / `TECHNICAL_DESIGN.md` / `GAME_DESIGN.md` where
  hardcoded; `docs/integration/onboarding_help.md` is historical (no edit).

---

## 7. Optional `BuildingDefinition` fields (BUILDING-TIERS follow-up only)

`building_definition.gd` is owned by BUILDING-TIERS; `GarrisonCatalog` works
without this. If the tier agent wants data-driven overrides, add:

```gdscript
## Garrison alarm shelter metadata (0 = not a host / use GarrisonCatalog).
@export_range(0.0, 40.0, 0.1) var garrison_aura_radius: float = 0.0
@export_range(0, 50, 1) var garrison_capacity: int = 0
```

Then `GarrisonCatalog.get_aura_radius(building_id)` / `get_capacity` can accept
an optional definition override; defaults remain the catalogue numbers above.
Validator: reject negative values (ranges already do) and keep host ids stable.

Aura visual audit follow-up: Town Center + four defensive towers currently have
`aura_ability_id = ""` (no `BuildingAuraVisual`). If a future data change adds
an aura ability to a host, gate `BuildingAuraVisual` on selection with:

```gdscript
# In building_aura_visual.gd refresh()/set_active(): only show when
# building.is_selected() (or when explicitly forced for tests).
```

No existing always-on aura/range visual needs gating today.

---

## 8. Integration test matrix (create after world patch lands)

File: `tests/integration/test_garrison_alarm_world.gd` (**not created yet**;
world edits blocked by ECONOMY-CONDITIONS ownership). Use the existing world
test setup (see `tests/integration/test_passive_income_world.gd` /
`test_worker_specialization_costs.gd` for `SkirmishWorld` spawn helper patterns)
or direct `_spawn_unit` / `_spawn_building` via test helpers if exposed; keep
one suite, ~10–14 test methods:

1. `test_alarm_requires_live_match_and_own_valid_host`: inactive/eliminated
   player rejected (`ok=false`, `invalid_player`); non-host building id ignored
   (`no_hosts`); enemy TC id ignored; unbuilt/dead host ignored; `can_call_garrison`
   false/true mirrors; empty ids targets all own hosts sorted.
2. `test_call_shelters_only_workers_inside_effective_aura_and_respects_capacity`:
   own TC + 12 own workers inside 12 m, 1 outside, 1 soldier inside, 1 enemy
   worker inside, 1 hero inside; call → garrisoned 10 nearest, outside/soldier/
   enemy/hero untouched; battlefield loses exactly 10 workers; `get_garrison_state`
   capacity 10 worker_count 10 active true; workers outside aura unaffected.
3. `test_linked_tower_aura_extends_worker_eligibility`: TC at origin, Watchtower
   inside TC aura; worker inside linked tower aura only (outside TC 12 m) gets
   sheltered; tower outside TC aura's aura does not add workers; tower capacity 4
   respected when TC full; `get_garrison_effective_aura(tc_id)` has
   `linked_tower_ids` and 2 rings; selecting tower anchor resolves its chain.
4. `test_toggle_and_force_semantics`: call with TC id → active; call same id
   again → releases immediately (`released` count, `active=false`, `reason=""`);
   `force=1` twice idempotent; `force=0` releases; mixed selection toggles
   inactive hosts on; all active toggles off; empty ids toggles all own hosts;
   signals `garrison_alarm_changed` / `workers_garrisoned` / `workers_released`
   emitted once each with expected host ids.
5. `test_release_restores_health_cargo_specialization_and_position`: worker
   damaged (health 60%), carrying wood 7, specialized (e.g. builder/farmer
   definition via `get_worker_specialization_ids`), gather task on a live node;
   call → worker removed from `get_unit_by_id(old_id)` and `get_units`, saved in
   `get_garrisoned_worker_ids(tc_id)`, `get_worker_garrison_host(old_id)==tc_id`;
   release → new worker at free spot around host (not inside building, in bounds),
   health 60%, cargo kind/amount same, specialization same, task gather resumes
   when node still alive; release into invalid target (node depleted) → idle.
6. `test_release_move_target_valid_or_idle`: worker ordered to move to point;
   call+release resumes move when destination in bounds; corrupted/outside
   move target falls back to idle (direct state setup or depleted target).
7. `test_calm_auto_release_after_five_seconds_without_threat`: call with hostile
   unit 5 m from TC; advance dt ticks → danger true calm 5.0; remove hostile
   (kill/move entity out of danger radius); advance 4.9 s → still active,
   danger false; advance 0.1 s → auto_released, workers back near host, active
   false, `garrison_alarm_changed` emitted, calm remaining 0.
8. `test_danger_radius_and_damage_memory_three_seconds`: hostile at 14.0 m
   threatens TC, at 14.1 m does not; linked tower extends danger to 19.0;
   damage building via `_apply_damage_to_entity` or combat helper at t, then
   remove attacker → danger remains 3.0 s inclusive then expires; calm timer
   resets to 5.0 on each threat tick; multiple hosts: TC calm releases while
   threatened tower stays active.
9. `test_host_destroyed_while_garrisoned_workers_lost`: call alarm with workers
   sheltered; kill host building via damage; state/host/workers cleared;
   `workers_released` with reason `host_destroyed`; no worker respawn near host;
   `get_worker_garrison_host` 0; population updated (no ghost population).
10. `test_match_end_and_owner_elimination_clear_garrisons`: garrison workers,
    call `_end_match` / eliminate owner → all states cleared, releases emitted
    with `match_ended` / `owner_eliminated`, no respawn after match.
11. `test_upgrade_host_preserves_alarm_state_and_expands_capacity`: Watchtower
    active with 4 workers, upgrade to Guard Tower (`complete_upgrade`); entity
    id state preserved active, capacity 6; call again shelters up to 6.
12. `test_network_command_codec_and_executor_garrison_alarm`: sanitize accepts
    `{action: &"garrison_alarm"}` / ids / force -1..1, rejects >64 ids,
    non-int force, forged owner keys, unknown extra keys; executor routes to
    world `request_garrison_alarm`; rate limiter applies.

Run after applying: `SUITES=res://tests/integration/test_garrison_alarm_world.gd
<godot> --headless --path . --script res://tests/run_suites.gd` (targeted only;
rerun only failing method via `TEST_FILTER`), plus `test_input_map`,
`test_key_binding_service`, `test_settings_menu` already updated.

