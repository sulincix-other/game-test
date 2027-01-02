extends RefCounted
## Own-building repair and unsafe-asset cancellation actions extracted from
## [SkirmishAiController]. Operates only on controller state/world queries and
## intent-only request_* calls; all decisions remain deterministic.

## Minimum simulated seconds between repeated maintenance scans (damaged
## building repair scan / visible-hostile cancellation scan).
const REPAIR_SCAN_COOLDOWN_SECONDS: float = 2.0
const CANCEL_SCAN_COOLDOWN_SECONDS: float = 2.0

var _ai: SkirmishAiController = null


func _init(ai: SkirmishAiController) -> void:
	_ai = ai


## Repairs one damaged key own building with a spare Worker through the public
## request_repair intent when home is quiet and resources afford the cost.
func _try_repair_damaged_building() -> void:
	if _ai._world == null:
		return
	if _ai._world.has_method("is_pure_combat_reveal_active") \
			and bool(_ai._world.call("is_pure_combat_reveal_active")):
		# 13:00 pure-combat closure: stop repairing and commit to hunting
		# revealed enemy buildings instead of stalling in a repair loop.
		for worker: SkirmishUnitEntity in _ai._own_workers():
			if worker != null and worker.is_alive() and worker.get_worker_task() == SkirmishUnitEntity.TASK_REPAIR:
				_ai._world.request_stop(_ai._player_id, [worker.entity_id] as Array[int])
		_ai._repair_timer = 0.0
		return
	if _ai._repair_timer > 0.0 or not _ai._world.has_method("can_repair_building"):
		return
	if not AiDifficultyRules.repair_enabled(_ai._profile, _ai.get_runtime_config()):
		return
	if _ai._get_own_town_center() == null:
		return
	var threat: float = _ai.get_assessed_threat_level()
	var threshold: float = (
		(_ai._profile.defend_threat_threshold if _ai._profile != null else 0.5)
		* _ai.REPAIR_SAFE_THREAT_FACTOR
	)
	if threat >= threshold:
		return
	if not _ai._scan_gate().try_begin("repair_scan", _ai._elapsed, REPAIR_SCAN_COOLDOWN_SECONDS):
		return
	var buildings: Array[BuildingEntity] = _ai._own_buildings()
	var can_query_repairing: bool = _ai._world.has_method("is_building_being_repaired")
	var candidates: Array = []
	# Single pass: abort when any own building is already being repaired and
	# collect damaged candidates without walking the building list twice.
	for building: BuildingEntity in buildings:
		if building == null:
			continue
		if (
			can_query_repairing
			and bool(_ai._world.call("is_building_being_repaired", building.entity_id))
		):
			return
		if not building.is_alive() or building.definition == null:
			continue
		if not building.is_constructed() or building.is_upgrading():
			continue
		if not _ai._query_cache._on_home_island(building.position):
			continue
		var max_health: float = building.get_max_health()
		if max_health <= 0.0:
			continue
		var health_ratio: float = building.get_health() / max_health
		if health_ratio <= 0.0 or health_ratio >= AiTacticsRules.REPAIR_HEALTH_THRESHOLD:
			continue
		var raw_info: Variant = _ai._world.call("get_repair_info", building.entity_id, _ai._player_id)
		if not (raw_info is Dictionary):
			continue
		var info: Dictionary = raw_info as Dictionary
		if not bool(info.get("ok", false)) or bool(info.get("repairing", false)):
			continue
		candidates.append({
			"entity_id": building.entity_id,
			"building_id": building.definition.building_id,
			"health_ratio": health_ratio,
			"repairing": false,
			"cost": info.get("cost", {}) as Dictionary,
		})
	if candidates.is_empty():
		return
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	var target: Dictionary = AiTacticsRules.pick_repair_target(candidates, resources, true)
	if target.is_empty():
		return
	var worker: SkirmishUnitEntity = _pick_repair_worker()
	if worker == null:
		return
	_ai._repair_timer = _ai.REPAIR_RETRY_SECONDS
	var worker_ids: Array[int] = [worker.entity_id]
	_ai._world.request_repair(_ai._player_id, worker_ids, int(target.get("entity_id", 0)))


## Prefers a wood-gathering spare Worker, then the Builder, then the first
## Worker that is not currently constructing or repairing.
func _pick_repair_worker() -> SkirmishUnitEntity:
	var workers: Array[SkirmishUnitEntity] = _ai._own_workers()
	if workers.is_empty():
		return null
	var wood_worker: SkirmishUnitEntity = null
	var builder_worker: SkirmishUnitEntity = null
	var fallback: SkirmishUnitEntity = null
	for worker: SkirmishUnitEntity in workers:
		if worker == null or not worker.is_alive():
			continue
		if _ai._forward_base_planner.is_locked_worker(worker.entity_id):
			continue
		var task: StringName = worker.get_worker_task()
		if task == SkirmishUnitEntity.TASK_BUILD or task == SkirmishUnitEntity.TASK_REPAIR:
			continue
		if worker.get_specialization() == _ai.SPECIALIZATION_BUILDER and builder_worker == null:
			builder_worker = worker
		var node: ResourceNodeEntity = _ai._world.get_resource_node_by_id(worker.get_task_target_id())
		if node != null and node.is_alive() and _ai._gather_category(node) == &"wood" and wood_worker == null:
			wood_worker = worker
		if fallback == null:
			fallback = worker
	if wood_worker != null:
		return wood_worker
	if builder_worker != null:
		return builder_worker
	return fallback


## Cancels unsafe construction sites / endangered production queue entries via
## the public cancel intents so their full refund is preserved before loss.
func _try_cancel_unsafe_assets() -> void:
	if _ai._world == null or _ai._cancel_prod_timer > 0.0:
		return
	if not _ai._world.has_method("request_cancel_construction"):
		return
	# Scanning every visible hostile military unit each decision is expensive in
	# large battles; gate it to a minimum interval between scans.
	if not _ai._scan_gate().try_begin(
		"cancel_assets_scan", _ai._elapsed, CANCEL_SCAN_COOLDOWN_SECONDS
	):
		return
	var candidates: Array[BuildingEntity] = []
	var can_cancel_production: bool = _ai._world.has_method("request_cancel_production")
	for building: BuildingEntity in _ai._own_buildings():
		if building == null or not building.is_alive() or building.definition == null:
			continue
		var max_health: float = building.get_max_health()
		if max_health <= 0.0:
			continue
		var health_ratio: float = building.get_health() / max_health
		if not building.is_constructed():
			if health_ratio <= AiTacticsRules.CANCEL_CONSTRUCTION_HEALTH_RATIO:
				candidates.append(building)
			continue
		if not can_cancel_production:
			continue
		if health_ratio > AiTacticsRules.CANCEL_PRODUCTION_HEALTH_RATIO:
			continue
		if _ai._world.get_production_queue(building.entity_id).is_empty():
			continue
		candidates.append(building)
	if candidates.is_empty():
		return
	var hostile_units: Array[SkirmishUnitEntity] = _ai._visible_hostile_military_units()
	if hostile_units.is_empty():
		return
	for building: BuildingEntity in candidates:
		var max_health: float = building.get_max_health()
		var health_ratio: float = building.get_health() / max_health if max_health > 0.0 else 0.0
		var near: int = _ai._count_enemy_military_near_in(
			hostile_units, building.position, _ai.ENEMY_MILITARY_NEAR_RADIUS
		)
		if near <= 0:
			continue
		if not building.is_constructed():
			if AiTacticsRules.should_cancel_construction(
				building.definition.building_id, false, health_ratio, near, building.is_upgrading()
			):
				var cancel_result: Dictionary = _ai._world.request_cancel_construction(
					_ai._player_id, building.entity_id
				)
				if bool(cancel_result.get("ok", false)):
					_ai._invalidate_world_cache()
				_ai._cancel_prod_timer = _ai.CANCEL_RETRY_SECONDS
				return
			continue
		if not _ai._world.has_method("request_cancel_production"):
			continue
		var queue: Array[StringName] = _ai._world.get_production_queue(building.entity_id)
		if AiTacticsRules.should_cancel_production(true, health_ratio, near, queue.size()):
			_ai._world.request_cancel_production(_ai._player_id, building.entity_id, -1)
			_ai._cancel_prod_timer = _ai.CANCEL_RETRY_SECONDS
			return
