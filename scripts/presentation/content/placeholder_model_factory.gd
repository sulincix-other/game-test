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
	# Troop transport (naval carrier).
	&"unit.transport_ship",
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

## Bespoke structure models with dedicated builders (not counted in the
## 131-model primitive placeholder gallery but valid building model keys).
const BESPOKE_KEYS: Array[StringName] = [
	&"building.wooden_bridge",
	&"building.ditch",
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
	&"building.castle",
	&"building.grand_castle",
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
	# Choppable tree species, felled stump and plantable species saplings.
	&"resource.tree_pine",
	&"resource.tree_oak",
	&"resource.tree_birch",
	&"resource.tree_maple",
	&"resource.stump",
	&"resource.sapling",
	&"resource.sapling_pine",
	&"resource.sapling_oak",
	&"resource.sapling_birch",
	&"resource.sapling_maple",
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
	# Gates (wall conversions).
	&"building.stone_gate",
	&"building.reinforced_gate",
	&"building.great_gate",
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
	&"resource.sapling",
	&"resource.sapling_pine",
	&"resource.sapling_oak",
	&"resource.sapling_birch",
	&"resource.sapling_maple",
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
	&"unit.transport_ship": "Troop Transport",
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
	&"building.stone_gate": "Stone Gate",
	&"building.reinforced_gate": "Reinforced Gate",
	&"building.great_gate": "Great Gate",
	&"building.guard_tower": "Guard Tower",
	&"building.ballista_tower": "Ballista Tower",
	&"building.market": "Market",
	&"building.tavern": "Tavern",
	&"building.siege_foundry": "Siege Foundry",
	&"building.command_post": "Command Post",
	&"building.university": "University",
	&"building.grand_bastion": "Grand Bastion",
	&"building.castle": "Castle",
	&"building.grand_castle": "Grand Castle",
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
	&"resource.sapling": "Sapling",
	&"resource.sapling_pine": "Pine Sapling",
	&"resource.sapling_oak": "Oak Sapling",
	&"resource.sapling_birch": "Birch Sapling",
	&"resource.sapling_maple": "Maple Sapling",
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
		ModelScalePolicy.apply_to_character(model, key)
	return model


## Builds a building or resource node model. Returns null (with a warning) for unknown keys.
static func build_structure_model(key: StringName) -> Node3D:
	if BESPOKE_KEYS.has(key):
		if key == &"building.wooden_bridge":
			return _finish_structure_model(key, WoodenBridgeModel.build())
		if key == &"building.ditch":
			# Ditches use their own procedural earth/water model (water uses
			# the shared animated WaterMaterial, so it is not material-remapped).
			return DitchModel.build()
	if not STRUCTURE_KEYS.has(key):
		push_warning("PlaceholderModelFactory: unknown structure model key '%s'." % String(key))
		return null
	if key == &"building.field":
		return _finish_structure_model(key, FieldStructureFactory.build())
	# AoE2-inspired readable resource clusters: tight silhouettes, clear
	# resource colour coding and blue claim accents. Other resources stay
	# delegated to StructureModelFactory.
	var model: Node3D = null
	match key:
		&"resource.wood":
			model = _build_wood_resource()
		&"resource.stone":
			model = _build_stone_resource()
		&"resource.gold":
			model = _build_gold_resource()
		&"resource.berry":
			model = _build_berry_resource()
		&"resource.sapling", &"resource.sapling_pine", &"resource.sapling_oak", \
				&"resource.sapling_birch", &"resource.sapling_maple":
			model = SaplingModelFactory.build(key)
		_:
			model = StructureModelFactory.build(key)
	return _finish_structure_model(key, model)


## Applies the muted medieval building material remap to building models only
## (`building.*` keys). Resource nodes and non-building models pass through
## untouched, preserving their existing palette look.
static func _finish_structure_model(key: StringName, model: Node3D) -> Node3D:
	if model != null and String(key).begins_with("building."):
		BuildingMaterialPalette.apply_to_model(model)
		ModelScalePolicy.apply_to_structure(model, key)
	return model


static func is_known_key(key: StringName) -> bool:
	return CHARACTER_KEYS.has(key) or STRUCTURE_KEYS.has(key) or BESPOKE_KEYS.has(key)


static func get_all_keys() -> Array[StringName]:
	var keys: Array[StringName] = []
	keys.append_array(CHARACTER_KEYS)
	keys.append_array(STRUCTURE_KEYS)
	return keys


static func get_display_name(key: StringName) -> String:
	return String(DISPLAY_NAMES.get(key, String(key)))


## Fresh-node templates keyed by model key. Models share static palette meshes
## and materials already; instantiating a cached PackedScene avoids rebuilding
## dozens of primitive MeshInstance3D nodes on each resource spawn/felling.
static var _model_template_cache: Dictionary = {}


static func _build_model_fresh(key: StringName) -> Node3D:
	if CHARACTER_KEYS.has(key):
		return build_character_model(key)
	if BESPOKE_KEYS.has(key) or STRUCTURE_KEYS.has(key):
		return build_structure_model(key)
	return null


static func _pack_model_template(key: StringName, model: Node3D) -> void:
	if model == null or not is_instance_valid(model):
		return
	if _model_template_cache.has(key):
		return
	var scene := PackedScene.new()
	var has_rig_info: bool = model.has_meta(HandAttachmentRig.META_RIG_INFO)
	var saved_rig_info: Variant = null
	if has_rig_info:
		# Rig info holds live node references; serialize relative paths so each
		# template instance rebinds to its own anchors/attachments.
		saved_rig_info = model.get_meta(HandAttachmentRig.META_RIG_INFO)
		HandAttachmentRig.store_template_paths(model)
		model.remove_meta(HandAttachmentRig.META_RIG_INFO)
	_set_model_owners(model, model)
	var packed_ok: bool = scene.pack(model) == OK
	if has_rig_info:
		model.set_meta(HandAttachmentRig.META_RIG_INFO, saved_rig_info)
		model.remove_meta(HandAttachmentRig.META_RIG_TEMPLATE_PATHS)
	if packed_ok:
		_model_template_cache[key] = scene


static func _set_model_owners(node: Node, root: Node) -> void:
	for child: Node in node.get_children():
		child.owner = root
		_set_model_owners(child, root)


## Pre-builds and caches the fresh-node template without returning a live node.
static func prewarm_model_template(key: StringName) -> bool:
	if _model_template_cache.has(key):
		return true
	var built: Node3D = _build_model_fresh(key)
	if built == null:
		return false
	_pack_model_template(key, built)
	built.free()
	return _model_template_cache.has(key)


## Convenience wrapper for callers that only hold a key string.
static func build_model(key: StringName) -> Node3D:
	var cached_variant: Variant = _model_template_cache.get(key)
	if cached_variant is PackedScene:
		var instance: Node3D = (cached_variant as PackedScene).instantiate() as Node3D
		if instance != null:
			HandAttachmentRig.restore_from_template(instance)
			return instance
	var built: Node3D = _build_model_fresh(key)
	if built == null:
		push_warning("PlaceholderModelFactory: unknown model key '%s'." % String(key))
		return null
	_pack_model_template(key, built)
	return built


## Number of MeshInstance3D nodes in a generated model subtree.
static func count_meshes(model: Node) -> int:
	if model == null:
		return 0
	return PlaceholderPalette.count_meshes(model)


# --- AoE2-inspired resource clusters ----------------------------------------

static func _resource_root(node_name: String) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	return root


## Wood stack: compact pyramid log pile with pale cut ends and rope lashings
## beside a mossy stump with an embedded axe and blue forester ribbon. The
## authored layout is dense and detailed, then fitted to one 1x1 gameplay tile
## (MapBiomeProfile.TILE_SIZE = 1.1 m): <= 1.06 m wide/deep and ~0.72 m tall,
## matching the 1x1 tile cell the wood stack occupies in the map layout.
const WOOD_STACK_FIT_EXTENT: float = 1.06
const WOOD_STACK_FIT_HEIGHT: float = 0.72


static func _build_wood_resource() -> Node3D:
	var root: Node3D = _resource_root("WoodResourceModel")
	var log_layout: Array[Vector3] = [
		Vector3(0.0, 0.22, 0.25), Vector3(0.0, 0.22, -0.25),
		Vector3(0.0, 0.60, 0.0), Vector3(0.0, 0.92, 0.06),
	]
	for log_pos: Vector3 in log_layout:
		var log_len: float = 1.62 if log_pos.y < 0.9 else 1.38
		PlaceholderPalette.cylinder(root, &"bark", 0.22, 0.22, log_len, log_pos, Vector3(0.0, 0.0, 90.0), 7)
		PlaceholderPalette.cylinder(root, &"log_end", 0.185, 0.185, log_len + 0.05, log_pos, Vector3(0.0, 0.0, 90.0), 7)
	for log_z: float in [0.25, -0.25]:
		PlaceholderPalette.torus(root, &"wood_dark", 0.10, 0.18, Vector3(0.83, 0.22, log_z), Vector3(0.0, 0.0, 90.0), 9, 4)
	PlaceholderPalette.torus(root, &"wood_dark", 0.10, 0.18, Vector3(0.71, 0.60, 0.0), Vector3(0.0, 0.0, 90.0), 9, 4)
	for rope_x: float in [-0.50, 0.16]:
		PlaceholderPalette.torus(root, &"cloth_cream", 0.235, 0.30, Vector3(rope_x, 0.60, 0.0), Vector3(0.0, 0.0, 90.0), 8, 4)
		PlaceholderPalette.box(root, &"cloth_cream", Vector3(0.08, 0.14, 0.09), Vector3(rope_x, 0.31, 0.25))
	# Stump with roots, growth ring, moss and an embedded axe.
	PlaceholderPalette.cylinder(root, &"bark", 0.38, 0.47, 0.66, Vector3(1.42, 0.33, 0.08), Vector3.ZERO, 8)
	PlaceholderPalette.cylinder(root, &"log_end", 0.34, 0.34, 0.08, Vector3(1.42, 0.69, 0.08), Vector3.ZERO, 8)
	PlaceholderPalette.torus(root, &"wood_dark", 0.14, 0.21, Vector3(1.42, 0.735, 0.08), Vector3.ZERO, 10, 4)
	for root_rot: Vector3 in [Vector3(0.0, 20.0, 0.0), Vector3(0.0, 68.0, 0.0), Vector3(0.0, -62.0, 0.0)]:
		PlaceholderPalette.box(root, &"bark", Vector3(0.56, 0.17, 0.20), Vector3(1.42, 0.085, 0.08) + Basis(Vector3.UP, deg_to_rad(root_rot.y)) * Vector3(0.0, 0.0, 0.42), root_rot)
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.065, 0.74, 0.065), Vector3(1.58, 0.99, 0.10), Vector3(0.0, 0.0, -28.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.34, 0.20, 0.09), Vector3(1.38, 0.76, 0.10), Vector3(0.0, 0.0, -28.0))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.09, 0.21, 0.10), Vector3(1.25, 0.80, 0.10), Vector3(0.0, 0.0, -28.0))
	PlaceholderPalette.sphere(root, &"moss", 0.22, 0.16, Vector3(1.20, 0.58, 0.06), Vector3.ZERO, 6, 2)
	PlaceholderPalette.sphere(root, &"leaf_green", 0.16, 0.13, Vector3(1.42, 0.70, 0.08), Vector3.ZERO, 6, 2)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.15, 0.24, 0.05), Vector3(1.42, 0.40, 0.50))
	PlaceholderPalette.box(root, &"gold", Vector3(0.17, 0.05, 0.055), Vector3(1.42, 0.31, 0.50))
	# Fresh cut rounds, split firewood, chips, ferns and mushrooms.
	for round_pos: Vector3 in [Vector3(-1.32, 0.11, 0.56), Vector3(-0.95, 0.10, 0.78), Vector3(-1.56, 0.10, 0.22)]:
		PlaceholderPalette.cylinder(root, &"log_end", 0.19, 0.19, 0.15, round_pos, Vector3.ZERO, 7)
		PlaceholderPalette.torus(root, &"wood_dark", 0.07, 0.12, round_pos + Vector3(0.0, 0.08, 0.0), Vector3.ZERO, 8, 3)
	for chip: Vector3 in [Vector3(0.92, 0.03, 0.12), Vector3(1.06, 0.03, 0.34), Vector3(1.94, 0.03, 0.28), Vector3(1.80, 0.03, 0.52), Vector3(-0.72, 0.03, 0.58)]:
		PlaceholderPalette.box(root, &"plank_light", Vector3(0.20, 0.045, 0.09), chip, Vector3(0.0, 24.0 + chip.x * 20.0, 0.0))
	for mushroom: Vector3 in [Vector3(0.98, 0.12, 0.66), Vector3(1.14, 0.10, 0.78), Vector3(0.84, 0.09, 0.56)]:
		PlaceholderPalette.cylinder(root, &"cloth_cream", 0.045, 0.06, 0.16, mushroom, Vector3.ZERO, 6)
		PlaceholderPalette.sphere(root, &"target_red", 0.095, 0.14, mushroom + Vector3(0.0, 0.11, 0.0), Vector3.ZERO, 6, 2)
	PlaceholderPalette.sphere(root, &"leaf_dark", 0.36, 0.54, Vector3(-1.30, 0.26, -0.62), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(root, &"leaf_green", 0.27, 0.44, Vector3(-0.94, 0.21, -0.80), Vector3.ZERO, 6, 3)
	for fern: Vector3 in [Vector3(-0.62, 0.22, 0.62), Vector3(0.72, 0.20, -0.56)]:
		PlaceholderPalette.prism(root, &"leaf_green", Vector3(0.24, 0.38, 0.07), fern, Vector3(24.0, 35.0, 12.0))
		PlaceholderPalette.prism(root, &"forest_light", Vector3(0.18, 0.32, 0.07), fern + Vector3(0.14, 0.02, -0.06), Vector3(20.0, -28.0, -18.0))
	return _fit_wood_stack_to_tile(root)


## Scales the authored wood pile into one 1x1 tile footprint (<= 1.06 m wide
## and deep, ~0.72 m tall) by uniform XZ + Y scale on the root so every group
## stays a direct child of WoodResourceModel.
static func _fit_wood_stack_to_tile(root: Node3D) -> Node3D:
	var bounds: AABB = _local_mesh_bounds(root)
	var half_xz: float = maxf(
		maxf(absf(bounds.position.x), absf(bounds.end.x)),
		maxf(absf(bounds.position.z), absf(bounds.end.z))
	)
	var horizontal: float = WOOD_STACK_FIT_EXTENT * 0.5 / maxf(half_xz, 0.001)
	root.scale = Vector3(horizontal, WOOD_STACK_FIT_HEIGHT / maxf(bounds.size.y, 0.001), horizontal)
	return root


static func _local_mesh_bounds(root: Node3D) -> AABB:
	var boxes: Array[AABB] = []
	_collect_mesh_bounds(root, Transform3D.IDENTITY, boxes)
	var result := AABB()
	for index: int in range(boxes.size()):
		result = boxes[index] if index == 0 else result.merge(boxes[index])
	return result


static func _collect_mesh_bounds(node: Node3D, parent_xform: Transform3D, boxes: Array[AABB]) -> void:
	var xform: Transform3D = parent_xform * node.transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		boxes.append(xform * (node as MeshInstance3D).mesh.get_aabb())
	for child: Node in node.get_children():
		if child is Node3D:
			_collect_mesh_bounds(child as Node3D, xform, boxes)


## Berry bush: a rounded, layered leafy clump clumped with readable red berries
## (purple accents), white blossoms and a woven basket with a blue ribbon.
static func _build_berry_resource() -> Node3D:
	var root: Node3D = _resource_root("BerryBushResourceModel")
	var bush := PlaceholderPalette.group(root, "BushClump", Vector3(-0.14, 0.0, 0.0))
	for leaf_i: int in range(6):
		var leaf_angle: float = TAU * float(leaf_i) / 6.0
		PlaceholderPalette.sphere(
			bush, &"forest_dark" if leaf_i % 2 == 0 else &"leaf_dark", 0.21, 0.34,
			Vector3(sin(leaf_angle) * 0.47, 0.16, cos(leaf_angle) * 0.40), Vector3.ZERO, 7, 3
		)
	for stem: Vector3 in [Vector3(-0.22, 0.32, -0.06), Vector3(0.16, 0.34, -0.10), Vector3(0.02, 0.30, 0.20)]:
		PlaceholderPalette.cylinder(bush, &"bark", 0.04, 0.06, 0.48, stem, Vector3(0.0, 0.0, (stem.x - 0.02) * -40.0), 6)
	# Rounded dome of overlapping lobes: dark base, mid greens, sunlit crown.
	var lobes: Array[Dictionary] = [
		{"mat": &"forest_dark", "r": 0.37, "h": 0.60, "p": Vector3(0.02, 0.34, 0.0)},
		{"mat": &"forest_green", "r": 0.35, "h": 0.62, "p": Vector3(-0.34, 0.42, 0.08)},
		{"mat": &"leaf_green", "r": 0.34, "h": 0.60, "p": Vector3(0.32, 0.40, 0.08)},
		{"mat": &"forest_green", "r": 0.31, "h": 0.56, "p": Vector3(0.04, 0.42, -0.32)},
		{"mat": &"leaf_green", "r": 0.32, "h": 0.58, "p": Vector3(0.08, 0.44, 0.30)},
		{"mat": &"forest_light", "r": 0.29, "h": 0.52, "p": Vector3(-0.10, 0.68, 0.02)},
		{"mat": &"leaf_green", "r": 0.28, "h": 0.50, "p": Vector3(0.22, 0.64, 0.10)},
		{"mat": &"forest_light", "r": 0.25, "h": 0.46, "p": Vector3(-0.26, 0.64, -0.14)},
		{"mat": &"forest_green", "r": 0.23, "h": 0.42, "p": Vector3(0.02, 0.86, 0.02)},
	]
	for lobe: Dictionary in lobes:
		PlaceholderPalette.sphere(bush, lobe["mat"] as StringName, float(lobe["r"]), float(lobe["h"]), lobe["p"] as Vector3, Vector3.ZERO, 9, 4)
	# Leaf sprays break the dome silhouette into readable foliage tufts.
	var sprays: Array[Vector4] = [
		Vector4(-0.18, 1.06, 0.02, 22.0), Vector4(0.18, 0.98, -0.06, -26.0),
		Vector4(0.48, 0.56, 0.06, -46.0), Vector4(-0.52, 0.50, 0.02, 42.0),
		Vector4(0.10, 0.62, 0.50, 8.0), Vector4(-0.30, 0.52, -0.48, 16.0),
	]
	for spray: Vector4 in sprays:
		PlaceholderPalette.prism(
			bush, &"leaf_green" if int(absf(spray.x) * 10.0) % 2 == 0 else &"forest_light",
			Vector3(0.22, 0.34, 0.08), Vector3(spray.x, spray.y, spray.z), Vector3(-12.0, 0.0, spray.w)
		)
	# Red berries clustered in pairs/triples across the front and crown.
	var red_berries: Array[Vector3] = [
		Vector3(-0.42, 0.62, 0.30), Vector3(-0.34, 0.70, 0.34), Vector3(-0.50, 0.54, 0.26),
		Vector3(-0.14, 0.88, 0.28), Vector3(-0.04, 0.94, 0.26), Vector3(-0.20, 0.98, 0.20),
		Vector3(0.24, 0.68, 0.38), Vector3(0.34, 0.60, 0.36), Vector3(0.18, 0.60, 0.44),
		Vector3(0.44, 0.48, 0.24), Vector3(0.52, 0.40, 0.14), Vector3(-0.06, 0.50, 0.56),
		Vector3(0.06, 0.42, 0.58), Vector3(-0.44, 0.40, 0.34), Vector3(0.28, 0.86, 0.18),
		Vector3(0.02, 1.02, 0.06), Vector3(-0.24, 0.84, -0.02),
	]
	for berry_pos: Vector3 in red_berries:
		PlaceholderPalette.sphere(bush, &"berry_red", 0.072, 0.14, berry_pos, Vector3.ZERO, 7, 3)
	var purple_berries: Array[Vector3] = [
		Vector3(0.52, 0.58, -0.14), Vector3(0.08, 0.64, -0.42), Vector3(-0.30, 0.48, -0.40),
		Vector3(0.42, 0.34, 0.06), Vector3(-0.54, 0.36, -0.04), Vector3(0.16, 1.00, -0.12),
	]
	for berry_pos: Vector3 in purple_berries:
		PlaceholderPalette.sphere(bush, &"royal_purple", 0.066, 0.13, berry_pos, Vector3.ZERO, 7, 3)
	# White blossoms with glowing gold centres.
	var blossoms: Array[Vector3] = [
		Vector3(-0.24, 0.94, 0.22), Vector3(0.12, 0.96, 0.20), Vector3(0.36, 0.72, 0.26),
		Vector3(-0.02, 0.56, 0.52), Vector3(-0.46, 0.54, 0.12), Vector3(0.28, 0.52, -0.22),
	]
	for blossom_pos: Vector3 in blossoms:
		PlaceholderPalette.sphere(bush, &"cloth_white", 0.055, 0.10, blossom_pos, Vector3.ZERO, 6, 2)
	for centre_pos: Vector3 in [Vector3(-0.21, 0.97, 0.25), Vector3(0.14, 0.99, 0.22), Vector3(0.38, 0.75, 0.28)]:
		PlaceholderPalette.sphere(bush, &"gold_bright", 0.035, 0.065, centre_pos, Vector3.ZERO, 5, 2)
	# Woven berry basket with blue ribbon, kept beside the clump as a pick anchor.
	var basket := PlaceholderPalette.group(root, "Basket", Vector3(0.66, 0.0, 0.34), Vector3(0.0, 18.0, 0.0))
	PlaceholderPalette.cylinder(basket, &"thatch", 0.17, 0.13, 0.17, Vector3(0.0, 0.085, 0.0), Vector3.ZERO, 9)
	PlaceholderPalette.torus(basket, &"wood_dark", 0.15, 0.19, Vector3(0.0, 0.17, 0.0), Vector3.ZERO, 9, 4)
	PlaceholderPalette.torus(basket, &"rope", 0.15, 0.19, Vector3(0.0, 0.24, 0.0), Vector3(90.0, 0.0, 0.0), 10, 4)
	PlaceholderPalette.box(basket, &"team_blue", Vector3(0.18, 0.055, 0.035), Vector3(0.0, 0.215, 0.165))
	PlaceholderPalette.box(basket, &"team_blue_light", Vector3(0.07, 0.03, 0.04), Vector3(0.0, 0.215, 0.17))
	for berry_i: int in range(5):
		var berry_mat: StringName = &"berry_red" if berry_i != 3 else &"royal_purple"
		PlaceholderPalette.sphere(basket, berry_mat, 0.052, 0.095, Vector3(-0.08 + 0.045 * float(berry_i), 0.205, 0.04 - 0.05 * float(berry_i % 2)), Vector3.ZERO, 6, 2)
	return root


## Stone: compact grey rock-pile cluster with chiselled quarry blocks, moss
## caps, a leaning pickaxe and a blue claim post with flag.
static func _build_stone_resource() -> Node3D:
	var root: Node3D = _resource_root("StoneResourceModel")
	var cluster := PlaceholderPalette.group(root, "RockCluster", Vector3(0.0, 0.0, 0.0))
	# Interlocking boulders: one tall centre stone, two shoulders, low front apron.
	PlaceholderPalette.sphere(cluster, &"rock", 0.66, 1.30, Vector3(-0.10, 0.60, -0.08), Vector3(4.0, 18.0, 0.0), 7, 4)
	PlaceholderPalette.sphere(cluster, &"rock_light", 0.55, 0.98, Vector3(0.60, 0.43, 0.16), Vector3(8.0, 52.0, 0.0), 7, 4)
	PlaceholderPalette.sphere(cluster, &"rock_dark", 0.52, 0.90, Vector3(-0.68, 0.38, 0.20), Vector3(10.0, 35.0, 0.0), 6, 3)
	PlaceholderPalette.sphere(cluster, &"rock", 0.47, 0.80, Vector3(0.18, 0.34, -0.64), Vector3(0.0, 8.0, 6.0), 6, 3)
	PlaceholderPalette.sphere(cluster, &"rock_dark", 0.30, 0.46, Vector3(-0.10, 0.17, 0.68), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(cluster, &"rock_light", 0.24, 0.36, Vector3(0.52, 0.15, 0.64), Vector3.ZERO, 5, 2)
	PlaceholderPalette.sphere(cluster, &"rock", 0.22, 0.34, Vector3(-0.72, 0.14, 0.62), Vector3.ZERO, 5, 2)
	# Dressed quarry blocks and a flat slab ready for hauling.
	PlaceholderPalette.box(cluster, &"stone", Vector3(0.58, 0.42, 0.52), Vector3(-0.98, 0.21, 0.50), Vector3(0.0, 16.0, 0.0))
	PlaceholderPalette.box(cluster, &"stone_light", Vector3(0.44, 0.34, 0.42), Vector3(-0.94, 0.57, 0.48), Vector3(0.0, -14.0, 0.0))
	PlaceholderPalette.box(cluster, &"stone_dark", Vector3(0.80, 0.16, 0.52), Vector3(-0.34, 0.08, 0.88), Vector3(0.0, 12.0, 0.0))
	# Strata cracks and chisel seams across the boulder faces.
	for crack: Vector4 in [
		Vector4(-0.16, 0.80, 0.54, 22.0), Vector4(0.02, 0.46, 0.57, -18.0),
		Vector4(0.60, 0.46, 0.66, -12.0), Vector4(-0.72, 0.46, 0.64, 14.0),
	]:
		PlaceholderPalette.box(cluster, &"stone_dark", Vector3(0.08, 0.44, 0.07), Vector3(crack.x, crack.y, crack.z), Vector3(0.0, 0.0, crack.w))
		PlaceholderPalette.box(cluster, &"soot", Vector3(0.03, 0.40, 0.075), Vector3(crack.x, crack.y, crack.z + 0.012), Vector3(0.0, 0.0, crack.w))
	# Moss caps and small pebbles soften the pile.
	for cap: Vector4 in [Vector4(-0.12, 1.23, -0.12, 0.28), Vector4(0.58, 0.90, 0.16, 0.22), Vector4(-0.70, 0.80, 0.22, 0.20)]:
		PlaceholderPalette.sphere(cluster, &"moss", cap.w, cap.w * 1.2, Vector3(cap.x, cap.y, cap.z), Vector3(0.0, 20.0, 0.0), 6, 2)
		PlaceholderPalette.sphere(cluster, &"leaf_green", cap.w * 0.55, cap.w * 0.7, Vector3(cap.x + 0.14, cap.y - 0.04, cap.z + 0.10), Vector3.ZERO, 5, 2)
	for pebble: Vector4 in [Vector4(0.92, 0.38, 0.11, 0.13), Vector4(-1.34, 0.34, 0.12, 0.14), Vector4(0.30, 1.02, 0.11, 0.13), Vector4(-0.52, 1.04, 0.10, 0.12)]:
		PlaceholderPalette.sphere(cluster, &"rock_light", pebble.w, pebble.w * 1.5, Vector3(pebble.x, pebble.w * 0.5, pebble.y), Vector3(0.0, pebble.x * 40.0, 0.0), 5, 2)
	# Pickaxe leaning on the right shoulder.
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.065, 0.86, 0.065), Vector3(1.19, 0.43, 0.42), Vector3(0.0, 0.0, 24.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.56, 0.13, 0.10), Vector3(1.36, 0.80, 0.42), Vector3(0.0, 0.0, -64.0))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.09, 0.18, 0.11), Vector3(1.59, 0.68, 0.42), Vector3(0.0, 0.0, -64.0))
	# Team-coloured claim post and flag on the left.
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.035, 0.045, 1.12, Vector3(-1.30, 0.56, -0.28), Vector3.ZERO, 5)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.36, 0.23, 0.045), Vector3(-1.10, 0.98, -0.28))
	PlaceholderPalette.box(root, &"gold", Vector3(0.38, 0.05, 0.055), Vector3(-1.10, 0.84, -0.28))
	return root


## Gold: tight ore-boulder pile wrapped in bright gold veins and nuggets, with
## a prospector pickaxe, ore pan, lantern claim post and blue pennant.
static func _build_gold_resource() -> Node3D:
	var root: Node3D = _resource_root("GoldResourceModel")
	var cluster := PlaceholderPalette.group(root, "GoldOreCluster", Vector3(0.0, 0.0, 0.0))
	# Tight dark ore pile: one tall core boulder, two shoulders, back and front apron.
	PlaceholderPalette.sphere(cluster, &"rock_dark", 0.64, 1.24, Vector3(-0.10, 0.58, -0.06), Vector3(4.0, 15.0, 0.0), 7, 4)
	PlaceholderPalette.sphere(cluster, &"rock", 0.54, 0.96, Vector3(0.58, 0.42, 0.16), Vector3(8.0, 44.0, 0.0), 7, 4)
	PlaceholderPalette.sphere(cluster, &"rock_dark", 0.50, 0.88, Vector3(-0.66, 0.37, 0.20), Vector3(10.0, 32.0, 0.0), 6, 3)
	PlaceholderPalette.sphere(cluster, &"rock", 0.45, 0.80, Vector3(0.18, 0.35, -0.62), Vector3(0.0, 10.0, 6.0), 6, 3)
	PlaceholderPalette.sphere(cluster, &"rock_dark", 0.30, 0.46, Vector3(-0.14, 0.18, 0.64), Vector3.ZERO, 6, 3)
	PlaceholderPalette.sphere(cluster, &"rock", 0.24, 0.36, Vector3(0.42, 0.15, 0.62), Vector3.ZERO, 5, 2)
	# Zig-zag gold veins wrapping the front faces of every boulder.
	var veins: Array[Dictionary] = [
		{"mat": &"gold_ore_bright", "size": Vector3(0.15, 0.62, 0.11), "pos": Vector3(-0.10, 0.76, 0.55), "rot": Vector3(6.0, 0.0, 20.0)},
		{"mat": &"gold_ore_bright", "size": Vector3(0.12, 0.40, 0.10), "pos": Vector3(-0.34, 0.54, 0.55), "rot": Vector3(0.0, 0.0, -38.0)},
		{"mat": &"gold_ore", "size": Vector3(0.12, 0.38, 0.10), "pos": Vector3(0.14, 0.56, 0.55), "rot": Vector3(0.0, 0.0, 46.0)},
		{"mat": &"gold_ore_bright", "size": Vector3(0.12, 0.46, 0.10), "pos": Vector3(0.58, 0.48, 0.62), "rot": Vector3(0.0, -8.0, -24.0)},
		{"mat": &"gold_ore", "size": Vector3(0.11, 0.38, 0.10), "pos": Vector3(0.72, 0.34, 0.58), "rot": Vector3(0.0, 0.0, 34.0)},
		{"mat": &"gold_ore", "size": Vector3(0.11, 0.40, 0.10), "pos": Vector3(-0.68, 0.46, 0.60), "rot": Vector3(0.0, 6.0, 28.0)},
		{"mat": &"gold_ore_bright", "size": Vector3(0.10, 0.30, 0.09), "pos": Vector3(-0.56, 0.34, 0.60), "rot": Vector3(0.0, 0.0, -30.0)},
		{"mat": &"gold_ore_bright", "size": Vector3(0.12, 0.38, 0.10), "pos": Vector3(0.02, 0.92, 0.20), "rot": Vector3(26.0, 0.0, -22.0)},
		{"mat": &"gold_ore", "size": Vector3(0.10, 0.30, 0.09), "pos": Vector3(0.24, 0.58, -0.36), "rot": Vector3(0.0, 0.0, 26.0)},
	]
	for vein: Dictionary in veins:
		PlaceholderPalette.box(cluster, vein["mat"] as StringName, vein["size"] as Vector3, vein["pos"] as Vector3, vein["rot"] as Vector3)
	# Faceted crystal spurs and exposed nuggets clustered at the foot of the pile.
	for spur: Vector4 in [Vector4(-0.22, 0.32, 0.68, 22.0), Vector4(0.10, 0.28, 0.72, -16.0), Vector4(0.60, 0.22, 0.70, 30.0)]:
		PlaceholderPalette.prism(cluster, &"gold_ore_bright", Vector3(0.18, 0.38, 0.14), Vector3(spur.x, spur.y, spur.z), Vector3(14.0, 20.0, spur.w))
	for nugget: Vector4 in [
		Vector4(-0.30, 0.13, 0.72, 0.15), Vector4(0.04, 0.11, 0.78, 0.14),
		Vector4(0.34, 0.12, 0.72, 0.16), Vector4(-0.92, 0.11, 0.66, 0.13), Vector4(0.84, 0.11, 0.62, 0.13),
	]:
		PlaceholderPalette.sphere(cluster, &"gold_ore_bright" if int(absf(nugget.x) * 10.0) % 2 == 0 else &"gold_ore", nugget.w, nugget.w * 1.6, Vector3(nugget.x, nugget.y, nugget.z), Vector3.ZERO, 5, 2)
	for mote: Vector3 in [Vector3(-0.10, 1.16, 0.62), Vector3(0.28, 1.02, 0.62), Vector3(-0.56, 0.86, 0.62), Vector3(0.64, 0.82, 0.60)]:
		PlaceholderPalette.sphere(cluster, &"gold_bright", 0.05, 0.10, mote, Vector3.ZERO, 5, 2)
	# Prospector's pickaxe leaning on the right shoulder.
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.065, 0.84, 0.065), Vector3(1.12, 0.42, 0.48), Vector3(0.0, 0.0, 24.0))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.54, 0.13, 0.10), Vector3(1.28, 0.78, 0.48), Vector3(0.0, 0.0, -64.0))
	PlaceholderPalette.box(root, &"steel_light", Vector3(0.09, 0.17, 0.11), Vector3(1.50, 0.66, 0.48), Vector3(0.0, 0.0, -64.0))
	# Shallow gold pan and a small ore crate beside the pile.
	PlaceholderPalette.cylinder(root, &"iron_dark", 0.22, 0.17, 0.08, Vector3(0.92, 0.045, 0.80), Vector3.ZERO, 9)
	PlaceholderPalette.cylinder(root, &"gold_ore_bright", 0.15, 0.13, 0.045, Vector3(0.92, 0.085, 0.80), Vector3.ZERO, 8)
	PlaceholderPalette.box(root, &"wood_light", Vector3(0.34, 0.30, 0.34), Vector3(-1.02, 0.15, 0.56), Vector3(0.0, -16.0, 0.0))
	PlaceholderPalette.box(root, &"wood_dark", Vector3(0.38, 0.06, 0.38), Vector3(-1.02, 0.27, 0.56), Vector3(0.0, -16.0, 0.0))
	PlaceholderPalette.sphere(root, &"gold_ore_bright", 0.11, 0.20, Vector3(-1.02, 0.34, 0.56), Vector3.ZERO, 5, 2)
	# Lantern claim post with a blue pennant and gold trim.
	PlaceholderPalette.cylinder(root, &"wood_dark", 0.035, 0.045, 1.24, Vector3(-1.24, 0.62, -0.30), Vector3.ZERO, 5)
	PlaceholderPalette.box(root, &"team_blue", Vector3(0.38, 0.25, 0.045), Vector3(-1.04, 1.02, -0.30))
	PlaceholderPalette.box(root, &"gold", Vector3(0.40, 0.05, 0.055), Vector3(-1.04, 0.87, -0.30))
	PlaceholderPalette.box(root, &"iron_dark", Vector3(0.13, 0.17, 0.13), Vector3(-1.34, 1.12, -0.30))
	PlaceholderPalette.box(root, &"window_glow", Vector3(0.10, 0.13, 0.14), Vector3(-1.34, 1.12, -0.30))
	PlaceholderPalette.sphere(root, &"gold_bright", 0.065, 0.12, Vector3(-1.20, 1.30, -0.30), Vector3.ZERO, 6, 3)
	return root
