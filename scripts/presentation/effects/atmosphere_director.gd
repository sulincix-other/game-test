class_name AtmosphereDirector
extends WorldEnvironment
## Presentation-only lighting/shadow director attached to the match
## WorldEnvironment. Keeps the directional shadow cascade scaled to the map
## bounds (maps can grow via OPEN-MAP presets), tunes PSSM splits, penumbra and
## bias for clean soft shadows, gates post-processing per graphics preset,
## adapts nonessential presentation when sustained frame time is slow (via
## [AdaptiveQualityGovernor], never touching 3D models/animations or saved
## settings), and spawns the [ContactShadowField] that grounds units, buildings
## and trees with cheap radial blobs.
##
## Renderer notes: the environment resource also authors SSAO and light
## volumetric fog for Forward+/Mobile. Under the Compatibility (OpenGL/WebGL)
## renderer those properties are accepted and stored but ignored by the engine;
## glow, depth fog, ACES tonemapping and sun shadows are honored there.

const SUN_NODE_NAME: StringName = &"Sun"
const MAP_NODE_NAME: StringName = &"TestValley"
const WORLD_NODE_NAME: StringName = &"SkirmishWorld"
const FIELD_NODE_NAME: StringName = &"ContactShadowField"
const SHADOW_DISTANCE_MIN: float = 60.0
const SHADOW_DISTANCE_MAX: float = 96.0
const SHADOW_DISTANCE_RATIO: float = 0.8
const SPLIT_1: float = 0.07
const SPLIT_2: float = 0.2
const SPLIT_3: float = 0.48
const FADE_START: float = 0.9
const SHADOW_BLUR: float = 1.7
const LIGHT_ANGULAR_DISTANCE: float = 0.55
const SHADOW_BIAS: float = 0.032
const SHADOW_NORMAL_BIAS: float = 1.0
const RECHECK_INTERVAL: float = 0.5

## Authored post-process flags captured on first apply so presets can gate the
## expensive effects without touching the scene resource. Volumetric fog is not
## authored as enabled in the scene resource (the Compatibility renderer logs a
## warning when it sees the flag); the director turns it on for Forward+ only.
const META_BASE_SSAO_ENABLED: StringName = &"_atmo_base_ssao_enabled"
const META_BASE_SSIL_ENABLED: StringName = &"_atmo_base_ssil_enabled"
const AUTHORED_VOLUMETRIC_FOG_ENABLED: bool = true
const RENDERER_FORWARD_PLUS: String = "forward_plus"
const RENDERER_MOBILE: String = "mobile"

var _sun: DirectionalLight3D = null
var _map: Node3D = null
var _world: Node3D = null
var _definition: MapDefinition = null
var _field: ContactShadowField = null
var _last_extent: Vector2 = Vector2.ZERO
var _last_quality: int = -1
var _recheck_elapsed: float = 0.0
var _setup_done: bool = false
var _governor: AdaptiveQualityGovernor = AdaptiveQualityGovernor.new()
var _adaptive_level: int = AdaptiveQualityGovernor.LEVEL_FULL


func _ready() -> void:
	call_deferred("_setup")


func get_contact_field() -> ContactShadowField:
	return _field


func get_effective_shadow_distance() -> float:
	return _sun.directional_shadow_max_distance if _sun != null else 0.0


## Current adaptive battle quality level (0 full preset, 1 reduced, 2 minimal).
func get_adaptive_quality_level() -> int:
	return _adaptive_level


## True while frame-time adaptation has reduced nonessential presentation.
func is_adaptive_quality_active() -> bool:
	return _adaptive_level > AdaptiveQualityGovernor.LEVEL_FULL


## Re-applies the current graphics quality preset to the atmosphere and sun.
func apply_graphics_quality() -> void:
	GraphicsSettingsApplier.invalidate_scene_cache()
	GraphicsSettingsApplier.apply_quality()
	_apply_shadow_setup()


func _setup() -> void:
	var parent: Node = get_parent()
	if parent == null:
		return
	_refresh_scene_refs(parent)
	# Renderer globals/viewport are applied at startup/settings level; the match
	# scene only needs its environment/sun/post-process applied here without an
	# extra full-tree find_children traversal during loading.
	_apply_shadow_setup()
	_ensure_contact_field()
	_setup_done = true


func _refresh_scene_refs(parent: Node) -> void:
	_sun = parent.get_node_or_null(String(SUN_NODE_NAME)) as DirectionalLight3D
	_map = parent.get_node_or_null(String(MAP_NODE_NAME)) as Node3D
	_world = parent.get_node_or_null(String(WORLD_NODE_NAME)) as Node3D
	_definition = _map.get("definition") as MapDefinition if _map != null else null


func _process(delta: float) -> void:
	if not _setup_done:
		return
	var sampled_level: int = _governor.sample(delta)
	if sampled_level != _adaptive_level:
		_adaptive_level = sampled_level
		_apply_shadow_setup()
	_recheck_elapsed += delta
	if _recheck_elapsed < RECHECK_INTERVAL:
		return
	_recheck_elapsed = 0.0
	if (_sun == null or not is_instance_valid(_sun)) or (_map == null or not is_instance_valid(_map)):
		var parent: Node = get_parent()
		if parent != null:
			_refresh_scene_refs(parent)
	if GameSettings.get_graphics_quality() != _last_quality:
		_governor.reset()
		_adaptive_level = _governor.get_level()
		_apply_shadow_setup()
	else:
		var extent: Vector2 = _current_extent()
		if not extent.is_equal_approx(_last_extent):
			_apply_shadow_setup()
	if _field == null or not is_instance_valid(_field):
		_ensure_contact_field()


func _current_extent() -> Vector2:
	if _definition == null and _map != null and is_instance_valid(_map):
		_definition = _map.get("definition") as MapDefinition
	if _definition == null:
		return Vector2.ZERO
	return _definition.ground_size


func _apply_shadow_setup() -> void:
	var quality: int = GameSettings.get_graphics_quality()
	_last_quality = quality
	if environment != null:
		GraphicsSettingsApplier.apply_to_environment(environment, quality)
		if _adaptive_level >= AdaptiveQualityGovernor.LEVEL_MINIMAL:
			if environment.glow_enabled:
				environment.glow_enabled = false
			if environment.fog_enabled:
				environment.fog_enabled = false
		_apply_environment_post_process(environment, quality, _adaptive_level)
	if _sun != null and is_instance_valid(_sun):
		var extent: Vector2 = _current_extent()
		_last_extent = extent
		var diagonal: float = extent.length() if extent.length_squared() > 0.01 else 0.0
		var distance: float = SHADOW_DISTANCE_MIN
		if diagonal > 0.0:
			distance = clampf(diagonal * SHADOW_DISTANCE_RATIO, SHADOW_DISTANCE_MIN, SHADOW_DISTANCE_MAX)
		# Two cascades instead of four halve shadow-map draw passes while keeping
		# near-field contact shadows crisp; the graphics preset caps reach (Low 36m
		# disabled, Medium 65m, High up to 96m).
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		_sun.directional_shadow_split_1 = SPLIT_2
		_sun.directional_shadow_blend_splits = false
		_sun.directional_shadow_fade_start = FADE_START
		_sun.shadow_blur = SHADOW_BLUR
		_sun.light_angular_distance = LIGHT_ANGULAR_DISTANCE
		_sun.shadow_bias = SHADOW_BIAS
		_sun.shadow_normal_bias = SHADOW_NORMAL_BIAS
		_sun.shadow_opacity = 1.0
		GraphicsSettingsApplier.apply_to_directional_light(_sun, quality, distance)
		if _adaptive_level >= AdaptiveQualityGovernor.LEVEL_REDUCED:
			_sun.directional_shadow_max_distance = maxf(
				1.0,
				_sun.directional_shadow_max_distance
				* AdaptiveQualityGovernor.ADAPTIVE_SHADOW_DISTANCE_SCALE
			)
		if _adaptive_level >= AdaptiveQualityGovernor.LEVEL_MINIMAL:
			_sun.shadow_enabled = false
	_apply_adaptive_viewport(quality)
	_apply_contact_shadow_state()


## Battle adaptation only overrides presentation state: full 3D models and
## ordered limb/pose animation remain enabled at every level.
func _apply_adaptive_viewport(quality: int) -> void:
	if GraphicsSettingsApplier.is_headless():
		return
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	var target_scale: float = AdaptiveQualityGovernor.effective_render_scale(
		GraphicsSettingsApplier.get_render_scale(quality), _adaptive_level
	)
	if not is_equal_approx(tree.root.scaling_3d_scale, target_scale):
		tree.root.scaling_3d_scale = target_scale
	var target_msaa: Viewport.MSAA = (
		Viewport.MSAA_DISABLED if _adaptive_level >= AdaptiveQualityGovernor.LEVEL_MINIMAL
		else GraphicsSettingsApplier.get_msaa_3d(quality)
	)
	if tree.root.msaa_3d != target_msaa:
		tree.root.msaa_3d = target_msaa


func _apply_contact_shadow_state() -> void:
	if _field == null or not is_instance_valid(_field):
		return
	var active: bool = _adaptive_level == AdaptiveQualityGovernor.LEVEL_FULL
	if _field.visible != active:
		_field.visible = active
	if _field.is_processing() != active:
		_field.set_process(active)


## Current rendering method ("forward_plus", "mobile" or "gl_compatibility").
static func current_rendering_method() -> String:
	return RenderingServer.get_current_rendering_method()


## True when SSAO/SSIL are honored by the active renderer (not Compatibility).
static func renderer_supports_ssao() -> bool:
	var method: String = current_rendering_method()
	return method == RENDERER_FORWARD_PLUS or method == RENDERER_MOBILE


## True when screen-space volumetric fog is honored by the active renderer.
static func renderer_supports_volumetric_fog() -> bool:
	return current_rendering_method() == RENDERER_FORWARD_PLUS


## Gates SSAO/SSIL/volumetric fog per graphics preset, renderer capability and
## adaptive battle level, keeping the authored look where supported. Glow and
## depth fog are already handled by [GraphicsSettingsApplier.apply_to_environment].
## Low disables all optional post-processing; Medium keeps SSAO but skips
## volumetric fog (cost); High restores every authored effect. Under the
## Compatibility renderer (OpenGL/WebGL) SSAO and volumetric fog are switched
## off so the engine never warns and the advertised flags match what is drawn.
## Adaptive REDUCED turns volumetric fog off; MINIMAL disables optional post.
func _apply_environment_post_process(
	env: Environment, quality: int, adaptive_level: int = AdaptiveQualityGovernor.LEVEL_FULL
) -> void:
	if not env.has_meta(META_BASE_SSAO_ENABLED):
		env.set_meta(META_BASE_SSAO_ENABLED, env.ssao_enabled)
		env.set_meta(META_BASE_SSIL_ENABLED, env.ssil_enabled)
	var base_ssao: bool = bool(env.get_meta(META_BASE_SSAO_ENABLED))
	var base_ssil: bool = bool(env.get_meta(META_BASE_SSIL_ENABLED))
	var resolved: int = GraphicsSettingsApplier.normalize_quality(quality)
	var can_ssao: bool = renderer_supports_ssao()
	var can_volumetric: bool = renderer_supports_volumetric_fog()
	var high: bool = resolved == GraphicsSettingsApplier.QUALITY_HIGH
	var medium: bool = resolved == GraphicsSettingsApplier.QUALITY_MEDIUM
	var reduced: bool = adaptive_level >= AdaptiveQualityGovernor.LEVEL_REDUCED
	var minimal: bool = adaptive_level >= AdaptiveQualityGovernor.LEVEL_MINIMAL
	var target_ssao: bool = base_ssao and can_ssao and (high or medium) and not minimal
	var target_ssil: bool = base_ssil and can_ssao and high and not minimal
	var target_volumetric: bool = (
		AUTHORED_VOLUMETRIC_FOG_ENABLED and can_volumetric and high and not reduced
	)
	if env.ssao_enabled != target_ssao:
		env.ssao_enabled = target_ssao
	if env.ssil_enabled != target_ssil:
		env.ssil_enabled = target_ssil
	if env.volumetric_fog_enabled != target_volumetric:
		env.volumetric_fog_enabled = target_volumetric


func _ensure_contact_field() -> void:
	if _world == null or _map == null or not is_instance_valid(_world) or not is_instance_valid(_map):
		return
	if _field == null or not is_instance_valid(_field):
		_field = ContactShadowField.new()
		_field.name = FIELD_NODE_NAME
		add_child(_field)
	_field.configure(_world, _map)
	_apply_contact_shadow_state()
