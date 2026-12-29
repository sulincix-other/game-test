class_name BuildingCoreHallFactory
extends RefCounted
## Core settlement models: town center, campfire, barracks, archery range,
## stable, workshop, resource camp, blacksmith and healing shrine.
## Primitive-only, grounded at y=0 with the front facing +Z and every part
## inside the footprint envelope.

## Signature palettes for Town Center and Resource Camp. Retinted after the
## model (and its baked props) is assembled so every helper-generated part
## shares the same distinct look without mutating shared palette materials.
const TOWN_CENTER_PALETTE_MAP: Dictionary = {
	&"plaster": &"tc_plaster_sand",
	&"plaster_dark": &"tc_gable_earth",
	&"stone": &"tc_stone_wall",
	&"stone_light": &"tc_stone_trim",
	&"stone_dark": &"tc_stone_dark",
	&"roof_red": &"tc_roof_terracotta",
	&"roof_rust": &"tc_roof_tile_dark",
	&"roof_slate": &"tc_roof_slate",
	&"wood_dark": &"tc_timber_umber",
	&"wood": &"tc_timber_warm",
	&"wood_light": &"tc_timber_light",
}
const RESOURCE_CAMP_PALETTE_MAP: Dictionary = {
	&"canvas": &"rc_canvas",
	&"canvas_dark": &"rc_canvas_dark",
	&"moss": &"rc_moss_canvas",
	&"wood": &"rc_wood_light",
	&"wood_dark": &"rc_wood",
	&"wood_light": &"rc_wood_light",
	&"plank_light": &"rc_wood_light",
	&"cloth_brown": &"rc_leather",
	&"leather_dark": &"rc_leather_dark",
	&"cloth_cream": &"rc_linen",
	&"cloth_red": &"rc_rust_cloth",
	&"gold": &"rc_copper",
}

static func handles(key: StringName) -> bool:
	return key in [&"building.town_center", &"building.campfire", &"building.barracks", &"building.archery_range", &"building.stable", &"building.workshop", &"building.resource_camp", &"building.blacksmith", &"building.healing_shrine"]

static func build(key: StringName) -> Node3D:
	match key:
		&"building.town_center":
			return build_town_center()
		&"building.campfire":
			return build_campfire()
		&"building.barracks":
			return build_barracks()
		&"building.archery_range":
			return build_archery_range()
		&"building.stable":
			return build_stable()
		&"building.workshop":
			return build_workshop()
		&"building.resource_camp":
			return build_resource_camp()
		&"building.blacksmith":
			return build_blacksmith()
		&"building.healing_shrine":
			return build_healing_shrine()
	return null

## Campfire: dark stone ring, teepee logs, tiered red/orange flame, bench logs,
## chopping block, firewood stack and a small team pennant.
static func build_campfire() -> Node3D:
	var root := BuildingCoreKit.new_root("CampfireBuildingModel")
	PlaceholderPalette.cylinder(root, &"soot", 0.50, 0.56, 0.07, Vector3(0.0, 0.035, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.cylinder(root, &"rock_dark", 0.40, 0.40, 0.045, Vector3(0.0, 0.085, 0.0), Vector3.ZERO, 10)
	for i: int in range(9):
		var a: float = TAU * float(i) / 9.0 + 0.2
		var rad: float = 0.66 + 0.03 * float(i % 2)
		var smat: StringName = &"rock_dark" if i % 3 == 0 else (&"stone_dark" if i % 3 == 1 else &"rock")
		PlaceholderPalette.sphere(root, smat, 0.21 - 0.02 * float(i % 3), 0.38, Vector3(sin(a) * rad, 0.15, cos(a) * rad), Vector3(0.0, float(i) * 31.0, 8.0), 6, 2)
	# Glowing ember chunks under the logs.
	for em: Vector4 in [Vector4(0.10, 0.11, 0.14, 0.13), Vector4(-0.16, 0.11, 0.02, 0.11), Vector4(0.05, 0.11, -0.16, 0.12), Vector4(-0.02, 0.12, 0.20, 0.09)]:
		PlaceholderPalette.sphere(root, &"ember_red", em.w, em.w * 1.1, Vector3(em.x, em.y, em.z), Vector3.ZERO, 6, 2)
	for i: int in range(5):
		var la: float = TAU * float(i) / 5.0 + 0.35
		BuildingCoreKit.add_teepee_log(root, Vector3(sin(la) * 0.46, 0.06, cos(la) * 0.46), rad_to_deg(la), 36.0 + 3.0 * float(i % 2), 1.02, 0.078)
	# Tiered flame: red outer tongues, orange mid, small orange core, drifting sparks.
	PlaceholderPalette.prism(root, &"crimson", Vector3(0.48, 0.66, 0.48), Vector3(0.0, 0.56, 0.0), Vector3(0.0, 18.0, 4.0))
	PlaceholderPalette.prism(root, &"crimson", Vector3(0.25, 0.48, 0.25), Vector3(0.21, 0.54, 0.12), Vector3(0.0, 40.0, -14.0))
	PlaceholderPalette.prism(root, &"crimson", Vector3(0.23, 0.44, 0.23), Vector3(-0.20, 0.52, -0.10), Vector3(6.0, 62.0, 12.0))
	PlaceholderPalette.prism(root, &"flame_red", Vector3(0.30, 0.48, 0.30), Vector3(0.0, 0.62, 0.04), Vector3(0.0, 30.0, 0.0))
	PlaceholderPalette.prism(root, &"flame_orange", Vector3(0.15, 0.28, 0.15), Vector3(-0.02, 0.66, 0.0), Vector3(0.0, 12.0, 8.0))
	for sp: Vector4 in [Vector4(0.12, 0.92, 0.08, 0.028), Vector4(-0.08, 1.00, 0.03, 0.024), Vector4(0.03, 1.09, -0.04, 0.020)]:
		PlaceholderPalette.sphere(root, &"gold_bright", sp.w, sp.w * 1.6, Vector3(sp.x, sp.y, sp.z), Vector3.ZERO, 5, 2)
	# Chopping block with a leaning axe (right front).
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.27, 0.30, 0.38, Vector3(1.18, 0.19, 0.78), Vector3.ZERO, 9)
	PlaceholderPalette.cylinder(root, &"wood_light", 0.24, 0.24, 0.04, Vector3(1.18, 0.39, 0.78), Vector3.ZERO, 9)
	BuildingCoreKit.add_beam(root, &"wood_light", Vector3(1.20, 0.44, 0.78), Vector3(1.42, 0.92, 0.64), 0.055)
	PlaceholderPalette.box(root, &"steel", Vector3(0.07, 0.22, 0.24), Vector3(1.37, 0.82, 0.69), Vector3(18.0, -28.0, -24.0))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.03, 0.17, 0.20), Vector3(1.34, 0.82, 0.72), Vector3(18.0, -28.0, -24.0))
	# Firewood stack (left rear).
	for row: int in range(2):
		for col: int in range(3 - row):
			var fx: float = -1.16 + 0.21 * float(col) + 0.105 * float(row)
			var fy: float = 0.12 + 0.20 * float(row)
			PlaceholderPalette.cylinder(root, &"bark", 0.105, 0.10, 0.92, Vector3(fx, fy, -0.42), Vector3(90.0 + 2.0 * float(col), 0.0, 0.0), 7)
			PlaceholderPalette.cylinder(root, &"log_end", 0.095, 0.095, 0.04, Vector3(fx, fy, -0.42 + 0.465), Vector3(90.0 + 2.0 * float(col), 0.0, 0.0), 7)
			PlaceholderPalette.cylinder(root, &"log_end", 0.095, 0.095, 0.04, Vector3(fx, fy, -0.42 - 0.465), Vector3(90.0 + 2.0 * float(col), 0.0, 0.0), 7)
	# Bench logs flanking the fire (front and left).
	PlaceholderPalette.cylinder(root, &"bark", 0.155, 0.155, 1.30, Vector3(0.02, 0.155, 1.26), Vector3(0.0, 0.0, 90.0), 8)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.cylinder(root, &"log_end", 0.145, 0.145, 0.045, Vector3(0.02 + side * 0.655, 0.155, 1.26), Vector3(0.0, 0.0, 90.0), 8)
	PlaceholderPalette.cylinder(root, &"bark", 0.15, 0.15, 1.08, Vector3(-1.24, 0.15, 0.30), Vector3(90.0, 0.0, 0.0), 8)
	PlaceholderPalette.cylinder(root, &"log_end", 0.14, 0.14, 0.045, Vector3(-1.24, 0.15, 0.845), Vector3(90.0, 0.0, 0.0), 8)
	# Team pennant, extra ring stones and grass tufts.
	BuildingCoreKit.add_flag(root, Vector3(-1.36, 0.0, 1.06), 1.38, 0.56, 0.34, 0.0, &"diamond")
	PlaceholderPalette.sphere(root, &"gold", 0.055, 0.11, Vector3(-1.36, 1.42, 1.06), Vector3.ZERO, 6, 2)
	for tuft: Vector3 in [Vector3(0.92, 0.10, -1.12), Vector3(-0.30, 0.09, -1.24), Vector3(1.30, 0.09, -0.20), Vector3(-1.46, 0.09, -0.62)]:
		PlaceholderPalette.sphere(root, &"leaf_dark", 0.10, 0.15, tuft, Vector3.ZERO, 5, 2)
		PlaceholderPalette.sphere(root, &"forest_dark", 0.075, 0.12, tuft + Vector3(0.07, 0.05, 0.02), Vector3.ZERO, 5, 2)
	return root

## Barracks: stone ground floor, half-timbered upper storey, twin slate gables,
## gabled gatehouse with team shield crest, leaning sword banners, dummy and rack.
static func build_barracks() -> Node3D:
	var root := BuildingCoreKit.new_root("BarracksBuildingModel")
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.92, 0.26, 2.40), Vector3(0.0, 0.13, 0.0))
	PlaceholderPalette.box(root, &"rock", Vector3(2.64, 1.36, 2.14), Vector3(0.0, 0.94, 0.0))
	# Plinth mortar lines and belt course.
	for my: float in [0.62, 1.02, 1.42]:
		PlaceholderPalette.box(root, &"stone_dark", Vector3(2.0, 0.035, 0.02), Vector3(0.0, my, 1.075))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(2.86, 0.14, 2.34), Vector3(0.0, 1.62, 0.0))
	PlaceholderPalette.box(root, &"plank", Vector3(2.70, 1.10, 2.20), Vector3(0.0, 2.24, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(2.86, 0.10, 2.36), Vector3(0.0, 2.84, 0.0))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			PlaceholderPalette.box(root, &"wood_dark", Vector3(0.14, 1.10, 0.14), Vector3(sx * 1.34, 2.24, sz * 1.10))
	# Half-timber studs, braces and lit windows on the upper storey.
	for wx: float in [-0.68, 0.68]:
		BuildingCoreKit.add_window_lite(root, Vector3(wx, 2.26, 1.115), 0.36, 0.46)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.07, 1.06, 0.05), Vector3(0.0, 2.24, 1.125))
	for sx: float in [-1.0, 1.0]:
		BuildingCoreKit.add_beam(root, &"wood_dark", Vector3(sx * 1.28, 2.72, 1.14), Vector3(sx * 0.94, 2.30, 1.14), 0.065)
		BuildingCoreKit.add_beam(root, &"wood_dark", Vector3(sx * 1.28, 2.30, 1.14), Vector3(sx * 0.94, 2.72, 1.14), 0.065)
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.05, 1.06, 0.07), Vector3(sx * 1.355, 2.24, 0.62))
	# Twin slate gables with plaster infill, king posts and blue roundels.
	for bay: float in [-0.68, 0.68]:
		BuildingCoreKit.add_gable_roof(root, Vector3(bay, 2.88, 0.0), 1.54, 0.94, 2.46, 0.0, &"roof_slate", &"wood_dark", &"roof_teal", 1, 0.10, false)
		for zs: float in [1.0, -1.0]:
			PlaceholderPalette.prism(root, &"wood", Vector3(1.42, 0.88, 0.10), Vector3(bay, 3.32, zs * 1.19))
		PlaceholderPalette.cylinder(root, &"team_blue", 0.13, 0.13, 0.05, Vector3(bay, 3.26, 1.26), Vector3(90.0, 0.0, 0.0), 10)
		PlaceholderPalette.torus(root, &"gold", 0.10, 0.145, Vector3(bay, 3.26, 1.265), Vector3(90.0, 0.0, 0.0), 10, 4)
	# Gatehouse porch: stone steps, two pillars, red gable and shield crest.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.70, 0.22, 0.46), Vector3(0.0, 0.21, 1.28))
	PlaceholderPalette.box(root, &"stone", Vector3(1.50, 0.10, 0.22), Vector3(0.0, 0.05, 1.38))
	for sx: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.34, 0.16, 0.34), Vector3(sx * 0.54, 0.40, 1.36))
		PlaceholderPalette.box(root, &"rock", Vector3(0.24, 1.54, 0.24), Vector3(sx * 0.54, 1.25, 1.36))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.32, 0.11, 0.32), Vector3(sx * 0.54, 1.88, 1.36))
	BuildingCoreKit.add_gable_roof(root, Vector3(0.0, 1.98, 1.10), 1.66, 0.50, 0.58, 0.0, &"roof_red", &"wood_dark", &"roof_rust", 0, 0.09, false)
	PlaceholderPalette.prism(root, &"plank", Vector3(1.50, 0.45, 0.08), Vector3(0.0, 2.22, 1.43))
	BuildingCoreKit.add_shield(root, Vector3(0.0, 2.24, 1.44), 0.23, 0.0, &"team_blue", &"cross")
	# Timber double door with stone surround, iron straps and gold ring pulls.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.82, 1.26, 0.10), Vector3(0.0, 0.95, 1.09))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.15, 1.38, 0.15), Vector3(side * 0.50, 0.95, 1.10))
		PlaceholderPalette.box(root, &"wood", Vector3(0.045, 1.18, 0.04), Vector3(side * 0.14, 0.95, 1.145))
		PlaceholderPalette.torus(root, &"gold_bright", 0.045, 0.075, Vector3(side * 0.10, 0.96, 1.155), Vector3(90.0, 0.0, 0.0), 8, 4)
	for sy: float in [0.62, 1.02, 1.40]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.76, 0.07, 0.05), Vector3(0.0, sy, 1.15))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.22, 0.16, 0.20), Vector3(0.0, 1.65, 1.10))
	# Wall torches and blue shields on the ground floor.
	for side: float in [-1.0, 1.0]:
		BuildingCoreKit.add_torch(root, Vector3(side * 0.86, 1.40, 1.11), 0.0, 0.80)
		BuildingCoreKit.add_shield(root, Vector3(side * 0.86, 0.84, 1.11), 0.165, 0.0, &"team_blue")
	# Leaning sword banners flanking the porch.
	BuildingCoreKit.add_banner_pole(root, Vector3(-0.92, 0.0, 1.32), 2.00, 0.42, 0.82, 0.0, &"sword", 7.0, 0.0)
	# Stone chimney with cap and smoke at the rear right.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.40, 1.86, 0.40), Vector3(1.02, 3.04, -0.80))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.50, 0.11, 0.50), Vector3(1.02, 3.95, -0.80))
	PlaceholderPalette.box(root, &"soot", Vector3(0.26, 0.06, 0.26), Vector3(1.02, 4.02, -0.80))
	# Training dummy (right front).
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.14, 0.18, 0.10, Vector3(1.20, 0.05, 0.95), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.05, 0.06, 1.46, Vector3(1.20, 0.73, 0.95), Vector3.ZERO, 7)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.62, 0.08, 0.08), Vector3(1.20, 1.18, 0.95))
	PlaceholderPalette.cylinder(root, &"cloth_brown", 0.18, 0.20, 0.48, Vector3(1.20, 1.02, 0.95), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"target_red", 0.19, 0.19, 0.06, Vector3(1.20, 1.06, 0.95), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"target_cream", 0.10, 0.10, 0.065, Vector3(1.20, 1.06, 0.95), Vector3.ZERO, 8)
	PlaceholderPalette.sphere(root, &"canvas_dark", 0.105, 0.20, Vector3(1.20, 1.42, 0.95), Vector3.ZERO, 6, 3)
	# Weapon rack against the right wall (faces +X).
	var rack := PlaceholderPalette.group(root, "WeaponRack", Vector3(1.29, 0.0, -0.40), Vector3(0.0, 90.0, 0.0))
	for sx: float in [-0.36, 0.36]:
		PlaceholderPalette.box(rack, &"wood_dark", Vector3(0.07, 0.86, 0.07), Vector3(sx, 0.43, 0.0))
		PlaceholderPalette.box(rack, &"wood_dark", Vector3(0.10, 0.08, 0.34), Vector3(sx, 0.04, 0.0))
	for ry: float in [0.30, 0.70]:
		PlaceholderPalette.box(rack, &"wood_light", Vector3(0.86, 0.08, 0.07), Vector3(0.0, ry, 0.07))
	PlaceholderPalette.cylinder(rack, &"wood_light", 0.026, 0.03, 1.56, Vector3(-0.20, 0.78, 0.07), Vector3(8.0, 0.0, 0.0), 5)
	PlaceholderPalette.prism(rack, &"steel_light", Vector3(0.11, 0.26, 0.06), Vector3(-0.20, 1.61, -0.045), Vector3(8.0, 0.0, 0.0))
	PlaceholderPalette.box(rack, &"steel_light", Vector3(0.08, 0.62, 0.035), Vector3(0.06, 0.86, 0.15))
	PlaceholderPalette.box(rack, &"gold", Vector3(0.22, 0.055, 0.055), Vector3(0.06, 0.55, 0.15))
	BuildingCoreKit.add_shield(rack, Vector3(0.27, 0.52, 0.13), 0.15, 0.0, &"team_blue")
	# Brazier left front, rain barrel rear left, ivy and tufts.
	BuildingCoreKit.add_fire_bowl(root, Vector3(-1.28, 0.0, 0.95), 0.62, true)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(root, &"forest_dark", 0.14, 0.22, Vector3(side * 1.30, 0.30, 0.98), Vector3.ZERO, 6, 2)
	return root

## Workshop: stone-and-timber engineering hall with twin bronze cogwheels driven
## on the front wall, gable gear crest, hoist jib with hanging crate, forge chimney.
static func build_workshop() -> Node3D:
	var root := BuildingCoreKit.new_root("WorkshopBuildingModel")
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.90, 0.24, 2.50), Vector3(0.0, 0.12, 0.0))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.50, 1.36, 2.00), Vector3(0.0, 0.92, -0.08))
	for my: float in [0.74, 1.18]:
		PlaceholderPalette.box(root, &"stone_dark", Vector3(2.1, 0.035, 0.02), Vector3(0.0, my, 0.925))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(2.82, 0.14, 2.34), Vector3(0.0, 1.60, -0.06))
	PlaceholderPalette.box(root, &"plank", Vector3(2.66, 1.06, 2.20), Vector3(0.0, 2.13, -0.06))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(2.80, 0.10, 2.34), Vector3(0.0, 2.71, -0.06))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			PlaceholderPalette.box(root, &"wood_dark", Vector3(0.14, 1.06, 0.14), Vector3(sx * 1.32, 2.13, -0.06 + sz * 1.10))
	# Slate-teal gable roof, plank gable infill and bronze gear crest.
	BuildingCoreKit.add_gable_roof(root, Vector3(0.0, 2.76, -0.06), 2.68, 0.98, 2.50, 0.0, &"roof_teal", &"wood_dark", &"roof_slate", 2, 0.10, false)
	PlaceholderPalette.prism(root, &"plank", Vector3(2.50, 0.92, 0.10), Vector3(0.0, 3.22, 1.06))
	BuildingCoreKit.add_beam(root, &"wood_dark", Vector3(-1.10, 2.82, 1.125), Vector3(-0.44, 3.34, 1.125), 0.07)
	BuildingCoreKit.add_beam(root, &"wood_dark", Vector3(1.10, 2.82, 1.125), Vector3(0.44, 3.34, 1.125), 0.07)
	BuildingCoreKit.add_cogwheel(root, Vector3(0.0, 3.22, 1.13), 0.30, 8, 0.08, &"bronze", &"iron_dark", 0.0, 4)
	# Front upper windows and studs; hanging gear banner on the left.
	BuildingCoreKit.add_window_lite(root, Vector3(0.78, 2.14, 1.06), 0.36, 0.44)
	for pxs: float in [-0.30, 0.0, 0.30]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.07, 1.02, 0.05), Vector3(pxs, 2.13, 1.065))
	for side: float in [-1.0, 1.0]:
		BuildingCoreKit.add_beam(root, &"wood_dark", Vector3(side * 1.26, 2.62, 1.08), Vector3(side * 1.02, 2.02, 1.08), 0.065)
	BuildingCoreKit.add_hanging_banner(root, Vector3(-0.72, 2.62, 1.09), 0.44, 0.80, 0.0, &"gear")
	# Front door (left) with stone steps, timber lintel and blue roundel.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.72, 1.22, 0.10), Vector3(-0.74, 0.87, 0.95))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.14, 1.34, 0.14), Vector3(-0.74 + side * 0.44, 0.86, 0.95))
		PlaceholderPalette.box(root, &"wood", Vector3(0.05, 1.14, 0.04), Vector3(-0.74 + side * 0.12, 0.87, 1.005))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.56, 0.07, 0.05), Vector3(-0.74, 0.56 + side * 0.36, 1.01))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.06, 0.15, 0.18), Vector3(-0.74, 1.54, 0.96))
	PlaceholderPalette.box(root, &"stone", Vector3(1.06, 0.12, 0.34), Vector3(-0.74, 0.06, 1.02))
	PlaceholderPalette.torus(root, &"gold_bright", 0.045, 0.075, Vector3(-0.56, 0.88, 1.015), Vector3(90.0, 0.0, 0.0), 8, 4)
	PlaceholderPalette.cylinder(root, &"team_blue", 0.13, 0.13, 0.05, Vector3(-0.74, 1.74, 0.94), Vector3(90.0, 0.0, 0.0), 10)
	PlaceholderPalette.torus(root, &"gold", 0.10, 0.145, Vector3(-0.74, 1.74, 0.945), Vector3(90.0, 0.0, 0.0), 10, 4)
	# Twin bronze cogwheels mounted prominently on the right front wall.
	BuildingCoreKit.add_cogwheel(root, Vector3(0.94, 0.98, 0.99), 0.42, 10, 0.12, &"bronze", &"iron_dark", 0.0, 4)
	BuildingCoreKit.add_cogwheel(root, Vector3(0.39, 1.30, 0.99), 0.16, 6, 0.10, &"iron_dark", &"bronze", 0.0, 2)
	BuildingCoreKit.add_shield(root, Vector3(1.39, 2.16, 0.22), 0.19, 90.0, &"team_blue")
	# Forge chimney with cap and smoke (rear left).
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.48, 2.24, 0.48), Vector3(-0.96, 2.60, -0.86))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.60, 0.11, 0.60), Vector3(-0.96, 3.70, -0.86))
	PlaceholderPalette.box(root, &"soot", Vector3(0.30, 0.06, 0.30), Vector3(-0.96, 3.77, -0.86))
	# Hoist jib on the left flank with pulley, rope and hanging supply crate.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.30, 0.20, 0.30), Vector3(-1.40, 0.10, 0.84))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.13, 2.70, 0.13), Vector3(-1.40, 1.45, 0.84))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.11, 0.11, 0.66), Vector3(-1.40, 2.66, 1.12))
	BuildingCoreKit.add_beam(root, &"wood", Vector3(-1.40, 2.18, 0.84), Vector3(-1.40, 2.60, 1.32), 0.08)
	PlaceholderPalette.cylinder(root, &"gold", 0.085, 0.085, 0.07, Vector3(-1.40, 2.56, 1.38), Vector3(0.0, 0.0, 90.0), 8)
	PlaceholderPalette.cylinder(root, &"rope", 0.022, 0.022, 1.96, Vector3(-1.40, 1.56, 1.38), Vector3.ZERO, 5)
	BuildingCoreKit.add_crate_lite(root, Vector3(-1.40, 0.22, 1.38), 0.34, 12.0)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.35, 0.07, 0.35), Vector3(-1.40, 0.63, 1.38), Vector3(0.0, 12.0, 0.0))
	# Grindstone on trestle (right front).
	PlaceholderPalette.cylinder(root, &"rock_dark", 0.25, 0.25, 0.10, Vector3(1.16, 0.64, 1.34), Vector3(90.0, 0.0, 0.0), 12)
	PlaceholderPalette.cylinder(root, &"bronze", 0.25, 0.25, 0.03, Vector3(1.16, 0.64, 1.34), Vector3(90.0, 0.0, 0.0), 12)
	PlaceholderPalette.cylinder(root, &"wood_light", 0.04, 0.04, 0.62, Vector3(1.16, 0.64, 1.34), Vector3(0.0, 0.0, 90.0), 6)
	for lx: float in [0.96, 1.36]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.08, 0.62, 0.14), Vector3(lx, 0.31, 1.34))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 0.08, 0.44), Vector3(lx, 0.04, 1.34))
	PlaceholderPalette.box(root, &"wood", Vector3(0.46, 0.07, 0.10), Vector3(1.16, 0.20, 1.34))
	# Tool board on the right side wall, plank stack and barrel.
	var tools := PlaceholderPalette.group(root, "ToolBoard", Vector3(1.275, 1.02, -0.44), Vector3(0.0, 90.0, 0.0))
	PlaceholderPalette.box(tools, &"wood", Vector3(0.72, 0.56, 0.05), Vector3.ZERO)
	PlaceholderPalette.box(tools, &"wood_light", Vector3(0.045, 0.32, 0.04), Vector3(-0.22, 0.04, 0.05))
	PlaceholderPalette.box(tools, &"iron_dark", Vector3(0.16, 0.08, 0.07), Vector3(-0.22, 0.19, 0.05))
	PlaceholderPalette.box(tools, &"iron_dark", Vector3(0.035, 0.34, 0.04), Vector3(-0.04, 0.02, 0.05), Vector3(0.0, 0.0, 8.0))
	PlaceholderPalette.box(tools, &"iron_dark", Vector3(0.035, 0.34, 0.04), Vector3(0.04, 0.02, 0.05), Vector3(0.0, 0.0, -8.0))
	PlaceholderPalette.box(tools, &"steel", Vector3(0.07, 0.34, 0.03), Vector3(0.22, 0.02, 0.05))
	PlaceholderPalette.box(tools, &"wood_dark", Vector3(0.12, 0.10, 0.06), Vector3(0.22, 0.20, 0.05))
	for pi: int in range(3):
		PlaceholderPalette.box(root, &"plank" if pi % 2 == 0 else &"plank_light", Vector3(1.04, 0.08, 0.24), Vector3(-0.86 + 0.04 * float(pi % 2), 0.04 + 0.082 * float(pi), -1.33))
	BuildingCoreKit.add_barrel(root, Vector3(1.40, 0.0, -1.04), 0.18, 0.46)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(root, &"moss", 0.15, 0.24, Vector3(side * 1.38, 0.26, 0.30), Vector3.ZERO, 6, 2)
		PlaceholderPalette.sphere(root, &"leaf_dark", 0.11, 0.18, Vector3(side * 1.44, 0.46, 0.20), Vector3.ZERO, 5, 2)
	return root

## Archery Range: open-front timber shelter with red gable roof, crossed-arrow
## crest, bow wall, arrow table, two standing targets, bales and blue banner.
static func build_archery_range() -> Node3D:
	var root := BuildingCoreKit.new_root("ArcheryRangeBuildingModel")
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.50, 0.16, 1.34), Vector3(0.0, 0.08, -0.70))
	PlaceholderPalette.box(root, &"plank", Vector3(2.30, 1.52, 0.10), Vector3(0.0, 0.98, -1.28))
	for ry: float in [0.42, 0.98, 1.54]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(2.34, 0.09, 0.06), Vector3(0.0, ry, -1.22))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.26, -0.12]:
			PlaceholderPalette.box(root, &"stone_dark", Vector3(0.26, 0.12, 0.26), Vector3(sx * 1.12, 0.06, sz))
			PlaceholderPalette.box(root, &"wood_dark", Vector3(0.13, 2.02, 0.13), Vector3(sx * 1.12, 1.10, sz))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.12, 0.12, 1.34), Vector3(sx * 1.12, 2.08, -0.69))
		BuildingCoreKit.add_beam(root, &"wood", Vector3(sx * 1.12, 1.62, -1.24), Vector3(sx * 0.86, 2.06, -1.24), 0.08)
		BuildingCoreKit.add_beam(root, &"wood", Vector3(sx * 1.12, 1.62, -0.14), Vector3(sx * 0.86, 2.06, -0.14), 0.08)
	PlaceholderPalette.box(root, &"wood", Vector3(2.26, 0.09, 0.11), Vector3(0.0, 2.10, -0.12))
	# Low rail along the right flank only so the left lane stays open.
	for ry2: float in [0.52, 0.94]:
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.07, 0.07, 1.06), Vector3(1.12, ry2, -0.69))
	BuildingCoreKit.add_gable_roof(root, Vector3(0.0, 2.14, -0.64), 2.58, 0.92, 1.38, 0.0, &"roof_red", &"wood_dark", &"roof_rust", 2, 0.09, true)
	PlaceholderPalette.prism(root, &"wood", Vector3(2.42, 0.86, 0.09), Vector3(0.0, 2.59, -0.04))
	BuildingCoreKit.add_beam(root, &"wood_dark", Vector3(-1.12, 2.18, 0.0), Vector3(-0.46, 2.72, 0.0), 0.07)
	BuildingCoreKit.add_beam(root, &"wood_dark", Vector3(1.12, 2.18, 0.0), Vector3(0.46, 2.72, 0.0), 0.07)
	# Crossed-arrow team roundel on the gable.
	var crest := PlaceholderPalette.group(root, "Crest", Vector3(0.0, 2.60, 0.01))
	PlaceholderPalette.cylinder(crest, &"wood_dark", 0.27, 0.27, 0.07, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 12)
	PlaceholderPalette.cylinder(crest, &"team_blue", 0.23, 0.23, 0.06, Vector3(0.0, 0.0, 0.03), Vector3(90.0, 0.0, 0.0), 12)
	PlaceholderPalette.torus(crest, &"gold", 0.185, 0.255, Vector3(0.0, 0.0, 0.04), Vector3(90.0, 0.0, 0.0), 12, 4)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(crest, &"wood_light", Vector3(0.035, 0.42, 0.035), Vector3(side * 0.075, 0.0, 0.07), Vector3(0.0, 0.0, side * 34.0))
		PlaceholderPalette.prism(crest, &"gold_bright", Vector3(0.10, 0.15, 0.05), Vector3(side * 0.19, 0.125, 0.07), Vector3(0.0, 0.0, side * -34.0))
		PlaceholderPalette.box(crest, &"cloth_cream", Vector3(0.07, 0.10, 0.04), Vector3(side * 0.055, -0.155, 0.07), Vector3(0.0, 0.0, side * 34.0))
	# Bows and quiver rack on the back wall.
	for bi: int in range(2):
		var bx: float = -0.78 + 0.42 * float(bi)
		var bg := PlaceholderPalette.group(root, "WallBow", Vector3(bx, 1.26 + 0.04 * float(bi), -1.19), Vector3(0.0, 0.0, 14.0 if bi == 0 else -12.0))
		PlaceholderPalette.box(bg, &"wood_light", Vector3(0.05, 0.36, 0.05), Vector3(0.0, 0.27, 0.0), Vector3(0.0, 0.0, -14.0))
		PlaceholderPalette.box(bg, &"wood_light", Vector3(0.05, 0.36, 0.05), Vector3(0.0, -0.27, 0.0), Vector3(0.0, 0.0, 14.0))
		PlaceholderPalette.box(bg, &"leather_dark", Vector3(0.075, 0.18, 0.07), Vector3.ZERO)
		PlaceholderPalette.box(bg, &"cloth_cream", Vector3(0.016, 0.86, 0.016), Vector3(0.155, 0.0, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.44, 0.08, 0.10), Vector3(0.16, 1.70, -1.21))
	for qi: int in range(3):
		PlaceholderPalette.cylinder(root, &"wood_light", 0.018, 0.018, 0.44, Vector3(0.02 + 0.13 * float(qi), 1.44, -1.19), Vector3.ZERO, 5)
		PlaceholderPalette.sphere(root, &"cloth_cream", 0.035, 0.08, Vector3(0.02 + 0.13 * float(qi), 1.64, -1.19), Vector3.ZERO, 5, 2)
	# Fletching table at back right with quivers of arrows.
	PlaceholderPalette.box(root, &"wood", Vector3(0.92, 0.09, 0.44), Vector3(0.68, 0.88, -0.94))
	for lx: float in [0.32, 1.04]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.09, 0.78, 0.38), Vector3(lx, 0.50, -0.94))
	for qx: float in [0.50, 0.80]:
		PlaceholderPalette.cylinder(root, &"leather_dark", 0.07, 0.06, 0.34, Vector3(qx, 1.09, -0.96), Vector3(0.0, 0.0, 6.0 if qx < 0.6 else -5.0), 8)
		PlaceholderPalette.cylinder(root, &"wood", 0.062, 0.062, 0.06, Vector3(qx, 1.25, -0.96), Vector3.ZERO, 8)
		for ai: int in range(3):
			var ao: float = (float(ai) - 1.0) * 0.045
			PlaceholderPalette.cylinder(root, &"wood_light", 0.014, 0.014, 0.46, Vector3(qx + ao, 1.42, -0.96 + ao * 0.5), Vector3(4.0 * float(ai - 1), 0.0, 6.0), 5)
			PlaceholderPalette.box(root, &"cloth_cream" if ai % 2 == 0 else &"team_blue_light", Vector3(0.055, 0.11, 0.03), Vector3(qx + ao, 1.62, -0.96 + ao * 0.5))
	# Straw bale under the shelter (left) and another out front with embedded arrows.
	PlaceholderPalette.box(root, &"hay", Vector3(0.74, 0.44, 0.50), Vector3(-0.72, 0.39, -0.46))
	for st: float in [-0.16, 0.16]:
		PlaceholderPalette.box(root, &"leather_dark", Vector3(0.05, 0.46, 0.52), Vector3(-0.72 + st, 0.39, -0.46))
	PlaceholderPalette.box(root, &"hay", Vector3(0.64, 0.42, 0.44), Vector3(1.04, 0.21, 0.78), Vector3(0.0, 10.0, 0.0))
	for st2: float in [-0.15, 0.15]:
		PlaceholderPalette.box(root, &"leather_dark", Vector3(0.05, 0.44, 0.46), Vector3(1.04 + st2, 0.21, 0.78), Vector3(0.0, 10.0, 0.0))
	for ai2: int in range(3):
		var ax: float = 0.86 + 0.17 * float(ai2)
		PlaceholderPalette.cylinder(root, &"wood_light", 0.016, 0.016, 0.52, Vector3(ax, 0.62, 0.76), Vector3(-24.0, 0.0, 10.0 - 8.0 * float(ai2)), 5)
		PlaceholderPalette.box(root, &"target_red" if ai2 % 2 == 0 else &"cloth_cream", Vector3(0.065, 0.12, 0.03), Vector3(ax - 0.085, 0.88 - 0.015 * float(ai2), 0.65), Vector3(-24.0, 0.0, 10.0 - 8.0 * float(ai2)))
	# Standing targets in the lane.
	StructureModelFactory._add_target(root, Vector3(-0.66, 0.0, 0.86))
	var far_target: Node3D = StructureModelFactory._add_target(root, Vector3(0.38, 0.0, 0.44), 0.0)
	far_target.scale = Vector3(0.86, 0.86, 0.86)
	# Hanging team banner on the front right post, lantern left, arrow barrel.
	BuildingCoreKit.add_hanging_banner(root, Vector3(1.10, 2.04, 0.06), 0.38, 0.74, 0.0, &"chevron")
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.06, 0.06, 0.24), Vector3(-1.12, 1.90, 0.06))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.05, 0.14, 0.05), Vector3(-1.12, 1.83, 0.16))
	PlaceholderPalette.box(root, &"window_glow", Vector3(0.12, 0.16, 0.12), Vector3(-1.12, 1.70, 0.16))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.16, 0.04, 0.16), Vector3(-1.12, 1.79, 0.16))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.16, 0.04, 0.16), Vector3(-1.12, 1.60, 0.16))
	BuildingCoreKit.add_barrel(root, Vector3(-1.24, 0.0, 0.40), 0.16, 0.42)
	for ai3: int in range(3):
		PlaceholderPalette.cylinder(root, &"wood_light", 0.016, 0.016, 0.62, Vector3(-1.24 + 0.05 * float(ai3 - 1), 0.64, 0.40), Vector3(-6.0, 0.0, -8.0 + 8.0 * float(ai3)), 5)
		PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.06, 0.12, 0.03), Vector3(-1.28 + 0.05 * float(ai3 - 1), 0.90, 0.36), Vector3(-6.0, 0.0, -8.0 + 8.0 * float(ai3)))
	for tuft: Vector3 in [Vector3(0.84, 0.05, 1.24), Vector3(-1.30, 0.05, 0.98), Vector3(-0.10, 0.05, -0.22)]:
		PlaceholderPalette.sphere(root, &"leaf_dark", 0.09, 0.14, tuft, Vector3.ZERO, 5, 2)
	return root

## Bay horse with dark mane, hooves and a team-blue caparison; faces +Z.
static func _add_horse(parent: Node3D, origin: Vector3) -> void:
	var h := PlaceholderPalette.group(parent, "Horse", origin)
	h.scale = Vector3(0.86, 0.86, 0.86)
	PlaceholderPalette.cylinder(h, &"horse_bay", 0.24, 0.25, 0.80, Vector3(0.0, 1.00, 0.0), Vector3(90.0, 0.0, 0.0), 10)
	PlaceholderPalette.sphere(h, &"horse_bay", 0.245, 0.46, Vector3(0.0, 1.00, 0.39), Vector3.ZERO, 8, 3)
	PlaceholderPalette.sphere(h, &"horse_bay", 0.255, 0.48, Vector3(0.0, 1.00, -0.39), Vector3.ZERO, 8, 3)
	PlaceholderPalette.box(h, &"horse_bay", Vector3(0.21, 0.50, 0.25), Vector3(0.0, 1.38, 0.42), Vector3(22.0, 0.0, 0.0))
	PlaceholderPalette.box(h, &"horse_bay", Vector3(0.19, 0.20, 0.36), Vector3(0.0, 1.62, 0.55), Vector3(8.0, 0.0, 0.0))
	PlaceholderPalette.box(h, &"horse_dark", Vector3(0.16, 0.14, 0.12), Vector3(0.0, 1.58, 0.73))
	PlaceholderPalette.box(h, &"hair_dark", Vector3(0.075, 0.56, 0.10), Vector3(0.0, 1.48, 0.33), Vector3(22.0, 0.0, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.prism(h, &"horse_bay", Vector3(0.09, 0.17, 0.07), Vector3(side * 0.075, 1.78, 0.47), Vector3(0.0, 0.0, side * -12.0))
		PlaceholderPalette.sphere(h, &"soot", 0.028, 0.05, Vector3(side * 0.10, 1.66, 0.58), Vector3.ZERO, 5, 2)
		for lz: float in [0.30, -0.30]:
			PlaceholderPalette.cylinder(h, &"horse_bay", 0.065, 0.058, 0.82, Vector3(side * 0.145, 0.51, lz), Vector3.ZERO, 7)
			PlaceholderPalette.cylinder(h, &"soot", 0.076, 0.076, 0.10, Vector3(side * 0.145, 0.05, lz), Vector3.ZERO, 7)
		PlaceholderPalette.box(h, &"team_blue", Vector3(0.05, 0.34, 0.58), Vector3(side * 0.255, 1.10, 0.0))
		PlaceholderPalette.box(h, &"gold", Vector3(0.058, 0.055, 0.60), Vector3(side * 0.255, 0.94, 0.0))
		PlaceholderPalette.box(h, &"team_blue_light", Vector3(0.058, 0.05, 0.42), Vector3(side * 0.257, 1.22, 0.0))
	PlaceholderPalette.box(h, &"team_blue", Vector3(0.53, 0.06, 0.58), Vector3(0.0, 1.26, 0.0))
	PlaceholderPalette.box(h, &"gold", Vector3(0.56, 0.05, 0.60), Vector3(0.0, 1.285, 0.0))
	PlaceholderPalette.box(h, &"leather_dark", Vector3(0.36, 0.11, 0.42), Vector3(0.0, 1.34, 0.0))
	PlaceholderPalette.box(h, &"leather_dark", Vector3(0.08, 0.22, 0.34), Vector3(0.0, 1.26, 0.0))
	PlaceholderPalette.box(h, &"cloth_cream", Vector3(0.45, 0.07, 0.20), Vector3(0.0, 1.10, 0.0))
	PlaceholderPalette.cylinder(h, &"hair_dark", 0.055, 0.085, 0.60, Vector3(0.0, 0.86, -0.56), Vector3(-24.0, 0.0, 0.0), 6)
	PlaceholderPalette.box(h, &"leather_dark", Vector3(0.225, 0.05, 0.26), Vector3(0.0, 1.32, 0.56), Vector3(22.0, 0.0, 0.0))

## Stable: green-gabled timber stall with bay horse in blue caparison, hay bale,
## rail paddock, water trough, feed bucket, lantern and team banner.
static func build_stable() -> Node3D:
	var root := BuildingCoreKit.new_root("StableBuildingModel")
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.92, 0.20, 1.70), Vector3(-0.62, 0.10, -0.72))
	PlaceholderPalette.box(root, &"plank", Vector3(1.70, 1.44, 0.09), Vector3(-0.64, 1.06, -1.44))
	for ry: float in [0.48, 1.04, 1.58]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(1.74, 0.09, 0.06), Vector3(-0.64, ry, -1.38))
	PlaceholderPalette.box(root, &"plank", Vector3(0.09, 1.44, 1.20), Vector3(-1.49, 1.06, -0.84))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.44, 0.08]:
			PlaceholderPalette.box(root, &"stone_dark", Vector3(0.26, 0.16, 0.26), Vector3(-0.64 + sx * 0.86, 0.08, sz))
			PlaceholderPalette.box(root, &"wood_dark", Vector3(0.13, 1.98, 0.13), Vector3(-0.64 + sx * 0.86, 1.15, sz))
		BuildingCoreKit.add_beam(root, &"wood", Vector3(-0.64 + sx * 0.86, 1.66, -1.40), Vector3(-0.64 + sx * 0.60, 2.12, -1.40), 0.08)
		BuildingCoreKit.add_beam(root, &"wood", Vector3(-0.64 + sx * 0.86, 1.66, 0.04), Vector3(-0.64 + sx * 0.60, 2.12, 0.04), 0.08)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.86, 0.12, 0.12), Vector3(-0.64, 2.14, 0.08))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.86, 0.12, 0.12), Vector3(-0.64, 2.14, -1.44))
	BuildingCoreKit.add_gable_roof(root, Vector3(-0.60, 2.18, -0.56), 1.90, 0.92, 1.90, 0.0, &"roof_green", &"wood_dark", &"roof_rust", 2, 0.09, true)
	PlaceholderPalette.prism(root, &"plank", Vector3(1.80, 0.86, 0.09), Vector3(-0.62, 2.61, 0.34))
	BuildingCoreKit.add_beam(root, &"wood_dark", Vector3(-1.42, 2.22, 0.39), Vector3(-0.86, 2.70, 0.39), 0.07)
	BuildingCoreKit.add_beam(root, &"wood_dark", Vector3(0.18, 2.22, 0.39), Vector3(-0.38, 2.70, 0.39), 0.07)
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.20, 0.20, 0.06, Vector3(-0.62, 2.60, 0.40), Vector3(90.0, 0.0, 0.0), 10)
	PlaceholderPalette.cylinder(root, &"team_blue", 0.165, 0.165, 0.06, Vector3(-0.62, 2.60, 0.43), Vector3(90.0, 0.0, 0.0), 10)
	PlaceholderPalette.torus(root, &"gold", 0.09, 0.155, Vector3(-0.62, 2.58, 0.44), Vector3(90.0, 0.0, 0.0), 10, 4)
	# Stall floor hay, divider post and stall opening rails.
	PlaceholderPalette.box(root, &"hay", Vector3(1.58, 0.14, 1.34), Vector3(-0.64, 0.27, -0.76))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.11, 1.94, 0.11), Vector3(-0.16, 1.13, 0.08))
	PlaceholderPalette.box(root, &"wood", Vector3(0.74, 0.09, 0.07), Vector3(0.20, 0.68, 0.08))
	PlaceholderPalette.box(root, &"wood", Vector3(0.74, 0.09, 0.07), Vector3(0.20, 1.14, 0.08))
	_add_horse(root, Vector3(-0.80, 0.34, -0.68))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.30, 0.26, 0.30), Vector3(-0.24, 0.13, 0.48))
	PlaceholderPalette.cylinder(root, &"wood", 0.11, 0.085, 0.20, Vector3(-0.24, 0.34, 0.48), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"hay", 0.10, 0.10, 0.05, Vector3(-0.24, 0.435, 0.48), Vector3.ZERO, 8)
	# Split-rail paddock: front line with gate gap, right flank run.
	for px: float in [-0.14, 0.50, 1.00, 1.52]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.11, 0.96, 0.11), Vector3(px, 0.48, 1.44))
		PlaceholderPalette.sphere(root, &"wood_light", 0.075, 0.12, Vector3(px, 0.99, 1.44), Vector3.ZERO, 5, 2)
	for run: Vector4 in [Vector4(-0.14, 0.50, 1.44, 1.0), Vector4(1.00, 1.52, 1.44, 1.0)]:
		for ry2: float in [0.40, 0.78]:
			PlaceholderPalette.box(root, &"wood_light", Vector3(run.y - run.x, 0.08, 0.065), Vector3((run.x + run.y) * 0.5, ry2, run.z))
	for pz: float in [0.90, 0.34, -0.24]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.11, 0.96, 0.11), Vector3(1.52, 0.48, pz))
	for ry3: float in [0.40, 0.78]:
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.065, 0.08, 1.40), Vector3(1.52, ry3, 0.33))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.065, 0.08, 0.70), Vector3(1.52, 0.40, 1.09))
	# Water trough with iron bands and blue water.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.80, 0.28, 0.40), Vector3(0.64, 0.24, 0.90))
	PlaceholderPalette.box(root, &"water_blue", Vector3(0.70, 0.05, 0.30), Vector3(0.64, 0.365, 0.90))
	for tb: float in [-0.24, 0.24]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.05, 0.30, 0.42), Vector3(0.64 + tb, 0.24, 0.90))
	for lx: float in [0.30, 0.98]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.09, 0.14, 0.36), Vector3(lx, 0.07, 0.90))
	# Hay bale, barrel, lantern, hanging banner and moss.
	PlaceholderPalette.box(root, &"hay", Vector3(0.62, 0.44, 0.46), Vector3(1.14, 0.22, 0.34), Vector3(0.0, -6.0, 0.0))
	for st: float in [-0.15, 0.15]:
		PlaceholderPalette.box(root, &"leather_dark", Vector3(0.05, 0.46, 0.48), Vector3(1.14 + st, 0.22, 0.34), Vector3(0.0, -6.0, 0.0))
	BuildingCoreKit.add_barrel(root, Vector3(1.36, 0.0, -0.70), 0.18, 0.46)
	BuildingCoreKit.add_hanging_banner(root, Vector3(0.16, 2.04, 0.18), 0.36, 0.72, 0.0, &"diamond")
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.15, 0.04, 0.15), Vector3(1.52, 0.99, 1.44))
	PlaceholderPalette.box(root, &"window_glow", Vector3(0.11, 0.16, 0.11), Vector3(1.52, 1.10, 1.44))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.14, 0.035, 0.14), Vector3(1.52, 1.20, 1.44))
	PlaceholderPalette.prism(root, &"wood_dark", Vector3(0.19, 0.10, 0.19), Vector3(1.52, 1.275, 1.44))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.035, 0.07, Vector3(1.52, 1.35, 1.44), Vector3.ZERO, 5, 2)
	for tuft: Vector3 in [Vector3(-1.30, 0.05, 0.42), Vector3(1.30, 0.05, -1.18), Vector3(0.16, 0.05, 0.62)]:
		PlaceholderPalette.sphere(root, &"leaf_dark", 0.10, 0.15, tuft, Vector3.ZERO, 5, 2)
		PlaceholderPalette.sphere(root, &"forest_dark", 0.075, 0.12, tuft + Vector3(0.07, 0.04, 0.02), Vector3.ZERO, 5, 2)
	return root

## Resource Camp: dark canvas ridge tent with crossed poles and open flaps,
## pup tent, log pile, crates, barrels, supply shield, cook-fire tripod and pennant.
static func build_resource_camp() -> Node3D:
	var root := BuildingCoreKit.new_root("ResourceCampBuildingModel")
	# Main ridge tent (back left).
	BuildingCoreKit.add_gable_roof(root, Vector3(-0.38, 0.10, -0.52), 1.80, 2.00, 1.70, 0.0, &"canvas", &"leather_dark", &"canvas_dark", 2, 0.07, false)
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.05, 0.05, 1.76, Vector3(-0.38, 2.12, -0.48), Vector3(90.0, 0.0, 0.0), 7)
	for endz: float in [0.38, -1.36]:
		PlaceholderPalette.sphere(root, &"gold", 0.055, 0.11, Vector3(-0.38, 2.13, endz), Vector3.ZERO, 6, 2)
	PlaceholderPalette.prism(root, &"soot", Vector3(1.54, 1.78, 0.06), Vector3(-0.38, 0.99, 0.28))
	PlaceholderPalette.box(root, &"cloth_brown", Vector3(0.40, 1.24, 0.05), Vector3(-0.60, 0.70, 0.335), Vector3(0.0, 0.0, 11.0))
	PlaceholderPalette.box(root, &"cloth_brown", Vector3(0.40, 1.24, 0.05), Vector3(-0.15, 0.70, 0.335), Vector3(0.0, 0.0, -13.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.36, 0.05, 0.06), Vector3(-0.63, 0.56, 0.365), Vector3(0.0, 0.0, 11.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.36, 0.05, 0.06), Vector3(-0.12, 0.56, 0.365), Vector3(0.0, 0.0, -13.0))
	BuildingCoreKit.add_shield(root, Vector3(-0.38, 1.52, 0.36), 0.17, 0.0, &"team_blue")
	PlaceholderPalette.box(root, &"cloth_red", Vector3(0.42, 0.16, 0.36), Vector3(-0.40, 0.18, 0.06))
	PlaceholderPalette.cylinder(root, &"cloth_cream", 0.13, 0.13, 0.40, Vector3(-0.56, 0.26, 0.08), Vector3(0.0, 0.0, 90.0), 8)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.08, 2.80, 0.08), Vector3(-0.38 + side * 0.17, 1.36, 0.36), Vector3(0.0, 0.0, side * 11.0))
		BuildingCoreKit.add_beam(root, &"cloth_brown", Vector3(-0.38 + side * 0.26, 2.42, 0.36), Vector3(-0.38 + side * 0.86, 0.05, 0.96), 0.024)
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.07, 0.16, 0.07), Vector3(-0.38 + side * 0.86, 0.08, 0.96), Vector3(-16.0, 0.0, 0.0))
	# Small pup tent (right rear) with dark opening and turned flaps.
	BuildingCoreKit.add_gable_roof(root, Vector3(0.92, 0.08, -0.70), 0.84, 0.70, 0.94, 0.0, &"moss", &"leather_dark", &"cloth_brown", 1, 0.06, false)
	PlaceholderPalette.prism(root, &"soot", Vector3(0.70, 0.60, 0.05), Vector3(0.92, 0.38, -0.22))
	PlaceholderPalette.box(root, &"cloth_brown", Vector3(0.17, 0.46, 0.04), Vector3(0.82, 0.29, -0.19), Vector3(0.0, 0.0, 12.0))
	PlaceholderPalette.box(root, &"cloth_brown", Vector3(0.17, 0.46, 0.04), Vector3(1.02, 0.29, -0.19), Vector3(0.0, 0.0, -12.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.06, 0.94, 0.06), Vector3(0.92 + side * 0.10, 0.45, -0.19), Vector3(0.0, 0.0, side * 14.0))
	# Firewood stack along the right flank.
	for li: int in range(3):
		PlaceholderPalette.cylinder(root, &"bark", 0.10, 0.095, 0.78, Vector3(0.92 + 0.21 * float(li), 0.10, 0.16), Vector3(90.0, 0.0, 0.0), 7)
		PlaceholderPalette.cylinder(root, &"log_end", 0.088, 0.088, 0.04, Vector3(0.92 + 0.21 * float(li), 0.10, 0.56), Vector3(90.0, 0.0, 0.0), 7)
		PlaceholderPalette.cylinder(root, &"log_end", 0.088, 0.088, 0.04, Vector3(0.92 + 0.21 * float(li), 0.10, -0.24), Vector3(90.0, 0.0, 0.0), 7)
	for lj: int in range(2):
		PlaceholderPalette.cylinder(root, &"bark", 0.10, 0.095, 0.78, Vector3(1.03 + 0.21 * float(lj), 0.285, 0.16), Vector3(90.0, 0.0, 0.0), 7)
		PlaceholderPalette.cylinder(root, &"log_end", 0.088, 0.088, 0.04, Vector3(1.03 + 0.21 * float(lj), 0.285, 0.56), Vector3(90.0, 0.0, 0.0), 7)
		PlaceholderPalette.cylinder(root, &"log_end", 0.088, 0.088, 0.04, Vector3(1.03 + 0.21 * float(lj), 0.285, -0.24), Vector3(90.0, 0.0, 0.0), 7)
	# Crate stack with supply shield (front right).
	StructureModelFactory._add_crate(root, Vector3(1.04, 0.19, 1.02), 0.38, -8.0)
	StructureModelFactory._add_crate(root, Vector3(1.02, 0.51, 1.00), 0.28, 14.0, &"wood_dark")
	BuildingCoreKit.add_shield(root, Vector3(1.00, 0.36, 1.20), 0.19, 0.0, &"team_blue")
	# Barrels, cook-fire tripod with hanging pot, log stool and sack (front left).
	BuildingCoreKit.add_barrel(root, Vector3(-1.02, 0.0, 1.10), 0.19, 0.50)
	BuildingCoreKit.add_barrel(root, Vector3(-0.62, 0.0, 1.24), 0.17, 0.44)
	PlaceholderPalette.cylinder(root, &"soot", 0.24, 0.26, 0.05, Vector3(0.04, 0.025, 1.07), Vector3.ZERO, 9)
	for i: int in range(6):
		var a: float = TAU * float(i) / 6.0 + 0.3
		PlaceholderPalette.sphere(root, &"rock_dark" if i % 2 == 0 else &"stone_dark", 0.085, 0.12, Vector3(0.04 + sin(a) * 0.26, 0.065, 1.07 + cos(a) * 0.26), Vector3.ZERO, 5, 2)
	for li2: int in range(4):
		BuildingCoreKit.add_teepee_log(root, Vector3(0.04 + sin(li2 * 1.57 + 0.4) * 0.15, 0.04, 1.07 + cos(li2 * 1.57 + 0.4) * 0.15), rad_to_deg(li2 * 1.57 + 0.4), 34.0, 0.46, 0.038)
	PlaceholderPalette.prism(root, &"crimson", Vector3(0.21, 0.32, 0.21), Vector3(0.04, 0.27, 1.07))
	PlaceholderPalette.prism(root, &"flame_red", Vector3(0.11, 0.20, 0.11), Vector3(0.04, 0.28, 1.07))
	for i2: int in range(3):
		var ta: float = TAU * float(i2) / 3.0 + 0.5
		BuildingCoreKit.add_beam(root, &"wood_dark", Vector3(0.04 + sin(ta) * 0.26, 0.02, 1.07 + cos(ta) * 0.26), Vector3(0.04, 0.86, 1.07), 0.045)
	PlaceholderPalette.cylinder(root, &"rope", 0.016, 0.016, 0.18, Vector3(0.04, 0.72, 1.07), Vector3.ZERO, 5)
	PlaceholderPalette.sphere(root, &"iron_dark", 0.125, 0.24, Vector3(0.04, 0.50, 1.07), Vector3.ZERO, 8, 3)
	PlaceholderPalette.cylinder(root, &"iron_dark", 0.13, 0.13, 0.035, Vector3(0.04, 0.59, 1.07), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"bark", 0.12, 0.12, 0.62, Vector3(-0.82, 0.12, 0.66), Vector3(0.0, 0.0, 90.0), 7)
	StructureModelFactory._add_sack(root, Vector3(0.40, 0.0, 1.26), 0.16, &"canvas_dark")
	# Team pennant on a strapped pole at the left front.
	BuildingCoreKit.add_flag(root, Vector3(-1.26, 0.0, 0.82), 2.80, 0.56, 0.36, 0.0, &"diamond")
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.16, 0.05, 0.16), Vector3(-1.26, 0.62, 0.82))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.16, 0.05, 0.16), Vector3(-1.26, 1.70, 0.82))
	for tuft: Vector3 in [Vector3(0.28, 0.05, 0.52), Vector3(-0.06, 0.05, -1.36), Vector3(1.32, 0.05, -0.36), Vector3(0.20, 0.05, -0.98)]:
		PlaceholderPalette.sphere(root, &"leaf_dark", 0.09, 0.14, tuft, Vector3.ZERO, 5, 2)
	BuildingMaterialPalette.retint_model(root, RESOURCE_CAMP_PALETTE_MAP)
	return root

## Blacksmith: compact stone smithy with slate roof, gold anvil crest on the
## gable, timber porch shelter over a glowing forge, anvil on stump, quench
## barrel, coal heap, tall chimney and team banner.
static func build_blacksmith() -> Node3D:
	var root := BuildingCoreKit.new_root("BlacksmithBuildingModel")
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.62, 0.20, 2.20), Vector3(0.0, 0.10, -0.20))
	PlaceholderPalette.box(root, &"rock", Vector3(2.30, 1.72, 1.70), Vector3(0.0, 1.06, -0.36))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			for qi: int in range(4):
				var qm: StringName = &"stone_dark" if qi % 2 == 0 else &"stone"
				PlaceholderPalette.box(root, qm, Vector3(0.24, 0.36, 0.24), Vector3(sx * 1.10, 0.46 + 0.42 * float(qi), -0.36 + sz * 0.80))
	for my: float in [0.62, 1.02, 1.42, 1.80]:
		PlaceholderPalette.box(root, &"stone_dark", Vector3(1.9, 0.035, 0.02), Vector3(0.0, my, 0.495))
	BuildingCoreKit.add_gable_roof(root, Vector3(0.0, 1.98, -0.34), 2.46, 0.92, 1.92, 0.0, &"roof_slate", &"wood_dark", &"roof_teal", 2, 0.10, true)
	PlaceholderPalette.prism(root, &"stone_dark", Vector3(2.30, 0.86, 0.10), Vector3(0.0, 2.41, 0.575))
	BuildingCoreKit.add_beam(root, &"wood_dark", Vector3(-1.02, 2.04, 0.63), Vector3(-0.42, 2.62, 0.63), 0.07)
	BuildingCoreKit.add_beam(root, &"wood_dark", Vector3(1.02, 2.04, 0.63), Vector3(0.42, 2.62, 0.63), 0.07)
	BuildingCoreKit.add_emblem(root, Vector3(0.0, 2.40, 0.655), 0.56, 0.56, &"anvil", 0.0)
	BuildingCoreKit.add_flag(root, Vector3(0.0, 3.02, 0.50), 0.62, 0.36, 0.24, 0.0, &"diamond")
	for sx2: float in [-1.0, 1.0]:
		StructureModelFactory._add_window(root, Vector3(sx2 * 1.155, 1.28, -0.44), 0.34, 0.40, sx2 * 90.0, true, &"wood_dark")
	# Timber porch frame across the open front.
	for sx3: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.28, 0.16, 0.28), Vector3(sx3 * 1.12, 0.08, 1.20))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.13, 1.68, 0.13), Vector3(sx3 * 1.12, 0.90, 1.20))
		BuildingCoreKit.add_beam(root, &"wood", Vector3(sx3 * 1.12, 1.30, 1.20), Vector3(sx3 * 0.82, 1.62, 1.20), 0.08)
	BuildingCoreKit.add_beam(root, &"wood", Vector3(1.12, 1.28, 1.20), Vector3(0.86, 0.26, 1.20), 0.07)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(2.42, 0.13, 0.13), Vector3(0.0, 1.63, 1.20))
	var porch_roof := PlaceholderPalette.group(root, "PorchRoof", Vector3(0.0, 1.83, 0.89), Vector3(26.3, 0.0, 0.0))
	PlaceholderPalette.box(porch_roof, &"roof_slate", Vector3(2.54, 0.09, 0.92), Vector3.ZERO)
	for ci: int in range(2):
		PlaceholderPalette.box(porch_roof, &"stone_dark", Vector3(2.46, 0.05, 0.13), Vector3(0.0, 0.065, -0.20 + 0.36 * float(ci)))
	PlaceholderPalette.box(porch_roof, &"wood_dark", Vector3(2.60, 0.13, 0.08), Vector3(0.0, 0.01, 0.46))
	# Forge hearth with embers and flame (front left under the porch).
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.86, 0.64, 0.64), Vector3(-0.62, 0.32, 0.96))
	PlaceholderPalette.box(root, &"rock", Vector3(0.94, 0.10, 0.72), Vector3(-0.62, 0.67, 0.96))
	PlaceholderPalette.box(root, &"soot", Vector3(0.70, 0.05, 0.48), Vector3(-0.62, 0.73, 0.96))
	PlaceholderPalette.box(root, &"ember_red", Vector3(0.58, 0.07, 0.38), Vector3(-0.62, 0.76, 0.96))
	for ci2: int in range(4):
		PlaceholderPalette.box(root, &"soot", Vector3(0.11, 0.09, 0.11), Vector3(-0.86 + 0.16 * float(ci2), 0.80, 0.84 + 0.07 * float(ci2 % 2)), Vector3(0.0, 24.0 * float(ci2), 0.0))
	PlaceholderPalette.prism(root, &"crimson", Vector3(0.36, 0.48, 0.36), Vector3(-0.62, 1.02, 0.96), Vector3(0.0, 20.0, 0.0))
	PlaceholderPalette.prism(root, &"flame_red", Vector3(0.19, 0.34, 0.19), Vector3(-0.78, 0.98, 1.02), Vector3(0.0, 48.0, 12.0))
	PlaceholderPalette.prism(root, &"flame_orange", Vector3(0.18, 0.30, 0.18), Vector3(-0.58, 1.00, 0.98), Vector3(0.0, 30.0, 0.0))
	# Anvil on stump with hammer (front right).
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.25, 0.27, 0.42, Vector3(0.22, 0.21, 1.00), Vector3.ZERO, 9)
	PlaceholderPalette.cylinder(root, &"wood_light", 0.22, 0.22, 0.04, Vector3(0.22, 0.435, 1.00), Vector3.ZERO, 9)
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.28, 0.13, 0.22), Vector3(0.22, 0.52, 1.00))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.17, 0.12, 0.15), Vector3(0.22, 0.64, 1.00))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.50, 0.13, 0.24), Vector3(0.22, 0.76, 1.00))
	PlaceholderPalette.box(root, &"steel", Vector3(0.48, 0.035, 0.20), Vector3(0.22, 0.835, 1.00))
	PlaceholderPalette.cylinder(root, &"steel_dark", 0.02, 0.085, 0.26, Vector3(0.59, 0.76, 1.00), Vector3(0.0, 0.0, -90.0), 7)
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.055, 0.30, 0.055), Vector3(0.14, 0.96, 0.92), Vector3(-24.0, 0.0, 24.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.19, 0.09, 0.11), Vector3(0.17, 1.10, 0.86), Vector3(-24.0, 0.0, 24.0))
	# Quench barrel, coal pile and bucket.
	BuildingCoreKit.add_barrel(root, Vector3(1.14, 0.0, 1.04), 0.18, 0.46)
	PlaceholderPalette.cylinder(root, &"iron_dark", 0.15, 0.15, 0.05, Vector3(1.14, 0.47, 1.04), Vector3.ZERO, 8)
	for co: Vector4 in [Vector4(0.88, 0.11, 0.64, 0.14), Vector4(1.02, 0.10, 0.70, 0.11), Vector4(0.94, 0.24, 0.66, 0.11), Vector4(0.78, 0.08, 0.74, 0.09)]:
		PlaceholderPalette.sphere(root, &"soot", co.w, co.w * 1.7, Vector3(co.x, co.y, co.z), Vector3.ZERO, 6, 2)
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.13, 0.10, 0.24, Vector3(1.22, 0.12, 0.66), Vector3.ZERO, 8)
	# Weapon board on the right flank and blue hanging banner + shield.
	var board := PlaceholderPalette.group(root, "WeaponBoard", Vector3(1.195, 1.08, -0.52), Vector3(0.0, 90.0, 0.0))
	PlaceholderPalette.box(board, &"wood", Vector3(0.76, 0.66, 0.05), Vector3.ZERO)
	PlaceholderPalette.box(board, &"steel_light", Vector3(0.075, 0.62, 0.035), Vector3(-0.22, 0.02, 0.06))
	PlaceholderPalette.box(board, &"gold", Vector3(0.24, 0.055, 0.055), Vector3(-0.22, -0.32, 0.06))
	PlaceholderPalette.box(board, &"leather_dark", Vector3(0.055, 0.16, 0.055), Vector3(-0.22, -0.43, 0.06))
	PlaceholderPalette.box(board, &"steel_light", Vector3(0.06, 0.44, 0.035), Vector3(-0.03, 0.08, 0.06))
	PlaceholderPalette.box(board, &"gold", Vector3(0.18, 0.05, 0.055), Vector3(-0.03, -0.18, 0.06))
	PlaceholderPalette.box(board, &"leather_dark", Vector3(0.05, 0.14, 0.055), Vector3(-0.03, -0.28, 0.06))
	BuildingCoreKit.add_shield(board, Vector3(0.24, 0.06, 0.07), 0.18, 0.0, &"team_blue")
	BuildingCoreKit.add_hanging_banner(root, Vector3(0.94, 1.60, 1.27), 0.30, 0.58, 0.0, &"anvil")
	BuildingCoreKit.add_shield(root, Vector3(-1.12, 1.34, 1.285), 0.17, 0.0, &"team_blue", &"cross")
	# Tall forge chimney with cap and smoke (rear left).
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.50, 2.56, 0.50), Vector3(-0.78, 2.56, -0.84))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.64, 0.11, 0.64), Vector3(-0.78, 3.80, -0.84))
	PlaceholderPalette.box(root, &"soot", Vector3(0.32, 0.06, 0.32), Vector3(-0.78, 3.87, -0.84))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(root, &"leaf_dark", 0.13, 0.20, Vector3(side * 1.24, 0.24, 0.66), Vector3.ZERO, 6, 2)
	return root

## Healing Shrine: two-tier plinth with inlaid glow ring, four gold-capped
## pillars trailing vines, green canopy, glowing orb over a basin altar, candles,
## flower beds and twin team-blue leaf banners.
static func build_healing_shrine() -> Node3D:
	var root := BuildingCoreKit.new_root("HealingShrineBuildingModel")
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.40, 0.22, 2.40), Vector3(0.0, 0.11, 0.0))
	PlaceholderPalette.box(root, &"rock", Vector3(2.02, 0.20, 2.02), Vector3(0.0, 0.32, 0.0))
	PlaceholderPalette.box(root, &"rock_dark", Vector3(2.06, 0.045, 2.06), Vector3(0.0, 0.42, 0.0))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.98, 0.11, 0.24), Vector3(0.0, 0.055, 1.20))
	PlaceholderPalette.box(root, &"gold", Vector3(1.00, 0.03, 0.03), Vector3(0.0, 0.115, 1.31))
	PlaceholderPalette.torus(root, &"heal_green", 0.80, 0.95, Vector3(0.0, 0.45, 0.0), Vector3.ZERO, 20, 4)
	for i: int in range(4):
		var ra: float = TAU * float(i) / 4.0 + PI * 0.25
		PlaceholderPalette.box(root, &"gold", Vector3(0.14, 0.03, 0.14), Vector3(sin(ra) * 0.60, 0.45, cos(ra) * 0.60), Vector3(0.0, 45.0, 0.0))
	# Four pillars with stone bases, gold capitals and climbing leaves.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var px: float = sx * 0.70
			var pz: float = sz * 0.70
			PlaceholderPalette.box(root, &"stone_dark", Vector3(0.32, 0.14, 0.32), Vector3(px, 0.49, pz))
			PlaceholderPalette.cylinder(root, &"rock", 0.115, 0.13, 1.54, Vector3(px, 1.33, pz), Vector3.ZERO, 10)
			PlaceholderPalette.cylinder(root, &"gold", 0.175, 0.145, 0.11, Vector3(px, 2.15, pz), Vector3.ZERO, 10)
			PlaceholderPalette.sphere(root, &"gold_bright", 0.06, 0.12, Vector3(px, 2.23, pz), Vector3.ZERO, 6, 2)
			for li: int in range(2):
				var la: float = float(li) * 2.4 + (0.6 if sx > 0.0 else 0.0) + (1.2 if sz > 0.0 else 0.0)
				var ly: float = 0.96 + 0.56 * float(li)
				PlaceholderPalette.sphere(root, &"leaf_dark" if li % 2 == 0 else &"forest_dark", 0.11, 0.20, Vector3(px + sin(la) * 0.15, ly, pz + cos(la) * 0.15), Vector3(0.0, rad_to_deg(la), 18.0), 5, 2)
				PlaceholderPalette.sphere(root, &"leaf_green", 0.07, 0.13, Vector3(px + sin(la + 0.5) * 0.17, ly + 0.12, pz + cos(la + 0.5) * 0.17), Vector3.ZERO, 5, 2)
	# Cross beams, leaf garlands, green canopy and spire.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(1.82, 0.11, 0.11), Vector3(0.0, 2.22, side * 0.70))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.11, 0.11, 1.82), Vector3(side * 0.70, 2.22, 0.0))
		for gi: int in range(5):
			var gx: float = -0.50 + 0.25 * float(gi)
			PlaceholderPalette.sphere(root, &"leaf_green" if gi % 2 == 0 else &"forest_dark", 0.075, 0.12, Vector3(gx, 2.14, side * 0.77), Vector3.ZERO, 5, 2)
	BuildingCoreKit.add_gable_roof(root, Vector3(0.0, 2.28, 0.0), 1.98, 0.74, 1.98, 0.0, &"roof_green", &"wood_dark", &"wood_dark", 1, 0.09, true)
	PlaceholderPalette.prism(root, &"cloth_brown", Vector3(1.86, 0.68, 0.08), Vector3(0.0, 2.61, 0.955))
	BuildingCoreKit.add_emblem(root, Vector3(0.0, 2.61, 1.005), 0.46, 0.46, &"leaf")
	PlaceholderPalette.cylinder(root, &"gold", 0.055, 0.085, 0.44, Vector3(0.0, 3.14, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.09, 0.18, Vector3(0.0, 3.40, 0.0), Vector3.ZERO, 8, 3)
	PlaceholderPalette.torus(root, &"gold", 0.13, 0.18, Vector3(0.0, 3.26, 0.0), Vector3.ZERO, 10, 4)
	# Altar with basin, floating heal orb and halo ring.
	PlaceholderPalette.cylinder(root, &"stone_dark", 0.34, 0.40, 0.56, Vector3(0.0, 0.70, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"stone_dark", 0.30, 0.34, 0.11, Vector3(0.0, 1.01, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.torus(root, &"gold", 0.22, 0.31, Vector3(0.0, 1.07, 0.0), Vector3.ZERO, 12, 4)
	PlaceholderPalette.cylinder(root, &"leaf_green", 0.20, 0.20, 0.05, Vector3(0.0, 1.08, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.sphere(root, &"leaf_green", 0.17, 0.38, Vector3(0.0, 1.44, 0.0), Vector3.ZERO, 10, 4)
	PlaceholderPalette.sphere(root, &"heal_green", 0.09, 0.20, Vector3(0.0, 1.46, 0.0), Vector3.ZERO, 8, 3)
	PlaceholderPalette.torus(root, &"gold", 0.21, 0.27, Vector3(0.0, 1.24, 0.0), Vector3.ZERO, 12, 4)
	PlaceholderPalette.torus(root, &"heal_green", 0.25, 0.31, Vector3(0.0, 1.44, 0.0), Vector3(90.0, 0.0, 0.0), 14, 4)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"gold", Vector3(0.045, 0.24, 0.045), Vector3(side * 0.26, 0.62, 0.18))
		PlaceholderPalette.prism(root, &"flame_orange", Vector3(0.07, 0.13, 0.07), Vector3(side * 0.26, 0.78, 0.18))
	# Twin blue hanging banners on the outer beam ends framing the altar.
	BuildingCoreKit.add_hanging_banner(root, Vector3(-0.86, 2.12, 0.83), 0.25, 0.54, 0.0, &"leaf")
	BuildingCoreKit.add_hanging_banner(root, Vector3(0.86, 2.12, 0.83), 0.25, 0.54, 0.0, &"leaf")
	# Glow lanterns flanking the steps, candles and flower beds on the ledges.
	for side in [-1.0, 1.0]:
		PlaceholderPalette.cylinder(root, &"stone_dark", 0.085, 0.10, 0.12, Vector3(side * 0.64, 0.28, 1.10), Vector3.ZERO, 6)
		PlaceholderPalette.cylinder(root, &"gold", 0.025, 0.035, 0.38, Vector3(side * 0.64, 0.53, 1.10), Vector3.ZERO, 6)
		PlaceholderPalette.sphere(root, &"heal_glow", 0.075, 0.16, Vector3(side * 0.64, 0.76, 1.10), Vector3.ZERO, 6, 3)
		PlaceholderPalette.prism(root, &"gold", Vector3(0.15, 0.09, 0.15), Vector3(side * 0.64, 0.87, 1.10))
		for bi: int in range(2):
			var bx: float = side * (0.86 + 0.20 * float(bi))
			var bz: float = 1.04 - 0.30 * float(bi)
			PlaceholderPalette.sphere(root, &"leaf_dark", 0.13, 0.20, Vector3(bx, 0.28, bz), Vector3.ZERO, 6, 2)
			PlaceholderPalette.sphere(root, &"forest_dark", 0.10, 0.16, Vector3(bx - side * 0.08, 0.30, bz - 0.10), Vector3.ZERO, 5, 2)
			PlaceholderPalette.sphere(root, &"crimson" if bi == 0 else &"gold_bright", 0.055, 0.09, Vector3(bx + side * 0.05, 0.38, bz + 0.05), Vector3.ZERO, 5, 2)
			PlaceholderPalette.sphere(root, &"team_blue_light", 0.045, 0.08, Vector3(bx - side * 0.06, 0.37, bz + 0.10), Vector3.ZERO, 5, 2)
		PlaceholderPalette.cylinder(root, &"cloth_cream", 0.03, 0.035, 0.20, Vector3(side * 0.40, 0.52, 1.10), Vector3.ZERO, 6)
		PlaceholderPalette.prism(root, &"flame_orange", Vector3(0.06, 0.11, 0.06), Vector3(side * 0.40, 0.68, 1.10))
		PlaceholderPalette.cylinder(root, &"cloth_cream", 0.026, 0.03, 0.14, Vector3(side * 0.47, 0.49, 1.08), Vector3.ZERO, 6)
		PlaceholderPalette.prism(root, &"flame_orange", Vector3(0.05, 0.09, 0.05), Vector3(side * 0.47, 0.60, 1.08))
	for sx2: float in [-1.0, 1.0]:
		for sz2: float in [-1.0, 1.0]:
			PlaceholderPalette.sphere(root, &"forest_dark", 0.12, 0.18, Vector3(sx2 * 1.06, 0.26, sz2 * 0.98), Vector3.ZERO, 6, 2)
			PlaceholderPalette.sphere(root, &"leaf_dark", 0.09, 0.15, Vector3(sx2 * 1.14, 0.34, sz2 * 0.88), Vector3.ZERO, 5, 2)
	return root

## Town Center: settlement heart and victory building. A stone keep with
## buttresses and battlements at the rear, a plaster-and-timber great hall with
## a front gable, hanging team banners and warm windows, a central watch tower
## with slate pyramid roof, smoking chimneys and flanking team flags. Fits the
## 4.8 x 4.8 m footprint, faces +Z, and stays within the 145-mesh model budget.
static func build_town_center() -> Node3D:
	var root := BuildingCoreKit.new_root("TownCenterBuildingModel")
	# Two-tier stone plinth and front entrance steps.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(4.72, 0.16, 4.72), Vector3(0.0, 0.08, 0.0))
	PlaceholderPalette.box(root, &"stone", Vector3(4.30, 0.22, 4.30), Vector3(0.0, 0.27, 0.0))
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.92, 0.12, 0.52), Vector3(0.0, 0.06, 2.30))
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.64, 0.12, 0.42), Vector3(0.0, 0.18, 2.20))
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.40, 0.12, 0.32), Vector3(0.0, 0.30, 2.10))

	# Stone keep at the rear: plinth, belt course, buttresses and front crenels.
	var keep := PlaceholderPalette.group(root, "Keep", Vector3(0.0, 0.0, -0.78))
	PlaceholderPalette.box(keep, &"stone_dark", Vector3(3.50, 0.22, 2.70), Vector3(0.0, 0.49, 0.0))
	PlaceholderPalette.box(keep, &"stone", Vector3(3.30, 2.55, 2.50), Vector3(0.0, 1.655, 0.0))
	PlaceholderPalette.box(keep, &"stone_light", Vector3(3.42, 0.14, 2.62), Vector3(0.0, 1.74, 0.0))
	for side_x: float in [-1.0, 1.0]:
		for side_z: float in [-1.0, 1.0]:
			PlaceholderPalette.cylinder(keep, &"stone_dark", 0.17, 0.22, 2.70, Vector3(side_x * 1.62, 1.74, side_z * 1.22), Vector3.ZERO, 7)
	for mx: float in [-1.42, -0.47, 0.47, 1.42]:
		PlaceholderPalette.box(keep, &"stone_light", Vector3(0.38, 0.46, 0.30), Vector3(mx, 3.16, 1.13))
	PlaceholderPalette.box(keep, &"wood_dark", Vector3(3.36, 0.14, 2.56), Vector3(0.0, 2.92, 0.0))
	BuildingCoreKit.add_window_lite(keep, Vector3(0.0, 2.18, 1.27), 0.30, 0.50, 0.0)

	# Great hall: plaster walls on a stone sill, timber framing, warm front
	# windows, banded double doors, hanging banners and a crowned front gable.
	var hall := PlaceholderPalette.group(root, "GreatHall", Vector3(0.0, 0.0, 1.05))
	PlaceholderPalette.box(hall, &"stone_dark", Vector3(3.44, 0.40, 1.90), Vector3(0.0, 0.66, 0.0))
	PlaceholderPalette.box(hall, &"plaster", Vector3(3.20, 1.55, 1.74), Vector3(0.0, 1.62, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(hall, &"wood_dark", Vector3(0.15, 1.62, 1.80), Vector3(side * 1.56, 1.62, 0.0))
		PlaceholderPalette.box(hall, &"wood_dark", Vector3(0.90, 0.11, 0.10), Vector3(side * 0.90, 1.58, 0.88), Vector3(0.0, 0.0, side * 26.0))
		BuildingCoreKit.add_window_lite(hall, Vector3(side * 1.08, 1.74, 0.88), 0.36, 0.54, 0.0)
		PlaceholderPalette.box(hall, &"stone", Vector3(0.36, 0.86, 0.36), Vector3(side * 1.18, 2.96, -0.62))
		PlaceholderPalette.box(hall, &"soot", Vector3(0.44, 0.16, 0.44), Vector3(side * 1.18, 3.42, -0.62))
		BuildingCoreKit.add_smoke(hall, Vector3(side * 1.18, 3.60, -0.62), 1.10, Vector3(side * 0.18, 0.0, -0.10), 3)
	PlaceholderPalette.box(hall, &"wood_dark", Vector3(3.30, 0.16, 1.86), Vector3(0.0, 2.44, 0.0))
	PlaceholderPalette.box(hall, &"wood_dark", Vector3(1.24, 1.42, 0.12), Vector3(0.0, 1.18, 0.90))
	PlaceholderPalette.box(hall, &"wood", Vector3(0.50, 1.20, 0.10), Vector3(-0.27, 1.10, 0.95))
	PlaceholderPalette.box(hall, &"wood_light", Vector3(0.50, 1.20, 0.10), Vector3(0.27, 1.10, 0.95))
	PlaceholderPalette.box(hall, &"iron_dark", Vector3(1.06, 0.10, 0.06), Vector3(0.0, 1.42, 1.01))
	PlaceholderPalette.box(hall, &"stone_light", Vector3(1.48, 0.20, 0.30), Vector3(0.0, 2.02, 0.98))
	for side2: float in [-1.0, 1.0]:
		BuildingCoreKit.add_hanging_banner(hall, Vector3(side2 * 0.74, 2.34, 0.98), 0.28, 0.66, 0.0, &"diamond")
	BuildingCoreKit.add_gable_roof(root, Vector3(0.0, 2.52, 1.05), 3.62, 1.22, 2.06, 0.0, &"roof_red", &"wood_dark", &"roof_rust", 2, 0.10, true)
	PlaceholderPalette.prism(root, &"plaster_dark", Vector3(2.74, 0.92, 0.10), Vector3(0.0, 3.04, 2.04))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(2.90, 0.12, 0.14), Vector3(0.0, 2.58, 2.06))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.12, 0.98, 0.14), Vector3(0.0, 3.08, 2.06))
	BuildingCoreKit.add_shield(root, Vector3(0.0, 3.12, 2.10), 0.28, 0.0, &"team_blue", &"boss")

	# Central watch tower: stone shaft on a timber apron, glowing lantern room,
	# four corner merlons, slate pyramid roof and gold finial.
	var tower := PlaceholderPalette.group(root, "WatchTower", Vector3(0.0, 0.0, 0.45))
	PlaceholderPalette.box(tower, &"wood_dark", Vector3(1.76, 0.20, 1.76), Vector3(0.0, 3.46, 0.0))
	PlaceholderPalette.box(tower, &"stone_light", Vector3(1.42, 2.10, 1.42), Vector3(0.0, 4.60, 0.0))
	for side_x2: float in [-1.0, 1.0]:
		for side_z2: float in [-1.0, 1.0]:
			PlaceholderPalette.box(tower, &"stone_dark", Vector3(0.22, 2.14, 0.22), Vector3(side_x2 * 0.66, 4.60, side_z2 * 0.66))
			PlaceholderPalette.box(tower, &"stone_light", Vector3(0.24, 0.34, 0.24), Vector3(side_x2 * 0.78, 5.84, side_z2 * 0.78))
	for face: int in range(4):
		var ang: float = float(face) * 90.0
		if face % 2 == 0:
			var dir: Vector3 = Vector3(sin(deg_to_rad(ang)), 0.0, cos(deg_to_rad(ang)))
			BuildingCoreKit.add_window_lite(tower, Vector3(dir.x * 0.72, 4.44, dir.z * 0.72), 0.26, 0.48, ang)
	PlaceholderPalette.box(tower, &"wood_dark", Vector3(1.86, 0.18, 1.86), Vector3(0.0, 5.30, 0.0))
	PlaceholderPalette.box(tower, &"stone", Vector3(1.60, 0.42, 1.60), Vector3(0.0, 5.60, 0.0))
	PlaceholderPalette.box(tower, &"window_glow", Vector3(0.96, 0.26, 1.64), Vector3(0.0, 5.62, 0.0))
	PlaceholderPalette.box(tower, &"window_glow", Vector3(1.64, 0.26, 0.96), Vector3(0.0, 5.62, 0.0))
	PlaceholderPalette.box(tower, &"roof_slate", Vector3(1.86, 0.16, 1.86), Vector3(0.0, 5.88, 0.0))
	PlaceholderPalette.prism(tower, &"roof_slate", Vector3(1.78, 1.24, 1.78), Vector3(0.0, 6.54, 0.0))
	PlaceholderPalette.cylinder(tower, &"gold", 0.035, 0.055, 0.26, Vector3(0.0, 7.28, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(tower, &"gold_bright", 0.08, 0.16, Vector3(0.0, 7.42, 0.0), Vector3.ZERO, 6, 3)

	# Flanking team flags at the front plinth corners (mirrored so flags stay in).
	BuildingCoreKit.add_flag(root, Vector3(-2.02, 0.36, 1.92), 3.15, 0.46, 0.30, 180.0, &"diamond")
	BuildingCoreKit.add_flag(root, Vector3(2.02, 0.36, 1.92), 3.15, 0.46, 0.30, 0.0, &"diamond")
	PropBuilder.decorate(root, &"building.town_center")
	BuildingMaterialPalette.retint_model(root, TOWN_CENTER_PALETTE_MAP)
	return root
