class_name AtmosphereDirector
extends WorldEnvironment
## Presentation-only lighting/shadow director attached to the match
## WorldEnvironment. Keeps the directional shadow cascade scaled to the map
## bounds (maps can grow via OPEN-MAP presets), tunes PSSM splits, penumbra and
## bias for clean soft shadows, and spawns the [ContactShadowField] that
## grounds units, buildings and trees with cheap radial blobs.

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
const SHADOW_BLUR: float = 1.5
const LIGHT_ANGULAR_DISTANCE: float = 0.5
const SHADOW_BIAS: float = 0.035
const SHADOW_NORMAL_BIAS: float = 1.0
const RECHECK_INTERVAL: float = 0.5

var _sun: DirectionalLight3D = null
var _map: Node3D = null
var _world: Node3D = null
var _field: ContactShadowField = null
var _last_extent: Vector2 = Vector2.ZERO
var _last_quality: int = -1
var _recheck_elapsed: float = 0.0


func _ready() -> void:
	call_deferred("_setup")


func get_contact_field() -> ContactShadowField:
	return _field


func get_effective_shadow_distance() -> float:
	return _sun.directional_shadow_max_distance if _sun != null else 0.0


## Re-applies the current graphics quality preset to the atmosphere and sun.
func apply_graphics_quality() -> void:
	GraphicsSettingsApplier.apply_quality()
	_apply_shadow_setup()


func _setup() -> void:
	var parent: Node = get_parent()
	if parent == null:
		return
	_sun = parent.get_node_or_null(String(SUN_NODE_NAME)) as DirectionalLight3D
	_map = parent.get_node_or_null(String(MAP_NODE_NAME)) as Node3D
	_world = parent.get_node_or_null(String(WORLD_NODE_NAME)) as Node3D
	apply_graphics_quality()
	_ensure_contact_field()


func _process(delta: float) -> void:
	if _sun == null and not is_instance_valid(_sun):
		return
	_recheck_elapsed += delta
	if _recheck_elapsed < RECHECK_INTERVAL:
		return
	_recheck_elapsed = 0.0
	if GameSettings.get_graphics_quality() != _last_quality:
		_apply_shadow_setup()
	var extent: Vector2 = _current_extent()
	if not extent.is_equal_approx(_last_extent):
		_apply_shadow_setup()
	if _field == null or not is_instance_valid(_field):
		_ensure_contact_field()


func _current_extent() -> Vector2:
	if _map == null or not is_instance_valid(_map):
		return Vector2.ZERO
	var definition: MapDefinition = _map.get("definition") as MapDefinition
	if definition == null:
		return Vector2.ZERO
	return definition.ground_size


func _apply_shadow_setup() -> void:
	var quality: int = GameSettings.get_graphics_quality()
	_last_quality = quality
	if environment != null:
		GraphicsSettingsApplier.apply_to_environment(environment, quality)
	if _sun == null or not is_instance_valid(_sun):
		return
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


func _ensure_contact_field() -> void:
	if _world == null or _map == null or not is_instance_valid(_world) or not is_instance_valid(_map):
		return
	if _field == null or not is_instance_valid(_field):
		_field = ContactShadowField.new()
		_field.name = FIELD_NODE_NAME
		add_child(_field)
	_field.configure(_world, _map)
