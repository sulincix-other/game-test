class_name SkirmishWorkerService
extends RefCounted
## Worker gather / deliver / build tick logic for one SkirmishWorld.
##
## The service never mutates inventories or buildings directly: it calls the
## narrow internal hooks on the world that owns economy and entity lifecycle.

const GATHER_REACH_MARGIN: float = 1.35
const DROPOFF_REACH_MARGIN: float = 0.9
const BUILD_REACH_MARGIN: float = 0.9
## Workers may build a water bridge from shore within this gap to its footprint.
const BRIDGE_BUILD_REACH: float = 8.0
## Worker tends a Field from this far outside its footprint edge.
const FIELD_REACH_MARGIN: float = 0.45
## Ships delivering to a shoreline Dock cannot hug its centre; allow a wider
## reach so the boat can unload from the nearest navigable water.
const NAVAL_DROPOFF_REACH: float = 5.2
## Arrival tolerance when consuming a planned dry-land route waypoint.
const ROUTE_WAYPOINT_DISTANCE: float = 0.15

var _world: SkirmishWorld = null
var _route_targets: Dictionary = {}
## Last known banked resource kind per worker (survives node removal so a
## depleted target can retarget to the nearest same-kind node).
var _remembered_kind: Dictionary = {}
## Last depletion notice timestamp per "player:kind:retargeted" key.
var _last_notice_ms: Dictionary = {}
## Worker fatigue/efficiency system.
var _efficiency: WorkerEfficiencyRules = WorkerEfficiencyRules.new()


func configure(world: SkirmishWorld) -> void:
	_world = world


## Starts or refreshes the full gather loop for a worker (phase is reset so a
## worker already carrying the same resource delivers first).
func assign_gather(unit: SkirmishUnitEntity, node: ResourceNodeEntity) -> void:
	unit.order_gather(node.entity_id)


func assign_build(unit: SkirmishUnitEntity, building: BuildingEntity) -> void:
	unit.order_build(building.entity_id)


## Sends a Worker to repair a damaged own constructed building (cost is paid
## up front by SkirmishWorld.request_repair; the repair state lives there).
func assign_repair(unit: SkirmishUnitEntity, building: BuildingEntity) -> void:
	if unit == null or building == null:
		return
	unit.order_repair(building.entity_id)


## Sends a Worker to walk to a neutral completed bridge/ditch edge and dismantle it.
func assign_demolish(unit: SkirmishUnitEntity, building: BuildingEntity) -> void:
	if unit == null or building == null:
		return
	unit.order_demolish(building.entity_id)


## Sends a Worker to walk to [param position] and plant a neutral sapling there
## (food is spent and the sapling spawns only once the Worker arrives).
func assign_plant(unit: SkirmishUnitEntity, position: Vector3) -> void:
	if unit == null or not position.is_finite():
		return
	_route_targets.erase(unit.entity_id)
	unit.order_plant(position)


## Sends a Worker to tend a completed Field. Reuses the gather/deliver task and
## carry loop with the building's entity id as the gather target.
func assign_field(unit: SkirmishUnitEntity, building: BuildingEntity) -> void:
	if unit == null or building == null:
		return
	unit.order_gather(building.entity_id)


## Sends a Worker to unload its carried resources at an explicit, player-chosen
## drop-off [param building]. [param resume_target_id] is the resource node,
## Field or construction site the worker resumes after unloading (0 = stop).
func assign_deliver(
	unit: SkirmishUnitEntity, building: BuildingEntity, resume_target_id: int = 0
) -> void:
	if unit == null or building == null:
		return
	# Drop any cached detour so the new drop-off leg plans its own route.
	_route_targets.erase(unit.entity_id)
	unit.order_deliver(maxi(resume_target_id, 0), building.entity_id)


func tick_worker(unit: SkirmishUnitEntity, delta: float) -> void:
	if _world == null or unit == null or not is_instance_valid(unit):
		return
	if not unit.is_alive() or not unit.is_worker():
		return
	match unit.get_worker_task():
		SkirmishUnitEntity.TASK_GATHER, SkirmishUnitEntity.TASK_DELIVER:
			_tick_gather_cycle(unit, delta)
		SkirmishUnitEntity.TASK_BUILD:
			_tick_build(unit, delta)
		SkirmishUnitEntity.TASK_REPAIR:
			_tick_repair(unit, delta)
		SkirmishUnitEntity.TASK_DEMOLISH:
			_tick_demolish(unit, delta)
		SkirmishUnitEntity.TASK_PLANT:
			_tick_plant(unit, delta)


func _tick_gather_cycle(unit: SkirmishUnitEntity, delta: float) -> void:
	var phase: StringName = unit.get_gather_phase()
	if phase == SkirmishUnitEntity.PHASE_TO_DROPOFF:
		_tick_delivery(unit, delta)
		return
	_tick_gathering(unit, delta)


func _tick_gathering(unit: SkirmishUnitEntity, delta: float) -> void:
	var node_id: int = unit.get_task_target_id()
	var node: ResourceNodeEntity = _world.get_resource_node_by_id(node_id)
	if node != null and node.awaiting_felling():
		# Safety net: the final chop landed but nobody converted the tree yet.
		_world.handle_tree_felled(node)
		node_id = unit.get_task_target_id()
		node = _world.get_resource_node_by_id(node_id)
	if node == null:
		var field_building: BuildingEntity = _world.get_building_by_id(node_id)
		if _is_own_field(field_building, unit.owner_player_id):
			_tick_field_gathering(unit, field_building, delta)
			return
	if node == null or not node.is_alive():
		var wanted_kind: StringName = _remember_gather_kind(unit, node)
		if _try_retarget_gather(unit, node_id, wanted_kind):
			return
		_notify_node_depleted(unit.owner_player_id, wanted_kind, false)
		if unit.get_carried_amount() > 0:
			_begin_delivery(unit, node_id)
		else:
			unit.order_stop()
		return
	if node.resource_kind == &"tree" and _world.is_tree_work_occupied(node.entity_id, unit.entity_id):
		# Single-chopper rule: another Worker already owns this tree. Retarget
		# to a free same-kind node when possible, otherwise stop cleanly.
		if _try_retarget_gather(unit, node.entity_id, &"wood"):
			return
		unit.order_stop()
		return
	var gathered_kind: StringName = node.get_gathered_kind()
	# Domain guard: ships only harvest fish, land workers never harvest fish.
	if unit.definition != null and unit.definition.is_naval() != node.is_naval_kind():
		unit.order_stop()
		return
	# Carrying a different resource kind: deliver it before harvesting this node.
	var deposit_kind: StringName = _deposit_kind_for(node)
	_remembered_kind[unit.entity_id] = deposit_kind
	if unit.get_carried_amount() > 0 and unit.get_carried_kind() != deposit_kind:
		_begin_delivery(unit, node_id)
		return
	var reach: float = GATHER_REACH_MARGIN + node.get_selection_radius() * 0.5
	var planar: float = Vector2(
		node.global_position.x - unit.global_position.x,
		node.global_position.z - unit.global_position.z
	).length()
	if unit.get_gather_phase() == SkirmishUnitEntity.PHASE_HARVEST and planar > reach + 0.2:
		# Mobile nodes (deer) may flee mid-harvest: chase the live position.
		unit.set_gather_phase(SkirmishUnitEntity.PHASE_TO_NODE)
	if unit.get_gather_phase() != SkirmishUnitEntity.PHASE_HARVEST:
		_plan_route_entity(unit, &"gather", node.entity_id, node.global_position)
		var arrived: bool = _advance_worker_to(unit, node.global_position, reach, delta)
		if not arrived:
			return
		unit.set_gather_phase(SkirmishUnitEntity.PHASE_HARVEST)
	if node.requires_harvest_work():
		_perform_harvest_work(unit, node, delta)
		return
	_harvest(unit, node, delta)


## Pre-harvest stage: the worker slaughters/hunts a living animal or chops a
## standing tree. No resources are produced here; the node transitions to
## carcass (butcherable) or felled (world spawns the log pile and retargets).
func _perform_harvest_work(unit: SkirmishUnitEntity, node: ResourceNodeEntity, delta: float) -> void:
	var definition: UnitDefinition = unit.definition
	if definition == null:
		unit.order_stop()
		return
	var rate_kind: StringName = node.get_gathered_kind()
	var work_multiplier: float = unit.get_harvest_work_multiplier(rate_kind)
	if work_multiplier <= 0.0:
		unit.order_stop()
		return
	# Apply worker efficiency (fatigue) multiplier to harvest work rate.
	var efficiency: float = _efficiency.tick_worker_efficiency(unit.entity_id, delta, SkirmishUnitEntity.TASK_GATHER)
	var outcome: Dictionary = node.apply_harvest_work(delta * work_multiplier * efficiency)
	var strikes: int = int(outcome.get("strikes", 0))
	if strikes > 0:
		_world.report_harvest_strikes(node, strikes, unit.global_position, unit.entity_id)
	if bool(outcome.get("killed", false)):
		_world.handle_game_killed(node, false, unit.owner_player_id)
	if bool(outcome.get("felled", false)):
		# handle_tree_felled retargets every gatherer of this tree, including
		# this unit, to the newly spawned log pile at the same position.
		_world.handle_tree_felled(node)


func _harvest(unit: SkirmishUnitEntity, node: ResourceNodeEntity, delta: float) -> void:
	var definition: UnitDefinition = unit.definition
	if definition == null or definition.carry_capacity <= 0:
		unit.order_stop()
		return
	var gathered_kind: StringName = node.get_gathered_kind()
	var gather_rate: float = unit.get_effective_gather_rate(gathered_kind) * _world.get_nation_gather_multiplier(unit.owner_player_id, gathered_kind)
	if gather_rate <= 0.0:
		unit.order_stop()
		return
	# Apply worker efficiency (fatigue) multiplier to gather rate.
	var efficiency: float = _efficiency.tick_worker_efficiency(unit.entity_id, delta, SkirmishUnitEntity.TASK_GATHER)
	gather_rate *= efficiency
	var room: int = definition.carry_capacity - unit.get_carried_amount()
	var wanted: int = unit.accumulate_harvest(gather_rate, delta)
	var amount: int = mini(mini(wanted, room), node.get_remaining())
	if amount > 0:
		var taken: int = node.take(amount)
		if taken > 0:
			unit.set_carried(_deposit_kind_for(node), unit.get_carried_amount() + taken)
	if node.get_remaining() <= 0:
		_world.handle_resource_node_depleted(node, unit.owner_player_id)
	if unit.get_carried_amount() >= definition.carry_capacity:
		_begin_delivery(unit, node.entity_id if node.is_alive() else 0)
	elif not node.is_alive() or node.get_remaining() <= 0:
		if unit.get_carried_amount() > 0:
			_begin_delivery(unit, 0)
		else:
			unit.order_stop()


## True when [param building] is a living, completed, owned Field.
func _is_own_field(building: BuildingEntity, player_id: int) -> bool:
	if building == null or not is_instance_valid(building):
		return false
	if not building.is_alive() or not building.is_constructed():
		return false
	if building.owner_player_id != player_id or not building.is_field():
		return false
	return building.get_field_state() != null


## Worker tending loop for a completed Field: walk to the footprint edge, harvest
## food from the field's finite store into the normal carry loop, deliver to the
## nearest food drop-off and resume on the field while it is still ready.
func _tick_field_gathering(unit: SkirmishUnitEntity, building: BuildingEntity, delta: float) -> void:
	var field_state: FieldState = building.get_field_state()
	if (
		not _is_own_field(building, unit.owner_player_id) or field_state == null
		or not field_state.is_ready() or field_state.get_remaining() <= 0
	):
		if unit.get_carried_amount() > 0:
			_begin_delivery(unit, building.entity_id)
		else:
			unit.order_stop()
		return
	if unit.get_carried_amount() > 0 and unit.get_carried_kind() != &"food":
		_begin_delivery(unit, building.entity_id)
		return
	var field_margin: float = FIELD_REACH_MARGIN
	if (
		unit.get_gather_phase() == SkirmishUnitEntity.PHASE_HARVEST
		and _building_gap(building, unit.global_position) > field_margin + 0.2
	):
		unit.set_gather_phase(SkirmishUnitEntity.PHASE_TO_NODE)
	if unit.get_gather_phase() != SkirmishUnitEntity.PHASE_HARVEST:
		_plan_route_entity(unit, &"gather", building.entity_id, building.global_position)
		var arrived: bool = _advance_worker_to_building(unit, building, field_margin, delta)
		if not arrived:
			return
		unit.set_gather_phase(SkirmishUnitEntity.PHASE_HARVEST)
	var definition: UnitDefinition = unit.definition
	if definition == null or definition.carry_capacity <= 0:
		unit.order_stop()
		return
	var rate: float = (
		unit.get_effective_gather_rate(FieldState.WORK_KIND)
		* _world.get_nation_gather_multiplier(unit.owner_player_id, FieldState.WORK_KIND)
	)
	if rate <= 0.0:
		unit.order_stop()
		return
	var room: int = definition.carry_capacity - unit.get_carried_amount()
	var wanted: int = unit.accumulate_harvest(rate, delta)
	var amount: int = mini(mini(wanted, room), field_state.get_remaining())
	if amount > 0:
		var taken: int = field_state.take(amount)
		if taken > 0:
			unit.set_carried(&"food", unit.get_carried_amount() + taken)
		if field_state.get_remaining() <= 0 and field_state.is_depleted():
			_world.handle_field_depleted(building, unit.owner_player_id)
	if unit.get_carried_amount() >= definition.carry_capacity:
		_begin_delivery(unit, building.entity_id)
	elif not field_state.is_ready():
		if unit.get_carried_amount() > 0:
			_begin_delivery(unit, building.entity_id)
		else:
			unit.order_stop()


## Resource kind banked on delivery: berry/sheep/deer/boar/fish all yield
## `food`, trees/log piles/stacks yield `wood` (via get_gathered_kind), others
## stay as-is. Rule table lives in [HarvestState].
static func _deposit_kind_for(node: ResourceNodeEntity) -> StringName:
	return HarvestState.get_deposit_kind(node.get_gathered_kind())


func _begin_delivery(unit: SkirmishUnitEntity, node_id: int) -> void:
	var naval: bool = unit.definition != null and unit.definition.is_naval()
	var trader: bool = unit.is_trader_worker()
	var dropoff: BuildingEntity = _find_nearest_dropoff(
		unit.owner_player_id, unit.get_carried_kind(), unit.global_position, naval, trader
	)
	if dropoff == null:
		if trader:
			# Traders keep their cargo and wait for a Market/Bazaar instead of
			# silently idling; the delivery tick resumes once one is completed.
			_wait_for_trader_dropoff(unit, node_id)
			return
		# No completed drop-off exists yet: keep the cargo and wait idle.
		unit.order_stop()
		return
	unit.order_deliver(node_id, dropoff.entity_id)


## Parks a Trader in the deliver phase with no drop-off target so the worker
## tick keeps polling for a Market/Bazaar (auto-resumes when one completes).
## Feedback is throttled per player by the world.
func _wait_for_trader_dropoff(unit: SkirmishUnitEntity, node_id: int) -> void:
	_route_targets.erase(unit.entity_id)
	_world.notify_trader_missing_dropoff(unit.owner_player_id, unit.entity_id)
	if (
		unit.get_worker_task() != SkirmishUnitEntity.TASK_DELIVER
		or unit.get_gather_phase() != SkirmishUnitEntity.PHASE_TO_DROPOFF
		or unit.get_dropoff_id() != 0
		or unit.has_move_via()
	):
		unit.order_deliver(node_id, 0)


func _tick_delivery(unit: SkirmishUnitEntity, delta: float) -> void:
	var naval: bool = unit.definition != null and unit.definition.is_naval()
	var trader: bool = unit.is_trader_worker()
	var dropoff: BuildingEntity = _world.get_building_by_id(unit.get_dropoff_id())
	if not _is_valid_dropoff(dropoff, unit.owner_player_id, unit.get_carried_kind(), naval, trader):
		dropoff = _find_nearest_dropoff(
			unit.owner_player_id, unit.get_carried_kind(), unit.global_position, naval, trader
		)
		if dropoff == null:
			if trader:
				_wait_for_trader_dropoff(unit, unit.get_task_target_id())
				return
			unit.order_stop()
			return
		unit.set_dropoff_id(dropoff.entity_id)
	elif naval and not _world.can_naval_reach(
		Vector2(unit.global_position.x, unit.global_position.z),
		Vector2(dropoff.global_position.x, dropoff.global_position.z)
	):
		# A different water body's Dock cannot serve this boat: retarget the
		# nearest reachable food drop-off instead of sailing into a bank.
		var reachable: BuildingEntity = _find_nearest_dropoff(
			unit.owner_player_id, unit.get_carried_kind(), unit.global_position, true, trader
		)
		if reachable == null:
			unit.order_stop()
			return
		dropoff = reachable
		unit.set_dropoff_id(dropoff.entity_id)
	_plan_route_entity(
		unit, &"deliver", dropoff.entity_id, dropoff.global_position,
		unit.get_task_target_id()
	)
	var arrived: bool
	if naval:
		var reach: float = maxf(
			dropoff.get_footprint_radius() + DROPOFF_REACH_MARGIN, NAVAL_DROPOFF_REACH
		)
		arrived = _advance_worker_to(unit, dropoff.global_position, reach, delta)
	else:
		arrived = _advance_worker_to_building(unit, dropoff, DROPOFF_REACH_MARGIN, delta)
	if not arrived:
		return
	var kind: StringName = unit.get_carried_kind()
	var amount: int = unit.get_carried_amount()
	if amount > 0:
		if trader:
			var outcome: Dictionary = _world.deposit_trader_cargo(unit, dropoff)
			if not bool(outcome.get("ok", false)):
				# Defensive re-validation: the Market/Bazaar vanished or changed
				# between the resolver and deposit; keep cargo and retry/wait.
				_route_targets.erase(unit.entity_id)
				if StringName(outcome.get("reason", &"")) == &"trader_requires_market":
					_wait_for_trader_dropoff(unit, unit.get_task_target_id())
				return
		else:
			_world.deposit_gathered_resource(unit.owner_player_id, kind, amount)
			unit.clear_carried()
	else:
		unit.clear_carried()
	var node_id: int = unit.get_task_target_id()
	var node: ResourceNodeEntity = _world.get_resource_node_by_id(node_id)
	if node != null and node.is_alive() and node.get_remaining() > 0:
		unit.order_gather(node.entity_id)
		return
	var field_building: BuildingEntity = _world.get_building_by_id(node_id)
	if (
		_is_own_field(field_building, unit.owner_player_id)
		and field_building.get_field_state().is_ready()
		and field_building.get_field_state().get_remaining() > 0
	):
		unit.order_gather(field_building.entity_id)
	elif _is_valid_build_target(field_building, unit.owner_player_id):
		# Manual delivery interrupted construction: resume helping to build.
		unit.order_build(field_building.entity_id)
	else:
		var wanted_kind: StringName = StringName(str(_remembered_kind.get(unit.entity_id, &"")))
		if not _retarget_after_delivery(unit, node_id, wanted_kind):
			unit.order_stop()


## Remembers (or recalls) the banked resource kind for [param unit], so a
## removed/regrowing node can be replaced by the nearest same-kind node.
func _remember_gather_kind(unit: SkirmishUnitEntity, node: ResourceNodeEntity) -> StringName:
	if unit == null or not is_instance_valid(unit):
		return &""
	if node != null and is_instance_valid(node):
		var kind: StringName = WorkerRetargetRules.node_deposit_kind(node)
		if kind != &"":
			_remembered_kind[unit.entity_id] = kind
			return kind
	var remembered: Variant = _remembered_kind.get(unit.entity_id, &"")
	if remembered is StringName:
		return remembered as StringName
	if remembered is String:
		return StringName(remembered)
	return &""


## Switches a gathering worker to the nearest reachable same-kind node after
## its target depleted. One deterministic read-only search per call: never
## loops, never retargets onto a dead/regrowing node or through fog.
func _try_retarget_gather(
	unit: SkirmishUnitEntity, old_node_id: int, deposit_kind: StringName
) -> bool:
	if unit == null or deposit_kind == &"":
		return false
	var exclude: Array[int] = []
	if old_node_id > 0:
		exclude.append(old_node_id)
	var replacement: ResourceNodeEntity = WorkerRetargetRules.find_nearest(
		_world, unit, deposit_kind, exclude
	)
	if replacement == null:
		return false
	_route_targets.erase(unit.entity_id)
	_remembered_kind[unit.entity_id] = deposit_kind
	unit.retarget_gather_node(replacement.entity_id)
	if (
		unit.get_gather_phase() == SkirmishUnitEntity.PHASE_HARVEST
		and unit.get_carried_amount() <= 0
	):
		unit.set_gather_phase(SkirmishUnitEntity.PHASE_TO_NODE)
	_notify_node_depleted(unit.owner_player_id, deposit_kind, true)
	return true


## After unloading, hands the worker a fresh same-kind gather task when its
## original node vanished/depleted; returns false so the caller stops it.
func _retarget_after_delivery(
	unit: SkirmishUnitEntity, old_node_id: int, deposit_kind: StringName
) -> bool:
	if unit == null or deposit_kind == &"":
		return false
	var exclude: Array[int] = []
	if old_node_id > 0:
		exclude.append(old_node_id)
	var replacement: ResourceNodeEntity = WorkerRetargetRules.find_nearest(
		_world, unit, deposit_kind, exclude
	)
	if replacement == null:
		_notify_node_depleted(unit.owner_player_id, deposit_kind, false)
		return false
	_route_targets.erase(unit.entity_id)
	_remembered_kind[unit.entity_id] = deposit_kind
	unit.order_gather(replacement.entity_id)
	_notify_node_depleted(unit.owner_player_id, deposit_kind, true)
	return true


## Throttled, player-facing depletion feedback through the world's existing
## `feedback` signal (presentation toast + idle-worker button show it live).
func _notify_node_depleted(
	player_id: int, deposit_kind: StringName, retargeted: bool
) -> void:
	if player_id <= 0 or deposit_kind == &"" or _world == null or not is_instance_valid(_world):
		return
	if not _world.has_signal(&"feedback"):
		return
	var key: String = "%d:%s:%s" % [
		player_id, String(deposit_kind), "retargeted" if retargeted else "idle",
	]
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - int(_last_notice_ms.get(key, -1000000)) < WorkerRetargetRules.NOTICE_THROTTLE_MS:
		return
	_last_notice_ms[key] = now_ms
	var label: String = WorkerRetargetRules.deposit_kind_label(deposit_kind)
	var message: String = (
		"%s node depleted — workers retargeted." % label if retargeted
		else "Workers idle: %s node depleted." % label
	)
	_world.emit_signal(&"feedback", player_id, message, false)


func _tick_build(unit: SkirmishUnitEntity, delta: float) -> void:
	var building: BuildingEntity = _world.get_building_by_id(unit.get_task_target_id())
	if not _is_valid_build_target(building, unit.owner_player_id):
		unit.order_stop()
		return
	if (
		building.definition != null and building.definition.is_bridge
		and _world.is_water_position(building.global_position.x, building.global_position.z, 0.0)
	):
		# Water bridges: workers build from shore within a generous reach
		# instead of pathing onto the (still unfinished, non-walkable) water
		# footprint. Land bridges use the ordinary routed approach below.
		if _building_gap(building, unit.global_position) > BRIDGE_BUILD_REACH:
			_advance_with_sidestep(unit, building.global_position, 0.0, delta)
			_world.clamp_entity_to_bounds(unit, SkirmishWorld.MOVE_BOUNDS_INSET)
			_world.snap_unit_to_ground(unit)
		if _building_gap(building, unit.global_position) > BRIDGE_BUILD_REACH:
			return
	elif building.definition != null and WallLinePlanner.is_wall(building.definition):
		# Walls/gates: approach the nearest accessible footprint edge from the
		# worker's current side instead of routing to the blocked centre (which
		# detours around the wall line). Chained adjacent segments need almost
		# no travel; workers already within build reach start immediately.
		if not _advance_wall_worker_to_building(unit, building, BUILD_REACH_MARGIN, delta):
			return
	else:
		_plan_route_entity(unit, &"build", building.entity_id, building.global_position)
		var arrived: bool = _advance_worker_to_building(unit, building, BUILD_REACH_MARGIN, delta)
		if not arrived:
			return
	if unit.definition == null or building.definition == null:
		unit.order_stop()
		return
	# Apply worker efficiency (fatigue) multiplier to build rate.
	var efficiency: float = _efficiency.tick_worker_efficiency(unit.entity_id, delta, SkirmishUnitEntity.TASK_BUILD)
	var progress: float = unit.get_effective_build_power() * delta * efficiency / building.definition.build_time_seconds
	if building.advance_construction(progress):
		_world.handle_building_completed(building)
		# Chained wall lines reassign this worker to the next site inside the hook.
		if (
			unit.get_worker_task() == SkirmishUnitEntity.TASK_BUILD
			and unit.get_task_target_id() != building.entity_id
		):
			return
		unit.order_stop()


## Nearest accessible stand-off point on the target wall/gate footprint grown
## by unit body radius + small clearance, measured from the worker's current
## side. Falls back to perimeter samples sorted by distance when the nearest
## face point is blocked by neighbouring walls/water/obstacles.
func _wall_build_approach_point(unit: SkirmishUnitEntity, building: BuildingEntity) -> Vector3:
	var obb: Dictionary = _world.get_building_obb(building)
	var half: Vector2 = obb["half"] as Vector2
	var grow: float = SkirmishWorld.UNIT_BODY_RADIUS + 0.08
	var hx: float = half.x + grow
	var hz: float = half.y + grow
	var worker_xz := Vector2(unit.global_position.x, unit.global_position.z)
	var local: Vector2 = FootprintCollision.to_local(obb, worker_xz)
	var clamped := Vector2(clampf(local.x, -hx, hx), clampf(local.y, -hz, hz))
	if absf(local.x) < hx - 0.0001 and absf(local.y) < hz - 0.0001:
		# Worker inside the grown footprint: push to the nearest face.
		var push_x: float = hx - absf(local.x)
		var push_z: float = hz - absf(local.y)
		if push_x <= push_z:
			clamped.x = hx if local.x >= 0.0 else -hx
		else:
			clamped.y = hz if local.y >= 0.0 else -hz
	var primary_world: Vector2 = FootprintCollision.to_world(obb, clamped)
	var candidates: Array[Vector2] = [primary_world]
	for face: Vector2 in [
		Vector2(hx, clampf(local.y, -hz, hz)),
		Vector2(-hx, clampf(local.y, -hz, hz)),
		Vector2(clampf(local.x, -hx, hx), hz),
		Vector2(clampf(local.x, -hx, hx), -hz),
		Vector2(hx, hz), Vector2(-hx, hz), Vector2(hx, -hz), Vector2(-hx, -hz),
	]:
		candidates.append(FootprintCollision.to_world(obb, face))
	# Deterministic distance ordering (stable tie-break keeps primary first).
	var indexed: Array[Dictionary] = []
	for index: int in range(candidates.size()):
		if index > 0 and candidates[index].distance_squared_to(primary_world) <= 0.0001:
			continue
		indexed.append({
			"point": candidates[index],
			"distance": candidates[index].distance_squared_to(worker_xz),
			"order": index,
		})
	indexed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da: float = float(a["distance"])
		var db: float = float(b["distance"])
		if not is_equal_approx(da, db):
			return da < db
		return int(a["order"]) < int(b["order"])
	)
	for entry: Dictionary in indexed:
		var point: Vector2 = entry["point"] as Vector2
		if _is_wall_approach_point_free(point):
			return Vector3(point.x, unit.global_position.y, point.y)
	return Vector3(primary_world.x, unit.global_position.y, primary_world.y)


func _is_wall_approach_point_free(point: Vector2) -> bool:
	var bounds: Rect2 = _world.get_bounds().grow(-SkirmishWorld.MOVE_BOUNDS_INSET)
	if bounds.size.x > 0.0 and not bounds.has_point(point):
		return false
	return not _world.is_position_blocked_for_unit(
		point.x, point.y, SkirmishWorld.UNIT_BODY_RADIUS, &"land"
	)


## Straight-line clearance probe for short local wall approaches (0.25 m
## samples against the authoritative blocker query, wider than grid cells).
func _wall_straight_path_clear(from_xz: Vector2, to_xz: Vector2) -> bool:
	var delta: Vector2 = to_xz - from_xz
	var distance: float = delta.length()
	if distance <= 0.0001:
		return true
	var steps: int = maxi(2, int(ceil(distance / 0.25)))
	for index: int in range(1, steps + 1):
		var t: float = float(index) / float(steps)
		var point: Vector2 = from_xz.lerp(to_xz, t)
		if _world.is_position_blocked_for_unit(
			point.x, point.y, SkirmishWorld.UNIT_BODY_RADIUS, &"land"
		):
			return false
	return true


## Wall/gate build approach: immediate build when already within reach;
## otherwise steers to the nearest accessible stand-off point (direct local
## step when clear, global route fallback only when truly blocked).
func _advance_wall_worker_to_building(
	unit: SkirmishUnitEntity, building: BuildingEntity, margin: float, delta: float,
	min_gap: float = 0.0
) -> bool:
	if building == null or not is_instance_valid(building):
		return false
	var gap: float = _building_gap(building, unit.global_position)
	if unit.has_move_via() and gap <= margin and gap >= min_gap:
		# Already in reach of the next chain segment: drop any stale detour.
		unit.set_move_via([] as Array[Vector3])
		_route_targets.erase(unit.entity_id)
		return true
	if gap <= margin and gap >= min_gap:
		_route_targets.erase(unit.entity_id)
		return true
	var approach: Vector3 = _wall_build_approach_point(unit, building)
	if unit.has_move_via():
		var waypoint: Vector3 = unit.peek_move_via()
		if _advance_with_sidestep(unit, waypoint, ROUTE_WAYPOINT_DISTANCE, delta):
			unit.pop_move_via()
			if not unit.has_move_via():
				_route_targets.erase(unit.entity_id)
		_world.clamp_entity_to_bounds(unit, SkirmishWorld.MOVE_BOUNDS_INSET)
		_world.snap_unit_to_ground(unit)
		gap = _building_gap(building, unit.global_position)
		if gap <= margin and gap >= min_gap:
			unit.set_move_via([] as Array[Vector3])
			_route_targets.erase(unit.entity_id)
			return true
		return false
	var from_xz := Vector2(unit.global_position.x, unit.global_position.z)
	var approach_xz := Vector2(approach.x, approach.z)
	if _wall_straight_path_clear(from_xz, approach_xz):
		_route_targets.erase(unit.entity_id)
	else:
		_plan_route_to_point(unit, &"build_wall", building.entity_id, approach)
		if unit.has_move_via():
			var first_waypoint: Vector3 = unit.peek_move_via()
			if _advance_with_sidestep(unit, first_waypoint, ROUTE_WAYPOINT_DISTANCE, delta):
				unit.pop_move_via()
				if not unit.has_move_via():
					_route_targets.erase(unit.entity_id)
			_world.clamp_entity_to_bounds(unit, SkirmishWorld.MOVE_BOUNDS_INSET)
			_world.snap_unit_to_ground(unit)
			gap = _building_gap(building, unit.global_position)
			return gap <= margin and gap >= min_gap
	_advance_with_sidestep(unit, approach, 0.05, delta)
	_world.clamp_entity_to_bounds(unit, SkirmishWorld.MOVE_BOUNDS_INSET)
	_world.snap_unit_to_ground(unit)
	gap = _building_gap(building, unit.global_position)
	return gap <= margin and gap >= min_gap


## Plans/caches a land route to an explicit approach point for wall builds.
func _plan_route_to_point(
	unit: SkirmishUnitEntity, kind: StringName, target_id: int, target: Vector3
) -> void:
	if unit.has_move_via():
		return
	var cached_variant: Variant = _route_targets.get(unit.entity_id)
	if cached_variant is Dictionary:
		var cached: Dictionary = cached_variant as Dictionary
		if cached.get("kind") == kind and int(cached.get("target_id", 0)) == target_id:
			var cached_target: Variant = cached.get("target")
			if cached_target is Vector3 and (cached_target as Vector3).distance_to(target) <= 1.2:
				return
	_route_targets[unit.entity_id] = {
		"kind": kind, "target_id": target_id, "aux_id": 0, "target": target,
	}
	var from2 := Vector2(unit.global_position.x, unit.global_position.z)
	var to2 := Vector2(target.x, target.z)
	var via: Array[Vector3] = _world.plan_land_route(from2, to2)
	if not via.is_empty():
		unit.set_move_via(via)


## Walks to the damaged building edge and applies authoritative repair work.
## Interrupting the Worker (any other order) drops it from the repair crew on
## the next validation; when no crew remains the world clears the repair state.
func _tick_repair(unit: SkirmishUnitEntity, delta: float) -> void:
	var building: BuildingEntity = _world.get_building_by_id(unit.get_task_target_id())
	if not _world.can_continue_repair(unit, building):
		unit.order_stop()
		return
	_plan_route_entity(unit, &"repair", building.entity_id, building.global_position)
	var arrived: bool = _advance_worker_to_building(unit, building, BUILD_REACH_MARGIN, delta)
	if not arrived:
		return
	# Apply worker efficiency (fatigue) multiplier to repair work rate.
	var efficiency: float = _efficiency.tick_worker_efficiency(unit.entity_id, delta, SkirmishUnitEntity.TASK_REPAIR)
	_world.apply_repair_work(unit, building, delta * efficiency)


## Walks to the neutral bridge/ditch edge (outside its footprint) and applies
## authoritative demolition work. Interruptions/death prune the crew in world.
func _tick_demolish(unit: SkirmishUnitEntity, delta: float) -> void:
	var building: BuildingEntity = _world.get_building_by_id(unit.get_task_target_id())
	if not _world.can_continue_demolish(unit, building):
		unit.order_stop()
		return
	_plan_route_entity(unit, &"demolish", building.entity_id, building.global_position)
	if not _advance_wall_worker_to_building(
		unit, building, SkirmishWorld.DEMOLISH_REACH_MARGIN, delta, 0.05
	):
		return
	var efficiency: float = _efficiency.tick_worker_efficiency(
		unit.entity_id, delta, SkirmishUnitEntity.TASK_DEMOLISH
	)
	_world.apply_demolish_work(unit, building, delta * efficiency)


## Drops cached per-worker route leg targets (called when gate/open routes change).
func clear_route_targets() -> void:
	_route_targets.clear()


## Resets efficiency/fatigue state for a worker (e.g., on death or removal).
func reset_worker_efficiency(worker_id: int) -> void:
	_efficiency.reset_worker_fatigue(worker_id)
	_route_targets.erase(worker_id)


## Clears all cached state (match restart).
func reset_all_state() -> void:
	_efficiency.reset_all_state()
	_route_targets.clear()
	_remembered_kind.clear()
	_last_notice_ms.clear()


## Plans a detour around blockers once per target leg: the land route planner
## for Workers, the naval route planner for ships (around islands and pond
## banks, staying on navigable water).
## Walks the Worker to its planting target and asks the world to complete the
## planting once within reach. Validation/cost/spawn stay authoritative in the
## world; a rejected arrival simply stops the Worker.
func _tick_plant(unit: SkirmishUnitEntity, delta: float) -> void:
	var target: Vector3 = unit.get_plant_target()
	if not target.is_finite():
		unit.order_stop()
		return
	_plan_route_entity(unit, &"plant", 0, target)
	var arrived: bool = _advance_worker_to(unit, target, TreePlantingRules.WORKER_REACH, delta)
	if not arrived:
		return
	_route_targets.erase(unit.entity_id)
	_world.complete_sapling_planting(unit, target)
	unit.order_stop()


## Plans a route once per target leg without allocating formatted key strings
## on every worker tick. [param aux_id] distinguishes legs to the same target
## (for example delivery to the same drop-off with a different resume node).
func _plan_route_entity(
	unit: SkirmishUnitEntity, kind: StringName, target_id: int, target: Vector3,
	aux_id: int = 0
) -> void:
	if unit.has_move_via():
		return
	var cached_variant: Variant = _route_targets.get(unit.entity_id)
	if cached_variant is Dictionary:
		var cached: Dictionary = cached_variant as Dictionary
		if (
			cached.get("kind") == kind
			and int(cached.get("target_id", 0)) == target_id
			and int(cached.get("aux_id", 0)) == aux_id
		):
			var cached_target: Variant = cached.get("target")
			if cached_target is Vector3 and (cached_target as Vector3).distance_to(target) <= 0.6:
				return
	_route_targets[unit.entity_id] = {
		"kind": kind, "target_id": target_id, "aux_id": aux_id, "target": target,
	}
	var from2 := Vector2(unit.global_position.x, unit.global_position.z)
	var to2 := Vector2(target.x, target.z)
	var via: Array[Vector3]
	if unit.definition != null and unit.definition.is_naval():
		via = _world.plan_naval_route(from2, to2)
	else:
		via = _world.plan_land_route(from2, to2)
	if not via.is_empty():
		unit.set_move_via(via)


func _advance_worker_to(
	unit: SkirmishUnitEntity, target: Vector3, stop_distance: float, delta: float
) -> bool:
	if unit.has_move_via():
		var waypoint: Vector3 = unit.peek_move_via()
		if _advance_with_sidestep(unit, waypoint, ROUTE_WAYPOINT_DISTANCE, delta):
			unit.pop_move_via()
			if not unit.has_move_via():
				_route_targets.erase(unit.entity_id)
		# Authoritative guard: a detour waypoint can never carry a worker out.
		_world.clamp_entity_to_bounds(unit, SkirmishWorld.MOVE_BOUNDS_INSET)
		_world.snap_unit_to_ground(unit)
		if unit.has_move_via():
			return false
		var remaining: float = Vector2(
			target.x - unit.global_position.x, target.z - unit.global_position.z
		).length()
		return remaining <= stop_distance
	var arrived: bool = _advance_with_sidestep(unit, target, stop_distance, delta)
	_world.clamp_entity_to_bounds(unit, SkirmishWorld.MOVE_BOUNDS_INSET)
	_world.snap_unit_to_ground(unit)
	return arrived


## Advances one step and, when collision blocks the straight line (e.g. a
## choppable tree ignored/behind a cached route waypoint), tries a perpendicular
## sidestep so carriers cannot stall against natural obstacles forever.
func _advance_with_sidestep(
	unit: SkirmishUnitEntity, target: Vector3, stop_distance: float, delta: float
) -> bool:
	var arrived: bool = unit.advance_towards(target, stop_distance, delta)
	if not unit.was_step_blocked():
		return arrived
	var offset := Vector2(target.x - unit.global_position.x, target.z - unit.global_position.z)
	if offset.length_squared() <= 0.0001 or delta <= 0.0:
		return arrived
	var direction: Vector2 = offset.normalized()
	var side := Vector2(-direction.y, direction.x)
	var step: float = maxf(unit.get_move_speed() * delta, 0.02)
	var domain: StringName = (
		&"naval" if unit.definition != null and unit.definition.is_naval() else &"land"
	)
	for sign_value: float in [1.0, -1.0]:
		var candidate: Vector2 = (
			Vector2(unit.global_position.x, unit.global_position.z)
			+ side * sign_value * step * 1.5
		)
		if _world.is_position_blocked_for_unit(
			candidate.x, candidate.y, SkirmishWorld.UNIT_BODY_RADIUS, domain
		):
			continue
		unit.global_position.x = candidate.x
		unit.global_position.z = candidate.y
		_world.clamp_entity_to_bounds(unit, SkirmishWorld.MOVE_BOUNDS_INSET)
		_world.snap_unit_to_ground(unit)
		return false
	return arrived


## Distance from [param point] to the edge of [param building]'s footprint
## (0 when inside). Uses the world OBB so square/rectangular footprints and
## rotated walls/gates all measure from their real edge, never from a radial
## centre distance that under-reaches corners.
func _building_gap(building: BuildingEntity, point: Vector3) -> float:
	if building == null or not is_instance_valid(building) or _world == null:
		return INF
	var obb: Dictionary = _world.get_building_obb(building)
	return FootprintCollision.distance_to_point(obb, Vector2(point.x, point.z))


## Advances a worker toward [param building] and returns true once it stands
## within [param margin] metres of the footprint edge. Land buildings block
## movement at footprint + body radius, so a radial centre-distance check
## stalls forever near building corners (e.g. returning cargo to a Town
## Center); this OBB-gap arrival works from every approach direction.
func _advance_worker_to_building(
	unit: SkirmishUnitEntity, building: BuildingEntity, margin: float, delta: float
) -> bool:
	if building == null or not is_instance_valid(building):
		return false
	if unit.has_move_via():
		var waypoint: Vector3 = unit.peek_move_via()
		if _advance_with_sidestep(unit, waypoint, ROUTE_WAYPOINT_DISTANCE, delta):
			unit.pop_move_via()
			if not unit.has_move_via():
				_route_targets.erase(unit.entity_id)
		_world.clamp_entity_to_bounds(unit, SkirmishWorld.MOVE_BOUNDS_INSET)
		_world.snap_unit_to_ground(unit)
		if unit.has_move_via():
			return false
		if _building_gap(building, unit.global_position) <= margin:
			return true
	if _building_gap(building, unit.global_position) <= margin:
		return true
	# Close the remaining gap toward the centre; collision (or the gap check
	# next tick) stops the body at the footprint edge + body radius, which is
	# always inside the interaction margins above.
	_advance_with_sidestep(unit, building.global_position, 0.0, delta)
	_world.clamp_entity_to_bounds(unit, SkirmishWorld.MOVE_BOUNDS_INSET)
	_world.snap_unit_to_ground(unit)
	return _building_gap(building, unit.global_position) <= margin


func _find_nearest_dropoff(
	player_id: int,
	kind: StringName,
	from: Vector3,
	naval: bool = false,
	trader: bool = false
) -> BuildingEntity:
	var best: BuildingEntity = null
	var best_distance: float = INF
	for building: BuildingEntity in _world.get_buildings(player_id):
		if not _is_valid_dropoff(building, player_id, kind, naval, trader):
			continue
		if naval and not _world.can_naval_reach(
			Vector2(from.x, from.z),
			Vector2(building.global_position.x, building.global_position.z)
		):
			continue
		var distance: float = Vector2(
			building.global_position.x - from.x, building.global_position.z - from.z
		).length_squared()
		if distance < best_distance:
			best_distance = distance
			best = building
	return best


func _is_valid_dropoff(
	building: BuildingEntity,
	player_id: int,
	kind: StringName,
	naval: bool = false,
	trader: bool = false
) -> bool:
	if building == null or not is_instance_valid(building):
		return false
	if not building.is_alive() or not building.is_constructed():
		return false
	if building.owner_player_id != player_id or building.definition == null:
		return false
	if not building.definition.accepts_dropoff(kind):
		return false
	if trader and not _world.can_trader_deliver_to(building):
		return false
	if naval:
		# Ships can only unload at a drop-off whose centre is within naval
		# unloading reach of still water (a shoreline Dock, not an inland TC).
		var map_definition: MapDefinition = _world.get_map_definition()
		if map_definition == null:
			return false
		return TerrainShape.water_distance(
			map_definition, building.global_position.x, building.global_position.z
		) <= NAVAL_DROPOFF_REACH
	return true


func _is_valid_build_target(building: BuildingEntity, player_id: int) -> bool:
	if building == null or not is_instance_valid(building):
		return false
	if not building.is_alive() or building.is_constructed():
		return false
	return building.owner_player_id == player_id
