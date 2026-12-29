class_name GraphicsSettingsApplier
extends RefCounted
## Applies the persisted graphics quality preset (Low/Medium/High) live.
##
## Static, presentation-only applier invoked by [method GameSettings.apply_to_engine].
## Viewport MSAA, 3D render scale, directional shadow atlas/filter quality and the
## active scene's WorldEnvironment/DirectionalLight3D nodes are adjusted per preset.
## Headless-safe: RenderingServer and root viewport calls are skipped when no window
## is available, and every scene lookup tolerates a missing active scene.

const QUALITY_LOW: int = 0
const QUALITY_MEDIUM: int = 1
const QUALITY_HIGH: int = 2
const QUALITY_MIN: int = QUALITY_LOW
const QUALITY_MAX: int = QUALITY_HIGH
const QUALITY_DEFAULT: int = QUALITY_MEDIUM

const LOW_RENDER_SCALE: float = 0.75
const MEDIUM_RENDER_SCALE: float = 1.0
const HIGH_RENDER_SCALE: float = 1.0

const LOW_SHADOW_DISTANCE: float = 36.0
const MEDIUM_SHADOW_DISTANCE: float = 65.0
const HIGH_SHADOW_DISTANCE: float = 96.0

const LOW_SHADOW_ATLAS_SIZE: int = 2048
const MEDIUM_SHADOW_ATLAS_SIZE: int = 4096
const HIGH_SHADOW_ATLAS_SIZE: int = 4096

const META_BASE_GLOW_ENABLED: StringName = &"_graphics_base_glow_enabled"
const META_BASE_FOG_ENABLED: StringName = &"_graphics_base_fog_enabled"
const META_BASE_SHADOW_ENABLED: StringName = &"_graphics_base_shadow_enabled"
const META_BASE_SHADOW_DISTANCE: StringName = &"_graphics_base_shadow_distance"

const PROJECT_SHADOW_SIZE: String = "rendering/lights_and_shadows/directional_shadow/size"
const PROJECT_SHADOW_FILTER: String = "rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality"


## Clamps [param quality] into the persisted preset range (0 Low..2 High).
static func normalize_quality(quality: int) -> int:
	return clampi(quality, QUALITY_MIN, QUALITY_MAX)


## Resolves [param quality] (negative means "read the current GameSettings preset").
static func resolve_quality(quality: int = -1) -> int:
	if quality < 0:
		return normalize_quality(GameSettings.get_graphics_quality())
	return normalize_quality(quality)


## True when the engine runs without a rendering window (dedicated server/headless).
static func is_headless() -> bool:
	var display_name: String = DisplayServer.get_name()
	return display_name == "headless" or display_name.is_empty()


## MSAA 3D mode for a preset: off on Low/Medium, 2x on High.
static func get_msaa_3d(quality: int) -> Viewport.MSAA:
	if normalize_quality(quality) == QUALITY_HIGH:
		return Viewport.MSAA_2X
	return Viewport.MSAA_DISABLED


## 3D render scale for a preset: 0.75 on Low, 1.0 on Medium/High.
static func get_render_scale(quality: int) -> float:
	match normalize_quality(quality):
		QUALITY_LOW:
			return LOW_RENDER_SCALE
		QUALITY_MEDIUM:
			return MEDIUM_RENDER_SCALE
		_:
			return HIGH_RENDER_SCALE


## Directional shadow atlas size for a preset.
static func get_shadow_atlas_size(quality: int) -> int:
	match normalize_quality(quality):
		QUALITY_LOW:
			return LOW_SHADOW_ATLAS_SIZE
		QUALITY_MEDIUM:
			return MEDIUM_SHADOW_ATLAS_SIZE
		_:
			return HIGH_SHADOW_ATLAS_SIZE


## Directional soft shadow filter quality for a preset.
static func get_shadow_filter_quality(quality: int) -> RenderingServer.ShadowQuality:
	match normalize_quality(quality):
		QUALITY_LOW:
			return RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW
		QUALITY_MEDIUM:
			return RenderingServer.SHADOW_QUALITY_SOFT_LOW
		_:
			return RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM


## Low disables sun shadows entirely; Medium/High keep them enabled.
static func are_shadows_enabled(quality: int) -> bool:
	return normalize_quality(quality) != QUALITY_LOW


## Shadow reach for a preset, bounded by [param base_distance] (map-authored reach).
static func get_shadow_distance(quality: int, base_distance: float = HIGH_SHADOW_DISTANCE) -> float:
	var resolved_base: float = (
		base_distance if base_distance > 0.0 else HIGH_SHADOW_DISTANCE
	)
	match normalize_quality(quality):
		QUALITY_LOW:
			return minf(resolved_base, LOW_SHADOW_DISTANCE)
		QUALITY_MEDIUM:
			return minf(resolved_base, MEDIUM_SHADOW_DISTANCE)
		_:
			return minf(resolved_base, HIGH_SHADOW_DISTANCE)


## Startup render sanity: resolves the active preset (reading GameSettings),
## applies renderer-level shadow atlas/filter, viewport MSAA/3D scale and keeps
## the runtime ProjectSettings mirror consistent before the first 3D frame.
static func apply_startup_defaults() -> void:
	var resolved: int = resolve_quality()
	if not is_headless():
		_apply_renderer_settings(resolved)
		ProjectSettings.set_setting(
			"rendering/anti_aliasing/quality/msaa_3d",
			int(get_msaa_3d(resolved))
		)
		ProjectSettings.set_setting(
			"rendering/scaling_3d/scale",
			get_render_scale(resolved)
		)
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		apply_to_viewport(tree.root, resolved)


## Applies [param quality] (-1 = current GameSettings preset) live.
static func apply_quality(quality: int = -1) -> void:
	var resolved: int = resolve_quality(quality)
	if not is_headless():
		_apply_renderer_settings(resolved)
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	var active_scene: Node = tree.current_scene
	var applied_scene: bool = false
	if active_scene != null and is_instance_valid(active_scene):
		apply_to_scene(active_scene, resolved)
		applied_scene = true
	for child: Node in tree.root.get_children():
		if applied_scene and active_scene != null and (
			child == active_scene or active_scene.is_ancestor_of(child)
		):
			continue
		apply_to_scene(child, resolved)


## Applies viewport MSAA 3D and 3D render scale to [param viewport].
static func apply_to_viewport(viewport: Viewport, quality: int) -> void:
	if viewport == null or not is_instance_valid(viewport):
		return
	var resolved: int = resolve_quality(quality)
	var target_msaa: Viewport.MSAA = get_msaa_3d(resolved)
	if viewport.msaa_3d != target_msaa:
		viewport.msaa_3d = target_msaa
	var target_scale: float = get_render_scale(resolved)
	if not is_equal_approx(viewport.scaling_3d_scale, target_scale):
		viewport.scaling_3d_scale = target_scale


## Applies glow/fog quality to [param environment] (Low disables both, Medium/High
## restore the environment's authored flags captured on first apply).
static func apply_to_environment(environment: Environment, quality: int) -> void:
	if environment == null:
		return
	var resolved: int = resolve_quality(quality)
	if not environment.has_meta(META_BASE_GLOW_ENABLED):
		environment.set_meta(META_BASE_GLOW_ENABLED, environment.glow_enabled)
		environment.set_meta(META_BASE_FOG_ENABLED, environment.fog_enabled)
	var base_glow: bool = bool(environment.get_meta(META_BASE_GLOW_ENABLED))
	var base_fog: bool = bool(environment.get_meta(META_BASE_FOG_ENABLED))
	if resolved == QUALITY_LOW:
		environment.glow_enabled = false
		environment.fog_enabled = false
	else:
		environment.glow_enabled = base_glow
		environment.fog_enabled = base_fog


## Applies preset shadow enable/distance to [param light]. When [param base_distance]
## is positive (AtmosphereDirector map-scaled reach) it updates the stored base.
static func apply_to_directional_light(
	light: DirectionalLight3D, quality: int, base_distance: float = 0.0
) -> void:
	if light == null or not is_instance_valid(light):
		return
	var resolved: int = resolve_quality(quality)
	if not light.has_meta(META_BASE_SHADOW_ENABLED):
		light.set_meta(META_BASE_SHADOW_ENABLED, light.shadow_enabled)
	if not light.has_meta(META_BASE_SHADOW_DISTANCE):
		light.set_meta(META_BASE_SHADOW_DISTANCE, light.directional_shadow_max_distance)
	if base_distance > 0.0:
		light.set_meta(META_BASE_SHADOW_DISTANCE, base_distance)
	var stored_base: float = float(light.get_meta(META_BASE_SHADOW_DISTANCE))
	if stored_base <= 0.0:
		stored_base = HIGH_SHADOW_DISTANCE
		light.set_meta(META_BASE_SHADOW_DISTANCE, stored_base)
	var authored_enabled: bool = bool(light.get_meta(META_BASE_SHADOW_ENABLED))
	light.shadow_enabled = authored_enabled and are_shadows_enabled(resolved)
	light.directional_shadow_max_distance = get_shadow_distance(resolved, stored_base)


## Applies preset environment/lighting adjustments to [param scene] and its descendants.
static func apply_to_scene(scene: Node, quality: int) -> void:
	if scene == null or not is_instance_valid(scene):
		return
	var resolved: int = resolve_quality(quality)
	if scene is WorldEnvironment:
		apply_to_environment((scene as WorldEnvironment).environment, resolved)
	if scene is DirectionalLight3D:
		apply_to_directional_light(scene as DirectionalLight3D, resolved)
	for node: Node in scene.find_children("*", "WorldEnvironment", true, false):
		var world_environment: WorldEnvironment = node as WorldEnvironment
		if world_environment != null:
			apply_to_environment(world_environment.environment, resolved)
	for node: Node in scene.find_children("*", "DirectionalLight3D", true, false):
		var light: DirectionalLight3D = node as DirectionalLight3D
		if light != null:
			apply_to_directional_light(light, resolved)


static func _apply_renderer_settings(quality: int) -> void:
	var atlas_size: int = get_shadow_atlas_size(quality)
	var filter_quality: RenderingServer.ShadowQuality = get_shadow_filter_quality(quality)
	RenderingServer.directional_shadow_atlas_set_size(atlas_size, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(filter_quality)
	ProjectSettings.set_setting(PROJECT_SHADOW_SIZE, atlas_size)
	ProjectSettings.set_setting(PROJECT_SHADOW_FILTER, int(filter_quality))
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		apply_to_viewport(tree.root, quality)
