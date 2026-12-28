class_name RepairRules
extends RefCounted
## Pure, server-authoritative repair cost and speed rules.
##
## Repairs are paid up front for the health missing when the order is issued:
## - Cost per resource kind is `ceil(original_cost * missing_fraction * 0.5)`,
##   so a full 0 -> max repair costs half of a new building and any partial
##   repair is strictly cheaper than the proportional share of a rebuild
##   (capped at 50% of the original cost).
## - Work uses each worker's effective build power scaled to half the building's
##   construction rate (`max_health / build_time_seconds * 0.5` HP/s), so a full
##   repair takes twice as long as building the same structure per worker.
##   Repair is therefore resource-efficient but slower than rebuilding and can
##   never be used as a free or faster reset.

const COST_FRACTION: float = 0.5
const SPEED_MULTIPLIER: float = 0.5
const DAMAGE_EPSILON: float = 0.001


## True when [param current_health] is meaningfully below [param max_health].
static func is_damaged(current_health: float, max_health: float) -> bool:
	if not is_finite(current_health) or not is_finite(max_health) or max_health <= 0.0:
		return false
	return current_health < max_health - DAMAGE_EPSILON


## Missing health clamped to [0, max_health]; 0 for invalid inputs.
static func missing_health(current_health: float, max_health: float) -> float:
	if not is_finite(current_health) or not is_finite(max_health) or max_health <= 0.0:
		return 0.0
	return clampf(max_health - current_health, 0.0, max_health)


## Up-front repair cost for restoring the health missing right now. Preserves
## the resource key style/type of [param base_cost] and only includes positive
## rounded-up amounts (never free for any positive damage on a priced kind).
static func repair_cost(base_cost: Dictionary, current_health: float, max_health: float) -> Dictionary:
	var result: Dictionary = {}
	if base_cost.is_empty() or max_health <= 0.0 or not is_finite(max_health):
		return result
	var missing: float = missing_health(current_health, max_health)
	if missing <= DAMAGE_EPSILON:
		return result
	var fraction: float = clampf(missing / max_health, 0.0, 1.0)
	for raw_kind: Variant in base_cost.keys():
		var key_type: int = typeof(raw_kind)
		if key_type != TYPE_STRING and key_type != TYPE_STRING_NAME:
			continue
		var raw_amount: Variant = base_cost[raw_kind]
		if not (raw_amount is int or raw_amount is float):
			continue
		var base_amount: float = float(raw_amount)
		if not is_finite(base_amount) or base_amount <= 0.0:
			continue
		var amount: int = int(ceilf(base_amount * fraction * COST_FRACTION - 0.000001))
		if amount > 0:
			result[raw_kind] = amount
	return result


## Base repair rate in HP per second for one unit of total build power.
static func base_rate_per_second(max_health: float, build_time_seconds: float) -> float:
	if not is_finite(max_health) or not is_finite(build_time_seconds):
		return 0.0
	if max_health <= 0.0 or build_time_seconds <= 0.0:
		return 0.0
	return (max_health / build_time_seconds) * SPEED_MULTIPLIER


## Repair rate in HP per second for a crew with [param total_build_power].
static func rate_per_second(
	max_health: float, build_time_seconds: float, total_build_power: float
) -> float:
	if not is_finite(total_build_power) or total_build_power <= 0.0:
		return 0.0
	return base_rate_per_second(max_health, build_time_seconds) * total_build_power


## HP restored by [param total_build_power] over [param delta] seconds.
static func heal_for_delta(
	max_health: float, build_time_seconds: float, total_build_power: float, delta: float
) -> float:
	if not is_finite(delta) or delta <= 0.0:
		return 0.0
	return rate_per_second(max_health, build_time_seconds, total_build_power) * delta


## Seconds one generic build-power worker needs to restore [param missing_hp].
static func estimate_seconds(
	max_health: float, build_time_seconds: float, missing_hp: float, total_build_power: float = 1.0
) -> float:
	var rate: float = rate_per_second(max_health, build_time_seconds, total_build_power)
	if rate <= 0.0 or not is_finite(missing_hp) or missing_hp <= 0.0:
		return 0.0
	return missing_hp / rate
