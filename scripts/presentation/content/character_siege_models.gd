class_name CharacterSiegeModels
extends RefCounted
## Siege engine unit models: Catapult and Ballista.
## Primitive-only Node3D / MeshInstance3D trees with cached PlaceholderPalette
## materials, grounded at y = 0 and front facing +Z.

const CharacterBase = preload("res://scripts/presentation/content/character_model_base.gd")


static func build_catapult() -> Node3D:
	var root := CharacterBase.new_root("CatapultUnitModel")
	# Wooden chassis with team-colored side panels.
	for side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.16, 0.16, 2.4), Vector3(side * 0.62, 0.42, 0.0))
		PlaceholderPalette.box(root, &"wood", Vector3(0.18, 1.5, 0.18), Vector3(side * 0.55, 1.20, 0.25))
		PlaceholderPalette.box(root, &"wood", Vector3(0.12, 0.12, 1.3), Vector3(side * 0.55, 1.0, 0.62), Vector3(48.0, 0.0, 0.0))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.07, 0.24, 0.72), Vector3(side * 0.72, 0.42, 0.10))
		for end_z: float in [-0.78, 0.78]:
			PlaceholderPalette.cylinder(root, &"wood_dark", 0.44, 0.44, 0.16, Vector3(side * 0.80, 0.44, end_z), Vector3(0.0, 0.0, 90.0), 8)
			PlaceholderPalette.cylinder(root, &"log_end", 0.15, 0.15, 0.20, Vector3(side * 0.80, 0.44, end_z), Vector3(0.0, 0.0, 90.0), 6)
	for beam_z: float in [-0.95, 0.0, 0.95]:
		PlaceholderPalette.box(root, &"wood", Vector3(1.5, 0.14, 0.16), Vector3(0.0, 0.42, beam_z))
	PlaceholderPalette.box(root, &"wood", Vector3(1.3, 0.16, 0.16), Vector3(0.0, 1.95, 0.25))
	PlaceholderPalette.box(root, &"gold", Vector3(0.34, 0.12, 0.06), Vector3(0.0, 0.42, 1.04))
	# Cocked throwing arm with cup and stone.
	var arm := PlaceholderPalette.group(root, "ThrowingArm", Vector3(0.0, 1.82, 0.25), Vector3(-42.0, 0.0, 0.0))
	PlaceholderPalette.box(arm, &"wood_light", Vector3(0.18, 1.9, 0.18), Vector3(0.0, 0.45, 0.0))
	PlaceholderPalette.box(arm, &"wood_dark", Vector3(0.46, 0.22, 0.46), Vector3(0.0, 1.38, 0.0))
	PlaceholderPalette.sphere(arm, &"rock", 0.17, 0.34, Vector3(0.0, 1.56, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.04, 3.0, 0.04), Vector3(0.0, 1.65, 0.08), Vector3(-35.3, 0.0, 0.0))
	# Beauty pass: iron frame bands, wheel rims, windlass cranks, ammo pile and banner.
	for side: float in CharacterBase.MIRROR_SIDES:
		for end_z: float in [-0.78, 0.78]:
			PlaceholderPalette.torus(root, &"iron_dark", 0.39, 0.47, Vector3(side * 0.80, 0.44, end_z), Vector3(0.0, 0.0, 90.0), 10, 4)
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.24, 0.12, 0.24), Vector3(side * 0.55, 1.82, 0.25))
		PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.08, 0.86, 0.52), Vector3(side * 0.73, 1.25, 0.20))
		PlaceholderPalette.box(root, &"gold", Vector3(0.09, 0.08, 0.56), Vector3(side * 0.73, 1.66, 0.20))
		PlaceholderPalette.box(root, &"gold_bright", Vector3(0.10, 0.22, 0.22), Vector3(side * 0.73, 1.25, 0.20), Vector3(0.0, 0.0, 45.0))
		PlaceholderPalette.box(root, &"wood", Vector3(0.14, 1.36, 0.14), Vector3(side * 0.54, 1.12, -0.62), Vector3(-34.0, 0.0, 0.0))
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.10, 0.10, 1.34, Vector3(0.0, 0.72, -0.90), Vector3(0.0, 0.0, 90.0), 6)
	PlaceholderPalette.cylinder(root, &"iron_dark", 0.13, 0.13, 0.10, Vector3(-0.68, 0.72, -0.90), Vector3(0.0, 0.0, 90.0), 6)
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.08, 0.40, 0.08), Vector3(-0.74, 0.52, -0.90), Vector3(0.0, 0.0, 22.0))
	# Stacked stone ammunition beside the frame.
	PlaceholderPalette.sphere(root, &"rock", 0.22, 0.42, Vector3(-1.12, 0.21, 0.72), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"rock_light", 0.20, 0.38, Vector3(-1.42, 0.19, 0.42), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"rock_dark", 0.19, 0.36, Vector3(-0.86, 0.18, 0.48), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"rock", 0.19, 0.36, Vector3(-1.14, 0.56, 0.60), Vector3.ZERO, 6, 3)
	PlaceholderPalette.torus(root, &"cloth_cream", 0.17, 0.23, Vector3(0.66, 0.80, -0.32), Vector3(90.0, 0.0, 0.0), 8, 4)
	# Blue pennant on a tall rear pole.
	var flag := PlaceholderPalette.group(root, "CatapultBanner", Vector3(0.60, 0.50, -1.05))
	PlaceholderPalette.cylinder(flag, &"wood_dark", 0.035, 0.045, 1.80, Vector3(0.0, 0.90, 0.0), Vector3.ZERO, 5)
	PlaceholderPalette.sphere(flag, &"gold_bright", 0.07, 0.14, Vector3(0.0, 1.86, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(flag, &"team_blue", Vector3(0.46, 0.34, 0.04), Vector3(0.24, 1.54, 0.0))
	PlaceholderPalette.box(flag, &"gold", Vector3(0.48, 0.055, 0.05), Vector3(0.24, 1.72, 0.0))
	PlaceholderPalette.prism(flag, &"team_blue_light", Vector3(0.46, 0.16, 0.04), Vector3(0.24, 1.29, 0.0), Vector3(0.0, 0.0, 180.0))
	return root

## Wooden ballista siege engine: wheeled chassis, tall frame, swept bow arms and a big loaded bolt.
static func build_ballista() -> Node3D:
	var root := CharacterBase.new_root("BallistaUnitModel")
	# Chassis: side rails, three cross beams, bolt stock and team-blue side panels.
	for side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.18, 0.20, 2.20), Vector3(side * 0.52, 0.66, 0.0))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.06, 0.24, 0.66), Vector3(side * 0.63, 0.66, 0.10))
		for end_z: float in [-0.72, 0.72]:
			PlaceholderPalette.cylinder(root, &"wood_dark", 0.44, 0.44, 0.16, Vector3(side * 0.76, 0.44, end_z), Vector3(0.0, 0.0, 90.0), 8)
			PlaceholderPalette.cylinder(root, &"log_end", 0.15, 0.15, 0.20, Vector3(side * 0.76, 0.44, end_z), Vector3(0.0, 0.0, 90.0), 6)
	for beam_z: float in [-0.95, 0.0, 0.95]:
		PlaceholderPalette.box(root, &"wood", Vector3(1.24, 0.16, 0.18), Vector3(0.0, 0.66, beam_z))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.26, 0.18, 2.00), Vector3(0.0, 0.96, 0.12))
	# Tall front frame, shorter rear uprights and sloped side rails.
	for side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.box(root, &"wood", Vector3(0.20, 1.10, 0.20), Vector3(side * 0.46, 1.17, 0.70))
		PlaceholderPalette.box(root, &"wood", Vector3(0.16, 0.72, 0.16), Vector3(side * 0.46, 0.99, -0.30))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.14, 0.14, 1.08), Vector3(side * 0.46, 1.53, 0.20), Vector3(-20.8, 0.0, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.20, 0.16, 0.20), Vector3(0.0, 1.78, 0.70))
	# Swept bow arms, torsion bundles and the bowstring.
	for side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.box(root, &"wood_light", Vector3(1.10, 0.14, 0.15), Vector3(side * 0.56, 1.40, 0.64), Vector3(0.0, side * 33.0, 0.0))
		PlaceholderPalette.cylinder(root, &"leather_dark", 0.11, 0.11, 0.42, Vector3(side * 0.16, 1.40, 0.92), Vector3.ZERO, 6)
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(1.86, 0.035, 0.035), Vector3(0.0, 1.40, 0.34))
	# Loaded giant bolt: shaft, broad steel head and blue fletching.
	var bolt := PlaceholderPalette.group(root, "BigBolt", Vector3(0.0, 1.12, 0.14))
	PlaceholderPalette.cylinder(bolt, &"wood_light", 0.05, 0.05, 2.20, Vector3(0.0, 0.0, 0.52), Vector3(90.0, 0.0, 0.0), 6)
	PlaceholderPalette.prism(bolt, &"steel_light", Vector3(0.24, 0.46, 0.14), Vector3(0.0, 0.0, 1.85), Vector3(90.0, 0.0, 0.0))
	PlaceholderPalette.box(bolt, &"team_blue", Vector3(0.28, 0.02, 0.34), Vector3(0.0, 0.0, -0.45))
	PlaceholderPalette.box(bolt, &"team_blue", Vector3(0.02, 0.28, 0.34), Vector3(0.0, 0.0, -0.45))
	# Rear windlass drum.
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.08, 0.08, 0.80, Vector3(0.0, 0.98, -0.98), Vector3(0.0, 0.0, 90.0), 6)
	# Beauty pass: iron wheel rims, reinforced frame bands, windlass cranks, spare bolts and banner.
	for side: float in CharacterBase.MIRROR_SIDES:
		for end_z: float in [-0.72, 0.72]:
			PlaceholderPalette.torus(root, &"iron_dark", 0.39, 0.47, Vector3(side * 0.80, 0.44, end_z), Vector3(0.0, 0.0, 90.0), 10, 4)
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.24, 0.10, 0.24), Vector3(side * 0.46, 1.52, 0.70))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.22, 0.10, 0.22), Vector3(side * 0.46, 1.06, 0.70))
		PlaceholderPalette.box(root, &"gold", Vector3(0.08, 0.20, 0.08), Vector3(side * 0.30, 0.96, -0.98))
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.06, 0.30, 0.06), Vector3(side * 0.30, 1.08, -0.98))
	PlaceholderPalette.box(root, &"gold", Vector3(0.30, 0.07, 0.08), Vector3(0.0, 0.96, 1.02))
	PlaceholderPalette.torus(root, &"cloth_cream", 0.16, 0.22, Vector3(0.58, 0.90, -0.35), Vector3(90.0, 0.0, 0.0), 8, 4)
	PlaceholderPalette.torus(root, &"cloth_cream", 0.12, 0.17, Vector3(0.58, 0.90, -0.35), Vector3(90.0, 0.0, 0.0), 8, 4)
	# Spare bolt rack along the left rail.
	for bolt_i: int in range(3):
		var rack_z: float = -0.55 + 0.28 * float(bolt_i)
		PlaceholderPalette.cylinder(root, &"wood_light", 0.028, 0.028, 1.0, Vector3(-0.66, 0.86, rack_z), Vector3(90.0, 0.0, 0.0), 5)
		PlaceholderPalette.prism(root, &"steel_light", Vector3(0.09, 0.18, 0.05), Vector3(-0.66, 0.86, rack_z + 0.58), Vector3(90.0, 0.0, 0.0))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.10, 0.10, 0.04), Vector3(-0.66, 0.86, rack_z - 0.42))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 0.16, 0.96), Vector3(-0.66, 0.80, -0.27))
	# Tall team banner on the rear-right corner.
	var flag := PlaceholderPalette.group(root, "SiegeBanner", Vector3(0.60, 0.78, -0.96))
	PlaceholderPalette.cylinder(flag, &"wood_dark", 0.035, 0.045, 1.85, Vector3(0.0, 0.92, 0.0), Vector3.ZERO, 5)
	PlaceholderPalette.sphere(flag, &"gold_bright", 0.07, 0.14, Vector3(0.0, 1.90, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(flag, &"team_blue", Vector3(0.46, 0.34, 0.04), Vector3(0.24, 1.56, 0.0))
	PlaceholderPalette.box(flag, &"gold", Vector3(0.48, 0.055, 0.05), Vector3(0.24, 1.74, 0.0))
	PlaceholderPalette.prism(flag, &"team_blue_light", Vector3(0.46, 0.16, 0.04), Vector3(0.24, 1.31, 0.0), Vector3(0.0, 0.0, 180.0))
	return root
