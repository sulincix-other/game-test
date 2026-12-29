class_name MapPreview3D
extends SubViewportContainer
## Real-time 3D bird's-eye diorama of a map archetype rendered through its own
## [SubViewport] (own World3D, golden-hour sky + warm sun, angled camera).
##
## Geometry comes from the deterministic [MapPreview3DModel] spec: low-poly
## landmasses, ocean/water base, ponds, rivers, paths, hills, snow-capped
## mountains, clustered cone trees, team-colored spawn camps/banners and the
## capture-site Claim Spire landmarks with gold capture rings. Meshes and
## materials are shared through static caches; static dioramas render once
## (`UPDATE_ONCE`), the hero preview can slowly sway the camera when
## [member ambient_motion] is enabled and reduced motion is not requested.
## Purely presentational: never takes mouse/keyboard input and creates no
## physics bodies or collision shapes.

const CAMERA_FOV: float = 32.0
const CAMERA_ELEVATION_DEG: float = 50.0
const CAMERA_YAW_DEG: float = 26.0
const CAMERA_DISTANCE_FACTOR: float = 3.78
const CAMERA_TARGET: Vector3 = Vector3(0.0, 0.3, 0.35)
const ORBIT_SWAY_DEG: float = 9.0
const ORBIT_PERIOD: float = 16.0
const LAND_TOP_Y: float = 0.04
const BOARD_TOP_Y: float = -0.82
const SHORE_TOP_LAND: float = -0.14
const SHORE_TOP_OCEAN: float = -0.12
const RIVER_WIDTH: float = 0.44
const PATH_WIDTH: float = 0.20
const SITE_RING_HEIGHT: float = 0.07
const TONE_GREEN: Array[Color] = [Color(0.16, 0.33, 0.2), Color(0.28, 0.48, 0.27), Color(0.74, 0.46, 0.2)]
const TONE_DRY: Array[Color] = [Color(0.36, 0.4, 0.22), Color(0.52, 0.5, 0.28), Color(0.62, 0.48, 0.24)]
const TONE_COLD: Array[Color] = [Color(0.22, 0.34, 0.32), Color(0.36, 0.47, 0.44), Color(0.58, 0.62, 0.58)]
const BIOME_DRY: Array[StringName] = [&"desert", &"savanna"]
const BIOME_COLD: Array[StringName] = [&"tundra", &"highlands"]

static var _meshes: Dictionary = {}
static var _materials: Dictionary = {}

var _sub_viewport: SubViewport = null
var _environment: WorldEnvironment = null
var _sun: DirectionalLight3D = null
var _fill_light: DirectionalLight3D = null
var _camera: Camera3D = null
var _diorama_root: Node3D = null
var _spec: Dictionary = {}
var _has_spec: bool = false
var _ambient_motion: bool = false
var _reduced_motion: bool = false
var _orbit_phase: float = 0.0
var _yaw_degrees: float = CAMERA_YAW_DEG
var _rebuild_count: int = 0
var _last_build_ms: float = 0.0
var _built_spec_key: String = ""
var _scene_ready: bool = false
var _animating: bool = false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	stretch = true
	stretch_shrink = 1
	clip_contents = true


func _ready() -> void:
	_ensure_scene()
	if _has_spec:
		_rebuild_now()
	_refresh_animation()


func _process(delta: float) -> void:
	if not _animating or not _ambient_motion or _reduced_motion:
		return
	if not is_inside_tree() or not is_visible_in_tree():
		return
	_orbit_phase += maxf(delta, 0.0)
	_yaw_degrees = CAMERA_YAW_DEG + ORBIT_SWAY_DEG * sin(_orbit_phase * TAU / ORBIT_PERIOD)
	_update_camera()
	if _sub_viewport != null:
		_sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS


## True when the diorama viewport/scene is built (always after _ready).
func is_active() -> bool:
	return _scene_ready and _has_spec and _sub_viewport != null and _diorama_root != null


## True while the hero preview slowly sways (requires ambient_motion and no
## reduced-motion preference).
func is_animating() -> bool:
	return _animating


func set_ambient_motion(enabled: bool) -> void:
	_ambient_motion = enabled
	_refresh_animation()


func set_reduced_motion(reduced: bool) -> void:
	_reduced_motion = reduced
	_refresh_animation()


## Assigns the deterministic diorama spec; rebuilds cleanly when it changes.
## When called before entering the tree the build is deferred to _ready().
func set_diorama(spec: Dictionary, ambient_motion: bool = false, reduced_motion: bool = false) -> void:
	var new_key: String = str(spec.hash()) if not spec.is_empty() else ""
	_ambient_motion = ambient_motion
	_reduced_motion = reduced_motion
	if new_key == _built_spec_key and _has_spec and is_instance_valid(_diorama_root):
		_refresh_animation()
		return
	_spec = spec
	_has_spec = not spec.is_empty()
	if not _scene_ready:
		return
	if _has_spec:
		_rebuild_now()
	else:
		_clear_diorama()
	_refresh_animation()


## Frees the diorama geometry and clears the viewport (no leaks on rebuild).
func clear() -> void:
	_spec = {}
	_has_spec = false
	_built_spec_key = ""
	if _scene_ready:
		_clear_diorama()


func get_spec() -> Dictionary:
	return _spec.duplicate(true)


func get_sub_viewport() -> SubViewport:
	return _sub_viewport


func get_camera() -> Camera3D:
	return _camera


func get_sun() -> DirectionalLight3D:
	return _sun


func get_diorama_root() -> Node3D:
	return _diorama_root


func get_diorama_node_count() -> int:
	var total: int = 0
	if _diorama_root != null and is_instance_valid(_diorama_root):
		total = 1 + _count_nodes(_diorama_root)
	return total


func get_rebuild_count() -> int:
	return _rebuild_count


func get_last_build_ms() -> float:
	return _last_build_ms


func get_landmark_count() -> int:
	return _count_named_prefix(_diorama_root, "Site_")


func get_spawn_camp_count() -> int:
	return _count_named_prefix(_diorama_root, "Start_")


func _count_named_prefix(node: Node, prefix: String) -> int:
	if node == null or not is_instance_valid(node):
		return 0
	var total: int = 0
	for child: Node in node.get_children():
		if String(child.name).begins_with(prefix):
			total += 1
		total += _count_named_prefix(child, prefix)
	return total


static func clear_shared_caches() -> void:
	_meshes.clear()
	_materials.clear()


static func shared_cache_size() -> int:
	return _meshes.size() + _materials.size()


func _count_nodes(node: Node) -> int:
	var total: int = 0
	for child: Node in node.get_children():
		total += 1 + _count_nodes(child)
	return total


func _ensure_scene() -> void:
	if _scene_ready:
		return
	_sub_viewport = SubViewport.new()
	_sub_viewport.name = "DioramaViewport"
	_sub_viewport.own_world_3d = true
	_sub_viewport.transparent_bg = false
	_sub_viewport.gui_disable_input = true
	_sub_viewport.handle_input_locally = false
	_sub_viewport.msaa_3d = Viewport.MSAA_2X
	_sub_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_sub_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	add_child(_sub_viewport)
	_environment = WorldEnvironment.new()
	_environment.name = "DioramaEnvironment"
	_environment.environment = _make_environment()
	_sub_viewport.add_child(_environment)
	_sun = DirectionalLight3D.new()
	_sun.name = "GoldenSun"
	_sun.rotation_degrees = Vector3(-46.0, -36.0, 0.0)
	_sun.light_color = Color(1.0, 0.8, 0.56, 1.0)
	_sun.light_energy = 1.12
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 60.0
	_sun.shadow_bias = 0.06
	_sun.shadow_normal_bias = 1.4
	_sub_viewport.add_child(_sun)
	_fill_light = DirectionalLight3D.new()
	_fill_light.name = "CoolFill"
	_fill_light.rotation_degrees = Vector3(-28.0, 142.0, 0.0)
	_fill_light.light_color = Color(0.55, 0.68, 0.96, 1.0)
	_fill_light.light_energy = 0.24
	_fill_light.shadow_enabled = false
	_sub_viewport.add_child(_fill_light)
	_camera = Camera3D.new()
	_camera.name = "DioramaCamera"
	_camera.fov = CAMERA_FOV
	_camera.near = 0.1
	_camera.far = 160.0
	_camera.current = true
	_sub_viewport.add_child(_camera)
	_diorama_root = Node3D.new()
	_diorama_root.name = "Diorama"
	_sub_viewport.add_child(_diorama_root)
	_scene_ready = true
	_update_camera()


func _make_environment() -> Environment:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.06, 0.1, 0.19, 1.0)
	sky_material.sky_horizon_color = Color(0.58, 0.36, 0.23, 1.0)
	sky_material.sky_curve = 0.12
	sky_material.ground_bottom_color = Color(0.07, 0.08, 0.11, 1.0)
	sky_material.ground_horizon_color = Color(0.5, 0.34, 0.27, 1.0)
	sky_material.sun_angle_max = 18.0
	sky_material.sun_curve = 0.1
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_sky_contribution = 0.35
	environment.ambient_light_energy = 0.5
	environment.ambient_light_color = Color(0.86, 0.74, 0.64, 1.0)
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.tonemap_exposure = 1.0
	return environment


func _refresh_animation() -> void:
	var should_animate: bool = _ambient_motion and not _reduced_motion
	if should_animate != _animating:
		_animating = should_animate
		set_process(_animating)
		if not _animating:
			_orbit_phase = 0.0
			_yaw_degrees = CAMERA_YAW_DEG
			if _camera != null and _scene_ready:
				_update_camera()
	if _sub_viewport != null:
		_sub_viewport.render_target_update_mode = (
			SubViewport.UPDATE_ALWAYS if _animating and is_visible_in_tree()
			else SubViewport.UPDATE_ONCE
		)


func _update_camera() -> void:
	if _camera == null:
		return
	var extent: float = MapPreview3DModel.HALF_EXTENT
	if _has_spec and _spec.has("half_extent"):
		extent = float(_spec.get("half_extent", MapPreview3DModel.HALF_EXTENT))
	var aspect: float = 1.6
	if size.x > 1.0 and size.y > 1.0:
		aspect = maxf(size.x / size.y, 0.55)
	var distance: float = extent * CAMERA_DISTANCE_FACTOR
	distance *= maxf(1.0, 1.55 / aspect)
	distance *= clampf(1.0 - (aspect - 1.7) * 0.04, 0.92, 1.0)
	var yaw: float = deg_to_rad(_yaw_degrees)
	var elevation: float = deg_to_rad(CAMERA_ELEVATION_DEG)
	var offset := Vector3(
		sin(yaw) * cos(elevation), sin(elevation), cos(yaw) * cos(elevation)
	) * distance
	_camera.look_at_from_position(CAMERA_TARGET + offset, CAMERA_TARGET, Vector3.UP)


func _clear_diorama() -> void:
	if _diorama_root == null or not is_instance_valid(_diorama_root):
		return
	for child: Node in _diorama_root.get_children():
		_diorama_root.remove_child(child)
		child.queue_free()


func _rebuild_now() -> void:
	if not _scene_ready or _diorama_root == null:
		return
	var started_ms: int = Time.get_ticks_usec()
	_clear_diorama()
	_build_board(_diorama_root, _spec)
	if bool(_spec.get("mystery", false)):
		_build_mystery(_diorama_root, _spec)
	else:
		_build_ground(_diorama_root, _spec)
		_build_water_features(_diorama_root, _spec)
		_build_relief(_diorama_root, _spec)
		_build_trees(_diorama_root, _spec)
		_build_starts(_diorama_root, _spec)
		_build_sites(_diorama_root, _spec)
	_built_spec_key = str(_spec.hash())
	_rebuild_count += 1
	_last_build_ms = float(Time.get_ticks_usec() - started_ms) / 1000.0
	_update_camera()
	if _sub_viewport != null:
		_sub_viewport.render_target_update_mode = (
			SubViewport.UPDATE_ALWAYS if _animating else SubViewport.UPDATE_ONCE
		)


## Mystery diorama for Unknown/Random: dark fog board with a glowing 3D "?"
## built from low-poly slabs; unknown uses violet light, random amber.
func _build_mystery(root: Node3D, spec: Dictionary) -> void:
	var style: StringName = spec.get("mystery_style", &"unknown") as StringName
	var accent: Color = Color(0.72, 0.58, 0.98, 1.0) if style == &"unknown" else Color(0.98, 0.75, 0.32, 1.0)
	var dark: Color = Color(0.09, 0.075, 0.15, 1.0) if style == &"unknown" else Color(0.15, 0.1, 0.055, 1.0)
	var group := Node3D.new()
	group.name = "Mystery"
	root.add_child(group)
	_add_box(
		group, "FogSlab", Vector3(15.5, 0.16, 15.5), Vector3(0.0, -0.68, 0.0),
		_material(dark, 0.86, 0.02), 0.0, false
	)
	var mark_material: Material = _material(accent, 0.34, 0.35)
	var glow_material: Material = _material(accent.lightened(0.3), 0.28, 0.15)
	var arc_center_y: float = 1.55
	var arc_radius: float = 0.82
	var arc_steps: Array[float] = [-2.35, -1.95, -1.55, -1.15, -0.75, -0.3, 0.12]
	for index: int in range(arc_steps.size()):
		var angle: float = arc_steps[index]
		var px: float = cos(angle) * arc_radius
		var py: float = arc_center_y + sin(angle) * arc_radius
		var tangent_deg: float = rad_to_deg(angle) + 90.0
		_add_mystery_slab(group, "Arc_%d" % index, Vector3(0.42, 0.26, 0.42), Vector3(px, py, 0.0), tangent_deg, mark_material)
	_add_mystery_slab(group, "Stem", Vector3(0.46, 1.0, 0.44), Vector3(0.18, 0.62, 0.0), 0.0, mark_material)
	_add_cylinder(group, "Dot", 0.28, 0.28, 0.38, Vector3(0.18, -0.22, 0.0), glow_material, 12)
	for index: int in range(8):
		var angle: float = TAU * float(index) / 8.0 + 0.25
		var ember: Vector3 = Vector3(cos(angle) * 4.4, -0.42, sin(angle) * 4.4)
		_add_cylinder(group, "Ember_%d" % index, 0.34, 0.46, 0.14, ember, glow_material, 8, 0.0, false)


func _add_mystery_slab(
	parent: Node3D, node_name: String, size: Vector3, pos: Vector3, rot_z_deg: float, material: Material
) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = _unit_mesh(&"box")
	instance.material_override = material
	instance.position = pos
	instance.scale = size
	instance.rotation_degrees = Vector3(0.0, 0.0, rot_z_deg)
	parent.add_child(instance)
	return instance


# --- Primitive helpers --------------------------------------------------------

func _add_instance(
	parent: Node3D, mesh: Mesh, pos: Vector3, scale: Vector3, material: Material,
	node_name: String, rot_y_deg: float = 0.0, cast_shadow: bool = true
) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = pos
	instance.scale = scale
	instance.rotation_degrees = Vector3(0.0, rot_y_deg, 0.0)
	if not cast_shadow:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


func _add_box(
	parent: Node3D, node_name: String, size: Vector3, pos: Vector3, material: Material,
	rot_y_deg: float = 0.0, cast_shadow: bool = true
) -> MeshInstance3D:
	return _add_instance(
		parent, _unit_mesh(&"box"), pos, size, material, node_name, rot_y_deg, cast_shadow
	)


func _add_cylinder(
	parent: Node3D, node_name: String, top_radius: float, bottom_radius: float,
	height: float, pos: Vector3, material: Material, segments: int = 12,
	rot_y_deg: float = 0.0, cast_shadow: bool = true
) -> MeshInstance3D:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = maxi(segments, 3)
	mesh.rings = 0
	return _add_instance(parent, mesh, pos, Vector3.ONE, material, node_name, rot_y_deg, cast_shadow)


func _unit_mesh(kind: StringName, segments: int = 12) -> Mesh:
	var key: String = "%s_%d" % [String(kind), segments]
	if _meshes.has(key):
		return _meshes[key] as Mesh
	var mesh: Mesh = null
	match kind:
		&"box":
			mesh = BoxMesh.new()
			(mesh as BoxMesh).size = Vector3.ONE
		&"cyl":
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = 1.0
			cylinder.bottom_radius = 1.0
			cylinder.height = 1.0
			cylinder.radial_segments = segments
			cylinder.rings = 0
			mesh = cylinder
		&"cone":
			var cone := CylinderMesh.new()
			cone.top_radius = 0.03
			cone.bottom_radius = 1.0
			cone.height = 1.0
			cone.radial_segments = segments
			cone.rings = 0
			mesh = cone
		&"sphere":
			var sphere := SphereMesh.new()
			sphere.radius = 0.5
			sphere.height = 1.0
			sphere.radial_segments = segments
			sphere.rings = maxi(segments / 2, 3)
			mesh = sphere
		_:
			mesh = BoxMesh.new()
	_meshes[key] = mesh
	return mesh


func _material(
	color: Color, roughness: float = 0.95, metallic: float = 0.0,
	unshaded: bool = false, emission: float = 0.0
) -> StandardMaterial3D:
	var key: String = "%s|%.2f|%.2f|%s|%.2f" % [color.to_html(true), roughness, metallic, str(unshaded), emission]
	if _materials.has(key):
		return _materials[key] as StandardMaterial3D
	var material := StandardMaterial3D.new()
	material.resource_name = "preview3d_%s" % key
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	material.metallic_specular = 0.35
	if unshaded:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if emission > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = emission
	_materials[key] = material
	return material


# --- Board / ground / water ---------------------------------------------------

func _build_board(root: Node3D, spec: Dictionary) -> void:
	var board_half: float = float(spec.get("board_half_extent", MapPreview3DModel.BOARD_HALF_EXTENT))
	var board := Node3D.new()
	board.name = "Board"
	root.add_child(board)
	var wood: Color = Color(0.085, 0.1, 0.13, 1.0)
	var brass: Color = Color(0.66, 0.5, 0.26, 1.0)
	_add_box(
		board, "PlinthBase", Vector3(board_half * 2.06, 0.38, board_half * 2.06),
		Vector3(0.0, -1.04, 0.0), _material(wood, 0.78, 0.05)
	)
	_add_box(
		board, "PlinthRim", Vector3(board_half * 2.16, 0.075, board_half * 2.16),
		Vector3(0.0, BOARD_TOP_Y - 0.07, 0.0), _material(brass, 0.42, 0.45)
	)
	_add_box(
		board, "PlinthFoot", Vector3(board_half * 1.76, 0.16, board_half * 1.76),
		Vector3(0.0, -1.3, 0.0), _material(wood.darkened(0.25), 0.85, 0.02)
	)
	var has_ocean: bool = bool(spec.get("has_ocean", false))
	if has_ocean:
		var water_color: Color = spec.get("water_color", Color(0.13, 0.3, 0.45)) as Color
		var water_half: float = float(spec.get("half_extent", MapPreview3DModel.HALF_EXTENT)) * 1.035
		var water_top: float = float(spec.get("water_level", MapPreview3DModel.WATER_LEVEL))
		_add_box(
			board, "OceanSlab", Vector3(water_half * 2.0, 0.56, water_half * 2.0),
			Vector3(0.0, water_top - 0.28, 0.0),
			_material(water_color.darkened(0.08), 0.24, 0.18)
		)
		_add_box(
			board, "OceanTop", Vector3(water_half * 1.96, 0.04, water_half * 1.96),
			Vector3(0.0, water_top - 0.015, 0.0),
			_material(water_color.lightened(0.06), 0.16, 0.22)
		)


func _build_ground(root: Node3D, spec: Dictionary) -> void:
	var ground := Node3D.new()
	ground.name = "Ground"
	root.add_child(ground)
	var land_color: Color = spec.get("land_color", Color(0.36, 0.47, 0.29)) as Color
	var sand: Color = land_color.lerp(Color(0.83, 0.73, 0.5), 0.58).lightened(0.12)
	var has_ocean: bool = bool(spec.get("has_ocean", false))
	var side_material: Material = _material(land_color.darkened(0.28), 0.98)
	var top_material: Material = _material(land_color.lightened(0.02), 0.96)
	var shore_material: Material = _material(sand, 0.92)
	var land_list: Array = spec.get("land", []) as Array
	for index: int in range(land_list.size()):
		var shape: Dictionary = land_list[index] as Dictionary
		var center: Vector2 = shape["center"] as Vector2
		var radius: float = float(shape["radius"])
		var shore_top: float = SHORE_TOP_OCEAN if has_ocean else SHORE_TOP_LAND
		var shore_height: float = 0.34
		_add_cylinder(
			ground, "Shore_%d" % index, radius + 0.16, radius + 0.26, shore_height,
			Vector3(center.x, shore_top - shore_height * 0.5, center.y), shore_material, 14
		)
		var body_top: float = LAND_TOP_Y - 0.06
		var body_bottom: float = minf(shore_top - shore_height, BOARD_TOP_Y - 0.02)
		var body_height: float = maxf(body_top - body_bottom, 0.4)
		_add_cylinder(
			ground, "LandBody_%d" % index, radius, radius * 1.02, body_height,
			Vector3(center.x, body_top - body_height * 0.5, center.y), side_material, 14
		)
		_add_cylinder(
			ground, "LandTop_%d" % index, radius * 0.985, radius, 0.07,
			Vector3(center.x, LAND_TOP_Y - 0.035, center.y), top_material, 14
		)
	var patches: Array = spec.get("patches", []) as Array
	for index: int in range(patches.size()):
		var patch: Dictionary = patches[index] as Dictionary
		var patch_center: Vector2 = patch["center"] as Vector2
		var shade: float = float(patch.get("shade", 0.0))
		var tone: Color = land_color.lightened(shade) if shade >= 0.0 else land_color.darkened(-shade)
		_add_cylinder(
			ground, "Patch_%d" % index, float(patch["radius"]), float(patch["radius"]), 0.026,
			Vector3(patch_center.x, LAND_TOP_Y + 0.008, patch_center.y),
			_material(tone, 1.0), 10, 0.0, false
		)
	if not has_ocean:
		var lakes: Array = spec.get("water", []) as Array
		for index: int in range(lakes.size()):
			_add_water_disc(ground, "Lake_%d" % index, lakes[index] as Dictionary, spec, 0.035)


func _add_water_disc(
	parent: Node3D, node_name: String, shape: Dictionary, spec: Dictionary, y_offset: float
) -> void:
	var water_color: Color = spec.get("water_color", Color(0.13, 0.3, 0.45)) as Color
	var center: Vector2 = shape["center"] as Vector2
	var radius: float = float(shape["radius"])
	_add_cylinder(
		parent, node_name, radius, radius * 1.04, 0.03,
		Vector3(center.x, LAND_TOP_Y + y_offset, center.y),
		_material(water_color.darkened(0.12), 0.16, 0.2), 16, 0.0, false
	)
	_add_cylinder(
		parent, node_name + "Shallow", radius * 0.72, radius * 0.74, 0.018,
		Vector3(center.x - radius * 0.05, LAND_TOP_Y + y_offset + 0.022, center.y - radius * 0.05),
		_material(water_color.lightened(0.22), 0.14, 0.2), 14, 0.0, false
	)


func _build_water_features(root: Node3D, spec: Dictionary) -> void:
	var features := Node3D.new()
	features.name = "WaterFeatures"
	root.add_child(features)
	for index: int in range((spec.get("ponds", []) as Array).size()):
		_add_water_disc(features, "Pond_%d" % index, (spec["ponds"] as Array)[index] as Dictionary, spec, 0.04)
	var water_color: Color = spec.get("water_color", Color(0.13, 0.3, 0.45)) as Color
	var river_material: Material = _material(water_color.lightened(0.12), 0.14, 0.15)
	var glint_material: Material = _material(water_color.lightened(0.48), 0.1, 0.1)
	for river_index: int in range((spec.get("rivers", []) as Array).size()):
		var points: PackedVector2Array = (spec["rivers"] as Array)[river_index] as PackedVector2Array
		for segment: int in range(points.size() - 1):
			_add_strip(
				features, "River_%d_%d" % [river_index, segment], points[segment], points[segment + 1],
				RIVER_WIDTH, LAND_TOP_Y + 0.05, river_material, 0.0
			)
			_add_strip(
				features, "RiverGlint_%d_%d" % [river_index, segment], points[segment], points[segment + 1],
				RIVER_WIDTH * 0.3, LAND_TOP_Y + 0.075, glint_material, 0.0
			)
	var path_material: Material = _material(Color(0.86, 0.76, 0.52, 1.0), 0.98)
	for path_index: int in range((spec.get("paths", []) as Array).size()):
		var path: PackedVector2Array = (spec["paths"] as Array)[path_index] as PackedVector2Array
		for segment: int in range(path.size() - 1):
			_add_strip(
				features, "Path_%d_%d" % [path_index, segment], path[segment], path[segment + 1],
				PATH_WIDTH, LAND_TOP_Y + 0.035, path_material, 0.0, false
			)


func _add_strip(
	parent: Node3D, node_name: String, from: Vector2, to: Vector2, width: float,
	y: float, material: Material, lift: float = 0.0, cast_shadow: bool = true
) -> MeshInstance3D:
	var delta: Vector2 = to - from
	var length: float = delta.length()
	if length < 0.001:
		return null
	var mid: Vector2 = (from + to) * 0.5
	var rot_y: float = rad_to_deg(atan2(delta.x, delta.y))
	var box := BoxMesh.new()
	box.size = Vector3(width, 0.04 + lift, length + width * 0.35)
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = box
	instance.material_override = material
	instance.position = Vector3(mid.x, y, mid.y)
	instance.rotation_degrees = Vector3(0.0, rot_y, 0.0)
	if not cast_shadow:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


func _build_relief(root: Node3D, spec: Dictionary) -> void:
	var relief := Node3D.new()
	relief.name = "Relief"
	root.add_child(relief)
	var land_color: Color = spec.get("land_color", Color(0.36, 0.47, 0.29)) as Color
	var hill_material: Material = _material(land_color.lightened(0.16).lerp(Color(0.72, 0.7, 0.42), 0.25), 0.97)
	for index: int in range((spec.get("hills", []) as Array).size()):
		var hill: Dictionary = (spec["hills"] as Array)[index] as Dictionary
		var center: Vector2 = hill["center"] as Vector2
		var radius: float = float(hill["radius"])
		var height: float = float(hill["height"])
		_add_instance(
			relief, _unit_mesh(&"sphere", 9), Vector3(center.x, LAND_TOP_Y + height * 0.05, center.y),
			Vector3(radius * 2.3, height * 1.3, radius * 2.3), hill_material, "Hill_%d" % index
		)
	var rock_color: Color = Color(0.47, 0.51, 0.57, 1.0).lerp(land_color, 0.14)
	var rock_material: Material = _material(rock_color, 0.88)
	var rock_light: Material = _material(rock_color.lightened(0.18), 0.86)
	var snow_material: Material = _material(Color(0.94, 0.96, 0.98, 1.0), 0.78)
	for index: int in range((spec.get("mountains", []) as Array).size()):
		var mountain: Dictionary = (spec["mountains"] as Array)[index] as Dictionary
		var center: Vector2 = mountain["center"] as Vector2
		var radius: float = float(mountain["radius"])
		var height: float = float(mountain["height"])
		var base_y: float = LAND_TOP_Y - 0.04
		var peak_y: float = base_y + height * 0.52
		_add_instance(
			relief, _unit_mesh(&"cone", 6), Vector3(center.x, peak_y, center.y),
			Vector3(radius, height, radius), rock_material, "Mountain_%d" % index
		)
		if bool(mountain.get("has_snow", false)):
			var cap_height: float = height * 0.36
			_add_instance(
				relief, _unit_mesh(&"cone", 6),
				Vector3(center.x, base_y + height * 0.67 + cap_height * 0.5, center.y),
				Vector3(radius * 0.38, cap_height, radius * 0.38), snow_material,
				"MountainSnow_%d" % index
			)
		else:
			var tip_height: float = height * 0.26
			_add_instance(
				relief, _unit_mesh(&"cone", 6),
				Vector3(center.x, base_y + height * 0.78 + tip_height * 0.5, center.y),
				Vector3(radius * 0.26, tip_height, radius * 0.26), rock_light,
				"MountainTip_%d" % index
			)


func _tree_tones(spec: Dictionary) -> Array[Color]:
	var biome: StringName = spec.get("biome", &"temperate") as StringName
	if BIOME_DRY.has(biome):
		return TONE_DRY
	if BIOME_COLD.has(biome):
		return TONE_COLD
	return TONE_GREEN


func _build_trees(root: Node3D, spec: Dictionary) -> void:
	var trees: Array = spec.get("trees", []) as Array
	if trees.is_empty():
		return
	var tones: Array[Color] = _tree_tones(spec)
	var grouped: Array = [[], [], []]
	for entry: Variant in trees:
		var tree: Dictionary = entry as Dictionary
		var tone: int = clampi(int(tree.get("tone", 0)), 0, 2)
		(grouped[tone] as Array).append(tree)
	var group := Node3D.new()
	group.name = "Trees"
	root.add_child(group)
	var foliage_mesh: Mesh = _unit_mesh(&"cone", 5)
	for tone: int in range(3):
		var list: Array = grouped[tone] as Array
		if list.is_empty():
			continue
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = foliage_mesh
		multimesh.instance_count = list.size()
		for index: int in range(list.size()):
			var tree: Dictionary = list[index] as Dictionary
			var point: Vector2 = tree["position"] as Vector2
			var height: float = float(tree["height"])
			var radius: float = float(tree["radius"])
			var basis := Basis().scaled(Vector3(radius, height, radius))
			multimesh.set_instance_transform(
				index, Transform3D(basis, Vector3(point.x, LAND_TOP_Y + 0.1 + height * 0.5, point.y))
			)
		var foliage := MultiMeshInstance3D.new()
		foliage.name = "CanopyTone_%d" % tone
		foliage.multimesh = multimesh
		foliage.material_override = _material(tones[tone], 0.94)
		group.add_child(foliage)
	var trunks := MultiMesh.new()
	trunks.transform_format = MultiMesh.TRANSFORM_3D
	trunks.mesh = _unit_mesh(&"cyl", 5)
	trunks.instance_count = trees.size()
	for index: int in range(trees.size()):
		var tree: Dictionary = trees[index] as Dictionary
		var point: Vector2 = tree["position"] as Vector2
		var radius: float = float(tree["radius"])
		var trunk_height: float = 0.32
		var basis := Basis().scaled(Vector3(radius * 0.17, trunk_height, radius * 0.17))
		trunks.set_instance_transform(
			index, Transform3D(basis, Vector3(point.x, LAND_TOP_Y + trunk_height * 0.5, point.y))
		)
	var trunk_instance := MultiMeshInstance3D.new()
	trunk_instance.name = "Trunks"
	trunk_instance.multimesh = trunks
	trunk_instance.material_override = _material(Color(0.28, 0.19, 0.12, 1.0), 0.95)
	trunk_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.add_child(trunk_instance)


func _build_starts(root: Node3D, spec: Dictionary) -> void:
	var starts: Array = spec.get("starts", []) as Array
	if starts.is_empty():
		return
	var group := Node3D.new()
	group.name = "Starts"
	root.add_child(group)
	var pad_material: Material = _material(Color(0.82, 0.77, 0.65, 1.0), 0.94)
	var canvas_material: Material = _material(Color(0.9, 0.84, 0.68, 1.0), 0.9)
	var pole_material: Material = _material(Color(0.3, 0.2, 0.13, 1.0), 0.9)
	for index: int in range(starts.size()):
		var start: Dictionary = starts[index] as Dictionary
		var point: Vector2 = start["position"] as Vector2
		var color: Color = start["color"] as Color
		var team_material: Material = _material(color, 0.72, 0.0, false, 0.18)
		var camp := Node3D.new()
		camp.name = "Start_%d" % index
		camp.position = Vector3(point.x, LAND_TOP_Y, point.y)
		camp.rotation_degrees = Vector3(0.0, CAMERA_YAW_DEG + 180.0, 0.0)
		group.add_child(camp)
		_add_cylinder(camp, "Pad", 0.66, 0.72, 0.1, Vector3(0.0, 0.05, 0.0), pad_material, 10)
		_add_cylinder(
			camp, "TentBody", 0.17, 0.34, 0.34, Vector3(-0.12, 0.27, 0.0), canvas_material, 8
		)
		_add_instance(
			camp, _unit_mesh(&"cone", 8), Vector3(-0.12, 0.64, 0.0),
			Vector3(0.43, 0.4, 0.43), team_material, "TentRoof"
		)
		_add_cylinder(
			camp, "BannerPole", 0.03, 0.04, 1.4, Vector3(0.32, 0.8, 0.1), pole_material, 5
		)
		_add_box(
			camp, "BannerFlag", Vector3(0.46, 0.3, 0.045), Vector3(0.56, 1.25, 0.1), team_material
		)
		_add_box(
			camp, "BannerStripe", Vector3(0.46, 0.07, 0.06), Vector3(0.56, 1.38, 0.1),
			_material(Color(0.98, 0.92, 0.76, 1.0), 0.8), 0.0, false
		)


func _build_sites(root: Node3D, spec: Dictionary) -> void:
	var sites: Array = spec.get("sites", []) as Array
	if sites.is_empty():
		return
	var group := Node3D.new()
	group.name = "Sites"
	root.add_child(group)
	var ring_color: Color = (spec.get("accent", TerritorySiteModelFactory.NEUTRAL_COLOR) as Color).lerp(
		TerritorySiteModelFactory.NEUTRAL_GLOW, 0.45
	)
	for index: int in range(sites.size()):
		var site: Dictionary = sites[index] as Dictionary
		var point: Vector2 = site["position"] as Vector2
		var ring_radius: float = float(site.get("ring_radius", 2.0))
		var landmark_scale: float = float(site.get("landmark_scale", 0.58))
		var site_root := Node3D.new()
		site_root.name = "Site_%d" % index
		site_root.position = Vector3(point.x, LAND_TOP_Y, point.y)
		group.add_child(site_root)
		var landmark: Node3D = TerritorySiteModelFactory.build_landmark()
		landmark.name = "Landmark"
		landmark.scale = Vector3.ONE * landmark_scale
		landmark.rotation_degrees = Vector3(0.0, float((index * 37) % 24 - 12), 0.0)
		TerritorySiteModelFactory.apply_team_tint(
			landmark, TerritorySiteModelFactory.NEUTRAL_COLOR, TerritorySiteModelFactory.NEUTRAL_GLOW
		)
		site_root.add_child(landmark)
		var ring: MeshInstance3D = TerritorySiteModelFactory.build_capture_ring(ring_radius)
		ring.name = "CaptureRing"
		ring.position = Vector3(0.0, SITE_RING_HEIGHT, 0.0)
		TerritorySiteModelFactory.set_ring_color(ring, ring_color, 0.95)
		site_root.add_child(ring)


