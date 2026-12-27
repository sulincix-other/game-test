class_name SheepReview
extends Node3D
## Standalone showroom for the animated sheep model: graze, look-around, walk,
## carried on a worker and carcass side-by-side. Presentation only: no gameplay
## logic, no collision, deterministic poses (no auto-play) for screenshot review.
##
## Usage:
##   godot --path . --script /tmp/opencode/capture_scene.gd -- \
##     res://scenes/bootstrap/sheep_review.tscn out.png 6 --pose=graze
## Optional args: --pose=graze|look|walk|carried|carcass (close-up),
## --view=three_quarter|front|side|top, --az=<deg>, --pitch=<deg>, --no_labels.

const POSE_GRAZE: StringName = &"graze"
const POSE_LOOK: StringName = &"look"
const POSE_WALK: StringName = &"walk"
const POSE_CARRIED: StringName = &"carried"
const POSE_CARCASS: StringName = &"carcass"
const POSE_ORDER: Array[StringName] = [POSE_GRAZE, POSE_LOOK, POSE_WALK, POSE_CARRIED, POSE_CARCASS]

const POSE_LABELS: Dictionary = {
	POSE_GRAZE: "Graze (idle)",
	POSE_LOOK: "Look-around",
	POSE_WALK: "Walk",
	POSE_CARRIED: "Carried",
	POSE_CARCASS: "Carcass",
}
const POSE_LABEL_HEIGHTS: Dictionary = {
	POSE_GRAZE: 1.28,
	POSE_LOOK: 1.28,
	POSE_WALK: 1.32,
	POSE_CARRIED: 2.18,
	POSE_CARCASS: 0.86,
}
const FOCUS_TARGET_HEIGHTS: Dictionary = {
	POSE_GRAZE: 0.58,
	POSE_LOOK: 0.66,
	POSE_WALK: 0.62,
	POSE_CARRIED: 1.22,
	POSE_CARCASS: 0.36,
}
const FOCUS_DISTANCES: Dictionary = {
	POSE_GRAZE: 2.85,
	POSE_LOOK: 2.65,
	POSE_WALK: 2.95,
	POSE_CARRIED: 3.7,
	POSE_CARCASS: 2.85,
}

const STAGE_SPACING: float = 1.95
const GROUP_TARGET: Vector3 = Vector3(0.0, 0.62, 0.0)
const GROUP_DISTANCE: float = 9.6
const DEFAULT_AZIMUTH_DEG: float = 22.0
const DEFAULT_PITCH_DEG: float = 14.0
const CAMERA_FOV: float = 34.0
const GROUND_COLOR: Color = Color("#3e5637")
const LABEL_COLOR: Color = Color("#f7efd9")
const LABEL_OUTLINE: Color = Color("#12190f")
const WALK_SAMPLE_SECONDS: float = 0.15
const CARRIED_SAMPLE_SECONDS: float = 1.6
const GRAZE_SAMPLE_SECONDS: float = 1.35
const LOOK_SAMPLE_SECONDS: float = 5.35

var _focus_pose: StringName = &""
var _view: String = "three_quarter"
var _azimuth_deg: float = DEFAULT_AZIMUTH_DEG
var _pitch_deg: float = DEFAULT_PITCH_DEG
var _show_labels: bool = true
var _camera: Camera3D = null
var _stages: Dictionary = {}


func _ready() -> void:
	_parse_args()
	_configure_environment_and_lights()
	_build_ground()
	_build_scenery()
	_build_stages()
	_build_camera()
	_apply_focus_visibility()
	_frame_camera()


## Returns the focused pose (empty when the full lineup is shown).
func get_focus_pose() -> StringName:
	return _focus_pose


## Returns the stage node for [param pose] (null when unknown).
func get_stage(pose: StringName) -> Node3D:
	return _stages.get(pose) as Node3D


func get_stage_poses() -> Array[StringName]:
	var poses: Array[StringName] = []
	for pose: StringName in POSE_ORDER:
		if _stages.has(pose):
			poses.append(pose)
	return poses


func _parse_args() -> void:
	for raw: String in OS.get_cmdline_user_args():
		if raw.begins_with("--pose="):
			var requested := StringName(raw.trim_prefix("--pose=").strip_edges())
			if POSE_ORDER.has(requested):
				_focus_pose = requested
		elif raw.begins_with("--view="):
			_view = raw.trim_prefix("--view=").strip_edges()
		elif raw.begins_with("--az="):
			_azimuth_deg = raw.trim_prefix("--az=").to_float()
		elif raw.begins_with("--pitch="):
			_pitch_deg = raw.trim_prefix("--pitch=").to_float()
		elif raw == "--no_labels":
			_show_labels = false
	match _view:
		"front":
			_azimuth_deg = 0.0
			_pitch_deg = 10.0
		"side":
			_azimuth_deg = 86.0
			_pitch_deg = 12.0
		"top":
			_azimuth_deg = 18.0
			_pitch_deg = 64.0
		"three_quarter":
			pass


func _configure_environment_and_lights() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#2a4260")
	sky_material.sky_horizon_color = Color("#9cb6c8")
	sky_material.sky_curve = 0.12
	sky_material.ground_bottom_color = Color("#1c2718")
	sky_material.ground_horizon_color = Color("#6a8455")
	var sky := Sky.new()
	sky.sky_material = sky_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_color = Color("#b9c9bd")
	environment.ambient_light_sky_contribution = 0.7
	environment.ambient_light_energy = 0.8
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.05
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = environment
	add_child(world_env)
	var key_light := DirectionalLight3D.new()
	key_light.name = "KeyLight"
	key_light.rotation_degrees = Vector3(-48.0, -34.0, 0.0)
	key_light.light_color = Color("#fff2dc")
	key_light.light_energy = 1.22
	key_light.shadow_enabled = true
	key_light.shadow_bias = 0.04
	key_light.directional_shadow_max_distance = 45.0
	add_child(key_light)
	var fill_light := DirectionalLight3D.new()
	fill_light.name = "FillLight"
	fill_light.rotation_degrees = Vector3(-32.0, 48.0, 0.0)
	fill_light.light_color = Color("#bcd4ec")
	fill_light.light_energy = 0.38
	fill_light.shadow_enabled = false
	add_child(fill_light)


func _build_ground() -> void:
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var plane := PlaneMesh.new()
	plane.size = Vector2(60.0, 60.0)
	ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = GROUND_COLOR
	mat.roughness = 0.95
	ground.material_override = mat
	add_child(ground)


func _build_scenery() -> void:
	# A few low-poly tufts and rocks behind the lineup for depth (presentation only).
	var tuft_positions: Array[Vector3] = [
		Vector3(-4.4, 0.0, -1.6), Vector3(-2.9, 0.0, -2.0), Vector3(-1.1, 0.0, -1.7),
		Vector3(0.7, 0.0, -2.1), Vector3(2.4, 0.0, -1.6), Vector3(4.2, 0.0, -2.0),
		Vector3(-5.2, 0.0, 0.6), Vector3(5.1, 0.0, 0.4),
	]
	var tuft_root := PlaceholderPalette.group(self, "Scenery", Vector3.ZERO)
	for i: int in range(tuft_positions.size()):
		var pos: Vector3 = tuft_positions[i]
		PlaceholderPalette.sphere(tuft_root, &"pine_leaf_dark", 0.20, 0.34, pos + Vector3(0.0, 0.14, 0.0), Vector3.ZERO, 6, 2)
		PlaceholderPalette.sphere(tuft_root, &"oak_leaf_dark", 0.14, 0.26, pos + Vector3(0.16, 0.10, 0.06), Vector3.ZERO, 5, 2)
		if i % 3 == 0:
			PlaceholderPalette.sphere(tuft_root, &"stone", 0.16, 0.22, pos + Vector3(-0.35, 0.08, 0.12), Vector3.ZERO, 6, 2)


func _build_stages() -> void:
	var half: float = float(POSE_ORDER.size() - 1) * 0.5
	for index: int in range(POSE_ORDER.size()):
		var pose: StringName = POSE_ORDER[index]
		var stage := Node3D.new()
		stage.name = "Stage_%s" % String(pose)
		stage.position = Vector3((float(index) - half) * STAGE_SPACING, 0.0, 0.0)
		add_child(stage)
		_stages[pose] = stage
		match pose:
			POSE_GRAZE:
				stage.add_child(_spawn_sheep(0, GRAZE_SAMPLE_SECONDS, SheepAnimator.MODE_GRAZE))
			POSE_LOOK:
				stage.add_child(_spawn_sheep(0, LOOK_SAMPLE_SECONDS, SheepAnimator.MODE_GRAZE))
			POSE_WALK:
				stage.add_child(_spawn_sheep(0, WALK_SAMPLE_SECONDS, SheepAnimator.MODE_WALK, true, 0.9))
			POSE_CARRIED:
				_build_carried_stage(stage)
			POSE_CARCASS:
				var carcass: Node3D = SheepModelBuilder.build_carcass()
				carcass.rotation_degrees = Vector3(0.0, 16.0, 0.0)
				stage.add_child(carcass)
		var label_height: float = float(POSE_LABEL_HEIGHTS.get(pose, 1.3))
		_add_label(stage, String(POSE_LABELS.get(pose, String(pose))), Vector3(0.0, label_height, 0.0))


func _spawn_sheep(seed_value: int, seconds: float, mode: StringName, moving: bool = false, speed_ratio: float = 0.0) -> Node3D:
	var model: Node3D = SheepModelBuilder.build_sheep()
	var animator := SheepAnimator.new()
	if animator.bind(model, seed_value):
		var elapsed: float = 0.0
		while elapsed < seconds - 0.000001:
			var slice: float = minf(0.05, seconds - elapsed)
			animator.advance(slice, mode, moving, speed_ratio)
			elapsed += slice
	else:
		push_warning("SheepReview: failed to bind SheepAnimator to the review model.")
	return model


func _build_carried_stage(stage: Node3D) -> void:
	var rig := Node3D.new()
	rig.name = "CarriedRig"
	# Slight turn so the ewe draped across the back reads in three-quarter view.
	rig.rotation_degrees = Vector3(0.0, -26.0, 0.0)
	stage.add_child(rig)
	var worker: Node3D = PlaceholderModelFactory.build_model(&"unit.worker")
	if worker != null:
		rig.add_child(worker)
		TeamColorApplier.apply_to_model(worker, TeamColors.get_team_color(TeamColors.PLAYER_ID), 0.55, false)
	var sheep: Node3D = _spawn_sheep(0, CARRIED_SAMPLE_SECONDS, SheepAnimator.MODE_CARRIED)
	sheep.position = LivestockRules.get_carry_visual_offset()
	rig.add_child(sheep)
	# Show the owner-colored accents on the carried sheep; the ground disc is
	# hidden in game while carried, so drop it from the display rig too.
	TeamColorApplier.apply_to_model(sheep, TeamColors.get_team_color(TeamColors.ENEMY_ID), 0.45, false)
	var marker: MeshInstance3D = TeamColorApplier.get_base_marker(sheep)
	if marker != null:
		sheep.remove_child(marker)
		marker.queue_free()


func _add_label(stage: Node3D, text: String, pos: Vector3) -> void:
	var label := Label3D.new()
	label.name = "PoseLabel"
	label.text = text
	label.position = pos
	label.font_size = 44
	label.pixel_size = 0.0028
	label.modulate = LABEL_COLOR
	label.outline_modulate = LABEL_OUTLINE
	label.outline_size = 12
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.shaded = false
	label.visible = _show_labels
	stage.add_child(label)


func _build_camera() -> void:
	_camera = Camera3D.new()
	_camera.name = "Camera3D"
	_camera.fov = CAMERA_FOV
	add_child(_camera)
	_camera.current = true


func _apply_focus_visibility() -> void:
	for pose: StringName in _stages.keys():
		var stage: Node3D = _stages[pose] as Node3D
		if stage != null:
			stage.visible = _focus_pose == &"" or pose == _focus_pose


func _frame_camera() -> void:
	if _camera == null:
		return
	var target: Vector3 = GROUP_TARGET
	var distance: float = GROUP_DISTANCE
	if _focus_pose != &"" and _stages.has(_focus_pose):
		var stage: Node3D = _stages[_focus_pose] as Node3D
		var target_height: float = float(FOCUS_TARGET_HEIGHTS.get(_focus_pose, 0.6))
		target = stage.position + Vector3(0.0, target_height, 0.0)
		distance = float(FOCUS_DISTANCES.get(_focus_pose, 3.0))
	elif _view == "top":
		distance = GROUP_DISTANCE + 1.6
	var azimuth: float = deg_to_rad(_azimuth_deg)
	var pitch: float = deg_to_rad(_pitch_deg)
	var offset := Vector3(
		sin(azimuth) * cos(pitch),
		sin(pitch),
		cos(azimuth) * cos(pitch)
	) * distance
	_camera.position = target + offset
	_camera.look_at(target, Vector3.UP)
