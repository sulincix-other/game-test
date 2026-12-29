class_name AudioWorldBridge
extends RefCounted
## Defensive world adapter for [AudioCueService]: connects any matching world
## signals, tracks building positions for destruction cues, derives ambience
## water/campfire targets and forwards world signal payloads into cues.
## Kept separate from the service to stay inside the per-script line budget.

const WORLD_SIGNAL_HOOKS: Array[StringName] = [
	&"age_advanced", &"research_completed", &"building_completed", &"building_upgraded",
	&"entity_spawned", &"match_ended", &"capture_site_owner_changed", &"feedback",
	&"hero_died", &"player_eliminated", &"unit_trained", &"worker_specialized",
	&"unit_converted", &"hero_relic_picked_up", &"hero_relic_dropped",
	&"research_started", &"age_advance_started", &"gate_state_changed",
	&"hero_skill_used", &"hero_mount_changed", &"hero_spawned", &"entity_removed",
	&"under_attack_alert",
]
const WATER_ARCHETYPE_LEVEL: float = 1.0
const WATER_FEATURE_LEVEL: float = 0.8
const CAMPFIRE_BUILDING_ID: StringName = &"building.campfire"
const CAMPFIRE_LEVEL: float = 1.0
const SETTLEMENT_LEVEL: float = 0.4

var _service: AudioCueService = null
var _world: Object = null
var _connections: Array[Dictionary] = []
var _tracked_buildings: Dictionary = {}


func setup(service: AudioCueService) -> void:
	_service = service


func get_world() -> Object:
	return _world


func bind_from_parent(parent: Node) -> void:
	disconnect_world()
	if parent == null or not parent.has_method("get_world"):
		return
	var raw_world: Variant = parent.call("get_world")
	if raw_world == null or not (raw_world is Object):
		return
	bind_world(raw_world as Object)


func bind_world(world_object: Object) -> void:
	disconnect_world()
	if world_object == null or not is_instance_valid(world_object):
		return
	_world = world_object
	for signal_name: StringName in WORLD_SIGNAL_HOOKS:
		if not _world.has_signal(signal_name):
			continue
		var callback: Callable = Callable(self, "_on_world_" + String(signal_name))
		if _world.connect(signal_name, callback) == OK:
			_connections.append({"signal": signal_name, "callback": callback})
	refresh_tracking()


func disconnect_world() -> void:
	if _world != null and is_instance_valid(_world):
		for entry: Dictionary in _connections:
			var signal_name: StringName = entry["signal"] as StringName
			var callback: Callable = entry["callback"] as Callable
			if _world.has_signal(signal_name) and _world.is_connected(signal_name, callback):
				_world.disconnect(signal_name, callback)
	_connections.clear()
	_world = null


func clear_tracking() -> void:
	_tracked_buildings.clear()


func track_building(entity: Object) -> void:
	if entity == null or not is_instance_valid(entity):
		return
	var raw_id: Variant = entity.get(&"entity_id")
	if not (raw_id is int or raw_id is float):
		return
	var entity_id: int = int(raw_id)
	if entity_id <= 0:
		return
	_tracked_buildings[entity_id] = {
		"position": _service._entity_position(entity), "owner": _service._owner_of(entity),
	}


func consume_removed_building(entity_id: int) -> Dictionary:
	if not _tracked_buildings.has(entity_id):
		return {}
	var info: Dictionary = _tracked_buildings[entity_id] as Dictionary
	_tracked_buildings.erase(entity_id)
	return info


func refresh_tracking() -> void:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_buildings"):
		return
	var refreshed: Dictionary = {}
	var player_ids: Array = [_service.get_local_player_id()]
	if _world.has_method("get_active_player_ids"):
		var raw_ids: Variant = _world.call("get_active_player_ids")
		if raw_ids is Array and not (raw_ids as Array).is_empty():
			player_ids = raw_ids as Array
	for raw_player: Variant in player_ids:
		var raw_list: Variant = _world.call("get_buildings", AudioCueService._int_arg(raw_player, 0))
		if not (raw_list is Array):
			continue
		for item: Variant in raw_list as Array:
			if item == null or not (item is Object) or not is_instance_valid(item as Object):
				continue
			var building: Object = item as Object
			var raw_id: Variant = building.get(&"entity_id")
			if not (raw_id is int or raw_id is float):
				continue
			var entity_id: int = int(raw_id)
			if entity_id > 0:
				refreshed[entity_id] = {
					"position": _service._entity_position(building),
					"owner": _service._owner_of(building),
				}
	if not refreshed.is_empty() or _tracked_buildings.is_empty():
		_tracked_buildings = refreshed
	else:
		for known_id: Variant in _tracked_buildings.keys():
			if not refreshed.has(known_id):
				_tracked_buildings.erase(known_id)


func world_entity(entity_id: int) -> Object:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_entity_by_id"):
		return null
	var raw: Variant = _world.call("get_entity_by_id", entity_id)
	if raw is Object and is_instance_valid(raw as Object):
		return raw as Object
	return null


func detect_water_level() -> float:
	if _world == null or not is_instance_valid(_world):
		return 0.0
	if _world.has_method("get_map_definition"):
		var map_definition: Variant = _world.call("get_map_definition")
		if map_definition != null and map_definition is Object:
			var map_object: Object = map_definition as Object
			var type_raw: Variant = map_object.get("map_type_id")
			var type_id: StringName = StringName(type_raw) if type_raw != null else &""
			if type_id == &"sea" or type_id == &"island":
				return WATER_ARCHETYPE_LEVEL
			if map_object.has_method("has_water") and bool(map_object.call("has_water")):
				return WATER_FEATURE_LEVEL
			return 0.0
	if _world.has_method("get_water_bounds"):
		var bounds: Variant = _world.call("get_water_bounds")
		if bounds is Rect2 and (bounds as Rect2).size.x > 0.0 and (bounds as Rect2).size.y > 0.0:
			return WATER_FEATURE_LEVEL
	return 0.0


func detect_campfire_level() -> float:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_buildings"):
		return 0.0
	var raw: Variant = _world.call("get_buildings", _service.get_local_player_id())
	if not (raw is Array):
		return 0.0
	var owned: int = 0
	var has_campfire: bool = false
	for item: Variant in raw as Array:
		if item == null or not (item is Object) or not is_instance_valid(item as Object):
			continue
		owned += 1
		if _service._building_id_of(item as Object) == CAMPFIRE_BUILDING_ID:
			has_campfire = true
	if has_campfire:
		return CAMPFIRE_LEVEL
	return SETTLEMENT_LEVEL if owned > 0 else 0.0


func find_campfire_position() -> Variant:
	if _world == null or not is_instance_valid(_world):
		return null
	if _world.has_method("get_buildings"):
		var raw: Variant = _world.call("get_buildings", _service.get_local_player_id())
		if raw is Array:
			var fallback: Variant = null
			for item: Variant in raw as Array:
				if item == null or not (item is Object) or not is_instance_valid(item as Object):
					continue
				var object_item: Object = item as Object
				var position: Variant = _service._entity_position(object_item)
				if not (position is Vector3):
					continue
				if _service._building_id_of(object_item) == CAMPFIRE_BUILDING_ID:
					return position
				if fallback == null:
					fallback = position
			if fallback is Vector3:
				return fallback
	for raw_id: Variant in _tracked_buildings.keys():
		var info: Dictionary = _tracked_buildings[raw_id] as Dictionary
		if int(info.get("owner", -1)) == _service.get_local_player_id() and info.get("position", null) is Vector3:
			return info.get("position")
	return null


func local_team_id() -> int:
	if _world != null and is_instance_valid(_world) and _world.has_method("get_player_team"):
		return AudioCueService._int_arg(_world.call("get_player_team", _service.get_local_player_id()), _service.get_local_player_id())
	return _service.get_local_player_id()


func hero_position(player_id: int) -> Variant:
	if _world == null or not is_instance_valid(_world):
		return null
	var hero: Variant = null
	if _world.has_method("get_hero_unit"):
		hero = _world.call("get_hero_unit", player_id)
	elif _world.has_method("get_units"):
		var units: Variant = _world.call("get_units", player_id)
		if units is Array:
			for item: Variant in units as Array:
				if item is Object and is_instance_valid(item as Object) and bool((item as Object).get(&"is_hero")):
					hero = item
					break
	if hero is Object and is_instance_valid(hero as Object):
		return _service._entity_position(hero as Object)
	return null


# --- World signal handlers -----------------------------------------------------


func _active() -> bool:
	return _service != null and _service.is_enabled() and _service.has_directors()


func _local_id() -> int:
	return _service.get_local_player_id()


func _on_world_age_advanced(player_id: int, _previous_age_id: StringName, _new_age_id: StringName) -> void:
	if not _active() or player_id != _local_id():
		return
	if _service.play_cue(AudioCueService.CUE_AGE_ADVANCED):
		_service._apply_topic_audio_effects(AudioCueService.EMITTER_TOPIC_AGE, {"player_id": _local_id()})


func _on_world_under_attack_alert(
	player_id: int, _entity_id: int, position: Vector3, _severity: StringName
) -> void:
	if not _active() or player_id != _local_id():
		return
	_service.play_cue(AudioCueService.CUE_UNDER_ATTACK, position if position.is_finite() else null)


func _on_world_research_completed(player_id: int, _tech_id: StringName) -> void:
	if not _active() or player_id != _local_id():
		return
	if _service.play_cue(AudioCueService.CUE_RESEARCH_COMPLETED):
		_service._apply_topic_audio_effects(AudioCueService.EMITTER_TOPIC_RESEARCH, {"player_id": _local_id()})


func _on_world_research_started(player_id: int, _tech_id: StringName) -> void:
	if not _active() or player_id != _local_id():
		return
	_service.play_cue(AudioCueService.CUE_RESEARCH_STARTED)


func _on_world_age_advance_started(player_id: int, _target_age_id: StringName) -> void:
	if not _active() or player_id != _local_id():
		return
	_service.play_cue(AudioCueService.CUE_AGE_STARTED)


func _on_world_building_completed(building: Variant) -> void:
	if not _active():
		return
	var object_building: Object = building as Object
	track_building(object_building)
	if _service._owner_of(object_building) == _local_id():
		_service.play_cue(AudioCueService.CUE_BUILDING_COMPLETED, _service._entity_position(object_building))


func _on_world_entity_spawned(entity: Variant) -> void:
	if not _active():
		return
	_service.handle_entity_spawned(entity as Object)


func _on_world_entity_removed(entity_id: int) -> void:
	if not _active():
		return
	_service.handle_entity_removed(entity_id)


func _on_world_unit_trained(unit: Variant) -> void:
	if not _active():
		return
	var object_unit: Object = unit as Object
	if _service._owner_of(object_unit) == _local_id():
		_service.play_cue(AudioCueService.CUE_UNIT_TRAINED, _service._entity_position(object_unit))


func _on_world_match_ended(winner_player_id: int) -> void:
	if not _active():
		return
	_service.handle_match_ended(winner_player_id)


func _on_world_capture_site_owner_changed(_site_id: StringName, owner_team: int, capturing_team: int) -> void:
	if not _active():
		return
	_service.handle_site_owner_changed(owner_team, capturing_team)


func _on_world_feedback(player_id: int, _message: String, is_error: bool) -> void:
	if not _active():
		return
	_service.handle_feedback(player_id, is_error)


func _on_world_hero_died(_player_id: int, _hero_id: StringName) -> void:
	if not _active():
		return
	_service.register_combat_event(1.0)


func _on_world_player_eliminated(_player_id: int) -> void:
	if not _active():
		return
	_service.register_combat_event(1.0)


func _on_world_gate_state_changed(gate_entity_id: int, _previous_state: StringName, new_state: StringName) -> void:
	if not _active():
		return
	if new_state != &"open" and new_state != &"closed":
		return
	var entity: Object = world_entity(gate_entity_id)
	var position: Variant = _service._entity_position(entity) if entity != null else null
	var tracking: Variant = _tracked_buildings.get(gate_entity_id, null)
	if position == null and tracking is Dictionary:
		position = (tracking as Dictionary).get("position", null)
	var owner_id: int = -1
	if entity != null:
		owner_id = _service._owner_of(entity)
	elif tracking is Dictionary:
		owner_id = int((tracking as Dictionary).get("owner", -1))
	if owner_id != _local_id():
		return
	_service.play_cue(AudioCueService.CUE_GATE_CHANGED, position)


func _on_world_hero_skill_used(payload: Dictionary) -> void:
	if not _active():
		return
	if AudioCueService._int_arg(payload.get("player_id", 0), 0) != _local_id():
		return
	_service.register_combat_event(1.0)
	var position: Variant = payload.get("origin", payload.get("position", null))
	if not (position is Vector3):
		position = hero_position(_local_id())
	_service.play_cue(AudioCueService.CUE_HERO_SKILL, position if position is Vector3 else null)


func _on_world_hero_mount_changed(player_id: int, _mounted: bool) -> void:
	if not _active() or player_id != _local_id():
		return
	_service.play_cue(AudioCueService.CUE_HERO_MOUNT, hero_position(_local_id()))


func _on_world_hero_spawned(player_id: int, hero: Variant) -> void:
	if not _active() or player_id != _local_id():
		return
	var position: Variant = _service._entity_position(hero as Object) if hero != null else hero_position(_local_id())
	_service.play_cue(AudioCueService.CUE_HERO_RECALL, position)


func _on_world_building_upgraded(
	building: Variant, _previous_id: StringName, _new_id: StringName
) -> void:
	if not _active() or building == null or not (building is Object):
		return
	var object_building: Object = building as Object
	if not is_instance_valid(object_building):
		return
	track_building(object_building)
	if _service._owner_of(object_building) == _local_id():
		_service.play_cue(AudioCueService.CUE_BUILDING_COMPLETED, _service._entity_position(object_building))


func _on_world_worker_specialized(worker: Variant, _specialization_id: StringName) -> void:
	if not _active() or worker == null or not (worker is Object):
		return
	var object_worker: Object = worker as Object
	if not is_instance_valid(object_worker):
		return
	if _service._owner_of(object_worker) == _local_id():
		_service.play_cue(AudioCueService.CUE_UNIT_TRAINED, _service._entity_position(object_worker))


func _on_world_unit_converted(
	unit: Variant, _from_player_id: int, to_player_id: int, _duration_seconds: float
) -> void:
	if not _active() or to_player_id != _local_id():
		return
	if unit == null or not (unit is Object):
		return
	var object_unit: Object = unit as Object
	if not is_instance_valid(object_unit):
		return
	_service.play_cue(AudioCueService.CUE_UNIT_TRAINED, _service._entity_position(object_unit))


func _on_world_hero_relic_picked_up(player_id: int, _relic_id: StringName, position: Vector3) -> void:
	if not _active() or player_id != _local_id():
		return
	var resolved: Variant = position if position.is_finite() else hero_position(_local_id())
	_service.play_cue(AudioCueService.CUE_RELIC_ACQUIRED, resolved)


func _on_world_hero_relic_dropped(player_id: int, _relic_id: StringName, position: Vector3) -> void:
	if not _active() or player_id != _local_id():
		return
	var resolved: Variant = position if position.is_finite() else hero_position(_local_id())
	_service.play_cue(AudioCueService.CUE_RELIC_ACQUIRED, resolved)
