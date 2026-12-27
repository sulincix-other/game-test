class_name SharedCharacterFactory
extends RefCounted
## Shared (non-nation) unit models added after the wave-2 roster.
## Currently the conversion Priest: hooded ivory-and-gold robed cleric with a
## pointed mitre, a sun-disc staff and a prayer book hanging from the belt.
## Primitives only, cached PlaceholderPalette materials, feet on y = 0, front +Z.


static func build(key: StringName) -> Node3D:
	match key:
		&"unit.priest":
			return _build_priest()
		_:
			push_warning("SharedCharacterFactory: unknown shared character key '%s'." % String(key))
			return null


static func _build_priest() -> Node3D:
	var root := CharacterModelFactory._new_root("PriestUnitModel")
	# Floor-length ivory robe over a wide gold hem with team-blue piping.
	PlaceholderPalette.cylinder(root, &"gold_dark", 0.50, 0.55, 0.14, Vector3(0.0, 0.07, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.cylinder(root, &"ivory", 0.31, 0.50, 1.10, Vector3(0.0, 0.66, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.torus(root, &"gold", 0.44, 0.51, Vector3(0.0, 0.26, 0.0), Vector3.ZERO, 12, 4)
	PlaceholderPalette.torus(root, &"team_blue", 0.37, 0.41, Vector3(0.0, 0.36, 0.0), Vector3.ZERO, 12, 4)
	for fold_x: float in [-0.25, 0.25]:
		PlaceholderPalette.box(root, &"ivory", Vector3(0.08, 0.90, 0.065), Vector3(fold_x, 0.60, 0.37), Vector3(-9.0, 0.0, fold_x * -20.0))
		PlaceholderPalette.box(root, &"gold", Vector3(0.035, 0.84, 0.055), Vector3(fold_x * 0.5, 0.61, 0.405), Vector3(-9.0, 0.0, fold_x * -10.0))
	# Front stole: team-blue band with gold fringe and diamond embroideries.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.20, 0.96, 0.05), Vector3(0.0, 0.70, 0.40), Vector3(-7.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.22, 0.065, 0.055), Vector3(0.0, 0.24, 0.455))
	for star_y: float in [0.86, 0.66, 0.46]:
		PlaceholderPalette.box(root, &"gold_bright", Vector3(0.075, 0.075, 0.04), Vector3(0.0, star_y, 0.435), Vector3(0.0, 0.0, 45.0))
	# Team-blue waist sash with gold cord, sun buckle and hanging tassel.
	PlaceholderPalette.cylinder(root, &"team_blue", 0.335, 0.365, 0.15, Vector3(0.0, 1.10, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.cylinder(root, &"gold", 0.36, 0.37, 0.055, Vector3(0.0, 1.10, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.055, 0.09, Vector3(0.0, 1.10, 0.36), Vector3.ZERO, 6, 3)
	PlaceholderPalette.torus(root, &"gold", 0.055, 0.08, Vector3(0.0, 1.10, 0.365), Vector3(90.0, 0.0, 0.0), 8, 4)
	PlaceholderPalette.box(root, &"gold", Vector3(0.04, 0.30, 0.04), Vector3(0.30, 0.94, 0.24), Vector3(-8.0, 0.0, 10.0))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.042, 0.07, Vector3(0.32, 0.78, 0.27), Vector3.ZERO, 5, 2)
	# Ivory torso with a layered gold shoulder mantle, chest sun emblem and blue trim.
	PlaceholderPalette.box(root, &"ivory", Vector3(0.62, 0.58, 0.40), Vector3(0.0, 1.42, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.64, 0.085, 0.42), Vector3(0.0, 1.15, 0.0))
	PlaceholderPalette.box(root, &"ivory", Vector3(0.86, 0.20, 0.48), Vector3(0.0, 1.68, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.88, 0.07, 0.50), Vector3(0.0, 1.59, -0.02))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.90, 0.045, 0.52), Vector3(0.0, 1.77, -0.02))
	PlaceholderPalette.box(root, &"ivory", Vector3(0.56, 0.20, 0.16), Vector3(0.0, 1.82, -0.20), Vector3(-24.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.58, 0.055, 0.17), Vector3(0.0, 1.92, -0.24), Vector3(-24.0, 0.0, 0.0))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.085, 0.14, Vector3(0.0, 1.40, 0.215), Vector3.ZERO, 8, 3)
	PlaceholderPalette.torus(root, &"gold", 0.09, 0.13, Vector3(0.0, 1.40, 0.21), Vector3(90.0, 0.0, 0.0), 12, 4)
	PlaceholderPalette.sphere(root, &"sun_orange", 0.05, 0.08, Vector3(0.0, 1.40, 0.245), Vector3.ZERO, 6, 3)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(root, &"gold_bright", 0.05, 0.085, Vector3(side * 0.35, 1.72, 0.20), Vector3.ZERO, 6, 2)
		PlaceholderPalette.prism(root, &"ivory", Vector3(0.26, 0.32, 0.40), Vector3(side * 0.46, 1.57, -0.02), Vector3(0.0, 0.0, side * -20.0))
		PlaceholderPalette.box(root, &"gold", Vector3(0.28, 0.06, 0.42), Vector3(side * 0.50, 1.42, -0.02), Vector3(0.0, 0.0, side * -20.0))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.06, 0.42, 0.05), Vector3(side * 0.24, 1.44, 0.205))
	# Long hooded ivory cloak with gold hem and a team-blue-dark inner fold.
	Wave2CharacterFactory._add_cape(root, "PriestCloak", Vector3(0.0, 1.66, -0.25), 0.84, 1.26, &"ivory", &"gold", 12.0)
	# Bell sleeves with gold cuffs and blue bands: left hand rests by the book.
	var arm_left := CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-36.0, 0.0, -16.0), &"ivory", &"skin", 0.58, 0.21, 0.40, 1.60)
	for arm: Node3D in [arm_left, CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-54.0, 0.0, 18.0), &"ivory", &"skin", 0.58, 0.21, 0.40, 1.60)]:
		PlaceholderPalette.cylinder(arm, &"ivory", 0.16, 0.24, 0.26, Vector3(0.0, -0.50, 0.0), Vector3.ZERO, 8)
		PlaceholderPalette.torus(arm, &"gold", 0.21, 0.27, Vector3(0.0, -0.61, 0.0), Vector3.ZERO, 8, 4)
		PlaceholderPalette.box(arm, &"team_blue", Vector3(0.20, 0.08, 0.21), Vector3(0.0, -0.30, 0.0))
		PlaceholderPalette.sphere(arm, &"skin", 0.075, 0.14, Vector3(0.0, -0.70, 0.02), Vector3.ZERO, 6, 3)
	# Head framed by the ivory hood with gold edging and a team-blue collar tab.
	CharacterModelFactory._add_head(root, 1.80)
	PlaceholderPalette.box(root, &"ivory", Vector3(0.42, 0.32, 0.20), Vector3(0.0, 1.97, -0.14))
	PlaceholderPalette.prism(root, &"ivory", Vector3(0.38, 0.38, 0.32), Vector3(0.0, 2.10, -0.22), Vector3(-22.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.14, 0.22, 0.06), Vector3(0.0, 1.58, 0.21))
	PlaceholderPalette.box(root, &"gold", Vector3(0.17, 0.05, 0.065), Vector3(0.0, 1.68, 0.215))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"ivory", Vector3(0.085, 0.44, 0.32), Vector3(side * 0.22, 1.86, -0.02))
		PlaceholderPalette.box(root, &"gold", Vector3(0.055, 0.40, 0.07), Vector3(side * 0.20, 1.82, 0.15))
	# Tall pointed ivory mitre with a team-blue base band, gold stripes, sun badge and cross finial.
	PlaceholderPalette.box(root, &"ivory", Vector3(0.34, 0.26, 0.34), Vector3(0.0, 2.16, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.365, 0.085, 0.365), Vector3(0.0, 2.04, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.37, 0.045, 0.37), Vector3(0.0, 2.10, 0.0))
	PlaceholderPalette.prism(root, &"ivory", Vector3(0.34, 0.46, 0.32), Vector3(0.0, 2.52, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.08, 0.50, 0.035), Vector3(0.0, 2.48, 0.16))
	PlaceholderPalette.box(root, &"gold", Vector3(0.35, 0.055, 0.035), Vector3(0.0, 2.38, 0.168))
	PlaceholderPalette.sphere(root, &"sun_orange", 0.055, 0.09, Vector3(0.0, 2.22, 0.185), Vector3.ZERO, 6, 3)
	PlaceholderPalette.torus(root, &"gold_bright", 0.058, 0.085, Vector3(0.0, 2.22, 0.18), Vector3(90.0, 0.0, 0.0), 10, 4)
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.06, 0.18, 0.06), Vector3(0.0, 2.84, 0.0))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.16, 0.055, 0.06), Vector3(0.0, 2.86, 0.0))
	# Prayer book hanging from the belt at the left hip: leather covers, cream pages,
	# gold clasp and corner, team-blue ribbon marker and a leather belt loop.
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.06, 0.28, 0.06), Vector3(-0.40, 1.08, 0.23), Vector3(-16.0, 0.0, 8.0))
	var book := PlaceholderPalette.group(root, "PrayerBook", Vector3(-0.44, 0.86, 0.31), Vector3(0.0, -22.0, -10.0))
	PlaceholderPalette.box(book, &"cloth_cream", Vector3(0.22, 0.30, 0.09), Vector3.ZERO)
	PlaceholderPalette.box(book, &"leather_dark", Vector3(0.27, 0.34, 0.035), Vector3(0.0, 0.0, 0.05))
	PlaceholderPalette.box(book, &"leather_dark", Vector3(0.27, 0.34, 0.035), Vector3(0.0, 0.0, -0.05))
	PlaceholderPalette.box(book, &"leather_dark", Vector3(0.05, 0.34, 0.13), Vector3(-0.125, 0.0, 0.0))
	PlaceholderPalette.box(book, &"gold", Vector3(0.07, 0.10, 0.045), Vector3(0.115, 0.0, 0.065))
	PlaceholderPalette.box(book, &"gold_bright", Vector3(0.075, 0.075, 0.04), Vector3(0.0, 0.05, 0.075), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(book, &"team_blue", Vector3(0.055, 0.42, 0.03), Vector3(0.02, -0.20, 0.075))
	PlaceholderPalette.box(book, &"team_blue_light", Vector3(0.02, 0.18, 0.035), Vector3(0.02, -0.26, 0.078))
	# Gold-banded pilgrim staff crowned with a glowing sun-disc emblem and blue ribbon.
	var staff := PlaceholderPalette.group(root, "PriestStaff", Vector3(0.62, 0.0, 0.30), Vector3(0.0, 0.0, -3.0))
	PlaceholderPalette.cylinder(staff, &"wood_light", 0.035, 0.055, 2.16, Vector3(0.0, 1.08, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(staff, &"gold", 0.07, 0.085, 0.13, Vector3(0.0, 0.065, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(staff, &"gold", 0.06, 0.06, 0.30, Vector3(0.0, 1.34, 0.0), Vector3.ZERO, 8)
	for collar_y: float in [0.52, 0.98, 1.72, 2.02]:
		PlaceholderPalette.torus(staff, &"gold_bright", 0.055, 0.085, Vector3(0.0, collar_y, 0.0), Vector3.ZERO, 8, 4)
	PlaceholderPalette.cylinder(staff, &"gold", 0.06, 0.075, 0.12, Vector3(0.0, 2.20, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.torus(staff, &"gold", 0.12, 0.18, Vector3(0.0, 2.36, 0.0), Vector3(90.0, 0.0, 0.0), 12, 4)
	NationCharacterFactory._add_sun_disc(staff, Vector3(0.0, 2.36, 0.0), 0.20, 8)
	PlaceholderPalette.torus(staff, &"holy_glow", 0.225, 0.255, Vector3(0.0, 2.36, 0.02), Vector3(90.0, 0.0, 0.0), 16, 4)
	PlaceholderPalette.box(staff, &"team_blue", Vector3(0.09, 0.44, 0.03), Vector3(0.16, 2.02, 0.0), Vector3(0.0, 0.0, 8.0))
	PlaceholderPalette.box(staff, &"team_blue_light", Vector3(0.04, 0.20, 0.035), Vector3(0.17, 2.14, 0.0), Vector3(0.0, 0.0, 8.0))
	return root

