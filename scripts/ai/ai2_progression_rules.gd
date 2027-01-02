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


## Castle-priority weight after reaching Feudal (age order 2): 1.25x.
static func age_up_weight(age_order: int) -> float:
	return 1.25 if age_order == 2 else 1.0

## Age-Up Reserve Lock: from 5:30 onward a Feudal AI that already banked >=85%
## of the Castle cost stops spending on normal soldiers and saves the last 15%
## so it cannot loop endless unit production instead of aging up.
const AGE_RESERVE_LOCK_SECONDS: float = 330.0
const AGE_RESERVE_LOCK_FRACTION: float = 0.85

static func should_lock_age_reserve(
	age_order: int,
	elapsed: float,
	resources: Dictionary,
	age_cost: Dictionary,
	base_under_heavy_attack: bool = false
) -> bool:
	if age_order != 2 or elapsed < AGE_RESERVE_LOCK_SECONDS or base_under_heavy_attack:
		return false
	if age_cost.is_empty():
		return false
	var has_cost: bool = false
	for raw_kind: Variant in age_cost.keys():
		var kind: StringName = StringName(String(raw_kind))
		var required: int = maxi(int(age_cost[raw_kind]), 0)
		if required <= 0:
			continue
		has_cost = true
		var threshold: int = ceili(float(required) * AGE_RESERVE_LOCK_FRACTION)
		if int(resources.get(kind, 0)) < threshold:
			return false
	return has_cost

## Castle bank sprint: from 5:00 in Feudal (while not already advancing) the AI
## holds new army spending at a 2-soldier guard floor and pauses optional
## techs/buildings so the 150-food / 70-gold Castle bank completes before 7:30
## even for pressured or losing seats.
const CASTLE_BANK_SPRINT_SECONDS: float = 300.0
const CASTLE_BANK_GUARD_FLOOR: int = 2


## Combat-only late-game escalation: from 10:00 siege unit production weight is
## 1.8x and the AI resolution push commits to Town Centers so matches end in
## the 9:30-12:00/<=13:00 band naturally.
const LATE_SIEGE_ESCALATION_SECONDS: float = 600.0
const LATE_SIEGE_WEIGHT_MULTIPLIER: float = 1.8

static func siege_weight_multiplier(elapsed: float, combat_only: bool = true) -> float:
	if not combat_only or elapsed < LATE_SIEGE_ESCALATION_SECONDS:
		return 1.0
	return LATE_SIEGE_WEIGHT_MULTIPLIER

## Smooth weighted round-robin production cycle from unique ordered candidates
## and per-id weights. Siege weights use integer tenths (10 = 1.0x, 18 = 1.8x)
## so frequencies stay deterministic and close to the requested ratio.
static func weighted_production_cycle(
	candidates: Array[StringName], weights: Dictionary
) -> Array[StringName]:
	var cycle: Array[StringName] = []
	if candidates.is_empty():
		return cycle
	var int_weights: Dictionary = {}
	var total_weight: int = 0
	for candidate_id: StringName in candidates:
		var weight: int = maxi(roundi(float(weights.get(candidate_id, 1.0)) * 10.0), 1)
		int_weights[candidate_id] = weight
		total_weight += weight
	if total_weight <= 0:
		return candidates.duplicate()
	var current: Dictionary = {}
	for candidate_id: StringName in candidates:
		current[candidate_id] = 0
	for _slot: int in range(total_weight):
		var best_id: StringName = &""
		var best_score: int = -2147483647
		for candidate_id: StringName in candidates:
			var next_score: int = int(current[candidate_id]) + int(int_weights[candidate_id])
			current[candidate_id] = next_score
			if next_score > best_score:
				best_score = next_score
				best_id = candidate_id
		cycle.append(best_id)
		current[best_id] = int(current[best_id]) - total_weight
	return cycle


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
