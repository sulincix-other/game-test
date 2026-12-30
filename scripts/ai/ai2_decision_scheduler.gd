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
const CORE_STAGES: Array[StringName] = [&"plan_state", &"plan", &"naval", &"workers", &"upkeep", &"hero"]

var _ai: SkirmishAiController = null
## Remaining stages of the current decision, in execution order.
var _stages: Array[StringName] = []


func _init(ai: SkirmishAiController) -> void:
	_ai = ai


func reset_timers() -> void:
	_ai._invalidate_world_cache()
	_ai._placement_cache.clear()
	_ai._placement_planner._failed_until.clear()
	_ai._threat_evaluation_fresh = false
	_ai._elapsed = 0.0
	var stagger: float = _stagger_fraction()
	_ai._decision_timer = _ai.DECISION_INTERVAL_SECONDS * stagger
	_ai._attack_timer = _ai.ATTACK_INTERVAL_SECONDS + stagger
	_ai._attack_last_target_id = 0
	_ai._attack_last_target_health = -1.0
	_ai._attack_last_centroid = Vector3.INF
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
	_ai._site_target_site_id = &""
	_ai._site_target_position = Vector3.INF
	_ai._home_defending = false
	_ai._repair_timer = 0.0
	_ai._cancel_prod_timer = 0.0
	_ai._last_defend_point = Vector3.INF
	_ai._naval_crossing.reset()
	_ai._colony_planner.reset()
	_ai._action_memory.reset()
	_ai._order_gate().reset()
	_ai._scan_gate().reset()
	_ai._strategy_director.reset()
	_stages.clear()
	_ai._construction_planner._queued_build = {}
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
		_ai._home_position = camp.global_position


## Advances AI timers/decisions by [param delta] seconds. Called by the world
## tick and directly by tests for deterministic stepping.
func advance(delta: float) -> void:
	var prof: ProfilerScript = _ai._profiler as ProfilerScript
	if prof == null:
		_advance_impl(delta, null)
		_ai._order_gate().end_tick()
		return
	var start: int = prof.mark()
	_advance_impl(delta, prof)
	_ai._order_gate().end_tick()
	prof.record_tick(float(prof.mark() - start) / 1000.0)


func _advance_impl(delta: float, prof: ProfilerScript) -> void:
	if not _ai._enabled or _ai._world == null or delta <= 0.0 or not is_finite(delta):
		return
	if not _ai._world.is_match_started() or _ai._world.is_match_over():
		return
	_ai._elapsed += delta
	if _ai._elapsed <= _ai.INITIAL_DELAY_SECONDS:
		return
	# The world may have spawned/removed entities since the last AI tick; the
	# per-tick snapshot cache must never leak across ticks.
	_ai._invalidate_world_cache()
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
	# Live 30 Hz ticks run one decision stage per tick; coarse steps (tests) run
	# a whole decision in the same call, in the same order.
	if delta < PIPELINE_MAX_DELTA and _ai._order_gate().enabled:
		_ai._order_gate().begin_tick()
		if _advance_pipelined(prof):
			return
	else:
		var iterations: int = 0
		while _ai._decision_timer <= 0.0 and iterations < _ai.MAX_CATCHUP_DECISIONS:
			iterations += 1
			_ai._decision_timer += _ai.DECISION_INTERVAL_SECONDS
			if _flush_stages(prof):
				return
			_stages.append(STAGE_THREAT)
			_stages.append_array(CORE_STAGES)
			if _flush_stages(prof):
				return
		if _ai._decision_timer <= 0.0:
			# The catch-up cap was reached (long hitch): drop the remaining backlog
			# and resume the regular cadence on the next interval instead of
			# replaying stale decisions across subsequent ticks.
			_ai._decision_timer = _ai.DECISION_INTERVAL_SECONDS
	# World death cleanup stops attackers immediately when their building/unit
	# target dies. Re-run the attack step on the same tick so the squad acquires
	# and orders the next target instead of idling until the 4 s attack timer.
	var t2: int = prof.mark() if prof != null else 0
	if _ai._should_retarget_after_target_lost():
		_ai._run_attack_step()
		if prof != null:
			t2 = prof.lap(&"retarget_attack", t2)
		if _ai._world.is_match_over():
			return
	_ai._conversion_timer -= active_delta
	if _ai._conversion_timer <= 0.0:
		_ai._conversion_timer = _ai.CONVERSION_INTERVAL_SECONDS
		_ai._run_conversion_step()
		if prof != null:
			prof.lap(&"conversion", t2)


## True while a decision is being worked off stage by stage.
func has_pending_stages() -> bool:
	return not _stages.is_empty()


func pending_stages() -> Array[StringName]:
	return _stages.duplicate()


## One live tick: runs the next stage, or starts a due decision with its first
## threat-scan slice. Returns true when the match ended.
func _advance_pipelined(prof: ProfilerScript) -> bool:
	if _stages.is_empty():
		if _ai._decision_timer > 0.0:
			return false
		var interval: float = _ai._variety.jitter(_ai.DECISION_INTERVAL_SECONDS, 0.85, 1.2)
		_ai._decision_timer = maxf(_ai._decision_timer + interval, interval * 0.5)
		_stages.append(STAGE_THREAT)
		_stages.append_array(CORE_STAGES)
	return _run_next_stage(prof, true)


## Runs one stage. [param sliced] lets the threat scan span several ticks.
## Returns true when the match ended.
func _run_next_stage(prof: ProfilerScript, sliced: bool) -> bool:
	var stage: StringName = _stages.pop_front()
	var director: StrategyDirectorScript = _ai._strategy_director
	var t: int = prof.mark() if prof != null else 0
	match stage:
		STAGE_THREAT:
			if not sliced:
				_ai._evaluate_home_threat()
			elif not director.step_threat_scan():
				_stages.push_front(STAGE_THREAT)
		&"plan_state":
			director.stage_plan_state()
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
		STAGE_ATTACK:
			_ai._order_gate().prune()
			_ai._run_attack_step()
	if _ai._construction_planner.has_queued_building():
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
		_ai._attack_timer = _ai._variety.jitter(_ai.ATTACK_INTERVAL_SECONDS, 0.7, 1.35)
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
