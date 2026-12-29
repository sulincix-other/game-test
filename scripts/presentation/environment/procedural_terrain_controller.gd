class_name ProceduralTerrainController
extends Node3D
## Presentation-only terrain controller attached to TestValleyMap after build.
## Owns the procedural grass/rock ground cover and the draped building ground
## patches. It reads the sibling SkirmishWorld building list through its public
## read-only query, polls a lightweight fingerprint on a 0.35 s timer (no
## per-frame instance loops) and never mutates gameplay state.

const PATCH_SCALE: float = 1.60
const PATCH_MARGIN: float = 0.80
const POLL_INTERVAL: float = 0.35
const PATCH_SKIP_IDS: Array[StringName] = [
	&"building.campfire", &"building.ditch", &"building.wooden_bridge",
]

var _map: Node3D = null
var _definition: MapDefinition = null
var _cover: ProceduralGroundCover = null
var _patches: BuildingGroundPatches = null
var _batcher: EnvironmentResourceBatcher = null
var _timer: Timer = null
var _world: Node = null
var _fingerprint: String = ""
var _sync_count: int = 0
var _last_building_count: int = 0
var _last_patch_count: int = 0


## Attaches and builds cover + patches for [param map]'s definition. Safe to
## call again on an existing controller (rebuilds presentation state).
func configure(map: Node3D, definition: MapDefinition, quality: int = -1) -> void:
	_map = map
	_definition = definition
	_ensure_children()
	_cover.build(map, definition, quality)
	_patches.configure(definition, ValleyGround.resolve_biome(definition))
	if _batcher != null:
		_batcher.clear()
	_world = null
	_fingerprint = ""
	_poll_world()


func get_diagnostics() -> Dictionary:
	var out: Dictionary = {
		"controller": "ProceduralTerrainController",
		"world_found": _world != null and is_instance_valid(_world) and _world.is_inside_tree(),
		"sync_count": _sync_count,
		"building_count": _last_building_count,
	}
	if _cover != null:
		var cover: Dictionary = _cover.get_diagnostics()
		cover["node_path"] = String(_cover.get_path()) if _cover.is_inside_tree() else String(_cover.name)
		out["cover"] = cover
	if _patches != null:
		out["patches"] = _patches.get_diagnostics()
	if _batcher != null:
		out["resource_batcher"] = _batcher.get_diagnostics()
	return out


func _ready() -> void:
	_ensure_children()
	# If the world node appears after configure(), the timer picks it up.


func _ensure_children() -> void:
	if _cover == null:
		_cover = ProceduralGroundCover.new()
		_cover.name = "GroundCover"
		add_child(_cover)
	if _patches == null:
		_patches = BuildingGroundPatches.new()
		_patches.name = "BuildingGroundPatches"
		add_child(_patches)
	if _batcher == null:
		_batcher = EnvironmentResourceBatcher.new()
		_batcher.name = "ResourceVisualBatches"
		add_child(_batcher)
	if _timer == null:
		_timer = Timer.new()
		_timer.name = "BuildingPollTimer"
		_timer.wait_time = POLL_INTERVAL
		_timer.one_shot = false
		_timer.autostart = true
		_timer.timeout.connect(_poll_world)
		add_child(_timer)


func _resolve_world() -> Node:
	if _world != null and is_instance_valid(_world) and _world.is_inside_tree():
		return _world
	# The controller lives under TestValleyMap; SkirmishWorld is its parent's
	# sibling, so search each ancestor scope for the read-only world node.
	var scope: Node = get_parent()
	while scope != null:
		var sibling: Node = scope.get_node_or_null(^"SkirmishWorld")
		if sibling != null and sibling.has_method("get_alive_entities_by_owner"):
			return sibling
		scope = scope.get_parent()
	return null


func _poll_world() -> void:
	if _definition == null or _cover == null or _patches == null:
		return
	_world = _resolve_world()
	if _world == null:
		return
	if _batcher != null:
		_batcher.sync(_world)
	var raw: Variant = _world.call("get_alive_entities_by_owner")
	if not (raw is Dictionary):
		return
	var grouped: Dictionary = raw as Dictionary
	var buildings_by_owner: Dictionary = grouped.get("buildings", {}) as Dictionary
	var descriptors: Array[Dictionary] = []
	var fp_parts: PackedStringArray = PackedStringArray()
	for owner_key: Variant in buildings_by_owner.keys():
		var list: Variant = buildings_by_owner[owner_key]
		if not (list is Array):
			continue
		for entity: Variant in (list as Array):
			if entity == null or not is_instance_valid(entity):
				continue
			var building: Object = entity as Object
			if not building.has_method("get_footprint_half_extents"):
				continue
			if building.has_method("is_alive") and not bool(building.call("is_alive")):
				continue
			var desc: Dictionary = _describe_building(building)
			if desc.is_empty():
				continue
			descriptors.append(desc)
			fp_parts.append("%d:%.2f:%.2f:%.2f" % [int(desc["id"]), float(desc["x"]), float(desc["z"]), float(desc["yaw"])])
	fp_parts.sort()
	var fingerprint: String = "|".join(fp_parts)
	_last_building_count = descriptors.size()
	if fingerprint == _fingerprint:
		return
	_fingerprint = fingerprint
	_sync_count += 1
	_patches.sync(descriptors)
	_cover.sync_building_masks(descriptors)
	_last_patch_count = int((_patches.get_diagnostics() as Dictionary).get("active_patches", 0))


func _describe_building(building: Object) -> Dictionary:
	var node3d: Node3D = building as Node3D
	if node3d == null:
		return {}
	var half: Vector2 = Vector2(1.1, 1.1)
	if building.has_method("get_footprint_half_extents"):
		var raw_half: Variant = building.call("get_footprint_half_extents")
		if raw_half is Vector2:
			half = raw_half as Vector2
	var pos: Vector3 = node3d.global_position
	var yaw: float = 0.0
	if building.has_method("get_yaw"):
		yaw = float(building.call("get_yaw"))
	else:
		yaw = node3d.rotation.y
	var def: Variant = building.get("definition")
	var patch: bool = true
	var entity_id: int = 0
	if building.has_method("get_instance_id"):
		entity_id = int(node3d.get_instance_id())
	if building.get("entity_id") != null:
		entity_id = int(building.get("entity_id"))
	if def != null and def is Object:
		var def_obj: Object = def as Object
		var raw_bid: Variant = def_obj.get("building_id")
		var bid: StringName = StringName(raw_bid) if raw_bid != null else &""
		if PATCH_SKIP_IDS.has(bid):
			patch = false
		if def_obj.get("requires_water") != null and bool(def_obj.get("requires_water")):
			patch = false
		if def_obj.has_method("is_field") and bool(def_obj.call("is_field")):
			patch = false
	var hx: float = maxf(half.x, 0.5) * PATCH_SCALE + PATCH_MARGIN
	var hz: float = maxf(half.y, 0.5) * PATCH_SCALE + PATCH_MARGIN
	return {
		"id": entity_id,
		"x": pos.x,
		"z": pos.z,
		"yaw": yaw,
		"hx": hx,
		"hz": hz,
		"patch": patch,
	}
