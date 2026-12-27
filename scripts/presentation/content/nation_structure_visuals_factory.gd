class_name NationStructureVisualsFactory
extends RefCounted
## Visual-pass builders for the four nation-unique buildings. Primitives only,
## y = 0 grounded, front +Z, centred on x/z = 0, sized to the contracted footprints.


# --- Forgehold (Ironvale) ---------------------------------------------------

static func build_forgehold() -> Node3D:
	var root: Node3D = CharacterModelFactory._new_root("ForgeholdBuildingModel")
	# Heavy stone plinth with pale front steps at the left bay.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.88, 0.16, 2.80), Vector3(0.0, 0.08, 0.0))
	PlaceholderPalette.box(root, &"stone", Vector3(2.70, 0.10, 2.62), Vector3(0.0, 0.21, 0.0))
	PlaceholderPalette.box(root, &"stone", Vector3(0.98, 0.12, 0.22), Vector3(-0.64, 0.06, 1.36))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.84, 0.12, 0.18), Vector3(-0.64, 0.19, 1.29))
	# Dark stone longhouse hall with pale quoins and riveted iron bands.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.52, 1.78, 1.72), Vector3(0.0, 1.15, -0.30))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(2.58, 0.30, 1.78), Vector3(0.0, 0.41, -0.30))
	for side_x: float in [-1.0, 1.0]:
		for quoin_i: int in range(3):
			var quoin_mat: StringName = &"stone" if quoin_i % 2 == 0 else &"stone_light"
			PlaceholderPalette.box(root, quoin_mat, Vector3(0.26, 0.32, 0.26), Vector3(side_x * 1.18, 0.72 + 0.52 * float(quoin_i), 0.52))
	for band_y: float in [1.24, 1.90]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(2.56, 0.08, 1.76), Vector3(0.0, band_y, -0.30))
	# Steep slate gable roof with iron ridge, eave gutters and slate battens.
	PlaceholderPalette.prism(root, &"roof_slate", Vector3(2.84, 1.34, 2.06), Vector3(0.0, 2.72, -0.31))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.15, 0.13, 2.12), Vector3(0.0, 3.39, -0.31))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.10, 0.10, 2.08), Vector3(side * 1.38, 2.02, -0.31))
		for row_t: float in [0.42, 0.74]:
			PlaceholderPalette.box(root, &"steel_blued", Vector3(0.07, 0.06, 2.05), Vector3(side * 1.42 * row_t + side * 0.035, 3.39 - 1.34 * row_t + 0.04, -0.31), Vector3(0.0, 0.0, side * -43.3))
	for ridge_z: float in [-1.30, 0.72]:
		PlaceholderPalette.sphere(root, &"gold_bright", 0.075, 0.12, Vector3(0.0, 3.46, ridge_z), Vector3.ZERO, 6, 3)
	# Gable iron truss around a glowing ember vent.
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.09, 0.92, 0.07), Vector3(0.0, 2.62, 0.75))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.085, 0.86, 0.07), Vector3(side * 0.36, 2.40, 0.75), Vector3(0.0, 0.0, side * -45.0))
	PlaceholderPalette.torus(root, &"gold", 0.15, 0.24, Vector3(0.0, 2.46, 0.765), Vector3(90.0, 0.0, 0.0), 12, 4)
	PlaceholderPalette.cylinder(root, &"ember_red", 0.17, 0.17, 0.05, Vector3(0.0, 2.46, 0.755), Vector3(90.0, 0.0, 0.0), 10)
	PlaceholderPalette.cylinder(root, &"ember_glow", 0.11, 0.11, 0.05, Vector3(0.0, 2.44, 0.775), Vector3(90.0, 0.0, 0.0), 8)
	PlaceholderPalette.prism(root, &"flame_yellow", Vector3(0.13, 0.22, 0.05), Vector3(0.0, 2.47, 0.785))
	PlaceholderPalette.prism(root, &"flame_orange", Vector3(0.08, 0.15, 0.05), Vector3(0.05, 2.43, 0.795))
	# Great furnace mouth on the hero (right) front bay, nearest the eye.
	var forge: Node3D = PlaceholderPalette.group(root, "ForgeMouth", Vector3.ZERO)
	PlaceholderPalette.box(forge, &"soot", Vector3(0.88, 1.04, 0.08), Vector3(0.50, 1.07, 0.585))
	PlaceholderPalette.box(forge, &"ember_red", Vector3(0.68, 0.76, 0.06), Vector3(0.50, 1.00, 0.625))
	PlaceholderPalette.box(forge, &"ember_glow", Vector3(0.52, 0.44, 0.05), Vector3(0.50, 0.88, 0.655))
	for pier_x: float in [-0.02, 1.02]:
		PlaceholderPalette.box(forge, &"stone_light", Vector3(0.17, 1.14, 0.22), Vector3(pier_x, 1.07, 0.62))
	PlaceholderPalette.box(forge, &"stone_light", Vector3(1.36, 0.19, 0.24), Vector3(0.50, 1.69, 0.62))
	PlaceholderPalette.prism(forge, &"stone_dark", Vector3(1.36, 0.38, 0.24), Vector3(0.50, 1.97, 0.62))
	PlaceholderPalette.box(forge, &"stone_dark", Vector3(1.08, 0.30, 0.38), Vector3(0.50, 0.41, 0.74))
	PlaceholderPalette.box(forge, &"stone_light", Vector3(1.16, 0.08, 0.44), Vector3(0.50, 0.56, 0.74))
	PlaceholderPalette.box(forge, &"soot", Vector3(0.88, 0.06, 0.30), Vector3(0.50, 0.62, 0.76))
	for coal_i: int in range(4):
		var coal_mat: StringName = &"ember_glow" if coal_i == 1 or coal_i == 3 else &"soot"
		PlaceholderPalette.sphere(forge, coal_mat, 0.11, 0.16, Vector3(0.16 + 0.20 * float(coal_i), 0.70, 0.78 + 0.05 * float(coal_i % 2)), Vector3.ZERO, 6, 3)
	PlaceholderPalette.prism(forge, &"flame_orange", Vector3(0.28, 0.56, 0.14), Vector3(0.48, 0.90, 0.82))
	PlaceholderPalette.prism(forge, &"flame_orange", Vector3(0.18, 0.46, 0.12), Vector3(0.66, 0.84, 0.85))
	PlaceholderPalette.prism(forge, &"flame_yellow", Vector3(0.14, 0.36, 0.10), Vector3(0.54, 0.80, 0.87))
	PlaceholderPalette.prism(forge, &"flame_red", Vector3(0.16, 0.36, 0.10), Vector3(0.28, 0.78, 0.82))
	for bar_x: float in [0.20, 0.40, 0.60, 0.80]:
		PlaceholderPalette.box(forge, &"iron_dark", Vector3(0.045, 0.98, 0.045), Vector3(bar_x, 0.93, 0.685))
	PlaceholderPalette.box(forge, &"iron_dark", Vector3(0.80, 0.065, 0.05), Vector3(0.50, 1.16, 0.695))
	# Iron-bound door with team-blue anvil plaque on the left bay.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.94, 1.34, 0.12), Vector3(-0.64, 0.93, 0.60))
	PlaceholderPalette.box(root, &"plank", Vector3(0.76, 1.20, 0.06), Vector3(-0.64, 0.88, 0.665))
	for batten_x: float in [-0.90, -0.38]:
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.07, 1.20, 0.035), Vector3(batten_x, 0.88, 0.705))
	for strap_y: float in [0.58, 1.22]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.80, 0.075, 0.04), Vector3(-0.64, strap_y, 0.71))
	PlaceholderPalette.box(root, &"wood_light", Vector3(1.06, 0.12, 0.16), Vector3(-0.64, 1.64, 0.60))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.36, 0.40, 0.05), Vector3(-0.64, 1.02, 0.725))
	PlaceholderPalette.prism(root, &"gold", Vector3(0.36, 0.18, 0.05), Vector3(-0.64, 0.73, 0.725), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.20, 0.07, 0.05), Vector3(-0.64, 1.04, 0.75))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.08, 0.16, 0.05), Vector3(-0.64, 1.04, 0.75))
	# Octagonal stone chimney above the furnace with iron clamps, ember vents and smoke plume.
	var chimney: Node3D = PlaceholderPalette.group(root, "Chimney", Vector3(0.74, 0.0, -0.72))
	PlaceholderPalette.cylinder(chimney, &"stone_dark", 0.38, 0.47, 0.92, Vector3(0.0, 2.46, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(chimney, &"stone", 0.28, 0.36, 1.44, Vector3(0.0, 3.56, 0.0), Vector3.ZERO, 8)
	for band: Array in [[2.98, 0.34, 0.44], [3.48, 0.29, 0.39], [3.98, 0.26, 0.36]]:
		PlaceholderPalette.torus(chimney, &"iron_dark", float(band[1]), float(band[2]), Vector3(0.0, float(band[0]), 0.0), Vector3.ZERO, 10, 4)
	PlaceholderPalette.box(chimney, &"iron_dark", Vector3(0.28, 0.36, 0.06), Vector3(0.0, 3.64, 0.325))
	PlaceholderPalette.box(chimney, &"ember_glow", Vector3(0.17, 0.26, 0.05), Vector3(0.0, 3.64, 0.36))
	PlaceholderPalette.box(chimney, &"iron_dark", Vector3(0.06, 0.34, 0.24), Vector3(0.325, 3.64, 0.0))
	PlaceholderPalette.box(chimney, &"ember_glow", Vector3(0.05, 0.24, 0.14), Vector3(0.36, 3.64, 0.0))
	PlaceholderPalette.cylinder(chimney, &"stone_light", 0.42, 0.30, 0.24, Vector3(0.0, 4.36, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.torus(chimney, &"iron_dark", 0.36, 0.46, Vector3(0.0, 4.49, 0.0), Vector3.ZERO, 10, 4)
	PlaceholderPalette.cylinder(chimney, &"soot", 0.28, 0.28, 0.06, Vector3(0.0, 4.50, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(chimney, &"ember_glow", 0.20, 0.22, 0.06, Vector3(0.0, 4.52, 0.0), Vector3.ZERO, 8)
	for puff: Array in [[0.03, -0.02, 4.70, 0.17, 0.28], [0.15, -0.09, 4.95, 0.15, 0.26], [0.31, -0.17, 5.18, 0.12, 0.22], [0.49, -0.25, 5.38, 0.09, 0.17]]:
		PlaceholderPalette.sphere(chimney, &"smoke", float(puff[3]), float(puff[4]), Vector3(float(puff[0]), float(puff[2]), float(puff[1])), Vector3.ZERO, 7, 3)
	# Anvil on a banded stump with resting hammer at the right front corner.
	var anvil: Node3D = PlaceholderPalette.group(root, "Anvil", Vector3(1.18, 0.26, 0.92))
	PlaceholderPalette.cylinder(anvil, &"wood_dark", 0.24, 0.27, 0.34, Vector3(0.0, 0.17, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.torus(anvil, &"iron_dark", 0.24, 0.29, Vector3(0.0, 0.30, 0.0), Vector3.ZERO, 10, 4)
	PlaceholderPalette.box(anvil, &"iron_dark", Vector3(0.26, 0.16, 0.24), Vector3(0.0, 0.42, 0.0))
	PlaceholderPalette.box(anvil, &"iron_dark", Vector3(0.18, 0.12, 0.18), Vector3(0.0, 0.55, 0.0))
	PlaceholderPalette.box(anvil, &"steel_dark", Vector3(0.50, 0.15, 0.26), Vector3(0.0, 0.66, 0.0))
	PlaceholderPalette.box(anvil, &"steel_light", Vector3(0.54, 0.07, 0.30), Vector3(0.0, 0.765, 0.0))
	PlaceholderPalette.prism(anvil, &"steel_dark", Vector3(0.26, 0.22, 0.22), Vector3(-0.36, 0.66, 0.0), Vector3(0.0, 0.0, 90.0))
	PlaceholderPalette.box(anvil, &"steel_dark", Vector3(0.14, 0.10, 0.22), Vector3(0.30, 0.66, 0.0))
	PlaceholderPalette.box(anvil, &"wood_light", Vector3(0.06, 0.60, 0.06), Vector3(-0.08, 0.95, -0.08), Vector3(0.0, 0.0, 48.0))
	PlaceholderPalette.box(anvil, &"steel_dark", Vector3(0.18, 0.20, 0.15), Vector3(-0.31, 1.15, -0.08), Vector3(0.0, 0.0, 48.0))
	# Wall-hung team-blue forge banner with gold rod and anvil emblem (right flank).
	var banner: Node3D = PlaceholderPalette.group(root, "ForgeBanner", Vector3(1.30, 0.0, -0.30))
	PlaceholderPalette.cylinder(banner, &"gold", 0.035, 0.035, 0.86, Vector3(0.0, 1.96, 0.0), Vector3(90.0, 0.0, 0.0), 6)
	PlaceholderPalette.sphere(banner, &"gold_bright", 0.07, 0.11, Vector3(0.0, 1.96, -0.45), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(banner, &"gold_bright", 0.07, 0.11, Vector3(0.0, 1.96, 0.45), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(banner, &"team_blue", Vector3(0.045, 0.70, 0.62), Vector3(0.03, 1.58, 0.0))
	PlaceholderPalette.box(banner, &"team_blue_light", Vector3(0.05, 0.11, 0.20), Vector3(0.04, 1.76, 0.0))
	PlaceholderPalette.box(banner, &"gold", Vector3(0.055, 0.06, 0.64), Vector3(0.04, 1.24, 0.0))
	PlaceholderPalette.prism(banner, &"team_blue_dark", Vector3(0.28, 0.22, 0.045), Vector3(0.03, 1.11, 0.0), Vector3(0.0, 90.0, 180.0))
	PlaceholderPalette.box(banner, &"gold_bright", Vector3(0.06, 0.09, 0.26), Vector3(0.06, 1.66, 0.0))
	PlaceholderPalette.box(banner, &"gold_bright", Vector3(0.06, 0.18, 0.10), Vector3(0.06, 1.54, 0.0))
	# Ember-lit forge window on the rear right flank and rear wall slit.
	PlaceholderPalette.box(root, &"soot", Vector3(0.07, 0.52, 0.40), Vector3(1.27, 1.52, -0.82))
	PlaceholderPalette.box(root, &"window_glow", Vector3(0.05, 0.40, 0.28), Vector3(1.305, 1.52, -0.82))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.06, 0.045, 0.40), Vector3(1.315, 1.52, -0.82))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.06, 0.52, 0.045), Vector3(1.315, 1.52, -0.82))
	PlaceholderPalette.box(root, &"soot", Vector3(0.42, 0.46, 0.07), Vector3(0.0, 1.52, -1.17))
	PlaceholderPalette.box(root, &"ember_glow", Vector3(0.30, 0.34, 0.06), Vector3(0.0, 1.52, -1.20))
	# Coal heap at the far left front corner.
	for coal_i: int in range(3):
		PlaceholderPalette.sphere(root, &"soot", 0.11, 0.16, Vector3(-1.16 + 0.12 * float(coal_i), 0.30 + 0.02 * float(coal_i % 2), 1.06 - 0.05 * float(coal_i)), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"ember_glow", 0.06, 0.09, Vector3(-1.08, 0.35, 1.08), Vector3.ZERO, 5, 2)
	return root
