class_name TacticalAnalysisRules
extends RefCounted
## Pure rules for tactical position analysis: flanking, encirclement, grouping.
##
## These rules detect formations and tactical scenarios that inform AI
## decision-making without graphics or simulation dependencies.

const FLANK_ANGLE_THRESHOLD: float = PI * 0.5  # 90° cone
const ENCIRCLEMENT_ARC_DEGREES: float = 270.0  # Requires 270° coverage
const MIN_ENCIRCLEMENT_UNITS: int = 3


## True when a group is positioned to flank from the side of a defender.
## [param attacker_positions] are positions of attacking units (at least 2).
## [param defender_position] is the target's position.
## [param defender_facing] is the target's facing direction (or current direction).
static func is_flanking_attack(
	attacker_positions: Array[Vector3],
	defender_position: Vector3,
	defender_facing: Vector3 = Vector3.FORWARD,
) -> bool:
	if attacker_positions.size() < 2:
		return false
	if not defender_position.is_finite() or not defender_facing.is_finite():
		return false
	
	var facing: Vector3 = Vector3(defender_facing.x, 0.0, defender_facing.z).normalized()
	if facing.length_squared() < 0.0001:
		facing = Vector3.FORWARD
	
	# Check if any attacker is positioned 70°+ from the defender's forward vector.
	for attacker_pos: Vector3 in attacker_positions:
		if not attacker_pos.is_finite():
			continue
		var to_attacker: Vector3 = (attacker_pos - defender_position)
		to_attacker.y = 0.0
		if to_attacker.length_squared() < 0.0001:
			continue
		to_attacker = to_attacker.normalized()
		
		var dot: float = facing.dot(to_attacker)
		if dot < 0.34:  # ~70° or more off-center (cos(70°) ≈ 0.34)
			return true
	
	return false


## Degree of encirclement (0 to 360°) around the defender.
## Returns the angular span occupied by attackers as seen from the defender's position.
static func get_encirclement_degrees(
	attacker_positions: Array[Vector3],
	defender_position: Vector3,
) -> float:
	if attacker_positions.size() < MIN_ENCIRCLEMENT_UNITS:
		return 0.0
	if not defender_position.is_finite():
		return 0.0
	
	var angles: Array[float] = []
	for attacker_pos: Vector3 in attacker_positions:
		if not attacker_pos.is_finite():
			continue
		var delta: Vector3 = attacker_pos - defender_position
		delta.y = 0.0
		if delta.length_squared() < 0.0001:
			continue
		var angle: float = atan2(delta.z, delta.x)
		angles.append(angle)
	
	if angles.size() < MIN_ENCIRCLEMENT_UNITS:
		return 0.0
	
	angles.sort()
	
	# Find the largest gap between consecutive angles (wrapping around).
	var max_gap: float = 0.0
	for i: int in range(angles.size()):
		var next_i: int = (i + 1) % angles.size()
		var gap: float = angles[next_i] - angles[i]
		if next_i == 0:  # Wraps to first angle
			gap += TAU
		if gap > max_gap:
			max_gap = gap
	
	# Encirclement is the complement of the largest gap.
	var encirclement: float = TAU - max_gap
	return rad_to_deg(encirclement)


## True when the defender is likely encircled (270°+ coverage).
static func is_encircled(
	attacker_positions: Array[Vector3],
	defender_position: Vector3,
) -> bool:
	return get_encirclement_degrees(attacker_positions, defender_position) >= ENCIRCLEMENT_ARC_DEGREES


## Retreat worthiness score (0.0 to 1.0) based on positioning threat.
## Higher score means worse position (more encircled/flanked).
static func compute_retreat_threat_score(
	attacker_positions: Array[Vector3],
	unit_position: Vector3,
	unit_facing: Vector3 = Vector3.FORWARD,
) -> float:
	if attacker_positions.is_empty() or not unit_position.is_finite():
		return 0.0
	
	var score: float = 0.0
	var encircle_deg: float = get_encirclement_degrees(attacker_positions, unit_position)
	
	# Encirclement heavily weights retreat readiness.
	if encircle_deg >= ENCIRCLEMENT_ARC_DEGREES:
		score += 0.6
	elif encircle_deg >= 180.0:
		score += 0.3
	elif encircle_deg >= 90.0:
		score += 0.1
	
	# Flanking also increases threat score.
	if is_flanking_attack(attacker_positions, unit_position, unit_facing):
		score += 0.2
	
	return minf(score, 1.0)
