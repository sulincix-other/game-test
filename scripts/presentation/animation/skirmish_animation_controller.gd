class_name SkirmishAnimationController
extends Node
## Presentation-only animation controller for all skirmish units and buildings.
##
## Attaches one [ProceduralAnimator] per selectable combat entity through
## [ProceduralAnimationBinder] and drives every animator deterministically from
## [method advance] (or `_process` when auto-process is enabled). Tracked
## animators always have their own auto-process disabled so the controller is the
## single clock; `advance(delta)` is the only place poses are written.
##
## The controller only reads gameplay state (`get_worker_task`, `is_moving`,
## `get_attack_cooldown`, `get_health`, `is_alive`, task target id) and never
## mutates entity transforms, health, orders or any world state.
signal entity_attached(entity_id: int, animator: ProceduralAnimator)
signal entity_detached(entity_id: int)
const KIND_UNIT: StringName = &"unit"
const KIND_BUILDING: StringName = &"building"
const KIND_ANIMAL: StringName = &"animal"
const SHEEP_WALK_SPEED_RATIO: float = 0.55
const COOLDOWN_JUMP_EPSILON: float = 0.0001
const HEALTH_DROP_EPSILON: float = 0.0001
const SHEEP_TRACKER: GDScript = preload("res://scripts/presentation/animation/sheep_tracker.gd")
const WORKER_SYNC: GDScript = preload("res://scripts/presentation/animation/skirmish_worker_animation_sync.gd")
const RECONCILE_INTERVAL: float = 0.2
const ANIMAL_REFRESH_INTERVAL: float = 1.0
const VISIBILITY_CHECK_INTERVAL: float = 0.5
const HIDDEN_BASELINE_INTERVAL: float = 0.25
class TrackedEntity:
	extends RefCounted
	var entity: Node3D = null
	var entity_id: int = 0
	var animator: ProceduralAnimator = null
	var kind: StringName = &""
	var last_health: float = -1.0
	var last_task: StringName = &""
	var last_cooldown: float = 0.0
	var has_health: bool = false
	var has_cooldown: bool = false
	var dead: bool = false
	var seen_hit_count: int = 0
	var has_tool_kind: bool = false
	var last_tool_kind: StringName = &""
	var has_work_state: bool = false
	var last_work_state: int = WorkerWorkAnimator.State.NONE
	var last_work_target_id: int = -1
	var work_strike_pending: bool = false
	var is_worker_unit: bool = false
	# Cached duck-typed method callables (immutable per entity instance).
	var alive_callable: Callable = Callable()
	var health_callable: Callable = Callable()
	var cooldown_callable: Callable = Callable()
	var task_callable: Callable = Callable()
	var moving_callable: Callable = Callable()
	var target_id_callable: Callable = Callable()
	var attack_range_callable: Callable = Callable()
	# Throttled presentation visibility state.
	var visible_cached: bool = true
	var visibility_checked: bool = false
	var next_visibility_check: float = 0.0
	var next_hidden_baseline: float = 0.0
	var was_hidden: bool = false
	var visual_root: Node3D = null
	var lod_idle: bool = false
	var attack_target_id: int = -1
	var attack_target: Node3D = null
	var attack_target_radius: float = -1.0
	var attack_range: float = 0.0
	var attack_reach_sq: float = 0.0

var _world: Node3D = null
var _tracked: Dictionary = {}        # int entity_id -> TrackedEntity
var _sheep_tracker: SHEEP_TRACKER = null
var _wild_tracker: WildAnimalTracker = null
var _fish_tracker: FishShoalTracker = null
var _world_connections: Array = []   # [Signal, Callable]
var _auto_process: bool = true
var _signal_reconcile: bool = false
var _visibility_provider: Callable = Callable()
var _ambient_animator: BuildingAmbientAnimator = null
var _reconcile_elapsed: float = RECONCILE_INTERVAL
var _animal_refresh_elapsed: float = ANIMAL_REFRESH_INTERVAL
var _clock: float = 0.0
var _candidate_scratch: Array = []
var _seen_scratch: Dictionary = {}
var _tracked_list: Array[TrackedEntity] = []
var _tracked_list_dirty: bool = false
var _world_get_entity_callable: Callable = Callable()
var _target_entity_cache: Dictionary = {}
var _target_radius_cache: Dictionary = {}
func _ready() -> void:
	_sync_process_state()

func _sync_process_state() -> void:
	set_process(_auto_process and _world != null)

func _process(delta: float) -> void:
	advance(delta)

func _exit_tree() -> void:
	detach_all()


## Enables or disables frame-driven playback. Manual [method advance] still works.
func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	_sync_process_state()

func is_auto_processing() -> bool:
	return _auto_process


## Optional presentation hook: `Callable(world_position: Vector3, radius: float) -> bool`.
## While set, tracked entities whose position is reported invisible keep their
## record but skip animator.advance and pulse handling (no accumulated delta, so
## they resume from their current pose without a catch-up jump). Default unset
## keeps the original behavior. Pass an empty Callable to clear.
func set_visibility_provider(provider: Callable) -> void:
	_visibility_provider = provider
	if _wild_tracker != null:
		_wild_tracker.set_visibility_provider(provider)
	if _fish_tracker != null:
		_fish_tracker.set_visibility_provider(provider)
	if _sheep_tracker != null:
		_sheep_tracker.set_visibility_provider(provider)

func clear_visibility_provider() -> void:
	_visibility_provider = Callable()
	if _wild_tracker != null:
		_wild_tracker.clear_visibility_provider()
	if _fish_tracker != null:
		_fish_tracker.clear_visibility_provider()
	if _sheep_tracker != null:
		_sheep_tracker.clear_visibility_provider()

func has_visibility_provider() -> bool:
	return _visibility_provider.is_valid()

func _is_entity_visible(entity: Node3D, kind: StringName) -> bool:
	var center: Vector3 = entity.global_position + Vector3(0.0, 1.4, 0.0)
	var radius: float = 2.0 if kind == KIND_UNIT else 4.0
	var value: Variant = _visibility_provider.call(center, radius)
	if value is bool:
		return bool(value)
	return true

func _record_visible(record: TrackedEntity) -> bool:
	if not _visibility_provider.is_valid():
		record.was_hidden = false
		return true
	if _tracked.size() <= 64:
		record.was_hidden = false
		return _is_entity_visible(record.entity, record.kind)
	var vroot: Node3D = record.visual_root
	if vroot != null and is_instance_valid(vroot) and not vroot.visible:
		record.next_visibility_check = 0.0
		return false
	if not record.visibility_checked or _clock >= record.next_visibility_check:
		record.visibility_checked = true
		record.next_visibility_check = _clock + VISIBILITY_CHECK_INTERVAL
		record.visible_cached = _is_entity_visible(record.entity, record.kind)
	return record.visible_cached


## Keeps gameplay-state baselines current while culled so no stale hit recoil
## or attack pulse fires when the entity becomes visible again.
func _sync_hidden_baseline(record: TrackedEntity, entity: Node3D) -> void:
	if record.has_health:
		record.last_health = _read_float(entity, &"get_health", record.last_health)
	record.last_task = _read_task(entity)
	if record.has_cooldown:
		record.last_cooldown = _read_float(entity, &"get_attack_cooldown", record.last_cooldown)
	if record.animator != null and is_instance_valid(record.animator):
		record.seen_hit_count = record.animator.get_hit_pulse_count()


## Binds the controller to a skirmish world: hooks entity_spawned/entity_removed
## (and unit_trained as a harmless fallback) and attaches animators to every
## selectable already present. Calling configure again detaches first.
func configure(world: Node3D) -> void:
	detach_all()
	if world == null or not is_instance_valid(world):
		return
	_world = world
	_world_get_entity_callable = (
		Callable(world, &"get_entity_by_id") if world.has_method(&"get_entity_by_id") else Callable()
	)
	_connect_world_signal(&"entity_spawned", _on_entity_spawned)
	_connect_world_signal(&"entity_removed", _on_entity_removed)
	_connect_world_signal(&"unit_trained", _on_entity_spawned)
	_connect_world_signal(&"harvest_strike", _on_harvest_strike)
	_signal_reconcile = world.has_signal(&"entity_spawned") and world.has_signal(&"entity_removed")
	refresh_from_world()
	_sync_process_state()


## Detaches every animator (restoring base VisualRoot/limb transforms),
## disconnects world signals and forgets the world.
func detach_all() -> void:
	for entity_id: int in _tracked.keys():
		var record: TrackedEntity = _tracked[entity_id] as TrackedEntity
		if record != null and record.entity != null and is_instance_valid(record.entity):
			ProceduralAnimationBinder.detach(record.entity)
		entity_detached.emit(entity_id)
	_tracked.clear()
	_tracked_list.clear()
	_tracked_list_dirty = false
	_world_get_entity_callable = Callable()
	_clock = 0.0
	_animal_refresh_elapsed = ANIMAL_REFRESH_INTERVAL
	if _ambient_animator != null:
		_ambient_animator.unregister_all()
		_ambient_animator.reset()
	if _sheep_tracker != null:
		_sheep_tracker.detach_all()
	for entry: Variant in _world_connections:
		if entry is Array and (entry as Array).size() == 2:
			var sig: Signal = (entry as Array)[0] as Signal
			var callback: Callable = (entry as Array)[1] as Callable
			var target: Object = sig.get_object()
			if target != null and is_instance_valid(target) and sig.is_connected(callback):
				sig.disconnect(callback)
	_world_connections.clear()
	_world = null
	_signal_reconcile = false
	_reconcile_elapsed = RECONCILE_INTERVAL
	_candidate_scratch.clear()
	_sync_process_state()

func _connect_world_signal(signal_name: StringName, callback: Callable) -> void:
	if _world == null or not is_instance_valid(_world) or not _world.has_signal(signal_name):
		return
	var sig: Signal = Signal(_world, signal_name)
	if not sig.is_connected(callback):
		sig.connect(callback)
		_world_connections.append([sig, callback])

func _on_entity_spawned(entity: Variant) -> void:
	if entity is Node3D and is_instance_valid(entity as Node3D):
		_ensure_tracked(entity as Node3D)
	_animal_refresh_elapsed = ANIMAL_REFRESH_INTERVAL
	_reconcile_elapsed = 999.0

func _on_entity_removed(entity_id: int) -> void:
	_get_sheep_tracker().retire(entity_id)
	if _wild_tracker != null:
		_wild_tracker.retire(entity_id)
	if _fish_tracker != null:
		_fish_tracker.retire(entity_id)
	_ambient_unregister(entity_id)
	var record: TrackedEntity = _tracked.get(entity_id) as TrackedEntity
	if record == null:
		return
	_tracked.erase(entity_id)
	_tracked_list_dirty = true
	# The world queue_frees removed entities right after emitting. Trigger the
	# death topple now and hand the animator back to its own clock so the corpse
	# settles safely whether the node lingers or is freed this frame.
	_clear_record_lod(record)
	if record.animator != null and is_instance_valid(record.animator):
		if record.entity != null and is_instance_valid(record.entity):
			ProceduralAnimationBinder.notify_death(record.entity)
		record.animator.set_auto_process(true)
	entity_detached.emit(entity_id)


# --- Public queries -----------------------------------------------------------

func get_animator_for(entity_id: int) -> ProceduralAnimator:
	var record: TrackedEntity = _tracked.get(entity_id) as TrackedEntity
	if record == null or record.animator == null or not is_instance_valid(record.animator):
		return null
	if record.entity == null or not is_instance_valid(record.entity):
		return null
	return record.animator


func get_tracked_count() -> int:
	var count: int = 0
	for entity_id: int in _tracked.keys():
		var record: TrackedEntity = _tracked[entity_id] as TrackedEntity
		if record != null and record.entity != null and is_instance_valid(record.entity) \
				and record.animator != null and is_instance_valid(record.animator):
			count += 1
	return count


func get_tracked_ids() -> Array[int]:
	var ids: Array[int] = []
	for entity_id: int in _tracked.keys():
		var record: TrackedEntity = _tracked[entity_id] as TrackedEntity
		if record != null and record.entity != null and is_instance_valid(record.entity):
			ids.append(entity_id)
	ids.sort()
	return ids


## Sheep animator bound to a tracked live/carcass sheep node (null if the node
## is not tracked or its model has no animation pivots, e.g. a carcass).
func get_sheep_animator_for(entity_id: int) -> SheepAnimator:
	return _get_sheep_tracker().get_animator_for(entity_id)


## Number of valid sheep nodes currently tracked (alive, carried or carcass).
func get_tracked_animal_count() -> int:
	return _get_sheep_tracker().get_count()


func _get_sheep_tracker() -> SHEEP_TRACKER:
	if _sheep_tracker == null:
		_sheep_tracker = SHEEP_TRACKER.new()
		if _visibility_provider.is_valid():
			_sheep_tracker.set_visibility_provider(_visibility_provider)
	return _sheep_tracker


## Deer/boar animator bound to a tracked wild node (null when untracked; a
## carcass swap can leave a valid but unbound animator, so check is_bound()).
func get_wild_animal_animator_for(entity_id: int) -> WildAnimalAnimator:
	return _get_wild_tracker().get_animator_for(entity_id)


## Number of valid deer/boar nodes currently tracked (alive or carcass). Kept
## apart from get_tracked_animal_count(), which counts sheep only.
func get_tracked_wild_animal_count() -> int:
	return _get_wild_tracker().get_tracked_count()


func _get_wild_tracker() -> WildAnimalTracker:
	if _wild_tracker == null:
		_wild_tracker = WildAnimalTracker.new()
		if _visibility_provider.is_valid():
			_wild_tracker.set_visibility_provider(_visibility_provider)
	return _wild_tracker


## Fish shoal animator bound to a tracked fish resource node (null when
## untracked or its model has no shoal pivots).
func get_fish_shoal_animator_for(entity_id: int) -> FishShoalAnimator:
	return _get_fish_tracker().get_animator_for(entity_id)


## Number of valid fish shoal nodes currently tracked. Kept apart from sheep
## and wild animal counts.
func get_tracked_fish_count() -> int:
	return _get_fish_tracker().get_tracked_count()


func _get_fish_tracker() -> FishShoalTracker:
	if _fish_tracker == null:
		_fish_tracker = FishShoalTracker.new()
		if _visibility_provider.is_valid():
			_fish_tracker.set_visibility_provider(_visibility_provider)
	return _fish_tracker


func get_world() -> Node3D:
	if _world != null and is_instance_valid(_world):
		return _world
	return null


## Ambient animator driving the constructed-building motions (mill sails, banners,
## torches, smoke...). Created lazily; owned by this controller.
func get_ambient_animator() -> BuildingAmbientAnimator:
	if _ambient_animator == null:
		_ambient_animator = BuildingAmbientAnimator.new()
	return _ambient_animator


func _ambient_unregister(entity_id: int) -> void:
	if _ambient_animator != null:
		_ambient_animator.unregister(entity_id)


## Registers (or re-registers after a visual rebuild) the building's primary
## model with the ambient animator. Presentation only; cheap per-tick check.
func _ambient_sync_model(entity: Node3D, entity_id: int) -> void:
	var ambient: BuildingAmbientAnimator = get_ambient_animator()
	var model_root: Node3D = _read_building_model_root(entity)
	if model_root == null:
		return
	if ambient.has_entity(entity_id) and ambient.get_model_root(entity_id) == model_root:
		return
	var building_id: StringName = _read_building_id(entity)
	var model_key: StringName = _read_unit_model_key(entity)
	if ambient.has_entity(entity_id):
		ambient.unregister(entity_id)
	ambient.register(model_root, entity_id, building_id, model_key)
	# Collapse the ~140 static primitive parts into one merged mesh per
	# material after decoration/tagging; ambient motion nodes stay intact.
	StaticModelBatcher.merge_model(
		model_root, "building|%s|%s" % [String(building_id), String(model_key)]
	)
	# Sites and hidden/invalid buildings register inactive so they sit at rest.
	if not _read_bool(entity, &"is_constructed", true) or not entity.is_visible_in_tree():
		ambient.set_entity_active(entity_id, false)


## Reconciles tracked entries with the world's current selectables: attaches
## animators to new units/buildings (ignoring resource nodes) and retires
## entries that vanished from the world without a signal. Safe when the world
## was freed (drops everything).
func refresh_from_world() -> void:
	if _world == null or not is_instance_valid(_world):
		if _world != null:
			_world = null
			_drop_all_records()
		return
	if not _world.has_method("get_selectables"):
		return
	var selectables: Variant = _world.call("get_selectables")
	if not (selectables is Array):
		return
	var seen: Dictionary = _seen_scratch
	seen.clear()
	for candidate: Variant in selectables as Array:
		if not (candidate is Node3D) or not is_instance_valid(candidate as Node3D):
			continue
		var entity: Node3D = candidate as Node3D
		var entity_id: int = _read_entity_id(entity)
		if entity_id == 0:
			continue
		seen[entity_id] = true
		_ensure_tracked(entity)
	for entity_id: int in _tracked.keys():
		if not seen.has(entity_id):
			_retire(entity_id)
	if _tracked.size() > 64 and _animal_refresh_elapsed < ANIMAL_REFRESH_INTERVAL:
		return
	_animal_refresh_elapsed = 0.0
	var nodes_list: Array = []
	if _world.has_method("get_resource_nodes"):
		var nodes_value: Variant = _world.call("get_resource_nodes")
		if nodes_value is Array:
			nodes_list = nodes_value as Array
			_get_fish_tracker().refresh(nodes_list)
	_candidate_scratch.assign(selectables as Array)
	_candidate_scratch.append_array(nodes_list)
	_get_sheep_tracker().refresh(_candidate_scratch)
	_get_wild_tracker().refresh(_candidate_scratch)


func _drop_all_records() -> void:
	for entity_id: int in _tracked.keys():
		var record: TrackedEntity = _tracked[entity_id] as TrackedEntity
		if record != null and record.animator != null and is_instance_valid(record.animator):
			record.animator.set_auto_process(true)
		entity_detached.emit(entity_id)
	_tracked.clear()
	_tracked_list.clear()
	_tracked_list_dirty = false
	if _ambient_animator != null:
		_ambient_animator.unregister_all()
	if _sheep_tracker != null:
		_sheep_tracker.detach_all()


## Retires a tracked entity that left the world without entity_removed.
func _retire(entity_id: int) -> void:
	_ambient_unregister(entity_id)
	var record: TrackedEntity = _tracked.get(entity_id) as TrackedEntity
	if record == null:
		return
	_tracked.erase(entity_id)
	_tracked_list_dirty = true
	_clear_record_lod(record)
	if record.animator != null and is_instance_valid(record.animator):
		if record.entity != null and is_instance_valid(record.entity):
			ProceduralAnimationBinder.notify_death(record.entity)
		record.animator.set_auto_process(true)
	entity_detached.emit(entity_id)

func _ensure_tracked(entity: Node3D) -> void:
	if entity == null or not is_instance_valid(entity):
		return
	var entity_id: int = _read_entity_id(entity)
	if entity_id == 0:
		return
	var existing: TrackedEntity = _tracked.get(entity_id) as TrackedEntity
	if existing != null:
		if existing.entity == entity and existing.animator != null and is_instance_valid(existing.animator):
			if existing.kind == KIND_BUILDING:
				_ambient_sync_model(entity, entity_id)
			return
		# Entity id reused by a different node (e.g. a fresh world): retire old.
		_retire(entity_id)
	var kind: StringName = _classify_entity(entity)
	if kind == &"":
		return
	var variation: Dictionary = {}
	var animator: ProceduralAnimator = null
	if kind == KIND_BUILDING:
		animator = ProceduralAnimationBinder.attach_to_building(entity, false)
	else:
		# Subtle deterministic per-unit visual variation (presentation only).
		var unit_visual_root: Node3D = _read_unit_visual_root(entity)
		if unit_visual_root != null:
			variation = UnitVariation.apply_to_visual_root(
				unit_visual_root, entity_id, _read_unit_model_key(entity)
			)
		animator = ProceduralAnimationBinder.attach_to_unit(entity, false)
		# Keep weapon/offhand/tool kinds in sync with the unit's model profile,
		# including after controller re-attach with an existing animator.
		ProceduralAnimationBinder.sync_equipment_kinds(animator, entity)
	if animator == null or not is_instance_valid(animator):
		return
	if kind == KIND_UNIT and not variation.is_empty():
		animator.set_phase_offset(float(variation.get("phase", 0.0)))
	# Single clock: the controller advances tracked animators in advance().
	animator.set_auto_process(false)
	if kind == KIND_UNIT:
		# Controller owns unit mode/death/health sync; avoid the duplicate binder
		# sync hook work every frame. Buildings keep it for construction mode.
		animator.clear_sync_hook()
	var record: TrackedEntity = TrackedEntity.new()
	record.entity = entity
	record.entity_id = entity_id
	record.animator = animator
	record.kind = kind
	record.visual_root = animator.get_visual_root()
	if entity.has_method("is_alive"):
		record.alive_callable = Callable(entity, &"is_alive")
	if entity.has_method("get_health"):
		record.has_health = true
		record.health_callable = Callable(entity, &"get_health")
		record.last_health = _read_float(entity, &"get_health", 0.0)
	if entity.has_method("get_worker_task"):
		record.task_callable = Callable(entity, &"get_worker_task")
	elif entity.has_method("get_task"):
		record.task_callable = Callable(entity, &"get_task")
	record.last_task = _read_record_task(record)
	if entity.has_method("is_moving"):
		record.moving_callable = Callable(entity, &"is_moving")
	record.has_cooldown = kind == KIND_UNIT and entity.has_method("get_attack_cooldown")
	if record.has_cooldown:
		record.cooldown_callable = Callable(entity, &"get_attack_cooldown")
		record.last_cooldown = _read_float(entity, &"get_attack_cooldown", 0.0)
	if entity.has_method("get_task_target_id"):
		record.target_id_callable = Callable(entity, &"get_task_target_id")
	if entity.has_method("get_attack_range"):
		record.attack_range_callable = Callable(entity, &"get_attack_range")
	record.dead = not _record_alive(record)
	record.seen_hit_count = animator.get_hit_pulse_count()
	record.is_worker_unit = entity.has_method("is_worker") and bool(entity.call("is_worker"))
	_update_worker_tool(record)
	_tracked[entity_id] = record
	_tracked_list_dirty = true
	if kind == KIND_BUILDING:
		_ambient_sync_model(entity, entity_id)
	entity_attached.emit(entity_id, animator)


# --- Deterministic tick -------------------------------------------------------

## Advances every tracked animator by [param delta]. World reconciliation is
## throttled to RECONCILE_INTERVAL (immediate first pass); order per tick:
## validity/death -> mode mapping -> health-drop hit recoil (units only) ->
## attack cooldown-jump pulse -> animator.advance(delta).
func _clear_record_lod(record: TrackedEntity) -> void:
	if record != null and record.lod_idle:
		record.lod_idle = false
		UnitMultiMeshBatch.set_binding_idle_lod(record.visual_root, false, 0)


func _ensure_tracked_list() -> void:
	if not _tracked_list_dirty:
		return
	_tracked_list.clear()
	for record: TrackedEntity in _tracked.values():
		if record != null:
			_tracked_list.append(record)
	_tracked_list_dirty = false


func advance(delta: float) -> void:
	var step: float = maxf(delta, 0.0)
	_clock += step
	_animal_refresh_elapsed += step
	_reconcile_elapsed += step
	# Mass battles reconcile less often: entity_spawned/removed signals already
	# drive attachments, the periodic pass is only a safety net.
	var reconcile_interval: float = 1.0 if _signal_reconcile else RECONCILE_INTERVAL
	if _reconcile_elapsed >= reconcile_interval:
		_reconcile_elapsed = 0.0
		refresh_from_world()
	_ensure_tracked_list()
	var has_provider: bool = _visibility_provider.is_valid()
	var index: int = _tracked_list.size() - 1
	while index >= 0:
		var record: TrackedEntity = _tracked_list[index]
		index -= 1
		if record == null:
			continue
		var entity: Node3D = record.entity
		if entity == null or not is_instance_valid(entity) \
				or record.animator == null or not is_instance_valid(record.animator):
			_ambient_unregister(record.entity_id)
			_tracked.erase(record.entity_id)
			_tracked_list_dirty = true
			entity_detached.emit(record.entity_id)
			continue
		if has_provider and not _record_visible(record):
			record.was_hidden = true
			if record.kind == KIND_BUILDING:
				get_ambient_animator().set_entity_active(record.entity_id, false)
			if _clock >= record.next_hidden_baseline:
				record.next_hidden_baseline = _clock + HIDDEN_BASELINE_INTERVAL
				_sync_hidden_baseline(record, entity)
			continue
		if record.was_hidden:
			record.was_hidden = false
			_sync_hidden_baseline(record, entity)
		_update_record(record, step)
	get_ambient_animator().advance(step)
	_get_sheep_tracker().advance(step)
	_get_wild_tracker().advance(step)
	_get_fish_tracker().advance(step)


func _record_alive(record: TrackedEntity) -> bool:
	if record.alive_callable.is_valid():
		return bool(record.alive_callable.call())
	return _is_alive(record.entity)


func _record_health(record: TrackedEntity, fallback: float) -> float:
	if not record.health_callable.is_valid():
		return fallback
	var value: Variant = record.health_callable.call()
	if value is float or value is int:
		return float(value)
	return fallback


func _record_cooldown(record: TrackedEntity, fallback: float) -> float:
	if not record.cooldown_callable.is_valid():
		return fallback
	var value: Variant = record.cooldown_callable.call()
	if value is float or value is int:
		return float(value)
	return fallback


func _read_record_task(record: TrackedEntity) -> StringName:
	if not record.task_callable.is_valid():
		return &""
	var value: Variant = record.task_callable.call()
	if value is StringName:
		return value as StringName
	if value is String:
		return StringName(value)
	return &""


func _record_is_moving(record: TrackedEntity) -> bool:
	if not record.moving_callable.is_valid():
		return _read_bool(record.entity, &"is_moving", false)
	var value: Variant = record.moving_callable.call()
	return bool(value) if value is bool else false


func _update_record(record: TrackedEntity, step: float) -> void:
	var entity: Node3D = record.entity
	var animator: ProceduralAnimator = record.animator
	if record.kind == KIND_BUILDING:
		_ambient_sync_model(entity, record.entity_id)
	var alive_now: bool = true
	if record.alive_callable.is_valid():
		alive_now = bool(record.alive_callable.call())
	else:
		alive_now = _is_alive(entity)
	if not alive_now:
		if record.kind == KIND_BUILDING:
			get_ambient_animator().set_entity_active(record.entity_id, false)
		ProceduralAnimationBinder.notify_death(entity)
		record.dead = true
		_clear_record_lod(record)
		animator.advance(step)
		return
	# 1. Mode mapping (units only; buildings are fully handled by their binder).
	var task: StringName = &""
	if record.kind == KIND_UNIT:
		if record.task_callable.is_valid():
			var raw_task: Variant = record.task_callable.call()
			if raw_task is StringName or raw_task is String:
				task = StringName(raw_task)
		elif entity.has_method("get_worker_task") or entity.has_method("get_task"):
			var fallback_task: Variant = entity.call("get_worker_task" if entity.has_method("get_worker_task") else "get_task")
			if fallback_task is StringName or fallback_task is String:
				task = StringName(fallback_task)
		if record.is_worker_unit:
			_update_worker_tool(record)
			WORKER_SYNC.update_worker_work_state(self, record)
		var desired: int = ProceduralAnimator.Mode.IDLE
		match task:
			&"gather", &"deliver", &"harvest":
				desired = ProceduralAnimator.Mode.GATHER
			&"build", &"repair":
				desired = ProceduralAnimator.Mode.BUILD
			&"attack":
				desired = ProceduralAnimator.Mode.ATTACK if _is_attack_target_in_reach(record) else ProceduralAnimator.Mode.MOVE
			&"move":
				desired = ProceduralAnimator.Mode.MOVE
			_:
				if record.moving_callable.is_valid():
					var moved_value: Variant = record.moving_callable.call()
					if moved_value is bool and bool(moved_value):
						desired = ProceduralAnimator.Mode.MOVE
				elif _read_bool(entity, &"is_moving", false):
					desired = ProceduralAnimator.Mode.MOVE
		if animator._mode != desired:
			animator.set_mode(desired)
	# 2. Hit recoil fallback (binder health_changed listener usually fires first).
	if record.has_health:
		var health_now: float = record.last_health
		if record.health_callable.is_valid():
			var raw_health: Variant = record.health_callable.call()
			if raw_health is float or raw_health is int:
				health_now = float(raw_health)
		if record.kind != KIND_BUILDING \
				and health_now < record.last_health - HEALTH_DROP_EPSILON and health_now > 0.0:
			var hit_pulses: int = animator._hit_pulse_count
			if hit_pulses == record.seen_hit_count:
				ProceduralAnimationBinder.notify_hit(entity)
			record.seen_hit_count = animator._hit_pulse_count
		elif record.seen_hit_count != animator._hit_pulse_count:
			record.seen_hit_count = animator._hit_pulse_count
		record.last_health = health_now
	# 3. Attack pulse: cooldown jump upward while in the attack task.
	if record.has_cooldown:
		var cooldown_now: float = record.last_cooldown
		if record.cooldown_callable.is_valid():
			var raw_cd: Variant = record.cooldown_callable.call()
			if raw_cd is float or raw_cd is int:
				cooldown_now = float(raw_cd)
		if task == &"attack" and cooldown_now > record.last_cooldown + COOLDOWN_JUMP_EPSILON:
			ProceduralAnimationBinder.notify_attack(entity)
		record.last_cooldown = cooldown_now
		record.last_task = task
	if record.kind == KIND_BUILDING:
		var constructed: bool = _read_bool(entity, &"is_constructed", true)
		get_ambient_animator().set_entity_active(record.entity_id, constructed and entity.is_visible_in_tree())
	animator.advance(step)
	var idle_lod_now: bool = record.kind == KIND_UNIT \
		and animator._mode == ProceduralAnimator.Mode.IDLE \
		and animator._idle_cache_valid and animator._attack_timer <= 0.0 \
		and animator._hit_timer <= 0.0 and animator._pop_timer <= 0.0 \
		and not animator._blender._pending and not animator._blender._active \
		and not animator._ship_mode
	if idle_lod_now != record.lod_idle:
		record.lod_idle = idle_lod_now
		UnitMultiMeshBatch.set_binding_idle_lod(record.visual_root, idle_lod_now, record.entity_id)


## Job-aware worker tool sync (presentation only): reads the worker's live
## task/target/carried/specialization via [WorkerToolRig] and calls
## animator.set_tool_kind only when the resolved kind changed. Non-workers get
## set_tool_kind(&"") once. Without a world the authored tool is left as-is.
func _update_worker_tool(record: TrackedEntity) -> void:
	if _world == null or not is_instance_valid(_world):
		return
	if record.kind != KIND_UNIT or record.animator == null or not is_instance_valid(record.animator):
		return
	var entity: Node3D = record.entity
	if entity == null or not is_instance_valid(entity):
		return
	var kind: StringName = &""
	if record.is_worker_unit:
		kind = WorkerToolRig.resolve_for_unit(entity, _world)
		if kind == &"":
			kind = WorkerToolRules.DEFAULT_TOOL
	if record.has_tool_kind and record.last_tool_kind == kind:
		return
	record.has_tool_kind = true
	record.last_tool_kind = kind
	record.animator.set_tool_kind(kind)


## Forwards world harvest strikes to the matching worker's strike-synced cycle
## (tree chop, animal slaughter). Purely presentation timing.
func _on_harvest_strike(node_id: int, _kind: StringName, _strike_kind: StringName, _hits_done: int, _hits_total: int, _ground_pos: Vector3) -> void:
	WORKER_SYNC.on_harvest_strike(self, node_id)


## Live worker work sub-state sync (presentation only): resolves the worker's
## current activity from read-only getters and pushes it to the animator so
## travel, chop, mine, forage, farm, slaughter, build and carry poses differ
## while GATHER / BUILD modes stay unchanged.
## Presentation-only mode heuristic for skirmish units:
## gather/deliver/harvest -> GATHER, build/repair -> BUILD, attack -> ATTACK
## only inside weapon reach (otherwise MOVE while approaching the target),
## moving -> MOVE, otherwise IDLE.
func _desired_unit_mode(record: TrackedEntity, task: StringName) -> int:
	return _desired_unit_mode_fast(record, task)


func _desired_unit_mode_fast(record: TrackedEntity, task: StringName) -> int:
	if task == &"gather" or task == &"deliver" or task == &"harvest":
		return ProceduralAnimator.Mode.GATHER
	if task == &"build" or task == &"repair":
		return ProceduralAnimator.Mode.BUILD
	if task == &"attack":
		if _is_attack_target_in_reach(record):
			return ProceduralAnimator.Mode.ATTACK
		return ProceduralAnimator.Mode.MOVE
	if task == &"move":
		return ProceduralAnimator.Mode.MOVE
	var moving: bool = false
	if record.moving_callable.is_valid():
		var moved_value: Variant = record.moving_callable.call()
		moving = bool(moved_value) if moved_value is bool else false
	else:
		moving = _read_bool(record.entity, &"is_moving", false)
	if moving:
		return ProceduralAnimator.Mode.MOVE
	return ProceduralAnimator.Mode.IDLE


## True when the entity's current attack-task target lies within weapon reach
## (same planar reach rule the world uses: attack range + target body radius).
## Missing world/target info falls back to true so the strike pose still plays.
func _is_attack_target_in_reach(record: TrackedEntity) -> bool:
	if _world == null or not is_instance_valid(_world):
		return true
	if not record.target_id_callable.is_valid() or not record.attack_range_callable.is_valid():
		return true
	var target_id_value: Variant = record.target_id_callable.call()
	var target_id: int = int(target_id_value) if target_id_value is int or target_id_value is float else 0
	if target_id == 0 or not _world_get_entity_callable.is_valid():
		return true
	var target: Node3D = record.attack_target
	if target_id != record.attack_target_id or target == null or not is_instance_valid(target):
		target = _target_entity_cache.get(target_id) as Node3D
		if target == null or not is_instance_valid(target):
			var target_value: Variant = _world_get_entity_callable.call(target_id)
			if not (target_value is Node3D) or not is_instance_valid(target_value as Node3D):
				record.attack_target_id = -1
				record.attack_target = null
				return true
			target = target_value as Node3D
			if _target_entity_cache.size() > 512:
				_target_entity_cache.clear()
			_target_entity_cache[target_id] = target
		record.attack_target_id = target_id
		record.attack_target = target
		var range_value: Variant = record.attack_range_callable.call()
		record.attack_range = float(range_value) if range_value is float or range_value is int else 0.0
		var target_id_key: int = target.get_instance_id()
		var body_radius: float = float(_target_radius_cache.get(target_id_key, -1.0))
		if body_radius < 0.0:
			body_radius = _read_target_body_radius(target)
			if _target_radius_cache.size() > 1024:
				_target_radius_cache.clear()
			_target_radius_cache[target_id_key] = body_radius
		var reach: float = record.attack_range + body_radius
		record.attack_reach_sq = reach * reach
	var entity: Node3D = record.entity
	var dx: float = entity.global_position.x - target.global_position.x
	var dz: float = entity.global_position.z - target.global_position.z
	return dx * dx + dz * dz <= record.attack_reach_sq


static func _read_target_body_radius(target: Node3D) -> float:
	if target.has_method("get_footprint_radius"):
		return _read_float(target, &"get_footprint_radius", 0.35)
	if target.has_method("get_resource_kind"):
		return _read_float(target, &"get_selection_radius", 0.7) * 0.5
	return 0.35


# --- Duck-typed readers -------------------------------------------------------

static func _classify_entity(entity: Node3D) -> StringName:
	if entity.has_method("get_entity_kind"):
		var kind: StringName = StringName(entity.call("get_entity_kind"))
		if kind == KIND_UNIT or kind == KIND_BUILDING:
			return kind
		return &""
	if entity.has_method("get_worker_task") or entity.has_method("is_moving"):
		return KIND_UNIT
	if entity.has_method("is_constructed") or entity.has_method("get_construction_progress"):
		return KIND_BUILDING
	return &""


static func _read_unit_visual_root(entity: Node) -> Node3D:
	if entity == null or not is_instance_valid(entity):
		return null
	if entity.has_method("get_visual_root"):
		var value: Variant = entity.call("get_visual_root")
		if value is Node3D and is_instance_valid(value as Node3D):
			return value as Node3D
	var child: Node = entity.get_node_or_null("VisualRoot")
	if child is Node3D and is_instance_valid(child):
		return child as Node3D
	return null


static func _read_unit_model_key(entity: Node) -> StringName:
	if entity == null or not is_instance_valid(entity):
		return &"unit"
	if entity.has_method("get_model_key"):
		var value: Variant = entity.call("get_model_key")
		if value != null and not String(str(value)).is_empty():
			return StringName(str(value))
	var definition: Variant = entity.get("definition")
	if definition is Object and is_instance_valid(definition as Object):
		var model_key: Variant = (definition as Object).get("model_key")
		if model_key != null and not String(str(model_key)).is_empty():
			return StringName(str(model_key))
	return &"unit"


## Finished model root of a building (primary factory model under VisualRoot).
static func _read_building_model_root(entity: Node) -> Node3D:
	if entity == null or not is_instance_valid(entity):
		return null
	if entity.has_method("get_primary_model"):
		var value: Variant = entity.call("get_primary_model")
		if value is Node3D and is_instance_valid(value as Node3D):
			return value as Node3D
	var visual_root: Node3D = _read_unit_visual_root(entity)
	if visual_root == null:
		return null
	for child: Node in visual_root.get_children():
		if child is Node3D and is_instance_valid(child as Node3D) and String(child.name) != "Foundation":
			return child as Node3D
	return null


## Data id of a building entity's definition (empty for non-buildings).
static func _read_building_id(entity: Node) -> StringName:
	if entity == null or not is_instance_valid(entity):
		return &""
	var definition: Variant = entity.get("definition")
	if definition is Object and is_instance_valid(definition as Object):
		var id_value: Variant = (definition as Object).get("building_id")
		if id_value != null and not String(str(id_value)).is_empty():
			return StringName(str(id_value))
	return &""


static func _read_entity_id(entity: Node) -> int:
	if entity.has_method("get_entity_id"):
		var value: Variant = entity.call("get_entity_id")
		if value is int or value is float:
			return int(value)
	var property: Variant = entity.get("entity_id")
	if property is int or property is float:
		return int(property)
	return 0


static func _read_task(entity: Node) -> StringName:
	var value: Variant = null
	if entity.has_method("get_worker_task"):
		value = entity.call("get_worker_task")
	elif entity.has_method("get_task"):
		value = entity.call("get_task")
	if value is StringName:
		return value as StringName
	if value is String:
		return StringName(value)
	return &""


static func _is_alive(entity: Node) -> bool:
	if entity.has_method("is_alive"):
		return bool(entity.call("is_alive"))
	if entity.has_method("get_state"):
		var state: Variant = entity.call("get_state")
		if state is Object and is_instance_valid(state as Object) and (state as Object).has_method("is_alive"):
			return bool((state as Object).call("is_alive"))
	return true


static func _read_float(source: Object, method: StringName, fallback: float) -> float:
	if source == null or not is_instance_valid(source) or not source.has_method(method):
		return fallback
	var value: Variant = source.call(method)
	if value is float or value is int:
		return float(value)
	return fallback


static func _read_int(source: Object, method: StringName, fallback: int) -> int:
	if source == null or not is_instance_valid(source) or not source.has_method(method):
		return fallback
	var value: Variant = source.call(method)
	if value is int or value is float:
		return int(value)
	return fallback


static func _read_bool(source: Object, method: StringName, fallback: bool) -> bool:
	if source == null or not is_instance_valid(source) or not source.has_method(method):
		return fallback
	var value: Variant = source.call(method)
	return bool(value) if value is bool else fallback
