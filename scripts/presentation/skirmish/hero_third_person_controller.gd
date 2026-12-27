class_name HeroThirdPersonController
extends Node
## Presentation/input controller for the local player's nation hero.
##
## Pressing [code]toggle_hero_mode[/code] (T) swaps the active RTS camera for an
## over-the-shoulder hero camera; WASD moves, the mouse looks, LMB strikes and
## Shift sprints. Every gameplay effect still goes through the world contract
## ([code]request_hero_move_input[/code], [code]find_hero_attack_target[/code],
## [code]request_hero_attack[/code]); this node never edits health, positions or
## cooldowns directly.

signal hero_mode_changed(active: bool)
signal feedback(message: String, is_error: bool)

const CAMERA_FOV_DEGREES: float = 62.0
const CAMERA_NEAR: float = 0.08
const CAMERA_FAR: float = 400.0
const PIVOT_HEIGHT: float = 1.7
const SHOULDER_OFFSET: float = 0.55
const CAMERA_DISTANCE: float = 4.2
const CAMERA_MIN_DISTANCE: float = 2.6
const CAMERA_MAX_DISTANCE: float = 6.0
const ZOOM_STEP: float = 0.45
const MIN_PITCH: float = -0.95
const MAX_PITCH: float = 0.5
const STARTING_PITCH: float = -0.22
const MOUSE_SENSITIVITY: float = 0.0022
const FOLLOW_SMOOTH_SPEED: float = 16.0
const GROUND_CLEARANCE: float = 0.35
const AIM_DISTANCE: float = 6.0

var _world: Node = null
var _map: Node3D = null
var _rts_rig: RtsCameraController = null
var _rts_camera: Camera3D = null
var _camera: Camera3D = null
var _local_player_id: int = 1
var _active: bool = false
var _controls_enabled: bool = true
var _yaw: float = PI
var _pitch: float = STARTING_PITCH
var _distance: float = CAMERA_DISTANCE
var _pivot: Vector3 = Vector3.ZERO
var _pivot_snapped: bool = false
var _rts_edge_pan_was_enabled: bool = true
var _attack_feedback_cooldown: float = 0.0


func _ready() -> void:
	_ensure_camera()


## Binds the controller to the live world, ground map and RTS camera rig.
func configure(
	world: Node,
	map: Node3D,
	rts_rig: RtsCameraController,
	local_player_id: int = 1
) -> void:
	_world = world
	_map = map
	_rts_rig = rts_rig
	_local_player_id = local_player_id
	_rts_camera = _rts_rig.get_camera() if _rts_rig != null else null
	_ensure_camera()
	if _camera != null and not _active:
		_camera.current = false


## Enables or disables hero-mode input (used while menus pause the match).
## Disabling while active leaves hero mode and restores the RTS camera.
func set_controls_enabled(enabled: bool) -> void:
	if _controls_enabled == enabled:
		return
	_controls_enabled = enabled
	if not enabled:
		if _active:
			exit_hero_mode(&"disabled")
	else:
		_set_mouse_captured(_active)


## True while the third-person hero camera owns the view.
func is_hero_mode_active() -> bool:
	return _active


## Hero camera (valid after [method configure]); used by visibility culling.
func get_camera() -> Camera3D:
	_ensure_camera()
	return _camera


func get_yaw_radians() -> float:
	return _yaw


func get_pitch_radians() -> float:
	return _pitch


## Toggles hero mode; returns the new active state.
func toggle_hero_mode() -> bool:
	if _active:
		exit_hero_mode(&"toggle")
		return false
	return enter_hero_mode()


## Switches to the third-person hero camera when the local hero is alive.
func enter_hero_mode() -> bool:
	if _active or not _controls_enabled:
		return false
	var hero: SkirmishUnitEntity = _get_hero_unit()
	if hero == null:
		feedback.emit("Your hero is not available right now.", true)
		return false
	_active = true
	# Camera forward matches the hero's facing: camera yaw = facing + PI.
	_yaw = wrapf(hero.rotation.y + PI, -PI, PI)
	_pitch = STARTING_PITCH
	_distance = CAMERA_DISTANCE
	_pivot = _hero_pivot(hero)
	_pivot_snapped = true
	_suspend_rts_rig(true)
	_ensure_camera()
	if _camera != null:
		_camera.current = true
		_update_camera_transform(hero, 0.0)
	_set_mouse_captured(true)
	hero_mode_changed.emit(true)
	return true


## Returns to the RTS camera focused on the hero's ground position.
func exit_hero_mode(reason: StringName = &"") -> void:
	if not _active:
		return
	_active = false
	var hero: SkirmishUnitEntity = _get_hero_unit()
	_suspend_rts_rig(false)
	if _camera != null:
		_camera.current = false
	if _rts_camera != null and is_instance_valid(_rts_camera):
		_rts_camera.current = true
	if _rts_rig != null and hero != null:
		_rts_rig.set_focus_immediate(Vector3(hero.global_position.x, 0.0, hero.global_position.z))
	_set_mouse_captured(false)
	if reason == &"" or reason == &"toggle" or reason == &"cancel":
		feedback.emit("Returned to RTS view.", false)
	hero_mode_changed.emit(false)


## Applies a relative mouse-look delta (pixels) to the hero camera.
func apply_look_delta(relative: Vector2) -> void:
	if not _active or not _controls_enabled:
		return
	if not (is_finite(relative.x) and is_finite(relative.y)):
		return
	_yaw = wrapf(_yaw - relative.x * MOUSE_SENSITIVITY, -PI, PI)
	_pitch = clampf(_pitch - relative.y * MOUSE_SENSITIVITY, MIN_PITCH, MAX_PITCH)


## Orders the hero to strike the best hostile in reach along the camera aim.
## Returns the target entity id that was ordered (0 when nothing was in reach).
func perform_attack() -> int:
	if not _active or not _controls_enabled or _world == null:
		return 0
	var hero: SkirmishUnitEntity = _get_hero_unit()
	if hero == null:
		return 0
	var aim: Vector3 = _get_camera_forward()
	var target_id: int = 0
	if _world.has_method("find_hero_attack_target"):
		target_id = int(_world.call("find_hero_attack_target", _local_player_id, hero.entity_id, aim, SkirmishHeroRules.HERO_ATTACK_REACH))
	if target_id <= 0:
		if _attack_feedback_cooldown <= 0.0:
			_attack_feedback_cooldown = 0.6
			feedback.emit("No enemy in reach.", false)
		return 0
	if _world.has_method("request_hero_attack"):
		_world.call("request_hero_attack", _local_player_id, hero.entity_id, target_id)
	return target_id


func _unhandled_input(event: InputEvent) -> void:
	if not _controls_enabled:
		return
	if event.is_action_pressed("toggle_hero_mode"):
		toggle_hero_mode()
		get_viewport().set_input_as_handled()
		return
	if not _active:
		return
	if event.is_action_pressed("cancel_action") or event.is_action_pressed("ui_cancel"):
		exit_hero_mode(&"cancel")
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		apply_look_delta((event as InputEventMouseMotion).relative)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("hero_attack"):
		perform_attack()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("camera_zoom_in"):
		_distance = clampf(_distance - ZOOM_STEP, CAMERA_MIN_DISTANCE, CAMERA_MAX_DISTANCE)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("camera_zoom_out"):
		_distance = clampf(_distance + ZOOM_STEP, CAMERA_MIN_DISTANCE, CAMERA_MAX_DISTANCE)
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if _attack_feedback_cooldown > 0.0:
		_attack_feedback_cooldown = maxf(_attack_feedback_cooldown - delta, 0.0)
	if not _active or not _controls_enabled:
		return
	var hero: SkirmishUnitEntity = _get_hero_unit()
	if hero == null:
		exit_hero_mode(&"hero_lost")
		feedback.emit("Your hero has fallen.", true)
		return
	if _world == null or not _world.has_method("request_hero_move_input"):
		return
	var move_axis: Vector2 = Input.get_vector("camera_pan_left", "camera_pan_right", "camera_pan_up", "camera_pan_down")
	var move_direction: Vector3 = SkirmishHeroRules.move_direction_from_input(move_axis, _yaw)
	var look_direction: Vector3 = _get_camera_forward()
	var sprinting: bool = Input.is_action_pressed("hero_sprint")
	_world.call("request_hero_move_input", _local_player_id, hero.entity_id, move_direction, look_direction, delta, sprinting)


func _process(delta: float) -> void:
	if not _active or not _controls_enabled:
		return
	var hero: SkirmishUnitEntity = _get_hero_unit()
	if hero == null:
		exit_hero_mode(&"hero_lost")
		feedback.emit("Your hero has fallen.", true)
		return
	_update_camera_transform(hero, delta)


func _update_camera_transform(hero: SkirmishUnitEntity, delta: float) -> void:
	if hero == null or not is_instance_valid(hero) or _camera == null:
		return
	var target_pivot: Vector3 = _hero_pivot(hero)
	if _pivot_snapped or delta <= 0.0:
		_pivot = target_pivot
		_pivot_snapped = false
	else:
		var blend: float = 1.0 - exp(-FOLLOW_SMOOTH_SPEED * maxf(delta, 0.0))
		_pivot = _pivot.lerp(target_pivot, blend)
	var forward: Vector3 = _get_camera_forward()
	var right: Vector3 = Vector3(cos(_yaw), 0.0, -sin(_yaw))
	var look_direction := Vector3(
		forward.x * cos(_pitch),
		sin(_pitch),
		forward.z * cos(_pitch)
	)
	var camera_position: Vector3 = _pivot - look_direction * _distance + right * SHOULDER_OFFSET
	var ground_y: float = _ground_height_at(camera_position)
	camera_position.y = maxf(camera_position.y, ground_y + GROUND_CLEARANCE)
	_camera.global_position = camera_position
	var aim: Vector3 = _pivot + look_direction * AIM_DISTANCE + right * SHOULDER_OFFSET * 0.35
	if camera_position.distance_squared_to(aim) > 0.0001:
		_camera.look_at(aim, Vector3.UP)


func _hero_pivot(hero: SkirmishUnitEntity) -> Vector3:
	return hero.global_position + Vector3(0.0, PIVOT_HEIGHT, 0.0)


func _get_camera_forward() -> Vector3:
	return SkirmishHeroRules.get_forward_from_yaw(_yaw)


func _get_hero_unit() -> SkirmishUnitEntity:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_hero_unit"):
		return null
	return _world.call("get_hero_unit", _local_player_id) as SkirmishUnitEntity


func _ground_height_at(point: Vector3) -> float:
	if _map != null and _map.has_method("get_ground_height"):
		return float(_map.call("get_ground_height", Vector3(point.x, 0.0, point.z)))
	return 0.0


func _suspend_rts_rig(suspend: bool) -> void:
	if _rts_rig == null or not is_instance_valid(_rts_rig):
		return
	if suspend:
		_rts_edge_pan_was_enabled = _rts_rig.edge_pan_enabled
		_rts_rig.edge_pan_enabled = false
		_rts_rig.set_process(false)
		_rts_rig.set_physics_process(false)
		_rts_rig.set_process_unhandled_input(false)
	else:
		_rts_rig.edge_pan_enabled = _rts_edge_pan_was_enabled
		_rts_rig.set_process(true)
		_rts_rig.set_physics_process(true)
		_rts_rig.set_process_unhandled_input(true)


func _ensure_camera() -> void:
	if _camera != null and is_instance_valid(_camera):
		return
	_camera = Camera3D.new()
	_camera.name = "HeroCamera"
	_camera.fov = CAMERA_FOV_DEGREES
	_camera.near = CAMERA_NEAR
	_camera.far = CAMERA_FAR
	_camera.current = false
	add_child(_camera)


func _set_mouse_captured(captured: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE)
