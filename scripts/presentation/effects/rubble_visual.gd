class_name RubbleVisual
extends Node3D
## Presentation-only collapsed wreckage left behind by a destroyed building.
##
## Built from primitive meshes only; carries no collision, scripts or gameplay
## logic. Style is derived from the building definition: walls (blocks_movement)
## leave a low breach, towers (attack_damage > 0) a rubble mound with fallen
## battlements, everything else a collapsed roof/beam heap with a team scrap.

const STYLE_WALL: StringName = &"wall"
const STYLE_TOWER: StringName = &"tower"
const STYLE_BUILDING: StringName = &"building"
const SMOKE_COLOR: Color = Color(0.34, 0.34, 0.37, 0.30)
const TEAM_SCRAP_MAX_HEIGHT: float = 0.48


## Builds wreckage for [param definition], places it at [param world_position]
## under [param parent] (if any) and enforces the per-parent rubble cap.
static func create(
	definition: BuildingDefinition,
	team_color: Color,
	world_position: Vector3,
	parent: Node = null,
	max_rubble: int = 32
) -> RubbleVisual:
	var rubble := RubbleVisual.new()
	rubble._build(definition, team_color)
	if parent != null:
		_enforce_cap(parent, max_rubble)
		parent.add_child(rubble)
		if rubble.is_inside_tree():
			rubble.global_position = world_position
		else:
			rubble.position = world_position
	else:
		rubble.position = world_position
	return rubble


func get_debris_count() -> int:
	var debris: Node3D = get_node_or_null("Debris") as Node3D
	if debris == null:
		return 0
	var total: int = 0
	for child: Node in debris.get_children():
		if child is MeshInstance3D:
			total += 1
	return total


func get_style() -> StringName:
	return get_meta("style", STYLE_BUILDING) as StringName


func get_source_definition_id() -> StringName:
	return get_meta("source_definition_id", &"") as StringName


func get_footprint() -> Vector2:
	return get_meta("footprint", Vector2(2.4, 2.4)) as Vector2


func _build(definition: BuildingDefinition, team_color: Color) -> void:
	name = "RubbleVisual"
	var footprint: Vector2 = Vector2(2.4, 2.4)
	if definition != null:
		footprint = definition.footprint
	if footprint.x <= 0.0 or footprint.y <= 0.0 or not is_finite(footprint.x) or not is_finite(footprint.y):
		footprint = Vector2(2.4, 2.4)
	var source_id: StringName = definition.building_id if definition != null else &""
	var style: StringName = _resolve_style(definition)
	set_meta("source_definition_id", source_id)
	set_meta("style", style)
	set_meta("footprint", footprint)
	var debris := Node3D.new()
	debris.name = "Debris"
	add_child(debris)
	match style:
		STYLE_WALL:
			_build_wall(debris, footprint, team_color)
		STYLE_TOWER:
			_build_tower(debris, footprint, team_color)
		_:
			_build_generic(debris, footprint, team_color)
	_build_smoke_wisp()


static func _resolve_style(definition: BuildingDefinition) -> StringName:
	if definition == null:
		return STYLE_BUILDING
	if bool(definition.get("blocks_movement")):
		return STYLE_WALL
	if definition.attack_damage > 0.0:
		return STYLE_TOWER
	return STYLE_BUILDING


static func _enforce_cap(parent: Node, max_rubble: int) -> void:
	if max_rubble <= 0:
		return
	var existing: Array[RubbleVisual] = []
	for child: Node in parent.get_children():
		if child is RubbleVisual and not child.is_queued_for_deletion():
			existing.append(child as RubbleVisual)
	var overflow: int = existing.size() - max_rubble + 1
	for index: int in range(clampi(overflow, 0, existing.size())):
		var oldest: RubbleVisual = existing[index]
		if oldest.is_inside_tree():
			parent.remove_child(oldest)
			oldest.queue_free()
		else:
			parent.remove_child(oldest)
			oldest.free()


static func _team_scrap_material(team_color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.resource_name = "rubble_team_scrap"
	mat.albedo_color = team_color
	mat.roughness = 0.9
	mat.metallic = 0.0
	return mat


static func _box(parent: Node3D, material: Material, size: Vector3, pos: Vector3, rot_deg: Vector3, node_name: String) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = pos
	instance.rotation_degrees = rot_deg
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


static func _circle(parent: Node3D, material: Material, radius: float, height: float, pos: Vector3, node_name: String, segments: int = 8) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius * 1.08
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 0
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = pos
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


static func _mound(parent: Node3D, material: Material, radius: float, height: float, pos: Vector3, node_name: String) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 7
	mesh.rings = 3
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = pos
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


static func _build_wall(debris: Node3D, footprint: Vector2, team_color: Color) -> void:
	# Low breach: broken wall blocks and splinters, every piece stays under 0.5 m.
	var fx: float = footprint.x
	var fz: float = footprint.y
	var stone: Material = PlaceholderPalette.material(&"stone")
	var stone_dark: Material = PlaceholderPalette.material(&"stone_dark")
	var stone_light: Material = PlaceholderPalette.material(&"stone_light")
	var wood_dark: Material = PlaceholderPalette.material(&"wood_dark")
	var soot: Material = PlaceholderPalette.material(&"soot")
	_box(debris, stone, Vector3(fx * 0.24, 0.42, fz * 0.34), Vector3(-fx * 0.30, 0.21, -fz * 0.08), Vector3(0.0, 6.0, 0.0), "Block_0")
	_box(debris, stone_dark, Vector3(fx * 0.20, 0.24, fz * 0.30), Vector3(-fx * 0.08, 0.12, fz * 0.10), Vector3(0.0, -9.0, 0.0), "Block_1")
	_box(debris, stone, Vector3(fx * 0.22, 0.34, fz * 0.32), Vector3(fx * 0.15, 0.17, -fz * 0.04), Vector3(0.0, 8.0, 0.0), "Block_2")
	_box(debris, wood_dark, Vector3(fx * 0.17, 0.16, fz * 0.26), Vector3(fx * 0.34, 0.08, fz * 0.12), Vector3(0.0, -14.0, 0.0), "Block_3")
	_box(debris, wood_dark, Vector3(fx * 0.34, 0.09, 0.10), Vector3(fx * 0.05, 0.045, fz * 0.34), Vector3(0.0, 18.0, 0.0), "Splinter_0")
	_box(debris, stone_light, Vector3(fx * 0.12, 0.10, 0.12), Vector3(-fx * 0.24, 0.05, -fz * 0.34), Vector3(0.0, -24.0, 0.0), "Splinter_1")
	_box(debris, soot, Vector3(fx * 0.26, 0.07, 0.09), Vector3(fx * 0.30, 0.035, -fz * 0.32), Vector3(0.0, 52.0, 0.0), "Splinter_2")
	_box(debris, _team_scrap_material(team_color), Vector3(0.26, 0.05, 0.18), Vector3(fx * 0.18, 0.03, fz * 0.30), Vector3(0.0, 20.0, 0.0), "TeamScrap")


static func _build_tower(debris: Node3D, footprint: Vector2, team_color: Color) -> void:
	# Rubble mounds, fallen battlement slabs and charred timbers.
	var fx: float = footprint.x
	var fz: float = footprint.y
	var radius: float = minf(fx, fz) * 0.40
	_circle(debris, PlaceholderPalette.material(&"soot"), radius * 1.15, 0.03, Vector3(0.0, 0.015, 0.0), "SootPatch")
	_mound(debris, PlaceholderPalette.material(&"stone_dark"), radius, 0.85, Vector3(0.0, 0.16, 0.0), "Mound_0")
	_mound(debris, PlaceholderPalette.material(&"rock_dark"), radius * 0.6, 0.6, Vector3(fx * 0.18, 0.14, -fz * 0.14), "Mound_1")
	_box(debris, PlaceholderPalette.material(&"stone_light"), Vector3(fx * 0.72, 0.22, fz * 0.42), Vector3(fx * 0.10, 0.30, fz * 0.16), Vector3(14.0, 22.0, -12.0), "BattlementSlab")
	_box(debris, PlaceholderPalette.material(&"stone"), Vector3(fx * 0.34, 0.26, fz * 0.30), Vector3(-fx * 0.22, 0.36, -fz * 0.18), Vector3(-10.0, -30.0, 18.0), "BattlementChunk")
	_box(debris, PlaceholderPalette.material(&"wood_dark"), Vector3(fx * 0.70, 0.13, 0.14), Vector3(0.0, 0.42, -fz * 0.22), Vector3(0.0, 35.0, 22.0), "Timber_0")
	_box(debris, PlaceholderPalette.material(&"soot"), Vector3(fx * 0.52, 0.11, 0.12), Vector3(fx * 0.05, 0.28, fz * 0.30), Vector3(0.0, -40.0, -14.0), "Timber_1")
	_box(debris, _team_scrap_material(team_color), Vector3(0.28, 0.06, 0.20), Vector3(-fx * 0.20, 0.07, fz * 0.28), Vector3(0.0, 25.0, 0.0), "TeamScrap")


static func _build_generic(debris: Node3D, footprint: Vector2, team_color: Color) -> void:
	# Collapsed roof planks, stone/wood heap, charred beams, soot and team scrap.
	var fx: float = footprint.x
	var fz: float = footprint.y
	_circle(debris, PlaceholderPalette.material(&"soot"), minf(fx, fz) * 0.42, 0.03, Vector3(0.0, 0.015, 0.0), "SootPatch")
	_box(debris, PlaceholderPalette.material(&"stone"), Vector3(fx * 0.34, 0.34, fz * 0.30), Vector3(-fx * 0.18, 0.17, -fz * 0.12), Vector3(0.0, 12.0, 0.0), "StoneBlock")
	_box(debris, PlaceholderPalette.material(&"stone_dark"), Vector3(fx * 0.26, 0.24, fz * 0.26), Vector3(fx * 0.16, 0.12, fz * 0.10), Vector3(0.0, -20.0, 0.0), "StoneChunk")
	_box(debris, PlaceholderPalette.material(&"wood_dark"), Vector3(fx * 0.22, 0.18, fz * 0.20), Vector3(fx * 0.04, 0.09, -fz * 0.26), Vector3(0.0, 34.0, 0.0), "WoodBlock")
	_box(debris, PlaceholderPalette.material(&"wood"), Vector3(fx * 0.74, 0.10, fz * 0.22), Vector3(-fx * 0.06, 0.34, fz * 0.04), Vector3(12.0, 18.0, -8.0), "RoofPlank_0")
	_box(debris, PlaceholderPalette.material(&"plank"), Vector3(fx * 0.66, 0.09, fz * 0.20), Vector3(fx * 0.08, 0.26, -fz * 0.06), Vector3(-10.0, -24.0, 10.0), "RoofPlank_1")
	_box(debris, PlaceholderPalette.material(&"wood_dark"), Vector3(fx * 0.56, 0.08, fz * 0.18), Vector3(-fx * 0.02, 0.42, fz * 0.12), Vector3(16.0, 44.0, 6.0), "RoofPlank_2")
	_box(debris, PlaceholderPalette.material(&"soot"), Vector3(fx * 0.68, 0.12, 0.13), Vector3(fx * 0.04, 0.44, -fz * 0.10), Vector3(0.0, 30.0, 14.0), "CharredBeam_0")
	_box(debris, PlaceholderPalette.material(&"wood_dark"), Vector3(fx * 0.52, 0.11, 0.12), Vector3(fx * 0.05, 0.30, fz * 0.24), Vector3(0.0, -52.0, -12.0), "CharredBeam_1")
	_box(debris, _team_scrap_material(team_color), Vector3(0.30, 0.05, 0.20), Vector3(fx * 0.22, 0.05, fz * 0.28), Vector3(0.0, -18.0, 0.0), "TeamScrap")


func _build_smoke_wisp() -> void:
	var wisp := Node3D.new()
	wisp.name = "SmokeWisp"
	add_child(wisp)
	var mat := StandardMaterial3D.new()
	mat.resource_name = "rubble_smoke"
	mat.albedo_color = SMOKE_COLOR
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var first := _mound(wisp, mat, 0.22, 0.44, Vector3(0.0, 0.70, 0.0), "SmokePuff_0")
	first.scale = Vector3(1.15, 0.9, 1.15)
	_mound(wisp, mat, 0.16, 0.32, Vector3(0.14, 1.0, 0.06), "SmokePuff_1")
