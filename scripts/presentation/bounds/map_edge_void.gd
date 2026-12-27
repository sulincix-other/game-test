class_name MapEdgeVoid
extends Node3D
## Presentation-only black void that starts exactly at the playable bounds.
##
## Pure visuals: one MeshInstance3D with an unshaded, fog-free black
## StandardMaterial3D and no collision body, so picking, navigation and
## gameplay never see it. The mesh is an expanding ring fan whose inner loop
## sits on the terrain edge at the playable bounds perimeter and whose outer
## rings continue far past the RTS and third-person camera far planes.
##
## Flush maps (playable bounds == ground rect, the authored preset baseline)
## start the black immediately on the terrain edge: the inner loop samples the
## edge surface and sits FLUSH_EDGE_SINK below it so the terrain edge always
## occludes the seam without a lifted-sheet gap, and outer rings begin at
## OUTER_RING_OFFSETS[0] with no cover pad. Legacy/synthetic definitions whose
## playable bounds sit inside a larger ground rect keep the margin cover rings
## above the local ground/water height so no terrain strip pokes through.
## Attaching hides the map's Backdrop and presentation scenery outside bounds.

const NODE_NAME: String = "MapEdgeVoid"
const MESH_NODE_NAME: String = "VoidMesh"
const MATERIAL_NAME: StringName = &"MapEdgeVoidMaterial"
const BACKDROP_NODE_NAME: StringName = &"Backdrop"
## Target spacing between perimeter samples along each bounds edge (metres).
const EDGE_SAMPLE_SPACING: float = 0.75
## Lift above the sampled terrain/water surface for legacy margin cover rings.
const EDGE_EPSILON: float = 0.045
## Flush maps drop the inner loop this far below the analytic terrain/water
## edge. The visible terrain mesh is piecewise linear between its grid vertices
## and can sit up to ~0.22 m above/below analytic height_at on the perimeter;
## keeping the void below the edge guarantees no background slit opens under
## the sheet from any playable camera while still meeting the terrain silhouette.
const FLUSH_EDGE_SINK: float = 0.35
## Margin at or below this is treated as flush (playable == ground rect).
const FLUSH_MARGIN_EPSILON: float = 0.001
## Legacy-only ring spacing while covering a terrain margin outside bounds.
const MARGIN_RING_STEP: float = 1.0
## Legacy-only extra outward cover past a terrain ground edge (hides seams).
const MARGIN_COVER_PAD: float = 0.75
## Distance between height samples along each outward perimeter ray.
const RAY_SAMPLE_SPACING: float = 0.4
## Outer ring offsets measured outward from the cover ring (metres).
const OUTER_RING_OFFSETS: Array[float] = [2.0, 5.0, 12.0, 30.0, 70.0, 160.0, 360.0, 800.0, 1600.0, 3200.0]
## Gentle rise far away so the void reaches the camera far-plane horizon.
const OUTER_RISE_SLOPE: float = 0.015
## Scenery whose world centre lies outside bounds.grow(this) is hidden.
const SCENERY_BOUNDS_TOLERANCE: float = 0.05

var _map: Node3D = null
var _definition: MapDefinition = null
var _bounds: Rect2 = Rect2()
var _margin: float = 0.0
var _flush: bool = false
var _outer_extent: float = 0.0
var _material: StandardMaterial3D = null
var _mesh_instance: MeshInstance3D = null
var _hidden_backdrop: Node3D = null
var _hidden_scenery: Array[Node3D] = []
var _pruned_multimesh_instances: int = 0


## Creates and attaches a void node under [param parent] for [param map].
static func attach(parent: Node, map: Node3D, definition: MapDefinition = null) -> MapEdgeVoid:
	var void_node := MapEdgeVoid.new()
	void_node.name = NODE_NAME
	if parent != null:
		parent.add_child(void_node)
	void_node.bind(map, definition)
	return void_node


## Binds to [param map] (listening for future map rebuilds) and rebuilds.
func bind(map: Node3D, definition: MapDefinition = null) -> void:
	if _map != null and is_instance_valid(_map) and _map != map:
		if _map.has_signal("map_ready") and _map.is_connected("map_ready", _on_map_ready):
			_map.disconnect("map_ready", _on_map_ready)
	_map = map
	if _map != null and is_instance_valid(_map) and _map.has_signal("map_ready"):
		if not _map.is_connected("map_ready", _on_map_ready):
			_map.connect("map_ready", _on_map_ready)
	rebuild(definition)


## Rebuilds the void mesh and re-hides backdrop/out-of-bounds scenery for
## [param definition] (defaults to the bound map's current definition).
func rebuild(definition: MapDefinition = null) -> void:
	_restore_hidden_scenery()
	_definition = _resolve_definition(definition)
	_clear_mesh()
	_bounds = Rect2()
	_margin = 0.0
	_flush = false
	_outer_extent = 0.0
	if _definition == null:
		return
	_bounds = _definition.playable_bounds
	if _bounds.size.x <= 0.0 or _bounds.size.y <= 0.0:
		return
	_margin = _compute_margin(_definition)
	_flush = _margin <= 0.0
	_outer_extent = _compute_outer_extent(_definition)
	_material = _create_material()
	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.name = MESH_NODE_NAME
	_mesh_instance.mesh = _build_mesh(_definition)
	_mesh_instance.material_override = _material
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh_instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(_mesh_instance)
	_hide_backdrop()
	_hide_out_of_bounds_scenery()


## Playable bounds the void surrounds.
func get_bounds() -> Rect2:
	return _bounds


## Distance from playable bounds to the ground rect edge; 0.0 when flush.
func get_margin() -> float:
	return _margin


## True when playable bounds coincide with the ground rect (no hidden rim);
## the black void then begins directly on the terrain mesh edge.
func is_flush() -> bool:
	return _flush


## How far beyond the playable bounds perimeter the void mesh extends.
func get_outer_extent() -> float:
	return _outer_extent


## Shared unshaded black material applied to the void mesh.
func get_void_material() -> StandardMaterial3D:
	return _material


## Visual-only void mesh instance (never a physics body).
func get_mesh_instance() -> MeshInstance3D:
	return _mesh_instance


## True while the map's Backdrop node exists and is hidden by this void.
func is_backdrop_hidden() -> bool:
	return (
		_hidden_backdrop != null and is_instance_valid(_hidden_backdrop)
		and not _hidden_backdrop.visible
	)


## Number of scenery nodes hidden because they lay outside the playable bounds.
func get_hidden_scenery_count() -> int:
	var count: int = 0
	for node: Node3D in _hidden_scenery:
		if is_instance_valid(node):
			count += 1
	return count


## MultiMesh instances zero-scaled because their transform lay outside bounds.
func get_pruned_multimesh_instance_count() -> int:
	return _pruned_multimesh_instances


func _on_map_ready() -> void:
	if _map == null or not is_instance_valid(_map):
		return
	rebuild(null)


# --- Mesh construction ------------------------------------------------------

func _resolve_definition(definition: MapDefinition) -> MapDefinition:
	if definition != null:
		return definition
	if _map == null or not is_instance_valid(_map):
		return null
	if _map.has_method("get_definition"):
		var fetched: Variant = _map.call("get_definition")
		if fetched is MapDefinition:
			return fetched as MapDefinition
	var raw: Variant = _map.get("definition")
	if raw is MapDefinition:
		return raw as MapDefinition
	return null


## Flat unshaded black: ignores lights, ambient, fog and shadows.
func _create_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.resource_name = MATERIAL_NAME
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.0, 0.0, 0.0, 1.0)
	material.disable_ambient_light = true
	material.disable_fog = true
	material.disable_receive_shadows = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _compute_margin(definition: MapDefinition) -> float:
	var half: Vector2 = definition.ground_size * 0.5
	var bounds: Rect2 = definition.playable_bounds
	var west: float = bounds.position.x + half.x
	var east: float = half.x - bounds.end.x
	var north: float = bounds.position.y + half.y
	var south: float = half.y - bounds.end.y
	var raw: float = maxf(maxf(west, east), maxf(north, south))
	if raw <= FLUSH_MARGIN_EPSILON:
		return 0.0
	return raw


func _compute_outer_extent(definition: MapDefinition) -> float:
	var margin: float = _compute_margin(definition)
	var cover: float = 0.0 if margin <= 0.0 else margin + MARGIN_COVER_PAD
	return cover + OUTER_RING_OFFSETS[OUTER_RING_OFFSETS.size() - 1]


func _definition_has_water(definition: MapDefinition) -> bool:
	if definition.has_water():
		return true
	var radii: Variant = definition.get("extra_water_radii")
	if radii is PackedFloat32Array and not (radii as PackedFloat32Array).is_empty():
		return true
	if radii is Array and not (radii as Array).is_empty():
		return true
	return false


func _water_floor(definition: MapDefinition) -> float:
	if not _definition_has_water(definition):
		return -INF
	return definition.water_level + EDGE_EPSILON


## Builds the ring fan: loop points ordered N (west->east), E (north->south),
## S (east->west), W (south->north); outward normals are (+x/-x/+z/-z).
func _loop_normals(count_x: int, count_z: int) -> PackedVector2Array:
	var normals := PackedVector2Array()
	for _i: int in range(count_x):
		normals.append(Vector2(0.0, -1.0))
	for _i: int in range(count_z):
		normals.append(Vector2(1.0, 0.0))
	for _i: int in range(count_x):
		normals.append(Vector2(0.0, 1.0))
	for _i: int in range(count_z):
		normals.append(Vector2(-1.0, 0.0))
	return normals


func _loop_points(bounds: Rect2, offset: float, count_x: int, count_z: int) -> PackedVector2Array:
	var x0: float = bounds.position.x - offset
	var z0: float = bounds.position.y - offset
	var x1: float = bounds.end.x + offset
	var z1: float = bounds.end.y + offset
	var sx: float = (x1 - x0) / float(count_x)
	var sz: float = (z1 - z0) / float(count_z)
	var points := PackedVector2Array()
	for i: int in range(count_x):
		points.append(Vector2(x0 + sx * float(i), z0))
	for i: int in range(count_z):
		points.append(Vector2(x1, z0 + sz * float(i)))
	for i: int in range(count_x):
		points.append(Vector2(x1 - sx * float(i), z1))
	for i: int in range(count_z):
		points.append(Vector2(x0, z1 - sz * float(i)))
	return points


func _margin_ring_offsets(margin: float, cover_offset: float) -> Array[float]:
	var offsets: Array[float] = []
	var cursor: float = MARGIN_RING_STEP
	while cursor < cover_offset - 0.01:
		offsets.append(cursor)
		cursor += MARGIN_RING_STEP
	offsets.append(cover_offset)
	return offsets


## Max terrain/water height along the outward ray from [param origin] up to
## [param distance]; the void ring sits above this so nothing pokes through.
func _ray_cover_height(
	definition: MapDefinition, origin: Vector2, direction: Vector2, distance: float, floor_y: float
) -> float:
	var steps: int = maxi(int(ceil(maxf(distance, 0.0) / RAY_SAMPLE_SPACING)), 1)
	var highest: float = floor_y
	for step: int in range(steps + 1):
		var r: float = distance * float(step) / float(steps)
		var h: float = TerrainShape.height_at(definition, origin.x + direction.x * r, origin.y + direction.y * r)
		highest = maxf(highest, h)
	return highest + EDGE_EPSILON


## Flush-path edge sample: direct terrain height at the perimeter point (or
## the still-water surface when the edge is wet) sunk by FLUSH_EDGE_SINK so
## the void sits just beneath the terrain silhouette. No outward raycast or
## margin cover is involved when playable == ground rect.
func _flush_edge_height(definition: MapDefinition, point: Vector2) -> float:
	var height: float = TerrainShape.height_at(definition, point.x, point.y)
	if _definition_has_water(definition):
		height = maxf(height, definition.water_level)
	return height - FLUSH_EDGE_SINK


func _build_mesh(definition: MapDefinition) -> ArrayMesh:
	var bounds: Rect2 = definition.playable_bounds
	var count_x: int = maxi(2, ceili(bounds.size.x / EDGE_SAMPLE_SPACING))
	var count_z: int = maxi(2, ceili(bounds.size.y / EDGE_SAMPLE_SPACING))
	var margin: float = _compute_margin(definition)
	var flush: bool = margin <= 0.0
	var cover_offset: float = 0.0 if flush else margin + MARGIN_COVER_PAD
	var all_offsets: Array[float] = [0.0]
	if not flush:
		var margin_offsets: Array[float] = _margin_ring_offsets(margin, cover_offset)
		for d: float in margin_offsets:
			all_offsets.append(d)
	var floor_y: float = _water_floor(definition)
	var normals: PackedVector2Array = _loop_normals(count_x, count_z)
	var count: int = normals.size()
	var vertices := PackedVector3Array()
	var ring_heights: Array[PackedFloat32Array] = []
	var cover_index: int = all_offsets.size() - 1
	# Flush: inner loop sits directly on the terrain edge, just beneath the
	# terrain mesh silhouette so no background slit opens at the seam.
	# Legacy: inner ring and terrain-margin rings each cover the outward ray up
	# to the next ring so linear quads never dip below the terrain mesh strip.
	for ring_index: int in range(all_offsets.size()):
		var offset: float = all_offsets[ring_index]
		var points: PackedVector2Array = _loop_points(bounds, offset, count_x, count_z)
		var cover_to: float = 0.0 if flush else margin
		if not flush and ring_index + 1 < all_offsets.size():
			cover_to = minf(margin, all_offsets[ring_index + 1])
		var heights := PackedFloat32Array()
		for i: int in range(count):
			var p: Vector2 = points[i]
			var h: float = 0.0
			if flush:
				h = _flush_edge_height(definition, p)
			else:
				h = _ray_cover_height(definition, p, normals[i], cover_to, floor_y)
			heights.append(h)
			vertices.append(Vector3(p.x, h, p.y))
		ring_heights.append(heights)
	# Outer rings: start immediately beyond the inner/cover ring (flush maps use
	# OUTER_RING_OFFSETS[0] directly) and rise gently past the camera far planes.
	var cover_heights: PackedFloat32Array = ring_heights[cover_index]
	for base_offset: float in OUTER_RING_OFFSETS:
		var outer_offset: float = cover_offset + base_offset
		var outer_points: PackedVector2Array = _loop_points(bounds, outer_offset, count_x, count_z)
		var rise: float = OUTER_RISE_SLOPE * base_offset
		var outer_heights := PackedFloat32Array()
		for i: int in range(count):
			var p: Vector2 = outer_points[i]
			var h: float = cover_heights[i] + rise
			outer_heights.append(h)
			vertices.append(Vector3(p.x, h, p.y))
		ring_heights.append(outer_heights)
	var ring_count: int = ring_heights.size()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for vertex: Vector3 in vertices:
		surface.set_normal(Vector3.UP)
		surface.add_vertex(vertex)
	for ring_index: int in range(ring_count - 1):
		var inner_base: int = ring_index * count
		var outer_base: int = (ring_index + 1) * count
		for i: int in range(count):
			var j: int = (i + 1) % count
			surface.add_index(inner_base + i)
			surface.add_index(inner_base + j)
			surface.add_index(outer_base + j)
			surface.add_index(inner_base + i)
			surface.add_index(outer_base + j)
			surface.add_index(outer_base + i)
	return surface.commit()


func _clear_mesh() -> void:
	if _mesh_instance != null and is_instance_valid(_mesh_instance):
		if _mesh_instance.get_parent() == self:
			remove_child(_mesh_instance)
		_mesh_instance.queue_free()
	_mesh_instance = null


# --- Backdrop and out-of-bounds scenery hiding ------------------------------

func _restore_hidden_scenery() -> void:
	for node: Node3D in _hidden_scenery:
		if node != null and is_instance_valid(node):
			node.visible = true
	_hidden_scenery.clear()
	_pruned_multimesh_instances = 0
	if _hidden_backdrop != null and is_instance_valid(_hidden_backdrop):
		_hidden_backdrop.visible = true
	_hidden_backdrop = null


func _hide_backdrop() -> void:
	if _map == null or not is_instance_valid(_map):
		return
	var candidate: Node = _map.get_node_or_null(NodePath(String(BACKDROP_NODE_NAME)))
	if candidate == null:
		for child: Node in _map.get_children():
			if child.name == BACKDROP_NODE_NAME:
				candidate = child
				break
	if candidate is Node3D:
		_hidden_backdrop = candidate as Node3D
		_hidden_backdrop.visible = false


func _hide_out_of_bounds_scenery() -> void:
	if _map == null or not is_instance_valid(_map):
		return
	if _bounds.size.x <= 0.0 or _bounds.size.y <= 0.0:
		return
	var safe_bounds: Rect2 = _bounds.grow(SCENERY_BOUNDS_TOLERANCE)
	for child: Node in _map.get_children():
		if child is NavigationRegion3D or child is MapEdgeVoid:
			continue
		if child == _hidden_backdrop or child.name == BACKDROP_NODE_NAME:
			continue
		_hide_scenery_recursive(child, safe_bounds)


func _hide_scenery_recursive(node: Node, safe_bounds: Rect2) -> void:
	if node is MultiMeshInstance3D:
		_hide_multimesh_outside(node as MultiMeshInstance3D, safe_bounds)
		return
	if node is MeshInstance3D:
		var mesh_node: MeshInstance3D = node as MeshInstance3D
		if not _is_xz_inside(_mesh_world_center(mesh_node), safe_bounds) and mesh_node.visible:
			mesh_node.visible = false
			_hidden_scenery.append(mesh_node)
		return
	for child: Node in node.get_children():
		if child is NavigationRegion3D or child == _hidden_backdrop:
			continue
		_hide_scenery_recursive(child, safe_bounds)


func _mesh_world_center(mesh_node: MeshInstance3D) -> Vector3:
	var center: Vector3 = mesh_node.get_aabb().get_center()
	if mesh_node.is_inside_tree():
		return mesh_node.global_transform * center
	return mesh_node.transform * center


func _hide_multimesh_outside(mm_node: MultiMeshInstance3D, safe_bounds: Rect2) -> void:
	var mm: MultiMesh = mm_node.multimesh
	var xform: Transform3D = mm_node.global_transform if mm_node.is_inside_tree() else mm_node.transform
	# Edge belts (e.g. EdgePineMultiMesh) live outside the playable bounds by
	# construction; hide them whole (also works when the dummy headless
	# renderer cannot return MultiMesh instance transforms).
	if String(mm_node.name).to_lower().contains("edge"):
		if mm_node.visible:
			mm_node.visible = false
			_hidden_scenery.append(mm_node)
		return
	if mm == null:
		if not _is_xz_inside(xform.origin, safe_bounds) and mm_node.visible:
			mm_node.visible = false
			_hidden_scenery.append(mm_node)
		return
	var total: int = mm.instance_count
	if mm.visible_instance_count >= 0:
		total = mini(total, mm.visible_instance_count)
	var any_inside: bool = false
	var any_outside: bool = false
	for i: int in range(total):
		var origin: Vector3 = xform * mm.get_instance_transform(i).origin
		if _is_xz_inside(origin, safe_bounds):
			any_inside = true
		else:
			any_outside = true
		if any_inside and any_outside:
			break
	if any_outside and not any_inside:
		if mm_node.visible:
			mm_node.visible = false
			_hidden_scenery.append(mm_node)
		return
	if not any_outside:
		return
	var zero_basis := Basis().scaled(Vector3.ZERO)
	for i: int in range(total):
		var instance: Transform3D = mm.get_instance_transform(i)
		if _is_xz_inside(xform * instance.origin, safe_bounds):
			continue
		mm.set_instance_transform(i, Transform3D(zero_basis, instance.origin))
		_pruned_multimesh_instances += 1
	mm_node.multimesh = mm


func _is_xz_inside(point: Vector3, rect: Rect2) -> bool:
	return rect.has_point(Vector2(point.x, point.z))
