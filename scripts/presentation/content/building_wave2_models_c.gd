class_name BuildingWave2ModelsC
extends RefCounted
## Wave-2 building visual pass, part C: Bazaar, Great Wall and Shipyard.
## Primitive-only trees, base on y = 0, front facing +Z.

static func _lantern(parent: Node3D, node_name: String, pos: Vector3, scale_f: float, cap_mat: StringName) -> Node3D:
	var lamp := PlaceholderPalette.group(parent, node_name, pos)
	PlaceholderPalette.cylinder(lamp, &"gold_ore", 0.012 * scale_f, 0.012 * scale_f, 0.30 * scale_f, Vector3(0.0, 0.42 * scale_f, 0.0), Vector3.ZERO, 5)
	PlaceholderPalette.cylinder(lamp, &"window_glow", 0.09 * scale_f, 0.09 * scale_f, 0.24 * scale_f, Vector3(0.0, 0.10 * scale_f, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.cylinder(lamp, &"gold_ore", 0.10 * scale_f, 0.075 * scale_f, 0.05 * scale_f, Vector3(0.0, -0.03 * scale_f, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.cylinder(lamp, cap_mat, 0.155 * scale_f, 0.155 * scale_f, 0.035 * scale_f, Vector3(0.0, -0.07 * scale_f, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.cylinder(lamp, cap_mat, 0.02 * scale_f, 0.15 * scale_f, 0.14 * scale_f, Vector3(0.0, 0.32 * scale_f, 0.0), Vector3(0.0, 30.0, 0.0), 6)
	PlaceholderPalette.sphere(lamp, &"gold_bright", 0.038 * scale_f, 0.065 * scale_f, Vector3(0.0, 0.41 * scale_f, 0.0), Vector3.ZERO, 5, 2)
	return lamp


static func _rug(parent: Node3D, node_name: String, pos: Vector3, width: float, height: float, base_mat: StringName, accent_mat: StringName, diamond_mat: StringName, chain_y: float) -> Node3D:
	var rug := PlaceholderPalette.group(parent, node_name, pos)
	PlaceholderPalette.box(rug, &"wood_dark", Vector3(width + 0.10, 0.045, 0.05), Vector3(0.0, height * 0.5 + 0.02, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(rug, &"rope", Vector3(0.02, chain_y, 0.02), Vector3(side * width * 0.42, height * 0.5 + chain_y * 0.5, 0.0))
	PlaceholderPalette.box(rug, base_mat, Vector3(width, height, 0.035), Vector3.ZERO)
	PlaceholderPalette.box(rug, accent_mat, Vector3(width * 0.82, 0.06, 0.045), Vector3(0.0, height * 0.36, 0.004))
	PlaceholderPalette.box(rug, accent_mat, Vector3(width * 0.82, 0.06, 0.045), Vector3(0.0, -height * 0.36, 0.004))
	PlaceholderPalette.box(rug, &"gold_ore", Vector3(width * 0.12, height * 0.86, 0.045), Vector3(-width * 0.34, 0.0, 0.005))
	PlaceholderPalette.box(rug, &"gold_ore", Vector3(width * 0.12, height * 0.86, 0.045), Vector3(width * 0.34, 0.0, 0.005))
	PlaceholderPalette.box(rug, diamond_mat, Vector3(width * 0.36, width * 0.36, 0.05), Vector3(0.0, 0.02, 0.008), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(rug, &"gold_bright", Vector3(width * 0.13, width * 0.13, 0.055), Vector3(0.0, 0.02, 0.012), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(rug, &"cloth_cream", Vector3(width * 0.44, 0.10, 0.03), Vector3(0.0, -height * 0.5 - 0.05, 0.0))
	return rug


static func _bazaar_bay(root: Node3D, side: float, awning_name: String, lamp_name: String, stripe_mat: StringName, goods_mat: StringName) -> void:
	var cx: float = side * 1.03
	for post_x: float in [side * 0.66, side * 1.42]:
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.17, 0.14, 0.17), Vector3(post_x, 0.23, 0.30))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.085, 2.12, 0.085), Vector3(post_x, 1.32, 0.30))
	BuildingVisualKit.beam(root, &"wood_dark", Vector3(side * 0.62, 2.30, 0.30), Vector3(side * 1.46, 2.30, 0.30), 0.075, 0.085, "BayBeam")
	var aw := PlaceholderPalette.group(root, awning_name, Vector3(cx, 2.30, 0.08), Vector3(23.0, 0.0, 0.0))
	for stripe_i: int in range(4):
		var sx: float = (float(stripe_i) - 1.5) * 0.22
		var sm: StringName = stripe_mat if stripe_i % 2 == 0 else &"canvas"
		PlaceholderPalette.box(aw, sm, Vector3(0.22, 0.04, 0.86), Vector3(sx, 0.0, 0.0))
		PlaceholderPalette.prism(aw, sm, Vector3(0.22, 0.19, 0.04), Vector3(sx, -0.115, 0.43), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(aw, &"gold_ore", Vector3(0.92, 0.055, 0.055), Vector3(0.0, 0.035, 0.445))
	PlaceholderPalette.box(aw, &"wood_dark", Vector3(0.92, 0.06, 0.06), Vector3(0.0, 0.03, -0.43))
	PlaceholderPalette.box(root, &"plank", Vector3(0.68, 0.64, 0.34), Vector3(cx, 0.50, 0.06))
	PlaceholderPalette.box(root, stripe_mat, Vector3(0.64, 0.54, 0.035), Vector3(cx, 0.50, 0.24))
	PlaceholderPalette.box(root, &"plank_light", Vector3(0.76, 0.075, 0.44), Vector3(cx, 0.86, 0.06))
	for bowl_i: int in range(2):
		var bx: float = cx - 0.16 + 0.32 * float(bowl_i)
		PlaceholderPalette.cylinder(root, &"wood_dark" if bowl_i == 1 else &"canvas", 0.10, 0.072, 0.09, Vector3(bx, 0.94, 0.10), Vector3.ZERO, 8)
		PlaceholderPalette.sphere(root, goods_mat if bowl_i == 0 else &"gold_ore", 0.085, 0.12, Vector3(bx, 1.00, 0.10), Vector3.ZERO, 7, 3)
	PlaceholderPalette.cylinder(root, &"teal" if goods_mat != &"teal" else &"crimson", 0.075, 0.095, 0.20, Vector3(cx + 0.22, 1.00, -0.05), Vector3.ZERO, 7)
	_lantern(root, lamp_name, Vector3(cx, 1.84, 0.40), 0.64, stripe_mat)


static func build_bazaar() -> Node3D:
	var root := BuildingVisualKit.root("BazaarBuildingModel")
	# Sandstone-paved market floor with dark stone kerb.
	PlaceholderPalette.box(root, &"sand_dark", Vector3(2.82, 0.16, 2.34), Vector3(0.0, 0.08, -0.04))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.90, 0.09, 0.10), Vector3(0.0, 0.085, 1.14))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.90, 0.09, 0.10), Vector3(0.0, 0.085, -1.22))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.10, 0.09, 2.36), Vector3(side * 1.42, 0.085, -0.04))
	# Central plaster shop pavilion with teal arch niche, shelf of wares and stone step.
	PlaceholderPalette.box(root, &"stone", Vector3(0.86, 0.17, 0.46), Vector3(0.0, 0.245, 0.30))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.10, 0.24, 0.96), Vector3(0.0, 0.28, -0.30))
	PlaceholderPalette.box(root, &"plaster_dark", Vector3(1.00, 2.30, 0.86), Vector3(0.0, 1.55, -0.30))
	PlaceholderPalette.box(root, &"plaster", Vector3(1.08, 0.24, 0.94), Vector3(0.0, 2.56, -0.30))
	PlaceholderPalette.box(root, &"plaster", Vector3(1.06, 0.10, 0.92), Vector3(0.0, 1.62, -0.30))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"teal", Vector3(0.11, 2.10, 0.11), Vector3(side * 0.49, 1.50, 0.08))
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.17, 0.16, 0.17), Vector3(side * 0.49, 2.74, 0.08))
	PlaceholderPalette.box(root, &"soot", Vector3(0.48, 0.92, 0.06), Vector3(0.0, 1.00, 0.135))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"teal", Vector3(0.085, 1.00, 0.10), Vector3(side * 0.26, 1.02, 0.155))
	PlaceholderPalette.prism(root, &"teal", Vector3(0.60, 0.28, 0.10), Vector3(0.0, 1.64, 0.155))
	PlaceholderPalette.box(root, &"plank_light", Vector3(0.54, 0.07, 0.24), Vector3(0.0, 0.90, 0.21))
	PlaceholderPalette.cylinder(root, &"crimson", 0.075, 0.09, 0.19, Vector3(-0.12, 1.03, 0.21), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(root, &"teal", 0.065, 0.08, 0.23, Vector3(0.08, 1.05, 0.23), Vector3.ZERO, 7)
	# Twin hanging rugs on a gold capping rod above the niche.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.04, 0.065, 0.065), Vector3(0.0, 2.44, 0.20))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(root, &"gold_ore", 0.06, 0.10, Vector3(side * 0.55, 2.44, 0.20), Vector3.ZERO, 6, 3)
	_rug(root, "HangingRugA", Vector3(-0.265, 2.02, 0.17), 0.40, 0.66, &"crimson", &"gold_ore", &"teal", 0.03)
	_rug(root, "HangingRugB", Vector3(0.265, 2.02, 0.17), 0.40, 0.66, &"teal", &"canvas", &"crimson", 0.03)
	# Bracketed golden pavilion lanterns flanking the rug rod.
	for side: float in [-1.0, 1.0]:
		BuildingVisualKit.pole(root, &"gold_ore", Vector3(side * 0.46, 2.46, 0.14), Vector3(side * 0.70, 2.42, 0.42), 0.035, 6, "LampBracket")
		_lantern(root, "PavilionLampLeft" if side < 0.0 else "PavilionLampRight", Vector3(side * 0.70, 2.01, 0.42), 0.72, &"teal")
	# Teal dome, gold finial and team-blue pennant.
	PlaceholderPalette.box(root, &"plaster", Vector3(1.16, 0.12, 1.00), Vector3(0.0, 2.72, -0.30))
	PlaceholderPalette.box(root, &"teal", Vector3(1.06, 0.18, 0.90), Vector3(0.0, 2.86, -0.30))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(root, &"gold_ore", 0.075, 0.13, Vector3(side * 0.49, 2.99, -0.30 + 0.41), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"teal", 0.40, 0.80, Vector3(0.0, 2.92, -0.30), Vector3.ZERO, 12, 6)
	PlaceholderPalette.torus(root, &"gold_ore", 0.36, 0.45, Vector3(0.0, 2.96, -0.30), Vector3.ZERO, 12, 4)
	PlaceholderPalette.cylinder(root, &"gold_ore", 0.03, 0.07, 0.18, Vector3(0.0, 3.35, -0.30), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(root, &"gold_ore", 0.065, 0.11, Vector3(0.0, 3.38, -0.30), Vector3.ZERO, 6, 3)
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.022, 0.028, 0.18, Vector3(0.0, 3.45, -0.30), Vector3.ZERO, 5)
	BuildingVisualKit.pennant(root, "BazaarPennant", Vector3(0.0, 3.50, -0.30), 0.34, 0.15, 1.0)
	# Left and right striped market bays with counters, wares and hanging lanterns.
	_bazaar_bay(root, -1.0, "AwningLeft", "LeftBayLamp", &"crimson", &"gold_ore")
	_bazaar_bay(root, 1.0, "AwningRight", "RightBayLamp", &"teal", &"crimson")
	# Open gold chest on the right forecourt: oak body, gold bands, coins and blue gem.
	var chest := PlaceholderPalette.group(root, "GoldChest", Vector3(0.44, 0.16, 0.78), Vector3(0.0, -16.0, 0.0))
	chest.scale = Vector3(1.14, 1.14, 1.14)
	PlaceholderPalette.box(chest, &"wood", Vector3(0.44, 0.26, 0.30), Vector3(0.0, 0.13, 0.0))
	PlaceholderPalette.box(chest, &"wood_dark", Vector3(0.46, 0.06, 0.32), Vector3(0.0, 0.03, 0.0))
	for band_x: float in [-0.16, 0.16]:
		PlaceholderPalette.box(chest, &"gold_ore", Vector3(0.055, 0.28, 0.32), Vector3(band_x, 0.13, 0.0))
	PlaceholderPalette.box(chest, &"gold_ore", Vector3(0.47, 0.05, 0.33), Vector3(0.0, 0.255, 0.0))
	PlaceholderPalette.box(chest, &"wood_dark", Vector3(0.45, 0.07, 0.32), Vector3(0.0, 0.355, -0.19), Vector3(-58.0, 0.0, 0.0))
	for coin_i: int in range(4):
		var ca: float = TAU * float(coin_i) / 4.0
		PlaceholderPalette.sphere(chest, &"gold_ore", 0.055, 0.085, Vector3(cos(ca) * 0.12, 0.28 + 0.03 * float(coin_i % 2), sin(ca) * 0.07), Vector3.ZERO, 6, 2)
	PlaceholderPalette.sphere(chest, &"gold_bright", 0.085, 0.15, Vector3(0.0, 0.33, 0.0), Vector3.ZERO, 7, 3)
	PlaceholderPalette.sphere(chest, &"team_blue", 0.055, 0.095, Vector3(0.13, 0.35, 0.04), Vector3.ZERO, 6, 3)
	return root


static func _gw_brazier(root: Node3D, x: float, deck_y: float) -> void:
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.26, 0.04, 0.26), Vector3(x, deck_y + 0.02, -0.18))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.20, 0.09, 0.20), Vector3(x, deck_y + 0.085, -0.18))
	for leg_i: int in range(3):
		var la: float = TAU * float(leg_i) / 3.0 + 0.5
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.04, 0.30, 0.04), Vector3(x + sin(la) * 0.085, deck_y + 0.265, -0.18 + cos(la) * 0.085), Vector3(rad_to_deg(cos(la)) * 12.0, 0.0, rad_to_deg(sin(la)) * -12.0))
	PlaceholderPalette.cylinder(root, &"iron_dark", 0.185, 0.105, 0.15, Vector3(x, deck_y + 0.45, -0.18), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"ember_red", 0.165, 0.165, 0.045, Vector3(x, deck_y + 0.54, -0.18), Vector3.ZERO, 8)
	PlaceholderPalette.prism(root, &"flame_red", Vector3(0.20, 0.22, 0.20), Vector3(x, deck_y + 0.64, -0.18))
	PlaceholderPalette.prism(root, &"flame_red", Vector3(0.10, 0.14, 0.10), Vector3(x - 0.09, deck_y + 0.59, -0.16), Vector3(0.0, 25.0, 16.0))
	PlaceholderPalette.prism(root, &"flame_orange", Vector3(0.09, 0.14, 0.09), Vector3(x + 0.02, deck_y + 0.585, -0.125))
	PlaceholderPalette.sphere(root, &"smoke", 0.062, 0.11, Vector3(x - 0.04, deck_y + 0.80, -0.20), Vector3.ZERO, 6, 3)


static func _gw_merlon(parent: Node3D, x: float, z: float, top_y: float, w: float, h: float, d: float, mat: StringName = &"stone") -> void:
	PlaceholderPalette.box(parent, mat, Vector3(w, h, d), Vector3(x, top_y + h * 0.5, z))
	PlaceholderPalette.box(parent, &"stone_light", Vector3(w + 0.045, 0.05, d + 0.045), Vector3(x, top_y + h + 0.018, z))


static func build_great_wall() -> Node3D:
	var root := BuildingVisualKit.root("GreatWallBuildingModel")
	# Curtain wall along X: dark base course, mid-grey body, pale band and walk deck.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.12, 0.30, 0.64), Vector3(0.0, 0.15, -0.18))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.08, 1.50, 0.56), Vector3(0.0, 1.03, -0.18))
	PlaceholderPalette.box(root, &"stone", Vector3(2.09, 0.17, 0.59), Vector3(0.0, 1.695, -0.18))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(2.09, 0.04, 0.585), Vector3(0.0, 1.785, -0.18))
	PlaceholderPalette.box(root, &"stone_light", Vector3(2.12, 0.09, 0.66), Vector3(0.0, 1.83, -0.18))
	# Ashlar patches on the front face of both wings and end quoins on the flanks.
	for side: float in [-1.0, 1.0]:
		for block: Vector3 in [Vector3(0.62, 0.62, 0.40)]:
			PlaceholderPalette.box(root, &"stone", Vector3(block.z, 0.15, 0.035), Vector3(side * block.x, block.y, 0.105))
		for q_i: int in range(2):
			var qy: float = 0.60 + 0.90 * float(q_i)
			var qm: StringName = &"stone_light" if q_i % 2 == 0 else &"stone"
			PlaceholderPalette.box(root, qm, Vector3(0.09, 0.32, 0.32), Vector3(side * 1.015, qy, -0.06))
	# Wall-walk parapet rails and merlons along front and rear of both wings.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"stone", Vector3(0.63, 0.14, 0.085), Vector3(side * 0.695, 1.945, 0.06))
		PlaceholderPalette.box(root, &"stone", Vector3(0.63, 0.14, 0.085), Vector3(side * 0.695, 1.945, -0.42))
		for mx: float in [0.50, 0.88]:
			_gw_merlon(root, side * mx, 0.06, 2.015, 0.17, 0.20, 0.105)
			_gw_merlon(root, side * mx, -0.42, 2.015, 0.17, 0.20, 0.105)
		# Arrow loops over the wall face and a rampart brazier on the walk.
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.15, 0.40, 0.05), Vector3(side * 0.47, 1.38, 0.11))
		PlaceholderPalette.box(root, &"soot", Vector3(0.06, 0.32, 0.05), Vector3(side * 0.47, 1.38, 0.13))
		_gw_brazier(root, side * 0.88, 1.875)
	# Gatehouse: shallow projecting tower, base plinth and step.
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.62, 0.09, 0.14), Vector3(0.0, 0.045, 0.40))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.78, 0.32, 1.46), Vector3(0.0, 0.18, -0.41))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.70, 1.64, 1.44), Vector3(0.0, 1.12, -0.40))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.82, 0.085, 1.56), Vector3(0.0, 1.94, -0.40))
	PlaceholderPalette.box(root, &"stone", Vector3(0.76, 0.135, 1.50), Vector3(0.0, 2.12, -0.40))
	for side: float in [-1.0, 1.0]:
		for q_i: int in range(2):
			var qy: float = 0.62 + 0.94 * float(q_i)
			PlaceholderPalette.box(root, &"stone_light" if q_i % 2 == 0 else &"stone", Vector3(0.11, 0.32, 0.34), Vector3(side * 0.335, qy, 0.12))
			PlaceholderPalette.box(root, &"stone" if q_i % 2 == 0 else &"stone_light", Vector3(0.11, 0.34, 0.34), Vector3(side * 0.365, qy, -0.82))
		# Merlons on the flanks of the gatehouse parapet.
		for mz: float in [-0.92, -0.50, -0.08]:
			_gw_merlon(root, side * 0.35, mz, 2.185, 0.13, 0.19, 0.24)
		# Arrow loops along the gatehouse flank.
		for slit_z: float in [-0.70]:
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.05, 0.40, 0.14), Vector3(0.355, 1.50, slit_z))
			PlaceholderPalette.box(root, &"soot", Vector3(0.05, 0.32, 0.06), Vector3(0.365, 1.50, slit_z))
	# Gatehouse front merlons and rear row.
	for mx: float in [-0.20, 0.20]:
		_gw_merlon(root, mx, 0.29, 2.185, 0.20, 0.19, 0.12)
		_gw_merlon(root, mx, -1.07, 2.185, 0.20, 0.19, 0.12)
	# Machicolation corbels under the gatehouse parapet.
	for ci: int in range(2):
		var cx: float = (float(ci) - 0.5) * 0.28
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.095, 0.17, 0.15), Vector3(cx, 1.895, 0.385))
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.095, 0.055, 0.17), Vector3(cx, 1.975, 0.385))
	# Arched gate, portcullis, keystone shield, flank slit and twin blue banners.
	PlaceholderPalette.box(root, &"soot", Vector3(0.44, 0.96, 0.07), Vector3(0.0, 0.82, 0.315))
	PlaceholderPalette.prism(root, &"soot", Vector3(0.44, 0.22, 0.08), Vector3(0.0, 1.30, 0.325))
	PlaceholderPalette.prism(root, &"stone_light", Vector3(0.70, 0.34, 0.11), Vector3(0.0, 1.37, 0.335))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.11, 1.00, 0.12), Vector3(side * 0.275, 0.84, 0.34))
		PlaceholderPalette.box(root, &"stone", Vector3(0.16, 0.14, 0.15), Vector3(side * 0.275, 0.39, 0.35))
	for bar_x: float in [-0.13, 0.0, 0.13]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.04, 1.02, 0.04), Vector3(bar_x, 0.86, 0.405))
		PlaceholderPalette.prism(root, &"iron_dark", Vector3(0.04, 0.11, 0.04), Vector3(bar_x, 0.40, 0.405), Vector3(0.0, 0.0, 180.0))
	for cross_y: float in [0.68, 1.10]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.46, 0.055, 0.055), Vector3(0.0, cross_y, 0.415))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.54, 0.07, 0.07), Vector3(0.0, 1.29, 0.42))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.26, 0.28, 0.06), Vector3(0.0, 1.66, 0.345))
	PlaceholderPalette.prism(root, &"stone_light", Vector3(0.26, 0.11, 0.06), Vector3(0.0, 1.52, 0.345), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.13, 0.13, 0.065), Vector3(0.0, 1.65, 0.355), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.05, 0.05, 0.07), Vector3(0.0, 1.65, 0.36), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.05, 0.38, 0.14), Vector3(0.355, 1.62, 0.02))
	PlaceholderPalette.box(root, &"soot", Vector3(0.05, 0.30, 0.06), Vector3(0.365, 1.62, 0.02))
	BuildingVisualKit.banner(root, "WallBannerLeft", Vector3(-0.74, 1.44, 0.115), 0.22, 0.64, &"cross")
	BuildingVisualKit.banner(root, "WallBannerRight", Vector3(0.74, 1.44, 0.115), 0.22, 0.64, &"cross")
	return root


static func _sy_pile(root: Node3D, x: float, z: float, top_y: float) -> void:
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.085, 0.10, top_y, Vector3(x, top_y * 0.5, z), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"plank_light", 0.10, 0.10, 0.05, Vector3(x, top_y + 0.02, z), Vector3.ZERO, 8)
	for wrap_y: float in [top_y - 0.24]:
		PlaceholderPalette.torus(root, &"rope", 0.095, 0.13, Vector3(x, wrap_y, z), Vector3.ZERO, 8, 4)
	PlaceholderPalette.sphere(root, &"water_foam", 0.09, 0.18, Vector3(x + 0.05, 0.10, z + 0.04), Vector3.ZERO, 8, 2)


static func _sy_crane(root: Node3D) -> void:
	var crane := PlaceholderPalette.group(root, "Crane", Vector3(-1.42, 0.22, 0.02))
	# Dark stone footing with a timber sill, oak post, iron bands and carved cap.
	PlaceholderPalette.box(crane, &"stone_dark", Vector3(0.50, 0.24, 0.50), Vector3(0.0, 0.12, 0.0))
	PlaceholderPalette.box(crane, &"wood", Vector3(0.42, 0.10, 0.42), Vector3(0.0, 0.29, 0.0))
	PlaceholderPalette.box(crane, &"wood_dark", Vector3(0.17, 2.68, 0.17), Vector3(0.0, 1.60, 0.0))
	for band_y: float in [0.90, 2.10]:
		PlaceholderPalette.box(crane, &"iron_dark", Vector3(0.20, 0.065, 0.20), Vector3(0.0, band_y, 0.0))
	PlaceholderPalette.box(crane, &"wood", Vector3(0.24, 0.10, 0.24), Vector3(0.0, 2.99, 0.0))
	# Long jib reaching right over the hull, braced by a diagonal strut and knee.
	BuildingVisualKit.beam(crane, &"wood_dark", Vector3(0.0, 2.86, 0.0), Vector3(1.16, 3.04, 0.06), 0.13, 0.15, "CraneJib")
	BuildingVisualKit.beam(crane, &"wood_dark", Vector3(0.0, 2.46, 0.0), Vector3(0.62, 2.96, 0.04), 0.07, 0.08, "JibStrut")
	BuildingVisualKit.beam(crane, &"wood_dark", Vector3(0.0, 2.60, 0.0), Vector3(0.40, 2.91, 0.02), 0.055, 0.065, "JibKnee")
	# Pulley block, rope fall, iron hook and a slung bundle of fresh planks.
	PlaceholderPalette.box(crane, &"iron_dark", Vector3(0.13, 0.19, 0.09), Vector3(1.14, 2.92, 0.06))
	BuildingVisualKit.pole(crane, &"rope", Vector3(1.14, 2.86, 0.06), Vector3(1.14, 2.14, 0.06), 0.022, 6, "CraneRope")
	PlaceholderPalette.torus(crane, &"iron_dark", 0.05, 0.085, Vector3(1.14, 2.10, 0.06), Vector3(90.0, 0.0, 0.0), 8, 4)
	for plank_i: int in range(3):
		PlaceholderPalette.box(crane, &"plank_light" if plank_i != 1 else &"wood", Vector3(0.66, 0.055, 0.17), Vector3(1.12 + 0.03 * float(plank_i % 2), 1.925 - 0.075 * float(plank_i), 0.06 + 0.02 * float(plank_i)))
	for tie_x: float in [0.19, -0.19]:
		PlaceholderPalette.box(crane, &"rope", Vector3(0.035, 0.25, 0.21), Vector3(1.12 + tie_x, 1.92, 0.075))
	# Crank winch bolted to the camera-facing side of the post with a rope drum.
	PlaceholderPalette.box(crane, &"wood_dark", Vector3(0.28, 0.065, 0.16), Vector3(0.19, 1.00, 0.0))
	PlaceholderPalette.cylinder(crane, &"wood", 0.10, 0.10, 0.30, Vector3(0.21, 1.13, 0.0), Vector3(90.0, 0.0, 0.0), 8)
	PlaceholderPalette.cylinder(crane, &"rope", 0.112, 0.112, 0.16, Vector3(0.21, 1.13, 0.0), Vector3(90.0, 0.0, 0.0), 8)
	PlaceholderPalette.box(crane, &"iron_dark", Vector3(0.045, 0.22, 0.045), Vector3(0.21, 1.02, 0.18))
	PlaceholderPalette.box(crane, &"wood", Vector3(0.055, 0.055, 0.12), Vector3(0.21, 0.92, 0.22))


static func _sy_boathouse(root: Node3D) -> void:
	var bh := PlaceholderPalette.group(root, "Boathouse", Vector3(0.78, 0.22, -0.58))
	PlaceholderPalette.box(bh, &"stone_dark", Vector3(1.42, 0.34, 1.16), Vector3(0.0, 0.17, 0.0))
	PlaceholderPalette.box(bh, &"stone", Vector3(1.44, 0.06, 1.18), Vector3(0.0, 0.37, 0.0))
	PlaceholderPalette.box(bh, &"plank_light", Vector3(1.34, 1.44, 1.08), Vector3(0.0, 1.10, 0.0))
	for seam_y: float in [0.72, 1.34]:
		PlaceholderPalette.box(bh, &"plank", Vector3(1.36, 0.035, 0.03), Vector3(0.0, seam_y, 0.55))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(bh, &"wood_dark", Vector3(0.095, 1.50, 0.095), Vector3(side * 0.65, 1.08, 0.52))
	PlaceholderPalette.box(bh, &"team_blue", Vector3(0.11, 1.44, 0.085), Vector3(0.635, 1.06, 0.565))
	PlaceholderPalette.box(bh, &"team_blue", Vector3(1.40, 0.12, 1.14), Vector3(0.0, 1.80, 0.0))
	# Sliding plank door in a heavy frame, half open with blue cross-braces.
	PlaceholderPalette.box(bh, &"wood_dark", Vector3(0.56, 0.09, 0.07), Vector3(-0.25, 1.45, 0.565))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(bh, &"wood_dark", Vector3(0.075, 1.10, 0.07), Vector3(-0.25 + side * 0.25, 0.89, 0.565))
	PlaceholderPalette.box(bh, &"plank", Vector3(0.34, 1.02, 0.055), Vector3(-0.19, 0.87, 0.585))
	for brace_i: int in range(2):
		PlaceholderPalette.box(bh, &"team_blue", Vector3(0.34, 0.05, 0.03), Vector3(-0.19, 0.87, 0.618), Vector3(0.0, 0.0, 42.0 if brace_i == 0 else -42.0))
	# Glowing front window with team-blue trim, and a second window on the lit flank.
	BuildingVisualKit.window(bh, Vector3(0.30, 1.17, 0.565), 0.34, 0.40, 0.0, true, &"team_blue", "Window")
	# Slate roof, dark ridge, bargeboards and a blue gable roundel.
	PlaceholderPalette.prism(bh, &"roof_slate", Vector3(1.62, 0.92, 1.34), Vector3(0.0, 2.30, 0.0))
	PlaceholderPalette.box(bh, &"steel_black", Vector3(0.11, 0.08, 1.38), Vector3(0.0, 2.78, 0.0))
	for side: float in [-1.0, 1.0]:
		for batten_z: float in [-0.30, 0.30]:
			BuildingVisualKit.beam(bh, &"steel_black", Vector3(0.0, 2.772, batten_z), Vector3(side * 0.795, 1.855, batten_z), 0.05, 0.045, "RoofBatten")
	for side: float in [1.0]:
		BuildingVisualKit.beam(bh, &"wood_dark", Vector3(0.0, 2.76, side * 0.69), Vector3(side * 0.82, 1.86, side * 0.69), 0.06, 0.14, "BargeBoard")
	PlaceholderPalette.box(bh, &"team_blue", Vector3(0.22, 0.22, 0.05), Vector3(0.0, 2.16, 0.678), Vector3(0.0, 0.0, 45.0))
	# Gable hoist arm with a dangling rope and hook.
	BuildingVisualKit.beam(bh, &"wood_dark", Vector3(0.0, 2.60, 0.66), Vector3(0.0, 2.68, 1.06), 0.08, 0.09, "GableArm")
	BuildingVisualKit.pole(bh, &"rope", Vector3(0.0, 2.66, 1.02), Vector3(0.0, 2.28, 1.02), 0.02, 5, "GableRope")
	PlaceholderPalette.box(bh, &"iron_dark", Vector3(0.06, 0.09, 0.06), Vector3(0.0, 2.30, 1.02))


static func _sy_hull(root: Node3D) -> void:
	var hull := PlaceholderPalette.group(root, "ShipFrame", Vector3(0.0, 0.0, -0.28))
	var cx: float = -0.26
	# Keel on timber cribbing, with wedge chocks and side shores.
	PlaceholderPalette.box(hull, &"wood_dark", Vector3(0.14, 0.14, 1.60), Vector3(cx, 0.565, 0.48))
	PlaceholderPalette.box(hull, &"plank", Vector3(0.17, 0.035, 1.56), Vector3(cx, 0.65, 0.48))
	for crib_z: float in [-0.04, 0.84]:
		PlaceholderPalette.box(hull, &"wood_dark", Vector3(0.60, 0.055, 0.30), Vector3(cx, 0.455, crib_z))
		PlaceholderPalette.box(hull, &"wood", Vector3(0.46, 0.10, 0.27), Vector3(cx, 0.50, crib_z))
		for side: float in [-1.0, 1.0]:
			BuildingVisualKit.beam(hull, &"wood_dark", Vector3(cx + side * 0.50, 0.46, 0.42), Vector3(cx + side * 0.285, 1.04, 0.42), 0.08, 0.09, "Shore")
	# Curved stem with blue band and gold prow boss, plus sternpost.
	BuildingVisualKit.beam(hull, &"wood_dark", Vector3(cx, 0.60, 1.24), Vector3(cx, 1.64, 1.44), 0.14, 0.17, "Stem")
	BuildingVisualKit.beam(hull, &"team_blue", Vector3(cx, 1.24, 1.345), Vector3(cx, 1.42, 1.382), 0.165, 0.20, "StemBand")
	PlaceholderPalette.sphere(hull, &"gold_bright", 0.06, 0.105, Vector3(cx, 1.69, 1.25), Vector3.ZERO, 6, 3)
	BuildingVisualKit.beam(hull, &"wood_dark", Vector3(cx, 0.60, -0.31), Vector3(cx, 1.40, -0.37), 0.13, 0.15, "Sternpost")
	# Six rib stations: lower futtocks, upper ribs and dark top timbers.
	for st_z: float in [-0.10, 0.24, 0.58, 0.98]:
		for side: float in [-1.0, 1.0]:
			BuildingVisualKit.beam(hull, &"wood", Vector3(cx + side * 0.04, 0.63, st_z), Vector3(cx + side * 0.29, 0.96, st_z), 0.085, 0.10, "Rib")
			BuildingVisualKit.beam(hull, &"wood", Vector3(cx + side * 0.29, 0.96, st_z), Vector3(cx + side * 0.40, 1.52, st_z), 0.085, 0.10, "Rib")
			BuildingVisualKit.beam(hull, &"wood_dark", Vector3(cx + side * 0.40, 1.52, st_z), Vector3(cx + side * 0.41, 1.64, st_z), 0.075, 0.09, "RibTop")
	# Partial planking: garboards, starboard bow strakes, bow planks and blue sheer stripe.
	BuildingVisualKit.beam(hull, &"plank_light", Vector3(cx + 0.34, 0.945, 0.08), Vector3(cx + 0.365, 0.965, 1.03), 0.05, 0.15, "Strake")
	BuildingVisualKit.beam(hull, &"plank_light", Vector3(cx + 0.44, 1.36, 0.62), Vector3(cx + 0.445, 1.38, 1.0), 0.05, 0.14, "Strake")
	BuildingVisualKit.beam(hull, &"plank_light", Vector3(cx + 0.165, 0.745, -0.08), Vector3(cx + 0.185, 0.755, 1.02), 0.055, 0.14, "Garboard")
	BuildingVisualKit.beam(hull, &"plank_light", Vector3(cx - 0.26, 0.80, 1.16), Vector3(cx + 0.26, 0.80, 1.16), 0.05, 0.14, "BowPlank")
	BuildingVisualKit.beam(hull, &"team_blue", Vector3(cx + 0.465, 1.56, 0.56), Vector3(cx + 0.475, 1.575, 1.0), 0.05, 0.075, "SheerStripe")


static func build_shipyard() -> Node3D:
	var root := BuildingVisualKit.root("ShipyardBuildingModel")
	# Stepped stone quay with pale kerb stones and a wide harbor basin in front.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.88, 0.22, 1.93), Vector3(-1.19, 0.11, -0.285))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.77, 0.22, 1.65), Vector3(0.135, 0.11, -0.425))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.61, 0.22, 1.41), Vector3(1.325, 0.11, -0.545))
	PlaceholderPalette.box(root, &"stone", Vector3(0.88, 0.055, 0.16), Vector3(-1.19, 0.245, 0.60))
	PlaceholderPalette.box(root, &"stone", Vector3(1.77, 0.055, 0.16), Vector3(0.135, 0.245, 0.32))
	PlaceholderPalette.box(root, &"stone", Vector3(0.61, 0.055, 0.16), Vector3(1.325, 0.245, 0.08))
	PlaceholderPalette.box(root, &"water_blue", Vector3(3.28, 0.07, 0.94), Vector3(0.0, 0.035, 0.77))
	for light: Vector4 in [Vector4(-1.14, 0.085, 0.80, 0.84), Vector4(-0.30, 0.085, 1.02, 0.56), Vector4(0.62, 0.085, 0.62, 0.44)]:
		PlaceholderPalette.box(root, &"water_light", Vector3(light.w, 0.028, 0.055), Vector3(light.x, light.y, light.z))
	for foam: Vector4 in [Vector4(-1.26, 1.10, 0.46, 0.05), Vector4(-0.62, 1.15, 0.36, 0.045), Vector4(-1.06, 0.82, 0.50, 0.055)]:
		PlaceholderPalette.box(root, &"water_foam", Vector3(foam.z, 0.03, foam.w), Vector3(foam.x, 0.09, foam.y))
	# Timber slipway: runners, cross sleepers and pale deck planks running to the water.
	for runner_x: float in [-0.55, -0.01]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.16, 0.11, 1.10), Vector3(runner_x, 0.27, 0.48))
	for sleeper_z: float in [0.08, 0.72]:
		PlaceholderPalette.box(root, &"wood", Vector3(0.94, 0.06, 0.11), Vector3(-0.28, 0.355, sleeper_z))
	for plank_i: int in range(4):
		PlaceholderPalette.box(root, &"plank_light", Vector3(0.20, 0.05, 1.10), Vector3(-0.535 + 0.21 * float(plank_i), 0.41, 0.48))
	_sy_boathouse(root)
	_sy_hull(root)
	_sy_crane(root)
	# Tall flag mast beside the boathouse with a stay rope, iron bands and shipyard pennant.
	var mast_x: float = 1.38
	var mast_z: float = -0.95
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.38, 0.30, 0.38), Vector3(mast_x, 0.37, mast_z))
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.052, 0.08, 4.06, Vector3(mast_x, 2.25, mast_z), Vector3.ZERO, 8)
	for band_y: float in [2.15]:
		PlaceholderPalette.torus(root, &"iron_dark", 0.068, 0.10, Vector3(mast_x, band_y, mast_z), Vector3.ZERO, 8, 4)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.06, 0.105, Vector3(mast_x, 4.33, mast_z), Vector3.ZERO, 6, 3)
	BuildingVisualKit.pennant(root, "ShipyardPennant", Vector3(mast_x, 4.20, mast_z), 0.50, 0.21, -1.0)
	BuildingVisualKit.pole(root, &"rope", Vector3(mast_x, 3.96, mast_z), Vector3(0.80, 3.02, -0.62), 0.018, 5, "StayRope")
	# Bow staff with a smaller yard pennant on the ship frame.
	BuildingVisualKit.pole(root, &"wood_dark", Vector3(-0.26, 1.72, 1.175), Vector3(-0.26, 2.02, 1.215), 0.024, 6, "BowStaff")
	BuildingVisualKit.pennant(root, "YardPennant", Vector3(-0.26, 1.96, 1.21), 0.34, 0.16, 1.0)
	# Quay forecourt: rope coils left of the slipway, stacked crates, sack and barrel right.
	PlaceholderPalette.torus(root, &"rope", 0.115, 0.22, Vector3(-0.93, 0.275, 0.34), Vector3.ZERO, 12, 5)
	BuildingVisualKit.barrel(root, Vector3(0.42, 0.22, 0.24), 0.17, 0.44)
	# Rope-wrapped mooring pile standing in the harbor water.
	_sy_pile(root, -1.40, 0.98, 0.62)
	return root
