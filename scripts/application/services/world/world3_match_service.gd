class_name World3MatchService
extends RefCounted
## Extracted behavior module for [SkirmishWorld] (match_service).
## Owns no state; all authoritative state stays on the world facade.

var _world: SkirmishWorld = null


func configure(world: SkirmishWorld) -> void:
	_world = world


func _end_match(winner_player_id: int, reason: StringName = &"") -> void:
	if _world._match_over:
		return
	_world._match_over = true
	_world._winner_player_id = winner_player_id
	_world._winner_team_id = _world.get_player_team(winner_player_id) if winner_player_id > 0 else 0
	var resolved_reason: StringName = (
		reason if not String(reason).is_empty()
		else TerritoryVictoryRules.REASON_TOWN_CENTER_DESTROYED
	)
	if _world._territory_service.is_enabled():
		_world._territory_service.mark_finished(_world._winner_team_id, resolved_reason)
		_world._match_result = _world._territory_service.get_result(winner_player_id)
	else:
		_world._match_result = {
			"winner_player_id": winner_player_id,
			"winner_team_id": _world._winner_team_id,
			"reason": resolved_reason,
			"elapsed_seconds": get_match_elapsed_seconds(),
			"team_scores": {},
			"sudden_death": false,
		}
	_world._clear_all_garrisons(&"match_ended")
	_world._drop_all_carried_sheep()
	_world.match_ended.emit(winner_player_id)


func _setup_territory() -> void:
	var options: Dictionary = _world.get_territory_options()
	_world._territory_service.configure(_world, bool(options[TerritoryService.OPTION_ENABLED]), options)
	_world._invalidate_passive_income()
	if not _world._territory_service.is_enabled():
		return
	var spawns: Array[Vector3] = []
	for player_id: int in _world._active_player_ids:
		spawns.append(_world._spawn_position_for_player(player_id))
	var occupied: Array[Vector3] = []
	for node_entity: ResourceNodeEntity in _world._resource_node_entities:
		occupied.append(node_entity.global_position)
	for building_entity: BuildingEntity in _world._building_entities:
		occupied.append(building_entity.global_position)
	var definitions: Array[CaptureSiteDefinition] = _world._territory_service.get_definitions()
	var capacity: int = 0
	if _world._map != null and _world._map.has_method("get_player_capacity"):
		var raw_capacity: Variant = _world._map.call("get_player_capacity")
		if raw_capacity is int or raw_capacity is float:
			capacity = int(raw_capacity)
	if capacity <= 0:
		var map_definition: MapDefinition = _world.get_map_definition()
		if map_definition != null:
			capacity = map_definition.player_capacity
	var site_count: int = mini(
		TerritoryPlacement.site_count_for_player_capacity(capacity),
		definitions.size()
	)
	var selected_definitions: Array[CaptureSiteDefinition] = []
	for index: int in range(site_count):
		selected_definitions.append(definitions[index])
	var placed: Array[Dictionary] = TerritoryPlacement.place_sites(
		selected_definitions,
		spawns,
		_world.get_bounds(),
		Callable(_world, "_is_capture_site_spot_valid"),
		occupied
	)
	for entry: Dictionary in placed:
		var definition: CaptureSiteDefinition = entry["definition"] as CaptureSiteDefinition
		var spot: Vector3 = entry["position"] as Vector3
		var pos: Vector3 = Vector3(spot.x, _world._ground_height_at(spot.x, spot.z), spot.z)
		_world._territory_service.add_site(definition, pos, 0)
	_world._invalidate_passive_income()


func _is_capture_site_spot_valid(x: float, z: float, radius: float) -> bool:
	if not is_finite(x) or not is_finite(z):
		return false
	var bounds: Rect2 = _world.get_bounds()
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return false
	var inset: float = maxf(2.0, radius * 0.6)
	if (
		x < bounds.position.x + inset or x > bounds.end.x - inset
		or z < bounds.position.y + inset or z > bounds.end.y - inset
	):
		return false
	if _world.is_water_position(x, z, 0.25):
		return false
	var sample: float = maxf(radius * 0.5, 1.0)
	for offset: Vector2 in [
		Vector2(sample, 0.0), Vector2(-sample, 0.0),
		Vector2(0.0, sample), Vector2(0.0, -sample),
	]:
		if _world.is_water_position(x + offset.x, z + offset.y, 0.1):
			return false
	return true


func get_capture_sites() -> Array[Dictionary]:
	return _world._territory_service.get_sites()


func get_capture_site(site_id: StringName) -> Dictionary:
	return _world._territory_service.get_site(site_id)


func get_site_owner_team(site_id: StringName) -> int:
	return _world._territory_service.get_site_owner_team(site_id)


func get_site_capture_progress(site_id: StringName) -> float:
	return _world._territory_service.get_site_capture_progress(site_id)


func get_site_contested(site_id: StringName) -> bool:
	return _world._territory_service.is_site_contested(site_id)


func get_match_elapsed_seconds() -> float:
	if _world._territory_service.is_enabled():
		return _world._territory_service.get_elapsed_seconds()
	return _world._match_elapsed_seconds


func get_match_time_remaining() -> float:
	return TerritoryVictoryRules.UNLIMITED_TIME_LIMIT


func get_team_score(team_id: int) -> float:
	if not _world._territory_service.is_enabled():
		return 0.0
	return _world._territory_service.get_team_score(team_id)


func get_match_result() -> Dictionary:
	if not _world._match_result.is_empty():
		return _world._match_result.duplicate(true)
	var scores: Dictionary = (
		_world._territory_service.get_team_scores() if _world._territory_service.is_enabled() else {}
	)
	return {
		"winner_player_id": 0,
		"winner_team_id": 0,
		"reason": &"",
		"elapsed_seconds": get_match_elapsed_seconds(),
		"team_scores": scores,
		"sudden_death": _world.is_sudden_death(),
	}


func get_match_resources_gathered(player_id: int) -> Dictionary:
	var stored: Variant = _world._resources_gathered.get(player_id)
	if stored is Dictionary:
		return (stored as Dictionary).duplicate(true)
	return _zero_gathered_resources()


func _zero_gathered_resources() -> Dictionary:
	var totals: Dictionary = {}
	for kind: StringName in SkirmishWorld.GATHERED_RESOURCE_KINDS:
		totals[String(kind)] = 0
	return totals


func _record_resources_gathered(player_id: int, kind: StringName, amount: int) -> void:
	if amount <= 0 or not _world.is_active_player(player_id):
		return
	var key: String = String(kind)
	if not SkirmishWorld.GATHERED_RESOURCE_KINDS.has(kind):
		return
	if not _world._resources_gathered.has(player_id):
		_world._resources_gathered[player_id] = _zero_gathered_resources()
	var bucket: Dictionary = _world._resources_gathered[player_id] as Dictionary
	bucket[key] = int(bucket.get(key, 0)) + amount


func grant_territory_income(player_id: int, income: Dictionary) -> void:
	var inventory: ResourceInventory = _world._economies.get(player_id) as ResourceInventory
	if inventory == null:
		return
	for kind: StringName in [&"wood", &"gold", &"food"]:
		var raw_amount: Variant = income.get(String(kind), income.get(kind, 0))
		if raw_amount is int or raw_amount is float:
			var amount: int = int(raw_amount)
			if amount > 0:
				inventory.add(kind, amount)
				_record_resources_gathered(player_id, kind, amount)


func _on_capture_site_owner_changed(site_id: StringName, owner_team: int, capturing_team: int) -> void:
	_world._invalidate_passive_income()
	if (
		_world._hero_rpg_service != null and _world.is_heroes_enabled()
		and owner_team > 0 and owner_team == capturing_team
		and _world._is_match_live()
	):
		var team_players: Array[int] = []
		for player_id: int in _world._active_player_ids:
			if _world.get_player_team(player_id) == owner_team:
				team_players.append(player_id)
		team_players.sort()
		for player_id: int in team_players:
			_world._hero_rpg_service.award_hero_xp(
				player_id, HeroRpgRules.XP_SITE_CAPTURE, HeroRpgRules.SOURCE_SITE_CAPTURE
			)
	_world.capture_site_owner_changed.emit(site_id, owner_team, capturing_team)


func _on_capture_site_contested_changed(site_id: StringName, contested: bool) -> void:
	_world._invalidate_passive_income()
	_world.capture_site_contested_changed.emit(site_id, contested)


func _on_territory_score_changed(team_id: int, score: float) -> void:
	_world.match_score_changed.emit(team_id, score)


func _on_territory_time_warning(_seconds_remaining: float) -> void:
	pass


func _on_territory_victory_decided(winner_team_id: int, reason: StringName) -> void:
	var winner_id: int = _winner_player_for_team(winner_team_id)
	if winner_id > 0:
		_end_match(winner_id, reason)


## Server-authoritative resignation: eliminate only the resigning player,
## remove their remaining assets through normal death cleanup, emit
## player_eliminated once, and end the match only if one living team remains.
## FFA continues while other players remain; 2v2 continues while a teammate
## still owns any entity. Returns true when the intent was accepted.
func request_resign(player_id: int) -> bool:
	if not _world._is_match_live():
		return false
	if not _world.is_active_player(player_id) or _world.is_player_eliminated(player_id):
		return false
	var has_opponent: bool = false
	for candidate_id: int in _world.get_hostile_player_ids(player_id):
		if not _world.is_player_eliminated(candidate_id):
			has_opponent = true
			break
	if not has_opponent:
		return false
	_world._resign_elimination_in_progress = true
	_world._eliminated_players[player_id] = true
	_world._invalidate_passive_income()
	_world._fallen_heroes.erase(player_id)
	_world._clear_garrisons_for_player(player_id, &"owner_resigned")
	for raw_unit: SkirmishUnitEntity in _world._unit_entities.duplicate():
		var unit: SkirmishUnitEntity = raw_unit
		if unit == null or not is_instance_valid(unit):
			continue
		if unit.owner_player_id != player_id or not unit.is_alive():
			continue
		var unit_state: UnitState = unit.get_state()
		if unit_state != null and unit_state.is_alive():
			unit_state.apply_damage(unit.get_health() + 1.0)
	for raw_building: BuildingEntity in _world._building_entities.duplicate():
		var building: BuildingEntity = raw_building
		if building == null or not is_instance_valid(building):
			continue
		if building.owner_player_id != player_id:
			continue
		var building_state: UnitState = building.get_state()
		if building_state != null and building_state.is_alive():
			building_state.apply_damage(building.get_health() + 1.0)
	_world._resign_elimination_in_progress = false
	_world._invalidate_passive_income()
	_world._visibility.mark_dirty()
	_world.player_eliminated.emit(player_id)
	_refresh_eliminations_and_victory(SkirmishWorld.MATCH_REASON_RESIGN)
	return true


## Tur 5 natural collapse: once the last Town Center fell and the 30 s exposed
## window expired, the remaining realm collapses through normal asset cleanup.
func collapse_player(player_id: int) -> bool:
	if not _world._is_match_live():
		return false
	if not _world.is_active_player(player_id) or _world.is_player_eliminated(player_id):
		return false
	_world._resign_elimination_in_progress = true
	_world._eliminated_players[player_id] = true
	_world._invalidate_passive_income()
	_world._fallen_heroes.erase(player_id)
	_world._clear_garrisons_for_player(player_id, &"realm_collapsed")
	for raw_unit: SkirmishUnitEntity in _world._unit_entities.duplicate():
		var unit: SkirmishUnitEntity = raw_unit
		if unit == null or not is_instance_valid(unit):
			continue
		if unit.owner_player_id != player_id or not unit.is_alive():
			continue
		var unit_state: UnitState = unit.get_state()
		if unit_state != null and unit_state.is_alive():
			unit_state.apply_damage(unit.get_health() + 1.0)
	for raw_building: BuildingEntity in _world._building_entities.duplicate():
		var building: BuildingEntity = raw_building
		if building == null or not is_instance_valid(building):
			continue
		if building.owner_player_id != player_id:
			continue
		var building_state: UnitState = building.get_state()
		if building_state != null and building_state.is_alive():
			building_state.apply_damage(building.get_health() + 1.0)
	_world._resign_elimination_in_progress = false
	_world._invalidate_passive_income()
	_world._visibility.mark_dirty()
	_world.player_eliminated.emit(player_id)
	_world._emit_feedback(player_id, "Your realm has collapsed.", true)
	_refresh_eliminations_and_victory(SkirmishWorld.MATCH_REASON_COLLAPSE)
	return true


func _refresh_eliminations_and_victory(reason: StringName = &"") -> void:
	if not _world._match_started or _world._match_over:
		return
	if _world._resign_elimination_in_progress:
		return
	for player_id: int in _world._active_player_ids:
		if _world._eliminated_players.has(player_id):
			continue
		if _player_has_alive_entity(player_id):
			continue
		_world._eliminated_players[player_id] = true
		_world._invalidate_passive_income()
		_world._fallen_heroes.erase(player_id)
		_world._clear_garrisons_for_player(player_id, &"owner_eliminated")
		_world.player_eliminated.emit(player_id)
	var living_teams: Dictionary = {}
	for player_id: int in _world._active_player_ids:
		if _world._eliminated_players.has(player_id):
			continue
		living_teams[_world.get_player_team(player_id)] = true
	if living_teams.size() != 1:
		return
	var winning_team: int = int(living_teams.keys()[0])
	var winner_id: int = _winner_player_for_team(winning_team)
	if winner_id > 0:
		_end_match(winner_id, reason)


func _player_has_alive_entity(player_id: int) -> bool:
	for unit: SkirmishUnitEntity in _world._unit_entities:
		if is_instance_valid(unit) and unit.owner_player_id == player_id and unit.is_alive():
			return true
	for building: BuildingEntity in _world._building_entities:
		if is_instance_valid(building) and building.owner_player_id == player_id and building.is_alive():
			return true
	return false


func _winner_player_for_team(team_id: int) -> int:
	var members: Array[int] = []
	for player_id: int in _world._active_player_ids:
		if _world.get_player_team(player_id) == team_id:
			members.append(player_id)
	if members.is_empty():
		return 0
	members.sort()
	if _world._roster != null:
		var human_ids: Array[int] = _world._roster.get_human_player_ids()
		for player_id: int in members:
			if human_ids.has(player_id):
				return player_id
	return members[0]
