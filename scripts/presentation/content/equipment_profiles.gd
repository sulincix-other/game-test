class_name EquipmentProfiles
extends RefCounted
## Pure static registry describing what hand-held equipment each humanoid
## factory character model carries and how it should be held.
##
## Every humanoid key in [PlaceholderModelFactory.CHARACTER_KEYS] has an explicit
## profile. Non-humanoid keys (siege engines, war hound, ships) have no profile
## and [method get_profile] returns an empty dictionary for them.
##
## Profile fields:
## - [code]model_key[/code]: StringName, the factory key.
## - [code]weapon_kind[/code]: StringName, drives animator ATTACK pose selection.
## - [code]primary_hand[/code]: &"right", &"left" or &"both". &"both" with two
##   weapon nodes means one weapon per hand (dual wield); with a single node it
##   means a two-handed weapon anchored in the right hand and steadied by the
##   left arm pose.
## - [code]weapon_nodes[/code]: Array[StringName] of equipment group names on
##   the factory model root (or already parented inside an arm pivot).
## - [code]offhand_kind[/code]: &"none", &"shield", &"book" or &"banner".
## - [code]offhand_nodes[/code]: Array[StringName] of offhand group names; the
##   rig always anchors these to the LEFT hand.
## - [code]tool_bearer[/code]: bool, true for models whose primary item may be
##   swapped for job tools through [HandAttachmentRig.set_tool_kind].

const WEAPON_KINDS: Array[StringName] = [
	&"sword", &"greatsword", &"axe", &"dual_axe", &"mace", &"hammer", &"spear",
	&"polearm", &"lance", &"bow", &"crossbow", &"staff", &"dagger", &"sling",
	&"pitchfork", &"unarmed",
]
const TOOL_KINDS: Array[StringName] = [
	&"axe", &"pickaxe", &"hammer", &"knife", &"sickle", &"hoe", &"rod", &"net",
	&"scroll", &"ledger",
]
const OFFHAND_KINDS: Array[StringName] = [&"none", &"shield", &"book", &"banner"]
const PRIMARY_HANDS: Array[StringName] = [&"right", &"left", &"both"]

const _PROFILES: Dictionary = {
	# --- Heroes (gallery models) ---
	&"hero.knight": {"weapon_kind": &"sword", "primary_hand": &"right", "weapon_nodes": [&"Sword"], "offhand_kind": &"shield", "offhand_nodes": [&"Shield"]},
	&"hero.ranger": {"weapon_kind": &"bow", "primary_hand": &"left", "weapon_nodes": [&"Bow"], "offhand_kind": &"none", "offhand_nodes": []},
	&"hero.rogue": {"weapon_kind": &"dagger", "primary_hand": &"both", "weapon_nodes": [&"Dagger"], "offhand_kind": &"none", "offhand_nodes": []},
	&"hero.commander": {"weapon_kind": &"sword", "primary_hand": &"right", "weapon_nodes": [&"Sword"], "offhand_kind": &"banner", "offhand_nodes": [&"Banner"]},
	# --- Core roster ---
	&"unit.militia": {"weapon_kind": &"pitchfork", "primary_hand": &"right", "weapon_nodes": [&"Pitchfork"], "offhand_kind": &"shield", "offhand_nodes": [&"MilitiaBuckler"]},
	&"unit.swordsman": {"weapon_kind": &"sword", "primary_hand": &"right", "weapon_nodes": [&"Sword"], "offhand_kind": &"shield", "offhand_nodes": [&"RoundShield"]},
	&"unit.spearman": {"weapon_kind": &"spear", "primary_hand": &"right", "weapon_nodes": [&"LongSpear"], "offhand_kind": &"shield", "offhand_nodes": [&"KiteShield"]},
	&"unit.archer": {"weapon_kind": &"bow", "primary_hand": &"left", "weapon_nodes": [&"Bow"], "offhand_kind": &"none", "offhand_nodes": []},
	&"unit.crossbowman": {"weapon_kind": &"crossbow", "primary_hand": &"both", "weapon_nodes": [&"Crossbow"], "offhand_kind": &"none", "offhand_nodes": []},
	&"unit.cavalry": {"weapon_kind": &"lance", "primary_hand": &"right", "weapon_nodes": [&"Lance"], "offhand_kind": &"none", "offhand_nodes": []},
	&"unit.healer": {"weapon_kind": &"staff", "primary_hand": &"right", "weapon_nodes": [&"HealingStaff"], "offhand_kind": &"none", "offhand_nodes": []},
	&"unit.worker": {"weapon_kind": &"axe", "primary_hand": &"right", "weapon_nodes": [&"FellingAxe"], "offhand_kind": &"none", "offhand_nodes": [], "tool_bearer": true},
	&"unit.man_at_arms": {"weapon_kind": &"sword", "primary_hand": &"right", "weapon_nodes": [&"Sword"], "offhand_kind": &"shield", "offhand_nodes": [&"TowerShield"]},
	&"unit.halberdier": {"weapon_kind": &"polearm", "primary_hand": &"right", "weapon_nodes": [&"Halberd"], "offhand_kind": &"none", "offhand_nodes": []},
	&"unit.berserker": {"weapon_kind": &"dual_axe", "primary_hand": &"both", "weapon_nodes": [&"WarAxeLeft", &"WarAxeRight"], "offhand_kind": &"none", "offhand_nodes": []},
	&"unit.skirmisher": {"weapon_kind": &"spear", "primary_hand": &"right", "weapon_nodes": [&"Javelin"], "offhand_kind": &"shield", "offhand_nodes": [&"Buckler"]},
	&"unit.longbowman": {"weapon_kind": &"bow", "primary_hand": &"left", "weapon_nodes": [&"Bow"], "offhand_kind": &"none", "offhand_nodes": []},
	&"unit.scout": {"weapon_kind": &"spear", "primary_hand": &"right", "weapon_nodes": [&"ScoutSpear"], "offhand_kind": &"none", "offhand_nodes": []},
	&"unit.lancer": {"weapon_kind": &"lance", "primary_hand": &"right", "weapon_nodes": [&"Lance"], "offhand_kind": &"none", "offhand_nodes": []},
	&"unit.banner_bearer": {"weapon_kind": &"unarmed", "primary_hand": &"right", "weapon_nodes": [], "offhand_kind": &"banner", "offhand_nodes": [&"Banner"]},
	# --- Roster expansion ---
	&"unit.rogue": {"weapon_kind": &"dagger", "primary_hand": &"both", "weapon_nodes": [&"CurvedDaggerLeft", &"CurvedDaggerRight"], "offhand_kind": &"none", "offhand_nodes": []},
	&"unit.mercenary": {"weapon_kind": &"sword", "primary_hand": &"right", "weapon_nodes": [&"Falchion"], "offhand_kind": &"shield", "offhand_nodes": [&"Buckler"]},
	&"unit.slinger": {"weapon_kind": &"sling", "primary_hand": &"right", "weapon_nodes": [&"Sling"], "offhand_kind": &"shield", "offhand_nodes": [&"SmallBuckler"]},
	&"unit.horse_archer": {"weapon_kind": &"bow", "primary_hand": &"left", "weapon_nodes": [&"Bow"], "offhand_kind": &"none", "offhand_nodes": []},
	&"unit.pikeman": {"weapon_kind": &"polearm", "primary_hand": &"both", "weapon_nodes": [&"Pike"], "offhand_kind": &"none", "offhand_nodes": []},
	&"unit.marksman": {"weapon_kind": &"bow", "primary_hand": &"left", "weapon_nodes": [&"Bow"], "offhand_kind": &"none", "offhand_nodes": []},
	&"unit.knight": {"weapon_kind": &"lance", "primary_hand": &"right", "weapon_nodes": [&"Lance"], "offhand_kind": &"shield", "offhand_nodes": [&"Shield"]},
	&"unit.royal_guard": {"weapon_kind": &"sword", "primary_hand": &"right", "weapon_nodes": [&"Sword"], "offhand_kind": &"shield", "offhand_nodes": [&"TowerShield"]},
	&"unit.battle_mage": {"weapon_kind": &"staff", "primary_hand": &"right", "weapon_nodes": [&"MageStaff"], "offhand_kind": &"book", "offhand_nodes": [&"SpellBook"]},
	&"unit.alchemist": {"weapon_kind": &"staff", "primary_hand": &"right", "weapon_nodes": [&"LadleStaff"], "offhand_kind": &"none", "offhand_nodes": []},
	&"unit.fire_thrower": {"weapon_kind": &"crossbow", "primary_hand": &"both", "weapon_nodes": [&"Nozzle"], "offhand_kind": &"none", "offhand_nodes": []},
	&"unit.paladin": {"weapon_kind": &"sword", "primary_hand": &"right", "weapon_nodes": [&"BlessedBlade"], "offhand_kind": &"shield", "offhand_nodes": [&"Shield"]},
	&"unit.champion": {"weapon_kind": &"greatsword", "primary_hand": &"both", "weapon_nodes": [&"Greatsword"], "offhand_kind": &"none", "offhand_nodes": []},
	# --- Wave 2 ---
	&"unit.hunter": {"weapon_kind": &"bow", "primary_hand": &"left", "weapon_nodes": [&"Bow"], "offhand_kind": &"none", "offhand_nodes": []},
	&"unit.axeman": {"weapon_kind": &"axe", "primary_hand": &"right", "weapon_nodes": [&"BeardedAxe"], "offhand_kind": &"none", "offhand_nodes": []},
	&"unit.outrider": {"weapon_kind": &"spear", "primary_hand": &"right", "weapon_nodes": [&"Javelin"], "offhand_kind": &"shield", "offhand_nodes": [&"RoundShield"]},
	&"unit.foot_knight": {"weapon_kind": &"sword", "primary_hand": &"right", "weapon_nodes": [&"Sword"], "offhand_kind": &"shield", "offhand_nodes": [&"KiteShield"]},
	&"unit.templar": {"weapon_kind": &"sword", "primary_hand": &"right", "weapon_nodes": [&"Sword"], "offhand_kind": &"shield", "offhand_nodes": [&"TemplarShield"]},
	&"unit.cataphract": {"weapon_kind": &"lance", "primary_hand": &"right", "weapon_nodes": [&"Kontos"], "offhand_kind": &"shield", "offhand_nodes": [&"Buckler"]},
	&"unit.monk": {"weapon_kind": &"staff", "primary_hand": &"right", "weapon_nodes": [&"Staff"], "offhand_kind": &"none", "offhand_nodes": []},
	&"unit.war_priest": {"weapon_kind": &"mace", "primary_hand": &"right", "weapon_nodes": [&"Mace"], "offhand_kind": &"book", "offhand_nodes": [&"PrayerBook"]},
	&"unit.assassin": {"weapon_kind": &"dagger", "primary_hand": &"both", "weapon_nodes": [&"CurvedDaggerLeft", &"CurvedDaggerRight"], "offhand_kind": &"none", "offhand_nodes": []},
	&"unit.archmage": {"weapon_kind": &"staff", "primary_hand": &"right", "weapon_nodes": [&"OrnateStaff"], "offhand_kind": &"none", "offhand_nodes": []},
	&"unit.dragoon": {"weapon_kind": &"crossbow", "primary_hand": &"both", "weapon_nodes": [&"Carbine"], "offhand_kind": &"none", "offhand_nodes": []},
	&"unit.legionnaire": {"weapon_kind": &"sword", "primary_hand": &"right", "weapon_nodes": [&"Sword"], "offhand_kind": &"shield", "offhand_nodes": [&"Scutum"]},
	&"unit.warlord": {"weapon_kind": &"polearm", "primary_hand": &"right", "weapon_nodes": [&"Glaive"], "offhand_kind": &"none", "offhand_nodes": []},
	# --- Nation-unique units ---
	&"unit.dawnblade": {"weapon_kind": &"sword", "primary_hand": &"right", "weapon_nodes": [&"DawnSword"], "offhand_kind": &"shield", "offhand_nodes": [&"DawnShield"]},
	&"unit.luminarch": {"weapon_kind": &"staff", "primary_hand": &"right", "weapon_nodes": [&"LuminarchStaff"], "offhand_kind": &"none", "offhand_nodes": []},
	&"unit.ironbreaker": {"weapon_kind": &"mace", "primary_hand": &"right", "weapon_nodes": [&"ForgeMace"], "offhand_kind": &"shield", "offhand_nodes": [&"TowerShield"]},
	&"unit.runebreaker": {"weapon_kind": &"hammer", "primary_hand": &"both", "weapon_nodes": [&"GreatHammer"], "offhand_kind": &"none", "offhand_nodes": []},
	&"unit.thornstalker": {"weapon_kind": &"bow", "primary_hand": &"left", "weapon_nodes": [&"ThornBow"], "offhand_kind": &"none", "offhand_nodes": []},
	&"unit.stagrider": {"weapon_kind": &"spear", "primary_hand": &"right", "weapon_nodes": [&"StagSpear"], "offhand_kind": &"none", "offhand_nodes": []},
	&"unit.dune_lancer": {"weapon_kind": &"lance", "primary_hand": &"right", "weapon_nodes": [&"DuneLance"], "offhand_kind": &"shield", "offhand_nodes": [&"DuneBuckler"]},
	&"unit.sandcaller": {"weapon_kind": &"staff", "primary_hand": &"right", "weapon_nodes": [&"SunStaff"], "offhand_kind": &"none", "offhand_nodes": []},
	# --- Shared ---
	&"unit.priest": {"weapon_kind": &"staff", "primary_hand": &"right", "weapon_nodes": [&"PriestStaff"], "offhand_kind": &"book", "offhand_nodes": [&"PrayerBook"]},
}


## True when [param key] has an explicit humanoid equipment profile.
static func has_profile(key: StringName) -> bool:
	return _PROFILES.has(key)


## Returns a copy of the profile for [param key], or an empty dictionary for
## unknown or non-humanoid keys.
static func get_profile(key: StringName) -> Dictionary:
	if not _PROFILES.has(key):
		return {}
	var raw: Dictionary = _PROFILES[key] as Dictionary
	var weapon_nodes: Array[StringName] = []
	for node_name: Variant in raw.get("weapon_nodes", []) as Array:
		weapon_nodes.append(StringName(node_name))
	var offhand_nodes: Array[StringName] = []
	for node_name: Variant in raw.get("offhand_nodes", []) as Array:
		offhand_nodes.append(StringName(node_name))
	return {
		"model_key": key,
		"weapon_kind": raw.get("weapon_kind", &"unarmed") as StringName,
		"primary_hand": raw.get("primary_hand", &"right") as StringName,
		"weapon_nodes": weapon_nodes,
		"offhand_kind": raw.get("offhand_kind", &"none") as StringName,
		"offhand_nodes": offhand_nodes,
		"tool_bearer": bool(raw.get("tool_bearer", false)),
	}


## All humanoid keys with a profile, sorted for deterministic diagnostics.
static func get_all_profile_keys() -> Array[StringName]:
	var keys: Array[StringName] = []
	for key: Variant in _PROFILES.keys():
		keys.append(StringName(key))
	keys.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return keys


static func is_tool_kind(kind: StringName) -> bool:
	return TOOL_KINDS.has(kind)


static func is_weapon_kind(kind: StringName) -> bool:
	return WEAPON_KINDS.has(kind) or kind == &"generic"


## Human-readable diagnostics for logs, tests and gallery debug overlays.
static func describe(key: StringName) -> String:
	if not has_profile(key):
		return "%s: no equipment profile (non-humanoid or unknown)" % String(key)
	var profile: Dictionary = get_profile(key)
	var weapon_text: String = _join_names(profile["weapon_nodes"] as Array[StringName])
	var offhand_text: String = _join_names(profile["offhand_nodes"] as Array[StringName])
	return "%s: weapon=%s hand=%s nodes=[%s] offhand=%s nodes=[%s] tool_bearer=%s" % [
		String(key),
		String(profile["weapon_kind"]),
		String(profile["primary_hand"]),
		weapon_text,
		String(profile["offhand_kind"]),
		offhand_text,
		"yes" if bool(profile["tool_bearer"]) else "no",
	]


static func _join_names(names: Array[StringName]) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for node_name: StringName in names:
		parts.append(String(node_name))
	return ", ".join(parts)
