class_name LocalSkirmishLobby
extends Control
## Single-player local skirmish lobby (offline counterpart of [SkirmishLobby]).
##
## Configures 2..map-capacity seats (seat 1 local human or every seat AI for
## Watch AI vs AI spectator mode), per-seat team/nation, team mode, map
## size/type/seed, starting age/resources, rule toggles and the global AI
## profile. [LocalLobbyModel] owns all state; this controller only translates
## UI intents into model mutations and hands the resolved plan to
## [LocalSkirmishState] before opening the local match scene.

signal match_start_requested(plan: Dictionary)
signal back_requested()
signal navigation_requested(scene_path: String)

const SCENE_SKIRMISH: String = "res://scenes/match/skirmish_match.tscn"
const SCENE_MAIN_MENU: String = "res://scenes/menus/main_menu.tscn"

var navigation_enabled: bool = true

var _model: LocalLobbyModel = null
var _ui: LocalLobbyWidgets = null
var _ui_built: bool = false
var _local_feedback: String = ""
var _local_feedback_error: bool = false
var _view: Dictionary = {}


func _ready() -> void:
	theme = WarsOfZurnaTheme.get_theme()
	WarsOfZurnaTheme.bind_text_size_refresh(self)
	ControllerHintBar.attach(self, ControllerHintBar.standard_hints())
	_model = LocalLobbyModel.new()
	_ui = LocalLobbyWidgets.new()
	_ui.build(self)
	_ui_built = true
	_connect_ui_signals()
	_refresh()
	_ui.call_deferred("grab_initial_focus")
	var menu_music := MenuMusicController.new()
	menu_music.name = MenuMusicController.NODE_NAME
	add_child(menu_music)


func _draw() -> void:
	LobbyWidgets.draw_backdrop(self, maxf(size.x, 1.0), maxf(size.y, 1.0))


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or (event as InputEventKey).echo:
		return
	if not event.is_action_pressed("ui_cancel"):
		return
	if TextFocusGuard.has_text_focus(self):
		var focus_owner: Control = get_viewport().gui_get_focus_owner()
		if focus_owner != null:
			focus_owner.release_focus()
		get_viewport().set_input_as_handled()
		return
	accept_event()
	press_back()


# --- Public API (tests + automation) -------------------------------------------

func get_model() -> LocalLobbyModel:
	return _model


func get_view() -> Dictionary:
	return _view.duplicate(true)


func get_feedback_text() -> String:
	return _local_feedback


func set_player_count(count: int) -> bool:
	if not _model.set_player_count(count):
		_fail("Player count must be between %d and %d." % [LocalLobbyModel.MIN_PLAYERS, _model.get_capacity()])
		return false
	_succeed()
	return true


func set_map_size(size_id: StringName) -> bool:
	if not _model.set_map_size(size_id):
		_fail("Unknown map size.")
		return false
	_succeed()
	return true


func set_map_type(type_id: StringName) -> bool:
	if not _model.set_map_type(type_id):
		_fail("Unknown map type.")
		return false
	_succeed()
	return true


func set_seed_text(text: String) -> bool:
	var value: int = LobbyRosterModel.parse_seed_text(text)
	if value < 0:
		_fail("Seed must be a whole number from 0 to %d (0 = random)." % MatchRoster.MAX_SEED)
		return false
	_model.set_seed(value)
	_succeed()
	return true


func randomize_seed() -> int:
	var value: int = LobbyRosterModel.random_seed_value()
	_model.set_seed(value)
	_succeed()
	return value


func set_team_mode(mode: StringName) -> bool:
	if not _model.set_team_mode(mode):
		_fail("%s needs more active players." % LobbyRosterModel.team_mode_label(String(mode)))
		return false
	_succeed()
	return true


func set_starting_age(age_id: StringName) -> bool:
	if not _model.set_starting_age(age_id):
		_fail("Unknown starting age.")
		return false
	_succeed()
	return true


func set_starting_resources(multiplier: float) -> bool:
	if not _model.set_starting_resources(multiplier):
		_fail("Unknown starting resources multiplier.")
		return false
	_succeed()
	return true


func set_rule(key: String, value: bool) -> bool:
	if not _model.set_rule(key, value):
		_fail("Fog of war is locked off in AI vs AI spectator view.")
		return false
	_succeed()
	return true


func toggle_rule(key: String) -> bool:
	if not _model.toggle_rule(key):
		_fail("Fog of war is locked off in AI vs AI spectator view.")
		return false
	_succeed()
	return true


func set_ai_profile(profile_id: StringName) -> bool:
	if not _model.set_ai_profile(profile_id):
		_fail("Unknown AI profile.")
		return false
	_succeed()
	return true


func set_player_hero_id(hero_id: StringName) -> bool:
	if not _model.set_player_hero_id(hero_id):
		_fail("Unknown hero id.")
		return false
	_succeed()
	return true


func set_watch_ai_mode(enabled: bool) -> bool:
	if not _model.set_all_ai_mode(enabled):
		_fail("Could not switch seat 1.")
		return false
	_succeed()
	return true


func toggle_watch_ai_mode() -> bool:
	return set_watch_ai_mode(not _model.all_ai_mode)


func set_slot_kind(slot: int, kind: StringName) -> bool:
	if not _model.set_slot_kind(slot, kind):
		_fail("Only seat 1 can switch between Human and AI.")
		return false
	_succeed()
	return true


func set_slot_nation(slot: int, nation_id: StringName) -> bool:
	if not _model.set_slot_nation(slot, nation_id):
		_fail("That nation or seat is not available.")
		return false
	_succeed()
	return true


func set_slot_team(slot: int, team_id: int) -> bool:
	if not _model.set_slot_team(slot, team_id):
		_fail("Invalid team for this seat or team mode.")
		return false
	_succeed()
	return true


func cycle_slot_team(slot: int) -> int:
	var team_id: int = _model.cycle_slot_team(slot)
	_succeed()
	return team_id


func press_start() -> bool:
	var validation: Dictionary = _model.validate_start()
	if not bool(validation.get("ok", false)):
		_fail(String(validation.get("reason", "The match cannot start yet.")))
		return false
	var plan: Dictionary = _model.build_match_plan()
	LocalSkirmishState.prepare(plan)
	_succeed()
	match_start_requested.emit(plan.duplicate(true))
	if navigation_enabled and is_inside_tree():
		var error: Error = LoadingScreen.go_to_scene(
			SCENE_SKIRMISH, "Preparing Local Skirmish", LoadingScreen.loading_subtitle_for_scene(SCENE_SKIRMISH)
		)
		if error != OK:
			LocalSkirmishState.clear()
			_fail("Could not open the local match scene (error %d)." % int(error))
			return false
	return true


func press_back() -> bool:
	back_requested.emit()
	if navigation_enabled and is_inside_tree():
		var error: Error = LoadingScreen.go_to_scene(SCENE_MAIN_MENU)
		if error != OK:
			push_warning("LocalSkirmishLobby: failed to open main menu (error %d)." % int(error))
	return true


# --- UI wiring -----------------------------------------------------------------

func _connect_ui_signals() -> void:
	_ui.back_button.pressed.connect(press_back)
	_ui.start_button.pressed.connect(press_start)
	_ui.watch_ai_button.toggled.connect(_on_watch_ai_toggled)
	_ui.player_count_option.item_selected.connect(_on_player_count_selected)
	_ui.map_type_option.item_selected.connect(_on_map_type_selected)
	_ui.seed_input.text_submitted.connect(_on_seed_submitted)
	_ui.seed_input.focus_exited.connect(_on_seed_focus_exited)
	_ui.seed_random_button.pressed.connect(randomize_seed)
	for row: Dictionary in _ui.slot_rows:
		var slot: int = int(row["slot"])
		(row["kind_button"] as Button).pressed.connect(_on_slot_kind_pressed.bind(slot))
		(row["team_button"] as Button).pressed.connect(_on_slot_team_pressed.bind(slot))
		(row["nation_option"] as OptionButton).item_selected.connect(_on_slot_nation_selected.bind(slot))
	for key: Variant in _ui.size_buttons.keys():
		(_ui.size_buttons[key] as Button).pressed.connect(_on_map_size_pressed.bind(key as StringName))
	for key: Variant in _ui.team_mode_buttons.keys():
		(_ui.team_mode_buttons[key] as Button).pressed.connect(_on_team_mode_pressed.bind(key as StringName))
	for key: Variant in _ui.age_buttons.keys():
		(_ui.age_buttons[key] as Button).pressed.connect(_on_age_pressed.bind(key as StringName))
	for key: Variant in _ui.starting_resources_buttons.keys():
		(_ui.starting_resources_buttons[key] as Button).pressed.connect(_on_resources_pressed.bind(float(key)))
	for key: Variant in _ui.rule_buttons.keys():
		(_ui.rule_buttons[key] as Button).pressed.connect(_on_rule_pressed.bind(String(key)))
	for key: Variant in _ui.ai_profile_buttons.keys():
		(_ui.ai_profile_buttons[key] as Button).pressed.connect(_on_ai_profile_pressed.bind(key as StringName))


func _on_watch_ai_toggled(pressed: bool) -> void:
	set_watch_ai_mode(pressed)


func _on_player_count_selected(index: int) -> void:
	if index < 0 or index >= _ui.player_count_option.item_count:
		return
	set_player_count(int(_ui.player_count_option.get_item_metadata(index)))


func _on_map_type_selected(index: int) -> void:
	if index < 0 or index >= _ui.map_type_ids.size():
		return
	set_map_type(StringName(_ui.map_type_ids[index]))


func _on_map_size_pressed(size_id: StringName) -> void:
	set_map_size(size_id)


func _on_team_mode_pressed(mode_id: StringName) -> void:
	set_team_mode(mode_id)


func _on_seed_submitted(text: String) -> void:
	set_seed_text(text)


func _on_seed_focus_exited() -> void:
	if _ui.seed_input == null or not _ui.seed_input.editable:
		return
	var trimmed: String = _ui.seed_input.text.strip_edges()
	if trimmed != String(_view.get("seed_text", "0")):
		set_seed_text(trimmed)


func _on_age_pressed(age_id: StringName) -> void:
	set_starting_age(age_id)


func _on_resources_pressed(multiplier: float) -> void:
	set_starting_resources(multiplier)


func _on_rule_pressed(key: String) -> void:
	toggle_rule(key)


func _on_ai_profile_pressed(profile_id: StringName) -> void:
	set_ai_profile(profile_id)


func _on_slot_kind_pressed(slot: int) -> void:
	if slot != 1:
		return
	set_slot_kind(slot, MatchRoster.KIND_HUMAN if _model.all_ai_mode else MatchRoster.KIND_AI)


func _on_slot_team_pressed(slot: int) -> void:
	cycle_slot_team(slot)


func _on_slot_nation_selected(index: int, slot: int) -> void:
	var row: Dictionary = _ui.slot_rows[slot - 1]
	var option: OptionButton = row["nation_option"] as OptionButton
	if index < 0 or index >= option.item_count:
		return
	set_slot_nation(slot, StringName(String(option.get_item_metadata(index))))


# --- State helpers -------------------------------------------------------------

func _refresh() -> void:
	if not _ui_built or _model == null:
		return
	_view = _model.build_view()
	if not _local_feedback.is_empty():
		_view["roster_hint"] = _local_feedback
		_view["roster_hint_tone"] = "error" if _local_feedback_error else "muted"
	_ui.refresh(_view)


func _succeed() -> void:
	_local_feedback = ""
	_local_feedback_error = false
	_refresh()


func _fail(message: String) -> void:
	_local_feedback = message
	_local_feedback_error = true
	_refresh()


# --- Public UI getters ---------------------------------------------------------

func get_widget(widget_name: StringName) -> Control:
	match widget_name:
		&"start_button":
			return _ui.start_button
		&"watch_ai_button":
			return _ui.watch_ai_button
		&"back_button":
			return _ui.back_button
		&"player_count_option":
			return _ui.player_count_option
		&"map_type_option":
			return _ui.map_type_option
		&"map_preview":
			return _ui.map_preview
		&"map_type_detail_label":
			return _ui.map_type_detail_label
		&"seed_input":
			return _ui.seed_input
		&"seed_random_button":
			return _ui.seed_random_button
		&"feedback_label":
			return _ui.feedback_label
		&"roster_hint_label":
			return _ui.roster_hint_label
		&"capacity_label":
			return _ui.capacity_label
		&"local_summary_label":
			return _ui.local_summary_label
		&"mode_badge":
			return _ui.mode_badge
		&"state_label":
			return _ui.state_label
		&"ai_profile_description":
			return _ui.ai_profile_description
	return null


func get_slot_widget(slot: int, widget_name: StringName) -> Control:
	if slot < 1 or slot > _ui.slot_rows.size():
		return null
	return _ui.slot_rows[slot - 1].get(String(widget_name), null) as Control


func get_chip_button(kind: StringName, id: StringName) -> Button:
	match kind:
		&"map_size":
			return _ui.size_buttons.get(id, null) as Button
		&"team_mode":
			return _ui.team_mode_buttons.get(id, null) as Button
	return null


func get_age_button(age_id: StringName) -> Button:
	return _ui.age_buttons.get(age_id, null) as Button


func get_starting_resources_button(multiplier: float) -> Button:
	return _ui.starting_resources_buttons.get(GameSettings.normalize_starting_resources_multiplier(multiplier), null) as Button


func get_rule_button(key: String) -> Button:
	return _ui.rule_buttons.get(key, null) as Button


func get_ai_profile_button(profile_id: StringName) -> Button:
	return _ui.ai_profile_buttons.get(profile_id, null) as Button
