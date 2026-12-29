class_name NationCharacterFactory
extends RefCounted
## Nation-unique unit models: Dawnblade, Luminarch, Ironbreaker, Runebreaker,
## Thornstalker, Stagrider, Dune Lancer and Sandcaller.
## Primitives only, cached PlaceholderPalette materials, feet on y = 0, front +Z.


static func build(key: StringName) -> Node3D:
	match key:
		&"unit.dawnblade":
			return _build_dawnblade()
		&"unit.luminarch":
			return _build_luminarch()
		&"unit.ironbreaker":
			return _build_ironbreaker()
		&"unit.runebreaker":
			return _build_runebreaker()
		&"unit.thornstalker":
			return _build_thornstalker()
		&"unit.stagrider":
			return _build_stagrider()
		&"unit.dune_lancer":
			return _build_dune_lancer()
		&"unit.sandcaller":
			return _build_sandcaller()
		_:
			push_warning("NationCharacterFactory: unknown nation key '%s'." % String(key))
			return null


static func _add_sun_disc(parent: Node3D, pos: Vector3, radius: float, rays: int, ray_mat: StringName = &"gold_bright") -> Node3D:
	var disc := PlaceholderPalette.group(parent, "SunDisc", pos)
	PlaceholderPalette.cylinder(disc, &"gold_bright", radius, radius, 0.07, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 12)
	PlaceholderPalette.torus(disc, &"gold", radius * 0.82, radius * 1.02, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 12, 4)
	PlaceholderPalette.sphere(disc, &"sun_orange", radius * 0.52, radius * 0.62, Vector3(0.0, 0.0, 0.06), Vector3.ZERO, 8, 3)
	if rays > 0:
		for ray_i: int in range(rays):
			var angle: float = 360.0 * float(ray_i) / float(rays)
			PlaceholderPalette.prism(disc, ray_mat, Vector3(radius * 0.34, radius * 0.46, 0.06), Vector3(sin(deg_to_rad(angle)), cos(deg_to_rad(angle)), 0.0) * radius * 1.22, Vector3(0.0, 0.0, -angle))
	return disc


static func _build_dawnblade() -> Node3D:
	var root := CharacterModelFactory._new_root("DawnbladeUnitModel")
	CharacterModelFactory._add_legs(root, &"cloth_white", &"gold_dark", 0.88, 0.18, 0.19)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"steel_light", Vector3(0.20, 0.34, 0.22), Vector3(side * 0.18, 0.40, 0.02))
		PlaceholderPalette.box(root, &"gold", Vector3(0.22, 0.07, 0.25), Vector3(side * 0.18, 0.59, 0.02))
		PlaceholderPalette.box(root, &"ivory", Vector3(0.22, 0.44, 0.07), Vector3(side * 0.25, 0.72, 0.21), Vector3(0.0, 0.0, side * -6.0))
		PlaceholderPalette.box(root, &"gold", Vector3(0.23, 0.07, 0.08), Vector3(side * 0.26, 0.52, 0.22))
		PlaceholderPalette.sphere(root, &"gold", 0.21, 0.34, Vector3(side * 0.50, 1.54, 0.0), Vector3.ZERO, 8, 3)
		PlaceholderPalette.sphere(root, &"ivory", 0.16, 0.26, Vector3(side * 0.53, 1.63, 0.0), Vector3.ZERO, 7, 3)
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.30, 0.08, 0.42), Vector3(side * 0.48, 1.43, 0.0))
		PlaceholderPalette.box(root, &"gold", Vector3(0.32, 0.045, 0.44), Vector3(side * 0.48, 1.39, 0.0))
	PlaceholderPalette.box(root, &"ivory", Vector3(0.34, 0.46, 0.07), Vector3(0.0, 0.72, 0.22))
	PlaceholderPalette.box(root, &"gold", Vector3(0.36, 0.07, 0.08), Vector3(0.0, 0.50, 0.23))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.16, 0.30, 0.08), Vector3(0.0, 0.80, 0.23))
	# Gilded ivory cuirass with a sunburst emblem and layered pauldrons.
	PlaceholderPalette.box(root, &"ivory", Vector3(0.68, 0.62, 0.44), Vector3(0.0, 1.24, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.70, 0.09, 0.46), Vector3(0.0, 0.95, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.44, 0.07, 0.055), Vector3(0.0, 1.45, 0.235))
	_add_sun_disc(root, Vector3(0.0, 1.24, 0.25), 0.14, 4)
	Wave2CharacterFactory._add_cape(root, "SunCape", Vector3(0.0, 1.62, -0.24), 0.74, 1.12, &"ivory", &"gold", 10.0)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.80, 0.09, 0.40), Vector3(0.0, 1.54, 0.02))
	CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-34.0, 0.0, -14.0), &"ivory", &"gold_dark", 0.60, 0.18, 0.46, 1.48)
	CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-56.0, 0.0, 18.0), &"ivory", &"gold_dark", 0.60, 0.18, 0.46, 1.48)
	# Kite shield: ivory field, gold rim, blue cross and sun boss.
	var shield := PlaceholderPalette.group(root, "DawnShield", Vector3(-0.66, 1.14, 0.34), Vector3(0.0, -16.0, -3.0))
	PlaceholderPalette.box(shield, &"ivory", Vector3(0.56, 0.58, 0.08), Vector3(0.0, 0.22, 0.0))
	PlaceholderPalette.prism(shield, &"ivory", Vector3(0.56, 0.52, 0.08), Vector3(0.0, -0.33, 0.0), Vector3(0.0, 0.0, 180.0), 0.5)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(shield, &"gold", Vector3(0.075, 0.60, 0.10), Vector3(side * 0.29, 0.22, 0.0))
		PlaceholderPalette.prism(shield, &"gold", Vector3(0.10, 0.54, 0.10), Vector3(side * 0.16, -0.38, 0.0), Vector3(0.0, 0.0, -side * 26.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.63, 0.075, 0.10), Vector3(0.0, 0.51, 0.0))
	PlaceholderPalette.box(shield, &"team_blue", Vector3(0.56, 0.13, 0.09), Vector3(0.0, 0.42, 0.01))
	PlaceholderPalette.box(shield, &"team_blue", Vector3(0.13, 0.40, 0.09), Vector3(0.0, 0.24, 0.01))
	PlaceholderPalette.sphere(shield, &"gold_bright", 0.105, 0.18, Vector3(0.0, 0.26, 0.09), Vector3.ZERO, 8, 3)
	PlaceholderPalette.torus(shield, &"gold_bright", 0.12, 0.16, Vector3(0.0, 0.26, 0.075), Vector3(90.0, 0.0, 0.0), 10, 4)
	# Gilded broadsword with a sun-disc guard and ivory grip.
	var sword := PlaceholderPalette.group(root, "DawnSword", Vector3(0.68, 0.92, 0.44), Vector3(8.0, 0.0, -8.0))
	PlaceholderPalette.cylinder(sword, &"ivory", 0.045, 0.045, 0.26, Vector3.ZERO, Vector3.ZERO, 8)
	PlaceholderPalette.sphere(sword, &"gold_bright", 0.085, 0.14, Vector3(0.0, -0.16, 0.0), Vector3.ZERO, 7, 3)
	PlaceholderPalette.box(sword, &"gold", Vector3(0.44, 0.09, 0.11), Vector3(0.0, 0.16, 0.0))
	for tip_x: float in [-0.24, 0.24]:
		PlaceholderPalette.sphere(sword, &"gold_bright", 0.075, 0.14, Vector3(tip_x, 0.16, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.cylinder(sword, &"gold_bright", 0.09, 0.09, 0.055, Vector3(0.0, 0.21, 0.07), Vector3(90.0, 0.0, 0.0), 8)
	PlaceholderPalette.box(sword, &"steel_light", Vector3(0.15, 1.16, 0.05), Vector3(0.0, 0.80, 0.0))
	PlaceholderPalette.box(sword, &"gold_bright", Vector3(0.045, 1.06, 0.058), Vector3(0.0, 0.80, 0.0))
	PlaceholderPalette.prism(sword, &"steel_light", Vector3(0.15, 0.28, 0.05), Vector3(0.0, 1.49, 0.0))
	# Ivory-and-gold barbute with gold sun brow and a blue plume.
	CharacterModelFactory._add_head(root, 1.78)
	PlaceholderPalette.sphere(root, &"ivory", 0.245, 0.36, Vector3(0.0, 1.99, 0.0), Vector3.ZERO, 9, 4)
	PlaceholderPalette.box(root, &"gold", Vector3(0.48, 0.065, 0.46), Vector3(0.0, 1.86, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.09, 0.26, 0.32), Vector3(0.0, 2.02, 0.20))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"steel_light", Vector3(0.10, 0.22, 0.30), Vector3(side * 0.22, 1.86, 0.02))
	PlaceholderPalette.cylinder(root, &"gold_bright", 0.075, 0.075, 0.05, Vector3(0.0, 2.02, 0.235), Vector3(90.0, 0.0, 0.0), 8)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.14, 0.16, 0.44), Vector3(0.0, 2.22, -0.02))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.10, 0.10, 0.34), Vector3(0.0, 2.31, -0.02))
	PlaceholderPalette.prism(root, &"team_blue_dark", Vector3(0.14, 0.32, 0.16), Vector3(0.0, 2.24, -0.30), Vector3(-28.0, 0.0, 0.0))
	return root


# --- Luminarch --------------------------------------------------------------

static func _build_luminarch() -> Node3D:
	var root := CharacterModelFactory._new_root("LuminarchUnitModel")
	PlaceholderPalette.cylinder(root, &"ivory", 0.34, 0.52, 1.16, Vector3(0.0, 0.58, -0.04), Vector3.ZERO, 10)
	PlaceholderPalette.cylinder(root, &"cloth_white", 0.31, 0.47, 1.16, Vector3(0.0, 0.59, 0.03), Vector3.ZERO, 10)
	PlaceholderPalette.torus(root, &"gold", 0.46, 0.53, Vector3(0.0, 0.075, 0.0), Vector3.ZERO, 12, 4)
	PlaceholderPalette.torus(root, &"gold_bright", 0.40, 0.455, Vector3(0.0, 0.23, 0.01), Vector3.ZERO, 12, 4)
	for fold_x: float in [-0.27, 0.27]:
		PlaceholderPalette.box(root, &"ivory", Vector3(0.075, 0.94, 0.06), Vector3(fold_x, 0.55, 0.39), Vector3(-9.0, 0.0, fold_x * -18.0))
	for fold_x: float in [-0.16, 0.16]:
		PlaceholderPalette.box(root, &"gold", Vector3(0.035, 0.86, 0.055), Vector3(fold_x, 0.56, 0.425), Vector3(-9.0, 0.0, fold_x * -18.0))
	# Blue stole with gold suns and a gold fringe.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.22, 0.98, 0.05), Vector3(0.0, 0.65, 0.44), Vector3(-7.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.24, 0.07, 0.055), Vector3(0.0, 0.19, 0.495))
	for star_y: float in [0.86, 0.62, 0.40]:
		PlaceholderPalette.box(root, &"gold_bright", Vector3(0.085, 0.085, 0.04), Vector3(0.0, star_y, 0.475), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.cylinder(root, &"team_blue", 0.34, 0.37, 0.15, Vector3(0.0, 1.10, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.cylinder(root, &"gold", 0.365, 0.37, 0.055, Vector3(0.0, 1.10, 0.0), Vector3.ZERO, 10)
	_add_sun_disc(root, Vector3(0.0, 1.10, 0.37), 0.10, 0)
	# White-and-gold torso with a layered gold collar and sun medallion.
	PlaceholderPalette.box(root, &"ivory", Vector3(0.62, 0.58, 0.40), Vector3(0.0, 1.44, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.30, 0.07, 0.055), Vector3(0.0, 1.16, 0.215))
	for clasp_y: float in [1.30, 1.46]:
		PlaceholderPalette.sphere(root, &"gold_bright", 0.045, 0.075, Vector3(0.0, clasp_y, 0.245), Vector3.ZERO, 6, 2)
	PlaceholderPalette.box(root, &"cloth_white", Vector3(0.88, 0.20, 0.50), Vector3(0.0, 1.71, -0.01))
	PlaceholderPalette.box(root, &"gold", Vector3(0.90, 0.075, 0.52), Vector3(0.0, 1.62, -0.01))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.92, 0.045, 0.54), Vector3(0.0, 1.80, -0.01))
	PlaceholderPalette.box(root, &"ivory", Vector3(0.62, 0.22, 0.16), Vector3(0.0, 1.86, -0.20), Vector3(-22.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.64, 0.06, 0.17), Vector3(0.0, 1.97, -0.24), Vector3(-22.0, 0.0, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(root, &"gold_bright", 0.055, 0.09, Vector3(side * 0.34, 1.74, 0.22), Vector3.ZERO, 6, 2)
		PlaceholderPalette.prism(root, &"ivory", Vector3(0.28, 0.34, 0.42), Vector3(side * 0.48, 1.60, -0.02), Vector3(0.0, 0.0, side * -20.0))
		PlaceholderPalette.box(root, &"gold", Vector3(0.30, 0.06, 0.44), Vector3(side * 0.53, 1.44, -0.02), Vector3(0.0, 0.0, side * -20.0))
	# Wide white bell sleeves with gold cuffs; left palm raised under a light orb.
	var arm_left := CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-100.0, 0.0, -26.0), &"ivory", &"skin", 0.62, 0.23, 0.42, 1.62)
	PlaceholderPalette.cylinder(arm_left, &"cloth_white", 0.17, 0.25, 0.26, Vector3(0.0, -0.52, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.torus(arm_left, &"gold", 0.22, 0.27, Vector3(0.0, -0.63, 0.0), Vector3.ZERO, 8, 4)
	PlaceholderPalette.sphere(arm_left, &"skin", 0.075, 0.14, Vector3(0.0, -0.72, 0.02), Vector3.ZERO, 6, 3)
	var arm_right := CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-56.0, 0.0, 22.0), &"ivory", &"skin", 0.62, 0.21, 0.42, 1.62)
	PlaceholderPalette.cylinder(arm_right, &"cloth_white", 0.17, 0.25, 0.26, Vector3(0.0, -0.52, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.torus(arm_right, &"gold", 0.22, 0.27, Vector3(0.0, -0.63, 0.0), Vector3.ZERO, 8, 4)
	PlaceholderPalette.sphere(arm_right, &"skin", 0.075, 0.14, Vector3(0.0, -0.72, 0.02), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(arm_right, &"team_blue", Vector3(0.20, 0.075, 0.21), Vector3(0.0, -0.30, 0.0))
	# Head: serene face, white cowl, gold circlet and blue temple ribbons.
	CharacterModelFactory._add_head(root, 1.82)
	PlaceholderPalette.box(root, &"cloth_white", Vector3(0.38, 0.28, 0.20), Vector3(0.0, 1.98, -0.14))
	PlaceholderPalette.prism(root, &"cloth_white", Vector3(0.34, 0.34, 0.30), Vector3(0.0, 2.16, -0.20), Vector3(-24.0, 0.0, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"ivory", Vector3(0.09, 0.36, 0.28), Vector3(side * 0.20, 1.84, -0.02))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.055, 0.30, 0.05), Vector3(side * 0.205, 1.66, 0.06))
	PlaceholderPalette.box(root, &"gold", Vector3(0.44, 0.075, 0.43), Vector3(0.0, 1.93, 0.0))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.06, 0.10, Vector3(0.0, 2.02, 0.19), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(root, &"cloth_white", Vector3(0.22, 0.30, 0.12), Vector3(0.0, 1.58, 0.17), Vector3(10.0, 0.0, 0.0))
	# Glowing halo ring floating behind the cowl.
	var halo := PlaceholderPalette.group(root, "Halo", Vector3(0.0, 2.46, -0.10))
	PlaceholderPalette.torus(halo, &"gold_bright", 0.25, 0.31, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 16, 4)
	PlaceholderPalette.torus(halo, &"holy_glow", 0.19, 0.225, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 14, 4)
	# Luminous staff: gold shaft, wing finials and a radiant holy orb.
	var staff := PlaceholderPalette.group(root, "LuminarchStaff", Vector3(0.64, 0.0, 0.30), Vector3(0.0, 0.0, -4.0))
	PlaceholderPalette.cylinder(staff, &"gold", 0.038, 0.058, 2.16, Vector3(0.0, 1.08, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(staff, &"ivory", 0.062, 0.062, 0.34, Vector3(0.0, 1.30, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(staff, &"gold_bright", 0.07, 0.085, 0.14, Vector3(0.0, 0.07, 0.0), Vector3.ZERO, 8)
	for collar_y: float in [0.44, 0.96, 1.64, 2.02]:
		PlaceholderPalette.torus(staff, &"gold_bright", 0.055, 0.085, Vector3(0.0, collar_y, 0.0), Vector3.ZERO, 8, 4)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.cylinder(staff, &"gold", 0.028, 0.055, 0.48, Vector3(side * 0.21, 2.24, 0.0), Vector3(0.0, 0.0, side * 30.0), 6)
		PlaceholderPalette.prism(staff, &"gold_bright", Vector3(0.10, 0.24, 0.07), Vector3(side * 0.33, 2.46, 0.0), Vector3(0.0, 0.0, side * -10.0))
	PlaceholderPalette.sphere(staff, &"holy_glow", 0.17, 0.32, Vector3(0.0, 2.40, 0.0), Vector3.ZERO, 10, 4)
	PlaceholderPalette.sphere(staff, &"cloth_white", 0.085, 0.17, Vector3(0.0, 2.40, 0.0), Vector3.ZERO, 8, 3)
	PlaceholderPalette.torus(staff, &"gold_bright", 0.18, 0.23, Vector3(0.0, 2.40, 0.0), Vector3(90.0, 0.0, 0.0), 12, 4)
	PlaceholderPalette.prism(staff, &"gold_bright", Vector3(0.11, 0.22, 0.08), Vector3(0.0, 2.68, 0.0))
	# Blue-white light orb hovering over the raised left palm.
	PlaceholderPalette.sphere(root, &"holy_glow", 0.10, 0.19, Vector3(-0.74, 1.90, 0.52), Vector3.ZERO, 8, 3)
	PlaceholderPalette.torus(root, &"gold_bright", 0.11, 0.14, Vector3(-0.74, 1.90, 0.52), Vector3(90.0, 0.0, 0.0), 10, 4)
	PlaceholderPalette.prism(root, &"holy_glow", Vector3(0.08, 0.24, 0.08), Vector3(-0.74, 2.08, 0.52))
	return root


# --- Ironbreaker ------------------------------------------------------------

static func _build_ironbreaker() -> Node3D:
	var root := CharacterModelFactory._new_root("IronbreakerUnitModel")
	CharacterModelFactory._add_legs(root, &"steel_dark", &"iron_dark", 0.86, 0.22, 0.23)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.27, 0.24, 0.32), Vector3(side * 0.22, 0.30, 0.03))
		PlaceholderPalette.box(root, &"steel", Vector3(0.26, 0.12, 0.30), Vector3(side * 0.22, 0.50, 0.02))
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.13, 0.38, 0.06), Vector3(side * 0.25, 0.74, 0.24), Vector3(0.0, 0.0, side * -8.0))
		PlaceholderPalette.sphere(root, &"steel", 0.27, 0.44, Vector3(side * 0.60, 1.56, 0.0), Vector3.ZERO, 8, 3)
		PlaceholderPalette.sphere(root, &"steel_light", 0.20, 0.32, Vector3(side * 0.63, 1.67, 0.0), Vector3.ZERO, 7, 3)
		PlaceholderPalette.box(root, &"ember_red", Vector3(0.32, 0.055, 0.44), Vector3(side * 0.58, 1.40, 0.0))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.32, 0.075, 0.46), Vector3(side * 0.58, 1.46, 0.0))
	# Barrel torso in riveted steel plates with ember forge vents.
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.86, 0.68, 0.54), Vector3(0.0, 1.28, 0.0))
	PlaceholderPalette.box(root, &"steel", Vector3(0.90, 0.19, 0.58), Vector3(0.0, 1.47, 0.0))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.84, 0.17, 0.56), Vector3(0.0, 1.16, 0.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.76, 0.11, 0.52), Vector3(0.0, 0.90, 0.0))
	for rivet_x: float in [-0.32, 0.0, 0.32]:
		PlaceholderPalette.sphere(root, &"steel_light", 0.04, 0.065, Vector3(rivet_x, 1.47, 0.30), Vector3.ZERO, 5, 2)
		PlaceholderPalette.sphere(root, &"steel_light", 0.04, 0.065, Vector3(rivet_x, 1.16, 0.29), Vector3.ZERO, 5, 2)
	PlaceholderPalette.box(root, &"soot", Vector3(0.30, 0.30, 0.05), Vector3(0.0, 1.30, 0.275))
	for vent_i: int in range(3):
		PlaceholderPalette.box(root, &"ember_glow", Vector3(0.20, 0.055, 0.045), Vector3(0.0, 1.20 + 0.10 * float(vent_i), 0.295))
	# Blue tabard with a gold forge emblem over the belly plate.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.34, 0.62, 0.05), Vector3(0.0, 0.78, 0.27))
	PlaceholderPalette.box(root, &"gold", Vector3(0.36, 0.07, 0.055), Vector3(0.0, 0.50, 0.275))
	PlaceholderPalette.box(root, &"gold", Vector3(0.22, 0.08, 0.055), Vector3(0.0, 0.74, 0.30), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.sphere(root, &"ember_glow", 0.045, 0.075, Vector3(0.0, 0.74, 0.32), Vector3.ZERO, 6, 2)
	# Massive tower shield: dark steel face, pale plate, ember sigil and blue panel.
	var shield := PlaceholderPalette.group(root, "TowerShield", Vector3(-0.78, 1.06, 0.50), Vector3(0.0, -10.0, -2.0))
	PlaceholderPalette.box(shield, &"steel_dark", Vector3(0.98, 1.70, 0.11), Vector3(0.0, 0.0, 0.0))
	PlaceholderPalette.box(shield, &"iron_dark", Vector3(1.06, 0.12, 0.14), Vector3(0.0, 0.83, 0.0))
	PlaceholderPalette.box(shield, &"iron_dark", Vector3(1.06, 0.12, 0.14), Vector3(0.0, -0.83, 0.0))
	PlaceholderPalette.box(shield, &"iron_dark", Vector3(0.12, 1.70, 0.14), Vector3(-0.47, 0.0, 0.0))
	PlaceholderPalette.box(shield, &"iron_dark", Vector3(0.12, 1.70, 0.14), Vector3(0.47, 0.0, 0.0))
	PlaceholderPalette.box(shield, &"steel", Vector3(0.74, 0.86, 0.06), Vector3(0.0, 0.28, 0.065))
	PlaceholderPalette.box(shield, &"team_blue", Vector3(0.74, 0.42, 0.06), Vector3(0.0, -0.46, 0.065))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.78, 0.07, 0.07), Vector3(0.0, -0.24, 0.07))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.10, 1.62, 0.16), Vector3(0.0, 0.0, 0.02))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.90, 0.09, 0.16), Vector3(0.0, 0.22, 0.02))
	PlaceholderPalette.sphere(shield, &"ember_glow", 0.13, 0.22, Vector3(0.0, 0.30, 0.105), Vector3.ZERO, 8, 3)
	PlaceholderPalette.torus(shield, &"gold_bright", 0.14, 0.18, Vector3(0.0, 0.30, 0.085), Vector3(90.0, 0.0, 0.0), 10, 4)
	for corner: Vector2 in [Vector2(-0.39, 0.73), Vector2(0.39, 0.73), Vector2(-0.39, -0.73), Vector2(0.39, -0.73)]:
		PlaceholderPalette.sphere(shield, &"steel_light", 0.05, 0.08, Vector3(corner.x, corner.y, 0.08), Vector3.ZERO, 5, 2)
	# Thick arms: left braces the tower shield, right swings a forge mace.
	CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-38.0, 0.0, -20.0), &"steel_dark", &"iron_dark", 0.62, 0.22, 0.54, 1.50)
	CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-56.0, 0.0, 20.0), &"steel_dark", &"iron_dark", 0.62, 0.22, 0.54, 1.50)
	for arm_x: float in [-0.56, 0.56]:
		PlaceholderPalette.box(root, &"steel", Vector3(0.26, 0.10, 0.27), Vector3(arm_x, 1.27, 0.22))
	var mace := PlaceholderPalette.group(root, "ForgeMace", Vector3(0.74, 1.10, 0.46), Vector3(6.0, 0.0, -10.0))
	PlaceholderPalette.cylinder(mace, &"iron_dark", 0.05, 0.062, 1.32, Vector3(0.0, -0.10, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(mace, &"leather_dark", 0.062, 0.062, 0.34, Vector3(0.0, -0.06, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(mace, &"steel", 0.075, 0.06, 0.10, Vector3(0.0, 0.56, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.sphere(mace, &"steel_light", 0.19, 0.36, Vector3(0.0, 0.76, 0.0), Vector3.ZERO, 8, 3)
	PlaceholderPalette.sphere(mace, &"ember_glow", 0.075, 0.13, Vector3(0.0, 0.76, 0.16), Vector3.ZERO, 6, 3)
	for flange_i: int in range(4):
		PlaceholderPalette.box(mace, &"steel_dark", Vector3(0.09, 0.38, 0.26), Vector3(0.0, 0.76, 0.0), Vector3(0.0, 45.0 * float(flange_i), 0.0))
	PlaceholderPalette.prism(mace, &"ember_glow", Vector3(0.10, 0.20, 0.10), Vector3(0.0, 1.02, 0.0))
	# Squat bucket helm with ember visor slit, rivets and blue crest.
	CharacterModelFactory._add_head(root, 1.80)
	PlaceholderPalette.box(root, &"steel", Vector3(0.48, 0.42, 0.46), Vector3(0.0, 2.02, 0.0))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.52, 0.09, 0.50), Vector3(0.0, 2.18, 0.0))
	PlaceholderPalette.box(root, &"soot", Vector3(0.38, 0.09, 0.05), Vector3(0.0, 2.04, 0.235))
	PlaceholderPalette.box(root, &"ember_glow", Vector3(0.26, 0.045, 0.045), Vector3(0.0, 2.04, 0.255))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.50, 0.08, 0.48), Vector3(0.0, 1.83, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.14, 0.18, 0.42), Vector3(0.0, 2.36, -0.02))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.10, 0.09, 0.32), Vector3(0.0, 2.46, -0.02))
	return root


# --- Runebreaker ------------------------------------------------------------

static func _build_runebreaker() -> Node3D:
	var root := CharacterModelFactory._new_root("RunebreakerUnitModel")
	CharacterModelFactory._add_legs(root, &"steel_black", &"iron_dark", 0.88, 0.19, 0.21)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.24, 0.38, 0.26), Vector3(side * 0.19, 0.42, 0.02))
		PlaceholderPalette.box(root, &"rune_glow", Vector3(0.10, 0.075, 0.27), Vector3(side * 0.19, 0.56, 0.03))
		PlaceholderPalette.box(root, &"steel_black", Vector3(0.22, 0.40, 0.06), Vector3(side * 0.28, 0.76, 0.245), Vector3(0.0, 0.0, side * -6.0))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.23, 0.075, 0.07), Vector3(side * 0.29, 0.57, 0.255))
	# Dark plate torso criss-crossed with glowing rune bands.
	PlaceholderPalette.box(root, &"steel_black", Vector3(0.80, 0.68, 0.48), Vector3(0.0, 1.27, 0.0))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.84, 0.18, 0.52), Vector3(0.0, 1.48, 0.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.78, 0.12, 0.50), Vector3(0.0, 0.92, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.76, 0.09, 0.50), Vector3(0.0, 1.01, 0.0))
	var chest := PlaceholderPalette.group(root, "RuneChest", Vector3(0.0, 1.27, 0.25))
	PlaceholderPalette.box(chest, &"rune_glow", Vector3(0.075, 0.46, 0.045), Vector3(0.0, 0.0, 0.0))
	PlaceholderPalette.box(chest, &"rune_glow", Vector3(0.34, 0.065, 0.045), Vector3(0.0, 0.13, 0.0))
	PlaceholderPalette.box(chest, &"rune_glow", Vector3(0.28, 0.065, 0.045), Vector3(0.0, -0.07, 0.0), Vector3(0.0, 0.0, 32.0))
	PlaceholderPalette.box(chest, &"rune_glow", Vector3(0.28, 0.065, 0.045), Vector3(0.0, -0.07, 0.0), Vector3(0.0, 0.0, -32.0))
	PlaceholderPalette.sphere(chest, &"rune_glow", 0.07, 0.11, Vector3(0.0, 0.13, 0.035), Vector3.ZERO, 6, 3)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"steel_black", Vector3(0.34, 0.30, 0.48), Vector3(side * 0.54, 1.64, 0.0), Vector3(0.0, 0.0, side * -14.0))
		PlaceholderPalette.prism(root, &"steel_dark", Vector3(0.26, 0.34, 0.16), Vector3(side * 0.62, 1.88, 0.0), Vector3(0.0, 0.0, side * -18.0))
		PlaceholderPalette.sphere(root, &"rune_glow", 0.055, 0.09, Vector3(side * 0.58, 1.68, 0.25), Vector3.ZERO, 6, 2)
		PlaceholderPalette.box(root, &"rune_glow", Vector3(0.22, 0.055, 0.05), Vector3(side * 0.58, 1.56, 0.24))
	Wave2CharacterFactory._add_cape(root, "RuneCape", Vector3(0.0, 1.70, -0.26), 0.84, 1.14, &"team_blue_dark", &"steel_dark", 9.0)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.42, 1.06, 0.045), Vector3(0.0, 1.14, -0.32), Vector3(9.0, 0.0, 0.0))
	# Arms in black plate; left braces the haft, right grips high on the hammer.
	CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-63.4, 0.0, 47.0), &"steel_black", &"iron_dark", 0.62, 0.19, 0.50, 1.50)
	CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-42.3, 0.0, -35.5), &"steel_black", &"iron_dark", 0.62, 0.19, 0.50, 1.50)
	for arm_x: float in [-0.50, 0.50]:
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.22, 0.075, 0.23), Vector3(arm_x, 1.28, 0.15))
		PlaceholderPalette.box(root, &"rune_glow", Vector3(0.20, 0.045, 0.235), Vector3(arm_x, 1.21, 0.15))
	# Colossal rune hammer: dark haft, banded runes, twin prongs and glowing core.
	var hammer := PlaceholderPalette.group(root, "GreatHammer", Vector3(0.58, 0.0, 0.34), Vector3(0.0, 0.0, -4.0))
	PlaceholderPalette.cylinder(hammer, &"wood_dark", 0.055, 0.07, 2.24, Vector3(0.0, 1.12, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(hammer, &"leather_dark", 0.072, 0.072, 0.46, Vector3(0.0, 0.86, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(hammer, &"steel_dark", 0.085, 0.075, 0.12, Vector3(0.0, 0.06, 0.0), Vector3.ZERO, 8)
	for band_y: float in [0.42, 1.24, 1.98]:
		PlaceholderPalette.torus(hammer, &"steel", 0.058, 0.095, Vector3(0.0, band_y, 0.0), Vector3.ZERO, 8, 4)
	var head := PlaceholderPalette.group(hammer, "HammerHead", Vector3(0.0, 2.28, 0.0))
	PlaceholderPalette.box(head, &"steel_black", Vector3(0.94, 0.44, 0.40), Vector3.ZERO)
	PlaceholderPalette.box(head, &"steel_dark", Vector3(1.04, 0.12, 0.46), Vector3(0.0, 0.20, 0.0))
	PlaceholderPalette.box(head, &"steel_dark", Vector3(1.04, 0.12, 0.46), Vector3(0.0, -0.20, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(head, &"steel_light", Vector3(0.10, 0.36, 0.36), Vector3(side * 0.48, 0.0, 0.0))
		PlaceholderPalette.prism(head, &"steel_dark", Vector3(0.28, 0.30, 0.28), Vector3(side * 0.56, 0.0, 0.0), Vector3(0.0, 0.0, side * -90.0))
		PlaceholderPalette.box(head, &"rune_glow", Vector3(0.055, 0.30, 0.05), Vector3(side * 0.30, 0.0, 0.205))
		PlaceholderPalette.box(head, &"rune_glow", Vector3(0.055, 0.30, 0.05), Vector3(side * 0.30, 0.0, -0.205))
	var hammer_runes := PlaceholderPalette.group(head, "HammerRunes", Vector3.ZERO)
	PlaceholderPalette.box(hammer_runes, &"rune_glow", Vector3(0.075, 0.34, 0.045), Vector3(0.0, 0.0, 0.21))
	PlaceholderPalette.box(hammer_runes, &"rune_glow", Vector3(0.34, 0.07, 0.045), Vector3(0.0, 0.10, 0.21))
	PlaceholderPalette.box(hammer_runes, &"rune_glow", Vector3(0.30, 0.07, 0.045), Vector3(0.0, -0.09, 0.21), Vector3(0.0, 0.0, 28.0))
	PlaceholderPalette.box(hammer_runes, &"rune_glow", Vector3(0.30, 0.07, 0.045), Vector3(0.0, -0.09, 0.21), Vector3(0.0, 0.0, -28.0))
	PlaceholderPalette.sphere(hammer_runes, &"rune_glow", 0.085, 0.13, Vector3(0.0, 0.0, 0.23), Vector3.ZERO, 7, 3)
	PlaceholderPalette.prism(head, &"steel_dark", Vector3(0.24, 0.32, 0.30), Vector3(0.0, 0.36, 0.0))
	PlaceholderPalette.sphere(head, &"rune_glow", 0.065, 0.11, Vector3(0.0, 0.54, 0.0), Vector3.ZERO, 6, 3)
	# Horned black helm with glowing rune visor and blue crest.
	CharacterModelFactory._add_head(root, 1.80)
	PlaceholderPalette.sphere(root, &"steel_black", 0.25, 0.36, Vector3(0.0, 2.00, 0.0), Vector3.ZERO, 9, 4)
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.48, 0.065, 0.46), Vector3(0.0, 1.87, 0.0))
	PlaceholderPalette.box(root, &"rune_glow", Vector3(0.30, 0.05, 0.05), Vector3(0.0, 2.02, 0.235))
	PlaceholderPalette.box(root, &"steel", Vector3(0.10, 0.24, 0.32), Vector3(0.0, 1.96, 0.19))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.cylinder(root, &"bone", 0.035, 0.07, 0.36, Vector3(side * 0.30, 2.22, 0.0), Vector3(0.0, 0.0, side * -46.0), 6)
		PlaceholderPalette.cylinder(root, &"bone", 0.02, 0.045, 0.26, Vector3(side * 0.44, 2.40, 0.0), Vector3(0.0, 0.0, side * 10.0), 5)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.14, 0.16, 0.42), Vector3(0.0, 2.24, -0.06))
	PlaceholderPalette.prism(root, &"team_blue_dark", Vector3(0.14, 0.34, 0.16), Vector3(0.0, 2.26, -0.32), Vector3(-30.0, 0.0, 0.0))
	return root


# --- Thornstalker -----------------------------------------------------------

static func _build_thornstalker() -> Node3D:
	var root := CharacterModelFactory._new_root("ThornstalkerUnitModel")
	CharacterModelFactory._add_legs(root, &"forest_dark", &"leather_dark", 0.86, 0.16, 0.17)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"moss", Vector3(0.19, 0.24, 0.21), Vector3(side * 0.16, 0.46, 0.02))
		PlaceholderPalette.box(root, &"leather", Vector3(0.20, 0.07, 0.22), Vector3(side * 0.16, 0.58, 0.02))
		PlaceholderPalette.box(root, &"cloth_olive", Vector3(0.21, 0.34, 0.07), Vector3(side * 0.22, 0.76, 0.21), Vector3(0.0, 0.0, side * -5.0))
		PlaceholderPalette.prism(root, &"moss", Vector3(0.16, 0.24, 0.06), Vector3(side * 0.23, 0.58, 0.22), Vector3(0.0, 0.0, 180.0))
	# Moss-green ranger tunic, leaf clasps and amber-buckled leather belt.
	PlaceholderPalette.box(root, &"leaf_cloak", Vector3(0.54, 0.60, 0.36), Vector3(0.0, 1.24, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.58, 0.32, 0.40), Vector3(0.0, 1.24, 0.0))
	PlaceholderPalette.box(root, &"leather_light", Vector3(0.15, 0.36, 0.05), Vector3(-0.15, 1.26, 0.21), Vector3(0.0, 0.0, 8.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.62, 0.11, 0.42), Vector3(0.0, 0.97, 0.0))
	PlaceholderPalette.box(root, &"amber", Vector3(0.13, 0.13, 0.055), Vector3(0.0, 0.97, 0.22), Vector3(0.0, 0.0, 45.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(root, &"amber", 0.05, 0.08, Vector3(side * 0.20, 1.52, 0.20), Vector3.ZERO, 6, 2)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.15, 0.07, 0.06), Vector3(0.19, 1.44, 0.21))
	# Layered leaf mantle and cloak: overlapping prism leaves fanning down the back.
	var cloak := PlaceholderPalette.group(root, "LeafCloak", Vector3(0.0, 1.62, -0.18))
	PlaceholderPalette.box(cloak, &"forest_dark", Vector3(0.66, 0.86, 0.08), Vector3(0.0, -0.44, -0.10), Vector3(12.0, 0.0, 0.0))
	PlaceholderPalette.box(cloak, &"moss", Vector3(0.80, 0.20, 0.46), Vector3(0.0, 0.0, 0.08))
	for leaf_i: int in range(5):
		var leaf_x: float = -0.40 + 0.20 * float(leaf_i)
		var leaf_mat: StringName = [&"leaf_cloak", &"moss", &"forest_green", &"leaf_cloak", &"moss"][leaf_i]
		PlaceholderPalette.prism(cloak, leaf_mat, Vector3(0.24, 0.46, 0.07), Vector3(leaf_x, -0.36 - 0.06 * float(leaf_i % 2), -0.12), Vector3(16.0, 0.0, (leaf_x / 0.40) * -14.0), 0.5)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.prism(cloak, &"leaf_cloak", Vector3(0.24, 0.44, 0.07), Vector3(side * 0.50, -0.10, 0.02), Vector3(8.0, 0.0, side * 40.0))
		PlaceholderPalette.prism(cloak, &"forest_green", Vector3(0.20, 0.36, 0.07), Vector3(side * 0.60, -0.28, -0.04), Vector3(10.0, 0.0, side * 56.0))
		PlaceholderPalette.prism(cloak, &"moss", Vector3(0.18, 0.32, 0.07), Vector3(side * 0.54, 0.14, 0.10), Vector3(-6.0, 0.0, side * 66.0))
	# Arms: left extends the thorn bow, right draws an amber-fletched arrow.
	var arm_left := CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-64.0, 0.0, -12.0), &"forest_green", &"leather_light", 0.58, 0.16, 0.38, 1.46)
	PlaceholderPalette.box(arm_left, &"moss", Vector3(0.20, 0.14, 0.21), Vector3(0.0, -0.34, 0.0))
	PlaceholderPalette.box(arm_left, &"amber", Vector3(0.21, 0.045, 0.22), Vector3(0.0, -0.34, 0.0))
	var arm_right := CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-52.0, 0.0, 24.0), &"forest_green", &"leather_light", 0.58, 0.16, 0.38, 1.46)
	PlaceholderPalette.box(arm_right, &"team_blue", Vector3(0.18, 0.075, 0.20), Vector3(0.0, -0.22, 0.0))
	# Recurve thorn bow with amber horn tips, leaf wraps and blue grip.
	var bow := PlaceholderPalette.group(root, "ThornBow", Vector3(-0.54, 1.10, 0.34), Vector3(0.0, -8.0, -5.0))
	PlaceholderPalette.box(bow, &"wood_dark", Vector3(0.085, 0.28, 0.085), Vector3.ZERO)
	PlaceholderPalette.box(bow, &"team_blue", Vector3(0.095, 0.10, 0.095), Vector3(0.0, 0.04, 0.0))
	PlaceholderPalette.box(bow, &"moss", Vector3(0.075, 0.20, 0.075), Vector3(-0.05, 0.20, 0.0), Vector3(0.0, 0.0, 14.0))
	for sign_y: float in [-1.0, 1.0]:
		PlaceholderPalette.box(bow, &"wood_light", Vector3(0.065, 0.42, 0.065), Vector3(-0.075, sign_y * 0.30, 0.0), Vector3(0.0, 0.0, sign_y * 22.0))
		PlaceholderPalette.box(bow, &"leaf_cloak", Vector3(0.075, 0.16, 0.075), Vector3(-0.19, sign_y * 0.48, 0.0), Vector3(0.0, 0.0, sign_y * 46.0))
		PlaceholderPalette.box(bow, &"wood_light", Vector3(0.06, 0.38, 0.06), Vector3(-0.31, sign_y * 0.62, 0.0), Vector3(0.0, 0.0, sign_y * 56.0))
		PlaceholderPalette.box(bow, &"amber", Vector3(0.075, 0.13, 0.075), Vector3(-0.46, sign_y * 0.78, 0.0), Vector3(0.0, 0.0, sign_y * 26.0))
		PlaceholderPalette.prism(bow, &"amber", Vector3(0.07, 0.14, 0.06), Vector3(-0.49, sign_y * 0.86, 0.0), Vector3(0.0, 0.0, sign_y * 18.0))
	PlaceholderPalette.box(bow, &"rope", Vector3(0.02, 1.52, 0.02), Vector3(-0.44, 0.0, 0.0))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.035, 0.035, 0.72), Vector3(-0.34, 1.10, 0.36))
	PlaceholderPalette.prism(root, &"steel_light", Vector3(0.075, 0.14, 0.04), Vector3(-0.34, 1.10, 0.74), Vector3(90.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"amber", Vector3(0.065, 0.03, 0.11), Vector3(-0.34, 1.10, 0.02))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.06, 0.03, 0.09), Vector3(-0.34, 1.10, 0.06))
	CharacterModelFactory._add_quiver(root, Vector3(0.18, 1.42, -0.28), Vector3(0.0, 0.0, -24.0))
	# Hooded head with shadowed face, amber eyes and a leaf-crested peak.
	var hood := PlaceholderPalette.group(root, "Hood", Vector3(0.0, 1.90, -0.04))
	PlaceholderPalette.box(hood, &"forest_green", Vector3(0.44, 0.36, 0.44), Vector3.ZERO)
	PlaceholderPalette.prism(hood, &"leaf_cloak", Vector3(0.34, 0.34, 0.32), Vector3(0.0, 0.22, -0.12), Vector3(-26.0, 0.0, 0.0))
	PlaceholderPalette.box(hood, &"moss", Vector3(0.46, 0.09, 0.48), Vector3(0.0, -0.02, 0.06))
	PlaceholderPalette.box(hood, &"soot", Vector3(0.30, 0.24, 0.08), Vector3(0.0, -0.01, 0.20))
	PlaceholderPalette.box(hood, &"skin", Vector3(0.20, 0.18, 0.06), Vector3(0.0, -0.05, 0.225))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(hood, &"amber", Vector3(0.055, 0.04, 0.04), Vector3(side * 0.06, -0.01, 0.26))
		PlaceholderPalette.prism(hood, &"leaf_cloak", Vector3(0.10, 0.26, 0.06), Vector3(side * 0.22, 0.16, -0.04), Vector3(0.0, 0.0, side * -32.0))
	PlaceholderPalette.prism(hood, &"amber", Vector3(0.08, 0.30, 0.04), Vector3(0.14, 0.34, -0.16), Vector3(-20.0, 0.0, -30.0))
	PlaceholderPalette.prism(hood, &"team_blue_light", Vector3(0.07, 0.22, 0.04), Vector3(0.19, 0.28, -0.18), Vector3(-20.0, 0.0, -46.0))
	return root


# --- Stagrider --------------------------------------------------------------

static func _build_stagrider() -> Node3D:
	var root := CharacterModelFactory._new_root("StagriderUnitModel")
	# Great antlered stag: chest, barrel, rump, arched neck, head and four long legs.
	PlaceholderPalette.box(root, &"stag_brown", Vector3(0.68, 0.72, 1.56), Vector3(0.0, 1.24, 0.0))
	PlaceholderPalette.box(root, &"stag_brown", Vector3(0.60, 0.54, 0.44), Vector3(0.0, 1.34, 0.66))
	PlaceholderPalette.box(root, &"stag_brown", Vector3(0.62, 0.56, 0.42), Vector3(0.0, 1.36, -0.66))
	PlaceholderPalette.box(root, &"stag_brown", Vector3(0.36, 0.84, 0.40), Vector3(0.0, 1.72, 0.64), Vector3(24.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"fur", Vector3(0.24, 0.40, 0.24), Vector3(0.0, 1.68, 0.88), Vector3(24.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"stag_brown", Vector3(0.28, 0.30, 0.42), Vector3(0.0, 2.12, 1.02), Vector3(14.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"stag_brown", Vector3(0.20, 0.20, 0.26), Vector3(0.0, 2.02, 1.28), Vector3(14.0, 0.0, 0.0))
	PlaceholderPalette.sphere(root, &"hair_dark", 0.06, 0.10, Vector3(0.0, 1.98, 1.42), Vector3.ZERO, 6, 3)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.prism(root, &"fur_dark", Vector3(0.11, 0.20, 0.08), Vector3(side * 0.15, 2.34, 0.94), Vector3(-12.0, 0.0, side * -26.0))
		PlaceholderPalette.sphere(root, &"hair_dark", 0.045, 0.07, Vector3(side * 0.145, 2.16, 1.12))
		for end_z: float in [-0.56, 0.56]:
			var leg_pivot: Node3D = CharacterModelFactory._quad_pivot(root, side * 0.21, end_z, 0.88)
			CharacterModelFactory._box_on_pivot(leg_pivot, &"stag_brown", Vector3(0.15, 0.72, 0.17), Vector3(side * 0.21, 0.52, end_z))
			CharacterModelFactory._box_on_pivot(leg_pivot, &"fur_dark", Vector3(0.13, 0.18, 0.14), Vector3(side * 0.21, 0.22, end_z))
			CharacterModelFactory._box_on_pivot(leg_pivot, &"leather_dark", Vector3(0.18, 0.10, 0.21), Vector3(side * 0.21, 0.05, end_z + 0.02))
	PlaceholderPalette.sphere(root, &"fur", 0.10, 0.18, Vector3(0.0, 1.46, -0.92))
	# Crown of branching antlers above the stag's brow.
	var antlers := PlaceholderPalette.group(root, "Antlers", Vector3(0.0, 2.26, 1.06))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.cylinder(antlers, &"bone", 0.028, 0.052, 0.58, Vector3(side * 0.22, 0.20, 0.0), Vector3(0.0, 0.0, side * -42.0), 6)
		PlaceholderPalette.cylinder(antlers, &"bone", 0.022, 0.038, 0.54, Vector3(side * 0.51, 0.48, 0.0), Vector3(0.0, 0.0, side * -20.0), 6)
		PlaceholderPalette.cylinder(antlers, &"bone", 0.016, 0.03, 0.36, Vector3(side * 0.57, 0.80, 0.02), Vector3(0.0, 0.0, side * -8.0), 5)
		PlaceholderPalette.cylinder(antlers, &"bone", 0.014, 0.028, 0.34, Vector3(side * 0.31, 0.60, 0.02), Vector3(0.0, 0.0, side * 18.0), 5)
		PlaceholderPalette.cylinder(antlers, &"bone", 0.014, 0.026, 0.28, Vector3(side * 0.69, 0.68, 0.0), Vector3(0.0, 0.0, side * 34.0), 5)
		PlaceholderPalette.sphere(antlers, &"bone", 0.035, 0.06, Vector3(side * 0.54, 0.99, 0.02), Vector3.ZERO, 5, 2)
	# Team-blue saddle blanket, gold-trimmed side drapes, leather saddle and game bag.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.78, 0.08, 0.88), Vector3(0.0, 1.65, -0.02))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.80, 0.05, 0.24), Vector3(0.0, 1.69, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.80, 0.055, 0.07), Vector3(0.0, 1.64, 0.41))
	PlaceholderPalette.box(root, &"gold", Vector3(0.80, 0.055, 0.07), Vector3(0.0, 1.64, -0.45))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.055, 0.38, 0.64), Vector3(side * 0.36, 1.47, -0.02))
		PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.06, 0.11, 0.50), Vector3(side * 0.365, 1.47, -0.02))
		PlaceholderPalette.box(root, &"gold", Vector3(0.06, 0.055, 0.66), Vector3(side * 0.365, 1.28, -0.02))
		PlaceholderPalette.box(root, &"leather", Vector3(0.18, 0.28, 0.32), Vector3(side * 0.38, 1.26, -0.36))
		PlaceholderPalette.box(root, &"leather_light", Vector3(0.20, 0.10, 0.34), Vector3(side * 0.38, 1.40, -0.36))
		PlaceholderPalette.sphere(root, &"amber", 0.05, 0.08, Vector3(side * 0.47, 1.26, -0.26), Vector3.ZERO, 5, 2)
	PlaceholderPalette.box(root, &"leather", Vector3(0.42, 0.14, 0.48), Vector3(0.0, 1.73, -0.02))
	Wave2CharacterFactory._add_rider_legs(root, &"forest_dark", &"leather_dark", 0.42, 1.56, 0.54)
	# Rider: moss-green tunic under leather, blue sash, gold clasp and forest cape.
	PlaceholderPalette.box(root, &"leaf_cloak", Vector3(0.52, 0.58, 0.34), Vector3(0.0, 2.10, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.48, 0.34, 0.38), Vector3(0.0, 2.12, 0.0))
	PlaceholderPalette.box(root, &"leather_light", Vector3(0.07, 0.50, 0.05), Vector3(0.0, 2.10, 0.195), Vector3(0.0, 0.0, 32.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.56, 0.09, 0.39), Vector3(0.0, 1.84, 0.0))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.06, 0.10, Vector3(0.0, 1.84, 0.20), Vector3.ZERO, 6, 3)
	Wave2CharacterFactory._add_cape(root, "StagCape", Vector3(0.0, 2.36, -0.22), 0.64, 0.94, &"forest_dark", &"amber", 12.0)
	PlaceholderPalette.prism(root, &"leaf_cloak", Vector3(0.22, 0.40, 0.06), Vector3(-0.20, 2.08, 0.22), Vector3(0.0, 0.0, 10.0))
	PlaceholderPalette.prism(root, &"moss", Vector3(0.20, 0.36, 0.06), Vector3(0.22, 2.10, 0.22), Vector3(0.0, 0.0, -12.0))
	# Arms: left grips the reins, right levels the antler-tipped hunting spear.
	var arm_left := CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-44.0, 0.0, -18.0), &"leaf_cloak", &"leather_dark", 0.56, 0.16, 0.39, 2.24)
	PlaceholderPalette.box(arm_left, &"moss", Vector3(0.20, 0.12, 0.21), Vector3(0.0, -0.32, 0.0))
	CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-58.0, 0.0, 18.0), &"leaf_cloak", &"leather_dark", 0.56, 0.16, 0.39, 2.24)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.18, 0.075, 0.19), Vector3(0.58, 2.08, 0.24), Vector3(0.0, 0.0, 14.0))
	var spear := PlaceholderPalette.group(root, "StagSpear", Vector3(0.62, 1.44, 0.32), Vector3(6.0, 0.0, -6.0))
	PlaceholderPalette.cylinder(spear, &"wood_light", 0.026, 0.036, 2.20, Vector3(0.0, 0.58, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.cylinder(spear, &"leather_dark", 0.04, 0.04, 0.24, Vector3(0.0, 0.0, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.cylinder(spear, &"amber", 0.045, 0.036, 0.10, Vector3(0.0, 1.68, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.prism(spear, &"steel_light", Vector3(0.14, 0.36, 0.05), Vector3(0.0, 1.90, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.prism(spear, &"bone", Vector3(0.07, 0.24, 0.045), Vector3(side * 0.10, 1.80, 0.0), Vector3(0.0, 0.0, side * -34.0))
	PlaceholderPalette.box(spear, &"team_blue", Vector3(0.32, 0.15, 0.03), Vector3(0.20, 1.52, 0.0))
	PlaceholderPalette.box(spear, &"team_blue_light", Vector3(0.14, 0.06, 0.035), Vector3(0.17, 1.55, 0.0))
	# Hooded rider head with antler circlet, amber clasp and blue feather.
	CharacterModelFactory._add_head(root, 2.66)
	PlaceholderPalette.box(root, &"leaf_cloak", Vector3(0.42, 0.32, 0.42), Vector3(0.0, 2.82, -0.05))
	PlaceholderPalette.prism(root, &"forest_green", Vector3(0.30, 0.30, 0.30), Vector3(0.0, 3.02, -0.16), Vector3(-26.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"moss", Vector3(0.46, 0.09, 0.48), Vector3(0.0, 2.74, 0.04))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.44, 0.05, 0.10), Vector3(0.0, 2.68, 0.21))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.cylinder(root, &"bone", 0.02, 0.035, 0.26, Vector3(side * 0.19, 3.02, 0.0), Vector3(0.0, 0.0, side * -30.0), 5)
		PlaceholderPalette.cylinder(root, &"bone", 0.014, 0.024, 0.18, Vector3(side * 0.28, 3.16, 0.0), Vector3(0.0, 0.0, side * 8.0), 5)
	PlaceholderPalette.prism(root, &"team_blue_light", Vector3(0.08, 0.32, 0.04), Vector3(0.21, 3.04, -0.06), Vector3(0.0, 0.0, -34.0))
	PlaceholderPalette.prism(root, &"amber", Vector3(0.07, 0.22, 0.04), Vector3(0.25, 2.96, -0.08), Vector3(0.0, 0.0, -48.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.035, 0.035, 0.86), Vector3(-0.26, 2.26, 0.58), Vector3(-20.0, 12.0, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.035, 0.035, 0.86), Vector3(0.26, 2.26, 0.58), Vector3(-20.0, -12.0, 0.0))
	return root


# --- Dune Lancer ------------------------------------------------------------

static func _build_dune_lancer() -> Node3D:
	var root := CharacterModelFactory._new_root("DuneLancerUnitModel")
	Wave2CharacterFactory._add_light_horse(root, &"horse_bay", &"sand_dark")
	# Teal-and-sand saddle blanket, side drapes, bedroll and saddlebags.
	PlaceholderPalette.box(root, &"deep_teal", Vector3(0.72, 0.08, 0.86), Vector3(0.0, 1.50, -0.02))
	PlaceholderPalette.box(root, &"sand", Vector3(0.74, 0.05, 0.24), Vector3(0.0, 1.54, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.74, 0.055, 0.07), Vector3(0.0, 1.49, 0.40))
	PlaceholderPalette.box(root, &"gold", Vector3(0.74, 0.055, 0.07), Vector3(0.0, 1.49, -0.44))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"deep_teal", Vector3(0.055, 0.36, 0.64), Vector3(side * 0.33, 1.32, -0.02))
		PlaceholderPalette.box(root, &"sand", Vector3(0.06, 0.10, 0.54), Vector3(side * 0.335, 1.34, -0.02))
		PlaceholderPalette.box(root, &"gold", Vector3(0.06, 0.055, 0.66), Vector3(side * 0.335, 1.14, -0.02))
		PlaceholderPalette.box(root, &"leather", Vector3(0.18, 0.28, 0.32), Vector3(side * 0.37, 1.14, -0.40))
		PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.20, 0.10, 0.34), Vector3(side * 0.37, 1.28, -0.40))
	PlaceholderPalette.box(root, &"leather", Vector3(0.42, 0.13, 0.46), Vector3(0.0, 1.56, -0.02))
	PlaceholderPalette.cylinder(root, &"cloth_cream", 0.105, 0.105, 0.58, Vector3(0.0, 1.68, -0.32), Vector3(0.0, 0.0, 90.0), 8)
	for strap_x: float in [-0.20, 0.20]:
		PlaceholderPalette.box(root, &"leather_dark", Vector3(0.05, 0.22, 0.24), Vector3(strap_x, 1.63, -0.32))
	# Rider: sand robes, teal vest and long trailing cloth wraps.
	Wave2CharacterFactory._add_rider_legs(root, &"sand", &"leather_dark", 0.39, 1.32, 0.50)
	var wraps := PlaceholderPalette.group(root, "ClothWraps", Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		for wrap_i: int in range(3):
			PlaceholderPalette.box(wraps, &"cloth_cream", Vector3(0.19, 0.07, 0.27), Vector3(side * 0.39, 1.16 + 0.12 * float(wrap_i), 0.0), Vector3(0.0, 0.0, side * 4.0))
		PlaceholderPalette.box(wraps, &"deep_teal", Vector3(0.20, 0.09, 0.28), Vector3(side * 0.39, 1.06, 0.03))
	PlaceholderPalette.box(root, &"sand", Vector3(0.52, 0.58, 0.36), Vector3(0.0, 1.86, 0.0))
	PlaceholderPalette.box(root, &"deep_teal", Vector3(0.36, 0.46, 0.06), Vector3(0.0, 1.88, 0.20))
	PlaceholderPalette.box(root, &"gold", Vector3(0.38, 0.07, 0.065), Vector3(0.0, 2.10, 0.205))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.58, 0.12, 0.40), Vector3(0.0, 1.62, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.59, 0.085, 0.41), Vector3(0.0, 1.70, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.13, 0.13, 0.055), Vector3(0.0, 1.62, 0.21), Vector3(0.0, 0.0, 45.0))
	for tail_x: float in [-0.18, 0.18]:
		PlaceholderPalette.prism(wraps, &"cloth_cream", Vector3(0.20, 0.66, 0.055), Vector3(tail_x, 1.34, -0.27), Vector3(18.0, 0.0, tail_x * 40.0))
		PlaceholderPalette.prism(wraps, &"deep_teal", Vector3(0.14, 0.56, 0.05), Vector3(tail_x * 0.5, 1.36, -0.31), Vector3(18.0, 0.0, tail_x * 16.0))
	PlaceholderPalette.box(root, &"sand", Vector3(0.76, 0.18, 0.46), Vector3(0.0, 2.16, -0.02))
	PlaceholderPalette.box(root, &"deep_teal", Vector3(0.78, 0.06, 0.48), Vector3(0.0, 2.07, -0.02))
	# Arms with sleeve wraps; left grips reins, right carries the long dune lance.
	var arm_left := CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-44.0, 0.0, -18.0), &"sand", &"cloth_cream", 0.56, 0.16, 0.39, 1.99)
	for wrap_i: int in range(3):
		PlaceholderPalette.box(arm_left, &"cloth_cream", Vector3(0.185, 0.07, 0.19), Vector3(0.0, -0.16 - 0.10 * float(wrap_i), 0.0))
	PlaceholderPalette.box(arm_left, &"deep_teal", Vector3(0.19, 0.075, 0.20), Vector3(0.0, -0.46, 0.0))
	CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-58.0, 0.0, 18.0), &"sand", &"cloth_cream", 0.56, 0.16, 0.39, 1.99)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.18, 0.075, 0.19), Vector3(0.58, 1.84, 0.24), Vector3(0.0, 0.0, 14.0))
	# Small round buckler with teal field, gold rim and blue star boss.
	Wave2CharacterFactory._add_round_shield(root, "DuneBuckler", Vector3(-0.60, 1.84, 0.28), Vector3(0.0, -26.0, -8.0), 0.28, &"deep_teal", &"gold", &"gold_bright", &"team_blue_light")
	# Dune lance: tall pale shaft, teal wraps, gold guard, leaf blade and blue pennon.
	var lance := PlaceholderPalette.group(root, "DuneLance", Vector3(0.64, 1.42, 0.32), Vector3(4.0, 0.0, -5.0))
	PlaceholderPalette.cylinder(lance, &"wood_light", 0.026, 0.038, 2.38, Vector3(0.0, 0.60, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(lance, &"iron_dark", 0.035, 0.045, 0.14, Vector3(0.0, -0.56, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.cylinder(lance, &"leather_dark", 0.04, 0.04, 0.30, Vector3(0.0, 0.02, 0.0), Vector3.ZERO, 7)
	for wrap_y: float in [0.36, 0.48, 0.60]:
		PlaceholderPalette.cylinder(lance, &"deep_teal", 0.043, 0.043, 0.075, Vector3(0.0, wrap_y, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(lance, &"gold", 0.055, 0.04, 0.10, Vector3(0.0, 1.74, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.prism(lance, &"steel_light", Vector3(0.15, 0.38, 0.05), Vector3(0.0, 1.96, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.prism(lance, &"steel", Vector3(0.07, 0.20, 0.04), Vector3(side * 0.10, 1.84, 0.0), Vector3(0.0, 0.0, side * -30.0))
	PlaceholderPalette.box(lance, &"team_blue", Vector3(0.36, 0.16, 0.03), Vector3(0.21, 1.54, 0.0))
	PlaceholderPalette.box(lance, &"team_blue_light", Vector3(0.16, 0.06, 0.035), Vector3(0.18, 1.58, 0.0))
	PlaceholderPalette.prism(lance, &"team_blue_dark", Vector3(0.36, 0.14, 0.03), Vector3(0.21, 1.39, 0.0), Vector3(0.0, 0.0, 180.0))
	# Head with layered desert turban, face veil, blue jewel and teal plume.
	CharacterModelFactory._add_head(root, 2.36)
	PlaceholderPalette.box(root, &"sand", Vector3(0.44, 0.28, 0.44), Vector3(0.0, 2.50, -0.04))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.47, 0.10, 0.47), Vector3(0.0, 2.43, -0.02))
	PlaceholderPalette.box(root, &"deep_teal", Vector3(0.46, 0.075, 0.46), Vector3(0.0, 2.53, -0.03), Vector3(0.0, 0.0, 8.0))
	PlaceholderPalette.sphere(root, &"sand", 0.13, 0.22, Vector3(0.0, 2.68, -0.06), Vector3.ZERO, 7, 3)
	PlaceholderPalette.sphere(root, &"team_blue", 0.055, 0.09, Vector3(0.0, 2.48, 0.22), Vector3.ZERO, 6, 3)
	PlaceholderPalette.torus(root, &"gold", 0.045, 0.07, Vector3(0.0, 2.48, 0.22), Vector3(90.0, 0.0, 0.0), 8, 4)
	PlaceholderPalette.box(root, &"deep_teal", Vector3(0.34, 0.16, 0.08), Vector3(0.0, 2.26, 0.185))
	PlaceholderPalette.box(root, &"sand", Vector3(0.38, 0.07, 0.09), Vector3(0.0, 2.34, 0.19))
	PlaceholderPalette.prism(root, &"team_blue_light", Vector3(0.08, 0.34, 0.04), Vector3(0.20, 2.66, -0.10), Vector3(0.0, 0.0, -36.0))
	PlaceholderPalette.prism(root, &"deep_teal", Vector3(0.07, 0.26, 0.04), Vector3(0.25, 2.58, -0.13), Vector3(0.0, 0.0, -52.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.03, 0.03, 0.90), Vector3(-0.28, 2.04, 0.62), Vector3(-22.0, 12.0, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.03, 0.03, 0.90), Vector3(0.26, 2.04, 0.62), Vector3(-22.0, -12.0, 0.0))
	return root


# --- Sandcaller -------------------------------------------------------------

static func _build_sandcaller() -> Node3D:
	var root := CharacterModelFactory._new_root("SandcallerUnitModel")
	# Sand-coloured desert robe over a deep teal under-robe with gold hem.
	PlaceholderPalette.cylinder(root, &"sand_dark", 0.33, 0.52, 1.14, Vector3(0.0, 0.57, -0.04), Vector3.ZERO, 10)
	PlaceholderPalette.cylinder(root, &"sand", 0.31, 0.47, 1.16, Vector3(0.0, 0.58, 0.03), Vector3.ZERO, 10)
	PlaceholderPalette.torus(root, &"deep_teal", 0.45, 0.52, Vector3(0.0, 0.09, 0.0), Vector3.ZERO, 12, 4)
	PlaceholderPalette.torus(root, &"gold", 0.38, 0.44, Vector3(0.0, 0.24, 0.01), Vector3.ZERO, 12, 4)
	for fold_x: float in [-0.26, 0.26]:
		PlaceholderPalette.box(root, &"sand", Vector3(0.07, 0.94, 0.06), Vector3(fold_x, 0.54, 0.38), Vector3(-9.0, 0.0, fold_x * -18.0))
	for fold_x: float in [-0.14, 0.14]:
		PlaceholderPalette.box(root, &"sand_dark", Vector3(0.04, 0.86, 0.055), Vector3(fold_x, 0.55, 0.42), Vector3(-9.0, 0.0, fold_x * -18.0))
	# Deep-teal front stole flanked by a narrow blue sun-priest sash.
	PlaceholderPalette.box(root, &"deep_teal", Vector3(0.22, 0.98, 0.05), Vector3(-0.07, 0.64, 0.44), Vector3(-7.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.11, 0.92, 0.045), Vector3(0.14, 0.65, 0.425), Vector3(-7.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.24, 0.07, 0.055), Vector3(-0.07, 0.19, 0.495))
	PlaceholderPalette.box(root, &"gold", Vector3(0.13, 0.06, 0.05), Vector3(0.14, 0.22, 0.475))
	for sun_y: float in [0.86, 0.60, 0.38]:
		PlaceholderPalette.sphere(root, &"sun_orange", 0.05, 0.08, Vector3(-0.07, sun_y, 0.475), Vector3.ZERO, 6, 2)
	for star_y: float in [0.82, 0.56, 0.34]:
		PlaceholderPalette.box(root, &"gold_bright", Vector3(0.07, 0.07, 0.04), Vector3(0.14, star_y, 0.46), Vector3(0.0, 0.0, 45.0))
	# Orange waist sash with gold sun buckle and hanging cord.
	PlaceholderPalette.cylinder(root, &"deep_teal", 0.34, 0.37, 0.16, Vector3(0.0, 1.10, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.cylinder(root, &"sun_orange", 0.365, 0.37, 0.075, Vector3(0.0, 1.10, 0.0), Vector3.ZERO, 10)
	_add_sun_disc(root, Vector3(0.0, 1.10, 0.37), 0.105, 0)
	PlaceholderPalette.box(root, &"gold", Vector3(0.045, 0.34, 0.045), Vector3(-0.30, 0.92, 0.24), Vector3(-8.0, 0.0, 10.0))
	PlaceholderPalette.sphere(root, &"sun_orange", 0.045, 0.075, Vector3(-0.32, 0.74, 0.27), Vector3.ZERO, 6, 2)
	# Sand torso with teal-and-gold mantle and bright sun clasps.
	PlaceholderPalette.box(root, &"sand", Vector3(0.62, 0.58, 0.40), Vector3(0.0, 1.44, 0.0))
	PlaceholderPalette.box(root, &"deep_teal", Vector3(0.42, 0.42, 0.06), Vector3(0.0, 1.46, 0.21))
	PlaceholderPalette.box(root, &"gold", Vector3(0.44, 0.065, 0.065), Vector3(0.0, 1.66, 0.215))
	PlaceholderPalette.box(root, &"gold", Vector3(0.44, 0.065, 0.065), Vector3(0.0, 1.26, 0.215))
	_add_sun_disc(root, Vector3(0.0, 1.46, 0.25), 0.115, 4)
	PlaceholderPalette.box(root, &"sand_dark", Vector3(0.88, 0.20, 0.50), Vector3(0.0, 1.71, -0.01))
	PlaceholderPalette.box(root, &"deep_teal", Vector3(0.90, 0.075, 0.52), Vector3(0.0, 1.62, -0.01))
	PlaceholderPalette.box(root, &"sun_orange", Vector3(0.92, 0.045, 0.54), Vector3(0.0, 1.80, -0.01))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(root, &"gold_bright", 0.055, 0.09, Vector3(side * 0.34, 1.74, 0.22), Vector3.ZERO, 6, 2)
		PlaceholderPalette.prism(root, &"sand", Vector3(0.28, 0.34, 0.42), Vector3(side * 0.48, 1.60, -0.02), Vector3(0.0, 0.0, side * -20.0))
		PlaceholderPalette.box(root, &"deep_teal", Vector3(0.30, 0.065, 0.44), Vector3(side * 0.53, 1.44, -0.02), Vector3(0.0, 0.0, side * -20.0))
	# Bell sleeves: left raised to conjure a sun mote, right grips the sun staff.
	var arm_left := CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-100.0, 0.0, -26.0), &"sand", &"skin", 0.62, 0.23, 0.42, 1.62)
	PlaceholderPalette.cylinder(arm_left, &"sand_dark", 0.17, 0.25, 0.26, Vector3(0.0, -0.52, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.torus(arm_left, &"gold", 0.22, 0.27, Vector3(0.0, -0.63, 0.0), Vector3.ZERO, 8, 4)
	PlaceholderPalette.sphere(arm_left, &"skin", 0.075, 0.14, Vector3(0.0, -0.72, 0.02), Vector3.ZERO, 6, 3)
	var arm_right := CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-56.0, 0.0, 22.0), &"sand", &"skin", 0.62, 0.21, 0.42, 1.62)
	PlaceholderPalette.cylinder(arm_right, &"sand_dark", 0.17, 0.25, 0.26, Vector3(0.0, -0.52, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.torus(arm_right, &"gold", 0.22, 0.27, Vector3(0.0, -0.63, 0.0), Vector3.ZERO, 8, 4)
	PlaceholderPalette.sphere(arm_right, &"skin", 0.075, 0.14, Vector3(0.0, -0.72, 0.02), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(arm_left, &"team_blue", Vector3(0.23, 0.075, 0.24), Vector3(0.0, -0.30, 0.0))
	PlaceholderPalette.box(arm_right, &"deep_teal", Vector3(0.23, 0.075, 0.24), Vector3(0.0, -0.30, 0.0))
	# Head: sun-weathered face, layered turban, orange gem, teal veil and gold circlet.
	CharacterModelFactory._add_head(root, 1.82)
	PlaceholderPalette.box(root, &"sand", Vector3(0.42, 0.28, 0.42), Vector3(0.0, 1.98, -0.05))
	PlaceholderPalette.box(root, &"sand_dark", Vector3(0.46, 0.10, 0.46), Vector3(0.0, 1.91, -0.03), Vector3(0.0, 0.0, -8.0))
	PlaceholderPalette.box(root, &"deep_teal", Vector3(0.45, 0.08, 0.45), Vector3(0.0, 2.02, -0.04), Vector3(0.0, 0.0, 10.0))
	PlaceholderPalette.sphere(root, &"sand", 0.14, 0.24, Vector3(0.0, 2.18, -0.10), Vector3.ZERO, 8, 3)
	PlaceholderPalette.box(root, &"deep_teal", Vector3(0.34, 0.16, 0.08), Vector3(0.0, 1.74, 0.18))
	PlaceholderPalette.box(root, &"sand_dark", Vector3(0.38, 0.06, 0.09), Vector3(0.0, 1.83, 0.185))
	PlaceholderPalette.box(root, &"gold", Vector3(0.38, 0.065, 0.42), Vector3(0.0, 1.93, -0.01))
	PlaceholderPalette.sphere(root, &"sun_orange", 0.065, 0.10, Vector3(0.0, 1.96, 0.21), Vector3.ZERO, 7, 3)
	PlaceholderPalette.torus(root, &"gold_bright", 0.06, 0.09, Vector3(0.0, 1.96, 0.21), Vector3(90.0, 0.0, 0.0), 9, 4)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.055, 0.28, 0.05), Vector3(side * 0.205, 1.68, 0.03))
		PlaceholderPalette.prism(root, &"sand", Vector3(0.10, 0.42, 0.10), Vector3(side * 0.23, 1.72, -0.06), Vector3(0.0, 0.0, side * 14.0))
	# Sun-disc staff: gold-banded shaft crowned with a radiant burning sun.
	var staff := PlaceholderPalette.group(root, "SunStaff", Vector3(0.64, 0.0, 0.30), Vector3(0.0, 0.0, -4.0))
	PlaceholderPalette.cylinder(staff, &"wood_dark", 0.04, 0.06, 2.24, Vector3(0.0, 1.12, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(staff, &"gold", 0.07, 0.09, 0.16, Vector3(0.0, 0.08, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(staff, &"deep_teal", 0.065, 0.065, 0.34, Vector3(0.0, 1.34, 0.0), Vector3.ZERO, 8)
	for collar_y: float in [0.56, 1.04, 1.62, 1.96, 2.22]:
		PlaceholderPalette.torus(staff, &"gold_bright", 0.055, 0.088, Vector3(0.0, collar_y, 0.0), Vector3.ZERO, 8, 4)
	_add_sun_disc(staff, Vector3(0.0, 2.50, 0.0), 0.24, 8)
	PlaceholderPalette.torus(staff, &"gold_bright", 0.08, 0.13, Vector3(0.0, 2.50, 0.0), Vector3(90.0, 0.0, 0.0), 12, 4)
	PlaceholderPalette.prism(staff, &"sun_orange", Vector3(0.13, 0.26, 0.09), Vector3(0.0, 2.88, 0.0))
	# Floating sun motes orbiting the staff and raised hand.
	PlaceholderPalette.sphere(root, &"sun_orange", 0.10, 0.18, Vector3(-0.74, 1.90, 0.52), Vector3.ZERO, 8, 3)
	PlaceholderPalette.torus(root, &"gold_bright", 0.11, 0.14, Vector3(-0.74, 1.90, 0.52), Vector3(90.0, 0.0, 0.0), 10, 4)
	for mote: Vector3 in [Vector3(-0.56, 2.52, 0.30), Vector3(0.42, 2.76, 0.28), Vector3(-0.96, 1.84, 0.16), Vector3(0.92, 2.36, -0.10)]:
		PlaceholderPalette.sphere(root, &"sun_orange", 0.045, 0.08, mote, Vector3.ZERO, 6, 2)
		PlaceholderPalette.box(root, &"gold_bright", Vector3(0.10, 0.03, 0.03), mote, Vector3(0.0, 0.0, 45.0))
	return root

