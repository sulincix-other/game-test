class_name Wave2SiegeFactory
extends RefCounted
## Wave-2 special units: Archmage, Scorpion and Bombard.
## Primitives only, base on y = 0, front +Z, team-blue palette accents.


static func build(key: StringName) -> Node3D:
	match key:
		&"unit.archmage":
			return _build_archmage()
		&"unit.scorpion":
			return _build_scorpion()
		&"unit.bombard":
			return _build_bombard()
		_:
			push_warning("Wave2SiegeFactory: unknown key '%s'." % String(key))
			return null


static func _build_archmage() -> Node3D:
	var root := CharacterModelFactory._new_root("ArchmageUnitModel")
	# Floor-length navy robe over a royal-purple under-robe with a gold hem.
	PlaceholderPalette.cylinder(root, &"royal_purple", 0.32, 0.50, 1.12, Vector3(0.0, 0.56, -0.04), Vector3.ZERO, 10)
	PlaceholderPalette.cylinder(root, &"cloth_navy", 0.30, 0.46, 1.14, Vector3(0.0, 0.57, 0.03), Vector3.ZERO, 10)
	PlaceholderPalette.torus(root, &"gold", 0.44, 0.51, Vector3(0.0, 0.075, 0.01), Vector3.ZERO, 12, 4)
	PlaceholderPalette.torus(root, &"team_blue", 0.39, 0.45, Vector3(0.0, 0.20, 0.01), Vector3.ZERO, 12, 4)
	for fold_x: float in [-0.26, 0.26]:
		PlaceholderPalette.box(root, &"cloth_navy", Vector3(0.07, 0.92, 0.06), Vector3(fold_x, 0.54, 0.37), Vector3(-9.0, 0.0, fold_x * -18.0))
	# Blue tabard stole with gold stars and rune embroidery.
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.22, 0.98, 0.05), Vector3(0.0, 0.64, 0.435), Vector3(-7.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.24, 0.07, 0.055), Vector3(0.0, 0.18, 0.49))
	for star: Vector2 in [Vector2(0.0, 0.86), Vector2(0.0, 0.62), Vector2(0.0, 0.40)]:
		PlaceholderPalette.box(root, &"gold_bright", Vector3(0.09, 0.09, 0.04), Vector3(star.x, star.y, 0.475), Vector3(0.0, 0.0, 45.0))
	# Blue waist sash, gold buckle and hanging rune pouch.
	PlaceholderPalette.cylinder(root, &"team_blue", 0.33, 0.36, 0.15, Vector3(0.0, 1.08, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.cylinder(root, &"gold", 0.355, 0.36, 0.055, Vector3(0.0, 1.08, 0.0), Vector3.ZERO, 10)
	PlaceholderPalette.cylinder(root, &"gold_bright", 0.085, 0.085, 0.055, Vector3(0.0, 1.08, 0.36), Vector3(90.0, 0.0, 0.0), 8)
	PlaceholderPalette.sphere(root, &"rune_glow", 0.05, 0.08, Vector3(0.0, 1.08, 0.395), Vector3.ZERO, 6, 2)
	PlaceholderPalette.box(root, &"leather", Vector3(0.17, 0.22, 0.13), Vector3(0.33, 0.94, 0.14), Vector3(0.0, 16.0, 0.0))
	PlaceholderPalette.sphere(root, &"rune_glow", 0.035, 0.06, Vector3(0.355, 1.03, 0.20), Vector3.ZERO, 5, 2)
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.09, 0.42, 0.035), Vector3(-0.30, 0.88, 0.19), Vector3(-8.0, 0.0, 10.0))
	PlaceholderPalette.prism(root, &"gold", Vector3(0.09, 0.11, 0.035), Vector3(-0.33, 0.65, 0.23), Vector3(-8.0, 0.0, 10.0), 0.5)
	# Torso: navy robe with an over-robe collar and gold clasps.
	PlaceholderPalette.box(root, &"cloth_navy", Vector3(0.62, 0.62, 0.42), Vector3(0.0, 1.42, 0.0))
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.26, 0.58, 0.05), Vector3(0.0, 1.42, 0.22))
	PlaceholderPalette.box(root, &"gold", Vector3(0.28, 0.07, 0.055), Vector3(0.0, 1.18, 0.225))
	for clasp_y: float in [1.32, 1.48]:
		PlaceholderPalette.sphere(root, &"gold_bright", 0.045, 0.075, Vector3(0.0, clasp_y, 0.255), Vector3.ZERO, 6, 2)
	# Layered arcane shoulder mantle with upturned collar and rune studs.
	PlaceholderPalette.box(root, &"royal_purple", Vector3(0.86, 0.20, 0.50), Vector3(0.0, 1.70, -0.01))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.88, 0.07, 0.52), Vector3(0.0, 1.60, -0.01))
	PlaceholderPalette.box(root, &"gold", Vector3(0.90, 0.05, 0.54), Vector3(0.0, 1.79, -0.01))
	PlaceholderPalette.box(root, &"royal_purple", Vector3(0.62, 0.22, 0.16), Vector3(0.0, 1.84, -0.20), Vector3(-22.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.64, 0.06, 0.17), Vector3(0.0, 1.95, -0.24), Vector3(-22.0, 0.0, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(root, &"rune_glow", 0.05, 0.08, Vector3(side * 0.34, 1.74, 0.20), Vector3.ZERO, 6, 2)
		PlaceholderPalette.sphere(root, &"gold_bright", 0.055, 0.09, Vector3(side * 0.34, 1.72, -0.23), Vector3.ZERO, 6, 2)
		PlaceholderPalette.prism(root, &"royal_purple", Vector3(0.28, 0.34, 0.42), Vector3(side * 0.47, 1.58, -0.02), Vector3(0.0, 0.0, side * -20.0))
		PlaceholderPalette.box(root, &"gold", Vector3(0.30, 0.06, 0.44), Vector3(side * 0.52, 1.42, -0.02), Vector3(0.0, 0.0, side * -20.0))
	# Wide bell sleeves: left raised to cast, right gripping the staff.
	var arm_left := CharacterModelFactory._add_arm(root, "ArmLeft", -1.0, Vector3(-140.0, 0.0, -30.0), &"cloth_navy", &"skin", 0.62, 0.23, 0.42, 1.62)
	PlaceholderPalette.cylinder(arm_left, &"royal_purple", 0.17, 0.25, 0.26, Vector3(0.0, -0.52, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.torus(arm_left, &"gold", 0.22, 0.27, Vector3(0.0, -0.63, 0.0), Vector3.ZERO, 8, 4)
	PlaceholderPalette.sphere(arm_left, &"skin", 0.075, 0.14, Vector3(0.0, -0.72, 0.02), Vector3.ZERO, 6, 3)
	var arm_right := CharacterModelFactory._add_arm(root, "ArmRight", 1.0, Vector3(-54.0, 0.0, 22.0), &"cloth_navy", &"skin", 0.62, 0.21, 0.42, 1.62)
	PlaceholderPalette.cylinder(arm_right, &"royal_purple", 0.17, 0.25, 0.26, Vector3(0.0, -0.52, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.torus(arm_right, &"gold", 0.22, 0.27, Vector3(0.0, -0.63, 0.0), Vector3.ZERO, 8, 4)
	PlaceholderPalette.sphere(arm_right, &"skin", 0.075, 0.14, Vector3(0.0, -0.72, 0.02), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(arm_left, &"team_blue", Vector3(0.24, 0.08, 0.25), Vector3(0.0, -0.30, 0.0))
	PlaceholderPalette.box(arm_right, &"team_blue", Vector3(0.24, 0.08, 0.25), Vector3(0.0, -0.30, 0.0))
	# Head: aged face, long white beard, moustache, brows and flowing white hair.
	CharacterModelFactory._add_head(root, 1.84)
	PlaceholderPalette.box(root, &"cloth_white", Vector3(0.34, 0.20, 0.16), Vector3(0.0, 1.66, 0.16), Vector3(10.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"cloth_white", Vector3(0.28, 0.34, 0.15), Vector3(0.0, 1.48, 0.20), Vector3(14.0, 0.0, 0.0))
	PlaceholderPalette.prism(root, &"cloth_white", Vector3(0.24, 0.26, 0.14), Vector3(0.0, 1.25, 0.24), Vector3(14.0, 0.0, 180.0))
	PlaceholderPalette.box(root, &"cloth_white", Vector3(0.14, 0.07, 0.08), Vector3(-0.10, 1.74, 0.21), Vector3(0.0, 0.0, 16.0))
	PlaceholderPalette.box(root, &"cloth_white", Vector3(0.14, 0.07, 0.08), Vector3(0.10, 1.74, 0.21), Vector3(0.0, 0.0, -16.0))
	PlaceholderPalette.box(root, &"cloth_white", Vector3(0.13, 0.045, 0.06), Vector3(-0.09, 1.95, 0.205), Vector3(0.0, 0.0, 12.0))
	PlaceholderPalette.box(root, &"cloth_white", Vector3(0.13, 0.045, 0.06), Vector3(0.09, 1.95, 0.205), Vector3(0.0, 0.0, -12.0))
	PlaceholderPalette.box(root, &"cloth_white", Vector3(0.38, 0.46, 0.20), Vector3(0.0, 1.70, -0.16))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"cloth_white", Vector3(0.09, 0.42, 0.26), Vector3(side * 0.205, 1.74, -0.02))
		PlaceholderPalette.prism(root, &"cloth_white", Vector3(0.09, 0.26, 0.10), Vector3(side * 0.22, 1.48, 0.10), Vector3(0.0, 0.0, side * 8.0))
	# Pointed wizard hat: wide brim, gold band, crown circlet and bent blue tip.
	PlaceholderPalette.cylinder(root, &"cloth_navy", 0.40, 0.44, 0.075, Vector3(0.0, 2.07, -0.02), Vector3.ZERO, 12)
	PlaceholderPalette.torus(root, &"gold", 0.38, 0.45, Vector3(0.0, 2.035, -0.02), Vector3.ZERO, 12, 4)
	PlaceholderPalette.cylinder(root, &"cloth_navy", 0.22, 0.30, 0.20, Vector3(0.0, 2.18, -0.02), Vector3.ZERO, 10)
	PlaceholderPalette.torus(root, &"gold_bright", 0.23, 0.31, Vector3(0.0, 2.13, -0.02), Vector3.ZERO, 10, 4)
	PlaceholderPalette.cylinder(root, &"royal_purple", 0.05, 0.24, 0.56, Vector3(0.02, 2.50, -0.08), Vector3(-10.0, 0.0, -4.0), 8)
	PlaceholderPalette.cylinder(root, &"royal_purple", 0.02, 0.065, 0.30, Vector3(0.08, 2.84, -0.24), Vector3(-38.0, 0.0, -10.0), 7)
	PlaceholderPalette.torus(root, &"team_blue", 0.15, 0.21, Vector3(0.01, 2.34, -0.05), Vector3(-6.0, 0.0, -2.0), 10, 4)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.07, 0.12, Vector3(0.12, 2.92, -0.34), Vector3.ZERO, 6, 3)
	# Crown circlet: five gold points around the hat band with a bright rune gem.
	for spike_i: int in range(5):
		var angle: float = (-90.0 + 72.0 * float(spike_i)) * PI / 180.0
		var spike_pos := Vector3(cos(angle) * 0.29, 2.22, -0.02 + sin(angle) * 0.29)
		PlaceholderPalette.prism(root, &"gold", Vector3(0.085, 0.20, 0.05), spike_pos, Vector3(0.0, -rad_to_deg(angle) + 90.0, 0.0))
	PlaceholderPalette.sphere(root, &"rune_glow", 0.065, 0.11, Vector3(0.0, 2.20, 0.29), Vector3.ZERO, 6, 3)
	# Ornate staff: twisted dark shaft, gold collars and crescent fork around a bright orb.
	var staff := PlaceholderPalette.group(root, "OrnateStaff", Vector3(0.62, 0.0, 0.30), Vector3(0.0, 0.0, -5.0))
	PlaceholderPalette.cylinder(staff, &"wood_dark", 0.038, 0.06, 2.06, Vector3(0.0, 1.03, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(staff, &"gold", 0.07, 0.085, 0.16, Vector3(0.0, 0.08, 0.0), Vector3.ZERO, 8)
	for collar_y: float in [0.62, 1.18, 1.68, 1.94]:
		PlaceholderPalette.torus(staff, &"gold", 0.055, 0.085, Vector3(0.0, collar_y, 0.0), Vector3.ZERO, 8, 4)
	PlaceholderPalette.cylinder(staff, &"team_blue", 0.066, 0.066, 0.30, Vector3(0.0, 1.42, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.sphere(staff, &"rune_glow", 0.16, 0.30, Vector3(0.0, 2.30, 0.0), Vector3.ZERO, 9, 4)
	PlaceholderPalette.sphere(staff, &"water_foam", 0.085, 0.16, Vector3(0.0, 2.30, 0.0), Vector3.ZERO, 8, 3)
	PlaceholderPalette.torus(staff, &"gold_bright", 0.18, 0.23, Vector3(0.0, 2.30, 0.0), Vector3(90.0, 0.0, 0.0), 12, 4)
	PlaceholderPalette.torus(staff, &"gold", 0.19, 0.235, Vector3(0.0, 2.30, 0.0), Vector3(30.0, 60.0, 0.0), 12, 4)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.cylinder(staff, &"gold", 0.025, 0.05, 0.44, Vector3(side * 0.20, 2.16, 0.0), Vector3(0.0, 0.0, side * 26.0), 6)
		PlaceholderPalette.prism(staff, &"gold_bright", Vector3(0.09, 0.22, 0.07), Vector3(side * 0.30, 2.38, 0.0), Vector3(0.0, 0.0, side * -12.0))
		PlaceholderPalette.cylinder(staff, &"gold", 0.02, 0.035, 0.26, Vector3(side * 0.11, 2.16, 0.0), Vector3(0.0, 0.0, side * -18.0), 5)
	PlaceholderPalette.prism(staff, &"gold_bright", Vector3(0.11, 0.20, 0.08), Vector3(0.0, 2.52, 0.0))
	# Floating arcane runes drifting around the staff and shoulders.
	for rune: Array in [[Vector3(-0.74, 1.46, 0.28), -22.0, 0.20], [Vector3(-0.58, 2.02, 0.44), 14.0, 0.17], [Vector3(-0.30, 2.50, 0.34), -38.0, 0.15], [Vector3(0.24, 2.62, 0.14), 24.0, 0.14], [Vector3(0.62, 2.74, -0.16), -10.0, 0.16], [Vector3(-0.84, 1.92, -0.16), 30.0, 0.13]]:
		var rune_pos: Vector3 = rune[0]
		PlaceholderPalette.prism(root, &"rune_glow", Vector3(0.065, float(rune[2]), 0.035), rune_pos, Vector3(0.0, 0.0, float(rune[1])))
		PlaceholderPalette.box(root, &"rune_glow", Vector3(0.14, 0.03, 0.035), rune_pos, Vector3(0.0, 0.0, float(rune[1]) + 90.0))
	# Tongue of blue-white flame hovering over the raised left palm.
	PlaceholderPalette.sphere(root, &"rune_glow", 0.09, 0.17, Vector3(-0.80, 2.18, 0.42), Vector3.ZERO, 7, 3)
	PlaceholderPalette.prism(root, &"water_light", Vector3(0.10, 0.28, 0.10), Vector3(-0.80, 2.36, 0.42), Vector3(0.0, 0.0, 8.0))
	PlaceholderPalette.prism(root, &"water_foam", Vector3(0.06, 0.20, 0.06), Vector3(-0.83, 2.47, 0.42), Vector3(0.0, 0.0, -12.0))
	return root


## Taut rope/string segment between two world points with a unique node name.
static func _add_taut_line(parent: Node3D, node_name: String, mat_id: StringName, from: Vector3, to: Vector3, thickness: float = 0.03) -> void:
	var delta: Vector3 = to - from
	var length: float = delta.length()
	if length <= 0.001:
		return
	var pitch_deg: float = rad_to_deg(-asin(clampf(delta.y / length, -1.0, 1.0)))
	var yaw_deg: float = rad_to_deg(atan2(delta.x, delta.z))
	PlaceholderPalette.box(parent, mat_id, Vector3(thickness, thickness, length), (from + to) * 0.5, Vector3(pitch_deg, yaw_deg, 0.0), node_name)


static func _build_scorpion() -> Node3D:
	var root := CharacterModelFactory._new_root("ScorpionUnitModel")
	# Low tripod: three splayed timber legs with iron shoes and brass pivots.
	var leg_targets: Array[Vector3] = [Vector3(-0.74, 0.05, 0.48), Vector3(0.74, 0.05, 0.48), Vector3(0.0, 0.05, -0.86)]
	var leg_names: Array[String] = ["LegFrontLeft", "LegFrontRight", "LegRear"]
	var hub := Vector3(0.0, 0.98, 0.06)
	for leg_i: int in range(3):
		var target: Vector3 = leg_targets[leg_i]
		var mid: Vector3 = (hub + target) * 0.5
		var delta: Vector3 = target - hub
		var yaw: float = rad_to_deg(atan2(delta.x, delta.z))
		var length: float = delta.length()
		var pitch: float = rad_to_deg(-asin(delta.y / length)) + 90.0
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.15, length, 0.15), mid, Vector3(pitch, yaw, 0.0), leg_names[leg_i])
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.20, 0.10, 0.20), Vector3(target.x, 0.06, target.z), Vector3(0.0, yaw, 0.0))
		PlaceholderPalette.box(root, &"gold", Vector3(0.185, 0.07, 0.185), hub.lerp(target, 0.30), Vector3(pitch, yaw, 0.0))
		PlaceholderPalette.sphere(root, &"iron_dark", 0.05, 0.09, Vector3(target.x, 0.11, target.z), Vector3.ZERO, 5, 2)
		# Diagonal brace from the leg to the central post.
		_add_taut_line(root, "LegBrace%d" % leg_i, &"wood", hub.lerp(target, 0.62), Vector3(target.x * 0.12, 0.58, target.z * 0.12), 0.075)
	# Central swivel post, iron collar and brass compass ring.
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.11, 0.15, 1.06, Vector3(0.0, 0.55, 0.04), Vector3.ZERO, 8)
	PlaceholderPalette.torus(root, &"iron_dark", 0.11, 0.18, Vector3(0.0, 0.98, 0.05), Vector3.ZERO, 10, 4)
	PlaceholderPalette.cylinder(root, &"iron_dark", 0.24, 0.27, 0.09, Vector3(0.0, 1.08, 0.05), Vector3.ZERO, 10)
	PlaceholderPalette.cylinder(root, &"gold", 0.13, 0.13, 0.05, Vector3(0.0, 1.14, 0.05), Vector3.ZERO, 8)
	# Two timber stock cheeks framing the bolt channel, iron top rail and trigger nut.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood", Vector3(0.085, 0.24, 2.02), Vector3(side * 0.135, 1.28, -0.04))
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.10, 0.07, 1.60), Vector3(side * 0.135, 1.42, 0.10))
		PlaceholderPalette.box(root, &"gold", Vector3(0.115, 0.10, 0.10), Vector3(side * 0.135, 1.30, 0.94))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.115, 0.065, 0.12), Vector3(side * 0.135, 1.30, -0.20))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.115, 0.065, 0.12), Vector3(side * 0.135, 1.30, -0.62))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.035, 0.19, 0.62), Vector3(side * 0.185, 1.28, 0.26))
		PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.04, 0.055, 0.44), Vector3(side * 0.188, 1.36, 0.26))
		PlaceholderPalette.sphere(root, &"gold_bright", 0.04, 0.07, Vector3(side * 0.19, 1.28, 0.02), Vector3.ZERO, 5, 2)
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.22, 0.05, 1.96), Vector3(0.0, 1.435, -0.04))
	PlaceholderPalette.box(root, &"steel_blued", Vector3(0.20, 0.035, 0.16), Vector3(0.0, 1.46, -0.24))
	PlaceholderPalette.cylinder(root, &"steel_light", 0.035, 0.035, 0.34, Vector3(0.0, 1.33, -0.24), Vector3(0.0, 0.0, 90.0), 6)
	# Front torsion frame: crossbar, twin vertical rope springs and ironwashers.
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.06, 0.22, 0.20), Vector3(0.0, 1.30, 0.86))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.22, 0.10, 0.24), Vector3(0.0, 1.44, 0.86))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.22, 0.10, 0.24), Vector3(0.0, 1.16, 0.86))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.cylinder(root, &"leather", 0.105, 0.105, 0.44, Vector3(side * 0.32, 1.32, 0.86), Vector3.ZERO, 9)
		for wrap_y: float in [1.14, 1.26, 1.38, 1.50]:
			PlaceholderPalette.torus(root, &"rope", 0.10, 0.125, Vector3(side * 0.32, wrap_y, 0.86), Vector3.ZERO, 9, 4)
		PlaceholderPalette.cylinder(root, &"iron_dark", 0.13, 0.13, 0.06, Vector3(side * 0.32, 1.56, 0.86), Vector3.ZERO, 9)
		PlaceholderPalette.cylinder(root, &"iron_dark", 0.13, 0.13, 0.06, Vector3(side * 0.32, 1.08, 0.86), Vector3.ZERO, 9)
		PlaceholderPalette.cylinder(root, &"gold", 0.075, 0.075, 0.30, Vector3(side * 0.32, 1.32, 0.86), Vector3.ZERO, 7)
		PlaceholderPalette.box(root, &"gold", Vector3(0.08, 0.08, 0.40), Vector3(side * 0.32, 1.32, 0.86), Vector3(0.0, 0.0, 0.0))
	# Swept recurve bow arms rooted in the torsion springs, with brass tips.
	var arm_tips: Array[Vector3] = []
	for side: float in [-1.0, 1.0]:
		var arm := PlaceholderPalette.group(root, "BowArm" + ("Right" if side > 0.0 else "Left"), Vector3(side * 0.44, 1.32, 0.86), Vector3(0.0, side * 22.0, side * 8.0))
		PlaceholderPalette.box(arm, &"wood_light", Vector3(0.80, 0.13, 0.15), Vector3(side * 0.40, 0.0, 0.0))
		PlaceholderPalette.box(arm, &"wood", Vector3(0.24, 0.16, 0.18), Vector3(side * 0.14, 0.0, 0.0))
		PlaceholderPalette.box(arm, &"gold", Vector3(0.07, 0.15, 0.17), Vector3(side * 0.44, 0.0, 0.0))
		PlaceholderPalette.box(arm, &"team_blue", Vector3(0.30, 0.03, 0.16), Vector3(side * 0.30, 0.075, 0.0))
		PlaceholderPalette.prism(arm, &"steel_light", Vector3(0.24, 0.20, 0.10), Vector3(side * 0.90, 0.03, 0.02), Vector3(0.0, 0.0, side * 90.0))
		PlaceholderPalette.sphere(arm, &"gold_bright", 0.055, 0.09, Vector3(side * 0.80, 0.0, 0.0), Vector3.ZERO, 6, 2)
		arm_tips.append(Vector3(side * 1.20, 1.45, 0.55))
	for side: float in [-1.0, 1.0]:
		var tip: Vector3 = arm_tips[0] if side < 0.0 else arm_tips[1]
		_add_taut_line(root, "Bowstring" + ("Right" if side > 0.0 else "Left"), &"cloth_cream", tip, Vector3(0.0, 1.51, -0.28), 0.028)
	# Loaded scorpion bolt resting in the channel: shaft, collar, barbed head, blue vanes.
	var bolt := PlaceholderPalette.group(root, "LoadedBolt", Vector3(0.0, 1.51, 0.56))
	PlaceholderPalette.cylinder(bolt, &"wood_light", 0.042, 0.042, 2.16, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 7)
	PlaceholderPalette.cylinder(bolt, &"gold", 0.058, 0.058, 0.11, Vector3(0.0, 0.0, 1.02), Vector3(90.0, 0.0, 0.0), 7)
	PlaceholderPalette.prism(bolt, &"steel_light", Vector3(0.20, 0.42, 0.11), Vector3(0.0, 0.0, 1.28), Vector3(90.0, 0.0, 0.0))
	PlaceholderPalette.box(bolt, &"steel_dark", Vector3(0.055, 0.13, 0.30), Vector3(0.0, 0.0, 1.12))
	for vane_i: int in range(3):
		var vane_angle: float = 120.0 * float(vane_i)
		PlaceholderPalette.box(bolt, &"team_blue", Vector3(0.20, 0.025, 0.38), Vector3(0.0, 0.0, -0.72), Vector3(0.0, 0.0, vane_angle))
		PlaceholderPalette.box(bolt, &"team_blue_light", Vector3(0.09, 0.03, 0.22), Vector3(0.0, 0.0, -0.78), Vector3(0.0, 0.0, vane_angle))
	PlaceholderPalette.cylinder(bolt, &"team_blue_dark", 0.055, 0.055, 0.06, Vector3(0.0, 0.0, -0.95), Vector3(90.0, 0.0, 0.0), 7)
	# Rear windlass: iron drum, two crank arms, wooden grips and tension rope.
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.085, 0.085, 0.72, Vector3(0.0, 1.28, -1.04), Vector3(0.0, 0.0, 90.0), 8)
	PlaceholderPalette.cylinder(root, &"iron_dark", 0.11, 0.11, 0.09, Vector3(-0.38, 1.28, -1.04), Vector3(0.0, 0.0, 90.0), 8)
	PlaceholderPalette.cylinder(root, &"iron_dark", 0.11, 0.11, 0.09, Vector3(0.38, 1.28, -1.04), Vector3(0.0, 0.0, 90.0), 8)
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"gold", Vector3(0.055, 0.34, 0.075), Vector3(side * 0.44, 1.44, -1.04), Vector3(0.0, 0.0, 0.0))
		PlaceholderPalette.cylinder(root, &"leather_dark", 0.04, 0.04, 0.20, Vector3(side * 0.52, 1.58, -1.04), Vector3(0.0, 0.0, 90.0), 6)
		PlaceholderPalette.box(root, &"gold", Vector3(0.055, 0.28, 0.075), Vector3(side * 0.44, 1.14, -1.04))
	_add_taut_line(root, "WinchRope", &"rope", Vector3(0.0, 1.36, -1.02), Vector3(0.0, 1.50, -0.32), 0.035)
	# Spare bolt rack on the left flank with three blue-fletched bolts.
	for rack_i: int in range(3):
		var rack_x: float = -0.66 - 0.07 * float(rack_i)
		PlaceholderPalette.cylinder(root, &"wood_light", 0.028, 0.028, 1.06, Vector3(rack_x, 0.38, -0.12), Vector3(-74.0, 0.0, 0.0), 5)
		PlaceholderPalette.prism(root, &"steel_light", Vector3(0.10, 0.20, 0.05), Vector3(rack_x, 0.52, 0.40), Vector3(-74.0, 0.0, 0.0))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.10, 0.10, 0.04), Vector3(rack_x, 0.20, -0.62))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.12, 0.30, 0.30), Vector3(-0.76, 0.15, -0.54))
	PlaceholderPalette.box(root, &"wood", Vector3(0.36, 0.10, 0.14), Vector3(-0.73, 0.34, -0.12))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.38, 0.055, 0.15), Vector3(-0.73, 0.34, -0.18))
	# Blue-and-gold pennant on the rear right quarter.
	Wave2CharacterFactory._add_pennant(root, "ScorpionPennant", Vector3(0.46, 1.24, -0.86), Vector3(0.0, 0.0, -8.0), 1.22, 0.46)
	return root


static func _build_bombard() -> Node3D:
	var root := CharacterModelFactory._new_root("BombardUnitModel")
	# Heavy timber carriage: two stepped cheeks, cross beams and iron straps.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.22, 0.26, 2.04), Vector3(side * 0.46, 0.72, 0.0))
		PlaceholderPalette.box(root, &"wood", Vector3(0.20, 0.34, 0.92), Vector3(side * 0.46, 0.98, 0.04))
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.24, 0.10, 0.56), Vector3(side * 0.46, 0.86, -0.70), Vector3(14.0, 0.0, 0.0))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.045, 0.24, 0.74), Vector3(side * 0.585, 0.72, 0.10))
		PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.05, 0.07, 0.56), Vector3(side * 0.59, 0.80, 0.10))
		PlaceholderPalette.box(root, &"gold", Vector3(0.055, 0.09, 0.09), Vector3(side * 0.59, 0.72, 0.10))
		PlaceholderPalette.box(root, &"gold_bright", Vector3(0.06, 0.16, 0.16), Vector3(side * 0.59, 0.72, 0.10), Vector3(0.0, 0.0, 45.0))
		for strap_z: float in [-0.86, -0.30, 0.44, 0.90]:
			PlaceholderPalette.box(root, &"iron_dark", Vector3(0.245, 0.29, 0.085), Vector3(side * 0.46, 0.72, strap_z))
			PlaceholderPalette.sphere(root, &"gold", 0.04, 0.07, Vector3(side * 0.595, 0.72, strap_z), Vector3.ZERO, 5, 2)
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.235, 0.38, 0.11), Vector3(side * 0.46, 0.99, -0.16))
		# Trunnion caps clamping the barrel to the cheek tops.
		PlaceholderPalette.cylinder(root, &"iron_dark", 0.13, 0.13, 0.12, Vector3(side * 0.61, 1.16, -0.16), Vector3(0.0, 0.0, 90.0), 9)
		PlaceholderPalette.sphere(root, &"gold_bright", 0.055, 0.09, Vector3(side * 0.68, 1.16, -0.16), Vector3.ZERO, 6, 2)
	for beam_z: float in [-0.82, 0.0, 0.74]:
		PlaceholderPalette.box(root, &"wood", Vector3(0.96, 0.20, 0.22), Vector3(0.0, 0.64, beam_z))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.10, 0.24, 0.24), Vector3(0.0, 0.64, beam_z))
	# Four spoked wheels with iron tyres and log-end hubs.
	for side: float in [-1.0, 1.0]:
		for wheel_z: float in [-0.68, 0.62]:
			var hub := Vector3(side * 0.72, 0.42, wheel_z)
			PlaceholderPalette.cylinder(root, &"wood_dark", 0.40, 0.40, 0.19, hub, Vector3(0.0, 0.0, 90.0), 12)
			PlaceholderPalette.torus(root, &"iron_dark", 0.35, 0.43, hub, Vector3(0.0, 0.0, 90.0), 12, 4)
			PlaceholderPalette.cylinder(root, &"log_end", 0.13, 0.13, 0.25, hub, Vector3(0.0, 0.0, 90.0), 8)
			PlaceholderPalette.cylinder(root, &"iron_dark", 0.055, 0.055, 0.28, hub, Vector3(0.0, 0.0, 90.0), 6)
			for spoke_i: int in range(4):
				PlaceholderPalette.box(root, &"wood_light", Vector3(0.21, 0.72, 0.085), hub, Vector3(45.0 * float(spoke_i), 0.0, 0.0))
		PlaceholderPalette.cylinder(root, &"iron_dark", 0.065, 0.065, 0.34, Vector3(side * 0.60, 0.42, -0.68), Vector3(0.0, 0.0, 90.0), 6)
		PlaceholderPalette.cylinder(root, &"iron_dark", 0.065, 0.065, 0.34, Vector3(side * 0.60, 0.42, 0.62), Vector3(0.0, 0.0, 90.0), 6)
	# Bombard barrel: banded bronze tube, iron breech, domed cascabel and soot-black bore.
	var barrel := PlaceholderPalette.group(root, "BombardBarrel", Vector3(0.0, 1.22, -0.16), Vector3(-28.0, 0.0, 0.0))
	PlaceholderPalette.cylinder(barrel, &"iron_dark", 0.38, 0.38, 0.60, Vector3(0.0, 0.0, -0.62), Vector3(90.0, 0.0, 0.0), 12)
	PlaceholderPalette.sphere(barrel, &"iron_dark", 0.36, 0.70, Vector3(0.0, 0.0, -0.90), Vector3.ZERO, 12, 5)
	PlaceholderPalette.cylinder(barrel, &"bronze", 0.085, 0.13, 0.24, Vector3(0.0, 0.0, -1.16), Vector3(90.0, 0.0, 0.0), 8)
	PlaceholderPalette.sphere(barrel, &"gold", 0.125, 0.24, Vector3(0.0, 0.0, -1.30), Vector3.ZERO, 8, 4)
	PlaceholderPalette.torus(barrel, &"iron_dark", 0.09, 0.16, Vector3(0.0, 0.0, -1.08), Vector3(90.0, 0.0, 0.0), 10, 4)
	for hoop_z: float in [-0.88, -0.62, -0.34]:
		PlaceholderPalette.torus(barrel, &"iron_dark", 0.36, 0.425, Vector3(0.0, 0.0, hoop_z), Vector3(90.0, 0.0, 0.0), 12, 4)
	PlaceholderPalette.cylinder(barrel, &"bronze", 0.285, 0.34, 1.12, Vector3(0.0, 0.0, 0.22), Vector3(90.0, 0.0, 0.0), 12)
	for hoop_z: float in [-0.20, 0.14, 0.48, 0.80]:
		PlaceholderPalette.torus(barrel, &"iron_dark", 0.29, 0.355, Vector3(0.0, 0.0, hoop_z), Vector3(90.0, 0.0, 0.0), 12, 4)
	for trim_z: float in [0.02, 0.64]:
		PlaceholderPalette.torus(barrel, &"gold", 0.295, 0.33, Vector3(0.0, 0.0, trim_z), Vector3(90.0, 0.0, 0.0), 12, 4)
	PlaceholderPalette.cylinder(barrel, &"team_blue", 0.322, 0.326, 0.22, Vector3(0.0, 0.0, 0.26), Vector3(90.0, 0.0, 0.0), 12)
	PlaceholderPalette.torus(barrel, &"team_blue_light", 0.318, 0.332, Vector3(0.0, 0.0, 0.26), Vector3(90.0, 0.0, 0.0), 12, 4)
	PlaceholderPalette.cylinder(barrel, &"bronze", 0.375, 0.30, 0.28, Vector3(0.0, 0.0, 0.94), Vector3(90.0, 0.0, 0.0), 12)
	PlaceholderPalette.torus(barrel, &"gold", 0.34, 0.395, Vector3(0.0, 0.0, 0.84), Vector3(90.0, 0.0, 0.0), 12, 4)
	PlaceholderPalette.torus(barrel, &"iron_dark", 0.32, 0.405, Vector3(0.0, 0.0, 1.07), Vector3(90.0, 0.0, 0.0), 12, 4)
	PlaceholderPalette.cylinder(barrel, &"soot", 0.245, 0.245, 0.07, Vector3(0.0, 0.0, 1.085), Vector3(90.0, 0.0, 0.0), 12)
	PlaceholderPalette.sphere(barrel, &"soot", 0.20, 0.34, Vector3(0.0, 0.0, 1.02), Vector3.ZERO, 10, 4)
	PlaceholderPalette.box(barrel, &"iron_dark", Vector3(0.085, 0.075, 0.72), Vector3(0.0, 0.315, 0.22))
	PlaceholderPalette.box(barrel, &"gold_bright", Vector3(0.10, 0.045, 0.14), Vector3(0.0, 0.365, 0.84))
	PlaceholderPalette.cylinder(barrel, &"iron_dark", 0.13, 0.13, 0.20, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, 90.0), 8)
	PlaceholderPalette.cylinder(barrel, &"iron_dark", 0.055, 0.055, 0.09, Vector3(0.0, 0.40, -0.36), Vector3.ZERO, 7)
	PlaceholderPalette.sphere(barrel, &"ember_red", 0.055, 0.08, Vector3(0.0, 0.455, -0.36), Vector3.ZERO, 6, 2)
	PlaceholderPalette.cylinder(barrel, &"rope", 0.022, 0.022, 0.30, Vector3(0.09, 0.50, -0.42), Vector3(24.0, 0.0, -28.0), 5)
	PlaceholderPalette.sphere(barrel, &"flame_orange", 0.045, 0.08, Vector3(0.17, 0.60, -0.40), Vector3.ZERO, 5, 2)
	# Slow-match smoke curling up from the breech (attached in root space).
	for puff: Array in [[Vector3(0.02, 1.58, -0.60), 0.085], [Vector3(0.14, 1.74, -0.66), 0.12], [Vector3(0.04, 1.94, -0.72), 0.15], [Vector3(-0.10, 2.12, -0.78), 0.11], [Vector3(-0.18, 2.26, -0.84), 0.075]]:
		PlaceholderPalette.sphere(root, &"smoke", float(puff[1]), float(puff[1]) * 1.8, puff[0], Vector3.ZERO, 7, 3)
	# Elevating wedge and hand-screw under the breech, with a brass turn wheel.
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.44, 0.20, 0.34), Vector3(0.0, 0.86, -0.76))
	PlaceholderPalette.cylinder(root, &"iron_dark", 0.04, 0.04, 0.42, Vector3(0.0, 0.66, -0.96), Vector3(0.0, 0.0, 0.0), 6)
	PlaceholderPalette.torus(root, &"gold", 0.09, 0.14, Vector3(0.0, 0.52, -0.96), Vector3(90.0, 0.0, 0.0), 10, 4)
	# Rammer and sponge pole leaning on the right flank.
	_add_taut_line(root, "RammerPole", &"wood_light", Vector3(1.0, 0.06, 0.28), Vector3(0.62, 1.94, -0.06), 0.07)
	PlaceholderPalette.sphere(root, &"fur_dark", 0.14, 0.30, Vector3(0.98, 0.19, 0.255), Vector3.ZERO, 7, 3)
	PlaceholderPalette.sphere(root, &"fur", 0.12, 0.26, Vector3(0.99, 0.16, 0.262), Vector3.ZERO, 7, 3)
	PlaceholderPalette.cylinder(root, &"iron_dark", 0.12, 0.12, 0.14, Vector3(0.63, 1.86, -0.04), Vector3(0.0, 0.0, 14.0), 8)
	PlaceholderPalette.sphere(root, &"gold_bright", 0.05, 0.09, Vector3(0.60, 1.99, -0.06), Vector3.ZERO, 5, 2)
	# Powder keg on the left rear with iron hoops, blue lozenge and a stub of fuse.
	var keg := Vector3(-0.82, 0.0, -0.80)
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.24, 0.25, 0.58, _above(keg, 0.29), Vector3.ZERO, 10)
	PlaceholderPalette.cylinder(root, &"wood_light", 0.20, 0.20, 0.04, _above(keg, 0.59), Vector3.ZERO, 10)
	for hoop_y: float in [0.12, 0.46]:
		PlaceholderPalette.torus(root, &"iron_dark", 0.255, 0.285, _above(keg, hoop_y), Vector3.ZERO, 10, 4)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.16, 0.16, 0.04), Vector3(-0.82, 0.29, -0.545), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.045, 0.06, Vector3(-0.82, 0.29, -0.54), Vector3.ZERO, 5, 2)
	PlaceholderPalette.cylinder(root, &"rope", 0.025, 0.03, 0.20, Vector3(-0.76, 0.66, -0.76), Vector3(0.0, 0.0, -24.0), 5)
	# Open ammunition crate of stone shot on the right rear.
	PlaceholderPalette.box(root, &"plank", Vector3(0.52, 0.26, 0.46), Vector3(0.82, 0.13, -0.84))
	PlaceholderPalette.box(root, &"soot", Vector3(0.44, 0.05, 0.38), Vector3(0.82, 0.26, -0.84))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.56, 0.07, 0.06), Vector3(0.82, 0.27, -0.84 + side * 0.21))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.06, 0.07, 0.48), Vector3(0.82 + side * 0.24, 0.27, -0.84))
	PlaceholderPalette.sphere(root, &"rock", 0.125, 0.24, Vector3(0.70, 0.33, -0.88), Vector3.ZERO, 7, 3)
	PlaceholderPalette.sphere(root, &"rock_dark", 0.12, 0.23, Vector3(0.93, 0.32, -0.86), Vector3.ZERO, 7, 3)
	PlaceholderPalette.sphere(root, &"rock_light", 0.12, 0.23, Vector3(0.82, 0.32, -0.73), Vector3.ZERO, 7, 3)
	PlaceholderPalette.sphere(root, &"rock", 0.125, 0.24, Vector3(0.83, 0.50, -0.85), Vector3.ZERO, 7, 3)
	# Tall blue-and-gold gunner's pennant on the rear left corner.
	Wave2CharacterFactory._add_pennant(root, "BombardPennant", Vector3(-0.50, 1.16, -0.96), Vector3(0.0, 0.0, 8.0), 1.56, 0.58)
	return root


static func _above(base: Vector3, height: float) -> Vector3:
	return Vector3(base.x, base.y + height, base.z)
