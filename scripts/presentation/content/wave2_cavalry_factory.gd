class_name Wave2CavalryFactory
extends RefCounted
## Wave-2 mounted units: Outrider, Templar, Cataphract and Dragoon.
## Primitives only, hooves on y = 0, front +Z, team-blue palette accents.


static func build(key: StringName) -> Node3D:
	match key:
		&"unit.outrider":
			return _build_outrider()
		&"unit.templar":
			return _build_templar()
		&"unit.cataphract":
			return _build_cataphract()
		&"unit.dragoon":
			return _build_dragoon()
		_:
			push_warning("Wave2CavalryFactory: unknown key '%s'." % String(key))
			return null


static func _build_outrider() -> Node3D:
	var root := CharacterModelFactory._new_root("OutriderUnitModel")
	Wave2CharacterFactory._add_light_horse(root, &"horse_bay", &"hair_dark")
	# Blue saddle blanket with pale stripe, leather saddle, bedroll and saddlebags.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.72, 0.075, 0.86), Vector3(0.0, 1.47, -0.02))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.74, 0.05, 0.22), Vector3(0.0, 1.50, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.74, 0.055, 0.07), Vector3(0.0, 1.46, 0.40))
	PlaceholderPalette.box(root, &"gold", Vector3(0.74, 0.055, 0.07), Vector3(0.0, 1.46, -0.44))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.055, 0.34, 0.64), Vector3(side * 0.33, 1.30, -0.02))
		PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.06, 0.11, 0.50), Vector3(side * 0.335, 1.30, -0.02))
		PlaceholderPalette.box(root, &"gold", Vector3(0.06, 0.055, 0.66), Vector3(side * 0.335, 1.12, -0.02))
		PlaceholderPalette.box(root, &"leather", Vector3(0.18, 0.30, 0.34), Vector3(side * 0.37, 1.12, -0.40))
		PlaceholderPalette.box(root, &"leather_light", Vector3(0.20, 0.10, 0.36), Vector3(side * 0.37, 1.27, -0.40))
		PlaceholderPalette.box(root, &"gold", Vector3(0.055, 0.09, 0.09), Vector3(side * 0.455, 1.16, -0.30))
	PlaceholderPalette.box(root, &"leather", Vector3(0.42, 0.12, 0.46), Vector3(0.0, 1.53, -0.02))
	PlaceholderPalette.cylinder(root, &"cloth_cream", 0.105, 0.105, 0.62, Vector3(0.0, 1.66, -0.32), Vector3(0.0, 0.0, 90.0), 8)
	for strap_x: float in [-0.20, 0.20]:
		PlaceholderPalette.box(root, &"leather_dark", Vector3(0.05, 0.23, 0.24), Vector3(strap_x, 1.61, -0.32))
	# Spare javelins in a saddle scabbard on the right flank.
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.12, 0.14, 0.54), Vector3(0.38, 1.46, -0.14), Vector3(-16.0, 0.0, 0.0))
	for shaft_i: int in range(3):
		PlaceholderPalette.cylinder(root, &"wood_light", 0.018, 0.022, 0.86, Vector3(0.34 + 0.045 * float(shaft_i), 1.58, -0.22), Vector3(-56.0, 0.0, 0.0), 5)
		PlaceholderPalette.prism(root, &"steel_light", Vector3(0.07, 0.14, 0.04), Vector3(0.33 + 0.05 * float(shaft_i), 1.78, 0.14), Vector3(-56.0, 0.0, 0.0))
		PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.055, 0.07, 0.03), Vector3(0.35 + 0.05 * float(shaft_i), 1.56, -0.38), Vector3(-56.0, 0.0, 0.0))
	# Light rider: olive riding coat, leather cuirass, blue sash and short cloak.
	Wave2CharacterFactory._add_rider_legs(root, &"cloth_olive", &"leather_dark", 0.39, 1.30, 0.52)
	PlaceholderPalette.box(root, &"cloth_olive", Vector3(0.52, 0.58, 0.34), Vector3(0.0, 1.84, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.48, 0.34, 0.06), Vector3(0.0, 1.88, 0.18))
	PlaceholderPalette.box(root, &"leather_light", Vector3(0.07, 0.54, 0.045), Vector3(0.0, 1.86, 0.17), Vector3(0.0, 0.0, 34.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.56, 0.11, 0.38), Vector3(0.0, 1.58, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.57, 0.085, 0.39), Vector3(0.0, 1.65, 0.0))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.06, 0.1, Vector3(0.0, 1.58, 0.20), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.58, 0.76, 0.07), Vector3(0.0, 1.50, -0.237), Vector3(16.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.16, 0.62, 0.04), Vector3(0.16, 1.50, -0.30), Vector3(16.0, 0.0, -6.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.30, 0.14, 0.42), Vector3(0.0, 2.12, -0.02))
	# Arms: left grips the reins, right raises a long javelin; blue armband.
	var arm_left := CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-44.0, 0.0, -18.0), &"cloth_olive", &"leather_dark", 0.56, 0.16, 0.38, 1.98)
	PlaceholderPalette.box(arm_left, &"team_blue", Vector3(0.18, 0.08, 0.19), Vector3(0.0, -0.24, 0.0))
	CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-56.0, 0.0, 14.0), &"cloth_olive", &"leather_dark", 0.56, 0.16, 0.38, 1.98)
	# Fur-trimmed cap with blue feather, side hair and alert face.
	CharacterModelFactory._add_head(root, 2.34)
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.38, 0.24, 0.30), Vector3(0.0, 2.32, -0.10))
	PlaceholderPalette.box(root, &"cloth_olive", Vector3(0.38, 0.23, 0.38), Vector3(0.0, 2.52, -0.02))
	PlaceholderPalette.box(root, &"fur_dark", Vector3(0.44, 0.12, 0.44), Vector3(0.0, 2.41, 0.0))
	PlaceholderPalette.box(root, &"fur", Vector3(0.20, 0.12, 0.20), Vector3(0.0, 2.64, -0.06))
	PlaceholderPalette.sphere(root, &"gold", 0.05, 0.08, Vector3(0.0, 2.44, 0.23), Vector3.ZERO, 5, 2)
	PlaceholderPalette.prism(root, &"team_blue_light", Vector3(0.08, 0.34, 0.04), Vector3(0.17, 2.60, -0.10), Vector3(0.0, 0.0, -36.0))
	PlaceholderPalette.prism(root, &"team_blue", Vector3(0.07, 0.24, 0.04), Vector3(0.22, 2.54, -0.14), Vector3(0.0, 0.0, -52.0))
	# Round blue shield with gold rim and cross slung on the left arm.
	Wave2CharacterFactory._add_round_shield(root, "RoundShield", Vector3(-0.62, 1.82, 0.24), Vector3(0.0, -28.0, -8.0), 0.32, &"team_blue", &"gold", &"gold_bright", &"team_blue_light")
	# Long javelin: leaf blade, gold binding and a blue streamer.
	var javelin := PlaceholderPalette.group(root, "Javelin", Vector3(0.62, 1.50, 0.34), Vector3(6.0, 0.0, -8.0))
	PlaceholderPalette.cylinder(javelin, &"wood_light", 0.022, 0.032, 1.88, Vector3(0.0, 0.30, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.cylinder(javelin, &"iron_dark", 0.03, 0.036, 0.12, Vector3(0.0, -0.62, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.cylinder(javelin, &"gold", 0.045, 0.032, 0.09, Vector3(0.0, 1.24, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.prism(javelin, &"steel_light", Vector3(0.11, 0.30, 0.05), Vector3(0.0, 1.43, 0.0))
	PlaceholderPalette.box(javelin, &"team_blue", Vector3(0.34, 0.15, 0.03), Vector3(0.21, 1.16, 0.0))
	PlaceholderPalette.box(javelin, &"team_blue_light", Vector3(0.14, 0.06, 0.035), Vector3(0.18, 1.19, 0.0))
	PlaceholderPalette.prism(javelin, &"team_blue_dark", Vector3(0.34, 0.12, 0.03), Vector3(0.21, 1.03, 0.0), Vector3(0.0, 0.0, 180.0))
	# Leather reins from the hands to the horse's bit.
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.03, 0.03, 0.92), Vector3(-0.28, 2.02, 0.62), Vector3(-22.0, 12.0, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.03, 0.03, 0.92), Vector3(0.26, 2.02, 0.62), Vector3(-22.0, -12.0, 0.0))
	return root


static func _build_templar() -> Node3D:
	var root := CharacterModelFactory._new_root("TemplarUnitModel")
	Wave2CharacterFactory._add_heavy_horse(root, &"horse_white", &"cloth_cream", &"iron_dark")
	# White caparison barding with gold trim and bold blue crosses on both flanks.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"cloth_white", Vector3(0.075, 0.68, 1.08), Vector3(side * 0.385, 1.24, -0.04))
		PlaceholderPalette.box(root, &"gold", Vector3(0.085, 0.075, 1.12), Vector3(side * 0.385, 1.57, -0.04))
		PlaceholderPalette.box(root, &"gold", Vector3(0.085, 0.075, 1.12), Vector3(side * 0.385, 0.91, -0.04))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.09, 0.46, 0.13), Vector3(side * 0.39, 1.24, -0.04))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.09, 0.13, 0.46), Vector3(side * 0.39, 1.24, -0.04))
		PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.095, 0.20, 0.20), Vector3(side * 0.392, 1.24, -0.04), Vector3(0.0, 0.0, 45.0))
		PlaceholderPalette.box(root, &"cloth_white", Vector3(0.06, 0.34, 0.16), Vector3(side * 0.60, 1.30, 0.18), Vector3(0.0, 0.0, side * -24.0))
		PlaceholderPalette.sphere(root, &"gold_bright", 0.045, 0.08, Vector3(side * 0.43, 1.24, 0.20))
	PlaceholderPalette.box(root, &"cloth_white", Vector3(0.74, 0.52, 0.09), Vector3(0.0, 1.24, 0.85))
	PlaceholderPalette.box(root, &"gold", Vector3(0.78, 0.075, 0.10), Vector3(0.0, 1.47, 0.87))
	PlaceholderPalette.box(root, &"gold", Vector3(0.78, 0.075, 0.10), Vector3(0.0, 1.01, 0.87))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.14, 0.40, 0.065), Vector3(0.0, 1.24, 0.90))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.40, 0.14, 0.065), Vector3(0.0, 1.24, 0.90))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.18, 0.18, 0.07), Vector3(0.0, 1.24, 0.91), Vector3(0.0, 0.0, 45.0))
	# Rump barding and a gold-fringed blue saddle blanket.
	PlaceholderPalette.box(root, &"cloth_white", Vector3(0.68, 0.46, 0.09), Vector3(0.0, 1.36, -0.90))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.34, 0.10, 0.07), Vector3(0.0, 1.30, -0.94))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.10, 0.28, 0.07), Vector3(0.0, 1.36, -0.94))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.78, 0.08, 0.74), Vector3(0.0, 1.68, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.84, 0.055, 0.80), Vector3(0.0, 1.635, -0.02))
	PlaceholderPalette.box(root, &"cloth_white", Vector3(0.44, 0.12, 0.48), Vector3(0.0, 1.75, -0.02))
	# Rider: white surcoat with blue cross, mail chausses, gold belt.
	Wave2CharacterFactory._add_rider_legs(root, &"steel_dark", &"steel_dark", 0.46, 1.42, 0.58)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"cloth_white", Vector3(0.24, 0.56, 0.075), Vector3(side * 0.28, 1.42, 0.25), Vector3(0.0, 0.0, side * -5.0))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.25, 0.085, 0.085), Vector3(side * 0.29, 1.16, 0.26))
	PlaceholderPalette.box(root, &"cloth_white", Vector3(0.34, 0.62, 0.075), Vector3(0.0, 1.42, 0.25))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.36, 0.085, 0.085), Vector3(0.0, 1.14, 0.26))
	PlaceholderPalette.box(root, &"steel", Vector3(0.66, 0.66, 0.44), Vector3(0.0, 1.74, 0.0))
	PlaceholderPalette.box(root, &"cloth_white", Vector3(0.46, 0.68, 0.06), Vector3(0.0, 1.74, 0.235))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.16, 0.56, 0.07), Vector3(0.0, 1.74, 0.245))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.40, 0.16, 0.07), Vector3(0.0, 1.82, 0.245))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.20, 0.20, 0.075), Vector3(0.0, 1.82, 0.25), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.47, 0.07, 0.075), Vector3(0.0, 1.42, 0.24))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.70, 0.12, 0.48), Vector3(0.0, 1.42, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.16, 0.14, 0.07), Vector3(0.0, 1.42, 0.25))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.46, 0.16, 0.38), Vector3(0.0, 2.10, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(root, &"cloth_white", 0.23, 0.38, Vector3(side * 0.48, 2.02, 0.0), Vector3.ZERO, 8, 3)
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.30, 0.09, 0.42), Vector3(side * 0.50, 1.90, 0.0))
		PlaceholderPalette.sphere(root, &"gold_bright", 0.055, 0.09, Vector3(side * 0.60, 2.12, 0.08), Vector3.ZERO, 6, 3)
	# Arms in mail with white sleeves; blue cuffs.
	CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-30.0, 0.0, -20.0), &"cloth_white", &"steel_dark", 0.62, 0.19, 0.46, 1.96)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.21, 0.085, 0.22), Vector3(-0.50, 1.60, 0.16), Vector3(-30.0, 0.0, -20.0))
	CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-46.0, 0.0, 18.0), &"cloth_white", &"steel_dark", 0.62, 0.19, 0.46, 1.96)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.21, 0.085, 0.22), Vector3(0.52, 1.82, 0.32), Vector3(-46.0, 0.0, 18.0))
	# White caparison tail drape with blue border on the croup.
	Wave2CharacterFactory._add_cape(root, "SaddleDrape", Vector3(0.0, 1.70, -0.56), 0.82, 0.66, &"cloth_white", &"team_blue", 24.0)
	# Great helm: flat top, gold cross crest and flowing blue plume.
	CharacterModelFactory._add_head(root, 2.30)
	PlaceholderPalette.cylinder(root, &"steel_light", 0.21, 0.23, 0.40, Vector3(0.0, 2.44, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.box(root, &"steel", Vector3(0.34, 0.18, 0.07), Vector3(0.0, 2.44, 0.215))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.30, 0.055, 0.05), Vector3(0.0, 2.50, 0.245))
	for vent_x: float in [-0.09, 0.0, 0.09]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.04, 0.08, 0.04), Vector3(vent_x, 2.37, 0.235))
	PlaceholderPalette.box(root, &"gold", Vector3(0.44, 0.07, 0.44), Vector3(0.0, 2.28, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.07, 0.40, 0.46), Vector3(0.0, 2.44, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.34, 0.07, 0.46), Vector3(0.0, 2.46, 0.0))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.14, 0.14, 0.47), Vector3(0.0, 2.54, 0.0), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.prism(root, &"team_blue_light", Vector3(0.11, 0.40, 0.38), Vector3(0.0, 2.76, -0.06))
	PlaceholderPalette.prism(root, &"team_blue", Vector3(0.12, 0.34, 0.24), Vector3(0.0, 2.68, -0.26), Vector3(-26.0, 0.0, 0.0))
	# Arming sword and white heater shield with blue cross and gold rim.
	CharacterModelFactory._add_sword(root, Vector3(0.64, 1.06, 0.48), Vector3(10.0, 0.0, -8.0), 1.10, true)
	var shield := PlaceholderPalette.group(root, "TemplarShield", Vector3(-0.68, 1.62, 0.42), Vector3(0.0, -20.0, -6.0))
	PlaceholderPalette.box(shield, &"cloth_white", Vector3(0.56, 0.66, 0.09), Vector3(0.0, 0.10, 0.0))
	PlaceholderPalette.prism(shield, &"cloth_white", Vector3(0.56, 0.36, 0.09), Vector3(0.0, -0.40, 0.0), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.62, 0.085, 0.11), Vector3(0.0, 0.45, 0.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.085, 0.62, 0.105), Vector3(-0.28, 0.10, 0.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.085, 0.62, 0.105), Vector3(0.28, 0.10, 0.0))
	PlaceholderPalette.prism(shield, &"gold", Vector3(0.56, 0.36, 0.10), Vector3(0.0, -0.43, 0.0), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(shield, &"team_blue", Vector3(0.15, 0.60, 0.10), Vector3(0.0, 0.12, 0.01))
	PlaceholderPalette.box(shield, &"team_blue", Vector3(0.44, 0.15, 0.10), Vector3(0.0, 0.24, 0.01))
	PlaceholderPalette.box(shield, &"team_blue_light", Vector3(0.20, 0.20, 0.105), Vector3(0.0, 0.24, 0.045), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.cylinder(shield, &"gold_bright", 0.09, 0.09, 0.075, Vector3(0.0, 0.24, 0.085), Vector3(90.0, 0.0, 0.0), 7)
	# Blue team pennant rising behind the saddle on a tilted pole.
	Wave2CharacterFactory._add_pennant(root, "TemplarBanner", Vector3(-0.34, 1.66, -0.44), Vector3(0.0, 0.0, 8.0), 1.24, 0.46)
	return root


static func _build_cataphract() -> Node3D:
	var root := CharacterModelFactory._new_root("CataphractUnitModel")
	Wave2CharacterFactory._add_heavy_horse(root, &"horse_dark", &"hair_dark", &"steel_dark")
	# Full scale barding: chamfron mask with a ridge crest, blue cheek plates and red plume.
	var chamfron := PlaceholderPalette.group(root, "Chamfron", Vector3(0.0, 2.12, 1.02), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(chamfron, &"steel", Vector3(0.34, 0.40, 0.12), Vector3(0.0, 0.0, 0.20))
	PlaceholderPalette.box(chamfron, &"steel_light", Vector3(0.12, 0.44, 0.10), Vector3(0.0, 0.0, 0.26))
	PlaceholderPalette.box(chamfron, &"gold", Vector3(0.36, 0.06, 0.14), Vector3(0.0, 0.17, 0.21))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(chamfron, &"team_blue", Vector3(0.07, 0.28, 0.06), Vector3(side * 0.17, -0.02, 0.16))
	PlaceholderPalette.prism(chamfron, &"gold_bright", Vector3(0.09, 0.26, 0.10), Vector3(0.0, 0.10, 0.34), Vector3(68.0, 0.0, 0.0))
	PlaceholderPalette.prism(chamfron, &"plume_red", Vector3(0.07, 0.30, 0.06), Vector3(0.0, 0.34, -0.06), Vector3(-26.0, 0.0, 0.0))
	# Armoured neck: overlapping lamellar rows down the crest and both sides.
	for row_i: int in range(3):
		var row_y: float = 1.74 + 0.20 * float(row_i)
		var row_z: float = 0.56 + 0.07 * float(row_i)
		var row_mat: StringName = &"steel" if row_i % 2 == 0 else &"steel_dark"
		PlaceholderPalette.box(root, row_mat, Vector3(0.50 - 0.05 * float(row_i), 0.21, 0.28), Vector3(0.0, row_y, row_z), Vector3(25.0, 0.0, 0.0))
		for side: float in [-1.0, 1.0]:
			PlaceholderPalette.box(root, row_mat, Vector3(0.085, 0.23, 0.32), Vector3(side * (0.275 - 0.02 * float(row_i)), row_y - 0.02, row_z), Vector3(25.0, 0.0, side * 12.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.10, 0.66, 0.06), Vector3(0.0, 2.02, 0.92), Vector3(25.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.045, 0.54, 0.065), Vector3(0.0, 2.02, 0.935), Vector3(25.0, 0.0, 0.0))
	# Peytral chest plate with gold trim and a blue cross over the breast.
	PlaceholderPalette.box(root, &"steel", Vector3(0.76, 0.62, 0.14), Vector3(0.0, 1.32, 0.80))
	PlaceholderPalette.box(root, &"gold", Vector3(0.80, 0.075, 0.16), Vector3(0.0, 1.62, 0.80))
	PlaceholderPalette.box(root, &"gold", Vector3(0.80, 0.075, 0.16), Vector3(0.0, 1.02, 0.80))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.14, 0.44, 0.07), Vector3(0.0, 1.32, 0.92))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.44, 0.14, 0.07), Vector3(0.0, 1.32, 0.92))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.09, 0.15, Vector3(0.0, 1.32, 0.96), Vector3.ZERO, 7, 3)
	# Flanchards: three lamellar bands hanging down both flanks with gold edging.
	for side: float in [-1.0, 1.0]:
		for band_i: int in range(3):
			var band_mat: StringName = &"steel" if band_i % 2 == 0 else &"steel_dark"
			var band_y: float = 1.56 - 0.24 * float(band_i)
			var band_z: float = 0.06 - 0.02 * float(band_i)
			PlaceholderPalette.box(root, band_mat, Vector3(0.105, 0.25, 1.16 - 0.14 * float(band_i)), Vector3(side * (0.41 + 0.03 * float(band_i)), band_y, band_z), Vector3(0.0, 0.0, side * -7.0))
			PlaceholderPalette.box(root, &"gold", Vector3(0.115, 0.045, 1.18 - 0.14 * float(band_i)), Vector3(side * (0.425 + 0.03 * float(band_i)), band_y - 0.11, band_z), Vector3(0.0, 0.0, side * -7.0))
		PlaceholderPalette.box(root, &"leather_dark", Vector3(0.05, 0.16, 0.66), Vector3(side * 0.39, 1.68, -0.02))
	# Crupper over the rump: layered steel tail guard and blue drape.
	PlaceholderPalette.box(root, &"steel", Vector3(0.68, 0.50, 0.12), Vector3(0.0, 1.40, -0.92), Vector3(-12.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.60, 0.22, 0.10), Vector3(0.0, 1.12, -0.99), Vector3(-12.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.72, 0.07, 0.13), Vector3(0.0, 1.64, -0.90), Vector3(-12.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.46, 0.14, 0.09), Vector3(0.0, 1.42, -0.985), Vector3(-12.0, 0.0, 0.0))
	# High-cantle saddle: blue saddlecloth, gold fringe, leather seat and cantle.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.92, 0.09, 0.88), Vector3(0.0, 1.66, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.96, 0.06, 0.085), Vector3(0.0, 1.65, 0.42))
	PlaceholderPalette.box(root, &"gold", Vector3(0.96, 0.06, 0.085), Vector3(0.0, 1.65, -0.46))
	PlaceholderPalette.box(root, &"leather", Vector3(0.50, 0.14, 0.52), Vector3(0.0, 1.77, -0.02))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.44, 0.26, 0.16), Vector3(0.0, 1.88, -0.30), Vector3(-18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.34, 0.22, 0.13), Vector3(0.0, 1.88, 0.26), Vector3(16.0, 0.0, 0.0))
	# Rider: heavy lamellar klibanion over a padded coat, blue sash and skirt.
	Wave2CharacterFactory._add_rider_legs(root, &"steel_dark", &"steel_dark", 0.46, 1.46, 0.58)
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.36, 0.56, 0.085), Vector3(0.0, 1.42, 0.265))
	PlaceholderPalette.box(root, &"gold", Vector3(0.38, 0.085, 0.095), Vector3(0.0, 1.15, 0.27))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.16, 0.16, 0.10), Vector3(0.0, 1.44, 0.275), Vector3(0.0, 0.0, 45.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"steel", Vector3(0.21, 0.44, 0.09), Vector3(side * 0.28, 1.44, 0.26), Vector3(0.0, 0.0, side * -5.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.68, 0.56, 0.44), Vector3(0.0, 1.86, 0.0))
	for row_i: int in range(3):
		var row_mat: StringName = &"steel" if row_i % 2 == 0 else &"steel_light"
		PlaceholderPalette.box(root, row_mat, Vector3(0.78, 0.18, 0.50), Vector3(0.0, 1.66 + 0.18 * float(row_i), 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.46, 0.58, 0.07), Vector3(0.0, 1.88, 0.285))
	PlaceholderPalette.box(root, &"gold", Vector3(0.50, 0.08, 0.08), Vector3(0.0, 1.58, 0.29))
	PlaceholderPalette.cylinder(root, &"gold_bright", 0.10, 0.10, 0.055, Vector3(0.0, 1.98, 0.33), Vector3(90.0, 0.0, 0.0), 8)
	PlaceholderPalette.sphere(root, &"team_blue_light", 0.06, 0.06, Vector3(0.0, 1.98, 0.37), Vector3.ZERO, 6, 2)
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.72, 0.13, 0.48), Vector3(0.0, 1.54, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(root, &"steel_light", 0.25, 0.42, Vector3(side * 0.50, 2.16, 0.0), Vector3.ZERO, 8, 3)
		PlaceholderPalette.box(root, &"gold", Vector3(0.32, 0.07, 0.44), Vector3(side * 0.50, 2.00, 0.0))
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.30, 0.16, 0.42), Vector3(side * 0.55, 1.92, 0.0), Vector3(0.0, 0.0, side * 20.0))
	# Lamellar sleeves; left hand grips the reins, right couches the kontos.
	CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-34.0, 0.0, -18.0), &"steel", &"steel_dark", 0.62, 0.20, 0.48, 2.08)
	PlaceholderPalette.box(root, &"gold", Vector3(0.23, 0.085, 0.23), Vector3(-0.62, 1.66, 0.31), Vector3(-34.0, 0.0, -18.0))
	CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-56.0, 0.0, 22.0), &"steel", &"steel_dark", 0.62, 0.20, 0.48, 2.08)
	# Spangenhelm with aventail, nasal bar, gold band and crimson horsehair plume.
	CharacterModelFactory._add_head(root, 2.42)
	PlaceholderPalette.sphere(root, &"steel_light", 0.24, 0.36, Vector3(0.0, 2.56, 0.0), Vector3.ZERO, 9, 4)
	PlaceholderPalette.box(root, &"gold", Vector3(0.46, 0.07, 0.46), Vector3(0.0, 2.44, 0.0))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.44, 0.26, 0.42), Vector3(0.0, 2.34, -0.04))
	PlaceholderPalette.box(root, &"steel", Vector3(0.07, 0.40, 0.46), Vector3(0.0, 2.58, 0.0))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.055, 0.20, 0.06), Vector3(0.0, 2.46, 0.225))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.44, 0.07, 0.44), Vector3(0.0, 2.68, 0.0))
	PlaceholderPalette.prism(root, &"plume_red", Vector3(0.11, 0.34, 0.44), Vector3(0.0, 2.86, -0.10), Vector3(-16.0, 0.0, 0.0))
	PlaceholderPalette.prism(root, &"plume_red", Vector3(0.09, 0.26, 0.36), Vector3(0.0, 2.80, -0.32), Vector3(-42.0, 0.0, 0.0))
	# Kontos: massive two-handed lance with sword grip, gold guard and leaf blade.
	var kontos := PlaceholderPalette.group(root, "Kontos", Vector3(0.76, 0.62, 0.30), Vector3(9.0, 0.0, -7.0))
	PlaceholderPalette.cylinder(kontos, &"wood_dark", 0.05, 0.075, 2.62, Vector3(0.0, 1.02, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(kontos, &"iron_dark", 0.075, 0.09, 0.22, Vector3(0.0, -0.32, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(kontos, &"leather_dark", 0.068, 0.068, 0.46, Vector3(0.0, 0.24, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.box(kontos, &"gold", Vector3(0.24, 0.075, 0.24), Vector3(0.0, 2.20, 0.0))
	PlaceholderPalette.cylinder(kontos, &"gold", 0.065, 0.09, 0.18, Vector3(0.0, 2.30, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.prism(kontos, &"steel_light", Vector3(0.20, 0.56, 0.065), Vector3(0.0, 2.66, 0.0))
	PlaceholderPalette.box(kontos, &"steel", Vector3(0.08, 0.46, 0.075), Vector3(0.0, 2.62, 0.0))
	PlaceholderPalette.box(kontos, &"team_blue", Vector3(0.34, 0.24, 0.035), Vector3(0.22, 2.08, 0.0))
	PlaceholderPalette.box(kontos, &"team_blue_light", Vector3(0.16, 0.09, 0.04), Vector3(0.18, 2.12, 0.01))
	PlaceholderPalette.prism(kontos, &"team_blue_dark", Vector3(0.26, 0.22, 0.035), Vector3(0.52, 1.95, 0.0), Vector3(0.0, 0.0, -90.0))
	# Small round buckler strapped to the left forearm.
	Wave2CharacterFactory._add_round_shield(root, "Buckler", Vector3(-0.66, 1.94, 0.28), Vector3(0.0, -24.0, -8.0), 0.28, &"steel_dark", &"gold", &"gold_bright", &"team_blue")
	return root

static func _build_dragoon() -> Node3D:
	var root := CharacterModelFactory._new_root("DragoonUnitModel")
	Wave2CharacterFactory._add_light_horse(root, &"horse_roan", &"hair_brown")
	# Blue shabraque with pale edging, rolled cloak, holstered pistol and saddlebags.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.07, 0.50, 0.72), Vector3(side * 0.31, 1.20, -0.04))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.075, 0.12, 0.68), Vector3(side * 0.313, 1.26, -0.04))
		PlaceholderPalette.box(root, &"gold", Vector3(0.08, 0.06, 0.74), Vector3(side * 0.313, 0.95, -0.04))
		PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.08, 0.08, 0.28), Vector3(side * 0.318, 1.40, -0.04))
		PlaceholderPalette.box(root, &"leather", Vector3(0.16, 0.26, 0.30), Vector3(side * 0.34, 1.24, -0.40))
		PlaceholderPalette.box(root, &"leather_light", Vector3(0.18, 0.09, 0.32), Vector3(side * 0.34, 1.38, -0.40))
		PlaceholderPalette.sphere(root, &"gold", 0.035, 0.06, Vector3(side * 0.42, 1.26, -0.30), Vector3.ZERO, 5, 2)
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.52, 0.13, 0.52), Vector3(0.0, 1.50, -0.02))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.68, 0.065, 0.78), Vector3(0.0, 1.455, -0.02))
	PlaceholderPalette.cylinder(root, &"cloth_olive", 0.10, 0.10, 0.58, Vector3(0.0, 1.63, -0.34), Vector3(0.0, 0.0, 90.0), 8)
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.045, 0.21, 0.22), Vector3(0.18, 1.58, -0.34))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.045, 0.21, 0.22), Vector3(-0.18, 1.58, -0.34))
	# Saddle holster with a brass-mounted flintlock pistol on the left.
	var holster := PlaceholderPalette.group(root, "Holster", Vector3(-0.37, 1.30, 0.16), Vector3(12.0, 0.0, -14.0))
	PlaceholderPalette.box(holster, &"leather_dark", Vector3(0.10, 0.32, 0.16), Vector3(0.0, -0.04, 0.0))
	PlaceholderPalette.box(holster, &"wood_dark", Vector3(0.07, 0.22, 0.10), Vector3(0.0, 0.20, 0.02), Vector3(0.0, 0.0, 10.0))
	PlaceholderPalette.box(holster, &"gold", Vector3(0.09, 0.10, 0.13), Vector3(0.0, 0.34, 0.02))
	PlaceholderPalette.box(holster, &"steel_dark", Vector3(0.06, 0.30, 0.07), Vector3(0.0, 0.52, 0.02))
	PlaceholderPalette.sphere(holster, &"gold_bright", 0.04, 0.07, Vector3(0.0, 0.12, -0.08), Vector3.ZERO, 5, 2)
	# Rider: long blue dragoon coat, buff leather buffcoat, cross belt and bandolier.
	Wave2CharacterFactory._add_rider_legs(root, &"leather", &"leather_dark", 0.38, 1.30, 0.52)
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.24, 0.66, 0.08), Vector3(-0.19, 1.36, 0.22), Vector3(12.0, 0.0, 4.0))
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.24, 0.66, 0.08), Vector3(0.19, 1.36, 0.22), Vector3(12.0, 0.0, -4.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.25, 0.07, 0.09), Vector3(-0.22, 1.06, 0.27))
	PlaceholderPalette.box(root, &"gold", Vector3(0.25, 0.07, 0.09), Vector3(0.22, 1.06, 0.27))
	PlaceholderPalette.box(root, &"leather", Vector3(0.54, 0.60, 0.36), Vector3(0.0, 1.84, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.58, 0.12, 0.40), Vector3(0.0, 1.56, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.12, 0.14, 0.06), Vector3(0.0, 1.56, 0.21))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.08, 0.72, 0.055), Vector3(0.0, 1.86, 0.185), Vector3(0.0, 0.0, 36.0))
	PlaceholderPalette.box(root, &"leather_light", Vector3(0.08, 0.72, 0.05), Vector3(0.0, 1.86, 0.18), Vector3(0.0, 0.0, -36.0))
	for band_i: int in range(4):
		var t: float = float(band_i) / 3.0
		PlaceholderPalette.cylinder(root, &"gold", 0.035, 0.035, 0.10, Vector3(-0.19 + 0.14 * t, 1.62 + 0.46 * t, 0.22), Vector3(0.0, 0.0, -36.0), 6)
	PlaceholderPalette.box(root, &"gold", Vector3(0.32, 0.16, 0.42), Vector3(0.0, 2.14, -0.01))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.26, 0.10, 0.44), Vector3(0.0, 2.24, -0.02))
	# Arms: left supports the carbine forestock, right works the trigger; blue cuffs.
	var arm_left := CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-78.0, 0.0, -42.0), &"team_blue_dark", &"leather_light", 0.56, 0.17, 0.38, 2.02)
	PlaceholderPalette.box(arm_left, &"team_blue", Vector3(0.19, 0.09, 0.20), Vector3(0.0, -0.40, 0.0))
	PlaceholderPalette.box(arm_left, &"gold", Vector3(0.20, 0.045, 0.21), Vector3(0.0, -0.44, 0.0))
	var arm_right := CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-70.0, 0.0, 24.0), &"team_blue_dark", &"leather_light", 0.56, 0.17, 0.38, 2.02)
	PlaceholderPalette.box(arm_right, &"team_blue", Vector3(0.19, 0.09, 0.20), Vector3(0.0, -0.40, 0.0))
	PlaceholderPalette.box(arm_right, &"gold", Vector3(0.20, 0.045, 0.21), Vector3(0.0, -0.44, 0.0))
	# Head, hair and broad-brimmed dragoon hat with tall blue plume crest.
	CharacterModelFactory._add_head(root, 2.38)
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.40, 0.30, 0.30), Vector3(0.0, 2.34, -0.10))
	PlaceholderPalette.cylinder(root, &"leather_dark", 0.42, 0.44, 0.055, Vector3(0.0, 2.57, 0.0), Vector3.ZERO, 12)
	PlaceholderPalette.cylinder(root, &"leather_dark", 0.19, 0.23, 0.26, Vector3(0.0, 2.70, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.torus(root, &"gold", 0.19, 0.24, Vector3(0.0, 2.63, 0.0), Vector3.ZERO, 10, 4)
	PlaceholderPalette.cylinder(root, &"team_blue", 0.13, 0.21, 0.10, Vector3(0.0, 2.84, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.sphere(root, &"team_blue_light", 0.085, 0.14, Vector3(0.0, 2.92, 0.0), Vector3.ZERO, 7, 3)
	PlaceholderPalette.prism(root, &"team_blue_light", Vector3(0.13, 0.46, 0.34), Vector3(0.0, 3.02, -0.10), Vector3(-20.0, 0.0, 0.0))
	PlaceholderPalette.prism(root, &"team_blue", Vector3(0.15, 0.40, 0.26), Vector3(0.0, 2.94, -0.34), Vector3(-44.0, 0.0, 0.0))
	PlaceholderPalette.prism(root, &"team_blue_dark", Vector3(0.09, 0.26, 0.24), Vector3(0.0, 2.90, -0.54), Vector3(-62.0, 0.0, 0.0))
	PlaceholderPalette.prism(root, &"gold", Vector3(0.15, 0.20, 0.08), Vector3(0.0, 2.72, 0.25), Vector3(24.0, 0.0, 0.0))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.05, 0.08, Vector3(0.0, 2.66, 0.29), Vector3.ZERO, 5, 2)
	# Matchlock carbine: stock, barrel, brass bands, lock plate, match cord and sling.
	var carbine := PlaceholderPalette.group(root, "Carbine", Vector3(0.0, 1.74, 0.34), Vector3(0.0, -8.0, -28.0))
	PlaceholderPalette.box(carbine, &"wood", Vector3(0.13, 0.62, 0.11), Vector3(0.0, -0.28, 0.0), Vector3(0.0, 0.0, 6.0))
	PlaceholderPalette.box(carbine, &"wood_dark", Vector3(0.15, 0.22, 0.12), Vector3(-0.055, -0.62, 0.0), Vector3(0.0, 0.0, 12.0))
	PlaceholderPalette.box(carbine, &"wood", Vector3(0.11, 0.86, 0.10), Vector3(0.0, 0.46, 0.02))
	PlaceholderPalette.cylinder(carbine, &"steel_dark", 0.036, 0.046, 1.06, Vector3(0.0, 0.82, 0.055), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(carbine, &"steel", 0.052, 0.052, 0.10, Vector3(0.0, 1.36, 0.055), Vector3.ZERO, 8)
	PlaceholderPalette.box(carbine, &"gold", Vector3(0.13, 0.10, 0.12), Vector3(0.0, 0.96, 0.03))
	PlaceholderPalette.box(carbine, &"gold", Vector3(0.13, 0.075, 0.12), Vector3(0.0, 0.42, 0.03))
	PlaceholderPalette.box(carbine, &"gold", Vector3(0.14, 0.08, 0.15), Vector3(0.0, 0.02, 0.08))
	PlaceholderPalette.box(carbine, &"steel_light", Vector3(0.05, 0.19, 0.05), Vector3(0.085, 0.06, 0.06))
	PlaceholderPalette.sphere(carbine, &"gold_bright", 0.04, 0.07, Vector3(0.10, 0.12, 0.11), Vector3.ZERO, 5, 2)
	PlaceholderPalette.cylinder(carbine, &"ember_red", 0.02, 0.02, 0.22, Vector3(0.12, 0.16, 0.13), Vector3(0.0, 0.0, -34.0), 5)
	PlaceholderPalette.box(carbine, &"team_blue", Vector3(0.065, 0.52, 0.035), Vector3(0.085, 0.40, 0.0), Vector3(0.0, 0.0, 4.0))
	PlaceholderPalette.box(carbine, &"team_blue_light", Vector3(0.07, 0.14, 0.04), Vector3(0.085, 0.22, 0.0), Vector3(0.0, 0.0, 4.0))
	# Reins looped to the bit.
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.03, 0.03, 0.86), Vector3(-0.26, 2.02, 0.58), Vector3(-22.0, 10.0, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.03, 0.03, 0.86), Vector3(0.20, 2.02, 0.58), Vector3(-22.0, -10.0, 0.0))
	return root
