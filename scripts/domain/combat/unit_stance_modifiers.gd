class_name UnitStanceModifiers
extends RefCounted
## Formation and tactical modifiers for units in stances.
##
## Provides bonuses (or penalties) for units based on their stance,
## morale state, and tactical positioning (grouped, flanked, defending structure, etc).
## All calculations are deterministic and free of scene dependencies.

const MIN_FORMATION_SIZE: int = 3
const GROUPED_DAMAGE_MULTIPLIER: float = 1.08  # +8% when in formation
const GROUPED_DEFENSE_MULTIPLIER: float = 1.12  # +12% damage reduction when grouped
const GROUPED_MORALE_BONUS: float = 5.0  # +5 morale per ally in formation (max 20)
const GROUPED_MORALE_MAX: float = 20.0  # Morale cap from grouping

const DEFEND_POSITION_MULTIPLIER: float = 1.15  # +15% defense when defending structure
const DEFEND_MORALE_BONUS: float = 8.0  # +8 morale when defending own building
const PATROL_ENGAGEMENT_PENALTY: float = 0.90  # -10% damage when patrol encounters enemy
const AGGRESSIVE_STANCE_DAMAGE_BONUS: float = 1.05  # +5% damage in aggressive stance


## Checks if a unit group is formation-eligible (3+ nearby allies).
static func is_in_formation(unit_id: int, ally_ids: Array[int], formation_radius: float = 8.0) -> bool:
	if not ally_ids.has(unit_id):
		return false
	var nearby_count: int = 0
	for ally_id: int in ally_ids:
		if ally_id != unit_id:
			nearby_count += 1
	return nearby_count >= maxi(0, MIN_FORMATION_SIZE - 1)


## Damage multiplier based on stance and formation state.
## - AGGRESSIVE: +5% damage
## - DEFEND: no bonus (defensive focus)
## - PATROL: -10% penalty when encountering enemies
## Stacked with morale penalties if applicable.
static func get_stance_damage_modifier(
	stance: StringName,
	in_formation: bool = false,
	morale_state: StringName = MoraleRules.STATE_STEADY
) -> float:
	var base: float = 1.0
	
	match stance:
		CombatStance.AGGRESSIVE:
			base = AGGRESSIVE_STANCE_DAMAGE_BONUS
		CombatStance.PATROL:
			base = PATROL_ENGAGEMENT_PENALTY
		_:
			base = 1.0
	
	if in_formation:
		base *= GROUPED_DAMAGE_MULTIPLIER
	
	# Morale penalties apply on top
	var morale_mult: float = MoraleRules.get_damage_multiplier(morale_state)
	return base * morale_mult


## Armor/damage-taken reduction when defending or in formation.
static func get_defense_modifier(
	stance: StringName,
	in_formation: bool = false,
	defending_own_building: bool = false
) -> float:
	var base: float = 1.0
	
	if stance == CombatStance.DEFEND:
		base = 1.0 / DEFEND_POSITION_MULTIPLIER
	
	if defending_own_building and stance == CombatStance.DEFEND:
		base *= 0.95  # Additional 5% reduction when defending own structure
	
	if in_formation:
		base *= (1.0 / GROUPED_DEFENSE_MULTIPLIER)
	
	return clampf(base, 0.5, 1.0)


## Morale bonuses from tactical state.
static func get_tactical_morale_bonus(
	stance: StringName,
	in_formation: bool = false,
	nearby_ally_count: int = 0,
	defending_own_building: bool = false
) -> float:
	var bonus: float = 0.0
	
	# Grouped units get morale bonus (capped)
	if in_formation and nearby_ally_count > 0:
		var group_bonus: float = minf(
			float(nearby_ally_count) * GROUPED_MORALE_BONUS,
			GROUPED_MORALE_MAX
		)
		bonus += group_bonus
	
	# Defending own structure gives morale boost
	if defending_own_building and stance == CombatStance.DEFEND:
		bonus += DEFEND_MORALE_BONUS
	
	return bonus


## Movement speed multiplier based on stance and morale.
## Stacked with morale penalties.
static func get_movement_speed_modifier(
	stance: StringName,
	morale_state: StringName = MoraleRules.STATE_STEADY
) -> float:
	# Morale applies primary movement penalty/bonus
	var morale_mult: float = MoraleRules.get_move_speed_multiplier(morale_state)
	
	# Stance doesn't add additional movement modifiers
	# (preserve existing morale as primary movement driver)
	return morale_mult


## Can the unit act/attack based on morale state?
static func can_act_in_state(morale_state: StringName) -> bool:
	return MoraleRules.can_act(morale_state)


## Detailed modifier breakdown for diagnostics/HUD.
static func get_full_modifiers(
	unit_id: int,
	stance: StringName,
	morale_value: float,
	morale_state: StringName = &"",
	in_formation: bool = false,
	nearby_ally_count: int = 0,
	defending_own_building: bool = false
) -> Dictionary:
	var resolved_morale_state: StringName = morale_state
	if not MoraleRules.STATES.has(morale_state):
		resolved_morale_state = MoraleRules.get_state(morale_value)
	
	var is_valid_stance: bool = CombatStance.is_valid(stance)
	var effective_stance: StringName = CombatStance.normalize(stance)
	
	return {
		"unit_id": unit_id,
		"stance": effective_stance,
		"morale_value": MoraleRules.clamp_morale(morale_value),
		"morale_state": resolved_morale_state,
		"in_formation": in_formation,
		"nearby_allies": nearby_ally_count,
		"defending_own_building": defending_own_building,
		
		"damage_multiplier": get_stance_damage_modifier(effective_stance, in_formation, resolved_morale_state),
		"damage_taken_multiplier": get_defense_modifier(effective_stance, in_formation, defending_own_building),
		"movement_speed_multiplier": get_movement_speed_modifier(effective_stance, resolved_morale_state),
		"tactical_morale_bonus": get_tactical_morale_bonus(effective_stance, in_formation, nearby_ally_count, defending_own_building),
		"can_act": can_act_in_state(resolved_morale_state),
		
		"formation_eligible": in_formation,
		"stance_valid": is_valid_stance,
	}
