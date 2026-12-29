class_name CharacterHeroModels
extends RefCounted
## Hero models: Knight, Ranger, Rogue and Commander hero variants.
## Primitive-only Node3D / MeshInstance3D trees with cached PlaceholderPalette
## materials, feet resting on y = 0 and front facing +Z.

const CharacterBase = preload("res://scripts/presentation/content/character_model_base.gd")
const CharacterGear = preload("res://scripts/presentation/content/character_model_equipment.gd")


static func build_knight() -> Node3D:
	var root := CharacterBase.new_root("KnightHeroModel")
	CharacterBase.add_legs(root, &"steel_dark", &"iron_dark")
	PlaceholderPalette.box(root, &"steel", Vector3(0.62, 0.60, 0.36), Vector3(0.0, 1.16, 0.0))
	# Blue tabard with gold trim and emblem.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.36, 0.82, 0.06), Vector3(0.0, 0.98, 0.20))
	PlaceholderPalette.box(root, &"gold", Vector3(0.38, 0.08, 0.075), Vector3(0.0, 0.60, 0.20))
	PlaceholderPalette.box(root, &"gold", Vector3(0.14, 0.14, 0.075), Vector3(0.0, 1.16, 0.205))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.66, 0.10, 0.40), Vector3(0.0, 0.86, 0.0))
	PlaceholderPalette.sphere(root, &"steel_light", 0.18, 0.30, Vector3(-0.43, 1.44, 0.0))
	PlaceholderPalette.sphere(root, &"steel_light", 0.18, 0.30, Vector3(0.43, 1.44, 0.0))
	CharacterBase.add_head(root, 1.66)
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.40, 0.28, 0.40), Vector3(0.0, 1.82, 0.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.34, 0.07, 0.05), Vector3(0.0, 1.72, 0.205))
	PlaceholderPalette.prism(root, &"team_blue", Vector3(0.10, 0.26, 0.46), Vector3(0.0, 2.06, -0.02))
	PlaceholderPalette.sphere(root, &"gold", 0.06, 0.12, Vector3(0.0, 2.20, -0.02), Vector3.ZERO, 5, 2)
	# Arms: shield arm forward-left, sword arm raised forward-right.
	CharacterBase.add_arm(root, "ArmLeft", -1.0, Vector3(-30.0, 0.0, -22.0), &"steel", &"steel_dark")
	CharacterBase.add_arm(root, "ArmRight", 1.0, Vector3(-38.0, 0.0, 16.0), &"steel", &"steel_dark")
	CharacterGear.add_sword(root, Vector3(0.56, 0.93, 0.40), Vector3(6.0, 0.0, -6.0))
	# Heater shield: blue field, gold rim, lower point and boss.
	var shield := PlaceholderPalette.group(root, "Shield", Vector3(-0.56, 1.02, 0.34), Vector3(0.0, -20.0, -4.0))
	PlaceholderPalette.box(shield, &"team_blue", Vector3(0.52, 0.56, 0.08), Vector3(0.0, 0.10, 0.0))
	PlaceholderPalette.prism(shield, &"team_blue", Vector3(0.52, 0.30, 0.08), Vector3(0.0, -0.33, 0.0), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.58, 0.08, 0.10), Vector3(0.0, 0.40, 0.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.08, 0.52, 0.095), Vector3(0.0, 0.10, 0.005))
	PlaceholderPalette.box(shield, &"team_blue_light", Vector3(0.30, 0.30, 0.085), Vector3(0.0, 0.10, 0.045), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.cylinder(shield, &"gold_bright", 0.10, 0.10, 0.07, Vector3(0.0, 0.10, 0.075), Vector3(90.0, 0.0, 0.0), 6)
	PlaceholderPalette.box(shield, &"team_blue_light", Vector3(0.07, 0.07, 0.09), Vector3(0.0, 0.10, 0.09))
	# Beauty pass: royal cape with gold hem, tassets, layered pauldrons and a plumed helm.
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.80, 1.14, 0.09), Vector3(0.0, 0.96, -0.25), Vector3(9.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.46, 1.06, 0.05), Vector3(0.0, 0.98, -0.30), Vector3(9.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.82, 0.09, 0.10), Vector3(0.0, 0.42, -0.34), Vector3(9.0, 0.0, 0.0))
	for side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.24, 0.34, 0.07), Vector3(side * 0.17, 0.74, 0.20))
		PlaceholderPalette.box(root, &"gold", Vector3(0.26, 0.06, 0.08), Vector3(side * 0.17, 0.90, 0.205))
		PlaceholderPalette.box(root, &"gold", Vector3(0.30, 0.07, 0.28), Vector3(side * 0.43, 1.59, 0.0))
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.10, 0.24, 0.30), Vector3(side * 0.25, 1.70, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.30, 0.10, 0.06), Vector3(0.0, 1.58, 0.205))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.26, 0.20, 0.07), Vector3(0.0, 1.70, 0.21))
	for bar_x: float in [-0.08, 0.0, 0.08]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.035, 0.16, 0.035), Vector3(bar_x, 1.70, 0.245))
	# Layered plume: tall centre feather flanked by lighter and darker quills.
	PlaceholderPalette.prism(root, &"team_blue_light", Vector3(0.08, 0.38, 0.30), Vector3(0.0, 2.10, 0.0))
	PlaceholderPalette.prism(root, &"team_blue_dark", Vector3(0.10, 0.30, 0.22), Vector3(0.0, 2.02, -0.20), Vector3(-24.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.10, 0.07, 0.34), Vector3(0.0, 1.97, 0.0))
	return root


static func build_ranger() -> Node3D:
	var root := CharacterBase.new_root("RangerHeroModel")
	CharacterBase.add_legs(root, &"leather", &"leather_dark")
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.56, 0.60, 0.32), Vector3(0.0, 1.16, 0.0))
	PlaceholderPalette.box(root, &"forest_dark", Vector3(0.58, 0.22, 0.36), Vector3(0.0, 0.82, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.60, 0.09, 0.40), Vector3(0.0, 0.94, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.10, 0.09, 0.05), Vector3(0.0, 0.94, 0.205))
	PlaceholderPalette.box(root, &"leather_light", Vector3(0.08, 0.72, 0.05), Vector3(0.0, 1.18, 0.175), Vector3(0.0, 0.0, 32.0))
	# Cloak with lighter lining and gold hem, leaf-clasp mantle.
	PlaceholderPalette.box(root, &"forest_dark", Vector3(0.70, 1.26, 0.10), Vector3(0.0, 0.96, -0.25), Vector3(8.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.36, 1.20, 0.05), Vector3(0.0, 0.94, -0.30), Vector3(8.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.72, 0.07, 0.10), Vector3(0.0, 0.36, -0.35), Vector3(8.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.76, 0.18, 0.46), Vector3(0.0, 1.43, -0.02))
	PlaceholderPalette.box(root, &"forest_light", Vector3(0.80, 0.07, 0.48), Vector3(0.0, 1.34, -0.02))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.08, 0.14, Vector3(-0.34, 1.44, 0.16))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.08, 0.14, Vector3(0.34, 1.44, 0.16))
	# Hood opens at the front so the face shows; feathered cap crest sweeps back.
	CharacterBase.add_head(root, 1.66)
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.42, 0.26, 0.34), Vector3(0.0, 1.82, -0.06))
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.08, 0.30, 0.34), Vector3(-0.21, 1.74, -0.03))
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.08, 0.30, 0.34), Vector3(0.21, 1.74, -0.03))
	PlaceholderPalette.prism(root, &"forest_dark", Vector3(0.30, 0.26, 0.30), Vector3(0.0, 2.06, -0.12), Vector3(-18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"forest_dark", Vector3(0.44, 0.07, 0.08), Vector3(0.0, 1.92, 0.10))
	PlaceholderPalette.box(root, &"gold", Vector3(0.06, 0.30, 0.05), Vector3(0.22, 2.02, 0.0), Vector3(0.0, 0.0, 28.0))
	# Leather bracers and a hip quiver of spare arrows.
	CharacterBase.add_arm(root, "ArmLeft", -1.0, Vector3(-35.0, 0.0, -25.0), &"forest_green", &"leather_light")
	CharacterBase.add_arm(root, "ArmRight", 1.0, Vector3(-10.0, 0.0, 10.0), &"forest_green", &"leather_light")
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.50, 0.09, 0.38), Vector3(0.0, 0.84, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.12, 0.10, 0.06), Vector3(0.08, 0.84, 0.195))
	PlaceholderPalette.box(root, &"leather", Vector3(0.16, 0.24, 0.14), Vector3(-0.27, 0.80, 0.08))
	CharacterGear.add_quiver(root, Vector3(0.20, 1.15, -0.30), Vector3(0.0, 0.0, -20.0))
	CharacterGear.add_bow(root, Vector3(-0.68, 1.0, 0.34), Vector3(0.0, 30.0, -6.0))
	return root


static func build_rogue() -> Node3D:
	var root := CharacterBase.new_root("RogueHeroModel")
	CharacterBase.add_legs(root, &"rogue_dark", &"rogue_mid")
	PlaceholderPalette.box(root, &"rogue_mid", Vector3(0.54, 0.58, 0.30), Vector3(0.0, 1.16, 0.0))
	PlaceholderPalette.box(root, &"rogue_dark", Vector3(0.56, 0.24, 0.34), Vector3(0.0, 0.82, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.58, 0.09, 0.36), Vector3(0.0, 0.93, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.10, 0.09, 0.05), Vector3(0.0, 0.93, 0.19))
	PlaceholderPalette.box(root, &"leather_light", Vector3(0.07, 0.70, 0.05), Vector3(0.0, 1.20, 0.165), Vector3(0.0, 0.0, -34.0))
	# Blue scarf and trailing tail keep the rogue readable as a team unit.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.42, 0.14, 0.38), Vector3(0.0, 1.49, 0.0))
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.12, 0.52, 0.05), Vector3(-0.16, 1.20, -0.22), Vector3(12.0, 0.0, 8.0))
	PlaceholderPalette.box(root, &"rogue_plum", Vector3(0.20, 0.12, 0.26), Vector3(-0.38, 1.45, 0.0))
	PlaceholderPalette.box(root, &"rogue_plum", Vector3(0.20, 0.12, 0.26), Vector3(0.38, 1.45, 0.0))
	# Face wrap, hood and swept point.
	CharacterBase.add_head(root, 1.68)
	PlaceholderPalette.box(root, &"rogue_dark", Vector3(0.35, 0.13, 0.35), Vector3(0.0, 1.60, 0.0))
	PlaceholderPalette.box(root, &"rogue_mid", Vector3(0.38, 0.10, 0.35), Vector3(0.0, 1.71, 0.0))
	PlaceholderPalette.box(root, &"rogue_dark", Vector3(0.42, 0.24, 0.38), Vector3(0.0, 1.87, -0.05))
	PlaceholderPalette.box(root, &"rogue_mid", Vector3(0.42, 0.08, 0.39), Vector3(0.0, 1.84, -0.05))
	PlaceholderPalette.prism(root, &"rogue_mid", Vector3(0.26, 0.24, 0.30), Vector3(0.0, 2.07, -0.15), Vector3(-24.0, 0.0, 0.0))
	PlaceholderPalette.prism(root, &"royal_purple", Vector3(0.14, 0.20, 0.20), Vector3(0.0, 2.02, -0.24), Vector3(-50.0, 0.0, 0.0))
	# Royal-purple half cape pinned with a silver clasp, belt pouches and a bandolier.
	PlaceholderPalette.box(root, &"royal_purple", Vector3(0.52, 0.96, 0.07), Vector3(-0.10, 1.00, -0.235), Vector3(9.0, 0.0, 4.0))
	PlaceholderPalette.box(root, &"rogue_mid", Vector3(0.20, 0.86, 0.05), Vector3(-0.18, 0.98, -0.27), Vector3(9.0, 0.0, 4.0))
	PlaceholderPalette.sphere(root, &"steel_light", 0.075, 0.13, Vector3(-0.34, 1.47, 0.14))
	PlaceholderPalette.sphere(root, &"steel_light", 0.075, 0.13, Vector3(0.34, 1.47, 0.14))
	PlaceholderPalette.box(root, &"leather_light", Vector3(0.09, 0.74, 0.05), Vector3(0.06, 1.18, 0.195), Vector3(0.0, 0.0, -34.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.15, 0.20, 0.13), Vector3(0.30, 0.80, 0.05))
	PlaceholderPalette.box(root, &"leather", Vector3(0.14, 0.18, 0.12), Vector3(-0.30, 0.80, 0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.08, 0.08, 0.05), Vector3(0.30, 0.88, 0.11))
	# Splayed arms with pouched sleeves, purple armbands and twin daggers.
	var arm_left: Node3D = CharacterBase.add_arm(root, "ArmLeft", -1.0, Vector3(-28.0, 0.0, -26.0), &"rogue_mid", &"rogue_dark")
	var arm_right: Node3D = CharacterBase.add_arm(root, "ArmRight", 1.0, Vector3(-28.0, 0.0, 26.0), &"rogue_mid", &"rogue_dark")
	CharacterBase.add_twin_arm_box(arm_left, arm_right, &"royal_purple", Vector3(0.20, 0.10, 0.20), Vector3(0.0, -0.22, 0.0))
	CharacterGear.add_dagger(arm_left, Vector3(0.0, -0.64, 0.02), Vector3(0.0, 0.0, 8.0))
	CharacterGear.add_dagger(arm_right, Vector3(0.0, -0.64, 0.02), Vector3(0.0, 0.0, -8.0))
	return root


static func build_commander() -> Node3D:
	var root := CharacterBase.new_root("CommanderHeroModel")
	CharacterBase.add_legs(root, &"steel_dark", &"iron_dark", 0.84, 0.17, 0.19)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.68, 0.60, 0.40), Vector3(0.0, 1.17, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.34, 0.16, 0.06), Vector3(0.0, 1.22, 0.215))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.44, 0.38, 0.07), Vector3(0.0, 0.80, 0.23))
	PlaceholderPalette.box(root, &"gold", Vector3(0.46, 0.08, 0.08), Vector3(0.0, 0.62, 0.23))
	PlaceholderPalette.box(root, &"gold", Vector3(0.72, 0.10, 0.44), Vector3(0.0, 0.88, 0.0))
	PlaceholderPalette.sphere(root, &"gold", 0.20, 0.34, Vector3(-0.47, 1.46, 0.0))
	PlaceholderPalette.sphere(root, &"gold", 0.20, 0.34, Vector3(0.47, 1.46, 0.0))
	# Helmet with gold brow band, visor slit and tall blue plume.
	CharacterBase.add_head(root, 1.68)
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.42, 0.28, 0.42), Vector3(0.0, 1.86, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.44, 0.07, 0.44), Vector3(0.0, 1.72, 0.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.34, 0.07, 0.05), Vector3(0.0, 1.82, 0.215))
	PlaceholderPalette.prism(root, &"team_blue", Vector3(0.12, 0.42, 0.36), Vector3(0.0, 2.20, -0.04))
	PlaceholderPalette.sphere(root, &"gold", 0.07, 0.14, Vector3(0.0, 2.42, -0.04), Vector3.ZERO, 5, 2)
	# Heavy arms: upright sword on the left, tall banner on the right.
	CharacterBase.add_arm(root, "ArmLeft", -1.0, Vector3(-40.0, 0.0, -20.0), &"steel", &"steel_dark", 0.58, 0.18, 0.42)
	CharacterBase.add_arm(root, "ArmRight", 1.0, Vector3(-25.0, 0.0, 24.0), &"steel", &"steel_dark", 0.58, 0.18, 0.42)
	CharacterGear.add_sword(root, Vector3(-0.61, 0.95, 0.40), Vector3(4.0, 0.0, 6.0), 1.0, true)
	var banner := PlaceholderPalette.group(root, "Banner", Vector3(0.66, 0.0, 0.24))
	PlaceholderPalette.cylinder(banner, &"wood_dark", 0.045, 0.06, 3.5, Vector3(0.0, 1.75, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(banner, &"gold", 0.09, 0.22, Vector3(0.0, 3.56, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(banner, &"team_blue", Vector3(0.86, 0.62, 0.06), Vector3(0.48, 3.0, 0.0))
	PlaceholderPalette.box(banner, &"gold", Vector3(0.90, 0.08, 0.07), Vector3(0.48, 3.33, 0.0))
	PlaceholderPalette.box(banner, &"gold", Vector3(0.90, 0.08, 0.07), Vector3(0.48, 2.67, 0.0))
	PlaceholderPalette.box(banner, &"gold", Vector3(0.20, 0.20, 0.08), Vector3(0.44, 3.0, 0.0), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(banner, &"gold_bright", Vector3(0.11, 0.11, 0.10), Vector3(0.44, 3.0, 0.0), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.prism(banner, &"team_blue_dark", Vector3(0.86, 0.30, 0.055), Vector3(0.48, 2.54, 0.0), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(banner, &"gold", Vector3(0.70, 0.05, 0.06), Vector3(0.48, 2.46, 0.0))
	# Beauty pass: long royal cape, gilded breastplate, layered pauldrons and crowned helm.
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.92, 1.32, 0.10), Vector3(0.0, 0.90, -0.27), Vector3(9.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"crimson", Vector3(0.50, 1.24, 0.05), Vector3(0.0, 0.90, -0.32), Vector3(9.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.94, 0.10, 0.11), Vector3(0.0, 0.30, -0.39), Vector3(9.0, 0.0, 0.0))
	for side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.sphere(root, &"gold_bright", 0.15, 0.24, Vector3(side * 0.47, 1.62, 0.0), Vector3.ZERO, 6, 3)
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.24, 0.10, 0.34), Vector3(side * 0.48, 1.56, 0.0))
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.26, 0.36, 0.08), Vector3(side * 0.18, 0.70, 0.22))
		PlaceholderPalette.box(root, &"gold", Vector3(0.28, 0.07, 0.09), Vector3(side * 0.18, 0.89, 0.22))
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.10, 0.28, 0.34), Vector3(side * 0.27, 1.80, 0.0))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.30, 0.16, 0.07), Vector3(0.0, 1.36, 0.25))
	PlaceholderPalette.box(root, &"gold", Vector3(0.50, 0.08, 0.07), Vector3(0.0, 1.05, 0.25))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.30, 0.20, 0.07), Vector3(0.0, 1.84, 0.225))
	for bar_x: float in [-0.09, 0.0, 0.09]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.035, 0.16, 0.035), Vector3(bar_x, 1.84, 0.26))
	# Gold laurel crown with a crimson gem and taller double plume.
	PlaceholderPalette.cylinder(root, &"gold_bright", 0.25, 0.25, 0.08, Vector3(0.0, 2.02, 0.0), Vector3.ZERO, 8)
	for crown_x: float in [-0.18, 0.0, 0.18]:
		PlaceholderPalette.prism(root, &"gold_bright", Vector3(0.08, 0.16, 0.08), Vector3(crown_x, 2.12, 0.08))
	PlaceholderPalette.sphere(root, &"crimson", 0.055, 0.10, Vector3(0.0, 2.04, 0.25))
	PlaceholderPalette.prism(root, &"team_blue_light", Vector3(0.09, 0.46, 0.36), Vector3(0.0, 2.30, -0.02))
	PlaceholderPalette.prism(root, &"crimson", Vector3(0.12, 0.34, 0.24), Vector3(0.0, 2.16, -0.24), Vector3(-22.0, 0.0, 0.0))
	return root


# --- Units -----------------------------------------------------------------
