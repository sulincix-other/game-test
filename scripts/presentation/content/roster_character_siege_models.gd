class_name RosterCharacterSiegeModels
extends RefCounted
## Roster-expansion siege models: Trebuchet and Battering Ram.
## Primitive-only Node3D / MeshInstance3D trees with cached PlaceholderPalette
## materials, grounded at y = 0 and front facing +Z.

const CharacterBase = preload("res://scripts/presentation/content/character_model_base.gd")


static func build_trebuchet() -> Node3D:
	var root := CharacterBase.new_root("TrebuchetUnitModel")
	# Timber chassis rails, cross beams and four spoked wheels with iron tyres.
	for side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.20, 0.22, 3.30), Vector3(side * 0.78, 0.50, 0.0))
		for end_z: float in [-1.12, 1.12]:
			var wheel_x: float = side * 0.99
			PlaceholderPalette.cylinder(root, &"wood_dark", 0.50, 0.50, 0.15, Vector3(wheel_x, 0.55, end_z), Vector3(0.0, 0.0, 90.0), 10)
			PlaceholderPalette.torus(root, &"iron_dark", 0.46, 0.55, Vector3(wheel_x, 0.55, end_z), Vector3(0.0, 0.0, 90.0), 10, 4)
			PlaceholderPalette.cylinder(root, &"log_end", 0.16, 0.16, 0.22, Vector3(wheel_x, 0.55, end_z), Vector3(0.0, 0.0, 90.0), 7)
			PlaceholderPalette.cylinder(root, &"gold", 0.06, 0.06, 0.26, Vector3(wheel_x, 0.55, end_z), Vector3(0.0, 0.0, 90.0), 6)
			for spoke_i: int in range(4):
				PlaceholderPalette.box(root, &"wood_light", Vector3(0.085, 0.90, 0.09), Vector3(wheel_x, 0.55, end_z), Vector3(45.0 * float(spoke_i), 0.0, 0.0))
	for beam_z: float in [-1.25, 0.0, 1.25]:
		PlaceholderPalette.box(root, &"wood", Vector3(1.96, 0.18, 0.20), Vector3(0.0, 0.50, beam_z))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.14, 0.24, 0.26), Vector3(0.84, 0.50, beam_z))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.14, 0.24, 0.26), Vector3(-0.84, 0.50, beam_z))
	# Twin A-frame supports with iron joint braces, tie beams and diagonal struts.
	for side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.box(root, &"wood", Vector3(0.16, 2.12, 0.16), Vector3(side * 0.62, 1.475, 0.375), Vector3(-27.2, 0.0, 0.0))
		PlaceholderPalette.box(root, &"wood", Vector3(0.16, 2.12, 0.16), Vector3(side * 0.62, 1.475, -0.575), Vector3(27.2, 0.0, 0.0))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.22, 0.22, 0.34), Vector3(side * 0.62, 2.40, -0.10))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.20, 0.14, 0.20), Vector3(side * 0.62, 1.03, 0.375), Vector3(-27.2, 0.0, 0.0))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.20, 0.14, 0.20), Vector3(side * 0.62, 1.03, -0.575), Vector3(27.2, 0.0, 0.0))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 1.30, 0.10), Vector3(side * 0.62, 1.30, 0.72), Vector3(-52.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"wood", Vector3(1.42, 0.12, 0.14), Vector3(0.0, 1.60, 0.28))
	PlaceholderPalette.box(root, &"wood", Vector3(1.42, 0.12, 0.14), Vector3(0.0, 1.60, -0.52))
	PlaceholderPalette.cylinder(root, &"iron_dark", 0.075, 0.075, 1.62, Vector3(0.0, 2.40, -0.10), Vector3(0.0, 0.0, 90.0), 7)
	for side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.cylinder(root, &"bronze", 0.12, 0.12, 0.08, Vector3(side * 0.84, 2.40, -0.10), Vector3(0.0, 0.0, 90.0), 7)
	# Cocked throwing arm with counterweight box, iron bands and a tip ring.
	var arm := PlaceholderPalette.group(root, "ThrowingArm", Vector3(0.0, 2.40, -0.10), Vector3(62.0, 0.0, 0.0))
	PlaceholderPalette.box(arm, &"wood_light", Vector3(0.20, 2.92, 0.20), Vector3(0.0, 0.55, 0.0))
	for band_y: float in [0.45, 1.35, 1.90]:
		PlaceholderPalette.box(arm, &"iron_dark", Vector3(0.24, 0.10, 0.24), Vector3(0.0, band_y, 0.0))
	PlaceholderPalette.torus(arm, &"iron_dark", 0.08, 0.135, Vector3(0.0, 2.02, 0.0), Vector3(90.0, 0.0, 0.0), 8, 4)
	PlaceholderPalette.box(arm, &"wood_dark", Vector3(0.16, 0.50, 0.16), Vector3(0.0, -1.02, 0.0))
	var weight := PlaceholderPalette.group(arm, "Counterweight", Vector3(0.0, -1.48, 0.0))
	PlaceholderPalette.box(weight, &"wood_dark", Vector3(0.68, 0.68, 0.68), Vector3.ZERO)
	PlaceholderPalette.box(weight, &"iron_dark", Vector3(0.72, 0.12, 0.72), Vector3(0.0, 0.20, 0.0))
	PlaceholderPalette.box(weight, &"iron_dark", Vector3(0.72, 0.12, 0.72), Vector3(0.0, -0.20, 0.0))
	PlaceholderPalette.box(weight, &"iron_dark", Vector3(0.12, 0.72, 0.72), Vector3(0.0, 0.0, 0.0))
	PlaceholderPalette.box(weight, &"wood", Vector3(0.74, 0.74, 0.12), Vector3(0.0, 0.0, 0.0))
	for stud_x: float in [-0.37, 0.37]:
		PlaceholderPalette.sphere(weight, &"gold_bright", 0.07, 0.12, Vector3(stud_x, 0.0, 0.0))
	# Sling cords, leather pouch and loaded stone at the arm tip.
	for cord_side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.box(root, &"rope", Vector3(0.032, 1.44, 0.032), Vector3(cord_side * 0.09, 2.44, 1.81), Vector3(-11.5, 0.0, 0.0))
	var pouch := PlaceholderPalette.group(root, "SlingPouch", Vector3(0.0, 1.72, 1.98), Vector3(16.0, 0.0, 0.0))
	PlaceholderPalette.box(pouch, &"leather", Vector3(0.28, 0.10, 0.36), Vector3.ZERO)
	PlaceholderPalette.box(pouch, &"leather_dark", Vector3(0.30, 0.06, 0.08), Vector3(0.0, 0.0, 0.16))
	PlaceholderPalette.sphere(pouch, &"rock", 0.20, 0.36, Vector3(0.0, 0.10, 0.02), Vector3.ZERO, 7, 3)
	PlaceholderPalette.sphere(pouch, &"rock_light", 0.12, 0.22, Vector3(0.05, 0.20, -0.04), Vector3.ZERO, 6, 3)
	# Winch drum with cranks and hauling rope.
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.13, 0.13, 1.40, Vector3(0.0, 0.94, -1.46), Vector3(0.0, 0.0, 90.0), 8)
	PlaceholderPalette.torus(root, &"iron_dark", 0.11, 0.16, Vector3(-0.36, 0.94, -1.46), Vector3(0.0, 0.0, 90.0), 8, 4)
	PlaceholderPalette.torus(root, &"iron_dark", 0.11, 0.16, Vector3(0.36, 0.94, -1.46), Vector3(0.0, 0.0, 90.0), 8, 4)
	for side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.07, 0.40, 0.07), Vector3(side * 0.78, 1.06, -1.46))
		PlaceholderPalette.cylinder(root, &"gold", 0.05, 0.05, 0.20, Vector3(side * 0.78, 1.28, -1.46), Vector3(0.0, 0.0, 90.0), 6)
	PlaceholderPalette.box(root, &"rope", Vector3(0.04, 1.50, 0.04), Vector3(0.50, 1.62, -1.02), Vector3(37.0, 0.0, 0.0))
	# Stone ammunition pile.
	PlaceholderPalette.sphere(root, &"rock", 0.22, 0.42, Vector3(-1.20, 0.21, 0.78), Vector3.ZERO, 7, 3)
	PlaceholderPalette.sphere(root, &"rock_light", 0.20, 0.38, Vector3(-1.50, 0.19, 0.42), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"rock_dark", 0.18, 0.34, Vector3(-0.98, 0.17, 0.50), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"rock", 0.19, 0.36, Vector3(-1.22, 0.58, 0.66), Vector3.ZERO, 6, 3)
	# Blue pennant on the right A-frame peak.
	var flag := PlaceholderPalette.group(root, "TrebuchetBanner", Vector3(0.62, 2.40, -0.10))
	PlaceholderPalette.cylinder(flag, &"wood_dark", 0.035, 0.045, 0.95, Vector3(0.0, 0.475, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(flag, &"gold_bright", 0.075, 0.14, Vector3(0.0, 1.00, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(flag, &"team_blue", Vector3(0.52, 0.38, 0.04), Vector3(0.28, 0.72, 0.0))
	PlaceholderPalette.box(flag, &"gold", Vector3(0.54, 0.06, 0.05), Vector3(0.28, 0.91, 0.0))
	PlaceholderPalette.box(flag, &"team_blue_light", Vector3(0.26, 0.12, 0.045), Vector3(0.20, 0.74, 0.005))
	PlaceholderPalette.prism(flag, &"team_blue_dark", Vector3(0.52, 0.20, 0.04), Vector3(0.28, 0.43, 0.0), Vector3(0.0, 0.0, 180.0))
	return root


static func build_battering_ram() -> Node3D:
	var root := CharacterBase.new_root("BatteringRamUnitModel")
	# Heavy timber chassis, iron-banded frame beams and four solid spoked wheels.
	for side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.22, 0.26, 3.30), Vector3(side * 0.72, 0.60, 0.0))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.26, 0.12, 0.30), Vector3(side * 0.72, 0.60, 1.30))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.26, 0.12, 0.30), Vector3(side * 0.72, 0.60, -1.30))
		for end_z: float in [-1.10, 1.10]:
			PlaceholderPalette.cylinder(root, &"wood_dark", 0.44, 0.44, 0.15, Vector3(side * 0.94, 0.44, end_z), Vector3(0.0, 0.0, 90.0), 10)
			PlaceholderPalette.torus(root, &"iron_dark", 0.40, 0.48, Vector3(side * 0.94, 0.44, end_z), Vector3(0.0, 0.0, 90.0), 10, 4)
			PlaceholderPalette.cylinder(root, &"log_end", 0.15, 0.15, 0.21, Vector3(side * 0.94, 0.44, end_z), Vector3(0.0, 0.0, 90.0), 7)
			PlaceholderPalette.cylinder(root, &"gold", 0.055, 0.055, 0.25, Vector3(side * 0.94, 0.44, end_z), Vector3(0.0, 0.0, 90.0), 6)
			for spoke_i: int in range(3):
				PlaceholderPalette.box(root, &"wood_light", Vector3(0.08, 0.78, 0.085), Vector3(side * 0.94, 0.44, end_z), Vector3(60.0 * float(spoke_i), 0.0, 0.0))
	for beam_z: float in [-1.22, 0.0, 1.22]:
		PlaceholderPalette.box(root, &"wood", Vector3(1.66, 0.18, 0.20), Vector3(0.0, 0.60, beam_z))
	# Roof posts, sloped plank roof, ridge beam and eave rails.
	for side: float in CharacterBase.MIRROR_SIDES:
		for post_z: float in [-0.95, 0.95]:
			PlaceholderPalette.box(root, &"wood", Vector3(0.16, 1.38, 0.16), Vector3(side * 0.60, 1.26, post_z))
			PlaceholderPalette.box(root, &"iron_dark", Vector3(0.20, 0.10, 0.20), Vector3(side * 0.60, 1.90, post_z))
		PlaceholderPalette.box(root, &"plank", Vector3(1.06, 0.10, 3.20), Vector3(side * 0.45, 2.03, 0.0), Vector3(0.0, 0.0, -side * 34.0))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 0.12, 3.26), Vector3(side * 0.88, 1.72, 0.0))
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.08, 0.07, 3.22), Vector3(side * 0.50, 1.99, 0.0), Vector3(0.0, 0.0, -side * 34.0))
		# Hides and stitched patches draped over the planks.
		PlaceholderPalette.box(root, &"fur", Vector3(0.62, 0.06, 0.72), Vector3(side * 0.47, 2.15, 0.42), Vector3(0.0, 0.0, -side * 34.0))
		PlaceholderPalette.box(root, &"fur_dark", Vector3(0.58, 0.06, 0.66), Vector3(side * 0.44, 2.11, -0.66), Vector3(0.0, 0.0, -side * 34.0))
		PlaceholderPalette.box(root, &"rope", Vector3(0.03, 0.05, 3.1), Vector3(side * 0.66, 1.88, 0.0), Vector3(0.0, 0.0, -side * 34.0))
		PlaceholderPalette.box(root, &"rope", Vector3(0.03, 0.05, 3.1), Vector3(side * 0.26, 2.21, 0.0), Vector3(0.0, 0.0, -side * 34.0))
		# Round team shields hung along the eave.
		for shield_z: float in [-0.55, 0.55]:
			PlaceholderPalette.cylinder(root, &"team_blue", 0.24, 0.24, 0.07, Vector3(side * 0.94, 1.50, shield_z), Vector3(0.0, 0.0, 90.0), 9)
			PlaceholderPalette.torus(root, &"steel_dark", 0.20, 0.25, Vector3(side * 0.97, 1.50, shield_z), Vector3(0.0, 0.0, 90.0), 9, 4)
			PlaceholderPalette.sphere(root, &"gold_bright", 0.075, 0.13, Vector3(side * 0.99, 1.50, shield_z), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.18, 0.11, 3.26), Vector3(0.0, 2.37, 0.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.22, 0.08, 0.26), Vector3(0.0, 2.38, 1.56))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.22, 0.08, 0.26), Vector3(0.0, 2.38, -1.56))
	# Suspended ram log with iron bands, rope hangers and an iron ram-head prow.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.30, 0.10, 0.14), Vector3(0.0, 1.96, 0.10))
	PlaceholderPalette.cylinder(root, &"wood", 0.17, 0.19, 2.55, Vector3(0.0, 1.05, 0.30), Vector3(90.0, 0.0, 0.0), 8)
	for band_z: float in [-0.48, 0.18, 0.84]:
		PlaceholderPalette.torus(root, &"iron_dark", 0.165, 0.225, Vector3(0.0, 1.05, band_z), Vector3(90.0, 0.0, 0.0), 9, 4)
	for hang_z: float in [-0.55, 0.75]:
		for hang_x: float in [-0.15, 0.15]:
			PlaceholderPalette.cylinder(root, &"rope", 0.03, 0.03, 0.72, Vector3(hang_x, 1.62, hang_z), Vector3(0.0, 0.0, 0.0), 5)
			PlaceholderPalette.torus(root, &"iron_dark", 0.035, 0.07, Vector3(hang_x, 1.27, hang_z), Vector3(90.0, 0.0, 0.0), 7, 4)
	PlaceholderPalette.cylinder(root, &"iron_dark", 0.25, 0.18, 0.34, Vector3(0.0, 1.05, 1.74), Vector3(90.0, 0.0, 0.0), 8)
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.38, 0.40, 0.12), Vector3(0.0, 1.05, 1.94))
	PlaceholderPalette.prism(root, &"steel", Vector3(0.32, 0.26, 0.12), Vector3(0.0, 1.05, 2.05), Vector3(90.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.42, 0.07, 0.10), Vector3(0.0, 1.05, 1.88))
	PlaceholderPalette.box(root, &"gold", Vector3(0.07, 0.42, 0.10), Vector3(0.0, 1.05, 1.88))
	for horn_side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.torus(root, &"bronze", 0.055, 0.115, Vector3(horn_side * 0.24, 1.28, 1.82), Vector3(0.0, 0.0, 90.0), 8, 4)
		PlaceholderPalette.sphere(root, &"flame_orange", 0.035, 0.06, Vector3(horn_side * 0.14, 1.16, 1.91))
	# Blue banner on the rear roof corner.
	var flag := PlaceholderPalette.group(root, "RamBanner", Vector3(0.52, 2.26, -1.42))
	PlaceholderPalette.cylinder(flag, &"wood_dark", 0.035, 0.045, 0.90, Vector3(0.0, 0.45, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(flag, &"gold_bright", 0.065, 0.12, Vector3(0.0, 0.93, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(flag, &"team_blue", Vector3(0.46, 0.32, 0.04), Vector3(0.25, 0.68, 0.0))
	PlaceholderPalette.box(flag, &"gold", Vector3(0.48, 0.055, 0.05), Vector3(0.25, 0.85, 0.0))
	PlaceholderPalette.box(flag, &"team_blue_light", Vector3(0.20, 0.10, 0.045), Vector3(0.18, 0.70, 0.005))
	PlaceholderPalette.prism(flag, &"team_blue_dark", Vector3(0.46, 0.18, 0.04), Vector3(0.25, 0.43, 0.0), Vector3(0.0, 0.0, 180.0))
	return root
