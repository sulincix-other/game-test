class_name SkirmishWildlifeService
extends RefCounted
## Livestock drive/carry runtime and deer-herd startle pass for [SkirmishWorld].
##
## Owns sheep ownership cadence/stall state, carried-sheep transforms and the
## once-per-tick deer proximity/herd startle wave. Logic stays deterministic
## and server-authoritative; the owning world supplies entities and callbacks.

var _world: SkirmishWorld = null
var _livestock_tick_accum: float = 0.0
## sheep entity_id -> seconds a drive order has been fully blocked (stall guard).
var _livestock_stall_time: Dictionary = {}
## deer entity_id -> previous-tick distressed state for fresh-startle detection.
var _deer_distressed_last: Dictionary = {}
## Carrier entity_ids currently holding a sheep (fast empty-check for sync).
var _carried_carriers: Dictionary = {}
## Reused deer buffer and flattened alert scan buffers.
var _deer_nodes_buffer: Array[ResourceNodeEntity] = []
var _alert_found: bool = false
var _alert_position: Vector3 = Vector3.ZERO
var _alert_source_id: int = 0
var _alert_min_x: float = 0.0
var _alert_max_x: float = 0.0
var _alert_min_z: float = 0.0
var _alert_max_z: float = 0.0


func configure(world: SkirmishWorld) -> void:
	_world = world


## Resets match-scoped livestock cadence/stall state at start_match().
func reset_match() -> void:
	_livestock_tick_accum = 0.0
	_livestock_stall_time.clear()
	_carried_carriers.clear()


## True when the next livestock tick needs the full living-unit list (only
## while carried sheep must mirror a carrier every tick); ownership cadence
## queries the spacing grid around each sheep instead of scanning all units.
func requires_unit_list(_delta: float) -> bool:
	return not _carried_carriers.is_empty()


## Orders owned live sheep to walk to [param target]. Server-authoritative:
## rejects non-owned (neutral/enemy), dead or carried sheep with feedback.
## Returns true when at least one sheep received a drive order.
func request_move_livestock(player_id: int, sheep_ids: Array[int], target: Vector3) -> bool:
	if not _world._is_match_live():
		return false
	if not is_finite(target.x) or not is_finite(target.z):
		return false
	if not _world.get_bounds().has_point(Vector2(target.x, target.z)):
		_world._emit_feedback(player_id, "Move destination is outside the battlefield.", true)
		return false
	if sheep_ids.is_empty():
		return false
	var sheep_list: Array[ResourceNodeEntity] = []
	for sheep_id: int in sheep_ids:
		var sheep: ResourceNodeEntity = _world.get_resource_node_by_id(sheep_id)
		if (
			sheep == null or sheep.resource_kind != &"sheep" or not sheep.is_alive()
			or sheep.get_stage() != ResourceNodeEntity.STAGE_ALIVE or sheep.is_carried()
		):
			return false
		if sheep.get_owner_player_id() != player_id:
			_world._emit_feedback(player_id, "You can only move sheep your nation owns.", true)
			return false
		if not sheep_list.has(sheep):
			sheep_list.append(sheep)
	if sheep_list.is_empty():
		return false
	var resolved: Vector3 = _world._clamp_to_bounds(target, SkirmishWorld.RESOURCE_BOUNDS_INSET)
	resolved = _world.resolve_land_move_destination(resolved, 0.35)
	var offsets: Array[Vector3] = _world._formation_offsets(
		sheep_list.size(), LivestockRules.MOVE_TARGET_SPACING
	)
	for index: int in range(sheep_list.size()):
		var sheep: ResourceNodeEntity = sheep_list[index]
		var slot: Vector3 = _world._clamp_to_bounds(resolved + offsets[index], SkirmishWorld.RESOURCE_BOUNDS_INSET)
		slot = _world.resolve_land_move_destination(slot, 0.35)
		slot.y = _world._ground_height_at(slot.x, slot.z)
		if not sheep.set_livestock_move_target(slot):
			continue
		_livestock_stall_time.erase(sheep.entity_id)
	return true


## Stops owned sheep drive orders in place (they resume grazing at their
## current spot). Returns true when at least one sheep stopped.
func request_stop_livestock(player_id: int, sheep_ids: Array[int]) -> bool:
	if not _world._is_match_live() or sheep_ids.is_empty():
		return false
	var sheep_list: Array[ResourceNodeEntity] = []
	for sheep_id: int in sheep_ids:
		var sheep: ResourceNodeEntity = _world.get_resource_node_by_id(sheep_id)
		if (
			sheep == null or sheep.resource_kind != &"sheep" or not sheep.is_alive()
			or sheep.get_stage() != ResourceNodeEntity.STAGE_ALIVE or sheep.is_carried()
		):
			continue
		if sheep.get_owner_player_id() != player_id:
			_world._emit_feedback(player_id, "You can only move sheep your nation owns.", true)
			return false
		sheep_list.append(sheep)
	if sheep_list.is_empty():
		return false
	for sheep: ResourceNodeEntity in sheep_list:
		sheep.clear_livestock_move_target()
		sheep.set_home_position(sheep.global_position)
		_livestock_stall_time.erase(sheep.entity_id)
	return true


## True when the sheep currently has an active player drive order.
func is_livestock_moving(sheep_entity_id: int) -> bool:
	var sheep: ResourceNodeEntity = _world.get_resource_node_by_id(sheep_entity_id)
	return sheep != null and sheep.has_livestock_move_target()


## Orders the nearest eligible own worker to walk to a live sheep, pick it up
## and carry it. Neutral and friendly sheep are allowed; hostile-owned sheep are
## rejected with feedback. An already carrying worker drops its first sheep.
func request_carry_sheep(player_id: int, worker_ids: Array[int], sheep_entity_id: int) -> bool:
	if not _world._is_match_live():
		return false
	var sheep: ResourceNodeEntity = _world.get_resource_node_by_id(sheep_entity_id)
	if sheep == null or sheep.resource_kind != &"sheep" or not sheep.is_alive():
		return false
	if sheep.get_stage() != ResourceNodeEntity.STAGE_ALIVE or sheep.is_carried():
		return false
	if _is_sheep_targeted_for_carry(sheep_entity_id):
		return false
	var owner_id: int = sheep.get_owner_player_id()
	var friendly: bool = owner_id == 0 or not _livestock_is_hostile(player_id, owner_id)
	var eligible: Array[SkirmishUnitEntity] = []
	for worker: SkirmishUnitEntity in _world._collect_owned_units(player_id, worker_ids):
		var verdict: Dictionary = LivestockRules.can_carry(
			player_id, owner_id, worker.is_worker(), worker.is_naval(),
			false, worker.is_alive(), friendly
		)
		if bool(verdict.get("ok", false)):
			eligible.append(worker)
	if eligible.is_empty():
		if not friendly:
			_world._emit_feedback(player_id, "That sheep belongs to another nation.", true)
		return false
	var chosen: SkirmishUnitEntity = _nearest_unit_to_position(eligible, sheep.global_position)
	if chosen == null:
		return false
	if chosen.is_carrying_sheep():
		_drop_carried_sheep(chosen)
	_world._cancel_conversion_for_order(chosen)
	_world._clear_auto_attack(chosen.entity_id)
	_world._clear_command_layer(chosen.entity_id)
	chosen.order_carry_sheep(sheep.entity_id)
	var via: Array[Vector3] = _world.plan_land_route(
		Vector2(chosen.global_position.x, chosen.global_position.z),
		Vector2(sheep.global_position.x, sheep.global_position.z)
	)
	if not via.is_empty():
		chosen.set_move_via(via)
	return true


## Senses nearby living land units for every deer and propagates a *fresh*
## startle (new proximity contact or damage since the previous tick) to herd
## neighbours inside [constant DeerBehavior.HERD_RADIUS] with the same threat
## position. Only fresh startles form a wave, so settled deer are never
## re-panicked by still-fleeing neighbours (no herd ping-pong). Deterministic
## entity-id order; O(deer * herd) only on ticks with a startle.
func _startle_deer_herds(
	nodes: Array[ResourceNodeEntity], units: Array[SkirmishUnitEntity],
	unit_bounds: Rect2 = Rect2(), has_unit_bounds: bool = false
) -> void:
	var deer_nodes: Array[ResourceNodeEntity] = _deer_nodes_buffer
	deer_nodes.clear()
	for node: ResourceNodeEntity in nodes:
		if (
			is_instance_valid(node) and node.resource_kind == &"deer"
			and node.get_stage() == ResourceNodeEntity.STAGE_ALIVE and node.is_alive()
		):
			deer_nodes.append(node)
	if deer_nodes.is_empty():
		if not _deer_distressed_last.is_empty():
			_deer_distressed_last.clear()
		return
	if _deer_distressed_last.size() > deer_nodes.size():
		var live_ids: Dictionary = {}
		for deer: ResourceNodeEntity in deer_nodes:
			live_ids[deer.entity_id] = true
		for stale_id: Variant in _deer_distressed_last.keys():
			if not live_ids.has(stale_id):
				_deer_distressed_last.erase(stale_id)
	if has_unit_bounds:
		var alert_reach: float = DeerBehavior.ALERT_RADIUS + 0.0001
		var check_rect: Rect2 = unit_bounds.grow(alert_reach)
		var min_x: float = check_rect.position.x
		var max_x: float = check_rect.end.x
		var min_z: float = check_rect.position.y
		var max_z: float = check_rect.end.y
		var any_near: bool = false
		for deer: ResourceNodeEntity in deer_nodes:
			var deer_pos: Vector3 = deer.global_position
			if deer_pos.x >= min_x and deer_pos.x <= max_x and deer_pos.z >= min_z and deer_pos.z <= max_z:
				any_near = true
				break
		if not any_near:
			for deer: ResourceNodeEntity in deer_nodes:
				_deer_distressed_last[deer.entity_id] = deer.is_wild_distressed()
			return
	# Fresh startles carry {position, source_id} so both herd neighbours and
	# alerting deer keep the real attacker/unit id (matches DeerBehavior parity).
	var threats: Dictionary = {}
	for deer: ResourceNodeEntity in deer_nodes:
		var deer_pos: Vector3 = deer.global_position
		var was_distressed: bool = bool(_deer_distressed_last.get(deer.entity_id, false))
		var now_distressed: bool = deer.is_wild_distressed()
		var mode: StringName = deer.get_behavior_mode()
		if now_distressed:
			if not was_distressed:
				threats[deer.entity_id] = {
					"position": deer.get_behavior_threat_position(),
					"source_id": deer.get_behavior_target_id(),
				}
			if mode == &"alert":
				# Already-alert deer still refresh threat/source from the
				# nearest land unit each tick (fleeing deer ignore proximity).
				if _find_nearest_alert_unit(deer_pos):
					var threat_pos: Vector3 = _alert_position
					var threat_source: int = _alert_source_id
					if was_distressed:
						deer.sense_threat(threat_pos, threat_source)
					else:
						threats[deer.entity_id] = {
							"position": threat_pos,
							"source_id": threat_source,
						}
			continue
		if _find_nearest_alert_unit(deer_pos):
			threats[deer.entity_id] = {
				"position": _alert_position,
				"source_id": _alert_source_id,
			}
	if threats.is_empty():
		for deer: ResourceNodeEntity in deer_nodes:
			_deer_distressed_last[deer.entity_id] = deer.is_wild_distressed()
		return
	# Propagate one hop at a time to nearby deer (herd startle closure).
	var changed: bool = true
	while changed:
		changed = false
		for deer: ResourceNodeEntity in deer_nodes:
			if threats.has(deer.entity_id):
				continue
			for other: ResourceNodeEntity in deer_nodes:
				if not threats.has(other.entity_id):
					continue
				var other_pos: Vector3 = other.global_position
				var deer_pos: Vector3 = deer.global_position
				var herd_dx: float = other_pos.x - deer_pos.x
				var herd_dz: float = other_pos.z - deer_pos.z
				var herd_limit: float = DeerBehavior.HERD_RADIUS
				if herd_dx * herd_dx + herd_dz * herd_dz <= herd_limit * herd_limit:
					threats[deer.entity_id] = threats[other.entity_id] as Dictionary
					changed = true
					break
	for deer: ResourceNodeEntity in deer_nodes:
		if threats.has(deer.entity_id):
			var threat: Dictionary = threats[deer.entity_id] as Dictionary
			deer.sense_threat(
				threat.get("position", Vector3.ZERO) as Vector3,
				int(threat.get("source_id", 0))
			)
		_deer_distressed_last[deer.entity_id] = deer.is_wild_distressed()


## Nearest living land unit within [constant DeerBehavior.ALERT_RADIUS] of
## [param from_pos] using the flattened unit buffers; preserves the original
## <= tie order (last tied unit wins) and writes results into _alert_* fields.
func _find_nearest_alert_unit(from_pos: Vector3) -> bool:
	var found: bool = false
	var best_pos: Vector3 = Vector3.ZERO
	var best_id: int = 0
	var alert_limit: float = DeerBehavior.ALERT_RADIUS + 0.0001
	var best_distance_sq: float = alert_limit * alert_limit
	if _world == null:
		_alert_found = false
		_alert_position = Vector3.ZERO
		_alert_source_id = 0
		return false
	var candidates: Array[SkirmishUnitEntity] = _world._unit_spacing.collect_land_units_in_rect(
		Rect2(
			from_pos.x - alert_limit, from_pos.z - alert_limit,
			alert_limit * 2.0, alert_limit * 2.0
		)
	)
	if _world._has_channeling_channels:
		# Spacing excludes channeling priests; fall back to the maintained list
		# so a nearby channeling unit still startles deer exactly as before.
		candidates = _world._unit_entities
	var best_index_in_order: int = -1
	for unit: SkirmishUnitEntity in candidates:
		if not is_instance_valid(unit) or not unit.is_alive() or unit.is_naval():
			continue
		var unit_pos: Vector3 = unit.global_position
		var dx: float = unit_pos.x - from_pos.x
		var dz: float = unit_pos.z - from_pos.z
		var distance_sq: float = dx * dx + dz * dz
		if distance_sq > best_distance_sq:
			continue
		var wins_tie: bool = distance_sq == best_distance_sq
		if distance_sq < best_distance_sq or (wins_tie and unit.entity_id > best_id):
			best_distance_sq = distance_sq
			best_pos = unit_pos
			best_id = unit.entity_id
			found = true
	_alert_found = found
	_alert_position = best_pos
	_alert_source_id = best_id
	return found


## Nearest living land unit within [constant DeerBehavior.ALERT_RADIUS] of
## [param from_pos], preserving the original <= tie order (last tied unit wins).
func _nearest_alert_unit(
	units: Array[SkirmishUnitEntity], from_pos: Vector3
) -> Dictionary:
	var found: bool = false
	var best_pos: Vector3 = Vector3.ZERO
	var best_id: int = 0
	var alert_limit: float = DeerBehavior.ALERT_RADIUS + 0.0001
	var best_distance_sq: float = alert_limit * alert_limit
	for unit: SkirmishUnitEntity in units:
		if not is_instance_valid(unit) or not unit.is_alive() or unit.is_naval():
			continue
		var unit_pos: Vector3 = unit.global_position
		var dx: float = unit_pos.x - from_pos.x
		var dz: float = unit_pos.z - from_pos.z
		var distance_sq: float = dx * dx + dz * dz
		if distance_sq <= best_distance_sq:
			best_distance_sq = distance_sq
			best_pos = unit_pos
			best_id = unit.entity_id
			found = true
	return {"found": found, "position": best_pos, "source_id": best_id}


## Livestock pass: mirrors carried sheep onto their carrier every tick and, on
## the 0.5 s ownership cadence, awards each live free sheep to the nearest
## active nation (with hysteresis; carried sheep stay with the carrier's side).
func _tick_livestock(delta: float, nodes: Array, units: Array) -> void:
	_sync_carried_livestock_nodes(units)
	_tick_livestock_movement(delta, nodes)
	_livestock_tick_accum += maxf(delta, 0.0)
	if _livestock_tick_accum + 0.000001 < LivestockRules.OWNERSHIP_TICK_INTERVAL:
		return
	_livestock_tick_accum = 0.0
	var player_ids: Array[int] = _livestock_player_ids()
	if player_ids.is_empty():
		return
	# Fast path: query the current spacing grid around each sheep (claim
	# radius + movement margin) instead of bucketing every unit on the map.
	# Naval / channeling units are not in the land spacing grid; fall back to
	# the full owned-position grid when either exists.
	var use_spacing_query: bool = (
		not _world._unit_spacing.has_naval_units()
		and not _world._has_channeling_channels
	)
	var owned_grids: Dictionary = {}
	if not use_spacing_query:
		for player_id: int in player_ids:
			owned_grids[player_id] = {}
		for owned_building: BuildingEntity in _world._building_entities:
			if owned_building == null or not is_instance_valid(owned_building):
				continue
			if owned_building.is_alive() and owned_grids.has(owned_building.owner_player_id):
				_grid_owned_position(
					owned_grids[owned_building.owner_player_id] as Dictionary,
					owned_building.global_position
				)
		for owned_unit: SkirmishUnitEntity in _world._unit_entities:
			if owned_unit == null or not is_instance_valid(owned_unit):
				continue
			if owned_unit.is_alive() and owned_grids.has(owned_unit.owner_player_id):
				_grid_owned_position(
					owned_grids[owned_unit.owner_player_id] as Dictionary,
					owned_unit.global_position
				)
	for raw_node: Variant in nodes:
		if not (raw_node is ResourceNodeEntity):
			continue
		var sheep: ResourceNodeEntity = raw_node as ResourceNodeEntity
		if not is_instance_valid(sheep) or _world._entities.get(sheep.entity_id) != sheep:
			continue
		if sheep.resource_kind != &"sheep" or sheep.get_stage() != ResourceNodeEntity.STAGE_ALIVE:
			continue
		if sheep.is_carried():
			var carrier: Node3D = sheep.get_carrier()
			if carrier is SkirmishUnitEntity:
				var carrier_unit: SkirmishUnitEntity = carrier as SkirmishUnitEntity
				if carrier_unit.is_alive() and carrier_unit.is_carrying_sheep():
					_apply_livestock_owner(sheep, carrier_unit.owner_player_id)
				else:
					_drop_carried_sheep(carrier_unit)
			continue
		if sheep.has_method("is_sheep_distressed") and sheep.is_sheep_distressed():
			continue
		if sheep.has_livestock_move_target():
			# Player-driven sheep keep their owner until the drive order ends.
			continue
		var distances: Dictionary = {}
		var sheep_pos: Vector3 = sheep.global_position
		if use_spacing_query:
			var claim_reach: float = LivestockRules.CLAIM_RADIUS
			var query_reach: float = claim_reach + 0.6
			var nearest_by_player: Dictionary = {}
			var candidates: Array[SkirmishUnitEntity] = (
				_world._unit_spacing.collect_land_units_in_rect(
					Rect2(
						sheep_pos.x - query_reach, sheep_pos.z - query_reach,
						query_reach * 2.0, query_reach * 2.0
					)
				)
			)
			for raw_candidate: Variant in candidates:
				if not (raw_candidate is SkirmishUnitEntity):
					continue
				var candidate_unit: SkirmishUnitEntity = raw_candidate as SkirmishUnitEntity
				if not is_instance_valid(candidate_unit):
					continue
				var candidate_state: UnitState = candidate_unit._state
				if candidate_state == null or not candidate_state._is_alive:
					continue
				var candidate_owner: int = candidate_unit.owner_player_id
				if not player_ids.has(candidate_owner):
					continue
				var candidate_pos: Vector3 = candidate_unit.global_position
				var cdx: float = candidate_pos.x - sheep_pos.x
				var cdz: float = candidate_pos.z - sheep_pos.z
				var candidate_distance: float = sqrt(cdx * cdx + cdz * cdz)
				if candidate_distance > claim_reach:
					continue
				var previous: Variant = nearest_by_player.get(candidate_owner)
				if previous == null or candidate_distance < float(previous):
					nearest_by_player[candidate_owner] = candidate_distance
			for owned_building: BuildingEntity in _world._building_entities:
				if owned_building == null or not is_instance_valid(owned_building):
					continue
				if not owned_building.is_alive() or not owned_building.is_constructed():
					continue
				var building_owner: int = owned_building.owner_player_id
				if not player_ids.has(building_owner):
					continue
				var building_pos: Vector3 = owned_building.global_position
				var bdx: float = building_pos.x - sheep_pos.x
				var bdz: float = building_pos.z - sheep_pos.z
				var building_distance: float = sqrt(bdx * bdx + bdz * bdz)
				if building_distance > claim_reach:
					continue
				var previous_b: Variant = nearest_by_player.get(building_owner)
				if previous_b == null or building_distance < float(previous_b):
					nearest_by_player[building_owner] = building_distance
			for player_id: int in player_ids:
				var nearest_value: Variant = nearest_by_player.get(player_id)
				if nearest_value != null:
					distances[player_id] = float(nearest_value)
		else:
			for player_id: int in player_ids:
				var nearest: float = _nearest_grid_distance(
					owned_grids[player_id] as Dictionary, sheep_pos
				)
				if is_finite(nearest):
					distances[player_id] = nearest
		var chosen: int = LivestockRules.choose_owner(sheep.get_owner_player_id(), distances)
		if chosen != sheep.get_owner_player_id():
			_apply_livestock_owner(sheep, chosen)


const _OWNED_GRID_CELL_SIZE: float = 16.0


func _grid_owned_position(grid: Dictionary, position: Vector3) -> void:
	var cell_x: int = floori(position.x / _OWNED_GRID_CELL_SIZE)
	var cell_z: int = floori(position.z / _OWNED_GRID_CELL_SIZE)
	var key: int = (cell_x & 0xffff) | ((cell_z & 0xffff) << 16)
	var bucket_variant: Variant = grid.get(key)
	var bucket: Array[Vector2]
	if bucket_variant is Array:
		bucket = bucket_variant as Array[Vector2]
	else:
		bucket = [] as Array[Vector2]
		grid[key] = bucket
	bucket.append(Vector2(position.x, position.z))


func _nearest_grid_distance(grid: Dictionary, from: Vector3) -> float:
	var nearest: float = INF
	var nearest_sq: float = INF
	for raw_key: Variant in grid.keys():
		var key: int = int(raw_key)
		var cell_x: int = (key & 0xffff)
		if cell_x >= 32768:
			cell_x -= 65536
		var cell_z: int = (key >> 16) & 0xffff
		if cell_z >= 32768:
			cell_z -= 65536
		var min_x: float = float(cell_x) * _OWNED_GRID_CELL_SIZE
		var max_x: float = min_x + _OWNED_GRID_CELL_SIZE
		var min_z: float = float(cell_z) * _OWNED_GRID_CELL_SIZE
		var max_z: float = min_z + _OWNED_GRID_CELL_SIZE
		var dx_min: float = 0.0
		if from.x < min_x:
			dx_min = min_x - from.x
		elif from.x > max_x:
			dx_min = from.x - max_x
		var dz_min: float = 0.0
		if from.z < min_z:
			dz_min = min_z - from.z
		elif from.z > max_z:
			dz_min = from.z - max_z
		if dx_min * dx_min + dz_min * dz_min > nearest_sq + 0.0001:
			continue
		var bucket: Array[Vector2] = grid[raw_key] as Array[Vector2]
		for point: Vector2 in bucket:
			var dx: float = from.x - point.x
			var dz: float = from.z - point.y
			var distance: float = Vector2(dx, dz).length()
			if distance < nearest:
				nearest = distance
				nearest_sq = nearest * nearest
	return nearest


## Steps every player-driven sheep, applies separation between moving sheep and
## clears orders on arrival or after a short fully-blocked stall. O(sheep with
## active orders); no-op when nobody is driving livestock.
func _tick_livestock_movement(delta: float, nodes: Array) -> void:
	var has_moving: bool = false
	for raw_probe: Variant in nodes:
		if raw_probe is ResourceNodeEntity:
			var probe: ResourceNodeEntity = raw_probe as ResourceNodeEntity
			if is_instance_valid(probe) and probe.has_livestock_move_target():
				has_moving = true
				break
	if not has_moving:
		return
	var moving: Array[ResourceNodeEntity] = []
	var walkable := func(x: float, z: float) -> bool:
		return (
			_world._is_resource_position_dry(x, z)
			and not _world.is_position_blocked_by_natural_obstacle(x, z, 0.3)
		)
	var ground: Callable = Callable(_world, "_ground_height_at")
	for raw_node: Variant in nodes:
		if not (raw_node is ResourceNodeEntity):
			continue
		var sheep: ResourceNodeEntity = raw_node as ResourceNodeEntity
		if not is_instance_valid(sheep) or not sheep.has_livestock_move_target():
			continue
		var before: Vector3 = sheep.global_position
		var arrived: bool = sheep.advance_livestock_move(
			delta, LivestockRules.MOVE_SPEED, walkable, ground
		)
		if arrived:
			_livestock_stall_time.erase(sheep.entity_id)
			sheep.clear_livestock_move_target()
			var landed: Vector3 = _world._clamp_to_bounds(sheep.global_position, SkirmishWorld.RESOURCE_BOUNDS_INSET)
			landed.y = _world._ground_height_at(landed.x, landed.z)
			sheep.global_position = landed
			sheep.set_home_position(landed)
			continue
		if before.distance_squared_to(sheep.global_position) <= 0.000001:
			var stall: float = float(_livestock_stall_time.get(sheep.entity_id, 0.0)) + maxf(delta, 0.0)
			_livestock_stall_time[sheep.entity_id] = stall
			if stall >= 0.75:
				_livestock_stall_time.erase(sheep.entity_id)
				sheep.clear_livestock_move_target()
				sheep.set_home_position(sheep.global_position)
				continue
		else:
			_livestock_stall_time.erase(sheep.entity_id)
		moving.append(sheep)
	# Simple pairwise separation keeps driven sheep from stacking on one spot.
	for first_index: int in range(moving.size()):
		var first: ResourceNodeEntity = moving[first_index]
		for second_index: int in range(first_index + 1, moving.size()):
			var second: ResourceNodeEntity = moving[second_index]
			var delta_x: float = second.global_position.x - first.global_position.x
			var delta_z: float = second.global_position.z - first.global_position.z
			var distance: float = sqrt(delta_x * delta_x + delta_z * delta_z)
			if distance >= LivestockRules.MOVE_SEPARATION:
				continue
			var push_dir := Vector2(1.0, 0.0)
			if distance > 0.0001:
				push_dir = Vector2(delta_x / distance, delta_z / distance)
			var overlap: float = (LivestockRules.MOVE_SEPARATION - distance) * 0.5
			for direction_sign: float in [-1.0, 1.0]:
				var target_sheep: ResourceNodeEntity = first if direction_sign < 0.0 else second
				var candidate_x: float = target_sheep.global_position.x + push_dir.x * overlap * direction_sign
				var candidate_z: float = target_sheep.global_position.z + push_dir.y * overlap * direction_sign
				if not bool(walkable.call(candidate_x, candidate_z)):
					continue
				target_sheep.global_position = Vector3(
					candidate_x, _world._ground_height_at(candidate_x, candidate_z), candidate_z
				)


## Sorted ids of every active player (multi-player safe: uses Agent M's
## get_active_player_ids() once present, else the configured economies).
func _livestock_player_ids() -> Array[int]:
	var result: Array[int] = []
	if has_method("get_active_player_ids"):
		var raw: Variant = call("get_active_player_ids")
		if raw is Array:
			for raw_id: Variant in raw as Array:
				var parsed: int = int(raw_id)
				if parsed > 0 and not result.has(parsed):
					result.append(parsed)
	if result.is_empty():
		for raw_key: Variant in _world._economies.keys():
			var parsed_key: int = int(raw_key)
			if parsed_key > 0 and not result.has(parsed_key):
				result.append(parsed_key)
	result.sort()
	return result


## Team-aware hostility (delegates to Agent M's is_hostile() when available).
func _livestock_is_hostile(first_player_id: int, second_player_id: int) -> bool:
	if first_player_id <= 0 or second_player_id <= 0:
		return false
	if has_method("is_hostile"):
		return bool(call("is_hostile", first_player_id, second_player_id))
	return first_player_id != second_player_id


## Planar distance from [param from] to the nearest alive building or unit
## owned by [param player_id]; -1.0 when that player owns nothing alive.
func _nearest_owned_livestock_distance(
	player_id: int, from: Vector3, _sheep_entity_id: int = 0
) -> float:
	var best: float = INF
	for building: BuildingEntity in _world._building_entities:
		if building == null or not is_instance_valid(building):
			continue
		if building.owner_player_id == player_id and building.is_alive():
			best = minf(best, _world._planar_distance_xz(from, building.global_position))
	for unit: SkirmishUnitEntity in _world._unit_entities:
		if unit == null or not is_instance_valid(unit):
			continue
		if unit.owner_player_id == player_id and unit.is_alive():
			best = minf(best, _world._planar_distance_xz(from, unit.global_position))
	return best if is_finite(best) else -1.0


func _livestock_owner_color(player_id: int) -> Color:
	for method_name: StringName in [&"get_player_team_color", &"get_player_color"]:
		if has_method(method_name):
			var raw: Variant = call(method_name, player_id)
			if raw is Color:
				return raw as Color
	return TeamColors.get_team_color(player_id)


func _livestock_owner_name(player_id: int) -> String:
	for method_name: StringName in [&"get_player_display_name", &"get_player_name"]:
		if has_method(method_name):
			var raw: Variant = call(method_name, player_id)
			if raw is String and not (raw as String).is_empty():
				return raw as String
	return "Player %d" % player_id


func _is_livestock_human_player(player_id: int) -> bool:
	if player_id <= 0:
		return false
	if has_method("is_ai_player"):
		return not bool(call("is_ai_player", player_id))
	return not (_world._ai_enabled and player_id == SkirmishWorld.ENEMY_ID)


## Applies an ownership change to [param sheep]: entity signal + tint, world
## signal, then optional claim feedback to the affected human players.
func _apply_livestock_owner(sheep: ResourceNodeEntity, new_owner: int) -> void:
	if sheep == null or not is_instance_valid(sheep):
		return
	var normalized: int = maxi(new_owner, 0)
	var previous: int = sheep.get_owner_player_id()
	if previous == normalized:
		return
	sheep.set_owner_player_id(normalized)
	if normalized > 0:
		var owner_color: Color = _livestock_owner_color(normalized)
		if not owner_color.is_equal_approx(TeamColors.get_team_color(normalized)):
			sheep.set_owner_color(owner_color)
	_world.livestock_owner_changed.emit(sheep.entity_id, previous, normalized)
	if _is_livestock_human_player(normalized):
		_world._emit_feedback(normalized, "Your nation claims a sheep.", false)
	if previous > 0 and _is_livestock_human_player(previous):
		_world._emit_feedback(
			previous, "A sheep was claimed by %s." % _livestock_owner_name(normalized), false
		)


func _is_sheep_targeted_for_carry(sheep_entity_id: int) -> bool:
	for unit: SkirmishUnitEntity in _world._unit_entities:
		if not is_instance_valid(unit):
			continue
		if (
			unit.is_alive()
			and unit.get_worker_task() == SkirmishUnitEntity.TASK_CARRY
			and unit.get_task_target_id() == sheep_entity_id
		):
			return true
	return false


## First eligible worker in input order wins ties (strict planar comparison).
func _nearest_unit_to_position(
	units: Array[SkirmishUnitEntity], from: Vector3
) -> SkirmishUnitEntity:
	var best: SkirmishUnitEntity = null
	var best_distance: float = INF
	for unit: SkirmishUnitEntity in units:
		if unit == null or not is_instance_valid(unit):
			continue
		var distance: float = _world._planar_distance_xz(unit.global_position, from)
		if distance < best_distance:
			best_distance = distance
			best = unit
	return best


func _tick_carry_task(unit: SkirmishUnitEntity, delta: float) -> void:
	if unit == null or not is_instance_valid(unit) or not unit.is_alive():
		return
	if unit.is_carrying_sheep():
		unit.order_stop()
		return
	var sheep: ResourceNodeEntity = _world.get_resource_node_by_id(unit.get_task_target_id())
	if (
		sheep == null or sheep.resource_kind != &"sheep" or not sheep.is_alive()
		or sheep.get_stage() != ResourceNodeEntity.STAGE_ALIVE or sheep.is_carried()
	):
		unit.order_stop()
		return
	var arrived: bool = false
	if unit.has_move_via():
		# Dry-land detour waypoint (lake/river); resume straight approach once done.
		if unit.advance_towards(unit.peek_move_via(), 0.15, delta):
			unit.pop_move_via()
		_world.snap_unit_to_ground(unit)
		if unit.has_move_via():
			return
		arrived = (
			_world._planar_distance_xz(unit.global_position, sheep.global_position)
			<= LivestockRules.CARRY_PICKUP_DISTANCE
		)
	else:
		arrived = unit.advance_towards(
			sheep.global_position, LivestockRules.CARRY_PICKUP_DISTANCE, delta
		)
		_world.snap_unit_to_ground(unit)
	if (
		not arrived
		and _world._planar_distance_xz(unit.global_position, sheep.global_position)
		> LivestockRules.CARRY_PICKUP_DISTANCE
	):
		return
	# Re-check the sheep: it may have died or been picked up during the walk.
	if (
		not sheep.is_alive() or sheep.get_stage() != ResourceNodeEntity.STAGE_ALIVE
		or sheep.is_carried()
	):
		unit.order_stop()
		return
	var owner_id: int = sheep.get_owner_player_id()
	sheep.set_carried_by(unit)
	unit.set_carried_sheep_id(sheep.entity_id)
	_carried_carriers[unit.entity_id] = true
	unit.order_stop()
	if owner_id == 0 or not _livestock_is_hostile(unit.owner_player_id, owner_id):
		_apply_livestock_owner(sheep, unit.owner_player_id)
	_sync_carried_sheep_node(sheep, unit)


## Mirrors every carried sheep to its carrier's transform and recovers stale
## links (dead/freed carrier, sheep already unlinked or turned carcass).
func _sync_carried_livestock_nodes(units: Array) -> void:
	if _carried_carriers.is_empty():
		return
	for raw_unit: Variant in units:
		if not (raw_unit is SkirmishUnitEntity):
			continue
		var carrier: SkirmishUnitEntity = raw_unit as SkirmishUnitEntity
		if not is_instance_valid(carrier):
			continue
		var carried_id: int = carrier.get_carried_sheep_id()
		if carried_id <= 0:
			continue
		var sheep: ResourceNodeEntity = _world.get_resource_node_by_id(carried_id)
		if (
			sheep == null or not is_instance_valid(sheep) or sheep.resource_kind != &"sheep"
			or sheep.get_stage() != ResourceNodeEntity.STAGE_ALIVE
			or not carrier.is_alive() or not carrier.is_carrying_sheep()
		):
			carrier.clear_carried_sheep()
			_carried_carriers.erase(carrier.entity_id)
			continue
		if not sheep.is_carried():
			_drop_carried_sheep(carrier)
			continue
		if sheep.get_carrier_entity_id() != carrier.entity_id:
			carrier.clear_carried_sheep()
			_carried_carriers.erase(carrier.entity_id)
			continue
		_sync_carried_sheep_node(sheep, carrier)


func _sync_carried_sheep_node(sheep: ResourceNodeEntity, carrier: SkirmishUnitEntity) -> void:
	if sheep == null or carrier == null:
		return
	if not is_instance_valid(sheep) or not is_instance_valid(carrier):
		return
	sheep.global_position = carrier.global_position
	sheep.rotation.y = carrier.global_rotation.y
	sheep.set_moving_this_tick(carrier.is_moving())


## Sets a carried sheep down just in front of [param unit] (clamped inside the
## playfield and onto dry land, else at the carrier's feet), re-homes it and
## claims it for the carrier when it was wild or hostile-owned.
func _drop_carried_sheep(unit: SkirmishUnitEntity) -> ResourceNodeEntity:
	if unit == null or not is_instance_valid(unit):
		return null
	_carried_carriers.erase(unit.entity_id)
	var carried_id: int = unit.get_carried_sheep_id()
	unit.clear_carried_sheep()
	if carried_id <= 0:
		return null
	var sheep: ResourceNodeEntity = _world.get_resource_node_by_id(carried_id)
	if sheep == null or not is_instance_valid(sheep):
		return null
	var carrier_pos: Vector3 = unit.global_position
	if not sheep.is_carried():
		# Already released (e.g. carcass): never reposition a dead animal.
		if sheep.resource_kind == &"sheep" and sheep.get_stage() == ResourceNodeEntity.STAGE_ALIVE:
			sheep.set_home_position(sheep.global_position)
		return sheep
	var drop_pos: Vector3 = LivestockRules.get_drop_position(
		carrier_pos, unit.global_rotation.y, LivestockRules.CARRY_DROP_DISTANCE
	)
	var bounds: Rect2 = _world.get_bounds()
	if bounds.size.x > 0.0 and bounds.size.y > 0.0:
		drop_pos = _world._clamp_to_bounds(drop_pos, SkirmishWorld.MOVE_BOUNDS_INSET)
	drop_pos.y = _world._ground_height_at(drop_pos.x, drop_pos.z)
	if not _world._is_resource_position_dry(drop_pos.x, drop_pos.z):
		drop_pos = Vector3(
			carrier_pos.x, _world._ground_height_at(carrier_pos.x, carrier_pos.z), carrier_pos.z
		)
	sheep.global_position = drop_pos
	sheep.clear_carried_by()
	sheep.set_home_position(drop_pos)
	var owner_id: int = sheep.get_owner_player_id()
	if owner_id == 0 or _livestock_is_hostile(unit.owner_player_id, owner_id):
		_apply_livestock_owner(sheep, unit.owner_player_id)
	return sheep


func _drop_all_carried_sheep() -> void:
	for unit: SkirmishUnitEntity in _world._unit_entities:
		if is_instance_valid(unit) and unit.get_carried_sheep_id() > 0:
			_drop_carried_sheep(unit)
