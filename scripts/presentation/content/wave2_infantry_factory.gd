class_name Wave2InfantryFactory
extends RefCounted
## Wave-2 dismounted units: Hunter, Axeman, Assassin, Foot Knight, Legionnaire,
## Monk, War Priest and Warlord. Primitives only, feet on y = 0, front +Z.


static func build(key: StringName) -> Node3D:
	match key:
		&"unit.hunter":
			return _build_hunter()
		&"unit.axeman":
			return _build_axeman()
		&"unit.assassin":
			return _build_assassin()
		&"unit.foot_knight":
			return _build_foot_knight()
		&"unit.legionnaire":
			return _build_legionnaire()
		&"unit.monk":
			return _build_monk()
		&"unit.war_priest":
			return _build_war_priest()
		&"unit.warlord":
			return _build_warlord()
		_:
			push_warning("Wave2InfantryFactory: unknown key '%s'." % String(key))
			return null


static func _build_hunter() -> Node3D:
	var root := CharacterModelFactory._new_root("HunterUnitModel")
	CharacterModelFactory._add_legs(root, &"forest_dark", &"leather_dark", 0.84, 0.15, 0.16)
	# Olive forester tunic under a leather jerkin, belt with brass buckle and pouch.
	PlaceholderPalette.box(root, &"cloth_olive", Vector3(0.52, 0.34, 0.36), Vector3(0.0, 0.86, 0.0))
	PlaceholderPalette.box(root, &"cloth_olive", Vector3(0.54, 0.58, 0.36), Vector3(0.0, 1.24, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.58, 0.42, 0.40), Vector3(0.0, 1.22, 0.0))
	PlaceholderPalette.box(root, &"leather_light", Vector3(0.16, 0.42, 0.05), Vector3(-0.16, 1.24, 0.205), Vector3(0.0, 0.0, 8.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.62, 0.11, 0.42), Vector3(0.0, 0.96, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.12, 0.13, 0.05), Vector3(0.0, 0.96, 0.22))
	# Game pouch at the right hip with hare ears and a fowl tail feather.
	var pouch := PlaceholderPalette.group(root, "GamePouch", Vector3(0.34, 0.84, 0.12), Vector3(0.0, 14.0, 0.0))
	PlaceholderPalette.box(pouch, &"leather", Vector3(0.24, 0.26, 0.18), Vector3(0.0, -0.10, 0.0))
	PlaceholderPalette.box(pouch, &"leather_light", Vector3(0.26, 0.10, 0.20), Vector3(0.0, 0.03, 0.0))
	PlaceholderPalette.box(pouch, &"fur", Vector3(0.14, 0.18, 0.14), Vector3(0.0, 0.12, 0.02))
	PlaceholderPalette.prism(pouch, &"fur", Vector3(0.06, 0.26, 0.05), Vector3(-0.05, 0.30, 0.0), Vector3(0.0, 0.0, 12.0))
	PlaceholderPalette.prism(pouch, &"fur_dark", Vector3(0.06, 0.24, 0.05), Vector3(0.06, 0.29, 0.0), Vector3(0.0, 0.0, -16.0))
	PlaceholderPalette.prism(pouch, &"cloth_cream", Vector3(0.07, 0.22, 0.04), Vector3(0.10, 0.18, 0.09), Vector3(0.0, 0.0, -38.0))
	# Quiver slung across the back and a short skinning knife on the left hip.
	CharacterModelFactory._add_quiver(root, Vector3(-0.18, 1.42, -0.27), Vector3(0.0, 0.0, 24.0))
	CharacterModelFactory._add_dagger(root, Vector3(-0.30, 0.94, 0.14), Vector3(0.0, 0.0, 14.0))
	# Weatherproof forest cloak, mantle and team-blue clasp.
	Wave2CharacterFactory._add_cape(root, "Cloak", Vector3(0.0, 1.52, -0.22), 0.60, 0.92, &"forest_dark", &"leather_light", 11.0)
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.72, 0.20, 0.46), Vector3(0.0, 1.52, -0.02))
	PlaceholderPalette.sphere(root, &"team_blue_light", 0.07, 0.12, Vector3(0.18, 1.56, 0.22), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.14, 0.07, 0.05), Vector3(0.18, 1.48, 0.23))
	# Arms: left extends the bow, right draws the string; blue armband on the sleeve.
	CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-64.0, 0.0, -12.0), &"forest_green", &"leather_light", 0.58, 0.16, 0.37, 1.44)
	var arm_right := CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-52.0, 0.0, 24.0), &"forest_green", &"leather_light", 0.58, 0.16, 0.37, 1.44)
	PlaceholderPalette.box(arm_right, &"team_blue", Vector3(0.18, 0.075, 0.20), Vector3(0.0, -0.22, 0.0))
	# Tall hunting bow with nocked arrow, plus hood with a jaunty blue feather.
	CharacterModelFactory._add_bow(root, Vector3(-0.52, 1.10, 0.34), Vector3(0.0, -8.0, -5.0), 1.06)
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.035, 0.035, 0.70), Vector3(-0.34, 1.10, 0.36))
	PlaceholderPalette.prism(root, &"steel_light", Vector3(0.07, 0.13, 0.04), Vector3(-0.34, 1.10, 0.72), Vector3(90.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.06, 0.03, 0.10), Vector3(-0.34, 1.10, 0.02))
	CharacterModelFactory._add_head(root, 1.68)
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.42, 0.34, 0.42), Vector3(0.0, 1.82, -0.06))
	PlaceholderPalette.prism(root, &"forest_green", Vector3(0.30, 0.26, 0.30), Vector3(0.0, 2.00, -0.16), Vector3(-24.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"forest_dark", Vector3(0.48, 0.09, 0.50), Vector3(0.0, 1.80, 0.04))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.46, 0.05, 0.10), Vector3(0.0, 1.75, 0.20))
	PlaceholderPalette.prism(root, &"team_blue_light", Vector3(0.08, 0.30, 0.04), Vector3(0.20, 2.00, -0.02), Vector3(0.0, 0.0, -34.0))
	PlaceholderPalette.prism(root, &"team_blue_dark", Vector3(0.07, 0.20, 0.04), Vector3(0.24, 1.92, -0.06), Vector3(0.0, 0.0, -48.0))
	return root


static func _build_axeman() -> Node3D:
	var root := CharacterModelFactory._new_root("AxemanUnitModel")
	CharacterModelFactory._add_legs(root, &"leather", &"leather_dark", 0.88, 0.18, 0.19)
	# Broad woodsman torso in an olive tunic, leather jerkin and fur mantle.
	PlaceholderPalette.box(root, &"cloth_olive", Vector3(0.54, 0.36, 0.38), Vector3(0.0, 0.88, 0.0))
	PlaceholderPalette.box(root, &"cloth_olive", Vector3(0.70, 0.64, 0.44), Vector3(0.0, 1.26, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.72, 0.44, 0.46), Vector3(0.0, 1.22, 0.0))
	PlaceholderPalette.box(root, &"leather_light", Vector3(0.70, 0.08, 0.47), Vector3(0.0, 1.04, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.76, 0.12, 0.49), Vector3(0.0, 0.92, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.14, 0.14, 0.055), Vector3(0.0, 0.92, 0.26))
	for stud_x: float in [-0.24, 0.24]:
		PlaceholderPalette.sphere(root, &"gold_dark", 0.04, 0.07, Vector3(stud_x, 1.30, 0.235), Vector3.ZERO, 5, 2)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"fur_dark", Vector3(0.34, 0.20, 0.46), Vector3(side * 0.40, 1.56, -0.02))
		PlaceholderPalette.box(root, &"fur", Vector3(0.30, 0.10, 0.48), Vector3(side * 0.40, 1.66, -0.02))
		PlaceholderPalette.box(root, &"cloth_olive", Vector3(0.22, 0.34, 0.08), Vector3(side * 0.20, 0.72, 0.225), Vector3(0.0, 0.0, side * -6.0))
	# Thick arms with rolled sleeves; blue armband on the left.
	var arm_left := CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-30.0, 0.0, -20.0), &"cloth_olive", &"leather_dark", 0.64, 0.21, 0.45, 1.46)
	PlaceholderPalette.box(arm_left, &"team_blue", Vector3(0.23, 0.09, 0.24), Vector3(0.0, -0.26, 0.0))
	PlaceholderPalette.box(arm_left, &"team_blue_light", Vector3(0.11, 0.05, 0.25), Vector3(0.0, -0.26, 0.0))
	CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-54.0, 0.0, 24.0), &"cloth_olive", &"leather_dark", 0.64, 0.21, 0.45, 1.46)
	# Great bearded axe: long haft, iron bands, broad crescent bit and lower beard.
	var axe := PlaceholderPalette.group(root, "BeardedAxe", Vector3(0.72, 0.86, 0.42), Vector3(16.0, 0.0, -14.0))
	PlaceholderPalette.cylinder(axe, &"wood_light", 0.042, 0.058, 1.66, Vector3(0.0, 0.52, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(axe, &"iron_dark", 0.065, 0.075, 0.14, Vector3(0.0, -0.24, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(axe, &"leather_dark", 0.062, 0.062, 0.34, Vector3(0.0, 0.0, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(axe, &"leather_dark", 0.058, 0.058, 0.24, Vector3(0.0, 0.42, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.box(axe, &"steel_dark", Vector3(0.22, 0.36, 0.13), Vector3(-0.08, 1.20, 0.0))
	PlaceholderPalette.box(axe, &"gold", Vector3(0.26, 0.07, 0.15), Vector3(-0.08, 1.36, 0.0))
	PlaceholderPalette.box(axe, &"gold", Vector3(0.26, 0.07, 0.15), Vector3(-0.08, 1.04, 0.0))
	PlaceholderPalette.prism(axe, &"steel_light", Vector3(0.46, 0.52, 0.075), Vector3(-0.36, 1.20, 0.0), Vector3(0.0, 0.0, 90.0))
	PlaceholderPalette.box(axe, &"steel_light", Vector3(0.34, 0.10, 0.08), Vector3(-0.48, 1.20, 0.0))
	PlaceholderPalette.prism(axe, &"steel_light", Vector3(0.26, 0.36, 0.075), Vector3(-0.34, 0.90, 0.0), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(axe, &"steel", Vector3(0.38, 0.06, 0.085), Vector3(-0.42, 0.76, 0.0))
	PlaceholderPalette.prism(axe, &"steel_light", Vector3(0.15, 0.26, 0.08), Vector3(-0.10, 1.46, 0.0))
	PlaceholderPalette.box(axe, &"steel_dark", Vector3(0.10, 0.18, 0.14), Vector3(0.07, 1.20, 0.0))
	# Head, knitted cap, braided brown beard and moustache.
	CharacterModelFactory._add_head(root, 1.72)
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.38, 0.32, 0.38), Vector3(0.0, 1.88, -0.04))
	PlaceholderPalette.box(root, &"leather", Vector3(0.42, 0.13, 0.42), Vector3(0.0, 1.84, 0.0))
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.32, 0.34, 0.16), Vector3(0.0, 1.50, 0.16))
	PlaceholderPalette.prism(root, &"hair_brown", Vector3(0.26, 0.24, 0.15), Vector3(0.0, 1.26, 0.17), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.08, 0.07, 0.17), Vector3(0.0, 1.24, 0.185))
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.16, 0.07, 0.07), Vector3(-0.10, 1.66, 0.205), Vector3(0.0, 0.0, 14.0))
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.16, 0.07, 0.07), Vector3(0.10, 1.66, 0.205), Vector3(0.0, 0.0, -14.0))
	return root


static func _build_assassin() -> Node3D:
	var root := CharacterModelFactory._new_root("AssassinUnitModel")
	CharacterModelFactory._add_legs(root, &"rogue_dark", &"leather_dark", 0.82, 0.13, 0.15)
	# Light leather armor with riveted plate strips and a dark padded jack.
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.50, 0.54, 0.30), Vector3(0.0, 1.22, 0.0))
	PlaceholderPalette.box(root, &"leather_light", Vector3(0.42, 0.30, 0.06), Vector3(0.0, 1.30, 0.17))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.40, 0.055, 0.055), Vector3(0.0, 1.16, 0.17))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.36, 0.05, 0.05), Vector3(0.0, 1.09, 0.17))
	PlaceholderPalette.box(root, &"leather_light", Vector3(0.08, 0.58, 0.04), Vector3(0.0, 1.24, 0.155), Vector3(0.0, 0.0, -34.0))
	for rivet_x: float in [-0.14, 0.14]:
		PlaceholderPalette.sphere(root, &"steel_light", 0.035, 0.06, Vector3(rivet_x, 1.38, 0.20), Vector3.ZERO, 5, 2)
	# Blue waist sash with knot and hanging tails, pouch and poison vial.
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.54, 0.12, 0.34), Vector3(0.0, 0.94, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.55, 0.095, 0.35), Vector3(0.0, 1.00, 0.0))
	PlaceholderPalette.sphere(root, &"team_blue_light", 0.07, 0.12, Vector3(0.23, 0.99, 0.19), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.10, 0.40, 0.035), Vector3(0.27, 0.80, 0.17), Vector3(0.0, 0.0, -12.0))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.06, 0.28, 0.04), Vector3(0.33, 0.84, 0.13), Vector3(0.0, 0.0, -20.0))
	PlaceholderPalette.prism(root, &"team_blue_dark", Vector3(0.10, 0.14, 0.035), Vector3(0.31, 0.58, 0.20), Vector3(0.0, 0.0, -12.0), 0.5)
	PlaceholderPalette.box(root, &"leather", Vector3(0.15, 0.19, 0.13), Vector3(-0.26, 0.84, 0.08))
	PlaceholderPalette.cylinder(root, &"toxic_glow", 0.045, 0.045, 0.13, Vector3(0.26, 0.87, 0.18), Vector3.ZERO, 6)
	PlaceholderPalette.cylinder(root, &"gold", 0.055, 0.05, 0.04, Vector3(0.26, 0.95, 0.18), Vector3.ZERO, 6)
	# Ragged dark half-cloak with blue inner stripe.
	PlaceholderPalette.box(root, &"rogue_dark", Vector3(0.56, 0.98, 0.08), Vector3(0.0, 0.96, -0.20), Vector3(12.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.13, 0.62, 0.05), Vector3(0.17, 1.02, -0.245), Vector3(14.0, 0.0, -9.0))
	PlaceholderPalette.box(root, &"rogue_dark", Vector3(0.30, 0.88, 0.045), Vector3(-0.14, 0.98, -0.25), Vector3(12.0, 0.0, 4.0))
	# Deep hood, face scarf and narrow shadowed eye band.
	CharacterModelFactory._add_head(root, 1.66)
	PlaceholderPalette.box(root, &"rogue_dark", Vector3(0.36, 0.17, 0.36), Vector3(0.0, 1.55, 0.01))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.40, 0.30, 0.40), Vector3(0.0, 1.84, -0.05))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.09, 0.34, 0.34), Vector3(-0.20, 1.68, -0.02))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.09, 0.34, 0.34), Vector3(0.20, 1.68, -0.02))
	PlaceholderPalette.prism(root, &"rogue_dark", Vector3(0.26, 0.26, 0.28), Vector3(0.0, 2.04, -0.15), Vector3(-30.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.42, 0.06, 0.40), Vector3(0.0, 1.75, 0.0))
	# Low forward-guard arms with blue wraps and twin hooked daggers.
	var arm_left := CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-56.0, 0.0, -30.0), &"rogue_dark", &"leather_dark", 0.52, 0.13, 0.34, 1.36)
	var arm_right := CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-62.0, 0.0, 26.0), &"rogue_dark", &"leather_dark", 0.52, 0.13, 0.34, 1.36)
	for arm: Node3D in [arm_left, arm_right]:
		PlaceholderPalette.box(arm, &"team_blue", Vector3(0.17, 0.085, 0.17), Vector3(0.0, -0.22, 0.0))
		PlaceholderPalette.box(arm, &"leather_light", Vector3(0.15, 0.16, 0.16), Vector3(0.0, -0.34, 0.0))
		PlaceholderPalette.box(arm, &"toxic_glow", Vector3(0.04, 0.05, 0.04), Vector3(0.0, -0.42, 0.07))
	RosterCharacterFactory._add_curved_dagger(arm_left, "CurvedDaggerLeft", Vector3(0.0, -0.60, 0.03), Vector3(0.0, 0.0, 10.0), -1.0)
	RosterCharacterFactory._add_curved_dagger(arm_right, "CurvedDaggerRight", Vector3(0.0, -0.60, 0.03), Vector3(0.0, 0.0, -10.0), 1.0)
	return root


static func _build_foot_knight() -> Node3D:
	var root := CharacterModelFactory._new_root("FootKnightUnitModel")
	CharacterModelFactory._add_legs(root, &"steel_dark", &"iron_dark", 0.90, 0.18, 0.19)
	# Poleyn knee cops, cuisse plates and armoured fauld skirt.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"steel_light", Vector3(0.20, 0.18, 0.10), Vector3(side * 0.18, 0.50, 0.14))
		PlaceholderPalette.box(root, &"steel", Vector3(0.21, 0.30, 0.22), Vector3(side * 0.18, 0.72, 0.02))
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.22, 0.32, 0.085), Vector3(side * 0.25, 0.76, 0.20), Vector3(6.0, 0.0, side * -6.0))
		PlaceholderPalette.box(root, &"gold", Vector3(0.24, 0.055, 0.095), Vector3(side * 0.25, 0.93, 0.20), Vector3(6.0, 0.0, side * -6.0))
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.30, 0.46, 0.07), Vector3(0.0, 0.68, 0.21))
	PlaceholderPalette.box(root, &"gold", Vector3(0.32, 0.07, 0.08), Vector3(0.0, 0.45, 0.21))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.78, 0.26, 0.48), Vector3(0.0, 0.90, 0.0))
	# Heavy breastplate, blue tabard with gold cross, gorget and belt.
	PlaceholderPalette.box(root, &"steel", Vector3(0.78, 0.68, 0.46), Vector3(0.0, 1.28, 0.0))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.26, 0.54, 0.06), Vector3(0.0, 1.32, 0.24))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.44, 0.60, 0.06), Vector3(0.0, 1.28, 0.265))
	PlaceholderPalette.box(root, &"gold", Vector3(0.48, 0.08, 0.07), Vector3(0.0, 1.03, 0.27))
	PlaceholderPalette.box(root, &"gold", Vector3(0.12, 0.50, 0.07), Vector3(0.0, 1.30, 0.275))
	PlaceholderPalette.box(root, &"gold", Vector3(0.34, 0.12, 0.07), Vector3(0.0, 1.34, 0.275))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.14, 0.14, 0.075), Vector3(0.0, 1.34, 0.28), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.82, 0.12, 0.50), Vector3(0.0, 0.98, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.16, 0.13, 0.06), Vector3(0.0, 0.98, 0.255))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.48, 0.16, 0.38), Vector3(0.0, 1.64, 0.0))
	# Layered pauldrons with gold rims and blue enamel studs.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(root, &"steel_light", 0.24, 0.40, Vector3(side * 0.53, 1.58, 0.0), Vector3.ZERO, 8, 3)
		PlaceholderPalette.box(root, &"steel", Vector3(0.30, 0.18, 0.42), Vector3(side * 0.58, 1.42, 0.0), Vector3(0.0, 0.0, side * 18.0))
		PlaceholderPalette.box(root, &"gold", Vector3(0.36, 0.07, 0.42), Vector3(side * 0.52, 1.43, 0.0))
		PlaceholderPalette.sphere(root, &"team_blue_light", 0.055, 0.09, Vector3(side * 0.65, 1.66, 0.08), Vector3.ZERO, 6, 3)
	# Arms with full plate and gauntlets.
	CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-26.0, 0.0, -22.0), &"steel", &"steel_dark", 0.62, 0.19, 0.47, 1.52)
	CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-44.0, 0.0, 18.0), &"steel", &"steel_dark", 0.62, 0.19, 0.47, 1.52)
	# Blue half-cape with gold hem.
	Wave2CharacterFactory._add_cape(root, "Cape", Vector3(0.0, 1.68, -0.25), 0.80, 1.04, &"team_blue_dark", &"gold", 9.0)
	# Great helm: visor, eye slit, vents, gold crest and tall blue plume.
	CharacterModelFactory._add_head(root, 1.84)
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.44, 0.36, 0.44), Vector3(0.0, 2.02, 0.0))
	PlaceholderPalette.box(root, &"steel", Vector3(0.32, 0.20, 0.07), Vector3(0.0, 2.01, 0.225))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.28, 0.055, 0.05), Vector3(0.0, 2.07, 0.255))
	PlaceholderPalette.box(root, &"gold", Vector3(0.46, 0.07, 0.46), Vector3(0.0, 1.88, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.07, 0.36, 0.47), Vector3(0.0, 2.02, 0.0))
	for vent_x: float in [-0.09, 0.0, 0.09]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.04, 0.09, 0.04), Vector3(vent_x, 1.95, 0.245))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.07, 0.12, Vector3(0.0, 2.19, 0.18))
	PlaceholderPalette.prism(root, &"team_blue_light", Vector3(0.11, 0.42, 0.40), Vector3(0.0, 2.34, -0.04))
	PlaceholderPalette.prism(root, &"team_blue", Vector3(0.12, 0.34, 0.26), Vector3(0.0, 2.26, -0.26), Vector3(-24.0, 0.0, 0.0))
	PlaceholderPalette.prism(root, &"team_blue_dark", Vector3(0.08, 0.24, 0.22), Vector3(0.0, 2.22, 0.15), Vector3(20.0, 0.0, 0.0))
	# Arming sword.
	CharacterModelFactory._add_sword(root, Vector3(0.70, 1.00, 0.46), Vector3(8.0, 0.0, -6.0), 1.06, true)
	# Kite shield: blue field, gold rim and cross, light-blue chevron and boss.
	var shield := PlaceholderPalette.group(root, "KiteShield", Vector3(-0.70, 1.06, 0.42), Vector3(0.0, -16.0, -4.0))
	PlaceholderPalette.box(shield, &"team_blue", Vector3(0.58, 0.66, 0.09), Vector3(0.0, 0.10, 0.0))
	PlaceholderPalette.prism(shield, &"team_blue", Vector3(0.58, 0.36, 0.09), Vector3(0.0, -0.40, 0.0), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.64, 0.085, 0.11), Vector3(0.0, 0.44, 0.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.085, 0.60, 0.105), Vector3(-0.29, 0.10, 0.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.085, 0.60, 0.105), Vector3(0.29, 0.10, 0.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.16, 0.66, 0.10), Vector3(0.0, 0.12, 0.005))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.52, 0.13, 0.10), Vector3(0.0, 0.24, 0.005))
	PlaceholderPalette.box(shield, &"team_blue_light", Vector3(0.32, 0.32, 0.095), Vector3(0.0, 0.21, 0.045), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.cylinder(shield, &"gold_bright", 0.10, 0.10, 0.075, Vector3(0.0, 0.21, 0.08), Vector3(90.0, 0.0, 0.0), 7)
	PlaceholderPalette.box(shield, &"team_blue_light", Vector3(0.07, 0.07, 0.095), Vector3(0.0, 0.21, 0.095))
	PlaceholderPalette.prism(shield, &"gold", Vector3(0.58, 0.36, 0.10), Vector3(0.0, -0.43, 0.0), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.prism(shield, &"team_blue", Vector3(0.52, 0.30, 0.095), Vector3(0.0, -0.39, 0.005), Vector3(0.0, 0.0, 180.0))
	return root


static func _build_legionnaire() -> Node3D:
	var root := CharacterModelFactory._new_root("LegionnaireUnitModel")
	CharacterModelFactory._add_legs(root, &"leather", &"leather_dark", 0.84, 0.16, 0.17)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.18, 0.34, 0.20), Vector3(side * 0.16, 0.34, 0.02))
		PlaceholderPalette.box(root, &"steel", Vector3(0.20, 0.08, 0.22), Vector3(side * 0.16, 0.50, 0.02))
	# Segmented lorica: overlapping steel bands with brass studs and shoulder yokes.
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.64, 0.62, 0.40), Vector3(0.0, 1.24, 0.0))
	for band_i: int in range(4):
		var band_mat: StringName = &"steel" if band_i % 2 == 0 else &"steel_light"
		var band_y: float = 1.04 + 0.16 * float(band_i)
		PlaceholderPalette.box(root, band_mat, Vector3(0.72, 0.15, 0.46), Vector3(0.0, band_y, 0.0))
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.74, 0.035, 0.48), Vector3(0.0, band_y - 0.075, 0.0))
		for stud_x: float in [-0.24, 0.0, 0.24]:
			PlaceholderPalette.sphere(root, &"gold", 0.035, 0.06, Vector3(stud_x, band_y, 0.24), Vector3.ZERO, 5, 2)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"steel_light", Vector3(0.32, 0.12, 0.44), Vector3(side * 0.36, 1.58, 0.0), Vector3(0.0, 0.0, side * -10.0))
		PlaceholderPalette.box(root, &"steel", Vector3(0.30, 0.11, 0.42), Vector3(side * 0.40, 1.48, 0.0), Vector3(0.0, 0.0, side * -16.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.20, 0.20, 0.06), Vector3(0.0, 1.40, 0.235), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.sphere(root, &"team_blue_light", 0.06, 0.10, Vector3(0.0, 1.40, 0.265), Vector3.ZERO, 6, 3)
	# Pteruges leather skirt strips with brass tips.
	for strip_i: int in range(4):
		var strip_x: float = -0.24 + 0.16 * float(strip_i)
		PlaceholderPalette.box(root, &"leather", Vector3(0.11, 0.32, 0.045), Vector3(strip_x, 0.82, 0.215))
		PlaceholderPalette.box(root, &"gold", Vector3(0.115, 0.06, 0.05), Vector3(strip_x, 0.66, 0.215))
		PlaceholderPalette.box(root, &"leather_light", Vector3(0.11, 0.30, 0.04), Vector3(strip_x, 0.82, -0.215))
	for side: float in [-1.0, 1.0]:
		for strip_z: float in [-0.12, 0.10]:
			PlaceholderPalette.box(root, &"leather", Vector3(0.045, 0.30, 0.11), Vector3(side * 0.33, 0.82, strip_z))
			PlaceholderPalette.box(root, &"gold", Vector3(0.05, 0.06, 0.115), Vector3(side * 0.33, 0.66, strip_z))
	# Long blue cape with gold hem and inner fold.
	Wave2CharacterFactory._add_cape(root, "Cape", Vector3(0.0, 1.68, -0.25), 0.82, 1.10, &"team_blue_dark", &"gold", 9.0)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.42, 1.04, 0.045), Vector3(0.0, 1.12, -0.31), Vector3(9.0, 0.0, 0.0))
	# Arms with layered manica plates; blue sash wrapping the left forearm.
	CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-28.0, 0.0, -22.0), &"steel_dark", &"leather_dark", 0.60, 0.17, 0.44, 1.48)
	var arm_right := CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-46.0, 0.0, 16.0), &"steel_dark", &"leather_dark", 0.60, 0.17, 0.44, 1.48)
	for plate_y: float in [-0.16, -0.28, -0.40]:
		PlaceholderPalette.box(arm_right, &"steel_light", Vector3(0.19, 0.09, 0.19), Vector3(0.0, plate_y, 0.0))
		PlaceholderPalette.box(root, &"steel_light", Vector3(0.19, 0.09, 0.19), Vector3(-0.45, 1.48 + plate_y, 0.02), Vector3(0.0, 0.0, 20.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.19, 0.08, 0.20), Vector3(-0.47, 1.24, 0.06))
	# Crested imperial helm: cheek guards, neck guard and transverse blue crest.
	CharacterModelFactory._add_head(root, 1.78)
	PlaceholderPalette.sphere(root, &"steel_light", 0.24, 0.34, Vector3(0.0, 1.99, 0.0), Vector3.ZERO, 9, 4)
	PlaceholderPalette.box(root, &"gold", Vector3(0.46, 0.06, 0.44), Vector3(0.0, 1.88, 0.0))
	PlaceholderPalette.box(root, &"steel", Vector3(0.09, 0.22, 0.30), Vector3(-0.22, 1.86, 0.04))
	PlaceholderPalette.box(root, &"steel", Vector3(0.09, 0.22, 0.30), Vector3(0.22, 1.86, 0.04))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.42, 0.08, 0.16), Vector3(0.0, 1.82, -0.22), Vector3(20.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.60, 0.08, 0.09), Vector3(0.0, 2.16, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.58, 0.16, 0.11), Vector3(0.0, 2.25, 0.0))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.50, 0.07, 0.12), Vector3(0.0, 2.31, 0.0))
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.22, 0.12, 0.13), Vector3(0.0, 2.26, -0.09))
	# Gladius and curved rectangular scutum with gold wings and boss.
	CharacterModelFactory._add_sword(root, Vector3(0.68, 0.98, 0.42), Vector3(8.0, 0.0, -5.0), 0.64, true)
	var shield := PlaceholderPalette.group(root, "Scutum", Vector3(-0.68, 1.04, 0.44), Vector3(0.0, -14.0, -3.0))
	PlaceholderPalette.box(shield, &"team_blue", Vector3(0.62, 0.96, 0.09), Vector3(0.0, 0.0, 0.0))
	PlaceholderPalette.box(shield, &"team_blue_dark", Vector3(0.14, 0.90, 0.10), Vector3(-0.25, 0.0, 0.02), Vector3(0.0, 12.0, 0.0))
	PlaceholderPalette.box(shield, &"team_blue_dark", Vector3(0.14, 0.90, 0.10), Vector3(0.25, 0.0, 0.02), Vector3(0.0, -12.0, 0.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.68, 0.085, 0.115), Vector3(0.0, 0.46, 0.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.68, 0.085, 0.115), Vector3(0.0, -0.46, 0.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.085, 0.94, 0.11), Vector3(-0.29, 0.0, 0.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.085, 0.94, 0.11), Vector3(0.29, 0.0, 0.0))
	PlaceholderPalette.prism(shield, &"gold", Vector3(0.44, 0.22, 0.10), Vector3(-0.12, 0.16, 0.03), Vector3(0.0, 0.0, 90.0))
	PlaceholderPalette.prism(shield, &"gold", Vector3(0.44, 0.22, 0.10), Vector3(0.12, 0.16, 0.03), Vector3(0.0, 0.0, -90.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.26, 0.07, 0.11), Vector3(0.0, -0.10, 0.03))
	PlaceholderPalette.box(shield, &"team_blue_light", Vector3(0.20, 0.20, 0.105), Vector3(0.0, 0.04, 0.035), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.sphere(shield, &"gold_bright", 0.13, 0.20, Vector3(0.0, 0.04, 0.075), Vector3.ZERO, 7, 3)
	PlaceholderPalette.torus(shield, &"gold", 0.15, 0.19, Vector3(0.0, 0.04, 0.06), Vector3(90.0, 0.0, 0.0), 10, 4)
	for corner: Vector2 in [Vector2(-0.27, 0.42), Vector2(0.27, 0.42), Vector2(-0.27, -0.42), Vector2(0.27, -0.42)]:
		PlaceholderPalette.sphere(shield, &"gold_bright", 0.045, 0.075, Vector3(corner.x, corner.y, 0.06), Vector3.ZERO, 5, 2)
	return root


static func _build_monk() -> Node3D:
	var root := CharacterModelFactory._new_root("MonkUnitModel")
	# Long hooded brown habit falling to the ankles with fold ridges.
	PlaceholderPalette.cylinder(root, &"cloth_brown", 0.29, 0.44, 1.08, Vector3(0.0, 0.54, 0.0), Vector3.ZERO, 10)
	for fold: Array in [[-0.20, 0.30], [0.02, 0.40], [0.22, 0.28]]:
		var fold_x: float = float(fold[0])
		PlaceholderPalette.box(root, &"wood_dark" if fold_x < 0.0 else &"leather", Vector3(0.035, 0.86, 0.04), Vector3(fold_x, 0.50, float(fold[1])), Vector3(-12.0, 0.0, fold_x * -24.0))
	PlaceholderPalette.box(root, &"leather_light", Vector3(0.16, 0.09, 0.30), Vector3(-0.15, 0.045, 0.30))
	PlaceholderPalette.box(root, &"leather_light", Vector3(0.16, 0.09, 0.30), Vector3(0.15, 0.045, 0.30))
	# Cream scapular panel front and back with modest gold trim.
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.24, 0.94, 0.045), Vector3(0.0, 0.68, 0.355), Vector3(-8.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.28, 0.84, 0.05), Vector3(0.0, 0.80, -0.30), Vector3(8.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.26, 0.06, 0.055), Vector3(0.0, 0.24, 0.41))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.075, 0.82, 0.05), Vector3(-0.10, 1.28, 0.215))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.075, 0.82, 0.05), Vector3(0.10, 1.28, 0.215))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.035, 0.70, 0.055), Vector3(0.10, 1.28, 0.22))
	PlaceholderPalette.box(root, &"cloth_brown", Vector3(0.24, 0.18, 0.05), Vector3(0.0, 0.44, 0.395))
	# Robe torso, shoulder cowl and rope belt with knotted cords.
	PlaceholderPalette.box(root, &"cloth_brown", Vector3(0.56, 0.54, 0.38), Vector3(0.0, 1.24, 0.0))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.22, 0.50, 0.045), Vector3(0.0, 1.26, 0.20))
	PlaceholderPalette.box(root, &"cloth_brown", Vector3(0.68, 0.20, 0.44), Vector3(0.0, 1.52, 0.0))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.30, 0.14, 0.46), Vector3(0.0, 1.60, 0.0))
	PlaceholderPalette.torus(root, &"rope", 0.25, 0.30, Vector3(0.0, 1.00, 0.0), Vector3.ZERO, 10, 4)
	PlaceholderPalette.sphere(root, &"rope", 0.065, 0.11, Vector3(0.16, 0.98, 0.25), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.10, 0.26, 0.045), Vector3(-0.24, 0.84, 0.24), Vector3(0.0, 0.0, 8.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.11, 0.05, 0.05), Vector3(-0.26, 0.71, 0.245), Vector3(0.0, 0.0, 8.0))
	PlaceholderPalette.cylinder(root, &"rope", 0.024, 0.028, 0.42, Vector3(0.20, 0.77, 0.27), Vector3(0.0, 0.0, -8.0), 5)
	PlaceholderPalette.cylinder(root, &"rope", 0.022, 0.026, 0.32, Vector3(0.25, 0.82, 0.24), Vector3(0.0, 0.0, 14.0), 5)
	# Wide sleeves; left hand open, right grips the tall wooden staff.
	CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-36.0, 0.0, -20.0), &"cloth_brown", &"skin", 0.58, 0.21, 0.36, 1.44)
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.22, 0.10, 0.22), Vector3(-0.44, 0.98, 0.22), Vector3(-36.0, 0.0, -20.0))
	CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-58.0, 0.0, 16.0), &"cloth_brown", &"skin", 0.58, 0.21, 0.36, 1.44)
	# Hooded head: deep cowl, shadowed brow and a peaceful face.
	CharacterModelFactory._add_head(root, 1.68)
	PlaceholderPalette.box(root, &"cloth_brown", Vector3(0.44, 0.34, 0.44), Vector3(0.0, 1.84, -0.06))
	PlaceholderPalette.box(root, &"cloth_brown", Vector3(0.09, 0.34, 0.34), Vector3(-0.21, 1.68, -0.02))
	PlaceholderPalette.box(root, &"cloth_brown", Vector3(0.09, 0.34, 0.34), Vector3(0.21, 1.68, -0.02))
	PlaceholderPalette.prism(root, &"cloth_brown", Vector3(0.30, 0.28, 0.30), Vector3(0.0, 2.02, -0.16), Vector3(-28.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.44, 0.09, 0.46), Vector3(0.0, 1.79, 0.02))
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.34, 0.10, 0.34), Vector3(0.0, 1.72, 0.04))
	# Rosary loop hanging from the belt with bone beads and a gold cross.
	for bead_i: int in range(7):
		var t: float = float(bead_i) / 6.0
		var bead_x: float = -0.16 - 0.10 * sin(t * PI)
		var bead_y: float = 0.96 - t * 0.42
		PlaceholderPalette.sphere(root, &"bone" if bead_i % 2 == 0 else &"gold", 0.035, 0.06, Vector3(bead_x, bead_y, 0.30), Vector3.ZERO, 5, 2)
	PlaceholderPalette.box(root, &"gold", Vector3(0.045, 0.20, 0.03), Vector3(-0.16, 0.44, 0.31))
	PlaceholderPalette.box(root, &"gold", Vector3(0.14, 0.045, 0.03), Vector3(-0.16, 0.48, 0.315))
	# Tall shepherd's crook staff (no weapon) with rope wrap and curved head.
	var staff := PlaceholderPalette.group(root, "Staff", Vector3(0.48, 0.0, 0.34), Vector3(0.0, 0.0, -4.0))
	PlaceholderPalette.cylinder(staff, &"wood", 0.04, 0.058, 2.02, Vector3(0.0, 1.01, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.torus(staff, &"wood_light", 0.09, 0.16, Vector3(-0.06, 2.08, 0.0), Vector3(90.0, 0.0, 0.0), 10, 4)
	PlaceholderPalette.cylinder(staff, &"rope", 0.062, 0.065, 0.18, Vector3(0.0, 1.42, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.box(staff, &"rope", Vector3(0.09, 0.05, 0.09), Vector3(0.0, 1.33, 0.0))
	PlaceholderPalette.sphere(staff, &"gold_dark", 0.05, 0.09, Vector3(0.06, 2.03, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(staff, &"team_blue", Vector3(0.16, 0.22, 0.045), Vector3(0.10, 1.72, 0.03))
	PlaceholderPalette.prism(staff, &"team_blue_dark", Vector3(0.13, 0.20, 0.045), Vector3(0.245, 1.62, 0.03), Vector3(0.0, 0.0, -90.0))
	return root


static func _build_war_priest() -> Node3D:
	var root := CharacterModelFactory._new_root("WarPriestUnitModel")
	CharacterModelFactory._add_legs(root, &"steel_dark", &"iron_dark", 0.86, 0.17, 0.18)
	# Armoured skirt: mail chausses, white robe panels and blue hems.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"cloth_white", Vector3(0.20, 0.54, 0.07), Vector3(side * 0.24, 0.70, 0.21), Vector3(0.0, 0.0, side * -5.0))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.21, 0.08, 0.08), Vector3(side * 0.25, 0.44, 0.22))
		PlaceholderPalette.box(root, &"steel", Vector3(0.20, 0.22, 0.23), Vector3(side * 0.17, 0.32, 0.02))
		PlaceholderPalette.box(root, &"cloth_white", Vector3(0.20, 0.50, 0.06), Vector3(side * 0.22, 0.72, -0.21), Vector3(0.0, 0.0, side * 5.0))
	PlaceholderPalette.box(root, &"cloth_white", Vector3(0.34, 0.56, 0.07), Vector3(0.0, 0.70, 0.215))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.36, 0.085, 0.08), Vector3(0.0, 0.43, 0.22))
	PlaceholderPalette.box(root, &"gold", Vector3(0.12, 0.20, 0.08), Vector3(0.0, 0.75, 0.225))
	PlaceholderPalette.box(root, &"gold", Vector3(0.24, 0.07, 0.08), Vector3(0.0, 0.80, 0.225))
	# Chainmail torso under a white tabard with a golden sun emblem and blue stole.
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.68, 0.62, 0.42), Vector3(0.0, 1.24, 0.0))
	PlaceholderPalette.box(root, &"cloth_white", Vector3(0.38, 0.64, 0.055), Vector3(0.0, 1.24, 0.225))
	PlaceholderPalette.box(root, &"gold", Vector3(0.38, 0.08, 0.06), Vector3(0.0, 0.96, 0.23))
	PlaceholderPalette.cylinder(root, &"gold_bright", 0.10, 0.10, 0.05, Vector3(0.0, 1.32, 0.26), Vector3(90.0, 0.0, 0.0), 8)
	for ray_i: int in range(4):
		PlaceholderPalette.box(root, &"gold", Vector3(0.36, 0.045, 0.05), Vector3(0.0, 1.32, 0.255), Vector3(0.0, 0.0, 45.0 * float(ray_i)))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.105, 0.76, 0.06), Vector3(side * 0.15, 1.24, 0.245), Vector3(0.0, 0.0, side * 5.0))
		PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.045, 0.68, 0.065), Vector3(side * 0.15, 1.24, 0.25), Vector3(0.0, 0.0, side * 5.0))
		PlaceholderPalette.box(root, &"gold", Vector3(0.07, 0.18, 0.068), Vector3(side * 0.15, 1.52, 0.245), Vector3(0.0, 0.0, side * 5.0))
		PlaceholderPalette.box(root, &"gold", Vector3(0.15, 0.06, 0.068), Vector3(side * 0.15, 1.54, 0.245), Vector3(0.0, 0.0, side * 5.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.72, 0.11, 0.46), Vector3(0.0, 0.94, 0.0))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.075, 0.13, Vector3(0.0, 0.94, 0.235), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(root, &"cloth_white", Vector3(0.76, 0.19, 0.46), Vector3(0.0, 1.56, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.78, 0.06, 0.48), Vector3(0.0, 1.46, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(root, &"steel_light", 0.20, 0.34, Vector3(side * 0.49, 1.56, 0.0), Vector3.ZERO, 7, 3)
		PlaceholderPalette.box(root, &"gold", Vector3(0.30, 0.06, 0.36), Vector3(side * 0.49, 1.43, 0.0))
	# Arms in mail sleeves with white cuffs.
	CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-40.0, 0.0, -16.0), &"steel_dark", &"cloth_white", 0.60, 0.18, 0.44, 1.48)
	PlaceholderPalette.box(root, &"cloth_white", Vector3(0.20, 0.14, 0.21), Vector3(-0.42, 1.12, 0.20), Vector3(-40.0, 0.0, -16.0))
	CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-52.0, 0.0, 18.0), &"steel_dark", &"cloth_white", 0.60, 0.18, 0.44, 1.48)
	# Head with white cowl, gold circlet and blue temple ribbons.
	CharacterModelFactory._add_head(root, 1.80)
	PlaceholderPalette.box(root, &"cloth_white", Vector3(0.42, 0.30, 0.42), Vector3(0.0, 1.96, -0.05))
	PlaceholderPalette.prism(root, &"cloth_white", Vector3(0.30, 0.26, 0.28), Vector3(0.0, 2.14, -0.15), Vector3(-26.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.44, 0.075, 0.44), Vector3(0.0, 1.90, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.06, 0.30, 0.045), Vector3(-0.20, 1.69, 0.04))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.06, 0.30, 0.045), Vector3(0.20, 1.69, 0.04))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.06, 0.10, Vector3(0.0, 2.03, 0.21), Vector3.ZERO, 6, 3)
	# Flanged holy mace held upright in the right hand.
	var mace := PlaceholderPalette.group(root, "Mace", Vector3(0.68, 0.86, 0.42), Vector3(8.0, 0.0, -8.0))
	PlaceholderPalette.cylinder(mace, &"steel_dark", 0.038, 0.048, 1.06, Vector3(0.0, 0.42, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(mace, &"gold", 0.065, 0.05, 0.11, Vector3(0.0, 0.96, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(mace, &"leather_dark", 0.052, 0.052, 0.28, Vector3(0.0, -0.05, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.sphere(mace, &"steel_light", 0.13, 0.27, Vector3(0.0, 1.12, 0.0), Vector3.ZERO, 7, 3)
	for flange_i: int in range(4):
		PlaceholderPalette.box(mace, &"gold", Vector3(0.075, 0.28, 0.22), Vector3(0.0, 1.12, 0.0), Vector3(0.0, 45.0 * float(flange_i), 0.0))
	PlaceholderPalette.prism(mace, &"gold_bright", Vector3(0.11, 0.20, 0.11), Vector3(0.0, 1.34, 0.0))
	PlaceholderPalette.sphere(mace, &"gold_bright", 0.06, 0.10, Vector3(0.0, 0.36, 0.0), Vector3.ZERO, 6, 3)
	# Prayer book cradled in the left hand, plus a chained censer at the hip.
	var book := PlaceholderPalette.group(root, "PrayerBook", Vector3(-0.66, 1.00, 0.40), Vector3(0.0, 16.0, -18.0))
	PlaceholderPalette.box(book, &"leather_dark", Vector3(0.32, 0.40, 0.09), Vector3.ZERO)
	PlaceholderPalette.box(book, &"cloth_cream", Vector3(0.28, 0.35, 0.105), Vector3(0.015, 0.0, 0.0))
	PlaceholderPalette.box(book, &"gold", Vector3(0.055, 0.24, 0.03), Vector3(0.0, 0.0, 0.065))
	PlaceholderPalette.box(book, &"gold", Vector3(0.18, 0.055, 0.03), Vector3(0.0, 0.05, 0.065))
	for corner: Vector2 in [Vector2(-0.13, 0.17), Vector2(0.13, 0.17), Vector2(-0.13, -0.17), Vector2(0.13, -0.17)]:
		PlaceholderPalette.box(book, &"gold_bright", Vector3(0.055, 0.055, 0.03), Vector3(corner.x, corner.y, 0.055))
	var censer := PlaceholderPalette.group(root, "Censer", Vector3(-0.40, 0.90, 0.26))
	PlaceholderPalette.box(censer, &"gold", Vector3(0.02, 0.26, 0.02), Vector3(0.0, 0.14, 0.0))
	PlaceholderPalette.sphere(censer, &"bronze", 0.09, 0.18, Vector3(0.0, -0.04, 0.0), Vector3.ZERO, 7, 3)
	PlaceholderPalette.cylinder(censer, &"gold", 0.05, 0.075, 0.05, Vector3(0.0, 0.06, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.sphere(censer, &"smoke", 0.06, 0.10, Vector3(0.0, 0.16, 0.02), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(censer, &"smoke", 0.045, 0.075, Vector3(0.04, 0.24, 0.0), Vector3.ZERO, 5, 2)
	PlaceholderPalette.sphere(censer, &"ember_red", 0.035, 0.05, Vector3(0.0, -0.08, 0.07), Vector3.ZERO, 5, 2)
	return root


static func _build_warlord() -> Node3D:
	var root := CharacterModelFactory._new_root("WarlordUnitModel")
	CharacterModelFactory._add_legs(root, &"steel_dark", &"iron_dark", 1.04, 0.25, 0.25)
	# Towering leg armour: poleyns, cuisses and a blue tabard skirt.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"steel_light", Vector3(0.28, 0.24, 0.14), Vector3(side * 0.25, 0.58, 0.19))
		PlaceholderPalette.box(root, &"steel", Vector3(0.29, 0.40, 0.30), Vector3(side * 0.25, 0.86, 0.02))
		PlaceholderPalette.box(root, &"gold", Vector3(0.30, 0.07, 0.31), Vector3(side * 0.25, 0.70, 0.02))
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.30, 0.42, 0.10), Vector3(side * 0.34, 0.92, 0.26), Vector3(8.0, 0.0, side * -8.0))
		PlaceholderPalette.box(root, &"gold", Vector3(0.32, 0.075, 0.11), Vector3(side * 0.34, 1.12, 0.25), Vector3(8.0, 0.0, side * -8.0))
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.30, 0.40, 0.10), Vector3(side * 0.36, 0.92, -0.20))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(1.02, 0.32, 0.60), Vector3(0.0, 1.04, 0.0))
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.40, 0.64, 0.075), Vector3(0.0, 0.82, 0.275))
	PlaceholderPalette.box(root, &"gold", Vector3(0.42, 0.09, 0.085), Vector3(0.0, 0.53, 0.275))
	PlaceholderPalette.box(root, &"gold", Vector3(0.11, 0.44, 0.085), Vector3(0.0, 0.80, 0.28))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.16, 0.16, 0.09), Vector3(0.0, 0.82, 0.285), Vector3(0.0, 0.0, 45.0))
	# Colossal cuirass with gold filigree, blue tabard and gem-set belt.
	PlaceholderPalette.box(root, &"steel", Vector3(1.00, 0.86, 0.58), Vector3(0.0, 1.56, 0.0))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.36, 0.68, 0.09), Vector3(0.0, 1.62, 0.305))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.46, 0.80, 0.06), Vector3(0.0, 1.56, 0.345))
	PlaceholderPalette.box(root, &"gold", Vector3(0.50, 0.09, 0.07), Vector3(0.0, 1.18, 0.35))
	PlaceholderPalette.box(root, &"gold", Vector3(0.14, 0.62, 0.07), Vector3(0.0, 1.62, 0.355))
	PlaceholderPalette.box(root, &"gold", Vector3(0.40, 0.14, 0.07), Vector3(0.0, 1.72, 0.355))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.18, 0.18, 0.075), Vector3(0.0, 1.72, 0.36), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.sphere(root, &"team_blue_light", 0.07, 0.12, Vector3(0.31, 1.80, 0.31), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"team_blue_light", 0.07, 0.12, Vector3(-0.31, 1.80, 0.31), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(root, &"leather_dark", Vector3(1.04, 0.15, 0.62), Vector3(0.0, 1.16, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.24, 0.20, 0.08), Vector3(0.0, 1.16, 0.33))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.12, 0.12, 0.085), Vector3(0.0, 1.16, 0.37), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.58, 0.20, 0.46), Vector3(0.0, 2.05, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.60, 0.07, 0.48), Vector3(0.0, 1.97, 0.0))
	# Great layered pauldrons with gold rims, spikes and blue enamel studs.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(root, &"steel_light", 0.33, 0.54, Vector3(side * 0.68, 1.94, 0.0), Vector3.ZERO, 9, 4)
		PlaceholderPalette.box(root, &"steel", Vector3(0.42, 0.24, 0.60), Vector3(side * 0.76, 1.70, 0.0), Vector3(0.0, 0.0, side * 20.0))
		PlaceholderPalette.box(root, &"gold", Vector3(0.48, 0.085, 0.58), Vector3(side * 0.68, 1.74, 0.0))
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.34, 0.16, 0.52), Vector3(side * 0.80, 1.52, 0.0), Vector3(0.0, 0.0, side * 30.0))
		PlaceholderPalette.prism(root, &"gold_bright", Vector3(0.16, 0.34, 0.16), Vector3(side * 0.86, 2.20, -0.02), Vector3(0.0, 0.0, side * -28.0))
		PlaceholderPalette.sphere(root, &"team_blue_light", 0.075, 0.13, Vector3(side * 0.74, 2.06, 0.20), Vector3.ZERO, 6, 3)
	# Sweeping warlord cape: deep blue outer, brighter inner panel with gold hem.
	Wave2CharacterFactory._add_cape(root, "Cape", Vector3(0.0, 2.08, -0.36), 1.32, 1.78, &"team_blue_dark", &"gold", 10.0)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.64, 1.66, 0.05), Vector3(0.0, 1.16, -0.46), Vector3(10.0, 0.0, 0.0))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.10, 0.18, Vector3(-0.48, 2.06, 0.26), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.10, 0.18, Vector3(0.48, 2.06, 0.26), Vector3.ZERO, 6, 3)
	# Armoured arms with gold vambraces.
	CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-24.0, 0.0, -24.0), &"steel", &"steel_dark", 0.78, 0.26, 0.64, 1.88)
	PlaceholderPalette.box(root, &"gold", Vector3(0.28, 0.09, 0.28), Vector3(-0.74, 1.50, 0.14), Vector3(-24.0, 0.0, -24.0))
	var arm_right := CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-40.0, 0.0, 20.0), &"steel", &"steel_dark", 0.78, 0.26, 0.64, 1.88)
	PlaceholderPalette.box(arm_right, &"gold", Vector3(0.28, 0.09, 0.28), Vector3(0.0, -0.34, 0.0))
	# Towering horned/winged helm over a masked face.
	CharacterModelFactory._add_head(root, 2.36)
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.50, 0.42, 0.50), Vector3(0.0, 2.46, -0.01))
	PlaceholderPalette.box(root, &"steel", Vector3(0.36, 0.24, 0.08), Vector3(0.0, 2.44, 0.26))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.30, 0.06, 0.05), Vector3(0.0, 2.50, 0.29))
	PlaceholderPalette.box(root, &"gold", Vector3(0.52, 0.08, 0.52), Vector3(0.0, 2.27, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.08, 0.44, 0.53), Vector3(0.0, 2.46, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.20, 0.09, 0.05), Vector3(0.0, 2.34, 0.30))
	for side: float in [-1.0, 1.0]:
		# Swept gold horns with darker base collars and bright tips.
		PlaceholderPalette.cylinder(root, &"gold_dark", 0.065, 0.11, 0.22, Vector3(side * 0.30, 2.58, 0.0), Vector3(0.0, 0.0, side * -30.0), 6)
		PlaceholderPalette.cylinder(root, &"gold", 0.03, 0.07, 0.46, Vector3(side * 0.46, 2.76, 0.0), Vector3(0.0, 0.0, side * -52.0), 6)
		PlaceholderPalette.prism(root, &"gold_bright", Vector3(0.10, 0.38, 0.10), Vector3(side * 0.62, 2.88, 0.0), Vector3(0.0, 0.0, side * -24.0))
		# Layered steel wing feathers sweeping back from the temples.
		for feather_i: int in range(3):
			PlaceholderPalette.prism(root, &"steel_light" if feather_i != 1 else &"team_blue_light", Vector3(0.12, 0.42 - 0.06 * float(feather_i), 0.06), Vector3(side * (0.31 + 0.05 * float(feather_i)), 2.56 + 0.13 * float(feather_i), -0.22 - 0.07 * float(feather_i)), Vector3(-62.0, 0.0, side * -32.0))
	PlaceholderPalette.prism(root, &"team_blue", Vector3(0.12, 0.36, 0.34), Vector3(0.0, 2.80, -0.04))
	PlaceholderPalette.prism(root, &"team_blue_light", Vector3(0.07, 0.26, 0.24), Vector3(0.0, 2.83, -0.08))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.08, 0.14, Vector3(0.0, 2.70, 0.24), Vector3.ZERO, 6, 3)
	# Trophy rack: crossed banner poles, torn blue flags and a bone skull.
	var trophies := PlaceholderPalette.group(root, "TrophyRack", Vector3(0.0, 2.02, -0.46), Vector3(-12.0, 0.0, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.cylinder(trophies, &"wood_dark", 0.035, 0.05, 1.32, Vector3(side * 0.30, 0.56, 0.0), Vector3(0.0, 0.0, side * -14.0), 6)
		PlaceholderPalette.sphere(trophies, &"bone", 0.07, 0.13, Vector3(side * 0.46, 1.24, 0.0), Vector3.ZERO, 6, 3)
		PlaceholderPalette.box(trophies, &"team_blue", Vector3(0.36, 0.22, 0.035), Vector3(side * 0.63, 1.08, 0.0))
		PlaceholderPalette.box(trophies, &"team_blue_light", Vector3(0.16, 0.08, 0.04), Vector3(side * 0.58, 1.12, 0.01))
		PlaceholderPalette.prism(trophies, &"team_blue_dark", Vector3(0.20, 0.22, 0.035), Vector3(side * 0.86, 0.96, 0.0), Vector3(0.0, 0.0, side * -90.0))
	PlaceholderPalette.sphere(trophies, &"bone", 0.12, 0.22, Vector3(0.0, 0.92, 0.10), Vector3.ZERO, 7, 3)
	PlaceholderPalette.box(trophies, &"bone", Vector3(0.16, 0.12, 0.14), Vector3(0.0, 0.78, 0.10))
	PlaceholderPalette.sphere(trophies, &"hair_dark", 0.03, 0.05, Vector3(-0.05, 0.94, 0.21), Vector3.ZERO, 4, 2)
	PlaceholderPalette.sphere(trophies, &"hair_dark", 0.03, 0.05, Vector3(0.05, 0.94, 0.21), Vector3.ZERO, 4, 2)
	# Trophy chain and lion medallion across the chest.
	for link_i: int in range(7):
		var link_x: float = -0.27 + 0.09 * float(link_i)
		var link_y: float = 1.88 - 0.16 * sin(float(link_i) / 6.0 * PI)
		PlaceholderPalette.torus(root, &"gold", 0.035, 0.06, Vector3(link_x, link_y, 0.39), Vector3(90.0, 0.0, 0.0), 6, 4)
	PlaceholderPalette.cylinder(root, &"gold_bright", 0.13, 0.13, 0.06, Vector3(0.0, 1.44, 0.40), Vector3(90.0, 0.0, 0.0), 8)
	PlaceholderPalette.sphere(root, &"team_blue", 0.085, 0.08, Vector3(0.0, 1.44, 0.43), Vector3.ZERO, 6, 2)
	# Massive glaive: tall haft, gold collars, sweeping blade and blue war ribbon.
	var glaive := PlaceholderPalette.group(root, "Glaive", Vector3(0.92, 0.20, 0.34), Vector3(5.0, 0.0, -7.0))
	PlaceholderPalette.cylinder(glaive, &"wood_dark", 0.055, 0.072, 2.30, Vector3(0.0, 1.08, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(glaive, &"iron_dark", 0.07, 0.085, 0.24, Vector3(0.0, 0.04, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(glaive, &"gold", 0.075, 0.062, 0.16, Vector3(0.0, 2.24, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(glaive, &"leather_dark", 0.07, 0.07, 0.46, Vector3(0.0, 0.20, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.box(glaive, &"steel_dark", Vector3(0.20, 0.46, 0.13), Vector3(-0.02, 2.38, 0.0))
	PlaceholderPalette.prism(glaive, &"steel_light", Vector3(0.40, 0.70, 0.085), Vector3(-0.19, 2.46, 0.0), Vector3(0.0, 0.0, 24.0))
	PlaceholderPalette.prism(glaive, &"steel_light", Vector3(0.24, 0.40, 0.08), Vector3(-0.22, 2.04, 0.0), Vector3(0.0, 0.0, 204.0))
	PlaceholderPalette.prism(glaive, &"gold_bright", Vector3(0.15, 0.28, 0.10), Vector3(0.13, 2.48, 0.0), Vector3(0.0, 0.0, -18.0))
	PlaceholderPalette.box(glaive, &"gold", Vector3(0.18, 0.07, 0.14), Vector3(-0.02, 2.57, 0.0))
	PlaceholderPalette.box(glaive, &"team_blue", Vector3(0.36, 0.26, 0.035), Vector3(0.22, 2.02, 0.0))
	PlaceholderPalette.box(glaive, &"team_blue_light", Vector3(0.18, 0.10, 0.04), Vector3(0.18, 2.05, 0.01))
	PlaceholderPalette.prism(glaive, &"team_blue_dark", Vector3(0.24, 0.26, 0.035), Vector3(0.51, 1.89, 0.0), Vector3(0.0, 0.0, -90.0))
	return root
