class_name RosterCharacterCavalryModels
extends RefCounted
## Roster-expansion mounted models: Horse Archer, Knight and Paladin.
## Primitive-only Node3D / MeshInstance3D trees with cached PlaceholderPalette
## materials, feet resting on y = 0 and front facing +Z.

const CharacterBase = preload("res://scripts/presentation/content/character_model_base.gd")
const CharacterGear = preload("res://scripts/presentation/content/character_model_equipment.gd")


static func build_horse_archer() -> Node3D:
	var root := CharacterBase.new_root("HorseArcherUnitModel")
	# Light grey steppe horse (faces +Z): lean barrel, arched neck, small head.
	PlaceholderPalette.box(root, &"horse_grey", Vector3(0.54, 0.56, 1.36), Vector3(0.0, 1.08, 0.0))
	PlaceholderPalette.box(root, &"horse_grey", Vector3(0.32, 0.68, 0.38), Vector3(0.0, 1.46, 0.56), Vector3(26.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"horse_grey", Vector3(0.25, 0.27, 0.52), Vector3(0.0, 1.80, 0.86), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"horse_dark", Vector3(0.19, 0.18, 0.24), Vector3(0.0, 1.70, 1.10), Vector3(18.0, 0.0, 0.0))
	for side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.prism(root, &"horse_grey", Vector3(0.07, 0.15, 0.06), Vector3(side * 0.08, 1.99, 0.76), Vector3(-10.0, 0.0, side * -8.0))
		PlaceholderPalette.sphere(root, &"hair_dark", 0.045, 0.07, Vector3(side * 0.125, 1.87, 0.97))
		PlaceholderPalette.sphere(root, &"hair_dark", 0.04, 0.06, Vector3(side * 0.09, 1.74, 1.20))
		for end_z: float in [-0.48, 0.48]:
			var leg_pivot: Node3D = CharacterBase.quad_pivot(root, side * 0.18, end_z, 0.80)
			CharacterBase.box_on_pivot(leg_pivot, &"horse_grey", Vector3(0.14, 0.80, 0.16), Vector3(side * 0.18, 0.40, end_z))
			CharacterBase.box_on_pivot(leg_pivot, &"horse_dark", Vector3(0.155, 0.34, 0.175), Vector3(side * 0.18, 0.22, end_z))
			CharacterBase.box_on_pivot(leg_pivot, &"steel_dark", Vector3(0.18, 0.11, 0.20), Vector3(side * 0.18, 0.055, end_z + 0.02))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.09, 0.60, 0.18), Vector3(0.0, 1.60, 0.46), Vector3(26.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.11, 0.52, 0.13), Vector3(0.0, 0.96, -0.76), Vector3(-18.0, 0.0, 0.0))
	# Blue horse blanket with gold borders, saddle and side saddle bags.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.64, 0.08, 0.66), Vector3(0.0, 1.40, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.70, 0.05, 0.72), Vector3(0.0, 1.355, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.66, 0.38, 0.07), Vector3(0.0, 1.20, 0.68))
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.62, 0.34, 0.06), Vector3(0.0, 1.20, 0.665))
	for side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.box(root, &"leather", Vector3(0.18, 0.34, 0.36), Vector3(side * 0.36, 1.16, -0.20))
		PlaceholderPalette.box(root, &"gold", Vector3(0.20, 0.06, 0.38), Vector3(side * 0.36, 1.34, -0.20))
		PlaceholderPalette.sphere(root, &"gold_bright", 0.04, 0.07, Vector3(side * 0.44, 1.14, -0.12))
	# Steppe rider in an olive coat with blue sash, fur-trimmed cap and soft boots.
	for side: float in CharacterBase.MIRROR_SIDES:
		var rider_pivot: Node3D = CharacterBase.rider_pivot(root, side * 0.36, 1.47)
		CharacterBase.box_on_pivot(rider_pivot, &"cloth_olive", Vector3(0.14, 0.50, 0.21), Vector3(side * 0.36, 1.22, 0.0))
		CharacterBase.box_on_pivot(rider_pivot, &"leather_dark", Vector3(0.16, 0.15, 0.25), Vector3(side * 0.37, 0.92, 0.05))
	PlaceholderPalette.box(root, &"cloth_olive", Vector3(0.52, 0.52, 0.32), Vector3(0.0, 1.82, -0.02))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.54, 0.10, 0.34), Vector3(0.0, 1.62, -0.02))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.56, 0.07, 0.36), Vector3(0.0, 1.56, -0.02))
	CharacterBase.add_arm(root, "ArmLeft", -1.0, Vector3(-72.0, 0.0, -10.0), &"cloth_olive", &"leather_light", 0.52, 0.14, 0.36, 2.04)
	CharacterBase.add_arm(root, "ArmRight", 1.0, Vector3(-62.0, 0.0, 30.0), &"cloth_olive", &"leather_light", 0.52, 0.14, 0.36, 2.04)
	CharacterBase.add_head(root, 2.26)
	# Fur-trimmed pointed cap: fur band, fur ear flaps, blue crown and gold tip.
	PlaceholderPalette.cylinder(root, &"fur", 0.235, 0.245, 0.13, Vector3(0.0, 2.43, -0.01), Vector3.ZERO, 8)
	PlaceholderPalette.box(root, &"fur", Vector3(0.09, 0.26, 0.30), Vector3(-0.225, 2.32, -0.04))
	PlaceholderPalette.box(root, &"fur", Vector3(0.09, 0.26, 0.30), Vector3(0.225, 2.32, -0.04))
	PlaceholderPalette.prism(root, &"team_blue", Vector3(0.34, 0.34, 0.34), Vector3(0.0, 2.64, -0.08), Vector3(-8.0, 0.0, 0.0))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.055, 0.10, Vector3(0.0, 2.82, -0.10))
	# Recurve bow in the raised left hand, nocked arrow in the right.
	CharacterGear.add_bow(root, Vector3(-0.70, 2.26, 0.26), Vector3(0.0, 26.0, -6.0), 0.86)
	var arrow := PlaceholderPalette.group(root, "Arrow", Vector3(0.40, 2.06, 0.30), Vector3(0.0, 0.0, 0.0))
	PlaceholderPalette.cylinder(arrow, &"wood_light", 0.022, 0.022, 0.86, Vector3(0.0, 0.0, 0.30), Vector3(90.0, 0.0, 0.0), 5)
	PlaceholderPalette.prism(arrow, &"steel_light", Vector3(0.08, 0.18, 0.035), Vector3(0.0, 0.0, 0.82), Vector3(90.0, 0.0, 0.0))
	PlaceholderPalette.box(arrow, &"team_blue", Vector3(0.07, 0.07, 0.14), Vector3(0.0, 0.0, -0.10))
	CharacterGear.add_quiver(root, Vector3(0.28, 1.98, -0.26), Vector3(0.0, 0.0, -22.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.05, 0.05, 0.62), Vector3(-0.30, 2.10, 0.42), Vector3(14.0, 0.0, 0.0))
	return root


static func build_knight() -> Node3D:
	var root := CharacterBase.new_root("KnightUnitModel")
	# Armored warhorse (faces +Z): broad dark bay barrel, arched neck, chanfron plate.
	PlaceholderPalette.box(root, &"horse_dark", Vector3(0.70, 0.72, 1.62), Vector3(0.0, 1.28, 0.0))
	PlaceholderPalette.box(root, &"horse_dark", Vector3(0.40, 0.82, 0.46), Vector3(0.0, 1.70, 0.64), Vector3(25.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"horse_dark", Vector3(0.30, 0.32, 0.58), Vector3(0.0, 2.12, 0.96), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"horse_bay", Vector3(0.24, 0.22, 0.28), Vector3(0.0, 2.00, 1.21), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"steel", Vector3(0.33, 0.15, 0.50), Vector3(0.0, 2.25, 0.98), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.085, 0.15, 0.46), Vector3(0.0, 2.30, 0.99), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.prism(root, &"steel_light", Vector3(0.09, 0.24, 0.09), Vector3(0.0, 2.32, 1.30), Vector3(96.0, 0.0, 0.0))
	for side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.prism(root, &"horse_dark", Vector3(0.08, 0.16, 0.07), Vector3(side * 0.10, 2.34, 0.86), Vector3(-10.0, 0.0, side * -8.0))
		PlaceholderPalette.sphere(root, &"hair_dark", 0.045, 0.07, Vector3(side * 0.15, 2.18, 1.06))
		for end_z: float in [-0.56, 0.56]:
			var leg_pivot: Node3D = CharacterBase.quad_pivot(root, side * 0.22, end_z, 0.90)
			CharacterBase.box_on_pivot(leg_pivot, &"horse_dark", Vector3(0.19, 0.90, 0.21), Vector3(side * 0.22, 0.45, end_z))
			CharacterBase.box_on_pivot(leg_pivot, &"steel_dark", Vector3(0.205, 0.38, 0.225), Vector3(side * 0.22, 0.26, end_z))
			CharacterBase.box_on_pivot(leg_pivot, &"steel", Vector3(0.23, 0.12, 0.25), Vector3(side * 0.22, 0.06, end_z + 0.02))
		# Blue caparison panels with gold trim and light-blue lozenge.
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.075, 0.62, 1.06), Vector3(side * 0.385, 1.22, -0.04))
		PlaceholderPalette.box(root, &"gold", Vector3(0.085, 0.075, 1.10), Vector3(side * 0.385, 1.55, -0.04))
		PlaceholderPalette.box(root, &"gold", Vector3(0.085, 0.075, 1.10), Vector3(side * 0.385, 0.89, -0.04))
		PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.085, 0.30, 0.30), Vector3(side * 0.39, 1.22, -0.20), Vector3(45.0, 0.0, 0.0))
		PlaceholderPalette.sphere(root, &"gold_bright", 0.045, 0.08, Vector3(side * 0.42, 1.22, 0.14))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.12, 0.72, 0.24), Vector3(0.0, 1.88, 0.54), Vector3(25.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.14, 0.64, 0.16), Vector3(0.0, 1.12, -0.90), Vector3(-18.0, 0.0, 0.0))
	# Blue chest barding with gold border and heraldic lozenge.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.72, 0.48, 0.09), Vector3(0.0, 1.22, 0.84))
	PlaceholderPalette.box(root, &"gold", Vector3(0.76, 0.07, 0.10), Vector3(0.0, 1.45, 0.86))
	PlaceholderPalette.box(root, &"gold", Vector3(0.76, 0.07, 0.10), Vector3(0.0, 0.99, 0.86))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.24, 0.24, 0.07), Vector3(0.0, 1.22, 0.89), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.11, 0.11, 0.075), Vector3(0.0, 1.22, 0.90), Vector3(0.0, 0.0, 45.0))
	# Saddle blanket, armored rider legs and fauld plates.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.76, 0.08, 0.72), Vector3(0.0, 1.68, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.82, 0.055, 0.78), Vector3(0.0, 1.635, -0.02))
	for side: float in CharacterBase.MIRROR_SIDES:
		var rider_pivot: Node3D = CharacterBase.rider_pivot(root, side * 0.44, 1.66)
		CharacterBase.box_on_pivot(rider_pivot, &"steel_dark", Vector3(0.17, 0.56, 0.24), Vector3(side * 0.44, 1.38, 0.0))
		CharacterBase.box_on_pivot(rider_pivot, &"steel", Vector3(0.19, 0.22, 0.26), Vector3(side * 0.45, 1.62, 0.0))
		CharacterBase.box_on_pivot(rider_pivot, &"iron_dark", Vector3(0.18, 0.16, 0.27), Vector3(side * 0.45, 1.06, 0.05))
	# Full-plate torso with tabard, gorget and gold trim.
	PlaceholderPalette.box(root, &"steel", Vector3(0.66, 0.64, 0.40), Vector3(0.0, 2.02, -0.02))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.36, 0.74, 0.06), Vector3(0.0, 1.96, 0.19))
	PlaceholderPalette.box(root, &"gold", Vector3(0.38, 0.08, 0.07), Vector3(0.0, 1.62, 0.19))
	PlaceholderPalette.box(root, &"gold", Vector3(0.16, 0.16, 0.07), Vector3(0.0, 2.06, 0.195), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.62, 0.17, 0.46), Vector3(0.0, 1.78, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.64, 0.06, 0.48), Vector3(0.0, 1.69, -0.02))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.36, 0.14, 0.34), Vector3(0.0, 2.36, 0.0))
	# Layered pauldrons with gold rims.
	for side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.sphere(root, &"steel_light", 0.22, 0.38, Vector3(side * 0.50, 2.22, -0.02), Vector3.ZERO, 8, 3)
		PlaceholderPalette.box(root, &"gold", Vector3(0.34, 0.07, 0.38), Vector3(side * 0.50, 2.08, -0.02))
		PlaceholderPalette.sphere(root, &"gold_bright", 0.05, 0.08, Vector3(side * 0.60, 2.30, 0.08))
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.68, 1.06, 0.09), Vector3(0.0, 1.94, -0.27), Vector3(11.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.70, 0.08, 0.10), Vector3(0.0, 1.44, -0.37), Vector3(11.0, 0.0, 0.0))
	CharacterBase.add_arm(root, "ArmLeft", -1.0, Vector3(-46.0, 0.0, -16.0), &"steel", &"steel_dark", 0.58, 0.18, 0.46, 2.18)
	CharacterBase.add_arm(root, "ArmRight", 1.0, Vector3(-42.0, 0.0, 20.0), &"steel", &"steel_dark", 0.58, 0.18, 0.46, 2.18)
	# Great helm with visor slit, gold cross ridge, brow band and tall blue plume.
	CharacterBase.add_head(root, 2.56)
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.44, 0.36, 0.44), Vector3(0.0, 2.74, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.46, 0.07, 0.46), Vector3(0.0, 2.60, -0.02))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.34, 0.07, 0.05), Vector3(0.0, 2.76, 0.205))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.07, 0.10, 0.055), Vector3(0.0, 2.76, 0.21))
	PlaceholderPalette.box(root, &"gold", Vector3(0.07, 0.34, 0.06), Vector3(0.0, 2.74, 0.215))
	for vent_x: float in [-0.10, 0.0, 0.10]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.04, 0.10, 0.04), Vector3(vent_x, 2.68, 0.235))
	PlaceholderPalette.sphere(root, &"gold", 0.07, 0.12, Vector3(0.0, 2.94, -0.02))
	PlaceholderPalette.prism(root, &"team_blue_light", Vector3(0.11, 0.44, 0.40), Vector3(0.0, 3.10, -0.04))
	PlaceholderPalette.prism(root, &"team_blue_dark", Vector3(0.12, 0.34, 0.26), Vector3(0.0, 3.00, -0.26), Vector3(-24.0, 0.0, 0.0))
	PlaceholderPalette.prism(root, &"team_blue", Vector3(0.08, 0.26, 0.22), Vector3(0.0, 2.96, 0.18), Vector3(20.0, 0.0, 0.0))
	# Couched lance with vamplate, leaf blade and blue pennant.
	var lance := PlaceholderPalette.group(root, "Lance", Vector3(0.70, 1.98, 0.36), Vector3(58.0, 0.0, -4.0))
	PlaceholderPalette.cylinder(lance, &"wood_light", 0.04, 0.05, 3.3, Vector3(0.0, 0.75, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.cylinder(lance, &"steel_dark", 0.14, 0.14, 0.10, Vector3(0.0, 1.10, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(lance, &"leather_dark", 0.062, 0.062, 0.36, Vector3(0.0, 0.0, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.cylinder(lance, &"gold", 0.08, 0.055, 0.16, Vector3(0.0, 2.32, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.prism(lance, &"steel_light", Vector3(0.19, 0.46, 0.085), Vector3(0.0, 2.58, 0.0))
	PlaceholderPalette.box(lance, &"team_blue", Vector3(0.40, 0.20, 0.035), Vector3(0.24, 2.12, 0.0))
	PlaceholderPalette.box(lance, &"gold", Vector3(0.43, 0.055, 0.045), Vector3(0.24, 2.24, 0.0))
	PlaceholderPalette.box(lance, &"team_blue_light", Vector3(0.22, 0.10, 0.04), Vector3(0.29, 2.15, 0.0))
	PlaceholderPalette.prism(lance, &"team_blue_dark", Vector3(0.40, 0.15, 0.035), Vector3(0.24, 1.95, 0.0), Vector3(0.0, 0.0, 180.0))
	# Heater shield: blue field, gold rim and cross, light-blue lozenge, boss.
	var shield := PlaceholderPalette.group(root, "Shield", Vector3(-0.68, 2.04, 0.30), Vector3(0.0, -18.0, -6.0))
	PlaceholderPalette.box(shield, &"team_blue", Vector3(0.56, 0.60, 0.09), Vector3(0.0, 0.10, 0.0))
	PlaceholderPalette.prism(shield, &"team_blue", Vector3(0.56, 0.32, 0.09), Vector3(0.0, -0.36, 0.0), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.62, 0.085, 0.11), Vector3(0.0, 0.42, 0.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.085, 0.56, 0.105), Vector3(-0.28, 0.10, 0.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.085, 0.56, 0.105), Vector3(0.28, 0.10, 0.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.085, 0.54, 0.10), Vector3(0.0, 0.10, 0.005))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.50, 0.085, 0.10), Vector3(0.0, 0.20, 0.005))
	PlaceholderPalette.box(shield, &"team_blue_light", Vector3(0.30, 0.30, 0.095), Vector3(0.0, 0.18, 0.045), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.cylinder(shield, &"gold_bright", 0.10, 0.10, 0.07, Vector3(0.0, 0.18, 0.08), Vector3(90.0, 0.0, 0.0), 6)
	PlaceholderPalette.box(shield, &"team_blue_light", Vector3(0.07, 0.07, 0.095), Vector3(0.0, 0.18, 0.095))
	return root


static func build_paladin() -> Node3D:
	var root := CharacterBase.new_root("PaladinUnitModel")
	# Ornate white warhorse (faces +Z): broad barrel, arched neck, gilded chanfron.
	PlaceholderPalette.box(root, &"horse_white", Vector3(0.74, 0.76, 1.68), Vector3(0.0, 1.32, 0.0))
	PlaceholderPalette.box(root, &"horse_white", Vector3(0.42, 0.86, 0.48), Vector3(0.0, 1.78, 0.66), Vector3(25.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"horse_white", Vector3(0.32, 0.34, 0.60), Vector3(0.0, 2.22, 1.00), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"horse_grey", Vector3(0.25, 0.23, 0.28), Vector3(0.0, 2.10, 1.26), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.35, 0.16, 0.52), Vector3(0.0, 2.36, 1.02), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.09, 0.17, 0.50), Vector3(0.0, 2.42, 1.03), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.prism(root, &"gold_bright", Vector3(0.09, 0.30, 0.09), Vector3(0.0, 2.46, 1.36), Vector3(96.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.12, 0.74, 0.24), Vector3(0.0, 1.96, 0.56), Vector3(25.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.14, 0.66, 0.16), Vector3(0.0, 1.16, -0.94), Vector3(-18.0, 0.0, 0.0))
	for side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.prism(root, &"horse_white", Vector3(0.08, 0.16, 0.07), Vector3(side * 0.10, 2.44, 0.90), Vector3(-10.0, 0.0, side * -8.0))
		PlaceholderPalette.sphere(root, &"hair_dark", 0.05, 0.08, Vector3(side * 0.16, 2.28, 1.10))
		for end_z: float in [-0.58, 0.58]:
			var leg_pivot: Node3D = CharacterBase.quad_pivot(root, side * 0.24, end_z, 0.94)
			CharacterBase.box_on_pivot(leg_pivot, &"horse_white", Vector3(0.20, 0.94, 0.22), Vector3(side * 0.24, 0.47, end_z))
			CharacterBase.box_on_pivot(leg_pivot, &"horse_grey", Vector3(0.21, 0.42, 0.23), Vector3(side * 0.24, 0.25, end_z))
			CharacterBase.box_on_pivot(leg_pivot, &"steel_dark", Vector3(0.24, 0.12, 0.26), Vector3(side * 0.24, 0.06, end_z + 0.02))
		# Blue caparison with gold trim, cross stripe, lozenges and studs.
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.08, 0.70, 1.12), Vector3(side * 0.40, 1.26, -0.04))
		PlaceholderPalette.box(root, &"gold", Vector3(0.09, 0.075, 1.16), Vector3(side * 0.40, 1.60, -0.04))
		PlaceholderPalette.box(root, &"gold", Vector3(0.09, 0.075, 1.16), Vector3(side * 0.40, 0.92, -0.04))
		PlaceholderPalette.box(root, &"gold", Vector3(0.09, 0.62, 0.10), Vector3(side * 0.40, 1.26, -0.04))
		PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.09, 0.28, 0.28), Vector3(side * 0.405, 1.32, -0.30), Vector3(45.0, 0.0, 0.0))
		PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.09, 0.24, 0.24), Vector3(side * 0.405, 1.32, 0.24), Vector3(45.0, 0.0, 0.0))
		PlaceholderPalette.sphere(root, &"gold_bright", 0.05, 0.09, Vector3(side * 0.45, 1.26, -0.04))
	# Blue chest barding with gold borders and a radiant sun emblem.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.80, 0.54, 0.09), Vector3(0.0, 1.26, 0.90))
	PlaceholderPalette.box(root, &"gold", Vector3(0.84, 0.075, 0.10), Vector3(0.0, 1.52, 0.92))
	PlaceholderPalette.box(root, &"gold", Vector3(0.84, 0.075, 0.10), Vector3(0.0, 1.00, 0.92))
	PlaceholderPalette.cylinder(root, &"gold_bright", 0.16, 0.16, 0.07, Vector3(0.0, 1.27, 0.965), Vector3(90.0, 0.0, 0.0), 9)
	PlaceholderPalette.sphere(root, &"gold", 0.075, 0.13, Vector3(0.0, 1.27, 1.01))
	for ray_i: int in range(4):
		var ray_angle: float = 45.0 * float(ray_i)
		PlaceholderPalette.box(root, &"gold", Vector3(0.30, 0.055, 0.075), Vector3(0.0, 1.27, 1.015), Vector3(0.0, 0.0, ray_angle))
	# Saddle blanket with gold border and barding saddle plates.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.82, 0.08, 0.78), Vector3(0.0, 1.74, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.88, 0.055, 0.84), Vector3(0.0, 1.695, -0.02))
	for side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.box(root, &"gold", Vector3(0.14, 0.52, 0.66), Vector3(side * 0.47, 1.44, -0.02), Vector3(0.0, 0.0, side * -8.0))
	# Rider: gilded plate legs, tabard, fauld, gorget and layered pauldrons.
	for side: float in CharacterBase.MIRROR_SIDES:
		var rider_pivot: Node3D = CharacterBase.rider_pivot(root, side * 0.47, 1.72)
		CharacterBase.box_on_pivot(rider_pivot, &"steel_dark", Vector3(0.18, 0.60, 0.26), Vector3(side * 0.47, 1.42, 0.0))
		CharacterBase.box_on_pivot(rider_pivot, &"steel", Vector3(0.20, 0.24, 0.28), Vector3(side * 0.48, 1.68, 0.0))
		CharacterBase.box_on_pivot(rider_pivot, &"gold", Vector3(0.21, 0.07, 0.29), Vector3(side * 0.48, 1.56, 0.0))
		CharacterBase.box_on_pivot(rider_pivot, &"iron_dark", Vector3(0.19, 0.16, 0.28), Vector3(side * 0.48, 1.08, 0.05))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.68, 0.66, 0.42), Vector3(0.0, 2.06, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.40, 0.10, 0.44), Vector3(0.0, 2.30, -0.02))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.38, 0.78, 0.06), Vector3(0.0, 1.98, 0.195))
	PlaceholderPalette.box(root, &"gold", Vector3(0.40, 0.08, 0.07), Vector3(0.0, 1.62, 0.195))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.16, 0.16, 0.075), Vector3(0.0, 2.08, 0.20), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.64, 0.17, 0.48), Vector3(0.0, 1.82, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.66, 0.065, 0.50), Vector3(0.0, 1.72, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.38, 0.14, 0.36), Vector3(0.0, 2.40, 0.0))
	for side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.sphere(root, &"steel_light", 0.23, 0.40, Vector3(side * 0.52, 2.26, -0.02), Vector3.ZERO, 8, 3)
		PlaceholderPalette.box(root, &"gold", Vector3(0.36, 0.075, 0.40), Vector3(side * 0.52, 2.11, -0.02))
		PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.07, 0.07, 0.22), Vector3(side * 0.64, 2.34, 0.02))
		PlaceholderPalette.sphere(root, &"gold_bright", 0.055, 0.09, Vector3(side * 0.62, 2.36, 0.10))
	# Long royal cape with gold hem, inner blue panel and star clasp.
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.88, 1.28, 0.09), Vector3(0.0, 2.00, -0.29), Vector3(11.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.48, 1.20, 0.05), Vector3(0.0, 2.00, -0.34), Vector3(11.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.90, 0.09, 0.10), Vector3(0.0, 1.41, -0.39), Vector3(11.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.14, 0.44, 0.04), Vector3(0.0, 1.95, -0.38), Vector3(11.0, 0.0, 0.0))
	# Arms and raised blessed blade (glowing gold edge, blue rune core).
	CharacterBase.add_arm(root, "ArmLeft", -1.0, Vector3(-46.0, 0.0, -16.0), &"steel_light", &"steel_dark", 0.58, 0.18, 0.48, 2.30)
	CharacterBase.add_arm(root, "ArmRight", 1.0, Vector3(-42.0, 0.0, 22.0), &"steel_light", &"steel_dark", 0.58, 0.18, 0.48, 2.30)
	var blade := PlaceholderPalette.group(root, "BlessedBlade", Vector3(0.72, 1.00, 0.42), Vector3(4.0, 0.0, -4.0))
	PlaceholderPalette.box(blade, &"leather_dark", Vector3(0.08, 0.26, 0.08), Vector3.ZERO)
	PlaceholderPalette.sphere(blade, &"gold_bright", 0.075, 0.14, Vector3(0.0, -0.17, 0.0))
	PlaceholderPalette.box(blade, &"gold", Vector3(0.36, 0.08, 0.10), Vector3.ZERO + Vector3(0.0, 0.15, 0.0))
	PlaceholderPalette.box(blade, &"gold_bright", Vector3(0.11, 0.12, 0.11), Vector3(-0.20, 0.15, 0.0))
	PlaceholderPalette.box(blade, &"gold_bright", Vector3(0.11, 0.12, 0.11), Vector3(0.20, 0.15, 0.0))
	PlaceholderPalette.box(blade, &"holy_glow", Vector3(0.17, 1.04, 0.05), Vector3(0.0, 0.70, 0.0))
	PlaceholderPalette.box(blade, &"rune_glow", Vector3(0.055, 0.92, 0.058), Vector3(0.0, 0.68, 0.0))
	PlaceholderPalette.prism(blade, &"holy_glow", Vector3(0.17, 0.32, 0.05), Vector3(0.0, 1.38, 0.0))
	PlaceholderPalette.sphere(blade, &"holy_glow", 0.06, 0.11, Vector3(0.0, 0.30, 0.05))
	# Great helm with gold cross, visor slits, gold halo and swept feather wings.
	CharacterBase.add_head(root, 2.68)
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.46, 0.38, 0.46), Vector3(0.0, 2.86, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.48, 0.07, 0.48), Vector3(0.0, 2.70, -0.02))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.34, 0.07, 0.05), Vector3(0.0, 2.88, 0.215))
	PlaceholderPalette.box(root, &"gold", Vector3(0.075, 0.30, 0.06), Vector3(0.0, 2.88, 0.22))
	PlaceholderPalette.box(root, &"gold", Vector3(0.28, 0.07, 0.06), Vector3(0.0, 2.94, 0.22))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.065, 0.12, Vector3(0.0, 3.06, 0.0))
	PlaceholderPalette.prism(root, &"team_blue_light", Vector3(0.09, 0.26, 0.30), Vector3(0.0, 3.12, -0.08))
	PlaceholderPalette.torus(root, &"holy_glow", 0.22, 0.28, Vector3(0.0, 3.16, -0.22), Vector3(90.0, 0.0, 0.0), 14, 4)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.045, 0.08, Vector3(0.0, 3.46, -0.22))
	for wing_side: float in CharacterBase.MIRROR_SIDES:
		PlaceholderPalette.prism(root, &"gold_bright", Vector3(0.10, 0.40, 0.24), Vector3(wing_side * 0.30, 3.02, -0.10), Vector3(-14.0, 0.0, wing_side * 34.0))
		PlaceholderPalette.prism(root, &"steel_light", Vector3(0.08, 0.30, 0.18), Vector3(wing_side * 0.24, 2.94, -0.04), Vector3(-10.0, 0.0, wing_side * 24.0))
	# Heater shield: blue field, gold sunburst and rim, white lozenge.
	var shield := PlaceholderPalette.group(root, "Shield", Vector3(-0.70, 2.10, 0.32), Vector3(0.0, -18.0, -6.0))
	PlaceholderPalette.box(shield, &"team_blue", Vector3(0.58, 0.62, 0.09), Vector3(0.0, 0.10, 0.0))
	PlaceholderPalette.prism(shield, &"team_blue", Vector3(0.58, 0.32, 0.09), Vector3(0.0, -0.37, 0.0), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.64, 0.085, 0.11), Vector3(0.0, 0.43, 0.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.085, 0.58, 0.105), Vector3(-0.29, 0.10, 0.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.085, 0.58, 0.105), Vector3(0.29, 0.10, 0.0))
	PlaceholderPalette.cylinder(shield, &"gold_bright", 0.15, 0.15, 0.08, Vector3(0.0, 0.18, 0.06), Vector3(90.0, 0.0, 0.0), 9)
	PlaceholderPalette.box(shield, &"gold", Vector3(0.44, 0.075, 0.10), Vector3(0.0, 0.18, 0.055), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.44, 0.075, 0.10), Vector3(0.0, 0.18, 0.055), Vector3(0.0, 0.0, -45.0))
	PlaceholderPalette.sphere(shield, &"rune_glow", 0.075, 0.14, Vector3(0.0, 0.18, 0.11), Vector3.ZERO, 6, 3)
	return root
