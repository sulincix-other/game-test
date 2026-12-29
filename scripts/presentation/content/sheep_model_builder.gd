class_name SheepModelBuilder
extends RefCounted
## Primitive-only sheep models with named animation pivots.
##
## [method build_sheep] returns `SheepResourceModel`: one fluffy ewe grounded
## at y = 0, front facing +Z. Every animated pivot is a plain Node3D authored
## with zero rotation so [SheepAnimator] can write absolute poses:
##   Ewe (root pivot at feet)
##     EweBody (wool body/breathing)  NeckPivot (head/neck, ears, tags)
##     TailPivot  LegFL  LegFR  LegBL  LegBR
## Ownership is shown by a real 3D player-colored neck ribbon built by
## [method build_owner_ribbon] and parented under `NeckPivot` only for owned
## sheep, so neutral sheep show no ribbon or ground ring. `team_blue_light`
## ear tags keep the existing team-tinted palette accents. `cloth_white`,
## `cloth_cream`, `horse_dark`, `bone`, `hair_dark` keep the established sheep
## palette. There is no lamb in the model.
##
## [method build_carcass] returns the static rest-pose sheep carcass used once
## the sheep has been slaughtered or slain (no animation pivots).

const EWE_ROOT_X: float = 0.0
const LEG_PIVOT_Y: float = 0.34
const NECK_PIVOT_NAME: String = "NeckPivot"
const OWNER_RIBBON_NAME: String = "OwnerNeckRibbon"
const RIBBON_BAND_NAME: String = "RibbonBand"
const RIBBON_KNOT_NAME: String = "RibbonKnot"
const RIBBON_TAIL_LEFT_NAME: String = "RibbonTailL"
const RIBBON_TAIL_RIGHT_NAME: String = "RibbonTailR"
const MODEL_EXCLUDE_META: StringName = &"model_exclude"
## Authored in NeckPivot local space: wraps the wool neck base behind the face.
const RIBBON_LOCAL_POSITION: Vector3 = Vector3(0.0, 0.012, 0.045)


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
	var neck := PlaceholderPalette.group(ewe, NECK_PIVOT_NAME, Vector3(0.0, 0.70, 0.28))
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
	# Neutral brass bell; the player-colored neck ribbon is attached only for
	# owned sheep by [method apply_owner_ribbon].
	PlaceholderPalette.sphere(neck, &"gold_bright", 0.045, 0.08, Vector3(0.0, -0.085, 0.14), Vector3.ZERO, 6, 3)


## True for live sheep and carcass models. Used to keep sheep visuals free of
## team ground rings and to route the owner neck ribbon.
static func is_sheep_model(root: Node) -> bool:
	if root == null:
		return false
	if root.name == "SheepResourceModel" or root.name == "SheepCarcassModel":
		return true
	if root.find_child("SheepResourceModel", true, false) != null:
		return true
	if root.find_child("SheepCarcassModel", true, false) != null:
		return true
	return root.find_child(NECK_PIVOT_NAME, true, false) != null


## Builds a real 3D player-colored neck ribbon (torus band + knot + two tails)
## authored in NeckPivot local space. Neutral sheep never carry it; owned sheep
## receive it through [method apply_owner_ribbon] once an owner is assigned.
static func build_owner_ribbon(team_color: Color) -> Node3D:
	var ribbon := Node3D.new()
	ribbon.name = OWNER_RIBBON_NAME
	ribbon.position = RIBBON_LOCAL_POSITION
	# Exclude the live ribbon nodes from static/animated model merging so owner
	# color updates and carried visibility toggles keep working per entity.
	ribbon.set_meta(MODEL_EXCLUDE_META, true)
	ribbon.set_meta(&"owner_team_color", team_color)
	var band := PlaceholderPalette.torus(
		ribbon, &"team_blue", 0.13, 0.205, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 14, 5,
		RIBBON_BAND_NAME
	)
	band.set_meta(MODEL_EXCLUDE_META, true)
	var knot := PlaceholderPalette.sphere(
		ribbon, &"team_blue_light", 0.052, 0.088, Vector3(0.178, 0.0, 0.005), Vector3.ZERO, 7, 3,
		RIBBON_KNOT_NAME
	)
	knot.set_meta(MODEL_EXCLUDE_META, true)
	var tail_left := PlaceholderPalette.box(
		ribbon, &"team_blue_light", Vector3(0.06, 0.17, 0.032),
		Vector3(0.192, -0.10, 0.012), Vector3(0.0, 8.0, -14.0), RIBBON_TAIL_LEFT_NAME
	)
	tail_left.set_meta(MODEL_EXCLUDE_META, true)
	var tail_right := PlaceholderPalette.box(
		ribbon, &"team_blue_light", Vector3(0.052, 0.14, 0.03),
		Vector3(0.176, -0.085, -0.032), Vector3(0.0, -16.0, 15.0), RIBBON_TAIL_RIGHT_NAME
	)
	tail_right.set_meta(MODEL_EXCLUDE_META, true)
	_set_ribbon_color(ribbon, team_color)
	return ribbon


## Returns the owner neck ribbon below [param root], or null when neutral.
static func get_owner_ribbon(root: Node) -> Node3D:
	if root == null or not is_instance_valid(root):
		return null
	return root.find_child(OWNER_RIBBON_NAME, true, false) as Node3D


## Ensures the owner ribbon exists under NeckPivot, recolors it for
## [param team_color] and sets visibility. Purely cosmetic; returns the ribbon
## node (or null when root has no sheep neck).
static func apply_owner_ribbon(visual_root: Node3D, team_color: Color, visible: bool = true) -> Node3D:
	if visual_root == null or not is_instance_valid(visual_root):
		return null
	var ribbon: Node3D = get_owner_ribbon(visual_root)
	if ribbon == null:
		var neck: Node3D = visual_root.find_child(NECK_PIVOT_NAME, true, false) as Node3D
		if neck == null:
			return null
		ribbon = build_owner_ribbon(team_color)
		neck.add_child(ribbon)
	else:
		ribbon.set_meta(&"owner_team_color", team_color)
		_set_ribbon_color(ribbon, team_color)
	ribbon.visible = visible
	return ribbon


## Removes the owner ribbon from [param root] (neutral/released sheep).
static func remove_owner_ribbon(root: Node) -> void:
	var ribbon: Node3D = get_owner_ribbon(root)
	if ribbon == null:
		return
	ribbon.visible = false
	var parent: Node = ribbon.get_parent()
	if parent != null:
		parent.remove_child(ribbon)
	ribbon.queue_free()


## Color accessor for the ribbon band (player team color).
static func get_ribbon_band_color(ribbon: Node) -> Color:
	if ribbon == null:
		return Color(0.0, 0.0, 0.0, 0.0)
	var band: MeshInstance3D = ribbon.find_child(RIBBON_BAND_NAME, true, false) as MeshInstance3D
	if band == null:
		return Color(0.0, 0.0, 0.0, 0.0)
	var mat: StandardMaterial3D = band.material_override as StandardMaterial3D
	if mat == null:
		return Color(0.0, 0.0, 0.0, 0.0)
	return mat.albedo_color


static func _set_ribbon_color(ribbon: Node3D, team_color: Color) -> void:
	var band_mat: StandardMaterial3D = TeamColorApplier.get_tinted_material(team_color, &"team_blue")
	var accent_mat: StandardMaterial3D = TeamColorApplier.get_tinted_material(team_color, &"team_blue_light")
	for part_name: String in [RIBBON_BAND_NAME, RIBBON_KNOT_NAME]:
		var part: MeshInstance3D = ribbon.find_child(part_name, true, false) as MeshInstance3D
		if part != null:
			part.material_override = band_mat
	for tail_name: String in [RIBBON_TAIL_LEFT_NAME, RIBBON_TAIL_RIGHT_NAME]:
		var tail: MeshInstance3D = ribbon.find_child(tail_name, true, false) as MeshInstance3D
		if tail != null:
			tail.material_override = accent_mat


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
	# Carcasses never carry an owner ribbon or team-blue collar.
	# Small red wound stain on the flank.
	# Flattened blood patches: a wound on the wool flank and a pool on the grass.
	PlaceholderPalette.cylinder(body, &"crimson", 0.085, 0.10, 0.022, Vector3(-0.08, 0.514, 0.02), Vector3.ZERO, 10)
	PlaceholderPalette.cylinder(body, &"crimson", 0.07, 0.09, 0.02, Vector3(0.30, 0.012, 0.22), Vector3.ZERO, 10)
	return root
