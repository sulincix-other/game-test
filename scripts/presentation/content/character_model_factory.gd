class_name CharacterModelFactory
extends RefCounted
## Builds primitive-only low-poly character placeholder models.
##
## Each builder returns a fresh Node3D facing +Z with feet resting on y = 0.
## Models contain only Node3D / MeshInstance3D nodes: no scripts, no physics,
## no gameplay state. Humans are roughly 1.8-2.1 m tall; cavalry, catapult and
## the commander's banner are larger by design.



## Returns a new model for a known character key, or null for an unknown key.
static func build(key: StringName) -> Node3D:
	match key:
		&"hero.knight":
			return _build_knight()
		&"hero.ranger":
			return _build_ranger()
		&"hero.rogue":
			return _build_rogue()
		&"hero.commander":
			return _build_commander()
		&"unit.militia":
			return _build_militia()
		&"unit.swordsman":
			return _build_swordsman()
		&"unit.spearman":
			return _build_spearman()
		&"unit.archer":
			return _build_archer()
		&"unit.crossbowman":
			return _build_crossbowman()
		&"unit.cavalry":
			return _build_cavalry()
		&"unit.catapult":
			return _build_catapult()
		&"unit.healer":
			return _build_healer()
		&"unit.worker":
			return _build_worker()
		&"unit.man_at_arms":
			return _build_man_at_arms()
		&"unit.halberdier":
			return _build_halberdier()
		&"unit.berserker":
			return _build_berserker()
		&"unit.skirmisher":
			return _build_skirmisher()
		&"unit.longbowman":
			return _build_longbowman()
		&"unit.scout":
			return _build_scout()
		&"unit.lancer":
			return _build_lancer()
		&"unit.war_hound":
			return _build_war_hound()
		&"unit.ballista":
			return _build_ballista()
		&"unit.banner_bearer":
			return _build_banner_bearer()
		&"unit.rogue", &"unit.mercenary", &"unit.slinger", &"unit.horse_archer", &"unit.pikeman", &"unit.marksman", &"unit.knight", &"unit.royal_guard", &"unit.battle_mage", &"unit.alchemist", &"unit.trebuchet", &"unit.battering_ram", &"unit.fire_thrower", &"unit.paladin", &"unit.champion":
			return RosterCharacterFactory.build(key)
		&"unit.fishing_boat", &"unit.war_galley", &"unit.ram_ship", &"unit.fire_ship", &"unit.flagship":
			return NavalModelFactory.build(key)
		&"unit.scout_skiff", &"unit.merchant_cog", &"unit.ballista_galley", &"unit.turtle_ship", &"unit.bombard_galleon", &"unit.transport_ship":
			return NavalExpansionFactory.build(key)
		&"unit.hunter", &"unit.axeman", &"unit.outrider", &"unit.foot_knight", &"unit.templar", &"unit.cataphract", &"unit.monk", &"unit.war_priest", &"unit.scorpion", &"unit.bombard", &"unit.assassin", &"unit.archmage", &"unit.dragoon", &"unit.legionnaire", &"unit.warlord":
			return Wave2CharacterFactory.build(key)
		&"unit.dawnblade", &"unit.luminarch", &"unit.ironbreaker", &"unit.runebreaker", &"unit.thornstalker", &"unit.stagrider", &"unit.dune_lancer", &"unit.sandcaller":
			return NationCharacterFactory.build(key)
		&"unit.priest":
			return SharedCharacterFactory.build(key)
		_:
			push_warning("CharacterModelFactory: unknown character key '%s'." % String(key))
			return null


# --- Shared humanoid helpers ------------------------------------------------

static func _new_root(node_name: String) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	return root


## Pivoted leg group at the hip: rotations swing the whole leg column, while
## the boxes keep their exact rest-pose world transform and added AABB.
static func _rider_pivot(root: Node3D, leg_x: float, pivot_y: float) -> Node3D:
	var suffix: String = "Left" if leg_x < 0.0 else "Right"
	return PlaceholderPalette.group(root, "RiderLeg" + suffix, Vector3(leg_x, pivot_y, 0.0))


## Quadruped leg pivot (front = +Z, left = -X). Named QuadLegFL/FR/RL/RR so
## [UnitGaitRules] can drive the diagonal trot pairs without touching weapons.
static func _quad_pivot_name(leg_x: float, end_z: float) -> String:
	return "QuadLeg" + ("F" if end_z > 0.0 else "R") + ("L" if leg_x < 0.0 else "R")


static func _quad_pivot(root: Node3D, leg_x: float, end_z: float, pivot_y: float) -> Node3D:
	return PlaceholderPalette.group(root, _quad_pivot_name(leg_x, end_z), Vector3(leg_x, pivot_y, end_z))


static func _quad_pivot_node(root: Node3D, leg_x: float, end_z: float) -> Node3D:
	return root.get_node_or_null(_quad_pivot_name(leg_x, end_z)) as Node3D


## Adds a box to [param pivot] using its original root-space rest position.
static func _box_on_pivot(pivot: Node3D, mat_id: StringName, size: Vector3, rest_pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, node_name: String = "Box") -> MeshInstance3D:
	return PlaceholderPalette.box(pivot, mat_id, size, rest_pos - pivot.position, rot_deg, node_name)


static func _add_legs(root: Node3D, leg_mat: StringName, boot_mat: StringName, hip_y: float = 0.84, spread: float = 0.15, leg_width: float = 0.17) -> void:
	var leg_height: float = hip_y - 0.14
	for side: float in [-1.0, 1.0]:
		var x: float = side * spread
		var side_name: String = "Left" if side < 0.0 else "Right"
		var leg_pivot: Node3D = PlaceholderPalette.group(root, "Leg" + side_name, Vector3(x, hip_y, 0.0))
		_box_on_pivot(leg_pivot, leg_mat, Vector3(leg_width, leg_height, leg_width + 0.03), Vector3(x, 0.14 + leg_height * 0.5, 0.0))
		# Knee cop and thigh highlight give the leg a readable joint at RTS zoom.
		_box_on_pivot(leg_pivot, boot_mat, Vector3(leg_width * 0.86, leg_height * 0.24, leg_width * 0.5), Vector3(x, 0.14 + leg_height * 0.52, leg_width * 0.5 + 0.02))
		# Tall boot shaft, folded cuff and squared toe.
		_box_on_pivot(leg_pivot, boot_mat, Vector3(leg_width + 0.035, leg_height * 0.34, leg_width + 0.05), Vector3(x, 0.14 + leg_height * 0.17, 0.0))
		_box_on_pivot(leg_pivot, &"leather_dark", Vector3(leg_width + 0.07, 0.06, leg_width + 0.08), Vector3(x, 0.14 + leg_height * 0.34, 0.0))
		_box_on_pivot(leg_pivot, boot_mat, Vector3(leg_width + 0.05, 0.15, leg_width + 0.13), Vector3(x, 0.075, 0.045))
		_box_on_pivot(leg_pivot, boot_mat, Vector3(leg_width - 0.01, 0.11, 0.10), Vector3(x, 0.06, leg_width * 0.5 + 0.13))


## Arm pivot at the shoulder; arm hangs along local -Y so rotations pose it.
## Hand center sits at local (0, -(length + 0.05), 0).
static func _add_arm(root: Node3D, node_name: String, side: float, rot_deg: Vector3, sleeve_mat: StringName, hand_mat: StringName, length: float = 0.58, thickness: float = 0.16, shoulder_x: float = 0.39, shoulder_y: float = 1.40) -> Node3D:
	var pivot := PlaceholderPalette.group(root, node_name, Vector3(side * shoulder_x, shoulder_y, 0.0), rot_deg)
	# Rounded shoulder cap, upper sleeve, rolled cuff and gauntlet hand.
	PlaceholderPalette.sphere(pivot, sleeve_mat, thickness * 0.66, thickness * 1.44, Vector3.ONE * 0.0, Vector3.ZERO, 7, 3)
	PlaceholderPalette.box(pivot, sleeve_mat, Vector3(thickness, length, thickness), Vector3(0.0, -length * 0.5, 0.0))
	PlaceholderPalette.box(pivot, hand_mat, Vector3(thickness * 1.06, 0.09, thickness * 1.06), Vector3(0.0, -length + 0.02, 0.0))
	PlaceholderPalette.box(pivot, hand_mat, Vector3(thickness * 0.92, 0.16, thickness * 0.92), Vector3(0.0, -length - 0.06, 0.0))
	return pivot


static func _add_head(root: Node3D, center_y: float = 1.66) -> void:
	PlaceholderPalette.box(root, &"skin", Vector3(0.32, 0.32, 0.32), Vector3(0.0, center_y, 0.0))
	# Neck, nose, eyes, brow shadow and a hair cap behind the crown.
	PlaceholderPalette.box(root, &"skin", Vector3(0.16, 0.12, 0.16), Vector3(0.0, center_y - 0.20, 0.0))
	PlaceholderPalette.box(root, &"skin", Vector3(0.07, 0.09, 0.08), Vector3(0.0, center_y - 0.03, 0.185))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.065, 0.045, 0.03), Vector3(-0.085, center_y + 0.035, 0.166))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.065, 0.045, 0.03), Vector3(0.085, center_y + 0.035, 0.166))
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.345, 0.16, 0.34), Vector3(0.0, center_y + 0.09, -0.03))
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.34, 0.22, 0.12), Vector3(0.0, center_y - 0.03, -0.13))


## Upright sword with its grip centered at the group origin, blade along +Y.
static func _add_sword(root: Node3D, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, blade_length: float = 0.92, with_pommel: bool = true) -> Node3D:
	var sword := PlaceholderPalette.group(root, "Sword", pos, rot_deg)
	PlaceholderPalette.box(sword, &"leather_dark", Vector3(0.07, 0.22, 0.07), Vector3.ZERO)
	PlaceholderPalette.box(sword, &"leather", Vector3(0.082, 0.03, 0.082), Vector3(0.0, 0.03, 0.0))
	PlaceholderPalette.box(sword, &"leather", Vector3(0.082, 0.03, 0.082), Vector3(0.0, -0.03, 0.0))
	if with_pommel:
		PlaceholderPalette.sphere(sword, &"gold_bright", 0.06, 0.12, Vector3(0.0, -0.14, 0.0))
		var gem_mat: StringName = &"team_blue_light" if with_pommel else &"gold"
		PlaceholderPalette.box(sword, gem_mat, Vector3(0.035, 0.035, 0.13), Vector3(0.0, -0.14, 0.0))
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
static func _add_dagger(parent: Node3D, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> Node3D:
	var dagger := PlaceholderPalette.group(parent, "Dagger", pos, rot_deg)
	PlaceholderPalette.box(dagger, &"leather_dark", Vector3(0.055, 0.16, 0.055), Vector3.ZERO)
	PlaceholderPalette.box(dagger, &"gold", Vector3(0.18, 0.05, 0.07), Vector3(0.0, -0.10, 0.0))
	PlaceholderPalette.box(dagger, &"steel_light", Vector3(0.07, 0.40, 0.04), Vector3(0.0, -0.33, 0.0))
	PlaceholderPalette.prism(dagger, &"steel_light", Vector3(0.07, 0.16, 0.04), Vector3(0.0, -0.61, 0.0), Vector3(0.0, 0.0, 180.0))
	return dagger


## Recurve bow in the local XY plane: grip at origin, stave curving to -X and
## the string running vertically at x = -0.38. Caller positions the group.
static func _add_bow(root: Node3D, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, scale_factor: float = 1.0) -> Node3D:
	var bow := PlaceholderPalette.group(root, "Bow", pos, rot_deg)
	bow.scale = Vector3.ONE * scale_factor
	PlaceholderPalette.box(bow, &"leather", Vector3(0.08, 0.26, 0.08), Vector3.ZERO)
	PlaceholderPalette.box(bow, &"gold", Vector3(0.09, 0.05, 0.09), Vector3(0.0, 0.10, 0.0))
	PlaceholderPalette.box(bow, &"gold", Vector3(0.09, 0.05, 0.09), Vector3(0.0, -0.10, 0.0))
	for sign_y: float in [-1.0, 1.0]:
		PlaceholderPalette.box(bow, &"wood_light", Vector3(0.06, 0.38, 0.06), Vector3(-0.065, sign_y * 0.278, 0.0), Vector3(0.0, 0.0, sign_y * 20.0))
		PlaceholderPalette.box(bow, &"wood", Vector3(0.072, 0.10, 0.072), Vector3(-0.045, sign_y * 0.19, 0.0), Vector3(0.0, 0.0, sign_y * 20.0))
		PlaceholderPalette.box(bow, &"wood_light", Vector3(0.055, 0.34, 0.055), Vector3(-0.26, sign_y * 0.566, 0.0), Vector3(0.0, 0.0, sign_y * 52.0))
		# Curved horn nock at each bow tip.
		PlaceholderPalette.box(bow, &"bone", Vector3(0.07, 0.09, 0.062), Vector3(-0.41, sign_y * 0.71, 0.0), Vector3(0.0, 0.0, sign_y * 24.0))
		PlaceholderPalette.box(bow, &"team_blue", Vector3(0.065, 0.12, 0.065), Vector3(-0.34, sign_y * 0.62, 0.0), Vector3(0.0, 0.0, sign_y * 52.0))
	PlaceholderPalette.box(bow, &"cloth_cream", Vector3(0.02, 1.32, 0.02), Vector3(-0.38, 0.0, 0.0))
	return bow


## Quiver with two fletched arrows, lying along local +Y.
static func _add_quiver(parent: Node3D, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> Node3D:
	var quiver := PlaceholderPalette.group(parent, "Quiver", pos, rot_deg)
	PlaceholderPalette.box(quiver, &"leather", Vector3(0.17, 0.58, 0.17), Vector3.ZERO)
	PlaceholderPalette.box(quiver, &"leather_dark", Vector3(0.20, 0.08, 0.20), Vector3(0.0, 0.27, 0.0))
	PlaceholderPalette.box(quiver, &"gold", Vector3(0.19, 0.045, 0.19), Vector3(0.0, -0.12, 0.0))
	PlaceholderPalette.box(quiver, &"leather_dark", Vector3(0.05, 0.66, 0.20), Vector3(0.0, 0.04, 0.0), Vector3(0.0, 0.0, 24.0))
	var arrow_offsets: Array[Vector3] = [Vector3(0.0, 0.41, -0.03), Vector3(-0.035, 0.38, 0.04), Vector3(0.04, 0.39, 0.015)]
	for offset: Vector3 in arrow_offsets:
		PlaceholderPalette.box(quiver, &"wood_light", Vector3(0.03, 0.28, 0.03), offset)
		PlaceholderPalette.box(quiver, &"cloth_cream", Vector3(0.065, 0.11, 0.03), offset + Vector3(0.0, 0.15, 0.0), Vector3(0.0, 0.0, 18.0))
		PlaceholderPalette.box(quiver, &"team_blue", Vector3(0.075, 0.035, 0.035), offset + Vector3(0.0, 0.19, 0.0))
	return quiver


# --- Heroes ----------------------------------------------------------------

static func _build_knight() -> Node3D:
	var root := _new_root("KnightHeroModel")
	_add_legs(root, &"steel_dark", &"iron_dark")
	PlaceholderPalette.box(root, &"steel", Vector3(0.62, 0.60, 0.36), Vector3(0.0, 1.16, 0.0))
	# Blue tabard with gold trim and emblem.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.36, 0.82, 0.06), Vector3(0.0, 0.98, 0.20))
	PlaceholderPalette.box(root, &"gold", Vector3(0.38, 0.08, 0.075), Vector3(0.0, 0.60, 0.20))
	PlaceholderPalette.box(root, &"gold", Vector3(0.14, 0.14, 0.075), Vector3(0.0, 1.16, 0.205))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.66, 0.10, 0.40), Vector3(0.0, 0.86, 0.0))
	PlaceholderPalette.sphere(root, &"steel_light", 0.18, 0.30, Vector3(-0.43, 1.44, 0.0))
	PlaceholderPalette.sphere(root, &"steel_light", 0.18, 0.30, Vector3(0.43, 1.44, 0.0))
	_add_head(root, 1.66)
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.40, 0.28, 0.40), Vector3(0.0, 1.82, 0.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.34, 0.07, 0.05), Vector3(0.0, 1.72, 0.205))
	PlaceholderPalette.prism(root, &"team_blue", Vector3(0.10, 0.26, 0.46), Vector3(0.0, 2.06, -0.02))
	PlaceholderPalette.sphere(root, &"gold", 0.06, 0.12, Vector3(0.0, 2.20, -0.02), Vector3.ZERO, 5, 2)
	# Arms: shield arm forward-left, sword arm raised forward-right.
	_add_arm(root, "ArmLeft", -1.0, Vector3(-30.0, 0.0, -22.0), &"steel", &"steel_dark")
	_add_arm(root, "ArmRight", 1.0, Vector3(-38.0, 0.0, 16.0), &"steel", &"steel_dark")
	_add_sword(root, Vector3(0.56, 0.93, 0.40), Vector3(6.0, 0.0, -6.0))
	# Heater shield: blue field, gold rim, lower point and boss.
	var shield := PlaceholderPalette.group(root, "Shield", Vector3(-0.56, 1.02, 0.34), Vector3(0.0, -20.0, -4.0))
	PlaceholderPalette.box(shield, &"team_blue", Vector3(0.52, 0.56, 0.08), Vector3(0.0, 0.10, 0.0))
	PlaceholderPalette.prism(shield, &"team_blue", Vector3(0.52, 0.30, 0.08), Vector3(0.0, -0.33, 0.0), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.58, 0.08, 0.10), Vector3(0.0, 0.40, 0.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.08, 0.52, 0.095), Vector3(0.0, 0.10, 0.005))
	PlaceholderPalette.box(shield, &"team_blue_light", Vector3(0.30, 0.30, 0.085), Vector3(0.0, 0.10, 0.045), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.cylinder(shield, &"gold_bright", 0.10, 0.10, 0.07, Vector3(0.0, 0.10, 0.075), Vector3(90.0, 0.0, 0.0), 6)
	PlaceholderPalette.box(shield, &"team_blue_light", Vector3(0.07, 0.07, 0.09), Vector3(0.0, 0.10, 0.09))
	# Beauty pass: royal cape with gold hem, tassets, layered pauldrons and a plumed helm.
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.80, 1.14, 0.09), Vector3(0.0, 0.96, -0.25), Vector3(9.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.46, 1.06, 0.05), Vector3(0.0, 0.98, -0.30), Vector3(9.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.82, 0.09, 0.10), Vector3(0.0, 0.42, -0.34), Vector3(9.0, 0.0, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.24, 0.34, 0.07), Vector3(side * 0.17, 0.74, 0.20))
		PlaceholderPalette.box(root, &"gold", Vector3(0.26, 0.06, 0.08), Vector3(side * 0.17, 0.90, 0.205))
		PlaceholderPalette.box(root, &"gold", Vector3(0.30, 0.07, 0.28), Vector3(side * 0.43, 1.59, 0.0))
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.10, 0.24, 0.30), Vector3(side * 0.25, 1.70, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.30, 0.10, 0.06), Vector3(0.0, 1.58, 0.205))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.26, 0.20, 0.07), Vector3(0.0, 1.70, 0.21))
	for bar_x: float in [-0.08, 0.0, 0.08]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.035, 0.16, 0.035), Vector3(bar_x, 1.70, 0.245))
	# Layered plume: tall centre feather flanked by lighter and darker quills.
	PlaceholderPalette.prism(root, &"team_blue_light", Vector3(0.08, 0.38, 0.30), Vector3(0.0, 2.10, 0.0))
	PlaceholderPalette.prism(root, &"team_blue_dark", Vector3(0.10, 0.30, 0.22), Vector3(0.0, 2.02, -0.20), Vector3(-24.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.10, 0.07, 0.34), Vector3(0.0, 1.97, 0.0))
	return root


static func _build_ranger() -> Node3D:
	var root := _new_root("RangerHeroModel")
	_add_legs(root, &"leather", &"leather_dark")
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.56, 0.60, 0.32), Vector3(0.0, 1.16, 0.0))
	PlaceholderPalette.box(root, &"forest_dark", Vector3(0.58, 0.22, 0.36), Vector3(0.0, 0.82, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.60, 0.09, 0.40), Vector3(0.0, 0.94, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.10, 0.09, 0.05), Vector3(0.0, 0.94, 0.205))
	PlaceholderPalette.box(root, &"leather_light", Vector3(0.08, 0.72, 0.05), Vector3(0.0, 1.18, 0.175), Vector3(0.0, 0.0, 32.0))
	# Cloak with lighter lining and gold hem, leaf-clasp mantle.
	PlaceholderPalette.box(root, &"forest_dark", Vector3(0.70, 1.26, 0.10), Vector3(0.0, 0.96, -0.25), Vector3(8.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.36, 1.20, 0.05), Vector3(0.0, 0.94, -0.30), Vector3(8.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.72, 0.07, 0.10), Vector3(0.0, 0.36, -0.35), Vector3(8.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.76, 0.18, 0.46), Vector3(0.0, 1.43, -0.02))
	PlaceholderPalette.box(root, &"forest_light", Vector3(0.80, 0.07, 0.48), Vector3(0.0, 1.34, -0.02))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.08, 0.14, Vector3(-0.34, 1.44, 0.16))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.08, 0.14, Vector3(0.34, 1.44, 0.16))
	# Hood opens at the front so the face shows; feathered cap crest sweeps back.
	_add_head(root, 1.66)
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.42, 0.26, 0.34), Vector3(0.0, 1.82, -0.06))
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.08, 0.30, 0.34), Vector3(-0.21, 1.74, -0.03))
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.08, 0.30, 0.34), Vector3(0.21, 1.74, -0.03))
	PlaceholderPalette.prism(root, &"forest_dark", Vector3(0.30, 0.26, 0.30), Vector3(0.0, 2.06, -0.12), Vector3(-18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"forest_dark", Vector3(0.44, 0.07, 0.08), Vector3(0.0, 1.92, 0.10))
	PlaceholderPalette.box(root, &"gold", Vector3(0.06, 0.30, 0.05), Vector3(0.22, 2.02, 0.0), Vector3(0.0, 0.0, 28.0))
	# Leather bracers and a hip quiver of spare arrows.
	_add_arm(root, "ArmLeft", -1.0, Vector3(-35.0, 0.0, -25.0), &"forest_green", &"leather_light")
	_add_arm(root, "ArmRight", 1.0, Vector3(-10.0, 0.0, 10.0), &"forest_green", &"leather_light")
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.50, 0.09, 0.38), Vector3(0.0, 0.84, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.12, 0.10, 0.06), Vector3(0.08, 0.84, 0.195))
	PlaceholderPalette.box(root, &"leather", Vector3(0.16, 0.24, 0.14), Vector3(-0.27, 0.80, 0.08))
	_add_quiver(root, Vector3(0.20, 1.15, -0.30), Vector3(0.0, 0.0, -20.0))
	_add_bow(root, Vector3(-0.68, 1.0, 0.34), Vector3(0.0, 30.0, -6.0))
	return root


static func _build_rogue() -> Node3D:
	var root := _new_root("RogueHeroModel")
	_add_legs(root, &"rogue_dark", &"rogue_mid")
	PlaceholderPalette.box(root, &"rogue_mid", Vector3(0.54, 0.58, 0.30), Vector3(0.0, 1.16, 0.0))
	PlaceholderPalette.box(root, &"rogue_dark", Vector3(0.56, 0.24, 0.34), Vector3(0.0, 0.82, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.58, 0.09, 0.36), Vector3(0.0, 0.93, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.10, 0.09, 0.05), Vector3(0.0, 0.93, 0.19))
	PlaceholderPalette.box(root, &"leather_light", Vector3(0.07, 0.70, 0.05), Vector3(0.0, 1.20, 0.165), Vector3(0.0, 0.0, -34.0))
	# Blue scarf and trailing tail keep the rogue readable as a team unit.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.42, 0.14, 0.38), Vector3(0.0, 1.49, 0.0))
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.12, 0.52, 0.05), Vector3(-0.16, 1.20, -0.22), Vector3(12.0, 0.0, 8.0))
	PlaceholderPalette.box(root, &"rogue_plum", Vector3(0.20, 0.12, 0.26), Vector3(-0.38, 1.45, 0.0))
	PlaceholderPalette.box(root, &"rogue_plum", Vector3(0.20, 0.12, 0.26), Vector3(0.38, 1.45, 0.0))
	# Face wrap, hood and swept point.
	_add_head(root, 1.68)
	PlaceholderPalette.box(root, &"rogue_dark", Vector3(0.35, 0.13, 0.35), Vector3(0.0, 1.60, 0.0))
	PlaceholderPalette.box(root, &"rogue_mid", Vector3(0.38, 0.10, 0.35), Vector3(0.0, 1.71, 0.0))
	PlaceholderPalette.box(root, &"rogue_dark", Vector3(0.42, 0.24, 0.38), Vector3(0.0, 1.87, -0.05))
	PlaceholderPalette.box(root, &"rogue_mid", Vector3(0.42, 0.08, 0.39), Vector3(0.0, 1.84, -0.05))
	PlaceholderPalette.prism(root, &"rogue_mid", Vector3(0.26, 0.24, 0.30), Vector3(0.0, 2.07, -0.15), Vector3(-24.0, 0.0, 0.0))
	PlaceholderPalette.prism(root, &"royal_purple", Vector3(0.14, 0.20, 0.20), Vector3(0.0, 2.02, -0.24), Vector3(-50.0, 0.0, 0.0))
	# Royal-purple half cape pinned with a silver clasp, belt pouches and a bandolier.
	PlaceholderPalette.box(root, &"royal_purple", Vector3(0.52, 0.96, 0.07), Vector3(-0.10, 1.00, -0.235), Vector3(9.0, 0.0, 4.0))
	PlaceholderPalette.box(root, &"rogue_mid", Vector3(0.20, 0.86, 0.05), Vector3(-0.18, 0.98, -0.27), Vector3(9.0, 0.0, 4.0))
	PlaceholderPalette.sphere(root, &"steel_light", 0.075, 0.13, Vector3(-0.34, 1.47, 0.14))
	PlaceholderPalette.sphere(root, &"steel_light", 0.075, 0.13, Vector3(0.34, 1.47, 0.14))
	PlaceholderPalette.box(root, &"leather_light", Vector3(0.09, 0.74, 0.05), Vector3(0.06, 1.18, 0.195), Vector3(0.0, 0.0, -34.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.15, 0.20, 0.13), Vector3(0.30, 0.80, 0.05))
	PlaceholderPalette.box(root, &"leather", Vector3(0.14, 0.18, 0.12), Vector3(-0.30, 0.80, 0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.08, 0.08, 0.05), Vector3(0.30, 0.88, 0.11))
	# Splayed arms with pouched sleeves, purple armbands and twin daggers.
	var arm_left: Node3D = _add_arm(root, "ArmLeft", -1.0, Vector3(-35.0, 0.0, -60.0), &"rogue_mid", &"rogue_dark")
	var arm_right: Node3D = _add_arm(root, "ArmRight", 1.0, Vector3(-35.0, 0.0, 60.0), &"rogue_mid", &"rogue_dark")
	PlaceholderPalette.box(arm_left, &"royal_purple", Vector3(0.20, 0.10, 0.20), Vector3(0.0, -0.22, 0.0))
	PlaceholderPalette.box(arm_right, &"royal_purple", Vector3(0.20, 0.10, 0.20), Vector3(0.0, -0.22, 0.0))
	_add_dagger(arm_left, Vector3(0.0, -0.64, 0.02), Vector3(0.0, 0.0, 8.0))
	_add_dagger(arm_right, Vector3(0.0, -0.64, 0.02), Vector3(0.0, 0.0, -8.0))
	return root


static func _build_commander() -> Node3D:
	var root := _new_root("CommanderHeroModel")
	_add_legs(root, &"steel_dark", &"iron_dark", 0.84, 0.17, 0.19)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.68, 0.60, 0.40), Vector3(0.0, 1.17, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.34, 0.16, 0.06), Vector3(0.0, 1.22, 0.215))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.44, 0.38, 0.07), Vector3(0.0, 0.80, 0.23))
	PlaceholderPalette.box(root, &"gold", Vector3(0.46, 0.08, 0.08), Vector3(0.0, 0.62, 0.23))
	PlaceholderPalette.box(root, &"gold", Vector3(0.72, 0.10, 0.44), Vector3(0.0, 0.88, 0.0))
	PlaceholderPalette.sphere(root, &"gold", 0.20, 0.34, Vector3(-0.47, 1.46, 0.0))
	PlaceholderPalette.sphere(root, &"gold", 0.20, 0.34, Vector3(0.47, 1.46, 0.0))
	# Helmet with gold brow band, visor slit and tall blue plume.
	_add_head(root, 1.68)
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.42, 0.28, 0.42), Vector3(0.0, 1.86, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.44, 0.07, 0.44), Vector3(0.0, 1.72, 0.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.34, 0.07, 0.05), Vector3(0.0, 1.82, 0.215))
	PlaceholderPalette.prism(root, &"team_blue", Vector3(0.12, 0.42, 0.36), Vector3(0.0, 2.20, -0.04))
	PlaceholderPalette.sphere(root, &"gold", 0.07, 0.14, Vector3(0.0, 2.42, -0.04), Vector3.ZERO, 5, 2)
	# Heavy arms: upright sword on the left, tall banner on the right.
	_add_arm(root, "ArmLeft", -1.0, Vector3(-40.0, 0.0, -20.0), &"steel", &"steel_dark", 0.58, 0.18, 0.42)
	_add_arm(root, "ArmRight", 1.0, Vector3(-25.0, 0.0, 24.0), &"steel", &"steel_dark", 0.58, 0.18, 0.42)
	_add_sword(root, Vector3(-0.61, 0.95, 0.40), Vector3(4.0, 0.0, 6.0), 1.0, true)
	var banner := PlaceholderPalette.group(root, "Banner", Vector3(0.66, 0.0, 0.24))
	PlaceholderPalette.cylinder(banner, &"wood_dark", 0.045, 0.06, 3.5, Vector3(0.0, 1.75, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(banner, &"gold", 0.09, 0.22, Vector3(0.0, 3.56, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(banner, &"team_blue", Vector3(0.86, 0.62, 0.06), Vector3(0.48, 3.0, 0.0))
	PlaceholderPalette.box(banner, &"gold", Vector3(0.90, 0.08, 0.07), Vector3(0.48, 3.33, 0.0))
	PlaceholderPalette.box(banner, &"gold", Vector3(0.90, 0.08, 0.07), Vector3(0.48, 2.67, 0.0))
	PlaceholderPalette.box(banner, &"gold", Vector3(0.20, 0.20, 0.08), Vector3(0.44, 3.0, 0.0), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(banner, &"gold_bright", Vector3(0.11, 0.11, 0.10), Vector3(0.44, 3.0, 0.0), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.prism(banner, &"team_blue_dark", Vector3(0.86, 0.30, 0.055), Vector3(0.48, 2.54, 0.0), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(banner, &"gold", Vector3(0.70, 0.05, 0.06), Vector3(0.48, 2.46, 0.0))
	# Beauty pass: long royal cape, gilded breastplate, layered pauldrons and crowned helm.
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.92, 1.32, 0.10), Vector3(0.0, 0.90, -0.27), Vector3(9.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"crimson", Vector3(0.50, 1.24, 0.05), Vector3(0.0, 0.90, -0.32), Vector3(9.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.94, 0.10, 0.11), Vector3(0.0, 0.30, -0.39), Vector3(9.0, 0.0, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(root, &"gold_bright", 0.15, 0.24, Vector3(side * 0.47, 1.62, 0.0), Vector3.ZERO, 6, 3)
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.24, 0.10, 0.34), Vector3(side * 0.48, 1.56, 0.0))
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.26, 0.36, 0.08), Vector3(side * 0.18, 0.70, 0.22))
		PlaceholderPalette.box(root, &"gold", Vector3(0.28, 0.07, 0.09), Vector3(side * 0.18, 0.89, 0.22))
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.10, 0.28, 0.34), Vector3(side * 0.27, 1.80, 0.0))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.30, 0.16, 0.07), Vector3(0.0, 1.36, 0.25))
	PlaceholderPalette.box(root, &"gold", Vector3(0.50, 0.08, 0.07), Vector3(0.0, 1.05, 0.25))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.30, 0.20, 0.07), Vector3(0.0, 1.84, 0.225))
	for bar_x: float in [-0.09, 0.0, 0.09]:
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.035, 0.16, 0.035), Vector3(bar_x, 1.84, 0.26))
	# Gold laurel crown with a crimson gem and taller double plume.
	PlaceholderPalette.cylinder(root, &"gold_bright", 0.25, 0.25, 0.08, Vector3(0.0, 2.02, 0.0), Vector3.ZERO, 8)
	for crown_x: float in [-0.18, 0.0, 0.18]:
		PlaceholderPalette.prism(root, &"gold_bright", Vector3(0.08, 0.16, 0.08), Vector3(crown_x, 2.12, 0.08))
	PlaceholderPalette.sphere(root, &"crimson", 0.055, 0.10, Vector3(0.0, 2.04, 0.25))
	PlaceholderPalette.prism(root, &"team_blue_light", Vector3(0.09, 0.46, 0.36), Vector3(0.0, 2.30, -0.02))
	PlaceholderPalette.prism(root, &"crimson", Vector3(0.12, 0.34, 0.24), Vector3(0.0, 2.16, -0.24), Vector3(-22.0, 0.0, 0.0))
	return root


# --- Units -----------------------------------------------------------------

static func _build_militia() -> Node3D:
	var root := _new_root("MilitiaUnitModel")
	_add_legs(root, &"cloth_brown", &"leather_dark", 0.84, 0.14, 0.16)
	PlaceholderPalette.box(root, &"cloth_brown", Vector3(0.58, 0.58, 0.32), Vector3(0.0, 1.15, 0.0))
	PlaceholderPalette.box(root, &"cloth_olive", Vector3(0.60, 0.20, 0.34), Vector3(0.0, 0.84, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.62, 0.08, 0.36), Vector3(0.0, 0.95, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.09, 0.70, 0.05), Vector3(0.0, 1.18, 0.17), Vector3(0.0, 0.0, 38.0))
	_add_arm(root, "ArmLeft", -1.0, Vector3(-8.0, 0.0, -10.0), &"cloth_cream", &"skin")
	_add_arm(root, "ArmRight", 1.0, Vector3(-32.0, 0.0, 14.0), &"cloth_cream", &"skin")
	# Peasant head with flat cap and blue band.
	_add_head(root, 1.65)
	PlaceholderPalette.cylinder(root, &"cloth_olive", 0.20, 0.25, 0.14, Vector3(0.0, 1.88, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(root, &"team_blue", 0.255, 0.255, 0.06, Vector3(0.0, 1.82, 0.0), Vector3.ZERO, 7)
	# Pitchfork.
	var fork := PlaceholderPalette.group(root, "Pitchfork", Vector3(0.55, 0.08, 0.30), Vector3(0.0, 0.0, -3.0))
	PlaceholderPalette.cylinder(fork, &"wood_light", 0.035, 0.04, 2.0, Vector3(0.0, 1.0, 0.0), Vector3.ZERO, 5)
	PlaceholderPalette.box(fork, &"iron_dark", Vector3(0.36, 0.06, 0.06), Vector3(0.0, 2.0, 0.0))
	for x: float in [-0.16, 0.0, 0.16]:
		PlaceholderPalette.box(fork, &"iron_dark", Vector3(0.05, 0.30, 0.05), Vector3(x, 2.18 if x == 0.0 else 2.16, 0.0))
		PlaceholderPalette.prism(fork, &"steel_light", Vector3(0.06, 0.13, 0.05), Vector3(x, 2.39 if x == 0.0 else 2.37, 0.0))
	PlaceholderPalette.box(fork, &"leather", Vector3(0.07, 0.30, 0.07), Vector3(0.0, 1.35, 0.0))
	# Beauty pass: patched wool tunic, rope belt, pouch, bedroll and a wooden buckler.
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.22, 0.18, 0.06), Vector3(-0.16, 1.24, 0.165), Vector3(0.0, 0.0, 14.0))
	PlaceholderPalette.box(root, &"cloth_olive", Vector3(0.64, 0.14, 0.40), Vector3(0.0, 1.40, 0.0))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.12, 0.10, 0.06), Vector3(0.20, 1.42, 0.19))
	PlaceholderPalette.torus(root, &"leather_light", 0.27, 0.31, Vector3(0.0, 0.86, 0.0), Vector3.ZERO, 8, 4)
	PlaceholderPalette.box(root, &"leather", Vector3(0.16, 0.20, 0.12), Vector3(-0.26, 0.82, 0.14))
	PlaceholderPalette.sphere(root, &"canvas", 0.10, 0.20, Vector3(0.28, 0.80, 0.14))
	PlaceholderPalette.cylinder(root, &"canvas_dark", 0.11, 0.11, 0.50, Vector3(0.0, 1.24, -0.28), Vector3(0.0, 0.0, 90.0), 6)
	PlaceholderPalette.cylinder(root, &"leather_dark", 0.115, 0.115, 0.05, Vector3(-0.18, 1.24, -0.28), Vector3(0.0, 0.0, 90.0), 6)
	PlaceholderPalette.cylinder(root, &"leather_dark", 0.115, 0.115, 0.05, Vector3(0.18, 1.24, -0.28), Vector3(0.0, 0.0, 90.0), 6)
	var buckler := PlaceholderPalette.group(root, "MilitiaBuckler", Vector3(-0.56, 1.02, 0.30), Vector3(0.0, -22.0, 0.0))
	PlaceholderPalette.cylinder(buckler, &"wood", 0.28, 0.28, 0.06, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 9)
	PlaceholderPalette.torus(buckler, &"iron_dark", 0.24, 0.30, Vector3(0.0, 0.0, 0.02), Vector3(90.0, 0.0, 0.0), 9, 4)
	PlaceholderPalette.sphere(buckler, &"bronze", 0.08, 0.14, Vector3(0.0, 0.0, 0.05))
	return root


static func _build_swordsman() -> Node3D:
	var root := _new_root("SwordsmanUnitModel")
	_add_legs(root, &"cloth_olive", &"leather_dark")
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.60, 0.60, 0.34), Vector3(0.0, 1.16, 0.0))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.62, 0.24, 0.36), Vector3(0.0, 0.82, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.64, 0.09, 0.38), Vector3(0.0, 0.94, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.10, 0.09, 0.05), Vector3(0.0, 0.94, 0.20))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.08, 0.52, 0.05), Vector3(0.0, 1.18, 0.185))
	_add_arm(root, "ArmLeft", -1.0, Vector3(-30.0, 0.0, -20.0), &"team_blue", &"skin")
	_add_arm(root, "ArmRight", 1.0, Vector3(-40.0, 0.0, 18.0), &"team_blue", &"skin")
	# Kettle helmet: low crown and wide brim.
	_add_head(root, 1.66)
	PlaceholderPalette.cylinder(root, &"steel", 0.10, 0.23, 0.22, Vector3(0.0, 1.88, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(root, &"steel_dark", 0.34, 0.34, 0.05, Vector3(0.0, 1.78, 0.0), Vector3.ZERO, 8)
	# Round shield strapped to the left arm.
	var shield := PlaceholderPalette.group(root, "RoundShield", Vector3(-0.55, 1.04, 0.34), Vector3(0.0, -18.0, 0.0))
	PlaceholderPalette.cylinder(shield, &"team_blue", 0.34, 0.34, 0.07, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 10)
	PlaceholderPalette.torus(shield, &"gold", 0.29, 0.37, Vector3(0.0, 0.0, 0.02), Vector3(90.0, 0.0, 0.0), 10, 4)
	PlaceholderPalette.cylinder(shield, &"gold", 0.09, 0.09, 0.07, Vector3(0.0, 0.0, 0.07), Vector3(90.0, 0.0, 0.0), 6)
	PlaceholderPalette.box(shield, &"team_blue_light", Vector3(0.16, 0.44, 0.075), Vector3(0.0, 0.0, 0.035))
	PlaceholderPalette.box(shield, &"team_blue_light", Vector3(0.44, 0.16, 0.075), Vector3(0.0, 0.0, 0.035))
	PlaceholderPalette.cylinder(shield, &"gold_bright", 0.10, 0.10, 0.075, Vector3(0.0, 0.0, 0.075), Vector3(90.0, 0.0, 0.0), 6)
	_add_sword(root, Vector3(0.56, 0.92, 0.40), Vector3(5.0, 0.0, -7.0), 0.78, false)
	# Beauty pass: split tabard tails, plumed kettle helm, mail coif and sheathed sidearm.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.22, 0.44, 0.05), Vector3(-0.15, 0.68, 0.20))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.22, 0.44, 0.05), Vector3(0.15, 0.68, 0.20))
	PlaceholderPalette.box(root, &"gold", Vector3(0.24, 0.06, 0.06), Vector3(-0.15, 0.47, 0.20))
	PlaceholderPalette.box(root, &"gold", Vector3(0.24, 0.06, 0.06), Vector3(0.15, 0.47, 0.20))
	PlaceholderPalette.prism(root, &"team_blue", Vector3(0.08, 0.24, 0.20), Vector3(0.0, 2.14, -0.03))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.05, 0.10, Vector3(0.0, 2.02, 0.20))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.38, 0.12, 0.38), Vector3(0.0, 1.72, -0.02))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.10, 0.08, 0.44), Vector3(-0.30, 0.88, 0.02), Vector3(0.0, 0.0, -18.0))
	PlaceholderPalette.box(root, &"bronze", Vector3(0.12, 0.14, 0.07), Vector3(-0.32, 0.82, 0.22))
	PlaceholderPalette.sphere(root, &"team_blue", 0.17, 0.28, Vector3(-0.43, 1.55, 0.0))
	return root


static func _build_spearman() -> Node3D:
	var root := _new_root("SpearmanUnitModel")
	_add_legs(root, &"cloth_brown", &"leather_dark")
	PlaceholderPalette.box(root, &"leather", Vector3(0.58, 0.58, 0.34), Vector3(0.0, 1.16, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.34, 0.80, 0.05), Vector3(0.0, 0.96, 0.19))
	PlaceholderPalette.box(root, &"gold", Vector3(0.36, 0.07, 0.06), Vector3(0.0, 0.60, 0.19))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.62, 0.09, 0.38), Vector3(0.0, 0.94, 0.0))
	PlaceholderPalette.sphere(root, &"leather_light", 0.15, 0.24, Vector3(-0.40, 1.43, 0.0))
	PlaceholderPalette.sphere(root, &"leather_light", 0.15, 0.24, Vector3(0.40, 1.43, 0.0))
	_add_arm(root, "ArmLeft", -1.0, Vector3(-15.0, 0.0, -14.0), &"leather", &"skin")
	_add_arm(root, "ArmRight", 1.0, Vector3(-25.0, 0.0, 16.0), &"leather", &"skin")
	# Nasal helm and long spear with blue pennant.
	_add_head(root, 1.66)
	PlaceholderPalette.cylinder(root, &"steel", 0.12, 0.24, 0.24, Vector3(0.0, 1.88, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.06, 0.24, 0.05), Vector3(0.0, 1.70, 0.19))
	var spear := PlaceholderPalette.group(root, "LongSpear", Vector3(0.55, 0.04, 0.31), Vector3(0.0, 0.0, -2.0))
	PlaceholderPalette.cylinder(spear, &"wood_light", 0.035, 0.04, 2.55, Vector3(0.0, 1.275, 0.0), Vector3.ZERO, 5)
	PlaceholderPalette.cylinder(spear, &"steel_dark", 0.055, 0.045, 0.12, Vector3(0.0, 2.57, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.prism(spear, &"steel_light", Vector3(0.16, 0.42, 0.06), Vector3(0.0, 2.83, 0.0))
	PlaceholderPalette.box(spear, &"team_blue", Vector3(0.24, 0.12, 0.03), Vector3(0.16, 2.42, 0.0))
	PlaceholderPalette.box(spear, &"gold", Vector3(0.05, 0.08, 0.05), Vector3(0.0, 2.48, 0.0))
	PlaceholderPalette.box(spear, &"cloth_cream", Vector3(0.20, 0.06, 0.03), Vector3(0.14, 2.36, 0.0))
	# Beauty pass: kite shield, mail aventail, leather belt pouch and layered mantle.
	var kite := PlaceholderPalette.group(root, "KiteShield", Vector3(-0.56, 1.00, 0.34), Vector3(0.0, -18.0, -4.0))
	PlaceholderPalette.box(kite, &"team_blue", Vector3(0.44, 0.50, 0.07), Vector3(0.0, 0.10, 0.0))
	PlaceholderPalette.prism(kite, &"team_blue", Vector3(0.44, 0.34, 0.07), Vector3(0.0, -0.32, 0.0), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(kite, &"gold", Vector3(0.48, 0.07, 0.085), Vector3(0.0, 0.36, 0.0))
	PlaceholderPalette.box(kite, &"cloth_cream", Vector3(0.10, 0.46, 0.08), Vector3(0.0, 0.10, 0.01))
	PlaceholderPalette.box(kite, &"cloth_cream", Vector3(0.34, 0.10, 0.08), Vector3(0.0, 0.16, 0.01))
	PlaceholderPalette.cylinder(kite, &"gold", 0.075, 0.075, 0.06, Vector3(0.0, 0.10, 0.06), Vector3(90.0, 0.0, 0.0), 6)
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.40, 0.16, 0.38), Vector3(0.0, 1.66, -0.03))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.12, 0.30, 0.38), Vector3(-0.20, 1.62, -0.02))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.12, 0.30, 0.38), Vector3(0.20, 1.62, -0.02))
	PlaceholderPalette.box(root, &"leather_light", Vector3(0.64, 0.12, 0.42), Vector3(0.0, 1.42, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.16, 0.20, 0.13), Vector3(0.28, 0.82, 0.14))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.14, 0.14, 0.06), Vector3(-0.20, 0.72, 0.19))
	return root


static func _build_archer() -> Node3D:
	var root := _new_root("ArcherUnitModel")
	_add_legs(root, &"leather", &"leather_dark", 0.84, 0.14, 0.16)
	PlaceholderPalette.box(root, &"cloth_olive", Vector3(0.56, 0.58, 0.32), Vector3(0.0, 1.16, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.58, 0.22, 0.35), Vector3(0.0, 0.83, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.60, 0.10, 0.38), Vector3(0.0, 0.95, 0.0))
	PlaceholderPalette.box(root, &"leather_light", Vector3(0.08, 0.70, 0.05), Vector3(0.0, 1.18, 0.175), Vector3(0.0, 0.0, 32.0))
	_add_arm(root, "ArmLeft", -1.0, Vector3(-38.0, 0.0, -24.0), &"cloth_olive", &"leather_light")
	_add_arm(root, "ArmRight", 1.0, Vector3(-18.0, 0.0, 12.0), &"cloth_olive", &"leather_light")
	# Open-front green hood with gold feather; face and eyes stay readable.
	_add_head(root, 1.66)
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.42, 0.26, 0.32), Vector3(0.0, 1.82, -0.06))
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.08, 0.30, 0.32), Vector3(-0.21, 1.74, -0.04))
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.08, 0.30, 0.32), Vector3(0.21, 1.74, -0.04))
	PlaceholderPalette.prism(root, &"forest_light", Vector3(0.26, 0.20, 0.26), Vector3(0.0, 2.03, -0.12), Vector3(-16.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"forest_dark", Vector3(0.42, 0.06, 0.07), Vector3(0.0, 1.92, 0.04))
	PlaceholderPalette.box(root, &"gold", Vector3(0.05, 0.26, 0.05), Vector3(0.20, 2.0, 0.0), Vector3(0.0, 0.0, 26.0))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.04, 0.14, 0.04), Vector3(0.25, 2.17, 0.0), Vector3(0.0, 0.0, 26.0))
	# Beauty pass: short shoulder cape, bracer, belt quiver pouch and tunic trim.
	PlaceholderPalette.box(root, &"forest_dark", Vector3(0.62, 0.50, 0.07), Vector3(0.0, 1.24, -0.22), Vector3(8.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"forest_light", Vector3(0.64, 0.07, 0.08), Vector3(0.0, 1.49, -0.17))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.44, 0.08, 0.38), Vector3(0.0, 0.88, 0.0))
	PlaceholderPalette.box(root, &"leather_light", Vector3(0.15, 0.18, 0.12), Vector3(0.28, 0.82, 0.12))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.15, 0.22, 0.14), Vector3(-0.30, 0.82, 0.12))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.07, 0.10, 0.07), Vector3(-0.30, 0.96, 0.14))
	_add_quiver(root, Vector3(0.20, 1.16, -0.28), Vector3(0.0, 0.0, -22.0))
	_add_bow(root, Vector3(-0.68, 0.99, 0.36), Vector3(0.0, 28.0, -8.0), 0.96)
	return root


static func _build_crossbowman() -> Node3D:
	var root := _new_root("CrossbowmanUnitModel")
	_add_legs(root, &"cloth_brown", &"leather_dark", 0.84, 0.16, 0.18)
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.60, 0.60, 0.36), Vector3(0.0, 1.16, 0.0))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.26, 0.50, 0.05), Vector3(0.0, 1.16, 0.19))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.64, 0.09, 0.40), Vector3(0.0, 0.94, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.10, 0.09, 0.05), Vector3(0.0, 0.94, 0.21))
	PlaceholderPalette.sphere(root, &"steel", 0.17, 0.28, Vector3(-0.42, 1.44, 0.0))
	PlaceholderPalette.sphere(root, &"steel", 0.17, 0.28, Vector3(0.42, 1.44, 0.0))
	_add_arm(root, "ArmLeft", -1.0, Vector3(-72.0, 0.0, -8.0), &"steel_dark", &"leather_dark")
	_add_arm(root, "ArmRight", 1.0, Vector3(-72.0, 0.0, 8.0), &"steel_dark", &"leather_dark")
	# Crossbow held level at chest height, pointing forward (+Z).
	var bow := PlaceholderPalette.group(root, "Crossbow", Vector3(0.0, 1.33, 0.62), Vector3(-6.0, 0.0, 0.0))
	PlaceholderPalette.box(bow, &"wood", Vector3(0.11, 0.11, 1.05), Vector3.ZERO)
	PlaceholderPalette.box(bow, &"steel_dark", Vector3(1.02, 0.06, 0.07), Vector3(0.0, 0.03, 0.42))
	PlaceholderPalette.box(bow, &"steel_dark", Vector3(0.14, 0.05, 0.18), Vector3(-0.55, 0.03, 0.36), Vector3(0.0, -24.0, 0.0))
	PlaceholderPalette.box(bow, &"steel_dark", Vector3(0.14, 0.05, 0.18), Vector3(0.55, 0.03, 0.36), Vector3(0.0, 24.0, 0.0))
	PlaceholderPalette.box(bow, &"cloth_cream", Vector3(1.0, 0.025, 0.025), Vector3(0.0, 0.03, 0.30))
	PlaceholderPalette.box(bow, &"wood_light", Vector3(0.035, 0.035, 0.70), Vector3(0.0, 0.09, 0.20))
	PlaceholderPalette.box(bow, &"iron_dark", Vector3(0.05, 0.16, 0.05), Vector3(0.0, -0.12, -0.30))
	# Sallet helm with tail and blue crest.
	_add_head(root, 1.66)
	PlaceholderPalette.cylinder(root, &"steel", 0.10, 0.25, 0.24, Vector3(0.0, 1.88, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.34, 0.16, 0.10), Vector3(0.0, 1.76, -0.22))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.07, 0.14, 0.34), Vector3(0.0, 2.05, -0.03))
	# Beauty pass: plumed sallet, bolt case, back pavise and tabard trim.
	PlaceholderPalette.prism(root, &"team_blue_light", Vector3(0.08, 0.24, 0.26), Vector3(0.0, 2.18, -0.08), Vector3(-12.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.25, 0.05, 0.25), Vector3(0.0, 1.80, -0.02))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.18, 0.44, 0.15), Vector3(0.30, 1.02, -0.04), Vector3(0.0, 0.0, 10.0))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.16, 0.09, 0.16), Vector3(0.34, 1.26, -0.04), Vector3(0.0, 0.0, 10.0))
	var pavise := PlaceholderPalette.group(root, "Pavise", Vector3(0.0, 1.12, -0.30), Vector3(-6.0, 0.0, 0.0))
	PlaceholderPalette.box(pavise, &"wood", Vector3(0.56, 0.86, 0.07), Vector3.ZERO)
	PlaceholderPalette.box(pavise, &"team_blue", Vector3(0.40, 0.68, 0.075), Vector3.ZERO)
	PlaceholderPalette.box(pavise, &"gold", Vector3(0.56, 0.07, 0.085), Vector3(0.0, 0.40, 0.0))
	PlaceholderPalette.box(pavise, &"gold", Vector3(0.07, 0.78, 0.085), Vector3(0.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.30, 0.06, 0.07), Vector3(0.0, 0.90, 0.19))
	PlaceholderPalette.box(root, &"gold", Vector3(0.30, 0.06, 0.07), Vector3(0.0, 1.42, 0.19))
	return root


static func _build_cavalry() -> Node3D:
	var root := _new_root("CavalryUnitModel")
	# Horse (faces +Z): bay barrel, arched neck, head, mane, tail, four legs and hooves.
	PlaceholderPalette.box(root, &"horse_bay", Vector3(0.62, 0.64, 1.45), Vector3(0.0, 1.15, 0.0))
	PlaceholderPalette.box(root, &"horse_bay", Vector3(0.36, 0.74, 0.42), Vector3(0.0, 1.55, 0.58), Vector3(25.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"horse_bay", Vector3(0.28, 0.30, 0.56), Vector3(0.0, 1.93, 0.88), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"horse_dark", Vector3(0.22, 0.20, 0.26), Vector3(0.0, 1.82, 1.12), Vector3(18.0, 0.0, 0.0))
	for ear_side: float in [-1.0, 1.0]:
		PlaceholderPalette.prism(root, &"horse_bay", Vector3(0.08, 0.16, 0.07), Vector3(ear_side * 0.09, 2.12, 0.78), Vector3(-10.0, 0.0, ear_side * -8.0))
		PlaceholderPalette.sphere(root, &"hair_dark", 0.05, 0.08, Vector3(ear_side * 0.135, 1.98, 0.99))
		PlaceholderPalette.sphere(root, &"hair_dark", 0.045, 0.07, Vector3(ear_side * 0.095, 1.85, 1.23))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.10, 0.66, 0.20), Vector3(0.0, 1.70, 0.48), Vector3(25.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.12, 0.56, 0.14), Vector3(0.0, 1.02, -0.80), Vector3(-18.0, 0.0, 0.0))
	for side: float in [-1.0, 1.0]:
		for end_z: float in [-0.52, 0.52]:
			var leg_pivot: Node3D = _quad_pivot(root, side * 0.20, end_z, 0.82)
			_box_on_pivot(leg_pivot, &"horse_bay", Vector3(0.17, 0.84, 0.19), Vector3(side * 0.20, 0.42, end_z))
			_box_on_pivot(leg_pivot, &"horse_dark", Vector3(0.185, 0.40, 0.205), Vector3(side * 0.20, 0.25, end_z))
			_box_on_pivot(leg_pivot, &"steel_dark", Vector3(0.21, 0.12, 0.23), Vector3(side * 0.20, 0.06, end_z + 0.02))
	# Team blue saddle blanket with gold border and blue chest barding.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.68, 0.08, 0.64), Vector3(0.0, 1.51, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.74, 0.06, 0.70), Vector3(0.0, 1.465, -0.02))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.66, 0.44, 0.08), Vector3(0.0, 1.12, 0.74))
	# Rider (pivoted legs grip the saddle while the horse trots).
	for side: float in [-1.0, 1.0]:
		var rider_pivot: Node3D = _rider_pivot(root, side * 0.40, 1.49)
		_box_on_pivot(rider_pivot, &"cloth_olive", Vector3(0.15, 0.55, 0.22), Vector3(side * 0.40, 1.22, 0.0))
		_box_on_pivot(rider_pivot, &"iron_dark", Vector3(0.17, 0.16, 0.26), Vector3(side * 0.41, 0.90, 0.04))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.56, 0.58, 0.34), Vector3(0.0, 1.82, -0.02))
	PlaceholderPalette.box(root, &"gold", Vector3(0.16, 0.16, 0.06), Vector3(0.0, 1.86, 0.16))
	_add_arm(root, "ArmLeft", -1.0, Vector3(-45.0, 0.0, -15.0), &"team_blue", &"steel_dark", 0.54, 0.15, 0.37, 2.06)
	_add_arm(root, "ArmRight", 1.0, Vector3(-35.0, 0.0, 20.0), &"team_blue", &"steel_dark", 0.54, 0.15, 0.37, 2.06)
	_add_head(root, 2.32)
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.40, 0.26, 0.40), Vector3(0.0, 2.47, -0.02))
	PlaceholderPalette.prism(root, &"team_blue", Vector3(0.10, 0.24, 0.44), Vector3(0.0, 2.70, -0.04))
	# Couched lance with blue pennant.
	var lance := PlaceholderPalette.group(root, "Lance", Vector3(0.62, 1.55, 0.30), Vector3(55.0, 0.0, -6.0))
	PlaceholderPalette.cylinder(lance, &"wood_light", 0.035, 0.045, 2.7, Vector3(0.0, 0.45, 0.0), Vector3.ZERO, 5)
	PlaceholderPalette.prism(lance, &"steel_light", Vector3(0.14, 0.36, 0.07), Vector3(0.0, 1.98, 0.0))
	PlaceholderPalette.box(lance, &"team_blue", Vector3(0.30, 0.15, 0.03), Vector3(0.18, 1.66, 0.0))
	PlaceholderPalette.cylinder(lance, &"leather_dark", 0.06, 0.06, 0.34, Vector3(0.0, 0.0, 0.0), Vector3.ZERO, 6)
	# Beauty pass: gold caparison border, rider cape/plume, reins and a round saddle shield.
	PlaceholderPalette.box(root, &"gold", Vector3(0.76, 0.06, 0.10), Vector3(0.0, 1.45, 0.33))
	PlaceholderPalette.box(root, &"gold", Vector3(0.76, 0.06, 0.10), Vector3(0.0, 1.45, -0.37))
	PlaceholderPalette.box(root, &"gold", Vector3(0.68, 0.42, 0.075), Vector3(0.0, 1.13, 0.79))
	PlaceholderPalette.box(root, &"gold_bright", Vector3(0.16, 0.16, 0.05), Vector3(0.0, 1.14, 0.83), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.66, 1.00, 0.09), Vector3(0.0, 1.62, -0.26), Vector3(12.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.68, 0.07, 0.10), Vector3(0.0, 1.14, -0.38), Vector3(12.0, 0.0, 0.0))
	PlaceholderPalette.prism(root, &"team_blue_light", Vector3(0.09, 0.34, 0.30), Vector3(0.0, 2.90, -0.08), Vector3(-12.0, 0.0, 0.0))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.06, 0.11, Vector3(0.0, 2.68, 0.20))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.56, 0.055, 0.055), Vector3(0.22, 2.24, 0.52), Vector3(40.0, 0.0, 0.0))
	PlaceholderPalette.cylinder(root, &"team_blue", 0.26, 0.26, 0.06, Vector3(-0.42, 1.86, -0.08), Vector3(90.0, 0.0, 12.0), 9)
	PlaceholderPalette.torus(root, &"gold", 0.21, 0.29, Vector3(-0.42, 1.86, -0.05), Vector3(90.0, 0.0, 12.0), 9, 4)
	PlaceholderPalette.cylinder(root, &"gold_bright", 0.07, 0.07, 0.07, Vector3(-0.42, 1.86, 0.0), Vector3(90.0, 0.0, 12.0), 6)
	PlaceholderPalette.box(root, &"gold", Vector3(0.40, 0.06, 0.06), Vector3(0.0, 1.54, 0.70))
	return root


static func _build_catapult() -> Node3D:
	var root := _new_root("CatapultUnitModel")
	# Wooden chassis with team-colored side panels.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.16, 0.16, 2.4), Vector3(side * 0.62, 0.42, 0.0))
		PlaceholderPalette.box(root, &"wood", Vector3(0.18, 1.5, 0.18), Vector3(side * 0.55, 1.20, 0.25))
		PlaceholderPalette.box(root, &"wood", Vector3(0.12, 0.12, 1.3), Vector3(side * 0.55, 1.0, 0.62), Vector3(48.0, 0.0, 0.0))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.07, 0.24, 0.72), Vector3(side * 0.72, 0.42, 0.10))
		for end_z: float in [-0.78, 0.78]:
			PlaceholderPalette.cylinder(root, &"wood_dark", 0.44, 0.44, 0.16, Vector3(side * 0.80, 0.44, end_z), Vector3(0.0, 0.0, 90.0), 8)
			PlaceholderPalette.cylinder(root, &"log_end", 0.15, 0.15, 0.20, Vector3(side * 0.80, 0.44, end_z), Vector3(0.0, 0.0, 90.0), 6)
	for beam_z: float in [-0.95, 0.0, 0.95]:
		PlaceholderPalette.box(root, &"wood", Vector3(1.5, 0.14, 0.16), Vector3(0.0, 0.42, beam_z))
	PlaceholderPalette.box(root, &"wood", Vector3(1.3, 0.16, 0.16), Vector3(0.0, 1.95, 0.25))
	PlaceholderPalette.box(root, &"gold", Vector3(0.34, 0.12, 0.06), Vector3(0.0, 0.42, 1.04))
	# Cocked throwing arm with cup and stone.
	var arm := PlaceholderPalette.group(root, "ThrowingArm", Vector3(0.0, 1.82, 0.25), Vector3(-42.0, 0.0, 0.0))
	PlaceholderPalette.box(arm, &"wood_light", Vector3(0.18, 1.9, 0.18), Vector3(0.0, 0.45, 0.0))
	PlaceholderPalette.box(arm, &"wood_dark", Vector3(0.46, 0.22, 0.46), Vector3(0.0, 1.38, 0.0))
	PlaceholderPalette.sphere(arm, &"rock", 0.17, 0.34, Vector3(0.0, 1.56, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.04, 3.0, 0.04), Vector3(0.0, 1.65, 0.08), Vector3(-35.3, 0.0, 0.0))
	# Beauty pass: iron frame bands, wheel rims, windlass cranks, ammo pile and banner.
	for side: float in [-1.0, 1.0]:
		for end_z: float in [-0.78, 0.78]:
			PlaceholderPalette.torus(root, &"iron_dark", 0.39, 0.47, Vector3(side * 0.80, 0.44, end_z), Vector3(0.0, 0.0, 90.0), 10, 4)
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.24, 0.12, 0.24), Vector3(side * 0.55, 1.82, 0.25))
		PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.08, 0.86, 0.52), Vector3(side * 0.73, 1.25, 0.20))
		PlaceholderPalette.box(root, &"gold", Vector3(0.09, 0.08, 0.56), Vector3(side * 0.73, 1.66, 0.20))
		PlaceholderPalette.box(root, &"gold_bright", Vector3(0.10, 0.22, 0.22), Vector3(side * 0.73, 1.25, 0.20), Vector3(0.0, 0.0, 45.0))
		PlaceholderPalette.box(root, &"wood", Vector3(0.14, 1.36, 0.14), Vector3(side * 0.54, 1.12, -0.62), Vector3(-34.0, 0.0, 0.0))
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.10, 0.10, 1.34, Vector3(0.0, 0.72, -0.90), Vector3(0.0, 0.0, 90.0), 6)
	PlaceholderPalette.cylinder(root, &"iron_dark", 0.13, 0.13, 0.10, Vector3(-0.68, 0.72, -0.90), Vector3(0.0, 0.0, 90.0), 6)
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.08, 0.40, 0.08), Vector3(-0.74, 0.52, -0.90), Vector3(0.0, 0.0, 22.0))
	# Stacked stone ammunition beside the frame.
	PlaceholderPalette.sphere(root, &"rock", 0.22, 0.42, Vector3(-1.12, 0.21, 0.72), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"rock_light", 0.20, 0.38, Vector3(-1.42, 0.19, 0.42), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"rock_dark", 0.19, 0.36, Vector3(-0.86, 0.18, 0.48), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"rock", 0.19, 0.36, Vector3(-1.14, 0.56, 0.60), Vector3.ZERO, 6, 3)
	PlaceholderPalette.torus(root, &"cloth_cream", 0.17, 0.23, Vector3(0.66, 0.80, -0.32), Vector3(90.0, 0.0, 0.0), 8, 4)
	# Blue pennant on a tall rear pole.
	var flag := PlaceholderPalette.group(root, "CatapultBanner", Vector3(0.60, 0.50, -1.05))
	PlaceholderPalette.cylinder(flag, &"wood_dark", 0.035, 0.045, 1.80, Vector3(0.0, 0.90, 0.0), Vector3.ZERO, 5)
	PlaceholderPalette.sphere(flag, &"gold_bright", 0.07, 0.14, Vector3(0.0, 1.86, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(flag, &"team_blue", Vector3(0.46, 0.34, 0.04), Vector3(0.24, 1.54, 0.0))
	PlaceholderPalette.box(flag, &"gold", Vector3(0.48, 0.055, 0.05), Vector3(0.24, 1.72, 0.0))
	PlaceholderPalette.prism(flag, &"team_blue_light", Vector3(0.46, 0.16, 0.04), Vector3(0.24, 1.29, 0.0), Vector3(0.0, 0.0, 180.0))
	return root


static func _build_healer() -> Node3D:
	var root := _new_root("HealerUnitModel")
	# Flowing white robe with gold hem and green stole.
	PlaceholderPalette.cylinder(root, &"cloth_white", 0.30, 0.46, 0.95, Vector3(0.0, 0.475, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"gold", 0.468, 0.472, 0.08, Vector3(0.0, 0.05, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.54, 0.58, 0.32), Vector3(0.0, 1.18, 0.0))
	PlaceholderPalette.box(root, &"heal_green", Vector3(0.10, 0.62, 0.05), Vector3(-0.11, 1.20, 0.17), Vector3(0.0, 0.0, 20.0))
	PlaceholderPalette.box(root, &"heal_green", Vector3(0.10, 0.62, 0.05), Vector3(0.11, 1.20, 0.17), Vector3(0.0, 0.0, -20.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.58, 0.08, 0.36), Vector3(0.0, 0.98, 0.0))
	PlaceholderPalette.box(root, &"heal_green", Vector3(0.16, 0.18, 0.10), Vector3(0.22, 0.88, 0.20))
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.62, 0.18, 0.42), Vector3(0.0, 1.48, -0.02))
	_add_arm(root, "ArmLeft", -1.0, Vector3(-35.0, 0.0, -18.0), &"cloth_cream", &"skin")
	_add_arm(root, "ArmRight", 1.0, Vector3(-52.0, 0.0, 14.0), &"cloth_cream", &"skin")
	# Head, hair bun and gold circlet.
	_add_head(root, 1.66)
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.36, 0.16, 0.36), Vector3(0.0, 1.80, -0.02))
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.18, 0.18, 0.18), Vector3(0.0, 1.80, -0.24))
	PlaceholderPalette.box(root, &"gold", Vector3(0.36, 0.06, 0.05), Vector3(0.0, 1.80, 0.17))
	# Staff with gold crook, glowing green gem and leaves.
	var staff := PlaceholderPalette.group(root, "HealingStaff", Vector3(-0.56, 0.0, 0.34), Vector3(0.0, 0.0, -3.0))
	PlaceholderPalette.cylinder(staff, &"wood_light", 0.04, 0.045, 2.0, Vector3(0.0, 1.0, 0.0), Vector3.ZERO, 5)
	PlaceholderPalette.torus(staff, &"gold", 0.10, 0.17, Vector3(0.0, 2.06, 0.0), Vector3(90.0, 0.0, 0.0), 8, 4)
	PlaceholderPalette.sphere(staff, &"heal_glow", 0.085, 0.17, Vector3(0.0, 2.06, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.prism(staff, &"heal_green", Vector3(0.10, 0.24, 0.05), Vector3(-0.17, 1.84, 0.0), Vector3(0.0, 0.0, 40.0))
	PlaceholderPalette.prism(staff, &"heal_green", Vector3(0.10, 0.24, 0.05), Vector3(0.17, 1.84, 0.0), Vector3(0.0, 0.0, -40.0))
	# Soft green aura ring at the feet.
	PlaceholderPalette.torus(root, &"heal_glow", 0.40, 0.50, Vector3(0.0, 0.03, 0.0), Vector3.ZERO, 10, 4)
	PlaceholderPalette.torus(root, &"gold", 0.29, 0.33, Vector3(0.0, 0.035, 0.0), Vector3.ZERO, 12, 4)
	# Beauty pass: veiled cowl, halo, layered mantle, satchel and floating motes.
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.46, 0.20, 0.40), Vector3(0.0, 1.48, -0.03))
	PlaceholderPalette.box(root, &"gold", Vector3(0.50, 0.06, 0.42), Vector3(0.0, 1.40, -0.02))
	PlaceholderPalette.box(root, &"cloth_white", Vector3(0.44, 0.20, 0.34), Vector3(0.0, 1.88, -0.08))
	PlaceholderPalette.box(root, &"cloth_white", Vector3(0.10, 0.34, 0.32), Vector3(-0.21, 1.72, -0.06))
	PlaceholderPalette.box(root, &"cloth_white", Vector3(0.10, 0.34, 0.32), Vector3(0.21, 1.72, -0.06))
	PlaceholderPalette.torus(root, &"heal_glow", 0.26, 0.32, Vector3(0.0, 1.98, -0.12), Vector3(90.0, 0.0, 0.0), 12, 4)
	PlaceholderPalette.cylinder(root, &"cloth_white", 0.26, 0.42, 0.36, Vector3(0.0, 0.68, 0.0), Vector3.ZERO, 8)
	PlaceholderPalette.box(root, &"heal_green", Vector3(0.12, 0.34, 0.06), Vector3(0.0, 0.86, 0.25))
	PlaceholderPalette.box(root, &"heal_green", Vector3(0.30, 0.12, 0.06), Vector3(0.0, 0.92, 0.25))
	PlaceholderPalette.box(root, &"leather", Vector3(0.22, 0.26, 0.14), Vector3(-0.30, 0.76, 0.10), Vector3(0.0, 0.0, 8.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.11, 0.11, 0.05), Vector3(-0.30, 0.82, 0.18))
	for mote: Vector3 in [Vector3(0.52, 1.55, 0.30), Vector3(-0.34, 2.30, -0.12), Vector3(0.30, 2.10, -0.30)]:
		PlaceholderPalette.sphere(root, &"heal_glow", 0.055, 0.12, mote, Vector3.ZERO, 5, 2)
	return root


## Camp labourer: short tunic, cloth cap, canvas pack and a felling axe.
## Shorter and stockier than the militia so workers read at a glance in a crowd.
static func _build_worker() -> Node3D:
	var root := _new_root("WorkerUnitModel")
	_add_legs(root, &"cloth_brown", &"leather_dark", 0.80, 0.14, 0.16)
	PlaceholderPalette.box(root, &"cloth_olive", Vector3(0.58, 0.56, 0.32), Vector3(0.0, 1.10, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.44, 0.42, 0.06), Vector3(0.0, 1.16, 0.18))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.62, 0.11, 0.36), Vector3(0.0, 0.90, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.64, 0.07, 0.38), Vector3(0.0, 0.84, 0.0))
	_add_arm(root, "ArmLeft", -1.0, Vector3(-14.0, 0.0, -12.0), &"cloth_olive", &"skin", 0.52, 0.15)
	_add_arm(root, "ArmRight", 1.0, Vector3(-40.0, 0.0, 14.0), &"cloth_olive", &"skin", 0.52, 0.15)
	_add_head(root, 1.62)
	PlaceholderPalette.cylinder(root, &"cloth_brown", 0.17, 0.25, 0.13, Vector3(0.0, 1.87, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.38, 0.05, 0.38), Vector3(0.0, 1.80, 0.0))
	# Canvas pack sack with two crossing leather straps.
	PlaceholderPalette.sphere(root, &"canvas", 0.27, 0.60, Vector3(0.0, 1.20, -0.31), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.08, 0.50, 0.32), Vector3(-0.17, 1.30, 0.0), Vector3(0.0, 0.0, 16.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.08, 0.50, 0.32), Vector3(0.17, 1.30, 0.0), Vector3(0.0, 0.0, -16.0))
	# Felling axe held upright in the right hand.
	var axe := PlaceholderPalette.group(root, "FellingAxe", Vector3(0.56, 0.06, 0.34), Vector3(0.0, 0.0, -4.0))
	PlaceholderPalette.cylinder(axe, &"wood_light", 0.035, 0.04, 1.22, Vector3(0.0, 0.61, 0.0), Vector3.ZERO, 5)
	PlaceholderPalette.box(axe, &"steel_dark", Vector3(0.28, 0.22, 0.07), Vector3(0.11, 1.14, 0.0))
	PlaceholderPalette.box(axe, &"steel_light", Vector3(0.10, 0.32, 0.05), Vector3(0.28, 1.14, 0.0))
	PlaceholderPalette.box(axe, &"bronze", Vector3(0.07, 0.12, 0.085), Vector3(0.0, 1.14, 0.0))
	PlaceholderPalette.box(axe, &"leather", Vector3(0.075, 0.24, 0.075), Vector3(0.0, 0.86, 0.0))
	# Beauty pass: tool belt with hammer and saw, bedroll on the pack, hat feather.
	PlaceholderPalette.box(root, &"leather", Vector3(0.66, 0.10, 0.40), Vector3(0.0, 0.78, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.16, 0.22, 0.13), Vector3(-0.28, 0.72, 0.13))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.24, 0.09, 0.07), Vector3(0.28, 0.80, 0.15), Vector3(0.0, 0.0, 22.0))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.07, 0.34, 0.07), Vector3(0.30, 0.68, 0.16), Vector3(0.0, 0.0, 22.0))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.05, 0.26, 0.035), Vector3(-0.24, 0.74, 0.20), Vector3(0.0, 0.0, -16.0))
	PlaceholderPalette.cylinder(root, &"cloth_wine", 0.13, 0.13, 0.58, Vector3(0.0, 1.50, -0.34), Vector3(0.0, 0.0, 90.0), 7)
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.64, 0.055, 0.29), Vector3(0.0, 1.50, -0.34))
	for band_x: float in [-0.18, 0.18]:
		PlaceholderPalette.torus(root, &"leather_dark", 0.125, 0.155, Vector3(band_x, 1.50, -0.34), Vector3(0.0, 0.0, 90.0), 8, 4)
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.18, 0.14, 0.055), Vector3(0.16, 1.06, 0.165), Vector3(0.0, 0.0, -10.0))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.055, 0.14, 0.055), Vector3(0.16, 1.06, 0.17), Vector3(0.0, 0.0, -10.0))
	return root


# --- Expansion roster units -------------------------------------------------

## Heavy armored infantry: bulkiest, tallest humanoid with a broad tower shield.
static func _build_man_at_arms() -> Node3D:
	var root := _new_root("ManAtArmsUnitModel")
	_add_legs(root, &"steel_dark", &"iron_dark", 0.90, 0.19, 0.21)
	PlaceholderPalette.box(root, &"steel", Vector3(0.78, 0.68, 0.46), Vector3(0.0, 1.24, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.46, 0.50, 0.06), Vector3(0.0, 1.26, 0.255))
	PlaceholderPalette.box(root, &"gold", Vector3(0.50, 0.09, 0.07), Vector3(0.0, 1.03, 0.255))
	PlaceholderPalette.box(root, &"gold", Vector3(0.18, 0.18, 0.07), Vector3(0.0, 1.30, 0.26))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.80, 0.11, 0.50), Vector3(0.0, 0.93, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.28, 0.24, 0.10), Vector3(side * 0.19, 0.80, 0.22))
		PlaceholderPalette.sphere(root, &"steel_light", 0.22, 0.38, Vector3(side * 0.50, 1.53, 0.0))
	_add_head(root, 1.80)
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.44, 0.32, 0.44), Vector3(0.0, 1.98, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.46, 0.06, 0.46), Vector3(0.0, 1.86, 0.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.36, 0.07, 0.05), Vector3(0.0, 1.96, 0.225))
	PlaceholderPalette.prism(root, &"team_blue", Vector3(0.11, 0.24, 0.44), Vector3(0.0, 2.26, -0.02))
	_add_arm(root, "ArmLeft", -1.0, Vector3(-30.0, 0.0, -24.0), &"steel", &"steel_dark", 0.62, 0.20, 0.47, 1.50)
	_add_arm(root, "ArmRight", 1.0, Vector3(-42.0, 0.0, 18.0), &"steel", &"steel_dark", 0.62, 0.20, 0.47, 1.50)
	_add_sword(root, Vector3(0.68, 0.98, 0.46), Vector3(6.0, 0.0, -6.0), 1.02, true)
	# Broad tower shield: blue field, gold cross and rim, pointed base.
	var shield := PlaceholderPalette.group(root, "TowerShield", Vector3(-0.68, 1.02, 0.40), Vector3(0.0, -16.0, -4.0))
	PlaceholderPalette.box(shield, &"team_blue", Vector3(0.66, 0.76, 0.09), Vector3(0.0, 0.12, 0.0))
	PlaceholderPalette.prism(shield, &"team_blue", Vector3(0.66, 0.26, 0.09), Vector3(0.0, -0.39, 0.0), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.72, 0.09, 0.11), Vector3(0.0, 0.50, 0.0))
	PlaceholderPalette.box(shield, &"gold", Vector3(0.09, 0.80, 0.10), Vector3(0.0, 0.12, 0.01))
	PlaceholderPalette.cylinder(shield, &"gold", 0.11, 0.11, 0.08, Vector3(0.0, 0.12, 0.08), Vector3(90.0, 0.0, 0.0), 6)
	# Beauty pass: heavy cape, crested great helm, gorget, tassets and chevron shield.
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.94, 1.20, 0.10), Vector3(0.0, 0.94, -0.29), Vector3(9.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.52, 1.10, 0.055), Vector3(0.0, 0.96, -0.34), Vector3(9.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.96, 0.10, 0.11), Vector3(0.0, 0.36, -0.38), Vector3(9.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.56, 0.14, 0.44), Vector3(0.0, 1.56, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.28, 0.42, 0.08), Vector3(side * 0.20, 0.70, 0.25))
		PlaceholderPalette.box(root, &"gold", Vector3(0.30, 0.07, 0.10), Vector3(side * 0.20, 0.90, 0.26))
		PlaceholderPalette.box(root, &"gold", Vector3(0.38, 0.08, 0.32), Vector3(side * 0.50, 1.68, 0.0))
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.12, 0.26, 0.42), Vector3(side * 0.28, 1.84, 0.0))
	PlaceholderPalette.prism(root, &"team_blue_light", Vector3(0.10, 0.40, 0.30), Vector3(0.0, 2.30, -0.02))
	PlaceholderPalette.prism(root, &"crimson", Vector3(0.12, 0.30, 0.20), Vector3(0.0, 2.16, -0.22), Vector3(-24.0, 0.0, 0.0))
	PlaceholderPalette.box(shield, &"team_blue_light", Vector3(0.44, 0.10, 0.085), Vector3(0.0, 0.36, 0.035), Vector3(0.0, 0.0, 24.0))
	PlaceholderPalette.box(shield, &"team_blue_light", Vector3(0.44, 0.10, 0.085), Vector3(0.0, 0.36, 0.035), Vector3(0.0, 0.0, -24.0))
	PlaceholderPalette.box(shield, &"gold_bright", Vector3(0.14, 0.14, 0.10), Vector3(0.0, 0.12, 0.07), Vector3(0.0, 0.0, 45.0))
	return root


## Medium armored polearm infantry with a kettle helm and an axe-headed halberd.
static func _build_halberdier() -> Node3D:
	var root := _new_root("HalberdierUnitModel")
	_add_legs(root, &"cloth_brown", &"leather_dark", 0.86, 0.15, 0.17)
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.60, 0.60, 0.36), Vector3(0.0, 1.17, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.32, 0.74, 0.05), Vector3(0.0, 1.00, 0.195))
	PlaceholderPalette.box(root, &"gold", Vector3(0.34, 0.07, 0.06), Vector3(0.0, 0.65, 0.195))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.64, 0.09, 0.40), Vector3(0.0, 0.94, 0.0))
	PlaceholderPalette.sphere(root, &"steel", 0.16, 0.26, Vector3(-0.42, 1.44, 0.0))
	PlaceholderPalette.sphere(root, &"leather", 0.15, 0.24, Vector3(0.42, 1.44, 0.0))
	_add_arm(root, "ArmLeft", -1.0, Vector3(-42.0, 0.0, -24.0), &"steel_dark", &"leather_dark", 0.58, 0.16, 0.40, 1.40)
	_add_arm(root, "ArmRight", 1.0, Vector3(-30.0, 0.0, 14.0), &"cloth_brown", &"leather_dark", 0.58, 0.16, 0.40, 1.40)
	_add_head(root, 1.66)
	PlaceholderPalette.cylinder(root, &"steel", 0.10, 0.23, 0.22, Vector3(0.0, 1.88, 0.0), Vector3.ZERO, 7)
	PlaceholderPalette.cylinder(root, &"steel_dark", 0.35, 0.35, 0.05, Vector3(0.0, 1.78, 0.0), Vector3.ZERO, 8)
	# Halberd: long shaft, top spike, axe blade, rear hook and blue tassel.
	var halberd := PlaceholderPalette.group(root, "Halberd", Vector3(-0.56, 0.04, 0.34), Vector3(0.0, 0.0, 2.0))
	PlaceholderPalette.cylinder(halberd, &"wood_light", 0.038, 0.042, 2.50, Vector3(0.0, 1.25, 0.0), Vector3.ZERO, 5)
	PlaceholderPalette.box(halberd, &"steel_dark", Vector3(0.075, 0.42, 0.075), Vector3(0.0, 2.28, 0.0))
	PlaceholderPalette.box(halberd, &"steel", Vector3(0.30, 0.38, 0.06), Vector3(0.21, 2.44, 0.0))
	PlaceholderPalette.prism(halberd, &"steel_light", Vector3(0.28, 0.22, 0.058), Vector3(0.43, 2.44, 0.0), Vector3(0.0, 0.0, -90.0))
	PlaceholderPalette.box(halberd, &"steel_dark", Vector3(0.24, 0.10, 0.055), Vector3(-0.17, 2.42, 0.0))
	PlaceholderPalette.prism(halberd, &"steel_light", Vector3(0.15, 0.46, 0.06), Vector3(0.0, 2.79, 0.0))
	PlaceholderPalette.box(halberd, &"team_blue", Vector3(0.12, 0.20, 0.03), Vector3(0.09, 2.06, 0.0))
	PlaceholderPalette.box(halberd, &"gold", Vector3(0.05, 0.06, 0.05), Vector3(0.0, 2.10, 0.0))
	PlaceholderPalette.prism(halberd, &"steel_light", Vector3(0.10, 0.30, 0.05), Vector3(0.36, 2.44, 0.03), Vector3(0.0, 0.0, -90.0))
	PlaceholderPalette.box(halberd, &"leather", Vector3(0.08, 0.30, 0.08), Vector3(0.0, 1.20, 0.0))
	# Beauty pass: mail skirt, plumed kettle helm, layered shoulder plates and pouch.
	for skirt_x: float in [-0.17, 0.0, 0.17]:
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.16, 0.36, 0.08), Vector3(skirt_x, 0.68, 0.22))
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.16, 0.36, 0.08), Vector3(skirt_x, 0.68, -0.22))
	PlaceholderPalette.box(root, &"cloth_brown", Vector3(0.60, 0.18, 0.38), Vector3(0.0, 1.44, 0.0))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.68, 0.20, 0.44), Vector3(0.0, 1.66, -0.02))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.12, 0.28, 0.40), Vector3(-0.22, 1.62, 0.0))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.12, 0.28, 0.40), Vector3(0.22, 1.62, 0.0))
	PlaceholderPalette.prism(root, &"team_blue", Vector3(0.08, 0.24, 0.24), Vector3(0.0, 2.10, -0.04))
	PlaceholderPalette.sphere(root, &"gold", 0.05, 0.10, Vector3(-0.42, 1.55, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.15, 0.20, 0.12), Vector3(0.24, 0.82, 0.20))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.07, 0.22, 0.05), Vector3(-0.22, 1.06, 0.20), Vector3(0.0, 0.0, 16.0))
	return root


## Lightly armored shock fighter: bare arms, fur mantle, wild hair and twin axes.
static func _build_berserker() -> Node3D:
	var root := _new_root("BerserkerUnitModel")
	_add_legs(root, &"cloth_brown", &"leather_dark", 0.84, 0.16, 0.17)
	PlaceholderPalette.box(root, &"skin", Vector3(0.62, 0.56, 0.34), Vector3(0.0, 1.15, 0.0))
	PlaceholderPalette.box(root, &"cloth_brown", Vector3(0.74, 0.20, 0.46), Vector3(0.0, 1.41, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.11, 0.62, 0.37), Vector3(0.0, 1.16, 0.0), Vector3(0.0, 0.0, 28.0))
	PlaceholderPalette.box(root, &"cloth_brown", Vector3(0.62, 0.24, 0.38), Vector3(0.0, 0.86, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.66, 0.08, 0.42), Vector3(0.0, 0.97, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.14, 0.10, 0.06), Vector3(0.0, 0.97, 0.215))
	var arm_left: Node3D = _add_arm(root, "ArmLeft", -1.0, Vector3(-30.0, 0.0, -52.0), &"skin", &"leather_dark", 0.56, 0.18, 0.40, 1.40)
	var arm_right: Node3D = _add_arm(root, "ArmRight", 1.0, Vector3(-30.0, 0.0, 52.0), &"skin", &"leather_dark", 0.56, 0.18, 0.40, 1.40)
	PlaceholderPalette.box(arm_left, &"team_blue", Vector3(0.20, 0.10, 0.20), Vector3(0.0, -0.30, 0.0))
	PlaceholderPalette.box(arm_right, &"team_blue", Vector3(0.20, 0.10, 0.20), Vector3(0.0, -0.30, 0.0))
	_add_head(root, 1.66)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.34, 0.06, 0.05), Vector3(0.0, 1.73, 0.17))
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.28, 0.16, 0.10), Vector3(0.0, 1.55, 0.17))
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.42, 0.28, 0.42), Vector3(0.0, 1.83, -0.03))
	PlaceholderPalette.prism(root, &"hair_brown", Vector3(0.18, 0.34, 0.18), Vector3(0.0, 2.12, -0.03))
	PlaceholderPalette.prism(root, &"hair_brown", Vector3(0.13, 0.26, 0.15), Vector3(-0.17, 2.04, -0.03), Vector3(0.0, 0.0, 24.0))
	PlaceholderPalette.prism(root, &"hair_brown", Vector3(0.13, 0.26, 0.15), Vector3(0.17, 2.04, -0.03), Vector3(0.0, 0.0, -24.0))
	# Twin bearded axes held upright at either side, blades facing outward.
	for side: float in [-1.0, 1.0]:
		var axe := PlaceholderPalette.group(root, "WarAxeLeft" if side < 0.0 else "WarAxeRight", Vector3(side * 0.86, 0.05, 0.34), Vector3(0.0, 0.0, -side * 10.0))
		PlaceholderPalette.cylinder(axe, &"wood_light", 0.035, 0.04, 1.12, Vector3(0.0, 0.56, 0.0), Vector3.ZERO, 5)
		PlaceholderPalette.box(axe, &"steel_dark", Vector3(0.24, 0.26, 0.07), Vector3(side * 0.11, 0.92, 0.0))
		PlaceholderPalette.prism(axe, &"steel_light", Vector3(0.12, 0.34, 0.058), Vector3(side * 0.26, 0.92, 0.0), Vector3(0.0, 0.0, -side * 90.0))
		PlaceholderPalette.box(axe, &"steel_dark", Vector3(0.10, 0.09, 0.06), Vector3(side * -0.13, 0.92, 0.0))
		PlaceholderPalette.box(axe, &"leather", Vector3(0.075, 0.26, 0.075), Vector3(0.0, 0.48, 0.0))
	# Beauty pass: shaggy fur mantle tufts, bone trophy skull, war paint and bracers.
	for tuft_x: float in [-0.32, -0.12, 0.12, 0.32]:
		PlaceholderPalette.sphere(root, &"fur", 0.17, 0.30, Vector3(tuft_x, 1.47, -0.04), Vector3.ZERO, 6, 3)
		PlaceholderPalette.sphere(root, &"fur_dark", 0.14, 0.26, Vector3(tuft_x, 1.39, 0.14), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(root, &"fur_dark", Vector3(0.74, 0.13, 0.48), Vector3(0.0, 1.32, 0.0))
	# Trophy skull pauldron with horns on the left shoulder; fur boot trim.
	PlaceholderPalette.sphere(root, &"bone", 0.18, 0.30, Vector3(-0.44, 1.56, 0.02), Vector3.ZERO, 6, 3)
	PlaceholderPalette.prism(root, &"bone", Vector3(0.09, 0.28, 0.09), Vector3(-0.58, 1.72, 0.02), Vector3(0.0, 0.0, 30.0))
	PlaceholderPalette.prism(root, &"bone", Vector3(0.09, 0.28, 0.09), Vector3(-0.30, 1.72, 0.02), Vector3(0.0, 0.0, -30.0))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.06, 0.05, 0.04), Vector3(-0.49, 1.58, 0.18))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.06, 0.05, 0.04), Vector3(-0.39, 1.58, 0.18))
	# Blue war paint bands and a necklace of teeth.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.30, 0.055, 0.04), Vector3(0.0, 1.34, 0.18))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.06, 0.16, 0.04), Vector3(-0.10, 1.24, 0.18), Vector3(0.0, 0.0, 18.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.06, 0.16, 0.04), Vector3(0.10, 1.24, 0.18), Vector3(0.0, 0.0, -18.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.26, 0.05, 0.04), Vector3(0.0, 1.70, 0.175))
	for tooth_x: float in [-0.13, -0.04, 0.05, 0.14]:
		PlaceholderPalette.prism(root, &"bone", Vector3(0.06, 0.13, 0.05), Vector3(tooth_x, 1.44, 0.20), Vector3(180.0, 0.0, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"leather_dark", Vector3(0.20, 0.12, 0.20), Vector3(side * 0.41, 1.26, 0.0))
		PlaceholderPalette.sphere(root, &"fur_dark", 0.145, 0.18, Vector3(side * 0.16, 0.27, 0.02), Vector3.ZERO, 6, 2)
	return root


## Light fast javelin thrower with a small buckler and a back quiver of javelins.
static func _build_skirmisher() -> Node3D:
	var root := _new_root("SkirmisherUnitModel")
	_add_legs(root, &"cloth_cream", &"leather_dark", 0.82, 0.13, 0.14)
	PlaceholderPalette.box(root, &"cloth_olive", Vector3(0.50, 0.54, 0.28), Vector3(0.0, 1.12, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.56, 0.08, 0.32), Vector3(0.0, 0.86, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.10, 0.64, 0.05), Vector3(0.0, 1.14, 0.155), Vector3(0.0, 0.0, 32.0))
	_add_arm(root, "ArmLeft", -1.0, Vector3(-48.0, 0.0, -22.0), &"cloth_olive", &"skin", 0.52, 0.13, 0.34, 1.36)
	_add_arm(root, "ArmRight", 1.0, Vector3(-140.0, 0.0, 20.0), &"cloth_olive", &"skin", 0.52, 0.13, 0.34, 1.36)
	_add_head(root, 1.64)
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.34, 0.16, 0.36), Vector3(0.0, 1.84, -0.02))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.36, 0.07, 0.37), Vector3(0.0, 1.77, 0.0))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.10, 0.28, 0.10), Vector3(0.0, 1.70, -0.24), Vector3(18.0, 0.0, 0.0))
	# Small round buckler on the left forearm.
	var buckler := PlaceholderPalette.group(root, "Buckler", Vector3(-0.56, 1.10, 0.38), Vector3(0.0, -20.0, 0.0))
	PlaceholderPalette.cylinder(buckler, &"team_blue", 0.25, 0.25, 0.06, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 10)
	PlaceholderPalette.torus(buckler, &"gold", 0.20, 0.27, Vector3(0.0, 0.0, 0.02), Vector3(90.0, 0.0, 0.0), 10, 4)
	PlaceholderPalette.cylinder(buckler, &"wood_dark", 0.07, 0.07, 0.07, Vector3(0.0, 0.0, 0.06), Vector3(90.0, 0.0, 0.0), 6)
	# Back quiver stuffed with long javelins.
	var quiver := PlaceholderPalette.group(root, "JavelinQuiver", Vector3(0.20, 1.14, -0.28), Vector3(0.0, 0.0, -22.0))
	PlaceholderPalette.box(quiver, &"leather", Vector3(0.17, 0.54, 0.15), Vector3.ZERO)
	PlaceholderPalette.box(quiver, &"leather_dark", Vector3(0.19, 0.07, 0.17), Vector3(0.0, 0.25, 0.0))
	for offset: Vector3 in [Vector3(-0.04, 0.28, 0.0), Vector3(0.045, 0.25, 0.03), Vector3(0.0, 0.22, -0.04)]:
		PlaceholderPalette.box(quiver, &"wood_light", Vector3(0.03, 1.02, 0.03), offset)
		PlaceholderPalette.prism(quiver, &"steel_light", Vector3(0.07, 0.16, 0.035), offset + Vector3(0.0, 0.58, 0.0))
	# Javelin ready in the raised right hand, pointing forward.
	var javelin := PlaceholderPalette.group(root, "Javelin", Vector3(0.56, 1.76, 0.36), Vector3(14.0, 0.0, 0.0))
	PlaceholderPalette.cylinder(javelin, &"wood_light", 0.028, 0.028, 1.45, Vector3(0.0, 0.0, 0.36), Vector3(90.0, 0.0, 0.0), 5)
	PlaceholderPalette.prism(javelin, &"steel_light", Vector3(0.09, 0.22, 0.04), Vector3(0.0, 0.0, 1.19), Vector3(90.0, 0.0, 0.0))
	PlaceholderPalette.box(javelin, &"leather_dark", Vector3(0.06, 0.20, 0.06), Vector3(0.0, 0.0, 0.0))
	PlaceholderPalette.box(javelin, &"team_blue", Vector3(0.07, 0.07, 0.12), Vector3(0.0, 0.0, -0.62))
	# Beauty pass: desert scarf mantle, feather crest, wrist bands and hip pouch.
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.54, 0.16, 0.36), Vector3(0.0, 1.42, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.58, 0.07, 0.38), Vector3(0.0, 1.34, 0.0))
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.46, 1.02, 0.06), Vector3(0.0, 0.90, -0.20), Vector3(10.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.12, 0.16, 0.05), Vector3(0.0, 1.08, 0.175))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.20, 0.06, 0.05), Vector3(0.0, 1.08, 0.175))
	PlaceholderPalette.prism(root, &"gold", Vector3(0.06, 0.26, 0.04), Vector3(0.20, 1.98, -0.16), Vector3(-24.0, 0.0, 18.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.38, 0.06, 0.39), Vector3(0.0, 1.77, 0.0))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.055, 0.10, Vector3(0.0, 1.77, 0.20))
	PlaceholderPalette.box(root, &"leather", Vector3(0.15, 0.20, 0.13), Vector3(-0.28, 0.80, 0.10))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.06, 0.30, 0.30), Vector3(-0.32, 1.38, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.06, 0.30, 0.30), Vector3(0.32, 1.38, 0.0))
	return root


## Hooded marksman with a long cloak and a tall scaled longbow.
static func _build_longbowman() -> Node3D:
	var root := _new_root("LongbowmanUnitModel")
	_add_legs(root, &"leather_dark", &"leather_dark", 0.86, 0.14, 0.15)
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.52, 0.58, 0.30), Vector3(0.0, 1.16, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.56, 0.09, 0.34), Vector3(0.0, 0.94, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.38, 0.08, 0.32), Vector3(0.0, 1.40, 0.0))
	# Long hooded cloak: back panel, shoulder mantle and peaked hood.
	PlaceholderPalette.box(root, &"forest_dark", Vector3(0.60, 1.28, 0.09), Vector3(0.0, 1.00, -0.21), Vector3(7.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"forest_dark", Vector3(0.64, 0.16, 0.42), Vector3(0.0, 1.43, -0.02))
	_add_arm(root, "ArmLeft", -1.0, Vector3(-40.0, 0.0, -24.0), &"forest_green", &"leather_light", 0.56, 0.15, 0.36, 1.38)
	_add_arm(root, "ArmRight", 1.0, Vector3(-30.0, 0.0, 12.0), &"forest_green", &"leather_light", 0.56, 0.15, 0.36, 1.38)
	_add_head(root, 1.68)
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.43, 0.28, 0.34), Vector3(0.0, 1.84, -0.06))
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.08, 0.32, 0.34), Vector3(-0.215, 1.76, -0.04))
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.08, 0.32, 0.34), Vector3(0.215, 1.76, -0.04))
	PlaceholderPalette.prism(root, &"forest_dark", Vector3(0.28, 0.26, 0.28), Vector3(0.0, 2.10, -0.13), Vector3(-20.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"forest_dark", Vector3(0.44, 0.06, 0.07), Vector3(0.0, 1.95, 0.05))
	# Beauty pass: leaf cloak clasp, bracer, arm guard and belt pouch.
	PlaceholderPalette.sphere(root, &"gold_bright", 0.075, 0.13, Vector3(0.0, 1.62, 0.20))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.46, 0.09, 0.38), Vector3(0.0, 0.86, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.16, 0.22, 0.13), Vector3(-0.27, 0.80, 0.12))
	PlaceholderPalette.box(root, &"leather_light", Vector3(0.08, 0.34, 0.32), Vector3(-0.33, 1.22, 0.0))
	PlaceholderPalette.box(root, &"cloth_navy", Vector3(0.46, 0.10, 0.06), Vector3(0.0, 0.62, 0.17))
	PlaceholderPalette.box(root, &"forest_light", Vector3(0.52, 0.06, 0.33), Vector3(0.0, 1.08, 0.0))
	_add_quiver(root, Vector3(0.22, 1.18, -0.30), Vector3(0.0, 0.0, -18.0))
	_add_bow(root, Vector3(-0.70, 1.04, 0.36), Vector3(0.0, 26.0, -4.0), 1.42)
	return root


## Support infantry carrying a tall pole banner with a blue flag and green cross.
static func _build_banner_bearer() -> Node3D:
	var root := _new_root("BannerBearerUnitModel")
	_add_legs(root, &"cloth_olive", &"leather_dark", 0.84, 0.15, 0.16)
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.58, 0.58, 0.34), Vector3(0.0, 1.15, 0.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.08, 0.56, 0.36), Vector3(-0.14, 1.16, 0.0), Vector3(0.0, 0.0, 20.0))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.08, 0.56, 0.36), Vector3(0.14, 1.16, 0.0), Vector3(0.0, 0.0, -20.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.30, 0.76, 0.05), Vector3(0.0, 0.98, 0.19))
	PlaceholderPalette.box(root, &"gold", Vector3(0.32, 0.07, 0.06), Vector3(0.0, 0.62, 0.19))
	PlaceholderPalette.box(root, &"heal_green", Vector3(0.14, 0.14, 0.06), Vector3(0.0, 1.16, 0.215))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.62, 0.09, 0.38), Vector3(0.0, 0.93, 0.0))
	PlaceholderPalette.sphere(root, &"leather_light", 0.15, 0.24, Vector3(-0.41, 1.43, 0.0))
	PlaceholderPalette.sphere(root, &"cloth_cream", 0.15, 0.24, Vector3(0.41, 1.43, 0.0))
	PlaceholderPalette.box(root, &"leather_light", Vector3(0.18, 0.20, 0.10), Vector3(0.28, 0.86, 0.19))
	_add_arm(root, "ArmLeft", -1.0, Vector3(-52.0, 0.0, -14.0), &"cloth_cream", &"leather_light", 0.58, 0.15, 0.40, 1.40)
	_add_arm(root, "ArmRight", 1.0, Vector3(-20.0, 0.0, 16.0), &"cloth_cream", &"skin", 0.58, 0.15, 0.40, 1.40)
	_add_head(root, 1.66)
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.38, 0.24, 0.40), Vector3(0.0, 1.82, -0.02))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.40, 0.07, 0.41), Vector3(0.0, 1.76, 0.0))
	# Tall banner pole with crossbar, gold finial, blue flag and green cross.
	var banner := PlaceholderPalette.group(root, "Banner", Vector3(-0.60, 0.0, 0.30))
	PlaceholderPalette.cylinder(banner, &"wood_dark", 0.045, 0.055, 3.30, Vector3(0.0, 1.65, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.sphere(banner, &"gold", 0.085, 0.20, Vector3(0.0, 3.36, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(banner, &"wood_light", Vector3(0.90, 0.07, 0.07), Vector3(0.43, 3.16, 0.0))
	PlaceholderPalette.box(banner, &"team_blue", Vector3(0.78, 0.88, 0.05), Vector3(0.45, 2.68, 0.0))
	PlaceholderPalette.box(banner, &"gold", Vector3(0.82, 0.08, 0.06), Vector3(0.45, 3.12, 0.0))
	PlaceholderPalette.box(banner, &"gold", Vector3(0.82, 0.08, 0.06), Vector3(0.45, 2.24, 0.0))
	PlaceholderPalette.box(banner, &"heal_green", Vector3(0.16, 0.48, 0.065), Vector3(0.45, 2.68, 0.0))
	PlaceholderPalette.box(banner, &"heal_green", Vector3(0.48, 0.16, 0.065), Vector3(0.45, 2.68, 0.0))
	PlaceholderPalette.prism(banner, &"team_blue", Vector3(0.78, 0.26, 0.05), Vector3(0.45, 2.11, 0.0), Vector3(0.0, 0.0, 180.0))
	PlaceholderPalette.box(banner, &"team_blue_dark", Vector3(0.10, 0.86, 0.035), Vector3(0.05, 2.68, -0.025))
	PlaceholderPalette.box(banner, &"gold_bright", Vector3(0.24, 0.24, 0.075), Vector3(0.45, 2.68, 0.01), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.sphere(banner, &"gold_bright", 0.075, 0.15, Vector3(0.45, 2.68, 0.045))
	for streamer: float in [0.0, 1.0]:
		PlaceholderPalette.box(banner, &"team_blue_light", Vector3(0.09, 0.62, 0.04), Vector3(0.86 + streamer * 0.13, 2.98 - streamer * 0.16, 0.0), Vector3(0.0, 0.0, -14.0 - streamer * 12.0))
		PlaceholderPalette.box(banner, &"gold", Vector3(0.11, 0.06, 0.05), Vector3(0.98 + streamer * 0.13, 2.68 - streamer * 0.16, 0.0), Vector3(0.0, 0.0, -14.0 - streamer * 12.0))
	for ring_y: float in [2.20, 3.10]:
		PlaceholderPalette.torus(banner, &"gold", 0.05, 0.09, Vector3(0.0, ring_y, 0.0), Vector3.ZERO, 8, 4)
	# Beauty pass: plumed pole-guard helm, padded shoulder plates, mail skirt and hip satchel.
	PlaceholderPalette.prism(root, &"team_blue", Vector3(0.09, 0.28, 0.30), Vector3(0.0, 2.14, -0.06), Vector3(-14.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.42, 0.07, 0.43), Vector3(0.0, 1.80, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.30, 0.10, 0.42), Vector3(side * 0.42, 1.52, 0.0))
		PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.14, 0.34, 0.07), Vector3(side * 0.17, 0.68, 0.20))
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.14, 0.24, 0.07), Vector3(side * 0.34, 0.68, -0.19))
	PlaceholderPalette.box(root, &"gold", Vector3(0.08, 0.08, 0.05), Vector3(0.0, 0.93, 0.215))
	PlaceholderPalette.box(root, &"leather", Vector3(0.20, 0.24, 0.14), Vector3(-0.34, 0.80, 0.08))
	PlaceholderPalette.box(root, &"heal_green", Vector3(0.10, 0.10, 0.045), Vector3(-0.34, 0.82, 0.16))
	PlaceholderPalette.sphere(root, &"cloth_white", 0.16, 0.28, Vector3(0.0, 1.64, -0.02))
	return root


## Light outrider on a lean, smaller horse with a green cloak and short spear.
static func _build_scout() -> Node3D:
	var root := _new_root("ScoutUnitModel")
	# Lean horse (faces +Z): narrower barrel, longer legs, small ears.
	PlaceholderPalette.box(root, &"leather", Vector3(0.50, 0.52, 1.34), Vector3(0.0, 1.02, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.28, 0.62, 0.34), Vector3(0.0, 1.36, 0.54), Vector3(26.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.22, 0.24, 0.50), Vector3(0.0, 1.70, 0.82), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.08, 0.54, 0.16), Vector3(0.0, 1.50, 0.44), Vector3(26.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.10, 0.50, 0.12), Vector3(0.0, 0.92, -0.74), Vector3(-20.0, 0.0, 0.0))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.prism(root, &"leather", Vector3(0.07, 0.14, 0.06), Vector3(side * 0.075, 1.86, 0.74), Vector3(0.0, 0.0, side * -10.0))
		for end_z: float in [-0.46, 0.46]:
			var leg_pivot: Node3D = _quad_pivot(root, side * 0.17, end_z, 0.78)
			_box_on_pivot(leg_pivot, &"leather", Vector3(0.13, 0.80, 0.15), Vector3(side * 0.17, 0.40, end_z))
			_box_on_pivot(leg_pivot, &"hair_dark", Vector3(0.17, 0.10, 0.19), Vector3(side * 0.17, 0.05, end_z + 0.02))
	# Blue saddle trim and dark green saddle pad.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.58, 0.06, 0.56), Vector3(0.0, 1.28, -0.04))
	PlaceholderPalette.box(root, &"forest_dark", Vector3(0.52, 0.07, 0.50), Vector3(0.0, 1.32, -0.04))
	# Rider: forest-green tunic, long dark cloak, green hood and blue scarf.
	for side: float in [-1.0, 1.0]:
		var rider_pivot: Node3D = _rider_pivot(root, side * 0.33, 1.30)
		_box_on_pivot(rider_pivot, &"forest_dark", Vector3(0.13, 0.48, 0.20), Vector3(side * 0.33, 1.08, 0.0))
		_box_on_pivot(rider_pivot, &"leather_dark", Vector3(0.15, 0.14, 0.24), Vector3(side * 0.34, 0.80, 0.04))
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.48, 0.52, 0.30), Vector3(0.0, 1.68, -0.04))
	PlaceholderPalette.box(root, &"forest_dark", Vector3(0.50, 0.86, 0.08), Vector3(0.0, 1.66, -0.26), Vector3(14.0, 0.0, 0.0))
	_add_arm(root, "ArmLeft", -1.0, Vector3(-48.0, 0.0, -16.0), &"forest_green", &"leather_light", 0.50, 0.13, 0.34, 1.86)
	_add_arm(root, "ArmRight", 1.0, Vector3(-40.0, 0.0, 18.0), &"forest_green", &"leather_light", 0.50, 0.13, 0.34, 1.86)
	_add_head(root, 2.12)
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.42, 0.26, 0.32), Vector3(0.0, 2.27, -0.08))
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.08, 0.30, 0.32), Vector3(-0.21, 2.16, -0.06))
	PlaceholderPalette.box(root, &"forest_green", Vector3(0.08, 0.30, 0.32), Vector3(0.21, 2.16, -0.06))
	PlaceholderPalette.prism(root, &"forest_dark", Vector3(0.24, 0.20, 0.24), Vector3(0.0, 2.46, -0.14), Vector3(-20.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.45, 0.09, 0.42), Vector3(0.0, 2.02, -0.04))
	PlaceholderPalette.box(root, &"gold", Vector3(0.10, 0.10, 0.05), Vector3(0.0, 2.02, 0.18))
	# Short hunting spear angled forward, with blue pennant.
	var spear := PlaceholderPalette.group(root, "ScoutSpear", Vector3(0.62, 1.30, 0.30), Vector3(38.0, 0.0, -6.0))
	PlaceholderPalette.cylinder(spear, &"wood_light", 0.03, 0.035, 1.76, Vector3(0.0, 0.48, 0.0), Vector3.ZERO, 5)
	PlaceholderPalette.prism(spear, &"steel_light", Vector3(0.12, 0.28, 0.05), Vector3(0.0, 1.50, 0.0))
	PlaceholderPalette.box(spear, &"team_blue", Vector3(0.26, 0.12, 0.03), Vector3(0.13, 1.32, 0.0))
	PlaceholderPalette.box(spear, &"gold", Vector3(0.05, 0.07, 0.05), Vector3(0.0, 1.36, 0.0))
	# Beauty pass: horse tack (bridle, reins, saddle bags, bedroll) and rider hood.
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.30, 0.08, 0.36), Vector3(0.0, 1.79, 0.76), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.10, 0.42, 0.10), Vector3(0.18, 1.52, 0.62), Vector3(22.0, 0.0, -8.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.20, 0.30, 0.34), Vector3(-0.36, 1.18, -0.24))
	PlaceholderPalette.box(root, &"leather", Vector3(0.20, 0.30, 0.34), Vector3(0.36, 1.18, -0.24))
	PlaceholderPalette.box(root, &"gold", Vector3(0.22, 0.06, 0.36), Vector3(-0.36, 1.34, -0.24))
	PlaceholderPalette.box(root, &"gold", Vector3(0.22, 0.06, 0.36), Vector3(0.36, 1.34, -0.24))
	PlaceholderPalette.sphere(root, &"leather_light", 0.14, 0.20, Vector3(-0.20, 1.95, 0.90))
	PlaceholderPalette.sphere(root, &"leather_light", 0.14, 0.20, Vector3(0.20, 1.95, 0.90))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.07, 0.07, 0.07), Vector3(-0.13, 1.82, 1.00))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.07, 0.07, 0.07), Vector3(0.13, 1.82, 1.00))
	return root


## Heavy cavalry: taller barded warhorse, armored rider and a very long lance.
static func _build_lancer() -> Node3D:
	var root := _new_root("LancerUnitModel")
	# Tall warhorse (faces +Z) with steel-plated head and team-blue barding.
	PlaceholderPalette.box(root, &"leather", Vector3(0.72, 0.74, 1.66), Vector3(0.0, 1.30, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.42, 0.86, 0.48), Vector3(0.0, 1.76, 0.68), Vector3(25.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"leather", Vector3(0.32, 0.34, 0.62), Vector3(0.0, 2.20, 1.00), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"steel", Vector3(0.36, 0.14, 0.54), Vector3(0.0, 2.33, 1.00), Vector3(18.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.12, 0.74, 0.24), Vector3(0.0, 1.93, 0.56), Vector3(25.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.14, 0.62, 0.16), Vector3(0.0, 1.14, -0.92), Vector3(-18.0, 0.0, 0.0))
	for side: float in [-1.0, 1.0]:
		for end_z: float in [-0.60, 0.60]:
			var leg_pivot: Node3D = _quad_pivot(root, side * 0.24, end_z, 0.92)
			_box_on_pivot(leg_pivot, &"leather", Vector3(0.20, 0.96, 0.22), Vector3(side * 0.24, 0.48, end_z))
			_box_on_pivot(leg_pivot, &"hair_dark", Vector3(0.24, 0.13, 0.26), Vector3(side * 0.24, 0.065, end_z + 0.02))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.07, 0.56, 0.94), Vector3(side * 0.39, 1.28, -0.05))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.70, 0.48, 0.09), Vector3(0.0, 1.28, 0.86))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.78, 0.08, 0.72), Vector3(0.0, 1.70, -0.02))
	# Armored rider (pivoted legs grip the saddle).
	for side: float in [-1.0, 1.0]:
		var rider_pivot: Node3D = _rider_pivot(root, side * 0.46, 1.64)
		_box_on_pivot(rider_pivot, &"cloth_olive", Vector3(0.17, 0.60, 0.25), Vector3(side * 0.46, 1.36, 0.0))
	PlaceholderPalette.box(root, &"steel", Vector3(0.62, 0.62, 0.38), Vector3(0.0, 2.04, -0.02))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.34, 0.78, 0.06), Vector3(0.0, 1.98, 0.18))
	_add_arm(root, "ArmLeft", -1.0, Vector3(-45.0, 0.0, -15.0), &"steel", &"steel_dark", 0.56, 0.17, 0.40, 2.28)
	_add_arm(root, "ArmRight", 1.0, Vector3(-35.0, 0.0, 20.0), &"steel", &"steel_dark", 0.56, 0.17, 0.40, 2.28)
	_add_head(root, 2.56)
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.42, 0.30, 0.42), Vector3(0.0, 2.72, -0.02))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.34, 0.06, 0.05), Vector3(0.0, 2.70, 0.195))
	PlaceholderPalette.prism(root, &"team_blue", Vector3(0.11, 0.28, 0.46), Vector3(0.0, 2.98, -0.04))
	# Long couched lance with steel vamplate and blue pennant.
	var lance := PlaceholderPalette.group(root, "Lance", Vector3(0.68, 1.78, 0.32), Vector3(55.0, 0.0, -5.0))
	PlaceholderPalette.cylinder(lance, &"wood_light", 0.04, 0.05, 3.5, Vector3(0.0, 0.75, 0.0), Vector3.ZERO, 5)
	PlaceholderPalette.cylinder(lance, &"steel_dark", 0.13, 0.13, 0.10, Vector3(0.0, 1.12, 0.0), Vector3.ZERO, 6)
	PlaceholderPalette.prism(lance, &"steel_light", Vector3(0.18, 0.48, 0.09), Vector3(0.0, 2.74, 0.0))
	PlaceholderPalette.box(lance, &"team_blue", Vector3(0.36, 0.18, 0.035), Vector3(0.22, 2.28, 0.0))
	PlaceholderPalette.box(lance, &"gold", Vector3(0.40, 0.05, 0.045), Vector3(0.21, 2.17, 0.0))
	PlaceholderPalette.box(lance, &"team_blue_light", Vector3(0.22, 0.11, 0.03), Vector3(0.30, 2.40, 0.0), Vector3(0.0, 0.0, 18.0))
	# Beauty pass: gilded barding, rider cape, plumed helm, reins and horse tack.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"gold", Vector3(0.075, 0.08, 0.98), Vector3(side * 0.39, 1.58, -0.05))
		PlaceholderPalette.box(root, &"gold", Vector3(0.075, 0.08, 0.98), Vector3(side * 0.39, 1.02, -0.05))
		PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.085, 0.50, 0.14), Vector3(side * 0.42, 1.28, -0.34))
		PlaceholderPalette.box(root, &"gold", Vector3(0.45, 0.07, 0.34), Vector3(side * 0.47, 2.34, -0.02))
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.12, 0.28, 0.40), Vector3(side * 0.32, 2.46, -0.02))
		PlaceholderPalette.prism(root, &"leather", Vector3(0.08, 0.20, 0.07), Vector3(side * 0.16, 2.62, 0.96), Vector3(0.0, 0.0, side * -14.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.74, 0.09, 0.09), Vector3(0.0, 1.10, 0.915))
	PlaceholderPalette.box(root, &"team_blue_light", Vector3(0.26, 0.26, 0.08), Vector3(0.0, 1.28, 0.92), Vector3(0.0, 0.0, 45.0))
	PlaceholderPalette.box(root, &"team_blue_dark", Vector3(0.72, 1.16, 0.09), Vector3(0.0, 1.86, -0.26), Vector3(10.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.74, 0.08, 0.10), Vector3(0.0, 1.32, -0.36), Vector3(10.0, 0.0, 0.0))
	PlaceholderPalette.prism(root, &"team_blue_light", Vector3(0.10, 0.44, 0.34), Vector3(0.0, 3.05, -0.06))
	PlaceholderPalette.prism(root, &"crimson", Vector3(0.12, 0.32, 0.22), Vector3(0.0, 2.92, -0.26), Vector3(-24.0, 0.0, 0.0))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.07, 0.12, Vector3(0.0, 2.90, 0.20))
	PlaceholderPalette.sphere(root, &"hair_dark", 0.055, 0.09, Vector3(-0.20, 2.30, 1.16))
	PlaceholderPalette.sphere(root, &"hair_dark", 0.055, 0.09, Vector3(0.20, 2.30, 1.16))
	PlaceholderPalette.box(root, &"leather_dark", Vector3(0.62, 0.06, 0.06), Vector3(0.30, 2.46, 0.52), Vector3(38.0, 0.0, 0.0))
	return root


## Low quadruped war beast: lean body, four clawed legs, bared fangs and harness.
static func _build_war_hound() -> Node3D:
	var root := _new_root("WarHoundUnitModel")
	# Barrel, deep chest, rear haunch and bristling hackles.
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.46, 0.46, 1.02), Vector3(0.0, 0.72, -0.04))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.52, 0.54, 0.50), Vector3(0.0, 0.78, 0.34))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.44, 0.42, 0.40), Vector3(0.0, 0.70, -0.42))
	PlaceholderPalette.prism(root, &"hair_brown", Vector3(0.14, 0.22, 0.46), Vector3(0.0, 1.00, -0.14))
	# Neck, head, muzzle, nose, ears, glowing eyes and downward fangs.
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.34, 0.36, 0.40), Vector3(0.0, 0.94, 0.46), Vector3(28.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.34, 0.32, 0.38), Vector3(0.0, 1.10, 0.70))
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.22, 0.20, 0.28), Vector3(0.0, 1.04, 0.96))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.10, 0.09, 0.06), Vector3(0.0, 1.08, 1.10))
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.prism(root, &"hair_dark", Vector3(0.09, 0.18, 0.07), Vector3(side * 0.12, 1.30, 0.60), Vector3(0.0, 0.0, side * -14.0))
		PlaceholderPalette.box(root, &"flame_orange", Vector3(0.05, 0.035, 0.05), Vector3(side * 0.12, 1.16, 0.87))
		PlaceholderPalette.prism(root, &"cloth_white", Vector3(0.045, 0.12, 0.04), Vector3(side * 0.07, 0.91, 1.03), Vector3(180.0, 0.0, 0.0))
	# Team-blue spiked collar, gold tag and back harness.
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.42, 0.15, 0.15), Vector3(0.0, 0.87, 0.48), Vector3(28.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"gold", Vector3(0.13, 0.10, 0.06), Vector3(0.0, 0.83, 0.59))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.50, 0.08, 0.16), Vector3(0.0, 0.965, 0.10))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.55, 0.09, 0.14), Vector3(0.0, 0.64, 0.10))
	PlaceholderPalette.box(root, &"gold", Vector3(0.16, 0.16, 0.06), Vector3(0.0, 0.95, -0.20), Vector3(-24.0, 0.0, 0.0))
	# Four legs: upper, lower and clawed paw on the ground (y = 0).
	for side: float in [-1.0, 1.0]:
		for end_z: float in [-0.46, 0.36]:
			var leg_pivot: Node3D = _quad_pivot(root, side * 0.20, end_z, 0.56)
			_box_on_pivot(leg_pivot, &"hair_dark", Vector3(0.15, 0.44, 0.20), Vector3(side * 0.20, 0.46, end_z))
			_box_on_pivot(leg_pivot, &"hair_brown", Vector3(0.12, 0.30, 0.14), Vector3(side * 0.20, 0.20, end_z))
			_box_on_pivot(leg_pivot, &"leather_dark", Vector3(0.16, 0.10, 0.25), Vector3(side * 0.20, 0.05, end_z + 0.04))
	# Raised whip tail with lighter tip.
	PlaceholderPalette.box(root, &"hair_dark", Vector3(0.11, 0.13, 0.52), Vector3(0.0, 0.88, -0.74), Vector3(32.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"hair_brown", Vector3(0.09, 0.11, 0.22), Vector3(0.0, 1.05, -1.01), Vector3(32.0, 0.0, 0.0))
	# Beauty pass: spiked collar, plate back armor with gold studs, shaggy ruff and claws.
	for spike_x: float in [-0.13, 0.0, 0.13]:
		PlaceholderPalette.prism(root, &"steel_light", Vector3(0.09, 0.20, 0.09), Vector3(spike_x, 1.10, 0.52), Vector3(28.0, 0.0, 0.0))
	PlaceholderPalette.prism(root, &"steel_light", Vector3(0.10, 0.22, 0.10), Vector3(0.0, 0.80, 0.66), Vector3(90.0, 0.0, 0.0))
	PlaceholderPalette.box(root, &"steel_dark", Vector3(0.44, 0.08, 0.72), Vector3(0.0, 0.975, -0.04))
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.32, 0.06, 0.50), Vector3(0.0, 1.02, -0.04))
	for stud_z: float in [-0.36, -0.12, 0.12, 0.36]:
		PlaceholderPalette.sphere(root, &"gold_bright", 0.045, 0.08, Vector3(0.0, 1.05, stud_z))
		PlaceholderPalette.box(root, &"steel_dark", Vector3(0.50, 0.05, 0.10), Vector3(0.0, 0.94, stud_z - 0.04))
	# Shaggy fur ruff around the neck, brow ridge and dark muzzle bridge.
	for ruff_side: float in [-1.0, 1.0]:
		PlaceholderPalette.sphere(root, &"fur", 0.17, 0.32, Vector3(ruff_side * 0.20, 0.92, 0.30), Vector3.ZERO, 6, 3)
		PlaceholderPalette.box(root, &"fur_dark", Vector3(0.10, 0.06, 0.30), Vector3(ruff_side * 0.13, 1.24, 0.72), Vector3(0.0, 0.0, ruff_side * 14.0))
		# Front leg greaves and bone-white claw tips (follow each leg pivot).
		for end_z: float in [-0.46, 0.36]:
			var leg_pivot: Node3D = _quad_pivot_node(root, ruff_side * 0.20, end_z)
			if leg_pivot == null:
				continue
			_box_on_pivot(leg_pivot, &"leather_dark", Vector3(0.17, 0.16, 0.21), Vector3(ruff_side * 0.20, 0.30, end_z))
			for claw_x: float in [-0.05, 0.0, 0.05]:
				var claw_pos: Vector3 = Vector3(ruff_side * 0.20 + claw_x, 0.035, end_z + 0.18) - leg_pivot.position
				PlaceholderPalette.prism(leg_pivot, &"bone", Vector3(0.035, 0.09, 0.035), claw_pos, Vector3(90.0, 0.0, 0.0))
	PlaceholderPalette.sphere(root, &"fur", 0.20, 0.36, Vector3(0.0, 0.80, 0.42), Vector3.ZERO, 6, 3)
	PlaceholderPalette.prism(root, &"fur", Vector3(0.14, 0.24, 0.40), Vector3(0.0, 1.06, -0.36))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.06, 0.11, Vector3(0.0, 0.72, 0.50))
	return root


## Wooden ballista siege engine: wheeled chassis, tall frame, swept bow arms and a big loaded bolt.
static func _build_ballista() -> Node3D:
	var root := _new_root("BallistaUnitModel")
	# Chassis: side rails, three cross beams, bolt stock and team-blue side panels.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.18, 0.20, 2.20), Vector3(side * 0.52, 0.66, 0.0))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.06, 0.24, 0.66), Vector3(side * 0.63, 0.66, 0.10))
		for end_z: float in [-0.72, 0.72]:
			PlaceholderPalette.cylinder(root, &"wood_dark", 0.44, 0.44, 0.16, Vector3(side * 0.76, 0.44, end_z), Vector3(0.0, 0.0, 90.0), 8)
			PlaceholderPalette.cylinder(root, &"log_end", 0.15, 0.15, 0.20, Vector3(side * 0.76, 0.44, end_z), Vector3(0.0, 0.0, 90.0), 6)
	for beam_z: float in [-0.95, 0.0, 0.95]:
		PlaceholderPalette.box(root, &"wood", Vector3(1.24, 0.16, 0.18), Vector3(0.0, 0.66, beam_z))
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.26, 0.18, 2.00), Vector3(0.0, 0.96, 0.12))
	# Tall front frame, shorter rear uprights and sloped side rails.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood", Vector3(0.20, 1.10, 0.20), Vector3(side * 0.46, 1.17, 0.70))
		PlaceholderPalette.box(root, &"wood", Vector3(0.16, 0.72, 0.16), Vector3(side * 0.46, 0.99, -0.30))
		PlaceholderPalette.box(root, &"wood_dark", Vector3(0.14, 0.14, 1.08), Vector3(side * 0.46, 1.53, 0.20), Vector3(-20.8, 0.0, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(1.20, 0.16, 0.20), Vector3(0.0, 1.78, 0.70))
	# Swept bow arms, torsion bundles and the bowstring.
	for side: float in [-1.0, 1.0]:
		PlaceholderPalette.box(root, &"wood_light", Vector3(1.10, 0.14, 0.15), Vector3(side * 0.56, 1.40, 0.64), Vector3(0.0, side * 33.0, 0.0))
		PlaceholderPalette.cylinder(root, &"leather_dark", 0.11, 0.11, 0.42, Vector3(side * 0.16, 1.40, 0.92), Vector3.ZERO, 6)
	PlaceholderPalette.box(root, &"cloth_cream", Vector3(1.86, 0.035, 0.035), Vector3(0.0, 1.40, 0.34))
	# Loaded giant bolt: shaft, broad steel head and blue fletching.
	var bolt := PlaceholderPalette.group(root, "BigBolt", Vector3(0.0, 1.12, 0.14))
	PlaceholderPalette.cylinder(bolt, &"wood_light", 0.05, 0.05, 2.20, Vector3(0.0, 0.0, 0.52), Vector3(90.0, 0.0, 0.0), 6)
	PlaceholderPalette.prism(bolt, &"steel_light", Vector3(0.24, 0.46, 0.14), Vector3(0.0, 0.0, 1.85), Vector3(90.0, 0.0, 0.0))
	PlaceholderPalette.box(bolt, &"team_blue", Vector3(0.28, 0.02, 0.34), Vector3(0.0, 0.0, -0.45))
	PlaceholderPalette.box(bolt, &"team_blue", Vector3(0.02, 0.28, 0.34), Vector3(0.0, 0.0, -0.45))
	# Rear windlass drum.
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.08, 0.08, 0.80, Vector3(0.0, 0.98, -0.98), Vector3(0.0, 0.0, 90.0), 6)
	# Beauty pass: iron wheel rims, reinforced frame bands, windlass cranks, spare bolts and banner.
	for side: float in [-1.0, 1.0]:
		for end_z: float in [-0.72, 0.72]:
			PlaceholderPalette.torus(root, &"iron_dark", 0.39, 0.47, Vector3(side * 0.80, 0.44, end_z), Vector3(0.0, 0.0, 90.0), 10, 4)
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.24, 0.10, 0.24), Vector3(side * 0.46, 1.52, 0.70))
		PlaceholderPalette.box(root, &"iron_dark", Vector3(0.22, 0.10, 0.22), Vector3(side * 0.46, 1.06, 0.70))
		PlaceholderPalette.box(root, &"gold", Vector3(0.08, 0.20, 0.08), Vector3(side * 0.30, 0.96, -0.98))
		PlaceholderPalette.box(root, &"wood_light", Vector3(0.06, 0.30, 0.06), Vector3(side * 0.30, 1.08, -0.98))
	PlaceholderPalette.box(root, &"gold", Vector3(0.30, 0.07, 0.08), Vector3(0.0, 0.96, 1.02))
	PlaceholderPalette.torus(root, &"cloth_cream", 0.16, 0.22, Vector3(0.58, 0.90, -0.35), Vector3(90.0, 0.0, 0.0), 8, 4)
	PlaceholderPalette.torus(root, &"cloth_cream", 0.12, 0.17, Vector3(0.58, 0.90, -0.35), Vector3(90.0, 0.0, 0.0), 8, 4)
	# Spare bolt rack along the left rail.
	for bolt_i: int in range(3):
		var rack_z: float = -0.55 + 0.28 * float(bolt_i)
		PlaceholderPalette.cylinder(root, &"wood_light", 0.028, 0.028, 1.0, Vector3(-0.66, 0.86, rack_z), Vector3(90.0, 0.0, 0.0), 5)
		PlaceholderPalette.prism(root, &"steel_light", Vector3(0.09, 0.18, 0.05), Vector3(-0.66, 0.86, rack_z + 0.58), Vector3(90.0, 0.0, 0.0))
		PlaceholderPalette.box(root, &"team_blue", Vector3(0.10, 0.10, 0.04), Vector3(-0.66, 0.86, rack_z - 0.42))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.10, 0.16, 0.96), Vector3(-0.66, 0.80, -0.27))
	# Tall team banner on the rear-right corner.
	var flag := PlaceholderPalette.group(root, "SiegeBanner", Vector3(0.60, 0.78, -0.96))
	PlaceholderPalette.cylinder(flag, &"wood_dark", 0.035, 0.045, 1.85, Vector3(0.0, 0.92, 0.0), Vector3.ZERO, 5)
	PlaceholderPalette.sphere(flag, &"gold_bright", 0.07, 0.14, Vector3(0.0, 1.90, 0.0), Vector3.ZERO, 6, 3)
	PlaceholderPalette.box(flag, &"team_blue", Vector3(0.46, 0.34, 0.04), Vector3(0.24, 1.56, 0.0))
	PlaceholderPalette.box(flag, &"gold", Vector3(0.48, 0.055, 0.05), Vector3(0.24, 1.74, 0.0))
	PlaceholderPalette.prism(flag, &"team_blue_light", Vector3(0.46, 0.16, 0.04), Vector3(0.24, 1.31, 0.0), Vector3(0.0, 0.0, 180.0))
	return root
