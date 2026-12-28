class_name NetworkMatchHudGlue
extends RefCounted
## Routes the shared [SkirmishHud] signals and [NetworkMatchInput] feedback into
## validated network command intents on [NetworkSkirmishMatch]. Holds no state
## beyond the duplicate-feedback guard; every action still goes through
## [SkirmishRoomClient.send_action] and the server stays authoritative.

var _match: NetworkSkirmishMatch = null
var _last_logged_feedback: String = ""


func setup(match_node: NetworkSkirmishMatch) -> void:
	_match = match_node
	_last_logged_feedback = ""


func reset() -> void:
	_last_logged_feedback = ""


# --- Input callbacks -----------------------------------------------------------

func on_selection_changed(_selected_ids: Array, _livestock_ids: Array) -> void:
	if _match.is_entering_session():
		return
	var input: NetworkMatchInput = _match.get_input()
	var world: NetworkHudWorld = _match.get_hud_world()
	world.set_selected_entity_ids(input.get_selection(), input.get_livestock_selection())
	if input.is_placing() and input.get_placement_worker_ids().is_empty():
		input.cancel_placement()
	_match.refresh_ui(true)


func on_input_feedback(message: String, is_error: bool) -> void:
	var hud: SkirmishHud = _match.get_hud()
	hud.show_feedback(message, is_error)
	if is_error and not message.strip_edges().is_empty() and message != _last_logged_feedback:
		_last_logged_feedback = message
		_match.get_hud_presenter().add_combat_entry(message, &"general")


func on_placement_changed(active: bool, building_id: StringName) -> void:
	if active:
		var definition: BuildingDefinition = _match.get_hud_world().get_building_definition(building_id)
		var name_text: String = definition.display_name if definition != null else String(building_id)
		var hint: String = "Placing %s — left-click to confirm, right-click / Esc cancels." % name_text
		if definition != null and definition.blocks_movement and String(building_id).contains("wall"):
			hint = "Wall line: left-click points (up to 24), right-click or Enter sends, Esc cancels."
		_match.get_hud().show_feedback(hint, false)
	_match.refresh_ui(true)


func on_command_sent(_action: StringName, _request_id: int) -> void:
	_match.refresh_ui(true)


func on_hud_modal_toggled(open: bool) -> void:
	if open:
		_match.get_input().set_input_enabled(false)
	else:
		_match.sync_input_state_public()


func on_minimap_move_requested(_unit_ids: Array, destination: Vector3) -> bool:
	var input: NetworkMatchInput = _match.get_input()
	if not input.is_input_enabled():
		return false
	return input.issue_move(destination) > 0


# --- Shared HUD intent callbacks -----------------------------------------------

func on_build_button_pressed(building_id: StringName) -> void:
	var input: NetworkMatchInput = _match.get_input()
	if _match.is_match_over() or not input.can_issue_commands():
		_match.get_hud().show_feedback("Commands are unavailable right now.", true)
		return
	if input.is_placing() and input.get_placement_building_id() == building_id:
		input.cancel_placement()
	else:
		input.begin_placement(building_id)
	_match.refresh_ui(true)


func on_train_button_pressed(unit_id: StringName) -> void:
	var building: NetworkHudEntity = _selected_constructed_building_for_unit(unit_id)
	if building == null:
		_match.get_hud().show_feedback("Select a constructed building that trains this unit.", true)
		return
	var request_id: int = _match.get_input().issue_train(building.entity_id, unit_id)
	if request_id > 0:
		_match.get_hud().show_feedback("Training %s." % _unit_display_name(unit_id), false)
	_match.refresh_ui(true)


func on_drill_button_pressed(building_entity_id: int, unit_id: StringName) -> void:
	var worker: NetworkHudEntity = _match.get_hud_presenter().first_selected_own_worker()
	if worker == null:
		_match.get_hud().show_feedback("Select your own Worker first.", true)
		return
	var request_id: int = _match.get_input().issue_drill(worker.entity_id, building_entity_id, unit_id)
	if request_id > 0:
		_match.get_hud().show_feedback("Drill started: %s." % _unit_display_name(unit_id), false)
	_match.refresh_ui(true)


func on_specialize_button_pressed(specialization_id: StringName) -> void:
	var worker: NetworkHudEntity = _match.get_hud_presenter().first_selected_own_worker()
	if worker == null:
		_match.get_hud().show_feedback("Select your own Worker first.", true)
		return
	var request_id: int = _match.get_input().issue_specialize(worker.entity_id, specialization_id)
	if request_id > 0:
		var definition: WorkerSpecializationDefinition = _match.get_hud_world().get_worker_specialization_definition(specialization_id)
		var label: String = definition.display_name if definition != null else String(specialization_id)
		_match.get_hud().show_feedback("Specializing worker as %s." % label, false)
	_match.refresh_ui(true)


func on_focus_button_pressed() -> void:
	_match.get_input().focus_selection()


func on_order_mode_requested(mode: StringName) -> void:
	if _match.is_match_over():
		return
	_match.get_input().begin_command_mode(mode)
	_match.refresh_ui(true)


func on_formation_selected(formation: StringName) -> void:
	if _match.is_match_over():
		return
	var input: NetworkMatchInput = _match.get_input()
	if input.set_formation_preference(formation):
		_match.get_hud().set_current_formation(formation)
		_match.get_hud().show_feedback(
			"Formation: %s." % FormationRules.get_display_name(formation), false
		)
	_match.refresh_ui(true)


func on_order_stop_requested() -> void:
	if _match.is_match_over():
		return
	_match.get_input().issue_stop()
	_match.refresh_ui(true)


func on_queue_cancel_index_requested(index: int) -> void:
	_match.get_input().issue_cancel_queued_order(index)
	_match.refresh_ui(true)


func on_queue_cancel_last_requested() -> void:
	_match.get_input().issue_cancel_queued_order(-1)
	_match.refresh_ui(true)


func on_queue_clear_requested() -> void:
	_match.get_input().issue_clear_order_queue()
	_match.refresh_ui(true)


func on_research_requested(tech_id: StringName) -> void:
	if tech_id == &"" or _match.is_match_over():
		return
	_match.get_input().issue_research(tech_id)
	_match.refresh_ui(true)


func on_age_advance_requested() -> void:
	if _match.is_match_over():
		return
	_match.get_input().issue_advance_age()
	_match.refresh_ui(true)


func on_upgrade_option_requested(building_entity_id: int, target_id: StringName = &"") -> void:
	if building_entity_id <= 0 or _match.is_match_over():
		return
	_match.get_input().issue_upgrade(building_entity_id, target_id)
	_match.refresh_ui(true)


func on_cancel_construction_requested(building_entity_id: int) -> void:
	if _match.is_match_over() or building_entity_id <= 0:
		return
	_match.get_input().issue_cancel_construction(building_entity_id)
	_match.refresh_ui(true)


func on_cancel_production_requested(building_entity_id: int, index: int = -1) -> void:
	if _match.is_match_over() or building_entity_id <= 0:
		return
	_match.get_input().issue_cancel_production(building_entity_id, index)
	_match.refresh_ui(true)


func on_cancel_research_requested(tech_id: StringName) -> void:
	if _match.is_match_over() or tech_id == &"":
		return
	_match.get_input().issue_cancel_research(tech_id)
	_match.refresh_ui(true)


func on_cancel_upgrade_requested(building_entity_id: int) -> void:
	if _match.is_match_over() or building_entity_id <= 0:
		return
	_match.get_input().issue_cancel_upgrade(building_entity_id)
	_match.refresh_ui(true)


func on_repair_requested(building_entity_id: int) -> void:
	if _match.is_match_over() or building_entity_id <= 0:
		return
	var input: NetworkMatchInput = _match.get_input()
	if not input.can_issue_commands():
		_match.get_hud().show_feedback("Commands are unavailable right now.", true)
		return
	var worker_ids: Array[int] = input._own_worker_ids()
	if worker_ids.is_empty():
		_match.get_hud().show_feedback("Select your own Worker first.", true)
		return
	input.issue_repair(building_entity_id, worker_ids)
	_match.refresh_ui(true)


func on_hero_skill_requested(ability_id: StringName) -> void:
	if _match.is_match_over() or ability_id == &"":
		return
	if ability_id == HeroSkillRules.ABILITY_WARHORSE:
		_match.get_input().issue_hero_toggle_mount()
	else:
		# Zero target lets the authoritative world resolve self/aimed skills
		# exactly like the local match's handler.
		_match.get_input().issue_hero_skill(ability_id, Vector3.ZERO)
	_match.refresh_ui(true)


func on_hero_recall_requested() -> void:
	if _match.is_match_over():
		return
	_match.get_input().issue_recall_hero()
	_match.refresh_ui(true)


func on_garrison_alarm_requested(building_ids: Array[int]) -> void:
	if _match.is_match_over():
		return
	_match.get_input().issue_garrison_alarm(building_ids, -1)
	_match.refresh_ui(true)


func _selected_constructed_building_for_unit(unit_id: StringName) -> NetworkHudEntity:
	var candidates: Array = []
	var local_slot: int = _match.get_local_slot()
	for raw: Variant in _match.get_hud_presenter().selection_wrappers():
		var wrapper: NetworkHudEntity = raw as NetworkHudEntity
		if wrapper == null or wrapper.get_entity_kind() != &"building":
			continue
		if wrapper.owner_player_id != local_slot or not wrapper.is_constructed():
			continue
		candidates.append(wrapper)
		var definition: Variant = wrapper.get_definition()
		if definition is BuildingDefinition and (definition as BuildingDefinition).trains.has(unit_id):
			return wrapper
	return candidates[0] as NetworkHudEntity if candidates.size() == 1 else null


func _unit_display_name(unit_id: StringName) -> String:
	var definition: UnitDefinition = _match.get_hud_world().get_unit_definition(unit_id)
	if definition != null and not definition.display_name.strip_edges().is_empty():
		return definition.display_name
	return SkirmishHudFormat.humanize_unit_id(unit_id)
