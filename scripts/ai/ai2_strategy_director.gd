extends RefCounted
## Strategic snapshot, threat evaluation, economy-step orchestration and
## age/research gating extracted from [SkirmishAiController]. Operates only on
## controller state/world queries and intent-only world requests; all decisions
## remain deterministic and server-authoritative.

const ProfilerScript = preload("res://scripts/ai/ai_decision_profiler.gd")
const ThreatScanScript = preload("res://scripts/ai/ai_threat_scan.gd")

var _ai: SkirmishAiController = null
var _threat_scan: ThreatScanScript = null
## Planner snapshot built on the previous live tick, empty when none is due.
var _pending_planner_state: Dictionary = {}
## Simulation time when the current sustained hopeless window started (-1 = none).
var _concession_hopeless_since: float = -1.0


func _init(ai: SkirmishAiController) -> void:
	_ai = ai


func _ensure_threat_assessor() -> ThreatAssessor:
	if _ai._threat_assessor == null:
		_ai._threat_assessor = ThreatAssessor.new()
		var runtime_config: AiRuntimeConfig = _ai.get_runtime_config()
		_ai._threat_assessor.configure(_ai._player_id, {
			"smoothing": 1.0,
			"publish_enabled": false,
			"threat_radius": _ai.HERO_DEFENSE_LEASH_RADIUS + _ai.HERO_DEFENSE_THREAT_RADIUS,
			"hotspot_radius": _ai.HERO_DEFENSE_THREAT_RADIUS,
			"units_per_slice": runtime_config.max_ai_units_per_frame if runtime_config != null else 0,
		})
	return _ai._threat_assessor


## Recomputes capture-site crisis mode from live territory scores/sites.
func _update_site_crisis_state() -> void:
	if _ai == null or _ai._world == null:
		_ai._site_crisis_mode = false
		_ai._site_crisis_site_id = &""
		_ai._site_crisis_position = Vector3.INF
		return
	var info: Dictionary = AiSiteCrisisRules.evaluate_world(
		_ai._world, _ai._player_id, _ai._get_own_town_center_position()
	)
	var window_state: Dictionary = {
		"active_until": _ai._site_crisis_active_until,
		"cooldown_until": _ai._site_crisis_cooldown_until,
	}
	var active: bool = AiSiteCrisisRules.advance_crisis_window(
		bool(info.get("crisis", false)), _ai._elapsed, window_state
	)
	_ai._site_crisis_active_until = float(window_state["active_until"])
	_ai._site_crisis_cooldown_until = float(window_state["cooldown_until"])
	_ai._site_crisis_mode = active
	if active:
		_ai._site_crisis_site_id = StringName(String(info.get("site_id", &"")))
		_ai._site_crisis_position = info.get("position", Vector3.INF) as Vector3
	else:
		_ai._site_crisis_site_id = &""
		_ai._site_crisis_position = Vector3.INF


## Evaluates home threat via the shared ThreatAssessor and caches hotspots.
## The full world scan is request-driven from the decision pipeline and hero
## code, so it is guarded by a minimum-interval scan cooldown: repeated calls
## inside [constant SkirmishAiController.THREAT_SCAN_COOLDOWN_SECONDS] reuse
## the cached evaluation instead of rescanning every decision.
## Profile/config-driven threat scan cadence (Easy/Normal 5 s, Hard/Brutal 1.5 s).
func _threat_scan_interval() -> float:
	if _ai == null or _ai._world == null:
		return AiDifficultyRules.DEFAULT_THREAT_SCAN_INTERVAL
	var config: AiRuntimeConfig = null
	if _ai._world.has_method("get_ai_runtime_config"):
		config = _ai._world.get_ai_runtime_config() as AiRuntimeConfig
	return AiDifficultyRules.threat_scan_interval(_ai._profile, config)


func _evaluate_home_threat() -> Dictionary:
	if _ai._world == null:
		return {}
	if _ai._order_gate().is_live_tick() and not _ai._last_threat_evaluation.is_empty():
		# Live ticks refresh the evaluation in slices (step_threat_scan); hero and
		# combat queries between slices never trigger a full scan of their own.
		return _ai._last_threat_evaluation
	var key: String = "threat_scan"
	var scan_interval: float = _threat_scan_interval()
	if not _ai._scan_gate().try_begin(key, _ai._elapsed, scan_interval):
		if not _ai._last_threat_evaluation.is_empty():
			_ai._threat_evaluation_fresh = true
			return _ai._last_threat_evaluation
		# No cached result yet (never happens after reset): force one scan so
		# callers always receive a valid evaluation.
		_ai._scan_gate().record_run(key, _ai._elapsed, scan_interval)
	var assessor: ThreatAssessor = _ensure_threat_assessor()
	_threat_scan = null
	_ai._last_threat_evaluation = assessor.evaluate_world(_ai._world, _ai._hostile_player_ids())
	_ai._threat_evaluation_fresh = true
	return _ai._last_threat_evaluation


## Advances the home threat scan by one bounded slice (live ticks). Returns true
## when a fresh or still-valid evaluation is available for the decision.
func step_threat_scan() -> bool:
	if _threat_scan == null:
		if not _ai._scan_gate().try_begin(
			"threat_scan", _ai._elapsed, _threat_scan_interval()
		):
			_ai._threat_evaluation_fresh = true
			return true
		_threat_scan = _ensure_threat_assessor().begin_world_scan(
			_ai._world, _ai._hostile_player_ids()
		)
	if not _threat_scan.step():
		return false
	_ai._last_threat_evaluation = _threat_scan.result
	_ai._threat_evaluation_fresh = true
	_threat_scan = null
	return true


## Builds the deterministic StrategicPlanner state snapshot from public world
## queries. Enemy entries fed to counter-production are restricted to observed
## (fog-visible) hostile units; own army includes resolved morale/health.
func _build_planner_state(include_available_units: bool = true) -> Dictionary:
	# get_player_resources returns a fresh snapshot dictionary we may extend.
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	if _ai._world.has_method("get_player_extended_resources"):
		var extended: Dictionary = _ai._world.get_player_extended_resources(_ai._player_id)
		for raw_kind: Variant in extended.keys():
			resources[raw_kind] = extended[raw_kind]
	var morale_enabled: bool = _ai._world.is_combat_morale_enabled()
	var resolver: SkirmishCombatResolver = _ai._world.get_combat_resolver()
	var own_army: Array = []
	var own_value: float = 0.0
	var own_worker_count: int = 0
	var summary_health_sum: float = 0.0
	var summary_morale_sum: float = 0.0
	var summary_routed: int = 0
	var cell_size: float = _ai.RETREAT_CONTACT_RADIUS
	var battle_grid: Dictionary = {}
	var centered_count: int = 0
	var own_centroid := Vector3.ZERO
	var own_min_x: float = INF
	var own_max_x: float = -INF
	var own_min_z: float = INF
	var own_max_z: float = -INF
	var contact_sq: float = cell_size * cell_size
	for unit: SkirmishUnitEntity in _ai._own_units():
		if unit == null:
			continue
		var unit_state: UnitState = unit._state
		if unit_state == null or not unit_state._is_alive:
			continue
		if unit._is_worker_cached:
			if not unit._is_naval_cached:
				own_worker_count += 1
			continue
		if unit._is_naval_cached:
			continue
		var definition: UnitDefinition = unit.definition
		var unit_id: StringName = definition.unit_id if definition != null else &""
		var morale_value: float = 100.0
		var morale_state: StringName = MoraleRules.STATE_STEADY
		if morale_enabled and resolver != null:
			morale_value = resolver.get_morale(unit.entity_id)
			morale_state = resolver.get_morale_state(unit.entity_id)
		var unit_value: float = _definition_value(definition)
		var health_ratio: float = unit_state._current_health / maxf(unit_state.max_health, 1.0)
		var entry: Dictionary = {
			"unit_id": unit_id,
			"role": definition.role if definition != null else &"",
			"value": unit_value,
			"health_ratio": health_ratio,
			"morale": morale_value, "state": morale_state,
			"position": unit.position,
			"is_siege": definition != null and definition.role == &"siege",
		}
		own_army.append(entry)
		own_value += unit_value
		var unit_position: Vector3 = entry["position"] as Vector3
		own_centroid += unit_position
		centered_count += 1
		if unit_position.x < own_min_x:
			own_min_x = unit_position.x
		if unit_position.x > own_max_x:
			own_max_x = unit_position.x
		if unit_position.z < own_min_z:
			own_min_z = unit_position.z
		if unit_position.z > own_max_z:
			own_max_z = unit_position.z
		var grid_x: int = int(floor(unit_position.x / cell_size))
		var grid_z: int = int(floor(unit_position.z / cell_size))
		var grid_key: int = (grid_x & 0xffff) | ((grid_z & 0xffff) << 16)
		var grid_bucket: Variant = battle_grid.get(grid_key)
		if grid_bucket == null:
			grid_bucket = [] as Array[Vector3]
			battle_grid[grid_key] = grid_bucket
		(grid_bucket as Array[Vector3]).append(unit_position)
		summary_health_sum += clampf(health_ratio, 0.0, 1.0)
		if morale_enabled:
			var clamped_morale: float = clampf(morale_value, 0.0, 100.0)
			summary_morale_sum += clamped_morale
			if morale_state == MoraleRules.STATE_ROUTED \
					or clamped_morale <= MoraleRules.ROUT_THRESHOLD:
				summary_routed += 1
		else:
			summary_morale_sum += 100.0
	_ai._army_peak_value = maxf(_ai._army_peak_value, own_value)
	var summary_count: int = own_army.size()
	if summary_count <= 0:
		_ai._last_morale_summary = {
			"unit_count": 0, "average_morale": 100.0, "health_ratio": 1.0,
			"routed_count": 0, "routed_ratio": 0.0, "morale_enabled": morale_enabled,
		}
	else:
		_ai._last_morale_summary = {
			"unit_count": summary_count,
			"average_morale": summary_morale_sum / float(summary_count),
			"health_ratio": summary_health_sum / float(summary_count),
			"routed_count": summary_routed,
			"routed_ratio": float(summary_routed) / float(summary_count),
			"morale_enabled": morale_enabled,
		}
	var enemy_units: Array = []
	var enemy_buildings: Array = []
	var enemy_engaged: bool = false
	var enemy_near_value: float = 0.0
	var hostiles: Array[int] = _ai._hostile_player_ids()
	for hostile_id: int in hostiles:
		var hostile_team_id: int = _ai._world.get_player_team(hostile_id)
		for unit: SkirmishUnitEntity in _ai._hostile_units(hostile_id):
			if unit == null:
				continue
			var unit_state: UnitState = unit._state
			if unit_state == null or not unit_state._is_alive:
				continue
			if unit._is_worker_cached or unit._is_naval_cached:
				continue
			# AI seats never have fog grids; every living hostile is observed.
			var definition: UnitDefinition = unit.definition
			var value: float = _definition_value(definition)
			var enemy_position: Vector3 = unit.position
			var enemy_health_ratio: float = (
				unit_state._current_health / maxf(unit_state.max_health, 1.0)
			)
			# CounterProduction / AiThreatVectorRules read tags + armor from
			# `definition` when omitted; avoid copying the tag array per enemy
			# on every planner refresh.
			var entry: Dictionary = {
				"entity_id": unit.entity_id,
				"team_id": hostile_team_id,
				"owner_player_id": hostile_id,
				"unit_id": definition.unit_id if definition != null else &"",
				"definition": definition,
				"position": enemy_position,
				"value": value,
				"is_siege": definition != null and definition.role == &"siege",
				"health_ratio": enemy_health_ratio,
			}
			enemy_units.append(entry)
			if (
				centered_count > 0
				and enemy_position.x >= own_min_x - cell_size
				and enemy_position.x <= own_max_x + cell_size
				and enemy_position.z >= own_min_z - cell_size
				and enemy_position.z <= own_max_z + cell_size
			):
				var enemy_cell_x: int = int(floor(enemy_position.x / cell_size))
				var enemy_cell_z: int = int(floor(enemy_position.z / cell_size))
				var enemy_close: bool = false
				for dz: int in range(-1, 2):
					var row_key: int = ((enemy_cell_z + dz) & 0xffff) << 16
					for dx: int in range(-1, 2):
						var bucket: Variant = battle_grid.get(
							row_key | ((enemy_cell_x + dx) & 0xffff)
						)
						if bucket == null:
							continue
						for own_pos: Vector3 in bucket as Array[Vector3]:
							var ox: float = own_pos.x - enemy_position.x
							var oz: float = own_pos.z - enemy_position.z
							if ox * ox + oz * oz <= contact_sq:
								enemy_close = true
								break
						if enemy_close:
							break
					if enemy_close:
						break
				if enemy_close:
					enemy_engaged = true
					enemy_near_value += value
		for building: BuildingEntity in _ai._hostile_buildings(hostile_id):
			if building == null or building.definition == null:
				continue
			var building_state: UnitState = building._state
			if building_state == null or not building_state._is_alive:
				continue
			enemy_buildings.append({
				"building_id": building.definition.building_id,
				"position": building.position,
				"is_fortification": _is_fortification_definition(building.definition),
			})
	# Read-only snapshot shared with CounterProduction; the planner never mutates it.
	_ai._observed_enemy_entries = enemy_units
	_ai._threat_vector_memory = AiThreatVectorRules.update_memory(
		_ai._threat_vector_memory, enemy_units, _ai._elapsed
	)
	_ai._threat_vector_ratios = AiThreatVectorRules.compute_ratios(
		_ai._threat_vector_memory, _ai._elapsed
	)
	var available_units: Array = []
	if include_available_units:
		for building: BuildingEntity in _ai._own_buildings():
			if not building.is_constructed() or building.definition == null or building.is_upgrading():
				continue
			for unit_id: StringName in building.definition.trains:
				if available_units.has(unit_id) or unit_id == _ai.PRIEST_UNIT_ID:
					continue
				if _ai._world.is_unit_unlocked(_ai._player_id, unit_id):
					available_units.append(unit_id)
	var next_age: AgeDefinition = _ai._world.get_next_age_definition(_ai._player_id)
	var required_buildings: Array = []
	if next_age != null:
		for required_id: StringName in next_age.required_buildings:
			required_buildings.append(required_id)
	var town_center: BuildingEntity = _ai._get_own_town_center()
	var base_position: Vector3 = Vector3.INF
	if town_center != null:
		base_position = town_center.position
	elif not own_army.is_empty():
		base_position = own_army[0]["position"] as Vector3
	var field_army: bool = (
		base_position.is_finite() and centered_count > 0
		and _ai._planar_distance(own_centroid / float(centered_count), base_position)
			> _ai.RETREAT_FIELD_MIN_DISTANCE
	)
	_update_site_crisis_state()
	var usable_resources: Dictionary = {}
	for kind: StringName in AiProfileDefinition.RESOURCE_KINDS:
		usable_resources[kind] = float(resources.get(kind, resources.get(String(kind), 0)))
	return {
		"time": _ai._elapsed,
		"age_order": _own_age_order(),
		"resources": usable_resources,
		"can_advance_age": bool(_ai._world.can_advance_age(_ai._player_id).get("ok", false)),
		"advancing_age": _ai._world.is_advancing_age(_ai._player_id),
		"own_army": own_army,
		"enemy_units": enemy_units,
		"enemy_buildings": enemy_buildings,
		"available_units": available_units,
		"available_buildings": (
			_ai._world.get_buildable_building_ids_for_player(_ai._player_id)
			if include_available_units else [] as Array[StringName]
		),
		"age_required_buildings": required_buildings,
		"has_water": _ai._has_meaningful_naval_water(),
		"naval_priority_multiplier": _ai._colony_planner.naval_priority_multiplier(),
		"threat": {
			"threat_level": float(_ai._last_threat_evaluation.get("threat_level", 0.0)),
			"threats": _ai._last_threat_evaluation.get("hotspots", []) as Array,
		},
		"own_base_position": _ai._get_own_town_center_position(),
		"worker_count": own_worker_count,
		"army_start_value": _ai._army_peak_value,
		"enemy_fortifications": 0,
		"in_battle": enemy_engaged,
		"field_army": field_army,
		"enemy_near_value": enemy_near_value,
		"threat_vector": _ai._threat_vector_ratios.duplicate(),
	}


func _definition_value(definition: UnitDefinition) -> float:
	if _ai._threat_assessor != null:
		return _ai._threat_assessor._cached_definition_value(definition)
	return ThreatAssessor.estimate_definition_value(definition)


## True when own and enemy armies are in contact and when the army fights away
## from home, so retreat only reacts to real battles. Uses an 18 m packed-key
## cell hash so thousands of units stay linear without per-lookup Vector2i
## allocations on every enemy's 3x3 neighbourhood.
func _battle_context(own_army: Array, enemy_units: Array, base: Vector3) -> Dictionary:
	if own_army.is_empty():
		return {"in_battle": false, "field_army": false, "enemy_near_value": 0.0}
	var centroid := Vector3.ZERO
	var cell_size: float = _ai.RETREAT_CONTACT_RADIUS
	var grid: Dictionary = {}
	for entry: Dictionary in own_army:
		var position: Vector3 = entry["position"] as Vector3
		centroid += position
		var gx: int = int(floor(position.x / cell_size))
		var gz: int = int(floor(position.z / cell_size))
		var key: int = (gx & 0xffff) | ((gz & 0xffff) << 16)
		var bucket: Variant = grid.get(key)
		if bucket == null:
			bucket = [] as Array[Vector3]
			grid[key] = bucket
		(bucket as Array[Vector3]).append(position)
	centroid /= float(own_army.size())
	var engaged: bool = false
	var near_value: float = 0.0
	var contact_sq: float = cell_size * cell_size
	for entry: Dictionary in enemy_units:
		var position: Vector3 = entry["position"] as Vector3
		if not position.is_finite():
			continue
		var cell_x: int = int(floor(position.x / cell_size))
		var cell_z: int = int(floor(position.z / cell_size))
		var close: bool = false
		for dz: int in range(-1, 2):
			var row_key: int = ((cell_z + dz) & 0xffff) << 16
			for dx: int in range(-1, 2):
				var bucket: Variant = grid.get(row_key | ((cell_x + dx) & 0xffff))
				if bucket == null:
					continue
				for own_pos: Vector3 in bucket as Array[Vector3]:
					var ox: float = own_pos.x - position.x
					var oz: float = own_pos.z - position.z
					if ox * ox + oz * oz <= contact_sq:
						close = true
						break
				if close:
					break
			if close:
				break
		if close:
			engaged = true
			near_value += float(entry["value"])
	var field: bool = (
		base.is_finite() and _ai._planar_distance(centroid, base) > _ai.RETREAT_FIELD_MIN_DISTANCE
	)
	return {"in_battle": engaged, "field_army": field, "enemy_near_value": near_value}


func _get_base_position(own_army: Array) -> Vector3:
	var town_center: BuildingEntity = _ai._get_own_town_center()
	if town_center != null:
		return town_center.position
	for entry: Dictionary in own_army:
		return entry.get("position", Vector3.ZERO) as Vector3
	return Vector3.INF


func _is_fortification_definition(definition: BuildingDefinition) -> bool:
	if definition == null:
		return false
	for token: String in ["tower", "wall", "bastion", "fort", "keep", "gate"]:
		if String(definition.building_id).contains(token):
			return true
	return false


## Re-evaluates home threat, builds the state snapshot and refreshes the
## deterministic planner decision packet (called once per AI decision).
func _refresh_strategic_plan() -> void:
	if _ai._world == null or _ai._planner == null or _ai._profile == null:
		return
	var prof: ProfilerScript = _ai._profiler as ProfilerScript
	var t: int = prof.mark() if prof != null else 0
	_evaluate_home_threat()
	# The state build (full own/enemy army scan) + planner tick is a repeated
	# request-driven scan; between refreshes reuse the cached plan.
	if not _ai._scan_gate().try_begin(
		"plan_refresh", _ai._elapsed, _ai.PLAN_REFRESH_COOLDOWN_SECONDS
	):
		return
	if prof == null:
		_ai._last_plan = _ai._planner.plan_tick(_build_planner_state())
		return
	t = prof.lap(&"plan.threat", t)
	var state: Dictionary = _build_planner_state()
	t = prof.lap(&"plan.state", t)
	_ai._last_plan = _ai._planner.plan_tick(state)
	prof.lap(&"plan.planner", t)


func reset() -> void:
	_threat_scan = null
	_pending_planner_state = {}
	_concession_hopeless_since = -1.0


## Live-tick halves of [method _refresh_strategic_plan]: snapshot, then planner.
func stage_plan_state() -> void:
	if _ai._planner == null or _ai._profile == null:
		return
	if _ai._scan_gate().try_begin("plan_refresh", _ai._elapsed, _ai.PLAN_REFRESH_COOLDOWN_SECONDS):
		var prof: ProfilerScript = _ai._profiler as ProfilerScript
		var t: int = prof.mark() if prof != null else 0
		_pending_planner_state = _build_planner_state(false)
		_lap(prof, &"plan.state", t)


func stage_plan() -> void:
	if _pending_planner_state.is_empty():
		return
	var prof: ProfilerScript = _ai._profiler as ProfilerScript
	var t: int = prof.mark() if prof != null else 0
	_ai._last_plan = _ai._planner.plan_tick_live(_pending_planner_state)
	_pending_planner_state = {}
	if prof != null:
		prof.lap(&"plan.planner", t)


## Full decision economy step in one call (coarse steps and tests). The live
## scheduler runs the same stages on consecutive ticks instead.
func _run_economy_step() -> void:
	_refresh_strategic_plan()
	stage_naval()
	stage_workers()
	var upkeep_ok: bool = stage_upkeep()
	if upkeep_ok and stage_build():
		stage_research()
		stage_train()
	elif _ai._colony_planner.is_island_map() and _ai._naval_crossing.is_task_force_pending():
		# Keep training the mandatory 4-soldier task force while the Dock or
		# transport is being saved for/queued; construction/techs stay paused.
		_ai._try_train_units()


func stage_naval() -> void:
	if not _ai._colony_planner.is_island_map():
		return
	_ai._update_naval_crossing_target()
	_ai._colony_planner.update_expedition()
	_ai._run_naval_crossing_step()


func stage_workers() -> void:
	var prof: ProfilerScript = _ai._profiler as ProfilerScript
	var t: int = prof.mark() if prof != null else 0
	_ai._assign_idle_workers()
	t = _lap(prof, &"workers.idle", t)
	_ai._assign_idle_boats()
	t = _lap(prof, &"workers.boats", t)
	_ai._assign_builders_to_unfinished()
	t = _lap(prof, &"workers.builders", t)
	_ai._colony_planner.run_colonies()
	_lap(prof, &"workers.colonies", t)
	_ai._forward_base_planner.maintain_workers()
	_lap(prof, &"workers.forward_bases", t)
	_ai._army_rally.update()


## Rebuild/repair, age, specialization and early Worker training. Returns true
## when optional spending should run (Town Center alive, no dock rush, no
## transport being saved for).
func stage_upkeep() -> bool:
	var prof: ProfilerScript = _ai._profiler as ProfilerScript
	var t: int = prof.mark() if prof != null else 0
	_ai._try_rebuild_town_center()
	_ai._try_concede_if_hopeless()
	_ai._try_repair_damaged_building()
	_ai._try_cancel_unsafe_assets()
	t = _lap(prof, &"rebuild_repair_cancel", t)
	# Without a Town Center (and before a rebuild site exists) pause every optional
	# spend so resources accumulate for the rebuild instead of leaking into
	# ships/units/research.
	if _ai._get_own_town_center() == null:
		return false
	_ai._try_age_progression()
	t = _lap(prof, &"try_age_progression", t)
	var saving_transport: bool = _ai._naval_crossing.is_saving_for_transport()
	var task_force_pending: bool = (
		_ai._colony_planner.is_island_map()
		and _ai._naval_crossing.is_task_force_pending()
	)
	if (
		not saving_transport and not task_force_pending
		and not _ai._is_castle_bank_sprint() and not _ai._is_late_match_escalation()
	):
		_ai._assign_worker_specializations()
	t = _lap(prof, &"assign_worker_specializations", t)
	var dock_rush: bool = _ai._try_start_dock_if_feudal()
	t = _lap(prof, &"try_start_dock_if_feudal", t)
	if dock_rush:
		return false
	# Extra Workers are queued before construction spends the wood pile so the
	# economy reaches its 5-6 Worker target before optional buildings.
	if not saving_transport:
		_ai._try_train_workers_early()
	t = _lap(prof, &"try_train_workers_early", t)
	# Enemies on another island: hold optional spending while a waiting squad
	# still has no transport ship. Once the Dock exists and the task force is
	# pending, keep training/barracks stages alive while the transport is saved.
	var transport_pending: bool = _ai._ensure_crossing_transport()
	if task_force_pending and _ai._constructed_dock_or_shipyard() != null:
		return true
	return not transport_pending


## Optional construction. Returns false when the first ships claim the budget
## and the remaining optional stages must be skipped.
func stage_build() -> bool:
	if _ai._get_own_town_center() == null:
		return false
	_update_site_crisis_state()
	if _ai._site_crisis_mode:
		# Site crisis freezes new economic/wall construction; military training
		# and research continue while 60% of the army contests the site.
		return true
	var prof: ProfilerScript = _ai._profiler as ProfilerScript
	var t: int = prof.mark() if prof != null else 0
	# Construction stays active while banking for an age advance: age costs are
	# food/gold while core structures are wood/stone, so blocking building here
	# deadlocked the military/age chain. Optional plan entries still preserve
	# the next age's cost reserve through _can_spend_preserving_age.
	_ai._try_start_construction()
	t = _lap(prof, &"try_start_construction", t)
	_ai._try_build_early_farms()
	t = _lap(prof, &"try_build_early_farms", t)
	_ai._try_build_aura_field()
	t = _lap(prof, &"try_build_aura_field", t)
	_ai._forward_base_planner.step()
	t = _lap(prof, &"forward_base.step", t)
	_ai._bridge_planner.step()
	t = _lap(prof, &"bridge.step", t)
	if (
		(_ai._needs_first_ship() or _ai._is_saving_for_merchant_cog())
		and not _ai._is_saving_for_required_building()
		and not _ai._colony_planner.is_saving_for_depot()
		and not _ai._forward_base_planner.is_saving_for_camp()
	):
		# While the mandatory amphibious task force is still pending, optional
		# fishing boats/cogs wait; do not claim the budget/return false or the
		# ground-soldier training in stage_train would be skipped every tick.
		if _ai._naval_crossing.is_task_force_pending():
			return true
		_ai._try_train_ships()
		_lap(prof, &"try_train_ships", t)
		return false
	return true


## Research runs every decision; [method _try_research] itself protects the
## pending required building and the age bank per resource. While a colony
## depot is being saved for, optional wood spending pauses.
func stage_research() -> void:
	if _ai._get_own_town_center() == null or _ai._colony_planner.is_saving_for_depot():
		return
	if _ai._forward_base_planner.is_saving_for_camp():
		return
	if _ai._construction_planner.is_naval_task_force_freeze():
		return
	if _ai._is_castle_bank_sprint() or _ai._is_late_match_escalation():
		return
	var prof: ProfilerScript = _ai._profiler as ProfilerScript
	var t: int = prof.mark() if prof != null else 0
	_ai._try_research()
	t = _lap(prof, &"research.try", t)
	if not _is_saving_for_required_building():
		_ai._try_upgrade_production_buildings()
		t = _lap(prof, &"research.production_upgrades", t)
		_ai._construction_planner._try_conversion_upgrades()
		_lap(prof, &"research.conversions", t)


func stage_train() -> void:
	if _ai._get_own_town_center() == null:
		return
	var prof: ProfilerScript = _ai._profiler as ProfilerScript
	var t: int = prof.mark() if prof != null else 0
	# Units/workers keep training while banking for a required building: its
	# internal holding logic stops extra fighters once a small guard exists.
	_ai._try_train_units()
	t = _lap(prof, &"train.units", t)
	if _ai._construction_planner.is_naval_task_force_freeze():
		# Only the mandatory 4-soldier task force is trained until it lands;
		# ships/fortifications/economy upgrades must not steal its budget.
		return
	if _ai._is_castle_bank_sprint() or _ai._is_late_match_escalation():
		return
	if not _is_saving_for_required_building():
		var saving_optional: bool = (
			_ai._colony_planner.is_saving_for_depot()
			or _ai._forward_base_planner.is_saving_for_camp()
		)
		if not saving_optional:
			_ai._try_train_ships()
			t = _lap(prof, &"train.ships", t)
			if not _ai._site_crisis_mode:
				_ai._try_fortifications()
			t = _lap(prof, &"train.fortifications", t)
		if not _ai._site_crisis_mode and not saving_optional:
			_ai._try_upgrade_economy_buildings()
		_lap(prof, &"train.economy_upgrades", t)


static func _lap(prof: ProfilerScript, phase: StringName, since: int) -> int:
	return prof.lap(phase, since) if prof != null else since


## Holds optional spending while the first missing age-required building
## (Barracks/Blacksmith/Workshop chain) is still unaffordable so techs, towers
## and units cannot steal its wood/stone/gold.
func _is_saving_for_required_building() -> bool:
	var required_id: StringName = _required_building_for_next_age()
	if required_id == &"" or not _ai._world.is_building_unlocked(_ai._player_id, required_id):
		return false
	var resolved_id: StringName = _ai._resolve_prerequisite_building(required_id)
	if resolved_id == &"":
		return false
	var definition: BuildingDefinition = _ai._world.get_building_definition(resolved_id)
	if definition == null or not is_finite(_ai._find_placement(resolved_id).x):
		return false
	return not _ai._can_afford_cost(definition.get_cost(), _ai._world.get_player_resources(_ai._player_id))


## True while the AI should hold optional spending to afford the next age
## advance (once the economy is running and required buildings exist or are
## already under construction). Workers keep gathering/building in the meantime.
func _is_saving_for_age() -> bool:
	if _ai._elapsed < _ai.AGE_START_SECONDS:
		return false
	var next_definition: AgeDefinition = _ai._world.get_next_age_definition(_ai._player_id)
	if next_definition == null:
		return false
	# While an advance is already running, hold optional spending so the new age
	# starts with resources available for its first research/units.
	if _ai._world.is_advancing_age(_ai._player_id):
		return true
	for required_id: StringName in next_definition.required_buildings:
		if not _has_building_or_site(required_id):
			return false
	return true


## Kept for API compatibility: research during age saving is now decided
## per-resource by [_try_research] (non-age-resource techs only), so it is no
## longer limited to a single "first tech ever" fallback.
func _should_take_saving_research() -> bool:
	var age_definition: AgeDefinition = _ai._world.get_current_age_definition(_ai._player_id)
	return age_definition != null and age_definition.order >= 2


## Starts an age advance once the next age is unlocked/affordable while keeping
## a small army reserve. Missing required buildings are handled by
## [method _required_building_for_next_age] via the construction plan.
func _try_age_progression() -> void:
	if _ai._elapsed < _ai.AGE_START_SECONDS:
		return
	if _ai._world.is_advancing_age(_ai._player_id):
		return
	var next_definition: AgeDefinition = _ai._world.get_next_age_definition(_ai._player_id)
	if next_definition == null:
		return
	for required_id: StringName in next_definition.required_buildings:
		if not _has_building_or_site(required_id):
			return
	var prof: ProfilerScript = _ai._profiler as ProfilerScript
	var t: int = prof.mark() if prof != null else 0
	var check: Dictionary = _ai._world.can_advance_age(_ai._player_id)
	t = prof.lap(&"age.check", t) if prof != null else t
	if not bool(check.get("ok", false)):
		return
	var cost: Dictionary = _ai._world.get_age_advance_cost(_ai._player_id)
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	# Reserves only apply to resources the age actually charges, so a food-only
	# advance never stalls on a few missing gold/wood coins.
	if int(cost.get("wood", 0)) > 0 and int(resources.get("wood", 0)) - int(cost.get("wood", 0)) < _ai.AGE_RESERVE_WOOD:
		return
	if int(cost.get("gold", 0)) > 0 and int(resources.get("gold", 0)) - int(cost.get("gold", 0)) < _ai.AGE_RESERVE_GOLD:
		return
	if int(resources.get("stone", 0)) < int(cost.get("stone", 0)):
		return
	if int(cost.get("food", 0)) > 0 and int(resources.get("food", 0)) - int(cost.get("food", 0)) < _ai.AGE_RESERVE_FOOD:
		return
	t = prof.lap(&"age.prep", t) if prof != null else t
	_ai._world.request_advance_age(_ai._player_id)
	if prof != null:
		prof.lap(&"age.request", t)


## Starts the highest-priority available research the AI can afford while
## keeping a small reserve. Deterministic: fixed priority list, no randomness.
func _try_research() -> void:
	if _ai._elapsed < _ai.RESEARCH_START_SECONDS:
		return
	if _ai._world.get_active_research(_ai._player_id) != &"":
		return
	var prof: ProfilerScript = _ai._profiler as ProfilerScript
	var t: int = prof.mark() if prof != null else 0
	var available: Array[StringName] = _ai._world.get_available_research_ids(_ai._player_id)
	t = prof.lap(&"research.available", t) if prof != null else t
	if available.is_empty():
		return
	# Resources cannot change until a request succeeds (success returns below),
	# so read the player snapshot once instead of per priority candidate.
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	var advancing: bool = _ai._world.is_advancing_age(_ai._player_id)
	var saving_age: bool = _ai._is_saving_for_age() and not advancing
	var age_cost: Dictionary = _ai._world.get_age_advance_cost(_ai._player_id) if saving_age else {}
	var age_order: int = _own_age_order()
	var pending_cost: Dictionary = {}
	if _is_saving_for_required_building():
		var pending_id: StringName = _ai._required_building_for_next_age()
		var resolved_pending: StringName = _ai._resolve_prerequisite_building(pending_id)
		var pending_def: BuildingDefinition = _ai._world.get_building_definition(resolved_pending)
		if pending_def != null:
			pending_cost = pending_def.get_cost()
	t = prof.lap(&"research.prep", t) if prof != null else t
	for tech_id: StringName in _ai.RESEARCH_PRIORITY:
		if not available.has(tech_id):
			continue
		var key: String = "research:%s" % String(tech_id)
		if _ai._action_memory.is_blocked(key, _ai._elapsed):
			continue
		var definition: TechnologyDefinition = _ai._world.get_technology_definition(tech_id)
		if definition == null:
			continue
		var cost: Dictionary = definition.get_cost()
		if not _ai._can_afford_cost(cost, resources):
			continue
		if not pending_cost.is_empty() and not AiProgressionRules.cost_preserves_pending_building(
			cost, resources, pending_cost
		):
			continue
		if saving_age:
			# Free non-age-resource techs (fraction 1.0). Otherwise allow one
			# optional saving-age research per age as long as spending keeps at
			# least 60% of the age bank intact (bounded age delay, no tech drought).
			if not AiProgressionRules.can_spend_keeping_age_fraction(
				resources, cost, age_cost, 1.0
			):
				if _ai._saving_research_age_order >= age_order:
					continue
				if not AiProgressionRules.can_spend_keeping_age_fraction(
					resources, cost, age_cost, 0.6
				):
					continue
		var result: Dictionary = _ai._world.request_research(_ai._player_id, tech_id)
		t = prof.lap(&"research.request", t) if prof != null else t
		if bool(result.get("ok", false)):
			_ai._action_memory.record_success(key)
			if saving_age:
				_ai._saving_research_age_order = age_order
			return
		_ai._action_memory.record_failure(key, _ai._elapsed, String(result.get("reason", "")))


## First required building of the next age that has neither a completed
## building nor a construction site yet, or &"" when none is missing.
func _required_building_for_next_age() -> StringName:
	var next_definition: AgeDefinition = _ai._world.get_next_age_definition(_ai._player_id)
	if next_definition == null:
		return &""
	for required_id: StringName in next_definition.required_buildings:
		if not _has_building_or_site(required_id):
			return required_id
	return &""


func _has_building_or_site(building_id: StringName) -> bool:
	var family: Array[StringName] = SkirmishContentRegistry.get_building_family_ids(building_id)
	if family.is_empty():
		family.append(building_id)
	for building: BuildingEntity in _ai._own_buildings():
		if building.definition != null and family.has(building.definition.building_id):
			return true
	return false


func _own_age_order() -> int:
	if _ai._world == null:
		return 0
	var age_service: AgeService = _ai._world.get_age_service()
	if age_service != null:
		return age_service.get_current_age_order(_ai._player_id)
	var definition: AgeDefinition = _ai._world.get_current_age_definition(_ai._player_id)
	return definition.order if definition != null else 0


## Concedes through the public surrender intent only once the hopeless state
## has held continuously for [constant AiConcessionRules.SUSTAIN_SECONDS]:
## no Town Center, no Workers/Colonists to rebuild it, at most one fighter,
## active army power below 15% of the strongest opponent, banked resources
## below 150, an opponent already reached the Imperial Age and the match has
## passed the 8:00 mark.
func _try_concede_if_hopeless() -> void:
	if _ai._world == null or _ai._world.is_match_over():
		_concession_hopeless_since = -1.0
		return
	var snapshot: Dictionary = _concession_snapshot()
	if not AiConcessionRules.should_begin_hopeless(snapshot):
		_concession_hopeless_since = -1.0
		return
	if _concession_hopeless_since < 0.0:
		_concession_hopeless_since = _ai._elapsed
	if not AiConcessionRules.has_sustained(_concession_hopeless_since, _ai._elapsed):
		return
	_ai._world.request_resign(_ai._player_id)


func _concession_snapshot() -> Dictionary:
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	if _ai._world.has_method("get_player_extended_resources"):
		var extended: Variant = _ai._world.call("get_player_extended_resources", _ai._player_id)
		if extended is Dictionary:
			for raw_kind: Variant in (extended as Dictionary).keys():
				resources[raw_kind] = (extended as Dictionary)[raw_kind]
	var enemy_power: float = 0.0
	var enemy_max_age_order: int = 0
	for hostile_id: int in _ai._hostile_player_ids():
		if _ai._world.is_player_eliminated(hostile_id):
			continue
		enemy_power = maxf(enemy_power, _army_power_of(_ai._hostile_units(hostile_id)))
		var hostile_age: AgeDefinition = _ai._world.get_current_age_definition(hostile_id)
		if hostile_age != null:
			enemy_max_age_order = maxi(enemy_max_age_order, hostile_age.order)
	return {
		"match_elapsed": _ai._elapsed,
		"has_town_center": _ai._get_own_town_center() != null,
		"worker_count": _ai._own_workers().size() + _ai._query_cache._own_colonists().size(),
		"fighter_count": _ai._count_fighters(),
		"own_army_power": _army_power_of(_ai._own_units()),
		"enemy_army_power": enemy_power,
		"enemy_max_age_order": enemy_max_age_order,
		"resources_total": AiConcessionRules.resources_total(resources),
	}


static func _army_power_of(units: Array[SkirmishUnitEntity]) -> float:
	var total: float = 0.0
	for unit: SkirmishUnitEntity in units:
		if unit == null or not is_instance_valid(unit) or not unit.is_alive():
			continue
		if unit.is_worker() or unit.definition == null:
			continue
		var max_health: float = maxf(unit.get_max_health(), 1.0)
		var health_ratio: float = clampf(unit.get_health() / max_health, 0.01, 1.0)
		total += ThreatAssessor.estimate_definition_value(unit.definition) * health_ratio
	return total


func _is_post_outpost() -> bool:
	var age_definition: AgeDefinition = _ai._world.get_current_age_definition(_ai._player_id)
	if age_definition != null and age_definition.order >= 2:
		return true
	# During the Outpost -> Feudal advance treat the AI as Feudal-capable so
	# Workers/army can be trained while the 45 s advance runs.
	if _ai._world.is_advancing_age(_ai._player_id):
		var next_definition: AgeDefinition = _ai._world.get_next_age_definition(_ai._player_id)
		if next_definition != null and next_definition.order >= 2:
			return true
	return false
