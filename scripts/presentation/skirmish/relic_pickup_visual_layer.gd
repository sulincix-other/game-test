class_name RelicPickupVisualLayer
extends Node3D
## Presentation-only world-space beacons for neutral relic pickups.
##
## Reads authoritative pickup snapshots from the world contract
## `get_relic_pickups()` and draws a low-poly beacon per visible pickup: glowing
## vertical light beam, ground ring, floating rune gem in the relic colour and a
## 2.5 m proximity fill ring that fills as the local hero approaches and turns
## bright ("ready") inside pickup range. Never mutates gameplay state and adds
## no physics bodies/colliders. Hidden and empty when the world is absent or
## exposes no pickup API (e.g. network match without snapshot support).

const NODE_NAME: String = "RelicPickupVisualLayer"
const RING_RADIUS: float = 0.78
const RING_THICKNESS: float = 0.11
const RING_Y: float = 0.07
const DISC_Y: float = 0.045
const FILL_Y: float = 0.055
const PROXIMITY_RADIUS: float = HeroRpgRules.PICKUP_RADIUS
const PROXIMITY_RING_Y: float = 0.062
const APPROACH_RANGE: float = PROXIMITY_RADIUS * 2.4
const BEAM_HEIGHT: float = 4.6
const BEAM_BOTTOM_RADIUS: float = 0.32
const BEAM_TOP_RADIUS: float = 0.11
const BEAM_ALPHA: float = 0.24
const BEAM_ALPHA_READY: float = 0.42
const CRYSTAL_BASE_Y: float = 1.38
const BOB_AMPLITUDE: float = 0.12
const BOB_SPEED: float = 2.1
const SPIN_SPEED: float = 1.3
const FILL_RING_THICKNESS: float = 0.07
const FILL_ALPHA_MIN: float = 0.42
const FILL_ALPHA_MAX: float = 0.82
const RING_ALPHA_MIN: float = 0.55
const RING_ALPHA_MAX: float = 0.95
const READY_RING_ALPHA: float = 0.72
const PLANAR_EPSILON: float = 0.0001

const RELIC_COLORS: Dictionary = {
	&"relic.sunstone": Color("#ffd45a"),
	&"relic.mana_crystal": Color("#6fd6ff"),
	&"relic.ancient_crown": Color("#f4c24f"),
	&"relic.aegis_shard": Color("#8fb8ff"),
	&"relic.blood_chalice": Color("#ff6d7a"),
	&"relic.iron_seal": Color("#c7c2b3"),
	&"relic.storm_feather": Color("#9be8ff"),
	&"relic.wolf_totem": Color("#9fe07a"),
}
const DEFAULT_COLOR: Color = Color("#f2cf63")

var _entries: Dictionary = {}
var _signature: String = ""
var _world: Variant = null
var _local_hero: Node3D = null
var _local_player_id: int = 1
var _clock: float = 0.0
var _phase_counter: int = 0
var _auto_process: bool = true
var _sync_count: int = 0
var _rebuild_count: int = 0
var _dropped_count: int = 0


func _init() -> void:
	name = NODE_NAME
	visible = false
	set_process(false)


## Relic beacon colour from data id (stable palette, gold fallback).
static func color_for_relic(relic_id: StringName) -> Color:
	return RELIC_COLORS.get(relic_id, DEFAULT_COLOR) as Color


## Reconciles beacon nodes with the world's active pickups. Visible neutral
## pickups show once explored/visible when fog is enabled; all pickups show when
## fog is off. Safe to call repeatedly (no rebuild when nothing changed).
func sync_from_world(world: Variant, local_player_id: int = 1) -> void:
	_sync_count += 1
	if world == null or not is_instance_valid(world) or not world.has_method("get_relic_pickups"):
		clear()
		return
	_world = world
	_local_player_id = local_player_id
	var pickups_raw: Variant = world.call("get_relic_pickups")
	if not (pickups_raw is Array):
		clear()
		return
	var filtered: Array[Dictionary] = []
	for raw_pickup: Variant in pickups_raw as Array:
		if not (raw_pickup is Dictionary):
			continue
		var pickup: Dictionary = raw_pickup as Dictionary
		var entity_id: int = int(pickup.get("entity_id", 0))
		if entity_id <= 0:
			continue
		var position: Vector3 = _pickup_position(pickup)
		if not position.is_finite():
			continue
		if not _is_pickup_visible(world, local_player_id, position):
			continue
		filtered.append(pickup)
	var new_signature: String = _build_signature(filtered)
	if new_signature == _signature:
		return
	_signature = new_signature
	_rebuild_from_records(filtered)


## Hides and frees every beacon (empty selection/teardown/world missing).
func clear() -> void:
	_clear_nodes()
	_world = null
	_local_hero = null
	_signature = ""
	visible = false
	set_process(false)


## Enables or disables frame-driven bob/spin/proximity fill. Manual
## [method advance] calls remain available either way (tests).
func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	set_process(visible and _auto_process)


func _process(delta: float) -> void:
	if _auto_process:
		advance(delta)


## Advances bob, spin, beam pulse and proximity fill by [param delta] seconds.
func advance(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	_clock += delta
	_refresh_local_hero()
	var hero_position := Vector3.INF
	if _local_hero != null and is_instance_valid(_local_hero):
		hero_position = _local_hero.global_position
	for raw_key: Variant in _entries.keys():
		var entry: Dictionary = _entries[raw_key] as Dictionary
		_advance_entry(entry, hero_position)


## True when at least one pickup beacon is currently shown.
func has_visible_pickups() -> bool:
	return visible and not _entries.is_empty()


func get_pickup_count() -> int:
	return _entries.size()


func get_pickup_ids() -> Array[int]:
	var ids: Array[int] = []
	for raw_key: Variant in _entries.keys():
		ids.append(int(raw_key))
	ids.sort()
	return ids


func has_pickup(entity_id: int) -> bool:
	return _entries.has(entity_id)


## Authoritative world position of the beacon for [param entity_id] (Vector3.INF
## when absent).
func get_pickup_position(entity_id: int) -> Vector3:
	var root: Node3D = _entry_node(entity_id, "root") as Node3D
	return root.position if root != null else Vector3.INF


## Relic id carried by the beacon for [param entity_id] ("" when absent).
func get_pickup_relic_id(entity_id: int) -> StringName:
	var entry: Dictionary = _entries.get(entity_id, {}) as Dictionary
	if entry.is_empty():
		return &""
	return entry.get("relic_id", &"") as StringName


## Beacon colour for [param entity_id] (transparent black when absent).
func get_pickup_color_for(entity_id: int) -> Color:
	var entry: Dictionary = _entries.get(entity_id, {}) as Dictionary
	if entry.is_empty():
		return Color(0.0, 0.0, 0.0, 0.0)
	return entry.get("color", DEFAULT_COLOR) as Color


## Proximity fill 0..1 (1 when the local hero is inside pickup range).
func get_proximity_fill(entity_id: int) -> float:
	var entry: Dictionary = _entries.get(entity_id, {}) as Dictionary
	return float(entry.get("progress", 0.0))


## True while the local hero is within [constant HeroRpgRules.PICKUP_RADIUS].
func is_ready(entity_id: int) -> bool:
	var entry: Dictionary = _entries.get(entity_id, {}) as Dictionary
	return bool(entry.get("ready", false))


## Beacon key visual node kind ("root", "crystal", "beam", "ring", "fill",
## "ready_ring") for tests/diagnostics (null when absent).
func get_pickup_node(entity_id: int, kind: String = "root") -> Node3D:
	var entry: Dictionary = _entries.get(entity_id, {}) as Dictionary
	if entry.is_empty():
		return null
	var key: String = kind if kind != "root" else "root"
	var node: Variant = entry.get(key, null)
	if node is Node3D and is_instance_valid(node as Node3D):
		return node as Node3D
	return null


func get_mesh_count() -> int:
	return find_children("*", "MeshInstance3D", true, false).size()


func get_physics_body_count() -> int:
	return find_children("*", "CollisionObject3D", true, false).size()


func get_sync_count() -> int:
	return _sync_count


func get_rebuild_count() -> int:
	return _rebuild_count


## True when the beacon's beam mesh bottom/top and height match the visual spec.
func get_beam_height(entity_id: int) -> float:
	var beam: MeshInstance3D = _entry_node(entity_id, "beam") as MeshInstance3D
	if beam == null or not (beam.mesh is CylinderMesh):
		return 0.0
	return (beam.mesh as CylinderMesh).height


func _entry_node(entity_id: int, key: String) -> Node:
	var entry: Dictionary = _entries.get(entity_id, {}) as Dictionary
	if entry.is_empty():
		return null
	return entry.get(key, null) as Node


func _pickup_position(pickup: Dictionary) -> Vector3:
	var raw_pos: Variant = pickup.get("position", null)
	if raw_pos is Vector3:
		return raw_pos as Vector3
	return Vector3(float(pickup.get("x", 0.0)), 0.0, float(pickup.get("z", 0.0)))


func _build_signature(pickups: Array[Dictionary]) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for pickup: Dictionary in pickups:
		var pos: Vector3 = _pickup_position(pickup)
		parts.append("%d:%s:%.2f:%.2f:%d" % [
			int(pickup.get("entity_id", 0)), String(pickup.get("relic_id", &"")),
			pos.x, pos.z, 1 if bool(pickup.get("dropped", false)) else 0,
		])
	return "|".join(parts)


func _rebuild_from_records(pickups: Array[Dictionary]) -> void:
	var wanted: Dictionary = {}
	for pickup: Dictionary in pickups:
		wanted[int(pickup.get("entity_id", 0))] = pickup
	for raw_key: Variant in _entries.keys():
		var entity_id: int = int(raw_key)
		if not wanted.has(entity_id):
			_free_entry(entity_id)
	for pickup: Dictionary in pickups:
		var entity_id: int = int(pickup.get("entity_id", 0))
		if _entries.has(entity_id):
			_update_record(entity_id, pickup)
			continue
		_create_entry(pickup)
		_rebuild_count += 1
	visible = not _entries.is_empty()
	set_process(visible and _auto_process)
	if visible:
		advance(0.0001)


func _update_record(entity_id: int, pickup: Dictionary) -> void:
	var entry: Dictionary = _entries[entity_id] as Dictionary
	entry["record"] = pickup.duplicate(true)
	entry["dropped"] = bool(pickup.get("dropped", false))
	var root: Node3D = entry["root"] as Node3D
	if root != null and is_instance_valid(root):
		root.position = _pickup_position(pickup)


func _create_entry(pickup: Dictionary) -> void:
	var entity_id: int = int(pickup.get("entity_id", 0))
	var relic_id: StringName = StringName(str(pickup.get("relic_id", &"")))
	var color: Color = color_for_relic(relic_id)
	var pos: Vector3 = _pickup_position(pickup)
	var root := Node3D.new()
	root.name = "RelicPickup_%d" % entity_id
	root.position = pos
	root.set_meta(&"relic_entity_id", entity_id)
	root.set_meta(&"relic_id", relic_id)
	add_child(root)

	var ring_mat: StandardMaterial3D = _make_material(color, 0.86, 0.45)
	var ring: MeshInstance3D = _make_torus(RING_RADIUS, RING_THICKNESS, 40, 6)
	ring.name = "GroundRing"
	ring.position = Vector3(0.0, RING_Y, 0.0)
	ring.material_override = ring_mat
	root.add_child(ring)

	var disc_mat: StandardMaterial3D = _make_material(color, 0.12, 0.1)
	var disc: MeshInstance3D = _make_cylinder(RING_RADIUS - 0.18, RING_RADIUS - 0.18, 0.02, 24)
	disc.name = "RuneDisc"
	disc.position = Vector3(0.0, DISC_Y, 0.0)
	disc.material_override = disc_mat
	root.add_child(disc)

	var fill_mat: StandardMaterial3D = _make_material(color.lightened(0.3), FILL_ALPHA_MIN, 0.5)
	var fill: MeshInstance3D = _make_torus(1.0, FILL_RING_THICKNESS, 40, 6)
	fill.name = "ProximityFill"
	fill.position = Vector3(0.0, FILL_Y, 0.0)
	fill.scale = Vector3(RING_RADIUS - 0.25, 1.0, RING_RADIUS - 0.25)
	fill.material_override = fill_mat
	root.add_child(fill)

	var ready_mat: StandardMaterial3D = _make_material(color.lightened(0.2), READY_RING_ALPHA, 0.55)
	var ready_ring: MeshInstance3D = _make_torus(PROXIMITY_RADIUS, 0.09, 56, 6)
	ready_ring.name = "ProximityReadyRing"
	ready_ring.position = Vector3(0.0, PROXIMITY_RING_Y, 0.0)
	ready_ring.material_override = ready_mat
	ready_ring.visible = false
	root.add_child(ready_ring)

	var beam_mat: StandardMaterial3D = _make_material(color.lightened(0.15), BEAM_ALPHA, 0.5)
	var beam: MeshInstance3D = _make_cylinder(BEAM_TOP_RADIUS, BEAM_BOTTOM_RADIUS, BEAM_HEIGHT, 8)
	beam.name = "LightBeam"
	beam.position = Vector3(0.0, BEAM_HEIGHT * 0.5, 0.0)
	beam.material_override = beam_mat
	root.add_child(beam)

	var crystal := Node3D.new()
	crystal.name = "RuneCrystal"
	crystal.position = Vector3(0.0, CRYSTAL_BASE_Y, 0.0)
	root.add_child(crystal)
	var gem_mat: StandardMaterial3D = _make_material(color.lightened(0.35), 0.96, 0.75)
	var upper: MeshInstance3D = _make_cylinder(0.02, 0.34, 0.50, 4)
	upper.name = "GemTop"
	upper.position = Vector3(0.0, 0.25, 0.0)
	upper.material_override = gem_mat
	crystal.add_child(upper)
	var lower: MeshInstance3D = _make_cylinder(0.34, 0.02, 0.50, 4)
	lower.name = "GemBottom"
	lower.position = Vector3(0.0, -0.25, 0.0)
	lower.material_override = gem_mat
	crystal.add_child(lower)

	_phase_counter += 1
	_entries[entity_id] = {
		"root": root, "ring": ring, "ring_mat": ring_mat, "disc": disc,
		"fill": fill, "fill_mat": fill_mat, "ready_ring": ready_ring, "ready_mat": ready_mat,
		"beam": beam, "beam_mat": beam_mat, "crystal": crystal,
		"relic_id": relic_id, "color": color,
		"dropped": bool(pickup.get("dropped", false)),
		"record": pickup.duplicate(true),
		"phase": float(_phase_counter) * 1.37,
		"progress": 0.0, "ready": false,
	}


func _free_entry(entity_id: int) -> void:
	var entry: Dictionary = _entries.get(entity_id, {}) as Dictionary
	if entry.is_empty():
		return
	var root: Node = entry.get("root", null) as Node
	if root != null and is_instance_valid(root):
		if root.get_parent() == self:
			remove_child(root)
		root.queue_free()
	_entries.erase(entity_id)


func _clear_nodes() -> void:
	for raw_key: Variant in _entries.keys():
		var entry: Dictionary = _entries[raw_key] as Dictionary
		var root: Node = entry.get("root", null) as Node
		if root != null and is_instance_valid(root):
			if root.get_parent() == self:
				remove_child(root)
			root.queue_free()
	_entries.clear()


func _advance_entry(entry: Dictionary, hero_position: Vector3) -> void:
	var phase: float = float(entry.get("phase", 0.0))
	var crystal: Node3D = entry.get("crystal", null) as Node3D
	if crystal != null and is_instance_valid(crystal):
		crystal.rotation.y = _clock * SPIN_SPEED + phase
		crystal.position.y = CRYSTAL_BASE_Y + sin(_clock * BOB_SPEED + phase) * BOB_AMPLITUDE
	var ready: bool = false
	var progress: float = 0.0
	if hero_position.is_finite():
		var root: Node3D = entry.get("root", null) as Node3D
		var pickup_pos: Vector3 = root.position if root != null else Vector3.ZERO
		var dist: float = Vector2(pickup_pos.x - hero_position.x, pickup_pos.z - hero_position.z).length()
		ready = dist <= PROXIMITY_RADIUS + 0.001
		var span: float = maxf(APPROACH_RANGE - PROXIMITY_RADIUS, 0.01)
		progress = clampf((APPROACH_RANGE - dist) / span, 0.0, 1.0)
	entry["progress"] = progress
	entry["ready"] = ready

	var pulse: float = 0.5 + 0.5 * sin(_clock * 3.1 + phase)
	var fill: MeshInstance3D = entry.get("fill", null) as MeshInstance3D
	var fill_mat: StandardMaterial3D = entry.get("fill_mat", null) as StandardMaterial3D
	var fill_radius: float = lerpf(RING_RADIUS - 0.25, PROXIMITY_RADIUS, progress)
	if fill != null and is_instance_valid(fill):
		fill.scale = Vector3(fill_radius, 1.0, fill_radius)
	if fill_mat != null:
		fill_mat.albedo_color.a = clampf(lerpf(FILL_ALPHA_MIN, FILL_ALPHA_MAX, progress) + (0.12 if ready else 0.0), 0.0, 1.0)
	var ring_mat: StandardMaterial3D = entry.get("ring_mat", null) as StandardMaterial3D
	if ring_mat != null:
		ring_mat.albedo_color.a = RING_ALPHA_MAX if ready else lerpf(RING_ALPHA_MIN, RING_ALPHA_MAX, 0.5 + 0.5 * pulse)
	var ready_ring: MeshInstance3D = entry.get("ready_ring", null) as MeshInstance3D
	var ready_mat: StandardMaterial3D = entry.get("ready_mat", null) as StandardMaterial3D
	if ready_ring != null and is_instance_valid(ready_ring):
		ready_ring.visible = ready
		ready_ring.scale = Vector3.ONE * (1.0 + 0.035 * sin(_clock * 4.2 + phase))
	if ready_mat != null:
		ready_mat.albedo_color.a = READY_RING_ALPHA * (0.72 + 0.28 * pulse)
	var beam_mat: StandardMaterial3D = entry.get("beam_mat", null) as StandardMaterial3D
	if beam_mat != null:
		var base_alpha: float = BEAM_ALPHA_READY if ready else BEAM_ALPHA
		beam_mat.albedo_color.a = base_alpha * (0.78 + 0.22 * pulse)


func _refresh_local_hero() -> void:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_hero_unit"):
		_local_hero = null
		return
	if _local_hero != null and is_instance_valid(_local_hero):
		if _local_hero.has_method("is_alive") and not bool(_local_hero.call("is_alive")):
			_local_hero = null
		return
	var raw: Variant = _world.call("get_hero_unit", _local_player_id)
	if raw is Node3D and is_instance_valid(raw as Node3D):
		var candidate: Node3D = raw as Node3D
		if candidate.has_method("is_alive") and not bool(candidate.call("is_alive")):
			_local_hero = null
			return
		_local_hero = candidate
	else:
		_local_hero = null


func _is_pickup_visible(world: Variant, local_player_id: int, position: Vector3) -> bool:
	if world.has_method("is_fog_enabled"):
		var fog_raw: Variant = world.call("is_fog_enabled")
		if fog_raw is bool and not bool(fog_raw):
			return true
	if local_player_id <= 0:
		return true
	if world.has_method("is_position_explored_to"):
		var explored: Variant = world.call("is_position_explored_to", local_player_id, position)
		if explored is bool and bool(explored):
			return true
	if world.has_method("is_position_visible_to"):
		var visible_raw: Variant = world.call("is_position_visible_to", local_player_id, position)
		if visible_raw is bool:
			return bool(visible_raw)
	return true


static func _make_material(color: Color, alpha: float, emission: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color.r, color.g, color.b, alpha)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = emission
	return material


static func _make_cylinder(top_radius: float, bottom_radius: float, height: float, segments: int) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 0
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


static func _make_torus(radius: float, thickness: float, rings: int, ring_segments: int) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = maxf(radius - thickness, 0.03)
	mesh.outer_radius = radius
	mesh.rings = rings
	mesh.ring_segments = ring_segments
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance
