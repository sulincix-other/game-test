class_name WorkerWorkAnimator
extends RefCounted
## Pure presentation helper for live worker work sub-states.
##
## [SkirmishAnimationController] resolves a worker's current activity (travel,
## chopping, mining, foraging, farming, slaughter, building, carrying) from
## read-only gameplay getters and stores it on [ProceduralAnimator] while the
## mode enum stays GATHER / BUILD. This helper owns the pose math for those
## sub-states and the deterministic work-cycle clock rules. It never mutates
## gameplay state, transforms, health, orders or resources.

enum State {
	NONE,
	TRAVEL,
	CHOP,
	MINE,
	FORAGE,
	FARM,
	SLAUGHTER,
	FISH,
	STUDY,
	BUILD,
	CARRY,
	CARRY_HEAVY,
}

const STATE_NAMES: Dictionary = {
	State.NONE: &"none", State.TRAVEL: &"travel", State.CHOP: &"chop",
	State.MINE: &"mine", State.FORAGE: &"forage", State.FARM: &"farm",
	State.SLAUGHTER: &"slaughter", State.FISH: &"fish", State.STUDY: &"study",
	State.BUILD: &"build", State.CARRY: &"carry", State.CARRY_HEAVY: &"carry_heavy",
}

const CHOP_PERIOD: float = 0.90
const CHOP_IMPACT: float = 0.86
const MINE_PERIOD: float = 0.78
const MINE_IMPACT: float = 0.84
const FORAGE_PERIOD: float = 1.05
const FORAGE_IMPACT: float = 0.62
const FARM_PERIOD: float = 1.15
const FARM_IMPACT: float = 0.58
const SLAUGHTER_PERIOD: float = 0.90
const SLAUGHTER_IMPACT: float = 0.86
const BUILD_PERIOD: float = 0.62
const BUILD_IMPACT: float = 0.50
const FISH_PERIOD: float = 2.9
const STUDY_PERIOD: float = 2.6
const TREE_STRIKE_INTERVAL: float = 0.75
const ANIMAL_STRIKE_INTERVAL: float = 0.80


## Resolves the live work sub-state for [param unit] in [param world]. Reads
## worker task/phase/carried/target and building reach only; returns
## [constant State.NONE] for non-workers, idle/move/attack or invalid input.
static func resolve_state(unit: Node, world: Node3D) -> int:
	if unit == null or not is_instance_valid(unit) or not WorkerToolRig.is_worker_unit(unit):
		return State.NONE
	var task: StringName = WorkerToolRig.read_string_name(unit, &"get_worker_task", &"")
	var phase: StringName = WorkerToolRig.read_string_name(unit, &"get_gather_phase", &"")
	var target_kind: StringName = WorkerToolRig.resolve_target_kind(unit, world)
	var carried: int = _read_int(unit, &"get_carried_amount")
	if task == &"build" or task == &"repair" or task == &"demolish":
		return State.BUILD if _at_build_target(unit, world) else State.TRAVEL
	if task == &"carry":
		return State.CARRY_HEAVY
	if task == &"deliver":
		if carried > 0:
			return State.CARRY
		return State.TRAVEL
	if task != &"gather" and task != &"harvest":
		return State.NONE
	if phase == &"to_dropoff":
		return State.CARRY if carried > 0 else State.TRAVEL
	if phase == &"to_node":
		return State.TRAVEL
	var moving: bool = _read_bool(unit, &"is_moving")
	return resolve_work_state(target_kind, moving)


## Maps a harvest-phase gather target kind to its dedicated work loop. When
## [param moving] is true the worker is still chasing a mobile node: travel.
static func resolve_work_state(target_kind: StringName, moving: bool) -> int:
	if moving:
		return State.TRAVEL
	match target_kind:
		&"tree", &"logs", &"wood":
			return State.CHOP
		&"stone", &"gold", &"iron":
			return State.MINE
		&"berry":
			return State.FORAGE
		&"field":
			return State.FARM
		&"sheep", &"deer", &"boar":
			return State.SLAUGHTER
		&"fish":
			return State.FISH
		&"scroll", &"ledger":
			return State.STUDY
		&"hammer":
			return State.BUILD
		_:
			return State.NONE


## Resolves the world-space yaw a worker should face while performing
## [param state] ({"has_target": bool, "yaw": float}). Only active work states
## aim at their harvest/construction target; travel/carry keep movement facing.
static func resolve_work_facing(unit: Node, world: Node3D, state: int) -> Dictionary:
	if not is_work_state(state):
		return {"has_target": false, "yaw": 0.0}
	if unit == null or not is_instance_valid(unit) or not (unit is Node3D):
		return {"has_target": false, "yaw": 0.0}
	if world == null or not is_instance_valid(world) or not world.has_method("get_resource_node_by_id"):
		return {"has_target": false, "yaw": 0.0}
	if not unit.has_method("get_task_target_id"):
		return {"has_target": false, "yaw": 0.0}
	var target_id: int = _read_int(unit, &"get_task_target_id")
	if target_id == 0:
		return {"has_target": false, "yaw": 0.0}
	var target: Variant = world.call("get_resource_node_by_id", target_id)
	if not (target is Node3D) or not is_instance_valid(target as Node3D):
		target = null
		if world.has_method("get_building_by_id"):
			var building: Variant = world.call("get_building_by_id", target_id)
			if building is Node3D and is_instance_valid(building as Node3D):
				target = building
	if not (target is Node3D) or not is_instance_valid(target as Node3D):
		return {"has_target": false, "yaw": 0.0}
	var unit_node: Node3D = unit as Node3D
	var target_node: Node3D = target as Node3D
	var dx: float = target_node.global_position.x - unit_node.global_position.x
	var dz: float = target_node.global_position.z - unit_node.global_position.z
	if absf(dx) < 0.0001 and absf(dz) < 0.0001:
		return {"has_target": false, "yaw": 0.0}
	return {"has_target": true, "yaw": atan2(dx, dz)}


static func state_name(state: int) -> StringName:
	return STATE_NAMES.get(state, &"none") as StringName


static func is_work_state(state: int) -> bool:
	return state == State.CHOP or state == State.MINE or state == State.FORAGE \
		or state == State.FARM or state == State.SLAUGHTER or state == State.FISH \
		or state == State.STUDY or state == State.BUILD


static func is_strike_synced(state: int) -> bool:
	return state == State.CHOP or state == State.SLAUGHTER


static func state_uses_stride(state: int) -> bool:
	return state == State.TRAVEL or state == State.CARRY or state == State.CARRY_HEAVY


static func cycle_period(state: int, _tool_kind: StringName = &"") -> float:
	match state:
		State.CHOP:
			return CHOP_PERIOD
		State.MINE:
			return MINE_PERIOD
		State.FORAGE:
			return FORAGE_PERIOD
		State.FARM:
			return FARM_PERIOD
		State.SLAUGHTER:
			return SLAUGHTER_PERIOD
		State.BUILD:
			return BUILD_PERIOD
		State.FISH:
			return FISH_PERIOD
		State.STUDY:
			return STUDY_PERIOD
		_:
			return 0.0


static func impact_phase(state: int) -> float:
	match state:
		State.CHOP:
			return CHOP_IMPACT
		State.MINE:
			return MINE_IMPACT
		State.FORAGE:
			return FORAGE_IMPACT
		State.FARM:
			return FARM_IMPACT
		State.SLAUGHTER:
			return SLAUGHTER_IMPACT
		State.BUILD:
			return BUILD_IMPACT
		_:
			return 0.0


## First-cycle phase. Strike-synced states align their natural impact with the
## estimated first world strike ([param first_strike_delay] seconds, <0 uses the
## default harvest interval) so entry starts near the ready pose.
static func initial_phase(state: int, first_strike_delay: float = -1.0) -> float:
	if not is_work_state(state):
		return 0.0
	if is_strike_synced(state):
		var period: float = cycle_period(state)
		var delay: float = first_strike_delay if first_strike_delay > 0.0 else TREE_STRIKE_INTERVAL
		if period > 0.0:
			return fposmod(impact_phase(state) - delay / period, 1.0)
	return 0.0


static func _at_build_target(unit: Node, world: Node3D) -> bool:
	if world == null or not is_instance_valid(world) or not world.has_method("get_building_by_id"):
		return not _read_bool(unit, &"is_moving")
	if not unit.has_method("get_task_target_id"):
		return not _read_bool(unit, &"is_moving")
	var target_id: int = _read_int(unit, &"get_task_target_id")
	if target_id == 0:
		return false
	var building: Variant = world.call("get_building_by_id", target_id)
	if not (building is Node3D) or not is_instance_valid(building as Node3D):
		return not _read_bool(unit, &"is_moving")
	var node3d: Node3D = building as Node3D
	if not (unit is Node3D) or not node3d.is_inside_tree():
		return not _read_bool(unit, &"is_moving")
	var unit_node: Node3D = unit as Node3D
	var radius: float = 1.2
	if (building as Object).has_method("get_footprint_radius"):
		radius = float((building as Object).call("get_footprint_radius"))
	var planar: float = Vector2(
		node3d.global_position.x - unit_node.global_position.x,
		node3d.global_position.z - unit_node.global_position.z
	).length()
	# Mirrors BUILD_REACH_MARGIN (0.9) with a small arrival tolerance.
	return planar <= radius + 1.05


static func _read_int(source: Object, method: StringName) -> int:
	if source == null or not is_instance_valid(source) or not source.has_method(method):
		return 0
	var value: Variant = source.call(method)
	if value is int or value is float:
		return int(value)
	return 0


static func _read_bool(source: Object, method: StringName) -> bool:
	if source == null or not is_instance_valid(source) or not source.has_method(method):
		return false
	var value: Variant = source.call(method)
	return bool(value) if value is bool else false


# --- Pose application ---------------------------------------------------------

## Adds the sub-state pose to [param animator]'s offsets. Returns false for
## [constant State.NONE] so the animator falls back to legacy tool poses.
static func apply_pose(animator: ProceduralAnimator, state: int, phase: float, stride: float, tool_kind: StringName, speed_scale: float) -> bool:
	if animator == null or state == State.NONE:
		return false
	var p: float = fposmod(phase, 1.0)
	match state:
		State.TRAVEL:
			_pose_travel(animator, stride, tool_kind, speed_scale)
		State.CHOP:
			_pose_chop(animator, p)
		State.MINE:
			_pose_mine(animator, p)
		State.FORAGE:
			_pose_forage(animator, p)
		State.FARM:
			_pose_farm(animator, p)
		State.SLAUGHTER:
			_pose_slaughter(animator, p)
		State.BUILD:
			_pose_build(animator, p)
		State.CARRY:
			_pose_carry(animator, stride, speed_scale, false)
		State.CARRY_HEAVY:
			_pose_carry(animator, stride, speed_scale, true)
		State.FISH:
			_pose_fish(animator, p)
		State.STUDY:
			_pose_study(animator, p)
		_:
			return false
	return true


## Blends ready/windup/impact weapon aim directions into a model-space aim
## request (weights sum <= 1 so the remaining weight stays at ready).
static func _aim_tool(a: ProceduralAnimator, wind: float, down: float, ready: Vector3, wind_dir: Vector3, hit_dir: Vector3) -> void:
	var rest_w: float = maxf(0.0, 1.0 - wind - down)
	var dir: Vector3 = ready * rest_w + wind_dir * wind + hit_dir * down
	if dir.length_squared() > 0.000001:
		a._request_weapon_aim(&"right", dir)
	else:
		a._request_weapon_aim(&"right", ready)


## Walk cycle with the tool held ready instead of chopping while travelling.
static func _pose_travel(a: ProceduralAnimator, stride: float, tool_kind: StringName, speed_scale: float) -> void:
	var speed: float = clampf(speed_scale, 0.0, 1.6)
	var swing: float = sin(stride)
	var bob: float = absf(swing)
	a._add_root_pos(Vector3(0.0, 0.042 * bob * speed, 0.0))
	a._add_root_rot(Vector3(0.055 * speed, 0.0, 0.02 * swing * speed))
	a._add_limb_rot(&"leg_l", Vector3(0.56 * swing * speed, 0.0, 0.0))
	a._add_limb_rot(&"leg_r", Vector3(-0.56 * swing * speed, 0.0, 0.0))
	a._add_limb_rot(&"arm_l", Vector3(-0.58 * swing * speed, 0.0, 0.04 * bob))
	var right_x: float = -0.32 + 0.08 * swing * speed
	var right_z: float = -0.10
	var right_y: float = 0.0
	if tool_kind == &"pickaxe":
		right_x = -0.28 + 0.07 * swing * speed
		right_y = 0.25
	elif tool_kind == &"hammer":
		right_x = -0.30 + 0.07 * swing * speed
	elif tool_kind == &"sickle" or tool_kind == &"knife":
		right_x = -0.28 + 0.06 * swing * speed
		right_z = -0.12
	elif tool_kind == &"hoe":
		right_x = -0.26 + 0.06 * swing * speed
	a._add_limb_rot(&"arm_r", Vector3(right_x, right_y, right_z + 0.02 * bob))
	a._add_limb_rot(&"arm_l", Vector3(-0.10 * swing * speed, 0.0, 0.0))
	a._add_limb_rot(&"head", Vector3(0.02 * swing * speed, 0.0, 0.0))
	a._add_limb_rot(&"tool", Vector3(-0.10 - 0.06 * swing * speed, 0.0, 0.0))
	_aim_tool(a, 0.0, 0.0, Vector3(0.05, 0.95, 0.30), Vector3(0.05, 0.95, 0.30), Vector3(0.05, 0.95, 0.30))


## Felling chop: ready guard -> overhead windup -> downswing into the trunk
## with a forward fold -> springy recovery. Tool aim arcs back over the
## shoulder, then chops forward-down at impact height.
static func _pose_chop(a: ProceduralAnimator, p: float) -> void:
	var wind: float = smoothstep(0.0, 0.44, p) * (1.0 - smoothstep(0.58, CHOP_IMPACT, p))
	var down: float = smoothstep(0.60, CHOP_IMPACT, p) * (1.0 - smoothstep(CHOP_IMPACT, 1.0, p))
	var breathe: float = sin(p * TAU)
	a._add_root_pos(Vector3(0.0, -0.02 + 0.010 * breathe, 0.02))
	a._add_root_rot(Vector3(0.04, 0.0, 0.010 * breathe))
	a._add_limb_rot(&"arm_r", Vector3(-0.34, 0.0, -0.14))
	a._add_limb_rot(&"arm_l", Vector3(-0.46, 0.0, 0.28))
	a._add_limb_rot(&"leg_l", Vector3(-0.10, 0.0, 0.0))
	a._add_limb_rot(&"leg_r", Vector3(0.10, 0.0, 0.0))
	a._add_limb_rot(&"tool", Vector3(-0.10, 0.0, 0.0))
	a._add_root_pos(Vector3(0.0, 0.020, -0.055) * wind)
	a._add_root_rot(Vector3(-0.17, 0.0, 0.030) * wind)
	a._add_limb_rot(&"arm_r", Vector3(-0.60, 0.0, -0.03) * wind)
	a._add_limb_rot(&"arm_l", Vector3(-0.34, 0.0, 0.20) * wind)
	a._add_limb_rot(&"leg_l", Vector3(0.04, 0.0, 0.0) * wind)
	a._add_limb_rot(&"leg_r", Vector3(0.07, 0.0, 0.0) * wind)
	a._add_limb_rot(&"head", Vector3(-0.07, 0.0, 0.0) * wind)
	a._add_limb_rot(&"tool", Vector3(-0.14, 0.0, 0.0) * wind)
	a._add_root_pos(Vector3(0.010, -0.040, 0.15) * down)
	a._add_root_rot(Vector3(0.22, 0.0, -0.025) * down)
	a._add_limb_rot(&"arm_r", Vector3(0.55, 0.03, -0.14) * down)
	a._add_limb_rot(&"arm_l", Vector3(-0.12, 0.0, 0.08) * down)
	a._add_limb_rot(&"leg_l", Vector3(-0.12, 0.0, 0.0) * down)
	a._add_limb_rot(&"leg_r", Vector3(0.08, 0.0, 0.0) * down)
	a._add_limb_rot(&"head", Vector3(0.11, 0.0, 0.0) * down)
	a._add_limb_rot(&"tool", Vector3(0.16, 0.0, 0.0) * down)
	_aim_tool(a, wind, down, Vector3(0.08, 0.94, 0.32), Vector3(0.10, 0.56, -0.82), Vector3(0.10, -0.28, 0.95))


## Overhead pickaxe mining: crouched stance, wrist solved so the pick tips
## bite forward-down into rock, heavier body drop and recoil on impact.
static func _pose_mine(a: ProceduralAnimator, p: float) -> void:
	var wind: float = smoothstep(0.0, 0.46, p) * (1.0 - smoothstep(0.60, MINE_IMPACT, p))
	var down: float = smoothstep(0.62, MINE_IMPACT, p) * (1.0 - smoothstep(MINE_IMPACT, 1.0, p))
	var breathe: float = sin(p * TAU)
	a._add_root_pos(Vector3(0.0, -0.030 + 0.010 * breathe, 0.025))
	a._add_root_rot(Vector3(0.10, 0.0, 0.012 * breathe))
	a._add_limb_rot(&"arm_r", Vector3(-0.42, 0.08, -0.18))
	a._add_limb_rot(&"arm_l", Vector3(-0.50, 0.0, 0.30))
	a._add_limb_rot(&"leg_l", Vector3(-0.14, 0.0, 0.0))
	a._add_limb_rot(&"leg_r", Vector3(0.12, 0.0, 0.0))
	a._add_limb_rot(&"head", Vector3(0.09, 0.0, 0.0))
	a._add_limb_rot(&"tool", Vector3(-0.10, 0.0, 0.0))
	a._add_root_pos(Vector3(0.0, 0.030, -0.055) * wind)
	a._add_root_rot(Vector3(-0.20, 0.0, 0.025) * wind)
	a._add_limb_rot(&"arm_r", Vector3(-0.50, 0.0, -0.02) * wind)
	a._add_limb_rot(&"arm_l", Vector3(-0.28, 0.0, 0.16) * wind)
	a._add_limb_rot(&"leg_r", Vector3(0.06, 0.0, 0.0) * wind)
	a._add_limb_rot(&"head", Vector3(-0.05, 0.0, 0.0) * wind)
	a._add_limb_rot(&"tool", Vector3(-0.18, 0.0, 0.0) * wind)
	a._add_root_pos(Vector3(0.010, -0.045, 0.13) * down)
	a._add_root_rot(Vector3(0.24, 0.0, -0.025) * down)
	a._add_limb_rot(&"arm_r", Vector3(0.52, 0.0, -0.08) * down)
	a._add_limb_rot(&"arm_l", Vector3(-0.14, 0.0, 0.08) * down)
	a._add_limb_rot(&"leg_l", Vector3(-0.10, 0.0, 0.0) * down)
	a._add_limb_rot(&"leg_r", Vector3(0.08, 0.0, 0.0) * down)
	a._add_limb_rot(&"head", Vector3(0.12, 0.0, 0.0) * down)
	a._add_limb_rot(&"tool", Vector3(0.16, 0.0, 0.0) * down)
	_aim_tool(a, wind, down, Vector3(0.08, 0.88, 0.46), Vector3(0.08, 0.58, -0.81), Vector3(0.10, -0.34, 0.93))


## Berry foraging: low crouch, offhand reaches into the bush while the sickle
## hooks and sweeps a cluster back toward the basket.
static func _pose_forage(a: ProceduralAnimator, p: float) -> void:
	var wind: float = smoothstep(0.0, 0.40, p) * (1.0 - smoothstep(0.46, FORAGE_IMPACT, p))
	var swipe: float = smoothstep(0.42, FORAGE_IMPACT, p) * (1.0 - smoothstep(0.66, 0.94, p))
	var bob: float = sin(p * TAU)
	a._add_root_pos(Vector3(0.0, -0.055 + 0.010 * bob, 0.05))
	a._add_root_rot(Vector3(0.34, 0.0, 0.015 * bob))
	a._add_limb_rot(&"arm_r", Vector3(-0.60, 0.22, -0.22))
	a._add_limb_rot(&"arm_l", Vector3(-0.86, 0.0, 0.36))
	a._add_limb_rot(&"leg_l", Vector3(-0.34, 0.0, 0.0))
	a._add_limb_rot(&"leg_r", Vector3(0.28, 0.0, 0.0))
	a._add_limb_rot(&"head", Vector3(0.12, 0.0, 0.0))
	a._add_limb_rot(&"tool", Vector3(-0.08, 0.0, 0.0))
	a._add_root_pos(Vector3(-0.010, 0.025, -0.025) * wind)
	a._add_root_rot(Vector3(-0.06, 0.0, -0.020) * wind)
	a._add_limb_rot(&"arm_r", Vector3(-0.32, 0.05, -0.14) * wind)
	a._add_limb_rot(&"arm_l", Vector3(-0.14, 0.0, 0.04) * wind)
	a._add_limb_rot(&"head", Vector3(-0.04, 0.0, 0.0) * wind)
	a._add_limb_rot(&"tool", Vector3(-0.10, 0.0, 0.0) * wind)
	a._add_root_pos(Vector3(0.015, -0.035, 0.045) * swipe)
	a._add_root_rot(Vector3(0.08, 0.0, 0.025) * swipe)
	a._add_limb_rot(&"arm_r", Vector3(0.42, -0.10, 0.30) * swipe)
	a._add_limb_rot(&"arm_l", Vector3(0.14, 0.0, -0.16) * swipe)
	a._add_limb_rot(&"leg_l", Vector3(-0.05, 0.0, 0.0) * swipe)
	a._add_limb_rot(&"head", Vector3(0.07, 0.0, 0.0) * swipe)
	a._add_limb_rot(&"tool", Vector3(0.14, 0.0, 0.0) * swipe)
	_aim_tool(a, wind, swipe, Vector3(0.18, 0.70, 0.69), Vector3(0.30, 0.68, 0.67), Vector3(0.0, 0.24, 0.97))


## Hoeing a field: two-handed overhead hoe raise then a strong pull down and
## back toward the farmer with a clear forward lean.
static func _pose_farm(a: ProceduralAnimator, p: float) -> void:
	var wind: float = smoothstep(0.0, 0.36, p) * (1.0 - smoothstep(0.40, FARM_IMPACT, p))
	var down: float = smoothstep(0.40, FARM_IMPACT, p) * (1.0 - smoothstep(FARM_IMPACT, 0.94, p))
	var bob: float = sin(p * TAU)
	a._add_root_pos(Vector3(0.0, -0.030 + 0.010 * bob, 0.025))
	a._add_root_rot(Vector3(0.12, 0.0, 0.0))
	a._add_limb_rot(&"arm_r", Vector3(-0.72, -0.26, -0.20))
	a._add_limb_rot(&"arm_l", Vector3(-0.72, 0.0, 0.32))
	a._add_limb_rot(&"leg_l", Vector3(-0.16, 0.0, 0.0))
	a._add_limb_rot(&"leg_r", Vector3(0.14, 0.0, 0.0))
	a._add_limb_rot(&"head", Vector3(0.10, 0.0, 0.0))
	a._add_limb_rot(&"tool", Vector3(-0.08, 0.0, 0.0))
	a._add_root_pos(Vector3(0.0, 0.030, -0.045) * wind)
	a._add_root_rot(Vector3(-0.15, 0.0, 0.025) * wind)
	a._add_limb_rot(&"arm_r", Vector3(-0.36, 0.0, -0.05) * wind)
	a._add_limb_rot(&"arm_l", Vector3(-0.28, 0.0, 0.08) * wind)
	a._add_limb_rot(&"leg_r", Vector3(0.06, 0.0, 0.0) * wind)
	a._add_limb_rot(&"head", Vector3(-0.05, 0.0, 0.0) * wind)
	a._add_limb_rot(&"tool", Vector3(-0.14, 0.0, 0.0) * wind)
	a._add_root_pos(Vector3(0.010, -0.070, 0.085) * down)
	a._add_root_rot(Vector3(0.22, 0.0, -0.035) * down)
	a._add_limb_rot(&"arm_r", Vector3(0.66, 0.06, -0.08) * down)
	a._add_limb_rot(&"arm_l", Vector3(0.48, 0.0, 0.04) * down)
	a._add_limb_rot(&"leg_l", Vector3(-0.12, 0.0, 0.0) * down)
	a._add_limb_rot(&"leg_r", Vector3(0.08, 0.0, 0.0) * down)
	a._add_limb_rot(&"head", Vector3(0.12, 0.0, 0.0) * down)
	a._add_limb_rot(&"tool", Vector3(0.16, 0.0, 0.0) * down)
	_aim_tool(a, wind, down, Vector3(0.08, 0.48, 0.87), Vector3(0.05, 0.92, -0.38), Vector3(0.06, -0.48, 0.87))


## Butchering / slaughter: crouched forward lunge, offhand steadies the animal
## while the knife cocks and drives a short, fast cut down at carcass height.
static func _pose_slaughter(a: ProceduralAnimator, p: float) -> void:
	var wind: float = smoothstep(0.0, 0.44, p) * (1.0 - smoothstep(0.58, SLAUGHTER_IMPACT, p))
	var down: float = smoothstep(0.60, SLAUGHTER_IMPACT, p) * (1.0 - smoothstep(SLAUGHTER_IMPACT, 1.0, p))
	a._add_root_pos(Vector3(0.0, -0.045, 0.05))
	a._add_root_rot(Vector3(0.28, 0.0, 0.010 * sin(p * TAU)))
	a._add_limb_rot(&"arm_r", Vector3(-0.66, 0.20, -0.26))
	a._add_limb_rot(&"arm_l", Vector3(-0.86, 0.0, 0.36))
	a._add_limb_rot(&"leg_l", Vector3(-0.28, 0.0, 0.0))
	a._add_limb_rot(&"leg_r", Vector3(0.22, 0.0, 0.0))
	a._add_limb_rot(&"head", Vector3(0.14, 0.0, 0.0))
	a._add_limb_rot(&"tool", Vector3(-0.10, 0.0, 0.0))
	a._add_root_pos(Vector3(0.0, 0.020, -0.030) * wind)
	a._add_root_rot(Vector3(-0.08, 0.0, 0.0) * wind)
	a._add_limb_rot(&"arm_r", Vector3(-0.30, -0.04, -0.10) * wind)
	a._add_limb_rot(&"arm_l", Vector3(-0.06, 0.0, 0.02) * wind)
	a._add_limb_rot(&"head", Vector3(-0.03, 0.0, 0.0) * wind)
	a._add_limb_rot(&"tool", Vector3(-0.12, 0.0, 0.0) * wind)
	a._add_root_pos(Vector3(0.010, -0.035, 0.065) * down)
	a._add_root_rot(Vector3(0.12, 0.0, -0.025) * down)
	a._add_limb_rot(&"arm_r", Vector3(0.48, 0.04, 0.14) * down)
	a._add_limb_rot(&"arm_l", Vector3(0.12, 0.0, -0.08) * down)
	a._add_limb_rot(&"leg_l", Vector3(-0.06, 0.0, 0.0) * down)
	a._add_limb_rot(&"head", Vector3(0.07, 0.0, 0.0) * down)
	a._add_limb_rot(&"tool", Vector3(0.14, 0.0, 0.0) * down)
	_aim_tool(a, wind, down, Vector3(0.14, 0.68, 0.72), Vector3(0.16, 0.80, 0.58), Vector3(0.10, -0.10, 0.99))


## Construction / repair hammering: braced leaning stance, hammer cocks by the
## shoulder then drives forward into the work face with a knee-bend bounce.
static func _pose_build(a: ProceduralAnimator, p: float) -> void:
	var wind: float = smoothstep(0.0, 0.26, p) * (1.0 - smoothstep(0.30, BUILD_IMPACT, p))
	var hit: float = smoothstep(0.30, BUILD_IMPACT, p) * (1.0 - smoothstep(BUILD_IMPACT, 0.98, p))
	var settle: float = sin(p * TAU)
	a._add_root_pos(Vector3(0.0, -0.025 + 0.007 * settle, 0.02))
	a._add_root_rot(Vector3(0.10, 0.0, 0.010 * settle))
	a._add_limb_rot(&"arm_r", Vector3(-0.44, 0.0, -0.18))
	a._add_limb_rot(&"arm_l", Vector3(-0.42, 0.0, 0.24))
	a._add_limb_rot(&"leg_l", Vector3(-0.09, 0.0, 0.0))
	a._add_limb_rot(&"leg_r", Vector3(0.09, 0.0, 0.0))
	a._add_limb_rot(&"tool", Vector3(-0.08, 0.0, 0.0))
	a._add_root_pos(Vector3(0.0, 0.022, -0.030) * wind)
	a._add_root_rot(Vector3(-0.07, 0.0, 0.020) * wind)
	a._add_limb_rot(&"arm_r", Vector3(-0.26, 0.0, -0.03) * wind)
	a._add_limb_rot(&"arm_l", Vector3(-0.12, 0.0, 0.06) * wind)
	a._add_limb_rot(&"head", Vector3(-0.03, 0.0, 0.0) * wind)
	a._add_limb_rot(&"tool", Vector3(-0.12, 0.0, 0.0) * wind)
	a._add_root_pos(Vector3(0.010, -0.045, 0.095) * hit)
	a._add_root_rot(Vector3(0.14, 0.0, -0.025) * hit)
	a._add_limb_rot(&"arm_r", Vector3(0.40, 0.03, 0.0) * hit)
	a._add_limb_rot(&"arm_l", Vector3(0.10, 0.0, 0.04) * hit)
	a._add_limb_rot(&"leg_l", Vector3(-0.08, 0.0, 0.0) * hit)
	a._add_limb_rot(&"leg_r", Vector3(0.05, 0.0, 0.0) * hit)
	a._add_limb_rot(&"head", Vector3(0.07, 0.0, 0.0) * hit)
	a._add_limb_rot(&"tool", Vector3(0.14, 0.0, 0.0) * hit)
	_aim_tool(a, wind, hit, Vector3(0.06, 0.90, 0.43), Vector3(0.06, 0.74, -0.67), Vector3(0.06, -0.16, 0.985))


## Deliver / carrying pose: offhand cradles the load against the chest, the
## tool hand rests the axe/pick slung back over the shoulder, and the worker
## trots with a damped stride, shoulder sway and a heavier crouch when loaded.
static func _pose_carry(a: ProceduralAnimator, stride: float, speed_scale: float, heavy: bool) -> void:
	var speed: float = clampf(speed_scale, 0.0, 1.6)
	var swing: float = sin(stride)
	var bob: float = absf(swing)
	var sway: float = sin(stride * 0.5 + 0.4)
	var weight: float = 1.25 if heavy else 1.0
	a._add_root_pos(Vector3(0.015 * swing * speed, (0.040 * bob * speed) - (0.035 if heavy else 0.0), 0.0))
	a._add_root_rot(Vector3(0.06 + (0.035 if heavy else 0.0), 0.0, 0.040 * sway * speed * weight))
	a._add_limb_rot(&"leg_l", Vector3(0.46 * swing * speed, 0.0, 0.0))
	a._add_limb_rot(&"leg_r", Vector3(-0.46 * swing * speed, 0.0, 0.0))
	a._add_limb_rot(&"arm_l", Vector3(-0.84 - 0.05 * weight + 0.05 * swing * speed, 0.0, 0.42))
	a._add_limb_rot(&"arm_r", Vector3(-0.98 - 0.04 * weight - 0.04 * swing * speed, 0.05, -0.20))
	a._add_limb_rot(&"head", Vector3(0.05 + 0.02 * swing * speed, 0.0, -0.025 * sway * speed))
	a._add_limb_rot(&"tool", Vector3(-0.10 + 0.04 * swing * speed, 0.0, 0.0))
	a._request_weapon_aim(&"right", Vector3(0.06, 0.74, -0.67))


## Shore fishing: two-handed rod held forward with a slow cast-and-reel sway.
static func _pose_fish(a: ProceduralAnimator, p: float) -> void:
	var s: float = p * TAU
	var sn: float = sin(s)
	var cs: float = cos(s)
	var cast: float = maxf(0.0, sin(s)) * 0.5
	a._add_root_pos(Vector3(0.0, 0.008 * sn - 0.015 * cast, 0.030 * sn))
	a._add_root_rot(Vector3(-0.025 + 0.04 * cs + 0.05 * cast, 0.0, 0.015 * sn))
	a._add_limb_rot(&"arm_r", Vector3(-0.78 - 0.22 * cs - 0.16 * cast, 0.16 * sn, -0.16 + 0.10 * sn))
	a._add_limb_rot(&"arm_l", Vector3(-0.72 - 0.10 * cos(s + 0.6), 0.0, 0.28 + 0.08 * sn))
	a._add_limb_rot(&"leg_l", Vector3(0.05, 0.0, 0.0))
	a._add_limb_rot(&"leg_r", Vector3(-0.05, 0.0, 0.0))
	a._add_limb_rot(&"tool", Vector3(-0.10 * sn, 0.0, 0.0))
	a._request_weapon_aim(&"right", Vector3(0.12 * sn, 0.52 + 0.12 * cast, 0.85))


## Studying a scroll or ledger held up in front with a slow reading nod.
static func _pose_study(a: ProceduralAnimator, p: float) -> void:
	var s: float = p * TAU
	var sn: float = sin(s)
	a._add_root_pos(Vector3(0.0, 0.006 * sn, 0.0))
	a._add_root_rot(Vector3(0.04 + 0.020 * sn, 0.0, 0.0))
	a._add_limb_rot(&"arm_r", Vector3(-0.78 - 0.04 * sn, 0.0, -0.18))
	a._add_limb_rot(&"arm_l", Vector3(-0.58 - 0.03 * sin(s + 0.8), 0.0, 0.16))
	a._add_limb_rot(&"head", Vector3(0.12 + 0.04 * sn, 0.0, 0.0))
	a._add_limb_rot(&"tool", Vector3(0.03 * sn, 0.0, 0.0))
	a._request_weapon_aim(&"right", Vector3(0.05 * sn, 0.985, 0.16))
