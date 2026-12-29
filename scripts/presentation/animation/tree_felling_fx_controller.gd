class_name TreeFellingFxController
extends Node
## Presentation-only, deterministic tree-felling visuals for skirmish matches.
##
## Listens to [code]SkirmishWorld.tree_felled[/code] and spawns a temporary
## falling ghost tree (real species model when registered, primitive trunk +
## canopy fallback otherwise), a burst of wood-chip quads, dust puffs and a
## permanent decorative stump under self-owned [code]FelledTrees[/code] and
## [code]Stumps[/code] containers. It never mutates world state, physics or
## gameplay entities, uses no RNG/clock and drives everything from
## [method advance] (or `_process` when auto-process is enabled).

signal tree_felled_played(node_id: int, variant: StringName)

const MAX_GHOSTS: int = 16
const MAX_STUMPS: int = 48
const FALL_DURATION: float = 0.85
const SETTLE_DURATION: float = 0.12
const HOLD_DURATION: float = 1.0
const FADE_DURATION: float = 0.6
const GHOST_LIFETIME: float = FALL_DURATION + HOLD_DURATION + FADE_DURATION
const MAX_TIP_ANGLE_DEG: float = 88.0
const REST_TIP_ANGLE_DEG: float = 84.0
const CHIP_COUNT: int = 8
const CHIP_DURATION: float = 0.5
const CHIP_GRAVITY: float = 3.2
const DUST_DURATION: float = 0.45
const DUST_START_COUNT: int = 3
const DUST_IMPACT_COUNT: int = 4
const VISIBILITY_RADIUS: float = 7.0

const CONTAINER_FELLED: String = "FelledTrees"
const CONTAINER_STUMPS: String = "Stumps"
const MODEL_KEY_PREFIX: String = "resource.tree_"
const STUMP_KEY: StringName = &"resource.stump"

const COLOR_BARK: Color = Color(0.40, 0.27, 0.16, 1.0)
const COLOR_STUMP_TOP: Color = Color(0.83, 0.74, 0.56, 1.0)
const COLOR_CHIP: Color = Color(0.78, 0.55, 0.28, 1.0)
const COLOR_DUST: Color = Color(0.80, 0.75, 0.64, 0.85)
const CANOPY_COLORS: Dictionary = {
	&"pine": Color(0.15, 0.35, 0.20, 1.0),
	&"oak": Color(0.23, 0.41, 0.17, 1.0),
	&"birch": Color(0.47, 0.55, 0.25, 1.0),
	&"maple": Color(0.61, 0.29, 0.14, 1.0),
}


class GhostRecord:
	extends RefCounted
	var node_id: int = 0
	var variant: StringName = &""
	var root: Node3D = null
	var model: Node3D = null
	var chips_root: Node3D = null
	var dust_root: Node3D = null
	var chips: Array[Dictionary] = []
	var dust_puffs: Array[Dictionary] = []
	var age: float = 0.0
	var impact_spawned: bool = false
	var tip_yaw: float = 0.0
	var base_position: Vector3 = Vector3.ZERO


class StumpRecord:
	extends RefCounted
	var node_id: int = 0
	var node: Node3D = null


var _world: Node3D = null
var _world_connections: Array = []     # [Signal, Callable]
var _ghosts: Array[GhostRecord] = []
var _stumps: Array[StumpRecord] = []
var _stump_ids: Dictionary = {}       # int node_id -> StumpRecord
var _felled_container: Node3D = null
var _stumps_container: Node3D = null
var _materials: Dictionary = {}       # String -> StandardMaterial3D
var _meshes: Dictionary = {}          # String -> Mesh
var _visibility_provider: Callable = Callable()
var _auto_process: bool = true
var _total_felled: int = 0


func _ready() -> void:
	_ensure_containers()
	_sync_process_state()


func _process(delta: float) -> void:
	advance(delta)


func _sync_process_state() -> void:
	set_process(_auto_process and not _ghosts.is_empty())


func _exit_tree() -> void:
	clear_effects()
	detach()


## Enables or disables frame-driven [method advance]. Manual calls still work.
func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	_sync_process_state()


func is_auto_processing() -> bool:
	return _auto_process


## Optional visibility predicate `Callable(position: Vector3, radius: float) -> bool`.
## When set and it returns false for a felling position, the ghost and stump are
## skipped (the felled counter still increments). Pass an empty Callable to clear.
func set_visibility_provider(provider: Callable) -> void:
	_visibility_provider = provider if provider.is_valid() else Callable()


func clear_visibility_provider() -> void:
	_visibility_provider = Callable()


func has_visibility_provider() -> bool:
	return _visibility_provider.is_valid()


## Binds the controller to a world. Detaches any previous world, clears active
## visuals/counters and connects `tree_felled` by name if the world exposes it.
func configure(world: Node3D) -> void:
	detach()
	_ensure_containers()
	if world == null or not is_instance_valid(world):
		return
	_world = world
	_connect_world_signal(&"tree_felled", Callable(self, "_on_tree_felled"), 3)
	_connect_world_signal(&"entity_spawned", Callable(self, "_on_entity_spawned"), 1)
	_connect_world_signal(&"entity_removed", Callable(self, "_on_entity_removed"), 1)


## Disconnects world signals and clears visuals/counters. Keeps the visibility
## provider and auto-process preference.
func detach() -> void:
	_disconnect_world_signals()
	_world = null
	clear_effects()


func get_world() -> Node3D:
	if _world != null and is_instance_valid(_world):
		return _world
	return null


func get_active_ghost_count() -> int:
	return _ghosts.size()


func get_stump_count() -> int:
	return _stumps.size()


func get_total_felled_count() -> int:
	return _total_felled


func get_max_ghosts() -> int:
	return MAX_GHOSTS


func get_max_stumps() -> int:
	return MAX_STUMPS


func get_active_chip_count() -> int:
	var count: int = 0
	for ghost: GhostRecord in _ghosts:
		count += ghost.chips.size()
	return count


func get_active_puff_count() -> int:
	var count: int = 0
	for ghost: GhostRecord in _ghosts:
		count += ghost.dust_puffs.size()
	return count


## Frees all ghosts, chips, dust and stumps immediately and resets counters.
## Containers stay in place (empty) for reuse.
func clear_effects() -> void:
	for ghost: GhostRecord in _ghosts:
		_destroy_ghost(ghost)
	_ghosts.clear()
	for stump: StumpRecord in _stumps:
		_destroy_stump(stump)
	_stumps.clear()
	_stump_ids.clear()
	_total_felled = 0
	_sync_process_state()


## Advances every active ghost, wood-chip burst, dust puff and fade-out by
## [param delta]. Deterministic; never touches world or gameplay state.
func advance(delta: float) -> void:
	var step: float = maxf(delta, 0.0)
	if step <= 0.0:
		return
	_reconcile_world()
	_tick_ghosts(step)
	_sync_process_state()


func _reconcile_world() -> void:
	if _world != null and not is_instance_valid(_world):
		_world = null
		_world_connections.clear()


func _connect_world_signal(signal_name: StringName, callback: Callable, expected_args: int) -> void:
	if _world == null or not is_instance_valid(_world) or not _world.has_signal(signal_name):
		return
	if not _signal_accepts_args(signal_name, expected_args):
		return
	var sig: Signal = Signal(_world, signal_name)
	if not sig.is_connected(callback):
		sig.connect(callback)
		_world_connections.append([sig, callback])


func _signal_accepts_args(signal_name: StringName, expected_args: int) -> bool:
	if _world == null or not is_instance_valid(_world):
		return false
	for info: Dictionary in _world.get_signal_list():
		if StringName(str(info.get("name", ""))) != signal_name:
			continue
		var args: Variant = info.get("args", [])
		if args is Array:
			return (args as Array).size() == expected_args
		return false
	return false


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


## Trees are removed immediately after `tree_felled`; ghosts and stumps
## intentionally outlive the entity, so lifecycle notifications are observed
## only as harmless optional hooks and never cancel or duplicate an effect.
func _on_entity_spawned(_entity: Variant) -> void:
	pass


func _on_entity_removed(_entity_id: Variant) -> void:
	pass


func _on_tree_felled(node_id: int, world_position: Vector3, variant: StringName) -> void:
	_total_felled += 1
	if _visibility_provider.is_valid():
		var visible: Variant = _visibility_provider.call(world_position, VISIBILITY_RADIUS)
		if visible is bool and not bool(visible):
			return
	_spawn_ghost(node_id, world_position, variant)
	_sync_process_state()
	tree_felled_played.emit(node_id, variant)


func _spawn_ghost(node_id: int, world_position: Vector3, variant: StringName) -> void:
	_ensure_containers()
	while _ghosts.size() >= MAX_GHOSTS:
		var oldest: GhostRecord = _ghosts.pop_front()
		if oldest != null:
			_destroy_ghost(oldest)
	var ghost: GhostRecord = GhostRecord.new()
	ghost.node_id = node_id
	ghost.variant = variant
	ghost.base_position = world_position
	ghost.tip_yaw = _tip_yaw_for(node_id)
	var root := Node3D.new()
	root.name = "Ghost_%d" % node_id
	root.position = world_position
	root.rotation = Vector3(0.0, ghost.tip_yaw, 0.0)
	root.set_meta(&"tree_node_id", node_id)
	root.set_meta(&"tree_variant", variant)
	root.set_meta(&"tree_tip_yaw", ghost.tip_yaw)
	_felled_container.add_child(root)
	ghost.root = root
	ghost.model = _build_tree_ghost_model(variant)
	root.add_child(ghost.model)
	ghost.chips_root = Node3D.new()
	ghost.chips_root.name = "Chips"
	ghost.chips_root.top_level = true
	ghost.chips_root.position = world_position
	root.add_child(ghost.chips_root)
	ghost.dust_root = Node3D.new()
	ghost.dust_root.name = "Dust"
	ghost.dust_root.top_level = true
	ghost.dust_root.position = world_position
	root.add_child(ghost.dust_root)
	_ghosts.append(ghost)
	_spawn_chips(ghost)
	_spawn_dust_puff(ghost, DUST_START_COUNT, Vector3(0.0, 0.22, 0.0), 1.0, &"dust_start")


static func _tip_yaw_for(node_id: int) -> float:
	return _hash01(node_id, 17) * TAU


func _build_tree_ghost_model(variant: StringName) -> Node3D:
	var normalized: StringName = _normalize_variant(variant)
	var key := StringName(MODEL_KEY_PREFIX + String(normalized))
	if PlaceholderModelFactory.is_known_key(key):
		var built: Node3D = PlaceholderModelFactory.build_model(key)
		if built != null and is_instance_valid(built):
			built.name = "TreeModel"
			built.set_meta(&"tree_model_key", key)
			built.set_meta(&"fallback_tree", false)
			return built
	var fallback := Node3D.new()
	fallback.name = "FallbackTree"
	fallback.set_meta(&"fallback_tree", true)
	fallback.set_meta(&"tree_variant", normalized)
	_add_primitive(fallback, _get_cylinder_mesh("trunk", 0.24, 0.34, 2.5, 7), _get_material("bark", COLOR_BARK), Vector3(0.0, 1.25, 0.0), Vector3.ZERO)
	var canopy_color: Color = CANOPY_COLORS.get(normalized, CANOPY_COLORS[&"pine"]) as Color
	var canopy_mat: StandardMaterial3D = _get_material("canopy_%s" % String(normalized), canopy_color)
	_add_primitive(fallback, _get_cylinder_mesh("cone_low", 0.0, 1.35, 2.0, 7), canopy_mat, Vector3(0.0, 2.85, 0.0), Vector3.ZERO)
	_add_primitive(fallback, _get_cylinder_mesh("cone_high", 0.0, 0.98, 1.75, 7), canopy_mat, Vector3(0.0, 4.05, 0.0), Vector3.ZERO)
	return fallback


func _normalize_variant(variant: StringName) -> StringName:
	var text: String = String(variant).strip_edges().to_lower()
	if text.is_empty():
		return &"pine"
	return StringName(text)


func _tick_ghosts(step: float) -> void:
	var index: int = 0
	while index < _ghosts.size():
		var ghost: GhostRecord = _ghosts[index]
		_tick_ghost(ghost, step)
		if ghost.age >= GHOST_LIFETIME - 0.000001:
			_destroy_ghost(ghost)
			_ghosts.remove_at(index)
		else:
			index += 1


func _tick_ghost(ghost: GhostRecord, step: float) -> void:
	if ghost == null:
		return
	ghost.age += step
	_tick_ghost_chips(ghost, step)
	_tick_ghost_dust(ghost, step)
	_apply_ghost_pose(ghost)
	if not ghost.impact_spawned and ghost.age >= FALL_DURATION - 0.000001:
		_spawn_impact(ghost)
	if ghost.root != null and is_instance_valid(ghost.root):
		var fade_start: float = FALL_DURATION + HOLD_DURATION
		if ghost.age >= fade_start:
			var fade_t: float = clampf((ghost.age - fade_start) / FADE_DURATION, 0.0, 1.0)
			ghost.root.scale = Vector3.ONE * lerpf(1.0, 0.08, fade_t)


func _apply_ghost_pose(ghost: GhostRecord) -> void:
	if ghost.root == null or not is_instance_valid(ghost.root):
		return
	var tip_deg: float = 0.0
	if ghost.age <= FALL_DURATION:
		var t: float = clampf(ghost.age / FALL_DURATION, 0.0, 1.0)
		tip_deg = MAX_TIP_ANGLE_DEG * t * t
	elif ghost.age < FALL_DURATION + SETTLE_DURATION:
		var settle_t: float = (ghost.age - FALL_DURATION) / SETTLE_DURATION
		tip_deg = lerpf(MAX_TIP_ANGLE_DEG, REST_TIP_ANGLE_DEG, settle_t) + sin(settle_t * PI) * 1.0
	else:
		tip_deg = REST_TIP_ANGLE_DEG
	ghost.root.rotation = Vector3(deg_to_rad(tip_deg), ghost.tip_yaw, 0.0)


func _spawn_impact(ghost: GhostRecord) -> void:
	if ghost == null or ghost.impact_spawned:
		return
	ghost.impact_spawned = true
	var fall_dir := Vector3(sin(ghost.tip_yaw), 0.0, cos(ghost.tip_yaw))
	_spawn_dust_puff(ghost, DUST_IMPACT_COUNT, fall_dir * 1.25 + Vector3(0.0, 0.16, 0.0), 1.35, &"dust_impact")
	_spawn_stump(ghost.node_id, ghost.base_position)


func _spawn_chips(ghost: GhostRecord) -> void:
	if ghost == null or ghost.chips_root == null or not is_instance_valid(ghost.chips_root):
		return
	var chip_mesh: Mesh = _get_quad_mesh("chip", Vector2(0.16, 0.09))
	var chip_mat: StandardMaterial3D = _get_material("chip", COLOR_CHIP)
	for index: int in range(CHIP_COUNT):
		var node := MeshInstance3D.new()
		node.name = "Chip_%d" % index
		node.mesh = chip_mesh
		node.material_override = chip_mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var angle: float = TAU * float(index) / float(CHIP_COUNT) + (_hash01(ghost.node_id, 31 + index) - 0.5) * 0.9
		var speed: float = 1.1 + 1.1 * _hash01(ghost.node_id, 71 + index)
		var origin := Vector3(
			cos(angle) * 0.18,
			0.20 + 0.16 * _hash01(ghost.node_id, 111 + index),
			sin(angle) * 0.18
		)
		var velocity := Vector3(
			cos(angle) * speed,
			1.45 + 1.0 * _hash01(ghost.node_id, 151 + index),
			sin(angle) * speed
		)
		var spin_axis := Vector3(
			_hash01(ghost.node_id, 191 + index) - 0.5,
			_hash01(ghost.node_id, 211 + index) - 0.5,
			0.8
		).normalized()
		node.position = origin
		ghost.chips_root.add_child(node)
		ghost.chips.append({
			"node": node,
			"origin": origin,
			"velocity": velocity,
			"age": 0.0,
			"spin_axis": spin_axis,
			"spin_speed": 6.0 + 5.0 * _hash01(ghost.node_id, 251 + index),
		})


func _spawn_dust_puff(
	ghost: GhostRecord, count: int, center_local: Vector3, scale_mul: float, tag: StringName
) -> void:
	if ghost == null or ghost.dust_root == null or not is_instance_valid(ghost.dust_root):
		return
	var puff_mesh: Mesh = _get_quad_mesh("puff", Vector2(0.62, 0.62))
	var puff_mat: ShaderMaterial = _get_dust_material()
	var tag_salt: int = 401 if tag == &"dust_impact" else 301
	for index: int in range(count):
		var node := MeshInstance3D.new()
		node.name = "%s_%d" % [String(tag), index]
		node.mesh = puff_mesh
		node.material_override = puff_mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var salt: int = tag_salt + index
		var angle: float = TAU * float(index) / float(maxi(count, 1)) + _hash01(ghost.node_id, salt) * 1.3
		var radius: float = 0.12 + 0.22 * _hash01(ghost.node_id, salt + 20)
		var origin: Vector3 = center_local + Vector3(cos(angle) * radius, 0.05 * _hash01(ghost.node_id, salt + 40), sin(angle) * radius)
		var velocity := Vector3(
			cos(angle) * (0.28 + 0.25 * _hash01(ghost.node_id, salt + 60)),
			0.32 + 0.30 * _hash01(ghost.node_id, salt + 80),
			sin(angle) * (0.28 + 0.25 * _hash01(ghost.node_id, salt + 100))
		)
		var base_scale: float = (0.72 + 0.45 * _hash01(ghost.node_id, salt + 120)) * scale_mul
		node.position = origin
		node.scale = Vector3.ONE * base_scale * 0.55
		ghost.dust_root.add_child(node)
		ghost.dust_puffs.append({
			"node": node,
			"origin": origin,
			"velocity": velocity,
			"age": 0.0,
			"duration": DUST_DURATION,
			"base_scale": base_scale,
		})


func _tick_ghost_chips(ghost: GhostRecord, step: float) -> void:
	var index: int = ghost.chips.size() - 1
	while index >= 0:
		var part: Dictionary = ghost.chips[index]
		var age: float = float(part["age"]) + step
		part["age"] = age
		var node: MeshInstance3D = part["node"] as MeshInstance3D
		if age >= CHIP_DURATION or node == null or not is_instance_valid(node):
			_destroy_node(node)
			ghost.chips.remove_at(index)
		else:
			var t: float = clampf(age / CHIP_DURATION, 0.0, 1.0)
			var origin: Vector3 = part["origin"]
			var velocity: Vector3 = part["velocity"]
			node.position = origin + velocity * age + Vector3(0.0, -0.5 * CHIP_GRAVITY * age * age, 0.0)
			node.rotation += (part["spin_axis"] as Vector3) * float(part["spin_speed"]) * step
			node.scale = Vector3.ONE * (1.0 - 0.45 * t)
			node.transparency = clampf(t * t, 0.0, 0.9)
		index -= 1


func _tick_ghost_dust(ghost: GhostRecord, step: float) -> void:
	var index: int = ghost.dust_puffs.size() - 1
	while index >= 0:
		var part: Dictionary = ghost.dust_puffs[index]
		var age: float = float(part["age"]) + step
		part["age"] = age
		var node: MeshInstance3D = part["node"] as MeshInstance3D
		var duration: float = float(part.get("duration", DUST_DURATION))
		if age >= duration or node == null or not is_instance_valid(node):
			_destroy_node(node)
			ghost.dust_puffs.remove_at(index)
		else:
			var t: float = clampf(age / duration, 0.0, 1.0)
			var origin: Vector3 = part["origin"]
			var velocity: Vector3 = part["velocity"]
			node.position = origin + velocity * age
			node.scale = Vector3.ONE * float(part["base_scale"]) * (0.55 + 0.95 * t)
			node.transparency = clampf(t, 0.0, 1.0)
		index -= 1


func _spawn_stump(node_id: int, world_position: Vector3) -> void:
	_ensure_containers()
	if _stump_ids.has(node_id):
		var previous: StumpRecord = _stump_ids[node_id] as StumpRecord
		_stump_ids.erase(node_id)
		_stumps.erase(previous)
		_destroy_stump(previous)
	while _stumps.size() >= MAX_STUMPS:
		var oldest: StumpRecord = _stumps.pop_front()
		if oldest != null:
			_stump_ids.erase(oldest.node_id)
			_destroy_stump(oldest)
	var node: Node3D = _build_stump_node(node_id)
	# Model and fallback roots rest on local y = 0; place the root at the felling
	# ground point so the stump sits correctly on uneven terrain.
	node.position = world_position
	node.rotation = Vector3.ZERO
	node.scale = Vector3.ONE
	_stumps_container.add_child(node)
	var record: StumpRecord = StumpRecord.new()
	record.node_id = node_id
	record.node = node
	_stumps.append(record)
	_stump_ids[node_id] = record


func _build_stump_node(node_id: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Stump_%d" % node_id
	root.set_meta(&"tree_node_id", node_id)
	if PlaceholderModelFactory.is_known_key(STUMP_KEY):
		var built: Node3D = PlaceholderModelFactory.build_model(STUMP_KEY)
		if built != null and is_instance_valid(built):
			built.name = "StumpModel"
			built.set_meta(&"fallback_stump", false)
			root.add_child(built)
			root.set_meta(&"fallback_stump", false)
			return root
	var fallback := Node3D.new()
	fallback.name = "FallbackStump"
	fallback.set_meta(&"fallback_stump", true)
	_add_primitive(
		fallback, _get_cylinder_mesh("stump_bark", 0.30, 0.38, 0.38, 8),
		_get_material("bark", COLOR_BARK), Vector3(0.0, 0.19, 0.0)
	)
	_add_primitive(
		fallback, _get_cylinder_mesh("stump_top", 0.25, 0.27, 0.05, 8),
		_get_material("stump_top", COLOR_STUMP_TOP), Vector3(0.0, 0.405, 0.0)
	)
	root.add_child(fallback)
	root.set_meta(&"fallback_stump", true)
	return root


func _destroy_ghost(ghost: GhostRecord) -> void:
	if ghost == null:
		return
	if ghost.root != null and is_instance_valid(ghost.root):
		_destroy_node(ghost.root)
	ghost.chips.clear()
	ghost.dust_puffs.clear()
	ghost.root = null
	ghost.model = null
	ghost.chips_root = null
	ghost.dust_root = null


func _destroy_stump(stump: StumpRecord) -> void:
	if stump == null:
		return
	if stump.node != null and is_instance_valid(stump.node):
		_destroy_node(stump.node)
	stump.node = null


func _destroy_node(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var parent: Node = node.get_parent()
	if parent != null and is_instance_valid(parent):
		parent.remove_child(node)
	node.free()


func _ensure_containers() -> void:
	if _felled_container == null or not is_instance_valid(_felled_container):
		_felled_container = Node3D.new()
		_felled_container.name = CONTAINER_FELLED
		_felled_container.top_level = true
		add_child(_felled_container)
	if _stumps_container == null or not is_instance_valid(_stumps_container):
		_stumps_container = Node3D.new()
		_stumps_container.name = CONTAINER_STUMPS
		_stumps_container.top_level = true
		add_child(_stumps_container)


func _add_primitive(
	parent: Node3D, mesh: Mesh, material: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = pos
	node.rotation = rot
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


func _get_cylinder_mesh(
	key: String, top_radius: float, bottom_radius: float, height: float, segments: int
) -> CylinderMesh:
	if _meshes.has(key):
		return _meshes[key] as CylinderMesh
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = maxi(segments, 3)
	mesh.rings = 0
	_meshes[key] = mesh
	return mesh


func _get_quad_mesh(key: String, size: Vector2) -> Mesh:
	if _meshes.has(key):
		return _meshes[key] as Mesh
	var mesh := QuadMesh.new()
	mesh.size = size
	_meshes[key] = mesh
	return mesh


func _get_material(key: String, color: Color) -> StandardMaterial3D:
	if _materials.has(key):
		return _materials[key] as StandardMaterial3D
	var material := StandardMaterial3D.new()
	material.resource_name = "tree_felling_%s" % key
	material.albedo_color = color
	if key == "chip" or key == "dust":
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.disable_receive_shadows = true
		if key == "dust":
			material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			material.billboard_keep_scale = true
	_materials[key] = material
	return material


## Soft wispy billboard dust (shared VFX particle shader) so felling dust reads
## as a feathered cloud instead of hard opaque squares.
func _get_dust_material() -> ShaderMaterial:
	if _materials.has("dust_shader"):
		return _materials["dust_shader"] as ShaderMaterial
	var material := ShaderMaterial.new()
	material.resource_name = "tree_felling_dust"
	var shader: Shader = load("res://scripts/presentation/effects/vfx_particle.gdshader") as Shader
	if shader != null:
		material.shader = shader
	material.set_shader_parameter("tint", Color(COLOR_DUST.r, COLOR_DUST.g, COLOR_DUST.b, 1.0))
	material.set_shader_parameter("intensity", 1.0)
	material.set_shader_parameter("softness", 1.7)
	material.set_shader_parameter("hot_core", 0.12)
	material.set_shader_parameter("wisp", 0.78)
	_materials["dust_shader"] = material
	return material


static func _hash01(a: int, b: int) -> float:
	var x: int = (a * 374761393 + b * 668265263 + 1442695041) & 0x7fffffff
	x = ((x ^ (x >> 13)) * 1274126177) & 0x7fffffff
	x = x ^ (x >> 16)
	return float(x & 0xffff) / 65535.0
