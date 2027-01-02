extends RefCounted
## Builds the deterministic StrategicPlanner state snapshot from public world
## queries. Enemy entries fed to counter-production are restricted to observed
## (fog-visible) hostile units; own army includes resolved morale/health.
## Extracted from ai2_strategy_director so the director facade stays within
## the script size budget while the large-battle scan is optimized in place.

var _ai: SkirmishAiController = null


func _init(ai: SkirmishAiController) -> void:
	_ai = ai


func _definition_value(definition: UnitDefinition) -> float:
	if _ai._threat_assessor != null:
		return _ai._threat_assessor._cached_definition_value(definition)
	return ThreatAssessor.estimate_definition_value(definition)


func build(include_available_units: bool = true) -> Dictionary:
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
	var own_siege_units: int = 0
	var summary_health_sum: float = 0.0
	var summary_morale_sum: float = 0.0
	var summary_routed: int = 0
	var contact_radius: float = _ai.RETREAT_CONTACT_RADIUS
	var cell_size: float = maxf(contact_radius * 0.7, 0.1)
	var battle_grid: Dictionary = {}
	var battle_blocks: Dictionary = {}
	var centered_count: int = 0
	var own_centroid := Vector3.ZERO
	var own_min_x: float = INF
	var own_max_x: float = -INF
	var own_min_z: float = INF
	var own_max_z: float = -INF
	var contact_sq: float = contact_radius * contact_radius
	var definition_values: Dictionary = {}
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
		var morale_value: float = 100.0
		var morale_state: StringName = MoraleRules.STATE_STEADY
		if morale_enabled and resolver != null:
			morale_value = resolver.get_morale(unit.entity_id)
			morale_state = resolver.get_morale_state(unit.entity_id)
		var unit_value: float = float(definition_values.get(definition, 0.0))
		if unit_value <= 0.0:
			unit_value = _definition_value(definition)
			definition_values[definition] = unit_value
		var health_ratio: float = unit_state._current_health / maxf(unit_state.max_health, 1.0)
		var unit_position: Vector3 = unit.position
		if definition != null and definition.role == &"siege":
			own_siege_units += 1
		# The live planner only aggregates own-army metrics/count/siege status;
		# skip per-unit dictionaries entirely when available-unit lists are not
		# requested (the normal live stage_plan_state path).
		if include_available_units:
			own_army.append({
				"value": unit_value,
				"health_ratio": health_ratio,
				"morale": morale_value,
				"is_siege": definition != null and definition.role == &"siege",
			})
		own_value += unit_value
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
		# Inline fine-cell grid + coarse block mask insert: called for every own
		# fighter on every planner refresh, so avoiding the static call matters
		# in 1000v1000 (must match AiTacticsRules.add_battle_position).
		var grid_x: int = int(floor(unit_position.x / cell_size))
		var grid_z: int = int(floor(unit_position.z / cell_size))
		var grid_key: int = (grid_x & 0xffff) | ((grid_z & 0xffff) << 16)
		var grid_bucket: Variant = battle_grid.get(grid_key)
		if grid_bucket == null:
			grid_bucket = [] as Array[Vector3]
			battle_grid[grid_key] = grid_bucket
		(grid_bucket as Array[Vector3]).append(unit_position)
		var local_x: int = posmod(grid_x, AiTacticsRules.BATTLE_BLOCK_SPAN)
		var local_z: int = posmod(grid_z, AiTacticsRules.BATTLE_BLOCK_SPAN)
		var block_x: int = (grid_x - local_x) / AiTacticsRules.BATTLE_BLOCK_SPAN
		var block_z: int = (grid_z - local_z) / AiTacticsRules.BATTLE_BLOCK_SPAN
		var block_key: int = (block_x & 0xffff) | ((block_z & 0xffff) << 16)
		var block_bit: int = 1 << (local_x + AiTacticsRules.BATTLE_BLOCK_SPAN * local_z)
		var existing_mask: int = int(battle_blocks.get(block_key, 0))
		if (existing_mask & block_bit) == 0:
			battle_blocks[block_key] = existing_mask | block_bit
		summary_health_sum += clampf(health_ratio, 0.0, 1.0)
		if morale_enabled:
			var clamped_morale: float = clampf(morale_value, 0.0, 100.0)
			summary_morale_sum += clamped_morale
			if morale_state == MoraleRules.STATE_ROUTED \
					or clamped_morale <= MoraleRules.ROUT_THRESHOLD:
				summary_routed += 1
	if not morale_enabled:
		summary_morale_sum = float(centered_count) * 100.0
	_ai._army_peak_value = maxf(_ai._army_peak_value, own_value)
	var summary_count: int = centered_count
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
			var value: float = float(definition_values.get(definition, 0.0))
			if value <= 0.0:
				value = _definition_value(definition)
				definition_values[definition] = value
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
				"definition": definition,
				"position": enemy_position,
				"value": value,
				"health_ratio": enemy_health_ratio,
			}
			enemy_units.append(entry)
			if (
				centered_count > 0
				and enemy_position.x >= own_min_x - contact_radius
				and enemy_position.x <= own_max_x + contact_radius
				and enemy_position.z >= own_min_z - contact_radius
				and enemy_position.z <= own_max_z + contact_radius
			):
				var enemy_cell_x: int = int(floor(enemy_position.x / cell_size))
				var enemy_cell_z: int = int(floor(enemy_position.z / cell_size))
				var enemy_cell_key: int = (
					(enemy_cell_x & 0xffff) | ((enemy_cell_z & 0xffff) << 16)
				)
				# Dense clashes usually hit an occupied same-cell bucket; skip
				# the static helper call for those O(1) hits.
				if (
					battle_grid.has(enemy_cell_key)
					or AiTacticsRules.battle_contact(
						battle_grid, battle_blocks, enemy_position, cell_size, contact_sq
					)
				):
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
				"is_fortification": _ai._is_fortification_definition(building.definition),
			})
	# Read-only snapshot shared with CounterProduction; the planner never mutates it.
	_ai._observed_enemy_entries = enemy_units
	AiThreatVectorRules.sync_memory(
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
	elif centered_count > 0:
		base_position = own_centroid / float(centered_count)
	elif is_finite(_ai._home_position.x):
		base_position = _ai._home_position
	var field_army: bool = (
		base_position.is_finite() and centered_count > 0
		and _ai._planar_distance(own_centroid / float(centered_count), base_position)
			> _ai.RETREAT_FIELD_MIN_DISTANCE
	)
	_ai._strategy_director._update_site_crisis_state()
	var usable_resources: Dictionary = {}
	for kind: StringName in AiProfileDefinition.RESOURCE_KINDS:
		usable_resources[kind] = float(resources.get(kind, resources.get(String(kind), 0)))
	return {
		"time": _ai._elapsed,
		"age_order": _ai._own_age_order(),
		"resources": usable_resources,
		"can_advance_age": bool(_ai._world.can_advance_age(_ai._player_id).get("ok", false)),
		"advancing_age": _ai._world.is_advancing_age(_ai._player_id),
		"own_army": own_army,
		"own_army_count": centered_count,
		"own_metrics": {
			"value": own_value,
			"health_sum": summary_health_sum,
			"morale_sum": summary_morale_sum,
			"siege_units": own_siege_units,
		},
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
