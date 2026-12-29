class_name CharacterMountedModels
extends RefCounted
## Mounted and quadruped unit models: Cavalry, Scout, Lancer and War Hound.
## Primitive-only Node3D / MeshInstance3D trees with cached PlaceholderPalette
## materials, feet resting on y = 0 and front facing +Z.

const CharacterBase = preload("res://scripts/presentation/content/character_model_base.gd")


static func build_cavalry() -> Node3D:
	var root := CharacterBase.new_root("CavalryUnitModel")
	# Horse (faces +Z): bay barrel, arched neck, head, mane, tail, four legs and hooves.
	PlaceholderPalette.box(root, &"horse_bay", Vector3(0.62, 0.64, 1.45), Vector3(0.0, 1.15, 0.0))
	PlaceholderPalette.box(root, &"horse_bay", Vector3(0.36, 0.74, 0.42), Vector3(0.0, 1.55, 0.58), Vector3(25.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"horse_bay", Vector3(0.28, 0.30, 0.56), Vector3(0.0, 1.93, 0.88), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"horse_dark", Vector3(0.22, 0.20, 0.26), Vector3(0.0, 1.82, 1.12), Vector3(18.0, 0.0, 0.0))
	for ear_side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.prism(root, &"horse_bay", Vector3(0.08, 0.16, 0.07), Vector3(ear_side * 0.09, 2.12, 0.78), Vector3(-10.0, 0.0, ear_side * -8.0))
		PlaceholderPalette.sphere(root, &"hair_dark", 0.05, 0.08, Vector3(ear_side * 0.135, 1.98, 0.99))
		PlaceholderPalette.sphere(root, &"hair_dark", 0.045, 0.07, Vector3(ear_side * 0.095, 1.85, 1.23))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.10, 0.66, 0.20), Vector3(0.0, 1.70, 0.48), Vector3(25.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.12, 0.56, 0.14), Vector3(0.0, 1.02, -0.80), Vector3(-18.0, 0.0, 0.0))
	for side: float in CharacterBase.MIRROR_SIDES:
		for end_z: float in [-0.52, 0.52]:
			var leg_pivot: Node3D = CharacterBase.quad_pivot(root, side * 0.20, end_z, 0.82)
			CharacterBase.box_on_pivot(leg_pivot, &"horse_bay", Vector3(0.17, 0.84, 0.19), Vector3(side * 0.20, 0.42, end_z))
			CharacterBase.box_on_pivot(leg_pivot, &"horse_dark", Vector3(0.185, 0.40, 0.205), Vector3(side * 0.20, 0.25, end_z))
			CharacterBase.box_on_pivot(leg_pivot, &"steel_dark", Vector3(0.21, 0.12, 0.23), Vector3(side * 0.20, 0.06, end_z + 0.02))
	# Team blue saddle blanket with gold border and blue chest barding.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.68, 0.08, 0.64), Vector3(0.0, 1.51, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.74, 0.06, 0.70), Vector3(0.0, 1.465, -0.02))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.66, 0.44, 0.08), Vector3(0.0, 1.12, 0.74))
	# Rider (pivoted legs grip the saddle while the horse trots).
	for side: float in CharacterBase.MIRROR_SIDES:
		var rider_pivot: Node3D = CharacterBase.rider_pivot(root, side * 0.40, 1.49)
		CharacterBase.box_on_pivot(rider_pivot, &"cloth_olive", Vector3(0.15, 0.55, 0.22), Vector3(side * 0.40, 1.22, 0.0))
		CharacterBase.box_on_pivot(rider_pivot, &"iron_dark", Vector3(0.17, 0.16, 0.26), Vector3(side * 0.41, 0.90, 0.04))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.56, 0.58, 0.34), Vector3(0.0, 1.82, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.16, 0.16, 0.06), Vector3(0.0, 1.86, 0.16))
	CharacterBase.add_arm(root, "ArmLeft", -1.0, Vector3(-45.0, 0.0, -15.0), &"team_blue", &"steel_dark", 0.54, 0.15, 0.37, 2.06)
	CharacterBase.add_arm(root, "ArmRight", 1.0, Vector3(-35.0, 0.0, 20.0), &"team_blue", &"steel_dark", 0.54, 0.15, 0.37, 2.06)
	CharacterBase.add_head(root, 2.32)
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.40, 0.26, 0.40), Vector3(0.0, 2.47, -0.02))
	PlaceholderPalette.prism(root, &"team_blue", Vector3(0.10, 0.24, 0.44), Vector3(0.0, 2.70, -0.04))
	# Couched lance with blue pennant.
	var lance := PlaceholderPalette.group(root, "Lance", Vector3(0.62, 1.55, 0.30), Vector3(55.0, 0.0, -6.0))
	PlaceholderPalette.cylinder(lance, &"wood_light", 0.035, 0.045, 2.7, Vector3(0.0, 0.45, 0.0), Vector3.ZERO, 5)
	PlaceholderPalette.prism(lance, &"steel_light", Vector3(0.14, 0.36, 0.07), Vector3(0.0, 1.98, 0.0))
	PlaceholderPalette.box(lance, &"team_blue", Vector3(0.30, 0.15, 0.03), Vector3(0.18, 1.66, 0.0))
	PlaceholderPalette.cylinder(lance, &"leather_dark", 0.06, 0.06, 0.34, Vector3(0.0, 0.0, 0.0), Vector3.ZERO, 6)
	# Beauty pass: gold caparison border, rider cape/plume, reins and a round saddle shield.
	PlaceholderPalette.box(root, &"gold", Vector3(0.76, 0.06, 0.10), Vector3(0.0, 1.45, 0.33))
	PlaceholderPalette.box(root, &"gold", Vector3(0.76, 0.06, 0.10), Vector3(0.0, 1.45, -0.37))
	PlaceholderPalette.box(root, &"gold", Vector3(0.68, 0.42, 0.075), Vector3(0.0, 1.13, 0.79))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.16, 0.16, 0.05), Vector3(0.0, 1.14, 0.83), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.66, 1.00, 0.09), Vector3(0.0, 1.62, -0.26), Vector3(12.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.68, 0.07, 0.10), Vector3(0.0, 1.14, -0.38), Vector3(12.0, 0.0, 0.0))
	PlaceholderPalette.prism(root, &"team_blue_light", Vector3(0.09, 0.34, 0.30), Vector3(0.0, 2.90, -0.08), Vector3(-12.0, 0.0, 0.0))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.06, 0.11, Vector3(0.0, 2.68, 0.20))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.56, 0.055, 0.055), Vector3(0.22, 2.24, 0.52), Vector3(40.0, 0.0, 0.0))
	PlaceholderPalette.cylinder(root, &"team_blue", 0.26, 0.26, 0.06, Vector3(-0.42, 1.86, -0.08), Vector3(90.0, 0.0, 12.0), 9)
	PlaceholderPalette.torus(root, &"gold", 0.21, 0.29, Vector3(-0.42, 1.86, -0.05), Vector3(90.0, 0.0, 12.0), 9, 4)
	PlaceholderPalette.cylinder(root, &"gold_bright", 0.07, 0.07, 0.07, Vector3(-0.42, 1.86, 0.0), Vector3(90.0, 0.0, 12.0), 6)
	PlaceholderPalette.box(root, &"gold", Vector3(0.40, 0.06, 0.06), Vector3(0.0, 1.54, 0.70))
	return root

## Light outrider on a lean, smaller horse with a green cloak and short spear.
static func build_scout() -> Node3D:
	var root := CharacterBase.new_root("ScoutUnitModel")
	# Lean horse (faces +Z): narrower barrel, longer legs, small ears.
	PlaceholderPalette.box(root, &"leather", Vector3(0.50, 0.52, 1.34), Vector3(0.0, 1.02, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.28, 0.62, 0.34), Vector3(0.0, 1.36, 0.54), Vector3(26.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.22, 0.24, 0.50), Vector3(0.0, 1.70, 0.82), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.08, 0.54, 0.16), Vector3(0.0, 1.50, 0.44), Vector3(26.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.10, 0.50, 0.12), Vector3(0.0, 0.92, -0.74), Vector3(-20.0, 0.0, 0.0))
	for side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.prism(root, &"leather", Vector3(0.07, 0.14, 0.06), Vector3(side * 0.075, 1.86, 0.74), Vector3(0.0, 0.0, side * -10.0))
		for end_z: float in [-0.46, 0.46]:
			var leg_pivot: Node3D = CharacterBase.quad_pivot(root, side * 0.17, end_z, 0.78)
			CharacterBase.box_on_pivot(leg_pivot, &"leather", Vector3(0.13, 0.80, 0.15), Vector3(side * 0.17, 0.40, end_z))
			CharacterBase.box_on_pivot(leg_pivot, &"hair_dark", Vector3(0.17, 0.10, 0.19), Vector3(side * 0.17, 0.05, end_z + 0.02))
	# Blue saddle trim and dark green saddle pad.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.58, 0.06, 0.56), Vector3(0.0, 1.28, -0.04))
	PlaceholderPalette.box(root, &"forest_dark", Vector3(0.52, 0.07, 0.50), Vector3(0.0, 1.32, -0.04))
	# Rider: forest-green tunic, long dark cloak, green hood and blue scarf.
	for side: float in CharacterBase.MIRROR_SIDES:
		var rider_pivot: Node3D = CharacterBase.rider_pivot(root, side * 0.33, 1.30)
		CharacterBase.box_on_pivot(rider_pivot, &"forest_dark", Vector3(0.13, 0.48, 0.20), Vector3(side * 0.33, 1.08, 0.0))
		CharacterBase.box_on_pivot(rider_pivot, &"leather_dark", Vector3(0.15, 0.14, 0.24), Vector3(side * 0.34, 0.80, 0.04))
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.48, 0.52, 0.30), Vector3(0.0, 1.68, -0.04))
	PlaceholderPalette.box(root, &"forest_dark", Vector3(0.50, 0.86, 0.08), Vector3(0.0, 1.66, -0.26), Vector3(14.0, 0.0, 0.0))
	CharacterBase.add_arm(root, "ArmLeft", -1.0, Vector3(-48.0, 0.0, -16.0), &"forest_green", &"leather_light", 0.50, 0.13, 0.34, 1.86)
	CharacterBase.add_arm(root, "ArmRight", 1.0, Vector3(-40.0, 0.0, 18.0), &"forest_green", &"leather_light", 0.50, 0.13, 0.34, 1.86)
	CharacterBase.add_head(root, 2.12)
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.42, 0.26, 0.32), Vector3(0.0, 2.27, -0.08))
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.08, 0.30, 0.32), Vector3(-0.21, 2.16, -0.06))
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.08, 0.30, 0.32), Vector3(0.21, 2.16, -0.06))
	PlaceholderPalette.prism(root, &"forest_dark", Vector3(0.24, 0.20, 0.24), Vector3(0.0, 2.46, -0.14), Vector3(-20.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.45, 0.09, 0.42), Vector3(0.0, 2.02, -0.04))
	PlaceholderPalette.box(root, &"gold", Vector3(0.10, 0.10, 0.05), Vector3(0.0, 2.02, 0.18))
	# Short hunting spear angled forward, with blue pennant.
	var spear := PlaceholderPalette.group(root, "ScoutSpear", Vector3(0.62, 1.30, 0.30), Vector3(38.0, 0.0, -6.0))
	PlaceholderPalette.cylinder(spear, &"wood_light", 0.03, 0.035, 1.76, Vector3(0.0, 0.48, 0.0), Vector3.ZERO, 5)
	PlaceholderPalette.prism(spear, &"steel_light", Vector3(0.12, 0.28, 0.05), Vector3(0.0, 1.50, 0.0))
	PlaceholderPalette.box(spear, &"team_blue", Vector3(0.26, 0.12, 0.03), Vector3(0.13, 1.32, 0.0))
	PlaceholderPalette.box(spear, &"gold", Vector3(0.05, 0.07, 0.05), Vector3(0.0, 1.36, 0.0))
	# Beauty pass: horse tack (bridle, reins, saddle bags, bedroll) and rider hood.
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.30, 0.08, 0.36), Vector3(0.0, 1.79, 0.76), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.10, 0.42, 0.10), Vector3(0.18, 1.52, 0.62), Vector3(22.0, 0.0, -8.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.20, 0.30, 0.34), Vector3(-0.36, 1.18, -0.24))
	PlaceholderPalette.box(root, &"leather", Vector3(0.20, 0.30, 0.34), Vector3(0.36, 1.18, -0.24))
	PlaceholderPalette.box(root, &"gold", Vector3(0.22, 0.06, 0.36), Vector3(-0.36, 1.34, -0.24))
	PlaceholderPalette.box(root, &"gold", Vector3(0.22, 0.06, 0.36), Vector3(0.36, 1.34, -0.24))
	PlaceholderPalette.sphere(root, &"leather_light", 0.14, 0.20, Vector3(-0.20, 1.95, 0.90))
	PlaceholderPalette.sphere(root, &"leather_light", 0.14, 0.20, Vector3(0.20, 1.95, 0.90))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.07, 0.07, 0.07), Vector3(-0.13, 1.82, 1.00))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.07, 0.07, 0.07), Vector3(0.13, 1.82, 1.00))
	return root



## Heavy cavalry: taller barded warhorse, armored rider and a very long lance.
static func build_lancer() -> Node3D:
	var root := CharacterBase.new_root("LancerUnitModel")
	# Tall warhorse (faces +Z) with steel-plated head and team-blue barding.
	PlaceholderPalette.box(root, &"leather", Vector3(0.72, 0.74, 1.66), Vector3(0.0, 1.30, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.42, 0.86, 0.48), Vector3(0.0, 1.76, 0.68), Vector3(25.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.32, 0.34, 0.62), Vector3(0.0, 2.20, 1.00), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"steel", Vector3(0.36, 0.14, 0.54), Vector3(0.0, 2.33, 1.00), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.12, 0.74, 0.24), Vector3(0.0, 1.93, 0.56), Vector3(25.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.14, 0.62, 0.16), Vector3(0.0, 1.14, -0.92), Vector3(-18.0, 0.0, 0.0))
	for side: float in CharacterBase.MIRROR_SIDES:
		for end_z: float in [-0.60, 0.60]:
			var leg_pivot: Node3D = CharacterBase.quad_pivot(root, side * 0.24, end_z, 0.92)
			CharacterBase.box_on_pivot(leg_pivot, &"leather", Vector3(0.20, 0.96, 0.22), Vector3(side * 0.24, 0.48, end_z))
			CharacterBase.box_on_pivot(leg_pivot, &"hair_dark", Vector3(0.24, 0.13, 0.26), Vector3(side * 0.24, 0.065, end_z + 0.02))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.07, 0.56, 0.94), Vector3(side * 0.39, 1.28, -0.05))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.70, 0.48, 0.09), Vector3(0.0, 1.28, 0.86))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.78, 0.08, 0.72), Vector3(0.0, 1.70, -0.02))
	# Armored rider (pivoted legs grip the saddle).
	for side: float in CharacterBase.MIRROR_SIDES:
		var rider_pivot: Node3D = CharacterBase.rider_pivot(root, side * 0.46, 1.64)
		CharacterBase.box_on_pivot(rider_pivot, &"cloth_olive", Vector3(0.17, 0.60, 0.25), Vector3(side * 0.46, 1.36, 0.0))
	PlaceholderPalette.box(root, &"steel", Vector3(0.62, 0.62, 0.38), Vector3(0.0, 2.04, -0.02))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.34, 0.78, 0.06), Vector3(0.0, 1.98, 0.18))
	CharacterBase.add_arm(root, "ArmLeft", -1.0, Vector3(-45.0, 0.0, -15.0), &"steel", &"steel_dark", 0.56, 0.17, 0.40, 2.28)
	CharacterBase.add_arm(root, "ArmRight", 1.0, Vector3(-35.0, 0.0, 20.0), &"steel", &"steel_dark", 0.56, 0.17, 0.40, 2.28)
	CharacterBase.add_head(root, 2.56)
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.42, 0.30, 0.42), Vector3(0.0, 2.72, -0.02))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.34, 0.06, 0.05), Vector3(0.0, 2.70, 0.195))
	PlaceholderPalette.prism(root, &"team_blue", Vector3(0.11, 0.28, 0.46), Vector3(0.0, 2.98, -0.04))
	# Long couched lance with steel vamplate and blue pennant.
	var lance := PlaceholderPalette.group(root, "Lance", Vector3(0.68, 1.78, 0.32), Vector3(55.0, 0.0, -5.0))
	PlaceholderPalette.cylinder(lance, &"wood_light", 0.04, 0.05, 3.5, Vector3(0.0, 0.75, 0.0), Vector3.ZERO, 5)
	PlaceholderPalette.cylinder(lance, &"steel_dark", 0.13, 0.13, 0.10, Vector3(0.0, 1.12, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.prism(lance, &"steel_light", Vector3(0.18, 0.48, 0.09), Vector3(0.0, 2.74, 0.0))
	PlaceholderPalette.box(lance, &"team_blue", Vector3(0.36, 0.18, 0.035), Vector3(0.22, 2.28, 0.0))
	PlaceholderPalette.box(lance, &"gold", Vector3(0.40, 0.05, 0.045), Vector3(0.21, 2.17, 0.0))
	PlaceholderPalette.box(lance, &"team_blue_light", Vector3(0.22, 0.11, 0.03), Vector3(0.30, 2.40, 0.0), Vector3(0.0, 0.0, 18.0))
	# Beauty pass: gilded barding, rider cape, plumed helm, reins and horse tack.
	for side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.box(root, &"gold", Vector3(0.075, 0.08, 0.98), Vector3(side * 0.39, 1.58, -0.05))
		PlaceholderPalette.box(root, &"gold", Vector3(0.075, 0.08, 0.98), Vector3(side * 0.39, 1.02, -0.05))
		PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.085, 0.50, 0.14), Vector3(side * 0.42, 1.28, -0.34))
		PlaceholderPalette.box(root, &"gold", Vector3(0.45, 0.07, 0.34), Vector3(side * 0.47, 2.34, -0.02))
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.12, 0.28, 0.40), Vector3(side * 0.32, 2.46, -0.02))
		PlaceholderPalette.prism(root, &"leather", Vector3(0.08, 0.20, 0.07), Vector3(side * 0.16, 2.62, 0.96), Vector3(0.0, 0.0, side * -14.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.74, 0.09, 0.09), Vector3(0.0, 1.10, 0.915))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.26, 0.26, 0.08), Vector3(0.0, 1.28, 0.92), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.72, 1.16, 0.09), Vector3(0.0, 1.86, -0.26), Vector3(10.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.74, 0.08, 0.10), Vector3(0.0, 1.32, -0.36), Vector3(10.0, 0.0, 0.0))
	PlaceholderPalette.prism(root, &"team_blue_light", Vector3(0.10, 0.44, 0.34), Vector3(0.0, 3.05, -0.06))
	PlaceholderPalette.prism(root, &"crimson", Vector3(0.12, 0.32, 0.22), Vector3(0.0, 2.92, -0.26), Vector3(-24.0, 0.0, 0.0))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.07, 0.12, Vector3(0.0, 2.90, 0.20))
	PlaceholderPalette.sphere(root, &"hair_dark", 0.055, 0.09, Vector3(-0.20, 2.30, 1.16))
	PlaceholderPalette.sphere(root, &"hair_dark", 0.055, 0.09, Vector3(0.20, 2.30, 1.16))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.62, 0.06, 0.06), Vector3(0.30, 2.46, 0.52), Vector3(38.0, 0.0, 0.0))
	return root



## Low quadruped war beast: lean body, four clawed legs, bared fangs and harness.
static func build_war_hound() -> Node3D:
	var root := CharacterBase.new_root("WarHoundUnitModel")
	# Barrel, deep chest, rear haunch and bristling hackles.
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.46, 0.46, 1.02), Vector3(0.0, 0.72, -0.04))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.52, 0.54, 0.50), Vector3(0.0, 0.78, 0.34))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.44, 0.42, 0.40), Vector3(0.0, 0.70, -0.42))
	PlaceholderPalette.prism(root, &"hair_brown", Vector3(0.14, 0.22, 0.46), Vector3(0.0, 1.00, -0.14))
	# Neck, head, muzzle, nose, ears, glowing eyes and downward fangs.
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.34, 0.36, 0.40), Vector3(0.0, 0.94, 0.46), Vector3(28.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.34, 0.32, 0.38), Vector3(0.0, 1.10, 0.70))
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.22, 0.20, 0.28), Vector3(0.0, 1.04, 0.96))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.10, 0.09, 0.06), Vector3(0.0, 1.08, 1.10))
	for side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.prism(root, &"hair_dark", Vector3(0.09, 0.18, 0.07), Vector3(side * 0.12, 1.30, 0.60), Vector3(0.0, 0.0, side * -14.0))
		PlaceholderPalette.box(root, &"flame_orange", Vector3(0.05, 0.035, 0.05), Vector3(side * 0.12, 1.16, 0.87))
		PlaceholderPalette.prism(root, &"cloth_white", Vector3(0.045, 0.12, 0.04), Vector3(side * 0.07, 0.91, 1.03), Vector3(180.0, 0.0, 0.0))
	# Team-blue spiked collar, gold tag and back harness.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.42, 0.15, 0.15), Vector3(0.0, 0.87, 0.48), Vector3(28.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.13, 0.10, 0.06), Vector3(0.0, 0.83, 0.59))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.50, 0.08, 0.16), Vector3(0.0, 0.965, 0.10))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.55, 0.09, 0.14), Vector3(0.0, 0.64, 0.10))
	PlaceholderPalette.box(root, &"gold", Vector3(0.16, 0.16, 0.06), Vector3(0.0, 0.95, -0.20), Vector3(-24.0, 0.0, 0.0))
	# Four legs: upper, lower and clawed paw on the ground (y = 0).
	for side: float in CharacterBase.MIRROR_SIDES:
		for end_z: float in [-0.46, 0.36]:
			var leg_pivot: Node3D = CharacterBase.quad_pivot(root, side * 0.20, end_z, 0.56)
			CharacterBase.box_on_pivot(leg_pivot, &"hair_dark", Vector3(0.15, 0.44, 0.20), Vector3(side * 0.20, 0.46, end_z))
			CharacterBase.box_on_pivot(leg_pivot, &"hair_brown", Vector3(0.12, 0.30, 0.14), Vector3(side * 0.20, 0.20, end_z))
			CharacterBase.box_on_pivot(leg_pivot, &"leather_dark", Vector3(0.16, 0.10, 0.25), Vector3(side * 0.20, 0.05, end_z + 0.04))
	# Raised whip tail with lighter tip.
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.11, 0.13, 0.52), Vector3(0.0, 0.88, -0.74), Vector3(32.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.09, 0.11, 0.22), Vector3(0.0, 1.05, -1.01), Vector3(32.0, 0.0, 0.0))
	# Beauty pass: spiked collar, plate back armor with gold studs, shaggy ruff and claws.
	for spike_x: float in [-0.13, 0.0, 0.13]:
		PlaceholderPalette.prism(root, &"steel_light", Vector3(0.09, 0.20, 0.09), Vector3(spike_x, 1.10, 0.52), Vector3(28.0, 0.0, 0.0))
	PlaceholderPalette.prism(root, &"steel_light", Vector3(0.10, 0.22, 0.10), Vector3(0.0, 0.80, 0.66), Vector3(90.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.44, 0.08, 0.72), Vector3(0.0, 0.975, -0.04))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.32, 0.06, 0.50), Vector3(0.0, 1.02, -0.04))
	for stud_z: float in [-0.36, -0.12, 0.12, 0.36]:
		PlaceholderPalette.sphere(root, &"gold_bright", 0.045, 0.08, Vector3(0.0, 1.05, stud_z))
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.50, 0.05, 0.10), Vector3(0.0, 0.94, stud_z - 0.04))
	# Shaggy fur ruff around the neck, brow ridge and dark muzzle bridge.
	for ruff_side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.sphere(root, &"fur", 0.17, 0.32, Vector3(ruff_side * 0.20, 0.92, 0.30), Vector3.ZERO, 6, 3)
		PlaceholderPalette.box(root, &"fur_dark", Vector3(0.10, 0.06, 0.30), Vector3(ruff_side * 0.13, 1.24, 0.72), Vector3(0.0, 0.0, ruff_side * 14.0))
		# Front leg greaves and bone-white claw tips (follow each leg pivot).
		for end_z: float in [-0.46, 0.36]:
			var leg_pivot: Node3D = CharacterBase.quad_pivot_node(root, ruff_side * 0.20, end_z)
			if leg_pivot == null:
				continue
			CharacterBase.box_on_pivot(leg_pivot, &"leather_dark", Vector3(0.17, 0.16, 0.21), Vector3(ruff_side * 0.20, 0.30, end_z))
			for claw_x: float in [-0.05, 0.0, 0.05]:
				var claw_pos: Vector3 = Vector3(ruff_side * 0.20 + claw_x, 0.035, end_z + 0.18) - leg_pivot.position
				PlaceholderPalette.prism(leg_pivot, &"bone", Vector3(0.035, 0.09, 0.035), claw_pos, Vector3(90.0, 0.0, 0.0))
	PlaceholderPalette.sphere(root, &"fur", 0.20, 0.36, Vector3(0.0, 0.80, 0.42), Vector3.ZERO, 6, 3)
	PlaceholderPalette.prism(root, &"fur", Vector3(0.14, 0.24, 0.40), Vector3(0.0, 1.06, -0.36))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.06, 0.11, Vector3(0.0, 0.72, 0.50))
	return root
