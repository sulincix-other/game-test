class_name BattlefieldVfxController
extends Node
## Presentation-only, deterministic, bounded battlefield VFX for skirmish matches.
##
## Spawns cheap unshaded/emissive primitive [MeshInstance3D] effects under a
## self-owned [code]VfxEffects[/code] container. Every effect is driven by
## [method advance] from snapshot gameplay state; the controller only reads
## world/entities through duck-typed calls and never mutates gameplay state.
## No random number generator, physics or wall-clock time is used: variation
## comes from deterministic integer hashes of spawn serials and entity ids.
##
## Effect kinds: [code]projectile[/code], [code]tower_shot[/code],
## [code]hit_spark[/code], [code]death_puff[/code], [code]gather_chip[/code],
## [code]heal_glow[/code], [code]campfire_ember[/code]. At most
## [constant MAX_ACTIVE_EFFECTS] effects are active; oldest are evicted first.

signal effect_spawned(kind: StringName)

const MAX_ACTIVE_EFFECTS: int = VfxConstants.MAX_ACTIVE_EFFECTS
const RECONCILE_INTERVAL: float = 0.5
const VISIBILITY_REFRESH_INTERVAL: float = 0.2
const PARTICLE_SHADER_PATH: String = VfxConstants.PARTICLE_SHADER_PATH
const KIND_PROJECTILE: StringName = VfxConstants.KIND_PROJECTILE
const KIND_TOWER_SHOT: StringName = VfxConstants.KIND_TOWER_SHOT
const KIND_HIT_SPARK: StringName = VfxConstants.KIND_HIT_SPARK
const KIND_DEATH_PUFF: StringName = VfxConstants.KIND_DEATH_PUFF
const KIND_GATHER_CHIP: StringName = VfxConstants.KIND_GATHER_CHIP
const KIND_HEAL_GLOW: StringName = VfxConstants.KIND_HEAL_GLOW
const KIND_CAMPFIRE_EMBER: StringName = VfxConstants.KIND_CAMPFIRE_EMBER

const GATHER_PERIOD: float = VfxConstants.GATHER_PERIOD
const AMBIENT_PERIOD: float = VfxConstants.AMBIENT_PERIOD
const ARROW_MIN_DURATION: float = VfxConstants.ARROW_MIN_DURATION
const ARROW_MAX_DURATION: float = VfxConstants.ARROW_MAX_DURATION
const HIT_SPARK_DURATION: float = VfxConstants.HIT_SPARK_DURATION
const DEATH_PUFF_DURATION: float = VfxConstants.DEATH_PUFF_DURATION
const GATHER_CHIP_DURATION: float = VfxConstants.GATHER_CHIP_DURATION
const HEAL_MOTE_DURATION: float = VfxConstants.HEAL_MOTE_DURATION
const EMBER_DURATION: float = VfxConstants.EMBER_DURATION
const COOLDOWN_JUMP_EPSILON: float = VfxConstants.COOLDOWN_JUMP_EPSILON
const HEALTH_DROP_EPSILON: float = VfxConstants.HEALTH_DROP_EPSILON
const TOWER_TOP_HEIGHT: float = VfxConstants.TOWER_TOP_HEIGHT
const TOWER_RANGE_TOLERANCE: float = VfxConstants.TOWER_RANGE_TOLERANCE

const RANGED_UNIT_IDS: Array[StringName] = VfxConstants.RANGED_UNIT_IDS

const COLOR_ARROW: Color = VfxConstants.COLOR_ARROW
const COLOR_BOLT: Color = VfxConstants.COLOR_BOLT
const COLOR_SPARK: Color = VfxConstants.COLOR_SPARK
const COLOR_BOLT_SPARK: Color = VfxConstants.COLOR_BOLT_SPARK
const COLOR_DUST: Color = VfxConstants.COLOR_DUST
const COLOR_WOOD: Color = VfxConstants.COLOR_WOOD
const COLOR_STONE: Color = VfxConstants.COLOR_STONE
const COLOR_GOLD: Color = VfxConstants.COLOR_GOLD
const COLOR_HEAL: Color = VfxConstants.COLOR_HEAL
const COLOR_EMBER: Color = VfxConstants.COLOR_EMBER
const COLOR_SMOKE: Color = VfxConstants.COLOR_SMOKE


var _world: Node3D = null
var _tracked: Dictionary = {}          # int entity_id -> VfxRecords.TrackedEntity
var _tracked_order_dirty: bool = true
var _tracked_ids: Array[int] = []
var _scan_phase_mask: int = 0
var _scan_phase_lists: Array[Array] = []
var _building_records: Array[VfxRecords.TrackedEntity] = []
var _world_connections: Array = []     # [Signal, Callable]
var _effects: Array[VfxRecords.EffectRecord] = []
var _spawned_counts: Dictionary = {}   # StringName -> int
var _auto_process: bool = true
var _visibility_provider: Callable = Callable()
var _has_visibility_provider: bool = false
var _spawner: VfxSpawner = VfxSpawner.new()
var _reconcile_seen: Dictionary = {}
var _reconcile_removed: Array[int] = []
var _tower_scratch: Array[VfxRecords.TowerInfo] = []
var _effect_scratch: Array[VfxRecords.EffectRecord] = []
var _reconcile_elapsed: float = 0.0
var _clock: float = 0.0
var _scan_frame: int = 0


func _init() -> void:
	_spawner.bind_host(self)


func _ready() -> void:
	_sync_process_state()


func _sync_process_state() -> void:
	set_process(_auto_process and _world != null)


func _process(delta: float) -> void:
	advance(delta)


func _exit_tree() -> void:
	clear_effects()
	detach()


## Enables or disables frame-driven [method advance]. Manual calls still work.
func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	_sync_process_state()


func is_auto_processing() -> bool:
	return _auto_process


## Optional presentation hook: `Callable(world_position: Vector3, radius: float) -> bool`.
## While set, new effects are not spawned at invisible anchors and state scans
## for invisible entities are skipped (existing effects still advance/fade).
## Default unset keeps the original behavior. Pass an empty Callable to clear.
func set_visibility_provider(provider: Callable) -> void:
	_visibility_provider = provider
	_has_visibility_provider = provider.is_valid()


func clear_visibility_provider() -> void:
	_visibility_provider = Callable()
	_has_visibility_provider = false


func has_visibility_provider() -> bool:
	return _has_visibility_provider


func _is_anchor_visible(position: Vector3, radius: float = 2.0) -> bool:
	if not _has_visibility_provider:
		return true
	var value: Variant = _visibility_provider.call(position, maxf(radius, 0.0))
	if value is bool:
		return bool(value)
	return true


## Binds the controller to a skirmish world. Resets tracking, effects and
## lifetime spawn counters so a fresh match starts from a clean deterministic
## state. Safe for null or freed worlds.
func configure(world: Node3D) -> void:
	detach()
	if world == null or not is_instance_valid(world):
		return
	_world = world
	_connect_world_signal(&"entity_spawned", _on_entity_spawned)
	_connect_world_signal(&"entity_removed", _on_entity_removed)
	_reconcile_elapsed = 0.0
	_refresh_from_world()
	_sync_process_state()


## Disconnects world signals, drops tracking and clears active effects and
## spawn counters. Active effects are discarded without gameplay side effects.
func detach() -> void:
	_disconnect_world_signals()
	_world = null
	_tracked.clear()
	_tracked_order_dirty = true
	_tracked_ids.clear()
	_scan_phase_mask = 0
	_scan_phase_lists.clear()
	_building_records.clear()
	clear_effects()
	_spawned_counts.clear()
	_tower_scratch.clear()
	_reconcile_seen.clear()
	_reconcile_removed.clear()
	_spawner.reset_serial()
	_sync_process_state()


func get_world() -> Node3D:
	if _world != null and is_instance_valid(_world):
		return _world
	return null


func get_tracked_count() -> int:
	return _tracked.size()


func get_effect_count() -> int:
	return _effects.size()


func get_max_active_effects() -> int:
	return MAX_ACTIVE_EFFECTS


## Unique kinds among currently active effects, sorted for determinism.
func get_active_effect_kinds() -> Array[StringName]:
	var kinds: Array[StringName] = []
	for effect: VfxRecords.EffectRecord in _effects:
		if effect.active and not kinds.has(effect.kind):
			kinds.append(effect.kind)
	kinds.sort()
	return kinds


## Lifetime number of effects spawned for [param kind] since configure/detach.
func get_total_spawned(kind: StringName) -> int:
	return int(_spawned_counts.get(kind, 0))


## Frees all active effects immediately; lifetime spawn counters are preserved.
func clear_effects() -> void:
	for effect: VfxRecords.EffectRecord in _effects:
		_destroy_effect(effect)
	_effects.clear()
	_effect_scratch.clear()


# --- Deterministic tick -------------------------------------------------------

## Reads current world/entity state, spawns event effects and advances all
## active effects by [param delta]. Ordering is stable (sorted entity ids) so
## identical scripted sequences produce identical spawn counters.
func advance(delta: float) -> void:
	var step: float = maxf(delta, 0.0)
	if step <= 0.0:
		return
	_clock += step
	_scan_frame += 1
	_reconcile_elapsed += step
	var reconcile_interval: float = (
		2.0 if _tracked.size() > 64 and _world_connections.size() >= 2 else RECONCILE_INTERVAL
	)
	if _reconcile_elapsed >= reconcile_interval:
		_reconcile_elapsed = 0.0
		_reconcile_world()
	if is_instance_valid(_world):
		_tick_tracked(step)
	_tick_effects(step)


func _reconcile_world() -> void:
	if not is_instance_valid(_world):
		# Covers both never-configured and a world freed underneath us.
		_world = null
		_world_connections.clear()
		_tracked.clear()
		_tracked_order_dirty = true
		_scan_phase_mask = 0
		_scan_phase_lists.clear()
		_building_records.clear()
		return
	if _world == null:
		return
	if _world.has_method("get_actor_entities"):
		var actors: Variant = _world.call("get_actor_entities")
		if actors is Array:
			_reconcile_from_candidates(actors as Array)
			return
	if not _world.has_method("get_selectables"):
		return
	var raw: Variant = _world.call("get_selectables")
	if not (raw is Array):
		return
	_reconcile_from_candidates(raw as Array)


func _reconcile_from_candidates(candidates: Array) -> void:
	_reconcile_seen.clear()
	for candidate: Variant in candidates:
		if not (candidate is Node3D) or not is_instance_valid(candidate as Node3D):
			continue
		var entity: Node3D = candidate as Node3D
		var entity_id: int = VfxEntityReaders.read_entity_id(entity)
		if entity_id == 0:
			continue
		_reconcile_seen[entity_id] = true
		var existing: VfxRecords.TrackedEntity = _tracked.get(entity_id) as VfxRecords.TrackedEntity
		if existing != null and existing.entity == entity and is_instance_valid(existing.entity):
			continue
		if existing != null:
			_erase_tracked(entity_id)
		_track_entity(entity, entity_id)
	_reconcile_removed.clear()
	for raw_id: Variant in _tracked:
		var entity_id: int = int(raw_id)
		var record: VfxRecords.TrackedEntity = _tracked.get(entity_id) as VfxRecords.TrackedEntity
		if record == null:
			_reconcile_removed.append(entity_id)
			continue
		if is_instance_valid(record.entity) and _reconcile_seen.has(entity_id):
			continue
		_reconcile_removed.append(entity_id)
	for removed_id: int in _reconcile_removed:
		var removed_record: VfxRecords.TrackedEntity = _tracked.get(removed_id) as VfxRecords.TrackedEntity
		_erase_tracked(removed_id)
		if removed_record == null:
			continue
		if not removed_record.death_puffed:
			removed_record.death_puffed = true
			var pos: Vector3 = VfxEntityReaders.entity_position(removed_record.entity) if is_instance_valid(removed_record.entity) else removed_record.last_pos
			if _is_anchor_visible(pos, 2.0):
				_spawn_death_puff(pos, removed_id)
	_reconcile_removed.clear()


func _refresh_from_world() -> void:
	_reconcile_world()


func _erase_tracked(entity_id: int) -> void:
	_tracked.erase(entity_id)
	_tracked_order_dirty = true


func _sorted_tracked_ids() -> Array[int]:
	if _tracked_order_dirty:
		_tracked_ids.clear()
		for raw_id: Variant in _tracked:
			_tracked_ids.append(int(raw_id))
		_tracked_ids.sort()
		_tracked_order_dirty = false
	return _tracked_ids


## Rebuilds deterministic scan slices (already sorted by entity id) so the mass
## tick only visits its 1/8, 1/4 or 1/2 unit phase instead of scanning and
## skipping every tracked entity each frame. Non-unit records appear in every
## slice at their sorted position, preserving exact spawn ordering.
func _ensure_sorted_records() -> void:
	if not _tracked_order_dirty:
		return
	_sorted_tracked_ids()
	_building_records.clear()
	var tracked_now: int = _tracked.size()
	_scan_phase_mask = 7 if tracked_now > 1024 else (3 if tracked_now > 512 else (1 if tracked_now > 64 else 0))
	var list_count: int = _scan_phase_mask + 1 if _scan_phase_mask > 0 else 1
	_scan_phase_lists.clear()
	for _list_index: int in range(list_count):
		var records: Array = []
		_scan_phase_lists.append(records)
	for entity_id: int in _tracked_ids:
		var record: VfxRecords.TrackedEntity = _tracked.get(entity_id) as VfxRecords.TrackedEntity
		if record == null:
			continue
		if record.kind == &"building":
			_building_records.append(record)
		if record.kind == &"unit" and _scan_phase_mask > 0:
			var bucket: Array = _scan_phase_lists[entity_id & _scan_phase_mask]
			bucket.append(record)
		else:
			for slice: Array in _scan_phase_lists:
				slice.append(record)


func _track_entity(entity: Node3D, entity_id: int) -> void:
	var kind: StringName = VfxEntityReaders.classify_entity(entity)
	if kind == &"":
		return
	var record: VfxRecords.TrackedEntity = VfxRecords.TrackedEntity.new()
	record.entity = entity
	record.entity_id = entity_id
	record.kind = kind
	if kind == &"unit" and entity is SkirmishUnitEntity:
		record.unit_entity = entity as SkirmishUnitEntity
	if entity.has_method("is_alive"):
		record.alive_callable = Callable(entity, &"is_alive")
	record.has_health = entity.has_method("get_health")
	if record.has_health:
		record.health_callable = Callable(entity, &"get_health")
		record.last_health = VfxEntityReaders.read_float(entity, &"get_health", 0.0)
	if entity.has_method("get_worker_task"):
		record.task_callable = Callable(entity, &"get_worker_task")
	elif entity.has_method("get_task"):
		record.task_callable = Callable(entity, &"get_task")
	record.last_pos = VfxEntityReaders.entity_position(entity)
	record.dead = not VfxEntityReaders.is_alive(entity)
	if record.dead:
		record.death_puffed = true
	if kind == &"unit":
		record.is_worker = VfxEntityReaders.is_worker(entity)
		record.projectile_profile = VfxEntityReaders.projectile_profile_for_entity(entity)
		record.is_ranged = record.projectile_profile != &""
		record.is_healer = VfxEntityReaders.is_healer_unit(entity)
		# Only ranged units use cooldown jumps (to spawn projectiles); melee
		# cooldown polling was pure per-scan overhead.
		record.has_cooldown = record.is_ranged and entity.has_method("get_attack_cooldown")
		if record.has_cooldown:
			record.cooldown_callable = Callable(entity, &"get_attack_cooldown")
			record.last_cooldown = VfxEntityReaders.read_float(entity, &"get_attack_cooldown", 0.0)
	else:
		record.is_campfire = VfxEntityReaders.is_campfire(entity)
		record.is_healing_building = VfxEntityReaders.is_healing_building(entity)
		record.is_tower = VfxEntityReaders.is_tower(entity)
		if record.is_tower:
			record.tower_range = VfxEntityReaders.building_attack_range(entity)
	_tracked[entity_id] = record
	_tracked_order_dirty = true


func _connect_world_signal(signal_name: StringName, callback: Callable) -> void:
	if _world == null or not is_instance_valid(_world) or not _world.has_signal(signal_name):
		return
	var sig: Signal = Signal(_world, signal_name)
	if not sig.is_connected(callback):
		sig.connect(callback)
		_world_connections.append([sig, callback])


func _disconnect_world_signals() -> void:
	for entry: Variant in _world_connections:
		if not (entry is Array) or (entry as Array).size() != 2:
			continue
		var sig: Signal = (entry as Array)[0] as Signal
		var callback: Callable = (entry as Array)[1] as Callable
		var target: Object = sig.get_object()
		if is_instance_valid(target) and sig.is_connected(callback):
			sig.disconnect(callback)
	_world_connections.clear()


func _on_entity_spawned(entity: Variant) -> void:
	if not (entity is Node3D) or not is_instance_valid(entity as Node3D):
		return
	var node: Node3D = entity as Node3D
	var entity_id: int = VfxEntityReaders.read_entity_id(node)
	if entity_id == 0:
		return
	var existing: VfxRecords.TrackedEntity = _tracked.get(entity_id) as VfxRecords.TrackedEntity
	if existing != null and existing.entity == node and is_instance_valid(existing.entity):
		return
	_track_entity(node, entity_id)


func _on_entity_removed(entity_id: int) -> void:
	var record: VfxRecords.TrackedEntity = _tracked.get(entity_id) as VfxRecords.TrackedEntity
	if record == null:
		return
	_erase_tracked(entity_id)
	if record.death_puffed:
		return
	record.death_puffed = true
	var pos: Vector3 = record.last_pos
	if is_instance_valid(record.entity):
		pos = VfxEntityReaders.entity_position(record.entity)
	if _is_anchor_visible(pos, 2.0):
		_spawn_death_puff(pos, entity_id)


func _tick_tracked(step: float) -> void:
	_ensure_sorted_records()
	var tower_count: int = 0
	for record: VfxRecords.TrackedEntity in _building_records:
		if record.entity != null and is_instance_valid(record.entity) and record.is_tower:
			if VfxEntityReaders.is_alive(record.entity) and VfxEntityReaders.is_constructed(record.entity):
				var tower: VfxRecords.TowerInfo = null
				if tower_count < _tower_scratch.size():
					tower = _tower_scratch[tower_count]
				else:
					tower = VfxRecords.TowerInfo.new()
					_tower_scratch.append(tower)
				tower.pos = record.entity.global_position
				tower.owner = VfxEntityReaders.read_owner(record.entity)
				tower.range = record.tower_range
				tower_count += 1
	if _tower_scratch.size() > tower_count:
		_tower_scratch.resize(tower_count)
	# Massive battles visit one pre-sorted phase slice per frame (8 phases above
	# 1,024 tracked, matching the previous stagger mask); small/medium battles
	# keep their existing cadence and VFX timing tests unchanged.
	var scan_records: Array = _scan_phase_lists[
		(-_scan_frame) & _scan_phase_mask if _scan_phase_mask > 0 else 0
	]
	for record: VfxRecords.TrackedEntity in scan_records:
		if record == null:
			continue
		var entity: Node3D = record.entity
		if not is_instance_valid(entity):
			_erase_tracked(record.entity_id)
			if not record.death_puffed:
				record.death_puffed = true
				if _is_anchor_visible(record.last_pos, 2.0):
					_spawn_death_puff(record.last_pos, record.entity_id)
			continue
		var unit: SkirmishUnitEntity = record.unit_entity
		if unit == null:
			_tick_entity(record, step, _tower_scratch)
			continue
		var pos: Vector3 = unit.position
		# Calm visible combat units (alive, no health drop, no ranged cooldown
		# activity) need no visibility query, timers or state writes this scan.
		var fast_state: UnitState = unit._state
		if fast_state != null and fast_state._is_alive and record.visible_cached \
				and not record.was_hidden and not record.is_worker and not record.is_healer:
			var calm: bool = true
			if record.has_health \
					and fast_state._current_health < record.last_health - HEALTH_DROP_EPSILON:
				calm = false
			elif record.has_cooldown:
				var fast_task: StringName = unit._task
				if fast_task == &"attack" or record.last_cooldown > 0.0:
					calm = false
			if calm:
				record.last_pos = pos
				continue
		if _has_visibility_provider:
			var vis_ok: bool = record.visible_cached
			if not record.visibility_checked or _clock >= record.next_visibility_check:
				var first_check: bool = not record.visibility_checked
				record.visibility_checked = true
				var stagger: float = VISIBILITY_REFRESH_INTERVAL * float(
					posmod(record.entity_id * 37 + 11, 64)
				) / 64.0
				record.next_visibility_check = _clock + VISIBILITY_REFRESH_INTERVAL + (
					stagger if first_check else 0.0
				)
				vis_ok = _is_anchor_visible(pos, 2.0)
				record.visible_cached = vis_ok
			if not vis_ok:
				record.was_hidden = true
				_sync_hidden_baseline(record, entity, pos)
				continue
		else:
			record.was_hidden = false
		if record.was_hidden:
			record.was_hidden = false
			_sync_hidden_baseline(record, entity, pos)
		var ustate: UnitState = unit._state
		if ustate == null or not ustate._is_alive:
			if not record.death_puffed:
				record.death_puffed = true
				record.dead = true
				_spawn_death_puff(pos, record.entity_id)
			record.last_pos = pos
			continue
		if record.has_health:
			var health_now: float = ustate._current_health
			if health_now < record.last_health - HEALTH_DROP_EPSILON:
				if health_now <= 0.0:
					record.dead = true
				else:
					_spawn_hit_spark_at(pos + Vector3(0.0, 1.0, 0.0), COLOR_SPARK, 1.0)
					_maybe_spawn_tower_shot(entity, pos, _tower_scratch)
			record.last_health = health_now
		var task: StringName = unit._task
		if record.has_cooldown and (task == &"attack" or record.last_cooldown > 0.0):
			var cooldown_now: float = unit._attack_cooldown
			if task == &"attack" and cooldown_now > record.last_cooldown + COOLDOWN_JUMP_EPSILON:
				if record.is_ranged:
					var target: Node3D = _resolve_target_entity(unit._task_target_id)
					if target != null and is_instance_valid(target) and VfxEntityReaders.is_alive(target):
						var muzzle_height: float = VfxConstants.projectile_muzzle_height(record.projectile_profile)
						var from_pos: Vector3 = pos + Vector3(0.0, muzzle_height, 0.0)
						var to_pos: Vector3 = target.position + Vector3(0.0, 0.8, 0.0)
						_spawn_projectile(from_pos, to_pos, record.entity_id, record.projectile_profile)
			record.last_cooldown = cooldown_now
		if record.is_worker and task == &"gather":
			record.gather_timer += step
			if record.gather_timer >= GATHER_PERIOD:
				record.gather_timer = fmod(record.gather_timer, GATHER_PERIOD)
				var gather_target: Node3D = _resolve_target_entity(unit._task_target_id)
				if gather_target != null and is_instance_valid(gather_target) and VfxEntityReaders.is_resource_node(gather_target):
					_spawn_gather_chips(pos, gather_target, record.entity_id)
		else:
			record.gather_timer = 0.0
		if record.is_healer:
			record.ambient_timer += step
			if record.ambient_timer >= AMBIENT_PERIOD:
				record.ambient_timer = fmod(record.ambient_timer, AMBIENT_PERIOD)
				_spawn_heal_glow(pos + Vector3(0.0, 1.15, 0.0), record.entity_id)
		else:
			record.ambient_timer = 0.0
		record.last_pos = pos


func _record_alive(record: VfxRecords.TrackedEntity, entity: Node3D) -> bool:
	var unit: SkirmishUnitEntity = record.unit_entity
	if unit != null:
		var unit_state: UnitState = unit._state
		return unit_state != null and unit_state._is_alive
	if record.alive_callable.is_valid():
		return bool(record.alive_callable.call())
	return VfxEntityReaders.is_alive(entity)


func _record_health(record: VfxRecords.TrackedEntity, entity: Node3D) -> float:
	var unit: SkirmishUnitEntity = record.unit_entity
	if unit != null:
		var unit_state: UnitState = unit._state
		return unit_state._current_health if unit_state != null else 0.0
	if record.health_callable.is_valid():
		var value: Variant = record.health_callable.call()
		if value is float or value is int:
			return float(value)
		return record.last_health
	return VfxEntityReaders.read_float(entity, &"get_health", record.last_health)


func _record_cooldown(record: VfxRecords.TrackedEntity, entity: Node3D) -> float:
	var unit: SkirmishUnitEntity = record.unit_entity
	if unit != null:
		return unit._attack_cooldown
	if record.cooldown_callable.is_valid():
		var value: Variant = record.cooldown_callable.call()
		if value is float or value is int:
			return float(value)
		return record.last_cooldown
	return VfxEntityReaders.read_float(entity, &"get_attack_cooldown", record.last_cooldown)


func _record_task(record: VfxRecords.TrackedEntity, entity: Node3D) -> StringName:
	var unit: SkirmishUnitEntity = record.unit_entity
	if unit != null:
		return unit._task
	if record.task_callable.is_valid():
		var value: Variant = record.task_callable.call()
		if value is StringName:
			return value as StringName
		if value is String:
			return StringName(value)
		return &""
	return VfxEntityReaders.read_task(entity)


func _record_anchor_visible(record: VfxRecords.TrackedEntity, pos: Vector3, radius: float) -> bool:
	if not _has_visibility_provider:
		record.was_hidden = false
		return true
	if not record.visibility_checked or _clock >= record.next_visibility_check:
		var first_check: bool = not record.visibility_checked
		record.visibility_checked = true
		var stagger: float = VISIBILITY_REFRESH_INTERVAL * float(
			posmod(record.entity_id * 37 + 11, 64)
		) / 64.0
		record.next_visibility_check = _clock + VISIBILITY_REFRESH_INTERVAL + (
			stagger if first_check else 0.0
		)
		record.visible_cached = _is_anchor_visible(pos, radius)
	return record.visible_cached


func _tick_entity(record: VfxRecords.TrackedEntity, step: float, towers: Array[VfxRecords.TowerInfo]) -> void:
	var entity: Node3D = record.entity
	var pos: Vector3 = record.unit_entity.position if record.unit_entity != null else entity.global_position
	if not _record_anchor_visible(record, pos, 2.0 if record.kind == &"unit" else 3.5):
		record.was_hidden = true
		_sync_hidden_baseline(record, entity, pos)
		return
	if record.was_hidden:
		record.was_hidden = false
		_sync_hidden_baseline(record, entity, pos)
	if not _record_alive(record, entity):
		if not record.death_puffed:
			record.death_puffed = true
			record.dead = true
			_spawn_death_puff(pos, record.entity_id)
		record.last_pos = pos
		return

	# Health drops: hit spark + optional tower-shot inference; zero HP = death.
	if record.has_health:
		var health_now: float = _record_health(record, entity)
		if health_now < record.last_health - HEALTH_DROP_EPSILON:
			if health_now <= 0.0 or not _record_alive(record, entity):
				record.dead = true
			else:
				var hurt_y: float = 1.0 if record.kind == &"unit" else 1.2
				_spawn_hit_spark_at(pos + Vector3(0.0, hurt_y, 0.0), COLOR_SPARK, 1.0)
				if record.kind == &"unit":
					_maybe_spawn_tower_shot(entity, pos, towers)
		record.last_health = health_now

	if record.kind == &"unit":
		_tick_unit(record, entity, pos, step)
	else:
		_tick_building(record, entity, pos, step)
	record.last_pos = pos


## Off-screen entities skip the VFX state scan entirely; baselines are synced
## so nothing bursts stale when the camera later reveals the entity.
func _sync_hidden_baseline(record: VfxRecords.TrackedEntity, entity: Node3D, pos: Vector3) -> void:
	record.last_pos = pos
	if record.has_health:
		record.last_health = _record_health(record, entity)
	if record.has_cooldown:
		record.last_cooldown = _record_cooldown(record, entity)
	record.gather_timer = 0.0
	record.ambient_timer = 0.0


func _tick_unit(record: VfxRecords.TrackedEntity, entity: Node3D, pos: Vector3, step: float) -> void:
	var task: StringName = &""
	var unit: SkirmishUnitEntity = record.unit_entity
	if unit != null:
		task = unit._task
	elif record.task_callable.is_valid():
		var raw_task: Variant = record.task_callable.call()
		if raw_task is StringName:
			task = raw_task as StringName
		elif raw_task is String:
			task = StringName(raw_task)
	else:
		task = VfxEntityReaders.read_task(entity)
	if record.has_cooldown and (task == &"attack" or record.last_cooldown > 0.0):
		var cooldown_now: float = record.last_cooldown
		if unit != null:
			cooldown_now = unit._attack_cooldown
		elif record.cooldown_callable.is_valid():
			var raw_cd: Variant = record.cooldown_callable.call()
			if raw_cd is float or raw_cd is int:
				cooldown_now = float(raw_cd)
		if task == &"attack" and cooldown_now > record.last_cooldown + COOLDOWN_JUMP_EPSILON:
			if record.is_ranged:
				var target_id: int = (
					unit._task_target_id if unit != null
					else VfxEntityReaders.read_int(entity, &"get_task_target_id", 0)
				)
				var target: Node3D = _resolve_target_entity(target_id)
				if target != null and is_instance_valid(target) and VfxEntityReaders.is_alive(target):
					var muzzle_height: float = VfxConstants.projectile_muzzle_height(record.projectile_profile)
					var from_pos: Vector3 = pos + Vector3(0.0, muzzle_height, 0.0)
					var to_pos: Vector3 = target.position + Vector3(0.0, 0.8, 0.0)
					_spawn_projectile(from_pos, to_pos, record.entity_id, record.projectile_profile)
		record.last_cooldown = cooldown_now

	if task == &"gather" and record.is_worker:
		if _accumulate_gather_timer(record, step):
			var target_id: int = VfxEntityReaders.read_int(entity, &"get_task_target_id", 0)
			var node: Node3D = _resolve_target_entity(target_id)
			if node != null and is_instance_valid(node) and VfxEntityReaders.is_resource_node(node):
				_spawn_gather_chips(pos, node, record.entity_id)
	else:
		record.gather_timer = 0.0

	if record.is_healer:
		if _accumulate_ambient_timer(record, step):
			_spawn_heal_glow(pos + Vector3(0.0, 1.15, 0.0), record.entity_id)
	else:
		record.ambient_timer = 0.0


func _accumulate_ambient_timer(record: VfxRecords.TrackedEntity, step: float) -> bool:
	record.ambient_timer += step
	if record.ambient_timer >= AMBIENT_PERIOD:
		record.ambient_timer = fmod(record.ambient_timer, AMBIENT_PERIOD)
		return true
	return false


func _accumulate_gather_timer(record: VfxRecords.TrackedEntity, step: float) -> bool:
	record.gather_timer += step
	if record.gather_timer >= GATHER_PERIOD:
		record.gather_timer = fmod(record.gather_timer, GATHER_PERIOD)
		return true
	return false


func _tick_building(record: VfxRecords.TrackedEntity, entity: Node3D, pos: Vector3, step: float) -> void:
	if not VfxEntityReaders.is_constructed(entity):
		return
	if record.is_campfire:
		if _accumulate_ambient_timer(record, step):
			_spawn_campfire_ember(pos + Vector3(0.0, 0.55, 0.0), record.entity_id)
	elif record.is_healing_building:
		if _accumulate_ambient_timer(record, step):
			_spawn_heal_glow(pos + Vector3(0.0, 1.25, 0.0), record.entity_id)
	else:
		record.ambient_timer = 0.0


func _maybe_spawn_tower_shot(
	victim: Node3D, victim_pos: Vector3, towers: Array[VfxRecords.TowerInfo]
) -> void:
	if towers.is_empty():
		return
	var victim_owner: int = VfxEntityReaders.read_owner(victim)
	if victim_owner == 0:
		return
	var best_tower: VfxRecords.TowerInfo = null
	var best_distance: float = INF
	for tower: VfxRecords.TowerInfo in towers:
		if tower.owner == 0 or tower.owner == victim_owner:
			continue
		var reach: float = tower.range + TOWER_RANGE_TOLERANCE
		if reach <= 0.0:
			continue
		if _visibility_provider.is_valid() \
				and not _is_anchor_visible(tower.pos + Vector3(0.0, TOWER_TOP_HEIGHT, 0.0), 2.0):
			continue
		var dx: float = tower.pos.x - victim_pos.x
		var dz: float = tower.pos.z - victim_pos.z
		var distance: float = sqrt(dx * dx + dz * dz)
		if distance <= reach and distance < best_distance:
			best_distance = distance
			best_tower = tower
	if best_tower == null:
		return
	var from_pos: Vector3 = best_tower.pos + Vector3(0.0, TOWER_TOP_HEIGHT, 0.0)
	var to_pos: Vector3 = victim_pos + Vector3(0.0, 0.8, 0.0)
	_spawn_tower_shot(from_pos, to_pos, VfxEntityReaders.read_entity_id(victim))


# --- Effect simulation --------------------------------------------------------

func _tick_effects(step: float) -> void:
	_effect_scratch.clear()
	_effect_scratch.append_array(_effects)
	for effect: VfxRecords.EffectRecord in _effect_scratch:
		if effect == null or not effect.active:
			continue
		effect.age += step
		var t: float = clampf(effect.age / maxf(effect.duration, 0.0001), 0.0, 1.0)
		match effect.behavior:
			&"flight":
				_update_flight(effect, t)
			&"burst":
				_update_burst(effect, t)
			&"puff":
				_update_puff(effect, t)
			&"chip":
				_update_chip(effect, t)
			&"mote":
				_update_mote(effect, t)
		if effect.active and effect.age >= effect.duration - 0.000001:
			_expire_effect(effect)
	_effect_scratch.clear()


func _update_flight(effect: VfxRecords.EffectRecord, t: float) -> void:
	if effect.parts.is_empty():
		_expire_effect(effect)
		return
	var node: MeshInstance3D = effect.parts[0].node
	if node != null and is_instance_valid(node):
		var flight_pos: Vector3 = effect.from.lerp(effect.to, t)
		if effect.arc_height > 0.0:
			flight_pos.y += 4.0 * effect.arc_height * t * (1.0 - t)
		node.position = flight_pos
	if t >= 1.0:
		if effect.spawn_impact:
			_spawn_hit_spark_at(effect.to, effect.impact_color, 0.7)
		_expire_effect(effect)


func _update_burst(effect: VfxRecords.EffectRecord, t: float) -> void:
	var age: float = effect.age
	for part: VfxRecords.PartRecord in effect.parts:
		var node: MeshInstance3D = part.node
		if node == null or not is_instance_valid(node):
			continue
		node.position = part.origin + part.velocity * age + Vector3(0.0, -1.1 * age * age, 0.0)
		node.scale = Vector3.ONE * part.base_scale * (1.0 - 0.35 * t)
		node.transparency = clampf(t, 0.0, 1.0)


func _update_puff(effect: VfxRecords.EffectRecord, t: float) -> void:
	var age: float = effect.age
	for part: VfxRecords.PartRecord in effect.parts:
		var node: MeshInstance3D = part.node
		if node == null or not is_instance_valid(node):
			continue
		node.position = part.origin + part.velocity * age + Vector3(0.0, 0.35 * age, 0.0)
		node.scale = Vector3.ONE * part.base_scale * (0.55 + 1.35 * t)
		node.transparency = clampf(t * 1.05, 0.0, 1.0)


func _update_chip(effect: VfxRecords.EffectRecord, t: float) -> void:
	var age: float = effect.age
	for part: VfxRecords.PartRecord in effect.parts:
		var node: MeshInstance3D = part.node
		if node == null or not is_instance_valid(node):
			continue
		node.position = part.origin + part.velocity * age + Vector3(0.0, -5.0 * age * age, 0.0)
		var spin: float = part.spin
		node.rotation = Vector3(spin * age, spin * 0.6 * age, spin * 0.35 * age)
		node.scale = Vector3.ONE * part.base_scale * (1.0 - 0.35 * t)
		node.transparency = clampf((t - 0.5) / 0.5, 0.0, 1.0)


func _update_mote(effect: VfxRecords.EffectRecord, t: float) -> void:
	var age: float = effect.age
	var alpha_in: float = clampf(t / 0.15, 0.0, 1.0)
	var alpha_out: float = clampf((1.0 - t) / 0.35, 0.0, 1.0)
	var alpha: float = minf(alpha_in, alpha_out)
	for part: VfxRecords.PartRecord in effect.parts:
		var node: MeshInstance3D = part.node
		if node == null or not is_instance_valid(node):
			continue
		var phase: float = part.phase
		var sway: float = part.sway
		node.position = part.origin + part.velocity * age + Vector3(
			sin(age * 4.0 + phase) * sway, 0.0, cos(age * 3.3 + phase) * sway * 0.7
		)
		node.scale = Vector3.ONE * part.base_scale * (0.7 + 0.5 * t)
		node.transparency = 1.0 - alpha * part.alpha_mul


func _expire_effect(effect: VfxRecords.EffectRecord) -> void:
	if not effect.active:
		return
	_effects.erase(effect)
	_destroy_effect(effect)


func _destroy_effect(effect: VfxRecords.EffectRecord) -> void:
	effect.active = false
	_spawner.release_effect(effect)


func _register_effect(effect: VfxRecords.EffectRecord) -> void:
	while _effects.size() >= MAX_ACTIVE_EFFECTS:
		var oldest: VfxRecords.EffectRecord = _effects.pop_front()
		if oldest != null:
			_destroy_effect(oldest)
	_effects.append(effect)
	_spawned_counts[effect.kind] = int(_spawned_counts.get(effect.kind, 0)) + 1
	effect_spawned.emit(effect.kind)


# --- Effect spawn wrappers ----------------------------------------------------

func _spawn_projectile(
	from_pos: Vector3, to_pos: Vector3, seed_id: int, profile: StringName = &"arrow"
) -> void:
	if _tracked.size() > 512 and _effects.size() >= 40:
		return
	_register_effect(_spawner.spawn_projectile(from_pos, to_pos, seed_id, profile))


func _spawn_tower_shot(from_pos: Vector3, to_pos: Vector3, seed_id: int) -> void:
	_register_effect(_spawner.spawn_tower_shot(from_pos, to_pos, seed_id))


func _spawn_hit_spark_at(pos: Vector3, color: Color, scale_mul: float) -> void:
	# Under mass-battle effect pressure, skip transient spark bursts once the
	# pool is busy so projectile visuals and eviction churn stay bounded.
	if _tracked.size() > 512 and _effects.size() >= 18:
		return
	_register_effect(_spawner.spawn_hit_spark_at(pos, color, scale_mul))


func _spawn_death_puff(pos: Vector3, seed_id: int) -> void:
	if _tracked.size() > 512 and _effects.size() >= 48:
		return
	_register_effect(_spawner.spawn_death_puff(pos, seed_id))


func _spawn_gather_chips(worker_pos: Vector3, node: Node3D, seed_id: int) -> void:
	_register_effect(_spawner.spawn_gather_chips(worker_pos, node, seed_id))


func _spawn_heal_glow(pos: Vector3, seed_id: int) -> void:
	_register_effect(_spawner.spawn_heal_glow(pos, seed_id))


func _spawn_campfire_ember(pos: Vector3, seed_id: int) -> void:
	_register_effect(_spawner.spawn_campfire_ember(pos, seed_id))


func _resolve_target_entity(entity_id: int) -> Node3D:
	if entity_id == 0:
		return null
	var record: VfxRecords.TrackedEntity = _tracked.get(entity_id) as VfxRecords.TrackedEntity
	if record != null and not record.dead and is_instance_valid(record.entity):
		return record.entity
	if _world == null or not is_instance_valid(_world):
		return null
	if _world.has_method("get_entity_by_id"):
		var value: Variant = _world.call("get_entity_by_id", entity_id)
		if value is Node3D and is_instance_valid(value as Node3D):
			return value as Node3D
	if _world.has_method("get_selectables"):
		var raw: Variant = _world.call("get_selectables")
		if raw is Array:
			for candidate: Variant in raw as Array:
				if candidate is Node3D and is_instance_valid(candidate as Node3D):
					if VfxEntityReaders.read_entity_id(candidate as Node3D) == entity_id:
						return candidate as Node3D
	return null
