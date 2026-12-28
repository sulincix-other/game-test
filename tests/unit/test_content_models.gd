extends "res://tests/framework/test_case.gd"
## Verifies the primitive-only placeholder model library and the content gallery.

const EXPECTED_CHARACTER_KEYS: Array[StringName] = [
	&"hero.knight", &"hero.ranger", &"hero.rogue", &"hero.commander",
	&"unit.militia", &"unit.swordsman", &"unit.spearman", &"unit.archer",
	&"unit.crossbowman", &"unit.cavalry", &"unit.catapult", &"unit.healer",
	&"unit.worker", &"unit.man_at_arms", &"unit.halberdier", &"unit.berserker",
	&"unit.skirmisher", &"unit.longbowman", &"unit.scout", &"unit.lancer",
	&"unit.war_hound", &"unit.ballista", &"unit.banner_bearer",
	&"unit.rogue", &"unit.mercenary", &"unit.slinger", &"unit.horse_archer",
	&"unit.pikeman", &"unit.marksman", &"unit.knight", &"unit.royal_guard",
	&"unit.battle_mage", &"unit.alchemist", &"unit.trebuchet",
	&"unit.battering_ram", &"unit.fire_thrower", &"unit.paladin", &"unit.champion",
	&"unit.fishing_boat", &"unit.war_galley", &"unit.ram_ship",
	&"unit.fire_ship", &"unit.flagship",
	&"unit.scout_skiff", &"unit.merchant_cog", &"unit.ballista_galley",
	&"unit.turtle_ship", &"unit.bombard_galleon", &"unit.transport_ship",
	&"unit.hunter", &"unit.axeman", &"unit.outrider", &"unit.foot_knight",
	&"unit.templar", &"unit.cataphract", &"unit.monk", &"unit.war_priest",
	&"unit.scorpion", &"unit.bombard", &"unit.assassin", &"unit.archmage",
	&"unit.dragoon", &"unit.legionnaire", &"unit.warlord",
	&"unit.dawnblade", &"unit.luminarch", &"unit.ironbreaker", &"unit.runebreaker",
	&"unit.thornstalker", &"unit.stagrider", &"unit.dune_lancer", &"unit.sandcaller",
	&"unit.priest",
]
const EXPECTED_WAVE2_UNIT_KEYS: Array[StringName] = [
	&"unit.hunter", &"unit.axeman", &"unit.outrider", &"unit.foot_knight",
	&"unit.templar", &"unit.cataphract", &"unit.monk", &"unit.war_priest",
	&"unit.scorpion", &"unit.bombard", &"unit.assassin", &"unit.archmage",
	&"unit.dragoon", &"unit.legionnaire", &"unit.warlord",
]
const EXPECTED_NATION_UNIT_KEYS: Array[StringName] = [
	&"unit.dawnblade", &"unit.luminarch", &"unit.ironbreaker", &"unit.runebreaker",
	&"unit.thornstalker", &"unit.stagrider", &"unit.dune_lancer", &"unit.sandcaller",
]
const EXPECTED_SHARED_UNIT_KEYS: Array[StringName] = [
	&"unit.priest",
]
const EXPECTED_EXPANSION_UNIT_KEYS: Array[StringName] = [
	&"unit.man_at_arms", &"unit.halberdier", &"unit.berserker", &"unit.skirmisher",
	&"unit.longbowman", &"unit.scout", &"unit.lancer", &"unit.war_hound",
	&"unit.ballista", &"unit.banner_bearer",
]
const EXPECTED_ROSTER_UNIT_KEYS: Array[StringName] = [
	&"unit.rogue", &"unit.mercenary", &"unit.slinger", &"unit.horse_archer",
	&"unit.pikeman", &"unit.marksman", &"unit.knight", &"unit.royal_guard",
	&"unit.battle_mage", &"unit.alchemist", &"unit.trebuchet",
	&"unit.battering_ram", &"unit.fire_thrower", &"unit.paladin", &"unit.champion",
]
const EXPECTED_SHIP_KEYS: Array[StringName] = [
	&"unit.fishing_boat", &"unit.war_galley", &"unit.ram_ship",
	&"unit.fire_ship", &"unit.flagship",
	&"unit.scout_skiff", &"unit.merchant_cog", &"unit.ballista_galley",
	&"unit.turtle_ship", &"unit.bombard_galleon", &"unit.transport_ship",
]
const EXPECTED_SHIP_EXPANSION_KEYS: Array[StringName] = [
	&"unit.scout_skiff", &"unit.merchant_cog", &"unit.ballista_galley",
	&"unit.turtle_ship", &"unit.bombard_galleon", &"unit.transport_ship",
]
const EXPECTED_FORTIFICATION_KEYS: Array[StringName] = [
	&"building.wooden_wall", &"building.stone_wall", &"building.reinforced_wall",
	&"building.guard_tower", &"building.ballista_tower",
]
const EXPECTED_GATE_KEYS: Array[StringName] = [
	&"building.wooden_gate", &"building.stone_gate", &"building.reinforced_gate", &"building.great_gate",
]
const EXPECTED_STRUCTURE_KEYS: Array[StringName] = [
	&"building.town_center", &"building.campfire", &"building.house", &"building.barracks", &"building.archery_range",
	&"building.stable", &"building.workshop", &"building.watchtower",
	&"building.resource_camp", &"building.blacksmith", &"building.healing_shrine",
	&"building.wooden_wall", &"building.stone_wall", &"building.reinforced_wall",
	&"building.guard_tower", &"building.ballista_tower",
	&"building.market", &"building.tavern", &"building.siege_foundry",
	&"building.command_post", &"building.university", &"building.grand_bastion",
	&"building.dock",
	&"resource.wood", &"resource.stone", &"resource.gold",
	&"resource.berry", &"resource.sheep", &"resource.deer", &"resource.boar",
	&"resource.fish",
	&"resource.tree_pine", &"resource.tree_oak", &"resource.tree_birch", &"resource.tree_maple",
	&"resource.stump",
	&"resource.sapling", &"resource.sapling_pine", &"resource.sapling_oak",
	&"resource.sapling_birch", &"resource.sapling_maple",
	&"building.farm", &"building.field", &"building.mill", &"building.hunting_lodge", &"building.grand_armory",
	&"building.monastery", &"building.bazaar", &"building.great_wall", &"building.shipyard",
	&"building.dawnspire_sanctum", &"building.forgehold", &"building.wardengrove_lodge",
	&"building.caravanserai",
	&"building.wooden_gate", &"building.stone_gate", &"building.reinforced_gate", &"building.great_gate",
]
const EXPECTED_TREE_KEYS: Array[StringName] = [
	&"resource.tree_pine", &"resource.tree_oak", &"resource.tree_birch", &"resource.tree_maple",
]
const EXPECTED_FOREST_KEYS: Array[StringName] = [
	&"resource.tree_pine", &"resource.tree_oak", &"resource.tree_birch", &"resource.tree_maple",
	&"resource.stump",
]
const EXPECTED_WAVE2_BUILDING_KEYS: Array[StringName] = [
	&"building.farm", &"building.mill", &"building.hunting_lodge", &"building.grand_armory",
	&"building.monastery", &"building.bazaar", &"building.great_wall", &"building.shipyard",
]
const EXPECTED_NATION_BUILDING_KEYS: Array[StringName] = [
	&"building.dawnspire_sanctum", &"building.forgehold", &"building.wardengrove_lodge",
	&"building.caravanserai",
]
const NATION_BUILDING_FOOTPRINTS: Dictionary = {
	&"building.dawnspire_sanctum": Vector2(3.3, 3.3),
	&"building.forgehold": Vector2(3.3, 3.3),
	&"building.wardengrove_lodge": Vector2(2.2, 2.2),
	&"building.caravanserai": Vector2(3.3, 3.3),
}
const EXPECTED_RESOURCE_KEYS: Array[StringName] = [
	&"resource.wood", &"resource.stone", &"resource.gold",
	&"resource.berry", &"resource.sheep", &"resource.deer", &"resource.boar",
	&"resource.fish",
	&"resource.tree_pine", &"resource.tree_oak", &"resource.tree_birch", &"resource.tree_maple",
	&"resource.stump",
	&"resource.sapling", &"resource.sapling_pine", &"resource.sapling_oak",
	&"resource.sapling_birch", &"resource.sapling_maple",
]
const EXPECTED_SAPLING_KEYS: Array[StringName] = [
	&"resource.sapling", &"resource.sapling_pine", &"resource.sapling_oak",
	&"resource.sapling_birch", &"resource.sapling_maple",
]
const EXPECTED_NEW_BUILDING_KEYS: Array[StringName] = [
	&"building.market", &"building.tavern", &"building.siege_foundry",
	&"building.command_post", &"building.university", &"building.grand_bastion",
	&"building.dock",
]
const EXPECTED_NEW_RESOURCE_KEYS: Array[StringName] = [
	&"resource.berry", &"resource.sheep", &"resource.deer", &"resource.boar",
	&"resource.fish",
]
const WAVE2_BUILDING_FOOTPRINTS: Dictionary = {
	&"building.farm": Vector2(2.2, 2.2),
	&"building.mill": Vector2(2.2, 2.2),
	&"building.hunting_lodge": Vector2(2.2, 2.2),
	&"building.grand_armory": Vector2(3.3, 3.3),
	&"building.monastery": Vector2(3.3, 3.3),
	&"building.bazaar": Vector2(2.2, 2.2),
	&"building.great_wall": Vector2(1.1, 1.1),
	&"building.shipyard": Vector2(3.3, 2.2),
}
## Building models fit their data footprint (data/buildings/*.tres, or the
## WAVE2_BUILDING_FOOTPRINTS contract table until the wave-2 .tres files exist)
## within this half-extent overhang. Documented exceptions: the grand bastion
## tower +0.30 m, the dock pier +0.35 m toward +Z, and the nine pre-contract
## legacy buildings below, which keep their older wider silhouettes until the
## separate model scale pass and are bounded by LEGACY_FOOTPRINT_OVERHANG.
const BUILDING_FOOTPRINT_OVERHANG: float = 0.25
const LEGACY_FOOTPRINT_OVERHANG: float = 2.25
const LEGACY_FOOTPRINT_EXCEPTION_KEYS: Array[StringName] = [
	&"building.barracks", &"building.archery_range", &"building.stable",
	&"building.workshop", &"building.resource_camp", &"building.blacksmith",
	&"building.healing_shrine", &"building.guard_tower", &"building.ballista_tower",
]
## Tile-grid normalization (BuildGrid.TILE_SIZE = 1.1 m) snapped these
## buildings' data footprints down to whole tile multiples (e.g. 2.6 -> 2.2,
## 4.8 -> 4.4) after the reviewed models were authored against the earlier
## contract footprints. Their half-footprint shrank by at most 0.20 m, so the
## normal 0.25 m overhang allowance plus that 0.20 m shrink bounds them by
## TILE_GRID_FOOTPRINT_OVERHANG until a separate model scale pass.
const TILE_GRID_FOOTPRINT_OVERHANG: float = 0.45
const TILE_GRID_FOOTPRINT_EXCEPTION_KEYS: Array[StringName] = [
	&"building.town_center", &"building.campfire", &"building.farm",
	&"building.field", &"building.mill", &"building.hunting_lodge",
	&"building.bazaar", &"building.wardengrove_lodge",
]
## Tree species and stump silhouettes: full height range (m) and maximum crown
## or root full width (m, i.e. half-extent <= width * 0.5). These are the forest
## contract targets carried into the model bounds checks.
const TREE_HEIGHT_BOUNDS: Dictionary = {
	&"resource.tree_pine": Vector2(4.2, 4.5),
	&"resource.tree_oak": Vector2(3.4, 3.8),
	&"resource.tree_birch": Vector2(3.95, 4.35),
	&"resource.tree_maple": Vector2(3.75, 4.1),
	&"resource.stump": Vector2(0.45, 0.6),
}
## AoE2-referenced tile-scale tree sizing: one tree = one 1x1 tile
## (MapBiomeProfile.TILE_SIZE 1.1 m = House footprint 2.2 m / 2). Mature trees
## stand 3.0-4.5 m tall (2.7-4.1 tiles) with 1.6-2.6 m canopies (1.45-2.4
## tiles, slightly overhanging their tile); trunk, root flare and ground chips
## stay inside the 0.55 m half-extent of the 1x1 footprint. Species canopy
## diameters below are the exact 1.6-2.6 m range split per silhouette.
const TREE_CANOPY_BOUNDS: Dictionary = {
	&"resource.tree_pine": Vector2(1.9, 2.25),
	&"resource.tree_oak": Vector2(2.4, 2.75),
	&"resource.tree_birch": Vector2(1.65, 1.95),
	&"resource.tree_maple": Vector2(2.05, 2.4),
	&"resource.stump": Vector2(0.6, 0.7),
}
const TREE_HEIGHT_TILE_RANGE: Vector2 = Vector2(2.7, 4.1)
const TREE_CANOPY_TILE_RANGE: Vector2 = Vector2(1.45, 2.4)
const TREE_BASE_FOOTPRINT_MAX: float = 1.1
const TREE_ROOT_FLARE_MAX_RADIUS: float = 0.30
const EXPECTED_NEW_MODEL_KEYS: Array[StringName] = EXPECTED_ROSTER_UNIT_KEYS + EXPECTED_SHIP_KEYS + EXPECTED_NEW_BUILDING_KEYS + EXPECTED_NEW_RESOURCE_KEYS + EXPECTED_WAVE2_UNIT_KEYS + EXPECTED_WAVE2_BUILDING_KEYS + EXPECTED_FOREST_KEYS + EXPECTED_NATION_UNIT_KEYS + EXPECTED_NATION_BUILDING_KEYS + EXPECTED_SHARED_UNIT_KEYS + EXPECTED_GATE_KEYS
const EXPECTED_DISPLAY_NAMES: Dictionary = {
	&"hero.knight": "Knight", &"hero.ranger": "Ranger", &"hero.rogue": "Rogue", &"hero.commander": "Commander",
	&"unit.militia": "Militia", &"unit.swordsman": "Swordsman", &"unit.spearman": "Spearman", &"unit.archer": "Archer",
	&"unit.crossbowman": "Crossbowman", &"unit.cavalry": "Cavalry", &"unit.catapult": "Catapult", &"unit.healer": "Healer",
	&"unit.worker": "Worker",
	&"unit.man_at_arms": "Man-at-Arms", &"unit.halberdier": "Halberdier", &"unit.berserker": "Berserker",
	&"unit.skirmisher": "Skirmisher", &"unit.longbowman": "Longbowman", &"unit.scout": "Scout",
	&"unit.lancer": "Lancer", &"unit.war_hound": "War Hound", &"unit.ballista": "Ballista",
	&"unit.banner_bearer": "Banner Bearer",
	&"unit.rogue": "Rogue", &"unit.mercenary": "Mercenary", &"unit.slinger": "Slinger",
	&"unit.horse_archer": "Horse Archer", &"unit.pikeman": "Pikeman", &"unit.marksman": "Marksman",
	&"unit.knight": "Knight", &"unit.royal_guard": "Royal Guard", &"unit.battle_mage": "Battle Mage",
	&"unit.alchemist": "Alchemist", &"unit.trebuchet": "Trebuchet", &"unit.battering_ram": "Battering Ram",
	&"unit.fire_thrower": "Fire Thrower", &"unit.paladin": "Paladin", &"unit.champion": "Champion",
	&"unit.fishing_boat": "Fishing Boat", &"unit.war_galley": "War Galley", &"unit.ram_ship": "Ram Ship",
	&"unit.fire_ship": "Fire Ship", &"unit.flagship": "Flagship",
	&"unit.scout_skiff": "Scout Skiff", &"unit.merchant_cog": "Merchant Cog",
	&"unit.ballista_galley": "Ballista Galley", &"unit.turtle_ship": "Turtle Ship",
	&"unit.bombard_galleon": "Bombard Galleon", &"unit.transport_ship": "Troop Transport",
	&"unit.hunter": "Hunter", &"unit.axeman": "Axeman", &"unit.outrider": "Outrider",
	&"unit.foot_knight": "Foot Knight", &"unit.templar": "Templar", &"unit.cataphract": "Cataphract",
	&"unit.monk": "Monk", &"unit.war_priest": "War Priest", &"unit.scorpion": "Scorpion",
	&"unit.bombard": "Bombard", &"unit.assassin": "Assassin", &"unit.archmage": "Archmage",
	&"unit.dragoon": "Dragoon", &"unit.legionnaire": "Legionnaire", &"unit.warlord": "Warlord",
	&"building.town_center": "Town Center", &"building.campfire": "Campfire", &"building.house": "House", &"building.barracks": "Barracks", &"building.archery_range": "Archery Range",
	&"building.stable": "Stable", &"building.workshop": "Workshop", &"building.watchtower": "Watchtower",
	&"building.resource_camp": "Resource Camp", &"building.blacksmith": "Blacksmith",
	&"building.healing_shrine": "Healing Shrine",
	&"building.wooden_wall": "Wooden Wall", &"building.stone_wall": "Stone Wall",
	&"building.reinforced_wall": "Reinforced Wall",
	&"building.wooden_gate": "Wooden Gate", &"building.stone_gate": "Stone Gate",
	&"building.reinforced_gate": "Reinforced Gate", &"building.great_gate": "Great Gate",
	&"building.guard_tower": "Guard Tower", &"building.ballista_tower": "Ballista Tower",
	&"building.market": "Market", &"building.tavern": "Tavern", &"building.siege_foundry": "Siege Foundry",
	&"building.command_post": "Command Post", &"building.university": "University",
	&"building.grand_bastion": "Grand Bastion", &"building.dock": "Dock",
	&"building.farm": "Farm", &"building.field": "Field", &"building.mill": "Mill", &"building.hunting_lodge": "Hunting Lodge",
	&"building.grand_armory": "Grand Armory", &"building.monastery": "Monastery",
	&"building.bazaar": "Bazaar", &"building.great_wall": "Great Wall",
	&"building.shipyard": "Shipyard",
	&"resource.wood": "Wood", &"resource.stone": "Stone", &"resource.gold": "Gold",
	&"resource.berry": "Berry Bush", &"resource.sheep": "Sheep", &"resource.deer": "Deer",
	&"resource.boar": "Wild Boar", &"resource.fish": "Fish Shoal",
	&"resource.tree_pine": "Pine Tree", &"resource.tree_oak": "Oak Tree",
	&"resource.tree_birch": "Birch Tree", &"resource.tree_maple": "Maple Tree",
	&"resource.stump": "Stump",
	&"resource.sapling": "Sapling", &"resource.sapling_pine": "Pine Sapling",
	&"resource.sapling_oak": "Oak Sapling", &"resource.sapling_birch": "Birch Sapling",
	&"resource.sapling_maple": "Maple Sapling",
	&"unit.dawnblade": "Dawnblade", &"unit.luminarch": "Luminarch",
	&"unit.ironbreaker": "Ironbreaker", &"unit.runebreaker": "Runebreaker",
	&"unit.thornstalker": "Thornstalker", &"unit.stagrider": "Stagrider",
	&"unit.dune_lancer": "Dune Lancer", &"unit.sandcaller": "Sandcaller",
	&"unit.priest": "Priest",
	&"building.dawnspire_sanctum": "Dawnspire Sanctum", &"building.forgehold": "Forgehold",
	&"building.wardengrove_lodge": "Wardengrove Lodge", &"building.caravanserai": "Caravanserai",
}
const EXPECTED_SECTIONS: Array[String] = ["HEROES", "UNITS", "SHIPS", "BUILDINGS", "RESOURCES"]
const GALLERY_SCENE_PATH: String = "res://scenes/bootstrap/content_gallery.tscn"
const MIN_MESHES_PER_MODEL: int = 5
const MAX_MESHES_PER_MODEL: int = 150


func test_all_131_keys_build_valid_primitive_only_models() -> void:
	assert_eq(PlaceholderModelFactory.CHARACTER_KEYS, EXPECTED_CHARACTER_KEYS, "character key list")
	assert_eq(PlaceholderModelFactory.CHARACTER_KEYS.size(), 73, "73 character keys")
	assert_eq(PlaceholderModelFactory.STRUCTURE_KEYS, EXPECTED_STRUCTURE_KEYS, "structure key list")
	assert_eq(PlaceholderModelFactory.STRUCTURE_KEYS.size(), 58, "58 structure keys")
	assert_eq(PlaceholderModelFactory.RESOURCE_KEYS, EXPECTED_RESOURCE_KEYS, "resource key list")
	assert_eq(PlaceholderModelFactory.RESOURCE_KEYS.size(), 18, "18 resource keys")
	assert_eq(PlaceholderModelFactory.get_all_keys().size(), 131, "131 total keys")
	assert_eq(PlaceholderModelFactory.DISPLAY_NAMES.size(), 131, "display names for all 131 keys")
	assert_eq(PlaceholderModelFactory.get_all_keys().size(), EXPECTED_CHARACTER_KEYS.size() + EXPECTED_STRUCTURE_KEYS.size(), "keys partition into characters + structures")
	assert_eq(EXPECTED_WAVE2_UNIT_KEYS.size(), 15, "15 wave-2 unit keys")
	assert_eq(EXPECTED_NATION_UNIT_KEYS.size(), 8, "8 nation-unique unit keys")
	assert_eq(EXPECTED_SHARED_UNIT_KEYS.size(), 1, "1 shared post-nation unit key (priest)")
	assert_eq(EXPECTED_WAVE2_BUILDING_KEYS.size(), 8, "8 wave-2 building keys")
	assert_eq(EXPECTED_NATION_BUILDING_KEYS.size(), 4, "4 nation-unique building keys")
	assert_eq(EXPECTED_FOREST_KEYS.size(), 5, "4 tree species + 1 stump")
	assert_eq(EXPECTED_SHIP_KEYS.size(), 11, "11 ship keys (5 classic + 6 ship expansion row including transport)")
	assert_eq(EXPECTED_SHIP_EXPANSION_KEYS.size(), 6, "6 ship-expansion row keys (5 expansion ships + transport)")
	assert_eq(EXPECTED_CHARACTER_KEYS.size() - EXPECTED_SHIP_KEYS.size() - 4, 58, "73 characters = 4 heroes + 58 land units + 11 ships")
	assert_eq(EXPECTED_STRUCTURE_KEYS.size() - EXPECTED_RESOURCE_KEYS.size(), 40, "58 structures = 40 buildings + 18 resources")
	assert_eq(EXPECTED_SAPLING_KEYS.size(), 5, "1 generic + 4 species sapling keys")
	assert_eq(EXPECTED_GATE_KEYS.size(), 4, "4 wall-conversion gate keys")
	for key: StringName in EXPECTED_FORTIFICATION_KEYS + EXPECTED_GATE_KEYS:
		assert_true(PlaceholderModelFactory.STRUCTURE_KEYS.has(key), "fortification key %s is registered" % String(key))
		assert_true(PlaceholderModelFactory.is_known_key(key), "fortification key %s is known" % String(key))
		assert_true(PlaceholderModelFactory.DISPLAY_NAMES.has(key), "display name registered for %s" % String(key))
		var direct_structure: Node3D = StructureModelFactory.build(key)
		assert_not_null(direct_structure, "StructureModelFactory builds %s" % String(key))
		if direct_structure != null:
			direct_structure.free()
	for key: StringName in EXPECTED_EXPANSION_UNIT_KEYS + EXPECTED_ROSTER_UNIT_KEYS + EXPECTED_SHIP_KEYS + EXPECTED_WAVE2_UNIT_KEYS + EXPECTED_NATION_UNIT_KEYS + EXPECTED_SHARED_UNIT_KEYS:
		assert_true(PlaceholderModelFactory.CHARACTER_KEYS.has(key), "character key %s is registered" % String(key))
		assert_true(PlaceholderModelFactory.is_known_key(key), "character key %s is known" % String(key))
		assert_true(PlaceholderModelFactory.DISPLAY_NAMES.has(key), "display name registered for %s" % String(key))
		var direct: Node3D = CharacterModelFactory.build(key)
		assert_not_null(direct, "CharacterModelFactory builds %s" % String(key))
		if direct != null:
			direct.free()
	for key: StringName in EXPECTED_NEW_BUILDING_KEYS + EXPECTED_NEW_RESOURCE_KEYS + EXPECTED_FOREST_KEYS + EXPECTED_SAPLING_KEYS + EXPECTED_WAVE2_BUILDING_KEYS + EXPECTED_NATION_BUILDING_KEYS + EXPECTED_GATE_KEYS:
		assert_true(PlaceholderModelFactory.STRUCTURE_KEYS.has(key), "structure key %s is registered" % String(key))
		assert_true(PlaceholderModelFactory.is_known_key(key), "structure key %s is known" % String(key))
		assert_true(PlaceholderModelFactory.DISPLAY_NAMES.has(key), "display name registered for %s" % String(key))
		var direct_frontier: Node3D = StructureModelFactory.build(key)
		assert_not_null(direct_frontier, "StructureModelFactory builds %s" % String(key))
		if direct_frontier != null:
			direct_frontier.free()
	for key: StringName in EXPECTED_DISPLAY_NAMES.keys():
		assert_eq(PlaceholderModelFactory.get_display_name(key), String(EXPECTED_DISPLAY_NAMES[key]), "display name for %s" % String(key))
	assert_eq(EXPECTED_DISPLAY_NAMES.size(), 131, "expected display-name table covers all 131 keys")
	assert_eq(PlaceholderModelFactory.get_display_name(&"unit.warlord"), "Warlord")
	assert_eq(PlaceholderModelFactory.get_display_name(&"unit.dune_lancer"), "Dune Lancer")
	assert_eq(PlaceholderModelFactory.get_display_name(&"unit.priest"), "Priest")
	assert_eq(PlaceholderModelFactory.get_display_name(&"unit.scout_skiff"), "Scout Skiff")
	assert_eq(PlaceholderModelFactory.get_display_name(&"unit.merchant_cog"), "Merchant Cog")
	assert_eq(PlaceholderModelFactory.get_display_name(&"unit.ballista_galley"), "Ballista Galley")
	assert_eq(PlaceholderModelFactory.get_display_name(&"unit.turtle_ship"), "Turtle Ship")
	assert_eq(PlaceholderModelFactory.get_display_name(&"unit.bombard_galleon"), "Bombard Galleon")
	assert_eq(PlaceholderModelFactory.get_display_name(&"unit.transport_ship"), "Troop Transport")
	assert_eq(PlaceholderModelFactory.get_display_name(&"building.dawnspire_sanctum"), "Dawnspire Sanctum")
	assert_eq(PlaceholderModelFactory.get_display_name(&"building.shipyard"), "Shipyard")
	assert_eq(PlaceholderModelFactory.get_display_name(&"building.field"), "Field")
	assert_eq(PlaceholderModelFactory.get_display_name(&"resource.tree_birch"), "Birch Tree")
	assert_eq(PlaceholderModelFactory.get_display_name(&"resource.stump"), "Stump")
	assert_eq(PlaceholderModelFactory.get_display_name(&"unit.worker"), "Worker")
	assert_true(PlaceholderModelFactory.is_known_key(&"unit.worker"))
	var direct_worker: Node3D = CharacterModelFactory.build(&"unit.worker")
	assert_not_null(direct_worker, "CharacterModelFactory builds unit.worker")
	if direct_worker != null:
		direct_worker.free()
	var facade_worker: Node3D = PlaceholderModelFactory.build_character_model(&"unit.worker")
	assert_not_null(facade_worker, "facade builds unit.worker")
	if facade_worker != null:
		facade_worker.free()
	for key: StringName in EXPECTED_CHARACTER_KEYS:
		var model: Node3D = PlaceholderModelFactory.build_character_model(key)
		_assert_valid_model(model, key)
		if model != null:
			model.free()
	for key: StringName in EXPECTED_STRUCTURE_KEYS:
		var model: Node3D = PlaceholderModelFactory.build_structure_model(key)
		_assert_valid_model(model, key)
		if model != null:
			model.free()


func test_unknown_and_mismatched_keys_return_null() -> void:
	assert_null(PlaceholderModelFactory.build_character_model(&"hero.unknown"), "unknown hero key")
	assert_null(PlaceholderModelFactory.build_character_model(&"unit.wizard"), "unknown unit key")
	assert_null(PlaceholderModelFactory.build_structure_model(&"building.castle"), "unknown building key")
	assert_null(PlaceholderModelFactory.build_structure_model(&"resource.iron"), "unknown resource key")
	assert_null(PlaceholderModelFactory.build_character_model(&"building.barracks"), "structure key on character builder")
	assert_null(PlaceholderModelFactory.build_structure_model(&"hero.knight"), "character key on structure builder")
	assert_null(PlaceholderModelFactory.build_model(&"nonsense"), "unknown facade key")
	assert_null(PlaceholderModelFactory.build_model(&""), "empty facade key")
	assert_false(PlaceholderModelFactory.is_known_key(&"hero.unknown"))
	assert_true(PlaceholderModelFactory.is_known_key(&"hero.knight"))
	assert_true(PlaceholderModelFactory.is_known_key(&"resource.gold"))


func test_model_dimensions_and_distinct_silhouettes() -> void:
	var signatures: Dictionary = {}
	var heights: Dictionary = {}
	var footprints: Dictionary = {}
	for key: StringName in PlaceholderModelFactory.get_all_keys():
		var model: Node3D = PlaceholderModelFactory.build_model(key)
		assert_not_null(model, "model for %s" % String(key))
		if model == null:
			continue
		var bounds: AABB = _model_aabb(model)
		var height: float = bounds.size.y
		heights[key] = height
		footprints[key] = bounds
		var key_text: String = String(key)
		# Boulders may sit slightly embedded in the ground; nothing should float.
		assert_true(bounds.position.y > -0.45 and bounds.position.y < 0.25, "%s base should rest on y=0 (min y %.3f)" % [key_text, bounds.position.y])
		if key_text.begins_with("hero."):
			assert_true(height >= 1.8 and height <= 3.8, "%s hero height %.2f should be heroic scale" % [key_text, height])
		elif EXPECTED_SHIP_KEYS.has(key):
			# Ships follow the character-bounds policy (1.8-4.2): masts, sails and
			# stern castles rise above the y=0 waterline while the keel dips ~0.2 m
			# below it, so AABB height spans waterline-to-masthead plus keel depth.
			assert_true(height >= 1.8 and height <= 4.2, "%s ship height %.2f should be 1.8-4.2 with masts and keel" % [key_text, height])
		elif key_text == "unit.war_hound":
			assert_true(height >= 1.0 and height <= 1.6, "war hound height %.2f should be low to the ground" % height)
			assert_true(bounds.size.z > bounds.size.x * 1.5, "war hound should be a long quadruped (%.2f x %.2f)" % [bounds.size.x, bounds.size.z])
		elif key_text.begins_with("unit."):
			assert_true(height >= 1.8 and height <= 3.6, "%s unit height %.2f should be readable" % [key_text, height])
		elif key_text == "building.campfire":
			assert_true(height >= 0.8 and height <= 1.8, "campfire height %.2f" % height)
		elif key_text.begins_with("building.") and key_text.ends_with("_gate"):
			# Gate variants add posts/lintels to their 1.1 m tile wall bodies.
			assert_true(height >= 1.9 and height <= 3.0, "%s gate height %.2f should stay within 1.9-3.0 m" % [key_text, height])
			assert_true(bounds.size.x >= 1.0 and bounds.size.x <= 1.16, "%s gate width %.2f should fill its 1.1 m tile cell" % [key_text, bounds.size.x])
			assert_true(bounds.size.z >= 0.7 and bounds.size.z <= 1.2, "%s gate depth %.2f should fit its 1.1 m tile footprint" % [key_text, bounds.size.z])
		elif key_text.begins_with("building.") and key_text.ends_with("_wall"):
			# Wall segments (wooden/stone/reinforced/great wall) keep their
			# low-fortification height but are fitted into a 1.1 m tile cell.
			assert_true(height >= 1.6 and height <= 3.4, "%s wall height %.2f should stay within 1.6-3.4 m" % [key_text, height])
			assert_true(bounds.size.x >= 1.0 and bounds.size.x <= 1.16, "%s wall width %.2f should fill its 1.1 m tile cell" % [key_text, bounds.size.x])
			assert_true(bounds.size.z >= 0.7 and bounds.size.z <= 1.2, "%s wall depth %.2f should fit its 1.1 m tile footprint" % [key_text, bounds.size.z])
		elif key_text.begins_with("building."):
			assert_true(height >= 2.8 and height <= 7.6, "%s building height %.2f should be 3-7 m" % [key_text, height])
		elif TREE_HEIGHT_BOUNDS.has(key):
			# AoE2-referenced tile scale: every tree stands on one 1x1 tile (1.1 m):
			# 3.0-4.5 m tall, 1.6-2.6 m canopy overhanging the tile slightly, and
			# trunk/roots/chips inside the tile footprint. The stump stays low.
			var tile: float = MapBiomeProfile.TILE_SIZE
			assert_almost_eq(TREE_BASE_FOOTPRINT_MAX, tile, 0.0001, "tree footprint budget equals one 1x1 tile")
			if key == &"resource.stump":
				assert_true(height >= 0.35 and height <= 0.75, "stump height %.2f should be 0.35-0.75 m" % height)
			else:
				assert_true(height >= 3.0 and height <= 4.5, "%s tree height %.2f should be 3.0-4.5 m (AoE2 tile scale)" % [key_text, height])
			var species_range: Vector2 = TREE_HEIGHT_BOUNDS[key] as Vector2
			assert_true(height >= species_range.x and height <= species_range.y, "%s height %.2f should be %.2f-%.2f m" % [key_text, height, species_range.x, species_range.y])
			var canopy_range: Vector2 = TREE_CANOPY_BOUNDS[key] as Vector2
			var half_x: float = maxf(absf(bounds.position.x), absf(bounds.end.x))
			var half_z: float = maxf(absf(bounds.position.z), absf(bounds.end.z))
			assert_true(half_x <= canopy_range.y * 0.5 and half_z <= canopy_range.y * 0.5, "%s canopy extent x %.2f / z %.2f should fit %.2f m width" % [key_text, half_x, half_z, canopy_range.y])
			var crown_width: float = maxf(bounds.size.x, bounds.size.z)
			assert_true(crown_width >= canopy_range.x and crown_width <= canopy_range.y, "%s canopy width %.2f should be %.2f-%.2f m" % [key_text, crown_width, canopy_range.x, canopy_range.y])
			var base_bounds: AABB = _tree_base_aabb(model)
			var base_half: float = maxf(maxf(absf(base_bounds.position.x), absf(base_bounds.end.x)), maxf(absf(base_bounds.position.z), absf(base_bounds.end.z)))
			assert_true(base_half <= TREE_BASE_FOOTPRINT_MAX * 0.5, "%s ground footprint half-extent %.2f should fit one 1x1 tile (<= %.2f)" % [key_text, base_half, TREE_BASE_FOOTPRINT_MAX * 0.5])
			var root_bounds: AABB = _named_model_aabb(model, "RootFlare")
			var root_half: float = maxf(maxf(absf(root_bounds.position.x), absf(root_bounds.end.x)), maxf(absf(root_bounds.position.z), absf(root_bounds.end.z)))
			assert_true(root_half > 0.10 and root_half <= TREE_ROOT_FLARE_MAX_RADIUS, "%s root flare radius %.2f should be readable and <= %.2f m" % [key_text, root_half, TREE_ROOT_FLARE_MAX_RADIUS])
			if key != &"resource.stump":
				var height_tiles: float = height / tile
				assert_true(height_tiles >= TREE_HEIGHT_TILE_RANGE.x and height_tiles <= TREE_HEIGHT_TILE_RANGE.y, "%s height/tile %.2f should be %.1f-%.1f tiles" % [key_text, height_tiles, TREE_HEIGHT_TILE_RANGE.x, TREE_HEIGHT_TILE_RANGE.y])
				var canopy_tiles: float = crown_width / tile
				assert_true(canopy_tiles >= TREE_CANOPY_TILE_RANGE.x and canopy_tiles <= TREE_CANOPY_TILE_RANGE.y, "%s canopy/tile %.2f should be %.2f-%.2f tiles" % [key_text, canopy_tiles, TREE_CANOPY_TILE_RANGE.x, TREE_CANOPY_TILE_RANGE.y])
		elif key == &"resource.fish":
			assert_true(height >= 0.35 and height <= 1.5, "%s fish-only resource height %.2f" % [key_text, height])
		else:
			assert_true(height >= 0.7 and height <= 2.2, "%s resource height %.2f" % [key_text, height])
		var signature: String = "%s|%d|%s" % [model.name, PlaceholderModelFactory.count_meshes(model), _material_signature(model)]
		assert_false(signatures.has(signature), "%s duplicates the silhouette of %s" % [key_text, str(signatures.get(signature, ""))])
		signatures[signature] = key_text
		model.free()
	assert_eq(signatures.size(), 131, "all 131 models should be distinct")
	# Relative scale checks across the expansion roster.
	var cavalry_height: float = float(heights.get(&"unit.cavalry", 0.0))
	assert_true(float(heights.get(&"unit.lancer", 0.0)) > cavalry_height, "lancer should be larger than cavalry")
	assert_true(float(heights.get(&"unit.lancer", 0.0)) >= 3.2, "lancer with lance should stand taller than cavalry")
	assert_true(float(heights.get(&"unit.scout", 0.0)) < cavalry_height, "scout should ride a smaller horse than cavalry")
	assert_true(float(heights.get(&"unit.man_at_arms", 0.0)) >= 2.3, "man-at-arms should be a tall heavy humanoid")
	var man_at_arms_bounds: AABB = footprints.get(&"unit.man_at_arms", AABB())
	assert_true(man_at_arms_bounds.size.x >= 1.8, "man-at-arms with tower shield should be broad (%.2f)" % man_at_arms_bounds.size.x)
	var ballista_bounds: AABB = footprints.get(&"unit.ballista", AABB())
	assert_true(ballista_bounds.size.z >= 3.0 and ballista_bounds.size.x >= 1.8, "ballista should be a large siege engine (%.2f x %.2f)" % [ballista_bounds.size.x, ballista_bounds.size.z])
	assert_true(float(heights.get(&"unit.banner_bearer", 0.0)) >= 3.0, "banner bearer should hold a tall banner")
	# Fortification tier checks: walls stay low, towers step up above the watchtower.
	var wooden_wall_height: float = float(heights.get(&"building.wooden_wall", 0.0))
	var stone_wall_height: float = float(heights.get(&"building.stone_wall", 0.0))
	var reinforced_wall_height: float = float(heights.get(&"building.reinforced_wall", 0.0))
	var watchtower_height: float = float(heights.get(&"building.watchtower", 0.0))
	var guard_tower_height: float = float(heights.get(&"building.guard_tower", 0.0))
	var ballista_tower_height: float = float(heights.get(&"building.ballista_tower", 0.0))
	assert_true(wooden_wall_height < 1.7, "wooden wall %.2f should be the lowest wall" % wooden_wall_height)
	assert_true(stone_wall_height > wooden_wall_height and stone_wall_height <= 1.9, "stone wall %.2f should sit between wooden and reinforced walls" % stone_wall_height)
	assert_true(reinforced_wall_height > stone_wall_height and reinforced_wall_height >= 2.0 and reinforced_wall_height <= 2.2, "reinforced wall %.2f should be the tallest wall" % reinforced_wall_height)
	assert_true(guard_tower_height >= 4.9 and guard_tower_height <= 5.4, "guard tower %.2f should be ~5 m tall" % guard_tower_height)
	assert_true(ballista_tower_height >= 5.3 and ballista_tower_height <= 5.8, "ballista tower %.2f should be ~5.5 m tall" % ballista_tower_height)
	assert_true(guard_tower_height > watchtower_height, "guard tower %.2f should be taller than watchtower %.2f" % [guard_tower_height, watchtower_height])
	assert_true(ballista_tower_height > guard_tower_height, "ballista tower %.2f should be the tallest tower (guard %.2f)" % [ballista_tower_height, guard_tower_height])
	for tower_key: StringName in [&"building.guard_tower", &"building.ballista_tower"]:
		var tower_bounds: AABB = footprints.get(tower_key, AABB())
		assert_true(tower_bounds.size.x >= 3.0 and tower_bounds.size.x <= 4.2, "%s footprint %.2f should read as a tower base" % [String(tower_key), tower_bounds.size.x])
		assert_true(tower_bounds.size.z >= 3.0 and tower_bounds.size.z <= 4.4, "%s depth %.2f should read as a tower base" % [String(tower_key), tower_bounds.size.z])
	# Roster mount scale ladder: cavalry (3.10) < horse archer < knight & paladin <= 3.6; scout (2.61) < horse archer.
	var horse_archer_height: float = float(heights.get(&"unit.horse_archer", 0.0))
	assert_true(horse_archer_height > 2.61 and horse_archer_height < cavalry_height, "horse archer %.2f should sit between scout (2.61) and cavalry (%.2f)" % [horse_archer_height, cavalry_height])
	for heavy_key: StringName in [&"unit.knight", &"unit.paladin"]:
		var heavy_height: float = float(heights.get(heavy_key, 0.0))
		assert_true(heavy_height > cavalry_height and heavy_height <= 3.6, "%s %.2f should out-tower cavalry (%.2f) within 3.6 m" % [String(heavy_key), heavy_height, cavalry_height])
	var trebuchet_bounds: AABB = footprints.get(&"unit.trebuchet", AABB())
	assert_true(float(heights.get(&"unit.trebuchet", 0.0)) >= 3.0 and trebuchet_bounds.size.z >= 3.2 and trebuchet_bounds.size.x >= 2.2, "trebuchet should be a large siege engine (%.2f x %.2f, h %.2f)" % [trebuchet_bounds.size.x, trebuchet_bounds.size.z, float(heights.get(&"unit.trebuchet", 0.0))])
	var ram_bounds: AABB = footprints.get(&"unit.battering_ram", AABB())
	assert_true(float(heights.get(&"unit.battering_ram", 0.0)) >= 3.0 and ram_bounds.size.z >= 3.2 and ram_bounds.size.x >= 2.0, "battering ram should be a large siege engine (%.2f x %.2f)" % [ram_bounds.size.x, ram_bounds.size.z])
	for broad_key: StringName in [&"unit.royal_guard", &"unit.champion"]:
		var broad_bounds: AABB = footprints.get(broad_key, AABB())
		assert_true(broad_bounds.size.x >= 1.9, "%s should read as a broad heavy fighter (%.2f)" % [String(broad_key), broad_bounds.size.x])
	# Ships: long hulls along +Z, narrow beam, flagship tallest and longest.
	for ship_key: StringName in EXPECTED_SHIP_KEYS:
		var hull: AABB = footprints.get(ship_key, AABB())
		assert_true(hull.size.z >= 2.4 and hull.size.z <= 4.6, "%s hull length %.2f should be 2.4-4.6 m" % [String(ship_key), hull.size.z])
		assert_true(hull.size.x >= 0.9 and hull.size.x <= 1.55, "%s beam %.2f should be 0.9-1.55 m" % [String(ship_key), hull.size.x])
		assert_true(hull.size.z > hull.size.x * 1.6, "%s should read as a long hull (%.2f x %.2f)" % [String(ship_key), hull.size.x, hull.size.z])
	for ship_key: StringName in EXPECTED_SHIP_KEYS:
		if ship_key == &"unit.flagship":
			continue
		assert_true(float(heights.get(&"unit.flagship", 0.0)) > float(heights.get(ship_key, 0.0)), "flagship should be the tallest ship (over %s)" % String(ship_key))
	assert_true(float(heights.get(&"unit.flagship", 0.0)) >= 3.8, "flagship should stand about 4 m above the keel")
	# Ship expansion hull classes: skiff shortest/narrowest of the new row, the
	# bombard galleon is the largest new ship yet stays under the flagship, the
	# turtle ship is low and broad, and the ballista galley is a long slim hull.
	var skiff_bounds: AABB = footprints.get(&"unit.scout_skiff", AABB())
	var cog_bounds: AABB = footprints.get(&"unit.merchant_cog", AABB())
	var galley_bounds: AABB = footprints.get(&"unit.ballista_galley", AABB())
	var turtle_bounds: AABB = footprints.get(&"unit.turtle_ship", AABB())
	var galleon_bounds: AABB = footprints.get(&"unit.bombard_galleon", AABB())
	var flagship_bounds: AABB = footprints.get(&"unit.flagship", AABB())
	for new_ship: StringName in EXPECTED_SHIP_EXPANSION_KEYS:
		var new_bounds: AABB = footprints.get(new_ship, AABB())
		assert_true(new_bounds.size.x >= 0.98, "%s beam %.2f should be at least a narrow war hull" % [String(new_ship), new_bounds.size.x])
		assert_true(new_bounds.size.z <= 4.45, "%s length %.2f should not outgrow the flagship hull" % [String(new_ship), new_bounds.size.z])
		var new_ship_model: Node3D = PlaceholderModelFactory.build_character_model(new_ship)
		var flagship_model: Node3D = PlaceholderModelFactory.build_character_model(&"unit.flagship")
		assert_true(PlaceholderModelFactory.count_meshes(new_ship_model) < PlaceholderModelFactory.count_meshes(flagship_model), "%s should stay less detailed than the Flagship" % String(new_ship))
		new_ship_model.free()
		flagship_model.free()
	assert_true(skiff_bounds.size.z < galley_bounds.size.z and skiff_bounds.size.z < turtle_bounds.size.z and skiff_bounds.size.z < cog_bounds.size.z and skiff_bounds.size.z < galleon_bounds.size.z, "scout skiff %.2f m should be the shortest ship-expansion hull" % skiff_bounds.size.z)
	assert_true(float(heights.get(&"unit.scout_skiff", 0.0)) < float(heights.get(&"unit.fishing_boat", 0.0)) + 0.6, "scout skiff %.2f should stay a low-profile skiff" % float(heights.get(&"unit.scout_skiff", 0.0)))
	assert_true(galleon_bounds.size.z > galley_bounds.size.z and galleon_bounds.size.z > cog_bounds.size.z and galleon_bounds.size.z > turtle_bounds.size.z, "bombard galleon %.2f m should be the longest new ship" % galleon_bounds.size.z)
	assert_true(galleon_bounds.size.z >= flagship_bounds.size.z - 0.15 and galleon_bounds.size.z <= flagship_bounds.size.z, "bombard galleon %.2f m should sit just under the flagship %.2f m" % [galleon_bounds.size.z, flagship_bounds.size.z])
	assert_true(float(heights.get(&"unit.bombard_galleon", 0.0)) >= 3.4, "bombard galleon %.2f should be a tall three-masted ship" % float(heights.get(&"unit.bombard_galleon", 0.0)))
	assert_true(float(heights.get(&"unit.turtle_ship", 0.0)) < float(heights.get(&"unit.ballista_galley", 0.0)), "turtle ship %.2f should stay lower than the ballista galley %.2f" % [float(heights.get(&"unit.turtle_ship", 0.0)), float(heights.get(&"unit.ballista_galley", 0.0))])
	assert_true(turtle_bounds.size.x / turtle_bounds.size.z > galley_bounds.size.x / galley_bounds.size.z, "turtle ship should read broader/squatter than the slim ballista galley")
	assert_true(cog_bounds.size.x >= 1.30 and cog_bounds.size.z / cog_bounds.size.x < 3.0, "merchant cog %.2f x %.2f should be a broad round-bellied hull" % [cog_bounds.size.x, cog_bounds.size.z])
	# Frontier buildings: grand bastion out-towers the ballista tower.
	var bastion_height: float = float(heights.get(&"building.grand_bastion", 0.0))
	assert_true(bastion_height >= 6.8 and bastion_height <= 7.3, "grand bastion height %.2f should be 6.8-7.3 m" % bastion_height)
	assert_true(bastion_height > ballista_tower_height, "grand bastion %.2f should be taller than the ballista tower %.2f" % [bastion_height, ballista_tower_height])
	# Wave-2 units: the warlord stands distinctly taller than the champion; the
	# cataphract and dragoon are the heavy mounted tiers; siege engines stay squat.
	var champion_height: float = float(heights.get(&"unit.champion", 0.0))
	var warlord_height: float = float(heights.get(&"unit.warlord", 0.0))
	assert_true(warlord_height >= 2.85 and warlord_height <= 3.6, "warlord height %.2f should be 2.85-3.6 m on foot" % warlord_height)
	assert_true(warlord_height >= champion_height + 0.5, "warlord %.2f should stand distinctly taller than the champion (%.2f)" % [warlord_height, champion_height])
	var cataphract_height: float = float(heights.get(&"unit.cataphract", 0.0))
	assert_true(cataphract_height >= 3.3 and cataphract_height <= 3.6, "cataphract height %.2f should be a tall heavy cavalry tier" % cataphract_height)
	var dragoon_height: float = float(heights.get(&"unit.dragoon", 0.0))
	assert_true(dragoon_height > float(heights.get(&"unit.outrider", 0.0)), "dragoon %.2f should ride taller than the outrider (%.2f)" % [dragoon_height, float(heights.get(&"unit.outrider", 0.0))])
	assert_true(float(heights.get(&"unit.archmage", 0.0)) >= 2.9, "archmage with pointed hat and staff should approach 3 m")
	assert_true(float(heights.get(&"unit.war_priest", 0.0)) > float(heights.get(&"unit.monk", 0.0)), "war priest should read taller than the monk")
	var scorpion_bounds: AABB = footprints.get(&"unit.scorpion", AABB())
	assert_true(float(heights.get(&"unit.scorpion", 0.0)) <= 2.8 and scorpion_bounds.size.z >= 2.8 and scorpion_bounds.size.x >= 2.4, "scorpion should be a broad, low bolt thrower (%.2f x %.2f, h %.2f)" % [scorpion_bounds.size.x, scorpion_bounds.size.z, float(heights.get(&"unit.scorpion", 0.0))])
	var bombard_bounds: AABB = footprints.get(&"unit.bombard", AABB())
	assert_true(float(heights.get(&"unit.bombard", 0.0)) >= 2.4 and bombard_bounds.size.x >= 2.2 and bombard_bounds.size.z >= 2.2, "bombard should be a compact heavy mortar (%.2f x %.2f, h %.2f)" % [bombard_bounds.size.x, bombard_bounds.size.z, float(heights.get(&"unit.bombard", 0.0))])
	# Wave-2 buildings: compact settlement silhouettes with documented height bands.
	var wave2_building_heights: Dictionary = {
		&"building.farm": Vector2(2.8, 3.2), &"building.mill": Vector2(4.3, 4.9),
		&"building.hunting_lodge": Vector2(3.3, 3.9), &"building.grand_armory": Vector2(4.5, 5.1),
		&"building.monastery": Vector2(4.7, 5.4), &"building.bazaar": Vector2(3.2, 3.7),
		&"building.great_wall": Vector2(2.6, 2.9), &"building.shipyard": Vector2(4.0, 4.5),
	}
	for key: StringName in EXPECTED_WAVE2_BUILDING_KEYS:
		var band: Vector2 = wave2_building_heights[key] as Vector2
		var wave2_height: float = float(heights.get(key, 0.0))
		assert_true(wave2_height >= band.x and wave2_height <= band.y, "%s height %.2f should be %.1f-%.1f m" % [String(key), wave2_height, band.x, band.y])
	# Nation-unique units: casters rise with their sun/holy staffs, mounted
	# units stand taller than foot troops, and the heavy infantry read broad.
	assert_true(float(heights.get(&"unit.luminarch", 0.0)) >= 2.7, "Luminarch with halo and staff should rise above 2.7 m")
	assert_true(float(heights.get(&"unit.sandcaller", 0.0)) >= 2.9, "Sandcaller with sun-disc staff should approach 3 m")
	for mounted_key: StringName in [&"unit.stagrider", &"unit.dune_lancer"]:
		var mounted_height: float = float(heights.get(mounted_key, 0.0))
		assert_true(mounted_height >= 3.2 and mounted_height <= 3.6, "%s height %.2f should be a tall mounted unit" % [String(mounted_key), mounted_height])
	var stag_bounds: AABB = footprints.get(&"unit.stagrider", AABB())
	assert_true(stag_bounds.size.z >= 2.2, "stagrider should read as a long antlered mount (%.2f)" % stag_bounds.size.z)
	var ironbreaker_bounds: AABB = footprints.get(&"unit.ironbreaker", AABB())
	assert_true(ironbreaker_bounds.size.x >= 2.2, "ironbreaker with tower shield should be very broad (%.2f)" % ironbreaker_bounds.size.x)
	var runebreaker_bounds: AABB = footprints.get(&"unit.runebreaker", AABB())
	assert_true(runebreaker_bounds.size.x >= 2.0, "runebreaker with great hammer should be broad (%.2f)" % runebreaker_bounds.size.x)
	var dawnblade_bounds: AABB = footprints.get(&"unit.dawnblade", AABB())
	assert_true(dawnblade_bounds.size.x >= 1.8 and float(heights.get(&"unit.dawnblade", 0.0)) >= 2.3, "dawnblade with kite shield and sword should read as a tall shield fighter (%.2f x h %.2f)" % [dawnblade_bounds.size.x, float(heights.get(&"unit.dawnblade", 0.0))])
	assert_true(float(heights.get(&"unit.thornstalker", 0.0)) >= 2.2, "thornstalker hood and bow should rise above 2.2 m")
	assert_true(float(heights.get(&"unit.ironbreaker", 0.0)) >= 2.4, "ironbreaker should be a bulky heavy fighter")
	# Shared conversion Priest: tall mitre and sun-disc staff over a compact humanoid footprint.
	var priest_height: float = float(heights.get(&"unit.priest", 0.0))
	assert_true(priest_height >= 2.7 and priest_height <= 3.2, "priest height %.2f should be 2.7-3.2 m with mitre and staff" % priest_height)
	var priest_bounds: AABB = footprints.get(&"unit.priest", AABB())
	assert_true(priest_bounds.size.x <= 2.3 and priest_bounds.size.z <= 1.7, "priest footprint %.2f x %.2f should stay humanoid" % [priest_bounds.size.x, priest_bounds.size.z])
	# Nation-unique buildings: documented height bands for their unique silhouettes.
	var nation_building_heights: Dictionary = {
		&"building.dawnspire_sanctum": Vector2(6.0, 7.0), &"building.forgehold": Vector2(4.9, 5.7),
		&"building.wardengrove_lodge": Vector2(3.7, 4.3), &"building.caravanserai": Vector2(4.4, 5.0),
	}
	for key: StringName in EXPECTED_NATION_BUILDING_KEYS:
		var nation_band: Vector2 = nation_building_heights[key] as Vector2
		var nation_height: float = float(heights.get(key, 0.0))
		assert_true(nation_height >= nation_band.x and nation_height <= nation_band.y, "%s height %.2f should be %.1f-%.1f m" % [String(key), nation_height, nation_band.x, nation_band.y])
	assert_true(float(heights.get(&"building.dawnspire_sanctum", 0.0)) > float(heights.get(&"building.grand_bastion", 0.0)) - 1.0, "dawnspire sanctum should be a skyline tower")
	# New variety resources stay compact (half-extent <= 1.15 m) and low.
	for key: StringName in EXPECTED_NEW_RESOURCE_KEYS:
		var rb: AABB = footprints.get(key, AABB())
		var half_extent: float = maxf(maxf(absf(rb.position.x), absf(rb.end.x)), maxf(absf(rb.position.z), absf(rb.end.z)))
		assert_true(half_extent <= 1.15, "%s half extent %.2f should stay compact" % [String(key), half_extent])
		if key == &"resource.fish":
			assert_true(float(heights.get(key, 0.0)) >= 0.35 and float(heights.get(key, 0.0)) <= 1.5, "%s fish-only height %.2f should stay compact" % [String(key), float(heights.get(key, 0.0))])
		else:
			assert_true(float(heights.get(key, 0.0)) >= 0.8 and float(heights.get(key, 0.0)) <= 2.0, "%s height %.2f should read as a small resource" % [String(key), float(heights.get(key, 0.0))])


func test_building_models_fit_design_footprints() -> void:
	# Every building resolves a footprint from data/buildings/<id>.tres, falling
	# back to WAVE2_BUILDING_FOOTPRINTS / NATION_BUILDING_FOOTPRINTS if a wave-2
	# or nation .tres file is missing. Contract-era, wave-2, nation and gate
	# models must fit inside footprint * 0.5 + 0.25 m per side. Documented
	# exceptions: the dock pier (+0.35 m toward +Z), the grand bastion tower
	# crown (+0.30 m, plus 0.10 m tile-grid half-footprint shrink = 0.40 m),
	# the nine pre-contract legacy buildings (LEGACY_FOOTPRINT_OVERHANG), and
	# the eight tile-grid-normalized buildings (TILE_GRID_FOOTPRINT_OVERHANG).
	var checked: int = 0
	var strict_count: int = 0
	var legacy_count: int = 0
	var tile_grid_count: int = 0
	for key: StringName in PlaceholderModelFactory.get_all_keys():
		if not String(key).begins_with("building."):
			continue
		checked += 1
		var model: Node3D = PlaceholderModelFactory.build_structure_model(key)
		assert_not_null(model, "building model %s" % String(key))
		if model == null:
			continue
		var bounds: AABB = _model_aabb(model)
		model.free()
		var fp: Vector2 = _building_footprint(key)
		assert_true(fp.x > 0.0 and fp.y > 0.0, "%s should resolve a data or contract footprint" % String(key))
		var half_x: float = maxf(absf(bounds.position.x), absf(bounds.end.x))
		var half_z: float = maxf(absf(bounds.position.z), absf(bounds.end.z))
		var overhang_x: float = half_x - fp.x * 0.5
		var overhang_z: float = half_z - fp.y * 0.5
		var key_text: String = String(key)
		if key == &"building.dock":
			assert_true(overhang_x <= BUILDING_FOOTPRINT_OVERHANG, "dock x overhang %.2f should fit 3.3 m footprint (+0.25)" % overhang_x)
			assert_true(bounds.position.z >= -(fp.y * 0.5 + BUILDING_FOOTPRINT_OVERHANG), "dock landward z %.2f should fit within 1.10 m + 0.25" % bounds.position.z)
			assert_true(bounds.end.z <= fp.y * 0.5 + 0.35, "dock pier z %.2f should overhang at most 0.35 m" % bounds.end.z)
		elif key == &"building.grand_bastion":
			assert_true(overhang_x <= 0.40 and overhang_z <= 0.40, "grand bastion overhang x %.2f / z %.2f should stay within 0.30 tower crown + 0.10 tile-grid shrink" % [overhang_x, overhang_z])
		elif LEGACY_FOOTPRINT_EXCEPTION_KEYS.has(key):
			legacy_count += 1
			assert_true(overhang_x <= LEGACY_FOOTPRINT_OVERHANG and overhang_z <= LEGACY_FOOTPRINT_OVERHANG, "%s legacy overhang x %.2f / z %.2f should stay within the documented %.2f m legacy allowance" % [key_text, overhang_x, overhang_z, LEGACY_FOOTPRINT_OVERHANG])
		elif TILE_GRID_FOOTPRINT_EXCEPTION_KEYS.has(key):
			tile_grid_count += 1
			assert_true(overhang_x <= TILE_GRID_FOOTPRINT_OVERHANG and overhang_z <= TILE_GRID_FOOTPRINT_OVERHANG, "%s tile-grid overhang x %.2f / z %.2f should stay within the documented %.2f m transition allowance" % [key_text, overhang_x, overhang_z, TILE_GRID_FOOTPRINT_OVERHANG])
		else:
			strict_count += 1
			assert_true(overhang_x <= BUILDING_FOOTPRINT_OVERHANG, "%s x overhang %.2f should fit %.1f m footprint (+%.2f)" % [key_text, overhang_x, fp.x, BUILDING_FOOTPRINT_OVERHANG])
			assert_true(overhang_z <= BUILDING_FOOTPRINT_OVERHANG, "%s z overhang %.2f should fit %.1f m footprint (+%.2f)" % [key_text, overhang_z, fp.y, BUILDING_FOOTPRINT_OVERHANG])
	assert_eq(checked, 40, "all 40 building keys should be checked for footprint fit")
	assert_eq(legacy_count, 9, "nine pre-contract legacy buildings are explicitly grandfathered")
	assert_eq(tile_grid_count, 8, "eight tile-grid-normalized buildings keep their reviewed silhouettes under the 0.45 m transition allowance")
	assert_eq(strict_count, 21, "21 regular buildings (14 shared + 3 nation + 4 gates, excluding dock and grand bastion) strictly honor the footprint contract")
	# The data-first loader reads the tile-grid-normalized .tres footprints.
	assert_eq(_building_footprint(&"building.barracks"), Vector2(2.2, 2.2), "barracks footprint comes from data/buildings/barracks.tres")
	assert_eq(_building_footprint(&"building.dock"), Vector2(3.3, 2.2), "dock footprint comes from data/buildings/dock.tres")
	assert_eq(_building_footprint(&"building.farm"), Vector2(2.2, 2.2), "farm footprint comes from data/buildings/farm.tres")
	assert_eq(_building_footprint(&"building.shipyard"), Vector2(3.3, 2.2), "shipyard footprint comes from data/buildings/shipyard.tres")
	for key: StringName in EXPECTED_GATE_KEYS:
		assert_eq(_building_footprint(key), Vector2(1.1, 1.1), "%s gate footprint comes from data/buildings" % String(key))
	for key: StringName in EXPECTED_NATION_BUILDING_KEYS:
		assert_eq(_building_footprint(key), NATION_BUILDING_FOOTPRINTS[key] as Vector2, "%s footprint resolves from data or the nation contract table" % String(key))
	for key: StringName in [
		&"building.wooden_wall", &"building.stone_wall", &"building.reinforced_wall", &"building.great_wall",
	]:
		var wall_fp: Vector2 = _building_footprint(key)
		assert_eq(wall_fp, Vector2(1.1, 1.1), "%s wall footprint is one 1.1 m tile cell" % String(key))


func test_expansion_units_have_readable_silhouette_features() -> void:
	var models: Dictionary = {}
	for key: StringName in EXPECTED_EXPANSION_UNIT_KEYS:
		var built: Node3D = PlaceholderModelFactory.build_character_model(key)
		assert_not_null(built, "expansion model %s" % String(key))
		if built != null:
			models[key] = built
	assert_eq(models.size(), 10, "all ten expansion units should build")
	if models.size() != 10:
		for key: StringName in models.keys():
			(models[key] as Node3D).free()
		return
	# Every new unit shows team-blue accents for team readability.
	for key: StringName in models.keys():
		assert_true(_subtree_uses_material(models[key] as Node3D, "placeholder_team_blue"), "%s should show team-blue accents" % String(key))
	# Man-at-Arms: bulky plate, tower shield and sword.
	var man_at_arms: Node3D = models[&"unit.man_at_arms"] as Node3D
	assert_not_null(_find_node(man_at_arms, "TowerShield"), "Man-at-Arms should carry a TowerShield")
	assert_not_null(_find_node(man_at_arms, "Sword"), "Man-at-Arms should carry a Sword")
	assert_true(_subtree_uses_material(man_at_arms, "placeholder_steel_light"), "Man-at-Arms should wear plate armor")
	# Halberdier: axe-headed halberd on a long shaft.
	var halberdier: Node3D = models[&"unit.halberdier"] as Node3D
	var halberd: Node = _find_node(halberdier, "Halberd")
	assert_not_null(halberd, "Halberdier should carry a Halberd")
	if halberd != null:
		assert_true(_mesh_instances(halberd).size() >= 6, "Halberd should have shaft, spike, axe head, hook and tassel")
	# Berserker: bare arms (skin material) and twin axes.
	var berserker: Node3D = models[&"unit.berserker"] as Node3D
	assert_not_null(_find_node(berserker, "WarAxeLeft"), "Berserker should carry a left war axe")
	assert_not_null(_find_node(berserker, "WarAxeRight"), "Berserker should carry a right war axe")
	var berserker_left_arm: Node = _find_node(berserker, "ArmLeft")
	var berserker_right_arm: Node = _find_node(berserker, "ArmRight")
	assert_not_null(berserker_left_arm, "Berserker left arm")
	assert_not_null(berserker_right_arm, "Berserker right arm")
	if berserker_left_arm != null and berserker_right_arm != null:
		assert_true(_subtree_uses_material(berserker_left_arm, "placeholder_skin") and _subtree_uses_material(berserker_right_arm, "placeholder_skin"), "Berserker should be bare-armed")
	# Skirmisher: light armor, buckler, javelin quiver and throwing javelin.
	var skirmisher: Node3D = models[&"unit.skirmisher"] as Node3D
	assert_not_null(_find_node(skirmisher, "Buckler"), "Skirmisher should carry a Buckler")
	assert_not_null(_find_node(skirmisher, "JavelinQuiver"), "Skirmisher should carry a JavelinQuiver")
	assert_not_null(_find_node(skirmisher, "Javelin"), "Skirmisher should hold a Javelin")
	var skirmisher_materials: PackedStringArray = _material_signature(skirmisher).split(",")
	assert_false(skirmisher_materials.has("placeholder_steel") or skirmisher_materials.has("placeholder_steel_dark") or skirmisher_materials.has("placeholder_iron_dark"), "Skirmisher should wear no heavy armor, got %s" % _material_signature(skirmisher))
	# Longbowman: oversized longbow and quiver.
	var longbowman: Node3D = models[&"unit.longbowman"] as Node3D
	var longbow: Node3D = _find_node(longbowman, "Bow") as Node3D
	assert_not_null(longbow, "Longbowman should carry a Bow")
	if longbow != null:
		assert_true(longbow.scale.x >= 1.3, "Longbowman bow should be scaled into a longbow (scale %.2f)" % longbow.scale.x)
	assert_not_null(_find_node(longbowman, "Quiver"), "Longbowman should carry a Quiver")
	assert_true(_subtree_uses_material(longbowman, "placeholder_forest_dark"), "Longbowman should wear a dark cloak/hood")
	# Scout: light horse with short spear, smaller than lancer; Lancer taller than cavalry.
	var scout: Node3D = models[&"unit.scout"] as Node3D
	var lancer: Node3D = models[&"unit.lancer"] as Node3D
	assert_not_null(_find_node(scout, "ScoutSpear"), "Scout should carry a ScoutSpear")
	assert_not_null(_find_node(lancer, "Lance"), "Lancer should carry a Lance")
	assert_true(_model_aabb(scout).size.y < _model_aabb(lancer).size.y, "Scout should be smaller than Lancer")
	# War Hound: quadruped with four grounded paws, fangs and a harness collar.
	var war_hound: Node3D = models[&"unit.war_hound"] as Node3D
	assert_null(_find_node(war_hound, "ArmLeft"), "War Hound should not use humanoid arms")
	assert_true(_subtree_uses_material(war_hound, "placeholder_cloth_white"), "War Hound should bare white fangs")
	assert_true(_subtree_uses_material(war_hound, "placeholder_flame_orange"), "War Hound should have glowing eyes")
	assert_true(_subtree_uses_material(war_hound, "placeholder_team_blue"), "War Hound should wear a team harness")
	var paw_count: int = 0
	for mesh: MeshInstance3D in _mesh_instances(war_hound):
		if mesh.position.y <= 0.12 and mesh.mesh != null and mesh.mesh.get_aabb().size.y <= 0.16:
			paw_count += 1
	assert_true(paw_count >= 4, "War Hound should stand on four paws, found %d" % paw_count)
	# Ballista: siege engine with big bolt, wheels, bowstring and team panels.
	var ballista: Node3D = models[&"unit.ballista"] as Node3D
	var big_bolt: Node = _find_node(ballista, "BigBolt")
	assert_not_null(big_bolt, "Ballista should have a BigBolt")
	if big_bolt != null:
		assert_eq(_mesh_instances(big_bolt).size(), 4, "BigBolt should have shaft, head and two fletching vanes")
	assert_true(_subtree_uses_material(ballista, "placeholder_log_end"), "Ballista wheels should show log-end hubs")
	assert_true(_subtree_uses_material(ballista, "placeholder_cloth_cream"), "Ballista should have a bowstring")
	assert_true(PlaceholderModelFactory.count_meshes(ballista) >= 28, "Ballista should be a detailed siege engine")
	# Banner Bearer: tall pole banner with flag and green shrine cross.
	var banner_bearer: Node3D = models[&"unit.banner_bearer"] as Node3D
	var banner: Node = _find_node(banner_bearer, "Banner")
	assert_not_null(banner, "Banner Bearer should hold a Banner")
	if banner != null:
		assert_true(_mesh_instances(banner).size() >= 8, "Banner should have pole, crossbar, finial, flag, trim, cross and tail")
	assert_true(_subtree_uses_material(banner_bearer, "placeholder_heal_green"), "Banner Bearer banner should show the green shrine cross")
	for key: StringName in models.keys():
		(models[key] as Node3D).free()


func test_roster_units_have_readable_silhouette_features() -> void:
	var models: Dictionary = {}
	for key: StringName in EXPECTED_ROSTER_UNIT_KEYS:
		var built: Node3D = PlaceholderModelFactory.build_character_model(key)
		assert_not_null(built, "roster model %s" % String(key))
		if built != null:
			models[key] = built
	assert_eq(models.size(), 15, "all fifteen roster units should build")
	if models.size() != 15:
		for key: StringName in models.keys():
			(models[key] as Node3D).free()
		return
	for key: StringName in models.keys():
		assert_true(_subtree_uses_material(models[key] as Node3D, "placeholder_team_blue"), "%s should show team-blue accents" % String(key))
	# Rogue: twin daggers and plum leathers.
	var rogue: Node3D = models[&"unit.rogue"] as Node3D
	assert_true(_subtree_uses_material(rogue, "placeholder_rogue_dark") and _subtree_uses_material(rogue, "placeholder_rogue_plum"), "Rogue should wear plum rogue leathers")
	assert_true(_subtree_uses_material(rogue, "placeholder_leather_light") and _subtree_uses_material(rogue, "placeholder_team_blue_dark"), "Rogue should show light leather straps and dark team-blue cloth")
	# Mercenary: falchion, buckler and ragged pennant.
	var mercenary: Node3D = models[&"unit.mercenary"] as Node3D
	assert_not_null(_find_node(mercenary, "Falchion"), "Mercenary should carry a Falchion")
	assert_not_null(_find_node(mercenary, "Buckler"), "Mercenary should carry a Buckler")
	assert_not_null(_find_node(mercenary, "Pennant"), "Mercenary should fly a Pennant")
	assert_true(_subtree_uses_material(mercenary, "placeholder_bronze") and _subtree_uses_material(mercenary, "placeholder_cloth_wine"), "Mercenary should show bronze and wine-red cloth")
	# Slinger: sling, small buckler and rope.
	var slinger: Node3D = models[&"unit.slinger"] as Node3D
	assert_not_null(_find_node(slinger, "Sling"), "Slinger should hold a Sling")
	assert_not_null(_find_node(slinger, "SmallBuckler"), "Slinger should carry a SmallBuckler")
	assert_true(_subtree_uses_material(slinger, "placeholder_rope"), "Slinger should use rope material")
	# Horse Archer: grey steppe horse, bow and arrows.
	var horse_archer: Node3D = models[&"unit.horse_archer"] as Node3D
	assert_not_null(_find_node(horse_archer, "Arrow"), "Horse Archer should show an Arrow")
	assert_true(_subtree_uses_material(horse_archer, "placeholder_horse_grey"), "Horse Archer should ride a grey horse")
	# Pikeman: very long pike on a steel-blued shaft.
	var pikeman: Node3D = models[&"unit.pikeman"] as Node3D
	assert_not_null(_find_node(pikeman, "Pike"), "Pikeman should carry a Pike")
	assert_true(_subtree_uses_material(pikeman, "placeholder_steel_blued"), "Pikeman pike should show steel_blued")
	# Marksman: navy marksman kit with forest cloak and dense detail.
	var marksman: Node3D = models[&"unit.marksman"] as Node3D
	assert_true(_subtree_uses_material(marksman, "placeholder_cloth_navy") and _subtree_uses_material(marksman, "placeholder_forest_dark"), "Marksman should wear navy and forest tones")
	assert_true(PlaceholderModelFactory.count_meshes(marksman) >= 70, "Marksman should be a detailed sharpshooter build")
	# Knight: barded bay destrier, couched lance and shield.
	var knight: Node3D = models[&"unit.knight"] as Node3D
	assert_not_null(_find_node(knight, "Lance"), "Knight should carry a Lance")
	assert_not_null(_find_node(knight, "Shield"), "Knight should carry a Shield")
	assert_true(_subtree_uses_material(knight, "placeholder_horse_bay") and _subtree_uses_material(knight, "placeholder_gold"), "Knight should ride a barded bay horse with gold trim")
	# Royal Guard: tower shield and halberdier plate.
	var royal_guard: Node3D = models[&"unit.royal_guard"] as Node3D
	assert_not_null(_find_node(royal_guard, "TowerShield"), "Royal Guard should carry a TowerShield")
	assert_true(_subtree_uses_material(royal_guard, "placeholder_steel_light"), "Royal Guard should wear plate armor")
	# Battle Mage: rune staff, spell book and royal purple robes.
	var battle_mage: Node3D = models[&"unit.battle_mage"] as Node3D
	assert_not_null(_find_node(battle_mage, "MageStaff"), "Battle Mage should carry a MageStaff")
	assert_not_null(_find_node(battle_mage, "SpellBook"), "Battle Mage should carry a SpellBook")
	assert_true(_subtree_uses_material(battle_mage, "placeholder_rune_glow"), "Battle Mage staff should glow with runes")
	assert_true(_subtree_uses_material(battle_mage, "placeholder_royal_purple"), "Battle Mage should wear royal purple")
	# Alchemist: ladle staff with toxic glow and ember burner.
	var alchemist: Node3D = models[&"unit.alchemist"] as Node3D
	assert_not_null(_find_node(alchemist, "LadleStaff"), "Alchemist should carry a LadleStaff")
	assert_true(_subtree_uses_material(alchemist, "placeholder_toxic_glow"), "Alchemist should show toxic_glow")
	assert_true(_subtree_uses_material(alchemist, "placeholder_ember_red") and _subtree_uses_material(alchemist, "placeholder_flame_orange"), "Alchemist should show ember and flame heat")
	# Trebuchet: throwing arm, counterweight, sling pouch, rope and banner.
	var trebuchet: Node3D = models[&"unit.trebuchet"] as Node3D
	for node_name: String in ["ThrowingArm", "Counterweight", "SlingPouch", "TrebuchetBanner"]:
		assert_not_null(_find_node(trebuchet, node_name), "Trebuchet should have %s" % node_name)
	assert_true(_subtree_uses_material(trebuchet, "placeholder_rope") and _subtree_uses_material(trebuchet, "placeholder_bronze"), "Trebuchet should show rope rigging and bronze fittings")
	# Battering Ram: roofed ram, banner, rope and fire accents.
	var ram: Node3D = models[&"unit.battering_ram"] as Node3D
	assert_not_null(_find_node(ram, "RamBanner"), "Battering Ram should fly a RamBanner")
	assert_true(_subtree_uses_material(ram, "placeholder_rope") and _subtree_uses_material(ram, "placeholder_flame_orange"), "Battering Ram should show rope and flame accents")
	# Fire Thrower: nozzle, soot, ember and layered flame.
	var fire_thrower: Node3D = models[&"unit.fire_thrower"] as Node3D
	assert_not_null(_find_node(fire_thrower, "Nozzle"), "Fire Thrower should have a Nozzle")
	assert_true(_subtree_uses_material(fire_thrower, "placeholder_flame_yellow") and _subtree_uses_material(fire_thrower, "placeholder_soot"), "Fire Thrower should show flame and soot")
	# Paladin: blessed blade, shield, holy glow and grey-white warhorse.
	var paladin: Node3D = models[&"unit.paladin"] as Node3D
	assert_not_null(_find_node(paladin, "BlessedBlade"), "Paladin should carry a BlessedBlade")
	assert_not_null(_find_node(paladin, "Shield"), "Paladin should carry a Shield")
	assert_true(_subtree_uses_material(paladin, "placeholder_holy_glow"), "Paladin should radiate holy_glow")
	assert_true(_subtree_uses_material(paladin, "placeholder_horse_grey") and _subtree_uses_material(paladin, "placeholder_rune_glow"), "Paladin should ride a grey destrier with rune accents")
	# Champion: greatsword, crimson cape and bone trophies.
	var champion: Node3D = models[&"unit.champion"] as Node3D
	assert_not_null(_find_node(champion, "Greatsword"), "Champion should carry a Greatsword")
	assert_true(_subtree_uses_material(champion, "placeholder_crimson") and _subtree_uses_material(champion, "placeholder_bone"), "Champion should wear crimson and bone trophies")
	for key: StringName in models.keys():
		(models[key] as Node3D).free()


func test_wave2_units_have_readable_silhouette_features() -> void:
	var models: Dictionary = {}
	for key: StringName in EXPECTED_WAVE2_UNIT_KEYS:
		var built: Node3D = PlaceholderModelFactory.build_character_model(key)
		assert_not_null(built, "wave-2 unit %s" % String(key))
		if built != null:
			models[key] = built
	assert_eq(models.size(), 15, "all fifteen wave-2 units should build")
	if models.size() != 15:
		for key: StringName in models.keys():
			(models[key] as Node3D).free()
		return
	for key: StringName in models.keys():
		assert_true(_subtree_uses_material(models[key] as Node3D, "placeholder_team_blue"), "%s should show team-blue accents" % String(key))
	# Hunter: hunting bow, quiver, dagger, game pouch and forest cloak.
	var hunter: Node3D = models[&"unit.hunter"] as Node3D
	for node_name: String in ["Bow", "Quiver", "GamePouch", "Dagger", "Cloak"]:
		assert_not_null(_find_node(hunter, node_name), "Hunter should carry %s" % node_name)
	assert_true(_subtree_uses_material(hunter, "placeholder_forest_green") and _subtree_uses_material(hunter, "placeholder_fur"), "Hunter should wear forest-green and fur kit")
	# Axeman: two-handed bearded axe and fur shoulder guards.
	var axeman: Node3D = models[&"unit.axeman"] as Node3D
	var bearded_axe: Node = _find_node(axeman, "BeardedAxe")
	assert_not_null(bearded_axe, "Axeman should carry a BeardedAxe")
	if bearded_axe != null:
		assert_true(_mesh_instances(bearded_axe).size() >= 8, "BeardedAxe should show haft, bearded blade, back spike and fittings")
	assert_true(_subtree_uses_material(axeman, "placeholder_fur") and _subtree_uses_material(axeman, "placeholder_iron_dark"), "Axeman should show fur and dark iron")
	# Outrider: light horse, round shield and throwing javelins.
	var outrider: Node3D = models[&"unit.outrider"] as Node3D
	assert_not_null(_find_node(outrider, "RoundShield"), "Outrider should carry a RoundShield")
	assert_not_null(_find_node(outrider, "Javelin"), "Outrider should carry a Javelin")
	assert_true(_subtree_uses_material(outrider, "placeholder_horse_bay"), "Outrider should ride a bay horse")
	# Foot Knight: plate armor, kite shield, arming sword and cape on foot.
	var foot_knight: Node3D = models[&"unit.foot_knight"] as Node3D
	for node_name: String in ["Sword", "KiteShield", "Cape"]:
		assert_not_null(_find_node(foot_knight, node_name), "Foot Knight should carry %s" % node_name)
	assert_true(_subtree_uses_material(foot_knight, "placeholder_steel_light") and _subtree_uses_material(foot_knight, "placeholder_steel_dark"), "Foot Knight should wear plate armor")
	# Templar: white surcoat with blue cross, great helm, templar shield/banner and white barded horse.
	var templar: Node3D = models[&"unit.templar"] as Node3D
	for node_name: String in ["TemplarShield", "TemplarBanner", "SaddleDrape", "Sword"]:
		assert_not_null(_find_node(templar, node_name), "Templar should carry %s" % node_name)
	assert_true(_subtree_uses_material(templar, "placeholder_cloth_white") and _subtree_uses_material(templar, "placeholder_team_blue") and _subtree_uses_material(templar, "placeholder_team_blue_dark"), "Templar should wear a white surcoat with team-blue cross")
	assert_true(_subtree_uses_material(templar, "placeholder_horse_white"), "Templar should ride a white barded destrier")
	# Cataphract: fully barded dark horse, chamfron, kontos lance and buckler.
	var cataphract: Node3D = models[&"unit.cataphract"] as Node3D
	var chamfron: Node = _find_node(cataphract, "Chamfron")
	var kontos: Node = _find_node(cataphract, "Kontos")
	assert_not_null(chamfron, "Cataphract horse should wear a Chamfron")
	assert_not_null(kontos, "Cataphract should couch a Kontos lance")
	assert_not_null(_find_node(cataphract, "Buckler"), "Cataphract should carry a Buckler")
	if kontos != null:
		assert_true(_mesh_instances(kontos).size() >= 8, "Kontos should show a long two-handed lance")
	assert_true(_subtree_uses_material(cataphract, "placeholder_steel_light") and _subtree_uses_material(cataphract, "placeholder_horse_dark") and _subtree_uses_material(cataphract, "placeholder_plume_red"), "Cataphract should be fully barded in steel with a red plume")
	# Monk: unarmed ascetic with staff, rope belt and brown robes.
	var monk: Node3D = models[&"unit.monk"] as Node3D
	var staff: Node = _find_node(monk, "Staff")
	assert_not_null(staff, "Monk should carry a Staff")
	assert_null(_find_node(monk, "Sword"), "Monk should carry no sword")
	assert_null(_find_node(monk, "Mace"), "Monk should carry no mace")
	assert_true(_subtree_uses_material(monk, "placeholder_cloth_brown") and _subtree_uses_material(monk, "placeholder_rope"), "Monk should wear a rope-belted brown habit")
	# War Priest: mace, prayer book, censer and team-blue stole over white vestments.
	var war_priest: Node3D = models[&"unit.war_priest"] as Node3D
	for node_name: String in ["Mace", "PrayerBook", "Censer"]:
		assert_not_null(_find_node(war_priest, node_name), "War Priest should carry %s" % node_name)
	assert_true(_subtree_uses_material(war_priest, "placeholder_cloth_white") and _subtree_uses_material(war_priest, "placeholder_team_blue") and _subtree_uses_material(war_priest, "placeholder_team_blue_light"), "War Priest should wear white vestments with a blue stole")
	assert_true(_subtree_uses_material(war_priest, "placeholder_ember_red") and _subtree_uses_material(war_priest, "placeholder_smoke"), "War Priest censer should glow and smoke")
	# Scorpion: braced bolt-thrower with bow arms, loaded bolt and pennant.
	var scorpion: Node3D = models[&"unit.scorpion"] as Node3D
	for node_name: String in ["BowArmLeft", "BowArmRight", "LoadedBolt", "ScorpionPennant"]:
		assert_not_null(_find_node(scorpion, node_name), "Scorpion should have %s" % node_name)
	assert_not_null(_find_node(scorpion, "LegFrontLeft") and _find_node(scorpion, "LegFrontRight") and _find_node(scorpion, "LegRear"), "Scorpion should stand on braced legs")
	assert_true(_subtree_uses_material(scorpion, "placeholder_steel_blued") and _subtree_uses_material(scorpion, "placeholder_rope"), "Scorpion should show blued steel and torsion rope")
	assert_true(PlaceholderModelFactory.count_meshes(scorpion) >= 80, "Scorpion should be a detailed siege engine")
	# Bombard: stubby iron barrel, rammer pole, pennant, soot and muzzle glow.
	var bombard: Node3D = models[&"unit.bombard"] as Node3D
	var barrel: Node = _find_node(bombard, "BombardBarrel")
	assert_not_null(barrel, "Bombard should have a BombardBarrel")
	assert_not_null(_find_node(bombard, "RammerPole"), "Bombard should carry a RammerPole")
	assert_not_null(_find_node(bombard, "BombardPennant"), "Bombard should fly a BombardPennant")
	assert_true(_subtree_uses_material(bombard, "placeholder_iron_dark") and _subtree_uses_material(bombard, "placeholder_soot") and _subtree_uses_material(bombard, "placeholder_flame_orange"), "Bombard should show dark iron, soot and muzzle flame")
	assert_true(PlaceholderModelFactory.count_meshes(bombard) >= 100, "Bombard should be a heavy detailed mortar")
	# Assassin: twin curved daggers, blue sash and dark leathers.
	var assassin: Node3D = models[&"unit.assassin"] as Node3D
	assert_not_null(_find_node(assassin, "CurvedDaggerLeft") and _find_node(assassin, "CurvedDaggerRight"), "Assassin should wield twin curved daggers")
	assert_true(_subtree_uses_material(assassin, "placeholder_team_blue") and _subtree_uses_material(assassin, "placeholder_rogue_dark"), "Assassin should wear dark leathers with a blue sash")
	assert_true(_subtree_uses_material(assassin, "placeholder_toxic_glow"), "Assassin daggers should show venomous green glow")
	# Archmage: pointed hat, ornate staff with bright blue orb and floating runes.
	var archmage: Node3D = models[&"unit.archmage"] as Node3D
	var ornate_staff: Node = _find_node(archmage, "OrnateStaff")
	assert_not_null(ornate_staff, "Archmage should carry an OrnateStaff")
	if ornate_staff != null:
		assert_true(_mesh_instances(ornate_staff).size() >= 12, "OrnateStaff should show shaft, claw prongs, orb and floating runes")
	assert_true(_subtree_uses_material(archmage, "placeholder_water_light") and _subtree_uses_material(archmage, "placeholder_rune_glow"), "Archmage staff should hold a bright blue orb and runes")
	assert_true(_subtree_uses_material(archmage, "placeholder_royal_purple") and _subtree_uses_material(archmage, "placeholder_cloth_navy"), "Archmage should wear purple and navy robes")
	# Dragoon: ranged cavalryman with carbine in a saddle holster and crested plume.
	var dragoon: Node3D = models[&"unit.dragoon"] as Node3D
	assert_not_null(_find_node(dragoon, "Holster"), "Dragoon should carry a saddle Holster")
	var carbine: Node = _find_node(dragoon, "Carbine")
	assert_not_null(carbine, "Dragoon should carry a Carbine")
	if carbine != null:
		assert_true(_mesh_instances(carbine).size() >= 10, "Carbine should show barrel, stock, lock and fittings")
	assert_true(_subtree_uses_material(dragoon, "placeholder_horse_roan") and _subtree_uses_material(dragoon, "placeholder_ember_red"), "Dragoon should ride a roan horse with a red plume")
	# Legionnaire: tower shield (scutum), gladius, segmented plate and blue cape.
	var legionnaire: Node3D = models[&"unit.legionnaire"] as Node3D
	var scutum: Node = _find_node(legionnaire, "Scutum")
	assert_not_null(scutum, "Legionnaire should carry a Scutum tower shield")
	if scutum != null:
		assert_true(_mesh_instances(scutum).size() >= 12, "Scutum should show a curved tower shield with boss and trim")
	assert_not_null(_find_node(legionnaire, "Sword") and _find_node(legionnaire, "Cape"), "Legionnaire should carry a gladius and blue cape")
	assert_true(_subtree_uses_material(legionnaire, "placeholder_steel_light") and _subtree_uses_material(legionnaire, "placeholder_bronze"), "Legionnaire should wear segmented steel plate with bronze fittings")
	# Warlord: standing on foot with glaive, trophy rack, cape and bone trophies.
	var warlord: Node3D = models[&"unit.warlord"] as Node3D
	var glaive: Node = _find_node(warlord, "Glaive")
	assert_not_null(glaive, "Warlord should carry a Glaive")
	if glaive != null:
		assert_true(_mesh_instances(glaive).size() >= 10, "Warlord glaive should show a broad blade, shaft and fittings")
	assert_not_null(_find_node(warlord, "TrophyRack") and _find_node(warlord, "Cape"), "Warlord should carry a TrophyRack and Cape")
	assert_true(_subtree_uses_material(warlord, "placeholder_bone") and _subtree_uses_material(warlord, "placeholder_gold_bright"), "Warlord should show bone trophies and gold trim")
	assert_true(_model_aabb(warlord).size.y >= 3.15, "Warlord on foot should stand at least 3.15 m tall")
	for key: StringName in models.keys():
		(models[key] as Node3D).free()


func test_ships_have_readable_naval_features() -> void:
	var models: Dictionary = {}
	for key: StringName in EXPECTED_SHIP_KEYS:
		var built: Node3D = PlaceholderModelFactory.build_character_model(key)
		assert_not_null(built, "ship model %s" % String(key))
		if built != null:
			models[key] = built
	assert_eq(models.size(), 11, "all eleven ships should build")
	if models.size() != 11:
		for key: StringName in models.keys():
			(models[key] as Node3D).free()
		return
	for key: StringName in models.keys():
		assert_true(_subtree_uses_material(models[key] as Node3D, "placeholder_team_blue"), "%s should show team-blue accents" % String(key))
		assert_true(_subtree_uses_material(models[key] as Node3D, "placeholder_rope"), "%s should show rope rigging" % String(key))
	for key: StringName in [&"unit.fishing_boat", &"unit.war_galley", &"unit.ram_ship", &"unit.fire_ship", &"unit.flagship"]:
		assert_not_null(_find_node(models[key] as Node3D, "Mast"), "%s should have a Mast" % String(key))
	for key: StringName in [&"unit.fishing_boat", &"unit.war_galley", &"unit.ram_ship", &"unit.flagship"]:
		assert_not_null(_find_node(models[key] as Node3D, "Sail"), "%s should have a Sail" % String(key))
	for key: StringName in [&"unit.fishing_boat", &"unit.war_galley", &"unit.ram_ship"]:
		assert_not_null(_find_node(models[key] as Node3D, "Banner"), "%s should fly a Banner" % String(key))
	var fishing_boat: Node3D = models[&"unit.fishing_boat"] as Node3D
	assert_not_null(_find_node(fishing_boat, "Nets"), "Fishing Boat should carry Nets")
	assert_true(_subtree_uses_material(fishing_boat, "placeholder_fish_blue"), "Fishing Boat should show fish-blue catch")
	var war_galley: Node3D = models[&"unit.war_galley"] as Node3D
	for node_name: String in ["ShieldRow", "BeastProw", "ArcherPlatform"]:
		assert_not_null(_find_node(war_galley, node_name), "War Galley should have %s" % node_name)
	var ram_ship: Node3D = models[&"unit.ram_ship"] as Node3D
	for node_name: String in ["RamHead", "BoardingHooks", "ShieldRow"]:
		assert_not_null(_find_node(ram_ship, node_name), "Ram Ship should have %s" % node_name)
	assert_true(_subtree_uses_material(ram_ship, "placeholder_bronze"), "Ram Ship should show a bronze RamHead")
	var fire_ship: Node3D = models[&"unit.fire_ship"] as Node3D
	for node_name: String in ["Braziers", "LateenSail", "OilCasks"]:
		assert_not_null(_find_node(fire_ship, node_name), "Fire Ship should have %s" % node_name)
	assert_true(_subtree_uses_material(fire_ship, "placeholder_team_blue"), "Fire Ship should show team-blue trim")
	assert_true(_subtree_uses_material(fire_ship, "placeholder_flame_orange") and _subtree_uses_material(fire_ship, "placeholder_ember_red"), "Fire Ship should show braziers and embers")
	var flagship: Node3D = models[&"unit.flagship"] as Node3D
	for node_name: String in ["SternCastle", "FlagPoles", "Figurehead"]:
		assert_not_null(_find_node(flagship, node_name), "Flagship should have %s" % node_name)
	assert_true(PlaceholderModelFactory.count_meshes(flagship) >= 90, "Flagship should be the most detailed ship")
	# Ship expansion: each new hull has its own unmistakable feature kit.
	for key: StringName in EXPECTED_SHIP_EXPANSION_KEYS:
		assert_not_null(_find_node(models[key] as Node3D, "Mast"), "%s should have a Mast" % String(key))
		assert_true(_subtree_uses_material(models[key] as Node3D, "placeholder_rope"), "%s should carry rope rigging" % String(key))
		assert_true(PlaceholderModelFactory.count_meshes(models[key] as Node3D) < PlaceholderModelFactory.count_meshes(flagship), "%s should stay under the Flagship mesh count" % String(key))
	var skiff: Node3D = models[&"unit.scout_skiff"] as Node3D
	for node_name: String in ["LookoutBasket", "LateenSail", "Oars", "Crew", "Pennant"]:
		assert_not_null(_find_node(skiff, node_name), "Scout Skiff should have %s" % node_name)
	assert_true(PlaceholderModelFactory.count_meshes(skiff) < 60, "Scout Skiff should stay a minimal low-profile skiff")
	var cog: Node3D = models[&"unit.merchant_cog"] as Node3D
	for node_name: String in ["SternCabin", "CargoDeck", "LoadingCrane", "EscortPennants", "Sail"]:
		assert_not_null(_find_node(cog, node_name), "Merchant Cog should have %s" % node_name)
	assert_true(_subtree_uses_material(cog, "placeholder_gold_bright") and _subtree_uses_material(cog, "placeholder_window_glow"), "Merchant Cog should show the gold cargo emblem and lit cabin windows")
	assert_true(_subtree_uses_material(cog, "placeholder_cloth_brown"), "Merchant Cog should carry cloth sacks on deck")
	var galley: Node3D = models[&"unit.ballista_galley"] as Node3D
	for node_name: String in ["ForedeckBallista", "Winch", "SpareBolts", "OarRows", "ShieldRow", "SternDeck", "Banner"]:
		assert_not_null(_find_node(galley, node_name), "Ballista Galley should have %s" % node_name)
	assert_true(_subtree_uses_material(galley, "placeholder_steel_light") and _subtree_uses_material(galley, "placeholder_gold"), "Ballista Galley should show steel bolts and gold trim")
	var turtle: Node3D = models[&"unit.turtle_ship"] as Node3D
	for node_name: String in ["TurtleShell", "DragonProw", "OarPorts", "EmberLanterns", "Banner"]:
		assert_not_null(_find_node(turtle, node_name), "Turtle Ship should have %s" % node_name)
	assert_true(_subtree_uses_material(turtle, "placeholder_steel_dark") and _subtree_uses_material(turtle, "placeholder_iron_dark"), "Turtle Ship should wear iron/steel shell plates")
	assert_true(_subtree_uses_material(turtle, "placeholder_ember_glow") or _subtree_uses_material(turtle, "placeholder_ember_red"), "Turtle Ship should glow with ember accents")
	var galleon: Node3D = models[&"unit.bombard_galleon"] as Node3D
	for node_name: String in ["SternCastle", "CannonPorts", "PowderBarrels", "Mast", "ForeMast", "MizzenMast", "Figurehead"]:
		assert_not_null(_find_node(galleon, node_name), "Bombard Galleon should have %s" % node_name)
	assert_true(_subtree_uses_material(galleon, "placeholder_iron_dark") and _subtree_uses_material(galleon, "placeholder_gold_bright"), "Bombard Galleon should show iron cannons and gilded trim")
	assert_true(_subtree_uses_material(galleon, "placeholder_steel_black"), "Bombard Galleon should show black gun ports and shot")
	for key: StringName in models.keys():
		(models[key] as Node3D).free()


func test_wave2_buildings_have_readable_silhouette_features() -> void:
	var models: Dictionary = {}
	for key: StringName in EXPECTED_WAVE2_BUILDING_KEYS:
		var built: Node3D = PlaceholderModelFactory.build_structure_model(key)
		assert_not_null(built, "wave-2 building %s" % String(key))
		if built != null:
			models[key] = built
	assert_eq(models.size(), 8, "all eight wave-2 buildings should build")
	if models.size() != 8:
		for key: StringName in models.keys():
			(models[key] as Node3D).free()
		return
	for key: StringName in models.keys():
		assert_true(_subtree_uses_material(models[key] as Node3D, "placeholder_team_blue"), "%s should show team-blue accents" % String(key))
	# Farm: red barn, silo, scarecrow, wheat field and glowing farmhouse window.
	var farm: Node3D = models[&"building.farm"] as Node3D
	for node_name: String in ["Barn", "Silo", "Scarecrow", "Window"]:
		assert_not_null(_find_node(farm, node_name), "Farm should have %s" % node_name)
	assert_true(_subtree_uses_material(farm, "placeholder_hay") and _subtree_uses_material(farm, "placeholder_roof_red"), "Farm should show hay and a red barn roof")
	assert_true(_subtree_uses_material(farm, "placeholder_leaf_green") and _subtree_uses_material(farm, "placeholder_gold_ore"), "Farm should show green crops and golden grain")
	# Mill: stone tower with four turning sails and a glowing mill window.
	var mill: Node3D = models[&"building.mill"] as Node3D
	for sail_index: int in range(4):
		var sail: Node = _find_node(mill, "Sail%d" % sail_index)
		assert_not_null(sail, "Mill should have Sail%d" % sail_index)
		if sail != null:
			assert_true(_mesh_instances(sail).size() >= 8, "Sail%d should show a latticed canvas sail" % sail_index)
	assert_not_null(_find_node(mill, "Window"), "Mill should have a Window")
	assert_true(_subtree_uses_material(mill, "placeholder_canvas") and _subtree_uses_material(mill, "placeholder_window_glow"), "Mill should show canvas sails and a glowing window")
	assert_true(_subtree_uses_material(mill, "placeholder_roof_red") and _subtree_uses_material(mill, "placeholder_stone_light"), "Mill should show a red cap on a stone tower")
	# Hunting Lodge: antler trophy, drying rack, stretching frame, bow rack, banner and green roof.
	var lodge: Node3D = models[&"building.hunting_lodge"] as Node3D
	for node_name: String in ["AntlerTrophy", "DryingRack", "StretchingFrame", "BowRack", "RackBowLeft", "RackBowRight", "LodgeBanner", "Window"]:
		assert_not_null(_find_node(lodge, node_name), "Hunting Lodge should have %s" % node_name)
	assert_true(_subtree_uses_material(lodge, "placeholder_roof_green") and _subtree_uses_material(lodge, "placeholder_moss") and _subtree_uses_material(lodge, "placeholder_log_end"), "Hunting Lodge should read as a mossy log lodge with a green roof")
	assert_true(_subtree_uses_material(lodge, "placeholder_deer_coat") and _subtree_uses_material(lodge, "placeholder_fur"), "Hunting Lodge should show pelts and antler trophies")
	# Grand Armory: slate-roofed stone hall with gate banner, gable swords and weapon rack.
	var armory: Node3D = models[&"building.grand_armory"] as Node3D
	for node_name: String in ["ArmoryGateBanner", "GableSwordLeft", "GableSwordRight", "WeaponRack"]:
		assert_not_null(_find_node(armory, node_name), "Grand Armory should have %s" % node_name)
	var weapon_rack: Node = _find_node(armory, "WeaponRack")
	if weapon_rack != null:
		assert_true(_mesh_instances(weapon_rack).size() >= 12, "WeaponRack should show racks of arms and armor")
	assert_true(_subtree_uses_material(armory, "placeholder_roof_slate") and _subtree_uses_material(armory, "placeholder_steel_light") and _subtree_uses_material(armory, "placeholder_soot"), "Grand Armory should show slate, polished steel and soot")
	# Monastery: domed stone chapel with lancet windows, path lanterns, purple banners and green gardens.
	var monastery: Node3D = models[&"building.monastery"] as Node3D
	for node_name: String in ["LancetWindow", "PathLantern"]:
		assert_not_null(_find_node(monastery, node_name), "Monastery should have %s" % node_name)
	assert_true(_subtree_uses_material(monastery, "placeholder_stone_light") and _subtree_uses_material(monastery, "placeholder_roof_slate"), "Monastery should be built of pale stone with slate domes")
	assert_true(_subtree_uses_material(monastery, "placeholder_royal_purple") and _subtree_uses_material(monastery, "placeholder_heal_green"), "Monastery should show purple banners and cloister gardens")
	assert_true(_subtree_uses_material(monastery, "placeholder_window_glow") and _subtree_uses_material(monastery, "placeholder_gold_bright"), "Monastery should glow through lancet windows with gold finials")
	# Bazaar: striped awnings, hanging rugs, pavilion lamps and a gold chest.
	var bazaar: Node3D = models[&"building.bazaar"] as Node3D
	for node_name: String in ["PavilionLampLeft", "PavilionLampRight", "AwningLeft", "AwningRight", "LeftBayLamp", "RightBayLamp", "HangingRugA", "HangingRugB", "GoldChest"]:
		assert_not_null(_find_node(bazaar, node_name), "Bazaar should have %s" % node_name)
	assert_true(_subtree_uses_material(bazaar, "placeholder_canvas") and _subtree_uses_material(bazaar, "placeholder_teal") and _subtree_uses_material(bazaar, "placeholder_crimson"), "Bazaar should show colourful canvas awnings")
	assert_true(_subtree_uses_material(bazaar, "placeholder_gold_ore") and _subtree_uses_material(bazaar, "placeholder_plaster"), "Bazaar should show gold wares and plaster walls")
	# Great Wall: crenellated stone barrier with gatehouse, twin banners and braziers.
	var great_wall: Node3D = models[&"building.great_wall"] as Node3D
	for node_name: String in ["WallBannerLeft", "WallBannerRight"]:
		assert_not_null(_find_node(great_wall, node_name), "Great Wall should have %s" % node_name)
	assert_true(_subtree_uses_material(great_wall, "placeholder_stone_light") and _subtree_uses_material(great_wall, "placeholder_stone_dark") and _subtree_uses_material(great_wall, "placeholder_iron_dark"), "Great Wall should read as heavy dressed masonry with iron fittings")
	assert_true(_subtree_uses_material(great_wall, "placeholder_flame_orange") and _subtree_uses_material(great_wall, "placeholder_smoke"), "Great Wall should burn braziers on the rampart")
	# Shipyard: slipway hull frame, boathouse, hoist crane, masthead pennant and water edge.
	var shipyard: Node3D = models[&"building.shipyard"] as Node3D
	for node_name: String in ["ShipFrame", "Boathouse", "Crane", "ShipyardPennant", "YardPennant", "Window"]:
		assert_not_null(_find_node(shipyard, node_name), "Shipyard should have %s" % node_name)
	var ship_frame: Node = _find_node(shipyard, "ShipFrame")
	if ship_frame != null:
		assert_true(_mesh_instances(ship_frame).size() >= 24, "ShipFrame should show keel, ribs and planking")
	var crane: Node = _find_node(shipyard, "Crane")
	if crane != null:
		assert_true(_mesh_instances(crane).size() >= 20, "Crane should show jib, post, winch, rope and hoisted planks")
	assert_true(_subtree_uses_material(shipyard, "placeholder_water_blue") and _subtree_uses_material(shipyard, "placeholder_water_foam") and _subtree_uses_material(shipyard, "placeholder_rope"), "Shipyard should meet water with rope rigging")
	assert_true(_subtree_uses_material(shipyard, "placeholder_roof_slate") and _subtree_uses_material(shipyard, "placeholder_plank_light"), "Shipyard boathouse should show slate roof and pale planking")
	for key: StringName in models.keys():
		(models[key] as Node3D).free()


func test_priest_model_has_readable_cleric_features() -> void:
	var priest: Node3D = PlaceholderModelFactory.build_character_model(&"unit.priest")
	assert_not_null(priest, "unit.priest should build")
	if priest == null:
		return
	for node_name: String in ["PriestCloak", "PrayerBook", "PriestStaff", "SunDisc"]:
		assert_not_null(_find_node(priest, node_name), "Priest should have %s" % node_name)
	assert_true(_subtree_uses_material(priest, "placeholder_ivory") and _subtree_uses_material(priest, "placeholder_gold") and _subtree_uses_material(priest, "placeholder_gold_bright"), "Priest should wear an ivory-and-gold hooded cloak")
	assert_true(_subtree_uses_material(priest, "placeholder_holy_glow") and _subtree_uses_material(priest, "placeholder_sun_orange"), "Priest staff should bear a glowing sun-disc emblem")
	assert_true(_subtree_uses_material(priest, "placeholder_team_blue") and _subtree_uses_material(priest, "placeholder_team_blue_dark"), "Priest should show team-blue sash, trim and cloak fold")
	var book: Node = _find_node(priest, "PrayerBook")
	if book != null:
		assert_true(_mesh_instances(book).size() >= 8, "PrayerBook should show covers, pages, clasp and ribbon")
	var staff: Node = _find_node(priest, "PriestStaff")
	if staff != null:
		assert_true(_mesh_instances(staff).size() >= 20, "PriestStaff should show shaft, collars, ring and sun-disc rays")
	var bounds: AABB = _model_aabb(priest)
	assert_true(bounds.position.y > -0.05 and bounds.position.y < 0.05, "Priest should rest on y=0")
	# Distinct cleric silhouette: mitre and belt book, no Luminarch halo or heavy shield.
	assert_null(_find_node(priest, "Halo"), "Priest must not reuse the Luminarch halo")
	assert_null(_find_node(priest, "TowerShield"), "Priest must not read as a shield-bearing Templar or Ironbreaker")
	priest.free()


func test_nation_units_have_readable_silhouette_features() -> void:
	var models: Dictionary = {}
	for key: StringName in EXPECTED_NATION_UNIT_KEYS:
		var built: Node3D = PlaceholderModelFactory.build_character_model(key)
		assert_not_null(built, "nation unit %s" % String(key))
		if built != null:
			models[key] = built
	assert_eq(models.size(), 8, "all eight nation units should build")
	if models.size() != 8:
		for key: StringName in models.keys():
			(models[key] as Node3D).free()
		return
	for key: StringName in models.keys():
		assert_true(_subtree_uses_material(models[key] as Node3D, "placeholder_team_blue") or _subtree_uses_material(models[key] as Node3D, "placeholder_team_blue_light") or _subtree_uses_material(models[key] as Node3D, "placeholder_team_blue_dark"), "%s should show team-blue accents" % String(key))
	# Dawnblade: ivory-and-gold shield fighter with kite shield, sun sword and plume.
	var dawnblade: Node3D = models[&"unit.dawnblade"] as Node3D
	for node_name: String in ["DawnShield", "DawnSword", "SunCape"]:
		assert_not_null(_find_node(dawnblade, node_name), "Dawnblade should have %s" % node_name)
	assert_true(_subtree_uses_material(dawnblade, "placeholder_ivory") and _subtree_uses_material(dawnblade, "placeholder_gold_bright") and _subtree_uses_material(dawnblade, "placeholder_team_blue"), "Dawnblade should combine ivory, gold and team blue")
	# Luminarch: white-robed mage-priest with halo, holy orb staff and blue stole.
	var luminarch: Node3D = models[&"unit.luminarch"] as Node3D
	for node_name: String in ["Halo", "LuminarchStaff"]:
		assert_not_null(_find_node(luminarch, node_name), "Luminarch should have %s" % node_name)
	assert_true(_subtree_uses_material(luminarch, "placeholder_holy_glow") and _subtree_uses_material(luminarch, "placeholder_cloth_white") and _subtree_uses_material(luminarch, "placeholder_gold_bright"), "Luminarch should glow white and gold")
	# Ironbreaker: bulky tower shield plus ember-cored forge mace.
	var ironbreaker: Node3D = models[&"unit.ironbreaker"] as Node3D
	for node_name: String in ["TowerShield", "ForgeMace"]:
		assert_not_null(_find_node(ironbreaker, node_name), "Ironbreaker should have %s" % node_name)
	assert_true(_subtree_uses_material(ironbreaker, "placeholder_steel_dark") and _subtree_uses_material(ironbreaker, "placeholder_ember_glow") and _subtree_uses_material(ironbreaker, "placeholder_ember_red"), "Ironbreaker should pair dark steel with ember glow")
	# Runebreaker: dark plate, rune chest and great hammer with glowing runes.
	var runebreaker: Node3D = models[&"unit.runebreaker"] as Node3D
	for node_name: String in ["RuneChest", "GreatHammer", "HammerRunes", "RuneCape"]:
		assert_not_null(_find_node(runebreaker, node_name), "Runebreaker should have %s" % node_name)
	assert_true(_subtree_uses_material(runebreaker, "placeholder_steel_black") and _subtree_uses_material(runebreaker, "placeholder_rune_glow") and _subtree_uses_material(runebreaker, "placeholder_bone"), "Runebreaker should show dark steel, rune glow and bone horns")
	# Thornstalker: hooded leaf-cloaked archer with thorn bow and quiver.
	var thornstalker: Node3D = models[&"unit.thornstalker"] as Node3D
	for node_name: String in ["LeafCloak", "ThornBow", "Hood", "Quiver"]:
		assert_not_null(_find_node(thornstalker, node_name), "Thornstalker should have %s" % node_name)
	assert_true(_subtree_uses_material(thornstalker, "placeholder_leaf_cloak") and _subtree_uses_material(thornstalker, "placeholder_moss") and _subtree_uses_material(thornstalker, "placeholder_amber"), "Thornstalker should combine moss, leaf cloak and amber")
	# Stagrider: antlered stag mount with spear-armed green rider.
	var stagrider: Node3D = models[&"unit.stagrider"] as Node3D
	for node_name: String in ["Antlers", "StagCape", "StagSpear"]:
		assert_not_null(_find_node(stagrider, node_name), "Stagrider should have %s" % node_name)
	assert_true(_subtree_uses_material(stagrider, "placeholder_stag_brown") and _subtree_uses_material(stagrider, "placeholder_bone") and _subtree_uses_material(stagrider, "placeholder_amber"), "Stagrider should pair a brown stag with bone antlers")
	# Dune Lancer: light horse, cloth wraps, buckler and long pennoned lance.
	var dune_lancer: Node3D = models[&"unit.dune_lancer"] as Node3D
	for node_name: String in ["ClothWraps", "DuneBuckler", "DuneLance"]:
		assert_not_null(_find_node(dune_lancer, node_name), "Dune Lancer should have %s" % node_name)
	assert_true(_subtree_uses_material(dune_lancer, "placeholder_sand") and _subtree_uses_material(dune_lancer, "placeholder_deep_teal") and _subtree_uses_material(dune_lancer, "placeholder_cloth_cream"), "Dune Lancer should wrap sand and teal cloth")
	# Sandcaller: desert robe and sun-disc staff with orbiting sun motes.
	var sandcaller: Node3D = models[&"unit.sandcaller"] as Node3D
	for node_name: String in ["SunStaff", "SunDisc"]:
		assert_not_null(_find_node(sandcaller, node_name), "Sandcaller should have %s" % node_name)
	assert_true(_subtree_uses_material(sandcaller, "placeholder_sand") and _subtree_uses_material(sandcaller, "placeholder_sun_orange") and _subtree_uses_material(sandcaller, "placeholder_gold_bright"), "Sandcaller should burn sand and sun orange")
	for key: StringName in models.keys():
		(models[key] as Node3D).free()


func test_nation_buildings_have_readable_silhouette_features() -> void:
	var models: Dictionary = {}
	for key: StringName in EXPECTED_NATION_BUILDING_KEYS:
		var built: Node3D = PlaceholderModelFactory.build_structure_model(key)
		assert_not_null(built, "nation building %s" % String(key))
		if built != null:
			models[key] = built
	assert_eq(models.size(), 4, "all four nation buildings should build")
	if models.size() != 4:
		for key: StringName in models.keys():
			(models[key] as Node3D).free()
		return
	for key: StringName in models.keys():
		assert_true(_subtree_uses_material(models[key] as Node3D, "placeholder_team_blue"), "%s should show team-blue accents" % String(key))
	# Dawnspire Sanctum: stepped plinth, ivory spire, glowing brazier and banners.
	var sanctum: Node3D = models[&"building.dawnspire_sanctum"] as Node3D
	for node_name: String in ["SanctumDoor", "SanctumBanners", "SanctumBrazier"]:
		assert_not_null(_find_node(sanctum, node_name), "Dawnspire Sanctum should have %s" % node_name)
	var brazier: Node = _find_node(sanctum, "SanctumBrazier")
	if brazier != null:
		assert_true(_mesh_instances(brazier).size() >= 12, "SanctumBrazier should show twin pedestal braziers with flames")
	assert_true(_subtree_uses_material(sanctum, "placeholder_ivory") and _subtree_uses_material(sanctum, "placeholder_holy_glow") and _subtree_uses_material(sanctum, "placeholder_flame_yellow"), "Dawnspire Sanctum should be white and gold with glowing fire")
	# Forgehold: stone longhouse with slate roof, smoking chimney, forge mouth and anvil.
	var forgehold: Node3D = models[&"building.forgehold"] as Node3D
	for node_name: String in ["Chimney", "ForgeMouth", "Anvil", "ForgeBanner"]:
		assert_not_null(_find_node(forgehold, node_name), "Forgehold should have %s" % node_name)
	var chimney: Node = _find_node(forgehold, "Chimney")
	if chimney != null:
		assert_true(_mesh_instances(chimney).size() >= 16, "Chimney should stack stone shaft, bands, glow and smoke")
	var forge_mouth: Node = _find_node(forgehold, "ForgeMouth")
	if forge_mouth != null:
		assert_true(_mesh_instances(forge_mouth).size() >= 18, "ForgeMouth should show grate, embers and flames")
	assert_true(_subtree_uses_material(forgehold, "placeholder_roof_slate") and _subtree_uses_material(forgehold, "placeholder_ember_glow") and _subtree_uses_material(forgehold, "placeholder_smoke"), "Forgehold should pair slate, ember glow and smoke")
	# Wardengrove Lodge: log cabin under a layered leaf roof with an antler totem.
	var lodge: Node3D = models[&"building.wardengrove_lodge"] as Node3D
	for node_name: String in ["LeafRoof", "AntlerTotem", "LodgeBanner"]:
		assert_not_null(_find_node(lodge, node_name), "Wardengrove Lodge should have %s" % node_name)
	var leaf_roof: Node = _find_node(lodge, "LeafRoof")
	if leaf_roof != null:
		assert_true(_mesh_instances(leaf_roof).size() >= 22, "LeafRoof should layer leaf tiles over the roof slopes")
	var totem: Node = _find_node(lodge, "AntlerTotem")
	if totem != null:
		assert_true(_mesh_instances(totem).size() >= 24, "AntlerTotem should show carved post, stag skull and branching antlers")
	assert_true(_subtree_uses_material(lodge, "placeholder_leaf_cloak") and _subtree_uses_material(lodge, "placeholder_moss") and _subtree_uses_material(lodge, "placeholder_bone") and _subtree_uses_material(lodge, "placeholder_amber"), "Wardengrove Lodge should blend moss, leaf green, bone antlers and amber")
	# Caravanserai: sandstone inn, ribbed teal dome, minaret, striped awning and lanterns.
	var caravanserai: Node3D = models[&"building.caravanserai"] as Node3D
	for node_name: String in ["InnDoor", "StripedAwning", "CourtyardLanterns", "InnBanner"]:
		assert_not_null(_find_node(caravanserai, node_name), "Caravanserai should have %s" % node_name)
	var awning: Node = _find_node(caravanserai, "StripedAwning")
	if awning != null:
		assert_true(_mesh_instances(awning).size() >= 28, "StripedAwning should show posts, beams and striped canvas")
	assert_true(_subtree_uses_material(caravanserai, "placeholder_sand") and _subtree_uses_material(caravanserai, "placeholder_deep_teal") and _subtree_uses_material(caravanserai, "placeholder_canvas"), "Caravanserai should pair sandstone with a teal-and-canvas awning")
	assert_true(_subtree_uses_material(caravanserai, "placeholder_roof_teal") and _subtree_uses_material(caravanserai, "placeholder_window_glow") and _subtree_uses_material(caravanserai, "placeholder_gold_bright"), "Caravanserai should show a teal dome, glowing lanterns and gold finials")
	for key: StringName in models.keys():
		(models[key] as Node3D).free()


func test_fortification_models_have_readable_silhouette_features() -> void:
	var models: Dictionary = {}
	for key: StringName in EXPECTED_FORTIFICATION_KEYS:
		var built: Node3D = PlaceholderModelFactory.build_structure_model(key)
		assert_not_null(built, "fortification model %s" % String(key))
		if built != null:
			models[key] = built
	assert_eq(models.size(), 5, "all five fortification models should build")
	if models.size() != 5:
		for key: StringName in models.keys():
			(models[key] as Node3D).free()
		return
	# Every fortification shows team-blue identity accents.
	for key: StringName in models.keys():
		assert_true(_subtree_uses_material(models[key] as Node3D, "placeholder_team_blue"), "%s should show team-blue accents" % String(key))
	# Wooden Wall: palisade stakes (bark/wood/log ends) with no stonework.
	var wooden_wall: Node3D = models[&"building.wooden_wall"] as Node3D
	assert_true(_subtree_uses_material(wooden_wall, "placeholder_bark"), "Wooden Wall should show rough bark logs")
	assert_true(_subtree_uses_material(wooden_wall, "placeholder_log_end"), "Wooden Wall should show sharpened log ends")
	assert_false(_subtree_uses_material(wooden_wall, "placeholder_stone_light") or _subtree_uses_material(wooden_wall, "placeholder_stone"), "Wooden Wall should not use stone materials")
	# Stone Wall: masonry blocks and arrow slit, no timber palisade.
	var stone_wall: Node3D = models[&"building.stone_wall"] as Node3D
	assert_true(_subtree_uses_material(stone_wall, "placeholder_stone_light") and _subtree_uses_material(stone_wall, "placeholder_stone_dark"), "Stone Wall should read as dressed masonry")
	assert_true(_subtree_uses_material(stone_wall, "placeholder_iron_dark"), "Stone Wall should show an arrow slit")
	assert_false(_subtree_uses_material(stone_wall, "placeholder_bark"), "Stone Wall should not reuse the wooden palisade logs")
	# Reinforced Wall: stone core, iron bands/braces and braziers.
	var reinforced_wall: Node3D = models[&"building.reinforced_wall"] as Node3D
	assert_true(_subtree_uses_material(reinforced_wall, "placeholder_stone_light") and _subtree_uses_material(reinforced_wall, "placeholder_iron_dark"), "Reinforced Wall should be stone reinforced with iron")
	assert_true(_subtree_uses_material(reinforced_wall, "placeholder_flame_orange"), "Reinforced Wall should carry braziers")
	assert_true(PlaceholderModelFactory.count_meshes(reinforced_wall) > PlaceholderModelFactory.count_meshes(stone_wall), "Reinforced Wall should be the heaviest wall build")
	# Guard Tower: stone shaft, arrow slits, battlements and a team banner.
	var guard_tower: Node3D = models[&"building.guard_tower"] as Node3D
	var guard_banner: Node = _find_node(guard_tower, "Banner")
	assert_not_null(guard_banner, "Guard Tower should fly a Banner")
	if guard_banner != null:
		assert_true(_subtree_uses_material(guard_banner, "placeholder_team_blue"), "Guard Tower banner should be team blue")
	assert_true(_subtree_uses_material(guard_tower, "placeholder_stone_light") and _subtree_uses_material(guard_tower, "placeholder_stone"), "Guard Tower should be built of stone")
	assert_true(_subtree_uses_material(guard_tower, "placeholder_iron_dark"), "Guard Tower should show arrow slits")
	assert_true(_subtree_uses_material(guard_tower, "placeholder_gold"), "Guard Tower banner should have a gold finial")
	assert_true(PlaceholderModelFactory.count_meshes(guard_tower) >= 24, "Guard Tower should show a ring of battlements and slits")
	# Ballista Tower: tallest tower with a roofed deck and a mounted ballista silhouette.
	var ballista_tower: Node3D = models[&"building.ballista_tower"] as Node3D
	var mounted_ballista: Node = _find_node(ballista_tower, "MountedBallista")
	assert_not_null(mounted_ballista, "Ballista Tower should mount a MountedBallista on its deck")
	if mounted_ballista != null:
		assert_true(_mesh_instances(mounted_ballista).size() >= 10, "Mounted ballista should have frame, bow arms, string, torsion bundles, winch, bolt and team panels")
		assert_true(_subtree_uses_material(mounted_ballista, "placeholder_cloth_cream"), "Mounted ballista should show its bowstring")
		assert_true(_subtree_uses_material(mounted_ballista, "placeholder_steel_light"), "Mounted ballista should show a steel bolt head")
	assert_not_null(_find_node(ballista_tower, "Banner"), "Ballista Tower should fly a Banner")
	assert_true(_subtree_uses_material(ballista_tower, "placeholder_wood_light"), "Ballista Tower deck should show timber rails")
	for key: StringName in models.keys():
		(models[key] as Node3D).free()


func test_frontier_buildings_and_resources_have_readable_features() -> void:
	var models: Dictionary = {}
	for key: StringName in EXPECTED_NEW_BUILDING_KEYS + EXPECTED_NEW_RESOURCE_KEYS:
		var built: Node3D = PlaceholderModelFactory.build_structure_model(key)
		assert_not_null(built, "frontier model %s" % String(key))
		if built != null:
			models[key] = built
	assert_eq(models.size(), 12, "all seven frontier buildings and five resources should build")
	if models.size() != 12:
		for key: StringName in models.keys():
			(models[key] as Node3D).free()
		return
	for key: StringName in models.keys():
		if key == &"resource.fish":
			assert_false(_subtree_uses_material(models[key] as Node3D, "placeholder_team_blue"), "fish-only model carries no team-blue base marker")
			continue
		assert_true(_subtree_uses_material(models[key] as Node3D, "placeholder_team_blue"), "%s should show team-blue accents" % String(key))
	# Market: striped awning, coin chest, brass scale and produce baskets.
	var market: Node3D = models[&"building.market"] as Node3D
	for node_name: String in ["Awning", "CoinChest", "Scale", "Banner"]:
		assert_not_null(_find_node(market, node_name), "Market should have %s" % node_name)
	assert_true(_subtree_uses_material(market, "placeholder_roof_red") and _subtree_uses_material(market, "placeholder_berry_red"), "Market awning and produce should add red accents")
	assert_true(_subtree_uses_material(market, "placeholder_plank_light"), "Market should show plank boardwalk and counter")
	# Tavern: two-storey jetty, warm windows, chimney smoke and hanging mug sign.
	var tavern: Node3D = models[&"building.tavern"] as Node3D
	assert_not_null(_find_node(tavern, "MugSign"), "Tavern should hang a MugSign")
	assert_not_null(_find_node(tavern, "Banner"), "Tavern should fly a Banner")
	assert_true(_subtree_uses_material(tavern, "placeholder_window_glow"), "Tavern windows should glow warmly")
	assert_true(_subtree_uses_material(tavern, "placeholder_smoke") and _subtree_uses_material(tavern, "placeholder_roof_plum"), "Tavern should show chimney smoke and a plum roof")
	assert_true(_subtree_uses_material(tavern, "placeholder_plaster"), "Tavern should read as plastered timber framing")
	# Siege Foundry: glowing furnace mouth, soot chimney, crane and half-built engine.
	var foundry: Node3D = models[&"building.siege_foundry"] as Node3D
	for node_name: String in ["FurnaceGlow", "Crane", "SiegeFrame", "SiegeWheel", "Anvil", "Pennant"]:
		assert_not_null(_find_node(foundry, node_name), "Siege Foundry should have %s" % node_name)
	assert_true(_subtree_uses_material(foundry, "placeholder_flame_orange") and _subtree_uses_material(foundry, "placeholder_ember_red"), "Siege Foundry furnace should glow")
	assert_true(_subtree_uses_material(foundry, "placeholder_roof_rust") and _subtree_uses_material(foundry, "placeholder_soot"), "Siege Foundry should show rusted iron and soot")
	# Command Post: crossed swords emblem, flanking banners, notice board, braziers and stairs.
	var command_post: Node3D = models[&"building.command_post"] as Node3D
	for node_name: String in ["CrossedSwords", "NoticeBoard", "ArmorRack", "BannerLeft", "BannerRight"]:
		assert_not_null(_find_node(command_post, node_name), "Command Post should have %s" % node_name)
	assert_true(_subtree_uses_material(command_post, "placeholder_steel_light") and _subtree_uses_material(command_post, "placeholder_flame_orange"), "Command Post should show crossed steel and braziers")
	assert_true(_subtree_uses_material(command_post, "placeholder_roof_slate"), "Command Post should have a slate roof")
	# University: columned portico, glowing arched windows, observatory dome and telescope.
	var university: Node3D = models[&"building.university"] as Node3D
	for node_name: String in ["PedimentStar", "Telescope", "Astrolabe", "GableStar", "Books"]:
		assert_not_null(_find_node(university, node_name), "University should have %s" % node_name)
	assert_true(_subtree_uses_material(university, "placeholder_window_glow"), "University windows should glow")
	assert_true(_subtree_uses_material(university, "placeholder_roof_teal") and _subtree_uses_material(university, "placeholder_royal_purple"), "University should show a teal dome and royal-purple books")
	# Grand Bastion: tiered keep, twin brass ballistas, banners and glowing spire window.
	var bastion: Node3D = models[&"building.grand_bastion"] as Node3D
	assert_not_null(_find_node(bastion, "BannerLeft") and _find_node(bastion, "BannerRight"), "Grand Bastion should fly flanking banners")
	assert_not_null(_find_node(bastion, "BrassBallistaLeft"), "Grand Bastion should mount a left BrassBallista")
	assert_not_null(_find_node(bastion, "BrassBallistaRight"), "Grand Bastion should mount a right BrassBallista")
	assert_true(_subtree_uses_material(bastion, "placeholder_bronze") and _subtree_uses_material(bastion, "placeholder_window_glow"), "Grand Bastion should show bronze ballistas and a glowing spire window")
	assert_true(_subtree_uses_material(bastion, "placeholder_roof_slate") and _subtree_uses_material(bastion, "placeholder_gold_bright"), "Grand Bastion should show slate caps and gold finials")
	# Dock: shore boathouse, planked pier on piles, hoist crane, nets and fish catch.
	var dock: Node3D = models[&"building.dock"] as Node3D
	for node_name: String in ["Crane", "Nets", "Banner", "PierBanner"]:
		assert_not_null(_find_node(dock, node_name), "Dock should have %s" % node_name)
	assert_true(_subtree_uses_material(dock, "placeholder_rope") and _subtree_uses_material(dock, "placeholder_fish_blue"), "Dock should show rope nets and fish-blue catch")
	assert_true(_subtree_uses_material(dock, "placeholder_roof_teal") and _subtree_uses_material(dock, "placeholder_plank_light"), "Dock boathouse should show a teal roof and pale planks")
	# Berry Bush: leafy lobes, red and purple berries, white blossoms and a woven basket.
	var berry: Node3D = models[&"resource.berry"] as Node3D
	assert_not_null(_find_node(berry, "Basket"), "Berry Bush should sit beside a Basket")
	assert_true(_subtree_uses_material(berry, "placeholder_berry_red") and _subtree_uses_material(berry, "placeholder_royal_purple"), "Berry Bush should show red and purple berries")
	assert_true(_subtree_uses_material(berry, "placeholder_leaf_green") and _subtree_uses_material(berry, "placeholder_cloth_white"), "Berry Bush should show green leaves and white blossoms")
	# Sheep: one fluffy white ewe with dark face, curled horns and team collar;
	# the model must not include a lamb beside it.
	var sheep: Node3D = models[&"resource.sheep"] as Node3D
	assert_null(_find_node(sheep, "Lamb"), "Sheep model is a single sheep with no Lamb group")
	assert_null(_find_node(sheep, "LambBody"), "Sheep model has no lamb body")
	assert_true(_subtree_uses_material(sheep, "placeholder_cloth_white") and _subtree_uses_material(sheep, "placeholder_cloth_cream"), "Sheep should read as fluffy wool")
	assert_true(_subtree_uses_material(sheep, "placeholder_horse_dark") and _subtree_uses_material(sheep, "placeholder_bone"), "Sheep should show dark faces and bone horns")
	assert_true(PlaceholderModelFactory.count_meshes(sheep) >= 20, "Sheep should include detailed single-ewe geometry")
	# Deer: coat body, pale belly, branching bone antlers and white tail tuft.
	var deer: Node3D = models[&"resource.deer"] as Node3D
	assert_true(_subtree_uses_material(deer, "placeholder_deer_coat") and _subtree_uses_material(deer, "placeholder_bone"), "Deer should show deer_coat and bone antlers")
	assert_true(_subtree_uses_material(deer, "placeholder_cloth_cream") and _subtree_uses_material(deer, "placeholder_cloth_white"), "Deer should show pale belly and white tail tuft")
	# Wild Boar: bristling ridge, tusks, red eyes and a mud wallow.
	var boar: Node3D = models[&"resource.boar"] as Node3D
	assert_true(_subtree_uses_material(boar, "placeholder_boar_dark") and _subtree_uses_material(boar, "placeholder_hair_dark"), "Wild Boar should show dark bristly hide")
	assert_true(_subtree_uses_material(boar, "placeholder_cloth_white") and _subtree_uses_material(boar, "placeholder_ember_red"), "Wild Boar should show pale tusks and red eyes")
	assert_true(_subtree_uses_material(boar, "placeholder_cloth_brown") and _subtree_uses_material(boar, "placeholder_water_light"), "Wild Boar should stand beside a muddy wallow")
	# Fish Shoal: only the circling school of five tapered fish with forked
	# tails and fins — no base water disc, reeds, lilies, pebbles, ripples or
	# splash dressing.
	var fish: Node3D = models[&"resource.fish"] as Node3D
	assert_not_null(_find_node(fish, "Fish0") and _find_node(fish, "Fish1") and _find_node(fish, "Fish2"), "Fish Shoal should show three fish")
	assert_not_null(_find_node(fish, "Fish3") and _find_node(fish, "Fish4"), "Fish Shoal should complete the five-fish school")
	for fish_index: int in range(5):
		var fish_group: Node = _find_node(fish, "Fish%d" % fish_index)
		assert_not_null(fish_group, "Fish%d group exists" % fish_index)
		if fish_group != null:
			assert_not_null(_find_node(fish_group, "Tail"), "Fish%d should have a forked Tail pivot" % fish_index)
			assert_not_null(_find_node(fish_group, "DorsalFin"), "Fish%d should have a dorsal fin" % fish_index)
			assert_not_null(_find_node(fish_group, "PectoralFinL") and _find_node(fish_group, "PectoralFinR"), "Fish%d should have paired pectoral fins" % fish_index)
	for banned_node: String in ["Ripples", "Ripple0", "Splash0", "Lilies", "Reeds", "Pebbles"]:
		assert_null(_find_node(fish, banned_node), "Fish Shoal should have no %s base/dressing" % banned_node)
	assert_false(_subtree_uses_material(fish, "placeholder_water_blue"), "Fish Shoal should have no water base disc")
	assert_false(_subtree_uses_material(fish, "placeholder_water_foam"), "Fish Shoal should have no foam or splash dressing")
	assert_true(_subtree_uses_material(fish, "placeholder_fish_blue") and _subtree_uses_material(fish, "placeholder_steel_light"), "Fish Shoal should show blue and silver fish")
	assert_true(_subtree_uses_material(fish, "placeholder_gold_bright") and _subtree_uses_material(fish, "placeholder_cloth_cream"), "Fish Shoal should show varied gold scales and pale bellies")
	assert_true(PlaceholderModelFactory.count_meshes(fish) >= 60, "Fish Shoal should carry five detailed fish")
	for key: StringName in models.keys():
		(models[key] as Node3D).free()


func test_forest_models_have_readable_tree_and_stump_features() -> void:
	var models: Dictionary = {}
	var signatures: Dictionary = {}
	for key: StringName in EXPECTED_FOREST_KEYS:
		var built: Node3D = PlaceholderModelFactory.build_structure_model(key)
		assert_not_null(built, "forest model %s" % String(key))
		if built != null:
			models[key] = built
	assert_eq(models.size(), 5, "all four tree species and the stump should build")
	if models.size() != 5:
		for key: StringName in models.keys():
			(models[key] as Node3D).free()
		return
	for key: StringName in models.keys():
		var tree: Node3D = models[key] as Node3D
		assert_false(_subtree_uses_material(tree, "placeholder_team_blue"), "%s should carry no team-blue trunk ribbon" % String(key))
		assert_true(_subtree_uses_material(tree, "placeholder_cut_wood") and _subtree_uses_material(tree, "placeholder_ring_wood"), "%s should show fresh cut wood and growth rings" % String(key))
		assert_null(_find_node(tree, "Ribbon"), "%s should have no Ribbon node" % String(key))
		assert_null(_find_node(tree, "RibbonRemnant"), "%s should have no RibbonRemnant node" % String(key))
		var tori: Array[MeshInstance3D] = []
		for mesh: MeshInstance3D in _mesh_instances(tree):
			if mesh.mesh is TorusMesh:
				tori.append(mesh)
		var chips: Node = _find_node(tree, "Chips")
		assert_not_null(chips, "%s should scatter wood chips at the base" % String(key))
		if key == &"resource.stump":
			assert_not_null(_find_node(tree, "CutScar"), "Stump should show a CutScar")
			assert_eq(tori.size(), 3, "Stump should keep three growth-ring tori on the cut top")
			for ring: MeshInstance3D in tori:
				assert_true(ring.position.y >= 0.49, "Stump growth rings should stay on the cut top surface")
			if chips != null:
				assert_true(_mesh_instances(chips).size() >= 8, "Stump should scatter at least 8 chips")
		else:
			assert_not_null(_find_node(tree, "AxeNotch"), "%s should show a choppable AxeNotch" % String(key))
			assert_not_null(_find_node(tree, "RootFlare"), "%s should flare roots at the trunk base" % String(key))
			assert_eq(tori.size(), 0, "%s should have no torus ring around the trunk" % String(key))
		signatures[String(key)] = "%s|%d|%s" % [tree.name, PlaceholderModelFactory.count_meshes(tree), _material_signature(tree)]
	# Distinct species signatures, including against the felled wood resource.
	var wood: Node3D = PlaceholderModelFactory.build_structure_model(&"resource.wood")
	assert_not_null(wood, "resource.wood builds")
	if wood != null:
		signatures["resource.wood"] = "%s|%d|%s" % [wood.name, PlaceholderModelFactory.count_meshes(wood), _material_signature(wood)]
		wood.free()
	var seen: Dictionary = {}
	for sig_key: String in signatures.keys():
		var sig: String = signatures[sig_key]
		assert_false(seen.has(sig), "%s duplicates the silhouette of %s" % [sig_key, str(seen.get(sig, ""))])
		seen[sig] = sig_key
	assert_eq(seen.size(), 6, "four trees, the stump and the wood resource must all read differently")
	# Pine: tiered dark-needle boughs in a narrow conical silhouette.
	var pine: Node3D = models[&"resource.tree_pine"] as Node3D
	var boughs: Node = _find_node(pine, "BoughTiers")
	assert_not_null(boughs, "Pine Tree should stack BoughTiers")
	if boughs != null:
		assert_true(_mesh_instances(boughs).size() >= 20, "Pine Tree should layer many bough tiers")
	assert_true(_subtree_uses_material(pine, "placeholder_pine_leaf") and _subtree_uses_material(pine, "placeholder_pine_leaf_dark") and _subtree_uses_material(pine, "placeholder_pine_leaf_light"), "Pine Tree should use layered pine needle greens")
	# Oak: broad rounded crown of layered oak leaves.
	var oak: Node3D = models[&"resource.tree_oak"] as Node3D
	var crown: Node = _find_node(oak, "Crown")
	assert_not_null(crown, "Oak Tree should build a Crown")
	if crown != null:
		assert_true(_mesh_instances(crown).size() >= 12, "Oak Tree should build a full crown")
	assert_true(_subtree_uses_material(oak, "placeholder_oak_leaf") and _subtree_uses_material(oak, "placeholder_oak_leaf_dark") and _subtree_uses_material(oak, "placeholder_oak_leaf_light"), "Oak Tree should use layered oak greens")
	var oak_bounds: AABB = _model_aabb(oak)
	assert_true(maxf(oak_bounds.size.x, oak_bounds.size.z) >= 1.5, "Oak Tree crown should spread wide (%.2f)" % maxf(oak_bounds.size.x, oak_bounds.size.z))
	# Birch: white bark with dark flecks and pale leaves.
	var birch: Node3D = models[&"resource.tree_birch"] as Node3D
	assert_true(_subtree_uses_material(birch, "placeholder_birch_bark") and _subtree_uses_material(birch, "placeholder_birch_bark_dark"), "Birch Tree should show white bark with dark flecks")
	assert_true(_subtree_uses_material(birch, "placeholder_birch_leaf") and _subtree_uses_material(birch, "placeholder_birch_leaf_light"), "Birch Tree should show pale birch leaves")
	assert_not_null(_find_node(birch, "Canopy"), "Birch Tree should have a Canopy")
	# Maple: autumn crown mixing orange, red and gold.
	var maple: Node3D = models[&"resource.tree_maple"] as Node3D
	assert_true(_subtree_uses_material(maple, "placeholder_maple_orange") and _subtree_uses_material(maple, "placeholder_maple_red") and _subtree_uses_material(maple, "placeholder_maple_gold"), "Maple Tree should mix orange, red and gold autumn leaves")
	var autumn: Node = _find_node(maple, "AutumnCrown")
	assert_not_null(autumn, "Maple Tree should build an AutumnCrown")
	if autumn != null:
		assert_true(_mesh_instances(autumn).size() >= 10, "Maple Tree should layer a full autumn crown")
	# Stump: cut rings, moss and an axe scar at ankle height.
	var stump: Node3D = models[&"resource.stump"] as Node3D
	var stump_height: float = _model_aabb(stump).size.y
	assert_true(stump_height >= 0.45 and stump_height <= 0.6, "Stump height %.2f should be 0.45-0.6 m" % stump_height)
	assert_true(_subtree_uses_material(stump, "placeholder_log_end") and _subtree_uses_material(stump, "placeholder_moss"), "Stump should show cut log end and moss")
	for key: StringName in models.keys():
		(models[key] as Node3D).free()


func test_worker_model_reads_as_camp_labourer() -> void:
	var worker: Node3D = PlaceholderModelFactory.build_model(&"unit.worker")
	assert_not_null(worker, "unit.worker should build")
	if worker == null:
		return
	assert_eq(worker.name, "WorkerUnitModel")
	var bounds: AABB = _model_aabb(worker)
	assert_true(bounds.size.y >= 1.8 and bounds.size.y <= 2.2, "worker height %.2f should be human scale" % bounds.size.y)
	var node_names: Array[String] = []
	for node: Node in _iter_nodes(worker):
		node_names.append(String(node.name))
	assert_true(node_names.has("FellingAxe"), "worker carries a felling axe")
	assert_true(node_names.has("ArmLeft") and node_names.has("ArmRight"), "worker uses shared arm pivots")
	var worker_meshes: int = PlaceholderModelFactory.count_meshes(worker)
	var worker_materials: String = _material_signature(worker)
	worker.free()
	var militia: Node3D = PlaceholderModelFactory.build_model(&"unit.militia")
	assert_not_null(militia)
	if militia != null:
		assert_true(PlaceholderModelFactory.count_meshes(militia) != worker_meshes or _material_signature(militia) != worker_materials,
			"worker silhouette must differ from militia")
		militia.free()


func test_models_free_cleanly_and_share_cached_palette_materials() -> void:
	var models: Array[Node3D] = []
	var model_refs: Array[WeakRef] = []
	var mesh_refs: Array[WeakRef] = []
	for key: StringName in PlaceholderModelFactory.get_all_keys():
		var model: Node3D = PlaceholderModelFactory.build_model(key)
		if model == null:
			continue
		models.append(model)
		model_refs.append(weakref(model))
		var meshes: Array[MeshInstance3D] = _mesh_instances(model)
		if not meshes.is_empty():
			mesh_refs.append(weakref(meshes[0]))
		assert_eq(model.get_parent(), null, "%s root starts unparented" % String(key))
	for model: Node3D in models:
		model.free()
	for index: int in range(model_refs.size()):
		assert_null(model_refs[index].get_ref(), "model %d should be freed" % index)
	for index: int in range(mesh_refs.size()):
		assert_null(mesh_refs[index].get_ref(), "mesh child %d should be freed" % index)

	# Palette materials are cached and shared across models.
	var gold: StandardMaterial3D = PlaceholderPalette.material(&"gold")
	assert_eq(gold, PlaceholderPalette.material(&"gold"), "palette should return the cached material")
	var cached_before: int = PlaceholderPalette.cached_material_count()
	var knight: Node3D = PlaceholderModelFactory.build_character_model(&"hero.knight")
	var barracks: Node3D = PlaceholderModelFactory.build_structure_model(&"building.barracks")
	assert_true(_uses_material(knight, gold), "knight should reuse the shared gold material")
	assert_true(_uses_material(barracks, gold), "barracks should reuse the shared gold material")
	assert_eq(PlaceholderPalette.cached_material_count(), cached_before, "building known models must not create new materials")
	knight.free()
	barracks.free()

	# Every material used across the whole 126-model library must be declared in the palette.
	var rebuilt: Array[Node3D] = []
	for key: StringName in PlaceholderModelFactory.get_all_keys():
		var model: Node3D = PlaceholderModelFactory.build_model(key)
		assert_not_null(model, "rebuild %s" % String(key))
		if model == null:
			continue
		rebuilt.append(model)
		for mesh: MeshInstance3D in _mesh_instances(model):
			var res_name: String = String(mesh.material_override.resource_name)
			assert_true(res_name.begins_with("placeholder_"), "%s material %s should come from PlaceholderPalette" % [String(key), res_name])
			assert_true(PlaceholderPalette.has_material(StringName(res_name.trim_prefix("placeholder_"))), "%s uses undeclared palette material %s" % [String(key), res_name])
	assert_eq(PlaceholderPalette.cached_material_count(), cached_before, "all 126 models share the cached palette without adding materials after first use")
	for model: Node3D in rebuilt:
		model.free()


func test_new_models_support_team_color_recolor() -> void:
	var palette_blue_before: Color = PlaceholderPalette.material(&"team_blue").albedo_color
	var palette_dark_before: Color = PlaceholderPalette.material(&"team_blue_dark").albedo_color
	var palette_light_before: Color = PlaceholderPalette.material(&"team_blue_light").albedo_color
	var checked: int = 0
	for key: StringName in EXPECTED_NEW_MODEL_KEYS:
		var model: Node3D = PlaceholderModelFactory.build_model(key)
		assert_not_null(model, "new model %s builds" % String(key))
		if model == null:
			continue
		checked += 1
		if EXPECTED_FOREST_KEYS.has(key):
			var forest_accents: int = 0
			for mesh: MeshInstance3D in _mesh_instances(model):
				var forest_mat: String = String(mesh.material_override.resource_name)
				assert_true(PlaceholderPalette.has_material(StringName(forest_mat.trim_prefix("placeholder_"))), "%s uses declared palette material %s" % [String(key), forest_mat])
				if forest_mat.begins_with("placeholder_team_blue"):
					forest_accents += 1
			assert_eq(forest_accents, 0, "%s should stay neutral with no team-blue trunk ribbon" % String(key))
			model.free()
			continue
		var accents: int = 0
		for mesh: MeshInstance3D in _mesh_instances(model):
			var res_name: String = String(mesh.material_override.resource_name)
			assert_true(PlaceholderPalette.has_material(StringName(res_name.trim_prefix("placeholder_"))), "%s uses declared palette material %s" % [String(key), res_name])
			if res_name == "placeholder_team_blue" or res_name == "placeholder_team_blue_dark" or res_name == "placeholder_team_blue_light":
				accents += 1
		if key == &"resource.fish":
			assert_eq(accents, 0, "fish-only model has no team-blue base marker")
			model.free()
			continue
		assert_greater(float(accents), 0.0, "%s should carry team-blue palette accents" % String(key))
		var recolored: int = TeamColorApplier.apply_to_model(model, TeamColors.ENEMY_COLOR, 0.65)
		assert_eq(recolored, accents, "%s should recolor every team-blue accent mesh" % String(key))
		assert_eq(TeamColorApplier.get_recolored_mesh_count(model), accents, "%s tinted mesh count" % String(key))
		var tinted_found: bool = false
		for mesh: MeshInstance3D in _mesh_instances(model):
			var mat: StandardMaterial3D = mesh.material_override as StandardMaterial3D
			if mat != null and mat.resource_name.begins_with(TeamColorApplier.TINT_PREFIX):
				tinted_found = true
				assert_true(mat.albedo_color.r > mat.albedo_color.b, "%s team tint should shift away from blue" % String(key))
		assert_true(tinted_found, "%s should gain tinted team materials" % String(key))
		model.free()
	assert_eq(checked, 83, "all 83 new models (32 earlier + 15 wave-2 units + 8 wave-2 buildings + 5 neutral forest + 8 nation units + 4 nation buildings + 1 priest + 6 ship expansion row + 4 gates) should be checked for team recolor")
	assert_eq(PlaceholderPalette.material(&"team_blue").albedo_color, palette_blue_before, "palette team_blue stays untouched")
	assert_eq(PlaceholderPalette.material(&"team_blue_dark").albedo_color, palette_dark_before, "palette team_blue_dark stays untouched")
	assert_eq(PlaceholderPalette.material(&"team_blue_light").albedo_color, palette_light_before, "palette team_blue_light stays untouched")


func test_gallery_scene_instantiates_with_all_sections_and_models() -> void:
	var packed: PackedScene = load(GALLERY_SCENE_PATH) as PackedScene
	assert_not_null(packed, "content gallery scene should load")
	if packed == null:
		return
	var gallery: Node = packed.instantiate()
	assert_not_null(gallery, "content gallery scene should instantiate")
	if gallery == null:
		return
	assert_true(gallery is ContentGallery, "gallery root should use ContentGallery script")
	add_root_node(gallery)

	# Environment, lights, camera.
	var world_env: WorldEnvironment = _find_first(gallery, "WorldEnvironment") as WorldEnvironment
	assert_not_null(world_env, "WorldEnvironment should exist")
	if world_env != null:
		assert_not_null(world_env.environment, "WorldEnvironment should have an environment")
		if world_env.environment != null:
			assert_eq(world_env.environment.background_mode, Environment.BG_SKY, "environment should use a sky background")
			assert_not_null(world_env.environment.sky, "environment sky")
	var lights: Array[DirectionalLight3D] = []
	for node: Node in _iter_nodes(gallery):
		if node is DirectionalLight3D:
			lights.append(node as DirectionalLight3D)
	assert_greater(float(lights.size()), 0.0, "at least one DirectionalLight3D")
	var camera: Camera3D = _find_first(gallery, "Camera3D") as Camera3D
	assert_not_null(camera, "Camera3D should exist")
	if camera != null:
		assert_true(camera.current, "gallery Camera3D should be current")

	# Section heading Label3D nodes.
	var heading_texts: Array[String] = []
	for node: Node in _iter_nodes(gallery):
		if node is Label3D:
			var label: Label3D = node as Label3D
			if EXPECTED_SECTIONS.has(label.text):
				heading_texts.append(label.text)
	for section: String in EXPECTED_SECTIONS:
		assert_true(heading_texts.has(section), "missing Label3D section heading %s" % section)

	# Every expected exhibit, model and name label.
	var content_gallery: ContentGallery = gallery as ContentGallery
	var found_keys: Array[StringName] = []
	var name_label_texts: Array[String] = []
	for node: Node in _iter_nodes(gallery):
		if node is Label3D and EXPECTED_DISPLAY_NAMES.values().has((node as Label3D).text):
			name_label_texts.append((node as Label3D).text)
	for key: StringName in PlaceholderModelFactory.get_all_keys():
		var exhibit: Node3D = content_gallery.get_exhibit(key)
		assert_not_null(exhibit, "exhibit for %s" % String(key))
		if exhibit == null:
			continue
		found_keys.append(key)
		var model: Node3D = content_gallery.get_model(key)
		assert_not_null(model, "model for %s" % String(key))
		if model != null:
			_assert_valid_model(model, key, true)
			assert_true(model.get_parent() == exhibit, "%s model should live under its exhibit" % String(key))
		assert_eq(String(exhibit.get_meta("model_key", "")), String(key), "exhibit metadata for %s" % String(key))
		var name_label: Label3D = content_gallery.get_name_label(key)
		assert_not_null(name_label, "name label for %s" % String(key))
		if name_label != null:
			assert_eq(name_label.text, String(EXPECTED_DISPLAY_NAMES[key]), "display name for %s" % String(key))
	assert_eq(found_keys.size(), 131, "gallery should contain 131 exhibits")
	assert_eq(ContentGallery.GALLERY_ORDER.size(), 131, "gallery order lists all 131 keys")
	assert_eq(ContentGallery.HERO_ORDER.size(), 4, "gallery hero order lists all 4 heroes")
	assert_eq(ContentGallery.UNIT_ORDER.size(), 58, "gallery unit order lists all 58 land units")
	assert_eq(ContentGallery.SHIP_ORDER.size(), 11, "gallery ship order lists all 11 ships (5 classic + 6 ship expansion row)")
	assert_eq(ContentGallery.BUILDING_ORDER.size(), 40, "gallery building order lists all 40 buildings")
	assert_true(ContentGallery.BUILDING_ORDER.has(&"building.field") and ContentGallery.GALLERY_ORDER.has(&"building.field"), "gallery orders include building.field")
	assert_eq(ContentGallery.RESOURCE_ORDER.size(), 18, "gallery resource order lists all 18 resources (8 nodes + 4 trees + stump + 5 saplings)")
	assert_eq(ContentGallery.SECTION_HEADINGS.size(), 5, "gallery declares all 5 section headings")
	for key: StringName in EXPECTED_EXPANSION_UNIT_KEYS + EXPECTED_ROSTER_UNIT_KEYS + EXPECTED_WAVE2_UNIT_KEYS + EXPECTED_NATION_UNIT_KEYS + EXPECTED_SHARED_UNIT_KEYS:
		assert_true(ContentGallery.UNIT_ORDER.has(key), "gallery UNIT_ORDER includes %s" % String(key))
		assert_true(ContentGallery.GALLERY_ORDER.has(key), "gallery GALLERY_ORDER includes %s" % String(key))
	for key: StringName in EXPECTED_SHIP_KEYS:
		assert_true(ContentGallery.SHIP_ORDER.has(key), "gallery SHIP_ORDER includes %s" % String(key))
		assert_true(ContentGallery.GALLERY_ORDER.has(key), "gallery GALLERY_ORDER includes %s" % String(key))
	for key: StringName in EXPECTED_FORTIFICATION_KEYS + EXPECTED_GATE_KEYS + EXPECTED_NEW_BUILDING_KEYS + EXPECTED_WAVE2_BUILDING_KEYS + EXPECTED_NATION_BUILDING_KEYS:
		assert_true(ContentGallery.BUILDING_ORDER.has(key), "gallery BUILDING_ORDER includes %s" % String(key))
		assert_true(ContentGallery.GALLERY_ORDER.has(key), "gallery GALLERY_ORDER includes %s" % String(key))
	for key: StringName in EXPECTED_NEW_RESOURCE_KEYS + EXPECTED_FOREST_KEYS + EXPECTED_SAPLING_KEYS:
		assert_true(ContentGallery.RESOURCE_ORDER.has(key), "gallery RESOURCE_ORDER includes %s" % String(key))
		assert_true(ContentGallery.GALLERY_ORDER.has(key), "gallery GALLERY_ORDER includes %s" % String(key))
	for key: StringName in PlaceholderModelFactory.get_all_keys():
		assert_true(ContentGallery.GALLERY_ORDER.has(key), "gallery GALLERY_ORDER includes %s" % String(key))
	assert_eq(ContentGallery.GALLERY_ORDER.size(), PlaceholderModelFactory.get_all_keys().size(), "gallery order and model registry must match")
	var gallery_scene_text: String = FileAccess.get_file_as_string(GALLERY_SCENE_PATH)
	assert_true(gallery_scene_text.contains("131 project-owned primitive placeholder models"), "gallery subtitle should state the 131-model count")
	assert_true(EXPECTED_SECTIONS.has(_expected_section(&"resource.tree_pine")) and _expected_section(&"resource.tree_pine") == "RESOURCES", "tree species belong to the RESOURCES section")
	assert_eq(_expected_section(&"resource.stump"), "RESOURCES", "stump belongs to the RESOURCES section")
	for key: StringName in PlaceholderModelFactory.get_all_keys():
		assert_true(name_label_texts.has(String(EXPECTED_DISPLAY_NAMES[key])), "missing Label3D name label for %s" % String(key))
	assert_true(name_label_texts.has("Worker"), "gallery should show the Worker name label")
	# Gallery itself must not add physics bodies or scripts on model nodes.
	for node: Node in _iter_nodes(gallery):
		assert_false(node is CollisionObject3D, "gallery must not contain CollisionObject3D nodes")
		assert_false(node is CollisionShape3D, "gallery must not contain CollisionShape3D nodes")
		if node != gallery:
			assert_null(node.get_script(), "only the gallery root may have a script (%s)" % node.name)
	assert_true(name_label_texts.size() >= 131, "at least 131 name labels expected, got %d" % name_label_texts.size())
	var section_counts: Dictionary = {}
	for key: StringName in PlaceholderModelFactory.get_all_keys():
		var exhibit: Node3D = content_gallery.get_exhibit(key)
		if exhibit != null:
			var sec: String = String(exhibit.get_meta("section", ""))
			section_counts[sec] = int(section_counts.get(sec, 0)) + 1
	assert_eq(int(section_counts.get("HEROES", 0)), 4, "HEROES section should hold 4 heroes")
	assert_eq(int(section_counts.get("UNITS", 0)), 58, "UNITS section should hold 58 land units")
	assert_eq(int(section_counts.get("SHIPS", 0)), 11, "SHIPS section should hold 11 ships")
	assert_eq(int(section_counts.get("BUILDINGS", 0)), 40, "BUILDINGS section should hold 40 buildings")
	assert_eq(int(section_counts.get("RESOURCES", 0)), 18, "RESOURCES section should hold 18 resources")
	assert_eq(ContentGallery.HERO_ORDER.size() + ContentGallery.UNIT_ORDER.size() + ContentGallery.SHIP_ORDER.size() + ContentGallery.BUILDING_ORDER.size() + ContentGallery.RESOURCE_ORDER.size(), 131, "section orders sum to 131 keys")
	# Ship rows: two ships rows (five classic hulls behind, six ship-expansion row hulls in front).
	var layout_rows: Array = content_gallery.get_layout_rows()
	assert_eq(layout_rows.size(), 10, "gallery should lay out 10 rows (4 buildings + 3 units + 2 ships + 1 front)")
	var ship_rows: Array = []
	for row: Dictionary in layout_rows:
		if String(row.get("section", "")) == "SHIPS":
			ship_rows.append(row)
	assert_eq(ship_rows.size(), 2, "ships should be laid out as two rows")
	if ship_rows.size() == 2:
		var back_keys: Array = ship_rows[0]["keys"] as Array
		var front_keys: Array = ship_rows[1]["keys"] as Array
		assert_eq(back_keys.size(), 5, "back ships row should hold 5 classic ships")
		assert_eq(front_keys.size(), 6, "front ships row should hold 6 ship-expansion row ships")
		assert_true(float(ship_rows[0]["z"]) < float(ship_rows[1]["z"]), "second ships row should sit in front of the first")
		for index: int in range(back_keys.size()):
			assert_true(ContentGallery.SHIP_ORDER.has(back_keys[index] as StringName), "back ships row key %s belongs to SHIP_ORDER" % str(back_keys[index]))
		for index: int in range(front_keys.size()):
			assert_true(EXPECTED_SHIP_EXPANSION_KEYS.has(front_keys[index] as StringName), "front ships row key %s belongs to the ship expansion" % str(front_keys[index]))
	assert_eq((layout_rows[layout_rows.size() - 1]["keys"] as Array).size(), 22, "front row holds 4 heroes + 18 resources")


func test_gallery_models_and_labels_fit_1600x900_frame() -> void:
	var packed: PackedScene = load(GALLERY_SCENE_PATH) as PackedScene
	assert_not_null(packed, "content gallery scene should load")
	if packed == null:
		return
	var gallery: ContentGallery = packed.instantiate() as ContentGallery
	assert_not_null(gallery, "gallery should instantiate as ContentGallery")
	if gallery == null:
		return
	add_root_node(gallery)
	var camera: Camera3D = _find_first(gallery, "Camera3D") as Camera3D
	assert_not_null(camera, "Camera3D should exist")
	if camera == null:
		return
	var aspect: float = 1600.0 / 900.0
	var checked_models: int = 0
	for key: StringName in PlaceholderModelFactory.get_all_keys():
		var model: Node3D = gallery.get_model(key)
		if model == null:
			continue
		checked_models += 1
		var bounds: AABB = _global_model_aabb(model)
		for corner_index: int in range(8):
			var corner: Vector3 = bounds.get_endpoint(corner_index)
			var ndc: Vector3 = _project_ndc(camera, corner, aspect)
			assert_greater(ndc.z, camera.near, "%s should be in front of the camera" % String(key))
			assert_true(absf(ndc.x) <= 0.96 and absf(ndc.y) <= 0.96, "%s corner (%.1f, %.1f, %.1f) is outside the 1600x900 frame: ndc=(%.2f, %.2f)" % [String(key), corner.x, corner.y, corner.z, ndc.x, ndc.y])
		var label: Label3D = gallery.get_name_label(key)
		assert_not_null(label, "name label for %s" % String(key))
		if label != null:
			var label_ndc: Vector3 = _project_ndc(camera, label.global_position, aspect)
			assert_greater(label_ndc.z, camera.near, "%s label should be in front of the camera" % String(key))
			assert_true(absf(label_ndc.x) <= 0.96 and absf(label_ndc.y) <= 0.96, "%s label is outside the 1600x900 frame: ndc=(%.2f, %.2f)" % [String(key), label_ndc.x, label_ndc.y])
			assert_true(label.no_depth_test, "%s label should stay readable over geometry" % String(key))
		var exhibit_for_key: Node3D = gallery.get_exhibit(key)
		assert_not_null(exhibit_for_key, "exhibit for %s" % String(key))
		if exhibit_for_key != null:
			assert_eq(String(exhibit_for_key.get_meta("section", "")), _expected_section(key), "section for %s" % String(key))
	assert_eq(checked_models, 131, "all 131 models should be checked for visibility")
	# Name labels and section headings must fit and must not overlap each other.
	var label_rects: Dictionary = {}
	for key: StringName in PlaceholderModelFactory.get_all_keys():
		var name_label: Label3D = gallery.get_name_label(key)
		if name_label != null:
			label_rects[String(key)] = _label_ndc_rect(name_label, camera, aspect)
	for section: String in EXPECTED_SECTIONS:
		var heading: Label3D = gallery.get_heading(section)
		assert_not_null(heading, "heading for %s" % section)
		if heading != null:
			var heading_rect: Rect2 = _label_ndc_rect(heading, camera, aspect)
			label_rects["heading:%s" % section] = heading_rect
			assert_true(absf(heading_rect.position.x) <= 0.96 and absf(heading_rect.end.x) <= 0.96, "%s heading is outside the 1600x900 frame horizontally: x=[%.2f, %.2f]" % [section, heading_rect.position.x, heading_rect.end.x])
			assert_true(absf(heading_rect.position.y) <= 0.96 and absf(heading_rect.end.y) <= 0.96, "%s heading is outside the 1600x900 frame vertically: y=[%.2f, %.2f]" % [section, heading_rect.position.y, heading_rect.end.y])
			# Headings must sit clear of every model sprite and above their own row's labels.
			var heading_center: Vector3 = _project_ndc(camera, heading.global_position, aspect)
			assert_true(heading_center.y > -0.96 and heading_center.y < 0.96, "%s heading should be inside the frame vertically" % section)
	assert_eq(label_rects.size(), 136, "131 name labels plus 5 headings")
	var rect_keys: Array = label_rects.keys()
	for first: int in range(rect_keys.size()):
		var rect_a: Rect2 = label_rects[rect_keys[first]]
		for second: int in range(first + 1, rect_keys.size()):
			var rect_b: Rect2 = label_rects[rect_keys[second]]
			var overlap: Rect2 = rect_a.intersection(rect_b)
			assert_true(overlap.size.x <= 0.0 or overlap.size.y <= 0.0, "labels %s and %s overlap on the 1600x900 frame" % [str(rect_keys[first]), str(rect_keys[second])])
	# No label may overlap any model sprite on the 1600x900 frame (each model's
	# projected AABB is used as a conservative sprite rectangle).
	var model_sprite_rects: Dictionary = {}
	for key: StringName in PlaceholderModelFactory.get_all_keys():
		var model: Node3D = gallery.get_model(key)
		if model == null:
			continue
		var model_bounds: AABB = _global_model_aabb(model)
		var sprite_min := Vector2(9.0, 9.0)
		var sprite_max := Vector2(-9.0, -9.0)
		for corner_index: int in range(8):
			var corner_ndc: Vector3 = _project_ndc(camera, model_bounds.get_endpoint(corner_index), aspect)
			sprite_min.x = minf(sprite_min.x, corner_ndc.x)
			sprite_min.y = minf(sprite_min.y, corner_ndc.y)
			sprite_max.x = maxf(sprite_max.x, corner_ndc.x)
			sprite_max.y = maxf(sprite_max.y, corner_ndc.y)
		model_sprite_rects[key] = Rect2(sprite_min, sprite_max - sprite_min)
	for label_key: String in label_rects:
		var label_rect: Rect2 = label_rects[label_key]
		for key: StringName in PlaceholderModelFactory.get_all_keys():
			if not model_sprite_rects.has(key):
				continue
			var sprite_rect: Rect2 = model_sprite_rects[key]
			var sprite_overlap: Rect2 = label_rect.intersection(sprite_rect)
			assert_true(sprite_overlap.size.x <= 0.0 or sprite_overlap.size.y <= 0.0, "label %s overlaps the projected sprite of %s on the 1600x900 frame" % [label_key, String(key)])
	# Exhibits must not intersect one another in world space (no stacked rows).
	var exhibit_keys: Array[StringName] = PlaceholderModelFactory.get_all_keys()
	for first: int in range(exhibit_keys.size()):
		var model_a: Node3D = gallery.get_model(exhibit_keys[first])
		assert_not_null(model_a, "model for %s" % String(exhibit_keys[first]))
		if model_a == null:
			continue
		var bounds_a: AABB = _global_model_aabb(model_a)
		for second: int in range(first + 1, exhibit_keys.size()):
			var model_b: Node3D = gallery.get_model(exhibit_keys[second])
			assert_not_null(model_b, "model for %s" % String(exhibit_keys[second]))
			if model_b == null:
				continue
			var bounds_b: AABB = _global_model_aabb(model_b)
			assert_false(bounds_a.intersects(bounds_b), "%s and %s world bounds overlap" % [String(exhibit_keys[first]), String(exhibit_keys[second])])


# --- Helpers ----------------------------------------------------------------

func _assert_valid_model(model: Node3D, key: StringName, allow_in_tree: bool = false) -> void:
	var key_text: String = String(key)
	assert_not_null(model, "expected a model for %s" % key_text)
	if model == null:
		return
	assert_true(model is Node3D, "%s should be a Node3D" % key_text)
	assert_null(model.get_script(), "%s root must not have a script" % key_text)
	if not allow_in_tree:
		assert_eq(model.get_parent(), null, "%s root should start unparented" % key_text)
	var nodes: Array[Node] = _iter_nodes(model)
	assert_greater(float(nodes.size()), 1.0, "%s should contain child nodes" % key_text)
	var mesh_count: int = 0
	for node: Node in nodes:
		assert_true(node is Node3D, "%s node %s should be a Node3D" % [key_text, node.name])
		assert_null(node.get_script(), "%s node %s must not have a script attached" % [key_text, node.name])
		assert_false(node is CollisionObject3D, "%s must not contain CollisionObject3D" % key_text)
		assert_false(node is CollisionShape3D, "%s must not contain CollisionShape3D" % key_text)
		if node is MeshInstance3D:
			mesh_count += 1
			var instance: MeshInstance3D = node as MeshInstance3D
			assert_not_null(instance.mesh, "%s mesh instance %s should own a mesh" % [key_text, instance.name])
			assert_not_null(instance.material_override, "%s mesh instance %s should use a palette material" % [key_text, instance.name])
			assert_true(instance.material_override is StandardMaterial3D, "%s mesh instance %s should use StandardMaterial3D" % [key_text, instance.name])
	assert_true(mesh_count >= MIN_MESHES_PER_MODEL and mesh_count <= MAX_MESHES_PER_MODEL, "%s mesh count %d should be within %d..%d" % [key_text, mesh_count, MIN_MESHES_PER_MODEL, MAX_MESHES_PER_MODEL])


func _building_footprint(key: StringName) -> Vector2:
	var path: String = "res://data/buildings/%s.tres" % String(key).trim_prefix("building.")
	if ResourceLoader.exists(path):
		var definition: Resource = load(path) as Resource
		if definition != null:
			var loaded: Variant = definition.get("footprint")
			if typeof(loaded) == TYPE_VECTOR2:
				var fp: Vector2 = loaded
				if fp.x > 0.0 and fp.y > 0.0:
					return fp
	if WAVE2_BUILDING_FOOTPRINTS.has(key):
		return WAVE2_BUILDING_FOOTPRINTS[key] as Vector2
	return NATION_BUILDING_FOOTPRINTS.get(key, Vector2.ZERO) as Vector2


func _expected_section(key: StringName) -> String:
	var key_text: String = String(key)
	if key_text.begins_with("hero."):
		return "HEROES"
	if ContentGallery.SHIP_ORDER.has(key):
		return "SHIPS"
	if key_text.begins_with("unit."):
		return "UNITS"
	if key_text.begins_with("building."):
		return "BUILDINGS"
	return "RESOURCES"


func _iter_nodes(root: Node) -> Array[Node]:
	var nodes: Array[Node] = []
	if root == null:
		return nodes
	var queue: Array[Node] = [root]
	while not queue.is_empty():
		var node: Node = queue.pop_front()
		nodes.append(node)
		for child: Node in node.get_children():
			queue.append(child)
	return nodes


func _mesh_instances(root: Node) -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	for node: Node in _iter_nodes(root):
		if node is MeshInstance3D:
			meshes.append(node as MeshInstance3D)
	return meshes


func _find_first(root: Node, node_name: String) -> Node:
	for node: Node in _iter_nodes(root):
		if node.name == node_name:
			return node
	return null


func _model_aabb(root: Node3D) -> AABB:
	var boxes: Array[AABB] = []
	_collect_relative_boxes(root, Transform3D.IDENTITY, boxes)
	var result := AABB()
	for index: int in range(boxes.size()):
		result = boxes[index] if index == 0 else result.merge(boxes[index])
	return result


func _collect_relative_boxes(node: Node3D, parent_xform: Transform3D, boxes: Array[AABB]) -> void:
	var current: Transform3D = parent_xform * node.transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		boxes.append(current * (node as MeshInstance3D).mesh.get_aabb())
	for child: Node in node.get_children():
		if child is Node3D:
			_collect_relative_boxes(child as Node3D, current, boxes)


## Ground-level footprint of a tree: root flare prisms plus scattered chips.
func _tree_base_aabb(root: Node3D) -> AABB:
	var roots: AABB = _named_model_aabb(root, "RootFlare")
	var chips: AABB = _named_model_aabb(root, "Chips")
	var has_roots: bool = not roots.size.is_zero_approx()
	var has_chips: bool = not chips.size.is_zero_approx()
	if has_roots and has_chips:
		return roots.merge(chips)
	return roots if has_roots else chips


## Merged AABB (relative to [param root]) of every mesh below nodes whose name
## is [param node_name]; used to isolate root flare / chip footprints.
func _named_model_aabb(root: Node3D, node_name: String) -> AABB:
	var boxes: Array[AABB] = []
	_collect_named_boxes(boxes, root, Transform3D.IDENTITY, node_name)
	var result := AABB()
	for index: int in range(boxes.size()):
		result = boxes[index] if index == 0 else result.merge(boxes[index])
	return result


func _collect_named_boxes(boxes: Array[AABB], node: Node3D, parent_xform: Transform3D, node_name: String) -> void:
	var current: Transform3D = parent_xform * node.transform
	if String(node.name) == node_name:
		_collect_relative_boxes(node, parent_xform, boxes)
		return
	for child: Node in node.get_children():
		if child is Node3D:
			_collect_named_boxes(boxes, child as Node3D, current, node_name)


func _global_model_aabb(root: Node3D) -> AABB:
	var result := AABB()
	var first: bool = true
	for mesh: MeshInstance3D in _mesh_instances(root):
		if mesh.mesh == null:
			continue
		var box: AABB = mesh.global_transform * mesh.mesh.get_aabb()
		result = box if first else result.merge(box)
		first = false
	return result


func _project_ndc(camera: Camera3D, world_point: Vector3, aspect: float) -> Vector3:
	var local: Vector3 = camera.global_transform.affine_inverse() * world_point
	var depth: float = -local.z
	if depth <= camera.near:
		return Vector3(99.0, 99.0, depth)
	var half_tan: float = tan(deg_to_rad(camera.fov * 0.5))
	return Vector3(local.x / (depth * half_tan * aspect), local.y / (depth * half_tan), depth)


func _find_node(root: Node, node_name: String) -> Node:
	for node: Node in _iter_nodes(root):
		if node.name == node_name:
			return node
	return null


func _subtree_uses_material(root: Node, material_name: String) -> bool:
	for mesh: MeshInstance3D in _mesh_instances(root):
		if mesh.material_override != null and String(mesh.material_override.resource_name) == material_name:
			return true
	return false


func _label_ndc_rect(label: Label3D, camera: Camera3D, aspect: float) -> Rect2:
	var font: Font = label.font if label.font != null else ThemeDB.fallback_font
	var text_px: Vector2 = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size)
	var center: Vector3 = _project_ndc(camera, label.global_position, aspect)
	var half_tan: float = tan(deg_to_rad(camera.fov * 0.5))
	var depth: float = center.z
	var half_w: float = text_px.x * label.pixel_size * 0.5 / (depth * half_tan * aspect)
	var half_h: float = text_px.y * label.pixel_size * 0.5 / (depth * half_tan)
	return Rect2(center.x - half_w, center.y - half_h, half_w * 2.0, half_h * 2.0)


func _material_signature(root: Node) -> String:
	var names: Array[String] = []
	for mesh: MeshInstance3D in _mesh_instances(root):
		if mesh.material_override != null:
			var name_text: String = String(mesh.material_override.resource_name)
			if not names.has(name_text):
				names.append(name_text)
	names.sort()
	return ",".join(names)


func _uses_material(root: Node, material: Material) -> bool:
	for mesh: MeshInstance3D in _mesh_instances(root):
		if mesh.material_override == material:
			return true
	return false
