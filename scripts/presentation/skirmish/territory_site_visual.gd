class_name TerritorySiteVisual
extends Node3D
## Presentation-only visual for one capture site: the [TerritorySiteModelFactory]
## Claim Spire landmark, a ground ring at the capture radius and a flat arc
## showing capture progress. Owns no gameplay state: the layer feeds it
## authoritative snapshot values (owner / capturing team / progress / contested)
## and this node only maps them to colors and pulse animation.

const GROUND_RING_Y: float = 0.06
const PROGRESS_RING_Y: float = 0.08

var _site_id: StringName = &""
var _capture_radius: float = 4.5
var _owner_team: int = 0
var _capturing_team: int = 0
var _progress: float = 0.0
var _contested: bool = false
var _team_color: Color = TerritorySiteModelFactory.NEUTRAL_COLOR
var _glow_color: Color = TerritorySiteModelFactory.NEUTRAL_GLOW
var _landmark: Node3D = null
var _ring: MeshInstance3D = null
var _progress_ring: MeshInstance3D = null
var _flames: Array[Node3D] = []
var _applied_tint_key: String = ""
var _pulse_phase: float = 0.0


## Builds the landmark, capture ring and progress ring for [param site_id].
func configure(
	site_id: StringName,
	capture_radius: float,
	world_x: float = 0.0,
	ground_y: float = 0.0,
	world_z: float = 0.0
) -> void:
	_site_id = site_id
	_capture_radius = clampf(capture_radius, 0.8, 12.0)
	name = "Site_%s" % String(site_id)
	position = Vector3(world_x, ground_y, world_z)
	_landmark = TerritorySiteModelFactory.build_landmark()
	_landmark.name = "Landmark"
	add_child(_landmark)
	_collect_flames(_landmark)
	_ring = TerritorySiteModelFactory.build_capture_ring(_capture_radius)
	_ring.position = Vector3(0.0, GROUND_RING_Y, 0.0)
	add_child(_ring)
	_progress_ring = TerritorySiteModelFactory.build_progress_ring(_capture_radius)
	_progress_ring.position = Vector3(0.0, PROGRESS_RING_Y, 0.0)
	add_child(_progress_ring)
	_pulse_phase = float(absi(hash(String(site_id))) % 628) * 0.01
	apply_state(0, 0, 0.0, false)


func _collect_flames(node: Node) -> void:
	for child: Node in node.get_children():
		if String(child.name).begins_with("BrazierFlame") and child is Node3D:
			_flames.append(child as Node3D)
		_collect_flames(child)


## Moves the visual to an authoritative world position (ground height included).
func set_world_position(world_position: Vector3) -> void:
	position = world_position


## Applies snapshot state from the world/mirror without mutating any gameplay.
func apply_state(
	owner_team: int, capturing_team: int, progress: float, contested: bool
) -> void:
	_owner_team = maxi(owner_team, 0)
	_capturing_team = maxi(capturing_team, 0)
	_progress = clampf(progress, 0.0, 1.0)
	_contested = contested
	var display_team: int = _owner_team if _owner_team > 0 else _capturing_team
	_team_color = TerritorySiteModelFactory.team_color(display_team)
	_glow_color = TerritorySiteModelFactory.team_glow(display_team)
	var tint_key: String = "%d|%s" % [display_team, str(contested)]
	if tint_key != _applied_tint_key:
		_applied_tint_key = tint_key
		TerritorySiteModelFactory.apply_team_tint(_landmark, _team_color, _glow_color)
	var ring_color: Color = TerritorySiteModelFactory.CONTESTED_COLOR if contested else _team_color
	TerritorySiteModelFactory.set_ring_color(_ring, ring_color, 0.95 if contested else 0.88)
	var progress_team: int = _capturing_team if _capturing_team > 0 else _owner_team
	var progress_color: Color = (
		TerritorySiteModelFactory.team_glow(progress_team)
		if progress_team > 0
		else TerritorySiteModelFactory.NEUTRAL_GLOW
	)
	if contested:
		progress_color = TerritorySiteModelFactory.CONTESTED_COLOR
	TerritorySiteModelFactory.update_progress_ring(
		_progress_ring, _capture_radius, _progress, progress_color
	)


## Gentle pulse/flicker animation (contested sites pulse faster/wider).
func advance(_delta: float, elapsed: float) -> void:
	var pulse_speed: float = 6.5 if _contested else 2.4
	var pulse_amount: float = 0.05 if _contested else 0.018
	var wave: float = sin(elapsed * pulse_speed + _pulse_phase)
	var ring_scale: float = 1.0 + pulse_amount * wave
	if _ring != null and is_instance_valid(_ring):
		_ring.scale = Vector3(ring_scale, 1.0, ring_scale)
	if _progress_ring != null and is_instance_valid(_progress_ring):
		_progress_ring.rotation.y = 0.0 if _contested else sin(elapsed * 0.8 + _pulse_phase) * 0.02
	for index: int in range(_flames.size()):
		var flame: Node3D = _flames[index]
		if flame == null or not is_instance_valid(flame):
			continue
		var flicker: float = 1.0 + 0.14 * sin(elapsed * 7.5 + _pulse_phase + float(index) * 1.7)
		flame.scale = Vector3(1.0, flicker, 1.0)


func get_site_id() -> StringName:
	return _site_id


func get_capture_radius() -> float:
	return _capture_radius


func get_owner_team() -> int:
	return _owner_team


func get_capturing_team() -> int:
	return _capturing_team


func get_progress() -> float:
	return _progress


func is_contested() -> bool:
	return _contested


func get_team_color() -> Color:
	return _team_color


func get_glow_color() -> Color:
	return _glow_color


func get_landmark() -> Node3D:
	return _landmark


func get_capture_ring() -> MeshInstance3D:
	return _ring


func get_progress_ring() -> MeshInstance3D:
	return _progress_ring


func get_flame_count() -> int:
	return _flames.size()
