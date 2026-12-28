class_name TreePlantingRules
extends RefCounted
## Pure, presentation-free rules for the sapling planting mechanic.
##
## Players spend a small amount of food (meat) to plant a species sapling.
## Saplings are walk-through (no land blocker) and grow for [constant GROW_SECONDS]
## before becoming a normal standing, harvestable tree of the same species.
## The world owns spending, spacing checks, timers and entity mutation; this
## class only holds tuning, deterministic species selection and formatting.

const FOOD_COST: int = 25
const GROW_SECONDS: float = 180.0
const MAX_SAPLINGS_PER_PLAYER: int = 50
## Minimum centre distance from buildings, units and other resource nodes when
## planting. Saplings are walk-through but still need visible breathing room.
const MIN_ENTITY_CLEARANCE: float = 1.6
## Extra spacing required between two planted saplings.
const MIN_SAPLING_SPACING: float = 1.4
const MIN_BOUNDS_INSET: float = 1.5
## The planting Worker must walk to within this planar distance of the target
## before the server spends food and spawns the sapling.
const WORKER_REACH: float = 0.75
const REASON_NOT_ENOUGH_RESOURCES: StringName = &"not_enough_resources"
const REASON_INVALID_POSITION: StringName = &"invalid_position"
const REASON_POSITION_BLOCKED: StringName = &"position_blocked"
const REASON_TOO_CLOSE: StringName = &"too_close"
const REASON_SAPLING_LIMIT: StringName = &"sapling_limit"
const REASON_NO_WORKER: StringName = &"no_worker"
const REASON_MATCH_OVER: StringName = &"match_over"
const REASON_INVALID_PLAYER: StringName = &"invalid_player"

const SPECIES_ORDER: Array[StringName] = [&"pine", &"oak", &"birch", &"maple"]
const SPECIES_WOOD_YIELD: Dictionary = {
	&"pine": 160,
	&"oak": 195,
	&"birch": 145,
	&"maple": 175,
}
const SPECIES_DISPLAY_NAMES: Dictionary = {
	&"pine": "Pine Sapling",
	&"oak": "Oak Sapling",
	&"birch": "Birch Sapling",
	&"maple": "Maple Sapling",
}
const FEEDBACK_PLANTED_FORMAT: String = "Sapling planted (%d food). Matures in %s."
const FEEDBACK_MATURED_FORMAT: String = "Sapling matured into a %s."
const FEEDBACK_NOT_ENOUGH: String = "Not enough food to plant a sapling (%d food needed)."
const FEEDBACK_INVALID_POSITION: String = "Cannot plant there. Choose dry land inside the battlefield."
const FEEDBACK_POSITION_BLOCKED: String = "Cannot plant there. The ground is blocked."
const FEEDBACK_TOO_CLOSE: String = "Too close to another building, unit or resource."
const FEEDBACK_LIMIT: String = "Sapling limit reached (%d active saplings)."
const FEEDBACK_HEADING: String = "Worker heading to plant a neutral sapling."
const FEEDBACK_NO_WORKER: String = "Select at least one Worker to plant a sapling."
const FEEDBACK_NO_LAND_WORKER: String = "Ships cannot plant trees."


## Resource cost dictionary for one sapling (food = meat stockpile).
static func get_cost() -> Dictionary:
	return {&"food": FOOD_COST}


## True when this species id is one of the four supported tree species.
static func is_valid_species(species: StringName) -> bool:
	return SPECIES_ORDER.has(species)


## Deterministic species choice for a planted position (stable across peers).
static func species_for_position(position: Vector3, salt: int = 0) -> StringName:
	if not is_finite(position.x) or not is_finite(position.z):
		return &"pine"
	var qx: int = roundi(position.x * 10.0)
	var qz: int = roundi(position.z * 10.0)
	var mixed: int = (qx * 374761393) ^ (qz * 668265263) ^ (salt * 2147483647)
	mixed = (mixed ^ (mixed >> 13)) * 1274126177
	mixed = mixed & 0x7fffffff
	return SPECIES_ORDER[mixed % SPECIES_ORDER.size()]


## Wood yield once a sapling of [param species] matures into a tree.
static func get_mature_wood_amount(species: StringName) -> int:
	var amount: Variant = SPECIES_WOOD_YIELD.get(species, SPECIES_WOOD_YIELD[&"pine"])
	return maxi(int(amount), 1)


static func get_sapling_display_name(species: StringName) -> String:
	return String(SPECIES_DISPLAY_NAMES.get(species, "Sapling"))


## "m:ss" duration text for tooltips/status ("3:00", "0:45").
static func format_duration(seconds: float) -> String:
	var safe: int = maxi(int(ceilf(maxf(seconds, 0.0))), 0)
	return "%d:%02d" % [safe / 60, safe % 60]


static func format_grow_time() -> String:
	return format_duration(GROW_SECONDS)


static func get_planted_feedback(cost_food: int) -> String:
	return FEEDBACK_PLANTED_FORMAT % [maxi(cost_food, 0), format_grow_time()]


static func get_matured_feedback(species: StringName) -> String:
	var species_name: String = String(species).capitalize()
	return FEEDBACK_MATURED_FORMAT % species_name


static func get_not_enough_feedback() -> String:
	return FEEDBACK_NOT_ENOUGH % FOOD_COST


static func get_limit_feedback() -> String:
	return FEEDBACK_LIMIT % MAX_SAPLINGS_PER_PLAYER


static func get_heading_feedback() -> String:
	return FEEDBACK_HEADING


static func get_no_worker_feedback() -> String:
	return FEEDBACK_NO_WORKER


static func get_no_land_worker_feedback() -> String:
	return FEEDBACK_NO_LAND_WORKER


## Plain read-only status line for the HUD selection card.
static func format_sapling_status(seconds_remaining: float) -> String:
	var left: int = maxi(int(ceilf(maxf(seconds_remaining, 0.0))), 0)
	if left <= 0:
		return "Sapling  ·  maturing now"
	return "Sapling  ·  grows into a tree in %s" % format_duration(float(left))


## Self-check used by unit tests: returns human-readable problems (empty = ok).
static func validate_rules() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if FOOD_COST <= 0:
		errors.append("food cost must be positive")
	if GROW_SECONDS <= 0.0 or not is_finite(GROW_SECONDS):
		errors.append("grow seconds must be positive and finite")
	if MAX_SAPLINGS_PER_PLAYER <= 0:
		errors.append("sapling cap must be positive")
	if WORKER_REACH <= 0.0 or not is_finite(WORKER_REACH):
		errors.append("worker reach must be positive and finite")
	if SPECIES_ORDER.is_empty() or SPECIES_ORDER.size() != SPECIES_WOOD_YIELD.size():
		errors.append("every species needs a wood yield")
	for species: StringName in SPECIES_ORDER:
		if get_mature_wood_amount(species) <= 0:
			errors.append("%s needs positive wood yield" % String(species))
		if not SPECIES_DISPLAY_NAMES.has(species):
			errors.append("%s needs a display name" % String(species))
		if species_for_position(Vector3.ZERO) != species and SPECIES_ORDER.size() == 1:
			errors.append("single species selection broken")
	return errors
