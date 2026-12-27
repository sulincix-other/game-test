class_name PlaceholderModelFactory
extends RefCounted
## Facade for the project-owned, primitive-only low-poly placeholder model library.
##
## Usage:
##   var model: Node3D = PlaceholderModelFactory.build_character_model(&"hero.knight")
##   var hall: Node3D = PlaceholderModelFactory.build_structure_model(&"building.barracks")
##
## Every returned model is a fresh Node3D whose subtree contains only Node3D
## pivots and MeshInstance3D primitives. No gameplay logic, physics bodies,
## collision shapes, or attached scripts are included. Callers own the returned
## node and are responsible for adding it to the scene tree and freeing it.
## Unknown keys push a warning and return null.

const CHARACTER_KEYS: Array[StringName] = [
	&"hero.knight",
	&"hero.ranger",
	&"hero.rogue",
	&"hero.commander",
	&"unit.militia",
	&"unit.swordsman",
	&"unit.spearman",
	&"unit.archer",
	&"unit.crossbowman",
	&"unit.cavalry",
	&"unit.catapult",
	&"unit.healer",
	&"unit.worker",
	&"unit.man_at_arms",
	&"unit.halberdier",
	&"unit.berserker",
	&"unit.skirmisher",
	&"unit.longbowman",
	&"unit.scout",
	&"unit.lancer",
	&"unit.war_hound",
	&"unit.ballista",
	&"unit.banner_bearer",
	# Roster expansion (Feudal / Castle / Imperial).
	&"unit.rogue",
	&"unit.mercenary",
	&"unit.slinger",
	&"unit.horse_archer",
	&"unit.pikeman",
	&"unit.marksman",
	&"unit.knight",
	&"unit.royal_guard",
	&"unit.battle_mage",
	&"unit.alchemist",
	&"unit.trebuchet",
	&"unit.battering_ram",
	&"unit.fire_thrower",
	&"unit.paladin",
	&"unit.champion",
	# Naval units.
	&"unit.fishing_boat",
	&"unit.war_galley",
	&"unit.ram_ship",
	&"unit.fire_ship",
	&"unit.flagship",
	# Ship expansion (shared naval units).
	&"unit.scout_skiff",
	&"unit.merchant_cog",
	&"unit.ballista_galley",
	&"unit.turtle_ship",
	&"unit.bombard_galleon",
	# Roster wave 2 (Feudal / Castle / Imperial).
	&"unit.hunter",
	&"unit.axeman",
	&"unit.outrider",
	&"unit.foot_knight",
	&"unit.templar",
	&"unit.cataphract",
	&"unit.monk",
	&"unit.war_priest",
	&"unit.scorpion",
	&"unit.bombard",
	&"unit.assassin",
	&"unit.archmage",
	&"unit.dragoon",
	&"unit.legionnaire",
	&"unit.warlord",
	# Nation-unique units.
	&"unit.dawnblade",
	&"unit.luminarch",
	&"unit.ironbreaker",
	&"unit.runebreaker",
	&"unit.thornstalker",
	&"unit.stagrider",
	&"unit.dune_lancer",
	&"unit.sandcaller",
	# Shared (non-nation) units added after the nation roster.
	&"unit.priest",
]

const STRUCTURE_KEYS: Array[StringName] = [
	&"building.town_center",
	&"building.campfire",
	&"building.house",
	&"building.barracks",
	&"building.archery_range",
	&"building.stable",
	&"building.workshop",
	&"building.watchtower",
	&"building.resource_camp",
	&"building.blacksmith",
	&"building.healing_shrine",
	&"building.wooden_wall",
	&"building.stone_wall",
	&"building.reinforced_wall",
	&"building.guard_tower",
	&"building.ballista_tower",
	# Roster expansion buildings.
	&"building.market",
	&"building.tavern",
	&"building.siege_foundry",
	&"building.command_post",
	&"building.university",
	&"building.grand_bastion",
	&"building.dock",
	&"resource.wood",
	&"resource.stone",
	&"resource.gold",
	# Food resource nodes.
	&"resource.berry",
	&"resource.sheep",
	&"resource.deer",
	&"resource.boar",
	&"resource.fish",
	# Choppable tree species and felled stump.
	&"resource.tree_pine",
	&"resource.tree_oak",
	&"resource.tree_birch",
	&"resource.tree_maple",
	&"resource.stump",
	# Roster wave 2 buildings.
	&"building.farm",
	&"building.field",
	&"building.mill",
	&"building.hunting_lodge",
	&"building.grand_armory",
	&"building.monastery",
	&"building.bazaar",
	&"building.great_wall",
	&"building.shipyard",
	# Nation-unique buildings.
	&"building.dawnspire_sanctum",
	&"building.forgehold",
	&"building.wardengrove_lodge",
	&"building.caravanserai",
]

## Resource nodes are built by StructureModelFactory but shown in their own section.
const RESOURCE_KEYS: Array[StringName] = [
	&"resource.wood",
	&"resource.stone",
	&"resource.gold",
	&"resource.berry",
	&"resource.sheep",
	&"resource.deer",
	&"resource.boar",
	&"resource.fish",
	&"resource.tree_pine",
	&"resource.tree_oak",
	&"resource.tree_birch",
	&"resource.tree_maple",
	&"resource.stump",
]

const DISPLAY_NAMES: Dictionary = {
	&"hero.knight": "Knight",
	&"hero.ranger": "Ranger",
	&"hero.rogue": "Rogue",
	&"hero.commander": "Commander",
	&"unit.militia": "Militia",
	&"unit.swordsman": "Swordsman",
	&"unit.spearman": "Spearman",
	&"unit.archer": "Archer",
	&"unit.crossbowman": "Crossbowman",
	&"unit.cavalry": "Cavalry",
	&"unit.catapult": "Catapult",
	&"unit.healer": "Healer",
	&"unit.worker": "Worker",
	&"unit.man_at_arms": "Man-at-Arms",
	&"unit.halberdier": "Halberdier",
	&"unit.berserker": "Berserker",
	&"unit.skirmisher": "Skirmisher",
	&"unit.longbowman": "Longbowman",
	&"unit.scout": "Scout",
	&"unit.lancer": "Lancer",
	&"unit.war_hound": "War Hound",
	&"unit.ballista": "Ballista",
	&"unit.banner_bearer": "Banner Bearer",
	&"unit.rogue": "Rogue",
	&"unit.mercenary": "Mercenary",
	&"unit.slinger": "Slinger",
	&"unit.horse_archer": "Horse Archer",
	&"unit.pikeman": "Pikeman",
	&"unit.marksman": "Marksman",
	&"unit.knight": "Knight",
	&"unit.royal_guard": "Royal Guard",
	&"unit.battle_mage": "Battle Mage",
	&"unit.alchemist": "Alchemist",
	&"unit.trebuchet": "Trebuchet",
	&"unit.battering_ram": "Battering Ram",
	&"unit.fire_thrower": "Fire Thrower",
	&"unit.paladin": "Paladin",
	&"unit.champion": "Champion",
	&"unit.fishing_boat": "Fishing Boat",
	&"unit.war_galley": "War Galley",
	&"unit.ram_ship": "Ram Ship",
	&"unit.fire_ship": "Fire Ship",
	&"unit.flagship": "Flagship",
	&"unit.scout_skiff": "Scout Skiff",
	&"unit.merchant_cog": "Merchant Cog",
	&"unit.ballista_galley": "Ballista Galley",
	&"unit.turtle_ship": "Turtle Ship",
	&"unit.bombard_galleon": "Bombard Galleon",
	&"building.town_center": "Town Center",
	&"building.campfire": "Campfire",
	&"building.house": "House",
	&"building.barracks": "Barracks",
	&"building.archery_range": "Archery Range",
	&"building.stable": "Stable",
	&"building.workshop": "Workshop",
	&"building.watchtower": "Watchtower",
	&"building.resource_camp": "Resource Camp",
	&"building.blacksmith": "Blacksmith",
	&"building.healing_shrine": "Healing Shrine",
	&"building.wooden_wall": "Wooden Wall",
	&"building.stone_wall": "Stone Wall",
	&"building.reinforced_wall": "Reinforced Wall",
	&"building.guard_tower": "Guard Tower",
	&"building.ballista_tower": "Ballista Tower",
	&"building.market": "Market",
	&"building.tavern": "Tavern",
	&"building.siege_foundry": "Siege Foundry",
	&"building.command_post": "Command Post",
	&"building.university": "University",
	&"building.grand_bastion": "Grand Bastion",
	&"building.dock": "Dock",
	&"resource.wood": "Wood",
	&"resource.stone": "Stone",
	&"resource.gold": "Gold",
	&"resource.berry": "Berry Bush",
	&"resource.sheep": "Sheep",
	&"resource.deer": "Deer",
	&"resource.boar": "Wild Boar",
	&"resource.fish": "Fish Shoal",
	&"resource.tree_pine": "Pine Tree",
	&"resource.tree_oak": "Oak Tree",
	&"resource.tree_birch": "Birch Tree",
	&"resource.tree_maple": "Maple Tree",
	&"resource.stump": "Stump",
	&"unit.hunter": "Hunter",
	&"unit.axeman": "Axeman",
	&"unit.outrider": "Outrider",
	&"unit.foot_knight": "Foot Knight",
	&"unit.templar": "Templar",
	&"unit.cataphract": "Cataphract",
	&"unit.monk": "Monk",
	&"unit.war_priest": "War Priest",
	&"unit.scorpion": "Scorpion",
	&"unit.bombard": "Bombard",
	&"unit.assassin": "Assassin",
	&"unit.archmage": "Archmage",
	&"unit.dragoon": "Dragoon",
	&"unit.legionnaire": "Legionnaire",
	&"unit.warlord": "Warlord",
	&"building.farm": "Farm",
	&"building.field": "Field",
	&"building.mill": "Mill",
	&"building.hunting_lodge": "Hunting Lodge",
	&"building.grand_armory": "Grand Armory",
	&"building.monastery": "Monastery",
	&"building.bazaar": "Bazaar",
	&"building.great_wall": "Great Wall",
	&"building.shipyard": "Shipyard",
	&"unit.dawnblade": "Dawnblade",
	&"unit.luminarch": "Luminarch",
	&"unit.ironbreaker": "Ironbreaker",
	&"unit.runebreaker": "Runebreaker",
	&"unit.thornstalker": "Thornstalker",
	&"unit.stagrider": "Stagrider",
	&"unit.dune_lancer": "Dune Lancer",
	&"unit.sandcaller": "Sandcaller",
	&"unit.priest": "Priest",
	&"building.dawnspire_sanctum": "Dawnspire Sanctum",
	&"building.forgehold": "Forgehold",
	&"building.wardengrove_lodge": "Wardengrove Lodge",
	&"building.caravanserai": "Caravanserai",
}


## Builds a hero or unit model. Returns null (with a warning) for unknown keys.
static func build_character_model(key: StringName) -> Node3D:
	if not CHARACTER_KEYS.has(key):
		push_warning("PlaceholderModelFactory: unknown character model key '%s'." % String(key))
		return null
	var model: Node3D = CharacterModelFactory.build(key)
	if model != null:
		HandAttachmentRig.apply(model, key)
	return model


## Builds a building or resource node model. Returns null (with a warning) for unknown keys.
static func build_structure_model(key: StringName) -> Node3D:
	if not STRUCTURE_KEYS.has(key):
		push_warning("PlaceholderModelFactory: unknown structure model key '%s'." % String(key))
		return null
	if key == &"building.field":
		return FieldStructureFactory.build()
	return StructureModelFactory.build(key)


static func is_known_key(key: StringName) -> bool:
	return CHARACTER_KEYS.has(key) or STRUCTURE_KEYS.has(key)


static func get_all_keys() -> Array[StringName]:
	var keys: Array[StringName] = []
	keys.append_array(CHARACTER_KEYS)
	keys.append_array(STRUCTURE_KEYS)
	return keys


static func get_display_name(key: StringName) -> String:
	return String(DISPLAY_NAMES.get(key, String(key)))


## Convenience wrapper for callers that only hold a key string.
static func build_model(key: StringName) -> Node3D:
	if CHARACTER_KEYS.has(key):
		return build_character_model(key)
	if STRUCTURE_KEYS.has(key):
		return build_structure_model(key)
	push_warning("PlaceholderModelFactory: unknown model key '%s'." % String(key))
	return null


## Number of MeshInstance3D nodes in a generated model subtree.
static func count_meshes(model: Node) -> int:
	if model == null:
		return 0
	return PlaceholderPalette.count_meshes(model)
