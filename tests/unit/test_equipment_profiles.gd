extends "res://tests/framework/test_case.gd"
## Unit tests for EquipmentProfiles: every humanoid factory key has a valid
## explicit profile; non-humanoid keys (siege, hound, ships) have none.


func _humanoid_and_non_humanoid_keys() -> Dictionary:
	var humanoid: Array[StringName] = []
	var non_humanoid: Array[StringName] = []
	for key: StringName in PlaceholderModelFactory.CHARACTER_KEYS:
		var model: Node3D = CharacterModelFactory.build(key)
		if model == null:
			continue
		var has_arms: bool = model.find_child("ArmLeft", true, false) != null \
			and model.find_child("ArmRight", true, false) != null
		if has_arms:
			humanoid.append(key)
		else:
			non_humanoid.append(key)
		model.free()
	return {"humanoid": humanoid, "non_humanoid": non_humanoid}


func test_every_humanoid_key_is_profiled_and_non_humanoids_excluded() -> void:
	var split: Dictionary = _humanoid_and_non_humanoid_keys()
	var humanoid: Array = split["humanoid"] as Array
	var non_humanoid: Array = split["non_humanoid"] as Array
	assert_eq(humanoid.size(), 55, "expected 55 humanoid character keys")
	assert_true(non_humanoid.size() >= 12, "expected at least 12 non-humanoid keys")
	for key: Variant in humanoid:
		assert_true(EquipmentProfiles.has_profile(key as StringName), "%s must have a profile" % String(key))
	for key: Variant in non_humanoid:
		assert_false(EquipmentProfiles.has_profile(key as StringName), "%s must not have a profile" % String(key))
		assert_true(EquipmentProfiles.get_profile(key as StringName).is_empty(), "non-humanoid profile must be empty")
	assert_true(EquipmentProfiles.has_profile(&"unit.priest"), "priest profile must exist")
	assert_true(EquipmentProfiles.get_all_profile_keys().size() == 55, "profile key count must be 55")


func test_profile_fields_are_valid() -> void:
	for key: StringName in EquipmentProfiles.get_all_profile_keys():
		assert_true(PlaceholderModelFactory.CHARACTER_KEYS.has(key), "%s must be a known character key" % String(key))
		var profile: Dictionary = EquipmentProfiles.get_profile(key)
		var weapon_kind: StringName = profile.get("weapon_kind", &"") as StringName
		var primary_hand: StringName = profile.get("primary_hand", &"") as StringName
		var offhand_kind: StringName = profile.get("offhand_kind", &"") as StringName
		assert_true(EquipmentProfiles.WEAPON_KINDS.has(weapon_kind), "%s weapon_kind %s invalid" % [String(key), String(weapon_kind)])
		assert_true(EquipmentProfiles.PRIMARY_HANDS.has(primary_hand), "%s primary_hand invalid" % String(key))
		assert_true(EquipmentProfiles.OFFHAND_KINDS.has(offhand_kind), "%s offhand_kind invalid" % String(key))
		var weapon_nodes: Array = profile.get("weapon_nodes", []) as Array
		var offhand_nodes: Array = profile.get("offhand_nodes", []) as Array
		assert_true(weapon_nodes is Array[StringName], "%s weapon_nodes must be typed" % String(key))
		assert_true(offhand_nodes is Array[StringName], "%s offhand_nodes must be typed" % String(key))
		if weapon_kind == &"unarmed":
			assert_eq(weapon_nodes.size(), 0, "%s unarmed profile carries no weapon nodes" % String(key))
		else:
			assert_greater(float(weapon_nodes.size()), 0.0, "%s armed profile needs weapon nodes" % String(key))
		if offhand_kind == &"none":
			assert_eq(offhand_nodes.size(), 0, "%s with no offhand must not list offhand nodes" % String(key))
		else:
			assert_greater(float(offhand_nodes.size()), 0.0, "%s offhand kind needs offhand nodes" % String(key))
		if primary_hand == &"left":
			assert_eq(offhand_kind, &"none", "%s left-handed primary should not also carry an offhand" % String(key))


func test_representative_weapon_and_offhand_assignments() -> void:
	var archer: Dictionary = EquipmentProfiles.get_profile(&"unit.archer")
	assert_eq(archer["weapon_kind"], &"bow")
	assert_eq(archer["primary_hand"], &"left")
	assert_eq(archer["weapon_nodes"], [&"Bow"] as Array[StringName])

	var priest: Dictionary = EquipmentProfiles.get_profile(&"unit.priest")
	assert_eq(priest["weapon_kind"], &"staff")
	assert_eq(priest["primary_hand"], &"right")
	assert_eq(priest["weapon_nodes"], [&"PriestStaff"] as Array[StringName])
	assert_eq(priest["offhand_kind"], &"book")
	assert_eq(priest["offhand_nodes"], [&"PrayerBook"] as Array[StringName])

	var commander: Dictionary = EquipmentProfiles.get_profile(&"hero.commander")
	assert_eq(commander["weapon_kind"], &"sword")
	assert_eq(commander["offhand_kind"], &"banner")
	assert_eq(commander["offhand_nodes"], [&"Banner"] as Array[StringName])

	var berserker: Dictionary = EquipmentProfiles.get_profile(&"unit.berserker")
	assert_eq(berserker["weapon_kind"], &"dual_axe")
	assert_eq(berserker["primary_hand"], &"both")
	assert_eq(berserker["weapon_nodes"], [&"WarAxeLeft", &"WarAxeRight"] as Array[StringName])

	var worker: Dictionary = EquipmentProfiles.get_profile(&"unit.worker")
	assert_eq(worker["weapon_kind"], &"axe")
	assert_eq(worker["weapon_nodes"], [&"FellingAxe"] as Array[StringName])
	assert_true(bool(worker["tool_bearer"]), "worker must be a tool bearer for B2 job tools")

	var fallen: Dictionary = EquipmentProfiles.get_profile(&"unit.dragon")
	assert_true(fallen.is_empty(), "unknown key returns empty profile")


func test_profile_nodes_exist_on_factory_models() -> void:
	for key: StringName in EquipmentProfiles.get_all_profile_keys():
		var profile: Dictionary = EquipmentProfiles.get_profile(key)
		var model: Node3D = CharacterModelFactory.build(key)
		assert_not_null(model, "%s must build" % String(key))
		if model == null:
			continue
		for node_name: StringName in profile["weapon_nodes"] as Array[StringName]:
			assert_not_null(model.find_child(String(node_name), true, false), "%s missing weapon node %s" % [String(key), String(node_name)])
		for node_name: StringName in profile["offhand_nodes"] as Array[StringName]:
			assert_not_null(model.find_child(String(node_name), true, false), "%s missing offhand node %s" % [String(key), String(node_name)])
		model.free()


func test_describe_reports_profile_or_absence() -> void:
	var priest_text: String = EquipmentProfiles.describe(&"unit.priest")
	assert_true(priest_text.contains("staff"), "describe should mention weapon kind")
	assert_true(priest_text.contains("PriestStaff"), "describe should mention weapon nodes")
	assert_true(priest_text.contains("PrayerBook"), "describe should mention offhand nodes")
	var ship_text: String = EquipmentProfiles.describe(&"unit.flagship")
	assert_true(ship_text.contains("no equipment profile"), "non-humanoid describe should say no profile")
	assert_true(EquipmentProfiles.is_tool_kind(&"pickaxe"), "pickaxe is a tool kind")
	assert_true(EquipmentProfiles.is_tool_kind(&"axe"), "axe is shared between weapon and tool kinds")
