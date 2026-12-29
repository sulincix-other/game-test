class_name StructureSettlementBuilders
extends RefCounted
## Legacy settlement and economy building fallback models: campfire, workshop,
## resource camp, blacksmith and healing shrine. Primitive-only, grounded at
## y = 0 with the readable front facing +Z.

const PropKit := preload("res://scripts/presentation/content/structure_prop_kit.gd")

const CAMPFIRE_LOG_YAWS: Array[float] = [-52.0, 50.0, 0.0, 104.0]
const CAMPFIRE_SPARKS: Array[Vector3] = [Vector3(0.22, 1.28, 0.05), Vector3(-0.18, 1.42, -0.10), Vector3(0.05, 1.58, 0.12), Vector3(-0.06, 1.20, 0.20)]
const CAMPFIRE_BENCHES: Array[Vector3] = [Vector3(-0.25, 0.16, 1.12), Vector3(-1.10, 0.16, -0.55)]
const BLACKSMITH_PUFFS: Array[Vector3] = [Vector3(1.15, 5.08, -1.40), Vector3(1.38, 5.42, -1.52), Vector3(1.08, 5.78, -1.36)]
const BLACKSMITH_COALS: Array[Vector3] = [Vector3(2.30, 0.10, 1.48), Vector3(2.48, 0.09, 1.32), Vector3(2.36, 0.22, 1.40)]
const SHRINE_OFFSETS: Array[float] = [-1.15, 1.15]
const SHRINE_FLOWER_BEDS: Array[Vector3] = [Vector3(-1.72, 0.0, 1.30), Vector3(1.72, 0.0, 1.30), Vector3(-1.78, 0.0, -0.90), Vector3(1.78, 0.0, -0.90)]
## Resource Camp fallback retint: shares the signature olive-canvas/leather/
## copper palette with the primary hall builder so neither path reads pale.
const RESOURCE_CAMP_PALETTE_MAP: Dictionary = {
	&"canvas": &"rc_canvas",
	&"canvas_dark": &"rc_canvas_dark",
	&"cloth_cream": &"rc_linen",
	&"wood": &"rc_wood_light",
	&"wood_dark": &"rc_wood",
	&"wood_light": &"rc_wood_light",
	&"plank_light": &"rc_wood_light",
	&"cloth_brown": &"rc_leather",
	&"leather_dark": &"rc_leather_dark",
	&"gold": &"rc_copper",
}


static func build_campfire() -> Node3D:
	var root := PropKit.new_root("CampfireBuildingModel")
	# Double ring of chunky fire stones with moss flecks on the outer ring.
	for index: int in range(9):
		var angle: float = TAU * float(index) / 9.0
		var stone_pos := Vector3(cos(angle) * 0.64, 0.12, sin(angle) * 0.64)
		PlaceholderPalette.sphere(root, &"rock_light" if index % 3 == 0 else (&"rock" if index % 2 == 0 else &"stone_dark"), 0.19 + 0.025 * float(index % 2), 0.34, stone_pos, Vector3(0.0, rad_to_deg(angle) + 18.0, 0.0), 6, 2)
	for index: int in range(4):
		var inner_angle: float = TAU * (float(index) + 0.5) / 4.0
		PlaceholderPalette.sphere(root, &"stone_dark", 0.15, 0.26, Vector3(cos(inner_angle) * 0.36, 0.09, sin(inner_angle) * 0.36), Vector3(0.0, rad_to_deg(inner_angle), 0.0), 6, 2)
	# Glowing ember bed and ash patch.
	PlaceholderPalette.cylinder(root, &"soot", 0.40, 0.44, 0.07, Vector3(0.0, 0.035, 0.0), Vector3.ZERO, 9)
	PlaceholderPalette.cylinder(root, &"ember_red", 0.26, 0.30, 0.07, Vector3(0.0, 0.07, 0.0), Vector3.ZERO, 8)
	# Criss-crossed charred logs with pale cut ends poking out.
	for yaw: float in CAMPFIRE_LOG_YAWS:
		PlaceholderPalette.cylinder(root, &"wood_dark", 0.08, 0.095, 1.02, Vector3(0.0, 0.19, 0.0), Vector3(90.0, yaw, 0.0), 6)
		var yaw_rad: float = deg_to_rad(yaw)
		var end_x: float = sin(yaw_rad) * 0.52
		var end_z: float = cos(yaw_rad) * 0.52
		PlaceholderPalette.cylinder(root, &"bark", 0.075, 0.075, 0.07, Vector3(end_x, 0.19, end_z), Vector3(90.0, yaw + 90.0, 0.0), 6)
	# Layered flame prisms and floating ember sparks.
	PlaceholderPalette.prism(root, &"flame_red", Vector3(0.62, 0.74, 0.62), Vector3(0.0, 0.56, 0.0))
	PlaceholderPalette.prism(root, &"flame_orange", Vector3(0.44, 0.86, 0.44), Vector3(0.05, 0.74, 0.02), Vector3(0.0, 22.0, 0.0))
	PlaceholderPalette.prism(root, &"flame_orange", Vector3(0.26, 0.62, 0.26), Vector3(-0.22, 0.62, 0.08), Vector3(0.0, 40.0, 14.0))
	PlaceholderPalette.prism(root, &"flame_yellow", Vector3(0.24, 0.66, 0.24), Vector3(-0.02, 0.76, -0.02), Vector3(0.0, 40.0, 0.0))
	PlaceholderPalette.prism(root, &"flame_yellow", Vector3(0.13, 0.42, 0.13), Vector3(0.02, 0.72, 0.04), Vector3(0.0, 14.0, 0.0))
	for spark: Vector3 in CAMPFIRE_SPARKS:
		PlaceholderPalette.sphere(root, &"flame_yellow", 0.045, 0.10, spark, Vector3.ZERO, 5, 2)
	# Chopping block with axe, firewood bundle and two log benches beside the ring.
	PlaceholderPalette.cylinder(root, &"bark", 0.20, 0.22, 0.34, Vector3(1.22, 0.17, 0.20), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(root, &"log_end", 0.185, 0.185, 0.05, Vector3(1.22, 0.355, 0.20), Vector3.ZERO, 7)
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.055, 0.60, 0.055), Vector3(1.28, 0.60, 0.20), Vector3(0.0, 0.0, -22.0))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.24, 0.17, 0.07), Vector3(1.15, 0.42, 0.20), Vector3(0.0, 0.0, -22.0))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.08, 0.23, 0.05), Vector3(1.00, 0.38, 0.20), Vector3(0.0, 0.0, -22.0))
	for log_i: int in range(3):
		var log_i_f: float = float(log_i)
		var log_y: float = 0.10 + 0.18 * float(log_i >= 2)
		PlaceholderPalette.cylinder(root, &"bark", 0.105, 0.105, 0.82, Vector3(1.05 + 0.10 * log_i_f, log_y, 0.78 + 0.02 * log_i_f), Vector3(0.0, 12.0, 90.0), 6)
		PlaceholderPalette.cylinder(root, &"log_end", 0.09, 0.09, 0.05, Vector3(1.46 + 0.10 * log_i_f, log_y, 0.86 + 0.02 * log_i_f), Vector3(0.0, 12.0, 90.0), 6)
	for bench: Vector3 in CAMPFIRE_BENCHES:
		PlaceholderPalette.cylinder(root, &"bark", 0.16, 0.18, 1.05, bench, Vector3(0.0, 0.0, 90.0), 7)
		PlaceholderPalette.cylinder(root, &"log_end", 0.145, 0.145, 0.06, bench + Vector3(0.54, 0.0, 0.0), Vector3(0.0, 0.0, 90.0), 7)
		PlaceholderPalette.cylinder(root, &"log_end", 0.145, 0.145, 0.06, bench + Vector3(-0.54, 0.0, 0.0), Vector3(0.0, 0.0, 90.0), 7)
	# Small blue pennant planted behind the ring.
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.035, 0.045, 1.25, Vector3(-1.55, 0.62, -0.35), Vector3.ZERO, 5)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.42, 0.26, 0.045), Vector3(-1.33, 1.08, -0.35))
	PlaceholderPalette.box(root, &"gold", Vector3(0.44, 0.05, 0.055), Vector3(-1.33, 0.93, -0.35))
	return root


static func build_workshop() -> Node3D:
	var root := PropKit.new_root("WorkshopBuildingModel")
	# Stone ground floor with light corner stones; timber upper storey.
	PlaceholderPalette.box(root, &"stone", Vector3(4.4, 1.5, 3.8), Vector3(0.0, 0.75, 0.0))
	for x: float in [-2.08, 2.08]:
		for z: float in [-1.78, 1.78]:
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.42, 1.5, 0.42), Vector3(x, 0.75, z))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(4.85, 0.16, 4.25), Vector3(0.0, 1.54, 0.0))
	PlaceholderPalette.box(root, &"plank", Vector3(4.55, 1.3, 3.95), Vector3(0.0, 2.22, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(4.85, 0.16, 4.25), Vector3(0.0, 2.90, 0.0))
	for x: float in [-2.22, 2.22]:
		for z: float in [-1.93, 1.93]:
			PlaceholderPalette.box(root, &"wood_dark", Vector3(0.2, 1.3, 0.2), Vector3(x, 2.22, z))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.15, 1.25, 0.10), Vector3(0.0, 0.64, 1.92))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.45, 0.16, 0.16), Vector3(0.0, 1.31, 1.94))
	PlaceholderPalette.prism(root, &"roof_slate", Vector3(5.4, 1.45, 4.8), Vector3(0.0, 3.66, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.2, 0.16, 4.92), Vector3(0.0, 4.40, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.46, 0.46, 0.08), Vector3(0.0, 3.62, 2.42), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.20, 0.20, 0.09), Vector3(0.0, 3.62, 2.43), Vector3(0.0, 0.0, 45.0))
	# Hoist crane with hanging cargo crate.
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.10, 0.13, 4.6, Vector3(2.45, 2.3, 1.35), Vector3.ZERO, 6)
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.15, 0.15, 2.1), Vector3(2.45, 4.42, 1.85))
	PlaceholderPalette.box(root, &"wood", Vector3(0.11, 0.11, 1.45), Vector3(2.45, 3.92, 1.78), Vector3(42.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.04, 1.05, 0.04), Vector3(2.45, 3.85, 2.78))
	PropKit.add_crate(root, Vector3(2.45, 2.20, 2.78), 0.6, 20.0, &"wood_light")
	# Stump and anvil beside the door.
	PlaceholderPalette.cylinder(root, &"bark", 0.30, 0.32, 0.48, Vector3(-2.40, 0.24, 2.35), Vector3.ZERO, 7)
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.58, 0.22, 0.28), Vector3(-2.40, 0.60, 2.35))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.24, 0.14, 0.18), Vector3(-2.05, 0.64, 2.35))
	# Beauty pass: plaster infill with timber studs, lit windows, shingles, gear and yard props.
	PlaceholderPalette.box(root, &"plaster", Vector3(4.30, 1.14, 0.07), Vector3(0.0, 2.22, 2.00))
	PlaceholderPalette.box(root, &"plaster_dark", Vector3(0.07, 1.14, 3.70), Vector3(2.28, 2.22, 0.0))
	PlaceholderPalette.box(root, &"plaster_dark", Vector3(0.07, 1.14, 3.70), Vector3(-2.28, 2.22, 0.0))
	for stud_x: float in [-1.62, -0.54, 0.54, 1.62]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.13, 1.28, 0.10), Vector3(stud_x, 2.22, 2.02))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(4.66, 0.14, 0.12), Vector3(0.0, 2.64, 2.02))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(4.66, 0.14, 0.12), Vector3(0.0, 1.80, 2.02))
	for side: float in PropKit.SIDES:
		# Lit upper windows with cross mullions and sills; lower stone windows with iron lintels.
		PlaceholderPalette.box(root, &"window_glow", Vector3(0.34, 0.40, 0.05), Vector3(side * 1.12, 2.26, 2.05))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.07, 0.46, 0.075), Vector3(side * 1.12, 2.26, 2.06))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.42, 0.07, 0.075), Vector3(side * 1.12, 2.26, 2.06))
		PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.46, 0.56, 0.05), Vector3(side * 1.45, 0.86, 1.93))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.60, 0.10, 0.10), Vector3(side * 1.45, 1.20, 1.95))
		# Side wall upper window and timber brace.
		PlaceholderPalette.box(root, &"window_glow", Vector3(0.05, 0.40, 0.34), Vector3(side * 2.31, 2.26, 0.0))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 0.12, 1.32), Vector3(side * 2.30, 2.66, 0.0))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 0.12, 1.32), Vector3(side * 2.30, 1.80, 0.0))
		PlaceholderPalette.sphere(root, &"leaf_green", 0.13, 0.22, Vector3(side * 1.36, 0.64, 2.02))
	# Shingle courses, gold eave rods, gable clock emblem and ridge finials.
	for course_y: float in [3.34, 3.80]:
		var course_z: float = (4.40 - course_y) * 1.655
		PlaceholderPalette.box(root, &"stone_dark", Vector3(5.16, 0.085, 0.24), Vector3(0.0, course_y, course_z + 0.02), Vector3(36.0, 0.0, 0.0))
	for ridge_end: float in [-2.46, 2.46]:
		PlaceholderPalette.sphere(root, &"gold_bright", 0.11, 0.20, Vector3(0.0, 4.44, ridge_end), Vector3.ZERO, 6, 3)
	PlaceholderPalette.cylinder(root, &"gold", 0.34, 0.34, 0.08, Vector3(-0.95, 3.92, 2.10), Vector3(45.0, 0.0, 0.0), 10)
	PlaceholderPalette.cylinder(root, &"cloth_cream", 0.26, 0.26, 0.09, Vector3(-0.95, 3.94, 2.12), Vector3(45.0, 0.0, 0.0), 10)
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.05, 0.20, 0.10), Vector3(-0.95, 3.98, 2.15), Vector3(0.0, 0.0, 28.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.05, 0.16, 0.10), Vector3(-0.90, 3.93, 2.16), Vector3(0.0, 0.0, -64.0))
	# Yard: brass hoist gear, lumber stack, tool rack and coal bin.
	var gear_a := PlaceholderPalette.group(root, "GearA", Vector3(1.94, 1.28, 1.97))
	PlaceholderPalette.cylinder(gear_a, &"bronze", 0.26, 0.26, 0.09, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 8)
	PlaceholderPalette.cylinder(gear_a, &"iron_dark", 0.09, 0.09, 0.12, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 6)
	for tooth: int in range(4):
		var tooth_angle: float = TAU * float(tooth) / 4.0 + 0.4
		PlaceholderPalette.box(gear_a, &"bronze", Vector3(0.13, 0.13, 0.085), Vector3(cos(tooth_angle) * 0.29, sin(tooth_angle) * 0.29, 0.0), Vector3(0.0, 0.0, rad_to_deg(tooth_angle)))
	for log_i: int in range(2):
		var log_i_f: float = float(log_i)
		var log_y: float = 0.11 + 0.19 * log_i_f
		PlaceholderPalette.cylinder(root, &"plank_light", 0.11, 0.11, 1.30, Vector3(2.86, log_y, -1.55 + 0.22 * log_i_f), Vector3(90.0, 0.0, 0.0), 6)
		PlaceholderPalette.cylinder(root, &"log_end", 0.095, 0.095, 0.05, Vector3(2.86, log_y, -0.87 + 0.22 * log_i_f), Vector3(90.0, 0.0, 0.0), 6)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 1.20, 0.10), Vector3(2.82, 0.60, 2.18))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 1.20, 0.10), Vector3(3.28, 0.60, 2.18))
	PlaceholderPalette.box(root, &"wood", Vector3(0.60, 0.10, 0.12), Vector3(3.05, 1.06, 2.18))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.24, 0.12, 0.07), Vector3(2.96, 0.94, 2.25))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.06, 0.60, 0.06), Vector3(2.96, 0.72, 2.25))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.06, 0.54, 0.05), Vector3(3.18, 0.72, 2.25), Vector3(0.0, 0.0, 24.0))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.20, 0.07, 0.07), Vector3(3.26, 0.98, 2.25))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.0, 0.34, 0.60), Vector3(2.90, 0.17, 1.26))
	PlaceholderPalette.sphere(root, &"soot", 0.27, 0.34, Vector3(2.90, 0.40, 1.26), Vector3(0.0, 24.0, 0.0), 6, 2)
	return root


static func build_resource_camp() -> Node3D:
	var root := PropKit.new_root("ResourceCampBuildingModel")
	# Main canvas tent with ridge pole, doorway and blue pennant.
	PlaceholderPalette.prism(root, &"canvas", Vector3(3.6, 2.35, 3.4), Vector3(0.0, 1.18, -0.80))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.12, 0.14, 3.5), Vector3(0.0, 2.38, -0.80))
	PlaceholderPalette.box(root, &"soot", Vector3(0.95, 1.45, 0.08), Vector3(0.0, 0.73, 0.92))
	PlaceholderPalette.box(root, &"gold", Vector3(1.08, 0.10, 0.10), Vector3(0.0, 1.45, 0.93))
	for x: float in [-1.35, 1.35]:
		PlaceholderPalette.box(root, &"canvas_dark", Vector3(0.26, 0.12, 3.42), Vector3(x, 0.70, -0.80))
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.04, 0.045, 1.15, Vector3(0.0, 2.95, 0.92), Vector3.ZERO, 5)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.64, 0.38, 0.045), Vector3(0.35, 3.34, 0.92))
	PlaceholderPalette.box(root, &"gold", Vector3(0.67, 0.06, 0.055), Vector3(0.35, 3.13, 0.92))
	# Small pup tent on the left.
	PlaceholderPalette.prism(root, &"canvas_dark", Vector3(1.6, 1.2, 1.6), Vector3(-1.75, 0.60, 0.85), Vector3(0.0, 20.0, 0.0))
	PlaceholderPalette.box(root, &"soot", Vector3(0.50, 0.75, 0.06), Vector3(-1.68, 0.38, 1.10), Vector3(0.0, 20.0, 0.0))
	# Supply crates, barrels, sack and a log pile.
	PropKit.add_crate(root, Vector3(1.35, 0.0, 1.50), 0.82, 12.0)
	PropKit.add_crate(root, Vector3(1.38, 0.82, 1.50), 0.56, 28.0, &"wood_light")
	PropKit.add_crate(root, Vector3(2.25, 0.0, 1.20), 0.64, -16.0, &"wood_light")
	PropKit.add_barrel(root, Vector3(2.35, 0.0, 2.00), 0.29, 0.66)
	PropKit.add_barrel(root, Vector3(1.80, 0.0, 2.30), 0.25, 0.56)
	PlaceholderPalette.sphere(root, &"canvas", 0.32, 0.52, Vector3(0.65, 0.26, 2.15), Vector3(0.0, 0.0, 0.0), 6, 3)
	for index: int in range(3):
		var log_y: float = 0.17 + (0.29 if index == 2 else 0.0)
		var log_x: float = -0.55 - (index if index < 2 else 0) * 0.30
		PlaceholderPalette.cylinder(root, &"bark", 0.15, 0.15, 1.5, Vector3(log_x, log_y, 2.05), Vector3(90.0, 0.0, 0.0), 6)
		PlaceholderPalette.cylinder(root, &"log_end", 0.135, 0.135, 0.05, Vector3(log_x, log_y, 2.82), Vector3(90.0, 0.0, 0.0), 6)
	# Beauty pass: tent seams, scalloped valance, guy ropes and stakes, lanterns, shields, cart and sack stack.
	PlaceholderPalette.box(root, &"canvas_dark", Vector3(3.42, 0.16, 0.10), Vector3(0.0, 2.20, -0.80))
	for seam_x: float in [-1.08, 0.0, 1.08]:
		var seam_h: float = 2.16 * (1.0 - absf(seam_x) / 1.80)
		var seam_y: float = seam_h * 0.5 + 0.01
		PlaceholderPalette.box(root, &"canvas_dark", Vector3(0.10, seam_h, 0.08), Vector3(seam_x, seam_y, 0.88))
		PlaceholderPalette.box(root, &"canvas_dark", Vector3(0.08, seam_h, 0.10), Vector3(seam_x * 0.94, seam_y, -2.48))
	PlaceholderPalette.box(root, &"gold", Vector3(1.24, 0.10, 0.10), Vector3(0.0, 1.50, 0.94))
	PlaceholderPalette.prism(root, &"canvas_dark", Vector3(1.16, 0.30, 0.06), Vector3(0.0, 1.34, 0.92), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.08, 0.15, Vector3(0.0, 2.48, -0.80))
	# Flanking team pavise shields mounted either side of the door with gold rims.
	for side: float in PropKit.SIDES:
		PlaceholderPalette.cylinder(root, &"team_blue", 0.34, 0.34, 0.07, Vector3(side * 1.22, 1.06, 0.90), Vector3(90.0, 0.0, 0.0), 9)
		PlaceholderPalette.torus(root, &"gold", 0.27, 0.37, Vector3(side * 1.22, 1.06, 0.94), Vector3(90.0, 0.0, 0.0), 9, 4)
		PlaceholderPalette.sphere(root, &"gold_bright", 0.085, 0.16, Vector3(side * 1.22, 1.06, 0.95), Vector3.ZERO, 6, 3)
		# Guy ropes from the ridge to timber stakes.
		PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.045, 2.62, 0.045), Vector3(side * 2.38, 1.38, -0.80), Vector3(0.0, 0.0, side * 48.0))
		# Pennants on short poles at the tent's front corners.
		PlaceholderPalette.cylinder(root, &"wood_light", 0.04, 0.05, 1.85, Vector3(side * 1.96, 0.92, 0.74), Vector3.ZERO, 5)
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.44, 0.26, 0.045), Vector3(side * 2.18, 1.70, 0.74))
		# Warm hanging lanterns under the front eave.
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.05, 0.26, 0.05), Vector3(side * 0.80, 1.56, 0.96))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.17, 0.06, 0.17), Vector3(side * 0.80, 1.45, 0.96))
		PlaceholderPalette.box(root, &"window_glow", Vector3(0.12, 0.16, 0.12), Vector3(side * 0.80, 1.34, 0.96))
	# Extra canvas patch and pup-tent trim.
	PlaceholderPalette.box(root, &"canvas", Vector3(0.42, 0.30, 0.06), Vector3(1.24, 1.30, 0.58), Vector3(20.0, 20.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(1.66, 0.09, 0.09), Vector3(-1.75, 0.96, 0.85), Vector3(0.0, 20.0, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.30, 0.24, 0.04), Vector3(-2.20, 0.72, 1.12), Vector3(0.0, 20.0, 0.0))
	# Handcart with spoked wheel and stacked ore sacks at the left side.
	var cart := PlaceholderPalette.group(root, "SupplyCart", Vector3(-2.55, 0.0, 1.92), Vector3(0.0, -24.0, 0.0))
	PlaceholderPalette.box(cart, &"wood", Vector3(0.92, 0.10, 1.30), Vector3(0.0, 0.52, 0.0))
	for side: float in PropKit.SIDES:
		PlaceholderPalette.box(cart, &"wood_dark", Vector3(0.08, 0.36, 1.30), Vector3(side * 0.46, 0.72, 0.0))
		PlaceholderPalette.cylinder(cart, &"wood_dark", 0.34, 0.34, 0.10, Vector3(side * 0.54, 0.34, 0.10), Vector3(0.0, 0.0, 90.0), 10)
		PlaceholderPalette.torus(cart, &"iron_dark", 0.27, 0.36, Vector3(side * 0.58, 0.34, 0.10), Vector3(0.0, 0.0, 90.0), 10, 4)
	PlaceholderPalette.box(cart, &"wood_dark", Vector3(0.94, 0.34, 0.08), Vector3(0.0, 0.72, -0.62))
	PlaceholderPalette.sphere(cart, &"canvas", 0.26, 0.42, Vector3(-0.16, 0.74, -0.14), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(cart, &"canvas_dark", 0.24, 0.40, Vector3(0.18, 0.72, 0.22), Vector3.ZERO, 6, 3)
	# Cook fire ring with glowing embers and a hanging stew pot near the front-left.
	for ring_i: int in range(4):
		var ring_angle: float = TAU * float(ring_i) / 4.0 + 0.3
		PlaceholderPalette.sphere(root, &"rock" if ring_i % 2 == 0 else &"stone_dark", 0.13, 0.20, Vector3(-1.36 + cos(ring_angle) * 0.42, 0.08, 2.58 + sin(ring_angle) * 0.42), Vector3.ZERO, 5, 2)
	PlaceholderPalette.cylinder(root, &"ember_red", 0.18, 0.22, 0.07, Vector3(-1.36, 0.07, 2.58), Vector3.ZERO, 7)
	PlaceholderPalette.prism(root, &"flame_orange", Vector3(0.26, 0.46, 0.26), Vector3(-1.38, 0.34, 2.58))
	PlaceholderPalette.prism(root, &"flame_yellow", Vector3(0.15, 0.34, 0.15), Vector3(-1.35, 0.38, 2.60), Vector3(0.0, 22.0, 0.0))
	PlaceholderPalette.sphere(root, &"iron_dark", 0.16, 0.24, Vector3(-1.36, 0.58, 2.58), Vector3.ZERO, 6, 3)
	# Painted team banner medallion pinned to the tent canopy.
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.34, 0.34, 0.06), Vector3(0.0, 2.34, 0.80), Vector3(30.0, 0.0, 45.0))
	BuildingMaterialPalette.retint_model(root, RESOURCE_CAMP_PALETTE_MAP)
	return root


static func build_blacksmith() -> Node3D:
	var root := PropKit.new_root("BlacksmithBuildingModel")
	# Stone smithy with corner stones and slate roof.
	PlaceholderPalette.box(root, &"stone", Vector3(3.6, 2.2, 3.2), Vector3(-0.35, 1.10, -0.40))
	for x: float in [-2.02, 1.32]:
		for z: float in [-1.88, 1.08]:
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.38, 2.2, 0.38), Vector3(x, 1.10, z))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.86, 1.42, 0.08), Vector3(-1.25, 1.10, 1.22))
	PlaceholderPalette.prism(root, &"roof_slate", Vector3(4.35, 1.35, 3.95), Vector3(-0.35, 3.42, -0.40))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.18, 0.15, 4.05), Vector3(-0.35, 4.09, -0.40))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.50, 0.50, 0.08), Vector3(-0.35, 3.38, 1.61), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.22, 0.22, 0.09), Vector3(-0.35, 3.38, 1.62), Vector3(0.0, 0.0, 45.0))
	# Tall smoking chimney with glowing embers.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.78, 2.05, 0.78), Vector3(1.15, 3.62, -1.40))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.96, 0.20, 0.96), Vector3(1.15, 4.70, -1.40))
	PlaceholderPalette.box(root, &"flame_orange", Vector3(0.42, 0.08, 0.42), Vector3(1.15, 4.84, -1.40))
	# Open forge hearth with glowing coals and flames.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.9, 1.0, 1.25), Vector3(0.45, 0.50, 1.35))
	PlaceholderPalette.box(root, &"soot", Vector3(1.25, 0.62, 0.08), Vector3(0.45, 0.56, 1.98))
	PlaceholderPalette.box(root, &"flame_orange", Vector3(1.0, 0.10, 0.22), Vector3(0.45, 0.34, 2.04))
	PlaceholderPalette.prism(root, &"flame_red", Vector3(0.52, 0.50, 0.22), Vector3(0.45, 0.62, 2.04))
	PlaceholderPalette.prism(root, &"flame_yellow", Vector3(0.30, 0.46, 0.16), Vector3(0.45, 0.64, 2.06))
	PlaceholderPalette.box(root, &"stone_light", Vector3(2.08, 0.16, 1.4), Vector3(0.45, 1.05, 1.35))
	# Anvil on stump, quench barrel and coal pile.
	PlaceholderPalette.cylinder(root, &"bark", 0.27, 0.29, 0.42, Vector3(-1.95, 0.21, 1.75), Vector3.ZERO, 7)
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.58, 0.22, 0.28), Vector3(-1.95, 0.53, 1.75))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.24, 0.13, 0.17), Vector3(-1.60, 0.57, 1.75))
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.30, 0.28, 0.56, Vector3(-1.95, 0.28, 0.85), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(root, &"water_blue", 0.24, 0.24, 0.05, Vector3(-1.95, 0.56, 0.85), Vector3.ZERO, 7)
	# Beauty pass: stone relief blocks, lit windows, shingle courses, smoke puffs, weapon rack and coal.
	for block_x: float in [-1.85, -0.35, 1.15]:
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.62, 0.42, 0.07), Vector3(block_x, 0.52, 1.22))
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.52, 0.38, 0.07), Vector3(block_x + 0.42, 1.28, 1.22))
	for side: float in PropKit.SIDES:
		PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.06, 0.46, 0.44), Vector3(-0.35 + side * 1.86, 1.42, -0.40))
		PlaceholderPalette.box(root, &"window_glow", Vector3(0.48, 0.52, 0.07), Vector3(0.82, 1.55, 1.21))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.58, 0.09, 0.10), Vector3(0.82, 1.85, 1.22))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.07, 0.58, 0.085), Vector3(0.82, 1.55, 1.24))
	for course_y: float in [2.92, 3.36]:
		var course_z: float = (4.09 - course_y) * 1.44
		PlaceholderPalette.box(root, &"stone_dark", Vector3(4.12, 0.085, 0.24), Vector3(-0.35, course_y, course_z + 0.02), Vector3(36.0, 0.0, 0.0))
	# Chimney smoke drifting up in three pale puffs.
	for puff: Vector3 in BLACKSMITH_PUFFS:
		PlaceholderPalette.sphere(root, &"smoke", 0.28, 0.44, puff, Vector3(0.0, 24.0, 0.0), 6, 3)
	PlaceholderPalette.sphere(root, &"smoke", 0.20, 0.32, Vector3(1.48, 6.12, -1.60), Vector3.ZERO, 6, 3)
	# Hanging trade sign with an anvil silhouette on an iron bracket.
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.10, 0.10, 0.80), Vector3(-0.20, 2.50, 1.72))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.07, 0.34, 0.07), Vector3(-0.20, 2.34, 2.08))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.62, 0.46, 0.07), Vector3(-0.20, 2.02, 2.08))
	PlaceholderPalette.box(root, &"gold", Vector3(0.36, 0.10, 0.085), Vector3(-0.20, 2.08, 2.09))
	PlaceholderPalette.box(root, &"gold", Vector3(0.14, 0.16, 0.085), Vector3(-0.20, 1.94, 2.09))
	# Weapon rack and coal heap beside the forge.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 1.16, 0.10), Vector3(1.52, 0.58, 2.02))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 1.16, 0.10), Vector3(2.08, 0.58, 2.02))
	PlaceholderPalette.box(root, &"wood", Vector3(0.66, 0.10, 0.12), Vector3(1.80, 0.94, 2.02))
	for blade_x: float in [1.66, 1.94]:
		PlaceholderPalette.box(root, &"steel_light", Vector3(0.09, 0.82, 0.045), Vector3(blade_x, 0.92, 2.10))
		PlaceholderPalette.box(root, &"gold", Vector3(0.26, 0.07, 0.07), Vector3(blade_x, 1.34, 2.10))
		PlaceholderPalette.box(root, &"leather_dark", Vector3(0.06, 0.22, 0.06), Vector3(blade_x, 1.48, 2.10))
	for coal: Vector3 in BLACKSMITH_COALS:
		PlaceholderPalette.sphere(root, &"soot", 0.15, 0.24, coal, Vector3.ZERO, 5, 2)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.56, 0.12, 0.44), Vector3(2.38, 0.06, 1.42), Vector3(0.0, 22.0, 0.0))
	# Grindstone on a timber trestle with a water bucket.
	PlaceholderPalette.cylinder(root, &"stone", 0.30, 0.30, 0.14, Vector3(-0.30, 0.56, 2.52), Vector3(0.0, 0.0, 90.0), 10)
	PlaceholderPalette.cylinder(root, &"iron_dark", 0.08, 0.08, 0.20, Vector3(-0.30, 0.56, 2.52), Vector3(0.0, 0.0, 90.0), 6)
	for trestle_x: float in [-0.48, -0.12]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.09, 0.52, 0.36), Vector3(trestle_x, 0.26, 2.52))
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.15, 0.12, 0.26, Vector3(0.36, 0.13, 2.56), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(root, &"water_blue", 0.125, 0.125, 0.04, Vector3(0.36, 0.25, 2.56), Vector3.ZERO, 7)
	return root


static func build_healing_shrine() -> Node3D:
	var root := PropKit.new_root("HealingShrineBuildingModel")
	# Two-tier stone plinth with a glowing healing circle inlaid on top.
	PlaceholderPalette.box(root, &"stone_light", Vector3(4.0, 0.25, 4.0), Vector3(0.0, 0.125, 0.0))
	PlaceholderPalette.box(root, &"stone", Vector3(3.2, 0.30, 3.2), Vector3(0.0, 0.40, 0.0))
	PlaceholderPalette.torus(root, &"heal_glow", 0.86, 0.98, Vector3(0.0, 0.57, 0.0), Vector3.ZERO, 12, 4)
	# Four pillars with bases, linked by stone beams.
	for x: float in SHRINE_OFFSETS:
		for z: float in SHRINE_OFFSETS:
			PlaceholderPalette.box(root, &"stone_dark", Vector3(0.62, 0.24, 0.62), Vector3(x, 0.67, z))
			PlaceholderPalette.cylinder(root, &"stone_light", 0.21, 0.26, 2.38, Vector3(x, 1.92, z), Vector3.ZERO, 7)
	for z: float in SHRINE_OFFSETS:
		PlaceholderPalette.box(root, &"stone_light", Vector3(2.72, 0.24, 0.38), Vector3(0.0, 3.22, z))
	for x: float in SHRINE_OFFSETS:
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.38, 0.24, 2.72), Vector3(x, 3.22, 0.0))
		PlaceholderPalette.box(root, &"heal_green", Vector3(0.30, 0.95, 0.06), Vector3(x, 1.78, 1.41))
	# Green canopy roof with gold finial, suspended glowing orb and ring.
	PlaceholderPalette.prism(root, &"roof_green", Vector3(3.4, 1.15, 3.4), Vector3(0.0, 3.90, 0.0))
	PlaceholderPalette.sphere(root, &"gold", 0.12, 0.24, Vector3(0.0, 4.56, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"heal_glow", 0.28, 0.56, Vector3(0.0, 2.84, 0.0), Vector3.ZERO, 8, 4)
	PlaceholderPalette.torus(root, &"gold", 0.30, 0.38, Vector3(0.0, 2.84, 0.0), Vector3(90.0, 0.0, 0.0), 10, 4)
	# Altar with gold trim and a glowing green basin.
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.2, 0.7, 0.7), Vector3(0.0, 0.90, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(1.28, 0.10, 0.78), Vector3(0.0, 1.28, 0.0))
	PlaceholderPalette.cylinder(root, &"heal_green", 0.30, 0.22, 0.16, Vector3(0.0, 1.41, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.sphere(root, &"heal_glow", 0.15, 0.30, Vector3(0.0, 1.52, 0.0), Vector3.ZERO, 6, 3)
	# Beauty pass: broad entry steps, gold capitals, climbing vines, candles and hanging lanterns.
	PlaceholderPalette.box(root, &"stone_light", Vector3(2.6, 0.16, 0.8), Vector3(0.0, 0.08, 2.22))
	PlaceholderPalette.box(root, &"stone", Vector3(2.0, 0.16, 0.6), Vector3(0.0, 0.24, 2.02))
	PlaceholderPalette.box(root, &"stone_light", Vector3(3.7, 0.14, 3.7), Vector3(0.0, 0.07, 0.0))
	for x: float in SHRINE_OFFSETS:
		for z: float in SHRINE_OFFSETS:
			PlaceholderPalette.box(root, &"gold", Vector3(0.56, 0.10, 0.56), Vector3(x, 3.06, z))
			PlaceholderPalette.box(root, &"gold", Vector3(0.56, 0.08, 0.56), Vector3(x, 0.86, z))
			# Vines climbing the pillars with pale blossoms.
			PlaceholderPalette.box(root, &"leaf_dark", Vector3(0.10, 1.90, 0.10), Vector3(x - 0.20, 1.86, z + 0.20), Vector3(0.0, 0.0, 6.0))
			PlaceholderPalette.sphere(root, &"leaf_green", 0.16, 0.26, Vector3(x - 0.24, 1.32, z + 0.22))
			PlaceholderPalette.sphere(root, &"forest_light", 0.14, 0.22, Vector3(x - 0.20, 2.24, z + 0.20))
			PlaceholderPalette.sphere(root, &"cloth_white", 0.06, 0.11, Vector3(x - 0.28, 1.70, z + 0.26))
			# Glowing hanging lantern below each canopy corner.
			PlaceholderPalette.box(root, &"iron_dark", Vector3(0.06, 0.26, 0.06), Vector3(x * 0.72, 3.12, z * 0.72))
			PlaceholderPalette.box(root, &"iron_dark", Vector3(0.20, 0.08, 0.20), Vector3(x * 0.72, 2.96, z * 0.72))
			PlaceholderPalette.sphere(root, &"window_glow", 0.10, 0.20, Vector3(x * 0.72, 2.84, z * 0.72), Vector3.ZERO, 6, 3)
			# Offering candles and tiny glowing motes on the top plinth corners.
			PlaceholderPalette.cylinder(root, &"cloth_white", 0.05, 0.065, 0.34, Vector3(x * 0.92, 0.72, z * 0.92), Vector3.ZERO, 6)
			PlaceholderPalette.sphere(root, &"flame_yellow", 0.045, 0.11, Vector3(x * 0.92, 0.94, z * 0.92), Vector3.ZERO, 5, 2)
			PlaceholderPalette.sphere(root, &"heal_glow", 0.06, 0.13, Vector3(x * 1.34, 1.30, z * 1.28), Vector3.ZERO, 5, 2)
	# Floral beds around the outer plinth and a gold inlay ring on the floor.
	PlaceholderPalette.torus(root, &"gold", 1.24, 1.32, Vector3(0.0, 0.145, 0.0), Vector3.ZERO, 14, 4)
	PlaceholderPalette.torus(root, &"heal_glow", 0.52, 0.60, Vector3(0.0, 0.58, 0.0), Vector3.ZERO, 12, 4)
	for bed: Vector3 in SHRINE_FLOWER_BEDS:
		PlaceholderPalette.sphere(root, &"leaf_green", 0.20, 0.28, bed + Vector3(0.0, 0.14, 0.0), Vector3.ZERO, 6, 2)
		PlaceholderPalette.sphere(root, &"forest_light", 0.14, 0.22, bed + Vector3(0.16, 0.10, 0.10), Vector3.ZERO, 6, 2)
		PlaceholderPalette.sphere(root, &"cloth_white", 0.065, 0.12, bed + Vector3(-0.06, 0.30, 0.06), Vector3.ZERO, 5, 2)
	return root
