class_name MatchAmbientFxController
extends Node3D
## Presentation-only ambient VFX controller for skirmish matches: bounded pool
## of stylized chimney smoke emitters attached to constructed buildings and a
## throttled pool of ground-coloured worker dust puffs.
##
## Reads the live world through duck-typed calls only (never mutates gameplay
## state, orders, resources, transforms or collision). The controller discovers
## the match's world lazily through the parent match node, so adding the node
## under [SkirmishMatch] is enough to bind it. Every emitter is
## [GPUParticles3D] on desktop (Compatibility/Forward+/Mobile) with an
## equivalent [CPUParticles3D] fallback on WebGL. Seeds and emission cadence
## derive deterministically from entity ids; no RNG or wall-clock time is used.
## Pool slots are released and hidden when buildings die/are freed or leave the
## local player's visibility.

const VIEWER_PLAYER_ID: int = 1
const SMOKE_POOL_SIZE: int = 20
const DUST_POOL_SIZE: int = 20
const RECONCILE_INTERVAL: float = 0.35
const BINDING_CHECK_INTERVAL: float = 0.5
const WORKER_CACHE_FALLBACK_INTERVAL: float = 0.5
const WORKER_CACHE_SIGNAL_INTERVAL: float = 2.0
const DUST_SCAN_INTERVAL: float = 0.2
const DUST_VISIBLE_TIME: float = 1.25
const MAX_BURSTS_PER_TICK: int = 2
const DUST_MIN_RADIUS: float = 0.28
const DUST_MAX_RADIUS: float = 0.5
const DUST_GROUND_OFFSET: float = 0.1
const SMOKE_CONTAINER_NAME: StringName = &"ChimneySmoke"
const DUST_CONTAINER_NAME: StringName = &"WorkerDust"


class SmokeSlot:
	extends RefCounted
	var node: Node3D = null
	var key: String = ""
	var entity_id: int = 0
	var anchor_index: int = -1
	var active: bool = false


class DustSlot:
	extends RefCounted
	var node: Node3D = null
	var busy_until: float = -1.0
	var last_seed: int = 0


var _match: Node = null
var _world: Node3D = null
var _world_connections: Array = []
var _smoke_root: Node3D = null
var _dust_root: Node3D = null
var _smoke_slots: Array[SmokeSlot] = []
var _smoke_slot_by_key: Dictionary = {}
var _dust_slots: Array[DustSlot] = []
var _dust_next: int = 0
var _worker_elapsed: Dictionary = {}
var _worker_state: Dictionary = {}
var _clock: float = 0.0
var _reconcile_elapsed: float = RECONCILE_INTERVAL
var _dust_scan_elapsed: float = DUST_SCAN_INTERVAL
var _force_cpu_fallback: bool = false
var _auto_process: bool = true
var _bursts_emitted: int = 0
var _binding_elapsed: float = BINDING_CHECK_INTERVAL
var _workers_cache: Array[Node3D] = []
var _workers_dirty: bool = true
var _workers_cache_elapsed: float = 0.0
var _worker_cache_rebuilds: int = 0
var _has_world_events: bool = false
var _dust_active_count: int = 0


func _ready() -> void:
	_sync_process_state()


func _process(delta: float) -> void:
	advance(delta)


func _sync_process_state() -> void:
	set_process(_auto_process and _match != null)


func _exit_tree() -> void:
	detach()


## Binds the controller to the owning match node (reads its current world
## lazily every tick, so replaced worlds rebind automatically).
func setup(match_node: Node) -> void:
	_match = match_node
	_reconcile_elapsed = RECONCILE_INTERVAL
	_binding_elapsed = BINDING_CHECK_INTERVAL
	_workers_dirty = true
	_workers_cache_elapsed = 0.0
	_sync_process_state()


## Enables/disables automatic `_process` ticking. Manual [method advance] still
## works (tests/tools).
func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	_sync_process_state()


## Forces the CPUParticles3D fallback (or restores GPUParticles3D) and rebuilds
## the pools. Used by platform fallback and visual/headless verification.
func set_force_cpu_fallback(enabled: bool) -> void:
	if _force_cpu_fallback == enabled:
		return
	_force_cpu_fallback = enabled
	_rebuild_pools()


func is_using_gpu_particles() -> bool:
	return AmbientFxFactory.should_use_gpu_particles(_force_cpu_fallback)


## Bound world node (null when detached).
func get_world() -> Node3D:
	return _world if _world != null and is_instance_valid(_world) else null


## Releases every emitter, disconnects world signals and forgets the world.
func detach() -> void:
	for key_value: Variant in _smoke_slot_by_key.keys():
		_release_smoke_key(String(key_value))
	for slot: DustSlot in _dust_slots:
		if slot != null:
			AmbientFxFactory.stop_emitter(slot.node)
			slot.busy_until = -1.0
	_dust_next = 0
	_dust_active_count = 0
	_worker_elapsed.clear()
	_worker_state.clear()
	_workers_cache.clear()
	_workers_dirty = true
	_workers_cache_elapsed = 0.0
	_has_world_events = false
	for entry: Variant in _world_connections:
		if entry is Array and (entry as Array).size() == 2:
			var sig: Signal = (entry as Array)[0] as Signal
			var callback: Callable = (entry as Array)[1] as Callable
			var target: Object = sig.get_object()
			if target != null and is_instance_valid(target) and sig.is_connected(callback):
				sig.disconnect(callback)
	_world_connections.clear()
	_world = null


## Advances clock, world binding, smoke reconciliation and dust emission by
## [param delta] seconds. Deterministic; non-finite/negative deltas are ignored.
func advance(delta: float) -> void:
	if not is_finite(delta) or delta < 0.0:
		return
	var step: float = delta
	if _match != null and is_instance_valid(_match):
		var paused_value: Variant = _match.get("_menu_paused")
		if paused_value is bool and bool(paused_value):
			return
		_clock += step
		_binding_elapsed += step
		if _world == null or _binding_elapsed >= BINDING_CHECK_INTERVAL:
			_binding_elapsed = 0.0
			_check_world_binding()
	else:
		_clock += step
	if _world == null or not is_instance_valid(_world):
		return
	_reconcile_elapsed += step
	if _reconcile_elapsed >= RECONCILE_INTERVAL:
		_reconcile_elapsed = 0.0
		reconcile_smoke()
	_dust_scan_elapsed += step
	if _dust_scan_elapsed >= DUST_SCAN_INTERVAL:
		var dust_dt: float = _dust_scan_elapsed
		_dust_scan_elapsed = 0.0
		_update_worker_dust(dust_dt)
	_update_dust_slots()


# --- Public queries -----------------------------------------------------------

func get_smoke_pool_size() -> int:
	return _smoke_slots.size()


func get_dust_pool_size() -> int:
	return _dust_slots.size()


func get_active_smoke_count() -> int:
	var count: int = 0
	for slot: SmokeSlot in _smoke_slots:
		if slot != null and slot.active:
			count += 1
	return count


func get_active_dust_count() -> int:
	var count: int = 0
	for slot: DustSlot in _dust_slots:
		if slot != null and slot.busy_until > _clock:
			count += 1
	return count


func get_total_dust_bursts() -> int:
	return _bursts_emitted


## Sorted entity ids of buildings that currently own a smoke emitter.
func get_smoke_emitter_entity_ids() -> Array[int]:
	var ids: Array[int] = []
	for slot: SmokeSlot in _smoke_slots:
		if slot != null and slot.active and not ids.has(slot.entity_id):
			ids.append(slot.entity_id)
	ids.sort()
	return ids


## Reconciles building chimney smoke emitters against the world's selectables.
func _world_tracked_entities() -> Array:
	if _world == null or not is_instance_valid(_world):
		return [] as Array
	if _world.has_method("get_actor_entities"):
		var actors: Variant = _world.call("get_actor_entities")
		if actors is Array:
			return actors as Array
	if _world.has_method("get_selectables"):
		var selectables: Variant = _world.call("get_selectables")
		if selectables is Array:
			return selectables as Array
	return [] as Array


func reconcile_smoke() -> void:
	if _world == null or not is_instance_valid(_world):
		return
	if not _world.has_method("get_selectables") and not _world.has_method("get_actor_entities"):
		return
	_ensure_pools()
	var selectables_value: Array = _world_tracked_entities()
	if selectables_value.is_empty():
		return
	var desired: Dictionary = {}
	for candidate: Variant in selectables_value as Array:
		var entity: Node3D = candidate as Node3D
		if entity == null or not is_instance_valid(entity):
			continue
		if not _is_smoking_building(entity):
			continue
		var entity_id: int = _read_entity_id(entity)
		if entity_id == 0:
			continue
		var building_id: StringName = _read_building_id(entity)
		if building_id == &"":
			continue
		var anchors: Array = BuildingAmbientSpecs.get_chimneys(building_id)
		if anchors.is_empty():
			continue
		if _world.has_method("is_position_visible_to"):
			if not bool(_world.call("is_position_visible_to", VIEWER_PLAYER_ID, entity.global_position)):
				continue
		var model_value: Variant = entity.call("get_primary_model")
		if not (model_value is Node3D) or not is_instance_valid(model_value as Node3D):
			continue
		var model: Node3D = model_value as Node3D
		for index: int in range(anchors.size()):
			var anchor: Dictionary = anchors[index] as Dictionary
			var local_pos: Vector3 = anchor.get("pos", Vector3.ZERO) as Vector3
			var key: String = _smoke_key(entity_id, index)
			desired[key] = {
				"entity_id": entity_id,
				"anchor_index": index,
				"position": model.global_transform * local_pos,
				"scale": float(anchor.get("scale", 1.0)),
				"seed": _smoke_seed(entity_id, index, float(anchor.get("phase", 0.0))),
			}
	for key_value: Variant in _smoke_slot_by_key.keys():
		if not desired.has(String(key_value)):
			_release_smoke_key(String(key_value))
	var sorted_keys: Array = desired.keys()
	sorted_keys.sort()
	for key_value: Variant in sorted_keys:
		var key: String = String(key_value)
		var info: Dictionary = desired[key] as Dictionary
		var slot_index: int = int(_smoke_slot_by_key.get(key, -1))
		if slot_index < 0:
			slot_index = _find_free_smoke_slot()
			if slot_index < 0:
				continue
			var new_slot: SmokeSlot = _smoke_slots[slot_index]
			new_slot.active = true
			new_slot.entity_id = int(info["entity_id"])
			new_slot.anchor_index = int(info["anchor_index"])
			new_slot.key = key
			var node: Node3D = new_slot.node
			AmbientFxFactory.apply_smoke_profile(node, int(info["seed"]), float(info["scale"]))
			node.global_position = info["position"] as Vector3
			node.visible = true
			node.set("emitting", true)
			_restart_node(node)
			_smoke_slot_by_key[key] = slot_index
		else:
			var slot: SmokeSlot = _smoke_slots[slot_index]
			slot.node.global_position = info["position"] as Vector3
			if not slot.node.visible:
				slot.node.visible = true
			if not bool(slot.node.get("emitting")):
				slot.node.set("emitting", true)


# --- Internals ---------------------------------------------------------------

func _check_world_binding() -> void:
	var world_value: Variant = null
	if _match.has_method("get_world"):
		world_value = _match.call("get_world")
	else:
		world_value = _match.get("_world")
	var world: Node3D = null
	if world_value is Node3D and is_instance_valid(world_value as Node3D):
		world = world_value as Node3D
	if world == _world:
		return
	detach()
	if world != null:
		_bind_world(world)


func _bind_world(world: Node3D) -> void:
	_world = world
	_connect_world_signal(&"building_completed", _on_building_signal)
	_connect_world_signal(&"building_upgraded", _on_building_signal)
	_connect_world_signal(&"entity_removed", _on_entity_removed)
	_connect_world_signal(&"entity_spawned", _on_entity_spawned)
	_has_world_events = not _world_connections.is_empty()
	_reconcile_elapsed = RECONCILE_INTERVAL
	_dust_scan_elapsed = DUST_SCAN_INTERVAL
	_workers_dirty = true
	_workers_cache_elapsed = 0.0


func _connect_world_signal(signal_name: StringName, callback: Callable) -> void:
	if _world == null or not is_instance_valid(_world) or not _world.has_signal(signal_name):
		return
	var sig: Signal = Signal(_world, signal_name)
	if not sig.is_connected(callback):
		sig.connect(callback)
		_world_connections.append([sig, callback])


func _on_building_signal(_arg: Variant = null, _arg2: Variant = null, _arg3: Variant = null) -> void:
	_reconcile_elapsed = 999.0
	_workers_dirty = true


func _on_entity_spawned(entity: Variant = null) -> void:
	# Smoke emitters only belong to buildings; unit spawns dirty the worker dust
	# cache; resource nodes affect neither and must not force a scan.
	if entity is BuildingEntity:
		_reconcile_elapsed = 999.0
	elif entity is SkirmishUnitEntity or (
		entity is Node3D and entity.has_method("is_worker") and bool(entity.call("is_worker"))
	):
		_workers_dirty = true


func _on_entity_removed(entity_id: int) -> void:
	for key_value: Variant in _smoke_slot_by_key.keys():
		var key: String = String(key_value)
		if key.begins_with("%d|" % entity_id):
			_release_smoke_key(key)
	var was_worker: bool = _worker_elapsed.has(entity_id) or _worker_state.has(entity_id)
	_worker_elapsed.erase(entity_id)
	_worker_state.erase(entity_id)
	if was_worker:
		_workers_dirty = true


func _ensure_pools() -> void:
	if _smoke_slots.is_empty():
		var use_gpu: bool = is_using_gpu_particles()
		_smoke_root = Node3D.new()
		_smoke_root.name = SMOKE_CONTAINER_NAME
		add_child(_smoke_root)
		for index: int in range(SMOKE_POOL_SIZE):
			var node: Node3D = AmbientFxFactory.create_smoke_emitter(use_gpu)
			node.name = "SmokeEmitter%02d" % index
			_smoke_root.add_child(node)
			var slot := SmokeSlot.new()
			slot.node = node
			_smoke_slots.append(slot)
	if _dust_slots.is_empty():
		var use_gpu_dust: bool = is_using_gpu_particles()
		_dust_root = Node3D.new()
		_dust_root.name = DUST_CONTAINER_NAME
		add_child(_dust_root)
		for index: int in range(DUST_POOL_SIZE):
			var node: Node3D = AmbientFxFactory.create_dust_emitter(use_gpu_dust)
			node.name = "DustEmitter%02d" % index
			_dust_root.add_child(node)
			var slot := DustSlot.new()
			slot.node = node
			_dust_slots.append(slot)


func _rebuild_pools() -> void:
	detach()
	for key_value: Variant in _smoke_slot_by_key.keys():
		_release_smoke_key(String(key_value))
	_smoke_slots.clear()
	_smoke_slot_by_key.clear()
	_dust_slots.clear()
	_dust_next = 0
	if _smoke_root != null and is_instance_valid(_smoke_root):
		if _smoke_root.get_parent() == self:
			remove_child(_smoke_root)
		_smoke_root.queue_free()
	_smoke_root = null
	if _dust_root != null and is_instance_valid(_dust_root):
		if _dust_root.get_parent() == self:
			remove_child(_dust_root)
		_dust_root.queue_free()
	_dust_root = null
	_reconcile_elapsed = RECONCILE_INTERVAL
	_dust_scan_elapsed = DUST_SCAN_INTERVAL
	if _match != null and is_instance_valid(_match):
		_bind_world_if_available()


func _bind_world_if_available() -> void:
	var world_value: Variant = null
	if _match.has_method("get_world"):
		world_value = _match.call("get_world")
	else:
		world_value = _match.get("_world")
	if world_value is Node3D and is_instance_valid(world_value as Node3D):
		_bind_world(world_value as Node3D)


func _find_free_smoke_slot() -> int:
	for index: int in range(_smoke_slots.size()):
		if not _smoke_slots[index].active:
			return index
	return -1


func _release_smoke_key(key: String) -> void:
	var slot_index: int = int(_smoke_slot_by_key.get(key, -1))
	if slot_index < 0:
		return
	_smoke_slot_by_key.erase(key)
	if slot_index >= _smoke_slots.size():
		return
	var slot: SmokeSlot = _smoke_slots[slot_index]
	AmbientFxFactory.stop_emitter(slot.node)
	slot.active = false
	slot.key = ""
	slot.entity_id = 0
	slot.anchor_index = -1


func _refresh_worker_cache() -> void:
	_workers_cache.clear()
	if _world == null or not is_instance_valid(_world):
		return
	var selectables_value: Array = _world_tracked_entities()
	if selectables_value.is_empty():
		return
	for candidate: Variant in selectables_value:
		var entity: Node3D = candidate as Node3D
		if entity == null or not is_instance_valid(entity):
			continue
		if not entity.has_method("is_worker") or not bool(entity.call("is_worker")):
			continue
		if entity.has_method("is_alive") and not bool(entity.call("is_alive")):
			continue
		_workers_cache.append(entity)
	_workers_cache.sort_custom(_sort_by_entity_id)
	_worker_cache_rebuilds += 1


## True when the worker cache is refreshed by world spawn/remove events with a
## slower safety-net scan (2 s) instead of rescanning selectables each dust tick.
func is_worker_cache_event_driven() -> bool:
	return _has_world_events


func get_worker_cache_size() -> int:
	return _workers_cache.size()


func get_worker_cache_rebuild_count() -> int:
	return _worker_cache_rebuilds


func _update_worker_dust(delta: float) -> void:
	if _world == null or not is_instance_valid(_world):
		return
	if not _world.has_method("get_selectables") and not _world.has_method("get_actor_entities"):
		return
	_ensure_pools()
	_workers_cache_elapsed += delta
	var cache_interval: float = WORKER_CACHE_SIGNAL_INTERVAL if _has_world_events else WORKER_CACHE_FALLBACK_INTERVAL
	if _workers_dirty or _workers_cache_elapsed >= cache_interval:
		_workers_dirty = false
		_workers_cache_elapsed = 0.0
		_refresh_worker_cache()
	var seen: Dictionary = {}
	var emitted_this_tick: int = 0
	for worker: Node3D in _workers_cache:
		if worker == null or not is_instance_valid(worker):
			_workers_dirty = true
			continue
		var entity_id: int = _read_entity_id(worker)
		if entity_id == 0:
			continue
		seen[entity_id] = true
		var state: int = WorkerWorkAnimator.resolve_state(worker, _world)
		var kind: int = _dust_kind_for_state(state)
		if kind < 0:
			_worker_state[entity_id] = state
			_worker_elapsed[entity_id] = 0.0
			continue
		if _world.has_method("is_position_visible_to"):
			if not bool(_world.call("is_position_visible_to", VIEWER_PLAYER_ID, worker.global_position)):
				continue
		var interval: float = _dust_interval_for_state(state)
		if int(_worker_state.get(entity_id, -1)) != state:
			_worker_state[entity_id] = state
			_worker_elapsed[entity_id] = _hash_unit(entity_id * 31 + state) * interval * 0.75
		var elapsed: float = float(_worker_elapsed.get(entity_id, 0.0)) + delta
		if elapsed >= interval and emitted_this_tick < MAX_BURSTS_PER_TICK:
			elapsed = fmod(elapsed, interval)
			emitted_this_tick += 1
			_spawn_dust_burst(worker, entity_id, kind, state)
		_worker_elapsed[entity_id] = elapsed
	for entity_id: int in _worker_elapsed.keys():
		if not seen.has(entity_id):
			_worker_elapsed.erase(entity_id)
	for entity_id: int in _worker_state.keys():
		if not seen.has(entity_id):
			_worker_state.erase(entity_id)


func _spawn_dust_burst(worker: Node3D, entity_id: int, kind: int, state: int) -> void:
	var slot_index: int = -1
	var pool_size: int = _dust_slots.size()
	for offset: int in range(pool_size):
		var candidate: int = (_dust_next + offset) % pool_size
		if _dust_slots[candidate].busy_until <= _clock:
			slot_index = candidate
			break
	if slot_index < 0:
		slot_index = _dust_next % pool_size
	_dust_next = (slot_index + 1) % pool_size
	var slot: DustSlot = _dust_slots[slot_index]
	if slot.busy_until <= _clock:
		_dust_active_count += 1
	_bursts_emitted += 1
	var angle: float = TAU * _hash_unit(entity_id * 17 + state + _bursts_emitted)
	var radius: float = DUST_MIN_RADIUS + (DUST_MAX_RADIUS - DUST_MIN_RADIUS) * _hash_unit(entity_id * 23 + _bursts_emitted)
	var pos: Vector3 = worker.global_position + Vector3(cos(angle) * radius, DUST_GROUND_OFFSET, sin(angle) * radius)
	var seed_value: int = posmod((entity_id * 7919) ^ (_bursts_emitted * 104729), 2147483647)
	AmbientFxFactory.trigger_dust(slot.node, kind, pos, seed_value)
	slot.busy_until = _clock + DUST_VISIBLE_TIME
	slot.last_seed = seed_value


func _update_dust_slots() -> void:
	if _dust_active_count <= 0:
		return
	for slot: DustSlot in _dust_slots:
		if slot != null and slot.busy_until >= 0.0 and _clock >= slot.busy_until:
			AmbientFxFactory.stop_emitter(slot.node)
			slot.busy_until = -1.0
			_dust_active_count = maxi(_dust_active_count - 1, 0)


func _is_smoking_building(entity: Node3D) -> bool:
	if not entity.has_method("get_primary_model") or not entity.has_method("is_constructed"):
		return false
	if entity.has_method("is_alive") and not bool(entity.call("is_alive")):
		return false
	if entity.has_method("is_canceled") and bool(entity.call("is_canceled")):
		return false
	if not bool(entity.call("is_constructed")):
		return false
	return entity.is_visible_in_tree()


static func _sort_by_entity_id(a: Node3D, b: Node3D) -> bool:
	return _read_entity_id(a) < _read_entity_id(b)


static func _dust_kind_for_state(state: int) -> int:
	match state:
		WorkerWorkAnimator.State.CHOP:
			return AmbientFxFactory.DustKind.WOOD
		WorkerWorkAnimator.State.MINE:
			return AmbientFxFactory.DustKind.STONE
		WorkerWorkAnimator.State.BUILD:
			return AmbientFxFactory.DustKind.BUILD
		_:
			return -1


static func _dust_interval_for_state(state: int) -> float:
	match state:
		WorkerWorkAnimator.State.CHOP:
			return 0.6
		WorkerWorkAnimator.State.MINE:
			return 0.56
		WorkerWorkAnimator.State.BUILD:
			return 0.68
		_:
			return 0.6


static func _restart_node(node: Node3D) -> void:
	var gpu: GPUParticles3D = node as GPUParticles3D
	if gpu != null:
		gpu.restart()
		return
	var cpu: CPUParticles3D = node as CPUParticles3D
	if cpu != null:
		cpu.restart()


static func _smoke_key(entity_id: int, anchor_index: int) -> String:
	return "%d|%d" % [entity_id, anchor_index]


static func _smoke_seed(entity_id: int, anchor_index: int, phase: float) -> int:
	var mixed: int = (entity_id * 73856093) ^ ((anchor_index + 1) * 19349663) ^ (int(round(phase * 1000.0)) * 83492791)
	return posmod(mixed, 2147483647)


static func _hash_unit(value: int) -> float:
	var h: int = (value * 2654435761) & 0xFFFF
	return float(h) / 65536.0


static func _read_entity_id(entity: Node) -> int:
	if entity == null or not is_instance_valid(entity):
		return 0
	if entity.has_method("get_entity_id"):
		var value: Variant = entity.call("get_entity_id")
		if value is int or value is float:
			return int(value)
	var property: Variant = entity.get("entity_id")
	if property is int or property is float:
		return int(property)
	return 0


static func _read_building_id(entity: Node) -> StringName:
	if entity == null or not is_instance_valid(entity):
		return &""
	var definition: Variant = entity.get("definition")
	if definition is Object and is_instance_valid(definition as Object):
		var id_value: Variant = (definition as Object).get("building_id")
		if id_value != null and not String(str(id_value)).is_empty():
			return StringName(str(id_value))
	return &""
