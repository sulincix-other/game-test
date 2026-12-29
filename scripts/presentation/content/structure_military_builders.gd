class_name StructureMilitaryBuilders
extends RefCounted
## Legacy military building fallback models: barracks, archery range, stable
## and watchtower. Primitive-only, grounded at y = 0, front facing +Z.

const PropKit := preload("res://scripts/presentation/content/structure_prop_kit.gd")

const BARRACKS_DOOR_STRAP_YS: Array[float] = [1.62, 0.80]


static func build_barracks() -> Node3D:
	var root := PropKit.new_root("BarracksBuildingModel")
	# Stone plinth, steps and timber-framed hall.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(5.4, 0.30, 5.6), Vector3(0.0, 0.15, 0.0))
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.9, 0.18, 0.7), Vector3(0.0, 0.09, 3.0))
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.5, 0.18, 0.5), Vector3(0.0, 0.27, 2.85))
	PlaceholderPalette.box(root, &"plank", Vector3(4.4, 2.1, 4.4), Vector3(0.0, 1.35, 0.0))
	for x: float in [-2.08, 2.08]:
		for z: float in [-2.08, 2.08]:
			PlaceholderPalette.box(root, &"wood_dark", Vector3(0.26, 2.2, 0.26), Vector3(x, 1.40, z))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(4.55, 0.20, 0.24), Vector3(0.0, 2.36, 2.12))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.24, 0.20, 4.55), Vector3(2.15, 2.36, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.24, 0.20, 4.55), Vector3(-2.15, 2.36, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.10, 1.55, 0.10), Vector3(0.0, 1.10, 2.23))
	PlaceholderPalette.box(root, &"gold", Vector3(1.20, 0.12, 0.12), Vector3(0.0, 1.93, 2.24))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.50, 0.50, 0.08), Vector3(-1.42, 1.55, 2.22))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.50, 0.50, 0.08), Vector3(1.42, 1.55, 2.22))
	# Steep slate roof with ridge beam and blue/gold gable emblem.
	PlaceholderPalette.prism(root, &"roof_slate", Vector3(5.3, 1.85, 5.3), Vector3(0.0, 3.32, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.22, 0.18, 5.42), Vector3(0.0, 4.25, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.56, 0.56, 0.08), Vector3(0.0, 3.28, 2.66), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.24, 0.24, 0.09), Vector3(0.0, 3.28, 2.67), Vector3(0.0, 0.0, 45.0))
	# Raised blue banner and supply barrels out front.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.95, 0.28, 0.65), Vector3(2.25, 0.14, 2.75))
	PropKit.add_banner(root, Vector3(2.25, 0.28, 2.75), 3.3, Vector2(0.80, 0.52), 0.0)
	PropKit.add_barrel(root, Vector3(-2.15, 0.0, 2.50), 0.29, 0.62)
	PropKit.add_barrel(root, Vector3(-1.55, 0.0, 2.90), 0.25, 0.54)
	# Beauty pass: timber studs and braces, lit flanking windows, door hardware, shingle bands.
	for stud_x: float in [-1.78, -0.64, 0.64, 1.78]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.14, 2.10, 0.10), Vector3(stud_x, 1.35, 2.23))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(4.5, 0.14, 0.11), Vector3(0.0, 1.62, 2.23))
	for side: float in PropKit.SIDES:
		PlaceholderPalette.box(root, &"window_glow", Vector3(0.36, 0.34, 0.05), Vector3(side * 1.42, 1.55, 2.26))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.42, 0.06, 0.075), Vector3(side * 1.42, 1.55, 2.275))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.06, 0.38, 0.075), Vector3(side * 1.42, 1.55, 2.275))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.58, 0.08, 0.10), Vector3(side * 1.42, 1.32, 2.27))
		for strap_y: float in BARRACKS_DOOR_STRAP_YS:
			PlaceholderPalette.box(root, &"iron_dark", Vector3(0.34, 0.07, 0.06), Vector3(side * 0.34, strap_y, 2.30))
	# Slate shingle courses on the front roof slope, gold ridge finials and stepped gable trim.
	for course_y: float in [2.98, 3.46, 3.92]:
		var course_z: float = (4.25 - course_y) * 1.432
		PlaceholderPalette.box(root, &"stone_dark", Vector3(5.10, 0.085, 0.22), Vector3(0.0, course_y, course_z + 0.02), Vector3(35.0, 0.0, 0.0))
	for ridge_end: float in [-2.72, 2.72]:
		PlaceholderPalette.sphere(root, &"gold", 0.13, 0.24, Vector3(0.0, 4.28, ridge_end), Vector3.ZERO, 6, 3)
	# Weapon rack along the right wall: spear, sword, axe and a spare shield.
	var rack := PlaceholderPalette.group(root, "WeaponRack", Vector3(2.42, 0.30, 0.55), Vector3(0.0, 90.0, 0.0))
	PlaceholderPalette.box(rack, &"wood_dark", Vector3(0.10, 1.20, 0.10), Vector3(-0.62, 0.60, 0.0))
	PlaceholderPalette.box(rack, &"wood_dark", Vector3(0.10, 1.20, 0.10), Vector3(0.62, 0.60, 0.0))
	PlaceholderPalette.box(rack, &"wood", Vector3(1.38, 0.10, 0.12), Vector3(0.0, 0.94, 0.0))
	PlaceholderPalette.box(rack, &"wood", Vector3(1.38, 0.10, 0.12), Vector3(0.0, 0.36, 0.0))
	for spear_x: float in [-0.42, -0.10]:
		PlaceholderPalette.cylinder(rack, &"wood_light", 0.03, 0.035, 1.52, Vector3(spear_x, 0.82, 0.04), Vector3.ZERO, 5)
		PlaceholderPalette.prism(rack, &"steel_light", Vector3(0.10, 0.26, 0.05), Vector3(spear_x, 1.68, 0.04))
	PlaceholderPalette.box(rack, &"steel_light", Vector3(0.09, 0.76, 0.045), Vector3(0.22, 0.86, 0.05))
	PlaceholderPalette.box(rack, &"gold", Vector3(0.28, 0.07, 0.07), Vector3(0.22, 1.22, 0.05))
	PlaceholderPalette.cylinder(rack, &"team_blue", 0.24, 0.24, 0.06, Vector3(0.46, 0.74, 0.06), Vector3(90.0, 0.0, 0.0), 9)
	PlaceholderPalette.torus(rack, &"gold", 0.19, 0.27, Vector3(0.46, 0.74, 0.09), Vector3(90.0, 0.0, 0.0), 9, 4)
	# Padded training dummy beside the steps.
	var dummy := PlaceholderPalette.group(root, "TrainingDummy", Vector3(-2.55, 0.0, 3.10), Vector3(0.0, 18.0, 0.0))
	PlaceholderPalette.cylinder(dummy, &"wood_dark", 0.09, 0.11, 1.62, Vector3(0.0, 0.81, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.box(dummy, &"wood_dark", Vector3(1.02, 0.10, 0.10), Vector3(0.0, 1.26, 0.0))
	PlaceholderPalette.cylinder(dummy, &"canvas_dark", 0.24, 0.27, 0.72, Vector3(0.0, 1.04, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.sphere(dummy, &"canvas", 0.17, 0.32, Vector3(0.0, 1.58, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.torus(dummy, &"target_red", 0.22, 0.285, Vector3(0.0, 1.04, 0.0), Vector3.ZERO, 8, 4)
	PlaceholderPalette.torus(dummy, &"target_red", 0.12, 0.17, Vector3(0.0, 1.58, 0.0), Vector3.ZERO, 8, 4)
	return root


static func build_archery_range() -> Node3D:
	var root := PropKit.new_root("ArcheryRangeBuildingModel")
	# Open-front shelter with a red gabled roof.
	for x: float in [-1.85, 1.85]:
		for z: float in [-2.25, 0.05]:
			PlaceholderPalette.box(root, &"wood", Vector3(0.18, 2.3, 0.18), Vector3(x, 1.15, z))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(4.0, 0.16, 0.18), Vector3(0.0, 2.36, 0.05))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(4.0, 0.16, 0.18), Vector3(0.0, 2.36, -2.25))
	PlaceholderPalette.box(root, &"plank", Vector3(3.6, 1.8, 0.12), Vector3(0.0, 1.25, -2.28))
	PlaceholderPalette.prism(root, &"roof_red", Vector3(4.7, 1.05, 3.05), Vector3(0.0, 2.97, -1.10))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.16, 0.14, 3.12), Vector3(0.0, 3.50, -1.10))
	# Rack wall with two hung bows and a supply table.
	PlaceholderPalette.cylinder(root, &"wood_light", 0.05, 0.05, 1.5, Vector3(-0.9, 1.45, -2.16), Vector3.ZERO, 5)
	PlaceholderPalette.cylinder(root, &"wood_light", 0.05, 0.05, 1.5, Vector3(0.9, 1.45, -2.16), Vector3.ZERO, 5)
	PlaceholderPalette.box(root, &"wood", Vector3(2.0, 0.12, 0.65), Vector3(0.0, 0.92, -0.55))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.12, 0.9, 0.12), Vector3(-0.8, 0.45, -0.55))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.12, 0.9, 0.12), Vector3(0.8, 0.45, -0.55))
	# Two standing targets out in the lane.
	PropKit.add_target(root, Vector3(-1.25, 0.0, 1.65), 10.0)
	PropKit.add_target(root, Vector3(1.35, 0.0, 1.35), -12.0)
	# Straw bale, arrow crate and a small blue pennant.
	PlaceholderPalette.box(root, &"hay", Vector3(0.85, 0.45, 0.55), Vector3(-1.95, 0.225, 1.80), Vector3(0.0, 20.0, 0.0))
	PropKit.add_crate(root, Vector3(2.25, 0.0, 2.0), 0.55, -18.0)
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.045, 0.045, 1.15, Vector3(1.85, 2.90, 0.05), Vector3.ZERO, 5)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.56, 0.34, 0.045), Vector3(2.15, 3.28, 0.05))
	# Beauty pass: thatched roof courses, painted eave board, bow rack and arrow bundles.
	for eave_side: float in PropKit.SIDES:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.16, 2.30, 0.16), Vector3(eave_side * 1.98, 1.15, -0.72))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.12, 0.86, 0.12), Vector3(eave_side * 1.62, 2.02, -0.72), Vector3(0.0, 0.0, eave_side * 32.0))
	for strap_x: float in [-1.42, 0.0, 1.42]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.14, 0.92, 0.08), Vector3(strap_x, 3.06, 0.46), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(4.78, 0.10, 0.12), Vector3(0.0, 2.42, 0.42))
	PlaceholderPalette.box(root, &"gold", Vector3(4.78, 0.10, 0.12), Vector3(0.0, 2.42, -2.62))
	# Hanging bows and quivers on the back rack wall.
	for rack_x: float in [-1.25, 1.25]:
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.07, 0.92, 0.07), Vector3(rack_x - 0.16, 1.62, -2.16), Vector3(0.0, 0.0, 14.0))
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.07, 0.78, 0.07), Vector3(rack_x - 0.02, 1.44, -2.16), Vector3(0.0, 0.0, -20.0))
		PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.025, 1.50, 0.025), Vector3(rack_x - 0.10, 1.60, -2.14))
		PlaceholderPalette.box(root, &"gold", Vector3(0.11, 0.08, 0.10), Vector3(rack_x - 0.10, 1.98, -2.16))
		PlaceholderPalette.box(root, &"leather", Vector3(0.20, 0.55, 0.18), Vector3(rack_x + 0.34, 1.30, -2.14), Vector3(0.0, 0.0, 12.0))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.18, 0.14, 0.17), Vector3(rack_x + 0.30, 1.60, -2.14), Vector3(0.0, 0.0, 12.0))
	# Arrow bundles, straw bales and a small barrel by the targets.
	for arrow_i: int in range(4):
		var arrow_i_f: float = float(arrow_i)
		var arrow_x: float = 1.86 + 0.07 * arrow_i_f
		var arrow_z: float = 2.34 + 0.05 * arrow_i_f
		PlaceholderPalette.cylinder(root, &"wood_light", 0.022, 0.022, 0.78, Vector3(arrow_x, 0.34, arrow_z), Vector3(0.0, 0.0, 8.0), 5)
		PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.09, 0.12, 0.03), Vector3(arrow_x + 0.06, 0.70, arrow_z), Vector3(0.0, 0.0, 8.0))
	PlaceholderPalette.cylinder(root, &"leather_dark", 0.13, 0.13, 0.30, Vector3(2.02, 0.15, 2.42), Vector3.ZERO, 7)
	PlaceholderPalette.box(root, &"hay", Vector3(0.86, 0.42, 0.54), Vector3(0.78, 0.21, 2.42), Vector3(0.0, -14.0, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.06, 0.45, 0.57), Vector3(0.70, 0.21, 2.42), Vector3(0.0, -14.0, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.06, 0.45, 0.57), Vector3(0.88, 0.21, 2.42), Vector3(0.0, -14.0, 0.0))
	PropKit.add_sack(root, Vector3(-2.62, 0.0, 0.72), 0.24)
	# Warm hanging lantern on the front post.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.34, 0.07, 0.07), Vector3(2.02, 2.22, 0.05))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.15, 0.20, 0.15), Vector3(2.16, 2.08, 0.05))
	PlaceholderPalette.box(root, &"window_glow", Vector3(0.10, 0.14, 0.16), Vector3(2.16, 2.08, 0.05))
	return root


static func build_stable() -> Node3D:
	var root := PropKit.new_root("StableBuildingModel")
	# Stone footing and roofed timber stall.
	PlaceholderPalette.box(root, &"stone", Vector3(4.6, 0.26, 2.8), Vector3(0.0, 0.13, -0.85))
	for x: float in [-2.05, 2.05]:
		for z: float in [-2.0, 0.25]:
			PlaceholderPalette.box(root, &"wood", Vector3(0.20, 2.2, 0.20), Vector3(x, 1.30, z))
	PlaceholderPalette.box(root, &"plank", Vector3(4.0, 1.8, 0.14), Vector3(0.0, 1.16, -2.02))
	PlaceholderPalette.box(root, &"plank", Vector3(0.14, 1.8, 2.2), Vector3(-2.06, 1.16, -0.88))
	PlaceholderPalette.box(root, &"plank", Vector3(0.14, 1.8, 2.2), Vector3(2.06, 1.16, -0.88))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.14, 1.6, 2.1), Vector3(-0.75, 1.05, -0.88))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.14, 1.6, 2.1), Vector3(0.75, 1.05, -0.88))
	PlaceholderPalette.box(root, &"hay", Vector3(1.2, 0.5, 0.5), Vector3(0.0, 0.52, 0.15))
	PlaceholderPalette.prism(root, &"roof_green", Vector3(4.9, 1.25, 3.4), Vector3(0.0, 3.00, -0.85))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.18, 0.15, 3.5), Vector3(0.0, 3.62, -0.85))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.40, 0.40, 0.08), Vector3(0.0, 3.05, 0.88), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.17, 0.17, 0.09), Vector3(0.0, 3.05, 0.89), Vector3(0.0, 0.0, 45.0))
	# Paddock fence with an open center gate and a feed trough.
	for x: float in [-2.40, -0.90, 0.90, 2.40]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.13, 0.82, 0.13), Vector3(x, 0.41, 1.85))
	for side: float in PropKit.SIDES:
		PlaceholderPalette.box(root, &"wood_light", Vector3(1.55, 0.10, 0.08), Vector3(side * 1.65, 0.58, 1.85))
		PlaceholderPalette.box(root, &"wood_light", Vector3(1.55, 0.10, 0.08), Vector3(side * 1.65, 0.30, 1.85))
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.08, 0.10, 1.75), Vector3(side * 2.40, 0.58, 1.0))
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.08, 0.10, 1.75), Vector3(side * 2.40, 0.30, 1.0))
	PlaceholderPalette.box(root, &"wood", Vector3(1.1, 0.32, 0.42), Vector3(1.60, 0.16, 1.25))
	PlaceholderPalette.box(root, &"water_blue", Vector3(0.94, 0.05, 0.28), Vector3(1.60, 0.30, 1.25))
	PlaceholderPalette.box(root, &"log_end", Vector3(0.06, 0.35, 0.44), Vector3(1.06, 0.175, 1.25))
	PlaceholderPalette.box(root, &"log_end", Vector3(0.06, 0.35, 0.44), Vector3(2.14, 0.175, 1.25))
	# Beauty pass: a bay horse resting in the right stall, hay and bucket in the left.
	PlaceholderPalette.box(root, &"horse_bay", Vector3(0.62, 0.66, 1.20), Vector3(1.38, 1.02, -0.95))
	PlaceholderPalette.box(root, &"horse_bay", Vector3(0.34, 0.74, 0.40), Vector3(1.34, 1.38, -0.24), Vector3(34.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"horse_bay", Vector3(0.26, 0.28, 0.50), Vector3(1.30, 1.62, 0.12), Vector3(22.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"horse_dark", Vector3(0.20, 0.16, 0.22), Vector3(1.29, 1.53, 0.34), Vector3(22.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.10, 0.58, 0.16), Vector3(1.34, 1.50, -0.34), Vector3(34.0, 0.0, 0.0))
	for ear_side: float in PropKit.SIDES:
		PlaceholderPalette.prism(root, &"horse_bay", Vector3(0.07, 0.15, 0.06), Vector3(1.30 + ear_side * 0.09, 1.82, 0.02), Vector3(-8.0, 0.0, ear_side * -10.0))
		PlaceholderPalette.sphere(root, &"hair_dark", 0.045, 0.07, Vector3(1.30 + ear_side * 0.12, 1.68, 0.22))
	for leg_side: float in PropKit.SIDES:
		var leg_x: float = 1.38 + leg_side * 0.20
		for leg_z: float in [-1.36, -0.58]:
			PlaceholderPalette.box(root, &"horse_dark", Vector3(0.15, 0.74, 0.17), Vector3(leg_x, 0.37, leg_z))
			PlaceholderPalette.box(root, &"steel_dark", Vector3(0.18, 0.10, 0.20), Vector3(leg_x, 0.05, leg_z + 0.02))
	PlaceholderPalette.box(root, &"leather", Vector3(0.66, 0.08, 0.52), Vector3(1.38, 1.36, -0.92))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.70, 0.05, 0.56), Vector3(1.38, 1.31, -0.92))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.26, 0.34, 0.04), Vector3(1.38, 0.98, -0.33))
	PlaceholderPalette.box(root, &"gold", Vector3(0.28, 0.06, 0.05), Vector3(1.38, 1.18, -0.33))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.10, 0.44, 0.12), Vector3(1.38, 1.02, -1.58), Vector3(-18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"hay", Vector3(0.62, 0.36, 0.70), Vector3(-1.38, 0.20, -1.20))
	PlaceholderPalette.box(root, &"hay", Vector3(0.52, 0.34, 0.58), Vector3(-1.36, 0.54, -1.24), Vector3(0.0, 14.0, 0.0))
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.16, 0.13, 0.32, Vector3(-1.36, 0.16, -0.22), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(root, &"water_blue", 0.13, 0.13, 0.04, Vector3(-1.36, 0.30, -0.22), Vector3.ZERO, 7)
	# Shingle courses, gold eave rods, ridge finials and a horseshoe sign.
	for course_y: float in [2.78, 3.16]:
		var course_z: float = (3.62 - course_y) * 1.285
		PlaceholderPalette.box(root, &"wood_dark", Vector3(4.72, 0.07, 0.24), Vector3(0.0, course_y, course_z + 0.02), Vector3(37.0, 0.0, 0.0))
		PlaceholderPalette.box(root, &"roof_green", Vector3(4.70, 0.06, 0.20), Vector3(0.0, course_y + 0.07, course_z - 0.08), Vector3(37.0, 0.0, 0.0))
	for eave_side: float in PropKit.SIDES:
		PlaceholderPalette.box(root, &"gold", Vector3(0.08, 0.08, 3.44), Vector3(eave_side * 2.46, 2.40, -0.85))
	for ridge_end: float in [-2.62, 0.92]:
		PlaceholderPalette.sphere(root, &"gold_bright", 0.11, 0.20, Vector3(0.0, 3.66, ridge_end), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 0.08, 0.30), Vector3(-2.06, 2.02, 0.30))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.15, 0.22, 0.15), Vector3(-2.16, 1.84, 0.30))
	PlaceholderPalette.box(root, &"window_glow", Vector3(0.16, 0.16, 0.10), Vector3(-2.16, 1.84, 0.30))
	PropKit.add_sack(root, Vector3(2.20, 0.0, 1.48), 0.22)
	PlaceholderPalette.box(root, &"hay", Vector3(0.78, 0.44, 0.52), Vector3(-2.32, 0.22, 1.55), Vector3(0.0, 38.0, 0.0))
	return root


static func build_watchtower(watchtower_scale: float = 0.62) -> Node3D:
	var root := PropKit.new_root("WatchtowerBuildingModel")
	# Stone plinth and tapering stone shaft with light bands.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(3.3, 0.6, 3.3), Vector3(0.0, 0.3, 0.0))
	PlaceholderPalette.box(root, &"stone", Vector3(2.35, 3.2, 2.35), Vector3(0.0, 2.2, 0.0))
	PlaceholderPalette.box(root, &"stone_light", Vector3(2.52, 0.26, 2.52), Vector3(0.0, 2.05, 0.0))
	PlaceholderPalette.box(root, &"stone_light", Vector3(2.52, 0.26, 2.52), Vector3(0.0, 3.62, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.82, 1.35, 0.10), Vector3(0.0, 1.28, 1.18))
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.04, 0.20, 0.16), Vector3(0.0, 2.04, 1.18))
	# Timber gallery on struts.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(3.3, 0.22, 3.3), Vector3(0.0, 3.94, 0.0))
	for x: float in [-1.42, 1.42]:
		for z: float in [-1.42, 1.42]:
			PlaceholderPalette.box(root, &"wood", Vector3(0.16, 0.62, 0.16), Vector3(x, 3.52, z))
	# Lookout cabin with railing and window slit.
	PlaceholderPalette.box(root, &"plank", Vector3(2.2, 1.5, 2.2), Vector3(0.0, 4.80, 0.0))
	for x: float in [-1.08, 1.08]:
		for z: float in [-1.08, 1.08]:
			PlaceholderPalette.box(root, &"wood_dark", Vector3(0.18, 1.5, 0.18), Vector3(x, 4.80, z))
	for z: float in [-1.6, 1.6]:
		PlaceholderPalette.box(root, &"wood_light", Vector3(3.3, 0.11, 0.11), Vector3(0.0, 5.12, z))
	for x: float in [-1.6, 1.6]:
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.11, 0.11, 3.3), Vector3(x, 5.12, 0.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.72, 0.52, 0.06), Vector3(0.0, 4.92, 1.11))
	# Red pitched roof, ridge beam and blue watch flag.
	PlaceholderPalette.prism(root, &"roof_red", Vector3(3.5, 1.15, 3.5), Vector3(0.0, 6.13, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.18, 0.15, 3.6), Vector3(0.0, 6.74, 0.0))
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.04, 0.045, 0.72, Vector3(0.0, 7.10, 0.0), Vector3.ZERO, 5)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.62, 0.36, 0.045), Vector3(0.34, 7.24, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.65, 0.06, 0.055), Vector3(0.34, 7.05, 0.0))
	# Beauty pass: quoin blocks, lit arrow windows, hanging shields, ladder and gallery brazier.
	for quoin_z: float in [-1.02, 0.0, 1.02]:
		for side: float in PropKit.SIDES:
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.30, 0.36, 0.30), Vector3(side * 1.18, 2.95, quoin_z))
			PlaceholderPalette.box(root, &"stone_dark", Vector3(0.30, 0.30, 0.30), Vector3(side * 1.18, 1.35, quoin_z))
	for side: float in PropKit.SIDES:
		PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.16, 0.44, 0.07), Vector3(side * 1.20, 2.62, 0.0))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.20, 0.52, 0.05), Vector3(side * 1.21, 2.62, 0.0))
		PlaceholderPalette.cylinder(root, &"team_blue", 0.30, 0.30, 0.07, Vector3(side * 1.30, 3.10, 0.44), Vector3(0.0, 0.0, 90.0), 9)
		PlaceholderPalette.torus(root, &"gold", 0.24, 0.32, Vector3(side * 1.34, 3.10, 0.44), Vector3(0.0, 0.0, 90.0), 9, 4)
		PlaceholderPalette.cylinder(root, &"gold_bright", 0.08, 0.08, 0.07, Vector3(side * 1.36, 3.10, 0.44), Vector3(0.0, 0.0, 90.0), 6)
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.13, 0.14, 2.30), Vector3(side * 1.28, 4.24, 0.0))
		for rung_y: float in [4.44, 4.64, 4.84]:
			PlaceholderPalette.box(root, &"wood_dark", Vector3(0.11, 0.07, 0.12), Vector3(side * 1.28, rung_y, -1.05))
	PlaceholderPalette.box(root, &"window_glow", Vector3(0.32, 0.44, 0.07), Vector3(0.0, 4.90, 1.12))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.42, 0.08, 0.10), Vector3(0.0, 4.64, 1.13))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.08, 0.50, 0.09), Vector3(0.0, 4.90, 1.13))
	PropKit.add_brazier(root, Vector3(-1.30, 4.10, 1.05), 0.72)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.075, 0.14, Vector3(0.0, 6.86, 0.0))
	# Baseline Watchtower sits below the Guard/Ballista tower upgrade tiers.
	root.scale = Vector3.ONE * watchtower_scale
	return root
