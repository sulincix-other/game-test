class_name IncomeAuraVisualLayer
extends Node3D
## Selection-only world-space Field aura rings for own completed Farms/Mills.
##
## Hidden by default. Selecting an own living completed Farm or Mill draws its
## data-authored Field aura ring (`income_field_aura_radius`, 8 m) and marks
## every own living completed Field inside that radius with a gold ring + check
## glyph. Overlapping auras share one field highlight (its metadata records
## every anchor) while Farm rings are single gold rings and Mill rings are
## amber double rings so overlapping auras stay distinguishable.
##
## Presentation-only: reads building records/definitions, never mutates
## gameplay state and never creates physics bodies/colliders.

const NODE_NAME: String = "IncomeAuraVisualLayer"
const FARM_COLOR: Color = Color("#f4d35e")
const MILL_COLOR: Color = Color("#ff8a2b")
const FIELD_HIGHLIGHT_COLOR: Color = Color("#ffe27a")
const RING_THICKNESS: float = 0.16
const MILL_INNER_RING_OFFSET: float = 0.42
const MILL_INNER_THICKNESS: float = 0.10
const RING_Y: float = 0.075
const RING_ALPHA: float = 0.62
const MILL_RING_ALPHA: float = 0.90
const RING_SEGMENTS: int = 56
const RING_SIDES: int = 6
const FIELD_RING_RADIUS: float = 1.0
const FIELD_RING_THICKNESS: float = 0.13
const FIELD_RING_Y: float = 0.085
const FIELD_CHECK_SCALE: float = 1.25
const FIELD_CHECK_Y: float = 1.65
const FIELD_BEAM_HEIGHT: float = 1.45
const FIELD_BEAM_ALPHA: float = 0.22
const FARM_ID: StringName = &"building.farm"
const MILL_ID: StringName = &"building.mill"

var _anchors: Dictionary = {}
var _fields: Dictionary = {}
var _visible_anchor_ids: Array[int] = []
var _signature: String = ""
var _rebuild_count: int = 0
var _sync_count: int = 0
var _cleared_count: int = 0


func _init() -> void:
	name = NODE_NAME
	visible = false
	set_process(false)


## Convenience glue for the match scene: reads own buildings from [param world]
## via `get_buildings(local_player_id)` and reconciles selection visuals.
func sync_from_world(world: Variant, selected_entities: Array, local_player_id: int) -> void:
	var buildings: Array = []
	if world != null and is_instance_valid(world) and world.has_method("get_buildings"):
		var raw: Variant = world.call("get_buildings", local_player_id)
		if raw is Array:
			buildings = raw as Array
	sync_selection(selected_entities, local_player_id, buildings)


## Reconciles rings/highlights with the local selection and own building list.
func sync_selection(selected_entities: Array, local_player_id: int, buildings: Array = []) -> void:
	_sync_count += 1
	var anchors: Array[Dictionary] = []
	var seen: Dictionary = {}
	for raw_entity: Variant in selected_entities:
		var facts: Dictionary = building_facts(raw_entity)
		if facts.is_empty():
			continue
		if not _qualifies_as_anchor(facts, local_player_id):
			continue
		var anchor_id: int = int(facts["entity_id"])
		if seen.has(anchor_id):
			continue
		seen[anchor_id] = true
		anchors.append(facts)
	anchors.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["entity_id"]) < int(b["entity_id"])
	)
	if anchors.is_empty():
		_clear_all(true)
		return
	var own_fields: Array[Dictionary] = []
	for raw_building: Variant in buildings:
		var facts: Dictionary = building_facts(raw_building)
		if facts.is_empty():
			continue
		if not _qualifies_as_field(facts, local_player_id):
			continue
		own_fields.append(facts)
	own_fields.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["entity_id"]) < int(b["entity_id"])
	)
	var anchor_entries: Dictionary = {}
	var ordered_anchor_ids: Array[int] = []
	for anchor: Dictionary in anchors:
		var anchor_id: int = int(anchor["entity_id"])
		var radius: float = float(anchor["radius"])
		var anchor_pos: Vector3 = anchor["position"] as Vector3
		var field_ids: Array[int] = []
		for field: Dictionary in own_fields:
			var field_id: int = int(field["entity_id"])
			if field_id == anchor_id:
				continue
			var field_pos: Vector3 = field["position"] as Vector3
			var dx: float = field_pos.x - anchor_pos.x
			var dz: float = field_pos.z - anchor_pos.z
			if dx * dx + dz * dz <= radius * radius + 0.0001:
				field_ids.append(field_id)
		anchor_entries[anchor_id] = {
			"entity_id": anchor_id, "building_id": anchor["building_id"],
			"position": anchor_pos, "radius": radius,
			"is_mill": anchor["building_id"] == MILL_ID, "field_ids": field_ids,
		}
		ordered_anchor_ids.append(anchor_id)
	var field_entries: Dictionary = {}
	var ordered_field_ids: Array[int] = []
	for field: Dictionary in own_fields:
		var field_id: int = int(field["entity_id"])
		var anchor_ids: Array[int] = []
		for anchor_id: int in ordered_anchor_ids:
			var entry: Dictionary = anchor_entries[anchor_id] as Dictionary
			if (entry["field_ids"] as Array[int]).has(field_id):
				anchor_ids.append(anchor_id)
		if anchor_ids.is_empty():
			continue
		field_entries[field_id] = {
			"entity_id": field_id, "position": field["position"] as Vector3,
			"anchor_ids": anchor_ids,
		}
		ordered_field_ids.append(field_id)
	_visible_anchor_ids = ordered_anchor_ids.duplicate()
	var new_signature: String = _build_signature(ordered_anchor_ids, anchor_entries, ordered_field_ids, field_entries)
	if new_signature == _signature:
		_apply_visibility_state()
		return
	_signature = new_signature
	_clear_nodes_only()
	_anchors = anchor_entries
	_fields = field_entries
	_rebuild_visuals(ordered_anchor_ids, ordered_field_ids)


## Hides and frees every ring/highlight (deselect, match teardown).
func clear() -> void:
	_clear_all(true)


## True when at least one aura ring is shown.
func has_visible_auras() -> bool:
	return visible and not _anchors.is_empty()


func get_ring_count() -> int:
	return _anchors.size()


func get_anchor_ids() -> Array[int]:
	return _visible_anchor_ids.duplicate()


func get_field_highlight_count() -> int:
	return _fields.size()


func get_highlighted_field_ids() -> Array[int]:
	var ids: Array[int] = []
	for raw_key: Variant in _fields.keys():
		ids.append(int(raw_key))
	ids.sort()
	return ids


## Field ids inside [param anchor_id]'s aura (matches world Field aura count).
func get_highlighted_field_ids_for(anchor_id: int) -> Array[int]:
	var entry: Dictionary = _anchors.get(anchor_id, {}) as Dictionary
	if entry.is_empty():
		return []
	var ids: Array[int] = (entry.get("field_ids", []) as Array[int]).duplicate()
	ids.sort()
	return ids


func has_ring(entity_id: int) -> bool:
	return _anchors.has(entity_id)


func has_field_highlight(field_id: int) -> bool:
	return _fields.has(field_id)


## Anchor entity ids whose aura counts [param field_id] (sorted; empty if none).
func get_field_highlight_anchor_ids(field_id: int) -> Array[int]:
	var entry: Dictionary = _fields.get(field_id, {}) as Dictionary
	if entry.is_empty():
		return []
	var ids: Array[int] = (entry.get("anchor_ids", []) as Array[int]).duplicate()
	ids.sort()
	return ids


func get_field_highlight_position(field_id: int) -> Vector3:
	var entry: Dictionary = _fields.get(field_id, {}) as Dictionary
	if entry.is_empty():
		return Vector3.INF
	return entry["position"] as Vector3


func get_ring_node(entity_id: int) -> MeshInstance3D:
	var raw: Variant = _anchors.get(entity_id, {})
	if not (raw is Dictionary):
		return null
	var node: Variant = (raw as Dictionary).get("node", null)
	if node is MeshInstance3D and is_instance_valid(node as MeshInstance3D):
		return node as MeshInstance3D
	return null


func get_ring_radius(entity_id: int) -> float:
	var node: MeshInstance3D = get_ring_node(entity_id)
	if node == null or not (node.mesh is TorusMesh):
		return 0.0
	return (node.mesh as TorusMesh).outer_radius


func get_ring_color(entity_id: int) -> Color:
	var node: MeshInstance3D = get_ring_node(entity_id)
	if node == null:
		return Color(0.0, 0.0, 0.0, 0.0)
	var material: StandardMaterial3D = node.material_override as StandardMaterial3D
	return material.albedo_color if material != null else Color(0.0, 0.0, 0.0, 0.0)


func get_ring_position(entity_id: int) -> Vector3:
	var node: MeshInstance3D = get_ring_node(entity_id)
	return node.position if node != null else Vector3.INF


func is_mill_ring(entity_id: int) -> bool:
	var raw: Variant = _anchors.get(entity_id, {})
	if not (raw is Dictionary):
		return false
	return bool((raw as Dictionary).get("is_mill", false))


func has_mill_inner_ring(entity_id: int) -> bool:
	var node: MeshInstance3D = get_ring_node(entity_id)
	if node == null:
		return false
	var inner: MeshInstance3D = node.get_node_or_null("MillInnerRing") as MeshInstance3D
	return inner != null and inner.visible


func get_field_highlight_node(field_id: int) -> Node3D:
	var raw: Variant = _fields.get(field_id, {})
	if not (raw is Dictionary):
		return null
	var node: Variant = (raw as Dictionary).get("node", null)
	if node is Node3D and is_instance_valid(node as Node3D):
		return node as Node3D
	return null


func get_field_check_node(field_id: int) -> MeshInstance3D:
	var node: Node3D = get_field_highlight_node(field_id)
	return node.get_node_or_null("FieldCheck") as MeshInstance3D if node != null else null


func get_sync_count() -> int:
	return _sync_count


func get_rebuild_count() -> int:
	return _rebuild_count


func get_cleared_count() -> int:
	return _cleared_count


## Reads runtime building facts from a BuildingEntity or a plain record dict.
func building_facts(raw: Variant) -> Dictionary:
	if raw == null:
		return {}
	var entity_id: int = 0
	var owner_id: int = 0
	var def: Variant = null
	var pos := Vector3.ZERO
	var alive: bool = true
	var constructed: bool = true
	if raw is Object and is_instance_valid(raw as Object):
		var obj: Object = raw as Object
		var raw_id: Variant = obj.get("entity_id")
		if not (raw_id is int or raw_id is float):
			return {}
		entity_id = int(raw_id)
		var raw_owner: Variant = obj.get("owner_player_id")
		if raw_owner is int or raw_owner is float:
			owner_id = int(raw_owner)
		if obj is Node3D:
			pos = (obj as Node3D).global_position
		elif obj.has_method("get_position"):
			pos = obj.call("get_position") as Vector3
		if obj.has_method("get_definition"):
			def = obj.call("get_definition")
		elif obj.get("definition") != null:
			def = obj.get("definition")
		if obj.has_method("is_alive"):
			alive = bool(obj.call("is_alive"))
		elif obj.get("alive") != null:
			alive = bool(obj.get("alive"))
		if obj.has_method("is_constructed"):
			constructed = bool(obj.call("is_constructed"))
		elif obj.get("constructed") != null:
			constructed = bool(obj.get("constructed"))
	elif raw is Dictionary:
		var record: Dictionary = raw as Dictionary
		entity_id = int(record.get("entity_id", 0))
		owner_id = int(record.get("owner_player_id", record.get("owner_id", 0)))
		var raw_pos: Variant = record.get("position", null)
		if raw_pos is Vector3:
			pos = raw_pos as Vector3
		elif raw_pos is Vector2:
			pos = Vector3((raw_pos as Vector2).x, 0.0, (raw_pos as Vector2).y)
		def = record.get("definition", null)
		alive = bool(record.get("alive", true))
		constructed = bool(record.get("constructed", true))
	else:
		return {}
	if entity_id <= 0 or def == null:
		return {}
	var building_id: StringName = &""
	var radius: float = 0.0
	var is_field: bool = false
	var is_field_aura: bool = false
	if def is BuildingDefinition:
		var bdef: BuildingDefinition = def as BuildingDefinition
		building_id = bdef.building_id
		radius = bdef.income_field_aura_radius if is_finite(bdef.income_field_aura_radius) else 0.0
		is_field = bdef.is_field()
		is_field_aura = bdef.income_condition_kind == PassiveIncomeRules.KIND_FIELD_AURA
	elif def is Object:
		var dobj: Object = def as Object
		building_id = StringName(str(dobj.get("building_id")))
		var raw_radius: Variant = dobj.get("income_field_aura_radius")
		if raw_radius is float or raw_radius is int:
			radius = float(raw_radius)
		if dobj.has_method("is_field"):
			is_field = bool(dobj.call("is_field"))
		var cond: Variant = dobj.get("income_condition_kind")
		is_field_aura = StringName(str(cond)) == PassiveIncomeRules.KIND_FIELD_AURA
	return {
		"entity_id": entity_id, "owner_player_id": owner_id, "position": pos,
		"building_id": building_id, "definition": def, "alive": alive,
		"constructed": constructed, "radius": radius, "is_field": is_field,
		"is_field_aura": is_field_aura,
	}


## Effective aura radius for [param definition] (0 when not a Field-aura
## building). Reads data-authored `income_field_aura_radius`.
static func resolve_aura_radius(definition: Variant) -> float:
	if definition == null:
		return 0.0
	var radius: float = 0.0
	var field_aura: bool = false
	if definition is BuildingDefinition:
		var bdef: BuildingDefinition = definition as BuildingDefinition
		radius = bdef.income_field_aura_radius
		field_aura = bdef.income_condition_kind == PassiveIncomeRules.KIND_FIELD_AURA
	elif definition is Object:
		var obj: Object = definition as Object
		var raw_radius: Variant = obj.get("income_field_aura_radius")
		if raw_radius is float or raw_radius is int:
			radius = float(raw_radius)
		var cond: Variant = obj.get("income_condition_kind")
		field_aura = StringName(str(cond)) == PassiveIncomeRules.KIND_FIELD_AURA
	if not field_aura or not is_finite(radius) or radius <= 0.0:
		return 0.0
	return radius


func _qualifies_as_anchor(facts: Dictionary, local_player_id: int) -> bool:
	if local_player_id <= 0 or int(facts.get("owner_player_id", 0)) != local_player_id:
		return false
	if not bool(facts.get("alive", false)) or not bool(facts.get("constructed", false)):
		return false
	if not bool(facts.get("is_field_aura", false)):
		return false
	var radius: float = float(facts.get("radius", 0.0))
	return is_finite(radius) and radius > 0.0


func _qualifies_as_field(facts: Dictionary, local_player_id: int) -> bool:
	if local_player_id <= 0 or int(facts.get("owner_player_id", 0)) != local_player_id:
		return false
	if not bool(facts.get("alive", false)) or not bool(facts.get("constructed", false)):
		return false
	return bool(facts.get("is_field", false))


func _build_signature(
	anchor_ids: Array[int], anchor_entries: Dictionary,
	field_ids: Array[int], field_entries: Dictionary
) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for anchor_id: int in anchor_ids:
		var anchor: Dictionary = anchor_entries[anchor_id] as Dictionary
		var pos: Vector3 = anchor["position"] as Vector3
		parts.append("a%d:%s:%.2f:%.2f:%.2f:%s" % [
			anchor_id, str(anchor["building_id"]), pos.x, pos.z, float(anchor["radius"]),
			str(anchor["field_ids"]),
		])
	for field_id: int in field_ids:
		var field: Dictionary = field_entries[field_id] as Dictionary
		var pos: Vector3 = field["position"] as Vector3
		parts.append("f%d:%.2f:%.2f:%s" % [field_id, pos.x, pos.z, str(field["anchor_ids"])])
	return "|".join(parts)


func _rebuild_visuals(ordered_anchor_ids: Array[int], ordered_field_ids: Array[int]) -> void:
	for anchor_id: int in ordered_anchor_ids:
		var anchor: Dictionary = _anchors[anchor_id] as Dictionary
		var radius: float = maxf(float(anchor["radius"]), 0.5)
		var is_mill: bool = bool(anchor["is_mill"])
		var color: Color = MILL_COLOR if is_mill else FARM_COLOR
		var node: MeshInstance3D = _build_ring_node(anchor_id, radius, color, is_mill)
		var pos: Vector3 = anchor["position"] as Vector3
		node.position = Vector3(pos.x, RING_Y, pos.z)
		add_child(node)
		anchor["node"] = node
		_rebuild_count += 1
	for field_id: int in ordered_field_ids:
		var field: Dictionary = _fields[field_id] as Dictionary
		var node: Node3D = _build_field_highlight(field_id, field["anchor_ids"] as Array[int])
		var pos: Vector3 = field["position"] as Vector3
		node.position = Vector3(pos.x, 0.0, pos.z)
		add_child(node)
		field["node"] = node
	_apply_visibility_state()


func _build_ring_node(anchor_id: int, radius: float, color: Color, is_mill: bool) -> MeshInstance3D:
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(radius - (RING_THICKNESS * (1.5 if is_mill else 1.0)), 0.05)
	torus.outer_radius = radius
	torus.rings = RING_SEGMENTS
	torus.ring_segments = RING_SIDES
	var material := _make_emissive_material(color, MILL_RING_ALPHA if is_mill else RING_ALPHA, 0.55)
	var instance := MeshInstance3D.new()
	instance.name = "IncomeAuraRing_%d" % anchor_id
	instance.mesh = torus
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.set_meta(&"ring_entity_id", anchor_id)
	instance.set_meta(&"is_mill", is_mill)
	instance.set_meta(&"radius", radius)
	if is_mill:
		var inner_mesh := TorusMesh.new()
		inner_mesh.inner_radius = maxf(radius - MILL_INNER_RING_OFFSET - MILL_INNER_THICKNESS, 0.05)
		inner_mesh.outer_radius = maxf(radius - MILL_INNER_RING_OFFSET, 0.06)
		inner_mesh.rings = RING_SEGMENTS
		inner_mesh.ring_segments = RING_SIDES
		var inner := MeshInstance3D.new()
		inner.name = "MillInnerRing"
		inner.mesh = inner_mesh
		inner.material_override = _make_emissive_material(color.lightened(0.18), 0.86, 0.55)
		inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inner.position = Vector3(0.0, 0.004, 0.0)
		instance.add_child(inner)
		instance.set_meta(&"has_mill_inner_ring", true)
	return instance


func _build_field_highlight(field_id: int, anchor_ids: Array[int]) -> Node3D:
	var root := Node3D.new()
	root.name = "IncomeFieldHighlight_%d" % field_id
	root.set_meta(&"field_entity_id", field_id)
	root.set_meta(&"anchor_ids", anchor_ids.duplicate())
	var ring := TorusMesh.new()
	ring.inner_radius = maxf(FIELD_RING_RADIUS - FIELD_RING_THICKNESS, 0.05)
	ring.outer_radius = FIELD_RING_RADIUS
	ring.rings = 36
	ring.ring_segments = 6
	var ring_node := MeshInstance3D.new()
	ring_node.name = "FieldRing"
	ring_node.mesh = ring
	ring_node.position = Vector3(0.0, FIELD_RING_Y, 0.0)
	ring_node.material_override = _make_emissive_material(FIELD_HIGHLIGHT_COLOR, 0.9, 0.6)
	ring_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring_node)
	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = FIELD_RING_RADIUS - 0.12
	disc_mesh.bottom_radius = FIELD_RING_RADIUS - 0.12
	disc_mesh.height = 0.015
	disc_mesh.radial_segments = 24
	disc_mesh.rings = 0
	var disc := MeshInstance3D.new()
	disc.name = "FieldGlowDisc"
	disc.mesh = disc_mesh
	disc.position = Vector3(0.0, FIELD_RING_Y - 0.02, 0.0)
	disc.material_override = _make_emissive_material(FIELD_HIGHLIGHT_COLOR, 0.16, 0.25)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(disc)
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 0.035
	beam_mesh.bottom_radius = 0.16
	beam_mesh.height = FIELD_BEAM_HEIGHT
	beam_mesh.radial_segments = 6
	beam_mesh.rings = 0
	var beam := MeshInstance3D.new()
	beam.name = "FieldBeam"
	beam.mesh = beam_mesh
	beam.position = Vector3(0.0, FIELD_BEAM_HEIGHT * 0.5, 0.0)
	beam.material_override = _make_emissive_material(FIELD_HIGHLIGHT_COLOR, FIELD_BEAM_ALPHA, 0.4)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(beam)
	var check := MeshInstance3D.new()
	check.name = "FieldCheck"
	check.mesh = AccessibilityCueKit.get_validity_glyph_mesh(true)
	check.position = Vector3(0.0, FIELD_CHECK_Y, 0.0)
	check.scale = Vector3.ONE * FIELD_CHECK_SCALE
	check.material_override = AccessibilityCueKit.get_cue_material(FIELD_HIGHLIGHT_COLOR, 0.75)
	check.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(check)
	return root


static func _make_emissive_material(color: Color, alpha: float, emission: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color.r, color.g, color.b, alpha)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.emission_enabled = true
	material.emission = color * 0.55
	material.emission_energy_multiplier = emission
	return material


func _apply_visibility_state() -> void:
	visible = not _anchors.is_empty()


func _clear_all(count_cleared: bool) -> void:
	_clear_nodes_only()
	_anchors.clear()
	_fields.clear()
	_visible_anchor_ids.clear()
	_signature = ""
	if count_cleared:
		_cleared_count += 1
	visible = false


func _clear_nodes_only() -> void:
	for raw_key: Variant in _anchors.keys():
		var entry: Dictionary = _anchors[raw_key] as Dictionary
		var node: Variant = entry.get("node", null)
		if node is Node and is_instance_valid(node as Node):
			if (node as Node).get_parent() == self:
				remove_child(node as Node)
			(node as Node).queue_free()
	for raw_key: Variant in _fields.keys():
		var entry: Dictionary = _fields[raw_key] as Dictionary
		var node: Variant = entry.get("node", null)
		if node is Node and is_instance_valid(node as Node):
			if (node as Node).get_parent() == self:
				remove_child(node as Node)
			(node as Node).queue_free()
