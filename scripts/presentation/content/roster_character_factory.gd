class_name RosterCharacterFactory
extends RefCounted
## Builds the 15 roster-expansion unit models (Feudal, Castle, Imperial).
## Primitive-only Node3D / MeshInstance3D trees with cached PlaceholderPalette
## materials, feet resting on y = 0 and the readable front facing +Z.
##
## Variant builders live in grouped modules; shared rig/body and weapon helpers
## live in [CharacterModelBase] and [CharacterModelEquipment].

const CharacterGear = preload("res://scripts/presentation/content/character_model_equipment.gd")
const RosterInfantry = preload("res://scripts/presentation/content/roster_character_infantry_models.gd")
const RosterCavalry = preload("res://scripts/presentation/content/roster_character_cavalry_models.gd")
const RosterSiege = preload("res://scripts/presentation/content/roster_character_siege_models.gd")


static func build(key: StringName) -> Node3D:
	match key:
		&"unit.rogue":
			return RosterInfantry.build_rogue()
		&"unit.mercenary":
			return RosterInfantry.build_mercenary()
		&"unit.slinger":
			return RosterInfantry.build_slinger()
		&"unit.horse_archer":
			return RosterCavalry.build_horse_archer()
		&"unit.pikeman":
			return RosterInfantry.build_pikeman()
		&"unit.marksman":
			return RosterInfantry.build_marksman()
		&"unit.knight":
			return RosterCavalry.build_knight()
		&"unit.royal_guard":
			return RosterInfantry.build_royal_guard()
		&"unit.battle_mage":
			return RosterInfantry.build_battle_mage()
		&"unit.alchemist":
			return RosterInfantry.build_alchemist()
		&"unit.trebuchet":
			return RosterSiege.build_trebuchet()
		&"unit.battering_ram":
			return RosterSiege.build_battering_ram()
		&"unit.fire_thrower":
			return RosterInfantry.build_fire_thrower()
		&"unit.paladin":
			return RosterCavalry.build_paladin()
		&"unit.champion":
			return RosterInfantry.build_champion()
		_:
			push_warning("RosterCharacterFactory: unknown roster key '%s'." % String(key))
			return null


## Curved dagger: grip at origin, hooked blade drooping along -Y and curving outward.
static func _add_curved_dagger(parent: Node3D, node_name: String, pos: Vector3, rot_deg: Vector3, curve_sign: float) -> Node3D:
	return CharacterGear.add_curved_dagger(parent, node_name, pos, rot_deg, curve_sign)
