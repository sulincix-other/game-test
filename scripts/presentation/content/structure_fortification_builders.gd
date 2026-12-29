class_name StructureFortificationBuilders
extends RefCounted
## Legacy fortification fallback models: wooden, stone and reinforced wall
## segments plus guard and ballista towers. Primitive-only, grounded at y = 0,
## front facing +Z.

const PropKit := preload("res://scripts/presentation/content/structure_prop_kit.gd")

const STONE_WALL_BLOCKS: Array[Vector4] = [Vector4(-0.52, 0.36, 0.42, 0.22), Vector4(0.50, 0.36, 0.38, 0.22), Vector4(-0.58, 0.94, 0.30, 0.18), Vector4(0.58, 0.94, 0.30, 0.18)]
const STONE_WALL_MOSS: Array[Vector3] = [Vector3(0.84, 0.34, 0.70), Vector3(-0.86, 0.30, -0.62), Vector3(0.70, 1.46, -0.80)]
const REINFORCED_WALL_MOSS: Array[Vector3] = [Vector3(-0.88, 0.38, 0.70), Vector3(0.86, 1.44, -0.72), Vector3(0.60, 0.14, 0.82)]
const GUARD_DOOR_HINGE_YS: Array[float] = [1.50, 0.86]


## Low palisade wall segment: two staggered rows of sharpened stakes with crossbeams and a team plaque.
static func build_wooden_wall() -> Node3D:
	var root := PropKit.new_root("WoodenWallBuildingModel")
	for side: float in PropKit.SIDES:
		PlaceholderPalette.box(root, &"wood", Vector3(0.16, 0.14, 1.86), Vector3(side * 0.80, 0.07, 0.0))
	_add_palisade_row(root, 6, -0.75, -0.22, 1.36, 1.26, &"bark", &"wood")
	_add_palisade_row(root, 5, -0.60, 0.22, 1.18, 1.28, &"wood", &"bark")
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.92, 0.15, 0.10), Vector3(0.0, 0.52, 0.39))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.86, 0.12, 0.09), Vector3(0.0, 1.02, 0.37))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.90, 0.15, 0.10), Vector3(0.0, 0.60, -0.39))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.07, 0.19, 0.06), Vector3(0.0, 0.52, 0.44))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.07, 0.19, 0.06), Vector3(0.0, 1.02, 0.42))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.46, 0.36, 0.06), Vector3(0.0, 0.74, 0.45))
	PlaceholderPalette.box(root, &"gold", Vector3(0.50, 0.07, 0.07), Vector3(0.0, 0.94, 0.45))
	PlaceholderPalette.box(root, &"gold", Vector3(0.14, 0.14, 0.075), Vector3(0.0, 0.74, 0.46), Vector3(0.0, 0.0, 45.0))
	# Beauty pass: rope lashings, bark knots, sharpened tip bands, hide strips and a round shield.
	for rope_y: float in [0.44, 0.68, 0.94]:
		PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.20, 0.05, 0.40), Vector3(-0.60, rope_y, 0.0))
		PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.20, 0.05, 0.40), Vector3(0.60, rope_y, 0.0))
		PlaceholderPalette.box(root, &"leather_dark", Vector3(0.10, 0.07, 0.42), Vector3(-0.30, rope_y + 0.05, 0.0), Vector3(0.0, 0.0, 18.0))
		PlaceholderPalette.box(root, &"leather_dark", Vector3(0.10, 0.07, 0.42), Vector3(0.30, rope_y - 0.04, 0.0), Vector3(0.0, 0.0, -18.0))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.58, 0.09, 0.06), Vector3(-0.46, 1.14, 0.50), Vector3(0.0, 0.0, 26.0))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.58, 0.09, 0.06), Vector3(0.48, 1.10, 0.50), Vector3(0.0, 0.0, -28.0))
	PlaceholderPalette.cylinder(root, &"team_blue", 0.26, 0.26, 0.07, Vector3(-0.52, 0.80, 0.50), Vector3(90.0, 0.0, 0.0), 9)
	PlaceholderPalette.torus(root, &"gold", 0.20, 0.29, Vector3(-0.52, 0.80, 0.54), Vector3(90.0, 0.0, 0.0), 9, 4)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.085, 0.15, Vector3(-0.52, 0.80, 0.55), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"leaf_green", 0.10, 0.18, Vector3(0.78, 0.12, 0.56))
	PlaceholderPalette.sphere(root, &"moss", 0.12, 0.20, Vector3(0.60, 0.14, -0.52))
	return root


## Crenellated stone wall segment: dressed block relief, corner quoins and an arrow slit.
static func build_stone_wall() -> Node3D:
	var root := PropKit.new_root("StoneWallBuildingModel")
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.92, 0.32, 1.84), Vector3(0.0, 0.16, 0.0))
	PlaceholderPalette.box(root, &"stone", Vector3(1.74, 1.04, 1.62), Vector3(0.0, 0.82, 0.0))
	for side_x: float in PropKit.SIDES:
		for side_z: float in PropKit.SIDES:
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.34, 1.04, 0.34), Vector3(side_x * 0.74, 0.82, side_z * 0.66))
	for side_x: float in PropKit.SIDES:
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.56, 0.28, 0.07), Vector3(side_x * 0.44, 0.62, 0.82))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.62, 0.28, 0.07), Vector3(-0.40, 1.08, 0.82))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.50, 0.28, 0.07), Vector3(0.50, 1.08, 0.82))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.86, 0.18, 1.74), Vector3(0.0, 1.42, 0.0))
	for merlon_x: float in [-0.62, 0.0, 0.62]:
		for merlon_z: float in [-0.70, 0.70]:
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.46, 0.24, 0.30), Vector3(merlon_x, 1.62, merlon_z))
	for side_x: float in PropKit.SIDES:
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.30, 0.24, 0.46), Vector3(side_x * 0.78, 1.62, 0.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.14, 0.46, 0.08), Vector3(0.0, 0.94, 0.83))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.34, 0.10, 0.10), Vector3(0.0, 1.20, 0.84))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.36, 0.28, 0.06), Vector3(0.0, 0.56, 0.86))
	# Beauty pass: lit arrow slit, loose masonry relief, moss clumps, gold trim and team shield.
	for block: Vector4 in STONE_WALL_BLOCKS:
		PlaceholderPalette.box(root, &"stone" if int(block.x * 10.0) % 2 == 0 else &"stone_dark", Vector3(block.z, block.w, 0.07), Vector3(block.x, block.y, 0.83))
	PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.09, 0.34, 0.085), Vector3(0.0, 0.94, 0.865))
	for merlon_x: float in [-0.62, 0.0, 0.62]:
		PlaceholderPalette.box(root, &"gold", Vector3(0.48, 0.05, 0.06), Vector3(merlon_x, 1.76, 0.86))
		PlaceholderPalette.box(root, &"gold", Vector3(0.48, 0.05, 0.06), Vector3(merlon_x, 1.76, -0.86))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.26, 0.07, 0.30), Vector3(0.0, 1.535, 0.70))
	PlaceholderPalette.cylinder(root, &"team_blue", 0.27, 0.27, 0.07, Vector3(-0.30, 0.60, 0.88), Vector3(90.0, 0.0, 0.0), 9)
	PlaceholderPalette.torus(root, &"gold", 0.21, 0.30, Vector3(-0.30, 0.60, 0.92), Vector3(90.0, 0.0, 0.0), 9, 4)
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.16, 0.16, 0.09), Vector3(-0.30, 0.60, 0.93), Vector3(0.0, 0.0, 45.0))
	for moss_pos: Vector3 in STONE_WALL_MOSS:
		PlaceholderPalette.sphere(root, &"moss", 0.13, 0.18, moss_pos, Vector3.ZERO, 6, 2)
		PlaceholderPalette.sphere(root, &"leaf_green", 0.09, 0.14, moss_pos + Vector3(0.10, 0.04, 0.04), Vector3.ZERO, 5, 2)
	return root


## Heavy upgraded wall: stone core, iron bands and corner braces, tall merlons and twin braziers.
static func build_reinforced_wall() -> Node3D:
	var root := PropKit.new_root("ReinforcedWallBuildingModel")
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.94, 0.36, 1.86), Vector3(0.0, 0.18, 0.0))
	PlaceholderPalette.box(root, &"stone", Vector3(1.76, 1.26, 1.58), Vector3(0.0, 0.98, 0.0))
	for side_x: float in PropKit.SIDES:
		for side_z: float in PropKit.SIDES:
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.36, 1.32, 0.36), Vector3(side_x * 0.78, 1.00, side_z * 0.68))
			PlaceholderPalette.box(root, &"iron_dark", Vector3(0.16, 1.16, 0.16), Vector3(side_x * 0.86, 0.96, side_z * 0.76))
	for band_y: float in [0.62, 1.28]:
		for side_z: float in PropKit.SIDES:
			PlaceholderPalette.box(root, &"iron_dark", Vector3(1.90, 0.15, 0.08), Vector3(0.0, band_y, side_z * 0.81))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.92, 0.20, 1.78), Vector3(0.0, 1.70, 0.0))
	for merlon_x: float in [-0.62, 0.0, 0.62]:
		for merlon_z: float in [-0.72, 0.72]:
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.46, 0.26, 0.30), Vector3(merlon_x, 1.93, merlon_z))
	for side_x: float in PropKit.SIDES:
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.30, 0.26, 0.46), Vector3(side_x * 0.80, 1.93, 0.0))
	for side_x: float in PropKit.SIDES:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.10, 0.10, 0.22), Vector3(side_x * 0.74, 1.22, 0.86))
		PlaceholderPalette.cylinder(root, &"iron_dark", 0.16, 0.11, 0.18, Vector3(side_x * 0.74, 1.34, 0.94), Vector3.ZERO, 6)
		PlaceholderPalette.prism(root, &"flame_orange", Vector3(0.20, 0.30, 0.20), Vector3(side_x * 0.74, 1.57, 0.94))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.26, 0.38, 0.06), Vector3(side_x * 0.38, 0.95, 0.84))
	# Beauty pass: ember bed, brazier glow, rivets, lit arrow slit, gold shields and moss.
	for side: float in PropKit.SIDES:
		PlaceholderPalette.cylinder(root, &"ember_red", 0.11, 0.11, 0.05, Vector3(side * 0.74, 1.44, 0.94), Vector3.ZERO, 6)
	for side: float in PropKit.SIDES:
		PlaceholderPalette.prism(root, &"flame_yellow", Vector3(0.10, 0.22, 0.10), Vector3(side * 0.74, 1.60, 0.94))
	for band_y: float in [0.62, 1.28]:
		for rivet_x: float in [-0.60, 0.0, 0.60]:
			PlaceholderPalette.sphere(root, &"steel_light", 0.055, 0.12, Vector3(rivet_x, band_y, 0.86), Vector3.ZERO, 5, 2)
	PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.11, 0.36, 0.085), Vector3(0.0, 0.94, 0.875))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.17, 0.07, 0.07), Vector3(0.0, 1.15, 0.89))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.17, 0.07, 0.07), Vector3(0.0, 0.73, 0.89))
	PlaceholderPalette.box(root, &"gold", Vector3(0.34, 0.07, 0.075), Vector3(0.0, 1.24, 0.90))
	for merlon_x: float in [-0.62, 0.0, 0.62]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.48, 0.05, 0.34), Vector3(merlon_x, 1.85, 0.72))
		PlaceholderPalette.prism(root, &"steel_light", Vector3(0.07, 0.14, 0.07), Vector3(merlon_x, 2.11, 0.72))
	PlaceholderPalette.cylinder(root, &"team_blue", 0.25, 0.25, 0.06, Vector3(0.0, 0.80, 0.86), Vector3(90.0, 0.0, 0.0), 9)
	PlaceholderPalette.torus(root, &"gold", 0.19, 0.28, Vector3(0.0, 0.80, 0.90), Vector3(90.0, 0.0, 0.0), 9, 4)
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.28, 0.09, 0.08), Vector3(0.0, 0.80, 0.91))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.09, 0.28, 0.08), Vector3(0.0, 0.80, 0.91))
	for moss_pos: Vector3 in REINFORCED_WALL_MOSS:
		PlaceholderPalette.sphere(root, &"moss", 0.12, 0.18, moss_pos, Vector3.ZERO, 6, 2)
	return root


## Octagonal stone guard tower: corbelled battlement deck, arrow slits, timber door and small blue banner.
static func build_guard_tower() -> Node3D:
	var root := PropKit.new_root("GuardTowerBuildingModel")
	PlaceholderPalette.cylinder(root, &"stone_dark", 1.72, 1.86, 0.50, Vector3(0.0, 0.25, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.10, 0.16, 0.62), Vector3(0.0, 0.08, 1.96))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.86, 0.16, 0.46), Vector3(0.0, 0.24, 1.84))
	PlaceholderPalette.cylinder(root, &"stone", 1.28, 1.56, 3.30, Vector3(0.0, 2.15, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"stone_light", 1.40, 1.44, 0.24, Vector3(0.0, 1.50, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"stone_light", 1.32, 1.36, 0.24, Vector3(0.0, 3.00, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"stone_dark", 1.74, 1.42, 0.32, Vector3(0.0, 3.92, 0.0), Vector3.ZERO, 8)
	for index: int in range(8):
		var angle: float = TAU * float(index) / 8.0
		var merlon_pos := Vector3(sin(angle) * 1.50, 4.34, cos(angle) * 1.50)
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.56, 0.50, 0.26), merlon_pos, Vector3(0.0, rad_to_deg(angle), 0.0))
	for slit_yaw: float in [0.0, 55.0, -55.0, 180.0]:
		var yaw_rad: float = deg_to_rad(slit_yaw)
		var slit_pos := Vector3(sin(yaw_rad) * 1.38, 2.42, cos(yaw_rad) * 1.38)
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.18, 0.64, 0.08), slit_pos, Vector3(0.0, slit_yaw, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.86, 1.34, 0.14), Vector3(0.0, 1.17, 1.47))
	PlaceholderPalette.prism(root, &"wood_dark", Vector3(0.86, 0.34, 0.14), Vector3(0.0, 1.98, 1.47))
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.16, 0.18, 0.22), Vector3(0.0, 2.24, 1.46))
	PlaceholderPalette.box(root, &"gold", Vector3(0.14, 0.14, 0.10), Vector3(0.44, 1.24, 1.55))
	PropKit.add_banner(root, Vector3(1.16, 4.08, 1.02), 0.94, Vector2(0.56, 0.36), 0.0)
	# Beauty pass: torch-lit doorway, glowing slit windows, gold lens band, shields, ivy and masonry relief.
	PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.20, 0.52, 0.075), Vector3(0.0, 2.42, 1.42))
	for side: float in PropKit.SIDES:
		PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.075, 0.52, 0.20), Vector3(side * 1.34, 2.42, 0.0))
	for side: float in PropKit.SIDES:
		# Plank grooves and iron hinge straps on the timber door.
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.07, 1.30, 0.06), Vector3(side * 0.22, 1.17, 1.55))
		for hinge_y: float in GUARD_DOOR_HINGE_YS:
			PlaceholderPalette.box(root, &"iron_dark", Vector3(0.36, 0.09, 0.06), Vector3(side * 0.18, hinge_y, 1.56))
		# Wall torches flanking the door with glow layering.
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.08, 0.30, 0.22), Vector3(side * 0.62, 1.76, 1.44))
		PlaceholderPalette.cylinder(root, &"wood_dark", 0.06, 0.075, 0.36, Vector3(side * 0.62, 1.90, 1.56), Vector3.ZERO, 6)
		PlaceholderPalette.prism(root, &"flame_orange", Vector3(0.18, 0.34, 0.18), Vector3(side * 0.62, 2.16, 1.56))
		PlaceholderPalette.prism(root, &"flame_yellow", Vector3(0.10, 0.24, 0.10), Vector3(side * 0.61, 2.20, 1.57), Vector3(0.0, 18.0, 0.0))
		# Round team shields hung on the tower flanks with gold bosses.
		PlaceholderPalette.cylinder(root, &"team_blue", 0.30, 0.30, 0.08, Vector3(side * 1.36, 1.18, 0.48), Vector3(0.0, 0.0, 90.0), 9)
		PlaceholderPalette.torus(root, &"gold", 0.23, 0.33, Vector3(side * 1.40, 1.18, 0.48), Vector3(0.0, 0.0, 90.0), 9, 4)
		PlaceholderPalette.sphere(root, &"gold_bright", 0.09, 0.16, Vector3(side * 1.42, 1.18, 0.48), Vector3.ZERO, 6, 3)
		# Stone relief blocks and ivy climbing the base.
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.45, 0.30, 0.08), Vector3(side * 0.48, 1.34, 1.46), Vector3(0.0, side * 12.0, 0.0))
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.40, 0.26, 0.08), Vector3(side * 0.55, 0.66, 1.54), Vector3(0.0, side * -16.0, 0.0))
		PlaceholderPalette.sphere(root, &"leaf_dark", 0.22, 0.36, Vector3(side * 1.30, 0.62, 0.86))
		PlaceholderPalette.sphere(root, &"leaf_green", 0.17, 0.28, Vector3(side * 1.42, 0.96, 0.94))
		PlaceholderPalette.sphere(root, &"moss", 0.16, 0.24, Vector3(side * 1.18, 0.40, 1.24))
		PlaceholderPalette.sphere(root, &"forest_light", 0.12, 0.20, Vector3(side * 1.38, 0.52, 0.72))
	PlaceholderPalette.cylinder(root, &"gold", 1.33, 1.33, 0.07, Vector3(0.0, 3.74, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.sphere(root, &"gold", 0.10, 0.20, Vector3(0.0, 1.18, 1.58), Vector3.ZERO, 6, 3)
	for merlon_i: int in range(4):
		var cap_angle: float = TAU * (float(merlon_i) + 0.5) / 8.0
		PlaceholderPalette.sphere(root, &"stone_dark", 0.10, 0.20, Vector3(sin(cap_angle) * 1.50, 4.62, cos(cap_angle) * 1.50), Vector3.ZERO, 5, 2)
	return root


## Tall square siege tower: stone shaft, timber fighting deck with rails and a mounted ballista.
static func build_ballista_tower() -> Node3D:
	var root := PropKit.new_root("BallistaTowerBuildingModel")
	PlaceholderPalette.box(root, &"stone_dark", Vector3(3.40, 0.50, 3.40), Vector3(0.0, 0.25, 0.0))
	PlaceholderPalette.box(root, &"stone", Vector3(2.52, 3.65, 2.52), Vector3(0.0, 2.325, 0.0))
	for band_y: float in [1.50, 3.10]:
		PlaceholderPalette.box(root, &"stone_light", Vector3(2.70, 0.24, 2.70), Vector3(0.0, band_y, 0.0))
	for corner_x: float in PropKit.SIDES:
		for corner_z: float in PropKit.SIDES:
			PlaceholderPalette.box(root, &"stone_dark", Vector3(0.42, 3.65, 0.42), Vector3(corner_x * 1.10, 2.325, corner_z * 1.10))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.92, 1.42, 0.12), Vector3(0.0, 1.21, 1.30))
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.22, 0.18, 0.20), Vector3(0.0, 2.02, 1.30))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(3.36, 0.24, 3.36), Vector3(0.0, 4.27, 0.0))
	for corner_x: float in PropKit.SIDES:
		for corner_z: float in PropKit.SIDES:
			PlaceholderPalette.box(root, &"wood", Vector3(0.16, 0.72, 0.16), Vector3(corner_x * 1.52, 4.75, corner_z * 1.52))
	PlaceholderPalette.box(root, &"wood_light", Vector3(3.18, 0.10, 0.10), Vector3(0.0, 5.05, -1.52))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.10, 0.10, 3.18), Vector3(-1.52, 5.05, 0.0))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.10, 0.10, 3.18), Vector3(1.52, 5.05, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(1.10, 0.56, 0.06), Vector3(0.0, 4.02, 1.70))
	# Mounted ballista on the deck, aimed forward (+Z).
	var engine := PlaceholderPalette.group(root, "MountedBallista", Vector3(0.0, 4.39, -0.10))
	PlaceholderPalette.cylinder(engine, &"wood_dark", 0.42, 0.50, 0.14, Vector3(0.0, 0.07, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.box(engine, &"wood", Vector3(0.30, 0.34, 0.34), Vector3(0.0, 0.30, 0.0))
	PlaceholderPalette.box(engine, &"wood_light", Vector3(0.22, 0.18, 1.62), Vector3(0.0, 0.52, 0.28))
	for side: float in PropKit.SIDES:
		PlaceholderPalette.box(engine, &"wood_light", Vector3(0.82, 0.12, 0.13), Vector3(side * 0.36, 0.58, 0.58), Vector3(0.0, side * 28.0, 0.0))
		PlaceholderPalette.cylinder(engine, &"leather_dark", 0.09, 0.09, 0.34, Vector3(side * 0.12, 0.58, 0.74), Vector3.ZERO, 6)
	PlaceholderPalette.box(engine, &"cloth_cream", Vector3(1.32, 0.035, 0.035), Vector3(0.0, 0.58, 0.28))
	PlaceholderPalette.cylinder(engine, &"wood_light", 0.045, 0.045, 1.65, Vector3(0.0, 0.68, 0.52), Vector3(90.0, 0.0, 0.0), 6)
	PlaceholderPalette.prism(engine, &"steel_light", Vector3(0.18, 0.36, 0.10), Vector3(0.0, 0.68, 1.47), Vector3(90.0, 0.0, 0.0))
	PlaceholderPalette.box(engine, &"team_blue", Vector3(0.22, 0.02, 0.28), Vector3(0.0, 0.68, -0.14))
	PlaceholderPalette.box(engine, &"team_blue", Vector3(0.02, 0.22, 0.28), Vector3(0.0, 0.68, -0.14))
	PropKit.add_banner(root, Vector3(-1.46, 4.39, -1.34), 1.00, Vector2(0.62, 0.40), 0.0)
	# Beauty pass: gold winch gear, iron bolt heads, lit windows, plank door, shields, chains and ivy.
	PlaceholderPalette.torus(engine, &"gold", 0.38, 0.48, Vector3(0.0, 0.55, -0.48), Vector3(90.0, 0.0, 0.0), 10, 4)
	for spoke: int in range(4):
		var spoke_angle: float = TAU * float(spoke) / 4.0
		PlaceholderPalette.box(engine, &"wood_light", Vector3(0.07, 0.36, 0.06), Vector3(cos(spoke_angle) * 0.18, 0.55 + sin(spoke_angle) * 0.18, -0.48), Vector3(0.0, 0.0, rad_to_deg(spoke_angle)))
	PlaceholderPalette.sphere(engine, &"gold_bright", 0.09, 0.16, Vector3(0.0, 0.55, -0.52), Vector3.ZERO, 6, 3)
	for side: float in PropKit.SIDES:
		PlaceholderPalette.box(engine, &"iron_dark", Vector3(0.09, 0.22, 0.12), Vector3(side * 0.36, 0.62, 0.90), Vector3(0.0, side * 28.0, 0.0))
		PlaceholderPalette.box(engine, &"gold", Vector3(0.10, 0.10, 0.10), Vector3(side * 0.30, 0.58, 0.44))
	# Stone shaft relief blocks, arrow loops and gold trim band.
	for block_y: float in [0.86, 3.72]:
		var front_mat: StringName = &"stone_dark" if int(block_y * 10.0) % 3 == 0 else &"stone_light"
		var side_mat: StringName = &"stone_dark" if int(block_y * 10.0) % 3 == 1 else &"stone_light"
		for side: float in PropKit.SIDES:
			PlaceholderPalette.box(root, front_mat, Vector3(0.46, 0.32, 0.08), Vector3(side * 0.56, block_y, 1.29))
			PlaceholderPalette.box(root, side_mat, Vector3(0.08, 0.32, 0.46), Vector3(side * 1.29, block_y, 0.48))
	PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.16, 0.52, 0.075), Vector3(0.0, 2.74, 1.29))
	for side: float in PropKit.SIDES:
		PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.075, 0.52, 0.16), Vector3(side * 1.29, 2.74, 0.0))
	PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.16, 0.52, 0.075), Vector3(0.0, 2.74, -1.29))
	# Plank lines, iron straps and gold handle on the door.
	for plank_x: float in [-0.26, 0.0, 0.26]:
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.06, 1.34, 0.06), Vector3(plank_x, 1.21, 1.38))
	for strap_y: float in [0.72, 1.66]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.84, 0.09, 0.07), Vector3(0.0, strap_y, 1.38))
	PlaceholderPalette.torus(root, &"gold_bright", 0.07, 0.11, Vector3(0.24, 1.20, 1.40), Vector3(90.0, 0.0, 0.0), 8, 4)
	# Team shields on the flanks and a heavy chain loop below the deck.
	for side: float in PropKit.SIDES:
		PlaceholderPalette.cylinder(root, &"team_blue", 0.34, 0.34, 0.08, Vector3(side * 1.34, 3.46, 0.0), Vector3(0.0, 0.0, 90.0), 9)
		PlaceholderPalette.torus(root, &"gold", 0.26, 0.37, Vector3(side * 1.38, 3.46, 0.0), Vector3(0.0, 0.0, 90.0), 9, 4)
		PlaceholderPalette.sphere(root, &"gold_bright", 0.10, 0.18, Vector3(side * 1.40, 3.46, 0.0), Vector3.ZERO, 6, 3)
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.12, 0.60, 0.12), Vector3(side * 1.62, 4.02, 1.52), Vector3(30.0, side * -24.0, 0.0))
		PlaceholderPalette.sphere(root, &"leaf_dark", 0.22, 0.36, Vector3(side * 1.22, 0.62, 1.02))
		PlaceholderPalette.sphere(root, &"leaf_green", 0.16, 0.28, Vector3(side * 1.38, 0.90, 1.16))
	# Spare bolt bundles leaning on the base and a low stone ammo pile.
	for bolt_i: int in range(3):
		var bolt_i_f: float = float(bolt_i)
		PlaceholderPalette.cylinder(root, &"wood_light", 0.04, 0.045, 1.14, Vector3(-0.74 + 0.14 * bolt_i_f, 0.57, 1.56), Vector3(-12.0, 0.0, 4.0), 5)
		PlaceholderPalette.prism(root, &"steel_light", Vector3(0.13, 0.26, 0.07), Vector3(-0.80 + 0.14 * bolt_i_f, 1.22, 1.68), Vector3(-12.0, 0.0, 4.0))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.13, 0.13, 0.05), Vector3(-0.68 + 0.14 * bolt_i_f, 0.16, 1.68), Vector3(-12.0, 0.0, 4.0))
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.20, 0.20, 0.26, Vector3(0.72, 0.13, 1.56), Vector3.ZERO, 7)
	PlaceholderPalette.sphere(root, &"rock", 0.16, 0.26, Vector3(1.10, 0.12, 1.50))
	PlaceholderPalette.sphere(root, &"rock_light", 0.14, 0.24, Vector3(0.96, 0.24, 1.62))
	# Pennants on the front deck rail corners.
	for corner_x: float in PropKit.SIDES:
		PlaceholderPalette.cylinder(root, &"wood_dark", 0.04, 0.05, 0.46, Vector3(corner_x * 1.52, 5.22, 1.52), Vector3.ZERO, 5)
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.36, 0.22, 0.04), Vector3(corner_x * 1.72, 5.34, 1.52))
		PlaceholderPalette.sphere(root, &"gold_bright", 0.06, 0.11, Vector3(corner_x * 1.52, 5.47, 1.52), Vector3.ZERO, 5, 2)
	# Deck plank seams and gold corner caps across the fighting platform.
	for plank_z: float in [-0.90, 0.90]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(3.30, 0.05, 0.07), Vector3(0.0, 4.405, plank_z))
	PlaceholderPalette.cylinder(root, &"window_glow", 0.11, 0.13, 0.24, Vector3(1.16, 4.62, -1.16), Vector3.ZERO, 6)
	PlaceholderPalette.cylinder(root, &"iron_dark", 0.15, 0.15, 0.06, Vector3(1.16, 4.76, -1.16), Vector3.ZERO, 6)
	PlaceholderPalette.prism(root, &"flame_orange", Vector3(0.20, 0.30, 0.20), Vector3(1.16, 4.92, -1.16))
	return root


static func _add_palisade_row(root: Node3D, count: int, start_x: float, z: float, even_height: float, odd_height: float, even_mat: StringName, odd_mat: StringName) -> void:
	for index: int in range(count):
		var stake_x: float = start_x + 0.30 * float(index)
		var stake_h: float = even_height if index % 2 == 0 else odd_height
		var stake_mat: StringName = even_mat if index % 2 == 0 else odd_mat
		PlaceholderPalette.cylinder(root, stake_mat, 0.145, 0.155, stake_h, Vector3(stake_x, stake_h * 0.5, z), Vector3.ZERO, 6)
		PlaceholderPalette.cylinder(root, &"log_end", 0.02, 0.15, 0.26, Vector3(stake_x, stake_h + 0.12, z), Vector3.ZERO, 6)
