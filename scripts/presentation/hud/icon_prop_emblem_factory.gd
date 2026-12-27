class_name IconPropEmblemFactory
extends RefCounted
## Low-poly emblem props for technology, action, stance and resource icon keys.
## Called by [IconPropFactory]; every builder returns a fresh primitive-only
## Node3D with a shared plinth so emblems read consistently in 50 px tiles.

const TECH_ACCENTS: Array[StringName] = [&"gold", &"team_blue", &"crimson", &"forest_green", &"royal_purple", &"teal"]


static func build(prop_key: StringName, variant: int = 0) -> Node3D:
	var text: String = String(prop_key)
	if text.begins_with("tech."):
		return _build_tech(prop_key, variant)
	if text.begins_with("action."):
		return _build_action(prop_key, variant)
	if text.begins_with("stance."):
		return _build_stance(prop_key)
	return _build_resource(prop_key, variant)


static func _new_root(node_name: String) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	return root


static func _build_tech(tech_key: StringName, variant: int) -> Node3D:
	match tech_key:
		&"tech.agriculture":
			return _tech_agriculture()
		&"tech.bronze_weapons":
			return _tech_bronze_weapons()
		&"tech.fletching":
			return _tech_fletching()
		&"tech.husbandry":
			return _tech_husbandry()
		&"tech.masonry":
			return _tech_masonry()
		&"tech.toolmaking":
			return _tech_toolmaking()
		&"tech.iron_weapons":
			return _tech_iron_weapons()
		&"tech.bodkin_arrow":
			return _tech_bodkin_arrow()
		&"tech.scale_armor":
			return _tech_scale_armor()
		&"tech.conscription":
			return _tech_conscription()
		&"tech.castle_engineering":
			return _tech_castle_engineering()
		&"tech.veteran_arms":
			return _tech_veteran_arms()
		&"tech.volley_tactics":
			return _tech_volley_tactics()
		&"tech.imperial_guard":
			return _tech_imperial_guard()
		&"tech.imperial_logistics":
			return _tech_imperial_logistics()
		&"tech.chain_mail":
			return _tech_chain_mail()
		&"tech.hunting_tactics":
			return _tech_hunting_tactics()
		&"tech.arms_mastery":
			return _tech_arms_mastery()
		&"tech.engineering_corps":
			return _tech_engineering_corps()
		&"tech.imperial_administration":
			return _tech_imperial_administration()
		_:
			return _tech_generic(variant)


static func _tech_root(prop_key: StringName, radius: float = 0.58) -> Node3D:
	var root: Node3D = _new_root("IconProp_%s" % String(prop_key).replace(".", "_"))
	IconPropFactory.add_pedestal(root, radius, 0.12, &"stone_dark")
	return root


static func _sword(parent: Node3D, base: Vector3, rot_deg: Vector3, blade_mat: StringName = &"steel_light", length: float = 1.15) -> Node3D:
	var sword: Node3D = PlaceholderPalette.group(parent, "Sword", base, rot_deg)
	PlaceholderPalette.box(sword, blade_mat, Vector3(0.17, length, 0.055), Vector3(0.0, length * 0.5 + 0.22, 0.0), Vector3.ZERO, "Blade")
	PlaceholderPalette.prism(sword, blade_mat, Vector3(0.17, 0.24, 0.055), Vector3(0.0, length + 0.33, 0.0), Vector3.ZERO, 0.5, "Tip")
	PlaceholderPalette.box(sword, &"gold_dark", Vector3(0.48, 0.09, 0.10), Vector3(0.0, 0.20, 0.0), Vector3.ZERO, "Guard")
	PlaceholderPalette.cylinder(sword, &"leather_dark", 0.05, 0.055, 0.28, Vector3(0.0, 0.04, 0.0), Vector3.ZERO, 6, "Grip")
	PlaceholderPalette.sphere(sword, &"gold", 0.075, 0.15, Vector3(0.0, -0.10, 0.0), Vector3.ZERO, 6, 3, "Pommel")
	return sword


static func _round_shield(parent: Node3D, pos: Vector3, radius: float, face_mat: StringName, rim_mat: StringName = &"gold") -> Node3D:
	var shield: Node3D = PlaceholderPalette.group(parent, "Shield", pos)
	PlaceholderPalette.cylinder(shield, rim_mat, radius, radius, 0.09, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 12, "Rim")
	PlaceholderPalette.cylinder(shield, face_mat, radius * 0.82, radius * 0.82, 0.11, Vector3(0.0, 0.0, 0.02), Vector3(90.0, 0.0, 0.0), 12, "Face")
	PlaceholderPalette.sphere(shield, rim_mat, radius * 0.20, radius * 0.38, Vector3(0.0, 0.0, 0.11), Vector3.ZERO, 6, 3, "Boss")
	return shield


static func _arrow(parent: Node3D, base: Vector3, rot_deg: Vector3, length: float = 1.25) -> Node3D:
	var arrow: Node3D = PlaceholderPalette.group(parent, "Arrow", base, rot_deg)
	PlaceholderPalette.cylinder(arrow, &"wood_light", 0.035, 0.035, length, Vector3(0.0, length * 0.5, 0.0), Vector3.ZERO, 5, "Shaft")
	PlaceholderPalette.prism(arrow, &"steel_light", Vector3(0.15, 0.24, 0.07), Vector3(0.0, length + 0.08, 0.0), Vector3.ZERO, 0.5, "Head")
	PlaceholderPalette.box(arrow, &"cloth_cream", Vector3(0.16, 0.24, 0.03), Vector3(0.07, 0.16, 0.0), Vector3.ZERO, "FletchA")
	PlaceholderPalette.box(arrow, &"crimson", Vector3(0.16, 0.24, 0.03), Vector3(-0.07, 0.16, 0.0), Vector3.ZERO, "FletchB")
	return arrow


static func _gear(parent: Node3D, pos: Vector3, radius: float, mat_id: StringName = &"gold", teeth: int = 8) -> Node3D:
	var gear: Node3D = PlaceholderPalette.group(parent, "Gear", pos, Vector3(90.0, 0.0, 0.0))
	PlaceholderPalette.cylinder(gear, mat_id, radius, radius, 0.13, Vector3.ZERO, Vector3.ZERO, 12, "Wheel")
	PlaceholderPalette.cylinder(gear, &"iron_dark", radius * 0.30, radius * 0.30, 0.16, Vector3.ZERO, Vector3.ZERO, 8, "Hub")
	for index: int in range(teeth):
		var angle: float = TAU * float(index) / float(teeth)
		PlaceholderPalette.box(gear, mat_id, Vector3(radius * 0.34, radius * 0.28, 0.12),
			Vector3(cos(angle) * radius * 1.04, sin(angle) * radius * 1.04, 0.0),
			Vector3(0.0, 0.0, rad_to_deg(angle)), "Tooth")
	return gear


static func _tech_generic(variant: int) -> Node3D:
	var root: Node3D = _tech_root(&"tech.generic")
	var accent: StringName = TECH_ACCENTS[posmod(variant, TECH_ACCENTS.size())]
	match posmod(variant / 6, 3):
		0:
			_gear(root, Vector3(0.0, 0.86, 0.0), 0.42, accent, 8)
			PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.34, 0.46, 0.10), Vector3(0.0, 0.58, 0.20), Vector3(-16.0, 0.0, 0.0), "Tome")
		1:
			_round_shield(root, Vector3(0.0, 0.80, 0.0), 0.46, accent)
			_sword(root, Vector3(0.0, 0.36, 0.16), Vector3(0.0, 0.0, 18.0), &"steel_light", 0.85)
		_:
			PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.62, 0.78, 0.12), Vector3(0.0, 0.78, 0.0), Vector3(-8.0, 0.0, 0.0), "Scroll")
			PlaceholderPalette.cylinder(root, accent, 0.22, 0.22, 0.60, Vector3(0.0, 1.16, -0.03), Vector3(0.0, 0.0, 90.0), 8, "Roller")
			PlaceholderPalette.sphere(root, &"gold_bright", 0.11, 0.22, Vector3(0.0, 0.68, 0.10), Vector3.ZERO, 6, 3, "Seal")
	return root


# --- Technologies -----------------------------------------------------------

static func _tech_agriculture() -> Node3D:
	var root: Node3D = _tech_root(&"tech.agriculture")
	for index: int in range(5):
		var angle: float = TAU * float(index) / 5.0
		PlaceholderPalette.cylinder(root, &"hay", 0.055, 0.065, 1.05,
			Vector3(cos(angle) * 0.10, 0.66, sin(angle) * 0.10),
			Vector3(sin(angle) * 10.0, 0.0, -cos(angle) * 10.0), 5, "WheatStalk")
		PlaceholderPalette.sphere(root, &"gold_ore", 0.075, 0.16,
			Vector3(cos(angle) * 0.20, 1.18, sin(angle) * 0.20), Vector3.ZERO, 5, 3, "WheatHead")
	PlaceholderPalette.cylinder(root, &"crimson", 0.20, 0.20, 0.13, Vector3(0.0, 0.62, 0.0), Vector3.ZERO, 8, "SheafTie")
	PlaceholderPalette.cylinder(root, &"wood", 0.05, 0.055, 0.95, Vector3(0.42, 0.56, 0.18), Vector3(0.0, 0.0, -28.0), 5, "SickleHandle")
	PlaceholderPalette.torus(root, &"steel_light", 0.17, 0.31, Vector3(0.62, 0.96, 0.18), Vector3(90.0, 0.0, 0.0), 8, 4, "SickleBlade")
	return root


static func _tech_bronze_weapons() -> Node3D:
	var root: Node3D = _tech_root(&"tech.bronze_weapons")
	_sword(root, Vector3(0.12, 0.36, 0.18), Vector3(0.0, 0.0, -10.0), &"bronze", 1.05)
	_round_shield(root, Vector3(-0.18, 0.80, -0.10), 0.46, &"bronze", &"gold_bright")
	PlaceholderPalette.box(root, &"gold_dark", Vector3(0.36, 0.10, 0.14), Vector3(-0.18, 0.80, 0.10), Vector3.ZERO, "ShieldBand")
	return root


static func _tech_fletching() -> Node3D:
	var root: Node3D = _tech_root(&"tech.fletching")
	var target: Node3D = PlaceholderPalette.group(root, "Target", Vector3(0.0, 0.86, -0.12))
	PlaceholderPalette.cylinder(target, &"target_cream", 0.48, 0.48, 0.12, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 12, "T1")
	PlaceholderPalette.cylinder(target, &"target_red", 0.34, 0.34, 0.14, Vector3(0.0, 0.0, 0.01), Vector3(90.0, 0.0, 0.0), 12, "T2")
	PlaceholderPalette.cylinder(target, &"target_cream", 0.20, 0.20, 0.16, Vector3(0.0, 0.0, 0.02), Vector3(90.0, 0.0, 0.0), 12, "T3")
	PlaceholderPalette.cylinder(target, &"target_red", 0.08, 0.08, 0.18, Vector3(0.0, 0.0, 0.03), Vector3(90.0, 0.0, 0.0), 8, "T4")
	_arrow(root, Vector3(-0.12, 0.50, 0.26), Vector3(-12.0, 0.0, 14.0), 1.0)
	_arrow(root, Vector3(0.16, 0.46, 0.28), Vector3(-10.0, 0.0, -16.0), 0.95)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.14, 0.50, 0.14), Vector3(0.0, 0.30, -0.24), Vector3.ZERO, "Stand")
	return root


static func _tech_husbandry() -> Node3D:
	var root: Node3D = _tech_root(&"tech.husbandry")
	# Golden horseshoe arch over a hay bale and fence rail.
	PlaceholderPalette.torus(root, &"gold_bright", 0.24, 0.42, Vector3(0.0, 1.00, 0.0), Vector3(90.0, 0.0, 0.0), 10, 5, "Horseshoe")
	PlaceholderPalette.box(root, &"gold", Vector3(0.20, 0.16, 0.18), Vector3(-0.30, 0.62, 0.0), Vector3(0.0, 0.0, 12.0), "ShoeEndL")
	PlaceholderPalette.box(root, &"gold", Vector3(0.20, 0.16, 0.18), Vector3(0.30, 0.62, 0.0), Vector3(0.0, 0.0, -12.0), "ShoeEndR")
	PlaceholderPalette.box(root, &"hay", Vector3(0.78, 0.42, 0.46), Vector3(0.0, 0.36, 0.20), Vector3.ZERO, "HayBale")
	PlaceholderPalette.box(root, &"rope", Vector3(0.84, 0.07, 0.50), Vector3(0.0, 0.36, 0.20), Vector3.ZERO, "BaleTie")
	return root


static func _tech_masonry() -> Node3D:
	var root: Node3D = _tech_root(&"tech.masonry")
	PlaceholderPalette.box(root, &"stone", Vector3(0.84, 0.30, 0.52), Vector3(0.0, 0.31, 0.0), Vector3.ZERO, "Block1")
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.58, 0.28, 0.46), Vector3(-0.10, 0.60, 0.0), Vector3.ZERO, "Block2")
	PlaceholderPalette.box(root, &"stone", Vector3(0.38, 0.26, 0.40), Vector3(0.10, 0.87, 0.0), Vector3.ZERO, "Block3")
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.34, 0.05, 0.22), Vector3(0.46, 0.78, 0.16), Vector3(0.0, 0.0, -20.0), "Trowel")
	PlaceholderPalette.cylinder(root, &"wood", 0.045, 0.05, 0.32, Vector3(0.64, 0.90, 0.16), Vector3(0.0, 0.0, -20.0), 5, "TrowelGrip")
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.44, 0.06, 0.12), Vector3(0.0, 0.72, 0.30), Vector3.ZERO, "Level")
	return root


static func _tech_toolmaking() -> Node3D:
	var root: Node3D = _tech_root(&"tech.toolmaking")
	# Anvil with a raised hammer.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.52, 0.20, 0.42), Vector3(0.0, 0.22, 0.0), Vector3.ZERO, "Stump")
	PlaceholderPalette.box(root, &"steel_black", Vector3(0.40, 0.16, 0.30), Vector3(0.0, 0.40, 0.0), Vector3.ZERO, "AnvilWaist")
	PlaceholderPalette.box(root, &"steel", Vector3(0.86, 0.20, 0.34), Vector3(0.0, 0.58, 0.0), Vector3.ZERO, "AnvilTop")
	PlaceholderPalette.prism(root, &"steel", Vector3(0.30, 0.20, 0.30), Vector3(0.56, 0.58, 0.0), Vector3(0.0, 0.0, -90.0), 0.15, "AnvilHorn")
	PlaceholderPalette.cylinder(root, &"wood_light", 0.05, 0.055, 1.00, Vector3(-0.26, 1.02, 0.14), Vector3(0.0, 0.0, 22.0), 5, "HammerHandle")
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.42, 0.20, 0.20), Vector3(-0.44, 1.48, 0.14), Vector3(0.0, 0.0, 22.0), "HammerHead")
	return root


static func _tech_iron_weapons() -> Node3D:
	var root: Node3D = _tech_root(&"tech.iron_weapons")
	PlaceholderPalette.box(root, &"steel_black", Vector3(0.40, 0.18, 0.32), Vector3(-0.24, 0.34, -0.06), Vector3.ZERO, "AnvilBase")
	PlaceholderPalette.box(root, &"steel", Vector3(0.72, 0.18, 0.34), Vector3(-0.24, 0.54, -0.06), Vector3.ZERO, "AnvilTop")
	_sword(root, Vector3(0.18, 0.34, 0.16), Vector3(0.0, 0.0, 8.0), &"steel_blued", 1.22)
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.30, 0.12, 0.10), Vector3(0.28, 0.66, 0.20), Vector3(0.0, 0.0, 8.0), "Fuller")
	return root


static func _tech_bodkin_arrow() -> Node3D:
	var root: Node3D = _tech_root(&"tech.bodkin_arrow")
	_round_shield(root, Vector3(-0.10, 0.82, -0.10), 0.44, &"crimson", &"gold_dark")
	_arrow(root, Vector3(0.22, 0.42, 0.30), Vector3(-18.0, 0.0, -16.0), 1.28)
	PlaceholderPalette.cylinder(root, &"steel_light", 0.075, 0.02, 0.34, Vector3(0.10, 1.55, 0.16), Vector3(0.0, 0.0, -16.0), 5, "BodkinTip")
	return root


static func _tech_scale_armor() -> Node3D:
	var root: Node3D = _tech_root(&"tech.scale_armor")
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.66, 0.92, 0.26), Vector3(0.0, 0.80, 0.0), Vector3.ZERO, "Cuirass")
	PlaceholderPalette.box(root, &"steel_blued", Vector3(0.58, 0.16, 0.30), Vector3(0.0, 1.20, 0.0), Vector3.ZERO, "Collar")
	for row: int in range(4):
		for col: int in range(4):
			var mat_id: StringName = &"steel_light" if (row + col) % 2 == 0 else &"steel_blued"
			PlaceholderPalette.box(root, mat_id, Vector3(0.15, 0.16, 0.06),
				Vector3(-0.20 + 0.135 * float(col), 0.50 + 0.20 * float(row), 0.15),
				Vector3(0.0, 0.0, 45.0), "Scale")
	PlaceholderPalette.sphere(root, &"steel_light", 0.22, 0.36, Vector3(-0.42, 1.14, 0.0), Vector3.ZERO, 7, 4, "PauldronL")
	PlaceholderPalette.sphere(root, &"steel_light", 0.22, 0.36, Vector3(0.42, 1.14, 0.0), Vector3.ZERO, 7, 4, "PauldronR")
	return root


static func _tech_conscription() -> Node3D:
	var root: Node3D = _tech_root(&"tech.conscription")
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.52, 0.74, 0.10), Vector3(0.0, 0.72, 0.08), Vector3(-8.0, 0.0, 0.0), "Proclamation")
	PlaceholderPalette.cylinder(root, &"gold", 0.12, 0.12, 0.58, Vector3(0.0, 1.11, 0.03), Vector3(0.0, 0.0, 90.0), 8, "RollerTop")
	PlaceholderPalette.cylinder(root, &"gold", 0.12, 0.12, 0.58, Vector3(0.0, 0.34, 0.12), Vector3(0.0, 0.0, 90.0), 8, "RollerBottom")
	PlaceholderPalette.sphere(root, &"crimson", 0.13, 0.25, Vector3(0.0, 0.70, 0.14), Vector3.ZERO, 6, 3, "WaxSeal")
	PlaceholderPalette.cylinder(root, &"wood", 0.04, 0.05, 1.70, Vector3(0.44, 0.95, -0.14), Vector3(0.0, 0.0, -8.0), 5, "SpearShaft")
	PlaceholderPalette.prism(root, &"steel_light", Vector3(0.18, 0.34, 0.08), Vector3(0.32, 1.92, -0.14), Vector3(0.0, 0.0, -8.0), 0.5, "SpearTip")
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.26, 0.22, 0.05), Vector3(0.52, 1.62, -0.10), Vector3(0.0, 0.0, -8.0), "Pennant")
	return root
