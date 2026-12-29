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
const STATIC_REFRESH_INTERVAL: float = 0.5
const DEFAULT_SHADOW_COLOR: Color = Color(0.04, 0.06, 0.12)
const FLAT_X: Vector3 = Vector3(1.0, 0.0, 0.0)
const FLAT_Y: Vector3 = Vector3(0.0, 0.0, -1.0)
const FLAT_Z: Vector3 = Vector3(0.0, 1.0, 0.0)

var _world: Node3D = null
var _map: Node3D = null
var _definition: MapDefinition = null
var _mmi: MultiMeshInstance3D = null
var _material: ShaderMaterial = null
var _map_items: Array[Dictionary] = []
var _building_items: Array[Dictionary] = []
var _tree_items: Array[Dictionary] = []
var _tree_order: Array[int] = []
var _tree_item_cache: Dictionary = {}
var _unit_nodes: Array[Node3D] = []
var _unit_radii: PackedFloat32Array = PackedFloat32Array()
var _unit_radius_cache: Dictionary = {}
var _active_players: Array[int] = [1, 2]
var _static_count: int = 0
var _building_signature: int = -1
var _tree_signature: int = -1
var _refresh_elapsed: float = 0.0
var _static_elapsed: float = 0.0


func configure(world: Node3D, map: Node3D) -> void:
	_world = world if world != null and is_instance_valid(world) else null
	_map = map if map != null and is_instance_valid(map) else null
	_definition = _map.get("definition") as MapDefinition if _map != null else null
	_active_players = _read_active_players()
	_ensure_multimesh()
	_map_items.clear()
	_building_items.clear()
	_tree_items.clear()
	_tree_order.clear()
	_tree_item_cache.clear()
	_building_signature = -1
	_tree_signature = -1
	_static_count = 0
	_refresh_elapsed = 0.0
	_static_elapsed = 0.0
	_unit_nodes.clear()
	_unit_radii.clear()
	_unit_radius_cache.clear()
	_mmi.multimesh.visible_instance_count = 0
	_scan_map_trees()
	_refresh_all()


func get_shadow_instance_count() -> int:
	return _static_count + _unit_nodes.size()


## Instances actually written to the MultiMesh on the last refresh.
func get_visible_shadow_count() -> int:
	if _mmi == null or not is_instance_valid(_mmi) or _mmi.multimesh == null:
		return 0
	return _mmi.multimesh.visible_instance_count


func get_tracked_unit_count() -> int:
	return _unit_nodes.size()


func get_static_shadow_count() -> int:
	return mini(_static_total_count(), MAX_INSTANCES)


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
	_static_elapsed += delta
	var units_due: bool = _refresh_elapsed >= REFRESH_INTERVAL
	var static_due: bool = _static_elapsed >= STATIC_REFRESH_INTERVAL
	if not units_due and not static_due:
		return
	var static_start: int = -1
	if static_due:
		_static_elapsed = 0.0
		static_start = _rebuild_static_if_needed()
	if units_due:
		_refresh_elapsed = 0.0
		_refresh_units()
	var static_before: int = _static_count
	_sync_static_write(static_start)
	if units_due or _static_count != static_before: _write_units()


func _refresh_all() -> void:
	if _world == null or not is_instance_valid(_world):
		return
	_rebuild_static_if_needed()
	_refresh_units()
	_sync_static_write(0)
	_write_units()


func _static_total_count() -> int:
	return _map_items.size() + _building_items.size() + _tree_items.size()


## Collects world buildings/trees once per static check (0.5 s cadence), reuses
## cached tree items and returns the first static slot that must be rewritten
## (-1 when the static set is unchanged).
func _rebuild_static_if_needed() -> int:
	var buildings: Array[Node3D] = []
	var building_sig: int = 17
	for player_id: int in _active_players:
		var raw_buildings: Variant = _world.call("get_buildings", player_id)
		if raw_buildings is Array:
			for entry: Variant in raw_buildings as Array:
				if not (entry is Node3D) or not is_instance_valid(entry as Node3D):
					continue
				var node: Node3D = entry as Node3D
				buildings.append(node)
				building_sig = building_sig * 31 + int(node.get_instance_id())
	var trees: Array[Node3D] = []
	var tree_sig: int = 19
	var raw_trees: Variant = _world.call("get_tree_nodes")
	if raw_trees is Array:
		for entry: Variant in raw_trees as Array:
			if not is_instance_valid(entry):
				continue
			var tree: Node3D = entry as Node3D
			if tree == null:
				continue
			trees.append(tree)
			tree_sig = tree_sig * 31 + int(tree.get_instance_id())
	var start: int = -1
	if building_sig != _building_signature:
		_building_signature = building_sig
		_building_items.clear()
		for node: Node3D in buildings:
			_append_building(node)
		start = _map_items.size()
	if tree_sig != _tree_signature:
		_tree_signature = tree_sig
		var first_diff: int = _rebuild_tree_items(trees)
		var tree_start: int = _map_items.size() + _building_items.size() + first_diff
		start = tree_start if start < 0 else mini(start, tree_start)
	return start


func _rebuild_tree_items(trees: Array[Node3D]) -> int:
	_tree_items.clear()
	var seen: Dictionary = {}
	var new_order: Array[int] = []
	var first_diff: int = _tree_order.size()
	for tree: Node3D in trees:
		var iid: int = int(tree.get_instance_id())
		var index: int = new_order.size()
		new_order.append(iid)
		if index < first_diff and (index >= _tree_order.size() or _tree_order[index] != iid):
			first_diff = index
		seen[iid] = true
		var cached: Variant = _tree_item_cache.get(iid)
		if cached is Dictionary:
			_tree_items.append(cached as Dictionary)
			continue
		var item: Dictionary = _make_item(tree.global_position, TREE_RADIUS, TREE_RADIUS, ALPHA_TREE)
		_tree_item_cache[iid] = item
		_tree_items.append(item)
	_tree_order = new_order
	if _tree_item_cache.size() > seen.size():
		for raw_id: Variant in _tree_item_cache.keys():
			if not seen.has(raw_id):
				_tree_item_cache.erase(raw_id)
	return mini(first_diff, new_order.size())


func _append_building(node: Node3D) -> void:
	if node == null:
		return
	var radius: float = BUILDING_RADIUS_MIN
	var def: Variant = node.call("get_definition") if node.has_method("get_definition") else null
	if def != null:
		var footprint: Variant = def.get("footprint")
		if footprint is Vector2:
			var size: Vector2 = footprint as Vector2
			radius = clampf(maxf(size.x, size.y) * BUILDING_RADIUS_RATIO, BUILDING_RADIUS_MIN, BUILDING_RADIUS_MAX)
		if String(def.get("building_id")) == "building.campfire":
			radius = 1.3
	_building_items.append(_make_item(node.global_position, radius, radius, ALPHA_BUILDING))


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


func _make_item(world_pos: Vector3, radius_x: float, radius_z: float, alpha: float) -> Dictionary:
	var y: float = _ground_y(world_pos.x, world_pos.z) + SHADOW_LIFT
	return {
		"pos": Vector3(world_pos.x, y, world_pos.z), "rx": radius_x, "rz": radius_z, "alpha": alpha,
	}


func _refresh_units() -> void:
	_unit_nodes.clear()
	_unit_radii.clear()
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
			var iid: int = node.get_instance_id()
			var radius: float = float(_unit_radius_cache.get(iid, -1.0))
			if radius < 0.0:
				radius = _unit_radius(entry)
				if _unit_radius_cache.size() > 4096:
					_unit_radius_cache.clear()
				_unit_radius_cache[iid] = radius
			_unit_nodes.append(node)
			_unit_radii.append(radius)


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


func _sync_static_write(static_start: int) -> void:
	var multimesh: MultiMesh = _mmi.multimesh
	var new_count: int = mini(_static_total_count(), maxi(MAX_INSTANCES - _unit_nodes.size(), 0))
	var start: int = -1
	if static_start >= 0:
		start = mini(static_start, new_count)
		if new_count > _static_count:
			start = mini(start, _static_count)
	elif new_count > _static_count:
		start = _static_count
	if start >= 0:
		for index: int in range(start, new_count):
			var item: Dictionary = _static_item_at(index)
			multimesh.set_instance_transform(index, _blob_transform(item["pos"] as Vector3, float(item["rx"]), float(item["rz"])))
			multimesh.set_instance_color(index, Color(1.0, 1.0, 1.0, float(item["alpha"])))
	_static_count = new_count


func _static_item_at(index: int) -> Dictionary:
	if index < _map_items.size():
		return _map_items[index]
	index -= _map_items.size()
	if index < _building_items.size():
		return _building_items[index]
	return _tree_items[index - _building_items.size()]


func _write_units() -> void:
	var multimesh: MultiMesh = _mmi.multimesh
	var rid: RID = multimesh.get_rid()
	var count: int = 0
	var unit_color := Color(1.0, 1.0, 1.0, ALPHA_UNIT)
	for index: int in range(_unit_nodes.size()):
		var node: Node3D = _unit_nodes[index]
		if node == null or not is_instance_valid(node):
			continue
		var slot: int = _static_count + count
		if slot >= MAX_INSTANCES:
			break
		var pos: Vector3 = node.global_position
		var radius: float = _unit_radii[index]
		var grounded := Vector3(pos.x, _ground_y(pos.x, pos.z) + SHADOW_LIFT, pos.z)
		RenderingServer.multimesh_instance_set_transform(rid, slot, _blob_transform(grounded, radius, radius))
		RenderingServer.multimesh_instance_set_color(rid, slot, unit_color)
		count += 1
	multimesh.visible_instance_count = _static_count + count


func _blob_transform(pos: Vector3, radius_x: float, radius_z: float) -> Transform3D:
	return Transform3D(Basis(FLAT_X * radius_x, FLAT_Y * radius_z, FLAT_Z), pos)


func _ground_y(x: float, z: float) -> float:
	if _definition != null:
		return TerrainShape.height_at(_definition, x, z)
	return 0.0
