class_name Wave2CharacterFactory
extends RefCounted
## Builds the 15 roster wave-2 unit models (Feudal / Castle / Imperial).
##
## Node3D / MeshInstance3D primitives only, cached PlaceholderPalette materials,
## feet on y = 0, front +Z, deterministic, team-blue palette accents.

const INFANTRY_KEYS: Array[StringName] = [
	&"unit.hunter", &"unit.axeman", &"unit.assassin", &"unit.foot_knight",
	&"unit.legionnaire", &"unit.monk", &"unit.war_priest", &"unit.warlord",
]
const CAVALRY_KEYS: Array[StringName] = [
	&"unit.outrider", &"unit.templar", &"unit.cataphract", &"unit.dragoon",
]
const SPECIAL_KEYS: Array[StringName] = [
	&"unit.scorpion", &"unit.bombard", &"unit.archmage",
]


static func build(key: StringName) -> Node3D:
	if INFANTRY_KEYS.has(key):
		return Wave2InfantryFactory.build(key)
	if CAVALRY_KEYS.has(key):
		return Wave2CavalryFactory.build(key)
	if SPECIAL_KEYS.has(key):
		return Wave2SiegeFactory.build(key)
	push_warning("Wave2CharacterFactory: unknown wave-2 character key '%s'." % String(key))
	return null


## Heavy warhorse: saddle ~1.68, ears ~2.43. 25 meshes.
static func _add_heavy_horse(root: Node3D, body_mat: StringName, mane_mat: StringName, hoof_mat: StringName = &"leather_dark") -> void:
	PlaceholderPalette.box(root, body_mat, Vector3(0.70, 0.72, 1.62), Vector3(0.0, 1.28, 0.0))
	PlaceholderPalette.box(root, body_mat, Vector3(0.62, 0.50, 0.46), Vector3(0.0, 1.34, 0.72))
	PlaceholderPalette.box(root, body_mat, Vector3(0.64, 0.54, 0.46), Vector3(0.0, 1.36, -0.72))
	PlaceholderPalette.box(root, body_mat, Vector3(0.40, 0.82, 0.46), Vector3(0.0, 1.70, 0.64), Vector3(25.0, 0.0, 0.0))
	PlaceholderPalette.box(root, body_mat, Vector3(0.30, 0.32, 0.58), Vector3(0.0, 2.12, 0.96), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, body_mat, Vector3(0.24, 0.22, 0.28), Vector3(0.0, 1.99, 1.20), Vector3(18.0, 0.0, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.prism(root, body_mat, Vector3(0.10, 0.18, 0.08), Vector3(side * 0.11, 2.34, 0.86), Vector3(-10.0, 0.0, side * -8.0))
		PlaceholderPalette.sphere(root, &"hair_dark", 0.045, 0.07, Vector3(side * 0.155, 2.17, 1.06))
		for end_z: float in [-0.56, 0.56]:
			var leg_pivot: Node3D = CharacterModelFactory._quad_pivot(root, side * 0.22, end_z, 0.90)
			CharacterModelFactory._box_on_pivot(leg_pivot, body_mat, Vector3(0.19, 0.62, 0.21), Vector3(side * 0.22, 0.62, end_z))
			CharacterModelFactory._box_on_pivot(leg_pivot, &"leather_dark", Vector3(0.17, 0.30, 0.19), Vector3(side * 0.22, 0.24, end_z))
			CharacterModelFactory._box_on_pivot(leg_pivot, hoof_mat, Vector3(0.22, 0.12, 0.25), Vector3(side * 0.22, 0.06, end_z + 0.02))
	PlaceholderPalette.box(root, mane_mat, Vector3(0.12, 0.72, 0.24), Vector3(0.0, 1.88, 0.54), Vector3(25.0, 0.0, 0.0))
	PlaceholderPalette.box(root, mane_mat, Vector3(0.30, 0.16, 0.14), Vector3(0.0, 2.28, 0.86), Vector3(10.0, 0.0, 0.0))
	PlaceholderPalette.box(root, mane_mat, Vector3(0.14, 0.66, 0.16), Vector3(0.0, 1.12, -0.90), Vector3(-18.0, 0.0, 0.0))
	PlaceholderPalette.sphere(root, mane_mat, 0.10, 0.20, Vector3(0.0, 0.78, -0.98), Vector3.ZERO, 6, 3)


## Light fast horse: saddle ~1.48, ears ~2.10. 25 meshes.
static func _add_light_horse(root: Node3D, body_mat: StringName, mane_mat: StringName) -> void:
	PlaceholderPalette.box(root, body_mat, Vector3(0.58, 0.58, 1.46), Vector3(0.0, 1.16, 0.0))
	PlaceholderPalette.box(root, body_mat, Vector3(0.52, 0.42, 0.40), Vector3(0.0, 1.22, 0.64))
	PlaceholderPalette.box(root, body_mat, Vector3(0.54, 0.46, 0.40), Vector3(0.0, 1.24, -0.64))
	PlaceholderPalette.box(root, body_mat, Vector3(0.32, 0.72, 0.38), Vector3(0.0, 1.52, 0.54), Vector3(28.0, 0.0, 0.0))
	PlaceholderPalette.box(root, body_mat, Vector3(0.25, 0.27, 0.50), Vector3(0.0, 1.88, 0.84), Vector3(16.0, 0.0, 0.0))
	PlaceholderPalette.box(root, body_mat, Vector3(0.20, 0.19, 0.24), Vector3(0.0, 1.77, 1.06), Vector3(16.0, 0.0, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.prism(root, body_mat, Vector3(0.085, 0.16, 0.07), Vector3(side * 0.09, 2.05, 0.76), Vector3(-10.0, 0.0, side * -8.0))
		PlaceholderPalette.sphere(root, &"hair_dark", 0.04, 0.06, Vector3(side * 0.13, 1.91, 0.92))
		for end_z: float in [-0.48, 0.48]:
			var leg_pivot: Node3D = CharacterModelFactory._quad_pivot(root, side * 0.19, end_z, 0.86)
			CharacterModelFactory._box_on_pivot(leg_pivot, body_mat, Vector3(0.15, 0.58, 0.17), Vector3(side * 0.19, 0.56, end_z))
			CharacterModelFactory._box_on_pivot(leg_pivot, &"leather_dark", Vector3(0.14, 0.26, 0.15), Vector3(side * 0.19, 0.22, end_z))
			CharacterModelFactory._box_on_pivot(leg_pivot, &"leather_dark", Vector3(0.18, 0.10, 0.20), Vector3(side * 0.19, 0.05, end_z + 0.02))
	PlaceholderPalette.box(root, mane_mat, Vector3(0.10, 0.62, 0.20), Vector3(0.0, 1.66, 0.46), Vector3(28.0, 0.0, 0.0))
	PlaceholderPalette.box(root, mane_mat, Vector3(0.24, 0.13, 0.12), Vector3(0.0, 2.02, 0.74), Vector3(10.0, 0.0, 0.0))
	PlaceholderPalette.box(root, mane_mat, Vector3(0.12, 0.58, 0.14), Vector3(0.0, 1.02, -0.82), Vector3(-18.0, 0.0, 0.0))
	PlaceholderPalette.sphere(root, mane_mat, 0.085, 0.17, Vector3(0.0, 0.72, -0.90), Vector3.ZERO, 6, 3)


## Hanging back cape with a trim hem and inner fold.
static func _add_cape(root: Node3D, node_name: String, pos: Vector3, width: float, height: float, mat: StringName, trim_mat: StringName, tilt: float = 9.0) -> Node3D:
	var cape := PlaceholderPalette.group(root, node_name, pos, Vector3(tilt, 0.0, 0.0))
	PlaceholderPalette.box(cape, mat, Vector3(width, height, 0.08), Vector3(0.0, -height * 0.5, 0.0))
	PlaceholderPalette.box(cape, trim_mat, Vector3(width * 1.04, 0.09, 0.09), Vector3(0.0, -height + 0.03, 0.0))
	var fold_mat: StringName = &"team_blue_dark" if mat != &"team_blue_dark" else &"team_blue"
	PlaceholderPalette.box(cape, fold_mat, Vector3(width * 0.46, height * 0.88, 0.045), Vector3(width * 0.16, -height * 0.52, -0.055))
	return cape


## Round shield facing +Z with rim, boss, cross emblem and four rivets.
static func _add_round_shield(root: Node3D, node_name: String, pos: Vector3, rot_deg: Vector3, radius: float, field_mat: StringName, rim_mat: StringName, boss_mat: StringName, emblem_mat: StringName) -> Node3D:
	var shield := PlaceholderPalette.group(root, node_name, pos, rot_deg)
	PlaceholderPalette.cylinder(shield, field_mat, radius, radius, 0.08, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 12)
	PlaceholderPalette.torus(shield, rim_mat, radius - 0.025, radius + 0.035, Vector3(0.0, 0.0, 0.035), Vector3(90.0, 0.0, 0.0), 12, 4)
	PlaceholderPalette.sphere(shield, boss_mat, radius * 0.32, radius * 0.46, Vector3(0.0, 0.0, 0.095), Vector3.ZERO, 7, 3)
	PlaceholderPalette.box(shield, emblem_mat, Vector3(radius * 0.86, radius * 0.15, 0.03), Vector3(0.0, 0.0, 0.075))
	PlaceholderPalette.box(shield, emblem_mat, Vector3(radius * 0.15, radius * 0.86, 0.03), Vector3(0.0, 0.0, 0.075))
	for rivet: Vector2 in [Vector2(-0.68, 0.68), Vector2(0.68, 0.68), Vector2(-0.68, -0.68), Vector2(0.68, -0.68)]:
		PlaceholderPalette.sphere(shield, &"gold_bright", radius * 0.09, radius * 0.16, Vector3(rivet.x * radius, rivet.y * radius, 0.07), Vector3.ZERO, 5, 2)
	return shield


## Rider legs straddling a saddle: thigh/chausse, hip skirt and stirruped boot.
static func _add_rider_legs(root: Node3D, leg_mat: StringName, boot_mat: StringName, x: float = 0.44, y: float = 1.38, length: float = 0.56) -> void:
	for side: float in [-1.0, 1.0]:
		var rider_pivot: Node3D = CharacterModelFactory._rider_pivot(root, side * x, y + length * 0.5)
		CharacterModelFactory._box_on_pivot(rider_pivot, leg_mat, Vector3(0.17, length, 0.25), Vector3(side * x, y, 0.0))
		CharacterModelFactory._box_on_pivot(rider_pivot, boot_mat, Vector3(0.19, 0.17, 0.29), Vector3(side * x, y - length * 0.5, 0.04))
		CharacterModelFactory._box_on_pivot(rider_pivot, &"gold" if boot_mat == &"steel_dark" else &"leather_light", Vector3(0.20, 0.06, 0.26), Vector3(side * x, y + length * 0.36, 0.0))


## Pennant pole with a blue flag, highlight stripe and gold finial.
static func _add_pennant(root: Node3D, node_name: String, pos: Vector3, rot_deg: Vector3, pole_h: float, width: float) -> Node3D:
	var pole := PlaceholderPalette.group(root, node_name, pos, rot_deg)
	PlaceholderPalette.cylinder(pole, &"wood_dark", 0.028, 0.038, pole_h, Vector3(0.0, pole_h * 0.5, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(pole, &"gold_bright", 0.055, 0.10, Vector3(0.0, pole_h + 0.03, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(pole, &"gold", Vector3(width + 0.06, 0.055, 0.045), Vector3(-width * 0.5, pole_h - 0.06, 0.0))
	PlaceholderPalette.box(pole, &"team_blue", Vector3(width, 0.24, 0.035), Vector3(-width * 0.5, pole_h - 0.20, 0.0))
	PlaceholderPalette.box(pole, &"team_blue_light", Vector3(width * 0.42, 0.09, 0.04), Vector3(-width * 0.38, pole_h - 0.16, 0.0))
	PlaceholderPalette.prism(pole, &"team_blue_dark", Vector3(width * 0.42, 0.24, 0.035), Vector3(-width - width * 0.20, pole_h - 0.32, 0.0), Vector3(0.0, 0.0, 180.0))
	return pole
