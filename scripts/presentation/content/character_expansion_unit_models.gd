class_name CharacterExpansionUnitModels
extends RefCounted
## Expansion roster units: Man-at-Arms, Halberdier, Berserker, Skirmisher,
## Longbowman and Banner Bearer.
## Primitive-only Node3D / MeshInstance3D trees with cached PlaceholderPalette
## materials, feet resting on y = 0 and front facing +Z.

const CharacterBase = preload("res://scripts/presentation/content/character_model_base.gd")
const CharacterGear = preload("res://scripts/presentation/content/character_model_equipment.gd")

## Heavy armored infantry: bulkiest, tallest humanoid with a broad tower shield.
static func build_man_at_arms() -> Node3D:
	var root := CharacterBase.new_root("ManAtArmsUnitModel")
	CharacterBase.add_legs(root, &"steel_dark", &"iron_dark", 0.90, 0.19, 0.21)
	PlaceholderPalette.box(root, &"steel", Vector3(0.78, 0.68, 0.46), Vector3(0.0, 1.24, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.46, 0.50, 0.06), Vector3(0.0, 1.26, 0.255))
	PlaceholderPalette.box(root, &"gold", Vector3(0.50, 0.09, 0.07), Vector3(0.0, 1.03, 0.255))
	PlaceholderPalette.box(root, &"gold", Vector3(0.18, 0.18, 0.07), Vector3(0.0, 1.30, 0.26))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.80, 0.11, 0.50), Vector3(0.0, 0.93, 0.0))
	for side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.28, 0.24, 0.10), Vector3(side * 0.19, 0.80, 0.22))
		PlaceholderPalette.sphere(root, &"steel_light", 0.22, 0.38, Vector3(side * 0.50, 1.53, 0.0))
	CharacterBase.add_head(root, 1.80)
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.44, 0.32, 0.44), Vector3(0.0, 1.98, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.46, 0.06, 0.46), Vector3(0.0, 1.86, 0.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.36, 0.07, 0.05), Vector3(0.0, 1.96, 0.225))
	PlaceholderPalette.prism(root, &"team_blue", Vector3(0.11, 0.24, 0.44), Vector3(0.0, 2.26, -0.02))
	CharacterBase.add_arm(root, "ArmLeft", -1.0, Vector3(-30.0, 0.0, -24.0), &"steel", &"steel_dark", 0.62, 0.20, 0.47, 1.50)
	CharacterBase.add_arm(root, "ArmRight", 1.0, Vector3(-42.0, 0.0, 18.0), &"steel", &"steel_dark", 0.62, 0.20, 0.47, 1.50)
	CharacterGear.add_sword(root, Vector3(0.68, 0.98, 0.46), Vector3(6.0, 0.0, -6.0), 1.02, true)
	# Broad tower shield: blue field, gold cross and rim, pointed base.
	var shield := PlaceholderPalette.group(root, "TowerShield", Vector3(-0.68, 1.02, 0.40), Vector3(0.0, -16.0, -4.0))
	PlaceholderPalette.box(shield, &"team_blue", Vector3(0.66, 0.76, 0.09), Vector3(0.0, 0.12, 0.0))
	PlaceholderPalette.prism(shield, &"team_blue", Vector3(0.66, 0.26, 0.09), Vector3(0.0, -0.39, 0.0), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.72, 0.09, 0.11), Vector3(0.0, 0.50, 0.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.09, 0.80, 0.10), Vector3(0.0, 0.12, 0.01))
	PlaceholderPalette.cylinder(shield, &"gold", 0.11, 0.11, 0.08, Vector3(0.0, 0.12, 0.08), Vector3(90.0, 0.0, 0.0), 6)
	# Beauty pass: heavy cape, crested great helm, gorget, tassets and chevron shield.
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.94, 1.20, 0.10), Vector3(0.0, 0.94, -0.29), Vector3(9.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.52, 1.10, 0.055), Vector3(0.0, 0.96, -0.34), Vector3(9.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.96, 0.10, 0.11), Vector3(0.0, 0.36, -0.38), Vector3(9.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.56, 0.14, 0.44), Vector3(0.0, 1.56, 0.0))
	for side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.28, 0.42, 0.08), Vector3(side * 0.20, 0.70, 0.25))
		PlaceholderPalette.box(root, &"gold", Vector3(0.30, 0.07, 0.10), Vector3(side * 0.20, 0.90, 0.26))
		PlaceholderPalette.box(root, &"gold", Vector3(0.38, 0.08, 0.32), Vector3(side * 0.50, 1.68, 0.0))
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.12, 0.26, 0.42), Vector3(side * 0.28, 1.84, 0.0))
	PlaceholderPalette.prism(root, &"team_blue_light", Vector3(0.10, 0.40, 0.30), Vector3(0.0, 2.30, -0.02))
	PlaceholderPalette.prism(root, &"crimson", Vector3(0.12, 0.30, 0.20), Vector3(0.0, 2.16, -0.22), Vector3(-24.0, 0.0, 0.0))
	PlaceholderPalette.box(shield, &"team_blue_light", Vector3(0.44, 0.10, 0.085), Vector3(0.0, 0.36, 0.035), Vector3(0.0, 0.0, 24.0))
	PlaceholderPalette.box(shield, &"team_blue_light", Vector3(0.44, 0.10, 0.085), Vector3(0.0, 0.36, 0.035), Vector3(0.0, 0.0, -24.0))
	PlaceholderPalette.box(shield, &"gold_bright", Vector3(0.14, 0.14, 0.10), Vector3(0.0, 0.12, 0.07), Vector3(0.0, 0.0, 45.0))
	return root



## Medium armored polearm infantry with a kettle helm and an axe-headed halberd.
static func build_halberdier() -> Node3D:
	var root := CharacterBase.new_root("HalberdierUnitModel")
	CharacterBase.add_legs(root, &"cloth_brown", &"leather_dark", 0.86, 0.15, 0.17)
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.60, 0.60, 0.36), Vector3(0.0, 1.17, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.32, 0.74, 0.05), Vector3(0.0, 1.00, 0.195))
	PlaceholderPalette.box(root, &"gold", Vector3(0.34, 0.07, 0.06), Vector3(0.0, 0.65, 0.195))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.64, 0.09, 0.40), Vector3(0.0, 0.94, 0.0))
	PlaceholderPalette.sphere(root, &"steel", 0.16, 0.26, Vector3(-0.42, 1.44, 0.0))
	PlaceholderPalette.sphere(root, &"leather", 0.15, 0.24, Vector3(0.42, 1.44, 0.0))
	CharacterBase.add_arm(root, "ArmLeft", -1.0, Vector3(-42.0, 0.0, -24.0), &"steel_dark", &"leather_dark", 0.58, 0.16, 0.40, 1.40)
	CharacterBase.add_arm(root, "ArmRight", 1.0, Vector3(-30.0, 0.0, 14.0), &"cloth_brown", &"leather_dark", 0.58, 0.16, 0.40, 1.40)
	CharacterBase.add_head(root, 1.66)
	PlaceholderPalette.cylinder(root, &"steel", 0.10, 0.23, 0.22, Vector3(0.0, 1.88, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(root, &"steel_dark", 0.35, 0.35, 0.05, Vector3(0.0, 1.78, 0.0), Vector3.ZERO, 8)
	# Halberd: long shaft, top spike, axe blade, rear hook and blue tassel.
	var halberd := PlaceholderPalette.group(root, "Halberd", Vector3(-0.56, 0.04, 0.34), Vector3(0.0, 0.0, 2.0))
	PlaceholderPalette.cylinder(halberd, &"wood_light", 0.038, 0.042, 2.50, Vector3(0.0, 1.25, 0.0), Vector3.ZERO, 5)
	PlaceholderPalette.box(halberd, &"steel_dark", Vector3(0.075, 0.42, 0.075), Vector3(0.0, 2.28, 0.0))
	PlaceholderPalette.box(halberd, &"steel", Vector3(0.30, 0.38, 0.06), Vector3(0.21, 2.44, 0.0))
	PlaceholderPalette.prism(halberd, &"steel_light", Vector3(0.28, 0.22, 0.058), Vector3(0.43, 2.44, 0.0), Vector3(0.0, 0.0, -90.0))
	PlaceholderPalette.box(halberd, &"steel_dark", Vector3(0.24, 0.10, 0.055), Vector3(-0.17, 2.42, 0.0))
	PlaceholderPalette.prism(halberd, &"steel_light", Vector3(0.15, 0.46, 0.06), Vector3(0.0, 2.79, 0.0))
	PlaceholderPalette.box(halberd, &"team_blue", Vector3(0.12, 0.20, 0.03), Vector3(0.09, 2.06, 0.0))
	PlaceholderPalette.box(halberd, &"gold", Vector3(0.05, 0.06, 0.05), Vector3(0.0, 2.10, 0.0))
	PlaceholderPalette.prism(halberd, &"steel_light", Vector3(0.10, 0.30, 0.05), Vector3(0.36, 2.44, 0.03), Vector3(0.0, 0.0, -90.0))
	PlaceholderPalette.box(halberd, &"leather", Vector3(0.08, 0.30, 0.08), Vector3(0.0, 1.20, 0.0))
	# Beauty pass: mail skirt, plumed kettle helm, layered shoulder plates and pouch.
	for skirt_x: float in [-0.17, 0.0, 0.17]:
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.16, 0.36, 0.08), Vector3(skirt_x, 0.68, 0.22))
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.16, 0.36, 0.08), Vector3(skirt_x, 0.68, -0.22))
	PlaceholderPalette.box(root, &"cloth_brown", Vector3(0.60, 0.18, 0.38), Vector3(0.0, 1.44, 0.0))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.68, 0.20, 0.44), Vector3(0.0, 1.66, -0.02))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.12, 0.28, 0.40), Vector3(-0.22, 1.62, 0.0))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.12, 0.28, 0.40), Vector3(0.22, 1.62, 0.0))
	PlaceholderPalette.prism(root, &"team_blue", Vector3(0.08, 0.24, 0.24), Vector3(0.0, 2.10, -0.04))
	PlaceholderPalette.sphere(root, &"gold", 0.05, 0.10, Vector3(-0.42, 1.55, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.15, 0.20, 0.12), Vector3(0.24, 0.82, 0.20))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.07, 0.22, 0.05), Vector3(-0.22, 1.06, 0.20), Vector3(0.0, 0.0, 16.0))
	return root



## Lightly armored shock fighter: bare arms, fur mantle, wild hair and twin axes.
static func build_berserker() -> Node3D:
	var root := CharacterBase.new_root("BerserkerUnitModel")
	CharacterBase.add_legs(root, &"cloth_brown", &"leather_dark", 0.84, 0.16, 0.17)
	PlaceholderPalette.box(root, &"skin", Vector3(0.62, 0.56, 0.34), Vector3(0.0, 1.15, 0.0))
	PlaceholderPalette.box(root, &"cloth_brown", Vector3(0.74, 0.20, 0.46), Vector3(0.0, 1.41, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.11, 0.62, 0.37), Vector3(0.0, 1.16, 0.0), Vector3(0.0, 0.0, 28.0))
	PlaceholderPalette.box(root, &"cloth_brown", Vector3(0.62, 0.24, 0.38), Vector3(0.0, 0.86, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.66, 0.08, 0.42), Vector3(0.0, 0.97, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.14, 0.10, 0.06), Vector3(0.0, 0.97, 0.215))
	var arm_left: Node3D = CharacterBase.add_arm(root, "ArmLeft", -1.0, Vector3(-30.0, 0.0, -52.0), &"skin", &"leather_dark", 0.56, 0.18, 0.40, 1.40)
	var arm_right: Node3D = CharacterBase.add_arm(root, "ArmRight", 1.0, Vector3(-30.0, 0.0, 52.0), &"skin", &"leather_dark", 0.56, 0.18, 0.40, 1.40)
	CharacterBase.add_twin_arm_box(arm_left, arm_right, &"team_blue", Vector3(0.20, 0.10, 0.20), Vector3(0.0, -0.30, 0.0))
	CharacterBase.add_head(root, 1.66)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.34, 0.06, 0.05), Vector3(0.0, 1.73, 0.17))
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.28, 0.16, 0.10), Vector3(0.0, 1.55, 0.17))
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.42, 0.28, 0.42), Vector3(0.0, 1.83, -0.03))
	PlaceholderPalette.prism(root, &"hair_brown", Vector3(0.18, 0.34, 0.18), Vector3(0.0, 2.12, -0.03))
	PlaceholderPalette.prism(root, &"hair_brown", Vector3(0.13, 0.26, 0.15), Vector3(-0.17, 2.04, -0.03), Vector3(0.0, 0.0, 24.0))
	PlaceholderPalette.prism(root, &"hair_brown", Vector3(0.13, 0.26, 0.15), Vector3(0.17, 2.04, -0.03), Vector3(0.0, 0.0, -24.0))
	# Twin bearded axes held upright at either side, blades facing outward.
	for side: float in CharacterBase.MIRROR_SIDES:
		var axe := PlaceholderPalette.group(root, "WarAxeLeft" if side < 0.0 else "WarAxeRight", Vector3(side * 0.86, 0.05, 0.34), Vector3(0.0, 0.0, -side * 10.0))
		PlaceholderPalette.cylinder(axe, &"wood_light", 0.035, 0.04, 1.12, Vector3(0.0, 0.56, 0.0), Vector3.ZERO, 5)
		PlaceholderPalette.box(axe, &"steel_dark", Vector3(0.24, 0.26, 0.07), Vector3(side * 0.11, 0.92, 0.0))
		PlaceholderPalette.prism(axe, &"steel_light", Vector3(0.12, 0.34, 0.058), Vector3(side * 0.26, 0.92, 0.0), Vector3(0.0, 0.0, -side * 90.0))
		PlaceholderPalette.box(axe, &"steel_dark", Vector3(0.10, 0.09, 0.06), Vector3(side * -0.13, 0.92, 0.0))
		PlaceholderPalette.box(axe, &"leather", Vector3(0.075, 0.26, 0.075), Vector3(0.0, 0.48, 0.0))
	# Beauty pass: shaggy fur mantle tufts, bone trophy skull, war paint and bracers.
	for tuft_x: float in [-0.32, -0.12, 0.12, 0.32]:
		PlaceholderPalette.sphere(root, &"fur", 0.17, 0.30, Vector3(tuft_x, 1.47, -0.04), Vector3.ZERO, 6, 3)
		PlaceholderPalette.sphere(root, &"fur_dark", 0.14, 0.26, Vector3(tuft_x, 1.39, 0.14), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(root, &"fur_dark", Vector3(0.74, 0.13, 0.48), Vector3(0.0, 1.32, 0.0))
	# Trophy skull pauldron with horns on the left shoulder; fur boot trim.
	PlaceholderPalette.sphere(root, &"bone", 0.18, 0.30, Vector3(-0.44, 1.56, 0.02), Vector3.ZERO, 6, 3)
	PlaceholderPalette.prism(root, &"bone", Vector3(0.09, 0.28, 0.09), Vector3(-0.58, 1.72, 0.02), Vector3(0.0, 0.0, 30.0))
	PlaceholderPalette.prism(root, &"bone", Vector3(0.09, 0.28, 0.09), Vector3(-0.30, 1.72, 0.02), Vector3(0.0, 0.0, -30.0))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.06, 0.05, 0.04), Vector3(-0.49, 1.58, 0.18))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.06, 0.05, 0.04), Vector3(-0.39, 1.58, 0.18))
	# Blue war paint bands and a necklace of teeth.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.30, 0.055, 0.04), Vector3(0.0, 1.34, 0.18))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.06, 0.16, 0.04), Vector3(-0.10, 1.24, 0.18), Vector3(0.0, 0.0, 18.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.06, 0.16, 0.04), Vector3(0.10, 1.24, 0.18), Vector3(0.0, 0.0, -18.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.26, 0.05, 0.04), Vector3(0.0, 1.70, 0.175))
	for tooth_x: float in [-0.13, -0.04, 0.05, 0.14]:
		PlaceholderPalette.prism(root, &"bone", Vector3(0.06, 0.13, 0.05), Vector3(tooth_x, 1.44, 0.20), Vector3(180.0, 0.0, 0.0))
	for side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.box(root, &"leather_dark", Vector3(0.20, 0.12, 0.20), Vector3(side * 0.41, 1.26, 0.0))
		PlaceholderPalette.sphere(root, &"fur_dark", 0.145, 0.18, Vector3(side * 0.16, 0.27, 0.02), Vector3.ZERO, 6, 2)
	return root



## Light fast javelin thrower with a small buckler and a back quiver of javelins.
static func build_skirmisher() -> Node3D:
	var root := CharacterBase.new_root("SkirmisherUnitModel")
	CharacterBase.add_legs(root, &"cloth_cream", &"leather_dark", 0.82, 0.13, 0.14)
	PlaceholderPalette.box(root, &"cloth_olive", Vector3(0.50, 0.54, 0.28), Vector3(0.0, 1.12, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.56, 0.08, 0.32), Vector3(0.0, 0.86, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.10, 0.64, 0.05), Vector3(0.0, 1.14, 0.155), Vector3(0.0, 0.0, 32.0))
	CharacterBase.add_arm(root, "ArmLeft", -1.0, Vector3(-48.0, 0.0, -22.0), &"cloth_olive", &"skin", 0.52, 0.13, 0.34, 1.36)
	CharacterBase.add_arm(root, "ArmRight", 1.0, Vector3(-140.0, 0.0, 20.0), &"cloth_olive", &"skin", 0.52, 0.13, 0.34, 1.36)
	CharacterBase.add_head(root, 1.64)
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.34, 0.16, 0.36), Vector3(0.0, 1.84, -0.02))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.36, 0.07, 0.37), Vector3(0.0, 1.77, 0.0))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.10, 0.28, 0.10), Vector3(0.0, 1.70, -0.24), Vector3(18.0, 0.0, 0.0))
	# Small round buckler on the left forearm.
	var buckler := PlaceholderPalette.group(root, "Buckler", Vector3(-0.56, 1.10, 0.38), Vector3(0.0, -20.0, 0.0))
	PlaceholderPalette.cylinder(buckler, &"team_blue", 0.25, 0.25, 0.06, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 10)
	PlaceholderPalette.torus(buckler, &"gold", 0.20, 0.27, Vector3(0.0, 0.0, 0.02), Vector3(90.0, 0.0, 0.0), 10, 4)
	PlaceholderPalette.cylinder(buckler, &"wood_dark", 0.07, 0.07, 0.07, Vector3(0.0, 0.0, 0.06), Vector3(90.0, 0.0, 0.0), 6)
	# Back quiver stuffed with long javelins.
	var quiver := PlaceholderPalette.group(root, "JavelinQuiver", Vector3(0.20, 1.14, -0.28), Vector3(0.0, 0.0, -22.0))
	PlaceholderPalette.box(quiver, &"leather", Vector3(0.17, 0.54, 0.15), Vector3.ZERO)
	PlaceholderPalette.box(quiver, &"leather_dark", Vector3(0.19, 0.07, 0.17), Vector3(0.0, 0.25, 0.0))
	for offset: Vector3 in [Vector3(-0.04, 0.28, 0.0), Vector3(0.045, 0.25, 0.03), Vector3(0.0, 0.22, -0.04)]:
		PlaceholderPalette.box(quiver, &"wood_light", Vector3(0.03, 1.02, 0.03), offset)
		PlaceholderPalette.prism(quiver, &"steel_light", Vector3(0.07, 0.16, 0.035), offset + Vector3(0.0, 0.58, 0.0))
	# Javelin ready in the raised right hand, pointing forward.
	var javelin := PlaceholderPalette.group(root, "Javelin", Vector3(0.56, 1.76, 0.36), Vector3(14.0, 0.0, 0.0))
	PlaceholderPalette.cylinder(javelin, &"wood_light", 0.028, 0.028, 1.45, Vector3(0.0, 0.0, 0.36), Vector3(90.0, 0.0, 0.0), 5)
	PlaceholderPalette.prism(javelin, &"steel_light", Vector3(0.09, 0.22, 0.04), Vector3(0.0, 0.0, 1.19), Vector3(90.0, 0.0, 0.0))
	PlaceholderPalette.box(javelin, &"leather_dark", Vector3(0.06, 0.20, 0.06), Vector3(0.0, 0.0, 0.0))
	PlaceholderPalette.box(javelin, &"team_blue", Vector3(0.07, 0.07, 0.12), Vector3(0.0, 0.0, -0.62))
	# Beauty pass: desert scarf mantle, feather crest, wrist bands and hip pouch.
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.54, 0.16, 0.36), Vector3(0.0, 1.42, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.58, 0.07, 0.38), Vector3(0.0, 1.34, 0.0))
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.46, 1.02, 0.06), Vector3(0.0, 0.90, -0.20), Vector3(10.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.12, 0.16, 0.05), Vector3(0.0, 1.08, 0.175))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.20, 0.06, 0.05), Vector3(0.0, 1.08, 0.175))
	PlaceholderPalette.prism(root, &"gold", Vector3(0.06, 0.26, 0.04), Vector3(0.20, 1.98, -0.16), Vector3(-24.0, 0.0, 18.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.38, 0.06, 0.39), Vector3(0.0, 1.77, 0.0))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.055, 0.10, Vector3(0.0, 1.77, 0.20))
	PlaceholderPalette.box(root, &"leather", Vector3(0.15, 0.20, 0.13), Vector3(-0.28, 0.80, 0.10))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.06, 0.30, 0.30), Vector3(-0.32, 1.38, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.06, 0.30, 0.30), Vector3(0.32, 1.38, 0.0))
	return root



## Hooded marksman with a long cloak and a tall scaled longbow.
static func build_longbowman() -> Node3D:
	var root := CharacterBase.new_root("LongbowmanUnitModel")
	CharacterBase.add_legs(root, &"leather_dark", &"leather_dark", 0.86, 0.14, 0.15)
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.52, 0.58, 0.30), Vector3(0.0, 1.16, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.56, 0.09, 0.34), Vector3(0.0, 0.94, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.38, 0.08, 0.32), Vector3(0.0, 1.40, 0.0))
	# Long hooded cloak: back panel, shoulder mantle and peaked hood.
	PlaceholderPalette.box(root, &"forest_dark", Vector3(0.60, 1.28, 0.09), Vector3(0.0, 1.00, -0.21), Vector3(7.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"forest_dark", Vector3(0.64, 0.16, 0.42), Vector3(0.0, 1.43, -0.02))
	CharacterBase.add_arm(root, "ArmLeft", -1.0, Vector3(-40.0, 0.0, -24.0), &"forest_green", &"leather_light", 0.56, 0.15, 0.36, 1.38)
	CharacterBase.add_arm(root, "ArmRight", 1.0, Vector3(-30.0, 0.0, 12.0), &"forest_green", &"leather_light", 0.56, 0.15, 0.36, 1.38)
	CharacterBase.add_head(root, 1.68)
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.43, 0.28, 0.34), Vector3(0.0, 1.84, -0.06))
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.08, 0.32, 0.34), Vector3(-0.215, 1.76, -0.04))
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.08, 0.32, 0.34), Vector3(0.215, 1.76, -0.04))
	PlaceholderPalette.prism(root, &"forest_dark", Vector3(0.28, 0.26, 0.28), Vector3(0.0, 2.10, -0.13), Vector3(-20.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"forest_dark", Vector3(0.44, 0.06, 0.07), Vector3(0.0, 1.95, 0.05))
	# Beauty pass: leaf cloak clasp, bracer, arm guard and belt pouch.
	PlaceholderPalette.sphere(root, &"gold_bright", 0.075, 0.13, Vector3(0.0, 1.62, 0.20))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.46, 0.09, 0.38), Vector3(0.0, 0.86, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.16, 0.22, 0.13), Vector3(-0.27, 0.80, 0.12))
	PlaceholderPalette.box(root, &"leather_light", Vector3(0.08, 0.34, 0.32), Vector3(-0.33, 1.22, 0.0))
	PlaceholderPalette.box(root, &"cloth_navy", Vector3(0.46, 0.10, 0.06), Vector3(0.0, 0.62, 0.17))
	PlaceholderPalette.box(root, &"forest_light", Vector3(0.52, 0.06, 0.33), Vector3(0.0, 1.08, 0.0))
	CharacterGear.add_quiver(root, Vector3(0.22, 1.18, -0.30), Vector3(0.0, 0.0, -18.0))
	CharacterGear.add_bow(root, Vector3(-0.70, 1.04, 0.36), Vector3(0.0, 26.0, -4.0), 1.42)
	return root



## Support infantry carrying a tall pole banner with a blue flag and green cross.
static func build_banner_bearer() -> Node3D:
	var root := CharacterBase.new_root("BannerBearerUnitModel")
	CharacterBase.add_legs(root, &"cloth_olive", &"leather_dark", 0.84, 0.15, 0.16)
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.58, 0.58, 0.34), Vector3(0.0, 1.15, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.08, 0.56, 0.36), Vector3(-0.14, 1.16, 0.0), Vector3(0.0, 0.0, 20.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.08, 0.56, 0.36), Vector3(0.14, 1.16, 0.0), Vector3(0.0, 0.0, -20.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.30, 0.76, 0.05), Vector3(0.0, 0.98, 0.19))
	PlaceholderPalette.box(root, &"gold", Vector3(0.32, 0.07, 0.06), Vector3(0.0, 0.62, 0.19))
	PlaceholderPalette.box(root, &"heal_green", Vector3(0.14, 0.14, 0.06), Vector3(0.0, 1.16, 0.215))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.62, 0.09, 0.38), Vector3(0.0, 0.93, 0.0))
	PlaceholderPalette.sphere(root, &"leather_light", 0.15, 0.24, Vector3(-0.41, 1.43, 0.0))
	PlaceholderPalette.sphere(root, &"cloth_cream", 0.15, 0.24, Vector3(0.41, 1.43, 0.0))
	PlaceholderPalette.box(root, &"leather_light", Vector3(0.18, 0.20, 0.10), Vector3(0.28, 0.86, 0.19))
	CharacterBase.add_arm(root, "ArmLeft", -1.0, Vector3(-52.0, 0.0, -14.0), &"cloth_cream", &"leather_light", 0.58, 0.15, 0.40, 1.40)
	CharacterBase.add_arm(root, "ArmRight", 1.0, Vector3(-20.0, 0.0, 16.0), &"cloth_cream", &"skin", 0.58, 0.15, 0.40, 1.40)
	CharacterBase.add_head(root, 1.66)
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.38, 0.24, 0.40), Vector3(0.0, 1.82, -0.02))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.40, 0.07, 0.41), Vector3(0.0, 1.76, 0.0))
	# Tall banner pole with crossbar, gold finial, blue flag and green cross.
	var banner := PlaceholderPalette.group(root, "Banner", Vector3(-0.60, 0.0, 0.30))
	PlaceholderPalette.cylinder(banner, &"wood_dark", 0.045, 0.055, 3.30, Vector3(0.0, 1.65, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(banner, &"gold", 0.085, 0.20, Vector3(0.0, 3.36, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(banner, &"wood_light", Vector3(0.90, 0.07, 0.07), Vector3(0.43, 3.16, 0.0))
	PlaceholderPalette.box(banner, &"team_blue", Vector3(0.78, 0.88, 0.05), Vector3(0.45, 2.68, 0.0))
	PlaceholderPalette.box(banner, &"gold", Vector3(0.82, 0.08, 0.06), Vector3(0.45, 3.12, 0.0))
	PlaceholderPalette.box(banner, &"gold", Vector3(0.82, 0.08, 0.06), Vector3(0.45, 2.24, 0.0))
	PlaceholderPalette.box(banner, &"heal_green", Vector3(0.16, 0.48, 0.065), Vector3(0.45, 2.68, 0.0))
	PlaceholderPalette.box(banner, &"heal_green", Vector3(0.48, 0.16, 0.065), Vector3(0.45, 2.68, 0.0))
	PlaceholderPalette.prism(banner, &"team_blue", Vector3(0.78, 0.26, 0.05), Vector3(0.45, 2.11, 0.0), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(banner, &"team_blue_dark", Vector3(0.10, 0.86, 0.035), Vector3(0.05, 2.68, -0.025))
	PlaceholderPalette.box(banner, &"gold_bright", Vector3(0.24, 0.24, 0.075), Vector3(0.45, 2.68, 0.01), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.sphere(banner, &"gold_bright", 0.075, 0.15, Vector3(0.45, 2.68, 0.045))
	for streamer: float in [0.0, 1.0]:
		PlaceholderPalette.box(banner, &"team_blue_light", Vector3(0.09, 0.62, 0.04), Vector3(0.86 + streamer * 0.13, 2.98 - streamer * 0.16, 0.0), Vector3(0.0, 0.0, -14.0 - streamer * 12.0))
		PlaceholderPalette.box(banner, &"gold", Vector3(0.11, 0.06, 0.05), Vector3(0.98 + streamer * 0.13, 2.68 - streamer * 0.16, 0.0), Vector3(0.0, 0.0, -14.0 - streamer * 12.0))
	for ring_y: float in [2.20, 3.10]:
		PlaceholderPalette.torus(banner, &"gold", 0.05, 0.09, Vector3(0.0, ring_y, 0.0), Vector3.ZERO, 8, 4)
	# Beauty pass: plumed pole-guard helm, padded shoulder plates, mail skirt and hip satchel.
	PlaceholderPalette.prism(root, &"team_blue", Vector3(0.09, 0.28, 0.30), Vector3(0.0, 2.14, -0.06), Vector3(-14.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.42, 0.07, 0.43), Vector3(0.0, 1.80, 0.0))
	for side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.30, 0.10, 0.42), Vector3(side * 0.42, 1.52, 0.0))
		PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.14, 0.34, 0.07), Vector3(side * 0.17, 0.68, 0.20))
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.14, 0.24, 0.07), Vector3(side * 0.34, 0.68, -0.19))
	PlaceholderPalette.box(root, &"gold", Vector3(0.08, 0.08, 0.05), Vector3(0.0, 0.93, 0.215))
	PlaceholderPalette.box(root, &"leather", Vector3(0.20, 0.24, 0.14), Vector3(-0.34, 0.80, 0.08))
	PlaceholderPalette.box(root, &"heal_green", Vector3(0.10, 0.10, 0.045), Vector3(-0.34, 0.82, 0.16))
	PlaceholderPalette.sphere(root, &"cloth_white", 0.16, 0.28, Vector3(0.0, 1.64, -0.02))
	return root
