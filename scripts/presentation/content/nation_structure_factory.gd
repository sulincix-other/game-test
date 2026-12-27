class_name NationStructureFactory
extends RefCounted
## Nation-unique building models: Dawnspire Sanctum, Forgehold,
## Wardengrove Lodge and Caravanserai.
## Primitives only, cached palette materials, base on y = 0, front +Z,
## centred on x/z = 0 and sized to their contracted footprints.


static func build(key: StringName) -> Node3D:
	match key:
		&"building.dawnspire_sanctum":
			return _build_dawnspire_sanctum()
		&"building.forgehold":
			return _build_forgehold()
		&"building.wardengrove_lodge":
			return _build_wardengrove_lodge()
		&"building.caravanserai":
			return _build_caravanserai()
		_:
			push_warning("NationStructureFactory: unknown nation building key '%s'." % String(key))
			return null


# --- Dawnspire Sanctum ------------------------------------------------------

static func _build_dawnspire_sanctum() -> Node3D:
	return NationSanctumVisuals.build()


static func _legacy_dawnspire_sanctum() -> Node3D:
	var root := CharacterModelFactory._new_root("DawnspireSanctumBuildingModel")
	# Three stepped pale-stone plinth rings.
	PlaceholderPalette.cylinder(root, &"stone_light", 1.48, 1.48, 0.16, Vector3(0.0, 0.08, 0.0), Vector3.ZERO, 12)
	PlaceholderPalette.cylinder(root, &"stone", 1.26, 1.26, 0.18, Vector3(0.0, 0.25, 0.0), Vector3.ZERO, 12)
	PlaceholderPalette.cylinder(root, &"stone_light", 1.04, 1.04, 0.18, Vector3(0.0, 0.43, 0.0), Vector3.ZERO, 12)
	PlaceholderPalette.torus(root, &"gold", 0.96, 1.05, Vector3(0.0, 0.53, 0.0), Vector3.ZERO, 16, 4)
	# Octagonal ivory sanctum hall with gold bands.
	PlaceholderPalette.cylinder(root, &"ivory", 0.86, 1.00, 2.00, Vector3(0.0, 1.52, 0.0), Vector3.ZERO, 12)
	PlaceholderPalette.torus(root, &"gold", 0.94, 1.03, Vector3(0.0, 0.82, 0.0), Vector3.ZERO, 14, 4)
	PlaceholderPalette.torus(root, &"gold_bright", 0.88, 0.95, Vector3(0.0, 1.52, 0.0), Vector3.ZERO, 14, 4)
	PlaceholderPalette.cylinder(root, &"stone_light", 1.08, 1.04, 0.18, Vector3(0.0, 2.60, 0.0), Vector3.ZERO, 12)
	PlaceholderPalette.torus(root, &"gold", 1.02, 1.10, Vector3(0.0, 2.52, 0.0), Vector3.ZERO, 16, 4)
	# Four diagonal stone buttresses capped with gold finials.
	for arg: Vector2 in [Vector2(0.72, 0.72), Vector2(-0.72, 0.72), Vector2(0.72, -0.72), Vector2(-0.72, -0.72)]:
		PlaceholderPalette.prism(root, &"stone_light", Vector3(0.40, 1.96, 0.34), Vector3(arg.x, 1.46, arg.y), Vector3(0.0, 45.0, 0.0))
		PlaceholderPalette.box(root, &"gold", Vector3(0.34, 0.16, 0.34), Vector3(arg.x * 0.96, 2.46, arg.y * 0.96), Vector3(0.0, 45.0, 0.0))
		PlaceholderPalette.sphere(root, &"gold_bright", 0.075, 0.12, Vector3(arg.x * 0.96, 2.60, arg.y * 0.96), Vector3.ZERO, 6, 3)
	# Tall glowing lancet windows on the flanks and rear.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"gold", Vector3(0.07, 0.86, 0.46), Vector3(side * 0.94, 1.66, 0.0))
		PlaceholderPalette.box(root, &"window_glow", Vector3(0.06, 0.70, 0.30), Vector3(side * 0.97, 1.62, 0.0))
		PlaceholderPalette.prism(root, &"window_glow", Vector3(0.06, 0.24, 0.30), Vector3(side * 0.97, 2.09, 0.0))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.08, 0.18, 0.06), Vector3(side * 0.975, 1.28, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.46, 0.86, 0.07), Vector3(0.0, 1.66, -0.94))
	PlaceholderPalette.box(root, &"window_glow", Vector3(0.30, 0.70, 0.06), Vector3(0.0, 1.62, -0.97))
	PlaceholderPalette.prism(root, &"window_glow", Vector3(0.30, 0.24, 0.06), Vector3(0.0, 2.09, -0.97), Vector3(0.0, 0.0, 0.0))
	# Arched gold-and-ivory entry door with blue inlay.
	var door := PlaceholderPalette.group(root, "SanctumDoor", Vector3(0.0, 0.52, 0.0))
	PlaceholderPalette.box(door, &"gold", Vector3(0.74, 1.12, 0.10), Vector3(0.0, 0.58, 0.93))
	PlaceholderPalette.box(door, &"gold_dark", Vector3(0.58, 1.00, 0.06), Vector3(0.0, 0.56, 0.97))
	PlaceholderPalette.prism(door, &"gold", Vector3(0.74, 0.30, 0.10), Vector3(0.0, 1.24, 0.93))
	PlaceholderPalette.box(door, &"ivory", Vector3(0.36, 0.86, 0.045), Vector3(0.0, 0.54, 0.99))
	PlaceholderPalette.box(door, &"team_blue", Vector3(0.20, 0.60, 0.05), Vector3(0.0, 0.56, 1.005))
	PlaceholderPalette.box(door, &"gold_bright", Vector3(0.08, 0.12, 0.06), Vector3(0.0, 0.58, 1.02))
	PlaceholderPalette.box(door, &"gold_bright", Vector3(0.20, 0.08, 0.06), Vector3(0.0, 0.58, 1.02))
	PlaceholderPalette.box(door, &"stone_light", Vector3(1.16, 0.12, 0.34), Vector3(0.0, 0.06, 1.16))
	# Twin team-blue banners hanging from gold rods either side of the door.
	var banners := PlaceholderPalette.group(root, "SanctumBanners", Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.cylinder(banners, &"gold", 0.035, 0.035, 0.52, Vector3(side * 0.62, 2.32, 0.92), Vector3(0.0, 0.0, 90.0), 6)
		PlaceholderPalette.sphere(banners, &"gold_bright", 0.06, 0.10, Vector3(side * 0.88, 2.32, 0.92), Vector3.ZERO, 6, 3)
		PlaceholderPalette.box(banners, &"team_blue", Vector3(0.34, 1.02, 0.045), Vector3(side * 0.62, 1.80, 0.95))
		PlaceholderPalette.box(banners, &"team_blue_light", Vector3(0.12, 0.90, 0.05), Vector3(side * 0.62, 1.80, 0.955))
		PlaceholderPalette.box(banners, &"gold", Vector3(0.36, 0.07, 0.055), Vector3(side * 0.62, 1.30, 0.95))
		PlaceholderPalette.prism(banners, &"team_blue_dark", Vector3(0.34, 0.22, 0.04), Vector3(side * 0.62, 1.16, 0.95), Vector3(0.0, 0.0, 180.0))
	# Tapered ivory spire with gold rings, crockets and glowing sun finial.
	PlaceholderPalette.cylinder(root, &"ivory", 0.16, 0.86, 2.00, Vector3(0.0, 3.70, 0.0), Vector3.ZERO, 12)
	for ring_y: float in [2.94, 3.42, 3.94, 4.42]:
		var ring_r: float = 0.80 - (ring_y - 2.94) * 0.26
		PlaceholderPalette.torus(root, &"gold", ring_r * 0.92, ring_r * 1.04, Vector3(0.0, ring_y, 0.0), Vector3.ZERO, 14, 4)
	for fin_i: int in range(4):
		var fin_angle: float = 45.0 + 90.0 * float(fin_i)
		var fin_dir := Vector3(sin(deg_to_rad(fin_angle)), 0.0, cos(deg_to_rad(fin_angle)))
		PlaceholderPalette.prism(root, &"gold", Vector3(0.30, 0.62, 0.26), fin_dir * 0.66 + Vector3(0.0, 2.98, 0.0), Vector3(0.0, fin_angle, 0.0))
		PlaceholderPalette.sphere(root, &"gold_bright", 0.055, 0.09, fin_dir * 0.74 + Vector3(0.0, 3.24, 0.0), Vector3.ZERO, 5, 2)
	PlaceholderPalette.cylinder(root, &"gold_bright", 0.02, 0.30, 0.92, Vector3(0.0, 5.16, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.torus(root, &"gold", 0.26, 0.34, Vector3(0.0, 4.76, 0.0), Vector3.ZERO, 12, 4)
	PlaceholderPalette.cylinder(root, &"gold_bright", 0.035, 0.06, 0.62, Vector3(0.0, 5.92, 0.0), Vector3.ZERO, 8)
	for ray_i: int in range(8):
		var ray_angle: float = 45.0 * float(ray_i)
		PlaceholderPalette.prism(root, &"gold_bright", Vector3(0.085, 0.30, 0.07), Vector3(sin(deg_to_rad(ray_angle)) * 0.28, 6.06, cos(deg_to_rad(ray_angle)) * 0.28), Vector3(0.0, ray_angle, 90.0))
	PlaceholderPalette.sphere(root, &"holy_glow", 0.20, 0.36, Vector3(0.0, 6.08, 0.0), Vector3.ZERO, 9, 4)
	PlaceholderPalette.torus(root, &"gold_bright", 0.21, 0.27, Vector3(0.0, 6.08, 0.0), Vector3(90.0, 0.0, 0.0), 14, 4)
	PlaceholderPalette.prism(root, &"gold_bright", Vector3(0.10, 0.26, 0.08), Vector3(0.0, 6.36, 0.0))
	# Pair of glowing gold braziers on the plinth flanking the entrance.
	var brazier := PlaceholderPalette.group(root, "SanctumBrazier", Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		var bx: float = side * 0.70
		var bz: float = 0.72
		PlaceholderPalette.cylinder(brazier, &"gold", 0.10, 0.17, 0.52, Vector3(bx, 0.80, bz), Vector3.ZERO, 8)
		PlaceholderPalette.cylinder(brazier, &"gold_bright", 0.25, 0.12, 0.18, Vector3(bx, 1.15, bz), Vector3.ZERO, 10)
		PlaceholderPalette.torus(brazier, &"gold", 0.22, 0.28, Vector3(bx, 1.24, bz), Vector3.ZERO, 10, 4)
		PlaceholderPalette.sphere(brazier, &"sun_orange", 0.15, 0.22, Vector3(bx, 1.28, bz), Vector3.ZERO, 8, 3)
		PlaceholderPalette.prism(brazier, &"flame_yellow", Vector3(0.16, 0.34, 0.16), Vector3(bx, 1.48, bz))
		PlaceholderPalette.prism(brazier, &"flame_orange", Vector3(0.11, 0.26, 0.11), Vector3(bx + side * 0.06, 1.46, bz + 0.03), Vector3(0.0, 0.0, side * -12.0))
		PlaceholderPalette.sphere(brazier, &"holy_glow", 0.06, 0.10, Vector3(bx, 1.38, bz + 0.10), Vector3.ZERO, 6, 2)
	return root


# --- Forgehold --------------------------------------------------------------

static func _build_forgehold() -> Node3D:
	return NationStructureVisualsFactory.build_forgehold()


static func _legacy_forgehold() -> Node3D:
	var root := CharacterModelFactory._new_root("ForgeholdBuildingModel")
	# Stone plinth with front entry steps.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.84, 0.22, 2.40), Vector3(0.0, 0.11, -0.12))
	PlaceholderPalette.box(root, &"stone", Vector3(1.26, 0.12, 0.34), Vector3(0.62, 0.06, 1.12))
	# Longhouse stone walls with pale corner quoins and iron reinforcement bands.
	PlaceholderPalette.box(root, &"stone", Vector3(2.56, 1.86, 1.72), Vector3(0.0, 1.15, -0.26))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.62, 0.26, 1.78), Vector3(0.0, 0.35, -0.26))
	for side_x: float in [-1.0, 1.0]:
		for side_z: float in [-1.0, 1.0]:
			for quoin_i: int in range(3):
				var quoin_mat: StringName = &"stone_light" if quoin_i % 2 == 0 else &"stone_dark"
				PlaceholderPalette.box(root, quoin_mat, Vector3(0.26, 0.30, 0.26), Vector3(side_x * 1.22, 0.66 + 0.58 * float(quoin_i), -0.26 + side_z * 0.80))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(2.6, 0.10, 1.78), Vector3(0.0, 1.14, -0.26))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(2.6, 0.08, 1.78), Vector3(0.0, 1.86, -0.26))
	# Steep slate roof with dark ridge beam, roof bands and gable brackets.
	PlaceholderPalette.prism(root, &"roof_slate", Vector3(2.90, 1.16, 2.02), Vector3(0.0, 2.66, -0.26))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.16, 0.13, 2.10), Vector3(0.0, 3.26, -0.26))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.09, 0.10, 2.04), Vector3(side * 0.62, 2.62, -0.26), Vector3(0.0, 0.0, side * -38.6))
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.20, 0.34, 0.24), Vector3(side * 1.24, 2.28, 0.56), Vector3(0.0, 0.0, 0.0))
		PlaceholderPalette.sphere(root, &"gold_bright", 0.075, 0.12, Vector3(side * 1.30, 2.50, 0.60), Vector3.ZERO, 6, 3)
	for ridge_z: float in [-1.16, 0.64]:
		PlaceholderPalette.sphere(root, &"gold_bright", 0.075, 0.12, Vector3(0.0, 3.30, ridge_z), Vector3.ZERO, 6, 3)
	# Great stone chimney with iron bands, glowing crown and billowing smoke.
	var chimney := PlaceholderPalette.group(root, "Chimney", Vector3(0.84, 0.0, -0.80))
	PlaceholderPalette.box(chimney, &"stone", Vector3(0.56, 2.80, 0.56), Vector3(0.0, 3.00, 0.0))
	PlaceholderPalette.box(chimney, &"stone_dark", Vector3(0.70, 0.72, 0.70), Vector3(0.0, 1.92, 0.0))
	for band_y: float in [2.52, 3.16, 3.78]:
		PlaceholderPalette.box(chimney, &"iron_dark", Vector3(0.64, 0.11, 0.64), Vector3(0.0, band_y, 0.0))
	PlaceholderPalette.box(chimney, &"stone_light", Vector3(0.74, 0.18, 0.74), Vector3(0.0, 4.46, 0.0))
	PlaceholderPalette.box(chimney, &"soot", Vector3(0.50, 0.09, 0.50), Vector3(0.0, 4.56, 0.0))
	PlaceholderPalette.box(chimney, &"ember_glow", Vector3(0.34, 0.07, 0.34), Vector3(0.0, 4.585, 0.0))
	PlaceholderPalette.sphere(chimney, &"smoke", 0.15, 0.28, Vector3(0.06, 4.78, -0.06), Vector3.ZERO, 7, 3)
	PlaceholderPalette.sphere(chimney, &"smoke", 0.13, 0.25, Vector3(0.18, 5.02, -0.12), Vector3.ZERO, 7, 3)
	PlaceholderPalette.sphere(chimney, &"smoke", 0.11, 0.21, Vector3(0.28, 5.22, -0.16), Vector3.ZERO, 6, 3)
	# Small ember-glow vents on the chimney flanks.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(chimney, &"ember_red", Vector3(0.05, 0.34, 0.18), Vector3(side * 0.29, 3.46, 0.0))
		PlaceholderPalette.box(chimney, &"soot", Vector3(0.06, 0.42, 0.26), Vector3(side * 0.285, 3.46, 0.0))
		PlaceholderPalette.box(chimney, &"ember_glow", Vector3(0.04, 0.10, 0.10), Vector3(side * 0.30, 3.48, 0.0))
	# Iron-bound plank door with riveted straps and a team-blue forge plaque.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.74, 1.20, 0.10), Vector3(0.62, 1.02, 0.60))
	PlaceholderPalette.box(root, &"plank", Vector3(0.62, 1.10, 0.05), Vector3(0.62, 1.00, 0.645))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.10, 1.26, 0.13), Vector3(0.25, 1.04, 0.61))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.10, 1.26, 0.13), Vector3(0.99, 1.04, 0.61))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.84, 0.11, 0.14), Vector3(0.62, 1.60, 0.61))
	for strap_y: float in [0.66, 1.30]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.66, 0.075, 0.05), Vector3(0.62, strap_y, 0.675))
		for rivet_x: float in [0.38, 0.86]:
			PlaceholderPalette.sphere(root, &"steel_light", 0.03, 0.05, Vector3(rivet_x, strap_y, 0.70), Vector3.ZERO, 5, 2)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.34, 0.38, 0.05), Vector3(0.62, 1.08, 0.69))
	PlaceholderPalette.box(root, &"gold", Vector3(0.37, 0.07, 0.055), Vector3(0.62, 1.08, 0.70))
	PlaceholderPalette.box(root, &"gold", Vector3(0.07, 0.41, 0.055), Vector3(0.62, 1.08, 0.70))
	PlaceholderPalette.sphere(root, &"ember_glow", 0.055, 0.09, Vector3(0.62, 1.08, 0.725), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.055, 0.09, Vector3(0.82, 1.00, 0.70), Vector3.ZERO, 6, 2)
	# Glowing forge mouth on the left front: soot throat, stone lintel, embers and flames.
	var forge := PlaceholderPalette.group(root, "ForgeMouth", Vector3.ZERO)
	PlaceholderPalette.box(forge, &"soot", Vector3(0.94, 1.02, 0.08), Vector3(-0.56, 1.12, 0.62))
	PlaceholderPalette.box(forge, &"stone_light", Vector3(0.16, 1.16, 0.18), Vector3(-1.10, 1.14, 0.63))
	PlaceholderPalette.box(forge, &"stone_light", Vector3(0.16, 1.16, 0.18), Vector3(-0.02, 1.14, 0.63))
	PlaceholderPalette.box(forge, &"stone_light", Vector3(1.26, 0.18, 0.20), Vector3(-0.56, 1.72, 0.63))
	PlaceholderPalette.box(forge, &"stone_light", Vector3(1.24, 0.13, 0.44), Vector3(-0.56, 0.06, 0.86))
	PlaceholderPalette.box(forge, &"stone_dark", Vector3(1.10, 0.08, 0.34), Vector3(-0.56, 0.17, 0.74))
	PlaceholderPalette.box(forge, &"ember_red", Vector3(0.72, 0.64, 0.06), Vector3(-0.56, 1.04, 0.66))
	PlaceholderPalette.box(forge, &"ember_glow", Vector3(0.46, 0.30, 0.05), Vector3(-0.56, 0.86, 0.69))
	PlaceholderPalette.sphere(forge, &"flame_yellow", 0.14, 0.26, Vector3(-0.68, 0.96, 0.72), Vector3.ZERO, 7, 3)
	PlaceholderPalette.prism(forge, &"flame_orange", Vector3(0.18, 0.40, 0.10), Vector3(-0.66, 1.22, 0.71))
	PlaceholderPalette.prism(forge, &"flame_yellow", Vector3(0.14, 0.36, 0.09), Vector3(-0.48, 1.18, 0.71))
	PlaceholderPalette.prism(forge, &"flame_orange", Vector3(0.13, 0.28, 0.09), Vector3(-0.80, 1.10, 0.71))
	for bar_x: float in [-0.86, -0.70, -0.56, -0.42, -0.28]:
		PlaceholderPalette.box(forge, &"iron_dark", Vector3(0.045, 0.98, 0.045), Vector3(bar_x, 1.06, 0.735))
	PlaceholderPalette.box(forge, &"iron_dark", Vector3(0.92, 0.07, 0.05), Vector3(-0.56, 1.34, 0.745))
	# Ember glow spilling through flank and rear slit windows.
	for side: float in [-1.0, 1.0]:
		for win_z: float in [-0.74, 0.02]:
			PlaceholderPalette.box(root, &"soot", Vector3(0.07, 0.46, 0.34), Vector3(side * 1.29, 1.50, win_z))
			PlaceholderPalette.box(root, &"window_glow", Vector3(0.06, 0.36, 0.24), Vector3(side * 1.32, 1.50, win_z))
			PlaceholderPalette.box(root, &"iron_dark", Vector3(0.07, 0.05, 0.34), Vector3(side * 1.335, 1.50, win_z))
			PlaceholderPalette.box(root, &"iron_dark", Vector3(0.07, 0.46, 0.05), Vector3(side * 1.335, 1.50, win_z))
	PlaceholderPalette.box(root, &"soot", Vector3(0.40, 0.46, 0.07), Vector3(0.0, 1.52, -1.14))
	PlaceholderPalette.box(root, &"ember_glow", Vector3(0.28, 0.34, 0.06), Vector3(0.0, 1.52, -1.17))
	# Anvil on a stump on the right plinth corner with resting hammer and coal heap.
	var anvil := PlaceholderPalette.group(root, "Anvil", Vector3(1.12, 0.22, 0.80))
	PlaceholderPalette.cylinder(anvil, &"wood_dark", 0.24, 0.27, 0.36, Vector3(0.0, 0.18, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.torus(anvil, &"iron_dark", 0.23, 0.28, Vector3(0.0, 0.34, 0.0), Vector3.ZERO, 10, 4)
	PlaceholderPalette.box(anvil, &"iron_dark", Vector3(0.24, 0.18, 0.24), Vector3(0.0, 0.44, 0.0))
	PlaceholderPalette.box(anvil, &"iron_dark", Vector3(0.46, 0.16, 0.26), Vector3(0.0, 0.60, 0.0))
	PlaceholderPalette.box(anvil, &"steel_light", Vector3(0.50, 0.075, 0.30), Vector3(0.0, 0.71, 0.0))
	PlaceholderPalette.prism(anvil, &"steel_dark", Vector3(0.24, 0.20, 0.22), Vector3(-0.31, 0.61, 0.0), Vector3(0.0, 0.0, 90.0))
	PlaceholderPalette.box(anvil, &"wood_light", Vector3(0.06, 0.62, 0.06), Vector3(0.10, 0.88, 0.06), Vector3(0.0, 0.0, -52.0))
	PlaceholderPalette.box(anvil, &"steel_dark", Vector3(0.17, 0.20, 0.15), Vector3(0.34, 1.08, 0.06), Vector3(0.0, 0.0, -52.0))
	for coal_i: int in range(4):
		var coal_x: float = -1.12 + 0.14 * float(coal_i)
		PlaceholderPalette.sphere(root, &"soot", 0.11, 0.16, Vector3(coal_x, 0.27 + 0.03 * float(coal_i % 2), 0.94), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"ember_glow", 0.065, 0.09, Vector3(-0.94, 0.31, 0.98), Vector3.ZERO, 5, 2)
	PlaceholderPalette.sphere(root, &"ember_red", 0.05, 0.075, Vector3(-1.16, 0.29, 1.00), Vector3.ZERO, 5, 2)
	# Corner banner pole with team-blue pennant and gold finial.
	var banner := PlaceholderPalette.group(root, "ForgeBanner", Vector3(1.32, 0.22, 0.64))
	PlaceholderPalette.cylinder(banner, &"wood_dark", 0.038, 0.05, 1.92, Vector3(0.0, 0.96, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.sphere(banner, &"gold_bright", 0.075, 0.12, Vector3(0.0, 1.96, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(banner, &"gold", Vector3(0.54, 0.055, 0.055), Vector3(-0.24, 1.84, 0.02))
	PlaceholderPalette.box(banner, &"team_blue", Vector3(0.42, 0.30, 0.035), Vector3(-0.28, 1.66, 0.02))
	PlaceholderPalette.box(banner, &"team_blue_light", Vector3(0.18, 0.09, 0.04), Vector3(-0.24, 1.70, 0.025))
	PlaceholderPalette.prism(banner, &"team_blue_dark", Vector3(0.42, 0.18, 0.035), Vector3(-0.28, 1.43, 0.02), Vector3(0.0, 0.0, 180.0))
	return root


# --- Wardengrove Lodge ------------------------------------------------------

static func _build_wardengrove_lodge() -> Node3D:
	return NationLodgeVisuals.build()


static func _legacy_wardengrove_lodge() -> Node3D:
	var root := CharacterModelFactory._new_root("WardengroveLodgeBuildingModel")
	# Stone footing, timber step and mossy porch deck.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.36, 0.20, 2.14), Vector3(-0.06, 0.10, -0.08))
	PlaceholderPalette.box(root, &"stone", Vector3(2.42, 0.08, 0.28), Vector3(-0.06, 0.12, 0.84))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.86, 0.10, 0.32), Vector3(-0.24, 0.05, 1.05))
	# Log cabin walls with pale notched log ends at each corner.
	PlaceholderPalette.box(root, &"wood", Vector3(1.76, 1.54, 1.42), Vector3(-0.20, 1.02, -0.18))
	PlaceholderPalette.box(root, &"plank", Vector3(1.80, 0.10, 0.08), Vector3(-0.20, 0.46, 0.54))
	PlaceholderPalette.box(root, &"plank", Vector3(1.80, 0.08, 0.08), Vector3(-0.20, 1.02, 0.54))
	PlaceholderPalette.box(root, &"log_end", Vector3(0.10, 0.12, 1.44), Vector3(-0.20, 1.62, -0.18))
	for corner_x: float in [-1.04, 0.64]:
		for corner_z: float in [-0.86, 0.50]:
			for log_i: int in range(2):
				var log_y: float = 0.48 + 0.66 * float(log_i)
				PlaceholderPalette.cylinder(root, &"log_end", 0.105, 0.105, 0.16, Vector3(corner_x, log_y, corner_z), Vector3(0.0, 0.0, 90.0), 8)
				PlaceholderPalette.cylinder(root, &"wood_dark", 0.085, 0.085, 0.18, Vector3(corner_x, log_y + 0.26, corner_z), Vector3(90.0, 0.0, 0.0), 8)
	# Mossy leaf roof: green prism core, layered leaf tiles and living eave tips.
	PlaceholderPalette.prism(root, &"roof_green", Vector3(2.14, 1.12, 1.78), Vector3(-0.20, 2.28, -0.18))
	PlaceholderPalette.prism(root, &"wood_light", Vector3(1.26, 0.64, 0.10), Vector3(-0.20, 2.06, 0.55))
	var leaf_roof := PlaceholderPalette.group(root, "LeafRoof", Vector3(-0.20, 2.88, -0.18))
	var leaf_mats: Array[StringName] = [&"leaf_cloak", &"moss", &"forest_green", &"leaf_green"]
	for side: float in [-1.0, 1.0]:
		for row: int in range(2):
			var t: float = 0.30 + 0.34 * float(row)
			var tile_x: float = side * t * 1.07
			var tile_y: float = -t * 1.10
			for col: int in range(3):
				var tile_z: float = -0.50 + 0.50 * float(col) + 0.08 * float(row)
				PlaceholderPalette.box(leaf_roof, leaf_mats[(row * 2 + col) % 4], Vector3(0.48, 0.055, 0.44), Vector3(tile_x, tile_y, tile_z), Vector3(0.0, 0.0, side * 44.0))
		PlaceholderPalette.prism(leaf_roof, &"leaf_cloak", Vector3(0.22, 0.36, 0.30), Vector3(side * 1.00, -1.16, 0.34), Vector3(24.0, 0.0, side * 138.0))
		PlaceholderPalette.prism(leaf_roof, &"leaf_green", Vector3(0.20, 0.32, 0.28), Vector3(side * 1.00, -1.14, -0.56), Vector3(-24.0, 0.0, side * 138.0))
		PlaceholderPalette.prism(leaf_roof, &"moss", Vector3(0.18, 0.30, 0.26), Vector3(side * 1.02, -1.12, -0.10), Vector3(0.0, 0.0, side * 132.0))
	PlaceholderPalette.box(leaf_roof, &"wood_dark", Vector3(0.15, 0.14, 1.88), Vector3(0.0, 0.04, 0.0))
	for crest_i: int in range(4):
		var crest_mat: StringName = leaf_mats[crest_i % 4]
		PlaceholderPalette.prism(leaf_roof, crest_mat, Vector3(0.24, 0.34, 0.30), Vector3(0.0, 0.22, -0.66 + 0.44 * float(crest_i)), Vector3(0.0, 0.0, -8.0 + 5.0 * float(crest_i)))
	for moss_i: int in range(3):
		PlaceholderPalette.sphere(root, &"moss", 0.17, 0.14, Vector3(-0.76 + 0.56 * float(moss_i), 2.86, -0.86 + 0.22 * float(moss_i)), Vector3.ZERO, 7, 3)
	# Porch posts, beam and hanging team-blue lodge pennant.
	for post_x: float in [-0.76, 0.38]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.11, 1.62, 0.11), Vector3(post_x, 0.91, 0.76))
		PlaceholderPalette.box(root, &"gold", Vector3(0.15, 0.09, 0.15), Vector3(post_x, 1.56, 0.76))
	PlaceholderPalette.box(root, &"wood_light", Vector3(1.44, 0.11, 0.12), Vector3(-0.19, 1.72, 0.76))
	PlaceholderPalette.box(root, &"roof_green", Vector3(1.64, 0.10, 0.56), Vector3(-0.19, 1.83, 0.78), Vector3(18.0, 0.0, 0.0))
	var banner := PlaceholderPalette.group(root, "LodgeBanner", Vector3(0.24, 1.68, 0.80))
	PlaceholderPalette.cylinder(banner, &"wood_dark", 0.032, 0.032, 0.46, Vector3(0.0, 0.02, 0.0), Vector3(0.0, 0.0, 90.0), 6)
	PlaceholderPalette.box(banner, &"team_blue", Vector3(0.28, 0.62, 0.035), Vector3(0.0, -0.32, 0.02))
	PlaceholderPalette.box(banner, &"team_blue_light", Vector3(0.10, 0.52, 0.04), Vector3(0.0, -0.32, 0.025))
	PlaceholderPalette.box(banner, &"gold", Vector3(0.30, 0.06, 0.045), Vector3(0.0, -0.61, 0.02))
	PlaceholderPalette.prism(banner, &"team_blue_dark", Vector3(0.28, 0.18, 0.035), Vector3(0.0, -0.74, 0.02), Vector3(0.0, 0.0, 180.0))
	# Door with pale timber frame, iron straps and amber ring handle.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.62, 1.06, 0.08), Vector3(-0.24, 0.84, 0.575))
	PlaceholderPalette.box(root, &"plank", Vector3(0.50, 0.94, 0.05), Vector3(-0.24, 0.82, 0.615))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.095, 1.14, 0.12), Vector3(-0.58, 0.85, 0.58))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.095, 1.14, 0.12), Vector3(0.10, 0.85, 0.58))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.84, 0.11, 0.13), Vector3(-0.24, 1.40, 0.58))
	for hinge_y: float in [0.54, 1.10]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.44, 0.06, 0.045), Vector3(-0.24, hinge_y, 0.64))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.24, 0.24, 0.04), Vector3(-0.24, 0.94, 0.655), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.torus(root, &"amber", 0.055, 0.085, Vector3(-0.04, 0.82, 0.665), Vector3(90.0, 0.0, 0.0), 8, 4)
	# Glowing side windows with team-blue shutters.
	for side_x: float in [-1.0, 1.0]:
		var wall_x: float = -0.20 + side_x * 0.90
		StructureModelFactory._add_window(root, Vector3(wall_x, 1.20, -0.34), 0.24, 0.30, side_x * 90.0, true, &"wood_dark")
		for side_z: float in [-0.19, 0.19]:
			PlaceholderPalette.box(root, &"team_blue", Vector3(0.06, 0.34, 0.11), Vector3(wall_x + side_x * 0.02, 1.20, -0.34 + side_z))
			PlaceholderPalette.box(root, &"gold", Vector3(0.065, 0.045, 0.12), Vector3(wall_x + side_x * 0.025, 1.38, -0.34 + side_z))
	# Carved antler totem: leaf-wrapped post, bone stag skull and branching crown.
	var totem := PlaceholderPalette.group(root, "AntlerTotem", Vector3(0.82, 0.0, 0.82))
	PlaceholderPalette.cylinder(totem, &"wood_dark", 0.085, 0.12, 2.58, Vector3(0.0, 1.29, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.torus(totem, &"gold", 0.09, 0.135, Vector3(0.0, 0.36, 0.0), Vector3.ZERO, 10, 4)
	PlaceholderPalette.torus(totem, &"amber", 0.085, 0.125, Vector3(0.0, 1.24, 0.0), Vector3.ZERO, 10, 4)
	PlaceholderPalette.torus(totem, &"leaf_cloak", 0.10, 0.16, Vector3(0.0, 2.02, 0.0), Vector3.ZERO, 10, 4)
	PlaceholderPalette.prism(totem, &"leaf_cloak", Vector3(0.26, 0.44, 0.10), Vector3(0.0, 1.94, 0.12))
	PlaceholderPalette.sphere(totem, &"bone", 0.165, 0.27, Vector3(0.0, 2.66, 0.04), Vector3.ZERO, 8, 3)
	PlaceholderPalette.prism(totem, &"bone", Vector3(0.15, 0.26, 0.16), Vector3(0.0, 2.50, 0.15), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(totem, &"bone", Vector3(0.15, 0.13, 0.24), Vector3(0.0, 2.58, 0.22))
	PlaceholderPalette.sphere(totem, &"soot", 0.045, 0.07, Vector3(0.0, 2.55, 0.34), Vector3.ZERO, 5, 2)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(totem, &"amber", 0.045, 0.075, Vector3(side * 0.095, 2.69, 0.17), Vector3.ZERO, 6, 2)
		PlaceholderPalette.prism(totem, &"fur_dark", Vector3(0.10, 0.20, 0.08), Vector3(side * 0.17, 2.76, 0.0), Vector3(0.0, 0.0, side * -34.0))
		PlaceholderPalette.cylinder(totem, &"bone", 0.026, 0.048, 0.56, Vector3(side * 0.22, 2.94, 0.0), Vector3(0.0, 0.0, side * -38.0), 6)
		PlaceholderPalette.cylinder(totem, &"bone", 0.018, 0.036, 0.56, Vector3(side * 0.48, 3.28, 0.0), Vector3(0.0, 0.0, side * -14.0), 6)
		PlaceholderPalette.cylinder(totem, &"bone", 0.014, 0.028, 0.46, Vector3(side * 0.53, 3.66, 0.01), Vector3(0.0, 0.0, side * 4.0), 5)
		PlaceholderPalette.cylinder(totem, &"bone", 0.014, 0.030, 0.42, Vector3(side * 0.33, 3.32, 0.01), Vector3(0.0, 0.0, side * 16.0), 5)
		PlaceholderPalette.cylinder(totem, &"bone", 0.014, 0.028, 0.34, Vector3(side * 0.48, 3.18, 0.0), Vector3(0.0, 0.0, side * 34.0), 5)
		PlaceholderPalette.sphere(totem, &"bone", 0.035, 0.06, Vector3(side * 0.56, 3.92, 0.01), Vector3.ZERO, 5, 2)
		PlaceholderPalette.box(totem, &"team_blue", Vector3(0.075, 0.44, 0.03), Vector3(side * 0.42, 3.02, 0.06))
		PlaceholderPalette.box(totem, &"team_blue_light", Vector3(0.03, 0.20, 0.035), Vector3(side * 0.42, 3.12, 0.065))
		PlaceholderPalette.sphere(totem, &"moss", 0.075, 0.10, Vector3(side * 0.30, 3.52, 0.0), Vector3.ZERO, 6, 2)
	# Split-log woodpile stacked at the left front and amber herb bundles at the porch.
	for log_i: int in range(3):
		PlaceholderPalette.cylinder(root, &"wood", 0.085, 0.085, 0.52, Vector3(-1.00, 0.34 + 0.15 * float(log_i % 2), 0.72 + 0.17 * float(log_i)), Vector3(0.0, 0.0, 90.0), 7)
		PlaceholderPalette.cylinder(root, &"log_end" if log_i == 2 else &"wood_light", 0.075, 0.075, 0.06, Vector3(-0.73, 0.49, 0.72 + 0.17 * float(log_i)), Vector3(0.0, 0.0, 90.0), 7)
	for herb_i: int in range(2):
		PlaceholderPalette.cylinder(root, &"amber", 0.045, 0.06, 0.26, Vector3(-0.88 + 0.12 * float(herb_i), 1.54, 0.82), Vector3(0.0, 0.0, 6.0 - 12.0 * float(herb_i)), 6)
		PlaceholderPalette.box(root, &"leaf_green", Vector3(0.14, 0.10, 0.10), Vector3(-0.88 + 0.12 * float(herb_i), 1.40, 0.82))
	return root


# --- Caravanserai -----------------------------------------------------------

static func _build_caravanserai() -> Node3D:
	return NationCaravanseraiVisuals.build()


static func _legacy_caravanserai() -> Node3D:
	var root := CharacterModelFactory._new_root("CaravanseraiBuildingModel")
	# Sandstone plinth, paved courtyard and front step.
	PlaceholderPalette.box(root, &"sand_dark", Vector3(2.90, 0.20, 2.70), Vector3(0.0, 0.10, -0.04))
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.62, 0.06, 0.88), Vector3(0.0, 0.23, 0.78))
	PlaceholderPalette.box(root, &"sand", Vector3(1.30, 0.10, 0.30), Vector3(0.0, 0.05, 1.33))
	# Main sandstone inn block with plaster banding, corner pillars and parapet.
	PlaceholderPalette.box(root, &"sand", Vector3(2.40, 2.00, 1.60), Vector3(0.0, 1.20, -0.44))
	PlaceholderPalette.box(root, &"sand_dark", Vector3(2.46, 0.30, 1.66), Vector3(0.0, 0.35, -0.44))
	PlaceholderPalette.box(root, &"plaster_dark", Vector3(2.42, 0.12, 1.62), Vector3(0.0, 1.34, -0.44))
	PlaceholderPalette.box(root, &"gold", Vector3(2.44, 0.075, 1.64), Vector3(0.0, 2.14, -0.44))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.28, 2.04, 0.28), Vector3(side * 1.08, 1.22, 0.22))
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.28, 2.04, 0.28), Vector3(side * 1.08, 1.22, -1.10))
		PlaceholderPalette.box(root, &"gold", Vector3(0.32, 0.10, 0.32), Vector3(side * 1.08, 2.20, 0.22))
		for merlon_i: int in range(3):
			PlaceholderPalette.box(root, &"sand", Vector3(0.26, 0.20, 0.22), Vector3(side * 0.24 + side * -0.48 * float(merlon_i), 2.34, 0.34))
		# Wing walls enclosing the courtyard, with teal niches and gold lamps.
		PlaceholderPalette.box(root, &"sand", Vector3(0.42, 1.30, 0.92), Vector3(side * 1.24, 0.85, 0.70))
		PlaceholderPalette.box(root, &"sand_dark", Vector3(0.46, 0.14, 0.96), Vector3(side * 1.24, 1.50, 0.70))
		PlaceholderPalette.box(root, &"deep_teal", Vector3(0.05, 0.88, 0.44), Vector3(side * 1.03, 0.82, 0.70))
		PlaceholderPalette.box(root, &"gold", Vector3(0.06, 0.10, 0.54), Vector3(side * 1.035, 1.30, 0.70))
		PlaceholderPalette.box(root, &"gold", Vector3(0.06, 0.08, 0.54), Vector3(side * 1.035, 0.34, 0.70))
		PlaceholderPalette.sphere(root, &"window_glow", 0.075, 0.12, Vector3(side * 1.06, 1.12, 1.06), Vector3.ZERO, 6, 3)
		# Upper arched side windows with teal shutters.
		for win_z: float in [-0.82, -0.10]:
			PlaceholderPalette.box(root, &"gold", Vector3(0.07, 0.62, 0.40), Vector3(side * 1.20, 1.72, win_z))
			PlaceholderPalette.box(root, &"window_glow", Vector3(0.06, 0.48, 0.28), Vector3(side * 1.235, 1.70, win_z))
			PlaceholderPalette.prism(root, &"window_glow", Vector3(0.06, 0.20, 0.28), Vector3(side * 1.235, 2.03, win_z))
			PlaceholderPalette.box(root, &"deep_teal", Vector3(0.055, 0.62, 0.12), Vector3(side * 1.24, 1.72, win_z - 0.27))
			PlaceholderPalette.box(root, &"deep_teal", Vector3(0.055, 0.62, 0.12), Vector3(side * 1.24, 1.72, win_z + 0.27))
	# Arched teal inn door behind the courtyard with gold frame and blue inlay.
	var door := PlaceholderPalette.group(root, "InnDoor", Vector3(0.0, 0.20, 0.36))
	PlaceholderPalette.box(door, &"gold", Vector3(0.96, 1.36, 0.10), Vector3(0.0, 0.68, 0.0))
	PlaceholderPalette.prism(door, &"gold", Vector3(0.96, 0.34, 0.10), Vector3(0.0, 1.52, 0.0))
	PlaceholderPalette.box(door, &"deep_teal", Vector3(0.78, 1.24, 0.055), Vector3(0.0, 0.64, 0.06))
	PlaceholderPalette.prism(door, &"deep_teal", Vector3(0.78, 0.28, 0.055), Vector3(0.0, 1.38, 0.06))
	PlaceholderPalette.box(door, &"team_blue", Vector3(0.24, 0.98, 0.05), Vector3(0.0, 0.58, 0.08))
	PlaceholderPalette.box(door, &"gold_bright", Vector3(0.32, 0.08, 0.06), Vector3(0.0, 0.64, 0.095))
	for stud_x: float in [-0.28, 0.28]:
		for stud_y: float in [0.36, 0.92]:
			PlaceholderPalette.sphere(door, &"gold_bright", 0.045, 0.075, Vector3(stud_x, stud_y, 0.09), Vector3.ZERO, 5, 2)
	# Striped teal-and-canvas awning on sandstone posts with gold fringe.
	var awning := PlaceholderPalette.group(root, "StripedAwning", Vector3.ZERO)
	for post_x: float in [-0.86, 0.86]:
		for post_z: float in [0.46, 1.12]:
			PlaceholderPalette.cylinder(awning, &"sand_dark", 0.065, 0.085, 1.48, Vector3(post_x, 0.96, post_z), Vector3.ZERO, 8)
			PlaceholderPalette.sphere(awning, &"gold", 0.08, 0.12, Vector3(post_x, 1.72, post_z), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(awning, &"wood_dark", Vector3(1.92, 0.09, 0.09), Vector3(0.0, 1.66, 1.12))
	PlaceholderPalette.box(awning, &"wood_dark", Vector3(1.92, 0.09, 0.09), Vector3(0.0, 1.66, 0.46))
	for stripe_i: int in range(6):
		var stripe_x: float = -0.75 + 0.30 * float(stripe_i)
		var stripe_mat: StringName = &"deep_teal" if stripe_i % 2 == 0 else &"canvas"
		PlaceholderPalette.box(awning, stripe_mat, Vector3(0.30, 0.05, 0.94), Vector3(stripe_x, 1.78, 0.79), Vector3(16.0, 0.0, 0.0))
		PlaceholderPalette.prism(awning, stripe_mat, Vector3(0.30, 0.18, 0.05), Vector3(stripe_x, 1.60, 1.24), Vector3(0.0, 0.0, 180.0))
		PlaceholderPalette.box(awning, &"gold", Vector3(0.30, 0.045, 0.06), Vector3(stripe_x, 1.52, 1.24))
	# Hanging gold courtyard lanterns and a team-blue runner carpet.
	var lanterns := PlaceholderPalette.group(root, "CourtyardLanterns", Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		var lx: float = side * 0.62
		PlaceholderPalette.box(lanterns, &"iron_dark", Vector3(0.025, 0.22, 0.025), Vector3(lx, 1.51, 1.10))
		PlaceholderPalette.box(lanterns, &"gold", Vector3(0.20, 0.06, 0.20), Vector3(lx, 1.39, 1.10))
		PlaceholderPalette.box(lanterns, &"window_glow", Vector3(0.14, 0.22, 0.14), Vector3(lx, 1.26, 1.10))
		PlaceholderPalette.box(lanterns, &"gold", Vector3(0.18, 0.05, 0.18), Vector3(lx, 1.14, 1.10))
		PlaceholderPalette.sphere(lanterns, &"gold_bright", 0.04, 0.07, Vector3(lx, 1.09, 1.10), Vector3.ZERO, 5, 2)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.44, 0.035, 0.74), Vector3(0.0, 0.275, 0.78))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.12, 0.04, 0.66), Vector3(0.0, 0.28, 0.78))
	PlaceholderPalette.box(root, &"gold", Vector3(0.48, 0.035, 0.06), Vector3(0.0, 0.28, 1.13))
	PlaceholderPalette.box(root, &"gold", Vector3(0.48, 0.035, 0.06), Vector3(0.0, 0.28, 0.43))
	# Ribbed teal dome on a sandstone drum with gold finial and crescent.
	PlaceholderPalette.cylinder(root, &"sand_dark", 0.64, 0.72, 0.46, Vector3(0.0, 2.42, -0.44), Vector3.ZERO, 12)
	PlaceholderPalette.torus(root, &"gold", 0.66, 0.75, Vector3(0.0, 2.64, -0.44), Vector3.ZERO, 14, 4)
	PlaceholderPalette.sphere(root, &"roof_teal", 0.66, 1.12, Vector3(0.0, 2.96, -0.44), Vector3.ZERO, 12, 6)
	for rib_deg: float in [0.0, 45.0, 90.0, 135.0]:
		PlaceholderPalette.torus(root, &"gold", 0.655, 0.70, Vector3(0.0, 2.96, -0.44), Vector3(0.0, rib_deg, 0.0), 14, 4)
	PlaceholderPalette.cylinder(root, &"gold_bright", 0.035, 0.06, 0.42, Vector3(0.0, 3.58, -0.44), Vector3.ZERO, 8)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.10, 0.16, Vector3(0.0, 3.80, -0.44), Vector3.ZERO, 7, 3)
	PlaceholderPalette.torus(root, &"gold_bright", 0.09, 0.145, Vector3(0.0, 3.94, -0.44), Vector3(90.0, 0.0, 0.0), 10, 4)
	PlaceholderPalette.prism(root, &"gold_bright", Vector3(0.12, 0.24, 0.08), Vector3(0.0, 4.02, -0.44))
	# Slender corner minaret with balcony, teal cap and gold crescent.
	PlaceholderPalette.cylinder(root, &"sand", 0.22, 0.30, 2.60, Vector3(-1.00, 1.50, -1.02), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"sand_dark", 0.32, 0.34, 0.20, Vector3(-1.00, 2.72, -1.02), Vector3.ZERO, 8)
	PlaceholderPalette.torus(root, &"gold", 0.26, 0.34, Vector3(-1.00, 2.84, -1.02), Vector3.ZERO, 10, 4)
	PlaceholderPalette.cylinder(root, &"sand", 0.17, 0.23, 1.16, Vector3(-1.00, 3.44, -1.02), Vector3.ZERO, 8)
	PlaceholderPalette.box(root, &"window_glow", Vector3(0.16, 0.30, 0.05), Vector3(-1.00, 3.44, -0.81))
	PlaceholderPalette.torus(root, &"gold", 0.18, 0.25, Vector3(-1.00, 4.02, -1.02), Vector3.ZERO, 10, 4)
	PlaceholderPalette.sphere(root, &"roof_teal", 0.25, 0.46, Vector3(-1.00, 4.26, -1.02), Vector3.ZERO, 9, 4)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.06, 0.10, Vector3(-1.00, 4.52, -1.02), Vector3.ZERO, 6, 3)
	PlaceholderPalette.prism(root, &"gold_bright", Vector3(0.09, 0.20, 0.06), Vector3(-1.00, 4.60, -1.02))
	# Clay jars and fruit baskets in the courtyard corners.
	for jar: Array in [[Vector3(-0.60, 0.26, 0.50), &"roof_rust"], [Vector3(0.62, 0.26, 0.52), &"roof_rust"], [Vector3(0.58, 0.26, 0.40), &"bronze"]]:
		var jar_pos: Vector3 = jar[0]
		PlaceholderPalette.cylinder(root, jar[1] as StringName, 0.075, 0.13, 0.34, jar_pos + Vector3(0.0, 0.14, 0.0), Vector3.ZERO, 8)
		PlaceholderPalette.torus(root, &"gold", 0.065, 0.10, jar_pos + Vector3(0.0, 0.30, 0.0), Vector3.ZERO, 8, 4)
	PlaceholderPalette.sphere(root, &"amber", 0.075, 0.11, Vector3(-0.54, 0.42, 0.56), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"leaf_green", 0.065, 0.10, Vector3(-0.46, 0.40, 0.50), Vector3.ZERO, 6, 3)
	# Twin team-blue pennants on poles above the courtyard wings.
	var banners := PlaceholderPalette.group(root, "InnBanner", Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		var pole_x: float = side * 1.24
		PlaceholderPalette.cylinder(banners, &"wood_dark", 0.035, 0.048, 1.66, Vector3(pole_x, 2.30, 0.80), Vector3.ZERO, 7)
		PlaceholderPalette.sphere(banners, &"gold_bright", 0.07, 0.11, Vector3(pole_x, 3.16, 0.80), Vector3.ZERO, 6, 3)
		PlaceholderPalette.box(banners, &"team_blue", Vector3(0.42, 0.30, 0.035), Vector3(pole_x - side * 0.25, 2.86, 0.82))
		PlaceholderPalette.box(banners, &"team_blue_light", Vector3(0.18, 0.09, 0.04), Vector3(pole_x - side * 0.21, 2.90, 0.825))
		PlaceholderPalette.prism(banners, &"team_blue_dark", Vector3(0.42, 0.18, 0.035), Vector3(pole_x - side * 0.25, 2.63, 0.82), Vector3(0.0, 0.0, 180.0))
	return root

