class_name PureCombatRevealRules
extends RefCounted
## Tur 6 pure-combat (territory disabled) closure rule: after 13:00 all
## remaining buildings are revealed and AI late-push hunts them directly so
## matches cannot stall on hidden/isolated structures.

const REVEAL_SECONDS: float = 780.0
## Pure-combat closure also exposes revealed structures to total-war damage so
## low-army stalemates resolve naturally through TC destruction + collapse.
const REVEALED_BUILDING_DAMAGE_MULTIPLIER: float = 8.0


static func building_damage_multiplier(active: bool) -> float:
	return REVEALED_BUILDING_DAMAGE_MULTIPLIER if active else 1.0


static func is_active(territory_enabled: bool, elapsed_seconds: float) -> bool:
	if territory_enabled or not is_finite(elapsed_seconds):
		return false
	return elapsed_seconds >= REVEAL_SECONDS
