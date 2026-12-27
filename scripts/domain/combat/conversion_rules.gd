class_name ConversionRules
extends RefCounted
## Pure, renderer-free rules for the Priest conversion ability.
##
## All helpers are static and deterministic so both the authoritative
## [ConversionService] and unit tests share the same eligibility, range, timing
## and cooldown math. Reasons are StringName constants so service signals and
## tests never drift on free-form strings.

const CHANNEL_EPSILON: float = 0.0001

const REASON_INVALID_PRIEST: StringName = &"invalid_priest"
const REASON_NOT_OWNER: StringName = &"not_owner"
const REASON_PRIEST_DEAD: StringName = &"priest_dead"
const REASON_NOT_A_PRIEST: StringName = &"not_a_priest"
const REASON_PRIEST_CHANNELING: StringName = &"priest_channeling"
const REASON_COOLDOWN: StringName = &"cooldown"
const REASON_INVALID_TARGET: StringName = &"invalid_target"
const REASON_TARGET_NOT_ENEMY: StringName = &"target_not_enemy"
const REASON_TARGET_DEAD: StringName = &"target_dead"
const REASON_TARGET_NOT_CONVERTIBLE: StringName = &"target_not_convertible"
const REASON_TARGET_RESERVED: StringName = &"target_reserved"
const REASON_TARGET_CONVERTED: StringName = &"target_converted"
const REASON_OUT_OF_RANGE: StringName = &"out_of_range"
const REASON_ORDER_CHANGED: StringName = &"order_changed"
const REASON_TARGET_OUT_OF_RANGE: StringName = &"target_out_of_range"
const REASON_TARGET_DIED: StringName = &"target_died"
const REASON_PRIEST_DIED: StringName = &"priest_died"
const REASON_TARGET_OWNER_CHANGED: StringName = &"target_owner_changed"


## True when [param definition] describes a land, non-worker unit that is not
## itself a converter (priests are immune to conversion) and can be converted.
static func is_convertible_unit(definition: UnitDefinition) -> bool:
	if definition == null:
		return false
	if definition.is_naval():
		return false
	if definition.is_worker():
		return false
	if definition.can_convert:
		return false
	if not is_finite(definition.max_health) or definition.max_health <= 0.0:
		return false
	return true


## Flat XZ distance check (ignores Y) with optional grace [param tolerance].
## Negative range or any non-finite input returns false.
static func is_within_range(a: Vector3, b: Vector3, range_m: float, tolerance: float = 0.0) -> bool:
	if not _is_finite_vec(a) or not _is_finite_vec(b):
		return false
	if not is_finite(range_m) or not is_finite(tolerance):
		return false
	if range_m < 0.0:
		return false
	var limit: float = range_m + tolerance
	if limit < 0.0:
		return false
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz) <= limit


## True once the channel has run for the full duration (small epsilon for
## float accumulation). Non-positive or non-finite durations never complete.
static func is_channel_complete(elapsed: float, channel_seconds: float) -> bool:
	if not is_finite(elapsed) or not is_finite(channel_seconds):
		return false
	if channel_seconds <= 0.0:
		return false
	return elapsed >= channel_seconds - CHANNEL_EPSILON


## Clamps a cooldown value into [0, +inf). Non-finite input becomes 0.
static func clamp_cooldown(value: float) -> float:
	if not is_finite(value) or value <= 0.0:
		return 0.0
	return value


## True when a converted unit's remaining conversion time runs out this step.
static func should_revert(remaining_seconds: float, delta: float) -> bool:
	if not is_finite(remaining_seconds) or not is_finite(delta):
		return false
	return remaining_seconds - delta <= 0.0


## Advances a cooldown timer by [param delta] bounded to [0, cooldown_seconds].
static func roll_cooldown(cooldown_seconds: float, remaining_seconds: float, delta: float) -> float:
	var ceiling: float = clamp_cooldown(cooldown_seconds)
	if ceiling <= 0.0:
		return 0.0
	var remaining: float = clampf(clamp_cooldown(remaining_seconds), 0.0, ceiling)
	var step: float = delta if is_finite(delta) and delta > 0.0 else 0.0
	return clampf(remaining - step, 0.0, ceiling)


static func _is_finite_vec(value: Vector3) -> bool:
	return is_finite(value.x) and is_finite(value.y) and is_finite(value.z)
