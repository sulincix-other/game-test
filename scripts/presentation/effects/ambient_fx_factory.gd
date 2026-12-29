class_name AmbientFxFactory
extends RefCounted
## Shared, cached builders for the procedural ambient emitters owned by
## [MatchAmbientFxController]: stylized low-poly chimney smoke and small
## ground-coloured worker dust puffs.
##
## Primary implementation is [GPUParticles3D] with a [ParticleProcessMaterial]
## and a shared low-poly [SphereMesh] draw pass (works on the desktop
## Compatibility renderer). On WebGL/WebGL2, where transform-feedback GPU
## particles are unavailable, the same profiles are emitted by an equivalent
## [CPUParticles3D] so there are no pipeline errors and no missing effects.
## Every emitter uses a fixed seed derived from its entity id (deterministic).
## Presentation-only: nothing here touches gameplay state or physics.

enum DustKind { WOOD, STONE, BUILD }

const FALLBACK_CPU_IDS: StringName = &"web"

const SMOKE_AMOUNT: int = 9
const SMOKE_LIFETIME: float = 3.6
const SMOKE_PREPROCESS: float = 3.3
const SMOKE_FIXED_FPS: int = 24
const SMOKE_RANDOMNESS: float = 0.4
const SMOKE_DIRECTION: Vector3 = Vector3(0.14, 1.0, -0.04)
const SMOKE_SPREAD: float = 11.0
const SMOKE_VELOCITY_MIN: float = 0.52
const SMOKE_VELOCITY_MAX: float = 0.78
const SMOKE_GRAVITY: Vector3 = Vector3(0.18, 0.14, -0.06)
const SMOKE_DAMPING_MIN: float = 0.16
const SMOKE_DAMPING_MAX: float = 0.26
const SMOKE_SCALE_MIN: float = 0.42
const SMOKE_SCALE_MAX: float = 0.62
const SMOKE_EMISSION_RADIUS: float = 0.08
const SMOKE_MESH_RADIUS: float = 0.34
const SMOKE_MESH_SEGMENTS: int = 6
const SMOKE_MESH_RINGS: int = 3
const SMOKE_VISIBILITY_AABB: AABB = AABB(Vector3(-3.0, -1.0, -3.0), Vector3(6.0, 9.0, 6.0))

const DUST_AMOUNT: int = 5
const DUST_LIFETIME: float = 0.85
const DUST_FIXED_FPS: int = 24
const DUST_RANDOMNESS: float = 0.25
const DUST_EXPLOSIVENESS: float = 0.92
const DUST_DIRECTION: Vector3 = Vector3(0.0, 1.0, 0.0)
const DUST_SPREAD: float = 72.0
const DUST_VELOCITY_MIN: float = 0.5
const DUST_VELOCITY_MAX: float = 1.15
const DUST_GRAVITY: Vector3 = Vector3(0.06, -0.45, 0.04)
const DUST_DAMPING_MIN: float = 0.5
const DUST_DAMPING_MAX: float = 0.9
const DUST_SCALE_MIN: float = 0.72
const DUST_SCALE_MAX: float = 1.08
const DUST_EMISSION_RADIUS: float = 0.05
const DUST_MESH_RADIUS: float = 0.2
const DUST_MESH_SEGMENTS: int = 5
const DUST_MESH_RINGS: int = 2
const DUST_VISIBILITY_AABB: AABB = AABB(Vector3(-1.2, -0.6, -1.2), Vector3(2.4, 2.2, 2.4))

const SMOKE_TINT: Color = Color(0.98, 0.97, 0.94, 1.0)
const DUST_COLOR_WOOD: Color = Color(0.80, 0.70, 0.51, 1.0)
const DUST_COLOR_STONE: Color = Color(0.78, 0.77, 0.72, 1.0)
const DUST_COLOR_BUILD: Color = Color(0.78, 0.72, 0.60, 1.0)

static var _smoke_mesh: SphereMesh = null
static var _dust_mesh: SphereMesh = null
static var _puff_material: StandardMaterial3D = null
static var _smoke_process_materials: Dictionary = {}
static var _dust_process_materials: Dictionary = {}
static var _smoke_gradient: Gradient = null
static var _smoke_ramp_texture: GradientTexture1D = null
static var _smoke_scale_curve: Curve = null
static var _smoke_scale_texture: CurveTexture = null
static var _dust_scale_curve: Curve = null
static var _dust_scale_texture: CurveTexture = null
static var _dust_gradients: Dictionary = {}
static var _dust_ramp_textures: Dictionary = {}


## True when GPUParticles3D should be used on this platform. Web builds
## (WebGL2) lack transform feedback, so they use the CPUParticles3D fallback.
static func should_use_gpu_particles(force_cpu_fallback: bool = false) -> bool:
	if force_cpu_fallback:
		return false
	if OS.has_feature(FALLBACK_CPU_IDS):
		return false
	return true


## Ground dust tint for a [constant DustKind] entry.
static func get_dust_tint(kind: int) -> Color:
	match kind:
		DustKind.WOOD:
			return DUST_COLOR_WOOD
		DustKind.STONE:
			return DUST_COLOR_STONE
		_:
			return DUST_COLOR_BUILD


## Creates a hidden chimney smoke emitter (GPU primary, CPU on WebGL).
static func create_smoke_emitter(use_gpu: bool) -> Node3D:
	if use_gpu:
		var gpu := GPUParticles3D.new()
		gpu.amount = SMOKE_AMOUNT
		gpu.lifetime = SMOKE_LIFETIME
		gpu.preprocess = SMOKE_PREPROCESS
		gpu.fixed_fps = SMOKE_FIXED_FPS
		gpu.explosiveness = 0.0
		gpu.randomness = SMOKE_RANDOMNESS
		gpu.local_coords = false
		gpu.one_shot = false
		gpu.use_fixed_seed = true
		gpu.seed = 1
		gpu.emitting = false
		gpu.visible = false
		gpu.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gpu.visibility_aabb = SMOKE_VISIBILITY_AABB
		gpu.draw_pass_1 = get_smoke_mesh()
		gpu.process_material = get_smoke_process_material(1.0)
		return gpu
	var cpu := CPUParticles3D.new()
	cpu.amount = SMOKE_AMOUNT
	cpu.lifetime = SMOKE_LIFETIME
	cpu.preprocess = SMOKE_PREPROCESS
	cpu.fixed_fps = SMOKE_FIXED_FPS
	cpu.explosiveness = 0.0
	cpu.randomness = SMOKE_RANDOMNESS
	cpu.local_coords = false
	cpu.one_shot = false
	cpu.use_fixed_seed = true
	cpu.seed = 1
	cpu.emitting = false
	cpu.visible = false
	cpu.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cpu.mesh = get_smoke_mesh()
	_apply_smoke_cpu_profile(cpu, 1.0)
	return cpu


## Applies the deterministic seed and plume size multiplier to a smoke
## emitter created by [method create_smoke_emitter].
static func apply_smoke_profile(node: Node3D, seed_value: int, scale: float) -> void:
	if node == null or not is_instance_valid(node):
		return
	var safe_scale: float = clampf(scale if is_finite(scale) else 1.0, 0.5, 1.6)
	var safe_seed: int = posmod(seed_value, 2147483647)
	node.set("use_fixed_seed", true)
	node.set("seed", safe_seed)
	var gpu: GPUParticles3D = node as GPUParticles3D
	if gpu != null:
		gpu.process_material = get_smoke_process_material(safe_scale)
		gpu.draw_pass_1 = get_smoke_mesh()
		return
	var cpu: CPUParticles3D = node as CPUParticles3D
	if cpu != null:
		cpu.mesh = get_smoke_mesh()
		_apply_smoke_cpu_profile(cpu, safe_scale)


## Creates a hidden one-shot worker dust emitter (GPU primary, CPU on WebGL).
static func create_dust_emitter(use_gpu: bool) -> Node3D:
	if use_gpu:
		var gpu := GPUParticles3D.new()
		gpu.amount = DUST_AMOUNT
		gpu.lifetime = DUST_LIFETIME
		gpu.preprocess = 0.0
		gpu.fixed_fps = DUST_FIXED_FPS
		gpu.explosiveness = DUST_EXPLOSIVENESS
		gpu.randomness = DUST_RANDOMNESS
		gpu.local_coords = false
		gpu.one_shot = true
		gpu.use_fixed_seed = true
		gpu.seed = 1
		gpu.emitting = false
		gpu.visible = false
		gpu.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gpu.visibility_aabb = DUST_VISIBILITY_AABB
		gpu.draw_pass_1 = get_dust_mesh()
		gpu.process_material = get_dust_process_material(DustKind.BUILD)
		return gpu
	var cpu := CPUParticles3D.new()
	cpu.amount = DUST_AMOUNT
	cpu.lifetime = DUST_LIFETIME
	cpu.preprocess = 0.0
	cpu.fixed_fps = DUST_FIXED_FPS
	cpu.explosiveness = DUST_EXPLOSIVENESS
	cpu.randomness = DUST_RANDOMNESS
	cpu.local_coords = false
	cpu.one_shot = true
	cpu.use_fixed_seed = true
	cpu.seed = 1
	cpu.emitting = false
	cpu.visible = false
	cpu.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cpu.mesh = get_dust_mesh()
	_apply_dust_cpu_profile(cpu, DustKind.BUILD)
	return cpu


## Fires one short dust burst from [param node] at world position [param pos].
static func trigger_dust(node: Node3D, kind: int, pos: Vector3, seed_value: int) -> void:
	if node == null or not is_instance_valid(node):
		return
	var safe_seed: int = posmod(seed_value, 2147483647)
	apply_dust_profile(node, kind)
	node.global_position = pos
	node.set("use_fixed_seed", true)
	node.set("seed", safe_seed)
	node.visible = true
	node.set("emitting", true)
	var gpu: GPUParticles3D = node as GPUParticles3D
	if gpu != null:
		gpu.restart()
		return
	var cpu: CPUParticles3D = node as CPUParticles3D
	if cpu != null:
		cpu.restart()


## Applies the dust tint/shape profile for [param kind] to an emitter.
static func apply_dust_profile(node: Node3D, kind: int) -> void:
	if node == null or not is_instance_valid(node):
		return
	var gpu: GPUParticles3D = node as GPUParticles3D
	if gpu != null:
		gpu.process_material = get_dust_process_material(kind)
		gpu.draw_pass_1 = get_dust_mesh()
		return
	var cpu: CPUParticles3D = node as CPUParticles3D
	if cpu != null:
		cpu.mesh = get_dust_mesh()
		_apply_dust_cpu_profile(cpu, kind)


## Stops an emitter immediately (pool release / detached world).
static func stop_emitter(node: Node3D) -> void:
	if node == null or not is_instance_valid(node):
		return
	node.set("emitting", false)
	node.visible = false


## Shared low-poly smoke sphere mesh (radius 0.34, 6x3 segments).
static func get_smoke_mesh() -> SphereMesh:
	if _smoke_mesh == null:
		_smoke_mesh = _make_puff_mesh(SMOKE_MESH_RADIUS, SMOKE_MESH_SEGMENTS, SMOKE_MESH_RINGS)
	return _smoke_mesh


## Shared low-poly dust sphere mesh (radius 0.20, 5x2 segments).
static func get_dust_mesh() -> SphereMesh:
	if _dust_mesh == null:
		_dust_mesh = _make_puff_mesh(DUST_MESH_RADIUS, DUST_MESH_SEGMENTS, DUST_MESH_RINGS)
	return _dust_mesh


## Shared unshaded, vertex-colour (per-particle ramp) low-poly puff material.
static func get_puff_material() -> StandardMaterial3D:
	if _puff_material == null:
		var mat := StandardMaterial3D.new()
		mat.resource_name = "ambient_fx_puff"
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.vertex_color_use_as_albedo = true
		mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.cull_mode = BaseMaterial3D.CULL_BACK
		_puff_material = mat
	return _puff_material


## Shared GPU process material for chimney smoke of a given size multiplier.
static func get_smoke_process_material(scale: float) -> ParticleProcessMaterial:
	var key: String = "%.2f" % snappedf(clampf(scale if is_finite(scale) else 1.0, 0.5, 1.6), 0.05)
	var cached: ParticleProcessMaterial = _smoke_process_materials.get(key) as ParticleProcessMaterial
	if cached != null:
		return cached
	var s: float = float(key)
	var pm := ParticleProcessMaterial.new()
	pm.resource_name = "chimney_smoke_process_%s" % key
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = SMOKE_EMISSION_RADIUS * s
	pm.direction = SMOKE_DIRECTION
	pm.spread = SMOKE_SPREAD
	pm.initial_velocity_min = SMOKE_VELOCITY_MIN
	pm.initial_velocity_max = SMOKE_VELOCITY_MAX
	pm.gravity = SMOKE_GRAVITY
	pm.damping_min = SMOKE_DAMPING_MIN
	pm.damping_max = SMOKE_DAMPING_MAX
	pm.scale_min = SMOKE_SCALE_MIN * s
	pm.scale_max = SMOKE_SCALE_MAX * s
	pm.scale_curve = get_smoke_scale_texture()
	pm.color = Color(1.0, 1.0, 1.0, 1.0)
	pm.color_ramp = get_smoke_ramp_texture()
	_smoke_process_materials[key] = pm
	return pm


## Shared GPU process material for one-shot worker dust of a given kind.
static func get_dust_process_material(kind: int) -> ParticleProcessMaterial:
	var resolved: int = clampi(kind, DustKind.WOOD, DustKind.BUILD)
	var cached: ParticleProcessMaterial = _dust_process_materials.get(resolved) as ParticleProcessMaterial
	if cached != null:
		return cached
	var pm := ParticleProcessMaterial.new()
	pm.resource_name = "worker_dust_process_%d" % resolved
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = DUST_EMISSION_RADIUS
	pm.direction = DUST_DIRECTION
	pm.spread = DUST_SPREAD
	pm.initial_velocity_min = DUST_VELOCITY_MIN
	pm.initial_velocity_max = DUST_VELOCITY_MAX
	pm.gravity = DUST_GRAVITY
	pm.damping_min = DUST_DAMPING_MIN
	pm.damping_max = DUST_DAMPING_MAX
	pm.scale_min = DUST_SCALE_MIN
	pm.scale_max = DUST_SCALE_MAX
	pm.scale_curve = get_dust_scale_texture()
	pm.color = Color(1.0, 1.0, 1.0, 1.0)
	pm.color_ramp = _get_dust_ramp_texture(resolved)
	_dust_process_materials[resolved] = pm
	return pm


static func _make_puff_mesh(radius: float, segments: int, rings: int) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = segments
	mesh.rings = rings
	mesh.material = get_puff_material()
	return mesh


static func _make_gradient(points: Array) -> Gradient:
	var gradient := Gradient.new()
	var first: Array = points[0] as Array
	var last: Array = points[points.size() - 1] as Array
	gradient.set_offset(0, float(first[0]))
	gradient.set_color(0, first[1] as Color)
	gradient.set_offset(1, float(last[0]))
	gradient.set_color(1, last[1] as Color)
	for i: int in range(1, points.size() - 1):
		var mid: Array = points[i] as Array
		gradient.add_point(float(mid[0]), mid[1] as Color)
	return gradient


static func _make_curve(points: Array) -> Curve:
	var curve := Curve.new()
	curve.min_value = 0.0
	curve.max_value = 2.0
	curve.clear_points()
	for raw: Variant in points:
		var point: Vector2 = raw as Vector2
		curve.add_point(point)
	return curve


static func get_smoke_ramp_texture() -> GradientTexture1D:
	if _smoke_ramp_texture == null:
		if _smoke_gradient == null:
			var clear: Color = Color(SMOKE_TINT.r, SMOKE_TINT.g, SMOKE_TINT.b, 0.0)
			var soft: Color = Color(SMOKE_TINT.r, SMOKE_TINT.g, SMOKE_TINT.b, 0.66)
			var mid: Color = Color(SMOKE_TINT.r, SMOKE_TINT.g, SMOKE_TINT.b, 0.48)
			_smoke_gradient = _make_gradient([
				[0.0, clear], [0.12, soft], [0.6, mid], [1.0, clear],
			])
		_smoke_ramp_texture = GradientTexture1D.new()
		_smoke_ramp_texture.width = 64
		_smoke_ramp_texture.gradient = _smoke_gradient
	return _smoke_ramp_texture


static func get_smoke_scale_texture() -> CurveTexture:
	if _smoke_scale_texture == null:
		if _smoke_scale_curve == null:
			_smoke_scale_curve = _make_curve([
				Vector2(0.0, 0.55), Vector2(0.28, 1.0), Vector2(1.0, 1.65),
			])
		_smoke_scale_texture = CurveTexture.new()
		_smoke_scale_texture.curve = _smoke_scale_curve
	return _smoke_scale_texture


static func get_dust_scale_texture() -> CurveTexture:
	if _dust_scale_texture == null:
		if _dust_scale_curve == null:
			_dust_scale_curve = _make_curve([
				Vector2(0.0, 0.72), Vector2(0.3, 1.08), Vector2(1.0, 1.75),
			])
		_dust_scale_texture = CurveTexture.new()
		_dust_scale_texture.curve = _dust_scale_curve
	return _dust_scale_texture


static func _get_dust_gradient(kind: int) -> Gradient:
	var resolved: int = clampi(kind, DustKind.WOOD, DustKind.BUILD)
	var cached: Gradient = _dust_gradients.get(resolved) as Gradient
	if cached != null:
		return cached
	var tint: Color = get_dust_tint(resolved)
	var clear: Color = Color(tint.r, tint.g, tint.b, 0.0)
	var peak: Color = Color(tint.r, tint.g, tint.b, 0.82)
	var mid: Color = Color(tint.r, tint.g, tint.b, 0.56)
	var gradient: Gradient = _make_gradient([
		[0.0, clear], [0.08, peak], [0.5, mid], [1.0, clear],
	])
	_dust_gradients[resolved] = gradient
	return gradient


static func _get_dust_ramp_texture(kind: int) -> GradientTexture1D:
	var resolved: int = clampi(kind, DustKind.WOOD, DustKind.BUILD)
	var cached: GradientTexture1D = _dust_ramp_textures.get(resolved) as GradientTexture1D
	if cached != null:
		return cached
	var texture := GradientTexture1D.new()
	texture.width = 48
	texture.gradient = _get_dust_gradient(resolved)
	_dust_ramp_textures[resolved] = texture
	return texture


static func _apply_smoke_cpu_profile(cpu: CPUParticles3D, scale: float) -> void:
	var s: float = clampf(scale if is_finite(scale) else 1.0, 0.5, 1.6)
	cpu.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	cpu.emission_sphere_radius = SMOKE_EMISSION_RADIUS * s
	cpu.direction = SMOKE_DIRECTION
	cpu.spread = SMOKE_SPREAD
	cpu.initial_velocity_min = SMOKE_VELOCITY_MIN
	cpu.initial_velocity_max = SMOKE_VELOCITY_MAX
	cpu.gravity = SMOKE_GRAVITY
	cpu.damping_min = SMOKE_DAMPING_MIN
	cpu.damping_max = SMOKE_DAMPING_MAX
	cpu.scale_amount_min = SMOKE_SCALE_MIN * s
	cpu.scale_amount_max = SMOKE_SCALE_MAX * s
	cpu.scale_amount_curve = _get_smoke_curve()
	cpu.color = Color(1.0, 1.0, 1.0, 1.0)
	cpu.color_ramp = _get_smoke_gradient()


static func _apply_dust_cpu_profile(cpu: CPUParticles3D, kind: int) -> void:
	var resolved: int = clampi(kind, DustKind.WOOD, DustKind.BUILD)
	cpu.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	cpu.emission_sphere_radius = DUST_EMISSION_RADIUS
	cpu.direction = DUST_DIRECTION
	cpu.spread = DUST_SPREAD
	cpu.initial_velocity_min = DUST_VELOCITY_MIN
	cpu.initial_velocity_max = DUST_VELOCITY_MAX
	cpu.gravity = DUST_GRAVITY
	cpu.damping_min = DUST_DAMPING_MIN
	cpu.damping_max = DUST_DAMPING_MAX
	cpu.scale_amount_min = DUST_SCALE_MIN
	cpu.scale_amount_max = DUST_SCALE_MAX
	cpu.scale_amount_curve = _get_dust_curve()
	cpu.color = Color(1.0, 1.0, 1.0, 1.0)
	cpu.color_ramp = _get_dust_gradient(resolved)


static func _get_smoke_gradient() -> Gradient:
	get_smoke_ramp_texture()
	return _smoke_gradient


static func _get_smoke_curve() -> Curve:
	get_smoke_scale_texture()
	return _smoke_scale_curve


static func _get_dust_curve() -> Curve:
	get_dust_scale_texture()
	return _dust_scale_curve
