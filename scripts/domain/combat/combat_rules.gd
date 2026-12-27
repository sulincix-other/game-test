class_name CombatRules
extends RefCounted
## Pure, renderer-free melee combat rules.
##
## Shared by the local-host authoritative [CombatService] and unit tests. Every
## helper is static, deterministic and free of scene-tree or UI dependencies.


## Horizontal (XZ) distance between two world positions. Height is ignored.
static func flat_distance(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)


## True when [param target_position] lies within [param attack_range] of
## [param attacker_position] on the XZ plane. Non-positive or non-finite ranges
## and non-finite positions never count as in range.
static func is_in_attack_range(attacker_position: Vector3, target_position: Vector3, attack_range: float) -> bool:
	if not is_finite(attack_range) or attack_range <= 0.0:
		return false
	if not attacker_position.is_finite() or not target_position.is_finite():
		return false
	return flat_distance(attacker_position, target_position) <= attack_range


## Owners are hostile only when both are valid (non-zero) and different.
static func is_hostile(attacker_owner_id: int, target_owner_id: int) -> bool:
	if attacker_owner_id == 0 or target_owner_id == 0:
		return false
	return attacker_owner_id != target_owner_id


## Base damage for one melee hit. Null definitions and non-positive or
## non-finite damage values deal nothing.
static func compute_damage(definition: HeroDefinition) -> float:
	if definition == null:
		return 0.0
	if not is_finite(definition.attack_damage) or definition.attack_damage <= 0.0:
		return 0.0
	return definition.attack_damage
