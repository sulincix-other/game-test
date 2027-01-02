class_name ContactShadowField
extends Node3D
## Presentation-only grounding shadows: one MultiMesh of soft radial blobs
## drawn just above the terrain under units, buildings and trees so nothing
## reads as floating even outside the directional shadow cascade.
## No physics, no gameplay state. Hot path writes a packed float buffer
## (5 non-zero transform floats + colour per blob) and uploads it with a single
## multimesh_set_buffer call; unit ground height uses the entity's snapped Y
## (world keeps units on terrain) and culled VisualRoots are skipped.

const SHADER_PATH: String = "res://scripts/presentation/effects/contact_shadow.gdshader"
const MAX_INSTANCES: int = 6144
const CAPACITY_CHUNK: int = 256
const STRIDE: int = 16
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
const WORLD_SIGNALS: Array[StringName] = [
	&"entity_spawned", &"entity_removed", &"unit_trained",
	&"building_completed", &"building_upgraded", &"building_construction_canceled",
	&"tree_felled", &"sapling_planted", &"sapling_matured",
]

var _world: Node3D = null
var _map: Node3D = null
var _definition: MapDefinition = null
var _mmi: MultiMeshInstance3D = null
var _material: ShaderMaterial = null
var _buffer: PackedFloat32Array = PackedFloat32Array()
var _capacity: int = 0
var _map_items: Array[Dictionary] = []
var _building_items: Array[Dictionary] = []
var _tree_items: Array[Dictionary] = []
var _tree_slot_by_id: Dictionary = {}
var _tree_slot_by_entity_id: Dictionary = {}
var _tree_slot_instance_ids: Array[int] = []
var _tree_slot_entity_ids: Array[int] = []
var _static_write_indices: PackedInt32Array = PackedInt32Array()
var _tree_item_cache: Dictionary = {}
var _unit_nodes: Array[Node3D] = []
var _unit_roots: Array[Node3D] = []
var _unit_radii: PackedFloat32Array = PackedFloat32Array()
var _unit_radius_cache: Dictionary = {}
var _unit_root_cache: Dictionary = {}
var _get_units_callables: Dictionary = {}
var _active_players: Array[int] = [1, 2]
var _static_count: int = 0
var _unit_slots_ready: int = 0
var _building_signature: int = -1
var _tree_signature: int = -1
var _refresh_elapsed: float = 0.0
var _static_elapsed: float = 0.0
var _static_dirty: bool = true
var _buildings_dirty: bool = true
var _trees_dirty: bool = true
var _has_static_events: bool = false
var _known_building_ids: Dictionary = {}
var _known_tree_ids: Dictionary = {}
var _units_dirty: bool = true
var _auto_process: bool = true
var _hub: PresentationSignalHub = PresentationSignalHub.new()
var _timer: Timer = null
var _tick_count: int = 0


func _enter_tree() -> void:
	_schedule_next_tick()


func _ready() -> void:
	_schedule_next_tick()


func _exit_tree() -> void:
	_hub.disconnect_all()
	if _timer != null and is_instance_valid(_timer):
		_timer.stop()


func configure(world: Node3D, map: Node3D) -> void:
	_hub.disconnect_all()
	_world = world if world != null and is_instance_valid(world) else null
	_map = map if map != null and is_instance_valid(map) else null
	_has_static_events = false
	if _world != null:
		_connect_world_events()
		_has_static_events = (
			_world.has_signal(&"entity_spawned") and _world.has_signal(&"entity_removed")
			and _world.has_signal(&"tree_felled") and _world.has_signal(&"sapling_planted")
			and _world.has_signal(&"sapling_matured")
		)
	_definition = _map.get("definition") as MapDefinition if _map != null else null
	_active_players = _read_active_players()
	_get_units_callables.clear()
	if _world != null and _world.has_method("get_units"):
		for player_id: int in _active_players:
			_get_units_callables[player_id] = Callable(_world, &"get_units").bind(player_id)
	_ensure_multimesh()
	_map_items.clear()
	_building_items.clear()
	_tree_items.clear()
	_tree_slot_by_id.clear()
	_tree_slot_by_entity_id.clear()
	_tree_slot_instance_ids.clear()
	_tree_slot_entity_ids.clear()
	_static_write_indices.clear()
	_tree_item_cache.clear()
	_building_signature = -1
	_tree_signature = -1
	_static_count = 0
	_unit_slots_ready = 0
	_refresh_elapsed = 0.0
	_static_elapsed = 0.0
	_known_building_ids.clear()
	_known_tree_ids.clear()
	_unit_nodes.clear()
	_unit_roots.clear()
	_unit_radii.clear()
	_unit_radius_cache.clear()
	_unit_root_cache.clear()
	_mmi.multimesh.visible_instance_count = 0
	_static_dirty = true
	_buildings_dirty = true
	_trees_dirty = true
	_units_dirty = true
	_scan_map_trees()
	_refresh_all()
	_ensure_timer()
	_schedule_next_tick()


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
	multimesh.instance_count = 0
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


func _ensure_capacity(needed: int) -> void:
	var clamped: int = mini(needed, MAX_INSTANCES)
	if clamped <= _capacity:
		return
	var new_capacity: int = mini(
		MAX_INSTANCES,
		maxi(CAPACITY_CHUNK, ((clamped + CAPACITY_CHUNK - 1) / CAPACITY_CHUNK) * CAPACITY_CHUNK)
	)
	_capacity = new_capacity
	_buffer.resize(new_capacity * STRIDE)
	_buffer.fill(0.0)
	_mmi.multimesh.instance_count = new_capacity
	_mmi.multimesh.visible_instance_count = 0
	_unit_slots_ready = 0


func _process(delta: float) -> void:
	if not _auto_process:
		return
	_tick(delta)
	_schedule_next_tick()


func _tick(delta: float) -> void:
	if _world == null or not is_instance_valid(_world) or _mmi == null:
		return
	_refresh_elapsed += maxf(delta, 0.0)
	_static_elapsed += maxf(delta, 0.0)
	var units_due: bool = _refresh_elapsed >= REFRESH_INTERVAL
	var static_due: bool = _static_dirty or (
		not _has_static_events and _static_elapsed >= STATIC_REFRESH_INTERVAL
	)
	if not units_due and not static_due:
		return
	_tick_count += 1
	var static_start: int = -1
	if static_due:
		_static_elapsed = 0.0
		_static_dirty = false
		_static_write_indices.clear()
		_rebuild_static_if_needed()
	if units_due:
		_refresh_elapsed = 0.0
		if _units_dirty:
			_units_dirty = false
			_refresh_units()
	var static_before: int = _static_count
	_sync_static_write(static_start)
	if static_before != _static_count:
		_unit_slots_ready = 0
	if units_due or _static_count != static_before:
		_write_units()
	_flush()


func _ensure_timer() -> void:
	if _timer != null and is_instance_valid(_timer):
		return
	_timer = Timer.new()
	_timer.name = "ContactShadowTick"
	_timer.one_shot = true
	_timer.timeout.connect(_on_tick_timeout)
	add_child(_timer)


func _on_tick_timeout() -> void:
	if not _auto_process or _world == null or not is_instance_valid(_world):
		return
	var wait: float = _timer.wait_time if _timer != null and is_instance_valid(_timer) else REFRESH_INTERVAL
	_tick(wait)
	_schedule_next_tick()


func _schedule_next_tick() -> void:
	if _world == null or not is_instance_valid(_world) or _mmi == null:
		if _timer != null and is_instance_valid(_timer):
			_timer.stop()
		set_process(false)
		return
	if not _auto_process or not is_inside_tree():
		if _timer != null and is_instance_valid(_timer):
			_timer.stop()
		set_process(false)
		return
	set_process(false)
	_ensure_timer()
	var unit_wait: float = maxf(REFRESH_INTERVAL - _refresh_elapsed, 0.016)
	var static_wait: float = 0.016 if _static_dirty else maxf(STATIC_REFRESH_INTERVAL - _static_elapsed, 0.016)
	_timer.wait_time = maxf(minf(unit_wait, static_wait), 0.016)
	_timer.start(_timer.wait_time)


func _connect_world_events() -> void:
	_hub.connect_if_present(_world, &"entity_spawned", Callable(self, "_on_entity_spawned_changed"))
	_hub.connect_if_present(_world, &"entity_removed", Callable(self, "_on_entity_removed_changed"))
	_hub.connect_if_present(_world, &"unit_trained", Callable(self, "_on_units_changed"))
	_hub.connect_if_present(_world, &"building_completed", Callable(self, "_on_buildings_changed"))
	_hub.connect_if_present(_world, &"building_upgraded", Callable(self, "_on_buildings_changed"))
	_hub.connect_if_present(_world, &"building_construction_canceled", Callable(self, "_on_buildings_changed"))
	_hub.connect_if_present(_world, &"tree_felled", Callable(self, "_on_trees_changed"))
	_hub.connect_if_present(_world, &"sapling_planted", Callable(self, "_on_units_changed"))
	_hub.connect_if_present(_world, &"sapling_matured", Callable(self, "_on_sapling_matured_changed"))


func _on_entity_spawned_changed(entity: Variant = null) -> void:
	if entity is BuildingEntity:
		_buildings_dirty = true
		_static_dirty = true
	elif entity is ResourceNodeEntity:
		var node: ResourceNodeEntity = entity as ResourceNodeEntity
		if node.resource_kind == &"tree":
			_add_tree_item(node)
			_static_dirty = true
	_wake_shadow_pass()


func _on_entity_removed_changed(entity_id: Variant = null) -> void:
	var removed_id: int = int(entity_id) if (entity_id is int or entity_id is float) else 0
	if removed_id > 0:
		if _known_building_ids.has(removed_id):
			_known_building_ids.erase(removed_id)
			_buildings_dirty = true
			_static_dirty = true
		elif _known_tree_ids.has(removed_id):
			_remove_tree_item_by_entity_id(removed_id)
			_static_dirty = true
	_wake_shadow_pass()


func _add_tree_item(tree: Node3D) -> void:
	if tree == null or not is_instance_valid(tree):
		return
	var entity_id: int = _node_entity_id(tree)
	if _tree_slot_by_entity_id.has(entity_id):
		return
	var iid: int = int(tree.get_instance_id())
	var cached: Variant = _tree_item_cache.get(iid)
	if not (cached is Dictionary):
		cached = _make_item(tree.global_position, TREE_RADIUS, TREE_RADIUS, ALPHA_TREE)
		_tree_item_cache[iid] = cached
	var slot: int = _tree_items.size()
	_tree_items.append(cached as Dictionary)
	_tree_slot_instance_ids.append(iid)
	_tree_slot_entity_ids.append(entity_id)
	_tree_slot_by_id[iid] = slot
	_tree_slot_by_entity_id[entity_id] = slot
	_known_tree_ids[entity_id] = true
	_static_write_indices.append(_map_items.size() + slot)


func _remove_tree_item_by_entity_id(entity_id: int) -> void:
	_known_tree_ids.erase(entity_id)
	var raw_slot: Variant = _tree_slot_by_entity_id.get(entity_id)
	if raw_slot == null:
		return
	var slot: int = int(raw_slot)
	var last: int = _tree_items.size() - 1
	if slot < 0 or slot > last:
		_tree_slot_by_entity_id.erase(entity_id)
		return
	var tree_base: int = _map_items.size()
	if slot != last:
		var moved_entity_id: int = _tree_slot_entity_ids[last]
		var moved_iid: int = _tree_slot_instance_ids[last]
		_tree_items[slot] = _tree_items[last]
		_tree_slot_entity_ids[slot] = moved_entity_id
		_tree_slot_instance_ids[slot] = moved_iid
		_tree_slot_by_entity_id[moved_entity_id] = slot
		_tree_slot_by_id[moved_iid] = slot
		_static_write_indices.append(tree_base + slot)
	var removed_iid: int = _tree_slot_instance_ids[last]
	_tree_items.pop_back()
	_tree_slot_entity_ids.pop_back()
	_tree_slot_instance_ids.pop_back()
	_tree_slot_by_entity_id.erase(entity_id)
	_tree_slot_by_id.erase(removed_iid)
	_tree_item_cache.erase(removed_iid)


func _on_sapling_matured_changed(
	node_id: Variant = null, _world_position: Variant = null, _variant: Variant = null
) -> void:
	if _world == null or not is_instance_valid(_world):
		return
	var entity: Variant = null
	if _world.has_method("get_entity_by_id"):
		entity = _world.call("get_entity_by_id", int(node_id))
	if entity is ResourceNodeEntity and (entity as ResourceNodeEntity).resource_kind == &"tree":
		_add_tree_item(entity as ResourceNodeEntity)
		_static_dirty = true
		_wake_shadow_pass()


static func _node_entity_id(node: Node) -> int:
	var raw: Variant = node.get("entity_id")
	if raw is int or raw is float:
		return int(raw)
	return int(node.get_instance_id())


func _on_units_changed(_a: Variant = null, _b: Variant = null, _c: Variant = null, _d: Variant = null) -> void:
	_wake_shadow_pass()


func _on_buildings_changed(_a: Variant = null, _b: Variant = null, _c: Variant = null) -> void:
	_buildings_dirty = true
	_static_dirty = true
	_wake_shadow_pass()


func _on_trees_changed(_a: Variant = null, _b: Variant = null, _c: Variant = null) -> void:
	# Tree shadows are added/removed incrementally from entity signals; the
	# removed entity event (emitted right after tree_felled) owns slot removal.
	pass


func _on_world_entities_changed(_arg1: Variant = null, _arg2: Variant = null, _arg3: Variant = null, _arg4: Variant = null) -> void:
	_buildings_dirty = true
	_trees_dirty = true
	_static_dirty = true
	_wake_shadow_pass()


func _wake_shadow_pass() -> void:
	_units_dirty = true
	_refresh_elapsed = REFRESH_INTERVAL
	if _timer != null and is_instance_valid(_timer) and not _timer.is_stopped():
		_timer.stop()
	if _auto_process:
		set_process(true)


func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	_schedule_next_tick()


func is_idle_waiting() -> bool:
	return _timer != null and is_instance_valid(_timer) and not _timer.is_stopped()


func get_event_connection_count() -> int:
	return _hub.connection_count()


func get_tick_count() -> int:
	return _tick_count


func _refresh_all() -> void:
	if _world == null or not is_instance_valid(_world):
		return
	_static_dirty = false
	_units_dirty = false
	_static_elapsed = 0.0
	_refresh_elapsed = 0.0
	_static_write_indices.clear()
	_rebuild_static_if_needed()
	_refresh_units()
	_sync_static_write(0)
	_write_units()
	_flush()


func _flush() -> void:
	if _mmi == null or _capacity <= 0:
		return
	RenderingServer.multimesh_set_buffer(_mmi.multimesh.get_rid(), _buffer)


func _static_total_count() -> int:
	return _map_items.size() + _building_items.size() + _tree_items.size()


## Collects world trees/buildings when their signal flags are dirty. Static
## layout is map_items + tree_items + building_items (dynamic units follow), so
## tree felling only rewrites the swapped tree slot(s) plus the small building
## section instead of shifting/rewriting all ~1,700 tree shadow slots.
func _rebuild_static_if_needed() -> void:
	if _trees_dirty or not _has_static_events:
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
		if tree_sig != _tree_signature:
			_tree_signature = tree_sig
			_rebuild_tree_items(trees)
			_mark_all_building_slots_dirty()
	if _buildings_dirty or not _has_static_events:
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
		if building_sig != _building_signature:
			_building_signature = building_sig
			_building_items.clear()
			_known_building_ids.clear()
			for node: Node3D in buildings:
				_append_building(node)
				_known_building_ids[_node_entity_id(node)] = true
			_mark_all_building_slots_dirty()
	_buildings_dirty = false
	_trees_dirty = false


func _mark_all_building_slots_dirty() -> void:
	var building_start: int = _map_items.size() + _tree_items.size()
	for index: int in range(_building_items.size()):
		_static_write_indices.append(building_start + index)


func _rebuild_tree_items(trees: Array[Node3D]) -> void:
	_tree_items.clear()
	_tree_slot_by_id.clear()
	_tree_slot_by_entity_id.clear()
	_tree_slot_instance_ids.clear()
	_tree_slot_entity_ids.clear()
	_known_tree_ids.clear()
	var seen: Dictionary = {}
	var tree_base: int = _map_items.size()
	for tree: Node3D in trees:
		if tree == null or not is_instance_valid(tree):
			continue
		var entity_id: int = _node_entity_id(tree)
		_known_tree_ids[entity_id] = true
		var iid: int = int(tree.get_instance_id())
		seen[iid] = true
		var cached: Variant = _tree_item_cache.get(iid)
		if not (cached is Dictionary):
			cached = _make_item(tree.global_position, TREE_RADIUS, TREE_RADIUS, ALPHA_TREE)
			_tree_item_cache[iid] = cached
		var slot: int = _tree_items.size()
		_tree_items.append(cached as Dictionary)
		_tree_slot_instance_ids.append(iid)
		_tree_slot_entity_ids.append(entity_id)
		_tree_slot_by_id[iid] = slot
		_tree_slot_by_entity_id[entity_id] = slot
		_static_write_indices.append(tree_base + slot)
	if _tree_item_cache.size() > seen.size():
		for raw_id: Variant in _tree_item_cache.keys():
			if not seen.has(raw_id):
				_tree_item_cache.erase(raw_id)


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
	_unit_roots.clear()
	_unit_radii.clear()
	if _world == null or not is_instance_valid(_world):
		return
	for player_id: int in _active_players:
		var callable: Callable = _get_units_callables.get(player_id, Callable()) as Callable
		if not callable.is_valid():
			continue
		var units: Variant = callable.call()
		if not (units is Array):
			continue
		for entry: Variant in units as Array:
			if not is_instance_valid(entry):
				continue
			var node: Node3D = entry as Node3D
			if node == null:
				continue
			var iid: int = node.get_instance_id()
			var radius: float = float(_unit_radius_cache.get(iid, -1.0))
			if radius < 0.0:
				radius = _unit_radius(entry)
				if _unit_radius_cache.size() > 8192:
					_unit_radius_cache.clear()
				_unit_radius_cache[iid] = radius
			var vroot: Node3D = _unit_root_cache.get(iid) as Node3D
			if vroot == null:
				if entry.has_method("get_visual_root"):
					var raw_root: Variant = entry.call("get_visual_root")
					if raw_root is Node3D:
						vroot = raw_root as Node3D
						_unit_root_cache[iid] = vroot
			_unit_nodes.append(node)
			_unit_roots.append(vroot)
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
	var new_count: int = mini(_static_total_count(), maxi(MAX_INSTANCES - _unit_nodes.size(), 0))
	_ensure_capacity(new_count + _unit_nodes.size())
	if static_start >= 0:
		var start: int = mini(static_start, new_count)
		if new_count > _static_count:
			start = mini(start, _static_count)
		for index: int in range(start, new_count):
			_write_static_slot(index)
	elif new_count > _static_count:
		for index: int in range(_static_count, new_count):
			_write_static_slot(index)
	for raw_index: Variant in _static_write_indices:
		var index: int = int(raw_index)
		if index >= 0 and index < new_count:
			_write_static_slot(index)
	_static_write_indices.clear()
	if new_count != _static_count:
		_unit_slots_ready = 0
	_static_count = new_count


func _write_static_slot(index: int) -> void:
	var item: Dictionary = _static_item_at(index)
	var pos: Vector3 = item["pos"] as Vector3
	var rx: float = float(item["rx"])
	var base: int = index * STRIDE
	var buf: PackedFloat32Array = _buffer
	buf[base] = rx
	buf[base + 3] = pos.x
	buf[base + 6] = 1.0
	buf[base + 7] = pos.y
	buf[base + 9] = -rx
	buf[base + 11] = pos.z
	buf[base + 12] = 1.0
	buf[base + 13] = 1.0
	buf[base + 14] = 1.0
	buf[base + 15] = float(item["alpha"])


func _static_item_at(index: int) -> Dictionary:
	if index < _map_items.size():
		return _map_items[index]
	index -= _map_items.size()
	if index < _tree_items.size():
		return _tree_items[index]
	return _building_items[index - _tree_items.size()]


func _write_units() -> void:
	if _mmi == null:
		return
	var count: int = 0
	var unit_count: int = _unit_nodes.size()
	var limit: int = MAX_INSTANCES - _static_count
	if unit_count > limit:
		unit_count = limit
	_ensure_capacity(_static_count + unit_count)
	var buf: PackedFloat32Array = _buffer
	var buf_size: int = buf.size()
	for index: int in range(unit_count):
		var node: Node3D = _unit_nodes[index]
		if node == null or not is_instance_valid(node):
			continue
		var vroot: Node3D = _unit_roots[index]
		if vroot != null and is_instance_valid(vroot) and not vroot.visible:
			continue
		var slot: int = _static_count + count
		var base: int = slot * STRIDE
		if base + STRIDE > buf_size:
			break
		var pos: Vector3 = node.position
		var radius: float = _unit_radii[index]
		buf[base] = radius
		buf[base + 3] = pos.x
		buf[base + 6] = 1.0
		buf[base + 7] = pos.y + SHADOW_LIFT
		buf[base + 9] = -radius
		buf[base + 11] = pos.z
		count += 1
	if count > _unit_slots_ready:
		for index: int in range(_unit_slots_ready, count):
			var base: int = (_static_count + index) * STRIDE
			if base + STRIDE > buf_size:
				break
			buf[base + 12] = 1.0
			buf[base + 13] = 1.0
			buf[base + 14] = 1.0
			buf[base + 15] = ALPHA_UNIT
		_unit_slots_ready = count
	_mmi.multimesh.visible_instance_count = _static_count + count


func _ground_y(x: float, z: float) -> float:
	if _definition != null:
		return TerrainShape.height_at(_definition, x, z)
	return 0.0
