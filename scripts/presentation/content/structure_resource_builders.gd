class_name StructureResourceBuilders
extends RefCounted
## Legacy resource node fallback models: wood, stone and gold. Primitive-only,
## grounded at y = 0 with claim accents facing +Z.

const PropKit := preload("res://scripts/presentation/content/structure_prop_kit.gd")

const WOOD_LOG_LAYOUT: Array[Vector3] = [Vector3(0.0, 0.22, 0.26), Vector3(0.0, 0.22, -0.26), Vector3(0.0, 0.60, 0.0)]
const WOOD_FERNS: Array[Vector3] = [Vector3(-1.72, 0.28, -0.92), Vector3(-1.20, 0.22, -1.02), Vector3(0.92, 0.20, 0.78)]
const WOOD_MUSHROOMS: Array[Vector3] = [Vector3(1.06, 0.12, 0.64), Vector3(1.22, 0.10, 0.76), Vector3(0.90, 0.09, 0.52)]
const WOOD_CHIPS: Array[Vector3] = [Vector3(0.92, 0.03, 0.12), Vector3(1.06, 0.03, 0.34), Vector3(2.24, 0.03, 0.30), Vector3(2.12, 0.03, 0.56)]
const STONE_CRACKS: Array[Vector4] = [Vector4(-0.22, 0.78, 0.84, 24.0), Vector4(0.34, 0.46, 0.76, -18.0), Vector4(-0.98, 0.52, 0.62, 12.0), Vector4(1.02, 0.40, 0.58, -14.0)]
const STONE_CAPS: Array[Vector4] = [Vector4(0.12, 1.23, -0.16, 0.30), Vector4(-0.94, 0.94, 0.28, 0.24), Vector4(0.96, 0.82, 0.24, 0.22)]
const STONE_PEBBLES: Array[Vector4] = [Vector4(-0.24, 0.34, 0.10, 0.14), Vector4(0.86, 0.46, 0.09, 0.12), Vector4(-1.44, 1.22, 0.11, 0.15), Vector4(1.34, -0.56, 0.10, 0.13), Vector4(0.52, -1.22, 0.12, 0.16), Vector4(-1.82, 0.86, 0.11, 0.12)]
const GOLD_NUGGETS: Array[Vector4] = [Vector4(-0.70, 1.16, 0.10, 0.10), Vector4(0.66, 1.08, 0.08, 0.09), Vector4(1.46, 0.74, 0.12, 0.12), Vector4(-1.42, 0.64, 0.10, 0.09), Vector4(0.36, 1.24, 0.07, 0.08)]
const GOLD_MOTES: Array[Vector3] = [Vector3(-0.16, 1.24, 0.62), Vector3(0.50, 1.10, 0.56), Vector3(-0.92, 0.98, 0.56), Vector3(1.06, 0.90, 0.52), Vector3(0.16, 1.42, 0.20)]


static func build_wood_resource() -> Node3D:
	var root := PropKit.new_root("WoodResourceModel")
	# Pyramid stack of cut logs with visible pale ends.
	for log_pos: Vector3 in WOOD_LOG_LAYOUT:
		PlaceholderPalette.cylinder(root, &"bark", 0.22, 0.22, 2.0, Vector3(-0.25, log_pos.y, log_pos.z), Vector3(0.0, 0.0, 90.0), 7)
		PlaceholderPalette.cylinder(root, &"log_end", 0.185, 0.185, 2.05, Vector3(-0.25, log_pos.y, log_pos.z), Vector3(0.0, 0.0, 90.0), 7)
	# Stump with roots and an embedded axe.
	PlaceholderPalette.cylinder(root, &"bark", 0.40, 0.48, 0.70, Vector3(1.65, 0.35, 0.10), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(root, &"log_end", 0.365, 0.365, 0.08, Vector3(1.65, 0.72, 0.10), Vector3.ZERO, 7)
	PlaceholderPalette.box(root, &"bark", Vector3(0.62, 0.18, 0.20), Vector3(1.65, 0.09, 0.52), Vector3(0.0, 20.0, 0.0))
	PlaceholderPalette.box(root, &"bark", Vector3(0.56, 0.18, 0.20), Vector3(2.02, 0.09, -0.12), Vector3(0.0, 68.0, 0.0))
	PlaceholderPalette.box(root, &"bark", Vector3(0.56, 0.18, 0.20), Vector3(1.26, 0.09, -0.08), Vector3(0.0, -62.0, 0.0))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.065, 0.72, 0.065), Vector3(1.84, 1.04, 0.12), Vector3(0.0, 0.0, -28.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.36, 0.20, 0.09), Vector3(1.62, 0.80, 0.12), Vector3(0.0, 0.0, -28.0))
	# Fresh cut rounds on the ground and a low bush behind.
	PlaceholderPalette.cylinder(root, &"log_end", 0.20, 0.20, 0.14, Vector3(-1.55, 0.07, 0.70), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(root, &"log_end", 0.17, 0.17, 0.13, Vector3(-1.15, 0.065, 0.92), Vector3.ZERO, 7)
	PlaceholderPalette.sphere(root, &"leaf_dark", 0.40, 0.62, Vector3(-1.45, 0.30, -0.55), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"leaf_green", 0.30, 0.50, Vector3(-1.02, 0.24, -0.78), Vector3.ZERO, 6, 3)
	# Beauty pass: growth rings, bark seams, rope binding, split firewood, axe glint, moss and mushrooms.
	for log_z: float in [0.26, -0.26]:
		PlaceholderPalette.torus(root, &"wood_dark", 0.20, 0.24, Vector3(1.30, 0.22, log_z), Vector3(0.0, 0.0, 90.0), 10, 4)
		PlaceholderPalette.cylinder(root, &"log_end", 0.11, 0.11, 0.05, Vector3(1.80, 0.22, log_z), Vector3(0.0, 0.0, 90.0), 7)
	PlaceholderPalette.cylinder(root, &"log_end", 0.12, 0.12, 0.05, Vector3(1.80, 0.60, 0.0), Vector3(0.0, 0.0, 90.0), 7)
	for rope_x: float in [-0.66, 0.20]:
		PlaceholderPalette.torus(root, &"cloth_cream", 0.235, 0.30, Vector3(rope_x, 0.58, 0.0), Vector3(0.0, 0.0, 90.0), 8, 4)
		PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.08, 0.13, 0.08), Vector3(rope_x, 0.30, 0.24))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.10, 0.24, 0.11), Vector3(1.48, 0.82, 0.12), Vector3(0.0, 0.0, -28.0))
	PlaceholderPalette.box(root, &"bark", Vector3(0.50, 0.26, 0.30), Vector3(-1.90, 0.13, -0.06), Vector3(0.0, 18.0, 0.0))
	PlaceholderPalette.box(root, &"plank_light", Vector3(0.34, 0.24, 0.28), Vector3(-1.94, 0.13, 0.36), Vector3(0.0, -26.0, 0.0))
	PlaceholderPalette.box(root, &"log_end", Vector3(0.36, 0.20, 0.28), Vector3(-1.92, 0.11, 0.76), Vector3(0.0, 40.0, 0.0))
	# Fern fronds, pale blossoms, moss and red-capped mushrooms around the stump and log pile.
	for fern: Vector3 in WOOD_FERNS:
		PlaceholderPalette.prism(root, &"leaf_green", Vector3(0.22, 0.38, 0.07), fern, Vector3(24.0, 35.0, 12.0))
		PlaceholderPalette.prism(root, &"forest_light", Vector3(0.18, 0.32, 0.07), fern + Vector3(0.14, 0.02, -0.06), Vector3(20.0, -28.0, -18.0))
		PlaceholderPalette.sphere(root, &"cloth_white", 0.055, 0.10, fern + Vector3(-0.04, 0.22, 0.16), Vector3.ZERO, 5, 2)
	PlaceholderPalette.sphere(root, &"moss", 0.22, 0.16, Vector3(1.42, 0.62, 0.08), Vector3.ZERO, 6, 2)
	PlaceholderPalette.sphere(root, &"leaf_green", 0.16, 0.13, Vector3(1.64, 0.72, 0.10), Vector3.ZERO, 6, 2)
	for mushroom: Vector3 in WOOD_MUSHROOMS:
		PlaceholderPalette.cylinder(root, &"cloth_cream", 0.045, 0.06, 0.16, mushroom, Vector3.ZERO, 6)
		PlaceholderPalette.sphere(root, &"target_red", 0.095, 0.14, mushroom + Vector3(0.0, 0.11, 0.0), Vector3.ZERO, 6, 2)
	# Chopped wood chips and a blue forester ribbon on the stump.
	for chip: Vector3 in WOOD_CHIPS:
		PlaceholderPalette.box(root, &"plank_light", Vector3(0.20, 0.045, 0.09), chip, Vector3(0.0, 24.0 + chip.x * 20.0, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.16, 0.26, 0.05), Vector3(1.65, 0.42, 0.50))
	PlaceholderPalette.box(root, &"gold", Vector3(0.18, 0.05, 0.055), Vector3(1.65, 0.33, 0.50))
	return root


static func build_stone_resource() -> Node3D:
	var root := PropKit.new_root("StoneResourceModel")
	# Cluster of chunky faceted boulders.
	PlaceholderPalette.sphere(root, &"rock", 0.85, 1.36, Vector3(0.0, 0.58, -0.10), Vector3(0.0, 20.0, 0.0), 6, 3)
	PlaceholderPalette.sphere(root, &"rock_dark", 0.65, 1.06, Vector3(-0.98, 0.44, 0.30), Vector3(12.0, 40.0, 0.0), 6, 3)
	PlaceholderPalette.sphere(root, &"rock_light", 0.60, 0.94, Vector3(0.98, 0.38, 0.25), Vector3(0.0, 70.0, 14.0), 6, 3)
	PlaceholderPalette.sphere(root, &"rock", 0.68, 1.02, Vector3(0.28, 0.42, -0.80), Vector3(0.0, 10.0, 0.0), 6, 3)
	PlaceholderPalette.sphere(root, &"rock_light", 0.32, 0.48, Vector3(0.55, 0.18, 0.98), Vector3.ZERO, 5, 2)
	PlaceholderPalette.sphere(root, &"rock", 0.27, 0.42, Vector3(-0.50, 0.16, 1.02), Vector3.ZERO, 5, 2)
	PlaceholderPalette.sphere(root, &"rock_dark", 0.25, 0.38, Vector3(1.58, 0.14, 0.80), Vector3.ZERO, 5, 2)
	PlaceholderPalette.sphere(root, &"rock", 0.31, 0.46, Vector3(-1.62, 0.18, -0.28), Vector3.ZERO, 5, 2)
	# Dressed quarry blocks ready for hauling.
	PlaceholderPalette.box(root, &"stone", Vector3(0.74, 0.50, 0.62), Vector3(-1.52, 0.25, 0.74), Vector3(0.0, 16.0, 0.0))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.56, 0.42, 0.50), Vector3(-1.36, 0.60, 0.66), Vector3(0.0, -12.0, 0.0))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.0, 0.20, 0.78), Vector3(0.15, 0.10, 1.22), Vector3(0.0, 12.0, 0.0))
	# Pickaxe leaning against the right boulder.
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.065, 0.92, 0.065), Vector3(1.92, 0.48, 0.86), Vector3(0.0, 0.0, 28.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.62, 0.13, 0.10), Vector3(2.13, 0.89, 0.86), Vector3(0.0, 0.0, -62.0))
	# Beauty pass: strata cracks, chisel marks, moss caps, pebbles, quarry Wedges and a work lantern.
	for crack: Vector4 in STONE_CRACKS:
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.09, 0.46, 0.07), Vector3(crack.x, crack.y, crack.z), Vector3(0.0, 0.0, crack.w))
		PlaceholderPalette.box(root, &"soot", Vector3(0.035, 0.42, 0.08), Vector3(crack.x, crack.y, crack.z + 0.01), Vector3(0.0, 0.0, crack.w))
	for cap: Vector4 in STONE_CAPS:
		var cap_radius: float = cap.w
		PlaceholderPalette.sphere(root, &"moss", cap_radius, cap_radius * 1.2, Vector3(cap.x, cap.y, cap.z), Vector3(0.0, 20.0, 0.0), 6, 2)
		PlaceholderPalette.sphere(root, &"leaf_green", cap_radius * 0.55, cap_radius * 0.7, Vector3(cap.x + 0.16, cap.y - 0.04, cap.z + 0.12), Vector3.ZERO, 5, 2)
	for pebble: Vector4 in STONE_PEBBLES:
		var pebble_radius: float = pebble.w
		PlaceholderPalette.sphere(root, &"rock_light" if int(absf(pebble.x) * 10.0) % 2 == 0 else &"rock_dark", pebble_radius, pebble_radius * 1.5, Vector3(pebble.x, pebble_radius * 0.5, pebble.y), Vector3(0.0, pebble.x * 60.0, 0.0), 5, 2)
	# Wooden mallet and iron wedges on the dressed blocks, plus a glowing quarry lantern on the pickaxe handle.
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.08, 0.52, 0.08), Vector3(-0.78, 0.72, 0.74), Vector3(0.0, 0.0, 34.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.28, 0.18, 0.18), Vector3(-0.92, 0.94, 0.74), Vector3(0.0, 0.0, 34.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.24, 0.075, 0.09), Vector3(-0.42, 0.85, 0.72), Vector3(0.0, 0.0, -22.0))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.10, 0.04, 0.06), Vector3(-0.31, 0.88, 0.72), Vector3(0.0, 0.0, -22.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.22, 0.07, 0.09), Vector3(1.90, 0.20, 0.90), Vector3(0.0, 0.0, 16.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.08, 0.62, 0.08), Vector3(1.84, 1.14, 0.86), Vector3(0.0, 0.0, -28.0))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.05, 0.24, 0.05), Vector3(1.66, 1.36, 0.86), Vector3(0.0, 0.0, 22.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.15, 0.06, 0.15), Vector3(1.60, 1.26, 0.86))
	PlaceholderPalette.box(root, &"window_glow", Vector3(0.10, 0.15, 0.10), Vector3(1.60, 1.16, 0.86))
	# Small blue claim post with flag on the left.
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.035, 0.045, 1.16, Vector3(-1.96, 0.58, -0.80), Vector3.ZERO, 5)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.40, 0.24, 0.045), Vector3(-1.74, 1.02, -0.80))
	PlaceholderPalette.box(root, &"gold", Vector3(0.42, 0.05, 0.055), Vector3(-1.74, 0.88, -0.80))
	return root


static func build_gold_resource() -> Node3D:
	var root := PropKit.new_root("GoldResourceModel")
	# Darker ore boulders.
	PlaceholderPalette.sphere(root, &"rock_dark", 0.85, 1.32, Vector3(0.0, 0.56, -0.10), Vector3(0.0, 15.0, 0.0), 6, 3)
	PlaceholderPalette.sphere(root, &"rock", 0.65, 1.04, Vector3(-0.98, 0.43, 0.30), Vector3(10.0, 40.0, 0.0), 6, 3)
	PlaceholderPalette.sphere(root, &"rock_dark", 0.60, 0.92, Vector3(0.98, 0.37, 0.25), Vector3(0.0, 70.0, 12.0), 6, 3)
	PlaceholderPalette.sphere(root, &"rock", 0.62, 0.96, Vector3(0.32, 0.40, -0.82), Vector3(0.0, 10.0, 0.0), 6, 3)
	PlaceholderPalette.sphere(root, &"rock", 0.30, 0.45, Vector3(-0.52, 0.16, 0.98), Vector3.ZERO, 5, 2)
	PlaceholderPalette.sphere(root, &"rock_dark", 0.27, 0.42, Vector3(0.56, 0.15, 0.98), Vector3.ZERO, 5, 2)
	# Glowing gold veins across the boulder faces.
	PlaceholderPalette.box(root, &"gold_ore", Vector3(0.16, 0.62, 0.12), Vector3(-0.10, 0.74, 0.70), Vector3(8.0, 0.0, 24.0))
	PlaceholderPalette.box(root, &"gold_ore_bright", Vector3(0.12, 0.44, 0.10), Vector3(0.36, 0.64, 0.67), Vector3(0.0, 0.0, -36.0))
	PlaceholderPalette.box(root, &"gold_ore", Vector3(0.15, 0.52, 0.12), Vector3(-0.88, 0.56, 0.68), Vector3(0.0, 12.0, -20.0))
	PlaceholderPalette.box(root, &"gold_ore_bright", Vector3(0.12, 0.42, 0.10), Vector3(0.96, 0.50, 0.64), Vector3(0.0, -14.0, 30.0))
	PlaceholderPalette.box(root, &"gold_ore", Vector3(0.13, 0.38, 0.11), Vector3(0.40, 0.48, -0.24), Vector3(0.0, 0.0, -24.0))
	# Loose nuggets and ore chunks scattered at the base.
	PlaceholderPalette.sphere(root, &"gold_ore_bright", 0.17, 0.28, Vector3(-0.28, 0.13, 0.98), Vector3.ZERO, 5, 2)
	PlaceholderPalette.sphere(root, &"gold_ore", 0.15, 0.26, Vector3(0.24, 0.12, 1.08), Vector3.ZERO, 5, 2)
	PlaceholderPalette.sphere(root, &"gold_ore_bright", 0.14, 0.24, Vector3(-1.28, 0.11, 0.88), Vector3.ZERO, 5, 2)
	PlaceholderPalette.sphere(root, &"gold_ore", 0.15, 0.25, Vector3(1.12, 0.12, 0.86), Vector3.ZERO, 5, 2)
	PlaceholderPalette.box(root, &"gold_ore_bright", Vector3(0.28, 0.20, 0.24), Vector3(0.02, 0.15, 1.24), Vector3(18.0, 30.0, 12.0))
	# Small blue claim flag planted beside the outcrop.
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.035, 0.045, 1.2, Vector3(-1.72, 0.60, 0.10), Vector3.ZERO, 5)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.42, 0.26, 0.045), Vector3(-1.49, 1.06, 0.10))
	PlaceholderPalette.box(root, &"gold", Vector3(0.44, 0.05, 0.055), Vector3(-1.49, 0.91, 0.10))
	# Beauty pass: extra bright veins, glinting nuggets, sparkle motes, mine pick, ore crate and gold pan.
	PlaceholderPalette.box(root, &"gold_ore_bright", Vector3(0.12, 0.50, 0.11), Vector3(0.10, 0.86, -0.06), Vector3(0.0, 0.0, -28.0))
	PlaceholderPalette.box(root, &"gold_ore", Vector3(0.13, 0.36, 0.11), Vector3(-0.56, 0.72, -0.28), Vector3(0.0, 0.0, 32.0))
	PlaceholderPalette.box(root, &"gold_ore_bright", Vector3(0.11, 0.34, 0.10), Vector3(0.72, 0.34, -0.42), Vector3(0.0, 0.0, 20.0))
	for nugget: Vector4 in GOLD_NUGGETS:
		PlaceholderPalette.sphere(root, &"gold_ore_bright", nugget.w, nugget.w * 1.6, Vector3(nugget.x, nugget.y, nugget.z), Vector3.ZERO, 5, 2)
	# Twinkling gold motes drifting above the richest veins.
	for mote: Vector3 in GOLD_MOTES:
		PlaceholderPalette.sphere(root, &"gold_bright", 0.055, 0.11, mote, Vector3.ZERO, 5, 2)
	# Prospector's pickaxe leaning against the right boulder.
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.07, 0.94, 0.07), Vector3(1.78, 0.48, 0.92), Vector3(0.0, 0.0, 26.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.62, 0.13, 0.10), Vector3(1.98, 0.90, 0.92), Vector3(0.0, 0.0, -64.0))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.09, 0.17, 0.11), Vector3(2.24, 0.76, 0.92), Vector3(0.0, 0.0, -64.0))
	# Reinforced ore crate brimming with glowing gold chunks and a shallow pan beside it.
	PropKit.add_crate(root, Vector3(1.62, 0.0, 0.40), 0.52, -18.0, &"wood_light")
	for ore_i: int in range(3):
		var ore_i_f: float = float(ore_i)
		var ore_pair_f: float = float(ore_i % 2)
		PlaceholderPalette.sphere(root, &"gold_ore_bright" if ore_i % 2 == 0 else &"gold_ore", 0.14, 0.24, Vector3(1.56 + 0.14 * ore_i_f, 0.60, 0.40 + 0.10 * ore_pair_f), Vector3.ZERO, 5, 2)
	PlaceholderPalette.cylinder(root, &"iron_dark", 0.26, 0.20, 0.09, Vector3(1.36, 0.05, 0.96), Vector3.ZERO, 9)
	PlaceholderPalette.cylinder(root, &"gold_ore_bright", 0.18, 0.15, 0.05, Vector3(1.36, 0.095, 0.96), Vector3.ZERO, 8)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.07, 0.07, 0.40), Vector3(1.14, 0.08, 1.02), Vector3(0.0, -28.0, 0.0))
	# Small hanging lantern on the claim flag pole and a second claim pennant.
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.24, 0.06, 0.06), Vector3(-1.84, 1.12, 0.10))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.14, 0.18, 0.14), Vector3(-1.94, 1.02, 0.10))
	PlaceholderPalette.box(root, &"window_glow", Vector3(0.11, 0.14, 0.15), Vector3(-1.94, 1.02, 0.10))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.075, 0.13, Vector3(-1.72, 1.22, 0.10), Vector3.ZERO, 6, 3)
	return root
