class_name Wave2StructureFactory
extends RefCounted
## Wave-2 economy and military buildings: Farm, Mill, Hunting Lodge,
## Grand Armory, Monastery, Bazaar, Great Wall and Shipyard.
##
## Each builder returns a fresh Node3D centred on its footprint at x/z = 0,
## base on y = 0, readable front facing +Z, team-blue palette accents.

static func build(key: StringName) -> Node3D:
	match key:
		&"building.farm":
			return PropBuilder.decorate(BuildingWave2ModelsA.build_farm(), &"building.farm")
		&"building.mill":
			return PropBuilder.decorate(BuildingWave2ModelsA.build_mill(), &"building.mill")
		&"building.hunting_lodge":
			return BuildingWave2ModelsA.build_hunting_lodge()
		&"building.grand_armory":
			return BuildingWave2ModelsB.build_grand_armory()
		&"building.monastery":
			return BuildingWave2ModelsB.build_monastery()
		&"building.bazaar":
			return BuildingWave2ModelsC.build_bazaar()
		&"building.great_wall":
			# 2.12 m authored great wall chunk fitted into the 2.2 m watchtower-width cell.
			return BuildingCoreFortFactory.fit_tile_cell(
				BuildingWave2ModelsC.build_great_wall(), BuildingCoreFortFactory.GREAT_WALL_TILE_FIT
			)
		&"building.shipyard":
			return BuildingWave2ModelsC.build_shipyard()
		_:
			push_warning("Wave2StructureFactory: unknown building key '%s'." % String(key))
			return null


# --- Shared helpers ---------------------------------------------------------

## Small conical wheat sheaf built from a stalk bundle and a grain head.
static func _add_wheat_tuft(parent: Node3D, pos: Vector3, scale_f: float = 1.0) -> void:
	PlaceholderPalette.cylinder(parent, &"hay", 0.085, 0.045, 0.34 * scale_f, pos + Vector3(0.0, 0.17 * scale_f, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(parent, &"gold", 0.07 * scale_f, 0.16 * scale_f, pos + Vector3(0.0, 0.38 * scale_f, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(parent, &"hay", 0.045 * scale_f, 0.11 * scale_f, pos + Vector3(0.055 * scale_f, 0.44 * scale_f, 0.02), Vector3(0.0, 0.0, -26.0), 5, 2)


## Hanging iron lantern (body, glowing panes, cap ring) used by several builds.
static func _add_lantern(parent: Node3D, node_name: String, pos: Vector3, scale_f: float = 1.0, chain_h: float = 0.20) -> Node3D:
	var lantern := PlaceholderPalette.group(parent, node_name, pos)
	PlaceholderPalette.box(lantern, &"rope", Vector3(0.025, chain_h, 0.025) * scale_f, Vector3(0.0, 0.16 * scale_f + chain_h * 0.5, 0.0))
	PlaceholderPalette.cylinder(lantern, &"iron_dark", 0.07 * scale_f, 0.12 * scale_f, 0.07 * scale_f, Vector3(0.0, 0.12 * scale_f, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.box(lantern, &"window_glow", Vector3(0.15, 0.21, 0.15) * scale_f, Vector3.ZERO)
	for corner: Vector2 in [Vector2(-1.0, -1.0), Vector2(1.0, -1.0), Vector2(-1.0, 1.0), Vector2(1.0, 1.0)]:
		PlaceholderPalette.box(lantern, &"iron_dark", Vector3(0.028, 0.24, 0.028) * scale_f, Vector3(corner.x * 0.075 * scale_f, 0.0, corner.y * 0.075 * scale_f))
	PlaceholderPalette.box(lantern, &"iron_dark", Vector3(0.18, 0.035, 0.18) * scale_f, Vector3(0.0, -0.12 * scale_f, 0.0))
	PlaceholderPalette.sphere(lantern, &"gold_bright", 0.03 * scale_f, 0.06 * scale_f, Vector3(0.0, -0.15 * scale_f, 0.0), Vector3.ZERO, 5, 2)
	return lantern


# --- Farm -------------------------------------------------------------------

static func _build_farm() -> Node3D:
	var root := CharacterModelFactory._new_root("FarmBuildingModel")
	# Tilled soil plot with a sandy farmyard path.
	PlaceholderPalette.box(root, &"bark", Vector3(2.72, 0.10, 2.62), Vector3(0.0, 0.05, 0.0))
	PlaceholderPalette.box(root, &"sand", Vector3(0.46, 0.055, 1.20), Vector3(0.34, 0.115, 0.76))
	# Red gambrel barn with white trim, loft hatch, crossed doors and weathervane.
	var barn := PlaceholderPalette.group(root, "Barn", Vector3(0.66, 0.10, -0.52))
	PlaceholderPalette.box(barn, &"crimson", Vector3(1.08, 1.30, 1.02), Vector3(0.0, 0.65, 0.0))
	for corner_x: float in [-0.51, 0.51]:
		for corner_z: float in [-0.48, 0.48]:
			PlaceholderPalette.box(barn, &"cloth_cream", Vector3(0.105, 1.32, 0.105), Vector3(corner_x, 0.65, corner_z))
	PlaceholderPalette.box(barn, &"roof_slate", Vector3(1.12, 0.10, 1.04), Vector3(0.0, 0.34, 0.0))
	PlaceholderPalette.prism(barn, &"roof_red", Vector3(1.26, 0.72, 1.16), Vector3(0.0, 1.66, 0.0))
	PlaceholderPalette.prism(barn, &"cloth_cream", Vector3(0.84, 0.48, 1.19), Vector3(0.0, 1.60, 0.0))
	PlaceholderPalette.box(barn, &"roof_red", Vector3(0.14, 0.11, 1.24), Vector3(0.0, 2.02, 0.0))
	PlaceholderPalette.box(barn, &"wood_dark", Vector3(0.07, 0.46, 0.07), Vector3(0.0, 2.26, -0.10))
	PlaceholderPalette.box(barn, &"gold", Vector3(0.34, 0.06, 0.05), Vector3(0.08, 2.36, -0.10))
	PlaceholderPalette.prism(barn, &"gold_bright", Vector3(0.14, 0.20, 0.05), Vector3(-0.18, 2.34, -0.10), Vector3(0.0, 0.0, 90.0))
	PlaceholderPalette.sphere(barn, &"gold_bright", 0.055, 0.09, Vector3(0.0, 2.50, -0.10), Vector3.ZERO, 6, 2)
	PlaceholderPalette.box(barn, &"team_blue", Vector3(0.20, 0.34, 0.035), Vector3(0.0, 2.26, 0.02))
	PlaceholderPalette.box(barn, &"wood_dark", Vector3(0.58, 0.88, 0.06), Vector3(0.0, 0.45, 0.515))
	PlaceholderPalette.box(barn, &"plank", Vector3(0.64, 0.10, 0.075), Vector3(0.0, 0.92, 0.52))
	PlaceholderPalette.box(barn, &"cloth_cream", Vector3(0.08, 0.84, 0.045), Vector3(0.0, 0.45, 0.55), Vector3(0.0, 0.0, 0.0))
	PlaceholderPalette.box(barn, &"cloth_cream", Vector3(0.76, 0.075, 0.045), Vector3(0.0, 0.45, 0.55))
	PlaceholderPalette.box(barn, &"gold_bright", Vector3(0.07, 0.08, 0.05), Vector3(-0.13, 0.44, 0.56))
	PlaceholderPalette.box(barn, &"gold_bright", Vector3(0.07, 0.08, 0.05), Vector3(0.13, 0.44, 0.56))
	StructureModelFactory._add_window(barn, Vector3(0.0, 1.14, 0.535), 0.26, 0.22, 0.0, true, &"cloth_cream")
	PlaceholderPalette.box(barn, &"team_blue", Vector3(0.38, 0.30, 0.05), Vector3(0.0, 1.16, 0.49))
	PlaceholderPalette.box(barn, &"gold", Vector3(0.42, 0.06, 0.06), Vector3(0.0, 1.34, 0.50))
	PlaceholderPalette.box(barn, &"gold", Vector3(0.06, 0.34, 0.06), Vector3(0.0, 1.16, 0.50))
	# Small lean-to tool shed on the barn's left flank with hay bales.
	PlaceholderPalette.box(barn, &"plank", Vector3(0.34, 0.78, 0.76), Vector3(-0.62, 0.45, -0.04))
	PlaceholderPalette.prism(barn, &"roof_rust", Vector3(0.46, 0.26, 0.86), Vector3(-0.64, 0.97, -0.04))
	PlaceholderPalette.box(barn, &"hay", Vector3(0.26, 0.16, 0.42), Vector3(-0.84, 0.14, 0.24))
	PlaceholderPalette.box(barn, &"gold", Vector3(0.275, 0.035, 0.435), Vector3(-0.84, 0.14, 0.24))
		# Round stone grain silo with iron bands, conical slate roof and gold finial.
	var silo := PlaceholderPalette.group(root, "Silo", Vector3(-0.36, 0.10, -0.90))
	PlaceholderPalette.cylinder(silo, &"stone", 0.26, 0.31, 2.24, Vector3(0.0, 1.12, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.cylinder(silo, &"stone_dark", 0.34, 0.35, 0.22, Vector3(0.0, 0.11, 0.0), Vector3.ZERO, 10)
	for band_y: float in [0.62, 1.24, 1.86]:
		PlaceholderPalette.torus(silo, &"iron_dark", 0.275, 0.315, Vector3(0.0, band_y, 0.0), Vector3.ZERO, 10, 4)
	PlaceholderPalette.cylinder(silo, &"roof_slate", 0.035, 0.38, 0.58, Vector3(0.0, 2.53, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.torus(silo, &"gold", 0.30, 0.38, Vector3(0.0, 2.27, 0.0), Vector3.ZERO, 10, 4)
	PlaceholderPalette.box(silo, &"team_blue", Vector3(0.17, 0.33, 0.04), Vector3(0.0, 1.36, 0.30))
	PlaceholderPalette.sphere(silo, &"gold_bright", 0.065, 0.11, Vector3(0.0, 2.86, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(silo, &"wood_dark", Vector3(0.26, 0.52, 0.07), Vector3(0.0, 0.38, 0.305))
	# Scarecrow guarding the crops: post, crossbar, straw hands, blue tunic and hat.
	var crow := PlaceholderPalette.group(root, "Scarecrow", Vector3(-0.94, 0.10, 0.30), Vector3(0.0, 14.0, 0.0))
	PlaceholderPalette.box(crow, &"wood_dark", Vector3(0.085, 1.30, 0.085), Vector3(0.0, 0.65, 0.0))
	PlaceholderPalette.box(crow, &"wood", Vector3(0.78, 0.075, 0.075), Vector3(0.0, 1.02, 0.0))
	PlaceholderPalette.box(crow, &"team_blue", Vector3(0.46, 0.46, 0.19), Vector3(0.0, 0.88, 0.0))
	PlaceholderPalette.box(crow, &"team_blue_light", Vector3(0.16, 0.16, 0.04), Vector3(0.08, 0.92, 0.105), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(crow, &"team_blue_dark", Vector3(0.28, 0.17, 0.15), Vector3(-0.29, 1.02, 0.0))
	PlaceholderPalette.box(crow, &"team_blue_dark", Vector3(0.28, 0.17, 0.15), Vector3(0.29, 1.02, 0.0))
	PlaceholderPalette.sphere(crow, &"hay", 0.075, 0.16, Vector3(-0.42, 1.03, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(crow, &"hay", 0.075, 0.16, Vector3(0.42, 1.03, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(crow, &"rope", Vector3(0.20, 0.06, 0.21), Vector3(0.0, 0.67, 0.0))
	PlaceholderPalette.sphere(crow, &"canvas", 0.145, 0.29, Vector3(0.0, 1.28, 0.0), Vector3.ZERO, 7, 3)
	PlaceholderPalette.box(crow, &"soot", Vector3(0.045, 0.045, 0.03), Vector3(-0.055, 1.32, 0.135))
	PlaceholderPalette.box(crow, &"soot", Vector3(0.045, 0.045, 0.03), Vector3(0.055, 1.32, 0.135))
	PlaceholderPalette.box(crow, &"soot", Vector3(0.13, 0.03, 0.03), Vector3(0.0, 1.23, 0.135))
	PlaceholderPalette.cylinder(crow, &"thatch", 0.24, 0.25, 0.05, Vector3(0.0, 1.43, 0.0), Vector3(0.0, 0.0, 8.0), 9)
	PlaceholderPalette.cylinder(crow, &"thatch", 0.03, 0.16, 0.26, Vector3(0.01, 1.58, 0.0), Vector3(0.0, 0.0, 8.0), 8)
	PlaceholderPalette.box(crow, &"plank", Vector3(0.13, 0.075, 0.13), Vector3(0.0, 1.47, 0.0))
	# Three raised crop beds: golden wheat rows flanking a cabbage row.
	for row_i: int in range(3):
		var row_z: float = 0.46 + 0.31 * float(row_i)
		PlaceholderPalette.box(root, &"leather_dark", Vector3(1.32, 0.09, 0.22), Vector3(-0.64, 0.145, row_z))
		for plant_i: int in range(4):
			var plant_x: float = -1.12 + 0.32 * float(plant_i)
			if row_i == 1:
				PlaceholderPalette.sphere(root, &"forest_light", 0.105, 0.20, Vector3(plant_x, 0.29, row_z), Vector3.ZERO, 7, 3)
				PlaceholderPalette.sphere(root, &"leaf_green", 0.065, 0.10, Vector3(plant_x + 0.05, 0.34, row_z + 0.04), Vector3.ZERO, 5, 2)
			else:
				_add_wheat_tuft(root, Vector3(plant_x, 0.18, row_z), 0.86)
	# Split-rail fence along the front of the field with a tiny blue ribbon.
	for post_x: float in [-1.30, -0.58, 0.14]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.095, 0.46, 0.095), Vector3(post_x, 0.33, 1.30))
		PlaceholderPalette.prism(root, &"wood_light", Vector3(0.10, 0.12, 0.10), Vector3(post_x, 0.60, 1.30))
	PlaceholderPalette.box(root, &"wood_light", Vector3(1.56, 0.06, 0.055), Vector3(-0.58, 0.26, 1.30))
	PlaceholderPalette.box(root, &"wood_light", Vector3(1.56, 0.06, 0.055), Vector3(-0.58, 0.42, 1.30))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.14, 0.11, 0.03), Vector3(0.26, 0.47, 1.30))
	PlaceholderPalette.prism(root, &"team_blue_dark", Vector3(0.14, 0.10, 0.03), Vector3(0.40, 0.47, 1.30), Vector3(0.0, 0.0, 180.0))
	# Milk churn and a pair of golden pumpkins beside the farmyard path.
	PlaceholderPalette.cylinder(root, &"steel", 0.11, 0.14, 0.34, Vector3(0.92, 0.31, 0.86), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"steel_dark", 0.08, 0.11, 0.10, Vector3(0.92, 0.53, 0.86), Vector3.ZERO, 8)
	PlaceholderPalette.torus(root, &"gold", 0.11, 0.15, Vector3(0.92, 0.40, 0.86), Vector3.ZERO, 8, 4)
	PlaceholderPalette.sphere(root, &"gold_ore", 0.14, 0.23, Vector3(0.58, 0.22, 1.12), Vector3.ZERO, 7, 3)
	PlaceholderPalette.sphere(root, &"gold_ore_bright", 0.11, 0.19, Vector3(0.92, 0.20, 1.14), Vector3.ZERO, 7, 3)
	PlaceholderPalette.sphere(root, &"forest_dark", 0.04, 0.07, Vector3(0.58, 0.35, 1.12), Vector3.ZERO, 5, 2)
	return root


# --- Mill -------------------------------------------------------------------

static func _build_mill() -> Node3D:
	var root := CharacterModelFactory._new_root("MillBuildingModel")
	# Broad stone plinth and tapered tower with pale stone bands.
	PlaceholderPalette.cylinder(root, &"stone_dark", 1.06, 1.15, 0.24, Vector3(0.0, 0.12, 0.0), Vector3.ZERO, 12)
	PlaceholderPalette.cylinder(root, &"stone", 0.78, 0.97, 1.50, Vector3(0.0, 0.99, 0.0), Vector3.ZERO, 12)
	PlaceholderPalette.cylinder(root, &"stone_light", 0.955, 0.975, 0.10, Vector3(0.0, 0.36, 0.0), Vector3.ZERO, 12)
	for band_y: float in [0.78, 1.24, 1.68]:
		PlaceholderPalette.torus(root, &"stone_dark", 0.80, 0.87, Vector3(0.0, band_y, 0.0), Vector3.ZERO, 12, 4)
	# Timber upper tower with dark stud framing and a gallery deck.
	PlaceholderPalette.cylinder(root, &"plank", 0.68, 0.82, 1.56, Vector3(0.0, 2.50, 0.0), Vector3.ZERO, 12)
	for stud_i: int in range(4):
		var angle: float = TAU * float(stud_i) / 4.0 + 0.45
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.085, 1.52, 0.085), Vector3(cos(angle) * 0.775, 2.50, sin(angle) * 0.775), Vector3(2.6, -rad_to_deg(angle), 0.0))
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.91, 0.88, 0.11, Vector3(0.0, 1.80, 0.0), Vector3.ZERO, 12)
	PlaceholderPalette.torus(root, &"wood_light", 0.86, 0.93, Vector3(0.0, 1.86, 0.0), Vector3.ZERO, 12, 4)
	for post_i: int in range(6):
		var post_angle: float = TAU * float(post_i) / 6.0 + 0.5
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.055, 0.36, 0.055), Vector3(cos(post_angle) * 0.86, 2.04, sin(post_angle) * 0.86))
	PlaceholderPalette.torus(root, &"wood_light", 0.84, 0.90, Vector3(0.0, 2.22, 0.0), Vector3.ZERO, 12, 4)
	# Red conical cap, gold eave ring, finial and a small blue pennant.
	PlaceholderPalette.cylinder(root, &"roof_red", 0.07, 0.86, 0.68, Vector3(0.0, 3.60, 0.0), Vector3.ZERO, 12)
	PlaceholderPalette.torus(root, &"gold", 0.76, 0.88, Vector3(0.0, 3.28, 0.0), Vector3.ZERO, 12, 4)
	PlaceholderPalette.cylinder(root, &"gold_dark", 0.045, 0.07, 0.20, Vector3(0.0, 4.00, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.075, 0.13, Vector3(0.0, 4.12, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.34, 0.20, 0.035), Vector3(0.22, 4.02, 0.0))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.16, 0.07, 0.04), Vector3(0.18, 4.05, 0.0))
	PlaceholderPalette.prism(root, &"team_blue_dark", Vector3(0.20, 0.20, 0.035), Vector3(0.49, 4.02, 0.0), Vector3(0.0, 0.0, -90.0))
	# Windmill hub, axle and four lattice sails with blue-banded cloth.
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.125, 0.155, 0.52, Vector3(0.0, 3.04, 0.82), Vector3(90.0, 0.0, 0.0), 8)
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.185, 0.185, 0.22, Vector3(0.0, 3.04, 1.02), Vector3(90.0, 0.0, 0.0), 10)
	PlaceholderPalette.torus(root, &"gold", 0.13, 0.21, Vector3(0.0, 3.04, 1.13), Vector3(90.0, 0.0, 0.0), 10, 4)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.085, 0.14, Vector3(0.0, 3.04, 1.15), Vector3.ZERO, 6, 3)
	for sail_i: int in range(4):
		var sail := PlaceholderPalette.group(root, "Sail%d" % sail_i, Vector3(0.0, 3.04, 1.04), Vector3(0.0, 0.0, 45.0 + 90.0 * float(sail_i)))
		PlaceholderPalette.box(sail, &"wood_light", Vector3(0.085, 1.86, 0.075), Vector3(0.0, 0.90, 0.0))
		PlaceholderPalette.box(sail, &"wood_dark", Vector3(0.15, 0.14, 0.10), Vector3(0.0, 0.10, 0.0))
		PlaceholderPalette.sphere(sail, &"gold_bright", 0.055, 0.09, Vector3(0.0, 1.86, 0.0), Vector3.ZERO, 6, 2)
		for panel_i: int in range(3):
			var panel_y: float = 0.46 + 0.48 * float(panel_i)
			PlaceholderPalette.box(sail, &"cloth_cream", Vector3(0.35, 0.42, 0.035), Vector3(0.22, panel_y, 0.0))
			PlaceholderPalette.box(sail, &"wood_dark", Vector3(0.37, 0.045, 0.045), Vector3(0.22, panel_y + 0.21, 0.0))
		PlaceholderPalette.box(sail, &"team_blue", Vector3(0.35, 0.13, 0.04), Vector3(0.22, 1.35, 0.0))
		PlaceholderPalette.box(sail, &"team_blue_light", Vector3(0.36, 0.055, 0.045), Vector3(0.22, 1.22, 0.0))
		PlaceholderPalette.box(sail, &"wood_dark", Vector3(0.045, 1.26, 0.045), Vector3(0.39, 0.88, 0.0))
	# Arched plank door in a pale stone surround, step, blue pentice hood and gold boss.
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.64, 1.06, 0.14), Vector3(0.0, 0.77, 0.955))
	PlaceholderPalette.prism(root, &"stone_light", Vector3(0.64, 0.34, 0.14), Vector3(0.0, 1.30, 0.955))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.44, 0.92, 0.08), Vector3(0.0, 0.70, 1.02))
	PlaceholderPalette.box(root, &"plank", Vector3(0.36, 0.86, 0.05), Vector3(0.0, 0.68, 1.05))
	for strap_y: float in [0.42, 0.94]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.40, 0.06, 0.045), Vector3(0.0, strap_y, 1.07))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.055, 0.09, Vector3(0.11, 0.68, 1.095), Vector3.ZERO, 6, 2)
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.86, 0.10, 0.34), Vector3(0.0, 0.29, 1.14))
	PlaceholderPalette.prism(root, &"team_blue", Vector3(0.92, 0.28, 0.38), Vector3(0.0, 1.58, 1.06))
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.94, 0.09, 0.06), Vector3(0.0, 1.43, 1.235))
	PlaceholderPalette.box(root, &"gold", Vector3(0.96, 0.055, 0.07), Vector3(0.0, 1.40, 1.24))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.085, 0.14, Vector3(0.0, 1.52, 1.26), Vector3.ZERO, 7, 3)
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.20, 0.07, 0.065), Vector3(0.0, 1.58, 1.25))
	# Lit windows on the front and both flanks with blue shutters.
	StructureModelFactory._add_window(root, Vector3(0.0, 1.36, 0.925), 0.24, 0.34, 0.0, true, &"wood_dark")
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.17, 0.44, 0.06), Vector3(side * 0.235, 1.36, 0.925))
		PlaceholderPalette.box(root, &"gold", Vector3(0.18, 0.055, 0.065), Vector3(side * 0.235, 1.56, 0.925))
		StructureModelFactory._add_window(root, Vector3(side * 0.86, 1.34, 0.0), 0.22, 0.34, side * 90.0, true, &"wood_dark")
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.17, 0.44, 0.06), Vector3(side * 0.865, 1.34, 0.235), Vector3(0.0, side * 90.0, 0.0))
		PlaceholderPalette.box(root, &"gold", Vector3(0.18, 0.055, 0.065), Vector3(side * 0.865, 1.54, 0.235), Vector3(0.0, side * 90.0, 0.0))
	# Grain sacks stacked at the right, one split open with spilled grain.
	StructureModelFactory._add_sack(root, Vector3(1.08, 0.02, 0.92), 0.23)
	StructureModelFactory._add_sack(root, Vector3(1.20, 0.02, 0.60), 0.21, &"canvas_dark")
	StructureModelFactory._add_sack(root, Vector3(0.92, 0.02, 1.17), 0.19)
	StructureModelFactory._add_sack(root, Vector3(1.06, 0.40, 0.80), 0.19, &"canvas_dark")
	PlaceholderPalette.sphere(root, &"gold", 0.17, 0.09, Vector3(0.70, 0.16, 1.20), Vector3.ZERO, 8, 3)
	PlaceholderPalette.cylinder(root, &"canvas", 0.16, 0.13, 0.20, Vector3(0.70, 0.20, 1.14), Vector3(96.0, 0.0, 0.0), 7)
	# Upright millstone on a timber cradle at the left front.
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.30, 0.34, 0.16, Vector3(-1.02, 0.10, 1.02), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"stone_light", 0.37, 0.37, 0.15, Vector3(-1.02, 0.49, 1.02), Vector3(90.0, 0.0, 0.0), 12)
	PlaceholderPalette.cylinder(root, &"stone_dark", 0.10, 0.10, 0.17, Vector3(-1.02, 0.49, 1.02), Vector3(90.0, 0.0, 0.0), 8)
	PlaceholderPalette.box(root, &"gold", Vector3(0.08, 0.34, 0.17), Vector3(-1.02, 0.26, 1.02))
	return root


# --- Hunting Lodge ----------------------------------------------------------

## Compact rack bow: grip, two swept limbs, tip caps and a taut string. 7 meshes.
static func _add_rack_bow(parent: Node3D, node_name: String, pos: Vector3, rot_deg: Vector3, scale_f: float = 1.0) -> Node3D:
	var bow := PlaceholderPalette.group(parent, node_name, pos, rot_deg)
	PlaceholderPalette.box(bow, &"wood_dark", Vector3(0.075, 0.26, 0.085) * scale_f, Vector3.ZERO)
	PlaceholderPalette.box(bow, &"wood_light", Vector3(0.06, 0.56, 0.07) * scale_f, Vector3(-0.10 * scale_f, 0.36 * scale_f, 0.0), Vector3(0.0, 0.0, 22.0))
	PlaceholderPalette.box(bow, &"wood_light", Vector3(0.06, 0.56, 0.07) * scale_f, Vector3(-0.10 * scale_f, -0.36 * scale_f, 0.0), Vector3(0.0, 0.0, -22.0))
	PlaceholderPalette.box(bow, &"team_blue", Vector3(0.085, 0.09, 0.095) * scale_f, Vector3(0.0, 0.05, 0.0))
	PlaceholderPalette.box(bow, &"gold", Vector3(0.07, 0.07, 0.08) * scale_f, Vector3(-0.21 * scale_f, 0.61 * scale_f, 0.0))
	PlaceholderPalette.box(bow, &"gold", Vector3(0.07, 0.07, 0.08) * scale_f, Vector3(-0.21 * scale_f, -0.61 * scale_f, 0.0))
	PlaceholderPalette.box(bow, &"rope", Vector3(0.025, 1.20, 0.025) * scale_f, Vector3(0.13 * scale_f, 0.0, 0.0))
	return bow


## Compact hip quiver: tapered leather tube, rim and three blue-fletched arrows. 8 meshes.
static func _add_rack_quiver(parent: Node3D, node_name: String, pos: Vector3, rot_deg: Vector3) -> Node3D:
	var quiver := PlaceholderPalette.group(parent, node_name, pos, rot_deg)
	PlaceholderPalette.cylinder(quiver, &"leather_dark", 0.075, 0.055, 0.46, Vector3(0.0, 0.0, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.torus(quiver, &"gold", 0.06, 0.10, Vector3(0.0, 0.22, 0.0), Vector3.ZERO, 8, 4)
	for arrow_i: int in range(3):
		var ax: float = -0.04 + 0.04 * float(arrow_i)
		PlaceholderPalette.cylinder(quiver, &"wood_light", 0.016, 0.016, 0.26, Vector3(ax, 0.32, 0.01 * float(arrow_i)), Vector3.ZERO, 5)
		PlaceholderPalette.box(quiver, &"team_blue", Vector3(0.055, 0.12, 0.055), Vector3(ax, 0.43, 0.01 * float(arrow_i)))
	return quiver


static func _build_hunting_lodge() -> Node3D:
	var root := CharacterModelFactory._new_root("HuntingLodgeBuildingModel")
	# Stone footing with a timber deck edge and a small entry step.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.56, 0.20, 2.34), Vector3(0.0, 0.10, -0.14))
	PlaceholderPalette.box(root, &"stone", Vector3(2.62, 0.08, 0.30), Vector3(0.0, 0.12, 0.90))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.84, 0.10, 0.34), Vector3(-0.28, 0.10, 1.10))
	# Log cabin walls with notched log ends at every corner.
	PlaceholderPalette.box(root, &"wood", Vector3(1.60, 1.58, 1.32), Vector3(-0.28, 1.00, -0.34))
	for corner_x: float in [-1.08, 0.52]:
		for corner_z: float in [-1.00, 0.32]:
			for log_i: int in range(2):
				var log_y: float = 0.48 + 0.62 * float(log_i)
				PlaceholderPalette.cylinder(root, &"log_end", 0.105, 0.105, 0.15, Vector3(corner_x + 0.02, log_y, corner_z), Vector3(0.0, 0.0, 90.0), 8)
				PlaceholderPalette.cylinder(root, &"wood_dark", 0.085, 0.085, 0.17, Vector3(corner_x - 0.02, log_y + 0.22, corner_z), Vector3(90.0, 0.0, 0.0), 8)
	# Steep moss-flecked roof, pale gable, ridge beam and gold finials.
	PlaceholderPalette.prism(root, &"roof_green", Vector3(2.06, 0.96, 1.64), Vector3(-0.28, 2.28, -0.34))
	PlaceholderPalette.prism(root, &"wood_light", Vector3(1.38, 0.62, 1.66), Vector3(-0.28, 2.14, -0.34))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.15, 0.13, 1.74), Vector3(-0.28, 2.74, -0.34))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.07, 0.12, Vector3(-0.28, 2.76, -1.20), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.07, 0.12, Vector3(-0.28, 2.76, 0.52), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(root, &"moss", Vector3(0.52, 0.055, 0.42), Vector3(-0.86, 2.36, -0.08), Vector3(0.0, 0.0, 42.0))
	PlaceholderPalette.box(root, &"moss", Vector3(0.40, 0.055, 0.36), Vector3(0.22, 2.38, -0.62), Vector3(0.0, 0.0, -42.0))
	PlaceholderPalette.prism(root, &"roof_green", Vector3(0.34, 0.26, 0.30), Vector3(-0.02, 2.42, -0.20), Vector3(0.0, 0.0, 86.0))
	# Stone chimney with cap and drifting smoke.
	PlaceholderPalette.box(root, &"stone", Vector3(0.34, 0.92, 0.34), Vector3(0.14, 2.24, -0.66))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.44, 0.10, 0.44), Vector3(0.14, 2.74, -0.66))
	PlaceholderPalette.sphere(root, &"soot", 0.12, 0.10, Vector3(0.14, 2.80, -0.66), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"smoke", 0.12, 0.21, Vector3(0.26, 3.12, -0.72), Vector3.ZERO, 7, 3)
	# Plank door with pale frame, iron straps, blue shield plaque and gold boss.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.56, 0.98, 0.08), Vector3(-0.28, 0.72, 0.335))
	PlaceholderPalette.box(root, &"plank", Vector3(0.46, 0.90, 0.05), Vector3(-0.28, 0.70, 0.365))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.095, 1.08, 0.12), Vector3(-0.60, 0.75, 0.34))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.095, 1.08, 0.12), Vector3(0.04, 0.75, 0.34))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.86, 0.11, 0.14), Vector3(-0.28, 1.30, 0.345))
	for hinge_y: float in [0.44, 0.96]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.42, 0.06, 0.045), Vector3(-0.28, hinge_y, 0.39))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.32, 0.36, 0.045), Vector3(-0.28, 0.86, 0.405))
	PlaceholderPalette.box(root, &"gold", Vector3(0.35, 0.065, 0.05), Vector3(-0.28, 0.86, 0.415))
	PlaceholderPalette.box(root, &"gold", Vector3(0.065, 0.39, 0.05), Vector3(-0.28, 0.86, 0.415))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.06, 0.10, Vector3(-0.06, 0.74, 0.43), Vector3.ZERO, 6, 2)
	# Front window with blue shutters and a right-flank window under the eave.
	StructureModelFactory._add_window(root, Vector3(0.22, 1.14, 0.34), 0.26, 0.30, 0.0, true, &"wood_dark")
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.13, 0.36, 0.055), Vector3(0.22 + side * 0.215, 1.14, 0.35))
		PlaceholderPalette.box(root, &"gold", Vector3(0.14, 0.05, 0.06), Vector3(0.22 + side * 0.215, 1.32, 0.35))
	StructureModelFactory._add_window(root, Vector3(0.53, 1.22, -0.34), 0.24, 0.30, 90.0, true, &"wood_dark")
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.12, 0.36, 0.055), Vector3(0.535, 1.22, -0.14), Vector3(0.0, 90.0, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.12, 0.36, 0.055), Vector3(0.535, 1.22, -0.54), Vector3(0.0, 90.0, 0.0))
	# Trophy antlers mounted on a carved plaque in the gable above the door.
	var antlers := PlaceholderPalette.group(root, "AntlerTrophy", Vector3(-0.28, 2.04, 0.46))
	PlaceholderPalette.box(antlers, &"wood_dark", Vector3(0.28, 0.32, 0.09), Vector3(0.0, 0.0, 0.0))
	PlaceholderPalette.sphere(antlers, &"bone", 0.115, 0.21, Vector3(0.0, 0.02, 0.10), Vector3.ZERO, 7, 3)
	PlaceholderPalette.prism(antlers, &"bone", Vector3(0.16, 0.18, 0.12), Vector3(0.0, -0.12, 0.11), Vector3(0.0, 0.0, 180.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.cylinder(antlers, &"bone", 0.035, 0.055, 0.34, Vector3(side * 0.20, 0.14, 0.12), Vector3(0.0, 0.0, side * -42.0), 6)
		PlaceholderPalette.cylinder(antlers, &"bone", 0.022, 0.04, 0.36, Vector3(side * 0.40, 0.34, 0.13), Vector3(0.0, 0.0, side * -16.0), 6)
		PlaceholderPalette.cylinder(antlers, &"bone", 0.018, 0.032, 0.26, Vector3(side * 0.50, 0.48, 0.13), Vector3(0.0, 0.0, side * 26.0), 5)
		PlaceholderPalette.cylinder(antlers, &"bone", 0.02, 0.036, 0.28, Vector3(side * 0.34, 0.48, 0.13), Vector3(0.0, 0.0, side * 12.0), 5)
	# A-frame drying rack with three pelts hung from a lashed pole.
	var rack := PlaceholderPalette.group(root, "DryingRack", Vector3(0.0, 0.20, 0.70))
	for post_x: float in [0.64, 1.36]:
		PlaceholderPalette.box(rack, &"wood_dark", Vector3(0.085, 1.38, 0.085), Vector3(post_x, 0.69, 0.0))
		PlaceholderPalette.box(rack, &"wood", Vector3(0.075, 0.66, 0.075), Vector3(post_x, 0.28, 0.24), Vector3(-40.0, 0.0, 0.0))
		PlaceholderPalette.box(rack, &"gold", Vector3(0.11, 0.07, 0.11), Vector3(post_x, 1.28, 0.0))
	PlaceholderPalette.box(rack, &"wood_light", Vector3(0.94, 0.07, 0.07), Vector3(1.0, 1.28, 0.0))
	for pelt_i: int in range(3):
		var pelt_x: float = 0.80 + 0.20 * float(pelt_i)
		var pelt_mat: StringName = [&"fur", &"deer_coat", &"fur_dark"][pelt_i]
		PlaceholderPalette.box(rack, pelt_mat, Vector3(0.175, 0.50, 0.055), Vector3(pelt_x, 0.98, 0.02))
		PlaceholderPalette.box(rack, &"fur_dark" if pelt_i != 2 else &"fur", Vector3(0.12, 0.14, 0.06), Vector3(pelt_x, 1.15, 0.025))
		PlaceholderPalette.prism(rack, pelt_mat, Vector3(0.175, 0.16, 0.055), Vector3(pelt_x, 0.68, 0.02), Vector3(0.0, 0.0, 180.0))
	# Pelt stretching frame propped up on the left of the porch.
	var stretch := PlaceholderPalette.group(root, "StretchingFrame", Vector3(-1.02, 0.70, 0.62), Vector3(-10.0, 12.0, 0.0))
	PlaceholderPalette.box(stretch, &"wood_light", Vector3(0.07, 0.94, 0.07), Vector3(-0.36, 0.0, 0.0))
	PlaceholderPalette.box(stretch, &"wood_light", Vector3(0.07, 0.94, 0.07), Vector3(0.36, 0.0, 0.0))
	PlaceholderPalette.box(stretch, &"wood_light", Vector3(0.80, 0.07, 0.07), Vector3(0.0, 0.44, 0.0))
	PlaceholderPalette.box(stretch, &"wood_light", Vector3(0.80, 0.07, 0.07), Vector3(0.0, -0.44, 0.0))
	PlaceholderPalette.box(stretch, &"deer_coat", Vector3(0.64, 0.78, 0.045), Vector3(0.0, 0.0, 0.02))
	PlaceholderPalette.box(stretch, &"fur", Vector3(0.30, 0.42, 0.05), Vector3(0.0, -0.06, 0.025))
	PlaceholderPalette.box(stretch, &"fur_dark", Vector3(0.20, 0.18, 0.055), Vector3(0.0, 0.24, 0.03))
	# Bow rack: timber stand, two longbows and a hip quiver of blue-fletched arrows.
	var bows := PlaceholderPalette.group(root, "BowRack", Vector3(0.24, 0.20, 0.86))
	PlaceholderPalette.box(bows, &"wood_dark", Vector3(0.44, 0.10, 0.28), Vector3(0.0, 0.05, 0.0))
	PlaceholderPalette.box(bows, &"wood", Vector3(0.075, 0.94, 0.075), Vector3(-0.17, 0.50, 0.0))
	PlaceholderPalette.box(bows, &"wood", Vector3(0.075, 0.94, 0.075), Vector3(0.17, 0.50, 0.0))
	PlaceholderPalette.box(bows, &"wood_light", Vector3(0.46, 0.07, 0.07), Vector3(0.0, 0.98, 0.0))
	_add_rack_bow(root, "RackBowLeft", Vector3(0.08, 0.86, 0.90), Vector3(-8.0, 0.0, -10.0), 0.72)
	_add_rack_bow(root, "RackBowRight", Vector3(0.22, 0.84, 0.94), Vector3(-8.0, 0.0, 9.0), 0.68)
	_add_rack_quiver(root, "BowRackQuiver", Vector3(0.40, 0.52, 0.88), Vector3(0.0, 0.0, -14.0))
	# Stacked firewood against the right cabin wall.
	for log_i: int in range(3):
		PlaceholderPalette.cylinder(root, &"bark", 0.085, 0.085, 0.62, Vector3(0.68 + 0.17 * float(log_i) + 0.06, 0.29, -0.36), Vector3(90.0, 0.0, 0.0), 7)
		PlaceholderPalette.cylinder(root, &"log_end", 0.07, 0.07, 0.64, Vector3(0.68 + 0.17 * float(log_i) + 0.06, 0.29, -0.36), Vector3(90.0, 0.0, 0.0), 7)
	for log_i: int in range(2):
		PlaceholderPalette.cylinder(root, &"log_end", 0.075, 0.075, 0.64, Vector3(0.765 + 0.17 * float(log_i), 0.44, -0.36), Vector3(90.0, 0.0, 0.0), 7)
	# Tall blue lodge banner on a timber pole at the right rear corner.
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.055, 0.075, 3.16, Vector3(0.98, 1.78, -0.94), Vector3.ZERO, 7)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.08, 0.14, Vector3(0.98, 3.40, -0.94), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.52, 0.065, 0.07), Vector3(0.72, 3.08, -0.94))
	FrontierStructureFactory._add_wall_banner(root, "LodgeBanner", Vector3(0.72, 2.78, -0.92), 0.42, 0.56)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.prism(root, &"bone", Vector3(0.075, 0.26, 0.07), Vector3(0.98 + side * 0.14, 3.46, -0.94), Vector3(0.0, 0.0, side * 24.0))
	return root


# --- Grand Armory -----------------------------------------------------------

static func _build_grand_armory() -> Node3D:
	var root := CharacterModelFactory._new_root("GrandArmoryBuildingModel")
	# Dressed stone plinth and two shallow entry steps.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(3.00, 0.24, 2.72), Vector3(0.0, 0.12, -0.10))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.74, 0.10, 0.34), Vector3(0.0, 0.05, 1.36))
	PlaceholderPalette.box(root, &"stone", Vector3(1.50, 0.10, 0.32), Vector3(0.0, 0.15, 1.30))
	# Tall stone keep with corner quoins, string courses and a corbelled parapet.
	PlaceholderPalette.box(root, &"stone", Vector3(2.12, 2.24, 1.94), Vector3(0.0, 1.36, -0.32))
	for corner_x: float in [-1.00, 1.00]:
		for corner_z: float in [-1.22, 0.58]:
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.21, 2.26, 0.21), Vector3(corner_x, 1.36, corner_z))
	for course_y: float in [1.16, 2.00]:
		PlaceholderPalette.box(root, &"stone_dark", Vector3(2.16, 0.13, 1.98), Vector3(0.0, course_y, -0.32))
	PlaceholderPalette.box(root, &"stone_light", Vector3(2.26, 0.16, 2.08), Vector3(0.0, 2.56, -0.32))
	# Steep slate roof, pale gable, ridge beam and gold finials.
	PlaceholderPalette.prism(root, &"roof_slate", Vector3(2.28, 1.42, 2.04), Vector3(0.0, 3.19, -0.32))
	PlaceholderPalette.prism(root, &"stone_light", Vector3(1.68, 0.86, 2.06), Vector3(0.0, 2.96, -0.32))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.16, 0.14, 2.14), Vector3(0.0, 3.90, -0.32))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.08, 0.14, Vector3(0.0, 3.92, -1.36), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.08, 0.14, Vector3(0.0, 3.92, 0.72), Vector3.ZERO, 6, 3)
	# Twin round flanking towers with slit windows, battlements and blue-rimmed cone caps.
	for side: float in [-1.0, 1.0]:
		var tower_x: float = side * 1.20
		PlaceholderPalette.cylinder(root, &"stone_dark", 0.50, 0.54, 0.36, Vector3(tower_x, 0.42, 0.46), Vector3.ZERO, 12)
		PlaceholderPalette.cylinder(root, &"stone", 0.40, 0.47, 3.30, Vector3(tower_x, 1.89, 0.46), Vector3.ZERO, 12)
		PlaceholderPalette.torus(root, &"stone_light", 0.36, 0.43, Vector3(tower_x, 2.08, 0.46), Vector3.ZERO, 12, 4)
		PlaceholderPalette.box(root, &"soot", Vector3(0.09, 0.42, 0.07), Vector3(tower_x, 1.56, 0.90))
		PlaceholderPalette.box(root, &"soot", Vector3(0.07, 0.36, 0.07), Vector3(tower_x, 2.58, 0.855))
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.13, 0.08, 0.13), Vector3(tower_x, 1.78, 0.905))
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.11, 0.07, 0.13), Vector3(tower_x, 2.77, 0.86))
		PlaceholderPalette.cylinder(root, &"stone_light", 0.47, 0.44, 0.18, Vector3(tower_x, 3.60, 0.46), Vector3.ZERO, 12)
		for merlon_i: int in range(4):
			var merlon_angle: float = TAU * float(merlon_i) / 4.0 + 0.4
			PlaceholderPalette.box(root, &"stone", Vector3(0.17, 0.26, 0.17), Vector3(tower_x + cos(merlon_angle) * 0.34, 3.80, 0.46 + sin(merlon_angle) * 0.34))
		PlaceholderPalette.cylinder(root, &"roof_slate", 0.02, 0.50, 0.82, Vector3(tower_x, 4.23, 0.46), Vector3.ZERO, 12)
		PlaceholderPalette.torus(root, &"team_blue", 0.42, 0.52, Vector3(tower_x, 3.84, 0.46), Vector3.ZERO, 12, 4)
		PlaceholderPalette.torus(root, &"gold", 0.24, 0.30, Vector3(tower_x, 4.24, 0.46), Vector3.ZERO, 12, 4)
		PlaceholderPalette.sphere(root, &"gold_bright", 0.07, 0.13, Vector3(tower_x, 4.68, 0.46), Vector3.ZERO, 6, 3)
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.22, 0.52, 0.045), Vector3(tower_x, 2.42, 0.90))
		PlaceholderPalette.box(root, &"gold", Vector3(0.24, 0.06, 0.05), Vector3(tower_x, 2.16, 0.90))
		PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.10, 0.36, 0.05), Vector3(tower_x, 2.42, 0.905))
	# Grand gate: pale stone surround and arch, plank doors, iron straps and gold portcullis.
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.38, 1.72, 0.16), Vector3(0.0, 1.10, 0.64))
	PlaceholderPalette.prism(root, &"stone_light", Vector3(1.38, 0.56, 0.16), Vector3(0.0, 2.04, 0.64))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.20, 0.24, 0.10), Vector3(0.0, 2.14, 0.73), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"soot", Vector3(0.86, 1.48, 0.06), Vector3(0.0, 1.04, 0.71))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.41, 1.44, 0.07), Vector3(side * 0.215, 1.03, 0.75))
		PlaceholderPalette.box(root, &"plank", Vector3(0.35, 1.36, 0.045), Vector3(side * 0.215, 1.01, 0.78))
		for strap_y: float in [0.58, 1.40]:
			PlaceholderPalette.box(root, &"iron_dark", Vector3(0.41, 0.075, 0.05), Vector3(side * 0.215, strap_y, 0.805))
		PlaceholderPalette.torus(root, &"gold", 0.05, 0.09, Vector3(side * 0.07, 1.02, 0.815), Vector3(90.0, 0.0, 0.0), 8, 4)
	for bar_x: float in [-0.27, 0.0, 0.27]:
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.055, 1.52, 0.055), Vector3(bar_x, 1.06, 0.84))
		PlaceholderPalette.prism(root, &"steel_light", Vector3(0.10, 0.16, 0.06), Vector3(bar_x, 0.30, 0.84), Vector3(0.0, 0.0, 180.0))
	for rail_y: float in [0.72, 1.24]:
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.88, 0.06, 0.06), Vector3(0.0, rail_y, 0.85))
		PlaceholderPalette.box(root, &"gold", Vector3(0.10, 0.09, 0.07), Vector3(-0.27, rail_y, 0.855))
		PlaceholderPalette.box(root, &"gold", Vector3(0.10, 0.09, 0.07), Vector3(0.27, rail_y, 0.855))
	# Blue-and-gold gate banner and crossed swords mounted on the roof gable.
	FrontierStructureFactory._add_wall_banner(root, "ArmoryGateBanner", Vector3(0.0, 2.84, 0.76), 0.56, 0.64)
	for side: float in [-1.0, 1.0]:
		var sword := PlaceholderPalette.group(root, "GableSword" + ("Right" if side > 0.0 else "Left"), Vector3(0.0, 3.50, 0.76), Vector3(0.0, 0.0, side * 34.0))
		PlaceholderPalette.box(sword, &"leather_dark", Vector3(0.07, 0.24, 0.07), Vector3(0.0, -0.44, 0.0))
		PlaceholderPalette.sphere(sword, &"gold_bright", 0.06, 0.11, Vector3(0.0, -0.58, 0.0), Vector3.ZERO, 6, 2)
		PlaceholderPalette.box(sword, &"gold", Vector3(0.34, 0.075, 0.09), Vector3(0.0, -0.30, 0.0))
		PlaceholderPalette.box(sword, &"steel_light", Vector3(0.13, 0.68, 0.05), Vector3(0.0, 0.06, 0.0))
		PlaceholderPalette.box(sword, &"steel_dark", Vector3(0.04, 0.60, 0.055), Vector3(0.0, 0.05, 0.0))
		PlaceholderPalette.prism(sword, &"steel_light", Vector3(0.13, 0.20, 0.05), Vector3(0.0, 0.50, 0.0))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.13, 0.12, Vector3(0.0, 3.52, 0.83), Vector3.ZERO, 8, 3)
	PlaceholderPalette.sphere(root, &"team_blue_light", 0.07, 0.08, Vector3(0.0, 3.52, 0.89), Vector3.ZERO, 6, 2)
	# Ridge pole with a long blue war pennant.
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.045, 0.065, 0.86, Vector3(0.0, 4.28, -0.32), Vector3.ZERO, 7)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.075, 0.13, Vector3(0.0, 4.72, -0.32), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.46, 0.27, 0.04), Vector3(0.26, 4.46, -0.32))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.22, 0.10, 0.045), Vector3(0.22, 4.50, -0.32))
	PlaceholderPalette.box(root, &"gold", Vector3(0.48, 0.055, 0.05), Vector3(0.26, 4.62, -0.32))
	PlaceholderPalette.prism(root, &"team_blue_dark", Vector3(0.26, 0.27, 0.04), Vector3(0.62, 4.46, -0.32), Vector3(0.0, 0.0, -90.0))
	# Free-standing weapon rack on the right front: spears with blue pennons and two shields.
	var rack := PlaceholderPalette.group(root, "WeaponRack", Vector3(1.06, 0.24, 1.30), Vector3(0.0, -8.0, 0.0))
	PlaceholderPalette.box(rack, &"wood_dark", Vector3(0.72, 0.10, 0.30), Vector3(0.0, 0.05, 0.0))
	PlaceholderPalette.box(rack, &"wood_dark", Vector3(0.085, 0.94, 0.085), Vector3(-0.29, 0.50, 0.0))
	PlaceholderPalette.box(rack, &"wood_dark", Vector3(0.085, 0.94, 0.085), Vector3(0.29, 0.50, 0.0))
	PlaceholderPalette.box(rack, &"wood_light", Vector3(0.68, 0.075, 0.075), Vector3(0.0, 0.92, 0.0))
	for spear_i: int in range(3):
		var spear_x: float = -0.20 + 0.20 * float(spear_i)
		PlaceholderPalette.cylinder(rack, &"wood_light", 0.026, 0.032, 1.56, Vector3(spear_x, 0.76, 0.08), Vector3(-8.0, 0.0, 0.0), 6)
		PlaceholderPalette.prism(rack, &"steel_light", Vector3(0.11, 0.28, 0.05), Vector3(spear_x, 1.62, 0.19), Vector3(-8.0, 0.0, 0.0))
		PlaceholderPalette.box(rack, &"team_blue", Vector3(0.13, 0.16, 0.03), Vector3(spear_x, 1.44, 0.18), Vector3(-8.0, 0.0, 0.0))
	for shield_x: float in [-0.15, 0.17]:
		PlaceholderPalette.cylinder(rack, &"team_blue", 0.19, 0.19, 0.07, Vector3(shield_x, 0.50, 0.19), Vector3(90.0, 0.0, 0.0), 10)
		PlaceholderPalette.torus(rack, &"gold", 0.17, 0.21, Vector3(shield_x, 0.50, 0.23), Vector3(90.0, 0.0, 0.0), 10, 4)
		PlaceholderPalette.sphere(rack, &"gold_bright", 0.075, 0.09, Vector3(shield_x, 0.50, 0.25), Vector3.ZERO, 6, 2)
	# Field anvil on an oak block and a long-handled forging hammer at the left front.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.44, 0.32, 0.38), Vector3(-1.02, 0.40, 1.30))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.46, 0.15, 0.26), Vector3(-1.02, 0.63, 1.30))
	PlaceholderPalette.prism(root, &"steel", Vector3(0.34, 0.15, 0.20), Vector3(-1.38, 0.66, 1.30), Vector3(0.0, 0.0, 90.0))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.30, 0.07, 0.22), Vector3(-1.02, 0.73, 1.30))
	PlaceholderPalette.cylinder(root, &"wood_light", 0.035, 0.04, 0.92, Vector3(-0.74, 0.62, 1.40), Vector3(0.0, 0.0, 22.0), 6)
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.24, 0.16, 0.18), Vector3(-0.90, 1.06, 1.40), Vector3(0.0, 0.0, 22.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.24, 0.18, 0.06), Vector3(-1.00, 0.30, 1.495))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.05, 0.08, Vector3(-1.00, 0.36, 1.51), Vector3.ZERO, 5, 2)
	return root


# --- Monastery --------------------------------------------------------------

static func _build_monastery() -> Node3D:
	var root := CharacterModelFactory._new_root("MonasteryBuildingModel")
	# Pale stone plinth, paved forecourt and two shallow steps.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.80, 0.22, 2.50), Vector3(0.0, 0.11, -0.16))
	PlaceholderPalette.box(root, &"stone_light", Vector3(2.50, 0.06, 2.24), Vector3(-0.04, 0.24, -0.16))
	PlaceholderPalette.box(root, &"stone", Vector3(1.10, 0.10, 0.36), Vector3(-0.22, 0.05, 1.22))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.94, 0.10, 0.32), Vector3(-0.22, 0.15, 1.16))
	# Nave hall with buttresses, steep slate roof and pale stone gable.
	PlaceholderPalette.box(root, &"stone", Vector3(1.86, 1.86, 1.66), Vector3(-0.22, 1.15, -0.24))
	for buttress_x: float in [-1.02, -0.62, -0.18, 0.26]:
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.19, 1.76, 0.16), Vector3(buttress_x, 1.10, 0.61))
		PlaceholderPalette.prism(root, &"stone_light", Vector3(0.19, 0.26, 0.16), Vector3(buttress_x, 2.10, 0.61))
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.24, 0.12, 0.21), Vector3(buttress_x, 0.30, 0.62))
	PlaceholderPalette.prism(root, &"roof_slate", Vector3(2.02, 1.12, 1.82), Vector3(-0.22, 2.64, -0.24))
	PlaceholderPalette.prism(root, &"stone_light", Vector3(1.58, 0.80, 1.84), Vector3(-0.22, 2.46, -0.24))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.14, 0.13, 1.90), Vector3(-0.22, 3.20, -0.24))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.07, 0.12, Vector3(-0.22, 3.22, -1.14), Vector3.ZERO, 6, 3)
	# Arched lancet windows along the left flank with stained glass and stone mullions.
	for win_z: float in [-0.78, -0.22, 0.34]:
		var win := PlaceholderPalette.group(root, "LancetWindow", Vector3(-1.155, 1.36, win_z), Vector3(0.0, -90.0, 0.0))
		PlaceholderPalette.box(win, &"stone_light", Vector3(0.42, 0.86, 0.08), Vector3(0.0, 0.0, 0.0))
		PlaceholderPalette.prism(win, &"stone_light", Vector3(0.42, 0.28, 0.08), Vector3(0.0, 0.57, 0.0))
		PlaceholderPalette.box(win, &"window_glow", Vector3(0.26, 0.74, 0.10), Vector3(0.0, -0.02, 0.005))
		PlaceholderPalette.prism(win, &"window_glow", Vector3(0.26, 0.22, 0.10), Vector3(0.0, 0.46, 0.005))
		PlaceholderPalette.box(win, &"team_blue_light", Vector3(0.09, 0.66, 0.105), Vector3(-0.075, -0.02, 0.01))
		PlaceholderPalette.box(win, &"wood_dark", Vector3(0.05, 0.86, 0.11), Vector3(0.03, 0.0, 0.01))
		PlaceholderPalette.box(win, &"wood_dark", Vector3(0.32, 0.055, 0.11), Vector3(0.0, 0.12, 0.01))
		PlaceholderPalette.box(win, &"stone_dark", Vector3(0.52, 0.09, 0.18), Vector3(0.0, -0.50, 0.06))
	# Square bell tower with corner quoins, string course and a blue heraldic banner.
	PlaceholderPalette.box(root, &"stone", Vector3(0.92, 3.30, 0.92), Vector3(0.58, 1.87, -0.50))
	for quoin_x: float in [0.16, 1.00]:
		for quoin_z: float in [-0.92, -0.08]:
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.135, 3.32, 0.135), Vector3(quoin_x, 1.87, quoin_z))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.98, 0.12, 0.98), Vector3(0.58, 2.38, -0.50))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.98, 0.10, 0.98), Vector3(0.58, 0.30, -0.50))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.36, 0.72, 0.045), Vector3(0.58, 1.72, -0.035))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.12, 0.52, 0.05), Vector3(0.58, 1.72, -0.032))
	PlaceholderPalette.box(root, &"gold", Vector3(0.40, 0.06, 0.055), Vector3(0.58, 2.06, -0.035))
	PlaceholderPalette.box(root, &"gold", Vector3(0.40, 0.06, 0.055), Vector3(0.58, 1.38, -0.035))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.075, 0.40, 0.055), Vector3(0.58, 1.72, -0.028))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.24, 0.075, 0.055), Vector3(0.58, 1.80, -0.028))
	# Belfry openings on three faces with an arched frame, pale sills and a bronze bell.
	PlaceholderPalette.box(root, &"soot", Vector3(0.42, 0.56, 0.07), Vector3(0.58, 2.94, -0.025))
	PlaceholderPalette.prism(root, &"soot", Vector3(0.42, 0.24, 0.07), Vector3(0.58, 3.32, -0.025))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.54, 0.08, 0.13), Vector3(0.58, 2.62, -0.03))
	PlaceholderPalette.sphere(root, &"bronze", 0.155, 0.30, Vector3(0.58, 2.94, 0.015), Vector3.ZERO, 8, 4)
	PlaceholderPalette.cylinder(root, &"gold", 0.055, 0.10, 0.10, Vector3(0.58, 3.10, 0.015), Vector3.ZERO, 7)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.40, 0.075, 0.09), Vector3(0.58, 3.19, 0.015))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.045, 0.08, Vector3(0.58, 2.81, 0.025), Vector3.ZERO, 5, 2)
	for side: float in [-1.0, 1.0]:
		var open_x: float = 0.58 + side * 0.462
		PlaceholderPalette.box(root, &"soot", Vector3(0.07, 0.56, 0.42), Vector3(open_x, 2.94, -0.50))
		PlaceholderPalette.prism(root, &"soot", Vector3(0.42, 0.24, 0.07), Vector3(open_x, 3.32, -0.50), Vector3(0.0, 90.0, 0.0))
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.13, 0.08, 0.54), Vector3(0.58 + side * 0.47, 2.62, -0.50))
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.13, 0.74, 0.085), Vector3(0.58 + side * 0.47, 2.98, -0.50 + 0.235 * -1.0))
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.13, 0.74, 0.085), Vector3(0.58 + side * 0.47, 2.98, -0.50 + 0.235))
	# Octagonal slate spire, gold eave ring, finial and cross.
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.08, 0.13, 1.08), Vector3(0.58, 3.58, -0.50))
	PlaceholderPalette.cylinder(root, &"roof_slate", 0.035, 0.70, 1.12, Vector3(0.58, 4.20, -0.50), Vector3.ZERO, 8)
	PlaceholderPalette.torus(root, &"gold", 0.58, 0.73, Vector3(0.58, 3.67, -0.50), Vector3.ZERO, 12, 4)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.08, 0.14, Vector3(0.58, 4.80, -0.50), Vector3.ZERO, 7, 3)
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.07, 0.32, 0.07), Vector3(0.58, 4.99, -0.50))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.24, 0.07, 0.07), Vector3(0.58, 5.04, -0.50))
	PlaceholderPalette.sphere(root, &"team_blue_light", 0.045, 0.07, Vector3(0.58, 4.99, -0.50), Vector3.ZERO, 5, 2)
	# Arched abbey doors: pale stone surround, oak leaves, iron straps, rings and gold cross.
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.98, 1.34, 0.14), Vector3(-0.22, 0.90, 0.60))
	PlaceholderPalette.prism(root, &"stone_light", Vector3(0.98, 0.40, 0.14), Vector3(-0.22, 1.76, 0.60))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.68, 1.18, 0.07), Vector3(-0.22, 0.82, 0.68))
	for leaf_x: float in [-0.39, -0.05]:
		PlaceholderPalette.box(root, &"plank", Vector3(0.30, 1.12, 0.045), Vector3(leaf_x, 0.80, 0.71))
		for strap_y: float in [0.52, 1.20]:
			PlaceholderPalette.box(root, &"iron_dark", Vector3(0.30, 0.07, 0.05), Vector3(leaf_x, strap_y, 0.735))
		PlaceholderPalette.torus(root, &"gold", 0.045, 0.08, Vector3(leaf_x + (0.075 if leaf_x < -0.2 else -0.075), 0.92, 0.75), Vector3(90.0, 0.0, 0.0), 8, 4)
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.065, 0.30, 0.045), Vector3(-0.22, 1.44, 0.725))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.22, 0.065, 0.045), Vector3(-0.22, 1.49, 0.725))
	# Rose window with warm glass, stone ring, wooden tracery and a gold boss.
	PlaceholderPalette.cylinder(root, &"window_glow", 0.185, 0.185, 0.07, Vector3(-0.22, 2.42, 0.695), Vector3(90.0, 0.0, 0.0), 12)
	PlaceholderPalette.torus(root, &"stone_light", 0.175, 0.25, Vector3(-0.22, 2.42, 0.70), Vector3(90.0, 0.0, 0.0), 12, 4)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.36, 0.045, 0.055), Vector3(-0.22, 2.42, 0.735))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.045, 0.36, 0.055), Vector3(-0.22, 2.42, 0.735))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.10, 0.10, 0.06), Vector3(-0.22, 2.42, 0.73), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.06, 0.10, Vector3(-0.22, 2.42, 0.76), Vector3.ZERO, 6, 2)
	# Raised herb beds: one against the nave corner, one beside the forecourt path.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.44, 0.16, 0.44), Vector3(-1.16, 0.30, 0.86))
	PlaceholderPalette.box(root, &"bark", Vector3(0.36, 0.05, 0.36), Vector3(-1.16, 0.39, 0.86))
	PlaceholderPalette.sphere(root, &"heal_green", 0.085, 0.17, Vector3(-1.24, 0.49, 0.76), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"heal_green", 0.085, 0.17, Vector3(-1.08, 0.49, 0.76), Vector3.ZERO, 6, 3)
	PlaceholderPalette.prism(root, &"forest_light", Vector3(0.13, 0.22, 0.13), Vector3(-1.24, 0.52, 0.95))
	PlaceholderPalette.prism(root, &"moss", Vector3(0.13, 0.20, 0.13), Vector3(-1.08, 0.51, 0.95))
	PlaceholderPalette.box(root, &"gold", Vector3(0.10, 0.14, 0.03), Vector3(-1.16, 0.46, 0.635))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.74, 0.16, 0.34), Vector3(-0.94, 0.08, 1.30))
	PlaceholderPalette.box(root, &"bark", Vector3(0.66, 0.05, 0.27), Vector3(-0.94, 0.165, 1.30))
	for herb_x: float in [-1.19, -1.02, -0.86]:
		PlaceholderPalette.sphere(root, &"heal_green" if herb_x > -1.1 else &"forest_light", 0.075, 0.15, Vector3(herb_x, 0.27, 1.30), Vector3.ZERO, 6, 3)
	PlaceholderPalette.cylinder(root, &"forest_dark", 0.025, 0.035, 0.26, Vector3(-0.68, 0.34, 1.30), Vector3.ZERO, 5)
	PlaceholderPalette.prism(root, &"royal_purple", Vector3(0.10, 0.20, 0.10), Vector3(-0.68, 0.54, 1.30))
	PlaceholderPalette.box(root, &"gold", Vector3(0.11, 0.15, 0.03), Vector3(-0.76, 0.29, 1.47))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.11, 0.10, 0.032), Vector3(-0.60, 0.30, 1.475))
	# Wrought-iron path lantern on a timber post with a blue ribbon.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.22, 0.12, 0.22), Vector3(0.64, 0.06, 1.26))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.085, 1.56, 0.085), Vector3(0.64, 0.78, 1.26))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.36, 0.065, 0.065), Vector3(0.80, 1.54, 1.26))
	PlaceholderPalette.prism(root, &"wood_dark", Vector3(0.30, 0.07, 0.065), Vector3(0.74, 1.43, 1.26), Vector3(0.0, 0.0, -38.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.11, 0.18, 0.035), Vector3(0.64, 1.28, 1.31))
	_add_lantern(root, "PathLantern", Vector3(0.95, 1.30, 1.26), 0.85, 0.12)
	return root


# --- Bazaar ---------------------------------------------------------------

## Compact hanging lamp: chain, glowing body, iron cap and base with a gold drop.
static func _add_hanging_lamp(parent: Node3D, node_name: String, pos: Vector3, scale_f: float = 1.0, chain_h: float = 0.16) -> Node3D:
	var lamp := PlaceholderPalette.group(parent, node_name, pos)
	PlaceholderPalette.box(lamp, &"rope", Vector3(0.022, chain_h, 0.022) * scale_f, Vector3(0.0, 0.12 * scale_f + chain_h * 0.5, 0.0))
	PlaceholderPalette.cylinder(lamp, &"iron_dark", 0.08 * scale_f, 0.145 * scale_f, 0.08 * scale_f, Vector3(0.0, 0.11 * scale_f, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.box(lamp, &"window_glow", Vector3(0.17, 0.22, 0.17) * scale_f, Vector3.ZERO)
	PlaceholderPalette.box(lamp, &"iron_dark", Vector3(0.20, 0.035, 0.20) * scale_f, Vector3(0.0, -0.125 * scale_f, 0.0))
	return lamp


static func _build_bazaar() -> Node3D:
	var root := CharacterModelFactory._new_root("BazaarBuildingModel")
	# Stone paving with inlaid checker tiles and a low kerb.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.78, 0.14, 2.64), Vector3(0.0, 0.07, 0.0))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.66, 0.03, 0.66), Vector3(-0.80, 0.15, 0.52))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.66, 0.03, 0.66), Vector3(0.80, 0.15, 0.52))
	PlaceholderPalette.box(root, &"sand", Vector3(0.72, 0.035, 0.72), Vector3(0.0, 0.155, 1.04))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.50, 0.04, 0.50), Vector3(0.0, 0.16, 1.04), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.34, 0.045, 0.34), Vector3(0.0, 0.165, 1.04), Vector3(0.0, 0.0, 45.0))
	# Rear shop house: whitewashed wall, timber frame, flat parapet and arched niches.
	PlaceholderPalette.box(root, &"plaster", Vector3(1.96, 1.72, 0.66), Vector3(0.0, 1.00, -0.86))
	for post_x: float in [-0.96, 0.96]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.11, 1.78, 0.11), Vector3(post_x, 1.02, -0.54))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(2.08, 0.12, 0.78), Vector3(0.0, 1.90, -0.86))
	PlaceholderPalette.box(root, &"stone_light", Vector3(2.14, 0.09, 0.84), Vector3(0.0, 1.98, -0.86))
	PlaceholderPalette.box(root, &"team_blue", Vector3(2.16, 0.055, 0.86), Vector3(0.0, 2.04, -0.86))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.12, 1.74, 0.12), Vector3(-0.98, 1.02, -1.18))
	for arch_x: float in [-0.64, 0.0, 0.64]:
		PlaceholderPalette.box(root, &"soot", Vector3(0.44, 0.74, 0.06), Vector3(arch_x, 1.10, -0.535))
		PlaceholderPalette.prism(root, &"soot", Vector3(0.44, 0.26, 0.06), Vector3(arch_x, 1.60, -0.535))
		PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.10, 0.10, 0.05), Vector3(arch_x, 1.42, -0.50), Vector3(0.0, 0.0, 45.0))
	# Central pavilion: four carved posts, tie beams, blue-and-gold valance and striped cone roof.
	for side: float in [-1.0, 1.0]:
		for post_z: float in [0.18, 1.00]:
			PlaceholderPalette.box(root, &"wood_dark", Vector3(0.115, 2.30, 0.115), Vector3(side * 0.45, 1.29, post_z))
		PlaceholderPalette.box(root, &"wood", Vector3(0.085, 0.085, 0.94), Vector3(side * 0.45, 2.34, 0.59))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.10, 0.12, 0.12), Vector3(0.0, 2.36, 1.00))
	PlaceholderPalette.box(root, &"gold", Vector3(1.16, 0.055, 0.13), Vector3(0.0, 2.44, 1.02))
	for stripe_i: int in range(4):
		var stripe_x: float = -0.36 + 0.24 * float(stripe_i)
		var stripe_mat: StringName = &"team_blue" if stripe_i % 2 == 0 else &"cloth_cream"
		PlaceholderPalette.box(root, stripe_mat, Vector3(0.24, 0.20, 0.045), Vector3(stripe_x, 2.25, 1.065))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.96, 0.10, 0.96), Vector3(0.0, 2.43, 0.59))
	PlaceholderPalette.cylinder(root, &"team_blue", 0.04, 0.88, 0.78, Vector3(0.0, 2.82, 0.59), Vector3.ZERO, 12)
	PlaceholderPalette.torus(root, &"gold", 0.80, 0.91, Vector3(0.0, 2.46, 0.59), Vector3.ZERO, 12, 4)
	PlaceholderPalette.torus(root, &"gold", 0.25, 0.33, Vector3(0.0, 2.98, 0.59), Vector3.ZERO, 12, 4)
	for roof_i: int in range(4):
		var roof_rot: Vector3 = Vector3(-46.0, 90.0 * float(roof_i), 0.0)
		var dir: Vector3 = Vector3(sin(90.0 * float(roof_i) * PI / 180.0), 0.0, cos(90.0 * float(roof_i) * PI / 180.0))
		PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.25, 0.78, 0.045), Vector3(dir.x * 0.45, 2.83, 0.59 + dir.z * 0.45), roof_rot)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.09, 0.16, Vector3(0.0, 3.25, 0.59), Vector3.ZERO, 7, 3)
	PlaceholderPalette.prism(root, &"gold_bright", Vector3(0.17, 0.20, 0.10), Vector3(0.0, 3.35, 0.59))
	PlaceholderPalette.sphere(root, &"team_blue_light", 0.05, 0.08, Vector3(0.0, 3.35, 0.65), Vector3.ZERO, 6, 2)
	_add_hanging_lamp(root, "PavilionLampLeft", Vector3(-0.28, 2.10, 1.07), 0.9, 0.18)
	_add_hanging_lamp(root, "PavilionLampRight", Vector3(0.28, 2.10, 1.07), 0.9, 0.18)
	# Left bay: blue-and-cream striped awning over a spice counter with sacks and baskets.
	for side: float in [-1.0, 1.0]:
		for post_z: float in [-0.18, 1.12]:
			PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 1.92, 0.10), Vector3(-0.95 + side * 0.38, 1.10, post_z))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.095, 0.095, 1.38), Vector3(-0.95 + side * 0.38, 2.04, 0.47))
	PlaceholderPalette.box(root, &"wood", Vector3(0.84, 0.085, 0.085), Vector3(-0.95, 2.04, 1.12))
	var awning_l := PlaceholderPalette.group(root, "AwningLeft", Vector3(-0.95, 2.13, 0.47), Vector3(8.0, 0.0, 0.0))
	for stripe_i: int in range(3):
		var stripe_x: float = -0.313 + 0.313 * float(stripe_i)
		var mat_l: StringName = &"team_blue" if stripe_i % 2 == 0 else &"cloth_cream"
		var mat_d: StringName = &"team_blue_dark" if stripe_i % 2 == 0 else &"gold"
		PlaceholderPalette.box(awning_l, mat_l, Vector3(0.313, 0.065, 1.58), Vector3(stripe_x, 0.0, 0.0))
		PlaceholderPalette.box(awning_l, mat_d, Vector3(0.313, 0.19, 0.05), Vector3(stripe_x, -0.11, 0.79))
		PlaceholderPalette.prism(awning_l, mat_l, Vector3(0.313, 0.12, 0.05), Vector3(stripe_x, -0.265, 0.79), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(awning_l, &"gold", Vector3(0.98, 0.055, 0.07), Vector3(0.0, 0.05, 0.0))
	PlaceholderPalette.box(root, &"wood", Vector3(0.76, 0.12, 0.40), Vector3(-0.95, 0.86, 0.72))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.80, 0.42, 0.055), Vector3(-0.95, 0.59, 0.94))
	PlaceholderPalette.box(root, &"gold", Vector3(0.82, 0.06, 0.06), Vector3(-0.95, 0.38, 0.94))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.20, 0.20, 0.06), Vector3(-0.95, 0.59, 0.945), Vector3(0.0, 0.0, 45.0))
	StructureModelFactory._add_sack(root, Vector3(-1.20, 0.16, 0.62), 0.17, &"canvas_dark")
	StructureModelFactory._add_sack(root, Vector3(-1.32, 0.16, 0.14), 0.19)
	PlaceholderPalette.cylinder(root, &"thatch", 0.17, 0.12, 0.14, Vector3(-0.72, 1.00, 0.72), Vector3.ZERO, 8)
	PlaceholderPalette.sphere(root, &"gold_ore", 0.11, 0.10, Vector3(-0.76, 1.09, 0.72), Vector3.ZERO, 6, 2)
	PlaceholderPalette.box(root, &"gold", Vector3(0.16, 0.10, 0.035), Vector3(-0.72, 0.99, 0.93))
	_add_hanging_lamp(root, "LeftBayLamp", Vector3(-1.24, 1.80, 1.14), 0.82, 0.14)
	# Right bay: gold-and-crimson awning with hanging carpets and a rug-draped counter.
	for side: float in [-1.0, 1.0]:
		for post_z: float in [-0.18, 1.12]:
			PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 1.98, 0.10), Vector3(0.95 + side * 0.38, 1.13, post_z))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.095, 0.095, 1.38), Vector3(0.95 + side * 0.38, 2.10, 0.47))
	PlaceholderPalette.box(root, &"wood", Vector3(0.84, 0.085, 0.085), Vector3(0.95, 2.10, 1.12))
	var awning_r := PlaceholderPalette.group(root, "AwningRight", Vector3(0.95, 2.20, 0.47), Vector3(9.0, 0.0, 0.0))
	for stripe_i: int in range(3):
		var stripe_x: float = -0.313 + 0.313 * float(stripe_i)
		var mat_r: StringName = &"gold" if stripe_i % 2 == 0 else &"crimson"
		var mat_rd: StringName = &"gold_dark" if stripe_i % 2 == 0 else &"cloth_wine"
		PlaceholderPalette.box(awning_r, mat_r, Vector3(0.313, 0.065, 1.58), Vector3(stripe_x, 0.0, 0.0))
		PlaceholderPalette.prism(awning_r, mat_rd, Vector3(0.313, 0.22, 0.05), Vector3(stripe_x, -0.16, 0.79), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(awning_r, &"team_blue", Vector3(0.98, 0.06, 0.07), Vector3(0.0, 0.055, 0.0))
	PlaceholderPalette.box(root, &"wood", Vector3(0.76, 0.12, 0.40), Vector3(0.95, 0.88, 0.72))
	PlaceholderPalette.box(root, &"cloth_wine", Vector3(0.78, 0.58, 0.055), Vector3(0.95, 0.62, 0.93))
	PlaceholderPalette.box(root, &"gold", Vector3(0.80, 0.07, 0.065), Vector3(0.95, 0.35, 0.935))
	PlaceholderPalette.box(root, &"teal", Vector3(0.15, 0.48, 0.06), Vector3(0.76, 0.62, 0.935))
	PlaceholderPalette.box(root, &"royal_purple", Vector3(0.15, 0.48, 0.06), Vector3(1.14, 0.62, 0.935))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.14, 0.14, 0.065), Vector3(0.95, 0.66, 0.94), Vector3(0.0, 0.0, 45.0))
	var rug_a := PlaceholderPalette.group(root, "HangingRugA", Vector3(0.74, 1.72, 1.15))
	PlaceholderPalette.box(rug_a, &"cloth_wine", Vector3(0.30, 0.68, 0.045), Vector3.ZERO)
	PlaceholderPalette.box(rug_a, &"teal", Vector3(0.30, 0.12, 0.05), Vector3(0.0, 0.20, 0.0))
	PlaceholderPalette.box(rug_a, &"gold", Vector3(0.30, 0.055, 0.052), Vector3(0.0, -0.29, 0.0))
	PlaceholderPalette.box(rug_a, &"gold_bright", Vector3(0.13, 0.13, 0.052), Vector3(0.0, -0.08, 0.0), Vector3(0.0, 0.0, 45.0))
	var rug_b := PlaceholderPalette.group(root, "HangingRugB", Vector3(1.16, 1.74, 1.15))
	PlaceholderPalette.box(rug_b, &"team_blue", Vector3(0.28, 0.64, 0.045), Vector3.ZERO)
	PlaceholderPalette.box(rug_b, &"gold", Vector3(0.28, 0.055, 0.052), Vector3(0.0, -0.27, 0.0))
	PlaceholderPalette.sphere(rug_b, &"gold_bright", 0.065, 0.10, Vector3(0.0, 0.04, 0.04), Vector3.ZERO, 6, 2)
	PlaceholderPalette.cylinder(root, &"bronze", 0.085, 0.13, 0.26, Vector3(0.74, 1.07, 0.72), Vector3.ZERO, 8)
	PlaceholderPalette.sphere(root, &"bronze", 0.09, 0.16, Vector3(0.74, 1.20, 0.72), Vector3.ZERO, 6, 3)
	PlaceholderPalette.cylinder(root, &"gold", 0.05, 0.085, 0.09, Vector3(0.74, 1.27, 0.72), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(root, &"teal", 0.11, 0.09, 0.22, Vector3(1.12, 1.05, 0.72), Vector3.ZERO, 8)
	PlaceholderPalette.torus(root, &"gold", 0.075, 0.115, Vector3(1.12, 1.16, 0.72), Vector3.ZERO, 8, 4)
	PlaceholderPalette.box(root, &"gold", Vector3(0.16, 0.10, 0.035), Vector3(0.95, 0.99, 0.93))
	_add_hanging_lamp(root, "RightBayLamp", Vector3(1.24, 1.82, 1.14), 0.82, 0.14)
	# Merchant's treasure dais under the pavilion: blue runner and gold-banded chest.
	PlaceholderPalette.box(root, &"stone", Vector3(0.74, 0.12, 0.56), Vector3(0.0, 0.20, 0.72))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.64, 0.045, 0.46), Vector3(0.0, 0.282, 0.72))
	PlaceholderPalette.box(root, &"gold", Vector3(0.64, 0.03, 0.07), Vector3(0.0, 0.30, 0.94))
	var chest := PlaceholderPalette.group(root, "GoldChest", Vector3(0.0, 0.30, 0.72))
	PlaceholderPalette.box(chest, &"wood", Vector3(0.56, 0.34, 0.38), Vector3(0.0, 0.17, 0.0))
	PlaceholderPalette.box(chest, &"wood_dark", Vector3(0.58, 0.14, 0.40), Vector3(0.0, 0.40, 0.0))
	PlaceholderPalette.prism(chest, &"wood_dark", Vector3(0.58, 0.13, 0.40), Vector3(0.0, 0.50, 0.0))
	for band_x: float in [-0.22, 0.22]:
		PlaceholderPalette.box(chest, &"gold", Vector3(0.07, 0.50, 0.42), Vector3(band_x, 0.31, 0.0))
	PlaceholderPalette.box(chest, &"gold", Vector3(0.60, 0.055, 0.42), Vector3(0.0, 0.25, 0.0))
	PlaceholderPalette.box(chest, &"gold_bright", Vector3(0.15, 0.17, 0.06), Vector3(0.0, 0.38, 0.215))
	PlaceholderPalette.sphere(chest, &"team_blue_light", 0.045, 0.06, Vector3(0.0, 0.38, 0.25), Vector3.ZERO, 5, 2)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.07, 0.10, Vector3(-0.29, 0.34, 0.84), Vector3.ZERO, 6, 2)
	# Two small blue pennants flanking the pavilion roof.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.cylinder(root, &"wood_dark", 0.03, 0.045, 0.82, Vector3(side * 0.78, 2.52, -0.56), Vector3.ZERO, 6)
		PlaceholderPalette.sphere(root, &"gold_bright", 0.05, 0.09, Vector3(side * 0.78, 2.95, -0.56), Vector3.ZERO, 5, 2)
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.30, 0.20, 0.035), Vector3(side * 0.93, 2.76, -0.56))
		PlaceholderPalette.prism(root, &"team_blue_dark", Vector3(0.18, 0.20, 0.035), Vector3(side * 1.16, 2.76, -0.56), Vector3(0.0, 0.0, 90.0 * side))
	return root


# --- Great Wall -------------------------------------------------------------

static func _build_great_wall() -> Node3D:
	var root := CharacterModelFactory._new_root("GreatWallBuildingModel")
	# Dark stone footing, thick wall body and two front steps.
	PlaceholderPalette.box(root, &"rock_dark", Vector3(1.98, 0.32, 1.90), Vector3(0.0, 0.16, 0.0))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.84, 1.96, 1.56), Vector3(0.0, 1.30, 0.0))
	PlaceholderPalette.box(root, &"stone", Vector3(1.86, 0.085, 1.58), Vector3(0.0, 1.04, 0.0))
	PlaceholderPalette.box(root, &"stone", Vector3(1.86, 0.085, 1.58), Vector3(0.0, 1.74, 0.0))
	PlaceholderPalette.box(root, &"stone", Vector3(1.10, 0.10, 0.24), Vector3(0.0, 0.05, 1.02))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.96, 0.10, 0.22), Vector3(0.0, 0.15, 0.98))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.46, 1.90, 0.20), Vector3(0.0, 1.25, -0.87))
	# Rear arrow slits and corner stone courses for depth.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"soot", Vector3(0.085, 0.38, 0.06), Vector3(side * 0.54, 1.34, -0.795))
		PlaceholderPalette.box(root, &"stone", Vector3(0.14, 0.07, 0.07), Vector3(side * 0.54, 1.55, -0.80))
		PlaceholderPalette.box(root, &"stone", Vector3(0.14, 0.07, 0.07), Vector3(side * 0.54, 1.13, -0.80))
		PlaceholderPalette.box(root, &"stone", Vector3(0.20, 1.98, 0.12), Vector3(side * 0.86, 1.30, 0.785))
		PlaceholderPalette.box(root, &"stone", Vector3(0.12, 1.98, 0.20), Vector3(side * 0.925, 1.30, 0.74))
	# Battlement walkway slab, merlons with pale caps, and blue cloth in two crenels.
	PlaceholderPalette.box(root, &"stone", Vector3(1.94, 0.15, 1.74), Vector3(0.0, 2.355, 0.0))
	for merlon_x: float in [-0.62, 0.0, 0.62]:
		for side_z: float in [-1.0, 1.0]:
			PlaceholderPalette.box(root, &"stone_dark", Vector3(0.36, 0.31, 0.24), Vector3(merlon_x, 2.585, side_z * 0.74))
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.40, 0.055, 0.28), Vector3(merlon_x, 2.742, side_z * 0.74))
	for side_x: float in [-1.0, 1.0]:
		for merlon_z: float in [-0.34, 0.34]:
			PlaceholderPalette.box(root, &"stone_dark", Vector3(0.24, 0.31, 0.36), Vector3(side_x * 0.82, 2.585, merlon_z))
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.28, 0.055, 0.40), Vector3(side_x * 0.82, 2.742, merlon_z))
	for gap_x: float in [-0.31, 0.31]:
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.21, 0.25, 0.04), Vector3(gap_x, 2.53, 0.878))
		PlaceholderPalette.box(root, &"gold", Vector3(0.22, 0.06, 0.045), Vector3(gap_x, 2.63, 0.878))
		PlaceholderPalette.prism(root, &"team_blue_dark", Vector3(0.21, 0.13, 0.04), Vector3(gap_x, 2.34, 0.878), Vector3(0.0, 0.0, 180.0))
	# Lit arrow slits above the gate arch.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"window_glow_soft", Vector3(0.09, 0.20, 0.06), Vector3(side * 0.25, 2.13, 0.80))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.16, 0.055, 0.07), Vector3(side * 0.25, 2.05, 0.805))
	# Iron portcullis gate in a pale stone arch with gold keystone and blue gem lock.
	PlaceholderPalette.box(root, &"stone", Vector3(0.86, 1.30, 0.16), Vector3(0.0, 1.03, 0.82))
	PlaceholderPalette.prism(root, &"stone", Vector3(0.86, 0.32, 0.16), Vector3(0.0, 1.84, 0.82))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.16, 0.16, 0.10), Vector3(0.0, 1.92, 0.90), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"soot", Vector3(0.60, 1.20, 0.06), Vector3(0.0, 1.02, 0.87))
	for bar_x: float in [-0.20, 0.0, 0.20]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.055, 1.30, 0.055), Vector3(bar_x, 1.04, 0.925))
		PlaceholderPalette.prism(root, &"steel_light", Vector3(0.10, 0.16, 0.055), Vector3(bar_x, 0.31, 0.925), Vector3(0.0, 0.0, 180.0))
	for rail_y: float in [0.66, 1.38]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.64, 0.06, 0.06), Vector3(0.0, rail_y, 0.93))
	PlaceholderPalette.box(root, &"gold", Vector3(0.17, 0.17, 0.06), Vector3(0.0, 1.02, 0.945))
	PlaceholderPalette.sphere(root, &"team_blue_light", 0.05, 0.075, Vector3(0.0, 1.02, 0.98), Vector3.ZERO, 6, 2)
	# Gold-and-blue hanging banners on both sides of the gate.
	for side: float in [-1.0, 1.0]:
		var banner := PlaceholderPalette.group(root, "WallBanner" + ("Right" if side > 0.0 else "Left"), Vector3(side * 0.67, 1.99, 0.845))
		PlaceholderPalette.box(banner, &"gold", Vector3(0.38, 0.065, 0.07), Vector3(0.0, 0.30, 0.02))
		PlaceholderPalette.sphere(banner, &"gold_bright", 0.05, 0.09, Vector3(side * 0.21, 0.30, 0.02), Vector3.ZERO, 5, 2)
		PlaceholderPalette.box(banner, &"team_blue", Vector3(0.30, 0.52, 0.045), Vector3(0.0, 0.0, 0.0))
		PlaceholderPalette.box(banner, &"team_blue_light", Vector3(0.10, 0.42, 0.05), Vector3(0.0, 0.0, 0.005))
		PlaceholderPalette.box(banner, &"gold_bright", Vector3(0.13, 0.13, 0.052), Vector3(0.0, 0.08, 0.01), Vector3(0.0, 0.0, 45.0))
		PlaceholderPalette.box(banner, &"gold", Vector3(0.30, 0.055, 0.05), Vector3(0.0, -0.26, 0.0))
		PlaceholderPalette.prism(banner, &"team_blue_dark", Vector3(0.30, 0.15, 0.045), Vector3(0.0, -0.365, 0.0), Vector3(0.0, 0.0, 180.0))
		# Wall-mounted iron fire bowls on heavy brackets.
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.085, 0.085, 0.26), Vector3(side * 0.82, 1.22, 0.90))
		PlaceholderPalette.prism(root, &"iron_dark", Vector3(0.19, 0.075, 0.08), Vector3(side * 0.82, 1.13, 0.88), Vector3(0.0, 0.0, -36.0))
		PlaceholderPalette.cylinder(root, &"iron_dark", 0.19, 0.10, 0.16, Vector3(side * 0.82, 1.33, 0.99), Vector3.ZERO, 8)
		PlaceholderPalette.cylinder(root, &"ember_red", 0.145, 0.145, 0.055, Vector3(side * 0.82, 1.42, 0.99), Vector3.ZERO, 8)
		PlaceholderPalette.prism(root, &"flame_orange", Vector3(0.21, 0.30, 0.19), Vector3(side * 0.82, 1.59, 0.99))
		PlaceholderPalette.prism(root, &"flame_yellow", Vector3(0.115, 0.21, 0.11), Vector3(side * 0.82, 1.61, 0.99), Vector3(0.0, 20.0, 0.0))
		PlaceholderPalette.sphere(root, &"smoke", 0.07, 0.12, Vector3(side * 0.86, 1.84, 0.99), Vector3.ZERO, 6, 2)
	return root


# --- Shipyard ---------------------------------------------------------------

static func _build_shipyard() -> Node3D:
	var root := CharacterModelFactory._new_root("ShipyardBuildingModel")
	# Stone quay slab, harbor water strip and two slipway ways with cross sleepers.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(3.30, 0.20, 2.10), Vector3(0.0, 0.10, -0.25))
	PlaceholderPalette.box(root, &"stone", Vector3(3.20, 0.05, 0.34), Vector3(0.0, 0.20, 0.72))
	PlaceholderPalette.box(root, &"water_blue", Vector3(3.28, 0.06, 0.56), Vector3(0.0, 0.05, 1.00))
	PlaceholderPalette.box(root, &"water_light", Vector3(0.86, 0.025, 0.05), Vector3(-0.96, 0.085, 0.96))
	PlaceholderPalette.box(root, &"water_light", Vector3(0.64, 0.025, 0.05), Vector3(1.04, 0.085, 1.12))
	PlaceholderPalette.box(root, &"water_foam", Vector3(0.56, 0.025, 0.045), Vector3(-1.06, 0.088, 1.16))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.17, 0.11, 1.04), Vector3(side * 0.52, 0.235, 0.62), Vector3(7.0, 0.0, 0.0))
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.07, 0.045, 0.98), Vector3(side * 0.52, 0.295, 0.62), Vector3(7.0, 0.0, 0.0))
		for sleeper_i: int in range(2):
			PlaceholderPalette.box(root, &"wood", Vector3(0.32, 0.07, 0.13), Vector3(side * 0.70, 0.19, 0.34 + 0.52 * float(sleeper_i)))
	var hull := PlaceholderPalette.group(root, "ShipFrame", Vector3.ZERO)
	# Keel, stem, sternpost, trestles and three partial hull planks.
	PlaceholderPalette.box(hull, &"wood_dark", Vector3(0.15, 0.13, 1.62), Vector3(0.0, 0.40, 0.46), Vector3(5.0, 0.0, 0.0))
	PlaceholderPalette.box(hull, &"wood_dark", Vector3(0.11, 1.16, 0.14), Vector3(0.0, 0.94, 1.12), Vector3(-14.0, 0.0, 0.0))
	PlaceholderPalette.prism(hull, &"wood_dark", Vector3(0.11, 0.36, 0.14), Vector3(0.0, 1.63, 0.97), Vector3(-14.0, 0.0, 0.0))
	PlaceholderPalette.box(hull, &"wood_dark", Vector3(0.12, 0.78, 0.14), Vector3(0.0, 0.74, -0.34), Vector3(4.0, 0.0, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(hull, &"wood_dark", Vector3(0.12, 0.42, 0.14), Vector3(side * 0.42, 0.41, 0.46))
		PlaceholderPalette.box(hull, &"plank", Vector3(0.045, 0.30, 1.14), Vector3(side * 0.27, 0.60, 0.42), Vector3(4.0, 0.0, side * -12.0))
		PlaceholderPalette.box(hull, &"wood_light", Vector3(0.045, 0.20, 0.84), Vector3(side * 0.325, 0.86, 0.34), Vector3(4.0, 0.0, side * -13.0))
		PlaceholderPalette.box(hull, &"team_blue", Vector3(0.05, 0.065, 0.76), Vector3(side * 0.345, 0.98, 0.32), Vector3(4.0, 0.0, side * -13.0))
	# Curved rib stations: lower frames and inward-curving upper futtocks.
	for station_i: int in range(4):
		var station_z: float = -0.14 + 0.38 * float(station_i)
		for side: float in [-1.0, 1.0]:
			PlaceholderPalette.box(hull, &"wood_light", Vector3(0.075, 0.78, 0.10), Vector3(side * 0.235, 0.80, station_z), Vector3(0.0, 0.0, side * -14.0))
			PlaceholderPalette.box(hull, &"wood", Vector3(0.07, 0.32, 0.095), Vector3(side * 0.386, 1.32, station_z), Vector3(0.0, 0.0, side * -22.0))
			PlaceholderPalette.box(hull, &"wood", Vector3(0.065, 0.30, 0.09), Vector3(side * 0.405, 1.60, station_z), Vector3(0.0, 0.0, side * 20.0))
	var pennant := PlaceholderPalette.group(root, "ShipyardPennant", Vector3.ZERO)
	# Blue-and-gold builder's pennant tied to the stem.
	PlaceholderPalette.cylinder(pennant, &"wood_dark", 0.028, 0.04, 0.86, Vector3(0.0, 1.94, 1.06), Vector3(-10.0, 0.0, 0.0), 6)
	PlaceholderPalette.sphere(pennant, &"gold_bright", 0.055, 0.09, Vector3(0.0, 2.38, 0.98), Vector3.ZERO, 6, 2)
	PlaceholderPalette.box(pennant, &"team_blue", Vector3(0.34, 0.22, 0.035), Vector3(-0.20, 2.24, 0.99), Vector3(-10.0, 0.0, 0.0))
	PlaceholderPalette.box(pennant, &"team_blue_light", Vector3(0.16, 0.08, 0.04), Vector3(-0.16, 2.27, 0.99), Vector3(-10.0, 0.0, 0.0))
	PlaceholderPalette.prism(pennant, &"team_blue_dark", Vector3(0.20, 0.22, 0.035), Vector3(-0.47, 2.18, 0.99), Vector3(-10.0, 0.0, -90.0))
	var boathouse := PlaceholderPalette.group(root, "Boathouse", Vector3.ZERO)
	# Boathouse: stone plinth, plank walls, dark timber frame, slate roof and carved gable.
	PlaceholderPalette.box(boathouse, &"stone", Vector3(1.80, 0.18, 1.30), Vector3(-0.70, 0.29, -0.62))
	PlaceholderPalette.box(boathouse, &"plank", Vector3(1.68, 1.46, 1.18), Vector3(-0.70, 1.11, -0.62))
	for post_x: float in [-1.50, 0.10]:
		for post_z: float in [-1.16, -0.08]:
			PlaceholderPalette.box(boathouse, &"wood_dark", Vector3(0.13, 1.54, 0.13), Vector3(post_x, 1.11, post_z))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(boathouse, &"wood_dark", Vector3(0.09, 1.46, 0.09), Vector3(-0.70 + side * 0.85, 1.11, -0.62))
	PlaceholderPalette.box(boathouse, &"wood_dark", Vector3(1.84, 0.12, 0.11), Vector3(-0.70, 1.88, -0.08))
	PlaceholderPalette.box(boathouse, &"wood_dark", Vector3(1.84, 0.12, 0.11), Vector3(-0.70, 1.88, -1.16))
	PlaceholderPalette.prism(boathouse, &"roof_slate", Vector3(1.98, 0.84, 1.42), Vector3(-0.70, 2.31, -0.62))
	PlaceholderPalette.prism(boathouse, &"wood", Vector3(1.58, 0.60, 1.24), Vector3(-0.70, 2.18, -0.62))
	PlaceholderPalette.box(boathouse, &"wood_dark", Vector3(0.14, 0.12, 1.42), Vector3(-0.70, 2.74, -0.62))
	PlaceholderPalette.sphere(boathouse, &"gold_bright", 0.075, 0.13, Vector3(-0.70, 2.76, 0.08), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(boathouse, &"team_blue", Vector3(0.30, 0.22, 0.04), Vector3(-0.92, 2.66, 0.08))
	PlaceholderPalette.prism(boathouse, &"team_blue_dark", Vector3(0.20, 0.22, 0.04), Vector3(-1.17, 2.66, 0.08), Vector3(0.0, 0.0, -90.0))
	# Big sliding boat door with blue cross-braces, iron track and gold ring pulls.
	PlaceholderPalette.box(boathouse, &"iron_dark", Vector3(1.04, 0.07, 0.08), Vector3(-0.70, 1.62, -0.02))
	PlaceholderPalette.box(boathouse, &"wood_dark", Vector3(0.88, 1.12, 0.075), Vector3(-0.70, 1.04, -0.03))
	PlaceholderPalette.box(boathouse, &"plank_light", Vector3(0.76, 1.00, 0.045), Vector3(-0.70, 1.02, 0.0))
	PlaceholderPalette.box(boathouse, &"team_blue", Vector3(0.085, 1.18, 0.045), Vector3(-0.70, 1.02, 0.025), Vector3(0.0, 0.0, 36.0))
	PlaceholderPalette.box(boathouse, &"team_blue_dark", Vector3(0.085, 1.18, 0.045), Vector3(-0.70, 1.02, 0.025), Vector3(0.0, 0.0, -36.0))
	PlaceholderPalette.torus(boathouse, &"gold", 0.055, 0.095, Vector3(-0.42, 1.02, 0.04), Vector3(90.0, 0.0, 0.0), 8, 4)
	PlaceholderPalette.box(boathouse, &"iron_dark", Vector3(0.97, 0.09, 0.10), Vector3(-0.70, 0.42, -0.02))
	# Gable loft window and left-wall window, both with blue shutters.
	StructureModelFactory._add_window(boathouse, Vector3(-0.70, 2.16, 0.035), 0.30, 0.28, 0.0, true, &"wood_dark")
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(boathouse, &"team_blue", Vector3(0.14, 0.34, 0.055), Vector3(-0.70 + side * 0.24, 2.16, 0.045))
		PlaceholderPalette.box(boathouse, &"gold", Vector3(0.15, 0.05, 0.06), Vector3(-0.70 + side * 0.24, 2.34, 0.045))
	StructureModelFactory._add_window(boathouse, Vector3(-1.55, 1.22, -0.62), 0.30, 0.30, -90.0, true, &"wood_dark")
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(boathouse, &"team_blue", Vector3(0.14, 0.36, 0.055), Vector3(-1.555, 1.22, -0.62 + side * 0.24), Vector3(0.0, 90.0, 0.0))
		PlaceholderPalette.box(boathouse, &"gold", Vector3(0.15, 0.05, 0.06), Vector3(-1.555, 1.40, -0.62 + side * 0.24), Vector3(0.0, 90.0, 0.0))
	var crane := PlaceholderPalette.group(root, "Crane", Vector3.ZERO)
	# Crane: stone footing, slew platform, tall mast with iron bands and four diagonal braces.
	PlaceholderPalette.box(crane, &"stone", Vector3(0.62, 0.20, 0.62), Vector3(1.24, 0.30, -0.80))
	PlaceholderPalette.box(crane, &"wood_dark", Vector3(0.50, 0.12, 0.50), Vector3(1.24, 0.46, -0.80))
	PlaceholderPalette.cylinder(crane, &"wood_dark", 0.085, 0.135, 3.60, Vector3(1.24, 2.32, -0.80), Vector3.ZERO, 8)
	for band_y: float in [0.90, 1.90, 2.95]:
		PlaceholderPalette.torus(crane, &"iron_dark", 0.075, 0.175, Vector3(1.24, band_y, -0.80), Vector3.ZERO, 8, 4)
	PlaceholderPalette.box(crane, &"wood", Vector3(0.085, 1.32, 0.085), Vector3(1.24, 1.03, -0.93), Vector3(11.8, 0.0, 0.0))
	PlaceholderPalette.box(crane, &"wood", Vector3(0.085, 1.32, 0.085), Vector3(1.24, 1.03, -0.67), Vector3(-11.8, 0.0, 0.0))
	PlaceholderPalette.box(crane, &"wood", Vector3(0.085, 1.32, 0.085), Vector3(1.03, 1.03, -0.80), Vector3(0.0, 0.0, -11.8))
	PlaceholderPalette.box(crane, &"wood", Vector3(0.085, 1.32, 0.085), Vector3(1.45, 1.03, -0.80), Vector3(0.0, 0.0, 11.8))
	# Angled jib boom, support strut, pulley block and sheave wheel.
	PlaceholderPalette.box(crane, &"wood_light", Vector3(0.115, 0.125, 1.60), Vector3(1.03, 3.26, -0.23), Vector3(35.9, -20.2, 0.0))
	PlaceholderPalette.box(crane, &"wood", Vector3(0.075, 0.085, 0.84), Vector3(1.135, 2.98, -0.515), Vector3(-42.9, -20.2, 0.0))
	PlaceholderPalette.box(crane, &"gold", Vector3(0.15, 0.16, 0.10), Vector3(1.21, 3.64, -0.755), Vector3(35.9, -20.2, 0.0))
	PlaceholderPalette.box(crane, &"wood_dark", Vector3(0.21, 0.17, 0.21), Vector3(0.82, 2.78, 0.34))
	PlaceholderPalette.cylinder(crane, &"iron_dark", 0.09, 0.09, 0.11, Vector3(0.82, 2.72, 0.34), Vector3(0.0, 0.0, 90.0), 8)
	PlaceholderPalette.cylinder(crane, &"gold_bright", 0.035, 0.035, 0.15, Vector3(0.82, 2.72, 0.34), Vector3(0.0, 0.0, 90.0), 6)
	# Hoist rope, gold hook, slings and a lashed bundle of deck planks being lowered.
	PlaceholderPalette.cylinder(crane, &"rope", 0.024, 0.024, 0.86, Vector3(0.82, 2.25, 0.34), Vector3.ZERO, 6)
	PlaceholderPalette.torus(crane, &"gold", 0.055, 0.095, Vector3(0.82, 1.81, 0.34), Vector3(90.0, 0.0, 0.0), 10, 4)
	PlaceholderPalette.box(crane, &"rope", Vector3(0.03, 0.24, 0.03), Vector3(0.70, 1.80, 0.34), Vector3(0.0, 0.0, 14.0))
	PlaceholderPalette.box(crane, &"rope", Vector3(0.03, 0.24, 0.03), Vector3(0.94, 1.80, 0.34), Vector3(0.0, 0.0, -14.0))
	PlaceholderPalette.box(crane, &"wood_light", Vector3(0.64, 0.16, 0.24), Vector3(0.82, 1.63, 0.34))
	PlaceholderPalette.box(crane, &"wood", Vector3(0.52, 0.12, 0.20), Vector3(0.82, 1.76, 0.34))
	for strap_x: float in [-0.20, 0.20]:
		PlaceholderPalette.box(crane, &"team_blue", Vector3(0.045, 0.32, 0.26), Vector3(0.82 + strap_x, 1.69, 0.34))
	var yard_pennant := PlaceholderPalette.group(root, "YardPennant", Vector3.ZERO)
	# Masthead finial and blue builder's pennant.
	PlaceholderPalette.sphere(yard_pennant, &"gold_bright", 0.085, 0.15, Vector3(1.24, 4.18, -0.80), Vector3.ZERO, 7, 3)
	PlaceholderPalette.box(yard_pennant, &"team_blue", Vector3(0.48, 0.28, 0.04), Vector3(1.00, 3.88, -0.80))
	PlaceholderPalette.box(yard_pennant, &"team_blue_light", Vector3(0.24, 0.10, 0.045), Vector3(1.04, 3.92, -0.80))
	PlaceholderPalette.box(yard_pennant, &"gold", Vector3(0.50, 0.05, 0.05), Vector3(1.00, 4.02, -0.80))
	PlaceholderPalette.prism(yard_pennant, &"team_blue_dark", Vector3(0.26, 0.28, 0.04), Vector3(0.66, 3.88, -0.80), Vector3(0.0, 0.0, 90.0))
	# Base windlass with crank, sawn timber stack and a barrel on the quay.
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.10, 0.10, 0.44, Vector3(1.24, 0.70, -0.56), Vector3(0.0, 0.0, 90.0), 8)
	PlaceholderPalette.box(root, &"gold", Vector3(0.055, 0.30, 0.07), Vector3(1.46, 0.84, -0.56))
	PlaceholderPalette.cylinder(root, &"leather_dark", 0.04, 0.04, 0.18, Vector3(1.54, 0.98, -0.56), Vector3(0.0, 0.0, 90.0), 6)
	PlaceholderPalette.box(root, &"plank", Vector3(0.72, 0.10, 0.28), Vector3(0.50, 0.25, -0.95), Vector3(0.0, 3.0, 0.0))
	PlaceholderPalette.box(root, &"plank_light", Vector3(0.68, 0.10, 0.26), Vector3(0.52, 0.35, -0.94), Vector3(0.0, -4.0, 0.0))
	PlaceholderPalette.box(root, &"wood", Vector3(0.60, 0.09, 0.24), Vector3(0.50, 0.44, -0.95), Vector3(0.0, 2.0, 0.0))
	StructureModelFactory._add_barrel(root, Vector3(1.36, 0.20, -0.10), 0.20, 0.52)
	return root
