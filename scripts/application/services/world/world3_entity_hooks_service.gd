class_name World3EntityHooksService
extends RefCounted
## Extracted behavior module for [SkirmishWorld] (entity_hooks_service).
## Owns no state; all authoritative state stays on the world facade.

## Reused calm-boar prefilter buffer (no per-boar array allocation).
var _boar_candidate_buffer: Array[SkirmishUnitEntity] = []
var _boar_melee_buffer: Array[SkirmishUnitEntity] = []

var _world: SkirmishWorld = null
var _resource_index: World3ResourceIndex = World3ResourceIndex.new()
## Deterministic parity counter for staggered ambient wildlife updates.
var _resource_ambient_parity: int = 0


func configure(world: SkirmishWorld) -> void:
	_world = world
	_resource_index.configure(world)


var _boar_unit_grid: Dictionary = {}
var _boar_unit_grid_cells: Array[int] = []
var _boar_index_scratch: Array[int] = []
var _boar_subset_scratch: Array = []
var _empty_unit_list: Array[SkirmishUnitEntity] = []
var _dynamic_node_buffer: Array[ResourceNodeEntity] = []


func _build_boar_unit_grid(units: Array[SkirmishUnitEntity]) -> void:
	for raw_key: Variant in _boar_unit_grid_cells:
		(_boar_unit_grid[raw_key] as Array[int]).clear()
	_boar_unit_grid_cells.clear()
	_boar_unit_grid.clear()
	for index: int in range(units.size()):
		var unit: SkirmishUnitEntity = units[index]
		var pos: Vector3 = unit.position
		var cell_x: int = floori(pos.x / 4.0)
		var cell_z: int = floori(pos.z / 4.0)
		var key: int = (cell_x & 0xffff) | ((cell_z & 0xffff) << 16)
		var bucket_variant: Variant = _boar_unit_grid.get(key)
		var bucket: Array[int]
		if bucket_variant is Array:
			bucket = bucket_variant as Array[int]
		else:
			bucket = [] as Array[int]
			_boar_unit_grid[key] = bucket
		if bucket.is_empty():
			_boar_unit_grid_cells.append(key)
		bucket.append(index)


## Returns a superset of the units within the calm-boar melee prefilter reach
## in original unit order (behavior re-filters with its exact predicate).
func _boar_prefilter_candidates(
	units: Array[SkirmishUnitEntity], boar_position: Vector3, reach: float
) -> Array:
	_boar_index_scratch.clear()
	var min_cell_x: int = floori((boar_position.x - reach) / 4.0)
	var max_cell_x: int = floori((boar_position.x + reach) / 4.0)
	var min_cell_z: int = floori((boar_position.z - reach) / 4.0)
	var max_cell_z: int = floori((boar_position.z + reach) / 4.0)
	for cell_z: int in range(min_cell_z, max_cell_z + 1):
		var row_key: int = (cell_z & 0xffff) << 16
		for cell_x: int in range(min_cell_x, max_cell_x + 1):
			var bucket_variant: Variant = _boar_unit_grid.get(row_key | (cell_x & 0xffff))
			if bucket_variant is Array:
				for unit_index: int in (bucket_variant as Array[int]):
					_boar_index_scratch.append(unit_index)
	_boar_index_scratch.sort()
	var subset: Array = _boar_subset_scratch
	subset.clear()
	for unit_index: int in _boar_index_scratch:
		subset.append(units[unit_index])
	return subset


func rebuild_resource_index() -> void:
	_resource_index.rebuild()


func on_resource_node_registered(node: ResourceNodeEntity) -> void:
	_resource_index.on_resource_node_registered(node)


func on_resource_node_unregistered(node: ResourceNodeEntity) -> void:
	_resource_index.on_resource_node_unregistered(node)


func on_resource_node_reclassified(node: ResourceNodeEntity, old_kind: StringName) -> void:
	_resource_index.on_resource_node_reclassified(node, old_kind)


func on_resource_node_state_changed(node: ResourceNodeEntity) -> void:
	_resource_index.on_resource_node_state_changed(node)


func get_alive_resource_nodes() -> Array[ResourceNodeEntity]:
	return _resource_index.get_alive_resource_nodes()


func get_resource_nodes_by_category(category: StringName) -> Array[ResourceNodeEntity]:
	return _resource_index.get_resource_nodes_by_category(category)


func collect_resource_nodes_in_rect(
	rect: Rect2, out_nodes: Array[ResourceNodeEntity], include_saplings: bool = false
) -> void:
	_resource_index.collect_resource_nodes_in_rect(rect, out_nodes, include_saplings)


func get_boar_resource_nodes() -> Array[ResourceNodeEntity]:
	return _resource_index.get_boar_resource_nodes()


func _tick_resource_nodes(delta: float) -> void:
	if _world._resource_node_entities.is_empty():
		_resource_index.ensure_ready()
		return
	var animal_nodes: Array[ResourceNodeEntity] = _resource_index.get_animal_nodes()
	var sheep_nodes: Array[ResourceNodeEntity] = _resource_index.get_sheep_nodes()
	var deer_nodes: Array[ResourceNodeEntity] = _resource_index.get_deer_nodes()
	var boar_nodes: Array[ResourceNodeEntity] = _resource_index.get_boar_nodes()
	var sapling_nodes: Array[ResourceNodeEntity] = _resource_index.get_sapling_nodes()
	var berry_nodes: Array[ResourceNodeEntity] = _resource_index.get_berry_nodes()
	var has_distressed_sheep: bool = false
	for sheep_probe: ResourceNodeEntity in sheep_nodes:
		if sheep_probe.is_sheep_distressed():
			has_distressed_sheep = true
			break
	var has_calm_boar: bool = false
	var has_enraged_boar: bool = false
	for boar_probe: ResourceNodeEntity in boar_nodes:
		if boar_probe.is_boar_enraged():
			has_enraged_boar = true
		else:
			has_calm_boar = true
	var units: Array[SkirmishUnitEntity] = _empty_unit_list
	var need_units: bool = (
		has_distressed_sheep or has_enraged_boar
		or (not sheep_nodes.is_empty() and _world._wildlife.requires_unit_list(delta))
	)
	if need_units:
		var units_buffer: Array[SkirmishUnitEntity] = _world._tick_resource_unit_buffer
		units_buffer.clear()
		for unit_entity: SkirmishUnitEntity in _world._unit_entities:
			if is_instance_valid(unit_entity) and unit_entity.is_alive():
				units_buffer.append(unit_entity)
		units = units_buffer
	var map_context: Dictionary = _world._resource_map_context
	if map_context.is_empty():
		_world._rebuild_resource_map_context()
		map_context = _world._resource_map_context
	var has_unit_bounds: bool = _world._unit_spacing.has_unit_bounds()
	var unit_bounds: Rect2 = (
		_world._unit_spacing.get_all_bounds() if has_unit_bounds else Rect2()
	)
	_resource_ambient_parity ^= 1
	var ambient_parity: int = _resource_ambient_parity
	# Ambient wildlife is presentation-light and deterministic: each group
	# updates every second fixed tick with doubled delta, halving per-tick CPU
	# while preserving real-time speeds and deterministic outcomes per tick.
	var ambient_delta: float = delta * 2.0
	for node: ResourceNodeEntity in sapling_nodes:
		if is_instance_valid(node) and node.advance_sapling_growth(delta):
			_mature_sapling_node(node)
	if ambient_parity == 0:
		_world._startle_deer_herds(animal_nodes, units, unit_bounds, has_unit_bounds)
		for node: ResourceNodeEntity in sheep_nodes:
			if not is_instance_valid(node):
				continue
			node.advance_behavior(
				ambient_delta, units if has_distressed_sheep else _empty_unit_list,
				map_context, false
			)
			if node._kill_event_pending:
				handle_game_killed(node, false, 0)
	else:
		for node: ResourceNodeEntity in deer_nodes:
			if not is_instance_valid(node):
				continue
			node.advance_behavior(ambient_delta, _empty_unit_list, map_context, true)
			if node._kill_event_pending:
				handle_game_killed(node, false, 0)
		var boar_reach: float = AnimalBehaviorBridge.boar_prefilter_reach(ambient_delta) if has_calm_boar else 0.0
		for node: ResourceNodeEntity in boar_nodes:
			if not is_instance_valid(node):
				continue
			var boar_units: Array = _empty_unit_list
			if node.is_boar_enraged():
				boar_units = units
			elif has_calm_boar:
				var boar_pos: Vector3 = node.position
				var boar_candidates: Array[SkirmishUnitEntity] = _boar_candidate_buffer
				SkirmishSpacingRectQuery.collect(
					_world._unit_spacing,
					Rect2(
						boar_pos.x - boar_reach, boar_pos.z - boar_reach,
						boar_reach * 2.0, boar_reach * 2.0
					),
					boar_candidates
				)
				if boar_candidates.size() > 1:
					_sort_units_by_entity_id(boar_candidates)
				boar_units = boar_candidates
			node.advance_behavior(ambient_delta, boar_units, map_context, false)
			if node._kill_event_pending:
				handle_game_killed(node, false, 0)
	for node: ResourceNodeEntity in berry_nodes:
		if not is_instance_valid(node):
			continue
		if node.get_stage() == ResourceNodeEntity.STAGE_REGROWING:
			node.advance_behavior(ambient_delta if ambient_parity == 0 else 0.0, _empty_unit_list, map_context)
		if node.consume_regrow_event():
			_on_berry_bush_regrown(node)
	_world._tick_livestock(delta, sheep_nodes, units)


## In-place insertion sort by entity id (avoids per-tick SortCustom lambda
## allocations for the handful of nearby calm-boar candidates).
func _sort_units_by_entity_id(items: Array[SkirmishUnitEntity]) -> void:
	var index: int = 1
	var count: int = items.size()
	while index < count:
		var current: SkirmishUnitEntity = items[index]
		var current_id: int = current.entity_id
		var cursor: int = index - 1
		while cursor >= 0 and items[cursor].entity_id > current_id:
			items[cursor + 1] = items[cursor]
			cursor -= 1
		items[cursor + 1] = current
		index += 1


func _is_resource_position_dry(x: float, z: float) -> bool:
	return _world._navigation.is_position_dry_for_resource(x, z)


func _mature_sapling_node(node: ResourceNodeEntity) -> void:
	if node == null or not is_instance_valid(node) or _world._entities.get(node.entity_id) != node:
		return
	if not node.mature_sapling():
		return
	_world.notify_resource_node_reclassified(node, &"sapling")
	var owner_id: int = node.get_owner_player_id()
	var planter_id: int = int(_world._sapling_planters.get(node.entity_id, 0))
	_world._sapling_planters.erase(node.entity_id)
	var variant: StringName = node.get_variant()
	var ground_pos: Vector3 = _ground_position(node.position)
	var blocking_radius: float = node.get_blocking_radius()
	_world._sync_natural_obstacle_node(node)
	_push_units_out_of_obstacle(ground_pos.x, ground_pos.z, blocking_radius)
	if planter_id > 0:
		_world._emit_feedback(planter_id, TreePlantingRules.get_matured_feedback(variant), false)
	_world.sapling_matured.emit(node.entity_id, ground_pos, variant)
	EventBus.publish(&"sapling_matured", {
		"node_id": node.entity_id, "owner_player_id": owner_id,
		"planter_player_id": planter_id,
		"variant": variant, "position": ground_pos,
	})


func handle_resource_node_depleted(node: ResourceNodeEntity, player_id: int = 0) -> void:
	if node == null or not is_instance_valid(node):
		return
	if _world._entities.get(node.entity_id) != node:
		return
	if node.is_fellable():
		# Trees only ever leave the world by being felled into a log pile.
		handle_tree_felled(node)
		return
	if node.can_regrow() and node.begin_regrow():
		# Berry bushes survive picking: the entity stays and regrows later.
		node.set_selected(false)
		_world._sync_natural_obstacle_node(node)
		_world.notify_resource_node_state_changed(node)
		var bush_pos: Vector3 = _ground_position(node.position)
		_world.berry_bush_depleted.emit(node.entity_id, bush_pos)
		EventBus.publish(&"berry_bush_depleted", {
			"node_id": node.entity_id,
			"position": bush_pos,
		})
		if player_id != 0:
			_world._emit_feedback(player_id, HarvestState.BERRY_DEPLETED_FEEDBACK, false)
		return
	node.set_selected(false)
	_world._remove_natural_obstacle_node(node)
	_world._sapling_planters.erase(node.entity_id)
	_world._unregister_entity(node.entity_id, node)
	_world.entity_removed.emit(node.entity_id)
	node.queue_free()


func _push_units_out_of_obstacle(x: float, z: float, obstacle_radius: float) -> void:
	if obstacle_radius <= 0.0:
		return
	var minimum: float = obstacle_radius + SkirmishWorld.UNIT_BODY_RADIUS + 0.05
	var minimum_sq: float = minimum * minimum
	for unit: SkirmishUnitEntity in _world._unit_entities:
		if not is_instance_valid(unit) or not unit.is_alive() or unit.is_naval():
			continue
		var dx: float = unit.position.x - x
		var dz: float = unit.position.z - z
		var distance_sq: float = dx * dx + dz * dz
		if distance_sq >= minimum_sq:
			continue
		var distance: float = sqrt(distance_sq)
		var dir_x: float = 1.0
		var dir_z: float = 0.0
		if distance > 0.0001:
			dir_x = dx / distance
			dir_z = dz / distance
		var pushed := Vector3(x + dir_x * minimum, unit.position.y, z + dir_z * minimum)
		pushed = _world._clamp_to_bounds(pushed, SkirmishWorld.MOVE_BOUNDS_INSET)
		unit.position = Vector3(pushed.x, _world._ground_height_at(pushed.x, pushed.z), pushed.z)
		var cleared: Array[Vector3] = []
		unit.set_move_via(cleared)


func handle_tree_felled(node: ResourceNodeEntity) -> ResourceNodeEntity:
	if node == null or not is_instance_valid(node):
		return null
	if _world._entities.get(node.entity_id) != node or not node.is_fellable():
		return null
	var tree_id: int = node.entity_id
	var ground_pos: Vector3 = _ground_position(node.position)
	var variant: StringName = node.get_variant()
	var wood_amount: int = maxi(node.get_yield_amount(), 0)
	_world._last_felled_variant = variant
	_world.tree_felled.emit(tree_id, ground_pos, variant)
	node.set_selected(false)
	_world._remove_natural_obstacle_node(node)
	_world._unregister_entity(tree_id, node)
	_world.entity_removed.emit(tree_id)
	node.queue_free()
	var log_pile: ResourceNodeEntity = null
	if wood_amount > 0:
		log_pile = _world._spawn_resource_node(&"logs", wood_amount, Vector2(ground_pos.x, ground_pos.z), variant)
		# The falling tree becomes a wider log pile; never leave its chopper
		# standing inside the new blocking footprint (1x1 tree -> logs radius).
		_push_units_out_of_obstacle(
			ground_pos.x, ground_pos.z, log_pile.get_blocking_radius() if log_pile != null else 0.0
		)
		for unit: SkirmishUnitEntity in _world._unit_entities:
			if not is_instance_valid(unit):
				continue
			var task: StringName = unit.get_worker_task()
			if task != SkirmishUnitEntity.TASK_GATHER and task != SkirmishUnitEntity.TASK_DELIVER:
				continue
			if unit.get_task_target_id() == tree_id:
				unit.retarget_gather_node(log_pile.entity_id)
		EventBus.publish(&"tree_felled", {
			"node_id": tree_id,
			"variant": variant,
			"position": ground_pos,
			"log_pile_id": log_pile.entity_id if log_pile != null else 0,
			"wood_amount": wood_amount,
		})
	return log_pile


func handle_game_killed(node: ResourceNodeEntity, by_combat: bool, killer_player_id: int = 0) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	if _world._entities.get(node.entity_id) != node:
		return false
	if not node.consume_kill_event():
		return false
	var kind: StringName = node.resource_kind
	var ground_pos: Vector3 = _ground_position(node.position)
	_clear_attackers_of(node.entity_id)
	if kind == &"sheep":
		# A sheep killed while linked to a carrier must free the worker's hands.
		for carrier: SkirmishUnitEntity in _world._unit_entities:
			if is_instance_valid(carrier) and carrier.get_carried_sheep_id() == node.entity_id:
				carrier.clear_carried_sheep()
	_world.animal_killed.emit(node.entity_id, kind, ground_pos, by_combat)
	EventBus.publish(&"animal_killed", {
		"node_id": node.entity_id,
		"kind": kind,
		"position": ground_pos,
		"by_combat": by_combat,
		"killer_player_id": killer_player_id,
	})
	if killer_player_id != 0:
		_world._emit_feedback(killer_player_id, HarvestState.get_kill_feedback(kind, by_combat), false)
	_world.notify_resource_node_state_changed(node)
	return true


func report_harvest_strikes(
	node: ResourceNodeEntity,
	strikes: int,
	source_position: Vector3 = Vector3.INF,
	source_entity_id: int = 0
) -> void:
	if node == null or not is_instance_valid(node) or strikes <= 0:
		return
	if _world._entities.get(node.entity_id) != node:
		return
	if (
		node.is_live_animal() and node.is_wild() and is_finite(source_position.x)
		and is_finite(source_position.z)
	):
		node.note_threat(source_position, source_entity_id)
	var strike_kind: StringName = HarvestState.get_strike_kind_for_kind(node.resource_kind)
	if strike_kind == &"":
		return
	var ground_pos: Vector3 = _ground_position(node.position)
	var hits: Vector2i = node.get_stage_hits()
	_world.harvest_strike.emit(
		node.entity_id, node.resource_kind, strike_kind, hits.x, hits.y, ground_pos
	)
	EventBus.publish(&"harvest_strike", {
		"node_id": node.entity_id,
		"kind": node.resource_kind,
		"stage": node.get_stage(),
		"strike_kind": strike_kind,
		"hits_done": hits.x,
		"hits_total": hits.y,
		"position": ground_pos,
	})


func _on_berry_bush_regrown(node: ResourceNodeEntity) -> void:
	if node == null or not is_instance_valid(node) or _world._entities.get(node.entity_id) != node:
		return
	_world._sync_natural_obstacle_node(node)
	_world.notify_resource_node_state_changed(node)
	var ground_pos: Vector3 = _ground_position(node.position)
	_world.berry_bush_regrown.emit(node.entity_id, ground_pos)
	EventBus.publish(&"berry_bush_regrown", {
		"node_id": node.entity_id,
		"position": ground_pos,
	})


func _ground_position(position: Vector3) -> Vector3:
	return Vector3(position.x, _world._ground_height_at(position.x, position.z), position.z)


func handle_building_completed(building: BuildingEntity) -> void:
	if building == null or not is_instance_valid(building) or not building.is_alive():
		return
	# Ordinary/wall sites already blocked their footprint from placement; only
	# bridges, ditches and gates change the route topology on completion.
	if building.definition != null and (
		building.definition.is_bridge or building.definition.is_ditch
		or building.definition.is_gate
	):
		_world._invalidate_routes()
	_world._visibility.mark_dirty()
	var completion_owner: int = building.owner_player_id
	var chain_builders: Array[SkirmishUnitEntity] = _world._collect_builders_of(building.entity_id)
	_clear_builders_of(building.entity_id)
	_world._push_units_out_of_completed_wall(building)
	_world._continue_wall_chains(chain_builders, building.entity_id)
	if building.definition != null and building.definition.is_bridge:
		# Bridges belong to nobody once finished: neutral, non-selectable
		# natural features that remain destructible with authoritative health.
		building.owner_player_id = 0
		building.set_selected(false)
		building.mark_natural_feature()
	elif building.definition != null and building.definition.is_ditch:
		# Completed ditches become ownerless neutral earthworks; water fill is
		# recomputed from connected components after natural conversion.
		building.owner_player_id = 0
		building.set_selected(false)
		building.mark_natural_feature()
		_world._recompute_ditch_water_state()
	_world._emit_population_changed(completion_owner)
	if building.is_field():
		if building.get_field_state() == null:
			building.ensure_field_state(true)
		var field_state: FieldState = building.get_field_state()
		if field_state != null:
			field_state.fill()
			building.apply_field_visual(field_state.get_state())
			_world._field_depletion_notified.erase(building.entity_id)
	_world._invalidate_passive_income()
	_world.building_completed.emit(building)
	_world._emit_feedback(completion_owner, "%s completed." % building.get_display_name(), false)


func _on_unit_died(unit: SkirmishUnitEntity) -> void:
	_world._remove_unit_from_live_cache(unit)
	if unit == null or _world._entities.get(unit.entity_id) != unit:
		return
	var death_owner_id: int = unit.owner_player_id
	var death_position: Vector3 = unit.position
	_world._clear_auto_attack(unit.entity_id)
	_world._clear_command_layer(unit.entity_id)
	_world._blocked_attack_time.erase(unit.entity_id)
	_world._wall_chain_queues.erase(unit.entity_id)
	_world._move_stall_time.erase(unit.entity_id)
	_world._attack_route_targets.erase(unit.entity_id)
	_world._unit_formations.erase(unit.entity_id)
	_world._order_queues.erase(unit.entity_id)
	_world._transport.on_unit_removed(unit.entity_id)
	_world._detach_worker_from_repairs(unit.entity_id, &"worker_died")
	_world._detach_worker_from_demolitions(unit.entity_id, &"worker_died")
	_world._combat_resolver.remove_unit(unit.entity_id)
	_world._drop_carried_sheep(unit)
	if _world._conversion_service != null:
		_world._conversion_service.notify_unit_removed(unit.entity_id)
	_clear_attackers_of(unit.entity_id)
	unit.set_selected(false)
	var was_hero: bool = unit.has_meta(&"is_hero")
	var dead_hero_id: StringName = &""
	var dead_hero_owner: int = unit.owner_player_id
	var dead_hero_name: String = unit.get_display_name()
	if was_hero:
		var raw_hero_id: Variant = unit.get_meta(&"hero_id", &"")
		if raw_hero_id is StringName:
			dead_hero_id = raw_hero_id as StringName
		elif raw_hero_id is String:
			dead_hero_id = StringName(raw_hero_id as String)
		if _world.is_heroes_enabled():
			# No free automatic respawn: the hero waits for a paid Town Center recall.
			_world._fallen_heroes[dead_hero_owner] = dead_hero_id
			if _world._hero_rpg_service != null:
				_world._hero_rpg_service.drop_hero_relics(dead_hero_owner, _ground_position(death_position))
			_world._emit_feedback(
				dead_hero_owner,
				"%s has fallen — recall at the Town Center." % dead_hero_name,
				false
			)
	_world._unregister_entity(unit.entity_id, unit)
	_world.entity_removed.emit(unit.entity_id)
	_world._emit_population_changed(unit.owner_player_id)
	_world._apply_death_morale_shock(death_owner_id, death_position, unit.entity_id, was_hero)
	unit.queue_free()
	if was_hero and _world._is_match_live():
		_world.hero_died.emit(dead_hero_owner, dead_hero_id)
	_world._refresh_eliminations_and_victory()


func _on_building_died(building: BuildingEntity) -> void:
	if building == null or _world._entities.get(building.entity_id) != building:
		return
	var building_owner_id: int = building.owner_player_id
	var building_position: Vector3 = building.position
	if (
		building.definition != null
		and (building.definition.is_bridge or building.definition.is_ditch)
	):
		_world._invalidate_routes()
	else:
		_world._invalidate_routes_preserve_cache()
	if (
		building.definition != null and building.definition.is_bridge
		and building.is_constructed()
	):
		_relocate_units_from_destroyed_bridge(building)
	_world._wall_breach_states.erase(building.entity_id)
	_world._gate_states.erase(building.entity_id)
	_world._gate_progress.erase(building.entity_id)
	_clear_attackers_of(building.entity_id)
	_world._stop_repair_crew_of(building.entity_id, true)
	_world._stop_demolish_crew_of(building.entity_id, true)
	_world._building_placement_costs.erase(building.entity_id)
	_world._upgrade_paid_costs.erase(building.entity_id)
	_world._production_service.clear(building.entity_id)
	_world._on_garrison_host_destroyed(building.entity_id)
	if _world._rally_points.has(building.entity_id):
		_world._rally_points.erase(building.entity_id)
		_world.rally_point_changed.emit(building.entity_id, Vector3.INF)
	_world._tower_cooldowns.erase(building.entity_id)
	_world._field_depletion_notified.erase(building.entity_id)
	building.cancel_upgrade()
	building.set_selected(false)
	_world._unregister_entity(building.entity_id, building)
	if building.definition != null and building.definition.is_ditch:
		# Removing a ditch segment can split a water-filled chain into dry
		# inland components; recompute after unregistering the dead segment.
		_world._recompute_ditch_water_state()
	_world.entity_removed.emit(building.entity_id)
	if building.owner_player_id > 0:
		_world._emit_population_changed(building.owner_player_id)
		_world._apply_death_morale_shock(building_owner_id, building_position, building.entity_id, false)
	var was_town_center: bool = (
		building.definition != null and building.definition.building_id == &"building.town_center"
	)
	var owner_id: int = building.owner_player_id
	building.queue_free()
	_world._wall_gate_upgrade.handle_entity_removed(building.entity_id)
	if was_town_center and owner_id > 0 and not _world._exposed_players.has(owner_id):
		var has_other_town_center: bool = false
		for other: BuildingEntity in _world.get_buildings(owner_id):
			if (
				other != null and other.is_alive() and other.definition != null
				and other.definition.building_id == &"building.town_center"
			):
				has_other_town_center = true
				break
		if not has_other_town_center:
			_world._exposed_players[owner_id] = true
			_world._collapse_deadlines[owner_id] = CollapseRules.collapse_deadline(
				_world._world_sim_time
			)
			_world.player_exposed.emit(owner_id)
			EventBus.publish(&"player_exposed", {"player_id": owner_id})
			_world._emit_feedback(
				owner_id, "Town Center lost — realm collapses in %ds!" % int(CollapseRules.COLLAPSE_SECONDS), true
			)
			for hostile_id: int in _world.get_hostile_player_ids(owner_id):
				_world._emit_feedback(
					hostile_id, "Enemy Town Center destroyed — their buildings are exposed!", false
				)
	_world._refresh_eliminations_and_victory()
	# Legacy no-roster 2-player matches keep the original town-center-destruction
	# victory rule so existing 2p behavior stays identical. Roster/team worlds
	# use strict last-team-with-entities elimination above.
	if (
		was_town_center and _world._roster == null and _world._is_match_live()
		and not _world._resign_elimination_in_progress
	):
		var legacy_winner: int = _world.get_opposing_player_id(owner_id)
		if legacy_winner > 0:
			_world._end_match(legacy_winner)


func _relocate_units_from_destroyed_bridge(bridge: BuildingEntity) -> void:
	var obb: Dictionary = _world.get_building_obb(bridge)
	var map_definition: MapDefinition = _world.get_map_definition()
	var spans_water: bool = _bridge_footprint_spans_water(map_definition, bridge)
	var radius: float = SkirmishWorld.UNIT_BODY_RADIUS
	for unit: SkirmishUnitEntity in _world._unit_entities.duplicate():
		if not is_instance_valid(unit) or not unit.is_alive() or unit.is_naval():
			continue
		var ux: float = unit.position.x
		var uz: float = unit.position.z
		if not FootprintCollision.point_in_obb(
			obb, Vector2(ux, uz), WoodenBridgeModel.DECK_WALK_MARGIN
		):
			continue
		if (
			spans_water and map_definition != null
			and TerrainShape.is_water(map_definition, ux, uz, 0.0)
		):
			_drown_unit_on_destroyed_bridge(unit)
			continue
		var safe: Vector2 = _nearest_safe_land_for_relocation(Vector2(ux, uz), radius)
		unit.order_stop()
		unit.set_move_via([] as Array[Vector3])
		unit.position = Vector3(
			safe.x, _world.get_land_ground_y(safe.x, safe.y), safe.y
		)
		_world.clamp_entity_to_bounds(unit, SkirmishWorld.MOVE_BOUNDS_INSET)
		_world.snap_unit_to_ground(unit)


## True when any center/corner/edge sample of the bridge footprint lies on
## water (pre-removal state). Purely land bridges always return false so their
## deck units can never drown.
func _bridge_footprint_spans_water(
	map_definition: MapDefinition, bridge: BuildingEntity
) -> bool:
	if map_definition == null or bridge == null or bridge.definition == null:
		return false
	var center: Vector3 = bridge.global_position
	var footprint: Vector2 = bridge.definition.footprint
	var half: Vector2 = footprint * 0.5
	var yaw: float = bridge.get_yaw()
	var c: float = cos(yaw)
	var s: float = sin(yaw)
	for local_x: float in [-half.x, 0.0, half.x]:
		for local_z: float in [-half.y, 0.0, half.y]:
			var wx: float = center.x + local_x * c + local_z * s
			var wz: float = center.z - local_x * s + local_z * c
			if TerrainShape.is_water(map_definition, wx, wz, 0.0):
				return true
	return false


## Kills a land unit left over water when its bridge collapses through the
## authoritative unit death flow (no attacker -> no kill credit/hero XP).
func _drown_unit_on_destroyed_bridge(unit: SkirmishUnitEntity) -> void:
	if unit == null or not is_instance_valid(unit) or not unit.is_alive():
		return
	var state: UnitState = unit.get_state()
	if state == null or not state.is_alive():
		return
	unit.order_stop()
	unit.set_move_via([] as Array[Vector3])
	state.apply_damage(unit.get_health() + 1.0)


func _nearest_safe_land_for_relocation(origin: Vector2, radius: float) -> Vector2:
	var bounds: Rect2 = _world.get_bounds()
	var inset: float = SkirmishWorld.MOVE_BOUNDS_INSET
	var inner: Rect2 = bounds.grow(-inset) if bounds.size.x > 0.0 and bounds.size.y > 0.0 else Rect2()
	if _is_relocation_land_point(origin, radius, inner):
		return origin
	var max_radius: float = maxf(bounds.size.x, bounds.size.y) * 0.75
	var ring: int = 1
	while float(ring) * 0.4 <= max_radius:
		var r: float = float(ring) * 0.4
		var steps: int = 24
		for step: int in range(steps):
			var angle: float = TAU * float(step) / float(steps)
			var candidate := Vector2(origin.x + cos(angle) * r, origin.y + sin(angle) * r)
			if _is_relocation_land_point(candidate, radius, inner):
				return candidate
		ring += 1
	# Fallback: any ceiled passable point (should only happen on invalid maps).
	var resolved: Vector3 = _world.resolve_reachable_destination(
		origin, origin, radius, &"land"
	)
	return Vector2(resolved.x, resolved.z)


func _is_relocation_land_point(point: Vector2, radius: float, inner: Rect2) -> bool:
	if inner.size.x > 0.0 and inner.size.y > 0.0 and not inner.has_point(point):
		return false
	if _world.is_position_blocked_for_unit(point.x, point.y, radius, &"land"):
		return false
	return not _world.is_position_on_bridge_deck(point.x, point.y)


func _clear_builders_of(building_entity_id: int) -> void:
	for unit: SkirmishUnitEntity in _world._unit_entities.duplicate():
		if not is_instance_valid(unit):
			continue
		if unit.get_worker_task() == SkirmishUnitEntity.TASK_BUILD and unit.get_task_target_id() == building_entity_id:
			unit.order_stop()


func _consume_worker_for_drill(worker: SkirmishUnitEntity) -> void:
	# No death event: the Worker leaves the roster alive to become a soldier.
	_world._clear_auto_attack(worker.entity_id)
	_world._wall_chain_queues.erase(worker.entity_id)
	_world._detach_worker_from_repairs(worker.entity_id, &"worker_consumed")
	_world._detach_worker_from_demolitions(worker.entity_id, &"worker_consumed")
	_world._blocked_attack_time.erase(worker.entity_id)
	_world._combat_resolver.remove_unit(worker.entity_id)
	if _world._conversion_service != null:
		_world._conversion_service.notify_unit_removed(worker.entity_id)
	_clear_attackers_of(worker.entity_id)
	_world._drop_carried_sheep(worker)
	worker.order_stop()
	worker.set_selected(false)
	_world._unregister_entity(worker.entity_id, worker)
	_world._emit_population_changed(worker.owner_player_id)
	_world.entity_removed.emit(worker.entity_id)
	worker.queue_free()
	_world._refresh_eliminations_and_victory()


func _clear_attackers_of(target_entity_id: int) -> void:
	for unit: SkirmishUnitEntity in _world._unit_entities:
		if not is_instance_valid(unit):
			continue
		if unit._task == SkirmishUnitEntity.TASK_ATTACK and unit._task_target_id == target_entity_id:
			unit.order_stop()


func _on_conversion_started(priest_entity_id: int, target_entity_id: int, owner_player_id: int) -> void:
	var priest: SkirmishUnitEntity = _world.get_unit_by_id(priest_entity_id)
	var target: SkirmishUnitEntity = _world.get_unit_by_id(target_entity_id)
	EventBus.publish(&"unit_conversion_started", {
		"priest_entity_id": priest_entity_id,
		"target_entity_id": target_entity_id,
		"owner_player_id": owner_player_id,
	})
	_world.unit_conversion_started.emit(priest, target)
	_world._emit_feedback(
		owner_player_id, "Priest is converting %s." % _world._unit_display_name(target_entity_id), false
	)


func _on_conversion_completed(
	target_entity_id: int, from_player_id: int, to_player_id: int, duration_seconds: float
) -> void:
	var unit: SkirmishUnitEntity = _world.get_unit_by_id(target_entity_id)
	if unit == null:
		return
	_transfer_converted_owner(unit, to_player_id)
	var unit_name: String = unit.get_display_name()
	EventBus.publish(&"unit_converted", {
		"entity_id": target_entity_id,
		"from_player_id": from_player_id,
		"to_player_id": to_player_id,
		"duration_seconds": duration_seconds,
		"world_position": unit.position,
	})
	_world.unit_converted.emit(unit, from_player_id, to_player_id, duration_seconds)
	var seconds: int = int(roundf(duration_seconds))
	_world._emit_feedback(to_player_id, "%s converted to your side for %ds!" % [unit_name, seconds], false)
	_world._emit_feedback(from_player_id, "Your %s was converted by an enemy Priest!" % unit_name, true)


func _on_conversion_reverted(target_entity_id: int, to_player_id: int) -> void:
	var unit: SkirmishUnitEntity = _world.get_unit_by_id(target_entity_id)
	if unit == null or not unit.is_alive():
		return
	var converter_id: int = unit.owner_player_id
	_transfer_converted_owner(unit, to_player_id)
	var unit_name: String = unit.get_display_name()
	EventBus.publish(&"unit_conversion_reverted", {
		"entity_id": target_entity_id,
		"from_player_id": converter_id,
		"to_player_id": to_player_id,
		"world_position": unit.position,
	})
	_world.unit_conversion_reverted.emit(unit, to_player_id)
	_world._emit_feedback(to_player_id, "%s returned to your command." % unit_name, false)
	if converter_id != to_player_id:
		_world._emit_feedback(converter_id, "%s broke free and returned to the enemy." % unit_name, true)


func _on_conversion_cancelled(
	priest_entity_id: int, target_entity_id: int, owner_player_id: int, reason: StringName
) -> void:
	EventBus.publish(&"unit_conversion_cancelled", {
		"priest_entity_id": priest_entity_id,
		"target_entity_id": target_entity_id,
		"owner_player_id": owner_player_id,
		"reason": reason,
	})
	_world.unit_conversion_cancelled.emit(priest_entity_id, target_entity_id, reason)
	_world._emit_feedback(
		owner_player_id,
		_world._conversion_cancel_message(reason),
		reason != ConversionRules.REASON_ORDER_CHANGED
	)


func _transfer_converted_owner(unit: SkirmishUnitEntity, new_owner_player_id: int) -> void:
	var previous_owner: int = unit.owner_player_id
	_world._clear_auto_attack(unit.entity_id)
	_world._clear_command_layer(unit.entity_id)
	_world._blocked_attack_time.erase(unit.entity_id)
	_world._drop_carried_sheep(unit)
	unit.set_owner_player_id(new_owner_player_id)
	_world._transfer_live_unit_cache_owner(unit, previous_owner, new_owner_player_id)
	_clear_attackers_of(unit.entity_id)
	if previous_owner != new_owner_player_id:
		_world._invalidate_passive_income()
		_world._visibility.mark_dirty()
		_world._emit_population_changed(previous_owner)
		_world._emit_population_changed(new_owner_player_id)
		_world._refresh_eliminations_and_victory()
