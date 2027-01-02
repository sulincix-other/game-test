class_name World3TickService
extends RefCounted
## Extracted behavior module for [SkirmishWorld] (tick_service).
## Owns no state; all authoritative state stays on the world facade.

var _world: SkirmishWorld = null
## Reused tower candidate query buffer (no per-tower array allocations).
var _tower_candidate_buffer: Array[SkirmishUnitEntity] = []
var _tower_hostile_cache: Dictionary = {}


func configure(world: SkirmishWorld) -> void:
	_world = world


## Reuses the world's shared per-tick building scratch buffer.
func _snapshot_buildings() -> Array[BuildingEntity]:
	var buildings: Array[BuildingEntity] = _world._tick_building_buffer
	buildings.clear()
	buildings.append_array(_world._building_entities)
	return buildings


func _tick_realm_collapse() -> void:
	if _world._collapse_deadlines.is_empty():
		return
	var due: Array[int] = []
	for raw_id: Variant in _world._collapse_deadlines.keys():
		var player_id: int = int(raw_id)
		if _world.is_player_eliminated(player_id):
			_world._collapse_deadlines.erase(raw_id)
			continue
		if CollapseRules.has_collapsed(
			float(_world._collapse_deadlines[raw_id]), _world._world_sim_time
		):
			due.append(player_id)
	for player_id: int in due:
		_world._collapse_deadlines.erase(player_id)
		_world._collapse_player(player_id)


func _tick_research(delta: float) -> void:
	if _world._technology_service == null:
		return
	# Nation research_speed_multiplier scales each player's research progress.
	# Active research only ticks while its host building stands for that player;
	# without the host the timer pauses (no refund or loss) and resumes later.
	for player_id: int in _world._active_player_ids:
		var active_tech: StringName = _world._technology_service.get_active_research(player_id)
		if active_tech == &"":
			continue
		var host_building_id: StringName = _world.get_technology_host_building_id(active_tech)
		if not _world._has_completed_building(player_id, host_building_id):
			continue
		_world._technology_service.advance_player(player_id, delta * _world.get_nation_research_speed_multiplier(player_id))


func _tick_age_advance(delta: float) -> void:
	if _world._age_service == null:
		return
	# Age advance only ticks while the next age's host building stands for that
	# player; without it the timer pauses and resumes when the host is rebuilt.
	for player_id: int in _world._active_player_ids:
		if not _world._age_service.is_advancing(player_id):
			continue
		var host_building_id: StringName = _world.get_age_host_building_id(player_id)
		if not _world._has_completed_building(player_id, host_building_id):
			continue
		_world._age_service.advance_player(player_id, delta * _world.get_nation_research_speed_multiplier(player_id))


func _tick_production(delta: float) -> void:
	var buildings: Array[BuildingEntity] = _snapshot_buildings()
	for building: BuildingEntity in buildings:
		if not is_instance_valid(building) or not building.is_alive() or not building.is_constructed():
			continue
		if building.is_upgrading():
			continue
		if not _world._production_service.has_active_queue(building.entity_id):
			continue
		var was_drill: bool = _world._production_service.is_front_drill(building.entity_id)
		var unit_id: StringName = _world._production_service.advance(building.entity_id, delta)
		if unit_id == &"" or not building.is_alive():
			continue
		var definition: UnitDefinition = _world.get_unit_definition(unit_id)
		if definition == null:
			continue
		var spawn_position: Vector3 = _world._find_spawn_position(building)
		if definition.is_naval():
			spawn_position = _world._find_naval_spawn_near_building(building)
			if spawn_position == Vector3.INF:
				var refund_inventory: ResourceInventory = _world._economies.get(building.owner_player_id) as ResourceInventory
				if refund_inventory != null:
					refund_inventory.refund_cost(_world.get_unit_cost(building.owner_player_id, unit_id))
				_world._emit_feedback(building.owner_player_id, "No space on water near the Dock.", true)
				continue
		var unit: SkirmishUnitEntity = _world._spawn_unit(building.owner_player_id, unit_id, spawn_position)
		if unit == null:
			continue
		# Newly produced units walk to the building's rally point when one is set.
		_world._apply_rally_point_to_unit(unit, building)
		_world._emit_population_changed(building.owner_player_id)
		_world.unit_trained.emit(unit)
		if was_drill:
			_world._emit_feedback(building.owner_player_id, "Drill complete: %s." % definition.display_name, false)
		else:
			_world._emit_feedback(building.owner_player_id, "%s trained." % definition.display_name, false)
		if not _world._is_match_live():
			return


func _tick_upgrades(delta: float) -> void:
	var buildings: Array[BuildingEntity] = _snapshot_buildings()
	for building: BuildingEntity in buildings:
		if not is_instance_valid(building) or not building.is_alive():
			continue
		if not building.is_upgrading():
			continue
		var target: BuildingDefinition = building.get_upgrade_target_definition()
		var source_def: BuildingDefinition = building.definition
		if target == null:
			continue
		var upgrade_time: float = BuildingUpgradeRules.get_upgrade_time(
			source_def, target, target.building_id
		)
		if upgrade_time <= 0.0:
			continue
		if not building.advance_upgrade(delta / upgrade_time):
			continue
		if not building.is_alive():
			continue
		var previous_id: StringName = building.definition.building_id if building.definition != null else &""
		var new_id: StringName = target.building_id
		var pair_raw: Variant = _world._wall_gate_pairs.get(building.entity_id)
		if pair_raw is Dictionary:
			var paired: BuildingEntity = _world.get_building_by_id(
				int((pair_raw as Dictionary).get("neighbor_id", 0))
			)
			if paired == null or not is_instance_valid(paired) or not paired.is_alive():
				_cancel_upgrade_with_refund(
					building, source_def, target, "Wall gate upgrade canceled: paired wall is gone."
				)
				continue
		var footprint_changed: bool = (
			not (pair_raw is Dictionary) and source_def != null
			and not target.footprint.is_equal_approx(source_def.footprint)
		)
		if footprint_changed and _world._world3_build_production.validate_upgrade_footprint(building, target) != &"":
			_cancel_upgrade_with_refund(
				building, source_def, target,
				"%s upgrade canceled: the larger footprint is blocked." % target.display_name
			)
			continue
		var target_stats: Dictionary = _world._resolve_building_stats_for(building.owner_player_id, target)
		if not building.complete_upgrade(target_stats):
			continue
		if pair_raw is Dictionary:
			_world._wall_gate_upgrade.complete_wall_gate_pair(
				building, pair_raw as Dictionary
			)
		elif footprint_changed:
			_reanchor_converted_building(building)
		_world._invalidate_passive_income()
		_world._upgrade_paid_costs.erase(building.entity_id)
		# A breached wall that converts into a fresh gate/tower/next tier is
		# repaired to full health, so clear its breach marker.
		if _world._wall_breach_states.has(building.entity_id):
			_world._wall_breach_states.erase(building.entity_id)
			building.set_meta(&"wall_breached", false)
			building.set_meta(&"wall_breach_visual", &"")
		_world._initialize_gate_state(building)
		var blocking_changed: bool = (
			source_def == null or target == null
			or source_def.blocks_movement != target.blocks_movement
			or source_def.is_gate != target.is_gate
			or source_def.is_bridge != target.is_bridge
			or source_def.is_ditch != target.is_ditch
		)
		if footprint_changed or blocking_changed or pair_raw is Dictionary:
			_world._invalidate_routes()
		_world._visibility.mark_dirty()
		_world._push_units_out_of_completed_wall(building)
		_world._emit_population_changed(building.owner_player_id)
		_world.building_upgraded.emit(building, previous_id, new_id)
		_world._emit_feedback(building.owner_player_id, "%s completed." % building.get_display_name(), false)
		if not _world._is_match_live():
			return


## Cancels an in-progress upgrade and refunds exactly what was charged.
func _cancel_upgrade_with_refund(
	building: BuildingEntity, source_def: BuildingDefinition, target: BuildingDefinition, message: String
) -> void:
	var refund_raw: Variant = _world._upgrade_paid_costs.get(building.entity_id)
	var refund: Dictionary = (
		_world._cost_snapshot(refund_raw as Dictionary)
		if refund_raw is Dictionary and not (refund_raw as Dictionary).is_empty()
		else _world._cost_snapshot(BuildingUpgradeRules.get_upgrade_cost(
			source_def, target, target.building_id
		))
	)
	_world._upgrade_paid_costs.erase(building.entity_id)
	_world._wall_gate_pairs.erase(building.entity_id)
	building.cancel_upgrade()
	var refund_inventory: ResourceInventory = _world._economies.get(building.owner_player_id) as ResourceInventory
	if refund_inventory != null and not refund.is_empty():
		refund_inventory.refund_cost(refund)
	_world._emit_feedback(building.owner_player_id, message, true)


## Re-seats a converted building whose footprint changed on the terrain.
func _reanchor_converted_building(building: BuildingEntity) -> void:
	var position: Vector3 = building.position
	var yaw: float = building.get_yaw()
	var anchor_y: float = _world._building_anchor_y(building.definition, position, yaw)
	building.foundation_skirt_depth = _world._foundation_skirt_depth_for(
		building.definition, position, yaw, anchor_y
	)
	building.position = Vector3(building.position.x, anchor_y, building.position.z)


func _tick_income(delta: float) -> void:
	if delta <= 0.0:
		return
	var trade_rates: Array[float] = []
	for player_id: int in _world._active_player_ids:
		var breakdown: Dictionary = _world._get_passive_income_breakdown_cached(player_id)
		# Reuse this breakdown for the trade pass below instead of recomputing
		# every player's snapshots a second time (8p ~4.5 ms/tick saved).
		trade_rates.append(float(breakdown.get("trade_gold_per_second", 0.0)))
		_bank_rate_income(
			_world._income_accumulators, player_id, ResourceInventory.GOLD,
			float(breakdown.get("gold_per_second", 0.0)), delta, false
		)
		_bank_rate_income(
			_world._food_income_accumulators, player_id, ResourceInventory.FOOD,
			float(breakdown.get("food_per_second", 0.0)), delta, false
		)
	for index: int in range(_world._active_player_ids.size()):
		var trade_rate: float = trade_rates[index]
		if trade_rate <= 0.0:
			continue
		_bank_rate_income(
			_world._unit_gold_income_accumulators, _world._active_player_ids[index],
			ResourceInventory.GOLD, trade_rate, delta, true
		)


## Banks a continuous resource rate into [param accumulators] once a whole
## unit is earned. Originals emit gold_changed only for the trade accumulator.
func _bank_rate_income(
	accumulators: Dictionary, player_id: int, kind: StringName,
	rate: float, delta: float, emit_gold_signal: bool
) -> void:
	if rate <= 0.0:
		return
	var total: float = float(accumulators.get(player_id, 0.0)) + rate * delta
	var whole: int = int(floor(total))
	if whole <= 0:
		accumulators[player_id] = total
		return
	accumulators[player_id] = total - float(whole)
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	if inventory == null:
		return
	inventory.add(kind, whole)
	_world._record_resources_gathered(player_id, kind, whole)
	if emit_gold_signal:
		_world.gold_changed.emit(player_id, inventory.get_amount(ResourceInventory.GOLD))


func _tick_fields(delta: float) -> void:
	if delta <= 0.0:
		return
	var buildings: Array[BuildingEntity] = _snapshot_buildings()
	for building: BuildingEntity in buildings:
		if not is_instance_valid(building) or not building.is_alive() or not building.is_constructed():
			continue
		if not building.is_field():
			continue
		var field_state: FieldState = building.get_field_state()
		if field_state == null:
			continue
		if field_state.is_depleted():
			_try_start_field_renew(building, field_state)
			continue
		if not field_state.is_renewing():
			continue
		if not field_state.advance(delta):
			continue
		building.apply_field_visual(field_state.get_state())
		_world._field_depletion_notified.erase(building.entity_id)
		_world.field_renewed.emit(building)
		EventBus.publish(&"field_renewed", {
			"building_id": building.definition.building_id,
			"entity_id": building.entity_id,
			"player_id": building.owner_player_id,
			"position": _world._ground_position(building.position),
			"remaining": field_state.get_remaining(),
			"capacity": field_state.get_capacity(),
		})
		_world._emit_feedback(building.owner_player_id, "%s renewed: %d food ready." % [
			building.get_display_name(), field_state.get_remaining(),
		], false)


func _try_start_field_renew(building: BuildingEntity, field_state: FieldState) -> bool:
	if building == null or field_state == null or not field_state.is_depleted():
		return false
	var player_id: int = building.owner_player_id
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	var cost: int = field_state.get_renew_wood_cost()
	if inventory == null or cost <= 0 or not inventory.can_afford_cost({"wood": cost}):
		return false
	if not inventory.spend_cost({"wood": cost}):
		return false
	if not field_state.begin_renew():
		inventory.refund_cost({"wood": cost})
		return false
	building.apply_field_visual(field_state.get_state())
	_world.field_renew_started.emit(building, cost)
	EventBus.publish(&"field_renew_started", {
		"building_id": building.definition.building_id,
		"entity_id": building.entity_id,
		"player_id": player_id,
		"position": _world._ground_position(building.position),
		"wood_spent": cost,
	})
	_world._emit_feedback(player_id, "Spent %d wood to replant the %s." % [cost, building.get_display_name()], false)
	return true


func _tick_trade_income(delta: float) -> void:
	for player_id: int in _world._active_player_ids:
		var trade_rate: float = _world.get_player_trade_gold_per_second(player_id)
		if trade_rate <= 0.0:
			continue
		_bank_rate_income(
			_world._unit_gold_income_accumulators, player_id,
			ResourceInventory.GOLD, trade_rate, delta, true
		)


func _flush_income(player_id: int) -> void:
	_flush_fractional_income(_world._income_accumulators, player_id, ResourceInventory.GOLD, false)
	_flush_fractional_income(_world._food_income_accumulators, player_id, ResourceInventory.FOOD, false)
	_flush_fractional_income(_world._unit_gold_income_accumulators, player_id, ResourceInventory.GOLD, true)


## Banks any whole units pending in one fractional accumulator (shared by
## regular income and trade income; trade gold notifies gold_changed).
func _flush_fractional_income(
	accumulators: Dictionary, player_id: int, kind: StringName, emit_gold_signal: bool
) -> void:
	var total: float = float(accumulators.get(player_id, 0.0))
	if total < 1.0:
		return
	var whole: int = int(floor(total))
	accumulators[player_id] = total - float(whole)
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	if inventory == null:
		return
	inventory.add(kind, whole)
	_world._record_resources_gathered(player_id, kind, whole)
	if emit_gold_signal:
		_world.gold_changed.emit(player_id, inventory.get_amount(ResourceInventory.GOLD))


func _tick_towers(delta: float) -> void:
	for key: Variant in _world._tower_cooldowns:
		_world._tower_cooldowns[key] = maxf(float(_world._tower_cooldowns[key]) - delta, 0.0)
	var buildings: Array[BuildingEntity] = _snapshot_buildings()
	_tower_hostile_cache.clear()
	var has_naval_scan: bool = _world._unit_spacing.has_naval_units()
	for building: BuildingEntity in buildings:
		if not is_instance_valid(building) or not building.is_alive() or not building.is_constructed():
			continue
		if building.is_upgrading():
			continue
		var definition: BuildingDefinition = building.definition
		if definition == null or building.get_attack_damage() <= 0.0 or definition.attack_range <= 0.0:
			continue
		var cooldown: float = float(_world._tower_cooldowns.get(building.entity_id, 0.0))
		if cooldown > 0.0:
			continue
		var target: SkirmishUnitEntity = _find_nearest_hostile_unit_cached(
			building.owner_player_id, building.position, definition.attack_range, has_naval_scan
		)
		if target == null:
			continue
		_world._tower_cooldowns[building.entity_id] = definition.attack_interval
		_world._apply_damage_to_entity(target, building.get_attack_damage(), building)
		if not _world._is_match_live():
			return


func _tick_healing(delta: float) -> void:
	var buildings: Array[BuildingEntity] = _snapshot_buildings()
	for building: BuildingEntity in buildings:
		if not is_instance_valid(building) or not building.is_alive() or not building.is_constructed():
			continue
		var definition: BuildingDefinition = building.definition
		if definition == null or definition.heal_per_second <= 0.0:
			continue
		var amount: float = definition.heal_per_second * delta
		var owner_id: int = building.owner_player_id
		for unit: SkirmishUnitEntity in _world._unit_entities:
			if (
				not is_instance_valid(unit) or not unit.is_alive()
				or unit.owner_player_id != owner_id
			):
				continue
			if _world._planar_distance_xz(unit.position, building.position) > SkirmishWorld.HEAL_RADIUS:
				continue
			if unit.get_health() < unit.get_max_health():
				unit.get_state().heal(amount)


## Tower-tick variant: caches sorted hostile ids per owner for the tick and
## reuses the spacing query scratch buffer instead of allocating arrays.
func _find_nearest_hostile_unit_cached(
	player_id: int, from: Vector3, max_range: float, has_naval_scan: bool
) -> SkirmishUnitEntity:
	var hostile_variant: Variant = _tower_hostile_cache.get(player_id)
	var hostile_ids: Array[int]
	if hostile_variant is Array[int]:
		hostile_ids = hostile_variant as Array[int]
	else:
		hostile_ids = _world.get_hostile_player_ids(player_id)
		_tower_hostile_cache[player_id] = hostile_ids
	var best: SkirmishUnitEntity = null
	var best_distance: float = max_range + 0.0001
	var search_rect: Rect2 = Rect2(
		from.x - max_range, from.z - max_range, max_range * 2.0, max_range * 2.0
	)
	var candidates: Array[SkirmishUnitEntity] = _tower_candidate_buffer
	SkirmishSpacingRectQuery.collect(_world._unit_spacing, search_rect, candidates)
	for raw_candidate: SkirmishUnitEntity in candidates:
		if not is_instance_valid(raw_candidate) or not raw_candidate.is_alive():
			continue
		var candidate_owner: int = raw_candidate.owner_player_id
		if candidate_owner <= 0 or not hostile_ids.has(candidate_owner):
			continue
		var unit_pos: Vector3 = raw_candidate.position
		var dx: float = unit_pos.x - from.x
		var dz: float = unit_pos.z - from.z
		if absf(dx) > best_distance or absf(dz) > best_distance:
			continue
		var distance: float = sqrt(dx * dx + dz * dz)
		if distance <= best_distance:
			best_distance = distance
			best = raw_candidate
	if not has_naval_scan:
		return best
	for hostile_id: int in hostile_ids:
		for raw_unit: SkirmishUnitEntity in _world._unit_entities:
			if not raw_unit.is_naval() or raw_unit.owner_player_id != hostile_id:
				continue
			if not is_instance_valid(raw_unit) or not raw_unit.is_alive():
				continue
			var unit_pos2: Vector3 = raw_unit.position
			var dx2: float = unit_pos2.x - from.x
			var dz2: float = unit_pos2.z - from.z
			if absf(dx2) > best_distance or absf(dz2) > best_distance:
				continue
			var distance2: float = sqrt(dx2 * dx2 + dz2 * dz2)
			if distance2 <= best_distance:
				best_distance = distance2
				best = raw_unit
	return best


func _find_nearest_hostile_unit(
	player_id: int, from: Vector3, max_range: float, units_by_owner: Dictionary = {},
	owner_bounds: Dictionary = {}
) -> SkirmishUnitEntity:
	var best: SkirmishUnitEntity = null
	var best_distance: float = max_range + 0.0001
	var hostile_ids: Array[int] = _world.get_hostile_player_ids(player_id)
	if units_by_owner.is_empty():
		# Nearby land candidates come from the spacing spatial hash; ships (if
		# any) fall back to the maintained unit scan below.
		var search_rect: Rect2 = Rect2(
			from.x - max_range, from.z - max_range, max_range * 2.0, max_range * 2.0
		)
		for raw_candidate: SkirmishUnitEntity in _world._unit_spacing.collect_land_units_in_rect(search_rect):
			if not is_instance_valid(raw_candidate) or not raw_candidate.is_alive():
				continue
			var candidate_owner: int = raw_candidate.owner_player_id
			if candidate_owner <= 0 or not hostile_ids.has(candidate_owner):
				continue
			var unit_pos: Vector3 = raw_candidate.position
			var dx: float = unit_pos.x - from.x
			var dz: float = unit_pos.z - from.z
			if absf(dx) > best_distance or absf(dz) > best_distance:
				continue
			var distance: float = sqrt(dx * dx + dz * dz)
			if distance <= best_distance:
				best_distance = distance
				best = raw_candidate
		if not _world._unit_spacing.has_naval_units():
			return best
		# Include ships near the tower using the original ordered unit scan.
		for hostile_id: int in hostile_ids:
			for raw_unit: SkirmishUnitEntity in _world._unit_entities:
				if not raw_unit.is_naval() or raw_unit.owner_player_id != hostile_id:
					continue
				if not is_instance_valid(raw_unit) or not raw_unit.is_alive():
					continue
				var unit_pos2: Vector3 = raw_unit.position
				var dx2: float = unit_pos2.x - from.x
				var dz2: float = unit_pos2.z - from.z
				if absf(dx2) > best_distance or absf(dz2) > best_distance:
					continue
				var distance2: float = sqrt(dx2 * dx2 + dz2 * dz2)
				if distance2 <= best_distance:
					best_distance = distance2
					best = raw_unit
		return best
	for hostile_id: int in hostile_ids:
		var hostile_units: Array
		if units_by_owner.has(hostile_id):
			hostile_units = units_by_owner[hostile_id] as Array
		else:
			hostile_units = _world.get_units(hostile_id) as Array
		for raw_unit: Variant in hostile_units:
			var unit: SkirmishUnitEntity = raw_unit as SkirmishUnitEntity
			if not is_instance_valid(unit) or not unit.is_alive():
				continue
			var distance: float = _world._planar_distance_xz(unit.position, from)
			if distance <= best_distance:
				best_distance = distance
				best = unit
	return best
