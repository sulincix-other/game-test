class_name RosterCharacterFactory
extends RefCounted
## Builds the 15 roster-expansion unit models (Feudal, Castle, Imperial).
## Primitive-only Node3D / MeshInstance3D trees with cached PlaceholderPalette
## materials, feet resting on y = 0 and the readable front facing +Z.


static func build(key: StringName) -> Node3D:
	match key:
		&"unit.rogue":
			return _build_rogue()
		&"unit.mercenary":
			return _build_mercenary()
		&"unit.slinger":
			return _build_slinger()
		&"unit.horse_archer":
			return _build_horse_archer()
		&"unit.pikeman":
			return _build_pikeman()
		&"unit.marksman":
			return _build_marksman()
		&"unit.knight":
			return _build_knight()
		&"unit.royal_guard":
			return _build_royal_guard()
		&"unit.battle_mage":
			return _build_battle_mage()
		&"unit.alchemist":
			return _build_alchemist()
		&"unit.trebuchet":
			return _build_trebuchet()
		&"unit.battering_ram":
			return _build_battering_ram()
		&"unit.fire_thrower":
			return _build_fire_thrower()
		&"unit.paladin":
			return _build_paladin()
		&"unit.champion":
			return _build_champion()
		_:
			push_warning("RosterCharacterFactory: unknown roster key '%s'." % String(key))
			return null


## Curved dagger: grip at origin, hooked blade drooping along -Y and curving outward.
static func _add_curved_dagger(parent: Node3D, node_name: String, pos: Vector3, rot_deg: Vector3, curve_sign: float) -> Node3D:
	var dagger := PlaceholderPalette.group(parent, node_name, pos, rot_deg)
	PlaceholderPalette.box(dagger, &"leather_dark", Vector3(0.055, 0.17, 0.055), Vector3.ZERO)
	PlaceholderPalette.sphere(dagger, &"gold", 0.045, 0.08, Vector3(0.0, 0.10, 0.0))
	PlaceholderPalette.box(dagger, &"bronze", Vector3(0.20, 0.05, 0.07), Vector3(0.0, -0.09, 0.0))
	PlaceholderPalette.box(dagger, &"steel_light", Vector3(0.075, 0.30, 0.04), Vector3(curve_sign * 0.02, -0.27, 0.0), Vector3(0.0, 0.0, curve_sign * 8.0))
	PlaceholderPalette.box(dagger, &"steel_light", Vector3(0.07, 0.24, 0.04), Vector3(curve_sign * 0.08, -0.51, 0.0), Vector3(0.0, 0.0, curve_sign * 28.0))
	PlaceholderPalette.prism(dagger, &"steel_light", Vector3(0.07, 0.16, 0.04), Vector3(curve_sign * 0.17, -0.66, 0.0), Vector3(0.0, 0.0, curve_sign * 62.0 + 180.0))
	PlaceholderPalette.box(dagger, &"steel_dark", Vector3(0.02, 0.26, 0.045), Vector3(curve_sign * 0.03, -0.28, 0.0), Vector3(0.0, 0.0, curve_sign * 8.0))
	return dagger


static func _build_rogue() -> Node3D:
	var root := CharacterModelFactory._new_root("RogueUnitModel")
	CharacterModelFactory._add_legs(root, &"rogue_dark", &"rogue_mid", 0.80, 0.12, 0.14)
	# Lean leather cuirass with crossed straps, blue sash and pouch belt.
	PlaceholderPalette.box(root, &"rogue_mid", Vector3(0.46, 0.52, 0.28), Vector3(0.0, 1.08, 0.0))
	PlaceholderPalette.box(root, &"rogue_dark", Vector3(0.50, 0.16, 0.32), Vector3(0.0, 0.84, 0.0))
	PlaceholderPalette.box(root, &"leather_light", Vector3(0.07, 0.56, 0.04), Vector3(0.0, 1.12, 0.155), Vector3(0.0, 0.0, 36.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.50, 0.11, 0.31), Vector3(0.0, 0.94, 0.0))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.12, 0.12, 0.06), Vector3(0.0, 0.94, 0.16))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.52, 0.08, 0.34), Vector3(0.0, 0.80, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.15, 0.19, 0.13), Vector3(0.26, 0.80, 0.06))
	PlaceholderPalette.box(root, &"leather", Vector3(0.14, 0.17, 0.12), Vector3(-0.25, 0.78, 0.03))
	PlaceholderPalette.box(root, &"gold", Vector3(0.07, 0.07, 0.05), Vector3(0.26, 0.87, 0.12))
	# Ragged dark half-cloak with a blue trailing sash.
	PlaceholderPalette.box(root, &"rogue_dark", Vector3(0.54, 1.04, 0.08), Vector3(0.0, 0.94, -0.20), Vector3(11.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"rogue_plum", Vector3(0.22, 0.90, 0.05), Vector3(-0.14, 0.92, -0.245), Vector3(11.0, 0.0, 4.0))
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.13, 0.58, 0.05), Vector3(0.17, 1.02, -0.24), Vector3(14.0, 0.0, -9.0))
	PlaceholderPalette.prism(root, &"team_blue_dark", Vector3(0.13, 0.20, 0.05), Vector3(0.24, 0.68, -0.30), Vector3(14.0, 0.0, -9.0), 0.5, "Prism")
	# Hooded head: open hood, face scarf and narrow eye band.
	CharacterModelFactory._add_head(root, 1.60)
	PlaceholderPalette.box(root, &"rogue_dark", Vector3(0.35, 0.15, 0.35), Vector3(0.0, 1.52, 0.01))
	PlaceholderPalette.box(root, &"rogue_mid", Vector3(0.37, 0.07, 0.35), Vector3(0.0, 1.60, 0.0))
	PlaceholderPalette.box(root, &"rogue_mid", Vector3(0.40, 0.26, 0.34), Vector3(0.0, 1.78, -0.05))
	PlaceholderPalette.box(root, &"rogue_mid", Vector3(0.08, 0.32, 0.32), Vector3(-0.20, 1.67, -0.03))
	PlaceholderPalette.box(root, &"rogue_mid", Vector3(0.08, 0.32, 0.32), Vector3(0.20, 1.67, -0.03))
	PlaceholderPalette.prism(root, &"rogue_dark", Vector3(0.24, 0.24, 0.28), Vector3(0.0, 1.99, -0.15), Vector3(-28.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.22, 0.20, 0.04), Vector3(0.0, 1.60, -0.31), Vector3(24.0, 0.0, 0.0))
	# Splayed arms with blue wraps and hooked twin daggers.
	var arm_left: Node3D = CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-30.0, 0.0, -38.0), &"rogue_mid", &"rogue_dark", 0.52, 0.13, 0.34, 1.34)
	var arm_right: Node3D = CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-30.0, 0.0, 38.0), &"rogue_mid", &"rogue_dark", 0.52, 0.13, 0.34, 1.34)
	PlaceholderPalette.box(arm_left, &"team_blue", Vector3(0.17, 0.09, 0.17), Vector3(0.0, -0.22, 0.0))
	PlaceholderPalette.box(arm_right, &"team_blue", Vector3(0.17, 0.09, 0.17), Vector3(0.0, -0.22, 0.0))
	PlaceholderPalette.box(arm_left, &"leather_dark", Vector3(0.16, 0.20, 0.16), Vector3(0.0, -0.36, 0.0))
	PlaceholderPalette.box(arm_right, &"leather_dark", Vector3(0.16, 0.20, 0.16), Vector3(0.0, -0.36, 0.0))
	_add_curved_dagger(arm_left, "CurvedDaggerLeft", Vector3(0.0, -0.60, 0.03), Vector3(0.0, 0.0, 10.0), -1.0)
	_add_curved_dagger(arm_right, "CurvedDaggerRight", Vector3(0.0, -0.60, 0.03), Vector3(0.0, 0.0, -10.0), 1.0)
	return root


static func _build_mercenary() -> Node3D:
	var root := CharacterModelFactory._new_root("MercenaryUnitModel")
	CharacterModelFactory._add_legs(root, &"cloth_brown", &"leather_dark", 0.84, 0.15, 0.16)
	# Patched gambeson: olive body, cream/red patches, stitched hem and leather belt.
	PlaceholderPalette.box(root, &"cloth_olive", Vector3(0.60, 0.60, 0.36), Vector3(0.0, 1.16, 0.0))
	PlaceholderPalette.box(root, &"cloth_olive", Vector3(0.62, 0.20, 0.38), Vector3(0.0, 0.82, 0.0))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.17, 0.15, 0.03), Vector3(0.15, 1.26, 0.185), Vector3(0.0, 0.0, -8.0))
	PlaceholderPalette.box(root, &"cloth_red", Vector3(0.14, 0.13, 0.03), Vector3(-0.16, 1.08, 0.185), Vector3(0.0, 0.0, 11.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.09, 0.42, 0.04), Vector3(-0.08, 1.18, 0.188), Vector3(0.0, 0.0, -34.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.64, 0.09, 0.40), Vector3(0.0, 0.88, 0.0))
	PlaceholderPalette.box(root, &"bronze", Vector3(0.11, 0.10, 0.06), Vector3(0.0, 0.88, 0.20))
	PlaceholderPalette.box(root, &"leather", Vector3(0.16, 0.20, 0.13), Vector3(-0.28, 0.80, 0.10))
	# Bedroll pack: canvas sack, wine bedroll and crossing straps.
	PlaceholderPalette.sphere(root, &"canvas", 0.24, 0.50, Vector3(0.0, 1.24, -0.30), Vector3.ZERO, 6, 3)
	PlaceholderPalette.cylinder(root, &"cloth_wine", 0.12, 0.12, 0.56, Vector3(0.0, 1.50, -0.33), Vector3(0.0, 0.0, 90.0), 7)
	for band_x: float in [-0.17, 0.17]:
		PlaceholderPalette.torus(root, &"leather_dark", 0.115, 0.145, Vector3(band_x, 1.50, -0.33), Vector3(0.0, 0.0, 90.0), 8, 4)
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.07, 0.54, 0.34), Vector3(-0.15, 1.28, 0.0), Vector3(0.0, 0.0, 14.0))
	# Battered kettle helm: wide brim, domed crown, dent plate and rivet studs.
	CharacterModelFactory._add_head(root, 1.68)
	PlaceholderPalette.cylinder(root, &"steel_dark", 0.34, 0.42, 0.06, Vector3(0.0, 1.86, 0.0), Vector3(0.0, 0.0, 5.0), 10)
	PlaceholderPalette.sphere(root, &"steel", 0.25, 0.30, Vector3(0.0, 1.94, 0.0), Vector3.ZERO, 8, 3)
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.11, 0.03, 0.20), Vector3(0.13, 2.07, 0.04), Vector3(0.0, 0.0, -16.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.30, 0.05, 0.05), Vector3(0.0, 1.88, 0.37))
	for rivet_x: float in [-0.30, 0.30]:
		PlaceholderPalette.sphere(root, &"gold", 0.035, 0.06, Vector3(rivet_x, 1.88, 0.25))
	# Arms: buckler arm forward-left, falchion arm forward-right with blue armband.
	CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-36.0, 0.0, -26.0), &"cloth_olive", &"leather_light", 0.54, 0.15, 0.39, 1.42)
	var arm_right: Node3D = CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-40.0, 0.0, 18.0), &"cloth_olive", &"leather_light", 0.54, 0.15, 0.39, 1.42)
	PlaceholderPalette.box(arm_right, &"team_blue", Vector3(0.19, 0.11, 0.19), Vector3(0.0, -0.21, 0.0))
	PlaceholderPalette.box(arm_right, &"leather_dark", Vector3(0.14, 0.10, 0.14), Vector3(0.0, -0.38, 0.0))
	PlaceholderPalette.box(arm_right, &"leather_light", Vector3(0.18, 0.20, 0.18), Vector3(0.0, -0.36, 0.0))
	# Round buckler with iron rim, blue field and domed steel boss.
	var buckler := PlaceholderPalette.group(root, "Buckler", Vector3(-0.52, 1.06, 0.32), Vector3(0.0, -22.0, -8.0))
	PlaceholderPalette.cylinder(buckler, &"wood_dark", 0.31, 0.31, 0.07, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 10)
	PlaceholderPalette.torus(buckler, &"steel_dark", 0.27, 0.32, Vector3(0.0, 0.0, 0.035), Vector3(90.0, 0.0, 0.0), 10, 4)
	PlaceholderPalette.cylinder(buckler, &"team_blue", 0.21, 0.21, 0.03, Vector3(0.0, 0.0, 0.045), Vector3(90.0, 0.0, 0.0), 10)
	PlaceholderPalette.sphere(buckler, &"steel_light", 0.095, 0.19, Vector3(0.0, 0.0, 0.075), Vector3.ZERO, 7, 3)
	for stud_i: int in range(4):
		var angle: float = TAU * float(stud_i) / 4.0 + 0.78
		PlaceholderPalette.sphere(buckler, &"gold_bright", 0.03, 0.05, Vector3(sin(angle) * 0.25, cos(angle) * 0.25, 0.055), Vector3.ZERO, 5, 2)
	# Falchion: broad cleaver-like steel blade with bronze guard.
	var falchion := PlaceholderPalette.group(root, "Falchion", Vector3(0.58, 0.96, 0.42), Vector3(8.0, 0.0, -8.0))
	PlaceholderPalette.box(falchion, &"leather_dark", Vector3(0.07, 0.22, 0.07), Vector3.ZERO)
	PlaceholderPalette.sphere(falchion, &"bronze", 0.06, 0.10, Vector3(0.0, -0.14, 0.0))
	PlaceholderPalette.box(falchion, &"bronze", Vector3(0.26, 0.06, 0.09), Vector3(0.0, 0.13, 0.0))
	PlaceholderPalette.box(falchion, &"steel_light", Vector3(0.13, 0.52, 0.045), Vector3(0.0, 0.42, 0.0))
	PlaceholderPalette.box(falchion, &"steel_light", Vector3(0.22, 0.36, 0.045), Vector3(0.07, 0.84, 0.0), Vector3(0.0, 0.0, -12.0))
	PlaceholderPalette.prism(falchion, &"steel_light", Vector3(0.22, 0.24, 0.045), Vector3(0.15, 1.10, 0.0), Vector3(0.0, 0.0, -34.0))
	PlaceholderPalette.box(falchion, &"steel_dark", Vector3(0.03, 0.74, 0.05), Vector3(0.015, 0.55, 0.0))
	# Small blue pennant on a short back pole.
	var pennant := PlaceholderPalette.group(root, "Pennant", Vector3(0.20, 1.46, -0.36), Vector3(-12.0, 0.0, 0.0))
	PlaceholderPalette.cylinder(pennant, &"wood_dark", 0.028, 0.035, 0.90, Vector3(0.0, 0.45, 0.0), Vector3.ZERO, 5)
	PlaceholderPalette.sphere(pennant, &"gold_bright", 0.055, 0.10, Vector3(0.0, 0.92, 0.0), Vector3.ZERO, 5, 2)
	PlaceholderPalette.box(pennant, &"team_blue", Vector3(0.34, 0.24, 0.035), Vector3(0.18, 0.74, 0.0))
	PlaceholderPalette.prism(pennant, &"team_blue_light", Vector3(0.34, 0.14, 0.035), Vector3(0.18, 0.55, 0.0), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(pennant, &"gold", Vector3(0.36, 0.045, 0.045), Vector3(0.18, 0.87, 0.0))
	return root


static func _build_slinger() -> Node3D:
	var root := CharacterModelFactory._new_root("SlingerUnitModel")
	CharacterModelFactory._add_legs(root, &"cloth_cream", &"leather", 0.82, 0.16, 0.15)
	# Light tunic with sand wrap, blue shoulder trim and belt.
	PlaceholderPalette.box(root, &"sand", Vector3(0.54, 0.52, 0.32), Vector3(0.0, 1.10, 0.0))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.56, 0.20, 0.34), Vector3(0.0, 0.82, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.40, 0.07, 0.30), Vector3(0.0, 1.36, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.57, 0.09, 0.35), Vector3(0.0, 0.90, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.16, 0.20, 0.13), Vector3(-0.27, 0.82, 0.02))
	PlaceholderPalette.box(root, &"leather", Vector3(0.13, 0.16, 0.11), Vector3(0.26, 0.80, 0.08))
	# Bandolier of sling stones across the chest (leather strap plus rounded rocks).
	PlaceholderPalette.box(root, &"leather", Vector3(0.09, 0.68, 0.045), Vector3(0.0, 1.12, 0.175), Vector3(0.0, 0.0, -38.0))
	for stone_i: int in range(4):
		var t: float = float(stone_i) - 1.5
		PlaceholderPalette.sphere(root, &"rock", 0.06, 0.11, Vector3(0.21 + t * 0.085 * 0.0, 1.18 + (absf(t) - 0.5) * 0.0, 0.0) + Vector3(-t * 0.11, -t * 0.115, 0.195), Vector3.ZERO, 6, 3)
	# Head with blue headband and trailing knot tails.
	CharacterModelFactory._add_head(root, 1.66)
	PlaceholderPalette.box(root, &"cloth_brown", Vector3(0.34, 0.12, 0.34), Vector3(0.0, 1.80, -0.06))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.355, 0.075, 0.355), Vector3(0.0, 1.735, 0.0))
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.07, 0.26, 0.05), Vector3(0.19, 1.62, -0.16), Vector3(-24.0, 0.0, -14.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.06, 0.20, 0.05), Vector3(0.14, 1.58, -0.17), Vector3(-30.0, 0.0, 12.0))
	# Left arm holds a small buckler; right arm swings the sling wide.
	CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-34.0, 0.0, -22.0), &"sand", &"leather_light", 0.52, 0.14, 0.36, 1.38)
	CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-24.0, 0.0, 72.0), &"sand", &"leather_light", 0.54, 0.14, 0.36, 1.38)
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.20, 0.09, 0.30), Vector3(0.0, 1.38, 0.0))
	var buckler := PlaceholderPalette.group(root, "SmallBuckler", Vector3(-0.50, 1.04, 0.26), Vector3(0.0, -20.0, -6.0))
	PlaceholderPalette.cylinder(buckler, &"wood", 0.23, 0.23, 0.06, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 9)
	PlaceholderPalette.torus(buckler, &"team_blue", 0.18, 0.24, Vector3(0.0, 0.0, 0.03), Vector3(90.0, 0.0, 0.0), 9, 4)
	PlaceholderPalette.sphere(buckler, &"steel", 0.075, 0.15, Vector3(0.0, 0.0, 0.06), Vector3.ZERO, 6, 3)
	PlaceholderPalette.cylinder(buckler, &"leather_light", 0.09, 0.09, 0.02, Vector3(0.0, 0.0, 0.045), Vector3(90.0, 0.0, 0.0), 7)
	# Whirling sling: twin cords, leather pouch, loaded stone and a motion arc.
	var sling := PlaceholderPalette.group(root, "Sling", Vector3(0.92, 1.22, 0.10), Vector3(0.0, 0.0, -8.0))
	PlaceholderPalette.box(sling, &"leather_dark", Vector3(0.09, 0.13, 0.09), Vector3.ZERO)
	PlaceholderPalette.box(sling, &"rope", Vector3(0.30, 0.022, 0.022), Vector3(0.15, 0.07, 0.03), Vector3(0.0, 0.0, 24.0))
	PlaceholderPalette.box(sling, &"rope", Vector3(0.30, 0.022, 0.022), Vector3(0.15, 0.03, -0.03), Vector3(0.0, 0.0, -6.0))
	PlaceholderPalette.box(sling, &"leather", Vector3(0.12, 0.07, 0.20), Vector3(0.31, 0.115, 0.0), Vector3(0.0, 0.0, 12.0))
	PlaceholderPalette.sphere(sling, &"rock", 0.07, 0.13, Vector3(0.32, 0.14, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.prism(sling, &"cloth_cream", Vector3(0.42, 0.10, 0.02), Vector3(0.20, 0.24, 0.0), Vector3(0.0, 0.0, 118.0))
	PlaceholderPalette.prism(sling, &"team_blue_light", Vector3(0.34, 0.07, 0.02), Vector3(0.16, -0.08, 0.02), Vector3(0.0, 0.0, 250.0))
	return root


static func _build_horse_archer() -> Node3D:
	var root := CharacterModelFactory._new_root("HorseArcherUnitModel")
	# Light grey steppe horse (faces +Z): lean barrel, arched neck, small head.
	PlaceholderPalette.box(root, &"horse_grey", Vector3(0.54, 0.56, 1.36), Vector3(0.0, 1.08, 0.0))
	PlaceholderPalette.box(root, &"horse_grey", Vector3(0.32, 0.68, 0.38), Vector3(0.0, 1.46, 0.56), Vector3(26.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"horse_grey", Vector3(0.25, 0.27, 0.52), Vector3(0.0, 1.80, 0.86), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"horse_dark", Vector3(0.19, 0.18, 0.24), Vector3(0.0, 1.70, 1.10), Vector3(18.0, 0.0, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.prism(root, &"horse_grey", Vector3(0.07, 0.15, 0.06), Vector3(side * 0.08, 1.99, 0.76), Vector3(-10.0, 0.0, side * -8.0))
		PlaceholderPalette.sphere(root, &"hair_dark", 0.045, 0.07, Vector3(side * 0.125, 1.87, 0.97))
		PlaceholderPalette.sphere(root, &"hair_dark", 0.04, 0.06, Vector3(side * 0.09, 1.74, 1.20))
		for end_z: float in [-0.48, 0.48]:
			var leg_pivot: Node3D = CharacterModelFactory._quad_pivot(root, side * 0.18, end_z, 0.80)
			CharacterModelFactory._box_on_pivot(leg_pivot, &"horse_grey", Vector3(0.14, 0.80, 0.16), Vector3(side * 0.18, 0.40, end_z))
			CharacterModelFactory._box_on_pivot(leg_pivot, &"horse_dark", Vector3(0.155, 0.34, 0.175), Vector3(side * 0.18, 0.22, end_z))
			CharacterModelFactory._box_on_pivot(leg_pivot, &"steel_dark", Vector3(0.18, 0.11, 0.20), Vector3(side * 0.18, 0.055, end_z + 0.02))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.09, 0.60, 0.18), Vector3(0.0, 1.60, 0.46), Vector3(26.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.11, 0.52, 0.13), Vector3(0.0, 0.96, -0.76), Vector3(-18.0, 0.0, 0.0))
	# Blue horse blanket with gold borders, saddle and side saddle bags.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.64, 0.08, 0.66), Vector3(0.0, 1.40, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.70, 0.05, 0.72), Vector3(0.0, 1.355, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.66, 0.38, 0.07), Vector3(0.0, 1.20, 0.68))
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.62, 0.34, 0.06), Vector3(0.0, 1.20, 0.665))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"leather", Vector3(0.18, 0.34, 0.36), Vector3(side * 0.36, 1.16, -0.20))
		PlaceholderPalette.box(root, &"gold", Vector3(0.20, 0.06, 0.38), Vector3(side * 0.36, 1.34, -0.20))
		PlaceholderPalette.sphere(root, &"gold_bright", 0.04, 0.07, Vector3(side * 0.44, 1.14, -0.12))
	# Steppe rider in an olive coat with blue sash, fur-trimmed cap and soft boots.
	for side: float in [-1.0, 1.0]:
		var rider_pivot: Node3D = CharacterModelFactory._rider_pivot(root, side * 0.36, 1.47)
		CharacterModelFactory._box_on_pivot(rider_pivot, &"cloth_olive", Vector3(0.14, 0.50, 0.21), Vector3(side * 0.36, 1.22, 0.0))
		CharacterModelFactory._box_on_pivot(rider_pivot, &"leather_dark", Vector3(0.16, 0.15, 0.25), Vector3(side * 0.37, 0.92, 0.05))
	PlaceholderPalette.box(root, &"cloth_olive", Vector3(0.52, 0.52, 0.32), Vector3(0.0, 1.82, -0.02))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.54, 0.10, 0.34), Vector3(0.0, 1.62, -0.02))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.56, 0.07, 0.36), Vector3(0.0, 1.56, -0.02))
	CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-72.0, 0.0, -10.0), &"cloth_olive", &"leather_light", 0.52, 0.14, 0.36, 2.04)
	CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-62.0, 0.0, 30.0), &"cloth_olive", &"leather_light", 0.52, 0.14, 0.36, 2.04)
	CharacterModelFactory._add_head(root, 2.26)
	# Fur-trimmed pointed cap: fur band, fur ear flaps, blue crown and gold tip.
	PlaceholderPalette.cylinder(root, &"fur", 0.235, 0.245, 0.13, Vector3(0.0, 2.43, -0.01), Vector3.ZERO, 8)
	PlaceholderPalette.box(root, &"fur", Vector3(0.09, 0.26, 0.30), Vector3(-0.225, 2.32, -0.04))
	PlaceholderPalette.box(root, &"fur", Vector3(0.09, 0.26, 0.30), Vector3(0.225, 2.32, -0.04))
	PlaceholderPalette.prism(root, &"team_blue", Vector3(0.34, 0.34, 0.34), Vector3(0.0, 2.64, -0.08), Vector3(-8.0, 0.0, 0.0))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.055, 0.10, Vector3(0.0, 2.82, -0.10))
	# Recurve bow in the raised left hand, nocked arrow in the right.
	CharacterModelFactory._add_bow(root, Vector3(-0.70, 2.26, 0.26), Vector3(0.0, 26.0, -6.0), 0.86)
	var arrow := PlaceholderPalette.group(root, "Arrow", Vector3(0.40, 2.06, 0.30), Vector3(0.0, 0.0, 0.0))
	PlaceholderPalette.cylinder(arrow, &"wood_light", 0.022, 0.022, 0.86, Vector3(0.0, 0.0, 0.30), Vector3(90.0, 0.0, 0.0), 5)
	PlaceholderPalette.prism(arrow, &"steel_light", Vector3(0.08, 0.18, 0.035), Vector3(0.0, 0.0, 0.82), Vector3(90.0, 0.0, 0.0))
	PlaceholderPalette.box(arrow, &"team_blue", Vector3(0.07, 0.07, 0.14), Vector3(0.0, 0.0, -0.10))
	CharacterModelFactory._add_quiver(root, Vector3(0.28, 1.98, -0.26), Vector3(0.0, 0.0, -22.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.05, 0.05, 0.62), Vector3(-0.30, 2.10, 0.42), Vector3(14.0, 0.0, 0.0))
	return root


static func _build_pikeman() -> Node3D:
	var root := CharacterModelFactory._new_root("PikemanUnitModel")
	CharacterModelFactory._add_legs(root, &"cloth_brown", &"leather_dark", 0.86, 0.15, 0.16)
	# Quilted padded jack under a blue tabard with gold hem and emblem.
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.58, 0.60, 0.36), Vector3(0.0, 1.17, 0.0))
	for quilt_x: float in [-0.19, -0.06, 0.07, 0.20]:
		PlaceholderPalette.box(root, &"leather_light", Vector3(0.035, 0.50, 0.025), Vector3(quilt_x, 1.16, 0.185))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.38, 0.76, 0.055), Vector3(0.0, 1.00, 0.20))
	PlaceholderPalette.box(root, &"gold", Vector3(0.40, 0.075, 0.065), Vector3(0.0, 0.64, 0.20))
	PlaceholderPalette.box(root, &"gold", Vector3(0.15, 0.15, 0.07), Vector3(0.0, 1.15, 0.205), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.08, 0.08, 0.075), Vector3(0.0, 1.15, 0.21), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.62, 0.09, 0.39), Vector3(0.0, 0.88, 0.0))
	PlaceholderPalette.box(root, &"bronze", Vector3(0.11, 0.10, 0.06), Vector3(0.0, 0.88, 0.195))
	PlaceholderPalette.box(root, &"leather", Vector3(0.15, 0.20, 0.13), Vector3(0.28, 0.80, 0.06))
	# Steel shoulder plates with rivets and plate collar.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(root, &"steel_dark", 0.19, 0.30, Vector3(side * 0.43, 1.48, 0.0), Vector3.ZERO, 7, 3)
		PlaceholderPalette.box(root, &"steel_light", Vector3(0.30, 0.06, 0.34), Vector3(side * 0.43, 1.42, 0.0))
		PlaceholderPalette.sphere(root, &"gold", 0.04, 0.07, Vector3(side * 0.43, 1.60, 0.08))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.44, 0.07, 0.38), Vector3(0.0, 1.48, 0.0))
	# Kettle helm over a blue arming cap.
	CharacterModelFactory._add_head(root, 1.68)
	PlaceholderPalette.cylinder(root, &"team_blue_dark", 0.20, 0.21, 0.12, Vector3(0.0, 1.80, -0.02), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"steel_dark", 0.33, 0.42, 0.06, Vector3(0.0, 1.87, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.sphere(root, &"steel", 0.24, 0.28, Vector3(0.0, 1.95, 0.0), Vector3.ZERO, 8, 3)
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.07, 0.22, 0.40), Vector3(0.0, 2.09, -0.02))
	PlaceholderPalette.sphere(root, &"gold", 0.05, 0.09, Vector3(0.0, 2.21, 0.02))
	# Arms: forward hand on the pike, off-hand braced.
	CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-44.0, 0.0, -12.0), &"cloth_cream", &"leather_light", 0.58, 0.16, 0.40, 1.40)
	CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-20.0, 0.0, 20.0), &"cloth_cream", &"leather_light", 0.58, 0.16, 0.40, 1.40)
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.19, 0.16, 0.19), Vector3(0.38, 1.15, 0.20), Vector3(0.0, 0.0, 0.0))
	# Very long pike: ash shaft, grip wrap, socket, leaf blade and blue pennant.
	var pike := PlaceholderPalette.group(root, "Pike", Vector3(0.54, 0.0, 0.24), Vector3(0.0, 0.0, -2.5))
	PlaceholderPalette.cylinder(pike, &"wood_light", 0.034, 0.042, 3.05, Vector3(0.0, 1.525, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.cylinder(pike, &"leather_dark", 0.052, 0.052, 0.52, Vector3(0.0, 1.22, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.cylinder(pike, &"gold", 0.07, 0.052, 0.14, Vector3(0.0, 3.10, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.box(pike, &"steel_dark", Vector3(0.26, 0.05, 0.05), Vector3(0.0, 3.02, 0.0))
	PlaceholderPalette.prism(pike, &"steel_light", Vector3(0.18, 0.42, 0.065), Vector3(0.0, 3.34, 0.0))
	PlaceholderPalette.box(pike, &"steel_blued", Vector3(0.035, 0.34, 0.07), Vector3(0.0, 3.32, 0.0))
	PlaceholderPalette.box(pike, &"team_blue", Vector3(0.40, 0.24, 0.035), Vector3(0.22, 2.84, 0.0))
	PlaceholderPalette.box(pike, &"gold", Vector3(0.42, 0.05, 0.045), Vector3(0.22, 2.97, 0.0))
	PlaceholderPalette.box(pike, &"team_blue_light", Vector3(0.20, 0.10, 0.04), Vector3(0.26, 2.90, 0.005))
	PlaceholderPalette.prism(pike, &"team_blue_dark", Vector3(0.40, 0.18, 0.035), Vector3(0.22, 2.64, 0.0), Vector3(0.0, 0.0, 180.0))
	return root


static func _build_marksman() -> Node3D:
	var root := CharacterModelFactory._new_root("MarksmanUnitModel")
	CharacterModelFactory._add_legs(root, &"cloth_navy", &"leather_dark", 0.86, 0.14, 0.15)
	# Padded leather jerkin, navy tunic and long forest cloak.
	PlaceholderPalette.box(root, &"cloth_navy", Vector3(0.52, 0.58, 0.31), Vector3(0.0, 1.16, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.48, 0.36, 0.36), Vector3(0.0, 1.24, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.50, 0.07, 0.38), Vector3(0.0, 1.08, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.56, 0.09, 0.34), Vector3(0.0, 0.90, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.10, 0.09, 0.05), Vector3(0.0, 0.90, 0.185))
	PlaceholderPalette.box(root, &"leather", Vector3(0.15, 0.20, 0.13), Vector3(-0.27, 0.82, 0.10))
	PlaceholderPalette.box(root, &"forest_dark", Vector3(0.62, 1.30, 0.09), Vector3(0.0, 1.00, -0.21), Vector3(7.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.28, 1.22, 0.05), Vector3(0.0, 0.98, -0.265), Vector3(7.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"cloth_navy", Vector3(0.64, 0.14, 0.42), Vector3(0.0, 1.44, -0.02))
	# Blue cloak clasp with a gold ring on the right breast.
	PlaceholderPalette.torus(root, &"gold", 0.075, 0.11, Vector3(0.0, 1.46, 0.20), Vector3(90.0, 0.0, 0.0), 9, 4)
	PlaceholderPalette.sphere(root, &"team_blue_light", 0.075, 0.14, Vector3(0.0, 1.46, 0.20), Vector3.ZERO, 7, 3)
	# Brass pauldron on the bow shoulder with a raised ridge and rivets.
	PlaceholderPalette.sphere(root, &"bronze", 0.21, 0.32, Vector3(-0.43, 1.48, 0.0), Vector3.ZERO, 8, 3)
	PlaceholderPalette.box(root, &"gold", Vector3(0.34, 0.06, 0.36), Vector3(-0.43, 1.41, 0.0))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.07, 0.24, 0.38), Vector3(-0.43, 1.54, 0.0))
	for rivet_z: float in [-0.10, 0.10]:
		PlaceholderPalette.sphere(root, &"gold_bright", 0.035, 0.06, Vector3(-0.56, 1.48, rivet_z))
	PlaceholderPalette.sphere(root, &"leather", 0.16, 0.26, Vector3(0.42, 1.46, 0.0), Vector3.ZERO, 7, 3)
	# Hooded head, no-depth open hood with blue feather.
	CharacterModelFactory._add_head(root, 1.68)
	PlaceholderPalette.box(root, &"forest_dark", Vector3(0.42, 0.28, 0.34), Vector3(0.0, 1.84, -0.06))
	PlaceholderPalette.box(root, &"forest_dark", Vector3(0.08, 0.32, 0.34), Vector3(-0.21, 1.76, -0.04))
	PlaceholderPalette.box(root, &"forest_dark", Vector3(0.08, 0.32, 0.34), Vector3(0.21, 1.76, -0.04))
	PlaceholderPalette.prism(root, &"forest_dark", Vector3(0.26, 0.24, 0.26), Vector3(0.0, 2.10, -0.13), Vector3(-20.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.44, 0.06, 0.07), Vector3(0.0, 1.95, 0.05))
	PlaceholderPalette.prism(root, &"team_blue_light", Vector3(0.06, 0.30, 0.04), Vector3(0.20, 2.05, -0.14), Vector3(-24.0, 0.0, 20.0))
	# Arms: bow arm forward with a studded bracer, draw arm back.
	CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-52.0, 0.0, -24.0), &"cloth_navy", &"leather_light", 0.56, 0.15, 0.37, 1.38)
	CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-46.0, 0.0, 22.0), &"cloth_navy", &"leather_light", 0.56, 0.15, 0.37, 1.38)
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.19, 0.26, 0.19), Vector3(-0.42, 1.02, 0.42), Vector3(-52.0, 0.0, -24.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.21, 0.05, 0.21), Vector3(-0.40, 1.10, 0.36), Vector3(-52.0, 0.0, -24.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.19, 0.07, 0.19), Vector3(0.44, 1.13, 0.26), Vector3(-46.0, 0.0, 22.0))
	CharacterModelFactory._add_quiver(root, Vector3(0.24, 1.18, -0.30), Vector3(0.0, 0.0, -18.0))
	CharacterModelFactory._add_bow(root, Vector3(-0.72, 1.12, 0.36), Vector3(0.0, 28.0, -4.0), 1.55)
	return root


static func _build_knight() -> Node3D:
	var root := CharacterModelFactory._new_root("KnightUnitModel")
	# Armored warhorse (faces +Z): broad dark bay barrel, arched neck, chanfron plate.
	PlaceholderPalette.box(root, &"horse_dark", Vector3(0.70, 0.72, 1.62), Vector3(0.0, 1.28, 0.0))
	PlaceholderPalette.box(root, &"horse_dark", Vector3(0.40, 0.82, 0.46), Vector3(0.0, 1.70, 0.64), Vector3(25.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"horse_dark", Vector3(0.30, 0.32, 0.58), Vector3(0.0, 2.12, 0.96), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"horse_bay", Vector3(0.24, 0.22, 0.28), Vector3(0.0, 2.00, 1.21), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"steel", Vector3(0.33, 0.15, 0.50), Vector3(0.0, 2.25, 0.98), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.085, 0.15, 0.46), Vector3(0.0, 2.30, 0.99), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.prism(root, &"steel_light", Vector3(0.09, 0.24, 0.09), Vector3(0.0, 2.32, 1.30), Vector3(96.0, 0.0, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.prism(root, &"horse_dark", Vector3(0.08, 0.16, 0.07), Vector3(side * 0.10, 2.34, 0.86), Vector3(-10.0, 0.0, side * -8.0))
		PlaceholderPalette.sphere(root, &"hair_dark", 0.045, 0.07, Vector3(side * 0.15, 2.18, 1.06))
		for end_z: float in [-0.56, 0.56]:
			var leg_pivot: Node3D = CharacterModelFactory._quad_pivot(root, side * 0.22, end_z, 0.90)
			CharacterModelFactory._box_on_pivot(leg_pivot, &"horse_dark", Vector3(0.19, 0.90, 0.21), Vector3(side * 0.22, 0.45, end_z))
			CharacterModelFactory._box_on_pivot(leg_pivot, &"steel_dark", Vector3(0.205, 0.38, 0.225), Vector3(side * 0.22, 0.26, end_z))
			CharacterModelFactory._box_on_pivot(leg_pivot, &"steel", Vector3(0.23, 0.12, 0.25), Vector3(side * 0.22, 0.06, end_z + 0.02))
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
	for side: float in [-1.0, 1.0]:
		var rider_pivot: Node3D = CharacterModelFactory._rider_pivot(root, side * 0.44, 1.66)
		CharacterModelFactory._box_on_pivot(rider_pivot, &"steel_dark", Vector3(0.17, 0.56, 0.24), Vector3(side * 0.44, 1.38, 0.0))
		CharacterModelFactory._box_on_pivot(rider_pivot, &"steel", Vector3(0.19, 0.22, 0.26), Vector3(side * 0.45, 1.62, 0.0))
		CharacterModelFactory._box_on_pivot(rider_pivot, &"iron_dark", Vector3(0.18, 0.16, 0.27), Vector3(side * 0.45, 1.06, 0.05))
	# Full-plate torso with tabard, gorget and gold trim.
	PlaceholderPalette.box(root, &"steel", Vector3(0.66, 0.64, 0.40), Vector3(0.0, 2.02, -0.02))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.36, 0.74, 0.06), Vector3(0.0, 1.96, 0.19))
	PlaceholderPalette.box(root, &"gold", Vector3(0.38, 0.08, 0.07), Vector3(0.0, 1.62, 0.19))
	PlaceholderPalette.box(root, &"gold", Vector3(0.16, 0.16, 0.07), Vector3(0.0, 2.06, 0.195), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.62, 0.17, 0.46), Vector3(0.0, 1.78, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.64, 0.06, 0.48), Vector3(0.0, 1.69, -0.02))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.36, 0.14, 0.34), Vector3(0.0, 2.36, 0.0))
	# Layered pauldrons with gold rims.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(root, &"steel_light", 0.22, 0.38, Vector3(side * 0.50, 2.22, -0.02), Vector3.ZERO, 8, 3)
		PlaceholderPalette.box(root, &"gold", Vector3(0.34, 0.07, 0.38), Vector3(side * 0.50, 2.08, -0.02))
		PlaceholderPalette.sphere(root, &"gold_bright", 0.05, 0.08, Vector3(side * 0.60, 2.30, 0.08))
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.68, 1.06, 0.09), Vector3(0.0, 1.94, -0.27), Vector3(11.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.70, 0.08, 0.10), Vector3(0.0, 1.44, -0.37), Vector3(11.0, 0.0, 0.0))
	CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-46.0, 0.0, -16.0), &"steel", &"steel_dark", 0.58, 0.18, 0.46, 2.18)
	CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-42.0, 0.0, 20.0), &"steel", &"steel_dark", 0.58, 0.18, 0.46, 2.18)
	# Great helm with visor slit, gold cross ridge, brow band and tall blue plume.
	CharacterModelFactory._add_head(root, 2.56)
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


static func _build_royal_guard() -> Node3D:
	var root := CharacterModelFactory._new_root("RoyalGuardUnitModel")
	CharacterModelFactory._add_legs(root, &"steel_dark", &"iron_dark", 0.90, 0.19, 0.20)
	# Heavy half-plate torso, blue tabard, gold cross emblem and wide belt.
	PlaceholderPalette.box(root, &"steel", Vector3(0.80, 0.66, 0.46), Vector3(0.0, 1.24, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.46, 0.58, 0.06), Vector3(0.0, 1.26, 0.255))
	PlaceholderPalette.box(root, &"gold", Vector3(0.50, 0.09, 0.07), Vector3(0.0, 1.03, 0.255))
	PlaceholderPalette.box(root, &"gold", Vector3(0.13, 0.42, 0.07), Vector3(0.0, 1.28, 0.26))
	PlaceholderPalette.box(root, &"gold", Vector3(0.34, 0.13, 0.07), Vector3(0.0, 1.34, 0.26))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.15, 0.15, 0.075), Vector3(0.0, 1.28, 0.265), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.84, 0.11, 0.50), Vector3(0.0, 0.94, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.14, 0.12, 0.06), Vector3(0.0, 0.94, 0.26))
	# Armored skirt: steel tassets, blue cloth panel and gold hem.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.28, 0.34, 0.08), Vector3(side * 0.24, 0.74, 0.215))
		PlaceholderPalette.box(root, &"gold", Vector3(0.30, 0.06, 0.09), Vector3(side * 0.24, 0.90, 0.22))
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.08, 0.36, 0.40), Vector3(side * 0.40, 0.74, 0.0))
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.26, 0.44, 0.06), Vector3(0.0, 0.68, 0.22))
	PlaceholderPalette.box(root, &"gold", Vector3(0.28, 0.07, 0.07), Vector3(0.0, 0.46, 0.22))
	# Royal blue cape with gold hem and inner panel.
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.84, 1.18, 0.09), Vector3(0.0, 0.96, -0.26), Vector3(9.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.46, 1.10, 0.05), Vector3(0.0, 0.96, -0.31), Vector3(9.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.86, 0.09, 0.10), Vector3(0.0, 0.40, -0.35), Vector3(9.0, 0.0, 0.0))
	# Broad layered pauldrons with gold rims and blue enamel studs.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(root, &"steel_light", 0.24, 0.40, Vector3(side * 0.52, 1.54, 0.0), Vector3.ZERO, 8, 3)
		PlaceholderPalette.box(root, &"gold", Vector3(0.36, 0.07, 0.42), Vector3(side * 0.51, 1.40, 0.0))
		PlaceholderPalette.sphere(root, &"team_blue_light", 0.06, 0.10, Vector3(side * 0.64, 1.62, 0.08))
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.10, 0.26, 0.34), Vector3(side * 0.28, 1.72, 0.0))
	# Crested close helm: visor plate, eye slit, gold bands, blue crest fin.
	CharacterModelFactory._add_head(root, 1.80)
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.44, 0.34, 0.44), Vector3(0.0, 1.98, 0.0))
	PlaceholderPalette.box(root, &"steel", Vector3(0.30, 0.18, 0.07), Vector3(0.0, 1.98, 0.225))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.26, 0.055, 0.05), Vector3(0.0, 2.02, 0.26))
	PlaceholderPalette.box(root, &"gold", Vector3(0.46, 0.06, 0.46), Vector3(0.0, 1.84, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.07, 0.34, 0.47), Vector3(0.0, 1.98, 0.0))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.07, 0.12, Vector3(0.0, 2.16, 0.20))
	PlaceholderPalette.prism(root, &"team_blue", Vector3(0.11, 0.38, 0.48), Vector3(0.0, 2.28, -0.02))
	PlaceholderPalette.prism(root, &"team_blue_light", Vector3(0.07, 0.28, 0.32), Vector3(0.0, 2.34, -0.04))
	PlaceholderPalette.box(root, &"gold", Vector3(0.12, 0.07, 0.46), Vector3(0.0, 2.20, -0.02))
	# Arms and war sword.
	CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-32.0, 0.0, -24.0), &"steel", &"steel_dark", 0.62, 0.20, 0.47, 1.50)
	CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-42.0, 0.0, 18.0), &"steel", &"steel_dark", 0.62, 0.20, 0.47, 1.50)
	CharacterModelFactory._add_sword(root, Vector3(0.68, 0.98, 0.46), Vector3(6.0, 0.0, -6.0), 1.08, true)
	# Tower shield: blue field, gold cross and rim, light-blue lozenge, boss and rivets.
	var shield := PlaceholderPalette.group(root, "TowerShield", Vector3(-0.70, 1.02, 0.42), Vector3(0.0, -16.0, -4.0))
	PlaceholderPalette.box(shield, &"team_blue", Vector3(0.68, 0.78, 0.09), Vector3(0.0, 0.12, 0.0))
	PlaceholderPalette.prism(shield, &"team_blue", Vector3(0.68, 0.28, 0.09), Vector3(0.0, -0.41, 0.0), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.74, 0.09, 0.11), Vector3(0.0, 0.50, 0.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.09, 0.78, 0.105), Vector3(-0.33, 0.12, 0.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.09, 0.78, 0.105), Vector3(0.33, 0.12, 0.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.13, 0.64, 0.10), Vector3(0.0, 0.16, 0.005))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.58, 0.13, 0.10), Vector3(0.0, 0.26, 0.005))
	PlaceholderPalette.box(shield, &"team_blue_light", Vector3(0.38, 0.38, 0.095), Vector3(0.0, 0.24, 0.045), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.cylinder(shield, &"gold_bright", 0.115, 0.115, 0.08, Vector3(0.0, 0.24, 0.085), Vector3(90.0, 0.0, 0.0), 7)
	PlaceholderPalette.box(shield, &"team_blue_light", Vector3(0.08, 0.08, 0.10), Vector3(0.0, 0.24, 0.10))
	PlaceholderPalette.prism(shield, &"gold", Vector3(0.68, 0.28, 0.10), Vector3(0.0, -0.47, 0.0), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.prism(shield, &"team_blue", Vector3(0.62, 0.24, 0.095), Vector3(0.0, -0.43, 0.005), Vector3(0.0, 0.0, 180.0))
	for corner: Vector2 in [Vector2(-0.30, 0.46), Vector2(0.30, 0.46), Vector2(-0.30, -0.22), Vector2(0.30, -0.22)]:
		PlaceholderPalette.sphere(shield, &"gold_bright", 0.04, 0.07, Vector3(corner.x, corner.y, 0.06), Vector3.ZERO, 5, 2)
	return root


static func _build_battle_mage() -> Node3D:
	var root := CharacterModelFactory._new_root("BattleMageUnitModel")
	# Flowing royal-purple robe with gold hem and blue rune trim.
	PlaceholderPalette.cylinder(root, &"royal_purple", 0.30, 0.48, 1.05, Vector3(0.0, 0.525, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"gold", 0.482, 0.495, 0.08, Vector3(0.0, 0.05, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"cloth_navy", 0.36, 0.47, 0.30, Vector3(0.0, 0.34, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.13, 0.72, 0.05), Vector3(0.0, 0.48, 0.42), Vector3(-5.0, 0.0, 0.0))
	for rune_y: float in [0.30, 0.54]:
		PlaceholderPalette.box(root, &"rune_glow", Vector3(0.07, 0.07, 0.055), Vector3(0.0, rune_y, 0.45), Vector3(-5.0, 0.0, 45.0))
	# Robed torso, layered shoulder mantle and gold-trimmed collar.
	PlaceholderPalette.box(root, &"royal_purple", Vector3(0.54, 0.52, 0.34), Vector3(0.0, 1.18, 0.0))
	PlaceholderPalette.box(root, &"cloth_navy", Vector3(0.72, 0.20, 0.46), Vector3(0.0, 1.44, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.74, 0.06, 0.48), Vector3(0.0, 1.34, -0.02))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.30, 0.52, 0.05), Vector3(0.0, 1.16, 0.18))
	PlaceholderPalette.box(root, &"rune_glow", Vector3(0.10, 0.10, 0.06), Vector3(0.0, 1.24, 0.185), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.60, 0.10, 0.40), Vector3(0.0, 0.92, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.12, 0.11, 0.06), Vector3(0.0, 0.92, 0.20))
	# Spell book and scroll case on the belt.
	var book := PlaceholderPalette.group(root, "SpellBook", Vector3(-0.27, 0.84, 0.16), Vector3(0.0, 24.0, -8.0))
	PlaceholderPalette.box(book, &"leather", Vector3(0.24, 0.30, 0.08), Vector3.ZERO)
	PlaceholderPalette.box(book, &"cloth_cream", Vector3(0.21, 0.27, 0.09), Vector3(0.01, 0.0, 0.0))
	PlaceholderPalette.box(book, &"team_blue", Vector3(0.055, 0.30, 0.10), Vector3(-0.11, 0.0, 0.0))
	PlaceholderPalette.box(book, &"rune_glow", Vector3(0.09, 0.09, 0.10), Vector3(0.03, 0.02, 0.0), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.cylinder(root, &"cloth_cream", 0.05, 0.05, 0.34, Vector3(0.27, 0.86, 0.13), Vector3(0.0, 0.0, 20.0), 6)
	PlaceholderPalette.cylinder(root, &"leather_dark", 0.062, 0.062, 0.06, Vector3(0.33, 0.99, 0.13), Vector3(0.0, 0.0, 20.0), 6)
	PlaceholderPalette.cylinder(root, &"leather_dark", 0.062, 0.062, 0.06, Vector3(0.21, 0.72, 0.13), Vector3(0.0, 0.0, 20.0), 6)
	# Arms with wide rune-trimmed sleeves; right arm raised to the staff.
	CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-32.0, 0.0, -30.0), &"royal_purple", &"skin", 0.56, 0.17, 0.38, 1.40)
	CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-58.0, 0.0, 18.0), &"royal_purple", &"skin", 0.56, 0.17, 0.38, 1.40)
	PlaceholderPalette.box(root, &"gold", Vector3(0.22, 0.07, 0.22), Vector3(-0.44, 0.98, 0.26), Vector3(-32.0, 0.0, -30.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.22, 0.07, 0.22), Vector3(0.36, 1.14, 0.34), Vector3(-58.0, 0.0, 18.0))
	PlaceholderPalette.sphere(root, &"rune_glow", 0.075, 0.15, Vector3(-0.66, 1.10, 0.36), Vector3.ZERO, 6, 3)
	# Open pointed hood, gold circlet, glowing brow gem and white beard.
	CharacterModelFactory._add_head(root, 1.70)
	PlaceholderPalette.box(root, &"cloth_white", Vector3(0.16, 0.24, 0.09), Vector3(0.0, 1.55, 0.17))
	PlaceholderPalette.box(root, &"royal_purple", Vector3(0.42, 0.28, 0.36), Vector3(0.0, 1.87, -0.05))
	PlaceholderPalette.box(root, &"royal_purple", Vector3(0.09, 0.32, 0.34), Vector3(-0.21, 1.76, -0.03))
	PlaceholderPalette.box(root, &"royal_purple", Vector3(0.09, 0.32, 0.34), Vector3(0.21, 1.76, -0.03))
	PlaceholderPalette.prism(root, &"royal_purple", Vector3(0.30, 0.50, 0.32), Vector3(0.0, 2.22, -0.16), Vector3(-18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.44, 0.06, 0.38), Vector3(0.0, 1.79, 0.0))
	PlaceholderPalette.sphere(root, &"rune_glow", 0.055, 0.11, Vector3(0.0, 1.79, 0.20))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.075, 0.26, 0.04), Vector3(0.0, 2.14, -0.38), Vector3(-18.0, 0.0, 0.0))
	PlaceholderPalette.sphere(root, &"rune_glow", 0.04, 0.08, Vector3(0.0, 2.42, -0.50))
	# Tall staff with gold claw, glowing blue crystal, rings and floating shards.
	var staff := PlaceholderPalette.group(root, "MageStaff", Vector3(-0.62, 0.0, 0.36), Vector3(0.0, 0.0, 4.0))
	PlaceholderPalette.cylinder(staff, &"wood_dark", 0.04, 0.052, 2.12, Vector3(0.0, 1.06, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.cylinder(staff, &"gold", 0.065, 0.065, 0.07, Vector3(0.0, 0.06, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.torus(staff, &"gold", 0.045, 0.075, Vector3(0.0, 1.42, 0.0), Vector3.ZERO, 8, 4)
	PlaceholderPalette.torus(staff, &"team_blue", 0.048, 0.08, Vector3(0.0, 1.86, 0.0), Vector3.ZERO, 8, 4)
	PlaceholderPalette.cylinder(staff, &"gold", 0.10, 0.045, 0.16, Vector3(0.0, 2.18, 0.0), Vector3.ZERO, 7)
	for claw_side: float in [-1.0, 1.0]:
		PlaceholderPalette.prism(staff, &"gold_bright", Vector3(0.08, 0.30, 0.07), Vector3(claw_side * 0.12, 2.42, 0.0), Vector3(0.0, 0.0, claw_side * -24.0))
		PlaceholderPalette.sphere(staff, &"rune_glow", 0.045, 0.10, Vector3(claw_side * 0.19, 2.34, 0.06), Vector3.ZERO, 5, 2)
	PlaceholderPalette.sphere(staff, &"rune_glow", 0.115, 0.30, Vector3(0.0, 2.38, 0.0), Vector3.ZERO, 7, 3)
	PlaceholderPalette.torus(staff, &"gold", 0.13, 0.165, Vector3(0.0, 2.38, 0.0), Vector3(90.0, 0.0, 0.0), 9, 4)
	for mote: Vector3 in [Vector3(0.18, 2.62, 0.0), Vector3(-0.16, 2.20, 0.08)]:
		PlaceholderPalette.sphere(staff, &"rune_glow", 0.04, 0.08, mote, Vector3.ZERO, 5, 2)
	return root


static func _build_alchemist() -> Node3D:
	var root := CharacterModelFactory._new_root("AlchemistUnitModel")
	CharacterModelFactory._add_legs(root, &"cloth_brown", &"leather_dark", 0.82, 0.15, 0.15)
	# Navy tunic under a scorched leather apron with pockets, straps and blue collar.
	PlaceholderPalette.box(root, &"cloth_navy", Vector3(0.54, 0.56, 0.32), Vector3(0.0, 1.10, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.46, 0.92, 0.055), Vector3(0.0, 0.96, 0.185))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.10, 0.98, 0.065), Vector3(0.0, 0.96, 0.19))
	PlaceholderPalette.box(root, &"soot", Vector3(0.18, 0.15, 0.06), Vector3(0.10, 0.72, 0.195))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.24, 0.06, 0.06), Vector3(-0.10, 1.26, 0.205))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.44, 0.08, 0.34), Vector3(0.0, 1.36, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.58, 0.09, 0.36), Vector3(0.0, 0.88, 0.0))
	PlaceholderPalette.box(root, &"bronze", Vector3(0.11, 0.10, 0.06), Vector3(0.0, 0.88, 0.195))
	PlaceholderPalette.box(root, &"leather", Vector3(0.24, 0.25, 0.14), Vector3(0.27, 0.76, 0.06))
	PlaceholderPalette.box(root, &"bronze", Vector3(0.09, 0.09, 0.05), Vector3(0.27, 0.80, 0.14))
	# Bandolier of glowing vials across the chest.
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.085, 0.70, 0.045), Vector3(0.0, 1.12, 0.17), Vector3(0.0, 0.0, 36.0))
	for vial_i: int in range(3):
		var vial_mats: Array[StringName] = [&"toxic_glow", &"flame_orange", &"rune_glow"]
		var vial_pos := Vector3(-0.15 + float(vial_i) * 0.13, 1.25 - float(vial_i) * 0.13, 0.20)
		PlaceholderPalette.cylinder(root, vial_mats[vial_i], 0.038, 0.045, 0.15, vial_pos, Vector3.ZERO, 6)
		PlaceholderPalette.cylinder(root, &"leather_dark", 0.048, 0.048, 0.045, vial_pos + Vector3(0.0, 0.09, 0.0), Vector3.ZERO, 6)
	# Wild hair and round brass goggles with glowing lenses.
	CharacterModelFactory._add_head(root, 1.64)
	PlaceholderPalette.sphere(root, &"hair_brown", 0.20, 0.28, Vector3(0.0, 1.84, -0.06), Vector3.ZERO, 7, 3)
	PlaceholderPalette.prism(root, &"hair_brown", Vector3(0.12, 0.22, 0.12), Vector3(-0.14, 1.90, -0.08), Vector3(0.0, 0.0, 26.0))
	PlaceholderPalette.prism(root, &"hair_brown", Vector3(0.12, 0.20, 0.12), Vector3(0.13, 1.88, -0.10), Vector3(0.0, 0.0, -30.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.35, 0.06, 0.35), Vector3(0.0, 1.70, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.torus(root, &"bronze", 0.055, 0.09, Vector3(side * 0.085, 1.70, 0.175), Vector3(90.0, 0.0, 0.0), 9, 4)
		PlaceholderPalette.cylinder(root, &"rune_glow", 0.062, 0.062, 0.035, Vector3(side * 0.085, 1.70, 0.18), Vector3(90.0, 0.0, 0.0), 8)
	PlaceholderPalette.box(root, &"bronze", Vector3(0.06, 0.035, 0.04), Vector3(0.0, 1.70, 0.19))
	# Backpack rack: timber frame, shelf, glowing flasks, tubes and burner.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.055, 0.70, 0.055), Vector3(side * 0.17, 1.24, -0.28))
		PlaceholderPalette.box(root, &"plank", Vector3(0.055, 0.70, 0.055), Vector3(side * 0.17, 1.24, -0.42))
	PlaceholderPalette.box(root, &"wood", Vector3(0.44, 0.06, 0.20), Vector3(0.0, 1.06, -0.35))
	PlaceholderPalette.box(root, &"wood", Vector3(0.40, 0.05, 0.18), Vector3(0.0, 1.46, -0.35))
	PlaceholderPalette.sphere(root, &"toxic_glow", 0.115, 0.24, Vector3(-0.11, 1.60, -0.36), Vector3.ZERO, 7, 3)
	PlaceholderPalette.cylinder(root, &"leather_dark", 0.045, 0.055, 0.08, Vector3(-0.11, 1.74, -0.36), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(root, &"flame_orange", 0.10, 0.20, Vector3(0.12, 1.58, -0.36), Vector3.ZERO, 7, 3)
	PlaceholderPalette.cylinder(root, &"leather_dark", 0.04, 0.05, 0.07, Vector3(0.12, 1.70, -0.36), Vector3.ZERO, 6)
	PlaceholderPalette.cylinder(root, &"toxic_glow", 0.06, 0.06, 0.22, Vector3(0.10, 1.26, -0.36), Vector3.ZERO, 6)
	PlaceholderPalette.cylinder(root, &"bronze", 0.035, 0.035, 0.26, Vector3(-0.02, 1.40, -0.37), Vector3(0.0, 0.0, 62.0), 5)
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.30, 0.16, 0.20), Vector3(0.0, 1.18, -0.36))
	PlaceholderPalette.box(root, &"ember_red", Vector3(0.22, 0.05, 0.16), Vector3(0.0, 1.28, -0.36))
	PlaceholderPalette.prism(root, &"flame_orange", Vector3(0.16, 0.18, 0.14), Vector3(0.0, 1.39, -0.36))
	# Arms with big mitts; left hand holds a bubbling flask, right a brass ladle-staff.
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.055, 0.10, 0.36), Vector3(-0.21, 1.44, 0.0))
	CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-46.0, 0.0, -20.0), &"cloth_navy", &"leather_dark", 0.52, 0.19, 0.38, 1.40)
	var arm_right: Node3D = CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-30.0, 0.0, 24.0), &"cloth_navy", &"leather_dark", 0.52, 0.19, 0.38, 1.40)
	PlaceholderPalette.box(arm_right, &"team_blue", Vector3(0.22, 0.09, 0.22), Vector3(0.0, -0.26, 0.0))
	PlaceholderPalette.sphere(root, &"leather_dark", 0.13, 0.22, Vector3(-0.54, 1.04, 0.30), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"toxic_glow", 0.08, 0.16, Vector3(-0.54, 1.18, 0.34), Vector3.ZERO, 6, 3)
	PlaceholderPalette.cylinder(root, &"cloth_cream", 0.045, 0.055, 0.07, Vector3(-0.54, 1.26, 0.34), Vector3.ZERO, 6)
	var ladle := PlaceholderPalette.group(root, "LadleStaff", Vector3(0.62, 0.0, 0.34), Vector3(0.0, 0.0, -5.0))
	PlaceholderPalette.cylinder(ladle, &"wood_dark", 0.032, 0.04, 1.34, Vector3(0.0, 0.67, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.cylinder(ladle, &"bronze", 0.105, 0.06, 0.16, Vector3(0.0, 1.36, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.sphere(ladle, &"toxic_glow", 0.055, 0.10, Vector3(0.0, 1.42, 0.0), Vector3.ZERO, 5, 2)
	PlaceholderPalette.cylinder(ladle, &"gold", 0.06, 0.06, 0.06, Vector3(0.0, 1.05, 0.0), Vector3.ZERO, 6)
	return root


static func _build_trebuchet() -> Node3D:
	var root := CharacterModelFactory._new_root("TrebuchetUnitModel")
	# Timber chassis rails, cross beams and four spoked wheels with iron tyres.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.20, 0.22, 3.30), Vector3(side * 0.78, 0.50, 0.0))
		for end_z: float in [-1.12, 1.12]:
			var wheel_x: float = side * 0.99
			PlaceholderPalette.cylinder(root, &"wood_dark", 0.50, 0.50, 0.15, Vector3(wheel_x, 0.55, end_z), Vector3(0.0, 0.0, 90.0), 10)
			PlaceholderPalette.torus(root, &"iron_dark", 0.46, 0.55, Vector3(wheel_x, 0.55, end_z), Vector3(0.0, 0.0, 90.0), 10, 4)
			PlaceholderPalette.cylinder(root, &"log_end", 0.16, 0.16, 0.22, Vector3(wheel_x, 0.55, end_z), Vector3(0.0, 0.0, 90.0), 7)
			PlaceholderPalette.cylinder(root, &"gold", 0.06, 0.06, 0.26, Vector3(wheel_x, 0.55, end_z), Vector3(0.0, 0.0, 90.0), 6)
			for spoke_i: int in range(4):
				PlaceholderPalette.box(root, &"wood_light", Vector3(0.085, 0.90, 0.09), Vector3(wheel_x, 0.55, end_z), Vector3(45.0 * float(spoke_i), 0.0, 0.0))
	for beam_z: float in [-1.25, 0.0, 1.25]:
		PlaceholderPalette.box(root, &"wood", Vector3(1.96, 0.18, 0.20), Vector3(0.0, 0.50, beam_z))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.14, 0.24, 0.26), Vector3(0.84, 0.50, beam_z))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.14, 0.24, 0.26), Vector3(-0.84, 0.50, beam_z))
	# Twin A-frame supports with iron joint braces, tie beams and diagonal struts.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood", Vector3(0.16, 2.12, 0.16), Vector3(side * 0.62, 1.475, 0.375), Vector3(-27.2, 0.0, 0.0))
		PlaceholderPalette.box(root, &"wood", Vector3(0.16, 2.12, 0.16), Vector3(side * 0.62, 1.475, -0.575), Vector3(27.2, 0.0, 0.0))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.22, 0.22, 0.34), Vector3(side * 0.62, 2.40, -0.10))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.20, 0.14, 0.20), Vector3(side * 0.62, 1.03, 0.375), Vector3(-27.2, 0.0, 0.0))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.20, 0.14, 0.20), Vector3(side * 0.62, 1.03, -0.575), Vector3(27.2, 0.0, 0.0))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 1.30, 0.10), Vector3(side * 0.62, 1.30, 0.72), Vector3(-52.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"wood", Vector3(1.42, 0.12, 0.14), Vector3(0.0, 1.60, 0.28))
	PlaceholderPalette.box(root, &"wood", Vector3(1.42, 0.12, 0.14), Vector3(0.0, 1.60, -0.52))
	PlaceholderPalette.cylinder(root, &"iron_dark", 0.075, 0.075, 1.62, Vector3(0.0, 2.40, -0.10), Vector3(0.0, 0.0, 90.0), 7)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.cylinder(root, &"bronze", 0.12, 0.12, 0.08, Vector3(side * 0.84, 2.40, -0.10), Vector3(0.0, 0.0, 90.0), 7)
	# Cocked throwing arm with counterweight box, iron bands and a tip ring.
	var arm := PlaceholderPalette.group(root, "ThrowingArm", Vector3(0.0, 2.40, -0.10), Vector3(62.0, 0.0, 0.0))
	PlaceholderPalette.box(arm, &"wood_light", Vector3(0.20, 2.92, 0.20), Vector3(0.0, 0.55, 0.0))
	for band_y: float in [0.45, 1.35, 1.90]:
		PlaceholderPalette.box(arm, &"iron_dark", Vector3(0.24, 0.10, 0.24), Vector3(0.0, band_y, 0.0))
	PlaceholderPalette.torus(arm, &"iron_dark", 0.08, 0.135, Vector3(0.0, 2.02, 0.0), Vector3(90.0, 0.0, 0.0), 8, 4)
	PlaceholderPalette.box(arm, &"wood_dark", Vector3(0.16, 0.50, 0.16), Vector3(0.0, -1.02, 0.0))
	var weight := PlaceholderPalette.group(arm, "Counterweight", Vector3(0.0, -1.48, 0.0))
	PlaceholderPalette.box(weight, &"wood_dark", Vector3(0.68, 0.68, 0.68), Vector3.ZERO)
	PlaceholderPalette.box(weight, &"iron_dark", Vector3(0.72, 0.12, 0.72), Vector3(0.0, 0.20, 0.0))
	PlaceholderPalette.box(weight, &"iron_dark", Vector3(0.72, 0.12, 0.72), Vector3(0.0, -0.20, 0.0))
	PlaceholderPalette.box(weight, &"iron_dark", Vector3(0.12, 0.72, 0.72), Vector3(0.0, 0.0, 0.0))
	PlaceholderPalette.box(weight, &"wood", Vector3(0.74, 0.74, 0.12), Vector3(0.0, 0.0, 0.0))
	for stud_x: float in [-0.37, 0.37]:
		PlaceholderPalette.sphere(weight, &"gold_bright", 0.07, 0.12, Vector3(stud_x, 0.0, 0.0))
	# Sling cords, leather pouch and loaded stone at the arm tip.
	for cord_side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"rope", Vector3(0.032, 1.44, 0.032), Vector3(cord_side * 0.09, 2.44, 1.81), Vector3(-11.5, 0.0, 0.0))
	var pouch := PlaceholderPalette.group(root, "SlingPouch", Vector3(0.0, 1.72, 1.98), Vector3(16.0, 0.0, 0.0))
	PlaceholderPalette.box(pouch, &"leather", Vector3(0.28, 0.10, 0.36), Vector3.ZERO)
	PlaceholderPalette.box(pouch, &"leather_dark", Vector3(0.30, 0.06, 0.08), Vector3(0.0, 0.0, 0.16))
	PlaceholderPalette.sphere(pouch, &"rock", 0.20, 0.36, Vector3(0.0, 0.10, 0.02), Vector3.ZERO, 7, 3)
	PlaceholderPalette.sphere(pouch, &"rock_light", 0.12, 0.22, Vector3(0.05, 0.20, -0.04), Vector3.ZERO, 6, 3)
	# Winch drum with cranks and hauling rope.
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.13, 0.13, 1.40, Vector3(0.0, 0.94, -1.46), Vector3(0.0, 0.0, 90.0), 8)
	PlaceholderPalette.torus(root, &"iron_dark", 0.11, 0.16, Vector3(-0.36, 0.94, -1.46), Vector3(0.0, 0.0, 90.0), 8, 4)
	PlaceholderPalette.torus(root, &"iron_dark", 0.11, 0.16, Vector3(0.36, 0.94, -1.46), Vector3(0.0, 0.0, 90.0), 8, 4)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.07, 0.40, 0.07), Vector3(side * 0.78, 1.06, -1.46))
		PlaceholderPalette.cylinder(root, &"gold", 0.05, 0.05, 0.20, Vector3(side * 0.78, 1.28, -1.46), Vector3(0.0, 0.0, 90.0), 6)
	PlaceholderPalette.box(root, &"rope", Vector3(0.04, 1.50, 0.04), Vector3(0.50, 1.62, -1.02), Vector3(37.0, 0.0, 0.0))
	# Stone ammunition pile.
	PlaceholderPalette.sphere(root, &"rock", 0.22, 0.42, Vector3(-1.20, 0.21, 0.78), Vector3.ZERO, 7, 3)
	PlaceholderPalette.sphere(root, &"rock_light", 0.20, 0.38, Vector3(-1.50, 0.19, 0.42), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"rock_dark", 0.18, 0.34, Vector3(-0.98, 0.17, 0.50), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"rock", 0.19, 0.36, Vector3(-1.22, 0.58, 0.66), Vector3.ZERO, 6, 3)
	# Blue pennant on the right A-frame peak.
	var flag := PlaceholderPalette.group(root, "TrebuchetBanner", Vector3(0.62, 2.40, -0.10))
	PlaceholderPalette.cylinder(flag, &"wood_dark", 0.035, 0.045, 0.95, Vector3(0.0, 0.475, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(flag, &"gold_bright", 0.075, 0.14, Vector3(0.0, 1.00, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(flag, &"team_blue", Vector3(0.52, 0.38, 0.04), Vector3(0.28, 0.72, 0.0))
	PlaceholderPalette.box(flag, &"gold", Vector3(0.54, 0.06, 0.05), Vector3(0.28, 0.91, 0.0))
	PlaceholderPalette.box(flag, &"team_blue_light", Vector3(0.26, 0.12, 0.045), Vector3(0.20, 0.74, 0.005))
	PlaceholderPalette.prism(flag, &"team_blue_dark", Vector3(0.52, 0.20, 0.04), Vector3(0.28, 0.43, 0.0), Vector3(0.0, 0.0, 180.0))
	return root


static func _build_battering_ram() -> Node3D:
	var root := CharacterModelFactory._new_root("BatteringRamUnitModel")
	# Heavy timber chassis, iron-banded frame beams and four solid spoked wheels.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.22, 0.26, 3.30), Vector3(side * 0.72, 0.60, 0.0))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.26, 0.12, 0.30), Vector3(side * 0.72, 0.60, 1.30))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.26, 0.12, 0.30), Vector3(side * 0.72, 0.60, -1.30))
		for end_z: float in [-1.10, 1.10]:
			PlaceholderPalette.cylinder(root, &"wood_dark", 0.44, 0.44, 0.15, Vector3(side * 0.94, 0.44, end_z), Vector3(0.0, 0.0, 90.0), 10)
			PlaceholderPalette.torus(root, &"iron_dark", 0.40, 0.48, Vector3(side * 0.94, 0.44, end_z), Vector3(0.0, 0.0, 90.0), 10, 4)
			PlaceholderPalette.cylinder(root, &"log_end", 0.15, 0.15, 0.21, Vector3(side * 0.94, 0.44, end_z), Vector3(0.0, 0.0, 90.0), 7)
			PlaceholderPalette.cylinder(root, &"gold", 0.055, 0.055, 0.25, Vector3(side * 0.94, 0.44, end_z), Vector3(0.0, 0.0, 90.0), 6)
			for spoke_i: int in range(3):
				PlaceholderPalette.box(root, &"wood_light", Vector3(0.08, 0.78, 0.085), Vector3(side * 0.94, 0.44, end_z), Vector3(60.0 * float(spoke_i), 0.0, 0.0))
	for beam_z: float in [-1.22, 0.0, 1.22]:
		PlaceholderPalette.box(root, &"wood", Vector3(1.66, 0.18, 0.20), Vector3(0.0, 0.60, beam_z))
	# Roof posts, sloped plank roof, ridge beam and eave rails.
	for side: float in [-1.0, 1.0]:
		for post_z: float in [-0.95, 0.95]:
			PlaceholderPalette.box(root, &"wood", Vector3(0.16, 1.38, 0.16), Vector3(side * 0.60, 1.26, post_z))
			PlaceholderPalette.box(root, &"iron_dark", Vector3(0.20, 0.10, 0.20), Vector3(side * 0.60, 1.90, post_z))
		PlaceholderPalette.box(root, &"plank", Vector3(1.06, 0.10, 3.20), Vector3(side * 0.45, 2.03, 0.0), Vector3(0.0, 0.0, -side * 34.0))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 0.12, 3.26), Vector3(side * 0.88, 1.72, 0.0))
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.08, 0.07, 3.22), Vector3(side * 0.50, 1.99, 0.0), Vector3(0.0, 0.0, -side * 34.0))
		# Hides and stitched patches draped over the planks.
		PlaceholderPalette.box(root, &"fur", Vector3(0.62, 0.06, 0.72), Vector3(side * 0.47, 2.15, 0.42), Vector3(0.0, 0.0, -side * 34.0))
		PlaceholderPalette.box(root, &"fur_dark", Vector3(0.58, 0.06, 0.66), Vector3(side * 0.44, 2.11, -0.66), Vector3(0.0, 0.0, -side * 34.0))
		PlaceholderPalette.box(root, &"rope", Vector3(0.03, 0.05, 3.1), Vector3(side * 0.66, 1.88, 0.0), Vector3(0.0, 0.0, -side * 34.0))
		PlaceholderPalette.box(root, &"rope", Vector3(0.03, 0.05, 3.1), Vector3(side * 0.26, 2.21, 0.0), Vector3(0.0, 0.0, -side * 34.0))
		# Round team shields hung along the eave.
		for shield_z: float in [-0.55, 0.55]:
			PlaceholderPalette.cylinder(root, &"team_blue", 0.24, 0.24, 0.07, Vector3(side * 0.94, 1.50, shield_z), Vector3(0.0, 0.0, 90.0), 9)
			PlaceholderPalette.torus(root, &"steel_dark", 0.20, 0.25, Vector3(side * 0.97, 1.50, shield_z), Vector3(0.0, 0.0, 90.0), 9, 4)
			PlaceholderPalette.sphere(root, &"gold_bright", 0.075, 0.13, Vector3(side * 0.99, 1.50, shield_z), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.18, 0.11, 3.26), Vector3(0.0, 2.37, 0.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.22, 0.08, 0.26), Vector3(0.0, 2.38, 1.56))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.22, 0.08, 0.26), Vector3(0.0, 2.38, -1.56))
	# Suspended ram log with iron bands, rope hangers and an iron ram-head prow.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.30, 0.10, 0.14), Vector3(0.0, 1.96, 0.10))
	PlaceholderPalette.cylinder(root, &"wood", 0.17, 0.19, 2.55, Vector3(0.0, 1.05, 0.30), Vector3(90.0, 0.0, 0.0), 8)
	for band_z: float in [-0.48, 0.18, 0.84]:
		PlaceholderPalette.torus(root, &"iron_dark", 0.165, 0.225, Vector3(0.0, 1.05, band_z), Vector3(90.0, 0.0, 0.0), 9, 4)
	for hang_z: float in [-0.55, 0.75]:
		for hang_x: float in [-0.15, 0.15]:
			PlaceholderPalette.cylinder(root, &"rope", 0.03, 0.03, 0.72, Vector3(hang_x, 1.62, hang_z), Vector3(0.0, 0.0, 0.0), 5)
			PlaceholderPalette.torus(root, &"iron_dark", 0.035, 0.07, Vector3(hang_x, 1.27, hang_z), Vector3(90.0, 0.0, 0.0), 7, 4)
	PlaceholderPalette.cylinder(root, &"iron_dark", 0.25, 0.18, 0.34, Vector3(0.0, 1.05, 1.74), Vector3(90.0, 0.0, 0.0), 8)
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.38, 0.40, 0.12), Vector3(0.0, 1.05, 1.94))
	PlaceholderPalette.prism(root, &"steel", Vector3(0.32, 0.26, 0.12), Vector3(0.0, 1.05, 2.05), Vector3(90.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.42, 0.07, 0.10), Vector3(0.0, 1.05, 1.88))
	PlaceholderPalette.box(root, &"gold", Vector3(0.07, 0.42, 0.10), Vector3(0.0, 1.05, 1.88))
	for horn_side: float in [-1.0, 1.0]:
		PlaceholderPalette.torus(root, &"bronze", 0.055, 0.115, Vector3(horn_side * 0.24, 1.28, 1.82), Vector3(0.0, 0.0, 90.0), 8, 4)
		PlaceholderPalette.sphere(root, &"flame_orange", 0.035, 0.06, Vector3(horn_side * 0.14, 1.16, 1.91))
	# Blue banner on the rear roof corner.
	var flag := PlaceholderPalette.group(root, "RamBanner", Vector3(0.52, 2.26, -1.42))
	PlaceholderPalette.cylinder(flag, &"wood_dark", 0.035, 0.045, 0.90, Vector3(0.0, 0.45, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(flag, &"gold_bright", 0.065, 0.12, Vector3(0.0, 0.93, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(flag, &"team_blue", Vector3(0.46, 0.32, 0.04), Vector3(0.25, 0.68, 0.0))
	PlaceholderPalette.box(flag, &"gold", Vector3(0.48, 0.055, 0.05), Vector3(0.25, 0.85, 0.0))
	PlaceholderPalette.box(flag, &"team_blue_light", Vector3(0.20, 0.10, 0.045), Vector3(0.18, 0.70, 0.005))
	PlaceholderPalette.prism(flag, &"team_blue_dark", Vector3(0.46, 0.18, 0.04), Vector3(0.25, 0.43, 0.0), Vector3(0.0, 0.0, 180.0))
	return root


static func _build_fire_thrower() -> Node3D:
	var root := CharacterModelFactory._new_root("FireThrowerUnitModel")
	CharacterModelFactory._add_legs(root, &"leather_dark", &"iron_dark", 0.84, 0.16, 0.17)
	# Scorched leather heat apron over a tunic, with bronze rivets and blue collar.
	PlaceholderPalette.box(root, &"leather", Vector3(0.60, 0.58, 0.36), Vector3(0.0, 1.16, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.48, 0.88, 0.055), Vector3(0.0, 0.96, 0.19))
	PlaceholderPalette.box(root, &"soot", Vector3(0.20, 0.18, 0.065), Vector3(-0.08, 0.74, 0.198))
	PlaceholderPalette.box(root, &"soot", Vector3(0.13, 0.12, 0.065), Vector3(0.12, 1.08, 0.198))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.46, 0.09, 0.34), Vector3(0.0, 1.37, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.62, 0.09, 0.40), Vector3(0.0, 0.88, 0.0))
	PlaceholderPalette.box(root, &"bronze", Vector3(0.12, 0.11, 0.06), Vector3(0.0, 0.88, 0.195))
	for rivet: Vector2 in [Vector2(-0.20, 1.30), Vector2(0.20, 1.30), Vector2(-0.20, 0.94), Vector2(0.20, 0.94)]:
		PlaceholderPalette.sphere(root, &"bronze", 0.035, 0.06, Vector3(rivet.x, rivet.y, 0.22), Vector3.ZERO, 5, 2)
	# Backpack pump: twin brass oil tanks, iron cradle, gauge, blue bands and lit cauldron.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.cylinder(root, &"bronze", 0.14, 0.14, 0.64, Vector3(side * 0.20, 1.34, -0.32), Vector3.ZERO, 8)
		PlaceholderPalette.cylinder(root, &"gold", 0.06, 0.075, 0.09, Vector3(side * 0.20, 1.70, -0.32), Vector3.ZERO, 7)
		PlaceholderPalette.torus(root, &"iron_dark", 0.135, 0.185, Vector3(side * 0.20, 1.14, -0.32), Vector3.ZERO, 9, 4)
		PlaceholderPalette.torus(root, &"iron_dark", 0.135, 0.185, Vector3(side * 0.20, 1.54, -0.32), Vector3.ZERO, 9, 4)
		PlaceholderPalette.torus(root, &"team_blue", 0.14, 0.17, Vector3(side * 0.20, 1.34, -0.32), Vector3.ZERO, 9, 4)
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.58, 0.12, 0.32), Vector3(0.0, 0.98, -0.32))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.06, 0.56, 0.34), Vector3(-0.22, 1.24, 0.0), Vector3(0.0, 0.0, 8.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.06, 0.56, 0.34), Vector3(0.22, 1.24, 0.0), Vector3(0.0, 0.0, -8.0))
	PlaceholderPalette.cylinder(root, &"cloth_cream", 0.075, 0.075, 0.035, Vector3(0.20, 1.50, -0.465), Vector3(90.0, 0.0, 0.0), 9)
	PlaceholderPalette.torus(root, &"bronze", 0.065, 0.095, Vector3(0.20, 1.50, -0.48), Vector3(90.0, 0.0, 0.0), 9, 4)
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.05, 0.13, 0.03), Vector3(0.22, 1.52, -0.49), Vector3(0.0, 0.0, -24.0))
	PlaceholderPalette.cylinder(root, &"iron_dark", 0.18, 0.13, 0.22, Vector3(0.0, 1.78, -0.34), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"ember_red", 0.15, 0.15, 0.05, Vector3(0.0, 1.90, -0.34), Vector3.ZERO, 8)
	PlaceholderPalette.prism(root, &"flame_orange", Vector3(0.18, 0.22, 0.16), Vector3(0.0, 2.02, -0.34))
	PlaceholderPalette.prism(root, &"flame_yellow", Vector3(0.10, 0.16, 0.09), Vector3(0.02, 2.06, -0.33), Vector3(0.0, 22.0, 0.0))
	# Feed pipe from the tanks to the nozzle.
	PlaceholderPalette.box(root, &"bronze", Vector3(0.06, 0.06, 0.36), Vector3(0.26, 1.12, -0.02))
	PlaceholderPalette.box(root, &"bronze", Vector3(0.06, 0.06, 0.34), Vector3(0.28, 1.17, 0.26), Vector3(-18.0, 0.0, 0.0))
	PlaceholderPalette.torus(root, &"iron_dark", 0.04, 0.075, Vector3(0.26, 1.12, 0.16), Vector3(0.0, 90.0, 0.0), 8, 4)
	# Big-mittened arms gripping the brass nozzle pipe.
	CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-62.0, 0.0, -28.0), &"leather", &"leather_dark", 0.52, 0.19, 0.40, 1.40)
	var arm_right: Node3D = CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-56.0, 0.0, 26.0), &"leather", &"leather_dark", 0.52, 0.19, 0.40, 1.40)
	PlaceholderPalette.box(arm_right, &"team_blue", Vector3(0.22, 0.09, 0.22), Vector3(0.0, -0.26, 0.0))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.34, 0.10, 0.40), Vector3(0.42, 1.50, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.36, 0.05, 0.42), Vector3(0.42, 1.44, 0.0))
	var nozzle := PlaceholderPalette.group(root, "Nozzle", Vector3(0.30, 1.20, 0.24), Vector3(6.0, 0.0, -4.0))
	PlaceholderPalette.cylinder(nozzle, &"bronze", 0.055, 0.068, 1.06, Vector3(0.0, 0.02, 0.46), Vector3(90.0, 0.0, 0.0), 8)
	for ring_z: float in [0.10, 0.56]:
		PlaceholderPalette.torus(nozzle, &"gold", 0.055, 0.09, Vector3(0.0, 0.02, ring_z), Vector3(90.0, 0.0, 0.0), 9, 4)
	PlaceholderPalette.cylinder(nozzle, &"bronze", 0.11, 0.065, 0.16, Vector3(0.0, 0.02, 0.99), Vector3(90.0, 0.0, 0.0), 8)
	PlaceholderPalette.torus(nozzle, &"iron_dark", 0.095, 0.125, Vector3(0.0, 0.02, 1.07), Vector3(90.0, 0.0, 0.0), 9, 4)
	PlaceholderPalette.cylinder(nozzle, &"iron_dark", 0.06, 0.045, 0.11, Vector3(0.0, -0.11, 1.02), Vector3.ZERO, 6)
	PlaceholderPalette.cylinder(nozzle, &"ember_red", 0.05, 0.05, 0.04, Vector3(0.0, -0.05, 1.02), Vector3.ZERO, 6)
	PlaceholderPalette.prism(nozzle, &"flame_orange", Vector3(0.10, 0.16, 0.10), Vector3(0.0, 0.04, 1.04))
	PlaceholderPalette.prism(nozzle, &"flame_yellow", Vector3(0.06, 0.11, 0.06), Vector3(0.01, 0.07, 1.05), Vector3(0.0, 20.0, 0.0))
	# Hooded head with brass goggles, soot lenses and leather face scarf.
	CharacterModelFactory._add_head(root, 1.66)
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.35, 0.14, 0.35), Vector3(0.0, 1.58, 0.01))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.40, 0.26, 0.38), Vector3(0.0, 1.84, -0.04))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.08, 0.30, 0.34), Vector3(-0.20, 1.74, -0.03))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.08, 0.30, 0.34), Vector3(0.20, 1.74, -0.03))
	PlaceholderPalette.prism(root, &"leather", Vector3(0.24, 0.18, 0.24), Vector3(0.0, 2.02, -0.12), Vector3(-22.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.35, 0.06, 0.35), Vector3(0.0, 1.71, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.torus(root, &"bronze", 0.05, 0.085, Vector3(side * 0.085, 1.71, 0.175), Vector3(90.0, 0.0, 0.0), 9, 4)
		PlaceholderPalette.cylinder(root, &"soot", 0.06, 0.06, 0.035, Vector3(side * 0.085, 1.71, 0.18), Vector3(90.0, 0.0, 0.0), 8)
	PlaceholderPalette.box(root, &"bronze", Vector3(0.06, 0.035, 0.04), Vector3(0.0, 1.71, 0.19))
	return root


static func _build_paladin() -> Node3D:
	var root := CharacterModelFactory._new_root("PaladinUnitModel")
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
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.prism(root, &"horse_white", Vector3(0.08, 0.16, 0.07), Vector3(side * 0.10, 2.44, 0.90), Vector3(-10.0, 0.0, side * -8.0))
		PlaceholderPalette.sphere(root, &"hair_dark", 0.05, 0.08, Vector3(side * 0.16, 2.28, 1.10))
		for end_z: float in [-0.58, 0.58]:
			var leg_pivot: Node3D = CharacterModelFactory._quad_pivot(root, side * 0.24, end_z, 0.94)
			CharacterModelFactory._box_on_pivot(leg_pivot, &"horse_white", Vector3(0.20, 0.94, 0.22), Vector3(side * 0.24, 0.47, end_z))
			CharacterModelFactory._box_on_pivot(leg_pivot, &"horse_grey", Vector3(0.21, 0.42, 0.23), Vector3(side * 0.24, 0.25, end_z))
			CharacterModelFactory._box_on_pivot(leg_pivot, &"steel_dark", Vector3(0.24, 0.12, 0.26), Vector3(side * 0.24, 0.06, end_z + 0.02))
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
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"gold", Vector3(0.14, 0.52, 0.66), Vector3(side * 0.47, 1.44, -0.02), Vector3(0.0, 0.0, side * -8.0))
	# Rider: gilded plate legs, tabard, fauld, gorget and layered pauldrons.
	for side: float in [-1.0, 1.0]:
		var rider_pivot: Node3D = CharacterModelFactory._rider_pivot(root, side * 0.47, 1.72)
		CharacterModelFactory._box_on_pivot(rider_pivot, &"steel_dark", Vector3(0.18, 0.60, 0.26), Vector3(side * 0.47, 1.42, 0.0))
		CharacterModelFactory._box_on_pivot(rider_pivot, &"steel", Vector3(0.20, 0.24, 0.28), Vector3(side * 0.48, 1.68, 0.0))
		CharacterModelFactory._box_on_pivot(rider_pivot, &"gold", Vector3(0.21, 0.07, 0.29), Vector3(side * 0.48, 1.56, 0.0))
		CharacterModelFactory._box_on_pivot(rider_pivot, &"iron_dark", Vector3(0.19, 0.16, 0.28), Vector3(side * 0.48, 1.08, 0.05))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.68, 0.66, 0.42), Vector3(0.0, 2.06, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.40, 0.10, 0.44), Vector3(0.0, 2.30, -0.02))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.38, 0.78, 0.06), Vector3(0.0, 1.98, 0.195))
	PlaceholderPalette.box(root, &"gold", Vector3(0.40, 0.08, 0.07), Vector3(0.0, 1.62, 0.195))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.16, 0.16, 0.075), Vector3(0.0, 2.08, 0.20), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.64, 0.17, 0.48), Vector3(0.0, 1.82, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.66, 0.065, 0.50), Vector3(0.0, 1.72, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.38, 0.14, 0.36), Vector3(0.0, 2.40, 0.0))
	for side: float in [-1.0, 1.0]:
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
	CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-46.0, 0.0, -16.0), &"steel_light", &"steel_dark", 0.58, 0.18, 0.48, 2.30)
	CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-42.0, 0.0, 22.0), &"steel_light", &"steel_dark", 0.58, 0.18, 0.48, 2.30)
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
	CharacterModelFactory._add_head(root, 2.68)
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.46, 0.38, 0.46), Vector3(0.0, 2.86, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.48, 0.07, 0.48), Vector3(0.0, 2.70, -0.02))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.34, 0.07, 0.05), Vector3(0.0, 2.88, 0.215))
	PlaceholderPalette.box(root, &"gold", Vector3(0.075, 0.30, 0.06), Vector3(0.0, 2.88, 0.22))
	PlaceholderPalette.box(root, &"gold", Vector3(0.28, 0.07, 0.06), Vector3(0.0, 2.94, 0.22))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.065, 0.12, Vector3(0.0, 3.06, 0.0))
	PlaceholderPalette.prism(root, &"team_blue_light", Vector3(0.09, 0.26, 0.30), Vector3(0.0, 3.12, -0.08))
	PlaceholderPalette.torus(root, &"holy_glow", 0.22, 0.28, Vector3(0.0, 3.16, -0.22), Vector3(90.0, 0.0, 0.0), 14, 4)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.045, 0.08, Vector3(0.0, 3.46, -0.22))
	for wing_side: float in [-1.0, 1.0]:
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


static func _build_champion() -> Node3D:
	var root := CharacterModelFactory._new_root("ChampionUnitModel")
	CharacterModelFactory._add_legs(root, &"steel_dark", &"iron_dark", 0.94, 0.21, 0.22)
	# Towering torso: steel cuirass, gilded filigree chest plate, blue tabard and belt.
	PlaceholderPalette.box(root, &"steel", Vector3(0.90, 0.72, 0.50), Vector3(0.0, 1.32, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.44, 0.86, 0.055), Vector3(0.0, 1.10, 0.265))
	PlaceholderPalette.box(root, &"gold", Vector3(0.46, 0.08, 0.065), Vector3(0.0, 0.66, 0.265))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.56, 0.38, 0.07), Vector3(0.0, 1.48, 0.265))
	PlaceholderPalette.box(root, &"gold", Vector3(0.08, 0.34, 0.08), Vector3(0.0, 1.48, 0.30))
	PlaceholderPalette.box(root, &"gold", Vector3(0.38, 0.07, 0.08), Vector3(0.0, 1.50, 0.30))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.15, 0.15, 0.085), Vector3(0.0, 1.48, 0.305), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.075, 0.075, 0.09), Vector3(0.0, 1.48, 0.31), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.94, 0.12, 0.56), Vector3(0.0, 1.00, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.18, 0.17, 0.06), Vector3(0.0, 1.00, 0.29))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.09, 0.09, 0.065), Vector3(0.0, 1.00, 0.30), Vector3(0.0, 0.0, 45.0))
	# Armored skirt: tassets, crimson cloth panel with gold hem and hip plates.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.30, 0.36, 0.08), Vector3(side * 0.27, 0.74, 0.225))
		PlaceholderPalette.box(root, &"gold", Vector3(0.32, 0.06, 0.09), Vector3(side * 0.27, 0.90, 0.23))
		PlaceholderPalette.sphere(root, &"gold_bright", 0.04, 0.07, Vector3(side * 0.27, 0.72, 0.27), Vector3.ZERO, 5, 2)
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.08, 0.40, 0.44), Vector3(side * 0.45, 0.72, 0.0))
		PlaceholderPalette.box(root, &"gold", Vector3(0.09, 0.06, 0.46), Vector3(side * 0.45, 0.90, 0.0))
	PlaceholderPalette.box(root, &"crimson", Vector3(0.30, 0.46, 0.06), Vector3(0.0, 0.68, 0.23))
	PlaceholderPalette.box(root, &"gold", Vector3(0.32, 0.07, 0.07), Vector3(0.0, 0.45, 0.23))
	# Trophy chain of gold links and a bone fang hanging at the left hip.
	for link_i: int in range(4):
		PlaceholderPalette.sphere(root, &"gold", 0.045, 0.08, Vector3(-0.42 - float(link_i) * 0.025, 0.92 - float(link_i) * 0.10, 0.24 - float(link_i) * 0.01), Vector3.ZERO, 5, 2)
	PlaceholderPalette.prism(root, &"bone", Vector3(0.06, 0.18, 0.05), Vector3(-0.50, 0.48, 0.20), Vector3(0.0, 0.0, 160.0))
	# Layered pauldrons with gold rims, spikes and blue enamel inlays.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(root, &"steel_light", 0.28, 0.44, Vector3(side * 0.60, 1.68, 0.0), Vector3.ZERO, 8, 3)
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.46, 0.15, 0.52), Vector3(side * 0.59, 1.50, 0.0))
		PlaceholderPalette.box(root, &"gold", Vector3(0.48, 0.065, 0.54), Vector3(side * 0.59, 1.41, 0.0))
		PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.075, 0.20, 0.30), Vector3(side * 0.75, 1.66, 0.0))
		PlaceholderPalette.prism(root, &"gold_bright", Vector3(0.11, 0.28, 0.11), Vector3(side * 0.74, 1.88, 0.0), Vector3(0.0, 0.0, side * -26.0))
		PlaceholderPalette.sphere(root, &"gold", 0.045, 0.08, Vector3(side * 0.52, 1.86, 0.12))
	# Lion-blue cape with gold border and gilded spine panel.
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.94, 1.28, 0.09), Vector3(0.0, 1.06, -0.31), Vector3(10.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.50, 1.20, 0.05), Vector3(0.0, 1.06, -0.36), Vector3(10.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.96, 0.09, 0.10), Vector3(0.0, 0.48, -0.41), Vector3(10.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.07, 1.24, 0.10), Vector3(-0.43, 1.06, -0.36), Vector3(10.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.07, 1.24, 0.10), Vector3(0.43, 1.06, -0.36), Vector3(10.0, 0.0, 0.0))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.14, 0.24, Vector3(0.0, 1.36, -0.40), Vector3.ZERO, 6, 3)
	# Arms, horned winged helm and massive greatsword.
	CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-32.0, 0.0, -28.0), &"steel", &"steel_dark", 0.66, 0.22, 0.55, 1.62)
	CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-46.0, 0.0, 16.0), &"steel", &"steel_dark", 0.66, 0.22, 0.55, 1.62)
	for arm_side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"gold", Vector3(0.24, 0.07, 0.24), Vector3(arm_side * 0.62, 1.16, 0.24 if arm_side > 0.0 else 0.30), Vector3(-46.0 if arm_side > 0.0 else -32.0, 0.0, arm_side * 16.0 if arm_side > 0.0 else arm_side * 28.0))
	CharacterModelFactory._add_head(root, 1.96)
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.48, 0.36, 0.46), Vector3(0.0, 2.13, 0.0))
	PlaceholderPalette.box(root, &"steel", Vector3(0.32, 0.24, 0.07), Vector3(0.0, 2.11, 0.24))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.28, 0.055, 0.05), Vector3(0.0, 2.18, 0.275))
	PlaceholderPalette.box(root, &"gold", Vector3(0.50, 0.07, 0.48), Vector3(0.0, 1.98, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.07, 0.34, 0.06), Vector3(0.0, 2.13, 0.27))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.cylinder(root, &"gold", 0.085, 0.095, 0.07, Vector3(side * 0.27, 2.27, 0.0), Vector3(0.0, 0.0, side * -50.0), 6)
		PlaceholderPalette.prism(root, &"bone", Vector3(0.11, 0.34, 0.11), Vector3(side * 0.38, 2.35, 0.0), Vector3(0.0, 0.0, side * -50.0))
		PlaceholderPalette.prism(root, &"bone", Vector3(0.085, 0.30, 0.085), Vector3(side * 0.56, 2.50, 0.0), Vector3(0.0, 0.0, side * -10.0))
		PlaceholderPalette.box(root, &"gold_bright", Vector3(0.10, 0.07, 0.10), Vector3(side * 0.51, 2.42, 0.0))
	PlaceholderPalette.prism(root, &"team_blue", Vector3(0.10, 0.30, 0.34), Vector3(0.0, 2.44, -0.06))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.055, 0.10, Vector3(0.0, 2.62, -0.06))
	var sword := PlaceholderPalette.group(root, "Greatsword", Vector3(0.76, 0.86, 0.48), Vector3(6.0, 0.0, -6.0))
	PlaceholderPalette.box(sword, &"leather_dark", Vector3(0.09, 0.34, 0.09), Vector3.ZERO)
	PlaceholderPalette.sphere(sword, &"gold_bright", 0.085, 0.16, Vector3(0.0, -0.24, 0.0))
	PlaceholderPalette.box(sword, &"gold", Vector3(0.46, 0.09, 0.12), Vector3(0.0, 0.20, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(sword, &"bronze", Vector3(0.11, 0.12, 0.13), Vector3(side * 0.26, 0.20, 0.0))
		PlaceholderPalette.sphere(sword, &"team_blue_light", 0.045, 0.08, Vector3(side * 0.10, 0.20, 0.075))
	PlaceholderPalette.box(sword, &"steel_light", Vector3(0.24, 1.24, 0.06), Vector3(0.0, 0.86, 0.0))
	PlaceholderPalette.box(sword, &"steel_dark", Vector3(0.065, 1.12, 0.065), Vector3(0.0, 0.84, 0.0))
	PlaceholderPalette.box(sword, &"gold", Vector3(0.26, 0.06, 0.07), Vector3(0.0, 0.38, 0.0))
	PlaceholderPalette.prism(sword, &"steel_light", Vector3(0.24, 0.32, 0.06), Vector3(0.0, 1.64, 0.0))
	return root
