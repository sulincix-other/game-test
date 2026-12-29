class_name BuildingGrounding
extends RefCounted
## Presentation-only grounding helpers that seat a built model on uneven terrain.
##
## [SkirmishWorld] anchors a building at a single centre ground sample, so on
## slopes model corners hover or sink. [BuildingEntity] inserts a neutral stone
## plinth ([code]Foundation[/code]) under every supported building: a slab flush
## with the model base plus a deep skirt reaching [constant SKIRT_DEPTH] metres
## below the anchor. The uphill side is simply buried by terrain; the downhill
## side always shows masonry instead of a gap. Pure helpers: no gameplay,
## physics or collision shapes are created here.

## Depth of the inset skirt below the building anchor (covers the steepest slope).
const SKIRT_DEPTH: float = 1.0
## Maximum adaptive wall/gate skirt depth for steep mountain-edge placement.
const MAX_SKIRT_DEPTH: float = 6.0
## Default slab overhang around the larger of model bounds / definition footprint.
const SLAB_MARGIN: float = 0.12
## Tighter overhang for wall segments so adjacent pieces stay visually continuous.
const WALL_MARGIN: float = 0.06
## World-space Y of the slab top (model origin sits at Y = 0).
const SLAB_TOP: float = 0.02
## Total slab thickness from slab top down to the slab underside.
const SLAB_THICKNESS: float = 0.14
## Thickness of the slightly overhanging cap band on top of the slab.
const CAP_THICKNESS: float = 0.04
## How far the cap band overhangs the slab body on each side.
const CAP_LIP: float = 0.03
## Inset of the skirt from the slab edge.
const SKIRT_INSET: float = 0.06
## Overlap between the skirt top and the slab underside (prevents a seam gap).
const SKIRT_TOP_OVERLAP: float = 0.01
## Corner stone sizing relative to the slab extents (clamped below).
const CORNER_RATIO: float = 0.28
const CORNER_MIN_SIZE: float = 0.16
const CORNER_MAX_SIZE: float = 0.34
## How far corner stones stand proud of the slab body (still under the cap lip).
const CORNER_PROUD: float = 0.015
## Lower bound for skirt half extents so tiny footprints still get a valid box.
const MIN_SKIRT_HALF_EXTENT: float = 0.04
## Building ids that must never receive a foundation.
const SKIP_KEYS: Array[StringName] = [&"building.campfire"]

const FOUNDATION_NODE_NAME: String = "Foundation"
const MESH_NODE_NAME: String = "StonePlinth"
const MATERIAL_NAME: String = "building_foundation_stone"

const CAP_TOP_COLOR: Color = Color("#b7a17d")
const CAP_SIDE_COLOR: Color = Color("#a08a67")
const SLAB_BODY_COLOR: Color = Color("#8a765b")
const CORNER_COLOR: Color = Color("#ad9774")
const SKIRT_COLOR: Color = Color("#5d5142")

static var _material: StandardMaterial3D = null


## True when [param definition] should get a stone foundation plinth. Fields
## (crops sit on soil), water buildings (dock/shipyard) and campfires (fire ring
## sits on the ground) are skipped; walls and every other building are supported.
static func is_supported(building_id: StringName, definition: BuildingDefinition) -> bool:
	if definition == null:
		return false
	if SKIP_KEYS.has(building_id) or SKIP_KEYS.has(definition.building_id):
		return false
	if definition.is_field():
		return false
	if definition.requires_water:
		return false
	return true


## Slab overhang for a building definition (walls use the tighter margin).
static func margin_for(definition: BuildingDefinition) -> float:
	if definition != null and definition.blocks_movement:
		return WALL_MARGIN
	return SLAB_MARGIN


## Shared warm sandstone material for foundations. Never team-tinted: its
## resource name is neither a palette team material nor a team tint copy.
static func foundation_material() -> StandardMaterial3D:
	if _material == null:
		var material := StandardMaterial3D.new()
		material.resource_name = MATERIAL_NAME
		material.albedo_color = Color.WHITE
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		material.roughness = 0.95
		material.metallic = 0.0
		material.metallic_specular = 0.25
		_material = material
	return _material


## Merged mesh AABB of the built [param model], relative to the model root with
## all descendant transforms applied. Hidden subtrees and meshless nodes are
## ignored; a null model or meshless tree returns an empty [AABB].
static func model_bounds(model: Node3D) -> AABB:
	if model == null:
		return AABB()
	var transforms: Array[Transform3D] = []
	var meshes: Array[MeshInstance3D] = []
	if model is MeshInstance3D and model.visible:
		meshes.append(model as MeshInstance3D)
		transforms.append(Transform3D.IDENTITY)
	_collect_meshes(model, Transform3D.IDENTITY, transforms, meshes)
	var bounds := AABB()
	var has_bounds: bool = false
	for index: int in range(meshes.size()):
		var instance: MeshInstance3D = meshes[index]
		if instance.mesh == null:
			continue
		var box: AABB = transforms[index] * instance.mesh.get_aabb()
		if not has_bounds:
			bounds = box
			has_bounds = true
		else:
			bounds = bounds.merge(box)
	return bounds if has_bounds else AABB()


## Half extents (X, Z) of a symmetric slab centred on the model origin that
## covers the larger of [param model_bounds] and [param footprint], plus margin.
static func slab_half_extents(model_bounds: AABB, footprint: Vector2, margin: float = SLAB_MARGIN) -> Vector2:
	var safe_margin: float = SLAB_MARGIN
	if is_finite(margin):
		safe_margin = maxf(margin, 0.0)
	var footprint_x: float = footprint.x if is_finite(footprint.x) else 0.0
	var footprint_z: float = footprint.y if is_finite(footprint.y) else 0.0
	var model_half_x: float = maxf(absf(model_bounds.position.x), absf(model_bounds.end.x))
	var model_half_z: float = maxf(absf(model_bounds.position.z), absf(model_bounds.end.z))
	return Vector2(
		maxf(model_half_x, maxf(footprint_x, 0.0) * 0.5) + safe_margin,
		maxf(model_half_z, maxf(footprint_z, 0.0) * 0.5) + safe_margin
	)


## Builds the [code]Foundation[/code] node for a building model: a low-poly
## stone plinth whose slab top sits at [constant SLAB_TOP], with a darker inset
## skirt reaching [param skirt_depth] below Y = 0 and four corner stones.
## Returns a deterministic Node3D with a single merged, vertex-coloured mesh
## (84 triangles) so it costs one draw call and no physics body.
static func build_foundation(
	model_bounds: AABB, footprint: Vector2, margin: float = SLAB_MARGIN,
	skirt_depth: float = SKIRT_DEPTH
) -> Node3D:
	var root := Node3D.new()
	root.name = FOUNDATION_NODE_NAME
	var half: Vector2 = slab_half_extents(model_bounds, footprint, margin)
	var slab_bottom: float = SLAB_TOP - SLAB_THICKNESS
	var cap_bottom: float = SLAB_TOP - CAP_THICKNESS
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Cap band: flush top at SLAB_TOP, slightly overhanging the slab body below.
	_append_box(
		surface,
		Vector3(0.0, (SLAB_TOP + cap_bottom) * 0.5, 0.0),
		Vector3(half.x, (SLAB_TOP - cap_bottom) * 0.5, half.y),
		CAP_TOP_COLOR,
		CAP_SIDE_COLOR
	)
	# Slab body: inset under the cap lip so the top band reads as a chamfered edge.
	var body_half := Vector2(maxf(half.x - CAP_LIP, 0.02), maxf(half.y - CAP_LIP, 0.02))
	_append_box(
		surface,
		Vector3(0.0, (cap_bottom + slab_bottom) * 0.5, 0.0),
		Vector3(body_half.x, (cap_bottom - slab_bottom) * 0.5, body_half.y),
		SLAB_BODY_COLOR,
		SLAB_BODY_COLOR
	)
	# Corner stones: light masonry blocks framing the slab corners under the cap.
	var corner_size: float = clampf(minf(half.x, half.y) * CORNER_RATIO, CORNER_MIN_SIZE, CORNER_MAX_SIZE)
	corner_size = minf(corner_size, minf(body_half.x, body_half.y) * 0.8)
	var corner_offset := Vector2(body_half.x - corner_size * 0.5 + CORNER_PROUD, body_half.y - corner_size * 0.5 + CORNER_PROUD)
	for sign_x: float in [-1.0, 1.0]:
		for sign_z: float in [-1.0, 1.0]:
			_append_box(
				surface,
				Vector3(sign_x * corner_offset.x, (cap_bottom + slab_bottom) * 0.5, sign_z * corner_offset.y),
				Vector3(corner_size * 0.5, (cap_bottom - slab_bottom) * 0.5, corner_size * 0.5),
				CORNER_COLOR,
				CORNER_COLOR
			)
	# Skirt: darker, inset from the slab edge, reaching SKIRT_DEPTH below Y = 0.
	var skirt_half := Vector2(maxf(half.x - SKIRT_INSET, MIN_SKIRT_HALF_EXTENT), maxf(half.y - SKIRT_INSET, MIN_SKIRT_HALF_EXTENT))
	var skirt_top: float = slab_bottom + SKIRT_TOP_OVERLAP
	var safe_depth: float = skirt_depth
	if not is_finite(safe_depth) or safe_depth <= 0.0:
		safe_depth = SKIRT_DEPTH
	var skirt_bottom: float = -maxf(safe_depth, SLAB_THICKNESS)
	_append_box(
		surface,
		Vector3(0.0, (skirt_top + skirt_bottom) * 0.5, 0.0),
		Vector3(skirt_half.x, (skirt_top - skirt_bottom) * 0.5, skirt_half.y),
		SKIRT_COLOR,
		SKIRT_COLOR
	)
	var mesh: ArrayMesh = surface.commit()
	if mesh != null:
		mesh.resource_name = "BuildingFoundationMesh"
	var instance := MeshInstance3D.new()
	instance.name = MESH_NODE_NAME
	instance.mesh = mesh
	instance.material_override = foundation_material()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(instance)
	return root


## Ground anchor for a building footprint: samples the centre, four corners and
## four edge midpoints with [TerrainShape.height_at] and returns the highest
## sample, so the uphill side is never buried under the model. Because it is
## always >= the centre height, the 1.0 m skirt still reaches below terrain on
## the downhill side. Non-finite inputs or a null map fall back to [param position].y.
static func sample_anchor_y(map_definition: MapDefinition, position: Vector3, footprint: Vector2) -> float:
	var fallback: float = position.y if is_finite(position.y) else 0.0
	if map_definition == null or not is_finite(position.x) or not is_finite(position.z):
		return fallback
	var half_x: float = maxf(footprint.x, 0.0) * 0.5 if is_finite(footprint.x) else 0.0
	var half_z: float = maxf(footprint.y, 0.0) * 0.5 if is_finite(footprint.y) else 0.0
	var anchor: float = TerrainShape.height_at(map_definition, position.x, position.z)
	for sample_x: float in [-half_x, 0.0, half_x]:
		for sample_z: float in [-half_z, 0.0, half_z]:
			if is_zero_approx(sample_x) and is_zero_approx(sample_z):
				continue
			anchor = maxf(anchor, TerrainShape.height_at(map_definition, position.x + sample_x, position.z + sample_z))
	return anchor


static func _collect_meshes(
	node: Node,
	parent_xf: Transform3D,
	transforms: Array[Transform3D],
	meshes: Array[MeshInstance3D]
) -> void:
	for child: Node in node.get_children():
		if child is Node3D:
			var child_3d: Node3D = child as Node3D
			if not child_3d.visible:
				continue
			var child_xf: Transform3D = parent_xf * child_3d.transform
			if child_3d is MeshInstance3D:
				meshes.append(child_3d as MeshInstance3D)
				transforms.append(child_xf)
			_collect_meshes(child_3d, child_xf, transforms, meshes)
		else:
			_collect_meshes(child, parent_xf, transforms, meshes)


static func _append_box(
	surface: SurfaceTool,
	center: Vector3,
	half: Vector3,
	top_color: Color,
	side_color: Color
) -> void:
	var min_c := Vector3(center.x - half.x, center.y - half.y, center.z - half.z)
	var max_c := Vector3(center.x + half.x, center.y + half.y, center.z + half.z)
	# Top (+Y) and bottom (-Y).
	_append_quad(
		surface,
		Vector3(min_c.x, max_c.y, max_c.z), Vector3(max_c.x, max_c.y, max_c.z),
		Vector3(max_c.x, max_c.y, min_c.z), Vector3(min_c.x, max_c.y, min_c.z),
		Vector3.UP, top_color
	)
	_append_quad(
		surface,
		Vector3(min_c.x, min_c.y, min_c.z), Vector3(max_c.x, min_c.y, min_c.z),
		Vector3(max_c.x, min_c.y, max_c.z), Vector3(min_c.x, min_c.y, max_c.z),
		Vector3.DOWN, side_color
	)
	# +Z / -Z / +X / -X sides.
	_append_quad(
		surface,
		Vector3(min_c.x, min_c.y, max_c.z), Vector3(max_c.x, min_c.y, max_c.z),
		Vector3(max_c.x, max_c.y, max_c.z), Vector3(min_c.x, max_c.y, max_c.z),
		Vector3.BACK, side_color
	)
	_append_quad(
		surface,
		Vector3(max_c.x, min_c.y, min_c.z), Vector3(min_c.x, min_c.y, min_c.z),
		Vector3(min_c.x, max_c.y, min_c.z), Vector3(max_c.x, max_c.y, min_c.z),
		Vector3.FORWARD, side_color
	)
	_append_quad(
		surface,
		Vector3(max_c.x, min_c.y, max_c.z), Vector3(max_c.x, min_c.y, min_c.z),
		Vector3(max_c.x, max_c.y, min_c.z), Vector3(max_c.x, max_c.y, max_c.z),
		Vector3.RIGHT, side_color
	)
	_append_quad(
		surface,
		Vector3(min_c.x, min_c.y, min_c.z), Vector3(min_c.x, min_c.y, max_c.z),
		Vector3(min_c.x, max_c.y, max_c.z), Vector3(min_c.x, max_c.y, min_c.z),
		Vector3.LEFT, side_color
	)


## Emits a counter-clockwise (viewed from outside) quad as two clockwise front
## faces, matching Godot's front-face winding.
static func _append_quad(
	surface: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	d: Vector3,
	normal: Vector3,
	color: Color
) -> void:
	for vertex: Vector3 in [a, c, b, a, d, c]:
		surface.set_normal(normal)
		surface.set_color(color)
		surface.add_vertex(vertex)
