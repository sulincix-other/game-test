class_name GarrisonAuraVisualLayer
extends Node3D
## Selection-only world-space aura rings for garrison-capable hosts.
##
## Hidden by default: no children and `visible = false` until [method sync_selection]
## (or [method show_for_building]) receives at least one own, living, constructed
## Town Center or defensive tower. Enemy/other/unit selections and an empty
## selection clear the layer completely. Selecting a host draws its own aura
## ring (gold) plus the aura ring of every defensive tower linked into its
## effective cluster (blue), including transitive chains resolved by
## [GarrisonAlarmRules].
##
## Presentation-only: no gameplay state is read or written beyond building
## records, and no physics bodies/colliders are ever created (raycast picking
## and unit movement are unaffected).

const NODE_NAME: String = "GarrisonAuraVisualLayer"
const ANCHOR_COLOR: Color = Color("#f2cf63")
const LINKED_COLOR: Color = Color("#6fb9ff")
const RING_THICKNESS: float = 0.16
const RING_Y: float = 0.08
const RING_ALPHA: float = 0.62
const RING_SEGMENTS: int = 48
const RING_SIDES: int = 6
const MIN_RING_RADIUS: float = 0.5

var _rings: Dictionary = {}
var _visible_host_ids: Array[int] = []
var _signature: String = ""
var _rebuild_count: int = 0
var _sync_count: int = 0
var _selection_cleared_count: int = 0
var _auto_register: bool = true


func _init() -> void:
	name = NODE_NAME
	visible = false
	set_process(false)


## Reconciles visible aura rings with the current local selection.
## [param selected_entities] may contain runtime building entities or records;
## [param buildings] is the full own-building list (e.g. world.get_buildings)
## used to discover linked defensive towers. Pass `[]` to draw only selected
## hosts without linked auras.
func sync_selection(selected_entities: Array, local_player_id: int, buildings: Array = []) -> void:
	_sync_count += 1
	var anchors: Array[Dictionary] = []
	var seen_anchors: Dictionary = {}
	for raw_entity: Variant in selected_entities:
		var record: Dictionary = _resolve_selected_record(raw_entity, buildings)
		if record.is_empty():
			continue
		if not _is_selectable_own_host(record, local_player_id):
			continue
		var anchor_id: int = int(record["entity_id"])
		if seen_anchors.has(anchor_id):
			continue
		seen_anchors[anchor_id] = true
		anchors.append(record)
	anchors.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["entity_id"]) < int(b["entity_id"])
	)
	if anchors.is_empty():
		_clear_visuals(true)
		return
	var ring_entries: Dictionary = {}
	var ordered_ids: Array[int] = []
	for anchor: Dictionary in anchors:
		var anchor_id: int = int(anchor["entity_id"])
		var cluster: Dictionary = GarrisonAlarmRules.resolve_aura_cluster(anchor, buildings)
		if cluster.is_empty():
			continue
		for raw_ring: Variant in (cluster["rings"] as Array):
			var ring: Dictionary = raw_ring as Dictionary
			var ring_id: int = int(ring["entity_id"])
			if ring_entries.has(ring_id):
				var existing: Dictionary = ring_entries[ring_id] as Dictionary
				if bool(ring["is_anchor"]) and not bool(existing["is_anchor"]):
					ring_entries[ring_id] = ring.duplicate(true)
				continue
			ring_entries[ring_id] = ring.duplicate(true)
			ordered_ids.append(ring_id)
	var visible_hosts: Array[int] = []
	for anchor: Dictionary in anchors:
		var anchor_id: int = int(anchor["entity_id"])
		if anchor_id > 0 and not visible_hosts.has(anchor_id):
			visible_hosts.append(anchor_id)
	visible_hosts.sort()
	_visible_host_ids = visible_hosts
	var new_signature: String = _build_signature(ordered_ids, ring_entries)
	if new_signature == _signature:
		_apply_visibility_state()
		return
	_signature = new_signature
	_rebuild_visuals(ordered_ids, ring_entries)


## Shows the aura cluster of one building directly. When [param linked_rings]
## is empty the cluster is resolved from [param buildings]; when supplied it is
## treated as a `get_garrison_effective_aura()["rings"]` list. Returns true when
## at least one ring is shown. [param local_player_id] 0 adopts the building's
## own owner; a mismatch hides the layer (enemy/other player's host).
func show_for_building(
	building: Variant,
	linked_rings: Array = [],
	buildings: Array = [],
	local_player_id: int = 0
) -> bool:
	_sync_count += 1
	var record: Dictionary = GarrisonAlarmRules.building_record_from_entity(building)
	var expected_owner: int = local_player_id if local_player_id > 0 else int(record.get("owner_player_id", 0))
	if record.is_empty() or not _is_selectable_own_host(record, expected_owner):
		_clear_visuals(true)
		return false
	var rings: Array = []
	var host_ids: Array[int] = [int(record["entity_id"])]
	if not linked_rings.is_empty():
		var anchor_id: int = int(record["entity_id"])
		var anchor_radius: float = GarrisonCatalog.get_aura_radius(record["building_id"] as StringName)
		rings.append({
			"entity_id": anchor_id,
			"building_id": record["building_id"],
			"position": record["position"],
			"radius": anchor_radius,
			"is_anchor": true,
		})
		for raw_ring: Variant in linked_rings:
			if not (raw_ring is Dictionary):
				continue
			var ring: Dictionary = raw_ring as Dictionary
			var ring_id: int = int(ring.get("entity_id", 0))
			var ring_pos: Variant = ring.get("position", null)
			var ring_radius: float = float(ring.get("radius", 0.0))
			if ring_id <= 0 or ring_id == anchor_id or not (ring_pos is Vector3):
				continue
			if not is_finite(ring_radius) or ring_radius <= 0.0:
				continue
			if host_ids.has(ring_id):
				continue
			host_ids.append(ring_id)
			rings.append({
				"entity_id": ring_id,
				"building_id": ring.get("building_id", &""),
				"position": ring_pos,
				"radius": ring_radius,
				"is_anchor": false,
			})
	else:
		var cluster: Dictionary = GarrisonAlarmRules.resolve_aura_cluster(record, buildings)
		if cluster.is_empty():
			_clear_visuals(true)
			return false
		rings = cluster["rings"] as Array
		host_ids = cluster["host_ids"] as Array[int]
	var ring_entries: Dictionary = {}
	var ordered_ids: Array[int] = []
	for raw_ring: Variant in rings:
		var ring: Dictionary = raw_ring as Dictionary
		var ring_id: int = int(ring.get("entity_id", 0))
		if ring_id <= 0 or ring_entries.has(ring_id):
			continue
		ring_entries[ring_id] = ring.duplicate(true)
		ordered_ids.append(ring_id)
	host_ids.sort()
	_visible_host_ids = host_ids
	_signature = _build_signature(ordered_ids, ring_entries)
	_rebuild_visuals(ordered_ids, ring_entries)
	return not _rings.is_empty()


## Convenience glue for the match scene: reads own buildings from [param world]
## when it exposes `get_buildings(player_id)`.
func sync_from_world(world: Variant, selected_entities: Array, local_player_id: int) -> void:
	var buildings: Array = []
	if world != null and is_instance_valid(world) and world.has_method("get_buildings"):
		var raw: Variant = world.call("get_buildings", local_player_id)
		if raw is Array:
			buildings = raw as Array
	sync_selection(selected_entities, local_player_id, buildings)


## Hides and frees every aura ring (called on deselect, empty selection or
## match teardown).
func clear() -> void:
	_clear_visuals(true)


## True when at least one aura ring is currently shown.
func has_visible_auras() -> bool:
	return visible and not _rings.is_empty()


## Number of aura ring nodes currently alive.
func get_ring_count() -> int:
	return _rings.size()


## Sorted entity ids of the selected own valid anchor hosts driving the layer.
func get_visible_host_ids() -> Array[int]:
	return _visible_host_ids.duplicate()


## Entity ids of every drawn ring circle (anchor + linked towers), sorted.
func get_ring_entity_ids() -> Array[int]:
	var ids: Array[int] = []
	for raw_key: Variant in _rings.keys():
		ids.append(int(raw_key))
	ids.sort()
	return ids


## True when a ring is drawn for [param entity_id].
func has_ring(entity_id: int) -> bool:
	return _rings.has(entity_id)


## Torus outer radius of the ring for [param entity_id], or 0.0.
func get_ring_radius(entity_id: int) -> float:
	var node: MeshInstance3D = _rings.get(entity_id, null) as MeshInstance3D
	if node == null or not is_instance_valid(node):
		return 0.0
	var mesh: TorusMesh = node.mesh as TorusMesh
	return mesh.outer_radius if mesh != null else 0.0


## Ring colour for [param entity_id]; transparent black when no ring exists.
func get_ring_color(entity_id: int) -> Color:
	var node: MeshInstance3D = _rings.get(entity_id, null) as MeshInstance3D
	if node == null or not is_instance_valid(node):
		return Color(0.0, 0.0, 0.0, 0.0)
	var material: StandardMaterial3D = node.material_override as StandardMaterial3D
	return material.albedo_color if material != null else Color(0.0, 0.0, 0.0, 0.0)


## True when the ring for [param entity_id] is the selected anchor (gold) and
## not a linked defensive tower aura (blue).
func is_ring_anchor(entity_id: int) -> bool:
	var node: MeshInstance3D = _rings.get(entity_id, null) as MeshInstance3D
	if node == null or not is_instance_valid(node):
		return false
	return bool(node.get_meta(&"is_anchor", false))


## Ring node for tests/glue (null when absent).
func get_ring_node(entity_id: int) -> MeshInstance3D:
	return _rings.get(entity_id, null) as MeshInstance3D


## World position of the ring node for [param entity_id], or Vector3.INF.
func get_ring_position(entity_id: int) -> Vector3:
	var node: MeshInstance3D = _rings.get(entity_id, null) as MeshInstance3D
	if node == null or not is_instance_valid(node):
		return Vector3.INF
	return node.position


func get_sync_count() -> int:
	return _sync_count


func get_rebuild_count() -> int:
	return _rebuild_count


func get_selection_cleared_count() -> int:
	return _selection_cleared_count


## Helper for tests/teardown: disables deterministic name registration.
func set_auto_register(enabled: bool) -> void:
	_auto_register = enabled
	var _unused: bool = _auto_register


## Total ring meshes directly under this layer (no physics nodes are ever added).
func get_ring_mesh_count() -> int:
	var count: int = 0
	for child: Node in get_children():
		if child is MeshInstance3D:
			count += 1
	return count


func _resolve_selected_record(raw_entity: Variant, buildings: Array) -> Dictionary:
	if raw_entity is int:
		var wanted_id: int = int(raw_entity)
		for raw_building: Variant in buildings:
			var building_record: Dictionary = GarrisonAlarmRules.building_record_from_entity(raw_building)
			if not building_record.is_empty() and int(building_record["entity_id"]) == wanted_id:
				return building_record
		return {}
	return GarrisonAlarmRules.building_record_from_entity(raw_entity)


func _is_selectable_own_host(record: Dictionary, local_player_id: int) -> bool:
	if record.is_empty():
		return false
	if local_player_id <= 0 or int(record.get("owner_player_id", 0)) != local_player_id:
		return false
	if not bool(record.get("alive", false)) or not bool(record.get("constructed", false)):
		return false
	if int(record.get("entity_id", 0)) <= 0:
		return false
	return GarrisonCatalog.is_host(record.get("building_id", &"") as StringName)


func _build_signature(ordered_ids: Array[int], entries: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for host_id: int in _visible_host_ids:
		parts.append("h%d" % host_id)
	for ring_id: int in ordered_ids:
		var ring: Dictionary = entries[ring_id] as Dictionary
		var pos: Vector3 = ring["position"] as Vector3
		parts.append("r%d:%s:%.2f:%.2f:%.2f:%d" % [
			ring_id, str(ring["building_id"]), pos.x, pos.z,
			float(ring["radius"]), 1 if bool(ring["is_anchor"]) else 0,
		])
	return "|".join(parts)


func _rebuild_visuals(ordered_ids: Array[int], entries: Dictionary) -> void:
	_clear_nodes_only()
	for ring_id: int in ordered_ids:
		var ring: Dictionary = entries[ring_id] as Dictionary
		var is_anchor: bool = bool(ring["is_anchor"])
		var radius: float = maxf(float(ring["radius"]), MIN_RING_RADIUS)
		var position: Vector3 = ring["position"] as Vector3
		var node: MeshInstance3D = _build_ring_node(ring_id, radius, is_anchor)
		node.position = Vector3(position.x, RING_Y, position.z)
		add_child(node)
		_rings[ring_id] = node
		_rebuild_count += 1
	_apply_visibility_state()


func _apply_visibility_state() -> void:
	visible = not _rings.is_empty()


func _clear_visuals(count_cleared: bool) -> void:
	_clear_nodes_only()
	_visible_host_ids.clear()
	_signature = ""
	if count_cleared:
		_selection_cleared_count += 1
	visible = false


func _clear_nodes_only() -> void:
	for raw_key: Variant in _rings.keys():
		var node: MeshInstance3D = _rings[raw_key] as MeshInstance3D
		if node != null and is_instance_valid(node):
			if node.get_parent() == self:
				remove_child(node)
			node.queue_free()
	_rings.clear()


func _build_ring_node(ring_id: int, radius: float, is_anchor: bool) -> MeshInstance3D:
	var color: Color = ANCHOR_COLOR if is_anchor else LINKED_COLOR
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(radius - RING_THICKNESS, 0.05)
	torus.outer_radius = radius
	torus.rings = RING_SEGMENTS
	torus.ring_segments = RING_SIDES
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color.r, color.g, color.b, RING_ALPHA)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.emission_enabled = true
	material.emission = color * 0.55
	var instance := MeshInstance3D.new()
	instance.name = "GarrisonAuraRing_%d" % ring_id
	instance.mesh = torus
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.set_meta(&"ring_entity_id", ring_id)
	instance.set_meta(&"is_anchor", is_anchor)
	instance.set_meta(&"radius", radius)
	return instance
