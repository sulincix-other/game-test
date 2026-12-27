class_name BuildingFrontierModelsC
extends RefCounted
## Frontier building visual pass, part C: University, Grand Bastion and Dock.

static func _star(parent: Node3D, node_name: String, pos: Vector3, radius: float, mat: StringName = &"gold_bright") -> Node3D:
	var star := PlaceholderPalette.group(parent, node_name, pos)
	for ray_i: int in range(4):
		PlaceholderPalette.box(star, mat, Vector3(radius * 0.30, radius * 2.0, 0.05), Vector3.ZERO, Vector3(0.0, 0.0, 45.0 * float(ray_i)))
		PlaceholderPalette.box(star, mat, Vector3(radius * 0.52, radius * 0.52, 0.05), Vector3.ZERO, Vector3(0.0, 0.0, 45.0 + 45.0 * float(ray_i)))
	PlaceholderPalette.sphere(star, &"gold", radius * 0.40, radius * 0.80, Vector3(0.0, 0.0, 0.03), Vector3.ZERO, 8, 3)
	return star


static func _arched_window(parent: Node3D, pos: Vector3, width: float, height: float, rot_y: float = 0.0, trim: StringName = &"stone_light") -> Node3D:
	var win := PlaceholderPalette.group(parent, "ArchedWindow", pos, Vector3(0.0, rot_y, 0.0))
	PlaceholderPalette.box(win, trim, Vector3(width + 0.14, height, 0.10), Vector3(0.0, 0.0, 0.0))
	PlaceholderPalette.cylinder(win, trim, width * 0.5 + 0.07, width * 0.5 + 0.07, 0.10, Vector3(0.0, height * 0.5, 0.0), Vector3(90.0, 0.0, 0.0), 12)
	PlaceholderPalette.box(win, &"window_glow", Vector3(width, height - 0.04, 0.11), Vector3(0.0, 0.0, 0.015))
	PlaceholderPalette.cylinder(win, &"window_glow", width * 0.5, width * 0.5, 0.11, Vector3(0.0, height * 0.5, 0.015), Vector3(90.0, 0.0, 0.0), 12)
	PlaceholderPalette.box(win, trim, Vector3(0.05, height + width * 0.5, 0.13), Vector3(0.0, width * 0.12, 0.03))
	PlaceholderPalette.box(win, trim, Vector3(width, 0.05, 0.13), Vector3(0.0, 0.06, 0.03))
	PlaceholderPalette.box(win, trim, Vector3(width + 0.24, 0.085, 0.20), Vector3(0.0, -height * 0.5 - 0.05, 0.04))
	return win


static func build_university() -> Node3D:
	var root := BuildingVisualKit.root("UniversityBuildingModel")
	# Stone plinth and main academy hall.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.84, 0.20, 2.40), Vector3(0.0, 0.10, -0.10))
	PlaceholderPalette.box(root, &"stone", Vector3(2.36, 2.02, 1.84), Vector3(0.0, 1.21, -0.36))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.44, 0.14, 1.92), Vector3(0.0, 0.44, -0.36))
	PlaceholderPalette.box(root, &"stone", Vector3(2.42, 0.16, 1.90), Vector3(0.0, 2.16, -0.36))
	for side: float in [-1.0, 1.0]:
		for corner_z: float in [-1.20, 0.48]:
			PlaceholderPalette.box(root, &"stone_dark", Vector3(0.20, 2.00, 0.20), Vector3(side * 1.14, 1.21, corner_z))
	# Flat slate roof deck behind a stone parapet.
	PlaceholderPalette.box(root, &"roof_slate", Vector3(2.46, 0.10, 1.94), Vector3(0.0, 2.29, -0.36))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"stone_light", Vector3(2.54, 0.22, 0.11), Vector3(0.0, 2.44, -0.36 + side * 0.99))
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.11, 0.22, 2.02), Vector3(side * 1.25, 2.44, -0.36))
	# Arched side windows with pale stone surrounds on the visible right flank.
	for win_z: float in [-0.88, -0.20]:
		_arched_window(root, Vector3(1.19, 1.36, win_z), 0.36, 0.62, 90.0)
	# Glowing doorway behind the portico.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.72, 1.24, 0.10), Vector3(0.0, 0.82, 0.585))
	PlaceholderPalette.box(root, &"wood", Vector3(0.58, 1.14, 0.08), Vector3(0.0, 0.81, 0.60))
	PlaceholderPalette.box(root, &"gold", Vector3(0.035, 1.12, 0.03), Vector3(0.0, 0.81, 0.65))
	PlaceholderPalette.torus(root, &"gold", 0.045, 0.082, Vector3(-0.11, 0.82, 0.655), Vector3(90.0, 0.0, 0.0), 8, 4)
	PlaceholderPalette.torus(root, &"gold", 0.045, 0.082, Vector3(0.11, 0.82, 0.655), Vector3(90.0, 0.0, 0.0), 8, 4)
	# Stylobate steps and four fluted columns carrying the entablature.
	PlaceholderPalette.box(root, &"stone", Vector3(2.02, 0.14, 0.46), Vector3(0.0, 0.27, 0.98))
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.86, 0.10, 0.30), Vector3(0.0, 0.39, 0.92))
	PlaceholderPalette.box(root, &"stone", Vector3(1.94, 0.16, 0.36), Vector3(0.0, 0.08, 1.16))
	for col_x: float in [-0.72, -0.24, 0.24, 0.72]:
		PlaceholderPalette.box(root, &"stone", Vector3(0.28, 0.08, 0.28), Vector3(col_x, 0.48, 0.94))
		PlaceholderPalette.cylinder(root, &"stone_light", 0.105, 0.125, 1.72, Vector3(col_x, 1.38, 0.94), Vector3.ZERO, 10)
		PlaceholderPalette.sphere(root, &"stone_light", 0.125, 0.16, Vector3(col_x, 0.56, 0.94), Vector3.ZERO, 10, 2)
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.30, 0.09, 0.30), Vector3(col_x, 2.28, 0.94))
		PlaceholderPalette.cylinder(root, &"stone_light", 0.16, 0.115, 0.14, Vector3(col_x, 2.39, 0.94), Vector3.ZERO, 10)
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.92, 0.12, 0.42), Vector3(0.0, 2.52, 0.94))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.80, 0.17, 0.34), Vector3(0.0, 2.66, 0.94))
	PlaceholderPalette.box(root, &"stone_light", Vector3(2.04, 0.08, 0.50), Vector3(0.0, 2.79, 0.94))
	# Pediment with recessed dark tympanum and the gold PedimentStar on a blue roundel.
	PlaceholderPalette.prism(root, &"stone", Vector3(1.98, 0.76, 0.36), Vector3(0.0, 3.20, 0.94))
	for side: float in [-1.0, 1.0]:
		BuildingVisualKit.beam(root, &"stone_light", Vector3(0.0, 3.58, 1.13), Vector3(side * 1.02, 2.82, 1.13), 0.09, 0.10, "RakingCornice")
	PlaceholderPalette.prism(root, &"stone_dark", Vector3(1.56, 0.54, 0.06), Vector3(0.0, 3.15, 1.13))
	PlaceholderPalette.cylinder(root, &"team_blue", 0.20, 0.20, 0.05, Vector3(0.0, 3.12, 1.17), Vector3(90.0, 0.0, 0.0), 12)
	PlaceholderPalette.torus(root, &"gold", 0.18, 0.24, Vector3(0.0, 3.12, 1.19), Vector3(90.0, 0.0, 0.0), 12, 4)
	_star(root, "PedimentStar", Vector3(0.0, 3.12, 1.21), 0.15)
	# Observatory drum set on the roof, ribbed teal dome, lantern gable and GableStar.
	PlaceholderPalette.cylinder(root, &"stone", 0.58, 0.62, 1.22, Vector3(-0.04, 3.02, -0.48), Vector3.ZERO, 12)
	for rib_i: int in range(6):
		var rib_a: float = TAU * float(rib_i) / 6.0
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.10, 1.20, 0.08), Vector3(-0.04 + sin(rib_a) * 0.60, 3.02, -0.48 + cos(rib_a) * 0.60), Vector3(0.0, rad_to_deg(rib_a), 0.0))
	PlaceholderPalette.cylinder(root, &"stone_light", 0.70, 0.70, 0.10, Vector3(-0.04, 3.66, -0.48), Vector3.ZERO, 12)
	PlaceholderPalette.sphere(root, &"roof_teal", 0.60, 1.20, Vector3(-0.04, 3.74, -0.48), Vector3.ZERO, 12, 6)
	for rib_i2: int in range(4):
		var rib_b: float = TAU * float(rib_i2) / 4.0
		PlaceholderPalette.torus(root, &"roof_teal", 0.58, 0.64, Vector3(-0.04, 3.90, -0.48), Vector3(0.0, rad_to_deg(rib_b), 0.0), 12, 4)
	PlaceholderPalette.cylinder(root, &"stone_light", 0.16, 0.19, 0.26, Vector3(-0.04, 4.34, -0.48), Vector3.ZERO, 8)
	PlaceholderPalette.box(root, &"window_glow", Vector3(0.12, 0.16, 0.04), Vector3(-0.04, 4.34, -0.30))
	PlaceholderPalette.prism(root, &"roof_teal", Vector3(0.46, 0.28, 0.34), Vector3(-0.04, 4.60, -0.48))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.06, 0.11, Vector3(-0.04, 4.76, -0.48), Vector3.ZERO, 6, 3)
	_star(root, "GableStar", Vector3(-0.04, 4.56, -0.29), 0.12)
	# Rooftop brass telescope on a tripod, aimed up and out to the right.
	var scope := PlaceholderPalette.group(root, "Telescope", Vector3.ZERO)
	for leg_i: int in range(3):
		var leg_a: float = TAU * float(leg_i) / 3.0 + 0.5
		BuildingVisualKit.pole(scope, &"wood_dark", Vector3(0.94 + sin(leg_a) * 0.22, 2.34, 0.10 + cos(leg_a) * 0.22), Vector3(0.94, 2.98, 0.10), 0.042, 6)
		PlaceholderPalette.box(scope, &"iron_dark", Vector3(0.16, 0.08, 0.16), Vector3(0.94 + sin(leg_a) * 0.22, 2.36, 0.10 + cos(leg_a) * 0.22))
	BuildingVisualKit.pole(scope, &"bronze", Vector3(0.80, 2.98, 0.06), Vector3(1.50, 3.74, 0.16), 0.095, 10, "TelescopeTube")
	BuildingVisualKit.pole(scope, &"gold", Vector3(1.44, 3.65, 0.15), Vector3(1.52, 3.76, 0.165), 0.125, 10, "TelescopeRim")
	BuildingVisualKit.pole(scope, &"soot", Vector3(1.53, 3.76, 0.165), Vector3(1.58, 3.82, 0.172), 0.10, 10, "TelescopeLens")
	BuildingVisualKit.pole(scope, &"gold", Vector3(0.92, 3.12, 0.075), Vector3(0.96, 3.17, 0.08), 0.108, 10)
	BuildingVisualKit.pole(scope, &"steel_light", Vector3(0.72, 2.88, 0.05), Vector3(0.82, 3.00, 0.06), 0.06, 8, "Eyepiece")
	PlaceholderPalette.sphere(scope, &"gold", 0.065, 0.12, Vector3(0.94, 2.98, 0.10), Vector3.ZERO, 6, 3)
	# Brass astrolabe on a pedestal at the front-right of the steps.
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.34, 0.16, 0.34), Vector3(1.16, 0.08, 0.86))
	PlaceholderPalette.box(root, &"stone", Vector3(0.24, 0.56, 0.24), Vector3(1.16, 0.44, 0.86))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.34, 0.10, 0.34), Vector3(1.16, 0.77, 0.86))
	var astro := PlaceholderPalette.group(root, "Astrolabe", Vector3(1.16, 1.20, 0.90))
	PlaceholderPalette.box(astro, &"wood_dark", Vector3(0.07, 0.30, 0.07), Vector3(0.0, -0.30, 0.0))
	PlaceholderPalette.torus(astro, &"bronze", 0.25, 0.33, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 16, 5)
	PlaceholderPalette.torus(astro, &"gold", 0.15, 0.20, Vector3(0.0, 0.0, 0.02), Vector3(90.0, 0.0, 0.0), 12, 4)
	PlaceholderPalette.box(astro, &"steel_light", Vector3(0.56, 0.035, 0.035), Vector3(0.0, 0.0, 0.01))
	PlaceholderPalette.box(astro, &"steel_light", Vector3(0.035, 0.56, 0.035), Vector3(0.0, 0.0, 0.01))
	PlaceholderPalette.box(astro, &"gold_bright", Vector3(0.045, 0.42, 0.045), Vector3(0.03, 0.03, 0.05), Vector3(0.0, 0.0, 38.0))
	PlaceholderPalette.torus(astro, &"bronze", 0.05, 0.09, Vector3(0.0, 0.37, 0.0), Vector3(90.0, 0.0, 0.0), 8, 4)
	PlaceholderPalette.sphere(astro, &"gold_bright", 0.05, 0.085, Vector3(0.0, 0.0, 0.06), Vector3.ZERO, 6, 3)
	# Lectern stacked with royal-purple tomes at the front-left of the steps.
	var desk := PlaceholderPalette.group(root, "Books", Vector3(-1.28, 0.0, 1.02), Vector3(0.0, 26.0, 0.0))
	PlaceholderPalette.box(desk, &"wood_dark", Vector3(0.44, 0.08, 0.36), Vector3(0.0, 0.04, 0.0))
	PlaceholderPalette.box(desk, &"wood", Vector3(0.14, 0.66, 0.14), Vector3(0.0, 0.40, 0.0))
	PlaceholderPalette.box(desk, &"plank_light", Vector3(0.52, 0.06, 0.40), Vector3(0.0, 0.76, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(desk, &"stone_light", Vector3(0.10, 0.08, 0.38), Vector3(side * 0.20, 0.04, 0.0))
	for book_i: int in range(3):
		var bx: float = -0.02 + 0.03 * float(book_i)
		var by: float = 0.89 + 0.085 * float(book_i)
		PlaceholderPalette.box(desk, &"royal_purple", Vector3(0.36 - 0.03 * float(book_i), 0.085, 0.28), Vector3(bx, by, 0.0), Vector3(0.0, 8.0 * float(book_i) - 6.0, 0.0))
		PlaceholderPalette.box(desk, &"cloth_cream", Vector3(0.33 - 0.03 * float(book_i), 0.055, 0.25), Vector3(bx + 0.02, by, 0.015), Vector3(0.0, 8.0 * float(book_i) - 6.0, 0.0))
		PlaceholderPalette.box(desk, &"gold", Vector3(0.05, 0.092, 0.06), Vector3(bx - 0.14 + 0.02 * float(book_i), by, 0.11), Vector3(0.0, 8.0 * float(book_i) - 6.0, 0.0))
	PlaceholderPalette.box(desk, &"team_blue", Vector3(0.055, 0.03, 0.30), Vector3(0.14, 1.15, 0.02), Vector3(0.0, 4.0, 0.0))
	return root


static func _ballista(root: Node3D, node_name: String, pos: Vector3, yaw: float) -> Node3D:
	var rig := PlaceholderPalette.group(root, node_name, pos, Vector3(0.0, yaw, 0.0))
	PlaceholderPalette.box(rig, &"wood_dark", Vector3(0.46, 0.12, 0.56), Vector3(0.0, 0.06, 0.0))
	PlaceholderPalette.box(rig, &"wood", Vector3(0.34, 0.10, 0.70), Vector3(0.0, 0.16, 0.06))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(rig, &"wood_dark", Vector3(0.09, 0.36, 0.12), Vector3(side * 0.19, 0.28, 0.06))
		PlaceholderPalette.cylinder(rig, &"gold", 0.06, 0.06, 0.14, Vector3(side * 0.19, 0.42, 0.06), Vector3.ZERO, 8)
		BuildingVisualKit.beam(rig, &"bronze", Vector3(side * 0.19, 0.42, 0.06), Vector3(side * 0.42, 0.44, -0.16), 0.075, 0.075, "BowArm")
		BuildingVisualKit.pole(rig, &"rope", Vector3(side * 0.42, 0.44, -0.16), Vector3(0.0, 0.20, -0.16), 0.018, 5, "BowString")
	PlaceholderPalette.box(rig, &"bronze", Vector3(0.52, 0.075, 0.09), Vector3(0.0, 0.20, 0.14))
	PlaceholderPalette.box(rig, &"wood_light", Vector3(0.05, 0.05, 0.74), Vector3(0.0, 0.22, 0.30))
	PlaceholderPalette.prism(rig, &"steel_light", Vector3(0.10, 0.16, 0.05), Vector3(0.0, 0.22, 0.68), Vector3(90.0, 0.0, 0.0))
	return rig


static func build_grand_bastion() -> Node3D:
	var root := BuildingVisualKit.root("GrandBastionBuildingModel")
	# Round stone plinth with a pale rim.
	PlaceholderPalette.cylinder(root, &"stone_dark", 1.32, 1.38, 0.24, Vector3(0.0, 0.12, -0.04), Vector3.ZERO, 16)
	PlaceholderPalette.cylinder(root, &"stone", 1.26, 1.30, 0.08, Vector3(0.0, 0.28, -0.04), Vector3.ZERO, 16)
	# Tier 1: lower ward with corner pilasters, front gate and arrow slits.
	PlaceholderPalette.box(root, &"stone", Vector3(2.28, 1.62, 2.16), Vector3(0.0, 1.13, -0.04))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.36, 0.26, 2.24), Vector3(0.0, 0.44, -0.04))
	PlaceholderPalette.box(root, &"stone_light", Vector3(2.40, 0.14, 2.28), Vector3(0.0, 1.98, -0.04))
	for side: float in [-1.0, 1.0]:
		for corner_z: float in [-1.12, 1.04]:
			PlaceholderPalette.box(root, &"stone_dark", Vector3(0.26, 1.62, 0.26), Vector3(side * 1.04, 1.13, corner_z))
		PlaceholderPalette.box(root, &"soot", Vector3(0.10, 0.42, 0.05), Vector3(side * 1.12, 1.30, -0.04))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.05, 0.44, 0.16), Vector3(side * 1.145, 1.30, -0.04))
	# Gatehouse arch: dark recess, oak doors, gold bands, portcullis teeth and steps.
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.92, 1.12, 0.18), Vector3(0.0, 1.02, 1.05))
	PlaceholderPalette.box(root, &"soot", Vector3(0.62, 0.92, 0.08), Vector3(0.0, 0.98, 1.13))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.56, 0.86, 0.07), Vector3(0.0, 0.96, 1.15))
	for bar_x: float in [-0.17, 0.0, 0.17]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.06, 0.88, 0.05), Vector3(bar_x, 0.96, 1.19))
		PlaceholderPalette.prism(root, &"iron_dark", Vector3(0.10, 0.12, 0.05), Vector3(bar_x, 0.48, 1.19), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.62, 0.06, 0.05), Vector3(0.0, 1.22, 1.195))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.24, 0.30, 0.04), Vector3(0.0, 1.28, 1.22))
	PlaceholderPalette.box(root, &"stone", Vector3(1.10, 0.14, 0.34), Vector3(0.0, 0.07, 1.28))
	# Tier 1 roof walk with merlons and twin bronze ballistas on the flanks.
	for merlon_i: int in range(5):
		var mx: float = -0.90 + 0.45 * float(merlon_i)
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.20, 0.24, 0.16), Vector3(mx, 2.10, 1.04))
	for side: float in [-1.0, 1.0]:
		for merlon_z: float in [-0.86, 0.54]:
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.16, 0.24, 0.22), Vector3(side * 1.10, 2.10, merlon_z))
	_ballista(root, "BrassBallistaLeft", Vector3(-1.00, 2.06, 0.72), -10.0)
	_ballista(root, "BrassBallistaRight", Vector3(1.00, 2.06, 0.72), 10.0)
	# Tier 2: central bastion with flanking banners.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.84, 1.36, 1.72), Vector3(0.0, 2.70, -0.08))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.92, 0.24, 1.80), Vector3(0.0, 2.14, -0.08))
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.94, 0.13, 1.82), Vector3(0.0, 3.38, -0.08))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.22, 1.34, 0.22), Vector3(side * 0.83, 2.70, 0.69))
		PlaceholderPalette.box(root, &"soot", Vector3(0.10, 0.34, 0.05), Vector3(side * 0.90, 2.72, -0.06))
		BuildingVisualKit.banner(root, "BannerLeft" if side < 0.0 else "BannerRight", Vector3(side * 0.58, 2.66, 0.80), 0.32, 0.94, &"cross")
	# Tier 3: upper tower with a tall glowing spire window, side windows and balustrade.
	PlaceholderPalette.box(root, &"stone", Vector3(1.28, 1.56, 1.24), Vector3(0.0, 4.22, -0.08))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.36, 0.20, 1.32), Vector3(0.0, 3.54, -0.08))
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.42, 0.16, 1.38), Vector3(0.0, 5.04, -0.08))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.18, 1.54, 0.18), Vector3(side * 0.56, 4.22, 0.48))
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.18, 1.54, 0.18), Vector3(side * 0.56, 4.22, -0.64))
		_arched_window(root, Vector3(side * 0.65, 4.34, -0.08), 0.30, 0.54, side * 90.0)
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.58, 0.92, 0.12), Vector3(0.0, 4.26, 0.52))
	PlaceholderPalette.box(root, &"window_glow", Vector3(0.40, 0.72, 0.08), Vector3(0.0, 4.22, 0.59))
	PlaceholderPalette.cylinder(root, &"window_glow", 0.20, 0.20, 0.08, Vector3(0.0, 4.58, 0.59), Vector3(90.0, 0.0, 0.0), 12)
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.06, 0.74, 0.06), Vector3(0.0, 4.24, 0.64))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.68, 0.16, 0.07), Vector3(0.0, 5.04, 0.63))
	# Crown: corner bartizans, crenellated gallery, slate pyramid roof, gold finial and pennant.
	for side_x: float in [-1.0, 1.0]:
		for side_z: float in [-1.0, 1.0]:
			var bz: float = -0.08 + side_z * 0.56
			PlaceholderPalette.cylinder(root, &"stone", 0.15, 0.12, 0.50, Vector3(side_x * 0.60, 5.34, bz), Vector3.ZERO, 8)
			PlaceholderPalette.cylinder(root, &"stone_light", 0.19, 0.19, 0.08, Vector3(side_x * 0.60, 5.60, bz), Vector3.ZERO, 8)
			PlaceholderPalette.cylinder(root, &"roof_slate", 0.03, 0.21, 0.34, Vector3(side_x * 0.60, 5.81, bz), Vector3(0.0, 45.0, 0.0), 4)
	for merlon_i: int in range(3):
		var mx2: float = -0.42 + 0.42 * float(merlon_i)
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.17, 0.22, 0.14), Vector3(mx2, 5.22, 0.56))
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.17, 0.22, 0.14), Vector3(mx2, 5.22, -0.72))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.94, 0.20, 0.90), Vector3(0.0, 5.22, -0.08))
	PlaceholderPalette.cylinder(root, &"roof_slate", 0.05, 0.86, 1.08, Vector3(0.0, 5.74, -0.08), Vector3(0.0, 45.0, 0.0), 4)
	PlaceholderPalette.torus(root, &"gold", 0.09, 0.15, Vector3(0.0, 6.26, -0.08), Vector3.ZERO, 8, 4)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.085, 0.15, Vector3(0.0, 6.33, -0.08), Vector3.ZERO, 7, 3)
	PlaceholderPalette.cylinder(root, &"gold", 0.016, 0.026, 0.42, Vector3(0.0, 6.57, -0.08), Vector3.ZERO, 6)
	BuildingVisualKit.pennant(root, "CrownPennant", Vector3(0.0, 6.50, -0.08), 0.32, 0.15, 1.0)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.035, 0.06, Vector3(0.0, 6.79, -0.08), Vector3.ZERO, 5, 2)
	return root


static func build_dock() -> Node3D:
	var root := BuildingVisualKit.root("DockBuildingModel")
	# Stone quay at the landward side.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.84, 0.28, 1.34), Vector3(-0.04, 0.14, -0.58))
	PlaceholderPalette.box(root, &"stone", Vector3(2.84, 0.08, 0.24), Vector3(-0.04, 0.32, -0.98))
	# Plank pier reaching out over the water, laid across two stringers.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.14, 0.14, 1.30), Vector3(side * 0.62, 0.33, 0.66))
	for plank_i: int in range(7):
		var pz: float = 0.06 + 0.197 * float(plank_i)
		var mat: StringName = &"plank_light" if plank_i % 2 == 0 else &"plank"
		PlaceholderPalette.box(root, mat, Vector3(1.56, 0.075, 0.185), Vector3(0.0, 0.44, pz))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.62, 0.09, 0.10), Vector3(0.0, 0.38, 1.28))
	for pile_z: float in [0.16, 0.68, 1.24]:
		for side: float in [-1.0, 1.0]:
			PlaceholderPalette.cylinder(root, &"wood_dark", 0.075, 0.085, 0.58, Vector3(side * 0.68, 0.29, pile_z), Vector3.ZERO, 8)
			PlaceholderPalette.torus(root, &"rope", 0.072, 0.105, Vector3(side * 0.68, 0.50, pile_z), Vector3.ZERO, 8, 3)
			PlaceholderPalette.cylinder(root, &"log_end", 0.06, 0.06, 0.03, Vector3(side * 0.68, 0.59, pile_z), Vector3.ZERO, 8)
	# Shore boathouse: pale plank walls, stone base, timber frame and front boat-bay door.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.40, 0.22, 1.10), Vector3(-0.66, 0.40, -0.68))
	PlaceholderPalette.box(root, &"plank_light", Vector3(1.32, 1.36, 1.02), Vector3(-0.66, 1.19, -0.68))
	for seam_y: float in [0.78, 1.16, 1.56]:
		PlaceholderPalette.box(root, &"plank", Vector3(1.335, 0.035, 1.035), Vector3(-0.66, seam_y, -0.68))
	for side: float in [-1.0, 1.0]:
		for post_z: float in [-1.17, -0.19]:
			PlaceholderPalette.box(root, &"wood_dark", Vector3(0.11, 1.38, 0.11), Vector3(-0.66 + side * 0.63, 1.19, post_z))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 0.10, 1.10), Vector3(-0.66 + side * 0.64, 1.84, -0.68))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.42, 0.11, 0.12), Vector3(-0.66, 1.84, -0.16))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.80, 1.12, 0.08), Vector3(-0.66, 1.06, -0.155))
	PlaceholderPalette.box(root, &"wood", Vector3(0.68, 1.02, 0.06), Vector3(-0.66, 1.05, -0.13))
	for leaf_x: float in [-0.66, -0.84, -0.48]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.035, 1.0, 0.03), Vector3(leaf_x, 1.05, -0.095))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.74, 0.10, 0.05), Vector3(-0.66, 1.60, -0.095))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.70, 0.06, 0.035), Vector3(-0.66, 0.70, -0.095))
	# Teal gable roof with ridge beam, bargeboards and a glowing harbour lantern cupola.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"roof_teal", Vector3(1.16, 0.10, 1.10), Vector3(-0.66 + side * 0.44, 2.10, -0.68), Vector3(0.0, 0.0, side * -40.0))
		PlaceholderPalette.prism(root, &"plank_light", Vector3(1.32, 0.60, 0.08), Vector3(-0.66, 2.12, -0.155))
		BuildingVisualKit.beam(root, &"wood_dark", Vector3(-0.66, 2.44, -0.13), Vector3(-0.66 + side * 0.78, 1.84, -0.13), 0.09, 0.15, "BargeBoard")
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.13, 0.11, 1.10), Vector3(-0.66, 2.45, -0.68))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.09, 0.80, 0.08), Vector3(-0.66, 2.12, -0.14))
	BuildingVisualKit.window(root, Vector3(-0.66, 2.06, -0.11), 0.32, 0.30, 0.0, true, &"wood_dark")
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.36, 0.08, 0.36), Vector3(-0.66, 2.53, -0.68))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.06, 0.34, 0.06), Vector3(-0.66 + side * 0.16, 2.72, -0.68 + side * 0.16))
	PlaceholderPalette.box(root, &"window_glow", Vector3(0.26, 0.28, 0.26), Vector3(-0.66, 2.73, -0.68))
	PlaceholderPalette.cylinder(root, &"roof_teal", 0.02, 0.31, 0.30, Vector3(-0.66, 3.02, -0.68), Vector3(0.0, 45.0, 0.0), 4)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.06, 0.11, Vector3(-0.66, 3.20, -0.68), Vector3.ZERO, 6, 3)
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.024, 0.03, 0.72, Vector3(-0.66, 3.24, -0.68), Vector3.ZERO, 6)
	BuildingVisualKit.pennant(root, "Banner", Vector3(-0.66, 3.44, -0.68), 0.40, 0.22, 1.0)
	# Hoist crane on the quay edge swinging a rope net of fish over the pier.
	var crane := PlaceholderPalette.group(root, "Crane", Vector3.ZERO)
	PlaceholderPalette.box(crane, &"stone", Vector3(0.42, 0.22, 0.42), Vector3(0.72, 0.41, 0.02))
	PlaceholderPalette.box(crane, &"wood_dark", Vector3(0.15, 2.28, 0.15), Vector3(0.72, 1.42, 0.02))
	for band_y: float in [0.86, 1.62, 2.30]:
		PlaceholderPalette.torus(crane, &"iron_dark", 0.085, 0.125, Vector3(0.72, band_y, 0.02), Vector3.ZERO, 8, 4)
	BuildingVisualKit.beam(crane, &"wood_dark", Vector3(0.72, 2.48, 0.02), Vector3(0.72, 2.84, 0.96), 0.12, 0.12, "CraneJib")
	BuildingVisualKit.beam(crane, &"wood", Vector3(0.72, 2.06, 0.02), Vector3(0.72, 2.74, 0.70), 0.08, 0.08, "CraneStrut")
	PlaceholderPalette.box(crane, &"iron_dark", Vector3(0.16, 0.16, 0.16), Vector3(0.72, 2.84, 0.96))
	PlaceholderPalette.cylinder(crane, &"wood_light", 0.09, 0.09, 0.32, Vector3(0.54, 0.92, 0.02), Vector3(0.0, 0.0, 90.0), 8)
	PlaceholderPalette.box(crane, &"gold", Vector3(0.055, 0.28, 0.055), Vector3(0.36, 0.92, 0.02))
	PlaceholderPalette.box(crane, &"iron_dark", Vector3(0.36, 0.14, 0.36), Vector3(0.72, 0.60, -0.10))
	PlaceholderPalette.cylinder(crane, &"rope", 0.022, 0.022, 1.92, Vector3(0.72, 1.86, 0.94), Vector3.ZERO, 5)
	PlaceholderPalette.torus(crane, &"iron_dark", 0.05, 0.09, Vector3(0.72, 0.92, 0.94), Vector3(0.0, 0.0, 90.0), 8, 4)
	PlaceholderPalette.sphere(crane, &"rope", 0.17, 0.34, Vector3(0.72, 0.60, 0.94), Vector3.ZERO, 8, 4)
	PlaceholderPalette.torus(crane, &"rope", 0.15, 0.21, Vector3(0.72, 0.72, 0.94), Vector3.ZERO, 10, 4)
	for fish_i: int in range(2):
		var fish_x: float = 0.66 + 0.12 * float(fish_i)
		PlaceholderPalette.sphere(crane, &"fish_blue", 0.06, 0.16, Vector3(0.63 + 0.09 * float(fish_i), 0.58 + 0.05 * float(fish_i % 2), 1.03), Vector3(0.0, 0.0, 30.0 * float(fish_i - 1)))
	# Fishing nets draped over an A-frame rack on the right of the quay, with floats and catch.
	var nets := PlaceholderPalette.group(root, "Nets", Vector3(0.98, 0.0, -0.72))
	for side: float in [-1.0, 1.0]:
		BuildingVisualKit.beam(nets, &"wood", Vector3(side * 0.30, 0.30, -0.26), Vector3(side * 0.24, 1.16, 0.24), 0.07, 0.07, "RackLeg")
		BuildingVisualKit.beam(nets, &"wood", Vector3(side * 0.30, 0.30, 0.26), Vector3(side * 0.24, 1.16, -0.24), 0.07, 0.07, "RackLeg")
	PlaceholderPalette.cylinder(nets, &"wood_dark", 0.045, 0.045, 0.78, Vector3(0.0, 1.16, 0.0), Vector3(0.0, 0.0, 90.0), 7)
	for strand_i: int in range(4):
		var sx: float = -0.30 + 0.20 * float(strand_i)
		PlaceholderPalette.box(nets, &"rope", Vector3(0.035, 0.78, 0.035), Vector3(sx, 0.82, 0.06), Vector3(0.0, 0.0, sx * 28.0))
	for row_i: int in range(2):
		PlaceholderPalette.box(nets, &"rope", Vector3(0.76, 0.035, 0.035), Vector3(0.0, 0.60 + 0.38 * float(row_i), 0.08))
	for float_i: int in range(3):
		PlaceholderPalette.sphere(nets, &"berry_red" if float_i == 1 else &"gold", 0.055, 0.10, Vector3(-0.24 + 0.24 * float(float_i), 0.48, 0.12), Vector3.ZERO, 6, 2)
	for fish_i: int in range(3):
		PlaceholderPalette.sphere(nets, &"fish_blue", 0.05, 0.15, Vector3(-0.24 + 0.16 * float(fish_i), 0.97 - 0.04 * float(fish_i % 2), 0.14), Vector3(0.0, 0.0, 0.0), 6, 3)
	BuildingVisualKit.crate(root, Vector3(0.34, 0.32, -0.34), 0.42, 8.0)
	PlaceholderPalette.box(root, &"fish_blue", Vector3(0.36, 0.08, 0.20), Vector3(0.34, 0.77, -0.34), Vector3(0.0, 8.0, 0.0))
	PlaceholderPalette.sphere(root, &"fish_blue", 0.055, 0.15, Vector3(0.28, 0.82, -0.34), Vector3(0.0, 0.0, 70.0))
	PlaceholderPalette.sphere(root, &"fish_blue", 0.055, 0.15, Vector3(0.40, 0.82, -0.34), Vector3(0.0, 0.0, 60.0))
	BuildingVisualKit.barrel(root, Vector3(1.18, 0.28, -0.60), 0.16, 0.44)
	# Pier-end mast with the blue PierBanner, a lantern post and coiled rope.
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.032, 0.042, 1.58, Vector3(-0.70, 1.22, 1.20), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.055, 0.10, Vector3(-0.70, 2.04, 1.20), Vector3.ZERO, 6, 3)
	BuildingVisualKit.pennant(root, "PierBanner", Vector3(-0.70, 1.82, 1.20), 0.44, 0.24, 1.0)
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.26, 0.05, 0.05), Vector3(-0.57, 1.42, 1.20))
	PlaceholderPalette.box(root, &"rope", Vector3(0.022, 0.12, 0.022), Vector3(-0.46, 1.34, 1.20))
	PlaceholderPalette.box(root, &"window_glow", Vector3(0.13, 0.17, 0.13), Vector3(-0.46, 1.20, 1.20))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.17, 0.045, 0.17), Vector3(-0.46, 1.30, 1.20))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.13, 0.04, 0.13), Vector3(-0.46, 1.10, 1.20))
	PlaceholderPalette.torus(root, &"rope", 0.10, 0.18, Vector3(-0.30, 0.51, 1.02), Vector3.ZERO, 10, 4)
	BuildingVisualKit.barrel(root, Vector3(0.30, 0.48, 0.84), 0.13, 0.36)
	return root
