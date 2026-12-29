class_name CharacterModelFactory
extends RefCounted
## Builds primitive-only low-poly character placeholder models.
##
## Each builder returns a fresh Node3D facing +Z with feet resting on y = 0.
## Models contain only Node3D / MeshInstance3D nodes: no scripts, no physics,
## no gameplay state. Humans and heroes share the same ~2.2-2.5 m authored body
## (scaled 0.80x at the factory, matching human unit height); cavalry, catapult
## and the commander's banner are larger by design.
##
## Model builders live in grouped modules; shared rig/body and weapon helpers
## live in [CharacterModelBase] and [CharacterModelEquipment].

const CharacterBase = preload("res://scripts/presentation/content/character_model_base.gd")
const CharacterGear = preload("res://scripts/presentation/content/character_model_equipment.gd")
const CharacterHeroes = preload("res://scripts/presentation/content/character_hero_models.gd")
const CharacterCoreUnits = preload("res://scripts/presentation/content/character_core_unit_models.gd")
const CharacterMounted = preload("res://scripts/presentation/content/character_mounted_models.gd")
const CharacterSiege = preload("res://scripts/presentation/content/character_siege_models.gd")
const CharacterExpansionUnits = preload("res://scripts/presentation/content/character_expansion_unit_models.gd")


## Returns a new model for a known character key, or null for an unknown key.
static func build(key: StringName) -> Node3D:
	match key:
		&"hero.knight":
			return CharacterHeroes.build_knight()
		&"hero.ranger":
			return CharacterHeroes.build_ranger()
		&"hero.rogue":
			return CharacterHeroes.build_rogue()
		&"hero.commander":
			return CharacterHeroes.build_commander()
		&"unit.militia":
			return CharacterCoreUnits.build_militia()
		&"unit.swordsman":
			return CharacterCoreUnits.build_swordsman()
		&"unit.spearman":
			return CharacterCoreUnits.build_spearman()
		&"unit.archer":
			return CharacterCoreUnits.build_archer()
		&"unit.crossbowman":
			return CharacterCoreUnits.build_crossbowman()
		&"unit.cavalry":
			return CharacterMounted.build_cavalry()
		&"unit.catapult":
			return CharacterSiege.build_catapult()
		&"unit.healer":
			return CharacterCoreUnits.build_healer()
		&"unit.worker":
			return CharacterCoreUnits.build_worker()
		&"unit.man_at_arms":
			return CharacterExpansionUnits.build_man_at_arms()
		&"unit.halberdier":
			return CharacterExpansionUnits.build_halberdier()
		&"unit.berserker":
			return CharacterExpansionUnits.build_berserker()
		&"unit.skirmisher":
			return CharacterExpansionUnits.build_skirmisher()
		&"unit.longbowman":
			return CharacterExpansionUnits.build_longbowman()
		&"unit.scout":
			return CharacterMounted.build_scout()
		&"unit.lancer":
			return CharacterMounted.build_lancer()
		&"unit.war_hound":
			return CharacterMounted.build_war_hound()
		&"unit.ballista":
			return CharacterSiege.build_ballista()
		&"unit.banner_bearer":
			return CharacterExpansionUnits.build_banner_bearer()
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


# --- Shared humanoid helper facade ------------------------------------------
# Other character factories call these entry points; implementations live in
# CharacterModelBase / CharacterModelEquipment.

static func _new_root(node_name: String) -> Node3D:
	return CharacterBase.new_root(node_name)


static func _rider_pivot(root: Node3D, leg_x: float, pivot_y: float) -> Node3D:
	return CharacterBase.rider_pivot(root, leg_x, pivot_y)


static func _quad_pivot_name(leg_x: float, end_z: float) -> String:
	return CharacterBase.quad_pivot_name(leg_x, end_z)


static func _quad_pivot(root: Node3D, leg_x: float, end_z: float, pivot_y: float) -> Node3D:
	return CharacterBase.quad_pivot(root, leg_x, end_z, pivot_y)


static func _quad_pivot_node(root: Node3D, leg_x: float, end_z: float) -> Node3D:
	return CharacterBase.quad_pivot_node(root, leg_x, end_z)


static func _box_on_pivot(pivot: Node3D, mat_id: StringName, size: Vector3, rest_pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, node_name: String = "Box") -> MeshInstance3D:
	return CharacterBase.box_on_pivot(pivot, mat_id, size, rest_pos, rot_deg, node_name)


static func _add_legs(root: Node3D, leg_mat: StringName, boot_mat: StringName, hip_y: float = 0.84, spread: float = 0.15, leg_width: float = 0.17) -> void:
	CharacterBase.add_legs(root, leg_mat, boot_mat, hip_y, spread, leg_width)


static func _add_arm(root: Node3D, node_name: String, side: float, rot_deg: Vector3, sleeve_mat: StringName, hand_mat: StringName, length: float = 0.58, thickness: float = 0.16, shoulder_x: float = 0.39, shoulder_y: float = 1.40) -> Node3D:
	return CharacterBase.add_arm(root, node_name, side, rot_deg, sleeve_mat, hand_mat, length, thickness, shoulder_x, shoulder_y)


static func _add_head(root: Node3D, center_y: float = 1.66) -> void:
	CharacterBase.add_head(root, center_y)


static func _add_sword(root: Node3D, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, blade_length: float = 0.92, with_pommel: bool = true) -> Node3D:
	return CharacterGear.add_sword(root, pos, rot_deg, blade_length, with_pommel)


static func _add_dagger(parent: Node3D, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> Node3D:
	return CharacterGear.add_dagger(parent, pos, rot_deg)


static func _add_bow(root: Node3D, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, scale_factor: float = 1.0) -> Node3D:
	return CharacterGear.add_bow(root, pos, rot_deg, scale_factor)


static func _add_quiver(parent: Node3D, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> Node3D:
	return CharacterGear.add_quiver(parent, pos, rot_deg)
