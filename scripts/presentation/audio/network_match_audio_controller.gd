class_name NetworkMatchAudioController
extends Node
## Audio parity bridge for [NetworkSkirmishMatch]: owns an [AudioCueService]
## connected to the mirrored HUD world, maps server event batches onto the
## same cue/music/ambience rules as the local skirmish match, ducks audio while
## the pause/settings/reconnect overlay is open, and resolves result stings.
## Presentation-only; no gameplay state is read or written on the server.

const NODE_NAME: StringName = &"AudioController"
const LOCAL_PLAYER_FALLBACK: int = 1

var _match: NetworkSkirmishMatch = null
var _service: AudioCueService = null
var _paused: bool = false
var _terminated_result: bool = false
var _session_live: bool = false
var _building_ids: Dictionary = {}


func setup(match_node: NetworkSkirmishMatch) -> void:
	_match = match_node
	if _match == null:
		return
	_service = AudioCueService.new()
	_service.name = "AudioCueService"
	add_child(_service)
	var world: NetworkHudWorld = _match.get_hud_world()
	if world != null:
		_service.bind_world(world)
	if _match.has_signal(&"session_ready"):
		_match.connect(&"session_ready", _on_session_ready)
	if _match.has_signal(&"left_match"):
		_match.connect(&"left_match", _on_left_match)
	var skirmish: SkirmishRoomClient = _match.get_skirmish_client()
	if skirmish != null:
		skirmish.event_received.connect(_on_event_received)
		skirmish.feedback_received.connect(_on_feedback_received)
		skirmish.match_finished.connect(_on_match_finished)
	var input: NetworkMatchInput = _match.get_input()
	if input != null:
		input.selection_changed.connect(_on_selection_changed)
		input.command_sent.connect(_on_command_sent)
		input.feedback.connect(_on_input_feedback)
	if _match.get_local_slot() > 0:
		_apply_local_slot(_match.get_local_slot())


func _process(_delta: float) -> void:
	if _match == null or _service == null:
		return
	_update_pause_state(false)
	if _terminated_result:
		return
	if _match.is_match_over() and not _match.is_entering_session():
		_session_live = false
		if _match.is_result_visible() and not _service.is_result_handled():
			_terminated_result = true
			_service.resolve_result(false)


func _exit_tree() -> void:
	teardown()


## Child [AudioCueService] owned by this controller (null before setup).
func get_audio_service() -> AudioCueService:
	return _service


## Detaches audio (stops music/ambience/cues and unsubscribes EventBus).
func teardown() -> void:
	if _service != null and is_instance_valid(_service):
		_service.detach()


func is_ducked() -> bool:
	return _paused


func _apply_local_slot(slot: int) -> void:
	var resolved_slot: int = slot if slot > 0 else LOCAL_PLAYER_FALLBACK
	if _service != null and is_instance_valid(_service):
		_service.set_local_player_id(resolved_slot)
		var world: NetworkHudWorld = _match.get_hud_world()
		if world != null:
			_service.bind_world(world)


func _on_session_ready() -> void:
	if _match == null or _service == null:
		return
	_terminated_result = false
	_building_ids.clear()
	_apply_local_slot(_match.get_local_slot())
	_service.reset_for_new_match()
	_update_pause_state(true)
	_session_live = true


func _on_left_match() -> void:
	if _service != null and is_instance_valid(_service):
		_service.stop_all()


func _update_pause_state(force: bool) -> void:
	var paused: bool = (
		_match.is_pause_menu_open() or _match.is_settings_open()
		or _match.is_paused_for_reconnect() or _match.is_reconnecting()
	)
	if not force and paused == _paused:
		return
	_paused = paused
	if _service != null and is_instance_valid(_service):
		_service.set_auto_process(not paused)


func _on_feedback_received(_message: String, is_error: bool) -> void:
	if is_error and _service != null:
		_service.play_ui_deny()


func _on_input_feedback(_message: String, is_error: bool) -> void:
	if is_error and _service != null:
		_service.play_ui_deny()


func _on_selection_changed(_selected_ids: Array, _livestock_ids: Array) -> void:
	if _service != null and _session_live:
		_service.play_selection_changed()


func _on_command_sent(_action: StringName, _request_id: int) -> void:
	if _service != null and _session_live:
		_service.play_order_ack()


func _on_match_finished(winner_player_id: int, winner_team_id: int, _final_snapshot: Dictionary) -> void:
	if _service == null:
		return
	if winner_player_id > 0:
		_service.handle_match_ended(winner_player_id)
		return
	if winner_team_id > 0 and _match != null:
		var world: NetworkHudWorld = _match.get_hud_world()
		var local_team: int = world.get_local_team() if world != null else _match.get_local_slot()
		_service.resolve_result(winner_team_id == local_team)


func _on_event_received(event: Dictionary) -> void:
	if _service == null or _match == null:
		return
	var event_type: StringName = StringName(str(event.get("type", &"")))
	var local_id: int = _service.get_local_player_id()
	var owner_id: int = int(event.get("owner", 0))
	match event_type:
		&"building_placed":
			_remember_building(int(event.get("entity_id", 0)))
			if owner_id == local_id:
				_service.play_cue(AudioCueService.CUE_BUILDING_PLACED, _entity_position(int(event.get("entity_id", 0))))
		&"building_completed":
			var completed_id: int = int(event.get("entity_id", 0))
			_remember_building(completed_id)
			if owner_id == local_id:
				_service.play_cue(AudioCueService.CUE_BUILDING_COMPLETED, _entity_position(completed_id))
		&"building_upgraded":
			var upgraded_id: int = int(event.get("entity_id", 0))
			_remember_building(upgraded_id)
			if owner_id == local_id:
				_service.play_cue(AudioCueService.CUE_BUILDING_COMPLETED, _entity_position(upgraded_id))
		&"entity_removed":
			_handle_entity_removed(int(event.get("entity_id", 0)))
		&"unit_trained":
			if owner_id == local_id:
				_service.play_cue(AudioCueService.CUE_UNIT_TRAINED, _entity_position(int(event.get("entity_id", 0))))
		&"research_started":
			if owner_id == local_id:
				_service.play_cue(AudioCueService.CUE_RESEARCH_STARTED)
		&"research_completed":
			if owner_id == local_id:
				_service.play_cue(AudioCueService.CUE_RESEARCH_COMPLETED)
				_service._apply_topic_audio_effects(&"research_completed", {"player_id": local_id})
		&"age_advance_started":
			if owner_id == local_id:
				_service.play_cue(AudioCueService.CUE_AGE_STARTED)
		&"age_advanced":
			if owner_id == local_id:
				_service.play_cue(AudioCueService.CUE_AGE_ADVANCED)
				_service._apply_topic_audio_effects(&"age_advanced", {"player_id": local_id})
		&"site_captured", &"capture":
			_service.handle_site_owner_changed(
				int(event.get("owner_team", 0)), int(event.get("capturing_team", 0))
			)
		&"wall_breached":
			_service.play_cue(
				AudioCueService.CUE_WALL_BREACHED, _entity_position(int(event.get("entity_id", 0)))
			)
			_service.register_combat_event(1.0)
		&"hero_skill_used":
			if owner_id == local_id:
				_service.play_cue(AudioCueService.CUE_HERO_SKILL, _hero_position(local_id))
				_service.register_combat_event(1.0)
		&"hero_mount_changed":
			if owner_id == local_id:
				_service.play_cue(AudioCueService.CUE_HERO_MOUNT, _hero_position(local_id))
		&"hero_spawned":
			if owner_id == local_id:
				_service.play_cue(AudioCueService.CUE_HERO_RECALL, _entity_position(int(event.get("entity_id", 0))))
		&"hero_died":
			_service.register_combat_event(1.0)
		&"player_eliminated":
			_service.register_combat_event(1.0)
		&"combat_hit":
			_service.play_cue(AudioCueService.CUE_COMBAT_HIT, _entity_position(int(event.get("target_id", 0))))
			_service.register_combat_event(1.0)
		&"hero_leveled_up":
			if owner_id == local_id:
				_service.play_cue(AudioCueService.CUE_HERO_LEVEL_UP, _hero_position(local_id))
				_service.register_combat_event(1.0)
		&"under_attack_alert":
			if owner_id == local_id:
				var alert_pos := Vector3(
					float(event.get("x", 0.0)), float(event.get("y", 0.0)), float(event.get("z", 0.0))
				)
				_service.play_cue(AudioCueService.CUE_UNDER_ATTACK, alert_pos if alert_pos.is_finite() else null)


func _remember_building(entity_id: int) -> void:
	if entity_id <= 0:
		return
	_building_ids[entity_id] = true


func _handle_entity_removed(entity_id: int) -> void:
	if entity_id <= 0 or _service == null:
		return
	var world: NetworkHudWorld = _match.get_hud_world() if _match != null else null
	var is_building: bool = _building_ids.has(entity_id)
	if not is_building and world != null and world.get_building_by_id(entity_id) != null:
		is_building = true
	var position: Variant = _entity_position(entity_id)
	_building_ids.erase(entity_id)
	if is_building:
		_service.play_cue(AudioCueService.CUE_BUILDING_DESTROYED, position)
		_service.register_combat_event(1.0)
	else:
		_service.play_cue(AudioCueService.CUE_UNIT_DIED, position)


func _entity_position(entity_id: int) -> Variant:
	if entity_id <= 0 or _match == null:
		return null
	var world: NetworkHudWorld = _match.get_hud_world()
	if world == null:
		return null
	var wrapper: Variant = world.get_entity_by_id(entity_id)
	if wrapper is Node3D and is_instance_valid(wrapper as Object):
		return (wrapper as Node3D).position
	return null


func _hero_position(player_id: int) -> Variant:
	if _match == null:
		return null
	var world: NetworkHudWorld = _match.get_hud_world()
	if world == null:
		return null
	var hero: Variant = world.get_hero_unit(player_id)
	if hero is Node3D and is_instance_valid(hero as Object):
		return (hero as Node3D).position
	return null
