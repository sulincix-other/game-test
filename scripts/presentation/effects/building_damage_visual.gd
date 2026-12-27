class_name BuildingDamageVisual
extends Node
## Presentation-only damage states, burning and rubble for a building.
##
## Attach to any building node exposing the duck-typed building API
## (get_health, get_max_health, is_alive, is_constructed, get_definition,
## get_footprint_radius, get_state, owner_player_id, global_position). Never
## writes gameplay state: it only reads health/ownership and reacts to the
## existing [UnitState] signals. Deterministic via [method advance].

const STAGE_INTACT: StringName = &"intact"
const STAGE_DAMAGED: StringName = &"damaged"
const STAGE_CRITICAL: StringName = &"critical"
const STAGE_DESTROYED: StringName = &"destroyed"

const DAMAGED_THRESHOLD: float = 0.66
const CRITICAL_THRESHOLD: float = 0.33
const BURN_HEALTH_RATIO: float = 0.33

const VISUAL_NODE_NAME: String = "BuildingDamageVisual"
const DECOR_NODE_NAME: String = "DamageDecor"
const BURNING_NODE_NAME: String = "BurningEffect"

var _building: Node = null
var _state: Object = null
var _stage: StringName = STAGE_INTACT
var _health_ratio: float = 1.0
var _auto_process: bool = true
var _decor: Node3D = null
var _burning: BurningEffect = null
var _rubble: RubbleVisual = null
var _rubble_spawn_attempted: bool = false
var _destroyed_handled: bool = false
var _dead_signal_received: bool = false
var _geometry_initialized: bool = false
var _applied_def_id: StringName = &""
var _applied_radius: float = -1.0
var _burning_width: float = 0.0
var _burning_height: float = 0.0


func _ready() -> void:
	set_process(_auto_process)


func _process(delta: float) -> void:
	if _auto_process:
		advance(delta)


func _exit_tree() -> void:
	_disconnect_state()


## Attaches (or reuses) a BuildingDamageVisual child on [param building].
static func attach(building: Node) -> BuildingDamageVisual:
	if building == null:
		return null
	var existing: Node = building.get_node_or_null(VISUAL_NODE_NAME)
	if existing is BuildingDamageVisual:
		var reused: BuildingDamageVisual = existing as BuildingDamageVisual
		reused.configure(building)
		return reused
	if existing != null:
		building.remove_child(existing)
		existing.free()
	var visual := BuildingDamageVisual.new()
	visual.name = VISUAL_NODE_NAME
	building.add_child(visual)
	visual.configure(building)
	return visual


## Binds to [param building] (idempotent) and connects health signals.
func configure(building: Node) -> void:
	if _building != building:
		_disconnect_state()
		_clear_decor()
		_free_burning()
		_building = building
		_stage = STAGE_INTACT
		_health_ratio = 1.0
		_rubble = null
		_rubble_spawn_attempted = false
		_destroyed_handled = false
		_dead_signal_received = false
		_geometry_initialized = false
		_applied_def_id = &""
		_applied_radius = -1.0
		_burning_width = 0.0
		_burning_height = 0.0
	_connect_state()
	_evaluate(0.0)


func _free_burning() -> void:
	if _burning != null and is_instance_valid(_burning):
		var parent: Node = _burning.get_parent()
		if parent != null:
			parent.remove_child(_burning)
		_burning.free()
	_burning = null


## Re-reads definition/footprint after an in-place upgrade (visual rebuild).
func refresh_for_definition() -> void:
	if not _has_building():
		return
	# Re-resolve the state object so a swapped UnitState is observed too.
	_disconnect_state()
	_connect_state()
	_geometry_initialized = false
	_evaluate(0.0)


func set_auto_process(enabled: bool) -> void:
	_auto_process = enabled
	set_process(enabled)


## Polls health/construction state and advances burning deterministically.
func advance(delta: float) -> void:
	var step: float = delta if is_finite(delta) and delta > 0.0 else 0.0
	_evaluate(step)


func get_stage() -> StringName:
	return _stage


func get_health_ratio() -> float:
	return _health_ratio


func is_burning() -> bool:
	return _burning != null and is_instance_valid(_burning) and _burning.is_active()


func get_burning_effect() -> BurningEffect:
	if _burning != null and is_instance_valid(_burning):
		return _burning
	return null


func get_damage_decor() -> Node3D:
	if _decor != null and is_instance_valid(_decor):
		return _decor
	return null


func get_decor_piece_count() -> int:
	var decor: Node3D = get_damage_decor()
	if decor == null:
		return 0
	var total: int = 0
	var stack: Array[Node] = [decor]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			total += 1
		for child: Node in node.get_children():
			stack.append(child)
	return total


func has_spawned_rubble() -> bool:
	return _rubble != null and is_instance_valid(_rubble)


func get_spawned_rubble() -> RubbleVisual:
	if _rubble != null and is_instance_valid(_rubble):
		return _rubble
	return null


func get_building() -> Node:
	return _building if _has_building() else null


func _has_building() -> bool:
	return _building != null and is_instance_valid(_building)


func _connect_state() -> void:
	if not _has_building():
		return
	_state = null
	if _building.has_method("get_state"):
		_state = _building.call("get_state") as Object
	if _state == null:
		return
	if _state.has_signal("health_changed"):
		var cb_health := Callable(self, "_on_health_changed")
		if not _state.is_connected("health_changed", cb_health):
			_state.connect("health_changed", cb_health)
	if _state.has_signal("died"):
		var cb_died := Callable(self, "_on_died")
		if not _state.is_connected("died", cb_died):
			_state.connect("died", cb_died)


func _disconnect_state() -> void:
	if _state != null and is_instance_valid(_state):
		var cb_health := Callable(self, "_on_health_changed")
		if _state.has_signal("health_changed") and _state.is_connected("health_changed", cb_health):
			_state.disconnect("health_changed", cb_health)
		var cb_died := Callable(self, "_on_died")
		if _state.has_signal("died") and _state.is_connected("died", cb_died):
			_state.disconnect("died", cb_died)
	_state = null


func _on_health_changed(current_health: float, max_health: float) -> void:
	if not is_finite(current_health) or current_health <= 0.0:
		_dead_signal_received = true
		_enter_destroyed()
		return
	_health_ratio = clampf(current_health / max_health, 0.0, 1.0) if max_health > 0.0 else 0.0
	_evaluate(0.0)


func _on_died() -> void:
	_dead_signal_received = true
	_enter_destroyed()


func _read_health() -> float:
	if _has_building() and _building.has_method("get_health"):
		return float(_building.call("get_health"))
	return 0.0


func _read_max_health() -> float:
	if _has_building() and _building.has_method("get_max_health"):
		return float(_building.call("get_max_health"))
	return 0.0


func _read_alive() -> bool:
	if not _has_building():
		return false
	if _building.has_method("is_alive"):
		return bool(_building.call("is_alive"))
	return _read_health() > 0.0


func _read_constructed() -> bool:
	if not _has_building():
		return false
	if _building.has_method("is_constructed"):
		return bool(_building.call("is_constructed"))
	return true


func _read_definition() -> BuildingDefinition:
	if _has_building() and _building.has_method("get_definition"):
		return _building.call("get_definition") as BuildingDefinition
	return null


func _read_definition_id() -> StringName:
	var definition: BuildingDefinition = _read_definition()
	return definition.building_id if definition != null else &""


func _read_footprint_radius() -> float:
	if _has_building() and _building.has_method("get_footprint_radius"):
		var radius: float = float(_building.call("get_footprint_radius"))
		if is_finite(radius) and radius > 0.05:
			return radius
	var definition: BuildingDefinition = _read_definition()
	if definition != null:
		return maxf(definition.get_footprint_radius(), 0.2)
	return 1.0


func _read_team_color() -> Color:
	var player_id: int = 0
	if _has_building():
		var raw: Variant = _building.get("owner_player_id")
		if raw != null:
			player_id = int(raw)
	return TeamColors.get_team_color(player_id)


func _evaluate(delta: float) -> void:
	if not _has_building():
		return
	if _dead_signal_received:
		_enter_destroyed()
		return
	var health: float = _read_health()
	var max_health: float = _read_max_health()
	var alive: bool = _read_alive()
	var ratio: float = clampf(health / max_health, 0.0, 1.0) if max_health > 0.0 and is_finite(health) else 0.0
	_health_ratio = ratio
	if not alive or health <= 0.0:
		_enter_destroyed()
		return
	var def_id: StringName = _read_definition_id()
	var radius: float = _read_footprint_radius()
	var geometry_changed: bool = (
		not _geometry_initialized
		or def_id != _applied_def_id
		or absf(radius - _applied_radius) > 0.001
	)
	if not _read_constructed():
		_apply_stage(STAGE_INTACT, false, radius)
		_geometry_initialized = true
		_applied_def_id = def_id
		_applied_radius = radius
		return
	var stage: StringName = STAGE_INTACT
	if ratio <= CRITICAL_THRESHOLD:
		stage = STAGE_CRITICAL
	elif ratio <= DAMAGED_THRESHOLD:
		stage = STAGE_DAMAGED
	_apply_stage(stage, geometry_changed, radius)
	_geometry_initialized = true
	_applied_def_id = def_id
	_applied_radius = radius
	if stage == STAGE_CRITICAL:
		_update_burning(true, ratio, radius, geometry_changed, delta)
	else:
		_update_burning(false, ratio, radius, false, delta)


func _apply_stage(stage: StringName, geometry_changed: bool, radius: float) -> void:
	var stage_changed: bool = stage != _stage
	_stage = stage
	match stage:
		STAGE_DAMAGED:
			if stage_changed or geometry_changed or get_damage_decor() == null:
				_rebuild_decor(false, radius)
		STAGE_CRITICAL:
			if stage_changed or geometry_changed or get_damage_decor() == null:
				_rebuild_decor(true, radius)
		_:
			_clear_decor()


func _update_burning(active: bool, ratio: float, radius: float, geometry_changed: bool, delta: float) -> void:
	if active:
		var width: float = clampf(radius * 1.6, 0.8, 6.0)
		var height: float = clampf(radius * 1.25, 1.2, 2.0)
		if _burning == null or not is_instance_valid(_burning):
			_burning = BurningEffect.new()
			_burning.name = BURNING_NODE_NAME
			_burning.set_auto_process(false)
			var host: Node = _building if _building is Node3D else self
			host.add_child(_burning)
			_burning_width = -1.0
			_burning_height = -1.0
		if geometry_changed or not is_equal_approx(width, _burning_width) or not is_equal_approx(height, _burning_height):
			var base_y: float = clampf(radius * 0.8, 0.5, 2.0)
			_burning.position = Vector3(0.0, base_y, 0.0) if _burning.get_parent() is Node3D else Vector3.ZERO
			_burning_width = width
			_burning_height = height
			_burning.configure(width, height, 1.0)
		var ramp: float = 1.0 - clampf(ratio / CRITICAL_THRESHOLD, 0.0, 1.0)
		_burning.set_intensity(lerpf(1.0, 1.8, ramp))
		if not _burning.is_active():
			_burning.set_active(true)
		if delta > 0.0:
			_burning.advance(delta)
	elif _burning != null and is_instance_valid(_burning):
		if _burning.is_active():
			_burning.set_active(false)


func _enter_destroyed() -> void:
	if _destroyed_handled:
		return
	_destroyed_handled = true
	_stage = STAGE_DESTROYED
	_health_ratio = 0.0
	_clear_decor()
	if _burning != null and is_instance_valid(_burning) and _burning.is_active():
		_burning.set_active(false)
	_spawn_rubble_once()


func _spawn_rubble_once() -> void:
	if _rubble_spawn_attempted:
		return
	_rubble_spawn_attempted = true
	if not _has_building():
		return
	var parent: Node = _building.get_parent()
	if parent == null:
		return
	var definition: BuildingDefinition = _read_definition()
	var team_color: Color = _read_team_color()
	var world_position := Vector3.ZERO
	if _building is Node3D:
		world_position = (_building as Node3D).global_position
	else:
		var raw_pos: Variant = _building.get("global_position")
		if raw_pos is Vector3:
			world_position = raw_pos as Vector3
	_rubble = RubbleVisual.create(definition, team_color, world_position, parent)


func _clear_decor() -> void:
	if _decor != null and is_instance_valid(_decor):
		var parent: Node = _decor.get_parent()
		if parent != null:
			parent.remove_child(_decor)
		_decor.free()
	_decor = null


func _rebuild_decor(critical: bool, radius: float) -> void:
	_clear_decor()
	if not _has_building():
		return
	var decor := Node3D.new()
	decor.name = DECOR_NODE_NAME
	_building.add_child(decor)
	_decor = decor
	var r: float = maxf(radius, 0.25)
	var scorch: StandardMaterial3D = _unshaded_material("damage_scorch", Color("#1e1a17"))
	var crack: StandardMaterial3D = _unshaded_material("damage_crack", Color("#0f0d0c"))
	var stone: Material = PlaceholderPalette.material(&"stone_dark")
	var wood: Material = PlaceholderPalette.material(&"wood_dark")
	if critical:
		_decor_box(decor, scorch, Vector3(r * 1.1, r * 0.9, 0.07), Vector3(r * 0.1, r * 0.75, r * 0.96), Vector3(0.0, 0.0, 8.0), "LargeScorchFront")
		_decor_box(decor, scorch, Vector3(0.07, r * 1.1, r * 0.85), Vector3(r * 0.97, r * 0.7, -r * 0.05), Vector3(12.0, 0.0, 0.0), "LargeScorchSide")
		_decor_box(decor, crack, Vector3(0.12, r * 1.0, 0.06), Vector3(-r * 0.35, r * 0.7, r * 0.97), Vector3(0.0, 0.0, -22.0), "Crack")
		_decor_box(decor, scorch, Vector3(r * 1.5, 0.03, r * 1.2), Vector3(0.0, 0.02, r * 0.25), Vector3(0.0, 14.0, 0.0), "GroundScorch")
		_decor_box(decor, stone, Vector3(r * 0.34, r * 0.75, r * 0.34), Vector3(r * 0.78, r * 0.4, -r * 0.72), Vector3(24.0, 30.0, -18.0), "BrokenPillarChunk")
		_decor_box(decor, wood, Vector3(r * 1.1, 0.14, 0.2), Vector3(-r * 0.45, 0.5, r * 0.85), Vector3(10.0, -28.0, 14.0), "BrokenRoofChunk")
	else:
		_decor_box(decor, scorch, Vector3(r * 0.75, r * 0.65, 0.07), Vector3(r * 0.15, r * 0.62, r * 0.94), Vector3(0.0, 0.0, 12.0), "ScorchFront")
		_decor_box(decor, scorch, Vector3(0.07, r * 0.8, r * 0.6), Vector3(r * 0.94, r * 0.55, -r * 0.1), Vector3(10.0, 0.0, 0.0), "ScorchSide")
		_decor_box(decor, crack, Vector3(0.09, r * 0.9, 0.06), Vector3(-r * 0.25, r * 0.6, r * 0.96), Vector3(0.0, 0.0, -24.0), "Crack")
		_decor_box(decor, stone, Vector3(r * 0.24, r * 0.17, r * 0.2), Vector3(r * 0.7, r * 0.085, r * 0.85), Vector3(0.0, 25.0, 0.0), "DebrisChunkA")
		_decor_box(decor, wood, Vector3(r * 0.17, r * 0.12, r * 0.15), Vector3(-r * 0.75, r * 0.06, r * 0.7), Vector3(0.0, -40.0, 0.0), "DebrisChunkB")


func _unshaded_material(res_name: String, color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.resource_name = res_name
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat


func _decor_box(parent: Node3D, material: Material, size: Vector3, pos: Vector3, rot_deg: Vector3, node_name: String) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = pos
	instance.rotation_degrees = rot_deg
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance
