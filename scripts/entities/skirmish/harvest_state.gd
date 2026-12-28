class_name HarvestState
extends RefCounted
## Pure, data-driven harvest rules shared by ResourceNodeEntity, the worker
## service, SkirmishWorld and tests. No scene-tree access, no presentation.
##
## Every resource node kind maps to an initial [stage] and a rule set below:
## - intact kinds (wood/logs/stone/gold/iron/fish/berry) are harvested directly
##   through take(); berries regrow after [constant REGROW_SECONDS].
## - living animals (sheep/deer/boar) start `alive` with hit points; worker
##   strikes or combat damage kill them into a `carcass` that yields food.
## - trees start `standing` with chop hits; they never give wood until felled,
##   at which point the world spawns a `logs` node carrying the species yield.

const STAGE_INTACT: StringName = &"intact"
const STAGE_ALIVE: StringName = &"alive"
const STAGE_STANDING: StringName = &"standing"
const STAGE_SAPLING: StringName = &"sapling"
const STAGE_CARCASS: StringName = &"carcass"
const STAGE_REGROWING: StringName = &"regrowing"
const STAGE_FELLED: StringName = &"felled"

const STRIKE_CHOP: StringName = &"chop"
const STRIKE_SLAUGHTER: StringName = &"slaughter"
const STRIKE_HUNT: StringName = &"hunt"

const ANIMAL_KINDS: Array[StringName] = [&"sheep", &"deer", &"boar"]
const DIRECT_KINDS: Array[StringName] = [
	&"wood", &"logs", &"stone", &"gold", &"iron", &"fish", &"berry",
]
const ALL_KINDS: Array[StringName] = [
	&"wood", &"logs", &"tree", &"sapling", &"stone", &"gold", &"iron", &"berry",
	&"sheep", &"deer", &"boar", &"fish",
]
const KIND_DISPLAY_NAMES: Dictionary = {
	&"wood": "Wood Stack",
	&"logs": "Log Pile",
	&"tree": "Tree",
	&"sapling": "Sapling",
	&"stone": "Stone",
	&"gold": "Gold",
	&"iron": "Iron Vein",
	&"berry": "Berry Bush",
	&"sheep": "Sheep",
	&"deer": "Deer",
	&"boar": "Wild Boar",
	&"fish": "Fish Shoal",
}
const CARCASS_DISPLAY_NAMES: Dictionary = {
	&"sheep": "Sheep Carcass",
	&"deer": "Deer Carcass",
	&"boar": "Boar Carcass",
}
## Animals: hit points, damage per worker strike and seconds between strikes.
const ANIMAL_RULES: Dictionary = {
	&"sheep": {
		"max_health": 30.0, "strike_damage": 10.0, "strike_interval": 0.8,
		"strike_kind": STRIKE_SLAUGHTER,
	},
	&"deer": {
		"max_health": 40.0, "strike_damage": 10.0, "strike_interval": 0.75,
		"strike_kind": STRIKE_HUNT,
	},
	&"boar": {
		"max_health": 80.0, "strike_damage": 10.0, "strike_interval": 0.8,
		"strike_kind": STRIKE_HUNT,
	},
}
## Chop hits needed to fell a standing tree, per species (variant).
const TREE_CHOP_HITS: Dictionary = {
	&"pine": 6, &"oak": 8, &"birch": 5, &"maple": 7,
}
const DEFAULT_TREE_SPECIES: StringName = &"pine"
const TREE_CHOP_STRIKE_INTERVAL: float = 0.75
const REGROW_SECONDS: float = 45.0
## Player-facing feedback when a berry bush is picked clean (before regrow).
const BERRY_DEPLETED_FEEDBACK: String = "Berry bush picked clean. It will regrow."
const FOOD_YIELD_KINDS: Array[StringName] = [&"berry", &"sheep", &"deer", &"boar", &"fish"]
const WOOD_YIELD_KINDS: Array[StringName] = [&"tree", &"logs", &"wood"]
const IRON_YIELD_KINDS: Array[StringName] = [&"iron"]


## Initial lifecycle stage for [param kind].
static func get_initial_stage(kind: StringName) -> StringName:
	if ANIMAL_KINDS.has(kind):
		return STAGE_ALIVE
	if kind == &"tree":
		return STAGE_STANDING
	if kind == &"sapling":
		return STAGE_SAPLING
	if ALL_KINDS.has(kind):
		return STAGE_INTACT
	return STAGE_INTACT


static func is_animal_kind(kind: StringName) -> bool:
	return ANIMAL_KINDS.has(kind)


## True when the node is harvested through take() without prior kill/chop work.
static func is_direct_kind(kind: StringName) -> bool:
	return DIRECT_KINDS.has(kind)


static func get_animal_max_health(kind: StringName) -> float:
	var rule: Dictionary = ANIMAL_RULES.get(kind, {}) as Dictionary
	return float(rule.get("max_health", 0.0))


static func get_animal_strike_damage(kind: StringName) -> float:
	var rule: Dictionary = ANIMAL_RULES.get(kind, {}) as Dictionary
	return float(rule.get("strike_damage", 0.0))


static func get_animal_strike_interval(kind: StringName) -> float:
	var rule: Dictionary = ANIMAL_RULES.get(kind, {}) as Dictionary
	return float(rule.get("strike_interval", 0.0))


## Worker effort in seconds to slaughter/hunt [param kind] at generic speed.
static func get_animal_kill_time(kind: StringName) -> float:
	var damage: float = get_animal_strike_damage(kind)
	if damage <= 0.0:
		return 0.0
	var hits: int = int(ceilf(get_animal_max_health(kind) / damage))
	return float(hits) * get_animal_strike_interval(kind)


static func get_tree_chop_hits(variant: StringName) -> int:
	var hits: Variant = TREE_CHOP_HITS.get(variant, TREE_CHOP_HITS.get(DEFAULT_TREE_SPECIES))
	return int(hits)


## Worker effort in seconds to fell a species tree at generic speed.
static func get_tree_chop_time(variant: StringName) -> float:
	return float(get_tree_chop_hits(variant)) * TREE_CHOP_STRIKE_INTERVAL


## Pre-harvest strike category for FX/events (chop/slaughter/hunt) or &"".
static func get_strike_kind(kind: StringName, stage: StringName) -> StringName:
	if kind == &"tree" and stage == STAGE_STANDING:
		return STRIKE_CHOP
	if stage == STAGE_ALIVE and ANIMAL_RULES.has(kind):
		var rule: Dictionary = ANIMAL_RULES[kind] as Dictionary
		return rule.get("strike_kind", STRIKE_HUNT) as StringName
	return &""


## Strike category derived from the kind alone (valid even after the final
## strike already moved the node into carcass/felled stage).
static func get_strike_kind_for_kind(kind: StringName) -> StringName:
	if kind == &"tree":
		return STRIKE_CHOP
	if ANIMAL_RULES.has(kind):
		var rule: Dictionary = ANIMAL_RULES[kind] as Dictionary
		return rule.get("strike_kind", STRIKE_HUNT) as StringName
	return &""


static func get_regrow_seconds(kind: StringName) -> float:
	return REGROW_SECONDS if kind == &"berry" else 0.0


## Resource kind carried/deposited when gathering from [param kind].
static func get_gathered_kind(kind: StringName) -> StringName:
	if WOOD_YIELD_KINDS.has(kind):
		return &"wood"
	if IRON_YIELD_KINDS.has(kind):
		return &"iron"
	return kind


## Inventory kind banked on delivery for a gathered kind.
static func get_deposit_kind(gathered_kind: StringName) -> StringName:
	if FOOD_YIELD_KINDS.has(gathered_kind):
		return &"food"
	return get_gathered_kind(gathered_kind)


## Presentation model keys; carcasses/log piles have dedicated fallbacks.
static func get_model_key(kind: StringName, variant: StringName, stage: StringName) -> StringName:
	if kind == &"logs":
		return &"resource.wood"
	if stage == STAGE_CARCASS and CARCASS_DISPLAY_NAMES.has(kind):
		return StringName("resource.%s_carcass" % String(kind))
	if kind == &"tree":
		return StringName("resource.tree_%s" % String(variant))
	if kind == &"sapling":
		var sapling_species: String = String(variant) if TREE_CHOP_HITS.has(variant) else String(DEFAULT_TREE_SPECIES)
		return StringName("resource.sapling_%s" % sapling_species)
	return StringName("resource.%s" % String(kind))


static func get_display_name(kind: StringName, variant: StringName, stage: StringName) -> String:
	if stage == STAGE_CARCASS and CARCASS_DISPLAY_NAMES.has(kind):
		return String(CARCASS_DISPLAY_NAMES[kind])
	if kind == &"sapling":
		return TreePlantingRules.get_sapling_display_name(variant)
	if kind == &"tree":
		var tree_names: Dictionary = {
			&"pine": "Pine Tree", &"oak": "Oak Tree", &"birch": "Birch Tree", &"maple": "Maple Tree",
		}
		var tree_name: Variant = tree_names.get(variant)
		if tree_name != null:
			return String(tree_name)
	return String(KIND_DISPLAY_NAMES.get(kind, String(kind).capitalize()))


## Player-facing feedback line emitted when an animal is slaughtered/hunted/slain.
static func get_kill_feedback(kind: StringName, by_combat: bool) -> String:
	var display: String = String(KIND_DISPLAY_NAMES.get(kind, String(kind).capitalize()))
	if by_combat:
		return "%s slain." % display
	if kind == &"sheep":
		return "%s slaughtered." % display
	if kind == &"boar":
		return "%s slain." % display
	return "%s hunted." % display


## Self-check used by unit tests: returns human-readable problems (empty = ok).
static func validate_rules() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	for kind: StringName in ALL_KINDS:
		if not KIND_DISPLAY_NAMES.has(kind):
			errors.append("missing display name for %s" % String(kind))
		var stage: StringName = get_initial_stage(kind)
		if is_animal_kind(kind):
			if stage != STAGE_ALIVE:
				errors.append("%s must start alive" % String(kind))
			if get_animal_max_health(kind) <= 0.0:
				errors.append("%s needs positive health" % String(kind))
			if get_animal_strike_damage(kind) <= 0.0 or get_animal_strike_interval(kind) <= 0.0:
				errors.append("%s needs positive strike damage/interval" % String(kind))
			if get_animal_kill_time(kind) <= 0.0:
				errors.append("%s needs positive kill time" % String(kind))
		elif is_direct_kind(kind):
			if stage != STAGE_INTACT:
				errors.append("%s must start intact" % String(kind))
	for variant: StringName in [&"pine", &"oak", &"birch", &"maple"]:
		if int(TREE_CHOP_HITS.get(variant, 0)) <= 0:
			errors.append("tree species %s needs chop hits" % String(variant))
	if TREE_CHOP_STRIKE_INTERVAL <= 0.0:
		errors.append("tree chop strike interval must be positive")
	if REGROW_SECONDS <= 0.0:
		errors.append("berry regrow seconds must be positive")
	if get_deposit_kind(&"wood") != &"wood" or get_deposit_kind(&"food") != &"food":
		errors.append("deposit mapping broken")
	for food_kind: StringName in [&"berry", &"sheep", &"deer", &"boar", &"fish"]:
		if get_deposit_kind(get_gathered_kind(food_kind)) != &"food":
			errors.append("%s must bank food" % String(food_kind))
	return errors
