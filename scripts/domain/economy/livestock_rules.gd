class_name LivestockRules
extends RefCounted
## Pure, deterministic livestock ownership and carrying rules.
##
## Shared by SkirmishWorld (phase 2 ownership tick + carry task), unit entities,
## resource nodes and tests. No scene-tree access, no presentation, no RNG:
## every function is static and side-effect free.
##
## Ownership model: a live sheep belongs to the player whose nearest owned
## building/unit is closest, provided it is inside [constant CLAIM_RADIUS].
## Hysteresis ([constant CLAIM_HYSTERESIS]) prevents flicker when two players
## are similarly close. Carrying is worker-only; the carrier may pick up a
## neutral or friendly sheep and is slowed by [constant CARRY_SPEED_MULTIPLIER].

const CLAIM_RADIUS: float = 9.0
const CLAIM_HYSTERESIS: float = 1.25
const OWNERSHIP_TICK_INTERVAL: float = 0.5
const CARRY_SPEED_MULTIPLIER: float = 0.8
const CARRY_PICKUP_DISTANCE: float = 1.35
const CARRY_DROP_DISTANCE: float = 1.05
const CARRY_DROP_ARRIVAL_DISTANCE: float = 0.6
## Shoulder offset (local to the carrier, +Z forward) for the carried sheep visual.
const CARRY_VISUAL_OFFSET: Vector3 = Vector3(0.0, 1.02, -0.12)
## Player-ordered livestock drive (own sheep moved by right-click): metres per
## second, stopping tolerance and minimum spacing between driven sheep.
const MOVE_SPEED: float = 2.2
const MOVE_ARRIVAL_DISTANCE: float = 0.18
const MOVE_SEPARATION: float = 0.9
const MOVE_TARGET_SPACING: float = 1.05

const REASON_NONE: StringName = &""
const REASON_NOT_WORKER: StringName = &"not_worker"
const REASON_NOT_ALLOWED: StringName = &"not_allowed"
const REASON_ALREADY_CARRYING: StringName = &"already_carrying"
const REASON_DEAD: StringName = &"dead"


## Chooses the owner of a sheep from per-player nearest planar distances.
## [param nearest_distances] maps `player_id: int -> nearest planar distance:
## float` for active players; non-finite or negative distances are ignored.
## Returns [param current_owner] when nobody is in range or the current owner
## still holds the claim under hysteresis; otherwise the winning player id.
static func choose_owner(
	current_owner: int,
	nearest_distances: Dictionary,
	claim_radius: float = CLAIM_RADIUS,
	hysteresis: float = CLAIM_HYSTERESIS
) -> int:
	var radius: float = claim_radius if is_finite(claim_radius) and claim_radius >= 0.0 else CLAIM_RADIUS
	var margin: float = hysteresis if is_finite(hysteresis) and hysteresis >= 0.0 else 0.0
	var candidate: int = 0
	var candidate_distance: float = INF
	for raw_key: Variant in nearest_distances.keys():
		var player_id: int = _to_player_id(raw_key)
		if player_id <= 0:
			continue
		var distance: float = _valid_distance(nearest_distances[raw_key])
		if distance < 0.0 or distance > radius:
			continue
		if distance < candidate_distance or (distance == candidate_distance and player_id < candidate):
			candidate = player_id
			candidate_distance = distance
	if candidate == 0:
		return current_owner
	if current_owner <= 0:
		return candidate
	if candidate == current_owner:
		return current_owner
	var owner_distance: float = INF
	if nearest_distances.has(current_owner):
		var parsed: float = _valid_distance(nearest_distances[current_owner])
		if parsed >= 0.0:
			owner_distance = parsed
	# The previous owner no longer has any entity in range: the candidate re-claims.
	if not is_finite(owner_distance) or owner_distance > radius:
		return candidate
	if candidate_distance + margin <= owner_distance:
		return candidate
	return current_owner


## Carry eligibility for one acting unit. Returns `{ok: bool, reason: StringName}`;
## [constant REASON_NONE] on success, otherwise one of `dead`, `not_worker`
## (also covers naval units, which never carry), `already_carrying`,
## `not_allowed` (sheep belongs to a hostile player). Neutral sheep (owner 0)
## are always carryable and get claimed by the carrier on pickup.
## [param is_friendly] lets the world pass an ally-resolved ownership result.
static func can_carry(
	actor_player_id: int,
	sheep_owner_player_id: int,
	is_worker: bool,
	is_naval: bool,
	already_carrying: bool,
	actor_alive: bool,
	is_friendly: bool = false
) -> Dictionary:
	if not actor_alive:
		return _carry_result(false, REASON_DEAD)
	if not is_worker or is_naval:
		return _carry_result(false, REASON_NOT_WORKER)
	if already_carrying:
		return _carry_result(false, REASON_ALREADY_CARRYING)
	if actor_player_id <= 0:
		return _carry_result(false, REASON_NOT_ALLOWED)
	if sheep_owner_player_id > 0 and sheep_owner_player_id != actor_player_id and not is_friendly:
		return _carry_result(false, REASON_NOT_ALLOWED)
	return _carry_result(true, REASON_NONE)


## True when a unit of [param actor_player_id] may slaughter/gather a LIVE sheep.
## Neutral (owner 0) sheep are open to everyone; owned sheep only to the owner
## or a friendly player (`is_friendly` resolved by the world; same player
## always counts). Carcasses are handled by the caller and are always allowed.
static func can_slaughter_gather(
	actor_player_id: int,
	sheep_owner_player_id: int,
	is_friendly: bool
) -> bool:
	if sheep_owner_player_id <= 0:
		return true
	if actor_player_id <= 0:
		return false
	if actor_player_id == sheep_owner_player_id:
		return true
	return is_friendly


## World position where a carrier puts a sheep down: a planar offset of
## [param distance] metres in the carrier's facing direction (+Z at yaw 0).
static func get_drop_position(
	carrier_position: Vector3,
	facing_yaw: float,
	distance: float = CARRY_DROP_DISTANCE
) -> Vector3:
	var offset: float = distance if is_finite(distance) and distance >= 0.0 else CARRY_DROP_DISTANCE
	var yaw: float = facing_yaw if is_finite(facing_yaw) else 0.0
	return Vector3(
		carrier_position.x + sin(yaw) * offset,
		carrier_position.y,
		carrier_position.z + cos(yaw) * offset
	)


## True when a sheep behavior mode is distressed (`alert` or `flee`). The
## ownership tick should leave such sheep with their current owner so a chase
## or a slaughter cannot flip ownership mid-fight.
static func is_distressed_mode(mode: StringName) -> bool:
	return mode == &"alert" or mode == &"flee"


## Local offset applied to a carried sheep's visual root relative to its carrier.
static func get_carry_visual_offset() -> Vector3:
	return CARRY_VISUAL_OFFSET


## Movement speed multiplier: slowed while carrying a sheep, 1.0 otherwise.
static func get_carry_speed_multiplier(carrying: bool) -> float:
	return CARRY_SPEED_MULTIPLIER if carrying else 1.0


## Pure one-step drive mover for an owned sheep heading to [param target] at
## [param speed] m/s. [param walkable] receives (x, z) and returns true for a
## passable candidate; [param ground] optionally returns terrain height.
## Axis-separated sliding keeps sheep from clipping walls/water/obstacles.
## Returns {position: Vector3, yaw: float, moved: bool, arrived: bool,
## blocked: bool}.
static func advance_drive(
	position: Vector3,
	yaw: float,
	target: Vector3,
	speed: float,
	delta: float,
	walkable: Callable,
	ground: Callable = Callable()
) -> Dictionary:
	var result: Dictionary = {
		"position": position, "yaw": yaw, "moved": false, "arrived": false, "blocked": false,
	}
	if not is_finite(target.x) or not is_finite(target.z) or delta <= 0.0 or not is_finite(delta):
		result["blocked"] = true
		return result
	var offset := Vector2(target.x - position.x, target.z - position.z)
	var distance: float = offset.length()
	if distance <= MOVE_ARRIVAL_DISTANCE:
		result["arrived"] = true
		return result
	var step: float = minf(maxf(speed, 0.0) * delta, distance - MOVE_ARRIVAL_DISTANCE)
	if step <= 0.0:
		return result
	var direction: Vector2 = offset / distance
	var desired_x: float = direction.x * step
	var desired_z: float = direction.y * step
	var moved_x: float = 0.0
	var moved_z: float = 0.0
	if not walkable.is_valid() or bool(walkable.call(position.x + desired_x, position.z + desired_z)):
		moved_x = desired_x
		moved_z = desired_z
	else:
		if desired_x != 0.0 and (
			not walkable.is_valid() or bool(walkable.call(position.x + desired_x, position.z))
		):
			moved_x = desired_x
		if desired_z != 0.0 and (
			not walkable.is_valid() or bool(walkable.call(position.x + moved_x, position.z + desired_z))
		):
			moved_z = desired_z
		if moved_x == 0.0 and moved_z == 0.0:
			result["blocked"] = true
			return result
	var next := Vector3(position.x + moved_x, position.y, position.z + moved_z)
	if ground.is_valid():
		next.y = float(ground.call(next.x, next.z))
	result["position"] = next
	result["yaw"] = atan2(moved_x, moved_z)
	result["moved"] = true
	var remaining := Vector2(target.x - next.x, target.z - next.z)
	result["arrived"] = remaining.length() <= MOVE_ARRIVAL_DISTANCE + 0.0001
	return result


static func _carry_result(ok: bool, reason: StringName) -> Dictionary:
	return {"ok": ok, "reason": reason}


static func _to_player_id(raw_key: Variant) -> int:
	if raw_key is int:
		return raw_key as int
	if raw_key is float:
		var numeric: float = raw_key as float
		if is_finite(numeric) and numeric == floorf(numeric):
			return int(numeric)
	return 0


static func _valid_distance(raw_value: Variant) -> float:
	if raw_value is float:
		var value: float = raw_value as float
		return value if is_finite(value) and value >= 0.0 else -1.0
	if raw_value is int:
		var integer_value: int = raw_value as int
		return float(integer_value) if integer_value >= 0 else -1.0
	return -1.0
