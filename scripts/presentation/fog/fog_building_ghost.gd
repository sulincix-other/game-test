class_name FogBuildingGhost
extends Node3D
## Frozen last-seen snapshot of a hostile building for fog-of-war presentation.
##
## The ghost is a pure visual Node3D: it builds the placeholder model once from
## the captured [BuildingDefinition], applies team colors, the stone foundation,
## the staged construction look and the damage/burning decor from the captured
## progress/health, then never ticks. It exposes the small duck-typed building
## API [BuildingDamageVisual] reads, but holds no gameplay state, collision or
## signals and never writes back to the authoritative world.

const FALLBACK_COLORS: Dictionary = {
	1: Color("#3f7fbf"),
	2: Color("#bf4a3f"),
}
const VISUAL_ROOT_NAME: StringName = &"VisualRoot"
const FALLBACK_HEIGHT: float = 2.2
const TEAM_MARKER_MARGIN: float = 0.22
const TEAM_BANNER_HEIGHT: float = 2.8

var entity_id: int = 0
var owner_player_id: int = 0
var definition: BuildingDefinition = null

var _progress: float = 1.0
var _constructed: bool = true
var _health: float = 1.0
var _max_health: float = 1.0
var _visual_root: Node3D = null
var _primary_model: Node3D = null
var _construction_visual: BuildingConstructionVisual = null
var _damage_visual: BuildingDamageVisual = null
var _visual_def_id: StringName = &""
var _visual_owner: int = -1
var _built: bool = false


## Creates a ghost for [param p_entity_id] already populated with [param snapshot].
static func create(p_entity_id: int, snapshot: Dictionary) -> FogBuildingGhost:
	var ghost := FogBuildingGhost.new()
	ghost.name = "FogGhost_%d" % p_entity_id
	ghost.entity_id = p_entity_id
	ghost.set_process(false)
	ghost.apply_snapshot(snapshot)
	return ghost


## Applies a captured building snapshot (definition, owner, progress, health,
## transform). Rebuilds the primitive model only when definition or owner
## changed; construction and damage visuals refresh in place otherwise.
func apply_snapshot(snapshot: Dictionary) -> void:
	if snapshot.is_empty():
		return
	var new_definition: BuildingDefinition = snapshot.get("definition") as BuildingDefinition
	var new_owner: int = int(snapshot.get("owner_player_id", 0))
	owner_player_id = new_owner
	definition = new_definition
	_progress = clampf(float(snapshot.get("construction_progress", 1.0)), 0.0, 1.0)
	_constructed = bool(snapshot.get("constructed", true))
	_max_health = maxf(float(snapshot.get("max_health", 1.0)), 0.001)
	_health = clampf(float(snapshot.get("health", _max_health)), 0.0, _max_health)
	if not _built or _visual_owner != new_owner or _visual_def_id != _definition_id():
		_build_visual()
	else:
		_refresh_visual_state()
	var captured_transform: Variant = snapshot.get("transform", null)
	if captured_transform is Transform3D:
		var target: Transform3D = captured_transform as Transform3D
		if is_inside_tree():
			global_transform = target
		else:
			transform = target


## Duck-typed building API used by [BuildingDamageVisual].
func get_health() -> float:
	return _health


func get_max_health() -> float:
	return _max_health


func is_alive() -> bool:
	return _health > 0.0


func is_constructed() -> bool:
	return _constructed


func get_construction_progress() -> float:
	return _progress


func get_definition() -> BuildingDefinition:
	return definition


func get_state() -> UnitState:
	return null


func get_footprint_radius() -> float:
	if definition == null:
		return 1.0
	return maxf(definition.get_footprint_radius(), 0.2)


func get_visual_root() -> Node3D:
	return _visual_root


func get_primary_model() -> Node3D:
	return _primary_model


func get_construction_visual() -> BuildingConstructionVisual:
	return _construction_visual


func get_damage_visual() -> BuildingDamageVisual:
	return _damage_visual


## True once the primitive model/visual tree has been built.
func is_built() -> bool:
	return _built


func _definition_id() -> StringName:
	return definition.building_id if definition != null else &""


func _build_visual() -> void:
	_clear_visual()
	if definition == null:
		return
	_visual_owner = owner_player_id
	_visual_def_id = _definition_id()
	_visual_root = Node3D.new()
	_visual_root.name = String(VISUAL_ROOT_NAME)
	add_child(_visual_root)
	_primary_model = _build_model()
	_visual_root.add_child(_primary_model)
	_insert_foundation(_primary_model)
	TeamColorApplier.apply_to_model(
		_visual_root,
		TeamColors.get_team_color(owner_player_id),
		get_footprint_radius() + TEAM_MARKER_MARGIN,
		true,
		TEAM_BANNER_HEIGHT
	)
	_construction_visual = BuildingConstructionVisual.new()
	_construction_visual.name = BuildingConstructionVisual.NODE_NAME
	_visual_root.add_child(_construction_visual)
	_construction_visual.configure(_primary_model, definition)
	_damage_visual = BuildingDamageVisual.attach(self)
	if _damage_visual != null:
		_damage_visual.set_auto_process(false)
	_built = true
	_refresh_visual_state()


func _clear_visual() -> void:
	if _damage_visual != null and is_instance_valid(_damage_visual):
		_damage_visual.set_auto_process(false)
		if _damage_visual.get_parent() == self:
			remove_child(_damage_visual)
		_damage_visual.free()
	_damage_visual = null
	if _visual_root != null and is_instance_valid(_visual_root):
		if _visual_root.get_parent() == self:
			remove_child(_visual_root)
		_visual_root.free()
	_visual_root = null
	_primary_model = null
	_construction_visual = null
	_built = false


func _build_model() -> Node3D:
	var model: Node3D = PlaceholderModelFactory.build_model(definition.model_key)
	if model != null:
		return model
	var box := BoxMesh.new()
	var footprint: Vector2 = definition.footprint
	if not is_finite(footprint.x) or footprint.x <= 0.0:
		footprint.x = 2.2
	if not is_finite(footprint.y) or footprint.y <= 0.0:
		footprint.y = 2.2
	var height: float = FALLBACK_HEIGHT
	box.size = Vector3(footprint.x * 0.8, height, footprint.y * 0.8)
	var material := StandardMaterial3D.new()
	material.albedo_color = FALLBACK_COLORS.get(owner_player_id, Color("#8a8a8a")) as Color
	var instance := MeshInstance3D.new()
	instance.name = "FallbackVisual"
	instance.mesh = box
	instance.material_override = material
	instance.position = Vector3(0.0, height * 0.5, 0.0)
	return instance


func _insert_foundation(model: Node3D) -> void:
	if _visual_root == null or definition == null:
		return
	if not BuildingGrounding.is_supported(definition.building_id, definition):
		return
	var bounds: AABB = BuildingGrounding.model_bounds(model) if model != null else AABB()
	var foundation: Node3D = BuildingGrounding.build_foundation(
		bounds, definition.footprint, BuildingGrounding.margin_for(definition)
	)
	if foundation == null:
		return
	_visual_root.add_child(foundation)
	_visual_root.move_child(foundation, 0)


func _refresh_visual_state() -> void:
	if not _built:
		return
	if _construction_visual != null and is_instance_valid(_construction_visual):
		_construction_visual.update_state(_progress, _constructed)
	if _damage_visual != null and is_instance_valid(_damage_visual):
		# configure() re-reads health/construction and refreshes decor/burning
		# without enabling per-frame processing (set_auto_process(false) below).
		_damage_visual.configure(self)
		_damage_visual.set_auto_process(false)
