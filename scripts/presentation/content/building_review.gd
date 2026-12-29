class_name BuildingReview
extends Node3D
## Standalone close-up showroom for one building model, used for visual review
## and screenshot scoring. Presentation only: no gameplay logic, no collision.
##
## Usage:
##   godot --path . --script /tmp/opencode/capture_scene.gd -- \
##     res://scenes/bootstrap/building_review.tscn out.png 10 --building=barracks
## Optional args: --view=three_quarter|front|side|top, --az=<deg>, --no_labels.

const BUILDING_KEYS: Array[StringName] = [
	&"building.town_center", &"building.resource_camp", &"building.campfire", &"building.house", &"building.healing_shrine", &"building.blacksmith",
	&"building.barracks", &"building.archery_range", &"building.workshop", &"building.stable",
	&"building.watchtower", &"building.guard_tower", &"building.ballista_tower",
	&"building.wooden_wall", &"building.stone_wall", &"building.reinforced_wall",
	&"building.market", &"building.tavern", &"building.siege_foundry", &"building.command_post",
	&"building.university", &"building.grand_bastion", &"building.castle", &"building.grand_castle", &"building.dock",
	&"building.farm", &"building.field", &"building.mill", &"building.hunting_lodge", &"building.grand_armory",
	&"building.monastery", &"building.bazaar", &"building.great_wall", &"building.shipyard",
	&"building.dawnspire_sanctum", &"building.forgehold", &"building.wardengrove_lodge",
	&"building.caravanserai",
]
const DEFAULT_AZIMUTH_DEG: float = 35.0
const PITCH_DEG: float = 24.0
const FRONT_PITCH_DEG: float = 8.0
const CAMERA_FOV: float = 34.0
const FRAME_FILL: float = 0.82
const GROUND_COLOR := Color("#3a4652")
const GROUND_EDGE_COLOR := Color("#5a6a78")
const MAT_COLOR := Color("#3b4753")
const GOLD_COLOR := Color("#d8b45a")
const LABEL_COLOR := Color("#f5ecd6")
const SUBTITLE_COLOR := Color("#aebccb")
const LABEL_OUTLINE := Color("#10161d")

var _key: StringName = &"building.barracks"
var _view: String = "three_quarter"
var _azimuth_deg: float = DEFAULT_AZIMUTH_DEG
var _show_labels: bool = true
var _model: Node3D
var _title: Label
var _subtitle: Label
var _hint: Label


func _ready() -> void:
	_parse_args()
	_configure_environment_and_lights()
	_build_ground()
	_build_camera()
	_build_overlay()
	_build_model()
	_frame_camera()
	_update_overlay()


## Returns the building key currently displayed.
func get_review_key() -> StringName:
	return _key


## Returns the model root node (null before _ready completes).
func get_review_model() -> Node3D:
	return _model


## Returns the mesh count of the displayed model.
func get_mesh_count() -> int:
	return PlaceholderModelFactory.count_meshes(_model) if _model != null else 0


func _parse_args() -> void:
	for raw: String in OS.get_cmdline_user_args():
		if raw.begins_with("--building="):
			var short_id: String = raw.trim_prefix("--building=").strip_edges()
			var key := StringName("building.%s" % short_id if not short_id.begins_with("building.") else short_id)
			if PlaceholderModelFactory.is_known_key(key):
				_key = key
		elif raw.begins_with("--view="):
			_view = raw.trim_prefix("--view=").strip_edges()
		elif raw.begins_with("--az="):
			_azimuth_deg = raw.trim_prefix("--az=").to_float()
		elif raw == "--no_labels":
			_show_labels = false


func _configure_environment_and_lights() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#22344c")
	sky_material.sky_horizon_color = Color("#8fa8bd")
	sky_material.sky_curve = 0.12
	sky_material.ground_bottom_color = Color("#1b232c")
	sky_material.ground_horizon_color = Color("#6c8498")
	var sky := Sky.new()
	sky.sky_material = sky_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_color = Color("#aebccb")
	environment.ambient_light_sky_contribution = 0.8
	environment.ambient_light_energy = 0.95
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.05
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = environment
	add_child(world_env)
	var key_light := DirectionalLight3D.new()
	key_light.name = "KeyLight"
	key_light.rotation_degrees = Vector3(-52.0, -30.0, 0.0)
	key_light.light_color = Color("#fff1dc")
	key_light.light_energy = 1.35
	key_light.shadow_enabled = true
	key_light.shadow_bias = 0.04
	key_light.directional_shadow_max_distance = 60.0
	add_child(key_light)
	var fill_light := DirectionalLight3D.new()
	fill_light.name = "FillLight"
	fill_light.rotation_degrees = Vector3(-34.0, 42.0, 0.0)
	fill_light.light_color = Color("#bcd2ea")
	fill_light.light_energy = 0.42
	fill_light.shadow_enabled = false
	add_child(fill_light)


func _build_ground() -> void:
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var plane := PlaneMesh.new()
	plane.size = Vector2(60.0, 60.0)
	ground.mesh = plane
	ground.material_override = _flat_material(GROUND_COLOR)
	add_child(ground)


func _build_camera() -> void:
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	camera.fov = CAMERA_FOV
	camera.near = 0.05
	camera.far = 120.0
	camera.current = true
	add_child(camera)


func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.name = "UI"
	add_child(layer)
	_title = _make_label(layer, "Title", 34, GOLD_COLOR, 26, 16, 900, 60)
	_subtitle = _make_label(layer, "Subtitle", 17, SUBTITLE_COLOR, 28, 64, 1000, 90)
	_hint = _make_label(layer, "Hint", 15, Color("#9fb0bf"), 28, 780, 1000, 812)
	_hint.text = "Building review close-up  ·  camera %s  ·  az %.0f°" % [_view, _azimuth_deg]
	for label: Label in [_title, _subtitle, _hint]:
		label.visible = _show_labels


func _make_label(parent: Node, node_name: String, font_size: int, color: Color, left: float, top: float, right: float, bottom: float) -> Label:
	var label := Label.new()
	label.name = node_name
	label.offset_left = left
	label.offset_top = top
	label.offset_right = right
	label.offset_bottom = bottom
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", LABEL_OUTLINE)
	label.add_theme_constant_override("outline_size", 6)
	parent.add_child(label)
	return label


func _build_model() -> void:
	_model = PlaceholderModelFactory.build_structure_model(_key)
	_model.name = "ReviewModel"
	add_child(_model)
	var definition: BuildingDefinition = _load_definition()
	if definition != null:
		_build_footprint(definition.footprint)


func _load_definition() -> BuildingDefinition:
	var short_id: String = String(_key).trim_prefix("building.")
	var path: String = "res://data/buildings/%s.tres" % short_id
	if not ResourceLoader.exists(path):
		return null
	return load(path) as BuildingDefinition


func _build_footprint(footprint: Vector2) -> void:
	var half_x: float = maxf(footprint.x * 0.5 + 0.25, 0.5)
	var half_z: float = maxf(footprint.y * 0.5 + 0.25, 0.5)
	var slab := MeshInstance3D.new()
	slab.name = "Footprint"
	var slab_mesh := BoxMesh.new()
	slab_mesh.size = Vector3(half_x * 2.0, 0.04, half_z * 2.0)
	slab.mesh = slab_mesh
	slab.position = Vector3(0.0, 0.02, 0.0)
	slab.material_override = _flat_material(MAT_COLOR)
	add_child(slab)
	var edge_height: float = 0.07
	var edge_thickness: float = 0.06
	var edges: Array[Dictionary] = [
		{"pos": Vector3(0.0, edge_height * 0.5, -half_z), "size": Vector3(half_x * 2.0, edge_height, edge_thickness)},
		{"pos": Vector3(0.0, edge_height * 0.5, half_z), "size": Vector3(half_x * 2.0, edge_height, edge_thickness)},
		{"pos": Vector3(-half_x, edge_height * 0.5, 0.0), "size": Vector3(edge_thickness, edge_height, half_z * 2.0)},
		{"pos": Vector3(half_x, edge_height * 0.5, 0.0), "size": Vector3(edge_thickness, edge_height, half_z * 2.0)},
	]
	for i: int in range(edges.size()):
		var edge := MeshInstance3D.new()
		edge.name = "FootprintEdge%d" % i
		var box := BoxMesh.new()
		box.size = edges[i]["size"] as Vector3
		edge.mesh = box
		edge.position = edges[i]["pos"] as Vector3
		edge.material_override = _flat_material(GROUND_EDGE_COLOR)
		add_child(edge)


func _flat_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.95
	return material


func _frame_camera() -> void:
	var camera: Camera3D = get_node_or_null(^"Camera3D") as Camera3D
	if camera == null or _model == null:
		return
	var bounds: Dictionary = _model_bounds()
	var center: Vector3 = bounds["center"] as Vector3
	var radius: float = maxf(float(bounds["radius"]), 0.6)
	var pitch_deg: float = PITCH_DEG
	var azimuth_deg: float = _azimuth_deg
	match _view:
		"front":
			pitch_deg = FRONT_PITCH_DEG
			azimuth_deg = 0.0
		"side":
			pitch_deg = FRONT_PITCH_DEG
			azimuth_deg = 90.0
		"top":
			pitch_deg = 70.0
		_:
			pitch_deg = PITCH_DEG
	var half_tan: float = tan(deg_to_rad(CAMERA_FOV * 0.5))
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var aspect: float = viewport_size.x / maxf(viewport_size.y, 1.0)
	# Fit the bounding sphere inside the tighter field-of-view half-angle.
	var vertical_half_sin: float = sin(deg_to_rad(CAMERA_FOV * 0.5))
	var horizontal_half_sin: float = sin(atan(half_tan * aspect))
	var fit_sin: float = minf(vertical_half_sin, horizontal_half_sin)
	var distance: float = radius * FRAME_FILL / maxf(fit_sin, 0.01)
	var pitch: float = deg_to_rad(pitch_deg)
	var azimuth: float = deg_to_rad(azimuth_deg)
	var offset := Vector3(
		sin(azimuth) * cos(pitch),
		sin(pitch),
		cos(azimuth) * cos(pitch)
	) * distance
	var focus := Vector3(center.x, maxf(center.y, float(bounds["min_y"]) + radius * 0.35), center.z)
	camera.look_at_from_position(focus + offset, focus, Vector3.UP)


func _model_bounds() -> Dictionary:
	var aabb := AABB()
	var has_point: bool = false
	var stack: Array[Node] = [_model]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child: Node in node.get_children():
			stack.append(child)
		if node is VisualInstance3D:
			var instance: VisualInstance3D = node as VisualInstance3D
			var local_box: AABB = instance.get_aabb()
			var xform: Transform3D = instance.global_transform if is_inside_tree() else instance.transform
			for corner: Vector3 in _aabb_corners(local_box):
				var point: Vector3 = xform * corner
				if not has_point:
					aabb = AABB(point, Vector3.ZERO)
					has_point = true
				else:
					aabb = aabb.expand(point)
	if not has_point:
		return {"center": Vector3.ZERO, "radius": 1.0, "min_y": 0.0, "height": 0.0}
	var center: Vector3 = aabb.get_center()
	var radius: float = maxf(aabb.size.length() * 0.5, 0.4)
	return {
		"center": center,
		"radius": radius,
		"min_y": aabb.position.y,
		"height": aabb.size.y,
		"width": aabb.size.x,
		"depth": aabb.size.z,
	}


func _aabb_corners(box: AABB) -> Array[Vector3]:
	var corners: Array[Vector3] = []
	for sx: float in [0.0, 1.0]:
		for sy: float in [0.0, 1.0]:
			for sz: float in [0.0, 1.0]:
				corners.append(box.position + Vector3(box.size.x * sx, box.size.y * sy, box.size.z * sz))
	return corners


func _update_overlay() -> void:
	var definition: BuildingDefinition = _load_definition()
	var display_name: String = PlaceholderModelFactory.get_display_name(_key)
	if definition != null and not definition.display_name.is_empty():
		display_name = definition.display_name
	var bounds: Dictionary = _model_bounds()
	var footprint_text: String = "no definition"
	if definition != null:
		footprint_text = "footprint %.1f × %.1f" % [definition.footprint.x, definition.footprint.y]
	_title.text = "%s  —  %s" % [display_name, String(_key)]
	_subtitle.text = "%s  ·  %d meshes  ·  bounds %.2f × %.2f × %.2f m (W×H×D)  ·  %d building keys" % [
		footprint_text,
		get_mesh_count(),
		float(bounds.get("width", 0.0)),
		float(bounds.get("height", 0.0)),
		float(bounds.get("depth", 0.0)),
		BUILDING_KEYS.size(),
	]
