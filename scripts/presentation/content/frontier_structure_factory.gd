class_name FrontierStructureFactory
extends RefCounted
## Builds the 7 frontier buildings and 5 variety resource models.
## Primitive-only Node3D / MeshInstance3D trees using cached PlaceholderPalette
## materials, base resting on y = 0, readable front facing +Z.

static func build(key: StringName) -> Node3D:
	match key:
		&"building.market":
			return BuildingFrontierModelsA.build_market()
		&"building.tavern":
			return BuildingFrontierModelsA.build_tavern()
		&"building.siege_foundry":
			return BuildingFrontierModelsB.build_siege_foundry()
		&"building.command_post":
			return BuildingFrontierModelsB.build_command_post()
		&"building.university":
			return BuildingFrontierModelsC.build_university()
		&"building.grand_bastion":
			return BuildingFrontierModelsC.build_grand_bastion()
		&"building.dock":
			return BuildingFrontierModelsC.build_dock()
		&"resource.berry":
			return _build_berry()
		&"resource.sheep":
			return _build_sheep()
		&"resource.deer":
			return _build_deer()
		&"resource.boar":
			return _build_boar()
		&"resource.fish":
			return _build_fish()
		_:
			push_warning("FrontierStructureFactory: unknown frontier key '%s'." % String(key))
			return null


## Small hanging swallowtail pennant extending toward -X from a staff top.
static func _add_wall_banner(parent: Node3D, node_name: String, pos: Vector3, width: float, height: float) -> Node3D:
	var banner := PlaceholderPalette.group(parent, node_name, pos)
	PlaceholderPalette.box(banner, &"wood_dark", Vector3(width + 0.16, 0.07, 0.07), Vector3(0.0, height * 0.5 + 0.04, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(banner, &"gold_bright", 0.05, 0.09, Vector3(side * (width * 0.5 + 0.09), height * 0.5 + 0.04, 0.0), Vector3.ZERO, 5, 2)
	PlaceholderPalette.box(banner, &"team_blue", Vector3(width, height, 0.05), Vector3(0.0, 0.0, 0.0))
	PlaceholderPalette.box(banner, &"team_blue_dark", Vector3(width * 0.26, height * 0.96, 0.04), Vector3(-width * 0.34, 0.0, -0.02))
	PlaceholderPalette.box(banner, &"team_blue_light", Vector3(width * 0.30, height * 0.14, 0.056), Vector3(width * 0.22, height * 0.34, 0.0))
	PlaceholderPalette.box(banner, &"gold", Vector3(width, 0.06, 0.06), Vector3(0.0, -height * 0.5, 0.0))
	PlaceholderPalette.box(banner, &"gold_bright", Vector3(width * 0.20, width * 0.20, 0.06), Vector3(width * 0.16, 0.0, 0.01), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.prism(banner, &"team_blue", Vector3(width * 0.44, height * 0.30, 0.05), Vector3(-width * 0.34, -height * 0.62, 0.0), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.prism(banner, &"team_blue", Vector3(width * 0.44, height * 0.30, 0.05), Vector3(width * 0.34, -height * 0.62, 0.0), Vector3(0.0, 0.0, 180.0))
	return banner


static func _build_market() -> Node3D:
	var root := CharacterModelFactory._new_root("MarketBuildingModel")
	# Stone footing, plank boardwalk and timber posts.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.70, 0.16, 2.60), Vector3(0.0, 0.08, 0.0))
	PlaceholderPalette.box(root, &"plank_light", Vector3(2.50, 0.08, 2.30), Vector3(0.0, 0.20, 0.0))
	for post_x: float in [-1.08, 1.08]:
		for post_z: float in [-0.94, 0.94]:
			PlaceholderPalette.box(root, &"wood_dark", Vector3(0.13, 2.20, 0.13), Vector3(post_x, 1.34, post_z))
			PlaceholderPalette.box(root, &"stone", Vector3(0.22, 0.16, 0.22), Vector3(post_x, 0.32, post_z))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(2.42, 0.11, 0.11), Vector3(0.0, 2.48, 0.94))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(2.42, 0.11, 0.11), Vector3(0.0, 2.72, -0.94))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood", Vector3(0.10, 0.10, 2.10), Vector3(side * 1.08, 2.58, 0.0), Vector3(-6.0, 0.0, 0.0))
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.09, 0.62, 0.09), Vector3(side * 1.08, 2.22, 0.70), Vector3(26.0, 0.0, 0.0))
	# Striped red and gold awning sloping toward the street with a scalloped valance.
	var awning := PlaceholderPalette.group(root, "Awning", Vector3(0.0, 2.60, 0.0), Vector3(7.0, 0.0, 0.0))
	for stripe_i: int in range(8):
		var stripe_mat: StringName = &"roof_red" if stripe_i % 2 == 0 else &"gold"
		var stripe_dark: StringName = &"crimson" if stripe_i % 2 == 0 else &"gold_dark"
		var stripe_x: float = -1.05 + 0.30 * float(stripe_i)
		PlaceholderPalette.box(awning, stripe_mat, Vector3(0.30, 0.075, 2.34), Vector3(stripe_x, 0.0, 0.0))
		PlaceholderPalette.box(awning, stripe_dark, Vector3(0.30, 0.22, 0.055), Vector3(stripe_x, -0.13, 1.18))
		PlaceholderPalette.prism(awning, stripe_mat, Vector3(0.30, 0.13, 0.055), Vector3(stripe_x, -0.31, 1.18), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(awning, &"gold_bright", Vector3(2.44, 0.06, 0.08), Vector3(0.0, 0.06, 0.0))
	# Counter, blue cloth skirt and produce baskets.
	PlaceholderPalette.box(root, &"wood", Vector3(1.76, 0.15, 0.50), Vector3(0.0, 0.90, 0.68))
	PlaceholderPalette.box(root, &"plank_light", Vector3(1.84, 0.055, 0.56), Vector3(0.0, 0.99, 0.68))
	PlaceholderPalette.box(root, &"team_blue", Vector3(1.70, 0.44, 0.06), Vector3(0.0, 0.66, 0.92))
	PlaceholderPalette.box(root, &"gold", Vector3(1.72, 0.06, 0.07), Vector3(0.0, 0.45, 0.92))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.26, 0.26, 0.065), Vector3(0.0, 0.66, 0.925), Vector3(0.0, 0.0, 45.0))
	var produce_mats: Array[StringName] = [&"berry_red", &"gold_ore", &"forest_light"]
	for basket_i: int in range(3):
		var basket_x: float = -0.56 + 0.56 * float(basket_i)
		PlaceholderPalette.cylinder(root, &"thatch", 0.19, 0.14, 0.15, Vector3(basket_x, 1.09, 0.68), Vector3.ZERO, 8)
		PlaceholderPalette.torus(root, &"wood_dark", 0.165, 0.20, Vector3(basket_x, 1.16, 0.68), Vector3.ZERO, 8, 4)
		for fruit_i: int in range(2):
			PlaceholderPalette.sphere(root, produce_mats[basket_i], 0.075, 0.13, Vector3(basket_x + (float(fruit_i) - 0.5) * 0.15, 1.21 + 0.03 * float(fruit_i), 0.68 + 0.03 * float(fruit_i)), Vector3.ZERO, 6, 3)
	# Hanging brass scale on the front corner post.
	var scale := PlaceholderPalette.group(root, "Scale", Vector3(0.82, 2.16, 1.04))
	PlaceholderPalette.box(scale, &"rope", Vector3(0.028, 0.32, 0.028), Vector3(0.0, 0.16, 0.0))
	PlaceholderPalette.box(scale, &"gold", Vector3(0.52, 0.055, 0.055), Vector3(0.0, -0.02, 0.0))
	PlaceholderPalette.sphere(scale, &"gold_bright", 0.045, 0.08, Vector3(0.0, 0.0, 0.0), Vector3.ZERO, 5, 2)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(scale, &"rope", Vector3(0.02, 0.20, 0.02), Vector3(side * 0.23, -0.13, 0.0))
		PlaceholderPalette.cylinder(scale, &"bronze", 0.115, 0.085, 0.05, Vector3(side * 0.23, -0.25, 0.0), Vector3.ZERO, 8)
	# Open coin chest, crates, barrel and sacks.
	var chest := PlaceholderPalette.group(root, "CoinChest", Vector3(-0.42, 0.24, 1.00), Vector3(0.0, 8.0, 0.0))
	PlaceholderPalette.box(chest, &"wood", Vector3(0.46, 0.28, 0.32), Vector3(0.0, 0.14, 0.0))
	PlaceholderPalette.box(chest, &"wood_dark", Vector3(0.48, 0.11, 0.34), Vector3(0.0, 0.35, -0.11), Vector3(-42.0, 0.0, 0.0))
	PlaceholderPalette.box(chest, &"gold", Vector3(0.48, 0.06, 0.34), Vector3(0.0, 0.16, 0.0))
	PlaceholderPalette.box(chest, &"gold", Vector3(0.07, 0.30, 0.35), Vector3(-0.15, 0.14, 0.0))
	PlaceholderPalette.box(chest, &"gold", Vector3(0.07, 0.30, 0.35), Vector3(0.15, 0.14, 0.0))
	for coin_i: int in range(3):
		PlaceholderPalette.sphere(chest, &"gold_bright", 0.06, 0.07, Vector3(-0.10 + 0.10 * float(coin_i), 0.30 + 0.02 * float(coin_i % 2), 0.03), Vector3.ZERO, 6, 2)
	StructureModelFactory._add_crate(root, Vector3(-0.92, 0.24, 0.18), 0.36, 14.0)
	StructureModelFactory._add_barrel(root, Vector3(0.94, 0.24, 0.22), 0.19, 0.48)
	StructureModelFactory._add_sack(root, Vector3(0.92, 0.24, -0.40), 0.20)
	# Compact blue pennant atop the rear corner post.
	var banner := PlaceholderPalette.group(root, "Banner", Vector3(1.05, 2.26, -0.92))
	PlaceholderPalette.cylinder(banner, &"wood_dark", 0.035, 0.045, 0.62, Vector3(-0.10, 0.31, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(banner, &"gold_bright", 0.055, 0.10, Vector3(-0.10, 0.66, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(banner, &"team_blue", Vector3(0.36, 0.20, 0.035), Vector3(-0.32, 0.50, 0.0))
	PlaceholderPalette.box(banner, &"team_blue_light", Vector3(0.15, 0.08, 0.04), Vector3(-0.27, 0.52, 0.005))
	PlaceholderPalette.prism(banner, &"team_blue_dark", Vector3(0.16, 0.20, 0.035), Vector3(-0.58, 0.50, 0.0), Vector3(0.0, 0.0, -90.0))
	return root


static func _build_tavern() -> Node3D:
	var root := CharacterModelFactory._new_root("TavernBuildingModel")
	# Stone plinth, plastered ground floor and timber corner posts.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(3.10, 0.28, 2.70), Vector3(0.0, 0.14, 0.0))
	PlaceholderPalette.box(root, &"plaster", Vector3(2.88, 1.50, 2.30), Vector3(0.0, 1.05, 0.0))
	PlaceholderPalette.box(root, &"stone", Vector3(2.96, 0.34, 2.36), Vector3(0.0, 0.45, 0.0))
	for side: float in [-1.0, 1.0]:
		for post_z: float in [-1.10, 1.10]:
			PlaceholderPalette.box(root, &"wood_dark", Vector3(0.15, 1.52, 0.15), Vector3(side * 1.42, 1.06, post_z))
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.20, 0.26, 0.20), Vector3(side * 1.42, 0.42, post_z))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.13, 0.13, 2.30), Vector3(side * 1.475, 1.86, 0.0))
		PlaceholderPalette.box(root, &"wood", Vector3(0.09, 0.92, 0.085), Vector3(side * 1.30, 1.10, 1.16), Vector3(0.0, 0.0, side * 30.0))
		PlaceholderPalette.box(root, &"wood", Vector3(0.085, 0.62, 0.085), Vector3(side * 0.66, 1.40, 1.155), Vector3(0.0, 0.0, -side * 26.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(3.04, 0.14, 0.14), Vector3(0.0, 1.84, 1.16))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(3.04, 0.14, 0.14), Vector3(0.0, 1.84, -1.16))
	# Plank door, frame, iron ring handle and stone doorstep.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.72, 1.14, 0.12), Vector3(-0.62, 0.86, 1.17))
	PlaceholderPalette.box(root, &"wood", Vector3(0.38, 1.02, 0.13), Vector3(-0.78, 0.85, 1.18))
	PlaceholderPalette.box(root, &"wood", Vector3(0.22, 1.02, 0.13), Vector3(-0.48, 0.85, 1.18))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.62, 0.08, 0.14), Vector3(-0.62, 1.20, 1.19))
	PlaceholderPalette.torus(root, &"iron_dark", 0.05, 0.10, Vector3(-0.48, 0.86, 1.26), Vector3(90.0, 0.0, 0.0), 8, 4)
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.94, 0.14, 0.34), Vector3(-0.62, 0.07, 1.42))
	# Warm emissive windows: ground floor front/side, two upstairs front.
	StructureModelFactory._add_window(root, Vector3(0.56, 1.10, 1.16), 0.56, 0.54)
	# Jettied upper storey with its own timber framing.
	PlaceholderPalette.box(root, &"plaster", Vector3(3.18, 1.18, 2.56), Vector3(0.0, 2.50, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(3.24, 0.15, 0.15), Vector3(0.0, 1.93, 1.27))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(3.24, 0.15, 0.15), Vector3(0.0, 1.93, -1.27))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(3.26, 0.13, 0.14), Vector3(0.0, 3.07, 1.27))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(3.26, 0.13, 0.14), Vector3(0.0, 3.07, -1.27))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.14, 1.20, 0.14), Vector3(side * 1.57, 2.50, 1.25))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.14, 1.20, 0.14), Vector3(side * 1.57, 2.50, -1.25))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.13, 0.13, 2.56), Vector3(side * 1.56, 3.07, 0.0))
		PlaceholderPalette.box(root, &"wood", Vector3(0.085, 0.72, 0.08), Vector3(side * 1.34, 2.50, 1.28), Vector3(0.0, 0.0, side * 32.0))
	StructureModelFactory._add_window(root, Vector3(-0.82, 2.54, 1.27), 0.50, 0.56)
	StructureModelFactory._add_window(root, Vector3(0.82, 2.54, 1.27), 0.50, 0.56)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.12, 1.14, 0.12), Vector3(0.0, 2.50, 1.28))
	# Gable roof with plaster gables and a heavy ridge beam.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"roof_plum", Vector3(3.24, 0.13, 1.72), Vector3(0.0, 3.47, side * 0.62), Vector3(side * 38.0, 0.0, 0.0))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(3.26, 0.09, 0.10), Vector3(0.0, 2.96, side * 1.30))
		PlaceholderPalette.prism(root, &"plaster", Vector3(2.30, 0.88, 0.11), Vector3(side * 1.56, 3.55, 0.0), Vector3(0.0, 90.0, 0.0))
		PlaceholderPalette.box(root, &"wood", Vector3(0.08, 0.86, 0.09), Vector3(side * 1.55, 3.55, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(3.24, 0.13, 0.15), Vector3(0.0, 4.02, 0.0))
	# Stone chimney with cap and drifting smoke puffs.
	PlaceholderPalette.box(root, &"stone", Vector3(0.46, 1.68, 0.46), Vector3(-1.02, 3.08, -0.60))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.54, 0.12, 0.54), Vector3(-1.02, 3.98, -0.60))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.36, 0.10, 0.36), Vector3(-1.02, 3.92, -0.60))
	PlaceholderPalette.sphere(root, &"smoke", 0.12, 0.20, Vector3(-1.06, 4.12, -0.62), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"smoke", 0.085, 0.14, Vector3(-0.94, 4.26, -0.55), Vector3.ZERO, 5, 2)
	# Hanging mug sign on an iron bracket.
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.07, 0.07, 0.42), Vector3(1.22, 3.02, 1.40))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.05, 0.30, 0.05), Vector3(1.22, 2.90, 1.46))
	var sign := PlaceholderPalette.group(root, "MugSign", Vector3(1.22, 2.62, 1.46), Vector3(0.0, 0.0, 4.0))
	PlaceholderPalette.box(sign, &"wood", Vector3(0.42, 0.42, 0.07), Vector3.ZERO)
	PlaceholderPalette.box(sign, &"wood_dark", Vector3(0.46, 0.07, 0.085), Vector3(0.0, 0.21, 0.0))
	PlaceholderPalette.box(sign, &"wood_dark", Vector3(0.46, 0.07, 0.085), Vector3(0.0, -0.21, 0.0))
	PlaceholderPalette.cylinder(sign, &"cloth_cream", 0.085, 0.075, 0.20, Vector3(-0.02, -0.03, 0.06), Vector3.ZERO, 8)
	PlaceholderPalette.torus(sign, &"cloth_cream", 0.055, 0.095, Vector3(0.09, -0.03, 0.06), Vector3(0.0, 0.0, 90.0), 8, 4)
	PlaceholderPalette.sphere(sign, &"cloth_white", 0.095, 0.10, Vector3(-0.02, 0.08, 0.06), Vector3.ZERO, 7, 2)
	PlaceholderPalette.box(sign, &"gold", Vector3(0.30, 0.05, 0.085), Vector3(0.0, -0.13, 0.045))
	# Blue wall banner, bench and barrels outside.
	_add_wall_banner(root, "Banner", Vector3(-1.05, 2.56, 1.34), 0.40, 0.70)
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.94, 0.09, 0.30), Vector3(0.24, 0.62, 1.40))
	for leg_x: float in [-0.14, 0.62]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.09, 0.46, 0.26), Vector3(leg_x, 0.33, 1.40))
	StructureModelFactory._add_barrel(root, Vector3(1.28, 0.28, 1.24), 0.18, 0.50)
	return root


static func _build_siege_foundry() -> Node3D:
	var root := CharacterModelFactory._new_root("SiegeFoundryBuildingModel")
	# Stone yard slab and plank work floor.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(3.34, 0.18, 3.34), Vector3(0.0, 0.09, 0.0))
	PlaceholderPalette.box(root, &"plank", Vector3(2.20, 0.07, 2.60), Vector3(0.40, 0.195, 0.24))
	# Stone furnace block with glowing arched mouth, hood and tall chimney.
	PlaceholderPalette.box(root, &"stone", Vector3(1.14, 2.28, 0.88), Vector3(-0.95, 1.32, -1.08))
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.22, 0.22, 0.96), Vector3(-0.95, 2.42, -1.08))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.24, 2.20, 0.10), Vector3(-0.95 + side * 0.56, 1.30, -0.65))
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.28, 0.26, 0.96), Vector3(-0.95 + side * 0.48, 2.40, -1.08))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.18, 0.24, 0.12), Vector3(-0.95, 2.40, -0.64))
	PlaceholderPalette.box(root, &"soot", Vector3(0.66, 0.78, 0.12), Vector3(-0.95, 1.06, -0.635))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.88, 0.20, 0.30), Vector3(-0.95, 0.68, -0.56))
	var fire := PlaceholderPalette.group(root, "FurnaceGlow", Vector3(-0.95, 0.92, -0.57))
	PlaceholderPalette.box(fire, &"ember_red", Vector3(0.56, 0.20, 0.10), Vector3(0.0, -0.08, 0.0))
	PlaceholderPalette.prism(fire, &"flame_orange", Vector3(0.40, 0.52, 0.10), Vector3(-0.08, 0.16, 0.0))
	PlaceholderPalette.prism(fire, &"flame_orange", Vector3(0.30, 0.40, 0.10), Vector3(0.14, 0.10, 0.0), Vector3(0.0, 0.0, -10.0))
	PlaceholderPalette.prism(fire, &"flame_yellow", Vector3(0.22, 0.34, 0.11), Vector3(0.02, 0.06, 0.01))
	PlaceholderPalette.sphere(fire, &"ember_red", 0.05, 0.08, Vector3(-0.18, 0.14, 0.02), Vector3.ZERO, 5, 2)
	PlaceholderPalette.box(root, &"stone_dark", Vector3(1.26, 0.30, 1.02), Vector3(-0.95, 2.66, -1.06))
	PlaceholderPalette.cylinder(root, &"stone_dark", 0.25, 0.30, 1.66, Vector3(-0.95, 3.60, -1.14), Vector3.ZERO, 8)
	PlaceholderPalette.torus(root, &"stone_light", 0.24, 0.31, Vector3(-0.95, 4.38, -1.14), Vector3.ZERO, 8, 4)
	PlaceholderPalette.cylinder(root, &"iron_dark", 0.20, 0.20, 0.12, Vector3(-0.95, 4.46, -1.14), Vector3.ZERO, 8)
	PlaceholderPalette.sphere(root, &"smoke", 0.12, 0.20, Vector3(-0.99, 4.62, -1.16), Vector3.ZERO, 6, 3)
	# Open shed: heavy timber posts, tie beams and a sloped rusted iron roof.
	for post: Vector3 in [Vector3(1.50, 0.18, 1.32), Vector3(1.50, 0.18, -1.22), Vector3(0.12, 0.18, 1.38)]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.17, 2.86, 0.17), post + Vector3(0.0, 1.43, 0.0))
		PlaceholderPalette.box(root, &"stone", Vector3(0.28, 0.18, 0.28), post + Vector3(0.0, 0.09, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.58, 0.15, 0.17), Vector3(0.82, 3.02, 1.32))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.17, 0.15, 2.70), Vector3(1.50, 3.02, 0.05))
	PlaceholderPalette.box(root, &"wood", Vector3(0.12, 1.10, 0.12), Vector3(1.50, 2.48, 1.12), Vector3(-42.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"wood", Vector3(0.12, 1.16, 0.12), Vector3(0.16, 2.50, 1.24), Vector3(-40.0, 0.0, 0.0))
	var roof := PlaceholderPalette.group(root, "ShedRoof", Vector3(0.58, 3.24, 0.0), Vector3(0.0, 0.0, -10.0))
	PlaceholderPalette.box(roof, &"roof_rust", Vector3(1.98, 0.10, 3.08), Vector3.ZERO)
	for rib_x: float in [-0.82, -0.28, 0.28, 0.82]:
		PlaceholderPalette.box(roof, &"iron_dark", Vector3(0.07, 0.14, 3.12), Vector3(rib_x, 0.0, 0.0))
		PlaceholderPalette.sphere(roof, &"iron_light", 0.045, 0.07, Vector3(rib_x, 0.07, -1.38), Vector3.ZERO, 5, 2)
		PlaceholderPalette.sphere(roof, &"iron_light", 0.045, 0.07, Vector3(rib_x, 0.07, 1.38), Vector3.ZERO, 5, 2)
	# Team-blue pennant on the shed ridge.
	var pennant := PlaceholderPalette.group(root, "Pennant", Vector3(1.44, 3.20, -1.40))
	PlaceholderPalette.cylinder(pennant, &"wood_dark", 0.028, 0.036, 0.56, Vector3(0.0, 0.28, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(pennant, &"gold_bright", 0.05, 0.09, Vector3(0.0, 0.59, 0.0), Vector3.ZERO, 5, 2)
	PlaceholderPalette.box(pennant, &"team_blue", Vector3(0.34, 0.18, 0.035), Vector3(-0.19, 0.44, 0.0))
	PlaceholderPalette.box(pennant, &"team_blue_light", Vector3(0.14, 0.07, 0.04), Vector3(-0.16, 0.46, 0.0))
	PlaceholderPalette.prism(pennant, &"team_blue_dark", Vector3(0.15, 0.18, 0.035), Vector3(-0.42, 0.44, 0.0), Vector3(0.0, 0.0, -90.0))
	# Heavy crane jib with winch, rope and a hanging iron load.
	var crane := PlaceholderPalette.group(root, "Crane", Vector3(1.06, 3.06, 0.30))
	PlaceholderPalette.box(crane, &"wood_dark", Vector3(0.15, 0.82, 0.15), Vector3(0.0, 0.30, 0.0))
	PlaceholderPalette.box(crane, &"wood_dark", Vector3(0.17, 0.17, 1.66), Vector3(0.0, 0.66, 0.52))
	PlaceholderPalette.box(crane, &"wood", Vector3(0.12, 1.36, 0.12), Vector3(0.0, 0.26, 0.56), Vector3(-40.0, 0.0, 0.0))
	PlaceholderPalette.box(crane, &"iron_dark", Vector3(0.20, 0.20, 0.22), Vector3(0.0, 0.66, 1.30))
	PlaceholderPalette.cylinder(crane, &"wood_light", 0.13, 0.13, 0.34, Vector3(0.0, 0.46, -0.08), Vector3(0.0, 0.0, 90.0), 8)
	PlaceholderPalette.torus(crane, &"iron_dark", 0.10, 0.15, Vector3(0.15, 0.46, -0.08), Vector3(0.0, 0.0, 90.0), 8, 4)
	PlaceholderPalette.box(crane, &"gold", Vector3(0.06, 0.36, 0.06), Vector3(0.22, 0.46, -0.08))
	PlaceholderPalette.cylinder(crane, &"rope", 0.028, 0.028, 1.40, Vector3(0.0, -0.04, 1.32), Vector3.ZERO, 5)
	PlaceholderPalette.torus(crane, &"iron_dark", 0.06, 0.12, Vector3(0.0, -0.78, 1.32), Vector3(90.0, 0.0, 0.0), 8, 4)
	PlaceholderPalette.box(crane, &"iron_dark", Vector3(0.42, 0.34, 0.38), Vector3(0.0, -1.06, 1.32))
	PlaceholderPalette.box(crane, &"steel_dark", Vector3(0.46, 0.09, 0.42), Vector3(0.0, -0.92, 1.32))
	PlaceholderPalette.box(crane, &"gold", Vector3(0.10, 0.36, 0.40), Vector3(0.0, -1.06, 1.32))
	# Half-built siege frame and spoked wheel waiting for assembly.
	var frame := PlaceholderPalette.group(root, "SiegeFrame", Vector3(-0.10, 0.24, 0.88))
	PlaceholderPalette.box(frame, &"wood", Vector3(0.13, 0.13, 1.52), Vector3(-0.46, 0.14, 0.04))
	PlaceholderPalette.box(frame, &"wood", Vector3(0.13, 0.13, 1.52), Vector3(0.30, 0.14, 0.04))
	PlaceholderPalette.box(frame, &"wood_dark", Vector3(0.96, 0.12, 0.15), Vector3(-0.08, 0.14, -0.56))
	PlaceholderPalette.box(frame, &"wood_dark", Vector3(0.96, 0.12, 0.15), Vector3(-0.08, 0.14, 0.62))
	PlaceholderPalette.box(frame, &"wood_light", Vector3(0.10, 1.62, 0.10), Vector3(-0.08, 0.78, -0.18), Vector3(24.0, 0.0, 0.0))
	PlaceholderPalette.torus(frame, &"rope", 0.06, 0.10, Vector3(-0.08, 0.82, 0.02), Vector3(90.0, 0.0, 0.0), 8, 4)
	PlaceholderPalette.box(frame, &"gold", Vector3(0.14, 0.20, 0.10), Vector3(-0.08, 1.56, -0.48))
	var wheel := PlaceholderPalette.group(root, "SiegeWheel", Vector3(0.74, 0.68, 0.86), Vector3(0.0, 0.0, 0.0))
	PlaceholderPalette.cylinder(wheel, &"wood_dark", 0.47, 0.47, 0.15, Vector3.ZERO, Vector3(0.0, 0.0, 90.0), 12)
	PlaceholderPalette.torus(wheel, &"iron_dark", 0.42, 0.50, Vector3.ZERO, Vector3(0.0, 0.0, 90.0), 12, 4)
	PlaceholderPalette.cylinder(wheel, &"log_end", 0.14, 0.14, 0.19, Vector3.ZERO, Vector3(0.0, 0.0, 90.0), 8)
	PlaceholderPalette.cylinder(wheel, &"gold", 0.055, 0.055, 0.22, Vector3.ZERO, Vector3(0.0, 0.0, 90.0), 6)
	for spoke_i: int in range(4):
		PlaceholderPalette.box(wheel, &"wood_light", Vector3(0.075, 0.88, 0.085), Vector3.ZERO, Vector3(45.0 * float(spoke_i), 0.0, 0.0))
	# Timber stockpile, iron ingot pile and anvil on a stump.
	for log_i: int in range(3):
		var log_y: float = 0.32 if log_i < 2 else 0.56
		var log_x: float = 0.58 + 0.30 * float(log_i % 2)
		PlaceholderPalette.cylinder(root, &"bark" if log_i % 2 == 0 else &"wood", 0.115, 0.115, 1.20, Vector3(0.98 + 0.14 * float(log_i % 2), log_y, -1.14), Vector3(0.0, 0.0, 90.0), 7)
		PlaceholderPalette.cylinder(root, &"log_end", 0.09, 0.09, 0.04, Vector3(0.36, log_y, -1.14), Vector3(0.0, 0.0, 90.0), 7)
		PlaceholderPalette.cylinder(root, &"log_end", 0.09, 0.09, 0.04, Vector3(1.58, log_y, -1.14), Vector3(0.0, 0.0, 90.0), 7)
		PlaceholderPalette.box(root, &"rope", Vector3(0.06, 0.30, 0.30), Vector3(log_x + 0.32, log_y, -1.14))
	var ingots := PlaceholderPalette.group(root, "IronPile", Vector3(0.34, 0.24, -0.66))
	for ingot_i: int in range(4):
		var ingot_pos := Vector3(-0.24 + 0.24 * float(ingot_i % 2), 0.07 + 0.11 * float(ingot_i / 2), 0.08 * float(ingot_i % 2))
		PlaceholderPalette.box(ingots, &"iron_dark", Vector3(0.36, 0.12, 0.20), ingot_pos, Vector3(0.0, 6.0 * float(ingot_i), 0.0))
		PlaceholderPalette.box(ingots, &"steel_light", Vector3(0.30, 0.035, 0.14), ingot_pos + Vector3(0.0, 0.07, 0.0), Vector3(0.0, 6.0 * float(ingot_i), 0.0))
	PlaceholderPalette.box(ingots, &"steel_dark", Vector3(0.09, 0.14, 0.56), Vector3(0.30, 0.07, 0.10), Vector3(0.0, 20.0, 0.0))
	var anvil := PlaceholderPalette.group(root, "Anvil", Vector3(0.06, 0.22, 1.26))
	PlaceholderPalette.cylinder(anvil, &"bark", 0.21, 0.24, 0.42, Vector3(0.0, 0.21, 0.0), Vector3.ZERO, 9)
	PlaceholderPalette.cylinder(anvil, &"log_end", 0.19, 0.19, 0.04, Vector3(0.0, 0.43, 0.0), Vector3.ZERO, 9)
	PlaceholderPalette.box(anvil, &"iron_dark", Vector3(0.26, 0.14, 0.20), Vector3(0.0, 0.52, 0.0))
	PlaceholderPalette.box(anvil, &"iron_dark", Vector3(0.52, 0.15, 0.26), Vector3(0.0, 0.66, 0.0))
	PlaceholderPalette.prism(anvil, &"steel_dark", Vector3(0.20, 0.16, 0.18), Vector3(-0.34, 0.66, 0.0), Vector3(0.0, 0.0, -90.0))
	PlaceholderPalette.box(anvil, &"steel_light", Vector3(0.46, 0.04, 0.20), Vector3(0.0, 0.745, 0.0))
	PlaceholderPalette.box(anvil, &"wood_light", Vector3(0.07, 0.44, 0.07), Vector3(0.36, 0.74, 0.10), Vector3(0.0, 0.0, -32.0))
	PlaceholderPalette.box(anvil, &"steel_dark", Vector3(0.22, 0.12, 0.13), Vector3(0.47, 0.90, 0.10), Vector3(0.0, 0.0, -32.0))
	return root


static func _build_command_post() -> Node3D:
	var root := CharacterModelFactory._new_root("CommandPostBuildingModel")
	# Stone plinth, ashlar ground floor and dressed corner quoins.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(3.20, 0.24, 3.00), Vector3(0.0, 0.12, 0.0))
	PlaceholderPalette.box(root, &"stone", Vector3(2.70, 1.72, 2.40), Vector3(0.0, 1.10, 0.0))
	for side: float in [-1.0, 1.0]:
		for corner_z: float in [-1.0, 1.0]:
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.27, 1.74, 0.27), Vector3(side * 1.34, 1.10, corner_z * 1.19))
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.22, 0.24, 2.10), Vector3(side * 1.36, 0.42, 0.0))
	# Recessed double gate: oak doors, iron bands, ring pulls and stone arch.
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.24, 1.60, 0.30), Vector3(-0.58, 1.02, 1.20))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.24, 1.60, 0.30), Vector3(0.58, 1.02, 1.20))
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.46, 0.24, 0.34), Vector3(0.0, 1.88, 1.20))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(0.26, 0.28, 0.38), Vector3(0.0, 1.90, 1.21))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.88, 1.38, 0.11), Vector3(0.0, 0.93, 1.22))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood", Vector3(0.36, 1.26, 0.125), Vector3(side * 0.21, 0.92, 1.225))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.42, 0.08, 0.135), Vector3(side * 0.21, 0.62, 1.228))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.42, 0.08, 0.135), Vector3(side * 0.21, 1.22, 1.228))
		PlaceholderPalette.torus(root, &"gold", 0.05, 0.10, Vector3(side * 0.10, 0.96, 1.30), Vector3(90.0, 0.0, 0.0), 8, 4)
		PlaceholderPalette.sphere(root, &"gold_bright", 0.045, 0.08, Vector3(side * 0.21, 0.92, 1.295), Vector3.ZERO, 5, 2)
	# Jettied timber-framed upper hall.
	PlaceholderPalette.box(root, &"plaster", Vector3(2.40, 1.34, 2.10), Vector3(0.0, 2.66, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(2.54, 0.16, 2.24), Vector3(0.0, 2.00, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(2.50, 0.14, 0.14), Vector3(0.0, 3.31, 1.06))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(2.50, 0.14, 0.14), Vector3(0.0, 3.31, -1.06))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.14, 1.36, 0.14), Vector3(side * 1.18, 2.66, 1.04))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.14, 1.36, 0.14), Vector3(side * 1.18, 2.66, -1.04))
		PlaceholderPalette.box(root, &"wood", Vector3(0.09, 0.74, 0.085), Vector3(side * 1.34, 2.52, 1.07), Vector3(0.0, 0.0, side * 34.0))
	# Slate roof, timber ridge, gables and a central signal turret.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"roof_slate", Vector3(2.98, 0.12, 1.46), Vector3(0.0, 3.86, side * 0.54), Vector3(side * 38.0, 0.0, 0.0))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(3.02, 0.09, 0.10), Vector3(0.0, 3.37, side * 1.12))
		PlaceholderPalette.prism(root, &"plank", Vector3(2.10, 1.00, 0.10), Vector3(side * 1.19, 3.86, 0.0), Vector3(0.0, 90.0, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(3.00, 0.12, 0.15), Vector3(0.0, 4.32, 0.0))
	PlaceholderPalette.box(root, &"plank", Vector3(0.84, 0.56, 0.84), Vector3(0.0, 4.50, -0.06))
	for side: float in [-1.0, 1.0]:
		for post_z: float in [-0.40, 0.34]:
			PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 0.60, 0.10), Vector3(side * 0.40, 4.50, post_z - 0.03))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.94, 0.08, 0.94), Vector3(0.0, 4.80, -0.06))
	PlaceholderPalette.box(root, &"window_glow", Vector3(0.20, 0.28, 0.05), Vector3(0.0, 4.50, 0.37))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.26, 0.34, 0.04), Vector3(0.0, 4.50, 0.35))
	PlaceholderPalette.prism(root, &"roof_teal", Vector3(1.04, 0.48, 1.00), Vector3(0.0, 4.96, -0.06))
	PlaceholderPalette.box(root, &"gold", Vector3(0.10, 0.10, 1.02), Vector3(0.0, 4.96, -0.06))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.075, 0.14, Vector3(0.0, 5.20, -0.06), Vector3.ZERO, 6, 3)
	# Crossed swords over a blue roundel on the hall front.
	var emblem := PlaceholderPalette.group(root, "CrossedSwords", Vector3(0.0, 2.68, 1.10))
	PlaceholderPalette.cylinder(emblem, &"team_blue", 0.40, 0.40, 0.08, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 12)
	PlaceholderPalette.torus(emblem, &"gold", 0.36, 0.44, Vector3(0.0, 0.0, 0.04), Vector3(90.0, 0.0, 0.0), 12, 4)
	PlaceholderPalette.sphere(emblem, &"gold_bright", 0.08, 0.14, Vector3(0.0, 0.0, 0.06), Vector3.ZERO, 6, 3)
	for blade_side: float in [-1.0, 1.0]:
		var blade := PlaceholderPalette.group(emblem, "Sword", Vector3(0.0, 0.0, 0.07), Vector3(0.0, 0.0, blade_side * 38.0))
		PlaceholderPalette.box(blade, &"steel_light", Vector3(0.10, 0.72, 0.045), Vector3(0.0, 0.20, 0.0))
		PlaceholderPalette.prism(blade, &"steel_light", Vector3(0.10, 0.18, 0.045), Vector3(0.0, 0.65, 0.0))
		PlaceholderPalette.box(blade, &"gold", Vector3(0.32, 0.075, 0.07), Vector3(0.0, -0.20, 0.0))
		PlaceholderPalette.box(blade, &"leather_dark", Vector3(0.065, 0.24, 0.065), Vector3(0.0, -0.35, 0.0))
		PlaceholderPalette.sphere(blade, &"gold_bright", 0.06, 0.11, Vector3(0.0, -0.50, 0.0), Vector3.ZERO, 6, 3)
	# Two blue war banners flanking the emblem.
	_add_wall_banner(root, "BannerLeft", Vector3(-0.98, 2.62, 1.10), 0.34, 0.82)
	_add_wall_banner(root, "BannerRight", Vector3(0.98, 2.62, 1.10), 0.34, 0.82)
	# Stone stairs with cheek walls.
	PlaceholderPalette.box(root, &"stone", Vector3(1.50, 0.12, 0.38), Vector3(0.0, 0.30, 1.30))
	PlaceholderPalette.box(root, &"stone", Vector3(1.50, 0.12, 0.34), Vector3(0.0, 0.42, 1.43))
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.50, 0.12, 0.30), Vector3(0.0, 0.54, 1.55))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.18, 0.56, 0.56), Vector3(side * 0.82, 0.42, 1.44))
		PlaceholderPalette.sphere(root, &"stone", 0.11, 0.20, Vector3(side * 0.82, 0.76, 1.44), Vector3.ZERO, 6, 3)
	# Notice board left of the stairs.
	var board := PlaceholderPalette.group(root, "NoticeBoard", Vector3(-1.12, 0.24, 1.36))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(board, &"wood", Vector3(0.07, 1.04, 0.07), Vector3(side * 0.24, 0.52, 0.0))
	PlaceholderPalette.box(board, &"plank_light", Vector3(0.56, 0.46, 0.06), Vector3(0.0, 0.80, 0.02))
	PlaceholderPalette.box(board, &"wood_dark", Vector3(0.64, 0.07, 0.12), Vector3(0.0, 1.07, 0.01))
	PlaceholderPalette.box(board, &"cloth_cream", Vector3(0.18, 0.24, 0.03), Vector3(-0.14, 0.82, 0.055), Vector3(0.0, 0.0, 4.0))
	PlaceholderPalette.box(board, &"canvas", Vector3(0.16, 0.18, 0.03), Vector3(0.14, 0.86, 0.055), Vector3(0.0, 0.0, -5.0))
	# Braziers and an armor rack on the right.
	StructureModelFactory._add_brazier(root, Vector3(-1.05, 0.24, 1.50), 0.52)
	StructureModelFactory._add_brazier(root, Vector3(1.10, 0.24, 1.02), 0.52)
	var rack := PlaceholderPalette.group(root, "ArmorRack", Vector3(1.20, 0.24, 1.40))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(rack, &"wood_dark", Vector3(0.07, 1.24, 0.07), Vector3(side * 0.30, 0.62, 0.0))
	PlaceholderPalette.box(rack, &"wood", Vector3(0.72, 0.07, 0.08), Vector3(0.0, 1.16, 0.0))
	PlaceholderPalette.box(rack, &"steel", Vector3(0.40, 0.48, 0.20), Vector3(0.0, 0.76, 0.06))
	PlaceholderPalette.box(rack, &"steel_dark", Vector3(0.42, 0.13, 0.22), Vector3(0.0, 0.60, 0.06))
	PlaceholderPalette.box(rack, &"gold", Vector3(0.08, 0.42, 0.22), Vector3(0.0, 0.76, 0.07))
	PlaceholderPalette.box(rack, &"steel_light", Vector3(0.24, 0.24, 0.24), Vector3(-0.12, 1.34, 0.04))
	PlaceholderPalette.prism(rack, &"team_blue", Vector3(0.09, 0.22, 0.22), Vector3(-0.12, 1.52, 0.02))
	PlaceholderPalette.cylinder(rack, &"team_blue", 0.18, 0.18, 0.06, Vector3(0.22, 0.82, 0.12), Vector3(90.0, 0.0, 0.0), 9)
	PlaceholderPalette.sphere(rack, &"gold_bright", 0.055, 0.09, Vector3(0.22, 0.82, 0.16), Vector3.ZERO, 5, 2)
	return root


static func _build_university() -> Node3D:
	var root := CharacterModelFactory._new_root("UniversityBuildingModel")
	# Stone plinth and great hall with dressed corner pilasters and cornices.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(3.30, 0.22, 3.00), Vector3(0.0, 0.11, 0.0))
	PlaceholderPalette.box(root, &"stone", Vector3(2.90, 2.30, 2.30), Vector3(0.0, 1.37, 0.0))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.96, 0.22, 2.36), Vector3(0.0, 0.36, 0.0))
	PlaceholderPalette.box(root, &"stone_light", Vector3(2.96, 0.16, 2.36), Vector3(0.0, 2.48, 0.0))
	for side: float in [-1.0, 1.0]:
		for corner_z: float in [-1.0, 1.0]:
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.26, 2.30, 0.26), Vector3(side * 1.44, 1.37, corner_z * 1.14))
	# Portico: columns, architrave, pediment and gilded star.
	var columns_x: Array[float] = [-1.00, -0.34, 0.34, 1.00]
	for column_x: float in columns_x:
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.38, 0.16, 0.38), Vector3(column_x, 0.30, 1.34))
		PlaceholderPalette.cylinder(root, &"stone_light", 0.135, 0.155, 1.88, Vector3(column_x, 1.32, 1.34), Vector3.ZERO, 9)
		PlaceholderPalette.torus(root, &"stone", 0.12, 0.17, Vector3(column_x, 2.06, 1.34), Vector3.ZERO, 9, 4)
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.40, 0.16, 0.40), Vector3(column_x, 2.32, 1.34))
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.96, 0.16, 0.56), Vector3(0.0, 2.44, 1.26))
	PlaceholderPalette.prism(root, &"stone_light", Vector3(2.76, 0.62, 0.34), Vector3(0.0, 2.82, 1.27))
	PlaceholderPalette.box(root, &"gold", Vector3(2.84, 0.07, 0.38), Vector3(0.0, 2.53, 1.27))
	var pediment_star := PlaceholderPalette.group(root, "PedimentStar", Vector3(0.0, 2.78, 1.46))
	PlaceholderPalette.sphere(pediment_star, &"gold_bright", 0.11, 0.20, Vector3.ZERO, Vector3.ZERO, 6, 3)
	for ray_i: int in range(2):
		PlaceholderPalette.box(pediment_star, &"gold", Vector3(0.36, 0.055, 0.05), Vector3.ZERO, Vector3(0.0, 0.0, 45.0 + 90.0 * float(ray_i)))
	# Tall arched glowing windows between the columns and on the flank.
	for window_x: float in [-0.67, 0.67]:
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.54, 1.24, 0.10), Vector3(window_x, 1.44, 1.16))
		PlaceholderPalette.prism(root, &"stone_light", Vector3(0.54, 0.30, 0.10), Vector3(window_x, 2.20, 1.16))
		PlaceholderPalette.box(root, &"window_glow", Vector3(0.36, 0.94, 0.075), Vector3(window_x, 1.42, 1.20))
		PlaceholderPalette.prism(root, &"window_glow", Vector3(0.36, 0.24, 0.075), Vector3(window_x, 2.06, 1.20))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.055, 1.12, 0.085), Vector3(window_x, 1.56, 1.205))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.34, 0.055, 0.085), Vector3(window_x, 1.62, 1.205))
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.62, 0.10, 0.18), Vector3(window_x, 0.78, 1.21))
	StructureModelFactory._add_window(root, Vector3(1.465, 1.62, 0.0), 0.44, 0.72, 90.0, true, &"stone_light")
	# Right-hand gabled roof wing and glowing gable star.
	PlaceholderPalette.prism(root, &"roof_slate", Vector3(1.16, 0.78, 2.32), Vector3(0.86, 3.00, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.08, 0.80, 2.36), Vector3(0.86, 3.02, 0.0))
	var gable_star := PlaceholderPalette.group(root, "GableStar", Vector3(0.86, 3.04, 1.17))
	PlaceholderPalette.sphere(gable_star, &"gold_bright", 0.10, 0.18, Vector3.ZERO, Vector3.ZERO, 6, 3)
	for ray_i: int in range(2):
		PlaceholderPalette.box(gable_star, &"gold", Vector3(0.32, 0.05, 0.05), Vector3.ZERO, Vector3(0.0, 0.0, 45.0 + 90.0 * float(ray_i)))
	# Observatory drum, slit windows, banded dome, telescope and star spire.
	PlaceholderPalette.cylinder(root, &"stone_light", 0.72, 0.80, 2.00, Vector3(-0.48, 3.38, -0.24), Vector3.ZERO, 10)
	PlaceholderPalette.torus(root, &"stone_dark", 0.70, 0.82, Vector3(-0.48, 2.52, -0.24), Vector3.ZERO, 10, 4)
	PlaceholderPalette.torus(root, &"stone", 0.68, 0.80, Vector3(-0.48, 4.24, -0.24), Vector3.ZERO, 10, 4)
	for drum_angle: float in [0.0, 180.0]:
		var dir := Vector3(sin(deg_to_rad(drum_angle)), 0.0, cos(deg_to_rad(drum_angle)))
		PlaceholderPalette.box(root, &"window_glow", Vector3(0.24, 0.46, 0.08), Vector3(-0.48, 3.58, -0.24) + dir * 0.76, Vector3(0.0, drum_angle, 0.0))
		PlaceholderPalette.box(root, &"stone_dark", Vector3(0.34, 0.56, 0.06), Vector3(-0.48, 3.58, -0.24) + dir * 0.72, Vector3(0.0, drum_angle, 0.0))
	PlaceholderPalette.sphere(root, &"roof_teal", 0.82, 0.94, Vector3(-0.48, 4.70, -0.24), Vector3.ZERO, 10, 5)
	PlaceholderPalette.torus(root, &"gold", 0.70, 0.80, Vector3(-0.48, 4.40, -0.24), Vector3.ZERO, 12, 4)
	PlaceholderPalette.torus(root, &"gold", 0.50, 0.60, Vector3(-0.48, 4.94, -0.24), Vector3.ZERO, 12, 4)
	var scope := PlaceholderPalette.group(root, "Telescope", Vector3(-0.10, 5.02, 0.22), Vector3(-32.0, 16.0, 0.0))
	PlaceholderPalette.cylinder(scope, &"bronze", 0.075, 0.095, 0.86, Vector3(0.0, 0.20, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(scope, &"gold", 0.105, 0.105, 0.10, Vector3(0.0, 0.62, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(scope, &"steel_light", 0.085, 0.085, 0.05, Vector3(0.0, 0.67, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.torus(scope, &"gold", 0.07, 0.115, Vector3(0.0, 0.0, 0.0), Vector3.ZERO, 8, 4)
	PlaceholderPalette.cylinder(root, &"gold", 0.035, 0.045, 0.52, Vector3(-0.48, 5.42, -0.24), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.095, 0.17, Vector3(-0.48, 5.70, -0.24), Vector3.ZERO, 7, 3)
	PlaceholderPalette.torus(root, &"gold", 0.10, 0.16, Vector3(-0.48, 5.66, -0.24), Vector3(90.0, 0.0, 0.0), 9, 4)
	# Brass astrolabe mounted on the drum face.
	var astrolabe := PlaceholderPalette.group(root, "Astrolabe", Vector3(-0.48, 3.74, 0.58))
	PlaceholderPalette.torus(astrolabe, &"gold", 0.20, 0.28, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 12, 4)
	PlaceholderPalette.torus(astrolabe, &"team_blue_light", 0.09, 0.16, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 10, 4)
	PlaceholderPalette.box(astrolabe, &"gold_bright", Vector3(0.045, 0.54, 0.045), Vector3.ZERO, Vector3(0.0, 0.0, 26.0))
	PlaceholderPalette.sphere(astrolabe, &"gold_bright", 0.065, 0.11, Vector3(0.0, 0.0, 0.03), Vector3.ZERO, 6, 3)
	# Blue star banners flanking the portico, stone steps and scholar's books.
	for side: float in [-1.0, 1.0]:
		var banner := _add_wall_banner(root, "Banner", Vector3(side * 1.34, 1.82, 1.31), 0.34, 0.92)
		PlaceholderPalette.sphere(banner, &"gold_bright", 0.085, 0.13, Vector3(0.0, 0.06, 0.045), Vector3.ZERO, 6, 3)
		PlaceholderPalette.box(banner, &"gold", Vector3(0.28, 0.05, 0.05), Vector3(0.0, 0.06, 0.045), Vector3(0.0, 0.0, 45.0))
		PlaceholderPalette.box(banner, &"gold", Vector3(0.28, 0.05, 0.05), Vector3(0.0, 0.06, 0.045), Vector3(0.0, 0.0, -45.0))
	PlaceholderPalette.box(root, &"stone", Vector3(1.40, 0.12, 0.38), Vector3(0.0, 0.28, 1.34))
	PlaceholderPalette.box(root, &"stone", Vector3(1.40, 0.12, 0.32), Vector3(0.0, 0.40, 1.47))
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.40, 0.12, 0.28), Vector3(0.0, 0.52, 1.59))
	var books := PlaceholderPalette.group(root, "Books", Vector3(1.22, 0.24, 1.26))
	PlaceholderPalette.box(books, &"stone_light", Vector3(0.62, 0.46, 0.42), Vector3(0.0, 0.23, 0.0))
	PlaceholderPalette.box(books, &"stone", Vector3(0.70, 0.07, 0.50), Vector3(0.0, 0.49, 0.0))
	PlaceholderPalette.box(books, &"leather", Vector3(0.40, 0.10, 0.30), Vector3(-0.04, 0.58, 0.0), Vector3(0.0, 8.0, 0.0))
	PlaceholderPalette.box(books, &"royal_purple", Vector3(0.36, 0.09, 0.28), Vector3(0.02, 0.67, 0.02), Vector3(0.0, -12.0, 0.0))
	PlaceholderPalette.box(books, &"team_blue", Vector3(0.32, 0.085, 0.25), Vector3(-0.02, 0.76, 0.0), Vector3(0.0, 5.0, 0.0))
	PlaceholderPalette.box(books, &"cloth_cream", Vector3(0.30, 0.03, 0.23), Vector3(-0.02, 0.70, 0.0), Vector3(0.0, 5.0, 0.0))
	PlaceholderPalette.cylinder(books, &"cloth_cream", 0.06, 0.06, 0.36, Vector3(0.18, 0.63, 0.14), Vector3(90.0, 24.0, 0.0), 7)
	PlaceholderPalette.torus(books, &"gold", 0.04, 0.075, Vector3(0.25, 0.63, 0.21), Vector3(90.0, 24.0, 0.0), 8, 4)
	return root


static func _build_grand_bastion() -> Node3D:
	var root := CharacterModelFactory._new_root("GrandBastionBuildingModel")
	# Battered stone plinth and three stepped tiers.
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.94, 0.42, 2.94), Vector3(0.0, 0.21, 0.0))
	PlaceholderPalette.box(root, &"stone", Vector3(2.60, 1.72, 2.60), Vector3(0.0, 1.28, 0.0))
	PlaceholderPalette.box(root, &"stone", Vector3(2.24, 1.90, 2.24), Vector3(0.0, 3.09, 0.0))
	PlaceholderPalette.box(root, &"stone", Vector3(1.88, 1.58, 1.88), Vector3(0.0, 4.83, 0.0))
	PlaceholderPalette.box(root, &"stone_light", Vector3(2.34, 0.20, 2.34), Vector3(0.0, 2.14, 0.0))
	PlaceholderPalette.box(root, &"stone_light", Vector3(2.34, 0.18, 2.34), Vector3(0.0, 4.04, 0.0))
	# Four round corner turrets with conical slate caps and gold finials.
	for side_x: float in [-1.0, 1.0]:
		for side_z: float in [-1.0, 1.0]:
			PlaceholderPalette.cylinder(root, &"stone_light", 0.33, 0.36, 5.10, Vector3(side_x * 1.04, 2.97, side_z * 1.04), Vector3.ZERO, 9)
			PlaceholderPalette.torus(root, &"stone_dark", 0.30, 0.39, Vector3(side_x * 1.04, 4.62, side_z * 1.04), Vector3.ZERO, 9, 4)
			PlaceholderPalette.cylinder(root, &"roof_slate", 0.06, 0.42, 0.54, Vector3(side_x * 1.04, 5.77, side_z * 1.04), Vector3.ZERO, 9)
			PlaceholderPalette.sphere(root, &"gold_bright", 0.065, 0.11, Vector3(side_x * 1.04, 6.09, side_z * 1.04), Vector3.ZERO, 6, 3)
			PlaceholderPalette.box(root, &"soot", Vector3(0.08, 0.28, 0.06), Vector3(side_x * 1.04, 3.40, side_z * 1.405))
	# Arrow slits across the tiers.
	for tier_y: float in [2.62, 3.42]:
		for slit_x: float in [-0.42, 0.42]:
			PlaceholderPalette.box(root, &"soot", Vector3(0.09, 0.36, 0.06), Vector3(slit_x, tier_y, 1.14))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"soot", Vector3(0.06, 0.34, 0.09), Vector3(side * 1.14, 2.62, 0.0))
		PlaceholderPalette.box(root, &"soot", Vector3(0.06, 0.34, 0.09), Vector3(side * 0.96, 3.42, 0.0))
	# Iron-banded gate with stone arch surround and gold studs.
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.24, 1.52, 0.34), Vector3(-0.54, 0.98, 1.30))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.24, 1.52, 0.34), Vector3(0.54, 0.98, 1.30))
	PlaceholderPalette.box(root, &"stone_light", Vector3(1.34, 0.24, 0.36), Vector3(0.0, 1.76, 1.30))
	PlaceholderPalette.box(root, &"soot", Vector3(0.86, 1.30, 0.10), Vector3(0.0, 0.96, 1.31))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.78, 1.24, 0.12), Vector3(0.0, 0.94, 1.32))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood", Vector3(0.30, 1.16, 0.13), Vector3(side * 0.19, 0.93, 1.325))
	for band_y: float in [0.48, 0.94, 1.40]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.84, 0.09, 0.14), Vector3(0.0, band_y, 1.33))
		PlaceholderPalette.sphere(root, &"gold_bright", 0.045, 0.07, Vector3(0.0, band_y, 1.40), Vector3.ZERO, 5, 2)
	PlaceholderPalette.torus(root, &"gold", 0.055, 0.11, Vector3(0.0, 0.94, 1.43), Vector3(90.0, 0.0, 0.0), 8, 4)
	# Outer gallery with merlons, inner raised battlement and central spire.
	PlaceholderPalette.box(root, &"stone_light", Vector3(2.36, 0.22, 2.36), Vector3(0.0, 5.71, 0.0))
	for merlon_x: float in [-0.72, 0.0, 0.72]:
		for side: float in [-1.0, 1.0]:
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.34, 0.42, 0.20), Vector3(merlon_x, 6.03, side * 1.07))
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.20, 0.42, 0.34), Vector3(side * 1.07, 6.03, merlon_x))
	PlaceholderPalette.box(root, &"stone", Vector3(1.56, 0.38, 1.56), Vector3(0.0, 5.99, 0.0))
	for merlon_x: float in [-0.42, 0.42]:
		for side: float in [-1.0, 1.0]:
			PlaceholderPalette.box(root, &"stone_light", Vector3(0.30, 0.34, 0.16), Vector3(merlon_x, 6.34, side * 0.72))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"stone_light", Vector3(0.16, 0.34, 0.30), Vector3(side * 0.72, 6.34, 0.0))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.66, 0.54, 0.66), Vector3(0.0, 6.42, 0.0))
	PlaceholderPalette.box(root, &"window_glow", Vector3(0.18, 0.26, 0.05), Vector3(0.0, 6.44, 0.34))
	PlaceholderPalette.prism(root, &"roof_slate", Vector3(0.94, 0.52, 0.94), Vector3(0.0, 6.84, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.09, 0.09, 0.96), Vector3(0.0, 6.84, 0.0))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.06, 0.11, Vector3(0.0, 7.10, 0.0), Vector3.ZERO, 6, 3)
	# Twin brass ballistas on the fore gallery.
	for side: float in [-1.0, 1.0]:
		var ballista := PlaceholderPalette.group(root, "BrassBallistaLeft" if side < 0.0 else "BrassBallistaRight", Vector3(side * 0.58, 5.82, 0.58))
		PlaceholderPalette.box(ballista, &"wood_dark", Vector3(0.40, 0.10, 0.56), Vector3(0.0, 0.05, 0.0))
		PlaceholderPalette.box(ballista, &"bronze", Vector3(0.12, 0.24, 0.12), Vector3(0.0, 0.22, -0.12))
		PlaceholderPalette.box(ballista, &"bronze", Vector3(0.62, 0.07, 0.08), Vector3(0.0, 0.34, 0.04))
		for arm_side: float in [-1.0, 1.0]:
			PlaceholderPalette.box(ballista, &"bronze", Vector3(0.30, 0.055, 0.07), Vector3(arm_side * 0.34, 0.34, 0.18), Vector3(0.0, arm_side * -32.0, 0.0))
		PlaceholderPalette.box(ballista, &"cloth_cream", Vector3(0.56, 0.025, 0.025), Vector3(0.0, 0.34, 0.28))
		PlaceholderPalette.box(ballista, &"steel_light", Vector3(0.055, 0.055, 0.74), Vector3(0.0, 0.39, 0.34))
		PlaceholderPalette.prism(ballista, &"steel_light", Vector3(0.11, 0.16, 0.055), Vector3(0.0, 0.39, 0.76), Vector3(90.0, 0.0, 0.0))
		PlaceholderPalette.cylinder(ballista, &"team_blue", 0.085, 0.085, 0.08, Vector3(0.0, 0.36, -0.16), Vector3(0.0, 0.0, 90.0), 7)
	# Braziers and long blue-gold banners on the front wall.
	StructureModelFactory._add_brazier(root, Vector3(-0.88, 5.82, 0.88), 0.42)
	StructureModelFactory._add_brazier(root, Vector3(0.88, 5.82, 0.88), 0.42)
	_add_wall_banner(root, "BannerLeft", Vector3(-0.48, 4.86, 0.97), 0.32, 1.14)
	_add_wall_banner(root, "BannerRight", Vector3(0.48, 4.86, 0.97), 0.32, 1.14)
	return root


## Straight rope/cable run between two world-local points (box aligned to segment).
static func _rope_line(parent: Node3D, mat_id: StringName, from: Vector3, to: Vector3, thickness: float = 0.035) -> void:
	var delta: Vector3 = to - from
	var length: float = delta.length()
	if length <= 0.001:
		return
	var mid: Vector3 = (from + to) * 0.5
	var pitch_deg: float = rad_to_deg(-asin(clampf(delta.y / length, -1.0, 1.0)))
	var yaw_deg: float = rad_to_deg(atan2(delta.x, delta.z))
	PlaceholderPalette.box(parent, mat_id, Vector3(thickness, thickness, length), mid, Vector3(pitch_deg, yaw_deg, 0.0), "Rope")


static func _build_dock() -> Node3D:
	var root := CharacterModelFactory._new_root("DockBuildingModel")
	# Stone shore quay at the back (-Z).
	PlaceholderPalette.box(root, &"stone_dark", Vector3(2.50, 0.30, 0.90), Vector3(0.0, 0.15, -0.72))
	PlaceholderPalette.box(root, &"stone", Vector3(0.60, 0.34, 0.94), Vector3(-0.94, 0.17, -0.72))
	PlaceholderPalette.box(root, &"stone", Vector3(0.60, 0.34, 0.94), Vector3(0.94, 0.17, -0.72))
	PlaceholderPalette.box(root, &"plank", Vector3(2.10, 0.07, 0.52), Vector3(0.20, 0.32, -0.58))
	# Shore-side boathouse with timber frame, door, glowing window and teal roof.
	PlaceholderPalette.box(root, &"wood", Vector3(1.34, 1.80, 0.72), Vector3(-0.55, 1.20, -0.82))
	PlaceholderPalette.box(root, &"plank", Vector3(1.36, 0.10, 0.74), Vector3(-0.55, 0.72, -0.82))
	for post_x: float in [-1.17, 0.07]:
		for post_z: float in [-1.15, -0.49]:
			PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 1.84, 0.10), Vector3(post_x, 1.22, post_z))
	PlaceholderPalette.box(root, &"team_blue", Vector3(1.38, 0.11, 0.055), Vector3(-0.55, 1.88, -0.455))
	PlaceholderPalette.box(root, &"gold", Vector3(1.38, 0.05, 0.06), Vector3(-0.55, 2.04, -0.455))
	PlaceholderPalette.box(root, &"soot", Vector3(0.50, 1.02, 0.06), Vector3(-0.72, 0.82, -0.445))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.44, 0.96, 0.07), Vector3(-0.72, 0.80, -0.44))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.46, 0.07, 0.08), Vector3(-0.72, 1.12, -0.43))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.46, 0.07, 0.08), Vector3(-0.72, 0.52, -0.43))
	PlaceholderPalette.box(root, &"stone_light", Vector3(0.62, 0.10, 0.30), Vector3(-0.72, 0.35, -0.30))
	StructureModelFactory._add_window(root, Vector3(-0.20, 1.36, -0.45), 0.28, 0.28, 0.0, true, &"wood_dark")
	PlaceholderPalette.prism(root, &"roof_teal", Vector3(1.62, 0.72, 0.92), Vector3(-0.55, 2.46, -0.76))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.66, 0.09, 0.10), Vector3(-0.55, 2.12, -0.30))
	PlaceholderPalette.box(root, &"gold", Vector3(0.10, 0.08, 0.94), Vector3(-0.55, 2.83, -0.76))
	# Timber pier extending forward (+Z) on piled posts.
	PlaceholderPalette.box(root, &"plank", Vector3(0.98, 0.10, 1.54), Vector3(0.26, 0.42, 0.52))
	for joist_x: float in [0.02, 0.50]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.09, 0.11, 1.56), Vector3(joist_x, 0.32, 0.52))
	for plank_z: float in [0.02, 0.58, 1.10]:
		PlaceholderPalette.box(root, &"plank_light", Vector3(1.00, 0.035, 0.13), Vector3(0.26, 0.485, plank_z))
	for post_z: float in [-0.14, 0.36, 1.22]:
		PlaceholderPalette.cylinder(root, &"wood_dark", 0.085, 0.11, 1.14, Vector3(0.72, 0.57, post_z), Vector3.ZERO, 7)
		PlaceholderPalette.torus(root, &"rope", 0.075, 0.115, Vector3(0.72, 1.04, post_z), Vector3.ZERO, 8, 4)
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.085, 0.11, 1.14, Vector3(-0.18, 0.57, 1.22), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.085, 0.11, 1.14, Vector3(-0.18, 0.57, 0.36), Vector3.ZERO, 7)
	_rope_line(root, &"rope", Vector3(0.72, 1.02, 1.20), Vector3(-0.18, 1.02, 1.20), 0.04)
	_rope_line(root, &"rope", Vector3(0.72, 1.02, 0.38), Vector3(0.72, 1.02, -0.12), 0.04)
	_rope_line(root, &"rope", Vector3(-0.18, 1.02, 1.20), Vector3(-0.18, 1.02, 0.40), 0.04)
	_rope_line(root, &"rope", Vector3(0.70, 1.08, 0.36), Vector3(1.00, 2.10, -0.10), 0.035)
	# Timber hoist crane on the quay: post, jib, winch, rope, hook and cargo.
	var crane := PlaceholderPalette.group(root, "Crane", Vector3(1.00, 0.30, -0.62))
	PlaceholderPalette.box(crane, &"wood_dark", Vector3(0.17, 2.20, 0.17), Vector3(0.0, 1.10, 0.0))
	PlaceholderPalette.box(crane, &"stone", Vector3(0.30, 0.20, 0.30), Vector3(0.0, 0.10, 0.0))
	PlaceholderPalette.box(crane, &"wood_dark", Vector3(0.15, 0.15, 1.36), Vector3(0.0, 2.06, 0.54), Vector3(-4.0, 0.0, 0.0))
	PlaceholderPalette.box(crane, &"wood", Vector3(0.11, 1.24, 0.11), Vector3(0.0, 1.68, 0.32), Vector3(42.0, 0.0, 0.0))
	PlaceholderPalette.box(crane, &"iron_dark", Vector3(0.18, 0.16, 0.18), Vector3(0.0, 2.02, 1.12))
	PlaceholderPalette.cylinder(crane, &"wood_light", 0.12, 0.12, 0.32, Vector3(0.0, 1.52, -0.14), Vector3(0.0, 0.0, 90.0), 8)
	PlaceholderPalette.torus(crane, &"iron_dark", 0.09, 0.14, Vector3(0.14, 1.52, -0.14), Vector3(0.0, 0.0, 90.0), 8, 4)
	PlaceholderPalette.box(crane, &"gold", Vector3(0.055, 0.34, 0.055), Vector3(0.21, 1.52, -0.14))
	PlaceholderPalette.cylinder(crane, &"rope", 0.026, 0.026, 1.58, Vector3(0.0, 1.20, 1.06), Vector3.ZERO, 5)
	PlaceholderPalette.torus(crane, &"iron_dark", 0.06, 0.115, Vector3(0.0, 0.36, 1.06), Vector3(90.0, 0.0, 0.0), 8, 4)
	PlaceholderPalette.box(crane, &"wood", Vector3(0.32, 0.28, 0.32), Vector3(0.0, 0.16, 1.06))
	PlaceholderPalette.box(crane, &"wood_dark", Vector3(0.34, 0.06, 0.34), Vector3(0.0, 0.32, 1.06))
	PlaceholderPalette.box(crane, &"team_blue", Vector3(0.14, 0.07, 0.035), Vector3(0.0, 0.20, 1.23))
	_rope_line(crane, &"rope", Vector3(-0.14, 0.34, 1.06), Vector3(-0.10, 0.28, 1.06), 0.025)
	_rope_line(crane, &"rope", Vector3(0.14, 0.34, 1.06), Vector3(0.10, 0.28, 1.06), 0.025)
	# Pier cargo: crate, barrels, sack, fish creel, nets with floats and rope coils.
	StructureModelFactory._add_crate(root, Vector3(0.44, 0.47, 0.48), 0.30, 16.0)
	StructureModelFactory._add_barrel(root, Vector3(0.54, 0.47, 1.02), 0.15, 0.40)
	StructureModelFactory._add_barrel(root, Vector3(0.98, 0.30, -0.88), 0.17, 0.46)
	StructureModelFactory._add_sack(root, Vector3(0.04, 0.47, 0.26), 0.15)
	PlaceholderPalette.cylinder(root, &"thatch", 0.15, 0.19, 0.30, Vector3(0.42, 0.63, 0.14), Vector3.ZERO, 8)
	PlaceholderPalette.torus(root, &"wood_dark", 0.13, 0.18, Vector3(0.42, 0.75, 0.14), Vector3.ZERO, 8, 4)
	PlaceholderPalette.box(root, &"fish_blue", Vector3(0.055, 0.14, 0.035), Vector3(0.38, 0.86, 0.12), Vector3(0.0, 0.0, 18.0))
	PlaceholderPalette.box(root, &"fish_blue", Vector3(0.05, 0.12, 0.035), Vector3(0.47, 0.85, 0.15), Vector3(0.0, 0.0, -14.0))
	var nets := PlaceholderPalette.group(root, "Nets", Vector3(0.72, 0.72, 0.74), Vector3(-10.0, 0.0, 0.0))
	PlaceholderPalette.box(nets, &"rope", Vector3(0.045, 0.36, 0.48), Vector3(-0.07, 0.0, 0.0))
	for net_bar: float in [-0.14, 0.16]:
		PlaceholderPalette.box(nets, &"rope", Vector3(0.05, 0.34, 0.035), Vector3(-0.07, 0.0, net_bar))
	for float_z: float in [-0.19, 0.02, 0.21]:
		PlaceholderPalette.sphere(nets, &"wood_light", 0.055, 0.10, Vector3(-0.10, 0.20, float_z), Vector3.ZERO, 5, 2)
	PlaceholderPalette.sphere(nets, &"team_blue_light", 0.045, 0.08, Vector3(-0.10, -0.19, 0.0), Vector3.ZERO, 5, 2)
	PlaceholderPalette.torus(root, &"rope", 0.085, 0.15, Vector3(0.02, 0.53, 0.84), Vector3.ZERO, 10, 4)
	PlaceholderPalette.torus(root, &"rope", 0.07, 0.13, Vector3(0.62, 0.33, -0.34), Vector3.ZERO, 10, 4)
	# Blue pennant on the boathouse ridge and a small pier-end pennant.
	var banner := PlaceholderPalette.group(root, "Banner", Vector3(-0.55, 2.82, -1.08))
	PlaceholderPalette.cylinder(banner, &"wood_dark", 0.03, 0.038, 0.48, Vector3(0.0, 0.24, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(banner, &"gold_bright", 0.055, 0.10, Vector3(0.0, 0.50, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(banner, &"team_blue", Vector3(0.38, 0.20, 0.035), Vector3(0.21, 0.37, 0.0))
	PlaceholderPalette.box(banner, &"team_blue_light", Vector3(0.15, 0.08, 0.04), Vector3(0.17, 0.39, 0.0))
	PlaceholderPalette.prism(banner, &"team_blue_dark", Vector3(0.16, 0.20, 0.035), Vector3(0.48, 0.37, 0.0), Vector3(0.0, 0.0, -90.0))
	var pier_banner := PlaceholderPalette.group(root, "PierBanner", Vector3(0.72, 1.14, 1.22))
	PlaceholderPalette.cylinder(pier_banner, &"wood_dark", 0.028, 0.035, 0.40, Vector3(0.0, 0.20, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.box(pier_banner, &"team_blue", Vector3(0.035, 0.18, 0.30), Vector3(0.0, 0.33, -0.16))
	PlaceholderPalette.box(pier_banner, &"team_blue_light", Vector3(0.04, 0.07, 0.13), Vector3(0.0, 0.35, -0.12))
	PlaceholderPalette.prism(pier_banner, &"team_blue_dark", Vector3(0.035, 0.16, 0.035), Vector3(0.0, 0.33, -0.38), Vector3(-90.0, 0.0, 0.0))
	# Mooring cleat and coiled hawser at the quay edge.
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.34, 0.10, 0.10), Vector3(0.92, 0.40, -0.34))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.09, 0.18, 0.09), Vector3(0.80, 0.37, -0.34))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.09, 0.18, 0.09), Vector3(1.04, 0.37, -0.34))
	return root


static func _build_berry() -> Node3D:
	var root := CharacterModelFactory._new_root("BerryBushResourceModel")
	# Low leafy base ring, woody stems and mounded bush lobes.
	for leaf_i: int in range(6):
		var leaf_angle: float = TAU * float(leaf_i) / 6.0
		PlaceholderPalette.sphere(root, &"forest_dark" if leaf_i % 2 == 0 else &"leaf_dark", 0.17, 0.30, Vector3(sin(leaf_angle) * 0.40, 0.12, cos(leaf_angle) * 0.34), Vector3.ZERO, 7, 3)
	for stem: Vector3 in [Vector3(-0.24, 0.32, -0.04), Vector3(0.14, 0.36, -0.10), Vector3(0.02, 0.30, 0.20)]:
		PlaceholderPalette.cylinder(root, &"bark", 0.035, 0.055, 0.46, stem, Vector3(0.0, 0.0, (stem.x - 0.02) * -45.0), 6)
	PlaceholderPalette.sphere(root, &"forest_green", 0.33, 0.62, Vector3(-0.24, 0.48, -0.04), Vector3.ZERO, 9, 4)
	PlaceholderPalette.sphere(root, &"leaf_green", 0.31, 0.62, Vector3(0.16, 0.52, -0.12), Vector3.ZERO, 9, 4)
	PlaceholderPalette.sphere(root, &"forest_green", 0.27, 0.54, Vector3(0.04, 0.40, 0.22), Vector3.ZERO, 8, 4)
	PlaceholderPalette.sphere(root, &"leaf_green", 0.25, 0.50, Vector3(-0.04, 0.74, 0.0), Vector3.ZERO, 8, 4)
	PlaceholderPalette.sphere(root, &"forest_light", 0.20, 0.40, Vector3(0.22, 0.70, 0.02), Vector3.ZERO, 8, 3)
	PlaceholderPalette.sphere(root, &"forest_light", 0.18, 0.36, Vector3(-0.32, 0.62, 0.14), Vector3.ZERO, 7, 3)
	# Leaf sprays and individual red and purple berries dotted over the lobes.
	var sprays: Array[Vector4] = [Vector4(-0.14, 0.96, 0.02, 22.0), Vector4(0.16, 0.88, -0.06, -26.0), Vector4(0.40, 0.50, 0.08, -44.0), Vector4(-0.44, 0.42, 0.02, 40.0), Vector4(0.08, 0.54, 0.42, 6.0)]
	for spray: Vector4 in sprays:
		PlaceholderPalette.prism(root, &"leaf_green" if int(absf(spray.x) * 10.0) % 2 == 0 else &"forest_light", Vector3(0.16, 0.26, 0.07), Vector3(spray.x, spray.y, spray.z), Vector3(-12.0, 0.0, spray.w))
	var red_berries: Array[Vector3] = [
		Vector3(-0.38, 0.56, 0.22), Vector3(-0.22, 0.78, 0.24), Vector3(-0.02, 0.88, 0.26),
		Vector3(0.24, 0.74, 0.20), Vector3(0.38, 0.52, 0.12), Vector3(-0.10, 0.52, 0.46),
		Vector3(0.12, 0.38, 0.44), Vector3(-0.34, 0.34, 0.24), Vector3(-0.34, 0.72, -0.20),
		Vector3(0.14, 0.94, 0.04),
	]
	for berry_pos: Vector3 in red_berries:
		PlaceholderPalette.sphere(root, &"berry_red", 0.055, 0.11, berry_pos, Vector3.ZERO, 6, 3)
	var purple_berries: Array[Vector3] = [
		Vector3(0.34, 0.66, -0.22), Vector3(0.04, 0.58, -0.34), Vector3(-0.22, 0.44, -0.34),
		Vector3(0.44, 0.36, -0.02), Vector3(0.02, 0.98, -0.08),
	]
	for berry_pos: Vector3 in purple_berries:
		PlaceholderPalette.sphere(root, &"royal_purple", 0.052, 0.10, berry_pos, Vector3.ZERO, 6, 3)
	# White blossoms with gold centres.
	var blossoms: Array[Vector3] = [
		Vector3(-0.20, 0.86, 0.18), Vector3(0.10, 0.92, 0.14), Vector3(0.30, 0.62, 0.24),
		Vector3(-0.06, 0.50, 0.42), Vector3(-0.42, 0.50, 0.06), Vector3(0.26, 0.44, -0.16),
	]
	for blossom_pos: Vector3 in blossoms:
		PlaceholderPalette.sphere(root, &"cloth_white", 0.05, 0.09, blossom_pos, Vector3.ZERO, 6, 2)
	for centre_pos: Vector3 in [Vector3(-0.17, 0.89, 0.21), Vector3(0.12, 0.95, 0.16), Vector3(0.32, 0.65, 0.26)]:
		PlaceholderPalette.sphere(root, &"gold_bright", 0.032, 0.06, centre_pos, Vector3.ZERO, 5, 2)
	# Woven basket with freshly picked berries.
	var basket := PlaceholderPalette.group(root, "Basket", Vector3(0.42, 0.0, 0.40), Vector3(0.0, 18.0, 0.0))
	PlaceholderPalette.cylinder(basket, &"thatch", 0.17, 0.13, 0.17, Vector3(0.0, 0.085, 0.0), Vector3.ZERO, 9)
	PlaceholderPalette.torus(basket, &"wood_dark", 0.15, 0.19, Vector3(0.0, 0.17, 0.0), Vector3.ZERO, 9, 4)
	PlaceholderPalette.torus(basket, &"rope", 0.15, 0.19, Vector3(0.0, 0.24, 0.0), Vector3(90.0, 0.0, 0.0), 10, 4)
	PlaceholderPalette.box(basket, &"team_blue", Vector3(0.18, 0.055, 0.035), Vector3(0.0, 0.215, 0.165))
	PlaceholderPalette.box(basket, &"team_blue_light", Vector3(0.07, 0.03, 0.04), Vector3(0.0, 0.215, 0.17))
	for berry_i: int in range(4):
		var berry_mat: StringName = &"berry_red" if berry_i % 2 == 0 else &"royal_purple"
		PlaceholderPalette.sphere(basket, berry_mat, 0.05, 0.09, Vector3(-0.08 + 0.06 * float(berry_i), 0.20, 0.04 - 0.04 * float(berry_i % 2)), Vector3.ZERO, 6, 2)
	return root


static func _build_sheep() -> Node3D:
	# Named-pivot ewe + lamb model lives in SheepModelBuilder for readability.
	return SheepModelBuilder.build_sheep()


static func _build_deer() -> Node3D:
	var root := CharacterModelFactory._new_root("DeerResourceModel")
	# Pivoted stag facing +Z: body bob/tilt, neck/head peck, four hip-pivoted
	# legs and a tail swish. Rest transforms, meshes and bounds are unchanged.
	var body_pivot_pos := Vector3(0.0, 0.82, 0.0)
	var body := PlaceholderPalette.group(root, "body", body_pivot_pos)
	# Stag body facing +Z: deer coat barrel, pale belly and rump patch.
	PlaceholderPalette.sphere(body, &"deer_coat", 0.30, 0.58, Vector3(0.0, 0.86, -0.06) - body_pivot_pos, Vector3.ZERO, 9, 5)
	PlaceholderPalette.sphere(body, &"deer_coat", 0.26, 0.52, Vector3(0.0, 0.88, 0.34) - body_pivot_pos, Vector3.ZERO, 8, 4)
	PlaceholderPalette.sphere(body, &"deer_coat", 0.27, 0.54, Vector3(0.0, 0.84, -0.42) - body_pivot_pos, Vector3.ZERO, 8, 4)
	PlaceholderPalette.sphere(body, &"cloth_cream", 0.20, 0.40, Vector3(0.0, 0.68, 0.02) - body_pivot_pos, Vector3.ZERO, 8, 4)
	PlaceholderPalette.sphere(body, &"cloth_white", 0.14, 0.28, Vector3(0.0, 0.80, -0.62) - body_pivot_pos, Vector3.ZERO, 7, 3)
	# Four slender legs with dark hooves and pale inner socks, hinged at the hip.
	for leg_x: float in [-0.17, 0.17]:
		for leg_z: float in [-0.42, 0.30]:
			var leg_name: String = "leg_" + ("f" if leg_z > 0.0 else "r") + ("l" if leg_x < 0.0 else "r")
			var hip_pos := Vector3(leg_x, 0.64, leg_z)
			var leg := PlaceholderPalette.group(root, leg_name, hip_pos)
			PlaceholderPalette.box(leg, &"deer_coat", Vector3(0.085, 0.52, 0.10), Vector3(leg_x, 0.38, leg_z) - hip_pos, Vector3(leg_z * 5.0, 0.0, 0.0))
			PlaceholderPalette.box(leg, &"cloth_cream", Vector3(0.07, 0.18, 0.08), Vector3(leg_x, 0.26, leg_z) - hip_pos)
			PlaceholderPalette.box(leg, &"boar_dark", Vector3(0.095, 0.09, 0.14), Vector3(leg_x, 0.045, leg_z + 0.01) - hip_pos)
	# Upright neck, wedge head, muzzle, dark nose, eyes and ears on a head pivot.
	var head_world := Vector3(0.0, 1.02, 0.40)
	var head := PlaceholderPalette.group(body, "head", head_world - body_pivot_pos)
	PlaceholderPalette.box(head, &"deer_coat", Vector3(0.22, 0.46, 0.26), Vector3(0.0, 1.20, 0.52) - head_world, Vector3(24.0, 0.0, 0.0))
	PlaceholderPalette.box(head, &"cloth_cream", Vector3(0.15, 0.30, 0.06), Vector3(0.0, 1.16, 0.66) - head_world, Vector3(24.0, 0.0, 0.0))
	PlaceholderPalette.sphere(head, &"deer_coat", 0.15, 0.28, Vector3(0.0, 1.40, 0.66) - head_world, Vector3.ZERO, 8, 4)
	PlaceholderPalette.box(head, &"team_blue", Vector3(0.25, 0.07, 0.07), Vector3(0.0, 1.33, 0.52) - head_world, Vector3(24.0, 0.0, 0.0))
	PlaceholderPalette.box(head, &"team_blue_light", Vector3(0.09, 0.08, 0.04), Vector3(0.0, 1.31, 0.57) - head_world, Vector3(24.0, 0.0, 0.0))
	PlaceholderPalette.box(head, &"deer_coat", Vector3(0.15, 0.15, 0.24), Vector3(0.0, 1.34, 0.84) - head_world, Vector3(14.0, 0.0, 0.0))
	PlaceholderPalette.sphere(head, &"soot", 0.055, 0.10, Vector3(0.0, 1.32, 0.97) - head_world, Vector3.ZERO, 6, 3)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(head, &"hair_dark", 0.032, 0.055, Vector3(side * 0.10, 1.43, 0.75) - head_world, Vector3.ZERO, 5, 2)
		PlaceholderPalette.prism(head, &"deer_coat", Vector3(0.11, 0.22, 0.05), Vector3(side * 0.20, 1.53, 0.58) - head_world, Vector3(-18.0, 0.0, side * -38.0))
		PlaceholderPalette.prism(head, &"cloth_cream", Vector3(0.06, 0.15, 0.045), Vector3(side * 0.21, 1.53, 0.59) - head_world, Vector3(-18.0, 0.0, side * -38.0))
	# Proud branching antlers: tan main beams with three tines each.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.cylinder(head, &"bone", 0.026, 0.038, 0.26, Vector3(side * 0.13, 1.56, 0.50) - head_world, Vector3(-8.0, 0.0, side * -26.0), 6)
		PlaceholderPalette.cylinder(head, &"bone", 0.020, 0.030, 0.26, Vector3(side * 0.26, 1.65, 0.45) - head_world, Vector3(-8.0, 0.0, side * -56.0), 6)
		PlaceholderPalette.cylinder(head, &"bone", 0.016, 0.024, 0.20, Vector3(side * 0.37, 1.66, 0.55) - head_world, Vector3(30.0, 0.0, side * -16.0), 5)
		PlaceholderPalette.cylinder(head, &"bone", 0.016, 0.024, 0.18, Vector3(side * 0.30, 1.68, 0.26) - head_world, Vector3(-40.0, 0.0, side * 4.0), 5)
		PlaceholderPalette.cylinder(head, &"bone", 0.014, 0.020, 0.16, Vector3(side * 0.23, 1.62, 0.30) - head_world, Vector3(-44.0, 0.0, side * 12.0), 5)
	# White tail tuft on its own pivot, grass clump and fallen leaves.
	var tail_world := Vector3(0.0, 0.98, -0.68)
	var tail := PlaceholderPalette.group(body, "tail", tail_world - body_pivot_pos)
	PlaceholderPalette.sphere(tail, &"cloth_white", 0.08, 0.15, Vector3.ZERO, Vector3(28.0, 0.0, 0.0), 6, 3)
	for grass_i: int in range(5):
		var gx: float = -0.44 + 0.22 * float(grass_i)
		PlaceholderPalette.prism(root, &"forest_light" if grass_i % 2 == 0 else &"leaf_green", Vector3(0.09, 0.22, 0.05), Vector3(gx, 0.09, 0.62 - 0.08 * float(grass_i % 2)), Vector3(0.0, 0.0, 12.0 - 6.0 * float(grass_i)))
	return root


static func _build_boar() -> Node3D:
	var root := CharacterModelFactory._new_root("BoarResourceModel")
	# Pivoted boar facing +Z: body shake/lean, rooting head with tusks, short
	# heavy legs hinged at the shoulder and a curly tail. Rest pose preserved.
	var body_pivot_pos := Vector3(0.0, 0.62, 0.0)
	var body := PlaceholderPalette.group(root, "body", body_pivot_pos)
	# Stocky barrel body, bristling back ridge and shaggy shoulder hump.
	PlaceholderPalette.sphere(body, &"boar_dark", 0.36, 0.66, Vector3(0.0, 0.62, -0.06) - body_pivot_pos, Vector3.ZERO, 9, 5)
	PlaceholderPalette.sphere(body, &"boar_dark", 0.32, 0.62, Vector3(0.0, 0.66, 0.36) - body_pivot_pos, Vector3.ZERO, 9, 4)
	PlaceholderPalette.sphere(body, &"boar_dark", 0.28, 0.52, Vector3(0.0, 0.56, -0.40) - body_pivot_pos, Vector3.ZERO, 8, 4)
	PlaceholderPalette.sphere(body, &"cloth_brown", 0.20, 0.42, Vector3(0.0, 0.50, 0.02) - body_pivot_pos, Vector3.ZERO, 8, 4)
	for ridge_i: int in range(5):
		var rz: float = -0.40 + 0.18 * float(ridge_i)
		PlaceholderPalette.prism(body, &"hair_dark", Vector3(0.11, 0.22, 0.13), Vector3(0.0, 0.92 - 0.03 * absf(float(ridge_i) - 2.0), rz) - body_pivot_pos, Vector3(-28.0, 0.0, 0.0))
	# Short sturdy legs with split dark hooves; mud caked on the hocks.
	for leg_x: float in [-0.24, 0.24]:
		for leg_z: float in [-0.36, 0.32]:
			var leg_name: String = "leg_" + ("f" if leg_z > 0.0 else "r") + ("l" if leg_x < 0.0 else "r")
			var hip_pos := Vector3(leg_x, 0.40, leg_z)
			var leg := PlaceholderPalette.group(root, leg_name, hip_pos)
			PlaceholderPalette.box(leg, &"boar_dark", Vector3(0.14, 0.34, 0.15), Vector3(leg_x, 0.22, leg_z) - hip_pos)
			PlaceholderPalette.box(leg, &"hair_dark", Vector3(0.15, 0.10, 0.17), Vector3(leg_x, 0.05, leg_z + 0.01) - hip_pos)
			PlaceholderPalette.sphere(leg, &"cloth_brown", 0.07, 0.10, Vector3(leg_x, 0.14, leg_z + 0.04) - hip_pos, Vector3.ZERO, 6, 2)
	# Wedge head, elongated snout disc, tusks, small ears and red eyes on head pivot.
	var head_world := Vector3(0.0, 0.70, 0.42)
	var head := PlaceholderPalette.group(body, "head", head_world - body_pivot_pos)
	PlaceholderPalette.box(head, &"team_blue", Vector3(0.34, 0.07, 0.09), Vector3(0.0, 0.76, 0.45) - head_world)
	PlaceholderPalette.box(head, &"team_blue_light", Vector3(0.12, 0.08, 0.04), Vector3(0.0, 0.76, 0.50) - head_world)
	PlaceholderPalette.prism(head, &"boar_dark", Vector3(0.42, 0.44, 0.50), Vector3(0.0, 0.72, 0.66) - head_world, Vector3(90.0, 0.0, 0.0))
	PlaceholderPalette.box(head, &"boar_dark", Vector3(0.30, 0.28, 0.34), Vector3(0.0, 0.68, 0.87) - head_world, Vector3(10.0, 0.0, 0.0))
	PlaceholderPalette.box(head, &"cloth_brown", Vector3(0.36, 0.30, 0.16), Vector3(0.0, 0.68, 0.98) - head_world, Vector3(10.0, 0.0, 0.0))
	PlaceholderPalette.cylinder(head, &"hair_dark", 0.13, 0.15, 0.06, Vector3(0.0, 0.66, 1.05) - head_world, Vector3(90.0, 0.0, 0.0), 9)
	PlaceholderPalette.sphere(head, &"soot", 0.055, 0.06, Vector3(0.0, 0.67, 1.09) - head_world, Vector3.ZERO, 6, 2)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.prism(head, &"cloth_white", Vector3(0.08, 0.26, 0.07), Vector3(side * 0.17, 0.63, 0.94) - head_world, Vector3(22.0, 0.0, side * 24.0))
		PlaceholderPalette.sphere(head, &"ember_red", 0.035, 0.06, Vector3(side * 0.15, 0.84, 0.72) - head_world, Vector3.ZERO, 5, 2)
		PlaceholderPalette.prism(head, &"hair_dark", Vector3(0.13, 0.22, 0.07), Vector3(side * 0.20, 0.95, 0.55) - head_world, Vector3(-16.0, 0.0, side * -34.0))
	# Curly tail on its own pivot, mud wallow puddle and tufts of marsh grass.
	var tail_world := Vector3(0.0, 0.68, -0.64)
	var tail := PlaceholderPalette.group(body, "tail", tail_world - body_pivot_pos)
	PlaceholderPalette.torus(tail, &"boar_dark", 0.055, 0.105, Vector3.ZERO, Vector3(0.0, 0.0, 90.0), 8, 4)
	PlaceholderPalette.cylinder(root, &"cloth_brown", 0.36, 0.42, 0.05, Vector3(0.46, 0.025, 0.24), Vector3.ZERO, 10)
	PlaceholderPalette.cylinder(root, &"water_light", 0.24, 0.26, 0.02, Vector3(0.46, 0.055, 0.24), Vector3.ZERO, 10)
	for grass_i: int in range(4):
		var gx: float = -0.46 + 0.18 * float(grass_i)
		PlaceholderPalette.prism(root, &"forest_light" if grass_i % 2 == 0 else &"leaf_green", Vector3(0.10, 0.26, 0.05), Vector3(gx, 0.11, -0.62 + 0.06 * float(grass_i % 2)), Vector3(0.0, 0.0, -14.0 + 8.0 * float(grass_i)))
	return root


static func _build_fish() -> Node3D:
	var root := CharacterModelFactory._new_root("FishShoalResourceModel")
	# Shallow irregular shoal water disc with ripples and foam fringe.
	PlaceholderPalette.cylinder(root, &"water_blue", 0.78, 0.84, 0.06, Vector3(0.0, 0.03, 0.0), Vector3.ZERO, 12)
	PlaceholderPalette.cylinder(root, &"water_light", 0.56, 0.62, 0.04, Vector3(0.04, 0.065, -0.02), Vector3.ZERO, 12)
	for ripple_i: int in range(3):
		var ripple_r: float = 0.26 + 0.20 * float(ripple_i)
		PlaceholderPalette.torus(root, &"water_foam", ripple_r, ripple_r + 0.035, Vector3(0.0, 0.085, 0.0), Vector3.ZERO, 14, 4)
	# Three leaping silver fish arcing above the shoal with fins and forked tails.
	var fish_specs: Array[Vector4] = [Vector4(-0.26, 0.34, 0.10, 32.0), Vector4(0.20, 0.50, -0.14, -40.0), Vector4(0.02, 0.26, 0.30, 12.0)]
	var fish_mats: Array[StringName] = [&"fish_blue", &"water_light", &"cloth_navy"]
	for fish_i: int in range(3):
		var spec: Vector4 = fish_specs[fish_i]
		var fish := PlaceholderPalette.group(root, "Fish%d" % fish_i, Vector3(spec.x, spec.y, spec.z), Vector3(0.0, spec.w, 0.0))
		PlaceholderPalette.sphere(fish, fish_mats[fish_i], 0.13, 0.24, Vector3.ZERO, Vector3(0.0, 0.0, 90.0), 8, 4)
		PlaceholderPalette.sphere(fish, &"cloth_white", 0.09, 0.17, Vector3(0.02, -0.05, 0.0), Vector3(0.0, 0.0, 90.0), 7, 3)
		PlaceholderPalette.prism(fish, fish_mats[fish_i], Vector3(0.17, 0.22, 0.04), Vector3(-0.27, 0.02, 0.0), Vector3(0.0, 0.0, 90.0))
		PlaceholderPalette.prism(fish, &"cloth_navy", Vector3(0.13, 0.20, 0.035), Vector3(-0.26, 0.11, 0.0), Vector3(0.0, 0.0, 128.0))
		PlaceholderPalette.prism(fish, &"cloth_navy", Vector3(0.13, 0.20, 0.035), Vector3(-0.26, -0.07, 0.0), Vector3(0.0, 0.0, -128.0))
		PlaceholderPalette.prism(fish, &"cloth_navy", Vector3(0.08, 0.16, 0.035), Vector3(0.0, 0.16, 0.0), Vector3(0.0, 0.0, 0.0))
		PlaceholderPalette.sphere(fish, &"soot", 0.022, 0.04, Vector3(0.14, 0.03, 0.085), Vector3.ZERO, 5, 2)
		PlaceholderPalette.sphere(fish, &"soot", 0.022, 0.04, Vector3(0.14, 0.03, -0.085), Vector3.ZERO, 5, 2)
	# Splash crowns and spray droplets around the leaping fish.
	for splash: Vector4 in [Vector4(-0.26, 0.12, 0.10, 0.20), Vector4(0.20, 0.14, -0.14, 0.22), Vector4(0.02, 0.10, 0.30, 0.16)]:
		PlaceholderPalette.prism(root, &"water_foam", Vector3(splash.w, 0.26, 0.05), Vector3(splash.x, splash.y + 0.10, splash.z), Vector3(0.0, 0.0, 24.0))
		PlaceholderPalette.prism(root, &"water_foam", Vector3(splash.w * 0.8, 0.22, 0.05), Vector3(splash.x + 0.07, splash.y + 0.06, splash.z - 0.05), Vector3(0.0, 0.0, -32.0))
	for drop: Vector3 in [Vector3(-0.40, 0.44, 0.14), Vector3(-0.10, 0.52, 0.06), Vector3(0.36, 0.60, -0.10), Vector3(0.08, 0.36, 0.38), Vector3(-0.18, 0.24, 0.42)]:
		PlaceholderPalette.sphere(root, &"water_foam", 0.04, 0.07, drop, Vector3.ZERO, 5, 2)
	# Lily pads, reed clump and a submerged rock at the fringe.
	for pad: Vector4 in [Vector4(-0.52, 0.08, 0.34, 0.16), Vector4(0.50, 0.08, 0.26, 0.14), Vector4(-0.30, 0.08, -0.50, 0.13)]:
		PlaceholderPalette.cylinder(root, &"leaf_green", pad.w, pad.w, 0.03, Vector3(pad.x, pad.y, pad.z), Vector3.ZERO, 9)
		PlaceholderPalette.sphere(root, &"cloth_white", 0.045, 0.08, Vector3(pad.x + pad.w * 0.3, pad.y + 0.06, pad.z), Vector3.ZERO, 5, 2)
	for reed_i: int in range(3):
		PlaceholderPalette.cylinder(root, &"forest_light" if reed_i % 2 == 0 else &"leaf_green", 0.02, 0.03, 0.62 + 0.10 * float(reed_i), Vector3(0.58 - 0.07 * float(reed_i), 0.36, -0.36 + 0.06 * float(reed_i)), Vector3(0.0, 0.0, -8.0 + 8.0 * float(reed_i)), 5)
		PlaceholderPalette.cylinder(root, &"bark", 0.045, 0.045, 0.14, Vector3(0.58 - 0.07 * float(reed_i), 0.68 + 0.05 * float(reed_i), -0.36 + 0.06 * float(reed_i)), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(root, &"stone", 0.16, 0.20, Vector3(-0.46, 0.08, -0.30), Vector3.ZERO, 7, 3)
	PlaceholderPalette.cylinder(root, &"team_blue", 0.075, 0.055, 0.10, Vector3(0.60, 0.12, 0.42), Vector3.ZERO, 8)
	PlaceholderPalette.sphere(root, &"team_blue_light", 0.05, 0.09, Vector3(0.60, 0.20, 0.42), Vector3.ZERO, 6, 3)
	return root
