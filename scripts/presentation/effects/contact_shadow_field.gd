class_name ContactShadowField
extends Node3D
## Presentation-only grounding shadows: one MultiMesh of soft radial blobs
## drawn just above the terrain under units, buildings and trees so nothing
## reads as floating even outside the directional shadow cascade.
## No physics, no gameplay state, no per-frame allocations beyond unit slots.

const SHADER_PATH: String = "res://scripts/presentation/effects/contact_shadow.gdshader"
const MAX_INSTANCES: int = 3072
const SHADOW_LIFT: float = 0.05
const UNIT_RADIUS: float = 0.58
const WORKER_RADIUS: float = 0.5
const HERO_RADIUS: float = 0.88
const MOUNTED_RADIUS: float = 0.98
const TREE_RADIUS: float = 1.25
const SAPLING_RADIUS: float = 0.5
const BROADLEAF_RADIUS: float = 1.7
const BUILDING_RADIUS_MIN: float = 0.95
const BUILDING_RADIUS_MAX: float = 3.6
const BUILDING_RADIUS_RATIO: float = 0.58
const ALPHA_UNIT: float = 0.62
const ALPHA_BUILDING: float = 0.55
const ALPHA_TREE: float = 0.85
const ALPHA_BROADLEAF: float = 0.6
const REFRESH_INTERVAL: float = 0.3
const DEFAULT_SHADOW_COLOR: Color = Color(0.04, 0.06, 0.12)

var _world: Node3D = null
var _map: Node3D = null
var _definition: MapDefinition = null
var _mmi: MultiMeshInstance3D = null
var _material: ShaderMaterial = null
var _static_items: Array[Dictionary] = []
var _map_items: Array[Dictionary] = []
var _units: Array[Dictionary] = []
var _active_players: Array[int] = [1, 2]
var _static_count: int = 0
var _static_signature: int = -1
var _last_unit_count: int = -1
var _refresh_elapsed: float = 0.0


func configure(world: Node3D, map: Node3D) -> void:
	_world = world if world != null and is_instance_valid(world) else null
	_map = map if map != null and is_instance_valid(map) else null
	_definition = _map.get("definition") as MapDefinition if _map != null else null
	_active_players = _read_active_players()
	_ensure_multimesh()
	_map_items.clear()
	_scan_map_trees()
	_static_signature = -1
	_refresh_all()


func get_shadow_instance_count() -> int:
	return _static_count + _units.size()


## Instances actually written to the MultiMesh on the last refresh.
func get_visible_shadow_count() -> int:
	if _mmi == null or not is_instance_valid(_mmi) or _mmi.multimesh == null:
		return 0
	return _mmi.multimesh.visible_instance_count


func get_tracked_unit_count() -> int:
	return _units.size()


func get_static_shadow_count() -> int:
	return _static_items.size()


func _read_active_players() -> Array[int]:
	var players: Array[int] = [1, 2]
	if _world != null and _world.has_method("get_active_player_ids"):
		var raw: Variant = _world.call("get_active_player_ids")
		if raw is Array:
			var parsed: Array[int] = []
			for entry: Variant in raw as Array:
				if entry is int:
					parsed.append(entry as int)
			if not parsed.is_empty():
				players = parsed
	return players


func _ensure_multimesh() -> void:
	if _mmi != null and is_instance_valid(_mmi):
		return
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = quad
	multimesh.instance_count = MAX_INSTANCES
	multimesh.visible_instance_count = 0
	_material = ShaderMaterial.new()
	var shader: Shader = load(SHADER_PATH) as Shader
	if shader != null:
		_material.shader = shader
	_material.set_shader_parameter("shadow_color", DEFAULT_SHADOW_COLOR)
	_mmi = MultiMeshInstance3D.new()
	_mmi.name = "ContactShadowInstances"
	_mmi.multimesh = multimesh
	_mmi.material_override = _material
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mmi.custom_aabb = AABB(Vector3(-220.0, -30.0, -220.0), Vector3(440.0, 80.0, 440.0))
	add_child(_mmi)


func _process(delta: float) -> void:
	if _world == null or not is_instance_valid(_world) or _mmi == null:
		return
	_refresh_elapsed += delta
	if _refresh_elapsed >= REFRESH_INTERVAL:
		_refresh_elapsed = 0.0
		var rebuilt: bool = _rebuild_static_if_needed()
		_refresh_units()
		if not rebuilt and _units.size() == _last_unit_count:
			_write_units()
			return
		_write_static()
	_write_units()


func _refresh_all() -> void:
	if _world == null or not is_instance_valid(_world):
		return
	_rebuild_static_if_needed()
	_refresh_units()
	_write_static()
	_write_units()


func _static_signature_now() -> int:
	var sig: int = 0
	for player_id: int in _active_players:
		var buildings: Array = _world.call("get_buildings", player_id) as Array
		sig += buildings.size() * 31
	var trees: Array = _world.call("get_tree_nodes") as Array
	sig += trees.size() * 7
	return sig


func _rebuild_static_if_needed() -> bool:
	var sig: int = _static_signature_now()
	if sig == _static_signature:
		return false
	_static_signature = sig
	_static_items.clear()
	for item: Dictionary in _map_items:
		if _static_items.size() >= MAX_INSTANCES:
			break
		_static_items.append(item)
	for player_id: int in _active_players:
		var buildings: Array = _world.call("get_buildings", player_id) as Array
		for entry: Variant in buildings:
			_append_building(entry)
	var trees: Array = _world.call("get_tree_nodes") as Array
	for entry: Variant in trees:
		if not is_instance_valid(entry):
			continue
		var tree: Node3D = entry as Node3D
		if tree == null:
			continue
		_append_item(tree.global_position, TREE_RADIUS, TREE_RADIUS, ALPHA_TREE, true)
	return true


func _append_building(entry: Variant) -> void:
	if not is_instance_valid(entry):
		return
	var node: Node3D = entry as Node3D
	if node == null:
		return
	var radius: float = BUILDING_RADIUS_MIN
	var def: Variant = entry.call("get_definition") if entry.has_method("get_definition") else null
	if def != null:
		var footprint: Variant = def.get("footprint")
		if footprint is Vector2:
			var size: Vector2 = footprint as Vector2
			radius = clampf(maxf(size.x, size.y) * BUILDING_RADIUS_RATIO, BUILDING_RADIUS_MIN, BUILDING_RADIUS_MAX)
		if String(def.get("building_id")) == "building.campfire":
			radius = 1.3
	_append_item(node.global_position, radius, radius, ALPHA_BUILDING, true)


func _scan_map_trees() -> void:
	if _map == null or not is_instance_valid(_map):
		return
	for container_name: String in ["Forests", "Dressing"]:
		var container: Node = _map.get_node_or_null(container_name)
		if container == null:
			continue
		for node: Node in container.find_children("*", "Node3D", true, false):
			var node_3d: Node3D = node as Node3D
			if node_3d == null or node_3d.get_child_count() == 0:
				continue
			var node_name: String = String(node_3d.name)
			if node_name.begins_with("DecoTree_"):
				_map_items.append(_make_item(node_3d.global_position, TREE_RADIUS, TREE_RADIUS, ALPHA_TREE))
			elif node_name.begins_with("Broadleaf_"):
				_map_items.append(_make_item(node_3d.global_position, BROADLEAF_RADIUS, BROADLEAF_RADIUS, ALPHA_BROADLEAF))
			elif node_name.begins_with("Sapling_"):
				_map_items.append(_make_item(node_3d.global_position, SAPLING_RADIUS, SAPLING_RADIUS, ALPHA_TREE))


func _append_item(world_pos: Vector3, radius_x: float, radius_z: float, alpha: float, _snap_to_ground: bool) -> void:
	if _static_items.size() >= MAX_INSTANCES:
		return
	_static_items.append(_make_item(world_pos, radius_x, radius_z, alpha))


func _make_item(world_pos: Vector3, radius_x: float, radius_z: float, alpha: float) -> Dictionary:
	var y: float = _ground_y(world_pos.x, world_pos.z) + SHADOW_LIFT
	return {
		"pos": Vector3(world_pos.x, y, world_pos.z), "rx": radius_x, "rz": radius_z, "alpha": alpha,
	}


func _refresh_units() -> void:
	_units.clear()
	if _world == null or not is_instance_valid(_world):
		return
	for player_id: int in _active_players:
		var units: Array = _world.call("get_units", player_id) as Array
		for entry: Variant in units:
			if not is_instance_valid(entry):
				continue
			var node: Node3D = entry as Node3D
			if node == null:
				continue
			# Track by instance id: a dead unit may be freed between refreshes.
			_units.append({"id": node.get_instance_id(), "radius": _unit_radius(entry)})


func _unit_radius(entry: Variant) -> float:
	var def: Variant = entry.call("get_definition") if entry.has_method("get_definition") else null
	var unit_id: String = String(def.get("unit_id")) if def != null else ""
	if unit_id.begins_with("hero."):
		return HERO_RADIUS
	if unit_id.contains("cavalry") or unit_id.contains("catapult") or unit_id.contains("siege"):
		return MOUNTED_RADIUS
	if unit_id.contains("worker") or (entry.has_method("is_worker") and bool(entry.call("is_worker"))):
		return WORKER_RADIUS
	return UNIT_RADIUS


func _write_static() -> void:
	var multimesh: MultiMesh = _mmi.multimesh
	_static_count = mini(_static_items.size(), MAX_INSTANCES - _units.size())
	for index: int in range(_static_count):
		var item: Dictionary = _static_items[index] as Dictionary
		multimesh.set_instance_transform(index, _blob_transform(item["pos"] as Vector3, float(item["rx"]), float(item["rz"])))
		multimesh.set_instance_color(index, Color(1.0, 1.0, 1.0, float(item["alpha"])))


func _write_units() -> void:
	var multimesh: MultiMesh = _mmi.multimesh
	var count: int = 0
	for entry: Dictionary in _units:
		var iid: int = int(entry["id"])
		if not is_instance_id_valid(iid):
			continue
		var node: Node3D = instance_from_id(iid) as Node3D
		if node == null:
			continue
		var slot: int = _static_count + count
		if slot >= MAX_INSTANCES:
			break
		var pos: Vector3 = node.global_position
		var radius: float = float(entry["radius"])
		var grounded := Vector3(pos.x, _ground_y(pos.x, pos.z) + SHADOW_LIFT, pos.z)
		multimesh.set_instance_transform(slot, _blob_transform(grounded, radius, radius))
		multimesh.set_instance_color(slot, Color(1.0, 1.0, 1.0, ALPHA_UNIT))
		count += 1
	_last_unit_count = count
	multimesh.visible_instance_count = _static_count + count


func _blob_transform(pos: Vector3, radius_x: float, radius_z: float) -> Transform3D:
	var flat: Basis = Basis(Vector3.RIGHT, -PI * 0.5)
	var scaled: Basis = flat * Basis.from_scale(Vector3(radius_x, radius_z, 1.0))
	return Transform3D(scaled, pos)


func _ground_y(x: float, z: float) -> float:
	if _definition != null:
		return TerrainShape.height_at(_definition, x, z)
	return 0.0
