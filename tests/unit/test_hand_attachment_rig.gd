extends "res://tests/framework/test_case.gd"
## Unit tests for HandAttachmentRig: anchors at the fist center under the arm
## pivots, profile equipment parented under the correct anchor with meta set,
## idempotent apply, sane bounds for every humanoid key, and the B2 switching API.


func _humanoid_keys() -> Array[StringName]:
	var keys: Array[StringName] = []
	for key: StringName in PlaceholderModelFactory.CHARACTER_KEYS:
		var model: Node3D = PlaceholderModelFactory.build_character_model(key)
		if model == null:
			continue
		var has_arms: bool = HandAttachmentRig.get_hand_anchor(model, &"left") != null \
			and HandAttachmentRig.get_hand_anchor(model, &"right") != null
		if has_arms:
			keys.append(key)
		model.free()
	return keys


func _is_descendant_of(node: Node, ancestor: Node) -> bool:
	var current: Node = node.get_parent()
	while current != null:
		if current == ancestor:
			return true
		current = current.get_parent()
	return false


func _model_bounds(model: Node3D) -> AABB:
	var first: bool = true
	var acc: AABB = AABB()
	var stack: Array = [[model, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var entry: Array = stack.pop_back()
		var current: Node = entry[0] as Node
		var xf: Transform3D = entry[1] as Transform3D
		for child: Node in current.get_children():
			if child is MeshInstance3D:
				var mi: MeshInstance3D = child as MeshInstance3D
				var box: AABB = (xf * mi.transform) * mi.get_aabb()
				if first:
					acc = box
					first = false
				else:
					acc = acc.merge(box)
			elif child is Node3D:
				stack.append([child, xf * (child as Node3D).transform])
	return acc


func _count_nodes(root: Node) -> int:
	var total: int = 1
	for child: Node in root.get_children():
		total += _count_nodes(child)
	return total


func _model_basis_in_model(model: Node3D, node: Node3D) -> Basis:
	var xf: Transform3D = Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != model:
		if current is Node3D:
			xf = (current as Node3D).transform * xf
		current = current.get_parent()
	return xf.basis.orthonormalized()


func test_every_humanoid_key_rigs_equipment_into_hand_anchors() -> void:
	var keys: Array[StringName] = _humanoid_keys()
	assert_eq(keys.size(), 55, "expected 55 humanoid keys")
	for key: StringName in keys:
		var model: Node3D = PlaceholderModelFactory.build_character_model(key)
		assert_not_null(model, "%s must build" % String(key))
		if model == null:
			continue
		var info: Dictionary = HandAttachmentRig.get_rig_info(model)
		var profile: Dictionary = EquipmentProfiles.get_profile(key)
		assert_true(HandAttachmentRig.is_applied(model), "%s must be rigged" % String(key))
		assert_true(bool(info.get("applied", false)), "%s rig info applied" % String(key))
		assert_eq(String(info.get("reason", "?")), "", "%s rig reason empty" % String(key))
		assert_eq(info.get("model_key", &""), key, "%s model_key recorded" % String(key))
		assert_eq(info.get("weapon_kind", &""), profile["weapon_kind"], "%s weapon kind" % String(key))
		assert_eq(info.get("offhand_kind", &"none"), profile["offhand_kind"], "%s offhand kind" % String(key))
		var left: Node3D = HandAttachmentRig.get_hand_anchor(model, &"left")
		var right: Node3D = HandAttachmentRig.get_hand_anchor(model, &"right")
		assert_not_null(left, "%s left anchor" % String(key))
		assert_not_null(right, "%s right anchor" % String(key))
		if left != null:
			assert_eq(String(left.name), "HandAnchorLeft", "%s left anchor name" % String(key))
			assert_eq(String(left.get_parent().name), "ArmLeft", "%s left anchor under ArmLeft" % String(key))
			assert_true(absf(left.position.x) < 0.001 and absf(left.position.z) < 0.001, "%s left anchor centered in arm" % String(key))
			assert_true(left.position.y < -0.15 and left.position.y > -1.25, "%s left anchor at fist height" % String(key))
		if right != null:
			assert_eq(String(right.name), "HandAnchorRight", "%s right anchor name" % String(key))
			assert_eq(String(right.get_parent().name), "ArmRight", "%s right anchor under ArmRight" % String(key))
		assert_eq((info.get("missing_nodes", []) as Array).size(), 0, "%s profile nodes must all exist" % String(key))
		var attachments: Array = info.get("attachments", []) as Array
		var profile_names: Array = (profile["weapon_nodes"] as Array) + (profile["offhand_nodes"] as Array)
		for profile_name: Variant in profile_names:
			var found: int = 0
			for entry: Variant in attachments:
				if (entry as Dictionary).get("profile_name", &"") == profile_name:
					found += 1
			assert_greater(float(found), 0.0, "%s profile node %s attached" % [String(key), String(profile_name)])
		assert_true(attachments.size() >= profile_names.size(), "%s all authored equipment nodes attached" % String(key))
		for entry: Variant in attachments:
			var record: Dictionary = entry as Dictionary
			var node: Node3D = record["node"] as Node3D
			assert_not_null(node, "%s attached node valid" % String(key))
			if node == null:
				continue
			assert_true(node.has_meta(HandAttachmentRig.META_EQUIPMENT_ATTACHED), "%s %s equipment meta" % [String(key), String(node.name)])
			assert_true(bool(node.get_meta(HandAttachmentRig.META_EQUIPMENT_ATTACHED)), "%s %s meta true" % [String(key), String(node.name)])
			var side: StringName = record["side"] as StringName
			var anchor: Node3D = left if side == &"left" else right
			assert_true(anchor != null and node.get_parent() == anchor, "%s %s parented directly under %s anchor" % [String(key), String(node.name), String(side)])
			assert_true(node.visible, "%s %s visible by default" % [String(key), String(node.name)])
		if profile["weapon_kind"] != &"unarmed":
			assert_greater(float((info.get("attached_nodes", []) as Array).size()), 0.0, "%s attached_nodes populated" % String(key))
		model.free()


func test_apply_is_idempotent_and_rig_info_matches_meta() -> void:
	var model: Node3D = PlaceholderModelFactory.build_character_model(&"hero.commander")
	var before: int = _count_nodes(model)
	var info_first: Dictionary = HandAttachmentRig.get_rig_info(model)
	var info_again: Dictionary = HandAttachmentRig.apply(model, &"hero.commander")
	var info_third: Dictionary = HandAttachmentRig.apply(model, &"unit.archer")
	assert_eq(_count_nodes(model), before, "apply must not duplicate nodes")
	assert_eq((info_again.get("attachments", []) as Array).size(), (info_first.get("attachments", []) as Array).size(), "second apply keeps attachment list")
	assert_eq(info_third.get("model_key", &""), &"hero.commander", "idempotent apply keeps original key")
	assert_true(HandAttachmentRig.is_applied(model), "still applied")
	assert_true(model.has_meta(HandAttachmentRig.META_RIG_INFO), "rig info stored as meta")
	assert_eq(model.get_meta(HandAttachmentRig.META_RIG_INFO), HandAttachmentRig.get_rig_info(model), "getter returns stored meta")
	model.free()


func test_non_humanoid_and_invalid_models_are_safe_noops() -> void:
	var null_info: Dictionary = HandAttachmentRig.apply(null, &"unit.archer")
	assert_false(bool(null_info.get("applied", true)), "null model not applied")
	assert_eq(String(null_info.get("reason", "")), "null_model", "null model reason")
	assert_null(HandAttachmentRig.get_hand_anchor(null, &"left"), "null anchor")
	assert_false(HandAttachmentRig.is_applied(null), "null not applied")
	for key: StringName in [&"unit.catapult", &"unit.war_hound", &"unit.flagship"]:
		var model: Node3D = PlaceholderModelFactory.build_character_model(key)
		assert_not_null(model, "%s builds" % String(key))
		if model == null:
			continue
		var info: Dictionary = HandAttachmentRig.get_rig_info(model)
		assert_false(bool(info.get("applied", true)), "%s not rigged" % String(key))
		assert_eq(String(info.get("reason", "")), "no_profile", "%s no_profile reason" % String(key))
		assert_null(HandAttachmentRig.get_hand_anchor(model, &"left"), "%s has no left anchor" % String(key))
		assert_false(HandAttachmentRig.set_tool_kind(model, &"pickaxe"), "%s tool switching rejected" % String(key))
		assert_false(HandAttachmentRig.set_weapon_kind(model, &"axe"), "%s weapon switching rejected" % String(key))
		assert_false(HandAttachmentRig.set_offhand_kind(model, &"shield"), "%s offhand switching rejected" % String(key))
		assert_false(HandAttachmentRig.is_applied(model), "%s remains unapplied" % String(key))
		model.free()
	var bare: Node3D = Node3D.new()
	bare.name = "Bare"
	assert_false(HandAttachmentRig.is_applied(bare), "bare node not rigged")
	var bare_info: Dictionary = HandAttachmentRig.get_rig_info(bare)
	assert_false(bool(bare_info.get("applied", true)), "bare rig info not applied")
	assert_eq(String(bare_info.get("reason", "")), "not_applied", "bare rig info reason")
	bare.free()


func test_weapon_rest_orientation_and_side_assignment() -> void:
	var priest: Node3D = PlaceholderModelFactory.build_character_model(&"unit.priest")
	var staff: Node3D = priest.find_child("PriestStaff", true, false) as Node3D
	var book: Node3D = priest.find_child("PrayerBook", true, false) as Node3D
	assert_not_null(staff, "priest staff exists")
	assert_not_null(book, "priest book exists")
	if staff != null:
		assert_eq(staff.get_parent(), HandAttachmentRig.get_hand_anchor(priest, &"right"), "staff in right hand")
		var up: Vector3 = _model_basis_in_model(priest, staff) * Vector3.UP
		assert_greater(up.y, 0.9, "staff stands roughly upright in model space")
	if book != null:
		assert_eq(book.get_parent(), HandAttachmentRig.get_hand_anchor(priest, &"left"), "prayer book in left hand")
	priest.free()
	var archer: Node3D = PlaceholderModelFactory.build_character_model(&"unit.archer")
	var bow: Node3D = archer.find_child("Bow", true, false) as Node3D
	assert_not_null(bow, "archer bow exists")
	if bow != null:
		assert_eq(bow.get_parent(), HandAttachmentRig.get_hand_anchor(archer, &"left"), "bow held in left hand")
	archer.free()
	var berserker: Node3D = PlaceholderModelFactory.build_character_model(&"unit.berserker")
	var axe_l: Node3D = berserker.find_child("WarAxeLeft", true, false) as Node3D
	var axe_r: Node3D = berserker.find_child("WarAxeRight", true, false) as Node3D
	assert_not_null(axe_l, "left war axe exists")
	assert_not_null(axe_r, "right war axe exists")
	if axe_l != null and axe_r != null:
		assert_eq(axe_l.get_parent(), HandAttachmentRig.get_hand_anchor(berserker, &"left"), "left war axe in left hand")
		assert_eq(axe_r.get_parent(), HandAttachmentRig.get_hand_anchor(berserker, &"right"), "right war axe in right hand")
		assert_true(axe_l != axe_r, "dual axes are distinct nodes")
	berserker.free()
	var legion: Node3D = PlaceholderModelFactory.build_character_model(&"unit.legionnaire")
	var scutum: Node3D = legion.find_child("Scutum", true, false) as Node3D
	assert_not_null(scutum, "legionnaire scutum exists")
	if scutum != null:
		assert_eq(scutum.get_parent(), HandAttachmentRig.get_hand_anchor(legion, &"left"), "shield held in left hand")
	legion.free()
	var commander: Node3D = PlaceholderModelFactory.build_character_model(&"hero.commander")
	var banner: Node3D = commander.find_child("Banner", true, false) as Node3D
	assert_not_null(banner, "commander banner exists")
	if banner != null:
		assert_eq(banner.get_parent(), HandAttachmentRig.get_hand_anchor(commander, &"left"), "commander banner is offhand left")
	commander.free()
	var monk: Node3D = PlaceholderModelFactory.build_character_model(&"unit.monk")
	var root: Node3D = monk.find_child("Staff", true, false) as Node3D
	assert_not_null(root, "monk root staff group exists")
	if root != null:
		assert_true(root.get_parent() == HandAttachmentRig.get_hand_anchor(monk, &"right"), "node named Staff is attached to right hand")
	monk.free()


func test_rigged_models_stay_within_sane_bounds() -> void:
	for key: StringName in _humanoid_keys():
		var model: Node3D = PlaceholderModelFactory.build_character_model(key)
		if model == null:
			continue
		var bounds: AABB = _model_bounds(model)
		assert_true(is_finite(bounds.position.x) and is_finite(bounds.position.y) and is_finite(bounds.position.z), "%s bounds finite" % String(key))
		assert_true(is_finite(bounds.size.x) and is_finite(bounds.size.y) and is_finite(bounds.size.z), "%s bounds size finite" % String(key))
		var height_cap: float = 3.82 if String(key).begins_with("hero.") else 3.62
		assert_greater(bounds.size.y, 1.0, "%s has body height" % String(key))
		assert_less_equal(bounds.size.y, height_cap, "%s overall height stays within design bounds" % String(key))
		assert_less_equal(bounds.size.x, 4.5, "%s overall width stays bounded" % String(key))
		assert_greater(bounds.end.y, 0.8, "%s reaches above waist" % String(key))
		assert_true(bounds.position.y >= -0.06, "%s rests on the ground without sinking (min y %.3f)" % [String(key), bounds.position.y])
		model.free()


func _attachment_node(model: Node3D, node_name: String) -> Node3D:
	var info: Dictionary = HandAttachmentRig.get_rig_info(model)
	for entry: Variant in info.get("attachments", []) as Array:
		var record: Dictionary = entry as Dictionary
		var node: Variant = record.get("node")
		if node is Node3D and is_instance_valid(node as Node3D) and String((node as Node3D).name) == node_name:
			return node as Node3D
	return null


func _job_tool_names(model: Node3D) -> Array[String]:
	var names: Array[String] = []
	for child: Node in model.find_children("JobTool_*", "Node3D", true, false):
		names.append(String(child.name))
	return names


func test_set_tool_kind_switches_worker_tool_nodes() -> void:
	var worker: Node3D = PlaceholderModelFactory.build_character_model(&"unit.worker")
	var info: Dictionary = HandAttachmentRig.get_rig_info(worker)
	assert_true(bool(info.get("tool_bearer", false)), "worker profile is a tool bearer")
	assert_eq(info.get("tool_kind", &""), &"axe", "worker default tool kind is axe")
	var felling: Node3D = _attachment_node(worker, "FellingAxe")
	assert_not_null(felling, "worker authored FellingAxe attached")
	if felling == null:
		worker.free()
		return
	assert_true(felling.visible, "FellingAxe visible as default axe tool")
	var right: Node3D = HandAttachmentRig.get_hand_anchor(worker, &"right")
	for kind: StringName in [&"pickaxe", &"hammer", &"knife", &"sickle", &"hoe", &"rod", &"net", &"scroll", &"ledger"]:
		assert_true(HandAttachmentRig.set_tool_kind(worker, kind), "set_tool_kind %s accepted" % String(kind))
		info = HandAttachmentRig.get_rig_info(worker)
		assert_eq(info.get("tool_kind", &""), kind, "info records tool kind %s" % String(kind))
		assert_false(felling.visible, "authored axe hidden for %s" % String(kind))
		var tool: Node3D = _attachment_node(worker, "JobTool_" + String(kind))
		assert_not_null(tool, "generated JobTool_%s exists" % String(kind))
		if tool != null:
			assert_eq(tool.get_parent(), right, "JobTool_%s parented under right anchor" % String(kind))
			assert_true(bool(tool.get_meta(HandAttachmentRig.META_EQUIPMENT_ATTACHED, false)), "JobTool_%s carries equipment meta" % String(kind))
			assert_true(tool.visible, "JobTool_%s visible" % String(kind))
			var bounds: AABB = _model_bounds(tool)
			assert_greater(bounds.size.length(), 0.2, "JobTool_%s has visible geometry" % String(kind))
			assert_true(bounds.size.y < 3.0 and bounds.size.x < 3.0, "JobTool_%s stays compact" % String(kind))
		var visible_tools: int = 0
		for tool_name: String in _job_tool_names(worker):
			var tool_node: Node3D = worker.find_child(tool_name, true, false) as Node3D
			if tool_node != null and tool_node.visible:
				visible_tools += 1
		assert_eq(visible_tools, 1, "exactly one generated tool node is visible at a time")
	# Switching back to axe reuses the authored FellingAxe.
	assert_true(HandAttachmentRig.set_tool_kind(worker, &"axe"), "back to axe")
	assert_true(felling.visible, "FellingAxe visible again")
	for entry: Variant in HandAttachmentRig.get_rig_info(worker).get("attachments", []) as Array:
		var record: Dictionary = entry as Dictionary
		if String(record.get("slot", "")) == "tool":
			assert_false((record["node"] as Node3D).visible, "generated tools hidden when axe active")
	# generic / empty restores the profile and records the profile tool kind.
	assert_true(HandAttachmentRig.set_tool_kind(worker, &"generic"), "generic accepted")
	assert_true(felling.visible, "generic restores authored axe")
	assert_eq(HandAttachmentRig.get_rig_info(worker).get("tool_kind", &""), &"axe", "generic restores recorded tool kind")
	assert_true(HandAttachmentRig.set_tool_kind(worker, &"hammer"), "hammer accepted")
	assert_true(HandAttachmentRig.set_tool_kind(worker, &""), "empty tool kind restores profile")
	assert_true(felling.visible, "empty restores authored axe")
	assert_false(HandAttachmentRig.set_tool_kind(worker, &"spaceship"), "unknown tool kind rejected")
	assert_true(felling.visible, "rejected tool kind leaves worker axe visible")
	worker.free()


func test_set_tool_kind_non_bearer_generates_job_tool() -> void:
	var archer: Node3D = PlaceholderModelFactory.build_character_model(&"unit.archer")
	var bow: Node3D = _attachment_node(archer, "Bow")
	assert_not_null(bow, "archer bow attached")
	if bow == null:
		archer.free()
		return
	assert_true(HandAttachmentRig.set_tool_kind(archer, &"rod"), "non-bearer can hold a rod tool")
	assert_false(bow.visible, "profile weapon hidden while tool is active")
	var rod: Node3D = _attachment_node(archer, "JobTool_rod")
	assert_not_null(rod, "JobTool_rod attached to archer")
	if rod != null:
		assert_true(rod.visible, "rod visible")
		assert_eq(rod.get_parent(), HandAttachmentRig.get_hand_anchor(archer, &"right"), "rod in right hand")
	assert_true(HandAttachmentRig.set_tool_kind(archer, &"generic"), "generic restores archer bow")
	assert_true(bow.visible, "bow visible again")
	assert_true(rod != null and not rod.visible, "rod hidden again")
	archer.free()


func test_set_weapon_and_offhand_kind_switch_visibility() -> void:
	var legion: Node3D = PlaceholderModelFactory.build_character_model(&"unit.legionnaire")
	var sword: Node3D = _attachment_node(legion, "Sword")
	var scutum: Node3D = _attachment_node(legion, "Scutum")
	assert_not_null(sword, "legionnaire sword attached")
	assert_not_null(scutum, "legionnaire scutum attached")
	if sword == null or scutum == null:
		legion.free()
		return
	var info: Dictionary = HandAttachmentRig.get_rig_info(legion)
	assert_eq(info.get("weapon_kind", &""), &"sword", "legionnaire weapon kind sword")
	assert_eq(info.get("offhand_kind", &""), &"shield", "legionnaire offhand kind shield")
	assert_true(HandAttachmentRig.set_weapon_kind(legion, &"axe"), "weapon switch to axe accepted")
	assert_false(sword.visible, "profile sword hidden after weapon switch")
	assert_eq(HandAttachmentRig.get_rig_info(legion).get("weapon_kind", &""), &"axe", "weapon kind recorded")
	assert_true(scutum.visible, "offhand stays untouched by weapon switch")
	assert_true(HandAttachmentRig.set_weapon_kind(legion, &"sword"), "weapon restored by profile kind")
	assert_true(sword.visible, "profile sword visible again")
	assert_true(HandAttachmentRig.set_weapon_kind(legion, &"profile"), "profile alias accepted")
	assert_true(sword.visible, "profile alias keeps sword visible")
	assert_true(HandAttachmentRig.set_weapon_kind(legion, &""), "empty weapon kind restores profile")
	assert_true(HandAttachmentRig.set_offhand_kind(legion, &"none"), "offhand none accepted")
	assert_false(scutum.visible, "scutum hidden for offhand none")
	assert_eq(HandAttachmentRig.get_rig_info(legion).get("offhand_kind", &""), &"none", "offhand kind none recorded")
	assert_true(HandAttachmentRig.set_offhand_kind(legion, &"shield"), "offhand shield accepted")
	assert_true(scutum.visible, "scutum visible again")
	assert_true(HandAttachmentRig.set_offhand_kind(legion, &"book"), "offhand book accepted")
	assert_false(scutum.visible, "scutum hidden when offhand is book")
	assert_true(HandAttachmentRig.set_offhand_kind(legion, &"profile"), "offhand profile alias restores shield")
	assert_true(scutum.visible, "scutum visible after profile restore")
	assert_eq(HandAttachmentRig.get_rig_info(legion).get("offhand_kind", &""), &"shield", "profile offhand kind restored")
	assert_false(HandAttachmentRig.set_offhand_kind(legion, &"lantern"), "unknown offhand kind rejected")
	assert_true(scutum.visible, "rejected offhand leaves scutum visible")
	# Tool kind through set_weapon_kind delegates to set_tool_kind for bearers.
	var worker: Node3D = PlaceholderModelFactory.build_character_model(&"unit.worker")
	var felling: Node3D = _attachment_node(worker, "FellingAxe")
	assert_true(HandAttachmentRig.set_weapon_kind(worker, &"pickaxe"), "worker weapon switch to tool kind accepted")
	assert_true(felling != null and not felling.visible, "worker axe hidden when pickaxe tool active")
	assert_eq(HandAttachmentRig.get_rig_info(worker).get("tool_kind", &""), &"pickaxe", "worker tool kind updated via weapon switch")
	assert_true(HandAttachmentRig.set_weapon_kind(worker, &"axe"), "worker weapon switch back to axe accepted")
	assert_true(felling != null and felling.visible, "worker axe visible again")
	worker.free()
	legion.free()
