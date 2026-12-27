class_name MatchHud
extends CanvasLayer
## Match HUD layer: title card, hero status panel, controls card and feedback toast.
##
## Presentation only. It reads authoritative HeroState data and never writes
## gameplay state. The layer is transparent to world input except on its compact
## cards, whose panels consume mouse presses and wheel events.

const DEFAULT_MAP_SUBTITLE := "Test Valley · Foundation Prototype"
const FEEDBACK_DURATION_SECONDS := 2.5

const TOAST_NORMAL_TEXT := Color(0.949, 0.863, 0.596, 1.0)
const TOAST_ERROR_TEXT := Color(1.0, 0.655, 0.596, 1.0)
const TOAST_ERROR_BACKGROUND := Color(0.165, 0.075, 0.071, 0.95)
const TOAST_ERROR_BORDER := Color(0.878, 0.337, 0.294, 0.92)

const ENEMY_ACCENT := Color(0.78, 0.24, 0.2, 1.0)
const ENEMY_SUBTITLE_TEXT := "ENEMY  ·  TEAM RED"
const RESULT_WIN_TITLE_COLOR := Color(0.843, 0.871, 0.506, 1.0)
const RESULT_LOSS_TITLE_COLOR := Color(0.902, 0.361, 0.318, 1.0)
const RESULT_PROMPT_TEXT := "Press Enter to duel again"
const ENTER_ACTION_LABEL_TEXT := "Duel again (after match)"

@onready var _map_subtitle_label: Label = %MapSubtitleLabel
@onready var _title_card: PanelContainer = $Root/TitleCard
@onready var _controls_card: PanelContainer = $Root/ControlsCard
@onready var _feedback_toast: PanelContainer = %FeedbackToast
@onready var _feedback_label: Label = %FeedbackLabel
@onready var _hero_panel: HeroStatusPanel = %HeroPanel
@onready var _hint_panel: PanelContainer = %HintPanel
@onready var _enemy_panel: HeroStatusPanel = %EnemyPanel
@onready var _result_overlay: Control = %ResultOverlay
@onready var _result_title_label: Label = %ResultTitleLabel
@onready var _result_message_label: Label = %ResultMessageLabel
@onready var _result_prompt_label: Label = %ResultPromptLabel
@onready var _action_enter_label: Label = $Root/ControlsCard/ControlsMargin/ControlsColumn/ControlsGrid/ActionDuelAgainLabel

var _selected_hero: HeroEntity = null
var _enemy_hero: HeroEntity = null
var _map_subtitle_text: String = DEFAULT_MAP_SUBTITLE
var _feedback_text: String = ""
var _feedback_is_error: bool = false
var _feedback_sequence: int = 0
var _result_visible: bool = false
var _result_player_won: bool = false
var _result_title: String = ""
var _result_message: String = ""
var _result_prompt_text: String = RESULT_PROMPT_TEXT

var _toast_normal_style: StyleBox
var _toast_error_style: StyleBox


func _ready() -> void:
	($Root as Control).theme = BannerfallTheme.get_theme()
	_enemy_panel.set_team_style(ENEMY_ACCENT, ENEMY_SUBTITLE_TEXT)
	_capture_toast_styles()
	_apply_map_subtitle()
	_apply_feedback_view()
	if not _feedback_text.is_empty():
		_schedule_feedback_clear(_feedback_sequence)
	_apply_selection_view()
	_apply_enemy_view()
	_apply_result_view()


## Godot lets mouse wheel events fall through to _unhandled_input even over a
## MOUSE_FILTER_STOP panel. Consume button and wheel events that land on a
## visible HUD card up front so camera zoom/pan never fires from HUD input.
func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton) or not is_node_ready():
		return
	var mouse_event: InputEventMouseButton = event
	if _is_event_over_visible_card(mouse_event):
		get_viewport().set_input_as_handled()


## Sets the subtitle under the game title. Empty input restores the default.
func set_map_name(map_name: String) -> void:
	_map_subtitle_text = map_name.strip_edges()
	if is_node_ready():
		_apply_map_subtitle()


## Binds the hero panel to the hero's authoritative state and hides the hint.
func show_hero(hero: HeroEntity) -> void:
	_selected_hero = hero
	if is_node_ready():
		_apply_selection_view()


## Unbinds the hero panel, hides it and shows the no-selection hint.
func clear_hero() -> void:
	_selected_hero = null
	if not is_node_ready():
		return
	_hero_panel.unbind_state()
	_hero_panel.visible = false
	_hint_panel.visible = true


## Binds the top-right enemy card to the enemy hero's authoritative state.
func show_enemy(hero: HeroEntity) -> void:
	_enemy_hero = hero
	if is_node_ready():
		_apply_enemy_view()


## Unbinds the enemy card and hides it.
func clear_enemy() -> void:
	_enemy_hero = null
	if not is_node_ready():
		return
	_enemy_panel.unbind_state()
	_enemy_panel.visible = false


func get_enemy_panel() -> HeroStatusPanel:
	return _enemy_panel


## Shows the end-of-duel overlay above every card. Safe before or after _ready().
func show_match_result(player_won: bool, title: String, message: String) -> void:
	_result_visible = true
	_result_player_won = player_won
	_result_title = title
	_result_message = message
	if is_node_ready():
		_apply_result_view()


## Hides the result overlay and restores normal HUD pass-through.
func hide_match_result() -> void:
	_result_visible = false
	if is_node_ready():
		_apply_result_view()


func is_result_visible() -> bool:
	return _result_visible


func get_result_title() -> String:
	return _result_title


func get_result_message() -> String:
	return _result_message


## Customizes the instruction line on the result overlay (for example network
## modes returning to the menu). Empty input restores the default duel prompt.
func set_result_prompt(prompt_text: String) -> void:
	var trimmed: String = prompt_text.strip_edges()
	_result_prompt_text = trimmed if not trimmed.is_empty() else RESULT_PROMPT_TEXT
	if is_node_ready():
		_result_prompt_label.text = _result_prompt_text


## Customizes the controls-card hint for the Enter key (network duels return to
## the menu instead of restarting). Empty input restores the default duel hint.
func set_enter_action_label(label_text: String) -> void:
	var trimmed: String = label_text.strip_edges()
	var resolved: String = trimmed if not trimmed.is_empty() else ENTER_ACTION_LABEL_TEXT
	if is_node_ready() and _action_enter_label != null:
		_action_enter_label.text = resolved


## Forces an immediate re-read of the displayed hero states (hero, enemy, result).
func refresh_from_state() -> void:
	if not is_node_ready():
		return
	_apply_selection_view()
	_apply_enemy_view()
	_apply_result_view()


## Shows a short top-center status message that clears itself after a moment.
func show_feedback(message: String, is_error: bool = false) -> void:
	_feedback_sequence += 1
	_feedback_text = message.strip_edges()
	_feedback_is_error = is_error
	if not is_node_ready():
		return
	_apply_feedback_view()
	_schedule_feedback_clear(_feedback_sequence)


func get_selected_hero() -> HeroEntity:
	return _selected_hero


func is_feedback_visible() -> bool:
	return is_node_ready() and _feedback_toast.visible


func get_feedback_text() -> String:
	return _feedback_text


func _is_event_over_visible_card(mouse_event: InputEventMouseButton) -> bool:
	if _is_point_over_visible_card(mouse_event.position):
		return true
	# Synthetic events fed to Input.parse_input_event() in viewport coordinates
	# arrive scaled by the window's content-scale transform whenever the window
	# is not at the base 1600x900 size (e.g. a 64x64 headless window). Real
	# pointer positions always stay inside the visible viewport rect, so only
	# out-of-bounds positions are re-projected to recover the canvas position.
	var viewport: Viewport = get_viewport()
	if viewport == null or viewport.get_visible_rect().has_point(mouse_event.position):
		return false
	var canvas_position: Vector2 = viewport.get_final_transform() * mouse_event.position
	return _is_point_over_visible_card(canvas_position)


func _is_point_over_visible_card(point: Vector2) -> bool:
	# The result overlay is a full-rect card, so while visible it consumes
	# pointer events anywhere; while hidden it is skipped entirely.
	for card: Control in [
		_title_card, _controls_card, _enemy_panel, _feedback_toast,
		_hero_panel, _hint_panel, _result_overlay,
	]:
		if card.is_visible_in_tree() and card.get_global_rect().has_point(point):
			return true
	return false


func _apply_map_subtitle() -> void:
	if _map_subtitle_text.is_empty():
		_map_subtitle_label.text = DEFAULT_MAP_SUBTITLE
	else:
		_map_subtitle_label.text = _map_subtitle_text


func _apply_selection_view() -> void:
	# Validate before the typed call: passing a freed instance to a typed
	# parameter raises a runtime error before the function body can guard.
	var state: HeroState = null
	if _selected_hero != null and is_instance_valid(_selected_hero):
		state = _read_hero_state(_selected_hero)
	if state == null:
		_selected_hero = null
		_hero_panel.unbind_state()
		_hero_panel.visible = false
		_hint_panel.visible = true
		return

	_hero_panel.bind_state(state, _read_hero_display_name(state))
	_hero_panel.visible = true
	_hint_panel.visible = false


func _read_hero_state(hero: HeroEntity) -> HeroState:
	if hero == null or not is_instance_valid(hero):
		return null
	var state: HeroState = hero.get_hero_state()
	if state == null or not is_instance_valid(state):
		return null
	return state


func _read_hero_display_name(state: HeroState) -> String:
	if state.definition != null and not state.definition.display_name.strip_edges().is_empty():
		return state.definition.display_name
	return "Hero"


func _apply_enemy_view() -> void:
	# The enemy card stays bound and visible through death; HeroStatusPanel
	# renders the Fallen readout itself. Only show_enemy()/clear_enemy() change
	# whether the card is shown.
	var state: HeroState = null
	if _enemy_hero != null and is_instance_valid(_enemy_hero):
		state = _read_hero_state(_enemy_hero)
	if state == null:
		_enemy_hero = null
		_enemy_panel.unbind_state()
		return
	_enemy_panel.bind_state(state, _read_hero_display_name(state))
	_enemy_panel.visible = true


func _apply_result_view() -> void:
	_result_prompt_label.text = _result_prompt_text
	_result_overlay.visible = _result_visible
	if not _result_visible:
		return
	_result_title_label.text = _result_title
	_result_message_label.text = _result_message
	var title_color: Color = RESULT_WIN_TITLE_COLOR if _result_player_won else RESULT_LOSS_TITLE_COLOR
	_result_title_label.add_theme_color_override("font_color", title_color)


func _capture_toast_styles() -> void:
	_toast_normal_style = _feedback_toast.get_theme_stylebox("panel")
	_toast_error_style = _toast_normal_style
	if _toast_normal_style is StyleBoxFlat:
		var error_style: StyleBoxFlat = _toast_normal_style.duplicate()
		error_style.bg_color = TOAST_ERROR_BACKGROUND
		error_style.border_color = TOAST_ERROR_BORDER
		_toast_error_style = error_style


func _apply_feedback_view() -> void:
	var has_message: bool = not _feedback_text.is_empty()
	_feedback_toast.visible = has_message
	if not has_message:
		_feedback_label.text = ""
		return
	_feedback_label.text = _feedback_text
	var text_color: Color = TOAST_ERROR_TEXT if _feedback_is_error else TOAST_NORMAL_TEXT
	_feedback_label.add_theme_color_override("font_color", text_color)
	var panel_style: StyleBox = _toast_error_style if _feedback_is_error else _toast_normal_style
	if panel_style != null:
		_feedback_toast.add_theme_stylebox_override("panel", panel_style)


func _schedule_feedback_clear(sequence: int) -> void:
	if _feedback_text.is_empty() or not is_inside_tree():
		return
	var timer: SceneTreeTimer = get_tree().create_timer(FEEDBACK_DURATION_SECONDS)
	timer.timeout.connect(_on_feedback_timeout.bind(sequence))


func _on_feedback_timeout(sequence: int) -> void:
	if sequence != _feedback_sequence:
		return
	_feedback_text = ""
	_feedback_label.text = ""
	_feedback_toast.visible = false
