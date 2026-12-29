class_name AiProgressionRules
extends RefCounted
## Pure deterministic progression policy helpers for [SkirmishAiController].
## No world/state dependencies so every threshold can be unit-tested without a
## live scene. All age orders: 1 Outpost, 2 Feudal, 3 Castle, 4 Imperial.

const MAX_WORKER_GOAL: int = 12
const MAX_HOUSE_GOAL: int = 10
const ARMY_GOAL_BY_AGE: Array[int] = [5, 6, 8, 12, 18]
const SAVE_ARMY_FLOOR_BY_AGE: Array[int] = [2, 2, 4, 6, 8]
const MIN_ATTACK_BY_AGE: Array[int] = [5, 5, 6, 8, 10]
const MAX_FAILED_WAVE_PENALTY: int = 4
const MAX_TIME_ARMY_BONUS: int = 6
const HOARD_SPEND_THRESHOLD: int = 420
const FARM_GOAL_BY_AGE: Array[int] = [0, 1, 2, 3, 4]
const FIELDS_PER_FARM_BY_AGE: Array[int] = [1, 1, 2, 3, 4]
const HOUSE_GOAL_BY_AGE: Array[int] = [4, 6, 8, 10, 12]
const PRODUCTION_TARGETS_BY_AGE: Dictionary = {
	&"building.barracks": [1, 1, 1, 2, 3],
	&"building.archery_range": [1, 1, 1, 2, 2],
	&"building.stable": [1, 1, 1, 1, 2],
}


static func worker_goal(profile_target: int, age_order: int, elapsed: float, worker_count: int) -> int:
	var age_goal: int = 5
	if age_order >= 4:
		age_goal = 11
	elif age_order == 3:
		age_goal = 9
	elif age_order == 2:
		age_goal = 7
	elif elapsed >= 240.0:
		age_goal = 6
	var goal: int = maxi(age_goal, profile_target)
	if worker_count <= 2:
		goal = maxi(goal, 4)
	return clampi(goal, 2, MAX_WORKER_GOAL)


static func army_goal(age_order: int, elapsed: float, profile_aggression: float, profile_economy: float) -> int:
	var idx: int = clampi(age_order, 0, ARMY_GOAL_BY_AGE.size() - 1)
	var base: int = ARMY_GOAL_BY_AGE[idx]
	var time_bonus: int = mini(int(maxf(elapsed, 0.0) / 240.0), MAX_TIME_ARMY_BONUS)
	var profile_bonus: int = int(round((profile_aggression - 0.5) * 4.0 - (profile_economy - 0.5) * 1.5))
	return clampi(base + time_bonus + profile_bonus, 4, 32)


static func save_army_floor(age_order: int, elapsed: float, profile_aggression: float) -> int:
	var idx: int = clampi(age_order, 0, SAVE_ARMY_FLOOR_BY_AGE.size() - 1)
	var base: int = SAVE_ARMY_FLOOR_BY_AGE[idx]
	if age_order >= 2 and profile_aggression >= 0.8:
		base += 1
	if elapsed >= 600.0:
		base += 2
	elif elapsed >= 300.0:
		base += 1
	return maxi(base, 2)


static func min_attack_force(
	age_order: int, elapsed: float, base_min: int, failed_waves: int
) -> int:
	var idx: int = clampi(age_order, 0, MIN_ATTACK_BY_AGE.size() - 1)
	var force: int = maxi(base_min, MIN_ATTACK_BY_AGE[idx])
	if elapsed >= 720.0:
		force += 2
	elif elapsed >= 360.0:
		force += 1
	force += mini(maxi(failed_waves, 0) * 2, MAX_FAILED_WAVE_PENALTY)
	return clampi(force, 1, 30)


static func house_goal(age_order: int) -> int:
	var idx: int = clampi(age_order, 0, HOUSE_GOAL_BY_AGE.size() - 1)
	return HOUSE_GOAL_BY_AGE[idx]


static func farm_goal(age_order: int) -> int:
	var idx: int = clampi(age_order, 0, FARM_GOAL_BY_AGE.size() - 1)
	return FARM_GOAL_BY_AGE[idx]


static func fields_per_farm_goal(age_order: int) -> int:
	var idx: int = clampi(age_order, 0, FIELDS_PER_FARM_BY_AGE.size() - 1)
	return FIELDS_PER_FARM_BY_AGE[idx]


static func production_building_target(building_id: StringName, base_count: int, age_order: int) -> int:
	if not PRODUCTION_TARGETS_BY_AGE.has(building_id):
		return base_count
	var values: Array = PRODUCTION_TARGETS_BY_AGE[building_id] as Array
	var idx: int = clampi(age_order, 0, values.size() - 1)
	return maxi(base_count, int(values[idx]))


## True when a unit/tech/worker purchase may proceed while banking an age
## advance: the resource cost must not drop any age-priced resource below
## [param min_fraction] of its remaining age cost. Non-age resources are free.
static func can_spend_keeping_age_fraction(
	resources: Dictionary, cost: Dictionary, age_cost: Dictionary, min_fraction: float
) -> bool:
	var fraction: float = clampf(min_fraction, 0.0, 1.0)
	for raw_kind: Variant in age_cost.keys():
		var kind: StringName = StringName(String(raw_kind))
		var required: int = maxi(int(age_cost[raw_kind]), 0)
		if required <= 0:
			continue
		var spent: int = maxi(int(cost.get(kind, 0)), 0)
		var available: int = int(resources.get(kind, 0))
		if available < spent:
			return false
		if spent <= 0:
			continue
		var floor_amount: int = ceili(float(required) * fraction)
		if available - spent < floor_amount:
			return false
	return true


## True when spending [param cost] would take a resource still missing for the
## next required building ([param pending_cost], [param resources]). Prevents
## techs/units/workers from starving a banked Barracks/Blacksmith/Workshop.
static func cost_preserves_pending_building(
	cost: Dictionary, resources: Dictionary, pending_cost: Dictionary
) -> bool:
	for raw_kind: Variant in pending_cost.keys():
		var kind: StringName = StringName(String(raw_kind))
		var needed: int = maxi(int(pending_cost[raw_kind]), 0)
		if needed <= 0:
			continue
		var spent: int = maxi(int(cost.get(kind, 0)), 0)
		if spent <= 0:
			continue
		var available: int = int(resources.get(kind, 0))
		if available >= needed:
			continue
		if spent > 0:
			return false
	return true


## True when the AI should train more field army now. [param saving] means the
## age/required-building bank is in progress: then only the defensive floor is
## trained so income keeps flowing toward the age. Outside saving the AI fills
## the scaling goal and keeps spending surplus above the hoard threshold.
static func should_train_army(
	fighters: int, army_goal: int, save_floor: int, saving: bool,
	total_resources: int, advancing_wave: bool
) -> bool:
	if saving:
		return fighters < save_floor
	if fighters < army_goal:
		return true
	if advancing_wave:
		return true
	return total_resources >= HOARD_SPEND_THRESHOLD


## Hysteresis for Miner gold mode: switch on below the gold goal, stay on until
## a comfortable buffer above it so unit/tech spending does not thrash miners.
static func next_miner_gold_mode(current_mode: bool, gold: int, gold_goal: int) -> bool:
	if gold_goal <= 0:
		return false
	if current_mode:
		return gold < gold_goal + maxi(40, gold_goal / 4)
	return gold < gold_goal


## Wood/food split for flexible (non-Miner) workers. Conservative early game,
## food-heavy while banking a food-priced age, wood floor of 1-2.
static func worker_food_wood_split(
	flex_count: int, wants_food: bool, saving_age: bool, post_outpost: bool,
	wood_stock: int, wood_need: int, saving_food_age: bool
) -> Dictionary:
	var desired: Dictionary = {&"wood": 0, &"food": 0}
	if flex_count <= 0:
		return desired
	if not wants_food:
		desired[&"wood"] = flex_count
		return desired
	if flex_count == 1:
		desired[&"wood"] = 1
		return desired
	if flex_count == 2:
		desired[&"wood"] = 1
		desired[&"food"] = 1
		return desired
	if flex_count == 3:
		var wood_slots: int = 2
		if saving_age or post_outpost:
			wood_slots = 1
		elif wood_stock >= wood_need:
			wood_slots = 1
		desired[&"wood"] = wood_slots
		desired[&"food"] = flex_count - wood_slots
		return desired
	var food_slots: int = 3 if flex_count >= 5 else 2
	var min_wood: int = 2
	if saving_food_age:
		food_slots = maxi(food_slots, int(ceil(float(flex_count) * 0.6)))
		food_slots = clampi(food_slots, 2, maxi(flex_count - 1, 1))
		min_wood = 1
	desired[&"food"] = mini(food_slots, maxi(flex_count - min_wood, 1))
	desired[&"wood"] = maxi(flex_count - int(desired[&"food"]), min_wood)
	return desired


## Placement search rotation: failed placement index advances the starting
## angle step deterministically so a rejected cell is not retried first.
static func rotated_angle_step(start_step: int, offset: int, steps: int) -> int:
	if steps <= 0:
		return 0
	return posmod(start_step + offset, steps)
