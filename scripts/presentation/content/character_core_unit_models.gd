class_name CharacterCoreUnitModels
extends RefCounted
## Core humanoid unit models: Militia, Swordsman, Spearman, Archer,
## Crossbowman, Healer and Worker.
## Primitive-only Node3D / MeshInstance3D trees with cached PlaceholderPalette
## materials, feet resting on y = 0 and front facing +Z.

const CharacterBase = preload("res://scripts/presentation/content/character_model_base.gd")
const CharacterGear = preload("res://scripts/presentation/content/character_model_equipment.gd")


static func build_militia() -> Node3D:
	var root := CharacterBase.new_root("MilitiaUnitModel")
	CharacterBase.add_legs(root, &"cloth_brown", &"leather_dark", 0.84, 0.14, 0.16)
	PlaceholderPalette.box(root, &"cloth_brown", Vector3(0.58, 0.58, 0.32), Vector3(0.0, 1.15, 0.0))
	PlaceholderPalette.box(root, &"cloth_olive", Vector3(0.60, 0.20, 0.34), Vector3(0.0, 0.84, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.62, 0.08, 0.36), Vector3(0.0, 0.95, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.09, 0.70, 0.05), Vector3(0.0, 1.18, 0.17), Vector3(0.0, 0.0, 38.0))
	CharacterBase.add_arm(root, "ArmLeft", -1.0, Vector3(-8.0, 0.0, -10.0), &"cloth_cream", &"skin")
	CharacterBase.add_arm(root, "ArmRight", 1.0, Vector3(-32.0, 0.0, 14.0), &"cloth_cream", &"skin")
	# Peasant head with flat cap and blue band.
	CharacterBase.add_head(root, 1.65)
	PlaceholderPalette.cylinder(root, &"cloth_olive", 0.20, 0.25, 0.14, Vector3(0.0, 1.88, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(root, &"team_blue", 0.255, 0.255, 0.06, Vector3(0.0, 1.82, 0.0), Vector3.ZERO, 7)
	# Pitchfork.
	var fork := PlaceholderPalette.group(root, "Pitchfork", Vector3(0.55, 0.08, 0.30), Vector3(0.0, 0.0, -3.0))
	PlaceholderPalette.cylinder(fork, &"wood_light", 0.035, 0.04, 2.0, Vector3(0.0, 1.0, 0.0), Vector3.ZERO, 5)
	PlaceholderPalette.box(fork, &"iron_dark", Vector3(0.36, 0.06, 0.06), Vector3(0.0, 2.0, 0.0))
	for x: float in [-0.16, 0.0, 0.16]:
		PlaceholderPalette.box(fork, &"iron_dark", Vector3(0.05, 0.30, 0.05), Vector3(x, 2.18 if x == 0.0 else 2.16, 0.0))
		PlaceholderPalette.prism(fork, &"steel_light", Vector3(0.06, 0.13, 0.05), Vector3(x, 2.39 if x == 0.0 else 2.37, 0.0))
	PlaceholderPalette.box(fork, &"leather", Vector3(0.07, 0.30, 0.07), Vector3(0.0, 1.35, 0.0))
	# Beauty pass: patched wool tunic, rope belt, pouch, bedroll and a wooden buckler.
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.22, 0.18, 0.06), Vector3(-0.16, 1.24, 0.165), Vector3(0.0, 0.0, 14.0))
	PlaceholderPalette.box(root, &"cloth_olive", Vector3(0.64, 0.14, 0.40), Vector3(0.0, 1.40, 0.0))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.12, 0.10, 0.06), Vector3(0.20, 1.42, 0.19))
	PlaceholderPalette.torus(root, &"leather_light", 0.27, 0.31, Vector3(0.0, 0.86, 0.0), Vector3.ZERO, 8, 4)
	PlaceholderPalette.box(root, &"leather", Vector3(0.16, 0.20, 0.12), Vector3(-0.26, 0.82, 0.14))
	PlaceholderPalette.sphere(root, &"canvas", 0.10, 0.20, Vector3(0.28, 0.80, 0.14))
	PlaceholderPalette.cylinder(root, &"canvas_dark", 0.11, 0.11, 0.50, Vector3(0.0, 1.24, -0.28), Vector3(0.0, 0.0, 90.0), 6)
	PlaceholderPalette.cylinder(root, &"leather_dark", 0.115, 0.115, 0.05, Vector3(-0.18, 1.24, -0.28), Vector3(0.0, 0.0, 90.0), 6)
	PlaceholderPalette.cylinder(root, &"leather_dark", 0.115, 0.115, 0.05, Vector3(0.18, 1.24, -0.28), Vector3(0.0, 0.0, 90.0), 6)
	var buckler := PlaceholderPalette.group(root, "MilitiaBuckler", Vector3(-0.56, 1.02, 0.30), Vector3(0.0, -22.0, 0.0))
	PlaceholderPalette.cylinder(buckler, &"wood", 0.28, 0.28, 0.06, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 9)
	PlaceholderPalette.torus(buckler, &"iron_dark", 0.24, 0.30, Vector3(0.0, 0.0, 0.02), Vector3(90.0, 0.0, 0.0), 9, 4)
	PlaceholderPalette.sphere(buckler, &"bronze", 0.08, 0.14, Vector3(0.0, 0.0, 0.05))
	return root


static func build_swordsman() -> Node3D:
	var root := CharacterBase.new_root("SwordsmanUnitModel")
	CharacterBase.add_legs(root, &"cloth_olive", &"leather_dark")
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.60, 0.60, 0.34), Vector3(0.0, 1.16, 0.0))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.62, 0.24, 0.36), Vector3(0.0, 0.82, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.64, 0.09, 0.38), Vector3(0.0, 0.94, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.10, 0.09, 0.05), Vector3(0.0, 0.94, 0.20))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.08, 0.52, 0.05), Vector3(0.0, 1.18, 0.185))
	CharacterBase.add_arm(root, "ArmLeft", -1.0, Vector3(-30.0, 0.0, -20.0), &"team_blue", &"skin")
	CharacterBase.add_arm(root, "ArmRight", 1.0, Vector3(-40.0, 0.0, 18.0), &"team_blue", &"skin")
	# Kettle helmet: low crown and wide brim.
	CharacterBase.add_head(root, 1.66)
	PlaceholderPalette.cylinder(root, &"steel", 0.10, 0.23, 0.22, Vector3(0.0, 1.88, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(root, &"steel_dark", 0.34, 0.34, 0.05, Vector3(0.0, 1.78, 0.0), Vector3.ZERO, 8)
	# Round shield strapped to the left arm.
	var shield := PlaceholderPalette.group(root, "RoundShield", Vector3(-0.55, 1.04, 0.34), Vector3(0.0, -18.0, 0.0))
	PlaceholderPalette.cylinder(shield, &"team_blue", 0.34, 0.34, 0.07, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 10)
	PlaceholderPalette.torus(shield, &"gold", 0.29, 0.37, Vector3(0.0, 0.0, 0.02), Vector3(90.0, 0.0, 0.0), 10, 4)
	PlaceholderPalette.cylinder(shield, &"gold", 0.09, 0.09, 0.07, Vector3(0.0, 0.0, 0.07), Vector3(90.0, 0.0, 0.0), 6)
	PlaceholderPalette.box(shield, &"team_blue_light", Vector3(0.16, 0.44, 0.075), Vector3(0.0, 0.0, 0.035))
	PlaceholderPalette.box(shield, &"team_blue_light", Vector3(0.44, 0.16, 0.075), Vector3(0.0, 0.0, 0.035))
	PlaceholderPalette.cylinder(shield, &"gold_bright", 0.10, 0.10, 0.075, Vector3(0.0, 0.0, 0.075), Vector3(90.0, 0.0, 0.0), 6)
	CharacterGear.add_sword(root, Vector3(0.56, 0.92, 0.40), Vector3(5.0, 0.0, -7.0), 0.78, false)
	# Beauty pass: split tabard tails, plumed kettle helm, mail coif and sheathed sidearm.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.22, 0.44, 0.05), Vector3(-0.15, 0.68, 0.20))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.22, 0.44, 0.05), Vector3(0.15, 0.68, 0.20))
	PlaceholderPalette.box(root, &"gold", Vector3(0.24, 0.06, 0.06), Vector3(-0.15, 0.47, 0.20))
	PlaceholderPalette.box(root, &"gold", Vector3(0.24, 0.06, 0.06), Vector3(0.15, 0.47, 0.20))
	PlaceholderPalette.prism(root, &"team_blue", Vector3(0.08, 0.24, 0.20), Vector3(0.0, 2.14, -0.03))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.05, 0.10, Vector3(0.0, 2.02, 0.20))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.38, 0.12, 0.38), Vector3(0.0, 1.72, -0.02))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.10, 0.08, 0.44), Vector3(-0.30, 0.88, 0.02), Vector3(0.0, 0.0, -18.0))
	PlaceholderPalette.box(root, &"bronze", Vector3(0.12, 0.14, 0.07), Vector3(-0.32, 0.82, 0.22))
	PlaceholderPalette.sphere(root, &"team_blue", 0.17, 0.28, Vector3(-0.43, 1.55, 0.0))
	return root


static func build_spearman() -> Node3D:
	var root := CharacterBase.new_root("SpearmanUnitModel")
	CharacterBase.add_legs(root, &"cloth_brown", &"leather_dark")
	PlaceholderPalette.box(root, &"leather", Vector3(0.58, 0.58, 0.34), Vector3(0.0, 1.16, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.34, 0.80, 0.05), Vector3(0.0, 0.96, 0.19))
	PlaceholderPalette.box(root, &"gold", Vector3(0.36, 0.07, 0.06), Vector3(0.0, 0.60, 0.19))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.62, 0.09, 0.38), Vector3(0.0, 0.94, 0.0))
	PlaceholderPalette.sphere(root, &"leather_light", 0.15, 0.24, Vector3(-0.40, 1.43, 0.0))
	PlaceholderPalette.sphere(root, &"leather_light", 0.15, 0.24, Vector3(0.40, 1.43, 0.0))
	CharacterBase.add_arm(root, "ArmLeft", -1.0, Vector3(-15.0, 0.0, -14.0), &"leather", &"skin")
	CharacterBase.add_arm(root, "ArmRight", 1.0, Vector3(-25.0, 0.0, 16.0), &"leather", &"skin")
	# Nasal helm and long spear with blue pennant.
	CharacterBase.add_head(root, 1.66)
	PlaceholderPalette.cylinder(root, &"steel", 0.12, 0.24, 0.24, Vector3(0.0, 1.88, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.06, 0.24, 0.05), Vector3(0.0, 1.70, 0.19))
	var spear := PlaceholderPalette.group(root, "LongSpear", Vector3(0.55, 0.04, 0.31), Vector3(0.0, 0.0, -2.0))
	PlaceholderPalette.cylinder(spear, &"wood_light", 0.035, 0.04, 2.55, Vector3(0.0, 1.275, 0.0), Vector3.ZERO, 5)
	PlaceholderPalette.cylinder(spear, &"steel_dark", 0.055, 0.045, 0.12, Vector3(0.0, 2.57, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.prism(spear, &"steel_light", Vector3(0.16, 0.42, 0.06), Vector3(0.0, 2.83, 0.0))
	PlaceholderPalette.box(spear, &"team_blue", Vector3(0.24, 0.12, 0.03), Vector3(0.16, 2.42, 0.0))
	PlaceholderPalette.box(spear, &"gold", Vector3(0.05, 0.08, 0.05), Vector3(0.0, 2.48, 0.0))
	PlaceholderPalette.box(spear, &"cloth_cream", Vector3(0.20, 0.06, 0.03), Vector3(0.14, 2.36, 0.0))
	# Beauty pass: kite shield, mail aventail, leather belt pouch and layered mantle.
	var kite := PlaceholderPalette.group(root, "KiteShield", Vector3(-0.56, 1.00, 0.34), Vector3(0.0, -18.0, -4.0))
	PlaceholderPalette.box(kite, &"team_blue", Vector3(0.44, 0.50, 0.07), Vector3(0.0, 0.10, 0.0))
	PlaceholderPalette.prism(kite, &"team_blue", Vector3(0.44, 0.34, 0.07), Vector3(0.0, -0.32, 0.0), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(kite, &"gold", Vector3(0.48, 0.07, 0.085), Vector3(0.0, 0.36, 0.0))
	PlaceholderPalette.box(kite, &"cloth_cream", Vector3(0.10, 0.46, 0.08), Vector3(0.0, 0.10, 0.01))
	PlaceholderPalette.box(kite, &"cloth_cream", Vector3(0.34, 0.10, 0.08), Vector3(0.0, 0.16, 0.01))
	PlaceholderPalette.cylinder(kite, &"gold", 0.075, 0.075, 0.06, Vector3(0.0, 0.10, 0.06), Vector3(90.0, 0.0, 0.0), 6)
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.40, 0.16, 0.38), Vector3(0.0, 1.66, -0.03))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.12, 0.30, 0.38), Vector3(-0.20, 1.62, -0.02))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.12, 0.30, 0.38), Vector3(0.20, 1.62, -0.02))
	PlaceholderPalette.box(root, &"leather_light", Vector3(0.64, 0.12, 0.42), Vector3(0.0, 1.42, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.16, 0.20, 0.13), Vector3(0.28, 0.82, 0.14))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.14, 0.14, 0.06), Vector3(-0.20, 0.72, 0.19))
	return root


static func build_archer() -> Node3D:
	var root := CharacterBase.new_root("ArcherUnitModel")
	CharacterBase.add_legs(root, &"leather", &"leather_dark", 0.84, 0.14, 0.16)
	PlaceholderPalette.box(root, &"cloth_olive", Vector3(0.56, 0.58, 0.32), Vector3(0.0, 1.16, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.58, 0.22, 0.35), Vector3(0.0, 0.83, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.60, 0.10, 0.38), Vector3(0.0, 0.95, 0.0))
	PlaceholderPalette.box(root, &"leather_light", Vector3(0.08, 0.70, 0.05), Vector3(0.0, 1.18, 0.175), Vector3(0.0, 0.0, 32.0))
	CharacterBase.add_arm(root, "ArmLeft", -1.0, Vector3(-38.0, 0.0, -24.0), &"cloth_olive", &"leather_light")
	CharacterBase.add_arm(root, "ArmRight", 1.0, Vector3(-18.0, 0.0, 12.0), &"cloth_olive", &"leather_light")
	# Open-front green hood with gold feather; face and eyes stay readable.
	CharacterBase.add_head(root, 1.66)
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.42, 0.26, 0.32), Vector3(0.0, 1.82, -0.06))
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.08, 0.30, 0.32), Vector3(-0.21, 1.74, -0.04))
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.08, 0.30, 0.32), Vector3(0.21, 1.74, -0.04))
	PlaceholderPalette.prism(root, &"forest_light", Vector3(0.26, 0.20, 0.26), Vector3(0.0, 2.03, -0.12), Vector3(-16.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"forest_dark", Vector3(0.42, 0.06, 0.07), Vector3(0.0, 1.92, 0.04))
	PlaceholderPalette.box(root, &"gold", Vector3(0.05, 0.26, 0.05), Vector3(0.20, 2.0, 0.0), Vector3(0.0, 0.0, 26.0))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.04, 0.14, 0.04), Vector3(0.25, 2.17, 0.0), Vector3(0.0, 0.0, 26.0))
	# Beauty pass: short shoulder cape, bracer, belt quiver pouch and tunic trim.
	PlaceholderPalette.box(root, &"forest_dark", Vector3(0.62, 0.50, 0.07), Vector3(0.0, 1.24, -0.22), Vector3(8.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"forest_light", Vector3(0.64, 0.07, 0.08), Vector3(0.0, 1.49, -0.17))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.44, 0.08, 0.38), Vector3(0.0, 0.88, 0.0))
	PlaceholderPalette.box(root, &"leather_light", Vector3(0.15, 0.18, 0.12), Vector3(0.28, 0.82, 0.12))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.15, 0.22, 0.14), Vector3(-0.30, 0.82, 0.12))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.07, 0.10, 0.07), Vector3(-0.30, 0.96, 0.14))
	CharacterGear.add_quiver(root, Vector3(0.20, 1.16, -0.28), Vector3(0.0, 0.0, -22.0))
	CharacterGear.add_bow(root, Vector3(-0.68, 0.99, 0.36), Vector3(0.0, 28.0, -8.0), 0.96)
	return root


static func build_crossbowman() -> Node3D:
	var root := CharacterBase.new_root("CrossbowmanUnitModel")
	CharacterBase.add_legs(root, &"cloth_brown", &"leather_dark", 0.84, 0.16, 0.18)
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.60, 0.60, 0.36), Vector3(0.0, 1.16, 0.0))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.26, 0.50, 0.05), Vector3(0.0, 1.16, 0.19))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.64, 0.09, 0.40), Vector3(0.0, 0.94, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.10, 0.09, 0.05), Vector3(0.0, 0.94, 0.21))
	PlaceholderPalette.sphere(root, &"steel", 0.17, 0.28, Vector3(-0.42, 1.44, 0.0))
	PlaceholderPalette.sphere(root, &"steel", 0.17, 0.28, Vector3(0.42, 1.44, 0.0))
	CharacterBase.add_arm(root, "ArmLeft", -1.0, Vector3(-60.9, 0.0, 37.1), &"steel_dark", &"leather_dark")
	CharacterBase.add_arm(root, "ArmRight", 1.0, Vector3(-51.7, 0.0, -34.3), &"steel_dark", &"leather_dark")
	# Crossbow held level at chest height, pointing forward (+Z).
	var bow := PlaceholderPalette.group(root, "Crossbow", Vector3(0.0, 1.33, 0.62), Vector3(-6.0, 0.0, 0.0))
	PlaceholderPalette.box(bow, &"wood", Vector3(0.11, 0.11, 1.05), Vector3.ZERO)
	PlaceholderPalette.box(bow, &"steel_dark", Vector3(1.02, 0.06, 0.07), Vector3(0.0, 0.03, 0.42))
	PlaceholderPalette.box(bow, &"steel_dark", Vector3(0.14, 0.05, 0.18), Vector3(-0.55, 0.03, 0.36), Vector3(0.0, -24.0, 0.0))
	PlaceholderPalette.box(bow, &"steel_dark", Vector3(0.14, 0.05, 0.18), Vector3(0.55, 0.03, 0.36), Vector3(0.0, 24.0, 0.0))
	PlaceholderPalette.box(bow, &"cloth_cream", Vector3(1.0, 0.025, 0.025), Vector3(0.0, 0.03, 0.30))
	PlaceholderPalette.box(bow, &"wood_light", Vector3(0.035, 0.035, 0.70), Vector3(0.0, 0.09, 0.20))
	PlaceholderPalette.box(bow, &"iron_dark", Vector3(0.05, 0.16, 0.05), Vector3(0.0, -0.12, -0.30))
	# Sallet helm with tail and blue crest.
	CharacterBase.add_head(root, 1.66)
	PlaceholderPalette.cylinder(root, &"steel", 0.10, 0.25, 0.24, Vector3(0.0, 1.88, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.34, 0.16, 0.10), Vector3(0.0, 1.76, -0.22))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.07, 0.14, 0.34), Vector3(0.0, 2.05, -0.03))
	# Beauty pass: plumed sallet, bolt case, back pavise and tabard trim.
	PlaceholderPalette.prism(root, &"team_blue_light", Vector3(0.08, 0.24, 0.26), Vector3(0.0, 2.18, -0.08), Vector3(-12.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.25, 0.05, 0.25), Vector3(0.0, 1.80, -0.02))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.18, 0.44, 0.15), Vector3(0.30, 1.02, -0.04), Vector3(0.0, 0.0, 10.0))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.16, 0.09, 0.16), Vector3(0.34, 1.26, -0.04), Vector3(0.0, 0.0, 10.0))
	var pavise := PlaceholderPalette.group(root, "Pavise", Vector3(0.0, 1.12, -0.30), Vector3(-6.0, 0.0, 0.0))
	PlaceholderPalette.box(pavise, &"wood", Vector3(0.56, 0.86, 0.07), Vector3.ZERO)
	PlaceholderPalette.box(pavise, &"team_blue", Vector3(0.40, 0.68, 0.075), Vector3.ZERO)
	PlaceholderPalette.box(pavise, &"gold", Vector3(0.56, 0.07, 0.085), Vector3(0.0, 0.40, 0.0))
	PlaceholderPalette.box(pavise, &"gold", Vector3(0.07, 0.78, 0.085), Vector3(0.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.30, 0.06, 0.07), Vector3(0.0, 0.90, 0.19))
	PlaceholderPalette.box(root, &"gold", Vector3(0.30, 0.06, 0.07), Vector3(0.0, 1.42, 0.19))
	return root


static func build_healer() -> Node3D:
	var root := CharacterBase.new_root("HealerUnitModel")
	# Flowing white robe with gold hem and green stole.
	PlaceholderPalette.cylinder(root, &"cloth_white", 0.30, 0.46, 0.95, Vector3(0.0, 0.475, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"gold", 0.468, 0.472, 0.08, Vector3(0.0, 0.05, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.54, 0.58, 0.32), Vector3(0.0, 1.18, 0.0))
	PlaceholderPalette.box(root, &"heal_green", Vector3(0.10, 0.62, 0.05), Vector3(-0.11, 1.20, 0.17), Vector3(0.0, 0.0, 20.0))
	PlaceholderPalette.box(root, &"heal_green", Vector3(0.10, 0.62, 0.05), Vector3(0.11, 1.20, 0.17), Vector3(0.0, 0.0, -20.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.58, 0.08, 0.36), Vector3(0.0, 0.98, 0.0))
	PlaceholderPalette.box(root, &"heal_green", Vector3(0.16, 0.18, 0.10), Vector3(0.22, 0.88, 0.20))
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.62, 0.18, 0.42), Vector3(0.0, 1.48, -0.02))
	CharacterBase.add_arm(root, "ArmLeft", -1.0, Vector3(-35.0, 0.0, -18.0), &"cloth_cream", &"skin")
	CharacterBase.add_arm(root, "ArmRight", 1.0, Vector3(-52.0, 0.0, 14.0), &"cloth_cream", &"skin")
	# Head, hair bun and gold circlet.
	CharacterBase.add_head(root, 1.66)
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.36, 0.16, 0.36), Vector3(0.0, 1.80, -0.02))
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.18, 0.18, 0.18), Vector3(0.0, 1.80, -0.24))
	PlaceholderPalette.box(root, &"gold", Vector3(0.36, 0.06, 0.05), Vector3(0.0, 1.80, 0.17))
	# Staff with gold crook, glowing green gem and leaves.
	var staff := PlaceholderPalette.group(root, "HealingStaff", Vector3(-0.56, 0.0, 0.34), Vector3(0.0, 0.0, -3.0))
	PlaceholderPalette.cylinder(staff, &"wood_light", 0.04, 0.045, 2.0, Vector3(0.0, 1.0, 0.0), Vector3.ZERO, 5)
	PlaceholderPalette.torus(staff, &"gold", 0.10, 0.17, Vector3(0.0, 2.06, 0.0), Vector3(90.0, 0.0, 0.0), 8, 4)
	PlaceholderPalette.sphere(staff, &"heal_glow", 0.085, 0.17, Vector3(0.0, 2.06, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.prism(staff, &"heal_green", Vector3(0.10, 0.24, 0.05), Vector3(-0.17, 1.84, 0.0), Vector3(0.0, 0.0, 40.0))
	PlaceholderPalette.prism(staff, &"heal_green", Vector3(0.10, 0.24, 0.05), Vector3(0.17, 1.84, 0.0), Vector3(0.0, 0.0, -40.0))
	# Soft green aura ring at the feet.
	PlaceholderPalette.torus(root, &"heal_glow", 0.40, 0.50, Vector3(0.0, 0.03, 0.0), Vector3.ZERO, 10, 4)
	PlaceholderPalette.torus(root, &"gold", 0.29, 0.33, Vector3(0.0, 0.035, 0.0), Vector3.ZERO, 12, 4)
	# Beauty pass: veiled cowl, halo, layered mantle, satchel and floating motes.
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.46, 0.20, 0.40), Vector3(0.0, 1.48, -0.03))
	PlaceholderPalette.box(root, &"gold", Vector3(0.50, 0.06, 0.42), Vector3(0.0, 1.40, -0.02))
	PlaceholderPalette.box(root, &"cloth_white", Vector3(0.44, 0.20, 0.34), Vector3(0.0, 1.88, -0.08))
	PlaceholderPalette.box(root, &"cloth_white", Vector3(0.10, 0.34, 0.32), Vector3(-0.21, 1.72, -0.06))
	PlaceholderPalette.box(root, &"cloth_white", Vector3(0.10, 0.34, 0.32), Vector3(0.21, 1.72, -0.06))
	PlaceholderPalette.torus(root, &"heal_glow", 0.26, 0.32, Vector3(0.0, 1.98, -0.12), Vector3(90.0, 0.0, 0.0), 12, 4)
	PlaceholderPalette.cylinder(root, &"cloth_white", 0.26, 0.42, 0.36, Vector3(0.0, 0.68, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.box(root, &"heal_green", Vector3(0.12, 0.34, 0.06), Vector3(0.0, 0.86, 0.25))
	PlaceholderPalette.box(root, &"heal_green", Vector3(0.30, 0.12, 0.06), Vector3(0.0, 0.92, 0.25))
	PlaceholderPalette.box(root, &"leather", Vector3(0.22, 0.26, 0.14), Vector3(-0.30, 0.76, 0.10), Vector3(0.0, 0.0, 8.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.11, 0.11, 0.05), Vector3(-0.30, 0.82, 0.18))
	for mote: Vector3 in [Vector3(0.52, 1.55, 0.30), Vector3(-0.34, 2.30, -0.12), Vector3(0.30, 2.10, -0.30)]:
		PlaceholderPalette.sphere(root, &"heal_glow", 0.055, 0.12, mote, Vector3.ZERO, 5, 2)
	return root



## Camp labourer: short tunic, cloth cap, canvas pack and a felling axe.
## Shorter and stockier than the militia so workers read at a glance in a crowd.
static func build_worker() -> Node3D:
	var root := CharacterBase.new_root("WorkerUnitModel")
	CharacterBase.add_legs(root, &"cloth_brown", &"leather_dark", 0.80, 0.14, 0.16)
	PlaceholderPalette.box(root, &"cloth_olive", Vector3(0.58, 0.56, 0.32), Vector3(0.0, 1.10, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.44, 0.42, 0.06), Vector3(0.0, 1.16, 0.18))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.62, 0.11, 0.36), Vector3(0.0, 0.90, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.64, 0.07, 0.38), Vector3(0.0, 0.84, 0.0))
	CharacterBase.add_arm(root, "ArmLeft", -1.0, Vector3(-14.0, 0.0, -12.0), &"cloth_olive", &"skin", 0.52, 0.15)
	CharacterBase.add_arm(root, "ArmRight", 1.0, Vector3(-40.0, 0.0, 14.0), &"cloth_olive", &"skin", 0.52, 0.15)
	CharacterBase.add_head(root, 1.62)
	PlaceholderPalette.cylinder(root, &"cloth_brown", 0.17, 0.25, 0.13, Vector3(0.0, 1.87, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.38, 0.05, 0.38), Vector3(0.0, 1.80, 0.0))
	# Canvas pack sack with two crossing leather straps.
	PlaceholderPalette.sphere(root, &"canvas", 0.27, 0.60, Vector3(0.0, 1.20, -0.31), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.08, 0.50, 0.32), Vector3(-0.17, 1.30, 0.0), Vector3(0.0, 0.0, 16.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.08, 0.50, 0.32), Vector3(0.17, 1.30, 0.0), Vector3(0.0, 0.0, -16.0))
	# Felling axe held upright in the right hand.
	var axe := PlaceholderPalette.group(root, "FellingAxe", Vector3(0.56, 0.06, 0.34), Vector3(0.0, 0.0, -4.0))
	PlaceholderPalette.cylinder(axe, &"wood_light", 0.035, 0.04, 1.22, Vector3(0.0, 0.61, 0.0), Vector3.ZERO, 5)
	PlaceholderPalette.box(axe, &"steel_dark", Vector3(0.28, 0.22, 0.07), Vector3(0.11, 1.14, 0.0))
	PlaceholderPalette.box(axe, &"steel_light", Vector3(0.10, 0.32, 0.05), Vector3(0.28, 1.14, 0.0))
	PlaceholderPalette.box(axe, &"bronze", Vector3(0.07, 0.12, 0.085), Vector3(0.0, 1.14, 0.0))
	PlaceholderPalette.box(axe, &"leather", Vector3(0.075, 0.24, 0.075), Vector3(0.0, 0.86, 0.0))
	# Beauty pass: tool belt with hammer and saw, bedroll on the pack, hat feather.
	PlaceholderPalette.box(root, &"leather", Vector3(0.66, 0.10, 0.40), Vector3(0.0, 0.78, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.16, 0.22, 0.13), Vector3(-0.28, 0.72, 0.13))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.24, 0.09, 0.07), Vector3(0.28, 0.80, 0.15), Vector3(0.0, 0.0, 22.0))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.07, 0.34, 0.07), Vector3(0.30, 0.68, 0.16), Vector3(0.0, 0.0, 22.0))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.05, 0.26, 0.035), Vector3(-0.24, 0.74, 0.20), Vector3(0.0, 0.0, -16.0))
	PlaceholderPalette.cylinder(root, &"cloth_wine", 0.13, 0.13, 0.58, Vector3(0.0, 1.50, -0.34), Vector3(0.0, 0.0, 90.0), 7)
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.64, 0.055, 0.29), Vector3(0.0, 1.50, -0.34))
	for band_x: float in [-0.18, 0.18]:
		PlaceholderPalette.torus(root, &"leather_dark", 0.125, 0.155, Vector3(band_x, 1.50, -0.34), Vector3(0.0, 0.0, 90.0), 8, 4)
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.18, 0.14, 0.055), Vector3(0.16, 1.06, 0.165), Vector3(0.0, 0.0, -10.0))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.055, 0.14, 0.055), Vector3(0.16, 1.06, 0.17), Vector3(0.0, 0.0, -10.0))
	return root


# --- Expansion roster units -------------------------------------------------
