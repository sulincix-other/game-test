class_name BuildingWave2ModelsA
extends RefCounted
## Wave-2 building visual pass, part A: Farm and Mill.
## Primitive-only trees, base on y = 0, front facing +Z.

static func _wheat_tuft(parent: Node3D, pos: Vector3, scale_f: float = 1.0) -> void:
	for stalk_i: int in range(3):
		var off := Vector3(cos(TAU * float(stalk_i) / 3.0) * 0.05, 0.0, sin(TAU * float(stalk_i) / 3.0) * 0.05) * scale_f
		PlaceholderPalette.box(parent, &"hay", Vector3(0.05, 0.54, 0.05) * scale_f, pos + off + Vector3(0.0, 0.27 * scale_f, 0.0), Vector3(8.0 * float(stalk_i - 1), 0.0, 8.0 * float(stalk_i - 1)))
		PlaceholderPalette.sphere(parent, &"gold_ore", 0.062 * scale_f, 0.20 * scale_f, pos + off + Vector3(0.02 * float(stalk_i - 1), 0.60 * scale_f, 0.0), Vector3(0.0, 0.0, 10.0 * float(stalk_i - 1)), 6, 3)


static func build_farm() -> Node3D:
	var root := BuildingVisualKit.root("FarmBuildingModel")
	# Grass plot with a sandy farmyard path.
	PlaceholderPalette.box(root, &"moss", Vector3(2.72, 0.10, 2.62), Vector3(0.0, 0.05, 0.0))
	PlaceholderPalette.box(root, &"stone", Vector3(0.32, 0.045, 0.20), Vector3(-0.14, 0.12, 0.80))
	PlaceholderPalette.box(root, &"stone", Vector3(0.30, 0.045, 0.19), Vector3(-0.08, 0.12, 1.00))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.26, 0.04, 0.16), Vector3(-0.02, 0.12, 1.17))
	# Red gambrel barn with cream trim, hayloft, double doors and weathervane.
	var barn := PlaceholderPalette.group(root, "Barn", Vector3(0.54, 0.10, -0.40))
	PlaceholderPalette.box(barn, &"crimson", Vector3(1.26, 1.18, 1.14), Vector3(0.0, 0.59, 0.0))
	PlaceholderPalette.box(barn, &"stone_dark", Vector3(1.34, 0.18, 1.22), Vector3(0.0, 0.09, 0.0))
	for side: float in [-1.0, 1.0]:
		for corner_z: float in [-0.54, 0.54]:
			PlaceholderPalette.box(barn, &"cloth_cream", Vector3(0.095, 1.18, 0.095), Vector3(side * 0.60, 0.60, corner_z))
		PlaceholderPalette.box(barn, &"cloth_cream", Vector3(0.075, 0.075, 1.18), Vector3(side * 0.585, 1.17, 0.0))
	# Gambrel roof: two flared slopes plus a red gable prism with cream bargeboards.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(barn, &"roof_red", Vector3(0.86, 0.10, 1.30), Vector3(side * 0.45, 1.44, 0.0), Vector3(0.0, 0.0, side * -58.0))
		PlaceholderPalette.box(barn, &"cloth_cream", Vector3(0.07, 0.07, 1.32), Vector3(side * 0.67, 1.09, 0.0))
	PlaceholderPalette.prism(barn, &"roof_red", Vector3(0.76, 0.56, 1.26), Vector3(0.0, 1.86, 0.0))
	PlaceholderPalette.prism(barn, &"crimson", Vector3(0.62, 0.44, 0.06), Vector3(0.0, 1.80, 0.64))
	PlaceholderPalette.box(barn, &"roof_red", Vector3(0.14, 0.11, 1.34), Vector3(0.0, 2.16, 0.0))
	# Glowing gable window with blue shutters above the main doors.
	BuildingVisualKit.window(barn, Vector3(0.0, 1.72, 0.675), 0.26, 0.34, 0.0, true, &"wood_dark")
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(barn, &"team_blue", Vector3(0.09, 0.38, 0.045), Vector3(side * 0.21, 1.72, 0.69))
	# Double barn doors with cream cross-braces and iron strap hinges.
	PlaceholderPalette.box(barn, &"wood_dark", Vector3(0.86, 0.98, 0.09), Vector3(-0.12, 0.58, 0.575))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(barn, &"wood", Vector3(0.38, 0.88, 0.06), Vector3(-0.12 + side * 0.20, 0.58, 0.61))
		PlaceholderPalette.box(barn, &"cloth_cream", Vector3(0.42, 0.065, 0.035), Vector3(-0.12 + side * 0.20, 0.88, 0.64))
		PlaceholderPalette.box(barn, &"iron_dark", Vector3(0.40, 0.07, 0.035), Vector3(-0.12 + side * 0.20, 0.32, 0.64))
		PlaceholderPalette.box(barn, &"cloth_cream", Vector3(0.055, 0.82, 0.035), Vector3(-0.12 + side * 0.20, 0.58, 0.64), Vector3(0.0, 0.0, side * 34.0))
	PlaceholderPalette.box(barn, &"cloth_cream", Vector3(0.06, 0.96, 0.10), Vector3(-0.12, 0.58, 0.60))
	PlaceholderPalette.torus(barn, &"gold", 0.04, 0.075, Vector3(0.01, 0.56, 0.655), Vector3(90.0, 0.0, 0.0), 8, 4)
	# Hay bale stacked against the right barn wall.
	PlaceholderPalette.box(barn, &"hay", Vector3(0.32, 0.36, 0.46), Vector3(0.50, 0.18, 0.30))
	PlaceholderPalette.box(barn, &"rope", Vector3(0.33, 0.05, 0.47), Vector3(0.50, 0.20, 0.30))
	PlaceholderPalette.box(barn, &"rope", Vector3(0.33, 0.05, 0.47), Vector3(0.50, 0.32, 0.30))
	# Weathervane: mast, blue pennant, gold cockerel arrow and finial.
	PlaceholderPalette.cylinder(barn, &"iron_dark", 0.022, 0.03, 0.64, Vector3(0.0, 2.50, 0.0), Vector3.ZERO, 6)
	BuildingVisualKit.pennant(barn, "BarnPennant", Vector3(0.0, 2.70, 0.0), 0.28, 0.14, 1.0)
	PlaceholderPalette.box(barn, &"gold_bright", Vector3(0.36, 0.045, 0.035), Vector3(0.0, 2.82, 0.0))
	PlaceholderPalette.prism(barn, &"gold_bright", Vector3(0.12, 0.16, 0.035), Vector3(0.19, 2.82, 0.0), Vector3(0.0, 0.0, -90.0))
	PlaceholderPalette.sphere(barn, &"gold_bright", 0.045, 0.085, Vector3(0.0, 2.37, 0.0), Vector3.ZERO, 6, 3)
	# Round stone silo with iron bands, red cone cap, gold finial and team-blue ribbon.
	var silo := PlaceholderPalette.group(root, "Silo", Vector3(-0.80, 0.10, -0.56))
	PlaceholderPalette.cylinder(silo, &"stone_dark", 0.37, 0.40, 0.22, Vector3(0.0, 0.11, 0.0), Vector3.ZERO, 12)
	PlaceholderPalette.cylinder(silo, &"stone", 0.33, 0.36, 1.46, Vector3(0.0, 0.95, 0.0), Vector3.ZERO, 12)
	for band_y: float in [0.42, 0.86, 1.30]:
		PlaceholderPalette.cylinder(silo, &"stone_light", 0.345, 0.365, 0.07, Vector3(0.0, band_y, 0.0), Vector3.ZERO, 12)
	PlaceholderPalette.cylinder(silo, &"team_blue", 0.35, 0.375, 0.11, Vector3(0.0, 1.62, 0.0), Vector3.ZERO, 12)
	PlaceholderPalette.cylinder(silo, &"roof_red", 0.03, 0.42, 0.50, Vector3(0.0, 1.94, 0.0), Vector3.ZERO, 12)
	PlaceholderPalette.sphere(silo, &"gold_bright", 0.06, 0.11, Vector3(0.0, 2.22, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(silo, &"wood_dark", Vector3(0.24, 0.42, 0.08), Vector3(0.24, 0.34, 0.24), Vector3(0.0, 42.0, 0.0))
	# Tilled wheat field with golden grain heads and a row of green cabbages.
	PlaceholderPalette.box(root, &"bark", Vector3(0.98, 0.09, 0.82), Vector3(-0.86, 0.145, 0.62))
	for furrow_i: int in range(3):
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.88, 0.04, 0.075), Vector3(-0.86, 0.195, 0.34 + 0.27 * float(furrow_i)))
	for tuft_i: int in range(3):
		_wheat_tuft(root, Vector3(-1.10 + 0.24 * float(tuft_i), 0.19, 0.34), 0.66)
	for tuft_x: float in [-1.10, -0.62]:
		_wheat_tuft(root, Vector3(tuft_x, 0.19, 0.90), 0.66)
	for cabbage_i: int in range(2):
		var cx: float = -0.60 + 0.26 * float(cabbage_i)
		PlaceholderPalette.sphere(root, &"leaf_dark", 0.10, 0.13, Vector3(cx, 0.18, 1.08), Vector3.ZERO, 7, 2)
		PlaceholderPalette.sphere(root, &"leaf_green", 0.07, 0.14, Vector3(cx, 0.21, 1.08), Vector3.ZERO, 6, 3)
	# Scarecrow in a blue tunic with straw hands, rope belt and a straw hat.
	var crow := PlaceholderPalette.group(root, "Scarecrow", Vector3(-0.86, 0.19, 0.62), Vector3(0.0, 0.0, 0.0))
	PlaceholderPalette.box(crow, &"wood_dark", Vector3(0.085, 1.20, 0.085), Vector3(0.0, 0.60, 0.0))
	PlaceholderPalette.box(crow, &"wood", Vector3(0.82, 0.07, 0.07), Vector3(0.0, 0.88, 0.0), Vector3(0.0, 0.0, 4.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(crow, &"hay", Vector3(0.13, 0.13, 0.13), Vector3(side * 0.41, 0.89, 0.0))
		PlaceholderPalette.prism(crow, &"hay", Vector3(0.11, 0.20, 0.11), Vector3(side * 0.475, 0.86, 0.0), Vector3(0.0, 0.0, -90.0 * side))
	PlaceholderPalette.box(crow, &"team_blue", Vector3(0.44, 0.42, 0.17), Vector3(0.0, 0.86, 0.0))
	PlaceholderPalette.box(crow, &"team_blue_dark", Vector3(0.12, 0.40, 0.18), Vector3(0.16, 0.86, 0.0))
	PlaceholderPalette.box(crow, &"canvas", Vector3(0.13, 0.13, 0.185), Vector3(-0.10, 0.80, 0.0), Vector3(0.0, 0.0, 14.0))
	PlaceholderPalette.box(crow, &"rope", Vector3(0.46, 0.055, 0.19), Vector3(0.0, 0.68, 0.0))
	for fringe_i: int in range(3):
		PlaceholderPalette.prism(crow, &"hay", Vector3(0.10, 0.20, 0.09), Vector3(-0.14 + 0.14 * float(fringe_i), 0.60, 0.0), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.sphere(crow, &"canvas", 0.15, 0.30, Vector3(0.0, 1.24, 0.0), Vector3.ZERO, 8, 4)
	PlaceholderPalette.box(crow, &"soot", Vector3(0.045, 0.045, 0.04), Vector3(-0.055, 1.27, 0.15))
	PlaceholderPalette.box(crow, &"soot", Vector3(0.045, 0.045, 0.04), Vector3(0.055, 1.27, 0.15))
	PlaceholderPalette.box(crow, &"cloth_cream", Vector3(0.16, 0.035, 0.04), Vector3(0.0, 1.19, 0.15))
	PlaceholderPalette.cylinder(crow, &"thatch", 0.27, 0.27, 0.045, Vector3(0.0, 1.38, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.cylinder(crow, &"thatch", 0.05, 0.15, 0.20, Vector3(0.0, 1.49, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(crow, &"team_blue", 0.152, 0.165, 0.055, Vector3(0.0, 1.41, 0.0), Vector3.ZERO, 10)
	# Hay bale and short fence at the front corners.
	var bale := PlaceholderPalette.group(root, "HayBale", Vector3(1.04, 0.10, 0.04), Vector3(0.0, 18.0, 0.0))
	PlaceholderPalette.box(bale, &"hay", Vector3(0.52, 0.34, 0.36), Vector3(0.0, 0.17, 0.0))
	for twine_x: float in [-0.15, 0.15]:
		PlaceholderPalette.box(bale, &"rope", Vector3(0.035, 0.35, 0.37), Vector3(twine_x, 0.17, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.08, 0.48, 0.08), Vector3(-1.26, 0.34, 1.10))
	PlaceholderPalette.box(root, &"wood", Vector3(0.44, 0.07, 0.06), Vector3(-1.06, 0.44, 1.10), Vector3(0.0, 0.0, 4.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.08, 0.44, 0.08), Vector3(-0.84, 0.32, 1.10))
	return root


static func _mill_sail(root: Node3D, node_name: String, hub: Vector3, angle_deg: float) -> Node3D:
	var sail := PlaceholderPalette.group(root, node_name, hub, Vector3(0.0, 0.0, angle_deg))
	PlaceholderPalette.box(sail, &"wood_dark", Vector3(0.085, 1.36, 0.08), Vector3(0.0, 0.68, 0.0))
	PlaceholderPalette.box(sail, &"wood", Vector3(0.045, 1.26, 0.055), Vector3(0.29, 0.70, 0.0))
	PlaceholderPalette.box(sail, &"wood_dark", Vector3(0.32, 0.065, 0.06), Vector3(0.14, 1.30, 0.0))
	for bar_i: int in range(5):
		PlaceholderPalette.box(sail, &"wood", Vector3(0.30, 0.04, 0.055), Vector3(0.145, 0.16 + 0.27 * float(bar_i), 0.0))
	for pane_i: int in range(4):
		PlaceholderPalette.box(sail, &"canvas", Vector3(0.255, 0.225, 0.03), Vector3(0.145, 0.295 + 0.27 * float(pane_i), 0.02))
	for pane_i2: int in range(4):
		PlaceholderPalette.box(sail, &"canvas_dark", Vector3(0.045, 0.235, 0.034), Vector3(0.045, 0.295 + 0.27 * float(pane_i2), 0.022))
	PlaceholderPalette.box(sail, &"team_blue", Vector3(0.30, 0.075, 0.045), Vector3(0.145, 1.12, -0.035))
	return sail


static func build_mill() -> Node3D:
	var root := BuildingVisualKit.root("MillBuildingModel")
	# Round stone plinth and loading apron.
	PlaceholderPalette.cylinder(root, &"stone_dark", 1.00, 1.08, 0.20, Vector3(-0.22, 0.10, -0.20), Vector3.ZERO, 14)
	PlaceholderPalette.box(root, &"stone", Vector3(1.02, 0.20, 0.72), Vector3(0.74, 0.10, 0.42))
	PlaceholderPalette.box(root, &"plank_light", Vector3(0.92, 0.07, 0.62), Vector3(0.74, 0.235, 0.42))
	for seam_x: float in [0.46, 0.74, 1.02]:
		PlaceholderPalette.box(root, &"plank", Vector3(0.035, 0.075, 0.62), Vector3(seam_x, 0.24, 0.42))
	# Tapered stone tower with darker base, pale string courses and front door.
	PlaceholderPalette.cylinder(root, &"stone_dark", 0.78, 0.82, 0.46, Vector3(-0.22, 0.43, -0.20), Vector3.ZERO, 12)
	PlaceholderPalette.cylinder(root, &"stone", 0.60, 0.76, 2.56, Vector3(-0.22, 1.92, -0.20), Vector3.ZERO, 12)
	for ring_y: float in [0.72, 1.46, 2.32]:
		var ring_r: float = 0.78 - (ring_y - 0.66) * 0.061
		PlaceholderPalette.cylinder(root, &"stone_light", ring_r - 0.035, ring_r, 0.09, Vector3(-0.22, ring_y, -0.20), Vector3.ZERO, 12)
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.58, 0.74, 0.16), Vector3(-0.22, 0.70, 0.52))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.42, 0.62, 0.09), Vector3(-0.22, 0.64, 0.60))
	PlaceholderPalette.box(root, &"wood", Vector3(0.34, 0.56, 0.07), Vector3(-0.22, 0.62, 0.635))
	for strap_y: float in [0.42, 0.84]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.35, 0.055, 0.03), Vector3(-0.22, strap_y, 0.68))
	PlaceholderPalette.torus(root, &"gold", 0.04, 0.075, Vector3(-0.11, 0.62, 0.685), Vector3(90.0, 0.0, 0.0), 8, 4)
	PlaceholderPalette.box(root, &"stone", Vector3(0.66, 0.12, 0.34), Vector3(-0.22, 0.29, 0.76))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.54, 0.10, 0.22), Vector3(-0.22, 0.39, 0.62))
	# Glowing mill window above the door with blue shutters, plus a side window.
	BuildingVisualKit.window(root, Vector3(-0.22, 1.86, 0.47), 0.34, 0.44, 0.0, true, &"wood_dark")
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.11, 0.48, 0.05), Vector3(-0.22 + side * 0.265, 1.86, 0.475))
		PlaceholderPalette.box(root, &"gold", Vector3(0.12, 0.05, 0.055), Vector3(-0.22 + side * 0.265, 2.10, 0.475))
	BuildingVisualKit.window(root, Vector3(0.40, 1.42, 0.16), 0.26, 0.36, 62.0, true, &"wood_dark", "SideWindow")
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.12, 0.09, 0.30), Vector3(-0.22, 2.52, 0.40))
	# Red cap with gold finial, rod and blue pennant.
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.70, 0.74, 0.11, Vector3(-0.22, 3.18, -0.20), Vector3.ZERO, 12)
	PlaceholderPalette.cylinder(root, &"roof_red", 0.04, 0.74, 0.72, Vector3(-0.22, 3.56, -0.20), Vector3.ZERO, 12)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.085, 0.15, Vector3(-0.22, 3.98, -0.20), Vector3.ZERO, 7, 3)
	PlaceholderPalette.cylinder(root, &"gold", 0.02, 0.03, 0.52, Vector3(-0.22, 4.27, -0.20), Vector3.ZERO, 6)
	BuildingVisualKit.pennant(root, "CapPennant", Vector3(-0.22, 4.36, -0.20), 0.30, 0.15, 1.0)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.035, 0.06, Vector3(-0.22, 4.54, -0.20), Vector3.ZERO, 5, 2)
	# Four latticed canvas sails on a timber axle and gold hub in front of the cap.
	var hub := Vector3(-0.22, 3.02, 0.62)
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.12, 0.14, 0.52, Vector3(-0.22, 3.02, 0.44), Vector3(90.0, 0.0, 0.0), 8)
	PlaceholderPalette.cylinder(root, &"team_blue", 0.165, 0.165, 0.09, Vector3(hub.x, hub.y, 0.535), Vector3(90.0, 0.0, 0.0), 10)
	PlaceholderPalette.sphere(root, &"gold", 0.15, 0.30, Vector3(hub.x, hub.y, 0.635), Vector3.ZERO, 8, 4)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.07, 0.135, Vector3(hub.x, hub.y, 0.71), Vector3.ZERO, 6, 3)
	for sail_i: int in range(4):
		_mill_sail(root, "Sail%d" % sail_i, hub + Vector3(0.0, 0.0, 0.02), -22.0 + 90.0 * float(sail_i))
	# Flour sacks stacked on the loading apron and leaning against the tower.
	BuildingVisualKit.sack(root, Vector3(0.50, 0.27, 0.26), 0.16, &"canvas")
	BuildingVisualKit.sack(root, Vector3(0.82, 0.27, 0.28), 0.16, &"cloth_cream")
	BuildingVisualKit.sack(root, Vector3(0.64, 0.27, 0.54), 0.16, &"canvas")
	BuildingVisualKit.sack(root, Vector3(0.66, 0.49, 0.36), 0.145, &"cloth_cream")
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.10, 0.24, 0.03), Vector3(0.50, 0.40, 0.415), Vector3(0.0, 14.0, 0.0))
	# Millstone leaning on the apron edge beside a small barrel and a spare sack.
	PlaceholderPalette.cylinder(root, &"stone_light", 0.27, 0.27, 0.11, Vector3(1.00, 0.44, 0.74), Vector3(72.0, -24.0, 0.0), 14)
	PlaceholderPalette.cylinder(root, &"soot", 0.062, 0.062, 0.13, Vector3(1.00, 0.44, 0.74), Vector3(72.0, -24.0, 0.0), 8)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.08, 0.12, 0.38), Vector3(1.04, 0.26, 0.66), Vector3(0.0, -18.0, 0.0))
	BuildingVisualKit.barrel(root, Vector3(0.36, 0.27, 0.72), 0.125, 0.32)
	return root


static func _pelt(parent: Node3D, pos: Vector3, width: float, height: float, outer: StringName, inner: StringName, rot_y: float = 0.0) -> Node3D:
	var hide := PlaceholderPalette.group(parent, "Pelt", pos, Vector3(0.0, rot_y, 0.0))
	PlaceholderPalette.box(hide, outer, Vector3(width, height, 0.04), Vector3.ZERO)
	PlaceholderPalette.box(hide, inner, Vector3(width * 0.62, height * 0.66, 0.05), Vector3(0.0, 0.0, 0.01))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(hide, outer, Vector3(width * 0.30, height * 0.24, 0.035), Vector3(side * width * 0.46, height * 0.26, 0.0), Vector3(0.0, 0.0, side * -38.0))
	return hide


static func build_hunting_lodge() -> Node3D:
	var root := BuildingVisualKit.root("HuntingLodgeBuildingModel")
	# Mossy forest floor with mossy rocks and a stone doorstep.
	PlaceholderPalette.box(root, &"forest_dark", Vector3(2.84, 0.10, 2.54), Vector3(0.0, 0.05, 0.0))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.74, 0.12, 0.30), Vector3(-0.46, 0.16, 0.82))
	# Log cabin: timber core, stacked front log courses, log-end corners and plaster-free wood.
	PlaceholderPalette.box(root, &"wood", Vector3(1.44, 1.32, 1.12), Vector3(-0.30, 0.76, -0.36))
	for log_i: int in range(4):
		var ly: float = 0.30 + 0.31 * float(log_i)
		PlaceholderPalette.cylinder(root, &"bark", 0.135, 0.135, 1.56, Vector3(-0.30, ly, 0.235 + (0.03 if log_i % 2 == 0 else -0.03)), Vector3(0.0, 0.0, 90.0), 8)
		for side: float in [-1.0, 1.0]:
			PlaceholderPalette.cylinder(root, &"log_end", 0.10, 0.10, 0.05, Vector3(-0.30 + side * 0.76, ly, 0.255), Vector3(90.0, 0.0, 0.0), 8)
			PlaceholderPalette.cylinder(root, &"bark", 0.13, 0.13, 1.10, Vector3(-0.30 + side * 0.72, ly, -0.36), Vector3(90.0, 0.0, 0.0), 8)
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.52, 0.20, 1.18), Vector3(-0.30, 0.12, -0.36))
	# Green gable roof aligned to the gable apex, with moss patches, bargeboards and ridge pole.
	for side: float in [-1.0, 1.0]:
		var slope := PlaceholderPalette.group(root, "LodgeRoof", Vector3(-0.30 + side * 0.425, 1.88, -0.32), Vector3(0.0, 0.0, side * -46.9))
		PlaceholderPalette.box(slope, &"roof_green", Vector3(1.30, 0.12, 1.56), Vector3.ZERO)
		PlaceholderPalette.box(slope, &"moss", Vector3(0.34, 0.028, 0.20), Vector3(-0.22, 0.072, 0.44), Vector3(0.0, 10.0, 0.0))
		PlaceholderPalette.box(slope, &"moss", Vector3(0.24, 0.028, 0.16), Vector3(0.30, 0.072, -0.40), Vector3(0.0, -8.0, 0.0))
		PlaceholderPalette.box(slope, &"moss", Vector3(0.20, 0.028, 0.14), Vector3(-0.40, 0.072, -0.52), Vector3(0.0, 4.0, 0.0))
		BuildingVisualKit.beam(root, &"wood_dark", Vector3(-0.30, 2.36, 0.485), Vector3(-0.30 + side * 0.90, 1.42, 0.485), 0.09, 0.15, "BargeBoard")
		BuildingVisualKit.beam(root, &"wood_dark", Vector3(-0.30, 2.36, -1.13), Vector3(-0.30 + side * 0.90, 1.42, -1.13), 0.09, 0.15, "BargeBoard")
	PlaceholderPalette.prism(root, &"wood", Vector3(1.46, 0.86, 0.09), Vector3(-0.30, 1.85, 0.43))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 0.74, 0.08), Vector3(-0.30, 1.78, 0.47))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.13, 0.11, 1.46), Vector3(-0.30, 2.37, -0.49))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.055, 0.10, Vector3(-0.30, 2.33, -0.10), Vector3.ZERO, 6, 3)
	BuildingVisualKit.window(root, Vector3(-0.30, 1.77, 0.50), 0.26, 0.26, 0.0, true, &"wood_dark")
	# Stone chimney rising from the rear roof with soot rim and smoke.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.44, 1.42, 0.42), Vector3(-0.30, 2.57, -0.80))
	PlaceholderPalette.box(root, &"stone", Vector3(0.52, 0.12, 0.50), Vector3(-0.30, 3.32, -0.80))
	PlaceholderPalette.box(root, &"soot", Vector3(0.34, 0.08, 0.32), Vector3(-0.30, 3.40, -0.80))
	PlaceholderPalette.sphere(root, &"smoke", 0.12, 0.21, Vector3(-0.18, 3.58, -0.78), Vector3.ZERO, 6, 3)
	# Great bone antler trophy on a gold-rimmed plaque at the gable peak.
	var antlers := PlaceholderPalette.group(root, "AntlerTrophy", Vector3(-0.30, 2.14, 0.50))
	PlaceholderPalette.cylinder(antlers, &"wood_dark", 0.23, 0.23, 0.07, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 10)
	PlaceholderPalette.torus(antlers, &"gold", 0.19, 0.26, Vector3(0.0, 0.0, 0.04), Vector3(90.0, 0.0, 0.0), 10, 4)
	PlaceholderPalette.box(antlers, &"leather", Vector3(0.24, 0.28, 0.10), Vector3(0.0, 0.0, 0.07))
	PlaceholderPalette.box(antlers, &"log_end", Vector3(0.34, 0.13, 0.09), Vector3(0.0, 0.13, 0.11))
	for side: float in [-1.0, 1.0]:
		var p0 := Vector3(side * 0.09, 0.17, 0.11)
		var p1 := Vector3(side * 0.32, 0.36, 0.11)
		var p2 := Vector3(side * 0.44, 0.62, 0.11)
		var p3 := Vector3(side * 0.36, 0.86, 0.11)
		BuildingVisualKit.pole(antlers, &"log_end", p0, p1, 0.070, 7, "AntlerBeam")
		BuildingVisualKit.pole(antlers, &"log_end", p1, p2, 0.062, 7, "AntlerBeam")
		BuildingVisualKit.pole(antlers, &"log_end", p2, p3, 0.054, 7, "AntlerBeam")
		BuildingVisualKit.pole(antlers, &"log_end", p1 + Vector3(0.0, 0.02, 0.0), Vector3(side * 0.56, 0.44, 0.11), 0.050, 6, "AntlerTine")
		BuildingVisualKit.pole(antlers, &"log_end", p2 + Vector3(0.0, -0.04, 0.0), Vector3(side * 0.66, 0.68, 0.11), 0.046, 6, "AntlerTine")
		PlaceholderPalette.sphere(antlers, &"log_end", 0.064, 0.12, p3, Vector3.ZERO, 6, 3)
	# Porch overhang on two posts, plank door, bench and the hanging blue LodgeBanner.
	for post_x: float in [-1.10, 0.40]:
		PlaceholderPalette.box(root, &"stone", Vector3(0.24, 0.16, 0.24), Vector3(post_x, 0.18, 0.94))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.12, 1.34, 0.12), Vector3(post_x, 0.92, 0.94))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.72, 0.12, 0.14), Vector3(-0.35, 1.60, 0.94))
	var porch_roof := PlaceholderPalette.group(root, "PorchRoof", Vector3(-0.35, 1.68, 0.82), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(porch_roof, &"roof_green", Vector3(1.72, 0.08, 0.58), Vector3.ZERO)
	for rib_x: float in [-0.62, 0.62]:
		PlaceholderPalette.box(porch_roof, &"wood_dark", Vector3(0.06, 0.05, 0.60), Vector3(rib_x, 0.055, 0.0))
	BuildingVisualKit.banner(root, "LodgeBanner", Vector3(-0.88, 1.22, 0.99), 0.28, 0.60)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.56, 1.20, 0.10), Vector3(-0.46, 0.80, 0.545))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.44, 1.10, 0.08), Vector3(-0.46, 0.79, 0.575))
	for plank_x: float in [-0.56, -0.36]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.025, 1.06, 0.025), Vector3(plank_x, 0.79, 0.62))
	for strap_y: float in [0.48, 1.06]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.44, 0.06, 0.03), Vector3(-0.46, strap_y, 0.62))
	PlaceholderPalette.torus(root, &"gold", 0.045, 0.082, Vector3(-0.29, 0.78, 0.635), Vector3(90.0, 0.0, 0.0), 8, 4)
	# Bow rack mounted beside the door, holding two recurve bows with blue grips.
	var bows := PlaceholderPalette.group(root, "BowRack", Vector3(0.07, 1.02, 0.55))
	PlaceholderPalette.box(bows, &"wood_dark", Vector3(0.52, 0.09, 0.07), Vector3(0.0, 0.28, 0.0))
	PlaceholderPalette.box(bows, &"wood_dark", Vector3(0.52, 0.08, 0.07), Vector3(0.0, -0.28, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(bows, &"iron_dark", Vector3(0.04, 0.62, 0.05), Vector3(side * 0.25, 0.0, 0.02))
		var bow := PlaceholderPalette.group(bows, "RackBowLeft" if side < 0.0 else "RackBowRight", Vector3(side * 0.12, 0.0, 0.10), Vector3(0.0, 0.0, side * -8.0))
		BuildingVisualKit.beam(bow, &"leather", Vector3(0.0, -0.50, 0.0), Vector3(-0.11, -0.12, 0.0), 0.075, 0.08, "BowLimb")
		BuildingVisualKit.beam(bow, &"leather", Vector3(-0.11, 0.12, 0.0), Vector3(0.0, 0.50, 0.0), 0.075, 0.08, "BowLimb")
		BuildingVisualKit.beam(bow, &"cloth_cream", Vector3(0.02, -0.50, 0.0), Vector3(0.02, 0.50, 0.0), 0.022, 0.022, "BowString")
		PlaceholderPalette.box(bow, &"team_blue", Vector3(0.085, 0.24, 0.085), Vector3(-0.11, 0.0, 0.0))
	# Bench and log stack at the front-left.
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.40, 0.07, 0.24), Vector3(-0.78, 0.46, 0.66))
	for leg_x: float in [-0.93, -0.63]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.07, 0.40, 0.20), Vector3(leg_x, 0.30, 0.66))
	for log_i: int in range(3):
		var lx: float = -1.24 + (0.16 if log_i == 1 else 0.0) + (0.14 if log_i == 2 else 0.0)
		var ly2: float = 0.26 if log_i < 2 else 0.42
		PlaceholderPalette.cylinder(root, &"bark", 0.115, 0.115, 0.62, Vector3(lx, ly2, 0.74), Vector3(90.0, 0.0, 0.0), 8)
	# Drying rack in the right yard with three pelts, plus a pegged stretching frame in front.
	var rack := PlaceholderPalette.group(root, "DryingRack", Vector3(1.05, 0.10, -0.46), Vector3(0.0, 14.0, 0.0))
	for side: float in [-1.0, 1.0]:
		BuildingVisualKit.beam(rack, &"wood_dark", Vector3(side * 0.34, 0.0, -0.20), Vector3(side * 0.32, 1.24, 0.0), 0.08, 0.08, "RackPost")
		BuildingVisualKit.beam(rack, &"wood_dark", Vector3(side * 0.34, 0.0, 0.20), Vector3(side * 0.32, 1.24, 0.0), 0.08, 0.08, "RackPost")
	PlaceholderPalette.cylinder(rack, &"wood_light", 0.05, 0.05, 0.88, Vector3(0.0, 1.24, 0.0), Vector3(0.0, 0.0, 90.0), 7)
	_pelt(rack, Vector3(-0.20, 0.90, 0.09), 0.25, 0.62, &"boar_dark", &"leather")
	_pelt(rack, Vector3(0.06, 0.86, 0.09), 0.27, 0.70, &"deer_coat", &"boar_dark")
	_pelt(rack, Vector3(0.30, 0.92, 0.09), 0.23, 0.58, &"fur_dark", &"fur")
	var stretch := PlaceholderPalette.group(root, "StretchingFrame", Vector3(0.96, 0.10, 0.86), Vector3(-16.0, 26.0, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(stretch, &"wood_dark", Vector3(0.075, 0.78, 0.075), Vector3(side * 0.27, 0.39, 0.0))
		PlaceholderPalette.box(stretch, &"wood_dark", Vector3(0.62, 0.075, 0.075), Vector3(0.0, 0.39 + side * 0.36, 0.0))
		PlaceholderPalette.box(stretch, &"wood", Vector3(0.09, 0.09, 0.34), Vector3(side * 0.27, 0.045, 0.0))
	PlaceholderPalette.box(stretch, &"boar_dark", Vector3(0.46, 0.56, 0.045), Vector3(0.0, 0.72, 0.0))
	PlaceholderPalette.box(stretch, &"deer_coat", Vector3(0.26, 0.30, 0.055), Vector3(-0.04, 0.74, 0.01))	
	for corner: Vector2 in [Vector2(-0.24, 0.46), Vector2(0.24, 0.46), Vector2(-0.24, 0.98), Vector2(0.24, 0.98)]:
		PlaceholderPalette.box(stretch, &"rope", Vector3(0.07, 0.07, 0.09), Vector3(corner.x, corner.y, 0.02))
	return root
