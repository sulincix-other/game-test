class_name BuildingFrontierModelsB
extends RefCounted
## Frontier building visual pass, part B: Siege Foundry and Command Post.

static func build_siege_foundry() -> Node3D:
	var root := BuildingVisualKit.root("SiegeFoundryBuildingModel")
	PlaceholderPalette.box(root, &"stone_dark", Vector3(3.08, 0.16, 3.08), Vector3(0.0, 0.08, 0.0))
	PlaceholderPalette.box(root, &"plank", Vector3(1.90, 0.06, 2.66), Vector3(0.86, 0.19, 0.06))
	# Stone furnace block with dark pilasters, glowing mouth and banded stack.
	PlaceholderPalette.box(root, &"stone", Vector3(1.24, 2.30, 1.24), Vector3(-1.06, 1.31, -0.88))
	for pilaster_x: float in [-1.54, -0.58]:
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.18, 2.24, 0.11), Vector3(pilaster_x, 1.30, -0.255))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.32, 0.22, 1.32), Vector3(-1.06, 1.72, -0.88))
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.34, 0.07, 1.34), Vector3(-1.06, 1.86, -0.88))
	PlaceholderPalette.box(root, &"soot", Vector3(0.70, 0.92, 0.06), Vector3(-1.06, 0.88, -0.25))
	for jamb_x: float in [-1.47, -0.65]:
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.22, 0.98, 0.20), Vector3(jamb_x, 0.88, -0.19))
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.10, 0.20, 0.24), Vector3(-1.06, 1.44, -0.19))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.22, 0.26, 0.26), Vector3(-1.06, 1.46, -0.18))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.96, 0.14, 0.42), Vector3(-1.06, 0.23, -0.04))
	var fire := PlaceholderPalette.group(root, "FurnaceGlow", Vector3(-1.06, 0.52, -0.13))
	PlaceholderPalette.box(fire, &"ember_red", Vector3(0.56, 0.18, 0.10), Vector3(0.0, 0.09, 0.0))
	PlaceholderPalette.prism(fire, &"flame_red", Vector3(0.46, 0.56, 0.10), Vector3(-0.09, 0.34, 0.0))
	PlaceholderPalette.prism(fire, &"flame_red", Vector3(0.30, 0.40, 0.10), Vector3(0.15, 0.27, 0.0), Vector3(0.0, 0.0, -10.0))
	PlaceholderPalette.prism(fire, &"flame_orange", Vector3(0.30, 0.40, 0.11), Vector3(-0.07, 0.26, 0.012))
	PlaceholderPalette.prism(fire, &"flame_orange", Vector3(0.16, 0.24, 0.125), Vector3(0.11, 0.18, 0.016))
	# Corbel cap and tall banded chimney with soot rim and smoke.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.40, 0.12, 1.40), Vector3(-1.06, 2.46, -0.88))
	PlaceholderPalette.box(root, &"stone", Vector3(1.08, 0.26, 1.08), Vector3(-1.06, 2.65, -0.88))
	PlaceholderPalette.cylinder(root, &"stone_dark", 0.21, 0.28, 1.26, Vector3(-1.06, 3.40, -0.96), Vector3.ZERO, 8)
	PlaceholderPalette.torus(root, &"stone", 0.20, 0.27, Vector3(-1.06, 3.86, -0.96), Vector3.ZERO, 8, 4)
	PlaceholderPalette.cylinder(root, &"iron_dark", 0.25, 0.25, 0.10, Vector3(-1.06, 4.06, -0.96), Vector3.ZERO, 8)
	PlaceholderPalette.sphere(root, &"smoke", 0.115, 0.20, Vector3(-1.02, 4.25, -0.98), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"smoke", 0.08, 0.14, Vector3(-0.90, 4.39, -0.94), Vector3.ZERO, 5, 2)
	# Open timber shed: posts, tie beams and a ribbed rusted-iron lean-to roof.
	for post_x: float in [0.26, 1.58]:
		for post_z: float in [-1.24, 1.00]:
			PlaceholderPalette.box(root, &"stone", Vector3(0.26, 0.18, 0.26), Vector3(post_x, 0.25, post_z))
			PlaceholderPalette.box(root, &"wood_dark", Vector3(0.15, 2.68, 0.15), Vector3(post_x, 1.52, post_z))
	for side_z: float in [-1.24, 1.00]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(1.56, 0.15, 0.16), Vector3(0.92, 2.86, side_z))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.15, 0.15, 2.48), Vector3(1.58, 2.86, -0.12))
	for brace_x: float in [0.26, 1.58]:
		PlaceholderPalette.box(root, &"wood", Vector3(0.10, 0.42, 0.10), Vector3(brace_x, 3.02, -1.24))
	var roof := PlaceholderPalette.group(root, "ShedRoof", Vector3(0.94, 3.06, -0.02), Vector3(9.5, 0.0, 0.0))
	PlaceholderPalette.box(roof, &"roof_rust", Vector3(1.76, 0.10, 2.86), Vector3.ZERO)
	for rib_x: float in [-0.78, -0.26, 0.26, 0.78]:
		PlaceholderPalette.box(roof, &"iron_dark", Vector3(0.065, 0.08, 2.90), Vector3(rib_x, 0.06, 0.0))
		for patch_z: float in [-1.15, 1.15]:
			PlaceholderPalette.box(roof, &"iron_dark", Vector3(1.80, 0.075, 0.075), Vector3(0.0, 0.015, patch_z))
	PlaceholderPalette.box(roof, &"leather_dark", Vector3(0.44, 0.035, 0.72), Vector3(-0.52, 0.085, -0.52), Vector3(0.0, 6.0, 0.0))
	PlaceholderPalette.box(roof, &"leather_dark", Vector3(0.40, 0.035, 0.62), Vector3(0.52, 0.085, 0.46), Vector3(0.0, -8.0, 0.0))
	PlaceholderPalette.box(roof, &"leather_dark", Vector3(0.38, 0.035, 0.54), Vector3(-0.50, 0.085, 0.68), Vector3(0.0, -4.0, 0.0))
	PlaceholderPalette.box(roof, &"wood_dark", Vector3(1.80, 0.10, 0.10), Vector3(0.0, -0.03, 1.41))
	# Half-built siege engine under the shed: rails, torsion beam, throwing arm and wheel.
	var frame := PlaceholderPalette.group(root, "SiegeFrame", Vector3(0.60, 0.22, 0.40))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(frame, &"wood", Vector3(0.12, 0.12, 1.42), Vector3(side * 0.40, 0.09, 0.0))
		PlaceholderPalette.box(frame, &"wood_dark", Vector3(0.10, 1.06, 0.10), Vector3(side * 0.40, 0.60, -0.42))
	for cross_z: float in [-0.52, 0.52]:
		PlaceholderPalette.box(frame, &"wood_dark", Vector3(1.04, 0.11, 0.14), Vector3(0.0, 0.09, cross_z))
	PlaceholderPalette.cylinder(frame, &"wood_light", 0.085, 0.085, 0.98, Vector3(0.0, 0.40, -0.42), Vector3(0.0, 0.0, 90.0), 8)
	PlaceholderPalette.box(frame, &"wood_dark", Vector3(1.06, 0.08, 0.11), Vector3(0.0, 1.04, -0.42))
	PlaceholderPalette.box(frame, &"wood_light", Vector3(0.09, 1.48, 0.09), Vector3(-0.02, 0.82, -0.26), Vector3(-28.0, 0.0, 0.0))
	PlaceholderPalette.box(frame, &"iron_dark", Vector3(0.30, 0.26, 0.28), Vector3(-0.02, 1.48, -0.64))
	PlaceholderPalette.box(frame, &"gold", Vector3(0.32, 0.06, 0.30), Vector3(-0.02, 1.48, -0.64))
	PlaceholderPalette.torus(frame, &"rope", 0.05, 0.095, Vector3(-0.02, 1.14, -0.43), Vector3(90.0, 0.0, 0.0), 8, 4)
	PlaceholderPalette.box(frame, &"team_blue", Vector3(0.11, 0.22, 0.10), Vector3(-0.02, 1.12, -0.42))
	var wheel := PlaceholderPalette.group(root, "SiegeWheel", Vector3(1.04, 0.66, 0.22))
	PlaceholderPalette.cylinder(wheel, &"wood_dark", 0.42, 0.42, 0.13, Vector3.ZERO, Vector3(0.0, 0.0, 90.0), 12)
	PlaceholderPalette.torus(wheel, &"iron_dark", 0.36, 0.45, Vector3.ZERO, Vector3(0.0, 0.0, 90.0), 12, 4)
	PlaceholderPalette.cylinder(wheel, &"log_end", 0.125, 0.125, 0.18, Vector3.ZERO, Vector3(0.0, 0.0, 90.0), 8)
	PlaceholderPalette.cylinder(wheel, &"gold", 0.055, 0.055, 0.20, Vector3.ZERO, Vector3(0.0, 0.0, 90.0), 6)
	for spoke_i: int in range(4):
		PlaceholderPalette.box(wheel, &"wood_light", Vector3(0.07, 0.78, 0.08), Vector3.ZERO, Vector3(45.0 * float(spoke_i), 0.0, 0.0))
	PlaceholderPalette.cylinder(root, &"iron_dark", 0.07, 0.07, 0.24, Vector3(0.86, 0.66, 0.22), Vector3(0.0, 0.0, 90.0), 7)
	# Yard crane at the front-left corner: mast, forward jib, stay, winch and a hoisted iron block.
	var crane := PlaceholderPalette.group(root, "Crane", Vector3.ZERO)
	PlaceholderPalette.box(crane, &"stone_dark", Vector3(0.46, 0.22, 0.46), Vector3(-1.38, 0.27, 1.02))
	PlaceholderPalette.box(crane, &"wood_dark", Vector3(0.16, 3.10, 0.16), Vector3(-1.38, 1.81, 1.02))
	for band_y: float in [1.30, 2.24, 3.06]:
		PlaceholderPalette.torus(crane, &"iron_dark", 0.085, 0.125, Vector3(-1.38, band_y, 1.02), Vector3.ZERO, 8, 4)
	BuildingVisualKit.beam(crane, &"wood_dark", Vector3(-1.38, 3.30, 1.02), Vector3(-1.38, 3.56, 1.62), 0.13, 0.13, "CraneJib")
	BuildingVisualKit.beam(crane, &"wood", Vector3(-1.38, 2.74, 1.02), Vector3(-1.38, 3.46, 1.42), 0.085, 0.085, "CraneStrut")
	PlaceholderPalette.box(crane, &"iron_dark", Vector3(0.17, 0.17, 0.17), Vector3(-1.38, 3.56, 1.62))
	PlaceholderPalette.cylinder(crane, &"wood_light", 0.10, 0.10, 0.34, Vector3(-1.56, 1.02, 1.02), Vector3(0.0, 0.0, 90.0), 8)
	PlaceholderPalette.torus(crane, &"iron_dark", 0.08, 0.125, Vector3(-1.38, 1.02, 1.02), Vector3(0.0, 0.0, 90.0), 8, 4)
	PlaceholderPalette.box(crane, &"gold", Vector3(0.055, 0.32, 0.055), Vector3(-1.68, 1.02, 1.02))
	PlaceholderPalette.box(crane, &"iron_dark", Vector3(0.10, 0.26, 0.10), Vector3(-1.38, 1.16, 1.02))
	PlaceholderPalette.cylinder(crane, &"wood_light", 0.085, 0.085, 0.10, Vector3(-1.38, 3.44, 1.64), Vector3(0.0, 0.0, 90.0), 8)
	PlaceholderPalette.cylinder(crane, &"rope", 0.022, 0.022, 1.74, Vector3(-1.38, 2.53, 1.64), Vector3.ZERO, 5)
	PlaceholderPalette.torus(crane, &"iron_dark", 0.045, 0.085, Vector3(-1.38, 1.62, 1.64), Vector3(90.0, 0.0, 0.0), 8, 4)
	PlaceholderPalette.box(crane, &"wood", Vector3(0.36, 0.30, 0.34), Vector3(-1.38, 1.42, 1.64))
	PlaceholderPalette.box(crane, &"iron_dark", Vector3(0.38, 0.06, 0.36), Vector3(-1.38, 1.55, 1.64))
	PlaceholderPalette.box(crane, &"iron_dark", Vector3(0.38, 0.06, 0.36), Vector3(-1.38, 1.29, 1.64))
	PlaceholderPalette.box(crane, &"plank_light", Vector3(0.26, 0.03, 0.24), Vector3(-1.38, 1.585, 1.64))
	BuildingVisualKit.beam(crane, &"rope", Vector3(-1.52, 1.58, 1.64), Vector3(-1.38, 1.62, 1.64), 0.026, 0.026, "Sling")
	BuildingVisualKit.beam(crane, &"rope", Vector3(-1.24, 1.58, 1.64), Vector3(-1.38, 1.62, 1.64), 0.026, 0.026, "Sling")
	# Anvil on a stump, stacked ingots beneath the hoist and a small timber pile.
	var anvil := PlaceholderPalette.group(root, "Anvil", Vector3(0.12, 0.16, 1.10))
	PlaceholderPalette.cylinder(anvil, &"bark", 0.20, 0.23, 0.38, Vector3(0.0, 0.19, 0.0), Vector3.ZERO, 9)
	PlaceholderPalette.cylinder(anvil, &"log_end", 0.185, 0.185, 0.04, Vector3(0.0, 0.40, 0.0), Vector3.ZERO, 9)
	PlaceholderPalette.box(anvil, &"iron_dark", Vector3(0.24, 0.12, 0.18), Vector3(0.0, 0.48, 0.0))
	PlaceholderPalette.box(anvil, &"iron_dark", Vector3(0.48, 0.14, 0.24), Vector3(0.0, 0.61, 0.0))
	PlaceholderPalette.prism(anvil, &"steel_dark", Vector3(0.18, 0.14, 0.16), Vector3(-0.32, 0.61, 0.0), Vector3(0.0, 0.0, -90.0))
	PlaceholderPalette.box(anvil, &"steel_light", Vector3(0.42, 0.04, 0.18), Vector3(0.0, 0.695, 0.0))
	PlaceholderPalette.box(anvil, &"wood_light", Vector3(0.06, 0.42, 0.06), Vector3(0.32, 0.72, 0.08), Vector3(0.0, 0.0, -30.0))
	PlaceholderPalette.box(anvil, &"steel_dark", Vector3(0.20, 0.11, 0.12), Vector3(0.42, 0.90, 0.08), Vector3(0.0, 0.0, -30.0))
	for ingot_i: int in range(4):
		var ingot_pos := Vector3(-0.74 + 0.22 * float(ingot_i % 2), 0.23 + 0.10 * float(ingot_i / 2), 1.18 + 0.12 * float(ingot_i % 2))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.34, 0.10, 0.19), ingot_pos, Vector3(0.0, 8.0 * float(ingot_i), 0.0))
		PlaceholderPalette.box(root, &"steel_light", Vector3(0.29, 0.03, 0.14), ingot_pos + Vector3(0.0, 0.06, 0.0), Vector3(0.0, 8.0 * float(ingot_i), 0.0))
	for log_i: int in range(3):
		var log_y: float = 0.27 if log_i < 2 else 0.44
		var log_x: float = 0.92 + (0.22 if log_i == 1 else 0.0)
		PlaceholderPalette.cylinder(root, &"bark" if log_i != 1 else &"wood", 0.095, 0.095, 0.86, Vector3(log_x, log_y, 0.92), Vector3(90.0, 0.0, 0.0), 7)
		PlaceholderPalette.cylinder(root, &"log_end", 0.075, 0.075, 0.03, Vector3(log_x, log_y, 0.48), Vector3(90.0, 0.0, 0.0), 7)
	# Blue pennant on a mast at the front-right shed corner, clear above the roof.
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.028, 0.036, 0.84, Vector3(1.56, 3.22, 0.98), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.055, 0.10, Vector3(1.56, 3.67, 0.98), Vector3.ZERO, 6, 3)
	BuildingVisualKit.pennant(root, "Pennant", Vector3(1.56, 3.42, 0.98), 0.42, 0.24, -1.0)
	return root


static func build_command_post() -> Node3D:
	var root := BuildingVisualKit.root("CommandPostBuildingModel")
	# Stone plinth, ashlar ground floor and dressed corner quoins.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.78, 0.24, 2.48), Vector3(0.0, 0.12, -0.10))
	PlaceholderPalette.box(root, &"stone", Vector3(2.44, 1.66, 2.08), Vector3(0.0, 1.07, -0.12))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.21, 1.64, 0.21), Vector3(side * 1.21, 1.07, 0.90))
		for quoin_y: float in [0.56, 1.08, 1.60]:
			PlaceholderPalette.box(root, &"stone_dark", Vector3(0.11, 0.14, 0.64), Vector3(side * 1.225, quoin_y, 0.42))
	# Jetty beam and plastered upper hall with dark timber framing.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(2.64, 0.15, 2.28), Vector3(0.0, 1.90, -0.12))
	PlaceholderPalette.box(root, &"canvas_dark", Vector3(2.40, 1.22, 2.10), Vector3(0.0, 2.59, -0.10))
	for post_x: float in [-0.64, 0.64]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.09, 1.14, 0.08), Vector3(post_x, 2.57, 0.955))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood", Vector3(0.075, 0.56, 0.075), Vector3(side * 0.98, 2.76, 0.965), Vector3(0.0, 0.0, side * 38.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.12, 1.24, 0.12), Vector3(side * 1.16, 2.59, 0.92))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.11, 0.11, 2.14), Vector3(side * 1.18, 3.18, -0.10))
		PlaceholderPalette.box(root, &"wood", Vector3(0.07, 0.84, 0.07), Vector3(side * 1.205, 2.56, -0.10), Vector3(36.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(2.44, 0.10, 0.10), Vector3(0.0, 3.18, 0.93))
	# Slate gable roof with plank gables, ridge beam and bargeboards.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"roof_slate", Vector3(2.86, 0.12, 1.66), Vector3(0.0, 3.78, 0.53 if side > 0.0 else -0.73), Vector3(side * 38.4, 0.0, 0.0))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 0.10, 2.48), Vector3(side * 1.20, 3.24, -0.10))
		PlaceholderPalette.prism(root, &"plank", Vector3(2.34, 1.00, 0.10), Vector3(side * 1.18, 3.72, -0.10), Vector3(0.0, 90.0, 0.0))
		BuildingVisualKit.beam(root, &"wood_dark", Vector3(side * 1.45, 4.30, -0.10), Vector3(side * 1.45, 3.26, 1.18), 0.085, 0.14, "BargeBoard")
		BuildingVisualKit.beam(root, &"wood_dark", Vector3(side * 1.45, 4.30, -0.10), Vector3(side * 1.45, 3.26, -1.38), 0.085, 0.14, "BargeBoard")
		for course_d: float in [0.34, 0.68, 1.02, 1.34]:
			PlaceholderPalette.box(root, &"steel_black", Vector3(2.86, 0.07, 0.10), Vector3(0.0, 4.33 - course_d * 0.621 + 0.02, -0.10 + side * course_d * 0.784), Vector3(side * 38.4, 0.0, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(2.90, 0.13, 0.15), Vector3(0.0, 4.31, -0.10))
	# Ridge signal turret: plaster lookout, timber gallery, teal pyramid cap and gold finial.
	PlaceholderPalette.box(root, &"plaster_dark", Vector3(0.80, 0.58, 0.80), Vector3(0.0, 4.22, -0.10))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.94, 0.09, 0.94), Vector3(0.0, 3.96, -0.10))
	PlaceholderPalette.box(root, &"window_glow", Vector3(0.26, 0.24, 0.06), Vector3(0.0, 4.24, 0.315))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.04, 0.08, 1.04), Vector3(0.0, 4.54, -0.10))
	PlaceholderPalette.cylinder(root, &"roof_teal", 0.03, 0.72, 0.50, Vector3(0.0, 4.66, -0.10), Vector3(0.0, 45.0, 0.0), 4)
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.024, 0.03, 0.30, Vector3(0.0, 5.02, -0.10), Vector3.ZERO, 5)
	BuildingVisualKit.pennant(root, "TurretFlag", Vector3(0.0, 5.10, -0.10), 0.38, 0.19, 1.0)
	for side: float in [-1.0, 1.0]:
		BuildingVisualKit.window(root, Vector3(side * 1.225, 1.12, -0.10), 0.34, 0.46, side * 90.0, true, &"wood_dark", "FlankWindow")
	BuildingVisualKit.window(root, Vector3(1.215, 2.62, 0.14), 0.36, 0.48, 90.0, true, &"wood_dark", "SideWindow")
	# Crossed swords over a blue roundel on the upper front.
	var emblem := PlaceholderPalette.group(root, "CrossedSwords", Vector3(0.0, 2.60, 0.97))
	PlaceholderPalette.cylinder(emblem, &"team_blue", 0.40, 0.40, 0.08, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 12)
	PlaceholderPalette.torus(emblem, &"gold", 0.36, 0.44, Vector3(0.0, 0.0, 0.04), Vector3(90.0, 0.0, 0.0), 12, 4)
	for blade_side: float in [-1.0, 1.0]:
		var blade := PlaceholderPalette.group(emblem, "Sword", Vector3(0.0, 0.0, 0.075), Vector3(0.0, 0.0, blade_side * 38.0))
		PlaceholderPalette.box(blade, &"steel_light", Vector3(0.11, 0.74, 0.045), Vector3(0.0, 0.18, 0.0))
		PlaceholderPalette.prism(blade, &"steel_light", Vector3(0.11, 0.18, 0.045), Vector3(0.0, 0.64, 0.0))
		PlaceholderPalette.box(blade, &"gold", Vector3(0.32, 0.075, 0.07), Vector3(0.0, -0.21, 0.0))
	PlaceholderPalette.sphere(emblem, &"gold_bright", 0.07, 0.12, Vector3(0.0, 0.0, 0.06), Vector3.ZERO, 6, 3)
	BuildingVisualKit.banner(root, "BannerLeft", Vector3(-0.92, 2.54, 0.99), 0.30, 0.78)
	BuildingVisualKit.banner(root, "BannerRight", Vector3(0.92, 2.54, 0.99), 0.30, 0.78)
	# Double oak gate with dressed stone surround, iron bands and gold ring pulls.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.22, 1.44, 0.26), Vector3(side * 0.52, 1.00, 0.94))
		PlaceholderPalette.box(root, &"wood", Vector3(0.34, 1.26, 0.11), Vector3(side * 0.195, 0.96, 0.985))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.35, 0.075, 0.03), Vector3(side * 0.195, 1.24, 1.05))
		PlaceholderPalette.torus(root, &"gold", 0.045, 0.082, Vector3(side * 0.09, 0.99, 1.065), Vector3(90.0, 0.0, 0.0), 8, 4)
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.28, 0.22, 0.28), Vector3(0.0, 1.77, 0.94))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.24, 0.26, 0.30), Vector3(0.0, 1.78, 0.95))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.82, 1.36, 0.08), Vector3(0.0, 0.96, 0.955))
	# Stone steps with low cheek walls and two fire bowls on top.
	PlaceholderPalette.box(root, &"stone", Vector3(1.42, 0.16, 0.28), Vector3(0.0, 0.08, 1.14))
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.42, 0.14, 0.20), Vector3(0.0, 0.20, 1.04))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.18, 0.38, 0.46), Vector3(side * 0.78, 0.19, 1.04))
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.22, 0.06, 0.50), Vector3(side * 0.78, 0.40, 1.04))
		BuildingVisualKit.brazier(root, Vector3(side * 0.78, 0.42, 1.04), 0.68)
	# Wall-mounted notice board left of the gate and an armour display right of it.
	var board := PlaceholderPalette.group(root, "NoticeBoard", Vector3(-0.86, 1.34, 1.00))
	PlaceholderPalette.box(board, &"wood_dark", Vector3(0.52, 0.58, 0.06), Vector3.ZERO)
	PlaceholderPalette.box(board, &"plank_light", Vector3(0.44, 0.50, 0.065), Vector3(0.0, 0.0, 0.005))
	PlaceholderPalette.box(board, &"wood_dark", Vector3(0.58, 0.07, 0.11), Vector3(0.0, 0.32, 0.01))
	PlaceholderPalette.box(board, &"cloth_cream", Vector3(0.17, 0.24, 0.03), Vector3(-0.11, 0.03, 0.05), Vector3(0.0, 0.0, 5.0))
	PlaceholderPalette.box(board, &"canvas", Vector3(0.16, 0.20, 0.03), Vector3(0.10, 0.06, 0.05), Vector3(0.0, 0.0, -6.0))
	var rack := PlaceholderPalette.group(root, "ArmorRack", Vector3(0.86, 1.42, 1.03))
	PlaceholderPalette.box(rack, &"wood", Vector3(0.58, 0.075, 0.08), Vector3(0.0, 0.24, -0.02))
	PlaceholderPalette.box(rack, &"steel", Vector3(0.36, 0.40, 0.18), Vector3(0.0, 0.0, 0.02))
	PlaceholderPalette.box(rack, &"gold", Vector3(0.37, 0.065, 0.20), Vector3(0.0, -0.17, 0.02))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(rack, &"steel_light", 0.105, 0.18, Vector3(side * 0.22, 0.14, 0.02), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(rack, &"steel", 0.135, 0.27, Vector3(0.0, 0.40, 0.03), Vector3.ZERO, 7, 3)
	PlaceholderPalette.prism(rack, &"team_blue", Vector3(0.075, 0.20, 0.16), Vector3(0.0, 0.59, 0.0))
	PlaceholderPalette.cylinder(rack, &"team_blue", 0.15, 0.15, 0.06, Vector3(0.0, -0.36, 0.02), Vector3(90.0, 0.0, 0.0), 10)
	PlaceholderPalette.torus(rack, &"gold", 0.13, 0.18, Vector3(0.0, -0.36, 0.03), Vector3(90.0, 0.0, 0.0), 10, 4)
	return root
