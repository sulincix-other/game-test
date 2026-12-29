class_name UnitSpacingRules
extends RefCounted
## Pure, deterministic unit-to-unit spacing math (land soldiers and ships).
##
## Keeps body radii data-driven from [UnitDefinition] (role + hull health) so
## infantry, cavalry, siege engines and ships never occupy the same water/land
## space. The world owns position writes, blocker checks and spatial hashing.

## Extra surface clearance added between two unit bodies.
const SEPARATION_GAP: float = 0.06
## Legacy default spatial hash cell size (metres), kept for compatibility.
const GRID_CELL_SIZE: float = 3.0
## Safety margin added to the dynamic tight cell size so the 3x3 neighbourhood
## invariant stays strictly greater than the widest pair distance.
const CELL_SIZE_SAFETY: float = 0.01
## Land spacing cell size: must stay wider than the widest land pair distance
## (siege + siege + gap = 0.70 + 0.70 + 0.06 = 1.46 m < 1.5 m) so a 3x3
## neighbourhood still finds every overlapping pair while cutting density.
## Spatial-hash invariant: cell_size > max_radius_a + max_radius_b + gap keeps
## any overlapping pair within the 3x3 cells scanned around each unit.
const LAND_GRID_CELL_SIZE: float = 1.5
## Naval spacing cell size: wider than the widest naval pair distance
## (2 * NAVAL_MAX_RADIUS + SEPARATION_GAP = 2.82 m).
const NAVAL_GRID_CELL_SIZE: float = 3.0
## Default land body radius for roles without a dedicated profile.
const LAND_DEFAULT_RADIUS: float = 0.40
const LAND_HERO_RADIUS: float = 0.50
const LAND_CAVALRY_RADIUS: float = 0.62
const LAND_SIEGE_RADIUS: float = 0.70
const NAVAL_WORKER_RADIUS: float = 0.80
const NAVAL_MIN_RADIUS: float = 0.82
const NAVAL_MAX_RADIUS: float = 1.38
## Reference hull health for scaling naval body radius (Flagship 560).
const NAVAL_REFERENCE_HEALTH: float = 560.0


static func body_radius(definition: UnitDefinition, is_hero: bool = false) -> float:
	if definition == null:
		return LAND_DEFAULT_RADIUS
	if definition.is_naval():
		if definition.role == &"worker":
			return NAVAL_WORKER_RADIUS
		var health_ratio: float = clampf(definition.max_health / NAVAL_REFERENCE_HEALTH, 0.0, 1.0)
		return lerpf(NAVAL_MIN_RADIUS, NAVAL_MAX_RADIUS, health_ratio)
	if is_hero:
		return LAND_HERO_RADIUS
	match definition.role:
		&"cavalry":
			return LAND_CAVALRY_RADIUS
		&"siege":
			return LAND_SIEGE_RADIUS
		_:
			return LAND_DEFAULT_RADIUS


static func minimum_distance(
	first_definition: UnitDefinition,
	first_is_hero: bool,
	second_definition: UnitDefinition,
	second_is_hero: bool
) -> float:
	return (
		body_radius(first_definition, first_is_hero)
		+ body_radius(second_definition, second_is_hero)
		+ SEPARATION_GAP
	)


## Tightest safe spatial hash cell size for a domain whose widest living body
## radius is [param max_radius]: strictly wider than 2*radius + gap so the 3x3
## neighbourhood cannot miss a potentially overlapping pair.
static func tight_cell_size(max_radius: float, gap: float = SEPARATION_GAP) -> float:
	var safe_radius: float = max_radius if is_finite(max_radius) and max_radius > 0.0 else LAND_DEFAULT_RADIUS
	var safe_gap: float = gap if is_finite(gap) and gap >= 0.0 else SEPARATION_GAP
	return maxf(safe_radius * 2.0 + safe_gap + CELL_SIZE_SAFETY, 0.5)


## Spatial-hash invariant check: [param cell_size] must be strictly wider than
## the widest possible overlapping pair (radius_a + radius_b + gap) so a 3x3
## cell neighbourhood cannot miss a pair.
static func cell_size_covers_pair(
	cell_size: float, first_radius: float, second_radius: float,
	gap: float = SEPARATION_GAP
) -> bool:
	if not is_finite(cell_size) or not is_finite(first_radius) or not is_finite(second_radius) or not is_finite(gap):
		return false
	if cell_size <= 0.0 or first_radius < 0.0 or second_radius < 0.0 or gap < 0.0:
		return false
	return cell_size > first_radius + second_radius + gap


## Pure diagnostic validation of the compiled cell-size constants against the
## widest land/naval body radii. Not called from runtime spacing ticks.
static func validate_grid_invariants() -> Array[String]:
	var errors: Array[String] = []
	if not cell_size_covers_pair(LAND_GRID_CELL_SIZE, LAND_SIEGE_RADIUS, LAND_SIEGE_RADIUS):
		errors.append(
			"LAND_GRID_CELL_SIZE %.2f must exceed siege pair %.2f" % [
				LAND_GRID_CELL_SIZE, LAND_SIEGE_RADIUS * 2.0 + SEPARATION_GAP,
			]
		)
	if not cell_size_covers_pair(NAVAL_GRID_CELL_SIZE, NAVAL_MAX_RADIUS, NAVAL_MAX_RADIUS):
		errors.append(
			"NAVAL_GRID_CELL_SIZE %.2f must exceed naval pair %.2f" % [
				NAVAL_GRID_CELL_SIZE, NAVAL_MAX_RADIUS * 2.0 + SEPARATION_GAP,
			]
		)
	if not cell_size_covers_pair(GRID_CELL_SIZE, LAND_SIEGE_RADIUS, LAND_SIEGE_RADIUS):
		errors.append(
			"GRID_CELL_SIZE %.2f must exceed siege pair %.2f" % [
				GRID_CELL_SIZE, LAND_SIEGE_RADIUS * 2.0 + SEPARATION_GAP,
			]
		)
	if LAND_SIEGE_RADIUS < maxf(LAND_DEFAULT_RADIUS, maxf(LAND_HERO_RADIUS, LAND_CAVALRY_RADIUS)):
		errors.append("LAND_SIEGE_RADIUS must be the widest land body radius")
	if NAVAL_MAX_RADIUS < maxf(NAVAL_MIN_RADIUS, NAVAL_WORKER_RADIUS):
		errors.append("NAVAL_MAX_RADIUS must be the widest naval body radius")
	return errors


## Deterministic unit direction used when two bodies share the exact centre.
static func fallback_direction(first_id: int, second_id: int) -> Vector2:
	var low: int = mini(first_id, second_id)
	var high: int = maxi(first_id, second_id)
	var angle: float = float(low * 37 + high * 19) * 0.6180339887
	return Vector2(cos(angle), sin(angle))
