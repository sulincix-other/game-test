class_name HeroViewSceneProfile
extends RefCounted
## Hero-mode scene presentation profile used by VisibilityCullingController.
##
## Applies a bounded-view depth fog and a painterly golden-hour sky to the
## active WorldEnvironment while hero mode is active, shortens the sun's shadow
## reach, then restores every captured value when returning to the RTS profile
## or leaving the tree. The sky horizon/lower hemisphere blends into the exact
## hero fog colour, so terrain beyond the fog end and map-edge gaps dissolve
## into mist instead of showing a hard horizon band.

const HERO_FOG_DEPTH_BEGIN: float = 24.0
const HERO_FOG_DEPTH_END: float = 46.0
const HERO_FOG_DEPTH_CURVE: float = 0.92
const HERO_FOG_COLOR: Color = Color(0.82, 0.63, 0.46, 1.0)
const HERO_AMBIENT_ENERGY: float = 0.34
const ENVIRONMENT_NAME: StringName = &"WorldEnvironment"

const HERO_SKY_SHADER: String = """
shader_type sky;

uniform vec3 zenith_color : source_color = vec3(0.07, 0.17, 0.38);
uniform vec3 upper_color : source_color = vec3(0.16, 0.36, 0.64);
uniform vec3 mid_color : source_color = vec3(0.36, 0.56, 0.78);
uniform vec3 horizon_color : source_color = vec3(0.95, 0.62, 0.34);
uniform vec3 glow_color : source_color = vec3(1.0, 0.45, 0.16);
uniform vec3 mist_color : source_color = vec3(0.82, 0.63, 0.46);
uniform vec3 sun_color : source_color = vec3(1.0, 0.86, 0.64);
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.82, 0.68);
uniform vec3 cloud_shade : source_color = vec3(0.38, 0.42, 0.64);
uniform float sky_energy : hint_range(0.5, 2.5) = 0.86;
uniform float mist_end : hint_range(0.02, 0.5) = 0.085;
uniform float cloud_amount : hint_range(0.0, 1.0) = 0.70;
uniform float cloud_scale = 1.7;
uniform float cloud_speed = 0.006;

float sky_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float sky_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = sky_hash(i);
	float b = sky_hash(i + vec2(1.0, 0.0));
	float c = sky_hash(i + vec2(0.0, 1.0));
	float d = sky_hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float sky_fbm(vec2 p) {
	float value = sky_noise(p) * 0.52;
	value += sky_noise(p * 2.03 + vec2(3.1, 7.4)) * 0.28;
	value += sky_noise(p * 4.11 + vec2(9.7, 1.3)) * 0.13;
	value += sky_noise(p * 8.23 + vec2(5.2, 6.1)) * 0.07;
	return value;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float h = clamp(dir.y, 0.0, 1.0);
	vec3 col = mix(horizon_color, mid_color, smoothstep(0.0, 0.22, h));
	col = mix(col, upper_color, smoothstep(0.16, 0.52, h));
	col = mix(col, zenith_color, smoothstep(0.45, 0.95, h));
	vec3 light_dir = LIGHT0_DIRECTION;
	vec3 sun_dir = length(light_dir) > 0.001
		? normalize(light_dir) : normalize(vec3(-0.42, 0.50, 0.32));
	float sdot = max(dot(dir, sun_dir), 0.0);
	vec2 flat_dir = normalize(vec2(dir.x, dir.z) + vec2(0.0001));
	vec2 flat_sun = normalize(vec2(sun_dir.x, sun_dir.z) + vec2(0.0001));
	float toward_sun = pow(clamp(dot(flat_dir, flat_sun), 0.0, 1.0), 2.0);
	float low_band = exp(-h * 9.0);
	col = mix(col, glow_color, clamp(low_band * toward_sun * 0.52, 0.0, 1.0));
	float above = smoothstep(-0.04, 0.06, dir.y);
	col += glow_color * (pow(sdot, 8.0) * 0.14 + pow(sdot, 42.0) * 0.28) * above;
	col += sun_color * pow(sdot, 220.0) * 0.42 * above;
	col += sun_color * smoothstep(0.9993, 0.99975, sdot) * 0.62 * above;
	if (dir.y > 0.0) {
		vec2 uv = dir.xz / (dir.y + 0.22) * cloud_scale;
		uv += vec2(TIME * cloud_speed, TIME * cloud_speed * 0.35);
		float n = sky_fbm(uv + vec2(4.3, 1.7));
		float n2 = sky_fbm(uv * 1.9 + vec2(-2.1, 5.4) + vec2(TIME * cloud_speed * 0.4, 0.0));
		float shape = smoothstep(0.50, 0.78, n * 0.72 + n2 * 0.28);
		float horizon_fade = smoothstep(0.015, 0.16, dir.y) * (1.0 - smoothstep(0.55, 0.95, dir.y) * 0.35);
		float coverage = shape * horizon_fade * cloud_amount;
		vec3 cloud_col = mix(cloud_shade, cloud_lit, clamp(0.45 + 0.55 * pow(sdot, 3.0), 0.0, 1.0));
		cloud_col = mix(cloud_col, glow_color, low_band * 0.32);
		col = mix(col, cloud_col, coverage);
		float wisp = smoothstep(0.55, 0.85, sky_fbm(uv * vec2(1.1, 2.8) + vec2(7.0, -TIME * cloud_speed * 0.7)));
		wisp *= 0.20 * horizon_fade * cloud_amount;
		col = mix(col, cloud_lit, wisp);
	}
	float mist = 1.0 - smoothstep(0.0, mist_end, dir.y);
	float below = 1.0 - smoothstep(-0.02, 0.0, dir.y);
	mist = max(mist, below);
	col = mix(col, mist_color, clamp(mist, 0.0, 1.0));
	COLOR = col * sky_energy;
}
"""

var _environment: Environment = null
var _hero_env_backup: Dictionary = {}
var _sun: DirectionalLight3D = null
var _sun_original_shadow_distance: float = -1.0
var _hero_sky: Sky = null
var _edge_void: Node3D = null
var _edge_void_original_visible: bool = true
var _edge_void_active: bool = false


## Applies or restores the hero scene profile for [param map].
func apply(map: Node3D, active: bool, shadow_max_distance: float) -> void:
	_apply_environment(map, active)
	_apply_map_edge_void(map, active)
	var sun: DirectionalLight3D = _resolve_sun_light(map)
	if sun == null:
		return
	if active:
		if _sun_original_shadow_distance < 0.0:
			_sun_original_shadow_distance = sun.directional_shadow_max_distance
		sun.directional_shadow_max_distance = minf(_sun_original_shadow_distance, shadow_max_distance)
	elif _sun_original_shadow_distance >= 0.0:
		sun.directional_shadow_max_distance = _sun_original_shadow_distance


## Drops the cached environment reference (call from controller _exit_tree).
func clear_cache() -> void:
	_environment = null
	_hero_sky = null
	_edge_void = null
	_edge_void_active = false


func _resolve_environment(map: Node3D) -> Environment:
	if _environment != null and is_instance_valid(_environment):
		return _environment
	_environment = null
	if map == null or not is_instance_valid(map):
		return null
	var parent: Node = map.get_parent()
	var candidate: Node = parent.get_node_or_null(NodePath(String(ENVIRONMENT_NAME))) if parent != null else null
	if candidate == null:
		candidate = map.get_node_or_null(NodePath(String(ENVIRONMENT_NAME)))
	if candidate == null and parent != null:
		candidate = parent.find_child(String(ENVIRONMENT_NAME), true, false)
	if candidate is WorldEnvironment:
		_environment = (candidate as WorldEnvironment).environment
	return _environment


func _apply_environment(map: Node3D, active: bool) -> void:
	var env: Environment = _resolve_environment(map)
	if env == null:
		return
	if active:
		if _hero_env_backup.is_empty():
			_hero_env_backup = {
				"background_mode": env.background_mode,
				"sky": env.sky,
				"ambient_light_energy": env.ambient_light_energy,
				"fog_enabled": env.fog_enabled,
				"fog_mode": env.fog_mode,
				"fog_density": env.fog_density,
				"fog_depth_begin": env.fog_depth_begin,
				"fog_depth_end": env.fog_depth_end,
				"fog_depth_curve": env.fog_depth_curve,
				"fog_light_color": env.fog_light_color,
				"fog_sky_affect": env.fog_sky_affect,
				"fog_aerial_perspective": env.fog_aerial_perspective,
				"fog_sun_scatter": env.fog_sun_scatter,
			}
		env.background_mode = Environment.BG_SKY
		var hero_sky: Sky = _ensure_hero_sky()
		if hero_sky != null:
			env.sky = hero_sky
			_sync_mist_color(hero_sky, HERO_FOG_COLOR)
		env.ambient_light_energy = minf(env.ambient_light_energy, HERO_AMBIENT_ENERGY)
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_density = 1.0
		env.fog_depth_begin = HERO_FOG_DEPTH_BEGIN
		env.fog_depth_end = HERO_FOG_DEPTH_END
		env.fog_depth_curve = HERO_FOG_DEPTH_CURVE
		env.fog_light_color = HERO_FOG_COLOR
		env.fog_sky_affect = 0.0
		env.fog_aerial_perspective = 0.0
		env.fog_sun_scatter = 0.15
	elif not _hero_env_backup.is_empty():
		env.background_mode = int(_hero_env_backup.get("background_mode", env.background_mode)) as Environment.BGMode
		env.sky = _hero_env_backup.get("sky", env.sky) as Sky
		env.ambient_light_energy = float(_hero_env_backup.get("ambient_light_energy", env.ambient_light_energy))
		env.fog_enabled = bool(_hero_env_backup.get("fog_enabled", env.fog_enabled))
		env.fog_mode = int(_hero_env_backup.get("fog_mode", env.fog_mode)) as Environment.FogMode
		env.fog_density = float(_hero_env_backup.get("fog_density", env.fog_density))
		env.fog_depth_begin = float(_hero_env_backup.get("fog_depth_begin", env.fog_depth_begin))
		env.fog_depth_end = float(_hero_env_backup.get("fog_depth_end", env.fog_depth_end))
		env.fog_depth_curve = float(_hero_env_backup.get("fog_depth_curve", env.fog_depth_curve))
		env.fog_light_color = _hero_env_backup.get("fog_light_color", env.fog_light_color) as Color
		env.fog_sky_affect = float(_hero_env_backup.get("fog_sky_affect", env.fog_sky_affect))
		env.fog_aerial_perspective = float(_hero_env_backup.get("fog_aerial_perspective", env.fog_aerial_perspective))
		env.fog_sun_scatter = float(_hero_env_backup.get("fog_sun_scatter", env.fog_sun_scatter))
		_hero_env_backup.clear()


func _apply_map_edge_void(map: Node3D, active: bool) -> void:
	if active:
		var edge_void: Node3D = _resolve_map_edge_void(map)
		if edge_void == null:
			return
		if not _edge_void_active:
			_edge_void = edge_void
			_edge_void_original_visible = edge_void.visible
			_edge_void_active = true
		_edge_void.visible = false
	elif _edge_void_active:
		if _edge_void != null and is_instance_valid(_edge_void):
			_edge_void.visible = _edge_void_original_visible
		_edge_void = null
		_edge_void_active = false


func _resolve_map_edge_void(map: Node3D) -> Node3D:
	if _edge_void_active and _edge_void != null and is_instance_valid(_edge_void):
		return _edge_void
	if map == null or not is_instance_valid(map):
		return null
	var parent: Node = map.get_parent()
	if parent == null:
		return null
	var candidate: Node = parent.get_node_or_null("MapEdgeVoid")
	if candidate == null:
		candidate = parent.find_child("MapEdgeVoid", false, false)
	if candidate is Node3D:
		return candidate as Node3D
	return null


func _ensure_hero_sky() -> Sky:
	if _hero_sky != null:
		return _hero_sky
	var shader := Shader.new()
	shader.code = HERO_SKY_SHADER
	if not shader.code.is_empty():
		var material := ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter("mist_color", HERO_FOG_COLOR)
		var sky := Sky.new()
		sky.sky_material = material
		_hero_sky = sky
		return _hero_sky
	return null


static func _sync_mist_color(sky: Sky, color: Color) -> void:
	if sky == null or sky.sky_material == null:
		return
	sky.sky_material.set_shader_parameter("mist_color", color)


func _resolve_sun_light(map: Node3D) -> DirectionalLight3D:
	if _sun != null and is_instance_valid(_sun):
		return _sun
	_sun = null
	if map == null or not is_instance_valid(map):
		return null
	var parent: Node = map.get_parent()
	if parent == null:
		return null
	var candidate: Node = parent.get_node_or_null(NodePath("Sun"))
	if candidate == null:
		candidate = parent.find_child("Sun", true, false)
	if candidate is DirectionalLight3D:
		_sun = candidate as DirectionalLight3D
	return _sun
