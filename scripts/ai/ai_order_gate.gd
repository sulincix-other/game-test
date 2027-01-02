extends RefCounted
## Route-cost gate for AI unit intents.
##
## Every AI move order makes the world plan a full route per unit (reachable
## destination resolution + A*), and partial/no-path searches are the most
## expensive of all. Profiling showed AI decision spikes were dominated by
## these synchronous route plans (contest/retreat/regroup moves issued in one
## burst on the same tick). The gate:
## - skips re-planning a move the unit is still executing (same requested
##   destination and unchanged world-resolved target), and
## - caps route-planning unit orders per AI tick ([constant ROUTE_BUDGET_PER_TICK]);
##   overflow is queued (latest order per unit wins) and drained in FIFO order
##   on the following AI ticks, so one decision never plans dozens of routes
##   in a single frame.
## Fully deterministic: budgets are unit counts, never wall-clock; queue order
## is insertion order. Intent-only: every order still goes through the public
## world request API with full server validation.

const ProfilerScript = preload("res://scripts/ai/ai_decision_profiler.gd")
## Same tolerance the callers use for "already ordered there".
const SAME_DESTINATION_TOLERANCE: float = 1.5
## Resolved move target equality tolerance (world writes it once per order).
const RESOLVED_TARGET_EPSILON: float = 0.05
## Unit routes the AI may request per AI tick before queueing (one cross-map
## land route costs ~8 ms avg / up to ~120 ms on 4-8 player maps, see
## docs/performance/post_1_3_0_optimization.md), i.e. 30 routes/s per AI.
const ROUTE_BUDGET_PER_TICK: int = 1
## Group moves larger than this are split into deterministic id-ordered
## chunks; one chunk is one route batch (4 units keeps order latency low while
## same-destination cache reuse bounds the synchronous work).
const MAX_GROUP_CHUNK: int = 4
## Bounded A* budget for AI-issued move intents. Pathological terrain pockets
## (large cell-connected but edge-blocked regions) could otherwise expand up
## to the planner's 60000 safety cap inside one decision tick; partial prefixes
## let the unit advance and re-request from the new position next tick.
const AI_MOVE_ROUTE_EXPANSION_LIMIT: int = 224
## Hard cap on queued unit orders (oldest are dropped; callers re-issue).
const MAX_PENDING_UNITS: int = 256
## Pending moves older than this (simulation seconds) are dropped as stale.
const MAX_PENDING_AGE_SECONDS: float = 3.0
## A long search is paid back with idle ticks: one per this many A* expansions.
const EXPANSIONS_PER_DEBT_TICK: int = 350
const MAX_DEBT_TICKS: int = 3
## AI controllers allowed to plan a route on the same simulation tick.
const ROUTE_LANES: int = 2

var _ai: SkirmishAiController = null
## A/B switch for probes (tools/bench_ai_decisions.gd AI_BENCH_LEGACY=1): when
## false, moves go straight to the world and decisions are not pipelined.
var enabled: bool = true
## unit entity_id -> PackedFloat32Array [dest_x, dest_z, target_x, target_z]
var _move_memo: Dictionary = {}
var _budget_remaining: int = ROUTE_BUDGET_PER_TICK
## Budgeting only applies inside a live pipelined AI tick (begin_tick ..
## end_tick); direct calls (tests, coarse steps) issue immediately.
var _budget_active: bool = false
## Insertion-ordered pending moves: Array of {"ids": Array[int], "dest": Vector3}.
var _pending: Array[Dictionary] = []
## entity_id -> serial of the pending entry that owns the unit's latest order.
var _pending_units: Dictionary = {}
## entity_id -> queued destination (same-destination re-requests keep their slot).
var _pending_dest: Dictionary = {}
var _serial: int = 0
var _tick: int = 0
var _debt_ticks: int = 0
## Deterministic work counters (tests/probes): routes requested this tick and
## the max seen since reset.
var routes_this_tick: int = 0
var route_batches_this_tick: int = 0
var max_routes_per_tick: int = 0
var deferred_total: int = 0
var stale_dropped_total: int = 0


func _init(ai: SkirmishAiController) -> void:
	_ai = ai


func reset() -> void:
	_move_memo.clear()
	_pending.clear()
	_pending_units.clear()
	_pending_dest.clear()
	_budget_remaining = _configured_route_budget()
	_budget_active = false
	_tick = 0
	_debt_ticks = 0
	routes_this_tick = 0
	route_batches_this_tick = 0
	max_routes_per_tick = 0
	deferred_total = 0
	stale_dropped_total = 0


## Called once at the start of every live AI tick: refills the route budget
## and drains queued moves (highest priority first, FIFO within priority)
## within it. Returns the number of unit routes planned this tick. When
## [param can_drain] is false (shared AI tick budget exhausted) queued moves
## stay pending for the next tick.
func begin_tick(can_drain: bool = true) -> int:
	_budget_active = true
	_tick += 1
	_budget_remaining = (
		_configured_route_budget()
		if can_drain and _may_plan_this_tick() else 0
	)
	routes_this_tick = 0
	route_batches_this_tick = 0
	if not _pending.is_empty():
		_expire_stale_pending()
	if _pending.is_empty() or _budget_remaining <= 0:
		return 0
	while not _pending.is_empty() and _budget_remaining > 0:
		var entry: Dictionary = _pop_next_pending()
		var ids: Array[int] = []
		for entity_id: int in entry["ids"] as Array[int]:
			if int(_pending_units.get(entity_id, -1)) == int(entry["serial"]):
				_pending_units.erase(entity_id)
				_pending_dest.erase(entity_id)
				ids.append(entity_id)
		if ids.is_empty():
			continue
		var live: Array[int] = []
		for entity_id: int in ids:
			var unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
			if unit != null and unit.is_alive():
				live.append(entity_id)
		if not live.is_empty():
			_issue_move(live, entry["dest"] as Vector3, String(entry.get("tag", "")))
	return routes_this_tick


## Pops the highest-priority queued move (stable FIFO within equal priority).
## Advances the tick stride/state for a controller that received no shared AI
## stage budget this tick (equivalent to begin_tick(false) + end_tick()).
func note_idle_tick() -> void:
	_budget_active = false
	_tick += 1
	_budget_remaining = 0
	routes_this_tick = 0
	route_batches_this_tick = 0


func _pop_next_pending() -> Dictionary:
	var best_index: int = 0
	var best_priority: int = int((_pending[0] as Dictionary).get("priority", 0))
	for index: int in range(1, _pending.size()):
		var candidate_priority: int = int((_pending[index] as Dictionary).get("priority", 0))
		if candidate_priority > best_priority:
			best_priority = candidate_priority
			best_index = index
	return _pending.pop_at(best_index)


## Deterministic order-class priority: defence/retreat first, then attacks,
## objective contests, colony/naval moves, then routine regroup/economy moves.
static func _priority_for_tag(tag: String) -> int:
	var clean: String = tag.strip_edges().to_lower()
	if clean.begins_with("retreat") or clean.begins_with("defend") or clean.begins_with("home"):
		return 30
	if clean.begins_with("attack") or clean.begins_with("assault") or clean.begins_with("approach"):
		return 20
	if clean.begins_with("board") or clean.begins_with("embark") or clean.begins_with("ferry") or clean.begins_with("escort"):
		return 15
	if clean.begins_with("site") or clean.begins_with("contest") or clean.begins_with("objective"):
		return 10
	if clean.begins_with("rally") or clean.begins_with("muster"):
		return 5
	if clean.begins_with("colony") or clean.begins_with("naval") or clean.begins_with("settle"):
		return 5
	return 0


## Spreads route planning over ticks: controllers take turns when many AIs play
## and an expensive search is followed by idle ticks. Counts only simulation
## work (ticks, expansions), never wall-clock, so matches stay deterministic.
func _may_plan_this_tick() -> bool:
	# Cross-AI route lanes are enforced by [SkirmishAiManager]'s shared stage
	# budget: begin_tick() only runs on a budgeted turn, and a drained route
	# charges route_plan_cost_units (3 by default) so it monopolizes that tick.
	# Do not add an independent per-controller tick-stride gate here: the
	# manager's rotation phase and controller ids do not align reliably, which
	# starved queued boarding/ferry routes on 8-player matches.
	if _debt_ticks > 0:
		_debt_ticks -= 1
		return false
	return true


func _runtime_config() -> AiRuntimeConfig:
	if _ai == null or _ai._world == null:
		return null
	if _ai._world.has_method("get_ai_runtime_config"):
		return _ai._world.get_ai_runtime_config()
	return null


func _configured_route_budget() -> int:
	var config: AiRuntimeConfig = _runtime_config()
	return maxi(config.route_budget_per_tick, 1) if config != null else ROUTE_BUDGET_PER_TICK


func _configured_route_lanes() -> int:
	var config: AiRuntimeConfig = _runtime_config()
	return maxi(config.max_ai_route_lanes, 1) if config != null else ROUTE_LANES


func _configured_group_chunk() -> int:
	var config: AiRuntimeConfig = _runtime_config()
	return maxi(config.max_group_chunk, 1) if config != null else MAX_GROUP_CHUNK


## Ends the budgeted window; later direct calls issue immediately.
func end_tick() -> void:
	_budget_active = false


## Drops land units ordered to a point on another island (ships sail freely).
## Such an order has no land route and would leave the unit stuck on the shore.
func _same_island_ids(ids: Array[int], destination: Vector3) -> Array[int]:
	var target_island: int = _ai._naval_crossing.island_of(destination)
	var result: Array[int] = []
	for entity_id: int in ids:
		var unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
		if unit == null or not unit.is_alive():
			continue
		if unit.is_naval() or _ai._naval_crossing.island_of(unit.position) == target_island:
			result.append(entity_id)
	return result


## True inside a live pipelined AI tick (false for coarse steps and tests).
func is_live_tick() -> bool:
	return _budget_active


func pending_unit_count() -> int:
	return _pending_units.size()


## Requests a move for [param ids] toward [param destination]. Units already
## executing the identical order are skipped; when this tick's route budget is
## spent the order is queued for the next AI tick. Returns true when the order
## was issued or queued.
func request_move(ids: Array[int], destination: Vector3, tag: String = "") -> bool:
	if _ai._world == null or ids.is_empty():
		return false
	if _ai._colony_planner.is_island_map() and destination.is_finite():
		ids = _same_island_ids(ids, destination)
		if ids.is_empty():
			return false
	if not enabled:
		return _issue_move(ids, destination, tag)
	if not _budget_active:
		_cancel_pending(ids)
		return _issue_move(ids, destination, tag)
	var issue: Array[int] = []
	var already_queued: bool = false
	for entity_id: int in ids:
		if _is_queued_same_move(entity_id, destination):
			already_queued = true
		elif not _is_executing_same_move(entity_id, destination):
			issue.append(entity_id)
	if issue.is_empty():
		return already_queued
	_cancel_pending(issue)
	var result: bool = true
	var index: int = 0
	var chunk_size: int = _configured_group_chunk()
	var queueing: bool = not _pending.is_empty()
	while index < issue.size():
		var chunk: Array[int] = issue.slice(index, index + chunk_size)
		index += chunk_size
		if not queueing and _budget_remaining >= 1:
			result = _issue_move(chunk, destination, tag) and result
		else:
			queueing = true
			_enqueue(chunk, destination, tag)
	return result


## Attack intents pass straight through (attack routes are planned lazily by
## the world tick) but supersede any queued move for the same units.
func request_attack(ids: Array[int], target_id: int) -> bool:
	if _ai._world == null or ids.is_empty():
		return false
	_cancel_pending(ids)
	for entity_id: int in ids:
		_move_memo.erase(entity_id)
	var prof: ProfilerScript = _ai._profiler as ProfilerScript
	var t: int = prof.mark() if prof != null else 0
	var ok: bool = _ai._world.request_attack(_ai._player_id, ids, target_id)
	if prof != null:
		prof.lap(&"world.request_attack", t)
	return ok


## Stop intents supersede queued moves for the same units.
func request_stop(ids: Array[int]) -> bool:
	if _ai._world == null or ids.is_empty():
		return false
	_cancel_pending(ids)
	for entity_id: int in ids:
		_move_memo.erase(entity_id)
	return bool(_ai._world.request_stop(_ai._player_id, ids))


## Drops memo/queue entries of units that no longer exist (bounded memory).
func prune() -> void:
	if _ai._world == null:
		return
	var stale: Array[int] = []
	for raw_id: Variant in _move_memo.keys():
		var unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(int(raw_id))
		if unit == null or not unit.is_alive():
			stale.append(int(raw_id))
	for entity_id: int in stale:
		_move_memo.erase(entity_id)



func _enqueue(ids: Array[int], destination: Vector3, tag: String) -> void:
	_serial += 1
	var queued: Array[int] = ids.duplicate()
	for entity_id: int in queued:
		_pending_units[entity_id] = _serial
		_pending_dest[entity_id] = destination
	_pending.append({
		"ids": queued, "dest": destination, "tag": tag, "serial": _serial,
		"priority": _priority_for_tag(tag), "created": _ai._elapsed,
	})
	deferred_total += queued.size()
	while _pending_units.size() > MAX_PENDING_UNITS and not _pending.is_empty():
		var dropped: Dictionary = _pending.pop_front()
		for entity_id: int in dropped["ids"] as Array[int]:
			if int(_pending_units.get(entity_id, -1)) == int(dropped["serial"]):
				_pending_units.erase(entity_id)
				_pending_dest.erase(entity_id)


func _cancel_pending(ids: Array[int]) -> void:
	if _pending_units.is_empty():
		return
	for entity_id: int in ids:
		_pending_units.erase(entity_id)
		_pending_dest.erase(entity_id)


func _is_queued_same_move(entity_id: int, destination: Vector3) -> bool:
	var raw: Variant = _pending_dest.get(entity_id)
	if raw == null:
		return false
	var queued: Vector3 = raw as Vector3
	var dx: float = queued.x - destination.x
	var dz: float = queued.z - destination.z
	return dx * dx + dz * dz <= SAME_DESTINATION_TOLERANCE * SAME_DESTINATION_TOLERANCE


static func _ttl_for_entry(entry: Dictionary) -> float:
	var priority: int = int(entry.get("priority", 0))
	if priority >= 20:
		return 6.0
	var tag: String = String(entry.get("tag", "")).strip_edges().to_lower()
	if priority >= 10 or tag.begins_with("rally") or tag.begins_with("muster"):
		return 4.5
	return MAX_PENDING_AGE_SECONDS


func _expire_stale_pending() -> void:
	if _pending.is_empty():
		return
	var kept: Array[Dictionary] = []
	for entry: Dictionary in _pending:
		var serial: int = int(entry.get("serial", 0))
		var age: float = _ai._elapsed - float(entry.get("created", _ai._elapsed))
		var live_ids: Array[int] = []
		for raw_id: Variant in entry.get("ids", []) as Array:
			var entity_id: int = int(raw_id)
			if int(_pending_units.get(entity_id, -1)) == serial:
				live_ids.append(entity_id)
		# Drop superseded/orphan entries immediately plus priority-based TTL.
		if live_ids.is_empty() or age > _ttl_for_entry(entry):
			for entity_id: int in live_ids:
				_pending_units.erase(entity_id)
				_pending_dest.erase(entity_id)
				stale_dropped_total += 1
			continue
		kept.append(entry)
	_pending = kept


func _issue_move(ids: Array[int], destination: Vector3, tag: String) -> bool:
	_budget_remaining -= 1
	route_batches_this_tick += 1
	routes_this_tick += ids.size()
	max_routes_per_tick = maxi(max_routes_per_tick, routes_this_tick)
	var prof: ProfilerScript = _ai._profiler as ProfilerScript
	var t: int = prof.mark() if prof != null else 0
	var ok: bool = true
	# Issue unit-by-unit with the same destination so the world's exact-goal
	# route cache reuses one A* result for the whole chunk.
	for entity_id: int in ids:
		if not _ai._world.request_move(
			_ai._player_id, [entity_id] as Array[int], destination,
			&"", false, AI_MOVE_ROUTE_EXPANSION_LIMIT
		):
			ok = false
	if prof != null:
		var ms: float = float(Time.get_ticks_usec() - t) / 1000.0
		prof.record(&"world.request_move", ms)
		if not tag.is_empty():
			prof.record(StringName("world.request_move.%s" % tag), ms)
	_debt_ticks = mini(_ai._world.get_last_route_expansions() / EXPANSIONS_PER_DEBT_TICK, MAX_DEBT_TICKS)
	if ok:
		_remember(ids, destination)
	return ok


func _is_executing_same_move(entity_id: int, destination: Vector3) -> bool:
	var raw: Variant = _move_memo.get(entity_id)
	if raw == null:
		return false
	var memo: PackedFloat32Array = raw as PackedFloat32Array
	var unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
	if unit == null or not unit.is_alive() or unit.get_task() != SkirmishUnitEntity.TASK_MOVE:
		return false
	var dx: float = memo[0] - destination.x
	var dz: float = memo[1] - destination.z
	if dx * dx + dz * dz > SAME_DESTINATION_TOLERANCE * SAME_DESTINATION_TOLERANCE:
		return false
	var target: Vector3 = unit.get_move_target()
	return (
		absf(target.x - memo[2]) <= RESOLVED_TARGET_EPSILON
		and absf(target.z - memo[3]) <= RESOLVED_TARGET_EPSILON
	)


func _remember(ids: Array[int], destination: Vector3) -> void:
	for entity_id: int in ids:
		var unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(entity_id)
		if unit == null or unit.get_task() != SkirmishUnitEntity.TASK_MOVE:
			_move_memo.erase(entity_id)
			continue
		var target: Vector3 = unit.get_move_target()
		_move_memo[entity_id] = PackedFloat32Array([destination.x, destination.z, target.x, target.z])
