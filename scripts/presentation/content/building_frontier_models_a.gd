class_name BuildingFrontierModelsA
extends RefCounted
## Frontier building visual pass, part A: Market and Tavern.
## Primitive-only Node3D trees, base on y = 0, front facing +Z.

static func build_market() -> Node3D:
	var root := BuildingVisualKit.root("MarketBuildingModel")
	# Stone footing and pale plank boardwalk.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.56, 0.14, 2.44), Vector3(0.0, 0.07, 0.0))
	PlaceholderPalette.box(root, &"plank", Vector3(2.36, 0.06, 2.10), Vector3(0.0, 0.17, -0.04))
	# Four timber posts on stone pads; front pair shortened under the sloping awning.
	for post_x: float in [-1.06, 1.06]:
		for post_z: float in [-0.92, 0.92]:
			var post_top: float = 2.46 if post_z < 0.0 else 2.32
			var post_h: float = post_top - 0.20
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.22, 0.16, 0.22), Vector3(post_x, 0.28, post_z))
			PlaceholderPalette.box(root, &"wood_dark", Vector3(0.125, post_h, 0.125), Vector3(post_x, 0.20 + post_h * 0.5, post_z))
	# Front header beam and rear top plate under the awning.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(2.30, 0.11, 0.11), Vector3(0.0, 2.275, 0.92))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(2.30, 0.11, 0.11), Vector3(0.0, 2.45, -0.92))
	# Striped red and cream awning sloping toward the street with scalloped valance.
	var awning := PlaceholderPalette.group(root, "Awning", Vector3(0.0, 2.58, -0.96), Vector3(7.0, 0.0, 0.0))
	for stripe_i: int in range(8):
		var is_red: bool = stripe_i % 2 == 0
		var stripe_x: float = -1.04 + 0.297 * float(stripe_i)
		PlaceholderPalette.box(awning, &"roof_red" if is_red else &"canvas", Vector3(0.297, 0.07, 2.18), Vector3(stripe_x, 0.0, 1.09))
		PlaceholderPalette.box(awning, &"crimson" if is_red else &"canvas_dark", Vector3(0.297, 0.20, 0.05), Vector3(stripe_x, -0.12, 2.16))
		PlaceholderPalette.prism(awning, &"roof_red" if is_red else &"canvas", Vector3(0.297, 0.13, 0.05), Vector3(stripe_x, -0.29, 2.16), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(awning, &"wood_dark", Vector3(2.42, 0.09, 0.09), Vector3(0.0, -0.03, 2.13))
	PlaceholderPalette.box(awning, &"gold", Vector3(2.38, 0.055, 0.065), Vector3(0.0, 0.045, 2.17))
	# Market counter with plank top, blue cloth skirt and gold trim.
	PlaceholderPalette.box(root, &"wood", Vector3(1.86, 0.70, 0.46), Vector3(0.0, 0.55, 0.64))
	PlaceholderPalette.box(root, &"plank_light", Vector3(1.98, 0.07, 0.56), Vector3(0.0, 0.935, 0.64))
	PlaceholderPalette.box(root, &"team_blue", Vector3(1.72, 0.42, 0.05), Vector3(0.0, 0.55, 0.895))
	PlaceholderPalette.box(root, &"gold", Vector3(1.74, 0.06, 0.06), Vector3(0.0, 0.35, 0.90))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.20, 0.20, 0.06), Vector3(0.0, 0.56, 0.90), Vector3(0.0, 0.0, 45.0))
	# Produce baskets: berries, golden apples, garden greens.
	var produce_mats: Array[StringName] = [&"berry_red", &"gold_ore", &"forest_light"]
	for basket_i: int in range(3):
		var basket_x: float = -0.66 + 0.44 * float(basket_i)
		PlaceholderPalette.cylinder(root, &"thatch", 0.175, 0.12, 0.13, Vector3(basket_x, 1.035, 0.64), Vector3.ZERO, 8)
		PlaceholderPalette.torus(root, &"wood_dark", 0.14, 0.18, Vector3(basket_x, 1.10, 0.64), Vector3.ZERO, 8, 4)
		for fruit_i: int in range(3):
			var fx: float = basket_x + (float(fruit_i) - 1.0) * 0.085
			PlaceholderPalette.sphere(root, produce_mats[basket_i], 0.062, 0.11, Vector3(fx, 1.145 + 0.02 * float(fruit_i % 2), 0.62 + 0.04 * float(fruit_i % 2)), Vector3.ZERO, 6, 3)
	# Brass balance scale hanging from an iron bracket on the front-right post.
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.46, 0.055, 0.055), Vector3(0.85, 2.06, 1.00))
	PlaceholderPalette.box(root, &"gold", Vector3(0.06, 0.07, 0.07), Vector3(1.06, 2.06, 1.00))
	PlaceholderPalette.box(root, &"rope", Vector3(0.025, 0.25, 0.025), Vector3(0.80, 1.92, 1.03))
	var scale := PlaceholderPalette.group(root, "Scale", Vector3(0.79, 1.80, 1.03))
	PlaceholderPalette.box(scale, &"rope", Vector3(0.022, 0.10, 0.022), Vector3(0.0, 0.05, 0.0))
	PlaceholderPalette.box(scale, &"gold", Vector3(0.46, 0.05, 0.05), Vector3(0.0, 0.0, 0.0))
	PlaceholderPalette.sphere(scale, &"gold_bright", 0.045, 0.07, Vector3.ZERO, Vector3.ZERO, 5, 2)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(scale, &"rope", Vector3(0.018, 0.17, 0.018), Vector3(side * 0.20, -0.085, 0.0))
		PlaceholderPalette.cylinder(scale, &"bronze", 0.10, 0.075, 0.045, Vector3(side * 0.20, -0.18, 0.0), Vector3.ZERO, 8)
	# Open coin chest at the front-left corner of the boardwalk.
	var chest := PlaceholderPalette.group(root, "CoinChest", Vector3(-0.64, 0.20, 1.06), Vector3(0.0, 10.0, 0.0))
	PlaceholderPalette.box(chest, &"wood", Vector3(0.46, 0.27, 0.32), Vector3(0.0, 0.135, 0.0))
	PlaceholderPalette.box(chest, &"gold", Vector3(0.48, 0.06, 0.34), Vector3(0.0, 0.04, 0.0))
	for band_x: float in [-0.15, 0.15]:
		PlaceholderPalette.box(chest, &"gold", Vector3(0.06, 0.29, 0.34), Vector3(band_x, 0.135, 0.0))
	PlaceholderPalette.box(chest, &"wood_dark", Vector3(0.46, 0.09, 0.32), Vector3(0.0, 0.36, -0.13), Vector3(-46.0, 0.0, 0.0))
	PlaceholderPalette.box(chest, &"gold_bright", Vector3(0.10, 0.10, 0.05), Vector3(0.0, 0.27, 0.165))
	for coin_i: int in range(4):
		PlaceholderPalette.sphere(chest, &"gold_bright", 0.05, 0.07, Vector3(-0.12 + 0.08 * float(coin_i), 0.275 + 0.02 * float(coin_i % 2), 0.02), Vector3.ZERO, 6, 2)
	# Crate, sack and barrel tucked around the stall corners.
	BuildingVisualKit.crate(root, Vector3(-0.72, 0.20, -0.48), 0.40, 12.0)
	BuildingVisualKit.sack(root, Vector3(-0.34, 0.20, -0.50), 0.15)
	BuildingVisualKit.barrel(root, Vector3(0.94, 0.20, 0.36), 0.165, 0.46)
	# Blue pennant flying from a mast on the rear-right post, above the awning.
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.032, 0.040, 0.74, Vector3(1.06, 2.80, -0.92), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.055, 0.10, Vector3(1.06, 3.20, -0.92), Vector3.ZERO, 6, 3)
	BuildingVisualKit.pennant(root, "Banner", Vector3(1.06, 3.02, -0.92), 0.46, 0.24, -1.0)
	return root


static func build_tavern() -> Node3D:
	var root := BuildingVisualKit.root("TavernBuildingModel")
	# Stone plinth, ashlar ground floor and corner quoins.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.70, 0.26, 2.30), Vector3(0.0, 0.13, -0.05))
	PlaceholderPalette.box(root, &"stone", Vector3(2.36, 1.46, 1.90), Vector3(0.0, 0.99, -0.08))
	PlaceholderPalette.box(root, &"stone_light", Vector3(2.44, 0.15, 1.98), Vector3(0.0, 0.34, -0.08))
	for side: float in [-1.0, 1.0]:
		for corner_z: float in [-1.01, 0.85]:
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.21, 1.44, 0.21), Vector3(side * 1.16, 0.99, corner_z))
	# Jetty beam and jettied plaster upper storey with timber framing.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(2.60, 0.16, 2.14), Vector3(0.0, 1.74, -0.06))
	PlaceholderPalette.box(root, &"plaster", Vector3(2.56, 1.18, 2.10), Vector3(0.0, 2.39, -0.06))
	for side: float in [-1.0, 1.0]:
		for post_z: float in [-1.08, 0.96]:
			PlaceholderPalette.box(root, &"wood_dark", Vector3(0.125, 1.20, 0.125), Vector3(side * 1.255, 2.39, post_z))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.11, 0.11, 2.14), Vector3(side * 1.26, 2.98, -0.06))
		PlaceholderPalette.box(root, &"wood", Vector3(0.07, 0.86, 0.07), Vector3(side * 1.285, 2.36, -0.10), Vector3(38.0, 0.0, 0.0))
		for stud_z: float in [-0.55, 0.42]:
			PlaceholderPalette.box(root, &"wood_dark", Vector3(0.085, 1.18, 0.085), Vector3(side * 1.285, 2.39, stud_z))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(2.60, 0.11, 0.11), Vector3(0.0, 2.98, 0.98))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(2.60, 0.11, 0.11), Vector3(0.0, 2.98, -1.10))
	# Blue banner hung on the left corner post, clear of the windows.
	BuildingVisualKit.banner(root, "Banner", Vector3(-1.13, 2.48, 1.03), 0.32, 0.70)
	# Gable roof, ridge along Z so the front shows a timber-framed plaster gable.
	for side: float in [-1.0, 1.0]:
		var slope := PlaceholderPalette.group(root, "RoofSlope", Vector3(side * 0.715, 3.64, -0.08), Vector3(0.0, 0.0, side * -44.5))
		PlaceholderPalette.box(slope, &"roof_plum", Vector3(2.12, 0.12, 2.36), Vector3.ZERO)
		for row_i: int in range(5):
			PlaceholderPalette.box(slope, &"cloth_wine", Vector3(0.065, 0.045, 2.38), Vector3(-0.95 + 0.38 * float(row_i), 0.065, 0.0))
		PlaceholderPalette.box(slope, &"cloth_wine", Vector3(0.11, 0.17, 2.40), Vector3(1.03, 0.02, 0.0))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.09, 0.10, 2.38), Vector3(side * 1.49, 2.94, -0.08))
		PlaceholderPalette.prism(root, &"plaster_dark", Vector3(2.44, 1.30, 0.10), Vector3(0.0, 3.60, 0.985))
		PlaceholderPalette.prism(root, &"plaster_dark", Vector3(2.44, 1.30, 0.10), Vector3(0.0, 3.60, -1.105))
		BuildingVisualKit.beam(root, &"wood_dark", Vector3(0.0, 4.28, 1.08), Vector3(side * 1.42, 2.92, 1.08), 0.10, 0.16, "BargeBoard")
		BuildingVisualKit.beam(root, &"wood_dark", Vector3(0.0, 4.28, -1.20), Vector3(side * 1.42, 2.92, -1.20), 0.10, 0.16, "BargeBoard")
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.17, 0.14, 2.44), Vector3(0.0, 4.32, -0.08))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.065, 0.11, Vector3(0.0, 4.34, 1.10), Vector3.ZERO, 6, 3)
	# Gable framing: king post, collar beam and round attic window.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 1.24, 0.08), Vector3(0.0, 3.56, 1.025))
	PlaceholderPalette.box(root, &"wood", Vector3(1.36, 0.09, 0.085), Vector3(0.0, 3.22, 1.03))
	for side: float in [-1.0, 1.0]:
		BuildingVisualKit.beam(root, &"wood", Vector3(side * 0.64, 3.22, 1.04), Vector3(side * 0.44, 3.52, 1.04), 0.07, 0.07, "GableBrace")
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.095, 1.14, 0.07), Vector3(0.0, 2.42, 1.0))
	PlaceholderPalette.cylinder(root, &"window_glow", 0.155, 0.155, 0.08, Vector3(0.0, 3.72, 1.03), Vector3(90.0, 0.0, 0.0), 12)
	PlaceholderPalette.torus(root, &"wood_dark", 0.15, 0.205, Vector3(0.0, 3.72, 1.055), Vector3(90.0, 0.0, 0.0), 12, 4)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.045, 0.30, 0.05), Vector3(0.0, 3.72, 1.075))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.30, 0.045, 0.05), Vector3(0.0, 3.72, 1.075))
	# Stone chimney rising from the rear-right slope with smoke puffs.
	PlaceholderPalette.box(root, &"stone", Vector3(0.42, 1.58, 0.42), Vector3(0.72, 3.42, -0.66))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.52, 0.13, 0.52), Vector3(0.72, 4.14, -0.66))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.56, 0.05, 0.56), Vector3(0.72, 4.07, -0.66))
	PlaceholderPalette.box(root, &"soot", Vector3(0.30, 0.09, 0.30), Vector3(0.72, 4.225, -0.66))
	PlaceholderPalette.sphere(root, &"smoke", 0.115, 0.20, Vector3(0.80, 4.26, -0.68), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"smoke", 0.08, 0.14, Vector3(0.92, 4.35, -0.63), Vector3.ZERO, 5, 2)
	# Front door: timber surround, plank leaf, iron bands, ring pull and stone steps.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.76, 1.22, 0.10), Vector3(-0.46, 0.96, 0.875))
	PlaceholderPalette.box(root, &"wood", Vector3(0.62, 1.10, 0.08), Vector3(-0.46, 0.94, 0.91))
	for strap_y: float in [0.58, 1.24]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.62, 0.065, 0.03), Vector3(-0.46, strap_y, 0.955))
	PlaceholderPalette.torus(root, &"gold", 0.048, 0.085, Vector3(-0.27, 0.92, 0.965), Vector3(90.0, 0.0, 0.0), 8, 4)
	PlaceholderPalette.box(root, &"stone", Vector3(0.94, 0.14, 0.32), Vector3(-0.46, 0.07, 1.23))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.80, 0.10, 0.18), Vector3(-0.46, 0.21, 1.11))
	# Warm ground-floor window with blue shutters.
	BuildingVisualKit.window(root, Vector3(0.50, 1.10, 0.875), 0.52, 0.52, 0.0, true, &"wood_dark")
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.15, 0.60, 0.055), Vector3(0.50 + side * 0.375, 1.10, 0.90))
		PlaceholderPalette.box(root, &"gold", Vector3(0.16, 0.055, 0.06), Vector3(0.50 + side * 0.375, 1.36, 0.90))
	# Upper-front shuttered windows with flower boxes and a centre stud.
	for side: float in [-1.0, 1.0]:
		BuildingVisualKit.window(root, Vector3(side * 0.46, 2.42, 0.995), 0.36, 0.46, 0.0, true, &"wood_dark")
		for shutter_side: float in [-1.0, 1.0]:
			PlaceholderPalette.box(root, &"team_blue", Vector3(0.13, 0.54, 0.05), Vector3(side * 0.46 + shutter_side * 0.295, 2.42, 1.01))
			PlaceholderPalette.box(root, &"gold", Vector3(0.14, 0.05, 0.055), Vector3(side * 0.46 + shutter_side * 0.295, 2.65, 1.01))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.52, 0.12, 0.15), Vector3(side * 0.46, 2.10, 1.07))
		for bloom_i: int in range(2):
			PlaceholderPalette.sphere(root, &"leaf_green", 0.08, 0.14, Vector3(side * 0.46 - 0.08 + 0.16 * float(bloom_i), 2.19, 1.08), Vector3.ZERO, 6, 2)
			PlaceholderPalette.sphere(root, &"berry_red" if (bloom_i + (1 if side > 0.0 else 0)) % 2 == 0 else &"gold_bright", 0.045, 0.07, Vector3(side * 0.46 - 0.08 + 0.16 * float(bloom_i), 2.26, 1.12), Vector3.ZERO, 5, 2)
	# Hanging mug sign on an iron bracket projecting from the visible right side wall.
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.42, 0.06, 0.06), Vector3(1.42, 2.82, 0.34))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.07, 0.30, 0.12), Vector3(1.24, 2.82, 0.34))
	BuildingVisualKit.beam(root, &"iron_dark", Vector3(1.24, 2.52, 0.34), Vector3(1.56, 2.80, 0.34), 0.045, 0.045, "SignBrace")
	for chain_x: float in [1.38, 1.56]:
		PlaceholderPalette.box(root, &"rope", Vector3(0.022, 0.13, 0.022), Vector3(chain_x, 2.73, 0.34))
	var sign := PlaceholderPalette.group(root, "MugSign", Vector3(1.48, 2.56, 0.34), Vector3(0.0, 90.0, 3.0))
	PlaceholderPalette.box(sign, &"wood", Vector3(0.42, 0.40, 0.06), Vector3.ZERO)
	for frame_y: float in [-0.20, 0.20]:
		PlaceholderPalette.box(sign, &"wood_dark", Vector3(0.46, 0.065, 0.075), Vector3(0.0, frame_y, 0.0))
	PlaceholderPalette.box(sign, &"gold", Vector3(0.34, 0.045, 0.075), Vector3(0.0, -0.13, 0.02))
	PlaceholderPalette.cylinder(sign, &"cloth_cream", 0.085, 0.075, 0.21, Vector3(-0.03, 0.0, 0.06), Vector3.ZERO, 8)
	PlaceholderPalette.torus(sign, &"cloth_cream", 0.055, 0.092, Vector3(0.095, 0.0, 0.06), Vector3(0.0, 0.0, 90.0), 8, 4)
	PlaceholderPalette.sphere(sign, &"cloth_white", 0.095, 0.11, Vector3(-0.03, 0.115, 0.06), Vector3.ZERO, 7, 2)
	PlaceholderPalette.sphere(sign, &"cloth_white", 0.055, 0.08, Vector3(0.05, 0.10, 0.06), Vector3.ZERO, 5, 2)
	# Bench under the ground-floor window and a barrel by the right corner.
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.70, 0.075, 0.27), Vector3(0.42, 0.40, 0.985))
	for leg_x: float in [0.18, 0.74]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.085, 0.38, 0.23), Vector3(leg_x - 0.04, 0.19, 0.985))
	BuildingVisualKit.barrel(root, Vector3(0.90, 0.0, 0.76), 0.14, 0.38)
	return root
