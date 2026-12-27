class_name SheepModelBuilder
extends RefCounted
## Primitive-only sheep models with named animation pivots.
##
## [method build_sheep] returns `SheepResourceModel`: a fluffy ewe and her lamb
## grounded at y = 0, front facing +Z. Every animated pivot is a plain Node3D
## authored with zero rotation so [SheepAnimator] can write absolute poses:
##   Ewe (root pivot at feet)
##     EweBody (wool body/breathing)  NeckPivot (head/neck, ears, collar)
##     TailPivot  LegFL  LegFR  LegBL  LegBR
##   Lamb (beside the ewe)
##     LambBody  LambNeckPivot (ears)  LambLegFL  LambLegFR  LambLegBL  LambLegBR
## Owner-colored parts are the `team_blue` / `team_blue_light` collar ribbons
## and ear tags. `cloth_white`, `cloth_cream`, `horse_dark`, `bone`, `hair_dark`
## keep the established ewe + lamb palette.
##
## [method build_carcass] returns the static rest-pose sheep carcass used once
## the sheep has been slaughtered or slain (no animation pivots).

const EWE_ROOT_X: float = -0.16
const LAMB_ROOT_X: float = 0.50
const LAMB_ROOT_Z: float = 0.12
const LEG_PIVOT_Y: float = 0.34
const LAMB_LEG_PIVOT_Y: float = 0.23


static func build_sheep() -> Node3D:
	var root := CharacterModelFactory._new_root("SheepResourceModel")
	var ewe := PlaceholderPalette.group(root, "Ewe", Vector3(EWE_ROOT_X, 0.0, 0.0))
	_build_ewe_body(ewe)
	_build_ewe_neck(ewe)
	_build_ewe_tail(ewe)
	_build_ewe_leg(ewe, "LegFL", Vector3(-0.15, LEG_PIVOT_Y, 0.20))
	_build_ewe_leg(ewe, "LegFR", Vector3(0.15, LEG_PIVOT_Y, 0.20))
	_build_ewe_leg(ewe, "LegBL", Vector3(-0.15, LEG_PIVOT_Y, -0.26))
	_build_ewe_leg(ewe, "LegBR", Vector3(0.15, LEG_PIVOT_Y, -0.26))
	_build_lamb(root)
	return root


static func _build_ewe_body(ewe: Node3D) -> void:
	var body := PlaceholderPalette.group(ewe, "EweBody", Vector3(0.0, 0.60, -0.04))
	PlaceholderPalette.sphere(body, &"cloth_white", 0.29, 0.56, Vector3(0.0, 0.0, 0.0), Vector3.ZERO, 9, 5)
	PlaceholderPalette.sphere(body, &"cloth_cream", 0.25, 0.48, Vector3(-0.02, 0.02, -0.22), Vector3.ZERO, 8, 4)
	PlaceholderPalette.sphere(body, &"cloth_cream", 0.26, 0.50, Vector3(0.0, 0.02, 0.21), Vector3.ZERO, 8, 4)
	PlaceholderPalette.sphere(body, &"cloth_white", 0.22, 0.42, Vector3(0.02, 0.14, -0.06), Vector3.ZERO, 8, 4)
	PlaceholderPalette.sphere(body, &"cloth_white", 0.19, 0.36, Vector3(-0.20, 0.04, -0.02), Vector3.ZERO, 8, 3)
	PlaceholderPalette.sphere(body, &"cloth_cream", 0.19, 0.36, Vector3(0.20, 0.04, -0.02), Vector3.ZERO, 8, 3)
	PlaceholderPalette.sphere(body, &"cloth_cream", 0.22, 0.40, Vector3(0.0, -0.10, 0.02), Vector3.ZERO, 8, 4)


static func _build_ewe_neck(ewe: Node3D) -> void:
	var neck := PlaceholderPalette.group(ewe, "NeckPivot", Vector3(0.0, 0.70, 0.28))
	# Fluffy wool cap over the neck base, then dark face, muzzle, nose and eyes.
	PlaceholderPalette.sphere(neck, &"cloth_white", 0.16, 0.30, Vector3(0.0, 0.05, 0.06), Vector3.ZERO, 8, 4)
	PlaceholderPalette.sphere(neck, &"cloth_cream", 0.13, 0.24, Vector3(0.0, 0.09, 0.14), Vector3.ZERO, 7, 3)
	PlaceholderPalette.box(neck, &"horse_dark", Vector3(0.23, 0.26, 0.28), Vector3(0.0, 0.02, 0.23))
	PlaceholderPalette.box(neck, &"hair_dark", Vector3(0.12, 0.20, 0.06), Vector3(0.0, 0.0, 0.36))
	PlaceholderPalette.sphere(neck, &"horse_dark", 0.085, 0.14, Vector3(0.0, -0.045, 0.40), Vector3.ZERO, 7, 3)
	PlaceholderPalette.sphere(neck, &"hair_dark", 0.05, 0.075, Vector3(0.0, -0.02, 0.465), Vector3.ZERO, 6, 2)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(neck, &"hair_dark", 0.03, 0.05, Vector3(side * 0.095, 0.07, 0.365), Vector3.ZERO, 5, 2)
		# Curled bone horns sweeping back from the crown.
		PlaceholderPalette.torus(neck, &"bone", 0.055, 0.105, Vector3(side * 0.155, 0.13, 0.13), Vector3(0.0, 90.0, side * 12.0), 9, 4)
		PlaceholderPalette.sphere(neck, &"bone", 0.04, 0.07, Vector3(side * 0.175, 0.19, 0.17), Vector3.ZERO, 5, 2)
		# Owner-colored ear tag pinned below the ear.
		PlaceholderPalette.box(neck, &"team_blue_light", Vector3(0.035, 0.08, 0.075), Vector3(side * 0.125, 0.05, 0.25))
	for side: float in [-1.0, 1.0]:
		var ear_name: String = "EarL" if side < 0.0 else "EarR"
		var ear := PlaceholderPalette.group(neck, ear_name, Vector3(side * 0.155, 0.095, 0.15))
		PlaceholderPalette.box(ear, &"horse_dark", Vector3(0.13, 0.055, 0.14), Vector3(side * 0.05, 0.0, 0.0), Vector3(0.0, 0.0, side * -14.0))
		PlaceholderPalette.box(ear, &"hair_dark", Vector3(0.07, 0.03, 0.09), Vector3(side * 0.065, 0.012, 0.005), Vector3(0.0, 0.0, side * -14.0))
	# Owner-colored collar ribbon, bright tag and a small brass bell.
	PlaceholderPalette.box(neck, &"team_blue", Vector3(0.31, 0.065, 0.12), Vector3(0.0, -0.01, 0.05))
	PlaceholderPalette.box(neck, &"team_blue_light", Vector3(0.11, 0.075, 0.045), Vector3(0.0, -0.01, 0.115))
	PlaceholderPalette.sphere(neck, &"gold_bright", 0.045, 0.08, Vector3(0.0, -0.085, 0.14), Vector3.ZERO, 6, 3)


static func _build_ewe_tail(ewe: Node3D) -> void:
	var tail := PlaceholderPalette.group(ewe, "TailPivot", Vector3(0.0, 0.73, -0.42))
	PlaceholderPalette.sphere(tail, &"cloth_white", 0.085, 0.16, Vector3(0.0, 0.0, -0.08), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(tail, &"cloth_cream", 0.055, 0.10, Vector3(0.0, -0.03, -0.145), Vector3.ZERO, 6, 2)


static func _build_ewe_leg(ewe: Node3D, leg_name: String, pivot_pos: Vector3) -> void:
	var leg := PlaceholderPalette.group(ewe, leg_name, pivot_pos)
	# Wool cuff hides the hip joint while the leg swings; hoof rests on y = 0.
	PlaceholderPalette.sphere(leg, &"cloth_cream", 0.078, 0.13, Vector3(0.0, -0.005, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(leg, &"horse_dark", Vector3(0.095, 0.27, 0.10), Vector3(0.0, -0.135, 0.0))
	PlaceholderPalette.box(leg, &"hair_dark", Vector3(0.105, 0.07, 0.12), Vector3(0.0, -0.305, 0.012))


static func _build_lamb(root: Node3D) -> void:
	var lamb := PlaceholderPalette.group(root, "Lamb", Vector3(LAMB_ROOT_X, 0.0, LAMB_ROOT_Z))
	var body := PlaceholderPalette.group(lamb, "LambBody", Vector3(0.0, 0.38, 0.04))
	PlaceholderPalette.sphere(body, &"cloth_white", 0.19, 0.36, Vector3(0.0, 0.0, 0.0), Vector3.ZERO, 8, 4)
	PlaceholderPalette.sphere(body, &"cloth_cream", 0.15, 0.28, Vector3(-0.01, -0.02, -0.13), Vector3.ZERO, 7, 3)
	PlaceholderPalette.sphere(body, &"cloth_white", 0.13, 0.24, Vector3(0.0, 0.10, 0.0), Vector3.ZERO, 7, 3)
	PlaceholderPalette.sphere(body, &"cloth_white", 0.06, 0.11, Vector3(-0.01, 0.02, -0.21), Vector3.ZERO, 6, 2)
	var neck := PlaceholderPalette.group(lamb, "LambNeckPivot", Vector3(0.0, 0.50, 0.18))
	PlaceholderPalette.sphere(neck, &"cloth_white", 0.11, 0.20, Vector3(0.0, 0.0, 0.03), Vector3.ZERO, 7, 3)
	PlaceholderPalette.box(neck, &"horse_dark", Vector3(0.15, 0.17, 0.19), Vector3(0.0, 0.02, 0.12))
	PlaceholderPalette.sphere(neck, &"horse_dark", 0.055, 0.10, Vector3(0.0, -0.02, 0.225), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(neck, &"hair_dark", 0.032, 0.05, Vector3(0.0, -0.005, 0.275), Vector3.ZERO, 5, 2)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(neck, &"hair_dark", 0.024, 0.042, Vector3(side * 0.062, 0.045, 0.205), Vector3.ZERO, 5, 2)
		var ear_name: String = "LambEarL" if side < 0.0 else "LambEarR"
		var ear := PlaceholderPalette.group(neck, ear_name, Vector3(side * 0.095, 0.095, 0.085))
		PlaceholderPalette.box(ear, &"horse_dark", Vector3(0.095, 0.042, 0.12), Vector3(side * 0.035, 0.0, 0.0), Vector3(0.0, 0.0, side * -18.0))
	PlaceholderPalette.box(neck, &"team_blue", Vector3(0.19, 0.04, 0.07), Vector3(0.0, -0.055, 0.065))
	PlaceholderPalette.box(neck, &"team_blue_light", Vector3(0.06, 0.045, 0.03), Vector3(0.0, -0.055, 0.105))
	var leg_positions: Dictionary = {
		"LambLegFL": Vector3(-0.10, LAMB_LEG_PIVOT_Y, 0.12),
		"LambLegFR": Vector3(0.10, LAMB_LEG_PIVOT_Y, 0.12),
		"LambLegBL": Vector3(-0.10, LAMB_LEG_PIVOT_Y, -0.11),
		"LambLegBR": Vector3(0.10, LAMB_LEG_PIVOT_Y, -0.11),
	}
	for leg_name: String in leg_positions.keys():
		var leg := PlaceholderPalette.group(lamb, leg_name, leg_positions[leg_name] as Vector3)
		PlaceholderPalette.sphere(leg, &"cloth_cream", 0.06, 0.10, Vector3(0.0, -0.005, 0.0), Vector3.ZERO, 6, 2)
		PlaceholderPalette.box(leg, &"horse_dark", Vector3(0.06, 0.19, 0.065), Vector3(0.0, -0.095, 0.0))
		PlaceholderPalette.box(leg, &"hair_dark", Vector3(0.07, 0.055, 0.085), Vector3(0.0, -0.203, 0.008))


## Static carcass of a slaughtered/slain sheep: lies on its side on y = 0, the
## wool body flattened, legs sticking out and the dark head resting on grass.
static func build_carcass() -> Node3D:
	var root := CharacterModelFactory._new_root("SheepCarcassModel")
	var body := PlaceholderPalette.group(root, "CarcassBody", Vector3(0.0, 0.0, 0.0))
	PlaceholderPalette.sphere(body, &"cloth_cream", 0.26, 0.42, Vector3(0.0, 0.27, -0.04), Vector3.ZERO, 8, 4)
	PlaceholderPalette.sphere(body, &"cloth_white", 0.23, 0.38, Vector3(-0.05, 0.24, 0.20), Vector3.ZERO, 8, 4)
	PlaceholderPalette.sphere(body, &"cloth_white", 0.24, 0.40, Vector3(0.03, 0.25, -0.28), Vector3.ZERO, 8, 4)
	PlaceholderPalette.sphere(body, &"cloth_white", 0.15, 0.24, Vector3(0.20, 0.16, -0.24), Vector3.ZERO, 7, 3)
	PlaceholderPalette.sphere(body, &"cloth_white", 0.07, 0.12, Vector3(-0.20, 0.10, -0.48), Vector3.ZERO, 6, 2)
	# Legs splayed stiffly out to the side.
	for leg_z: float in [0.20, 0.04, -0.26, -0.42]:
		var leg_len: float = 0.30 if leg_z > -0.1 else 0.26
		PlaceholderPalette.box(body, &"horse_dark", Vector3(leg_len, 0.075, 0.085), Vector3(0.34 + leg_len * 0.36, 0.115 + (0.02 if leg_z < -0.1 else 0.0), leg_z), Vector3(0.0, 0.0, -24.0 if leg_z > -0.1 else -8.0))
		PlaceholderPalette.box(body, &"hair_dark", Vector3(0.09, 0.07, 0.095), Vector3(0.34 + leg_len * 0.7, 0.085 + (0.02 if leg_z < -0.1 else 0.0), leg_z), Vector3(0.0, 0.0, -24.0 if leg_z > -0.1 else -8.0))
	# Dark head laid flat, muzzle toward +Z, one curled horn visible.
	PlaceholderPalette.box(body, &"horse_dark", Vector3(0.22, 0.20, 0.27), Vector3(-0.02, 0.12, 0.52), Vector3(0.0, 18.0, 0.0))
	PlaceholderPalette.sphere(body, &"horse_dark", 0.08, 0.13, Vector3(0.07, 0.09, 0.70), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(body, &"hair_dark", 0.045, 0.07, Vector3(0.10, 0.08, 0.775), Vector3.ZERO, 5, 2)
	PlaceholderPalette.sphere(body, &"hair_dark", 0.028, 0.05, Vector3(0.09, 0.17, 0.62), Vector3.ZERO, 5, 2)
	PlaceholderPalette.torus(body, &"bone", 0.05, 0.095, Vector3(-0.15, 0.17, 0.46), Vector3(0.0, 60.0, 78.0), 9, 4)
	PlaceholderPalette.sphere(body, &"bone", 0.038, 0.065, Vector3(-0.21, 0.24, 0.50), Vector3.ZERO, 5, 2)
	PlaceholderPalette.box(body, &"team_blue", Vector3(0.26, 0.055, 0.10), Vector3(0.02, 0.17, 0.38), Vector3(0.0, 18.0, 0.0))
	PlaceholderPalette.box(body, &"team_blue_light", Vector3(0.10, 0.06, 0.04), Vector3(0.06, 0.185, 0.42), Vector3(0.0, 18.0, 0.0))
	# Small red wound stain on the flank.
	# Flattened blood patches: a wound on the wool flank and a pool on the grass.
	PlaceholderPalette.cylinder(body, &"crimson", 0.085, 0.10, 0.022, Vector3(-0.08, 0.514, 0.02), Vector3.ZERO, 10)
	PlaceholderPalette.cylinder(body, &"crimson", 0.07, 0.09, 0.02, Vector3(0.30, 0.012, 0.22), Vector3.ZERO, 10)
	return root
