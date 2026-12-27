class_name NationLodgeVisuals
extends RefCounted
## Wardengrove Lodge (Thornwood): mossy timber lodge under a layered leaf roof
## with a carved antler totem. Primitives only, grounded, front +Z, centred.


static func build() -> Node3D:
	var root: Node3D = CharacterModelFactory._new_root("WardengroveLodgeBuildingModel")
	# Stone footing and mossy corner boulders.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.46, 0.14, 2.30), Vector3(0.0, 0.07, -0.04))
	for rock: Array in [[-1.10, 0.15, -0.98, 0.15], [-1.12, 0.13, 0.58, 0.13]]:
		PlaceholderPalette.sphere(root, &"stone", float(rock[3]), float(rock[3]) * 2.0, Vector3(float(rock[0]), float(rock[1]), float(rock[2])), Vector3.ZERO, 6, 3)
		PlaceholderPalette.sphere(root, &"moss", float(rock[3]) * 0.72, float(rock[3]) * 1.44, Vector3(float(rock[0]) + 0.03, float(rock[1]) + float(rock[3]) * 0.6, float(rock[2]) - 0.03), Vector3.ZERO, 6, 3)
	# Timber log cabin with notched log ends and plank bands.
	PlaceholderPalette.box(root, &"wood", Vector3(1.80, 1.48, 1.40), Vector3(-0.18, 0.88, -0.26))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.86, 0.22, 1.46), Vector3(-0.18, 0.25, -0.26))
	for corner_x: float in [-1.05, 0.69]:
		for corner_z: float in [-0.93, 0.41]:
			for log_i: int in range(2):
				PlaceholderPalette.cylinder(root, &"log_end", 0.10, 0.10, 0.20, Vector3(corner_x, 0.62 + 0.52 * float(log_i), corner_z), Vector3(0.0, 0.0, 90.0), 8)
	# Door with pale timber frame, iron straps, amber ring and team-blue emblem.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.68, 1.14, 0.10), Vector3(-0.24, 0.86, 0.47))
	PlaceholderPalette.box(root, &"plank", Vector3(0.52, 1.00, 0.05), Vector3(-0.24, 0.84, 0.525))
	for batten_x: float in [-0.38, -0.10]:
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.05, 1.00, 0.03), Vector3(batten_x, 0.84, 0.558))
	for jamb_x: float in [-0.60, 0.12]:
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.09, 1.18, 0.12), Vector3(jamb_x, 0.86, 0.47))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.86, 0.11, 0.13), Vector3(-0.24, 1.44, 0.47))
	for hinge_y: float in [0.56, 1.12]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.42, 0.055, 0.045), Vector3(-0.24, hinge_y, 0.56))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.19, 0.19, 0.04), Vector3(-0.24, 0.92, 0.57), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.torus(root, &"amber", 0.05, 0.08, Vector3(-0.045, 0.82, 0.58), Vector3(90.0, 0.0, 0.0), 8, 4)
	# Porch deck, step, posts with braces and a leafy porch gable.
	PlaceholderPalette.box(root, &"plank", Vector3(1.74, 0.08, 0.40), Vector3(-0.18, 0.18, 0.62))
	PlaceholderPalette.box(root, &"stone", Vector3(0.86, 0.10, 0.20), Vector3(-0.18, 0.05, 0.99))
	for post_x: float in [-0.92, 0.56]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 1.56, 0.10), Vector3(post_x, 0.92, 0.78))
		PlaceholderPalette.box(root, &"gold", Vector3(0.15, 0.07, 0.15), Vector3(post_x, 1.60, 0.78))
		var inward: float = 1.0 if post_x < 0.0 else -1.0
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.07, 0.36, 0.07), Vector3(post_x + inward * 0.13, 1.52, 0.78), Vector3(0.0, 0.0, inward * 45.0))
	PlaceholderPalette.box(root, &"wood_light", Vector3(1.70, 0.10, 0.12), Vector3(-0.18, 1.74, 0.78))
	PlaceholderPalette.prism(root, &"forest_dark", Vector3(1.86, 0.54, 0.62), Vector3(-0.18, 2.03, 0.68))
	PlaceholderPalette.prism(root, &"leaf_cloak", Vector3(0.24, 0.34, 0.56), Vector3(-0.18, 2.03, 0.68))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.07, 0.11, Vector3(-0.18, 2.34, 0.97), Vector3.ZERO, 6, 3)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_light", Vector3(1.08, 0.085, 0.10), Vector3(-0.18 + side * 0.465, 2.02, 0.985), Vector3(0.0, 0.0, side * -30.1))
	# Steep forest-green gable roof with amber-lit round attic window.
	PlaceholderPalette.prism(root, &"forest_dark", Vector3(2.24, 1.56, 1.84), Vector3(-0.18, 2.40, -0.26))
	PlaceholderPalette.torus(root, &"wood_dark", 0.10, 0.15, Vector3(-0.18, 2.66, 0.675), Vector3(90.0, 0.0, 0.0), 10, 4)
	PlaceholderPalette.cylinder(root, &"window_glow", 0.10, 0.10, 0.05, Vector3(-0.18, 2.66, 0.675), Vector3(90.0, 0.0, 0.0), 8)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.035, 0.22, 0.04), Vector3(-0.18, 2.66, 0.71))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.22, 0.035, 0.04), Vector3(-0.18, 2.66, 0.71))
	# Layered leaf roof: overlapping tiles on both slopes, eave fringe and ridge crest.
	var leaf: Node3D = PlaceholderPalette.group(root, "LeafRoof", Vector3(-0.18, 3.18, -0.26))
	var tile_mats: Array[StringName] = [&"leaf_cloak", &"forest_green", &"moss", &"leaf_green"]
	for side: float in [-1.0, 1.0]:
		var slope := Vector3(side * 0.578, -0.816, 0.0)
		var normal := Vector3(side * 0.816, 0.578, 0.0)
		for row: int in range(4):
			var dist: float = 0.34 + 0.44 * float(row)
			for col: int in range(3):
				var z_off: float = -0.56 + 0.56 * float(col) + (0.07 if row % 2 == 1 else 0.0)
				var tile_mat: StringName = tile_mats[(row + col) % 4]
				PlaceholderPalette.box(leaf, tile_mat, Vector3(0.44, 0.07, 0.54), slope * dist + normal * 0.07 + Vector3(0.0, 0.0, z_off), Vector3(0.0, 0.0, side * -54.7))
		for tip_z: float in [-0.60, 0.0, 0.60]:
			var tip_mat: StringName = &"leaf_cloak" if tip_z != 0.0 else &"leaf_green"
			PlaceholderPalette.prism(leaf, tip_mat, Vector3(0.22, 0.34, 0.34), Vector3(side * 1.07, -1.62, tip_z), Vector3(0.0, 0.0, side * 142.0))
	PlaceholderPalette.box(leaf, &"wood_dark", Vector3(0.12, 0.12, 1.88), Vector3(0.0, 0.06, 0.0))
	for crest_i: int in range(4):
		var crest_mat: StringName = tile_mats[crest_i % 4]
		PlaceholderPalette.prism(leaf, crest_mat, Vector3(0.22, 0.32, 0.30), Vector3(0.0, 0.24, -0.66 + 0.44 * float(crest_i)), Vector3(0.0, 0.0, -9.0 + 6.0 * float(crest_i)))
	for clump: Array in [[0.92, 0.12, -0.30, 0.13], [1.24, 0.13, 0.04, 0.15], [1.04, 0.12, 0.38, 0.12]]:
		var cd: float = float(clump[0])
		var cpos: Vector3 = Vector3(0.578 * cd + 0.816 * float(clump[1]), -0.816 * cd + 0.578 * float(clump[1]), float(clump[2]))
		PlaceholderPalette.sphere(leaf, &"moss", float(clump[3]), float(clump[3]) * 1.9, cpos, Vector3.ZERO, 7, 3)
	# Hanging team-blue lodge banner beneath the porch beam.
	var banner: Node3D = PlaceholderPalette.group(root, "LodgeBanner", Vector3(0.36, 1.66, 0.86))
	PlaceholderPalette.cylinder(banner, &"gold", 0.03, 0.03, 0.52, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, 90.0), 6)
	PlaceholderPalette.sphere(banner, &"gold_bright", 0.06, 0.10, Vector3(-0.27, 0.0, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(banner, &"gold_bright", 0.06, 0.10, Vector3(0.27, 0.0, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(banner, &"team_blue", Vector3(0.36, 0.58, 0.035), Vector3(0.0, -0.33, 0.01))
	PlaceholderPalette.box(banner, &"team_blue_light", Vector3(0.11, 0.46, 0.04), Vector3(0.0, -0.33, 0.015))
	PlaceholderPalette.box(banner, &"gold_bright", Vector3(0.14, 0.14, 0.04), Vector3(0.0, -0.30, 0.025), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(banner, &"team_blue_dark", Vector3(0.06, 0.06, 0.045), Vector3(0.0, -0.30, 0.03), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(banner, &"gold", Vector3(0.38, 0.055, 0.045), Vector3(0.0, -0.63, 0.012))
	PlaceholderPalette.prism(banner, &"team_blue_dark", Vector3(0.36, 0.20, 0.035), Vector3(0.0, -0.75, 0.01), Vector3(0.0, 0.0, 180.0))
	# Carved antler totem at the right front: banded post, leafy collar, stag
	# skull with amber eyes, branching bone antlers and team-blue streamers.
	var totem: Node3D = PlaceholderPalette.group(root, "AntlerTotem", Vector3(0.84, 0.14, 0.84))
	PlaceholderPalette.cylinder(totem, &"wood_dark", 0.075, 0.12, 2.70, Vector3(0.0, 1.35, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.torus(totem, &"gold", 0.075, 0.13, Vector3(0.0, 0.30, 0.0), Vector3.ZERO, 10, 4)
	PlaceholderPalette.torus(totem, &"amber", 0.078, 0.13, Vector3(0.0, 1.22, 0.0), Vector3.ZERO, 10, 4)
	PlaceholderPalette.torus(totem, &"leaf_cloak", 0.08, 0.155, Vector3(0.0, 2.06, 0.0), Vector3.ZERO, 10, 4)
	PlaceholderPalette.prism(totem, &"leaf_cloak", Vector3(0.25, 0.40, 0.08), Vector3(0.0, 2.03, 0.12), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.prism(totem, &"leaf_green", Vector3(0.21, 0.34, 0.08), Vector3(0.12, 2.05, 0.05), Vector3(0.0, 42.0, 180.0))
	PlaceholderPalette.sphere(totem, &"bone", 0.155, 0.26, Vector3(0.0, 2.70, 0.05), Vector3.ZERO, 8, 3)
	PlaceholderPalette.prism(totem, &"bone", Vector3(0.125, 0.22, 0.15), Vector3(0.0, 2.56, 0.13), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(totem, &"soot", Vector3(0.06, 0.05, 0.04), Vector3(0.0, 2.61, 0.215))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(totem, &"amber", 0.042, 0.074, Vector3(side * 0.085, 2.74, 0.155), Vector3.ZERO, 6, 2)
		PlaceholderPalette.prism(totem, &"fur_dark", Vector3(0.085, 0.17, 0.07), Vector3(side * 0.17, 2.81, 0.0), Vector3(0.0, 0.0, side * -38.0))
		PlaceholderPalette.cylinder(totem, &"bone", 0.03, 0.048, 0.54, Vector3(side * 0.20, 3.00, 0.0), Vector3(0.0, 0.0, side * -30.0), 6)
		PlaceholderPalette.cylinder(totem, &"bone", 0.02, 0.033, 0.58, Vector3(side * 0.38, 3.42, 0.01), Vector3(0.0, 0.0, side * -6.0), 6)
		PlaceholderPalette.sphere(totem, &"bone", 0.032, 0.055, Vector3(side * 0.42, 3.70, 0.01), Vector3.ZERO, 5, 2)
		PlaceholderPalette.cylinder(totem, &"bone", 0.016, 0.028, 0.32, Vector3(side * 0.33, 3.20, 0.0), Vector3(0.0, 0.0, side * -62.0), 5)
		PlaceholderPalette.cylinder(totem, &"bone", 0.016, 0.028, 0.28, Vector3(side * 0.12, 3.20, 0.03), Vector3(0.0, 0.0, side * 10.0), 5)
		PlaceholderPalette.cylinder(totem, &"bone", 0.015, 0.025, 0.30, Vector3(side * 0.47, 3.40, 0.0), Vector3(0.0, 0.0, side * -34.0), 5)
		PlaceholderPalette.box(totem, &"team_blue", Vector3(0.07, 0.46, 0.03), Vector3(side * 0.20, 1.80, 0.055))
		PlaceholderPalette.box(totem, &"team_blue_light", Vector3(0.028, 0.26, 0.035), Vector3(side * 0.20, 1.86, 0.06))
	# Glowing side windows with team-blue shutters and pale lintels.
	for side_x: float in [-1.0, 1.0]:
		var wall_x: float = -0.18 + side_x * 0.905
		PlaceholderPalette.box(root, &"soot", Vector3(0.06, 0.44, 0.36), Vector3(wall_x, 1.16, -0.56))
		PlaceholderPalette.box(root, &"window_glow", Vector3(0.05, 0.32, 0.24), Vector3(wall_x + side_x * 0.02, 1.16, -0.56))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.065, 0.05, 0.36), Vector3(wall_x + side_x * 0.03, 1.16, -0.56))
		for shutter_z: float in [-0.78, -0.34]:
			PlaceholderPalette.box(root, &"team_blue", Vector3(0.055, 0.44, 0.11), Vector3(wall_x + side_x * 0.03, 1.16, shutter_z))
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.09, 0.08, 0.60), Vector3(wall_x + side_x * 0.02, 1.42, -0.56))
	# Split-log woodpile at the left front and amber herbs under the porch beam.
	for log_i: int in range(3):
		PlaceholderPalette.cylinder(root, &"wood", 0.085, 0.085, 0.50, Vector3(-1.00, 0.23 + 0.145 * float(log_i % 2), 0.72 + 0.17 * float(log_i)), Vector3(0.0, 0.0, 90.0), 7)
		PlaceholderPalette.cylinder(root, &"log_end" if log_i == 2 else &"wood_light", 0.075, 0.075, 0.06, Vector3(-0.73, 0.23 + 0.145 * float(log_i % 2), 0.72 + 0.17 * float(log_i)), Vector3(0.0, 0.0, 90.0), 7)
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.025, 0.16, 0.025), Vector3(-0.78, 1.60, 0.86))
	PlaceholderPalette.sphere(root, &"amber", 0.065, 0.11, Vector3(-0.78, 1.50, 0.86), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(root, &"gold", Vector3(0.11, 0.03, 0.11), Vector3(-0.78, 1.56, 0.86))
	return root
