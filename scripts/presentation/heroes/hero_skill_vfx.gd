class_name HeroSkillVfx
extends Node3D
## Client-side one-shot visual effects for hero skills and mount toggles.
##
## Listens to the world's authoritative `hero_skill_used(payload)` and
## `hero_mount_changed(player_id, mounted)` signals and animates pooled
## primitive ground rings, glow pulses and volley streaks. Every effect is a
## pure function of elapsed time (driven by [method advance] or `_process`),
## expires within [constant MAX_EFFECT_DURATION] and allocates nothing per
## frame. The node never owns gameplay state and never changes damage or heals.

const RING_POOL_SIZE: int = 6
const PULSE_POOL_SIZE: int = 4
const STREAK_POOL_SIZE: int = 6
const MAX_EFFECT_DURATION: float = 0.9
const RING_DURATION: float = 0.7
const PULSE_DURATION: float = 0.55
const STREAK_DURATION: float = 0.38
const MOUNT_DURATION: float = 0.5
const RING_MIN_RADIUS: float = 1.2
const RING_GROUND_LIFT: float = 0.14
const PULSE_HEIGHT: float = 1.0
const STREAK_DROP_HEIGHT: float = 4.4
const STREAK_RADIUS_FACTOR: float = 0.6
const STREAK_COUNT: int = 6
## Iron Oath damages enemies in `secondary_radius` (5 m) around the hero.
const IRON_OATH_DAMAGE_RADIUS: float = 5.0
const HEAL_COLOR := Color(0.35, 0.86, 0.45, 0.9)
const DAWN_COLOR := Color(1.0, 0.84, 0.45, 0.95)
const DAMAGE_COLOR := Color(1.0, 0.55, 0.22, 0.95)
const RETINUE_COLOR := Color(0.92, 0.80, 0.52, 0.9)
const MOUNT_COLOR := Color(0.92, 0.80, 0.52, 0.88)
const DISMOUNT_COLOR := Color(0.72, 0.66, 0.56, 0.82)
const STREAK_COLOR := Color(0.92, 0.90, 0.78, 0.95)

var _world: Node = null
var _connections: Array = []
var _auto_process: bool = true
var _pools_built: bool = false
var _rings: Array[Dictionary] = []
var _pulses: Array[Dictionary] = []
var _streaks: Array[Dictionary] = []
var _spawned_count: int = 0
var _ring_cursor: int = 0
var _pulse_cursor: int = 0
var _streak_cursor: int = 0


func _ready() -> void:
	set_process(_auto_process)


func _process(delta: float) -> void:
	if _auto_process:
		advance(delta)


## Binds the pooled FX to the live world and listens to skill / mount signals.
func configure(world: Node) -> void:
	_disconnect_world()
	reset()
	_world = world
	if _world != null and is_instance_valid(_world):
		_connect_world_signal(&"hero_skill_used", _on_hero_skill_used)
		_connect_world_signal(&"hero_mount_changed", _on_hero_mount_changed)


## Enables or disables automatic per-frame advancement (tests drive [method advance]).
func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	set_process(enabled)


## Hides every active effect and clears the spawn counter.
func reset() -> void:
	_ensure_pools()
	for group: Array[Dictionary] in [_rings, _pulses, _streaks]:
		for slot: Dictionary in group:
			slot["active"] = false
			slot["elapsed"] = 0.0
			var node: MeshInstance3D = slot.get("node") as MeshInstance3D
			if node != null:
				node.visible = false
	_spawned_count = 0


## Restores visuals and drops world signals (match teardown).
func detach() -> void:
	_disconnect_world()
	reset()
	_world = null


## Advances every active effect by [param delta] seconds (deterministic).
func advance(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0 or not _pools_built:
		return
	for slot: Dictionary in _rings:
		_advance_ring(slot, delta)
	for slot: Dictionary in _pulses:
		_advance_pulse(slot, delta)
	for slot: Dictionary in _streaks:
		_advance_streak(slot, delta)


## True while any pooled ring, pulse or streak is still animating.
func has_active_effects() -> bool:
	for group: Array[Dictionary] in [_rings, _pulses, _streaks]:
		for slot: Dictionary in group:
			if bool(slot.get("active", false)):
				return true
	return false


## Total effects spawned since the last [method reset] (rings + pulses + streaks).
func get_spawned_count() -> int:
	return _spawned_count


func get_active_ring_count() -> int:
	return _count_active(_rings)


func get_active_pulse_count() -> int:
	return _count_active(_pulses)


func get_active_streak_count() -> int:
	return _count_active(_streaks)


## Kind tag of the most recently spawned ring ("heal", "damage", ...).
func get_last_effect_kind() -> StringName:
	for slot: Dictionary in _rings:
		if bool(slot.get("active", false)) and slot.get("last", false) == true:
			return StringName(slot.get("kind", &""))
	return &""


func _count_active(group: Array[Dictionary]) -> int:
	var count: int = 0
	for slot: Dictionary in group:
		if bool(slot.get("active", false)):
			count += 1
	return count


func _spawn_ring(center: Vector3, radius: float, color: Color, duration: float, kind: StringName) -> void:
	_ensure_pools()
	var slot: Dictionary = _rings[_ring_cursor % _rings.size()]
	_ring_cursor += 1
	for other: Dictionary in _rings:
		other["last"] = false
	slot["last"] = true
	slot["active"] = true
	slot["elapsed"] = 0.0
	slot["duration"] = clampf(duration, 0.05, MAX_EFFECT_DURATION)
	slot["radius"] = maxf(radius, RING_MIN_RADIUS) if is_finite(radius) else RING_MIN_RADIUS
	slot["color"] = color
	slot["kind"] = kind
	var node: MeshInstance3D = slot.get("node") as MeshInstance3D
	var mat: StandardMaterial3D = slot.get("mat") as StandardMaterial3D
	if node == null:
		return
	_place_node(node, center + Vector3(0.0, RING_GROUND_LIFT, 0.0))
	node.visible = true
	var start_radius: float = float(slot["radius"]) * 0.22
	node.scale = Vector3(start_radius, 1.0, start_radius)
	if mat != null:
		mat.albedo_color = color
	_spawned_count += 1


func _spawn_pulse(center: Vector3, radius: float, color: Color, duration: float) -> void:
	_ensure_pools()
	var slot: Dictionary = _pulses[_pulse_cursor % _pulses.size()]
	_pulse_cursor += 1
	slot["active"] = true
	slot["elapsed"] = 0.0
	slot["duration"] = clampf(duration, 0.05, MAX_EFFECT_DURATION)
	slot["radius"] = clampf(radius, 0.6, 4.0) if is_finite(radius) else 1.0
	slot["color"] = color
	var node: MeshInstance3D = slot.get("node") as MeshInstance3D
	var mat: StandardMaterial3D = slot.get("mat") as StandardMaterial3D
	if node == null:
		return
	_place_node(node, center + Vector3(0.0, PULSE_HEIGHT, 0.0))
	node.visible = true
	node.scale = Vector3.ONE * float(slot["radius"]) * 0.35
	if mat != null:
		mat.albedo_color = color
	_spawned_count += 1


func _spawn_streaks(impact: Vector3, radius: float) -> void:
	_ensure_pools()
	var safe_radius: float = maxf(radius, 1.0) if is_finite(radius) else 1.5
	for streak_index: int in range(STREAK_COUNT):
		var slot: Dictionary = _streaks[_streak_cursor % _streaks.size()]
		_streak_cursor += 1
		var angle: float = TAU * float(streak_index) / float(STREAK_COUNT)
		var offset := Vector3(cos(angle), 0.0, sin(angle)) * safe_radius * STREAK_RADIUS_FACTOR
		slot["active"] = true
		slot["elapsed"] = 0.0
		slot["duration"] = STREAK_DURATION
		slot["start"] = impact + offset + Vector3(0.0, STREAK_DROP_HEIGHT + float(streak_index % 3) * 0.35, 0.0)
		slot["end"] = impact + offset + Vector3(0.0, 0.12, 0.0)
		var node: MeshInstance3D = slot.get("node") as MeshInstance3D
		if node != null:
			_place_node(node, slot["start"] as Vector3)
			node.visible = true
		_spawned_count += 1


func _advance_ring(slot: Dictionary, delta: float) -> void:
	if not bool(slot.get("active", false)):
		return
	slot["elapsed"] = float(slot.get("elapsed", 0.0)) + delta
	var duration: float = maxf(float(slot.get("duration", RING_DURATION)), 0.05)
	var t: float = float(slot.get("elapsed", 0.0)) / duration
	var node: MeshInstance3D = slot.get("node") as MeshInstance3D
	var mat: StandardMaterial3D = slot.get("mat") as StandardMaterial3D
	if t >= 1.0:
		slot["active"] = false
		if node != null:
			node.visible = false
		return
	if node == null:
		return
	var eased: float = 1.0 - pow(1.0 - t, 2.2)
	var radius: float = lerpf(float(slot.get("radius", RING_MIN_RADIUS)) * 0.22, float(slot.get("radius", RING_MIN_RADIUS)), eased)
	node.scale = Vector3(radius, 1.0, radius)
	if mat != null:
		var color: Color = slot.get("color", HEAL_COLOR) as Color
		color.a *= pow(1.0 - t, 1.4)
		mat.albedo_color = color


func _advance_pulse(slot: Dictionary, delta: float) -> void:
	if not bool(slot.get("active", false)):
		return
	slot["elapsed"] = float(slot.get("elapsed", 0.0)) + delta
	var duration: float = maxf(float(slot.get("duration", PULSE_DURATION)), 0.05)
	var t: float = float(slot.get("elapsed", 0.0)) / duration
	var node: MeshInstance3D = slot.get("node") as MeshInstance3D
	var mat: StandardMaterial3D = slot.get("mat") as StandardMaterial3D
	if t >= 1.0:
		slot["active"] = false
		if node != null:
			node.visible = false
		return
	if node == null:
		return
	var eased: float = 1.0 - pow(1.0 - t, 2.0)
	var radius: float = lerpf(float(slot.get("radius", 1.0)) * 0.35, float(slot.get("radius", 1.0)), eased)
	node.scale = Vector3.ONE * radius
	node.position.y += delta * 0.6
	if mat != null:
		var color: Color = slot.get("color", HEAL_COLOR) as Color
		color.a *= pow(1.0 - t, 1.2)
		mat.albedo_color = color


func _advance_streak(slot: Dictionary, delta: float) -> void:
	if not bool(slot.get("active", false)):
		return
	slot["elapsed"] = float(slot.get("elapsed", 0.0)) + delta
	var duration: float = maxf(float(slot.get("duration", STREAK_DURATION)), 0.05)
	var t: float = float(slot.get("elapsed", 0.0)) / duration
	var node: MeshInstance3D = slot.get("node") as MeshInstance3D
	var mat: StandardMaterial3D = slot.get("mat") as StandardMaterial3D
	if t >= 1.0:
		slot["active"] = false
		if node != null:
			node.visible = false
		return
	if node == null:
		return
	var drop_t: float = clampf(t / 0.78, 0.0, 1.0)
	var start_pos: Vector3 = slot.get("start", Vector3.ZERO) as Vector3
	var end_pos: Vector3 = slot.get("end", Vector3.ZERO) as Vector3
	_place_node(node, start_pos.lerp(end_pos, drop_t * drop_t))
	if mat != null:
		var color: Color = STREAK_COLOR
		color.a *= clampf((1.0 - t) / 0.22, 0.0, 1.0)
		mat.albedo_color = color


func _on_hero_skill_used(payload: Dictionary) -> void:
	var ability_id: StringName = StringName(payload.get("ability_id", &""))
	if ability_id == &"" or ability_id == HeroSkillRules.ABILITY_WARHORSE:
		# Warhorse toggles are driven by hero_mount_changed so they show once.
		return
	var origin: Vector3 = _sanitize_point(payload.get("origin", Vector3.ZERO) as Vector3)
	var impact: Vector3 = _sanitize_point(payload.get("impact_point", Vector3.ZERO) as Vector3)
	if impact == Vector3.ZERO:
		impact = origin
	var radius: float = float(payload.get("radius", 0.0))
	match ability_id:
		HeroSkillRules.ABILITY_MEND_ALLIES:
			_spawn_ring(origin, radius, HEAL_COLOR, RING_DURATION, &"heal")
			_spawn_pulse(origin, radius * 0.35, HEAL_COLOR, PULSE_DURATION)
		HeroSkillRules.ABILITY_DAWN_BENEDICTION:
			_spawn_ring(origin, radius, DAWN_COLOR, RING_DURATION, &"benediction")
			_spawn_pulse(origin, radius * 0.35, DAWN_COLOR, PULSE_DURATION)
		HeroSkillRules.ABILITY_SANDSTORM:
			_spawn_ring(impact, radius, DAMAGE_COLOR, RING_DURATION, &"sandstorm")
			_spawn_pulse(impact, radius * 0.35, DAMAGE_COLOR, PULSE_DURATION)
		HeroSkillRules.ABILITY_IRON_OATH:
			_spawn_ring(impact, radius, DAWN_COLOR, RING_DURATION, &"iron_oath")
			_spawn_ring(impact, maxf(IRON_OATH_DAMAGE_RADIUS, RING_MIN_RADIUS), DAMAGE_COLOR, RING_DURATION, &"iron_oath_damage")
			_spawn_pulse(impact, radius * 0.35, DAWN_COLOR, PULSE_DURATION)
		HeroSkillRules.ABILITY_HAWKEYE_VOLLEY:
			_spawn_ring(impact, radius, DAMAGE_COLOR, RING_DURATION, &"hawkeye")
			_spawn_pulse(impact, radius * 0.35, DAMAGE_COLOR, PULSE_DURATION)
			_spawn_streaks(impact, radius)
		HeroSkillRules.ABILITY_CALL_RETINUE:
			_spawn_ring(origin, radius, RETINUE_COLOR, RING_DURATION, &"retinue")
		_:
			_spawn_ring(impact, radius, DAWN_COLOR, RING_DURATION, &"skill")


func _on_hero_mount_changed(player_id: int, mounted: bool) -> void:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_hero_unit"):
		return
	var hero: Node3D = _world.call("get_hero_unit", player_id) as Node3D
	if hero == null or not is_instance_valid(hero):
		return
	if hero.has_method("is_alive") and not bool(hero.call("is_alive")):
		return
	var origin: Vector3 = hero.global_position
	var color: Color = MOUNT_COLOR if mounted else DISMOUNT_COLOR
	var kind: StringName = &"mount" if mounted else &"dismount"
	_spawn_ring(origin, 1.9, color, MOUNT_DURATION, kind)
	_spawn_pulse(origin, 0.8, color, MOUNT_DURATION)


func _sanitize_point(point: Vector3) -> Vector3:
	if not point.is_finite():
		return Vector3.ZERO
	return point


func _ensure_pools() -> void:
	if _pools_built:
		return
	_pools_built = true
	for _i: int in range(RING_POOL_SIZE):
		var ring_node := MeshInstance3D.new()
		ring_node.name = "Ring%d" % _rings.size()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.86
		torus.outer_radius = 1.0
		torus.rings = 32
		torus.ring_segments = 6
		ring_node.mesh = torus
		# Mix-blended rings keep their gold/green hue over bright daylight ground.
		var ring_mat: StandardMaterial3D = _make_glow_material(false)
		ring_node.material_override = ring_mat
		ring_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring_node.visible = false
		ring_node.top_level = true
		add_child(ring_node)
		_rings.append({"node": ring_node, "mat": ring_mat, "active": false, "last": false, "elapsed": 0.0, "duration": RING_DURATION, "radius": RING_MIN_RADIUS, "color": HEAL_COLOR, "kind": &""})
	for _i: int in range(PULSE_POOL_SIZE):
		var pulse_node := MeshInstance3D.new()
		pulse_node.name = "Pulse%d" % _pulses.size()
		var sphere := SphereMesh.new()
		sphere.radius = 0.5
		sphere.height = 1.0
		sphere.radial_segments = 12
		sphere.rings = 6
		pulse_node.mesh = sphere
		var pulse_mat: StandardMaterial3D = _make_glow_material()
		pulse_node.material_override = pulse_mat
		pulse_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pulse_node.visible = false
		pulse_node.top_level = true
		add_child(pulse_node)
		_pulses.append({"node": pulse_node, "mat": pulse_mat, "active": false, "elapsed": 0.0, "duration": PULSE_DURATION, "radius": 1.0, "color": HEAL_COLOR})
	for _i: int in range(STREAK_POOL_SIZE):
		var streak_node := MeshInstance3D.new()
		streak_node.name = "Streak%d" % _streaks.size()
		var box := BoxMesh.new()
		box.size = Vector3(0.055, 0.95, 0.055)
		streak_node.mesh = box
		var streak_mat: StandardMaterial3D = _make_glow_material(true)
		streak_mat.albedo_color = STREAK_COLOR
		streak_node.material_override = streak_mat
		streak_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		streak_node.visible = false
		streak_node.top_level = true
		add_child(streak_node)
		_streaks.append({"node": streak_node, "mat": streak_mat, "active": false, "elapsed": 0.0, "duration": STREAK_DURATION, "start": Vector3.ZERO, "end": Vector3.ZERO})


func _make_glow_material(additive: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = HEAL_COLOR
	mat.disable_receive_shadows = true
	return mat


func _place_node(node: Node3D, world_point: Vector3) -> void:
	if node.is_inside_tree():
		node.global_position = world_point
	else:
		node.position = world_point


func _connect_world_signal(signal_name: StringName, callback: Callable) -> void:
	if _world == null or not is_instance_valid(_world) or not _world.has_signal(signal_name):
		return
	var sig: Signal = Signal(_world, signal_name)
	if not sig.is_connected(callback):
		sig.connect(callback)
		_connections.append([sig, callback])


func _disconnect_world() -> void:
	for item: Variant in _connections:
		if not (item is Array):
			continue
		var pair: Array = item as Array
		if pair.size() != 2:
			continue
		var sig: Signal = pair[0] as Signal
		var callback: Callable = pair[1] as Callable
		if sig.is_connected(callback):
			sig.disconnect(callback)
	_connections.clear()
