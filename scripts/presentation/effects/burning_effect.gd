class_name BurningEffect
extends Node3D
## Deterministic, primitive-only burning building effect.
##
## Builds low-poly emissive flames, translucent smoke puffs and a warm flickering
## OmniLight3D. Animation is a pure function of accumulated [member _phase] via
## [method advance]; no randomness and no gameplay state are involved.

const FLAME_COUNT: int = 6
const SMOKE_COUNT: int = 4
const SMOKE_COLOR: Color = Color(0.17, 0.17, 0.19, 0.5)
const LIGHT_COLOR: Color = Color(1.0, 0.56, 0.22)
const MIN_INTENSITY: float = 0.5
const MAX_INTENSITY: float = 2.0
## Dynamic fire lights are expensive real-time lights; cap how many burning
## buildings may illuminate the scene at once. Flames/smoke still render on
## every burning building, only the extra OmniLight is budgeted.
const MAX_ACTIVE_FIRE_LIGHTS: int = 6
static var _light_holders: Array = []

var _active: bool = false
var _intensity: float = 1.0
var _phase: float = 0.0
var _auto_process: bool = true
var _config_width: float = 1.4
var _config_height: float = 1.0
var _representative_scale: float = 1.0
var _light_energy: float = 0.0

var _flames_root: Node3D = null
var _smoke_root: Node3D = null
var _flames: Array[MeshInstance3D] = []
var _smoke: Array[MeshInstance3D] = []
var _smoke_materials: Array[StandardMaterial3D] = []
var _flame_base_positions: Array[Vector3] = []
var _smoke_base_positions: Array[Vector3] = []
var _light: OmniLight3D = null


func _ready() -> void:
	_update_process_state()


func _process(delta: float) -> void:
	if _auto_process and _active and visible:
		advance(delta)


func _update_process_state() -> void:
	set_process(_auto_process and _active and visible)


func _exit_tree() -> void:
	_release_light_slot()


## Number of BurningEffects currently allowed to show their OmniLight.
static func get_active_fire_light_count() -> int:
	_prune_light_holders()
	return _light_holders.size()


static func _prune_light_holders() -> void:
	for index: int in range(_light_holders.size() - 1, -1, -1):
		var holder: Variant = _light_holders[index]
		if holder == null or not is_instance_valid(holder as Object):
			_light_holders.remove_at(index)
			continue
		var effect: BurningEffect = holder as BurningEffect
		if not effect._active or effect._light == null or not is_instance_valid(effect._light):
			_light_holders.remove_at(index)


func _claim_light_slot() -> bool:
	_prune_light_holders()
	if _light_holders.has(self):
		return true
	if _light_holders.size() >= MAX_ACTIVE_FIRE_LIGHTS:
		return false
	_light_holders.append(self)
	return true


func _release_light_slot() -> void:
	_light_holders.erase(self)


## Rebuilds the effect for a footprint [param width] and [param height].
func configure(width: float = 1.4, height: float = 1.0, intensity: float = 1.0) -> void:
	_clear_built_children()
	_config_width = clampf(width, 0.2, 8.0) if is_finite(width) else 1.4
	_config_height = clampf(height, 0.3, 6.0) if is_finite(height) else 1.0
	if is_finite(intensity):
		_intensity = clampf(intensity, MIN_INTENSITY, MAX_INTENSITY)
	_phase = 0.0
	_flames_root = Node3D.new()
	_flames_root.name = "Flames"
	add_child(_flames_root)
	_smoke_root = Node3D.new()
	_smoke_root.name = "Smoke"
	add_child(_smoke_root)
	_build_flames()
	_build_smoke()
	_build_light()
	_apply_visual_state()
	_update_process_state()


func set_active(active: bool) -> void:
	_active = active
	visible = active
	if not active:
		_release_light_slot()
	if _light != null:
		_light.visible = active
	_apply_visual_state()
	_update_process_state()


func is_active() -> bool:
	return _active


func set_intensity(intensity: float) -> void:
	if not is_finite(intensity):
		return
	_intensity = clampf(intensity, MIN_INTENSITY, MAX_INTENSITY)
	_apply_visual_state()


func get_intensity() -> float:
	return _intensity


## Enables/disables automatic _process ticking (tests disable it).
func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	_update_process_state()


func is_auto_process() -> bool:
	return _auto_process


## Deterministically advances the animation by [param delta] seconds.
## Non-finite or non-positive deltas are ignored.
func advance(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	_phase += delta
	_apply_visual_state()


func get_flame_count() -> int:
	return _flames.size()


func get_smoke_count() -> int:
	return _smoke.size()


func get_phase() -> float:
	return _phase


func get_flame_scale() -> float:
	return _representative_scale


func get_light_energy() -> float:
	return _light_energy


func get_light() -> OmniLight3D:
	return _light


func _clear_built_children() -> void:
	_release_light_slot()
	for child: Node in get_children():
		remove_child(child)
		child.free()
	_flames_root = null
	_smoke_root = null
	_light = null
	_flames.clear()
	_smoke.clear()
	_smoke_materials.clear()
	_flame_base_positions.clear()
	_smoke_base_positions.clear()
	_representative_scale = 1.0
	_light_energy = 0.0


func _build_flames() -> void:
	var colors: Array[Color] = [
		PlaceholderPalette.FLAME_RED, PlaceholderPalette.FLAME_ORANGE, PlaceholderPalette.FLAME_YELLOW
	]
	var materials: Array[StandardMaterial3D] = []
	for index: int in range(colors.size()):
		var mat := StandardMaterial3D.new()
		mat.resource_name = "burning_flame_%d" % index
		mat.albedo_color = colors[index]
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.emission_enabled = true
		mat.emission = colors[index]
		mat.emission_energy_multiplier = 1.6 + 0.3 * float(index)
		materials.append(mat)
	for i: int in range(FLAME_COUNT):
		var angle: float = TAU * float(i) / float(FLAME_COUNT) + 0.4
		var radial: float = _config_width * (0.10 + 0.20 * (0.5 + 0.5 * sin(float(i) * 2.17 + 0.6)))
		var cone_height: float = _config_height * (0.52 + 0.14 * float(i % 3))
		var cone_radius: float = _config_width * (0.085 + 0.025 * float(i % 3))
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = cone_radius
		cone.height = cone_height
		cone.radial_segments = 5
		cone.rings = 0
		var flame := MeshInstance3D.new()
		flame.name = "Flame_%d" % i
		flame.mesh = cone
		flame.material_override = materials[i % materials.size()]
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_flames_root.add_child(flame)
		_flames.append(flame)
		_flame_base_positions.append(Vector3(
			cos(angle) * radial,
			_config_height * (0.28 + 0.13 * float(i % 2)),
			sin(angle) * radial
		))


func _build_smoke() -> void:
	for j: int in range(SMOKE_COUNT):
		var angle: float = TAU * float(j) / float(SMOKE_COUNT) + 1.1
		var radial: float = _config_width * 0.18
		var radius: float = clampf(_config_width * (0.09 + 0.015 * float(j)), 0.07, 0.45)
		var sphere := SphereMesh.new()
		sphere.radius = radius
		sphere.height = radius * 2.0
		sphere.radial_segments = 6
		sphere.rings = 3
		var puff := MeshInstance3D.new()
		puff.name = "SmokePuff_%d" % j
		puff.mesh = sphere
		var smoke_mat := StandardMaterial3D.new()
		smoke_mat.resource_name = "burning_smoke_%d" % j
		smoke_mat.albedo_color = SMOKE_COLOR
		smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		puff.material_override = smoke_mat
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_smoke_root.add_child(puff)
		_smoke.append(puff)
		_smoke_materials.append(smoke_mat)
		_smoke_base_positions.append(Vector3(
			cos(angle) * radial,
			_config_height * 0.75 + float(j) * 0.1,
			sin(angle) * radial
		))


func _build_light() -> void:
	_light = OmniLight3D.new()
	_light.name = "FireLight"
	_light.light_color = LIGHT_COLOR
	_light.omni_range = maxf(2.5, _config_width * 2.4)
	_light.omni_attenuation = 1.4
	_light.shadow_enabled = false
	_light.position = Vector3(0.0, _config_height * 0.6 + 0.3, 0.0)
	add_child(_light)


func _apply_visual_state() -> void:
	visible = _active
	var total_scale: float = 0.0
	for i: int in range(_flames.size()):
		var flame: MeshInstance3D = _flames[i]
		var p: float = _phase * (3.1 + 0.27 * float(i)) + float(i) * 1.73
		var scale_y: float = maxf((0.86 + 0.28 * sin(p * 1.13 + 0.4)) * (0.72 + 0.28 * _intensity), 0.3)
		var scale_xz: float = maxf((0.9 + 0.14 * cos(p * 0.87 + float(i))) * (0.85 + 0.15 * _intensity), 0.3)
		var jitter := Vector3(
			0.05 * _config_width * sin(p * 0.61 + float(i) * 2.1),
			0.07 * _config_height * sin(p + float(i)),
			0.05 * _config_width * cos(p * 0.53 + float(i) * 1.3)
		)
		flame.position = _flame_base_positions[i] + jitter
		flame.scale = Vector3(scale_xz, scale_y, scale_xz)
		flame.rotation = Vector3(0.06 * sin(p * 0.7), p * 0.3, 0.06 * cos(p * 0.55))
		total_scale += scale_y
	_representative_scale = total_scale / float(maxi(_flames.size(), 1)) if not _flames.is_empty() else 1.0
	for j: int in range(_smoke.size()):
		var puff: MeshInstance3D = _smoke[j]
		var life: float = fposmod(_phase * (0.42 + 0.05 * float(j)) + float(j) * 0.23, 1.0)
		var drift := Vector3(
			0.22 * _config_width * (0.2 + life) * sin(float(j) * 2.3 + life * 2.0),
			life * _config_height * 1.7 + 0.15,
			0.22 * _config_width * (0.2 + life) * cos(float(j) * 1.7 + life * 1.5)
		)
		puff.position = _smoke_base_positions[j] + drift
		var puff_scale: float = (0.55 + 0.95 * life) * (0.8 + 0.2 * _intensity)
		puff.scale = Vector3.ONE * puff_scale
		var alpha: float = 0.55 * (1.0 - life) * clampf(life / 0.15, 0.0, 1.0)
		_smoke_materials[j].albedo_color = Color(
			SMOKE_COLOR.r, SMOKE_COLOR.g, SMOKE_COLOR.b, maxf(alpha, 0.02)
		)
	if _light != null:
		if _active and _claim_light_slot():
			var flicker: float = 0.82 + 0.12 * sin(_phase * 8.3 + 0.5) + 0.06 * sin(_phase * 17.1 + 1.7)
			_light_energy = (1.0 + 0.6 * _intensity) * 1.4 * flicker
			_light.light_energy = _light_energy
			_light.visible = true
		else:
			if not _active:
				_release_light_slot()
			_light_energy = 0.0
			_light.light_energy = 0.0
			_light.visible = false
