extends RefCounted
## Timers, deterministic phase stagger/catch-up and per-tick decision
## orchestration extracted from [SkirmishAiController]. Preserves the exact
## opening delay, decision/attack/drill/conversion cadence and early returns.

var _ai: SkirmishAiController = null


func _init(ai: SkirmishAiController) -> void:
	_ai = ai


func reset_timers() -> void:
	_ai._invalidate_world_cache()
	_ai._placement_cache.clear()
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
	_ai._reset_crossing_state()
	_ai._action_memory.reset()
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
	_ai._threat_evaluation_fresh = false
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
	var iterations: int = 0
	while _ai._decision_timer <= 0.0 and iterations < _ai.MAX_CATCHUP_DECISIONS:
		iterations += 1
		_ai._decision_timer += _ai.DECISION_INTERVAL_SECONDS
		_ai._run_economy_step()
		if _ai._world.is_match_over():
			return
		_ai._update_hero_behavior()
		if _ai._world.is_match_over():
			return
		var saving_for_age: bool = _ai._is_saving_for_age()
		var holding_building: bool = (
			not saving_for_age and _ai._is_post_outpost() and _ai._should_hold_for_building()
		)
		var holding_drill: bool = saving_for_age or holding_building
		if _ai._drill_timer <= 0.0:
			if holding_drill:
				# Never convert a Worker away from an economy that is banking an
				# age advance or a core structure: the lost gatherer and drill
				# cost would delay the age bank.
				_ai._drill_timer = _ai.DRILL_RETRY_SECONDS
			elif (
				not _ai._is_post_outpost()
				and _ai._elapsed < _ai.DRILL_OPENING_DELAY_SECONDS
			):
				_ai._drill_timer = _ai.DRILL_RETRY_SECONDS
			elif _ai._try_drill_worker():
				_ai._drill_timer = _ai.DRILL_INTERVAL_SECONDS
			else:
				_ai._drill_timer = _ai.DRILL_RETRY_SECONDS
		if _ai._attack_timer <= 0.0:
			_ai._attack_timer = maxf(
				_ai._attack_timer + _ai.ATTACK_INTERVAL_SECONDS,
				_ai.ATTACK_INTERVAL_SECONDS
			)
			_ai._run_attack_step()
			if _ai._world.is_match_over():
				return
	if _ai._decision_timer <= 0.0:
		# The catch-up cap was reached (long hitch): drop the remaining backlog
		# and resume the regular cadence on the next interval instead of
		# replaying stale decisions across subsequent ticks.
		_ai._decision_timer = _ai.DECISION_INTERVAL_SECONDS
	# World death cleanup stops attackers immediately when their building/unit
	# target dies. Re-run the attack step on the same tick so the squad acquires
	# and orders the next target instead of idling until the 4 s attack timer.
	if _ai._should_retarget_after_target_lost():
		_ai._run_attack_step()
		if _ai._world.is_match_over():
			return
	_ai._conversion_timer -= active_delta
	if _ai._conversion_timer <= 0.0:
		_ai._conversion_timer = _ai.CONVERSION_INTERVAL_SECONDS
		_ai._run_conversion_step()


## Deterministic phase fraction in [0, 1) derived from the player id so
## multiple AI controllers spread their decision/attack/conversion work across
## ticks. The default AI player id (2) has phase 0 to preserve legacy timing.
func _stagger_fraction() -> float:
	var slot: int = posmod(_ai._player_id - _ai.STAGGER_BASE_PLAYER_ID, _ai.STAGGER_SLOTS)
	return float(slot) / float(_ai.STAGGER_SLOTS)
