class_name LargeMatchClosureRules
extends RefCounted
## Large-match (5+ players) territory-mode closure escalation.
##
## Big FFA matches have many Town Centers spread across wide maps; after the
## 9:00 late push they can still trade bases for several minutes. This rule
## scales building damage for 5+ player matches in territory mode only:
## 9:00 x2, 10:00 x4, 11:00 x8. Matches with fewer than five active seats and
## pure-combat matches (already covered by [PureCombatRevealRules] from
## 13:00) are unaffected.

const MIN_PLAYERS: int = 5
const STAGE_1_SECONDS: float = 540.0
const STAGE_2_SECONDS: float = 600.0
const STAGE_3_SECONDS: float = 660.0
const STAGE_1_MULTIPLIER: float = 2.0
const STAGE_2_MULTIPLIER: float = 4.0
const STAGE_3_MULTIPLIER: float = 8.0


static func is_active(active_players: int, territory_enabled: bool, elapsed: float) -> bool:
	if active_players < MIN_PLAYERS or not territory_enabled:
		return false
	if not is_finite(elapsed):
		return false
	return elapsed >= STAGE_1_SECONDS


static func building_damage_multiplier(
	active_players: int, territory_enabled: bool, elapsed: float
) -> float:
	if not is_active(active_players, territory_enabled, elapsed):
		return 1.0
	if elapsed >= STAGE_3_SECONDS:
		return STAGE_3_MULTIPLIER
	if elapsed >= STAGE_2_SECONDS:
		return STAGE_2_MULTIPLIER
	return STAGE_1_MULTIPLIER
