class_name SkirmishRallyMarker
extends Node3D
## Presentation-only 3D rally flag (pole + team-colored pennant + ground ring)
## drawn at the selected own production building's authoritative rally point.
##
## Managed by SkirmishMatch: shown while a selected own production building has
## a stored rally point; hidden when deselected, destroyed or unset. Gameplay
## code never reads this node.

const POLE_HEIGHT: float = 2.6
const POLE_BOTTOM_RADIUS: float = 0.075
const POLE_TOP_RADIUS: float = 0.05
const POLE_COLOR: Color = Color(0.86, 0.80, 0.68)
const FLAG_SIZE: Vector3 = Vector3(0.95, 0.55, 0.05)
const FLAG_GAP: float = 0.05
const RING_RADIUS: float = 1.05
const RING_THICKNESS: float = 0.1
const RING_GROUND_OFFSET: float = 0.08
const DEFAULT_COLOR: Color = Color("#f2cf63")

var _pole: MeshInstance3D = null
var _flag: MeshInstance3D = null
var _ring: MeshInstance3D = null
var _flag_material: StandardMaterial3D = null
var _ring_material: StandardMaterial3D = null
var _building_id: int = 0
var _has_position: bool = false
var _marker_position: Vector3 = Vector3.ZERO
var _color: Color = DEFAULT_COLOR


func _ready() -> void:
	_ensure_visuals()
	visible = _has_position


## Places the flag at [param world_position] in [param team_color] for
## [param building_id] (0 when not tied to a building).
func show_at(world_position: Vector3, team_color: Color, building_id: int = 0) -> void:
	_ensure_visuals()
	_building_id = building_id
	_has_position = true
	_marker_position = world_position
	if is_inside_tree():
		global_position = world_position
	else:
		position = world_position
	_apply_color(team_color)
	visible = true


## Hides the flag (building deselected, destroyed, unset, or match over).
func hide_marker() -> void:
	_building_id = 0
	_has_position = false
	visible = false


func is_showing() -> bool:
	return _has_position and visible


func get_building_id() -> int:
	return _building_id


func get_marker_position() -> Vector3:
	return _marker_position


func get_flag_color() -> Color:
	return _color


func _apply_color(team_color: Color) -> void:
	_color = team_color
	if _flag_material != null:
		_flag_material.albedo_color = team_color
		_flag_material.emission = team_color * 0.35
	if _ring_material != null:
		_ring_material.albedo_color = team_color
		_ring_material.emission = team_color * 0.55


func _ensure_visuals() -> void:
	if _pole != null and is_instance_valid(_pole):
		return
	_pole = MeshInstance3D.new()
	_pole.name = "RallyPole"
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = POLE_TOP_RADIUS
	pole_mesh.bottom_radius = POLE_BOTTOM_RADIUS
	pole_mesh.height = POLE_HEIGHT
	pole_mesh.radial_segments = 6
	pole_mesh.rings = 1
	_pole.mesh = pole_mesh
	_pole.material_override = _make_material(POLE_COLOR, 0.0, false)
	_pole.position = Vector3(0.0, POLE_HEIGHT * 0.5, 0.0)
	_pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_pole)

	_flag = MeshInstance3D.new()
	_flag.name = "RallyFlag"
	var flag_mesh := BoxMesh.new()
	flag_mesh.size = FLAG_SIZE
	_flag.mesh = flag_mesh
	_flag_material = _make_material(_color, 0.35, true)
	_flag.material_override = _flag_material
	_flag.position = Vector3(
		POLE_TOP_RADIUS + FLAG_SIZE.x * 0.5,
		POLE_HEIGHT - FLAG_SIZE.y * 0.5 - FLAG_GAP,
		0.0
	)
	_flag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flag)

	_ring = MeshInstance3D.new()
	_ring.name = "RallyRing"
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = RING_RADIUS - RING_THICKNESS
	ring_mesh.outer_radius = RING_RADIUS
	ring_mesh.rings = 28
	ring_mesh.ring_segments = 6
	_ring.mesh = ring_mesh
	_ring_material = _make_material(_color, 0.55, true)
	_ring.material_override = _ring_material
	_ring.position = Vector3(0.0, RING_GROUND_OFFSET, 0.0)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)


static func _make_material(color: Color, emission_strength: float, unshaded: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	if unshaded:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if emission_strength > 0.0:
		material.emission_enabled = true
		material.emission = color * emission_strength
	return material
