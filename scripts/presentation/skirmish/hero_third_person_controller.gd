class_name HeroThirdPersonController
extends Node
## Presentation/input controller for the local player's nation hero.
##
## Pressing [code]toggle_hero_mode[/code] (T) swaps the RTS camera for a
## third-person action-RTS hero camera (pulled back, raised, shoulder-framed,
## collision/ground safe); WASD moves, mouse looks, LMB strikes, Shift sprints.
## Gameplay effects go through the world contract intents; this node never
## edits health, positions or cooldowns directly.

signal hero_mode_changed(active: bool)
signal feedback(message: String, is_error: bool)
## Emitted when the hostile entity under the aim cone changes (0 = none in reach).
signal aim_target_changed(target_id: int)
## Emitted after [method perform_attack] resolves (0 = miss / nothing in reach).
signal attack_performed(target_id: int)
## Emitted when ranged aiming (holding RMB) starts or stops in hero mode.
signal ranged_aim_changed(active: bool)
## Emitted after [method perform_ranged_attack] starts an authoritative shot.
signal ranged_shot_fired(result: Dictionary)
## Emitted when the authoritative ranged service resolves one of our shots.
signal ranged_shot_resolved(shot: Dictionary)

const HERO_CAMERA_META: StringName = &"hero_camera"
const CAMERA_FOV_DEGREES: float = 68.0
const SPRINT_FOV_KICK_DEGREES: float = 4.0
const CAMERA_NEAR: float = 0.08
## Bounded battlefield bubble: depth fog fades distant scenery/entities and the
## far plane clips past the view distance.
const HERO_VIEW_DISTANCE: float = 58.0
const CAMERA_FAR: float = 64.0
const PIVOT_HEIGHT: float = 1.75
## Extra pivot height while the hero is mounted so framing stays on the rider.
const MOUNT_PIVOT_RISE: float = 0.45
## GTA-style elevated rear framing: camera boom raised above the hero and
## pitched ~24 deg down onto the battlefield ahead, hero in the lower third.
const SHOULDER_OFFSET: float = 1.2
const CAMERA_DISTANCE: float = 7.4
const CAMERA_MIN_DISTANCE: float = 3.6
const CAMERA_MAX_DISTANCE: float = 11.5
const ZOOM_STEP: float = 0.7
const MIN_PITCH: float = -1.05
const MAX_PITCH: float = 0.45
const STARTING_PITCH: float = -0.42
const MOUSE_SENSITIVITY: float = 0.0022
const LOOK_SENSITIVITY_Y_SCALE: float = 0.85
const FOLLOW_SMOOTH_SPEED: float = 20.0
const VELOCITY_SMOOTH_SPEED: float = 9.0
const LOOK_AHEAD_SECONDS: float = 0.30
const LOOK_AHEAD_MAX: float = 1.5
const AIM_DISTANCE: float = 15.0
## Aim point raised above the pivot ray so the hero sits in the lower third.
const VERTICAL_FRAMING: float = 3.3
const FRAMING_SCALE_MIN: float = 0.62
const FRAMING_SCALE_MAX: float = 1.2
const GROUND_CLEARANCE: float = 0.5
const MAP_EDGE_MARGIN: float = 0.8
const MAX_GROUND_LIFT: float = 2.6
const COLLISION_MARGIN: float = 0.3
const COLLISION_MASK: int = 1
const MIN_COLLISION_DISTANCE: float = 1.1
const COLLISION_SNAP_SPEED: float = 28.0
const COLLISION_RELEASE_SPEED: float = 5.0
const ENTER_BLEND_SECONDS: float = 0.4
const ENTER_BLEND_EXTRA_DISTANCE: float = 0.22
const ENTER_BLEND_PITCH_OFFSET: float = -0.1
const ENTER_BLEND_FOV_OFFSET: float = -10.0
const AIM_SCAN_INTERVAL: float = 0.12
const MAX_SANE_HERO_SPEED: float = 25.0
## Resource trees/rocks and decorative forest trees have no physics colliders,
## so the boom ray alone passes straight through their foliage. Analytic
## vertical cylinders (from each model's visual AABB) stop the camera in front
## of them; the nearby list refreshes at 4 Hz instead of every frame.
const OCCLUDER_REFRESH_INTERVAL: float = 0.25
const OCCLUDER_RANGE: float = 18.0
const OCCLUDER_CELL_SIZE: float = 8.0
const RESOURCE_CACHE_INTERVAL: float = 0.75
const RAYCAST_FRAME_STRIDE: int = 2
const OCCLUDER_RADIUS_SCALE: float = 0.9
## Extra gap kept between the lens and any foliage cylinder so a canopy does
## not fill half the frame from 1 m away (GTA-style camera keeps clear space).
const OCCLUDER_FOLIAGE_CLEARANCE: float = 0.8
const OCCLUDER_MIN_RADIUS: float = 0.35
const OCCLUDER_MOVE_EPSILON: float = 1.0
## Obstruction-aware pitch lift: when the boom is compressed (foliage, rocks,
## low walls), the camera temporarily pitches down / rises over the blocker so
## the hero stays readable instead of jamming against his back.
const OCCLUSION_LIFT_MAX: float = 0.5
const OCCLUSION_LIFT_STEP: float = 0.1
const OCCLUSION_LIFT_TRIGGER_RATIO: float = 0.8
const OCCLUSION_LIFT_GOAL_RATIO: float = 0.88
const OCCLUSION_LIFT_MIN_GAIN: float = 0.35
const OCCLUSION_LIFT_RAISE_SPEED: float = 7.0
const OCCLUSION_LIFT_RELAX_SPEED: float = 3.5
## Non-solid foliage (resource trees, rocks, forest decor) is cut out of view
## when it blocks the sightline between lens and hero instead of jamming the
## boom against the hero's back (Compatibility renderer has no dither fade).
const CUTOUT_LENS_MARGIN: float = 0.55
const CUTOUT_SEGMENT_INSET: float = 0.35
const OCCLUDER_KINDS: Array[StringName] = [&"tree", &"stone", &"gold", &"berry", &"wood"]
const FORESTS_NODE_NAME: StringName = &"Forests"
const DECOR_DRESSING_NODE_NAME: StringName = &"Dressing"
const BROADLEAF_PREFIX: String = "Broadleaf_"
const DECOR_TREE_PREFIXES: Array[String] = ["DecoTree_", "Sapling_"]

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
var _pivot_snapped: bool = true
var _rts_edge_pan_was_enabled: bool = true
var _attack_feedback_cooldown: float = 0.0
var _hero: SkirmishUnitEntity = null
var _physics_prev_pos: Vector3 = Vector3.ZERO
var _physics_curr_pos: Vector3 = Vector3.ZERO
var _last_rendered_pos: Vector3 = Vector3.ZERO
var _smoothed_velocity: Vector3 = Vector3.ZERO
var _current_distance: float = CAMERA_DISTANCE
var _current_fov: float = CAMERA_FOV_DEGREES
var _sprinting_moving: bool = false
var _blend_elapsed: float = ENTER_BLEND_SECONDS
var _aim_scan_elapsed: float = 0.0
var _current_aim_target: int = 0
var _occluders: Array[Dictionary] = []
var _occluder_extent_cache: Dictionary = {}   # int visual root id -> Vector3(radius, top, bottom)
var _occluder_elapsed: float = 0.0
var _occluder_anchor: Vector2 = Vector2(INF, INF)
var _occlusion_lift: float = 0.0
var _occluder_parts_cache: Dictionary = {}
var _static_cells: Dictionary = {}
var _static_cells_map: Node3D = null
var _static_cells_built: bool = false
var _resource_cells: Dictionary = {}
var _resource_cells_world: Node = null
var _resource_cache_elapsed: float = RESOURCE_CACHE_INTERVAL
var _raycast_physics_frame: int = -1
var _cached_base_ratio: float = 1.0
var _cached_final_ratio: float = 1.0
var _cached_lift: float = 0.0
var _last_occlusion_pivot: Vector3 = Vector3(INF, INF, INF)
var _cutout_parts: Dictionary = {}   # int occluder key -> Array[Node3D] parts hidden by the hero camera
var _ranged_aiming: bool = false
var _ranged_service: HeroRangedAttackService = null
var _ranged_aim_info: Dictionary = {}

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
	_static_cells_built = false
	_resource_cells_world = null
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

func get_zoom_distance() -> float:
	return _distance

## Maximum visible distance from the hero camera lens (metres).
func get_view_distance() -> float:
	return HERO_VIEW_DISTANCE

func is_sprinting_moving() -> bool:
	return _active and _sprinting_moving

## Hero entity currently under the aim cone (0 when none is in reach).
func get_aim_target() -> int:
	return _current_aim_target

## True while RMB ranged aiming is held in hero mode.
func is_ranged_aiming() -> bool:
	return _ranged_aiming

func get_ranged_aim_info() -> Dictionary:
	return _ranged_aim_info.duplicate()
func get_ranged_aim_point() -> Vector3:
	return _ranged_aim_info.get("aim_point", Vector3.ZERO) as Vector3
func get_ranged_aim_distance() -> float:
	return float(_ranged_aim_info.get("aim_distance", 0.0))
func get_ranged_max_range() -> float:
	return float(_ranged_aim_info.get("max_range", 0.0))
func get_ranged_target_id() -> int:
	return int(_ranged_aim_info.get("target_entity_id", 0))
func get_ranged_target_name() -> String:
	return String(_ranged_aim_info.get("target_name", ""))
func is_ranged_target_in_range() -> bool:
	return bool(_ranged_aim_info.get("target_in_range", false))
func is_ranged_aim_clamped() -> bool:
	return bool(_ranged_aim_info.get("clamped", false))
func is_ranged_aim_valid() -> bool:
	return bool(_ranged_aim_info.get("valid", false))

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
	_hero = hero
	_snap_hero_tracking(hero)
	_pivot = _hero_pivot_at(hero.global_position)
	_pivot_snapped = true
	_current_distance = CAMERA_DISTANCE
	_current_fov = CAMERA_FOV_DEGREES + ENTER_BLEND_FOV_OFFSET
	_blend_elapsed = 0.0
	_smoothed_velocity = Vector3.ZERO
	_current_aim_target = 0
	_aim_scan_elapsed = 0.0
	_occluder_elapsed = OCCLUDER_REFRESH_INTERVAL
	_occluder_anchor = Vector2(INF, INF)
	_occlusion_lift = 0.0
	_raycast_physics_frame = -1
	_restore_cutouts()
	_refresh_camera_occluders(hero.global_position)
	_sprinting_moving = false
	_ranged_aiming = false
	_ranged_aim_info = {}
	_connect_ranged_service()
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
	set_ranged_aiming(false)
	_disconnect_ranged_service()
	_hero = null
	_sprinting_moving = false
	_occlusion_lift = 0.0
	_restore_cutouts()
	if _current_aim_target != 0:
		_current_aim_target = 0
		aim_target_changed.emit(0)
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
	_pitch = clampf(_pitch - relative.y * MOUSE_SENSITIVITY * LOOK_SENSITIVITY_Y_SCALE, MIN_PITCH, MAX_PITCH)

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
		attack_performed.emit(0)
		return 0
	if _world.has_method("request_hero_attack"):
		_world.call("request_hero_attack", _local_player_id, hero.entity_id, target_id)
	if _current_aim_target != target_id:
		_current_aim_target = target_id
		aim_target_changed.emit(target_id)
	attack_performed.emit(target_id)
	return target_id

## Starts/stops ranged aiming (RMB hold). Only activates while hero mode owns
## input; deactivating is always allowed so mode exit clears it cleanly.
func set_ranged_aiming(active: bool) -> void:
	if active and (not _active or not _controls_enabled):
		return
	if _ranged_aiming == active:
		return
	_ranged_aiming = active
	if active and _current_aim_target != 0:
		# The melee lock and the ranged reticle are mutually exclusive.
		_current_aim_target = 0
		aim_target_changed.emit(0)
	if not active:
		_ranged_aim_info = {}
	elif _active and _controls_enabled:
		_refresh_ranged_aim(_get_hero_unit())
	ranged_aim_changed.emit(active)

## Requests one aimed ranged shot along the camera's horizontal forward.
## The world/service owns target pick, cooldown and damage; this method only
## sends the aim intent and reports the authoritative result. Returns the
## service result dictionary (empty when hero mode is not ready to fire).
func perform_ranged_attack() -> Dictionary:
	if not _active or not _controls_enabled or _world == null:
		return {}
	var hero: SkirmishUnitEntity = _get_hero_unit()
	if hero == null:
		return {}
	if not _world.has_method("request_hero_ranged_attack"):
		return {}
	var result: Dictionary = {}
	_refresh_ranged_aim(hero)
	if not bool(_ranged_aim_info.get("valid", false)):
		_handle_ranged_failure({"reason": SkirmishHeroRangedRules.REASON_INVALID_AIM})
		return {}
	var send_direction: Vector3 = _ranged_aim_info.get("raw_aim_direction", _ranged_aim_info.get("aim_direction", Vector3.ZERO)) as Vector3
	var send_distance: float = float(_ranged_aim_info.get("raw_aim_distance", _ranged_aim_info.get("aim_distance", -1.0)))
	var raw: Variant = _world.call("request_hero_ranged_attack", _local_player_id, hero.entity_id, send_direction, send_distance)
	if raw is Dictionary:
		result = raw as Dictionary
	if not bool(result.get("ok", false)):
		_handle_ranged_failure(result)
		return result
	ranged_shot_fired.emit(result)
	attack_performed.emit(int(result.get("target_entity_id", 0)))
	return result

func _handle_ranged_failure(result: Dictionary) -> void:
	var reason: StringName = StringName(result.get("reason", &""))
	match reason:
		SkirmishHeroRangedRules.REASON_COOLDOWN:
			var remaining: float = maxf(float(result.get("cooldown_remaining", 0.0)), 0.0)
			feedback.emit("Ranged attack recharging (%.1fs)." % remaining, true)
		SkirmishHeroRangedRules.REASON_RANGED_DISABLED:
			feedback.emit("This hero has no ranged attack.", true)
		SkirmishHeroRangedRules.REASON_INVALID_AIM:
			feedback.emit("Aim horizontally to shoot.", true)
		SkirmishHeroRangedRules.REASON_INVALID_HERO:
			_handle_hero_lost()
		SkirmishHeroRangedRules.REASON_MATCH_INACTIVE:
			feedback.emit("The match is not active.", true)
		_:
			feedback.emit("Cannot shoot right now.", true)

func _connect_ranged_service() -> void:
	_disconnect_ranged_service()
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_hero_ranged_service"):
		return
	var raw: Variant = _world.call("get_hero_ranged_service")
	if not (raw is HeroRangedAttackService):
		return
	var service: HeroRangedAttackService = raw as HeroRangedAttackService
	if not service.shot_resolved.is_connected(_on_ranged_shot_resolved):
		service.shot_resolved.connect(_on_ranged_shot_resolved)
	_ranged_service = service

func _disconnect_ranged_service() -> void:
	if _ranged_service != null and is_instance_valid(_ranged_service):
		if _ranged_service.shot_resolved.is_connected(_on_ranged_shot_resolved):
			_ranged_service.shot_resolved.disconnect(_on_ranged_shot_resolved)
	_ranged_service = null

func _on_ranged_shot_resolved(shot: Dictionary) -> void:
	if int(shot.get("owner_player_id", 0)) != _local_player_id:
		return
	ranged_shot_resolved.emit(shot)

func _unhandled_input(event: InputEvent) -> void:
	if not _controls_enabled:
		return
	if TextFocusGuard.has_text_focus(self):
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
	if event.is_action_pressed("hero_ranged_aim"):
		set_ranged_aiming(true)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_released("hero_ranged_aim"):
		set_ranged_aiming(false)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("hero_attack"):
		if _ranged_aiming or Input.is_action_pressed("hero_ranged_aim"):
			perform_ranged_attack()
		else:
			perform_attack()
		get_viewport().set_input_as_handled()
		return
	var skill_slot: int = HeroSkillInput.slot_for_event(event)
	if skill_slot >= 0:
		request_skill_by_slot(skill_slot)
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
		_handle_hero_lost()
		return
	_hero = hero
	var text_focused: bool = TextFocusGuard.has_text_focus(self)
	set_ranged_aiming(not text_focused and Input.is_action_pressed("hero_ranged_aim"))
	_physics_prev_pos = _physics_curr_pos
	_physics_curr_pos = hero.global_position
	if _world == null or not _world.has_method("request_hero_move_input"):
		return
	var move_axis: Vector2 = Vector2.ZERO
	var sprinting: bool = false
	if not text_focused:
		move_axis = Input.get_vector("camera_pan_left", "camera_pan_right", "camera_pan_up", "camera_pan_down")
		sprinting = Input.is_action_pressed("hero_sprint")
	var move_direction: Vector3 = SkirmishHeroRules.move_direction_from_input(move_axis, _yaw)
	var look_direction: Vector3 = _get_camera_forward()
	_sprinting_moving = sprinting and move_direction.length_squared() > 0.01
	_world.call("request_hero_move_input", _local_player_id, hero.entity_id, move_direction, look_direction, delta, sprinting)
	if _ranged_aiming:
		# Ranged reticle replaces the melee lock while RMB is held.
		_aim_scan_elapsed = 0.0
		_refresh_ranged_aim(hero)
	else:
		_aim_scan_elapsed += delta
		if _aim_scan_elapsed >= AIM_SCAN_INTERVAL:
			_aim_scan_elapsed = 0.0
			_scan_aim_target(hero)
	_occluder_elapsed += delta
	_resource_cache_elapsed += delta
	var hero_xz := Vector2(hero.global_position.x, hero.global_position.z)
	if _occluder_elapsed >= OCCLUDER_REFRESH_INTERVAL or _occluder_anchor.distance_to(hero_xz) > OCCLUDER_MOVE_EPSILON:
		_refresh_camera_occluders(hero.global_position)

func _process(delta: float) -> void:
	if not _active or not _controls_enabled:
		return
	var hero: SkirmishUnitEntity = _hero
	if hero == null or not is_instance_valid(hero):
		hero = _get_hero_unit()
	if hero == null:
		_handle_hero_lost()
		return
	_hero = hero
	_update_camera_transform(hero, delta)
	if _ranged_aiming:
		_refresh_ranged_aim(hero)

func _refresh_ranged_aim(hero: SkirmishUnitEntity) -> void:
	var definition: HeroDefinition = null
	if _world != null and is_instance_valid(_world) and _world.has_method("get_player_hero_definition"):
		definition = _world.call("get_player_hero_definition", _local_player_id) as HeroDefinition
	_ranged_aim_info = HeroRangedAimSolver.resolve(_world, _map, _camera, hero, definition, _local_player_id)

## Skill ability ids (keys 1..4) in hero-HUD slot order; [] without a hero.
func get_hero_skill_ability_ids() -> Array[StringName]:
	return HeroSkillInput.get_ability_ids(_world, _local_player_id, _get_hero_unit())

## Requests the hero skill bound to [param slot] (0..3 = keys 1..4) in hero mode.
func request_skill_by_slot(slot: int) -> Dictionary:
	if not _active or not _controls_enabled or _world == null or not _world.has_method("request_hero_skill"):
		return {}
	var hero: SkirmishUnitEntity = _get_hero_unit()
	if hero == null:
		return {}
	var result: Dictionary = HeroSkillInput.request_slot(_world, _local_player_id, hero, _camera, _get_camera_forward(), slot)
	if not result.is_empty() and not bool(result.get("ok", false)):
		feedback.emit(HeroSkillInput.failure_message(StringName(result.get("reason", &"")), float(result.get("cooldown_remaining", 0.0))), true)
	return result

func _handle_hero_lost() -> void:
	exit_hero_mode(&"hero_lost")
	feedback.emit("Your hero has fallen.", true)

func _scan_aim_target(hero: SkirmishUnitEntity) -> void:
	var target_id: int = 0
	if hero != null and is_instance_valid(hero) and _world != null and _world.has_method("find_hero_attack_target"):
		target_id = int(_world.call("find_hero_attack_target", _local_player_id, hero.entity_id, _get_camera_forward(), SkirmishHeroRules.HERO_ATTACK_REACH))
	if target_id != _current_aim_target:
		_current_aim_target = target_id
		aim_target_changed.emit(target_id)

func _snap_hero_tracking(hero: SkirmishUnitEntity) -> void:
	var pos: Vector3 = hero.global_position
	_physics_prev_pos = pos
	_physics_curr_pos = pos
	_last_rendered_pos = pos

## Hero position interpolated between physics ticks so the camera never steps.
func _interpolated_hero_position() -> Vector3:
	var fraction: float = clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	return _physics_prev_pos.lerp(_physics_curr_pos, fraction)

func _update_camera_transform(hero: SkirmishUnitEntity, delta: float) -> void:
	if hero == null or not is_instance_valid(hero) or _camera == null:
		return
	var hero_pos: Vector3 = _interpolated_hero_position()
	if _pivot_snapped or delta <= 0.0:
		_pivot = _hero_pivot_at(hero_pos)
		_last_rendered_pos = hero_pos
		_smoothed_velocity = Vector3.ZERO
		_pivot_snapped = false
	else:
		var step: Vector3 = hero_pos - _last_rendered_pos
		if step.length() > MAX_SANE_HERO_SPEED * delta:
			# Teleport (respawn / scripted move): snap the rig instead of dragging it.
			_smoothed_velocity = Vector3.ZERO
			_pivot = _hero_pivot_at(hero_pos)
		else:
			var instant_velocity: Vector3 = step / delta
			_smoothed_velocity = _smoothed_velocity.lerp(
				Vector3(instant_velocity.x, 0.0, instant_velocity.z),
				1.0 - exp(-VELOCITY_SMOOTH_SPEED * delta))
			var look_ahead: Vector3 = (_smoothed_velocity * LOOK_AHEAD_SECONDS).limit_length(LOOK_AHEAD_MAX)
			var target_pivot: Vector3 = _hero_pivot_at(hero_pos) + look_ahead
			_pivot = _pivot.lerp(target_pivot, 1.0 - exp(-FOLLOW_SMOOTH_SPEED * delta))
		_last_rendered_pos = hero_pos

	_blend_elapsed = minf(_blend_elapsed + maxf(delta, 0.0), ENTER_BLEND_SECONDS)
	var enter_t: float = clampf(_blend_elapsed / ENTER_BLEND_SECONDS, 0.0, 1.0)
	var enter_remaining: float = pow(1.0 - enter_t, 3.0)
	var framing_scale: float = clampf(_distance / CAMERA_DISTANCE, FRAMING_SCALE_MIN, FRAMING_SCALE_MAX)
	var shoulder: float = SHOULDER_OFFSET * framing_scale
	var vertical: float = VERTICAL_FRAMING * framing_scale
	var base_pitch: float = clampf(_pitch + ENTER_BLEND_PITCH_OFFSET * enter_remaining, MIN_PITCH, MAX_PITCH)
	var boom: float = _distance * (1.0 + ENTER_BLEND_EXTRA_DISTANCE * enter_remaining)
	var forward: Vector3 = _get_camera_forward()
	var right: Vector3 = Vector3(cos(_yaw), 0.0, -sin(_yaw))
	var base_target: Vector3 = _camera_target_for_pitch(base_pitch, boom, forward, right, shoulder)
	var base_full: float = maxf(_pivot.distance_to(base_target), 0.001)
	var physics_frame: int = Engine.get_physics_frames()
	var can_solve: bool = delta <= 0.0 or _raycast_physics_frame < 0 or physics_frame - _raycast_physics_frame >= RAYCAST_FRAME_STRIDE
	can_solve = can_solve or _pivot.distance_to(_last_occlusion_pivot) > 1.0
	var base_allowed: float
	var lift_target: float
	if can_solve:
		_raycast_physics_frame = physics_frame
		_last_occlusion_pivot = _pivot
		base_allowed = _resolve_boom_distance(_pivot, base_target, base_full)
		_cached_base_ratio = clampf(base_allowed / base_full, 0.0, 1.0)
		lift_target = _choose_occlusion_lift(base_pitch, boom, forward, right, shoulder, base_full, base_allowed)
		_cached_lift = lift_target
	else:
		base_allowed = clampf(base_full * _cached_base_ratio, MIN_COLLISION_DISTANCE, base_full)
		lift_target = _cached_lift
	if delta <= 0.0:
		_occlusion_lift = lift_target
	elif lift_target > _occlusion_lift:
		_occlusion_lift = lerpf(_occlusion_lift, lift_target, 1.0 - exp(-OCCLUSION_LIFT_RAISE_SPEED * delta))
	else:
		_occlusion_lift = lerpf(_occlusion_lift, lift_target, 1.0 - exp(-OCCLUSION_LIFT_RELAX_SPEED * delta))
	if absf(_occlusion_lift - lift_target) < 0.002:
		_occlusion_lift = lift_target
	var pitch: float = clampf(base_pitch - _occlusion_lift, MIN_PITCH, MAX_PITCH)
	var look_direction := Vector3(forward.x * cos(pitch), sin(pitch), forward.z * cos(pitch))
	var desired: Vector3 = _camera_target_for_pitch(pitch, boom, forward, right, shoulder)
	var full_length: float = maxf(_pivot.distance_to(desired), 0.001)
	var allowed: float
	if can_solve:
		allowed = _resolve_boom_distance(_pivot, desired, full_length)
		_cached_final_ratio = clampf(allowed / full_length, 0.0, 1.0)
	else:
		allowed = clampf(full_length * _cached_final_ratio, MIN_COLLISION_DISTANCE, full_length)
	if delta <= 0.0:
		_current_distance = allowed
	elif allowed < _current_distance:
		var snap: float = 1.0 - exp(-COLLISION_SNAP_SPEED * delta)
		_current_distance = maxf(minf(lerpf(_current_distance, allowed, snap), allowed), MIN_COLLISION_DISTANCE)
	else:
		var relax: float = 1.0 - exp(-COLLISION_RELEASE_SPEED * delta)
		_current_distance = lerpf(_current_distance, allowed, relax)
	_current_distance = clampf(_current_distance, MIN_COLLISION_DISTANCE, full_length)
	var camera_position: Vector3 = _pivot.lerp(desired, _current_distance / full_length)
	camera_position = _clamp_to_playable_bounds(camera_position)
	camera_position = _apply_ground_safety(camera_position)
	camera_position = _clamp_to_playable_bounds(camera_position)

	var target_fov: float = CAMERA_FOV_DEGREES + (SPRINT_FOV_KICK_DEGREES if _sprinting_moving else 0.0) + ENTER_BLEND_FOV_OFFSET * enter_remaining
	if delta <= 0.0:
		_current_fov = target_fov
	else:
		_current_fov = lerpf(_current_fov, target_fov, 1.0 - exp(-7.0 * delta))

	_camera.global_position = camera_position
	_update_foliage_cutouts(camera_position)
	var aim: Vector3 = _pivot + look_direction * AIM_DISTANCE + Vector3.UP * vertical
	if camera_position.distance_squared_to(aim) > 0.0001:
		_camera.look_at(aim, Vector3.UP)
	if absf(_camera.fov - _current_fov) > 0.01:
		_camera.fov = _current_fov

## Hides the render parts of non-solid foliage / rocks that sit between the
## lens and the hero or crowd the lens, restoring them when the sightline
## clears. Only child geometry parts are toggled, so the frustum culler keeps
## owning VisualRoot visibility without bookkeeping conflicts.
func _update_foliage_cutouts(camera_position: Vector3) -> void:
	var wanted: Dictionary = {}
	var segment: Vector3 = camera_position - _pivot
	var segment_length: float = segment.length()
	if segment_length > 0.05:
		var direction: Vector3 = segment / segment_length
		var max_t: float = maxf(segment_length - CUTOUT_SEGMENT_INSET, 0.0)
		for occluder: Dictionary in _occluders:
			var parts: Variant = occluder.get("parts")
			if not (parts is Array) or (parts as Array).is_empty():
				continue
			var key: int = int(occluder.get("key", 0))
			if key <= 0:
				continue
			var blocks: bool = HeroCameraOcclusionMath.ray_occluder_distance(_pivot, direction, max_t, occluder) >= 0.0
			if not blocks:
				var center: Vector2 = occluder.get("center", Vector2.ZERO)
				var radius: float = float(occluder.get("radius", OCCLUDER_MIN_RADIUS))
				var planar: float = Vector2(camera_position.x - center.x, camera_position.z - center.y).length()
				var within_height: bool = camera_position.y >= float(occluder.get("min_y", -INF)) - 0.4 and camera_position.y <= float(occluder.get("max_y", INF)) + CUTOUT_LENS_MARGIN
				blocks = within_height and planar < radius + CUTOUT_LENS_MARGIN
			if blocks:
				wanted[key] = parts
	for key: Variant in _cutout_parts.keys():
		if not wanted.has(key):
			_restore_cutout_group(key)
	for key: Variant in wanted.keys():
		if _cutout_parts.has(key):
			continue
		var hidden: Array[Node3D] = []
		for part: Variant in wanted[key] as Array:
			if part is GeometryInstance3D and is_instance_valid(part) and (part as GeometryInstance3D).visible:
				(part as GeometryInstance3D).visible = false
				hidden.append(part as Node3D)
		if not hidden.is_empty():
			_cutout_parts[key] = hidden

func _restore_cutout_group(key: Variant) -> void:
	var hidden: Variant = _cutout_parts.get(key)
	if hidden is Array:
		for part: Variant in hidden as Array:
			if part is GeometryInstance3D and is_instance_valid(part):
				(part as GeometryInstance3D).visible = true
	_cutout_parts.erase(key)

## Restores every foliage part hidden by [_update_foliage_cutouts].
func _restore_cutouts() -> void:
	for key: Variant in _cutout_parts.keys():
		_restore_cutout_group(key)
	_cutout_parts.clear()

## Number of foliage / rock groups currently cut out of the hero view.
func get_cutout_count() -> int:
	return _cutout_parts.size()

## Desired camera point before collision resolution for a given pitch.
func _camera_target_for_pitch(pitch_value: float, boom: float, forward: Vector3, right: Vector3, shoulder: float) -> Vector3:
	var look_dir := Vector3(forward.x * cos(pitch_value), sin(pitch_value), forward.z * cos(pitch_value))
	return _pivot - look_dir * boom + right * shoulder

## Picks the extra downward pitch (0..OCCLUSION_LIFT_MAX) that clears the
## obstruction when the un-lifted boom is blocked. Prefers the smallest lift
## that restores most of the boom; falls back to the biggest clear gain.
func _choose_occlusion_lift(base_pitch: float, boom: float, forward: Vector3, right: Vector3, shoulder: float, base_full: float, base_allowed: float) -> float:
	if base_full <= MIN_COLLISION_DISTANCE + 0.5:
		return 0.0
	if base_allowed >= base_full * OCCLUSION_LIFT_TRIGGER_RATIO:
		return 0.0
	if base_pitch <= MIN_PITCH + 0.01:
		return 0.0
	var steps: int = int(round(OCCLUSION_LIFT_MAX / OCCLUSION_LIFT_STEP))
	var best_lift: float = 0.0
	var best_allowed: float = base_allowed
	for step_i: int in range(1, steps + 1):
		var candidate_lift: float = OCCLUSION_LIFT_STEP * float(step_i)
		var candidate_pitch: float = maxf(base_pitch - candidate_lift, MIN_PITCH)
		var candidate_target: Vector3 = _camera_target_for_pitch(candidate_pitch, boom, forward, right, shoulder)
		var candidate_full: float = maxf(_pivot.distance_to(candidate_target), 0.001)
		var candidate_allowed: float = _resolve_boom_distance(_pivot, candidate_target, candidate_full)
		if candidate_allowed > best_allowed + 0.001:
			best_allowed = candidate_allowed
			best_lift = candidate_lift
			if candidate_allowed >= base_full * OCCLUSION_LIFT_GOAL_RATIO:
				return candidate_lift
	if best_allowed >= base_allowed + OCCLUSION_LIFT_MIN_GAIN:
		return best_lift
	return 0.0

## Distance from [param pivot] toward the desired camera point that stays clear
## of solid world colliders (walls, buildings, trunks with physics bodies).
## Non-solid foliage is handled by cutouts so the boom does not jam.
func _resolve_boom_distance(pivot: Vector3, desired: Vector3, full_length: float) -> float:
	var allowed: float = full_length
	var space_state: PhysicsDirectSpaceState3D = _get_space_state()
	if space_state != null:
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(pivot, desired, COLLISION_MASK)
		query.collide_with_areas = false
		query.collide_with_bodies = true
		var hit: Dictionary = space_state.intersect_ray(query)
		if not hit.is_empty():
			var hit_position: Vector3 = hit.get("position", desired) as Vector3
			allowed = minf(allowed, pivot.distance_to(hit_position) - COLLISION_MARGIN)
	return clampf(allowed, MIN_COLLISION_DISTANCE, full_length)

## Rebuilds nearby non-colliding camera occluders from cached spatial cells.
func _refresh_camera_occluders(hero_position: Vector3) -> void:
	_occluder_elapsed = 0.0
	var anchor: Vector2 = Vector2(hero_position.x, hero_position.z)
	_occluder_anchor = anchor
	_occluders.clear()
	_refresh_static_occluder_cells()
	_refresh_resource_occluder_cells()
	var cell: Vector2i = _occluder_cell_for(anchor)
	var span: int = int(ceil(OCCLUDER_RANGE / OCCLUDER_CELL_SIZE))
	var range_sq: float = OCCLUDER_RANGE * OCCLUDER_RANGE
	for dz: int in range(-span, span + 1):
		for dx: int in range(-span, span + 1):
			var key: Vector2i = Vector2i(cell.x + dx, cell.y + dz)
			_append_cell_occluders(_static_cells.get(key, []) as Array, anchor, range_sq, true)
			_append_cell_occluders(_resource_cells.get(key, []) as Array, anchor, range_sq, false)

func _append_cell_occluders(roots: Array, anchor: Vector2, range_sq: float, check_visible: bool) -> void:
	for raw_root: Variant in roots:
		if not (raw_root is Node3D): continue
		var root: Node3D = raw_root as Node3D
		if not is_instance_valid(root) or not root.is_inside_tree(): continue
		if (check_visible and not root.is_visible_in_tree()) or (not check_visible and root.has_method("is_alive") and not bool(root.call("is_alive"))): continue
		var pos: Vector3 = root.global_position
		if Vector2(pos.x - anchor.x, pos.z - anchor.y).length_squared() > range_sq: continue
		_append_occluder(root, root.call("get_visual_root") as Node3D if root.has_method("get_visual_root") else null)
static func _occluder_cell_for(point: Vector2) -> Vector2i:
	return Vector2i(int(floor(point.x / OCCLUDER_CELL_SIZE)), int(floor(point.y / OCCLUDER_CELL_SIZE)))

static func _add_occluder_to_cell(cells: Dictionary, node: Node3D) -> void:
	var key: Vector2i = _occluder_cell_for(Vector2(node.global_position.x, node.global_position.z))
	if not cells.has(key): cells[key] = []
	(cells[key] as Array).append(node)
func _refresh_static_occluder_cells() -> void:
	if _static_cells_built and _static_cells_map == _map: return
	_static_cells_built = true
	_static_cells_map = _map
	_static_cells.clear()
	if _map == null or not is_instance_valid(_map): return
	var forests: Node = _map.get_node_or_null(NodePath(String(FORESTS_NODE_NAME)))
	if forests != null and forests is Node3D:
		for zone: Node in forests.get_children():
			for child: Node in zone.get_children():
				if child is Node3D and _is_decor_tree(String(child.name)): _add_occluder_to_cell(_static_cells, child as Node3D)
	var dressing: Node = _map.get_node_or_null(NodePath(String(DECOR_DRESSING_NODE_NAME)))
	if dressing != null:
		for child: Node in dressing.get_children():
			if child is Node3D and String(child.name).begins_with(BROADLEAF_PREFIX): _add_occluder_to_cell(_static_cells, child as Node3D)

func _refresh_resource_occluder_cells() -> void:
	if _resource_cells_world == _world and _resource_cache_elapsed < RESOURCE_CACHE_INTERVAL and not _resource_cells.is_empty(): return
	_resource_cache_elapsed = 0.0
	_resource_cells_world = _world
	_resource_cells.clear()
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_resource_nodes"): return
	var raw: Variant = _world.call("get_resource_nodes")
	if not (raw is Array): return
	for node: Variant in raw as Array:
		if not (node is Node3D): continue
		var resource: Node3D = node as Node3D
		if not resource.has_method("get_resource_kind"): continue
		if not OCCLUDER_KINDS.has(StringName(resource.call("get_resource_kind"))): continue
		if resource.has_method("is_alive") and not bool(resource.call("is_alive")): continue
		_add_occluder_to_cell(_resource_cells, resource)

func _append_occluder(root: Node3D, visual: Node3D) -> void:
	if root == null or not is_instance_valid(root): return
	var origin: Vector3 = root.global_position
	var target: Node3D = visual if visual != null and is_instance_valid(visual) else root
	var extents: Vector3 = _occluder_extents(target)
	if extents.x <= 0.0 or extents.y <= 0.0: return
	var key: int = int(target.get_instance_id())
	var parts: Array = _occluder_parts_cache.get(key, []) as Array
	if parts.is_empty():
		var found: Array = []
		for node: Node in target.find_children("*", "GeometryInstance3D", true, false):
			found.append(node as Node3D)
		if target is GeometryInstance3D: found.append(target)
		parts = found
		if _occluder_parts_cache.size() > 2048: _occluder_parts_cache.clear()
		_occluder_parts_cache[key] = parts
	_occluders.append({
		"center": Vector2(origin.x, origin.z),
		"radius": maxf(extents.x * OCCLUDER_RADIUS_SCALE, OCCLUDER_MIN_RADIUS) + OCCLUDER_FOLIAGE_CLEARANCE, "min_y": origin.y + extents.z - 0.1, "max_y": origin.y + extents.y,
		"target": target, "key": key, "parts": parts,
	})

## Cached (radius_xz, top_y, bottom_y) of [param root]'s merged mesh AABB in
## root-local space. Returns Vector3.ZERO when the subtree has no meshes.
func _occluder_extents(root: Node3D) -> Vector3:
	var cache_key: int = int(root.get_instance_id())
	if _occluder_extent_cache.has(cache_key):
		return _occluder_extent_cache[cache_key] as Vector3
	var result := Vector3.ZERO
	var inv: Transform3D = root.global_transform.affine_inverse()
	var merged := AABB()
	var first: bool = true
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var box: AABB = (inv * mi.global_transform) * mi.get_aabb()
		if first:
			merged = box
			first = false
		else:
			merged = merged.merge(box)
	if not first:
		var radius: float = maxf(merged.size.x, merged.size.z) * 0.5
		result = Vector3(radius, merged.end.y, merged.position.y)
	if _occluder_extent_cache.size() > 2048:
		_occluder_extent_cache.clear()
	_occluder_extent_cache[cache_key] = result
	return result

static func _is_decor_tree(node_name: String) -> bool:
	for prefix: String in DECOR_TREE_PREFIXES:
		if node_name.begins_with(prefix):
			return true
	return false

## Keeps the camera above the analytic terrain (ground clamp + mid-boom lift).
func _apply_ground_safety(camera_position: Vector3) -> Vector3:
	var result: Vector3 = camera_position
	var mid_point: Vector3 = _pivot.lerp(camera_position, 0.5)
	var mid_deficit: float = _ground_height_at(mid_point) + GROUND_CLEARANCE - mid_point.y
	if mid_deficit > 0.0:
		var needed: float = mid_deficit * 2.0
		result.y += minf(needed, MAX_GROUND_LIFT)
		if needed > MAX_GROUND_LIFT:
			var pull: float = clampf((needed - MAX_GROUND_LIFT) / maxf(needed, 0.001), 0.0, 0.6)
			result = result.lerp(_pivot, pull)
	var floor_y: float = _ground_height_at(result) + GROUND_CLEARANCE
	if result.y < floor_y:
		result.y = floor_y
	return result

## Keeps the camera (not the hero) inside the playable rectangle so map-edge
## framing never hovers over the void beyond the valley rim.
func _clamp_to_playable_bounds(point: Vector3) -> Vector3:
	var raw: Variant = null
	if _map != null and is_instance_valid(_map) and _map.has_method("get_playable_bounds"):
		raw = _map.call("get_playable_bounds")
	if not (raw is Rect2) and _world != null and is_instance_valid(_world) and _world.has_method("get_bounds"):
		raw = _world.call("get_bounds")
	if not (raw is Rect2):
		return point
	var bounds: Rect2 = raw as Rect2
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return point
	var clamped: Vector3 = point
	clamped.x = clampf(point.x, bounds.position.x - MAP_EDGE_MARGIN, bounds.end.x + MAP_EDGE_MARGIN)
	clamped.z = clampf(point.z, bounds.position.y - MAP_EDGE_MARGIN, bounds.end.y + MAP_EDGE_MARGIN)
	return clamped

func _get_space_state() -> PhysicsDirectSpaceState3D:
	if _camera == null or not is_instance_valid(_camera) or not _camera.is_inside_tree():
		return null
	var world_3d: World3D = _camera.get_world_3d()
	if world_3d == null:
		return null
	return world_3d.direct_space_state

func _hero_pivot_at(hero_position: Vector3) -> Vector3:
	var mounted: bool = _world != null and is_instance_valid(_world) and _world.has_method("is_hero_mounted") and bool(_world.call("is_hero_mounted", _local_player_id))
	return hero_position + Vector3(0.0, PIVOT_HEIGHT + (MOUNT_PIVOT_RISE if mounted else 0.0), 0.0)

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
	_camera.set_meta(HERO_CAMERA_META, true)
	add_child(_camera)

func _set_mouse_captured(captured: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE)
