class_name CollapseRules
extends RefCounted
## Tur 5 natural-collapse rules: once a player loses their last Town Center,
## remaining buildings are "exposed": they take +50% damage (50% armor loss),
## so the opponent can finish the position through normal military play
## instead of an artificial timed concession.

const EXPOSED_DAMAGE_TAKEN_MULTIPLIER: float = 1.5
## Realm collapse window after losing the last Town Center (natural cleanup).
const COLLAPSE_SECONDS: float = 10.0


static func collapse_deadline(exposed_at: float) -> float:
	return exposed_at + COLLAPSE_SECONDS


static func collapse_remaining(deadline: float, now: float) -> float:
	if not is_finite(deadline) or not is_finite(now):
		return 0.0
	return maxf(deadline - now, 0.0)


static func has_collapsed(deadline: float, now: float) -> bool:
	return collapse_remaining(deadline, now) <= 0.0


static func building_damage_multiplier(exposed: bool) -> float:
	return EXPOSED_DAMAGE_TAKEN_MULTIPLIER if exposed else 1.0


static func apply_building_damage(amount: float, exposed: bool) -> float:
	if not is_finite(amount) or amount <= 0.0:
		return 0.0
	return amount * building_damage_multiplier(exposed)
