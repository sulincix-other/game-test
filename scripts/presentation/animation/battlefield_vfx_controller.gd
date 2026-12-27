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

const MAX_ACTIVE_EFFECTS: int = 96
const PARTICLE_SHADER_PATH: String = "res://scripts/presentation/effects/vfx_particle.gdshader"
const KIND_PROJECTILE: StringName = &"projectile"
const KIND_TOWER_SHOT: StringName = &"tower_shot"
const KIND_HIT_SPARK: StringName = &"hit_spark"
const KIND_DEATH_PUFF: StringName = &"death_puff"
const KIND_GATHER_CHIP: StringName = &"gather_chip"
const KIND_HEAL_GLOW: StringName = &"heal_glow"
const KIND_CAMPFIRE_EMBER: StringName = &"campfire_ember"

const GATHER_PERIOD: float = 0.45
const AMBIENT_PERIOD: float = 1.2
const ARROW_MIN_DURATION: float = 0.12
const ARROW_MAX_DURATION: float = 0.18
const HIT_SPARK_DURATION: float = 0.24
const DEATH_PUFF_DURATION: float = 0.4
const GATHER_CHIP_DURATION: float = 0.35
const HEAL_MOTE_DURATION: float = 1.0
const EMBER_DURATION: float = 1.1
const COOLDOWN_JUMP_EPSILON: float = 0.0001
const HEALTH_DROP_EPSILON: float = 0.0001
const TOWER_TOP_HEIGHT: float = 3.8
const TOWER_RANGE_TOLERANCE: float = 0.05

const RANGED_UNIT_IDS: Array[StringName] = [
	&"unit.archer", &"unit.crossbowman", &"unit.skirmisher",
	&"unit.longbowman", &"unit.ballista",
]

const COLOR_ARROW: Color = Color(1.0, 0.88, 0.6, 1.0)
const COLOR_BOLT: Color = Color(0.72, 0.9, 1.0, 1.0)
const COLOR_SPARK: Color = Color(1.0, 0.8, 0.42, 1.0)
const COLOR_BOLT_SPARK: Color = Color(0.78, 0.93, 1.0, 1.0)
const COLOR_DUST: Color = Color(0.78, 0.73, 0.64, 1.0)
const COLOR_WOOD: Color = Color(0.72, 0.48, 0.24, 1.0)
const COLOR_STONE: Color = Color(0.68, 0.72, 0.76, 1.0)
const COLOR_GOLD: Color = Color(1.0, 0.82, 0.3, 1.0)
const COLOR_HEAL: Color = Color(0.55, 1.0, 0.68, 1.0)
const COLOR_EMBER: Color = Color(1.0, 0.55, 0.2, 1.0)
const COLOR_SMOKE: Color = Color(0.58, 0.55, 0.5, 1.0)


class EffectRecord:
	extends RefCounted
	var active: bool = true
	var kind: StringName = &""
	var behavior: StringName = &"burst"
	var root: Node3D = null
	var parts: Array[Dictionary] = []
	var age: float = 0.0
	var duration: float = 0.2
	var from: Vector3 = Vector3.ZERO
	var to: Vector3 = Vector3.ZERO
	var spawn_impact: bool = false
	var impact_color: Color = Color.WHITE


class TrackedEntity:
	extends RefCounted
	var entity: Node3D = null
	var entity_id: int = 0
	var kind: StringName = &""          # "unit" or "building"
	var last_health: float = -1.0
	var has_health: bool = false
	var last_cooldown: float = 0.0
	var has_cooldown: bool = false
	var dead: bool = false
	var death_puffed: bool = false
	var last_pos: Vector3 = Vector3.ZERO
	var gather_timer: float = 0.0
	var ambient_timer: float = 0.0


var _world: Node3D = null
var _tracked: Dictionary = {}          # int entity_id -> TrackedEntity
var _world_connections: Array = []     # [Signal, Callable]
var _effects: Array[EffectRecord] = []
var _spawned_counts: Dictionary = {}   # StringName -> int
var _materials: Dictionary = {}
var _meshes: Dictionary = {}
var _particle_shader: Shader = null
var _container: Node3D = null
var _auto_process: bool = true
var _serial: int = 0
var _visibility_provider: Callable = Callable()


func _ready() -> void:
	set_process(_auto_process)


func _process(delta: float) -> void:
	advance(delta)


func _exit_tree() -> void:
	clear_effects()
	detach()


## Enables or disables frame-driven [method advance]. Manual calls still work.
func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	set_process(enabled)


func is_auto_processing() -> bool:
	return _auto_process


## Optional presentation hook: `Callable(world_position: Vector3, radius: float) -> bool`.
## While set, new effects are not spawned at invisible anchors and state scans
## for invisible entities are skipped (existing effects still advance/fade).
## Default unset keeps the original behavior. Pass an empty Callable to clear.
func set_visibility_provider(provider: Callable) -> void:
	_visibility_provider = provider


func clear_visibility_provider() -> void:
	_visibility_provider = Callable()


func has_visibility_provider() -> bool:
	return _visibility_provider.is_valid()


func _is_anchor_visible(position: Vector3, radius: float = 2.0) -> bool:
	if not _visibility_provider.is_valid():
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
	_refresh_from_world()


## Disconnects world signals, drops tracking and clears active effects and
## spawn counters. Active effects are discarded without gameplay side effects.
func detach() -> void:
	_disconnect_world_signals()
	_world = null
	_tracked.clear()
	clear_effects()
	_spawned_counts.clear()
	_serial = 0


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
	for effect: EffectRecord in _effects:
		if effect.active and not kinds.has(effect.kind):
			kinds.append(effect.kind)
	kinds.sort()
	return kinds


## Lifetime number of effects spawned for [param kind] since configure/detach.
func get_total_spawned(kind: StringName) -> int:
	return int(_spawned_counts.get(kind, 0))


## Frees all active effects immediately; lifetime spawn counters are preserved.
func clear_effects() -> void:
	for effect: EffectRecord in _effects:
		_destroy_effect(effect)
	_effects.clear()


# --- Deterministic tick -------------------------------------------------------

## Reads current world/entity state, spawns event effects and advances all
## active effects by [param delta]. Ordering is stable (sorted entity ids) so
## identical scripted sequences produce identical spawn counters.
func advance(delta: float) -> void:
	var step: float = maxf(delta, 0.0)
	if step <= 0.0:
		return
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
		return
	if _world == null:
		return
	if not _world.has_method("get_selectables"):
		return
	var raw: Variant = _world.call("get_selectables")
	if not (raw is Array):
		return
	var seen: Dictionary = {}
	for candidate: Variant in raw as Array:
		if not (candidate is Node3D) or not is_instance_valid(candidate as Node3D):
			continue
		var entity: Node3D = candidate as Node3D
		var entity_id: int = _read_entity_id(entity)
		if entity_id == 0:
			continue
		seen[entity_id] = true
		var existing: TrackedEntity = _tracked.get(entity_id) as TrackedEntity
		if existing != null and existing.entity == entity and is_instance_valid(existing.entity):
			continue
		if existing != null:
			_tracked.erase(entity_id)
		_track_entity(entity, entity_id)
	for entity_id: int in _tracked.keys():
		var record: TrackedEntity = _tracked.get(entity_id) as TrackedEntity
		if record == null:
			_tracked.erase(entity_id)
			continue
		if is_instance_valid(record.entity) and seen.has(entity_id):
			continue
		_tracked.erase(entity_id)
		if not record.death_puffed:
			record.death_puffed = true
			var pos: Vector3 = _entity_position(record.entity) if is_instance_valid(record.entity) else record.last_pos
			if _is_anchor_visible(pos, 2.0):
				_spawn_death_puff(pos, entity_id)


func _refresh_from_world() -> void:
	_reconcile_world()


func _track_entity(entity: Node3D, entity_id: int) -> void:
	var kind: StringName = _classify_entity(entity)
	if kind == &"":
		return
	var record: TrackedEntity = TrackedEntity.new()
	record.entity = entity
	record.entity_id = entity_id
	record.kind = kind
	record.has_health = entity.has_method("get_health")
	if record.has_health:
		record.last_health = _read_float(entity, &"get_health", 0.0)
	record.has_cooldown = kind == &"unit" and entity.has_method("get_attack_cooldown")
	if record.has_cooldown:
		record.last_cooldown = _read_float(entity, &"get_attack_cooldown", 0.0)
	record.last_pos = _entity_position(entity)
	record.dead = not _is_alive(entity)
	if record.dead:
		record.death_puffed = true
	_tracked[entity_id] = record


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
	var entity_id: int = _read_entity_id(node)
	if entity_id == 0:
		return
	var existing: TrackedEntity = _tracked.get(entity_id) as TrackedEntity
	if existing != null and existing.entity == node and is_instance_valid(existing.entity):
		return
	_track_entity(node, entity_id)


func _on_entity_removed(entity_id: int) -> void:
	var record: TrackedEntity = _tracked.get(entity_id) as TrackedEntity
	if record == null:
		return
	_tracked.erase(entity_id)
	if record.death_puffed:
		return
	record.death_puffed = true
	var pos: Vector3 = record.last_pos
	if is_instance_valid(record.entity):
		pos = _entity_position(record.entity)
	if _is_anchor_visible(pos, 2.0):
		_spawn_death_puff(pos, entity_id)


func _tick_tracked(step: float) -> void:
	var towers: Array[Dictionary] = []
	var ids: Array[int] = []
	for raw_id: Variant in _tracked.keys():
		ids.append(int(raw_id))
	ids.sort()
	for entity_id: int in ids:
		var record: TrackedEntity = _tracked.get(entity_id) as TrackedEntity
		if record != null and record.kind == &"building" and is_instance_valid(record.entity):
			if _is_alive(record.entity) and _is_constructed(record.entity) and _is_tower(record.entity):
				towers.append({
					"pos": _entity_position(record.entity),
					"owner": _read_owner(record.entity),
					"range": _building_attack_range(record.entity),
				})
	for entity_id: int in ids:
		var record: TrackedEntity = _tracked.get(entity_id) as TrackedEntity
		if record == null:
			continue
		if not is_instance_valid(record.entity):
			_tracked.erase(entity_id)
			if not record.death_puffed:
				record.death_puffed = true
				if _is_anchor_visible(record.last_pos, 2.0):
					_spawn_death_puff(record.last_pos, entity_id)
			continue
		_tick_entity(record, step, towers)


func _tick_entity(record: TrackedEntity, step: float, towers: Array[Dictionary]) -> void:
	var entity: Node3D = record.entity
	var pos: Vector3 = _entity_position(entity)
	if _visibility_provider.is_valid() and not _is_anchor_visible(pos, 2.0 if record.kind == &"unit" else 3.5):
		_sync_hidden_baseline(record, entity, pos)
		return
	if not _is_alive(entity):
		if not record.death_puffed:
			record.death_puffed = true
			record.dead = true
			_spawn_death_puff(pos, record.entity_id)
		record.last_pos = pos
		return

	# Health drops: hit spark + optional tower-shot inference; zero HP = death.
	if record.has_health:
		var health_now: float = _read_float(entity, &"get_health", record.last_health)
		if health_now < record.last_health - HEALTH_DROP_EPSILON:
			if health_now <= 0.0 or not _is_alive(entity):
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
func _sync_hidden_baseline(record: TrackedEntity, entity: Node3D, pos: Vector3) -> void:
	record.last_pos = pos
	if record.has_health:
		record.last_health = _read_float(entity, &"get_health", record.last_health)
	if record.has_cooldown:
		record.last_cooldown = _read_float(entity, &"get_attack_cooldown", record.last_cooldown)
	record.gather_timer = 0.0
	record.ambient_timer = 0.0


func _tick_unit(record: TrackedEntity, entity: Node3D, pos: Vector3, step: float) -> void:
	var task: StringName = _read_task(entity)
	if record.has_cooldown:
		var cooldown_now: float = _read_float(entity, &"get_attack_cooldown", record.last_cooldown)
		if task == &"attack" and cooldown_now > record.last_cooldown + COOLDOWN_JUMP_EPSILON:
			if _is_ranged_unit(entity):
				var target_id: int = _read_int(entity, &"get_task_target_id", 0)
				var target: Node3D = _resolve_target_entity(target_id)
				if target != null and is_instance_valid(target) and _is_alive(target):
					var from_pos: Vector3 = pos + Vector3(0.0, 1.0, 0.0)
					var to_pos: Vector3 = _entity_position(target) + Vector3(0.0, 0.8, 0.0)
					_spawn_projectile(from_pos, to_pos, record.entity_id)
		record.last_cooldown = cooldown_now

	if task == &"gather" and _is_worker(entity):
		record.gather_timer += step
		if record.gather_timer >= GATHER_PERIOD:
			record.gather_timer = fmod(record.gather_timer, GATHER_PERIOD)
			var target_id: int = _read_int(entity, &"get_task_target_id", 0)
			var node: Node3D = _resolve_target_entity(target_id)
			if node != null and is_instance_valid(node) and _is_resource_node(node):
				_spawn_gather_chips(pos, node, record.entity_id)
	else:
		record.gather_timer = 0.0

	if _is_healer_unit(entity):
		record.ambient_timer += step
		if record.ambient_timer >= AMBIENT_PERIOD:
			record.ambient_timer = fmod(record.ambient_timer, AMBIENT_PERIOD)
			_spawn_heal_glow(pos + Vector3(0.0, 1.15, 0.0), record.entity_id)
	else:
		record.ambient_timer = 0.0


func _tick_building(record: TrackedEntity, entity: Node3D, pos: Vector3, step: float) -> void:
	if not _is_constructed(entity):
		return
	if _is_campfire(entity):
		record.ambient_timer += step
		if record.ambient_timer >= AMBIENT_PERIOD:
			record.ambient_timer = fmod(record.ambient_timer, AMBIENT_PERIOD)
			_spawn_campfire_ember(pos + Vector3(0.0, 0.55, 0.0), record.entity_id)
	elif _is_healing_building(entity):
		record.ambient_timer += step
		if record.ambient_timer >= AMBIENT_PERIOD:
			record.ambient_timer = fmod(record.ambient_timer, AMBIENT_PERIOD)
			_spawn_heal_glow(pos + Vector3(0.0, 1.25, 0.0), record.entity_id)
	else:
		record.ambient_timer = 0.0


func _maybe_spawn_tower_shot(victim: Node3D, victim_pos: Vector3, towers: Array[Dictionary]) -> void:
	if towers.is_empty():
		return
	var victim_owner: int = _read_owner(victim)
	if victim_owner == 0:
		return
	var best_tower: Dictionary = {}
	var best_distance: float = INF
	for tower: Dictionary in towers:
		var tower_owner: int = int(tower.get("owner", 0))
		if tower_owner == 0 or tower_owner == victim_owner:
			continue
		var tower_pos: Vector3 = tower.get("pos", Vector3.ZERO)
		var reach: float = float(tower.get("range", 0.0)) + TOWER_RANGE_TOLERANCE
		if reach <= 0.0:
			continue
		if _visibility_provider.is_valid() \
				and not _is_anchor_visible(tower_pos + Vector3(0.0, TOWER_TOP_HEIGHT, 0.0), 2.0):
			continue
		var distance: float = Vector2(tower_pos.x - victim_pos.x, tower_pos.z - victim_pos.z).length()
		if distance <= reach and distance < best_distance:
			best_distance = distance
			best_tower = tower
	if best_tower.is_empty():
		return
	var tower_origin: Vector3 = best_tower.get("pos", Vector3.ZERO)
	var from_pos: Vector3 = tower_origin + Vector3(0.0, TOWER_TOP_HEIGHT, 0.0)
	var to_pos: Vector3 = victim_pos + Vector3(0.0, 0.8, 0.0)
	_spawn_tower_shot(from_pos, to_pos, _read_entity_id(victim))


# --- Effect simulation --------------------------------------------------------

func _tick_effects(step: float) -> void:
	var snapshot: Array[EffectRecord] = _effects.duplicate()
	for effect: EffectRecord in snapshot:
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


func _update_flight(effect: EffectRecord, t: float) -> void:
	if effect.parts.is_empty():
		_expire_effect(effect)
		return
	var node: MeshInstance3D = effect.parts[0]["node"] as MeshInstance3D
	if node != null and is_instance_valid(node):
		node.position = effect.from.lerp(effect.to, t)
		node.transparency = 0.0
	if t >= 1.0:
		if effect.spawn_impact:
			_spawn_hit_spark_at(effect.to, effect.impact_color, 0.7)
		_expire_effect(effect)


func _update_burst(effect: EffectRecord, t: float) -> void:
	var age: float = effect.age
	for part: Dictionary in effect.parts:
		var node: MeshInstance3D = part["node"] as MeshInstance3D
		if node == null or not is_instance_valid(node):
			continue
		var origin: Vector3 = part["origin"]
		var velocity: Vector3 = part["velocity"]
		node.position = origin + velocity * age + Vector3(0.0, -1.1 * age * age, 0.0)
		var base_scale: float = float(part["base_scale"])
		node.scale = Vector3.ONE * base_scale * (1.0 - 0.35 * t)
		node.transparency = clampf(t, 0.0, 1.0)


func _update_puff(effect: EffectRecord, t: float) -> void:
	var age: float = effect.age
	for part: Dictionary in effect.parts:
		var node: MeshInstance3D = part["node"] as MeshInstance3D
		if node == null or not is_instance_valid(node):
			continue
		var origin: Vector3 = part["origin"]
		var velocity: Vector3 = part["velocity"]
		node.position = origin + velocity * age + Vector3(0.0, 0.35 * age, 0.0)
		var base_scale: float = float(part["base_scale"])
		node.scale = Vector3.ONE * base_scale * (0.55 + 1.35 * t)
		node.transparency = clampf(t * 1.05, 0.0, 1.0)


func _update_chip(effect: EffectRecord, t: float) -> void:
	var age: float = effect.age
	for part: Dictionary in effect.parts:
		var node: MeshInstance3D = part["node"] as MeshInstance3D
		if node == null or not is_instance_valid(node):
			continue
		var origin: Vector3 = part["origin"]
		var velocity: Vector3 = part["velocity"]
		node.position = origin + velocity * age + Vector3(0.0, -5.0 * age * age, 0.0)
		var spin: float = float(part["spin"])
		node.rotation = Vector3(spin * age, spin * 0.6 * age, spin * 0.35 * age)
		var base_scale: float = float(part["base_scale"])
		node.scale = Vector3.ONE * base_scale * (1.0 - 0.35 * t)
		node.transparency = clampf((t - 0.5) / 0.5, 0.0, 1.0)


func _update_mote(effect: EffectRecord, t: float) -> void:
	var age: float = effect.age
	var alpha_in: float = clampf(t / 0.15, 0.0, 1.0)
	var alpha_out: float = clampf((1.0 - t) / 0.35, 0.0, 1.0)
	var alpha: float = minf(alpha_in, alpha_out)
	for part: Dictionary in effect.parts:
		var node: MeshInstance3D = part["node"] as MeshInstance3D
		if node == null or not is_instance_valid(node):
			continue
		var origin: Vector3 = part["origin"]
		var velocity: Vector3 = part["velocity"]
		var phase: float = float(part["phase"])
		var sway: float = float(part["sway"])
		node.position = origin + velocity * age + Vector3(
			sin(age * 4.0 + phase) * sway, 0.0, cos(age * 3.3 + phase) * sway * 0.7
		)
		var base_scale: float = float(part["base_scale"])
		node.scale = Vector3.ONE * base_scale * (0.7 + 0.5 * t)
		node.transparency = 1.0 - alpha * float(part["alpha_mul"])


func _expire_effect(effect: EffectRecord) -> void:
	if not effect.active:
		return
	_effects.erase(effect)
	_destroy_effect(effect)


func _destroy_effect(effect: EffectRecord) -> void:
	effect.active = false
	if effect.root != null and is_instance_valid(effect.root):
		var parent: Node = effect.root.get_parent()
		if parent != null:
			parent.remove_child(effect.root)
		effect.root.queue_free()
	effect.root = null
	effect.parts.clear()


func _register_effect(effect: EffectRecord) -> void:
	while _effects.size() >= MAX_ACTIVE_EFFECTS:
		var oldest: EffectRecord = _effects.pop_front()
		if oldest != null:
			_destroy_effect(oldest)
	_effects.append(effect)
	_spawned_counts[effect.kind] = int(_spawned_counts.get(effect.kind, 0)) + 1
	effect_spawned.emit(effect.kind)


# --- Effect spawners ----------------------------------------------------------

func _next_serial() -> int:
	_serial += 1
	return _serial


func _spawn_projectile(from_pos: Vector3, to_pos: Vector3, seed_id: int) -> void:
	_spawn_flight(KIND_PROJECTILE, &"arrow", COLOR_ARROW, COLOR_ARROW, from_pos, to_pos, seed_id)


func _spawn_tower_shot(from_pos: Vector3, to_pos: Vector3, seed_id: int) -> void:
	_spawn_flight(KIND_TOWER_SHOT, &"bolt", COLOR_BOLT, COLOR_BOLT_SPARK, from_pos, to_pos, seed_id)


func _spawn_flight(
	kind: StringName, shape: StringName, color: Color, impact_color: Color,
	from_pos: Vector3, to_pos: Vector3, seed_id: int
) -> void:
	var effect: EffectRecord = EffectRecord.new()
	effect.kind = kind
	effect.behavior = &"flight"
	effect.from = from_pos
	effect.to = to_pos
	var distance: float = from_pos.distance_to(to_pos)
	effect.duration = clampf(0.11 + distance * 0.006, ARROW_MIN_DURATION, ARROW_MAX_DURATION)
	effect.spawn_impact = true
	effect.impact_color = impact_color
	effect.root = _new_effect_root(kind)
	var direction: Vector3 = to_pos - from_pos
	if direction.length_squared() < 0.000001:
		direction = Vector3(0.0, 0.0, 1.0)
	else:
		direction = direction.normalized()
	var part: Dictionary = _add_part(effect, shape, color, from_pos, 1.0)
	var node: MeshInstance3D = part["node"] as MeshInstance3D
	node.transform = Transform3D(_basis_along(direction), from_pos)
	_register_effect(effect)


func _spawn_hit_spark_at(pos: Vector3, color: Color, scale_mul: float) -> void:
	var serial: int = _next_serial()
	var effect: EffectRecord = EffectRecord.new()
	effect.kind = KIND_HIT_SPARK
	effect.behavior = &"burst"
	effect.duration = HIT_SPARK_DURATION * (0.9 + 0.2 * _hash01(serial, 3))
	effect.root = _new_effect_root(effect.kind)
	var count: int = 5
	var base_angle: float = _hash01(serial, 7) * TAU
	for index: int in range(count):
		var angle: float = base_angle + TAU * float(index) / float(count) + (_hash01(serial, 11 + index) - 0.5) * 0.5
		var speed: float = (1.9 + 1.4 * _hash01(serial, 21 + index)) * scale_mul
		var dir: Vector3 = Vector3(cos(angle), 0.35 + 0.5 * _hash01(serial, 31 + index), sin(angle)).normalized()
		var part_scale: float = (0.8 + 0.5 * _hash01(serial, 41 + index)) * scale_mul
		var part: Dictionary = _add_part(effect, &"spark", color, pos, part_scale)
		part["origin"] = pos
		part["velocity"] = dir * speed
	_register_effect(effect)


func _spawn_death_puff(pos: Vector3, seed_id: int) -> void:
	var serial: int = _next_serial()
	var effect: EffectRecord = EffectRecord.new()
	effect.kind = KIND_DEATH_PUFF
	effect.behavior = &"puff"
	effect.duration = DEATH_PUFF_DURATION
	effect.root = _new_effect_root(effect.kind)
	var count: int = 4
	for index: int in range(count):
		var h: int = serial * 131 + seed_id * 17 + index
		var angle: float = TAU * float(index) / float(count) + _hash01(h, 1) * 1.2
		var radius: float = 0.15 + 0.35 * _hash01(h, 2)
		var origin: Vector3 = pos + Vector3(cos(angle) * radius, 0.25 + 0.35 * _hash01(h, 3), sin(angle) * radius)
		var velocity: Vector3 = Vector3(cos(angle) * 0.45, 0.55 + 0.35 * _hash01(h, 4), sin(angle) * 0.45)
		var part_scale: float = 0.85 + 0.45 * _hash01(h, 5)
		var part: Dictionary = _add_part(effect, &"puff", COLOR_DUST, origin, part_scale)
		part["origin"] = origin
		part["velocity"] = velocity
	_register_effect(effect)


func _spawn_gather_chips(worker_pos: Vector3, node: Node3D, seed_id: int) -> void:
	var node_pos: Vector3 = _entity_position(node)
	var resource_kind: StringName = _read_resource_kind(node)
	var color: Color = COLOR_WOOD
	if resource_kind == &"stone":
		color = COLOR_STONE
	elif resource_kind == &"gold":
		color = COLOR_GOLD
	var toward: Vector3 = node_pos - worker_pos
	toward.y = 0.0
	if toward.length_squared() > 0.0001:
		toward = toward.normalized()
	else:
		toward = Vector3(0.0, 0.0, 1.0)
	var base: Vector3 = worker_pos + toward * 0.5 + Vector3(0.0, 0.75, 0.0)
	var serial: int = _next_serial()
	var effect: EffectRecord = EffectRecord.new()
	effect.kind = KIND_GATHER_CHIP
	effect.behavior = &"chip"
	effect.duration = GATHER_CHIP_DURATION
	effect.root = _new_effect_root(effect.kind)
	var count: int = 3
	for index: int in range(count):
		var h: int = serial * 149 + seed_id * 23 + index
		var angle: float = TAU * float(index) / float(count) + _hash01(h, 1) * 1.4
		var origin: Vector3 = base + Vector3(cos(angle) * 0.12, 0.0, sin(angle) * 0.12)
		var velocity: Vector3 = Vector3(cos(angle) * 0.55, 1.5 + 1.0 * _hash01(h, 2), sin(angle) * 0.55)
		var part_scale: float = 0.8 + 0.45 * _hash01(h, 3)
		var part: Dictionary = _add_part(effect, &"chip", color, origin, part_scale)
		part["origin"] = origin
		part["velocity"] = velocity
		part["spin"] = 5.0 + 4.0 * _hash01(h, 4)
	_register_effect(effect)


func _spawn_heal_glow(pos: Vector3, seed_id: int) -> void:
	var serial: int = _next_serial()
	var effect: EffectRecord = EffectRecord.new()
	effect.kind = KIND_HEAL_GLOW
	effect.behavior = &"mote"
	effect.duration = HEAL_MOTE_DURATION
	effect.root = _new_effect_root(effect.kind)
	var count: int = 3
	for index: int in range(count):
		var h: int = serial * 157 + seed_id * 29 + index
		var angle: float = TAU * float(index) / float(count) + _hash01(h, 1) * 1.5
		var radius: float = 0.12 + 0.25 * _hash01(h, 2)
		var origin: Vector3 = pos + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		var velocity: Vector3 = Vector3(0.0, 0.7 + 0.4 * _hash01(h, 3), 0.0)
		var part_scale: float = 0.9 + 0.4 * _hash01(h, 4)
		var part: Dictionary = _add_part(effect, &"mote", COLOR_HEAL, origin, part_scale)
		part["origin"] = origin
		part["velocity"] = velocity
		part["phase"] = _hash01(h, 5) * TAU
		part["sway"] = 0.05 + 0.07 * _hash01(h, 6)
		part["alpha_mul"] = 0.85
	_register_effect(effect)


func _spawn_campfire_ember(pos: Vector3, seed_id: int) -> void:
	var serial: int = _next_serial()
	var effect: EffectRecord = EffectRecord.new()
	effect.kind = KIND_CAMPFIRE_EMBER
	effect.behavior = &"mote"
	effect.duration = EMBER_DURATION
	effect.root = _new_effect_root(effect.kind)
	for index: int in range(2):
		var h: int = serial * 163 + seed_id * 31 + index
		var angle: float = _hash01(h, 1) * TAU
		var origin: Vector3 = pos + Vector3(cos(angle) * 0.16, 0.0, sin(angle) * 0.16)
		var velocity: Vector3 = Vector3(0.0, 0.85 + 0.45 * _hash01(h, 2), 0.0)
		var part_scale: float = 0.85 + 0.45 * _hash01(h, 3)
		var part: Dictionary = _add_part(effect, &"mote", COLOR_EMBER, origin, part_scale)
		part["origin"] = origin
		part["velocity"] = velocity
		part["phase"] = _hash01(h, 4) * TAU
		part["sway"] = 0.05 + 0.06 * _hash01(h, 5)
		part["alpha_mul"] = 0.95
	var smoke_h: int = serial * 167 + seed_id * 37
	var smoke_angle: float = _hash01(smoke_h, 1) * TAU
	var smoke_origin: Vector3 = pos + Vector3(cos(smoke_angle) * 0.1, 0.1, sin(smoke_angle) * 0.1)
	var smoke_part: Dictionary = _add_part(effect, &"smoke", COLOR_SMOKE, smoke_origin, 0.8)
	smoke_part["origin"] = smoke_origin
	smoke_part["velocity"] = Vector3(0.12 * cos(smoke_angle), 0.55, 0.12 * sin(smoke_angle))
	smoke_part["phase"] = _hash01(smoke_h, 2) * TAU
	smoke_part["sway"] = 0.09
	smoke_part["alpha_mul"] = 0.45
	_register_effect(effect)


# --- Scene-node helpers -------------------------------------------------------

func _ensure_container() -> Node3D:
	if _container == null or not is_instance_valid(_container):
		_container = Node3D.new()
		_container.name = "VfxEffects"
		_container.top_level = true
		add_child(_container)
	return _container


func _new_effect_root(kind: StringName) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Vfx_%s" % String(kind)
	root.set_meta(&"vfx_kind", kind)
	_ensure_container().add_child(root)
	return root


func _add_part(
	effect: EffectRecord, shape: StringName, color: Color, pos: Vector3, part_scale: float
) -> Dictionary:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = _get_mesh(shape)
	node.material_override = _get_material(color, _is_billboard_shape(shape), shape)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = pos
	node.scale = Vector3.ONE * part_scale
	effect.root.add_child(node)
	var part: Dictionary = {
		"node": node,
		"origin": pos,
		"velocity": Vector3.ZERO,
		"phase": 0.0,
		"sway": 0.0,
		"spin": 0.0,
		"base_scale": part_scale,
		"alpha_mul": 1.0,
	}
	effect.parts.append(part)
	return part


static func _is_billboard_shape(shape: StringName) -> bool:
	return shape == &"spark" or shape == &"puff" or shape == &"mote" or shape == &"smoke"


func _get_mesh(shape: StringName) -> Mesh:
	if _meshes.has(shape):
		return _meshes[shape] as Mesh
	var mesh: Mesh = null
	match shape:
		&"arrow":
			var arrow_box := BoxMesh.new()
			arrow_box.size = Vector3(0.62, 0.055, 0.055)
			mesh = arrow_box
		&"bolt":
			var bolt_box := BoxMesh.new()
			bolt_box.size = Vector3(0.95, 0.09, 0.09)
			mesh = bolt_box
		&"chip":
			var chip_box := BoxMesh.new()
			chip_box.size = Vector3(0.075, 0.075, 0.075)
			mesh = chip_box
		&"spark":
			var spark_quad := QuadMesh.new()
			spark_quad.size = Vector2(0.34, 0.34)
			mesh = spark_quad
		&"puff":
			var puff_quad := QuadMesh.new()
			puff_quad.size = Vector2(0.78, 0.78)
			mesh = puff_quad
		&"mote":
			var mote_quad := QuadMesh.new()
			mote_quad.size = Vector2(0.24, 0.24)
			mesh = mote_quad
		&"smoke":
			var smoke_quad := QuadMesh.new()
			smoke_quad.size = Vector2(0.84, 0.84)
			mesh = smoke_quad
		_:
			var fallback := BoxMesh.new()
			fallback.size = Vector3(0.1, 0.1, 0.1)
			mesh = fallback
	_meshes[shape] = mesh
	return mesh


func _get_material(color: Color, billboard: bool, shape: StringName = &"") -> Material:
	var key: String = color.to_html(true) + ("_b_" + String(shape) if billboard else "_m")
	if _materials.has(key):
		return _materials[key] as Material
	if billboard:
		var particle: ShaderMaterial = _build_particle_material(color, shape)
		if particle != null:
			_materials[key] = particle
			return particle
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 1.4
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.disable_receive_shadows = true
	if billboard:
		material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		material.billboard_keep_scale = true
	_materials[key] = material
	return material


func _build_particle_material(color: Color, shape: StringName) -> ShaderMaterial:
	if _particle_shader == null:
		_particle_shader = load(PARTICLE_SHADER_PATH) as Shader
	if _particle_shader == null:
		return null
	var material := ShaderMaterial.new()
	material.shader = _particle_shader
	material.render_priority = 1
	material.set_shader_parameter("tint", color)
	var intensity: float = 1.65
	var hot_core: float = 0.5
	var softness: float = 1.0
	var wisp: float = 0.0
	match shape:
		&"spark":
			intensity = 2.0
			hot_core = 0.62
			softness = 1.05
		&"mote":
			intensity = 1.75
			hot_core = 0.52
			softness = 1.0
		&"puff":
			intensity = 1.12
			hot_core = 0.12
			softness = 1.45
			wisp = 0.35
		&"smoke":
			intensity = 1.05
			hot_core = 0.04
			softness = 1.3
			wisp = 1.0
	material.set_shader_parameter("intensity", intensity)
	material.set_shader_parameter("hot_core", hot_core)
	material.set_shader_parameter("softness", softness)
	material.set_shader_parameter("wisp", wisp)
	return material


static func _hash01(a: int, b: int) -> float:
	var x: int = (a * 374761393 + b * 668265263 + 1442695041) & 0x7fffffff
	x = ((x ^ (x >> 13)) * 1274126177) & 0x7fffffff
	x = x ^ (x >> 16)
	return float(x & 0xffff) / 65535.0


static func _basis_along(direction: Vector3) -> Basis:
	var x_axis: Vector3 = direction.normalized()
	var up: Vector3 = Vector3.UP if absf(x_axis.y) < 0.95 else Vector3.RIGHT
	var z_axis: Vector3 = x_axis.cross(up).normalized()
	var y_axis: Vector3 = z_axis.cross(x_axis).normalized()
	return Basis(x_axis, y_axis, z_axis)


# --- Duck-typed readers (world API is evolving) -------------------------------

static func _entity_position(entity: Node3D) -> Vector3:
	if entity == null or not is_instance_valid(entity):
		return Vector3.ZERO
	if entity.is_inside_tree():
		return entity.global_position
	return entity.position


static func _classify_entity(entity: Node3D) -> StringName:
	if entity.has_method("get_entity_kind"):
		var kind: StringName = StringName(str(entity.call("get_entity_kind")))
		if kind == &"unit" or kind == &"building":
			return kind
		return &""
	if entity.has_method("get_worker_task") or entity.has_method("is_moving"):
		return &"unit"
	if entity.has_method("is_constructed") or entity.has_method("get_construction_progress"):
		return &"building"
	return &""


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


static func _read_owner(entity: Node) -> int:
	if entity == null or not is_instance_valid(entity):
		return 0
	var value: Variant = entity.get("owner_player_id")
	if value is int or value is float:
		return int(value)
	return 0


func _resolve_target_entity(entity_id: int) -> Node3D:
	if entity_id == 0:
		return null
	var record: TrackedEntity = _tracked.get(entity_id) as TrackedEntity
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
					if _read_entity_id(candidate as Node3D) == entity_id:
						return candidate as Node3D
	return null


static func _read_definition(entity: Node) -> Resource:
	if entity == null or not is_instance_valid(entity):
		return null
	if entity.has_method("get_definition"):
		var value: Variant = entity.call("get_definition")
		if value is Resource:
			return value as Resource
	var property: Variant = entity.get("definition")
	if property is Resource:
		return property as Resource
	return null


static func _definition_id(definition: Resource) -> StringName:
	if definition == null:
		return &""
	for key: String in ["unit_id", "building_id"]:
		var value: Variant = definition.get(key)
		if value != null:
			return StringName(str(value))
	return &""


static func _definition_model_key(definition: Resource) -> StringName:
	if definition == null:
		return &""
	var value: Variant = definition.get("model_key")
	if value != null:
		return StringName(str(value))
	return &""


static func _read_task(entity: Node) -> StringName:
	if entity == null or not is_instance_valid(entity):
		return &""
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


static func _read_resource_kind(node: Node) -> StringName:
	if node == null or not is_instance_valid(node):
		return &""
	var value: Variant = null
	if node.has_method("get_resource_kind"):
		value = node.call("get_resource_kind")
	else:
		value = node.get("resource_kind")
	if value is StringName:
		return value as StringName
	if value is String:
		return StringName(value)
	return &""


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


static func _is_alive(entity: Node) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	if entity.has_method("is_alive"):
		return bool(entity.call("is_alive"))
	if entity.has_method("get_state"):
		var state: Variant = entity.call("get_state")
		if state is Object and is_instance_valid(state as Object) and (state as Object).has_method("is_alive"):
			return bool((state as Object).call("is_alive"))
	return true


static func _is_constructed(entity: Node) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	if entity.has_method("is_constructed"):
		return bool(entity.call("is_constructed"))
	return true


static func _is_resource_node(entity: Node) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	if entity.has_method("get_entity_kind"):
		return StringName(str(entity.call("get_entity_kind"))) == &"resource_node"
	return entity.has_method("get_resource_kind")


# --- Content trait helpers ----------------------------------------------------

static func _is_worker(entity: Node) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	if entity.has_method("is_worker"):
		return bool(entity.call("is_worker"))
	var definition: Resource = _read_definition(entity)
	return definition != null and StringName(str(definition.get("role"))) == &"worker"


static func _is_ranged_unit(entity: Node) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	var definition: Resource = _read_definition(entity)
	if definition != null:
		if StringName(str(definition.get("role"))) == &"ranged":
			return true
		var unit_id: StringName = _definition_id(definition)
		if RANGED_UNIT_IDS.has(unit_id):
			return true
	if entity.has_method("get_display_name"):
		var label: String = String(entity.call("get_display_name")).to_lower()
		for keyword: String in ["archer", "crossbow", "skirmisher", "longbow", "ballista"]:
			if label.contains(keyword):
				return true
	return false


static func _is_healer_unit(entity: Node) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	var definition: Resource = _read_definition(entity)
	if definition != null:
		var unit_id: StringName = _definition_id(definition)
		var model_key: StringName = _definition_model_key(definition)
		if unit_id == &"unit.healer" or String(model_key).to_lower().contains("healer"):
			return true
	if entity.has_method("get_display_name"):
		return String(entity.call("get_display_name")).to_lower().contains("healer")
	return false


static func _is_campfire(entity: Node) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	var definition: Resource = _read_definition(entity)
	if definition != null:
		var building_id: StringName = _definition_id(definition)
		var model_key: StringName = _definition_model_key(definition)
		if building_id == &"building.campfire":
			return true
		if String(model_key).to_lower().contains("campfire"):
			return true
	if entity.has_method("get_display_name"):
		return String(entity.call("get_display_name")).to_lower().contains("campfire")
	return false


static func _is_healing_building(entity: Node) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	var definition: Resource = _read_definition(entity)
	if definition != null:
		var heal_value: Variant = definition.get("heal_per_second")
		if (heal_value is float or heal_value is int) and float(heal_value) > 0.0:
			return true
		var building_id: StringName = _definition_id(definition)
		var model_key: StringName = _definition_model_key(definition)
		if building_id == &"building.healing_shrine" or String(model_key).to_lower().contains("shrine"):
			return true
	if entity.has_method("get_display_name"):
		return String(entity.call("get_display_name")).to_lower().contains("shrine")
	return false


static func _is_tower(entity: Node) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	var definition: Resource = _read_definition(entity)
	if definition != null:
		var damage_value: Variant = definition.get("attack_damage")
		var range_value: Variant = definition.get("attack_range")
		if not (damage_value is float or damage_value is int) or not (range_value is float or range_value is int):
			return false
		return float(damage_value) > 0.0 and float(range_value) > 0.0
	if entity.has_method("get_attack_damage") and entity.has_method("get_attack_range"):
		return _read_float(entity, &"get_attack_damage", 0.0) > 0.0 and _read_float(entity, &"get_attack_range", 0.0) > 0.0
	return false


static func _building_attack_range(entity: Node) -> float:
	var definition: Resource = _read_definition(entity)
	if definition != null:
		var range_value: Variant = definition.get("attack_range")
		if range_value is float or range_value is int:
			return float(range_value)
	return _read_float(entity, &"get_attack_range", 0.0)
