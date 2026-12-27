class_name NationCaravanseraiVisuals
extends RefCounted
## Caravanserai (Dunescar): sandstone courtyard inn with striped teal awning,
## ribbed teal dome and crescent finial, corner minaret, hanging lanterns,
## clay jars and team-blue pennants. Primitives only, grounded, front +Z.


static func build() -> Node3D:
	var root: Node3D = CharacterModelFactory._new_root("CaravanseraiBuildingModel")
	# Sandstone plinth, paved deck and front step.
	PlaceholderPalette.box(root, &"sand_dark", Vector3(2.90, 0.18, 2.78), Vector3(0.0, 0.09, 0.0))
	PlaceholderPalette.box(root, &"sand", Vector3(2.74, 0.06, 2.62), Vector3(0.0, 0.21, 0.0))
	PlaceholderPalette.box(root, &"sand_dark", Vector3(1.20, 0.10, 0.26), Vector3(0.0, 0.05, 1.36))
	# Warm sandstone inn block with plaster banding, gold cornice and parapet.
	PlaceholderPalette.box(root, &"sand_dark", Vector3(2.40, 1.94, 1.56), Vector3(0.0, 1.21, -0.46))
	PlaceholderPalette.box(root, &"sand", Vector3(2.46, 0.26, 1.62), Vector3(0.0, 0.39, -0.46))
	PlaceholderPalette.box(root, &"plaster_dark", Vector3(2.44, 0.12, 1.60), Vector3(0.0, 1.32, -0.46))
	PlaceholderPalette.box(root, &"gold", Vector3(2.46, 0.08, 1.62), Vector3(0.0, 2.12, -0.46))
	PlaceholderPalette.box(root, &"sand", Vector3(2.44, 0.16, 1.60), Vector3(0.0, 2.24, -0.46))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"sand", Vector3(0.28, 2.12, 0.28), Vector3(side * 1.10, 1.30, 0.22))
		PlaceholderPalette.box(root, &"gold", Vector3(0.33, 0.10, 0.33), Vector3(side * 1.10, 2.40, 0.22))
		for merlon_i: int in range(2):
			PlaceholderPalette.box(root, &"sand", Vector3(0.24, 0.20, 0.20), Vector3(side * (0.28 + 0.52 * float(merlon_i)), 2.42, -0.18))
	# Arched upper-floor windows with gold frames and deep-teal shutters.
	for win: Array in [[-1.0, -0.20, 0.0], [1.0, -0.20, 0.0], [0.0, 0.30, 0.0]]:
		var wx: float = float(win[0]) * 1.21 if float(win[0]) != 0.0 else 0.64
		var wz: float = float(win[1])
		var side_sign: float = float(win[0])
		if side_sign != 0.0:
			PlaceholderPalette.box(root, &"gold", Vector3(0.06, 0.62, 0.40), Vector3(side_sign * 1.21, 1.76, wz))
			PlaceholderPalette.box(root, &"window_glow", Vector3(0.05, 0.48, 0.28), Vector3(side_sign * 1.235, 1.74, wz))
			PlaceholderPalette.prism(root, &"window_glow", Vector3(0.05, 0.20, 0.28), Vector3(side_sign * 1.235, 2.07, wz))
			PlaceholderPalette.box(root, &"deep_teal", Vector3(0.055, 0.62, 0.11), Vector3(side_sign * 1.24, 1.76, wz - 0.27))
			PlaceholderPalette.box(root, &"deep_teal", Vector3(0.055, 0.62, 0.11), Vector3(side_sign * 1.24, 1.76, wz + 0.27))
		else:
			PlaceholderPalette.box(root, &"gold", Vector3(0.34, 0.56, 0.06), Vector3(wx, 1.78, 0.335))
			PlaceholderPalette.box(root, &"window_glow", Vector3(0.22, 0.42, 0.05), Vector3(wx, 1.76, 0.36))
			PlaceholderPalette.prism(root, &"window_glow", Vector3(0.22, 0.16, 0.05), Vector3(wx, 2.04, 0.36))
			PlaceholderPalette.box(root, &"gold_dark", Vector3(0.04, 0.44, 0.05), Vector3(wx, 1.78, 0.375))
	# Arched teal inn door with gold frame, team-blue panel and sun ring.
	var door: Node3D = PlaceholderPalette.group(root, "InnDoor", Vector3(0.0, 0.24, 0.34))
	PlaceholderPalette.box(door, &"gold", Vector3(0.98, 1.34, 0.10), Vector3(0.0, 0.67, 0.0))
	PlaceholderPalette.prism(door, &"gold", Vector3(0.98, 0.38, 0.10), Vector3(0.0, 1.53, 0.0))
	PlaceholderPalette.box(door, &"deep_teal", Vector3(0.78, 1.20, 0.055), Vector3(0.0, 0.62, 0.06))
	PlaceholderPalette.prism(door, &"deep_teal", Vector3(0.78, 0.30, 0.055), Vector3(0.0, 1.37, 0.06))
	PlaceholderPalette.box(door, &"team_blue", Vector3(0.34, 0.86, 0.05), Vector3(0.0, 0.54, 0.085))
	PlaceholderPalette.box(door, &"team_blue_light", Vector3(0.09, 0.76, 0.05), Vector3(0.0, 0.54, 0.09))
	PlaceholderPalette.torus(door, &"gold_bright", 0.055, 0.095, Vector3(0.0, 0.70, 0.115), Vector3(90.0, 0.0, 0.0), 10, 4)
	for stud: Array in [[-0.28, 0.92], [0.28, 0.92]]:
		PlaceholderPalette.sphere(door, &"gold_bright", 0.045, 0.075, Vector3(float(stud[0]), float(stud[1]), 0.095), Vector3.ZERO, 5, 2)
	# Paved courtyard with a team-blue runner carpet and gold end bars.
	PlaceholderPalette.box(root, &"plaster", Vector3(1.80, 0.04, 0.92), Vector3(0.0, 0.26, 0.80))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.42, 0.035, 0.84), Vector3(0.0, 0.295, 0.80))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.11, 0.04, 0.78), Vector3(0.0, 0.30, 0.80))
	PlaceholderPalette.box(root, &"gold", Vector3(0.46, 0.035, 0.055), Vector3(0.0, 0.30, 1.20))
	PlaceholderPalette.box(root, &"gold", Vector3(0.46, 0.035, 0.055), Vector3(0.0, 0.30, 0.40))
	# Courtyard wing walls with deep-teal niches and glowing wall lamps.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"sand_dark", Vector3(0.36, 1.24, 0.86), Vector3(side * 1.22, 0.86, 0.72))
		PlaceholderPalette.box(root, &"sand", Vector3(0.42, 0.10, 0.92), Vector3(side * 1.22, 1.53, 0.72))
		PlaceholderPalette.box(root, &"deep_teal", Vector3(0.05, 0.84, 0.42), Vector3(side * 1.03, 0.82, 0.72))
		PlaceholderPalette.box(root, &"gold", Vector3(0.06, 0.09, 0.52), Vector3(side * 1.035, 1.30, 0.72))
		PlaceholderPalette.box(root, &"gold", Vector3(0.06, 0.08, 0.52), Vector3(side * 1.035, 0.34, 0.72))
		PlaceholderPalette.box(root, &"deep_teal", Vector3(0.06, 0.30, 0.08), Vector3(side * 1.07, 0.84, 0.72))
		PlaceholderPalette.sphere(root, &"window_glow", 0.075, 0.12, Vector3(side * 1.07, 1.14, 1.02), Vector3.ZERO, 6, 3)
		PlaceholderPalette.box(root, &"sand", Vector3(0.20, 0.16, 0.20), Vector3(side * 1.22, 1.66, 0.50))
		PlaceholderPalette.box(root, &"deep_teal", Vector3(0.04, 0.56, 0.34), Vector3(side * 1.405, 0.88, 0.72))
		PlaceholderPalette.prism(root, &"deep_teal", Vector3(0.34, 0.20, 0.04), Vector3(side * 1.405, 1.25, 0.72), Vector3(0.0, 90.0, 0.0))
		PlaceholderPalette.box(root, &"gold", Vector3(0.05, 0.07, 0.42), Vector3(side * 1.405, 0.56, 0.72))
	# Striped teal-and-canvas awning on four sandstone posts with gold fringe.
	var awning: Node3D = PlaceholderPalette.group(root, "StripedAwning", Vector3.ZERO)
	for post_x: float in [-0.88, 0.88]:
		for post_z: float in [0.48, 1.10]:
			PlaceholderPalette.cylinder(awning, &"sand_dark", 0.065, 0.085, 1.44, Vector3(post_x, 0.96, post_z), Vector3.ZERO, 8)
			PlaceholderPalette.sphere(awning, &"gold", 0.08, 0.12, Vector3(post_x, 1.70, post_z), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(awning, &"wood_dark", Vector3(1.94, 0.09, 0.09), Vector3(0.0, 1.66, 1.10))
	PlaceholderPalette.box(awning, &"wood_dark", Vector3(1.94, 0.09, 0.09), Vector3(0.0, 1.66, 0.48))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(awning, &"wood_dark", Vector3(0.09, 0.09, 0.70), Vector3(side * 0.88, 1.72, 0.79))
	for stripe_i: int in range(6):
		var stripe_x: float = -0.75 + 0.30 * float(stripe_i)
		var stripe_mat: StringName = &"deep_teal" if stripe_i % 2 == 0 else &"canvas"
		PlaceholderPalette.box(awning, stripe_mat, Vector3(0.30, 0.05, 0.68), Vector3(stripe_x, 1.80, 0.79), Vector3(12.0, 0.0, 0.0))
		PlaceholderPalette.prism(awning, stripe_mat, Vector3(0.30, 0.18, 0.05), Vector3(stripe_x, 1.64, 1.13), Vector3(0.0, 0.0, 180.0))
		PlaceholderPalette.box(awning, &"gold", Vector3(0.30, 0.045, 0.06), Vector3(stripe_x, 1.55, 1.13))
	# Hanging gold courtyard lanterns on the awning front beam.
	var lanterns: Node3D = PlaceholderPalette.group(root, "CourtyardLanterns", Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		var lx: float = side * 0.58
		PlaceholderPalette.box(lanterns, &"iron_dark", Vector3(0.025, 0.20, 0.025), Vector3(lx, 1.54, 1.10))
		PlaceholderPalette.box(lanterns, &"gold", Vector3(0.21, 0.055, 0.21), Vector3(lx, 1.43, 1.10))
		PlaceholderPalette.box(lanterns, &"window_glow", Vector3(0.14, 0.22, 0.14), Vector3(lx, 1.30, 1.10))
		PlaceholderPalette.box(lanterns, &"gold", Vector3(0.18, 0.05, 0.18), Vector3(lx, 1.18, 1.10))
	# Ribbed teal dome on a sandstone drum with gold ribs and crescent finial.
	PlaceholderPalette.cylinder(root, &"sand", 0.60, 0.70, 0.54, Vector3(0.0, 2.48, -0.46), Vector3.ZERO, 12)
	PlaceholderPalette.torus(root, &"gold", 0.64, 0.74, Vector3(0.0, 2.73, -0.46), Vector3.ZERO, 16, 4)
	PlaceholderPalette.sphere(root, &"roof_teal", 0.66, 1.10, Vector3(0.0, 3.28, -0.46), Vector3.ZERO, 14, 7)
	for rib_deg: float in [0.0, 45.0, 90.0, 135.0]:
		var rib: MeshInstance3D = PlaceholderPalette.torus(root, &"gold", 0.625, 0.70, Vector3(0.0, 3.28, -0.46), Vector3(90.0, rib_deg, 0.0), 18, 4)
		rib.scale = Vector3(1.0, 0.833, 1.0)
	PlaceholderPalette.cylinder(root, &"gold_bright", 0.03, 0.06, 0.46, Vector3(0.0, 3.98, -0.46), Vector3.ZERO, 8)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.09, 0.15, Vector3(0.0, 4.14, -0.46), Vector3.ZERO, 7, 3)
	PlaceholderPalette.torus(root, &"gold_bright", 0.085, 0.14, Vector3(0.0, 4.28, -0.46), Vector3(90.0, 0.0, 0.0), 10, 4)
	PlaceholderPalette.prism(root, &"gold_bright", Vector3(0.10, 0.22, 0.07), Vector3(0.0, 4.42, -0.46))
	# Slender corner minaret with balcony, teal cap and gold finial.
	PlaceholderPalette.cylinder(root, &"sand_dark", 0.20, 0.28, 2.66, Vector3(1.02, 1.56, -1.04), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"sand", 0.32, 0.34, 0.20, Vector3(1.02, 2.74, -1.04), Vector3.ZERO, 8)
	PlaceholderPalette.torus(root, &"gold", 0.25, 0.33, Vector3(1.02, 2.86, -1.04), Vector3.ZERO, 10, 4)
	PlaceholderPalette.cylinder(root, &"sand", 0.155, 0.215, 1.06, Vector3(1.02, 3.42, -1.04), Vector3.ZERO, 8)
	PlaceholderPalette.box(root, &"window_glow", Vector3(0.15, 0.28, 0.05), Vector3(1.02, 3.42, -0.81))
	PlaceholderPalette.torus(root, &"gold", 0.16, 0.24, Vector3(1.02, 3.97, -1.04), Vector3.ZERO, 10, 4)
	PlaceholderPalette.sphere(root, &"roof_teal", 0.24, 0.44, Vector3(1.02, 4.19, -1.04), Vector3.ZERO, 9, 4)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.055, 0.09, Vector3(1.02, 4.43, -1.04), Vector3.ZERO, 6, 3)
	PlaceholderPalette.prism(root, &"gold_bright", Vector3(0.085, 0.20, 0.06), Vector3(1.02, 4.53, -1.04))
	# Clay jars with amber lids and fruit in the courtyard corners.
	for jar: Array in [[Vector3(-0.62, 0.28, 0.42), &"roof_rust"], [Vector3(0.64, 0.28, 0.42), &"roof_rust"], [Vector3(0.56, 0.28, 0.36), &"bronze"]]:
		var jar_pos: Vector3 = jar[0]
		PlaceholderPalette.cylinder(root, jar[1] as StringName, 0.075, 0.13, 0.32, jar_pos + Vector3(0.0, 0.12, 0.0), Vector3.ZERO, 8)
		PlaceholderPalette.torus(root, &"gold", 0.065, 0.10, jar_pos + Vector3(0.0, 0.27, 0.0), Vector3.ZERO, 8, 4)
	PlaceholderPalette.sphere(root, &"amber", 0.075, 0.11, Vector3(-0.54, 0.40, 0.48), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"leaf_green", 0.065, 0.10, Vector3(-0.46, 0.38, 0.44), Vector3.ZERO, 6, 3)
	# Twin team-blue pennants on poles above the courtyard wings.
	var banners: Node3D = PlaceholderPalette.group(root, "InnBanner", Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		var pole_x: float = side * 1.24
		PlaceholderPalette.cylinder(banners, &"wood_dark", 0.035, 0.048, 1.62, Vector3(pole_x, 2.36, 0.78), Vector3.ZERO, 7)
		PlaceholderPalette.sphere(banners, &"gold_bright", 0.07, 0.11, Vector3(pole_x, 3.20, 0.78), Vector3.ZERO, 6, 3)
		PlaceholderPalette.box(banners, &"team_blue", Vector3(0.42, 0.30, 0.035), Vector3(pole_x - side * 0.25, 2.90, 0.80))
		PlaceholderPalette.box(banners, &"gold_bright", Vector3(0.11, 0.11, 0.04), Vector3(pole_x - side * 0.25, 2.91, 0.805), Vector3(0.0, 0.0, 45.0))
		PlaceholderPalette.box(banners, &"team_blue_light", Vector3(0.05, 0.05, 0.045), Vector3(pole_x - side * 0.25, 2.91, 0.81), Vector3(0.0, 0.0, 45.0))
		PlaceholderPalette.prism(banners, &"team_blue_dark", Vector3(0.42, 0.18, 0.035), Vector3(pole_x - side * 0.25, 2.67, 0.80), Vector3(0.0, 0.0, 180.0))
	return root
