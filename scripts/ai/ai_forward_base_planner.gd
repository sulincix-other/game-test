extends RefCounted
## Land forward-base expansion planner for one AI on connected maps.
##
## Sends a seeded two-Worker party to a distant resource cluster (>= 28 m from
## the home Town Center), raises a Resource Camp -> Watchtower -> second Town
## Center chain, and keeps those Workers locked to the forward economy so the
## home assignment/rebalance pass never pulls them back. Uses only public
## request_* intents; World remains authoritative for cost/placement/ownership.

const CAMP_ID: StringName = &"building.resource_camp"
const TOWER_ID: StringName = &"building.watchtower"
const TOWN_CENTER_ID: StringName = &"building.town_center"
const PARTY_SIZE: int = 2
const MIN_HOME_WORKERS: int = 2
const MIN_AGE_ORDER: int = 2
const MIN_DISTANCE: float = 28.0
const MAX_DISTANCE: float = 115.0
const BASE_RADIUS: float = 15.0
const CLUSTER_CELL: float = 14.0
const MIN_CLUSTER_NODES: int = 3
const MAX_ANCHOR_CANDIDATES: int = 3
const GATHER_RADIUS: float = 17.0
const KEEP_NODE_RADIUS: float = 26.0
const FORWARD_BASE_WOOD_RESERVE: int = 100
const TOWER_MIN_WOOD: int = 80
const TOWER_MIN_STONE: int = 100
const TOWN_CENTER_MIN_WOOD: int = 310
const PLACEMENT_RINGS: Array[float] = [4.5, 6.0, 7.5, 9.0, 11.0]
const PLACEMENT_ANGLE_STEPS: int = 16
const PLACEMENT_MAX_CHECKS: int = 2
const RETRY_SECONDS: float = 6.0
const NEW_BASE_RETRY_SECONDS: float = 10.0
const ASSIGN_RETRY_SECONDS: float = 3.0
const SITE_STALL_SECONDS: float = 45.0
const LATE_STOP_SECONDS: float = 600.0
const GATHER_KINDS: Array[StringName] = [&"wood", &"stone", &"gold"]

var _ai: SkirmishAiController = null
var _bases: Array[Dictionary] = []
var _blocked_cells: Dictionary = {}
var _next_new_base_time: float = 0.0
var _queued_camp: Dictionary = {}


func _init(ai: SkirmishAiController) -> void:
	_ai = ai


func reset() -> void:
	_bases.clear()
	_blocked_cells.clear()
	_queued_camp = {}
	var start_seconds: float = AiDoctrineRules.forward_base_start_seconds(
		_ai.get_profile_id(), _ai._profile
	)
	_next_new_base_time = start_seconds * _ai._variety.jitter(1.0, 0.9, 1.15)


func has_queued_camp() -> bool:
	return not _queued_camp.is_empty()


## Places the forward Resource Camp chosen on the previous live tick.
func flush_queued_camp() -> bool:
	if _queued_camp.is_empty():
		return false
	var order: Dictionary = _queued_camp
	_queued_camp = {}
	if _ai == null or _ai._world == null or not _ai._world.is_match_live():
		return false
	var party: Array[int] = order["worker_ids"] as Array[int]
	var spot: Vector3 = order["spot"] as Vector3
	var cell: Vector2i = order["cell"] as Vector2i
	var result: Dictionary = _ai._world.request_build(
		_ai._player_id, party, CAMP_ID, spot
	)
	if not bool(result.get("ok", false)):
		_blocked_cells[cell] = true
		_next_new_base_time = _ai._elapsed + NEW_BASE_RETRY_SECONDS
		return false
	_bases.append({
		"anchor": order["anchor"] as Vector3,
		"worker_ids": party.duplicate(),
		"next_attempt": _ai._elapsed + 4.0,
		"assign_time": _ai._elapsed + ASSIGN_RETRY_SECONDS,
		"rotation": 0,
	})
	_next_new_base_time = _ai._elapsed + 25.0
	_ai._invalidate_world_cache()
	return true


## True while [param worker_id] belongs to an active forward-base party.
func is_locked_worker(worker_id: int) -> bool:
	for base: Dictionary in _bases:
		for raw_id: Variant in base.get("worker_ids", []) as Array:
			if int(raw_id) == worker_id:
				return true
	return false


## True when [param position] lies inside any active forward-base perimeter.
func owns_position(position: Vector3) -> bool:
	if not position.is_finite():
		return false
	for base: Dictionary in _bases:
		var anchor: Vector3 = base.get("anchor", Vector3.INF) as Vector3
		if anchor.is_finite() and _ai._planar_distance(position, anchor) <= BASE_RADIUS + 2.0:
			return true
	return false


## Reserve needed by the next forward-base step (camp cost or tower reserve)
## so construction/production banks it instead of draining the base chain.
func pending_camp_cost() -> Dictionary:
	if _late_or_reveal_stopped():
		return {}
	for base: Dictionary in _bases:
		if _find_site(base) != null:
			continue
		if not _has_dropoff_near(base):
			var camp_definition: BuildingDefinition = _ai._world.get_building_definition(CAMP_ID)
			return camp_definition.get_cost() if camp_definition != null else {}
		if not _has_constructed_near(base, TOWER_ID):
			if _hold_forward_tower_for_home():
				continue
			return {"wood": TOWER_MIN_WOOD, "stone": TOWER_MIN_STONE}
	if not _can_found_new_base(true):
		return {}
	var definition: BuildingDefinition = _ai._world.get_building_definition(CAMP_ID)
	return definition.get_cost() if definition != null else {}


## True while optional home spending should preserve the forward-base bank.
func is_saving_for_camp() -> bool:
	return not pending_camp_cost().is_empty()


func max_bases() -> int:
	var players: int = (
		_ai._world.get_active_player_count() if _ai != null and _ai._world != null else 2
	)
	return AiDoctrineRules.max_forward_bases_for_match(
		_ai.get_profile_id(), _ai._profile, players
	)


func base_count() -> int:
	return _bases.size()


## Read-only summary for probes/tests.
func get_snapshot() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for base: Dictionary in _bases:
		result.append({
			"anchor": base.get("anchor", Vector3.INF) as Vector3,
			"worker_ids": (base.get("worker_ids", []) as Array).duplicate(),
		})
	return result


## Builds/maintains the forward chain. Safe to call every AI decision.
func step() -> void:
	if not _queued_camp.is_empty():
		return
	if not _can_run():
		return
	maintain_workers()
	var stop_construction: bool = _new_construction_stopped()
	if not stop_construction:
		for base: Dictionary in _bases:
			if _step_base_build(base):
				return
	if _can_found_new_base():
		_try_found_base()


## Keeps locked forward Workers gathering around their base and off home nodes.
func maintain_workers() -> void:
	if not _can_run():
		return
	_prune_bases()
	for base: Dictionary in _bases:
		_maintain_base_workers(base)


func _can_run() -> bool:
	if _ai == null or _ai._world == null:
		return false
	if not _ai._world.is_match_started() or _ai._world.is_match_over():
		return false
	if _ai._get_own_town_center() == null:
		return false
	if _ai._colony_planner.is_island_map():
		return false
	return _ai._own_age_order() >= MIN_AGE_ORDER


func _late_or_reveal_stopped() -> bool:
	var players: int = (
		_ai._world.get_active_player_count() if _ai != null and _ai._world != null else 2
	)
	var stop_seconds: float = AiDoctrineRules.late_expansion_stop_seconds(players)
	if _ai._elapsed >= stop_seconds:
		return true
	return _ai._world.has_method("is_pure_combat_reveal_active") \
		and bool(_ai._world.call("is_pure_combat_reveal_active"))


func _new_construction_stopped() -> bool:
	return _late_or_reveal_stopped() or _ai._site_crisis_mode


func _can_found_new_base(allow_site_crisis: bool = false) -> bool:
	if _ai == null or _ai._world == null:
		return false
	if not _ai._world.is_match_started() or _ai._world.is_match_over():
		return false
	if _ai._get_own_town_center() == null or _ai._colony_planner.is_island_map():
		return false
	if _ai._own_age_order() < MIN_AGE_ORDER:
		return false
	if _bases.size() >= max_bases():
		return false
	if _ai._elapsed < _next_new_base_time:
		return false
	if _late_or_reveal_stopped() or _ai._home_defending:
		return false
	if not allow_site_crisis and _ai._site_crisis_mode:
		return false
	if _ai._is_saving_for_required_building():
		return false
	if _has_any_unfinished_own_building():
		return false
	if _ai._construction_planner.has_queued_building():
		return false
	if _ai._wall_planner.has_queued_line():
		return false
	if _ai._bridge_planner.has_queued_build():
		return false
	var home_workers: int = _unlocked_home_workers().size()
	return home_workers >= PARTY_SIZE + MIN_HOME_WORKERS


func _prune_bases() -> void:
	for index: int in range(_bases.size() - 1, -1, -1):
		var base: Dictionary = _bases[index]
		var alive_ids: Array[int] = []
		for raw_id: Variant in base.get("worker_ids", []) as Array:
			var unit: SkirmishUnitEntity = _ai._world.get_unit_by_id(int(raw_id))
			if unit != null and unit.is_alive() and unit.is_worker() and not unit.is_naval():
				alive_ids.append(unit.entity_id)
		base["worker_ids"] = alive_ids
		var anchor: Vector3 = base.get("anchor", Vector3.INF) as Vector3
		if _own_structures_near(anchor).is_empty():
			_bases.remove_at(index)


func _own_structures_near(anchor: Vector3) -> Array[BuildingEntity]:
	var result: Array[BuildingEntity] = []
	if not anchor.is_finite():
		return result
	for building: BuildingEntity in _ai._own_buildings():
		if building == null or not building.is_alive() or building.definition == null:
			continue
		var id: StringName = building.definition.building_id
		if id != CAMP_ID and id != TOWN_CENTER_ID and not _ai.TOWER_TIER_IDS.has(id):
			continue
		if _ai._planar_distance(building.position, anchor) <= BASE_RADIUS:
			result.append(building)
	return result


func _has_any_unfinished_own_building() -> bool:
	for building: BuildingEntity in _ai._own_buildings():
		if building == null or not building.is_alive() or building.is_constructed():
			continue
		if building.definition == null:
			continue
		if WallLinePlanner.is_wall(building.definition):
			continue
		if building.definition.is_bridge or building.definition.is_ditch:
			continue
		return true
	return false


func _find_site(base: Dictionary) -> BuildingEntity:
	var anchor: Vector3 = base.get("anchor", Vector3.INF) as Vector3
	for building: BuildingEntity in _own_structures_near(anchor):
		if not building.is_constructed():
			return building
	return null


func _has_constructed_near(base: Dictionary, building_id: StringName) -> bool:
	var anchor: Vector3 = base.get("anchor", Vector3.INF) as Vector3
	for building: BuildingEntity in _own_structures_near(anchor):
		if not building.is_constructed() or building.definition == null:
			continue
		var current: StringName = building.definition.building_id
		if building_id == TOWER_ID:
			if _ai.TOWER_TIER_IDS.has(current):
				return true
		elif current == building_id:
			return true
	return false


func _has_dropoff_near(base: Dictionary) -> bool:
	var anchor: Vector3 = base.get("anchor", Vector3.INF) as Vector3
	for building: BuildingEntity in _own_structures_near(anchor):
		if building.is_constructed() and building.definition != null \
				and building.definition.accepts_dropoff(&"wood"):
			return true
	return false


func _step_base_build(base: Dictionary) -> bool:
	var site: BuildingEntity = _find_site(base)
	if site != null:
		_assign_site_builders(base, site)
		_track_site_progress(base, site)
		return true
	if _has_any_unfinished_own_building():
		return false
	if _ai._elapsed < float(base.get("next_attempt", 0.0)):
		return false
	var anchor: Vector3 = base.get("anchor", Vector3.INF) as Vector3
	if not _has_dropoff_near(base):
		return _try_place_for_base(base, CAMP_ID, anchor, FORWARD_BASE_WOOD_RESERVE)
	if not _has_constructed_near(base, TOWER_ID):
		if _hold_forward_tower_for_home():
			return false
		return _try_place_for_base(base, TOWER_ID, anchor, TOWER_MIN_WOOD)
	if _ai._own_age_order() >= 3 and not _has_constructed_near(base, TOWN_CENTER_ID):
		return _try_place_for_base(base, TOWN_CENTER_ID, anchor, TOWN_CENTER_MIN_WOOD)
	return false


## Turtle doctrine secures two home towers before spending stone on a detached
## forward watchtower.
func _hold_forward_tower_for_home() -> bool:
	if _ai.get_profile_id() != AiDoctrineRules.PROFILE_TURTLE:
		return false
	return _ai._construction_planner._count_towers() < 2


func _assign_site_builders(base: Dictionary, site: BuildingEntity) -> void:
	if _ai._elapsed < float(base.get("assign_time", 0.0)):
		return
	var ids: Array[int] = []
	var needs_assign: bool = false
	for raw_id: Variant in base.get("worker_ids", []) as Array:
		var worker: SkirmishUnitEntity = _ai._world.get_unit_by_id(int(raw_id))
		if worker == null or not worker.is_alive() or not worker.is_worker():
			continue
		ids.append(worker.entity_id)
		if (
			worker.get_worker_task() != SkirmishUnitEntity.TASK_BUILD
			or worker.get_task_target_id() != site.entity_id
		):
			needs_assign = true
	if ids.is_empty() or not needs_assign:
		return
	base["assign_time"] = _ai._elapsed + ASSIGN_RETRY_SECONDS
	if _ai._world.request_assign_build(_ai._player_id, ids, site.entity_id):
		_ai._invalidate_world_cache()


## Cancels a detached construction site that made no progress for too long
## (for example an unreachable pocket or a wiped builder party), refunding its
## placement cost through the authoritative cancel intent before retrying.
func _track_site_progress(base: Dictionary, site: BuildingEntity) -> void:
	var progress: float = site.get_construction_progress()
	var site_id: int = site.entity_id
	if int(base.get("tracked_site_id", 0)) != site_id:
		base["tracked_site_id"] = site_id
		base["tracked_progress"] = progress
		base["tracked_time"] = _ai._elapsed
		return
	if progress > float(base.get("tracked_progress", 0.0)) + 0.01:
		base["tracked_progress"] = progress
		base["tracked_time"] = _ai._elapsed
		return
	if _ai._elapsed - float(base.get("tracked_time", _ai._elapsed)) < SITE_STALL_SECONDS:
		return
	base.erase("tracked_site_id")
	base.erase("tracked_progress")
	base.erase("tracked_time")
	base["next_attempt"] = _ai._elapsed + RETRY_SECONDS
	base["rotation"] = (
		int(base.get("rotation", 0)) + PLACEMENT_MAX_CHECKS
	) % _total_placement_candidates()
	var result: Dictionary = _ai._world.request_cancel_construction(_ai._player_id, site_id)
	if bool(result.get("ok", false)):
		_ai._invalidate_world_cache()


func _try_place_for_base(
	base: Dictionary, building_id: StringName, anchor: Vector3, min_wood: int
) -> bool:
	if _ai._is_saving_for_required_building():
		return false
	var definition: BuildingDefinition = _ai._world.get_building_definition(building_id)
	if definition == null:
		return false
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	if int(resources.get("wood", 0)) < min_wood:
		return false
	if building_id == TOWER_ID and int(resources.get("stone", 0)) < TOWER_MIN_STONE:
		return false
	var capability: Dictionary = _ai._world.can_build_building(_ai._player_id, building_id, false)
	if not bool(capability.get("ok", false)):
		return false
	if not _ai._can_afford_cost(definition.get_cost(), resources):
		return false
	if not _ai._can_spend_preserving_age(definition.get_cost()):
		return false
	var rotation: int = int(base.get("rotation", 0))
	var spot: Vector3 = _ai._placement_planner.find_placement_near(
		building_id, anchor, PLACEMENT_RINGS, PLACEMENT_ANGLE_STEPS,
		PLACEMENT_MAX_CHECKS, rotation
	)
	if not is_finite(spot.x):
		base["rotation"] = (rotation + PLACEMENT_MAX_CHECKS) % _total_placement_candidates()
		base["next_attempt"] = _ai._elapsed + RETRY_SECONDS
		return false
	var ids: Array[int] = []
	for raw_id: Variant in base.get("worker_ids", []) as Array:
		var worker: SkirmishUnitEntity = _ai._world.get_unit_by_id(int(raw_id))
		if worker != null and worker.is_alive() and worker.is_worker():
			ids.append(worker.entity_id)
	base["next_attempt"] = _ai._elapsed + RETRY_SECONDS
	if ids.is_empty():
		return false
	var result: Dictionary = _ai._world.request_build(_ai._player_id, ids, building_id, spot)
	if bool(result.get("ok", false)):
		base["assign_time"] = _ai._elapsed + ASSIGN_RETRY_SECONDS
		_ai._invalidate_world_cache()
		return true
	base["rotation"] = (rotation + PLACEMENT_MAX_CHECKS) % _total_placement_candidates()
	return false


static func _total_placement_candidates() -> int:
	return PLACEMENT_RINGS.size() * PLACEMENT_ANGLE_STEPS


func _unlocked_home_workers() -> Array[SkirmishUnitEntity]:
	var result: Array[SkirmishUnitEntity] = []
	for worker: SkirmishUnitEntity in _ai._own_workers():
		if worker == null or not worker.is_alive() or not worker.is_worker():
			continue
		if is_locked_worker(worker.entity_id):
			continue
		result.append(worker)
	return result


func _choose_party() -> Array[int]:
	var candidates: Array[SkirmishUnitEntity] = []
	for worker: SkirmishUnitEntity in _unlocked_home_workers():
		if worker.definition == null:
			continue
		var task: StringName = worker.get_worker_task()
		if task == SkirmishUnitEntity.TASK_BUILD or task == SkirmishUnitEntity.TASK_REPAIR:
			continue
		candidates.append(worker)
	if candidates.size() < PARTY_SIZE:
		return [] as Array[int]
	candidates.sort_custom(func(a: SkirmishUnitEntity, b: SkirmishUnitEntity) -> bool:
		var cost_a: int = _party_cost(a)
		var cost_b: int = _party_cost(b)
		if cost_a != cost_b:
			return cost_a < cost_b
		return a.entity_id < b.entity_id)
	var party: Array[int] = []
	for index: int in range(PARTY_SIZE):
		party.append(candidates[index].entity_id)
	return party


func _party_cost(worker: SkirmishUnitEntity) -> int:
	var cost: int = 0 if worker.get_specialization() == &"" else 1
	return cost + (1 if worker.get_carried_amount() > 0 else 0)


func _near_existing_base(anchor: Vector3) -> bool:
	for base: Dictionary in _bases:
		var other: Vector3 = base.get("anchor", Vector3.INF) as Vector3
		if other.is_finite() and _ai._planar_distance(anchor, other) <= 22.0:
			return true
	return false


func _try_found_base() -> bool:
	if not _can_found_new_base():
		return false
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	if int(resources.get("wood", 0)) < FORWARD_BASE_WOOD_RESERVE:
		return false
	var definition: BuildingDefinition = _ai._world.get_building_definition(CAMP_ID)
	if definition == null:
		return false
	var capability: Dictionary = _ai._world.can_build_building(_ai._player_id, CAMP_ID, false)
	if not bool(capability.get("ok", false)):
		return false
	if not _ai._can_afford_cost(definition.get_cost(), resources):
		return false
	if not _ai._can_spend_preserving_age(definition.get_cost()):
		return false
	var party: Array[int] = _choose_party()
	if party.size() < PARTY_SIZE:
		_next_new_base_time = _ai._elapsed + NEW_BASE_RETRY_SECONDS
		return false
	var candidates: Array[Dictionary] = _candidate_anchors()
	if candidates.is_empty():
		_next_new_base_time = _ai._elapsed + NEW_BASE_RETRY_SECONDS
		return false
	for candidate: Dictionary in candidates:
		var anchor: Vector3 = candidate.get("anchor", Vector3.INF) as Vector3
		var cell: Vector2i = candidate.get("cell", Vector2i.ZERO) as Vector2i
		if not is_finite(anchor.x):
			continue
		var rotation: int = posmod(cell.x + cell.y, PLACEMENT_ANGLE_STEPS)
		var spot: Vector3 = _ai._placement_planner.find_placement_near(
			CAMP_ID, anchor, PLACEMENT_RINGS, PLACEMENT_ANGLE_STEPS,
			PLACEMENT_MAX_CHECKS, rotation
		)
		if not is_finite(spot.x):
			_blocked_cells[cell] = true
			continue
		if _ai._order_gate().is_live_tick():
			_queued_camp = {
				"anchor": anchor, "cell": cell, "spot": spot,
				"worker_ids": party.duplicate(),
			}
			_next_new_base_time = _ai._elapsed + NEW_BASE_RETRY_SECONDS
			return true
		var result: Dictionary = _ai._world.request_build(_ai._player_id, party, CAMP_ID, spot)
		if not bool(result.get("ok", false)):
			_blocked_cells[cell] = true
			continue
		_bases.append({
			"anchor": anchor,
			"worker_ids": party.duplicate(),
			"next_attempt": _ai._elapsed + 4.0,
			"assign_time": _ai._elapsed + ASSIGN_RETRY_SECONDS,
			"rotation": 0,
		})
		_next_new_base_time = _ai._elapsed + 25.0
		_ai._invalidate_world_cache()
		return true
	_next_new_base_time = _ai._elapsed + NEW_BASE_RETRY_SECONDS
	return false


func _candidate_anchors() -> Array[Dictionary]:
	var home: Vector3 = _ai._get_own_town_center_position()
	if not home.is_finite():
		return [] as Array[Dictionary]
	var home_xz := Vector2(home.x, home.z)
	# Compact buckets: Vector2i cell -> [count, sum_x, sum_z, kind_mask]
	# (mask bits: 1 wood, 2 stone, 4 gold). Read the world's incremental
	# eligible resource-category index instead of filtering every map node;
	# the index already excludes dead/depleted/carried nodes and non-gathered
	# kinds, keeping forward-base scans sub-millisecond in 8-player late game.
	var buckets: Dictionary = {}
	var category_specs: Array = [
		[&"wood", 1], [&"stone", 2], [&"gold", 4],
	]
	if _ai._world.has_method("get_resource_nodes_by_category"):
		for spec: Array in category_specs:
			var category: StringName = spec[0] as StringName
			var kind_mask: int = int(spec[1])
			for node: ResourceNodeEntity in _ai._world.get_resource_nodes_by_category(category):
				if node == null:
					continue
				var nx: float = node.position.x
				var nz: float = node.position.z
				var cell := Vector2i(
					int(floor(nx / CLUSTER_CELL)), int(floor(nz / CLUSTER_CELL))
				)
				var raw_bucket: Variant = buckets.get(cell)
				if raw_bucket == null:
					buckets[cell] = [1, nx, nz, kind_mask]
				else:
					var bucket: Array = raw_bucket as Array
					bucket[0] = int(bucket[0]) + 1
					bucket[1] = float(bucket[1]) + nx
					bucket[2] = float(bucket[2]) + nz
					bucket[3] = int(bucket[3]) | kind_mask
	else:
		for node: ResourceNodeEntity in _ai._resource_nodes():
			if node == null or not node.is_alive() or node.get_remaining() <= 0:
				continue
			var kind: StringName = node.resource_kind
			var kind_mask: int = 0
			if kind == &"tree" or kind == &"logs" or kind == &"wood":
				kind_mask = 1
			elif kind == &"stone":
				kind_mask = 2
			elif kind == &"gold":
				kind_mask = 4
			else:
				continue
			var nx: float = node.position.x
			var nz: float = node.position.z
			var cell := Vector2i(
				int(floor(nx / CLUSTER_CELL)), int(floor(nz / CLUSTER_CELL))
			)
			var raw_bucket: Variant = buckets.get(cell)
			if raw_bucket == null:
				buckets[cell] = [1, nx, nz, kind_mask]
			else:
				var bucket: Array = raw_bucket as Array
				bucket[0] = int(bucket[0]) + 1
				bucket[1] = float(bucket[1]) + nx
				bucket[2] = float(bucket[2]) + nz
				bucket[3] = int(bucket[3]) | kind_mask
	var resources: Dictionary = _ai._world.get_player_resources(_ai._player_id)
	var bounds: Rect2 = _ai._world.get_bounds().grow(-4.0)
	var scored: Array[Dictionary] = []
	for raw_key: Variant in buckets.keys():
		var cell: Vector2i = raw_key as Vector2i
		var bucket: Array = buckets[raw_key] as Array
		var count: int = int(bucket[0])
		if count < MIN_CLUSTER_NODES or _blocked_cells.has(cell):
			continue
		var anchor_x: float = float(bucket[1]) / float(count)
		var anchor_z: float = float(bucket[2]) / float(count)
		var anchor_xz := Vector2(anchor_x, anchor_z)
		if not bounds.has_point(anchor_xz):
			continue
		var distance: float = home_xz.distance_to(anchor_xz)
		if distance < MIN_DISTANCE or distance > MAX_DISTANCE:
			continue
		var anchor := Vector3(anchor_x, 0.0, anchor_z)
		if _near_existing_base(anchor):
			continue
		var kind_mask: int = int(bucket[3])
		var has_stone: bool = (kind_mask & 2) != 0
		var has_gold: bool = (kind_mask & 4) != 0
		var has_wood: bool = (kind_mask & 1) != 0
		var score: float = float(mini(count, 12))
		if has_stone:
			score += 3.0
		if has_gold:
			score += 4.0
		if has_stone and int(resources.get("stone", 0)) < 60:
			score += 2.0
		if has_gold and int(resources.get("gold", 0)) < 60:
			score += 2.5
		if has_wood and int(resources.get("wood", 0)) < 80:
			score += 1.5
		score -= distance * 0.06
		scored.append({
			"anchor": Vector3(
				anchor_x,
				_ai._world.get_land_ground_y(anchor_x, anchor_z),
				anchor_z
			),
			"cell": cell,
			"score": score,
		})
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var diff: float = float(a["score"]) - float(b["score"])
		if absf(diff) > 0.0001:
			return diff > 0.0
		var cell_a: Vector2i = a["cell"] as Vector2i
		var cell_b: Vector2i = b["cell"] as Vector2i
		if cell_a.x != cell_b.x:
			return cell_a.x < cell_b.x
		return cell_a.y < cell_b.y)
	var result: Array[Dictionary] = []
	for entry: Dictionary in scored:
		if result.size() >= MAX_ANCHOR_CANDIDATES:
			break
		var anchor: Vector3 = entry["anchor"] as Vector3
		if not _ai._world.can_land_reach(home_xz, Vector2(anchor.x, anchor.z)):
			continue
		result.append(entry)
	return result


func _maintain_base_workers(base: Dictionary) -> void:
	var anchor: Vector3 = base.get("anchor", Vector3.INF) as Vector3
	if not is_finite(anchor.x):
		return
	if not _new_construction_stopped():
		_reinforce_base(base)
	var site: BuildingEntity = _find_site(base)
	if site != null:
		_assign_site_builders(base, site)
		_track_site_progress(base, site)
		return
	var idle: Array[SkirmishUnitEntity] = []
	var occupied: Dictionary = {}
	var kind_counts: Dictionary = {&"wood": 0, &"stone": 0, &"gold": 0}
	for raw_id: Variant in base.get("worker_ids", []) as Array:
		var worker: SkirmishUnitEntity = _ai._world.get_unit_by_id(int(raw_id))
		if worker == null or not worker.is_alive() or not worker.is_worker():
			continue
		var task: StringName = worker.get_worker_task()
		if task == SkirmishUnitEntity.TASK_BUILD or task == SkirmishUnitEntity.TASK_REPAIR:
			continue
		if task == SkirmishUnitEntity.TASK_GATHER or task == SkirmishUnitEntity.TASK_DELIVER:
			var node: ResourceNodeEntity = _ai._world.get_resource_node_by_id(
				worker.get_task_target_id()
			)
			if (
				node != null and node.is_alive() and node.get_remaining() > 0
				and not node.is_naval_kind()
				and _ai._planar_distance(node.position, anchor) <= KEEP_NODE_RADIUS
			):
				var category: StringName = _ai._gather_category(node)
				if GATHER_KINDS.has(category):
					occupied[node.entity_id] = int(occupied.get(node.entity_id, 0)) + 1
					kind_counts[category] = int(kind_counts.get(category, 0)) + 1
					continue
			if task == SkirmishUnitEntity.TASK_DELIVER:
				if _ai._planar_distance(worker.position, anchor) <= KEEP_NODE_RADIUS:
					continue
		idle.append(worker)
	if idle.is_empty():
		return
	var by_kind: Dictionary = {
		&"wood": [] as Array[ResourceNodeEntity],
		&"stone": [] as Array[ResourceNodeEntity],
		&"gold": [] as Array[ResourceNodeEntity],
	}
	for node: ResourceNodeEntity in _ai._resource_nodes():
		if node == null or not node.is_alive() or node.get_remaining() <= 0:
			continue
		if node.is_naval_kind() or node.resource_kind == &"boar":
			continue
		if _ai._planar_distance(node.position, anchor) > GATHER_RADIUS:
			continue
		var category: StringName = _ai._gather_category(node)
		if not by_kind.has(category):
			continue
		var bucket: Array[ResourceNodeEntity] = by_kind[category] as Array[ResourceNodeEntity]
		bucket.append(node)
	for worker: SkirmishUnitEntity in idle:
		var order: Array[StringName] = GATHER_KINDS.duplicate()
		order.sort_custom(func(a: StringName, b: StringName) -> bool:
			var count_a: int = int(kind_counts.get(a, 0))
			var count_b: int = int(kind_counts.get(b, 0))
			if count_a != count_b:
				return count_a < count_b
			return GATHER_KINDS.find(a) < GATHER_KINDS.find(b))
		for kind: StringName in order:
			var target: ResourceNodeEntity = _nearest_free_node(
				by_kind.get(kind, [] as Array[ResourceNodeEntity]) as Array[ResourceNodeEntity],
				worker, occupied
			)
			if target == null:
				continue
			if _ai._economy_planner._request_gather_with_memory(worker, target):
				occupied[target.entity_id] = int(occupied.get(target.entity_id, 0)) + 1
				kind_counts[kind] = int(kind_counts.get(kind, 0)) + 1
				break


## Replaces dead forward workers from the spare home pool while preserving at
## least [constant MIN_HOME_WORKERS] gatherers at the Town Center.
func _reinforce_base(base: Dictionary) -> void:
	var living: int = (base.get("worker_ids", []) as Array).size()
	if living >= PARTY_SIZE:
		return
	var unlocked: Array[SkirmishUnitEntity] = _unlocked_home_workers()
	var need: int = PARTY_SIZE - living
	if unlocked.size() - need < MIN_HOME_WORKERS:
		return
	var candidates: Array[SkirmishUnitEntity] = []
	for worker: SkirmishUnitEntity in unlocked:
		var task: StringName = worker.get_worker_task()
		if task == SkirmishUnitEntity.TASK_BUILD or task == SkirmishUnitEntity.TASK_REPAIR:
			continue
		candidates.append(worker)
	if candidates.size() < need:
		return
	candidates.sort_custom(func(a: SkirmishUnitEntity, b: SkirmishUnitEntity) -> bool:
		var cost_a: int = _party_cost(a)
		var cost_b: int = _party_cost(b)
		if cost_a != cost_b:
			return cost_a < cost_b
		return a.entity_id < b.entity_id)
	var worker_ids: Array[int] = []
	for raw_id: Variant in base.get("worker_ids", []) as Array:
		worker_ids.append(int(raw_id))
	for index: int in range(need):
		worker_ids.append(candidates[index].entity_id)
	base["worker_ids"] = worker_ids
	_ai._invalidate_world_cache()


func _nearest_free_node(
	nodes: Array[ResourceNodeEntity], worker: SkirmishUnitEntity, occupied: Dictionary
) -> ResourceNodeEntity:
	var best: ResourceNodeEntity = null
	var best_distance: float = INF
	for node: ResourceNodeEntity in nodes:
		if node == null or not node.is_alive() or node.get_remaining() <= 0:
			continue
		if occupied.has(node.entity_id):
			continue
		if _ai._economy_planner._is_worker_node_blocked(worker.entity_id, node.entity_id):
			continue
		var distance: float = _ai._planar_distance(node.position, worker.position)
		if distance < best_distance:
			best_distance = distance
			best = node
	return best
