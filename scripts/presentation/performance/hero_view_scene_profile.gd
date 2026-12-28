class_name HeroViewSceneProfile
extends RefCounted
## Hero-mode scene presentation profile used by VisibilityCullingController.
##
## Applies the bounded-view depth fog to the active WorldEnvironment and
## shortens the sun's shadow reach while hero mode is active, then restores
## every captured value when returning to the RTS profile or leaving the tree.

const HERO_FOG_DEPTH_BEGIN: float = 30.0
const HERO_FOG_DEPTH_END: float = 54.0
const HERO_FOG_DEPTH_CURVE: float = 0.85
const ENVIRONMENT_NAME: StringName = &"WorldEnvironment"

var _environment: Environment = null
var _hero_env_backup: Dictionary = {}
var _sun: DirectionalLight3D = null
var _sun_original_shadow_distance: float = -1.0


## Applies or restores the hero scene profile for [param map].
func apply(map: Node3D, active: bool, shadow_max_distance: float) -> void:
	_apply_environment(map, active)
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
				"fog_enabled": env.fog_enabled,
				"fog_mode": env.fog_mode,
				"fog_density": env.fog_density,
				"fog_depth_begin": env.fog_depth_begin,
				"fog_depth_end": env.fog_depth_end,
				"fog_depth_curve": env.fog_depth_curve,
				"fog_light_color": env.fog_light_color,
			}
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_density = 1.0
		env.fog_depth_begin = HERO_FOG_DEPTH_BEGIN
		env.fog_depth_end = HERO_FOG_DEPTH_END
		env.fog_depth_curve = HERO_FOG_DEPTH_CURVE
		env.fog_light_color = _hero_fog_color(env)
	elif not _hero_env_backup.is_empty():
		env.fog_enabled = bool(_hero_env_backup.get("fog_enabled", env.fog_enabled))
		env.fog_mode = int(_hero_env_backup.get("fog_mode", env.fog_mode)) as Environment.FogMode
		env.fog_density = float(_hero_env_backup.get("fog_density", env.fog_density))
		env.fog_depth_begin = float(_hero_env_backup.get("fog_depth_begin", env.fog_depth_begin))
		env.fog_depth_end = float(_hero_env_backup.get("fog_depth_end", env.fog_depth_end))
		env.fog_depth_curve = float(_hero_env_backup.get("fog_depth_curve", env.fog_depth_curve))
		env.fog_light_color = _hero_env_backup.get("fog_light_color", env.fog_light_color) as Color
		_hero_env_backup.clear()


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


static func _hero_fog_color(env: Environment) -> Color:
	var original: Color = env.fog_light_color
	return original.lerp(Color(0.93, 0.83, 0.67, 1.0), 0.5)
