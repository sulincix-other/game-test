class_name SkirmishCarryIndicators
extends Node3D
## Presentation-only world-space inventory badges above own Workers that carry
## resources: a small resource-tinted crate (BoxMesh) with a billboarded Label3D
## ("7 wood"). One pooled badge per carrying worker entity id.
##
## Managed by SkirmishMatch: [method refresh] reads the authoritative unit
## state every HUD tick without mutating it; [method _process] only bobs the
## visible badges. Gameplay code never reads these nodes.

const HEIGHT_OFFSET: float = 1.95
const CRATE_SIZE: Vector3 = Vector3(0.26, 0.26, 0.26)
const LABEL_OFFSET: float = 0.3
const LABEL_PIXEL_SIZE: float = 0.0055
const LABEL_FONT_SIZE: int = 44
const LABEL_OUTLINE_SIZE: int = 12
const BOB_AMPLITUDE: float = 0.06
const BOB_SPEED: float = 2.6
const BOB_STEP_INTERVAL: float = 1.0 / 30.0
const MAX_POOLED: int = 64

var _world: Node3D = null
var _player_id: int = 1
## worker entity_id -> {root, crate, label, material, text, base, phase}
var _entries: Dictionary = {}
var _visible_ids: Array[int] = []
var _visible_entries: Array[Dictionary] = []
var _elapsed: float = 0.0
var _bob_accumulator: float = BOB_STEP_INTERVAL


func configure(world: Node3D, player_id: int = 1) -> void:
	_world = world if world != null and is_instance_valid(world) else null
	_player_id = player_id
	clear_all()


## Clears every pooled badge (used on reconfigure / match end).
func clear_all() -> void:
	for worker_id: int in _entries.keys():
		var entry: Dictionary = _entries[worker_id] as Dictionary
		var root: Node3D = entry.get("root") as Node3D
		if root != null and is_instance_valid(root):
			root.queue_free()
	_entries.clear()
	_visible_ids.clear()
	_visible_entries.clear()
	_bob_accumulator = BOB_STEP_INTERVAL


## Rebuilds visible badges from the authoritative own units. Returns the number
## of workers currently showing a badge.
func refresh() -> int:
	var seen: Dictionary = {}
	if _world != null and is_instance_valid(_world) and _world.has_method("get_units"):
		var raw: Variant = _world.call("get_units", _player_id)
		if raw is Array:
			for unit: Variant in raw as Array:
				if not _is_carrying_worker(unit):
					continue
				var worker_id: int = int(unit.get("entity_id"))
				var kind: StringName = StringName(str(unit.call("get_carried_kind")))
				var amount: int = int(unit.call("get_carried_amount"))
				var unit_node: Node3D = unit as Node3D
				seen[worker_id] = true
				_update_entry(worker_id, unit_node, kind, amount)
	for worker_id: int in _entries.keys():
		if seen.has(worker_id):
			continue
		var entry: Dictionary = _entries[worker_id] as Dictionary
		var root: Node3D = entry.get("root") as Node3D
		if root != null and is_instance_valid(root) and root.visible:
			root.visible = false
	_visible_ids.clear()
	for worker_id: int in seen.keys():
		_visible_ids.append(int(worker_id))
	_visible_ids.sort()
	_visible_entries.clear()
	for worker_id: int in _visible_ids:
		_visible_entries.append(_entries[worker_id] as Dictionary)
	return _visible_ids.size()


## Number of badges currently visible.
func get_indicator_count() -> int:
	return _visible_ids.size()


## Worker entity ids that currently show a badge (sorted).
func get_indicator_worker_ids() -> Array[int]:
	return _visible_ids.duplicate()


## Badge text for [param worker_id] ("7 wood"), "" when no badge is pooled.
func get_indicator_text(worker_id: int) -> String:
	var entry: Dictionary = _entries.get(worker_id, {}) as Dictionary
	return str(entry.get("text", ""))


## World-space position of the badge root for [param worker_id] (Vector3.INF when absent).
func get_indicator_position(worker_id: int) -> Vector3:
	var entry: Dictionary = _entries.get(worker_id, {}) as Dictionary
	var root: Node3D = entry.get("root") as Node3D
	if root == null or not is_instance_valid(root):
		return Vector3.INF
	return root.global_position


func has_indicator(worker_id: int) -> bool:
	return _visible_ids.has(worker_id)


func _process(delta: float) -> void:
	if _visible_entries.is_empty() or delta <= 0.0:
		return
	_elapsed += delta
	_bob_accumulator += delta
	if _bob_accumulator < BOB_STEP_INTERVAL:
		return
	_bob_accumulator = fmod(_bob_accumulator, BOB_STEP_INTERVAL)
	for entry: Dictionary in _visible_entries:
		var root: Node3D = entry.get("root") as Node3D
		if root == null or not is_instance_valid(root) or not root.visible:
			continue
		var base: Vector3 = entry.get("base", Vector3.ZERO) as Vector3
		var phase: float = float(entry.get("phase", 0.0))
		root.global_position = base + Vector3(0.0, sin(_elapsed * BOB_SPEED + phase) * BOB_AMPLITUDE, 0.0)


func _update_entry(worker_id: int, unit_node: Node3D, kind: StringName, amount: int) -> void:
	var entry: Dictionary = _entries.get(worker_id, {}) as Dictionary
	if entry.is_empty():
		if _entries.size() >= MAX_POOLED:
			_prune_hidden_entry()
		entry = _create_entry(worker_id)
		_entries[worker_id] = entry
	var root: Node3D = entry.get("root") as Node3D
	if root == null or not is_instance_valid(root):
		return
	var base: Vector3 = unit_node.global_position + Vector3(0.0, HEIGHT_OFFSET, 0.0)
	entry["base"] = base
	root.global_position = base
	root.visible = true
	var text: String = SkirmishOrderRouter.format_carrying_badge(kind, amount)
	if text != str(entry.get("text", "")):
		entry["text"] = text
		(entry.get("label") as Label3D).text = text
		var tint: Color = SkirmishOrderRouter.resource_kind_color(kind)
		var material: StandardMaterial3D = entry.get("material") as StandardMaterial3D
		if material != null:
			material.albedo_color = tint
			material.emission = tint * 0.35
		(entry.get("label") as Label3D).modulate = tint.lightened(0.35)


func _create_entry(worker_id: int) -> Dictionary:
	var root := Node3D.new()
	root.name = "CarryBadge_%d" % worker_id
	add_child(root)
	var crate := MeshInstance3D.new()
	crate.name = "Crate"
	var mesh := BoxMesh.new()
	mesh.size = CRATE_SIZE
	crate.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.85, 0.85, 0.85)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.emission_enabled = true
	crate.material_override = material
	crate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(crate)
	var label := Label3D.new()
	label.name = "Amount"
	label.text = ""
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = false
	label.pixel_size = LABEL_PIXEL_SIZE
	label.font_size = LABEL_FONT_SIZE
	label.outline_size = LABEL_OUTLINE_SIZE
	label.outline_modulate = Color(0.06, 0.06, 0.08, 0.95)
	label.modulate = Color(0.95, 0.95, 0.9)
	label.outline_render_priority = 0
	label.position = Vector3(0.0, LABEL_OFFSET, 0.0)
	root.add_child(label)
	root.visible = false
	return {
		"root": root,
		"crate": crate,
		"label": label,
		"material": material,
		"text": "",
		"base": Vector3.ZERO,
		"phase": float(worker_id % 17) * 0.37,
	}


func _prune_hidden_entry() -> void:
	for worker_id: int in _entries.keys():
		if _visible_ids.has(int(worker_id)):
			continue
		var entry: Dictionary = _entries[worker_id] as Dictionary
		var root: Node3D = entry.get("root") as Node3D
		if root != null and is_instance_valid(root):
			root.queue_free()
		_entries.erase(worker_id)
		return


static func _is_carrying_worker(unit: Variant) -> bool:
	if unit == null or typeof(unit) != TYPE_OBJECT or not is_instance_valid(unit):
		return false
	if not (unit is Node3D):
		return false
	if not unit.has_method("is_worker") or not bool(unit.call("is_worker")):
		return false
	if unit.has_method("is_alive") and not bool(unit.call("is_alive")):
		return false
	if not unit.has_method("get_carried_amount") or not unit.has_method("get_carried_kind"):
		return false
	if int(unit.call("get_carried_amount")) <= 0:
		return false
	return StringName(str(unit.call("get_carried_kind"))) != &""
