class_name BuildingWave2ModelsB
extends RefCounted
## Wave-2 building visual pass, part B: Grand Armory.
## Primitive-only trees, base on y = 0, front facing +Z.

static func _armory_sword(parent: Node3D, node_name: String, pos: Vector3, rot_z: float, length: float) -> Node3D:
	var blade := PlaceholderPalette.group(parent, node_name, pos, Vector3(0.0, 0.0, rot_z))
	PlaceholderPalette.box(blade, &"steel_light", Vector3(length * 0.15, length * 0.66, 0.06), Vector3(0.0, length * 0.12, 0.0))
	PlaceholderPalette.prism(blade, &"steel_light", Vector3(length * 0.15, length * 0.20, 0.06), Vector3(0.0, length * 0.56, 0.0))
	PlaceholderPalette.box(blade, &"gold", Vector3(length * 0.44, length * 0.085, 0.10), Vector3(0.0, -length * 0.24, 0.0))
	PlaceholderPalette.cylinder(blade, &"leather_dark", length * 0.05, length * 0.056, length * 0.26, Vector3(0.0, -length * 0.40, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(blade, &"gold_bright", length * 0.08, length * 0.15, Vector3(0.0, -length * 0.54, 0.0), Vector3.ZERO, 6, 3)
	return blade


static func _slate_courses(slope: Node3D, span: float, depth: float) -> void:
	for course_i: int in range(2):
		var ox: float = (float(course_i) - 0.5) * span * 0.42
		PlaceholderPalette.box(slope, &"steel_black", Vector3(span * 0.04, 0.065, depth), Vector3(ox, 0.075, 0.0))


static func build_grand_armory() -> Node3D:
	var root := BuildingVisualKit.root("GrandArmoryBuildingModel")
	# Dressed stone plinth, paved apron and front steps.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(3.34, 0.22, 2.66), Vector3(0.0, 0.11, -0.16))
	PlaceholderPalette.box(root, &"stone", Vector3(1.12, 0.15, 0.30), Vector3(0.0, 0.075, 1.24))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.96, 0.12, 0.22), Vector3(0.0, 0.19, 1.14))
	# Main stone hall with dark base course, string course and corner quoins.
	PlaceholderPalette.box(root, &"stone", Vector3(2.84, 2.42, 2.02), Vector3(0.0, 1.53, -0.18))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.92, 0.56, 2.10), Vector3(0.0, 0.50, -0.18))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.94, 0.12, 2.12), Vector3(0.0, 2.70, -0.18))
	for side: float in [-1.0, 1.0]:
		for corner_z: float in [-1.16, 0.80]:
			PlaceholderPalette.box(root, &"stone_dark", Vector3(0.24, 2.40, 0.24), Vector3(side * 1.38, 1.53, corner_z))
		for row_i: int in range(2):
			PlaceholderPalette.box(root, &"stone_dark", Vector3(0.26, 0.12, 0.04), Vector3(side * 1.28, 0.74 + 0.24 * float(row_i), 0.835))
	# Flanking gate towers with corbelled tops, slate pyramid caps and gold finials.
	for side: float in [-1.0, 1.0]:
		var tx: float = side * 1.14
		PlaceholderPalette.box(root, &"stone", Vector3(0.46, 2.92, 0.60), Vector3(tx, 1.66, 0.76))
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.54, 0.36, 0.68), Vector3(tx, 0.38, 0.76))
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.58, 0.14, 0.72), Vector3(tx, 2.96, 0.76))
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.62, 0.20, 0.22), Vector3(tx, 3.12, 0.76))
		PlaceholderPalette.cylinder(root, &"roof_slate", 0.03, 0.36, 0.40, Vector3(tx, 3.30, 0.76), Vector3(0.0, 45.0, 0.0), 4)
		PlaceholderPalette.sphere(root, &"gold_bright", 0.055, 0.10, Vector3(tx, 3.53, 0.76), Vector3.ZERO, 6, 3)
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.16, 0.56, 0.05), Vector3(tx, 2.06, 1.055))
		PlaceholderPalette.box(root, &"soot", Vector3(0.07, 0.44, 0.04), Vector3(tx, 2.06, 1.075))
	# Slate gable roof with dark shingle courses, ridge beam and bargeboards.
	var gable_w: float = 2.92
	var gable_h: float = 1.62
	PlaceholderPalette.prism(root, &"plank", Vector3(gable_w, gable_h, 0.10), Vector3(0.0, 3.51, 0.81))
	for side: float in [-1.0, 1.0]:
		var rise: float = 1.60
		var run: float = 1.62
		var slope_len: float = sqrt(run * run + rise * rise)
		var ang: float = rad_to_deg(atan2(rise, run))
		var slope := PlaceholderPalette.group(root, "ArmoryRoof", Vector3(side * run * 0.5, 2.70 + rise * 0.5, -0.18), Vector3(0.0, 0.0, side * -ang))
		PlaceholderPalette.box(slope, &"roof_slate", Vector3(slope_len + 0.14, 0.12, 2.50), Vector3.ZERO)
		_slate_courses(slope, slope_len + 0.10, 2.44)
		BuildingVisualKit.beam(root, &"wood_dark", Vector3(0.0, 4.30, 0.88), Vector3(side * 1.66, 2.68, 0.88), 0.09, 0.15, "BargeBoard")
		BuildingVisualKit.beam(root, &"wood_dark", Vector3(0.0, 4.30, -1.24), Vector3(side * 1.66, 2.68, -1.24), 0.09, 0.15, "BargeBoard")
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.17, 0.14, 2.56), Vector3(0.0, 4.34, -0.18))
	BuildingVisualKit.pennant(root, "ArmoryPennant", Vector3(0.0, 4.50, 0.86), 0.36, 0.18, 1.0)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.06, 0.10, Vector3(0.0, 4.42, 0.86), Vector3.ZERO, 6, 3)
	# Crossed sword emblem on a dark roundel with gold ring at the gable centre.
	PlaceholderPalette.cylinder(root, &"steel_blued", 0.57, 0.57, 0.10, Vector3(0.0, 3.36, 0.90), Vector3(90.0, 0.0, 0.0), 14)
	PlaceholderPalette.torus(root, &"gold", 0.50, 0.60, Vector3(0.0, 3.36, 0.95), Vector3(90.0, 0.0, 0.0), 14, 4)
	_armory_sword(root, "GableSwordLeft", Vector3(0.0, 3.36, 0.98), -37.0, 1.00)
	_armory_sword(root, "GableSwordRight", Vector3(0.0, 3.36, 1.00), 37.0, 1.00)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.065, 0.11, Vector3(0.0, 3.36, 1.03), Vector3.ZERO, 6, 3)
	# Recessed gate: soot shadow, banded oak doors, iron studs and gold ring pulls.
	PlaceholderPalette.box(root, &"soot", Vector3(1.00, 1.66, 0.07), Vector3(0.0, 0.99, 0.85))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.43, 1.50, 0.10), Vector3(side * 0.22, 0.95, 0.895))
		PlaceholderPalette.box(root, &"wood", Vector3(0.35, 1.42, 0.09), Vector3(side * 0.22, 0.95, 0.915))
		for strap_y: float in [0.42, 0.95, 1.48]:
			PlaceholderPalette.box(root, &"iron_dark", Vector3(0.41, 0.085, 0.035), Vector3(side * 0.22, strap_y, 0.972))
			if strap_y > 0.90 and strap_y < 1.0:
				PlaceholderPalette.sphere(root, &"steel_light", 0.045, 0.075, Vector3(side * 0.22, strap_y, 0.995), Vector3.ZERO, 5, 2)
		PlaceholderPalette.torus(root, &"gold", 0.05, 0.09, Vector3(side * 0.09, 0.92, 0.99), Vector3(90.0, 0.0, 0.0), 8, 4)
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.20, 0.28, 0.34), Vector3(side * 0.60, 1.72, 0.92))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.32, 0.22, 0.36), Vector3(0.0, 1.86, 0.94))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.24, 0.30, 0.40), Vector3(0.0, 1.88, 0.97))
	
	# Armory blue swallowtail banner with gold cross above the gate.
	BuildingVisualKit.banner(root, "ArmoryGateBanner", Vector3(0.0, 2.40, 0.96), 0.72, 0.54, &"cross")
	# Shields hung on the tower fronts and a trophy shield with crossed swords on the right wall.
	for side: float in [-1.0, 1.0]:
		var hx: float = side * 1.14
		PlaceholderPalette.cylinder(root, &"team_blue" if side < 0.0 else &"wood", 0.16, 0.16, 0.06, Vector3(hx, 1.72, 1.085), Vector3(90.0, 0.0, 0.0), 10)
		PlaceholderPalette.torus(root, &"gold", 0.13, 0.18, Vector3(hx, 1.72, 1.10), Vector3(90.0, 0.0, 0.0), 10, 4)
		PlaceholderPalette.box(root, &"stone", Vector3(0.22, 2.10, 0.36), Vector3(side * 1.45, 1.38, -0.78))
		PlaceholderPalette.box(root, &"stone", Vector3(0.22, 2.10, 0.36), Vector3(side * 1.45, 1.38, 0.34))
	PlaceholderPalette.cylinder(root, &"steel_blued", 0.34, 0.34, 0.08, Vector3(1.44, 2.02, -0.20), Vector3(0.0, 0.0, 90.0), 12)
	PlaceholderPalette.torus(root, &"gold", 0.29, 0.37, Vector3(1.48, 2.02, -0.20), Vector3(0.0, 0.0, 90.0), 12, 4)
	for side: float in [-1.0, 1.0]:
		var blade: Node3D = PlaceholderPalette.group(root, "WallSword", Vector3(1.52, 2.02, -0.20), Vector3(side * 36.0, 0.0, 0.0))
		PlaceholderPalette.box(blade, &"steel_light", Vector3(0.045, 0.56, 0.09), Vector3(0.0, 0.12, 0.0))
		PlaceholderPalette.box(blade, &"gold", Vector3(0.06, 0.06, 0.22), Vector3(0.0, -0.18, 0.0))
	# Two glowing iron-barred gable windows flank the emblem.
	for side: float in [-1.0, 1.0]:
		var wx: float = side * 0.86
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.26, 0.40, 0.06), Vector3(wx, 2.94, 0.878))
		PlaceholderPalette.box(root, &"window_glow", Vector3(0.16, 0.30, 0.05), Vector3(wx, 2.94, 0.89))
	# Side arrow loops with iron bars on each flank wall.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.06, 0.66, 0.26), Vector3(side * 1.42, 1.90, -0.20))
		PlaceholderPalette.box(root, &"soot", Vector3(0.07, 0.50, 0.14), Vector3(side * 1.43, 1.90, -0.20))
	# Training dummy on the left yard: post, cross arm, straw head, tunic, blue sash and target shield.
	var dummy := PlaceholderPalette.group(root, "TrainingDummy", Vector3(-0.98, 0.22, 1.06), Vector3(0.0, 10.0, 0.0))
	PlaceholderPalette.box(dummy, &"wood_dark", Vector3(0.44, 0.09, 0.16), Vector3(0.0, 0.045, 0.0))
	PlaceholderPalette.box(dummy, &"wood_dark", Vector3(0.09, 1.52, 0.09), Vector3(0.0, 0.78, 0.0))
	PlaceholderPalette.box(dummy, &"wood", Vector3(0.86, 0.08, 0.08), Vector3(0.0, 1.16, 0.0), Vector3(0.0, 0.0, 5.0))
	PlaceholderPalette.box(dummy, &"canvas", Vector3(0.46, 0.52, 0.22), Vector3(0.0, 1.02, 0.0))
	PlaceholderPalette.box(dummy, &"team_blue", Vector3(0.47, 0.11, 0.23), Vector3(0.0, 1.18, 0.0), Vector3(0.0, 0.0, -7.0))
	PlaceholderPalette.sphere(dummy, &"hay", 0.16, 0.30, Vector3(0.0, 1.48, 0.0), Vector3.ZERO, 7, 3)
	PlaceholderPalette.cylinder(dummy, &"canvas_dark", 0.20, 0.24, 0.07, Vector3(0.0, 1.61, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(dummy, &"wood", 0.24, 0.24, 0.07, Vector3(-0.08, 1.02, 0.15), Vector3(90.0, 0.0, 0.0), 10)
	PlaceholderPalette.torus(dummy, &"iron_dark", 0.20, 0.27, Vector3(-0.08, 1.02, 0.17), Vector3(90.0, 0.0, 0.0), 10, 4)
	# Timber weapon rack on the right yard: spears, halberds, shields, helm and sword.
	var rack := PlaceholderPalette.group(root, "WeaponRack", Vector3(0.99, 0.22, 1.02), Vector3(0.0, -18.0, 0.0))
	for side: float in [-1.0, 1.0]:
		for foot_z: float in [-0.10, 0.10]:
			PlaceholderPalette.box(rack, &"wood", Vector3(0.08, 1.36, 0.08), Vector3(side * 0.40, 0.66, foot_z * 0.9), Vector3(foot_z * 110.0, 0.0, 0.0))
	PlaceholderPalette.box(rack, &"wood_dark", Vector3(0.92, 0.09, 0.09), Vector3(0.0, 1.28, 0.0))
	PlaceholderPalette.box(rack, &"wood", Vector3(0.92, 0.08, 0.08), Vector3(0.0, 0.56, 0.0))
	PlaceholderPalette.box(rack, &"plank_light", Vector3(0.96, 0.05, 0.34), Vector3(0.0, 0.10, 0.0))
	# Two spears leaning at the left end of the rack.
	for spear_i: int in range(2):
		var sx: float = -0.28 + 0.13 * float(spear_i)
		PlaceholderPalette.cylinder(rack, &"wood_light", 0.028, 0.032, 1.46, Vector3(sx, 0.86, 0.10), Vector3(4.0, 0.0, 3.0), 6)
		PlaceholderPalette.prism(rack, &"steel_light", Vector3(0.10, 0.22, 0.05), Vector3(sx + 0.02, 1.66, 0.14))
	# Two halberds with bearded steel blades in the middle.
	for hal_i: int in range(2):
		var hx: float = -0.02 + 0.14 * float(hal_i)
		PlaceholderPalette.cylinder(rack, &"wood_dark", 0.03, 0.034, 1.52, Vector3(hx, 0.88, 0.16), Vector3(5.0, 0.0, -2.0), 6)
		PlaceholderPalette.prism(rack, &"steel_light", Vector3(0.24, 0.28, 0.045), Vector3(hx + 0.13, 1.62, 0.19), Vector3(0.0, 0.0, -90.0))
	# Round shields hung on the top rail at the right end.
	for shield_i: int in range(2):
		var shx: float = 0.34 - 0.20 * float(shield_i)
		PlaceholderPalette.cylinder(rack, &"wood" if shield_i == 0 else &"team_blue", 0.17, 0.17, 0.06, Vector3(shx, 1.02, 0.22), Vector3(90.0, 0.0, 0.0), 10)
		PlaceholderPalette.torus(rack, &"gold" if shield_i == 0 else &"steel_light", 0.14, 0.19, Vector3(shx, 1.02, 0.235), Vector3(90.0, 0.0, 0.0), 10, 4)

	# Steel helm with blue plume and a sheathed sword on the low shelf.
	PlaceholderPalette.sphere(rack, &"steel", 0.12, 0.24, Vector3(-0.26, 0.36, 0.26), Vector3.ZERO, 7, 3)
	PlaceholderPalette.prism(rack, &"team_blue", Vector3(0.06, 0.18, 0.14), Vector3(-0.26, 0.52, 0.24))
	PlaceholderPalette.box(rack, &"leather_dark", Vector3(0.08, 0.58, 0.05), Vector3(0.24, 0.36, 0.26), Vector3(0.0, 0.0, -24.0))
	PlaceholderPalette.box(rack, &"gold", Vector3(0.22, 0.05, 0.07), Vector3(0.10, 0.24, 0.26), Vector3(0.0, 0.0, -24.0))
	return root


static func _lancet(parent: Node3D, node_name: String, pos: Vector3, rot_y: float, scale_f: float = 1.0) -> Node3D:
	var win := PlaceholderPalette.group(parent, node_name, pos, Vector3(0.0, rot_y, 0.0))
	PlaceholderPalette.box(win, &"stone_dark", Vector3(0.31 * scale_f, 0.66 * scale_f, 0.09), Vector3(0.0, 0.0, 0.0))
	PlaceholderPalette.prism(win, &"stone_dark", Vector3(0.31 * scale_f, 0.24 * scale_f, 0.09), Vector3(0.0, 0.45 * scale_f, 0.0))
	PlaceholderPalette.box(win, &"window_glow", Vector3(0.24 * scale_f, 0.62 * scale_f, 0.10), Vector3(0.0, 0.0, 0.02))
	PlaceholderPalette.prism(win, &"window_glow", Vector3(0.24 * scale_f, 0.22 * scale_f, 0.10), Vector3(0.0, 0.42 * scale_f, 0.02))
	return win


static func _purple_banner(parent: Node3D, node_name: String, pos: Vector3, width: float, height: float) -> Node3D:
	var cloth := PlaceholderPalette.group(parent, node_name, pos)
	PlaceholderPalette.box(cloth, &"wood_dark", Vector3(width + 0.14, 0.06, 0.06), Vector3(0.0, height * 0.5 + 0.03, 0.0))
	PlaceholderPalette.box(cloth, &"royal_purple", Vector3(width, height, 0.045), Vector3.ZERO)
	PlaceholderPalette.box(cloth, &"royal_purple", Vector3(width * 0.52, height * 0.16, 0.045), Vector3(-width * 0.25, -height * 0.57, 0.0), Vector3(0.0, 0.0, -22.0))
	PlaceholderPalette.box(cloth, &"royal_purple", Vector3(width * 0.52, height * 0.16, 0.045), Vector3(width * 0.25, -height * 0.57, 0.0), Vector3(0.0, 0.0, 22.0))
	PlaceholderPalette.box(cloth, &"gold_bright", Vector3(width * 0.86, 0.045, 0.05), Vector3(0.0, height * 0.36, 0.005))
	PlaceholderPalette.box(cloth, &"team_blue", Vector3(width * 0.40, width * 0.40, 0.055), Vector3(0.0, 0.0, 0.008), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(cloth, &"gold_bright", Vector3(width * 0.14, width * 0.14, 0.06), Vector3(0.0, 0.0, 0.012), Vector3(0.0, 0.0, 45.0))
	return cloth


static func build_monastery() -> Node3D:
	var root := BuildingVisualKit.root("MonasteryBuildingModel")
	# Stepped stone plinth and paved forecourt.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(3.04, 0.16, 2.50), Vector3(0.0, 0.08, -0.10))
	PlaceholderPalette.box(root, &"stone", Vector3(2.78, 0.15, 2.26), Vector3(0.0, 0.235, -0.10))
	# Pale stone nave with dark base course, cornice and corner buttresses.
	PlaceholderPalette.box(root, &"stone", Vector3(2.22, 2.10, 1.70), Vector3(0.0, 1.36, -0.14))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.30, 0.40, 1.78), Vector3(0.0, 0.51, -0.14))
	PlaceholderPalette.box(root, &"stone_light", Vector3(2.34, 0.13, 1.82), Vector3(0.0, 2.42, -0.14))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.22, 1.92, 0.30), Vector3(side * 1.12, 1.38, 0.54))
		for butt_z: float in [-0.88, -0.28]:
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.20, 1.78, 0.26), Vector3(side * 1.16, 1.32, butt_z))
			PlaceholderPalette.box(root, &"stone_dark", Vector3(0.24, 0.22, 0.30), Vector3(side * 1.16, 0.40, butt_z))
	# Timber door with stone surround and pointed arch, gold ring pulls and ivory studs.
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.92, 1.44, 0.14), Vector3(0.0, 1.06, 0.735))
	PlaceholderPalette.prism(root, &"stone_light", Vector3(0.92, 0.34, 0.14), Vector3(0.0, 1.92, 0.735))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.68, 1.26, 0.10), Vector3(0.0, 0.97, 0.785))
	PlaceholderPalette.box(root, &"wood", Vector3(0.58, 1.18, 0.09), Vector3(0.0, 0.97, 0.805))
	for strap_y: float in [0.60, 1.32]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.60, 0.07, 0.03), Vector3(0.0, strap_y, 0.86))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.042, 0.07, Vector3(0.0, 0.96, 0.87), Vector3.ZERO, 5, 2)
	PlaceholderPalette.torus(root, &"gold_bright", 0.05, 0.09, Vector3(0.16, 0.97, 0.875), Vector3(90.0, 0.0, 0.0), 8, 4)
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.12, 0.16, 0.18), Vector3(0.0, 2.10, 0.75))
	# Tall glowing lancet windows flanking the door and along the visible flank wall.
	_lancet(root, "LancetWindow", Vector3(-0.70, 1.50, 0.745), 0.0, 1.0)
	_lancet(root, "LancetWindowRight", Vector3(0.70, 1.50, 0.745), 0.0, 1.0)
	for win_z: float in [-0.58, 0.18]:
		_lancet(root, "LancetWindowSide", Vector3(1.125, 1.46, win_z), 90.0, 0.86)
	# Slate gable roof with dark shingle courses, ridge beam and bargeboards.
	var rise: float = 1.04
	var run: float = 1.30
	var slope_len: float = sqrt(run * run + rise * rise)
	var ang: float = rad_to_deg(atan2(rise, run))
	PlaceholderPalette.prism(root, &"stone", Vector3(2.24, 1.08, 0.12), Vector3(0.0, 2.98, 0.72))
	PlaceholderPalette.prism(root, &"plank", Vector3(1.88, 0.84, 0.05), Vector3(0.0, 2.98, 0.775))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.74, 0.08, 0.08), Vector3(0.0, 2.58, 0.80))
	for side: float in [-1.0, 1.0]:
		var slope := PlaceholderPalette.group(root, "NaveRoof", Vector3(side * run * 0.5, 2.46 + rise * 0.5, -0.16), Vector3(0.0, 0.0, side * -ang))
		PlaceholderPalette.box(slope, &"roof_slate", Vector3(slope_len + 0.12, 0.11, 2.04), Vector3.ZERO)
		PlaceholderPalette.box(slope, &"steel_black", Vector3(slope_len * 0.04, 0.06, 1.98), Vector3(0.0, 0.07, 0.0))
		BuildingVisualKit.beam(root, &"wood_dark", Vector3(0.0, 3.52, 0.80), Vector3(side * 1.34, 2.44, 0.80), 0.085, 0.14, "BargeBoard")
		BuildingVisualKit.beam(root, &"wood_dark", Vector3(0.0, 3.52, -1.12), Vector3(side * 1.34, 2.44, -1.12), 0.085, 0.14, "BargeBoard")
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.15, 0.13, 2.10), Vector3(0.0, 3.56, -0.16))
	# Rose window on the gable and twin royal-purple banners with team-blue diamonds.
	PlaceholderPalette.cylinder(root, &"window_glow", 0.19, 0.19, 0.08, Vector3(0.0, 2.92, 0.80), Vector3(90.0, 0.0, 0.0), 12)
	PlaceholderPalette.torus(root, &"gold_bright", 0.18, 0.25, Vector3(0.0, 2.92, 0.83), Vector3(90.0, 0.0, 0.0), 12, 4)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.04, 0.38, 0.04), Vector3(0.0, 2.92, 0.86))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.38, 0.04, 0.04), Vector3(0.0, 2.92, 0.86))
	_purple_banner(root, "PurpleBannerLeft", Vector3(-0.66, 2.70, 0.81), 0.21, 0.52)
	_purple_banner(root, "PurpleBannerRight", Vector3(0.66, 2.70, 0.81), 0.21, 0.52)
	# Crossing drum tower with glowing lancets, slate dome, gold ring and finial cross.
	PlaceholderPalette.cylinder(root, &"stone_dark", 0.84, 0.86, 0.24, Vector3(0.0, 3.00, -0.50), Vector3.ZERO, 14)
	PlaceholderPalette.cylinder(root, &"stone", 0.72, 0.79, 1.30, Vector3(0.0, 3.61, -0.50), Vector3.ZERO, 14)
	PlaceholderPalette.cylinder(root, &"stone_dark", 0.795, 0.805, 0.08, Vector3(0.0, 3.20, -0.50), Vector3.ZERO, 14)
	PlaceholderPalette.cylinder(root, &"stone_light", 0.84, 0.84, 0.14, Vector3(0.0, 4.23, -0.50), Vector3.ZERO, 14)
	_lancet(root, "DrumLancetFront", Vector3(0.0, 3.70, 0.305), 0.0, 0.68)
	_lancet(root, "DrumLancetRight", Vector3(0.805, 3.70, -0.50), 90.0, 0.68)
	_lancet(root, "DrumLancetLeft", Vector3(-0.805, 3.70, -0.50), -90.0, 0.68)
	_lancet(root, "DrumLancetDiagonal", Vector3(0.459, 3.70, 0.155), 35.0, 0.68)
	for pin_i: int in range(4):
		var pa: float = PI * 0.25 + PI * 0.5 * float(pin_i)
		var px: float = sin(pa) * 0.74
		var pz: float = -0.50 + cos(pa) * 0.74
		PlaceholderPalette.cylinder(root, &"stone_light", 0.055, 0.075, 0.30, Vector3(px, 4.41, pz), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(root, &"roof_slate", 0.64, 1.28, Vector3(0.0, 4.30, -0.50), Vector3.ZERO, 16, 7)
	PlaceholderPalette.torus(root, &"gold_bright", 0.61, 0.72, Vector3(0.0, 4.35, -0.50), Vector3.ZERO, 16, 4)
	PlaceholderPalette.cylinder(root, &"stone_light", 0.13, 0.16, 0.16, Vector3(0.0, 4.97, -0.50), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"window_glow", 0.145, 0.145, 0.06, Vector3(0.0, 4.98, -0.50), Vector3.ZERO, 8)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.055, 0.10, Vector3(0.0, 5.10, -0.50), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.045, 0.16, 0.045), Vector3(0.0, 5.17, -0.50))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.14, 0.045, 0.045), Vector3(0.0, 5.20, -0.50))
	# Front steps.
	PlaceholderPalette.box(root, &"stone", Vector3(1.00, 0.10, 0.22), Vector3(0.0, 0.24, 0.98))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.88, 0.10, 0.22), Vector3(0.0, 0.33, 0.84))
	# Twin glowing path lanterns with slate caps and gold finials flank the walk.
	for side: float in [-1.0, 1.0]:
		var lx: float = side * 0.36
		var lamp := PlaceholderPalette.group(root, "PathLantern" if side < 0.0 else "PathLanternRight", Vector3(lx, 0.31, 0.98))
		PlaceholderPalette.box(lamp, &"stone_dark", Vector3(0.20, 0.13, 0.20), Vector3(0.0, 0.065, 0.0))
		PlaceholderPalette.box(lamp, &"stone_light", Vector3(0.10, 0.62, 0.10), Vector3(0.0, 0.43, 0.0))
		PlaceholderPalette.box(lamp, &"gold", Vector3(0.14, 0.05, 0.14), Vector3(0.0, 0.73, 0.0))
		PlaceholderPalette.box(lamp, &"window_glow", Vector3(0.15, 0.18, 0.15), Vector3(0.0, 0.85, 0.0))
		PlaceholderPalette.cylinder(lamp, &"roof_slate", 0.02, 0.15, 0.13, Vector3(0.0, 1.00, 0.0), Vector3(0.0, 45.0, 0.0), 4)
		PlaceholderPalette.sphere(lamp, &"gold_bright", 0.04, 0.07, Vector3(0.0, 1.09, 0.0), Vector3.ZERO, 5, 2)
	# Cloister herb garden in a raised stone planter with glowing blossoms.
	var bed := PlaceholderPalette.group(root, "CloisterGarden", Vector3(-0.98, 0.31, 0.82))
	PlaceholderPalette.box(bed, &"stone_light", Vector3(0.76, 0.20, 0.60), Vector3(0.0, 0.10, 0.0))
	PlaceholderPalette.box(bed, &"bark", Vector3(0.66, 0.06, 0.50), Vector3(0.0, 0.215, 0.0))
	for plant: Vector3 in [Vector3(-0.20, 0.0, -0.08), Vector3(0.04, 0.0, 0.10), Vector3(0.21, 0.0, -0.06), Vector3(-0.08, 0.0, 0.14)]:
		PlaceholderPalette.sphere(bed, &"heal_green", 0.105, 0.21, Vector3(plant.x, 0.33 + plant.y, plant.z), Vector3.ZERO, 7, 3)
		PlaceholderPalette.sphere(bed, &"leaf_dark", 0.07, 0.14, Vector3(plant.x + 0.07, 0.28, plant.z - 0.05), Vector3.ZERO, 5, 2)
	for glow: Vector3 in [Vector3(-0.18, 0.45, -0.06), Vector3(0.05, 0.43, 0.12), Vector3(0.21, 0.45, -0.04)]:
		PlaceholderPalette.sphere(bed, &"heal_glow", 0.042, 0.075, glow, Vector3.ZERO, 5, 2)
	# Cloister fountain on the right forecourt with water, glow and carved bowl.
	var fountain := PlaceholderPalette.group(root, "CloisterFountain", Vector3(0.96, 0.31, 0.86))
	PlaceholderPalette.cylinder(fountain, &"stone_dark", 0.27, 0.30, 0.20, Vector3(0.0, 0.10, 0.0), Vector3.ZERO, 12)
	PlaceholderPalette.cylinder(fountain, &"water_blue", 0.23, 0.23, 0.05, Vector3(0.0, 0.21, 0.0), Vector3.ZERO, 12)
	PlaceholderPalette.torus(fountain, &"stone_light", 0.23, 0.30, Vector3(0.0, 0.21, 0.0), Vector3.ZERO, 12, 4)
	PlaceholderPalette.cylinder(fountain, &"stone_light", 0.055, 0.08, 0.34, Vector3(0.0, 0.38, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(fountain, &"stone", 0.05, 0.13, 0.09, Vector3(0.0, 0.58, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.sphere(fountain, &"heal_glow", 0.05, 0.09, Vector3(0.0, 0.65, 0.0), Vector3.ZERO, 6, 3)
	for ripple: Vector3 in [Vector3(-0.08, 0.0, 0.06)]:
		PlaceholderPalette.box(fountain, &"water_foam", Vector3(0.14, 0.02, 0.045), Vector3(ripple.x, 0.245, ripple.z), Vector3(0.0, 30.0 * ripple.x * 10.0, 0.0))
	return root
