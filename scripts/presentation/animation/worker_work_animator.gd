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
	if task == &"build" or task == &"repair":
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
	if not (building is Object) or not is_instance_valid(building as Object):
		return not _read_bool(unit, &"is_moving")
	var node3d: Node3D = building as Node3D
	if not unit.has_method("get_global_position") or not node3d.is_inside_tree():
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


## Walk cycle with the tool held ready instead of chopping while travelling.
static func _pose_travel(a: ProceduralAnimator, stride: float, tool_kind: StringName, speed_scale: float) -> void:
	var speed: float = clampf(speed_scale, 0.3, 1.6)
	var swing: float = sin(stride)
	var bob: float = absf(swing)
	a._add_root_pos(Vector3(0.0, 0.042 * bob * speed, 0.0))
	a._add_root_rot(Vector3(0.055 * speed, 0.0, 0.02 * swing * speed))
	a._add_limb_rot(&"leg_l", Vector3(0.56 * swing * speed, 0.0, 0.0))
	a._add_limb_rot(&"leg_r", Vector3(-0.56 * swing * speed, 0.0, 0.0))
	a._add_limb_rot(&"arm_l", Vector3(-0.58 * swing * speed, 0.0, 0.04 * bob))
	var right_x: float = -0.52 + 0.10 * swing * speed
	var right_z: float = -0.14
	var right_y: float = 0.0
	if tool_kind == &"pickaxe":
		right_x = -0.46 + 0.09 * swing * speed
		right_y = 0.75
	elif tool_kind == &"hammer":
		right_x = -0.50 + 0.09 * swing * speed
	elif tool_kind == &"sickle" or tool_kind == &"knife":
		right_x = -0.46 + 0.08 * swing * speed
		right_z = -0.18
	elif tool_kind == &"hoe":
		right_x = -0.42 + 0.08 * swing * speed
	a._add_limb_rot(&"arm_r", Vector3(right_x, right_y, right_z + 0.03 * bob))
	a._add_limb_rot(&"head", Vector3(0.02 * swing * speed, 0.0, 0.0))
	a._add_limb_rot(&"tool", Vector3(-0.10 - 0.10 * swing * speed, 0.0, 0.0))


## Two-handed felling chop: ready -> high windup -> fast downswing -> impact
## with deep body lean -> springy recoil while the axe resets over the shoulder.
static func _pose_chop(a: ProceduralAnimator, p: float) -> void:
	var wind: float = smoothstep(0.0, 0.46, p) * (1.0 - smoothstep(0.58, CHOP_IMPACT, p))
	var down: float = smoothstep(0.58, CHOP_IMPACT, p) * (1.0 - smoothstep(CHOP_IMPACT, 1.0, p))
	var breathe: float = sin(p * TAU)
	# Ready guard: axe held forward at shoulder height, offhand bracing.
	a._add_root_pos(Vector3(0.0, -0.02 + 0.012 * breathe, 0.02))
	a._add_root_rot(Vector3(0.05, 0.0, 0.012 * breathe))
	a._add_limb_rot(&"arm_r", Vector3(-0.52, 0.0, -0.26))
	a._add_limb_rot(&"arm_l", Vector3(-0.30, 0.0, 0.20))
	a._add_limb_rot(&"leg_l", Vector3(-0.08, 0.0, 0.0))
	a._add_limb_rot(&"leg_r", Vector3(0.08, 0.0, 0.0))
	a._add_limb_rot(&"tool", Vector3(-0.10, 0.0, 0.0))
	# Windup: lean back, axe and support hand rise high over the shoulder.
	a._add_root_pos(Vector3(0.0, 0.025, -0.08) * wind)
	a._add_root_rot(Vector3(-0.20, 0.0, 0.035) * wind)
	a._add_limb_rot(&"arm_r", Vector3(-0.94, 0.0, -0.08) * wind)
	a._add_limb_rot(&"arm_l", Vector3(-0.66, 0.0, 0.32) * wind)
	a._add_limb_rot(&"leg_l", Vector3(0.04, 0.0, 0.0) * wind)
	a._add_limb_rot(&"leg_r", Vector3(0.10, 0.0, 0.0) * wind)
	a._add_limb_rot(&"head", Vector3(-0.08, 0.0, 0.0) * wind)
	a._add_limb_rot(&"tool", Vector3(-0.30, 0.0, 0.0) * wind)
	# Impact: axe drives down into the trunk, torso folds forward, knees bend.
	a._add_root_pos(Vector3(0.02, -0.085, 0.33) * down)
	a._add_root_rot(Vector3(0.36, 0.0, -0.055) * down)
	a._add_limb_rot(&"arm_r", Vector3(1.28, 0.05, -0.20) * down)
	a._add_limb_rot(&"arm_l", Vector3(-0.62, 0.0, 0.34) * down)
	a._add_limb_rot(&"leg_l", Vector3(-0.20, 0.0, 0.0) * down)
	a._add_limb_rot(&"leg_r", Vector3(0.16, 0.0, 0.0) * down)
	a._add_limb_rot(&"head", Vector3(0.18, 0.0, 0.0) * down)
	a._add_limb_rot(&"tool", Vector3(0.34, 0.0, 0.0) * down)


## Overhead pickaxe mining: wrist turned so the pick tips sit in the swing
## plane, crouched stance, heavier body drop and recoil on rock impact.
static func _pose_mine(a: ProceduralAnimator, p: float) -> void:
	var wind: float = smoothstep(0.0, 0.46, p) * (1.0 - smoothstep(0.58, MINE_IMPACT, p))
	var down: float = smoothstep(0.58, MINE_IMPACT, p) * (1.0 - smoothstep(MINE_IMPACT, 1.0, p))
	var breathe: float = sin(p * TAU)
	a._add_root_pos(Vector3(0.0, -0.055 + 0.012 * breathe, 0.04))
	a._add_root_rot(Vector3(0.10, 0.0, 0.015 * breathe))
	a._add_limb_rot(&"arm_r", Vector3(-0.52, 0.95, -0.28))
	a._add_limb_rot(&"arm_l", Vector3(-0.58, -0.25, 0.34))
	a._add_limb_rot(&"leg_l", Vector3(-0.16, 0.0, 0.0))
	a._add_limb_rot(&"leg_r", Vector3(0.14, 0.0, 0.0))
	a._add_limb_rot(&"head", Vector3(0.10, 0.0, 0.0))
	a._add_limb_rot(&"tool", Vector3(-0.12, 0.0, 0.0))
	a._add_root_pos(Vector3(0.0, 0.03, -0.08) * wind)
	a._add_root_rot(Vector3(-0.22, 0.0, 0.04) * wind)
	a._add_limb_rot(&"arm_r", Vector3(-0.92, -0.10, -0.04) * wind)
	a._add_limb_rot(&"arm_l", Vector3(-0.56, 0.10, 0.26) * wind)
	a._add_limb_rot(&"leg_r", Vector3(0.10, 0.0, 0.0) * wind)
	a._add_limb_rot(&"head", Vector3(-0.06, 0.0, 0.0) * wind)
	a._add_limb_rot(&"tool", Vector3(-0.32, 0.0, 0.0) * wind)
	a._add_root_pos(Vector3(0.02, -0.10, 0.28) * down)
	a._add_root_rot(Vector3(0.38, 0.0, -0.06) * down)
	a._add_limb_rot(&"arm_r", Vector3(1.22, -0.05, -0.16) * down)
	a._add_limb_rot(&"arm_l", Vector3(-0.48, 0.15, 0.30) * down)
	a._add_limb_rot(&"leg_l", Vector3(-0.22, 0.0, 0.0) * down)
	a._add_limb_rot(&"leg_r", Vector3(0.14, 0.0, 0.0) * down)
	a._add_limb_rot(&"head", Vector3(0.20, 0.0, 0.0) * down)
	a._add_limb_rot(&"tool", Vector3(0.36, 0.0, 0.0) * down)
