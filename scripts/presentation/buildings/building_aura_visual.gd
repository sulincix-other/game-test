class_name BuildingAuraVisual
extends Node3D
## Presentation-only ground aura ring + rising glow pillar for buildings whose
## [BuildingDefinition.has_aura] is true.
##
## Reads the aura [AbilityDefinition] radius so the outer ring edge matches the
## real effect radius (e.g. Healing Aura 5 m, Command Aura 6 m). Visible only
## while the building is constructed, alive and not a depleted Field; hidden
## while under construction, destroyed or field-depleted. Never writes gameplay
## state. Cheap: a fixed set of primitive meshes/materials, no per-frame
## allocations, and processing stops while hidden.

const NODE_NAME: String = "BuildingAuraVisual"
const DEFAULT_RADIUS: float = 5.0
const RING_THICKNESS: float = 0.17
const RING_OUTER_OVERHANG: float = 0.0
const DISC_INSET: float = 0.05
const DISC_Y: float = 0.05
const RING_Y: float = 0.07
const INNER_RING_RATIO: float = 0.5
const INNER_RING_HALF_WIDTH: float = 0.055
const PILLAR_SEGMENTS: int = 3
const PILLAR_BOTTOM_RADIUS: float = 0.82
const PILLAR_TOP_RADIUS: float = 0.34
const PILLAR_MIN_HEIGHT: float = 3.2
const PILLAR_TOP_MARGIN: float = 1.6
const MOTE_COUNT: int = 5
const MOTE_RADIUS: float = 0.075
const MOTE_RISE_SPEED: float = 0.45
const PULSE_SPEED: float = 2.4
const DISC_ALPHA_MIN: float = 0.07
const DISC_ALPHA_MAX: float = 0.17
const RING_ALPHA_MIN: float = 0.55
const RING_ALPHA_MAX: float = 0.95
const PILLAR_ALPHA_TOP: float = 0.055
const PILLAR_ALPHA_BOTTOM: float = 0.22
const PILLAR_PULSE_MIN: float = 0.72
const PILLAR_PULSE_MAX: float = 1.18
const RING_SCALE_MIN: float = 0.985
const RING_SCALE_MAX: float = 1.015
const HEAL_COLOR: Color = Color("#3ddc78")
const COMMAND_COLOR: Color = Color("#ffb43a")
const CAMPFIRE_COLOR: Color = Color("#ff8a3c")
const DEFAULT_COLOR: Color = Color("#6fb9ff")

static var _ability_cache: Dictionary = {}

var _building: Node = null
var _state: Object = null
var _ability_id: StringName = &""
var _ability: AbilityDefinition = null
var _color: Color = DEFAULT_COLOR
var _radius: float = DEFAULT_RADIUS
var _pillar_height: float = PILLAR_MIN_HEIGHT
var _mote_orbit: float = 2.0
var _phase: float = 0.0
var _clock: float = 0.0
var _auto_process: bool = true
var _active: bool = false
var _built: bool = false
var _disc_node: MeshInstance3D = null
var _ring_node: MeshInstance3D = null
var _inner_ring_node: MeshInstance3D = null
var _fill_material: StandardMaterial3D = null
var _ring_material: StandardMaterial3D = null
var _pillar_materials: Array[StandardMaterial3D] = []
var _pillar_alphas: Array[float] = []
var _mote_nodes: Array[MeshInstance3D] = []
var _mote_angles: PackedFloat32Array = PackedFloat32Array()
var _mote_offsets: PackedFloat32Array = PackedFloat32Array()


## Returns the resolved [AbilityDefinition] for [param ability_id] or null.
static func resolve_ability(ability_id: StringName) -> AbilityDefinition:
	if String(ability_id).strip_edges().is_empty():
		return null
	var key: String = String(ability_id)
	if _ability_cache.has(key):
		return _ability_cache[key] as AbilityDefinition
	# Data files follow the canonical ability.<file>.tres naming convention; no
	# path map constant here (content validator treats path-map consts in
	# res://scripts as content registry tables).
	var path: String = "res://data/abilities/%s.tres" % key.trim_prefix("ability.")
	var resolved: AbilityDefinition = null
	if not path.is_empty() and ResourceLoader.exists(path):
		var loaded: Resource = ResourceLoader.load(path)
		resolved = loaded as AbilityDefinition
	_ability_cache[key] = resolved
	return resolved


## Effect radius the aura visual must match (metres, XZ).
static func resolve_radius(ability_id: StringName) -> float:
	var ability: AbilityDefinition = resolve_ability(ability_id)
	if ability != null and is_finite(ability.radius) and ability.radius > 0.0:
		return ability.radius
	return DEFAULT_RADIUS


## Ring/pillar colour for an aura ability (campfire warm orange, heal green, command gold).
static func resolve_color(ability_id: StringName) -> Color:
	var ability: AbilityDefinition = resolve_ability(ability_id)
	if ability != null:
		if ability.tags.has(&"campfire") or String(ability_id).to_lower().contains("campfire") or String(ability_id).to_lower().contains("warmth"):
			return CAMPFIRE_COLOR
		if ability.effect_id == &"heal" or ability.tags.has(&"heal"):
			return HEAL_COLOR
		if ability.effect_id == &"command" or ability.tags.has(&"command"):
			return COMMAND_COLOR
	var lower: String = String(ability_id).to_lower()
	if lower.contains("heal") or lower.contains("life"):
		return HEAL_COLOR
	if lower.contains("command") or lower.contains("rally") or lower.contains("morale"):
		return COMMAND_COLOR
	return DEFAULT_COLOR


## Attaches (or reuses) an aura visual child on [param building].
static func attach(building: Node) -> BuildingAuraVisual:
	if building == null:
		return null
	var existing: Node = building.get_node_or_null(NODE_NAME)
	if existing is BuildingAuraVisual:
		var reused: BuildingAuraVisual = existing as BuildingAuraVisual
		reused.configure(building)
		return reused
	if existing != null:
		building.remove_child(existing)
		existing.queue_free()
	var visual := BuildingAuraVisual.new()
	visual.name = NODE_NAME
	building.add_child(visual)
	visual.configure(building)
	return visual


## Binds to [param building] (idempotent). Rebuilds geometry only when the
## definition's aura ability changed (e.g. after an in-place upgrade).
func configure(building: Node) -> void:
	if building != null and building != _building:
		_disconnect_state()
		_building = building
	_connect_state()
	var ability_id: StringName = &""
	var definition: BuildingDefinition = _read_definition()
	if definition != null and definition.has_aura():
		ability_id = definition.aura_ability_id
	if not _built or ability_id != _ability_id:
		_ability_id = ability_id
		_rebuild_geometry(ability_id)
	refresh()


func _ready() -> void:
	set_process(visible and _auto_process)


func _exit_tree() -> void:
	_disconnect_state()


func _process(delta: float) -> void:
	if _auto_process:
		advance(delta)


## Enables or disables frame-driven pulsing/mote motion. Manual [method advance]
## calls remain available either way.
func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	set_process(visible and _auto_process)


func _connect_state() -> void:
	if _building == null or not is_instance_valid(_building):
		_state = null
		return
	var state_object: Object = null
	if _building.has_method("get_state"):
		state_object = _building.call("get_state") as Object
	if state_object == _state:
		return
	_disconnect_state()
	_state = state_object
	if _state != null and _state.has_signal("died"):
		var callback := Callable(self, "_on_building_died")
		if not _state.is_connected("died", callback):
			_state.connect("died", callback)


func _disconnect_state() -> void:
	if _state != null and is_instance_valid(_state) and _state.has_signal("died"):
		var callback := Callable(self, "_on_building_died")
		if _state.is_connected("died", callback):
			_state.disconnect("died", callback)
	_state = null


func _on_building_died() -> void:
	refresh()


## Re-evaluates visibility (constructed AND alive AND not a depleted Field).
## Returns the new visible state. Cheap enough to call on state changes only.
func refresh() -> bool:
	var active: bool = _should_be_visible()
	_active = active
	visible = active
	set_process(active and _auto_process)
	return active


## Deterministic pulse + mote step (also called from [method _process]).
func advance(delta: float) -> void:
	if not _built or not is_finite(delta) or delta <= 0.0:
		return
	_phase = fmod(_phase + delta * PULSE_SPEED, TAU)
	_advance_motes(delta)
	_apply_pulse(0.5 + 0.5 * sin(_phase))


func get_building() -> Node:
	return _building if _building != null and is_instance_valid(_building) else null


func get_aura_ability_id() -> StringName:
	return _ability_id


func get_ability_definition() -> AbilityDefinition:
	return _ability


func get_effect_radius() -> float:
	return _radius


func get_aura_color() -> Color:
	return _color


func get_pillar_height() -> float:
	return _pillar_height


func get_pulse_phase() -> float:
	return _phase


func get_pulse_value() -> float:
	return 0.5 + 0.5 * sin(_phase)


func is_aura_active() -> bool:
	return _active and visible


func get_ring_node() -> MeshInstance3D:
	return _ring_node


func get_inner_ring_node() -> MeshInstance3D:
	return _inner_ring_node


func get_disc_node() -> MeshInstance3D:
	return _disc_node


func get_ring_material() -> StandardMaterial3D:
	return _ring_material


func get_mote_count() -> int:
	return _mote_nodes.size()


func get_mote_node(index: int) -> MeshInstance3D:
	if index < 0 or index >= _mote_nodes.size():
		return null
	return _mote_nodes[index]


## Total primitive mesh nodes owned by the aura visual.
func get_mesh_count() -> int:
	return PlaceholderPalette.count_meshes(self) if _built else 0


func _should_be_visible() -> bool:
	if _building == null or not is_instance_valid(_building):
		return false
	var definition: BuildingDefinition = _read_definition()
	if definition == null or not definition.has_aura():
		return false
	if not _read_bool(&"is_constructed", false) or not _read_bool(&"is_alive", false):
		return false
	if definition.is_field():
		var field_state: FieldState = _read_field_state()
		if field_state == null or field_state.get_state() != FieldState.STATE_READY:
			return false
	return true


func _read_definition() -> BuildingDefinition:
	if _building != null and is_instance_valid(_building) and _building.has_method("get_definition"):
		return _building.call("get_definition") as BuildingDefinition
	return null


func _read_bool(method: StringName, fallback: bool) -> bool:
	if _building != null and is_instance_valid(_building) and _building.has_method(method):
		var value: Variant = _building.call(method)
		if value is bool:
			return value as bool
	return fallback


func _read_field_state() -> FieldState:
	if _building != null and is_instance_valid(_building) and _building.has_method("get_field_state"):
		return _building.call("get_field_state") as FieldState
	return null


func _read_footprint_radius() -> float:
	if _building != null and is_instance_valid(_building) and _building.has_method("get_footprint_radius"):
		var value: Variant = _building.call("get_footprint_radius")
		if (value is float or value is int) and is_finite(float(value)) and float(value) > 0.0:
			return float(value)
	return 1.2


func _read_building_height() -> float:
	if _building == null or not is_instance_valid(_building):
		return 0.0
	var model: Node3D = null
	if _building.has_method("get_primary_model"):
		model = _building.call("get_primary_model") as Node3D
	if model == null or not is_instance_valid(model):
		return 0.0
	var bounds: AABB = BuildingGrounding.model_bounds(model)
	return bounds.end.y if bounds.size.y > 0.0 else 0.0


func _rebuild_geometry(ability_id: StringName) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_pillar_materials.clear()
	_pillar_alphas.clear()
	_mote_nodes.clear()
	_ability = resolve_ability(ability_id)
	_radius = resolve_radius(ability_id)
	_color = resolve_color(ability_id)
	var building_height: float = _read_building_height()
	_pillar_height = clampf(maxf(building_height, PILLAR_MIN_HEIGHT) + PILLAR_TOP_MARGIN, PILLAR_MIN_HEIGHT + 1.0, 9.5)
	_mote_orbit = clampf(_read_footprint_radius() + 0.95, 1.6, _radius * 0.6)
	_fill_material = _make_material("building_aura_fill", _color, true)
	# The ring uses alpha-mix (not additive) so its hue stays saturated green /
	# gold on bright grass instead of washing out to white.
	_ring_material = _make_material("building_aura_ring", _color, false)
	_build_ring_geometry()
	_build_pillar_geometry()
	_build_motes()
	_phase = 0.0
	_clock = 0.0
	_built = true
	_apply_pulse(0.5)


func _make_material(res_name: String, color: Color, additive: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.resource_name = res_name
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color(color.r, color.g, color.b, 0.5)
	material.disable_receive_shadows = true
	material.render_priority = 3
	return material


func _add_mesh(node_name: String, mesh: Mesh, material: Material, pos: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = pos
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


func _build_ring_geometry() -> void:
	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = maxf(_radius - DISC_INSET, 0.2)
	disc_mesh.bottom_radius = disc_mesh.top_radius
	disc_mesh.height = 0.02
	disc_mesh.radial_segments = 40
	disc_mesh.rings = 1
	disc_mesh.cap_top = true
	disc_mesh.cap_bottom = false
	_disc_node = _add_mesh("AuraDisc", disc_mesh, _fill_material, Vector3(0.0, DISC_Y, 0.0))
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = maxf(_radius - RING_THICKNESS - RING_OUTER_OVERHANG, 0.2)
	ring_mesh.outer_radius = _radius + RING_OUTER_OVERHANG
	ring_mesh.rings = 48
	ring_mesh.ring_segments = 6
	_ring_node = _add_mesh("AuraRing", ring_mesh, _ring_material, Vector3(0.0, RING_Y, 0.0))
	var inner_radius: float = _radius * INNER_RING_RATIO
	var inner_mesh := TorusMesh.new()
	inner_mesh.inner_radius = maxf(inner_radius - INNER_RING_HALF_WIDTH, 0.12)
	inner_mesh.outer_radius = inner_radius + INNER_RING_HALF_WIDTH
	inner_mesh.rings = 36
	inner_mesh.ring_segments = 5
	_inner_ring_node = _add_mesh("AuraInnerRing", inner_mesh, _ring_material, Vector3(0.0, RING_Y - 0.005, 0.0))


func _build_pillar_geometry() -> void:
	var segment_height: float = _pillar_height / float(PILLAR_SEGMENTS)
	var base_y: float = 0.2
	for index: int in range(PILLAR_SEGMENTS):
		var t0: float = float(index) / float(PILLAR_SEGMENTS)
		var t1: float = float(index + 1) / float(PILLAR_SEGMENTS)
		var radius_bottom: float = lerpf(PILLAR_BOTTOM_RADIUS, PILLAR_TOP_RADIUS, t0)
		var radius_top: float = lerpf(PILLAR_BOTTOM_RADIUS, PILLAR_TOP_RADIUS, t1)
		var mesh := CylinderMesh.new()
		mesh.top_radius = radius_top
		mesh.bottom_radius = radius_bottom
		mesh.height = segment_height
		mesh.radial_segments = 14
		mesh.rings = 1
		mesh.cap_top = index == PILLAR_SEGMENTS - 1
		mesh.cap_bottom = index == 0
		var material: StandardMaterial3D = _make_material("building_aura_pillar", _color, true)
		material.render_priority = 1
		_pillar_materials.append(material)
		var alpha: float = lerpf(PILLAR_ALPHA_BOTTOM, PILLAR_ALPHA_TOP, (t0 + t1) * 0.5)
		_pillar_alphas.append(alpha)
		_add_mesh(
			"AuraPillar%d" % index, mesh, material,
			Vector3(0.0, base_y + segment_height * (float(index) + 0.5), 0.0)
		)


func _build_motes() -> void:
	var mote_mesh := SphereMesh.new()
	mote_mesh.radius = MOTE_RADIUS
	mote_mesh.height = MOTE_RADIUS * 2.0
	mote_mesh.radial_segments = 6
	mote_mesh.rings = 3
	_mote_angles.resize(MOTE_COUNT)
	_mote_offsets.resize(MOTE_COUNT)
	for index: int in range(MOTE_COUNT):
		var mote: MeshInstance3D = _add_mesh("AuraMote%d" % index, mote_mesh, _ring_material, Vector3.ZERO)
		mote.scale = Vector3.ONE * 0.4
		_mote_nodes.append(mote)
		_mote_angles[index] = TAU * float(index) / float(MOTE_COUNT) + 0.35 * float(index)
		_mote_offsets[index] = float(index) / float(MOTE_COUNT)
	_update_motes(0.0)


func _apply_pulse(pulse: float) -> void:
	if not _built:
		return
	var clamped: float = clampf(pulse, 0.0, 1.0)
	var fill_alpha: float = lerpf(DISC_ALPHA_MIN, DISC_ALPHA_MAX, clamped)
	_fill_material.albedo_color = Color(_color.r, _color.g, _color.b, fill_alpha)
	var ring_alpha: float = lerpf(RING_ALPHA_MIN, RING_ALPHA_MAX, clamped)
	_ring_material.albedo_color = Color(_color.r, _color.g, _color.b, ring_alpha)
	var pillar_scale: float = lerpf(PILLAR_PULSE_MIN, PILLAR_PULSE_MAX, clamped)
	for index: int in range(_pillar_materials.size()):
		var alpha: float = clampf(_pillar_alphas[index] * pillar_scale, 0.0, 1.0)
		_pillar_materials[index].albedo_color = Color(_color.r, _color.g, _color.b, alpha)
	var ring_scale: float = lerpf(RING_SCALE_MIN, RING_SCALE_MAX, clamped)
	if _ring_node != null:
		_ring_node.scale = Vector3(ring_scale, 1.0, ring_scale)
	if _inner_ring_node != null:
		var inner_scale: float = lerpf(RING_SCALE_MAX, RING_SCALE_MIN, clamped)
		_inner_ring_node.scale = Vector3(inner_scale, 1.0, inner_scale)
	if _disc_node != null:
		var disc_scale: float = lerpf(RING_SCALE_MIN, 1.0, clamped)
		_disc_node.scale = Vector3(disc_scale, 1.0, disc_scale)


func _advance_motes(delta: float) -> void:
	_clock += delta
	_update_motes(_clock)


func _update_motes(clock: float) -> void:
	var span: float = maxf(_pillar_height, 0.5)
	for index: int in range(_mote_nodes.size()):
		var t: float = fmod(_mote_offsets[index] + clock * MOTE_RISE_SPEED / span, 1.0)
		var rise: float = sin(t * PI)
		var orbit: float = _mote_orbit * (0.72 + 0.28 * rise)
		var angle: float = _mote_angles[index] + t * 1.6
		var node: MeshInstance3D = _mote_nodes[index]
		node.position = Vector3(sin(angle) * orbit, 0.3 + t * span, cos(angle) * orbit)
		var mote_scale: float = 0.35 + 0.65 * rise
		node.scale = Vector3(mote_scale, mote_scale, mote_scale)
