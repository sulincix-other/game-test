class_name HandAttachmentRig
extends RefCounted
## Pure static hand-attachment rig for humanoid placeholder character models.
##
## [method apply] creates `HandAnchorLeft` / `HandAnchorRight` children under a
## model's arm pivots at the fist center and reparents the profile's weapon and
## offhand equipment groups under the matching anchor, gripped at the anchor
## origin. Every reparented equipment root carries meta
## [constant META_EQUIPMENT_ATTACHED] = true so [ProceduralAnimator] never
## double-rotates it. Models without a profile (siege, hound, ships, unknown
## keys) are a safe no-op.
##
## Public API for job-aware tool switching (B2):
## - [method apply], [method is_applied], [method get_rig_info]
## - [method get_hand_anchor]
## - [method set_tool_kind], [method set_weapon_kind], [method set_offhand_kind]
##
## Rig data lives in model meta [constant META_RIG_INFO] (a Dictionary). The rig
## never mutates non-equipment nodes and never touches gameplay state.

const META_EQUIPMENT_ATTACHED: StringName = &"equipment_attached"
const META_RIG_INFO: StringName = &"equipment_rig_info"
## Serialization-safe rig payload for PackedScene template caching: node
## references are stored as relative node paths and rebound per instance.
const META_RIG_TEMPLATE_PATHS: StringName = &"equipment_rig_info_paths"
const META_ANCHOR_SIDE: StringName = &"hand_anchor_side"
const ANCHOR_LEFT_NAME: String = "HandAnchorLeft"
const ANCHOR_RIGHT_NAME: String = "HandAnchorRight"
const GENERATED_TOOL_PREFIX: String = "JobTool_"
const HAND_BOTTOM_OFFSET: float = 0.09
const FALLBACK_HAND_Y: float = -0.63

## Per-node grip height along the node's local +Y axis (node-local units), used
## for bottom-origin props (poles, staves, banners) whose origin is the butt.
const _GRIP_Y: Dictionary = {
	&"LongSpear": 0.95, &"Halberd": 1.0, &"Pike": 1.15, &"Pitchfork": 0.85,
	&"Glaive": 0.95, &"GreatHammer": 1.0, &"Banner": 1.05, &"FellingAxe": 0.24,
	&"WarAxeLeft": 0.22, &"WarAxeRight": 0.22, &"HealingStaff": 1.05,
	&"MageStaff": 1.15, &"LadleStaff": 0.7, &"Staff": 1.0, &"OrnateStaff": 1.12,
	&"LuminarchStaff": 1.18, &"SunStaff": 1.25, &"PriestStaff": 1.08,
}


## Attaches profile equipment to [param model] for [param model_key].
## Idempotent: repeated calls return the recorded rig info without changes.
static func apply(model: Node3D, model_key: StringName) -> Dictionary:
	if model == null or not is_instance_valid(model):
		return {"applied": false, "reason": "null_model", "model_key": model_key}
	if model.has_meta(META_RIG_INFO):
		var recorded: Variant = model.get_meta(META_RIG_INFO)
		if recorded is Dictionary:
			return recorded as Dictionary
	var original_bounds: AABB = _local_bounds(model)
	var info: Dictionary = _empty_info(model_key)
	info["original_top"] = original_bounds.end.y
	var height_cap: float = 3.78 if String(model_key).begins_with("hero.") else 3.58
	info["top_limit"] = minf(original_bounds.end.y, height_cap)
	var profile: Dictionary = EquipmentProfiles.get_profile(model_key)
	if profile.is_empty():
		info["reason"] = "no_profile"
		model.set_meta(META_RIG_INFO, info)
		return info
	info["weapon_kind"] = profile["weapon_kind"]
	info["profile_weapon_kind"] = profile["weapon_kind"]
	info["offhand_kind"] = profile["offhand_kind"]
	info["profile_offhand_kind"] = profile["offhand_kind"]
	info["primary_hand"] = profile["primary_hand"]
	info["tool_bearer"] = bool(profile["tool_bearer"])
	info["profile_weapon_nodes"] = (profile["weapon_nodes"] as Array[StringName]).duplicate()
	info["profile_offhand_nodes"] = (profile["offhand_nodes"] as Array[StringName]).duplicate()
	var left_arm: Node3D = _find_arm(model, &"left")
	var right_arm: Node3D = _find_arm(model, &"right")
	if left_arm == null and right_arm == null:
		info["reason"] = "no_arm_pivots"
		model.set_meta(META_RIG_INFO, info)
		return info
	var anchors: Dictionary = {}
	var arm_bases: Dictionary = {}
	var hand_y: Dictionary = {}
	if left_arm != null:
		anchors[&"left"] = _ensure_anchor(left_arm, ANCHOR_LEFT_NAME, &"left", &"left")
		arm_bases[&"left"] = _basis_in_model(left_arm, model)
		hand_y[&"left"] = (anchors[&"left"] as Node3D).position.y
	if right_arm != null:
		anchors[&"right"] = _ensure_anchor(right_arm, ANCHOR_RIGHT_NAME, &"right", &"right")
		arm_bases[&"right"] = _basis_in_model(right_arm, model)
		hand_y[&"right"] = (anchors[&"right"] as Node3D).position.y
	info["anchors"] = anchors
	info["anchor_hand_y"] = hand_y
	info["applied"] = true
	info["reason"] = ""
	# Record early so helper calls see a consistent info dictionary.
	model.set_meta(META_RIG_INFO, info)
	var attachments: Array = []
	_attach_weapon_nodes(model, profile, anchors, arm_bases, attachments, info)
	_attach_offhand_nodes(model, profile, anchors, arm_bases, attachments, info)
	info["attachments"] = attachments
	if bool(profile["tool_bearer"]) and profile["weapon_kind"] == &"axe":
		info["tool_kind"] = &"axe"
	return info


## Returns the `HandAnchorLeft` / `HandAnchorRight` node of a rigged model, or
## null when the model has no rig or no such arm. [param side] accepts
## &"left"/&"right" (also &"l"/&"r", case-insensitive).
static func get_hand_anchor(model: Node3D, side: StringName) -> Node3D:
	var normalized: StringName = normalize_side(side)
	if model == null or not is_instance_valid(model) or normalized == &"":
		return null
	if model.has_meta(META_RIG_INFO):
		var info: Variant = model.get_meta(META_RIG_INFO)
		if info is Dictionary:
			var anchors: Variant = (info as Dictionary).get("anchors", {})
			if anchors is Dictionary:
				var anchor: Variant = (anchors as Dictionary).get(normalized)
				if is_instance_valid(anchor) and anchor is Node3D:
					return anchor as Node3D
	var fallback_name: String = ANCHOR_LEFT_NAME if normalized == &"left" else ANCHOR_RIGHT_NAME
	var found: Node = model.find_child(fallback_name, true, false)
	return found as Node3D if found is Node3D and is_instance_valid(found) else null


## True when [method apply] rigged this model (profile applied and anchors made).
static func is_applied(model: Node3D) -> bool:
	if model == null or not is_instance_valid(model) or not model.has_meta(META_RIG_INFO):
		return false
	var info: Variant = model.get_meta(META_RIG_INFO)
	return info is Dictionary and bool((info as Dictionary).get("applied", false))


## Returns the recorded rig info dictionary (never null). Unrigged models get
## `{"applied": false, "reason": "not_applied"}`.
static func get_rig_info(model: Node3D) -> Dictionary:
	if model == null or not is_instance_valid(model) or not model.has_meta(META_RIG_INFO):
		return {"applied": false, "reason": "not_applied"}
	var info: Variant = model.get_meta(META_RIG_INFO)
	if info is Dictionary:
		return info as Dictionary
	return {"applied": false, "reason": "invalid_info"}


## Snapshots [member META_RIG_INFO] with node references converted to relative
## node paths so a PackedScene can serialize it without retaining nodes from a
## previous model instance. Call [method restore_from_template] on each clone.
static func store_template_paths(model: Node3D) -> void:
	if model == null or not is_instance_valid(model) or not model.has_meta(META_RIG_INFO):
		return
	var raw_info: Variant = model.get_meta(META_RIG_INFO)
	if not (raw_info is Dictionary):
		return
	var info: Dictionary = raw_info as Dictionary
	var payload: Dictionary = info.duplicate(false)
	var anchor_paths: Dictionary = {}
	var raw_anchors: Variant = info.get("anchors", {})
	if raw_anchors is Dictionary:
		for key: Variant in (raw_anchors as Dictionary).keys():
			var value: Variant = (raw_anchors as Dictionary)[key]
			if is_instance_valid(value) and value is Node:
				anchor_paths[key] = _relative_node_path(value as Node, model)
	payload["anchors"] = anchor_paths
	var attachment_payload: Array = []
	var raw_attachments: Variant = info.get("attachments", [])
	if raw_attachments is Array:
		for entry: Variant in raw_attachments as Array:
			if not (entry is Dictionary):
				continue
			var record: Dictionary = (entry as Dictionary).duplicate(false)
			var node_value: Variant = record.get("node")
			if is_instance_valid(node_value) and node_value is Node:
				record["node"] = _relative_node_path(node_value as Node, model)
			else:
				record.erase("node")
			attachment_payload.append(record)
	payload["attachments"] = attachment_payload
	model.set_meta(META_RIG_TEMPLATE_PATHS, payload)


## Rebuilds [member META_RIG_INFO] on an instantiated template clone by
## resolving the stored relative node paths against [param model].
static func restore_from_template(model: Node3D) -> bool:
	if model == null or not is_instance_valid(model):
		return false
	if not model.has_meta(META_RIG_TEMPLATE_PATHS):
		return false
	var raw_payload: Variant = model.get_meta(META_RIG_TEMPLATE_PATHS)
	model.remove_meta(META_RIG_TEMPLATE_PATHS)
	if not (raw_payload is Dictionary):
		return false
	var payload: Dictionary = raw_payload as Dictionary
	var info: Dictionary = payload.duplicate(false)
	var anchors: Dictionary = {}
	var raw_anchors: Variant = payload.get("anchors", {})
	if raw_anchors is Dictionary:
		for key: Variant in (raw_anchors as Dictionary).keys():
			var resolved: Node = model.get_node_or_null(
				NodePath(String((raw_anchors as Dictionary)[key]))
			)
			if is_instance_valid(resolved) and resolved is Node3D:
				anchors[key] = resolved as Node3D
	info["anchors"] = anchors
	var attachments: Array = []
	var raw_attachments: Variant = payload.get("attachments", [])
	if raw_attachments is Array:
		for entry: Variant in raw_attachments as Array:
			if not (entry is Dictionary):
				continue
			var record: Dictionary = (entry as Dictionary).duplicate(false)
			var path_text: String = String(record.get("node", ""))
			record.erase("node")
			if not path_text.is_empty():
				var resolved_node: Node = model.get_node_or_null(NodePath(path_text))
				if is_instance_valid(resolved_node) and resolved_node is Node3D:
					record["node"] = resolved_node as Node3D
			attachments.append(record)
	info["attachments"] = attachments
	model.set_meta(META_RIG_INFO, info)
	return true


static func _relative_node_path(node: Node, root: Node) -> String:
	var parts: Array[String] = []
	var current: Node = node
	var guard: int = 0
	while current != null and current != root and guard < 64:
		parts.append(String(current.name))
		current = current.get_parent()
		guard += 1
	parts.reverse()
	return "/".join(parts)


static func normalize_side(side: StringName) -> StringName:
	var key: String = String(side).to_lower()
	if key == "left" or key == "l" or key == "_l" or key == "armleft":
		return &"left"
	if key == "right" or key == "r" or key == "_r" or key == "armright":
		return &"right"
	return &""


static func _empty_info(model_key: StringName) -> Dictionary:
	return {
		"applied": false,
		"reason": "uninitialized",
		"model_key": model_key,
		"weapon_kind": &"",
		"profile_weapon_kind": &"",
		"offhand_kind": &"none",
		"profile_offhand_kind": &"none",
		"tool_kind": &"",
		"primary_hand": &"right",
		"tool_bearer": false,
		"profile_weapon_nodes": [] as Array[StringName],
		"profile_offhand_nodes": [] as Array[StringName],
		"attached_nodes": [] as Array[StringName],
		"missing_nodes": [] as Array[StringName],
		"anchors": {},
		"anchor_hand_y": {},
		"attachments": [],
	}


# --- Arm / anchor discovery ---------------------------------------------------

static func _find_arm(model: Node3D, side: StringName) -> Node3D:
	var exact_name: String = "ArmLeft" if side == &"left" else "ArmRight"
	var exact: Node = model.find_child(exact_name, true, false)
	if exact is Node3D and is_instance_valid(exact) and not _is_under_anchor(exact, model):
		return exact as Node3D
	var stack: Array[Node] = [model]
	while not stack.is_empty():
		var current: Node = stack.pop_back()
		for child: Node in current.get_children():
			stack.append(child)
			if not (child is Node3D) or not is_instance_valid(child):
				continue
			if _is_equipment_or_anchor(child, model):
				continue
			var key: String = String(child.name).to_lower()
			if not key.contains("arm") or key.contains("anchor") or key.contains("bowarm"):
				continue
			var is_left: bool = key.contains("left") or key.ends_with("l") or key.ends_with("_l")
			var is_right: bool = key.contains("right") or key.ends_with("r") or key.ends_with("_r")
			if side == &"left" and is_left and not is_right:
				return child as Node3D
			if side == &"right" and is_right and not is_left:
				return child as Node3D
	return null


static func _ensure_anchor(arm: Node3D, anchor_name: String, side: StringName, _side_key: StringName) -> Node3D:
	var existing: Node = arm.get_node_or_null(anchor_name)
	if existing is Node3D and is_instance_valid(existing):
		return existing as Node3D
	var anchor: Node3D = Node3D.new()
	anchor.name = anchor_name
	arm.add_child(anchor)
	anchor.position = Vector3(0.0, _compute_hand_y(arm), 0.0)
	anchor.rotation = Vector3.ZERO
	anchor.set_meta(META_ANCHOR_SIDE, side)
	return anchor


## Fist center in arm-local space: lowest direct mesh extent plus a small offset
## so the grip lands in the gauntlet/hand block rather than the fingertips.
static func _compute_hand_y(arm: Node3D) -> float:
	var first: bool = true
	var acc: AABB = AABB()
	for child: Node in arm.get_children():
		if child is MeshInstance3D and is_instance_valid(child):
			var mi: MeshInstance3D = child as MeshInstance3D
			var box: AABB = mi.transform * mi.get_aabb()
			if first:
				acc = box
				first = false
			else:
				acc = acc.merge(box)
	if first or not is_finite(acc.position.y):
		return FALLBACK_HAND_Y
	return acc.position.y + HAND_BOTTOM_OFFSET


static func _basis_in_model(node: Node3D, model: Node3D) -> Basis:
	var basis: Basis = node.transform.basis.orthonormalized()
	var parent: Node = node.get_parent()
	var guard: int = 0
	while parent != null and parent != model and parent is Node3D and guard < 16:
		basis = (parent as Node3D).transform.basis.orthonormalized() * basis
		parent = parent.get_parent()
		guard += 1
	return basis


static func _is_under_anchor(node: Node, model: Node3D) -> bool:
	var current: Node = node.get_parent()
	while current != null and current != model:
		if String(current.name).begins_with("HandAnchor"):
			return true
		current = current.get_parent()
	return false


static func _is_equipment_or_anchor(node: Node, model: Node3D) -> bool:
	if node.has_meta(META_EQUIPMENT_ATTACHED):
		return true
	return _is_under_anchor(node, model)


# --- Equipment attachment -----------------------------------------------------

static func _attach_weapon_nodes(model: Node3D, profile: Dictionary, anchors: Dictionary, arm_bases: Dictionary, attachments: Array, info: Dictionary) -> void:
	var names: Array[StringName] = profile["weapon_nodes"] as Array[StringName]
	var hand: StringName = profile["primary_hand"] as StringName
	var weapon_kind: StringName = profile["weapon_kind"] as StringName
	var dual: bool = hand == &"both" and names.size() > 1
	var index: int = 0
	for node_name: StringName in names:
		var nodes: Array[Node3D] = _find_nodes_by_name(model, node_name)
		if nodes.is_empty():
			(info["missing_nodes"] as Array[StringName]).append(node_name)
			continue
		for node: Node3D in nodes:
			var side: StringName = _weapon_side(node, model, node_name, hand, dual, index)
			index += 1
			var target_side: StringName = side if anchors.has(side) else (&"right" if anchors.has(&"right") else &"left")
			var hand_y: float = _node_y_in_model(anchors[target_side] as Node3D, model)
			var style: Dictionary = _style_for(node, weapon_kind, target_side, node_name, hand_y, float(info.get("top_limit", 3.58)))
			_reparent_to_anchor(model, node, anchors, arm_bases, target_side, style, &"weapon", weapon_kind, node_name, attachments, info)


static func _attach_offhand_nodes(model: Node3D, profile: Dictionary, anchors: Dictionary, arm_bases: Dictionary, attachments: Array, info: Dictionary) -> void:
	var offhand_kind: StringName = profile["offhand_kind"] as StringName
	if offhand_kind == &"none":
		return
	var names: Array[StringName] = profile["offhand_nodes"] as Array[StringName]
	for node_name: StringName in names:
		var nodes: Array[Node3D] = _find_nodes_by_name(model, node_name)
		if nodes.is_empty():
			(info["missing_nodes"] as Array[StringName]).append(node_name)
			continue
		for node: Node3D in nodes:
			var target_side: StringName = &"left" if anchors.has(&"left") else &"right"
			var offhand_hand_y: float = _node_y_in_model(anchors[target_side] as Node3D, model)
			var style: Dictionary = _style_for(node, offhand_kind, target_side, node_name, offhand_hand_y, float(info.get("top_limit", 3.58)))
			_reparent_to_anchor(model, node, anchors, arm_bases, target_side, style, &"offhand", offhand_kind, node_name, attachments, info)


static func _weapon_side(node: Node3D, model: Node3D, node_name: StringName, primary_hand: StringName, dual: bool, index: int) -> StringName:
	var under_left: bool = _is_descendant_of_arm(node, model, &"left")
	var under_right: bool = _is_descendant_of_arm(node, model, &"right")
	if under_left and not under_right:
		return &"left"
	if under_right and not under_left:
		return &"right"
	var key: String = String(node_name).to_lower()
	if key.ends_with("left"):
		return &"left"
	if key.ends_with("right"):
		return &"right"
	if dual:
		# Root-level dual weapons without a side suffix: split by authored X.
		if absf(node.position.x) > 0.001:
			return &"left" if node.position.x < 0.0 else &"right"
		return &"left" if index % 2 == 1 else &"right"
	if primary_hand == &"left":
		return &"left"
	return &"right"


static func _is_descendant_of_arm(node: Node, model: Node3D, side: StringName) -> bool:
	var current: Node = node.get_parent()
	while current != null and current != model:
		if current is Node3D and current.name == ("ArmLeft" if side == &"left" else "ArmRight"):
			return true
		current = current.get_parent()
	return false


static func _find_nodes_by_name(model: Node3D, node_name: StringName) -> Array[Node3D]:
	var result: Array[Node3D] = []
	var stack: Array[Node] = [model]
	while not stack.is_empty():
		var current: Node = stack.pop_back()
		for child: Node in current.get_children():
			stack.append(child)
			if child is Node3D and is_instance_valid(child) and String(child.name) == String(node_name):
				if not child.has_meta(META_EQUIPMENT_ATTACHED):
					result.append(child as Node3D)
	return result


static func _reparent_to_anchor(model: Node3D, node: Node3D, anchors: Dictionary, arm_bases: Dictionary, side: StringName, style: Dictionary, slot: StringName, kind: StringName, profile_name: StringName, attachments: Array, info: Dictionary) -> void:
	var anchor: Node3D = anchors.get(side) as Node3D
	if anchor == null or not is_instance_valid(anchor):
		return
	var arm_basis: Basis = arm_bases.get(side, Basis.IDENTITY) as Basis
	_attach_node_to_anchor(node, anchor, arm_basis, style)
	node.set_meta(META_EQUIPMENT_ATTACHED, true)
	node.set_meta(&"equipment_slot", slot)
	node.set_meta(&"equipment_kind", kind)
	if not (info["attached_nodes"] as Array[StringName]).has(profile_name):
		(info["attached_nodes"] as Array[StringName]).append(profile_name)
	var axis_local: Vector3 = _primary_local_axis(node, profile_name, kind)
	var desired_basis: Basis = Basis.from_euler((style["rot"] as Vector3) * (PI / 180.0))
	attachments.append({
		"node": node,
		"name": node.name,
		"profile_name": profile_name,
		"side": side,
		"slot": slot,
		"kind": kind,
		"generated": false,
		"rest_axis": (desired_basis * axis_local).normalized(),
	})
	_resolve_pointer_placeholder(model)


## Moves [param node] under [param anchor] keeping its scale, rotating it so its
## model-space rest orientation equals [code]style.rot[/code] and placing its
## grip point ([code]style.grip[/code], node-local) at the anchor origin.
static func _attach_node_to_anchor(node: Node3D, anchor: Node3D, arm_basis: Basis, style: Dictionary) -> void:
	var scale: Vector3 = node.scale
	if node.get_parent() != anchor:
		var old_parent: Node = node.get_parent()
		if old_parent != null:
			old_parent.remove_child(node)
		anchor.add_child(node)
	var desired: Basis = Basis.from_euler((style["rot"] as Vector3) * (PI / 180.0))
	var local_rot: Basis = arm_basis.inverse() * desired
	var grip: Vector3 = style["grip"] as Vector3
	var origin: Vector3 = local_rot * (-(scale * grip))
	node.transform = Transform3D(local_rot * Basis.from_scale(scale), origin)


## Primary aiming axis of an attachment in its own local space.
static func _primary_local_axis(node: Node3D, node_name: StringName, kind: StringName) -> Vector3:
	if kind == &"crossbow":
		return Vector3(0.0, 0.0, 1.0)
	var bounds: AABB = _local_bounds(node)
	if node_name == &"Javelin" and bounds.size.z > bounds.size.y * 1.5:
		return Vector3(0.0, 0.0, 1.0)
	if kind == &"dagger" or String(node_name).to_lower().contains("dagger"):
		return Vector3(0.0, -1.0, 0.0)
	return Vector3(0.0, 1.0, 0.0)


## Rest model-space aim axis of the attachment currently held on [param side]
## (&"left" / &"right"), or Vector3.UP when the model carries no rig/weapon.
static func get_wrist_rest_axis(model: Node3D, side: StringName) -> Vector3:
	if not is_applied(model):
		return Vector3.UP
	var normalized: StringName = normalize_side(side)
	var info: Dictionary = get_rig_info(model)
	var chosen: Vector3 = Vector3.UP
	var found: bool = false
	for entry: Variant in info.get("attachments", []) as Array:
		if not (entry is Dictionary):
			continue
		var record: Dictionary = entry as Dictionary
		if record.get("side", &"") != normalized:
			continue
		var axis: Variant = record.get("rest_axis")
		if not (axis is Vector3):
			continue
		var slot: StringName = record.get("slot", &"") as StringName
		if slot == &"offhand" and found:
			continue
		chosen = (axis as Vector3).normalized()
		found = true
		if slot != &"offhand":
			break
	return chosen if found else Vector3.UP


static func _resolve_pointer_placeholder(_model: Node3D) -> void:
	# Reserved hook: subclasses/variants may post-process attachment records.
	pass


# --- Style resolution (model-space rest pose + local grip point) --------------

static func _node_y_in_model(node: Node3D, model: Node3D) -> float:
	var xf: Transform3D = Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != model:
		if current is Node3D:
			xf = (current as Node3D).transform * xf
		current = current.get_parent()
	return xf.origin.y


static func _style_for(node: Node3D, kind: StringName, side: StringName, node_name: StringName, hand_y_model: float = 0.0, top_limit: float = 3.58) -> Dictionary:
	var bounds: AABB = _local_bounds(node)
	var height: float = maxf(bounds.size.y, 0.01)
	var min_y: float = bounds.position.y
	var grip: Vector3 = Vector3.ZERO
	var rot: Vector3 = Vector3.ZERO
	var left: bool = side == &"left"
	var signed_z: float = 10.0 if left else -10.0
	match kind:
		&"sword", &"greatsword", &"mace":
			rot = Vector3(6.0, 0.0, signed_z)
		&"axe", &"dual_axe":
			var yaw: float = -90.0
			if String(node_name).ends_with("Left") or String(node_name) == "BeardedAxe" or String(node_name).ends_with("_left"):
				yaw = 90.0
			rot = Vector3(4.0, yaw, signed_z)
		&"hammer":
			rot = Vector3(4.0, 0.0, signed_z)
		&"spear", &"polearm", &"lance", &"pitchfork":
			rot = Vector3(10.0, 0.0, 5.0 if left else -5.0)
			if node_name == &"Lance":
				# Mounted lances couch forward instead of towering vertically.
				rot = Vector3(52.0, 0.0, 5.0 if left else -5.0)
		&"bow":
			rot = Vector3(0.0, -90.0, 4.0)
		&"crossbow":
			rot = Vector3(-6.0, 0.0, 0.0)
			grip = Vector3(0.0, 0.0, -0.28)
		&"staff":
			rot = Vector3(4.0, 0.0, -6.0)
		&"dagger":
			rot = Vector3(-8.0, 0.0, 8.0 if left else -8.0)
		&"sling":
			rot = Vector3(0.0, 0.0, 8.0)
		&"shield":
			rot = Vector3(0.0, -12.0, 3.0)
			grip = Vector3(0.0, 0.05, -0.02)
		&"book":
			rot = Vector3(-28.0, 14.0, -6.0)
			grip = Vector3(0.0, -0.06, -0.04)
		&"banner":
			rot = Vector3(0.0, 0.0, 4.0)
		&"unarmed", &"generic", &"":
			rot = Vector3.ZERO
		_:
			rot = Vector3(4.0, 0.0, -6.0)
	# Per-node grip overrides for bottom-origin props.
	if _GRIP_Y.has(node_name):
		grip.y = float(_GRIP_Y[node_name])
	elif kind == &"crossbow" and node_name == &"Carbine":
		rot = Vector3(80.0, 0.0, 0.0)
	elif kind == &"sling":
		grip = Vector3(0.0, 0.0, 0.0)
	elif kind == &"unarmed" or kind == &"shield" or kind == &"book" or kind == &"banner":
		pass
	elif kind != &"axe" and kind != &"dual_axe" and kind != &"hammer":
		if min_y > -0.15:
			# Origin sits at the butt of the prop: slide the grip up the shaft.
			grip.y = minf(0.45 * height, 1.2) if kind == &"staff" else minf(0.34 * height, 1.0)
	if node_name == &"Javelin":
		# Skirmisher javelins lie along +Z (ready to throw); outrider ones along +Y.
		if bounds.size.z > bounds.size.y * 1.5:
			rot = Vector3(-24.0, 0.0, -6.0)
		else:
			rot = Vector3(10.0, 0.0, -5.0)
		grip = Vector3.ZERO
	return _clamp_style_vertical(node, {"rot": rot, "grip": grip}, hand_y_model, top_limit)


## Slides the grip along the prop's local +Y so the item's model-space top
## stays within [param top_limit] (the model's authored silhouette height) and
## its bottom does not sink below the ground at [param hand_y_model].
static func _clamp_style_vertical(node: Node3D, style: Dictionary, hand_y_model: float, top_limit: float) -> Dictionary:
	var rot: Vector3 = style["rot"] as Vector3
	var grip: Vector3 = style["grip"] as Vector3
	var desired: Basis = Basis.from_euler(rot * (PI / 180.0))
	var up_y: float = (desired * Vector3.UP).y
	var scale: Vector3 = node.scale
	var denom: float = up_y * absf(scale.y)
	if up_y <= 0.25 or denom <= 0.0001:
		return style
	var bounds: AABB = _local_bounds(node)
	var top_rel: float = -INF
	var bot_rel: float = INF
	for index: int in range(8):
		var corner: Vector3 = Vector3(
			bounds.position.x if (index & 1) == 0 else bounds.end.x,
			bounds.position.y if (index & 2) == 0 else bounds.end.y,
			bounds.position.z if (index & 4) == 0 else bounds.end.z
		)
		var offset_y: float = (desired * (scale * (corner - grip))).y
		top_rel = maxf(top_rel, offset_y)
		bot_rel = minf(bot_rel, offset_y)
	var floor_y: float = -0.02
	var delta_low: float = (hand_y_model + top_rel - top_limit) / denom
	var delta_high: float = (hand_y_model + bot_rel - floor_y) / denom
	var delta: float = clampf(0.0, delta_low, delta_high) if delta_low <= delta_high else 0.5 * (delta_low + delta_high)
	grip.y = clampf(grip.y + delta, bounds.position.y, bounds.end.y)
	style["grip"] = grip
	return style


## Full local-space bounds of all mesh descendants of [param node].
static func _local_bounds(node: Node3D) -> AABB:
	var first: bool = true
	var acc: AABB = AABB()
	var stack: Array = [[node, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var entry: Array = stack.pop_back()
		var current: Node = entry[0] as Node
		var xf: Transform3D = entry[1] as Transform3D
		for child: Node in current.get_children():
			if child is MeshInstance3D and is_instance_valid(child):
				var mi: MeshInstance3D = child as MeshInstance3D
				var box: AABB = (xf * mi.transform) * mi.get_aabb()
				if first:
					acc = box
					first = false
				else:
					acc = acc.merge(box)
			elif child is Node3D and is_instance_valid(child):
				stack.append([child, xf * (child as Node3D).transform])
	if first:
		return AABB(Vector3(-0.1, -0.1, -0.1), Vector3(0.2, 0.2, 0.2))
	return acc


# --- Live equipment switching (B2 API) ----------------------------------------

## Switches the visible primary equipment of a rigged model.
## [param kind] equal to &"" / &"profile" / the profile weapon kind restores the
## authored profile weapon; a tool kind delegates to [method set_tool_kind];
## any other value hides the profile weapon nodes and records the kind.
static func set_weapon_kind(model: Node3D, kind: StringName) -> bool:
	if not is_applied(model):
		return false
	var info: Dictionary = get_rig_info(model)
	var profile_kind: StringName = info.get("profile_weapon_kind", &"") as StringName
	var bearer: bool = bool(info.get("tool_bearer", false))
	if kind == &"" or kind == &"profile" or kind == profile_kind:
		_set_slot_visible(info, &"weapon", profile_kind)
		_set_slot_visible(info, &"tool", &"")
		info["weapon_kind"] = profile_kind
		info["tool_kind"] = profile_kind if bearer and EquipmentProfiles.is_tool_kind(profile_kind) else &""
		return true
	if bearer and EquipmentProfiles.is_tool_kind(kind):
		return set_tool_kind(model, kind)
	if not EquipmentProfiles.is_weapon_kind(kind) and not EquipmentProfiles.is_tool_kind(kind):
		return false
	_set_slot_visible(info, &"weapon", kind)
	_set_slot_visible(info, &"tool", &"")
	info["weapon_kind"] = kind
	info["tool_kind"] = &""
	return true


## Switches the job tool held in the right hand (worker / tool-bearer models).
## [param kind] &"generic" / &"" restores the profile weapon. When the profile
## weapon already is that tool kind (worker axe) the authored node is reused;
## otherwise a generated `JobTool_<kind>` node is attached under the right hand
## anchor. Unknown kinds leave the model unchanged and return false.
static func set_tool_kind(model: Node3D, kind: StringName) -> bool:
	if not is_applied(model):
		return false
	var info: Dictionary = get_rig_info(model)
	var profile_kind: StringName = info.get("profile_weapon_kind", &"") as StringName
	if kind == &"" or kind == &"generic":
		_set_slot_visible(info, &"weapon", profile_kind)
		_set_slot_visible(info, &"tool", &"")
		info["tool_kind"] = profile_kind if EquipmentProfiles.is_tool_kind(profile_kind) else &""
		info["weapon_kind"] = profile_kind
		return true
	if not EquipmentProfiles.is_tool_kind(kind):
		return false
	if kind == profile_kind and _slot_has_nodes(info, &"weapon"):
		_set_slot_visible(info, &"weapon", kind)
		if profile_kind == &"axe" and bool(info.get("tool_bearer", false)):
			# Register a hidden JobTool_axe placeholder under the right anchor so
			# B2 job-tool queries find it; the authored FellingAxe stays visible.
			_ensure_generated_tool(model, info, kind)
		_set_slot_visible(info, &"tool", &"")
		info["weapon_kind"] = profile_kind
		info["tool_kind"] = kind
		return true
	_set_slot_visible(info, &"weapon", &"")
	var tool_node: Node3D = _ensure_generated_tool(model, info, kind)
	if tool_node == null:
		return false
	_set_slot_visible(info, &"tool", kind)
	info["tool_kind"] = kind
	return true


## Shows/hides offhand equipment by kind: &"" / &"profile" restores the profile
## offhand, &"none" hides all offhand items, and &"shield" / &"book" / &"banner"
## shows only offhand attachments of that kind.
static func set_offhand_kind(model: Node3D, kind: StringName) -> bool:
	if not is_applied(model):
		return false
	var info: Dictionary = get_rig_info(model)
	var profile_kind: StringName = info.get("profile_offhand_kind", &"none") as StringName
	var target: StringName = kind
	if target == &"" or target == &"profile":
		target = profile_kind
	if not EquipmentProfiles.OFFHAND_KINDS.has(target):
		return false
	_set_slot_visible(info, &"offhand", target)
	info["offhand_kind"] = target
	return true


static func _slot_has_nodes(info: Dictionary, slot: StringName) -> bool:
	for entry: Variant in info.get("attachments", []) as Array:
		if entry is Dictionary and (entry as Dictionary).get("slot", &"") == slot:
			return true
	return false


## Shows attachments of [param slot] whose recorded kind equals [param kind];
## an empty kind hides the whole slot.
static func _set_slot_visible(info: Dictionary, slot: StringName, kind: StringName) -> void:
	for entry: Variant in info.get("attachments", []) as Array:
		if not (entry is Dictionary):
			continue
		var record: Dictionary = entry as Dictionary
		if record.get("slot", &"") != slot:
			continue
		var node: Variant = record.get("node")
		if is_instance_valid(node) and node is Node3D:
			var entry_kind: StringName = record.get("kind", &"") as StringName
			(node as Node3D).visible = not kind.is_empty() and entry_kind == kind


static func _ensure_generated_tool(model: Node3D, info: Dictionary, kind: StringName) -> Node3D:
	var anchors: Dictionary = info.get("anchors", {}) as Dictionary
	var raw_anchor: Variant = anchors.get(&"right")
	if not (is_instance_valid(raw_anchor) and raw_anchor is Node3D):
		raw_anchor = anchors.get(&"left")
	if not (is_instance_valid(raw_anchor) and raw_anchor is Node3D):
		return null
	var anchor: Node3D = raw_anchor as Node3D
	var attachments: Array = info.get("attachments", []) as Array
	for entry: Variant in attachments:
		if entry is Dictionary and bool((entry as Dictionary).get("generated", false)):
			var existing: Variant = (entry as Dictionary).get("node")
			if is_instance_valid(existing) and existing is Node3D and (existing as Node3D).name == StringName(GENERATED_TOOL_PREFIX + String(kind)):
				return existing as Node3D
	var tool: Node3D = build_tool_node(kind)
	if tool == null:
		return null
	anchor.add_child(tool)
	var arm_side: StringName = &"right" if anchor.name == ANCHOR_RIGHT_NAME else &"left"
	var arm: Node = anchor.get_parent()
	var arm_basis: Basis = _basis_in_model(arm as Node3D, model) if arm is Node3D else Basis.IDENTITY
	var style: Dictionary = _tool_style(kind, arm_side)
	_attach_node_to_anchor(tool, anchor, arm_basis, style)
	tool.set_meta(META_EQUIPMENT_ATTACHED, true)
	tool.set_meta(&"equipment_slot", &"tool")
	tool.set_meta(&"equipment_kind", kind)
	tool.set_meta(&"generated_tool", true)
	var tool_style_rot: Vector3 = style.get("rot", Vector3.ZERO) as Vector3
	attachments.append({
		"node": tool,
		"name": tool.name,
		"profile_name": tool.name,
		"side": arm_side,
		"slot": &"tool",
		"kind": kind,
		"generated": true,
		"rest_axis": (Basis.from_euler(tool_style_rot * (PI / 180.0)) * Vector3.UP).normalized(),
	})
	return tool


## Rest style for generated job tools. All generated tools are built with the
## grip at the origin and the head/blade along local +Y (axe/pickaxe/hoe heads
## extend toward local +X), matching the authored weapon conventions.
static func _tool_style(kind: StringName, _side: StringName) -> Dictionary:
	match kind:
		&"axe":
			return {"rot": Vector3(4.0, -90.0, -10.0), "grip": Vector3.ZERO}
		&"pickaxe":
			return {"rot": Vector3(4.0, 0.0, -8.0), "grip": Vector3.ZERO}
		&"hammer":
			return {"rot": Vector3(4.0, 0.0, -8.0), "grip": Vector3.ZERO}
		&"knife", &"sickle":
			return {"rot": Vector3(4.0, 0.0, -8.0), "grip": Vector3.ZERO}
		&"hoe":
			return {"rot": Vector3(8.0, 0.0, -6.0), "grip": Vector3.ZERO}
		&"rod", &"net":
			return {"rot": Vector3(10.0, 0.0, -6.0), "grip": Vector3.ZERO}
		&"scroll":
			return {"rot": Vector3(4.0, 0.0, -6.0), "grip": Vector3.ZERO}
		&"ledger":
			return {"rot": Vector3(-30.0, 12.0, -6.0), "grip": Vector3.ZERO}
	return {"rot": Vector3(4.0, 0.0, -8.0), "grip": Vector3.ZERO}


## Builds a primitive low-poly job tool node for [param kind] (grip at origin,
## tool head toward +Y, axe/pick/hoe heads toward +X). Returns null for unknown
## kinds. Pure: no scene tree, no scripts, palette-cached materials only.
static func build_tool_node(kind: StringName) -> Node3D:
	var tool: Node3D = Node3D.new()
	tool.name = GENERATED_TOOL_PREFIX + String(kind)
	match kind:
		&"axe":
			_tool_haft(tool, -0.22, 0.86)
			PlaceholderPalette.box(tool, &"steel_dark", Vector3(0.26, 0.24, 0.06), Vector3(0.13, 0.74, 0.0))
			PlaceholderPalette.prism(tool, &"steel_light", Vector3(0.16, 0.26, 0.05), Vector3(0.33, 0.74, 0.0), Vector3(0.0, 0.0, -90.0))
			PlaceholderPalette.box(tool, &"gold", Vector3(0.09, 0.08, 0.09), Vector3(0.0, 0.62, 0.0))
		&"pickaxe":
			_tool_haft(tool, -0.22, 0.88)
			PlaceholderPalette.box(tool, &"steel_dark", Vector3(0.2, 0.11, 0.085), Vector3(0.0, 0.78, 0.0))
			for dir: float in [-1.0, 1.0]:
				PlaceholderPalette.box(tool, &"steel_light", Vector3(0.3, 0.075, 0.06), Vector3(dir * 0.22, 0.78, 0.0), Vector3(0.0, 0.0, dir * 14.0))
				PlaceholderPalette.prism(tool, &"steel_light", Vector3(0.075, 0.18, 0.06), Vector3(dir * 0.44, 0.74, 0.0), Vector3(0.0, 0.0, dir * -90.0))
		&"hammer":
			_tool_haft(tool, -0.18, 0.56)
			PlaceholderPalette.box(tool, &"steel_dark", Vector3(0.3, 0.17, 0.17), Vector3(0.0, 0.6, 0.0))
			PlaceholderPalette.box(tool, &"steel_light", Vector3(0.08, 0.19, 0.19), Vector3(0.16, 0.6, 0.0))
			PlaceholderPalette.box(tool, &"steel_light", Vector3(0.08, 0.19, 0.19), Vector3(-0.16, 0.6, 0.0))
		&"knife":
			PlaceholderPalette.box(tool, &"leather_dark", Vector3(0.06, 0.2, 0.06), Vector3.ZERO)
			PlaceholderPalette.box(tool, &"gold", Vector3(0.16, 0.045, 0.07), Vector3(0.0, 0.11, 0.0))
			PlaceholderPalette.box(tool, &"steel_light", Vector3(0.075, 0.32, 0.035), Vector3(0.0, 0.29, 0.0))
			PlaceholderPalette.prism(tool, &"steel_light", Vector3(0.075, 0.16, 0.035), Vector3(0.0, 0.53, 0.0))
		&"sickle":
			PlaceholderPalette.box(tool, &"leather_dark", Vector3(0.06, 0.24, 0.06), Vector3.ZERO)
			PlaceholderPalette.box(tool, &"steel_dark", Vector3(0.09, 0.07, 0.09), Vector3(0.0, 0.13, 0.0))
			PlaceholderPalette.box(tool, &"steel_light", Vector3(0.07, 0.2, 0.04), Vector3(0.03, 0.26, 0.0), Vector3(0.0, 0.0, -22.0))
			PlaceholderPalette.box(tool, &"steel_light", Vector3(0.07, 0.2, 0.04), Vector3(0.15, 0.36, 0.0), Vector3(0.0, 0.0, -62.0))
			PlaceholderPalette.box(tool, &"steel_light", Vector3(0.07, 0.2, 0.04), Vector3(0.28, 0.34, 0.0), Vector3(0.0, 0.0, -108.0))
			PlaceholderPalette.prism(tool, &"steel_light", Vector3(0.07, 0.14, 0.04), Vector3(0.33, 0.22, 0.0), Vector3(0.0, 0.0, 172.0))
		&"hoe":
			_tool_haft(tool, -0.32, 1.02)
			PlaceholderPalette.box(tool, &"steel_dark", Vector3(0.12, 0.1, 0.12), Vector3(0.0, 0.94, 0.0))
			PlaceholderPalette.box(tool, &"steel", Vector3(0.3, 0.06, 0.2), Vector3(0.18, 0.96, 0.02), Vector3(0.0, 0.0, -16.0))
		&"rod":
			PlaceholderPalette.cylinder(tool, &"wood_light", 0.028, 0.036, 1.7, Vector3(0.0, 0.52, 0.0), Vector3.ZERO, 6)
			PlaceholderPalette.cylinder(tool, &"leather_dark", 0.045, 0.045, 0.26, Vector3(0.0, 0.0, 0.0), Vector3.ZERO, 6)
			PlaceholderPalette.cylinder(tool, &"steel_dark", 0.055, 0.055, 0.07, Vector3(0.06, -0.1, 0.0), Vector3(0.0, 0.0, 90.0), 8)
			PlaceholderPalette.box(tool, &"cloth_cream", Vector3(0.018, 1.1, 0.018), Vector3(0.0, 0.72, -0.075), Vector3(-8.0, 0.0, 0.0))
		&"net":
			PlaceholderPalette.cylinder(tool, &"wood_light", 0.03, 0.038, 1.06, Vector3(0.0, 0.36, 0.0), Vector3.ZERO, 6)
			PlaceholderPalette.cylinder(tool, &"leather_dark", 0.048, 0.048, 0.24, Vector3(0.0, 0.02, 0.0), Vector3.ZERO, 6)
			PlaceholderPalette.torus(tool, &"wood_dark", 0.19, 0.25, Vector3(0.0, 1.08, 0.0), Vector3(90.0, 0.0, 0.0), 10, 4)
			for bar: int in range(-1, 2):
				PlaceholderPalette.box(tool, &"rope", Vector3(0.02, 0.42, 0.02), Vector3(float(bar) * 0.12, 1.08, 0.0))
				PlaceholderPalette.box(tool, &"rope", Vector3(0.42, 0.02, 0.02), Vector3(0.0, 1.08 + float(bar) * 0.12, 0.0))
		&"scroll":
			PlaceholderPalette.cylinder(tool, &"cloth_cream", 0.06, 0.06, 0.34, Vector3.ZERO, Vector3.ZERO, 8)
			PlaceholderPalette.cylinder(tool, &"gold", 0.035, 0.035, 0.42, Vector3.ZERO, Vector3.ZERO, 6)
			PlaceholderPalette.sphere(tool, &"gold_bright", 0.045, 0.09, Vector3(0.0, 0.21, 0.0), Vector3.ZERO, 6, 3)
			PlaceholderPalette.sphere(tool, &"gold_bright", 0.045, 0.09, Vector3(0.0, -0.21, 0.0), Vector3.ZERO, 6, 3)
			PlaceholderPalette.box(tool, &"team_blue", Vector3(0.03, 0.2, 0.04), Vector3(0.06, 0.02, 0.03), Vector3(0.0, 0.0, 8.0))
		&"ledger":
			PlaceholderPalette.box(tool, &"cloth_cream", Vector3(0.25, 0.32, 0.055), Vector3(0.0, 0.17, 0.0))
			PlaceholderPalette.box(tool, &"leather_dark", Vector3(0.3, 0.37, 0.035), Vector3(0.0, 0.17, 0.035))
			PlaceholderPalette.box(tool, &"leather", Vector3(0.3, 0.37, 0.035), Vector3(0.0, 0.17, -0.035))
			PlaceholderPalette.box(tool, &"leather_dark", Vector3(0.055, 0.37, 0.11), Vector3(-0.14, 0.17, 0.0))
			PlaceholderPalette.box(tool, &"gold", Vector3(0.08, 0.09, 0.045), Vector3(0.125, 0.17, 0.065))
			PlaceholderPalette.box(tool, &"gold_bright", Vector3(0.09, 0.045, 0.05), Vector3(0.0, 0.33, 0.0))
		_:
			tool.free()
			return null
	return tool


static func _tool_haft(tool: Node3D, bottom_y: float, top_y: float) -> void:
	var height: float = top_y - bottom_y
	PlaceholderPalette.cylinder(tool, &"wood", 0.03, 0.04, height, Vector3(0.0, bottom_y + height * 0.5, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.cylinder(tool, &"leather_dark", 0.046, 0.046, 0.24, Vector3(0.0, 0.0, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.cylinder(tool, &"steel_dark", 0.044, 0.044, 0.05, Vector3(0.0, bottom_y + 0.02, 0.0), Vector3.ZERO, 6)
