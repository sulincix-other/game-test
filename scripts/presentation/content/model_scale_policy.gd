class_name ModelScalePolicy
extends RefCounted
## Central in-world visual scale policy for primitive placeholder models.
##
## Applied once at the factory boundary ([PlaceholderModelFactory]) as a uniform
## root scale, so pivots (feet on y = 0), facing (+Z), weapon/equipment anchors,
## hand rigs, procedural animation pivots and building placement centers stay
## unchanged in model-local space. Gameplay footprints, collision, selection
## radii and costs are not touched.
##
## World reference scale: 1 tile = 1.1 m.
## - 2.2 m footprints: house/barracks/etc. models 2.3-2.5 m wide (1.05-1.12x).
## - Human units: 0.80x root scale (~1.55-1.95 m including headgear/tools),
##   readable at default RTS zoom.
## - Heroes: same 0.80x root scale as human units, so hero bodies (~1.78-2.02 m
##   including helmets/plumes) match normal human silhouette and height.
## - Mounted riders ~2.0 m, siege engines ~2.9-3.5 m long.
## - Ships 2.7-5.1 m long (1.08-1.16x), larger than the 3.3 m dock/shipyard.
## - Fort set (wooden/stone/reinforced/great walls, all gates, watchtower):
##   left flush with wall/gate footprints; only watchtower is trimmed to match
##   the 2.2 m stone-wall width (2.15 m).

const HUMAN_UNIT_SCALE: float = 0.80
const HERO_SCALE: float = HUMAN_UNIT_SCALE
const MOUNTED_UNIT_SCALE: float = 0.84
const SIEGE_UNIT_SCALE: float = 0.86
const BEAST_UNIT_SCALE: float = 0.82

const HERO_KEYS: Array[StringName] = [
	&"hero.knight", &"hero.ranger", &"hero.rogue", &"hero.commander",
]

const MOUNTED_KEYS: Array[StringName] = [
	&"unit.cavalry", &"unit.scout", &"unit.lancer", &"unit.knight",
	&"unit.horse_archer", &"unit.outrider", &"unit.templar", &"unit.cataphract",
	&"unit.dragoon", &"unit.paladin", &"unit.stagrider", &"unit.dune_lancer",
]

const SIEGE_KEYS: Array[StringName] = [
	&"unit.catapult", &"unit.ballista", &"unit.trebuchet",
	&"unit.battering_ram", &"unit.scorpion", &"unit.bombard",
]

const BEAST_KEYS: Array[StringName] = [
	&"unit.war_hound",
]

## Individual ship scales: small boats modest, capital ships landmark-sized.
const NAVAL_SCALES: Dictionary = {
	&"unit.fishing_boat": 1.08,
	&"unit.scout_skiff": 1.08,
	&"unit.fire_ship": 1.08,
	&"unit.ram_ship": 1.10,
	&"unit.war_galley": 1.12,
	&"unit.ballista_galley": 1.12,
	&"unit.merchant_cog": 1.10,
	&"unit.turtle_ship": 1.12,
	&"unit.transport_ship": 1.12,
	&"unit.bombard_galleon": 1.14,
	&"unit.flagship": 1.16,
}

## Explicit building scale per model key. 1.0 entries are deliberate: fort walls
## and gates stay flush with their 1.1/2.2/4.4 m footprints and each other.
const BUILDING_SCALES: Dictionary = {
	&"building.town_center": 1.00,
	&"building.campfire": 0.78,
	&"building.house": 0.90,
	&"building.barracks": 0.80,
	&"building.archery_range": 0.88,
	&"building.stable": 1.00,
	&"building.workshop": 1.00,
	&"building.watchtower": 0.86,
	&"building.resource_camp": 0.84,
	&"building.blacksmith": 0.88,
	&"building.healing_shrine": 0.93,
	&"building.wooden_wall": 1.00,
	&"building.stone_wall": 1.00,
	&"building.reinforced_wall": 1.00,
	&"building.great_wall": 1.00,
	&"building.stone_gate": 1.00,
	&"building.reinforced_gate": 1.00,
	&"building.great_gate": 1.00,
	&"building.guard_tower": 0.85,
	&"building.ballista_tower": 0.82,
	&"building.market": 0.92,
	&"building.tavern": 1.00,
	&"building.siege_foundry": 1.00,
	&"building.command_post": 1.00,
	&"building.university": 1.00,
	&"building.grand_bastion": 0.84,
	&"building.castle": 1.00,
	&"building.grand_castle": 1.00,
	&"building.dock": 1.00,
	&"building.farm": 0.88,
	&"building.field": 1.00,
	&"building.mill": 0.88,
	&"building.hunting_lodge": 0.83,
	&"building.grand_armory": 1.00,
	&"building.monastery": 1.00,
	&"building.bazaar": 0.81,
	&"building.shipyard": 1.00,
	&"building.dawnspire_sanctum": 1.10,
	&"building.forgehold": 1.00,
	&"building.wardengrove_lodge": 0.86,
	&"building.caravanserai": 1.08,
	&"building.wooden_bridge": 1.00,
}

## Fort-set widths kept aligned (metres) for audit/regression checks.
const WATCHTOWER_SCALE: float = 0.86
const WATCHTOWER_TARGET_WIDTH: float = 2.2
const STONE_WALL_CONTINUOUS_WIDTH: float = 2.2
const GATE_CONTINUOUS_WIDTH: float = 4.4


## Uniform root scale for a hero/unit/ship character model key.
static func get_character_scale(key: StringName) -> float:
	if NAVAL_SCALES.has(key):
		return float(NAVAL_SCALES[key])
	if HERO_KEYS.has(key):
		return HERO_SCALE
	if MOUNTED_KEYS.has(key):
		return MOUNTED_UNIT_SCALE
	if SIEGE_KEYS.has(key):
		return SIEGE_UNIT_SCALE
	if BEAST_KEYS.has(key):
		return BEAST_UNIT_SCALE
	return HUMAN_UNIT_SCALE


## Uniform root scale for a building model key (non-buildings stay at 1.0).
static func get_structure_scale(key: StringName) -> float:
	if BUILDING_SCALES.has(key):
		return float(BUILDING_SCALES[key])
	return 1.0


## True when the character key is a naval vessel.
static func is_naval_key(key: StringName) -> bool:
	return NAVAL_SCALES.has(key)


## Applies the character scale to [param model] as a uniform root scale,
## preserving any existing root scale authored by the model builder.
static func apply_to_character(model: Node3D, key: StringName) -> Node3D:
	var factor: float = get_character_scale(key)
	if model != null and not is_equal_approx(factor, 1.0):
		model.scale = model.scale * factor
	return model


## Applies the building scale to [param model] as a uniform root scale,
## preserving any existing root scale authored by the model builder.
static func apply_to_structure(model: Node3D, key: StringName) -> Node3D:
	var factor: float = get_structure_scale(key)
	if model != null and not is_equal_approx(factor, 1.0):
		model.scale = model.scale * factor
	return model
