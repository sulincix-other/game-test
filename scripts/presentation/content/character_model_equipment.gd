class_name CharacterModelEquipment
extends RefCounted
## Shared carried equipment helpers for primitive-only character models:
## swords, daggers, bows and quivers. Cached PlaceholderPalette materials only.

const CharacterBase = preload("res://scripts/presentation/content/character_model_base.gd")

const QUIVER_ARROW_OFFSETS: Array[Vector3] = [
	Vector3(0.0, 0.41, -0.03), Vector3(-0.035, 0.38, 0.04), Vector3(0.04, 0.39, 0.015),
]
const QUIVER_ARROW_SHAFT_SIZE: Vector3 = Vector3(0.03, 0.28, 0.03)
const QUIVER_ARROW_FLETCH_SIZE: Vector3 = Vector3(0.065, 0.11, 0.03)
const QUIVER_ARROW_FLETCH_OFFSET: Vector3 = Vector3(0.0, 0.15, 0.0)
const QUIVER_ARROW_FLETCH_ROT: Vector3 = Vector3(0.0, 0.0, 18.0)
const QUIVER_ARROW_BAND_SIZE: Vector3 = Vector3(0.075, 0.035, 0.035)
const QUIVER_ARROW_BAND_OFFSET: Vector3 = Vector3(0.0, 0.19, 0.0)


## Upright sword with its grip centered at the group origin, blade along +Y.
static func add_sword(root: Node3D, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, blade_length: float = 0.92, with_pommel: bool = true) -> Node3D:
	var sword := PlaceholderPalette.group(root, "Sword", pos, rot_deg)
	PlaceholderPalette.box(sword, &"leather_dark", Vector3(0.07, 0.22, 0.07), Vector3.ZERO)
	PlaceholderPalette.box(sword, &"leather", Vector3(0.082, 0.03, 0.082), Vector3(0.0, 0.03, 0.0))
	PlaceholderPalette.box(sword, &"leather", Vector3(0.082, 0.03, 0.082), Vector3(0.0, -0.03, 0.0))
	if with_pommel:
		PlaceholderPalette.sphere(sword, &"gold_bright", 0.06, 0.12, Vector3(0.0, -0.14, 0.0))
		PlaceholderPalette.box(sword, &"team_blue_light", Vector3(0.035, 0.035, 0.13), Vector3(0.0, -0.14, 0.0))
	# Crossguard with flared bronze quillons and a fuller groove down the blade.
	PlaceholderPalette.box(sword, &"gold", Vector3(0.30, 0.07, 0.09), Vector3(0.0, 0.14, 0.0))
	PlaceholderPalette.box(sword, &"bronze", Vector3(0.09, 0.10, 0.10), Vector3(-0.17, 0.14, 0.0))
	PlaceholderPalette.box(sword, &"bronze", Vector3(0.09, 0.10, 0.10), Vector3(0.17, 0.14, 0.0))
	var blade_center: float = 0.18 + blade_length * 0.5
	PlaceholderPalette.box(sword, &"steel_light", Vector3(0.12, blade_length, 0.045), Vector3(0.0, blade_center, 0.0))
	PlaceholderPalette.box(sword, &"steel_dark", Vector3(0.035, blade_length * 0.86, 0.052), Vector3(0.0, blade_center, 0.0))
	PlaceholderPalette.prism(sword, &"steel_light", Vector3(0.12, 0.24, 0.045), Vector3(0.0, 0.18 + blade_length + 0.12, 0.0))
	return sword


## Dagger pointing along local -Y from the group origin (fist at origin).
static func add_dagger(parent: Node3D, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> Node3D:
	var dagger := PlaceholderPalette.group(parent, "Dagger", pos, rot_deg)
	PlaceholderPalette.box(dagger, &"leather_dark", Vector3(0.055, 0.16, 0.055), Vector3.ZERO)
	PlaceholderPalette.box(dagger, &"gold", Vector3(0.18, 0.05, 0.07), Vector3(0.0, -0.10, 0.0))
	PlaceholderPalette.box(dagger, &"steel_light", Vector3(0.07, 0.40, 0.04), Vector3(0.0, -0.33, 0.0))
	PlaceholderPalette.prism(dagger, &"steel_light", Vector3(0.07, 0.16, 0.04), Vector3(0.0, -0.61, 0.0), Vector3(0.0, 0.0, 180.0))
	return dagger


## Curved dagger: grip at origin, hooked blade drooping along -Y and curving outward.
static func add_curved_dagger(parent: Node3D, node_name: String, pos: Vector3, rot_deg: Vector3, curve_sign: float) -> Node3D:
	var dagger := PlaceholderPalette.group(parent, node_name, pos, rot_deg)
	PlaceholderPalette.box(dagger, &"leather_dark", Vector3(0.055, 0.17, 0.055), Vector3.ZERO)
	PlaceholderPalette.sphere(dagger, &"gold", 0.045, 0.08, Vector3(0.0, 0.10, 0.0))
	PlaceholderPalette.box(dagger, &"bronze", Vector3(0.20, 0.05, 0.07), Vector3(0.0, -0.09, 0.0))
	PlaceholderPalette.box(dagger, &"steel_light", Vector3(0.075, 0.30, 0.04), Vector3(curve_sign * 0.02, -0.27, 0.0), Vector3(0.0, 0.0, curve_sign * 8.0))
	PlaceholderPalette.box(dagger, &"steel_light", Vector3(0.07, 0.24, 0.04), Vector3(curve_sign * 0.08, -0.51, 0.0), Vector3(0.0, 0.0, curve_sign * 28.0))
	PlaceholderPalette.prism(dagger, &"steel_light", Vector3(0.07, 0.16, 0.04), Vector3(curve_sign * 0.17, -0.66, 0.0), Vector3(0.0, 0.0, curve_sign * 62.0 + 180.0))
	PlaceholderPalette.box(dagger, &"steel_dark", Vector3(0.02, 0.26, 0.045), Vector3(curve_sign * 0.03, -0.28, 0.0), Vector3(0.0, 0.0, curve_sign * 8.0))
	return dagger


## Recurve bow in the local XY plane: grip at origin, stave curving to -X and
## the string running vertically at x = -0.38. Caller positions the group.
static func add_bow(root: Node3D, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, scale_factor: float = 1.0) -> Node3D:
	var bow := PlaceholderPalette.group(root, "Bow", pos, rot_deg)
	bow.scale = Vector3.ONE * scale_factor
	PlaceholderPalette.box(bow, &"leather", Vector3(0.08, 0.26, 0.08), Vector3.ZERO)
	PlaceholderPalette.box(bow, &"gold", Vector3(0.09, 0.05, 0.09), Vector3(0.0, 0.10, 0.0))
	PlaceholderPalette.box(bow, &"gold", Vector3(0.09, 0.05, 0.09), Vector3(0.0, -0.10, 0.0))
	var limb_size: Vector3 = Vector3(0.06, 0.38, 0.06)
	var riser_size: Vector3 = Vector3(0.072, 0.10, 0.072)
	var recurve_size: Vector3 = Vector3(0.055, 0.34, 0.055)
	var nock_size: Vector3 = Vector3(0.07, 0.09, 0.062)
	var tip_size: Vector3 = Vector3(0.065, 0.12, 0.065)
	for sign_y: float in CharacterBase.MIRROR_SIDES:
		var limb_rot: Vector3 = Vector3(0.0, 0.0, sign_y * 20.0)
		var recurve_rot: Vector3 = Vector3(0.0, 0.0, sign_y * 52.0)
		PlaceholderPalette.box(bow, &"wood_light", limb_size, Vector3(-0.065, sign_y * 0.278, 0.0), limb_rot)
		PlaceholderPalette.box(bow, &"wood", riser_size, Vector3(-0.045, sign_y * 0.19, 0.0), limb_rot)
		PlaceholderPalette.box(bow, &"wood_light", recurve_size, Vector3(-0.26, sign_y * 0.566, 0.0), recurve_rot)
		# Curved horn nock at each bow tip.
		PlaceholderPalette.box(bow, &"bone", nock_size, Vector3(-0.41, sign_y * 0.71, 0.0), Vector3(0.0, 0.0, sign_y * 24.0))
		PlaceholderPalette.box(bow, &"team_blue", tip_size, Vector3(-0.34, sign_y * 0.62, 0.0), recurve_rot)
	PlaceholderPalette.box(bow, &"cloth_cream", Vector3(0.02, 1.32, 0.02), Vector3(-0.38, 0.0, 0.0))
	return bow


## Quiver with two fletched arrows, lying along local +Y.
static func add_quiver(parent: Node3D, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> Node3D:
	var quiver := PlaceholderPalette.group(parent, "Quiver", pos, rot_deg)
	PlaceholderPalette.box(quiver, &"leather", Vector3(0.17, 0.58, 0.17), Vector3.ZERO)
	PlaceholderPalette.box(quiver, &"leather_dark", Vector3(0.20, 0.08, 0.20), Vector3(0.0, 0.27, 0.0))
	PlaceholderPalette.box(quiver, &"gold", Vector3(0.19, 0.045, 0.19), Vector3(0.0, -0.12, 0.0))
	PlaceholderPalette.box(quiver, &"leather_dark", Vector3(0.05, 0.66, 0.20), Vector3(0.0, 0.04, 0.0), Vector3(0.0, 0.0, 24.0))
	for offset: Vector3 in QUIVER_ARROW_OFFSETS:
		PlaceholderPalette.box(quiver, &"wood_light", QUIVER_ARROW_SHAFT_SIZE, offset)
		PlaceholderPalette.box(quiver, &"cloth_cream", QUIVER_ARROW_FLETCH_SIZE, offset + QUIVER_ARROW_FLETCH_OFFSET, QUIVER_ARROW_FLETCH_ROT)
		PlaceholderPalette.box(quiver, &"team_blue", QUIVER_ARROW_BAND_SIZE, offset + QUIVER_ARROW_BAND_OFFSET)
	return quiver
