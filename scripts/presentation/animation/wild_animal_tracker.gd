class_name WildAnimalTracker
extends RefCounted
## Presentation-only tracker for wild deer and boar resource nodes.
##
## Owned by [SkirmishAnimationController]; kept in its own class so the
## controller (already near the script-size budget) only delegates. Each wild
## node gets one [WildAnimalAnimator] bound to its visual root. The tracker reads
## authoritative behaviour through defensive `has_method` getters (mode, moving,
## speed ratio, attack pulse/serial, health) and never mutates the entity:
## movement is also derived from position deltas so it works before/without any
## dedicated behaviour hook.
##
## Tracked records survive while their node is valid (carcasses included) and
## retire when freed, invalid or no longer a deer/boar resource node. Hidden
## entities (visibility provider) keep their record but skip animator.advance
## and re-sync baselines so they resume without a catch-up jump. Sheep records
## live in the controller and are untouched.

const KIND_DEER: StringName = &"deer"
const KIND_BOAR: StringName = &"boar"
const WILD_KINDS: Array[StringName] = [&"deer", &"boar"]

const MOVE_EPSILON: float = 0.0005
const TELEPORT_DISTANCE: float = 3.0
const MOVE_HOLD_SECONDS: float = 0.22
const HEALTH_EPSILON: float = 0.0001
const MAX_RATIO: float = 2.5
const VISIBILITY_RADIUS: float = 4.0
## Mirror DeerBehavior.WALK_SPEED / BoarBehavior.WALK_SPEED for the optional
## speed-only fallback when no ratio getter is exposed.
const DEER_BASE_WALK_SPEED: float = 0.85
const BOAR_BASE_WALK_SPEED: float = 0.65

const LOCOMOTION_MODES: Array[StringName] = [&"walk", &"flee", &"charge", &"return"]
const DEER_DEFAULT_RATIOS: Dictionary = {&"walk": 0.85, &"flee": 1.6, &"return": 0.7}
const BOAR_DEFAULT_RATIOS: Dictionary = {&"walk": 0.75, &"charge": 1.55, &"return": 0.7}

## Polled in order; numeric counters trigger on any rise (falling countdown
## values are ignored), booleans trigger on a false -> true edge. Unknown
## methods are skipped. When none exist the animator still auto-cycles its
## lunge while the mode is `attack`.
const ATTACK_SERIAL_METHODS: Array[StringName] = [
	&"get_attack_pulse_count",
	&"get_attack_serial",
	&"get_attack_count",
	&"get_attack_sequence",
	&"get_behavior_attack_serial",
	&"get_boar_attack_serial",
	&"get_attack_pulse_serial",
	&"get_attack_event_count",
	&"get_behavior_attack_count",
	&"get_attack_pulse",
	&"has_attack_pulse",
	&"get_behavior_attack_pulse",
]


class WildRecord:
	extends RefCounted
	var entity: Node3D = null
	var entity_id: int = 0
	var kind: StringName = &""
	var animator: WildAnimalAnimator = null
	var visual_root: Node3D = null
	var bound_root: Node3D = null
	var rebuild_callback: Callable = Callable()
	var rebuild_connected: bool = false
	var last_position: Vector3 = Vector3.ZERO
	var last_yaw: float = 0.0
	var has_pose_baseline: bool = false
	var move_hold: float = 0.0
	var last_health: float = -1.0
	var attack_source: StringName = &""
	var attack_serial: float = -1.0
	var attack_watch: Dictionary = {}
	var strike_pending: bool = false


var _records: Dictionary = {}        # int entity_id -> WildRecord
var _visibility_provider: Callable = Callable()


## Same contract as SkirmishAnimationController.set_visibility_provider:
## `Callable(world_position: Vector3, radius: float) -> bool`, empty to clear.
func set_visibility_provider(provider: Callable) -> void:
	_visibility_provider = provider


func clear_visibility_provider() -> void:
	_visibility_provider = Callable()


## Adds records for every wild deer/boar node in [param candidates] and retires
## records whose node was freed, invalidated or is no longer a wild node.
func refresh(candidates: Array) -> void:
	for candidate: Variant in candidates:
		if candidate is Node3D and is_instance_valid(candidate as Node3D):
			var entity: Node3D = candidate as Node3D
			if is_wild_node(entity):
				_ensure_tracked(entity)
	for entity_id: int in _records.keys():
		var record: WildRecord = _records.get(entity_id) as WildRecord
		if record == null or record.entity == null or not is_instance_valid(record.entity) \
				or not is_wild_node(record.entity) or record.animator == null \
				or not is_instance_valid(record.animator):
			_retire(entity_id)
			continue
		_sync_root(record)


## World harvest-strike hook: marks the hit animal for a short flinch reaction
## on the next advance (purely cosmetic; damage stays authoritative).
func notify_struck(entity_id: int) -> void:
	var record: WildRecord = _records.get(entity_id) as WildRecord
	if record != null:
		record.strike_pending = true


## Wild-only query; sheep records are exposed by the controller's existing
## get_sheep_animator_for(). Null when untracked or the model has no pivots.
func get_animator_for(entity_id: int) -> WildAnimalAnimator:
	var record: WildRecord = _records.get(entity_id) as WildRecord
	if record == null or record.animator == null or not is_instance_valid(record.animator):
		return null
	if record.entity == null or not is_instance_valid(record.entity):
		return null
	return record.animator


## Number of valid deer/boar nodes currently tracked (alive or carcass).
func get_tracked_count() -> int:
	var count: int = 0
	for entity_id: int in _records.keys():
		var record: WildRecord = _records.get(entity_id) as WildRecord
		if record != null and record.entity != null and is_instance_valid(record.entity):
			count += 1
	return count


func get_tracked_ids() -> Array[int]:
	var ids: Array[int] = []
	for entity_id: int in _records.keys():
		var record: WildRecord = _records.get(entity_id) as WildRecord
		if record != null and record.entity != null and is_instance_valid(record.entity):
			ids.append(entity_id)
	ids.sort()
	return ids


func has_entity(entity_id: int) -> bool:
	return _records.has(entity_id)


## Drops a single record immediately (world entity_removed hook).
func retire(entity_id: int) -> void:
	_retire(entity_id)


## Advances every visible wild animator by [param step]. Culled records only
## re-sync their baselines so no stale stride/attack/hit fires on re-entry.
func advance(step: float) -> void:
	if not is_finite(step) or step <= 0.0:
		return
	for entity_id: int in _records.keys():
		var record: WildRecord = _records.get(entity_id) as WildRecord
		if record == null or record.entity == null or not is_instance_valid(record.entity) \
				or not is_wild_node(record.entity) or record.animator == null \
				or not is_instance_valid(record.animator):
			_retire(entity_id)
			continue
		_sync_root(record)
		if not record.animator.is_bound():
			# Carcass swap or pivotless model: stays static; rebuilds re-attach.
			# Still forward the mode so get_mode() reports `carcass`.
			record.animator.advance(step, _read_mode(record.entity), false, 0.0)
			_sync_unbound_baseline(record)
			continue
		if _visibility_provider.is_valid() and not _is_visible(record.entity):
			_sync_hidden_baseline(record)
			continue
		_advance_record(record, step)


## Unbinds all animators and disconnects rebuild hooks (detach/exit).
func detach_all() -> void:
	for entity_id: int in _records.keys():
		var record: WildRecord = _records.get(entity_id) as WildRecord
		_disconnect_record(record)
	_records.clear()


static func is_wild_node(entity: Node) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	if not entity.has_method("get_entity_kind") or not entity.has_method("get_resource_kind"):
		return false
	if StringName(String(entity.call("get_entity_kind"))) != &"resource_node":
		return false
	return WILD_KINDS.has(StringName(String(entity.call("get_resource_kind"))))


func _ensure_tracked(entity: Node3D) -> void:
	var entity_id: int = _read_entity_id(entity)
	if entity_id == 0:
		return
	var existing: WildRecord = _records.get(entity_id) as WildRecord
	if existing != null:
		if existing.entity == entity and existing.animator != null \
				and is_instance_valid(existing.animator):
			return
		_retire(entity_id)
	var record: WildRecord = WildRecord.new()
	record.entity = entity
	record.entity_id = entity_id
	record.kind = StringName(String(entity.call("get_resource_kind")))
	record.animator = WildAnimalAnimator.new()
	_records[entity_id] = record
	if entity.has_signal("visual_rebuilt"):
		var callback: Callable = Callable(self, "_on_visual_rebuilt").bind(entity_id)
		var sig: Signal = Signal(entity, &"visual_rebuilt")
		if not sig.is_connected(callback):
			sig.connect(callback)
			record.rebuild_callback = callback
			record.rebuild_connected = true
	_rebind_record(record, _read_visual_root(entity))


func _retire(entity_id: int) -> void:
	var record: WildRecord = _records.get(entity_id) as WildRecord
	if record == null:
		return
	_records.erase(entity_id)
	_disconnect_record(record)


func _disconnect_record(record: WildRecord) -> void:
	if record == null:
		return
	if record.rebuild_connected and record.rebuild_callback.is_valid() \
			and record.entity != null and is_instance_valid(record.entity):
		var sig: Signal = Signal(record.entity, &"visual_rebuilt")
		if sig.is_connected(record.rebuild_callback):
			sig.disconnect(record.rebuild_callback)
	record.rebuild_connected = false
	record.rebuild_callback = Callable()
	if record.animator != null and is_instance_valid(record.animator):
		record.animator.unbind()
	record.visual_root = null
	record.bound_root = null


func _on_visual_rebuilt(_node: Variant, entity_id: int) -> void:
	var record: WildRecord = _records.get(entity_id) as WildRecord
	if record == null:
		return
	if record.entity == null or not is_instance_valid(record.entity):
		_retire(entity_id)
		return
	# Force a fresh lookup: death swaps replace the pivoted model with a static
	# carcass, so bind fails and the animator stays unbound.
	record.visual_root = null
	_rebind_record(record, _read_visual_root(record.entity))


func _sync_root(record: WildRecord) -> void:
	var root: Node3D = _read_visual_root(record.entity)
	if root == record.visual_root:
		return
	_rebind_record(record, root)


func _rebind_record(record: WildRecord, root: Node3D) -> void:
	record.visual_root = root
	record.bound_root = null
	if record.animator == null or not is_instance_valid(record.animator):
		return
	record.animator.unbind()
	if root == null or not is_instance_valid(root):
		return
	if record.animator.bind(root, record.entity_id, record.kind):
		record.bound_root = root


func _advance_record(record: WildRecord, step: float) -> void:
	var entity: Node3D = record.entity
	var mode: StringName = _read_mode(entity)
	var dead_mode: bool = mode == &"carcass" or mode == &"dead" or mode == &"carried"
	var pos: Vector3 = entity.global_position
	if not _vector_is_finite(pos):
		pos = record.last_position
	var yaw: float = entity.rotation.y
	if entity.has_method("get_behavior_yaw"):
		var behavior_yaw: float = _read_float(entity, &"get_behavior_yaw", NAN)
		if is_finite(behavior_yaw):
			yaw = behavior_yaw
	if not is_finite(yaw):
		yaw = record.last_yaw
	var planar: Vector2 = Vector2(pos.x - record.last_position.x, pos.z - record.last_position.z)
	var distance: float = planar.length()
	var teleported: bool = record.has_pose_baseline and distance > TELEPORT_DISTANCE
	var moved: bool = record.has_pose_baseline and distance > MOVE_EPSILON and not teleported
	var yaw_delta: float = 0.0
	if record.has_pose_baseline and not teleported:
		yaw_delta = wrapf(yaw - record.last_yaw, -PI, PI)
	record.last_position = pos
	record.last_yaw = yaw
	record.has_pose_baseline = true
	if not teleported and _read_bool(entity, &"was_moving_this_tick", false):
		moved = true
	if not dead_mode and mode == &"idle":
		# Generic non-sheep placeholder from the current entity getter.
		mode = _refine_idle_mode(record, mode, moved, teleported)
	var locomotion: bool = LOCOMOTION_MODES.has(mode) and not dead_mode
	if locomotion and moved:
		record.move_hold = MOVE_HOLD_SECONDS
	else:
		record.move_hold = maxf(record.move_hold - step, 0.0)
	var moving: bool = locomotion and record.move_hold > 0.0
	var ratio: float = 0.0
	if moving:
		ratio = _read_speed_ratio(entity, record.kind, mode)
	var health: float = _read_float(entity, &"get_health", -1.0)
	if is_finite(health) and health >= 0.0:
		if record.last_health >= 0.0 and health < record.last_health - HEALTH_EPSILON and not dead_mode:
			record.animator.trigger_hit()
		record.last_health = health
	if dead_mode:
		_reset_attack_tracking(record)
		record.strike_pending = false
	else:
		_poll_attack(record)
		if record.strike_pending:
			record.strike_pending = false
			record.animator.trigger_hit()
	record.animator.advance(step, mode, moving, ratio, yaw_delta if moving else 0.0)


func _poll_attack(record: WildRecord) -> void:
	var entity: Node3D = record.entity
	if record.attack_source != &"":
		if not entity.has_method(record.attack_source):
			_reset_attack_tracking(record)
		else:
			_consume_attack(record, entity.call(record.attack_source))
			return
	for method: StringName in ATTACK_SERIAL_METHODS:
		if not entity.has_method(method):
			continue
		var value: Variant = entity.call(method)
		var previous: Variant = record.attack_watch.get(method)
		record.attack_watch[method] = _attack_numeric(value)
		if previous == null:
			continue
		if _is_attack_value_active(value) and _attack_rose(float(previous), value):
			# Lock onto the first source that actually reports a rising attack.
			# A subclass may inherit the real count getter (always 0) while a
			# more specific fallback getter carries the activity.
			record.attack_source = method
			record.attack_serial = 1.0 if value is bool else float(value)
			record.animator.trigger_attack()
			return


static func _attack_numeric(value: Variant) -> float:
	if value is bool:
		return 1.0 if bool(value) else 0.0
	if value is int or value is float:
		var number: float = float(value)
		return number if is_finite(number) else 0.0
	return 0.0


static func _is_attack_value_active(value: Variant) -> bool:
	if value is bool:
		return bool(value)
	if value is int or value is float:
		var number: float = float(value)
		return is_finite(number) and absf(number) > 0.0001
	return false


static func _attack_rose(previous: float, value: Variant) -> bool:
	if value is bool:
		return previous < 0.5 and bool(value)
	if value is int or value is float:
		var number: float = float(value)
		return is_finite(number) and number > previous + 0.0001
	return false


static func _reset_attack_tracking(record: WildRecord) -> void:
	record.attack_source = &""
	record.attack_serial = -1.0
	record.attack_watch.clear()


func _consume_attack(record: WildRecord, value: Variant) -> void:
	if value is bool:
		var flag: bool = bool(value)
		if not flag:
			record.attack_serial = 0.0
		elif record.attack_serial < 0.5:
			if record.attack_serial >= 0.0:
				record.animator.trigger_attack()
			record.attack_serial = 1.0
		return
	if value is int or value is float:
		var serial: float = float(value)
		if not is_finite(serial):
			return
		if record.attack_serial >= 0.0 and serial > record.attack_serial + 0.0001:
			record.animator.trigger_attack()
		record.attack_serial = serial


func _sync_hidden_baseline(record: WildRecord) -> void:
	record.move_hold = 0.0
	record.strike_pending = false
	_reset_attack_tracking(record)
	var entity: Node3D = record.entity
	var pos: Vector3 = entity.global_position
	if _vector_is_finite(pos):
		record.last_position = pos
		record.last_yaw = entity.rotation.y if is_finite(entity.rotation.y) else record.last_yaw
		record.has_pose_baseline = true
	var health: float = _read_float(entity, &"get_health", -1.0)
	if is_finite(health) and health >= 0.0:
		record.last_health = health


func _sync_unbound_baseline(record: WildRecord) -> void:
	record.move_hold = 0.0
	record.strike_pending = false
	_reset_attack_tracking(record)
	record.has_pose_baseline = false
	var health: float = _read_float(record.entity, &"get_health", -1.0)
	if is_finite(health) and health >= 0.0:
		record.last_health = health


func _is_visible(entity: Node3D) -> bool:
	var center: Vector3 = entity.global_position + Vector3(0.0, 1.4, 0.0)
	var value: Variant = _visibility_provider.call(center, VISIBILITY_RADIUS)
	return bool(value) if value is bool else true


## Fallback for entities whose behaviour getter still returns the generic
## `idle` placeholder: movement implies a locomotion mode (deer always bolt,
## boar walk or charge depending on reported speed). Explicit modes pass through.
static func _refine_idle_mode(
	record: WildRecord, mode: StringName, moved: bool, teleported: bool
) -> StringName:
	if record.kind != KIND_DEER and record.kind != KIND_BOAR:
		return mode
	if not moved or teleported:
		return &"graze"
	if record.kind == KIND_DEER:
		return &"flee"
	var hint: float = _read_float(record.entity, &"get_behavior_speed_ratio", 0.0)
	if hint <= 0.0:
		var speed: float = _read_float(record.entity, &"get_behavior_speed", 0.0)
		hint = speed / BOAR_BASE_WALK_SPEED if speed > 0.0 else 0.0
	return &"charge" if hint > 2.0 else &"walk"


static func _read_mode(entity: Node3D) -> StringName:
	if entity.has_method("is_carcass") and bool(entity.call("is_carcass")):
		return &"carcass"
	if entity.has_method("is_carried") and bool(entity.call("is_carried")):
		return &"carried"
	if entity.has_method("is_alive") and not bool(entity.call("is_alive")):
		return &"carcass"
	if entity.has_method("get_behavior_mode"):
		var raw: String = String(entity.call("get_behavior_mode")).strip_edges()
		if not raw.is_empty():
			return StringName(raw)
	return &"graze"


static func _read_speed_ratio(entity: Node3D, kind: StringName, mode: StringName) -> float:
	var ratio: float = _read_float(entity, &"get_behavior_speed_ratio", 0.0)
	if is_finite(ratio) and ratio > 0.0:
		return clampf(ratio, 0.0, MAX_RATIO)
	var speed: float = _read_float(entity, &"get_behavior_speed", 0.0)
	if is_finite(speed) and speed > 0.0:
		var base_speed: float = DEER_BASE_WALK_SPEED if kind == KIND_DEER else BOAR_BASE_WALK_SPEED
		return clampf(speed / base_speed, 0.0, MAX_RATIO)
	var table: Dictionary = BOAR_DEFAULT_RATIOS if kind == KIND_BOAR else DEER_DEFAULT_RATIOS
	return clampf(float(table.get(mode, 0.0)), 0.0, MAX_RATIO)


static func _read_visual_root(entity: Node) -> Node3D:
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


static func _read_entity_id(entity: Node) -> int:
	if entity.has_method("get_entity_id"):
		var value: Variant = entity.call("get_entity_id")
		if value is int or value is float:
			return int(value)
	var property: Variant = entity.get("entity_id")
	if property is int or property is float:
		return int(property)
	return 0


static func _read_float(source: Object, method: StringName, fallback: float) -> float:
	if source == null or not is_instance_valid(source) or not source.has_method(method):
		return fallback
	var value: Variant = source.call(method)
	if value is float or value is int:
		return float(value)
	return fallback


static func _read_bool(source: Object, method: StringName, fallback: bool) -> bool:
	if source == null or not is_instance_valid(source) or not source.has_method(method):
		return fallback
	var value: Variant = source.call(method)
	return bool(value) if value is bool else fallback


static func _vector_is_finite(value: Vector3) -> bool:
	return is_finite(value.x) and is_finite(value.y) and is_finite(value.z)
