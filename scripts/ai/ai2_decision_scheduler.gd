extends RefCounted
## Timers, phase stagger/catch-up and per-tick decision orchestration extracted
## from [SkirmishAiController]. One decision is a queue of small stages; live
## ticks run one stage each so no frame pays for a whole decision. Intervals
## carry seeded jitter, so rivals cannot be timed yet replays stay identical.

const ProfilerScript = preload("res://scripts/ai/ai_decision_profiler.gd")
const StrategyDirectorScript = preload("res://scripts/ai/ai2_strategy_director.gd")

## Steps shorter than this (live fixed ticks) pipeline decision phases over
## consecutive ticks; coarser steps run them in the same call.
const PIPELINE_MAX_DELTA: float = 0.1

const STAGE_THREAT: StringName = &"threat"
const STAGE_ATTACK: StringName = &"attack"
const STAGE_PLACE: StringName = &"place"
## Light continuation stage for a sliced large-battle planner snapshot.
const STAGE_PLAN_STATE_CONT: StringName = &"plan_state_cont"
const CORE_STAGES: Array[StringName] = [&"plan_state", &"plan", &"naval", &"workers", &"upkeep", &"hero"]
## Deterministic weighted stage cost: heavy stages cost 3 units, medium 2 and
## light 1. The manager hands out one shared cost budget per tick (4 default)
## so heavy stages can never bunch up in the same frame.
const STAGE_COST_HEAVY: int = 3
const STAGE_COST_MEDIUM: int = 2
const STAGE_COST_LIGHT: int = 1


static func stage_cost(stage: StringName) -> int:
	match stage:
		&"plan_state", &"workers", STAGE_PLACE, &"build", &"train":
			return STAGE_COST_HEAVY
		&"plan", &"research", STAGE_ATTACK:
			return STAGE_COST_MEDIUM
		_:
			return STAGE_COST_LIGHT

var _ai: SkirmishAiController = null
## Remaining stages of the current decision, in execution order.
var _stages: Array[StringName] = []
## Remaining stages this advance() call may execute (-1 = unlimited). The
## central [SkirmishAiManager] hands out a shared per-tick budget across AIs.
var _stage_budget: int = -1
## Independent global route-batch allowance for this controller tick
## (-1 = legacy/unlimited, 0 = no new route batch, >0 = batches allowed).
var _route_budget_allowance: int = -1
## Stages/budgeted actions actually executed during the current advance() call.
var _stages_used: int = 0
## Route batches planned during the current advance() call.
var _last_routes_planned: int = 0


func _init(ai: SkirmishAiController) -> void:
	_ai = ai


func reset_timers() -> void:
	_ai._invalidate_world_cache()
	_ai._placement_cache.clear()
	_ai._placement_planner._failed_until.clear()
	_ai._placement_planner._scan_cursor.clear()
	_ai._threat_evaluation_fresh = false
	_ai._elapsed = 0.0
	var stagger: float = _stagger_fraction()
	_ai._decision_timer = _decision_interval_seconds() * stagger
	_ai._attack_timer = _attack_interval_seconds() + stagger
	_ai._attack_last_target_id = 0
	_ai._attack_last_target_health = -1.0
	_ai._attack_last_centroid = Vector3.INF
	_ai._idle_fighter_since.clear()
	_ai._ffa_reserved_target_id = 0
	_ai._ffa_reserved_target_until = -1.0
	_ai._drill_timer = _ai.DRILL_INTERVAL_SECONDS
	_ai._drill_rotation = 0
	_ai._train_rotation = 0
	_ai._building_train_rotations.clear()
	_ai._reset_planning_variety_state()
	_ai._specialize_alternation = 0
	_ai._ship_rotation = 0
	_ai._dock_rush_active = false
	_ai._conversion_timer = _ai.CONVERSION_INTERVAL_SECONDS + stagger
	_ai._home_position = Vector3.INF
	_ai._threat_assessor = null
	_ai._tc_too_tough = false
	_ai._assault_engaged = false
	_ai._last_plan = {}
	_ai._last_threat_evaluation = {}
	_ai._army_peak_value = 0.0
	_ai._retreating = false
	_ai._retreat_cooldown = 0.0
	_ai._last_morale_summary = {}
	_ai._observed_enemy_entries = []
	_ai._threat_vector_memory.clear()
	_ai._threat_vector_ratios.clear()
	_ai._wave_target_power = 0.0
	_ai._wave_muster_since = -1.0
	_ai._local_retreat_position = Vector3.INF
	_ai._site_target_site_id = &""
	_ai._site_target_position = Vector3.INF
	_ai._site_crisis_mode = false
	_ai._site_crisis_site_id = &""
	_ai._site_crisis_position = Vector3.INF
	_ai._site_crisis_active_until = -1.0
	_ai._site_crisis_cooldown_until = -1.0
	_ai._home_defending = false
	_ai._repair_timer = 0.0
	_ai._cancel_prod_timer = 0.0
	_ai._last_defend_point = Vector3.INF
	_ai._naval_crossing.reset()
	_ai._colony_planner.reset()
	_ai._forward_base_planner.reset()
	_ai._wall_planner.reset()
	_ai._bridge_planner.reset()
	_ai._army_rally.reset()
	_ai._action_memory.reset()
	_ai._order_gate().reset()
	_ai._scan_gate().reset()
	_ai._strategy_director.reset()
	_stages.clear()
	_ai._construction_planner.reset()
	_ai._wave_staging = Vector3.INF
	_ai._wave_spent = false
	_ai._placement_rotation.clear()
	_ai._worker_stuck_state.clear()
	_ai._worker_blocked_nodes.clear()
	_ai._miner_gold_mode = false
	_ai._attack_failed_waves = 0
	_ai._attack_wave_cooldown = 0.0
	_ai._attack_target_since = 0.0
	_ai._assault_wave_fighters = 0
	_ai._saving_research_age_order = -1
	var camp: BuildingEntity = _ai._get_own_town_center()
	if camp != null:
		_ai._home_position = camp.position


## Advances AI timers/decisions by [param delta] seconds. Called directly by
## tests and for coarse (non-live) steps; runs at most one live stage per call.
func advance(delta: float) -> void:
	var prof: ProfilerScript = _ai._profiler as ProfilerScript
	if prof == null:
		_advance_impl(delta, null, -1)
		_ai._order_gate().end_tick()
		return
	var start: int = prof.mark()
	_advance_impl(delta, prof, -1)
	_ai._order_gate().end_tick()
	prof.record_tick(float(prof.mark() - start) / 1000.0)


## Budgeted live-tick advance used by [SkirmishAiManager]: timers always
## advance, but at most [param stage_budget] decision stages/actions run.
## Returns the number of budget units consumed (0 when only timers advanced).
func advance_budgeted(delta: float, stage_budget: int, route_budget: int = -1) -> int:
	var budget: int = maxi(stage_budget, 0)
	var prof: ProfilerScript = _ai._profiler as ProfilerScript
	if prof == null:
		var used: int = _advance_impl(delta, null, budget, route_budget)
		_ai._order_gate().end_tick()
		return used
	var start: int = prof.mark()
	var used_prof: int = _advance_impl(delta, prof, budget, route_budget)
	_ai._order_gate().end_tick()
	prof.record_tick(float(prof.mark() - start) / 1000.0)
	return used_prof


func get_last_route_batches() -> int:
	return _last_routes_planned


func _advance_impl(
	delta: float, prof: ProfilerScript, stage_budget: int = -1, route_budget: int = -1
) -> int:
	_stage_budget = stage_budget
	_route_budget_allowance = route_budget
	_stages_used = 0
	_last_routes_planned = 0
	if not _ai._enabled or _ai._world == null or delta <= 0.0 or not is_finite(delta):
		return 0
	if not _ai._world.is_match_started() or _ai._world.is_match_over():
		return 0
	_ai._elapsed += delta
	if _ai._elapsed <= _ai.INITIAL_DELAY_SECONDS:
		return 0
	var active_delta: float = delta
	if _ai._elapsed - delta < _ai.INITIAL_DELAY_SECONDS:
		active_delta = _ai._elapsed - _ai.INITIAL_DELAY_SECONDS
	_ai._decision_timer -= active_delta
	_ai._attack_timer -= active_delta
	_ai._drill_timer -= active_delta
	_ai._retreat_cooldown = maxf(_ai._retreat_cooldown - active_delta, 0.0)
	_ai._attack_wave_cooldown = maxf(_ai._attack_wave_cooldown - active_delta, 0.0)
	_ai._repair_timer = maxf(_ai._repair_timer - active_delta, 0.0)
	_ai._cancel_prod_timer = maxf(_ai._cancel_prod_timer - active_delta, 0.0)
	# Shared tick budget already spent and no route lane left: keep timers
	# deterministic without invalidating caches or touching the route gate.
	if not _has_stage_budget() and _route_budget_allowance == 0:
		_ai._order_gate().note_idle_tick()
		_ai._conversion_timer -= active_delta
		return _stages_used
	# The world may have spawned/removed entities since the last AI tick; the
	# per-tick snapshot cache must never leak across ticks.
	_ai._invalidate_world_cache()
	# Live 30 Hz ticks run one decision stage per tick; coarse steps (tests) run
	# a whole decision in the same call, in the same order.
	var live_gate: Variant = null
	if delta < PIPELINE_MAX_DELTA and _ai._order_gate().enabled:
		live_gate = _ai._order_gate()
		var can_drain_routes: bool = _route_budget_allowance != 0
		live_gate.begin_tick(can_drain_routes)
		if _has_stage_budget() and _advance_pipelined(prof):
			_last_routes_planned = live_gate.route_batches_this_tick
			return _stages_used
	else:
		var iterations: int = 0
		while _ai._decision_timer <= 0.0 and iterations < _ai.MAX_CATCHUP_DECISIONS:
			iterations += 1
			_ai._decision_timer += _decision_interval_seconds()
			if _flush_stages(prof):
				return _stages_used
			_stages.append(STAGE_THREAT)
			_stages.append_array(CORE_STAGES)
			if _flush_stages(prof):
				return _stages_used
		if _ai._decision_timer <= 0.0:
			# The catch-up cap was reached (long hitch): drop the remaining backlog
			# and resume the regular cadence on the next interval instead of
			# replaying stale decisions across subsequent ticks.
			_ai._decision_timer = _decision_interval_seconds()
	# World death cleanup stops attackers immediately when their building/unit
	# target dies. Re-run the attack step on the same tick so the squad acquires
	# and orders the next target instead of idling until the 4 s attack timer.
	var t2: int = prof.mark() if prof != null else 0
	if (
		_stage_budget < 0 or _can_afford_stage(STAGE_ATTACK)
	) and _ai._should_retarget_after_target_lost():
		# Retarget re-runs the full attack stage, so charge its medium stage
		# cost instead of a light 1-unit action; otherwise a heavy stage (3)
		# plus retarget (1) could stack two full attack/plan steps in one tick.
		_consume_stage_budget_units(stage_cost(STAGE_ATTACK))
		_ai._run_attack_step()
		if prof != null:
			t2 = prof.lap(&"retarget_attack", t2)
		if live_gate != null:
			_last_routes_planned = live_gate.route_batches_this_tick
		if _ai._world.is_match_over():
			return _stages_used
	_ai._conversion_timer -= active_delta
	if _ai._conversion_timer <= 0.0 and _has_stage_budget():
		_consume_stage_budget()
		_ai._conversion_timer = _ai.CONVERSION_INTERVAL_SECONDS
		_ai._run_conversion_step()
		if prof != null:
			prof.lap(&"conversion", t2)
	if live_gate != null:
		_last_routes_planned = live_gate.route_batches_this_tick
	return _stages_used


func _has_stage_budget() -> bool:
	return _stage_budget != 0


func _consume_stage_budget() -> void:
	_consume_stage_budget_units(1)


func _consume_stage_budget_units(units: int) -> void:
	var cost: int = maxi(units, 1)
	if _stage_budget > 0:
		_stage_budget = maxi(_stage_budget - cost, 0)
	_stages_used += cost


func _route_plan_cost_units() -> int:
	var config: AiRuntimeConfig = _runtime_config()
	return config.route_plan_cost_units if config != null else 3


func _runtime_config() -> AiRuntimeConfig:
	if _ai == null or _ai._world == null:
		return null
	if _ai._world.has_method("get_ai_runtime_config"):
		return _ai._world.get_ai_runtime_config()
	return null


func _decision_interval_seconds() -> float:
	var config: AiRuntimeConfig = _runtime_config()
	return config.decision_interval_seconds if config != null else _ai.DECISION_INTERVAL_SECONDS


func _attack_interval_seconds() -> float:
	var config: AiRuntimeConfig = _runtime_config()
	return config.attack_interval_seconds if config != null else _ai.ATTACK_INTERVAL_SECONDS


## True while a decision is being worked off stage by stage.
func has_pending_stages() -> bool:
	return not _stages.is_empty()


func pending_stages() -> Array[StringName]:
	return _stages.duplicate()


## One live tick: runs the next stage, or starts a due decision with its first
## threat-scan slice. Returns true when the match ended.
func _advance_pipelined(prof: ProfilerScript) -> bool:
	if not _has_stage_budget():
		return false
	if _stages.is_empty():
		if _ai._decision_timer > 0.0:
			return false
		var interval: float = _ai._variety.jitter(_decision_interval_seconds(), 0.85, 1.2)
		_ai._decision_timer = maxf(_ai._decision_timer + interval, interval * 0.5)
		_stages.append(STAGE_THREAT)
		_stages.append_array(CORE_STAGES)
	if not _stages.is_empty() and not _can_afford_stage(_stages[0]):
		return false
	return _run_next_stage(prof, true)


## True when the current remaining weighted budget can pay for [param stage].
func _can_afford_stage(stage: StringName) -> bool:
	if _stage_budget < 0:
		return true
	return _stage_budget >= stage_cost(stage)


## Runs one stage. [param sliced] lets the threat scan span several ticks.
## Returns true when the match ended.
func _run_next_stage(prof: ProfilerScript, sliced: bool) -> bool:
	if not _has_stage_budget():
		return false
	if not _stages.is_empty() and not _can_afford_stage(_stages[0]):
		return false
	var stage: StringName = _stages.pop_front()
	_consume_stage_budget_units(stage_cost(stage))
	var director: StrategyDirectorScript = _ai._strategy_director
	var t: int = prof.mark() if prof != null else 0
	match stage:
		STAGE_THREAT:
			if not sliced:
				_ai._evaluate_home_threat()
			elif not director.step_threat_scan():
				_stages.push_front(STAGE_THREAT)
		&"plan_state":
			if not director.stage_plan_state():
				_stages.push_front(STAGE_PLAN_STATE_CONT)
		STAGE_PLAN_STATE_CONT:
			if not director.stage_plan_state():
				_stages.push_front(STAGE_PLAN_STATE_CONT)
		&"plan":
			director.stage_plan()
		&"naval":
			director.stage_naval()
		&"workers":
			director.stage_workers()
		&"upkeep":
			if director.stage_upkeep():
				_stages.append(&"build")
		&"hero":
			_run_hero_and_timers()
		&"build":
			if director.stage_build():
				_stages.push_front(&"train")
				_stages.push_front(&"research")
		&"research":
			director.stage_research()
		&"train":
			director.stage_train()
		STAGE_PLACE:
			_ai._construction_planner.place_queued_building()
			_ai._wall_planner.flush_queued_line()
			_ai._bridge_planner.flush_queued_build()
			_ai._forward_base_planner.flush_queued_camp()
		STAGE_ATTACK:
			_ai._order_gate().prune()
			_ai._run_attack_step()
	if (
		_ai._construction_planner.has_queued_building()
		or _ai._wall_planner.has_queued_line()
		or _ai._bridge_planner.has_queued_build()
		or _ai._forward_base_planner.has_queued_camp()
	):
		_stages.push_front(STAGE_PLACE)
	if prof != null:
		prof.lap(StringName("stage.%s" % stage), t)
	return _ai._world.is_match_over()


## Hero posture, worker drill and the attack cadence.
func _run_hero_and_timers() -> void:
	_ai._update_hero_behavior()
	if _ai._world.is_match_over():
		return
	if _ai._drill_timer <= 0.0:
		_ai._drill_timer = _ai.DRILL_RETRY_SECONDS
		var saving_for_age: bool = _ai._is_saving_for_age()
		# Never convert a Worker away from an economy that is banking an age
		# advance or a core structure: the lost gatherer would delay the bank.
		var holding: bool = saving_for_age or (
			_ai._is_post_outpost() and _ai._should_hold_for_building()
		)
		var opening: bool = (
			not _ai._is_post_outpost() and _ai._elapsed < _ai.DRILL_OPENING_DELAY_SECONDS
		)
		if not holding and not opening and _ai._try_drill_worker():
			_ai._drill_timer = _ai._variety.jitter(_ai.DRILL_INTERVAL_SECONDS, 0.75, 1.4)
	if _ai._attack_timer <= 0.0:
		_ai._attack_timer = _ai._variety.jitter(_attack_interval_seconds(), 0.7, 1.35)
		_stages.append(STAGE_ATTACK)


## Runs every remaining stage now. Returns true when the match ended.
func _flush_stages(prof: ProfilerScript) -> bool:
	while not _stages.is_empty():
		if _run_next_stage(prof, false):
			return true
	return false


## Deterministic phase fraction in [0, 1) derived from the player id so
## multiple AI controllers spread their decision/attack/conversion work across
## ticks. The default AI player id (2) has phase 0 to preserve legacy timing.
func _stagger_fraction() -> float:
	var slot: int = posmod(_ai._player_id - _ai.STAGGER_BASE_PLAYER_ID, _ai.STAGGER_SLOTS)
	return float(slot) / float(_ai.STAGGER_SLOTS)
